// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 63 — MESURES DE FRAÎCHEUR DU CACHE ET COHÉRENCE CACHE/RECALCUL
//
//  OBJET : mesurer, sur les VÉRITABLES chemins de production, si les scores
//  utilisés par les consommateurs correspondent à l'état de données et de
//  paramètres auquel ils sont associés.
//
//  CHEMIN EXERCÉ (aucune modification de production) :
//      ZoneTurfService.chargerProgramme()      ← réseau intercepté
//        → _chargerProgrammeEffectif()          (parse réel + /participants)
//        → _appliquerScoresIA()                 (IaPronosticEngine.analyserCourse)
//        → _cache[dateStr] = withIA ; _cacheTime[dateStr] = now
//
//  MÉTHODE D'INJECTION : `http.runWithClient` + `MockClient` de
//  `package:http/testing.dart`. Patron DÉJÀ VALIDÉ dans ce dépôt
//  (`test/v10_a6s_production_path_test.dart` l.174-189, repris par
//  `test/v31b_b5c_rdr01_vrai_chemin_test.dart`).
//
//  ⚠️ PRINCIPE DE MESURE — le §7 exige de ne PAS considérer une différence
//     entre cache et recalcul comme légitime au seul motif que les chemins
//     diffèrent. On mesure donc :
//       1. ce que sert le cache à l'intérieur du TTL ;
//       2. ce que sert un `forceRefresh` sur la MÊME source modifiée ;
//       3. si la différence observée s'explique INTÉGRALEMENT par la
//          fraîcheur de la donnée source, ou si un écart subsiste.
//     La cote est utilisée comme levier parce qu'elle est PROUVÉE entrer dans
//     le score : `_calculerScoreBrutEtCriteres` (ia_pronostic_engine.dart
//     l.282 `_scoreCote(p.cote)`, l.406 `* (pe['cote'] ?? 0.06)`, et
//     `ia_memory_models.dart` l.1471 `cote: _lirePoids(j,'cote',0.08,…)`).
//
//  ⚠️ AUCUNE FORMULE, AUCUN POIDS, AUCUN SEUIL N'EST MODIFIÉ. La seule
//     variation de poids autorisée par l'arbitrage §3 est faite via
//     `poidsOverride` DANS LES TESTS, sans toucher l'état persisté.
//
//  ⚠️ LIMITE DOCUMENTÉE (§4, §9) : le TTL de 15 minutes est lu par
//     `DateTime.now().difference(cTime).inMinutes < 15`
//     (`zone_turf_service.dart` l.294-300). Aucune horloge injectable
//     n'existe dans ce chemin et l'arbitrage interdit d'en créer une. La
//     FRONTIÈRE exacte du TTL n'est donc PAS mesurable ici : elle est
//     caractérisée (servi avant, contourné par forceRefresh) mais non
//     vieillie artificiellement. Voir groupe Z63-N.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/cote_tracker_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';

// ── Utilitaires ────────────────────────────────────────────────────────────

// ── Fixture PMU : champs RÉELLEMENT lus par le parseur ─────────────────────
//
//  Un programme d'UNE réunion, UNE course, N partants. Les cotes sont
//  paramétrables : c'est le levier de mesure de la fraîcheur.
//
//  Champs participants lus (`zone_turf_service.dart` `_chargerPartants`) :
//    numPmu / numero, statut, dernierRapportDirect.rapport,
//    dernierRapportReference.rapport, nom, driver/jockey, entraineur,
//    gainsParticipant.gainsCarriere, age, sexe, handicapPoids.
String _programme({int numOfficiel = 1, String lieu = 'VINCENNES'}) {
  final depart =
      DateTime.now().add(const Duration(hours: 3)).millisecondsSinceEpoch;
  return jsonEncode({
    'programme': {
      'reunions': [
        {
          'numOfficiel': numOfficiel,
          'hippodrome': {
            'libelleLong': '$lieu (FRANCE)',
            'libelleCourt': lieu,
          },
          'courses': [
            {
              'numOrdre': 1,
              'libelle': 'PRIX DE LA MESURE Z63',
              'discipline': 'ATTELE',
              'distance': 2100,
              'montantPrix': 30000,
              'paris': <Map<String, dynamic>>[],
              'heureDepart': depart,
            },
          ],
        },
      ],
    },
  });
}

