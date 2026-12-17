// ═══════════════════════════════════════════════════════════════════════════
//  É10 — LA CAPTURE T0 SURVIT AU CYCLE RÉEL SAUVEGARDE / RESTAURATION
//  (consigne §2 : « Cycle réel de sauvegarde et restauration »)
//
//  Ce fichier n'imite RIEN : il appelle les méthodes de production
//  `BackupService.instance.exporterDonneesStructurees()` et
//  `restaurerDepuisContenuPourTest()` (le chemin de contenu, seul utilisable
//  sans interface de sélection de fichier), exactement comme le fait
//  `test/data/connaissances/raccordement_backup_test.dart`.
//
//  Ce qui est prouvé :
//    N.1  la clé `ia_pronostics_v2` figure dans l'export `.ptg`, avec la
//         capture T0 (`cp`) DANS le texte exporté ;
//    N.2  après effacement TOTAL du store, la restauration rétablit la fiche
//         ET sa capture, à l'identique ;
//    N.3  un conteneur altéré ne rétablit rien (aucune capture ressuscitée) ;
//    N.4  la capture restaurée est celle de la fiche, pas une recalculée :
//         les valeurs relues sont celles d'origine, au bit près.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_sauvegarde/format_sauvegarde.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/backup_service.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart'
    show IaPronostic;
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/recherche/capture_probabilites_t0.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const double kTol = 1e-12;
const String kClePronostics = 'ia_pronostics_v2';

/// Injecte un répertoire temporaire réel : sans cela `getTemporaryDirectory()`
/// lève en environnement de test.
class _FakePathProvider extends PathProviderPlatform {
  _FakePathProvider(this.tmpPath);
  final String tmpPath;

  @override
  Future<String?> getTemporaryPath() async => tmpPath;
}

DateTime get dateRef => DateTime.now();
String get dateRefDdMmYyyy => '${dateRef.day.toString().padLeft(2, '0')}'
    '${dateRef.month.toString().padLeft(2, '0')}'
    '${dateRef.year}';

ZtCourse courseTest() {
  final List<ZtPartant> partants = <ZtPartant>[
    for (int i = 1; i <= 8; i++)
      ZtPartant(
        numero: '$i',
        nom: 'CHEVAL_$i',
        driver: 'D$i',
        entraineur: 'E$i',
        proprietaire: 'P$i',
        gains: '10 000 €',
        record: "1'15\"0",
        musique: '1a 2a 3a',
        cote: '${2.0 + i}',
        ageSexe: '5H',
        scoreIA: 100.0 - i * 5.0,
        rang: i,
      ),
  ];
  return ZtCourse(
    numCourse: 1,
    anchor: 'R1C1',
    nom: 'PRIX DE LA CAPTURE SAUVEGARDEE',
    heure: '15:00',
    distance: '2100',
    prix: '30 000 €',
    type: 'ATTELE',
    piste: 'GRANDE PISTE',
    categorie: 'CLASSE 2',
    isQuinte: false,
    isQuarte: false,
    pronosticZt: const <int>[],
    partants: partants,
    dateStr: dateRefDdMmYyyy,
  );
}

