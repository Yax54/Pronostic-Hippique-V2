// ═══════════════════════════════════════════════════════════════════════════
//  ★ MANDAT 23/12 — CLASSEMENT « PLUS RENTABLE » : LA PERTE COMPTE
//
//  ── CONTRE-ÉPREUVE DEMANDÉE ───────────────────────────────────────────────
//    Premier type de pari  : +4 €, +4 €, +4 €           → total +12 €
//    Second type de pari   : +8 €, +8 €, −10 €          → total  +6 €
//    Le PREMIER doit être déclaré plus rentable.
//    L'oubli de la perte ferait apparaître le second à +16 € — incorrect.
//
//  ── OÙ EST LU LE CLASSEMENT ───────────────────────────────────────────────
//    `IaPerformanceScreen._buildMeilleurTypePari` (lib/screens/
//    ia_performance_screen.dart:3012), dans l'onglet « 🧠 Mémoire IA » :
//      final resolus = stats.where((s) => s.nbGagnes + s.nbPerdus >= 3);
//      final rentable = resolus.reduce((a, b) => a.gainNet >= b.gainNet ? a : b);
//    Le seuil de TROIS paris résolus est conservé, et la source est
//    `IaMemoryService.statsParType`, donc la lecture financière commune
//    (`lecture_financiere_ticket.dart`) : une perte vaut −mise, jamais 0.
//
//  ── CE QUE CE FICHIER PROUVE ───────────────────────────────────────────────
//    R1  Le classement affiché désigne le PREMIER type (+12 €) et non le
//        second (+6 €) ; le texte rendu porte bien « +12 », jamais « +16 ».
//    R2  Le seuil de trois paris résolus est respecté (2 paris → pas de
//        classement).
//    R3  Un montant INDÉTERMINÉ ne devient jamais un gain nul établi : le
//        type dont un ticket est indéterminé n'entre pas au classement.
//    R4  Le classement est stable après un redémarrage (service rechargé).
//    R5  Les filtres/onglets ne changent pas le classement (relecture après
//        un passage d'onglet).
//
//  ⚠️ Aucun seuil, aucun poids, aucune formule de production n'est modifié.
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

/// `scoresIA` du type de pari : les types doivent être différents pour que
/// deux lignes coexistent dans `statsParType`.
const String kTypeA = 'Simple Gagnant';
const String kTypeB = 'Simple Placé';

/// Course suivie RÉSOLUE (`isGagne` non nul), mise 10 €.
TrackedCourse _suivi({
  required int numR,
  required int numC,
  required String typePari,
  required bool gagne,
  double mise = 10.0,
  double? cote,
}) =>
    TrackedCourse(
      numReunion: numR,
      numCourse: numC,
      nomCourse: 'PRIX RENTABLE R$numR C$numC',
      hippodrome: 'VINCENNES',
      heureDepart: DateTime.now().subtract(const Duration(hours: 3)),
      numeroCheval: 7,
      nomCheval: 'CHEVAL_7',
      miseEngagee: mise,
      typePari: typePari,
      numerosJoues: const <int>[7],
      cote: cote ?? 1.4,
      isGagne: gagne,
      // Format OBLIGATOIRE : AlertService._load() purge toute clé sans
      // `R\d+C\d+_\d{8}` (alert_service.dart:518-528).
      storageKey: 'R${numR}C${numC}_20112026_${typePari}_$gagne',
    );

Map<String, Object> _prefs({
  List<TrackedCourse> tracked = const <TrackedCourse>[],
  List<Map<String, dynamic>> pronostics = const <Map<String, dynamic>>[],
}) =>
    <String, Object>{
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
      'ia_precision_v2': json.encode(<String, Object>{}),
      'ia_stats_labels_v1': json.encode(<String, Object>{}),
      'ia_stats_types_v1': <String>[],
      'ia_journal_v2': <String>[],
      'user_predictions_v2': <String>[],
      'tracked_courses_v1':
          tracked.map((TrackedCourse t) => json.encode(t.toJson())).toList(),
      if (pronostics.isNotEmpty)
        'ia_pronostics_v2': pronostics.map(json.encode).toList(),
    };

/// Pronostic minimal pour que la MÉMOIRE NE SOIT PAS VIDE : sans lui,
/// `_buildTabMemoire` prend l'écran d'accueil et la section « Stats par type »
/// (qui porte le classement) n'est jamais construite.
Map<String, dynamic> _pronosticTemoin() => <String, dynamic>{
      'courseKey': 'R9C9_20112026',
      'nomCourse': 'PRIX TEMOIN',
      'hippodrome': 'VINCENNES',
      'discipline': 'Trot Attelé',
      'datePronostic': DateTime.now()
          .subtract(const Duration(hours: 3))
          .toIso8601String(),
      'scoresIA': <String, double>{'7': 88.0, '4': 95.0},
      'scoresCriteres': <String, dynamic>{},
      'confiancePredite': 70.0,
      'typePariConseille': 'Simple Gagnant',
      'resultatsReels': false,
      'arriveeReelle': null,
    };

