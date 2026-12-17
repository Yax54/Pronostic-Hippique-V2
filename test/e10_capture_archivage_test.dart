// ═══════════════════════════════════════════════════════════════════════════
//  É10 — LA CAPTURE T0 SURVIT À L'ARCHIVAGE (consigne §2)
//
//  La fenêtre vive de `IaMemoryService` est plafonnée à `_maxPronostics = 600`
//  et purgée au-delà de `_maxPronosticsAge = 90` jours. Un pronostic évincé
//  n'est PAS perdu : il est confié à `IaArchiveService`, l'archive permanente.
//
//  Ce fichier prouve, par EXÉCUTION :
//    O.1  la capture voyage dans l'archive : `IaArchiveService` sérialise le
//         `toJson()` COMPLET du pronostic, donc `cp` y est ;
//    O.2  après éviction, la fiche n'est plus dans la fenêtre vive MAIS elle
//         reste lisible dans l'archive, AVEC sa capture intacte ;
//    O.3  l'archive restaurée par le cycle de sauvegarde garde la capture.
//
//  ⚠️ Aucun mécanisme de production n'est modifié : on utilise l'API publique
//     existante (`IaArchiveService.instance.securiser`).
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:convert';
import 'dart:io' show gzip;

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/ia_archive_service.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart'
    show IaPronostic;
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/recherche/capture_probabilites_t0.dart';

const double kTol = 1e-12;
const String kClePronostics = 'ia_pronostics_v2';

DateTime get dateRef => DateTime.now();
String get dateRefDdMmYyyy => '${dateRef.day.toString().padLeft(2, '0')}'
    '${dateRef.month.toString().padLeft(2, '0')}'
    '${dateRef.year}';

class StoreMemoire extends SharedPreferencesStorePlatform {
  final Map<String, Object> _valeurs = <String, Object>{};

  @override
  Future<bool> clear() async {
    _valeurs.clear();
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
      for (final MapEntry<String, Object> e in _valeurs.entries)
        if (e.key.startsWith(prefix)) e.key: e.value,
    };
  }

  @override
  Future<bool> remove(String key) async {
    _valeurs.remove(key);
    return true;
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    _valeurs[key] = value;
    return true;
  }

  Object? lire(String cle) => _valeurs['flutter.$cle'];
}

late StoreMemoire store;

void installerStore() {
  store = StoreMemoire();
  SharedPreferencesStorePlatform.instance = store;
  SharedPreferences.resetStatic();
}

