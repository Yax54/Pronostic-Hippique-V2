// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 3 — A17 : CONFIGURATION DE FUSION (`FusionConfig`)
// ═══════════════════════════════════════════════════════════════════════════
//
//  ── LE CONSTAT (BL3-A17, audit/RAPPORT_BLOC3.md §3.2.15) ─────────────────
//  4 clés `fusion_poids_confiance`, `fusion_poids_gain`, `fusion_poids_risque`
//  (double) et `fusion_seuil_min` (int) étaient sauvegardées / restaurées mais
//  aucun module ne les lisait : `FusionConfigService.load()` n'avait aucun
//  appelant, `fusion_config_screen.dart` (918 l.) n'avait aucun import, et
//  `BestBetEngine` n'était jamais exécuté (`computeAll()` sans appelant).
//
//  ── CE QUI A ÉTÉ FAIT (commit 7bccc29, BLOC 1 A16/A17) ──────────────────
//  Suppression du module : best_bet_engine.dart, fusion_config_screen.dart,
//  fusion_config_service.dart (−1 681 l.). Les 4 clés sont CONSERVÉES dans le
//  périmètre de sauvegarde : une sauvegarde ANCIENNE doit rester restaurable.
//
//  ── CE QUI EST PROUVÉ ICI (mesures exécutées, pas d'affirmation) ────────
//  T1  AUCUNE RÉFÉRENCE EXÉCUTABLE : les quatre symboles
//      (`FusionConfig`, `FusionConfigService`, `FusionConfigScreen`,
//      `BestBetEngine`) ont 0 occurrence dans `lib/` (hors commentaire) et
//      aucun de leurs fichiers n'existe. `BestBetEngine` n'est donc PAS
//      ressuscité ; son unique occurrence est un COMMENTAIRE (mesurée).
//  T2  LES 4 CLÉS HISTORIQUES sont toujours dans le périmètre de sauvegarde
//      (`BackupService.clesSauvegardeesPourTest()`), sans doublon.
//  T3  AUCUN CONSOMMATEUR ACTIF : `fusion_poids_*` / `fusion_seuil_min` ne
//      sont référencées que dans `lib/services/backup_service.dart` — c'est la
//      COMPATIBILITÉ de sauvegarde, pas une fonctionnalité.
//  T4  ALLER-RETOUR RÉEL : les 4 clés sont exportées par le vrai service, puis
//      restaurées avec leur TYPE et leur VALEUR (double / int) — les données
//      historiques d'un utilisateur ne sont pas perdues.
//  T5  PRÉSERVATION : une réinitialisation IA (`reinitialiserIA`) ne les
//      supprime PAS (elles ne sont pas dans `_keysIA`).
//
//  Aucun mécanisme métier, aucun seuil, aucun moteur IA modifié.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

import 'package:pronostic_hippique/services/backup_service.dart';

import 'support/store_refuseur.dart';

/// Injecte un répertoire réel isolé pour `getTemporaryDirectory()` : sans
/// injection, `exporterDonnees()` lève `MissingPluginException` et ne produit
/// aucun fichier (mesuré au premier essai de T4).
class _FakePathProvider extends PathProviderPlatform {
  _FakePathProvider(this.chemin);
  final String chemin;
  @override
  Future<String?> getApplicationDocumentsPath() async => chemin;
  @override
  Future<String?> getApplicationSupportPath() async => chemin;
  @override
  Future<String?> getTemporaryPath() async => chemin;
}

// ── Les 4 clés historiques de la configuration de fusion ────────────────────
const List<String> kClesFusion = <String>[
  'fusion_poids_confiance',
  'fusion_poids_gain',
  'fusion_poids_risque',
  'fusion_seuil_min',
];

/// Les symboles du module supprimé — aucun ne doit subsister en code exécutable.
const List<String> kSymbolesSupprimes = <String>[
  'FusionConfig',
  'FusionConfigService',
  'FusionConfigScreen',
  'BestBetEngine',
];

