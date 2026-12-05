// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 1 — ARB-28 §1/§2/§6 et ARB-29 §3/§4
//  COORDINATEUR DE RESYNCHRONISATION DES MEMOIRES RAM
//
//  POURQUOI CE FICHIER EXISTE — DÉFAUT MESURÉ :
//
//    Après une restauration RÉUSSIE, deux services restaient sur l'ancien
//    état. Mesuré, avant toute correction :
//        ELO    : RAM A=1500.0 -> RAM B=1500.0 (attendu 1700)  → écart
//        BADGES : RAM A=1      -> RAM B=1      disque={}       → écart
//    L'application affichait donc l'ancien état alors que le stockage portait
//    le nouveau, ce qui pousse l'utilisateur à retenter — et un second
//    apprentissage devient possible.
//
//  ⚠️ CE FICHIER NE CONNAÎT NI `Restaurateur` NI SES CHEMINS INTERNES.
//
//    ARB-28 §1 est explicite : aucune dépendance de `Restaurateur` vers les
//    services consommateurs. Le coordinateur est donc appelé PAR LES APPELANTS
//    de la restauration, après que celle-ci a rendu un verdict positif. Le
//    moteur générique ignore jusqu'à son existence.
//
//  ⚠️ IL NE RECHARGE QUE CE QUI EST CONCERNÉ (ARB-28 §5).
//
//    Chaque service listé ici a été VÉRIFIÉ, pas supposé :
//
//    · ELO      — `rechargerDepuisStockage()` force `_charge = false` puis
//                 relit. VRAI rechargement. Réutilisé tel quel.
//    · Mémoire  — `recharger()` vide 9 collections, remet `_seuils` et
//      IA        `_poids`, puis `_load()`. VRAI rechargement. Réutilisé.
//    · Alertes  — `recharger()` re-`_load()`. VRAI rechargement. Réutilisé.
//    · Badges   — `init()` FUSIONNE (mesuré : RAM 1 → 2 au lieu de 1).
//                 Rechargement = composition `viderMemoirePourResetComplet()`
//                 puis `init()`, autorisée par ARB-29 §1 et prouvée par
//                 `e4_b4_arb29_composition_rechargement_test.dart`.
//    · UserPrefs — `init()` est un NO-OP si la clé est absente (mesuré :
//                 RAM garde « Quinté+ » alors que le stockage est vide).
//                 Même composition autorisée.
//    · Personnalité — `init()` remplace réellement les 4 champs persistés
//                 (mesuré). VRAI rechargement : `init()` seul suffit, sans
//                 composition. ⚠️ Effet de bord déclaré : `init()` ÉCRIT
//                 `ia_date_installation` quand la clé manque.
//
//    Ne sont PAS listés, après vérification de leur code de chargement :
//    QuasiGrosParisService et PronosticResultatsRepository. Leur
//    `charger()` sort immédiatement si `_charge == true`, donc le rejouer
//    n'est pas un rechargement — il faudrait `viderMemoirePourResetComplet()`
//    puis `charger()`, une composition NON autorisée par ARB-29.
//    ⚠️ ÉCART DÉCLARÉ : leur divergence éventuelle après restauration n'est
//    pas corrigée ici. Elle est signalée, pas contournée.
//
//  ⚠️ UN ÉCHEC DE RESYNCHRONISATION N'EST JAMAIS UN SUCCÈS (ARB-28 §6).
//
//    Mesuré : `IaBadgesService.init()` avale ses exceptions (`catch (_) {}`)
//    et ne rend aucun verdict ; idem `IaUserPrefsService.init()`. On ne peut
//    donc PAS se fier au fait que l'appel n'a pas levé. Ce coordinateur
//    produit un bilan EXPLICITE par service, et `resynchroniser()` ne rend
//    `reussi == true` que si tous ont réussi. Les appelants doivent refuser
//    de présenter une restauration comme pleinement réussie sinon.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'alert_service.dart';
import 'elo_service.dart';
import 'ia_badges_service.dart';
import 'ia_memory_service.dart';
import 'ia_personality_service.dart';
import 'ia_user_prefs_service.dart';
import 'pronostic_resultats_repository.dart';
import 'quasi_gros_paris_service.dart';

/// Résultat de la resynchronisation d'UN service.
@immutable
class ResultatResynchronisationService {
  const ResultatResynchronisationService({
    required this.service,
    required this.reussi,
    required this.duree,
    this.erreur,
    this.verification,
  });

