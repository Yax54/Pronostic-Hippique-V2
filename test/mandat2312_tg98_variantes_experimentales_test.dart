// ═══════════════════════════════════════════════════════════════════════════
//  TG98 — LES VARIANTES MATHÉMATIQUES SONT RENDUES DISPONIBLES AU LABORATOIRE
//
//  Autorisation du 24/12/2026 : implémentation + disponibilité expérimentale
//  ET évaluation comparative AUTORISÉES ; activation en production INTERDITE.
//
//  Ce que ce fichier mesure, et rien de plus :
//   V1 — le panneau s'affiche, calcule et publie les quatre variantes ;
//   V2 — le calcul suit RÉELLEMENT les fonctions du module de recherche
//        (comparaison à la valeur rendue par l'appel direct) ;
//   V3 — le panneau n'écrit AUCUN poids, aucun seuil, aucune préférence ;
//   V4 — l'activation en production reste impossible : le module n'est
//        importé par aucun service de décision.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/recherche/variantes_mathematiques.dart'
    show
        noteEloCentree,
        positionsMusiqueVariante,
        probabilitesPaiementPlace,
        probabilitesVictoire;
import 'package:pronostic_hippique/widgets/ia/panneau_variantes_experimentales.dart';

Future<void> _pomper(WidgetTester tester, {int n = 8}) async {
  for (int i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('TG98-V1 — le panneau calcule et publie les quatre variantes',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 4000));
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(child: PanneauVariantesExperimentales()),
      ),
    ));
    await _pomper(tester);

    // ① Softmax sur les quatre scores saisis par défaut (80, 58, 47, 30).
    final Map<String, double> p = probabilitesVictoire(
        const <String, double>{'1': 80, '2': 58, '3': 47, '4': 30});
    final String p1 = p['1']!.toStringAsFixed(4);

    // ④ ELO centré sur le rating 1500 saisi par défaut.
    final String elo = noteEloCentree(1500).toStringAsFixed(4);

    // ③ Musique de démonstration.
    final List<int> pos = positionsMusiqueVariante('1s2c3h0aDa(25)4m');

    final Finder scroll = find.byType(SingleChildScrollView);
    expect(scroll, findsOneWidget);

    // Les valeurs rendues par le module doivent FIGURER dans l'arbre rendu.
    expect(find.textContaining(p1), findsWidgets,
        reason: '① la probabilité softmax doit être publiée : $p1');
    expect(find.textContaining(elo), findsWidgets,
        reason: '④ la note ELO centrée doit être publiée : $elo');
    expect(find.textContaining('$pos'), findsWidgets,
        reason: '③ la lecture V-M3 doit être publiée : $pos');

    // ② Harville : trois places payées par défaut.
    final List<double> pPlaces =
        probabilitesPaiementPlace(p.values.toList(), 3);
    expect(find.textContaining(pPlaces.first.toStringAsFixed(4)),
        findsWidgets,
        reason: '② la probabilité placé Harville doit être publiée');

    // Les trois avertissements d'arbitrage sont présents.
    expect(find.textContaining('ARB-A11'), findsWidgets);
    expect(find.textContaining('ARB-A7'), findsWidgets);
    expect(find.textContaining('ARB-A8'), findsWidgets);

    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('TG98-V2 — une entrée modifiée change le résultat affiché',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 4000));
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(child: PanneauVariantesExperimentales()),
      ),
    ));
    await _pomper(tester);

    // Changer le rating ELO de 1500 à 1200 : la note doit passer de 50 à 37,5.
    final Finder ratingField =
        find.widgetWithText(TextField, 'Rating ELO (0 ou négatif = inconnu)');
    expect(ratingField, findsOneWidget);
    await tester.enterText(ratingField, '1200');
    await _pomper(tester);

    expect(find.text(noteEloCentree(1200).toStringAsFixed(4)), findsWidgets,
        reason: 'la note ELO doit suivre la saisie (37,5 pour 1200)');
    expect(find.text(noteEloCentree(1500).toStringAsFixed(4)), findsNothing,
        reason: 'l\'ancienne valeur ne doit plus être affichée');

    await tester.binding.setSurfaceSize(null);
  });

  test('TG98-V3 — le panneau n\'écrit AUCUN poids, seuil ni préférence', () {
    final String brut = File(
            'lib/widgets/ia/panneau_variantes_experimentales.dart')
        .readAsStringSync();
    final String sansCommentaires = brut
        .split('\n')
        .where((String l) {
          final String t = l.trimLeft();
          return !t.startsWith('//') && !t.startsWith('///');
        })
        .join('\n');
    final String code = sansCommentaires
        .replaceAll(RegExp(r"'[^'\n]*'"), "''")
        .replaceAll(RegExp(r'"[^"\n]*"'), '""');

    for (final String interdit in <String>[
      'IaMemoryService',
      'IaPoidsAdaptatifs',
      'SharedPreferences',
      'setDouble(',
      'setString(',
      'sauvegarder',
      'apprendre',
    ]) {
      expect(code.contains(interdit), isFalse,
          reason: 'le panneau ne doit pas EMPLOYER `$interdit`');
    }
  });

  test('TG98-V4 — aucun service de décision de production n\'importe le module',
      () {
    final RegExp directive = RegExp(
        r'''^\s*(?:import|export)\s+['"][^'"]*variantes_mathematiques\.dart['"]''');
    final List<String> interdits = <String>[
      'lib/services/ia_pronostic_engine.dart',
      'lib/services/ia_memory_service.dart',
      'lib/services/service_gains_tardifs.dart',
      'lib/services/backtesting_service.dart',
      'lib/services/finance_simulateur_officiel.dart',
      'lib/services/simulation_service.dart',
    ];
    for (final String chemin in interdits) {
      final File f = File(chemin);
      if (!f.existsSync()) continue;
      final bool importe = f
          .readAsStringSync()
          .split('\n')
          .any((String l) => directive.hasMatch(l));
      expect(importe, isFalse,
          reason: '★ ACTIVATION INTERDITE : `$chemin` ne doit pas importer '
              'les variantes');
    }
  });
}
