// ═══════════════════════════════════════════════════════════════════════════
//  MANDAT 22/12 — CORRECTION 1 : TÉMOIN DISCRIMINANT
//  « Isoler le verdict et le montant de chaque ticket »
//
//  ── CE QUI EST EXERCÉ, PAR LE CHEMIN RÉEL DE PRODUCTION ───────────────────
//      AlertService.init()  →  _checkAlerts()  →  _fetchResultatAuto()
//  Aucune méthode privée n'est appelée : `init()` est public et déclenche
//  `_checkAlerts()` immédiatement (watchdog), exactement comme en production.
//
//  ── LES QUATRE LIGNES DU TABLEAU DU MANDAT ────────────────────────────────
//  Arrivée définitive 7–4–2–9–1 ; rapport Gagnant 18,00 € pour 1 € sur le 7 ;
//  rapport Placé 4,20 € pour 1 € sur CHACUN des trois placés ; mise 20 €
//  jouée isolément, sans remboursement.
//
//   | Ticket de 20 €            | Net attendu |
//   |---------------------------|-------------:|
//   | Simple Gagnant, cheval 7  |      +340 €  |
//   | Simple Gagnant, cheval 4  |       −20 €  |
//   | Simple Placé,  cheval 7   |       +64 €  |
//   | Simple Placé,  cheval 4   |       +64 €  |
//
//  Le « net » lu ici est celui que l'application affiche : `gainRetenuNet`
//  (brut retenu − mise réellement engagée). Pour un Simple Gagnant de 20 € à
//  ×18,00 : brut 360 €, net 340 €.
//
//  ── DONNÉES DU TÉMOIN : COMPLÈTES ET DATÉES DU MÊME JOUR ──────────────────
//  Le départ du suivi est relatif à l'horloge ; `dateStr` du pari est donc
//  calculé sur la MÊME date, jamais figé sur 20/11/2026. Les numéros joués et
//  le code PMU officiel sont renseignés, conformes à la saisie effective.
//
//  ── RÉSEAU ────────────────────────────────────────────────────────────────
//  `http.runWithClient(..., () => MockClient(...))` : aucun appel réel.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/pmu_models.dart';
import 'package:pronostic_hippique/providers/pmu_provider.dart';
import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/arrivee_officielle_service.dart';
import 'package:pronostic_hippique/services/elo_service.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';
import 'package:pronostic_hippique/services/gain_pmu_types.dart' show EtatGain;

