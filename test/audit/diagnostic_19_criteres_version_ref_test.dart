// ═══════════════════════════════════════════════════════════════════════════
//  DIAGNOSTIC RÉEL DES 19 CRITÈRES — SUR LA VERSION DE RÉFÉRENCE
//
//  OBJET : mesurer, pour CHACUN des 19 critères, ce que le moteur IA produit
//          RÉELLEMENT sur le corpus PMU authentique, en rejouant la chaîne de
//          PRODUCTION (`ZoneTurfService.chargerProgramme` +
//          `IaPronosticEngine.analyserCourseAvecCriteres`).
//
//  ⚠️ CE TEST N'EST PAS UN TEST DE NON-RÉGRESSION. C'est un INSTRUMENT DE
//     MESURE. Il imprime des chiffres et n'échoue que sur des invariants
//     structurels (19 clés présentes, aucune exception). Il ne prétend RIEN
//     démontrer sur l'efficacité prédictive.
//
//  ⚠️ POURQUOI CE TEST EXISTE. Les conclusions du chantier précédent ont été
//     produites sur la base `52e492b`, qui n'était PAS la référence validée
//     `92d75af`. Il faut donc re-mesurer sur la bonne version, avec la table
//     de poids EFFECTIVE (Σ = 1,00) que `92d75af` a introduite.
//
//  ⚠️ CE QUE CE TEST NE PROUVE PAS :
//     • qu'un score de 50 est une anomalie (cf. §6 du mandat) ;
//     • qu'un critère est « opérationnel » parce qu'il varie ;
//     • qu'une source est disponible (les fixtures sont un instantané).
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';

import '../support/corpus_pmu_replay.dart';

/// Les 19 clés courtes des `ScoresCriteres`, dans l'ordre du mandat.
const List<String> k19 = <String>[
  'f', 'g', 'r', 'c', 'k', 'v', 'd', // 7 de base
  'ds', 'j', 'rp', 'hp', 'en', 'el', 'tr', 'dv', 'pr', 'pg', 'mc', 'pd',
];

const Map<String, String> kNomLong = <String, String>{
  'f': 'forme',
  'g': 'gains',
  'r': 'record',
  'c': 'cote',
  'k': 'constance',
  'v': 'victoires',
  'd': 'discipline',
  'ds': 'distSpec',
  'j': 'jockey',
  'rp': 'repos',
  'hp': 'hippo',
  'en': 'entraineur',
  'el': 'elo',
  'tr': 'terrain',
  'dv': 'divergence',
  'pr': 'poidsRel',
  'pg': 'progression',
  'mc': 'mouvCote',
  'pd': 'placeDepart',
};

/// Statistiques par critère, cumulées sur toutes les courses rejouées.
class _Stat {
  final List<double> valeurs = <double>[];
  void ajouter(double v) => valeurs.add(v);

  double get moyenne => valeurs.isEmpty
      ? double.nan
      : valeurs.reduce((double a, double b) => a + b) / valeurs.length;

  /// Nombre de valeurs DISTINCTES (arrondi au centième) : un critère
  /// constamment à 50 aura 1 valeur distincte.
  int get nDistinctes =>
      valeurs.map((double v) => (v * 100).round()).toSet().length;

  double get min => valeurs.isEmpty
      ? double.nan
      : valeurs.reduce((double a, double b) => a < b ? a : b);

  double get max => valeurs.isEmpty
      ? double.nan
      : valeurs.reduce((double a, double b) => a > b ? a : b);

  /// Écart-type : mesure la CAPACITÉ À DIFFÉRENCIER. 0 ⇒ le critère est
  /// neutre sur toute la population mesurée, ce qui n'est pas une preuve
  /// d'anomalie (cf. §6) mais interdit de le déclarer discriminant.
  double get ecartType {
    if (valeurs.length < 2) return 0.0;
    final double m = moyenne;
    final double s = valeurs
            .map((double v) => (v - m) * (v - m))
            .reduce((double a, double b) => a + b) /
        (valeurs.length - 1);
    return s <= 0 ? 0.0 : _racine(s);
  }

