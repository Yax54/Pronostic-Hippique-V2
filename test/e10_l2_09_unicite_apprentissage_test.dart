// ═══════════════════════════════════════════════════════════════════════════
//  É10 — OBLIGATION §E n° 5 / E10-L2-09
//
//  « ABSENCE DE DOUBLE APPRENTISSAGE »
//  Énoncé du registre : « aucune contre-épreuve ne compte les écritures
//  d'apprentissage sur un cycle complet ».
//  Obligation résiduelle : « compter les écritures d'apprentissage d'un cycle et
//  exiger l'unicité ».
//
//  ── DÉFAUT DÉCOUVERT ET CORRIGÉ ──────────────────────────────────────────
//
//  La garde structurelle a révélé un SECOND mécanisme d'écriture des 19 poids,
//  hors V6 : le bloc « ★ v9.0 : Ajustement gradient basé sur les stats labels »
//  dans `_mettreAJourPrecisionIA`. Il écrivait directement `divergence`,
//  `terrain`, `progression`, `poidsRel` puis appelait `_poids.normaliser()`.
//  MESURES qui ont établi le diagnostic :
//    • il n'écrivait PAS `_poids.poidsIndices` ⇒ il n'appartenait PAS au TOP3
//      Learning (dont l'unique site d'écriture est
//      `_poids.poidsIndices.mettreAJourDepuisDeltas`) ;
//    • il était ATTEINT EN PRODUCTION : `_mettreAJourPrecisionIA` a
//      `apprendre = true` par défaut et `analyseJourneeComplete` l'appelle
//      sans `apprendre: false` (l.6419) ;
//    • son propre commentaire le nommait « Ajustement gradient ».
//  DÉCISION UTILISATEUR VALIDÉE : « l'ajustement gradient basé sur les
//  statistiques de labels ne relève pas du TOP3 Learning protégé ; il constitue
//  un second mécanisme d'écriture des 19 poids, incompatible avec la décision de
//  conserver V6 comme unique estimateur ». Le bloc a été SUPPRIMÉ, ainsi que la
//  normalisation qui lui était exclusivement associée. Aucun poids n'est
//  réinitialisé ; aucun autre traitement de `_mettreAJourPrecisionIA` n'a été
//  touché.
//
//  ── POURQUOI CE MONTAGE (et pas un montage plus simple) ──────────────────
//
//  MESURÉ : dans `analyseJourneeComplete`, `_mettreAJourPrecisionIA` est
//  atteinte par DEUX chemins seulement :
//    • l.6021 — `apprendre: false` (réinjection historique, `aTraiter` vide) :
//      c'est le seul chemin accessible SANS réseau, et il ne peut RIEN prouver
//      sur le bloc supprimé (celui-ci était sous `if (apprendre)`), ni sur le
//      TOP3 Learning (`if (apprendre && nbTotal >= 3)`), ni sur les seuils
//      (`if (apprendre) _seuils.ajusterSeuil(...)`) ;
//    • l.6419 — `apprendre: true` (défaut), gardé par
//      `nouveauxResolusParPasse.isNotEmpty`, lui-même alimenté UNIQUEMENT à
//      l.6317 par la récupération PMU réelle.
//  Les contre-épreuves de W.2 à W.5 exigent donc d'atteindre réellement le
//  second chemin. Le montage reprend CELUI DU CHEMIN B de
//  `test/audit/double_apprentissage_chemins_test.dart` : `http.runWithClient` +
//  `MockClient` servent un Quinté ORDRE, `analyseJourneeComplete(date:)` résout
//  les courses, `nbNouveauxResultats > 0`, la branche d'apprentissage est prise.
//  AUCUN point d'injection n'est créé ; `analyseJourneeComplete()` n'est pas
//  modifié ; le réseau réel n'est jamais touché.
//
//  ── LES SIX PREUVES EXIGÉES PAR LA DÉCISION ──────────────────────────────
//
//   W.1  V6 est l'unique mécanisme d'apprentissage des 19 poids (structurel :
//        un seul site d'écriture, `_ecrirePoidsDepuisMap`, atteint une fois).
//   W.2  La mise à jour des statistiques de labels NE MODIFIE PLUS les 19
//        poids — mesuré sur un cycle réel, avec contre-factuel : les labels
//        sont FIABLES et mappés sur un critère (donc l'ancien bloc aurait
//        écrit), et pourtant l'écart des 19 poids est nul.
//   W.3  La cadence hebdomadaire ne peut plus être contournée : cadence
//        fermée + `apprendre: true` + labels fiables ⇒ aucune écriture.
//   W.4  Le TOP3 Learning conserve son fonctionnement propre (`poidsIndices`).
//   W.5  Les statistiques de précision continuent d'être actualisées.
//   W.6  Les contraintes et pondérations projetées restent respectées
//        (Σ bruts = 1,26, Σ projetés = 1,00, bornes individuelles).
//
//  Aucune formule, aucun critère, aucun seuil n'est modifié par ce fichier.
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

/// `courseKey` au format de production : `R{nRéunion}C{nCourse}_JJMMAAAA`.
String _cleCourse(int numC, DateTime jour) => 'R1C${numC}_${_fmt(jour)}';

// ─────────────────────────── Scores de critères ─────────────────────────────
//
//  DISCRIMINANTS par partant pour que V6 ait de quoi estimer (W.6), ET
//  porteurs des TROIS seuils de labels spéciaux que l'ancien bloc consommait :
//      divergence ≥ 80 → « ⚡ Coup préparé possible »
//      terrain    ≥ 75 → « 🌿 Bon terrain »
//      progression≥ 72 → « 📈 Progression »
//  Ces seuils sont ceux de `_mettreAJourPrecisionIA` (l.7373-7375), INCHANGÉS.
ScoresCriteres _scoresJour(int graine) => ScoresCriteres(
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
      terrain: 80.0, // ≥ 75
      divergence: 85.0, // ≥ 80
      poidsRel: 55.0,
      progression: 78.0, // ≥ 72
      mouvCote: 56.0,
      placeDepart: 57.0,
    );


// ─────────────────────────── Graine de l'état mémoire ───────────────────────
//
//  Poids NON triviaux : `divergence`, `terrain`, `progression`, `poidsRel` et
//  `forme` diffèrent des valeurs d'usine, pour qu'un retour accidentel à
//  `IaPoidsAdaptatifs.defaut()` soit détecté. `nbMisesAJour` vaut 0 : toute
//  incrémentation est donc imputable au cycle mesuré, sans ambiguïté.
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
      'repos': 0.03,
      'hippo': 0.04,
      'entraineur': 0.04,
      'elo': 0.05,
      'terrain': 0.0503,
      'divergence': 0.0407,
      'poidsRel': 0.0299,
      'progression': 0.0301,
      'mouvCote': 0.06,
      'placeDepart': 0.03,
      'nbMisesAJour': 0,
      'calibrationScore': 50.0,
      'poidsParDiscipline': <String, dynamic>{},
      'nbJourneesAtypiquesParMois': <String, int>{},
      'poidsIndices': <String, dynamic>{'pc': 0.40, 'pco': 0.35, 'pr': 0.25},
      'correlations': <String, double>{},
    };

// ─────────────────────────── Fixtures de pronostics ─────────────────────────