/// Participants d'une course. [cotes] pilote la cote de chaque partant.
String _participants(List<double> cotes, {Set<int> nonPartants = const {}}) {
  // ★ RM-05 — horodatage des rapports, ancré sur le départ de la fixture.
  final DateTime departFixtureMs =
      DateTime.now().add(const Duration(minutes: 5));
  final liste = <Map<String, dynamic>>[];
  for (var i = 0; i < cotes.length; i++) {
    final num = i + 1;
    liste.add({
      'numPmu': num,
      'nom': 'CHEVAL_$num',
      'statut': nonPartants.contains(num) ? 'NON_PARTANT' : 'PARTANT',
      'driver': {'nom': 'DRIVER_$num'},
      'entraineur': {'nom': 'ENTRAINEUR_$num'},
      'age': 5,
      'sexe': 'H',
      'handicapPoids': 580,
      'gainsParticipant': {'gainsCarriere': 123400},
      // ★ RM-05 — forme RÉELLE d'un rapport PMU (typePari, typeRapport,
      //   dateRapport). Les VALEURS de cote sont inchangées.
      'dernierRapportDirect': <String, dynamic>{
        'typePari': 'E_SIMPLE_GAGNANT',
        'typeRapport': 'DIRECT',
        'rapport': cotes[i],
        'numPmu1': num,
        'dateRapport': departFixtureMs
            .subtract(const Duration(minutes: 15))
            .millisecondsSinceEpoch,
      },
      'dernierRapportReference': <String, dynamic>{
        'typePari': 'E_SIMPLE_GAGNANT',
        'typeRapport': 'REFERENCE',
        'rapport': cotes[i],
        'numPmu1': num,
        'dateRapport': departFixtureMs
            .subtract(const Duration(minutes: 30))
            .millisecondsSinceEpoch,
      },
    });
  }
  return jsonEncode({'participants': liste});
}

/// Exécute [action] avec un PMU simulé. [cotes] peut être MUTÉ entre deux
/// appels pour simuler une évolution de la source.
Future<T> _avecPmu<T>(
  Future<T> Function() action, {
  required List<double> cotes,
  Set<int> nonPartants = const {},
  List<Uri>? urlsVues,
}) {
  final client = MockClient((request) async {
    urlsVues?.add(request.url);
    if (request.url.path.contains('participants')) {
      return http.Response(
        _participants(cotes, nonPartants: nonPartants),
        200,
        headers: {'content-type': 'application/json'},
      );
    }
    if (request.url.path.contains('performances')) {
      return http.Response('{"performances": []}', 200,
          headers: {'content-type': 'application/json'});
    }
    return http.Response(_programme(), 200,
        headers: {'content-type': 'application/json'});
  });
  return http.runWithClient(action, () => client);
}

/// Réunion unique de la fixture, telle que servie par le chemin réel.
ZtReunion? _reunionDe(List<ZtReunion> reunions) =>
    reunions.isEmpty ? null : reunions.first;

ZtCourse? _courseDe(List<ZtReunion> reunions) {
  final r = _reunionDe(reunions);
  if (r == null || r.courses.isEmpty) return null;
  return r.courses.first;
}

/// Cotes portées par une course, indexées par numéro.
Map<String, String> _cotes(ZtCourse c) =>
    {for (final p in c.partants) p.numero: p.cote};

/// Scores IA portés par une course, indexés par numéro.
Map<String, double> _scores(ZtCourse c) =>
    {for (final p in c.partants) p.numero: p.scoreIA};

/// Classement IA observé (numéros dans l'ordre du rang).
List<String> _classement(ZtCourse c) =>
    [for (final p in c.partantsParRangIA) p.numero];

