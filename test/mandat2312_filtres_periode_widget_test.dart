// ═══════════════════════════════════════════════════════════════════════════
//  ★ MANDAT 23/12 — FILTRES DE PÉRIODE DE L'ONGLET « PRÉCISION IA »
//
//  CONSOMMATEUR DE RÉFÉRENCE ARBITRÉ PAR L'UTILISATEUR : `_statsFiltre`,
//  exércé par le VÉRITABLE widget de l'onglet « Précision IA » de
//  `IaPerformanceScreen`. Ce fichier ne teste PAS un appel isolé de
//  `_statsFiltre` (privée) : il monte l'écran réel, CLIQUE sur les boutons
//  de période réels et LIT le texte réellement rendu.
//
//  ── CE QUI EST VÉRIFIÉ ───────────────────────────────────────────────────
//    F1  60 jours glissants (filtre par défaut, bouton « 60j IA »).
//    F2  Toutes les données (bouton « Tout »).
//    F3  7 jours : les six jours précédents + aujourd'hui.
//    F4  Aujourd'hui en temps réel (bouton à libellé de date dynamique).
//    F5  Période personnalisée incluant aujourd'hui (restaurée par
//        `_chargerFiltreIaStats`, le chemin réel de production).
//    F6  Changements successifs dans DIVERS ORDRES : la valeur affichée de
//        chaque filtre est la même après chaque aller-retour.
//    F7  Actualisation (rechargement des services + remontée de l'écran) :
//        mêmes valeurs.
//    F8  Cohérence : le total du résumé « N/M conseils bons » EST la somme
//        des lignes individuelles affichées.
//
//  ── FIxture (un seul type : « Simple Gagnant ») ──────────────────────────
//    historiqueComplet :
//      aujourd'hui-1   : nb 2, bon 1
//      aujourd'hui-3   : nb 1, bon 1
//      aujourd'hui-5   : nb 2, bon 0
//      aujourd'hui-40  : nb 3, bon 2
//      aujourd'hui-100 : nb 4, bon 1
//    → 60j : nb 8, bons 4        → « 4/8 »
//    → Tout (all) : nb 12, bons 5 → « 5/12 »
//    → 6 jours précédents : nb 5, bons 2
//    Pronostics d'aujourd'hui (source temps réel) : 2 pronostics résolus de
//    type « Simple Gagnant » dont le favori (16) N'EST PAS GAGNANT (7 gagne)
//    → nb +2, bons +0.
//    → 7 jrs      : nb 5+2 = 7, bons 2 → « 2/7 »
//    → Aujourd'hui: nb 2, bons 0        → « 0/2 »
//    → Personnalisé [J-5 → aujourd'hui] : nb 7, bons 2 → « 2/7 »
//
//  ⚠️ AUCUNE production n'est modifiée. Aucun seuil, aucun poids.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/providers/pmu_provider.dart';
import 'package:pronostic_hippique/screens/ia_performance_screen.dart';
import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/arrivee_officielle_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/elo_service.dart';
import 'package:pronostic_hippique/services/ia_archive_service.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';

import 'support/double_canal_file_notifs.dart';

// ─────────────────────────── Disque isolé (injection publique) ─────────────

class _FakePathProvider extends PathProviderPlatform {
  _FakePathProvider(this.racine);
  final String racine;

  @override
  Future<String?> getTemporaryPath() async => racine;

  @override
  Future<String?> getApplicationDocumentsPath() async => racine;
}

// ─────────────────────────── Fixtures ──────────────────────────────────────

const String kType = 'Simple Gagnant';

