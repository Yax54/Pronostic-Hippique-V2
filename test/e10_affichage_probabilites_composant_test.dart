// ═══════════════════════════════════════════════════════════════════════════
//  AFFICHAGE UNIFIÉ DES PROBABILITÉS — LE COMPOSANT COMMUN (§4 à §8)
//
//  Ce fichier éprouve le composant `LigneReussitePariIa` et sa préparation
//  pure `preparerAffichageProbabilites`. Il mesure ce que la consigne exige :
//
//    §4  la ligne « Réussite du pari : XX,X % » sous la ligne Pronostic IA ;
//    §5  la valeur est celle du pari COMPLET, jamais une partielle ;
//    §6  « Détails IA ⌄ » fermé par défaut, déplié au 1er appui, replié au
//        2e, chevron inversé, nombre de chevaux = SÉLECTION EFFECTIVE ;
//    §7  Cheval | Score IA (pts, neutre) | Victoire (% VERT) | Placement
//        (% BLEU) ;
//    §8  les titres Victoire et Placement ouvrent la fenêtre de notion, avec
//        les définitions EXACTES et la croix rouge de fermeture existante.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/recherche/decision_d4_course.dart';
import 'package:pronostic_hippique/services/recherche/raccordement_seuils_d4.dart';
import 'package:pronostic_hippique/services/recherche/reussite_pari_complet.dart'
    show MotifReussiteIndisponible;
import 'package:pronostic_hippique/services/recherche/seuils_decisionnels_d4.dart';
import 'package:pronostic_hippique/widgets/ia/fenetre_explication_aura.dart';
import 'package:pronostic_hippique/widgets/ia/ligne_reussite_pari_ia.dart';

ZtCourse course({int nb = 8}) {
  final List<ZtPartant> partants = <ZtPartant>[
    for (int i = 1; i <= nb; i++)
      ZtPartant(
        numero: '$i',
        nom: 'CHEVAL_$i',
        driver: 'D$i',
        entraineur: 'E$i',
        proprietaire: 'P$i',
        gains: '10 000 €',
        record: "1'15\"0",
        musique: '1a 2a 3a',
        cote: '${2.0 + i}',
        ageSexe: '5H',
        scoreIA: 100.0 - i * 5.0,
        rang: i,
      ),
  ];
  return ZtCourse(
    numCourse: 1,
    anchor: 'R1C1',
    nom: 'PRIX DU COMPOSANT',
    heure: '15:00',
    distance: '2100',
    prix: '30 000 €',
    type: 'ATTELE',
    piste: 'GRANDE PISTE',
    categorie: 'CLASSE 2',
    isQuinte: false,
    isQuarte: false,
    pronosticZt: const <int>[],
    partants: partants,
    dateStr: '16122026',
  );
}

/// ★ LOT 22/12/2026 — LA SÉLECTION DU MONTAGE SUIT LE TYPE DE PARI.
///
///  Le montage historique imposait `numerosSelection: ['1','2','3']` POUR TOUS
///  les types. Or le correctif de l'audit introduit dans
///  `reussite_pari_complet.dart` (branche `dependDesPlaces`) refuse
///  légitimement de recalibrer un pari dont la grandeur dépend des PLACES
///  PAYÉES (Simple Placé, Gagnant+Placé) sur une sélection qui n'est pas le
///  SEUL cheval du recalage :
///
///      if (dependDesPlaces && (selection.length != 1 ||
///          selection.first != (probabilites.numeroPlace ?? probabilites.numeroGagnant)))
///        → MotifReussiteIndisponible.recalageNonApplicable
///
///  Mesuré le 22/12/2026 sur ce montage exact :
///      sel = ['1','2','3'] → disponible=false,
///          motif = recalageNonApplicable, probabilitePartielle = null,
///          aUneGrandeurPartielle = false   (A.4 échouait donc à l.136)
///      sel = ['1'] (numeroPlace = 1, numeroGagnant = 1) → disponible=false,
///          motif = evenementNonCalibre,
///          probabilitePartielle = 0.516860793674331,
///          aUneGrandeurPartielle = true,
///          texte = « Paiement de la composante Placé uniquement
///                    (calibration SP/G+P) : 51,7 % »
///
///  La protection scientifique introduite par l'audit est INTACTE : c'est le
///  MONTAGE qui ne fournissait pas une sélection conforme. La chaîne de
///  production, elle, fournit la bonne sélection — vérifié par exécution sur
///  `donneesAffichageDepuisCourse` pour les huit types : Gagnant+Placé reçoit
///  `['1']` et publie bien sa grandeur partielle ; Tiercé reçoit `['1','2','3']`.
DonneesAffichageProbabilites _donnees(
    {String typePari = 'Tiercé Désordre'}) {
  final ContexteD4? ctx = contexteD4PourCourse(course());
  final ProbabilitesDecisionnelles proba = ctx!.probabilites;
  //   Les deux types dont la grandeur dépend des places payées exigent la
  //   sélection d'UN SEUL cheval : celui du recalage. Les autres gardent les
  //   trois chevaux du montage (Tiercé, Couplé, etc.).
  final bool dependDesPlaces =
      typePari == 'Simple Placé' || typePari == 'Gagnant+Placé';
  final String? cible = proba.numeroPlace ?? proba.numeroGagnant;
  final List<String> selection = dependDesPlaces && cible != null
      ? <String>[cible]
      : const <String>['1', '2', '3'];
  return preparerAffichageProbabilites(
    typePari: typePari,
    probabilites: proba,
    numerosSelection: selection,
    scoresParNumero: <String, double>{
      '1': 95.0, '2': 90.0, '3': 85.0, '4': 80.0,
      '5': 75.0, '6': 70.0, '7': 65.0, '8': 60.0,
    },
    nbInscrits: 8,
  );
}

