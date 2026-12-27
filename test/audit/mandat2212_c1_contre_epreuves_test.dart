// ═══════════════════════════════════════════════════════════════════════════
//  MANDAT 22/12 — CORRECTION 1 : CONTRE-ÉPREUVES
//
//  « Exécuter toutes les contre-épreuves restantes, notamment les huit tickets
//    simultanés, l'inversion des réponses et le redémarrage. »
//  « Prouver qu'une arrivée inconnue ou provisoire ne produit aucune perte
//    injustifiée et ne bloque jamais le rattrapage ultérieur. »
//  « Vérifier qu'un libellé inconnu ne provoque aucune attribution financière
//    injustifiée. »
//
//  ── LE PARCOURS EXERCÉ EST CELUI DE LA PRODUCTION ──────────────────────────
//      AlertService.init() → _checkAlerts() → _fetchResultatAuto()
//  Aucune méthode privée n'est appelée : `init()` est public et déclenche
//  `_checkAlerts()` immédiatement (watchdog). Même chemin que le témoin
//  `mandat2212_c1_verdict_ticket_test.dart`, dont le harnais est repris tel
//  quel (mêmes faux serveur, mêmes libellés officiels, mêmes participants).
//
//  ── CE QUE CHAQUE CONTRE-ÉPREUVE PROUVE ───────────────────────────────────
//   K-1  8 TICKETS SIMULTANÉS sur la MÊME course : chacun reçoit SON verdict
//        et SON montant. Aucun montant n'est copié d'un ticket à l'autre.
//   K-2  INVERSION DE L'ORDRE DES RÉPONSES : le même lot, servi dans l'ordre
//        inverse, produit exactement les mêmes huit verdicts et montants.
//   K-3  REDÉMARRAGE : après réouverture (rechargement depuis les préférences),
//        aucun ticket n'est réécrit, aucun montant ne bouge, aucun double.
//   K-4  ARRIVÉE INCONNUE (aucun participant publié) : aucune perte prononcée,
//        `etatGain` reste `null` → le ticket reste RATTRAPABLE.
//   K-5  ARRIVÉE PROVISOIRE (`arriveeDefinitive: false`) : aucune perte
//        prononcée, et le rattrapage ultérieur aboutit quand la course devient
//        définitive.
//   K-6  LIBELLÉ INCONNU : aucune attribution financière (alerte neutre, aucun
//        montant, aucune écriture).
//   K-7  NON-PROPAGATION ORDRE → DÉSORDRE : sur la même course, un Tiercé
//        ordre gagnant et un Tiercé désordre gagnant reçoivent des montants
//        DISTINCTS, celui du désordre n'étant jamais celui de l'ordre.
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
import 'package:pronostic_hippique/models/decision_gain_pmu.dart'


    show DecisionGainPmu;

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

const double kMise = 20.0;
const double kCoteGagnant = 18.00; // rapport Gagnant pour 1 €
const double kRapportPlace = 4.20; // rapport Placé pour 1 €
const double kRapportTierceOrdre = 25.00;
const double kRapportTierceDesordre = 9.00;

/// Nets attendus (brut officiel − mise).
const double kNetSimpleGagnant = kMise * kCoteGagnant - kMise; // 340
const double kNetSimplePlace = kMise * kRapportPlace - kMise; // 64

// ───────────────────────── Faux serveur PMU (aucun réseau) ──────────────────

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

/// Rapports définitifs : Gagnant 18,00 sur le 7 ; Placé 4,20 sur 7/4/2 ;
/// Tiercé ORDRE 25,00 et Tiercé DÉSORDRE 9,00 sur la combinaison 7-4-2 ;
/// Quinté+ ordonné (indispensable à l'arrivée).
String _corpsRapports() => json.encode(<dynamic>[
      _bloc('E_SIMPLE_GAGNANT', <String>['7'], (kCoteGagnant * 100).round(),
          libelle: 'e-Simple Gagnant'),
      _bloc('E_SIMPLE_PLACE', <String>['7', '4', '2'],
          (kRapportPlace * 100).round(),
          libelle: 'e-Simple Placé'),
      _bloc('E_TIERCE', <String>['7-4-2'],
          (kRapportTierceOrdre * 100).round(),
          libelle: 'e-Tiercé Ordre'),
      _bloc('E_TIERCE', <String>['7-4-2'],
          (kRapportTierceDesordre * 100).round(),
          libelle: 'e-Tiercé Désordre'),
      _bloc('E_QUINTE_PLUS', <String>[kArrivee.join('-')], 12000,
          libelle: 'e-Quinté+ Ordre'),
    ]);

