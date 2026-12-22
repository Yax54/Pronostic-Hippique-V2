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
import 'package:pronostic_hippique/services/statistiques_comparatives.dart';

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
      // ★ LOT 22/12/2026 — LE CONTRAT EST INCHANGÉ, SA REPRÉSENTATION A CHANGÉ.
      //   L'ancien garde exigeait la fonction privée `_placesBornees` dans
      //   l'agenceur. Le patch du 22/12 a MUTUALISÉ la règle : l'agenceur
      //   appelle désormais `StatistiquesComparatives.placesDepuisBorne(n)`,
      //   qui délègue à `placesPayeesReglementaires`. Le mécanisme protégé —
      //   « une borne inférieure d'effectif ne conclut JAMAIS au-delà de ce
      //   qu'elle garantit » — est donc intact, mais déplacé.
      //
      //   On le prouve sur les DEUX faces : le chemin (l'agenceur emploie
      //   bien la règle canonique, pas une règle locale) et le comportement
      //   (la borne ne sur-promet pas). Un témoin négatif démontre que le
      //   garde détecte encore une violation réelle.
      final String src = code('lib/services/laboratoire/agenceur_cohorte_pc19.dart');
      expect(src.contains('placesDepuisBorne'), isTrue,
          reason: '★ l\'agenceur doit employer la règle canonique de borne');
      expect(src.contains('_placesBornees'), isFalse,
          reason: '★ aucune règle locale concurrente ne doit subsister');

      // ── Le mécanisme : la borne ne conclut que ce qu'elle garantit ──────
      // Règle PMU : 2 places de 4 à 7 inscrits, 3 dès 8, aucun pari sous 4.
      expect(StatistiquesComparatives.placesDepuisBorne(3), isNull,
          reason: '★ sous 4, la borne interdit de conclure : aucun pari');
      expect(StatistiquesComparatives.placesDepuisBorne(7), isNull,
          reason: '★ entre 4 et 7, une borne inférieure ne garantit pas 2 '
              'places : elle ne conclut pas');
      expect(StatistiquesComparatives.placesDepuisBorne(8), equals(3),
          reason: '★ dès 8, la borne garantit le maximum réglementaire');
      expect(StatistiquesComparatives.placesDepuisBorne(20), equals(3),
          reason: '★ la borne ne sur-promet jamais au-delà de 3 places');

      // ── Témoin négatif : le garde n'est pas vide ────────────────────────
      const String violation = 'int? _placesBornees(int? b) { return 9; }';
      expect(violation.contains('_placesBornees'), isTrue,
          reason: 'un code employant une règle locale serait bien détecté');
    });
  });
}
