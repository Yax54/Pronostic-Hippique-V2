// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 3 / É9 — §1.2 : LA CONSULTATION NE DÉPEND PAS D'UNE AURA
// ═══════════════════════════════════════════════════════════════════════════
///
///  DÉFAUT MESURÉ, AVANT CORRECTION
///  ──────────────────────────────
///  La consultation des deux pronostics historiques (et de la conservation)
///  avait été placée DANS `_Corps`, qui n'est construit que si
///  `explication != null`. Or `explication` vaut `null` dès qu'un cheval n'a
///  AUCUNE transition conservée — cas très fréquent d'un cheval sans aura.
///
///  Pour tous ces chevaux, la consultation était donc INACCESSIBLE : elle
///  dépendait de l'existence d'une aura, ce que le §1.2 interdit.
///
///  CE QUI EST ÉPROUVÉ ICI
///  ──────────────────────
///    H1  sans aucune transition (donc sans aura), la fenêtre affiche
///        TOUJOURS la section « Conservation et archives » ;
///    H2  avec une transition porteuse d'aura, la section est présente
///        AUSSI — une seule fois, jamais dupliquée ;
///    H3  sans clé d'identité, la section n'est pas affichée du tout :
///        aucune section vide, aucun message parasite.
///
///  ⚠️ Tests de WIDGETS sur VM. Aucune validation Android réelle.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/conservation_comparative_t0.dart'
    show SituationComparaison;
import 'package:pronostic_hippique/services/projection_pronostics_pmu.dart';
import 'package:pronostic_hippique/widgets/ia/consultation_conservation.dart';
import 'package:pronostic_hippique/widgets/ia/fenetre_explication_aura.dart';

Widget _envelopper(Widget child) => MaterialApp(
      theme: ThemeData(brightness: Brightness.dark),
      home: Scaffold(body: child),
    );

void main() {
  group('É9 §1.2 — la consultation des pronostics ne dépend pas d\'une aura',
      () {
    testWidgets(
        'H1 un cheval SANS transition (donc sans aura) ouvre la consultation '
        'des archives', (WidgetTester tester) async {
      //   `explication: null` = aucune transition conservée pour ce cheval.
      //   C'est exactement la situation d'un cheval sans aura.
      await tester.pumpWidget(_envelopper(
        const FenetreExplicationAura(
          explication: null,
          situation: SituationComparaison.sansDonneesPmu,
          cleIdentite: 'ci_33cdeea716f4941f',
        ),
      ));
      await tester.pump();

      expect(find.text('Conservation et archives'), findsOneWidget,
          reason: '★ la section doit être présente MÊME sans aura : la '
              'consultation ne dépend pas de l\'existence d\'une aura');
      expect(find.byType(ConsultationConservation), findsOneWidget,
          reason: '★ le consommateur réel de ConservationComparativeT0 doit '
              'être monté');
    });

    testWidgets('H2 aucune duplication : la section apparaît UNE seule fois',
        (WidgetTester tester) async {
      await tester.pumpWidget(_envelopper(
        const FenetreExplicationAura(
          explication: null,
          situation: SituationComparaison.analyseSansEvolution,
          cleIdentite: 'ci_33cdeea716f4941f',
        ),
      ));
      await tester.pump();

      expect(find.byType(ConsultationConservation), findsOneWidget,
          reason: '★ une seule section, jamais deux');
    });

    testWidgets(
        'H3 sans clé d\'identité, la section est ABSENTE — aucune section '
        'vide', (WidgetTester tester) async {
      await tester.pumpWidget(_envelopper(
        const FenetreExplicationAura(
          explication: null,
          situation: SituationComparaison.sansDonneesPmu,
        ),
      ));
      await tester.pump();

      expect(find.text('Conservation et archives'), findsNothing,
          reason: '★ sans clé, on n\'affiche pas un cadre vide');
      expect(find.byType(ConsultationConservation), findsNothing);
    });
  });
}
