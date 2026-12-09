// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 3 / É8 — CONTRE-ÉPREUVES DES AFFICHAGES
//
//  Ce fichier éprouve les COMPOSANTS RÉELLEMENT RACCORDÉS :
//    • [DoublePronosticView] et [LignePronosticView] ;
//    • [FenetreExplicationAura] — croix rouge, défilement vertical, contenu ;
//    • [PastilleNumeroAura] — halo, thèmes clair et sombre, tailles ;
//    • [BlocDoublePronostic] — le montage réel dans la fiche course.
//
//  §28 (explications et affichages) demande explicitement : ouverture de la
//  fenêtre, fermeture par la croix rouge, défilement vertical, exactitude des
//  scores, exactitude des classements, exactitude des dates et heures, fidélité
//  des justifications, consultation de plusieurs transitions, cohérence
//  graphique côte à côte, thèmes clair et sombre, différentes dimensions.
//
//  ⚠️ Ces tests sont des tests de WIDGETS (arbre Flutter sur VM), PAS des
//     vérifications sur appareil Android réel. Aucun appareil n'a été utilisé :
//     rien ici ne doit être présenté comme une validation Android.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/conservation_comparative_t0.dart'
    show EtatReferenceInitiale, SituationComparaison;
import 'package:pronostic_hippique/services/projection_pronostics_pmu.dart';
import 'package:pronostic_hippique/widgets/ia/aura_cheval.dart';
import 'package:pronostic_hippique/widgets/ia/double_pronostic_view.dart';
import 'package:pronostic_hippique/widgets/ia/fenetre_explication_aura.dart';

// ═══════════════════════════════════════════════════════════════════════════
//  JEU DE DONNÉES — objets de projection construits à la main
//
//  ⚠️ Ce sont des OBJETS DE PROJECTION, pas des données de dépôt : ils
//     éprouvent l'AFFICHAGE. L'attribution réelle des auras sur données
//     persistées est éprouvée dans `l3_e8_projection_auras_test.dart`.
// ═══════════════════════════════════════════════════════════════════════════

PartantPronostic _p(
  String numero,
  int rang, {
  double normalise = 0.5,
  double brut = 1.0,
  double? diff,
  Aura aura = Aura.aucune,
  MotifAura motif = MotifAura.aucunEtatB,
}) =>
    PartantPronostic(
      numero: numero,
      rang: rang,
      scoreNormalise: normalise,
      scoreBrut: brut,
      differentielPropre: diff,
      aura: aura,
      motif: motif,
    );

ProjectionPronostics _projectionAvecAuras() {
  final List<PartantPronostic> ligne1 = <PartantPronostic>[
    _p('4', 1),
    _p('8', 2),
    _p('7', 3),
    _p('2', 4),
    _p('11', 5),
    _p('13', 6),
  ];
  final List<PartantPronostic> ligne2 = <PartantPronostic>[
    _p('4', 1,
        diff: -0.42,
        aura: Aura.rouge,
        motif: MotifAura.degradationIndividuelleDemontree),
    _p('13', 2,
        diff: 1.37,
        aura: Aura.jaune,
        motif: MotifAura.ameliorationIndividuelleDemontree),
    _p('7', 3, diff: 0.0, aura: Aura.aucune, motif: MotifAura.deplacementMecanique),
    _p('8', 4, diff: 0.0, aura: Aura.aucune, motif: MotifAura.deplacementMecanique),
    _p('2', 5, diff: 0.0, aura: Aura.aucune, motif: MotifAura.deplacementMecanique),
    _p('11', 6, diff: -0.9, aura: Aura.aucune, motif: MotifAura.scoreSansEffetSurRang),
  ];

  final DateTime instant = DateTime.utc(2026, 12, 9, 15, 35, 12);

  return ProjectionPronostics(
    ligneInitiale: LignePronostic(
      entete: 'Pronostic IA',
      classementComplet: ligne1,
      selection: ligne1.take(5).toList(growable: false),
      instant: DateTime.utc(2026, 12, 9, 12, 0),
    ),
    lignePmu: LignePronostic(
      entete: 'Pronostic IA + PMU',
      classementComplet: ligne2,
      selection: ligne2.take(5).toList(growable: false),
      instant: instant,
      commentaire: 'Dernière actualisation : 15 h 35 — pronostic susceptible '
          'd\'évoluer jusqu\'à T−10.',
    ),
    mouvements: <MouvementSelection>[
      const MouvementSelection(
          numero: '13', entre: true, rangClassement: 2, aura: Aura.jaune),
      const MouvementSelection(
          numero: '11', entre: false, rangClassement: 6, aura: Aura.aucune),
    ],
    situation: SituationComparaison.analyseAvecEvolution,
    instantReferenceB: instant,
    verrouille: false,
    avertissements: const <String>[],
    etatReference: EtatReferenceInitiale.disponible,
  );
}