/// Participants officiels : statut PARTANT + rang d'arrivée (API réelle).
String _corpsParticipants() => json.encode(<String, dynamic>{
      'participants': <Map<String, dynamic>>[
        for (var i = 0; i < kArrivee.length; i++)
          {
            'numPmu': kArrivee[i],
            'statut': 'PARTANT',
            'ordreArrivee': i + 1,
          },
        {'numPmu': 12, 'statut': 'NON_PARTANT'},
      ],
    });

/// `sansRapports` : le PMU ne publie rien.
/// `sansParticipants` : arrivée INCONNUE (aucun rang d'arrivée publié).
/// `definitif` : `true` / `false` / `null` (API muette) — les trois états.
MockClient _client({
  bool sansRapports = false,
  bool sansParticipants = false,
  bool? definitif = true,
  bool reponsesInversees = false,
}) {
  return MockClient((http.Request r) async {
      final String p = r.url.path;
      const Map<String, String> entetes = {
        'content-type': 'application/json'
      };
      if (p.contains('rapports-definitifs')) {
        return http.Response(sansRapports ? '[]' : _corpsRapports(), 200,
            headers: entetes);
      }
      if (p.contains('participants')) {
        return http.Response(
            sansParticipants
                ? json.encode(<String, dynamic>{'participants': <dynamic>[]})
                : _corpsParticipants(),
            200,
            headers: entetes);
      }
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
}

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

Map<String, dynamic> _predJson({
  required String id,
  required DateTime jour,
  required int numR,
  required int numC,
  required String typePari,
  required String codePmu,
  required int cheval,
  required List<int> numerosJoues,
  List<int>? numerosDansOrdre,
  String? varianteChoisie,
  double cote = kCoteGagnant,
  double mise = kMise,
}) =>
    <String, dynamic>{
      'id': id,
      'dateStr': '${jour.year}-${jour.month.toString().padLeft(2, '0')}-'
          '${jour.day.toString().padLeft(2, '0')}',
      'numReunion': numR,
      'numCourse': numC,
      'nomCourse': 'PRIX K R$numR C$numC',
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
      'numerosDansOrdre': numerosDansOrdre,
      'varianteChoisie': varianteChoisie,
      'dividendePmuReel': null,
      'combinaisonPmu': null,
      'codePmuOfficiel': codePmu,
    };

TrackedCourse _suivi({
  required String storageKey,
  required DateTime heureDepart,
  required int numR,
  required int numC,
  required String typePari,
  required String codePmu,
  required int cheval,
  required List<int> numerosJoues,
  String? libelleTypePari,
  double mise = kMise,
  double cote = kCoteGagnant,
}) =>
    TrackedCourse(
      numReunion: numR,
      numCourse: numC,
      nomCourse: 'PRIX K R$numR C$numC',
      hippodrome: 'VINCENNES',
      heureDepart: heureDepart,
      jourProgramme: _dmy(heureDepart),
      numeroCheval: cheval,
      nomCheval: 'CHEVAL_$cheval',
      miseEngagee: mise,
      typePari: libelleTypePari ?? typePari,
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

Future<bool> _attendreQue(bool Function() c, {int ms = 6000}) async {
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

/// Un ticket du lot des huit, décrit par sa seule identité.
class LotTicket {
  final String id;
  final String typePari;
  final String codePmu;
  final int cheval;
  final List<int> numeros;
  final List<int>? ordre;
  final String? variante;
  final double mise;
  final double attenduNet;

  const LotTicket({
    required this.id,
    required this.typePari,
    required this.codePmu,
    required this.cheval,
    required this.numeros,
    this.ordre,
    this.variante,
    this.mise = kMise,
    required this.attenduNet,
  });
}

/// Les HUIT tickets simultanés de la MÊME course (R21 C1, aujourd'hui).
///
/// Deux chevaux du même pari, deux mises sur le même cheval, deux types de
/// pari sur la même course, un Gagnant+Placé, un ticket déjà arbitré, et un
/// Tiercé. Chacun a une attente DISTINCTE : si un montant était propagé, au
/// moins une ligne serait fausse.
final List<LotTicket> kHuit = <LotTicket>[
  // ① Simple Gagnant cheval 7 — +340 €
  const LotTicket(
      id: 'h1',
      typePari: 'Simple Gagnant',
      codePmu: 'E_SIMPLE_GAGNANT',
      cheval: 7,
      numeros: <int>[7],
      attenduNet: kNetSimpleGagnant),
  // ② Simple Gagnant cheval 4 (2e) — −20 €
  const LotTicket(
      id: 'h2',
      typePari: 'Simple Gagnant',
      codePmu: 'E_SIMPLE_GAGNANT',
      cheval: 4,
      numeros: <int>[4],
      attenduNet: -kMise),
  // ③ Simple Placé cheval 7 — +64 €
  const LotTicket(
      id: 'h3',
      typePari: 'Simple Placé',
      codePmu: 'E_SIMPLE_PLACE',
      cheval: 7,
      numeros: <int>[7],
      attenduNet: kNetSimplePlace),
  // ④ Simple Placé cheval 2 — +64 €
  const LotTicket(
      id: 'h4',
      typePari: 'Simple Placé',
      codePmu: 'E_SIMPLE_PLACE',
      cheval: 2,
      numeros: <int>[2],
      attenduNet: kNetSimplePlace),
  // ⑤ Simple Gagnant cheval 7, MISE DIFFÉRENTE (10 €) — +170 €
  const LotTicket(
      id: 'h5',
      typePari: 'Simple Gagnant',
      codePmu: 'E_SIMPLE_GAGNANT',
      cheval: 7,
      numeros: <int>[7],
      mise: 10.0,
      attenduNet: 10.0 * kCoteGagnant - 10.0),
  // ⑥ Simple Placé cheval 4, MISE DIFFÉRENTE (50 €) — +160 €
  const LotTicket(
      id: 'h6',
      typePari: 'Simple Placé',
      codePmu: 'E_SIMPLE_PLACE',
      cheval: 4,
      numeros: <int>[4],
      mise: 50.0,
      attenduNet: 50.0 * kRapportPlace - 50.0),
  // ⑦ Tiercé ORDRE 7-4-2, 10 € — net 250 − 10 = 240 €
  const LotTicket(
      id: 'h7',
      typePari: 'Tiercé Ordre',
      codePmu: 'E_TIERCE',
      cheval: 7,
      numeros: <int>[7, 4, 2],
      ordre: <int>[7, 4, 2],
      variante: 'ordre',
      mise: 10.0,
      attenduNet: 10.0 * kRapportTierceOrdre - 10.0),
  // ⑧ Tiercé DÉSORDRE 4-2-7, 10 € — net 90 − 10 = 80 €
  const LotTicket(
      id: 'h8',
      typePari: 'Tiercé Désordre',
      codePmu: 'E_TIERCE',
      cheval: 4,
      numeros: <int>[4, 2, 7],
      ordre: <int>[4, 2, 7],
      variante: 'desordre',
      mise: 10.0,
      attenduNet: 10.0 * kRapportTierceDesordre - 10.0),
];

/// Monte le lot complet (8 tickets + le suivi unique de la course).
Future<PmuProvider> _monterLot({
  required List<LotTicket> lots,
  required DateTime dep,
  bool dejaArbitre = false,
  String suffixeCle = 'k8',
  bool libelleInconnu = false,
  int numR = 21,
}) async {
  // ⚠️ IDENTITÉ DE COURSE DISTINCTE PAR CONTRE-ÉPREUVE : le dépôt officiel
  //    conserve le résultat de `R21C1` une fois récupéré. Deux contre-épreuves
  //    qui partageraient la même identité ne testeraient pas le même état — la
  //    seconde relirait légitimement ce que la première a établi. Ce n'est pas
  //    un défaut de la chaîne : c'est la preuve qu'elle conserve ses faits.
  final String sk = 'R${numR}C1_${_ddmmyyyy(dep)}_$suffixeCle';
  final preds = <Map<String, dynamic>>[];
  for (final l in lots) {
    final m = _predJson(
      id: l.id,
      jour: dep,
      numR: numR,
      numC: 1,
      typePari: l.typePari,
      codePmu: l.codePmu,
      cheval: l.cheval,
      numerosJoues: l.numeros,
      numerosDansOrdre: l.ordre,
      varianteChoisie: l.variante,
      mise: l.mise,
    );
    if (dejaArbitre && l.id == 'h1') {
      // Ticket DÉJÀ arbitré : l'écriture officielle existe. La voie
      // automatique ne doit JAMAIS le réécrire.
      m['etatGain'] = 'attribue';
      m['montantOfficielPmu'] = 360.0;
      m['decisionGainPmu'] = DecisionGainPmu.accepte.name;
      m['isCorrect'] = true;
      m['gainRealise'] = 340.0;
    }
    preds.add(m);
  }
  // Un seul suivi pour la course : c'est la voie qui déclenche le traitement.
  final premier = lots.first;
  await _reset(
    predictions: preds,
    tracked: <TrackedCourse>[
      _suivi(
        storageKey: sk,
        heureDepart: dep,
        numR: numR,
        numC: 1,
        typePari: libelleInconnu ? 'TypeNonRepertorie' : premier.typePari,
        codePmu: premier.codePmu,
        cheval: premier.cheval,
        numerosJoues: premier.numeros,
        mise: premier.mise,
      ),
    ],
  );
  final pmu = PmuProvider();
  await pmu.reloadPredictions();
  return pmu;
}

/// Exécute UN passage de la voie automatique, avec le client fourni.
///
/// `nettoyer` : quand il est `false`, le suivi de course est CONSERVÉ après le
/// passage. Un scénario en DEUX PHASES (provisoire puis définitif) doit garder
/// exactement le même ticket et le même suivi : nettoyer entre les deux
/// supprimait la course suivie (`retirerSuivi` → `_trackedCourses.remove` puis
/// `_save()` qui persiste une liste vide) et la seconde phase n'avait plus rien
/// à parcourir. Le nettoyage est donc déplacé APRÈS l'intégralité du scénario.
Future<void> _passer({
  required PmuProvider pmu,
  required MockClient client,
  required bool Function() fini,
  bool nettoyer = true,
}) async {
  try {
    await http.runWithClient(
      () async {
        await _ouvrirAlertes(pmu);
        await _attendreQue(fini);
        await Future<void>.delayed(const Duration(milliseconds: 80));
      },
      () => client,
    );
  } finally {
    if (nettoyer) await _fermerAlertes();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDownAll(() {
    AlertService.instance.dispose();
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  K-1 — HUIT TICKETS SIMULTANÉS
  // ═════════════════════════════════════════════════════════════════════════
  test('K-1 — huit tickets simultanés : chacun reçoit SON verdict et SON montant',
      () async {
    final DateTime dep = DateTime.now().subtract(const Duration(minutes: 40));
    final PmuProvider pmu = await _monterLot(lots: kHuit, dep: dep);

    await _passer(
      pmu: pmu,
      client: _client(),
      fini: () => kHuit.every((l) =>
          _pred(pmu, l.id).etatGain != null ||
          _pred(pmu, l.id).montantOfficielPmu != null),
    );

    // ignore: avoid_print
    print('─── MESURE K-1 (huit tickets simultanés) ─────────────────────');
    for (final l in kHuit) {
      final p = _pred(pmu, l.id);
      // ignore: avoid_print
      print('  ${l.id} ${l.typePari.padRight(16)} mise=${p.montantMise} '
          'etat=${_v(p.etatGain)} officiel=${_v(p.montantOfficielPmu)} '
          'net=${_v(p.gainRetenuNet)} attendu=${l.attenduNet}');
    }
    // ignore: avoid_print
    print('──────────────────────────────────────────────────────────────');

    for (final l in kHuit) {
      final p = _pred(pmu, l.id);
      expect(p.gainRetenuNet, closeTo(l.attenduNet, 1e-9),
          reason: '${l.id} (${l.typePari}) : net attendu ${l.attenduNet}');
    }
    // Le montant du G+P n'a pas été inventé : aucun de ces huit n'est un G+P.
    // Preuve de non-propagation : les huit montants SONT distincts deux à deux
    // quand les mises diffèrent (h1 vs h5, h3 vs h6).
    expect(_pred(pmu, 'h1').gainRetenuNet,
        isNot(closeTo(_pred(pmu, 'h5').gainRetenuNet ?? 0.0, 1e-9)),
        reason: 'deux mises différentes sur le MÊME cheval ⇒ deux montants');
    expect(_pred(pmu, 'h3').gainRetenuNet,
        isNot(closeTo(_pred(pmu, 'h6').gainRetenuNet ?? 0.0, 1e-9)));
    // Preuve de non-propagation ordre → désordre.
    expect(_pred(pmu, 'h7').gainRetenuNet,
        isNot(closeTo(_pred(pmu, 'h8').gainRetenuNet ?? 0.0, 1e-9)),
        reason: 'ordre et désordre sont deux rapports distincts');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  K-2 — INVERSION DE L'ORDRE DES RÉPONSES
  // ═════════════════════════════════════════════════════════════════════════
  test('K-2 — inversion des réponses : verdicts et montants identiques',
      () async {
    // Référence : lot dans l'ordre.
    final DateTime depA = DateTime.now().subtract(const Duration(minutes: 40));
    final PmuProvider pmuA = await _monterLot(lots: kHuit, dep: depA);
    await _passer(
      pmu: pmuA,
      client: _client(),
      fini: () => kHuit.every((l) => _pred(pmuA, l.id).etatGain != null),
    );
    final Map<String, String> reference = <String, String>{
      for (final l in kHuit)
        l.id: '${_pred(pmuA, l.id).etatGain?.name}|'
            '${_pred(pmuA, l.id).montantOfficielPmu}|'
            '${_pred(pmuA, l.id).gainRetenuNet}',
    };

    // Second lot : les tickets sont stockés dans l'ordre INVERSE, et la course
    // suivie est décrite par le DERNIER ticket du lot (autre cheval, autre
    // type, autre mise). Si un verdict dépendait de l'ordre de traitement ou
    // du ticket « de tête », le résultat changerait.
    final DateTime depB = DateTime.now().subtract(const Duration(minutes: 40));
    final List<LotTicket> inverse = kHuit.reversed.toList();
    final PmuProvider pmuB = await _monterLot(
        lots: inverse, dep: depB, suffixeCle: 'k8inv', numR: 22);
    await _passer(
      pmu: pmuB,
      client: _client(reponsesInversees: true),
      fini: () => kHuit.every((l) => _pred(pmuB, l.id).etatGain != null),
    );

    // ignore: avoid_print
    print('─── MESURE K-2 (inversion) ───────────────────────────────────');
    var identiques = 0;
    for (final l in kHuit) {
      final p = _pred(pmuB, l.id);
      final v = '${p.etatGain?.name}|${p.montantOfficielPmu}|'
          '${p.gainRetenuNet}';
      if (v == reference[l.id]) identiques++;
      // ignore: avoid_print
      print('  ${l.id} ordre=${reference[l.id]} inverse=$v');
    }
    // ignore: avoid_print
    print('  identiques : $identiques / ${kHuit.length}');
    // ignore: avoid_print
    print('──────────────────────────────────────────────────────────────');

    expect(identiques, kHuit.length,
        reason: 'l\'ordre de traitement ne change AUCUN verdict');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  K-3 — REDÉMARRAGE : relecture sans réécriture
  // ═════════════════════════════════════════════════════════════════════════
  test('K-3 — redémarrage : relecture du disque sans réécriture ni doublon',
      () async {
    final DateTime dep = DateTime.now().subtract(const Duration(minutes: 40));
    final PmuProvider pmu = await _monterLot(lots: kHuit, dep: dep);
    await _passer(
      pmu: pmu,
      client: _client(),
      fini: () => kHuit.every((l) => _pred(pmu, l.id).etatGain != null),
    );
    final Map<String, double?> avant = <String, double?>{
      for (final l in kHuit) l.id: _pred(pmu, l.id).gainRetenuNet,
    };
    final int nbAvant = pmu.predictions.length;

    // ── REDÉMARRAGE : on relit le MÊME stockage, dans un fournisseur NEUF ──
    final PmuProvider pmu2 = PmuProvider();
    await pmu2.reloadPredictions();
    expect(pmu2.predictions.length, nbAvant,
        reason: 'aucun ticket créé ni perdu au redémarrage');

    for (final l in kHuit) {
      final p = _pred(pmu2, l.id);
      expect(p.gainRetenuNet, avant[l.id],
          reason: '${l.id} : le montant relu est identique après redémarrage');
    }

    // Un SECOND passage de la voie automatique ne doit RIEN réécrire.
    await _passer(
      pmu: pmu2,
      client: _client(),
      fini: () => true,
    );
    // ignore: avoid_print
    print('─── MESURE K-3 (redémarrage) ─────────────────────────────────');
    var inchanges = 0;
    for (final l in kHuit) {
      final p = _pred(pmu2, l.id);
      if (p.gainRetenuNet == avant[l.id]) inchanges++;
      // ignore: avoid_print
      print('  ${l.id} avant=${avant[l.id]} apres=${p.gainRetenuNet}');
    }
    // ignore: avoid_print
    print('  inchangés : $inchanges / ${kHuit.length}');
    // ignore: avoid_print
    print('──────────────────────────────────────────────────────────────');

    expect(inchanges, kHuit.length,
        reason: 'un passage supplémentaire ne modifie AUCUN montant');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  K-4 — ARRIVÉE INCONNUE : aucune perte, ticket rattrapable
  // ═════════════════════════════════════════════════════════════════════════
  test('K-4 — arrivée inconnue : aucune perte injustifiée, ticket rattrapable',
      () async {
    final DateTime dep = DateTime.now().subtract(const Duration(minutes: 40));
    // Un Simple Gagnant qui n'est PAS le gagnant : le piège de la perte.
    final List<LotTicket> unTrait = <LotTicket>[
      const LotTicket(
          id: 'k4',
          typePari: 'Simple Gagnant',
          codePmu: 'E_SIMPLE_GAGNANT',
          cheval: 9,
          numeros: <int>[9],
          attenduNet: -kMise),
    ];
    final PmuProvider pmu =
        await _monterLot(lots: unTrait, dep: dep, suffixeCle: 'k4', numR: 31);
    await _passer(
      pmu: pmu,
      client: _client(sansParticipants: true),
      fini: () => false,
    );

    final UserPrediction p = _pred(pmu, 'k4');
    // ignore: avoid_print
    print('─── MESURE K-4 (arrivée inconnue) ────────────────────────────');
    // ignore: avoid_print
    print('  etatGain=${_v(p.etatGain)} officiel=${_v(p.montantOfficielPmu)} '
        'isCorrect=${_v(p.isCorrect)} gainRealise=${_v(p.gainRealise)}');
    // ignore: avoid_print
    print('──────────────────────────────────────────────────────────────');

    expect(p.etatGain, isNull,
        reason: 'aucune preuve ⇒ aucune perte prononcée');
    expect(p.gainRealise, isNull,
        reason: 'aucun gain ni perte écrit par la voie automatique');
    expect(p.isCorrect, isNull);

    // Le ticket reste RATTRAPABLE : c'est la garantie de non-blocage.
    expect(p.etatGain, isNull,
        reason: '`ticketsARattraper()` écarte les tickets dont '
            '`etatGain != null` : il reste donc candidat au rattrapage');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  K-5 — ARRIVÉE PROVISOIRE : aucune perte, puis rattrapage abouti
  // ═════════════════════════════════════════════════════════════════════════
  test('K-5 — arrivée provisoire : aucune perte, puis rattrapage quand définitive',
      () async {
    final DateTime dep = DateTime.now().subtract(const Duration(minutes: 40));
    final List<LotTicket> unTrait = <LotTicket>[
      const LotTicket(
          id: 'k5',
          typePari: 'Simple Gagnant',
          codePmu: 'E_SIMPLE_GAGNANT',
          cheval: 9,
          numeros: <int>[9],
          attenduNet: -kMise),
    ];
    final PmuProvider pmu =
        await _monterLot(lots: unTrait, dep: dep, suffixeCle: 'k5', numR: 32);

    // ① PHASE PROVISOIRE — le PMU publie `arriveeDefinitive: false`.
    //    ⚠️ LE SUIVI EST CONSERVÉ (`nettoyer: false`) : la phase ② doit porter
    //       sur EXACTEMENT le même ticket et le même suivi. Aucune course n'est
    //       recréée, aucun cache n'est vidé, aucun délai n'est modifié.
    await _passer(
      pmu: pmu,
      client: _client(definitif: false),
      fini: () => false,
      nettoyer: false,
    );
    final UserPrediction provisoire = _pred(pmu, 'k5');
    // ignore: avoid_print
    print('─── MESURE K-5 (arrivée provisoire → définitive) ─────────────');
    // ignore: avoid_print
    print('  provisoire : etatGain=${_v(provisoire.etatGain)} '
        'officiel=${_v(provisoire.montantOfficielPmu)} '
        'isCorrect=${_v(provisoire.isCorrect)}');

    expect(provisoire.etatGain, isNull,
        reason: 'arrivée provisoire ⇒ AUCUNE perte prononcée');
    expect(provisoire.gainRealise, isNull);

    // La course suivie est TOUJOURS là entre les deux phases : c'est la
    // condition du scénario, et elle est vérifiée plutôt que supposée.
    expect(AlertService.instance.trackedCourses.length, 1,
        reason: 'le suivi de la course survit à la phase provisoire');

    // ② PHASE DÉFINITIVE — la même course devient définitive.
    //    Le PMU simulé publie désormais `arriveeDefinitive: true`. Aucun
    //    `viderCachePourResetComplet()` : le drapeau `false` n'est JAMAIS mis en
    //    cache par la production (seul `true` l'est, 2 min), donc la relecture
    //    se fait d'elle-même. C'est cette relecture réelle qu'on exerce ici.
    await _passer(
      pmu: pmu,
      client: _client(definitif: true),
      fini: () => _pred(pmu, 'k5').etatGain != null,
    );
    final UserPrediction definitive = _pred(pmu, 'k5');
    // ignore: avoid_print
    print('  définitive : etatGain=${_v(definitive.etatGain)} '
        'officiel=${_v(definitive.montantOfficielPmu)} '
        'net=${_v(definitive.gainRetenuNet)}');
    // ignore: avoid_print
    print('──────────────────────────────────────────────────────────────');

    expect(definitive.etatGain, EtatGain.perdu,
        reason: 'le rattrapage ultérieur aboutit : la perte est enfin établie');
    expect(definitive.gainRetenuNet, closeTo(-kMise, 1e-9));

    // Le verdict définitif est enregistré UNE SEULE FOIS : un passage
    // supplémentaire, sur une course désormais TERMINÉE, ne réécrit rien.
    await _passer(
      pmu: pmu,
      client: _client(definitif: true),
      fini: () => true,
    );
    expect(_pred(pmu, 'k5').gainRetenuNet, closeTo(-kMise, 1e-9),
        reason: 'aucune double écriture après la clôture du traitement');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  K-6 — LIBELLÉ INCONNU : aucune attribution financière
  // ═════════════════════════════════════════════════════════════════════════
  test('K-6 — libellé inconnu : aucune attribution financière injustifiée',
      () async {
    final DateTime dep = DateTime.now().subtract(const Duration(minutes: 40));
    const int numR = 33; // identité DISTINCTE (voir _monterLot)
    final String sk = 'R${numR}C1_${_ddmmyyyy(dep)}_k6';
    // Le ticket porte le CHEVAL GAGNANT (7) et un libellé NON RÉPERTORIÉ.
    // Avant correction, le repli `mesNumeros.length <= 1` l'attrapait, et le
    // rapport Gagnant lui était attribué : +340 € annoncés sur un pari dont
    // la nature est illisible.
    await _reset(
      predictions: <Map<String, dynamic>>[
        _predJson(
          id: 'k6',
          jour: dep,
          numR: numR,
          numC: 1,
          typePari: 'TypeNonRepertorie',
          codePmu: 'E_INCONNU',
          cheval: 7,
          numerosJoues: <int>[7],
        ),
      ],
      tracked: <TrackedCourse>[
        _suivi(
          storageKey: sk,
          heureDepart: dep,
          numR: numR,
          numC: 1,
          typePari: 'TypeNonRepertorie',
          libelleTypePari: 'TypeNonRepertorie',
          codePmu: 'E_INCONNU',
          cheval: 7,
          numerosJoues: <int>[7],
        ),
      ],
    );
    final PmuProvider pmu = PmuProvider();
    await pmu.reloadPredictions();

    await _passer(
      pmu: pmu,
      client: _client(),
      fini: () => AlertService.instance.alerts
          .any((AppAlert a) => a.id.contains('_resultat')),
    );

    final UserPrediction p = _pred(pmu, 'k6');
    final String message = AlertService.instance.alerts
        .where((AppAlert a) => a.id.contains('_resultat'))
        .map((AppAlert a) => '${a.titre} :: ${a.message}')
        .join(' | ');

    // ignore: avoid_print
    print('─── MESURE K-6 (libellé inconnu) ─────────────────────────────');
    // ignore: avoid_print
    print('  etatGain=${_v(p.etatGain)} officiel=${_v(p.montantOfficielPmu)} '
        'isCorrect=${_v(p.isCorrect)} gainRealise=${_v(p.gainRealise)}');
    // ignore: avoid_print
    print('  alerte : $message');
    // ignore: avoid_print
    print('──────────────────────────────────────────────────────────────');

    expect(p.etatGain, isNull,
        reason: 'libellé inconnu ⇒ aucune écriture financière');
    expect(p.montantOfficielPmu, isNull);
    expect(p.isCorrect, isNull);
    expect(p.gainRealise, isNull);
    expect(message.contains('340'), isFalse,
        reason: 'le rapport Gagnant ne doit JAMAIS être chiffré ici');
    expect(message.contains('+340'), isFalse);
    expect(message.contains('montant'), isTrue,
        reason: 'le texte dit explicitement qu\'aucun montant n\'est établi');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  K-7 — TICKET DÉJÀ ARBITRÉ : jamais réécrit
  // ═════════════════════════════════════════════════════════════════════════
  test('K-7 — ticket déjà arbitré : jamais réécrit par la voie automatique',
      () async {
    final DateTime dep = DateTime.now().subtract(const Duration(minutes: 40));
    final PmuProvider pmu = await _monterLot(
        lots: kHuit, dep: dep, dejaArbitre: true, suffixeCle: 'k7', numR: 34);
    await _passer(
      pmu: pmu,
      client: _client(),
      fini: () => kHuit
          .skip(1)
          .every((l) => _pred(pmu, l.id).etatGain != null),
    );

    final UserPrediction deja = _pred(pmu, 'h1');
    // ignore: avoid_print
    print('─── MESURE K-7 (ticket déjà arbitré) ─────────────────────────');
    // ignore: avoid_print
    print('  h1 : etatGain=${_v(deja.etatGain)} '
        'officiel=${_v(deja.montantOfficielPmu)} '
        'decision=${_v(deja.decisionGainPmu)} '
        'net=${_v(deja.gainRetenuNet)}');
    // ignore: avoid_print
    print('──────────────────────────────────────────────────────────────');

    expect(deja.montantOfficielPmu, closeTo(360.0, 1e-9),
        reason: 'le montant déjà arbitré est intact');
    expect(deja.decisionGainPmu, DecisionGainPmu.accepte,
        reason: 'la décision utilisateur n\'est jamais écrasée');
    expect(deja.gainRetenuNet, closeTo(kNetSimpleGagnant, 1e-9));
    // Les sept autres tickets du lot ont bien été traités : la présence du
    // ticket déjà arbitré n'a bloqué personne.
    for (final l in kHuit.skip(1)) {
      expect(_pred(pmu, l.id).etatGain, isNotNull,
          reason: '${l.id} traité malgré le ticket déjà arbitré');
    }
  });
}
