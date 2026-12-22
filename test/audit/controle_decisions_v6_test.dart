// Contre-épreuves complémentaires du 22 décembre. Aucune entrée réseau.
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/instantane_t0.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/models/zt_models.dart' show ZtPartant;
import 'package:pronostic_hippique/services/laboratoire/lecture_cohorte_probabilites.dart';
import 'package:pronostic_hippique/services/recherche/raccordement_seuils_d4.dart';
import 'package:pronostic_hippique/services/recherche/recalibration_dynamique.dart';
import 'package:pronostic_hippique/services/recherche/score_brut_v6.dart';
import 'package:pronostic_hippique/services/recherche/v6_estimateur.dart';
import 'package:pronostic_hippique/services/recherche/empreinte_corpus_recalibration.dart';

import '../services/v6_production_test.dart' as v;

class _RefusReset extends v.StoreV6 {
  @override
  Future<bool> remove(String key) async {
    if (key == 'flutter.ia_v6_theta_v1') return false;
    return super.remove(key);
  }
}

class _Panne extends v.StoreV6 {
  int tentatives = 0;
  bool panne = true;
  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (panne && key == 'flutter.ia_v6_theta_v1') {
      tentatives++;
      return false;
    }
    return super.setValue(valueType, key, value);
  }
}

Future<void> _apprendre() async {
  for (int i = 1; i <= 8; i++) {
    await v.enregistrerCourseResolue(IaMemoryService.instance, index: i,
        arrivee: <int>[1, 2, 3, 4, 5]);
  }
}

Future<void> _relancer() async {
  IaMemoryService.instance.resetPourTest();
  SharedPreferences.resetStatic();
  await IaMemoryService.init();
}

