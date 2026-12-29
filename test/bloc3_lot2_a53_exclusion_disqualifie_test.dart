// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 2 — A53 : EXCLUSION DU CHEVAL HORS COURSE DANS LE CALCUL IA
//
//  ÉTAPE 1 (ce fichier, palier 1) — LE CALCUL INITIAL DE MASSE
//  (`data_refresh_service.dart:194`, isolate `_calculerPronosticsBatch`).
//
//  ── DÉFAUT MESURÉ AVANT LE CORRECTIF A53 ───────────────────────────────
//  Sonde `zz_sonde_a53_refresh_normal_test` (preuve rouge conservée dans
//  `/home/user/PREUVES_A51_A52_20261229/sondes/`) :
//      SONDE-A53 partants=[1, 2, 3]
//                statuts=[PARTANT, DISQUALIFIE, PARTANT]
//                horsCourse=[false, true, false]
//      SONDE-A53 (1er refresh, calcul complet) scoresIA.keys = [1, 2, 3]
//      SONDE-A53 VERDICT-A : le DQ participe au calcul initial = true
//      SONDE-A53 (2e refresh)                scoresIA.keys = [1, 2, 3]
//      SONDE-A53 VERDICT-B : le DQ participe après 2e refresh = true
//
//  Le correctif `bb00918` ne filtrait QUE `reAnalyserCourse` (le recalcul
//  déclenché par le détecteur de DQ) : le PREMIER calcul, celui du
//  rafraîchissement normal, transmettait encore la course entière au moteur.
//  Défaut résiduel, ici asservi.
//
//  ── CE TÉMOIN ──────────────────────────────────────────────────────────
//  Il mesure le chemin NORMAL de production — `refresh()` → `_doRefresh` →
//  `_enregistrerPronosticsBatchIsolate` → `compute()` → isolate — avec des
//  réponses PMU simulées qui publient le statut officiel `DISQUALIFIE` pour
//  le n°2. Aucun mécanisme n'est contourné : ni le moteur, ni le parseur,
//  ni `reAnalyserCourse` ne sont appelés directement par le test.
//
//  Le moteur IA, ses formules, ses poids et ses seuils ne sont PAS modifiés :
//  seul le périmètre des partants transmis l'est.
// ═══════════════════════════════════════════════════════════════════════════
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/arrivee_officielle_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/elo_service.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/verdict_place_reglementaire.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';
import 'package:pronostic_hippique/widgets/ia/ia_bubble_widget.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDownAll(() => DataRefreshService.instance.dispose());

  /// Statut officiel PUBLIÉ pour le cheval n°2. Modifiable à chaud : c'est la
  /// SEULE donnée que la scène A53-2 fait varier entre deux rafraîchissements
  /// (« les autres données restent identiques »).
  String statutCheval2 = 'PARTANT';

  /// Statut officiel PUBLIÉ pour le cheval n°3 (scène A53-5 : DQ successives).
  String statutCheval3 = 'PARTANT';

  /// Jour du PROGRAMME de la course simulée (clé mémoire = `R1C1_<jjmmaaaa>`).
  String jourJjmmaaaa() {
    final n = DateTime.now();
    return '${n.day.toString().padLeft(2, '0')}'
        '${n.month.toString().padLeft(2, '0')}${n.year}';
  }

  /// Programme PMU simulé : une réunion, une course, départ dans 3 h
  /// (fenêtre utile du détecteur de non-partants et critère R).
  http.Response reponseProgramme() {
    const Map<String, String> h = {'content-type': 'application/json'};
    final dep = DateTime.now().add(const Duration(hours: 3));
    return http.Response(
      json.encode({
        'programme': {
          'reunions': [
            {
              'numOfficiel': 1,
              'hippodrome': {
                'libelleLong': 'VINCENNES (FRANCE)',
                'libelleCourt': 'VINCENNES',
              },
              'courses': [
                {
                  'numOrdre': 1,
                  'libelle': 'PRIX A53 MASSE',
                  'discipline': 'ATTELE',
                  'distance': 2100,
                  'montantPrix': 30000,
                  'nombreDeclaresPartants': 3,
                  'paris': <Map<String, dynamic>>[],
                  'heureDepart': dep.millisecondsSinceEpoch,
                }
              ],
            }
          ],
        },
      }),
      200,
      headers: h,
    );
  }

  /// Réponse `participants` : les 3 chevaux, le n°2 officiellement DISQUALIFIE.
  http.Response reponseParticipants() {
    const Map<String, String> h = {'content-type': 'application/json'};
    return http.Response(
      json.encode({
        'participants': [
          {'numPmu': 1, 'nom': 'CHEVAL_1', 'statut': 'PARTANT'},
          {'numPmu': 2, 'nom': 'CHEVAL_2', 'statut': statutCheval2},
          {'numPmu': 3, 'nom': 'CHEVAL_3', 'statut': statutCheval3},
        ],
      }),
      200,
      headers: h,
    );
  }

  /// Remise à zéro complète de l'état des services, comme le fait la sonde
  /// (aucune donnée de test ne doit survivre d'un témoin à l'autre).
  Future<void> remettreAZero() async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'ia_precision_migrated_v3': true,
      'ia_poids_v3': json.encode(<String, Object?>{
        'nbMisesAJour': 0,
        'calibrationScore': 50.0,
      }),
      'ia_seuils_v1': json.encode(<String, Object?>{}),
      'ia_precision_v2': json.encode(<String, Object?>{}),
      'ia_stats_labels_v1': json.encode(<String, Object?>{}),
      'ia_stats_types_v1': <String>[],
      'ia_journal_v2': <String>[],
    });
    SharedPreferences.resetStatic();
    ZoneTurfService.viderCachePourResetComplet();
    DataRefreshService.instance.viderMemoirePourResetComplet();
    await EloService.instance.reinitialiser();
    await ArriveeOfficielleService.instance.charger();
    await IaMemoryService.instance.recharger();
  }

  test('A53-1 — le calcul initial de masse exclut le cheval DISQUALIFIE '
      '(1er et 2e rafraîchissement)', () async {
    await remettreAZero();
    final jour = jourJjmmaaaa();
    // Le n°2 est DÉJÀ hors course dès la publication (aucune transition).
    statutCheval2 = 'DISQUALIFIE';

    final client = MockClient((http.Request r) async {
      if (r.url.path.contains('participants')) return reponseParticipants();
      if (r.url.path.contains('programme')) return reponseProgramme();
      return http.Response('{}', 404,
          headers: const {'content-type': 'application/json'});
    });

    await http.runWithClient(() async {
      // ── 1er rafraîchissement : le n°2 est déjà hors course ──────────────
      await DataRefreshService.instance.refresh();
      await Future<void>.delayed(const Duration(milliseconds: 1500));

      // Le statut officiel est bien transporté jusqu'au partant (parseur).
      final ZtCourse c1 =
          DataRefreshService.instance.reunions.single.courses.single;
      expect(
        c1.partants.map((p) => p.numero).toList(),
        <String>['1', '2', '3'],
        reason: 'la course publiée porte les trois partants',
      );
      expect(
        c1.partants.map((p) => p.estHorsCourse).toList(),
        <bool>[false, true, false],
        reason: 'le n°2 est hors course (statut officiel DISQUALIFIE)',
      );

      // ★ LE TÉMOIN : le disqualifié ne participe PAS au calcul de masse.
      final p1 = IaMemoryService.instance.getPronostic('R1C1_$jour');
      expect(p1, isNotNull, reason: 'un pronostic actif est bien enregistré');
      expect(
        p1!.scoresIA.keys.toList(),
        <String>['1', '3'],
        reason: 'PREUVE ROUGE AVANT A53 : scoresIA.keys valait [1, 2, 3]',
      );

      // ── EFFECTIFS ────────────────────────────────────────────────────────
      // 1. `nombreDeclaresPartants` (effectif RÉGLEMENTAIRE) est CONSERVÉ par
      //    le filtrage : exclure un cheval du CALCUL ne change pas l'effectif
      //    de la course.
      expect(
        c1.nombreDeclaresPartants,
        3,
        reason: 'le filtrage conserve l\'effectif réglementaire déclaré',
      );
      // 2. `nbPartantsAnalyses` décrit le périmètre RÉELLEMENT analysé (2),
      //    distinct de l'effectif réglementaire (3).
      expect(
        p1.nbPartantsAnalyses,
        2,
        reason: 'nbPartantsAnalyses décrit le périmètre réellement analysé',
      );
      expect(
        p1.nbPartantsAnalyses,
        isNot(c1.nombreDeclaresPartants),
        reason: 'périmètre analysé ≠ effectif réglementaire',
      );
      // 3. ★ COMPLÉMENT A53 — `nbInscrits` de la fiche vaut désormais 3.
      //    AVANT la réparation du transport, cet aller-retour par l'ISOLATE
      //    perdait `nombreDeclaresPartants` (`ZtCourse.toJson()` ne
      //    l'émettait pas) : `nbInscrits` valait `null`, et le verdict de
      //    places payées (ARB-57) retombait sur la borne inférieure.
      //    L'effectif OFFICIEL voyage maintenant avec la course : il reste 3,
      //    alors que le périmètre analysé est 2.
      expect(
        p1.nbInscrits,
        3,
        reason: 'PREUVE ROUGE AVANT RÉPARATION : nbInscrits valait null — '
            'ZtCourse.toJson() ne sérialisait pas nombreDeclaresPartants',
      );
      expect(
        p1.nbInscrits,
        isNot(p1.nbPartantsAnalyses),
        reason: 'effectif réglementaire (3) ≠ périmètre analysé (2)',
      );
      // ignore: avoid_print
      print('MESURE-A53-1 nbInscrits=${p1.nbInscrits} '
          'nbPartantsAnalyses=${p1.nbPartantsAnalyses} '
          'nbDeclaresRAM=${c1.nombreDeclaresPartants}');

      // ── 2e rafraîchissement : source STRICTEMENT identique ──────────────
      await DataRefreshService.instance.refresh();
      await Future<void>.delayed(const Duration(milliseconds: 800));

      final p2 = IaMemoryService.instance.getPronostic('R1C1_$jour');
      expect(
        p2!.scoresIA.keys.toList(),
        <String>['1', '3'],
        reason: 'PREUVE ROUGE AVANT A53 : VERDICT-B valait true '
            '(le n°2 participait après 2e refresh)',
      );
    }, () => client);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  A53-2 — ACTUALISATION DU PRONOSTIC DÉJÀ EN MÉMOIRE
  //
  //  ── DÉFAUT MESURÉ AVANT CE CORRECTIF (sonde
  //     `zz_sonde_a53_scenario_memoire_test`, preuve rouge conservée) ──────
  //      refresh 1 : chevaux 1-2-3 PARTANT      → scoresIA = [1, 2, 3]
  //      refresh 2 : le n°2 passe DISQUALIFIE   → scoresIA = [1, 2, 3]
  //      refresh 3 : source identique           → scoresIA = [1, 2, 3]
  //      recharger()                             → scoresIA = [1, 2, 3]
  //
  //  DEUX OBSTACLES, mesurés séparément :
  //    (a) `_signaturedReunions` ne contient PAS le statut : un passage
  //        PARTANT → DISQUALIFIE à effectif constant ne change pas la
  //        signature ⇒ `_doRefresh` saute TOUTE la cascade, donc
  //        `_detecterNonPartants` (qui porte le mécanisme EXISTANT
  //        d'invalidation : reAnalyserCourse → invaliderEtRecalculer) ;
  //    (b) `_enregistrerPronosticsBatchIsolate` écarte la course dès que
  //        `getPronostic(courseKey) != null` (anti-doublon, à CONSERVER :
  //        il empêche un recalcul systématique à chaque cycle).
  //
  //  ── CE TÉMOIN ASSERVIE ────────────────────────────────────────────────
  //    1. refresh 1 : 3 actifs → scores [1, 2, 3] ;
  //    2. refresh 2 : seul `statut` du n°2 change → scores [1, 3] EN RAM ;
  //    3. `recharger()` : toujours [1, 3] (persistance cohérente) ;
  //    4. refresh 3 : identique → [1, 3], le n°2 ne réapparaît pas, et
  //       AUCUN recalcul redondant n'est déclenché.
  // ═════════════════════════════════════════════════════════════════════════
  test('A53-2 — le pronostic en mémoire est ACTUALISÉ quand un cheval devient '
      'hors course (RAM, disque, et 3e refresh sans recalcul redondant)',
      () async {
    await remettreAZero();
    final jour = jourJjmmaaaa();
    final courseKey = 'R1C1_$jour';

    statutCheval2 = 'PARTANT';

    final client = MockClient((http.Request r) async {
      if (r.url.path.contains('participants')) return reponseParticipants();
      if (r.url.path.contains('programme')) return reponseProgramme();
      return http.Response('{}', 404,
          headers: const {'content-type': 'application/json'});
    });

    await http.runWithClient(() async {
      // ── 1) Premier rafraîchissement : 3 chevaux actifs ──────────────────
      await DataRefreshService.instance.refresh();
      await Future<void>.delayed(const Duration(milliseconds: 1500));

      final p1 = IaMemoryService.instance.getPronostic(courseKey);
      expect(p1, isNotNull, reason: 'pronostic enregistré au 1er refresh');
      expect(
        p1!.scoresIA.keys.toList(),
        <String>['1', '2', '3'],
        reason: 'les trois partants actifs participent au calcul',
      );
      expect(p1.nbPartantsAnalyses, 3);
      expect(
        p1.nbPartantsAnalyses,
        3,
        reason: 'les trois partants actifs sont analysés',
      );

      // ── 2) Deuxième rafraîchissement : le n°2 devient DISQUALIFIE ────────
      //    SEULE cette donnée change : cotes, effectifs, heure, tout le reste
      //    est strictement identique (même réponse `programme`).
      statutCheval2 = 'DISQUALIFIE';
      await DataRefreshService.instance.refresh();
      await Future<void>.delayed(const Duration(milliseconds: 1500));

      final ZtCourse c2 =
          DataRefreshService.instance.reunions.single.courses.single;
      expect(
        c2.partants.map((p) => p.estHorsCourse).toList(),
        <bool>[false, true, false],
        reason: 'le statut officiel est bien parvenu au partant',
      );

      // L'effectif réglementaire reste celui déclaré par le programme.
      expect(
        c2.nombreDeclaresPartants,
        3,
        reason: 'le programme déclare toujours 3 partants',
      );

      final p2 = IaMemoryService.instance.getPronostic(courseKey);
      expect(
        p2!.scoresIA.keys.toList(),
        <String>['1', '3'],
        reason: 'PREUVE ROUGE AVANT A53-2 : le pronostic obsolète [1, 2, 3] '
            'était conservé (signature inchangée + anti-doublon)',
      );
      // ★ CONTRAT ARB-57 — `nbPartantsAnalyses` est la BORNE INFÉRIEURE de
      //   l'effectif, figée à la CRÉATION de la fiche (« nombre de chevaux
      //   ayant réellement couru »). `invaliderEtRecalculer` la CONSERVE
      //   délibérément (`_pronostics[idx].nbPartantsAnalyses`) : un cheval
      //   disqualifié peut avoir effectivement participé à la course, et son
      //   exclusion du RECALCUL IA ne réduit pas l'effectif.
      //   On vérifie donc la CONSERVATION de la valeur initiale (3), pendant
      //   que les SCORES, eux, excluent bien le hors-course ([1, 3] ci-dessus).
      expect(
        p2.nbPartantsAnalyses,
        3,
        reason: 'ARB-57 : nbPartantsAnalyses conserve sa valeur de CRÉATION '
            'malgré l\'exclusion du n°2 du recalcul (les scores, eux, le '
            'retirent : [1, 3])',
      );
      expect(
        p2.nbPartantsAnalyses,
        p1.nbPartantsAnalyses,
        reason: 'aucun recalcul ne modifie la borne inférieure enregistrée',
      );

      // ── 3) Rechargement de la mémoire persistée ─────────────────────────
      await IaMemoryService.instance.recharger();
      final p3 = IaMemoryService.instance.getPronostic(courseKey);
      expect(
        p3!.scoresIA.keys.toList(),
        <String>['1', '3'],
        reason: 'la cohérence du pronostic actif survit au rechargement',
      );

      // ── 4) Troisième rafraîchissement : source identique ────────────────
      await DataRefreshService.instance.refresh();
      await Future<void>.delayed(const Duration(milliseconds: 1000));

      final p4 = IaMemoryService.instance.getPronostic(courseKey);
      expect(
        p4!.scoresIA.keys.toList(),
        <String>['1', '3'],
        reason: 'le n°2 ne réapparaît pas au 3e rafraîchissement',
      );

      // ★ AUCUN RECALCUL REDONDANT : un recalcul (`invaliderEtRecalculer`)
      //   CONSTRUIT une nouvelle fiche et la place dans `_pronostics[idx]`.
      //   Si la fiche est le MÊME objet qu'après le rechargement, c'est
      //   qu'aucun recalcul n'a été déclenché sur une source inchangée —
      //   l'anti-doublon et le discriminant font leur travail.
      //   (la signature de production est mesurée ici pour mémoire)
      expect(
        identical(p3, p4),
        isTrue,
        reason: 'source inchangée au 3e refresh ⇒ aucune reconstruction de la '
            'fiche (aucun recalcul redondant)',
      );
      expect(
        DataRefreshService.instance.signaturePourMesure(
          DataRefreshService.instance.reunions,
        ),
        contains('!1:PARTANT'),
        reason: 'la signature porte désormais le statut officiel',
      );
      expect(
        DataRefreshService.instance.signaturePourMesure(
          DataRefreshService.instance.reunions,
        ),
        contains('!2:DISQUALIFIE'),
      );
    }, () => client);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  A53-3 — CHEMIN FALLBACK SYNCHRONE
  //  (`data_refresh_service.dart:2179`, `_enregistrerPronosticsBatchFallback`)
  //
  //  ── DÉFAUT ─────────────────────────────────────────────────────────────
  //  Le palier 1 a filtré le chemin ISOLATE. Le chemin de REPLI (`compute()`
  //  échoue) transmettait encore `course` ENTIÈRE au moteur : un cheval
  //  `estHorsCourse` participait aux scores. Défaut jumeau, non corrigé.
  //
  //  ── CHEMIN RÉEL ────────────────────────────────────────────────────────
  //  Le témoin emprunte le délégué de mesure `executerFallbackPourMesure`,
  //  qui appelle EXACTEMENT la méthode privée utilisée par `_doRefresh` dans
  //  son `catch` — même précédent que `executerBatchIsolatePourMesure`.
  //  Le chemin public `refresh()` est aussi exercé en amont pour peupler RAM.
  // ═════════════════════════════════════════════════════════════════════════
  test('A53-3 — le chemin FALLBACK exclut le cheval hors course', () async {
    await remettreAZero();
    final jour = jourJjmmaaaa();
    final courseKey = 'R1C1_$jour';
    statutCheval2 = 'DISQUALIFIE';

    final client = MockClient((http.Request r) async {
      if (r.url.path.contains('participants')) return reponseParticipants();
      if (r.url.path.contains('programme')) return reponseProgramme();
      return http.Response('{}', 404,
          headers: const {'content-type': 'application/json'});
    });

    await http.runWithClient(() async {
      // Le programme réel est chargé par le chemin public, puis la mémoire
      // IA est VIDE : c'est le fallback qui doit créer le pronostic.
      final reunions = await ZoneTurfService.chargerProgramme(forceRefresh: true);
      final ZtCourse c = reunions.single.courses.single;
      expect(
        c.partants.map((p) => p.estHorsCourse).toList(),
        <bool>[false, true, false],
        reason: 'le statut officiel est bien transporté par le parseur',
      );

      expect(
        IaMemoryService.instance.getPronostic(courseKey),
        isNull,
        reason: 'mémoire vide : le pronostic sera créé par le FALLBACK',
      );

      await DataRefreshService.instance.executerFallbackPourMesure(reunions);
      await Future<void>.delayed(const Duration(milliseconds: 300));

      final p = IaMemoryService.instance.getPronostic(courseKey);
      expect(p, isNotNull, reason: 'le fallback a créé le pronostic');
      expect(
        p!.scoresIA.keys.toList(),
        <String>['1', '3'],
        reason: 'PREUVE ROUGE AVANT A53-3 : le fallback transmettait la course '
            'entière et le hors-course participait aux scores',
      );
      expect(
        p.nbPartantsAnalyses,
        2,
        reason: 'le périmètre analysé est celui des partants actifs',
      );
      // Le chemin NON isolé conserve, lui, l'effectif réglementaire complet.
      expect(
        p.nbInscrits,
        3,
        reason: 'nbInscrits = effectif réglementaire déclaré (chemin non isolé)',
      );
      expect(
        p.nbInscrits,
        isNot(p.nbPartantsAnalyses),
        reason: 'effectif réglementaire (3) ≠ périmètre analysé (2)',
      );
      // ignore: avoid_print
      print('MESURE-A53-3 nbInscrits=${p.nbInscrits} '
          'nbPartantsAnalyses=${p.nbPartantsAnalyses}');
    }, () => client);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  A53-4 — CHEMIN DE RECRÉATION
  //  (`ia_memory_service.dart:9496`, `recreerPronosticsManquants`)
  //
  //  ── DÉFAUT ─────────────────────────────────────────────────────────────
  //  La recréation transmettait `course` ENTIÈRE au moteur : un cheval
  //  `estHorsCourse` y participait aux scores recréés.
  //
  //  ── CONTEXTE TEMPOREL (consigne) ──────────────────────────────────────
  //  La recréation ne doit JAMAIS employer une disqualification connue APRÈS
  //  la course pour modifier rétroactivement une capture historique. Le
  //  garde-fou existant `_autoriserRecerationPasse == false` refuse toute
  //  date cible ANTÉRIEURE à aujourd'hui : on le mesure ici (refus) et on
  //  n'applique le filtre QUE dans le périmètre accepté (journée courante),
  //  où le statut publié est celui de l'instant — pas une rétroaction.
  // ═════════════════════════════════════════════════════════════════════════
  test('A53-4 — la RECRÉATION exclut le cheval hors course, et reste refusée '
      'pour une date passée', () async {
    await remettreAZero();
    final jour = jourJjmmaaaa();

    // ── (a) DATE PASSÉE : le garde-fou existant refuse toujours ─────────────
    final hier = DateTime.now().subtract(const Duration(days: 1));
    final ZtReunion reunionPassee = _reunionSynthetique(
      coursKeyJour: '${hier.day.toString().padLeft(2, '0')}'
          '${hier.month.toString().padLeft(2, '0')}${hier.year}',
      heure: '14:30',
    );
    final int nbPasse =
        await IaMemoryService.instance.recreerPronosticsManquants(
      <ZtReunion>[reunionPassee],
      dateCible: hier,
    );
    expect(
      nbPasse,
      0,
      reason: 'aucune fabrication rétroactive : la date passée est refusée',
    );

    // ── (b) JOURNÉE COURANTE : le hors-course ne doit pas être recréé ───────
    final ZtReunion reunionJour = _reunionSynthetique(
      coursKeyJour: jour,
      heure: '23:59',
    );
    final int nbCrees =
        await IaMemoryService.instance.recreerPronosticsManquants(
      <ZtReunion>[reunionJour],
      dateCible: DateTime.now(),
    );
    expect(nbCrees, 1, reason: 'un pronostic est recréé');

    final p = IaMemoryService.instance.getPronostic('R1C1_$jour');
    expect(p, isNotNull);
    expect(
      p!.scoresIA.keys.toList(),
      <String>['1', '3'],
      reason: 'PREUVE ROUGE AVANT A53-4 : la recréation transmettait la course '
          'entière et le hors-course participait aux scores',
    );
    expect(
      p.nbPartantsAnalyses,
      2,
      reason: 'le périmètre analysé est celui des partants actifs',
    );
    expect(
      p.nbInscrits,
      3,
      reason: 'la recréation conserve l\'effectif réglementaire déclaré',
    );
    expect(
      p.nbInscrits,
      isNot(p.nbPartantsAnalyses),
      reason: 'effectif réglementaire (3) ≠ périmètre analysé (2)',
    );
    // ignore: avoid_print
    print('MESURE-A53-4 nbInscrits=${p.nbInscrits} '
        'nbPartantsAnalyses=${p.nbPartantsAnalyses}');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  A53-5 — DISQUALIFICATIONS SUCCESSIVES DES N°2 PUIS N°3
  //
  //  Le n°2 ne doit PAS réapparaître lors du second recalcul (statut déjà
  //  publié), et le périmètre doit décroître : [1, 2, 3] → [1, 3] → [1].
  // ═════════════════════════════════════════════════════════════════════════
  test('A53-5 — DQ successives n°2 puis n°3 : [1,2,3] → [1,3] → [1], '
      'le n°2 ne réapparaît pas', () async {
    await remettreAZero();
    final jour = jourJjmmaaaa();
    final courseKey = 'R1C1_$jour';
    statutCheval2 = 'PARTANT';
    statutCheval3 = 'PARTANT';

    final client = MockClient((http.Request r) async {
      if (r.url.path.contains('participants')) return reponseParticipants();
      if (r.url.path.contains('programme')) return reponseProgramme();
      return http.Response('{}', 404,
          headers: const {'content-type': 'application/json'});
    });

    await http.runWithClient(() async {
      // 1) les trois sont actifs
      await DataRefreshService.instance.refresh();
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      final IaPronostic pInit =
          IaMemoryService.instance.getPronostic(courseKey)!;
      expect(
        pInit.scoresIA.keys.toList(),
        <String>['1', '2', '3'],
        reason: 'état initial : les trois participent',
      );
      expect(
        pInit.nbPartantsAnalyses,
        3,
        reason: 'création : les trois partants actifs sont analysés',
      );

      // 2) le n°2 devient DISQUALIFIE
      statutCheval2 = 'DISQUALIFIE';
      await DataRefreshService.instance.refresh();
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      final p2 = IaMemoryService.instance.getPronostic(courseKey)!;
      expect(
        p2.scoresIA.keys.toList(),
        <String>['1', '3'],
        reason: 'après DQ du n°2 : [1, 3]',
      );

      // 3) le n°3 devient DISQUALIFIE (le n°2 l'est toujours)
      statutCheval3 = 'DISQUALIFIE';
      await DataRefreshService.instance.refresh();
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      final p3 = IaMemoryService.instance.getPronostic(courseKey)!;
      expect(
        p3.scoresIA.keys.toList(),
        <String>['1'],
        reason: 'après DQ du n°3 : [1] seulement',
      );
      expect(
        p3.scoresIA.containsKey('2'),
        isFalse,
        reason: 'le n°2 ne RÉAPPARAÎT pas au second recalcul',
      );

      // ── EFFECTIFS ────────────────────────────────────────────────────────
      // 1. L'effectif RÉGLEMENTAIRE (nombreDeclaresPartants) reste 3 : le
      //    filtrage du calcul ne touche jamais l'effectif de la course.
      final ZtCourse cFinal =
          DataRefreshService.instance.reunions.single.courses.single;
      expect(
        cFinal.nombreDeclaresPartants,
        3,
        reason: 'effectif réglementaire inchangé (3) malgré 2 exclusions',
      );
      // 2. ★ CONTRAT ARB-57 : `nbPartantsAnalyses` est la borne inférieure
      //    FIGÉE À LA CRÉATION (3 chevaux actifs au 1er refresh). Les deux
      //    recalculs la CONSERVENT — modifier cette valeur reviendrait à
      //    changer l'effectif réglementaire, ce que le contrat interdit.
      expect(
        p3.nbPartantsAnalyses,
        3,
        reason: 'ARB-57 : nbPartantsAnalyses conserve sa valeur de CRÉATION (3)',
      );
      expect(
        p3.nbPartantsAnalyses,
        pInit.nbPartantsAnalyses,
        reason: 'identique à la valeur enregistrée à la création',
      );
      // 3. Ce sont les SCORES qui portent l'exclusion : le périmètre réellement
      //    analysé décroît 3 → 2 → 1 (déjà vérifié par les listes de clés).
      expect(
        p3.scoresIA.length,
        1,
        reason: 'un seul cheval effectivement analysé au dernier recalcul',
      );
    }, () => client);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  A53-6 — AUCUN PARTANT ACTIF RESTANT
  //
  //  Trois chevaux tous hors course : aucun pronostic ne doit être créé, et
  //  aucune confirmation mensongère ne doit être produite.
  // ═════════════════════════════════════════════════════════════════════════
  test('A53-6 — aucun partant actif : aucun nouveau pronostic, aucune '
      'confirmation mensongère', () async {
    await remettreAZero();
    final jour = jourJjmmaaaa();
    final courseKey = 'R1C1_$jour';
    statutCheval2 = 'DISQUALIFIE';
    statutCheval3 = 'DISQUALIFIE';

    final client = MockClient((http.Request r) async {
      if (r.url.path.contains('participants')) {
        const Map<String, String> h = {'content-type': 'application/json'};
        return http.Response(
          json.encode({
            'participants': [
              {'numPmu': 1, 'nom': 'CHEVAL_1', 'statut': 'DISQUALIFIE'},
              {'numPmu': 2, 'nom': 'CHEVAL_2', 'statut': 'DISQUALIFIE'},
              {'numPmu': 3, 'nom': 'CHEVAL_3', 'statut': 'DISQUALIFIE'},
            ],
          }),
          200,
          headers: h,
        );
      }
      if (r.url.path.contains('programme')) return reponseProgramme();
      return http.Response('{}', 404,
          headers: const {'content-type': 'application/json'});
    });

    // ── Harnais : `AlertService.instance.alerts` est un historique
    //    CUMULATIF que `remettreAZero()` ne vide pas (les témoins précédents
    //    y laissent leurs propres alertes). On isole la scène en vidant
    //    l'historique AVANT le refresh — c'est l'outil prévu à cet effet
    //    (`reinitialiserHistoriquePourTest`), et il ne touche ni au service
    //    ni aux mécanismes testés.
    await AlertService.instance.reinitialiserHistoriquePourTest();
    IaBubbleOverlayState.reinitialiserCompteurAffichagePourTest();
    expect(
      AlertService.instance.alerts,
      isEmpty,
      reason: 'HARNAIS : historique d\'alertes vide avant la scène',
    );

    await http.runWithClient(() async {
      await DataRefreshService.instance.refresh();
      await Future<void>.delayed(const Duration(milliseconds: 1500));

      // Aucun pronostic actif créé (donc AUCUN `nbPartantsAnalyses` fabriqué).
      expect(
        IaMemoryService.instance.getPronostic(courseKey),
        isNull,
        reason: '« aucun partant actif ⇒ aucun nouveau pronostic »',
      );
      // L'effectif réglementaire, lui, reste connu de la course publiée.
      final ZtCourse cPubliee =
          DataRefreshService.instance.reunions.single.courses.single;
      expect(
        cPubliee.nombreDeclaresPartants,
        3,
        reason: 'les 3 chevaux restent DÉCLARÉS partants de la course',
      );

      // Aucune confirmation mensongère : ni alerte de recalcul réussi, ni bulle.
      final bool alerteSucces = AlertService.instance.alerts.any(
        (a) => a.titre.contains('Non-partant') &&
            a.message.contains('recalculé automatiquement'),
      );
      expect(
        alerteSucces,
        isFalse,
        reason: 'aucune annonce de recalcul réussi quand aucun pronostic n\'est produit',
      );

      // Aucune SUCCÈS n'est annoncé : le message de succès est le seul canal
      // de confirmation positive, et il est absent de l'historique ENTIER.
      expect(
        AlertService.instance.alerts.any(
          (a) => a.message.contains('recalculé automatiquement'),
        ),
        isFalse,
        reason: 'aucun succès de recalcul n\'est annoncé',
      );

      // Aucune bulle de confirmation n'a été demandée (compteur de demandes
      // d'affichage, indépendant de la présence d'un overlay monté).
      expect(
        IaBubbleOverlayState.nbDemandesAffichage,
        0,
        reason: 'aucune confirmation affichée à l\'utilisateur',
      );
    }, () => client);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  A53-7 — MÊMES NUMÉROS DANS UNE AUTRE COURSE / AUTRE JOURNÉE
  //
  //  Un cheval n°2 DISQUALIFIÉ dans R1C1 ne doit pas contaminer le n°2 d'une
  //  autre course (R1C2) ni celui d'une autre journée (autre dateStr).
  // ═════════════════════════════════════════════════════════════════════════
  test('A53-7 — les numéros identiques dans une autre course ou une autre '
      'journée restent intacts', () async {
    await remettreAZero();
    final jour = jourJjmmaaaa();

    // Journée DISTINCTE mais dans la fenêtre de rétention de la mémoire
    // (`_purgerVieuxPronostics` écarte toute fiche sans résultat de plus de
    // 90 jours — `_maxPronosticsAge`). Une date de 2020 serait donc purgée
    // par `_save()` avant même le refresh, et le `!` du harnais masquerait
    // la scène : on choisit J-2, qui n'est ni aujourd'hui ni expirée.
    final DateTime j2 = DateTime.now().subtract(const Duration(days: 2));
    final String jourAutre = '${j2.day.toString().padLeft(2, '0')}'
        '${j2.month.toString().padLeft(2, '0')}${j2.year}';
    expect(
      jourAutre == jour,
      isFalse,
      reason: 'HARNAIS : la journée « autre » est bien distincte de la courante',
    );

    // Fiche préexistante dans une AUTRE journée : R1C1_<J-2>, scores [1,3]
    final ZtReunion autreJour = _reunionSynthetique(
      coursKeyJour: jourAutre,
      heure: '14:30',
    );
    // On sème par enregistrerPronostic (mécanisme existant, pas de recalcul)
    final ZtCourse cAutre = autreJour.courses.single;
    await IaMemoryService.instance.enregistrerPronostic(
      courseKey: 'R1C1_$jourAutre',
      course: cAutre.copyWith(partants: <ZtPartant>[
        cAutre.partants[0],
        cAutre.partants[2],
      ]),
      partantsClasses: <ZtPartant>[
        cAutre.partants[0].copyWith(scoreIA: 80, rang: 1),
        cAutre.partants[2].copyWith(scoreIA: 60, rang: 2),
      ],
    );
    final avantAutreJour =
        IaMemoryService.instance.getPronostic('R1C1_$jourAutre');
    expect(
      avantAutreJour!.scoresIA.keys.toList(),
      <String>['1', '3'],
      reason: 'HARNAIS : fiche semée dans une autre journée',
    );

    // Fiche préexistante dans une AUTRE course (R1C2) de la journée courante
    final ZtReunion autreCourse = _reunionSynthetique(
      coursKeyJour: jour,
      heure: '16:30',
      numCourse: 2,
    );
    final ZtCourse cAutre2 = autreCourse.courses.single;
    await IaMemoryService.instance.enregistrerPronostic(
      courseKey: 'R1C2_$jour',
      course: cAutre2.copyWith(partants: <ZtPartant>[
        cAutre2.partants[0],
        cAutre2.partants[2],
      ]),
      partantsClasses: <ZtPartant>[
        cAutre2.partants[0].copyWith(scoreIA: 77, rang: 1),
        cAutre2.partants[2].copyWith(scoreIA: 55, rang: 2),
      ],
    );
    expect(
      IaMemoryService.instance.getPronostic('R1C2_$jour')!.scoresIA
          .keys.toList(),
      <String>['1', '3'],
      reason: 'HARNAIS : fiche semée dans une autre course',
    );

    // ── Le n°2 de R1C1 est DISQUALIFIÉ ─────────────────────────────────
    statutCheval2 = 'DISQUALIFIE';
    statutCheval3 = 'PARTANT';
    final client = MockClient((http.Request r) async {
      if (r.url.path.contains('participants')) return reponseParticipants();
      if (r.url.path.contains('programme')) return reponseProgramme();
      return http.Response('{}', 404,
          headers: const {'content-type': 'application/json'});
    });

    await http.runWithClient(() async {
      await DataRefreshService.instance.refresh();
      await Future<void>.delayed(const Duration(milliseconds: 1500));

      final p = IaMemoryService.instance.getPronostic('R1C1_$jour');
      expect(p, isNotNull);
      expect(
        p!.scoresIA.keys.toList(),
        <String>['1', '3'],
        reason: 'R1C1 exclut bien le n°2 hors course',
      );

      // Les AUTRES fiches doivent être strictement intactes.
      final apresAutreJour =
          IaMemoryService.instance.getPronostic('R1C1_$jourAutre');
      final apresAutreCourse =
          IaMemoryService.instance.getPronostic('R1C2_$jour');
      expect(
        apresAutreJour!.scoresIA.keys.toList(),
        <String>['1', '3'],
        reason: 'aucune contamination de R1C1_$jourAutre (autre journée)',
      );
      expect(
        apresAutreJour.scoresIA,
        avantAutreJour.scoresIA,
        reason: 'les scores de l\'autre journée sont inchangés',
      );
      expect(
        apresAutreCourse!.scoresIA.keys.toList(),
        <String>['1', '3'],
        reason: 'aucune contamination de R1C2 de la journée courante',
      );
    }, () => client);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  A53-8 — CAS DISCRIMINANT DE L'EFFECTIF : 8 INSCRITS OFFICIELS,
  //           1 DISQUALIFIE, 7 ANALYSÉS
  //
  //  ── LE CAS QUE LA RÉPARATION DU TRANSPORT REND TRANCHABLE ──────────────
  //  ARB-57.1 : « Simple Placé paie 2 places de 4 à 7 inscrits, 3 places dès
  //  8 inscrits ». Avec 8 inscrits officiels et 7 chevaux analysés, le
  //  troisième est PAYÉ (3 places). Sans `nbInscrits` transporté, la fiche
  //  valait `null` : la règle retombait sur la borne inférieure (7 < 8) et
  //  rendait « indéterminé ».
  //
  //  Le témoin passe par le chemin RÉEL de l'isolate (`refresh()`), avec un
  //  programme déclarant 8 partants et un seul cheval hors course.
  // ═════════════════════════════════════════════════════════════════════════
  test('A53-8 — 8 inscrits officiels, 1 disqualifié, 7 analysés : '
      'nbInscrits == 8, nbPartantsAnalyses == 7, verdict du 3e payé',
      () async {
    await remettreAZero();
    final jour = jourJjmmaaaa();

    // Programme et participants à HUIT chevaux, le n°4 DISQUALIFIE.
    http.Response programme8() {
      const Map<String, String> h = {'content-type': 'application/json'};
      final dep = DateTime.now().add(const Duration(hours: 3));
      return http.Response(
        json.encode({
          'programme': {
            'reunions': [
              {
                'numOfficiel': 1,
                'hippodrome': {
                  'libelleLong': 'VINCENNES (FRANCE)',
                  'libelleCourt': 'VINCENNES',
                },
                'courses': [
                  {
                    'numOrdre': 1,
                    'libelle': 'PRIX A53 HUIT INSCRITS',
                    'discipline': 'ATTELE',
                    'distance': 2100,
                    'montantPrix': 30000,
                    'nombreDeclaresPartants': 8,
                    'paris': <Map<String, dynamic>>[],
                    'heureDepart': dep.millisecondsSinceEpoch,
                  }
                ],
              }
            ],
          },
        }),
        200,
        headers: h,
      );
    }

    http.Response participants8() {
      const Map<String, String> h = {'content-type': 'application/json'};
      return http.Response(
        json.encode({
          'participants': [
            {'numPmu': 1, 'nom': 'CHEVAL_1', 'statut': 'PARTANT'},
            {'numPmu': 2, 'nom': 'CHEVAL_2', 'statut': 'PARTANT'},
            {'numPmu': 3, 'nom': 'CHEVAL_3', 'statut': 'PARTANT'},
            {'numPmu': 4, 'nom': 'CHEVAL_4', 'statut': 'DISQUALIFIE'},
            {'numPmu': 5, 'nom': 'CHEVAL_5', 'statut': 'PARTANT'},
            {'numPmu': 6, 'nom': 'CHEVAL_6', 'statut': 'PARTANT'},
            {'numPmu': 7, 'nom': 'CHEVAL_7', 'statut': 'PARTANT'},
            {'numPmu': 8, 'nom': 'CHEVAL_8', 'statut': 'PARTANT'},
          ],
        }),
        200,
        headers: h,
      );
    }

    final client8 = MockClient((http.Request r) async {
      if (r.url.path.contains('participants')) return participants8();
      if (r.url.path.contains('programme')) return programme8();
      return http.Response('{}', 404,
          headers: const {'content-type': 'application/json'});
    });

    await http.runWithClient(() async {
      await DataRefreshService.instance.refresh();
      await Future<void>.delayed(const Duration(milliseconds: 1800));

      final ZtCourse c =
          DataRefreshService.instance.reunions.single.courses.single;
      expect(c.partants.length, 8, reason: 'les 8 chevaux sont publiés');
      expect(
        c.partants.where((p) => p.estHorsCourse).map((p) => p.numero).toList(),
        <String>['4'],
        reason: 'seul le n°4 est hors course',
      );
      expect(
        c.nombreDeclaresPartants,
        8,
        reason: 'le programme déclare 8 partants',
      );

      final p = IaMemoryService.instance.getPronostic('R1C1_$jour');
      expect(p, isNotNull, reason: 'un pronostic est créé');
      // 7 chevaux EFFECTIVEMENT analysés (le n°4 est exclu du calcul).
      expect(
        p!.scoresIA.keys.toList(),
        <String>['1', '2', '3', '5', '6', '7', '8'],
        reason: 'sept chevaux analysés, le disqualifié exclu',
      );
      expect(
        p.nbPartantsAnalyses,
        7,
        reason: 'périmètre réellement analysé = 7',
      );
      // ★ L'ÉPREUVE : l'effectif RÉGLEMENTAIRE a traversé l'isolate.
      //   AVANT réparation : `nbInscrits` valait null.
      expect(
        p.nbInscrits,
        8,
        reason: 'PREUVE ROUGE AVANT RÉPARATION : nbInscrits valait null, '
            'l\'effectif officiel était perdu au retour d\'isolate',
      );
      expect(
        p.nbInscrits,
        isNot(p.nbPartantsAnalyses),
        reason: 'inscrits (8) ≠ analysés (7)',
      );

      // ── Le VERDICT du troisième, par la fonction réglementaire EXISTANTE ──
      expect(
        verdictPlace(
          rang: 3,
          nbInscrits: p.nbInscrits,
          nbPartantsAnalyses: p.nbPartantsAnalyses!,
          dateObservation: DateTime.now(),
        ),
        VerdictPlaceReglementaire.paye,
        reason: 'ARB-57.1 : 8 inscrits ⇒ 3 places ⇒ le troisième est payé',
      );
      // Sans l'effectif officiel, la même entrée serait INDÉTERMINÉE :
      // c'est exactement ce que la perte de `nbInscrits` produisait.
      expect(
        verdictPlace(
          rang: 3,
          nbInscrits: null,
          nbPartantsAnalyses: p.nbPartantsAnalyses!,
          dateObservation: DateTime.now(),
        ),
        VerdictPlaceReglementaire.indetermine,
        reason: 'CONTRE-ÉPREUVE : sans nbInscrits, 7 analysés < 8 ⇒ indéterminé',
      );
      // ignore: avoid_print
      print('MESURE-A53-8 nbInscrits=${p.nbInscrits} '
          'nbPartantsAnalyses=${p.nbPartantsAnalyses} '
          'verdictRang3=${verdictPlace(rang: 3, nbInscrits: p.nbInscrits, nbPartantsAnalyses: p.nbPartantsAnalyses!, dateObservation: DateTime.now())}');
    }, () => client8);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  A53-9 — COMPATIBILITÉ : un ANCIEN JSON sans la clé rend `null`
  //           (aucun effectif inventé, aucune migration historique)
  // ═════════════════════════════════════════════════════════════════════════
  test('A53-9 — sérialisation : aller-retour conserve l\'effectif, et un '
      'ancien JSON sans la clé rend null', () async {
    ZtPartant partant(String n) => ZtPartant(
          numero: n,
          nom: 'CHEVAL_$n',
          driver: 'D$n',
          entraineur: 'E$n',
          proprietaire: 'P$n',
          gains: '10000',
          record: '1\'15"0',
          musique: '1a 2a 3a',
          cote: '5.0',
          ageSexe: '5H',
          statutPmu: 'PARTANT',
        );

    final ZtCourse avec = ZtCourse(
      numCourse: 1,
      anchor: '11',
      nom: 'PRIX A53 SERIALISATION',
      heure: '14:30',
      distance: '2850m',
      prix: '30000',
      type: 'Trot Attelé',
      piste: 'bon',
      categorie: 'Course D',
      isQuinte: false,
      pronosticZt: const <int>[1],
      dateStr: '01012027',
      nombreDeclaresPartants: 8,
      partants: <ZtPartant>[partant('1'), partant('2')],
    );

    final Map<String, dynamic> json = avec.toJson();
    expect(
      json['nombre_declares_partants'],
      8,
      reason: 'la clé de transport est écrite',
    );
    final ZtCourse relu = ZtCourse.fromJson(json);
    expect(
      relu.nombreDeclaresPartants,
      8,
      reason: 'l\'effectif réglementaire survit à l\'aller-retour JSON',
    );

    // ── ANCIEN JSON : la clé est ABSENTE → null, jamais une valeur inventée ──
    final Map<String, dynamic> ancien = Map<String, dynamic>.from(json)
      ..remove('nombre_declares_partants');
    final ZtCourse ancienRelu = ZtCourse.fromJson(ancien);
    expect(
      ancienRelu.nombreDeclaresPartants,
      isNull,
      reason: 'compatibilité : un JSON antérieur rend null (non conservé)',
    );

    // ── Effectif INCONNU : la clé n'est pas écrite du tout ──────────────────
    final ZtCourse sans = ZtCourse(
      numCourse: 1,
      anchor: '11',
      nom: 'PRIX A53 SANS EFFECTIF',
      heure: '14:30',
      distance: '2850m',
      prix: '30000',
      type: 'Trot Attelé',
      piste: 'bon',
      categorie: 'Course D',
      isQuinte: false,
      pronosticZt: const <int>[1],
      dateStr: '01012027',
      partants: <ZtPartant>[partant('1')],
    );
    expect(
      sans.toJson().containsKey('nombre_declares_partants'),
      isFalse,
      reason: 'aucune clé, aucun null propagé dans un JSON historique',
    );
  });
}

/// Réunion synthétique minimale : 3 partants, le n°2 hors course.
///
/// `heure` est réglée sur 23:59 pour que `heureSurDateProgramme` tombe bien
/// sur `coursKeyJour` (le tri de la recréation porte sur ce jour-là).
ZtReunion _reunionSynthetique({
  required String coursKeyJour,
  required String heure,
  int numCourse = 1,
}) {
  ZtPartant partant(String n, String statut) => ZtPartant(
        numero: n,
        nom: 'CHEVAL_$n',
        driver: 'D$n',
        entraineur: 'E$n',
        proprietaire: 'P$n',
        gains: '10000',
        record: '1\'15"0',
        musique: '1a 2a 3a',
        cote: '5.0',
        ageSexe: '5H',
        statutPmu: statut,
      );

  return ZtReunion(
    code: 'R1',
    lieu: 'Vincennes',
    discipline: 'Trot',
    dateStr: coursKeyJour,
    courses: <ZtCourse>[
      ZtCourse(
        numCourse: numCourse,
        anchor: '1$numCourse',
        nom: 'PRIX A53 RECREATION',
        heure: heure,
        distance: '2850m',
        prix: '30000',
        type: 'Trot Attelé',
        piste: 'bon',
        categorie: 'Course D',
        isQuinte: false,
        pronosticZt: const <int>[1, 3],
        dateStr: coursKeyJour,
        nombreDeclaresPartants: 3,
        partants: <ZtPartant>[
          partant('1', 'PARTANT'),
          partant('2', 'DISQUALIFIE'),
          partant('3', 'PARTANT'),
        ],
      ),
    ],
  );
}
