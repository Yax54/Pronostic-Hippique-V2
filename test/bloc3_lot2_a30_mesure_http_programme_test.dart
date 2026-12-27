// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 2 — §6 A30 : MESURE RÉELLE DES APPELS HTTP « PROGRAMME »
//
//  OBJET : quantifier les appels HTTP réellement émis vers l'endpoint
//          `/programme/<date>` par les DEUX sources de programme de
//          l'application, sur le chemin de PRODUCTION :
//
//     • `PmuProvider.loadProgramme()` → `PmuApiService.fetchProgramme(...)`
//     • `DataRefreshService.refresh()` → `_doRefresh()`
//         → `ZoneTurfService.chargerProgramme(...)` → `_chargerProgrammeEffectif()`
//
//  CE QUI EST COMPTÉ : chaque requête HTTP réellement interceptée par le
//  client simulé (`MockClient`), avec son URL complète. Aucune requête réelle
//  n'est émise.
//
//  ⚠️ CE FICHIER NE MODIFIE RIEN. Il mesure.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/providers/pmu_provider.dart';
import 'package:pronostic_hippique/services/programme_brut_pmu.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';

/// Programme PMU minimal, conforme au contrat des DEUX parseurs.
String _programmeJson(DateTime depart) => jsonEncode(<String, Object?>{
      'programme': <String, Object?>{
        'reunions': <Object?>[
          <String, Object?>{
            'numOfficiel': 1,
            'statut': 'PROGRAMME',
            'hippodrome': <String, Object?>{
              'libelleCourt': 'VINCENNES',
              'code': 'VIN',
              'libelleLong': 'HIPPODROME DE VINCENNES',
            },
            'courses': <Object?>[
              <String, Object?>{
                'numReunion': 1,
                'numOrdre': 1,
                'libelle': 'PRIX A30 MESURE',
                'libelleCourt': 'PRIX A30 MESURE',
                'heureDepart': depart.millisecondsSinceEpoch,
                'distance': 2700,
                'discipline': 'ATTELE',
                'specialite': 'ATTELE',
                'montantPrix': 50000,
                'nombreDeclaresPartants': 12,
                'statut': 'PROGRAMME',
                'paris': <Object?>[],
              },
            ],
          },
        ],
      },
    });