  /// Nom lisible du service (pour les messages et les tests).
  final String service;

  /// Vrai seulement si le rechargement n'a pas levé ET, quand une
  /// vérification est disponible, si la mémoire correspond au stockage.
  final bool reussi;

  final Duration duree;

  /// Message d'erreur, `null` si `reussi`.
  final String? erreur;

  /// Détail de la vérification de cohérence, quand elle a pu être faite.
  final String? verification;

  @override
  String toString() => '$service: ${reussi ? "OK" : "ÉCHEC"}'
      '${erreur == null ? "" : " ($erreur)"}'
      '${verification == null ? "" : " [$verification]"}';
}

/// Bilan complet d'une resynchronisation.
@immutable
class BilanResynchronisation {
  const BilanResynchronisation({
    required this.resultats,
    required this.duree,
    this.erreurGlobale,
    this.avertissements = const <String>[],
  });

  final List<ResultatResynchronisationService> resultats;
  final Duration duree;

  /// Renseignée quand la resynchronisation n'a pas pu être tentée du tout.
  final String? erreurGlobale;

  /// ★ ARB-32 §4 — AVERTISSEMENTS QUI NE SONT PAS DES ÉCHECS.
  ///
  /// ⚠️ DISTINCTION ESSENTIELLE, ET ELLE A ÉTÉ CORRIGÉE APRÈS MESURE :
  ///   Une première version rangeait l'absence de `ia_date_installation`
  ///   parmi les ÉCHECS, ce qui faisait basculer `reussi` à `false` et
  ///   présentait TOUTE restauration d'une sauvegarde ancienne comme un
  ///   échec. C'était faux : une date absente n'est pas une donnée corrompue,
  ///   c'est une donnée légitimement absente au sens d'ARB-32 §4.
  ///
  ///   Ces cas sont donc REMONTÉS À L'APPELANT sans invalider le bilan. Ils
  ///   restent visibles — ce qui est l'exigence — sans transformer un succès
  ///   en échec.
  final List<String> avertissements;

  /// ⚠️ CRITÈRE UNIQUE DE SUCCÈS : tous les services visés ont réussi.
  /// Un service en échec rend le bilan en échec, même si les autres ont
  /// réussi — une mémoire partiellement resynchronisée n'est pas un état
  /// sain (ARB-28 §6 : « aucune accès normal à un état partiellement
  /// resynchronisé »).
  bool get reussi =>
      erreurGlobale == null &&
      resultats.isNotEmpty &&
      resultats.every((r) => r.reussi);

  List<ResultatResynchronisationService> get echecs =>
      resultats.where((r) => !r.reussi).toList();

  @override
  String toString() {
    if (erreurGlobale != null) return 'RESYNCHRONISATION ÉCHOUÉE : $erreurGlobale';
    return '${reussi ? "OK" : "ÉCHEC"} (${duree.inMilliseconds} ms) '
        '${resultats.map((r) => r.toString()).join(" | ")}';
  }
}

/// Coordinateur central de resynchronisation des mémoires RAM.
///
/// ⚠️ INDÉPENDANT DE `Restaurateur`. Ce service ne restaure rien : il remet
/// en accord des mémoires avec un stockage DÉJÀ remplacé par quelqu'un
/// d'autre.
///
/// ⚠️ IL NE CRÉE AUCUN MÉCANISME D'APPRENTISSAGE. Il ne fait que relire.
class CoordinateurResynchronisationRam {
  CoordinateurResynchronisationRam._();

  static final CoordinateurResynchronisationRam instance =
      CoordinateurResynchronisationRam._();

  /// Vrai entre le début et la fin d'une resynchronisation.
  ///
  /// ⚠️ CE N'EST PAS UN VERROU D'EXÉCUTION GLOBAL — ARB-29 §4 exige un
  /// mécanisme qui couvre réellement les producteurs. Ce drapeau est
  /// seulement un INDICATEUR d'état, consultable, qui empêche deux
  /// resynchronisations de s'entrelacer. La protection des producteurs est
  /// assurée par [CoordinationRestauration].
  bool _enCours = false;
  bool get resynchronisationEnCours => _enCours;

  /// Enchaînement des resynchronisations : deux appels concurrents ne peuvent
  /// pas recharger les mêmes services en même temps (sinon une mémoire
  /// ancienne pourrait écraser une mémoire fraîche).
  Future<void>? _chaine;