ExplicationCheval _explicationSuccessive() {
  final DateTime t1 = DateTime.utc(2026, 12, 9, 12, 0, 0);
  final DateTime t2 = DateTime.utc(2026, 12, 9, 12, 15, 0);
  final DateTime t3 = DateTime.utc(2026, 12, 9, 12, 30, 0);
  return ExplicationCheval(
    cleIdentite: 'ci_test',
    numero: '13',
    rangInitial: 12,
    verrouille: true,
    transitions: <TransitionAffichee>[
      TransitionAffichee(
        instant: t1,
        rang: 8,
        scoreNormalise: 0.51,
        scoreBrutT0: 1.2000,
        scoreBrutT: 1.4500,
        differentielPropre: 0.25,
        motif: MotifAura.ameliorationIndividuelleDemontree,
      ),
      TransitionAffichee(
        instant: t2,
        rang: 11,
        scoreNormalise: 0.49,
        scoreBrutT0: 1.2000,
        scoreBrutT: 1.0500,
        differentielPropre: -0.15,
        motif: MotifAura.degradationIndividuelleDemontree,
      ),
      TransitionAffichee(
        instant: t3,
        rang: 2,
        scoreNormalise: 0.58,
        scoreBrutT0: 1.2000,
        scoreBrutT: 1.5750,
        differentielPropre: 0.375,
        motif: MotifAura.ameliorationIndividuelleDemontree,
      ),
    ],
  );
}