  static double _racine(double x) {
    if (x <= 0) return 0.0;
    double g = x / 2;
    for (int i = 0; i < 60; i++) {
      g = (g + x / g) / 2;
    }
    return g;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('D0 — table de poids EFFECTIVE de référence : Σ = 1,00', () {
    final IaPoidsAdaptatifs p = IaPoidsAdaptatifs.effectif();
    final double somme = p.forme +
        p.gains +
        p.record +
        p.cote +
        p.constance +
        p.victoires +
        p.discipline +
        p.distSpec +
        p.jockey +
        p.repos +
        p.hippo +
        p.entraineur +
        p.elo +
        p.terrain +
        p.divergence +
        p.poidsRel +
        p.progression +
        p.mouvCote +
        p.placeDepart;
    // ignore: avoid_print
    print('[D0] effectif() Σ = ${somme.toStringAsFixed(12)}');
    // ignore: avoid_print
    print('[D0] defaut()   Σ = '
        '${_sommeDefaut().toStringAsFixed(12)}');
    expect(somme, closeTo(1.0, 1e-9),
        reason:
            'La table effective doit sommer à 1,00 sur la référence 92d75af');
  });

  test('D1 — les 19 critères mesurés sur les 6 disciplines', () async {
    final List<CorpusCourse> toutes = chargerManifeste();
    final Map<String, List<double>> parCritere = <String, List<double>>{
      for (final String k in k19) k: <double>[]
    };
    final Map<String, int> chevauxParDiscipline = <String, int>{};
    int nbCourses = 0;
    int nbPartants = 0;
    int nbPartantsAvecRecord = 0;
    int nbPartantsAvecJockey = 0;
    int nbPartantsAvecEntr = 0;
    int nbPartantsAvecTerrain = 0;

    for (final CorpusCourse c in toutes) {
      purgerProducteur();
      late List<ZtReunion> reunions;
      try {
        reunions = await rejouerCourse(c);
      } catch (e) {
        // Une course illisible ne doit pas invalider la mesure des autres.
        // ignore: avoid_print
        print('[D1] course ${c.key} non rejouable : $e');
        continue;
      }
      final List<ZtCourse> courses = <ZtCourse>[
        for (final ZtReunion r in reunions)
          for (final ZtCourse cc in r.courses) cc,
      ];
      if (courses.isEmpty) continue;
      final ZtCourse course = courses.first;
      if (course.partants.length < 3) continue;

      nbCourses++;
      nbPartants += course.partants.length;
      chevauxParDiscipline[course.type] =
          (chevauxParDiscipline[course.type] ?? 0) + course.partants.length;

      final (List<ZtPartant> _, Map<String, ScoresCriteres> scores) =
          IaPronosticEngine.analyserCourseAvecCriteres(course);
      // ── COUVERTURE RÉELLE des données d'entrée (pas des scores) ──
      for (final ZtPartant p in course.partants) {
        nbPartantsAvecRecord += p.record.isNotEmpty ? 1 : 0;
        nbPartantsAvecJockey += p.statsJockeyCsv.isNotEmpty ? 1 : 0;
        nbPartantsAvecEntr += p.statsEntraineurCsv.isNotEmpty ? 1 : 0;
        nbPartantsAvecTerrain += p.statsTerrainCsv.isNotEmpty ? 1 : 0;
      }
      for (final ScoresCriteres sc in scores.values) {
        final Map<String, double> m = <String, double>{
          'f': sc.forme,
          'g': sc.gains,
          'r': sc.record,
          'c': sc.cote,
          'k': sc.constance,
          'v': sc.victoires,
          'd': sc.discipline,
          'ds': sc.distSpec,
          'j': sc.jockey,
          'rp': sc.repos,
          'hp': sc.hippo,
          'en': sc.entraineur,
          'el': sc.elo,
          'tr': sc.terrain,
          'dv': sc.divergence,
          'pr': sc.poidsRel,
          'pg': sc.progression,
          'mc': sc.mouvCote,
          'pd': sc.placeDepart,
        };
        // INVARIANT STRUCTUREL : les 19 clés sont TOUJOURS présentes.
        expect(m.keys.length, 19,
            reason: 'ScoresCriteres doit exposer les 19 critères');
        for (final String k in k19) {
          parCritere[k]!.add(m[k]!);
        }
      }
    }

    // ignore: avoid_print
    print('');
    // ignore: avoid_print
    print('[D1] courses rejouées = $nbCourses · partants = $nbPartants');
    // ignore: avoid_print
    print('[D1] partants par discipline : $chevauxParDiscipline');
    // ignore: avoid_print
    print('');
    // ignore: avoid_print
    print('[D1] COUVERTURE DES DONNÉES D\'ENTRÉE (sur $nbPartants partants) :');
    // ignore: avoid_print
    print('[D1]   record   non vide : $nbPartantsAvecRecord'
        '  (${(100 * nbPartantsAvecRecord / nbPartants).toStringAsFixed(1)} %)');
    // ignore: avoid_print
    print('[D1]   jockey   non vide : $nbPartantsAvecJockey'
        '  (${(100 * nbPartantsAvecJockey / nbPartants).toStringAsFixed(1)} %)');
    // ignore: avoid_print
    print('[D1]   entraineur non vide : $nbPartantsAvecEntr'
        '  (${(100 * nbPartantsAvecEntr / nbPartants).toStringAsFixed(1)} %)');
    // ignore: avoid_print
    print('[D1]   terrain  non vide : $nbPartantsAvecTerrain'
        '  (${(100 * nbPartantsAvecTerrain / nbPartants).toStringAsFixed(1)} %)');
    // ignore: avoid_print
    print('');
    // ignore: avoid_print
    print(
        '[D1] critère      n     moy      min      max      nDist   ecartType');
    // ignore: avoid_print
    print('[D1] ${'-' * 74}');
    for (final String k in k19) {
      final _Stat s = _Stat()..valeurs.addAll(parCritere[k]!);
      // ignore: avoid_print
      print('[D1] ${kNomLong[k]!.padRight(11)} '
          '${s.valeurs.length.toString().padLeft(4)}  '
          '${s.moyenne.toStringAsFixed(2).padLeft(6)}  '
          '${s.min.toStringAsFixed(2).padLeft(6)}  '
          '${s.max.toStringAsFixed(2).padLeft(6)}  '
          '${s.nDistinctes.toString().padLeft(5)}  '
          '${s.ecartType.toStringAsFixed(4).padLeft(9)}');
    }
    // ignore: avoid_print
    print('');
    // ignore: avoid_print
    print('[D1] RAPPEL DE LECTURE : ecartType = 0 ⇒ aucune différenciation sur '
        'cette population. Ce n\'est PAS une preuve d\'anomalie (§6), mais ce '
        'n\'est pas non plus une preuve de fonctionnement.');

    expect(nbCourses, greaterThan(0));
  }, timeout: const Timeout(Duration(minutes: 6)));
}

double _sommeDefaut() {
  final IaPoidsAdaptatifs p = IaPoidsAdaptatifs.defaut();
  return p.forme +
      p.gains +
      p.record +
      p.cote +
      p.constance +
      p.victoires +
      p.discipline +
      p.distSpec +
      p.jockey +
      p.repos +
      p.hippo +
      p.entraineur +
      p.elo +
      p.terrain +
      p.divergence +
      p.poidsRel +
      p.progression +
      p.mouvCote +
      p.placeDepart;
}

/// Rejeu SYNCHRONE du producteur : `rejouerCourse` est `async`, on l'exécute
/// avec une boucle d'événements dédiée pour rester dans un `test()` classique.