InstantaneT0 _capture({required DateTime instant, required DateTime depart}) {
  final p = IaMemoryService.poidsInitiauxV6();
  final notes = ScoresCriteres.neutre();
  final s = InstantaneT0(
    id: 'temoin', cleCourse: 'R1C1_12122026', cleIdentite: 'R1C1_12122026',
    empreinte: '', instantT0: instant, heureDepart: depart,
    discipline: 'Trot', disciplineNormalisee: 'trot_attele',
    champ: const ChampT0(numerosAnalyses: ['1', '2'], nombrePartants: 2,
        numerosNonPartants: []),
    arriveeGroupes: null, arriveeDefinitive: null, statutCourse: 'PROGRAMMEE',
    versionMoteur: 'essai', versionSchema: 5,
    parametres: ParametresFigesT0(poidsEffectifs: p.versMap(),
        poidsComplets: p.toJson(), calibration: 50, minS: 50, maxS: 50,
        rangeS: 0, ratioNorme: null, normalisationEffectuee: 0, motifSortie: 'égalité'),
    bruts: [for (final n in ['1','2']) ScoreBrutT0(numero: n,
        scoreBrut: 50, criteres: notes)],
    normalises: const [
      ScoreNormaliseT0(numero: '1', scoreNormalise: 50, rangInitial: 1),
      ScoreNormaliseT0(numero: '2', scoreNormalise: 50, rangInitial: 2),
    ],
  );
  final j = s.toJson();
  j['empreinte'] = s.calculerEmpreinte();
  return InstantaneT0.fromJson(j);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    v.installerStore();
    IaMemoryService.instance.resetPourTest();
  });

  test('Les 19 poids de départ suivent la projection V6 indépendante', () async {
    await IaMemoryService.init();
    // Projection indépendante en double précision dans validation_d4_appariee.py.
    const attendu = [0.06481894511466915, 0.05185515609173532,
      0.03889136706880149, 0.34999813299413635, 0.03889136706880149,
      0.04258124263892238, 0.01296378902293383, 0.005223542880795591,
      0.007221040202559021, 0.028930218703213093, 0.005223542880795591,
      0.005223542880795591, 0.1, 0.0077310266902499, 0.08,
      0.005223542880795591, 0.08, 0.005223542880795591, 0.07];
    final m = IaMemoryService.instance;
    final d = poidsV6Projetes(null);
    expect(d.length, 19);
    for (int i = 0; i < attendu.length; i++) {
      final cle = IaMemoryService.criteresV6[i];
      expect(d[cle], closeTo(attendu[i], 1e-10), reason: cle);
      expect(m.poids.getPoids(cle), closeTo(attendu[i], 1e-10), reason: cle);
    }
    expect(IaPoidsAdaptatifs.effectif().forme, closeTo(0.21126760563380267, 1e-12));
    expect(m.poids.nbMisesAJour, 0);
  });

  test('Ancien défaut reconnu sans réécriture des archives', () async {
    final defaut = IaPoidsAdaptatifs.effectif();
    v.store.semer('ia_poids_v3', jsonEncode(defaut.toJson()));
    await IaMemoryService.init();
    expect(IaMemoryService.instance.poids.forme, closeTo(0.06481894511466915, 1e-10));
    final custom = defaut.toJson()..['forme'] = 0.21;
    v.store.semer('ia_poids_v3', jsonEncode(custom));
    await _relancer();
    expect(IaMemoryService.instance.poids.forme, 0.21);
  });

  test('Le TOP3 légal reste identique', () {
    final p = PoidsIndices();
    p.mettreAJourDepuisDeltas(deltasCriteres: .33, deltasConfiance: .33,
        deltasReussite: .33);
    expect(p.poidsCriteres, closeTo(.40, 1e-14));
    expect(p.poidsConfiance, closeTo(.35, 1e-14));
    expect(p.poidsReussite, closeTo(.25, 1e-14));
    final avant = p.toJson();
    expect(() => p.mettreAJourDepuisDeltas(deltasCriteres: double.nan,
        deltasConfiance: 0, deltasReussite: 1), throwsArgumentError);
    expect(p.toJson(), avant);
  });

  test('TOP3 après division, franchissement initial et 3000 mises à jour', () {
    final p = PoidsIndices();
    double a = .40, b = .35, c = .25;
    int? premier;
    for (int i = 1; i <= 3000; i++) {
      a = (a + .0067).clamp(.15, .55).toDouble();
      b = (b - .0033).clamp(.15, .55).toDouble();
      c = (c - .0033).clamp(.15, .55).toDouble();
      final s = a + b + c;
      a /= s;
      b /= s;
      c /= s;
      if (a > .55 || b < .15 || c < .15) premier ??= i;
      p.mettreAJourDepuisDeltas(deltasCriteres: i <= 1000 ? 1 : 0,
          deltasConfiance: i > 1000 && i <= 2000 ? 1 : 0,
          deltasReussite: i > 2000 ? 1 : 0);
      final x = [p.poidsCriteres, p.poidsConfiance, p.poidsReussite];
      expect(x, everyElement(inInclusiveRange(.15, .55)));
      expect(x.reduce((u,v) => u + v), closeTo(1, 1e-12));
    }
    expect(premier, 23);
  });

  test('D2, 5 points sur 600 observations franchissent le seuil complet', () {
    final e = ecartPremier([for (int i = 0; i < 600; i++)
      ObservationPremier(date: DateTime.utc(2026,1,1),
          premierPrevu: .25, premierGagnant: i < 120)])!;
    expect(e.ecart.abs(), closeTo(.05, 1e-12));
    expect(e.seuil, closeTo(.9 / math.sqrt(600), 1e-15));
    expect(e.declencheurArme, isTrue);
    expect(e.ecart.abs(), lessThan(1.8 / math.sqrt(600)));
  });

  test('Newton refuse les entrées invalides et distingue arrêt et convergence', () {
    final x = <List<List<double>>>[[[1.0], [2.0]]];
    expect(estimerV6(x,[0],iterationsMax: 0).converge, isFalse);
    expect(() => estimerV6(x,[0],theta0: []), throwsArgumentError);
    expect(() => estimerV6(x,[0],precision0: [[double.infinity]]), throwsArgumentError);
    expect(() => estimerV6([[[double.nan],[2.0]]], [0]), throwsArgumentError);
    expect(() => estimerV6([[]],[0]), throwsArgumentError);
  });

  test('Publication V6 refusée, aucune cadence consommée, reprise possible', () async {
    final disque = _Panne();
    SharedPreferencesStorePlatform.instance = disque;
    SharedPreferences.resetStatic();
    await IaMemoryService.init();
    final mem = IaMemoryService.instance;
    final avant = mem.poids.versMap();
    await _apprendre();
    expect(disque.tentatives, greaterThan(0));
    expect(mem.thetaV6, isNull);
    expect(mem.derniereReestimationV6, isNull);
    expect(mem.poids.versMap(), avant);
    disque.panne = false;
    await v.enregistrerCourseResolue(mem, index: 9, arrivee: [1,2,3,4,5]);
    expect(mem.thetaV6, isNotNull);
    expect(disque.contient('ia_v6_theta_v1'), isTrue);
  });

  test('La version publiée résiste à un miroir obsolète, puis au reset', () async {
    await IaMemoryService.init();
    await _apprendre();
    final m = IaMemoryService.instance;
    expect(m.thetaV6, isNotNull);
    final attendu = m.poids.versMap();
    final date = m.derniereReestimationV6;
    final n = m.poids.nbMisesAJour;
    expect(n, greaterThan(0));
    v.store.semer('ia_poids_v3', jsonEncode(IaPoidsAdaptatifs.defaut().toJson()));
    v.store.semer('ia_v6_derniere_reestimation_v1','2000-01-01');
    await _relancer();
    expect(m.poids.versMap(), attendu);
    expect(m.poids.nbMisesAJour,n);
    expect(m.derniereReestimationV6,date);
    await m.resetPoids();
    await _relancer();
    expect(m.thetaV6, isNull);
    expect(m.derniereReestimationV6, isNull);
    expect(m.poids.versMap(), poidsV6Projetes(null));
    expect(v.store.contient('ia_v6_theta_v1'), isFalse);
  });

  test('Une version dont les poids contredisent θ est refusée', () async {
    await IaMemoryService.init();
    await _apprendre();
    final j = jsonDecode(v.store.lire('ia_v6_theta_v1')! as String) as Map;
    (j['etatV6']['poids'] as Map)['forme'] = 0.99;
    v.store.semer('ia_v6_theta_v1', jsonEncode(j));
    await _relancer();
    expect(IaMemoryService.instance.thetaV6, isNull);
    expect(IaMemoryService.instance.poids.forme, closeTo(.06481894511466915, 1e-10));
  });

  test('Le contrôle indépendant gagne, perd ou refuse les données insuffisantes', () {
    final rupture = DateTime.utc(2026, 12, 4);
    final observations = [for (int i = -10; i < 20; i++)
      CourseCalibrable(date: rupture.add(Duration(days: i)),
          probabilites: const {'1': .7, '2': .3}, gagnant: i < 0 ? '2' : '1',
          scoresBruts: const {'1': 40, '2': 30}, nbPartants: 2)];
    ComparaisonHorsAjustement? comparer(double beta, int n) =>
        comparerDistributionsDatees(courses: observations, rupture: rupture,
            betaServi: .08, betaCandidat: beta, effectifAttendu: n);
    expect(comparer(.09,20)!.favorable, isTrue);
    expect(comparer(.07,20)!.favorable, isFalse);
    expect(comparer(.08,20)!.favorable, isFalse);
    expect(comparer(.09,30), isNull);
    expect(comparer(double.nan,20), isNull);
  });

  test('Aucun placement impossible ni écrêtage', () {
    expect(placementCoherent(placement: .55, victoire: .56), isNull);
    expect(placementCoherent(placement: .55, victoire: .40, victoireCalibree: .6), isNull);
    expect(placementCoherent(placement: .55, victoire: .50), .55);
    expect(placementCoherent(placement: .55, victoire: .55), .55);
    expect(placementCoherent(placement: double.nan, victoire: .3), isNull);
  });

  test('Une cote de 99 ne prouve pas une donnée absente', () {
    expect(qualifierCoteD4(' ').etat, EtatCoteD4.absente);
    for (final txt in ['NaN', 'Infinity', '-1', '0', 'x']) {
      expect(qualifierCoteD4(txt).etat, EtatCoteD4.invalide);
    }
    expect(qualifierCoteD4('99,0').etat, EtatCoteD4.horsDomaine);
    expect(qualifierCoteD4('125').valeur, 125);
    expect(qualifierCoteD4(' 7,5 ').etat, EtatCoteD4.exploitable);
    expect(qualifierCoteD4(' 7,5 ').valeur, 7.5);
  });

  test('T0 scellé, rattachement, chronologie et falsification', () {
    final t = DateTime.utc(2026, 12, 12, 10);
    final depart = t.add(const Duration(hours: 1));
    final i = _capture(instant: t, depart: depart);
    final contenu = jsonEncode(i.toJson());
    Map<String,double>? lire(String brut, {String? id}) =>
        instantaneChronologiqueT0(brut, id: id ?? i.id, identite: i.cleIdentite,
            instant: t, numeros: {'1','2'})?.poids;
    final veille = _capture(instant: t.subtract(const Duration(days: 1)), depart: depart);
    final relu = instantaneChronologiqueT0(jsonEncode(veille.toJson()),
        id: veille.id, identite: veille.cleIdentite, instant: veille.instantT0,
        numeros: {'1', '2'});
    expect(relu?.jour, DateTime.utc(2026, 12, 12));
    expect(i.integre(), isTrue);
    expect(lire(contenu), i.parametres.poidsEffectifs);
    expect(lire(contenu, id: 'autre'), isNull);
    expect(lire(jsonEncode(_capture(instant:t,depart:t).toJson())), isNull);
    final altere = i.toJson()..['empreinte'] = 'autre';
    expect(lire(jsonEncode(altere)), isNull);
    expect(lire('{}'), isNull);
  });

  test('La version active participe à la clé sans réécrire les courses', () {
    String signature(Map<String,double> poids) =>
        empreinteCorpusCanonique([],poidsActivation: poids);
    expect(signature({'a':.3,'b':.7}), signature({'b':.7,'a':.3}));
    expect(signature({'a':.3,'b':.7}), isNot(signature({'a':.4,'b':.6})));
  });

  test('Un reset refusé au dernier champ rétablit les valeurs précédentes', () async {
    final disque = _RefusReset();
    SharedPreferencesStorePlatform.instance = disque;
    SharedPreferences.resetStatic();
    await IaMemoryService.init();
    await _apprendre();
    final mem = IaMemoryService.instance;
    final avant = mem.thetaV6;
    expect(avant, isNotNull);
    const cles = ['ia_v6_theta_v1', 'ia_poids_v3', 'ia_v6_derniere_reestimation_v1'];
    final copie = {for (final k in cles) k: disque.lire(k)};
    await expectLater(mem.resetPoids(), throwsStateError);
    expect(mem.thetaV6, avant);
    for (final k in cles) { expect(disque.lire(k), copie[k]); }
    await _relancer();
    expect(mem.thetaV6, avant);
  });

  test('Moteur réel, temps total sur 2700 mètres et entrées absentes', () async {
    await IaMemoryService.init();
    final course = v.courseTest(1,'Vitesse');
    ZtPartant creer(String num, String chrono, String cote) => ZtPartant(
        numero: num, nom: 'Cheval $num', driver: 'D', entraineur: 'E',
        proprietaire: 'P', gains: '10000', record: chrono, musique: '1a2a3a',
        cote: cote, ageSexe:'5H');
    course.partants.addAll([creer('1', '3\'22"5', '7,5'),
      creer('2','0\'00"0','absente'), creer('3','4\'30"0','99')]);
    final notes = IaPronosticEngine.extraireScoresCriteres(course);
    expect(course.partants.first.recordEnSecondes, 202.5);
    expect(notes['1']!.discipline, 85);
    expect(notes['2']!.discipline, 50);
    expect(notes['3']!.discipline, 55);
    expect(notes['2']!.cote, 50);
    expect(notes['3']!.cote, isNot(50));
  });
}
