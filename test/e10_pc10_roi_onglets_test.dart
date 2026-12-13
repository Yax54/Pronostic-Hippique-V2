// É10 renforcée — PC-10 : ce que les onglets ROI AFFICHENT réellement.
//   RW-01  Tiercé seul : « non chiffrable », jamais un pourcentage ni des euros ;
//   RW-02  Simple Gagnant : ROI et gain estimés affichés, mention d'estimation ;
//   RW-03  onglet par type : le Tiercé n'a pas de montant, le Simple Gagnant si.
import 'package:pronostic_hippique/widgets/roi/roi_tab_global.dart';
import 'package:pronostic_hippique/widgets/roi/roi_tab_type_pari.dart';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/roi_value_models.dart';
import 'package:pronostic_hippique/providers/pmu_provider.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/ia_archive_service.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/widgets/ia/ia_calendrier_tab.dart';
import 'package:pronostic_hippique/widgets/profile/profile_profil_tab.dart';

// ───────────────────────────────────────────────────────────────────────────
//  CONSTANTES
// ───────────────────────────────────────────────────────────────────────────

const String kPronosticsKey = 'ia_pronostics_v2';
const String kFlagMigration = 'ia_precision_migrated_v3';

/// Arrivée où le favori IA (n°3) gagne : rang=1, top3=3, top5=5 → GAGNANT.
const List<int> kArriveeGagnante = <int>[3, 7, 1, 5, 2];

/// Arrivée où aucun cheval IA n'est placé → PERDANT.
const List<int> kArriveePerdante = <int>[9, 8, 6, 4, 10];

const Map<String, double> kScoresIA = <String, double>{
  '3': 92.0,
  '7': 84.0,
  '1': 76.0,
  '5': 68.0,
  '2': 60.0,
};

/// Libellé EXACT produit par l'IA pour une abstention.
const String kAbstention = 'À surveiller';

// ───────────────────────────────────────────────────────────────────────────
//  FABRIQUE DE PRONOSTICS
// ───────────────────────────────────────────────────────────────────────────

IaPronostic faireProno({
  required String cle,
  required DateTime jour,
  required String typePari,
  required bool gagnant,
}) =>
    IaPronostic(
      courseKey: cle,
      nomCourse: 'Course $cle',
      hippodrome: 'Vincennes',
      discipline: 'Trot Attelé',
      datePronostic: jour,
      dateResultat: jour,
      scoresIA: kScoresIA,
      scoresCriteres: const <String, ScoresCriteres>{},
      resultatsReels: true,
      arriveeReelle: gagnant ? kArriveeGagnante : kArriveePerdante,
      typePariConseille: typePari,
      confiancePredite: gagnant ? 71.0 : 30.0,
      varianceScores: 12.5,
      favoriIaNom: 'Cheval 3',
      rangFavoriIaDansArrivee: gagnant ? 1 : null,
      nbTop3DansArriveeReelle: gagnant ? 3 : 0,
      nbTop5DansArriveeReelle: gagnant ? 5 : 0,
      coteFavoriPmu: 3.4,
      cotesPmuParNumero: const <String, double>{'3': 3.4, '7': 6.1},
    );

// ───────────────────────────────────────────────────────────────────────────
//  AMORÇAGE
// ───────────────────────────────────────────────────────────────────────────

Future<void> amorcer(List<IaPronostic> liste) async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    'flutter.$kPronosticsKey':
        liste.map((p) => json.encode(p.toJson())).toList(),
    'flutter.$kFlagMigration': true,
  });
  SharedPreferences.resetStatic();
  await IaArchiveService.instance.reinitialiserMemoirePourTest();
  await IaMemoryService.instance.recharger();
  await IaArchiveService.instance.charger();
}

// ───────────────────────────────────────────────────────────────────────────
//  LECTURE DE L'ARBRE RENDU
// ───────────────────────────────────────────────────────────────────────────

/// Tous les textes effectivement rendus sous [finder].
List<String> textesRendus(WidgetTester tester, Finder finder) {
  final out = <String>[];
  for (final e in finder.evaluate()) {
    final w = e.widget;
    if (w is Text && w.data != null) out.add(w.data!);
    if (w is RichText) out.add(w.text.toPlainText());
  }
  return out;
}

