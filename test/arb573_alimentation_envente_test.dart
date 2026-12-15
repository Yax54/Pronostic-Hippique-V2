// ═══════════════════════════════════════════════════════════════════════════
//  ARB-57.3/§5 — TÉMOINS DE L'ALIMENTATION RÉELLE DE `parisEnVente`
//
//  Ce que ces témoins prouvent, et rien de plus :
//    ① sans observation ⇒ `null` (inconnu), jamais « fermé » ;
//    ② observation tardive ⇒ `null`, jamais « fermé » — c'est le cas du corpus ;
//    ③ observation ADMISSIBLE et positive ⇒ vente ouverte ;
//    ④ observation ADMISSIBLE et négative ⇒ vente FERMÉE ;
//    ⑤ `null` ≠ liste vide : « je ne sais pas » ≠ « aucun pari en vente » ;
//    ⑥ la sémantique survit à un aller-retour JSON.
//
//  Ces témoins portent sur le MODÈLE et sur son interprétation. La déduction
//  d'admissibilité dans le parseur (`ts > instantLecture`) n'est pas testée ici
//  car elle exige un horodatage réel ; elle est prouvée par les témoins ② et ③
//  qui en portent les deux issues.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/models/zt_models.dart';

ZtCourse _course({
  List<String>? enVente,
  bool? avantDepart,
}) =>
    ZtCourse(
      numCourse: 1,
      anchor: 'R1C1',
      nom: 'PRIX_TEST_ENVENTE',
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
      nombreDeclaresPartants: 8,
      offreParisPmu: <String>['E_SIMPLE_GAGNANT', 'E_COUPLE_PLACE'],
      parisEnVente: enVente,
      observationAvantDepart: avantDepart,
    );

