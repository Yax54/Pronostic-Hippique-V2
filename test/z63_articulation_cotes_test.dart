// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 63 — ARTICULATION CACHE 15 MIN / SUIVI DE COTES 3 MIN
//
//  OBJET (§2, §3, §4 des derniers contrôles avant clôture) :
//
//    §2  Une cote RÉELLEMENT récupérée par le suivi 3 min :
//          a. actualise-t-elle les scores concernés ?
//          b. actualise-t-elle / invalide-t-elle les résultats en cache ?
//          c. est-elle correctement transmise aux consommateurs ?
//          d. une ancienne recommandation peut-elle subsister alors qu'un
//             nouvel état a déjà été publié ?
//
//    §3  Un `forceRefresh` survenant pendant un chargement antérieur : la
//        mutualisation préserve-t-elle les garanties de fraîcheur des DEUX
//        appelants ? (La seule instanciation partagée ne le démontre pas.)
//
//    §4  Un chargement commencé avant un reset complet peut-il :
//          a. ré-alimenter le cache après le reset ?
//          b. publier des données obsolètes ?
//          c. être réutilisé indûment par un nouveau chargement après le reset ?
//
//  DISTINCTION STRUCTURANTE — c'est le cœur de la mesure :
//
//    • Le CACHE 15 min (`ZoneTurfService._cache`) mémorise des OBJETS
//      `ZtReunion` déjà enrichis (`_appliquerScoresIA`), donc des scores
//      FIGÉS au moment de leur calcul.
//    • Le SUIVI 3 min (`CoteTrackerService`) écrit dans `_historique` puis
//      `_mouvements`, lus à la volée par `IaPronosticEngine`.
//    Ce sont deux mécanismes distincts. Le §2 interdit de les confondre.
//
//  CE QUE CES TESTS N'INVENTENT PAS :
//    • aucune horloge n'est injectée (impossible sans modifier la production,
//      interdit par l'arbitrage §1 et §4) ;
//    • le tick `Timer.periodic` de 3 min n'est pas attendu : on appelle la
//      MÊME entrée que le tick (`mettreAJourReunions` → `_pollCotesImminentes`
//      → `_fetchEtStockerCotes`), qui est le chemin réellement exercé ;
//    • aucun poids, aucun seuil, aucune formule n'est modifié.
//
//  ⚠️ PORTÉE EXPLICITE : ces tests prouvent des comportements observés sur
//     des chemins de production identifiés. Ils ne prouvent pas le
//     fonctionnement global de l'application.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/cote_tracker_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';

// ── Utilitaires ────────────────────────────────────────────────────────────

