/// Bascule ELO : SharedPreferences → SQLite comme source de référence unique.
///
/// Consigne §1 du présent tour :
/// > « Réalise la bascule effective des lectures et écritures vers SQLite.
/// > **Attention : une base SQLite vide ne doit pas automatiquement provoquer
/// > une réimportation des anciennes données SharedPreferences.** Prévoir un
/// > marqueur durable de migration réussie permettant de distinguer : première
/// > installation, migration nécessaire, migration déjà effectuée, base
/// > légitimement vide, restauration, anomalie de stockage. »
///
/// ═══════════════════════════════════════════════════════════════════════════
///  LE PROBLÈME QUE CE FICHIER RÉSOUT
///
///  « La base est vide » a **six** causes possibles, et cinq d'entre elles ne
///  sont pas « il faut réimporter ». Les confondre produit soit une perte, soit
///  une résurrection de données périmées :
///
///  | État | Lecture de la base vide | Action correcte |
///  |---|---|---|
///  | première installation | rien à importer | initialiser, marquer |
///  | migration nécessaire | les données sont dans prefs | importer, vérifier, marquer |
///  | migration déjà faite | base vidée depuis | **ne rien importer** |
///  | base légitimement vide | l'utilisateur n'a aucun rating | **ne rien importer** |
///  | restauration | une sauvegarde a remplacé l'état | suivre la sauvegarde |
///  | anomalie de stockage | on ne sait pas | **ne rien écrire**, signaler |
///
///  Le discriminant n'est donc **pas** le contenu de la base, c'est un
///  **marqueur durable** : sans lui, une base vide est indistinguable d'une
///  base jamais alimentée. C'est exactement l'erreur que la consigne interdit.
///
///  ═══════════════════════════════════════════════════════════════════════════
///  POURQUOI LE MARQUEUR VIT DANS SQLITE (table `meta`) ET NON DANS PREFS
///
///  Le marqueur doit survivre à ce qu'il décrit. Dans `meta`, il est :
///  * **atomique** avec les données qu'il qualifie : la migration écrit les
///    ratings puis le marqueur dans la même base ;
///  * **couvert par l'instantané** : un retour arrière restaure les ratings
///    ET le marqueur ensemble, donc l'état reste cohérent ;
///  * **impossible à ressusciter par une vieille sauvegarde prefs** : restaurer
///    une sauvegarde JSON ancienne dans prefs ne peut pas inventer un marqueur
///    de migration dans SQLite.
///
///  Un marqueur dans prefs serait, lui, exactement le vecteur de réintroduction
///  involontaire que la consigne demande d'empêcher.
///  ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../_adapters/depot_sqlite.dart';
import '../_core/depot.dart';
import '../_migration/migrateur_elo.dart';

/// Clé de méta portant le marqueur de migration réussie.
const String kMetaBasculeElo = 'elo_bascule_v1';

