// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 2 — §5.2 : LE FILTRE `estMise` DE L'ALERTE « DERNIÈRE CHANCE »
//  NE SUPPRIME QUE LA COURSE RÉELLEMENT MISÉE — TÉMOINS PERMANENTS
//
//  ── LE DÉFAUT QUE CES TÉMOINS INTERDISENT DE RÉINTRODUIRE ────────────────
//
//  Dans `lib/services/alert_service.dart` (bloc `estMise`, l.4136–4148), le
//  code d'avant correction rapprochait le ticket suivi de la course à alerter
//  par le seul couple (n° de course, nom d'hippodrome) :
//
//      tc.numCourse == item.course.numCourse &&
//      tc.hippodrome.toUpperCase() == item.reunion.lieu.toUpperCase() &&
//      tc.miseEngagee != null && tc.miseEngagee! > 0
//
//  Deux défauts en découlent, mesurables :
//   ① UN TICKET D'UNE AUTRE JOURNÉE (même R/C, même hippodrome) supprimait
//      l'alerte légitime de la course du jour ;
//   ② UN TICKET D'UNE AUTRE RÉUNION portant le même numéro de course
//      (`R1C1` vs `R2C1` au même hippodrome) supprimait aussi l'alerte.
//
//  ── CE QUE CES TÉMOINS EXIGENT ───────────────────────────────────────────
//
//   A48-Z-1  ticket d'une AUTRE JOURNÉE          → l'alerte est ÉMISE
//   A48-Z-2  ticket d'une AUTRE RÉUNION (même C)  → l'alerte est ÉMISE
//   A48-Z-3  identité PLEINEMENT CONCORDANTE     → l'alerte est SUPPRIMÉE
//   A48-Z-4  identité INDÉTERMINÉE (jour absent)  → aucune association
//                                                  erronée : alerte ÉMISE
//
//  ── CHEMIN DE PRODUCTION EXERCÉ, SANS AUCUN CONTOURNEMENT ───────────────
//
//      AlertService.instance.recalculerCoursesConseilIA(reunions)  (public)
//      AlertService.instance.setPmuProvider(pmu)                    (public)
//      AlertService.init()                                          (public)
//        → _load() → _startWatchdog() → _checkAlerts()  ← APPEL IMMÉDIAT
//            → bloc `estMise` → identiteCourseDemontree(...)
//                → _addAlert(AppAlert(type: derniereChance))
//
//  Aucune méthode privée n'est appelée depuis ce fichier.
//
//  ⚠️ FICHIER DE TEST UNIQUEMENT. Aucune ligne de production n'est modifiée,
//     aucune assertion n'est affaiblie, aucun service n'est contourné : le
//     réseau PMU est substitué par `http.runWithClient` + `MockClient` et le
//     service réel `AlertService` est le seul producteur d'alertes.
// ═══════════════════════════════════════════════════════════════════════════

library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/providers/pmu_provider.dart';
import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/arrivee_officielle_service.dart';
import 'package:pronostic_hippique/services/elo_service.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';

import 'support/double_canal_file_notifs.dart';

// ─────────────────────────────── Outils date ────────────────────────────────

/// `ddmmyyyy` **zéro-paddée** — le seul format que la production produit et
/// reconnaît (`identiteCourseDemontree` → `jjmmaaaaDepuisDateStr`).
String _dmy(DateTime d) => '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

/// `storageKey` d'un ticket suivi : `R{nR}C{nC}_ddmmyyyy` **zéro-paddé**.
/// `_load()` purge toute clé qui ne satisfait pas `R\d+C\d+_\d{8}`.
String _storageKey(int numR, int numC, DateTime jour, String suffixe) =>
    'R${numR}C${numC}_${_dmy(jour)}_a48z$suffixe';

// ──────────────────────────── Préférences simulées ──────────────────────────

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

