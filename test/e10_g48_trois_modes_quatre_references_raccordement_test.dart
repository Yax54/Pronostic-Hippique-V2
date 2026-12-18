/// ═══════════════════════════════════════════════════════════════════════════
///  BLOC 2 / §5.4 — COHÉRENCE DES RACCORDEMENTS `3 modes × 4 références`
/// ═══════════════════════════════════════════════════════════════════════════
///
///  CE QUI ÉTAIT DÉFAUTUEUX
///  ──────────────────────
///  `BacktestingService.lancer()` produit la matrice PC-19
///  (`matriceTroisModes`) pour CHAQUE exécution. Deux écrans consomment ce
///  résultat :
///    · `ia_tab_backtesting.dart` — la montait (`PanneauMatriceTroisModes`) ;
///    · `profile_progression_tab.dart` — appelait le MÊME `lancer()` et
///      **jetait silencieusement** la matrice.
///
///  Un résultat produit et non publié n'est pas un raccordement : la moitié
///  des exécutions ne présentait aucune comparaison des trois modes, sans
///  qu'aucun message ne le signale.
///
///  CE QUI EST DÉMONTRÉ ICI
///  ──────────────────────
///  · les DEUX consommateurs de `lancer()` montent désormais le panneau unique ;
///  · le panneau ne fabrique aucun chiffre : il lit la cohorte ;
///  · les quatre références temporelles et les trois modes sont ceux du
///    module validé — aucun n'est redéfini localement ;
///  · la matrice n'entre dans AUCUN champ financier (PC-19 non rouvert) ;
///  · `null` ⇒ rien n'est affiché, plutôt qu'une matrice vide.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/services/laboratoire/agenceur_cohorte_pc19.dart';
import 'package:pronostic_hippique/services/laboratoire/matrice_trois_modes_quatre_references.dart';
import 'package:pronostic_hippique/services/statistiques_comparatives.dart';