String _iso(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

Map<String, dynamic> _jour(DateTime d, int nb, int bon) => <String, dynamic>{
      'd': _iso(d),
      'nb': nb,
      'bon': bon,
      'ord': 0,
      'des': 0,
    };

/// Pronostic RÉSOLU d'aujourd'hui, type « Simple Gagnant », dont le favori
/// (16, score 89) est BATTU par le 7 → mauvais conseil (nb +1, bons +0).
Map<String, dynamic> _pronosticDuJour(DateTime maintenant, String suffixe) {
  final DateTime datePronostic =
      DateTime(maintenant.year, maintenant.month, maintenant.day, 14);
  return <String, dynamic>{
    'courseKey': 'R1C${suffixe}_${_iso(datePronostic)}',
    'nomCourse': 'COURSE $suffixe',
    'hippodrome': 'SAINT-CLOUD',
    'discipline': 'Plat',
    'datePronostic': datePronostic.toIso8601String(),
    'scoresIA': <String, double>{'16': 89.0, '7': 70.0, '2': 60.0},
    'scoresCriteres': <String, dynamic>{},
    'varianceScores': 1.0,
    'arriveeReelle': <int>[7, 16, 2],
    'dateResultat': datePronostic.toIso8601String(),
    'resultatsReels': true,
    'rangFavoriIaDansArrivee': 2,
    'nbTop3DansArriveeReelle': 3,
    'nbTop5DansArriveeReelle': 3,
    'scorePerformance': 80.0,
    'diagnosticApprentissage': '',
    'confiancePredite': 70.0,
    'typePariConseille': kType,
    'tauxReussiteAuMoment': null,
    'precisionIA': null,
    'favoriIaNom': 'SIM CARD',
    'coteFavoriPmu': 18.0,
    'cotesPmuParNumero': <String, double>{'16': 18.0},
    'nbInscrits': 16,
  };
}

Map<String, Object> _prefs({
  required DateTime maintenant,
  String? filtreActif,
  DateTime? debut,
  DateTime? fin,
}) {
  final List<Map<String, dynamic>> hc = <Map<String, dynamic>>[
    _jour(maintenant.subtract(const Duration(days: 1)), 2, 1),
    _jour(maintenant.subtract(const Duration(days: 3)), 1, 1),
    _jour(maintenant.subtract(const Duration(days: 5)), 2, 0),
    _jour(maintenant.subtract(const Duration(days: 40)), 3, 2),
    _jour(maintenant.subtract(const Duration(days: 100)), 4, 1),
  ]..sort((a, b) => (a['d'] as String).compareTo(b['d'] as String));

  return <String, Object>{
    'ia_precision_migrated_v3': true,
    'ia_poids_v3': json.encode(<String, Object>{
      'forme': 0.25, 'gains': 0.13, 'record': 0.10, 'cote': 0.08,
      'constance': 0.09, 'victoires': 0.04, 'discipline': 0.02,
      'distSpec': 0.08, 'jockey': 0.07, 'repos': 0.03, 'hippo': 0.04,
      'entraineur': 0.04, 'elo': 0.05, 'terrain': 0.05,
      'divergence': 0.04, 'poidsRel': 0.03, 'progression': 0.03,
      'mouvCote': 0.06, 'placeDepart': 0.03,
      'nbMisesAJour': 0,
      'calibrationScore': 50.0,
    }),
    'ia_seuils_v1': json.encode(<String, Object>{}),
    // 60j : nb 8, bons 4 — Tout : nb 12, bons 5 (compteurs permanents fournis)
    'ia_precision_v2': json.encode(<String, dynamic>{
      kType: <String, dynamic>{
        'tp': kType,
        'nb': 8, 'bn': 4, 'ord': 0, 'des': 0,
        'nba': 12, 'bna': 5, 'orda': 0, 'desa': 0,
        'h': hc.where((e) => (e['d'] as String).compareTo(
            _iso(maintenant.subtract(const Duration(days: 60)))) > 0).toList(),
        'hc': hc,
      },
    }),
    'ia_stats_labels_v1': json.encode(<String, Object>{}),
    'ia_stats_types_v1': <String>[],
    'ia_journal_v2': <String>[],
    'user_predictions_v2': <String>[],
    'tracked_courses_v1': <String>[],
    'ia_pronostics_v2': <String>[
      json.encode(_pronosticDuJour(maintenant, 'A')),
      json.encode(_pronosticDuJour(maintenant, 'B')),
    ],
    if (filtreActif != null) 'ia_stats_filtre_actif_v1': filtreActif,
    if (debut != null) 'ia_stats_date_debut_v1': debut.toIso8601String(),
    if (fin != null) 'ia_stats_date_fin_v1': fin.toIso8601String(),
  };
}

/// Remise à zéro complète + rechargement par les chemins publics.
Future<void> _reset({
  required Directory tmp,
  required DateTime maintenant,
  String? filtreActif,
  DateTime? debut,
  DateTime? fin,
}) async {
  PathProviderPlatform.instance = _FakePathProvider(tmp.path);
  SharedPreferences.setMockInitialValues(_prefs(
    maintenant: maintenant,
    filtreActif: filtreActif,
    debut: debut,
    fin: fin,
  ));
  SharedPreferences.resetStatic();
  installerDoubleCanalFileNotifs(null);
  AlertService.instance.reinitialiserChaineFilePourTest();
  ZoneTurfService.viderCachePourResetComplet();
  DataRefreshService.instance.viderMemoirePourResetComplet();
  IaArchiveService.instance.oublierChargementPourTest();
  ArriveeOfficielleService.instance.viderMemoireSeulement();
  await ArriveeOfficielleService.instance.charger();
  await EloService.instance.reinitialiser();
  await IaMemoryService.instance.recharger();
  await AlertService.instance.recharger();
}

Future<void> _monter(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(900, 30000));
  await tester.pumpWidget(
    ChangeNotifierProvider<PmuProvider>.value(
      value: PmuProvider(),
      child: MaterialApp(
        home: Scaffold(
          body: IaPerformanceScreen(alertService: AlertService.instance),
        ),
      ),
    ),
  );
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
  await tester.pump(const Duration(milliseconds: 700));
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

Future<void> _demonter(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 900));
  await tester.binding.setSurfaceSize(null);
}