/// ═══════════════════════════════════════════════════════════════════════════
///  ★ ARB-41 — LES SOURCES PERSISTANTES RÉELLES, MESURÉES ET NON SUPPOSÉES
///
///  ⚠️ DÉFAUT MESURÉ AVANT CORRECTION, ET SA CAUSE EXACTE.
///     Cette classe comptait les ratings dans la clé `'elo_service'`
///     ([clePrefsElo]). Or **aucun code de production n'écrit jamais cette
///     clé dans SharedPreferences** — mesure : `grep -rn "setString(" lib/`
///     n'a aucun site ELO visant `'elo_service'` ; `git log -S"setString('elo_service'"`
///     ne rend AUCUN commit d'écriture. `'elo_service'` est un **nom de BLOC
///     de sauvegarde JSON** (`backup_service.dart:1174`, `restaurateur.dart:759`),
///     pas une clé de préférences.
///
///  ⚠️ CONSÉQUENCE MESURÉE, TROIS CAS, TOUS REPRODUITS AVANT CORRECTION :
///     • utilisateur avec des ratings dans `'elo_ratings_v2'` et pas de
///       `'elo_service'` ⇒ état `premiereInstallation` ⇒
///       `sqliteEstReference == true` ⇒ `_charger()` pose
///       `luDepuisSqlite = true` sur une base vide ⇒ **la mémoire est vidée
///       sans que `elo_ratings_v2` soit jamais lu** (session sans aucun rating) ;
///     • marqueur `migration_necessaire` (réplique en retard) + ratings dans
///       `'elo_ratings_v2'` ⇒ `migrationDejaFaite` (car `nbPrefs == 0`) ⇒
///       **SQLite n'est jamais rattrapé** : la perte silencieuse que le
///       correctif de réplique en retard avait précisément fermée revenait par
///       cette porte ;
///     • utilisateur au format ancien `'elo_ratings_v1'` ⇒ `premiereInstallation`
///       ⇒ **la migration v1 → v2 du service n'est jamais atteinte** (sa branche
///       de repli est sous `if (!luDepuisSqlite)`).
///
///  ✅ LES TROIS SOURCES PERSISTANTES, ET LEUR PRIORITÉ — AUCUNE N'EST INVENTÉE.
///     La priorité est celle que `EloService._charger()` applique DÉJÀ, et elle
///     est documentée en production (`backup_service.dart:498-501`) :
///
///       1. `'elo_ratings_v2'`  — format courant `NOM|DISCIPLINE` ; le service
///          l'écrit (`elo_service.dart:2993`) et le lit (`:2609`) ;
///       2. `'elo_ratings_v1'`  — format ANCIEN, sans discipline, lu par le
///          service **seulement si v2 est absente ou vide** (`:2611`, commentaire
///          de `backup_service.dart:500` : « relique de migration — réimportée
///          par EloService au démarrage si elo_ratings_v2 est absent ») ;
///       3. `'elo_service'`    — clé HISTORIQUE de cette bascule, conservée par
///          compatibilité : la retirer changerait le périmètre d'une classe
///          protégée sans nécessité démontrée (ARB-41 §3). Aucun code de
///          production ne l'écrit ; elle n'est donc atteinte que par des données
///          déjà présentes, et elle est retenue en DERNIER recours.
///
///  ⚠️ CE QUI N'EST PAS FAIT, ET POURQUOI.
///     • la priorité v2 → v1 n'est PAS un arbitrage nouveau : c'est le contrat
///       déjà en vigueur dans `_charger()` ;
///     • aucune FUSION de plusieurs sources : une seule est retenue, celle de
///       plus haute priorité qui contient au moins un rating exploitable. Des
///       sources divergentes ne sont pas réconciliées — fusionner deux
///       collections de ratings est explicitement interdit (ARB-41 §3) ;
///     • aucune valeur, aucun format, aucun seuil, aucune formule n'est touché :
///       cette classe ne fait que LIRE et DÉPLACER.
/// ═══════════════════════════════════════════════════════════════════════════

/// Clé SharedPreferences du format **courant** (`NOM|DISCIPLINE`).
///
/// ⚠️ Littéral DUPLIQUÉ depuis `EloService._prefsKey` (`elo_service.dart:864`),
///    qui est **privée** et donc inaccessible ici. Ce n'est pas une négligence :
///    la valeur est confrontée à celle du service par un test exécutable
///    (ARB-41, groupe « sources »), qui ÉCHOUE si l'une des deux change sans
///    l'autre. La duplication est ainsi rendue observable au lieu d'être
///    silencieuse.
const String kClePrefsEloV2 = 'elo_ratings_v2';

/// Clé SharedPreferences du format **ancien**, sans discipline.
///
/// ⚠️ Littéral DUPLIQUÉ depuis `EloService._prefsKeyOld` (`elo_service.dart:867`),
///    privée, et confronté de la même façon.
const String kClePrefsEloV1 = 'elo_ratings_v1';

/// État du stockage ELO, tel qu'il doit être décidé **avant** toute lecture.
///
/// Chaque valeur est exclusive : la logique de bascule en produit exactement
/// une, et chacune commande une action différente.
enum EtatBasculeElo {
  /// Aucun rating nulle part et aucun marqueur : installation neuve.
  premiereInstallation,

  /// Des ratings existent dans prefs, aucun marqueur : il faut migrer.
  migrationNecessaire,

  /// Marqueur présent : la migration a eu lieu, SQLite fait référence.
  migrationDejaFaite,

  /// Marqueur présent et base vide : l'utilisateur n'a réellement rien.
  baseLegitimementVide,

  /// Une restauration a eu lieu : l'état vient de la sauvegarde.
  restauration,

  /// Une écriture confirmée dans prefs n'a pas atteint SQLite : la réplique
  /// est en retard et doit être REJOUÉE. Distinct de
  /// [migrationNecessaire] uniquement par sa cause, pas par son action.
  repliqueEnRetard,

  /// On ne peut pas décider (dépôt fermé, lecture en échec).
  anomalieStockage,
}

/// Ce que la bascule a réellement constaté et fait.
class BilanBasculeElo {
  const BilanBasculeElo({
    required this.etat,
    required this.nbLignesSqlite,
    required this.nbLignesPrefs,
    this.migrationExecutee = false,
    this.identiques = false,
    this.ecarts = 0,
    this.messages = const <String>[],
    this.erreur,
    this.empreinte = '',
  });

