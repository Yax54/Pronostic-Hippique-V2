// É10 renforcée — NA-19 : ce que la VRAIE feuille de pari affiche.
//
// La feuille est ouverte par son point d'entrée public `showBetSheet`, puis
// l'onglet « Calculateur » est ouvert par un appui réel.
//
//   BS-01  champ complet : « marché ≈ 32 % » pour le Simple Gagnant du favori
//          (0,4 / 1,245), précision des places pour le Placé, « désordre
//          inclus » pour les paris à plusieurs chevaux ; plus aucun
//          « % de réussite » ;
//   BS-02  une seule cote absente dans le champ : « probabilité inconnue »
//          partout, aucun pourcentage de marché ;
//   BS-03  la mention des limites est affichée.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/providers/pmu_provider.dart';
import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/probabilite_pari_marche.dart';
import 'package:pronostic_hippique/widgets/bet_bottom_sheet.dart';

const cotes8 = ['2.5', '4.0', '5.0', '8.0', '10.0', '12.5', '20.0', '25.0'];

ZtCourse course({int? sansCote, double scoreFavori = 80.0}) => ZtCourse(
      numCourse: 1,
      anchor: '',
      nom: 'PRIX TEST',
      heure: '13h50',
      distance: '2100',
      prix: '',
      type: 'Attelé',
      piste: '',
      categorie: '',
      isQuinte: false,
      pronosticZt: const [],
      partants: [
        for (var i = 0; i < 8; i++)
          ZtPartant(
            numero: '${i + 1}',
            nom: 'CHEVAL ${i + 1}',
            driver: '',
            entraineur: '',
            proprietaire: '',
            gains: '',
            record: '',
            musique: '',
            cote: sansCote == i + 1 ? '' : cotes8[i],
            ageSexe: '',
            scoreIA: i == 0 ? scoreFavori : 30.0 - i,
            rang: i + 1,
          ),
      ],
    );

final reunion = ZtReunion(
    code: 'R1', lieu: 'VINCENNES', discipline: 'Attelé', dateStr: '', courses: []);

/// Débordements de rendu relevés au dernier montage (origine et ampleur).
List<String> gDebordements = <String>[];

/// Textes de l'onglet « Parier », relevés avant l'ouverture du calculateur.
List<String> gTextesParier = <String>[];

