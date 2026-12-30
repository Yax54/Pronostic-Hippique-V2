// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 3 — A26 : CONCORDANCE RECOMMANDATION → SÉLECTION → PARI ÉCRIT
// ═══════════════════════════════════════════════════════════════════════════
//
//  ── CE QUE LA CONSIGNE DEMANDE ────────────────────────────────────────────
//  « rejouer les protections existantes de concordance entre recommandation,
//    sélection acceptée et pari enregistré. »
//
//  Les protections existantes (toutes acquises au BLOC 1, non rouvertes ici) :
//    P1  `cascadeRecommandation()` est l'UNIQUE source de décision
//        (`a26_convergence_test.dart`, `b1_a02_coherence_consommateurs_test.dart`) ;
//    P2  une ABSTENTION ne propose aucun pari — `nbNumeros == 0`, aucun bouton
//        « Appliquer » dans la feuille ;
//    P3  le bouton « Appliquer : <label> » de la feuille pose EXACTEMENT
//        l'index du type recommandé ;
//    P4  le pari écrit porte le type AFFICHÉ (`_typesPari[_typePariIndex]`) —
//        la même valeur pour le suivi (`TrackedCourse`) et pour le profil
//        (`UserPrediction`), jamais deux libellés différents ;
//    P5  `nbChevauxRequis` / `regleNbNumerosPourTypePari` est l'unique
//        définition du nombre de chevaux.
//
//  ── CE QUI EST PROUVÉ ICI, PAR EXÉCUTION ──────────────────────────────────
//  T1  recommandation → `typePariEtNumerosPourCourse` (consommateur public,
//      sans BuildContext) et `cascadeRecommandation` rendent le MÊME type
//      et le MÊME nombre de numéros que `regleNbNumerosPourTypePari` ;
//  T2  une ABSTENTION (scores faibles) rend `À surveiller` et ZÉRO numéro —
//      aucun pari n'est proposé ;
//  T3  FEUILLE RÉELLE MONTÉE : le libellé de la recommandation affiché est
//      bien celui de la cascade, et le bouton « Appliquer : <label> » porte
//      EXACTEMENT ce libellé ;
//  T4  après « Appliquer », puis « Valider », le `UserPrediction` écrit dans
//      le provider porte EXACTEMENT le libellé recommandé, ET son
//      `idTicketLie` désigne le `TrackedCourse` de suivi — les deux décrivent
//      le même pari (concordance acceptée ↔ enregistrée) ;
//  T5  le nombre de numéros joués écrits est celui du type (3 pour Tiercé,
//      2 pour Couplé…) — jamais un autre.
//
//  ⚠️ AUCUN mécanisme métier, aucun seuil, aucun moteur IA modifié.
//     Aucune assertion existante affaiblie. Aucun skip.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/pmu_models.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/providers/pmu_provider.dart';
import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/recommandation_pari_service.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';
import 'package:pronostic_hippique/utils/premium_utils.dart';
import 'package:pronostic_hippique/widgets/bet_bottom_sheet.dart';

import 'support/double_canal_file_notifs.dart';

// ───────────────────────────────────────────────────────────────────────────
//  Course ordinaire (ni Quinté, ni Quarté, ni classique) : section où les
//  seuils ADAPTATIFS s'appliquent — seule section où une mutation de seuil
//  serait observable (comme dans b1_a02).
// ───────────────────────────────────────────────────────────────────────────
ZtPartant _partant(String numero, double score, int rang, String cote) =>
    ZtPartant(
      numero: numero,
      nom: 'CHEVAL $numero',
      driver: 'D$numero',
      entraineur: 'E$numero',
      proprietaire: 'P$numero',
      gains: '10000',
      record: "1'15\"0",
      musique: '1a2a3a1a5a',
      cote: cote,
      ageSexe: 'H5',
      scoreIA: score,
      rang: rang,
    );