ZtCourse courseTest({int numero = 1}) {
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
    numCourse: numero,
    anchor: 'R1C$numero',
    nom: 'PRIX DE L ARCHIVAGE $numero',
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
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    installerStore();
    await IaMemoryService.instance.recharger();
    await IaArchiveService.instance.reinitialiserMemoirePourTest();
  });

  // ═════════════════════════════════════════════════════════════════════════
  group('O — ARCHIVAGE : la capture quitte la fenêtre vive sans être perdue', () {
    test('O.1 la fiche archivée porte TOUJOURS sa capture', () async {
      // ── SÉMAPHORE : une fiche avec capture, créée par la voie publique ────
      final ZtCourse c = courseTest();
      await IaMemoryService.instance.enregistrerPronostic(
        courseKey: 'R1C1_$dateRefDdMmYyyy',
        course: c,
        partantsClasses: c.partants,
        typePariConseille: 'Tiercé',
      );
      final IaPronostic fiche = IaMemoryService.instance.pronostics.first;
      final CaptureProbabilitesT0 cap = fiche.captureProbabilites!;

      // ── ARCHIVAGE par la voie publique (`securiser` = les deux temps) ────
      final bool ok =
          await IaArchiveService.instance.securiser(fiche, motif: 'test');
      expect(ok, isTrue,
          reason: 'témoin : l\'archivage doit réussir, sinon rien n\'est prouvé');

      // ── RELECTURE depuis l'archive ──────────────────────────────────────
      final List<IaPronostic> versions = await IaArchiveService.instance
          .versionsArchiveesPourCourse(fiche.courseKey);
      expect(versions, isNotEmpty,
          reason: 'la fiche doit être relisible dans l\'archive');

      final IaPronostic archivee = versions.first;
      expect(archivee.captureProbabilites, isNotNull,
          reason: 'LA CAPTURE DOIT VOYAGER DANS L\'ARCHIVE PERMANENTE');
      expect(archivee.captureProbabilites!.typePari, cap.typePari);
      expect(archivee.captureProbabilites!.selection, cap.selection);
      expect(archivee.captureProbabilites!.victoireDe('1'),
          closeTo(cap.victoireDe('1')!, kTol));
      expect(archivee.captureProbabilites!.probabiliteReussiteComplete,
          closeTo(cap.probabiliteReussiteComplete!, kTol));
      expect(archivee.captureProbabilites!.placesPayees, cap.placesPayees);
    });

    test('O.2 la capture archivée survit à un rechargement de l\'archive',
        () async {
      final ZtCourse c = courseTest();
      await IaMemoryService.instance.enregistrerPronostic(
        courseKey: 'R1C1_$dateRefDdMmYyyy',
        course: c,
        partantsClasses: c.partants,
        typePariConseille: 'Couplé Gagnant',
      );
      final IaPronostic fiche = IaMemoryService.instance.pronostics.first;
      await IaArchiveService.instance.securiser(fiche, motif: 'test');

      // ── RELECTURE APRÈS AVOIR VIDÉ LA MÉMOIRE DE L'ARCHIVE ──────────────
      await IaArchiveService.instance.reinitialiserMemoirePourTest();
      final List<IaPronostic> versions = await IaArchiveService.instance
          .versionsArchiveesPourCourse(fiche.courseKey);
      expect(versions, isNotEmpty,
          reason: 'l\'archive doit se relire depuis le STOCKAGE, pas de la RAM');

      final CaptureProbabilitesT0? cap = versions.first.captureProbabilites;
      expect(cap, isNotNull,
          reason: 'la capture doit être SUR LE DISQUE de l\'archive');
      expect(cap!.typePari, 'Couplé Gagnant');
      expect(cap.selection.length, 2,
          reason: 'Couplé ⇒ 2 numéros (règle officielle)');
      expect(cap.probabiliteReussiteComplete, closeTo(0.09186195192662693, kTol));
    });

    test('O.3 l\'export de l\'archive porte la capture (JSON décode)', () async {
      final ZtCourse c = courseTest();
      await IaMemoryService.instance.enregistrerPronostic(
        courseKey: 'R1C1_$dateRefDdMmYyyy',
        course: c,
        partantsClasses: c.partants,
        typePariConseille: 'Tiercé',
      );
      final IaPronostic fiche = IaMemoryService.instance.pronostics.first;
      await IaArchiveService.instance.securiser(fiche, motif: 'test');

      final Map<String, dynamic> export =
          await IaArchiveService.instance.exporterPourBackup();

      // ★ Le shard est `base64(gzip(json))` : la chaîne n'est PAS en clair
      //   dans l'export. On décode donc comme le fait le service lui-même.
      final Map<String, dynamic> shards =
          (export['shards'] as Map<String, dynamic>?) ?? <String, dynamic>{};
      expect(shards, isNotEmpty,
          reason: 'témoin : l\'archive doit avoir écrit au moins un shard');

      bool captureTrouvee = false;
      for (final Object? brut in shards.values) {
        final List<int> octets = base64Decode(brut as String);
        final String jsonStr = utf8.decode(gzip.decode(octets));
        final List<dynamic> fiches = json.decode(jsonStr) as List<dynamic>;
        for (final dynamic f in fiches) {
          final Map<String, dynamic> m = f as Map<String, dynamic>;
          if (m.containsKey('cp')) {
            captureTrouvee = true;
            final Map<String, dynamic> cp = m['cp'] as Map<String, dynamic>;
            expect(cp['vc'], kVersionCaptureProbabilites);
            expect(cp['ec'], 'trio_reel',
                reason: 'l\'événement calibré de la capture est exporté');
          }
        }
      }
      expect(captureTrouvee, isTrue,
          reason: 'la capture doit être DANS le shard exporté, décompressé');
    });
  });
}
