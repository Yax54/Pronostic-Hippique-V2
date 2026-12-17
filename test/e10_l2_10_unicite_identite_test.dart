// ═══════════════════════════════════════════════════════════════════════════
//  É10 — OBLIGATION §E n° 6 / E10-L2-10
//
//  « ABSENCE DE 2ᵉ `IaPronostic` HISTORIQUE »
//  Énoncé du registre (l.906) :
//      « aucune contre-épreuve ne compte les `IaPronostic` persistés pour une
//        même course »
//  Obligation résiduelle : « compter les `IaPronostic` d'une course après
//  analyse + actualisation ».
//
//  ── CE QUI EST COMPTÉ, ET SUR QUOI PORTE L'IDENTITÉ ───────────────────────
//
//  L'identité d'un `IaPronostic` est `courseKey` (format de production
//  `R{nRéunion}C{nCourse}_JJMMAAAA`). La question posée est donc :
//  pour UNE course, combien d'objets `IaPronostic` la mémoire conserve-t-elle
//  réellement, après analyse initiale, actualisation, réinjection et nouvelle
//  résolution ? La réponse attendue est : UN SEUL.
//
//  ── LES TROIS PROTECTIONS ANTI-DOUBLON DÉJÀ IDENTIFIÉES ──────────────────
//
//  `[MESURÉ]` `grep -n "_pronostics.any((p) => p.courseKey == courseKey)"` →
//  TROIS gardes, aux l.3678, 3913 et 7750 :
//    · l.3678  `enregistrerPronostic`   — sortie pure et simple si la clé existe ;
//    · l.3913  `enregistrerPronosticsBatch` — `continue` sur la fiche ;
//    · l.7750  chemin d'import — `continue`.
//  `[MESURÉ]` `grep -n "_pronostics.add("` → TROIS sites, tous dans `_load()`
//  (l.2872, 2883, 2893) et tous précédés d'un `_pronostics.clear()` : le
//  chargement reconstruit la liste, il ne l'empile jamais.
//  `[MESURÉ]` `enregistrerResultat` n'insère pas : il fait `indexWhere`
//  (l.4321) et met à jour en place.
//
//  ── CE QUE LE TEST DOIT DÉMONTRER ─────────────────────────────────────────
//
//  Pour une même course :(a) analysée initialement (1re insertion) ; (b) soumise
//  à une actualisation ; (c) réinjectée par les chemins existants
//  (`enregistrerPronosticsBatch`, ré-injection de `analyseJourneeComplete`) ;
//  (d) résolue, puis soumise de nouveau à la résolution — la mémoire ne
//  contient-pas-plusieurs observations d'apprentissage pour la même identité.
//  Un SECOND témoin porte sur une AUTRE course : la protection anti-doublon ne
//  doit pas rejeter abusivement une observation nouvelle.
//
//  Aucune ligne de production n'est modifiée. Aucun seuil, aucun poids, aucun
//  critère n'est touché. `analyseJourneeComplete()` n'est pas modifiée.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/arrivee_officielle_service.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';

// ─────────────────────────── Outils de date / clé ───────────────────────────

String _fmt(DateTime d) => '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