/// Pronostic RÉSOLU d'historique : constitue le corpus V6 (nécessaire au
/// témoin « V6 peut apprendre ») et le corpus de calibration.
///
/// `varianceScores` DISTINCTE par course : sans cela `_median` égale toutes les
/// valeurs, `hautConfiance` est vide et `_mettreAJourCalibration` sort par
/// l.5625 sans rien faire.
/// ★ LOT 22/12/2026 — `signalFavorable` (arbitrage du 22/12/2026).
///   Le montage historique attribue `_scoresJour(n)` au partant n° n : la
///   hiérarchie des critères CROÎT avec le numéro, alors que le gagnant
///   officiel est toujours le n° 1. Sur les 19 critères, les notes du gagnant
///   sont donc les PLUS FAIBLES de la course, et sur les 12 critères
///   « variables » le corpus est de surcroît exactement colinéaire (mesuré :
///   « [IA Corrélation] 78 paires corrélées : 1.0 »). Le gradient V6 est
///   alors structurellement non positif : la porte de publication
///   (`res.theta.every((v) => v <= 0.0)`, ia_memory_service.dart) refuse —
///   légitimement — de publier, et W.3 mesurait `estimationsV6=0`,
///   `nbMisesAJour=0`, `derniereReestimation=null`.
///   `signalFavorable: true` attribue `_scoresJour(7 - n)` : mêmes valeurs,
///   attribution INVERSÉE, donc le gagnant officiel n° 1 est le MIEUX noté.
///   Les trois seuils de labels (terrain 80, divergence 85, progression 78)
///   sont des valeurs FIXES, indépendantes de la graine : les labels spéciaux
///   restent portés à l'identique. Aucune formule de production n'est touchée.
IaPronostic _pronosticHist(int i, DateTime base,
    {bool signalFavorable = false}) {
  final DateTime jour = base.add(Duration(days: i));
  return IaPronostic(
    courseKey: _cleCourse(100 + i, jour),
    nomCourse: 'PRIX HIST $i',
    hippodrome: 'VINCENNES',
    discipline: 'Trot Attelé',
    datePronostic: jour,
    scoresIA: <String, double>{
      for (int n = 1; n <= 6; n++) '$n': 100.0 - 4.0 * n,
    },
    scoresCriteres: <String, ScoresCriteres>{
      for (int n = 1; n <= 6; n++)
        '$n': signalFavorable ? _scoresJour(7 - n) : _scoresJour(n),
    },
    varianceScores: 12.0 + i,
    arriveeReelle: const <int>[1, 2, 3, 4, 5],
    dateResultat: jour.add(const Duration(hours: 2)),
    resultatsReels: true,
    rangFavoriIaDansArrivee: 1,
    nbTop3DansArriveeReelle: 3,
    nbTop5DansArriveeReelle: 5,
    scorePerformance: 50.0,
    diagnosticApprentissage: 'Résultat officiel enregistré',
    confiancePredite: 70.0,
    typePariConseille: 'Simple Gagnant',
    tauxReussiteAuMoment: 50.0,
    precisionIA: 60.0,
    favoriIaNom: 'CHEVAL 1',
    nbInscrits: 12,
    nbPartantsAnalyses: 6,
  );
}

/// Pronostic du jour, SANS résultat : c'est lui qui sera résolu par le PMU
/// simulé. `scoresIA` décroissant de 1 à 12 ⇒ le favori IA est le n° 1, et
/// `scoresCriteres` porte les trois labels spéciaux sur les 12 partants.
IaPronostic _pronosticJour(int numC, DateTime depart,
        {bool signalFavorable = false}) =>
    IaPronostic(
      courseKey: _cleCourse(numC, depart),
      nomCourse: 'PRIX JOUR $numC',
      hippodrome: 'VINCENNES',
      discipline: 'Trot Attelé',
      datePronostic: depart,
      scoresIA: <String, double>{
        for (int n = 1; n <= 12; n++) '$n': 100.0 - 3.0 * n,
      },
      scoresCriteres: <String, ScoresCriteres>{
        for (int n = 1; n <= 12; n++)
          '$n': signalFavorable ? _scoresJour(13 - n) : _scoresJour(n),
      },
      varianceScores: 30.0 + numC,
      resultatsReels: false,
      confiancePredite: 70.0,
      typePariConseille: 'Simple Gagnant',
      tauxReussiteAuMoment: 50.0,
      precisionIA: 60.0,
      favoriIaNom: 'CHEVAL 1',
      nbInscrits: 12,
      nbPartantsAnalyses: 12,
    );

// ─────────────────────────── PMU simulé (chemin B) ──────────────────────────
//
//  Harnais repris À L'IDENTIQUE de `test/audit/double_apprentissage_chemins_test.dart`
//  (chemin B), dont l'efficacité est DÉJÀ MESURÉE (`nbNouveauxResultats > 0`).
//  Le gagnant servi dépend du numéro de course : `1 + (numC % 5)`. En
//  choisissant des `numC` multiples de 5, l'arrivée est TOUJOURS `1-2-3-4-5` :
//  le favori IA (n° 1) est donc 1er, ce qui rend Δ1, Δ2 et Δ3 tous égaux à
//  1,0 et les seuils réellement sollicités.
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

// ─────────────────────────── Montage commun ─────────────────────────────────

/// Sème la mémoire, recharge le service, et VÉRIFIE que la graine est chargée.
///
/// GARDE ANTI-FAUX-NÉGATIF : sans elle, un `_load()` en erreur laisserait une
/// mémoire VIDE, tous les compteurs à 0, et chacune des assertions « rien n'a
/// bougé » réussirait sans rien prouver.
Future<void> _semer(
  List<IaPronostic> pronostics, {
  DateTime? derniereReestimationV6,
}) async {
  final Map<String, Object> seed = <String, Object>{
    'ia_precision_migrated_v3': true, // évite le recalcul + _save() au _load()
    'ia_poids_v3': json.encode(_poidsSeed()),
    'ia_seuils_v1': json.encode(<String, dynamic>{}), // seuils par défaut
    'ia_precision_v2': json.encode(<String, dynamic>{}),
    'ia_stats_labels_v1': json.encode(<String, dynamic>{}),
    'ia_stats_types_v1': <String>[],
    'ia_journal_v2': <String>[],
    'ia_pronostics_v2':
        pronostics.map((IaPronostic p) => json.encode(p.toJson())).toList(),
  };
  if (derniereReestimationV6 != null) {
    seed['ia_v6_derniere_reestimation_v1'] =
        derniereReestimationV6.toIso8601String();
  }
  SharedPreferences.setMockInitialValues(seed);
  SharedPreferences.resetStatic();
  ArriveeOfficielleService.instance.viderMemoireSeulement();
  await IaMemoryService.instance.recharger();

  final IaMemoryService mem = IaMemoryService.instance;
  expect(mem.poids.nbMisesAJour, 0,
      reason: 'GARDE : la graine des poids doit être chargée (compteur à 0)');
  expect(mem.poids.getPoids('divergence'), closeTo(0.0407, 1e-12),
      reason: 'GARDE : la table de poids NON triviale du disque est chargée, '
          'pas les valeurs d\'usine');
  expect(mem.poids.getPoids('terrain'), closeTo(0.0503, 1e-12));
  expect(mem.poids.getPoids('progression'), closeTo(0.0301, 1e-12));
  expect(mem.poids.getPoids('poidsRel'), closeTo(0.0299, 1e-12));
  expect(mem.poids.forme, closeTo(0.2497, 1e-12));
  expect(mem.pronostics.length, pronostics.length,
      reason: 'GARDE : les ${pronostics.length} pronostics semés doivent être '
          'chargés (obtenu : ${mem.pronostics.length})');
}

/// Les 19 poids lus par `getPoids`, dans l'ordre canonique.
Map<String, double> _poids19() {
  final IaPoidsAdaptatifs p = IaMemoryService.instance.poids;
  return <String, double>{
    for (final String c in IaPoidsAdaptatifs.kClesOrdonnees) c: p.getPoids(c),
  };
}

double _somme(Map<String, double> m) =>
    m.values.fold<double>(0.0, (double a, double b) => a + b);