/// Préférences minimales. AUCUNE clé `alert_config_v2` n'est écrite : le
/// service retombe alors sur `AlertConfig.defaut`, où `scopeToutes == true`
/// et `activerDerniereChance == true` — c'est le réglage de premier démarrage.
Map<String, Object> _prefs({List<TrackedCourse> tracked = const []}) =>
    <String, Object>{
      'ia_precision_migrated_v3': true,
      'ia_poids_v3': json.encode(<String, dynamic>{
        ..._poidsDefaut,
        'nbMisesAJour': 0,
        'calibrationScore': 50.0,
      }),
      'ia_seuils_v1': json.encode(<String, dynamic>{}),
      'ia_precision_v2': json.encode(<String, dynamic>{}),
      'ia_stats_labels_v1': json.encode(<String, dynamic>{}),
      'ia_stats_types_v1': <String>[],
      'ia_journal_v2': <String>[],
      'user_predictions_v2': <String>[],
      'tracked_courses_v1':
          tracked.map((TrackedCourse t) => json.encode(t.toJson())).toList(),
      // Critères Conseils IA : bouton ON, aucun critère → toutes les courses.
      'conseils_filtres_actifs': true,
      'conseils_filtres_types_paris': <String>[],
      'conseils_filtres_hippodromes': <String>[],
      'conseils_filtres_disciplines': <String>[],
      'conseils_filtres_confiance_min': 0,
    };

// ─────────────────────────── Fixtures de courses ────────────────────────────

List<ZtPartant> _partants() => <ZtPartant>[
  for (final List<Object> e in <List<Object>>[
    <Object>['7', 91.0],
    <Object>['3', 74.0],
  ])
    ZtPartant(
      numero: e[0] as String,
      nom: 'CHEVAL_${e[0]}',
      driver: 'DRIVER',
      entraineur: 'ENTRAINEUR',
      proprietaire: 'PROPRIETAIRE',
      gains: '1000',
      record: '1a',
      musique: '1a',
      cote: '5.0',
      ageSexe: 'H5',
      scoreIA: e[1] as double,
    ),
];

/// Course dont l'instant de départ est **réellement** `maintenant + 30 min`
/// (`departEpochMs`), et dont le jour du programme est `maintenant`.
///
/// 30 min place `diffMin` DANS la fenêtre 25–35 min du bloc « Dernière
/// chance » (l.4122), et HORS de toutes les autres fenêtres :
///   • imminente `diffMin <= 15` → non ;
///   • départ `-2 <= diffMin <= 0`   → non ;
///   • en cours `-30 < diffMin < -2` → non ;
///   • résultats `diffMin <= -10`    → non ;
///   • DQ pendant la course `-35 < diffMin < -1` → non.
/// Un seul chemin peut donc produire une alerte : le bloc `estMise`.
ZtCourse _course({
  required int numCourse,
  required String nom,
  required DateTime maintenant,
}) =>
    ZtCourse(
      numCourse: numCourse,
      anchor: 'R1C$numCourse',
      nom: nom,
      heure: '${(maintenant.add(const Duration(minutes: 30))).hour}'
          ':${(maintenant.add(const Duration(minutes: 30))).minute.toString().padLeft(2, '0')}',
      distance: '2850m',
      prix: '50000',
      type: 'Trot Attelé',
      piste: '',
      categorie: '',
      isQuinte: false,
      isQuarte: false,
      pronosticZt: const <int>[],
      partants: _partants(),
      dateStr: _dmy(maintenant),
      departEpochMs:
          maintenant.add(const Duration(minutes: 30)).millisecondsSinceEpoch,
    );

ZtReunion _reunion({
  required String code,
  required String lieu,
  required DateTime maintenant,
  required ZtCourse course,
}) =>
    ZtReunion(
      code: code,
      lieu: lieu,
      discipline: 'Trot',
      dateStr: _dmy(maintenant),
      courses: <ZtCourse>[course],
    );

/// Ticket suivi — `miseEngagee` > 0, jour du programme explicite ou `null`.
TrackedCourse _ticket({
  required int numR,
  required int numC,
  required String storageKey,
  required DateTime heureDepart,
  String? jourProgramme,
  double mise = 20.0,
}) =>
    TrackedCourse(
      numReunion: numR,
      numCourse: numC,
      nomCourse: 'PRIX A48-Z R$numR C$numC',
      hippodrome: 'VINCENNES',
      heureDepart: heureDepart,
      jourProgramme: jourProgramme,
      numeroCheval: 7,
      nomCheval: 'CHEVAL_7',
      miseEngagee: mise,
      typePari: 'Simple Gagnant',
      numerosJoues: const <int>[7],
      cote: 5.0,
      storageKey: storageKey,
    );