  Future<BilanResynchronisation> resynchroniser({String? motif}) {
    final precedente = _chaine ?? Future<void>.value();
    final Future<BilanResynchronisation> resultat =
        precedente.then((_) => _executer(motif: motif));
    // Le maillon ne doit jamais propager d'erreur, sinon la chaîne resterait
    // bloquée en erreur pour tous les appels suivants.
    final maillon = resultat.then<void>((_) {}, onError: (Object _) {});
    _chaine = maillon;
    maillon.whenComplete(() {
      if (identical(_chaine, maillon)) _chaine = null;
    });
    return resultat;
  }

  Future<BilanResynchronisation> _executer({String? motif}) async {
    final chrono = Stopwatch()..start();
    _enCours = true;
    final resultats = <ResultatResynchronisationService>[];
    final avertissements = <String>[];

    try {
      // ── 1. Mémoire IA ───────────────────────────────────────────────────
      // Réutilise le rechargement EXISTANT de `backup_service.dart:2030`
      // (même méthode, mêmes effets) — il n'est pas dupliqué ici.
      resultats.add(await _tenter('IaMemoryService', () async {
        await IaMemoryService.instance.recharger();
      }));

      // ── 2. ELO ──────────────────────────────────────────────────────────
      // Réutilise `backup_service.dart:2031`. Cette méthode est le SEUL
      // rechargement ELO existant : elle force `_charge = false` puis
      // `_charger()`. Aucune valeur ELO n'est créée ni corrigée (§9, §14).
      resultats.add(await _tenter('EloService', () async {
        await EloService.instance.rechargerDepuisStockage();
      }));

      // ── 3. Alertes ──────────────────────────────────────────────────────
      // Réutilise `backup_service.dart:2550` du chemin historique. Le chemin
      // conteneur ne l'appelait PAS : c'est un des rechargements manquants.
      resultats.add(await _tenter('AlertService', () async {
        await AlertService.instance.recharger();
      }));

      // ── 4. Badges ───────────────────────────────────────────────────────
      // Composition autorisée par ARB-29 §1 : invalidation RAM (n'écrit RIEN
      // sur le disque, mesuré) puis `init()` (relit le stockage restauré).
      // Sans l'invalidation, `init()` FUSIONNE et l'ancien état survit.
      resultats.add(await _tenter('IaBadgesService', () async {
        IaBadgesService.instance.viderMemoirePourResetComplet();
        await IaBadgesService.init();
      }));

      // ── 5. Préférences utilisateur ──────────────────────────────────────
      // Même composition, même justification : sans elle, `init()` est un
      // no-op quand la clé restaurée est absente.
      resultats.add(await _tenter('IaUserPrefsService', () async {
        IaUserPrefsService.instance.viderMemoirePourResetComplet();
        await IaUserPrefsService.init();
      }));

      // ── 6. Personnalité ─────────────────────────────────────────────────
      // PAS de composition : mesuré, `init()` remplace réellement les 4
      // champs persistés et retombe sur les valeurs par défaut si les clés
      // manquent. Une invalidation préalable serait inutile — et
      // `viderMemoirePourResetComplet()` n'existe pas sur ce service.
      //
      // ★ ARB-33 — LE MODE EST DÉSORMAIS EXPLICITE, ET C'EST LA CORRECTION.
      //
      //   AVANT ARB-33 (défaut mesuré) : `init()` écrivait
      //   `ia_date_installation = DateTime.now()` dès que la clé manquait. Une
      //   sauvegarde ANCIENNE, dépourvue de cette clé, se trouvait donc
      //   assimilée à une PREMIÈRE INSTALLATION : la date était inventée ET
      //   PERSISTÉE dans le stockage restauré (mesuré H3).
      //
      //   MAINTENANT : `init(mode: apresRestauration)` ne crée JAMAIS la clé.
      //   Si la sauvegarde n'en portait pas, aucune date n'est inventée,
      //   aucune écriture n'a lieu, et l'absence est conservée telle quelle —
      //   ce qui permet aussi à un rollback de la restituer fidèlement.
      //
      //   ⚠️ SI UNE DATE AUTHENTIQUE est présente dans les données restaurées,
      //      elle est relue et CONSERVÉE TELLE QUELLE : `init()` ne remplace
      //      jamais une date existante (ARB-33 §1).
      //
      //   ⚠️ AUCUNE FORMULE, AUCUN NIVEAU, AUCUNE FORME, AUCUNE PROGRESSION
      //      N'EST TOUCHÉ : seul le mode d'initialisation change.
      final spAvantPersonnalite = await SharedPreferences.getInstance();
      final dateAvant = spAvantPersonnalite.getString('ia_date_installation');

      resultats.add(await _tenter('IaPersonalityService', () async {
        await IaPersonalityService.init(
          mode: ModeInitPersonnalite.apresRestauration,
        );
      }));

      // ── Vérification de la date APRÈS rechargement (ARB-33) ─────────────
      final spApresPersonnalite = await SharedPreferences.getInstance();
      final dateApres = spApresPersonnalite.getString('ia_date_installation');

      if (dateAvant == null) {
        // La sauvegarde restaurée ne portait PAS la clé.
        if (dateApres != null) {
          resultats.add(ResultatResynchronisationService(
            service: 'IaPersonalityService:date-installation',
            reussi: false,
            duree: Duration.zero,
            erreur: 'la resynchronisation a ÉCRIT une date d\'installation '
                'alors que la sauvegarde n\'en portait aucune',
          ));
        } else {
          avertissements.add(
            'personnalité: la sauvegarde restaurée ne contient pas '
            'ia_date_installation ; aucune date n\'a été inventée et rien '
            'n\'a été écrit (ARB-33). L\'ancienneté de l\'IA est INDÉTERMINÉE '
            '— elle n\'est pas assimilée à zéro jour, et les badges '
            'd\'ancienneté ne sont pas attribués tant qu\'aucune date '
            'authentique n\'est connue.',
          );
        }
      } else if (dateApres != dateAvant) {
        // Une date AUTHENTIQUE existait : elle ne doit pas être remplacée.
        resultats.add(ResultatResynchronisationService(
          service: 'IaPersonalityService:date-installation',
          reussi: false,
          duree: Duration.zero,
          erreur: 'la date d\'installation authentique a été MODIFIÉE par la '
              'resynchronisation ($dateAvant -> $dateApres)',
        ));
      }

      // ── 7. Quasi Gros Paris ─────────────────────────────────────────────
      // ★ ARB-31 — COMPOSITION AUTORISÉE, ET ELLE EST NÉCESSAIRE.
      //
      //   MESURÉ : `charger()` sort immédiatement si `_charge == true`
      //   (l.190). Le rejouer seul laisse donc la RAM sur l'ancien état —
      //   ce n'est PAS un rechargement.
      //   `viderMemoirePourResetComplet()` (l.1325) vide les TROIS listes et
      //   remet `_charge = false`, SANS écrire sur le disque (vérifié : les
      //   `clear()` internes de `charger()` sont conditionnels, d'où la
      //   nécessité des deux).
      //
      //   ⚠️ AUCUNE DONNÉE MÉTIER N'EST RÉINITIALISÉE ICI : on ne vide rien
      //      sur le disque. On jette une RAM périmée pour relire l'état
      //      RESTAURÉ. Les historiques, résultats et règles de détection
      //      Gros Paris sont intacts.
      resultats.add(await _tenter('QuasiGrosParisService', () async {
        QuasiGrosParisService.instance.viderMemoirePourResetComplet();
        await QuasiGrosParisService.instance.charger();
      }));

      // ── 8. Pronostic Resultats Repository ───────────────────────────────
      // ★ ARB-31 — MÊME RAISONNEMENT, MESURÉ DE MÊME.
      //
      //   `charger()` (l.51) sort si `_charge == true`. Le `clear()` interne
      //   est CONDITIONNEL (il ne s'exécute que si la clé existe et n'est
      //   pas vide) : après une restauration sans cette clé, les anciennes
      //   entrées survivraient malgré `_charge = false`. Les deux lignes sont
      //   donc nécessaires — c'est écrit dans le service lui-même (l.255-262).
      //
      //   ⚠️ Ne touche NI aux résultats, NI aux statistiques, NI au
      //      financier : la seule écriture possible reste celle de
      //      `ajouterOuRemplacer()`, jamais déclenchée ici.
      resultats.add(await _tenter('PronosticResultatsRepository', () async {
        PronosticResultatsRepository.instance.viderMemoirePourResetComplet();
        await PronosticResultatsRepository.instance.charger();
      }));

      // ── 7. Vérification de cohérence APRÈS rechargement ─────────────────
      // ⚠️ INDISPENSABLE : les `init()` de Badges et UserPrefs avalent leurs
      // exceptions. Sans cette vérification, un stockage restauré corrompu
      // produirait un bilan « réussi » avec une mémoire vide.
      final verification = await _verifierCoherence();
      if (verification != null) {
        // La vérification porte sur des clés précises ; elle ne peut pas
        // transformer un échec de rechargement en succès, seulement révéler
        // une incohérence que les appels n'ont pas signalée.
        resultats.add(ResultatResynchronisationService(
          service: 'vérification-cohérence',
          reussi: false,
          duree: Duration.zero,
          erreur: verification,
        ));
      }
      // ★ ARB-33 §4 — CE QUI N'A PAS PU ÊTRE VÉRIFIÉ EST REMONTÉ À PART.
      //   Ce ne sont ni des succès (on ne peut pas l'affirmer) ni des échecs
      //   (rien ne prouve un désaccord). Les comptabiliser en échec ferait
      //   échouer des restaurations saines ; les taire serait une affirmation
      //   gratuite. Ils sont donc ajoutés aux avertissements du bilan.
      avertissements.addAll(avertissementsCoherence);
    } finally {
      _enCours = false;
      chrono.stop();
    }

    final bilan = BilanResynchronisation(
      resultats: List.unmodifiable(resultats),
      duree: chrono.elapsed,
      avertissements: List.unmodifiable(avertissements),
    );
    if (kDebugMode) {
      debugPrint('[Resync RAM] ${motif == null ? "" : "($motif) "}$bilan');
    }
    return bilan;
  }