  final EtatBasculeElo etat;
  final int nbLignesSqlite;
  final int nbLignesPrefs;

  /// `true` si des données ont réellement été écrites lors de cet appel.
  final bool migrationExecutee;

  /// `true` si l'état SQLite reproduit exactement la source après migration.
  final bool identiques;

  /// Nombre d'écarts constatés par le contrôle d'identité.
  final int ecarts;

  final List<String> messages;
  final String? erreur;

  /// Empreinte du marqueur posé, vide si aucun marqueur n'a été posé.
  final String empreinte;

  /// SQLite est-il la source de référence à l'issue de cet appel ?
  bool get sqliteEstReference =>
      etat == EtatBasculeElo.migrationDejaFaite ||
      etat == EtatBasculeElo.baseLegitimementVide ||
      etat == EtatBasculeElo.restauration ||
      (etat == EtatBasculeElo.premiereInstallation && !migrationExecutee) ||
      (migrationExecutee && identiques);

  Map<String, Object?> toJson() => <String, Object?>{
        'etat': etat.name,
        'nb_lignes_sqlite': nbLignesSqlite,
        'nb_lignes_prefs': nbLignesPrefs,
        'migration_executee': migrationExecutee,
        'identiques': identiques,
        'ecarts': ecarts,
        'empreinte': empreinte,
        'erreur': erreur,
        'messages': messages,
      };
}

/// Décide et exécute la bascule.
///
/// La classe ne contient **aucune formule** : elle déplace des valeurs telles
/// quelles et les vérifie. Aucun rating n'est recalculé, aucune discipline
/// n'est déduite autrement que par le découpage déjà validé, aucune fusion.
class BasculeElo {
  const BasculeElo();

  /// Clé SharedPreferences portant les ratings, **format historique de la
  /// bascule** (`elo_service`).
  ///
  /// ⚠️ ARB-41 — CETTE CLÉ N'EST PLUS LA SOURCE UNIQUE, ET ELLE N'A JAMAIS ÉTÉ
  ///    LA SOURCE RÉELLE. Mesuré : aucun code de production n'écrit
  ///    `'elo_service'` dans SharedPreferences (voir le bloc de documentation
  ///    en tête de fichier). Elle est conservée comme **dernier recours** dans
  ///    l'ordre de priorité, pour ne pas changer le périmètre d'une classe
  ///    protégée : des données déjà présentes sous cette clé restent lisibles.
  static const String clePrefsElo = 'elo_service';

  /// Ancienne clé v1, sans discipline (alias historique de [kClePrefsEloV1]).
  ///
  /// ⚠️ CONSERVÉE pour ne casser aucun appelant existant. Sa valeur est
  ///    confrontée à [kClePrefsEloV1] (cf. `ARB-41`, groupe « sources »).
  static const String clePrefsEloV1 = 'elo_service_v1';

  // ─────────────────────────────────────────────────────────────────────────
  //  LECTURE DES SOURCES PERSISTANTES (ARB-41)
  // ─────────────────────────────────────────────────────────────────────────

  /// Lit une clé de préférences et rend sa map, sans interpréter les valeurs.
  ///
  /// Une clé absente, vide, non textuelle, non JSON ou non-objet rend une map
  /// vide : on ne devine rien et on ne lève pas.
  Map<String, dynamic> _lireMapPrefs(SharedPreferences prefs, String cle) {
    final brut = prefs.getString(cle);
    if (brut == null || brut.trim().isEmpty) return const <String, dynamic>{};
    try {
      final decode = jsonDecode(brut);
      if (decode is! Map) return const <String, dynamic>{};
      return <String, dynamic>{
        for (final e in decode.entries) '${e.key}': e.value,
      };
    } catch (_) {
      return const <String, dynamic>{};
    }
  }

  /// Compte les ratings EXPLOITABLES d'une map, sans les interpréter.
  ///
  /// Même critère que la version antérieure : une entrée sans `rating`
  /// numérique n'est PAS comptée. Une entrée non exploitable ne doit jamais
  /// faire croire à une migration utile.
  static int _compterExploitables(Map<String, dynamic> m) {
    var n = 0;
    for (final v in m.values) {
      if (v is Map && v['rating'] is num) n++;
    }
    return n;
  }

