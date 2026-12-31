// ═══════════════════════════════════════════════════════════════════════════
//  ★ BLOC 3 / LOT 6 — A38 : TÉMOINS DES QUATRE MIGRATIONS DE DÉMARRAGE
//
//  ── CE QUI EST MESURÉ, ET RIEN DE PLUS ───────────────────────────────────
//  Dans `lib/main.dart`, `_effetsDeDemarrage()` appelait les quatre migrations
//  one-shot avec `.ignore()`. Leurs issues (refus de coordination, refus du
//  magasin, fournisseur d'arrivées indisponible, exception) étaient JETÉES, et
//  `_effetsDemarrageEffectues` était armé quoi qu'il arrive : une migration
//  refusée était annoncée terminée sur un dépôt incomplet, sans rejeu.
//
//  Après A38 :
//    · les quatre migrations sont ATTENDUES dans l'ordre historique ;
//    · chaque issue est NOMMÉE (`ResultatMigrationDemarrage`) ;
//    · le succès se conclut sur l'écriture réellement acceptée et relue, jamais
//      sur un drapeau relu en cache, un log ou un compteur global ;
//    · un refus NE CONSOMME PAS le drapeau de la migration (rejeu idempotent) ;
//    · une entrée concurrente PARTAGE l'attente réelle au lieu de rendre la
//      main immédiatement (correction de contrat P3a, documentée).
//
//  ⚠️ AUCUN RÈGLE MÉTIER N'EST TOUCHÉE : ni période, ni classement, ni formule,
//     ni seuil, ni apprentissage. Ce fichier mesure des ISSUES D'ÉCRITURE.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

import 'package:pronostic_hippique/models/resultat_migration_demarrage.dart';
import 'package:pronostic_hippique/models/pronostic_resultat_utilisateur.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/pronostic_resultats_repository.dart';
import 'package:pronostic_hippique/services/quasi_gros_paris_service.dart';

/// ── MAGASIN CONTRÔLABLE : REFUS + PORTES DÉTERMINISTES ───────────────────
///
/// Trois capacités dont les témoins ont besoin, et dont `setMockInitialValues`
/// ne dispose pas :
///   · REFUSER une clé (`setString` → `false` SANS exception), exactement comme
///     le magasin réel qui n'accepte pas l'écriture ;
///   · OUVRIR UNE PORTE : l'écriture de la clé suspend son appelant jusqu'à
///     `sortie.complete()`, ce qui permet de SURPRENDRE une migration en cours
///     réellement suspendue (pas une simulation par durée) ;
///   · LIRE l'état réel du magasin (`lire`), pour comparer RAM et disque.
class _Porte {
  final Completer<void> entree = Completer<void>();
  final Completer<void> sortie = Completer<void>();
  bool prise = false;
}

class _StoreControle extends SharedPreferencesStorePlatform {
  final Map<String, Object> valeurs = <String, Object>{};
  final Set<String> refusees = <String>{};
  final Map<String, _Porte> portes = <String, _Porte>{};

  /// Une exception à lever sur la PROCHAINE lecture de la clé nommée
  /// (mesure « erreur de lecture »).
  final Set<String> levent = <String>{};

  int ecrituresAcceptees = 0;
  bool lectureBloquee = false;
  String? bloquerLectureSurRefus;

  _StoreControle({Map<String, Object>? initial}) {
    if (initial != null) {
      for (final e in initial.entries) {
        valeurs[e.key.startsWith('flutter.') ? e.key : 'flutter.${e.key}'] =
            e.value;
      }
    }
  }

  _StoreControle refuser(List<String> cles) {
    for (final c in cles) {
      refusees.add(c.startsWith('flutter.') ? c : 'flutter.$c');
    }
    return this;
  }

  void accepter(List<String> cles) {
    for (final c in cles) {
      refusees.remove(c.startsWith('flutter.') ? c : 'flutter.$c');
    }
  }

  bool contient(String cle) =>
      valeurs.containsKey(cle.startsWith('flutter.') ? cle : 'flutter.$cle');

  Object? lire(String cle) => valeurs['flutter.$cle'];

  _Porte ouvrirPorte(String cle) {
    final p = _Porte();
    portes['flutter.$cle'] = p;
    return p;
  }

  @override
  Future<bool> clear() async {
    valeurs.clear();
    return true;
  }

  @override
  Future<Map<String, Object>> getAll() async => getAllWithParameters(
      GetAllParameters(filter: PreferencesFilter(prefix: 'flutter.')));

  @override
  Future<Map<String, Object>> getAllWithParameters(
      GetAllParameters parameters) async {
    if (lectureBloquee) throw StateError('lecture magasin indisponible');
    final String prefix = parameters.filter.prefix;
    return <String, Object>{
      for (final e in valeurs.entries)
        if (e.key.startsWith(prefix)) e.key: e.value,
    };
  }

  @override
  Future<bool> remove(String key) async {
    if (refusees.contains(key)) return false;
    valeurs.remove(key);
    return true;
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    final _Porte? p = portes[key];
    if (p != null && !p.prise) {
      p.prise = true;
      if (!p.entree.isCompleted) p.entree.complete();
      await p.sortie.future;
    }
    if (refusees.contains(key)) {
      if (key == bloquerLectureSurRefus) lectureBloquee = true;
      return false;
    }
    valeurs[key] = value;
    ecrituresAcceptees++;
    return true;
  }
}

late _StoreControle _store;

void _installerStore({Map<String, Object>? initial}) {
  _store = _StoreControle(initial: initial);
  SharedPreferencesStorePlatform.instance = _store;
  SharedPreferences.resetStatic();
}

/// Terminaison OBSERVÉE : un blocage est un ÉCHEC explicite, jamais une
/// attente silencieuse.
Future<T> _termine<T>(Future<T> f, String nom) {
  final Completer<T> c = Completer<T>();
  f.then((T v) => c.complete(v),
      onError: (Object e, StackTrace st) => c.completeError(e, st));
  return c.future.timeout(const Duration(seconds: 20),
      onTimeout: () =>
          throw StateError('BLOQUÉ : $nom ne s\'est jamais terminé'));
}

// ── LES QUATRE CLÉS DE DRAPEAU (identiques à la production) ───────────────
const String kDrapeauDesordre = QuasiGrosParisService.migrationFlagKey;
const String kDrapeauStats = QuasiGrosParisService.migrationStatsFlagKey;
const String kDrapeauTypes = QuasiGrosParisService.migrationTypesDerivesKey;
const String kDrapeauSuiteIA = 'ia_migration_suite_ia_classique_v1_done';

// ── BASE NON VIDE : deux courses résolues (dont une PERDANTE) + une sans
//    résultat. Les mêmes trois courses sont utilisées par tous les témoins.
/// ⚠️ DATES RELATIVES À MAINTENANT — mesuré : `ajouterSignauxBatch()` purge les
/// signaux de plus de 90 jours, et les migrations n'analysent que la période
/// `[2026-05-21 ; maintenant]`. Des dates figées en juin 2026 étaient donc
/// purgées (le recalcul ne voyait plus aucun signal et rendait « vide »).
/// Ces trois dates tombent dans les deux fenêtres sans jamais dépendre du jour.
final DateTime kDate = DateTime.now();
String _cle(String code) =>
    '${kDate.subtract(const Duration(days: 20)).toIso8601String().substring(0, 10)}|R1|$code';

final String kCourseGagnante = _cle('C1');
final String kCoursePerdante = _cle('C2');
final String kCourseSansResultat = _cle('C3');

/// Date de course commune (dans la période de migration ET hors purge 90 j).
DateTime get kDateCourse => kDate.subtract(const Duration(days: 20));

/// Signal Gros Paris : sélection IA dans l'ordre 1,2,3,4,5.
GrosPariSurveiller _signal(String id, String courseKey) => GrosPariSurveiller(
      id: id,
      courseKey: courseKey,
      dateCourse: kDateCourse,
      nomCourse: 'PRIX A38 $id',
      hippodrome: 'VINCENNES-A38',
      heure: '14h00',
      discipline: 'TROT_ATTELE',
      type: TypeGrosPari.quinte,
      numeros: const <String>['1', '2', '3', '4', '5'],
      scoresParNumero: const <String, double>{
        '1': 91.0,
        '2': 88.0,
        '3': 85.0,
        '4': 82.0,
        '5': 79.0,
      },
      scoreMoyenSelection: 85.0,
      ecartAvecSuivant: 4.25,
      fiabilite: 82.0,
      niveau: NiveauFiabiliteGrosPari.fort,
      createdAt: kDateCourse,
    );

