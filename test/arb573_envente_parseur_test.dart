// ═══════════════════════════════════════════════════════════════════════════
//  §5.3 — TÉMOINS DU PARSEUR `enVente` (et non du modèle seul)
//
//  Les témoins du modèle existent déjà (`arb573_alimentation_envente_test.dart`).
//  Ils ne suffisaient PAS : ils prouvaient la sémantique du réceptacle, pas le
//  comportement du PARSEUR qui l'alimente. Ce fichier comble ce manque, et il
//  couvre exactement les huit cas exigés :
//    ① acquisition authentiquement avant-course ;
//    ② observation postérieure au départ ;
//    ③ relecture d'un cache sans horodatage exploitable ;
//    ④ liste `paris` absente ;
//    ⑤ champ `enVente` absent ;
//    ⑥ pari explicitement fermé ;
//    ⑦ pari explicitement ouvert ;
//    ⑧ offre partiellement renseignée — et ⑧ bis qui prouve que la distinction
//       survit jusqu'au CONSOMMATEUR (sinon elle serait perdue en chemin).
//
//  Ces témoins appellent la FONCTION PURE extraite du parseur
//  (`parisEnVenteDepuisParisJson`), pas une réimplémentation : c'est le code de
//  production qui est exercé.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/eligibilite_pari_offre.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';

/// Un timestamp arbitraire mais FIXE, pour que les témoins soient déterministes.
const int _acquisition = 1765000000000;

/// Une heure de départ strictement postérieure à l'acquisition (1 h après).
const int _depart = _acquisition + 3600000;

/// Une heure de départ strictement antérieure à l'acquisition (1 h avant).
const int _departPasse = _acquisition - 3600000;

Map<String, dynamic> _pari(String type, {bool? enVente, bool sansChamp = false}) {
  final Map<String, dynamic> m = <String, dynamic>{'typePari': type};
  if (!sansChamp) m['enVente'] = enVente;
  return m;
}