void main() {
  late Directory racine;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackupService.reinitialiserNomsPourTest();
    racine = await Directory.systemTemp.createTemp('ptg_capture_');
    PathProviderPlatform.instance = _FakePathProvider(racine.path);
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    await PontElo.instance.ouvrir(racineForcee: racine.path);
    await IaMemoryService.instance.recharger();
  });

  tearDown(() async {
    await PontElo.instance.fermer();
    if (await racine.exists()) await racine.delete(recursive: true);
  });

  Future<String> semerEtExporter() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(kClePronostics, '');
    await prefs.remove(kClePronostics);

    final ZtCourse c = courseTest();
    await IaMemoryService.instance.enregistrerPronostic(
      courseKey: 'R1C1_$dateRefDdMmYyyy',
      course: c,
      partantsClasses: c.partants,
      typePariConseille: 'Tiercé',
    );

    final ExportResult export =
        await BackupService.instance.exporterDonneesStructurees();
    expect(export.succes, isTrue, reason: export.erreur ?? '');
    return File(export.filePath!).readAsStringSync();
  }

  // ═════════════════════════════════════════════════════════════════════════
  group('N — CYCLE RÉEL sauvegarde → effacement → restauration', () {
    test('N.1 la capture T0 est DANS le conteneur exporté', () async {
      final String contenu = await semerEtExporter();

      const FormatSauvegarde format = FormatSauvegarde();
      final Map<String, dynamic> bloc =
          format.extraireBloc(contenu, 'prefs_complet') as Map<String, dynamic>;
      expect(bloc.containsKey(kClePronostics), isTrue,
          reason: 'la clé des pronostics doit être dans l\'export');

      // ★ Le contenu exporté porte la capture. On ne cherche PAS la chaîne
      //   `"cp"` dans le JSON encodé (elle y serait échappée en \"cp\") :
      //   on décode les fiches telles qu'elles sont stockées, puis on cherche
      //   la clé `cp` dans chaque fiche. C'est la même lecture que celle que
      //   fera la restauration.
      final Object? entree = bloc[kClePronostics];
      final Object? valeur = entree is Map ? entree['value'] : null;
      final List<String> fiches = valeur is List
          ? valeur.map((Object? e) => e.toString()).toList()
          : <String>[];
      expect(fiches, isNotEmpty,
          reason: 'la clé des pronostics doit porter au moins une fiche');

      bool uneCapturePresente = false;
      for (final String s in fiches) {
        final Object? decode = json.decode(s);
        if (decode is Map && decode.containsKey('cp')) {
          uneCapturePresente = true;
          final Object? cp = decode['cp'];
          expect(cp, isA<Map>(),
              reason: 'la capture exportée est une carte, pas un texte');
          expect((cp as Map).containsKey('tp'), isTrue,
              reason: 'la clé `tp` (type de pari) de la capture est exportée');
          expect(cp.containsKey('ppc'), isTrue,
              reason: 'les probabilités par cheval sont exportées');
        }
      }
      expect(uneCapturePresente, isTrue,
          reason: 'la capture T0 doit voyager avec la sauvegarde');
    });

    test('N.2 après effacement TOTAL, la restauration rétablit la capture',
        () async {
      final String contenu = await semerEtExporter();

      // ── ÉTAT AVANT ──────────────────────────────────────────────────────
      final IaPronostic avant = IaMemoryService.instance.pronostics.first;
      final CaptureProbabilitesT0 capAvant = avant.captureProbabilites!;
      final double v1Avant = capAvant.victoireDe('1')!;
      final double v8Avant = capAvant.victoireDe('8')!;
      final double reussiteAvant = capAvant.probabiliteReussiteComplete!;

      // ── EFFACEMENT TOTAL (comme une réinstallation) ─────────────────────
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.clear();
      await IaMemoryService.instance.recharger();
      expect(IaMemoryService.instance.pronostics, isEmpty,
          reason: 'témoin : la RAM est bien vidée');

      // ── RESTAURATION ────────────────────────────────────────────────────
      final ImportResult res = await BackupService.instance
          .restaurerDepuisContenuPourTest(contenu);
      expect(res.succes, isTrue, reason: res.erreur ?? '');

      await IaMemoryService.instance.recharger();

      // ── ÉTAT APRÈS ──────────────────────────────────────────────────────
      expect(IaMemoryService.instance.pronostics, isNotEmpty,
          reason: 'la fiche doit être rétablie');
      final IaPronostic apres = IaMemoryService.instance.pronostics.first;
      final CaptureProbabilitesT0? capApres = apres.captureProbabilites;
      expect(capApres, isNotNull,
          reason: 'LA CAPTURE DOIT SURVIVRE AU CYCLE COMPLET');

      expect(capApres!.typePari, 'Tiercé');
      expect(capApres.selection, <String>['1', '2', '3']);
      expect(capApres.victoireDe('1'), closeTo(v1Avant, kTol),
          reason: 'valeur identique, au bit près');
      expect(capApres.victoireDe('8'), closeTo(v8Avant, kTol));
      expect(capApres.probabiliteReussiteComplete,
          closeTo(reussiteAvant, kTol));
      expect(capApres.placesPayees, 3);
    });

    test('N.3 un conteneur ALTÉRÉ ne ressuscite aucune capture', () async {
      await semerEtExporter();
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.clear();
      await IaMemoryService.instance.recharger();

      final ImportResult res = await BackupService.instance
          .restaurerDepuisContenuPourTest('{ ceci n\'est pas un conteneur');
      expect(res.succes, isFalse,
          reason: 'un conteneur illisible doit être refusé');

      await IaMemoryService.instance.recharger();
      expect(IaMemoryService.instance.pronostics, isEmpty,
          reason: 'aucune fiche, donc aucune capture, ne doit apparaître');
    });

    test('N.4 la capture restaurée n\'est PAS recalculée', () async {
      // On sème une capture dont les valeurs diffèrent VOLONTAIREMENT de ce
      // que produirait un recalcul aujourd'hui : si la restauration relisait
      // la capture (comportement attendu), ces valeurs survivraient ; si elle
      // recalculait, elles seraient remplacées par les valeurs du producteur.
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final Map<String, dynamic> cpForge = <String, dynamic>{
        'vc': 'cap-prob-1',
        'tp': 'Tiercé',
        'sel': <String>['1', '2', '3'],
        'def': 'les 3 chevaux de la sélection occupent les 3 premières places',
        'ec': 'trio_reel',
        'oc': 'forge-test',
        // ★ LES VRAIES CLÉS de `CaptureProbabilitesT0.depuisJson` :
        //   `rc` = réussite complète, `ppc` = LISTE des chevaux.
        'rc': 0.123456789,
        'pl': 3,
        'ppc': <Map<String, dynamic>>[
          <String, dynamic>{'n': '1', 'v': 0.111111111, 'p': 0.222222222},
        ],
      };
      final Map<String, dynamic> ficheForgee = <String, dynamic>{
        'courseKey': 'R9C9_$dateRefDdMmYyyy',
        'nomCourse': 'PRIX FORGE',
        'hippodrome': 'VINCENNES',
        'discipline': 'ATTELE',
        'datePronostic': dateRef.toIso8601String(),
        'scoresIA': <String, double>{'1': 90.0},
        'scoresCriteres': <String, Object>{},
        'cp': cpForge,
      };
      await prefs.setStringList(
          kClePronostics, <String>[json.encode(ficheForgee)]);

      final ExportResult export =
          await BackupService.instance.exporterDonneesStructurees();
      final String contenu = File(export.filePath!).readAsStringSync();

      await prefs.clear();
      await IaMemoryService.instance.recharger();
      await BackupService.instance.restaurerDepuisContenuPourTest(contenu);
      await IaMemoryService.instance.recharger();

      final IaPronostic p = IaMemoryService.instance.pronostics
          .firstWhere((IaPronostic f) => f.courseKey == 'R9C9_$dateRefDdMmYyyy');
      expect(p.captureProbabilites, isNotNull);
      final CaptureProbabilitesT0 cap = p.captureProbabilites!;
      expect(cap.probabiliteReussiteComplete, closeTo(0.123456789, kTol),
          reason: 'la valeur FORGÉE doit survivre : aucune relecture ne '
              'recalcule une capture déjà enregistrée');
      expect(cap.victoireDe('1'), closeTo(0.111111111, kTol));
      expect(cap.placementDe('1'), closeTo(0.222222222, kTol));
      expect(cap.origineCalibration, 'forge-test');
    });
  });
}
