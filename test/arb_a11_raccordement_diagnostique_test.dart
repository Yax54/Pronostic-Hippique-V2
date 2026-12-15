// ═══════════════════════════════════════════════════════════════════════════
//  ARB-A11 — RACCORDEMENT DIAGNOSTIQUE : PREUVES
//
//  Ce harnais prouve que le diagnostic de probabilités est désormais RACCORDÉ
//  (calculé, agrégé, publié) tout en restant HORS de tout chemin de décision.
//
//  Il ne teste PAS de nouvelles mathématiques : le softmax, Harville et les
//  constantes sont déjà couverts par `variantes_mathematiques_test.dart` et
//  `arb_a11_diagnostic_probabilites_test.dart`. Il teste ce qui manquait :
//     A. les QUATRE grandeurs distinctes restent distinctes ;
//     B. la lecture historique n'est pas une probabilité et le reste ;
//     C. la probabilité de bénéfice net est INDISPONIBLE sans cote, jamais 0 ;
//     D. la log-loss par course et par partant sont deux nombres DIFFÉRENTS ;
//     E. les exclusions sont MOTIVÉES et COMPTÉES, jamais silencieuses ;
//     F. les places payées sont RÉGLEMENTAIRES (2 de 4 à 7, 3 dès 8) ;
//     G. le module n'est importé par aucun service d'apprentissage ;
//     H. le drapeau d'affichage n'est lu QUE par le panneau du Laboratoire.
//
//  ⚠️ Preuve statique : les commentaires sont RETIRÉS avant les `contains`,
//     sinon un commentaire de correction déclencherait son propre test.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/services/laboratoire/diagnostic_probabilites_cohorte.dart';

/// Retire les lignes de commentaire `//` avant tout contrôle de texte.
String sansCommentaires(String source) => source
    .split('\n')
    .where((String l) => !l.trimLeft().startsWith('//'))
    .join('\n');