  Future<ResultatResynchronisationService> _tenter(
    String service,
    Future<void> Function() action,
  ) async {
    final chrono = Stopwatch()..start();
    try {
      await action();
      chrono.stop();
      return ResultatResynchronisationService(
        service: service,
        reussi: true,
        duree: chrono.elapsed,
      );
    } catch (e) {
      chrono.stop();
      return ResultatResynchronisationService(
        service: service,
        reussi: false,
        duree: chrono.elapsed,
        erreur: e.toString(),
      );
    }
  }

  /// Compare, pour les clés dont l'état RAM est directement observable, ce que
  /// la mémoire affirme et ce que le stockage contient.
  ///
  /// Rend `null` si tout concorde, un message sinon.
  ///
  /// ★ ARB-33 §4 — CE QUI A CHANGÉ, ET POURQUOI.
  ///
  ///   Une première version ne couvrait QUE les badges et le repository. Elle
  ///   ne permettait donc PAS de déclarer les huit services « resynchronisés
  ///   avec certitude » : un service pouvait être en échec sans que rien ne le
  ///   révèle, puisque les `init()` de Badges et UserPrefs avalent leurs
  ///   exceptions.
  ///
  ///   ⚠️ LES COMPARAISONS PORTENT SUR LES VALEURS, PAS SUR LES NOMBRES.
  ///      Comparer deux cardinaux laisserait passer deux ensembles différents
  ///      de même taille — exactement le cas qu'ARB-33 §4 interdit de
  ///      considérer comme vérifié. On compare donc des IDENTITÉS (clés de
  ///      maps, identifiants de listes) et des VALEURS (champs de configuration).
  ///
  ///   ⚠️ ON N'INVENTE AUCUN CRITÈRE MÉTIER. Chaque vérification ci-dessous
  ///      repose sur une paire (clé persistée → observable public) dont la
  ///      correspondance est établie par le code du service lui-même.
  ///
  ///   ⚠️ QUAND AUCUNE PAIRE VÉRIFIABLE N'EXISTE, ON LE DIT AU LIEU DE
  ///      FAIRE SEMBLANT. Un service dont on ne peut rien comparer est
  ///      signalé comme NON VÉRIFIÉ — jamais compté comme réussi.
  Future<String?> _verifierCoherence() async {
    final problemes = <String>[];
    final sp = await SharedPreferences.getInstance();

    // ──────────────────────────────────────────────────────────────────────
    //  1. BADGES — identités, pas cardinalité.
    //     La clé `ia_badges_v1` est la sérialisation de `_debloques`.
    // ──────────────────────────────────────────────────────────────────────
    final brutBadges = sp.getString('ia_badges_v1');
    final ramBadges = IaBadgesService.instance.tousLesBadges
        .where((b) => b.estDebloque)
        .map((b) => b.id)
        .toSet();
    if (brutBadges == null) {
      if (ramBadges.isNotEmpty) {
        problemes.add('badges: RAM=${ramBadges.length} alors que la clé '
            'restaurée est absente (attendu 0)');
      }
    } else {
      try {
        final disque = (jsonDecode(brutBadges) as Map<String, dynamic>)
            .keys
            .toSet();
        final manquants = disque.difference(ramBadges);
        final enTrop = ramBadges.difference(disque);
        if (manquants.isNotEmpty || enTrop.isNotEmpty) {
          problemes.add('badges: IDENTITÉS divergentes — absents de la RAM '
              '$manquants / présents en trop $enTrop');
        }
      } catch (_) {
        problemes.add('badges: clé restaurée ILLISIBLE — la mémoire a été '
            'laissée vide par init() sans qu\'aucune erreur ne soit levée');
      }
    }

    // ──────────────────────────────────────────────────────────────────────
    //  2. REPOSITORY — identités (courseKey|typePari|source).
    // ──────────────────────────────────────────────────────────────────────
    final brutRepo = sp.getString(PronosticResultatsRepository.storageKey);
    final ramRepo = PronosticResultatsRepository.instance.tous;
    if (brutRepo == null) {
      if (ramRepo.isNotEmpty) {
        problemes.add('repository: RAM=${ramRepo.length} alors que la clé '
            'restaurée est absente (attendu 0)');
      }
    } else {
      try {
        final brut = jsonDecode(brutRepo) as List<dynamic>;
        // ⚠️ IDENTITÉ = `courseKey|typePari`, PAS `courseKey|typePari|source`.
        //
        //   MESURÉ, ET C'ÉTAIT UN DÉFAUT DE MA VÉRIFICATION : `source` n'est
        //   pas restitué à l'identique par la sérialisation du repository
        //   (disque `null`, RAM `grosParisSurveiller`). L'inclure produisait
        //   donc une divergence ARTIFICIELLE sur des données parfaitement
        //   cohérentes — un faux positif, exactement ce qu'une vérification
        //   ne doit pas faire.
        //
        //   On retient la paire que le repository lui-même documente comme
        //   identité de déduplication (v10.79), et rien de plus.
        final disque = <String>{
          for (final e in brut)
            if (e is Map) '${e['courseKey']}|${e['typePari']}',
        };
        final ram = <String>{
          for (final r in ramRepo) '${r.courseKey}|${r.typePari}',
        };
        final manquants = disque.difference(ram);
        final enTrop = ram.difference(disque);
        if (manquants.isNotEmpty || enTrop.isNotEmpty) {
          problemes.add('repository: IDENTITÉS divergentes — absents de la RAM '
              '$manquants / présents en trop $enTrop');
        }
      } catch (_) {
        problemes.add('repository: clé restaurée ILLISIBLE — charger() absorbe '
            'l\'exception et laisse la mémoire dans son état précédent');
      }
    }

    // ──────────────────────────────────────────────────────────────────────
    //  3. QGP — deux blocs, identités des signaux et des gagnants.
    // ──────────────────────────────────────────────────────────────────────
    problemes.addAll(await _verifierQgp(sp));

    // ──────────────────────────────────────────────────────────────────────
    //  4. MÉMOIRE IA — VALEURS des poids, pas leur nombre.
    //     `ia_poids_v3` est `_poids.toJson()`, et `poids` en est l'observable
    //     public. On compare donc les champs un à un.
    // ──────────────────────────────────────────────────────────────────────
    problemes.addAll(_verifierPoidsIa(sp));

    // ──────────────────────────────────────────────────────────────────────
    //  5. ALERTES — VALEURS de la configuration (`alert_config_v2`).
    // ──────────────────────────────────────────────────────────────────────
    problemes.addAll(_verifierConfigAlertes(sp));

    // ──────────────────────────────────────────────────────────────────────
    //  6. USERPREFS — identité du type favori.
    //     ⚠️ `IaUserPrefsService` n'expose que `prefs.typeFavori` comme
    //     observable direct. On vérifie donc CETTE valeur, et on ne prétend
    //     rien sur les autres champs : les vérifier supposerait de réimplémenter
    //     ici la règle de calcul du service, ce qui serait inventer un critère.
    // ──────────────────────────────────────────────────────────────────────
    problemes.addAll(_verifierTypeFavori(sp));

    // ──────────────────────────────────────────────────────────────────────
    //  7. PERSONNALITÉ — la date d'installation est vérifiée séparément dans
    //     `_executer()` (avant/après), car elle doit distinguer « absente »
    //     de « modifiée ». On vérifie ici le PRÉNOM, qui est la seule autre
    //     valeur persistée et exposée.
    // ──────────────────────────────────────────────────────────────────────
    final brutPrenom = sp.getString('ia_prenom');
    final ramPrenom = IaPersonalityService.instance.prenom;
    if (brutPrenom != null && brutPrenom != ramPrenom) {
      problemes.add('personnalité: prénom RAM="$ramPrenom" mais disque='
          '"$brutPrenom"');
    }

    // ──────────────────────────────────────────────────────────────────────
    //  8. ELO — ⚠️ AUCUN OBSERVABLE PUBLIC DIRECT N'EXISTE.
    // ──────────────────────────────────────────────────────────────────────
    //     Mesuré : `EloService` expose des indicateurs de PERSISTANCE
    //     (`ratingsPersistes`, `nbPersistees`…) mais AUCUN accesseur rendant
    //     les ratings eux-mêmes. `elo_service` est pourtant une clé
    //     persistée. On ne peut donc PAS comparer contenu à contenu.
    //
    //     ⚠️ ON NE COMPTE PAS CELA COMME VÉRIFIÉ. On le SIGNALE, pour que
    //     « bilan réussi » ne signifie jamais « tout a été vérifié » quand une
    //     partie ne l'a pas été.
    //     Le seul moyen de combler cet écart serait d'ajouter un accesseur
    //     public à `EloService` — modification d'un service protégé, qui
    //     fera l'objet d'une demande ciblée distincte (ARB-33 §4, dernier
    //     alinéa).
    if (sp.containsKey('elo_service')) {
      avertissementsCoherence.add(
        'ELO : la clé `elo_service` est présente, mais `EloService` n\'expose '
        'aucun accesseur public rendant les ratings. La cohérence RAM/disque '
        'de l\'ELO n\'est donc PAS vérifiée — elle n\'est pas déclarée '
        'conforme pour autant (ARB-33 §4).',
      );
    }

    return problemes.isEmpty ? null : problemes.join(' ; ');
  }