Widget _envelopper(Widget child, {Brightness brightness = Brightness.dark}) =>
    MaterialApp(
      theme: ThemeData(
        useMaterial3: true,
        brightness: brightness,
        colorSchemeSeed: const Color(0xFF4CAF7D),
      ),
      home: Scaffold(
        body: SingleChildScrollView(
          child: Padding(padding: const EdgeInsets.all(12), child: child),
        ),
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ══════════════════════════════════════════════════════════════════════
  //  §10 / ARB-51 · LES AURAS AFFICHÉES
  // ══════════════════════════════════════════════════════════════════════
  group('É8 §10/ARB-51 — couleurs et libellés des auras', () {
    test('CO1 — deux couleurs seulement, et aucune couleur orange', () {
      //   ARB-51 : l'aura orange est DÉFINITIVEMENT abandonnée. Ce test
      //   échouerait si une variante orange réapparaissait un jour.
      final CouleursAura jauneSombre =
          CouleursAura.pour(Aura.jaune, Brightness.dark);
      final CouleursAura rougeSombre =
          CouleursAura.pour(Aura.rouge, Brightness.dark);
      final CouleursAura jauneClair =
          CouleursAura.pour(Aura.jaune, Brightness.light);
      final CouleursAura rougeClair =
          CouleursAura.pour(Aura.rouge, Brightness.light);

      expect(jauneSombre.coeur, isNot(rougeSombre.coeur));
      expect(jauneClair.coeur, isNot(rougeClair.coeur));

      // Une couleur « orange » se reconnaît à sa composante verte majoritaire
      // décroissante entre rouge et vert... on vérifie simplement qu'aucune
      // des quatre couleurs de cœur n'est un orange franc (255, 152, 0).
      for (final CouleursAura c in <CouleursAura>[
        jauneSombre,
        rougeSombre,
        jauneClair,
        rougeClair,
      ]) {
        expect(c.coeur, isNot(const Color(0xFFFF9800)));
        expect(c.coeur, isNot(const Color(0xFFFF6D00)));
        expect(c.coeur, isNot(const Color(0xFFFB8C00)));
      }

      // `Aura.aucune` ne produit AUCUN halo : rien ne doit briller sans cause.
      expect(CouleursAura.pour(Aura.aucune, Brightness.dark).halo.a, 0.0);
      expect(CouleursAura.pour(Aura.aucune, Brightness.light).halo.a, 0.0);
    });

    test('CO2 — les libellés nomment la couleur, sans prétendre justifier', () {
      expect(libelleAura(Aura.jaune), 'Amélioration');
      expect(libelleAura(Aura.rouge), 'Dégradation');
      expect(libelleAura(Aura.aucune), isEmpty);
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  //  §17 · HALO AUTOUR DU NUMÉRO
  // ══════════════════════════════════════════════════════════════════════
  group('É8 §17 — halo autour du numéro', () {
    testWidgets('HA1 — une aura dessine un halo, aucune n\'en dessine', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(_envelopper(
        const Column(
          children: <Widget>[
            PastilleNumeroAura(numero: '7', aura: Aura.jaune),
            PastilleNumeroAura(numero: '4', aura: Aura.rouge),
            PastilleNumeroAura(numero: '9', aura: Aura.aucune),
          ],
        ),
      ));

      final Iterable<DecoratedBox> halos = tester.widgetList<DecoratedBox>(
        find.byType(DecoratedBox),
      );
      // Deux pastilles auréolées ⇒ deux DecoratedBox portant une ombre.
      int avecOmbre = 0;
      for (final DecoratedBox d in halos) {
        final Decoration dec = d.decoration;
        if (dec is BoxDecoration && (dec.boxShadow?.isNotEmpty ?? false)) {
          avecOmbre++;
        }
      }
      expect(avecOmbre, 2,
          reason: '★ §17 : seules les deux pastilles auréolées portent un halo');

      // Le chiffre lui-même reste lisible : le texte est présent, inchangé.
      expect(find.text('7'), findsOneWidget);
      expect(find.text('4'), findsOneWidget);
      expect(find.text('9'), findsOneWidget);
    });

    testWidgets('HA2 — le halo est identique dans les THÈMES CLAIR et SOMBRE, '
        'avec des teintes distinctes et lisibles', (WidgetTester tester) async {
      for (final Brightness b in Brightness.values) {
        await tester.pumpWidget(_envelopper(
          const PastilleNumeroAura(numero: '7', aura: Aura.jaune),
          brightness: b,
        ));
        expect(find.byType(PastilleNumeroAura), findsOneWidget);
        expect(tester.takeException(), isNull,
            reason: '★ §17 : aucun défaut de rendu en thème ${b.name}');
      }

      // Les deux thèmes emploient des teintes DIFFÉRENTES, pour rester
      // lisibles sur fond clair comme sur fond sombre.
      expect(
        CouleursAura.pour(Aura.jaune, Brightness.dark).coeur,
        isNot(CouleursAura.pour(Aura.jaune, Brightness.light).coeur),
      );
      expect(
        CouleursAura.pour(Aura.rouge, Brightness.dark).coeur,
        isNot(CouleursAura.pour(Aura.rouge, Brightness.light).coeur),
      );
    });

    testWidgets('HA3 — plusieurs auras côte à côte restent lisibles à '
        'différentes tailles, sans débordement', (WidgetTester tester) async {
      for (final double taille in <double>[22, 34, 48]) {
        await tester.pumpWidget(_envelopper(
          Wrap(
            spacing: 4,
            children: <Widget>[
              for (final String n in <String>['7', '11', '4'])
                PastilleNumeroAura(
                  numero: n,
                  aura: n == '11' ? Aura.rouge : Aura.jaune,
                  taille: taille,
                ),
            ],
          ),
        ));
        //   Aucune exception de layout : un halo qui déborderait produirait
        //   un « RenderFlex overflowed ».
        expect(tester.takeException(), isNull,
            reason: '★ §17 : aucun débordement à la taille $taille');
        expect(find.text('11'), findsOneWidget);
      }
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  //  §4 / §17 · LES DEUX LIGNES
  // ══════════════════════════════════════════════════════════════════════
  group('É8 §4/§17 — affichage des deux lignes', () {
    testWidgets('DL1 — la ligne 1 n\'affiche AUCUNE aura, la ligne 2 les '
        'affiche (§17)', (WidgetTester tester) async {
      final ProjectionPronostics proj = _projectionAvecAuras();

      await tester.pumpWidget(_envelopper(
        DoublePronosticView(projection: proj, cleIdentite: 'ci_test'),
      ));

      expect(find.text('Pronostic IA'), findsOneWidget);
      expect(find.text('Pronostic IA + PMU'), findsOneWidget);

      //   Les libellés d'aura n'apparaissent QUE sous la ligne 2 : il y a
      //   exactement une « Amélioration » et une « Dégradation ».
      expect(find.text('Amélioration'), findsOneWidget);
      expect(find.text('Dégradation'), findsOneWidget);
    });

    testWidgets('DL2 — un pronostic VERROUILLÉ est annoncé comme tel', (
      WidgetTester tester,
    ) async {
      final ProjectionPronostics libre = _projectionAvecAuras();
      await tester.pumpWidget(_envelopper(
        DoublePronosticView(projection: libre, cleIdentite: 'ci_test'),
      ));
      expect(
        find.text('Pronostic IA + PMU susceptible d\'évoluer jusqu\'à T−10'),
        findsOneWidget,
      );

      final ProjectionPronostics verrouille = ProjectionPronostics(
        ligneInitiale: libre.ligneInitiale,
        lignePmu: libre.lignePmu,
        mouvements: libre.mouvements,
        situation: libre.situation,
        instantReferenceB: libre.instantReferenceB,
        verrouille: true,
        avertissements: libre.avertissements,
        etatReference: libre.etatReference,
      );

      await tester.pumpWidget(_envelopper(
        DoublePronosticView(projection: verrouille, cleIdentite: 'ci_test'),
      ));
      expect(
        find.text('Pronostic IA + PMU verrouillé à T−10'),
        findsOneWidget,
        reason: '★ §22 : le verrouillage est PUBLIÉ à l\'écran',
      );
    });

    testWidgets('DL3 — deux pronostics identiques sont annoncés comme un '
        'résultat normal, jamais masqués', (WidgetTester tester) async {
      final List<PartantPronostic> ligne = <PartantPronostic>[
        _p('1', 1),
        _p('2', 2),
        _p('3', 3),
      ];
      final ProjectionPronostics identique = ProjectionPronostics(
        ligneInitiale: LignePronostic(
          entete: 'Pronostic IA',
          classementComplet: ligne,
          selection: ligne,
          instant: DateTime.utc(2026, 12, 9, 12),
        ),
        lignePmu: LignePronostic(
          entete: 'Pronostic IA + PMU',
          classementComplet: ligne,
          selection: ligne,
          instant: DateTime.utc(2026, 12, 9, 12),
        ),
        mouvements: const <MouvementSelection>[],
        situation: SituationComparaison.analyseSansEvolution,
        instantReferenceB: DateTime.utc(2026, 12, 9, 12),
        verrouille: false,
        avertissements: const <String>[],
        etatReference: EtatReferenceInitiale.disponible,
      );

      await tester.pumpWidget(_envelopper(
        DoublePronosticView(projection: identique, cleIdentite: 'ci_test'),
      ));

      expect(identique.identique, isTrue);
      expect(
        find.text('Aucune évolution : les deux pronostics sont identiques.'),
        findsOneWidget,
        reason: '★ précision fondamentale : l\'égalité est un résultat NORMAL, '
            'annoncé comme tel — aucune différence n\'est forcée',
      );
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  //  §18 / §19 · LA FENÊTRE EXPLICATIVE
  // ══════════════════════════════════════════════════════════════════════
  group('É8 §18/§19 — fenêtre explicative', () {
    testWidgets('FE1 — la croix de fermeture est ROUGE et en HAUT À DROITE, '
        'et elle ferme effectivement la fenêtre', (WidgetTester tester) async {
      await tester.pumpWidget(_envelopper(
        Builder(
          builder: (BuildContext ctx) => ElevatedButton(
            onPressed: () => showDialog<void>(
              context: ctx,
              builder: (_) => FenetreExplicationAura(
                explication: _explicationSuccessive(),
                titreCourse: 'R6 C3 — 09/12/2026',
              ),
            ),
            child: const Text('ouvrir'),
          ),
        ),
      ));

      await tester.tap(find.text('ouvrir'));
      await tester.pumpAndSettle();

      expect(find.byType(FenetreExplicationAura), findsOneWidget,
          reason: '★ §28 : la fenêtre s\'ouvre');

      // ── La croix : icône `close`, couleur rouge ────────────────────────
      final IconButton fermer = tester.widget<IconButton>(
        find.ancestor(
          of: find.byIcon(Icons.close),
          matching: find.byType(IconButton),
        ),
      );
      expect(fermer.tooltip, 'Fermer');
      expect(fermer.color, const Color(0xFFD32F2F),
          reason: '★ §18 : « Une croix ROUGE de fermeture »');

      // ── Position : la croix est à DROITE du titre ──────────────────────
      final Rect croix = tester.getRect(find.byIcon(Icons.close));
      final Rect titre = tester.getRect(find.textContaining('Cheval n°'));
      expect(croix.left, greaterThan(titre.right),
          reason: '★ §18 : la croix est en HAUT À DROITE');
      expect(croix.center.dy, lessThan(tester.getRect(
        find.byType(FenetreExplicationAura),
      ).center.dy),
          reason: '★ §18 : la croix est dans la partie HAUTE de la fenêtre');

      // ── Fermeture effective ────────────────────────────────────────────
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(find.byType(FenetreExplicationAura), findsNothing,
          reason: '★ §28 : la croix FERME la fenêtre');
    });

    testWidgets('FE2 — le corps est VERTICALEMENT DÉFILANT', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(_envelopper(
        Builder(
          builder: (BuildContext ctx) => ElevatedButton(
            onPressed: () => showDialog<void>(
              context: ctx,
              builder: (_) => FenetreExplicationAura(
                explication: _explicationSuccessive(),
              ),
            ),
            child: const Text('ouvrir'),
          ),
        ),
      ));
      await tester.tap(find.text('ouvrir'));
      await tester.pumpAndSettle();

      //   Le `SingleChildScrollView` est le mécanisme de défilement : il doit
      //   être présent ET orienté verticalement (défaut = vertical).
      final Finder scroll = find.descendant(
        of: find.byType(FenetreExplicationAura),
        matching: find.byType(SingleChildScrollView),
      );
      expect(scroll, findsOneWidget,
          reason: '★ §18 : « Un défilement vertical »');
      expect(
        tester.widget<SingleChildScrollView>(scroll).scrollDirection,
        Axis.vertical,
      );
    });

    testWidgets('FE3 — la fenêtre affiche les scores, les rangs, les HEURES '
        'RÉELLES et les justifications (§19)', (WidgetTester tester) async {
      await tester.pumpWidget(_envelopper(
        FenetreExplicationAura(
          explication: _explicationSuccessive(),
          titreCourse: 'R6 C3 — 09/12/2026',
        ),
      ));
      await tester.pumpAndSettle();

      // ── Identité de la course ──────────────────────────────────────────
      expect(find.text('R6 C3 — 09/12/2026'), findsOneWidget);

      // ── Numéro, rangs initiaux et actuels ──────────────────────────────
      //
      //  ★ É8 (raccordement nominatif) : le titre porte désormais le NUMÉRO ET
      //    LE NOM dès qu'une composition authentique est disponible. Ce test
      //    monte la fenêtre SANS composition : il vérifie donc le contrat
      //    « nom indisponible », littéral et non ambigu. La présence effective
      //    d'un nom conservé est prouvée séparément par
      //    `l3_e8_conservation_nominative_test.dart` (cas ⑧), qui relit une
      //    composition réellement écrite en base.
      expect(find.text('Cheval n° 13 — Nom indisponible'), findsOneWidget,
          reason: '★ §19 : numéro affiché, et AUCUN nom inventé faute de '
              'composition conservée');
      expect(find.text('Rang IA initial'), findsOneWidget);
      expect(find.text('Rang IA + PMU'), findsOneWidget);
      expect(find.text('12'), findsOneWidget,
          reason: '★ §19 : le RANG INITIAL RÉEL parmi tous les partants');
      expect(find.text('2'), findsOneWidget);

      // ── Scores EXACTS, à quatre décimales ──────────────────────────────
      //   Les couples « libellé : valeur » sont des RichText (TextSpan) : on
      //   lit donc le texte effectivement rendu, pas un widget Text.
      String texteRendu() {
        final StringBuffer b = StringBuffer();
        for (final RichText r in tester.widgetList<RichText>(
          find.descendant(
            of: find.byType(FenetreExplicationAura),
            matching: find.byType(RichText),
          ),
        )) {
          b.write(r.text.toPlainText());
          b.write('\n');
        }
        return b.toString();
      }

      final String rendu = texteRendu();
      expect(rendu, contains('1.4500'),
          reason: '★ §19 : anciennes et nouvelles valeurs, sans arrondi inventé');
      expect(rendu, contains('1.5750'));
      expect(rendu, contains('1.2000'));
      expect(rendu, contains('0.3750'),
          reason: '★ §19 : l\'ajustement PROPRE est publié — c\'est lui qui '
              'démontre la causalité');

      // ── Dates et heures RÉELLES des trois changements ──────────────────
      //   Les instants sont UTC+0 dans le jeu de test ; l'affichage passe en
      //   heure locale. On vérifie donc la présence du format complet, et le
      //   nombre d'horodatages, plutôt qu'une heure fixe qui dépendrait du
      //   fuseau de la machine de test.
      expect(find.textContaining('09/12/2026 à '), findsNWidgets(3),
          reason: '★ §19 : « Les dates et heures RÉELLES des changements »');

      // ── Justifications DÉMONTRÉES, et pas seulement « amélioration » ───
      expect(find.textContaining('Amélioration individuelle démontrée'),
          findsWidgets);
      expect(find.textContaining('Dégradation individuelle démontrée'),
          findsWidgets);

      // ── Transitions SUCCESSIVES : les trois sont présentes ────────────
      expect(find.text('#1'), findsOneWidget);
      expect(find.text('#2'), findsOneWidget);
      expect(find.text('#3'), findsOneWidget);
      expect(find.textContaining('3 évolutions successives'), findsOneWidget,
          reason: '★ §16/§19 : l\'historique complet est consultable');

      // ── État du verrouillage ───────────────────────────────────────────
      expect(find.textContaining('verrouillé à T−10'), findsOneWidget,
          reason: '★ §19 : « L\'état actuel du verrouillage »');

      // ── Traçabilité annoncée ───────────────────────────────────────────
      expect(find.textContaining('c56_actualisation'), findsOneWidget);
    });

    testWidgets('FE4 — une transition au sens contradictoire est expliquée '
        'sans couleur d\'aura', (WidgetTester tester) async {
      final ExplicationCheval e = ExplicationCheval(
        cleIdentite: 'ci_test',
        numero: '7',
        rangInitial: 3,
        verrouille: false,
        transitions: <TransitionAffichee>[
          TransitionAffichee(
            instant: DateTime.utc(2026, 12, 9, 12, 10),
            rang: 6,
            scoreNormalise: 0.42,
            scoreBrutT0: 1.0,
            scoreBrutT: 1.1,
            differentielPropre: 0.1,
            motif: MotifAura.sensContradictoire,
          ),
        ],
      );

      await tester.pumpWidget(_envelopper(
        FenetreExplicationAura(explication: e),
      ));
      await tester.pumpAndSettle();

      //   Aucun libellé de couleur n'est affiché puisqu'aucune aura n'est
      //   attribuée ; le motif nommé explique pourquoi.
      expect(find.text('Amélioration'), findsNothing);
      expect(find.text('Dégradation'), findsNothing);
      expect(find.textContaining('sens contraires'), findsWidgets,
          reason: '★ §19 : pas de couleur sans justification démontrée — le '
              'motif est expliqué dans l\'encadré ET dans la transition');
    });

    testWidgets('FE5 — l\'absence de transition est expliquée par la SITUATION '
        'exacte, jamais confondue avec une évolution (§2.5)', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(_envelopper(
        const FenetreExplicationAura(
          explication: null,
          situation: SituationComparaison.sansDonneesPmu,
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.textContaining('Aucune donnée PMU n\'a été acquise'),
          findsOneWidget);

      await tester.pumpWidget(_envelopper(
        const FenetreExplicationAura(
          explication: null,
          situation: SituationComparaison.analyseSansEvolution,
        ),
      ));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('L\'analyse PMU a été réalisée'),
        findsOneWidget,
        reason: '★ §2.5 : « l\'analyse a eu lieu et n\'a rien changé » n\'est '
            'PAS « aucune donnée PMU »',
      );
    });

    testWidgets('FE6 — un instant illisible est DIT illisible, jamais remplacé '
        'par l\'heure courante', (WidgetTester tester) async {
      final ExplicationCheval e = ExplicationCheval(
        cleIdentite: 'ci_test',
        numero: '5',
        rangInitial: 5,
        verrouille: false,
        transitions: const <TransitionAffichee>[
          TransitionAffichee(
            instant: null, // ← instant NON conservé
            rang: 4,
            scoreNormalise: 0.5,
            scoreBrutT0: 1.0,
            scoreBrutT: 1.2,
            differentielPropre: 0.2,
            motif: MotifAura.ameliorationIndividuelleDemontree,
          ),
        ],
      );

      await tester.pumpWidget(_envelopper(
        FenetreExplicationAura(explication: e),
      ));
      await tester.pumpAndSettle();

      expect(find.text('heure non conservée'), findsOneWidget,
          reason: '★ §19/§20 : une heure absente n\'est pas inventée');
    });
  });
}
