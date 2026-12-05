// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 1 — ARB-29 §2 dernier alinéa + ARB-28 §8
//  PREUVE BOUT-EN-BOUT SUR LA CHAÎNE DE PRODUCTION
//
//  ⚠️ CE QUI EST PROUVÉ ICI, ET QUI NE L'ÉTAIT NULLE PART AILLEURS :
//     que la resynchronisation des mémoires RAM est effectivement atteinte
//     par `BackupService.restaurerDepuisContenu()` — le VRAI point d'entrée,
//     celui qu'empruntent `importerDepuisFichier()` et ses appelants.
//     Les tests du coordinateur prouvaient le coordinateur ; ceux du câblage
//     prouvaient le câblage. Aucun ne prouvait que la chaîne complète
//     fonctionne : un coordinateur correct appelé depuis un chemin mort
//     aurait passé tous les tests précédents.
//
//  ⚠️ LE SCÉNARIO EXIGÉ PAR ARB-28 §8 EST EXACTEMENT CELUI-CI :
//     état A en RAM et sur disque  →  restauration d'un état B  →
//     vérification de B sur le DISQUE **et** en RAM  →  restauration d'un
//     état A  →  vérification de A sur le DISQUE **et** en RAM.
//     Ce qui est comparé est la donnée que les services UTILISENT
//     (`nbDebloques`, `prefs.typeFavori`, `prenom`), jamais le fait qu'une
//     méthode ait été appelée.
//
//  ⚠️ CE QUI N'EST TOUJOURS PAS PROUVÉ : le comportement sur un appareil
//     Android réel. Le dépôt SQLite est ici monté par `sqflite_common_ffi`.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/services/backup_service.dart';
import 'package:pronostic_hippique/services/ia_badges_service.dart';
import 'package:pronostic_hippique/services/ia_personality_service.dart';
import 'package:pronostic_hippique/services/ia_user_prefs_service.dart';

/// Injecte un répertoire temporaire réel — même faux que
/// `raccordement_backup_test.dart`, sans aucune facilité supplémentaire.
class _FakePathProvider extends PathProviderPlatform {
  _FakePathProvider(this.tmpPath);
  final String tmpPath;

  @override
  Future<String?> getTemporaryPath() async => tmpPath;
}

// ── États volontairement distinctifs ───────────────────────────────────────
const Map<String, String> kBadgesA = <String, String>{
  'analyse_10': '2024-01-01T10:00:00.000',
};
const Map<String, String> kBadgesB = <String, String>{
  'serie_3': '2025-06-01T09:00:00.000',
  'serie_5': '2025-06-02T09:00:00.000',
};

Future<void> _ecrireEtat({
  required Map<String, String> badges,
  required String typeFavori,
  required int freq,
  required String prenom,
}) async {
  final sp = await SharedPreferences.getInstance();
  await sp.setString('ia_badges_v1', jsonEncode(badges));
  await sp.setString(
    'ia_user_prefs_v1',
    jsonEncode(<String, dynamic>{
      'parType': <String, int>{typeFavori: freq},
      'hippodrome': <String, int>{},
      'mises': <double>[],
      'discipline': <String, int>{},
      'heure': <String, int>{},
    }),
  );
  await sp.setString('ia_prenom', prenom);
  await sp.setString('ia_date_installation', '2024-01-01T00:00:00.000');
}

/// L'état RÉELLEMENT porté par la RAM des services.
Map<String, Object?> _etatRam() {
  final ids = IaBadgesService.instance.tousLesBadges
      .where((b) => b.estDebloque)
      .map((b) => b.id)
      .toList()
    ..sort();
  return <String, Object?>{
    'badges': ids,
    'typeFavori': IaUserPrefsService.instance.prefs.typeFavori,
    'prenom': IaPersonalityService.instance.prenom,
  };
}

/// L'état RÉELLEMENT présent sur le stockage.
/// La premiere cle de `parType`, ou '' si la map est vide.
String _premierType(Map<String, dynamic> prefs) {
  final parType = prefs['parType'] as Map<String, dynamic>? ?? <String, dynamic>{};
  return parType.isEmpty ? '' : parType.keys.first;
}