/// Écart maximal entre deux tables de 19 poids.
double _ecart(Map<String, double> a, Map<String, double> b) {
  expect(a.keys.toSet(), equals(b.keys.toSet()));
  double max = 0.0;
  for (final String k in a.keys) {
    final double d = (a[k]! - b[k]!).abs();
    if (d > max) max = d;
  }
  return max;
}

/// CONTRE-FACTUEL — reproduit EXACTEMENT, en Dart pur, ce que le bloc supprimé
/// aurait écrit à partir des statistiques de labels RÉELLEMENT observées :
///     delta = (scorePerformanceLabel − 40) / 1000
///     divergence  = clamp(divergence  + delta, 0.005, 0.08)
///     terrain     = clamp(terrain     + delta, 0.005, 0.10)
///     progression = clamp(progression + delta, 0.005, 0.08)
///     poidsRel    = clamp(poidsRel    + delta, 0.005, 0.07)
///     puis `_poids.normaliser()` == `IaPoidsAdaptatifs.projeter(...)` + écriture
///
/// Ce n'est PAS une seconde implémentation de production : c'est la mesure de
/// ce que le test AURAIT observé si la suppression n'avait pas eu lieu. Il sert
/// de témoin de NON-VACUITÉ : si l'écart entre l'état mesuré et ce
/// contre-factuel était nul, la contre-épreuve ne prouverait rien.
Map<String, double> _contrefactuelBlocSupprime(
    Map<String, double> avant, List<StatsParLabel> stats) {
  final Map<String, double> w = Map<String, double>.from(avant);
  for (final StatsParLabel s in stats) {
    if (!s.estFiable) continue;
    final String? critere = StatsParLabel.criterePourLabel(s.label);
    if (critere == null) continue;
    final double delta = (s.scorePerformanceLabel - 40.0) / 1000.0;
    switch (critere) {
      case 'divergence':
        w['divergence'] = (w['divergence']! + delta).clamp(0.005, 0.08);
        break;
      case 'terrain':
        w['terrain'] = (w['terrain']! + delta).clamp(0.005, 0.10);
        break;
      case 'progression':
        w['progression'] = (w['progression']! + delta).clamp(0.005, 0.08);
        break;
      case 'poidsRel':
        w['poidsRel'] = (w['poidsRel']! + delta).clamp(0.005, 0.07);
        break;
    }
  }
  return IaPoidsAdaptatifs.projeter(w);
}

// ─────────── Fixtures du montage « V6 » de W.6 (inchangé) ───────────────────