  /// La source persistante **retenue**, dans l'ordre de priorité du service.
  ///
  /// L'ordre `v2 → v1 → elo_service` n'est PAS un arbitrage nouveau : c'est
  /// celui que `EloService._charger()` applique déjà, et il est documenté en
  /// production (`backup_service.dart:498-501`). Une seule source est retenue :
  /// aucune fusion n'est faite (ARB-41 §3).
  ///
  /// Une source est retenue si elle contient **au moins un** rating
  /// exploitable. Une source vide n'est pas une source : elle ne masque pas
  /// une source de priorité inférieure qui, elle, porte des données.
  ({String cle, Map<String, dynamic> ratings, int nb}) sourceRetenue(
    SharedPreferences prefs,
  ) {
    for (final cle in <String>[kClePrefsEloV2, kClePrefsEloV1, clePrefsElo]) {
      final m = _lireMapPrefs(prefs, cle);
      final n = _compterExploitables(m);
      if (n > 0) return (cle: cle, ratings: m, nb: n);
    }
    return (cle: '', ratings: const <String, dynamic>{}, nb: 0);
  }

  /// Clés de priorité INFÉRIEURE à la source retenue qui portent quand même
  /// des ratings exploitables.
  ///
  /// Sert uniquement à RENDRE OBSERVABLE une divergence : ces données ne sont
  /// ni fusionnées, ni supprimées, ni migrées. Les taire serait exactement le
  /// défaut que ARB-41 corrige.
  List<String> sourcesNonRetenues(SharedPreferences prefs) {
    final retenue = sourceRetenue(prefs).cle;
    final ordre = <String>[kClePrefsEloV2, kClePrefsEloV1, clePrefsElo];
    final i = ordre.indexOf(retenue);
    if (i < 0) return const <String>[];
    final out = <String>[];
    for (final cle in ordre.skip(i + 1)) {
      if (_compterExploitables(_lireMapPrefs(prefs, cle)) > 0) out.add(cle);
    }
    return out;
  }

  /// Compte les ratings présents dans SharedPreferences, sans les interpréter.
  ///
  /// ⚠️ ARB-41 — CETTE MÉTHODE COMPTE DÉSORMAIS LA SOURCE RÉELLE.
  ///    Avant correction elle ne lisait que `'elo_service'`, clé que la
  ///    production n'écrit jamais : elle rendait donc **toujours 0** sur un
  ///    appareil réel, ce qui produisait les trois défauts mesurés en tête de
  ///    fichier (`premiereInstallation` sur un appareil peuplé, réplique en
  ///    retard non rattrapée, migration v1 → v2 jamais atteinte).
  ///
  /// Le nom et la signature sont conservés : aucun appelant n'est modifié.
  int compterDansPrefs(SharedPreferences prefs) => sourceRetenue(prefs).nb;

  // ─────────────────────────────────────────────────────────────────────────
  //  DÉCISION
  // ─────────────────────────────────────────────────────────────────────────

  /// Lit le marqueur durable, ou `null` s'il n'existe pas.
  ///
  /// Un marqueur illisible est traité comme **absent** : c'est le choix
  /// prudent, parce qu'un marqueur corrompu ne prouve rien. Le risque de
  /// re-migration est neutralisé par l'idempotence du migrateur, qui
  /// n'écrase aucune valeur divergente sans la tracer.
  Future<Map<String, Object?>?> lireMarqueur(DepotSqlite depot) async {
    try {
      final brut = await depot.lireMeta(kMetaBasculeElo);
      if (brut == null || brut.trim().isEmpty) return null;
      final decode = jsonDecode(brut);
      if (decode is! Map) return null;
      return <String, Object?>{for (final e in decode.entries) '${e.key}': e.value};
    } catch (e) {
      if (kDebugMode) debugPrint('[BasculeElo] marqueur illisible : $e');
      return null;
    }
  }