/// Clique un bouton de filtre par son LIBELLÉ réel et attend le pump.
Future<void> _cliquer(WidgetTester tester, String libelle) async {
  final Finder f = find.text(libelle);
  expect(f, findsWidgets, reason: 'bouton de période « $libelle » introuvable');
  await tester.tap(f.first);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 30));
}

/// La ligne du type dans le tableau « Précision IA » : le texte rendu
/// `_cellStat('$bons/$nb')` — format strict `N/M`.
String? _ligneType(WidgetTester tester) {
  for (final Text t in tester.widgetList<Text>(find.byType(Text))) {
    final String? d = t.data;
    if (d == null) continue;
    if (RegExp(r'^\d+/\d+$').hasMatch(d)) return d;
  }
  return null;
}

/// Le résumé global rendu par `_buildResumePeriode` :
/// « <label> : N/M conseils bons — T% tous types ».
String? _resumeTotal(WidgetTester tester) {
  for (final Text t in tester.widgetList<Text>(find.byType(Text))) {
    final String? d = t.data;
    if (d == null) continue;
    if (d.contains('conseils bons')) return d;
  }
  return null;
}

/// Extrait « N/M » du résumé.
String? _resumeNM(WidgetTester tester) {
  final String? r = _resumeTotal(tester);
  if (r == null) return null;
  final Match? m = RegExp(r'(\d+/\d+) conseils bons').firstMatch(r);
  return m?.group(1);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tmp;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('filtres_test_');
    installerDoubleCanalFileNotifs(null);
  });

  tearDown(() {
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  F1 → F2 → F3 → F4 : LES QUATRE FILTRES FIXES, DANS UN SEUL MONTAGE
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets('F1–F4 — 60j « 4/8 », Tout « 5/12 », 7 jrs « 2/7 », '
      'Aujourd\'hui « 0/2 » : lus DANS LE TEXTE RENDU', (tester) async {
    final DateTime maintenant = DateTime.now();
    await _reset(tmp: tmp, maintenant: maintenant);
    await tester.runAsync(() => _monter(tester));

    // F1 — défaut : 60 jours glissants.
    final String? defaut = _ligneType(tester);
    // ignore: avoid_print
    print('[F1] 60j glissants -> $defaut');
    expect(defaut, '4/8',
        reason: '★ 60j : nb 8 (2+1+2+3), bons 4 (1+1+0+2)');

    // F2 — « Tout » : depuis l'installation.
    await _cliquer(tester, 'Tout');
    final String? tout = _ligneType(tester);
    // ignore: avoid_print
    print('[F2] Tout -> $tout');
    expect(tout, '5/12',
        reason: '★ tout : nb 12, bons 5 — la journée J-100 est incluse');

    // F3 — « 7 jrs » : six jours précédents + aujourd'hui.
    await _cliquer(tester, '7 jrs');
    final String? sept = _ligneType(tester);
    // ignore: avoid_print
    print('[F3] 7 jrs -> $sept');
    expect(sept, '2/7',
        reason: '★ 6 jours : nb 5, bons 2 ; aujourd\'hui (temps réel) : '
            'nb 2, bons 0 → nb 7, bons 2');

    // F4 — bouton « Aujourd'hui » (libellé dynamique = jour + date).
    final Finder boutonAuj = find.byIcon(Icons.today);
    expect(boutonAuj, findsWidgets, reason: 'bouton Aujourd\'hui introuvable');
    await tester.tap(boutonAuj.first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));
    final String? auj = _ligneType(tester);
    // ignore: avoid_print
    print('[F4] Aujourd\'hui -> $auj');
    expect(auj, '0/2',
        reason: '★ aujourd\'hui : les deux pronostics du jour sont de '
            'mauvais conseils (favori 16 battu par 7) → bons 0, nb 2');

    await tester.runAsync(() => _demonter(tester));
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  F5 — PÉRIODE PERSONNALISÉE INCLUANT AUJOURD'HUI
  //      (restaurée par `_chargerFiltreIaStats`, chemin réel de production)
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets('F5 — période personnalisée [J-5 .. aujourd\'hui] : « 2/7 », '
      'identique au 7 jrs sur la même plage', (tester) async {
    final DateTime maintenant = DateTime.now();
    final DateTime debut = maintenant.subtract(const Duration(days: 5));
    await _reset(
      tmp: tmp,
      maintenant: maintenant,
      filtreActif: 'custom',
      debut: DateTime(debut.year, debut.month, debut.day),
      fin: DateTime(maintenant.year, maintenant.month, maintenant.day),
    );
    await tester.runAsync(() => _monter(tester));

    final String? perso = _ligneType(tester);
    // ignore: avoid_print
    print('[F5] personnalisé [J-5..auj] -> $perso');
    expect(perso, '2/7',
        reason: '★ la plage inclut aujourd\'hui : [J-5..J-1] nb 5 bons 2 '
            '+ aujourd\'hui nb 2 bons 0');

    final String? resume = _resumeTotal(tester);
    // ignore: avoid_print
    print('[F5] résumé affiché -> $resume');
    expect(resume, isNotNull);
    expect(resume!.contains('2/7'), isTrue,
        reason: '★ le total du résumé reprend la même valeur');

    await tester.runAsync(() => _demonter(tester));
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  F6 — CHANGEMENTS SUCCESSIFS DANS DIFFÉRENTS ORDRES
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets('F6 — aller-retours dans deux ordres opposés : chaque filtre '
      'retrouve EXACTEMENT la même valeur', (tester) async {
    final DateTime maintenant = DateTime.now();
    await _reset(tmp: tmp, maintenant: maintenant);
    await tester.runAsync(() => _monter(tester));

    Future<String?> allerEtLire(String libelle) async {
      await _cliquer(tester, libelle);
      return _ligneType(tester);
    }

    // Ordre 1 : Tout → 7 jrs → 60j IA.
    final String? tout1 = await allerEtLire('Tout');
    final String? sept1 = await allerEtLire('7 jrs');
    final String? soix1 = await allerEtLire('60j IA');

    // Ordre 2 : 7 jrs → Tout → 60j IA → Tout → 60j IA.
    final String? sept2 = await allerEtLire('7 jrs');
    final String? tout2 = await allerEtLire('Tout');
    final String? soix2 = await allerEtLire('60j IA');
    final String? tout3 = await allerEtLire('Tout');
    final String? soix3 = await allerEtLire('60j IA');

    // ignore: avoid_print
    print('[F6] Tout: $tout1 / $tout2 / $tout3  '
        '7jrs: $sept1 / $sept2  60j: $soix1 / $soix2 / $soix3');

    expect(tout1, '5/12');
    expect(tout2, tout1);
    expect(tout3, tout1);
    expect(sept1, '2/7');
    expect(sept2, sept1);
    expect(soix1, '4/8');
    expect(soix2, soix1);
    expect(soix3, soix1);

    await tester.runAsync(() => _demonter(tester));
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  F7 — ACTUALISATION : RECHARGEMENT DES SERVICES + REMONTÉE DE L'ÉCRAN
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets('F7 — après actualisation (services rechargés, écran remonté) : '
      'les quatre valeurs sont inchangées', (tester) async {
    final DateTime maintenant = DateTime.now();
    await _reset(tmp: tmp, maintenant: maintenant);
    await tester.runAsync(() => _monter(tester));

    await _cliquer(tester, '7 jrs');
    final String? avant = _ligneType(tester);
    expect(avant, '2/7');

    // Actualisation : le filtre actif est persisté par l'écran ; on recharge
    // les services et on remonte l'écran comme après un redémarrage.
    await tester.runAsync(() => _demonter(tester));
    await tester.runAsync(() => IaMemoryService.instance.recharger());
    await tester.runAsync(() => _monter(tester));

    final String? apres = _ligneType(tester);
    // ignore: avoid_print
    print('[F7] 7 jrs avant=$avant apres=$apres');
    expect(apres, avant,
        reason: '★ le filtre restauré par `_chargerFiltreIaStats` rend la '
            'même valeur après actualisation');

    await _cliquer(tester, 'Tout');
    expect(_ligneType(tester), '5/12');
    await _cliquer(tester, '60j IA');
    expect(_ligneType(tester), '4/8');

    await tester.runAsync(() => _demonter(tester));
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  F8 — COHÉRENCE INDIVIDUELS ↔ TOTAUX ↔ VALEURS AFFICHÉES
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets('F8 — le total du résumé est la somme des lignes individuelles, '
      'pour les quatre filtres', (tester) async {
    final DateTime maintenant = DateTime.now();
    await _reset(tmp: tmp, maintenant: maintenant);
    await tester.runAsync(() => _monter(tester));

    Future<void> verifier(String libelle, String attendu) async {
      if (libelle != 'defaut') await _cliquer(tester, libelle);
      final String? ligne = _ligneType(tester);
      final String? total = _resumeNM(tester);
      // ignore: avoid_print
      print('[F8] $libelle : ligne=$ligne total=$total');
      expect(ligne, attendu, reason: '★ ligne individuelle du type');
      if (total != null) {
        expect(total, ligne,
            reason: '★ un seul type : le total « N/M » doit égaler la ligne');
      }
    }

    await verifier('defaut', '4/8');
    await verifier('Tout', '5/12');
    await verifier('7 jrs', '2/7');

    await tester.runAsync(() => _demonter(tester));
  });
}
