// ═══════════════════════════════════════════════════════════════════════════
//  PC-19 — PREUVES DU RACCORDEMENT EFFECTIF DES CONSOMMATEURS
//
//  La matrice était développée et testée ; ce harnais prouve qu'elle est
//  désormais ATTEIGNABLE depuis les outils, et qu'aucun raccordement n'est
//  resté « disponible mais non branché ».
//
//  ⚠️ Preuve statique : les commentaires sont retirés avant tout contrôle,
//     sinon un commentaire de raccordement déclencherait son propre test —
//     erreur déjà commise dans ce dépôt, et corrigée ici par principe.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String code(String chemin) => File(chemin)
    .readAsStringSync()
    .split('\n')
    .where((String l) => !l.trimLeft().startsWith('//'))
    .join('\n');

void main() {
  group('A. Backtesting — consommateur raccordé', () {
    test('A1 — le service IMPORTE l\'agenceur et LIT la cohorte', () {
      final String src = code('lib/services/backtesting_service.dart');
      expect(src.contains('laboratoire/agenceur_cohorte_pc19.dart'), isTrue,
          reason: 'sans import, aucun raccordement');
      expect(src.contains('lireCohorteTroisModes'), isTrue,
          reason: 'importer sans lire ne raccorde rien');
      expect(src.contains('matriceTroisModes: matrice'), isTrue,
          reason: 'la matrice doit être PORTÉE par le résultat');
    });

    test('A2 — le résultat du backtesting porte le champ', () {
      final String src = code('lib/services/backtesting_service.dart');
      expect(src.contains('final CohorteTroisModes? matriceTroisModes;'), isTrue);
    });

    test('A3 — la matrice n\'altère AUCUN champ financier', () {
      final String src = code('lib/services/backtesting_service.dart');
      // Les agrégats financiers doivent toujours venir du moteur officiel.
      for (final String garde in <String>[
        'FinanceSimulateurOfficiel.simulerPari',
        'FinanceSimulateurOfficiel.simulerGagnantPlace',
        'final gainNet = gainCumule;',
      ]) {
        expect(src.contains(garde), isTrue, reason: garde);
      }
      // Et la matrice ne doit jamais être utilisée dans un calcul d'argent.
      expect(src.contains('matriceTroisModes!.courses.length * mise'), isFalse);
      expect(src.contains('gainNet += matrice'), isFalse);
    });

    test('A4 — l\'onglet backtesting AFFICHE la matrice', () {
      final String src = code('lib/widgets/ia/ia_tab_backtesting.dart');
      expect(src.contains('panneau_matrice_trois_modes.dart'), isTrue);
      expect(src.contains('PanneauMatriceTroisModes('), isTrue,
          reason: 'un panneau importé mais non monté resterait invisible');
      expect(src.contains('r.matriceTroisModes!'), isTrue);
    });

    // ★ BLOC 2 / §5.4 — SECOND CONSOMMATEUR DE `lancer()`, AJOUTÉ À LA GARDE.
    //
    //   `profile_progression_tab.dart` appelle le MÊME `lancer()` et recevait
    //   donc la MÊME matrice PC-19. Il la jetait silencieusement : l'écran de
    //   progression ne présentait aucune comparaison des trois modes sur une
    //   exécution sur deux, sans qu'aucun message ne le signale.
    //
    //   ⚠️ Cette assertion vient EN PLUS de A4 : elle ne remplace ni
    //      n'affaiblit aucune assertion existante.
    test('A5 — l\'onglet Progression du profil AFFICHE la même matrice', () {
      final String src = code('lib/widgets/profile/profile_progression_tab.dart');
      expect(src.contains('panneau_matrice_trois_modes.dart'), isTrue,
          reason: 'la matrice produite pour cet écran était jetée');
      expect(src.contains('PanneauMatriceTroisModes('), isTrue,
          reason: 'un panneau importé mais non monté resterait invisible');
      expect(src.contains('r.matriceTroisModes!'), isTrue);
      expect(src.contains('matriceTroisModes != null'), isTrue,
          reason: 'aucun écran vide ambigu quand la base n\'est pas ouverte');
    });
  });

  group('B. Le panneau agrège la COHORTE, pas un exemplaire', () {
    test('B1 — il utilise les compteurs de la cohorte', () {
      final String src = code('lib/widgets/ia/panneau_matrice_trois_modes.dart');
      expect(src.contains('compteCases'), isTrue);
      expect(src.contains('compteEvaluees'), isTrue);
      expect(src.contains('moyennePayesDansTop3'), isTrue);
      // ⚠️ Régression évitée : afficher `courses.first` ne mesure rien.
      expect(src.contains('courses.first'), isFalse,
          reason: 'une seule course ne représente pas la cohorte');
    });

    test('B2 — « pas de donnée » n\'est jamais rendu comme « 0 payé »', () {
      final String src = code('lib/widgets/ia/panneau_matrice_trois_modes.dart');
      expect(src.contains('nbEval > 0 && moy != null'), isTrue,
          reason: 'sans cette garde, une moyenne nulle serait affichée à tort');
    });

    test('B3 — l\'incompatibilité de nature est nommée dans l\'affichage', () {
      final String src = code('lib/widgets/ia/panneau_matrice_trois_modes.dart');
      expect(src.contains("'n/a'"), isTrue);
      expect(src.contains('kMotifModeNonApplicable'), isTrue);
      expect(src.contains('kMotifResultatRequis'), isTrue);
    });
  });

  group('C. L\'agenceur reste une source unique et lecture seule', () {
    test('C1 — il passe par le service EXISTANT des quatre références', () {
      final String src = code('lib/services/laboratoire/agenceur_cohorte_pc19.dart');
      expect(src.contains('lireQuatreReferences'), isTrue,
          reason: 'réimplémenter la règle temporelle créerait 2 conventions');
      expect(src.contains('construireMatriceTroisModes'), isTrue);
    });

    test('C2 — aucune écriture, aucune horloge, aucun apprentissage', () {
      final String src = code('lib/services/laboratoire/agenceur_cohorte_pc19.dart');
      for (final String interdit in <String>[
        'INSERT INTO',
        'UPDATE ',
        'DELETE FROM',
        'DateTime.now',
        'IaMemoryService',
        'SharedPreferences',
      ]) {
        expect(src.contains(interdit), isFalse, reason: interdit);
      }
    });

    test('C3 — l\'effectif conservé ne sert que de BORNE INFÉRIEURE', () {
      final String src = code('lib/services/laboratoire/agenceur_cohorte_pc19.dart');
      expect(src.contains('_placesBornees'), isTrue);
      // Sous 4, on ne conclut pas : pas de pari.
      expect(src.contains('return null;'), isTrue);
    });
  });
}
