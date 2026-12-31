// ═══════════════════════════════════════════════════════════════════════════
//  PronosticResultatsRepository — Singleton persistant v10.79
//
//  Clé SharedPreferences : 'pronostic_resultats_repository_v2'
//
//  Responsabilités :
//    • Stocker les PronosticResultatUtilisateur (gros paris — tous types dérivés)
//    • ajouterOuRemplacer() : idempotent, clé courseKey+typePari+source
//    • dedoublonnerParCourseTypeSource() : 1 entrée par (course × type × source)
//    • Lecture seule depuis l'extérieur (stats utilisateur, Calendrier, IA Stats)
//
//  ★ v10.79 : déduplication courseKey+typePari+source (remplace courseKey seul)
//  Permet à Tiercé / Quarté+ / Quinté+ d'une même course d'exister séparément.
//
//  RÈGLE ABSOLUE : utilisableApprentissage = false pour grosParisSurveiller
//  — ces données ne doivent JAMAIS alimenter le gradient descent.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'coordination_restauration.dart'; // ★ ARB-34

import '../models/pronostic_resultat_utilisateur.dart';
// ignore: unused_import — prioritePari conservé pour rétrocompat éventuelle
import '../models/quasi_gros_paris_models.dart' show prioritePari;

class PronosticResultatsRepository {
  PronosticResultatsRepository._();
  static final instance = PronosticResultatsRepository._();

  static const String storageKey = 'pronostic_resultats_repository_v2';

  final List<PronosticResultatUtilisateur> _items = [];
  bool _charge = false;

  // ── ★ BLOC 3 / LOT 6 — A38 (D3) : ISSUE DE LA LECTURE DU DÉPÔT ──────────
  //
  //   DÉFAUT MESURÉ (contrôle indépendant, 4 contre-épreuves) : `charger()`
  //   absorbait l'exception, mettait `_charge = true` et laissait `_items`
  //   tel quel. L'appelant croyait donc à un dépôt VIDE, ajoutait son
  //   résultat et `_sauvegarder()` RÉÉCRIVAIT la clé : le blob original
  //   (seule copie des résultats de l'utilisateur) était DÉFINITIVEMENT
  //   perdu. La perte était silencieuse.
  //
  //   `_issueLecture` sépare trois faits que `tous` ne distingue pas :
  //     · `vide`     — la clé est absente / vide : VRAI dépôt vide ;
  //     · `valide`   — la clé est décodée, toutes les entrées sont lisibles ;
  //     · `partielle`— la clé est décodée mais au moins une entrée est
  //                    illisible : des données sont PERDUES à la lecture ;
  //     · `echec`    — la clé n'est pas décodable (JSON invalide, mauvais
  //                    type, exception du magasin).
  //
  //   ⚠️ `_items` continue d'être rempli « au mieux » comme avant : aucune
  //      règle de lecture ne change. Ce qui change, c'est que l'issue est
  //      CONNUE et qu'un ajout refuse d'écraser un dépôt non lisible.
  IssueLectureRepository _issueLecture = IssueLectureRepository.vide;
  IssueLectureRepository get issueLecture => _issueLecture;

  Object? _erreurLecture;
  /// Motif de l'issue non saine (`null` quand la lecture est saine).
  Object? get erreurLecture => _erreurLecture;

  /// Vrai seulement si le dépôt a été lu ENTIÈREMENT (vide ou valide).
  /// Seul un dépôt dans cet état peut être réécrit sans perte.
  bool get lectureUtilisable =>
      _issueLecture == IssueLectureRepository.vide ||
      _issueLecture == IssueLectureRepository.valide;

  // ── Accès lecture seule ────────────────────────────────────────────────
  List<PronosticResultatUtilisateur> get tous =>
      List.unmodifiable(_items);

  List<PronosticResultatUtilisateur> get gagnants =>
      List.unmodifiable(_items.where((e) => e.gagnant).toList());

  List<PronosticResultatUtilisateur> get utilisablesStats =>
      List.unmodifiable(
          _items.where((e) => e.utilisableStatsUtilisateur).toList());

  // ══════════════════════════════════════════════════════════════════════
  //  PERSISTENCE
  // ══════════════════════════════════════════════════════════════════════

  Future<void> charger() async {
    // ★ D3 : un dépôt dont la lecture a ÉCHOUÉ n'est pas un cache valide.
    //   Une nouvelle tentative légitime doit pouvoir relire une source
    //   RÉPARÉE (sans quoi l'application resterait indisponible pour toujours,
    //   ou écrirait sur un dépôt illisible). Aucune boucle automatique : c'est
    //   l'appelant qui décide de réessayer.
    if (_charge && lectureUtilisable) return;
    try {
      final prefs = await SharedPreferences.getInstance();

      // ★ D3 — relire le MAGASIN, pas le cache du greffon : après une lecture
      //   en échec, le cache peut encore porter la valeur illisible, et un
      //   dépôt RÉPARÉ ne serait jamais vu. `reload()` est une lecture seule.
      if (_charge && !lectureUtilisable) {
        try {
          await prefs.reload();
        } catch (e) {
          if (kDebugMode) {
            debugPrint('[PronosticRepo] ⚠️ relecture du magasin impossible : $e');
          }
        }
      }
      final raw = prefs.getString(storageKey);
      if (raw == null || raw.isEmpty) {
        // VRAI dépôt vide : aucune clé, ou clé vide. C'est le seul cas où un
        // ajout ultérieur n'écrase rien — et il doit être DISTINGUÉ d'une
        // lecture impossible (D3).
        _items.clear();
        _issueLecture = IssueLectureRepository.vide;
        _erreurLecture = null;
        if (kDebugMode) {
          debugPrint('[PronosticRepo] Chargé : ${_items.length} résultats (clé absente/vide)');
        }
        _charge = true;
        return;
      }

      final list = json.decode(raw) as List; // JSON null n’est pas une liste.
      _items.clear();

      final illisibles = <String>[];
      for (final item in list) {
        try {
          _items.add(PronosticResultatUtilisateur.fromJson(
              item as Map<String, dynamic>));
        } catch (e) {
          // L'entrée illisible est CONSIGNÉE, plus seulement journalisée :
          // une donnée perdue à la lecture n'est pas une absence (D3).
          illisibles.add('$e');
          if (kDebugMode) {
            debugPrint('[PronosticRepo] item corrompu ignoré: $e');
          }
        }
      }

      if (illisibles.isEmpty) {
        _issueLecture = IssueLectureRepository.valide;
        _erreurLecture = null;
      } else {
        _issueLecture = IssueLectureRepository.partielle;
        _erreurLecture = StateError(
            '${illisibles.length} entrée(s) illisible(s) à la lecture du dépôt '
            '(${illisibles.first})');
      }

      if (kDebugMode) {
        debugPrint('[PronosticRepo] Chargé : ${_items.length} résultats '
            '(${_issueLecture.name})');
      }
      _charge = true;
    } catch (e) {
      if (kDebugMode) debugPrint('[PronosticRepo] Erreur chargement: $e');
      // ★ D3 : la lecture a ÉCHOUÉ. Ce n'est pas « dépôt vide ». La clé
      //   originale n'est PAS touchée ici, et aucun ajout ne pourra l'écraser
      //   tant que la lecture reste en échec.
      _issueLecture = IssueLectureRepository.echec;
      _erreurLecture = e;
      _charge = true; // ne jamais bloquer le démarrage
    }
  }