const List<String> kFichiersSupprimes = <String>[
  'lib/services/best_bet_engine.dart',
  'lib/services/fusion_config_service.dart',
  'lib/screens/fusion_config_screen.dart',
];

/// Retire les commentaires d'une ligne Dart (`// …`) — un commentaire n'est
/// PAS une référence exécutable.
String _sansCommentaire(String ligne) {
  final int i = ligne.indexOf('//');
  return i < 0 ? ligne : ligne.substring(0, i);
}

/// Parcourt `lib/` et rend la liste des occurrences de `motif` en code
/// exécutable (commentaires exclus), au format `chemin:ligne`.
List<String> _occurrencesEnCode(String motif) {
  final List<String> trouvees = <String>[];
  final Directory racine = Directory('lib');
  if (!racine.existsSync()) return trouvees;
  for (final FileSystemEntity e in racine.listSync(recursive: true)) {
    if (e is! File || !e.path.endsWith('.dart')) continue;
    final List<String> lignes = e.readAsLinesSync();
    for (int i = 0; i < lignes.length; i++) {
      if (_sansCommentaire(lignes[i]).contains(motif)) {
        trouvees.add('${e.path}:${i + 1}');
      }
    }
  }
  return trouvees;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('BLOC 3 / LOT 3 — A17 : configuration de fusion', () {
    test('T1 — aucune référence EXÉCUTABLE aux symboles du module supprimé, '
        'et aucun de leurs fichiers n\'existe', () {
      for (final String symbole in kSymbolesSupprimes) {
        final List<String> occ = _occurrencesEnCode(symbole);
        // ignore: avoid_print
        print('[A17-T1] $symbole → ${occ.length} occurrence(s) en code : $occ');
        expect(occ, isEmpty,
            reason: 'A17 : $symbole ne doit apparaître en CODE exécutable — '
                '« ne pas ressusciter BestBetEngine »');
      }

      for (final String chemin in kFichiersSupprimes) {
        expect(File(chemin).existsSync(), isFalse,
            reason: 'A17 : $chemin a été supprimé en 7bccc29 — il ne doit pas '
                'être réintroduit');
      }
    });

    test('T2 — les 4 clés historiques sont toujours au périmètre de '
        'sauvegarde, sans doublon', () {
      final List<String> cles = BackupService.clesSauvegardeesPourTest();
      for (final String cle in kClesFusion) {
        // ignore: avoid_print
        print('[A17-T2] $cle au périmètre : ${cles.contains(cle)}');
        expect(cles.contains(cle), isTrue,
            reason: 'A17 : $cle doit rester dans le périmètre — une sauvegarde '
                'ancienne doit rester restaurable');
        expect(cles.where((String c) => c == cle).length, 1,
            reason: 'A17 : $cle ne doit apparaître qu\'une fois');
      }
    });

    test('T3 — aucun consommateur actif : les clés fusion ne sont '
        'référencées que dans backup_service.dart', () {
      final List<String> fichiers = <String>[];
      for (final String cle in kClesFusion) {
        for (final String occ in _occurrencesEnCode(cle)) {
          final String chemin = occ.split(':').first;
          if (!fichiers.contains(chemin)) fichiers.add(chemin);
        }
      }
      // ignore: avoid_print
      print('[A17-T3] fichiers référençant une clé fusion : $fichiers');
      expect(fichiers, equals(<String>['lib/services/backup_service.dart']),
          reason: 'A17 : seul le service de sauvegarde peut citer ces clés — '
              'aucun consommateur applicatif');
    });

    test('T4 — aller-retour réel : les 4 clés sont exportées puis restaurées '
        'avec leur TYPE et leur VALEUR', () async {
      final Directory tmp = Directory.systemTemp.createTempSync('a17_');
      addTearDown(() {
        if (tmp.existsSync()) tmp.deleteSync(recursive: true);
      });
      PathProviderPlatform.instance = _FakePathProvider(tmp.path);
      SharedPreferencesStorePlatform.instance = StoreRefuseur(
        initial: <String, Object>{
          'fusion_poids_confiance': 0.4321,
          'fusion_poids_gain': 0.2701,
          'fusion_poids_risque': 0.1137,
          'fusion_seuil_min': 55,
        },
      );
      SharedPreferences.resetStatic();

      final BackupService svc = BackupService.instance;
      final ExportResult res = await svc.exporterDonnees();
      // ignore: avoid_print
      print('[A17-T4] export succes=${res.succes} filePath=${res.filePath} '
          'erreur=${res.erreur}');
      expect(res.succes, isTrue, reason: 'export réel attendu');
      expect(res.filePath, isNotNull);

      final String contenu = File(res.filePath!).readAsStringSync();
      final Map<String, dynamic> data =
          jsonDecode(contenu) as Map<String, dynamic>;
      final Map<String, dynamic> cfg =
          (data['configIA'] as Map).cast<String, dynamic>();
      // ignore: avoid_print
      print('[A17-T4] configIA porte les 4 clés : '
          '${kClesFusion.map((String c) => cfg.containsKey(c)).toList()}');
      for (final String cle in kClesFusion) {
        expect(cfg.containsKey(cle), isTrue,
            reason: 'A17 : $cle doit être présente dans le fichier exporté');
        expect((cfg[cle] as Map)['type'], isNot(isNull));
      }
      expect((cfg['fusion_poids_confiance'] as Map)['type'], 'double');
      expect((cfg['fusion_seuil_min'] as Map)['type'], 'int');

      // ── Effacement réel des quatre clés ────────────────────────────────
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      for (final String cle in kClesFusion) {
        await prefs.remove(cle);
        expect(prefs.get(cle), isNull, reason: 'effacement réel de $cle');
      }

      // ── Restauration par le vrai service ──────────────────────────────
      final ImportResult imp = await svc.restaurerDepuisContenu(contenu);
      // ignore: avoid_print
      print('[A17-T4] restauration succes=${imp.succes} '
          'nbConfigIA=${imp.nbConfigIA} erreur=${imp.erreur}');
      expect(imp.succes, isTrue);
      expect(imp.nbConfigIA, greaterThanOrEqualTo(4));

      // ── Relecture : TYPE et VALEUR ────────────────────────────────────
      final SharedPreferences relu = await SharedPreferences.getInstance();
      expect(relu.get('fusion_poids_confiance'), isA<double>());
      expect(relu.get('fusion_poids_confiance'), 0.4321);
      expect(relu.get('fusion_poids_gain'), isA<double>());
      expect(relu.get('fusion_poids_gain'), 0.2701);
      expect(relu.get('fusion_poids_risque'), isA<double>());
      expect(relu.get('fusion_poids_risque'), 0.1137);
      expect(relu.get('fusion_seuil_min'), isA<int>());
      expect(relu.get('fusion_seuil_min'), 55);
    });

    test('T5 — préservation : une réinitialisation IA ne supprime PAS les '
        '4 clés fusion', () async {
      final StoreRefuseur store = StoreRefuseur(
        initial: <String, Object>{
          'fusion_poids_confiance': 0.4321,
          'fusion_poids_gain': 0.2701,
          'fusion_poids_risque': 0.1137,
          'fusion_seuil_min': 55,
          'ia_pronostics_v2': <String>[],
        },
      );
      SharedPreferencesStorePlatform.instance = store;
      SharedPreferences.resetStatic();

      final BackupService svc = BackupService.instance;
      await svc.reinitialiserIA();

      for (final String cle in kClesFusion) {
        // ignore: avoid_print
        print('[A17-T5] $cle survit au reset IA : ${store.contient(cle)}');
        expect(store.contient(cle), isTrue,
            reason: 'A17 : $cle est HORS du périmètre `_keysIA` — la '
                'réinitialisation IA ne doit pas la détruire');
      }
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      expect(prefs.get('fusion_poids_confiance'), 0.4321);
      expect(prefs.get('fusion_seuil_min'), 55);
    });
  });
}
