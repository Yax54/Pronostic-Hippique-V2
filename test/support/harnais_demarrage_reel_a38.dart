// ═══════════════════════════════════════════════════════════════════════════
//  ★ BLOC 3 / LOT 6 — A38 : HARNAIS PARTAGÉ DU DÉMARRAGE RÉEL (`main()`)
//
//  ── POURQUOI CE FICHIER EXISTE ────────────────────────────────────────────
//  Les témoins du démarrage réel doivent lancer le VRAI `main()` de
//  production, plusieurs fois, avec des ÉTATS INITIAUX DIFFÉRENTS.
//
//  ⚠️ CAUSE MESURÉE DE L'ÉCHEC DE LA PREMIÈRE VERSION (diagnostic conservé) :
//     `_effetsDemarrageEffectues` est une variable de NIVEAU MODULE dans
//     `lib/main.dart`. Elle était armée après le succès du premier scénario
//     (R.1/R.2) et n'était JAMAIS remise à zéro. Comme tous les `testWidgets`
//     d'un même fichier partagent UN SEUL ISOLAT, le `app.main()` du scénario
//     suivant sortait immédiatement de `_effetsDeDemarrage()` :
//         if (_effetsDemarrageEffectues) return;
//     Le journal de R.3 ne contenait AUCUN `[GROS_PARIS_MIGRATION] START`,
//     contrairement à celui de R.1/R.2 — les migrations ne s'exécutaient donc
//     pas du tout. Ce n'était PAS un cache de `SharedPreferences` (hypothèse
//     initiale, infirmée par la mesure).
//
//  ── L'ARBITRAGE RETENU ───────────────────────────────────────────────────
//     · AUCUN crochet de réinitialisation n'est ajouté dans `main.dart` ;
//     · aucun drapeau de production n'est neutralisé ;
//     · les scénarios INDÉPENDANTS sont répartis dans des fichiers distincts,
//       donc dans des ISOLATS NEUFS (un isolat neuf = un module neuf = des
//       drapeaux neufs, sans toucher au code de production) ;
//     · les ÉTAPES d'un même comportement (concurrence, reprise, absence de
//       double application) restent dans LE MÊME fichier et LE MÊME scénario.
//
//  ⚠️ FICHIER DE TEST UNIQUEMENT. Il ne modifie AUCUNE ligne de `lib/`.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/main.dart' as app;
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/providers/pmu_provider.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/pronostic_resultats_repository.dart';
import 'package:pronostic_hippique/services/quasi_gros_paris_service.dart';

import 'double_canal_file_notifs.dart';

// ── Harnais E10-L1-22 réutilisé (identique, sans modification) ────────────
class FakePathProviderA38 extends PathProviderPlatform {
  FakePathProviderA38(this.tmpPath);
  final String tmpPath;

  @override
  Future<String?> getTemporaryPath() async => tmpPath;

  @override
  Future<String?> getApplicationSupportPath() async => tmpPath;
}

String dateDuJourDdmmyyyy() {
  final DateTime now = DateTime.now();
  return '${now.day.toString().padLeft(2, '0')}'
      '${now.month.toString().padLeft(2, '0')}'
      '${now.year}';
}

/// Attente BORNÉE d'un fait observable. Jamais une durée fixe comme preuve :
/// la durée n'est qu'un garde-fou contre un blocage, la condition est le fait.
Future<void> attendreJusqua(
  bool Function() condition, {
  required Duration delaiMax,
  required String quoi,
}) async {
  final Stopwatch chrono = Stopwatch()..start();
  while (!condition()) {
    if (chrono.elapsed > delaiMax) {
      fail('DÉLAI DÉPASSÉ (${delaiMax.inSeconds} s) en attendant : $quoi.');
    }
    await Future<void>.delayed(const Duration(milliseconds: 25));
  }
}

bool arbreContient<T extends Widget>() {
  final Element? racine = WidgetsBinding.instance.rootElement;
  if (racine == null) return false;
  bool trouve = false;
  void visiter(Element e) {
    if (trouve) return;
    if (e.widget is T) {
      trouve = true;
      return;
    }
    e.visitChildren(visiter);
  }

  visiter(racine);
  return trouve;
}

// ── MAGASIN CONTRÔLABLE ────────────────────────────────────────────────────
class PorteA38 {
  final Completer<void> entree = Completer<void>();
  final Completer<void> sortie = Completer<void>();
  bool prise = false;
}

/// Magasin en mémoire dont on peut :
///   • REFUSER l'écriture de clés choisies (`refuser`), sans lever ;
///   • SUSPENDRE l'écriture d'une clé sur une porte (`ouvrirPorte`), libérée
///     explicitement par le test — aucune durée arbitraire ;
///   • JOURNALISER chaque écriture reçue, avec sa clé, sa valeur et l'identité
///     de CE magasin (pour mesurer l'identité réellement utilisée).
class StoreControleA38 extends SharedPreferencesStorePlatform {
  StoreControleA38({Map<String, Object>? initial}) {
    if (initial != null) {
      for (final e in initial.entries) {
        valeurs[e.key.startsWith('flutter.') ? e.key : 'flutter.${e.key}'] =
            e.value;
      }
    }
  }