String _iso(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// `courseKey` au format de production : `R1C{n}_JJMMAAAA`.
String _cle(int numC, DateTime jour) => 'R1C${numC}_${_fmt(jour)}';

// ─────────────────────────── Données de course ──────────────────────────────
//
//  Réutilisation DIRECTE des fixtures du montage W (`e10_l2_09`), sans
//  altération : mêmes partants, mêmes scores, même forme de course.

ScoresCriteres _scores(int graine) => ScoresCriteres(
      forme: 60.0 + graine,
      gains: 58.0 + graine,
      record: 55.0 + graine,
      cote: 52.0 + graine,
      constance: 57.0 + graine,
      victoires: 54.0 + graine,
      discipline: 56.0 + graine,
      distSpec: 53.0 + graine,
      jockey: 59.0 + graine,
      repos: 51.0 + graine,
      hippo: 50.0 + graine,
      entraineur: 50.0 + graine,
      elo: 61.0 + graine,
      terrain: 80.0,
      divergence: 85.0,
      poidsRel: 55.0,
      progression: 78.0,
      mouvCote: 56.0,
      placeDepart: 57.0,
    );

ZtCourse _courseTest(int n, {DateTime? jour}) => ZtCourse(
      numCourse: n,
      anchor: 'c$n',
      nom: 'Prix E10-L2-10 $n',
      dateStr: _fmt(jour ?? DateTime.now()),
      heure: '14:00',
      distance: '2700',
      prix: '50000',
      type: 'Attelé',
      piste: 'Grande piste',
      categorie: 'Course D',
      isQuinte: false,
      pronosticZt: const <int>[],
      partants: <ZtPartant>[],
    );

ZtPartant _partant(int num) => ZtPartant(
      numero: '$num',
      nom: 'CHEVAL $num',
      driver: 'DRIVER $num',
      entraineur: 'ENTRAINEUR $num',
      proprietaire: 'PROPRIETAIRE $num',
      gains: '100000',
      record: '1\'12"3',
      musique: '1a2a3a4a5a',
      cote: '${5 + num}',
      ageSexe: '5H',
      scoreIA: 100.0 - 3.0 * num,
    );

// ─────────────────── Comptage des observations d'apprentissage ──────────────
//
//  `[DÉCLARÉ]` Ce que « compter les `IaPronostic` d'une course » veut dire ici :
//  le NOMBRE d'objets de `IaPronostic` que la mémoire conserve pour une même
//  `courseKey`. C'est la grandeur directement observable, sans convention
//  ajoutée : `mem.pronostics.where((p) => p.courseKey == cle).length`.

int _nbPour(IaMemoryService mem, String cle) =>
    mem.pronostics.where((IaPronostic p) => p.courseKey == cle).length;

/// Vue lisible de ce qui est conservé pour une clé : identité + état.
List<String> _vuesPour(IaMemoryService mem, String cle) => mem.pronostics
    .where((IaPronostic p) => p.courseKey == cle)
    .map((IaPronostic p) => '${p.courseKey}|resolu=${p.resultatsReels}'
        '|date=${_iso(p.datePronostic)}|nbPartants=${p.nbPartantsAnalyses}')
    .toList();

// ─────────────────────────── Montage réseau simulé ──────────────────────────
//
//  Même principe que le chemin B de
//  `test/audit/double_apprentissage_chemins_test.dart` : `http.runWithClient`
//  intercepte `AcquisitionPmu.get` (qui utilise `http.Client()`), aucun point
//  d'injection n'est créé dans le code de production.

String _reponsePmu(int numGagnant) => json.encode(<Map<String, dynamic>>[
      <String, dynamic>{
        'typePari': 'E_SIMPLE_GAGNANT',
        'rapports': <Map<String, dynamic>>[
          <String, dynamic>{
            'combinaison': '$numGagnant',
            'dividendePourUnEuro': 350,
          },
        ],
      },
      <String, dynamic>{
        'typePari': 'E_QUINTE_ORDRE',
        'rapports': <Map<String, dynamic>>[
          <String, dynamic>{
            'combinaison': '$numGagnant-${numGagnant + 1}-'
                '${numGagnant + 2}-${numGagnant + 3}-${numGagnant + 4}',
          },
        ],
      },
    ]);

Future<T> _avecPmuSimule<T>(
  Future<T> Function() action, {
  List<Uri>? urlsVues,
}) {
  final MockClient client = MockClient((http.Request request) async {
    urlsVues?.add(request.url);
    final RegExpMatch? m = RegExp(r'/C(\d+)/').firstMatch(request.url.path);
    final int numC = m != null ? int.tryParse(m.group(1) ?? '0') ?? 0 : 0;
    final String corps = _reponsePmu(1 + (numC % 5));
    return http.Response(corps, 200,
        headers: <String, String>{'content-type': 'application/json'});
  });
  return http.runWithClient(action, () => client);
}

// ─────────────────────────── Graine d'état mémoire ──────────────────────────

Map<String, dynamic> _poidsSeed() => <String, dynamic>{
      'forme': 0.2497,
      'gains': 0.13,
      'record': 0.10,
      'cote': 0.08,
      'constance': 0.09,
      'victoires': 0.04,
      'discipline': 0.02,
      'distSpec': 0.08,
      'jockey': 0.07,
      'repos': 0.05,
      'hippo': 0.04,
      'entraineur': 0.03,
      'elo': 0.06,
      'terrain': 0.0503,
      'divergence': 0.0407,
      'poidsRel': 0.0299,
      'progression': 0.0301,
      'mouvCote': 0.0452,
      'placeDepart': 0.0451,
      'nbMisesAJour': 0,
      'calibrationScore': 50.0,
      'poidsParDiscipline': <String, dynamic>{},
      'nbJourneesAtypiquesParMois': <String, int>{},
      'poidsIndices': <String, dynamic>{'pc': 0.40, 'pco': 0.35, 'pr': 0.25},
      'correlations': <String, double>{},
    };

/// Sème la mémoire (aucun pronostic si [pronostics] est vide), recharge, et
/// VÉRIFIE la graine — garde anti-faux-négatif, comme dans le montage W.
Future<void> _semer(List<IaPronostic> pronostics) async {
  final Map<String, Object> seed = <String, Object>{
    'ia_precision_migrated_v3': true,
    'ia_poids_v3': json.encode(_poidsSeed()),
    'ia_seuils_v1': json.encode(<String, dynamic>{}),
    'ia_precision_v2': json.encode(<String, dynamic>{}),
    'ia_stats_labels_v1': json.encode(<String, dynamic>{}),
    'ia_stats_types_v1': <String>[],
    'ia_journal_v2': <String>[],
    'ia_pronostics_v2':
        pronostics.map((IaPronostic p) => json.encode(p.toJson())).toList(),
  };
  SharedPreferences.setMockInitialValues(seed);
  SharedPreferences.resetStatic();
  ArriveeOfficielleService.instance.viderMemoireSeulement();
  await IaMemoryService.instance.recharger();

  final IaMemoryService mem = IaMemoryService.instance;
  expect(mem.poids.nbMisesAJour, 0,
      reason: 'GARDE : la graine des poids doit être chargée (compteur à 0)');
  expect(mem.poids.getPoids('divergence'), closeTo(0.0407, 1e-12),
      reason: 'GARDE : la table de poids NON triviale du disque est chargée');
  expect(mem.pronostics.length, pronostics.length,
      reason: 'GARDE : les ${pronostics.length} pronostics semés sont chargés '
          '(obtenu : ${mem.pronostics.length})');
}

/// Analyse initiale d'une course : UNE insertion par `enregistrerPronostic`.
Future<void> _analyserInitialement(
  IaMemoryService mem,
  String cle,
  int numC, {
  DateTime? jour,
}) async {
  await mem.enregistrerPronostic(
    courseKey: cle,
    course: _courseTest(numC, jour: jour),
    partantsClasses: <ZtPartant>[for (int i = 1; i <= 12; i++) _partant(i)],
    scoresCriteresMap: <String, ScoresCriteres>{
      for (int i = 1; i <= 12; i++) '$i': _scores(i),
    },
    confiancePredite: 70.0,
    typePariConseille: 'Simple Gagnant',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    IaMemoryService.instance.resetPourTest();
  });

  tearDown(() {
    IaMemoryService.instance.resetPourTest();
  });

  group('L2-10 — E10-L2-10 : une seule observation par identité de course', () {
    // ─────────────────────────────────────────────────────────────────────
    //  Y.1 — STRUCTUREL : combien de sites peuvent INSÉRER dans `_pronostics`,
    //        et combien de gardes protègent l'identité `courseKey`.
    // ─────────────────────────────────────────────────────────────────────
    test('Y.1 les trois insertions sont dans `_load()` (après `clear()`), '
        'et les trois gardes `any(courseKey)` sont présentes', () {
      final String src = _lireService();

      // ── ① Insertions ────────────────────────────────────────────────────
      final List<String> lignesInsertion = src.split('\n');
      int insertions = 0;
      int insertionsHorsLoad = 0;
      final List<int> lignes = <int>[];
      for (int i = 0; i < lignesInsertion.length; i++) {
        if (lignesInsertion[i].contains('_pronostics.add(')) {
          insertions++;
          lignes.add(i + 1);
        }
      }
      // ignore: avoid_print
      print('Y.1 _pronostics.add( = $insertions aux lignes $lignes');

      // La zone de `_load()` est encadrée par son corps ; on vérifie que chaque
      // insertion est précédée d'un `_pronostics.clear()` dans les 40 lignes.
      for (final int l in lignes) {
        final int debut = (l - 40) < 0 ? 0 : l - 40;
        final String contexte =
            lignesInsertion.sublist(debut, l).join('\n');
        if (!contexte.contains('_pronostics.clear()')) {
          insertionsHorsLoad++;
        }
      }
      // ignore: avoid_print
      print('Y.1 insertions SANS `_pronostics.clear()` proche = '
          '$insertionsHorsLoad');
      expect(insertionsHorsLoad, equals(0),
          reason: 'MESURÉ : toute insertion doit appartenir au CHARGEMENT, '
              'lequel reconstruit la liste (`_pronostics.clear()`). Une '
              'insertion hors chargement serait un second point d\'entrée pour '
              'une même identité.');

      // ── ② Gardes d'identité ─────────────────────────────────────────────
      final int gardes =
          RegExp(r'_pronostics\.any\(\(p\) => p\.courseKey == courseKey\)')
              .allMatches(src)
              .length;
      // ignore: avoid_print
      print('Y.1 gardes `_pronostics.any(courseKey)` = $gardes');
      expect(gardes, equals(3),
          reason: 'MESURÉ : les trois protections anti-doublon identifiées '
              '(`enregistrerPronostic` l.3678, batch l.3913, import l.7750) '
              'sont bien présentes. Leur disparition permettrait une 2ᵉ '
              'observation pour la même course.');

      // ── ③ `enregistrerResultat` met à jour EN PLACE ─────────────────────
      final int indexWhere =
          RegExp(r'_pronostics\.indexWhere\(\(p\) => p\.courseKey == courseKey\)')
              .allMatches(src)
              .length;
      // ignore: avoid_print
      print('Y.1 mises à jour EN PLACE `indexWhere(courseKey)` = $indexWhere');
      expect(indexWhere, greaterThanOrEqualTo(1),
          reason: 'MESURÉ : la résolution passe par `indexWhere` — elle '
              'actualise la fiche existante, elle n\'en ajoute pas une seconde.');
    });

    // ─────────────────────────────────────────────────────────────────────
    //  Y.2 — FONCTIONNEL : le parcours COMPLET pour UNE course — analysée,
    //        actualisée, réinjectée par les chemins existants, résolue, puis
    //        soumise de nouveau à la résolution.
    // ─────────────────────────────────────────────────────────────────────
    test('Y.2 une même course — analysée, actualisée, réinjectée, résolue '
        'deux fois — ne produit qu\'UNE observation', () async {
      await _semer(<IaPronostic>[]);
      final IaMemoryService mem = IaMemoryService.instance;
      final DateTime jour = DateTime.now();
      final String cle = _cle(5, jour);

      // ── (a) ANALYSE INITIALE ────────────────────────────────────────────
      await _analyserInitialement(mem, cle, 5, jour: jour);
      // ignore: avoid_print
      print('Y.2 (a) après analyse : n=${_nbPour(mem, cle)} '
          'vues=${_vuesPour(mem, cle)}');
      expect(_nbPour(mem, cle), equals(1),
          reason: 'MESURÉ : l\'analyse initiale crée UNE observation');
      expect(mem.pronostics.length, equals(1));

      // ── (b) ACTUALISATION : MÊME clé, mêmes données, re-soumission ──────
      for (int i = 1; i <= 3; i++) {
        await _analyserInitialement(mem, cle, 5, jour: jour);
      }
      // ignore: avoid_print
      print('Y.2 (b) après 3 actualisations : n=${_nbPour(mem, cle)} '
          'total=${mem.pronostics.length}');
      expect(_nbPour(mem, cle), equals(1),
          reason: 'CONTRE-ÉPREUVE : 3 actualisations de la même identité ne '
              'créent AUCUNE observation supplémentaire (garde l.3678)');
      expect(mem.pronostics.length, equals(1));

      // ── (c) RÉINJECTION PAR LE CHEMIN BATCH ───────────────────────────
      await mem.enregistrerPronosticsBatch(<Map<String, dynamic>>[
        <String, dynamic>{
          'courseKey': cle,
          'course': _courseTest(5, jour: jour),
          'partantsClasses': <ZtPartant>[
            for (int i = 1; i <= 12; i++) _partant(i)
          ],
          'scoresCriteres': <String, ScoresCriteres>{
            for (int i = 1; i <= 12; i++) '$i': _scores(i),
          },
          'confiance': 70.0,
          'typePariConseille': 'Simple Gagnant',
        },
      ]);
      // ignore: avoid_print
      print('Y.2 (c) après réinjection batch de la même clé : '
          'n=${_nbPour(mem, cle)} total=${mem.pronostics.length}');
      expect(_nbPour(mem, cle), equals(1),
          reason: 'CONTRE-ÉPREUVE : la réinjection par `enregistrerPronostics'
              'Batch` (garde l.3913) n\'ajoute pas une seconde observation');

      // ── (d) RÉSOLUTION, PUIS NOUVELLE SOLLICITATION DE RÉSOLUTION ──────
      await mem.enregistrerResultat(
          courseKey: cle, arriveeReelle: const <int>[1, 2, 3, 4, 5]);
      // ignore: avoid_print
      print('Y.2 (d1) après résolution : n=${_nbPour(mem, cle)} '
          'vues=${_vuesPour(mem, cle)}');
      expect(_nbPour(mem, cle), equals(1),
          reason: 'CONTRE-ÉPREUVE : `enregistrerResultat` actualise la fiche '
              'existante (`indexWhere`) sans en créer une seconde');
      expect(mem.pronostics.firstWhere(
              (IaPronostic p) => p.courseKey == cle).resultatsReels,
          isTrue,
          reason: 'la fiche a bien été RÉSOLUE (mise à jour en place)');

      // Nouvelle sollicitation de la résolution, avec la MÊME arrivée.
      await mem.enregistrerResultat(
          courseKey: cle, arriveeReelle: const <int>[1, 2, 3, 4, 5]);
      await mem.enregistrerResultat(
          courseKey: cle, arriveeReelle: const <int>[1, 2, 3, 4, 5]);
      // ignore: avoid_print
      print('Y.2 (d2) après 3 résolutions de la même clé : '
          'n=${_nbPour(mem, cle)} total=${mem.pronostics.length}');
      expect(_nbPour(mem, cle), equals(1),
          reason: 'CONTRE-ÉPREUVE : 3 résolutions successives de la même '
              'identité ne créent AUCUNE observation supplémentaire');
      expect(mem.pronostics.length, equals(1));

      // ── Le compte des pronostics RÉSOLUS (grandeur d'apprentissage) ─────
      final int resolus = mem.pronosticsAvecResultat
          .where((IaPronostic p) => p.courseKey == cle)
          .length;
      // ignore: avoid_print
      print('Y.2 observations d\'APPRENTISSAGE pour cette course = $resolus');
      expect(resolus, equals(1),
          reason: 'DÉMONTRÉ : une seule observation d\'apprentissage pour '
              'cette course, après analyse + actualisation + réinjection + '
              'résolutions répétées');
    });

    // ─────────────────────────────────────────────────────────────────────
    //  Y.3 — TÉMOIN DE NON-SUR-REJET : une AUTRE course est bien acceptée.
    // ─────────────────────────────────────────────────────────────────────
    test('Y.3 TÉMOIN : la protection anti-doublon ne rejette pas une AUTRE '
        'course', () async {
      await _semer(<IaPronostic>[]);
      final IaMemoryService mem = IaMemoryService.instance;
      final DateTime jour = DateTime.now();
      final String cleA = _cle(5, jour);
      final String cleB = _cle(10, jour);

      await _analyserInitialement(mem, cleA, 5, jour: jour);
      await _analyserInitialement(mem, cleA, 5, jour: jour); // doublon rejeté
      // ignore: avoid_print
      print('Y.3 après A (2 soumissions) : nA=${_nbPour(mem, cleA)} '
          'total=${mem.pronostics.length}');

      await _analyserInitialement(mem, cleB, 10, jour: jour);
      // ignore: avoid_print
      print('Y.3 après B : nA=${_nbPour(mem, cleA)} '
          'nB=${_nbPour(mem, cleB)} total=${mem.pronostics.length} '
          'cles=${mem.pronostics.map((IaPronostic p) => p.courseKey).toList()}');
      expect(_nbPour(mem, cleB), equals(1),
          reason: 'TÉMOIN ANTI-SUR-REJET : une autre course est ACCEPTÉE — la '
              'garde d\'identité filtre par `courseKey`, elle ne bloque pas '
              'toute nouvelle observation');
      expect(mem.pronostics.length, equals(2),
          reason: 'DÉMONTRÉ : 2 identités distinctes ⇒ 2 observations '
              'exactement');
      expect(mem.pronostics.map((IaPronostic p) => p.courseKey).toSet(),
          equals(<String>{cleA, cleB}),
          reason: 'les deux clés sont distinctes et présentes');
    });

    // ─────────────────────────────────────────────────────────────────────
    //  Y.4 — RÉINJECTION PAR `analyseJourneeComplete` (chemin `aTraiter`
    //        vide), l'autre chemin existant.
    // ─────────────────────────────────────────────────────────────────────
    test('Y.4 l\'analyse de journée — qui réinjecte — ne crée pas de 2ᵉ '
        'observation pour une course déjà présente', () async {
      await _semer(<IaPronostic>[]);
      final IaMemoryService mem = IaMemoryService.instance;
      final DateTime jour = DateTime.now();
      final String cle = _cle(5, jour);

      await _analyserInitialement(mem, cle, 5, jour: jour);
      await mem.enregistrerResultat(
          courseKey: cle, arriveeReelle: const <int>[1, 2, 3, 4, 5]);
      final int avant = _nbPour(mem, cle);
      final int totalAvant = mem.pronostics.length;

      final List<Uri> urls = <Uri>[];
      final AnalyseJourneeResultat res = await _avecPmuSimule(
          () => mem.analyseJourneeComplete(date: jour),
          urlsVues: urls);
      // ignore: avoid_print
      print('Y.4 requetes=${urls.length} succes=${res.succes} '
          'nouveaux=${res.nbNouveauxResultats} '
          'n=${_nbPour(mem, cle)} total=${mem.pronostics.length}');

      expect(_nbPour(mem, cle), equals(avant),
          reason: 'CONTRE-ÉPREUVE : la passe de journée (chemin de '
              'réinjection `aTraiter` vide) ne duplique pas la fiche');
      expect(mem.pronostics.length, equals(totalAvant),
          reason: 'CONTRE-ÉPREUVE : aucune insertion n\'a eu lieu pendant la '
              'passe de journée');

      // La fiche est toujours UNIQUE et toujours résolue.
      expect(_nbPour(mem, cle), equals(1));
      expect(
          mem.pronostics
              .firstWhere((IaPronostic p) => p.courseKey == cle)
              .resultatsReels,
          isTrue,
          reason: 'la fiche unique reste résolue après la passe');
    });
  });
}

/// Lecture du service (source brute), pour les mesures structurelles de Y.1.
String _lireService() =>
    File('lib/services/ia_memory_service.dart').readAsStringSync();
