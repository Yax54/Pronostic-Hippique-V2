// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 2 — A29 : GARDE D'IDENTITÉ DES ACCESSEURS DU PROVIDER
//
//  TÉMOINS DISCRIMINANTS. Ce que chaque test démontre :
//    • une date FOURNIE filtre STRICTEMENT le jour — le verdict officiel d'une
//      course ne peut pas viser le pari d'une autre journée portant les mêmes
//      numéros ;
//    • une date ABSENTE (appel historique, dont le site protégé
//      `paris_detail_screen.dart`) conserve le comportement antérieur SAUF
//      ambiguïté prouvée : deux journées distinctes → aucune élection, donc
//      aucune possibilité d'écrire un verdict sur la mauvaise course ;
//    • le comportement historique est intact quand une seule journée existe.
// ═══════════════════════════════════════════════════════════════════════════
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/pmu_models.dart' show UserPrediction;
import 'package:pronostic_hippique/providers/pmu_provider.dart' show PmuProvider;

UserPrediction _pari({
  required String id,
  required String dateStr,
  int numR = 1,
  int numC = 5,
  bool? isCorrect,
}) =>
    UserPrediction(
      id: id,
      dateStr: dateStr,
      numReunion: numR,
      numCourse: numC,
      nomCourse: 'PRIX_TEST',
      hippodrome: 'VINCENNES',
      numeroCheval: 3,
      nomCheval: 'CHEVAL_3',
      cote: 5.0,
      typePari: 'Simple Gagnant',
      createdAt: DateTime(2026, 4, 23, 9, 30),
      isCorrect: isCorrect,
    );