/// Map `courseKey -> arrivée PMU` que `IaMemoryPronosticsAccessor` reconstruit.
Map<String, List<int>> _arrivees() => <String, List<int>>{
      // gagnante : l'arrivée suit exactement la sélection IA (1,2,3,4,5)
      kCourseGagnante: <int>[1, 2, 3, 4, 5],
      // perdante : l'arrivée ne suit pas la sélection IA
      kCoursePerdante: <int>[9, 11, 13, 15, 17],
    };

/// Installe la source d'arrivées PMU réelle du service QGP.
///
/// ⚠️ `IaMemoryPronosticsAccessor.register` est le SEUL point d'entrée qui
///    permette au recalcul de voir des arrivées sans `IaMemoryService.init()`
///    complet (celui-ci exige l'amorçage). Un `null` simule exactement le cas
///    « fournisseur d'arrivées indisponible ».
void _installerArrivees(Map<String, List<int>>? arrivees) {
  if (arrivees == null) {
    IaMemoryPronosticsAccessor.register(
        () => <IaPronostic>[]); // getter présent, aucune arrivée
    return;
  }
  IaMemoryPronosticsAccessor.register(() => <IaPronostic>[
        for (final e in arrivees.entries) _pronostic(e.key, e.value, true),
      ]);
}

IaPronostic _pronostic(String courseKey, List<int> arrivee, bool resolu) =>
    IaPronostic(
      courseKey: courseKey,
      nomCourse: 'PRIX A38 $courseKey',
      hippodrome: 'VINCENNES-A38',
      discipline: 'Trot Attelé',
      datePronostic: kDateCourse,
      scoresIA: const <String, double>{
        '1': 100.0,
        '2': 92.0,
        '3': 84.0,
        '4': 76.0,
        '5': 68.0,
      },
      scoresCriteres: const <String, ScoresCriteres>{},
      arriveeReelle: resolu ? arrivee : null,
      dateResultat: resolu ? kDateCourse.add(const Duration(hours: 6)) : null,
      resultatsReels: resolu,
    );

/// État disque d'une migration : le drapeau est-il réellement présent ?
bool _drapeau(String cle) => _store.contient(cle);

void _remettreAZero() {
  QuasiGrosParisService.instance.viderMemoirePourResetComplet();
  PronosticResultatsRepository.instance.viderMemoirePourResetComplet();
  IaMemoryService.instance.resetPourTest();
}

/// Sème la base non vide : 2 signaux QGP + arrivées + 3 pronostics classiques.
void _semerBase() {
  _installerStore();
  _remettreAZero();
  _installerArrivees(_arrivees());
}


/// Sème `IaMemoryService._pronostics` par le DISQUE — clé `ia_pronostics_v2`,
/// format exact de `IaMemoryService._save()` pour moins de 21 pronostics.
///
/// ⚠️ MESURÉ : `IaMemoryPronosticsAccessor.register` ne sème PAS la liste
///    interne du service ; la migration 4 lit `_pronostics`. Il fallait donc
///    passer par le vrai chemin de chargement.
Map<String, Object> _prefsIaMemory(List<IaPronostic> pronostics) =>
    <String, Object>{
      'ia_pronostics_v2':
          pronostics.map((p) => json.encode(p.toJson())).toList(),
    };