  /// Détermine l'état, **sans rien écrire**.
  ///
  /// C'est la fonction qui répond à l'exigence : « une base vide ne doit pas
  /// automatiquement provoquer une réimportation ». La réponse dépend du
  /// marqueur, jamais du seul compte de lignes.
  Future<EtatBasculeElo> determinerEtat({
    required DepotSqlite? depot,
    required SharedPreferences prefs,
  }) async {
    if (depot == null) return EtatBasculeElo.anomalieStockage;

    final int nbPrefs;
    try {
      nbPrefs = compterDansPrefs(prefs);
    } catch (_) {
      return EtatBasculeElo.anomalieStockage;
    }

    final int nbSqlite;
    try {
      nbSqlite = await depot.compterElo();
    } catch (e) {
      if (kDebugMode) debugPrint('[BasculeElo] lecture base impossible : $e');
      return EtatBasculeElo.anomalieStockage;
    }

    final marqueur = await lireMarqueur(depot);

    // Une restauration en cours prime sur tout le reste : si une sauvegarde a
    // été appliquée, l'état vient d'elle et aucune décision antérieure n'est
    // plus valable.
    if (marqueur != null && marqueur['etat'] == 'restauration') {
      return EtatBasculeElo.restauration;
    }

    // Une réplique en retard est le seul cas où l'on REJOUE volontairement une
    // migration déjà faite : des ratings confirmés dans prefs ne sont pas dans
    // SQLite, donc lire SQLite seul perdrait de la connaissance. Le migrateur
    // étant idempotent et vérifié, rejouer ne peut rien dégrader.
    if (marqueur != null && marqueur['etat'] == 'migration_necessaire') {
      return nbPrefs > 0
          ? EtatBasculeElo.repliqueEnRetard
          : EtatBasculeElo.migrationDejaFaite;
    }

    if (marqueur != null) {
      // La migration a eu lieu. Une base vide est alors LÉGITIME : c'est le
      // cas que la consigne interdit de confondre avec une migration à faire.
      return nbSqlite == 0
          ? EtatBasculeElo.baseLegitimementVide
          : EtatBasculeElo.migrationDejaFaite;
    }

    // Pas de marqueur : deux cas seulement.
    if (nbPrefs == 0) return EtatBasculeElo.premiereInstallation;
    return EtatBasculeElo.migrationNecessaire;
  }

  // ─────────────────────────────────────────────────────────────────────────
  //  EXÉCUTION
  // ─────────────────────────────────────────────────────────────────────────

  /// Applique l'action exigée par l'état, et pose le marqueur.
  ///
  /// Ne migre que dans l'état `migrationNecessaire`. Dans tous les autres cas,
  /// elle constate et marque — sans jamais réimporter.
  ///
  /// [motifRestauration] permet à l'appelant qui vient de restaurer de le dire
  /// explicitement, plutôt que de laisser la fonction le deviner.
  Future<BilanBasculeElo> executer({
    required DepotSqlite? depot,
    required SharedPreferences prefs,
    bool motifRestauration = false,
  }) async {
    final messages = <String>[];
    final etat = await determinerEtat(depot: depot, prefs: prefs);

    if (etat == EtatBasculeElo.anomalieStockage) {
      return BilanBasculeElo(
        etat: etat,
        nbLignesSqlite: 0,
        nbLignesPrefs: compterDansPrefs(prefs),
        messages: messages,
        erreur: 'dépôt illisible : aucune écriture effectuée, aucune décision '
            'prise sur l\'état des ratings',
      );
    }

    final d = depot!;
    final nbSqlite = await d.compterElo();
    final nbPrefs = compterDansPrefs(prefs);

    if (motifRestauration) {
      await _poserMarqueur(d, etat: 'restauration', nbLignes: nbSqlite,
          source: 'sauvegarde');
      messages.add('marqueur de restauration posé ($nbSqlite rating(s))');
      return BilanBasculeElo(
        etat: EtatBasculeElo.restauration,
        nbLignesSqlite: nbSqlite,
        nbLignesPrefs: nbPrefs,
        messages: messages,
        empreinte: await _empreinteMarqueur(d),
      );
    }

    switch (etat) {
      case EtatBasculeElo.premiereInstallation:
        await _poserMarqueur(d, etat: 'initiale', nbLignes: 0, source: 'aucune');
        messages.add('installation neuve : aucun rating à migrer, marqueur posé');
        return BilanBasculeElo(
          etat: etat,
          nbLignesSqlite: nbSqlite,
          nbLignesPrefs: nbPrefs,
          messages: messages,
          identiques: true,
          empreinte: await _empreinteMarqueur(d),
        );

      case EtatBasculeElo.baseLegitimementVide:
        messages.add('base vide APRÈS migration : état légitime, aucune '
            'réimportation depuis SharedPreferences ($nbPrefs rating(s) '
            'archivés restent non relus)');
        return BilanBasculeElo(
          etat: etat,
          nbLignesSqlite: 0,
          nbLignesPrefs: nbPrefs,
          messages: messages,
          identiques: true,
          empreinte: await _empreinteMarqueur(d),
        );

      case EtatBasculeElo.migrationDejaFaite:
        messages.add('migration déjà effectuée : SQLite est la référence '
            '($nbSqlite rating(s))');
        return BilanBasculeElo(
          etat: etat,
          nbLignesSqlite: nbSqlite,
          nbLignesPrefs: nbPrefs,
          messages: messages,
          identiques: true,
          empreinte: await _empreinteMarqueur(d),
        );

      case EtatBasculeElo.restauration:
        return BilanBasculeElo(
          etat: etat,
          nbLignesSqlite: nbSqlite,
          nbLignesPrefs: nbPrefs,
          messages: messages,
          identiques: true,
          empreinte: await _empreinteMarqueur(d),
        );

      case EtatBasculeElo.migrationNecessaire:
        return _migrer(d, prefs,
            nbPrefs: nbPrefs, messages: messages, etatOrigine: etat);

      case EtatBasculeElo.repliqueEnRetard:
        messages.add('réplique SQLite en retard : rejeu de la migration pour '
            'rattraper les écritures confirmées dans prefs ($nbPrefs rating(s) '
            'source, $nbSqlite en base)');
        return _migrer(d, prefs,
            nbPrefs: nbPrefs, messages: messages, etatOrigine: etat);

      case EtatBasculeElo.anomalieStockage:
        // Traité plus haut : ce cas est inatteignable ici.
        return BilanBasculeElo(
          etat: etat,
          nbLignesSqlite: 0,
          nbLignesPrefs: nbPrefs,
          messages: messages,
          erreur: 'état incohérent',
        );
    }
  }