  /// Relit l'issue de lecture SANS bloquer sur le cache `_charge`.
  ///
  /// Utile aux chemins de migration qui doivent savoir si le dépôt cible est
  /// exploitable AVANT d'y écrire, sans pour autant relire le magasin.
  Future<IssueLectureRepository> verifierLecture() async {
    await charger();
    return _issueLecture;
  }

  /// ★ D3 — garde de lecture du dépôt cible, à consommer AVANT toute écriture
  /// qui pourrait l'écraser (recalcul partagé QGP, alimentation suite IA).
  ///
  /// Rend `null` si le dépôt est exploitable (vide ou valide), sinon une cause
  /// précise. Aucune mutation, aucune écriture : seule la lecture est évaluée.
  Future<Object?> causeDepotInexploitable() async {
    await charger();
    if (lectureUtilisable) return null;
    return _erreurLecture ??
        StateError('dépôt des résultats ${_issueLecture.name} : lecture non '
            'exploitable');
  }

  /// ★★ MANDAT 23/12 (audit exhaustif, priorité 1) — TG69.
  ///
  /// DÉFAUT MESURÉ : `await prefs.setString(storageKey, encoded);` jetait le
  /// booléen rendu par le magasin (`false` = refus, SANS exception) et
  /// `_sauvegarder()` rendait `void`. Conséquence mesurée (témoin TG69) :
  ///     [TG69] enRam=true | surDisque=false | tous=1
  ///     [TG69] après redémarrage simulé : tous=0
  /// Le résultat était annoncé présent, absent du disque, et disparaissait au
  /// redémarrage SANS aucun signalement — perte silencieuse.
  ///
  /// CORRECTION : le booléen est CONSULTÉ et RENDU. L'appelant décide (ici :
  /// remise de la RAM à l'état d'avant la mutation, qui est celui du disque,
  /// et incrément d'un compteur observable). Même patron que
  /// `EloService._executerSauvegarde` (`EtatPersistanceElo`).
  Future<bool> _sauvegarder() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = json.encode(
          _items.map((e) => e.toJson()).toList());
      final bool ok = await prefs.setString(storageKey, encoded);
      if (!ok) {
        _nbRefuseesStockage++;
        if (kDebugMode) {
          debugPrint('[PronosticRepo] ⚠️ Sauvegarde REFUSÉE par le stockage '
              'sur `$storageKey` — persistance NON CONFIRMÉE');
        }
      }
      return ok;
    } catch (e) {
      _derniereErreurEcriture = e;
      if (kDebugMode) debugPrint('[PronosticRepo] Erreur sauvegarde: $e');
      return false;
    }
  }

  /// Nombre de refus d'écriture du magasin (retour `false` ou exception)
  /// constatés sur `_sauvegarder()`. Observable, jamais silencieux.
  int _nbRefuseesStockage = 0;
  int get nbRefuseesStockage => _nbRefuseesStockage;

  Object? _derniereErreurEcriture;
  Object? get derniereErreurEcriture => _derniereErreurEcriture;

  // ══════════════════════════════════════════════════════════════════════
  //  ajouterOuRemplacer — idempotent, clé courseKey+typePari+source
  //  ★ v10.79 : ne garde plus 1 seul pari par course.
  //  Chaque (course × type × source) est une entrée distincte.
  //  Permet Tiercé / Quarté+ / Quinté+ de la même course dans les stats.
  // ══════════════════════════════════════════════════════════════════════

  /// ★ BLOC 3 / LOT 6 — A38 : ISSUE EXPLICITE D'UNE ÉCRITURE DANS LE REPOSITORY.
  ///
  /// ── POURQUOI CE TYPE EXISTE ──────────────────────────────────────────────
  ///
  /// `ajouterOuRemplacer()` rend `Future<void>` depuis sa création. Un refus
  /// de la coordination (période de restauration) OU un refus du magasin
  /// (`setString` → `false`, RAM réalignée sur le disque) se traduit donc par
  /// un `await` qui RETOURNE NORMALEMENT — indistinguable d'une écriture
  /// acceptée. L'appelant qui doit décider « la migration est-elle
  /// réellement persistée ? » n'a aucun moyen de le savoir : il compte les
  /// éléments, ou il consulte un drapeau, ce que la consigne §2.2 interdit.
  ///
  /// ⚠️ CE TYPE NE CHANGE AUCUNE RÈGLE : il ne fait que NOMMER l'issue que le
  ///    corps calculait déjà (`ecrite` / `!ecrite` / report par coordination).
  ///
  /// ⚠️ LE CONTRAT `Future<void> ajouterOuRemplacer()` EST MAINTENU pour tous
  ///    les appelants historiques (écrans, backup, resynchronisation) : ils
  ///    continuent d'ignorer l'issue, exactement comme avant.
  ///
  ///   · [ajoutee]              — écriture ACCEPTÉE par le magasin, RAM = disque.
  ///   · [refuseeParCoordination] — aucun résultat ajouté, aucune écriture :
  ///                              période de restauration ouverte.
  ///   · [refuseeParMagasin]     — magasin refusé (`false` ou exception) :
  ///                              RAM remise à l'état du disque.
  Future<IssueAjoutResultat> ajouterOuRemplacerAvecIssue(
      PronosticResultatUtilisateur item) async {
    // ★ ARB-34 — AUTORISATION AVANT TOUTE MUTATION RAM.
    //
    //   MESURÉ : `_items.removeWhere` puis `_items.add` puis `clear/addAll`
    //   précèdent `_sauvegarder()` SANS frontière asynchrone. Une garde dans
    //   `_sauvegarder()` serait trop tardive : le résultat serait en RAM et
    //   jamais persisté, donc perdu au redémarrage suivant (défaut mesuré par
    //   ARB-30 sur les badges).
    //
    //   ⚠️ RÉENTRANCE : cette méthode est appelée par
    //      `QGP.recalculerGrosParisHistorique`, qui détient déjà une
    //      autorisation. La réentrance par zone la reconnaît et n'ouvre PAS de
    //      seconde écriture en vol — sans quoi `suspendre()` attendrait une
    //      écriture qui attend sa propre autorisation (interblocage).
    return CoordinationRestauration.instance.executerEcriture<IssueAjoutResultat>(
      operation: 'Repo.ajouterOuRemplacer',
      lorsqueRefuse: () {
        if (kDebugMode) {
          debugPrint('[PronosticRepo] ajouterOuRemplacer REPORTÉ : '
              'restauration en cours — aucune mutation, aucune écriture');
        }
        // ⚠️ Aucun résultat n'a été ajouté. On ne lève pas : l'appelant
        //    (`recalculerHistorique`, import, écrans) n'a pas à traiter un
        //    échec qui n'en est pas un — l'opération est seulement reportée.
        //    ★ A38 : le report est désormais NOMMÉ, plus confondu avec
        //      une écriture acceptée.
        return IssueAjoutResultat.refuseeParCoordination;
      },
      action: () async {
        await charger();

        // ★ D3 — GARDE DE LECTURE, PLACÉE AVANT LA PREMIÈRE MUTATION DE
        //   `_items`.
        //
        //   MESURÉ (contrôle indépendant) : `charger()` avalait l'exception et
        //   laissait `_items` vide. L'ajout ci-dessous, puis `_sauvegarder()`,
        //   RÉÉCRIVAIENT la clé : le blob original était DÉFINITIVEMENT
        //   perdu, remplacé par une liste d'un seul élément. Les 4
        //   contre-épreuves le démontrent sur les 4 migrations.
        //
        //   Ici, un dépôt dont la lecture n'est pas ENTIÈRE (échec ou
        //   partielle) refuse l'écriture : la valeur brute reste intacte, et
        //   l'issue remonte jusqu'à la migration, qui ne consomme alors aucun
        //   drapeau. Aucun succès par défaut, jamais `ajoutee`.
        if (!lectureUtilisable) {
          if (kDebugMode) {
            debugPrint('[PronosticRepo] ⛔ ajout REFUSÉ — dépôt cible '
                '${_issueLecture.name} : la valeur brute est PRÉSERVÉE '
                '(${_erreurLecture ?? "lecture incomplète"})');
          }
          return IssueAjoutResultat.refuseeDepotIllisible;
        }

        // ★★ MANDAT 23/12 — TG69 : INSTANTANÉ RAM AVANT MUTATION.
        //   Si l'écriture est REFUSÉE par le magasin, la RAM revient à cet
        //   instantané (donc à ce que porte le disque) : RAM = disque, aucune
        //   donnée n'est présentée comme enregistrée alors qu'elle ne l'est pas.
        final List<PronosticResultatUtilisateur> avant =
            List<PronosticResultatUtilisateur>.from(_items);

        // Supprimer le doublon exact (courseKey + typePari + source)
        _items.removeWhere((e) =>
            e.courseKey == item.courseKey &&
            e.typePari  == item.typePari  &&
            e.source    == item.source);

        _items.add(item);

        // ★ v10.79 : déduplication courseKey+typePari+source (pas courseKey seul)
        final dedoublonnes = dedoublonnerParCourseTypeSource(_items);
        _items
          ..clear()
          ..addAll(dedoublonnes);

        final bool ecrite = await _sauvegarder();
        if (!ecrite) {
          // Remise à l'état d'avant : celui que porte réellement le disque.
          _items
            ..clear()
            ..addAll(avant);
          if (kDebugMode) {
            debugPrint('[PronosticRepo] ⛔ écriture REFUSÉE — RAM remise à '
                'l\'état du disque (${_items.length} résultat(s)) : '
                '${item.courseKey} ${item.typePari} NON ajouté');
          }
          return IssueAjoutResultat.refuseeParMagasin;
        }

        if (kDebugMode) {
          debugPrint('[PronosticRepo] ajouterOuRemplacer: '
              '${item.courseKey} ${item.typePari} '
              '(${item.gagnant ? "✅ gagnant" : "❌ perdant"}) '
              '— total: ${_items.length}');
        }
        return IssueAjoutResultat.ajoutee;
      },
    );
  }

  /// ★ BLOC 3 / LOT 6 — A38 : CONTRAT HISTORIQUE CONSERVÉ, À L'IDENTIQUE.
  ///
  /// `Future<void>` : aucun appelant existant n'a besoin de l'issue, et aucun
  /// comportement ne change (mêmes mutations, même _sauvegarder(), même
  /// remise en RAM sur refus). Seule la valeur de retour de la variante
  /// [ajouterOuRemplacerAvecIssue] est NOUVELLE.
  Future<void> ajouterOuRemplacer(PronosticResultatUtilisateur item) async {
    await ajouterOuRemplacerAvecIssue(item);
  }

  // ══════════════════════════════════════════════════════════════════════
  //  ★ v10.79 — dedoublonnerParCourseTypeSource
  //  Clé : courseKey + typePari + source
  //  Permet Tiercé / Quarté+ / Quinté+ de coexister pour une même course.
  //  Le dernier item écrit pour une clé donnée gagne (idempotent).
  // ══════════════════════════════════════════════════════════════════════

  static List<PronosticResultatUtilisateur> dedoublonnerParCourseTypeSource(
    List<PronosticResultatUtilisateur> items,
  ) {
    final map = <String, PronosticResultatUtilisateur>{};
    for (final item in items) {
      final key = '${item.courseKey}|${item.typePari}|${item.source}';
      map[key] = item; // dernier écrase — idempotent
    }
    return map.values.toList();
  }

  // ══════════════════════════════════════════════════════════════════════
  //  ★ ARB-37 — COMPARAISON DE CONTENUS RAM ↔ DISQUE
  //
  //  POURQUOI CE BLOC EXISTE (défaut mesuré par ARB-33 §4) :
  //
  //    La resynchronisation comparait des ENSEMBLES D'IDENTITÉS
  //    (`courseKey|typePari`). Deux ensembles de même taille et de contenus
  //    différents produisaient « aucun problème ». C'est exactement le
  //    « contrôle non effectué présenté comme preuve de cohérence » qu'ARB-33
  //    interdit. La comparaison porte désormais sur les CHAMPS.
  //
  //  ⚠️ LE POINT DÉLICAT, ET SA RÉSOLUTION :
  //
  //    La version précédente EXCLUAIT `source` de l'identité en affirmant
  //    qu'il « ne fait pas un aller-retour fidèle (disque null, RAM
  //    grosParisSurveiller) ». [MESURÉ] C'est vrai du JSON BRUT, faux du
  //    MODÈLE : `fromJson` normalise l'absence en 'grosParisSurveiller', donc
  //    après relecture les deux côtés portent la MÊME valeur. Le faux positif
  //    venait d'une comparaison entre deux niveaux d'abstraction différents
  //    (champ JSON brut d'un côté, champ de modèle de l'autre).
  //
  //    ✅ On compare donc MODÈLE À MODÈLE (`analyserJsonListe` passe par
  //       `fromJson`), et `source` rentre dans l'identité complète SANS
  //       réintroduire le faux positif. Une divergence réelle de `source` est
  //       en plus NOMMÉE comme telle par le rapprochement `courseKey|typePari`.
  // ══════════════════════════════════════════════════════════════════════

  /// Identité de déduplication du repository (v10.79), complétée de `source`.
  static String identiteComplete(PronosticResultatUtilisateur e) =>
      '${e.courseKey}|${e.typePari}|${e.source}';

  /// Identité de RAPPROCHEMENT : deux entrées de même course et même type mais
  /// de `source` différente ne doivent pas être signalées comme « absentes »
  /// l'une de l'autre — elles doivent être signalées comme DIVERGENTES SUR
  /// `source`. Sans cela, le retrait de `source` de l'identité masquerait une
  /// altération au lieu de la révéler.
  static String identiteRapprochement(PronosticResultatUtilisateur e) =>
      '${e.courseKey}|${e.typePari}';

  /// Relit une liste JSON AU NIVEAU MODÈLE, avec la même tolérance que
  /// [charger] : un item illisible est ignoré, mais il est COMPTÉ dans
  /// [illisibles] au lieu de disparaître en silence.
  ///
  /// ⚠️ Un item ignoré par `charger()` est une donnée PERDUE. La compter est
  /// la seule façon de ne pas la confondre avec une absence légitime.
  static List<PronosticResultatUtilisateur> analyserJsonListe(
    List<dynamic> brut, {
    List<String>? illisibles,
  }) {
    final sortie = <PronosticResultatUtilisateur>[];
    var index = 0;
    for (final item in brut) {
      try {
        sortie.add(
            PronosticResultatUtilisateur.fromJson(item as Map<String, dynamic>));
      } catch (e) {
        illisibles?.add('index $index: $e');
      }
      index++;
    }
    return sortie;
  }

  /// Champs persistés comparés un à un.
  ///
  /// ⚠️ `source` EST COMPARÉ ICI, ET C'EST VOLONTAIRE. Dans
  /// [comparerListes], il fait partie de l'identité : les entrées appariées ont
  /// donc déjà le même `source`, et le comparer est neutre. Mais dans
  /// [comparerContenus], c'est l'APPELANT qui fournit la clé
  /// (`courseKey|typePari`) : `source` n'y est alors PAS dans l'identité, et
  /// l'omettre ici masquerait exactement la divergence qu'ARB-34 §4 exige de
  /// détecter. `courseKey` et `typePari`, eux, restent hors comparaison : ils
  /// composent la clé dans les deux usages.
  static List<String> champsDivergents(
    PronosticResultatUtilisateur ram,
    PronosticResultatUtilisateur disque,
  ) {
    final d = <String>[];

    void comparer(String champ, Object? a, Object? b) {
      if (a != b) d.add('$champ (RAM=$a ≠ disque=$b)');
    }

    comparer('source', ram.source, disque.source);
    comparer('dateCourse', ram.dateCourse.toIso8601String(),
        disque.dateCourse.toIso8601String());
    comparer('predictionIA', ram.predictionIA.join(','), disque.predictionIA.join(','));
    comparer('arriveePMUComplete', ram.arriveePMUComplete.join(','),
        disque.arriveePMUComplete.join(','));
    comparer('gagnant', ram.gagnant, disque.gagnant);
    comparer('ordreExact', ram.ordreExact, disque.ordreExact);
    comparer('nbTrouves', ram.nbTrouves, disque.nbTrouves);
    comparer('nbRequis', ram.nbRequis, disque.nbRequis);
    comparer('utilisableStatsUtilisateur', ram.utilisableStatsUtilisateur,
        disque.utilisableStatsUtilisateur);
    comparer('utilisableApprentissage', ram.utilisableApprentissage,
        disque.utilisableApprentissage);
    return d;
  }

  /// Comparaison PURE de deux maps d'items déjà appariés par la clé de
  /// l'appelant.
  ///
  /// Renvoie la liste des problèmes, chacun NOMMANT l'identité et, le cas
  /// échéant, le CHAMP divergent. Liste vide = contenus identiques.
  static List<String> comparerContenus(
    Map<String, PronosticResultatUtilisateur> ram,
    Map<String, PronosticResultatUtilisateur> disque,
  ) {
    final problemes = <String>[];

    for (final cle in disque.keys) {
      if (!ram.containsKey(cle)) {
        problemes.add('repository: identité « $cle » présente sur le disque '
            'mais ABSENTE de la RAM');
      }
    }
    for (final cle in ram.keys) {
      if (!disque.containsKey(cle)) {
        problemes.add('repository: identité « $cle » présente en RAM mais '
            'ABSENTE du disque');
      }
    }
    for (final cle in ram.keys) {
      final a = ram[cle];
      final b = disque[cle];
      if (a == null || b == null) continue;
      final div = champsDivergents(a, b);
      if (div.isNotEmpty) {
        problemes.add('repository: identité « $cle » — CONTENU divergent sur '
            '${div.join(', ')}');
      }
    }
    return problemes;
  }

  /// Comparaison PRODUCTION de deux LISTES, à l'identité complète
  /// (`courseKey|typePari|source`), avec rapprochement par `courseKey|typePari`.
  ///
  /// ⚠️ POURQUOI PAS UNE SIMPLE MAP : deux entrées de même `courseKey|typePari`
  ///    et de `source` différente COEXISTENT légitimement (mesuré N4a). Une map
  ///    indexée sur la seule paire en perdrait une, et la comparaison
  ///    porterait alors sur une cardinalité tronquée — un contrôle faux.
  ///
  /// ⚠️ LES DOUBLONS NE SONT PAS INVENTÉS COMME DÉFAUT : une donnée historique
  ///    peut en contenir. On compare les MULTIPLICITÉS ; elles ne divergent
  ///    donc que si la RAM et le disque ne portent pas le même nombre
  ///    d'exemplaires d'une même identité.
  static List<String> comparerListes({
    required List<PronosticResultatUtilisateur> ram,
    required List<PronosticResultatUtilisateur> disque,
  }) {
    final parRam = <String, List<PronosticResultatUtilisateur>>{};
    for (final e in ram) {
      parRam.putIfAbsent(identiteComplete(e), () => []).add(e);
    }
    final parDisque = <String, List<PronosticResultatUtilisateur>>{};
    for (final e in disque) {
      parDisque.putIfAbsent(identiteComplete(e), () => []).add(e);
    }

    final problemes = <String>[];

    // ── Identités présentes d'un seul côté ────────────────────────────────
    void unilateral(
      String cle,
      Map<String, List<PronosticResultatUtilisateur>> orphelins,
      Map<String, List<PronosticResultatUtilisateur>> autres,
      String ou,
      String ailleurs,
    ) {
      // Rapprochement : même course + même type, `source` différent ?
      final cible = orphelins[cle]!.first;
      final rapprochement = identiteRapprochement(cible);
      final candidat = autres.entries
          .where((e) => identiteRapprochement(e.value.first) == rapprochement)
          .toList();
      if (candidat.isNotEmpty) {
        problemes.add('repository: $ou uniquement et $ailleurs uniquement — '
            'CONTENU divergent sur source (RAM='
            '${ou == 'RAM' ? cible.source : candidat.first.value.first.source}'
            ' ≠ disque='
            '${ou == 'disque' ? cible.source : candidat.first.value.first.source}'
            ') pour « ${cible.courseKey}|${cible.typePari} »');
      } else {
        problemes.add('repository: identité « $cle » présente $ou et ABSENTE $ailleurs');
      }
    }

    for (final cle in parDisque.keys) {
      if (!parRam.containsKey(cle)) {
        unilateral(cle, parDisque, parRam, 'sur le disque', 'de la RAM');
      }
    }
    for (final cle in parRam.keys) {
      if (!parDisque.containsKey(cle)) {
        unilateral(cle, parRam, parDisque, 'en RAM', 'du disque');
      }
    }

    // ── Identités communes : multiplicité puis champs ─────────────────────
    for (final cle in parRam.keys) {
      final lRam = parRam[cle]!;
      final lDisque = parDisque[cle];
      if (lDisque == null) continue;
      if (lRam.length != lDisque.length) {
        problemes.add('repository: identité « $cle » — MULTIPLICITÉ divergente '
            '(RAM=${lRam.length} ≠ disque=${lDisque.length})');
        continue;
      }
      for (var i = 0; i < lRam.length; i++) {
        final div = champsDivergents(lRam[i], lDisque[i]);
        if (div.isNotEmpty) {
          problemes.add('repository: identité « $cle » — CONTENU divergent sur '
              '${div.join(', ')}');
        }
      }
    }

    return problemes;
  }

  // ══════════════════════════════════════════════════════════════════════
  //  Filtres utilitaires (lecture seule — jamais dans gradient)
  // ══════════════════════════════════════════════════════════════════════

  /// Résultats pour une période donnée.
  List<PronosticResultatUtilisateur> pourPeriode({
    required DateTime debut,
    required DateTime fin,
  }) {
    return _items
        .where((e) =>
            !e.dateCourse.isBefore(debut) && !e.dateCourse.isAfter(fin))
        .toList()
      ..sort((a, b) => b.dateCourse.compareTo(a.dateCourse));
  }

  /// Résultats d'une date précise.
  List<PronosticResultatUtilisateur> pourDate(DateTime date) {
    return _items
        .where((e) =>
            e.dateCourse.year  == date.year &&
            e.dateCourse.month == date.month &&
            e.dateCourse.day   == date.day)
        .toList()
      ..sort((a, b) => b.dateCourse.compareTo(a.dateCourse));
  }

  /// Stats par type de pari (lecture seule, jamais apprentissage).
  /// Retourne : {'Tiercé': {'nb': 5, 'gagnants': 2, 'ordre': 1, 'desordre': 1}}
  Map<String, Map<String, int>> statsParType({
    DateTime? debut,
    DateTime? fin,
  }) {
    final filtered = (debut != null && fin != null)
        ? pourPeriode(debut: debut, fin: fin)
        : _items.where((e) => e.utilisableStatsUtilisateur).toList();

    final stats = <String, Map<String, int>>{};

    for (final item in filtered) {
      if (!item.utilisableStatsUtilisateur) continue;
      final t = item.typePari;
      stats.putIfAbsent(t, () => {'nb': 0, 'gagnants': 0, 'ordre': 0, 'desordre': 0});
      stats[t]!['nb'] = (stats[t]!['nb'] ?? 0) + 1;
      if (item.gagnant) {
        stats[t]!['gagnants'] = (stats[t]!['gagnants'] ?? 0) + 1;
        if (item.ordreExact) {
          stats[t]!['ordre'] = (stats[t]!['ordre'] ?? 0) + 1;
        } else {
          stats[t]!['desordre'] = (stats[t]!['desordre'] ?? 0) + 1;
        }
      }
    }

    return stats;
  }

  // ══════════════════════════════════════════════════════════════════════
  //  Export backup
  // ══════════════════════════════════════════════════════════════════════

  Map<String, dynamic> exporterPourBackup() => {
    'pronosticResultats': _items.map((e) => e.toJson()).toList(),
    'nbResultats': _items.length,
    'nbGagnants':  _items.where((e) => e.gagnant).length,
  };

  /// ★ ARB-40 §5 (T13, enseignement) — L'ISSUE EST RENDUE, PLUS PERDUE.
  ///
  ///   ⚠️ CE QUI A CHANGÉ, ET CE QUI N'A **PAS** CHANGÉ :
  ///      · CHANGÉ : la méthode rend un `ResultatOperationInterne`. Avant, elle
  ///        rendait `Future<void>` ET avalait ses erreurs, si bien qu'un refus
  ///        de la porte était INDISCERNABLE d'un succès.
  ///      · INCHANGÉ : la porte, ses conditions, le jeton requis, le
  ///        comportement de refus. Aucune autorisation n'est élargie.
  ///
  ///   ⚠️ `_executerRestaurationDepuisBackup` CONSERVE SON `try/catch`
  ///      HISTORIQUE : le retirer changerait le comportement de production
  ///      au-delà de ce qui est exigé ici.
  Future<ResultatOperationInterne> restaurerDepuisBackup(
    Map<String, dynamic> data, {
    JetonSuspension? jetonRestauration,
  }) {
    // ★ ARB-34 §3 — OPÉRATION INTERNE DE RESTAURATION.
    // Même porte que `QGP.importerDepuisBackup` : exige un JETON VALIDE.
    // Un producteur ordinaire n'en a pas et reste donc refusé pendant une
    // période critique.
    return CoordinationRestauration.instance
        .executerOperationInterneObservable(
      operation: 'Repo.restaurerDepuisBackup',
      jeton: jetonRestauration,
      action: () => _executerRestaurationDepuisBackup(data),
      // ★ ARB-40 §5 — LE CONTRÔLE PORTE SUR LE CONTENU ET LA PERSISTANCE.
      //
      //   ⚠️ CE QUI ÉTAIT INSUFFISANT, ET POURQUOI (mesuré sur `962b0ec`) :
      //      le contrôle précédent comparait les IDENTIFIANTS
      //      `courseKey|typePari|source` DANS L'ORDRE. Deux listes peuvent
      //      porter exactement les mêmes identifiants dans le même ordre et
      //      des VALEURS entièrement différentes (`predictionIA`, `gagnant`,
      //      `nbTrouves`, `dateCourse`, …) : la comparaison d'identités aurait
      //      alors rendu `null`, c'est-à-dire « conforme ». Un contrôle qui
      //      valide une altération de contenu n'est pas un contrôle.
      //
      //   ✅ IL N'Y A AUCUN MÉCANISME À INVENTER : ARB-37 a déjà écrit la
      //      comparaison de contenu de CE repository — `comparerListes`
      //      (multiplicités par identité complète + rapprochement par
      //      `courseKey|typePari` + `champsDivergents` sur 10 champs
      //      persistés) et `analyserJsonListe` (relecture au niveau MODÈLE).
      //      On les RÉUTILISE tels quels. Dupliquer cette logique créerait
      //      deux vérités qui pourraient diverger.
      controle: () => _verifierApplicationRestauration(data),
    );
  }

  /// Projette [e] sur une copie dont SEUL `dateCourse` est remplacé.
  ///
  /// ⚠️ Cette projection existe UNIQUEMENT pour le contrôle de restauration, et
  ///    UNIQUEMENT pour les entrées dont la charge ne porte aucune date
  ///    exploitable (voir le commentaire « TOLÉRANCE NOMMÉE » ci-dessus). Elle
  ///    ne modifie ni le modèle, ni le comportement de production, ni la
  ///    comparaison : tous les autres champs sont recopiés à l'identique et
  ///    restent donc confrontés par `champsDivergents`.
  static PronosticResultatUtilisateur _projectionAvecDate(
    PronosticResultatUtilisateur e,
    DateTime date,
  ) =>
      PronosticResultatUtilisateur(
        courseKey: e.courseKey,
        dateCourse: date,
        typePari: e.typePari,
        predictionIA: e.predictionIA,
        arriveePMUComplete: e.arriveePMUComplete,
        gagnant: e.gagnant,
        ordreExact: e.ordreExact,
        nbTrouves: e.nbTrouves,
        nbRequis: e.nbRequis,
        source: e.source,
        utilisableStatsUtilisateur: e.utilisableStatsUtilisateur,
        utilisableApprentissage: e.utilisableApprentissage,
      );

  /// Vérifie que la charge a été RÉELLEMENT appliquée — en contenu **et** en
  /// persistance.
  ///
  /// Rend `null` si conforme, sinon une description de l'écart.
  ///
  /// ⚠️ LECTURE SEULE : ne modifie rien, ne déduplique rien, ne recharge rien.
  ///
  /// ── CE QUI A CHANGÉ, ET POURQUOI (mesuré sur `962b0ec`) ────────────────
  ///
  ///   AVANT : deux listes d'identifiants `courseKey|typePari|source`
  ///   comparées POSITION PAR POSITION. Une telle comparaison ne dit rien des
  ///   VALEURS : mêmes identifiants, même ordre, contenus différents ⇒
  ///   « conforme ». Et elle ne dit rien du DISQUE : `_sauvegarder()` avale
  ///   son exception (l.82-90), donc une écriture perdue produisait elle aussi
  ///   « conforme ».
  ///
  ///   APRÈS — deux constats distincts, tous deux exigés :
  ///
  ///   1. CONTENU, par RÉUTILISATION D'ARB-37 (aucune duplication) :
  ///      `analyserJsonListe` relit la charge AU NIVEAU MODÈLE, puis
  ///      `comparerListes` confronte la RAM à cette relecture. Il compare les
  ///      MULTIPLICITÉS par identité complète, RAPPROCHE les divergences de
  ///      `source`, et sur chaque paire apparie `champsDivergents` — 10 champs
  ///      persistés, dont `predictionIA`, `arriveePMUComplete`, `gagnant`,
  ///      `ordreExact`, `nbTrouves`, `nbRequis`, les deux flags d'usage et
  ///      `dateCourse`. C'est exactement le comparateur qu'ARB-37 a déjà
  ///      prouvé ; en écrire un second ici créerait deux vérités.
  ///
  ///   2. PERSISTANCE, par relecture du stockage APRÈS `reload()` :
  ///      ⚠️ `reload()` est INDISPENSABLE et n'est pas un détail. Mesuré dans
  ///      `shared_preferences-2.5.3/lib/src/shared_preferences_legacy.dart`
  ///      l.178-187 : `_setValue` écrit le CACHE MÉMOIRE avant d'appeler le
  ///      store. Un `getString` sans `reload()` renverrait donc la valeur même
  ///      si l'écriture réelle avait échoué — un contrôle nul. `reload()`
  ///      (l.227-232) vide ce cache puis le remplit DEPUIS le store. C'est le
  ///      seul canal officiel qui distingue « écrit » de « perdu ».
  ///
  ///   ⚠️ CE QUE CE CONTRÔLE NE PROUVE PAS : que l'écriture a atteint le
  ///      support physique. Sur Android, `SharedPreferences` est asynchrone et
  ///      la durabilité réelle n'est pas garantie par l'API Dart. Ce qui est
  ///      prouvé ici est plus étroit et exactement énonçable : « le store
  ///      expose la valeur attendue après relecture ». Une vérification sur
  ///      appareil réel reste OBLIGATOIRE et n'est PAS revendiquée ici.
  Future<String?> _verifierApplicationRestauration(
      Map<String, dynamic> data) async {
    // ── 1. CONTENU ───────────────────────────────────────────────────────
    //  La charge est relue AU NIVEAU MODÈLE, avec la même tolérance que
    //  `charger()` : une entrée illisible est ignorée — mais elle est COMPTÉE,
    //  pas perdue en silence. Le compteur évite de confondre « absente parce
    //  qu'illisible » (conforme à la conception) avec « absente à tort ».
    final illisibles = <String>[];
    final disque = PronosticResultatsRepository.analyserJsonListe(
      data['pronosticResultats'] as List? ?? const [],
      illisibles: illisibles,
    );
    if (illisibles.isNotEmpty) {
      // Non conforme : la charge contenait des entrées que la restauration ne
      // pouvait pas appliquer. Une restauration partielle n'est pas une
      // restauration réussie.
      return 'résultats : ${illisibles.length} entrée(s) de la charge '
          'ILLISIBLE(S), donc non appliquée(s) — ${illisibles.first}';
    }

    // ── 1-bis. TOLÉRANCE NOMMÉE SUR `dateCourse` ABSENT (défaut mesuré) ────
    //
    //   ⚠️ DÉFAUT MESURÉ, PAS SUPPOSÉ : `PronosticResultatUtilisateur.fromJson`
    //      est TOLÉRANT sur `dateCourse` — une entrée dont le champ est absent
    //      ou illisible reçoit `DateTime.now()`. La restauration en produit une
    //      valeur, puis ce contrôle en produit une AUTRE en relisant la charge :
    //      les deux horloges diffèrent de quelques microsecondes, et la
    //      comparaison signalait une divergence de contenu là où la
    //      restauration était fidèle. C'est un FAUX POSITIF, mesuré par le test
    //      T2 de `e4_b4_arb40_controle_valeurs_persistance_test.dart`.
    //
    //   ✅ RÉSOLUTION, ET SA LIMITE EXACTE : quand la charge ne porte AUCUNE
    //      date exploitable, il n'existe rien à quoi être fidèle — confronter
    //      deux instants fabriqués n'a aucun sens. On aligne donc l'attendu sur
    //      la date détenue en RAM **pour ce seul champ et pour ces seules
    //      entrées**. Tous les autres champs restent comparés, et une entrée
    //      qui PORTE une date reste comparée sur sa date.
    final listeBrute = data['pronosticResultats'] as List? ?? const [];
    for (var i = 0; i < disque.length && i < listeBrute.length; i++) {
      final brut = listeBrute[i];
      final dateBrute = brut is Map ? brut['dateCourse'] : null;
      final dateExploitable =
          dateBrute is String && DateTime.tryParse(dateBrute) != null;
      if (!dateExploitable && i < _items.length) {
        disque[i] = _projectionAvecDate(disque[i], _items[i].dateCourse);
      }
    }

    final problemesContenu = PronosticResultatsRepository.comparerListes(
      ram: _items,
      disque: disque,
    );
    if (problemesContenu.isNotEmpty) {
      return 'résultats : contenu NON CONFORME après restauration — '
          '${problemesContenu.length} problème(s), dont : '
          '${problemesContenu.first}';
    }

    // ── 2. PERSISTANCE ───────────────────────────────────────────────────
    //  Le contenu en RAM est conforme. Reste à établir qu'il a été ÉCRIT.
    try {
      final prefs = await SharedPreferences.getInstance();
      // ⚠️ `reload()` VIDE le cache puis le remplit depuis le store. Sans lui,
      //    `getString` lirait le cache que `_setValue` vient d'alimenter AVANT
      //    même l'écriture — le contrôle ne mesurerait rien.
      await prefs.reload();
      final brut = prefs.getString(storageKey);
      if (brut == null || brut.isEmpty) {
        return 'résultats : persistance NON CONFORME — la clé « $storageKey » '
            'est ABSENTE du stockage après relecture — la sauvegarde n\'a pas '
            'abouti';
      }
      final illisiblesDisque = <String>[];
      final List<dynamic> decode;
      try {
        decode = json.decode(brut) as List? ?? const [];
      } catch (e) {
        return 'résultats : persistance NON CONFORME — la clé « $storageKey » '
            'relue n\'est pas un JSON exploitable ($e)';
      }
      final relu = PronosticResultatsRepository.analyserJsonListe(
        decode,
        illisibles: illisiblesDisque,
      );
      final problemesDisque = PronosticResultatsRepository.comparerListes(
        ram: _items,
        disque: relu,
      );
      if (problemesDisque.isNotEmpty) {
        return 'résultats : PERSISTANCE NON CONFORME — ce qui est relu sur le '
            'stockage ne correspond pas à ce qui est détenu en mémoire '
            '(${problemesDisque.length} problème(s), dont : '
            '${problemesDisque.first})';
      }
    } catch (e) {
      // ⚠️ Une relecture IMPOSSIBLE n'est pas une relecture conforme. Le
      //    `catch` de `_sauvegarder()` aurait exactement ce visage : on refuse
      //    donc de conclure à l'application.
      return 'résultats : persistance NON VÉRIFIABLE ($e) — '
          'impossible d\'affirmer que la sauvegarde a abouti';
    }

    return null;
  }

  /// Corps historique de [restaurerDepuisBackup], déplacé tel quel.
  Future<void> _executerRestaurationDepuisBackup(
    Map<String, dynamic> data,
  ) async {
    try {
      final list = data['pronosticResultats'] as List? ?? [];
      _items.clear();
      for (final item in list) {
        try {
          _items.add(PronosticResultatUtilisateur.fromJson(
              item as Map<String, dynamic>));
        } catch (e) {
          if (kDebugMode) {
            debugPrint('[PronosticRepo] restauration item corrompu ignoré: $e');
          }
        }
      }
      final bool ecriteRestauration = await _sauvegarder();
      if (kDebugMode) {
        debugPrint('[PronosticRepo] Restauré : ${_items.length} résultats'
            '${ecriteRestauration ? '' : ' (⚠️ ÉCRITURE REFUSÉE)'}');
      }
    } catch (e) {
      // Ne jamais bloquer la restauration
      if (kDebugMode) debugPrint('[PronosticRepo] Erreur restauration: $e');
    }
  }

  // ══════════════════════════════════════════════════════════════════════
  //  ★ B5c — Vidage RAM pour reset complet
  // ══════════════════════════════════════════════════════════════════════

  /// Vide l'état RAM SANS écrire sur le disque.
  ///
  /// Appelé exclusivement par `BackupService.reinitialiserComplet()`, APRÈS
  /// que `pronostic_resultats_repository_v2` a été supprimée du stockage.
  ///
  /// Pourquoi ne pas réutiliser [restaurerDepuisBackup] avec une map vide ?
  /// Parce qu'elle termine par `_sauvegarder()`, qui réécrirait la clé qu'on
  /// vient d'effacer — avec `[]` au lieu de rien.
  ///
  /// Pourquoi `_charge = false` est indispensable : `charger()` sort
  /// immédiatement si `_charge == true` (l.52). Sans cette remise à zéro,
  /// `_items` resterait peuplé en RAM et le prochain `ajouterOuRemplacer()`
  /// réécrirait les anciennes entrées sur le disque.
  ///
  /// Pourquoi `_items.clear()` est indispensable *en plus* : le `clear()`
  /// interne de `charger()` (l.58) est CONDITIONNEL — il ne s'exécute que si
  /// la clé existe et n'est pas vide. Juste après un reset la clé est
  /// absente, donc ce `clear()` serait sauté et les anciennes entrées
  /// survivraient malgré `_charge = false`. Les deux lignes sont nécessaires.
  ///
  /// ⚠️ Risque documenté, NON corrigé à cette étape : une écriture déjà en
  /// vol dans `_sauvegarder()` (suspendue sur `getInstance()` ou
  /// `setString()`) pourrait recréer la clé après ce vidage. Aucun chemin de
  /// production ne l'atteint aujourd'hui (3 migrations one-shot au démarrage
  /// + restauration de backup), mais la fenêtre théorique existe.
  /// ★ BLOC 3 / LOT 6 — A38 : RELECTURE PERTINENTE SANS PASSER PAR LA RAM.
  ///
  /// Relit le DERNIER état réellement écrit sur le magasin (`_sauvegarder()`
  /// est le seul point d'écriture) et compte les entrées qui satisfont le
  /// prédicat. Sert aux décisions de succès de migration : « l'écriture a-t-elle
  /// réellement été ACCEPTÉE ? » se constate sur le disque, pas sur un drapeau
  /// ni sur un compteur local.
  ///
  /// ⚠️ Ne mute RIEN : ni `_items`, ni `_charge`. Une relecture n'est pas une
  ///    écriture et ne doit pas réinitialiser la mémoire du service.
  ///
  /// ⚠️ En cas d'erreur de lecture, rend `null` — et non `0`. « Je n'ai pas pu
  ///    lire » et « j'ai lu zéro entrée » sont deux faits DIFFÉRENTS que la
  ///    consigne §2.3 exige de distinguer.
  Future<int?> compterSurDisque(
      bool Function(PronosticResultatUtilisateur) predicat) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(storageKey);
      if (raw == null || raw.isEmpty) return 0;
      final list = json.decode(raw) as List? ?? const [];
      int n = 0;
      for (final item in list) {
        final r = PronosticResultatUtilisateur.fromJson(
            item as Map<String, dynamic>);
        if (predicat(r)) n++;
      }
      return n;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[PronosticRepo] relecture disque IMPOSSIBLE : $e');
      }
      return null;
    }
  }

  void viderMemoirePourResetComplet() {
    _items.clear();
    _charge = false;
    // ★ D3 : l'état de lecture est un état de PROCESSUS. Après un reset, la
    //   prochaine lecture décidera de nouveau (charger() la repose).
    _issueLecture = IssueLectureRepository.vide;
    _erreurLecture = null;
    if (kDebugMode) {
      debugPrint('[PronosticRepo] 🧹 Mémoire vidée '
          '(reset complet, disque non réécrit)');
    }
  }
}