/// Monte le calendrier sur une surface haute, afin que le `ListView`
/// paresseux construise réellement le panneau « Précision par type ».
Future<void> pomperCalendrier(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(1000, 6000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(const MaterialApp(
    home: Scaffold(body: IaCalendrierTab()),
  ));
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump(const Duration(milliseconds: 100));
}

/// Monte le profil avec les providers requis par son `build()` :
///   • `PmuProvider`          → `context.watch<PmuProvider>()` (l.886)
///   • `DataRefreshService`   → `context.read<DataRefreshService>()` (l.1073)
Future<void> pomperProfil(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(1000, 6000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final provider = PmuProvider();
  addTearDown(provider.dispose);
  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider<PmuProvider>.value(value: provider),
      ChangeNotifierProvider<DataRefreshService>.value(
          value: DataRefreshService.instance),
    ],
    child: const MaterialApp(
      home: Scaffold(body: ProfileProfilTabPlaceholder()),
    ),
  ));
  await tester.pump(const Duration(milliseconds: 200));
}

/// Petit adaptateur : `ProfileProfilTab` exige un `provider` en paramètre,
/// mais son `build()` lit le `PmuProvider` via `context.watch`.
class ProfileProfilTabPlaceholder extends StatelessWidget {
  const ProfileProfilTabPlaceholder({super.key});

  @override
  Widget build(BuildContext context) {
    return ProfileProfilTab(provider: context.watch<PmuProvider>());
  }
}


String _ddmmyyyy(DateTime d) => '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}${d.year}';

Future<void> _monter(WidgetTester tester, Widget onglet) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = const Size(900, 3000);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: onglet)));
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const delai = Timeout(Duration(seconds: 90));

  testWidgets('RW-01 — Tiercé seul : non chiffrable', (tester) async {
    final jour = DateTime.now().subtract(const Duration(days: 3));
    await amorcer(<IaPronostic>[
      faireProno(
          cle: 'R1C1_${_ddmmyyyy(jour)}',
          jour: jour,
          typePari: 'Tiercé',
          gagnant: true),
    ]);
    await _monter(tester, const RoiTabGlobal(filters: RoiValueFilters()));
    expect(find.text('ROI estimé sur cote'), findsOneWidget);
    expect(find.text('non chiffrable'), findsWidgets);
    expect(find.textContaining('+240.0%'), findsNothing,
        reason: 'ancien affichage : (3,4 − 1)/1 = +240 % pour un Tiercé');
    expect(find.textContaining('+2.40 €'), findsNothing);
    expect(find.textContaining('ESTIMÉS, sur les Simple Gagnant seulement'),
        findsOneWidget);
  }, timeout: delai);

  testWidgets('RW-02 — Simple Gagnant : estimation affichée', (tester) async {
    final jour = DateTime.now().subtract(const Duration(days: 3));
    await amorcer(<IaPronostic>[
      faireProno(
          cle: 'R1C1_${_ddmmyyyy(jour)}',
          jour: jour,
          typePari: 'Simple Gagnant',
          gagnant: true),
      faireProno(
          cle: 'R1C2_${_ddmmyyyy(jour)}',
          jour: jour,
          typePari: 'Simple Gagnant',
          gagnant: false),
    ]);
    await _monter(tester, const RoiTabGlobal(filters: RoiValueFilters()));
    expect(find.text('+70.0%'), findsWidgets);
    expect(find.text('+1.40 €'), findsOneWidget);
    expect(find.text('Gain net estimé'), findsOneWidget);
  }, timeout: delai);

  testWidgets('RW-03 — par type : Tiercé sans montant', (tester) async {
    final jour = DateTime.now().subtract(const Duration(days: 3));
    await amorcer(<IaPronostic>[
      faireProno(
          cle: 'R1C1_${_ddmmyyyy(jour)}',
          jour: jour,
          typePari: 'Simple Gagnant',
          gagnant: true),
      faireProno(
          cle: 'R1C2_${_ddmmyyyy(jour)}',
          jour: jour,
          typePari: 'Tiercé',
          gagnant: true),
    ]);
    await _monter(tester, const RoiTabTypePari(filters: RoiValueFilters()));
    expect(find.text('+240.0%'), findsOneWidget,
        reason: 'le Simple Gagnant gagné à 3,4 : (3,4 − 1)/1');
    expect(find.text('non chiffrable'), findsOneWidget,
        reason: 'le Tiercé');
    expect(find.text('Gain net estimé : non chiffrable'), findsOneWidget);
    expect(find.text('Gain net estimé : +2.40 €'), findsOneWidget);
  }, timeout: delai);
}