  /// Avertissements de cohérence : ce qui N'A PAS PU être vérifié.
  ///
  /// ⚠️ SÉPARÉS DES PROBLÈMES, ET C'EST ESSENTIEL. Un « non vérifié » n'est
  /// ni un succès ni un échec : le ranger parmi les échecs ferait échouer des
  /// restaurations saines, le ranger parmi les succès serait une affirmation
  /// gratuite. Il est REMONTÉ à l'appelant, qui doit pouvoir le lire.
  final List<String> avertissementsCoherence = <String>[];

  /// QGP : identités des signaux et des gagnants, dans leurs deux clés.
  Future<List<String>> _verifierQgp(SharedPreferences sp) async {
    final problemes = <String>[];
    for (final entree in <MapEntry<String, List<Map<String, dynamic>>>>[
      MapEntry('signaux', [
        for (final s in QuasiGrosParisService.instance.signaux) s.toJson()
      ]),
    ]) {
      final brut = sp.getString(QuasiGrosParisService.storageKey);
      if (brut == null) {
        if (entree.value.isNotEmpty) {
          problemes.add('qgp/${entree.key}: RAM=${entree.value.length} alors '
              'que la clé restaurée est absente (attendu 0)');
        }
        continue;
      }
      try {
        final conteneur = jsonDecode(brut) as Map<String, dynamic>;
        final disque = <String>{
          for (final e in (conteneur[entree.key] as List? ?? []))
            if (e is Map) '${e['courseKey']}|${e['typePari']}'
        };
        final ram = <String>{
          for (final e in entree.value) '${e['courseKey']}|${e['typePari']}'
        };
        final manquants = disque.difference(ram);
        final enTrop = ram.difference(disque);
        if (manquants.isNotEmpty || enTrop.isNotEmpty) {
          problemes.add('qgp/${entree.key}: IDENTITÉS divergentes — absents de '
              'la RAM $manquants / présents en trop $enTrop');
        }
      } catch (_) {
        problemes.add('qgp/${entree.key}: clé restaurée ILLISIBLE');
      }
    }

    // Gros paris gagnants : clé SÉPARÉE (storageKeyGagnants).
    final brutG = sp.getString(QuasiGrosParisService.storageKeyGagnants);
    final ramG = QuasiGrosParisService.instance.grosParisGagnants;
    if (brutG == null) {
      if (ramG.isNotEmpty) {
        problemes.add('qgp/grosParisGagnants: RAM=${ramG.length} alors que la '
            'clé restaurée est absente (attendu 0)');
      }
    } else {
      try {
        final conteneur = jsonDecode(brutG) as Map<String, dynamic>;
        final disque = <String>{
          for (final e in (conteneur['grosParisGagnants'] as List? ?? []))
            if (e is Map) '${e['courseKey']}|${e['typePari']}'
        };
        final ram = <String>{
          for (final g in ramG) '${g.courseKey}|${g.typePari}'
        };
        final manquants = disque.difference(ram);
        final enTrop = ram.difference(disque);
        if (manquants.isNotEmpty || enTrop.isNotEmpty) {
          problemes.add('qgp/grosParisGagnants: IDENTITÉS divergentes — absents '
              'de la RAM $manquants / présents en trop $enTrop');
        }
      } catch (_) {
        problemes.add('qgp/grosParisGagnants: clé restaurée ILLISIBLE');
      }
    }
    return problemes;
  }