// ────────────────────────────── Réseau simulé ───────────────────────────────

Future<T> _avecReseau<T>(Future<T> Function() action) {
  final MockClient client = MockClient((http.Request r) async {
    const Map<String, String> entetes = <String, String>{
      'content-type': 'application/json'
    };
    final String p = r.url.path;
    if (p.contains('programme')) {
      return http.Response('{"programme":{"reunions":[]}}', 200,
          headers: entetes);
    }
    if (p.contains('rapports-definitifs')) {
      return http.Response('[]', 200, headers: entetes);
    }
    return http.Response('{}', 200, headers: entetes);
  });
  return http.runWithClient(action, () => client);
}

// ──────────────────────────────── Harnais ───────────────────────────────────

Future<void> _reset({List<TrackedCourse> tracked = const []}) async {
  SharedPreferences.setMockInitialValues(_prefs(tracked: tracked));
  SharedPreferences.resetStatic();
  installerDoubleCanalFileNotifs(null);
  AlertService.instance.reinitialiserChaineFilePourTest();
  ZoneTurfService.viderCachePourResetComplet();
  await EloService.instance.reinitialiser();
  await ArriveeOfficielleService.instance.charger();
  await IaMemoryService.instance.recharger();
}

/// Ouvre les alertes par le point d'entrée PUBLIC de production.
/// `init()` déclenche `_checkAlerts()` immédiatement : aucune attente de 60 s.
Future<void> _ouvrirAlertes(PmuProvider pmu) async {
  AlertService.instance.setPmuProvider(pmu);
  await AlertService.init();
}

/// Laisse progresser l'horloge RÉELLE jusqu'à ce que [c] soit vraie.
Future<bool> _attendreQue(bool Function() c, {int ms = 4000}) async {
  int ecoule = 0;
  while (ecoule < ms) {
    if (c()) return true;
    await Future<void>.delayed(const Duration(milliseconds: 10));
    ecoule += 10;
  }
  return c();
}

/// Ferme proprement le scénario : purge les courses suivies.
///
/// ⚠️ MESURÉ — `dispose()` NE DOIT PAS être appelé entre deux scénarios :
/// `ChangeNotifier.dispose()` est IRRÉVERSIBLE et toute utilisation ultérieure
/// du singleton lève « A AlertService was used after being disposed ». La
/// libération finale a lieu UNE SEULE FOIS, dans `tearDownAll`.
Future<void> _fermerAlertes() async {
  for (final String k in AlertService.instance.trackedCourses.keys.toList()) {
    await AlertService.instance.retirerSuivi(k);
  }
}

