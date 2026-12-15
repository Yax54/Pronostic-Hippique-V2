// ═══════════════════════════════════════════════════════════════════════════
//  ARB-57.3 — TÉMOINS DE L'ÉLIGIBILITÉ D'UNE RECOMMANDATION À L'OFFRE RÉELLE
//
//  Ce que ces témoins prouvent, et rien de plus :
//    ① pari ouvert        → la recommandation est conservée ;
//    ② pari fermé         → elle est ÉCARTÉE (abstention, aucun substitut) ;
//    ③ offre inconnue     → conservée, disponibilité NON confirmée ;
//    ④ offre connue/vide  → aucun pari disponible ;
//    ⑤ un Couplé Placé fermé ne devient JAMAIS un Couplé Ordre ni autre chose ;
//    ⑥ `enVente` n'est pas un critère d'éligibilité ;
//    ⑦ aucune déduction de l'offre depuis le NOMBRE DE CHEVAUX.
//
//  Aucun score, aucun seuil, aucun poids n'est vérifié ici : ce module n'y
//  touche pas, et le prouver n'aurait pas de sens.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/eligibilite_pari_offre.dart';
import 'package:pronostic_hippique/services/recommandation_pari_service.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart'
    show SeuilsConfianceAdaptatifs;

/// Course minimale, sans aucun partant : les témoins ci-dessous ne portent que
/// sur l'ÉLIGIBILITÉ, jamais sur un classement.
ZtCourse _course({
  required List<String>? offre,
  bool? quinte,
  int declares = 8,
  List<String>? parisEnVente,
  bool? avantDepart,
}) =>
    ZtCourse(
      numCourse: 1,
      anchor: 'R1C1',
      nom: 'PRIX_TEST_ELIGIBILITE',
      heure: '23:59',
      distance: '2400m',
      prix: '50000',
      type: 'Plat',
      piste: 'bon',
      categorie: 'C',
      isQuinte: quinte ?? false,
      pronosticZt: const <int>[],
      partants: const <ZtPartant>[],
      dateStr: '15112026',
      nombreDeclaresPartants: declares,
      offreParisPmu: offre,
      parisEnVente: parisEnVente,
      observationAvantDepart: avantDepart,
    );