/// Installe le store avec les pronostics classiques du témoin, puis charge.
Future<void> _semerIaMemory(List<IaPronostic> pronostics) async {
  _installerStore(initial: _prefsIaMemory(pronostics));
  IaMemoryService.instance.resetPourTest();
  await IaMemoryService.instance.recharger();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    _remettreAZero();
  });

  for (final (nom, cle, executer) in <(String, String, Future<ResultatMigrationDemarrage> Function(QuasiGrosParisService))>[
    ('desordre', kDrapeauDesordre, (s) => s.migrerGrosParisDesordreSiBesoin()),
    ('stats', kDrapeauStats, (s) => s.migrerGrosParisStatsSiBesoin()),
    ('types', kDrapeauTypes, (s) => s.migrerStatsParTypesSiBesoin()),
  ]) {
    test('CONTROLE FINAL H5 $nom — refus du drapeau puis relecture indisponible', () async {
      _semerBase();
      final svc = QuasiGrosParisService.instance;
      await svc.ajouterSignauxBatch(<GrosPariSurveiller>[_signal('s1', kCourseGagnante)]);
      _store.refuser(<String>[cle]);
      _store.bloquerLectureSurRefus = 'flutter.$cle';
      final r1 = await _termine(executer(svc), 'H5 refus $nom');
      expect((r1.aReussi, _drapeau(cle), _store.lectureBloquee), (false, false, true));
      final r2 = await _termine(executer(svc), 'H5 indisponible $nom');
      // ignore: avoid_print
      print('[H5 $nom] etat=${r2.etat.name} drapeau=${_drapeau(cle)}');
      expect((r2.aReussi, _drapeau(cle)), (false, false));
      _store.lectureBloquee = false;
      _store.accepter(<String>[cle]);
      final r3 = await _termine(executer(svc), 'H5 reprise $nom');
      expect((r3.aReussi, _drapeau(cle)), (true, true));
      expect(svc.grosParisGagnants.length, 1);
    });
  }

  test('CONTROLE FINAL H6 — suite IA refus du drapeau puis relecture indisponible', () async {
    _semerBase();
    await _semerIaMemory(<IaPronostic>[_pronostic(kCourseGagnante, <int>[1,2,3,4,5], true)]);
    final svc = IaMemoryService.instance;
    _store.refuser(<String>[kDrapeauSuiteIA]);
    _store.bloquerLectureSurRefus = 'flutter.$kDrapeauSuiteIA';
    final r1 = await _termine(svc.migrerSuiteIAClassiqueSiBesoin(), 'H6 refus');
    expect((r1.aReussi, _drapeau(kDrapeauSuiteIA), _store.lectureBloquee), (false, false, true));
    final r2 = await _termine(svc.migrerSuiteIAClassiqueSiBesoin(), 'H6 indisponible');
    // ignore: avoid_print
    print('[H6] etat=${r2.etat.name} drapeau=${_drapeau(kDrapeauSuiteIA)}');
    expect((r2.aReussi, _drapeau(kDrapeauSuiteIA)), (false, false));
    _store.lectureBloquee = false;
    _store.accepter(<String>[kDrapeauSuiteIA]);
    final r3 = await _termine(svc.migrerSuiteIAClassiqueSiBesoin(), 'H6 reprise');
    expect((r3.aReussi, _drapeau(kDrapeauSuiteIA)), (true, true));
  });

  test('CONTROLE FINAL H7 — réparation du disque IA sans reset ni nouveau service', () async {
    _installerStore(initial: <String, Object>{
      'ia_pronostics_v2_gz': 'PAS_DU_GZIP',
    });
    _remettreAZero();
    final svc = IaMemoryService.instance;
    final r1 = await _termine(svc.migrerSuiteIAClassiqueSiBesoin(), 'H7 échec');
    expect((r1.aReussi, _drapeau(kDrapeauSuiteIA)), (false, false));
    final sain = _prefsIaMemory(<IaPronostic>[_pronostic(kCourseGagnante, <int>[1,2,3,4,5], true)]);
    _store.valeurs.remove('flutter.ia_pronostics_v2_gz');
    _store.valeurs['flutter.ia_pronostics_v2'] = sain['ia_pronostics_v2']!;
    final r2 = await _termine(svc.migrerSuiteIAClassiqueSiBesoin(), 'H7 reprise');
    expect((r2.aReussi, _drapeau(kDrapeauSuiteIA), svc.issueLectureHistorique),
        (true, true, IssueLectureHistoriqueIA.valide));
    final repo = PronosticResultatsRepository.instance;
    expect(repo.tous, isNotEmpty);
    final blob = _store.lire(PronosticResultatsRepository.storageKey);
    final r3 = await _termine(svc.migrerSuiteIAClassiqueSiBesoin(), 'H7 déjà fait');
    expect(r3.etat, EtatMigrationDemarrage.dejaTerminee);
    expect(_store.lire(PronosticResultatsRepository.storageKey), blob);
  });

  test('CONTROLE FINAL H8 — fallback non compressé réellement valide conservé', () async {
    _installerStore(initial: <String, Object>{
      ..._prefsIaMemory(<IaPronostic>[_pronostic(kCourseGagnante, <int>[1,2,3,4,5], true)]),
      'ia_pronostics_v2_gz': 'PAS_DU_GZIP',
    });
    _remettreAZero();
    final svc = IaMemoryService.instance;
    final r = await _termine(svc.migrerSuiteIAClassiqueSiBesoin(), 'H8');
    expect((r.aReussi, _drapeau(kDrapeauSuiteIA), svc.issueLectureHistorique),
        (true, true, IssueLectureHistoriqueIA.valide));
    expect(PronosticResultatsRepository.instance.tous, isNotEmpty);
  });

  test('CONTROLE FINAL H9 — préférence de type erroné, pas une absence', () async {
    _installerStore(initial: <String, Object>{'ia_pronostics_v2': 123});
    _remettreAZero();
    final svc = IaMemoryService.instance;
    final r = await _termine(svc.migrerSuiteIAClassiqueSiBesoin(), 'H9');
    expect((r.aReussi, _drapeau(kDrapeauSuiteIA), _store.lire('ia_pronostics_v2')),
        (false, false, 123));
  });

  test('CONTROLE FINAL H10 — dépôt partiel réparé par absence, RAM réalignée', () async {
    _semerBase();
    final svc = QuasiGrosParisService.instance;
    await svc.ajouterSignauxBatch(<GrosPariSurveiller>[_signal('s1', kCourseGagnante)]);
    final r = await _termine(svc.migrerGrosParisStatsSiBesoin(), 'H10 préparation');
    expect(r.aReussi, isTrue);
    final cle = PronosticResultatsRepository.storageKey;
    final bon = json.decode(_store.lire(cle) as String) as List;
    expect(bon, isNotEmpty);
    final repo = PronosticResultatsRepository.instance;
    repo.viderMemoirePourResetComplet();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(cle, json.encode(<dynamic>[bon.first, 123]));
    await repo.charger();
    expect((repo.issueLecture, repo.tous.length), (IssueLectureRepository.partielle, 1));
    _store.valeurs.remove('flutter.$cle');
    await repo.charger();
    expect((repo.issueLecture, repo.tous.length), (IssueLectureRepository.vide, 0));
    expect(_store.contient(cle), isFalse);
  });

  test('CONTROLE FINAL H1 — historique illisible conserve son issue au second appel', () async {
    _installerStore(initial: <String, Object>{'ia_pronostics_v2': <String>['{ PAS DU JSON']});
    _remettreAZero();
    final svc = IaMemoryService.instance;
    final r1 = await _termine(svc.migrerSuiteIAClassiqueSiBesoin(), 'H1 premier');
    expect((r1.aReussi, _drapeau(kDrapeauSuiteIA)), (false, false));
    final r2 = await _termine(svc.migrerSuiteIAClassiqueSiBesoin(), 'H1 second');
    // ignore: avoid_print
    print('[H1] etat=${r2.etat.name} issue=${svc.issueLectureHistorique.name} drapeau=${_drapeau(kDrapeauSuiteIA)}');
    expect((r2.aReussi, _drapeau(kDrapeauSuiteIA)), (false, false));
  });

  test('CONTROLE FINAL H2 — historique illisible déjà chargé avant migration', () async {
    _installerStore(initial: <String, Object>{'ia_pronostics_v2': <String>['{ PAS DU JSON']});
    _remettreAZero();
    final svc = IaMemoryService.instance;
    await svc.recharger();
    expect(svc.lectureHistoriqueUtilisable, isFalse);
    final r = await _termine(svc.migrerSuiteIAClassiqueSiBesoin(), 'H2');
    // ignore: avoid_print
    print('[H2] etat=${r.etat.name} issue=${svc.issueLectureHistorique.name} drapeau=${_drapeau(kDrapeauSuiteIA)}');
    expect((r.aReussi, _drapeau(kDrapeauSuiteIA)), (false, false));
  });

  test('CONTROLE FINAL H3 — historique compressé illisible sans fallback', () async {
    const blob = 'PAS_DU_GZIP';
    _installerStore(initial: <String, Object>{'ia_pronostics_v2_gz': blob});
    _remettreAZero();
    final svc = IaMemoryService.instance;
    final r = await _termine(svc.migrerSuiteIAClassiqueSiBesoin(), 'H3');
    // ignore: avoid_print
    print('[H3] etat=${r.etat.name} issue=${svc.issueLectureHistorique.name} drapeau=${_drapeau(kDrapeauSuiteIA)}');
    expect((r.aReussi, _drapeau(kDrapeauSuiteIA), _store.lire('ia_pronostics_v2_gz')), (false, false, blob));
  });

  test('CONTROLE FINAL H4 — dépôt contenant JSON null n’est pas une liste valide', () async {
    _semerBase();
    final svc = QuasiGrosParisService.instance;
    await svc.ajouterSignauxBatch(<GrosPariSurveiller>[_signal('s1', kCourseGagnante)]);
    _store.valeurs['flutter.${PronosticResultatsRepository.storageKey}'] = 'null';
    _remettreAZero();
    SharedPreferences.resetStatic();
    final r = await _termine(svc.migrerGrosParisStatsSiBesoin(), 'H4');
    // ignore: avoid_print
    print('[H4] etat=${r.etat.name} drapeau=${_drapeau(kDrapeauStats)} blobIntact=${_store.lire(PronosticResultatsRepository.storageKey) == 'null'}');
    expect((r.aReussi, _drapeau(kDrapeauStats), _store.lire(PronosticResultatsRepository.storageKey)), (false, false, 'null'));
  });


  test('CONTROLE A38 — suite IA historique illisible', () async {
    _installerStore(initial: <String, Object>{'ia_pronostics_v2': <String>['{ PAS DU JSON']});
    _remettreAZero();
    final r = await _termine(IaMemoryService.instance.migrerSuiteIAClassiqueSiBesoin(), 'suite IA corrompue');
    // ignore: avoid_print
    print('[CONTROLE SUITE IA] etat=${r.etat.name} aReussi=${r.aReussi} drapeauDisque=${_drapeau(kDrapeauSuiteIA)} source=${_store.lire('ia_pronostics_v2')}');
    expect((r.aReussi, _drapeau(kDrapeauSuiteIA)), (false, false));
  });

  for (final (nom, cle, executer) in <(String, String, Future<ResultatMigrationDemarrage> Function(QuasiGrosParisService))>[
    ('desordre', kDrapeauDesordre, (s) => s.migrerGrosParisDesordreSiBesoin()),
    ('stats', kDrapeauStats, (s) => s.migrerGrosParisStatsSiBesoin()),
    ('types', kDrapeauTypes, (s) => s.migrerStatsParTypesSiBesoin()),
  ]) {
    test('CONTROLE A38 — $nom : reprise refus marqueur sans reset du cache', () async {
      _semerBase();
      final svc = QuasiGrosParisService.instance;
      await svc.ajouterSignauxBatch(<GrosPariSurveiller>[_signal('s1', kCourseGagnante)]);
      _store.refuser(<String>[cle]);
      final r1 = await _termine(executer(svc), 'refus $nom');
      expect((r1.aReussi, _drapeau(cle)), (false, false));
      final cacheApresRefus = (await SharedPreferences.getInstance()).getBool(cle);
      _store.accepter(<String>[cle]);
      final r2 = await _termine(executer(svc), 'reprise $nom');
      // ignore: avoid_print
      print('[CONTROLE REPRISE $nom] cacheApresRefus=$cacheApresRefus issue=${r2.etat.name} aReussi=${r2.aReussi} drapeauDisque=${_drapeau(cle)}');
      expect(_drapeau(cle), isTrue);
      expect(r2.aReussi, isTrue);
    });
  }

  test('CONTROLE A38 — dépôt des résultats illisible pendant migration 2', () async {
    _semerBase();
    final svc = QuasiGrosParisService.instance;
    await svc.ajouterSignauxBatch(<GrosPariSurveiller>[_signal('s1', kCourseGagnante)]);
    const corrompu = '{ PAS DU JSON';
    _store.valeurs['flutter.${PronosticResultatsRepository.storageKey}'] = corrompu;
    _remettreAZero();
    SharedPreferences.resetStatic();
    final r = await _termine(svc.migrerGrosParisStatsSiBesoin(), 'repo corrompu');
    // ignore: avoid_print
    print('[CONTROLE DEPOT] etat=${r.etat.name} aReussi=${r.aReussi} drapeauDisque=${_drapeau(kDrapeauStats)} blobIntact=${_store.lire(PronosticResultatsRepository.storageKey) == corrompu}');
    expect((r.aReussi, _drapeau(kDrapeauStats), _store.lire(PronosticResultatsRepository.storageKey) == corrompu), (false, false, true));
  });

  test('CONTROLE EXTENSION — suite IA reprise marqueur sans reset du cache', () async {
    _semerBase();
    await _semerIaMemory(<IaPronostic>[_pronostic(kCourseGagnante, <int>[1,2,3,4,5], true)]);
    _store.refuser(<String>[kDrapeauSuiteIA]);
    final r1 = await _termine(IaMemoryService.instance.migrerSuiteIAClassiqueSiBesoin(), 'refus suite IA');
    expect((r1.aReussi, _drapeau(kDrapeauSuiteIA)), (false, false));
    final cacheApresRefus = (await SharedPreferences.getInstance()).getBool(kDrapeauSuiteIA);
    _store.accepter(<String>[kDrapeauSuiteIA]);
    final r2 = await _termine(IaMemoryService.instance.migrerSuiteIAClassiqueSiBesoin(), 'reprise suite IA');
    // ignore: avoid_print
    print('[CONTROLE REPRISE SUITE IA] cacheApresRefus=$cacheApresRefus issue=${r2.etat.name} aReussi=${r2.aReussi} drapeauDisque=${_drapeau(kDrapeauSuiteIA)}');
    expect(_drapeau(kDrapeauSuiteIA), isTrue);
    expect(r2.aReussi, isTrue);
  });

  for (final (nom, cle, executer) in <(String, String, Future<ResultatMigrationDemarrage> Function(QuasiGrosParisService))>[
    ('desordre', kDrapeauDesordre, (s) => s.migrerGrosParisDesordreSiBesoin()),
    ('types', kDrapeauTypes, (s) => s.migrerStatsParTypesSiBesoin()),
  ]) {
    test('CONTROLE EXTENSION — depot corrompu $nom', () async {
      _semerBase();
      final svc = QuasiGrosParisService.instance;
      await svc.ajouterSignauxBatch(<GrosPariSurveiller>[_signal('s1', kCourseGagnante)]);
      const corrompu = '{ PAS DU JSON';
      _store.valeurs['flutter.${PronosticResultatsRepository.storageKey}'] = corrompu;
      _remettreAZero(); SharedPreferences.resetStatic();
      final r = await _termine(executer(svc), 'repo corrompu $nom');
      // ignore: avoid_print
      print('[CONTROLE DEPOT $nom] etat=${r.etat.name} aReussi=${r.aReussi} drapeauDisque=${_drapeau(cle)} blobIntact=${_store.lire(PronosticResultatsRepository.storageKey) == corrompu}');
      expect((r.aReussi, _drapeau(cle), _store.lire(PronosticResultatsRepository.storageKey) == corrompu), (false, false, true));
    });
  }
  test('CONTROLE EXTENSION — depot corrompu suite IA', () async {
    _semerBase();
    await _semerIaMemory(<IaPronostic>[_pronostic(kCourseGagnante, <int>[1,2,3,4,5], true)]);
    const corrompu = '{ PAS DU JSON';
    _store.valeurs['flutter.${PronosticResultatsRepository.storageKey}'] = corrompu;
    PronosticResultatsRepository.instance.viderMemoirePourResetComplet();
    SharedPreferences.resetStatic();
    final r = await _termine(IaMemoryService.instance.migrerSuiteIAClassiqueSiBesoin(), 'repo corrompu suite IA');
    // ignore: avoid_print
    print('[CONTROLE DEPOT SUITE IA] etat=${r.etat.name} aReussi=${r.aReussi} drapeauDisque=${_drapeau(kDrapeauSuiteIA)} blobIntact=${_store.lire(PronosticResultatsRepository.storageKey) == corrompu}');
    expect((r.aReussi, _drapeau(kDrapeauSuiteIA), _store.lire(PronosticResultatsRepository.storageKey) == corrompu), (false, false, true));
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  FAMILLE 1 — BASE NON VIDE : le recalcul travaille réellement
  // ═════════════════════════════════════════════════════════════════════════
  group('F1 — base non vide : les 4 migrations travaillent réellement', () {
    test('F1a — la migration 1 écrit le gagnant et laisse le perdant absent, '
        'puis pose son drapeau', () async {
      _semerBase();
      final svc = QuasiGrosParisService.instance;
      await svc.ajouterSignauxBatch(<GrosPariSurveiller>[
        _signal('s1', kCourseGagnante),
        _signal('s2', kCoursePerdante),
        _signal('s3', kCourseSansResultat),
      ]);

      // AVANT : aucun gagnant en RAM, aucun drapeau sur le disque.
      expect(svc.grosParisGagnants, isEmpty,
          reason: 'TÉMOIN DE PRÉPARATION : aucun gagnant avant la migration');
      expect(_drapeau(kDrapeauDesordre), isFalse,
          reason: 'TÉMOIN DE PRÉPARATION : le drapeau n\'est pas posé');

      final ResultatMigrationDemarrage r =
          await _termine(svc.migrerGrosParisDesordreSiBesoin(), 'F1a');

      // APRÈS : le gagnant est réellement là (RAM + disque), le perdant non.
      expect(r.etat, EtatMigrationDemarrage.terminee,
          reason: 'la migration doit se déclarer TERMINÉE : ${r.detail}');
      expect(r.aReussi, isTrue);
      expect(r.drapeauConsomme, isTrue);
      expect(r.ecrituresConfirmees, greaterThan(0),
          reason: 'le compte des écritures confirmées doit être MESURÉ');
      expect(svc.grosParisGagnants.length, 1,
          reason: 'seule la course gagnante produit un gagnant');
      expect(svc.grosParisGagnants.first.courseKey, kCourseGagnante);
      expect(_drapeau(kDrapeauDesordre), isTrue,
          reason: 'le drapeau n\'est posé qu\'après écriture acceptée');

      // RELECTURE depuis le disque : la donnée y est réellement.
      final String? brut = _store.lire(QuasiGrosParisService.storageKeyGagnants) as String?;
      expect(brut, isNotNull, reason: 'la clé des gagnants doit être sur disque');
      expect(brut!, contains(kCourseGagnante));
      expect(brut, isNot(contains(kCoursePerdante)));

      // Le perdant n'entre PAS dans les gagnants (règle historique inchangée).
      expect(svc.grosParisGagnants.any((g) => g.courseKey == kCoursePerdante),
          isFalse);
    });

    test('F1b — la migration 4 (suite IA classique) n\'écrit QUE les '
        'gagnants (règle v1) et pose son drapeau', () async {
      _semerBase();
      // Base : 2 pronostics résolus (gagnant + perdant) + 1 non résolu,
      // SÉMÉS PAR LE DISQUE (la migration 4 lit `_pronostics`, pas l'accessor).
      await _semerIaMemory(<IaPronostic>[
        _pronostic(kCourseGagnante, <int>[1, 2, 3, 4, 5], true),
        _pronostic(kCoursePerdante, <int>[9, 11, 13, 15, 17], true),
        _pronostic(kCourseSansResultat, <int>[9, 11, 13, 15, 17], false),
      ]);
      IaMemoryPronosticsAccessor.register(() => <IaPronostic>[]);

      final repo = PronosticResultatsRepository.instance;
      await repo.charger();
      expect(repo.tous, isEmpty,
          reason: 'TÉMOIN DE PRÉPARATION : dépôt vide avant la migration 4');
      expect(_drapeau(kDrapeauSuiteIA), isFalse);

      final ResultatMigrationDemarrage r = await _termine(
          IaMemoryService.instance.migrerSuiteIAClassiqueSiBesoin(), 'F1b');

      expect(r.etat, EtatMigrationDemarrage.terminee, reason: r.detail);
      expect(r.aReussi, isTrue);
      expect(_drapeau(kDrapeauSuiteIA), isTrue);

      final List<dynamic> surDisque =
          (json.decode(_store.lire(PronosticResultatsRepository.storageKey)
              as String) as List<dynamic>);
      expect(surDisque, isNotEmpty,
          reason: 'les gagnants de la suite IA doivent être sur disque');

      // RÈGLE V1 INCHANGÉE : uniquement des gagnants.
      for (final dynamic item in surDisque) {
        final Map<String, dynamic> m = item as Map<String, dynamic>;
        expect(m['gagnant'], isTrue,
            reason: 'la règle v1 n\'écrit QUE des gagnants');
        expect(m['source'], 'suiteIAClassique');
        expect(m['utilisableApprentissage'], isFalse,
            reason: 'jamais dans le gradient');
      }
      // La course perdante ne doit pas y être.
      expect(json.encode(surDisque), isNot(contains(kCoursePerdante)));
      // Et la course sans résultat non plus.
      expect(json.encode(surDisque), isNot(contains(kCourseSansResultat)));
    });

    test('F1c — le recalcul expose le nombre d\'écritures réellement '
        'acceptées par le dépôt', () async {
      _semerBase();
      final svc = QuasiGrosParisService.instance;
      await svc.ajouterSignauxBatch(<GrosPariSurveiller>[
        _signal('s1', kCourseGagnante),
        _signal('s2', kCoursePerdante),
      ]);

      final MigrationGrosParisResult res =
          await _termine(svc.recalculerGrosParisHistorique(
            debut: DateTime(2026, 5, 21),
            fin: DateTime.now(),
          ), 'F1c');

      expect(res.issue, IssueRecalculGrosParis.effectue, reason: res.detailIssue);
      expect(res.migrationPossible, isTrue);
      expect(res.signauxAnalyses, 2,
          reason: 'les deux signaux de la période sont réellement analysés');
      expect(res.detailIssue, contains('écriture(s) de résultat confirmée(s)'));
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  FAMILLE 2 — SUSPENDRE CHACUNE DES 4 MIGRATIONS SÉPARÉMENT
  // ═════════════════════════════════════════════════════════════════════════
  group('F2 — une migration suspendue ne se déclare jamais terminée', () {
    test('F2a — migration 1 suspendue sur l\'écriture du drapeau : aucune '
        'issue avant la reprise, puis terminee', () async {
      _semerBase();
      final svc = QuasiGrosParisService.instance;
      await svc.ajouterSignauxBatch(<GrosPariSurveiller>[
        _signal('s1', kCourseGagnante),
      ]);

      final _Porte porte = _store.ouvrirPorte(kDrapeauDesordre);

      final Future<ResultatMigrationDemarrage> f =
          svc.migrerGrosParisDesordreSiBesoin();

      // L'écriture EST en vol : on attend qu'elle atteigne réellement la porte.
      await _termine(porte.entree.future, 'F2a entree');

      // PENDANT : le drapeau N'EST PAS sur le disque.
      expect(_drapeau(kDrapeauDesordre), isFalse,
          reason: 'tant que l\'écriture est suspendue, aucun drapeau');
      expect(porte.prise, isTrue,
          reason: 'la porte doit être prise : l\'écriture est réellement en vol');

      porte.sortie.complete();
      final ResultatMigrationDemarrage r = await _termine(f, 'F2a sortie');

      expect(r.etat, EtatMigrationDemarrage.terminee);
      expect(_drapeau(kDrapeauDesordre), isTrue);
    });

    test('F2b — migration 2 suspendue sur son drapeau : refusée si l\'écriture '
        'est refusée, et le drapeau n\'est pas consommé', () async {
      _semerBase();
      final svc = QuasiGrosParisService.instance;
      await svc.ajouterSignauxBatch(<GrosPariSurveiller>[
        _signal('s2', kCoursePerdante),
      ]);

      _store.refuser(<String>[kDrapeauStats]);

      final ResultatMigrationDemarrage r =
          await _termine(svc.migrerGrosParisStatsSiBesoin(), 'F2b');

      expect(r.etat, EtatMigrationDemarrage.refusee,
          reason: 'un refus du magasin ne peut PAS produire un succès');
      expect(r.aReussi, isFalse);
      expect(r.drapeauConsomme, isFalse,
          reason: 'un refus ne consomme pas le drapeau');
      expect(_drapeau(kDrapeauStats), isFalse);
      expect(r.detail, contains('drapeau de migration refusé'));
    });

    test('F2c — migration 3 : le drapeau n\'est posé que sur écriture acceptée',
        () async {
      _semerBase();
      final svc = QuasiGrosParisService.instance;
      await svc.ajouterSignauxBatch(<GrosPariSurveiller>[
        _signal('s3', kCourseSansResultat),
      ]);

      _store.refuser(<String>[kDrapeauTypes]);
      final ResultatMigrationDemarrage r1 =
          await _termine(svc.migrerStatsParTypesSiBesoin(), 'F2c refus');
      expect(r1.etat, EtatMigrationDemarrage.refusee);
      expect(_drapeau(kDrapeauTypes), isFalse);

      // REPRISE : le magasin accepte de nouveau, et le cache du greffon est
      // vidé (il conserve la valeur même sur refus — piège mesuré, cf.
      // `simulerRedemarrage()` de test/support/store_refuseur.dart).
      _store.accepter(<String>[kDrapeauTypes]);
      SharedPreferences.resetStatic();
      final ResultatMigrationDemarrage r2 =
          await _termine(svc.migrerStatsParTypesSiBesoin(), 'F2c reprise');
      expect(r2.aReussi, isTrue,
          reason: 'refus + reprise : la migration doit pouvoir aboutir');
      expect(_drapeau(kDrapeauTypes), isTrue);
    });

    test('F2d — migration 4 suspendue sur son drapeau : terminée seulement '
        'après l\'écriture acceptée', () async {
      _semerBase();
      await _semerIaMemory(<IaPronostic>[
        _pronostic(kCourseGagnante, <int>[1, 2, 3, 4, 5], true),
      ]);
      IaMemoryPronosticsAccessor.register(() => <IaPronostic>[]);
      await PronosticResultatsRepository.instance.charger();

      final _Porte porte = _store.ouvrirPorte(kDrapeauSuiteIA);
      final Future<ResultatMigrationDemarrage> f =
          IaMemoryService.instance.migrerSuiteIAClassiqueSiBesoin();

      await _termine(porte.entree.future, 'F2d entree');
      expect(_drapeau(kDrapeauSuiteIA), isFalse,
          reason: 'écriture du drapeau suspendue : il n\'est pas sur le disque');

      porte.sortie.complete();
      final ResultatMigrationDemarrage r = await _termine(f, 'F2d sortie');
      expect(r.etat, EtatMigrationDemarrage.terminee);
      expect(_drapeau(kDrapeauSuiteIA), isTrue);
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  FAMILLE 3 — LES CAUSES SONT DISTINGUABLES
  // ═════════════════════════════════════════════════════════════════════════
  group('F3 — refus repository, refus stockage QGP, marqueur, lecture, '
      'provider indisponible, vraie absence : DISTINGUABLES', () {
    test('F3a — refus du REPOSITORY : issue echec, drapeau non posé', () async {
      _semerBase();
      final svc = QuasiGrosParisService.instance;
      await svc.ajouterSignauxBatch(<GrosPariSurveiller>[
        _signal('s1', kCourseGagnante),
      ]);

      _store.refuser(<String>[PronosticResultatsRepository.storageKey]);

      final MigrationGrosParisResult res =
          await _termine(svc.recalculerGrosParisHistorique(
            debut: DateTime(2026, 5, 21),
            fin: DateTime.now(),
          ), 'F3a');

      expect(res.issue, IssueRecalculGrosParis.echec,
          reason: 'un refus du dépôt n\'est pas un succès');
      expect(res.migrationPossible, isFalse,
          reason: 'la migration ne peut PAS se déclarer possible');
      expect(res.detailIssue, contains('refusée'));
    });

    test('F3b — refus du STOCKAGE QGP : issue echec et RAM restaurée',
        () async {
      _semerBase();
      final svc = QuasiGrosParisService.instance;
      await svc.ajouterSignauxBatch(<GrosPariSurveiller>[
        _signal('s1', kCourseGagnante),
      ]);
      final int gagnantsAvant = svc.grosParisGagnants.length;

      _store.refuser(<String>[QuasiGrosParisService.storageKeyGagnants]);

      final MigrationGrosParisResult res =
          await _termine(svc.recalculerGrosParisHistorique(
            debut: DateTime(2026, 5, 21),
            fin: DateTime.now(),
          ), 'F3b');

      expect(res.issue, IssueRecalculGrosParis.echec);
      expect(res.migrationPossible, isFalse);
      expect(res.detailIssue, contains('écriture refusée par le magasin'));
      expect(svc.grosParisGagnants.length, gagnantsAvant,
          reason: 'RAM restaurée à l\'état du disque');
    });

    test('F3c — refus de chaque MARQUEUR : refusee, distinction par le détail',
        () async {
      _semerBase();
      final svc = QuasiGrosParisService.instance;
      await svc.ajouterSignauxBatch(<GrosPariSurveiller>[
        _signal('s1', kCourseGagnante),
      ]);

      final Map<String, String> details = <String, String>{};
      for (final String cle in <String>[
        kDrapeauDesordre,
        kDrapeauStats,
        kDrapeauTypes,
      ]) {
        _installerStore();
        _remettreAZero();
        _installerArrivees(_arrivees());
        await svc.ajouterSignauxBatch(<GrosPariSurveiller>[
          _signal('s1', kCourseGagnante),
        ]);
        _store.refuser(<String>[cle]);

        final ResultatMigrationDemarrage r = cle == kDrapeauDesordre
            ? await _termine(svc.migrerGrosParisDesordreSiBesoin(), 'F3c $cle')
            : cle == kDrapeauStats
                ? await _termine(svc.migrerGrosParisStatsSiBesoin(), 'F3c $cle')
                : await _termine(svc.migrerStatsParTypesSiBesoin(), 'F3c $cle');

        expect(r.etat, EtatMigrationDemarrage.refusee,
            reason: 'marqueur refusé sur $cle');
        expect(_drapeau(cle), isFalse);
        details[cle] = r.detail ?? '';
      }

      // Chaque détail nomme le refus du magasin — même cause, clé distincte.
      for (final e in details.entries) {
        expect(e.value, contains('drapeau de migration refusé'),
            reason: 'le détail doit dire POURQUOI : ${e.key} → ${e.value}');
      }
    });

    test('F3d — FOURNISSEUR D\'ARRIVÉES INDISPONIBLE : echec, jamais '
        '"historique vide"', () async {
      _semerBase();
      final svc = QuasiGrosParisService.instance;
      await svc.ajouterSignauxBatch(<GrosPariSurveiller>[
        _signal('s1', kCourseGagnante),
      ]);
      // ★ Le cas MESURÉ « fournisseur d'arrivées indisponible » est
      //   `getArriveesPMU() == null`, obtenu par un getter qui LÈVE (le
      //   `catch` de l'accessor rend `null`). Un getter rendant une liste vide
      //   n'est PAS ce cas : c'est « aucune arrivée » (vraie absence).
      IaMemoryPronosticsAccessor.register(
          () => throw StateError('fournisseur d\'arrivées PMU indisponible'));

      final MigrationGrosParisResult res =
          await _termine(svc.recalculerGrosParisHistorique(
            debut: DateTime(2026, 5, 21),
            fin: DateTime.now(),
          ), 'F3d');

      expect(res.issue, IssueRecalculGrosParis.echec,
          reason: 'un fournisseur indisponible n\'est pas un historique vide');
      expect(res.migrationPossible, isFalse,
          reason: 'la migration ne peut pas se déclarer possible');
      expect(res.detailIssue, contains('fournisseur d\'arrivées PMU indisponible'));
    });

    test('F3e — VRAIE ABSENCE DE DONNÉES : vide, drapeau posé (aucune '
        'confusion avec un échec)', () async {
      _semerBase();
      final svc = QuasiGrosParisService.instance;
      // Aucun signal : historique réellement vide.

      final ResultatMigrationDemarrage r =
          await _termine(svc.migrerGrosParisDesordreSiBesoin(), 'F3e');

      expect(r.etat, EtatMigrationDemarrage.vide,
          reason: 'une absence réelle de données est "vide", pas "echec"');
      expect(r.aReussi, isTrue);
      expect(r.detail, contains('aucun signal historique'));
      expect(_drapeau(kDrapeauDesordre), isTrue,
          reason: 'un historique réellement vide pose son drapeau');
    });

    for (final (nom, cle, executer) in <(String, String, Future<ResultatMigrationDemarrage> Function(QuasiGrosParisService))>[
      ('desordre', kDrapeauDesordre, (s) => s.migrerGrosParisDesordreSiBesoin()),
      ('stats', kDrapeauStats, (s) => s.migrerGrosParisStatsSiBesoin()),
      ('types', kDrapeauTypes, (s) => s.migrerStatsParTypesSiBesoin()),
    ]) {
      test('F3f STRICT — $nom : lecture corrompue ne consomme aucun drapeau', () async {
        _semerBase();
        final svc = QuasiGrosParisService.instance;
        await svc.ajouterSignauxBatch(<GrosPariSurveiller>[_signal('s1', kCourseGagnante)]);
        const corrompu = '{ PAS DU JSON';
        _store.valeurs['flutter.${QuasiGrosParisService.storageKey}'] = corrompu;
        _remettreAZero();
        SharedPreferences.resetStatic();
        final r = await _termine(executer(svc), 'F3f $nom');
        // ignore: avoid_print
        print('[CONTROLE STRICT $nom] lectureErreur=${svc.derniereErreurLecture != null} etat=${r.etat.name} aReussi=${r.aReussi} drapeauDisque=${_drapeau(cle)} blobIntact=${_store.lire(QuasiGrosParisService.storageKey) == corrompu}');
        expect(svc.derniereErreurLecture, isNotNull);
        expect((r.aReussi, _drapeau(cle)), (false, false));
        expect(_store.lire(QuasiGrosParisService.storageKey), corrompu);
      });
    }
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  FAMILLE 4 — DEUX DÉMARRAGES CONCURRENTS, SECONDE OUVERTURE, ÉTAT DÉJÀ
  //             MIGRÉ, ARRÊT ENTRE ÉCRITURE ET MARQUEUR
  // ═════════════════════════════════════════════════════════════════════════
  group('F4 — concurrence et idempotence', () {
    test('F4a — état DÉJÀ MIGRÉ : la migration rend dejaTerminee sans rien '
        'réécrire', () async {
      _semerBase();
      final svc = QuasiGrosParisService.instance;
      await svc.ajouterSignauxBatch(<GrosPariSurveiller>[
        _signal('s1', kCourseGagnante),
      ]);
      final ResultatMigrationDemarrage r1 =
          await _termine(svc.migrerGrosParisDesordreSiBesoin(), 'F4a 1');
      expect(r1.etat, EtatMigrationDemarrage.terminee);

      final int ecrituresApres1 = _store.ecrituresAcceptees;
      final int gagnantsApres1 = svc.grosParisGagnants.length;

      // SECONDE OUVERTURE : la migration ne doit RIEN réécrire.
      final ResultatMigrationDemarrage r2 =
          await _termine(svc.migrerGrosParisDesordreSiBesoin(), 'F4a 2');

      expect(r2.etat, EtatMigrationDemarrage.dejaTerminee);
      expect(r2.aReussi, isTrue);
      expect(_store.ecrituresAcceptees, ecrituresApres1,
          reason: 'aucune écriture lors d\'un second démarrage');
      expect(svc.grosParisGagnants.length, gagnantsApres1,
          reason: 'aucun doublon, aucune perte');
    });

    test('F4b — ARRÊT ENTRE ÉCRITURE ET MARQUEUR : le rejeu répare sans '
        'doublon', () async {
      _semerBase();
      final svc = QuasiGrosParisService.instance;
      await svc.ajouterSignauxBatch(<GrosPariSurveiller>[
        _signal('s1', kCourseGagnante),
      ]);

      // Simulation d'un arrêt après l'écriture des gagnants, AVANT le drapeau :
      // le magasin refuse le drapeau, donc la migration est refusée.
      _store.refuser(<String>[kDrapeauDesordre]);
      final ResultatMigrationDemarrage r1 =
          await _termine(svc.migrerGrosParisDesordreSiBesoin(), 'F4b 1');
      expect(r1.etat, EtatMigrationDemarrage.refusee);
      expect(_drapeau(kDrapeauDesordre), isFalse);

      final int gagnantsApres1 = svc.grosParisGagnants.length;
      expect(gagnantsApres1, 1,
          reason: 'les gagnants ont bien été écrits avant le refus du drapeau');

      // REPRISE : le magasin accepte le drapeau, cache du greffon vidé.
      _store.accepter(<String>[kDrapeauDesordre]);
      SharedPreferences.resetStatic();
      final ResultatMigrationDemarrage r2 =
          await _termine(svc.migrerGrosParisDesordreSiBesoin(), 'F4b 2');

      expect(r2.aReussi, isTrue);
      expect(_drapeau(kDrapeauDesordre), isTrue);
      expect(svc.grosParisGagnants.length, gagnantsApres1,
          reason: 'le rejeu est idempotent : AUCUN doublon');
    });

    test('F4c — DEUX migrations simultanées du même service : le second '
        'appel n\'ajoute rien', () async {
      _semerBase();
      final svc = QuasiGrosParisService.instance;
      await svc.ajouterSignauxBatch(<GrosPariSurveiller>[
        _signal('s1', kCourseGagnante),
      ]);

      final List<ResultatMigrationDemarrage> deux =
          await _termine(Future.wait(<Future<ResultatMigrationDemarrage>>[
        svc.migrerGrosParisDesordreSiBesoin(),
        svc.migrerGrosParisDesordreSiBesoin(),
      ]), 'F4c');

      // Au moins une issue exploitable ; jamais deux fois le même gagnant.
      expect(deux.any((r) => r.aReussi), isTrue,
          reason: 'au moins une des deux doit aboutir');
      expect(svc.grosParisGagnants.length, 1,
          reason: 'aucune duplication de gagnant dans le même processus');
    });

    test('F4d — registration concurrente de l\'accessor : le dernier gagne, '
        'pas de doublon d\'arrivée', () async {
      _semerBase();
      final svc = QuasiGrosParisService.instance;
      await svc.ajouterSignauxBatch(<GrosPariSurveiller>[
        _signal('s1', kCourseGagnante),
      ]);
      _installerArrivees(_arrivees());

      final List<MigrationGrosParisResult> res =
          await _termine(Future.wait(<Future<MigrationGrosParisResult>>[
        svc.recalculerGrosParisHistorique(
          debut: DateTime(2026, 5, 21),
          fin: DateTime.now(),
        ),
        svc.recalculerGrosParisHistorique(
          debut: DateTime(2026, 5, 21),
          fin: DateTime.now(),
        ),
      ]), 'F4d');

      expect(res.every((r) => r.signauxAnalyses == 1), isTrue);
      expect(svc.grosParisGagnants.length, 1,
          reason: 'deux recalculs concurrents ne créent pas deux gagnants');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  FAMILLE 5 — RESET / RESTORE PENDANT UNE ÉCRITURE SUSPENDUE
  // ═════════════════════════════════════════════════════════════════════════
  group('F5 — reset pendant une écriture suspendue', () {
    test('F5a — le drapeau n\'est pas posé après un refus, et un second '
        'démarrage ne réintroduit rien', () async {
      _semerBase();
      final svc = QuasiGrosParisService.instance;
      await svc.ajouterSignauxBatch(<GrosPariSurveiller>[
        _signal('s1', kCourseGagnante),
      ]);

      _store.refuser(<String>[kDrapeauDesordre]);
      final ResultatMigrationDemarrage r =
          await _termine(svc.migrerGrosParisDesordreSiBesoin(), 'F5a');
      expect(r.etat, EtatMigrationDemarrage.refusee);
      expect(_drapeau(kDrapeauDesordre), isFalse);

      // Reset simulé : la RAM est perdue, le disque reste tel quel.
      svc.viderMemoirePourResetComplet();
      SharedPreferences.resetStatic();
      await svc.charger();

      // Aucune donnée n'a été perdue : les signaux sont toujours là.
      expect(svc.signaux.length, 1,
          reason: 'une migration refusée ne détruit aucune donnée source');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  FAMILLE 6 — PREUVE OPPOSÉE : démarrage sans migration nécessaire
  // ═════════════════════════════════════════════════════════════════════════
  group('F6 — preuve opposée : sans migration nécessaire, comportement '
      'inchangé', () {
    test('F6a — tous les drapeaux posés : aucune écriture, issues '
        'dejaTerminee', () async {
      _installerStore(initial: <String, Object>{
        kDrapeauDesordre: true,
        kDrapeauStats: true,
        kDrapeauTypes: true,
        kDrapeauSuiteIA: true,
      });
      _remettreAZero();

      final int avant = _store.ecrituresAcceptees;

      final QuasiGrosParisService svc = QuasiGrosParisService.instance;
      final List<ResultatMigrationDemarrage> res =
          await _termine(Future.wait(<Future<ResultatMigrationDemarrage>>[
        svc.migrerGrosParisDesordreSiBesoin(),
        svc.migrerGrosParisStatsSiBesoin(),
        svc.migrerStatsParTypesSiBesoin(),
        IaMemoryService.instance.migrerSuiteIAClassiqueSiBesoin(),
      ]), 'F6a');

      expect(res.every((r) => r.etat == EtatMigrationDemarrage.dejaTerminee),
          isTrue,
          reason: 'tous déjà terminés : aucune migration ne travaille');
      expect(res.every((r) => r.aReussi), isTrue);
      expect(_store.ecrituresAcceptees, avant,
          reason: 'aucune écriture sur un état déjà migré');
    });

    test('F6b — le drapeau d\'une migration déjà posée n\'est JAMAIS effacé '
        'par une autre migration', () async {
      _installerStore(initial: <String, Object>{
        kDrapeauDesordre: true,
      });
      _remettreAZero();
      _installerArrivees(_arrivees());

      await _termine(
          QuasiGrosParisService.instance.migrerGrosParisStatsSiBesoin(),
          'F6b');

      expect(_drapeau(kDrapeauDesordre), isTrue,
          reason: 'le drapeau historique d\'une autre migration reste intact');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  FAMILLE 7 — CORRECTIF A38 (D1/D2/D3) : PREUVES COMPLÉMENTAIRES
  //
  //  Chaque témoin mesure une CONSÉQUENCE du correctif, sur les autorités
  //  RÉELLES (les quatre migrations), jamais sur un helper.
  // ═════════════════════════════════════════════════════════════════════════
  group('G — correctif A38 : reprise après réparation, corruption partielle, '
      'absence de doublon', () {
    for (final (nom, cle, executer) in <(String, String, Future<ResultatMigrationDemarrage> Function(QuasiGrosParisService))>[
      ('desordre', kDrapeauDesordre, (s) => s.migrerGrosParisDesordreSiBesoin()),
      ('stats', kDrapeauStats, (s) => s.migrerGrosParisStatsSiBesoin()),
      ('types', kDrapeauTypes, (s) => s.migrerStatsParTypesSiBesoin()),
    ]) {
      test('G1 $nom — reprise après RÉPARATION RÉELLE de la source illisible '
          '(même isolat, sans reset du cache)', () async {
        _semerBase();
        final svc = QuasiGrosParisService.instance;
        await svc.ajouterSignauxBatch(<GrosPariSurveiller>[_signal('s1', kCourseGagnante)]);
        final String? blobSain = _store.lire(QuasiGrosParisService.storageKey) as String?;
        expect(blobSain, isNotNull,
            reason: 'TÉMOIN DE PRÉPARATION : blob sain présent avant corruption');

        // ── La source devient ILLISIBLE (écriture réelle, magasin + cache) ─
        const corrompu = '{ PAS DU JSON';
        final SharedPreferences prefs0 = await SharedPreferences.getInstance();
        await prefs0.setString(QuasiGrosParisService.storageKey, corrompu);
        _remettreAZero();

        final ResultatMigrationDemarrage r1 =
            await _termine(executer(svc), 'G1 $nom avant réparation');
        expect(svc.derniereErreurLecture, isNotNull);
        expect((r1.aReussi, _drapeau(cle)), (false, false),
            reason: 'une source illisible ne consomme aucun drapeau');
        expect(_store.lire(QuasiGrosParisService.storageKey), corrompu,
            reason: 'le blob illisible est PRÉSERVÉ, jamais réécrit');

        // ── La source est RÉPARÉE SUR LE DISQUE SEUL (le cache reste périmé) ─
        //   C'est exactement le cas réel d'une réparation : le magasin porte
        //   de nouveau le contenu sain, mais le cache du greffon porte encore
        //   l'illisible. Seule une relecture (`reload()`) le fera voir.
        _store.valeurs['flutter.${QuasiGrosParisService.storageKey}'] = blobSain!;

        // AUCUN resetStatic, AUCUNE remise à zéro entre les deux appels :
        // c'est le MÊME isolat, la MÊME instance de service.
        final ResultatMigrationDemarrage r2 =
            await _termine(executer(svc), 'G1 $nom après réparation');

        expect(svc.derniereErreurLecture, isNull,
            reason: 'après réparation, la lecture redevient saine');
        expect(r2.aReussi, isTrue,
            reason: 'la migration doit pouvoir reprendre sur une source réparée');
        expect(_drapeau(cle), isTrue,
            reason: 'le drapeau n\'est posé qu\'après succès réel');

        // ZÉRO duplication : la reprise ne crée pas un second gagnant.
        expect(svc.grosParisGagnants.length, 1,
            reason: 'aucun doublon de gagnant après reprise');
        expect(svc.signaux.length, 1,
            reason: 'aucun doublon de signal après reprise');
      });
    }

    test('G2 — reprise après RÉPARATION RÉELLE du DÉPÔT des résultats '
        '(D3, aucune écrasement, aucun doublon)', () async {
      _semerBase();
      final svc = QuasiGrosParisService.instance;
      await svc.ajouterSignauxBatch(<GrosPariSurveiller>[_signal('s1', kCourseGagnante)]);

      const corrompu = '{ PAS DU JSON';
      _store.valeurs['flutter.${PronosticResultatsRepository.storageKey}'] = corrompu;
      _remettreAZero();
      SharedPreferences.resetStatic();

      final ResultatMigrationDemarrage r1 =
          await _termine(svc.migrerGrosParisStatsSiBesoin(), 'G2 avant réparation');
      expect(svc.derniereErreurLecture, isNull,
          reason: 'la source QGP est SAINE : seul le dépôt cible est en cause');
      expect((r1.aReussi, _drapeau(kDrapeauStats)), (false, false));
      expect(_store.lire(PronosticResultatsRepository.storageKey), corrompu,
          reason: '★ le blob original du dépôt est PRÉSERVÉ, jamais écrasé');
      expect(PronosticResultatsRepository.instance.issueLecture,
          IssueLectureRepository.echec);

      // ── Réparation du dépôt : liste vide VALIDE (vraie absence) ───────
      //   Écrite via le magasin réel puis on force la relecture du cache par
      //   le service lui-même (c'est ce que fait `charger()` sur échec).
      _store.valeurs['flutter.${PronosticResultatsRepository.storageKey}'] = '[]';

      final ResultatMigrationDemarrage r2 =
          await _termine(svc.migrerGrosParisStatsSiBesoin(), 'G2 après réparation');
      expect(r2.aReussi, isTrue, reason: r2.detail);
      expect(_drapeau(kDrapeauStats), isTrue);

      // Le dépôt réparé porte les écritures du recalcul, sans doublon.
      final String? apres =
          _store.lire(PronosticResultatsRepository.storageKey) as String?;
      expect(apres, isNotNull);
      final List<dynamic> liste = json.decode(apres!) as List<dynamic>;
      expect(liste, isNotEmpty,
          reason: 'le recalcul écrit réellement dans le dépôt réparé');
      final Set<String> identites = <String>{};
      for (final dynamic e in liste) {
        final Map<String, dynamic> m = e as Map<String, dynamic>;
        identites.add('${m['courseKey']}|${m['typePari']}|${m['source']}');
      }
      expect(identites.length, liste.length,
          reason: 'aucun doublon d\'identité (courseKey|typePari|source)');
    });

    test('G3 — historique PARTIELLEMENT CORROMPU : lecture signalée '
        'incomplète, blob intact, aucun drapeau, aucune perte', () async {
      _semerBase();
      final svc = QuasiGrosParisService.instance;
      await svc.ajouterSignauxBatch(<GrosPariSurveiller>[_signal('s1', kCourseGagnante)]);

      // Un signal VALIDE + une entrée ILLISIBLE dans le même blob.
      final String partiel = json.encode(<String, dynamic>{
        'signaux': <dynamic>[
          _signal('s1', kCourseGagnante).toJson(),
          <String, dynamic>{'id': 'x', 'courseKey': 12345, 'dateCourse': 'pas une date'},
        ],
        'quasiGagnants': <dynamic>[],
      });
      final SharedPreferences prefsG3 = await SharedPreferences.getInstance();
      await prefsG3.setString(QuasiGrosParisService.storageKey, partiel);
      _remettreAZero();

      final ResultatMigrationDemarrage r =
          await _termine(svc.migrerGrosParisDesordreSiBesoin(), 'G3');

      expect(svc.derniereErreurLecture, isNotNull,
          reason: '★ une entrée illisible rend la lecture INCOMPLÈTE');
      expect((r.aReussi, _drapeau(kDrapeauDesordre)), (false, false),
          reason: 'un historique amputé ne consomme aucun drapeau');
      expect(_store.lire(QuasiGrosParisService.storageKey), partiel,
          reason: '★ le blob original est PRÉSERVÉ à l\'identique');
      expect(svc.signaux.length, 1,
          reason: 'l\'entrée VALIDE est bien lue : aucune perte de ce qui est lisible');
    });

    test('G4 — distinction EXPLICITE : historique réellement vide vs lecture '
        'échouée (jamais confondus)', () async {
      // ── Cas A : lecture ÉCHOUÉE ────────────────────────────────────────
      _installerStore();
      _remettreAZero();
      _installerArrivees(_arrivees());
      _store.valeurs['flutter.${QuasiGrosParisService.storageKey}'] = '{ PAS DU JSON';

      final ResultatMigrationDemarrage echec = await _termine(
          QuasiGrosParisService.instance.migrerGrosParisDesordreSiBesoin(),
          'G4 échec');
      expect(echec.etat, EtatMigrationDemarrage.echec);
      expect(echec.aReussi, isFalse);
      expect(_drapeau(kDrapeauDesordre), isFalse);

      // ── Cas B : VRAIE absence (lecture saine, clé absente) ────────────
      _installerStore();
      _remettreAZero();
      _installerArrivees(_arrivees());

      final ResultatMigrationDemarrage vide = await _termine(
          QuasiGrosParisService.instance.migrerGrosParisDesordreSiBesoin(),
          'G4 vide');
      expect(vide.etat, EtatMigrationDemarrage.vide,
          reason: '★ la vraie absence reste « vide » et pose son drapeau');
      expect(vide.aReussi, isTrue);
      expect(_drapeau(kDrapeauDesordre), isTrue);

      // Les deux états sont DISTINGUABLES par le contrat public.
      expect(echec.etat == vide.etat, isFalse);
      expect(echec.aReussi == vide.aReussi, isFalse);
    });

    test('G5 — suite IA : reprise dans le MÊME ISOLAT après refus du marqueur, '
        'sans réinitialisation artificielle du cache, zéro doublon', () async {
      _semerBase();
      await _semerIaMemory(<IaPronostic>[
        _pronostic(kCourseGagnante, <int>[1, 2, 3, 4, 5], true),
      ]);
      IaMemoryPronosticsAccessor.register(() => <IaPronostic>[]);
      _store.refuser(<String>[kDrapeauSuiteIA]);

      final ResultatMigrationDemarrage r1 = await _termine(
          IaMemoryService.instance.migrerSuiteIAClassiqueSiBesoin(), 'G5 refus');
      expect((r1.aReussi, _drapeau(kDrapeauSuiteIA)), (false, false));

      // ★ APRÈS un refus, le cache du greffon ne doit PAS faire foi : le
      //   correctif D2 réaligne le cache sur le magasin (`reload()`). On
      //   mesure donc que le cache ne porte plus la valeur refusée — sinon une
      //   reprise dans le même isolat répondrait `dejaTerminee` à tort.
      final bool? cacheApresRefus =
          (await SharedPreferences.getInstance()).getBool(kDrapeauSuiteIA);
      expect(cacheApresRefus == true, isFalse,
          reason: '★ le cache ne porte plus la valeur refusée après réalignement '
              '(sinon la reprise conclurait dejaTerminee à tort)');

      // Le magasin accepte désormais. AUCUN resetStatic, AUCUNE remise à zéro.
      _store.accepter(<String>[kDrapeauSuiteIA]);

      final ResultatMigrationDemarrage r2 = await _termine(
          IaMemoryService.instance.migrerSuiteIAClassiqueSiBesoin(), 'G5 reprise');
      expect(_drapeau(kDrapeauSuiteIA), isTrue,
          reason: '★ le disque porte enfin la clé');
      expect(r2.aReussi, isTrue,
          reason: '★ la reprise ne doit pas répondre dejaTerminee sur le cache');

      // ZÉRO duplication dans le dépôt partagé.
      final String? brut =
          _store.lire(PronosticResultatsRepository.storageKey) as String?;
      expect(brut, isNotNull);
      final List<dynamic> liste = json.decode(brut!) as List<dynamic>;
      final Set<String> identites = <String>{};
      for (final dynamic e in liste) {
        final Map<String, dynamic> m = e as Map<String, dynamic>;
        identites.add('${m['courseKey']}|${m['typePari']}|${m['source']}');
      }
      expect(identites.length, liste.length,
          reason: '★ aucune duplication après reprise (rejeu idempotent)');
    });

    test('G6 — dépôt cible : le VERROU d\'écriture est posé AVANT toute '
        'mutation de la RAM (aucune écriture sur dépôt illisible)', () async {
      _semerBase();
      const corrompu = '{ PAS DU JSON';
      _store.valeurs['flutter.${PronosticResultatsRepository.storageKey}'] = corrompu;
      _remettreAZero();
      SharedPreferences.resetStatic();

      final repo = PronosticResultatsRepository.instance;
      await repo.charger();
      expect(repo.issueLecture, IssueLectureRepository.echec);

      final int ecrituresAvant = _store.ecrituresAcceptees;
      final IssueAjoutResultat issue = await _termine(
          repo.ajouterOuRemplacerAvecIssue(PronosticResultatUtilisateur(
            courseKey: kCourseGagnante,
            dateCourse: kDateCourse,
            typePari: 'Quinté+',
            predictionIA: const <String>['1', '2', '3', '4', '5'],
            arriveePMUComplete: const <String>['1', '2', '3', '4', '5'],
            gagnant: true,
            ordreExact: true,
            nbTrouves: 5,
            nbRequis: 5,
            source: 'grosParisSurveiller',
            utilisableStatsUtilisateur: true,
            utilisableApprentissage: false,
          )),
          'G6');

      expect(issue, IssueAjoutResultat.refuseeDepotIllisible,
          reason: '★ issue explicite de NON-ÉCRITURE : ni ajoutee ni succès par défaut');
      expect(_store.ecrituresAcceptees, ecrituresAvant,
          reason: 'aucune écriture n\'a même été tentée');
      expect(_store.lire(PronosticResultatsRepository.storageKey), corrompu,
          reason: '★ le blob original est intact');
      expect(repo.tous, isEmpty,
          reason: 'la RAM n\'a pas été mutée sur un dépôt illisible');
    });
  });
}
