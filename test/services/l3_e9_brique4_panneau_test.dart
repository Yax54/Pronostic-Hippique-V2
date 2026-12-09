// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 3 / É9 — BRIQUE 4
//  LE PANNEAU DES STATISTIQUES COMPARATIVES EST-IL RÉELLEMENT ACCESSIBLE ?
// ═══════════════════════════════════════════════════════════════════════════
///
///  CE QUI EST ÉPROUVÉ ICI
///  ──────────────────────
///    P1  le panneau est MONTÉ dans l'onglet Statistiques de l'écran de
///        performances — c'est la preuve d'accessibilité utilisateur, pas la
///        seule existence d'un service ;
///    P2  sans base ouverte, le panneau affiche un message explicite et ne
///        lève AUCUNE exception ;
///    P3  le panneau ne casse pas la mise en page : aucune exception de
///        débordement ;
///    P4  ⛔ LA GARDE LA PLUS IMPORTANTE : les statistiques HISTORIQUES sont
///        préservées. `IaTabStats` continue de rendre ses sections d'origine
///        ET le panneau comparatif ;
///    P5  le mot « simulé » figure dans l'affichage, et « encaissé » n'est
///        jamais présenté comme un résultat du panneau ;
///    P6  la source du panneau ne contient AUCUNE écriture d'apprentissage.
///
///  ⚠️ Ces tests n'exigent aucune base réelle : ils vérifient le RACCORDEMENT
///     et le comportement en absence de données, qui est l'état d'un appareil
///     neuf.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/widgets/ia/statistiques_comparatives_panel.dart';

Widget _envelopper(Widget child) => MaterialApp(
      theme: ThemeData(brightness: Brightness.dark),
      home: Scaffold(body: child),
    );

void main() {
  group('P — le panneau est un consommateur réel, et il est sûr', () {
    test('P1 le panneau est monté par l\'onglet Statistiques', () {
      //   ⚠️ PREUVE PAR LA SOURCE : un test widget de l'onglet complet
      //      exigerait `IaMemoryService` initialisé et une base ouverte,
      //      c'est-à-dire l'application entière. La preuve structurelle est
      //      ici suffisante et sans faux positif possible : si le widget
      //      n'était pas référencé dans le `build` de `IaTabStats`, il ne
      //      pourrait pas être affiché.
      final String src =
          File('lib/widgets/ia/ia_tab_stats.dart').readAsStringSync();
      expect(src.contains('StatistiquesComparativesPanel()'), isTrue,
          reason: '★ sans cette référence, le panneau ne serait monté nulle '
              'part : le service resterait sans consommateur');
      expect(
        src.contains("import 'statistiques_comparatives_panel.dart'"),
        isTrue,
      );
    });

    testWidgets('P2 sans base ouverte, le panneau affiche un message',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        _envelopper(const StatistiquesComparativesPanel()),
      );
      //   Le chargement est déclenché en post-frame.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));

      expect(tester.takeException(), isNull,
          reason: '★ aucune exception : l\'absence de base est un cas normal, '
              'pas une panne');
      expect(
        find.textContaining('Statistiques comparatives'),
        findsWidgets,
        reason: '★ le titre est rendu : l\'utilisateur voit la section',
      );
    });

    testWidgets('P3 aucune exception de mise en page', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320 * 3, 640 * 3);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        _envelopper(const SingleChildScrollView(
          child: StatistiquesComparativesPanel(),
        )),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));

      expect(tester.takeException(), isNull,
          reason: '★ écran de 320 px : aucun débordement');
    });

    test('P4 les statistiques historiques sont préservées', () {
      final String src =
          File('lib/widgets/ia/ia_tab_stats.dart').readAsStringSync();
      //   Les quatre sections d'origine doivent toujours être appelées.
      for (final String section in <String>[
        '_buildTypesPariStats(',
        '_buildDisciplines(',
        '_buildHippodromeStats(',
        '_buildMesParis(',
      ]) {
        expect(src.contains(section), isTrue,
            reason: '★ $section est une statistique historique : elle ne doit '
                'pas être remplacée par le panneau comparatif');
      }
      //   Et le panneau est ADDITIF, pas substituant.
      expect(src.contains('StatistiquesComparativesPanel()'), isTrue);
    });

    test('P5 l\'affichage distingue simulation et gain encaissé', () {
      final String src =
          File('lib/widgets/ia/statistiques_comparatives_panel.dart')
              .readAsStringSync();
      expect(src.contains('SIMULATION, pas un gain encaissé'), isTrue,
          reason: '★ le mot doit être là, à côté des montants');
      expect(src.contains('Aucun de ces paris n'), isTrue);
      //   ⚠️ Et aucun libellé ne doit promettre un encaissement réel.
      expect(src.contains('gain réellement encaissé'), isFalse);
      expect(src.contains('vos gains réels'), isFalse);
    });

    test('P6 la source du panneau n\'écrit rien et n\'apprend rien', () {
      final String src =
          File('lib/widgets/ia/statistiques_comparatives_panel.dart')
              .readAsStringSync();

      //   ⚠️ PREMIER JET DE CETTE GARDE : elle cherchait le simple mot
      //      « ia_memory_service » et tombait sur un COMMENTAIRE qui explique
      //      précisément l'absence de cet import. Une garde qui interdit de
      //      nommer une dépendance finit par interdire d'en documenter
      //      l'absence. Elle porte donc sur les IMPORTS réels.
      final List<String> imports = RegExp(r"^import '(.+)';$", multiLine: true)
          .allMatches(src)
          .map((RegExpMatch m) => m.group(1)!)
          .toList();
      expect(imports, isNotEmpty);
      for (final String i in imports) {
        expect(i.contains('ia_memory_service'), isFalse,
            reason: '★ aucun import de l\'apprentissage : $i');
        expect(i.contains('alert_service'), isFalse);
      }

      for (final String interdit in <String>[
        'INSERT INTO',
        'UPDATE ',
        'DELETE FROM',
        'enregistrerResultat',
        'ajusterSeuil',
        'mettreAJourStatsTypes',
        'setDouble(',
        'setString(',
      ]) {
        expect(src.contains(interdit), isFalse,
            reason: '★ le panneau ne doit contenir aucun « $interdit » : '
                'il lit et affiche, il n\'écrit ni ne modifie l\'IA');
      }
    });
  });
}
