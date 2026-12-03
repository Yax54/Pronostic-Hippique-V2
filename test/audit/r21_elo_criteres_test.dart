// ══════════════════════════════════════════════════════════════════════════
// R21 §ELO — CRITÈRES DE SURVEILLANCE : PREUVES DES SEUILS ET DES SIX ISSUES.
//
// DISTINCTION DES PREUVES (exigence §12) :
//   ✔ Dart PUR, sans Flutter, sans stockage, sans horloge. Aucune simulation.
//   ✔ Le code testé est le code de production (`surveillance_elo_criteres.dart`).
//   ✘ Ce n'est pas une preuve Kotlin, ni JVM, ni Android réel.
//
// CE QUE CE FICHIER DÉMONTRE :
//   • les trois seuils sont EXACTEMENT ceux du code existant, comparaisons
//     strictes incluses (`>` 60, `>=` 5, `>` 1600) ;
//   • les SIX situations du §4 sont distinguées, sans confusion ;
//   • la liste reflète les données ELO et jamais l'inverse (§11) ;
//   • aucune valeur ELO n'est transformée, arrondie ou corrigée.
// ══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/surveillance_elo_criteres.dart';

EtatEloCheval etat({
  String nom = 'IDEAL DU CHENE',
  String discipline = 'TROT_ATTELE',
  double rating = 1685,
  double prog = 75,
  int nb = 8,
  String idFournisseur = '',
}) =>
    EtatEloCheval(
      nom: nom,
      discipline: discipline,
      rating: rating,
      progressionMois: prog,
      nbCourses: nb,
      idFournisseur: idFournisseur,
    );

