// É10 renforcée — SIMPLE PLACÉ, voie « AlertService » (résultat automatique).
//
// Deux défauts REPRODUITS sur le chemin réel (journal
// E10_PLACE_ALERTES_AVANT_correction.log), par le point d'entrée public
// `AlertService.init()`, réseau PMU simulé :
//
//  1. DIVIDENDE DU MAUVAIS CHEVAL. La cote Placé retenue était celle du
//     PREMIER cheval du rapport `E_SIMPLE_PLACE`, pas celle du cheval joué.
//     Le gain écrit dans le Profil était donc faux dès que les chevaux placés
//     n'avaient pas le même rapport — c'est-à-dire presque toujours.
//  2. TROISIÈME PLACE PAYÉE À TORT. Un cheval 3e était déclaré placé même
//     quand le rapport officiel ne payait que deux chevaux (4 à 7 inscrits).
//
// RÈGLE : le rapport `E_SIMPLE_PLACE` publié fait foi — il donne exactement
// les chevaux payés et le rapport de chacun.
//
//   AS-01  3 chevaux payés, cheval 3e    → placé, gain au rapport DU cheval
//   AS-02  2 chevaux payés, cheval 3e    → perdu (défaut : gagné, +64 €)
//   AS-03  2 chevaux payés, cheval 2e    → placé, gain au rapport DU cheval
//   AS-04  3 chevaux payés, cheval 4e    → perdu
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/pmu_models.dart';
import 'package:pronostic_hippique/providers/pmu_provider.dart';
import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/arrivee_officielle_service.dart';
import 'package:pronostic_hippique/services/branchement_verdict_course.dart'
    show IssueConstructionTicket, construireTicketPrediction;
import 'package:pronostic_hippique/services/elo_service.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';

import 'support/double_canal_file_notifs.dart';

