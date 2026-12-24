// ═══════════════════════════════════════════════════════════════════════════
//  TG101 — LABORATOIRE IA : RACCORDEMENT RÉEL ÉCRAN → PANNEAU → CALCUL
//
//  TG98 prouvait que le panneau, POMPÉ SEUL, publie les quatre variantes.
//  Ce n'était pas une preuve de RACCORDEMENT : un panneau peut exister,
//  compiler et être testé sans jamais être atteignable depuis l'application.
//
//  Ce fichier pompe l'ÉCRAN RÉEL [SimulationScreen] (le Laboratoire IA) et
//  mesure, dans l'arbre réellement construit par l'écran :
//    R1 — le panneau est ATTEIGNABLE dans SimulationScreen (pas seulement
//         importé) ;
//    R2 — ce qu'il AFFICHE est bien la sortie DIRECTE des quatre fonctions
//         du module de recherche (comparaison valeur affichée ↔ appel direct) ;
//    R3 — les paramètres SAISIS sont réellement consommés : modifier le
//         rating change la note ELO affichée ;
//    R4 — l'écran ne modifie AUCUN état de production (ia_poids_v3,
//         ia_seuils_v1, labo_ia_etat_v1 identiques avant/après montage) ;
//    R5 — aucun des services de décision n'importe `variantes_mathematiques`.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/screens/simulation_screen.dart';
import 'package:pronostic_hippique/services/recherche/variantes_mathematiques.dart'
    show
        noteEloCentree,
        positionsMusiqueVariante,
        probabilitesPaiementPlace,
        probabilitesVictoire;
import 'package:pronostic_hippique/widgets/ia/panneau_variantes_experimentales.dart';

import 'support/store_refuseur.dart';

Future<void> _pomper(WidgetTester tester, {int n = 12}) async {
  for (int i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
}

Future<void> _demonter(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 1));
  await tester.binding.setSurfaceSize(null);
}

List<String> _textes(WidgetTester tester) => tester
    .widgetList<Text>(find.byType(Text))
    .map((Text t) => t.data ?? '')
    .toList();