/// Jour au format PMU `JJMMAAAA` — jour du PROGRAMME du ticket
/// (MANDAT CORRECTIF A05/A29/A47 : seule identité admise pour une
/// écriture financière, comme en production).
String _dmy(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';



// ─────────────────────────── Constantes de scénario ─────────────────────────

/// Arrivée officielle publiée : 7 gagnant, 4 et 2 payés au Simple Placé.
const List<int> kArrivee = <int>[7, 4, 2, 9, 1];

/// Mise engagée, identique pour les quatre lignes du tableau.
const double kMise = 20.0;

/// Rapport Gagnant publié : 18,00 € pour 1 €.
const double kCoteGagnant = 18.00;

/// Rapport Placé publié, le MÊME pour les trois chevaux payés : 4,20 €.
const double kRapportPlace = 4.20;

/// Net attendu d'un Simple Gagnant sur le 7 : 20 × 18,00 − 20 = 340 €.
const double kNetSimpleGagnant = kMise * kCoteGagnant - kMise;

/// Net attendu d'un Simple Placé payé : 20 × 4,20 − 20 = 64 €.
const double kNetSimplePlace = kMise * kRapportPlace - kMise;

// ───────────────────────── Faux serveur PMU (aucun réseau) ──────────────────

/// Le libellé officiel est INDISPENSABLE : `varianteDepuisLibelle('')` rend
/// `illisible`, et un rapport illisible est écarté par `rapportPublieDepuisApi`
/// — le moteur ne pourrait alors rien démontrer. Les libellés ci-dessous sont
/// ceux que l'API PMU publie réellement.
Map<String, dynamic> _bloc(
        String type, List<String> combinaisons, int centimes,
        {required String libelle}) =>
    <String, dynamic>{
      'typePari': type,
      'rapports': <Map<String, dynamic>>[
        for (final c in combinaisons)
          {
            'combinaison': c,
            'libelle': libelle,
            'dividendePourUnEuro': centimes,
          },
      ],
    };

/// Corps `/rapports-definitifs` : Gagnant 18,00 sur le 7 ; Placé 4,20 sur les
/// trois payés (7, 4, 2) ; Quinté+ ordonné (indispensable à l'arrivée).
String _corpsRapports() => json.encode(<dynamic>[
      _bloc('E_SIMPLE_GAGNANT', <String>['7'], (kCoteGagnant * 100).round(),
          libelle: 'e-Simple Gagnant'),
      _bloc('E_SIMPLE_PLACE', <String>['7', '4', '2'],
          (kRapportPlace * 100).round(),
          libelle: 'e-Simple Placé'),
      _bloc('E_QUINTE_PLUS', <String>[kArrivee.join('-')], 12000,
          libelle: 'e-Quinté+ Ordre'),
    ]);

/// `sansRapports` : le PMU ne publie encore RIEN → aucune preuve, donc, après
/// correction, AUCUNE écriture (et le ticket reste rattrapable).
/// Participants officiels : statut PARTANT + rang d'arrivée, comme l'API réelle.
/// C'est la SEULE source de l'arrivée groupée dans la chaîne officielle.
String _corpsParticipants() => json.encode(<String, dynamic>{
      'participants': <Map<String, dynamic>>[
        for (var i = 0; i < kArrivee.length; i++)
          {
            'numPmu': kArrivee[i],
            'statut': 'PARTANT',
            'ordreArrivee': i + 1,
          },
        // Un non-partant, pour que l'effectif ne soit pas l'arrivée elle-même.
        {'numPmu': 12, 'statut': 'NON_PARTANT'},
      ],
    });

/// `definitif` : `true` publie `arriveeDefinitive: true`, `false` publie
/// `false`, `null` laisse l'API MUETTE (aucune clé) — les trois états réels.
MockClient _client({bool sansRapports = false, bool? definitif = true}) =>
    MockClient((http.Request r) async {
      final String p = r.url.path;
      const Map<String, String> entetes = {
        'content-type': 'application/json'
      };
      if (p.contains('rapports-definitifs')) {
        return http.Response(sansRapports ? '[]' : _corpsRapports(), 200,
            headers: entetes);
      }
      if (p.contains('participants')) {
        return http.Response(_corpsParticipants(), 200, headers: entetes);
      }
      // Endpoint PAR COURSE (`/programme/<date>/R11/C01`) : c'est LÀ que le PMU
      // publie le drapeau définitif (mesuré dans zone_turf_service.dart).
      if (RegExp(r'/programme/\d+/R\d+/C\d+/?$').hasMatch(p)) {
        return http.Response(
            json.encode(<String, dynamic>{
              if (definitif != null) 'arriveeDefinitive': definitif,
            }),
            200,
            headers: entetes);
      }
      if (p.contains('programme')) {
        return http.Response('{"programme":{"reunions":[]}}', 200,
            headers: entetes);
      }
      return http.Response('{}', 200, headers: entetes);
    });

// ───────────────────────────── État simulé ─────────────────────────────────

const Map<String, double> _poidsDefaut = {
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

Map<String, Object> _prefs({
  List<Map<String, dynamic>> predictions = const <Map<String, dynamic>>[],
  List<TrackedCourse> tracked = const <TrackedCourse>[],
}) =>
    <String, Object>{
      'ia_precision_migrated_v3': true,
      'ia_poids_v3': json.encode({
        ..._poidsDefaut,
        'nbMisesAJour': 0,
        'calibrationScore': 50.0,
      }),
      'ia_seuils_v1': json.encode({}),
      'ia_precision_v2': json.encode({}),
      'ia_stats_labels_v1': json.encode({}),
      'ia_stats_types_v1': <String>[],
      'ia_journal_v2': <String>[],
      'user_predictions_v2':
          predictions.map((p) => json.encode(p)).toList(growable: false),
      'tracked_courses_v1':
          tracked.map((t) => json.encode(t.toJson())).toList(growable: false),
    };

/// `UserPrediction` sérialisée — données COMPLÈTES (numéros + code PMU),
/// datée du jour du départ du suivi.
Map<String, dynamic> _predJson({
  required String id,
  required DateTime jour,
  required int numR,
  required int numC,
  required String typePari,
  required String codePmu,
  required int cheval,
  required List<int> numerosJoues,
  double cote = kCoteGagnant,
  double mise = kMise,
}) =>
    <String, dynamic>{
      'id': id,
      // Format RÉEL de la production : `bet_bottom_sheet.dart:3361` écrit
      // `'${year}-${mm}-${dd}'` (ISO). Le lecteur commun accepte ISO et
      // `ddmmyyyy` avec validité calendaire stricte.
      'dateStr': '${jour.year}-${jour.month.toString().padLeft(2, '0')}-'
          '${jour.day.toString().padLeft(2, '0')}',
      'numReunion': numR,
      'numCourse': numC,
      'nomCourse': 'PRIX C1 R$numR C$numC',
      'hippodrome': 'VINCENNES',
      'numeroCheval': cheval,
      'nomCheval': 'CHEVAL_$cheval',
      'cote': cote,
      'typePari': typePari,
      'createdAt': DateTime(jour.year, jour.month, jour.day, 12, 0)
          .toIso8601String(),
      'isCorrect': null,
      'scoreIA': 70.0,
      'montantMise': mise,
      'gainRealise': null,
      'numerosJoues': numerosJoues,
      'dividendePmuReel': null,
      'combinaisonPmu': null,
      'codePmuOfficiel': codePmu,
    };

/// Course suivie (colonne `TrackedCourse`) — mêmes numéros, même code PMU.
TrackedCourse _suivi({
  required String storageKey,
  required DateTime heureDepart,
  required int numR,
  required int numC,
  required String typePari,
  required String codePmu,
  required int cheval,
  required List<int> numerosJoues,
  double mise = kMise,
  double cote = kCoteGagnant,
}) =>
    TrackedCourse(
      numReunion: numR,
      numCourse: numC,
      nomCourse: 'PRIX C1 R$numR C$numC',
      hippodrome: 'VINCENNES',
      heureDepart: heureDepart,
      jourProgramme: _dmy(heureDepart),
      numeroCheval: cheval,
      nomCheval: 'CHEVAL_$cheval',
      miseEngagee: mise,
      typePari: typePari,
      numerosJoues: numerosJoues,
      cote: cote,
      codePmuOfficiel: codePmu,
      storageKey: storageKey,
    );

String _ddmmyyyy(DateTime d) => '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

Future<void> _reset({
  List<Map<String, dynamic>> predictions = const <Map<String, dynamic>>[],
  List<TrackedCourse> tracked = const <TrackedCourse>[],
}) async {
  SharedPreferences.setMockInitialValues(
      _prefs(predictions: predictions, tracked: tracked));
  SharedPreferences.resetStatic();
  ZoneTurfService.viderCachePourResetComplet();
  await EloService.instance.reinitialiser();
  await ArriveeOfficielleService.instance.charger();
  await IaMemoryService.instance.recharger();
}

Future<bool> _attendreQue(bool Function() c, {int ms = 5000}) async {
  var ecoule = 0;
  while (ecoule < ms) {
    if (c()) return true;
    await Future<void>.delayed(const Duration(milliseconds: 10));
    ecoule += 10;
  }
  return c();
}

Future<void> _ouvrirAlertes(PmuProvider pmu) async {
  AlertService.instance.setPmuProvider(pmu);
  await AlertService.init();
}

Future<void> _fermerAlertes() async {
  for (final k in AlertService.instance.trackedCourses.keys.toList()) {
    await AlertService.instance.retirerSuivi(k);
  }
}

UserPrediction _pred(PmuProvider p, String id) =>
    p.predictions.firstWhere((UserPrediction x) => x.id == id);

String _v(Object? o) => o == null ? 'null' : o.toString();

/// Joue UN ticket isolé de 20 € et rend ce que la voie automatique a écrit.
Future<UserPrediction> _jouer({
  required String suffixe,
  required int numR,
  required String typePari,
  required String codePmu,
  required int cheval,
  required List<int> numerosJoues,
  bool sansRapports = false,
}) async {
  final DateTime dep = DateTime.now().subtract(const Duration(minutes: 40));
  // ⚠️ Format STRICT `R<r>C<c>_<JJMMAAAA>_<suffixe>` : `AlertService._load()`
  //    purge toute course dont la clé ne satisfait pas `RegExp(r'R\d+C\d+_\d{8}')`.
  final String sk = 'R${numR}C1_${_ddmmyyyy(dep)}_$suffixe';
  await _reset(
    predictions: <Map<String, dynamic>>[
      _predJson(
        id: 'p_$suffixe',
        jour: dep,
        numR: numR,
        numC: 1,
        typePari: typePari,
        codePmu: codePmu,
        cheval: cheval,
        numerosJoues: numerosJoues,
      ),
    ],
    tracked: <TrackedCourse>[
      _suivi(
        storageKey: sk,
        heureDepart: dep,
        numR: numR,
        numC: 1,
        typePari: typePari,
        codePmu: codePmu,
        cheval: cheval,
        numerosJoues: numerosJoues,
      ),
    ],
  );
  final PmuProvider pmu = PmuProvider();
  await pmu.reloadPredictions();
  expect(pmu.predictions.length, 1, reason: 'TÉMOIN : le pari est chargé');
  try {
    await http.runWithClient(
      () async {
        await _ouvrirAlertes(pmu);
        await _attendreQue(() => _pred(pmu, 'p_$suffixe').isCorrect != null ||
            _pred(pmu, 'p_$suffixe').etatGain != null);
        // Laisse le cycle se terminer avant de démonter.
        await Future<void>.delayed(const Duration(milliseconds: 60));
      },
      () => _client(sansRapports: sansRapports),
    );
  } finally {
    await _fermerAlertes();
  }
  return _pred(pmu, 'p_$suffixe');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDownAll(() {
    AlertService.instance.dispose();
  });

  test('C1-1 — Simple Gagnant cheval 7 : +340 € (contrôle positif)', () async {
    final p = await _jouer(
      suffixe: 'c1sg7',
      numR: 11,
      typePari: 'Simple Gagnant',
      codePmu: 'E_SIMPLE_GAGNANT',
      cheval: 7,
      numerosJoues: <int>[7],
    );
    // ignore: avoid_print
    print('MESURE C1-1 SG/7 : etatGain=${_v(p.etatGain)} '
        'officiel=${_v(p.montantOfficielPmu)} net=${_v(p.gainRetenuNet)}');
    expect(p.etatGain, EtatGain.attribue,
        reason: 'le rapport officiel démontre le gain');
    expect(p.gainRetenuNet, closeTo(kNetSimpleGagnant, 1e-9),
        reason: '20 € × 18,00 − 20 = 340 €');
    expect(p.gainRetenuBrut, closeTo(kMise * kCoteGagnant, 1e-9),
        reason: 'le brut retenu est le retour officiel : 360 €');
  });

  test('C1-2 — Simple Gagnant cheval 4 (arrivé 2e) : −20 €', () async {
    final p = await _jouer(
      suffixe: 'c1sg4',
      numR: 12,
      typePari: 'Simple Gagnant',
      codePmu: 'E_SIMPLE_GAGNANT',
      cheval: 4,
      numerosJoues: <int>[4],
    );
    // ignore: avoid_print
    print('MESURE C1-2 SG/4 : etatGain=${_v(p.etatGain)} '
        'officiel=${_v(p.montantOfficielPmu)} net=${_v(p.gainRetenuNet)}');
    expect(p.etatGain, EtatGain.perdu,
        reason: 'arrivée DÉFINITIVE démontrée + bloc complet : la perte est '
            'prononcée (et elle seule est prononcée)');
    expect(p.montantOfficielPmu, closeTo(0.0, 1e-9),
        reason: '0 € officiel = perte établie, distinct d\'une absence');
    expect(p.gainRetenuNet, closeTo(-kMise, 1e-9),
        reason: 'mise de 20 € perdue ; aucun rapport Placé ne s\'applique');
  });

  test('C1-3 — Simple Placé cheval 7 (gagnant) : +64 €', () async {
    final p = await _jouer(
      suffixe: 'c1sp7',
      numR: 13,
      typePari: 'Simple Placé',
      codePmu: 'E_SIMPLE_PLACE',
      cheval: 7,
      numerosJoues: <int>[7],
    );
    // ignore: avoid_print
    print('MESURE C1-3 SP/7 : etatGain=${_v(p.etatGain)} '
        'officiel=${_v(p.montantOfficielPmu)} net=${_v(p.gainRetenuNet)}');
    expect(p.etatGain, EtatGain.attribue);
    expect(p.gainRetenuNet, closeTo(kNetSimplePlace, 1e-9),
        reason: '20 € × 4,20 − 20 = 64 € ; JAMAIS le rapport Gagnant (340 €)');
  });

  test('C1-4 — Simple Placé cheval 4 : +64 €', () async {
    final p = await _jouer(
      suffixe: 'c1sp4',
      numR: 14,
      typePari: 'Simple Placé',
      codePmu: 'E_SIMPLE_PLACE',
      cheval: 4,
      numerosJoues: <int>[4],
    );
    // ignore: avoid_print
    print('MESURE C1-4 SP/4 : etatGain=${_v(p.etatGain)} '
        'officiel=${_v(p.montantOfficielPmu)} net=${_v(p.gainRetenuNet)}');
    expect(p.etatGain, EtatGain.attribue);
    expect(p.gainRetenuNet, closeTo(kNetSimplePlace, 1e-9));
  });

  test('C1-5 — aucun rapport publié : aucune écriture (aucune preuve)', () async {
    final p = await _jouer(
      suffixe: 'c1sans',
      numR: 15,
      typePari: 'Simple Gagnant',
      codePmu: 'E_SIMPLE_GAGNANT',
      cheval: 7,
      numerosJoues: <int>[7],
      sansRapports: true,
    );
    // ignore: avoid_print
    print('MESURE C1-5 sans rapports : isCorrect=${_v(p.isCorrect)} '
        'gainRealise=${_v(p.gainRealise)} etatGain=${_v(p.etatGain)}');
    expect(p.isCorrect, isNull,
        reason: 'sans rapport officiel, aucun verdict sportif n\'est écrit');
    expect(p.gainRealise, isNull,
        reason: 'aucun montant estimé ne devient réalisé');
    expect(p.etatGain, isNull,
        reason: 'aucune écriture anticipée : le ticket reste rattrapable');
  });
}
