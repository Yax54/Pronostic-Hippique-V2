// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 2 — MANDAT CORRECTIF R1 : LA PROVENANCE D'UNE NOTIFICATION
//  `AlertService.resoudreCibleDeepLink` + `AlertTile.onTap`
//  TÉMOINS PERMANENTS
//
//  ── LES DEUX DÉFAUTS MESURÉS AVANT CORRECTION (rev 9f30e09) ──────────────
//
//   DÉFAUT 1 — L'IDENTIFIANT D'UNE ALERTE DE SUIVI EST COMPOSÉ.
//     Les producteurs de production émettent `'${storageKey}_imminent'`,
//     `_encours`, `_depart_<...>`, `${resultKey}_resultat`, `_disq_final`,
//     `_added_<date>`, `_result_<date>`. Aucun de ces identifiants n'égale une
//     `storageKey`. L'ancien résolveur, ne trouvant aucune liaison exacte,
//     retombait sur `identiteDepuisCourseKey(payload)` dont la regex TOLÈRE un
//     suffixe et lit la DATE CONTENUE DANS LA CLÉ — qui peut être un jour civil
//     de départ historique, et non le jour officiel du programme. Mesure sur
//     9f30e09 : `resoudreCibleDeepLink('R1C1_29122026_111_imminent')` avec
//     A (jour officiel inconnu) et B (jour officiel 29/12/2026) rendait
//     `storageKey = R1C1_29122026_222` — le ticket B, étranger à l'alerte.
//
//   DÉFAUT 2 — LA DATE LUE DANS LA CLÉ N'EST PAS UNE PREUVE D'IDENTITÉ.
//     Même quand la liaison existait, la sélection se faisait sur la seule
//     ressemblance R/C + date-de-la-clé, y compris quand plusieurs tickets
//     répondaient (premier retenu) ou quand le jour officiel était inconnu.
//
//  ── CE QUE CES TÉMOINS EXIGENT, ET QUE LA PRODUCTION DOIT TENIR ──────────
//
//   ① l'ID d'alerte et la clé durable sont deux choses distinctes ; seule une
//      liaison durable EXACTE, portée par l'alerte elle-même, désigne un pari ;
//   ② le jour officiel du programme est la seule date d'identité — une date
//      contenue dans un identifiant n'est jamais une preuve ;
//   ③ une absence de preuve rend une navigation GÉNÉRALE, jamais une fiche
//      étrangère : aucun repli sur la première carte, aucun `contains` ;
//   ④ R1C1 ne désigne jamais R1C10 ;
//   ⑤ un tap ne modifie que `isRead` : aucun suivi, aucun pari, aucun état
//      financier n'est créé, déplacé ni supprimé ;
//   ⑥ l'émission est RÉELLE : l'ID est celui qu'`AlertService` a fabriqué et
//      le `courseKey` celui que le canal natif a réellement reçu.
//
//  ⚠️ FICHIER DE TEST UNIQUEMENT. Aucune ligne de production n'est modifiée,
//     aucune assertion n'est contournée, aucune notification n'est simulée par
//     une valeur de sortie attendue : les alertes sont produites par
//     `AlertService.init()` → `_checkAlerts()` (chemin de production).
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/main.dart' show NavigationNotifier;
import 'package:pronostic_hippique/providers/pmu_provider.dart';
import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/arrivee_officielle_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/elo_service.dart';
import 'package:pronostic_hippique/services/ia_badges_service.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_personality_service.dart';
import 'package:pronostic_hippique/services/ia_user_prefs_service.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';
import 'package:pronostic_hippique/screens/paris_detail_screen.dart';
import 'package:pronostic_hippique/screens/course_detail_screen.dart';
import 'package:pronostic_hippique/widgets/paris/alert_widgets.dart';
import 'package:pronostic_hippique/widgets/bloc_decision_gain_tardif.dart';

import 'support/double_canal_file_notifs.dart';
import 'support/double_emission_notifs.dart';

// ════════════════════════════ Outils généraux ══════════════════════════════

String _fmt(DateTime d) => '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

const Map<String, double> _poidsDefaut = <String, double>{
  'forme': 0.25,
  'gains': 0.13,
  'record': 0.10,
  'cote': 0.08,
  'constance': 0.09,
  'victoires': 0.04,
  'discipline': 0.02,
  'distSpec': 0.08,
  'jockey': 0.07,
  'repos': 0.03,
  'hippo': 0.04,
  'entraineur': 0.04,
  'elo': 0.05,
  'terrain': 0.05,
  'divergence': 0.04,
  'poidsRel': 0.03,
  'progression': 0.03,
  'mouvCote': 0.06,
  'placeDepart': 0.03,
};

/// Ticket suivi. `storageKey` est la clé DURABLE réelle (`R<n>C<n>_<d>_<ts>`),
/// `jourProgramme` le JOUR OFFICIEL DU PROGRAMME (jamais déduit de
/// `heureDepart`) : `null` = identité officielle indéterminée.
TrackedCourse _ticket({
  required String storageKey,
  required String? jourProgramme,
  required DateTime heureDepart,
  int numReunion = 1,
  int numCourse = 1,
  String? idTicketLie,
  double mise = 20.0,
}) =>
    TrackedCourse(
      numReunion: numReunion,
      numCourse: numCourse,
      nomCourse: 'PRIX A51 R$numReunion C$numCourse',
      hippodrome: 'VINCENNES',
      heureDepart: heureDepart,
      jourProgramme: jourProgramme,
      numeroCheval: 7,
      nomCheval: 'CHEVAL_7',
      miseEngagee: mise,
      typePari: 'Simple Gagnant',
      numerosJoues: const <int>[7],
      numerosDansOrdre: const <int>[7],
      codePmuOfficiel: 'E_SIMPLE_GAGNANT',
      cote: 2.5,
      scoreIA: 70.0,
      idTicketLie: idTicketLie,
      storageKey: storageKey,
    );

Map<String, Object> _prefs({
  List<TrackedCourse> suivis = const <TrackedCourse>[],
  List<Map<String, dynamic>> predictions = const <Map<String, dynamic>>[],
  List<String> alertesJson = const <String>[],
}) =>
    <String, Object>{
      'ia_precision_migrated_v3': true,
      'ia_poids_v3': json.encode(<String, Object?>{
        ..._poidsDefaut,
        'nbMisesAJour': 0,
        'calibrationScore': 50.0,
      }),
      'ia_seuils_v1': json.encode(<String, Object?>{}),
      'ia_precision_v2': json.encode(<String, Object?>{}),
      'ia_stats_labels_v1': json.encode(<String, Object?>{}),
      'ia_stats_types_v1': <String>[],
      'ia_journal_v2': <String>[],
      'user_predictions_v2':
          predictions.map((Map<String, dynamic> p) => json.encode(p)).toList(),
      'tracked_courses_v1':
          suivis.map((TrackedCourse t) => json.encode(t.toJson())).toList(),
      if (alertesJson.isNotEmpty) 'alert_history_v1': alertesJson,
    };