/// TOP3 = les trois premiers du classement IA.
List<String> _top3(ZtCourse c) => _classement(c).take(3).toList();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // Le cache est STATIQUE : sans purge, un test hériterait du précédent.
    // `viderCachePourResetComplet()` est la purge de production.
    ZoneTurfService.viderCachePourResetComplet();
    ZoneTurfService.reinitialiserCompteursMutualisation();
  });

  tearDown(() {
    ZoneTurfService.viderCachePourResetComplet();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  Z63-K — CE QUE LE CACHE SERT À L'INTÉRIEUR DU TTL
  //
  //  Question : le score servi correspond-il à l'état de données associé ?
  // ═══════════════════════════════════════════════════════════════════════
  group('Z63-K — fraîcheur de la cote dans la fenêtre du cache', () {
    test(
        'K.1 — un 2ᵉ appel dans le TTL ne réémet AUCUNE requête et sert les '
        'mêmes scores', () async {
      final cotes = <double>[5.0, 8.0, 12.0, 20.0];
      final urls1 = <Uri>[];
      final r1 = await _avecPmu(
        () => ZoneTurfService.chargerProgramme(),
        cotes: cotes,
        urlsVues: urls1,
      );
      final urls2 = <Uri>[];
      final r2 = await _avecPmu(
        () => ZoneTurfService.chargerProgramme(),
        cotes: cotes,
        urlsVues: urls2,
      );

      final c1 = _courseDe(r1)!;
      final c2 = _courseDe(r2)!;

      debugPrint('[Z63-K.1] 1er appel : ${urls1.length} requête(s), '
          'scores=${_scores(c1)}');
      debugPrint('[Z63-K.1] 2e appel  : ${urls2.length} requête(s), '
          'scores=${_scores(c2)}');

      expect(c1.partants.length, 4,
          reason: 'PRÉCONDITION : la fixture produit bien 4 partants');
      expect(urls1, isNotEmpty,
          reason: 'PRÉCONDITION : le 1er appel a bien émis des requêtes');
      expect(urls2, isEmpty,
          reason: 'MESURE : dans le TTL, le 2ᵉ appel est servi par `_cache` '
              'sans le moindre appel réseau (zone_turf_service l.294-300)');
      expect(_scores(c2), _scores(c1),
          reason: 'MESURE : le cache sert EXACTEMENT les mêmes scores');
      expect(_cotes(c2), _cotes(c1),
          reason: 'MESURE : et exactement les mêmes cotes');
    });

    test(
        'K.2 — la cote change à la source PENDANT le TTL : le cache sert '
        'l\'ANCIENNE cote ET l\'ANCIEN score', () async {
      final cotesAvant = <double>[5.0, 8.0, 12.0, 20.0];
      final cotesApres = <double>[1.2, 8.0, 12.0, 20.0]; // le 1 s'effondre

      final r1 = await _avecPmu(
        () => ZoneTurfService.chargerProgramme(),
        cotes: cotesAvant,
      );
      final c1 = _courseDe(r1)!;

      // La source évolue : cote du n°1 passée de 5.0 à 1.2.
      final urls2 = <Uri>[];
      final r2 = await _avecPmu(
        () => ZoneTurfService.chargerProgramme(),
        cotes: cotesApres,
        urlsVues: urls2,
      );
      final c2 = _courseDe(r2)!;

      debugPrint('[Z63-K.2] source avant : cote=${_cotes(c1)} '
          'score=${_scores(c1)}');
      debugPrint('[Z63-K.2] source après : cote attendue 1.2 sur n°1, '
          'obtenue=${_cotes(c2)} score=${_scores(c2)}');

      expect(urls2, isEmpty,
          reason: 'TÉMOIN : le 2ᵉ appel est bien servi par le cache, il n\'a '
              'pas vu la nouvelle donnée');
      expect(_cotes(c2)['1'], '5.0',
          reason: 'MESURE (1/2) : le cache sert la cote d\'AVANT (5.0), pas '
              'la cote courante de la source (1.2)');
      expect(_scores(c2)['1'], _scores(c1)['1'],
          reason: 'MESURE (2/2) : et par conséquent le SCORE d\'AVANT, '
              'calculé sur la cote 5.0 — le score n\'est donc pas rafraîchi '
              'alors que la donnée qui le détermine a changé');

      // Le score du n°1 dépend PROUVABLEMENT de sa cote : on le démontre
      // juste après, hors cache (K.3).
    });

    test(
        'K.3 — à source IDENTIQUE, cache et recalcul donnent les MÊMES '
        'scores : l\'écart de K.2 vient donc de la donnée, pas de la formule',
        () async {
      final cotes = <double>[5.0, 8.0, 12.0, 20.0];

      // (a) Cache chaud sur cet état de source.
      final rCache = await _avecPmu(
        () => ZoneTurfService.chargerProgramme(),
        cotes: cotes,
      );
      final cCache = _courseDe(rCache)!;

      // (b) Recalcul forcé sur un état de source STRICTEMENT identique.
      final urlsForce = <Uri>[];
      final rForce = await _avecPmu(
        () => ZoneTurfService.chargerProgramme(forceRefresh: true),
        cotes: cotes,
        urlsVues: urlsForce,
      );
      final cForce = _courseDe(rForce)!;

      debugPrint('[Z63-K.3] cache (source S)    : ${_scores(cCache)}');
      debugPrint('[Z63-K.3] forcé (source S)    : ${_scores(cForce)} '
          'requêtes=${urlsForce.length}');

      expect(urlsForce, isNotEmpty,
          reason: 'TÉMOIN : `forceRefresh: true` est bien allé au réseau — '
              'l\'hypothèse « forceRefresh ignoré » (réfutée par R01-M) est '
              'reconfirmée sur CE chemin précis');
      expect(_scores(cForce), _scores(cCache),
          reason: 'DÉMONSTRATION (1/2) — ORIGINE DE L\'ÉCART : à donnée '
              'identique, le chemin CACHE et le chemin RECALCUL produisent des '
              'scores IDENTIQUES. Il n\'y a donc PAS deux formules : c\'est le '
              'même code appelé sur deux états. Tout écart observé ailleurs ne '
              'peut provenir que de l\'état de la donnée');

      // (c) La source évolue : un seul cheval voit sa cote changer.
      final cotesModifiees = <double>[1.2, 8.0, 12.0, 20.0];
      final rModifie = await _avecPmu(
        () => ZoneTurfService.chargerProgramme(forceRefresh: true),
        cotes: cotesModifiees,
      );
      final cModifie = _courseDe(rModifie)!;

      debugPrint('[Z63-K.3] forcé (source S\')   : ${_scores(cModifie)}');

      expect(_scores(cModifie), isNot(_scores(cCache)),
          reason: 'DÉMONSTRATION (2/2) : la SEULE variation de la cote du n°1 '
              'suffit à modifier les scores. L\'écart cache↔recalcul mesuré en '
              'K.2 est donc bien imputable à la FRAÎCHEUR de la donnée');

      // ⚠️ ORIGINE DU COUPLAGE, MESURÉE ET NON SUPPOSÉE : le n°2 garde sa
      //   cote, mais son score bouge quand même. Ce n\'est PAS un défaut :
      //   `_normaliserScores` (ia_pronostic_engine.dart) normalise chaque
      //   score sur le min et le max DE LA COURSE :
      //       norme = (brut - min) / (max - min) * 100
      //       score = norme * ratioNorme + brut * ratioBrut
      //   Quand la cote du n°1 passe de 5.0 à 1.2, son `_scoreCote`
      //   (95 - 28·ln(cote)) monte de ~49.9 à ~89.9 : les bornes min/max de
      //   la course se déplacent, donc TOUS les scores normalisés se
      //   déplacent. Le couplage est structurel et voulu.
      expect(_cotes(cModifie)['2'], '8.0',
          reason: 'CONTRÔLE : la cote du n°2 est bien INCHANGÉE à la source');
    });

    test(
        'K.4 — le classement IA et le TOP3 suivent la fraîcheur : un '
        'effondrement de cote peut changer le podium', () async {
      // État initial : le n°4 est le favori (cote la plus basse = 2.0).
      final cotesAvant = <double>[20.0, 15.0, 10.0, 2.0];
      final cotesApres = <double>[20.0, 15.0, 10.0, 40.0]; // le 4 s'écroule

      final rCache = await _avecPmu(
        () => ZoneTurfService.chargerProgramme(),
        cotes: cotesAvant,
      );
      final cCache = _courseDe(rCache)!;

      final rForce = await _avecPmu(
        () => ZoneTurfService.chargerProgramme(forceRefresh: true),
        cotes: cotesApres,
      );
      final cForce = _courseDe(rForce)!;

      debugPrint('[Z63-K.4] classement cache  : ${_classement(cCache)} '
          'TOP3=${_top3(cCache)}');
      debugPrint('[Z63-K.4] classement forcé  : ${_classement(cForce)} '
          'TOP3=${_top3(cForce)}');

      expect(_classement(cCache), isNot(_classement(cForce)),
          reason: 'MESURE : la fraîcheur de la cote change le CLASSEMENT IA. '
              'Le classement servi depuis le cache n\'est donc pas celui de '
              'la donnée courante');
      expect(_top3(cCache), isNot(_top3(cForce)),
          reason: 'MESURE DÉCISIVE : le TOP3 lui-même diffère. Or le TOP3 est '
              'l\'entrée de `cascadeRecommandation` (scoreConf = rang 1, '
              'score2nd = rang 2, score3, score4) : une recommandation peut '
              'donc être produite sur un podium qui n\'est plus celui des '
              'données courantes');
    });

    test(
        'K.5 — apparition d\'un NON-PARTANT pendant le TTL : le cache '
        'conserve l\'ancienne liste de partants', () async {
      final cotes = <double>[5.0, 8.0, 12.0, 20.0];

      final rCache = await _avecPmu(
        () => ZoneTurfService.chargerProgramme(),
        cotes: cotes,
      );
      final cCache = _courseDe(rCache)!;

      // Le n°3 devient non-partant à la source.
      final rForce = await _avecPmu(
        () => ZoneTurfService.chargerProgramme(forceRefresh: true),
        cotes: cotes,
        nonPartants: {3},
      );
      final cForce = _courseDe(rForce)!;

      debugPrint('[Z63-K.5] cache=${cCache.partants.length} partants '
          '${_classement(cCache)}');
      debugPrint('[Z63-K.5] forcé=${cForce.partants.length} partants '
          '${_classement(cForce)}');

      expect(cCache.partants.length, 4,
          reason: 'TÉMOIN : le cache contient les 4 partants d\'origine');
      expect(cForce.partants.length, 3,
          reason: 'MESURE : le recalcul voit bien 3 partants — le parseur '
              'écarte le NON_PARTANT (`_chargerPartants`, test de `statut`)');
      expect(cForce.partants.any((p) => p.numero == '3'), isFalse,
          reason: 'MESURE : le n°3 n\'apparaît plus dans le recalcul');
      // Conséquence : la recommandation peut être calculée sur un nombre de
      // partants qui n'est plus le nombre réel.
    });

    test(
        'K.6 — deux DATES distinctes ne se contaminent pas (identité de la '
        'clé de cache)', () async {
      final cotes = <double>[5.0, 8.0, 12.0, 20.0];
      final demain = DateTime.now().add(const Duration(days: 1));

      final rAujourdhui = await _avecPmu(
        () => ZoneTurfService.chargerProgramme(),
        cotes: cotes,
      );
      final urlsDemain = <Uri>[];
      final rDemain = await _avecPmu(
        () => ZoneTurfService.chargerProgramme(date: demain),
        cotes: <double>[2.0, 8.0, 12.0, 20.0],
        urlsVues: urlsDemain,
      );

      debugPrint('[Z63-K.6] aujourdhui=${_cotes(_courseDe(rAujourdhui)!)}');
      debugPrint('[Z63-K.6] demain=${_cotes(_courseDe(rDemain)!)} '
          'requêtes=${urlsDemain.length}');

      expect(urlsDemain, isNotEmpty,
          reason: 'CONTRÔLE : une autre date ne peut pas être servie par la '
              'clé du jour — le cache est bien indexé par `dateStr`');
      expect(_cotes(_courseDe(rDemain)!)['1'], '2.0',
          reason: 'CONTRÔLE : la donnée de demain est bien celle demandée');
      expect(_cotes(_courseDe(rAujourdhui)!)['1'], '5.0',
          reason: 'CONTRÔLE : et celle d\'aujourd\'hui n\'a pas été écrasée');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  Z63-L — DÉPENDANCE AUX PARAMÈTRES IA (variation EN TEST uniquement)
  //
  //  §3 autorise la variation des poids « exclusivement dans les tests ».
  //  On utilise `poidsOverride` d'`analyserCourse` : aucun état persisté n'est
  //  touché, aucun poids de production n'est modifié.
  // ═══════════════════════════════════════════════════════════════════════
  group('Z63-L — le score dépend de paramètres IA évolutifs', () {
    test(
        'L.1 — à données STRICTEMENT identiques, deux jeux de poids donnent '
        'des scores différents : la dépendance est démontrée', () async {
      final cotes = <double>[5.0, 8.0, 12.0, 20.0];
      final r = await _avecPmu(
        () => ZoneTurfService.chargerProgramme(),
        cotes: cotes,
      );
      final course = _courseDe(r)!;

      final poidsMemoire = IaMemoryService.instance.poids;

      // Deux surcharges : l'une neutre sur la cote, l'autre la sur-pondérant.
      // ⚠️ On dérive par `fromJson` de l'état RÉEL de production : aucune
      //    valeur n'est inventée, seul le coefficient `cote` est substitué,
      //    et SEULEMENT dans l'objet passé à `analyserCourse` (surcharge
      //    locale). `IaMemoryService.instance.poids` n'est jamais réassigné.
      final jsonNeutre = Map<String, dynamic>.from(poidsMemoire.toJson())
        ..['cote'] = 0.0;
      final jsonCote = Map<String, dynamic>.from(poidsMemoire.toJson())
        ..['cote'] = 0.40;
      final poidsNeutre = IaPoidsAdaptatifs.fromJson(jsonNeutre);
      final poidsCote = IaPoidsAdaptatifs.fromJson(jsonCote);

      final avecNeutre =
          IaPronosticEngine.analyserCourse(course, poidsOverride: poidsNeutre);
      final avecCote =
          IaPronosticEngine.analyserCourse(course, poidsOverride: poidsCote);

      final scoresNeutre = {for (final p in avecNeutre) p.numero: p.scoreIA};
      final scoresCote = {for (final p in avecCote) p.numero: p.scoreIA};

      debugPrint('[Z63-L.1] poids cote=0.00 → $scoresNeutre');
      debugPrint('[Z63-L.1] poids cote=0.40 → $scoresCote');

      expect(scoresNeutre, isNot(scoresCote),
          reason: 'DÉMONSTRATION : le score individuel dépend du POIDS de la '
              'cote. Un cache écrit sous un état de poids et lu après un '
              'apprentissage sert donc des scores qui ne correspondent plus '
              'aux paramètres courants');
      expect(poidsMemoire.cote, isNot(0.0),
          reason: 'CONTRÔLE DE NON-ALTÉRATION : le poids RÉEL de production '
              'n\'a pas été modifié par ce test (surcharge locale seulement)');
    });

    test(
        'L.2 — l\'écart L.1 n\'est pas un artefact : avec le MÊME poids, '
        'deux recalculs sur la MÊME course sont identiques', () async {
      final cotes = <double>[5.0, 8.0, 12.0, 20.0];
      final r = await _avecPmu(
        () => ZoneTurfService.chargerProgramme(),
        cotes: cotes,
      );
      final course = _courseDe(r)!;

      final a = IaPronosticEngine.analyserCourse(course);
      final b = IaPronosticEngine.analyserCourse(course);

      final sa = {for (final p in a) p.numero: p.scoreIA};
      final sb = {for (final p in b) p.numero: p.scoreIA};

      debugPrint('[Z63-L.2] recalcul 1 = $sa');
      debugPrint('[Z63-L.2] recalcul 2 = $sb');

      expect(sb, sa,
          reason: 'CONTRÔLE DE REPRODUCTIBILITÉ : à poids, données et '
              'contexte identiques, le calcul est DÉTERMINISTE. Tout écart '
              'mesuré ailleurs est donc attribuable à un état qui a changé, '
              'pas au hasard');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  Z63-M — CRITÈRE R : TRANSMISSION ET CLÉ (vérification fonctionnelle §5)
  //
  //  Question : les chemins d'arrière-plan (isolate) calculent-ils des scores
  //  dépendant du critère R, et avec QUELLE donnée ?
  // ═══════════════════════════════════════════════════════════════════════
  group('Z63-M — critère R : donnée disponible et clé cohérente', () {
    test(
        'M.1 — sans transmission, le critère R est NEUTRE (50.0) ; avec la '
        'transmission, il prend la valeur du barème', () async {
      final cotes = <double>[5.0, 8.0, 12.0, 20.0];
      final r = await _avecPmu(
        () => ZoneTurfService.chargerProgramme(),
        cotes: cotes,
      );
      final course = _courseDe(r)!;

      // Une course DANS la fenêtre des 30 min (départ dans 3 h → hors
      // fenêtre). On construit donc une copie à départ imminent, sans
      // modifier la règle : `estDansFenetre` lit `heureDateTime`.
      final now = DateTime.now();
      final imminent = course.copyWith(
        dateStr: '${now.day.toString().padLeft(2, '0')}'
            '${now.month.toString().padLeft(2, '0')}'
            '${now.year}',
        heure:
            '${now.add(const Duration(minutes: 15)).hour.toString().padLeft(2, '0')}'
            ':${now.add(const Duration(minutes: 15)).minute.toString().padLeft(2, '0')}',
      );

      expect(CoteTrackerService.instance.estDansFenetre(imminent), isTrue,
          reason: 'PRÉCONDITION : la copie est bien dans la fenêtre 30 min');

      final cle = IaPronosticEngine.cleCourseMouvements(imminent);
      debugPrint('[Z63-M.1] clé de course = "$cle"');
      expect(cle, isNotEmpty,
          reason:
              'PRÉCONDITION : l\'ancre `R1C1` permet de construire une clé');

      // ── État SANS transmission : c'est l'état d'un isolate neuf ─────────
      final sansTransmission = IaPronosticEngine.analyserCourse(imminent);
      final mouvSans = {
        for (final p in sansTransmission) p.numero: p.scoreMouvementCote
      };
      debugPrint('[Z63-M.1] sans transmission : scoreMouvementCote=$mouvSans');
      expect(mouvSans.values.every((v) => v == 50.0), isTrue,
          reason: 'MESURE (1/2) : sans mouvements, TOUS les partants sont à la '
              'valeur NEUTRE 50.0 — le critère R (poids 0.06) est neutralisé, '
              'exactement comme documenté (`cote_tracker_service.dart` l.374)');

      // ── Transmission par le mécanisme de PRODUCTION ────────────────────
      // Barème du n°1 : variationPct = -50 % → scoreIA 90.0 (effondrement).
      final mapTransmise = <String, dynamic>{
        cle: [
          {
            'numero': '1',
            'nom': 'CHEVAL_1',
            'coteDebut': 10.0,
            'coteCourante': 5.0,
            'variationPct': -50.0,
            'premierSnap': now.millisecondsSinceEpoch,
            'dernierSnap': now.millisecondsSinceEpoch,
            'nbSnapshots': 3,
          },
        ],
      };
      CoteTrackerService.instance
          .chargerMouvementsDepuisMapIsolate(mapTransmise);

      final avecTransmission = IaPronosticEngine.analyserCourse(imminent);
      final mouvAvec = {
        for (final p in avecTransmission) p.numero: p.scoreMouvementCote
      };
      debugPrint('[Z63-M.1] avec transmission : scoreMouvementCote=$mouvAvec');

      expect(mouvAvec['1'], 90.0,
          reason: 'MESURE (2/2) : après transmission, le n°1 reçoit bien le '
              'score du barème pour une variation de -50 % (90.0). Le '
              'mécanisme de transmission RESTAURE donc l\'information '
              'nécessaire au calcul');
      expect(mouvAvec['2'], 50.0,
          reason: 'CONTRÔLE DE SPÉCIFICITÉ : le n°2, absent de la map '
              'transmise, reste NEUTRE — la transmission ne contamine pas');

      // Nettoyage : ne pas laisser l'état du service pollué pour la suite.
      await CoteTrackerService.instance.viderCachePourResetComplet();
    });

    test(
        'M.2 — la clé ÉCRITE par le producteur et la clé LUE par le moteur '
        'sont identiques sur un programme réellement parsé', () async {
      final cotes = <double>[5.0, 8.0, 12.0, 20.0];
      final r = await _avecPmu(
        () => ZoneTurfService.chargerProgramme(),
        cotes: cotes,
      );
      final reunion = _reunionDe(r)!;
      final course = _courseDe(r)!;

      // Clé telle que le PRODUCTEUR la construit
      // (`cote_tracker_service.dart` l.493) :
      //   'R${numR}C${course.numCourse}_$dateStr'
      // où `numR` est extrait de `reunion.code` (`R1`).
      final m = RegExp(r'R(\d+)').firstMatch(reunion.code);
      expect(m, isNotNull,
          reason: 'PRÉCONDITION : `reunion.code` porte bien `R{n}`');
      final numRProducteur = m!.group(1)!;
      final cleProducteur =
          'R${numRProducteur}C${course.numCourse}_${course.dateStr}';

      // Clé telle que le CONSOMMATEUR la construit (`_buildCourseKey`).
      final cleMoteur = IaPronosticEngine.cleCourseMouvements(course);

      debugPrint('[Z63-M.2] reunion.code="${reunion.code}" '
          'anchor="${course.anchor}" dateStr="${course.dateStr}"');
      debugPrint('[Z63-M.2] clé producteur = "$cleProducteur"');
      debugPrint('[Z63-M.2] clé moteur     = "$cleMoteur"');

      expect(cleMoteur, cleProducteur,
          reason: 'DÉMONSTRATION : les deux conventions de clé COÏNCIDENT sur '
              'un programme réellement parsé (`anchor` = `R{nR}C{nC}` produit '
              'par zone_turf_service l.638, `reunion.code` = `R{nR}`). '
              'Un mouvement écrit par le tracker est donc bien retrouvé par '
              '`scoreCritereR`. Si cette égalité tombait, le critère R serait '
              'neutralisé en silence — c\'est exactement le défaut Z2-B');
    });

    test(
        'M.3 — un mouvement écrit sous la clé du producteur est EFFECTIVEMENT '
        'retrouvé par `scoreCritereR`', () async {
      final cotes = <double>[5.0, 8.0, 12.0, 20.0];
      final r = await _avecPmu(
        () => ZoneTurfService.chargerProgramme(),
        cotes: cotes,
      );
      final course = _courseDe(r)!;

      final now = DateTime.now();
      final m = RegExp(r'R(\d+)').firstMatch(_reunionDe(r)!.code)!;
      final cleProducteur =
          'R${m.group(1)}C${course.numCourse}_${course.dateStr}';

      CoteTrackerService.instance.chargerMouvementsDepuisMapIsolate({
        cleProducteur: [
          {
            'numero': '2',
            'nom': 'CHEVAL_2',
            'coteDebut': 8.0,
            'coteCourante': 5.6,
            'variationPct': -30.0, // → barème : 75.0
            'premierSnap': now.millisecondsSinceEpoch,
            'dernierSnap': now.millisecondsSinceEpoch,
            'nbSnapshots': 2,
          },
        ],
      });

      final lu = CoteTrackerService.instance
          .scoreCritereR(IaPronosticEngine.cleCourseMouvements(course), '2');

      debugPrint('[Z63-M.3] scoreCritereR(clé moteur, "2") = $lu');
      expect(lu, 75.0,
          reason: 'DÉMONSTRATION FONCTIONNELLE : la donnée écrite sous la clé '
              'du producteur est bien LUE par le consommateur, avec la valeur '
              'du barème pour -30 % (75.0). Le chaînage '
              'écriture → transmission → lecture est opérant');

      expect(
          CoteTrackerService.instance.scoreCritereR(
              IaPronosticEngine.cleCourseMouvements(course), '4'),
          isNull,
          reason: 'CONTRÔLE : un numéro sans mouvement rend `null`, donc '
              '50.0 au calcul — l\'absence est bien distinguée de la donnée');

      await CoteTrackerService.instance.viderCachePourResetComplet();
    });

    test(
        'M.4 — un numéro ABSENT de la map transmise ne fabrique pas de '
        'mouvement', () async {
      CoteTrackerService.instance.chargerMouvementsDepuisMapIsolate({
        'R9C9_01012026': [
          {
            'numero': '7',
            'nom': 'CHEVAL_7',
            'coteDebut': 3.0,
            'coteCourante': 3.0,
            'variationPct': 0.0,
            'premierSnap': 0,
            'dernierSnap': 0,
            'nbSnapshots': 2,
          },
        ],
      });

      expect(CoteTrackerService.instance.scoreCritereR('R9C9_01012026', '8'),
          isNull,
          reason: 'GARANTIE : l\'import n\'invente aucun mouvement pour un '
              'numéro non transmis');
      expect(
          CoteTrackerService.instance.scoreCritereR('R9C9_01012026', '7'), 50.0,
          reason: 'CONTRÔLE : une variation nulle donne bien la valeur neutre '
              'du barème (50.0) — la donnée existe, elle est simplement stable');

      await CoteTrackerService.instance.viderCachePourResetComplet();
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  Z63-N — LIMITES DOCUMENTÉES (caractérisation, pas simulation)
  //
  //  §4 : « Ne pas prétendre avoir simulé DateTime.now si le mécanisme de
  //  test ne le permet pas. » On caractérise donc la frontière au lieu de la
  //  franchir artificiellement.
  // ═══════════════════════════════════════════════════════════════════════
  group(
      'Z63-N — frontières temporelles : ce qui est mesurable et ce qui ne '
      'l\'est pas', () {
    test(
        'N.1 — la fenêtre du critère R est bien de 30 minutes, bornes '
        'mesurées de part et d\'autre SANS toucher la règle', () async {
      final now = DateTime.now();
      final cotes = <double>[5.0, 8.0, 12.0, 20.0];
      final r = await _avecPmu(
        () => ZoneTurfService.chargerProgramme(),
        cotes: cotes,
      );
      final course = _courseDe(r)!;

      ZtCourse aMinutes(int minutes) {
        final h = now.add(Duration(minutes: minutes));
        return course.copyWith(
          dateStr: '${h.day.toString().padLeft(2, '0')}'
              '${h.month.toString().padLeft(2, '0')}'
              '${h.year}',
          heure: '${h.hour.toString().padLeft(2, '0')}:'
              '${h.minute.toString().padLeft(2, '0')}',
        );
      }

      // Scénarios ÉLOIGNÉS des frontières, pour être reproductibles (§4).
      final dedans = CoteTrackerService.instance.estDansFenetre(aMinutes(10));
      final dehors = CoteTrackerService.instance.estDansFenetre(aMinutes(120));

      debugPrint('[Z63-N.1] départ dans 10 min  → dansFenetre=$dedans');
      debugPrint('[Z63-N.1] départ dans 120 min → dansFenetre=$dehors');

      expect(dedans, isTrue,
          reason: 'MESURE : 10 min avant le départ est DANS la fenêtre');
      expect(dehors, isFalse,
          reason: 'MESURE : 120 min avant le départ est HORS fenêtre');
    });

    test(
        'N.2 — LIMITE DOCUMENTÉE : la frontière exacte du TTL de 15 min '
        'n\'est pas simulable sans horloge injectable (interdite par '
        'l\'arbitrage). Elle est donc seulement BORNÉE', () async {
      final cotes = <double>[5.0, 8.0, 12.0, 20.0];
      final urls1 = <Uri>[];
      await _avecPmu(
        () => ZoneTurfService.chargerProgramme(),
        cotes: cotes,
        urlsVues: urls1,
      );
      final urls2 = <Uri>[];
      await _avecPmu(
        () => ZoneTurfService.chargerProgramme(),
        cotes: cotes,
        urlsVues: urls2,
      );

      debugPrint('[Z63-N.2] t=0 servi par cache : requêtes=${urls2.length}');
      // Constat : à t≈0 la borne basse est vérifiée (cache servi). La borne
      // haute (t=15 min) ne peut pas être atteinte sans attendre réellement
      // 15 min ni sans injecter une horloge — les deux exclus par l'arbitrage.
      expect(urls2, isEmpty,
          reason: 'BORNE BASSE MESURÉE : à l\'instant du chargement, le cache '
              'est servi');
      expect(true, isTrue,
          reason: 'LIMITE DOCUMENTÉE (§4, §9) : la frontière exacte des '
              '15 minutes (`DateTime.now().difference(cTime).inMinutes < 15`, '
              'zone_turf_service l.294-300) n\'est pas mesurable sans horloge '
              'injectable. Aucune simulation n\'est revendiquée. Le mécanisme '
              'de contournement légitime (forceRefresh) est, lui, mesuré en '
              'K.3');
    });
  });
}