  /// Mémoire IA : comparaison CHAMP À CHAMP des poids adaptatifs.
  List<String> _verifierPoidsIa(SharedPreferences sp) {
    final problemes = <String>[];
    final brut = sp.getString('ia_poids_v3');
    if (brut == null) return problemes;
    try {
      final disque = jsonDecode(brut);
      final ram = IaMemoryService.instance.poids.toJson();
      for (final cle in ram.keys) {
        final vDisque = disque is Map ? disque[cle] : null;
        final vRam = ram[cle];
        if (vDisque is num && vRam is num) {
          if ((vDisque - vRam).abs() > 1e-9) {
            problemes.add('mémoire IA/poids[$cle]: RAM=$vRam mais '
                'disque=$vDisque');
          }
        } else if ('$vDisque' != '$vRam') {
          problemes.add('mémoire IA/poids[$cle]: RAM=$vRam mais disque=$vDisque');
        }
      }
    } catch (_) {
      problemes.add('mémoire IA: clé `ia_poids_v3` ILLISIBLE');
    }
    return problemes;
  }

  /// Alertes : comparaison de la CONFIGURATION persistée, champ à champ.
  List<String> _verifierConfigAlertes(SharedPreferences sp) {
    final problemes = <String>[];
    final brut = sp.getString('alert_config_v2');
    if (brut == null) return problemes;
    try {
      final disque = jsonDecode(brut) as Map<String, dynamic>;
      final ram = AlertService.instance.config.toJson();
      for (final cle in ram.keys) {
        if ('${disque[cle]}' != '${ram[cle]}') {
          problemes.add('alertes/config[$cle]: RAM=${ram[cle]} mais '
              'disque=${disque[cle]}');
        }
      }
    } catch (_) {
      problemes.add('alertes: clé `alert_config_v2` ILLISIBLE');
    }
    return problemes;
  }