/// ★ BLOC 3 / LOT 6 — A38 : ISSUE NOMMÉE D'UN AJOUT AU REPOSITORY.
///
/// Trois états, jamais un booléen : un booléen confondrait « refusé par la
/// coordination » (rien tenté) et « refusé par le magasin » (tenté, RAM
/// réalignée sur le disque). Les deux interdisent de déclarer une migration
/// terminée — mais la reprise n'est pas la même, et §2.3 exige des mesures
/// DISTINGUABLES.
enum IssueAjoutResultat {
  /// Écriture ACCEPTÉE par le magasin, RAM = disque.
  ajoutee,

  /// Aucune écriture tentée : période de restauration ouverte.
  refuseeParCoordination,

  /// Écriture tentée puis refusée (retour `false` ou exception).
  refuseeParMagasin,

  /// ★ BLOC 3 / LOT 6 — A38 (D3) : AUCUNE écriture tentée — le dépôt cible
  /// n'a pas pu être lu ENTIÈREMENT (issue `echec` ou `partielle`).
  ///
  /// Un ajout sur un dépôt illisible écraserait la valeur brute originale,
  /// seule copie des résultats de l'utilisateur. La garde est posée AVANT la
  /// première mutation de `_items`, et l'issue remonte jusqu'à la migration
  /// qui NE CONSOMME ALORS AUCUN DRAPEAU.
  refuseeDepotIllisible,
}

/// ★ BLOC 3 / LOT 6 — A38 (D3) : ISSUE DE LA LECTURE DU DÉPÔT CIBLE.
///
/// `tous` ne distingue pas ces quatre faits ; les confondre faisait passer une
/// lecture impossible pour un dépôt vide, et l'ajout suivant écrasait le blob
/// original. Aucun booléen ne suffirait : une lecture PARTIELLE (clé décodée,
/// une entrée perdue) n'est ni un succès ni une absence.
enum IssueLectureRepository {
  /// Clé absente ou vide : VRAI dépôt vide. Un ajout n'écrase rien.
  vide,

  /// Clé décodée, toutes les entrées lisibles.
  valide,

  /// Clé décodée mais au moins une entrée est illisible : des données sont
  /// PERDUES à la lecture. Le dépôt ne doit pas être réécrit.
  partielle,

  /// Clé non décodable (JSON invalide, mauvais type) ou exception du magasin.
  /// La valeur brute est intacte et doit le rester.
  echec,
}