/// ★ BLOC 3 / LOT 3 — extension ADDITIVE du harnais : un appelant qui a
/// besoin d'une identité T₀ authentique (date + ancre) peut fournir sa
/// propre `ZtReunion`. Valeur par défaut : la `reunion` du harnais, donc
/// AUCUN changement de comportement pour les témoins BS-01 … BS-06.
Future<List<String>> ouvrirCalculateur(WidgetTester tester, ZtCourse c,
    {double largeur = 700, ZtReunion? reunionOverride}) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = Size(largeur, 5000);
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues(<String, Object>{});
  // Défaut de CE harnais (pas du produit), mesuré : un second montage dans le
  // même test trouvait la feuille précédente encore ouverte, et l'appui sur
  // « OUVRIR » touchait sa barrière. On démonte donc avant chaque ouverture.
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();

  final debordements = <String>[];
  final ancien = FlutterError.onError;
  FlutterError.onError = (FlutterErrorDetails d) {
    if (d.toString().contains('overflowed')) {
      // Origine relevée (fichier:ligne du widget fautif) pour pouvoir dire si
      // le débordement vient des libellés de probabilité ou d'ailleurs.
      final m = RegExp(r'bet_bottom_sheet\.dart:(\d+)').firstMatch(d.toString());
      final o = RegExp(r'overflowed by ([0-9.]+) pixels on the (\w+)')
          .firstMatch(d.toString());
      debordements.add('l.${m?.group(1) ?? '?'} ${o?.group(1)}px ${o?.group(2)}');
      return;
    }
    ancien?.call(d);
  };
  try {
    await http.runWithClient(() async {
      final pmu = PmuProvider();
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider<PmuProvider>.value(value: pmu),
          ChangeNotifierProvider.value(value: DataRefreshService.instance),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => TextButton(
                onPressed: () => showBetSheet(ctx,
                    reunion: reunionOverride ?? reunion,
                    course: c,
                    alertService: AlertService.instance,
                    onBetPlaced: () {}),
                child: const Text('OUVRIR'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('OUVRIR'));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.text('📊 Calculateur'), findsOneWidget,
          reason: 'TÉMOIN : la vraie feuille de pari est ouverte');
      gTextesParier = <String>[
        for (final w in tester.widgetList<Text>(find.byType(Text)))
          w.data ?? w.textSpan?.toPlainText() ?? ''
      ];
      await tester.tap(find.text('📊 Calculateur'));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }, () => MockClient((r) async => http.Response('{}', 200)));
  } finally {
    FlutterError.onError = ancien;
  }
  expect(find.text('📊 Calculateur de gains PMU'), findsOneWidget,
      reason: 'TÉMOIN : l\'onglet Calculateur est affiché');
  final textes = <String>[
    for (final w in tester.widgetList<Text>(find.byType(Text)))
      w.data ?? w.textSpan?.toPlainText() ?? ''
  ];
  // ignore: avoid_print
  print('MESURE libellés de probabilité : '
      '${textes.where((t) => t.startsWith('marché') || t.startsWith('probabilité')).toList()} '
      '| largeur $largeur | débordements : $debordements');
  gDebordements = debordements;
  return textes;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const delai = Timeout(Duration(seconds: 120));

  testWidgets('BS-01 — champ complet : probabilités du marché affichées',
      (tester) async {
    final c = course();
    final t = await ouvrirCalculateur(tester, c);
    String attendu(String type, List<String> n) =>
        probabilitePariMarche(course: c, typePari: type, numeros: n).libelle;

    expect(attendu('Simple Gagnant', ['1']), 'marché ≈ 32 %',
        reason: 'TÉMOIN : 0,4 / 1,245 = 32,1 %');
    expect(t, contains('marché ≈ 32 %'));
    expect(t, contains(attendu('Simple Placé', ['1'])));
    expect(attendu('Simple Placé', ['1']), endsWith('(3 premières places)'));
    expect(t, contains(attendu('Gagnant+Placé', ['1'])));
    expect(t, contains(attendu('Tiercé', ['1', '2', '3'])));
    expect(t, contains(attendu('Quarté+', ['1', '2', '3', '4'])));
    expect(t, contains(attendu('Quinté+', ['1', '2', '3', '4', '5'])));
    expect(attendu('Tiercé', ['1', '2', '3']), endsWith('(désordre inclus)'));
    expect(t.where((x) => x.contains('réussite')), isEmpty,
        reason: 'plus aucun « % de réussite »');
    expect(t.where((x) => x == 'probabilité inconnue'), isEmpty);
  }, timeout: delai);

  testWidgets('BS-02 — une cote absente : probabilité inconnue partout',
      (tester) async {
    final t = await ouvrirCalculateur(tester, course(sansCote: 6));
    expect(t.where((x) => x == 'probabilité inconnue').length, 6,
        reason: 'les six cartes du calculateur');
    expect(t.where((x) => x.startsWith('marché')), isEmpty,
        reason: 'aucun pourcentage sur un champ incomplet');
    expect(t.where((x) => x.contains('réussite')), isEmpty);
  }, timeout: delai);

  // ★ RÉGRESSION DE MISE EN PAGE introduite par NA-19, MESURÉE puis corrigée.
  //   Journaux : E10_NA19_DEBORDEMENT_ancien_code_0f6cada.log (avant NA-19,
  //   700 px : aucun débordement) et …_avant_correction_HEAD.log (après NA-19 :
  //   5 débordements de 115 à 178 px sur la rangée du badge). Les nouveaux
  //   libellés sont plus longs que l'ancien « ~32% réussite ».
  testWidgets('BS-04 — 700 px : aucun débordement (comme avant NA-19)',
      (tester) async {
    await ouvrirCalculateur(tester, course());
    expect(gDebordements, isEmpty);
    await ouvrirCalculateur(tester, course(sansCote: 6));
    expect(gDebordements, isEmpty);
  }, timeout: delai);

  // À 360 px, la feuille débordait DÉJÀ avant NA-19 en plusieurs endroits avec
  // la police de test (Ahem, plus large que la police réelle) : ces
  // débordements-là sont relevés et imprimés, pas corrigés ici. Ce test exige
  // seulement qu'AUCUN ne vienne des rangées de badge de probabilité.
  testWidgets('BS-05 — 360 px : les rangées de badge ne débordent pas',
      (tester) async {
    final lignes = File('lib/widgets/bet_bottom_sheet.dart').readAsLinesSync();
    final rangees = <int>{
      for (var i = 0; i < lignes.length; i++)
        if (lignes[i].contains('NA-19-RANGEE-BADGE'))
          for (var k = 1; k <= 4; k++) i + 1 + k,
    };
    expect(rangees.length, 8, reason: 'TÉMOIN : deux rangées repérées');
    for (final c in [course(), course(sansCote: 6)]) {
      await ouvrirCalculateur(tester, c, largeur: 360);
      final fautifs = gDebordements
          .where((d) => rangees.contains(int.tryParse(
              RegExp(r'l\.(\d+)').firstMatch(d)?.group(1) ?? '')))
          .toList();
      expect(fautifs, isEmpty);
    }
  }, timeout: delai);

  // ★ É10 — MISE PRÉSÉLECTIONNÉE PAR LE SCORE (supprimée sur décision de
  //   l'utilisateur). Avant : 20 € si le score du cheval ≥ 80, 10 € si ≥ 65,
  //   5 € si ≥ 50, sinon 2 € — un score traité comme une probabilité de gain,
  //   sans qu'aucun libellé ne l'annonce. Défaut reproduit ici même avant
  //   correction (journal E10_MISE_PRESELECTION_AVANT_correction.log).
  testWidgets('BS-06 — la mise initiale ne dépend pas du score IA',
      (tester) async {
    String miseInitiale(List<String> t) => t.firstWhere(
        (x) => x.startsWith('Mise actuelle : '),
        orElse: () => 'ABSENT');
    final hautes = await ouvrirCalculateur(tester, course(scoreFavori: 92));
    final basses = await ouvrirCalculateur(tester, course(scoreFavori: 35));
    // ignore: avoid_print
    print('MESURE mise initiale | score 92 : ${miseInitiale(hautes)} '
        '| score 35 : ${miseInitiale(basses)}');
    expect(miseInitiale(hautes), isNot('ABSENT'), reason: 'TÉMOIN');
    expect(miseInitiale(hautes).split(' — ').first,
        miseInitiale(basses).split(' — ').first,
        reason: 'la même mise initiale quel que soit le score');
    expect(miseInitiale(hautes), startsWith('Mise actuelle : 10 €'),
        reason: 'valeur initiale déclarée du champ `_mise`, inchangée');
  }, timeout: delai);

  testWidgets('BS-03 — la mention des limites est affichée', (tester) async {
    final t = await ouvrirCalculateur(tester, course());
    expect(
        t.where((x) =>
            x.contains('Ce ne sont pas des probabilités étalonnées de l\'IA')),
        isNotEmpty);
    expect(t.where((x) => x.contains('modèle de Harville')), isNotEmpty);
    expect(t.where((x) => x.contains('statistiques PMU réelles')), isEmpty);
    expect(t.where((x) => x.contains('cotes IA')), isEmpty);
  }, timeout: delai);
}
