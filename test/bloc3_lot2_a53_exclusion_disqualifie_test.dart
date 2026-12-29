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
import 'package:pronostic_hippique/services/arrivee_officielle_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/elo_service.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDownAll(() => DataRefreshService.instance.dispose());

  /// Statut officiel PUBLIÉ pour le cheval n°2. Modifiable à chaud : c'est la
  /// SEULE donnée que la scène A53-2 fait varier entre deux rafraîchissements
  /// (« les autres données restent identiques »).
  String statutCheval2 = 'PARTANT';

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
          {'numPmu': 3, 'nom': 'CHEVAL_3', 'statut': 'PARTANT'},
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

      // Cohérence du périmètre analysé (aucune formule touchée).
      expect(
        p1.nbPartantsAnalyses,
        2,
        reason: 'nbPartantsAnalyses décrit le périmètre réellement analysé',
      );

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

      final p2 = IaMemoryService.instance.getPronostic(courseKey);
      expect(
        p2!.scoresIA.keys.toList(),
        <String>['1', '3'],
        reason: 'PREUVE ROUGE AVANT A53-2 : le pronostic obsolète [1, 2, 3] '
            'était conservé (signature inchangée + anti-doublon)',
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
  });
}

/// Réunion synthétique minimale : 3 partants, le n°2 hors course.
///
/// `heure` est réglée sur 23:59 pour que `heureSurDateProgramme` tombe bien
/// sur `coursKeyJour` (le tri de la recréation porte sur ce jour-là).
ZtReunion _reunionSynthetique({
  required String coursKeyJour,
  required String heure,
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
        numCourse: 1,
        anchor: '11',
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