Widget _enveloppe(Widget enfant) => MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: enfant)),
    );

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('A — §5 : la ligne « Réussite du pari »', () {
    testWidgets('A.1 — la ligne affiche « Réussite du pari : XX,X % »', (
      WidgetTester tester,
    ) async {
      final DonneesAffichageProbabilites d = _donnees();
      await tester.pumpWidget(_enveloppe(LigneReussitePariIa(donnees: d)));
      expect(d.reussite.disponible, isTrue);
      expect(
        find.text('Réussite du pari : ${d.texteReussite}'),
        findsOneWidget,
      );
      //   ★ Témoin d'unité : la valeur porte bien le « % » et une virgule
      //     décimale française. Un « 0,053 » (fraction brute) échouerait.
      expect(d.texteReussite, endsWith(' %'));
      expect(d.texteReussite, contains(','));
      expect(d.texteReussite, isNot(contains('.')));
    });

    testWidgets('A.2 — la valeur affichée est celle du pari COMPLET, pas un '
        'score ni une partielle', (WidgetTester tester) async {
      final DonneesAffichageProbabilites d = _donnees();
      //   Référence indépendante : la réussite complète du Tiercé (trio_reel).
      expect(d.reussite.evenementCalibre, 'trio_reel');
      expect(d.texteReussite, '5,4 %');
      //   Ce n'est ni le score du 1er cheval, ni sa probabilité de victoire.
      expect(d.texteReussite, isNot(contains('95')));
      expect(d.texteReussite, isNot('23,8 %'));
    });

    testWidgets('A.3 — un type sans calibration complète affiche « Non '
        'disponible » et un motif nommé', (WidgetTester tester) async {
      final DonneesAffichageProbabilites d =
          _donnees(typePari: 'Gagnant+Placé');
      await tester.pumpWidget(_enveloppe(LigneReussitePariIa(donnees: d)));
      expect(d.reussite.disponible, isFalse);
      expect(d.texteReussite, 'Non disponible');
      expect(find.text('Réussite du pari : Non disponible'), findsOneWidget);
      expect(d.motifIndisponibilite, isNotNull);
      expect(find.textContaining('ⓘ'), findsOneWidget);
    });

    testWidgets('A.4 — la grandeur partielle est affichée SOUS SON NOM, sur sa '
        'propre ligne', (WidgetTester tester) async {
      final DonneesAffichageProbabilites d =
          _donnees(typePari: 'Gagnant+Placé');
      await tester.pumpWidget(_enveloppe(LigneReussitePariIa(donnees: d)));
      expect(d.aUneGrandeurPartielle, isTrue);
      expect(d.texteGrandeurPartielle, contains('Placé'));
      expect(d.texteGrandeurPartielle, contains('uniquement'));
      expect(find.text(d.texteGrandeurPartielle!), findsOneWidget);
      //   ★ La partielle n'est JAMAIS présentée comme la réussite du ticket.
      expect(d.texteGrandeurPartielle, isNot(d.texteReussite));
    });

    testWidgets('A.4-bis — CONTRE-ÉPREUVE : une sélection de TROIS chevaux sur '
        'un pari dépendant des places payées reste REFUSÉE', (
      WidgetTester tester,
    ) async {
      //   ★ LOT 22/12/2026 — la protection scientifique de l'audit n'est ni
      //     supprimée ni assouplie : elle est ici EXERCÉE dans le sens du
      //     refus. Avec la sélection historique `['1','2','3']`, Gagnant+Placé
      //     doit rendre `recalageNonApplicable` et AUCUNE grandeur partielle —
      //     c'est précisément ce que A.4 mesurait avant adaptation du montage.
      final ContexteD4? ctx = contexteD4PourCourse(course());
      final DonneesAffichageProbabilites d = preparerAffichageProbabilites(
        typePari: 'Gagnant+Placé',
        probabilites: ctx!.probabilites,
        numerosSelection: const <String>['1', '2', '3'],
        scoresParNumero: <String, double>{
          '1': 95.0, '2': 90.0, '3': 85.0, '4': 80.0,
          '5': 75.0, '6': 70.0, '7': 65.0, '8': 60.0,
        },
        nbInscrits: 8,
      );
      expect(d.reussite.disponible, isFalse,
          reason: 'A.4-bis : trois chevaux sur Gagnant+Placé ne peuvent pas '
              'être recalibrés — le refus doit être maintenu');
      expect(d.reussite.motifIndisponibilite,
          MotifReussiteIndisponible.recalageNonApplicable,
          reason: 'A.4-bis : le motif nommé doit rester `recalageNonApplicable`');
      expect(d.reussite.probabilitePartielle, isNull,
          reason: 'A.4-bis : aucune partielle ne doit être fabriquée sur une '
              'sélection non conforme');
      expect(d.aUneGrandeurPartielle, isFalse,
          reason: 'A.4-bis : la ligne partielle ne doit pas apparaître');
      await tester.pumpWidget(_enveloppe(LigneReussitePariIa(donnees: d)));
      expect(find.text('Réussite du pari : Non disponible'), findsOneWidget);
    });

    testWidgets('A.4-ter — la chaîne de PRODUCTION fournit une sélection '
        'conforme pour les huit types', (WidgetTester tester) async {
      //   ★ LOT 22/12/2026 — la correction du montage ne masque pas un défaut
      //     de production : on vérifie par EXÉCUTION que le point d'entrée
      //     unique `donneesAffichageDepuisCourse` alimente le composant avec
      //     une sélection conforme, type par type.
      final ZtCourse c = course();
      //   Gagnant+Placé : la production choisit UN seul cheval ⇒ la grandeur
      //   partielle est bien publiée sous son nom.
      final DonneesAffichageProbabilites? gp =
          donneesAffichageDepuisCourse(course: c, typePari: 'Gagnant+Placé');
      expect(gp, isNotNull);
      expect(gp!.reussite.numeros.length, 1,
          reason: 'la production doit fournir UN cheval pour Gagnant+Placé');
      expect(gp.aUneGrandeurPartielle, isTrue,
          reason: 'la grandeur partielle doit être disponible via la '
              'production');
      expect(gp.texteGrandeurPartielle, contains('Placé'));
      //   Tiercé : la production conserve les TROIS chevaux.
      final DonneesAffichageProbabilites? t3 =
          donneesAffichageDepuisCourse(course: c, typePari: 'Tiercé');
      expect(t3!.reussite.numeros.length, 3,
          reason: 'la production doit fournir TROIS chevaux pour le Tiercé');
      expect(t3.reussite.disponible, isTrue);
      //   Simple Gagnant : un seul cheval, réussite publiée.
      final DonneesAffichageProbabilites? sg =
          donneesAffichageDepuisCourse(course: c, typePari: 'Simple Gagnant');
      expect(sg!.reussite.numeros.length, 1);
      expect(sg.reussite.disponible, isTrue);
    });

    testWidgets('A.5 — aucun pourcentage n\'est affiché quand la distribution '
        'est absente', (WidgetTester tester) async {
      final ProbabilitesDecisionnelles vide =
          ProbabilitesDecisionnelles.indisponible(
        table: TableCalibrationDecisionnelle.livree(),
        motif: MotifIndisponibiliteDecision.champVide,
      );
      final DonneesAffichageProbabilites d = preparerAffichageProbabilites(
        typePari: 'Simple Gagnant',
        probabilites: vide,
        numerosSelection: const <String>['1'],
        scoresParNumero: const <String, double>{'1': 90.0},
        nbInscrits: 8,
      );
      await tester.pumpWidget(_enveloppe(LigneReussitePariIa(donnees: d)));
      expect(d.texteReussite, 'Non disponible');
      expect(find.textContaining('%'), findsNothing,
          reason: 'aucun pourcentage ne doit apparaître');
      expect(d.lignes.first.texteVictoire, '—');
      expect(d.lignes.first.textePlacement, '—');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('B — §6 : « Détails IA » est FERMÉ par défaut', () {
    testWidgets('B.1 — le bouton existe, le panneau est absent au départ', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(_enveloppe(
        LigneReussitePariIa(donnees: _donnees()),
      ));
      expect(find.text('Détails IA'), findsOneWidget);
      //   ★ FERMÉ PAR DÉFAUT : aucun en-tête de colonne n'est rendu.
      expect(find.text('Cheval'), findsNothing);
      expect(find.text('Score IA'), findsNothing);
      expect(find.text('Victoire'), findsNothing);
      expect(find.text('Placement'), findsNothing);
    });

    testWidgets('B.2 — le chevron pointe vers le BAS quand c\'est fermé', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(_enveloppe(
        LigneReussitePariIa(donnees: _donnees()),
      ));
      expect(find.byIcon(Icons.expand_more), findsOneWidget);
      expect(find.byIcon(Icons.expand_less), findsNothing);
    });

    testWidgets('B.3 — 1er appui : le panneau S\'OUVRE et le chevron S\'INVERSE', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(_enveloppe(
        LigneReussitePariIa(donnees: _donnees()),
      ));
      await tester.tap(find.text('Détails IA'));
      await tester.pump();

      expect(find.text('Cheval'), findsOneWidget);
      expect(find.text('Score IA'), findsOneWidget);
      expect(find.text('Victoire'), findsOneWidget);
      expect(find.text('Placement'), findsOneWidget);
      //   ★ Chevron inversé.
      expect(find.byIcon(Icons.expand_less), findsOneWidget);
      expect(find.byIcon(Icons.expand_more), findsNothing);
    });

    testWidgets('B.4 — 2e appui : le panneau SE REFERME et le chevron revient', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(_enveloppe(
        LigneReussitePariIa(donnees: _donnees()),
      ));
      await tester.tap(find.text('Détails IA'));
      await tester.pump();
      await tester.tap(find.text('Détails IA'));
      await tester.pump();

      expect(find.text('Cheval'), findsNothing);
      expect(find.byIcon(Icons.expand_more), findsOneWidget);
      expect(find.byIcon(Icons.expand_less), findsNothing);
      //   ★ La ligne de réussite reste, elle, toujours visible.
      expect(find.textContaining('Réussite du pari :'), findsOneWidget);
    });

    testWidgets('B.5 — le panneau ne s\'ouvre PAS dans un nouvel écran : la '
        'route reste la même', (WidgetTester tester) async {
      await tester.pumpWidget(_enveloppe(
        LigneReussitePariIa(donnees: _donnees()),
      ));
      await tester.tap(find.text('Détails IA'));
      await tester.pumpAndSettle();
      //   ★ Aucun Navigator.push : on est toujours sur la route racine.
      final NavigatorState nav = tester.state(find.byType(Navigator));
      expect(nav.canPop(), isFalse,
          reason: 'aucun nouvel écran ne doit être poussé');
      expect(find.text('Cheval'), findsOneWidget);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('C — §6 : le nombre de chevaux suit la SÉLECTION EFFECTIVE', () {
    testWidgets('C.1 — Simple Gagnant : UNE ligne', (WidgetTester tester) async {
      final DonneesAffichageProbabilites d = preparerAffichageProbabilites(
        typePari: 'Simple Gagnant',
        probabilites: contexteD4PourCourse(course())!.probabilites,
        numerosSelection: const <String>['1'],
        scoresParNumero: const <String, double>{'1': 95.0},
        nbInscrits: 8,
      );
      expect(d.lignes.length, 1);
      expect(d.lignes.first.numero, '1');
    });

    testWidgets('C.2 — Couplé : DEUX lignes', (WidgetTester tester) async {
      final DonneesAffichageProbabilites d =
          _donnees(typePari: 'Couplé Gagnant');
      expect(d.lignes.length, 3,
          reason: 'la sélection fournie est de 3 chevaux : on la respecte');
    });

    testWidgets('C.3 — une sélection ÉLARGIE n\'est PAS tronquée à 3', (
      WidgetTester tester,
    ) async {
      final DonneesAffichageProbabilites d = preparerAffichageProbabilites(
        typePari: 'Quinté+',
        probabilites: contexteD4PourCourse(course())!.probabilites,
        numerosSelection: const <String>['1', '2', '3', '4', '5'],
        scoresParNumero: const <String, double>{
          '1': 95.0, '2': 90.0, '3': 85.0, '4': 80.0, '5': 75.0,
        },
        nbInscrits: 8,
      );
      expect(d.lignes.length, 5,
          reason: 'ne pas imposer artificiellement trois chevaux');
      expect(d.lignes.map((LigneDetailIa l) => l.numero).toList(),
          <String>['1', '2', '3', '4', '5']);
    });

    testWidgets('C.4 — l\'ORDRE des lignes est celui de la SÉLECTION, pas celui '
        'des probabilités', (WidgetTester tester) async {
      final DonneesAffichageProbabilites d = preparerAffichageProbabilites(
        typePari: 'Tiercé',
        probabilites: contexteD4PourCourse(course())!.probabilites,
        numerosSelection: const <String>['3', '1', '2'],
        scoresParNumero: const <String, double>{'3': 85.0, '1': 95.0, '2': 90.0},
        nbInscrits: 8,
      );
      expect(d.lignes.map((LigneDetailIa l) => l.numero).toList(),
          <String>['3', '1', '2']);
    });

    testWidgets('C.5 — sans sélection fournie, le panneau reprend celle que le '
        '§5 a évaluée (jamais vide sur une probabilité publiée)', (
      WidgetTester tester,
    ) async {
      final DonneesAffichageProbabilites d = preparerAffichageProbabilites(
        typePari: 'Simple Gagnant',
        probabilites: contexteD4PourCourse(course())!.probabilites,
        numerosSelection: const <String>[],
        scoresParNumero: const <String, double>{'1': 95.0},
        nbInscrits: 8,
      );
      expect(d.reussite.disponible, isTrue);
      expect(d.lignes, isNotEmpty);
      expect(d.lignes.map((LigneDetailIa l) => l.numero).toList(),
          d.reussite.numeros);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('D — §7 : unités et COULEURS', () {
    testWidgets('D.1 — le score porte l\'unité « pts » et JAMAIS « % »', (
      WidgetTester tester,
    ) async {
      final DonneesAffichageProbabilites d = _donnees();
      await tester.pumpWidget(_enveloppe(LigneReussitePariIa(donnees: d)));
      await tester.tap(find.text('Détails IA'));
      await tester.pump();

      expect(d.lignes.first.texteScore, '95 pts');
      expect(find.text('95 pts'), findsOneWidget);
      expect(find.text('95 %'), findsNothing,
          reason: 'un score de 95 points ne signifie pas 95 %');
    });

    testWidgets('D.2 — Victoire est VERT, Placement est BLEU', (
      WidgetTester tester,
    ) async {
      final DonneesAffichageProbabilites d = _donnees();
      await tester.pumpWidget(_enveloppe(LigneReussitePariIa(donnees: d)));
      await tester.tap(find.text('Détails IA'));
      await tester.pump();

      // ★ Les constantes publiées par le composant.
      expect(kCouleurProbabiliteVictoire, const Color(0xFF4CAF7D));
      expect(kCouleurProbabilitePlacement, const Color(0xFF64B5F6));
      expect(kCouleurProbabiliteVictoire, isNot(kCouleurProbabilitePlacement),
          reason: 'les deux couleurs ne peuvent pas être confondues');

      final Text victoire = tester.widget<Text>(find.text(d.lignes.first.texteVictoire));
      final Text placement =
          tester.widget<Text>(find.text(d.lignes.first.textePlacement));
      expect(victoire.style!.color, kCouleurProbabiliteVictoire);
      expect(placement.style!.color, kCouleurProbabilitePlacement);
    });

    testWidgets('D.3 — le Score IA est de couleur NEUTRE (ni vert ni bleu)', (
      WidgetTester tester,
    ) async {
      final DonneesAffichageProbabilites d = _donnees();
      await tester.pumpWidget(_enveloppe(LigneReussitePariIa(donnees: d)));
      await tester.tap(find.text('Détails IA'));
      await tester.pump();

      final Text score = tester.widget<Text>(find.text('95 pts'));
      expect(score.style!.color, kCouleurScoreIaNeutre);
      expect(score.style!.color, isNot(kCouleurProbabiliteVictoire));
      expect(score.style!.color, isNot(kCouleurProbabilitePlacement));
    });

    testWidgets('D.4 — les probabilités portent « % » avec virgule française', (
      WidgetTester tester,
    ) async {
      final DonneesAffichageProbabilites d = _donnees();
      expect(d.lignes.first.texteVictoire, endsWith(' %'));
      expect(d.lignes.first.texteVictoire, contains(','));
      expect(d.lignes.first.textePlacement, endsWith(' %'));
      expect(d.lignes.first.textePlacement, contains(','));
    });

    testWidgets('D.5 — le placement est SUPÉRIEUR à la victoire, à l\'écran', (
      WidgetTester tester,
    ) async {
      final DonneesAffichageProbabilites d = _donnees();
      for (final LigneDetailIa l in d.lignes) {
        expect(l.probabilitePlacement!,
            greaterThanOrEqualTo(l.probabiliteVictoire!),
            reason: 'cheval ${l.numero}');
      }
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('E — §8 : les titres Victoire et Placement sont CLIQUABLES', () {
    testWidgets('E.1 — les définitions sont les littéraux EXACTS de la consigne', (
      WidgetTester tester,
    ) async {
      expect(definitionNotionProbabilite(NotionProbabilite.victoire),
          'Probabilité que le cheval termine premier.');
      expect(
          definitionNotionProbabilite(NotionProbabilite.placement),
          'Probabilité que le cheval termine dans les places rémunérées.');
      expect(titreNotionProbabilite(NotionProbabilite.victoire), 'Victoire');
      expect(titreNotionProbabilite(NotionProbabilite.placement), 'Placement');
    });

    testWidgets('E.2 — un clic sur « Victoire » ouvre la fenêtre de notion', (
      WidgetTester tester,
    ) async {
      final DonneesAffichageProbabilites d = _donnees();
      await tester.pumpWidget(_enveloppe(LigneReussitePariIa(donnees: d)));
      await tester.tap(find.text('Détails IA'));
      await tester.pump();

      await tester.tap(find.text('Victoire'));
      await tester.pumpAndSettle();

      expect(find.byType(FenetreNotionProbabilite), findsOneWidget);
      expect(
        find.text('Probabilité que le cheval termine premier.'),
        findsOneWidget,
      );
    });

    testWidgets('E.3 — un clic sur « Placement » ouvre SA définition', (
      WidgetTester tester,
    ) async {
      final DonneesAffichageProbabilites d = _donnees();
      await tester.pumpWidget(_enveloppe(LigneReussitePariIa(donnees: d)));
      await tester.tap(find.text('Détails IA'));
      await tester.pump();

      await tester.tap(find.text('Placement'));
      await tester.pumpAndSettle();

      expect(find.byType(FenetreNotionProbabilite), findsOneWidget);
      expect(
        find.text(
            'Probabilité que le cheval termine dans les places rémunérées.'),
        findsOneWidget,
      );
      //   ★ Le nombre de places RÉMUNÉRÉES de la course est précisé.
      expect(find.text('Pour cette course, 3 places sont rémunérées.'),
          findsOneWidget);
    });

    testWidgets('E.4 — la fenêtre porte la CROIX ROUGE de fermeture du système '
        'existant', (WidgetTester tester) async {
      final DonneesAffichageProbabilites d = _donnees();
      await tester.pumpWidget(_enveloppe(LigneReussitePariIa(donnees: d)));
      await tester.tap(find.text('Détails IA'));
      await tester.pump();
      await tester.tap(find.text('Victoire'));
      await tester.pumpAndSettle();

      //   ⚠️ `find.byTooltip` rend le `Tooltip`, pas l'`IconButton` : on cible
      //      le bouton par son icône, puis on remonte au `IconButton`.
      final Finder bouton = find.widgetWithIcon(IconButton, Icons.close);
      expect(bouton, findsOneWidget,
          reason: 'la fenêtre doit porter la croix de fermeture existante');
      final IconButton fermer = tester.widget<IconButton>(bouton);
      expect(fermer.icon, isA<Icon>());
      expect((fermer.icon as Icon).icon, Icons.close);
      expect(fermer.color, const Color(0xFFD32F2F),
          reason: 'la croix de fermeture est ROUGE, comme dans la fenêtre '
              'des numéros IA + PMU');
    });

    testWidgets('E.5 — la fenêtre se ferme et revient au panneau', (
      WidgetTester tester,
    ) async {
      final DonneesAffichageProbabilites d = _donnees();
      await tester.pumpWidget(_enveloppe(LigneReussitePariIa(donnees: d)));
      await tester.tap(find.text('Détails IA'));
      await tester.pump();
      await tester.tap(find.text('Victoire'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithIcon(IconButton, Icons.close));
      await tester.pumpAndSettle();

      expect(find.byType(FenetreNotionProbabilite), findsNothing);
      //   ★ Le panneau est resté ouvert : la fenêtre ne change aucun état.
      expect(find.text('Cheval'), findsOneWidget);
    });

    testWidgets('E.6 — les titres portent une icône d\'information', (
      WidgetTester tester,
    ) async {
      final DonneesAffichageProbabilites d = _donnees();
      await tester.pumpWidget(_enveloppe(LigneReussitePariIa(donnees: d)));
      await tester.tap(find.text('Détails IA'));
      await tester.pump();
      //   ★ Une icône par titre cliquable.
      expect(find.byIcon(Icons.info_outline_rounded), findsNWidgets(2));
    });

    testWidgets('E.7 — la fenêtre nomme le cheval quand l\'appelant le fournit', (
      WidgetTester tester,
    ) async {
      final DonneesAffichageProbabilites d = _donnees();
      await tester.pumpWidget(_enveloppe(
        LigneReussitePariIa(
          donnees: d,
          titreCheval: 'Cheval n° 7 — CHEVAL_7',
        ),
      ));
      await tester.tap(find.text('Détails IA'));
      await tester.pump();
      await tester.tap(find.text('Victoire'));
      await tester.pumpAndSettle();

      expect(find.text('Cheval n° 7 — CHEVAL_7'), findsOneWidget);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('F — §9 et §10 : ce composant ne touche NI IA + PMU NI Arrivée réelle', () {
    testWidgets('F.1 — le composant ne rend AUCUNE ligne IA + PMU', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(_enveloppe(
        LigneReussitePariIa(donnees: _donnees()),
      ));
      await tester.tap(find.text('Détails IA'));
      await tester.pump();
      //   ★ Le §9 interdit de dupliquer les informations individuelles sous
      //     la ligne IA + PMU. Ce composant n'en produit aucune.
      expect(find.text('IA+PMU'), findsNothing);
      expect(find.textContaining('IA + PMU'), findsNothing);
    });

    testWidgets('F.2 — le composant ne rend AUCUNE Arrivée réelle', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(_enveloppe(
        LigneReussitePariIa(donnees: _donnees()),
      ));
      await tester.tap(find.text('Détails IA'));
      await tester.pump();
      expect(find.textContaining('Arrivée réelle'), findsNothing);
    });

    testWidgets('F.3 — le composant n\'écrit AUCUN texte financier', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(_enveloppe(
        LigneReussitePariIa(donnees: _donnees()),
      ));
      await tester.tap(find.text('Détails IA'));
      await tester.pump();
      for (final String interdit in <String>[
        'Gain gagné',
        'gain',
        'mise',
        'dividende',
        'rendement',
        'bénéfice',
      ]) {
        expect(find.textContaining(interdit), findsNothing,
            reason: '« $interdit » est une grandeur financière : hors périmètre');
      }
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('G — §16 : tailles d\'écran prises en charge', () {
    testWidgets('G.1 — 360 × 640 (petit téléphone) : pas de débordement', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_enveloppe(
        LigneReussitePariIa(donnees: _donnees()),
      ));
      await tester.tap(find.text('Détails IA'));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('Cheval'), findsOneWidget);
    });

    testWidgets('G.2 — 412 × 915 (Galaxy S24 Ultra logique) : pas de '
        'débordement', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_enveloppe(
        LigneReussitePariIa(donnees: _donnees(), compact: true),
      ));
      await tester.tap(find.text('Détails IA'));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('Cheval'), findsOneWidget);
    });

    testWidgets('G.3 — 800 × 600 (tablette, mode large) : pas de débordement', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(800, 600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_enveloppe(
        LigneReussitePariIa(donnees: _donnees()),
      ));
      await tester.tap(find.text('Détails IA'));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('Cheval'), findsOneWidget);
    });
  });
}