/// Compte les requêtes dont le chemin contient `/programme/<date>` SANS
/// segment supplémentaire (donc l'appel « programme du jour », pas
/// `/participants` ni `/pronostics` ni `/rapports-definitifs`).
bool _estAppelProgramme(Uri u) {
  final segs = u.pathSegments;
  // … /rest/client/7 / programme / <date>
  final i = segs.indexOf('programme');
  if (i < 0) return false;
  return segs.length == i + 2;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<Uri> requetes;

  setUp(() {
    requetes = <Uri>[];
    SharedPreferences.setMockInitialValues(<String, Object>{});
    ZoneTurfService.viderCachePourResetComplet();
    DataRefreshService.instance.viderMemoirePourResetComplet();
    PmuProvider.horloge = DateTime.now;
  });

  tearDown(() {
    PmuProvider.horloge = DateTime.now;
  });

  /// Client simulé : répond à TOUT, en comptant chaque requête.
  http.Client clientCompteur(DateTime depart) {
    return MockClient((http.Request request) async {
      requetes.add(request.url);
      final String chemin = request.url.path;
      if (chemin.contains('/participants')) {
        return http.Response(
          jsonEncode(<String, Object?>{'participants': <Object?>[]}),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      }
      if (chemin.contains('/pronostics')) {
        return http.Response(
          jsonEncode(<String, Object?>{'selection': <Object?>[]}),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      }
      if (chemin.contains('/rapports-definitifs')) {
        return http.Response(jsonEncode(<Object?>[]), 200,
            headers: const <String, String>{'content-type': 'application/json'});
      }
      return http.Response(_programmeJson(depart), 200,
          headers: const <String, String>{'content-type': 'application/json'});
    });
  }

  test('A30-1 — MESURE : démarrage (PmuProvider) puis refresh (DataRefresh)',
      () async {
    final DateTime depart = DateTime.now().add(const Duration(hours: 3));
    final http.Client client = clientCompteur(depart);

    await http.runWithClient(() async {
      // ── 1. Démarrage : le provider charge le programme dans son constructeur
      final PmuProvider provider = PmuProvider();
      await Future<void>.delayed(const Duration(milliseconds: 400));
      final int apresProvider =
          requetes.where(_estAppelProgramme).length;
      debugPrint('[MESURE A30-1] après PmuProvider : '
          'appels programme = $apresProvider');

      // ── 2. Refresh de l'écran (DataRefreshService)
      await DataRefreshService.instance.refresh();
      await Future<void>.delayed(const Duration(milliseconds: 200));

      final List<Uri> appelsProgramme =
          requetes.where(_estAppelProgramme).toList();
      debugPrint('[MESURE A30-1] total appels programme = '
          '${appelsProgramme.length}');
      for (final Uri u in appelsProgramme) {
        debugPrint('[MESURE A30-1]   $u');
      }
      provider.dispose();
    }, () => client);
  });

  test('A30-2 — deux refresh() séquentiels : combien de requêtes programme ?',
      () async {
    final DateTime depart = DateTime.now().add(const Duration(hours: 3));
    final http.Client client = clientCompteur(depart);

    await http.runWithClient(() async {
      await DataRefreshService.instance.refresh();
      await Future<void>.delayed(const Duration(milliseconds: 200));
      final int apres1 = requetes.where(_estAppelProgramme).length;

      await DataRefreshService.instance.refresh();
      await Future<void>.delayed(const Duration(milliseconds: 200));
      final int apres2 = requetes.where(_estAppelProgramme).length;

      debugPrint('[MESURE A30-2] après refresh#1 = $apres1, '
          'après refresh#2 = $apres2');
    }, () => client);
  });

  test('A30-3 — MESURE : démarrage SIMULTANÉ (provider + init) — doublon ?',
      () async {
    final DateTime depart = DateTime.now().add(const Duration(hours: 3));
    final http.Client client = clientCompteur(depart);

    await http.runWithClient(() async {
      // Démarrage réel : le provider se construit pendant que le service
      // d'actualisation lance son premier cycle. Les deux partent en parallèle.
      final PmuProvider provider = PmuProvider();
      unawaited(DataRefreshService.instance.refresh());
      await Future<void>.delayed(const Duration(milliseconds: 600));

      final List<Uri> appels = requetes.where(_estAppelProgramme).toList();
      debugPrint('[MESURE A30-3] démarrage simultané : '
          '${appels.length} appel(s) programme');
      for (final Uri u in appels) {
        debugPrint('[MESURE A30-3]   $u');
      }
      provider.dispose();
    }, () => client);
  });

  test('A30-4 — TÉMOIN : les deux consommateurs gardent leurs modèles',
      () async {
    final DateTime depart = DateTime.now().add(const Duration(hours: 3));
    final http.Client client = clientCompteur(depart);

    await http.runWithClient(() async {
      final PmuProvider provider = PmuProvider();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await DataRefreshService.instance.refresh();
      await Future<void>.delayed(const Duration(milliseconds: 200));

      // Modèle PmuProvider (PmuReunion) — consommé par les écrans PMU.
      expect(provider.reunions, isNotEmpty,
          reason: 'le modèle PmuReunion est toujours produit');
      expect(provider.reunions.first.courses, isNotEmpty);
      // Modèle ZoneTurfService (ZtReunion) — consommé par les écrans ZT.
      expect(DataRefreshService.instance.reunions, isNotEmpty,
          reason: 'le modèle ZtReunion est toujours produit');
      expect(DataRefreshService.instance.reunions.first.courses, isNotEmpty);
      // Les participants restent demandés (endpoint distinct).
      final bool participantsDemandes =
          requetes.any((u) => u.path.contains('/participants'));
      debugPrint('[MESURE A30-4] participants demandés = '
          '$participantsDemandes');
      expect(participantsDemandes, isTrue,
          reason: 'l\'acquisition des participants est préservée');
      provider.dispose();
    }, () => client);
  });

  test('A30-5 — CORRECTION : au démarrage simultané, UNE seule requête',
      () async {
    final DateTime depart = DateTime.now().add(const Duration(hours: 3));
    final http.Client client = clientCompteur(depart);

    await http.runWithClient(() async {
      ProgrammeBrutPmu.reinitialiserCompteurPourTest();
      final PmuProvider provider = PmuProvider();
      unawaited(DataRefreshService.instance.refresh());
      await Future<void>.delayed(const Duration(milliseconds: 600));

      final List<Uri> appels = requetes.where(_estAppelProgramme).toList();
      debugPrint('[MESURE A30-5] requêtes programme = ${appels.length}, '
          'mutualisations = ${ProgrammeBrutPmu.nbMutualisations}');

      expect(appels, hasLength(1),
          reason: '★ le doublon mesuré (2 requêtes identiques) est ÉLIMINÉ : '
              'les deux sources partagent la requête en vol');
      expect(ProgrammeBrutPmu.nbMutualisations, 1,
          reason: '★ une demande a réellement été mutualisée');
      // Les deux modèles restent produits.
      expect(provider.reunions, isNotEmpty);
      expect(DataRefreshService.instance.reunions, isNotEmpty);
      provider.dispose();
    }, () => client);
  });

  test('A30-6 — deux cycles SÉQUENTIELS ne sont PAS mutualisés (M7-a)',
      () async {
    final DateTime depart = DateTime.now().add(const Duration(hours: 3));
    final http.Client client = clientCompteur(depart);

    await http.runWithClient(() async {
      ProgrammeBrutPmu.reinitialiserCompteurPourTest();
      await DataRefreshService.instance.refresh();
      await Future<void>.delayed(const Duration(milliseconds: 200));
      await DataRefreshService.instance.refresh();
      await Future<void>.delayed(const Duration(milliseconds: 200));

      final int n = requetes.where(_estAppelProgramme).length;
      debugPrint('[MESURE A30-6] séquentiel : $n requêtes, '
          'mutualisations = ${ProgrammeBrutPmu.nbMutualisations}');
      expect(n, 2,
          reason: 'deux cycles séquentiels restent DEUX interrogations de la '
              'source — la mutualisation est strictement contemporaine');
      expect(ProgrammeBrutPmu.nbMutualisations, 0);
      expect(ProgrammeBrutPmu.nbRequetesEnVol, 0,
          reason: 'aucune entrée ne subsiste après la fin des requêtes');
    }, () => client);
  });

  test('A30-7 — changement de journée : la nouvelle date est demandée',
      () async {
    final DateTime depart = DateTime.now().add(const Duration(hours: 3));
    final http.Client client = clientCompteur(depart);
    final DateTime jour1 = DateTime(2026, 12, 27, 23, 30);

    await http.runWithClient(() async {
      PmuProvider.horloge = () => jour1;
      final PmuProvider provider = PmuProvider();
      await Future<void>.delayed(const Duration(milliseconds: 400));
      final List<String> dates1 = requetes
          .where(_estAppelProgramme)
          .map((u) => u.pathSegments.last)
          .toList();

      // Passage de minuit.
      PmuProvider.horloge = () => DateTime(2026, 12, 28, 0, 10);
      await provider.loadProgramme(refresh: true);
      await Future<void>.delayed(const Duration(milliseconds: 300));

      final List<String> dates2 = requetes
          .where(_estAppelProgramme)
          .map((u) => u.pathSegments.last)
          .toList();
      debugPrint('[MESURE A30-7] dates demandées : $dates2');

      expect(dates1.first, '27122026');
      expect(dates2.last, '28122026',
          reason: '★ après minuit, la requête porte la NOUVELLE date');
      provider.dispose();
    }, () => client);
  });
}
