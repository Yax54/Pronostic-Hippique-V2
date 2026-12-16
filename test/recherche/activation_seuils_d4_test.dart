// ═══════════════════════════════════════════════════════════════════════════
//  §4 — HARNAIS DE L'ÉTAT D'ACTIVATION DES SEPT SEUILS D4
//
//  Ce que ce fichier mesure :
//    · l'état d'activation est DÉRIVÉ des composantes, jamais posé ;
//    · chaque composante bloquée porte un motif ET la donnée qui manque ;
//    · une composante satisfaite ne cite AUCUNE donnée manquante ;
//    · les mesures d'évaluation sont celles du journal, pas des valeurs
//      commodes ;
//    · aucun rendement n'est inventé quand le rapport est absent.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/recherche/activation_seuils_d4.dart';
import 'package:pronostic_hippique/services/recherche/seuils_decisionnels_d4.dart';

void main() {
  group('A-1 — l\'état est DÉRIVÉ, jamais posé', () {
    test('A-1.1 — avec les composantes mesurées, l\'état est nonSatisfaite', () {
      expect(etatActivationD4(), EtatActivationD4.nonSatisfaite);
    });

    test('A-1.2 — le drapeau du module s\'accorde avec l\'état mesuré', () {
      // ⚠️ Ce n'est PAS une tautologie : c'est la vérification que le drapeau
      //    de déploiement et l'état documenté disent la MÊME chose. Les faire
      //    diverger produirait un module qui se présente comme inactif tout en
      //    décidant, ou l'inverse.
      final bool actif = kSeuilsD4Actifs;
      final EtatActivationD4 etat = etatActivationD4();
      expect(actif, etat == EtatActivationD4.satisfaite,
          reason: '★ drapeau=$actif mais état mesuré=$etat — '
              '${motifActivationD4()}');
    });

    test('A-1.3 — TOUTES les composantes sont vérifiées, aucune n\'est omise',
        () {
      final List<ComposanteActivationD4> c = composantesActivationD4();
      expect(c.length, 4);
      // Si une composante devenait satisfaite sans que l'état change, le
      // dérivé serait faux : on recalcule ici la conjonction à la main.
      final bool conjonction =
          c.every((ComposanteActivationD4 x) => x.satisfaite);
      expect(etatActivationD4(),
          conjonction
              ? EtatActivationD4.satisfaite
              : EtatActivationD4.nonSatisfaite);
    });
  });

  group('A-2 — chaque blocage est MOTIVÉ et SOURCÉ', () {
    test('A-2.1 — une composante bloquée cite la donnée qui lui manque', () {
      for (final ComposanteActivationD4 c in composantesActivationD4()) {
        expect(c.motif.trim(), isNotEmpty, reason: c.libelle);
        if (!c.satisfaite) {
          expect(c.sourceDonneeManquante, isNotNull,
              reason: '★ une absence non sourcée n\'est pas une preuve : '
                  '${c.libelle}');
        }
      }
    });

    test('A-2.2 — le manque d\'ordre d\'arrivée est nommé, pas approximé', () {
      final ComposanteActivationD4 tierce = composantesActivationD4()
          .firstWhere((ComposanteActivationD4 c) => c.libelle.contains('Tiercé'));
      expect(tierce.satisfaite, isFalse);
      expect(tierce.sourceDonneeManquante, contains('arrivée'));
      expect(tierce.motif, contains('ORDRE'),
          reason: '★ le Tiercé est une condition d\'ordre, pas d\'appartenance');
    });

    test('A-2.3 — le motif global liste les composantes bloquées', () {
      final String m = motifActivationD4();
      expect(m, contains('NON satisfaite'));
      for (final ComposanteActivationD4 c in composantesActivationD4()) {
        if (!c.satisfaite) {
          expect(m, contains(c.libelle), reason: c.libelle);
        }
      }
    });
  });

  group('A-3 — les mesures reproduisent le journal', () {
    test('A-3.1 — seules les mesures d\'ÉVALUATION fondent l\'activation', () {
      expect(kMesuresEvaluationD4, hasLength(3));
      for (final MesureValidationD4 m in kMesuresEvaluationD4) {
        expect(m.bloc, 'evaluation',
            reason: '★ l\'apprentissage ne prouve rien sur des données vues');
      }
    });

    test('A-3.2 — les valeurs sont celles du journal archivé', () {
      // Recoupement avec la preuve : le journal doit exister et porter les
      // mêmes chiffres. Un module qui afficherait des valeurs plus flatteuses
      // que sa propre mesure échouerait ici.
      final File log = File(kSourceValidationD4);
      expect(log.existsSync(), isTrue,
          reason: '★ la preuve doit rester archivée : $kSourceValidationD4');
      final String txt = log.readAsStringSync();
      for (final MesureValidationD4 m in kMesuresEvaluationD4) {
        expect(txt, contains(m.typePari.replaceAll('+Place', '+Place')),
            reason: m.typePari);
        expect(txt, contains(m.reussitePourCent.toStringAsFixed(1)),
            reason: '★ ${m.typePari} : ${m.reussitePourCent} absent du journal');
      }
    });

    test('A-3.3 — un rendement absent n\'est JAMAIS un zéro', () {
      // Couplé Placé n'a produit qu'une décision, sans rapport dans le corpus :
      // le champ doit pouvoir rester nul, et aucun consommateur ne doit lire 0.
      for (final MesureValidationD4 m in kMesuresEvaluationD4) {
        if (m.rendementPourCent != null) {
          expect(m.rendementPourCent! > 0.0, isTrue,
              reason: '★ un rendement nul signalerait une mise sans retour, '
                  'pas une donnée absente');
        }
      }
    });
  });

  group('A-4 — gardes statiques', () {
    test('A-4.1 — le module ne décide de rien et ne lit aucune horloge', () {
      final String src =
          File('lib/services/recherche/activation_seuils_d4.dart')
              .readAsStringSync();
      expect(src.contains('DateTime.now'), isFalse);
      expect(src.contains('cascadeRecommandation'), isFalse);
      expect(src.contains('SeuilsConfianceAdaptatifs'), isFalse);
      // Il ne modifie pas le drapeau : il le lit.
      expect(src.contains('const bool kSeuilsD4Actifs'), isFalse,
          reason: '★ le drapeau reste dans son module, un seul endroit');
    });

    test('A-4.2 — aucun attendu n\'est adouci : les composantes restent false',
        () {
      // Ce garde existe pour qu'un futur « déblocage cosmétique » — passer une
      // composante à true sans mesure — casse immédiatement.
      final int bloquees = composantesActivationD4()
          .where((ComposanteActivationD4 c) => !c.satisfaite)
          .length;
      expect(bloquees, greaterThanOrEqualTo(3),
          reason: '★ $bloquees composante(s) bloquée(s) seulement : '
              'une donnée a-t-elle été fabriquée ?');
    });
  });
}