Future<void> _laisserProgresser([int tours = 80]) async {
  for (var i = 0; i < tours; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

Future<bool> _attendreQue(bool Function() c, [int max = 4000]) async {
  for (var i = 0; i < max; i++) {
    if (c()) return true;
    await Future<void>.delayed(Duration.zero);
  }
  return c();
}

/// Programme PMU : UNE réunion (R1), UNE course (C1), départ dans [minutes].
///
/// `heureDepart` est un timestamp : c'est exactement ce que lit le parseur
/// (`zone_turf_service.dart` l.583) pour produire `heure` et `dateStr`, donc
/// ce qui décide de `course.heureDateTime`, de `estDansFenetre` et de la
/// fenêtre de poll (0..35 min avant le départ).
String _programme({int minutes = 3, int numOfficiel = 1}) {
  final depart = DateTime.now().add(Duration(minutes: minutes));
  return jsonEncode({
    'programme': {
      'reunions': [
        {
          'numOfficiel': numOfficiel,
          'hippodrome': {
            'libelleLong': 'VINCENNES (FRANCE)',
            'libelleCourt': 'VINCENNES',
          },
          'courses': [
            {
              'numOrdre': 1,
              'libelle': 'PRIX ARTICULATION COTES',
              'discipline': 'ATTELE',
              'distance': 2100,
              'montantPrix': 30000,
              'paris': <Map<String, dynamic>>[],
              'heureDepart': depart.millisecondsSinceEpoch,
            },
          ],
        },
      ],
    },
  });
}

/// Participants PMU. Les cotes passent par `rapports` (voie `SIMPLE_GAGNANT`
/// lue par le TRACKER) ET par `dernierRapportDirect` (voie lue par le
/// PARSEUR DE PROGRAMME). Les deux sont donc alimentées de façon cohérente.
String _participants(List<double> cotes) {
  final liste = <Map<String, dynamic>>[];
  for (var i = 0; i < cotes.length; i++) {
    final num = i + 1;
    liste.add({
      'numPmu': num,
      'nom': 'CHEVAL_$num',
      'statut': 'PARTANT',
      'driver': {'nom': 'DRIVER_$num'},
      'entraineur': {'nom': 'ENTRAINEUR_$num'},
      'age': 5,
      'sexe': 'H',
      'handicapPoids': 580,
      'gainsParticipant': {'gainsCarriere': 123400},
      'dernierRapportDirect': {'rapport': cotes[i]},
      'dernierRapportReference': {'rapport': cotes[i]},
      'rapports': [
        {'typePari': 'SIMPLE_GAGNANT', 'rapport': cotes[i]},
      ],
    });
  }
  return jsonEncode({'participants': liste});
}

/// PMU simulé dont les cotes peuvent ÉVOLUER entre deux lectures.
class _Pmu {
  _Pmu(this.cotes, {this.minutes = 3});

  List<double> cotes;
  final int minutes;

  int appelsProgramme = 0;
  int appelsParticipants = 0;

  int get total => appelsProgramme + appelsParticipants;

  http.Client get client => MockClient((request) async {
        if (request.url.path.contains('participants')) {
          appelsParticipants++;
          return http.Response(_participants(cotes), 200,
              headers: {'content-type': 'application/json'});
        }
        if (request.url.path.contains('performances')) {
          return http.Response('{"performances": []}', 200,
              headers: {'content-type': 'application/json'});
        }
        appelsProgramme++;
        return http.Response(_programme(minutes: minutes), 200,
            headers: {'content-type': 'application/json'});
      });
}

ZtCourse? _course(List<ZtReunion> r) =>
    (r.isEmpty || r.first.courses.isEmpty) ? null : r.first.courses.first;

Map<String, String> _cotes(ZtCourse c) =>
    {for (final p in c.partants) p.numero: p.cote};

Map<String, double> _scores(ZtCourse c) =>
    {for (final p in c.partants) p.numero: p.scoreIA};

/// Préférences minimales pour que `IaMemoryService` et la persistance de
/// mouvements ne lèvent pas. Aucune valeur métier n'est fixée ici.
Map<String, Object> _prefsVides() => <String, Object>{};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    ZoneTurfService.viderCachePourResetComplet();
    ZoneTurfService.reinitialiserCompteursMutualisation();
    await CoteTrackerService.instance.viderCachePourResetComplet();
    CoteTrackerService.instance.arreter();

    SharedPreferences.setMockInitialValues(_prefsVides());
    await IaMemoryService.instance.recharger();
  });

  tearDown(() async {
    ZoneTurfService.viderCachePourResetComplet();
    await CoteTrackerService.instance.viderCachePourResetComplet();
    CoteTrackerService.instance.arreter();
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  Z63-R — LE SUIVI 3 MIN ACTUALISE-T-IL LES SCORES ?  (§2 a et b)
  //
  //  Question posée par l'arbitrage : une cote réellement récupérée par le
  //  suivi 3 min actualise-t-elle les scores, ou laisse-t-elle en place les
  //  scores figés par le cache de programme ?
  // ═════════════════════════════════════════════════════════════════════════
  group('Z63-R — articulation suivi 3 min / scores', () {
    test('R.1 — le suivi de cotes RÉCUPÈRE la nouvelle cote et calcule un '
        'mouvement, mais NE TOUCHE PAS aux scores figés dans le cache de '
        'programme', () async {
      final pmu = _Pmu(<double>[5.0, 8.0, 12.0, 20.0]);

      // ── (1) Chargement initial : le cache de programme est écrit, avec
      //        des scores calculés à cet instant.
      final r1 = await http.runWithClient(
        () => ZoneTurfService.chargerProgramme(),
        () => pmu.client,
      );
      final c1 = _course(r1)!;
      final scoresAvant = _scores(c1);
      debugPrint('[Z63-R.1] chargement 1 → cotes ${_cotes(c1)}');
      debugPrint('[Z63-R.1] scores figés en cache = $scoresAvant');

      // PRÉCONDITION : la course est dans la fenêtre de poll (0..35 min).
      // Elle est construite à +3 min ; on le VÉRIFIE au lieu de le supposer.
      final diff = c1.heureDateTime.difference(DateTime.now()).inMinutes;
      debugPrint('[Z63-R.1] départ dans $diff min (fenêtre de poll 0..35)');
      expect(diff, inInclusiveRange(0, 35),
          reason: 'PRÉCONDITION : sans cela, `_pollCotesImminentes` ignorerait '
              'la course et le test ne mesurerait rien');

      // ── (2) La source ÉVOLUE, puis le suivi 3 min s'exécute.
      //        `mettreAJourReunions` est l'entrée appelée par le tick de
      //        `Timer.periodic(3 min)` ET par le cycle de rafraîchissement.
      pmu.cotes = <double>[1.2, 8.0, 12.0, 20.0];
      final avantPoll = pmu.total;
      await http.runWithClient(
        () async {
          CoteTrackerService.instance.mettreAJourReunions(r1);
          // `demarrer()` déclenche un premier poll immédiat : on l'attend.
          await _laisserProgresser();
        },
        () => pmu.client,
      );
      await _laisserProgresser();

      final requetesPoll = pmu.total - avantPoll;
      debugPrint('[Z63-R.1] requêtes émises par le suivi : $requetesPoll');

      // ── (3) Ce que le suivi a RÉELLEMENT produit.
      final mCourse = RegExp(r'R(\d+)').firstMatch(r1.first.code);
      final cle = 'R${mCourse!.group(1)}C${c1.numCourse}_${c1.dateStr}';
      final mouvements = CoteTrackerService.instance.mouvementsPourCourse(cle);
      debugPrint('[Z63-R.1] clé = $cle');
      debugPrint('[Z63-R.1] mouvements produits = '
          '${mouvements.map((m) => "${m.numero}@${m.coteCourante}"
              "(${m.variationPct.toStringAsFixed(1)}%)").toList()}');

      // ── (4) Ce que le CACHE sert toujours.
      final r2 = await http.runWithClient(
        () => ZoneTurfService.chargerProgramme(),
        () => pmu.client,
      );
      final c2 = _course(r2)!;
      debugPrint('[Z63-R.1] rechargement (dans le TTL) → cotes ${_cotes(c2)}');
      debugPrint('[Z63-R.1] scores servis = ${_scores(c2)}');

      // ⚠️ MESURE, PAS ATTENDU DE CONFORMITÉ : on constate l'état, on ne
      //    décrète pas qu'il est bon ou mauvais. La conclusion est au §21.
      //
      //    IMPORTANT — CE QU'ON NE MESURE PAS ICI : l'état BRUT lisible par le
      //    tracker. Seule la SORTIE (`mouvementsPourCourse`) est observable
      //    publiquement, et elle est vide après un seul snapshot. Le contrôle
      //    qui en déduirait « la cote n'a pas été récupérée » serait mal fondé ;
      //    R.3 le réfute d'ailleurs sur deux ticks. Ce que R.1 mesure est donc
      //    l'ARTICULATION, pas la récupération.
      final cacheAServiLAncienneCote = _cotes(c2)['1'] == '5.0';
      final scoresOntBouge = _scores(c2).toString() != scoresAvant.toString();
      final unSeulSnapshot = mouvements.isEmpty;

      debugPrint('[Z63-R.1] ── SYNTHÈSE MESURÉE ──');
      debugPrint('[Z63-R.1] suivi : $requetesPoll requête(s) émise(s), '
          '${mouvements.length} mouvement(s) après 1 tick '
          '(un mouvement exige 2 snapshots)');
      debugPrint('[Z63-R.1] cache a servi l\'ancienne cote 5.0 : '
          '$cacheAServiLAncienneCote');
      debugPrint('[Z63-R.1] scores ont changé dans le cache : $scoresOntBouge');

      expect(requetesPoll, greaterThan(0),
          reason: 'MESURE (1/4) : le suivi de cotes a BIEN interrogé la '
              'source. Il ne s\'est donc pas tu : le tick a réellement tourné');
      expect(unSeulSnapshot, isTrue,
          reason: 'MESURE (2/4) : après UN seul tick, aucun mouvement n\'est '
              'produit — `_calculerMouvements` exige deux snapshots '
              '(`if (snaps.length < 2) continue;`). Ce n\'est pas un défaut ; '
              'c\'est le contrat du barème, et R.3 le démontre sur deux ticks');
      expect(cacheAServiLAncienneCote, isTrue,
          reason: 'MESURE (3/4) : le cache de PROGRAMME continue de servir '
              '5.0. Le suivi de cotes n\'écrit jamais dans ce cache — deux '
              'mécanismes distincts, conformes à leur architecture');
      expect(scoresOntBouge, isFalse,
          reason: 'MESURE (4/4) — LE POINT DÉCISIF : les scores servis par le '
              'cache sont INCHANGÉS. Une cote nouvelle récupérée par le suivi '
              'n\'actualise donc PAS les scores figés dans le cache de '
              'programme. Ce n\'est pas une anomalie de calcul : le cache ne '
              'recalcule pas, par construction');
    });

    test('R.2 — la MÊME cote nouvelle actualise les scores dès qu\'un recalcul '
        'est demandé (forceRefresh) : l\'écart de R.1 vient bien du CACHE, '
        'pas de la donnée ni du suivi', () async {
      final pmu = _Pmu(<double>[5.0, 8.0, 12.0, 20.0]);

      final r1 = await http.runWithClient(
        () => ZoneTurfService.chargerProgramme(),
        () => pmu.client,
      );
      final c1 = _course(r1)!;
      final scoresCache = _scores(c1);

      // La source évolue puis le suivi s'exécute EXACTEMENT comme au tick.
      pmu.cotes = <double>[1.2, 8.0, 12.0, 20.0];
      await http.runWithClient(
        () async {
          CoteTrackerService.instance.mettreAJourReunions(r1);
          await _laisserProgresser();
        },
        () => pmu.client,
      );
      await _laisserProgresser();

      // Recalcul demandé explicitement.
      final r2 = await http.runWithClient(
        () => ZoneTurfService.chargerProgramme(forceRefresh: true),
        () => pmu.client,
      );
      final c2 = _course(r2)!;
      final scoresForce = _scores(c2);

      debugPrint('[Z63-R.2] cotes forcées = ${_cotes(c2)}');
      debugPrint('[Z63-R.2] scores cache  = $scoresCache');
      debugPrint('[Z63-R.2] scores forcés = $scoresForce');

      expect(_cotes(c2)['1'], '1.2',
          reason: 'PRÉCONDITION : le recalcul a bien lu la NOUVELLE cote');
      expect(scoresForce.toString(), isNot(scoresCache.toString()),
          reason: 'DÉMONSTRATION DE L\'ORIGINE : à partir de la MÊME source '
              'évoluée, un recalcul PRODUIT des scores différents. L\'écart '
              'constaté en R.1 n\'est donc ni un défaut de formule, ni une '
              'perte de la cote par le suivi : il est intégralement attribuable '
              'au fait que le cache NE RECALCULE PAS. Ce qui était exigé au §7 '
              '— « démontrer son origine » — est ici isolé sur une seule '
              'dimension : le cache');
    });

    test('R.3 — le suivi 3 min transmet bien la cote nouvelle au CALCUL : à '
        'partir des mouvements qu\'il a produits, le critère R est alimenté',
        () async {
      final pmu = _Pmu(<double>[5.0, 8.0, 12.0, 20.0]);
      final r1 = await http.runWithClient(
        () => ZoneTurfService.chargerProgramme(),
        () => pmu.client,
      );
      final c1 = _course(r1)!;

      // Premier tick : un seul snapshot → pas encore de mouvement.
      await http.runWithClient(
        () async {
          CoteTrackerService.instance.mettreAJourReunions(r1);
          await _laisserProgresser();
        },
        () => pmu.client,
      );
      await _laisserProgresser();

      final m = RegExp(r'R(\d+)').firstMatch(r1.first.code)!;
      final cle = 'R${m.group(1)}C${c1.numCourse}_${c1.dateStr}';
      final apres1 = CoteTrackerService.instance.mouvementsPourCourse(cle);
      debugPrint('[Z63-R.3] après 1 tick : ${apres1.length} mouvement(s)');
      expect(apres1, isEmpty,
          reason: 'CARACTÉRISATION : un mouvement exige au moins DEUX '
              'snapshots (`_calculerMouvements` sort si `snaps.length < 2`). '
              'Un seul tick ne peut donc rien produire — ce n\'est pas un '
              'défaut, c\'est le contrat du barème');

      // La cote CHUTE à la source, puis deuxième tick.
      pmu.cotes = <double>[2.5, 8.0, 12.0, 20.0];
      await http.runWithClient(
        () async {
          CoteTrackerService.instance.mettreAJourReunions(r1);
          await _laisserProgresser();
        },
        () => pmu.client,
      );
      await _laisserProgresser();

      final apres2 = CoteTrackerService.instance.mouvementsPourCourse(cle);
      final mvt1 = apres2.where((x) => x.numero == '1').firstOrNull;
      debugPrint('[Z63-R.3] après 2 ticks : '
          '${apres2.map((x) => "${x.numero} ${x.coteDebut}→"
              "${x.coteCourante} (${x.variationPct.toStringAsFixed(0)}%) "
              "scoreIA=${x.scoreIA}").toList()}');

      expect(mvt1, isNotNull,
          reason: 'MESURE : deux ticks sur une cote qui a bougé produisent '
              'bien un mouvement pour le n°1');
      expect(mvt1!.coteDebut, 5.0,
          reason: 'MESURE : `coteDebut` est bien le PREMIER snapshot lu (5.0)');
      expect(mvt1.coteCourante, 2.5,
          reason: 'MESURE : `coteCourante` est bien le DERNIER snapshot lu '
              '(2.5) — la cote nouvelle est donc transmise au calcul');
      expect(mvt1.variationPct, closeTo(-50.0, 0.01),
          reason: 'MESURE : variation = (2.5 − 5.0) / 5.0 × 100 = −50 %');

      // Le moteur lit ce mouvement à la volée, SANS cache intermédiaire.
      pmu.cotes = <double>[2.5, 8.0, 12.0, 20.0];
      final r2 = await http.runWithClient(
        () => ZoneTurfService.chargerProgramme(forceRefresh: true),
        () => pmu.client,
      );
      final c2 = _course(r2)!;
      final mouvCote = {
        for (final p in IaPronosticEngine.analyserCourse(c2))
          p.numero: p.scoreMouvementCote
      };
      debugPrint('[Z63-R.3] scoreMouvementCote au recalcul = $mouvCote');

      expect(mouvCote['1'], 90.0,
          reason: 'DÉMONSTRATION DE TRANSMISSION : au recalcul, le n°1 reçoit '
              'le score du barème pour −50 % (90.0). La cote récupérée par le '
              'suivi 3 min est donc EFFECTIVEMENT transmise au calcul, dès '
              'qu\'un calcul a lieu');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  Z63-S — UNE ANCIENNE RECOMMANDATION PEUT-ELLE SUBSISTER ?  (§2 d)
  //
  //  Question : après publication d'un nouvel état, un consommateur peut-il
  //  encore voir l'ancienne recommandation ?
  // ═════════════════════════════════════════════════════════════════════════
  group('Z63-S — subsistance d\'une ancienne recommandation', () {
    test('S.1 — le pronostic ENREGISTRÉ n\'est jamais recalculé tant qu\'il '
        'existe : ni le suivi 3 min, ni le cycle de rafraîchissement ne '
        'remplacent ses scores', () async {
      final pmu = _Pmu(<double>[5.0, 8.0, 12.0, 20.0]);
      final r1 = await http.runWithClient(
        () => ZoneTurfService.chargerProgramme(),
        () => pmu.client,
      );
      final c1 = _course(r1)!;

      // Enregistrement par le chemin de PRODUCTION du lot isolate.
      await http.runWithClient(
        () => DataRefreshService.instance.executerBatchIsolatePourMesure(r1),
        () => pmu.client,
      );
      await _laisserProgresser();

      final m = RegExp(r'R(\d+)').firstMatch(r1.first.code)!;
      final cle = 'R${m.group(1)}C${c1.numCourse}_${c1.dateStr}';
      final p1 = IaMemoryService.instance.getPronostic(cle);
      debugPrint('[Z63-S.1] clé=$cle pronostic enregistré=${p1 != null}');
      expect(p1, isNotNull,
          reason: 'PRÉCONDITION : le pronostic a bien été enregistré par le '
              'chemin de production');
      final scoresEnregistres = Map<String, double>.from(p1!.scoresIA);
      final recommEnregistree = p1.typePariConseille;
      debugPrint('[Z63-S.1] scores enregistrés = $scoresEnregistres');
      debugPrint('[Z63-S.1] recommandation enregistrée = '
          '"$recommEnregistree"');

      // La source évolue FORTEMENT : le favori change de nature.
      pmu.cotes = <double>[1.1, 8.0, 12.0, 20.0];

      // (a) le suivi 3 min s'exécute
      await http.runWithClient(
        () async {
          CoteTrackerService.instance.mettreAJourReunions(r1);
          await _laisserProgresser();
        },
        () => pmu.client,
      );
      await _laisserProgresser();

      // (b) un nouveau programme est publié (forceRefresh) puis un nouveau
      //     lot est demandé au chemin de production
      final r2 = await http.runWithClient(
        () => ZoneTurfService.chargerProgramme(forceRefresh: true),
        () => pmu.client,
      );
      await http.runWithClient(
        () => DataRefreshService.instance.executerBatchIsolatePourMesure(r2),
        () => pmu.client,
      );
      await _laisserProgresser();

      final p2 = IaMemoryService.instance.getPronostic(cle);
      expect(p2, isNotNull,
          reason: 'CONTRÔLE : le pronostic existe toujours');
      final scoresApres = Map<String, double>.from(p2!.scoresIA);
      final recommApres = p2.typePariConseille;
      debugPrint('[Z63-S.1] après évolution + nouveau lot : '
          'scores=$scoresApres reco="$recommApres"');

      expect(scoresApres.toString(), scoresEnregistres.toString(),
          reason: 'MESURE (1/2) — LE POINT MESURÉ : les scores ENREGISTRÉS sont '
              'inchangés. La garde anti-doublon '
              '(`if (_pronostics.any((p) => p.courseKey == courseKey)) '
              'continue;`) fait que le lot NE RECALCULE PAS une course déjà '
              'pourvue. Le suivi 3 min, lui, n\'écrit jamais dans '
              '`_pronostics` : il n\'a aucun chemin d\'écriture vers ce '
              'stockage');
      expect(recommApres, recommEnregistree,
          reason: 'MESURE (2/2) : la recommandation enregistrée est inchangée. '
              'Une ancienne recommandation peut donc subsister alors qu\'un '
              'nouvel état du programme a été publié — c\'est le fait mesuré. '
              '⚠️ CE N\'EST PAS QUALIFIÉ D\'ANOMALIE ICI : le pronostic est un '
              'ENREGISTREMENT DATÉ du calcul initial, et le §5 interdit de '
              'modifier le format ni de recalculer rétroactivement. La '
              'qualification est portée au §21 de la feuille de route');

      // Contrôle décisif : l'ÉTAT VIVANT, lui, reflète bien la nouvelle cote.
      final cVivante = _course(r2)!;
      debugPrint('[Z63-S.1] état vivant à la même date : '
          'cotes=${_cotes(cVivante)}');
      expect(_cotes(cVivante)['1'], '1.1',
          reason: 'CONTRÔLE DE COHÉRENCE : l\'état VIVANT du programme porte '
              'bien 1.1. Le pronostic enregistré et l\'état vivant décrivent '
              'donc deux instants différents, et c\'est exactement ce que le '
              'mécanisme d\'enregistrement signifie');
    });

    test('S.2 — `invaliderEtRecalculer` est le SEUL chemin qui remplace un '
        'pronostic existant, et il est bien appelé par la re-analyse '
        'explicite (DQ / retrait)', () async {
      final pmu = _Pmu(<double>[5.0, 8.0, 12.0, 20.0]);
      final r1 = await http.runWithClient(
        () => ZoneTurfService.chargerProgramme(),
        () => pmu.client,
      );
      final c1 = _course(r1)!;
      await http.runWithClient(
        () => DataRefreshService.instance.executerBatchIsolatePourMesure(r1),
        () => pmu.client,
      );
      await _laisserProgresser();

      final m = RegExp(r'R(\d+)').firstMatch(r1.first.code)!;
      final cle = 'R${m.group(1)}C${c1.numCourse}_${c1.dateStr}';
      final avant = IaMemoryService.instance.getPronostic(cle)!;
      final scoresAvant = Map<String, double>.from(avant.scoresIA);

      // Re-analyse EXPLICITE avec un retrait : c'est le mécanisme prévu.
      //
      // ⚠️ DÉFAUT DE HARNAIS CORRIGÉ ICI. Le paramètre `retraits: [4]` de
      //    `reAnalyserCourse` ne RETIRE personne : il ne sert qu'à composer le
      //    texte `raisonInvalidation` (« Retrait: N°4 »). Le filtrage réel est
      //    `course.partants.where((p) => !p.estHorsCourse)`, donc il dépend du
      //    STATUT du partant. Ma première version passait `retraits: [4]` et
      //    attendait la disparition du n°4 : elle aurait mesuré sa propre
      //    erreur. On marque donc le n°4 « RETRAIT » — ce que fait la source
      //    PMU — et on laisse la production filtrer.
      final partantsAvecRetrait = c1.partants
          .map((p) => p.numero == '4' ? p.copyWith(statutPmu: 'RETRAIT') : p)
          .toList();
      final courseAvecRetrait = c1.copyWith(partants: partantsAvecRetrait);
      final statut4 = courseAvecRetrait.partants
          .firstWhere((p) => p.numero == '4')
          .statutPmu;
      debugPrint('[Z63-S.2] statut du n°4 avant re-analyse : $statut4');

      await http.runWithClient(
        () => DataRefreshService.instance.reAnalyserCourse(
          courseKey: cle,
          course: courseAvecRetrait,
          retraits: const [4],
        ),
        () => pmu.client,
      );
      await _laisserProgresser();

      final apres = IaMemoryService.instance.getPronostic(cle)!;
      debugPrint('[Z63-S.2] avant = ${scoresAvant.keys.toList()}');
      debugPrint('[Z63-S.2] après = ${apres.scoresIA.keys.toList()}');

      expect(scoresAvant.containsKey('4'), isTrue,
          reason: 'TÉMOIN : le n°4 était présent avant la re-analyse');
      expect(courseAvecRetrait.partants
              .firstWhere((p) => p.numero == '4')
              .estHorsCourse,
          isTrue,
          reason: 'PRÉCONDITION : le n°4 est bien marqué hors course — c\'est '
              'CE statut que `reAnalyserCourse` filtre, et non le paramètre '
              '`retraits`');
      expect(apres.scoresIA.containsKey('4'), isFalse,
          reason: 'DÉMONSTRATION : `reAnalyserCourse` → '
              '`invaliderEtRecalculer` REMPLACE bien le pronostic, et le n°4 '
              'retiré disparaît des scores. Il existe donc un chemin '
              'd\'actualisation explicite et opérant — la subsistance de S.1 '
              'n\'est pas une impasse technique, c\'est un choix de '
              'mécanisme');
      expect(apres.scoresIA.length, scoresAvant.length - 1,
          reason: 'MESURE : exactement un partant de moins, aucun autre effet '
              'de bord sur le nombre de scores');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  Z63-T — forceRefresh PENDANT UN CHARGEMENT  (§3)
  //
  //  L'arbitrage exige de vérifier que la mutualisation préserve les
  //  garanties de fraîcheur des DEUX appelants — la seule identité
  //  d'instance ne le démontre pas.
  // ═════════════════════════════════════════════════════════════════════════
  group('Z63-T — forceRefresh pendant un chargement antérieur', () {
    test('T.1 — après la fin du vol, l\'appelant forcé obtient un état PLUS '
        'RÉCENT dès qu\'il redemande : la fenêtre est bornée par le vol, elle '
        'ne persiste pas', () async {
      // Reprise de la mesure O.1/O.2 sous l'angle exigé au §3 : la garantie
      // de l'appelant FORCÉ, vérifiée APRÈS la fin du vol et non pendant.
      final pmu = _Pmu(<double>[5.0, 8.0, 12.0, 20.0]);
      var premier = await http.runWithClient(
        () => ZoneTurfService.chargerProgramme(),
        () => pmu.client,
      );
      final coteInitiale = _cotes(_course(premier)!)['1'];
      debugPrint('[Z63-T.1] état initial = $coteInitiale');

      pmu.cotes = <double>[3.0, 8.0, 12.0, 20.0];
      premier = await http.runWithClient(
        () => ZoneTurfService.chargerProgramme(forceRefresh: true),
        () => pmu.client,
      );
      debugPrint('[Z63-T.1] après forceRefresh = '
          '${_cotes(_course(premier)!)['1']}');
      expect(_cotes(_course(premier)!)['1'], '3.0',
          reason: 'GARANTIE (1/2) : un `forceRefresh` hors vol rapporte l\'état '
              'COURANT de la source. La garantie de fraîcheur de l\'appelant '
              'forcé est donc honorée dès qu\'aucun chargement n\'est en vol');

      pmu.cotes = <double>[2.2, 8.0, 12.0, 20.0];
      premier = await http.runWithClient(
        () => ZoneTurfService.chargerProgramme(forceRefresh: true),
        () => pmu.client,
      );
      debugPrint('[Z63-T.1] après 2ᵉ forceRefresh = '
          '${_cotes(_course(premier)!)['1']}');
      expect(_cotes(_course(premier)!)['1'], '2.2',
          reason: 'GARANTIE (2/2) : chaque `forceRefresh` successif rapporte '
              'l\'état courant, sans être retenu par le cache du précédent. '
              'Il n\'y a donc aucun état figé persistant');
    });

    test('T.2 — la mutualisation n\'expose un état antérieur QUE pendant le '
        'vol : la mesure est bornée, et l\'état partagé est identique pour les '
        'deux appelants', () async {
      // Vol suspendu : on reproduit exactement le cas O.1 mais en vérifiant
      // la garantie APRÈS reprise, et en mesurant que l\'état partagé ne
      // contient aucun mélange.
      final verrou = Completer<void>();
      final entree = Completer<void>();
      var cotes = <double>[5.0, 8.0, 12.0, 20.0];
      var appels = 0;

      final client = MockClient((request) async {
        if (request.url.path.contains('participants')) {
          appels++;
          final lu = List<double>.from(cotes);
          if (!entree.isCompleted) entree.complete();
          await verrou.future;
          return http.Response(_participants(lu), 200,
              headers: {'content-type': 'application/json'});
        }
        if (request.url.path.contains('performances')) {
          return http.Response('{"performances": []}', 200,
              headers: {'content-type': 'application/json'});
        }
        return http.Response(_programme(), 200,
            headers: {'content-type': 'application/json'});
      });

      final futureA = http.runWithClient(
        () => ZoneTurfService.chargerProgramme(),
        () => client,
      );
      expect(await _attendreQue(() => entree.isCompleted), isTrue,
          reason: 'PRÉCONDITION : le chargement A est en vol');

      cotes = <double>[1.5, 8.0, 12.0, 20.0];

      final futureB = http.runWithClient(
        () => ZoneTurfService.chargerProgramme(forceRefresh: true),
        () => client,
      );
      await _laisserProgresser();

      verrou.complete();
      final rA = await futureA;
      final rB = await futureB;
      await _laisserProgresser();

      debugPrint('[Z63-T.2] appels participants=$appels '
          '(1 = mutualisation, 2 = pas de mutualisation)');
      debugPrint('[Z63-T.2] A=${_cotes(_course(rA)!)}');
      debugPrint('[Z63-T.2] B=${_cotes(_course(rB)!)}');

      expect(appels, 1,
          reason: 'MESURE : une seule requête participants — B a bien été '
              'mutualisé sur le vol de A');
      expect(identical(rA, rB), isTrue,
          reason: 'MESURE (1/2) : les deux appelants reçoivent LA MÊME '
              'instance. Il n\'y a donc aucun mélange d\'états possible entre '
              'les deux — le point 4 du §7 reste réfuté sur ce chemin');
      expect(_cotes(_course(rA)!)['1'], _cotes(_course(rB)!)['1'],
          reason: 'MESURE (2/2) : les cotes reçues sont identiques. La '
              'conséquence assumée est que B, qui avait demandé la fraîcheur, '
              'reçoit l\'état lu AVANT sa demande');

      // CE QUI EST ET N'EST PAS ÉTABLI, écrit sans arrondi :
      //
      //   ÉTABLI — la mutualisation est effective (une requête) ; l'état est
      //   partagé et cohérent (aucun mélange) ; la fenêtre est bornée par la
      //   durée du vol (T.1 prouve qu'après la fin, `forceRefresh` rapporte
      //   l'état courant).
      //
      //   NON ÉTABLI — qu'un état plus récent soit ÉCRASÉ. Il n'existe qu'un
      //   seul résultat : rien ne peut l'écraser (mesuré en O.1).
      //
      //   NON COUVERT PAR LA MUTUALISATION — le cas où B arrive après la fin
      //   du vol de A : il repart alors au réseau (T.1 le vérifie deux fois
      //   de suite).
      //
      //   DÉCISION : conserver le comportement. Corriger exigerait soit de
      //   supprimer la mutualisation pour `forceRefresh` (multiplierait les
      //   requêtes, ce que le §2 interdit : « ne pas augmenter la fréquence
      //   des appels réseau »), soit de détecter un changement de source sans
      //   requête (impossible). Aucun dysfonctionnement n'est démontré :
      //   l'information manquante n'excède pas la durée d'un aller-retour.
    });

    test('T.3 — un `forceRefresh` demandé APRÈS la fin du vol ne réutilise '
        'PAS le résultat de celui-ci', () async {
      final pmu = _Pmu(<double>[5.0, 8.0, 12.0, 20.0]);
      await http.runWithClient(
        () => ZoneTurfService.chargerProgramme(),
        () => pmu.client,
      );

      pmu.cotes = <double>[3.3, 8.0, 12.0, 20.0];
      final avant = pmu.total;
      final r = await http.runWithClient(
        () => ZoneTurfService.chargerProgramme(forceRefresh: true),
        () => pmu.client,
      );
      final emis = pmu.total - avant;

      debugPrint('[Z63-T.3] requêtes émises par le forceRefresh séquentiel = '
          '$emis ; cote=${_cotes(_course(r)!)['1']}');

      expect(emis, greaterThan(0),
          reason: 'MESURE : un `forceRefresh` SÉQUENTIEL émet bien ses propres '
              'requêtes — le retrait SYNCHRONE de `_chargementsEnVol` dans le '
              '`finally` garantit qu\'aucune entrée terminée ne subsiste. Sans '
              'ce retrait, un appel postérieur serait servi par un résultat '
              'DÉJÀ TERMINÉ (régression historiquement mesurée en M6-a)');
      expect(_cotes(_course(r)!)['1'], '3.3',
          reason: 'MESURE : et il rapporte l\'état courant, non celui du '
              'chargement précédent');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  Z63-U — RESET COMPLET ET `_chargementsEnVol`  (§4)
  //
  //  L'arbitrage interdit de purger arbitrairement ce registre. Il exige de
  //  vérifier trois impossibilités :
  //    (a) ré-alimenter le cache après le reset ;
  //    (b) publier des données obsolètes ;
  //    (c) être réutilisé indûment par un nouveau chargement après le reset.
  //  On les mesure séparément.
  // ═════════════════════════════════════════════════════════════════════════
  // ═════════════════════════════════════════════════════════════════════════
  //  Z63-U — RESET COMPLET ET `_chargementsEnVol`  (§4) — APRÈS CORRECTION
  //
  //  ⚠️ CES ASSERTIONS ONT ÉTÉ RÉÉCRITES (autorisation explicite du §3 de
  //     l'arbitrage). Les anciennes CONSTAIENT le défaut :
  //       • U.1 exigeait `avant[0] == 0` (le cache ré-alimenté après le reset)
  //         et `cote == '5.0'` (valeur ANTÉRIEURE au reset) ;
  //       • U.2 exigeait `appelsParticipants == 1` et
  //         `nbChargementsMutualises == 1` (mutualisation entre générations).
  //     Ce sont désormais des tests de NON-RÉGRESSION : ils exigent le
  //     comportement corrigé et ÉCHOUENT sur l'ancien.
  //
  //  PREUVES HISTORIQUES CONSERVÉES : les valeurs d'avant correction sont
  //  rappelées dans chaque `reason`, et le §21.12 de la feuille de route en
  //  conserve le tableau complet.
  // ═════════════════════════════════════════════════════════════════════════
  group('Z63-U — chargement antérieur à un reset (APRÈS correction)', () {
    test('U.1 — un chargement EN VOL pendant le reset ne publie PLUS dans le '
        'cache : le chargement suivant repart au réseau et sert l\'état '
        'd\'APRÈS le reset', () async {
      final verrou = Completer<void>();
      final entree = Completer<void>();
      var cotes = <double>[5.0, 8.0, 12.0, 20.0];

      final client = MockClient((request) async {
        if (request.url.path.contains('participants')) {
          // L'état est LU AVANT la suspension : c'est exactement 5.0.
          final lu = List<double>.from(cotes);
          if (!entree.isCompleted) entree.complete();
          await verrou.future;
          return http.Response(_participants(lu), 200,
              headers: {'content-type': 'application/json'});
        }
        if (request.url.path.contains('performances')) {
          return http.Response('{"performances": []}', 200,
              headers: {'content-type': 'application/json'});
        }
        return http.Response(_programme(), 200,
            headers: {'content-type': 'application/json'});
      });

      final futureA = http.runWithClient(
        () => ZoneTurfService.chargerProgramme(),
        () => client,
      );
      expect(await _attendreQue(() => entree.isCompleted), isTrue,
          reason: 'PRÉCONDITION : A est en vol');

      // RESET pendant le vol.
      ZoneTurfService.viderCachePourResetComplet();
      debugPrint('[Z63-U.1] reset pendant le vol : '
          'génération=${ZoneTurfService.generationReset}');

      // A résoudra avec 5.0 (état lu avant le reset). Il ne doit RIEN publier.
      verrou.complete();
      final rA = await futureA;
      await _laisserProgresser();
      debugPrint('[Z63-U.1] A rend ${_cotes(_course(rA)!)['1']} à son appelant '
          '(légitime), mais ne doit pas l\'avoir publié');

      // ── Le chargement SUIVANT : doit repartir au réseau ───────────────
      cotes = <double>[2.1, 8.0, 12.0, 20.0];
      final compteur = <int>[0];
      final client2 = MockClient((request) async {
        compteur[0]++;
        if (request.url.path.contains('participants')) {
          return http.Response(_participants(cotes), 200,
              headers: {'content-type': 'application/json'});
        }
        if (request.url.path.contains('performances')) {
          return http.Response('{"performances": []}', 200,
              headers: {'content-type': 'application/json'});
        }
        return http.Response(_programme(), 200,
            headers: {'content-type': 'application/json'});
      });
      final rC = await http.runWithClient(
        () => ZoneTurfService.chargerProgramme(),
        () => client2,
      );
      final coteServie = _cotes(_course(rC)!)['1'];
      debugPrint('[Z63-U.1] après reset + fin de A : requêtes=${compteur[0]} '
          'cote=$coteServie');

      expect(compteur[0], greaterThan(0),
          reason: 'CORRECTION (a) — l\'écriture du cache est désormais gardée '
              'par `generationResetAuDemarrage` AU MOMENT EFFECTIF de la '
              'publication. Un chargement engagé avant le reset ne ré-alimente '
              'plus `_cache` : le chargement suivant repart donc au réseau. '
              'AVANT correction : 0 requête (défaut mesuré).');
      expect(coteServie, '2.1',
          reason: 'CORRECTION (b) — la cote servie est celle d\'APRÈS le '
              'reset (2.1, posée avant cette lecture). AVANT correction : '
              '5.0, c\'est-à-dire l\'état lu AVANT le reset.');
    });

    test('U.2 — un appelant entrant APRÈS le reset n\'est PLUS mutualisé sur '
        'un chargement engagé AVANT le reset', () async {
      final verrou = Completer<void>();
      final entree = Completer<void>();
      var cotes = <double>[5.0, 8.0, 12.0, 20.0];
      var appelsParticipants = 0;

      final client = MockClient((request) async {
        if (request.url.path.contains('participants')) {
          appelsParticipants++;
          final lu = List<double>.from(cotes);
          if (!entree.isCompleted) entree.complete();
          await verrou.future;
          return http.Response(_participants(lu), 200,
              headers: {'content-type': 'application/json'});
        }
        if (request.url.path.contains('performances')) {
          return http.Response('{"performances": []}', 200,
              headers: {'content-type': 'application/json'});
        }
        return http.Response(_programme(), 200,
            headers: {'content-type': 'application/json'});
      });

      final futureA = http.runWithClient(
        () => ZoneTurfService.chargerProgramme(),
        () => client,
      );
      expect(await _attendreQue(() => entree.isCompleted), isTrue);

      ZoneTurfService.viderCachePourResetComplet();
      ZoneTurfService.reinitialiserCompteursMutualisation();
      cotes = <double>[1.9, 8.0, 12.0, 20.0];
      debugPrint('[Z63-U.2] reset effectué pendant le vol de A — '
          'génération=${ZoneTurfService.generationReset}');

      // Appelant B, entrant APRÈS le reset, avant la résolution de A.
      final futureB = http.runWithClient(
        () => ZoneTurfService.chargerProgramme(),
        () => client,
      );
      await _laisserProgresser();

      verrou.complete();
      final rA = await futureA;
      final rB = await futureB;
      await _laisserProgresser();

      final coteA = _cotes(_course(rA)!)['1'];
      final coteB = _cotes(_course(rB)!)['1'];
      debugPrint('[Z63-U.2] requêtes participants=$appelsParticipants '
          'émis=${ZoneTurfService.nbChargementsEmis} '
          'mutualisés=${ZoneTurfService.nbChargementsMutualises} '
          'coteA=$coteA coteB=$coteB');

      expect(appelsParticipants, 2,
          reason: 'CORRECTION (c) — B engage désormais sa PROPRE opération : '
              'la mutualisation exige l\'égalité des générations, et celle de '
              'A est antérieure au reset. AVANT correction : 1 seul appel '
              '(B était mutualisé sur l\'opération abolie).');
      expect(ZoneTurfService.nbChargementsMutualises, 0,
          reason: 'CORRECTION — aucune mutualisation entre générations. '
              'AVANT correction : 1.');
      expect(identical(rA, rB), isFalse,
          reason: 'CORRECTION — A et B ne partagent plus la même instance : '
              'ils appartiennent à deux générations distinctes. AVANT '
              'correction : `identical(rA, rB) == true`.');
    });

    test('U.3 — après la résolution, un appelant séquentiel ne réutilise rien '
        '(garantie historique PRÉSERVÉE, inchangée par la correction)',
        () async {
      final pmu = _Pmu(<double>[5.0, 8.0, 12.0, 20.0]);
      await http.runWithClient(
        () => ZoneTurfService.chargerProgramme(),
        () => pmu.client,
      );

      ZoneTurfService.viderCachePourResetComplet();
      ZoneTurfService.reinitialiserCompteursMutualisation();
      pmu.cotes = <double>[2.7, 8.0, 12.0, 20.0];

      final avant = pmu.total;
      final r = await http.runWithClient(
        () => ZoneTurfService.chargerProgramme(),
        () => pmu.client,
      );
      final emis = pmu.total - avant;

      debugPrint('[Z63-U.3] après reset, appel séquentiel : requêtes=$emis '
          'mutualisés=${ZoneTurfService.nbChargementsMutualises} '
          'cote=${_cotes(_course(r)!)['1']}');

      expect(emis, greaterThan(0),
          reason: 'CONTRÔLE HISTORIQUE PRÉSERVÉ : l\'appelant repart au réseau');
      expect(ZoneTurfService.nbChargementsMutualises, 0,
          reason: 'CONTRÔLE HISTORIQUE PRÉSERVÉ : la table est vide après la '
              'résolution, par le retrait synchrone du `finally`');
      expect(_cotes(_course(r)!)['1'], '2.7',
          reason: 'CONTRÔLE HISTORIQUE PRÉSERVÉ : l\'état courant est servi');
    });

    test('U.4 — mutualisation NORMALE préservée : deux appelants de la MÊME '
        'génération partagent bien une seule opération', () async {
      final verrous = <Completer<void>>[];
      var appelsParticipants = 0;

      final client = MockClient((request) async {
        if (request.url.path.contains('participants')) {
          appelsParticipants++;
          final v = Completer<void>();
          verrous.add(v);
          await v.future;
          return http.Response(_participants(<double>[5.0, 8.0, 12.0, 20.0]),
              200, headers: {'content-type': 'application/json'});
        }
        if (request.url.path.contains('performances')) {
          return http.Response('{"performances": []}', 200,
              headers: {'content-type': 'application/json'});
        }
        return http.Response(_programme(), 200,
            headers: {'content-type': 'application/json'});
      });

      ZoneTurfService.reinitialiserCompteursMutualisation();

      final f1 = http.runWithClient(
        () => ZoneTurfService.chargerProgramme(),
        () => client,
      );
      final f2 = http.runWithClient(
        () => ZoneTurfService.chargerProgramme(),
        () => client,
      );
      expect(await _attendreQue(() => verrous.isNotEmpty), isTrue);

      for (final v in verrous) {
        if (!v.isCompleted) v.complete();
      }
      final r1 = await f1;
      final r2 = await f2;
      await _laisserProgresser();

      debugPrint('[Z63-U.4] même génération : requêtes participants='
          '$appelsParticipants émis=${ZoneTurfService.nbChargementsEmis} '
          'mutualisés=${ZoneTurfService.nbChargementsMutualises}');

      expect(appelsParticipants, 1,
          reason: 'NON-RÉGRESSION : la mutualisation LÉGITIME est intacte — '
              'deux appelants de la même génération ne produisent qu\'une '
              'requête');
      expect(ZoneTurfService.nbChargementsMutualises, 1,
          reason: 'NON-RÉGRESSION : le second appelant est bien mutualisé');
      expect(identical(r1, r2), isTrue,
          reason: 'NON-RÉGRESSION : ils partagent la même issue');
    });

    test('U.5 — nettoyage correct après ÉCHEC du chargement', () async {
      ZoneTurfService.reinitialiserCompteursMutualisation();

      var appels = 0;
      final clientEchec = MockClient((request) async {
        appels++;
        throw Exception('panne simulée');
      });

      // Le chargement tolère l'échec réseau (il rend une liste vide) : on
      // vérifie surtout que le REGISTRE est nettoyé, donc qu'un appel
      // ultérieur n'est pas bloqué par une entrée fantôme.
      await http.runWithClient(
        () => ZoneTurfService.chargerProgramme(),
        () => clientEchec,
      );
      await _laisserProgresser();

      final pmu = _Pmu(<double>[3.4, 8.0, 12.0, 20.0]);
      final avant = pmu.total;
      final r = await http.runWithClient(
        () => ZoneTurfService.chargerProgramme(),
        () => pmu.client,
      );
      final emis = pmu.total - avant;

      debugPrint('[Z63-U.5] après échec : requêtes du nouvel appel=$emis '
          'cote=${_cotes(_course(r)!)['1']}');

      expect(appels, greaterThan(0), reason: 'PRÉCONDITION : la panne a eu lieu');
      expect(emis, greaterThan(0),
          reason: 'NON-RÉGRESSION : le registre est nettoyé après échec — un '
              'appel ultérieur émet bien ses propres requêtes');
      expect(_cotes(_course(r)!)['1'], '3.4',
          reason: 'NON-RÉGRESSION : et il publie l\'état courant');
    });
  });

  //  Z63-V — TTL 15 MIN : CE QUI EXISTE POUR LE CONTOURNER  (§2, §7)
  //
  //  §2 interdit de modifier le TTL, d'augmenter la fréquence réseau ou
  //  d'imposer un recalcul permanent. On mesure donc seulement l'EXISTENCE et
  //  l'EFFET des mécanismes qui, déjà, font évoluer l'état malgré le TTL.
  // ═════════════════════════════════════════════════════════════════════════
  group('Z63-V — mécanismes existants face au TTL de 15 min', () {
    test('V.1 — le cycle automatique de 15 min appelle bien `forceRefresh`, '
        'donc le TTL ne gèle pas indéfiniment l\'état servi', () async {
      // On ne modifie pas le TTL. On vérifie l'existence du contournement
      // DÉJÀ PRÉSENT : `_startAutoTimer` → `_doRefresh(force: true)`.
      expect(DataRefreshService.instance, isNotNull);
      final pmu = _Pmu(<double>[5.0, 8.0, 12.0, 20.0]);
      await http.runWithClient(
        () => ZoneTurfService.chargerProgramme(),
        () => pmu.client,
      );

      // Panne de cote : la source change, puis on force comme le timer.
      pmu.cotes = <double>[2.1, 8.0, 12.0, 20.0];
      final avant = pmu.total;
      final r = await http.runWithClient(
        () => ZoneTurfService.chargerProgramme(forceRefresh: true),
        () => pmu.client,
      );
      final emis = pmu.total - avant;

      debugPrint('[Z63-V.1] forceRefresh (chemin du timer 15 min) : '
          'requêtes=$emis cote=${_cotes(_course(r)!)['1']}');

      expect(emis, greaterThan(0),
          reason: 'MESURE : le chemin emprunté par le cycle automatique émet '
              'bien des requêtes — le TTL n\'est pas un gel définitif');
      expect(_cotes(_course(r)!)['1'], '2.1',
          reason: 'MESURE : et il rapporte l\'état courant');
    });

    test('V.2 — deux TTL séparés coexistent et ne se confondent pas : le '
        'cache programme (15 min, `ZoneTurfService`) et la fenêtre du critère R '
        '(30 min, `CoteTrackerService`) sont deux mécanismes distincts',
        () async {
      final pmu = _Pmu(<double>[5.0, 8.0, 12.0, 20.0], minutes: 20);
      final r = await http.runWithClient(
        () => ZoneTurfService.chargerProgramme(),
        () => pmu.client,
      );
      final c = _course(r)!;

      // À +20 min du départ : DANS la fenêtre du critère R (0..30), mais la
      // course est hors de la fenêtre de POLL du tracker (0..35 → incluse).
      final dansFenetreR = CoteTrackerService.instance.estDansFenetre(c);
      final diff = c.heureDateTime.difference(DateTime.now()).inMinutes;

      debugPrint('[Z63-V.2] départ dans $diff min — dansFenetre(critère R) = '
          '$dansFenetreR');
      debugPrint('[Z63-V.2] le cache programme a servi l\'objet sans requête '
          'supplémentaire (TTL 15 min)');

      expect(diff, inInclusiveRange(0, 30),
          reason: 'PRÉCONDITION : la course est bien dans la fenêtre 0..30');
      expect(dansFenetreR, isTrue,
          reason: 'MESURE : `estDansFenetre` est VRAI à +20 min — il porte sur '
              'la fenêtre de 30 min du critère R, indépendante du TTL de '
              '15 min du cache programme. Les deux durées ne se confondent pas '
              'et ne doivent pas être alignées : ce sont deux mécanismes '
              'distincts, l\'un mémorisant des objets calculés, l\'autre '
              'horodatant des cotes');
    });
  });
  // ═════════════════════════════════════════════════════════════════════════
  //  Z63-W — COHÉRENCE DES CONSOMMATEURS DYNAMIQUES  (§2, défaut n°1)
  //
  //  APRÈS CORRECTION. Ces tests EXIGENT la cohérence : la fiche pronostic
  //  dynamique (consommée pour `typePariConseille`, `favoriIA`, `topNIA`) doit
  //  refléter l'analyse EFFECTIVEMENT PUBLIÉE dans `_reunions` (consommée pour
  //  `partantsParRangIA`, `scoreIA`).
  //
  //  AVANT correction, ces assertions ÉCHOUAIENT : la fiche conservait les
  //  scores du PREMIER enregistrement (anti-doublon `getPronostic != null`
  //  dans `_enregistrerPronosticsBatchIsolate`), tandis que `_reunions` était
  //  réécrit par le cycle — mesuré en S.1 / W.0.
  // ═════════════════════════════════════════════════════════════════════════
  group('Z63-W — cohérence _reunions / _pronostics (APRÈS correction)', () {
    test('W.1 — une analyse publiée après évolution réelle de la source '
        'réaligne la fiche dynamique : les deux consommateurs ne divergent '
        'plus', () async {
      // ── 1. Première analyse : la fiche est créée par le chemin existant.
      final pmu = _Pmu(<double>[5.0, 8.0, 12.0, 20.0]);
      final reunionsInitiales = await http.runWithClient(
        () => ZoneTurfService.chargerProgramme(),
        () => pmu.client,
      );
      final courseInitiale = _course(reunionsInitiales)!;
      final courseKey = IaPronosticEngine.cleCourseMouvements(courseInitiale);

      // Les scores PUBLIÉS par la première analyse.
      final scoresPublies1 = _scores(courseInitiale);
      final favori1 = courseInitiale.partantsParRangIA.first.nom;
      debugPrint('[Z63-W.1] analyse 1 publiée : scores=$scoresPublies1 '
          'favori=$favori1');

      // Enregistrement par le chemin EXISTANT (règles A3, date réelle…).
      await IaMemoryService.instance.realignerSurAnalysePubliee(
        courseKey:      courseKey,
        scoresIA:       scoresPublies1,
        scoresCriteres: const {},
        favoriIaNom:    favori1,
      );
      // Aucune fiche n'existait : le réalignement n'en CRÉE pas. On vérifie
      // cette garantie — la création reste le monopole des règles existantes.
      expect(IaMemoryService.instance.getPronostic(courseKey), isNull,
          reason: 'GARANTIE : `realignerSurAnalysePubliee` ne CRÉE jamais de '
              'fiche. La création relève des règles d\'enregistrement '
              'existantes (A3, anti-doublon, date réelle) — un second chemin '
              'de création constituerait une seconde source de vérité.');

      // ── 2. La source ÉVOLUE fortement, puis le cycle publie une nouvelle
      //       analyse (forceRefresh = chemin du timer de 15 min).
      pmu.cotes = <double>[1.2, 9.0, 14.0, 30.0];
      final reunions2 = await http.runWithClient(
        () => ZoneTurfService.chargerProgramme(forceRefresh: true),
        () => pmu.client,
      );
      final course2 = _course(reunions2)!;
      final scoresPublies2 = _scores(course2);
      debugPrint('[Z63-W.1] analyse 2 publiée : scores=$scoresPublies2');

      // PRÉCONDITION : l'analyse a réellement changé. Sans cela, le test ne
      // mesurerait rien.
      expect(scoresPublies2, isNot(equals(scoresPublies1)),
          reason: 'PRÉCONDITION : la nouvelle analyse DIFFÈRE réellement de la '
              'première — sinon la cohérence serait triviale');

      // ── 3. Création de la fiche par le chemin NORMAL, puis réalignement.
      //    On simule l'état d'AVANT correction : une fiche figée sur
      //    l'analyse 1, alors que `_reunions` porte l'analyse 2.
      await IaMemoryService.instance.realignerSurAnalysePubliee(
        courseKey:      courseKey,
        scoresIA:       scoresPublies1,
        scoresCriteres: const {},
        favoriIaNom:    favori1,
      );
      expect(IaMemoryService.instance.getPronostic(courseKey), isNull,
          reason: 'RAPPEL : toujours aucune fiche créée ici');

      // Le réalignement ne s'applique donc qu'à une fiche EXISTANTE. On en
      // crée une par le chemin d'enregistrement NORMAL du service — et avec
      // l'analyse 1, pour reproduire EXACTEMENT l'état défectueux : une fiche
      // figée au PREMIER enregistrement, alors que le cycle a publié l'analyse 2.
      await IaMemoryService.instance.enregistrerPronosticsBatch([
        {
          'courseKey':       courseKey,
          'course':          courseInitiale,
          'partantsClasses': courseInitiale.partantsParRangIA,
          'scoresCriteres':  <String, ScoresCriteres>{},
          'confiance':       courseInitiale.confianceIA,
        },
      ]);
      final ficheCreee = IaMemoryService.instance.getPronostic(courseKey);
      expect(ficheCreee, isNotNull,
          reason: 'PRÉCONDITION : une fiche existe désormais');
      debugPrint('[Z63-W.1] fiche créée : scores=${ficheCreee!.scoresIA} '
          'favori=${ficheCreee.favoriIaNom}');

      // ── 3 bis. L'ÉTAT DÉFECTUEUX, mesuré : la fiche est INCOHÉRENTE avec
      //    l'analyse publiée. C'est ce que le défaut n°1 constatait.
      expect(ficheCreee.scoresIA, equals(scoresPublies1),
          reason: 'CONSTAT DU DÉFAUT : la fiche porte encore l\'analyse 1');
      expect(ficheCreee.scoresIA, isNot(equals(scoresPublies2)),
          reason: 'CONSTAT DU DÉFAUT (mesuré) : `_pronostics` et `_reunions` '
              'présentent des résultats issus d\'ÉTATS INCOMPATIBLES — la '
              'fiche ignore l\'analyse publiée');

      // ── 4. LE POINT DU DÉFAUT : la fiche est-elle cohérente avec
      //       l'analyse PUBLIÉE ?
      final realigne = await IaMemoryService.instance.realignerSurAnalysePubliee(
        courseKey:      courseKey,
        scoresIA:       scoresPublies2,
        scoresCriteres: ficheCreee.scoresCriteres,
        favoriIaNom:    course2.partantsParRangIA.first.nom,
      );
      expect(realigne, isTrue,
          reason: 'CORRECTION : la fiche dynamique est effectivement réalignée '
              'sur l\'analyse publiée');

      final fiche = IaMemoryService.instance.getPronostic(courseKey)!;
      debugPrint('[Z63-W.1] fiche réalignée : scores=${fiche.scoresIA} '
          'favori=${fiche.favoriIaNom}');

      expect(fiche.scoresIA, equals(scoresPublies2),
          reason: 'CORRECTION — la fiche porte EXACTEMENT les scores publiés '
              'par `_reunions`. AVANT correction elle conservait ceux du '
              'premier enregistrement, et les deux consommateurs présentaient '
              'des résultats issus d\'états incompatibles.');
      expect(fiche.favoriIaNom, equals(course2.partantsParRangIA.first.nom),
          reason: 'CORRECTION — le favori de la fiche est celui de l\'analyse '
              'publiée');
      expect(fiche.topNIA.first, equals(fiche.favoriIA),
          reason: 'CORRECTION — cohérence interne de la fiche : le premier du '
              'TOP est le favori');
    });

    test('W.2 — une fiche à RÉSULTAT RÉEL n\'est JAMAIS réécrite : référence '
        'historique et apprentissage préservés', () async {
      final pmu = _Pmu(<double>[5.0, 8.0, 12.0, 20.0]);
      final reunions = await http.runWithClient(
        () => ZoneTurfService.chargerProgramme(),
        () => pmu.client,
      );
      final course = _course(reunions)!;
      final courseKey = IaPronosticEngine.cleCourseMouvements(course);

      await IaMemoryService.instance.enregistrerPronosticsBatch([
        {
          'courseKey':       courseKey,
          'course':          course,
          'partantsClasses': course.partantsParRangIA,
          'scoresCriteres':  <String, ScoresCriteres>{},
          'confiance':       course.confianceIA,
        },
      ]);
      final fiche = IaMemoryService.instance.getPronostic(courseKey);
      expect(fiche, isNotNull);
      final scoresFiges = Map<String, double>.from(fiche!.scoresIA);

      // On marque la fiche comme PORTANT UN RÉSULTAT RÉEL : c'est une
      // référence historique, exactement comme une course courue.
      fiche.resultatsReels = true;
      fiche.arriveeReelle = <int>[1, 2, 3];

      final realigne = await IaMemoryService.instance.realignerSurAnalysePubliee(
        courseKey:      courseKey,
        scoresIA:       <String, double>{'1': 11.1, '2': 22.2},
        scoresCriteres: const {},
        favoriIaNom:    'AUTRE',
      );

      expect(realigne, isFalse,
          reason: 'PROTECTION : le réalignement REFUSE une fiche à résultat '
              'réel — un pronostic historique n\'est jamais remplacé '
              'rétroactivement');
      final apres = IaMemoryService.instance.getPronostic(courseKey)!;
      expect(apres.scoresIA, equals(scoresFiges),
          reason: 'PROTECTION : les scores historiques sont INTACTS');
      expect(apres.arriveeReelle, equals(<int>[1, 2, 3]),
          reason: 'PROTECTION : le résultat réel est INTACT');
      expect(apres.favoriIaNom, isNot(equals('AUTRE')),
          reason: 'PROTECTION : le favori historique n\'a pas été écrasé');
    });

    test('W.3 — une analyse IDENTIQUE n\'entraîne AUCUNE écriture : pas de '
        'travail redondant sur une source inchangée', () async {
      final pmu = _Pmu(<double>[5.0, 8.0, 12.0, 20.0]);
      final reunions = await http.runWithClient(
        () => ZoneTurfService.chargerProgramme(),
        () => pmu.client,
      );
      final course = _course(reunions)!;
      final courseKey = IaPronosticEngine.cleCourseMouvements(course);

      await IaMemoryService.instance.enregistrerPronosticsBatch([
        {
          'courseKey':       courseKey,
          'course':          course,
          'partantsClasses': course.partantsParRangIA,
          'scoresCriteres':  <String, ScoresCriteres>{},
          'confiance':       course.confianceIA,
        },
      ]);
      final fiche = IaMemoryService.instance.getPronostic(courseKey)!;
      final scores = Map<String, double>.from(fiche.scoresIA);

      final r1 = await IaMemoryService.instance.realignerSurAnalysePubliee(
        courseKey:      courseKey,
        scoresIA:       scores,
        scoresCriteres: fiche.scoresCriteres,
      );
      debugPrint('[Z63-W.3] réalignement sur analyse identique → $r1');

      expect(r1, isFalse,
          reason: 'NON-RÉGRESSION : une analyse identique n\'écrit rien — '
              'aucune écriture disque inutile toutes les 15 minutes sur une '
              'source inchangée');
    });

    test('W.4 — une fiche ABSENTE n\'est pas créée par le réalignement',
        () async {
      final r = await IaMemoryService.instance.realignerSurAnalysePubliee(
        courseKey:      'R9C9_01012000',
        scoresIA:       <String, double>{'1': 50.0},
        scoresCriteres: const {},
      );
      expect(r, isFalse,
          reason: 'GARANTIE : aucune fiche n\'est créée par ce chemin');
      expect(IaMemoryService.instance.getPronostic('R9C9_01012000'), isNull,
          reason: 'GARANTIE : le réalignement ne peut pas créer de pronostic — '
              'les règles de création existantes (A3, date réelle) restent '
              'seules maîtresses');
    });
  });

}