void main() {
  group('§5.3 — parseur enVente', () {
    test('① acquisition authentiquement AVANT la course : capture', () {
      final List<String>? r = ZoneTurfService.parisEnVenteDepuisParisJson(
        instantDepartMs: _depart,
        instantAcquisitionMs: _acquisition,
        paris: <Object?>[
          _pari('E_SIMPLE_GAGNANT', enVente: true),
          _pari('E_COUPLE_PLACE', enVente: false),
        ],
      );
      expect(r, <String>['E_SIMPLE_GAGNANT'],
          reason: 'seul le pari réellement ouvert est retenu');
    });

    test('② observation POSTÉRIEURE au départ : inconnu, jamais « fermé »', () {
      // C'est le cas de tout le corpus : la valeur a été relevée après le
      // départ, elle ne peut rien dire du jouable.
      final List<String>? r = ZoneTurfService.parisEnVenteDepuisParisJson(
        instantDepartMs: _departPasse,
        instantAcquisitionMs: _acquisition,
        paris: <Object?>[
          _pari('E_SIMPLE_GAGNANT', enVente: false),
          _pari('E_COUPLE_PLACE', enVente: false),
        ],
      );
      expect(r, isNull,
          reason: 'post-départ ⇒ inconnu, PAS une liste vide de fermeture');
    });

    test('③ relecture sans horodatage exploitable : inconnu', () {
      // Départ inconnu (0) : rejeu historique ou cache non daté.
      expect(
        ZoneTurfService.parisEnVenteDepuisParisJson(
          instantDepartMs: 0,
          instantAcquisitionMs: _acquisition,
          paris: <Object?>[_pari('E_SIMPLE_GAGNANT', enVente: true)],
        ),
        isNull,
      );
      // Acquisition inconnue (0) : on ne fabrique aucun horodatage.
      expect(
        ZoneTurfService.parisEnVenteDepuisParisJson(
          instantDepartMs: _depart,
          instantAcquisitionMs: 0,
          paris: <Object?>[_pari('E_SIMPLE_GAGNANT', enVente: true)],
        ),
        isNull,
      );
    });

    test('④ liste `paris` ABSENTE : inconnu, jamais « aucun pari ouvert »', () {
      for (final Object? paris in <Object?>[null, 'pas une liste', 42]) {
        expect(
          ZoneTurfService.parisEnVenteDepuisParisJson(
            instantDepartMs: _depart,
            instantAcquisitionMs: _acquisition,
            paris: paris,
          ),
          isNull,
          reason: 'paris = $paris ⇒ inconnu',
        );
      }
      // Liste présente mais VIDE : là aussi inconnu, car « aucun élément »
      // n'est pas « aucun ouvert » — c'est la distinction du §5.2.
      expect(
        ZoneTurfService.parisEnVenteDepuisParisJson(
          instantDepartMs: _depart,
          instantAcquisitionMs: _acquisition,
          paris: const <Object?>[],
        ),
        isNull,
        reason: 'liste vide ⇒ aucune information exploitable ⇒ inconnu',
      );
    });

    test('⑤ champ `enVente` ABSENT : inconnu, jamais « fermé »', () {
      final List<String>? r = ZoneTurfService.parisEnVenteDepuisParisJson(
        instantDepartMs: _depart,
        instantAcquisitionMs: _acquisition,
        paris: <Object?>[
          _pari('E_SIMPLE_GAGNANT', sansChamp: true),
          _pari('E_COUPLE_PLACE', sansChamp: true),
        ],
      );
      expect(r, isNull,
          reason: 'aucun champ lisible ⇒ inconnu ; un champ absent ne ferme '
              'RIEN');
      // Champ mal typé : même traitement.
      expect(
        ZoneTurfService.parisEnVenteDepuisParisJson(
          instantDepartMs: _depart,
          instantAcquisitionMs: _acquisition,
          paris: <Object?>[
            <String, dynamic>{'typePari': 'E_SIMPLE_GAGNANT', 'enVente': 'oui'},
          ],
        ),
        isNull,
        reason: 'un `enVente` non booléen est inexploitable',
      );
    });

    test('⑥ pari explicitement FERMÉ : liste connue et vide', () {
      final List<String>? r = ZoneTurfService.parisEnVenteDepuisParisJson(
        instantDepartMs: _depart,
        instantAcquisitionMs: _acquisition,
        paris: <Object?>[
          _pari('E_SIMPLE_GAGNANT', enVente: false),
          _pari('E_TIERCE', enVente: false),
        ],
      );
      expect(r, isNotNull,
          reason: 'information LUE ⇒ connue, même si tout est fermé');
      expect(r, isEmpty,
          reason: 'aucun ouvert : la liste est vide ET cela signifie « fermé »');
    });

    test('⑦ pari explicitement OUVERT : présent dans la liste', () {
      final List<String>? r = ZoneTurfService.parisEnVenteDepuisParisJson(
        instantDepartMs: _depart,
        instantAcquisitionMs: _acquisition,
        paris: <Object?>[
          _pari('E_TIERCE', enVente: true),
          _pari('E_QUARTE_PLUS', enVente: true),
        ],
      );
      expect(r, <String>['E_TIERCE', 'E_QUARTE_PLUS']);
    });

    test('⑧ offre PARTIELLEMENT renseignée : la distinction est préservée', () {
      // E_TIERCE : ouvert. E_SIMPLE_GAGNANT : fermé. E_COUPLE_PLACE : champ
      // ABSENT (inconnu). On doit obtenir une information exploitable SANS
      // déclarer fermé le pari dont le champ est absent.
      final (List<String>?, List<String>?) r =
          ZoneTurfService.observationEnVenteDepuisParisJson(
        instantDepartMs: _depart,
        instantAcquisitionMs: _acquisition,
        paris: <Object?>[
          _pari('E_TIERCE', enVente: true),
          _pari('E_SIMPLE_GAGNANT', enVente: false),
          _pari('E_COUPLE_PLACE', sansChamp: true),
        ],
      );
      expect(r.$1, <String>['E_TIERCE'],
          reason: 'seul l\'ouvert est listé ; le fermé n\'y est pas');
      expect(r.$2, <String>['E_COUPLE_PLACE'],
          reason: 'le champ absent est CONSIGNÉ comme non renseigné, au lieu '
              'd\'être silencieusement assimilé à une fermeture');
      // ⚠️ LES TROIS ÉTATS SONT MAINTENANT DISTINGUABLES deux à deux.
      expect(r.$1!.contains('E_COUPLE_PLACE'), isFalse);
      expect(r.$1!.contains('E_SIMPLE_GAGNANT'), isFalse);
      expect(r.$2!.contains('E_SIMPLE_GAGNANT'), isFalse,
          reason: 'E_SIMPLE_GAGNANT a été LU fermé : ce n\'est PAS un champ '
              'manquant');
      expect(r.$1!.length, 1);
      expect(r.$2!.length, 1);
    });

    test('⑧ bis PARSEUR VERS MODÈLE : « champ absent » n\'est jamais « fermé »',
        () {
      // ⚠️ C'est LE témoin qui prouve que la distinction survit jusqu'au
      //    consommateur. Sans lui, le §5.2 serait respecté dans le parseur et
      //    perdu à l'interprétation — donc nulle part.
      final (List<String>?, List<String>?) r =
          ZoneTurfService.observationEnVenteDepuisParisJson(
        instantDepartMs: _depart,
        instantAcquisitionMs: _acquisition,
        paris: <Object?>[
          _pari('E_TIERCE', enVente: true),
          _pari('E_SIMPLE_GAGNANT', enVente: false),
          _pari('E_COUPLE_PLACE', sansChamp: true),
        ],
      );
      final ZtCourse course = ZtCourse(
        numCourse: 1,
        anchor: 'R1C1',
        nom: 'PRIX_TEST_ENVENTE_PARTIEL',
        heure: '23:59',
        distance: '2400m',
        prix: '50000',
        type: 'Plat',
        piste: 'bon',
        categorie: 'C',
        isQuinte: false,
        pronosticZt: const <int>[],
        partants: const <ZtPartant>[],
        dateStr: '15112026',
        offreParisPmu: const <String>[
          'E_TIERCE',
          'E_SIMPLE_GAGNANT',
          'E_COUPLE_PLACE',
        ],
        parisEnVente: r.$1,
        observationAvantDepart: true,
        parisNonRenseignes: r.$2,
      );
      expect(course.pariEnVente('E_TIERCE'), isTrue,
          reason: 'ouvert : lu');
      expect(course.pariEnVente('E_SIMPLE_GAGNANT'), isFalse,
          reason: 'FERMÉ : le champ a été LU à false');
      expect(course.pariEnVente('E_COUPLE_PLACE'), isNull,
          reason: 'NON RENSEIGNÉ : aucune conclusion — surtout pas « fermé »');
      // Et le consommateur d'éligibilité en tire la bonne conséquence.
      expect(eligibilitePariConseille(course, 'Couplé Placé'),
          EligibilitePari.ouvertureNonConfirmee,
          reason: 'le type existe, la vente n\'est pas établie : la '
              'recommandation survit en le DISANT');
    });
  });
}