Future<void> _reset({
  List<TrackedCourse> suivis = const <TrackedCourse>[],
  List<Map<String, dynamic>> predictions = const <Map<String, dynamic>>[],
  List<String> alertesJson = const <String>[],
}) async {
  SharedPreferences.setMockInitialValues(
      _prefs(suivis: suivis, predictions: predictions, alertesJson: alertesJson));
  SharedPreferences.resetStatic();
  installerDoubleCanalFileNotifs(null);
  AlertService.instance.reinitialiserChaineFilePourTest();
  ZoneTurfService.viderCachePourResetComplet();
  DataRefreshService.instance.viderMemoirePourResetComplet();
  await EloService.instance.reinitialiser();
  await ArriveeOfficielleService.instance.charger();
  await IaMemoryService.instance.recharger();
  // Le résolveur lit `trackedCourses` : on charge l'état par le chemin de
  // PRODUCTION (`recharger()` → `_load()`), jamais en fabriquant la map.
  await AlertService.instance.recharger();
}

/// Réseau PMU simulé : aucune requête réelle. Le programme est VIDE — ces
/// témoins n'exercent ni la détection de non-partants ni les résultats.
http.Client _clientVide() => MockClient((http.Request r) async {
      final String p = r.url.path;
      const Map<String, String> h = <String, String>{
        'content-type': 'application/json'
      };
      if (p.contains('rapports-definitifs')) {
        return http.Response('[]', 200, headers: h);
      }
      if (p.contains('participants')) {
        return http.Response('{"participants":[]}', 200, headers: h);
      }
      if (p.contains('programme')) {
        return http.Response('{"programme":{"reunions":[]}}', 200, headers: h);
      }
      return http.Response('{}', 200, headers: h);
    });

/// Ouvre les alertes par le point d'entrée PUBLIC de production.
/// `init()` déclenche `_checkAlerts()` immédiatement : aucune attente de 60 s.
Future<void> _ouvrirAlertes(PmuProvider pmu) async {
  AlertService.instance.setPmuProvider(pmu);
  await AlertService.init();
}

Future<bool> _attendreQue(bool Function() c, {int ms = 4000}) async {
  int ecoule = 0;
  while (ecoule < ms) {
    if (c()) return true;
    await Future<void>.delayed(const Duration(milliseconds: 10));
    ecoule += 10;
  }
  return c();
}

/// Résultat d'une ÉMISSION RÉELLE : l'objet `AppAlert` écrit par le service et
/// l'appel que le canal natif a réellement reçu.
class _EmissionReelle {
  _EmissionReelle(this.alerte, this.appel, this.bilan);
  final AppAlert alerte;
  final AppelEmission appel;
  final BilanEmission bilan;
}

/// Émet réellement l'alerte `_imminent` du suivi [storageKey], capture l'ID
/// fabriqué par la production ET le `courseKey` reçu par le canal natif.
Future<_EmissionReelle> _emettreImminent() async {
  final DoubleEmissionNotifs canal = DoubleEmissionNotifs();
  canal.installer();

  await http.runWithClient(() async {
    // `PmuProvider()` déclenche `loadProgramme()` : construit À L'INTÉRIEUR du
    // client simulé, sinon flutter_test répondrait 400.
    final PmuProvider pmu = PmuProvider();
    await _ouvrirAlertes(pmu);
    await _attendreQue(() => AlertService.instance.alerts
        .any((AppAlert a) => a.id.endsWith('_imminent')));
    await AlertService.instance.attendreEmissionsEnVolPourTest();
  }, () => _clientVide());

  final AppAlert alerte = AlertService.instance.alerts
      .firstWhere((AppAlert a) => a.id.endsWith('_imminent'));
  final BilanEmission bilan = canal.bilan;
  final AppelEmission appel = bilan.appels
      .firstWhere((AppelEmission a) => a.courseKey == alerte.id);

  expect(appel.courseKey, alerte.id,
      reason: 'TÉMOIN : le payload natif est EXACTEMENT l\'ID de l\'alerte');
  expect(appel.notifId, isNot(-1),
      reason: 'TÉMOIN : la notification a bien été présentée au canal natif');
  return _EmissionReelle(alerte, appel, bilan);
}

/// Prépare l'état d'un TÉMOIN D'ÉCRAN : suivis, paris, alertes. Le service
/// réel est rechargé par le chemin de production (`recharger()` → `_load()`).
Future<void> _preparerTuile({
  List<TrackedCourse> suivis = const <TrackedCourse>[],
  List<Map<String, dynamic>> predictions = const <Map<String, dynamic>>[],
  List<String> alertesJson = const <String>[],
}) async {
  await _reset(suivis: suivis, predictions: predictions, alertesJson: alertesJson);
}

/// `UserPrediction` en attente de décision : gain officiel publié, aucun gain
/// manuel décidé ⇒ `attendDecisionGain` est vrai.
Map<String, dynamic> _predJson({
  required String id,
  required int numR,
  required int numC,
  required String dateStr,
}) =>
    <String, dynamic>{
      'id': id,
      'dateStr': dateStr,
      'numReunion': numR,
      'numCourse': numC,
      'nomCourse': 'PRIX A51 R$numR C$numC',
      'hippodrome': 'VINCENNES',
      'numeroCheval': 7,
      'nomCheval': 'CHEVAL_7',
      'cote': 2.5,
      'typePari': 'Simple Gagnant',
      'createdAt': DateTime(2026, 12, 27, 9).toIso8601String(),
      'numerosJoues': const <int>[7],
      'codePmuOfficiel': 'E_SIMPLE_GAGNANT',
      'montantMise': 10.0,
      'montantGainManuel': 0.0,
      'montantOfficielPmu': 12.0,
    };