  /// Met les ratings d'une source au format de clé qu'utilise le MOTEUR.
  ///
  /// ⚠️ ARB-41 — CETTE TRANSFORMATION N'EST PAS INVENTÉE ICI. Elle reproduit
  ///    exactement la règle déjà appliquée par la production lors de la
  ///    migration v1 → v2 (`elo_service.dart:2619-2624`) :
  ///
  ///        lus['$key|'] = EloScore.fromJson(val);
  ///
  ///    Une clé `v1` ne porte pas de discipline ; le moteur, lui, cherche
  ///    toujours `NOM|DISCIPLINE`. Migrer une clé v1 **verbatim** produirait
  ///    une ligne `'READY CASH'` que `_possedeRating` ne trouverait jamais
  ///    (il interroge `${_cleNom(nom)}|`) : le rating serait en base mais
  ///    inutilisable. On applique donc la règle du moteur, et rien d'autre.
  ///
  ///    Aucune valeur n'est touchée : seule la CLÉ est mise en forme.
  Map<String, dynamic> _miseEnFormeCle(
    String source,
    Map<String, dynamic> ratings,
  ) {
    if (source != kClePrefsEloV1) return ratings;
    return <String, dynamic>{
      for (final e in ratings.entries) '${e.key}|': e.value,
    };
  }