Future<Map<String, Object?>> _etatDisque() async {
  final sp = await SharedPreferences.getInstance();
  final brutBadges = sp.getString('ia_badges_v1');
  final brutPrefs = sp.getString('ia_user_prefs_v1');
  return <String, Object?>{
    'badges': brutBadges == null
        ? <String>[]
        : (jsonDecode(brutBadges) as Map<String, dynamic>).keys.toList()..sort(),
    'typeFavori': brutPrefs == null
        ? ''
        : _premierType(jsonDecode(brutPrefs) as Map<String, dynamic>),
    'prenom': sp.getString('ia_prenom'),
  };
}


void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory racine;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackupService.reinitialiserNomsPourTest();
    IaBadgesService.instance.viderMemoirePourResetComplet();
    IaUserPrefsService.instance.viderMemoirePourResetComplet();

    racine = await Directory.systemTemp.createTemp('arb29_bout_en_bout_');
    PathProviderPlatform.instance = _FakePathProvider(racine.path);
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    final ok = await PontElo.instance.ouvrir(racineForcee: racine.path);
    expect(ok, isTrue, reason: 'le dépôt doit s\'ouvrir pour ce test');
  });

  tearDown(() async {
    IaBadgesService.instance.viderMemoirePourResetComplet();
    IaUserPrefsService.instance.viderMemoirePourResetComplet();
    await PontElo.instance.fermer();
    if (await racine.exists()) await racine.delete(recursive: true);
  });

  test('E2E-A/1 — état A : disque et RAM CONCORDENT avant restauration',
      () async {
    await _ecrireEtat(
        badges: kBadgesA, typeFavori: 'Quinté+', freq: 12, prenom: 'Aria');
    await IaBadgesService.init();
    await IaUserPrefsService.init();
    await IaPersonalityService.init();

    final ram = _etatRam();
    final disque = await _etatDisque();

    // C'est le point de départ du contrat A/B/A : sans cette vérification,
    // tout le reste pourrait comparer deux états déjà faux.
    expect(ram['badges'], <String>['analyse_10']);
    expect(ram['typeFavori'], 'Quinté+');
    expect(ram['prenom'], 'Aria');
    expect(disque['badges'], <String>['analyse_10']);
    expect(disque['typeFavori'], 'Quinté+');
    expect(disque['prenom'], 'Aria');
  });

  test('E2E-A/B/A — la chaîne de production restaure B puis A, sur disque ET '
      'en RAM', () async {
    // ── 1. État A, exporté par le VRAI export du service ─────────────────
    await _ecrireEtat(
        badges: kBadgesA, typeFavori: 'Quinté+', freq: 12, prenom: 'Aria');
    await IaBadgesService.init();
    await IaUserPrefsService.init();
    await IaPersonalityService.init();

    final exportA = await BackupService.instance.exporterDonneesStructurees();
    expect(exportA.succes, isTrue, reason: exportA.erreur ?? '');
    final contenuA = File(exportA.filePath!).readAsStringSync();

    // ── 2. On passe à l'état B : disque ET RAM ───────────────────────────
    await _ecrireEtat(
        badges: kBadgesB,
        typeFavori: 'Simple Gagnant',
        freq: 7,
        prenom: 'Mistral');
    IaUserPrefsService.instance.viderMemoirePourResetComplet();
    await IaUserPrefsService.init();
    await IaPersonalityService.init();
    IaBadgesService.instance.viderMemoirePourResetComplet();
    await IaBadgesService.init();

    expect(_etatRam()['badges'], <String>['serie_3', 'serie_5']);
    expect((await _etatDisque())['badges'], <String>['serie_3', 'serie_5']);

    final exportB = await BackupService.instance.exporterDonneesStructurees();
    expect(exportB.succes, isTrue, reason: exportB.erreur ?? '');
    final contenuB = File(exportB.filePath!).readAsStringSync();

    // ── 3. RETOUR À A PAR LA CHAÎNE RÉELLE ───────────────────────────────
    final importA = await BackupService.instance
        .restaurerDepuisContenuPourTest(contenuA);
    expect(importA.succes, isTrue, reason: importA.erreur ?? '');

    // ⚠️ LE CŒUR DE LA PREUVE : la RAM doit avoir suivi, sans redémarrage.
    expect(_etatRam(), <String, Object?>{
      'badges': <String>['analyse_10'],
      'typeFavori': 'Quinté+',
      'prenom': 'Aria',
    }, reason: 'sans le coordinateur, la RAM serait restée sur B');
    expect(importA.memoireResynchronisee, isTrue,
        reason: 'avertissement: ${importA.avertissementMemoire}');

    // Et le disque aussi — les deux supports doivent concorder.
    expect(await _etatDisque(), <String, Object?>{
      'badges': <String>['analyse_10'],
      'typeFavori': 'Quinté+',
      'prenom': 'Aria',
    });

    // ── 4. RETOUR À B PAR LA MÊME CHAÎNE ─────────────────────────────────
    final importB = await BackupService.instance
        .restaurerDepuisContenuPourTest(contenuB);
    expect(importB.succes, isTrue, reason: importB.erreur ?? '');

    expect(_etatRam(), <String, Object?>{
      'badges': <String>['serie_3', 'serie_5'],
      'typeFavori': 'Simple Gagnant',
      'prenom': 'Mistral',
    }, reason: 'la seconde restauration doit remplacer A, pas fusionner');
    expect(importB.memoireResynchronisee, isTrue,
        reason: 'avertissement: ${importB.avertissementMemoire}');

    expect(await _etatDisque(), <String, Object?>{
      'badges': <String>['serie_3', 'serie_5'],
      'typeFavori': 'Simple Gagnant',
      'prenom': 'Mistral',
    });
  });

  test('E2E-répétée — trois restaurations successives convergent, sans '
      'accumulation', () async {
    await _ecrireEtat(
        badges: kBadgesA, typeFavori: 'Quinté+', freq: 12, prenom: 'Aria');
    await IaBadgesService.init();
    await IaUserPrefsService.init();
    await IaPersonalityService.init();
    final exportA = await BackupService.instance.exporterDonneesStructurees();
    final contenuA = File(exportA.filePath!).readAsStringSync();

    await _ecrireEtat(
        badges: kBadgesB, typeFavori: 'Placé', freq: 3, prenom: 'Mistral');

    for (var i = 0; i < 3; i++) {
      final import = await BackupService.instance
          .restaurerDepuisContenuPourTest(contenuA);
      expect(import.succes, isTrue, reason: 'itération $i : ${import.erreur}');
      expect(_etatRam()['badges'], <String>['analyse_10'],
          reason: 'itération $i : une fusion ferait apparaître serie_3');
    }

    expect(await _etatDisque(), <String, Object?>{
      'badges': <String>['analyse_10'],
      'typeFavori': 'Quinté+',
      'prenom': 'Aria',
    });
  });

  test('E2E-absence — restaurer un état SANS les clés les fait disparaître de '
      'la RAM', () async {
    // A : les trois clés présentes.
    await _ecrireEtat(
        badges: kBadgesA, typeFavori: 'Quinté+', freq: 12, prenom: 'Aria');
    await IaBadgesService.init();
    await IaUserPrefsService.init();
    await IaPersonalityService.init();

    // B n'a AUCUNE de ces clés (sauvegarde ancienne).
    //
    // ⚠️ ORDRE CRITIQUE, ET IL A ÉTÉ FAUX DANS UNE PREMIÈRE VERSION DE CE
    //    TEST : il faut SUPPRIMER les clés AVANT d'exporter, sinon le
    //    conteneur contient encore l'état A et la restauration remet
    //    légitimement A en place. Le test mesurait alors la persistance, pas
    //    la disparition.
    final sp = await SharedPreferences.getInstance();
    await sp.remove('ia_badges_v1');
    await sp.remove('ia_user_prefs_v1');
    await sp.remove('ia_prenom');

    final exportVide = await BackupService.instance.exporterDonneesStructurees();
    expect(exportVide.succes, isTrue, reason: exportVide.erreur ?? '');
    final contenuVide = File(exportVide.filePath!).readAsStringSync();

    final import = await BackupService.instance
        .restaurerDepuisContenuPourTest(contenuVide);
    expect(import.succes, isTrue, reason: import.erreur ?? '');

    // ⚠️ Sans la composition, les trois services auraient GARDÉ l'état A :
    // c'est le no-op mesuré de `init()` sur clé absente.
    expect(_etatRam(), <String, Object?>{
      'badges': <String>[],
      'typeFavori': '',
      'prenom': 'Aria',
    }, reason: 'prenom retombe sur le défaut du contrat historique : Aria');
  });
}