  final Map<String, Object> valeurs = <String, Object>{};
  final Set<String> refusees = <String>{};
  final Map<String, PorteA38> portes = <String, PorteA38>{};
  int ecrituresAcceptees = 0;

  /// ★ BLOC 3 / LOT 6 — A38 : JOURNAL PAR CLÉ des écritures RÉELLEMENT REÇUES.
  ///
  ///   R.6 exige de ne plus utiliser le compteur GLOBAL : il faut distinguer
  ///   les écritures de chaque clé de drapeau et des données migrées, et
  ///   laisser visibles les autres écritures légitimes du démarrage.
  final Map<String, int> ecrituresParCle = <String, int>{};

  /// Trace ordonnée de TOUTES les écritures reçues : `clé (valeur)`.
  final List<String> journal = <String>[];

  /// Témoin de l'identité de CE magasin, tel que lu par le test.
  String get identite => identityHashCode(this).toRadixString(16);

  StoreControleA38 refuser(List<String> cles) {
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

  PorteA38 ouvrirPorte(String cle) {
    final PorteA38 p = PorteA38();
    portes['flutter.$cle'] = p;
    return p;
  }

  /// Nombre d'écritures ACCEPTÉES pour une clé donnée (sans le préfixe).
  int ecrituresDe(String cle) => ecrituresParCle['flutter.$cle'] ?? 0;

  /// Nombre d'écritures REÇUES pour une clé donnée, acceptées ou refusées.
  int tentativesDe(String cle) => journal
      .where((l) => l.startsWith('flutter.$cle ('))
      .length;

  void resetJournal() {
    ecrituresParCle.clear();
    journal.clear();
    ecrituresAcceptees = 0;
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
    journal.add('$key (${value is String ? 'String:${value.length}o' : value})');
    final PorteA38? p = portes[key];
    if (p != null && !p.prise) {
      p.prise = true;
      if (!p.entree.isCompleted) p.entree.complete();
      await p.sortie.future;
    }
    if (refusees.contains(key)) return false;
    valeurs[key] = value;
    ecrituresAcceptees++;
    ecrituresParCle[key] = (ecrituresParCle[key] ?? 0) + 1;
    return true;
  }
}

/// Magasin ACTIF du scénario courant (un seul par fichier/isolat).
late StoreControleA38 storeA38;

const String kDrapeauDesordre = QuasiGrosParisService.migrationFlagKey;
const String kDrapeauStats = QuasiGrosParisService.migrationStatsFlagKey;
const String kDrapeauTypes = QuasiGrosParisService.migrationTypesDerivesKey;
const String kDrapeauSuiteIA = 'ia_migration_suite_ia_classique_v1_done';

const List<String> kDrapeaux = <String>[
  kDrapeauDesordre,
  kDrapeauStats,
  kDrapeauTypes,
  kDrapeauSuiteIA,
];

// ── Base non vide : 2 courses (gagnante + perdante) + 1 sans résultat ─────
final DateTime kDate = DateTime.now();
DateTime get kDateCourse => kDate.subtract(const Duration(days: 15));
String _cle(String code) =>
    '${kDateCourse.toIso8601String().substring(0, 10)}|R1|$code';
final String kCourseGagnante = _cle('C1');
final String kCoursePerdante = _cle('C2');
final String kCourseSansResultat = _cle('C3');

GrosPariSurveiller signalA38(String id, String courseKey) => GrosPariSurveiller(
      id: id,
      courseKey: courseKey,
      dateCourse: kDateCourse,
      nomCourse: 'PRIX A38-R $id',
      hippodrome: 'VINCENNES-A38R',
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

IaPronostic pronosticA38(String courseKey, List<int> arrivee, bool resolu) =>
    IaPronostic(
      courseKey: courseKey,
      nomCourse: 'PRIX A38-R $courseKey',
      hippodrome: 'VINCENNES-A38R',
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

ZtReunion reunionDeCacheA38(String dateStr) => ZtReunion(
      code: 'R1',
      lieu: 'CACHE-LOCAL-TEMOIN',
      discipline: 'Trot',
      dateStr: dateStr,
      courses: <ZtCourse>[
        ZtCourse(
          numCourse: 1,
          anchor: 'R1C1',
          nom: 'PRIX DU CACHE LOCAL',
          heure: '12:00',
          distance: '2000',
          prix: '20000',
          type: 'Attelé',
          piste: 'Sable',
          categorie: 'Course D',
          isQuinte: false,
          pronosticZt: const <int>[1, 2, 3],
          partants: const <ZtPartant>[],
          dateStr: dateStr,
        ),
      ],
    );

/// Prépare le magasin : cache du jour (pour que le démarrage réel aboutisse),
/// signaux QGP, pronostics classiques, et les clés que les migrations lisent.
Map<String, Object> prefsInitialesA38(String dateStr) => <String, Object>{
      'cache_reunions_$dateStr': jsonEncode(<Map<String, dynamic>>[
        reunionDeCacheA38(dateStr).toJson(),
      ]),
      'cache_reunions_${dateStr}_ts': DateTime.now().millisecondsSinceEpoch,
      QuasiGrosParisService.storageKey: jsonEncode(<String, dynamic>{
        'signaux': <Map<String, dynamic>>[
          signalA38('s1', kCourseGagnante).toJson(),
          signalA38('s2', kCoursePerdante).toJson(),
          signalA38('s3', kCourseSansResultat).toJson(),
        ],
        'quasiGagnants': <Map<String, dynamic>>[],
      }),
      'ia_pronostics_v2': <String>[
        json.encode(pronosticA38(kCourseGagnante, <int>[1, 2, 3, 4, 5], true)
            .toJson()),
        json.encode(pronosticA38(kCoursePerdante, <int>[9, 11, 13, 15, 17], true)
            .toJson()),
        json.encode(
            pronosticA38(kCourseSansResultat, <int>[9, 11, 13, 15, 17], false)
                .toJson()),
      ],
      'ia_precision_migrated_v3': true,
    };

/// Remet à zéro la mémoire des singletons entre deux étapes d'un même scénario.
void remettreAZeroA38() {
  QuasiGrosParisService.instance.viderMemoirePourResetComplet();
  PronosticResultatsRepository.instance.viderMemoirePourResetComplet();
  IaMemoryService.instance.resetPourTest();
}

/// Installe le magasin de test AVANT toute initialisation de service.
void installerStoreA38(StoreControleA38 store) {
  storeA38 = store;
  SharedPreferencesStorePlatform.instance = store;
  // Le greffon `SharedPreferences` garde un CACHE STATIQUE (`_completer`).
  // Sans cette remise à zéro, la lecture suivante vient de l'ancien cache.
  SharedPreferences.resetStatic();
}

/// Double A36 : autorisation native exigée AVANT tout amorçage.
void installerDoubleAdmissionA36() {
  const MethodChannel canalAdmission =
      MethodChannel('com.racepredictor.predict/permissions');
  final TestDefaultBinaryMessenger messager =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messager.setMockMethodCallHandler(canalAdmission, (MethodCall appel) async {
    if (appel.method != 'attendreMoteurGains') {
      throw MissingPluginException(
          'Méthode hors double A36 : ${appel.method}');
    }
    return true;
  });
  addTearDown(() => messager.setMockMethodCallHandler(canalAdmission, null));

  // Le canal de file de notifications n'a pas de handler sous testWidgets :
  // sans ce double, `AlertService.init()` resterait suspendu (piège mesuré).
  installerDoubleCanalFileNotifs(null);
}

/// Démarre le VRAI `main()` et attend un fait observable (jamais une durée fixe).
///
/// ⚠️ PIÈGE MESURÉ : `arbreContient<PronosticHippiqueApp>()` reste VRAI après un
///    premier `main()` (l'arbre n'est pas démonté entre deux appels dans le
///    même isolat). Utiliser cette condition telle quelle pour un SECOND
///    démarrage rendrait la main IMMÉDIATEMENT, avant toute migration.
///    Un second démarrage doit donc fournir sa PROPRE condition ([condition]),
///    portant sur un fait que le démarrage précédent n'avait pas produit.
Future<void> demarrerMainReelA38(
  WidgetTester tester, {
  required String quoi,
  Duration delaiMax = const Duration(seconds: 40),
  bool Function()? condition,
}) async {
  installerDoubleAdmissionA36();
  await tester.runAsync(() async {
    app.main();
    await attendreJusqua(
      condition ??
          () =>
              arbreContient<app.PronosticHippiqueApp>() &&
              PmuProvider.surConservationConfirmee != null,
      delaiMax: delaiMax,
      quoi: quoi,
    );
  });
  await tester.pump();
}

/// Prépare un scénario : magasin neuf installé, base temporaire, ELO sur ffi.
///
/// ⚠️ Le magasin est installé AVANT toute initialisation de service : aucun
///    service ne peut donc avoir lu un autre magasin, et aucun
///    `setMockInitialValues` ne vient le remplacer ensuite.
Future<Directory> preparerScenarioA38({
  required Map<String, Object> prefs,
  bool installer = true,
}) async {
  remettreAZeroA38();
  final Directory racine =
      Directory.systemTemp.createTempSync('a38_depart_reel_');
  PathProviderPlatform.instance = FakePathProviderA38(racine.path);
  PontElo.instance.utiliserFabrique(databaseFactoryFfi);
  await PontElo.instance.fermer();
  if (installer) installerStoreA38(StoreControleA38(initial: prefs));
  return racine;
}