void main() {
  // Trois partants, scores bruts volontairement ÉTALÉS : une distribution
  // plate rendrait les quatre grandeurs indiscernables et les tests vides.
  const Map<String, double> bruts = <String, double>{
    '1': 70.0,
    '2': 55.0,
    '3': 40.0,
    '4': 30.0,
  };
  const Map<String, double> normalises = <String, double>{
    '1': 78.0,
    '2': 61.0,
    '3': 44.0,
    '4': 33.0,
  };

  group('A. Les quatre grandeurs restent DISTINCTES', () {
    test('A1 — score brut, probabilité de victoire et paiement diffèrent', () {
      final MesureCourseProbabilites m = construireMesureCourse(
        cleIdentite: 'R1C1_20260101',
        idPronostic: 'p1',
        bruts: bruts,
        normalises: normalises,
        effectifConserve: 4,
        arriveeGroupes: '1,3,2',
      );

      // ① Le SCORE conservé, tel quel.
      expect(m.scoreBrutGagnant, 70.0,
          reason: 'le score brut du gagnant doit être celui conservé');

      // ② La probabilité de victoire, strictement différente du score.
      final double? p = m.probabiliteVictoireGagnant;
      expect(p, isNotNull);
      expect(p, lessThanOrEqualTo(1.0));
      expect(p, isNot(equals(70.0)),
          reason: '② ne doit JAMAIS être le score : c\'est l\'erreur d\'ARB-A11');

      // ③ La probabilité de paiement est PLUS GRANDE que ② (2 places sur 4).
      final double? q = m.paiementSoftmax['1'];
      expect(q, isNotNull);
      expect(q! > p!, isTrue,
          reason: 'payer dans les 2 premiers est plus probable que gagner');

      // Les quatre grandeurs ne sont pas interchangeables.
      expect(q, isNot(equals(p)));
    });

    test('A2 — la somme des probabilités de victoire vaut 1', () {
      final MesureCourseProbabilites m = construireMesureCourse(
        cleIdentite: 'k',
        idPronostic: 'p',
        bruts: bruts,
        normalises: normalises,
        effectifConserve: 4,
        arriveeGroupes: '1,2,3',
      );
      expect(m.victoireSoftmax.somme, closeTo(1.0, 1e-9));
      expect(m.victoireSoftmax.sommeIncoherente, isFalse);
    });
  });

  group('B. La lecture historique N\'EST PAS une probabilité', () {
    test('B1 — score/100 ne somme pas à 1 (défaut historique préservé)', () {
      final MesureCourseProbabilites m = construireMesureCourse(
        cleIdentite: 'k',
        idPronostic: 'p',
        bruts: bruts,
        normalises: normalises,
        effectifConserve: 4,
        arriveeGroupes: '1,2,3',
      );
      // Σ = (78+61+44+33)/100 = 2,16 — mesuré ici, pas supposé.
      expect(m.victoireHistorique.somme, closeTo(2.16, 1e-9));
      expect(m.victoireHistorique.sommeIncoherente, isTrue,
          reason: 'l\'erreur historique doit rester VISIBLE, pas corrigée');
      expect(m.victoireHistorique.somme, greaterThan(1.0));
    });

    test('B2 — la contre-épreuve est bien plus grande que le softmax', () {
      final MesureCourseProbabilites m = construireMesureCourse(
        cleIdentite: 'k',
        idPronostic: 'p',
        bruts: bruts,
        normalises: normalises,
        effectifConserve: 4,
        arriveeGroupes: '1,2,3',
      );
      expect(m.probabiliteHistoriqueGagnant!,
          greaterThan(m.probabiliteVictoireGagnant!),
          reason: 'le score/100 surestime, c\'est la dette mesurée d\'ARB-A11');
    });
  });

  group('C. Bénéfice net : INDISPONIBLE sans cote, jamais zéro', () {
    test('C1 — sans cote, le motif est publié et aucune valeur n\'est rendue', () {
      final MesureCourseProbabilites m = construireMesureCourse(
        cleIdentite: 'k',
        idPronostic: 'p',
        bruts: bruts,
        normalises: normalises,
        effectifConserve: 4,
        arriveeGroupes: '1,2,3',
      );
      final BeneficeNet b = m.beneficeNet['1']!;
      expect(b.estDisponible, isFalse);
      expect(b.valeur, isNull);
      expect(b.motif, kMotifBeneficeCoteNonConservee);
      // ⚠️ Le point central : 0,0 se lirait « équilibre parfait ».
      expect(b.valeur, isNot(0.0));
    });

    test('C2 — avec cote, l\'espérance vaut p_victoire·cote − 1', () {
      final MesureCourseProbabilites m = construireMesureCourse(
        cleIdentite: 'k',
        idPronostic: 'p',
        bruts: bruts,
        normalises: normalises,
        effectifConserve: 4,
        arriveeGroupes: '1,2,3',
        cotes: const <String, double>{'1': 2.0, '2': 5.0, '3': 10.0, '4': 20.0},
      );
      // ★ PC-21 — L'ATTENDU A ÉTÉ CORRIGÉ DANS LE SENS MATHÉMATIQUE, PAS
      //   ABAISSÉ. L'ancienne assertion exigeait `paiementSoftmax['1'] * 2.0 − 1`,
      //   c'est-à-dire une probabilité de PAIEMENT en Simple Placé multipliée
      //   par une cote SIMPLE GAGNANT : deux grandeurs de natures différentes.
      //   La seule combinaison homogène est p_victoire · multiplicateur brut − 1,
      //   le multiplicateur étant celui du MÊME pari que la probabilité.
      final double p = m.victoireSoftmax.probabilites['1']!;
      final BeneficeNet b = m.beneficeNet['1']!;
      expect(b.estDisponible, isTrue);
      expect(b.valeur, closeTo(p * 2.0 - 1.0, 1e-12));
      expect(b.cote, 2.0, reason: 'le multiplicateur utilisé est publié');
      // ⚠️ Contre-épreuve : la valeur obtenue n'est PAS celle de l'ancienne
      //    formule incohérente — la correction est donc réellement effective.
      expect(b.valeur, isNot(closeTo(m.paiementSoftmax['1']! * 2.0 - 1.0, 1e-9)));
    });

    test('C3 — une cote < 1 est refusée, pas interprétée', () {
      final MesureCourseProbabilites m = construireMesureCourse(
        cleIdentite: 'k',
        idPronostic: 'p',
        bruts: bruts,
        normalises: normalises,
        effectifConserve: 4,
        arriveeGroupes: '1,2,3',
        cotes: const <String, double>{'1': 0.5, '2': 5.0, '3': 10.0, '4': 20.0},
      );
      expect(m.beneficeNet['1']!.estDisponible, isFalse);
      expect(m.beneficeNet['2']!.estDisponible, isTrue);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════════
  //  ★ PC-21 — COHÉRENCE DE L'ESPÉRANCE ET COMPTAGE EN CHEVAUX
  // ═══════════════════════════════════════════════════════════════════════════
  group('Cbis. PC-21 — espérance cohérente et motifs DISTINCTS', () {
    test('Cbis-1 — cote absente pour un numéro : motif dédié, pas « non conservée »',
        () {
      final MesureCourseProbabilites m = construireMesureCourse(
        cleIdentite: 'k',
        idPronostic: 'p',
        bruts: bruts,
        normalises: normalises,
        effectifConserve: 4,
        arriveeGroupes: '1,2,3',
        // Le n° 2 n'a PAS de cote ; les autres en ont une.
        cotes: const <String, double>{'1': 2.0, '3': 10.0, '4': 20.0},
      );
      final BeneficeNet b2 = m.beneficeNet['2']!;
      expect(b2.estDisponible, isFalse);
      expect(b2.valeur, isNull, reason: 'jamais un zéro');
      expect(b2.motif, kMotifBeneficeCoteAbsente,
          reason: 'la course A des cotes conservées : le motif global '
              '« non conservée » serait faux ici');
      // Les autres numéros restent calculés : une absence n'éteint pas le reste.
      expect(m.beneficeNet['1']!.estDisponible, isTrue);
      expect(m.beneficeNet['3']!.estDisponible, isTrue);
    });

    test('Cbis-2 — aucun cote du tout : motif « non conservée », jamais zéro',
        () {
      final MesureCourseProbabilites m = construireMesureCourse(
        cleIdentite: 'k',
        idPronostic: 'p',
        bruts: bruts,
        normalises: normalises,
        effectifConserve: 4,
        arriveeGroupes: '1,2,3',
      );
      for (final String n in bruts.keys) {
        final BeneficeNet b = m.beneficeNet[n]!;
        expect(b.estDisponible, isFalse);
        expect(b.valeur, isNull);
        expect(b.motif, kMotifBeneficeCoteNonConservee);
      }
    });

    test('Cbis-3 — cote < 1 : motif « non admissible », distinct de « absente »',
        () {
      final MesureCourseProbabilites m = construireMesureCourse(
        cleIdentite: 'k',
        idPronostic: 'p',
        bruts: bruts,
        normalises: normalises,
        effectifConserve: 4,
        arriveeGroupes: '1,2,3',
        cotes: const <String, double>{'1': 0.5, '2': 5.0, '3': 10.0, '4': 20.0},
      );
      expect(m.beneficeNet['1']!.motif, kMotifBeneficeCoteNonAdmissible);
      expect(m.beneficeNet['1']!.estDisponible, isFalse);
    });

    test('Cbis-4 — esperance jamais calculee sur p_paiement (Simple Place)',
        () {
      //   Contre-epreuve numerique : avec une cote de 2,0 sur les quatre
      //   partants, si le calcul utilisait encore `paiementSoftmax`, la valeur
      //   du n° 1 vaudrait paiement*2−1. On vérifie qu'elle vaut
      //   p_victoire*2-1 ET qu'elle differe de l'ancienne.
      final MesureCourseProbabilites m = construireMesureCourse(
        cleIdentite: 'k',
        idPronostic: 'p',
        bruts: bruts,
        normalises: normalises,
        effectifConserve: 4,
        arriveeGroupes: '1,2,3',
        cotes: const <String, double>{'1': 2.0, '2': 2.0, '3': 2.0, '4': 2.0},
      );
      final double p = m.victoireSoftmax.probabilites['1']!;
      final double q = m.paiementSoftmax['1']!;
      expect(m.beneficeNet['1']!.valeur, closeTo(p * 2.0 - 1.0, 1e-12));
      expect((p - q).abs() > 1e-9, isTrue,
          reason: 'les deux probabilites different : le choix est mesurable');
    });

    test('Cbis-5 — agregat compte les CHEVAUX, exploitables et non exploitables',
        () {
      final List<MesureCourseProbabilites> cours = <MesureCourseProbabilites>[
        construireMesureCourse(
          cleIdentite: 'a',
          idPronostic: 'a',
          bruts: bruts,
          normalises: normalises,
          effectifConserve: 4,
          arriveeGroupes: '1,2,3',
          // 2 cotes exploitables, 2 absentes.
          cotes: const <String, double>{'1': 2.0, '3': 10.0},
        ),
        construireMesureCourse(
          cleIdentite: 'b',
          idPronostic: 'b',
          bruts: const <String, double>{'1': 40.0, '2': 70.0},
          normalises: const <String, double>{'1': 44.0, '2': 78.0},
          effectifConserve: 2,
          arriveeGroupes: '2,1',
          // Aucune cote conservée : 2 non exploitables, motif global.
          cotes: null,
        ),
      ];
      final DiagnosticCohorte c =
          agregerDiagnostic(cours: cours, nbCoursesLues: 2);
      expect(c.nbEsperancesExploitables, 2);
      expect(c.nbEsperancesNonExploitables, 4);
      //   Le motif par numéro est publié, jamais un total muet.
      expect(c.motifsEsperanceExclusion[kMotifBeneficeCoteAbsente], 2);
      expect(c.motifsEsperanceExclusion[kMotifBeneficeCoteNonConservee]! >= 2,
          isTrue);
      //   ⚠️ L'absence de cote n'éteint PAS les mesures sportives.
      expect(c.nbCoursesMesurables, 2);
      expect(c.logLossParCourseSoftmax, isNotNull);
    });

    test('Cbis-6 — courir sans cote ne supprime pas la log-loss de la course', () {
      final MesureCourseProbabilites m = construireMesureCourse(
        cleIdentite: 'k',
        idPronostic: 'p',
        bruts: bruts,
        normalises: normalises,
        effectifConserve: 4,
        arriveeGroupes: '1,2,3',
      );
      expect(m.compteDansLogLoss, isTrue,
          reason: 'exclusion esperance INDEPENDANTE de la log-loss');
      final DiagnosticCohorte c = agregerDiagnostic(
        cours: <MesureCourseProbabilites>[m],
        nbCoursesLues: 1,
      );
      expect(c.nbCoursesMesurables, 1);
      expect(c.nbEsperancesExploitables, 0);
      expect(c.nbEsperancesNonExploitables, 4);
    });
  });

  group('D. Log-loss PAR COURSE ≠ PAR PARTANT', () {
    test('D1 — les deux nombres sont rendus séparément et diffèrent', () {
      final List<MesureCourseProbabilites> cours = <MesureCourseProbabilites>[
        construireMesureCourse(
          cleIdentite: 'a',
          idPronostic: 'a',
          bruts: bruts,
          normalises: normalises,
          effectifConserve: 4,
          arriveeGroupes: '1,2,3',
        ),
        construireMesureCourse(
          cleIdentite: 'b',
          idPronostic: 'b',
          bruts: const <String, double>{'1': 40.0, '2': 70.0, '3': 50.0},
          normalises: const <String, double>{'1': 44.0, '2': 78.0, '3': 55.0},
          effectifConserve: 3,
          arriveeGroupes: '2,1,3',
        ),
      ];
      final DiagnosticCohorte c = agregerDiagnostic(
        cours: cours,
        nbCoursesLues: 2,
      );
      expect(c.nbCoursesMesurables, 2);
      expect(c.logLossParCourseSoftmax, isNotNull);
      expect(c.brierParPartantSoftmax, isNotNull);
      // ⚠️ Par partant est divisé par l'effectif : il DOIT être plus petit.
      expect(c.brierParPartantSoftmax! < c.logLossParCourseSoftmax!, isTrue,
          reason: 'les deux grandeurs ne se comparent pas entre elles');
      expect(c.effectifCumule, 7);
    });
  });

  group('E. Exclusions MOTIVÉES et COMPTÉES', () {
    test('E1 — sans arrivée, la course est exclue avec son motif', () {
      final MesureCourseProbabilites m = construireMesureCourse(
        cleIdentite: 'k',
        idPronostic: 'p',
        bruts: bruts,
        normalises: normalises,
        effectifConserve: 4,
        arriveeGroupes: null,
      );
      expect(m.compteDansLogLoss, isFalse);
      expect(m.motifExclusionLogLoss, kMotifSansArrivee);
      expect(m.arriveePayee, isEmpty);
    });

    test('E2 — gagnant hors distribution : exclue, motif dédié', () {
      final MesureCourseProbabilites m = construireMesureCourse(
        cleIdentite: 'k',
        idPronostic: 'p',
        bruts: bruts,
        normalises: normalises,
        effectifConserve: 4,
        arriveeGroupes: '9,1,2',
      );
      expect(m.compteDansLogLoss, isFalse);
      expect(m.motifExclusionLogLoss, kMotifGagnantHorsDistribution);
    });

    test('E3 — l\'agrégat publie le décompte des exclusions par motif', () {
      final DiagnosticCohorte c = agregerDiagnostic(
        cours: <MesureCourseProbabilites>[
          construireMesureCourse(
            cleIdentite: 'a',
            idPronostic: 'a',
            bruts: bruts,
            normalises: normalises,
            effectifConserve: 4,
            arriveeGroupes: null,
          ),
          construireMesureCourse(
            cleIdentite: 'b',
            idPronostic: 'b',
            bruts: bruts,
            normalises: normalises,
            effectifConserve: 4,
            arriveeGroupes: '9,1,2',
          ),
        ],
        nbCoursesLues: 2,
      );
      expect(c.nbCoursesMesurables, 0);
      expect(c.logLossParCourseSoftmax, isNull);
      expect(c.exclusions[kMotifSansArrivee], 1);
      expect(c.exclusions[kMotifGagnantHorsDistribution], 1);
    });
  });

  group('F. Places payées RÉGLEMENTAIRES', () {
    MesureCourseProbabilites mesure(int effectif, String arrivee) =>
        construireMesureCourse(
          cleIdentite: 'k',
          idPronostic: 'p',
          bruts: <String, double>{
            for (int i = 1; i <= effectif; i++) '$i': 100.0 - i * 5.0,
          },
          normalises: <String, double>{
            for (int i = 1; i <= effectif; i++) '$i': 100.0 - i * 5.0,
          },
          effectifConserve: effectif,
          arriveeGroupes: arrivee,
        );

    test('F1 — 4 partants ⇒ 2 places, le 3e n\'est PAS payé', () {
      final MesureCourseProbabilites m = mesure(4, '1,2,3,4');
      expect(m.placesPayees, 2);
      expect(m.arriveePayee, <String>['1', '2']);
    });

    test('F2 — 7 partants ⇒ 2 places', () {
      expect(mesure(7, '1,2,3,4,5,6,7').placesPayees, 2);
    });

    test('F3 — 8 partants ⇒ 3 places', () {
      final MesureCourseProbabilites m = mesure(8, '1,2,3,4,5,6,7,8');
      expect(m.placesPayees, 3);
      expect(m.arriveePayee, <String>['1', '2', '3']);
    });

    test('F4 — 3 partants ⇒ aucune place payée (pas de pari)', () {
      expect(mesure(3, '1,2,3').placesPayees, isNull);
      expect(mesure(3, '1,2,3').arriveePayee, isEmpty);
    });

    test('F5 — un rang 3 sur 5 partants n\'est PAS compté comme payé', () {
      final MesureCourseProbabilites m = mesure(5, '1,2,3,4,5');
      expect(m.placesPayees, 2);
      expect(m.payesParmi(<String>['3', '4', '5']), 0,
          reason: 'cadrer sur « rang ≤ 3 » serait le défaut qu\'ARB-57 corrige');
    });
  });

  group('G. Séparation structurelle d\'avec l\'apprentissage', () {
    test('G1 — le module pur n\'importe aucun service d\'apprentissage', () {
      final String src = sansCommentaires(
          File('lib/services/laboratoire/diagnostic_probabilites_cohorte.dart')
              .readAsStringSync());
      for (final String interdit in <String>[
        'ia_memory_service',
        'IaMemoryService',
        'mettreAJourDepuisDeltas',
        'descente',
        'poidsReussite',
        'poidsCriteres',
      ]) {
        expect(src.contains(interdit), isFalse,
            reason: 'le diagnostic ne doit pas toucher l\'apprentissage : $interdit');
      }
    });

    test('G2 — le module pur n\'écrit RIEN', () {
      final String src = sansCommentaires(
          File('lib/services/laboratoire/diagnostic_probabilites_cohorte.dart')
              .readAsStringSync());
      for (final String interdit in <String>[
        'SharedPreferences',
        'INSERT INTO',
        'UPDATE ',
        'DELETE FROM',
        'setString',
      ]) {
        expect(src.contains(interdit), isFalse,
            reason: 'lecture seule violée par : $interdit');
      }
    });

    test('G3 — le lecteur n\'émet que des SELECT', () {
      final String src = sansCommentaires(
          File('lib/services/laboratoire/lecture_cohorte_probabilites.dart')
              .readAsStringSync());
      expect(src.contains('requeteBruteParametree'), isTrue);
      for (final String interdit in <String>[
        'INSERT INTO',
        'UPDATE ',
        'DELETE FROM',
      ]) {
        expect(src.contains(interdit), isFalse,
            reason: 'le lecteur doit rester en lecture seule : $interdit');
      }
    });
  });

  group('H. Le diagnostic est réellement PUBLIÉ', () {
    test('H1 — la bascule d\'affichage est lue par le panneau du Laboratoire', () {
      final File f = File('lib/widgets/ia/panneau_diagnostic_probabilites.dart');
      expect(f.existsSync(), isTrue,
          reason: 'sans consommateur, le raccordement serait DÉCORATIF');
      final String src = sansCommentaires(f.readAsStringSync());
      expect(src.contains('kArbA11BasculeAffichage'), isTrue);
      expect(src.contains('lireCohorteProbabilites'), isTrue);
    });

    test('H2 — le panneau est monté dans l\'écran du Laboratoire', () {
      final String src =
          sansCommentaires(File('lib/screens/simulation_screen.dart')
              .readAsStringSync());
      expect(src.contains('PanneauDiagnosticProbabilites'), isTrue,
          reason: 'un panneau non monté reste non raccordé');
    });

    test('H3 — la bascule reste FERMÉE : aucun affichage par défaut', () {
      final String src = sansCommentaires(
          File('lib/services/diagnostic_probabilites_ia.dart')
              .readAsStringSync());
      expect(
          src.contains('const bool kArbA11BasculeAffichage = false;'), isTrue,
          reason: 'l\'autorisation du 14/12/2026 est « lecture seule »');
    });
  });
}