void main() {
  group('ARB-57.3/§5 — alimentation de parisEnVente', () {
    test('① aucune observation : null, jamais « fermé »', () {
      final c = _course();
      expect(c.parisEnVente, isNull);
      expect(c.venteConnue, isFalse);
      expect(c.pariEnVente('E_SIMPLE_GAGNANT'), isNull,
          reason: 'absence d\'observation ≠ vente fermée');
    });

    test('② observation TARDIVE : null, jamais « fermé »', () {
      // C'est le cas du corpus : `enVente = false` sur 2 228/2 228, relevé
      // après le départ. Cette valeur ne doit JAMAIS fermer un pari.
      final c = _course(enVente: <String>[], avantDepart: false);
      expect(c.venteConnue, isFalse,
          reason: 'une observation tardive est inadmissible');
      expect(c.pariEnVente('E_SIMPLE_GAGNANT'), isNull,
          reason: 'relevé après départ ⇒ aucune conclusion possible');
    });

    test('③ observation ADMISSIBLE positive : vente ouverte', () {
      final c = _course(
          enVente: <String>['E_SIMPLE_GAGNANT'], avantDepart: true);
      expect(c.venteConnue, isTrue);
      expect(c.pariEnVente('E_SIMPLE_GAGNANT'), isTrue);
      expect(c.pariEnVente('E_COUPLE_PLACE'), isFalse,
          reason: 'un pari absent de la liste d\'ouverture est fermé');
    });

    test('④ observation ADMISSIBLE négative : vente fermée', () {
      final c = _course(enVente: <String>[], avantDepart: true);
      expect(c.venteConnue, isTrue);
      expect(c.pariEnVente('E_SIMPLE_GAGNANT'), isFalse,
          reason: 'liste connue et vide ⇒ explicitement fermé');
    });

    test('⑤ null ≠ liste vide', () {
      final inconnu = _course(avantDepart: true); // liste null, admissible
      final vide = _course(enVente: <String>[], avantDepart: true);
      expect(inconnu.venteConnue, isFalse);
      expect(vide.venteConnue, isTrue);
      expect(inconnu.pariEnVente('E_SIMPLE_GAGNANT'), isNull);
      expect(vide.pariEnVente('E_SIMPLE_GAGNANT'), isFalse,
          reason: '« je ne sais pas » et « aucun » sont distincts');
    });

    test('⑥ la sémantique survit à un aller-retour JSON', () {
      final avant = _course(enVente: <String>['E_COUPLE_PLACE'], avantDepart: true);
      final apres = ZtCourse.fromJson(avant.toJson());
      expect(apres.parisEnVente, <String>['E_COUPLE_PLACE']);
      expect(apres.observationAvantDepart, isTrue);
      expect(apres.pariEnVente('E_COUPLE_PLACE'), isTrue);

      // Une absence reste une absence après relecture.
      final absent = ZtCourse.fromJson(_course().toJson());
      expect(absent.parisEnVente, isNull);
      expect(absent.observationAvantDepart, isNull);
      expect(absent.pariEnVente('E_SIMPLE_GAGNANT'), isNull);
    });

    test('⑦ CACHE SANS HORODATAGE EXPLOITABLE : relecture ⇒ inconnu', () {
      // ⚠️ Cas explicitement exigé au §5.3 : une course relue d'un cache
      //    produit AVANT l'introduction des champs d'ouverture. Son JSON ne
      //    porte ni `paris_en_vente` ni `vente_avant_depart`. La relecture doit
      //    rendre un état INCONNU — jamais « fermé », jamais un horodatage
      //    fabriqué.
      final Map<String, dynamic> cache = <String, dynamic>{
        'num': 3,
        'anchor': 'R1C3',
        'nom': 'PRIX_CACHE_ANCIEN',
        'heure': '23:59',
        'offre_paris_pmu': <String>['E_SIMPLE_GAGNANT'],
      };
      final relue = ZtCourse.fromJson(cache);
      expect(relue.parisEnVente, isNull);
      expect(relue.observationAvantDepart, isNull,
          reason: 'aucun horodatage n\'est INVENTÉ à la relecture');
      expect(relue.parisNonRenseignes, isNull,
          reason: '« je ne sais pas quels champs manquaient » ≠ « aucun »');
      expect(relue.venteConnue, isFalse);
      expect(relue.pariEnVente('E_SIMPLE_GAGNANT'), isNull,
          reason: 'relecture sans date ⇒ aucune conclusion sur l\'ouverture');
      // Et l'offre, elle, reste parfaitement connue : les deux informations
      // sont indépendantes et le restent après relecture.
      expect(relue.offreConnue, isTrue);
      expect(relue.pariOuvert('E_SIMPLE_GAGNANT'), isTrue);
    });

    test('⑧ information PARTIELLE : « champ absent » n\'est pas « fermé »', () {
      // §5.2 — les trois états, distingués DEUX À DEUX au niveau du modèle.
      final c = ZtCourse(
        numCourse: 1,
        anchor: 'R1C1',
        nom: 'PRIX_PARTIEL',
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
        offreParisPmu: const <String>['E_TIERCE', 'E_COUPLE_PLACE'],
        parisEnVente: const <String>['E_TIERCE'],
        observationAvantDepart: true,
        parisNonRenseignes: const <String>['E_COUPLE_PLACE'],
      );
      expect(c.pariEnVente('E_TIERCE'), isTrue, reason: 'ouvert : lu');
      expect(c.pariEnVente('E_COUPLE_PLACE'), isNull,
          reason: 'non renseigné : aucune conclusion, surtout pas « fermé »');
      // Un type ABSENT des deux ensembles est réellement fermé.
      expect(c.pariEnVente('E_SIMPLE_GAGNANT'), isFalse,
          reason: 'ni ouvert ni non renseigné ⇒ lu fermé');
    });

    test('⑨ `clearParisEnVente` efface l\'observation ENTIÈRE, pas la moitié',
        () {
      // ⚠️ Une observation est un tout : `parisEnVente` et
      //    `parisNonRenseignes` viennent de la MÊME lecture. En effacer un seul
      //    fabriquerait une observation composite que personne n'a faite.
      final c = ZtCourse(
        numCourse: 1,
        anchor: 'R1C1',
        nom: 'PRIX_CLEAR',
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
        parisEnVente: const <String>['E_TIERCE'],
        observationAvantDepart: true,
        parisNonRenseignes: const <String>['E_COUPLE_PLACE'],
      );
      final effacee = c.copyWith(clearParisEnVente: true);
      expect(effacee.parisEnVente, isNull);
      expect(effacee.parisNonRenseignes, isNull,
          reason: 'les deux champs décrivent la même observation');
      expect(effacee.venteConnue, isFalse);
      // Et la copie SANS clear conserve les deux.
      final conservee = c.copyWith(heure: '23:58');
      expect(conservee.parisEnVente, <String>['E_TIERCE']);
      expect(conservee.parisNonRenseignes, <String>['E_COUPLE_PLACE']);
    });
  });
}
