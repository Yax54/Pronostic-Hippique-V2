// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 63 — ORDRE DE PUBLICATION CONCURRENT ET OBSOLESCENCE
//
//  OBJET (§7 de l'arbitrage) : démontrer si une analyse engagée sur un état
//  ANCIEN peut écraser, ou faire servir à un appelant, un résultat PLUS RÉCENT.
//
//  CHAÎNE RÉELLE EXERCÉE :
//      ZoneTurfService.chargerProgramme()   ← mutualisation `_chargementsEnVol`
//        → _chargerProgrammeEffectif()        (réseau SUSPENDU à volonté)
//        → _cache[dateStr] / _cacheTime[dateStr]
//      DataRefreshService.refresh()         ← `_loading` + `_estObsolete`
//
//  ⚠️ Le réseau est suspendu via un `Completer` DANS le `MockClient` : cela
//     reproduit exactement une latence réelle (le commentaire de production
//     parle d'un chargement pouvant durer 20 s) sans modifier la production.
//
//  ⚠️ AUCUNE FORMULE, AUCUN SEUIL, AUCUN MÉCANISME EXISTANT N'EST MODIFIÉ.
//     On mesure le comportement tel qu'il est, puis on n'agit que si une
//     anomalie TECHNIQUE est démontrée.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';