/// Jour au format PMU `JJMMAAAA` — jour du PROGRAMME du ticket
/// (MANDAT CORRECTIF A05/A29/A47 : seule identité admise pour une
/// écriture financière, comme en production).
String _dmy(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';



// ─────────────────────────── Constantes de scénario ─────────────────────────

/// Arrivée officielle servie par le faux serveur : 7 gagnant, 4 et 2 placés.
const List<int> kArrivee = <int>[7, 4, 2, 9, 1];

/// Mise engagée sur la course suivie (colonne `TrackedCourse.miseEngagee`).
const double kMise = 20.0;

/// Cote Simple Gagnant réellement publiée (×18,00).
const double kCoteGagnant = 18.00;

/// Gain attendu pour un Simple Gagnant : 20 × 18,00 − 20 = 340,00 €.
const double kGainSimple = kMise * kCoteGagnant - kMise; // 340.0

/// Gain attendu pour un Tiercé dans l'ordre : 10 × 25,00 = 250,00 €.
/// (la production ne retranche pas la mise sur les paris combinés — l.2433)
const double kGainTierce = 10.0 * 25.0; // 250.0

// ───────────────────────── Faux serveur PMU (aucun réseau) ──────────────────

/// Bloc `{typePari, rapports[]}` au format RÉEL de l'API (dividende en centimes).
Map<String, dynamic> _bloc(
        String type, List<String> combinaisons, int centimes) =>
    <String, dynamic>{
      'typePari': type,
      'miseBase': 100,
      'rapports': <Map<String, dynamic>>[
        for (final c in combinaisons)
          {
            'combinaison': c,
            'libelle': type == 'E_SIMPLE_GAGNANT'
                ? 'e-Simple Gagnant'
                : 'e-Quinté+ Ordre',
            'rangCombinaisonPayable': 1,
            'dividendePourUnEuro': centimes,
          },
      ],
    };

/// Rapports servis, paramétrés par scénario.
List<int> gArrivee = <int>[4, 2, 7, 9, 1];

/// Chevaux payés au Simple Placé → dividende pour 1 € en centimes, dans
/// l'ordre de publication.
Map<int, int> gPlaces = <int, int>{};

String _corpsRapports() => json.encode(<dynamic>[
      _bloc('E_SIMPLE_GAGNANT', <String>['${gArrivee.first}'],
          (kCoteGagnant * 100).round()),
      <String, dynamic>{
        'typePari': 'E_SIMPLE_PLACE',
        'miseBase': 100,
        'rapports': <Map<String, dynamic>>[
          for (final e in gPlaces.entries)
            {
              'combinaison': '${e.key}',
              'libelle': 'e-Simple Placé',
              'rangCombinaisonPayable': gPlaces.keys.toList().indexOf(e.key) + 1,
              'dividendePourUnEuro': e.value,
            },
        ],
      },
      _bloc('E_QUINTE_PLUS', <String>[gArrivee.join('-')], 12000),
    ]);

/// `definitif` : `true` publie le drapeau, `false` le nie, `null` laisse l'API
/// MUETTE — les trois états RÉELS du PMU.
/// `sansArrivee` : la course n'a pas de classement publié (résultat non figé).
MockClient _client(int course, int inscrits,
        {bool? definitif = true, bool sansArrivee = false}) =>
    MockClient((http.Request r) async {
      final String p = r.url.path;
      const Map<String, String> json = {'content-type': 'application/json'};
      if (p.contains('rapports-definitifs')) {
        return http.Response(_corpsRapports(), 200, headers: json);
      }
      if (p.contains('participants')) {
        final autres = <int>[3, 5, 6].take(inscrits - gArrivee.length);
        return http.Response(jsonEncode({
          'participants': [
            for (var i = 0; i < gArrivee.length; i++)
              {
                'numPmu': gArrivee[i],
                'statut': 'PARTANT',
                'ordreArrivee': i + 1,
              },
            for (final n in autres)
              {'numPmu': n, 'statut': 'PARTANT', 'incident': 'ARRETE'},
          ],
          'ecuries': <dynamic>[],
          'spriteCasaques': <String, dynamic>{},
          'cached': false,
        }), 200, headers: json);
      }
      final m = RegExp(r'/R(\d+)/C(\d+)$').firstMatch(p);
      if (m != null) {
        if (int.parse(m[1]!) != 1 || int.parse(m[2]!) != course) {
          return http.Response('{}', 404, headers: json);
        }
        return http.Response(jsonEncode({
          'numReunion': 1,
          'numOrdre': course,
          'nombreDeclaresPartants': inscrits,
          if (!sansArrivee) 'ordreArrivee': [for (final n in gArrivee) <int>[n]],
          if (definitif != null) 'arriveeDefinitive': definitif,
          if (definitif != null) 'isArriveeDefinitive': definitif,
          if (definitif != null)
            'statut': definitif
                ? 'ARRIVEE_DEFINITIVE_COMPLETE'
                : 'ARRIVEE_PROVISOIRE',
        }), 200, headers: json);
      }
      if (p.contains('programme')) {
        return http.Response('{"programme":{"reunions":[]}}', 200,
            headers: json);
      }
      return http.Response('{}', 200, headers: json);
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

/// Cache de préférences minimal : mêmes clés que les harnais existants.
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

/// `UserPrediction` sérialisée — mêmes clés que `UserPrediction.fromJson`.
Map<String, dynamic> _predJson({
  required String id,
  required int numR,
  required int numC,
  required String typePari,
  required double cote,
  DateTime? depart,
  String? cleSuivi,
  String? codePmu,
  double mise = kMise,
  int numeroCheval = 7,
  List<int> numerosJoues = const <int>[],
}) =>
    <String, dynamic>{
      'id': id,
      'dateStr': depart == null
          ? '20/11/2026'
          : depart.toIso8601String().substring(0, 10),
      if (codePmu != null) 'codePmuOfficiel': codePmu,
      if (cleSuivi != null) 'idTicketLie': cleSuivi,
      'numReunion': numR,
      'numCourse': numC,
      'nomCourse': 'PRIX A0 P3 R$numR C$numC',
      'hippodrome': 'VINCENNES',
      'numeroCheval': numeroCheval,
      'nomCheval': 'CHEVAL_$numeroCheval',
      'cote': cote,
      'typePari': typePari,
      'createdAt': (depart?.subtract(const Duration(minutes: 10)) ??
              DateTime(2026, 11, 20, 12))
          .toIso8601String(),
      'isCorrect': null,
      'scoreIA': 70.0,
      'montantMise': mise,
      'gainRealise': null,
      'numerosJoues': numerosJoues,
      'dividendePmuReel': null,
      'combinaisonPmu': null,
    };

/// Course suivie, départ à −40 min.
///
/// ⚠️ −40 min est MESURÉ, pas arbitraire : `diffMin <= −10` déclenche
///    `_fetchResultatAuto` (l.1820) tandis que `diffMin > −35` n'est plus vrai,
///    donc `_detecterDisqPendantCourse` (l.1833) n'ajoute pas de second chemin
///    réseau. Un seul appel HTTP, celui du résultat.
TrackedCourse _suivi({
  required int numR,
  required int numC,
  required String storageKey,
  required DateTime heureDepart,
  required String idPrediction,
  required String typePari,
  required List<int> numerosJoues,
  double mise = kMise,
  double cote = kCoteGagnant,
}) =>
    TrackedCourse(
      numReunion: numR,
      numCourse: numC,
      nomCourse: 'PRIX A0 P3 R$numR C$numC',
      hippodrome: 'VINCENNES',
      heureDepart: heureDepart,
      jourProgramme: _dmy(heureDepart),
      numeroCheval: 7,
      nomCheval: 'CHEVAL_7',
      miseEngagee: mise,
      typePari: typePari,
      codePmuOfficiel: 'E_SIMPLE_PLACE',
      idTicketLie: idPrediction,
      numerosJoues: numerosJoues,
      cote: cote,
      // ⚠️ Clé UNIQUE par scénario : `_resultatsVerifies` est un `Set` du
      //    singleton jamais vidé par `_load()`. Une clé réutilisée ferait
      //    sauter silencieusement le scénario suivant.
      storageKey: storageKey,
    );

/// Date au format `ddmmyyyy` **zéro-paddée** — le SEUL format que la
/// production produit et reconnaît.
///
/// ══════════════════════════════════════════════════════════════════════════
/// ★ R21 tour 16 (§4) — CAUSE MESURÉE DE LA DISPARITION DE LA COURSE SUIVIE.
///
///   Les trois scénarios construisaient la clé ainsi :
///       'R1C1_${dep.day}${dep.month}${dep.year}_a0p3a'
///   soit `d` + `m` + `yyyy` SANS `padLeft`. Au 01/12/2026, `dep.day` vaut 1
///   et la clé produite est `R1C1_1122026_a0p3a` : **7 chiffres après `_`**,
///   pas 8.
///
///   Or `AlertService._load()` (alert_service.dart, purge « Option B »)
///   supprime au chargement toute course dont la clé ne satisfait pas
///   `RegExp(r'R\d+C\d+_\d{8}')`. La course suivie était donc EFFACÉE du suivi
///   AVANT que le watchdog ne s'arme : `_checkAlerts()` n'avait plus rien à
///   parcourir, aucun appel `/rapports-definitifs` n'était émis, et AUCUNE
///   écriture (ni G+P, ni Simple Gagnant, ni Tiercé) n'avait lieu.
///
///   Mesuré par sonde comparée, UNE SEULE variable changée (la clé) :
///       R1C1_1122026_a0p3a  → suivi après init = []        → sg1 null
///       R1C1_01122026_a0p3a → suivi conservé               → sg1 true, 340 €
///   Et au jalon `0168d3f` (worktree isolé, §6) les trois tests échouent
///   IDENTIQUEMENT : ce défaut n'est pas apparu avec les travaux R21.
///
///   La production, elle, padde TOUJOURS : `padLeft(2,'0')`
///   en `alert_service.dart` et `mes_paris_screen.dart` (`TrackedCourse.key`,
///   `buildCourseKey`). La règle de purge n'est donc pas touchée — on corrige
///   seulement la donnée du test pour qu'elle respecte le format réel.
///
///   ⚠️ Ce défaut était INVISIBLE 65 jours par an seulement : il ne se
///      manifeste que si `d < 10` OU `m < 10` À LA FOIS avec `d*10 + m < 10`,
///      c'est-à-dire jamais quand jour et mois sont tous deux ≥ 10.
///      Mesuré sur 2026 : 300 jours sur 365 font échouer le test.
/// ══════════════════════════════════════════════════════════════════════════
String _ddmmyyyy(DateTime d) => '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

/// Remise à zéro complète, comme dans `a6_partants_p4_p5_test.dart`.
Future<void> _reset({
  List<Map<String, dynamic>> predictions = const <Map<String, dynamic>>[],
  List<TrackedCourse> tracked = const <TrackedCourse>[],
}) async {
  // ★ A48 — HARNAIS SEULEMENT : le canal natif `file_notifs` n'a pas de
  //   propriétaire dans l'environnement de test. Sans double, la chaîne
  //   `AlertService._chaineFile` échouait à chaque écriture
  //   (« AlertService[§6] écriture de file refusée (echec) ») et, sur les
  //   scénarios à verdict NÉGATIF (AS-06 / AS-07, `attendreEcriture: false`),
  //   le worker de test mourait pendant l'attente — « AS-06 … did not
  //   complete [E] » en cascade, de façon intermittente.
  //   C'est EXACTEMENT le remède déjà éprouvé du dépôt, appliqué pour la même
  //   cause dans `test/l0_correctifs_test.dart:129-130` :
  //        installerDoubleCanalFileNotifs(null);
  //        AlertService.instance.reinitialiserChaineFilePourTest();
  //   Mode « apathique » (aucun état) : ce fichier ne mesure pas la file, il
  //   exige seulement qu'elle ne bloque ni n'échoue.
  installerDoubleCanalFileNotifs(null);
  AlertService.instance.reinitialiserChaineFilePourTest();
  SharedPreferences.setMockInitialValues(_prefs(
    predictions: predictions,
    tracked: tracked,
  ));
  SharedPreferences.resetStatic();
  ZoneTurfService.viderCachePourResetComplet();
  await EloService.instance.reinitialiser();
  await ArriveeOfficielleService.instance.charger();
  await IaMemoryService.instance.recharger();
}

/// Laisse progresser l'horloge RÉELLE jusqu'à ce que [c] soit vraie.
Future<bool> _attendreQue(bool Function() c, {int ms = 5000}) async {
  var ecoule = 0;
  while (ecoule < ms) {
    if (c()) return true;
    await Future<void>.delayed(const Duration(milliseconds: 10));
    ecoule += 10;
  }
  return c();
}

/// Ouvre les alertes par le point d'entrée PUBLIC de production.
///
/// `init()` déclenche `_checkAlerts()` immédiatement (l.1577) : aucune attente
/// de 60 secondes n'est nécessaire.
Future<void> _ouvrirAlertes(PmuProvider pmu) async {
  AlertService.instance.setPmuProvider(pmu);
  await AlertService.init();
}

/// Ferme proprement le scénario : purge les courses suivies.
///
/// ⚠️ MESURÉ — `dispose()` NE DOIT PAS être appelé entre deux scénarios.
///    `AlertService` est un singleton (`AlertService._()` +
///    `static final _instance`), et `ChangeNotifier.dispose()` est
///    IRRÉVERSIBLE : toute utilisation ultérieure lève
///    « A AlertService was used after being disposed » sur le
///    `notifyListeners()` de `_checkAlerts()` (alert_service.dart:766→
///    `retirerSuivi`). Un `dispose()` par test casse donc tous les tests
///    suivants — mesuré : T-P3b et T-P3c échouaient pour ce seul motif.
///
///    Le démontage est donc limité à ce qui suffit à désarmer le réseau :
///    vider le suivi. Le `Timer.periodic` de 60 s reste armé, mais
///    `_startWatchdog()` l'annule et le recrée à chaque `init()` ; et un tick
///    sans course suivie n'émet aucune requête. La libération finale du
///    singleton a lieu une seule fois, dans `tearDownAll`.
Future<void> _fermerAlertes() async {
  for (final k in AlertService.instance.trackedCourses.keys.toList()) {
    await AlertService.instance.retirerSuivi(k);
  }
}

/// Dernière relecture depuis le disque, rendue par `_jouer` : c'est le MÊME
/// ticket, relu par un `PmuProvider` NEUF après la fermeture des alertes.
/// Sert aux assertions « montant après relecture » des quatre cas.
UserPrediction? gRelu;

/// Récupère une prédiction par identifiant (`PmuProvider` les expose inversées).
UserPrediction _pred(PmuProvider p, String id) =>
    p.predictions.firstWhere((UserPrediction x) => x.id == id);

/// Affichage compact d'une valeur nullable pour la mesure imprimée.
String _v(Object? o) => o == null ? 'null' : o.toString();


/// Joue un Simple Placé de 20 € sur le n°7 et rend ce que la voie a écrit.
Future<UserPrediction> _jouer(
  String suffixe, {
  required int course,
  required int inscrits,
  required List<int> arrivee,
  required Map<int, int> places,
  bool? definitif = true,
  bool sansArrivee = false,
  bool attendreEcriture = true,
}) async {
  gArrivee = arrivee;
  gPlaces = places;
  final DateTime dep = DateTime.now().subtract(const Duration(minutes: 40));
  final String sk = 'R1C${course}_${_ddmmyyyy(dep)}_$suffixe';
  final String id = sk;
  await _reset(
    predictions: <Map<String, dynamic>>[
      _predJson(
          id: id,
          numR: 1,
          numC: course,
          depart: dep,
          cleSuivi: sk,
          codePmu: 'E_SIMPLE_PLACE',
          numerosJoues: const <int>[7],
          typePari: 'Simple Placé',
          cote: kCoteGagnant),
    ],
    tracked: <TrackedCourse>[
      _suivi(
          numR: 1,
          numC: course,
          storageKey: sk,
          idPrediction: id,
          numerosJoues: const <int>[7],
          heureDepart: dep,
          typePari: 'Simple Placé'),
    ],
  );
  final PmuProvider pmu = PmuProvider();
  await pmu.reloadPredictions();
  expect(pmu.predictions.length, 1, reason: 'TÉMOIN : le pari est chargé');
  final avant = _pred(pmu, id);
  expect(avant.idTicketLie, sk);
  expect(avant.etatGain, isNull);
  expect(avant.capturePariComplete, isTrue);
  expect(construireTicketPrediction(avant).estExploitable, isTrue);
  try {
    await http.runWithClient(
      () async {
        await _ouvrirAlertes(pmu);
        if (attendreEcriture) {
          final ecrit = await _attendreQue(() {
            final p = _pred(pmu, id);
            return p.isCorrect != null && p.etatGain != null;
          });
          expect(ecrit, isTrue, reason: 'Aucun verdict officiel pour $id ($sk)');
        } else {
          // Cas négatif : on laisse le cycle automatique se dérouler ENTIÈREMENT
          // (même budget d'attente que le cas positif) puis on constate.
          final ecrit = await _attendreQue(() {
            final p = _pred(pmu, id);
            return p.isCorrect != null || p.etatGain != null;
          });
          expect(ecrit, isFalse,
              reason: 'AUCUNE écriture ne doit précéder la preuve officielle');
        }
      },
      () => _client(course, inscrits,
          definitif: definitif, sansArrivee: sansArrivee),
    );
  } finally {
    await _fermerAlertes();
  }
  final UserPrediction p = _pred(pmu, id);
  expect(p.idTicketLie, sk);
  expect(p.numerosJoues, const <int>[7]);

  // ── ★ MANDAT 23/12 — « le montant APRÈS RELECTURE » ───────────────────────
  //   Deux vérifications DISTINCTES, l'une du disque, l'autre du modèle :
  //     a) les préférences portent bien, POUR CE TICKET ET PAR SON ID, le
  //        verdict et ses montants — lecture du JSON persisté tel quel ;
  //     b) un `PmuProvider` NEUF, rechargé depuis ce même disque, rend les
  //        mêmes montants : ils ne dépendent donc pas de l'état en mémoire.
  //   Aucune réécriture n'est déclenchée ici : on ne fait que relire.
  final prefs = await SharedPreferences.getInstance();
  final brut = (prefs.getStringList('user_predictions_v2') ?? <String>[])
      .map((e) => jsonDecode(e) as Map<String, dynamic>)
      .firstWhere((m) => m['id'] == id);
  expect(brut['etatGain'], p.etatGain?.name,
      reason: 'le verdict officiel doit être PERSISTÉ, pas seulement en mémoire');
  expect((brut['montantOfficielPmu'] as num?)?.toDouble(),
      p.montantOfficielPmu,
      reason: 'le montant officiel persisté doit être celui du verdict');

  final PmuProvider relu = PmuProvider();
  await relu.reloadPredictions();
  final UserPrediction q = _pred(relu, id);
  gRelu = q;
  // ignore: avoid_print
  print('MESURE arrivée=$arrivee | payés=$places | n°7 : '
      'isCorrect=${_v(p.isCorrect)} gainRealise=${_v(p.gainRealise)} '
      '| après relecture : etatGain=${_v(q.etatGain)} '
      'officiel=${_v(q.montantOfficielPmu)} net=${_v(q.gainRetenuNet)}');
  return p;
}

void main() {
  // ★ A48 — HARNAIS SEULEMENT : la liaison de test doit exister.
  //
  //   DÉFAUT MESURÉ (28/12/2026) : ce fichier n'appelle QUE `test()` (aucun
  //   `testWidgets`, donc aucune initialisation implicite du binding). Chaque
  //   scénario imprimait « FileNotifsDart[migrer] échec : Binding has not yet
  //   been initialized », puis
  //   « AlertService[§6] écriture de file refusée (echec) — l'entrée n'est PAS
  //   persistée » : la chaîne de la file de notifications échouait donc à
  //   CHAQUE écriture. Ensuite, sur les scénarios à verdict NÉGATIF (AS-06,
  //   AS-07 : `attendreEcriture: false`), le worker de test mourait pendant
  //   l'attente de 5 s — « AS-06 … did not complete [E] » puis AS-07, AS-08 et
  //   `tearDownAll` en cascade — de façon INTERMITTENTE (2 échecs sur 3 en
  //   isolation ; reproduit à l'identique sur `8a74e69`, worktree isolé).
  //
  //   `TestWidgetsFlutterBinding.ensureInitialized()` est IDEMPOTENT et n'est
  //   requis par aucun testWidgets ici (il n'y en a pas) : c'est exactement ce
  //   que le harnais déjà éprouvé de ce dépôt fait dans
  //   `test/support/double_canal_file_notifs.dart:295` (« une liaison de test
  //   doit exister … sans `testWidgets`, donc aucune initialisation
  //   implicite »).
  //
  //   AUCUNE ligne de `lib/`, AUCUNE assertion, AUCUN délai n'est touché.
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDownAll(() {
    AlertService.instance.dispose();
  });

  test('AS-00 — refuser la capture historique incomplète', () {
    final brut = _predJson(
        id: 'sp1', numR: 1, numC: 1, typePari: 'Simple Placé', cote: kCoteGagnant);
    expect(construireTicketPrediction(UserPrediction.fromJson(brut)).issue,
        IssueConstructionTicket.tailleCombinaisonAnormale);
    final sansCode = <String, dynamic>{...brut, 'numerosJoues': <int>[7]};
    expect(construireTicketPrediction(UserPrediction.fromJson(sansCode)).issue,
        IssueConstructionTicket.codePmuAbsent);
  });

  test('AS-01 — 3 payés, 3e : placé, gain au rapport du cheval joué',
      () async {
    final p = await _jouer('as01',
        course: 1, inscrits: 8,
        arrivee: [4, 2, 7, 9, 1], places: {4: 420, 2: 280, 7: 310});
    expect(p.etatGain?.name, 'attribue');
    expect(p.montantOfficielPmu, closeTo(62.0, 1e-9));
    expect(p.isCorrect, isTrue);
    expect(p.gainRealise, closeTo(kMise * 3.10 - kMise, 1e-9),
        reason: '20 € × 3,10 − 20 = 42,00 € ; le rapport du n°4 (4,20) '
            'donnerait 64,00 €');
    // ★ Table du mandat : brut 62 €, net +42 €. Le net se lit par le modèle.
    expect(p.gainRetenuNet, closeTo(42.0, 1e-9),
        reason: 'brut 62 € − mise 20 € = +42 € nets');
    // Après relecture depuis le disque, montants IDENTIQUES.
    expect(gRelu, isNotNull, reason: 'TÉMOIN : la relecture a eu lieu');
    expect(gRelu!.etatGain?.name, 'attribue');
    expect(gRelu!.montantOfficielPmu, closeTo(62.0, 1e-9));
    expect(gRelu!.gainRetenuNet, closeTo(42.0, 1e-9));
    expect(gRelu!.isCorrect, isTrue);
  });

  test('AS-02 — 2 payés, 3e : perdu', () async {
    final p = await _jouer('as02',
        course: 2, inscrits: 7,
        arrivee: [4, 2, 7, 9, 1], places: {4: 420, 2: 280});
    expect(p.etatGain?.name, 'perdu');
    expect(p.montantOfficielPmu, closeTo(0.0, 1e-9));
    expect(p.isCorrect, isFalse,
        reason: 'le rapport officiel ne paie que le 4 et le 2');
    expect(p.gainRealise, closeTo(-kMise, 1e-9));
    // ★ Table du mandat : brut 0 €, net −20 €.
    expect(p.gainRetenuNet, closeTo(-kMise, 1e-9));
    expect(gRelu, isNotNull, reason: 'TÉMOIN : la relecture a eu lieu');
    expect(gRelu!.etatGain?.name, 'perdu');
    expect(gRelu!.gainRetenuNet, closeTo(-kMise, 1e-9));
    expect(gRelu!.isCorrect, isFalse);
  });

  test('AS-03 — 2 payés, 2e : placé, gain au rapport du cheval joué',
      () async {
    final p = await _jouer('as03',
        course: 3, inscrits: 7,
        arrivee: [4, 7, 2, 9, 1], places: {4: 420, 7: 280});
    expect(p.etatGain?.name, 'attribue');
    expect(p.montantOfficielPmu, closeTo(56.0, 1e-9));
    expect(p.isCorrect, isTrue);
    expect(p.gainRealise, closeTo(kMise * 2.80 - kMise, 1e-9),
        reason: '20 € × 2,80 − 20 = 36,00 €');
    // ★ Table du mandat : brut 56 €, net +36 €.
    expect(p.gainRetenuNet, closeTo(36.0, 1e-9),
        reason: 'brut 56 € − mise 20 € = +36 € nets');
    expect(gRelu, isNotNull, reason: 'TÉMOIN : la relecture a eu lieu');
    expect(gRelu!.etatGain?.name, 'attribue');
    expect(gRelu!.montantOfficielPmu, closeTo(56.0, 1e-9));
    expect(gRelu!.gainRetenuNet, closeTo(36.0, 1e-9));
  });

  test('AS-04 — 3 payés, 4e : perdu', () async {
    final p = await _jouer('as04',
        course: 4, inscrits: 8,
        arrivee: [4, 2, 9, 7, 1], places: {4: 420, 2: 280, 9: 310});
    expect(p.etatGain?.name, 'perdu');
    expect(p.montantOfficielPmu, closeTo(0.0, 1e-9));
    expect(p.isCorrect, isFalse);
    expect(p.gainRealise, closeTo(-kMise, 1e-9));
    // ★ Table du mandat : brut 0 €, net −20 €.
    expect(gRelu, isNotNull, reason: 'TÉMOIN : la relecture a eu lieu');
    expect(gRelu!.etatGain?.name, 'perdu');
    expect(gRelu!.gainRetenuNet, closeTo(-kMise, 1e-9));
  });

  // ══════════════════════════════════════════════════════════════════════
  //  AS-05 — ★ MANDAT : « Fais varier le rapport d'un autre cheval à rapport
  //  du 7 constant. » Le rapport du n° 7 reste 3,10 € ; celui du n° 4 passe
  //  de 4,20 € à 9,90 €. Le montant du ticket ne doit PAS bouger.
  // ══════════════════════════════════════════════════════════════════════
  test('AS-05 — rapport d\'un autre cheval modifié, rapport du 7 constant : '
      'le montant ne bouge pas', () async {
    final p = await _jouer('as05',
        course: 5, inscrits: 8,
        arrivee: [4, 2, 7, 9, 1], places: {4: 990, 2: 280, 7: 310});
    expect(p.etatGain?.name, 'attribue');
    expect(p.montantOfficielPmu, closeTo(62.0, 1e-9),
        reason: 'le rapport du n° 7 (3,10 €) seul compte : 20 € × 3,10 = 62 €');
    expect(p.gainRetenuNet, closeTo(42.0, 1e-9),
        reason: 'si le rapport du n° 4 (9,90 €) était retenu, on lirait +178 €');
  });

  // ══════════════════════════════════════════════════════════════════════
  //  AS-06 — ★ MANDAT : « Vérifie aussi l'absence de perte automatique avec
  //  une arrivée provisoire. » Les rapports ne paient que le 4 et le 2, donc
  //  le n° 7 PARAÎT perdant — mais l'arrivée est explicitement PROVISOIRE.
  //  Aucune perte ne doit être prononcée ni écrite.
  // ══════════════════════════════════════════════════════════════════════
  test('AS-06 — arrivée explicitement provisoire : aucune perte prononcée',
      () async {
    final p = await _jouer('as06',
        course: 6, inscrits: 7, definitif: false, attendreEcriture: false,
        arrivee: [4, 2, 7, 9, 1], places: {4: 420, 2: 280});
    expect(p.isCorrect, isNull,
        reason: 'une arrivée provisoire n\'établit AUCUN fait sportif');
    expect(p.etatGain, isNull,
        reason: 'aucun verdict définitif ne doit être gravé');
    expect(p.gainRealise, isNull,
        reason: 'aucune perte automatique');
    expect(p.montantOfficielPmu, isNull,
        reason: 'aucun montant officiel écrit');
    // Le ticket reste donc RATTRAPABLE : rien ne l'a gravé.
    expect(p.etatGainEstIndetermine, isFalse,
        reason: '« en attente » n\'est pas « nonDetermine » : le champ est nul');
  });

  // ══════════════════════════════════════════════════════════════════════
  //  AS-07 — ★ MANDAT : « preuve de perte incomplète ». L'API est MUETTE sur
  //  le caractère définitif. Le silence ne vaut pas « définitive » : aucune
  //  perte ne peut être déduite, et le ticket n'est pas gravé.
  // ══════════════════════════════════════════════════════════════════════
  test('AS-07 — source muette sur le caractère définitif : aucune perte',
      () async {
    final p = await _jouer('as07',
        course: 7, inscrits: 7, definitif: null, attendreEcriture: false,
        arrivee: [4, 2, 7, 9, 1], places: {4: 420, 2: 280});
    expect(p.isCorrect, isNull,
        reason: 'le silence de l\'API n\'autorise aucune conclusion');
    expect(p.etatGain, isNull);
    expect(p.gainRealise, isNull);
  });

  // ══════════════════════════════════════════════════════════════════════
  //  AS-08 — cas où le moteur PEUT reconnaître un gain sur preuve explicite
  //  suffisante : un rapport explicite paie le n° 7. Le gain doit être écrit
  //  même si le drapeau définitif est muet — la préservation du cas gagnant
  //  est exigée par le mandat, sans attendre le drapeau.
  // ══════════════════════════════════════════════════════════════════════
  test('AS-08 — rapport explicite payant le n° 7 : le gain est reconnu '
      'même si le drapeau définitif est muet', () async {
    final p = await _jouer('as08',
        course: 8, inscrits: 8, definitif: null,
        arrivee: [4, 2, 7, 9, 1], places: {4: 420, 2: 280, 7: 310});
    expect(p.etatGain?.name, 'attribue',
        reason: 'un rapport explicite qui paie le cheval joué suffit au gain');
    expect(p.montantOfficielPmu, closeTo(62.0, 1e-9));
    expect(p.isCorrect, isTrue);
    expect(p.gainRetenuNet, closeTo(42.0, 1e-9));
  });
}