bool _aUnTexte(WidgetTester tester, String s) =>
    _textes(tester).any((String t) => t.contains(s));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late StoreRefuseur store;

  setUp(() {
    store = installerStoreRefuseur();
  });

  testWidgets(
      'TG101-R1/R2 — le panneau des variantes est ATTEINT dans SimulationScreen '
      'et affiche la sortie directe des quatre fonctions',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 12000));
    await tester.pumpWidget(const MaterialApp(home: SimulationScreen()));
    await _pomper(tester, n: 16);

    // R1 — TÉMOIN : l'écran est le Laboratoire ET le panneau y est monté.
    expect(find.byType(SimulationScreen), findsOneWidget);
    expect(find.byType(PanneauVariantesExperimentales), findsOneWidget,
        reason: '★ le panneau est réellement MONTÉ par l\'écran, pas '
            'seulement importé');

    // R2 — les valeurs affichées sont la sortie DIRECTE des fonctions.
    final Map<String, double> p = probabilitesVictoire(
        const <String, double>{'1': 80, '2': 58, '3': 47, '4': 30});
    final String p1 = p['1']!.toStringAsFixed(4);
    final String elo = noteEloCentree(1500).toStringAsFixed(4);
    final List<double> pPlaces = probabilitesPaiementPlace(
        p.values.toList(), 3);
    final List<int> pos = positionsMusiqueVariante('1s2c3h0aDa(25)4m');

    // ignore: avoid_print
    print('[TG101-R2] p1=$p1 | elo=$elo | pPlaces1='
        '${pPlaces.isEmpty ? "-" : pPlaces.first.toStringAsFixed(4)} | '
        'pos=$pos');

    expect(_aUnTexte(tester, p1), isTrue,
        reason: '★ la probabilité de victoire affichée est celle de '
            'probabilitesVictoire (ARB-A11)');
    expect(_aUnTexte(tester, elo), isTrue,
        reason: '★ la note ELO affichée est celle de noteEloCentree '
            '(ARB-A8)');
    expect(_aUnTexte(tester, pPlaces.first.toStringAsFixed(4)), isTrue,
        reason: '★ la probabilité de paiement affichée est celle de '
            'probabilitesPaiementPlace (Harville)');
    // Mesuré : le panneau affiche `'$positions'` (toString de List) → « [1, 2, ...] ».
    expect(_aUnTexte(tester, pos.toString()), isTrue,
        reason: '★ les positions de musique affichées sont celles de '
            'positionsMusiqueVariante (V-M3)');

    await _demonter(tester);
  });

  testWidgets(
      'TG101-R3 — le paramètre SAISI est réellement consommé : changer le '
      'rating change la note ELO affichée',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 12000));
    await tester.pumpWidget(const MaterialApp(home: SimulationScreen()));
    await _pomper(tester, n: 16);

    final Finder champRating = find.descendant(
      of: find.byType(PanneauVariantesExperimentales),
      matching: find.byType(TextField),
    );
    // Le troisième champ du panneau est le rating (après scores et musique).
    expect(champRating, findsAtLeastNWidgets(3));

    final String avant = noteEloCentree(1500).toStringAsFixed(4);
    final String apres = noteEloCentree(1200).toStringAsFixed(4);

    expect(_aUnTexte(tester, avant), isTrue,
        reason: 'TÉMOIN : la valeur 1500 est affichée avant saisie');

    await tester.enterText(champRating.at(2), '1200');
    await _pomper(tester, n: 10);

    // ignore: avoid_print
    print('[TG101-R3] avant=$avant | apres=$apres | '
        'aApres=${_aUnTexte(tester, apres)} | aAvant=${_aUnTexte(tester, avant)}');

    expect(_aUnTexte(tester, apres), isTrue,
        reason: '★ le rating saisi est CONSOMMÉ par noteEloCentree');
    expect(_aUnTexte(tester, avant), isFalse,
        reason: '★ l\'ancienne valeur n\'est plus affichée');

    await _demonter(tester);
  });

  testWidgets(
      'TG101-R4 — le Laboratoire ne modifie aucun état de production : '
      'ia_poids_v3, ia_seuils_v1 et l\'état du labo restent identiques',
      (WidgetTester tester) async {
    // État initial NON TRIVIAL sur les trois clés.
    store = installerStoreRefuseur(initial: <String, Object>{
      'ia_poids_v3': '{"forme":0.25,"gains":0.13}',
      'ia_seuils_v1': '{"sg":83.5}',
      'labo_ia_etat_v1': '{"discipline":"Trot"}',
    });

    final Object? poidsAvant = store.valeurs['flutter.ia_poids_v3'];
    final Object? seuilsAvant = store.valeurs['flutter.ia_seuils_v1'];
    final Object? laboAvant = store.valeurs['flutter.labo_ia_etat_v1'];

    await tester.binding.setSurfaceSize(const Size(900, 12000));
    await tester.pumpWidget(const MaterialApp(home: SimulationScreen()));
    await _pomper(tester, n: 16);

    // TÉMOIN : le panneau est monté.
    expect(find.byType(PanneauVariantesExperimentales), findsOneWidget);

    // ignore: avoid_print
    print('[TG101-R4] poids=${store.valeurs['flutter.ia_poids_v3']} | '
        'seuils=${store.valeurs['flutter.ia_seuils_v1']} | '
        'labo=${store.valeurs['flutter.labo_ia_etat_v1']}');

    expect(store.valeurs['flutter.ia_poids_v3'], poidsAvant,
        reason: '★ aucun poids de production modifié');
    expect(store.valeurs['flutter.ia_seuils_v1'], seuilsAvant,
        reason: '★ aucun seuil de production modifié');
    expect(store.valeurs['flutter.labo_ia_etat_v1'], laboAvant,
        reason: '★ l\'état du laboratoire n\'est pas réécrit au montage');

    await _demonter(tester);
  });

  test('TG101-R5 — AUCUN service de décision de production n\'importe '
      'variantes_mathematiques.dart', () {
    const List<String> servicesDecision = <String>[
      'lib/services/ia_pronostic_engine.dart',
      'lib/services/ia_memory_service.dart',
      'lib/services/recommandation_pari_service.dart',
      'lib/services/backtesting_service.dart',
      'lib/services/finance_simulateur_officiel.dart',
      'lib/services/simulation_service.dart',
    ];
    final List<String> fautifs = <String>[];
    for (final String chemin in servicesDecision) {
      final File f = File(chemin);
      if (!f.existsSync()) continue;
      final String src = f.readAsStringSync();
      // Directive import/export réelle, hors commentaires.
      final Iterable<String> lignes = src
          .split('\n')
          .map((String l) => l.trim())
          .where((String l) => !l.startsWith('//'));
      if (lignes.any((String l) =>
          (l.startsWith('import ') || l.startsWith('export ')) &&
          l.contains('variantes_mathematiques'))) {
        fautifs.add(chemin);
      }
    }
    // ignore: avoid_print
    print('[TG101-R5] fautifs=$fautifs');
    expect(fautifs, isEmpty,
        reason: '★ l\'activation en production reste impossible : aucun '
            'service de décision n\'importe le module de recherche');
  });
}