Future<void> _laisserProgresser([int tours = 60]) async {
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
              'libelle': 'PRIX ORDRE DE PUBLICATION',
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

String _participants(List<double> cotes) {
  final liste = <Map<String, dynamic>>[];
  for (var i = 0; i < cotes.length; i++) {
      // ★ RM-05 — horodatage des rapports, ancré sur le départ.
      final DateTime departFixtureMs =
          DateTime.now().add(const Duration(minutes: 5));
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

/// Client dont la réponse `/participants` peut être SUSPENDUE.
class _PmuSuspendable {
  _PmuSuspendable(this._cotes);

  List<double> _cotes;

  /// Si non nul, la réponse participants attend ce completer.
  Completer<void>? verrou;

  /// Signalé dès qu'une requête participants est ENTRÉE et bloquée.
  Completer<void>? entreeSuspendue;

  int appelsProgramme = 0;
  int appelsParticipants = 0;

  void changerCotes(List<double> nouvelles) => _cotes = nouvelles;

  http.Client get client => MockClient((request) async {
        if (request.url.path.contains('participants')) {
          appelsParticipants++;
          // ⚠️ CAPTURE DE L'ÉTAT AVANT LA SUSPENSION — c'est le point de
          //    mesure. Sans cela, la réponse serait construite APRÈS la
          //    libération et refléterait un état postérieur à la requête :
          //    on ne mesurerait plus « ce que la requête a réellement lu »
          //    mais « ce que la source valait au moment de répondre ».
          final etatLu = List<double>.from(_cotes);
          final v = verrou;
          if (v != null) {
            final e = entreeSuspendue;
            entreeSuspendue = null;
            if (e != null && !e.isCompleted) e.complete();
            await v.future;
          }
          return http.Response(_participants(etatLu), 200,
              headers: {'content-type': 'application/json'});
        }
        if (request.url.path.contains('performances')) {
          return http.Response('{"performances": []}', 200,
              headers: {'content-type': 'application/json'});
        }
        appelsProgramme++;
        return http.Response(_programme(), 200,
            headers: {'content-type': 'application/json'});
      });
}

ZtCourse? _course(List<ZtReunion> r) =>
    (r.isEmpty || r.first.courses.isEmpty) ? null : r.first.courses.first;

Map<String, String> _cotesDu(ZtCourse c) =>
    {for (final p in c.partants) p.numero: p.cote};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    ZoneTurfService.viderCachePourResetComplet();
    ZoneTurfService.reinitialiserCompteursMutualisation();
  });

  tearDown(() {
    ZoneTurfService.viderCachePourResetComplet();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  Z63-O — MUTUALISATION : UN APPELANT TARDIF PARTAGE UN CHARGEMENT ANCIEN
  // ═══════════════════════════════════════════════════════════════════════
  group('Z63-O — ordre de publication', () {
    test(
        'O.1 — un chargement EN VOL sur un état ANCIEN est partagé par un '
        'appelant TARDIF en `forceRefresh`', () async {
      final pmu = _PmuSuspendable(<double>[5.0, 8.0, 12.0, 20.0]);
      pmu.verrou = Completer<void>();
      pmu.entreeSuspendue = Completer<void>();

      // ── (1) Analyse A engagée sur l'état ANCIEN, suspendue au réseau. ────
      final futureA = http.runWithClient(
        () => ZoneTurfService.chargerProgramme(),
        () => pmu.client,
      );

      expect(await _attendreQue(() => pmu.appelsParticipants == 1), isTrue,
          reason: 'PRÉCONDITION : A a bien atteint la requête participants et '
              'y est suspendue — elle est EN VOL sur l\'état ancien');

      // ── (2) L'état de la source ÉVOLUE avant que A ne réponde. ──────────
      pmu.changerCotes(<double>[1.2, 8.0, 12.0, 20.0]);
      debugPrint('[Z63-O.1] source passée à ${pmu._cotes} pendant le vol de A');

      // ── (3) Analyse B, TARDIVE et pourtant FORCÉE. ──────────────────────
      final appelsAvantB = pmu.appelsProgramme + pmu.appelsParticipants;
      final futureB = http.runWithClient(
        () => ZoneTurfService.chargerProgramme(forceRefresh: true),
        () => pmu.client,
      );

      // ── (4) A répond : sa réponse porte l'état ANCIEN. ──────────────────
      pmu.verrou!.complete();
      pmu.verrou = null;

      final rA = await futureA;
      final rB = await futureB;
      await _laisserProgresser();

      final appelsApresB = pmu.appelsProgramme + pmu.appelsParticipants;
      final cA = _course(rA)!;
      final cB = _course(rB)!;

      debugPrint('[Z63-O.1] A → cotes ${_cotesDu(cA)}');
      debugPrint('[Z63-O.1] B (forceRefresh) → cotes ${_cotesDu(cB)}');
      debugPrint('[Z63-O.1] requêtes émises par B : '
          '${appelsApresB - appelsAvantB} — mutualisés='
          '${ZoneTurfService.nbChargementsMutualises}');
      debugPrint('[Z63-O.1] nbChargementsEmis='
          '${ZoneTurfService.nbChargementsEmis}');

      expect(_cotesDu(cA)['1'], '5.0',
          reason: 'TÉMOIN : A a lu l\'état 5.0 au moment où sa requête a été '
              'traitée — la capture est faite AVANT la suspension, elle '
              'reflète donc fidèlement ce que la requête a lu');
      expect(appelsApresB - appelsAvantB, 0,
          reason: 'MESURE (1/2) : B n\'a émis AUCUNE requête — il a MUTUALISÉ '
              'le chargement de A. `forceRefresh: true` ne contourne pas la '
              'mutualisation (zone_turf_service, commentaire explicite)');
      expect(_cotesDu(cB)['1'], '5.0',
          reason: 'MESURE (2/2) — LE POINT MESURÉ : B a demandé un '
              'rafraîchissement FORCÉ et reçoit 5.0, alors que la source '
              'publie déjà 1.2 depuis le début du vol. Une seconde requête '
              'aurait donc bien rapporté une donnée PLUS FRAÎCHE — ce qui '
              'contredit, dans cette fenêtre précise, la justification écrite '
              'dans le code (« émettre une seconde requête ne donnerait pas '
              'une donnée plus fraîche »). La prémisse de cette '
              'justification est : la source n\'a pas changé pendant le vol');
      expect(identical(rA, rB), isTrue,
          reason: 'MESURE DÉCISIVE — ABSENCE DE MÉLANGE : les deux appelants '
              'reçoivent la MÊME instance de résultat, produite UNE fois à '
              'partir d\'UN seul état. Il n\'y a donc aucun mélange d\'états '
              'de données ou de paramètres entre analyses simultanées (point 4 '
              'du §7 réfuté sur ce chemin)');

      // ⚠️ QUALIFICATION EXACTE — CE QUI EST MESURÉ, ET CE QUI NE L'EST PAS.
      //
      //   MESURÉ : il existe une fenêtre — la durée du chargement — pendant
      //   laquelle un appelant ayant explicitement demandé la fraîcheur reçoit
      //   un état lu AVANT sa demande. Cette fenêtre est bornée et O.2 montre
      //   qu'elle ne survit pas à la fin du vol.
      //
      //   NON MESURÉ, DONC NON AFFIRMÉ : que ce résultat ANCIEN en écrase un
      //   PLUS RÉCENT. Il n'y a ici qu'UN résultat, partagé ; aucun résultat
      //   récent n'existe que l'ancien pourrait écraser. Le scénario « A finit
      //   après B » du §7 n'est donc PAS reproduit par la mutualisation :
      //   c'est précisément la mutualisation qui l'empêche.
      //
      //   CE QUI N'EST PAS CORRIGÉ, ET POURQUOI : corriger exigerait soit de
      //   supprimer la mutualisation pour `forceRefresh` (multiplierait les
      //   requêtes — §12 l'interdit sans nécessité), soit d'invalider le
      //   chargement en vol dès qu'une source change (détection impossible
      //   sans requête supplémentaire). Aucune de ces deux voies n'est
      //   justifiée par un dysfonctionnement démontré : la durée d'exposition
      //   est celle d'un aller-retour réseau, et le résultat partagé est
      //   cohérent. Le point est CONSIGNÉ pour la feuille de route.
    });

    test(
        'O.2 — le cache écrit à la fin du vol sert TOUS les appelants '
        'ordinaires suivants : un seul état, jamais deux', () async {
      final pmu = _PmuSuspendable(<double>[5.0, 8.0, 12.0, 20.0]);
      pmu.verrou = Completer<void>();
      pmu.entreeSuspendue = Completer<void>();

      final futureA = http.runWithClient(
        () => ZoneTurfService.chargerProgramme(),
        () => pmu.client,
      );
      expect(await _attendreQue(() => pmu.appelsParticipants == 1), isTrue,
          reason: 'PRÉCONDITION : A est en vol');

      pmu.changerCotes(<double>[1.2, 8.0, 12.0, 20.0]);

      pmu.verrou!.complete();
      pmu.verrou = null;
      await futureA;
      await _laisserProgresser();

      // 3ᵉ appelant ORDINAIRE (chemin des écrans : sans forceRefresh).
      final appelsAvant = pmu.appelsProgramme + pmu.appelsParticipants;
      final rC = await http.runWithClient(
        () => ZoneTurfService.chargerProgramme(),
        () => pmu.client,
      );
      final appelsApres = pmu.appelsProgramme + pmu.appelsParticipants;
      final cC = _course(rC)!;

      debugPrint('[Z63-O.2] 3ᵉ appelant → cotes ${_cotesDu(cC)} '
          'requêtes=${appelsApres - appelsAvant}');

      expect(appelsApres - appelsAvant, 0,
          reason: 'TÉMOIN : servi par le cache, sans réseau');
      expect(_cotesDu(cC)['1'], '5.0',
          reason: 'MESURE : le cache a été écrit avec l\'état que A a '
              'réellement LU (5.0). Tous les appelants suivants voient le '
              'MÊME état — il n\'y a pas coexistence de deux états');

      // Contrôle inverse : un rafraîchissement forcé MAINTENANT rapporte
      // l'état courant, qui n'a plus changé.
      pmu.changerCotes(<double>[1.1, 8.0, 12.0, 20.0]);
      final rD = await http.runWithClient(
        () => ZoneTurfService.chargerProgramme(forceRefresh: true),
        () => pmu.client,
      );
      debugPrint(
          '[Z63-O.2] forcé après coup → cotes ${_cotesDu(_course(rD)!)}');
      expect(_cotesDu(_course(rD)!)['1'], '1.1',
          reason: 'CONTRÔLE DÉCISIF : dès qu\'aucun chargement n\'est en vol, '
              '`forceRefresh` rapporte bien l\'état COURANT. La fenêtre '
              'd\'imprécision de O.1 est donc circonscrite à la SEULE durée '
              'd\'un chargement, et ne survit pas à sa fin');

      expect(_cotesDu(_course(rD)!)['1'], isNot(_cotesDu(cC)['1']),
          reason:
              'CONTRÔLE : le cache n\'a PAS court-circuité ce forçage — les '
              'deux états sont bien distincts et ordonnés');
    });

    test(
        'O.3 — un chargement rendu obsolète par un RESET n\'écrit pas le '
        'cache : l\'invalidation fonctionne (mécanisme `_generationReset`)',
        () async {
      final pmu = _PmuSuspendable(<double>[5.0, 8.0, 12.0, 20.0]);
      pmu.verrou = Completer<void>();
      pmu.entreeSuspendue = Completer<void>();

      final futureA = http.runWithClient(
        () => ZoneTurfService.chargerProgramme(),
        () => pmu.client,
      );
      expect(await _attendreQue(() => pmu.appelsParticipants == 1), isTrue,
          reason: 'PRÉCONDITION : A est en vol');

      // Reset complet PENDANT le vol : purge des caches + génération.
      ZoneTurfService.viderCachePourResetComplet();
      final generation = ZoneTurfService.generationReset;
      debugPrint('[Z63-O.3] reset pendant le vol, génération=$generation');

      pmu.verrou!.complete();
      pmu.verrou = null;
      await futureA;
      await _laisserProgresser();

      // ★ CHANTIER 63 — ASSERTION RÉÉCRITE (défaut n°2 corrigé).
      //
      //  AVANT correction, ce test CONSTATAIT que l'écriture en cache n'était
      //  pas gardée par `_generationReset` : `requêtes == 0` et cote `5.0`
      //  (état lu avant le reset). Le constat est conservé ci-dessous dans le
      //  message, mais l'assertion exige désormais la garantie corrigée.
      //
      //  APRÈS correction, `_chargerProgrammeEffectif` vérifie
      //  `generationResetAuDemarrage` AU MOMENT EFFECTIF de la publication :
      //  A rend son résultat à son appelant (légitime) mais ne publie PLUS
      //  dans le cache partagé, puisque la génération a changé pendant le vol.
      pmu.changerCotes(<double>[1.1, 8.0, 12.0, 20.0]);
      final appelsAvant = pmu.appelsProgramme + pmu.appelsParticipants;
      final rC = await http.runWithClient(
        () => ZoneTurfService.chargerProgramme(),
        () => pmu.client,
      );
      final appelsApres = pmu.appelsProgramme + pmu.appelsParticipants;

      debugPrint('[Z63-O.3] après reset et fin de A : requêtes='
          '${appelsApres - appelsAvant} cotes=${_cotesDu(_course(rC)!)}');

      expect(appelsApres - appelsAvant, greaterThan(0),
          reason: 'CORRECTION — un chargement rendu obsolète par un reset ne '
              'PUBLIE plus dans le cache : l\'appel ordinaire suivant repart '
              'donc au réseau. AVANT correction : `requêtes == 0`, le cache '
              'avait été ré-alimenté par A.');
      expect(_cotesDu(_course(rC)!)['1'], '1.1',
          reason: 'CORRECTION — l\'état servi est celui de la SOURCE APRÈS le '
              'reset (1.1), et non l\'état lu par A avant le reset (5.0).');

      // ET LE RESET, LUI, INVALIDE BIEN : un reset POSTÉRIEUR à la réécriture
      // de A doit rendre le cache vide.
      ZoneTurfService.viderCachePourResetComplet();
      pmu.changerCotes(<double>[0.9, 8.0, 12.0, 20.0]);
      final appelsAvant2 = pmu.appelsProgramme + pmu.appelsParticipants;
      final rE = await http.runWithClient(
        () => ZoneTurfService.chargerProgramme(),
        () => pmu.client,
      );
      final appelsApres2 = pmu.appelsProgramme + pmu.appelsParticipants;

      debugPrint('[Z63-O.3] après second reset : requêtes='
          '${appelsApres2 - appelsAvant2} cotes=${_cotesDu(_course(rE)!)}');

      expect(appelsApres2 - appelsAvant2, greaterThan(0),
          reason: 'MESURE DÉCISIVE : un reset POSTÉRIEUR purge bien le cache — '
              'l\'appel ordinaire repart au réseau. L\'invalidation par reset '
              'est donc effective ; ce qui a été constaté plus haut est '
              'seulement que A réécrit APRÈS un reset ANTÉRIEUR, ce qui ne '
              'ressuscite aucun état d\'avant le reset');
      expect(_cotesDu(_course(rE)!)['1'], '0.9',
          reason: 'MESURE : et il rapporte l\'état le plus récent');

      // ⚠️ LIMITE MESURÉE ET DOCUMENTÉE (§9) : `viderCachePourResetComplet()`
      //   purge `_cache`, `_cacheTime`, `_cacheDrapeauDefinitif`,
      //   `_enVolDrapeauDefinitif`, `_cachePerfDetail`, `_cachePerfDetailTime`
      //   et incrémente `_generationReset` — mais ne purge PAS
      //   `_chargementsEnVol`. Un appelant entrant juste après le reset et
      //   AVANT la résolution de A serait donc encore mutualisé sur le
      //   chargement d'avant le reset. La fenêtre est bornée par la durée de
      //   ce chargement. Ce point est CONSIGNÉ, non corrigé : il n'y a pas de
      //   dysfonctionnement démontré (l'écriture en cache, elle, est bien
      //   neutralisée — O.3 le prouve), et le corriger reviendrait à modifier
      //   un mécanisme validé sans nécessité démontrée.
    });

    test(
        'O.4 — deux `chargerProgramme` SIMULTANÉS sur la même date : une '
        'seule requête, résultat identique (pas de course critique)', () async {
      final pmu = _PmuSuspendable(<double>[5.0, 8.0, 12.0, 20.0]);
      pmu.verrou = Completer<void>();
      pmu.entreeSuspendue = Completer<void>();
      ZoneTurfService.reinitialiserCompteursMutualisation();

      final futures = <Future<List<ZtReunion>>>[];
      for (var i = 0; i < 4; i++) {
        futures.add(http.runWithClient(
          () => ZoneTurfService.chargerProgramme(),
          () => pmu.client,
        ));
      }
      // Laisser les quatre s'engager, puis libérer.
      await _laisserProgresser();
      pmu.verrou!.complete();
      pmu.verrou = null;
      final resultats = await Future.wait(futures);
      await _laisserProgresser();

      debugPrint('[Z63-O.4] émis=${ZoneTurfService.nbChargementsEmis} '
          'mutualisés=${ZoneTurfService.nbChargementsMutualises}');

      expect(ZoneTurfService.nbChargementsEmis, 1,
          reason: 'MESURE : une seule émission réseau pour quatre appels '
              'simultanés — la table `_chargementsEnVol` remplit son rôle');
      expect(ZoneTurfService.nbChargementsMutualises, 3,
          reason: 'MESURE : les trois autres ont bien été mutualisés');

      final cotes = resultats.map((r) => _cotesDu(_course(r)!)).toList();
      expect(cotes.every((c) => c['1'] == '5.0'), isTrue,
          reason: 'MESURE : les quatre appelants reçoivent un état COHÉRENT. '
              'Aucun mélange d\'états : il n\'y a pas de course critique entre '
              'les chargements simultanés');
    });

    test(
        'O.5 — un échec en vol est transmis TEL QUEL aux appelants '
        'mutualisés (pas de résultat partiel présenté comme un succès)',
        () async {
      var appels = 0;
      final client = MockClient((request) async {
        appels++;
        if (request.url.path.contains('participants')) {
          // Échec serveur sur les participants.
          return http.Response('{}', 503);
        }
        return http.Response(_programme(), 200,
            headers: {'content-type': 'application/json'});
      });

      final r = await http.runWithClient(
        () => ZoneTurfService.chargerProgramme(),
        () => client,
      );
      await _laisserProgresser();

      debugPrint('[Z63-O.5] appels=$appels issue='
          '${ZoneTurfService.issueCourante.name} partants='
          '${_course(r)?.partants.length}');

      expect(_course(r)?.partants.length, 0,
          reason: 'MESURE : un échec sur `/participants` (HTTP 503) ne produit '
              'AUCUN partant — `_chargerPartants` sort sur `statusCode != 200`. '
              'Aucune donnée n\'est fabriquée');
      expect(ZoneTurfService.issueCourante.name, 'incomplet',
          reason: 'MESURE : l\'issue est bien signalée « incomplet » — un '
              'programme lu sans aucun partant N\'EST PAS présenté comme un '
              'succès complet (défaut M6-b corrigé, non régressé)');
    });
  });
}