/// Exécute un scénario complet : préférences, ticket suivi, course à alerter,
/// puis le VRAI chemin `setPmuProvider` → `init()` → `_checkAlerts()`.
///
/// Rend la liste des alertes « Dernière chance » émises pour ce scénario.
Future<List<AppAlert>> _scenario({
  required DateTime maintenant,
  required String nomCourse,
  required ZtCourse course,
  required ZtReunion reunion,
  required List<TrackedCourse> tracked,
}) async {
  await _reset(tracked: tracked);

  // Les critères Conseils IA sont recalculés par le point d'entrée public :
  // c'est ce qui remplit `_coursesMatchingConseils`, lu par `_checkAlerts()`.
  await AlertService.instance
      .recalculerCoursesConseilIA(<ZtReunion>[reunion]);

  // TÉMOIN DE NON-VACUITÉ : sans course dans le vivier, l'absence d'alerte
  // ne prouverait rien.
  expect(
    AlertService.instance.coursesConseilIA.length,
    1,
    reason: 'TÉMOIN : la course à alerter est bien dans les critères Conseils IA',
  );

  try {
    await _avecReseau(() async {
      // `PmuProvider()` déclenche `loadProgramme()` : il est construit
      // À L'INTÉRIEUR du client simulé (sinon flutter_test répond 400).
      final PmuProvider pmu = PmuProvider();
      await _ouvrirAlertes(pmu);
      // L'émission d'alerte est asynchrone (chaîne de notification) :
      // on attend un ÉVÉNEMENT réel, jamais une durée arbitraire.
      await _attendreQue(() => AlertService.instance.alerts.isNotEmpty);
      await AlertService.instance.attendreEmissionsEnVolPourTest();
    });
  } finally {
    await _fermerAlertes();
  }

  // L'identifiant de production est
  // `'derniere_chance_${item.course.nom}_${item.reunion.lieu}_<date>'` et
  // `item.course.nom` vaut ici `'PRIX A48Z_<n>'` : le marqueur cherché est
  // donc `nomCourse` lui-même — et non un second préfixe.
  return AlertService.instance.alerts
      .where((AppAlert a) => a.id.contains(nomCourse))
      .toList();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDownAll(() {
    AlertService.instance.dispose();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A48-Z-1 — UN TICKET D'UNE AUTRE JOURNÉE NE SUPPRIME PAS L'ALERTE
  //
  //  Ticket suivi : R1C1, jour du programme = HIER, mise 20 €.
  //  Course à alerter : R1C1, jour du programme = AUJOURD'HUI, départ +30 min.
  //
  //  Même numéro de course, même hippodrome (VINCENNES) — le rapprochement
  //  d'avant correction les confondait et supprimait l'alerte légitime.
  // ═══════════════════════════════════════════════════════════════════════
  test(
      'A48-Z-1 — un ticket suivi d\'une AUTRE JOURNÉE (même R/C, même '
      'hippodrome) ne supprime pas l\'alerte « Dernière chance »', () async {
    final DateTime maintenant = DateTime.now();
    final DateTime hier = maintenant.subtract(const Duration(days: 1));
    const String nom = 'A48Z_1';

    final ZtCourse course =
        _course(numCourse: 1, nom: 'PRIX $nom', maintenant: maintenant);
    final ZtReunion reunion = _reunion(
      code: 'R1',
      lieu: 'VINCENNES',
      maintenant: maintenant,
      course: course,
    );

    final TrackedCourse ticket = _ticket(
      numR: 1,
      numC: 1,
      storageKey: _storageKey(1, 1, hier, 'j1'),
      heureDepart: maintenant.add(const Duration(minutes: 30)),
      jourProgramme: _dmy(hier), // ← LA VEILLE
      mise: 20.0,
    );

    final List<AppAlert> emises = await _scenario(
      maintenant: maintenant,
      nomCourse: nom,
      course: course,
      reunion: reunion,
      tracked: <TrackedCourse>[ticket],
    );

    expect(emises.length, 1,
        reason: 'Le ticket d\'une AUTRE JOURNÉE ne démontre pas l\'identité de '
            'la course du jour : l\'alerte légitime doit être ÉMISE');
    expect(emises.first.type, AlertType.derniereChance);
    expect(emises.first.id, contains('VINCENNES'));
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A48-Z-2 — UN TICKET D'UNE AUTRE RÉUNION (MÊME N° DE COURSE) NE
  //             SUPPRIME PAS L'ALERTE
  //
  //  Ticket suivi : R1C1, jour = aujourd'hui, mise 20 €.
  //  Course à alerter : R2C1, jour = aujourd'hui, même hippodrome.
  //  Le numéro de course est identique (1), la réunion diffère (R1 ≠ R2).
  // ═══════════════════════════════════════════════════════════════════════
  test(
      'A48-Z-2 — un ticket suivi d\'une AUTRE RÉUNION portant le même numéro '
      'de course ne supprime pas l\'alerte « Dernière chance »', () async {
    final DateTime maintenant = DateTime.now();
    const String nom = 'A48Z_2';

    final ZtCourse course =
        _course(numCourse: 1, nom: 'PRIX $nom', maintenant: maintenant);
    final ZtReunion reunion = _reunion(
      code: 'R2',
      lieu: 'VINCENNES',
      maintenant: maintenant,
      course: course,
    );

    final TrackedCourse ticket = _ticket(
      numR: 1, // ← AUTRE réunion
      numC: 1, // ← même numéro de course
      storageKey: _storageKey(1, 1, maintenant, 'j2'),
      heureDepart: maintenant.add(const Duration(minutes: 30)),
      jourProgramme: _dmy(maintenant),
      mise: 20.0,
    );

    final List<AppAlert> emises = await _scenario(
      maintenant: maintenant,
      nomCourse: nom,
      course: course,
      reunion: reunion,
      tracked: <TrackedCourse>[ticket],
    );

    expect(emises.length, 1,
        reason: 'R1C1 ≠ R2C1 : le ticket d\'une autre réunion ne démontre pas '
            'l\'identité de la course à alerter — l\'alerte doit être ÉMISE');
    expect(emises.first.id, contains('VINCENNES'));
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A48-Z-3 — UNE IDENTITÉ PLEINEMENT CONCORDANTE SUPPRIME L'ALERTE
  //
  //  Ticket suivi : R1C1, jour = aujourd'hui, mise 20 € > 0.
  //  Course à alerter : R1C1, jour = aujourd'hui.
  //  Triplet (jour officiel du programme, n° réunion, n° course) identique
  //  ET mise engagée > 0 ⇒ « déjà misé » ⇒ PAS d'alerte.
  // ═══════════════════════════════════════════════════════════════════════
  test(
      'A48-Z-3 — un ticket d\'identité PLEINEMENT CONCORDANTE (même jour '
      'officiel, même réunion, même course, mise > 0) supprime l\'alerte',
      () async {
    final DateTime maintenant = DateTime.now();
    const String nom = 'A48Z_3';

    final ZtCourse course =
        _course(numCourse: 1, nom: 'PRIX $nom', maintenant: maintenant);
    final ZtReunion reunion = _reunion(
      code: 'R1',
      lieu: 'VINCENNES',
      maintenant: maintenant,
      course: course,
    );

    final TrackedCourse ticket = _ticket(
      numR: 1,
      numC: 1,
      storageKey: _storageKey(1, 1, maintenant, 'j3'),
      heureDepart: maintenant.add(const Duration(minutes: 30)),
      jourProgramme: _dmy(maintenant),
      mise: 20.0,
    );

    final List<AppAlert> emises = await _scenario(
      maintenant: maintenant,
      nomCourse: nom,
      course: course,
      reunion: reunion,
      tracked: <TrackedCourse>[ticket],
    );

    expect(emises, isEmpty,
        reason: 'Identité pleinement concordante ET mise > 0 : la course est '
            'déjà misée, l\'alerte « Dernière chance » ne doit PAS être émise');

    // TÉMOIN DE NON-VACUITÉ INVERSE : le silence n\'est pas dû à un vivier vide
    // (déjà vérifié dans `_scenario`) ni à un service muet — la course existe
    // bien dans les critères Conseils IA à cet instant.
    expect(AlertService.instance.coursesConseilIA.length, 1);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A48-Z-4 — UNE IDENTITÉ INDÉTERMINÉE NE PRODUIT AUCUNE ASSOCIATION
  //             ERRONÉE
  //
  //  Ticket suivi : R1C1, jour du programme ABSENT (`null`), mise 20 €.
  //  Sans jour officiel, `identiteCourseDemontree` rend `false` : rien n'est
  //  démontré. Le filtre ne doit DONC PAS rapprocher ce ticket de la course
  //  du jour — l'alerte est émise, et aucune association n'est inventée.
  // ═══════════════════════════════════════════════════════════════════════
  test(
      'A48-Z-4 — une identité INDÉTERMINÉE (jour du programme absent) ne '
      'produit aucune association erronée : l\'alerte est émise', () async {
    final DateTime maintenant = DateTime.now();
    const String nom = 'A48Z_4';

    final ZtCourse course =
        _course(numCourse: 1, nom: 'PRIX $nom', maintenant: maintenant);
    final ZtReunion reunion = _reunion(
      code: 'R1',
      lieu: 'VINCENNES',
      maintenant: maintenant,
      course: course,
    );

    final TrackedCourse ticket = _ticket(
      numR: 1,
      numC: 1,
      storageKey: _storageKey(1, 1, maintenant, 'j4'),
      heureDepart: maintenant.add(const Duration(minutes: 30)),
      jourProgramme: null, // ← identité INDÉTERMINÉE
      mise: 20.0,
    );

    final List<AppAlert> emises = await _scenario(
      maintenant: maintenant,
      nomCourse: nom,
      course: course,
      reunion: reunion,
      tracked: <TrackedCourse>[ticket],
    );

    expect(emises.length, 1,
        reason: 'Sans jour officiel du programme, l\'identité n\'est pas '
            'démontrée : aucune association ne doit être inventée, donc '
            'l\'alerte doit être ÉMISE');
  });
}