  /// Migre réellement les ratings de prefs vers SQLite, puis vérifie.
  ///
  /// L'ordre est délibéré : on **écrit**, on **relit**, on **compare**, et on
  /// ne pose le marqueur qu'en cas d'égalité stricte. Poser le marqueur avant
  /// la vérification rendrait une migration incomplète indiscernable d'une
  /// migration réussie — c'est-à-dire exactement le défaut à éviter.
  ///
  /// ⚠️ ARB-41 — LA SOURCE MIGRÉE EST CELLE QUE [sourceRetenue] DÉSIGNE, plus
  ///    une clé figée. Avant correction, cette méthode lisait
  ///    `prefs.getString(clePrefsElo)`, donc `'elo_service'`, et ne pouvait
  ///    jamais migrer `'elo_ratings_v2'` — la clé que le service utilise
  ///    réellement. Les valeurs sont recopiées TELLES QUELLES : le migrateur
  ///    ne recalcule, n'arrondit et ne fusionne rien.
  Future<BilanBasculeElo> _migrer(
    DepotSqlite depot,
    SharedPreferences prefs, {
    required int nbPrefs,
    required List<String> messages,
    required EtatBasculeElo etatOrigine,
  }) async {
    final retenue = sourceRetenue(prefs);
    final Map<String, dynamic> source;
    try {
      source = _miseEnFormeCle(retenue.cle, retenue.ratings);
      if (source.isEmpty) {
        // Défense en profondeur : `_migrer` n'est atteint que dans un état où
        // `compterDansPrefs` a rendu > 0, donc la source retenue est non vide.
        // Si elle l'était quand même, écrire un marqueur décrirait un état que
        // l'on n'a pas lu.
        return BilanBasculeElo(
          etat: etatOrigine,
          nbLignesSqlite: await depot.compterElo(),
          nbLignesPrefs: nbPrefs,
          messages: messages,
          erreur: 'source de migration vide alors qu\'un état de migration a '
              'été décidé : marqueur NON posé, aucune écriture',
        );
      }
      messages.add('source migrée : `${retenue.cle}` (${retenue.nb} rating(s))');
      final autres = sourcesNonRetenues(prefs);
      if (autres.isNotEmpty) {
        messages.add('sources NON retenues (ni fusionnées, ni supprimées, ni '
            'migrées) : ${autres.join(", ")}');
      }
    } catch (e) {
      return BilanBasculeElo(
        etat: EtatBasculeElo.migrationNecessaire,
        nbLignesSqlite: await depot.compterElo(),
        nbLignesPrefs: nbPrefs,
        messages: messages,
        erreur: 'SharedPreferences illisible ($e) : migration refusée pour ne '
            'pas poser un marqueur sur un état inconnu',
      );
    }

    // Le migrateur est celui déjà validé sur les deux sauvegardes réelles : il
    // conserve les clés verbatim, ne fusionne rien et vérifie l'identité des
    // valeurs. On ne réimplémente pas sa logique ici.
    final resultat = await const MigrateurElo()
        .migrer(depot, source, operation: 'bascule_elo_v1');
    messages.add('migration exécutée : ${resultat.clesEcrites} clé(s) écrite(s), '
        '${resultat.ecartsValeur.length} écart(s) de valeur, '
        '${resultat.ecartsChamp.length} écart(s) de champ');

    if (!resultat.conforme) {
      // Pas de marqueur : l'état n'est pas prouvé. La bascule ne doit pas
      // déclarer SQLite comme référence sur une migration douteuse.
      await depot.enregistrerConflit(
        categorie: 'bascule_elo',
        description: 'Migration ELO non conforme : '
            '${resultat.ecartsValeur.length} écart(s) de valeur, '
            '${resultat.ecartsChamp.length} écart(s) de champ. Marqueur NON posé.',
        valeurLocale: '${resultat.clesLues}',
        valeurDistante: '${resultat.clesEcrites}',
      );
      return BilanBasculeElo(
        etat: EtatBasculeElo.migrationNecessaire,
        nbLignesSqlite: await depot.compterElo(),
        nbLignesPrefs: nbPrefs,
        migrationExecutee: true,
        identiques: false,
        ecarts: resultat.ecartsValeur.length + resultat.ecartsChamp.length,
        messages: messages,
        erreur: 'migration non conforme : SQLite n\'est PAS déclaré '
            'référence, marqueur non posé',
      );
    }

    // Contrôle indépendant du migrateur : on relit ce qui est réellement en
    // base et on le compare à la source. Un migrateur qui se tromperait sur
    // son propre compte serait ainsi détecté.
    final verif = await _verifierIdentite(depot, source);
    if (verif.$1 != 0) {
      await depot.enregistrerConflit(
        categorie: 'bascule_elo',
        description: 'Contrôle indépendant après migration : ${verif.$1} '
            'écart(s) entre SharedPreferences et SQLite. Marqueur NON posé.',
        valeurLocale: '${source.length}',
        valeurDistante: '${await depot.compterElo()}',
      );
      messages.addAll(verif.$2.take(10));
      return BilanBasculeElo(
        etat: EtatBasculeElo.migrationNecessaire,
        nbLignesSqlite: await depot.compterElo(),
        nbLignesPrefs: nbPrefs,
        migrationExecutee: true,
        identiques: false,
        ecarts: verif.$1,
        messages: messages,
        erreur: 'contrôle indépendant en échec : marqueur non posé',
      );
    }

    final nbFinal = await depot.compterElo();
    await _poserMarqueur(
      depot,
      etat: 'migree',
      nbLignes: nbFinal,
      // ⚠️ ARB-41 — la source NOMMÉE est celle qui a réellement été migrée.
      //   Avant correction, la valeur était figée à `'shared_preferences'`,
      //   ce qui ne distinguait pas `elo_ratings_v2` d'`elo_ratings_v1` : un
      //   diagnostic ne pouvait pas dire d'où venaient les ratings.
      source: 'shared_preferences:${retenue.cle}',
      nbSource: source.length,
    );
    messages.add('identité vérifiée sur ${verif.$3} rating(s) : marqueur posé, '
        'SQLite devient la source de référence unique');

    if (kDebugMode) {
      debugPrint('[BasculeElo] ✅ migration terminée : $nbFinal rating(s), '
          '0 écart, marqueur posé');
    }

    return BilanBasculeElo(
      // L'état annoncé est celui qui a MOTIVÉ le rejeu. Annoncer
      // `migrationDejaFaite` après un rattrapage ferait disparaître la cause
      // réelle de la réécriture, alors que c'est précisément l'information
      // dont un diagnostic a besoin (§27 : rendre observable).
      etat: etatOrigine,
      nbLignesSqlite: nbFinal,
      nbLignesPrefs: nbPrefs,
      migrationExecutee: true,
      identiques: true,
      ecarts: 0,
      messages: messages,
      empreinte: await _empreinteMarqueur(depot),
    );
  }