Future<PmuProvider> _providerVide() async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final client = MockClient((http.Request request) async => http.Response(
        jsonEncode(<String, Object?>{
          'programme': <String, Object?>{
            'reunions': <Object?>[],
          },
        }),
        200,
        headers: const <String, String>{'content-type': 'application/json'},
      ));
  return http.runWithClient(() async {
    final p = PmuProvider();
    // Le chargement initial du constructeur doit être TERMINÉ avant toute
    // écriture : sinon la relecture écrase ce que le test vient d'ajouter
    // (même motif que `creerProvider` de l2_e5_arb53_coordinateur_test.dart).
    await p.sauvegardeTerminee();
    await p.reloadPredictions();
    return p;
  }, () => client);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('A29 — dateStr fourni : filtrage strict par jour', () {
    test('deux journées, même R1C5 → seule la journée demandée est rendue',
        () async {
      final p = await _providerVide();
      p.addPrediction(_pari(id: 'a', dateStr: '2026-04-23'));
      p.addPrediction(_pari(id: 'b', dateStr: '2026-06-01'));
      await p.sauvegardeTerminee();

      final du23 = p.getAllPredictionsForCourse(1, 5, dateStr: '23042026');
      expect(du23.map((e) => e.id), <String>['a'],
          reason: 'la course R1C5 du 23/04 ne reçoit QUE son propre pari');

      final du01 = p.getAllPredictionsForCourse(1, 5, dateStr: '01062026');
      expect(du01.map((e) => e.id), <String>['b']);


    });

    test('le format ISO de la date fournie est accepté comme le JJMMAAAA',
        () async {
      final p = await _providerVide();
      p.addPrediction(_pari(id: 'a', dateStr: '2026-04-23'));
      await p.sauvegardeTerminee();

      expect(p.getAllPredictionsForCourse(1, 5, dateStr: '23042026'), hasLength(1));
      expect(p.getAllPredictionsForCourse(1, 5, dateStr: '2026-04-23'),
          hasLength(1));


    });

    test('une date fournie sans aucun pari correspondant rend une liste VIDE',
        () async {
      final p = await _providerVide();
      p.addPrediction(_pari(id: 'a', dateStr: '2026-04-23'));
      await p.sauvegardeTerminee();

      expect(p.getAllPredictionsForCourse(1, 5, dateStr: '30062026'), isEmpty,
          reason: 'AUCUNE écriture possible sur une autre journée');
      expect(p.getPredictionForCourse(1, 5, dateStr: '30062026'), isNull);
      expect(p.getPendingPredictionForCourse(1, 5, dateStr: '30062026'), isNull);


    });

    test('un pari dont la date est inconnue ne correspond pas à une date fournie',
        () async {
      final p = await _providerVide();
      p.addPrediction(_pari(id: 'sansdate', dateStr: ''));
      await p.sauvegardeTerminee();

      expect(
          p.getAllPredictionsForCourse(1, 5, dateStr: '23042026'), isEmpty,
          reason: 'on ne peut pas PROUVER l\'identité → on n\'attribue rien');

    });
  });

  group('A29 — dateStr absent : comportement historique préservé', () {
    test('une seule journée → le comportement d\'origine est intact', () async {
      final p = await _providerVide();
      p.addPrediction(_pari(id: 'a', dateStr: '2026-04-23'));
      await p.sauvegardeTerminee();

      expect(p.getPredictionForCourse(1, 5)?.id, 'a');
      expect(p.getAllPredictionsForCourse(1, 5), hasLength(1));
      expect(p.getPendingPredictionForCourse(1, 5)?.id, 'a');


    });

    test('aucun pari → liste vide, aucune exception', () async {
      final p = await _providerVide();
      expect(p.getAllPredictionsForCourse(9, 9), isEmpty);
      expect(p.getPredictionForCourse(9, 9), isNull);

    });

    test('plusieurs journées → ambiguïté PROUVÉE, aucune élection', () async {
      final p = await _providerVide();
      p.addPrediction(_pari(id: 'a', dateStr: '2026-04-23'));
      p.addPrediction(_pari(id: 'b', dateStr: '2026-06-01'));
      await p.sauvegardeTerminee();

      // Sans date, l'appelant ne peut pas désigner une course : la garde refuse
      // de choisir plutôt que d'écrire un verdict sur la mauvaise.
      expect(p.getAllPredictionsForCourse(1, 5), isEmpty,
          reason: 'ambiguïté démontrée ⇒ aucune écriture possible');
      expect(p.getPredictionForCourse(1, 5), isNull);
      expect(p.getPendingPredictionForCourse(1, 5), isNull);


    });

    test('deux paris du MÊME jour ne créent pas d\'ambiguïté', () async {
      final p = await _providerVide();
      p.addPrediction(_pari(id: 'a', dateStr: '2026-04-23'));
      p.addPrediction(UserPrediction(
        id: 'b',
        dateStr: '23/04/2026', // format non lisible → jour inconnu
        numReunion: 1,
        numCourse: 5,
        nomCourse: 'PRIX_TEST',
        hippodrome: 'VINCENNES',
        numeroCheval: 7,
        nomCheval: 'CHEVAL_7',
        cote: 8.0,
        typePari: 'Simple Placé',
        createdAt: DateTime(2026, 4, 23, 10),
      ));
      await p.sauvegardeTerminee();

      // Un seul jour CONNU ('23042026') + un jour inconnu : pas d'ambiguïté.
      expect(p.getAllPredictionsForCourse(1, 5), hasLength(2));


    });

    test(
        'une date fournie inexploitable ne correspond à RIEN (2ᵉ passe, '
        'durcie : plus de repli permissif)', () async {
      final p = await _providerVide();
      p.addPrediction(_pari(id: 'a', dateStr: '2026-04-23'));
      await p.sauvegardeTerminee();

      // ★ LOT 2 / 2ᵉ passe — la consigne de finalisation interdit qu'une date
      //   inconnue ou invalide devienne une correspondance CERTAINE.
      //   1ʳᵉ passe : date fournie inexploitable ⇒ on RETOMBAIT sur le chemin
      //   « sans date » : le pari du 23/04 était donc rendu à un appelant qui
      //   avait pourtant fourni une date — c'est exactement le défaut résiduel
      //   relevé (« l'absence d'ambiguïté ne démontre pas l'identité »).
      //   ICI : une date fournie mais inexploitable ne prouve RIEN ⇒ liste
      //   VIDE, aucune écriture possible. Le chemin « sans date » reste
      //   intact quand `dateStr` est réellement ABSENT (témoins ci-dessus).
      expect(p.getAllPredictionsForCourse(1, 5, dateStr: 'pas une date'),
          isEmpty);
      expect(p.getAllPredictionsForCourse(1, 5, dateStr: ''), isEmpty);
      expect(p.getAllPredictionsForCourse(1, 5, dateStr: '31022026'), isEmpty);
      expect(p.getPredictionForCourse(1, 5, dateStr: 'pas une date'), isNull);
      expect(p.getPendingPredictionForCourse(1, 5, dateStr: 'pas une date'),
          isNull);
    });
  });

  group('A29 — le numéro de course sépare R1C1 de R1C10', () {
    test('aucune collision de préfixe entre C1 et C10', () async {
      final p = await _providerVide();
      p.addPrediction(_pari(id: 'c1', dateStr: '2026-04-23', numC: 1));
      p.addPrediction(_pari(id: 'c10', dateStr: '2026-04-23', numC: 10));
      await p.sauvegardeTerminee();

      expect(p.getAllPredictionsForCourse(1, 1).map((e) => e.id),
          <String>['c1']);
      expect(p.getAllPredictionsForCourse(1, 10).map((e) => e.id),
          <String>['c10']);


    });

    test('getPendingPredictionForCourse préfère le non résolu du bon jour',
        () async {
      final p = await _providerVide();
      p.addPrediction(_pari(
          id: 'resolu', dateStr: '2026-04-23', isCorrect: true));
      p.addPrediction(_pari(id: 'enAttente', dateStr: '2026-04-23'));
      await p.sauvegardeTerminee();

      expect(
          p.getPendingPredictionForCourse(1, 5, dateStr: '23042026')?.id,
          'enAttente');

    });
  });
}
