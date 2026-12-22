import 'dart:convert';
import 'dart:math' as math;

import 'package:pronostic_hippique/services/laboratoire/lecture_cotes_reference.dart';
import 'package:pronostic_hippique/services/laboratoire/diagnostic_probabilites_cohorte.dart' show construireMesureCourse;
import 'package:pronostic_hippique/services/laboratoire/service_probabilites_trois_modes.dart' show CohortesProbabilitesTroisModes, ProbabilitesCourseTroisModes, agregerProbabilitesTroisModes;
import 'package:pronostic_hippique/services/recherche/capture_probabilites_t0.dart' show ProbabiliteChevalT0;
import 'package:pronostic_hippique/services/recherche/probabilites_par_cheval.dart' show probabilitesParCheval;
import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/services/arrivee_officielle_service.dart'
    show ArriveeOfficielleService, EntreeArrivee;
import 'package:pronostic_hippique/services/gain_calculator.dart' show RapportPmu;
import 'package:pronostic_hippique/services/resultat_officiel_repository.dart'
    show ResultatOfficielRepository, IdentiteCoursePmu, EntreeResultatOfficiel;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pronostic_hippique/services/ia_audit_cache_service.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart' show ScoresCriteres;
import 'package:pronostic_hippique/services/recalibration_dynamique_store.dart';
import 'package:pronostic_hippique/services/service_recalibration_dynamique.dart';
import 'package:pronostic_hippique/services/recherche/arbitrage_decisionnel_d4.dart';
import 'package:pronostic_hippique/services/recherche/raccordement_seuils_d4.dart';
import 'package:pronostic_hippique/services/recherche/recalibration_dynamique.dart';
import 'package:pronostic_hippique/services/recherche/seuils_decisionnels_d4.dart';
import 'package:pronostic_hippique/services/laboratoire/matrice_trois_modes_quatre_references.dart' show ModePronostic;
import 'package:pronostic_hippique/services/laboratoire/probabilites_trois_modes.dart';
import 'package:pronostic_hippique/services/statistiques_comparatives.dart'
    show EtatPronostic, ReferenceTemporelle, StatistiquesComparatives, ConcordanceL0L1;
import '../laboratoire/probabilites_trois_modes_test.dart' as exemples show lesQuatre, partant;
import 'g67_anomalie4_effectif_reglementaire_test.dart' as g67 show course;

class _Observation {
  final String courseKey = 'R1C1_16122026';
  final List<int> arriveeReelle = <int>[2, 1, 3];
  final Map<String, ScoresCriteres> scoresCriteres;

  _Observation(double elo)
      : scoresCriteres = <String, ScoresCriteres>{
          '1': ScoresCriteres(forme: 50, gains: 50, record: 50, cote: 50,
              constance: 50, victoires: 50, discipline: 50, elo: elo),
        };
}