ZtCourse _courseTest(int n) => ZtCourse(
      numCourse: n,
      anchor: 'c$n',
      nom: 'Prix E10-L2-09 $n',
      dateStr: _fmt(DateTime.now()),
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

Future<void> _enregistrerCourseResolue(
  IaMemoryService mem, {
  required int index,
  List<int> arrivee = const <int>[1, 2, 3, 4, 5],
}) async {
  final String cle = 'R${index}C1_${_iso(DateTime.now())}';
  await mem.enregistrerPronostic(
    courseKey: cle,
    course: _courseTest(index),
    partantsClasses: <ZtPartant>[for (int i = 1; i <= 5; i++) _partant(i)],
    scoresCriteresMap: <String, ScoresCriteres>{
      for (int i = 1; i <= 5; i++) '$i': _scoresJour(i),
    },
    confiancePredite: 70.0,
  );
  await mem.enregistrerResultat(courseKey: cle, arriveeReelle: arrivee);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    IaMemoryService.instance.resetPourTest();
  });

  tearDown(() {
    IaMemoryService.instance.resetPourTest();
  });

  group('W — E10-L2-09 : unicité des écritures d\'apprentissage', () {
    test('W.1 UN SEUL site d\'écriture des 19 poids : `_ecrirePoidsDepuisMap`, '
        'atteint une seule fois — et la piste "stats labels" a disparu', () {
      final String svc =
          File('lib/services/ia_memory_service.dart').readAsStringSync();

      // ── ① Un seul site d'écriture en masse des 19 poids ────────────────
      final int ecrire =
          RegExp(r'_ecrirePoidsDepuisMap\(').allMatches(svc).length;
      // ignore: avoid_print
      print('W.1 occurrences _ecrirePoidsDepuisMap( = $ecrire '
          '(1 declaration + 1 appel V6)');
      expect(ecrire, equals(2),
          reason: 'mesuré : 1 déclaration + 1 seul appel (le pipeline V6). '
              'Un second mécanisme d\'apprentissage ajouterait un appel');

      // ── ② Aucune écriture directe résiduelle d'un poids des 19 ──────────
      final List<String> sansCommentaires = svc
          .split('\n')
          .where((String l) => !l.trimLeft().startsWith('//'))
          .toList();
      final String code = sansCommentaires.join('\n');
      const List<String> cles = <String>[
        'forme', 'gains', 'record', 'cote', 'constance', 'victoires',
        'discipline', 'distSpec', 'jockey', 'repos', 'hippo', 'entraineur',
        'elo', 'terrain', 'divergence', 'poidsRel', 'progression',
        'mouvCote', 'placeDepart',
      ];
      int affectations = 0;
      for (final String c in cles) {
        affectations += RegExp('_poids\\.$c\\s*=').allMatches(code).length;
      }
      // ignore: avoid_print
      print('W.1 affectations directes _poids.<critere> = $affectations '
          '(attendu : 19, celles du seul corps _ecrirePoidsDepuisMap)');
      expect(affectations, equals(19),
          reason: 'les SEULES affectations directes des 19 poids sont celles '
              'de `_ecrirePoidsDepuisMap` (chemin V6). Mesuré : $affectations');

      // ── ③ Le bloc "stats labels" n'existe PLUS ─────────────────────────
      expect(code.contains('Ajustement gradient'), isFalse,
          reason: 'le bloc « Ajustement gradient basé sur les stats labels » '
              'est supprimé (E10-L2-09)');
      expect(code.contains('scorePerformanceLabel'), isFalse,
          reason: 'plus aucun consommateur de `scorePerformanceLabel` dans le '
              'service : c\'était le seul');
      expect(code.contains('criterePourLabel'), isFalse,
          reason: 'plus aucun consommateur de `criterePourLabel` dans le '
              'service : c\'était le seul');
      expect(RegExp(r'\.clamp\(0\.005, 0\.(10|08|07)\)').allMatches(svc).length,
          0,
          reason: 'les 4 bornes de la piste stats-label sont supprimées');
      expect(RegExp(r'_poids\.normaliser\(\);').allMatches(svc).length, 0,
          reason: 'la normalisation exclusivement associée à ces écritures '
              'est supprimée');

      // ── ④ Témoin de non-vacuité : le service est bien lu ────────────────
      expect(svc.length, greaterThan(200000),
          reason: 'mesure=${svc.length} caractères');
    });

    // ─────────────────────────────────────────────────────────────────────
    //  W.2 — LE CŒUR DE LA DÉCISION.
    //
    //  Montage : chemin B réel (réseau simulé) ⇒ `_mettreAJourPrecisionIA`
    //  atteinte avec `apprendre = true`, cadence V6 FERMÉE (donc V6 n'écrit
    //  rien). Les labels produits sont FIABLES et mappés sur un critère :
    //  l'ancien bloc AURAIT écrit. Mesure : écart nul des 19 poids.
    // ─────────────────────────────────────────────────────────────────────
    test('W.2 la mise à jour des statistiques de labels NE MODIFIE PLUS les 19 '
        'poids — mesuré sur un cycle réel, avec contre-factuel', () async {
      final DateTime j1 = DateTime.now().subtract(const Duration(days: 1));
      final DateTime depart = DateTime(j1.year, j1.month, j1.day, 14, 15);
      final DateTime baseHist =
          DateTime.now().subtract(const Duration(days: 200));
      final IaMemoryService mem = IaMemoryService.instance;

      await _semer(
        <IaPronostic>[
          for (int i = 0; i < 12; i++) _pronosticHist(i, baseHist),
          // numC multiples de 5 ⇒ PMU simulé : gagnant 1, arrivée 1-2-3-4-5
          for (final int numC in <int>[5, 10, 15]) _pronosticJour(numC, depart),
        ],
        derniereReestimationV6: DateTime.now(), // cadence FERMÉE
      );

      // ── Témoins de départ ────────────────────────────────────────────────
      expect(mem.reestimationV6Due, isFalse,
          reason: 'TÉMOIN : la cadence hebdomadaire est FERMÉE ⇒ V6 n\'écrira '
              'rien. C\'est la condition pour que « les poids n\'ont pas '
              'bougé » désigne bien le bloc supprimé et non V6');
      expect(mem.pronosticsAvecResultat.length, 12,
          reason: 'TÉMOIN : 12 résolus d\'historique avant le cycle');
      expect(mem.statsParLabel, isEmpty,
          reason: 'TÉMOIN : aucune statistique de label avant le cycle');
      expect(mem.precisionParType, isEmpty,
          reason: 'TÉMOIN : aucune statistique de précision avant le cycle');

      final Map<String, double> avant = _poids19();
      final int nbMisesAvant = mem.poids.nbMisesAJour;
      final List<Uri> urls = <Uri>[];

      // ── LE CYCLE RÉEL (chemin B) ─────────────────────────────────────────
      final AnalyseJourneeResultat res = await _avecPmuSimule(
        () => mem.analyseJourneeComplete(date: depart),
        urlsVues: urls,
      );

      final Map<String, double> apres = _poids19();
      final int nbMisesApres = mem.poids.nbMisesAJour;

      // ── TÉMOINS : le chemin concerné est EFFECTIVEMENT exécuté ───────────
      // ignore: avoid_print
      print('W.2 nouveaux=${res.nbNouveauxResultats} '
          'requetes=${urls.length} '
          'pronosResolus=${mem.pronosticsAvecResultat.length} '
          'labels=${mem.statsParLabel.length} '
          'types=${mem.precisionParType.map((StatsPrecisionParType s) => s.typePari).toList()} '
          'nbMisesAJour=$nbMisesAvant->$nbMisesApres');
      expect(urls, isNotEmpty,
          reason: 'TÉMOIN : la production a réellement interrogé le PMU simulé');
      expect(res.succes, isTrue, reason: 'TÉMOIN : l\'analyse aboutit');
      expect(res.nbNouveauxResultats, 3,
          reason: 'TÉMOIN DÉCISIF : les 3 courses du jour sont résolues dans '
              'CETTE passe ⇒ `nouveauxResolusParPasse` est non vide ⇒ '
              '`_mettreAJourPrecisionIA(..., apprendre: true)` (l.6419) est '
              'réellement exécutée');
      expect(mem.pronosticsAvecResultat.length, 15,
          reason: 'TÉMOIN : 12 + 3 = 15 pronostics résolus');

      // ── TÉMOIN : les statistiques de labels sont bien alimentées ─────────
      expect(mem.statsParLabel, isNotEmpty,
          reason: 'TÉMOIN : `_statsLabels` est alimenté — la suppression n\'a '
              'pas touché l\'enregistrement statistique');
      expect(mem.precisionParType, isNotEmpty,
          reason: 'TÉMOIN : `_precisionParType` est alimenté');

      // ── TÉMOIN ANTI-VACUITÉ : l'ancien bloc AURAIT écrit ─────────────────
      final List<StatsParLabel> fiables = mem.statsParLabel
          .where((StatsParLabel s) =>
              s.estFiable && StatsParLabel.criterePourLabel(s.label) != null)
          .toList();
      // ignore: avoid_print
      print('W.2 labels fiables mappes = '
          '${fiables.map((StatsParLabel s) => '${s.label} '
              '${StatsParLabel.criterePourLabel(s.label)} '
              'nb=${s.nbTotal} perf=${s.scorePerformanceLabel.toStringAsFixed(4)}').toList()}');
      expect(fiables, isNotEmpty,
          reason: 'TÉMOIN ANTI-VACUITÉ : sans label FIABLE (`estFiable` = '
              'nbTotal ≥ 5) ET mappé sur un critère, l\'ancien bloc aurait '
              'ignoré toutes les statistiques et ce test ne prouverait rien');
      final Set<String?> criteresAtteints = fiables
          .map((StatsParLabel s) => StatsParLabel.criterePourLabel(s.label))
          .toSet();
      // ★ MESURE, PAS CONVENANCE — E10-L2-09 : la branche `progression` de
      //   l'ancien bloc était INATTEIGNABLE. `StatsParLabel.criterePourLabel`
      //   (models l.2298) teste `label.contains('progression')` en MINUSCULE,
      //   alors que le label de production est « 📈 Progression » (MAJUSCULE).
      //   Le mapping rend donc `null` et l'ancien bloc ignorait ce label.
      //   Le bloc supprimé n'écrivait, dans les faits, que DEUX critères :
      //   `divergence` et `terrain`. L'attente est alignée sur cette mesure.
      expect(criteresAtteints, equals(<String>{'divergence', 'terrain'}),
          reason: 'TÉMOIN : les DEUX critères que l\'ancien bloc savait '
              'réellement écrire depuis un label sont atteints (la 3ᵉ '
              'branche, `progression`, est inatteignable en production : '
              '`criterePourLabel` compare en minuscule un label capitalisé). '
              'Mesuré : $criteresAtteints');
      expect(
          mem.statsParLabel
              .any((StatsParLabel s) => s.label.contains('Progression')),
          isTrue,
          reason: 'TÉMOIN de la cause : le label « 📈 Progression » EST produit '
              'par la production, mais `criterePourLabel` le rejette (casse)');

      // ── LA CONTRE-ÉPREUVE ────────────────────────────────────────────────
      final double ecart = _ecart(avant, apres);
      // ignore: avoid_print
      print('W.2 ecart maximal des 19 poids = $ecart '
          '(divergence ${avant['divergence']} -> ${apres['divergence']}, '
          'terrain ${avant['terrain']} -> ${apres['terrain']}, '
          'progression ${avant['progression']} -> ${apres['progression']}, '
          'poidsRel ${avant['poidsRel']} -> ${apres['poidsRel']})');
      expect(ecart, equals(0.0),
          reason: 'CONTRE-ÉPREUVE : les 19 poids doivent être IDENTIQUES. '
              'Un écart non nul signalerait un second mécanisme d\'écriture '
              'encore actif. Écart mesuré = $ecart');

      // ── TÉMOIN : aucune estimation V6 n\'a eu lieu non plus ──────────────
      expect(nbMisesApres, equals(nbMisesAvant),
          reason: 'TÉMOIN : `nbMisesAJour` n\'a pas bougé ⇒ V6 n\'a pas '
              'estimé (cadence fermée) ⇒ l\'écart nul porte bien sur le bloc '
              'supprimé');
      expect(mem.reestimationV6Due, isFalse,
          reason: 'TÉMOIN : la cadence est toujours fermée');
      expect(mem.journal.where((JournalEntree e) => e.methode == 'v6').length, 0,
          reason: 'TÉMOIN : aucune entrée de journal V6');

      // ── CONTRE-FACTUEL : ce que l'ancien bloc aurait produit ─────────────
      final Map<String, double> ref = _contrefactuelBlocSupprime(avant, fiables);
      final double ecartRef = _ecart(avant, ref);
      // ignore: avoid_print
      print('W.2 contrefactuel (bloc supprime) : ecart = $ecartRef '
          '(divergence -> ${ref['divergence']}, terrain -> ${ref['terrain']}, '
          'progression -> ${ref['progression']})');
      expect(ecartRef, greaterThan(1e-6),
          reason: 'NON-VACUITÉ : l\'ancien bloc aurait RÉELLEMENT modifié les '
              'poids (écart $ecartRef). Le test avait donc la capacité de '
              'détecter une régression');
    });

    // ─────────────────────────────────────────────────────────────────────
    //  W.3 — LA CADENCE NE PEUT PLUS ÊTRE CONTOURNÉE.
    //
    //  L'ancien bloc n'était soumis à AUCUNE cadence : il écrivait à chaque
    //  `analyseJourneeComplete`. Preuve en deux passes :
    //    • passe 1 : cadence DUE ⇒ exactement UNE estimation V6 ;
    //    • passe 2 : cadence FERMÉE + `apprendre: true` + labels fiables
    //      ⇒ aucune écriture des 19 poids, alors que les statistiques, elles,
    //      continuent d'être actualisées.
    // ─────────────────────────────────────────────────────────────────────
    test('W.3 la cadence hebdomadaire ne peut plus être contournée', () async {
      final DateTime j1 = DateTime.now().subtract(const Duration(days: 1));
      final DateTime depart1 = DateTime(j1.year, j1.month, j1.day, 14, 15);
      final DateTime j2 = DateTime.now().subtract(const Duration(days: 2));
      final DateTime depart2 = DateTime(j2.year, j2.month, j2.day, 14, 15);
      final DateTime baseHist =
          DateTime.now().subtract(const Duration(days: 200));
      final IaMemoryService mem = IaMemoryService.instance;

      // ★ LOT 22/12/2026 — SIGNAL FAVORABLE exigé par l'objectif de W.3 :
      //   la porte de publication V6 refuse — légitimement — un vecteur θ nul
      //   ou non positif. Sur le montage historique (`_scoresJour(n)` pour le
      //   partant n° n) le gagnant officiel n° 1 est le MOINS bien noté et le
      //   corpus est exactement colinéaire : la publication était refusée et
      //   W.3 mesurait `estimationsV6=0`, `nbMisesAJour=0`,
      //   `derniereReestimation=null` (mesuré le 22/12/2026).
      //   `signalFavorable: true` (⇒ `_scoresJour(k - n)`) conserve les MÊMES
      //   valeurs et les MÊMES seuils de labels, en inversant l'attribution :
      //   le gagnant n° 1 devient le mieux noté. Les autres tests partageant
      //   ces fonctions de préparation (W.2, W.4, W.5) gardent le montage
      //   d'origine, inchangé.
      await _semer(<IaPronostic>[
        for (int i = 0; i < 12; i++)
          _pronosticHist(i, baseHist, signalFavorable: true),
        // 8 courses du jour, numC multiples de 5 ⇒ arrivée 1-2-3-4-5
        for (final int numC in <int>[5, 10, 15, 20, 25, 30, 35, 40])
          _pronosticJour(numC, depart1, signalFavorable: true),
        // 4 courses de J-2, même règle
        for (final int numC in <int>[5, 10, 15, 20])
          _pronosticJour(numC, depart2, signalFavorable: true),
      ]);
      // Aucune clé de cadence semée ⇒ `_derniereReestimationV6` est null
      expect(mem.reestimationV6Due, isTrue,
          reason: 'TÉMOIN : la cadence est DUE au départ');
      expect(mem.derniereReestimationV6, isNull);

      // ── PASSE 1 : 8 courses ⇒ UNE SEULE estimation V6 ────────────────────
      final List<Uri> urls1 = <Uri>[];
      final AnalyseJourneeResultat r1 = await _avecPmuSimule(
        () => mem.analyseJourneeComplete(date: depart1),
        urlsVues: urls1,
      );
      final int estimations1 =
          mem.journal.where((JournalEntree e) => e.methode == 'v6').length;
      final Map<String, double> apresPasse1 = _poids19();
      // ignore: avoid_print
      print('W.3 passe 1 : nouveaux=${r1.nbNouveauxResultats} '
          'requetes=${urls1.length} estimationsV6=$estimations1 '
          'nbMisesAJour=${mem.poids.nbMisesAJour} '
          'derniereReestimation=${mem.derniereReestimationV6}');
      expect(r1.nbNouveauxResultats, 8,
          reason: 'TÉMOIN : les 8 courses de J-1 sont résolues');
      expect(estimations1, equals(1),
          reason: 'la cadence hebdomadaire autorise UNE seule estimation V6');
      expect(mem.poids.nbMisesAJour, equals(1),
          reason: 'le compteur d\'apprentissage suit exactement la cadence');
      expect(mem.derniereReestimationV6, isNotNull,
          reason: 'TÉMOIN : la cadence a été ARMÉE par l\'estimation');
      expect(mem.reestimationV6Due, isFalse,
          reason: 'TÉMOIN : la cadence est désormais FERMÉE');

      // ── PASSE 2 : cadence fermée ⇒ AUCUNE écriture des 19 poids ──────────
      final int nbTotalLabels1 =
          mem.statsParLabel.fold<int>(0, (int a, StatsParLabel s) => a + s.nbTotal);
      final List<Uri> urls2 = <Uri>[];
      final AnalyseJourneeResultat r2 = await _avecPmuSimule(
        () => mem.analyseJourneeComplete(date: depart2),
        urlsVues: urls2,
      );
      final int estimations2 =
          mem.journal.where((JournalEntree e) => e.methode == 'v6').length;
      final double ecartPasse2 = _ecart(apresPasse1, _poids19());
      final int nbTotalLabels2 =
          mem.statsParLabel.fold<int>(0, (int a, StatsParLabel s) => a + s.nbTotal);
      // ignore: avoid_print
      print('W.3 passe 2 : nouveaux=${r2.nbNouveauxResultats} '
          'requetes=${urls2.length} estimationsV6=$estimations2 '
          'nbMisesAJour=${mem.poids.nbMisesAJour} '
          'ecart des 19 poids=$ecartPasse2 '
          'nbTotalLabels $nbTotalLabels1 -> $nbTotalLabels2');
      expect(r2.nbNouveauxResultats, 4,
          reason: 'TÉMOIN DÉCISIF : 4 nouvelles courses ⇒ '
              '`_mettreAJourPrecisionIA(apprendre: true)` est réexécutée');
      expect(urls2, isNotEmpty, reason: 'TÉMOIN : PMU simulé interrogé');
      expect(estimations2, equals(1),
          reason: 'CONTRE-ÉPREUVE : aucune estimation V6 supplémentaire');
      expect(mem.poids.nbMisesAJour, equals(1),
          reason: 'CONTRE-ÉPREUVE : `nbMisesAJour` reste à 1');
      expect(ecartPasse2, equals(0.0),
          reason: 'CONTRE-ÉPREUVE : la cadence fermée ne peut plus être '
              'contournée — les 19 poids sont IDENTIQUES après la passe 2. '
              'Écart mesuré = $ecartPasse2');
      // ... et pourtant le travail statistique, lui, a bien eu lieu.
      expect(nbTotalLabels2, greaterThan(nbTotalLabels1),
          reason: 'TÉMOIN : `_statsLabels` a continué de s\'alimenter pendant '
              'la passe 2 — la suppression n\'a rien gelé');
    });

    // ─────────────────────────────────────────────────────────────────────
    //  W.4 — LE TOP3 LEARNING GARDE SON FONCTIONNEMENT PROPRE.
    // ─────────────────────────────────────────────────────────────────────
    test('W.4 le TOP3 Learning garde son fonctionnement propre : '
        '`poidsIndices` est écrit par lui seul', () async {
      // ── ① Structurel : un seul site d'écriture de `poidsIndices` ─────────
      final String svc =
          File('lib/services/ia_memory_service.dart').readAsStringSync();
      final int sites =
          RegExp(r'poidsIndices\.mettreAJourDepuisDeltas\(').allMatches(svc)
              .length;
      // ignore: avoid_print
      print('W.4 sites poidsIndices.mettreAJourDepuisDeltas( = $sites');
      expect(sites, equals(1),
          reason: 'le TOP3 Learning a UN SEUL site d\'écriture, distinct de '
              'celui des 19 poids');

      // ── ② Fonctionnel : `poidsIndices` bouge sur un cycle réel ───────────
      final DateTime j1 = DateTime.now().subtract(const Duration(days: 1));
      final DateTime depart = DateTime(j1.year, j1.month, j1.day, 14, 15);
      final DateTime baseHist =
          DateTime.now().subtract(const Duration(days: 200));
      final IaMemoryService mem = IaMemoryService.instance;

      await _semer(
        <IaPronostic>[
          for (int i = 0; i < 12; i++) _pronosticHist(i, baseHist),
          for (final int numC in <int>[5, 10, 15]) _pronosticJour(numC, depart),
        ],
        derniereReestimationV6: DateTime.now(), // isole le TOP3 Learning
      );

      final Map<String, dynamic> indicesAvant =
          Map<String, dynamic>.from(mem.poidsIndices.toJson());
      // ignore: avoid_print
      print('W.4 poidsIndices avant = $indicesAvant '
          '(resume="${mem.poidsIndices.resume}")');

      final AnalyseJourneeResultat res = await _avecPmuSimule(
          () => mem.analyseJourneeComplete(date: depart));
      expect(res.nbNouveauxResultats, 3,
          reason: 'TÉMOIN : 3 courses résolues ⇒ `nbTotal = 3 ≥ 3` ⇒ le bloc '
              'TOP3 Learning (l.7539) est réellement exécuté');

      final Map<String, dynamic> indicesApres =
          Map<String, dynamic>.from(mem.poidsIndices.toJson());
      // ignore: avoid_print
      print('W.4 poidsIndices apres = $indicesApres '
          '(resume="${mem.poidsIndices.resume}")');

      // ⚠️ `resume` arrondit à 0 décimale : il est INSENSIBLE à un mouvement de
      //    0,0013. La mesure porte donc sur les VALEURS, pas sur l'affichage.
      final double dCriteres = ((indicesApres['pc']! as num).toDouble() -
              (indicesAvant['pc']! as num).toDouble())
          .abs();
      final double dConfiance = ((indicesApres['pco']! as num).toDouble() -
              (indicesAvant['pco']! as num).toDouble())
          .abs();
      final double dReussite = ((indicesApres['pr']! as num).toDouble() -
              (indicesAvant['pr']! as num).toDouble())
          .abs();
      // ignore: avoid_print
      print('W.4 mouvements : criteres=$dCriteres confiance=$dConfiance '
          'reussite=$dReussite');
      expect(dCriteres, greaterThan(1e-4),
          reason: 'CONTRE-ÉPREUVE : Δ1 (critères) doit bouger — le TOP3 '
              'Learning reste ACTIF');
      expect(dConfiance, greaterThan(1e-4),
          reason: 'CONTRE-ÉPREUVE : Δ2 (confiance) doit bouger');
      expect(dReussite, greaterThan(1e-4),
          reason: 'CONTRE-ÉPREUVE : Δ3 (réussite) doit bouger');

      // ── Témoins de contrat : somme 1 et bornes [0,15 ; 0,55] ─────────────
      final double sommeIndices = (indicesApres['pc']! as num).toDouble() +
          (indicesApres['pco']! as num).toDouble() +
          (indicesApres['pr']! as num).toDouble();
      // ignore: avoid_print
      print('W.4 somme des 3 indices = $sommeIndices');
      expect(sommeIndices, closeTo(1.0, 1e-12),
          reason: 'la somme des trois indices reste 1,0');
      for (final String k in <String>['pc', 'pco', 'pr']) {
        expect((indicesApres[k]! as num).toDouble(),
            inInclusiveRange(0.15 - 1e-12, 0.55 + 1e-12),
            reason: 'l\'indice `$k` reste dans ses bornes [0,15 ; 0,55]');
      }

      // ── Témoin : la précision reste dans l'échelle 0-100 ─────────────────
      final double prec = mem.poidsIndices.calculerPrecision(
          scoreCriteres: 80.0, confianceIA: 70.0, tauxReussite: 40.0);
      // ignore: avoid_print
      print('W.4 calculerPrecision(80,70,40) = $prec');
      expect(prec, inInclusiveRange(0.0, 100.0));
    });

    // ─────────────────────────────────────────────────────────────────────
    //  W.5 — LES STATISTIQUES DE PRÉCISION CONTINUENT D'ÊTRE ACTUALISÉES.
    // ─────────────────────────────────────────────────────────────────────
    test('W.5 les statistiques de précision continuent d\'être actualisées',
        () async {
      final DateTime j1 = DateTime.now().subtract(const Duration(days: 1));
      final DateTime depart = DateTime(j1.year, j1.month, j1.day, 14, 15);
      final DateTime baseHist =
          DateTime.now().subtract(const Duration(days: 200));
      final IaMemoryService mem = IaMemoryService.instance;

      await _semer(
        <IaPronostic>[
          for (int i = 0; i < 12; i++) _pronosticHist(i, baseHist),
          for (final int numC in <int>[5, 10, 15]) _pronosticJour(numC, depart),
        ],
        derniereReestimationV6: DateTime.now(),
      );
      expect(mem.precisionParType, isEmpty,
          reason: 'TÉMOIN : aucune statistique de précision au départ');

      final double seuilAvant = mem.seuilsConfiance.seuilSimpleGagnant;
      final AnalyseJourneeResultat res = await _avecPmuSimule(
          () => mem.analyseJourneeComplete(date: depart));
      expect(res.nbNouveauxResultats, 3,
          reason: 'TÉMOIN : le chemin `apprendre: true` est réellement pris');

      // ── 1. Compteurs par type de pari ────────────────────────────────────
      final List<StatsPrecisionParType> sg = mem.precisionParType
          .where((StatsPrecisionParType s) => s.typePari == 'Simple Gagnant')
          .toList();
      // ignore: avoid_print
      print('W.5 Simple Gagnant : '
          '${sg.isEmpty ? 'ABSENT' : 'nbTotal=${sg.first.nbTotal} '
              'nbBons=${sg.first.nbBons} nbTotalAll=${sg.first.nbTotalAll} '
              'hist=${sg.first.historiqueComplet}'}');
      expect(sg, hasLength(1),
          reason: 'CONTRE-ÉPREUVE : `_precisionParType` doit être alimenté — '
              'la suppression n\'a touché aucune statistique');
      final StatsPrecisionParType stat = sg.first;
      expect(stat.nbTotal, equals(3),
          reason: 'les 3 courses du jour entrent dans la fenêtre 60 j');
      expect(stat.nbBons, equals(3),
          reason: 'le favori IA est 1er dans les trois courses ⇒ 3 bons '
              'conseils « Simple Gagnant » (rang == 1)');
      expect(stat.nbTotalAll, equals(3),
          reason: 'les compteurs permanents suivent');
      expect(stat.tauxReussite, closeTo(100.0, 1e-12));
      expect(stat.historiqueComplet, hasLength(1),
          reason: 'une entrée journalière pour la date analysée');
      expect(stat.historiqueComplet.first['d'], equals(_iso(depart)),
          reason: 'la date de l\'entrée est celle de la journée analysée');

      // ── 2. Seuils de confiance (étape 2, non touchée) ─────────────────────
      final double seuilApres = mem.seuilsConfiance.seuilSimpleGagnant;
      // ignore: avoid_print
      print('W.5 seuilSimpleGagnant $seuilAvant -> $seuilApres '
          '(cible 30 %, taux 100 %, lr 0,015 ⇒ Δ = -1,05)');
      expect(seuilApres, lessThan(seuilAvant),
          reason: 'CONTRE-ÉPREUVE : taux 100 % > cible 30 % ⇒ le seuil BAISSE '
              '— l\'étape 2 continue de fonctionner');
      expect(seuilApres, inInclusiveRange(65.0, 92.0),
          reason: 'les bornes du seuil Simple Gagnant sont respectées');

      // ── 3. Statistiques par label ────────────────────────────────────────
      // ignore: avoid_print
      print('W.5 statsParLabel = '
          '${mem.statsParLabel.map((StatsParLabel s) => '${s.label} '
              '(nb=${s.nbTotal})').toList()}');
      expect(mem.statsParLabel, isNotEmpty,
          reason: 'les `_statsLabels` restent alimentées (donnée statistique)');
      final StatsParLabel coup = mem.statsParLabel
          .firstWhere((StatsParLabel s) => s.label.contains('Coup préparé'),
              orElse: () => StatsParLabel(label: 'ABSENT'));
      expect(coup.label, isNot(equals('ABSENT')),
          reason: 'le label « ⚡ Coup préparé possible » (divergence ≥ 80) est '
              'produit : 3 courses × 12 partants');
      expect(coup.nbTotal, equals(21),
          reason: '21 attributions = 3 courses × 7 chevaux labellisés. '
              'ARITHMÉTIQUE MESURÉE : `_labelPourRangScore` (l.6837) ne rend un '
              'label que pour les rangs 1,2,3,4,5,11,12 sur 12 partants '
              '(rangs 6→10 ⇒ `\'\'` ⇒ l.7368 `continue` AVANT les labels '
              'spéciaux). 3 × 7 = 21, et non 3 × 12 = 36.');

      // ── 4. Persistance effective des deux blocs statistiques ─────────────
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('ia_precision_v2'), isNotNull,
          reason: 'TÉMOIN : `_precisionParType` est persisté');
      expect(prefs.getString('ia_stats_labels_v1'), isNotNull,
          reason: 'TÉMOIN : `_statsLabels` est persisté');
      final String lab = prefs.getString('ia_stats_labels_v1') ?? '';
      expect(lab.contains('Coup préparé'), isTrue,
          reason: 'TÉMOIN : le label est bien écrit sur le disque');
    });

    // ─────────────────────────────────────────────────────────────────────
    //  W.6 — CONTRAINTES ET PROJECTION (montage « V6 » d'origine, inchangé).
    // ─────────────────────────────────────────────────────────────────────
    test('W.6 contraintes et pondérations projetées respectées', () async {
      await _semer(<IaPronostic>[]);
      final IaMemoryService mem = IaMemoryService.instance;

      for (int i = 1; i <= 4; i++) {
        await _enregistrerCourseResolue(mem, index: i);
      }

      final Map<String, double> poids = _poids19();
      final double somme = _somme(poids);
      // ignore: avoid_print
      print('W.6 somme des 19 poids effectifs = $somme '
          '(nbMisesAJour=${mem.poids.nbMisesAJour})');

      // ── Σ après apprentissage V6 = 1,00 (projeté) ────────────────────────
      expect(mem.poids.nbMisesAJour, greaterThan(0),
          reason: 'TÉMOIN : V6 a réellement estimé (sinon « Σ = 1,00 » ne '
              'prouverait rien de la projection post-apprentissage)');
      expect(somme, closeTo(1.0, 1e-6),
          reason: 'après une estimation V6, les 19 poids sont PROJETÉS : '
              'Σ = 1,00');

      // ── Aucun poids sous le plancher individuel 0,005 ────────────────────
      for (final MapEntry<String, double> e in poids.entries) {
        expect(e.value, greaterThanOrEqualTo(0.005 - 1e-12),
            reason: 'le poids `${e.key}` vaut ${e.value}, sous le plancher '
                'individuel 0,005');
      }

      // ── La projection est un point fixe : re-projeter ne change rien ─────
      final Map<String, double> reprojete =
          IaPoidsAdaptatifs.projeter(Map<String, double>.from(poids));
      expect(_ecart(poids, reprojete), lessThanOrEqualTo(1e-12),
          reason: 'les poids écrits par V6 sont un POINT FIXE de la '
              'projection (idempotence)');

      // ── Témoin : la table brute de référence garde Σ = 1,26 ──────────────
      final IaPoidsAdaptatifs defaut = IaPoidsAdaptatifs.defaut();
      final double sommeDefaut = IaPoidsAdaptatifs.kClesOrdonnees
          .map((String c) => defaut.getPoids(c))
          .fold<double>(0.0, (double a, double b) => a + b);
      // ignore: avoid_print
      print('W.6 somme de la table brute de reference = $sommeDefaut');
      expect(sommeDefaut, closeTo(1.26, 1e-9),
          reason: 'protection : la somme des 19 poids BRUTS reste 1,26');
    });

    // ═════════════════════════════════════════════════════════════════════
    //  E10-NR-10 « TOP3 LEARNING » — LES DEUX PREUVES MANQUANTES.
    //
    //  W.4 (ci-dessus) établit déjà : unicité du site d'écriture
    //  (`poidsIndices.mettreAJourDepuisDeltas`, compté == 1), mouvement réel
    //  des trois indices sur un cycle de production, Σ = 1, bornes
    //  [0,15 ; 0,55], échelle 0-100 de `calculerPrecision`.
    //
    //  Il reste DEUX choses à démontrer, et rien d'autre :
    //    W.7  la PORTE `if (apprendre && nbTotal >= 3)` : sous 3 courses,
    //         le bloc n'écrit PAS ;
    //    W.8  le REPLI NEUTRE ARB-57 : quand `nbEligiblesReussite == 0`,
    //         Δ3 vaut la CIBLE 0,33 — jamais 0,0, qui n'est pas neutre.
    //
    //  Les deux passent par le CHEMIN DE PRODUCTION (`analyseJourneeComplete`
    //  → `_mettreAJourPrecisionIA` avec `apprendre: true`), harnais PMU simulé
    //  de W.4, sans aucun point d'injection nouveau.
    // ═════════════════════════════════════════════════════════════════════

    /// Pronostic du jour qui, une fois résolu, est une ABSTENTION
    /// RÉGLEMENTAIRE : `Simple Placé`, effectif INCONNU (`nbInscrits: null`)
    /// et moins de 4 partants analysés ⇒ `verdictPlaceAvecBorneInferieure`
    /// rend `indetermine` ⇒ `estAbstentionReglementaire` rend `true`.
    IaPronostic pronosticJourAbstention(int numC, DateTime depart) =>
        IaPronostic(
          courseKey: _cleCourse(numC, depart),
          nomCourse: 'PRIX ABSTENTION $numC',
          hippodrome: 'VINCENNES',
          discipline: 'Trot Attelé',
          datePronostic: depart,
          scoresIA: <String, double>{
            for (int n = 1; n <= 12; n++) '$n': 100.0 - 3.0 * n,
          },
          scoresCriteres: <String, ScoresCriteres>{
            for (int n = 1; n <= 12; n++) '$n': _scoresJour(n),
          },
          varianceScores: 30.0 + numC,
          resultatsReels: false,
          confiancePredite: 70.0,
          typePariConseille: 'Simple Placé',
          tauxReussiteAuMoment: 50.0,
          precisionIA: 60.0,
          favoriIaNom: 'CHEVAL 1',
          nbInscrits: null, // ← effectif INCONNU : la borne inférieure décide
          nbPartantsAnalyses: 3, // ← moins de 4 ⇒ indéterminé ⇒ abstention
        );

    /// Les indices semés par `_poidsSeed()`, remis à l'état d'usine.
    PoidsIndices indicesUsine() => PoidsIndices(
        poidsCriteres: 0.40, poidsConfiance: 0.35, poidsReussite: 0.25);

    test('W.7 E10-NR-10 : la porte `nbTotal >= 3` referme le TOP3 Learning',
        () async {
      final DateTime j1 = DateTime.now().subtract(const Duration(days: 1));
      final DateTime depart = DateTime(j1.year, j1.month, j1.day, 14, 15);
      final IaMemoryService mem = IaMemoryService.instance;

      // DEUX courses seulement ⇒ nbTotal = 2, SOUS le seuil de 3.
      await _semer(
        <IaPronostic>[
          _pronosticJour(5, depart),
          _pronosticJour(10, depart),
        ],
        derniereReestimationV6: DateTime.now(), // isole le TOP3 Learning
      );

      final Map<String, dynamic> avant =
          Map<String, dynamic>.from(mem.poidsIndices.toJson());
      expect((avant['pc']! as num).toDouble(), closeTo(0.40, 1e-12),
          reason: 'TÉMOIN : les indices semés sont ceux d\'usine');

      final AnalyseJourneeResultat res = await _avecPmuSimule(
          () => mem.analyseJourneeComplete(date: depart));

      // ignore: avoid_print
      print('[W.7] nbNouveauxResultats=${res.nbNouveauxResultats} '
          'avant=$avant apres=${mem.poidsIndices.toJson()}');

      expect(res.nbNouveauxResultats, 2,
          reason: 'TÉMOIN DÉCISIF : 2 courses résolues dans cette passe ⇒ '
              '`_mettreAJourPrecisionIA` est appelée avec 2 pronostics ⇒ '
              '`nbTotal = 2 < 3` ⇒ la porte (l.7539) est FERMÉE');

      final Map<String, dynamic> apres =
          Map<String, dynamic>.from(mem.poidsIndices.toJson());
      expect(json.encode(apres), equals(json.encode(avant)),
          reason: 'CONTRE-ÉPREUVE : sous 3 courses, `poidsIndices` n\'est PAS '
              'écrit (aucun des trois indices ne bouge)');

      // ── Témoin de non-vacuité : porte OUVERTE, les mêmes données
      //    déplacent réellement les indices. On rejoue, sur la classe de
      //    PRODUCTION `PoidsIndices`, les deltas que le bloc aurait calculés
      //    (2 favoris 1ers sur 2, confiance 70 ≥ 65, Simple Gagnant gagnant
      //    ⇒ Δ1 = Δ2 = Δ3 = 1,0).
      final PoidsIndices ouvert = indicesUsine()
        ..mettreAJourDepuisDeltas(
            deltasCriteres: 1.0, deltasConfiance: 1.0, deltasReussite: 1.0);
      final double dOuv = (ouvert.poidsReussite - 0.25).abs();
      // ignore: avoid_print
      print('[W.7] contre-factuel porte ouverte = ${ouvert.toJson()} '
          '(|Δpr| = $dOuv)');
      expect(dOuv, greaterThan(1e-4),
          reason: 'CONTRE-FACTUEL : porte ouverte, `poidsReussite` bougerait de '
              '$dOuv — la garde mesurée est donc bien la PORTE, pas l\'absence '
              'de signal à apprendre');
    });

    test('W.8 E10-NR-10 : abstention réglementaire ⇒ Δ3 = CIBLE 0,33 '
        '(repli neutre ARB-57)', () async {
      final DateTime j1 = DateTime.now().subtract(const Duration(days: 1));
      final DateTime depart = DateTime(j1.year, j1.month, j1.day, 14, 15);
      final IaMemoryService mem = IaMemoryService.instance;

      // TROIS courses, toutes abstinentes ⇒ nbTotal = 3 (porte OUVERTE)
      // mais nbEligiblesReussite = 0.
      await _semer(
        <IaPronostic>[
          pronosticJourAbstention(5, depart),
          pronosticJourAbstention(10, depart),
          pronosticJourAbstention(15, depart),
        ],
        derniereReestimationV6: DateTime.now(),
      );

      final AnalyseJourneeResultat res = await _avecPmuSimule(
          () => mem.analyseJourneeComplete(date: depart));

      // ignore: avoid_print
      print('[W.8] nbNouveauxResultats=${res.nbNouveauxResultats} '
          'poidsIndices=${mem.poidsIndices.toJson()}');

      expect(res.nbNouveauxResultats, 3,
          reason: 'TÉMOIN DÉCISIF : 3 courses résolues ⇒ `nbTotal = 3 ≥ 3` ⇒ la '
              'porte est OUVERTE, le bloc TOP3 Learning est réellement exécuté');

      // ── Les trois courses sont bien des ABSTENTIONS réglementaires :
      //    c'est ce qui vide le dénominateur de Δ3.
      final List<IaPronostic> resolues = mem.pronostics
          .where((IaPronostic p) => p.resultatsReels && p.favoriIaNom == 'CHEVAL 1')
          .toList();
      expect(resolues.length, 3,
          reason: 'TÉMOIN : les 3 courses sont résolues');
      for (final IaPronostic p in resolues) {
        expect(mem.estAbstentionReglementaire(p, 'Simple Placé'), isTrue,
            reason: 'TÉMOIN : `Simple Placé`, effectif inconnu, 3 partants '
                'analysés ⇒ verdict `indetermine` ⇒ abstention');
      }

      // ── Les deux prédictions, calculées par la classe de PRODUCTION ──────
      final PoidsIndices attendu33 = indicesUsine()
        ..mettreAJourDepuisDeltas(
            deltasCriteres: 1.0,
            deltasConfiance: 1.0,
            deltasReussite: 0.33); // ← la CIBLE (repli neutre)
      final PoidsIndices attendu0 = indicesUsine()
        ..mettreAJourDepuisDeltas(
            deltasCriteres: 1.0,
            deltasConfiance: 1.0,
            deltasReussite: 0.0); // ← l'ANCIEN repli fautif

      // ignore: avoid_print
      print('[W.8] attendu(cible 0.33)=${attendu33.toJson()} '
          'attendu(repli 0.0)=${attendu0.toJson()}');

      expect(mem.poidsIndices.poidsReussite,
          closeTo(attendu33.poidsReussite, 1e-12),
          reason: 'CONTRE-ÉPREUVE : avec 0 course éligible à Δ3, le repli est la '
              'CIBLE 0,33 ⇒ `poidsReussite` vaut exactement la valeur prédite '
              'par Δ3 = 0,33');
      expect(
          (attendu33.poidsReussite - attendu0.poidsReussite).abs(),
          greaterThan(1e-4),
          reason: 'TÉMOIN DE NON-VACUITÉ : le repli 0,0 donne une valeur '
              'DIFFÉRENTE — les deux hypothèses sont distinguables');
      expect((mem.poidsIndices.poidsReussite - attendu0.poidsReussite).abs(),
          greaterThan(1e-4),
          reason: 'CONTRE-ÉPREUVE NÉGATIVE : la valeur mesurée n\'est PAS celle '
              'du repli à zéro (le défaut corrigé)');

      // ── Contrat : la somme des trois indices reste 1 ─────────────────────
      final double somme = mem.poidsIndices.poidsCriteres +
          mem.poidsIndices.poidsConfiance +
          mem.poidsIndices.poidsReussite;
      // ignore: avoid_print
      print('[W.8] somme des 3 indices = $somme');
      expect(somme, closeTo(1.0, 1e-12),
          reason: 'la somme des trois indices reste 1,0 après le repli neutre');
    });
  });
}