void main() {
  // ══════════════════════════════════════════════════════════════════════
  group('S1 · LES TROIS SEUILS SONT CEUX DU CODE EXISTANT', () {
    test('S1-a · valeurs de référence : un cheval type est éligible', () {
      // Doit reproduire `variation > 60 && nbCourses >= 5 && rating > 1600`.
      expect(etat(rating: 1685, prog: 75, nb: 8).estEligible, isTrue);
    });

    test(
        'S1-b · PROGRESSION : 60 est REFUSÉ, 60.0001 est accepté '
        '(comparaison STRICTE)', () {
      expect(etat(prog: 60).estEligible, isFalse,
          reason: 'le code existant écrit `variation > 60`, pas `>=`');
      expect(etat(prog: 60.0001).estEligible, isTrue);
      expect(etat(prog: 59.999).estEligible, isFalse);
    });

    test('S1-c · COURSES : 5 est ACCEPTÉ, 4 est refusé (comparaison >=)', () {
      expect(etat(nb: 5).estEligible, isTrue,
          reason: 'le code existant écrit `nbCourses >= 5`');
      expect(etat(nb: 4).estEligible, isFalse);
      expect(etat(nb: 0).estEligible, isFalse);
    });

    test('S1-d · ELO : 1600 est REFUSÉ, 1600.01 est accepté (strict)', () {
      expect(etat(rating: 1600).estEligible, isFalse,
          reason: 'le code existant écrit `rating > 1600`, pas `>=`');
      expect(etat(rating: 1600.01).estEligible, isTrue);
      expect(etat(rating: 1599.99).estEligible, isFalse);
    });

    test('S1-e · les constantes valent exactement 60 / 5 / 1600', () {
      expect(CriteresProgressionElo.progressionMinimale, 60.0);
      expect(CriteresProgressionElo.coursesMinimales, 5);
      expect(CriteresProgressionElo.eloMinimal, 1600.0);
    });

    test('S1-f · un cheval qui échoue sur UN seul critère n\'est pas éligible',
        () {
      // Les trois combinaisons « deux sur trois ».
      expect(etat(prog: 10, rating: 1900, nb: 20).estEligible, isFalse);
      expect(etat(prog: 90, rating: 1900, nb: 2).estEligible, isFalse);
      expect(etat(prog: 90, rating: 1500, nb: 20).estEligible, isFalse);
    });

    test(
        'S1-g · le motif de refus nomme le PREMIER critère en échec, dans '
        'l\'ordre du code existant', () {
      expect(etat(prog: 10).motifNonEligible, contains('progression'));
      expect(etat(prog: 90, nb: 2).motifNonEligible, contains('nbCourses'));
      expect(etat(prog: 90, nb: 20, rating: 1500).motifNonEligible,
          contains('rating'));
      expect(etat().motifNonEligible, isNull);
    });

    test('S1-h · valeurs non exploitables : jamais éligibles, jamais corrigées',
        () {
      expect(etat(prog: double.nan).estEligible, isFalse);
      expect(etat(rating: double.infinity).estEligible, isFalse);
      expect(etat(prog: -5).estEligible, isFalse);
      expect(etat(rating: -100).estEligible, isFalse);
      // Et surtout : la valeur n'est PAS modifiée par l'évaluation.
      final EtatEloCheval e = etat(prog: -5);
      expect(e.estEligible, isFalse);
      expect(e.progressionMois, -5,
          reason: 'aucune correction silencieuse de la donnée ELO');
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  group('S2 · LES SIX SITUATIONS DU §4 SONT DISTINGUÉES', () {
    test('S2-a · le cheval atteint les critères → AJOUT', () {
      final ResultatReevaluation r = reevaluerSurveillance(
        etat: etat(),
        etaitSurveille: false,
      );
      expect(r.issue, IssueSurveillance.ajoute);
      expect(r.ecritureNecessaire, isTrue);
    });

    test('S2-b · le cheval progresse davantage → ACTUALISATION', () {
      final ResultatReevaluation r = reevaluerSurveillance(
        etat: etat(prog: 90),
        etaitSurveille: true,
        etatSurveillePrecedent: etat(prog: 75),
      );
      expect(r.issue, IssueSurveillance.actualiseMaintien);
      expect(r.ecritureNecessaire, isTrue);
      expect(r.etat.progressionMois, 90, reason: 'nouvelle valeur conservée');
    });

    test(
        'S2-c · le cheval BAISSE mais satisfait toujours les critères → '
        'MAINTIEN avec actualisation', () {
      final ResultatReevaluation r = reevaluerSurveillance(
        etat: etat(prog: 65, rating: 1620),
        etaitSurveille: true,
        etatSurveillePrecedent: etat(prog: 90, rating: 1700),
      );
      expect(r.issue, IssueSurveillance.actualiseMaintien,
          reason: 'baisser n\'est pas sortir : les critères sont encore '
              'satisfaits');
      expect(r.etat.progressionMois, 65);
    });

    test('S2-d · le cheval ne satisfait PLUS les critères → RETRAIT', () {
      for (final EtatEloCheval e in <EtatEloCheval>[
        etat(prog: 20), // progression insuffisante
        etat(nb: 3), // trop peu de courses
        etat(rating: 1550), // ELO insuffisant
      ]) {
        final ResultatReevaluation r = reevaluerSurveillance(
          etat: e,
          etaitSurveille: true,
          etatSurveillePrecedent: etat(),
        );
        expect(r.issue, IssueSurveillance.retire, reason: 'motif : ${r.motif}');
        expect(r.ecritureNecessaire, isTrue);
        expect(r.motif, isNotEmpty, reason: 'le retrait doit être motivé');
      }
    });

    test('S2-e · le cheval satisfait de nouveau les critères → RÉINTÉGRATION',
        () {
      // Il a été retiré (donc `etaitSurveille == false`), puis redevient
      // éligible : c'est un AJOUT, c\'est-à-dire une réintégration.
      final ResultatReevaluation r = reevaluerSurveillance(
        etat: etat(prog: 82),
        etaitSurveille: false,
      );
      expect(r.issue, IssueSurveillance.ajoute);
    });

    test('S2-f · aucune course connue : le maintien ne dépend PAS des courses',
        () {
      // Le §4 exige : « Le cheval ne participe à aucune course connue →
      // maintien tant que les critères sont satisfaits ». Ici, aucune
      // information de participation n\'entre dans l\'évaluation : la fonction
      // ne prend même pas ce paramètre. C\'est la garantie structurelle.
      final ResultatReevaluation r = reevaluerSurveillance(
        etat: etat(),
        etaitSurveille: true,
        etatSurveillePrecedent: etat(),
      );
      expect(r.issue, IssueSurveillance.inchange);
      expect(r.ecritureNecessaire, isFalse,
          reason: 'aucune écriture inutile quand rien ne change');
    });

    test('S2-g · non surveillé et non éligible → ABSENT (rien à faire)', () {
      final ResultatReevaluation r = reevaluerSurveillance(
        etat: etat(prog: 10),
        etaitSurveille: false,
      );
      expect(r.issue, IssueSurveillance.absent);
      expect(r.ecritureNecessaire, isFalse);
    });

    test(
        'S2-h · progression mensuelle : l\'évolution temporelle est LUE, '
        'jamais recalculée', () {
      // La valeur de `variationMois` est calculée par EloService. Ce module ne
      // doit ni la dériver du rating, ni l\'extrapoler.
      final EtatEloCheval e = etat(prog: 0);
      expect(e.estEligible, isFalse,
          reason: 'une progression nulle ne doit pas être « complétée » '
              'automatiquement par une valeur inventée');
      expect(e.progressionMois, 0);
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  group('S3 · la liste reflète les données ELO, jamais l\'inverse (§11)', () {
    test(
        'S3-a · une liste qui contient un cheval devenu inéligible provoque '
        'un RETRAIT, malgré sa présence', () {
      // C\'est exactement le défaut à éviter : « une ancienne liste ne doit pas
      // maintenir artificiellement un cheval qui ne satisfait plus les
      // critères ».
      final ResultatReevaluation r = reevaluerSurveillance(
        etat: etat(rating: 1400, prog: 5, nb: 2),
        etaitSurveille: true,
        etatSurveillePrecedent: etat(),
      );
      expect(r.issue, IssueSurveillance.retire);
    });

    test(
        'S3-b · une liste qui NE contient PAS un cheval éligible provoque un '
        'AJOUT, malgré son absence', () {
      final ResultatReevaluation r = reevaluerSurveillance(
        etat: etat(rating: 1750, prog: 95, nb: 12),
        etaitSurveille: false,
      );
      expect(r.issue, IssueSurveillance.ajoute);
    });

    test('S3-c · les valeurs ELO survivent intactes à l\'évaluation', () {
      final EtatEloCheval avant = etat(rating: 1685.7, prog: 75.4, nb: 8);
      final ResultatReevaluation r =
          reevaluerSurveillance(etat: avant, etaitSurveille: false);
      expect(r.etat.rating, 1685.7,
          reason: 'aucun arrondi ne doit toucher la donnée ELO');
      expect(r.etat.progressionMois, 75.4);
      expect(r.etat.nbCourses, 8);
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  group('S4 · identité : la discipline fait partie de la clé ELO', () {
    test('S4-a · deux disciplines différentes sont deux états distincts', () {
      final EtatEloCheval trot = etat(discipline: 'TROT_ATTELE');
      final EtatEloCheval plat = etat(discipline: 'PLAT');
      expect(trot.memeEtatQue(plat), isFalse,
          reason: 'la clé ELO est NOM|DISCIPLINE : ce sont deux entrées '
              'distinctes, jamais fusionnées');
    });

    test('S4-b · des valeurs ELO différentes rendent l\'état différent', () {
      expect(etat(rating: 1685).memeEtatQue(etat(rating: 1686)), isFalse);
      expect(etat(prog: 75).memeEtatQue(etat(prog: 76)), isFalse);
      expect(etat(nb: 8).memeEtatQue(etat(nb: 9)), isFalse);
    });

    test('S4-c · même nom, mêmes valeurs, même discipline ⇒ état identique',
        () {
      expect(etat().memeEtatQue(etat()), isTrue);
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  group('S5 · affichage : aucune valeur ELO n\'est altérée', () {
    test('S5-a · le rating est présenté avec séparateur de milliers', () {
      expect(etat(rating: 1685).ratingAffiche, '1\u202F685');
      expect(etat(rating: 999).ratingAffiche, '999');
      expect(etat(rating: 12345).ratingAffiche, '12\u202F345');
    });

    test('S5-b · la progression est signée', () {
      expect(etat(prog: 75).progressionAffichee, '+75');
      expect(etat(prog: -12).progressionAffichee, '-12');
      expect(etat(prog: 0).progressionAffichee, '+0');
    });

    test('S5-c · l\'affichage n\'arrondit QUE le rendu, jamais la donnée', () {
      final EtatEloCheval e = etat(rating: 1685.7, prog: 75.4);
      expect(e.ratingAffiche, '1\u202F686', reason: 'arrondi d\'affichage');
      expect(e.rating, 1685.7, reason: 'donnée intacte');
      expect(e.progressionAffichee, '+75');
      expect(e.progressionMois, 75.4);
    });
  });
}
