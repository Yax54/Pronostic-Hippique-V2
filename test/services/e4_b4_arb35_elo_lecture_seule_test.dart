// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 1 — ARB-35
//  ACCESSEUR ELO STRICTEMENT EN LECTURE SEULE
//
//  CE QUE CE FICHIER DOIT PROUVER :
//    · l'accesseur rend une COPIE INDÉPENDANTE (la muter ne touche pas
//      l'interne, et l'interne muter ne change pas la copie déjà rendue) ;
//    · aucun objet mutable de la collection n'est exposé (`EloScore` est
//      entièrement `final`/`const`) ;
//    · il n'ÉCRIT RIEN et ne DÉCLENCHE AUCUN chargement ;
//    · la comparaison RAM/référence porte sur les IDENTITÉS et les VALEURS :
//      deux ensembles de MÊME TAILLE et de VALEURS DIFFÉRENTES produisent
//      un problème — c'est le cas que la seule cardinalité masquerait.
//
//  ⚠️ CE QUI N'EST PAS PROUVÉ ICI : comportement sur appareil Android réel.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/coordinateur_resynchronisation_ram.dart';
import 'package:pronostic_hippique/services/elo_service.dart';

EloScore _s(String nom, double rating, {int nb = 10, double v = 0.0}) =>
    EloScore(nomCheval: nom, rating: rating, nbCourses: nb, variationMois: v);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final elo = EloService.instance;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    elo.viderMemoirePourResetComplet();
  });

  tearDown(() {
    elo.viderMemoirePourResetComplet();
  });

  // ─────────────────────────────────────────────────────────────────────────
  //  J1 — L'ACCESSEUR NE CHARGE RIEN ET N'ÉCRIT RIEN
  // ─────────────────────────────────────────────────────────────────────────
  test('J1 — l\'accesseur ne déclenche AUCUN chargement et n\'écrit RIEN',
      () async {
    // On place une entrée sur le disque, SANS charger : si l'accesseur
    // chargeait, il la remonterait.
    final sp = await SharedPreferences.getInstance();
    await sp.setString(
      'elo_ratings_v2',
      jsonEncode(<String, dynamic>{'CHEVAL A|Plat': _s('CHEVAL A', 1700.0).toJson()}),
    );

    expect(elo.ratingsChargesEnRam, isFalse,
        reason: 'la RAM ne doit pas être marquée chargée après un simple '
            'setString — sinon le test ne prouve rien');

    final Map<String, EloScore> vu = elo.instantaneRatingsRam;

    // ⚠️ LE CŒUR : une RAM non chargée reste vide. Si l'accesseur appelait
    //    `_charger()`, il verrait « CHEVAL A|Plat » et la test échouerait.
    expect(vu, isEmpty,
        reason: 'l\'accesseur ne doit PAS charger : une RAM vide reste vide');
    expect(elo.ratingsChargesEnRam, isFalse,
        reason: 'l\'accesseur ne doit pas modifier `_charge`');

    // Et il n'a rien écrit : la clé disque est intacte.
    final sp2 = await SharedPreferences.getInstance();
    expect(sp2.getString('elo_ratings_v2'), isNotNull);
  });

  // ─────────────────────────────────────────────────────────────────────────
  //  J2 — LA COPIE EST INDÉPENDANTE : MUTER L'EXTERNE NE TOUCHE PAS L'INTERNE
  // ─────────────────────────────────────────────────────────────────────────
  test('J2 — un appelant NE PEUT PAS modifier les ratings internes via '
      'l\'accesseur', () async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(
      'elo_ratings_v2',
      jsonEncode(<String, dynamic>{
        'CHEVAL A|Plat': _s('CHEVAL A', 1700.0, nb: 42, v: 12.5).toJson(),
      }),
    );
    await elo.rechargerDepuisStockage();

    final Map<String, EloScore> vu = elo.instantaneRatingsRam;
    expect(vu, hasLength(1), reason: 'le chargement doit avoir eu lieu');

    // 1) Ajouter une clé dans la copie ne doit pas apparaître dans l'interne.
    expect(() => vu['INTRUS|Plat'] = _s('INTRUS', 2500.0),
        throwsA(isA<UnsupportedError>()),
        reason: 'la map rendue doit être NON MODIFIABLE');
    expect(elo.instantaneRatingsRam.containsKey('INTRUS|Plat'), isFalse);

    // 2) Vider la copie ne doit pas vider l'interne.
    expect(() => vu.clear(), throwsA(isA<UnsupportedError>()));

    // 3) La liste de clés est elle aussi non modifiable.
    final List<String> cles = elo.clesRatingsRam;
    expect(() => cles.clear(), throwsA(isA<UnsupportedError>()));
    expect(elo.instantaneRatingsRam, hasLength(1),
        reason: 'les ratings internes doivent être INTACTS après les tentatives');

    // 4) Les valeurs sont immuables : aucun setter n'existe.
    final EloScore score = vu['CHEVAL A|Plat']!;
    expect(score.rating, 1700.0);
    expect(score.nbCourses, 42);
    expect(score.variationMois, 12.5);
    // `EloScore` n'a que des champs `final` : la preuve est structurelle,
    // on vérifie donc que la valeur obtenue est bien celle de l'interne et
    // qu'elle est IDENTIQUE (même instance immuable) — donc non recopiable
    // par un appelant dans l'interne.
    expect(identical(score, elo.instantaneRatingsRam['CHEVAL A|Plat']), isTrue,
        reason: 'les valeurs rendues sont des objets immuables partagés : '
            'aucune mutation n\'est possible par cette voie');
  });

  // ─────────────────────────────────────────────────────────────────────────
  //  J3 — LA COPIE DÉJÀ RENDUE NE SUIT PAS LES MUTATIONS INTERNES
  // ─────────────────────────────────────────────────────────────────────────
  test('J3 — la copie déjà rendue ne reflète PAS les mutations internes '
      'ultérieures', () async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(
      'elo_ratings_v2',
      jsonEncode(<String, dynamic>{
        'A|Plat': _s('A', 1600.0).toJson(),
      }),
    );
    await elo.rechargerDepuisStockage();

    final Map<String, EloScore> copie = elo.instantaneRatingsRam;
    expect(copie, hasLength(1));

    // Un rechargement depuis un disque DIFFÉRENT modifie l'interne.
    final sp2 = await SharedPreferences.getInstance();
    await sp2.setString(
      'elo_ratings_v2',
      jsonEncode(<String, dynamic>{
        'A|Plat': _s('A', 1600.0).toJson(),
        'B|Plat': _s('B', 1900.0).toJson(),
      }),
    );
    await elo.rechargerDepuisStockage();

    expect(elo.instantaneRatingsRam, hasLength(2));
    expect(copie, hasLength(1),
        reason: 'la copie rendue AVANT ne doit pas être une vue vivante');
  });

  // ─────────────────────────────────────────────────────────────────────────
  //  J4 — DEUX ENSEMBLES DE MÊME TAILLE, VALEURS DIFFÉRENTES
  //       ⚠️ LE CAS CENTRAL D'ARB-33 §4 / ARB-35
  // ─────────────────────────────────────────────────────────────────────────
  test('J4 — MÊME cardinalité mais VALEURS DIFFÉRENTES : la comparaison '
      'DOIT signaler un problème (aucune tautologie de comptage)', () {
    final ram = <String, EloScore>{
      'A|Plat': _s('A', 1600.0, nb: 10, v: 1.0),
      'B|Plat': _s('B', 1700.0, nb: 20, v: 2.0),
    };
    final ref = <String, EloScore>{
      'A|Plat': _s('A', 1601.0, nb: 10, v: 1.0), // rating différent
      'B|Plat': _s('B', 1700.0, nb: 21, v: 2.0), // nbCourses différent
    };
    expect(ram, hasLength(ref.length), reason: 'même taille : c\'est le point');

    final problemes = CoordinateurResynchronisationRam.comparerRatingsElo(
      ram,
      ref,
      'référence de test',
    );

    // ⚠️ Un contrôle de cardinalité seule rendrait ici « aucun problème ».
    expect(problemes, isNotEmpty,
        reason: 'deux ensembles de même taille et de valeurs différentes '
            'DOIVENT être signalés');
    // Le message NOMME l'identité du premier divergent, et ANNONCE LE NOMBRE
    // de divergences de valeur : les deux altérations sont donc comptées, même
    // si une seule est détaillée (le message reste lisible sur de gros volumes).
    expect(problemes.join(' '), contains('MÊME IDENTITÉ'));
    expect(problemes.join(' '), contains('2 rating(s)'),
        reason: 'les DEUX altérations doivent être comptées, pas une seule');
    expect(problemes.join(' '), contains('A|Plat'),
        reason: 'l\'identité du premier divergent doit être nommée');
  });

  // ─────────────────────────────────────────────────────────────────────────
  //  J5 — LES CHAMPS AUTRES QUE `rating` SONT AUSSI COMPARÉS
  // ─────────────────────────────────────────────────────────────────────────
  test('J5 — nom, nbCourses et variationMois sont comparés, pas seulement '
      'le rating', () {
    final base = _s('A', 1600.0, nb: 10, v: 1.0);

    final cas = <String, EloScore>{
      'nom': _s('AUTRE', 1600.0, nb: 10, v: 1.0),
      'nb': _s('A', 1600.0, nb: 11, v: 1.0),
      'var': _s('A', 1600.0, nb: 10, v: 1.5),
    };

    for (final e in cas.entries) {
      final p = CoordinateurResynchronisationRam.comparerRatingsElo(
        <String, EloScore>{'A|Plat': base},
        <String, EloScore>{'A|Plat': e.value},
        'ref',
      );
      expect(p, isNotEmpty,
          reason: 'une altération de « ${e.key} » doit être détectée');
    }

    // Et deux valeurs rigoureusement identiques ne produisent rien.
    final aucun = CoordinateurResynchronisationRam.comparerRatingsElo(
      <String, EloScore>{'A|Plat': _s('A', 1600.0, nb: 10, v: 1.0)},
      <String, EloScore>{'A|Plat': _s('A', 1600.0, nb: 10, v: 1.0)},
      'ref',
    );
    expect(aucun, isEmpty, reason: 'aucune divergence réelle = aucun problème');
  });

  // ─────────────────────────────────────────────────────────────────────────
  //  J6 — DIVERGENCES D'IDENTITÉ NOMMÉES
  // ─────────────────────────────────────────────────────────────────────────
  test('J6 — les divergences d\'IDENTITÉ sont nommées des deux côtés', () {
    final ram = <String, EloScore>{'A|Plat': _s('A', 1.0)};
    final ref = <String, EloScore>{'B|Plat': _s('B', 1.0)};

    final p = CoordinateurResynchronisationRam.comparerRatingsElo(ram, ref, 'ref');
    expect(p, hasLength(2), reason: 'une absente de la RAM + une en trop');
    expect(p.join(' '), contains('ABSENT(S) de la RAM'));
    expect(p.join(' '), contains('ABSENT(S) de ref'));
  });
}