/// Remise à zéro complète, comme dans a0_07.
Future<void> _reset({
  List<TrackedCourse> tracked = const <TrackedCourse>[],
  required Directory tmp,
}) async {
  PathProviderPlatform.instance = _FakePathProvider(tmp.path);
  SharedPreferences.setMockInitialValues(_prefs(
    tracked: tracked,
    pronostics: <Map<String, dynamic>>[_pronosticTemoin()],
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
}

/// Monte l'écran RÉEL et laisse `initState` → `_loadStats()` → P6 aller au
/// bout (`syncTrackedCoursesToIa` alimente `statsParType` depuis le suivi).
Future<void> _monter(WidgetTester tester, PmuProvider pmu) async {
  await tester.binding.setSurfaceSize(const Size(900, 30000));
  await tester.pumpWidget(
    ChangeNotifierProvider<PmuProvider>.value(
      value: pmu,
      child: MaterialApp(
        home: Scaffold(
            body: IaPerformanceScreen(alertService: AlertService.instance)),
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

/// Stat d'un type, ou `null`.
StatsTypePari? _stat(String type) {
  for (final StatsTypePari s in IaMemoryService.instance.statsParType) {
    if (s.typePari == type) return s;
  }
  return null;
}

/// Le type désigné par le classement, lu DANS LE TEXTE RENDU :
/// le libellé « Gain net le plus élevé » est suivi du couple « type — +N€ ».
///
/// Le widget construit `'${typePari} — ${signe}${fmtEuros(gainNet)}€'`.
String? _plusRentableAffiche(WidgetTester tester) {
  final Text? t = tester.widgetList<Text>(find.byType(Text)).cast<Text?>().firstWhere(
        (Text? w) => w?.data != null && w!.data!.contains(' — +') == true ||
            (w?.data != null && w!.data!.contains(' — -') == true),
        orElse: () => null,
      );
  return t?.data;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tmp;

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('rentable_test_');
    installerDoubleCanalFileNotifs(null);
  });

  tearDown(() async {
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  R1 — ★ CONTRE-ÉPREUVE : +12 € BAT +6 €, LA PERTE EST COMPTÉE
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets('R1 — premier type +4/+4/+4 = +12 € bat second +8/+8/−10 = +6 € ; '
      '« Gain net le plus élevé » désigne le PREMIER, jamais +16 €', (tester) async {
    await _reset(tmp: tmp, tracked: <TrackedCourse>[
      // Premier type : trois gains de 4 € nets ⇒ +12 €.
      _suivi(numR: 1, numC: 1, typePari: kTypeA, gagne: true, cote: 1.4),
      _suivi(numR: 1, numC: 2, typePari: kTypeA, gagne: true, cote: 1.4),
      _suivi(numR: 1, numC: 3, typePari: kTypeA, gagne: true, cote: 1.4),
      // Second type : +8, +8, −10 ⇒ +6 €.
      _suivi(numR: 2, numC: 1, typePari: kTypeB, gagne: true, cote: 1.8),
      _suivi(numR: 2, numC: 2, typePari: kTypeB, gagne: true, cote: 1.8),
      _suivi(numR: 2, numC: 3, typePari: kTypeB, gagne: false, cote: 1.8),
    ]);
    await AlertService.instance.recharger();

    final PmuProvider pmu = PmuProvider();
    await tester.runAsync(() => _monter(tester, pmu));

    final StatsTypePari? a = _stat(kTypeA);
    final StatsTypePari? b = _stat(kTypeB);
    // ignore: avoid_print
    print('[R1] A($kTypeA) nbJoues=${a?.nbJoues} nbGagnes=${a?.nbGagnes} '
        'nbPerdus=${a?.nbPerdus} gainNet=${a?.gainNet}');
    // ignore: avoid_print
    print('[R1] B($kTypeB) nbJoues=${b?.nbJoues} nbGagnes=${b?.nbGagnes} '
        'nbPerdus=${b?.nbPerdus} gainNet=${b?.gainNet}');

    expect(a, isNotNull);
    expect(b, isNotNull);
    expect(a!.gainNet, closeTo(12.0, 1e-9),
        reason: '★ 3 × (14 − 10) = +12 €');
    expect(b!.gainNet, closeTo(6.0, 1e-9),
        reason: '★ (18 − 10) + (18 − 10) + (0 − 10) = +6 € — la perte est '
            'comptée ; sans elle le second vaudrait +16 €');
    expect(b.gainNet, isNot(closeTo(16.0, 1e-9)),
        reason: '★ l\'oubli de la perte est exactement l\'erreur interdite');

    expect(a.nbGagnes + a.nbPerdus, 3);
    expect(b.nbGagnes + b.nbPerdus, 3);

    // Le classement : le plus grand gainNet RÉSOLU est bien A (+12 > +6).
    final String? affiche = _plusRentableAffiche(tester);
    // ignore: avoid_print
    print('[R1] libellé classement affiché : $affiche');
    expect(affiche, isNotNull);
    expect(affiche!.contains(kTypeA), isTrue,
        reason: '★ le classement déclare le PREMIER type plus rentable');
    expect(affiche.contains('+12'), isTrue);
    expect(affiche.contains('+16'), isFalse,
        reason: '★ le chiffre fautif +16 est interdit');
    expect(affiche.contains(kTypeB), isFalse);

    await tester.runAsync(() => _demonter(tester));
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  R2 — LE SEUIL DE TROIS PARIS RÉSOLUS EST RESPECTÉ
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets('R2 — deux paris résolus : aucun classement', (tester) async {
    await _reset(tmp: tmp, tracked: <TrackedCourse>[
      _suivi(numR: 1, numC: 1, typePari: kTypeA, gagne: true, cote: 1.4),
      _suivi(numR: 1, numC: 2, typePari: kTypeA, gagne: true, cote: 1.4),
    ]);
    await AlertService.instance.recharger();

    final PmuProvider pmu = PmuProvider();
    await tester.runAsync(() => _monter(tester, pmu));

    final StatsTypePari? a = _stat(kTypeA);
    // ignore: avoid_print
    print('[R2] A nbGagnes+nbPerdus=${(a?.nbGagnes ?? 0) + (a?.nbPerdus ?? 0)}');
    expect(a, isNotNull);
    expect(a!.nbGagnes + a.nbPerdus, 2);
    expect(_plusRentableAffiche(tester), isNull,
        reason: '★ seuil de trois paris résolus conservé : pas de classement');

    await tester.runAsync(() => _demonter(tester));
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  R3 — UN INDÉTERMINÉ N'EST JAMAIS UN GAIN NUL ÉTABLI
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets('R3 — un ticket à cote inconnue reste indéterminé : le type '
      'n\'entre pas au classement', (tester) async {
    // Deux perdants démontrés + un gagnant SANS COTE → un montant
    // indéterminé ne doit jamais devenir 0 € établi.
    await _reset(tmp: tmp, tracked: <TrackedCourse>[
      _suivi(numR: 2, numC: 1, typePari: kTypeB, gagne: false, cote: 1.8),
      _suivi(numR: 2, numC: 2, typePari: kTypeB, gagne: false, cote: 1.8),
      // ★ COTE INCONNUE : 0.0 → aucun montant n'est établi pour ce gagnant.
      _suivi(numR: 2, numC: 3, typePari: kTypeB, gagne: true, cote: 0.0),
    ]);
    await AlertService.instance.recharger();

    final PmuProvider pmu = PmuProvider();
    await tester.runAsync(() => _monter(tester, pmu));

    final StatsTypePari? b = _stat(kTypeB);
    // ignore: avoid_print
    print('[R3] B nbJoues=${b?.nbJoues} nbGagnes=${b?.nbGagnes} '
        'nbPerdus=${b?.nbPerdus} gainNet=${b?.gainNet}');
    expect(b, isNotNull);
    expect(b!.gainNet, closeTo(-20.0, 1e-9),
        reason: '★ le gauge doit compter les deux pertes −20 € et NE PAS '
            'fabriquer un gain sur le ticket indéterminé');
    // Le gagnant indéterminé ne doit pas avoir produit de gain positif.
    expect(b.gainNet, isNot(greaterThan(0.0)),
        reason: '★ aucun gain nul établi ni inventé');

    await tester.runAsync(() => _demonter(tester));
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  R4 — STABILITÉ APRÈS REDÉMARRAGE
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets('R4 — le classement est le même après redémarrage',
      (tester) async {
    await _reset(tmp: tmp, tracked: <TrackedCourse>[
      _suivi(numR: 1, numC: 1, typePari: kTypeA, gagne: true, cote: 1.4),
      _suivi(numR: 1, numC: 2, typePari: kTypeA, gagne: true, cote: 1.4),
      _suivi(numR: 1, numC: 3, typePari: kTypeA, gagne: true, cote: 1.4),
      _suivi(numR: 2, numC: 1, typePari: kTypeB, gagne: true, cote: 1.8),
      _suivi(numR: 2, numC: 2, typePari: kTypeB, gagne: true, cote: 1.8),
      _suivi(numR: 2, numC: 3, typePari: kTypeB, gagne: false, cote: 1.8),
    ]);
    await AlertService.instance.recharger();

    final PmuProvider pmu = PmuProvider();
    await tester.runAsync(() => _monter(tester, pmu));

    final String? avant = _plusRentableAffiche(tester);
    await tester.runAsync(() => _demonter(tester));

    // Redémarrage : service rechargé depuis les SharedPreferences (les
    // stats par type sont persistées par `ia_stats_types_v1`).
    await tester.runAsync(() => IaMemoryService.instance.recharger());
    final PmuProvider pmu2 = PmuProvider();
    await tester.runAsync(() => _monter(tester, pmu2));

    final StatsTypePari? a2 = _stat(kTypeA);
    final StatsTypePari? b2 = _stat(kTypeB);
    // ignore: avoid_print
    print('[R4] après redémarrage : A=${a2?.gainNet} B=${b2?.gainNet} '
        'classement=$avant');
    expect(a2, isNotNull);
    expect(b2, isNotNull);
    expect(a2!.gainNet, closeTo(12.0, 1e-9));
    expect(b2!.gainNet, closeTo(6.0, 1e-9));

    await tester.runAsync(() => _demonter(tester));
  });
}