void main() {
  group('ARB-57.3 — les quatre règles d\'éligibilité', () {
    test('① pari OUVERT : la recommandation est conservée', () {
      // ★ EXISTENCE **ET** OUVERTURE PROUVÉE. Depuis la séparation des deux
      //   questions, « le type est dans l'offre » ne suffit plus à dire
      //   `ouvert` : il faut une observation ADMISSIBLE (avant départ) qui
      //   établisse la vente ouverte. C'est plus exigeant qu'avant, pas moins.
      final c = _course(
          offre: <String>['E_SIMPLE_GAGNANT', 'E_COUPLE_PLACE'],
          parisEnVente: <String>['E_SIMPLE_GAGNANT', 'E_COUPLE_PLACE'],
          avantDepart: true);
      expect(eligibilitePariConseille(c, 'Simple Gagnant'), EligibilitePari.ouvert);
      expect(eligibilitePariConseille(c, 'Couplé Placé'), EligibilitePari.ouvert);
      expect(eligibiliteConserveRecommandation(EligibilitePari.ouvert), isTrue);
    });

    test('① bis le type EXISTE mais l\'ouverture n\'est PAS établie : conservée, '
        'réserve affichée', () {
      // Aucune observation ⇒ `pariEnVente` rend null ⇒ on ne peut RIEN affirmer
      // sur l'ouverture. On CONSERVE (une information absente ne supprime pas
      // une recommandation) mais on ne prétend pas que c'est jouable.
      final sansObservation = _course(offre: <String>['E_SIMPLE_GAGNANT']);
      expect(eligibilitePariConseille(sansObservation, 'Simple Gagnant'),
          EligibilitePari.ouvertureNonConfirmee);
      expect(
          eligibiliteConserveRecommandation(
              EligibilitePari.ouvertureNonConfirmee),
          isTrue,
          reason: 'absence d\'observation ≠ vente fermée');

      // Observation TARDIVE (après le départ) ⇒ INADMISSIBLE pour conclure :
      // c'est exactement le cas du corpus (2 228/2 228 `enVente = false`), et
      // c'est ce que la consigne interdit de réinterpréter rétroactivement.
      final tardive = _course(
          offre: <String>['E_SIMPLE_GAGNANT'],
          parisEnVente: <String>[],
          avantDepart: false);
      expect(eligibilitePariConseille(tardive, 'Simple Gagnant'),
          EligibilitePari.ouvertureNonConfirmee,
          reason: 'une valeur relevée après le départ ne ferme rien '
              'rétroactivement');
    });

    test('① ter le type EXISTE et la vente est FERMÉE (observation admissible) : '
        'écartée avec son propre message', () {
      final c = _course(
          offre: <String>['E_SIMPLE_GAGNANT'],
          parisEnVente: <String>[],
          avantDepart: true);
      expect(eligibilitePariConseille(c, 'Simple Gagnant'),
          EligibilitePari.venteFermee);
      expect(eligibiliteConserveRecommandation(EligibilitePari.venteFermee),
          isFalse);
      // Le message ne doit PAS dire que le PMU ne propose pas le pari : il le
      // propose, mais la vente est close. Deux messages distincts.
      expect(kMessageVenteFermee, contains('fermé à la vente'));
      expect(kMessageVenteFermee, isNot(equals(kMessageTypePariFerme)));
    });

    test('② pari FERMÉ : la recommandation est ÉCARTÉE', () {
      final c = _course(offre: <String>['E_SIMPLE_GAGNANT']);
      expect(eligibilitePariConseille(c, 'Couplé Placé'), EligibilitePari.ferme);
      expect(
          eligibiliteConserveRecommandation(EligibilitePari.ferme), isFalse);
    });

    test('③ offre INCONNUE : conservée, disponibilité NON confirmée', () {
      final c = _course(offre: null);
      expect(eligibilitePariConseille(c, 'Tiercé'),
          EligibilitePari.disponibiliteNonConfirmee);
      expect(
          eligibiliteConserveRecommandation(
              EligibilitePari.disponibiliteNonConfirmee),
          isTrue,
          reason: 'une information absente ne supprime pas une recommandation');
      expect(c.offreConnue, isFalse);
    });

    test('④ offre CONNUE et VIDE : aucun pari disponible', () {
      final c = _course(offre: const <String>[]);
      expect(c.offreConnue, isTrue,
          reason: 'une liste vide est une offre CONNUE et nulle');
      expect(eligibilitePariConseille(c, 'Simple Gagnant'),
          EligibilitePari.aucunPariDisponible);
      expect(
          eligibiliteConserveRecommandation(
              EligibilitePari.aucunPariDisponible),
          isFalse);
    });

    test('⑤ un Couplé Placé fermé n\'est remplacé par RIEN', () {
      final c = _course(offre: <String>['E_COUPLE_ORDRE', 'E_TIERCE']);
      // Le Couplé Ordre EST ouvert, mais le Couplé Placé ne doit jamais y être
      // substitué : son éligibilité propre est « ferme ».
      expect(eligibilitePariConseille(c, 'Couplé Placé'), EligibilitePari.ferme);
      // Le repli automatique est l'ABSTENTION, pas un autre type de pari.
      expect(kLibelleAucunPariEligible, 'À surveiller');
      expect(c.offreParisPmu!.contains('E_COUPLE_PLACE'), isFalse);
    });

    test('⑥ `enVente` relevé APRÈS le départ ne ferme AUCUN pari', () {
      // MESURÉ : `enVente` = false sur 2 228 / 2 228 entrées du corpus, toutes
      // courses déjà courues. Traiter cette valeur comme un critère écarterait
      // TOUT le corpus. Ce témoin verrouille la règle : une observation tardive
      // est INADMISSIBLE et ne produit jamais `venteFermee`.
      final c = _course(
          offre: <String>['E_SIMPLE_GAGNANT'],
          parisEnVente: <String>[],
          avantDepart: false);
      expect(eligibilitePariConseille(c, 'Simple Gagnant'),
          EligibilitePari.ouvertureNonConfirmee,
          reason: 'une observation du corpus (post-départ) ne ferme rien');
      // Et le même pari, avec une observation ADMISSIBLE négative, ferme bien.
      final c2 = _course(
          offre: <String>['E_SIMPLE_GAGNANT'],
          parisEnVente: <String>[],
          avantDepart: true);
      expect(eligibilitePariConseille(c2, 'Simple Gagnant'),
          EligibilitePari.venteFermee,
          reason: 'le champ n\'est pas inerte : il agit sur une observation '
              'admissible');
    });

    test('⑦ l\'offre n\'est JAMAIS déduite du nombre de chevaux', () {
      // Une course à 14 déclarés dont l'offre ne contient QUE le Simple :
      // aucun Quarté+ n'est supposé. Et une course à 4 déclarés avec une offre
      // riche garde son offre riche.
      final riche14 = _course(
          offre: <String>['E_SIMPLE_GAGNANT'], quinte: false, declares: 14);
      expect(eligibilitePariConseille(riche14, 'Quarté+'),
          EligibilitePari.ferme,
          reason: '14 partants n\'ouvrent pas un Quarté+ par eux-mêmes');

      final petit4 = _course(
          offre: <String>['E_QUARTE_PLUS', 'E_QUINTE_PLUS'], declares: 4);
      // L'existence seule est établie ici (aucune observation d'ouverture) :
      // le verdict est `ouvertureNonConfirmee`, jamais `ouvert` — c'est plus
      // exigeant qu'avant.
      expect(eligibilitePariConseille(petit4, 'Quinté+'),
          EligibilitePari.ouvertureNonConfirmee,
          reason: 'c\'est l\'offre publiée qui fait foi, pas l\'effectif');
    });
  });

  group('ARB-57.3 — résolution libellé → code API', () {
    test('les 8 libellés produits par la cascade sont résolus', () {
      expect(codePmuPourLibelleRecommandation('Simple Gagnant'), 'E_SIMPLE_GAGNANT');
      expect(codePmuPourLibelleRecommandation('Simple Placé'), 'E_SIMPLE_PLACE');
      expect(codePmuPourLibelleRecommandation('Couplé Gagnant'), 'E_COUPLE_GAGNANT');
      expect(codePmuPourLibelleRecommandation('Couplé Placé'), 'E_COUPLE_PLACE');
      expect(codePmuPourLibelleRecommandation('Couplé Ordre'), 'E_COUPLE_ORDRE');
      expect(codePmuPourLibelleRecommandation('Tiercé'), 'E_TIERCE');
      expect(codePmuPourLibelleRecommandation('Quarté+'), 'E_QUARTE_PLUS');
      expect(codePmuPourLibelleRecommandation('Quinté+'), 'E_QUINTE_PLUS');
    });

    test('Gagnant+Placé et À surveiller n\'ont AUCUN code inventé', () {
      // Gagnant+Placé est un ticket applicatif à deux composantes, pas un pari
      // PMU : l'assimiler à un Simple reviendrait à décider à la place du PMU.
      expect(codePmuPourLibelleRecommandation('Gagnant+Placé'), isNull);
      expect(codePmuPourLibelleRecommandation('À surveiller'), isNull);
      expect(codePmuPourLibelleRecommandation(null), isNull);
    });
  });

  group('ARB-57.3 — la cascade applique réellement l\'offre', () {
    test('un pari fermé rend l\'ABSTENTION, jamais un autre pari', () {
      final c = _course(offre: <String>['E_SIMPLE_GAGNANT']);
      final r = cascadeRecommandation(
        course: c,
        seuils: SeuilsConfianceAdaptatifs(),
        scoreConf: 90,
        score2nd: 10,
        score3: 5,
        score4: 2,
        coteTop: 3.0,
      );
      // Quelle que soit la branche atteinte, elle ne peut PAS proposer un pari
      // absent de l'offre : soit elle propose le Simple Gagnant (seul ouvert),
      // soit elle s'abstient. Elle ne propose jamais un Couplé ou un Tiercé.
      expect(
          r.typePari == 'À surveiller' ||
              c.offreParisPmu!.contains(
                  codePmuPourLibelleRecommandation(r.typePari) ?? ''),
          isTrue,
          reason: 'aucune recommandation hors offre : ${r.typePari}');
      expect(r.eligibilite, isNotNull,
          reason: 'l\'éligibilité est TOUJOURS rapportée à l\'appelant');
    });

    test('une offre CONNUE et VIDE ne produit aucun pari', () {
      final c = _course(offre: const <String>[]);
      final r = cascadeRecommandation(
        course: c,
        seuils: SeuilsConfianceAdaptatifs(),
        scoreConf: 90,
        score2nd: 10,
        score3: 5,
        score4: 2,
        coteTop: 3.0,
      );
      expect(r.typePari, 'À surveiller');
      expect(r.nbNumeros, 0);
    });

    test('une offre INCONNUE ne supprime rien et le dit', () {
      final c = _course(offre: null);
      final r = cascadeRecommandation(
        course: c,
        seuils: SeuilsConfianceAdaptatifs(),
        scoreConf: 90,
        score2nd: 10,
        score3: 5,
        score4: 2,
        coteTop: 3.0,
      );
      // Aucune partie : le comportement historique est intact.
      expect(r.eligibilite, EligibilitePari.disponibiliteNonConfirmee);
      expect(r.disponibiliteNonConfirmee, isTrue);
      expect(kMessageDisponibiliteNonConfirmee, contains('non confirmée'));
    });
  });
}