ZtCourse _course({
  required List<double> scores,
  String cote = '12.0',
  String dateStr = '15122026',
  String heure = '14:15',
  String distance = '2400m',
}) {
  final List<ZtPartant> partants = <ZtPartant>[];
  for (int i = 0; i < scores.length; i++) {
    partants.add(_partant('${i + 1}', scores[i], i + 1, cote));
  }
  return ZtCourse(
    numCourse: 3,
    anchor: 'R2C3',
    nom: 'PRIX A26',
    heure: heure,
    distance: distance,
    prix: '30000',
    type: 'Plat',
    piste: 'bon',
    categorie: '',
    isQuinte: false,
    isQuarte: false,
    isClassiqueSansMultiple: false,
    pronosticZt: const <int>[],
    partants: partants,
    dateStr: dateStr,
  );
}

ZtReunion _reunion(List<ZtCourse> courses) => ZtReunion(
      code: 'R2',
      lieu: 'VINCENNES',
      discipline: 'Plat',
      dateStr: '15122026',
      courses: courses,
    );

http.Client _clientToutCourt() =>
    MockClient((http.Request r) async => http.Response('{}', 200));

http.Client Function() _fabriqueClient() => _clientToutCourt;

Future<void> _pomper(WidgetTester tester, [int tours = 30]) async {
  for (int i = 0; i < tours; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

List<String> _textes(WidgetTester tester) => tester
    .widgetList<Text>(find.byType(Text))
    .map((Text t) => t.data ?? t.textSpan?.toPlainText() ?? '')
    .where((String s) => s.isNotEmpty)
    .toList();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('BLOC 3 / LOT 3 — A26 : concordance recommandation → pari écrit', () {
    test('T1 — la recommandation et le consommateur public rendent le MÊME '
        'type et le MÊME nombre de numéros', () {
      final ZtCourse course =
          _course(scores: <double>[88.0, 55.0, 50.0, 45.0], cote: '12.0');

      // Cascade directe (source unique de décision).
      final RecommandationPari reco = cascadeRecommandation(
        course: course,
        seuils: IaMemoryService.instance.seuilsConfiance,
        scoreConf: 88.0,
        score2nd: 55.0,
        score3: 50.0,
        score4: 45.0,
        coteTop: 12.0,
      );

      // Consommateur public, sans BuildContext (c'est celui de PremiumUtils).
      final viaPublic = typePariEtNumerosPourCourse(course);

      // ignore: avoid_print
      print('[A26-T1] cascade → « ${reco.typePari} » (${reco.nbNumeros}) | '
          'public → « ${viaPublic.tp} » (${viaPublic.nums.length}) | '
          'regleNbNumerosPourTypePari → ${regleNbNumerosPourTypePari(reco.typePari)}');

      expect(viaPublic.tp, reco.typePari,
          reason: 'une seule source de décision');
      expect(reco.nbNumeros, regleNbNumerosPourTypePari(reco.typePari),
          reason: 'le nombre de chevaux est DÉCIDÉ, jamais déduit');
      expect(viaPublic.nums, hasLength(reco.nbNumeros));

      // Aucun numéro inventé : tous présents dans la course.
      final Set<String> numerosCourse =
          course.partants.map((ZtPartant p) => p.numero).toSet();
      for (final String n in viaPublic.nums) {
        expect(numerosCourse, contains(n),
            reason: 'aucun numéro ne doit être inventé');
      }
    });

    test('T2 — une ABSTENTION ne propose aucun pari : type « À surveiller » '
        'et ZÉRO numéro', () {
      final ZtCourse course =
          _course(scores: <double>[10.0, 9.0, 8.0, 7.0], cote: '12.0');
      final RecommandationPari reco = cascadeRecommandation(
        course: course,
        seuils: IaMemoryService.instance.seuilsConfiance,
        scoreConf: 10.0,
        score2nd: 9.0,
        score3: 8.0,
        score4: 7.0,
        coteTop: 12.0,
      );
      // ignore: avoid_print
      print('[A26-T2] abstention → « ${reco.typePari} » '
          '(${reco.nbNumeros}) estAbstention=${reco.estAbstention}');
      expect(reco.nbNumeros, 0,
          reason: 'une abstention ne désigne AUCUN cheval');
      expect(reco.estAbstention, isTrue,
          reason: 'le type « À surveiller » est une abstention publiée');
    });

    testWidgets('T3 — la feuille montée affiche le libellé de la cascade et '
        'le bouton « Appliquer » porte EXACTEMENT ce libellé',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'ia_precision_migrated_v3': true,
      });
      installerDoubleCanalFileNotifs(null);
      AlertService.instance.reinitialiserChaineFilePourTest();
      ZoneTurfService.viderCachePourResetComplet();
      DataRefreshService.instance.viderMemoirePourResetComplet();
      await IaMemoryService.instance.recharger();

      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(900, 5000);
      addTearDown(tester.view.reset);

      final ZtCourse course =
          _course(scores: <double>[88.0, 55.0, 50.0, 45.0], cote: '12.0');
      final ZtReunion reunion = _reunion(<ZtCourse>[course]);

      final RecommandationPari attendu = cascadeRecommandation(
        course: course,
        seuils: IaMemoryService.instance.seuilsConfiance,
        scoreConf: 88.0,
        score2nd: 55.0,
        score3: 50.0,
        score4: 45.0,
        coteTop: 12.0,
      );

      await http.runWithClient(() async {
        final PmuProvider pmu = PmuProvider();
        await tester.pumpWidget(MultiProvider(
          providers: <ChangeNotifierProvider<ChangeNotifier>>[
            ChangeNotifierProvider<PmuProvider>.value(value: pmu),
            ChangeNotifierProvider<DataRefreshService>.value(
                value: DataRefreshService.instance),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (BuildContext ctx) => TextButton(
                  onPressed: () => showBetSheet(
                    ctx,
                    reunion: reunion,
                    course: course,
                    alertService: AlertService.instance,
                    onBetPlaced: () {},
                  ),
                  child: const Text('OUVRIR'),
                ),
              ),
            ),
          ),
        ));
        await tester.tap(find.text('OUVRIR'));
        await _pomper(tester, 40);

        final List<String> textes = _textes(tester);
        // ignore: avoid_print
        print('[A26-T3] libellé recommandé attendu : « ${attendu.typePari} »');
        // ignore: avoid_print
        print('[A26-T3] boutons « Appliquer » : '
            '${textes.where((String t) => t.startsWith('Appliquer')).toList()}');

        // Le bouton « Appliquer » porte le libellé EXACT de la cascade.
        final String libelleBouton = 'Appliquer : ${attendu.typePari}';
        final bool boutonPresent = textes.contains(libelleBouton);
        // ignore: avoid_print
        print('[A26-T3] « $libelleBouton » présent : $boutonPresent');
        expect(boutonPresent, isTrue,
            reason: 'la sélection proposée doit reprendre le libellé '
                'recommandé — textes : ${textes.where((String t) => t.contains('Appliquer')).toList()}');
      }, _fabriqueClient());

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('T4 — après « Appliquer » puis « Valider », le pari écrit '
        'porte EXACTEMENT le type recommandé et il est LIÉ au suivi',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'ia_precision_migrated_v3': true,
      });
      installerDoubleCanalFileNotifs(null);
      AlertService.instance.reinitialiserChaineFilePourTest();
      ZoneTurfService.viderCachePourResetComplet();
      DataRefreshService.instance.viderMemoirePourResetComplet();
      await IaMemoryService.instance.recharger();

      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(900, 5000);
      addTearDown(tester.view.reset);

      final ZtCourse course =
          _course(scores: <double>[88.0, 55.0, 50.0, 45.0], cote: '12.0');
      final ZtReunion reunion = _reunion(<ZtCourse>[course]);

      final RecommandationPari attendu = cascadeRecommandation(
        course: course,
        seuils: IaMemoryService.instance.seuilsConfiance,
        scoreConf: 88.0,
        score2nd: 55.0,
        score3: 50.0,
        score4: 45.0,
        coteTop: 12.0,
      );

      await http.runWithClient(() async {
        final PmuProvider pmu = PmuProvider();
        await tester.pumpWidget(MultiProvider(
          providers: <ChangeNotifierProvider<ChangeNotifier>>[
            ChangeNotifierProvider<PmuProvider>.value(value: pmu),
            ChangeNotifierProvider<DataRefreshService>.value(
                value: DataRefreshService.instance),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (BuildContext ctx) => TextButton(
                  onPressed: () => showBetSheet(
                    ctx,
                    reunion: reunion,
                    course: course,
                    alertService: AlertService.instance,
                    onBetPlaced: () {},
                  ),
                  child: const Text('OUVRIR'),
                ),
              ),
            ),
          ),
        ));
        await tester.tap(find.text('OUVRIR'));
        await _pomper(tester, 40);

        // ① ACCEPTER la sélection recommandée.
        final Finder boutonAppliquer =
            find.text('Appliquer : ${attendu.typePari}');
        expect(boutonAppliquer, findsOneWidget,
            reason: 'le bouton doit reprendre le libellé recommandé');
        await tester.tap(boutonAppliquer);
        await _pomper(tester, 30);

        // ② VALIDER → le pari est écrit.
        final Finder valider = find.textContaining('Valider —');
        // ignore: avoid_print
        print('[A26-T4] boutons Valider : '
            '${_textes(tester).where((String t) => t.startsWith('Valider')).toList()}');
        expect(valider, findsWidgets, reason: 'un bouton Valider est présent');
        await tester.tap(valider.first);
        await _pomper(tester, 40);

        // ③ CONCORDANCE du pari enregistré.
        final List<UserPrediction> preds = pmu.predictions;
        // ignore: avoid_print
        print('[A26-T4] prédictions écrites : ${preds.length}');
        for (final UserPrediction p in preds) {
          // ignore: avoid_print
          print('[A26-T4]   typePari="${p.typePari}" '
              'numeros=${p.numerosJoues} idTicketLie=${p.idTicketLie}');
        }
        expect(preds, isNotEmpty,
            reason: 'la validation doit écrire un pari dans le profil');

        final UserPrediction ecrit = preds.last;
        expect(ecrit.typePari, attendu.typePari,
            reason: 'le pari écrit porte le type RECOMMANDÉ et ACCEPTÉ — '
                'aucune divergence entre affichage, sélection et écriture');
        // Le nombre de numéros écrits est celui du type décidé.
        expect(ecrit.numerosJoues.length,
            regleNbNumerosPourTypePari(attendu.typePari),
            reason: 'le nombre de numéros est celui du type décidé');

        // ④ LIAISON : le pari écrit désigne le suivi du même événement.
        expect(ecrit.idTicketLie, isNotNull,
            reason: 'le pari est lié à son ticket de suivi');
        final Iterable<TrackedCourse> suivis =
            AlertService.instance.trackedCourses.values
                .where((TrackedCourse t) => t.storageKey == ecrit.idTicketLie);
        // ignore: avoid_print
        print('[A26-T4] suivis liés : ${suivis.length}');
        expect(suivis, isNotEmpty,
            reason: 'le pari écrit est lié à un suivi réel (liaison certaine)');
        expect(suivis.first.typePari, attendu.typePari,
            reason: 'le suivi porte le MÊME type que le pari écrit');
      }, _fabriqueClient());

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('T6 — type COMBINÉ (Couplé Placé, 2 chevaux) : le pari écrit '
        'porte le type recommandé ET deux numéros',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'ia_precision_migrated_v3': true,
      });
      installerDoubleCanalFileNotifs(null);
      AlertService.instance.reinitialiserChaineFilePourTest();
      ZoneTurfService.viderCachePourResetComplet();
      DataRefreshService.instance.viderMemoirePourResetComplet();
      await IaMemoryService.instance.recharger();

      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(900, 5000);
      addTearDown(tester.view.reset);

      // Scores mesurés (sonde) : la cascade rend ici « Couplé Placé » (2).
      final ZtCourse course =
          _course(scores: <double>[60.0, 58.0, 30.0, 25.0], cote: '12.0');
      final ZtReunion reunion = _reunion(<ZtCourse>[course]);

      final RecommandationPari attendu = cascadeRecommandation(
        course: course,
        seuils: IaMemoryService.instance.seuilsConfiance,
        scoreConf: 60.0,
        score2nd: 58.0,
        score3: 30.0,
        score4: 25.0,
        coteTop: 12.0,
      );
      // ignore: avoid_print
      print('[A26-T6] type décidé : « ${attendu.typePari} » '
          '(${attendu.nbNumeros} chevaux)');
      expect(attendu.typePari, 'Couplé Placé',
          reason: 'scénario combiné : le type doit être un pari à 2 chevaux');
      expect(attendu.nbNumeros, 2);

      await http.runWithClient(() async {
        final PmuProvider pmu = PmuProvider();
        await tester.pumpWidget(MultiProvider(
          providers: <ChangeNotifierProvider<ChangeNotifier>>[
            ChangeNotifierProvider<PmuProvider>.value(value: pmu),
            ChangeNotifierProvider<DataRefreshService>.value(
                value: DataRefreshService.instance),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (BuildContext ctx) => TextButton(
                  onPressed: () => showBetSheet(
                    ctx,
                    reunion: reunion,
                    course: course,
                    alertService: AlertService.instance,
                    onBetPlaced: () {},
                  ),
                  child: const Text('OUVRIR'),
                ),
              ),
            ),
          ),
        ));
        await tester.tap(find.text('OUVRIR'));
        await _pomper(tester, 40);

        final Finder boutonAppliquer =
            find.text('Appliquer : ${attendu.typePari}');
        expect(boutonAppliquer, findsOneWidget,
            reason: 'le libellé affiché est celui de la cascade');
        await tester.tap(boutonAppliquer);
        await _pomper(tester, 30);

        final Finder valider = find.textContaining('Valider —');
        expect(valider, findsWidgets);
        await tester.tap(valider.first);
        await _pomper(tester, 40);

        final List<UserPrediction> preds = pmu.predictions;
        // ignore: avoid_print
        print('[A26-T6] prédictions : ${preds.length}');
        for (final UserPrediction p in preds) {
          // ignore: avoid_print
          print('[A26-T6]   type="${p.typePari}" numeros=${p.numerosJoues}');
        }
        expect(preds, isNotEmpty);
        final UserPrediction ecrit = preds.last;
        expect(ecrit.typePari, 'Couplé Placé',
            reason: 'le pari écrit porte le type combiné recommandé');
        expect(ecrit.numerosJoues, hasLength(2),
            reason: 'un Couplé engage EXACTEMENT deux numéros');
        expect(ecrit.numerosJoues.toSet(), hasLength(2),
            reason: 'les deux numéros sont distincts');
      }, _fabriqueClient());

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    test('T5 — regleNbNumerosPourTypePari est l\'unique définition du nombre '
        'et couvre les 8 types réels', () {
      // Les 8 types de la feuille : le nombre exigé est DÉCIDÉ par la règle.
      for (final String t in <String>[
        'Simple Gagnant',
        'Simple Placé',
        'Gagnant+Placé',
        'Couplé Gagnant',
        'Couplé Placé',
        'Tiercé',
        'Quarté+',
        'Quinté+',
      ]) {
        final int n = regleNbNumerosPourTypePari(t);
        // ignore: avoid_print
        print('[A26-T5] $t → $n chevaux');
        expect(n, greaterThan(0),
            reason: 'chaque type réel a un nombre de chevaux défini');
      }
      expect(regleNbNumerosPourTypePari('Tiercé'), 3);
      expect(regleNbNumerosPourTypePari('Quarté+'), 4);
      expect(regleNbNumerosPourTypePari('Quinté+'), 5);
      expect(regleNbNumerosPourTypePari('Couplé Gagnant'), 2);
      expect(regleNbNumerosPourTypePari('Couplé Placé'), 2);
    });
  });
}
