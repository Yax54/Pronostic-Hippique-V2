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
          {'numPmu': 2, 'nom': 'CHEVAL_2', 'statut': 'DISQUALIFIE'},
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
}