BilanRecalibration _bilan({required bool arme, required bool ecrit}) {
  final objet = ObjetCalibrationDate(
    versionSchema: kVersionSchemaCalibration,
    origine: kOrigineCalibrationReestimee,
    dateMesure: DateTime.utc(2026, 12, 21),
    empreintePonderations: 'temoin',
    parametres: kParametresInitiaux,
    ecartAvant: null,
    ecartApres: EcartPremier(nbCourses: 1200, premierPrevuMoyen: arme ? .4 : .2,
        premierObserve: .2, ecart: arme ? .2 : 0, erreurType: .026, seuil: .052),
    eceAvant: null, eceApres: null,
    nbCoursesAjustement: 1200, nbCoursesEvaluation: 1200,
    dateRupture: DateTime.utc(2026, 10, 1),
  );
  return BilanRecalibration(
    etatRestauration: EtatRestaurationCalibration.absent,
    objetServi: ecrit ? objet : null,
    resultat: ResultatRecalibration.reussie(objet),
    persistee: ecrit, journalisee: true, effectifDisponible: 2400,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  ProbabilitesDecisionnelles calcul(int n, int? inscrits) =>
      probabilitesDecisionnelles(
        course: g67.course(nb: n, nombreDeclaresPartants: inscrits),
        table: TableCalibrationDecisionnelle.livree(),
      );

  test('D4, aucune place supposée pour cinq à sept chevaux sans effectif', () {
    for (final n in <int>[5, 6, 7]) {
      final p = calcul(n, null);
      expect(p.disponible, isTrue);
      expect(p.distributionVictoire.length, n);
      expect(p.probabiliteSimpleGagnant, isNotNull);
      expect(p.placesPayeesRetenues, isNull);
      expect(p.probabiliteSimplePlace, isNull);
      for (final type in <String>['Simple Placé', 'Gagnant+Placé']) {
        final arb = arbitrerParD4(typePariHistorique: type, probabilites: p);
        expect(arb.origine, OrigineArbitrageD4.d4Indisponible);
        expect(arb.typePari, type);
        expect(arb.verdict, isNull);
        expect(arb.motif, contains('effectif'));
      }
    }
  });

  test('D4, seule la preuve de l’effectif change le placement', () {
    final deux = calcul(7, 7);
    final trois = calcul(7, 8);
    expect(deux.placesPayeesRetenues, 2);
    expect(trois.placesPayeesRetenues, 3);
    expect(deux.distributionVictoire, trois.distributionVictoire);
    expect(deux.probabiliteSimplePlace, isNotNull);
    expect(trois.probabiliteSimplePlace!, greaterThan(deux.probabiliteSimplePlace!));
    expect(calcul(8, null).placesPayeesRetenues, 3);
  });

  test('Un vrai ScoresCriteres modifié invalide la cohorte', () {
    String signature(double note) =>
        IaAuditCacheService.empreinteCohorte(<dynamic>[_Observation(note)]);
    expect(signature(50), signature(50));
    expect(signature(50), isNot(signature(51)));
  });

  test('Aucun onglet de la cohorte précédente ne peut être repris', () async {
    final cache = IaAuditCacheService();
    await cache.writeCache(nbPronosticsAvecResultat: 1,
        empreinteCohorte: 'avant', auditUtiliteGlobal: null,
        auditCriteresVivants: null, auditCorrelations: <String, int>{'n': 42},
        auditParDiscipline: null);
    expect(await cache.lireCacheCompatible(1, 'avant'), isNotNull);
    expect(await cache.lireCacheCompatible(1, 'apres'), isNull);
    expect(await cache.lireCacheCompatible(2, 'avant'), isNull);
    expect(await cache.lireCacheCompatible(1, null), isNull);
  });

  test('Une écriture refusée se distingue du déclencheur non armé', () {
    expect(_bilan(arme: true, ecrit: false).echecEcriture, isTrue);
    expect(_bilan(arme: true, ecrit: true).echecEcriture, isFalse);
    expect(_bilan(arme: false, ecrit: false).echecEcriture, isFalse);
  });

  test('Gagnant+Placé, le diagnostic explique la branche qui a tranché', () {
    ArbitrageD4 resultat(double sg, double cote) {
      final p = ProbabilitesDecisionnelles(
        probabiliteSimpleGagnant: sg, probabiliteSimplePlace: .62,
        probabiliteCoupleGagnant: null, probabiliteCouplePlace: null,
        probabiliteTierce: null, table: TableCalibrationDecisionnelle.livree(),
        numeroGagnant: '1', numeroPlace: '1', coupleGagnant: const <String>[],
        couplePlace: const <String>[], tierce: const <String>[],
        coteGagnant: cote, placesPayeesRetenues: 3,
      );
      return arbitrerParD4(typePariHistorique: 'Gagnant+Placé', probabilites: p);
    }
    final gagnant = resultat(.31, 9);
    expect(gagnant.probabilite, .31);
    expect(gagnant.seuilApplique, kD4GagnantPlaceProbaGagnant);
    expect(gagnant.verdict!.probabilitePlace, .62);
    expect(resultat(.29, 9).probabilite, .62);
    expect(resultat(.31, 8).probabilite, .62);
  });

  test('Actualisation, notes relues par numéro avec le rang authentique', () {
    final lu = StatistiquesComparatives.lireClassementDepuisContenu(
        '{"scores":[{"numero":"5","rang":2,"score_normalise":0},'
        '{"numero":"8","rang":1,"score_normalise":74.5}]}');
    expect(lu.motifIllisible, isNull);
    expect(lu.numeros, <String>['8', '5']);
    expect(lu.scoresNormalises, <String, double>{'5': 0, '8': 74.5});
    final ancien = StatistiquesComparatives.lireClassementDepuisContenu(
        '{"scores":[{"numero":"5","rang":1}]}');
    expect(ancien.numeros, <String>['5']);
    expect(ancien.scoresNormalises, isEmpty);
  });

  ProbabilitesCase caseRelue(Map<String, double> scores) {
    final quatre = exemples.lesQuatre();
    quatre[ReferenceTemporelle.iaInitialeT0] = EtatPronostic(
      cleIdentite: 'K1',
      reference: ReferenceTemporelle.iaInitialeT0,
      classement: [
        for (int i = 1; i <= 4; i++) exemples.partant('$i', 0, i),
      ],
      instant: 'T0',
      scoresNormalisesConserves: scores,
    );
    return probabilitesTroisModes(
      cleIdentite: 'K1',
      quatreReferences: quatre,
      table: TableCalibrationDecisionnelle.livree(),
    ).caseDe(ModePronostic.iaInitiale, ReferenceTemporelle.iaInitialeT0)!;
  }

  test('Matrice, note normalisée conservée sans Platt emprunté à V6', () {
    final c = caseRelue({'1': 90, '2': 70, '3': 50, '4': 30});
    expect(c.probabiliteVictoireTop1, closeTo(0.46115184299564155, 1e-12));
    expect(c.plattApplique, isFalse);
    expect(caseRelue({'1': 0, '2': 0, '3': 0, '4': 0}).probabiliteVictoireTop1,
        closeTo(.25, 1e-12));
  });

  test('Matrice, les seuls rangs et une note manquante ne suffisent pas', () {
    for (final m in <Map<String, double>>[{}, {'1': 90, '2': 70, '4': 30}]) {
      final c = caseRelue(m);
      expect(c.probabiliteVictoireTop1, isNull);
      expect(c.motifAbsence, MotifProbabiliteAbsente.distributionIndisponible);
    }
  });

  test('Le premier IA reste celui de la décision, même si les scores diffèrent', () {
    final p = ProbabilitesDecisionnelles(
      probabiliteSimpleGagnant: null, probabiliteSimplePlace: null,
      probabiliteCoupleGagnant: null, probabiliteCouplePlace: null,
      probabiliteTierce: null, table: TableCalibrationDecisionnelle.livree(),
      numeroGagnant: '2', numeroPlace: '2', coupleGagnant: const [],
      couplePlace: const [], tierce: const [], placesPayeesRetenues: 2,
      distributionVictoire: const {'1': .35, '2': .25, '3': .2, '4': .12, '5': .08},
    );
    final d = probabilitesParCheval(probabilites: p, nbInscrits: 5);
    expect(d.placementDe('1'), isNull);
    expect(d.placementDe('2'), isNotNull);
    expect(d.placementHarvilleDe('1'), isNotNull);
    expect(d.parNumero['2']!.estPremierIA, isTrue);
  });

  test('T0, ancien placement sans méthode, nouveaux enregistrements explicites', () {
    final historique = <String, dynamic>{'n': '2', 'p': .22};
    final lu = ProbabiliteChevalT0.depuisJson(historique)!;
    expect(lu.placementCalibre, isNull);
    expect(lu.versJson(), historique);
    for (final etat in [true, false]) {
      final nouveau = ProbabiliteChevalT0(numero: '5', placement: .41, placementCalibre: etat);
      final relu = ProbabiliteChevalT0.depuisJson(jsonDecode(jsonEncode(nouveau.versJson())))!;
      expect(relu.placementCalibre, etat);
      expect(relu.placement, .41);
    }
  });

  test('Groupes, ex aequo à la dernière place et numéros dupliqués', () {
    expect(StatistiquesComparatives.rangsDepuisGroupes([[1], [2], [4, 3], [5]]),
        {'1': 1, '2': 2, '3': 3, '4': 3, '5': 5});
    expect(StatistiquesComparatives.rangsDepuisGroupes([[1], [2, 1]]), isEmpty);
    expect(StatistiquesComparatives.rangsDepuisGroupes([[1], [], [4]]), isEmpty);
    expect(StatistiquesComparatives.placesDepuisBorne(7), isNull);
    expect(StatistiquesComparatives.placesDepuisBorne(8), 3);
  });

  test('Cohorte, arrivée à égalité et perte logarithmique sans vainqueur unique', () {
    final notes = {for (int i = 1; i <= 8; i++) '$i': 90.0 - i};
    final m = construireMesureCourse(
      cleIdentite: 'K', idPronostic: 'P', bruts: notes, normalises: notes,
      effectifConserve: 8, arriveeGroupes: null,
      rangsOfficiels: StatistiquesComparatives.rangsDepuisGroupes([[1, 2], [3, 4], [5]]),
      effectifEstBorne: true,
    );
    expect(m.numeroGagnant, isNull);
    expect(m.motifExclusionLogLoss, 'gagnant_non_unique');
    expect(m.arriveePayee, unorderedEquals(['1', '2', '3', '4']));
  });

  LectureCotesReference lire(Object? instant, String? cible) => lireCotesActualisationT10(
    contenuBrut: jsonEncode({
      'instant_reference': instant,
      'cotes': {'provenance': 'programme (ZtPartant.cote)', 'instant_calcul': instant, 'valeurs': {'1': '2', '2': '4'}},
    }),
    instantActualisation: '2026-12-10T10:50:00Z',
    instantReferenceAttendu: null, cibleT10: cible,
  );

  test('T−10, un instant manquant, invalide ou tardif interdit le transfert', () {
    const t = '2026-12-10T10:50:00Z';
    expect(lire(null, t).estDisponible, isFalse);
    expect(lire(123, t).estDisponible, isFalse);
    expect(lire(t, null).estDisponible, isFalse);
    expect(lire(t, '2026-12-10T10:49:59Z').estDisponible, isFalse);
    expect(lire('2026-12-10T11:50:00+01:00', t).estDisponible, isTrue);
  });

  ProbabilitesTroisModes casMarche(Map<String, double> cotes) {
    final quatre = exemples.lesQuatre();
    final pmu = quatre[ReferenceTemporelle.pmuT0]!;
    quatre[ReferenceTemporelle.pmuT0] = EtatPronostic(
      cleIdentite: 'K1', reference: ReferenceTemporelle.pmuT0,
      classement: pmu.classement, instant: 'T0', cotes: cotes,
    );
    return probabilitesTroisModes(
      cleIdentite: 'K1', quatreReferences: quatre, arriveePayee: ['1', '2', '3'],
      table: TableCalibrationDecisionnelle.livree(),
    );
  }
  const mode = ModePronostic.iaPmuResultats;
  const marche = ReferenceTemporelle.pmuT0;
  final complet = {for (int i = 1; i <= 8; i++) '$i': i + 2.0};

  test('PMU, identité du champ et dénominateur de marché', () {
    final valide = casMarche(complet).caseDe(mode, marche)!;
    final masses = complet.map((n, cote) => MapEntry(n, math.pow(1.0 / cote, 1.018).toDouble()));
    expect(valide.probabiliteVictoireTop1, closeTo(masses['5']! / masses.values.reduce((a,b) => a+b), 1e-12));
    expect(valide.plattApplique, isFalse);
    for (final cotes in [
      Map<String, double>.of(complet)..remove('3'),
      Map<String, double>.of(complet)..remove('3')..['9'] = 5,
      Map<String, double>.of(complet)..['3'] = double.nan,
    ]) {
      final c = casMarche(cotes).caseDe(mode, marche)!;
      expect(c.probabiliteVictoireTop1, isNull);
      expect(c.motifAbsence, MotifProbabiliteAbsente.cotesIndisponibles);
    }
  });

  test('L’écart apparié ignore la course sans marché', () {
    final deux = [
      ProbabilitesCourseTroisModes(cleIdentite: 'K1', probabilites: casMarche(complet)),
      ProbabilitesCourseTroisModes(cleIdentite: 'K2', probabilites: casMarche({})),
    ];
    final service = servirTableDecisionnelle();
    final cohorte = CohortesProbabilitesTroisModes(
      courses: deux, nbCoursesLues: 2, agregats: agregerProbabilitesTroisModes(deux),
      table: service.table, tableServie: service, motifIndisponibilite: null, exclusions: const {},
    );
    const ia = ReferenceTemporelle.iaInitialeT0;
    final paire = cohorte.comparerPremiers(mode, ia, marche);
    final p = deux.first.probabilites;
    expect(paire.n, 1);
    expect(paire.ecart, closeTo(p.probabiliteVictoire(mode, ia)! - p.probabiliteVictoire(mode, marche)!, 1e-12));
    expect(cohorte.comparerPremiers(ModePronostic.iaInitiale, ia, marche).ecart, isNull);
  });

  test('Une table partielle ne peut pas emprunter le Platt initial pour le Placé', () {
    final p = ParametresCalibration(beta: .0713, gamma: 1.018,
        platt: kParametresInitiaux.platt, plattNonApplicables: const {'simple_place_gp'});
    final t = TableCalibrationDecisionnelle(
        parametres: p, origine: kOrigineCalibrationReestimee,
        gammaReestime: false, gammaCourses: 37);
    final relue = TableCalibrationDecisionnelle.depuisJsonComplet(jsonDecode(jsonEncode(t.versJson())))!;
    expect(relue.gammaReestime, isFalse);
    expect(relue.gammaCourses, 37);
    expect(appliquerRecalage(relue, 'simple_place_gp', .35), isNull);
    expect(appliquerRecalage(relue, 'simple_gagnant', .35), isNotNull);
    final invalide = p.toJson()..['plattNonApplicables'] = ['inconnu'];
    expect(ParametresCalibration.depuisJson(invalide), isNull);
  });

  test('Objet injecté hors domaine, aucun assemblage de deux tables', () {
    for (final beta in <double>[1.0, 1.1, double.nan]) {
      final table = TableCalibrationDecisionnelle(parametres: ParametresCalibration(
        beta: beta, gamma: 1.018, platt: kParametresInitiaux.platt));
      final p = probabilitesDecisionnelles(course: g67.course(nb: 8, nombreDeclaresPartants: 8), table: table);
      expect(p.disponible, isFalse);
      expect(p.distributionVictoire, isEmpty);
    }
  });

  test('T0, une cote d’un autre instant ne peut pas être transférée', () {
    final t0 = DateTime.utc(2026, 12, 10, 10);
    final brut = jsonEncode({'cotes_t0': {
      'provenance': 'programme (ZtPartant.cote)', 'instant_calcul': t0.toIso8601String(),
      'valeurs': [{'numero': '1', 'cote': '4.5'}, {'numero': '2', 'cote': '3'}],
    }});
    expect(lireCotesInstantaneT0(brut, instantT0: t0).estDisponible, isTrue);
    expect(lireCotesInstantaneT0(brut,
      instantT0: t0.add(const Duration(seconds: 1))).estDisponible, isFalse);
  });

  test('Deuxième cycle, référence servie et exclusion des Platt non ajustés', () {
    final courses = <CourseCalibrable>[];
    for (int i = 0; i < 2400; i++) {
      final double p = i.isEven ? .25 : .40;
      final bool gagne = (i ~/ 2) % 10 < (i.isEven ? 2 : 3);
      final probs = {'1': p, for (int j = 2; j <= 8; j++) '$j': (1 - p) / 7};
      courses.add(CourseCalibrable(
        date: DateTime.utc(2026, 1, 1).add(Duration(days: i ~/ 20)),
        probabilites: probs, gagnant: gagne ? '1' : '2', nbPartants: 8,
        scoresBruts: probs.map((n, v) => MapEntry(n, math.log(v) / .0871)),
        cotes: const {'1': 3.0, '2': 4.0},
        paires: {'simple_gagnant': PaireCalibration(h: p, y: gagne ? 1 : 0)},
      ));
    }
    final r = recalibrer(
      courses: courses, ponderations: const {'controle': 1.0}, betaReference: .04355,
      recalculateurPaires: ({required probabilites, required scores,
          required pairesEtablies, required nbPartants}) {
        return {'simple_gagnant': PaireCalibration(
            h: probabilites['1']!, y: pairesEtablies['simple_gagnant']!.y)};
      },
    );
    expect(r.estReussie, isTrue, reason: r.detail);
    final objet = r.objet!;
    double attendu(double p) =>
        math.sqrt(p) / (math.sqrt(p) + 7 * math.sqrt((1 - p) / 7));
    expect(objet.ecartApres!.premierPrevuMoyen,
        closeTo((attendu(.25) + attendu(.4)) / 2, 1e-10));
    expect(objet.gammaCourses, 0);
    expect(objet.gammaReestime, isFalse);
    expect(objet.parametres.plattNonApplicables.length, 6);
    final t = TableCalibrationDecisionnelle.depuisObjet(objet)!;
    expect(appliquerRecalage(t, 'simple_gagnant', .25), isNotNull);
    expect(appliquerRecalage(t, 'simple_place_gp', .25), isNull);
  });

  test('L1 provisoire, L1 définitive puis désaccord avec L0', () async {
    final id = IdentiteCoursePmu.construire(
        date: DateTime(2026, 12, 10), numReunion: 2, numCourse: 8)!;
    final l0 = ArriveeOfficielleService.instance;
    final repo = ResultatOfficielRepository.instance;
    l0.viderMemoireSeulement();
    await l0.charger();
    repo.oublierChargementPourTest();
    repo.derniereErreur = null;
    await repo.charger();
    addTearDown(() {
      l0.viderMemoireSeulement();
      repo.oublierChargementPourTest();
    });
    Future<void> inscrire(bool definitive) async {
      await repo.enregistrer(entree: EntreeResultatOfficiel(
        identite: id, arriveeGroupes: const [[2], [1], [3]],
        arriveeDefinitive: definitive, rapports: const <RapportPmu>[],
      ));
    }
    await inscrire(false);
    expect(repo.entreePourIdentite(id)?.arriveeDefinitive, isFalse);
    expect(StatistiquesComparatives.lireArriveeOfficielle(id).arrivee, isNull);
    await inscrire(true);
    expect(StatistiquesComparatives.lireArriveeOfficielle(id).source, 'L1');
    final ecriture = await l0.enregistrer(
      EntreeArrivee(courseKey: id.courseKey, rangs: const [[1], [2], [3, 4]]));
    expect(ecriture.succes, isTrue);
    final lu = StatistiquesComparatives.lireArriveeOfficielle(id);
    expect(lu.source, 'L0');
    expect(lu.concordance, ConcordanceL0L1.contradictoires);
    expect(lu.arrivee!.last, [3, 4]);
  });

  test('Bilan, format plat historique et rangs explicitement groupés', () {
    expect(StatistiquesComparatives.rangsDuLaboratoire('3,7,1'), {'3': 1, '7': 2, '1': 3});
    expect(StatistiquesComparatives.rangsDuLaboratoire('1-2-3,4'), {'1': 1, '2': 2, '3': 3, '4': 3});
    expect(StatistiquesComparatives.rangsDuLaboratoire('1-x-3'), isEmpty);
  });
}