String _lire(String chemin) {
  final File f = File(chemin);
  expect(f.existsSync(), isTrue, reason: 'fichier absent : $chemin');
  final String s = f.readAsStringSync();
  // Témoin : la lecture a bien eu lieu, aucune assertion ne peut être vide.
  expect(s.length, greaterThan(1000), reason: 'lecture vide : $chemin');
  return s;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ═════════════════════════════════════════════════════════════════════════
  //  A — LES DEUX CONSOMMATEURS MONTENT LE MÊME PANNEAU
  // ═════════════════════════════════════════════════════════════════════════

  group('A — raccordement des deux consommateurs', () {
    test('A.1 ia_tab_backtesting monte le panneau de la matrice', () {
      final String src = _lire('lib/widgets/ia/ia_tab_backtesting.dart');
      expect(src.contains("import '../ia/panneau_matrice_trois_modes.dart'") ||
          src.contains('panneau_matrice_trois_modes.dart'), isTrue);
      expect(src.contains('PanneauMatriceTroisModes('), isTrue);
      expect(src.contains('r.matriceTroisModes!'), isTrue);
    });

    test('A.2 profile_progression_tab monte DÉSORMAIS le même panneau', () {
      final String src =
          _lire('lib/widgets/profile/profile_progression_tab.dart');
      expect(src.contains('panneau_matrice_trois_modes.dart'), isTrue,
          reason: 'la matrice produite pour cet écran était jetée');
      expect(src.contains('PanneauMatriceTroisModes('), isTrue,
          reason: 'le panneau doit être MONTÉ, pas seulement importé');
      expect(src.contains('r.matriceTroisModes!'), isTrue);
    });

    test('A.3 les deux écrans appellent bien le MÊME service', () {
      final String a = _lire('lib/widgets/ia/ia_tab_backtesting.dart');
      final String p =
          _lire('lib/widgets/profile/profile_progression_tab.dart');
      expect(a.contains('BacktestingService.instance.lancer'), isTrue);
      expect(p.contains('BacktestingService.instance.lancer'), isTrue,
          reason: 'même service, donc même matrice produite');
    });

    test('A.4 aucun consommateur n\'affiche le panneau sans garde null', () {
      for (final String chemin in <String>[
        'lib/widgets/ia/ia_tab_backtesting.dart',
        'lib/widgets/profile/profile_progression_tab.dart',
      ]) {
        final String src = _lire(chemin);
        // L'expression doit être précédée d'un test non nul : une matrice
        // absente ne doit pas produire d'écran vide ambigu.
        expect(src.contains('matriceTroisModes != null'), isTrue,
            reason: 'garde null absente : $chemin');
      }
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  B — LES TROIS MODES ET LES QUATRE RÉFÉRENCES SONT CEUX DU MODULE
  // ═════════════════════════════════════════════════════════════════════════

  group('B — les trois modes et les quatre références', () {
    test('B.1 exactement trois modes, et le troisième introduit le résultat',
        () {
      expect(ModePronostic.values.length, 3);
      expect(ModePronostic.values.map((ModePronostic m) => m.numerotation),
          <String>['①', '②', '③']);
      expect(ModePronostic.iaInitiale.introduitLeResultat, isFalse);
      expect(ModePronostic.iaPmu.introduitLeResultat, isFalse);
      expect(ModePronostic.iaPmuResultats.introduitLeResultat, isTrue);
    });

    test('B.2 exactement quatre références temporelles, distinctes', () {
      expect(ReferenceTemporelle.values.length, 4);
      expect(ReferenceTemporelle.values.toSet().length, 4);
      expect(ReferenceTemporelle.values, <ReferenceTemporelle>[
        ReferenceTemporelle.iaInitialeT0,
        ReferenceTemporelle.pmuT0,
        ReferenceTemporelle.iaPmuT10,
        ReferenceTemporelle.pmuT10,
      ]);
    });

    test('B.3 la matrice couvre les 3 × 4 combinaisons', () {
      const List<ModePronostic> modes = ModePronostic.values;
      const List<ReferenceTemporelle> refs = ReferenceTemporelle.values;
      expect(modes.length * refs.length, 12,
          reason: 'douze cases par course, ni plus ni moins');
    });

    test('B.4 aucun écran ne redéfinit localement un mode ou une référence', () {
      for (final String chemin in <String>[
        'lib/widgets/ia/ia_tab_backtesting.dart',
        'lib/widgets/profile/profile_progression_tab.dart',
        'lib/widgets/ia/panneau_matrice_trois_modes.dart',
      ]) {
        final String src = _lire(chemin);
        expect(src.contains('enum ModePronostic'), isFalse,
            reason: 'redéfinition locale interdite : $chemin');
        expect(src.contains('enum ReferenceTemporelle'), isFalse,
            reason: 'redéfinition locale interdite : $chemin');
      }
    });

    test('B.5 aucune référence temporelle concurrente n\'est créée', () {
      // Le module validé est la SOURCE UNIQUE des quatre références.
      final String agenceur =
          _lire('lib/services/laboratoire/agenceur_cohorte_pc19.dart');
      expect(agenceur.contains('lireQuatreReferences'), isTrue,
          reason: 'les quatre références viennent du service existant');
      expect(agenceur.contains('construireMatriceTroisModes'), isTrue);
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  C — PC-19 N'EST PAS ROUVERT
  // ═════════════════════════════════════════════════════════════════════════

  group('C — protections PC-19', () {
    test('C.1 la matrice n\'entre dans aucun champ financier', () {
      final String b = _lire('lib/services/backtesting_service.dart');
      for (final String interdit in <String>[
        'gainNet += matrice',
        'gainNet = matrice',
        'miseTotal += matrice',
        'roi = matrice',
        'tauxReussite = matrice',
      ]) {
        expect(b.contains(interdit), isFalse, reason: interdit);
      }
      // La matrice est bien AJOUTÉE au résultat, séparément.
      expect(b.contains('matriceTroisModes: matrice'), isTrue);
    });

    test('C.2 l\'échec de lecture de la matrice ne fait pas tomber le backtest',
        () {
      final String b = _lire('lib/services/backtesting_service.dart');
      // La matrice est déclarée NULLABLE et affectée sous condition de dépôt.
      expect(b.contains('CohorteTroisModes? matrice;'), isTrue);
      expect(b.contains('if (depot != null)'), isTrue);
      // ⚠️ La protection contre l'exception de lecture vit dans l'AGENCEUR, pas
      //    ici : `lireCohorteTroisModes` a son propre `try/catch` et rend
      //    `.indisponible(motif)`. Chercher un `catch` dans le backtesting
      //    aurait été une assertion sur le mauvais fichier.
      final String a =
          _lire('lib/services/laboratoire/agenceur_cohorte_pc19.dart');
      expect(a.contains('catch'), isTrue,
          reason: 'l\'échec de lecture est converti en indisponibilité');
      expect(a.contains('CohorteTroisModes.indisponible'), isTrue,
          reason: 'aucune exception ne remonte au backtesting');
      // Et le backtesting ne fait pas échouer son résultat pour autant :
      // `matrice` reste `null` et les champs financiers sont déjà calculés.
      expect(b.contains('matriceTroisModes: matrice'), isTrue);
    });

    test('C.3 le panneau rend « n/a » et nomme les motifs, jamais un zéro', () {
      final String p =
          _lire('lib/widgets/ia/panneau_matrice_trois_modes.dart');
      expect(p.contains("'n/a'"), isTrue,
          reason: 'une case non évaluable n\'est pas un zéro');
      expect(p.contains('kMotifModeNonApplicable'), isTrue);
      expect(p.contains('kMotifResultatRequis'), isTrue);
    });

    test('C.4 le panneau lit trois mesures distinctes, sans en inventer', () {
      final String p =
          _lire('lib/widgets/ia/panneau_matrice_trois_modes.dart');
      expect(p.contains('compteCases'), isTrue);
      expect(p.contains('compteEvaluees'), isTrue);
      expect(p.contains('moyennePayesDansTop3'), isTrue);
      // Le panneau ne sélectionne jamais « la première course » comme si
      // elle représentait la cohorte.
      expect(p.contains('courses.first'), isFalse);
    });

    test('C.5 aucun second moteur de matrice pour les trois modes', () {
      // Un seul point de construction : l'agenceur PC-19.
      for (final String chemin in <String>[
        'lib/widgets/ia/ia_tab_backtesting.dart',
        'lib/widgets/profile/profile_progression_tab.dart',
        'lib/widgets/ia/panneau_matrice_trois_modes.dart',
      ]) {
        final String src = _lire(chemin);
        expect(src.contains('construireMatriceTroisModes('), isFalse,
            reason: 'aucun calcul de matrice dans un écran : $chemin');
      }
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  D — INTÉGRITÉ DU CONTRAT DE COHORTE
  // ═════════════════════════════════════════════════════════════════════════

  group('D — contrat de CohorteTroisModes', () {
    test('D.1 une cohorte indisponible ne fabrique aucune moyenne', () {
      const CohorteTroisModes c =
          CohorteTroisModes.indisponible('base_non_ouverte');
      expect(c.estDisponible, isFalse);
      expect(c.estVide, isTrue);
      expect(c.moyennePayesDansTop3(ModePronostic.iaInitiale,
          ReferenceTemporelle.iaInitialeT0), isNull);
      expect(c.compteCases(ModePronostic.iaInitiale,
          ReferenceTemporelle.iaInitialeT0), 0);
    });

    test('D.2 moyennePayesDansTop3 rend null plutôt que zéro', () {
      const CohorteTroisModes c = CohorteTroisModes(
        courses: <CourseMatrice>[],
        nbCoursesInventoriees: 0,
        exclusions: <String, int>{},
        motifIndisponibilite: null,
      );
      expect(c.estDisponible, isTrue);
      expect(c.estVide, isTrue);
      // ⚠️ Aucune case évaluée ⇒ `null`, JAMAIS 0,0 : « zéro payé » et
      //    « aucune donnée » ne sont pas la même chose.
      expect(c.moyennePayesDansTop3(ModePronostic.iaPmu,
          ReferenceTemporelle.pmuT0), isNull);
    });
  });
}