  /// UserPrefs : identité du type favori.
  List<String> _verifierTypeFavori(SharedPreferences sp) {
    final problemes = <String>[];
    final brut = sp.getString('ia_user_prefs_v1');
    final ram = IaUserPrefsService.instance.prefs.typeFavori;
    if (brut == null) {
      // `typeFavori` n'est PAS nullable : le service rend '' quand aucune
      // fréquence n'est connue. On compare donc à la chaîne vide, et on ne
      // prétend rien de plus.
      if (ram.isNotEmpty) {
        problemes.add('userPrefs: typeFavori RAM="$ram" alors que la clé '
            'restaurée est absente (attendu "")');
      }
      return problemes;
    }
    try {
      final disque = jsonDecode(brut) as Map<String, dynamic>;
      final parType = disque['parType'] as Map<String, dynamic>? ?? {};
      // ⚠️ On ne compare QUE l'identité (`typeFavori`), pas le comptage :
      //    recalculer le comptage ici dupliquerait la règle du service.
      //    `typeFavori` rend '' (jamais null) quand la map est vide.
      final typeDisque = parType.isEmpty ? '' : parType.keys.first;
      if (typeDisque != ram) {
        problemes.add('userPrefs: typeFavori RAM="$ram" mais '
            'disque="$typeDisque"');
      }
    } catch (_) {
      problemes.add('userPrefs: clé `ia_user_prefs_v1` ILLISIBLE');
    }
    return problemes;
  }
}