  /// Compare la source prefs et la base, attribut par attribut.
  ///
  /// Retourne `(nbEcarts, messages, nbVérifiés)`. Comparaison **stricte** :
  /// aucune tolérance sur un rating (§12).
  Future<(int, List<String>, int)> _verifierIdentite(
    DepotSqlite depot,
    Map<String, dynamic> source,
  ) async {
    final ecarts = <String>[];
    final lignes = await depot.tousLesElo();
    final parCle = <String, LigneElo>{for (final l in lignes) l.cle: l};

    var verifies = 0;
    for (final e in source.entries) {
      final cle = e.key;
      final v = e.value;
      if (v is! Map) continue;
      final rating = (v['rating'] as num?)?.toDouble();
      if (rating == null) continue;
      final locale = parCle[cle];
      if (locale == null) {
        ecarts.add('$cle : absent de SQLite après migration');
        continue;
      }
      if (locale.rating != rating) {
        ecarts.add('$cle : rating ${locale.rating} != $rating');
      }
      final nb = (v['nb'] as num?)?.toInt() ?? 0;
      if (locale.nb != nb) ecarts.add('$cle : nb ${locale.nb} != $nb');
      final var_ = (v['var'] as num?)?.toDouble() ?? 0.0;
      if (locale.var_ != var_) ecarts.add('$cle : var ${locale.var_} != $var_');
      // Identité : le nom d'origine est conservé, la discipline vient de la clé.
      final i = cle.lastIndexOf('|');
      final nomAttendu = '${v['nom'] ?? (i < 0 ? cle : cle.substring(0, i))}';
      if (locale.nomOrigine != nomAttendu) {
        ecarts.add('$cle : nom "${locale.nomOrigine}" != "$nomAttendu"');
      }
      final disciplineAttendue = i < 0 ? '' : cle.substring(i + 1);
      if (locale.discipline != disciplineAttendue) {
        ecarts.add('$cle : discipline "${locale.discipline}" != '
            '"$disciplineAttendue"');
      }
      verifies++;
    }
    return (ecarts.length, ecarts, verifies);
  }

  // ─────────────────────────────────────────────────────────────────────────
  //  MARQUEUR
  // ─────────────────────────────────────────────────────────────────────────

  /// Écrit le marqueur durable.
  ///
  /// `etat` vaut `initiale`, `migree` ou `restauration`. Le nombre de lignes
  /// est consigné pour qu'un écart futur soit décelable sans rejouer la
  /// migration.
  Future<void> _poserMarqueur(
    DepotSqlite depot, {
    required String etat,
    required int nbLignes,
    required String source,
    int? nbSource,
  }) async {
    final contenu = <String, Object?>{
      'etat': etat,
      'date': DateTime.now().toUtc().toIso8601String(),
      'nb_lignes': nbLignes,
      if (nbSource != null) 'nb_source': nbSource,
      'source': source,
      'schema': 1,
    };
    await depot.ecrireMeta(kMetaBasculeElo, jsonEncode(contenu));
  }

  /// Empreinte courte du marqueur, pour l'affichage et le rapport.
  Future<String> _empreinteMarqueur(DepotSqlite depot) async {
    try {
      final brut = await depot.lireMeta(kMetaBasculeElo);
      if (brut == null || brut.isEmpty) return '';
      var h = 0;
      for (final c in brut.codeUnits) {
        h = (h * 31 + c) & 0x7fffffff;
      }
      return h.toRadixString(16).padLeft(8, '0');
    } catch (_) {
      return '';
    }
  }

  /// Marque explicitement qu'une restauration a eu lieu.
  ///
  /// Appelé par le chemin de restauration. Sans cet appel, une restauration
  /// qui ramène 0 rating serait vue comme « base légitimement vide » et le
  /// prochain démarrage pourrait conclure à tort. Le marqueur rend le fait
  /// explicite au lieu de le laisser déductible.
  Future<void> marquerRestauration(
    DepotSqlite depot, {
    required int nbLignes,
    required String versionSauvegarde,
  }) async {
    await _poserMarqueur(
      depot,
      etat: 'restauration',
      nbLignes: nbLignes,
      source: 'sauvegarde:$versionSauvegarde',
    );
  }
}