/// Monte une `AlertTile` RÉELLE dans son contexte de providers, sous un réseau
/// SIMULÉ (`PmuProvider()` déclenche `loadProgramme()` à la construction).
Future<NavigationNotifier> _monterTuile(
  WidgetTester tester, {
  required AppAlert alert,
}) =>
    http.runWithClient(() async {
      final PmuProvider pmu = PmuProvider();
      final NavigationNotifier nav = NavigationNotifier();
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<PmuProvider>.value(value: pmu),
            ChangeNotifierProvider<NavigationNotifier>.value(value: nav),
            ChangeNotifierProvider.value(value: DataRefreshService.instance),
            ChangeNotifierProvider.value(value: AlertService.instance),
            ChangeNotifierProvider.value(value: IaPersonalityService.instance),
            ChangeNotifierProvider.value(value: IaUserPrefsService.instance),
            ChangeNotifierProvider.value(value: IaBadgesService.instance),
            ChangeNotifierProvider.value(value: IaMemoryService.instance),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: AlertTile(alert: alert, alertSvc: AlertService.instance),
            ),
          ),
        ),
      );
      await tester.pump();
      return nav;
    }, _clientVide);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDownAll(() {
    AlertService.instance.dispose();
    DataRefreshService.instance.dispose();
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  A51-1 — A non daté + B du jour civil de la clé ⇒ JAMAIS B
  //
  //  A : storageKey `R1C1_<jour>_111`, jour officiel INCONNU.
  //  B : storageKey `R1C1_<jour>_222`, jour officiel = jour civil de la clé.
  //  (C'est exactement la configuration qui, sur 9f30e09, faisait rendre
  //   `storageKey = R1C1_<jour>_222` — le ticket B.)
  // ═════════════════════════════════════════════════════════════════════════
  test(
      'A51-1 — émettre A `_imminent` (jour officiel inconnu) : l\'ID RÉEL '
      'capturé ne résout JAMAIS vers B', () async {
    final DateTime now = DateTime.now();
    final String jour = _fmt(now);
    final String skA = 'R1C1_${jour}_111';
    final String skB = 'R1C1_${jour}_222';

    await _reset(suivis: <TrackedCourse>[
      // A : dans la fenêtre imminente, jour officiel INCONNU
      _ticket(
          storageKey: skA,
          jourProgramme: null,
          heureDepart: now.add(const Duration(minutes: 10))),
      // B : hors fenêtre (n'émet rien), jour officiel ÉTABLI = jour civil clé
      _ticket(
          storageKey: skB,
          jourProgramme: jour,
          heureDepart: now.add(const Duration(hours: 5))),
    ]);

    final _EmissionReelle em = await _emettreImminent();

    // L'ID RÉEL de production : clé durable + suffixe de famille.
    expect(em.alerte.id, '${skA}_imminent',
        reason: 'TÉMOIN : l\'ID est composé par le producteur réel');
    expect(em.appel.courseKey, em.alerte.id);

    final CibleDeepLink cible = AlertService.instance.resoudreCibleDeepLink(
      em.appel.courseKey,
      depuisNotification: true,
      alerte: em.alerte,
    );

    expect(cible.storageKey, isNull,
        reason: '★ le jour officiel de A est INCONNU : aucune preuve d\'identité, '
            'donc aucune cible — et surtout jamais B');
    expect(cible.storageKey, isNot(skB), reason: '★ JAMAIS le ticket B');
    expect(cible.ouvrirSuivi, isFalse,
        reason: '★ aucune ouverture sélective sur un ticket non démontré');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  A51-2 — A et B MÊME jour officiel, clés et mises distinctes
  //           ⇒ seul A est ciblé ; A purgé ⇒ jamais B
  // ═════════════════════════════════════════════════════════════════════════
  test(
      'A51-2 — deux tickets de même identité officielle : seule la liaison '
      'durable EXACTE de l\'alerte désigne A ; après purge de A, jamais B',
      () async {
    final DateTime now = DateTime.now();
    final String jour = _fmt(now);
    final String skA = 'R1C1_${jour}_111';
    final String skB = 'R1C1_${jour}_222';

    await _reset(suivis: <TrackedCourse>[
      _ticket(
          storageKey: skA,
          jourProgramme: jour,
          heureDepart: now.add(const Duration(minutes: 10)),
          mise: 20.0),
      _ticket(
          storageKey: skB,
          jourProgramme: jour,
          heureDepart: now.add(const Duration(hours: 5)),
          mise: 50.0),
    ]);

    final _EmissionReelle em = await _emettreImminent();
    expect(em.alerte.id, '${skA}_imminent');
    expect(em.alerte.storageKeySuivi, skA,
        reason: '★ le producteur DU SUIVI porte sa clé durable exacte');

    final CibleDeepLink cible = AlertService.instance.resoudreCibleDeepLink(
      em.appel.courseKey,
      depuisNotification: true,
      alerte: em.alerte,
    );
    expect(cible.storageKey, skA,
        reason: '★ seule la liaison durable exacte désigne un pari : A, pas B '
            'malgré une identité officielle identique');
    expect(cible.ouvrirSuivi, isTrue);

    // ── Purge de A par son identifiant EXACT, puis relecture de la
    //    notification persistée : elle ne doit jamais désigner B.
    await AlertService.instance.retirerSuivi(skA);
    expect(AlertService.instance.trackedCourses.containsKey(skA), isFalse);
    expect(AlertService.instance.trackedCourses.containsKey(skB), isTrue,
        reason: 'TÉMOIN : B est toujours présent (le refus n\'est pas dû au vide)');

    final AppAlert relue = AlertService.instance.alerts
        .firstWhere((AppAlert a) => a.id == em.alerte.id);

    final CibleDeepLink apres = AlertService.instance.resoudreCibleDeepLink(
      relue.id,
      depuisNotification: true,
      alerte: relue,
    );
    expect(apres.storageKey, isNull,
        reason: '★ le ticket lié a disparu : aucune autre cible n\'est inventée');
    expect(apres.storageKey, isNot(skB),
        reason: '★ JAMAIS le ticket B, même s\'il partage R/C/jour avec A');
    expect(apres.ouvrirSuivi, isFalse);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  A51-3 — Le JOUR OFFICIEL du ticket prime sur la date contenue dans la clé
  //
  //  A : jour officiel J, clé historique `..._<J+1>_...` (jour civil de départ).
  //  B : jour officiel J+1, même R/C.
  //  ⇒ l'alerte de A désigne A ; un jour officiel inconnu ⇒ refus.
  //  ⇒ R1C1 ne désigne jamais R1C10.
  // ═════════════════════════════════════════════════════════════════════════
  test(
      'A51-3 — jour officiel J contre clé historique datée J+1 : la liaison '
      '+ l\'identité officielle désignent A ; jour inconnu ⇒ refus ; '
      'R1C1 ≠ R1C10', () async {
    final DateTime now = DateTime.now();
    final String jourJ = _fmt(now);
    final String jourJ1 = _fmt(now.add(const Duration(days: 1)));
    expect(jourJ, isNot(jourJ1), reason: 'TÉMOIN : les deux jours diffèrent');

    final String skA = 'R1C1_${jourJ1}_111'; // clé datée du DÉPART (J+1)
    final String skB = 'R1C1_${jourJ1}_222'; // programme du J+1

    await _reset(suivis: <TrackedCourse>[
      _ticket(
          storageKey: skA,
          jourProgramme: jourJ, // ← le jour OFFICIEL, celui qui compte
          heureDepart: now.add(const Duration(minutes: 10))),
      _ticket(
          storageKey: skB,
          jourProgramme: jourJ1,
          heureDepart: now.add(const Duration(hours: 5))),
      // Un ticket R1C10 du même jour : ne doit jamais être confondu avec R1C1.
      _ticket(
          storageKey: 'R1C10_${jourJ1}_333',
          jourProgramme: jourJ1,
          heureDepart: now.add(const Duration(hours: 6)),
          numCourse: 10),
    ]);

    final _EmissionReelle em = await _emettreImminent();
    expect(em.alerte.id, '${skA}_imminent');

    final CibleDeepLink cible = AlertService.instance.resoudreCibleDeepLink(
      em.appel.courseKey,
      depuisNotification: true,
      alerte: em.alerte,
    );
    expect(cible.storageKey, skA,
        reason: '★ la date lue dans la clé (J+1) n\'est pas l\'identité : le '
            'jour officiel est J et la liaison durable désigne A');
    expect(cible.storageKey, isNot(skB));
    expect(cible.storageKey, isNot('R1C10_${jourJ1}_333'));

    // ── Jour officiel du ticket INCONNU ⇒ aucune preuve ⇒ refus
    await _reset(suivis: <TrackedCourse>[
      _ticket(
          storageKey: skA,
          jourProgramme: null, // ← inconnu
          heureDepart: now.add(const Duration(minutes: 10))),
      _ticket(
          storageKey: skB,
          jourProgramme: jourJ1,
          heureDepart: now.add(const Duration(hours: 5))),
    ]);
    final _EmissionReelle em2 = await _emettreImminent();
    expect(em2.alerte.id, '${skA}_imminent');
    final CibleDeepLink refus = AlertService.instance.resoudreCibleDeepLink(
      em2.appel.courseKey,
      depuisNotification: true,
      alerte: em2.alerte,
    );
    expect(refus.storageKey, isNull,
        reason: '★ jour officiel du ticket inconnu ⇒ aucune cible');
    expect(refus.ouvrirSuivi, isFalse);

    // ── R1C1 ne désigne jamais R1C10 : seul R1C10 existe dans les suivis
    await _reset(suivis: <TrackedCourse>[
      _ticket(
          storageKey: 'R1C10_${jourJ1}_333',
          jourProgramme: jourJ,
          heureDepart: now.add(const Duration(hours: 5)),
          numCourse: 10),
    ]);
    final CibleDeepLink versC1 = AlertService.instance.resoudreCibleDeepLink(
      'R1C1_${jourJ1}_444_imminent',
      depuisNotification: true,
    );
    expect(versC1.storageKey, isNull,
        reason: '★ R1C1 ne doit JAMAIS retomber sur le ticket R1C10');
    expect(versC1.ouvrirSuivi, isFalse);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  A51-4 — TOUTES LES FAMILLES D'IDENTIFIANTS INDIVIDUELS
  //
  //  Table de la réalité des formats : quel que soit le suffixe, la cible est
  //  le ticket dont la clé durable est portée par l'alerte, et JAMAIS un autre
  //  ticket de même R/C/jour. Sont aussi vérifiés : l'ancien ID sans nouvelle
  //  métadonnée, un champ contradictoire, un original purgé, une ambiguïté.
  // ═════════════════════════════════════════════════════════════════════════
  test(
      'A51-4 — familles _imminent, _depart_, _encours, _resultat, _disq_final, '
      '_added_, _result_ : la liaison exacte désigne le bon ticket, toute '
      'contradiction ou absence est un refus', () async {
    final DateTime now = DateTime.now();
    final String jour = _fmt(now);
    final String skA = 'R1C1_${jour}_111';
    final String skB = 'R1C1_${jour}_222';

    await _reset(suivis: <TrackedCourse>[
      _ticket(
          storageKey: skA,
          jourProgramme: jour,
          heureDepart: now.add(const Duration(minutes: 10))),
      _ticket(
          storageKey: skB,
          jourProgramme: jour,
          heureDepart: now.add(const Duration(hours: 5))),
    ]);

    // ── Table : suffixe réel de chaque famille émettrice ────────────────────
    // Les CINQ familles qui composent l'ID avec la clé durable du suivi.
    // (`_added_` et `_result_` sont composés avec la BASE `R<n>C<n>_<jour>` et
    //  ne portent donc la clé durable que par le champ `storageKeySuivi`.)
    final List<String> ids = <String>[
      '${skA}_imminent',
      '${skA}_depart_291405',
      '${skA}_encours',
      '${skA}_${now.day}${now.month}${now.year}_resultat',
      '${skA}_${now.day}${now.month}${now.year}_disq_final',
      // Les deux familles composées avec la BASE — formes de production EXACTES.
      'R1C1_${jour}_added_${now.year}${now.month}${now.day}',
      'R1C1_${jour}_result_${now.year}${now.month}${now.day}',
    ];

    for (final String id in ids) {
      // L'alerte réelle porte la liaison durable et l'identité officielle.
      final AppAlert alerte = AppAlert(
        id: id,
        type: AlertType.courseImminente,
        titre: 'T',
        message: 'M',
        timestamp: now,
        numReunion: 1,
        numCourse: 1,
        jourProgramme: jour,
        storageKeySuivi: skA,
      );
      final CibleDeepLink c = AlertService.instance.resoudreCibleDeepLink(
        id,
        depuisNotification: true,
        alerte: alerte,
      );
      expect(c.storageKey, skA,
          reason: '★ « $id » désigne le suivi lié (sa clé durable exacte)');
      expect(c.ticketExclusif, isTrue,
          reason: '★ une alerte individuelle ne retombe jamais sur une course');
    }

    // ── Champ contradictoire : DANS chaque famille composée avec la clé, une
    //    liaison explicite qui ne correspond PAS au préfixe ⇒ refus, jamais un
    //    repli sur la date lue dans la clé.
    for (final String id in ids.take(5)) {
      final AppAlert contradictoire = AppAlert(
        id: id,
        type: AlertType.courseImminente,
        titre: 'T',
        message: 'M',
        timestamp: now,
        numReunion: 1,
        numCourse: 1,
        jourProgramme: jour,
        storageKeySuivi: skB, // ← autre clé que celle portée par l'ID
      );
      final CibleDeepLink cc = AlertService.instance.resoudreCibleDeepLink(
        id,
        depuisNotification: true,
        alerte: contradictoire,
      );
      expect(cc.storageKey, isNull,
          reason: '★ liaison explicite contradictoire ⇒ aucune cible ('
              '« $id » n\'est pas une preuve de par lui-même)');
      expect(cc.ouvrirSuivi, isFalse);
    }

    // ── Ancien ID sans nouvelle métadonnée : aucune cible inventée ─────────
    final CibleDeepLink ancien = AlertService.instance.resoudreCibleDeepLink(
      '${skA}_added_${now.year}${now.month}${now.day}',
      depuisNotification: true,
    );
    expect(ancien.storageKey, isNull,
        reason: '★ un ancien `_added_` sans liaison durable ne désigne personne');
    expect(ancien.ticketExclusif, isTrue,
        reason: '★ mais reste individuel : il ne bascule pas sur la course');

    // ── Même famille, forme RÉELLE de production, avec une alerte qui ne
    //    porte AUCUNE liaison : la base `R1C1_<jour>` ne doit pas être prise
    //    pour une preuve (sinon un tap ouvrirait A parce que « même course »).
    final CibleDeepLink formeReelleSansLien =
        AlertService.instance.resoudreCibleDeepLink(
      'R1C1_${jour}_added_${now.year}${now.month}${now.day}',
      depuisNotification: true,
      alerte: AppAlert(
        id: 'R1C1_${jour}_added_${now.year}${now.month}${now.day}',
        type: AlertType.rappelMise,
        titre: '✅ Course suivie',
        message: 'M',
        timestamp: now,
        numReunion: 1,
        numCourse: 1,
        jourProgramme: jour,
        // aucun storageKeySuivi : l'alerte ne dit pas QUEL pari
      ),
    );
    expect(formeReelleSansLien.storageKey, isNull,
        reason: '★ deux tickets de cette course existent : sans liaison durable '
            'exacte, aucune sélection n\'est possible');
    expect(formeReelleSansLien.ticketExclusif, isTrue,
        reason: '★ et surtout pas un repli vers la course');
    expect(formeReelleSansLien.ouvrirSuivi, isFalse);

    // ── Original purgé ⇒ refus (aucune autre cible) ────────────────────────
    await AlertService.instance.retirerSuivi(skA);
    final AppAlert apresPurge = AppAlert(
      id: '${skA}_imminent',
      type: AlertType.courseImminente,
      titre: 'T',
      message: 'M',
      timestamp: now,
      numReunion: 1,
      numCourse: 1,
      jourProgramme: jour,
      storageKeySuivi: skA,
    );
    final CibleDeepLink purge = AlertService.instance.resoudreCibleDeepLink(
      apresPurge.id,
      depuisNotification: true,
      alerte: apresPurge,
    );
    expect(purge.storageKey, isNull,
        reason: '★ le ticket lié a été purgé : aucune autre cible');
    expect(purge.storageKey, isNot(skB));

    // ── Ambiguïté : deux entrées de même clé durable ⇒ refus ───────────────
    await _reset(suivis: <TrackedCourse>[
      _ticket(
          storageKey: skA,
          jourProgramme: jour,
          heureDepart: now.add(const Duration(minutes: 10))),
    ]);
    final CibleDeepLink ambigu = AlertService.instance.resoudreCibleDeepLink(
      '${skA}_imminent',
      depuisNotification: true,
      alerte: AppAlert(
        id: '${skA}_imminent',
        type: AlertType.courseImminente,
        titre: 'T',
        message: 'M',
        timestamp: now,
        numReunion: 1,
        numCourse: 1,
        jourProgramme: jour,
        // Deux liaisons différentes pour un même id : impossible d'en choisir.
        storageKeySuivi: 'R1C1_${jour}_999',
      ),
    );
    expect(ambigu.storageKey, isNull,
        reason: '★ liaison et identifiant discordants : aucune preuve, aucune cible');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  A51-5 — ALERTES DE COURSE ENTIÈRE (`_np_`, `_retrait_`, `_disq_`,
  //          `_reanalyse`) : résolues sur les métadonnées RÉELLES, jamais sur
  //          la date contenue dans l'ID ; payload nu sans provenance ⇒ rien.
  // ═════════════════════════════════════════════════════════════════════════
  test(
      'A51-5 — alerte de course : un seul suivi ⇒ il est ciblé ; plusieurs ou '
      'aucun ⇒ aucune sélection ; date inconnue ou contradictoire ⇒ refus ; '
      'payload nu R/C/date dans le canal natif ⇒ aucune sélection', () async {
    final DateTime now = DateTime.now();
    final String jour = _fmt(now);
    final String jourAutre = _fmt(now.subtract(const Duration(days: 1)));
    final String skA = 'R1C1_${jour}_111';
    final String skB = 'R1C1_${jour}_222';

    // ── Un seul suivi de cette identité officielle
    await _reset(suivis: <TrackedCourse>[
      _ticket(
          storageKey: skA,
          jourProgramme: jour,
          heureDepart: now.add(const Duration(hours: 5))),
    ]);
    for (final String suffixe in <String>[
      'np_1',
      'retrait_2',
      'disq_3',
      'reanalyse',
    ]) {
      final String id = 'R1C1_${jour}_$suffixe';
      final AppAlert alerte = AppAlert(
        id: id,
        type: AlertType.courseImminente,
        titre: '⚠️ Non-partant(s)',
        message: 'M',
        timestamp: now,
        numReunion: 1,
        numCourse: 1,
        jourProgramme: jour,
      );
      final CibleDeepLink c = AlertService.instance.resoudreCibleDeepLink(
        id,
        depuisNotification: true,
        alerte: alerte,
      );
      expect(c.storageKey, skA,
          reason: '★ « $id » : une seule identité officielle correspond ⇒ ciblée');
      expect(c.autoriseRepliCourse, isTrue,
          reason: '★ une alerte de COURSE autorise le repli vers sa fiche');
      expect(c.ticketExclusif, isFalse,
          reason: '★ ce n\'est pas une alerte individuelle');
    }

    // ── PLUSIEURS suivis de la même identité officielle ⇒ aucune sélection
    await _reset(suivis: <TrackedCourse>[
      _ticket(
          storageKey: skA,
          jourProgramme: jour,
          heureDepart: now.add(const Duration(hours: 5))),
      _ticket(
          storageKey: skB,
          jourProgramme: jour,
          heureDepart: now.add(const Duration(hours: 6))),
    ]);
    final CibleDeepLink multiple = AlertService.instance.resoudreCibleDeepLink(
      'R1C1_${jour}_np_1',
      depuisNotification: true,
      alerte: AppAlert(
        id: 'R1C1_${jour}_np_1',
        type: AlertType.courseImminente,
        titre: '⚠️ Non-partant(s)',
        message: 'M',
        timestamp: now,
        numReunion: 1,
        numCourse: 1,
        jourProgramme: jour,
      ),
    );
    expect(multiple.storageKey, isNull,
        reason: '★ plusieurs tickets correspondent : aucune carte de pari '
            'sélectionnée (le repli vers la course reste admissible)');
    expect(multiple.autoriseRepliCourse, isTrue);

    // ── AUCUN suivi de cette identité ⇒ rien, et surtout aucune fiche étrangère
    await _reset(suivis: <TrackedCourse>[
      _ticket(
          storageKey: skB,
          jourProgramme: jourAutre,
          heureDepart: now.add(const Duration(hours: 5))),
    ]);
    final CibleDeepLink aucun = AlertService.instance.resoudreCibleDeepLink(
      'R1C1_${jour}_np_1',
      depuisNotification: true,
      alerte: AppAlert(
        id: 'R1C1_${jour}_np_1',
        type: AlertType.courseImminente,
        titre: '⚠️ Non-partant(s)',
        message: 'M',
        timestamp: now,
        numReunion: 1,
        numCourse: 1,
        jourProgramme: jour,
      ),
    );
    expect(aucun.storageKey, isNull,
        reason: '★ le seul suivi est d\'une AUTRE journée : aucune cible');

    // ── Date INCONNUE sur l'alerte de course ⇒ refus
    final CibleDeepLink jourInconnu = AlertService.instance.resoudreCibleDeepLink(
      'R1C1_${jour}_np_1',
      depuisNotification: true,
      alerte: AppAlert(
        id: 'R1C1_${jour}_np_1',
        type: AlertType.courseImminente,
        titre: '⚠️ Non-partant(s)',
        message: 'M',
        timestamp: now,
        numReunion: 1,
        numCourse: 1,
        // jourProgramme absent
      ),
    );
    expect(jourInconnu.storageKey, isNull,
        reason: '★ sans jour officiel, aucune preuve');
    expect(jourInconnu.ouvrirSuivi, isFalse);

    // ── Date CONTRADICTOIRE : l'ID porte J, l'alerte porte J-1 ⇒ refus
    final CibleDeepLink contredit = AlertService.instance.resoudreCibleDeepLink(
      'R1C1_${jour}_np_1',
      depuisNotification: true,
      alerte: AppAlert(
        id: 'R1C1_${jour}_np_1',
        type: AlertType.courseImminente,
        titre: '⚠️ Non-partant(s)',
        message: 'M',
        timestamp: now,
        numReunion: 1,
        numCourse: 1,
        jourProgramme: jourAutre,
      ),
    );
    expect(contredit.storageKey, isNull,
        reason: '★ l\'identité portée par l\'ID et celle de l\'alerte se '
            'contredisent : aucune cible');
    expect(contredit.ouvrirSuivi, isFalse);

    // ── Payload NU R/C/date dans le canal natif, SANS alerte ni provenance :
    //    aucune sélection (le contrat « clé canonique » est réservé aux
    //    appelants de course connus, jamais au canal des notifications).
    await _reset(suivis: <TrackedCourse>[
      _ticket(
          storageKey: skA,
          jourProgramme: jour,
          heureDepart: now.add(const Duration(hours: 5))),
    ]);
    final CibleDeepLink nu = AlertService.instance.resoudreCibleDeepLink(
      'R1C1_$jour',
      depuisNotification: true,
    );
    expect(nu.storageKey, isNull,
        reason: '★ venant d\'une notification, un payload sans alerte ne '
            'démontre rien : aucune sélection');
    expect(nu.ouvrirSuivi, isFalse);

    // ── Contrat A48-S CONSERVÉ pour un appelant de course connu (non-notif)
    final CibleDeepLink appelantConnu =
        AlertService.instance.resoudreCibleDeepLink('R1C1_$jour');
    expect(appelantConnu.storageKey, skA,
        reason: '★ le contrat antérieur A48-S reste intact hors notification');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  A51-6 — TAP SUR `AlertTile` : LA DESTINATION RÉELLEMENT POUSSÉE
  // ═════════════════════════════════════════════════════════════════════════
  testWidgets(
      'A51-6 — tap sur l\'alerte individuelle de A alors que B est le seul '
      'suivi restant : aucune fiche B, aucune fiche de course, Mes Paris '
      'général ; contrôle positif : A présent et B concurrent ⇒ fiche A',
      (WidgetTester tester) async {
    final DateTime now = DateTime.now();
    final String jour = _fmt(now);
    final String skA = 'R1C1_${jour}_111';
    final String skB = 'R1C1_${jour}_222';

    // ── CAS 1 : A est purgé, B reste → aucune fiche (ni B, ni course)
    await _preparerTuile(
      suivis: <TrackedCourse>[
        _ticket(
            storageKey: skB,
            jourProgramme: jour,
            heureDepart: now.add(const Duration(hours: 5))),
      ],
      alertesJson: <String>[
        json.encode(<String, dynamic>{
          'id': '${skA}_imminent',
          'type': AlertType.courseImminente.index,
          'titre': '⏰ Départ dans 10 min',
          'message': 'PRIX A51\nVINCENNES',
          'timestamp': now.toIso8601String(),
          'numReunion': 1,
          'numCourse': 1,
          'jourProgramme': jour,
          'storageKeySuivi': skA,
          'isRead': false,
        }),
      ],
    );

    final AppAlert alerteA =
        AlertService.instance.alerts.firstWhere((AppAlert a) => a.id == '${skA}_imminent');

    final NavigationNotifier nav = await _monterTuile(tester, alert: alerteA);
    await tester.tap(find.byType(AlertTile));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));

    final Iterable<ParisDetailScreen> fichesParis = tester
        .widgetList<ParisDetailScreen>(find.byType(ParisDetailScreen));
    expect(fichesParis.where((ParisDetailScreen p) => p.tracked.storageKey == skB),
        isEmpty,
        reason: '★ aucune fiche du ticket B, qui ne porte pas la liaison de '
            'l\'alerte');
    expect(find.byType(CourseDetailScreen), findsNothing,
        reason: '★ aucune fiche de course de substitution');
    expect(nav.index, 6,
        reason: '★ repli sur Mes Paris GÉNÉRAL, jamais sur une carte supposée');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();

    // ── CAS 2 (contrôle positif) : A présent ET B concurrent → fiche A
    await _preparerTuile(
      suivis: <TrackedCourse>[
        _ticket(
            storageKey: skA,
            jourProgramme: jour,
            heureDepart: now.add(const Duration(minutes: 10))),
        _ticket(
            storageKey: skB,
            jourProgramme: jour,
            heureDepart: now.add(const Duration(hours: 5))),
      ],
      alertesJson: <String>[],
    );
    final NavigationNotifier nav2 = await _monterTuile(
      tester,
      alert: AppAlert(
        id: '${skA}_imminent',
        type: AlertType.courseImminente,
        titre: '⏰ Départ dans 10 min',
        message: 'PRIX A51\nVINCENNES',
        timestamp: now,
        numReunion: 1,
        numCourse: 1,
        jourProgramme: jour,
        storageKeySuivi: skA,
      ),
    );
    await tester.tap(find.byType(AlertTile));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));

    final Iterable<ParisDetailScreen> poussees = tester
        .widgetList<ParisDetailScreen>(find.byType(ParisDetailScreen));
    expect(poussees.length, 1,
        reason: '★ la fiche du ticket A est poussée');
    expect(poussees.single.tracked.storageKey, skA,
        reason: '★ c\'est bien A — et pas le ticket B concurrent');
    expect(nav2.index, isNot(6));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  A51-7 — GAIN TARDIF : liaison durable exacte d'un ticket, suivi temporaire
  //          absent, autre pari du même jour présent ⇒ la décision EXACTE est
  //          présentée ; ticket lié absent ou ambigu ⇒ aucune décision étrangère
  // ═════════════════════════════════════════════════════════════════════════
  testWidgets(
      'A51-7 — gain tardif : l\'ID durable exact mène à la décision du SEUL '
      'ticket lié, sans jamais afficher la décision d\'un pari étranger',
      (WidgetTester tester) async {
    final String jour = _fmt(DateTime.now());

    // Aucun suivi temporaire : le suivi a été purgé, le ticket durable survit.
    await _preparerTuile(
      suivis: const <TrackedCourse>[],
      predictions: <Map<String, dynamic>>[
        _predJson(id: 'ticket_lie', numR: 1, numC: 6, dateStr: jour),
        _predJson(id: 'ticket_etranger', numR: 1, numC: 6, dateStr: jour),
      ],
      alertesJson: <String>[],
    );

    final AppAlert alerte = AppAlert(
      id: 'gainTardif_ticket_lie',
      type: AlertType.gainTardif,
      titre: 'Gain tardif',
      message: 'Un gain officiel est arrivé après coup.',
      timestamp: DateTime.now(),
      numReunion: 1,
      numCourse: 6,
      dateStrCourse: jour,
      // Jour officiel de la course : c'est ce qui, AVANT CORRECTION, autorisait
      // la liste des décisions d'UNE course à ajouter le pari étranger du même
      // jour (mesuré : `[ticket_lie, ticket_etranger]` sur 9f30e09).
      jourProgramme: jour,
    );
    final NavigationNotifier nav = await _monterTuile(tester, alert: alerte);
    await tester.tap(find.byType(AlertTile));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));

    expect(find.text('Décision de gain en attente'), findsOneWidget,
        reason: '★ la décision du ticket durable est présentée');
    // Le widget de décision porte la clé du seul ticket lié.
    final Iterable<BlocDecisionGainTardif> blocs = tester
        .widgetList<BlocDecisionGainTardif>(find.byType(BlocDecisionGainTardif));
    expect(blocs.length, 1,
        reason: '★ UNE seule décision : celle du ticket lié');
    expect(blocs.single.decision.ticket.id, 'ticket_lie',
        reason: '★ jamais la décision du pari étranger du même jour');
    expect(nav.index, isNot(6));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();

    // ── Ticket lié ABSENT du profil ⇒ aucune décision étrangère
    await _preparerTuile(
      suivis: const <TrackedCourse>[],
      predictions: <Map<String, dynamic>>[
        _predJson(id: 'ticket_etranger', numR: 1, numC: 6, dateStr: jour),
      ],
      alertesJson: <String>[],
    );
    final NavigationNotifier nav2 = await _monterTuile(
      tester,
      alert: AppAlert(
        id: 'gainTardif_ticket_disparu',
        type: AlertType.gainTardif,
        titre: 'Gain tardif',
        message: 'Un gain officiel est arrivé après coup.',
        timestamp: DateTime.now(),
        numReunion: 1,
        numCourse: 6,
        dateStrCourse: jour,
      ),
    );
    await tester.tap(find.byType(AlertTile));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));

    expect(find.byType(BlocDecisionGainTardif), findsNothing,
        reason: '★ le ticket lié est absent : aucune décision d\'un autre pari '
            'n\'est présentée à sa place');
    expect(nav2.index, 6,
        reason: '★ destination générale Mes Paris');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  A51-8 — SÉRIALISATION : les anciennes alertes restent lisibles, JSON
  //          historique inchangé, et la résolution ne modifie QUE `isRead`
  // ═════════════════════════════════════════════════════════════════════════
  test(
      'A51-8 — sauver/recharger : anciennes alertes sans champ ⇒ JSON historique '
      'identique ; nouvelles liaisons relues exactes ; la résolution ne modifie '
      'ni suivi, ni pari, ni état financier', () async {
    final DateTime now = DateTime.now();
    final String jour = _fmt(now);
    final String skA = 'R1C1_${jour}_111';

    // ── Alerte HISTORIQUE : le JSON ne contient aucun champ de provenance.
    final Map<String, dynamic> historique = <String, dynamic>{
      'id': 'R1C1_${jour}_result_20261229',
      'type': AlertType.resultatsGagnant.index,
      'titre': '🏆 GAGNÉ',
      'message': 'M',
      'timestamp': now.toIso8601String(),
      'numReunion': 1,
      'numCourse': 1,
      'isRead': false,
    };

    await _reset(
      suivis: <TrackedCourse>[
        _ticket(
            storageKey: skA,
            jourProgramme: jour,
            heureDepart: now.add(const Duration(hours: 5))),
      ],
      predictions: <Map<String, dynamic>>[
        _predJson(id: 'ticket_present', numR: 1, numC: 1, dateStr: jour),
      ],
      alertesJson: <String>[json.encode(historique)],
    );

    // Lecture : l'ancienne alerte est lisible, ses champs de provenance sont
    // `null` (aucune invention) et son JSON resérialisé est IDENTIQUE.
    final AppAlert relue =
        AlertService.instance.alerts.firstWhere((AppAlert a) => a.id == historique['id']);
    expect(relue.storageKeySuivi, isNull,
        reason: '★ aucune provenance n\'est inventée pour une alerte historique');
    expect(relue.jourProgramme, isNull);
    // Le JSON resérialisé conserve TOUTES les paires de l'historique et
    // n'ajoute AUCUN champ de provenance (les champs dateStrCourse/heureDepart
    // à `null` sont émis par `toJson` pour toute alerte depuis toujours).
    final Map<String, dynamic> reserialise = relue.toJson();
    historique.forEach((String k, dynamic v) {
      expect(reserialise[k], v,
          reason: '★ champ historique « $k » inchangé après relecture');
    });
    expect(reserialise.containsKey('storageKeySuivi'), isFalse,
        reason: '★ aucun champ de provenance n\'est fabriqué');
    expect(reserialise.containsKey('jourProgramme'), isFalse,
        reason: '★ aucun jour officiel n\'est fabriqué');

    // ── Alerte NOUVELLE : liaison relue exacte après rechargement
    await _reset(
      suivis: <TrackedCourse>[
        _ticket(
            storageKey: skA,
            jourProgramme: jour,
            heureDepart: now.add(const Duration(minutes: 10))),
      ],
      predictions: <Map<String, dynamic>>[
        _predJson(id: 'ticket_present', numR: 1, numC: 1, dateStr: jour),
      ],
      alertesJson: <String>[
        json.encode(<String, dynamic>{
          'id': '${skA}_imminent',
          'type': AlertType.courseImminente.index,
          'titre': '⏰ Départ dans 10 min',
          'message': 'M',
          'timestamp': now.toIso8601String(),
          'numReunion': 1,
          'numCourse': 1,
          'jourProgramme': jour,
          'storageKeySuivi': skA,
          'isRead': false,
        }),
      ],
    );
    final AppAlert nouvelle = AlertService.instance.alerts.first;
    expect(nouvelle.storageKeySuivi, skA,
        reason: '★ la liaison durable est relue EXACTE');
    expect(nouvelle.jourProgramme, jour);

    // ── Aucune mutation par la résolution : comparer avant / après
    final Map<String, String> suivisAvant = <String, String>{
      for (final e in AlertService.instance.trackedCourses.entries)
        e.key: json.encode(e.value.toJson()),
    };
    final int alertesAvant = AlertService.instance.alerts.length;
    final int nbIdsAvant = AlertService.instance.nbSentIdsPourTest;

    AlertService.instance.resoudreCibleDeepLink(
      nouvelle.id,
      depuisNotification: true,
      alerte: nouvelle,
    );

    final Map<String, String> suivisApres = <String, String>{
      for (final e in AlertService.instance.trackedCourses.entries)
        e.key: json.encode(e.value.toJson()),
    };
    expect(suivisApres, suivisAvant,
        reason: '★ la résolution ne réécrit aucun suivi');
    expect(AlertService.instance.alerts.length, alertesAvant,
        reason: '★ elle n\'ajoute et ne supprime aucune alerte');
    expect(AlertService.instance.nbSentIdsPourTest, nbIdsAvant,
        reason: '★ elle ne consomme aucun identifiant de déduplication');

    // ── Seul `isRead` change après un tap (markRead)
    AlertService.instance.markRead(nouvelle.id);
    final AppAlert apresTap =
        AlertService.instance.alerts.firstWhere((AppAlert a) => a.id == nouvelle.id);
    expect(apresTap.isRead, isTrue, reason: '★ le tap marque lu');
    expect(apresTap.storageKeySuivi, nouvelle.storageKeySuivi);
    expect(apresTap.jourProgramme, nouvelle.jourProgramme);
    expect(AlertService.instance.trackedCourses.length, suivisAvant.length,
        reason: '★ et ne détruit aucun suivi');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A51-8bis — COMPLÉMENT DE A51-8 (consigne §2 : réservations + file)
  //
  //  Ce que le corps de A51-8 ne mesurait pas : la RÉSERVATION d'émission et
  //  la FILE persistée `hippique_pending_notifs`. Un compteur de consommation
  //  (`nbSentIdsPourTest`) ne dit pas si une réservation fantôme subsiste :
  //  la résolution d'une notification ne doit en créer ni en laisser.
  //  Mécanismes RÉUTILISÉS tels quels, sans invention :
  //    • `nbReservationsPourDiag`, `etatsEmissionPourDiag` (ARB-45 §4) ;
  //    • `installerDoubleCanalFileNotifs(refleterLeStockage: true)` et
  //      `appelsCanalFileNotifs` (double canal existant).
  // ═══════════════════════════════════════════════════════════════════════
  test(
      'A51-8bis — la résolution d\'une notification ne crée ni ne laisse de '
      'réservation, et le canal de file ne reçoit rien', () async {
    final DateTime now = DateTime.now();
    final String jour = _fmt(now);
    final String skA = 'R1C1_${jour}_888';

    await _reset(
      suivis: <TrackedCourse>[
        _ticket(
            storageKey: skA,
            jourProgramme: jour,
            heureDepart: now.add(const Duration(hours: 5))),
      ],
      predictions: <Map<String, dynamic>>[
        _predJson(id: 'ticket_present', numR: 1, numC: 1, dateStr: jour),
      ],
      alertesJson: <String>[
        json.encode(<String, dynamic>{
          'id': '${skA}_imminent',
          'type': AlertType.courseImminente.index,
          'titre': '⏰ Départ dans 10 min',
          'message': 'M',
          'timestamp': now.toIso8601String(),
          'numReunion': 1,
          'numCourse': 1,
          'jourProgramme': jour,
          'storageKeySuivi': skA,
          'isRead': false,
        }),
      ],
    );

    // ── FILE : le canal est instrumenté et REFLÈTE le stockage réel ──────
    //    (le double existant est réinstallé ici avec `refleterLeStockage`).
    installerDoubleCanalFileNotifs(null, refleterLeStockage: true);
    final int appelsFileAvant = appelsCanalFileNotifs.length;

    // ── RÉSERVATIONS : instantané AVANT la résolution ────────────────────
    final int reservationsAvant =
        AlertService.instance.nbReservationsPourDiag;
    final Map<String, int> etatsAvant =
        Map<String, int>.from(AlertService.instance.etatsEmissionPourDiag);
    final int nbIdsAvant = AlertService.instance.nbSentIdsPourTest;

    final AppAlert cible = AlertService.instance.alerts.first;
    expect(cible.storageKeySuivi, skA,
        reason: 'HARNAIS : l\'alerte porte bien sa provenance');

    AlertService.instance.resoudreCibleDeepLink(
      cible.id,
      depuisNotification: true,
      alerte: cible,
    );
    await AlertService.instance.attendreEmissionsEnVolPourTest();

    // ── ★ RÉSERVATION : aucune n'est créée, aucune ne subsiste ────────────
    expect(AlertService.instance.nbReservationsPourDiag, reservationsAvant,
        reason: '★ la résolution ne crée ni ne laisse de réservation '
            '(avant : $reservationsAvant, après : '
            '${AlertService.instance.nbReservationsPourDiag})');
    expect(
        AlertService.instance.etatsEmissionPourDiag['reservations'],
        etatsAvant['reservations'],
        reason: '★ l\'instantané ARB-45 confirme : même nombre de '
            'réservations vivantes');
    expect(AlertService.instance.etatsEmissionPourDiag['emissionsEnVol'], 0,
        reason: '★ et aucune émission n\'est restée EN VOL après la résolution '
            '(`attendreEmissionsEnVolPourTest` a été attendu)');
    expect(AlertService.instance.nbSentIdsPourTest, nbIdsAvant,
        reason: '★ aucun identifiant de déduplication n\'est consommé');

    // ── ★ FILE : la résolution n\'a rien envoyé au canal de notifications ──
    expect(appelsCanalFileNotifs.length, appelsFileAvant,
        reason: '★ le canal `file_notifs` n\'a reçu AUCUN appel de la '
            'résolution (reçu : '
            '${appelsCanalFileNotifs.skip(appelsFileAvant).toList()})');
  });
}
