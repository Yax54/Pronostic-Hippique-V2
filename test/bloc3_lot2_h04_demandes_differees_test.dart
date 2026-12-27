// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 2 — §7 H-04 : SEPT TÉMOINS COMPORTEMENTAUX
//
//  OBJET (consigne §7) :
//    « Rattacher toute demande différée à la génération de service valide ;
//      annuler les demandes rendues obsolètes par un reset ; interdire la
//      relance depuis un cycle antérieur au reset ; préserver la coalescence
//      et le rejeu des demandes tardives légitimes ; conserver l'intention
//      de rafraîchissement forcé. »
//
//  TÉMOINS EXIGÉS :
//    1. demandes simultanées          → UN seul cycle (coalescence, M5-a)
//    2. demande tardive               → rejouée UNE fois (H-04)
//    3. reset pendant le chargement   → aucune réécriture
//    4. reset avant le rejeu          → la demande NE survit PAS au reset
//    5. aucune réécriture après reset
//    6. récupération légitime après reset
//    7. M5-a / M7-a préservés
//
//  ── COMMENT LA FENÊTRE EST RENDUE OBSERVABLE, SANS TOUCHER AU PRODUIT ────
//  Le mécanisme H-04 distingue deux natures de demande concurrente selon
//  `_chargementTermine` (data_refresh_service.dart:270). La fenêtre utile est
//  donc : « chargement réseau TERMINÉ, cycle ENCORE EN VOL ». Elle dure quelques
//  microtâches en production — intestable telle quelle.
//
//  Deux points d'attente EXISTANTS, DÉJÀ PUBLICS dans le service, sont utilisés
//  sans qu'aucune ligne de production ne soit modifiée :
//    • `injecterCloturePourTest(ClotureTemporellePronostic)` (l.1365) — la
//      clôture T−10 est appelée à la QUEUE du cycle, APRÈS la pose de
//      `_chargementTermine = true` (l.961) et AVANT le `finally` (l.1283).
//      Une sous-classe de `ClotureTemporellePronostic` y retient la reprise
//      sur un `Completer` : la fenêtre « demande tardive » devient mesurable.
//    • le `MockClient` du harnais — sa réponse peut être retenue sur un
//      `Completer` : la fenêtre « reset pendant le chargement » devient
//      mesurable.
//
//  ⚠️ CE FICHIER NE MODIFIE AUCUNE RÈGLE MÉTIER. Aucune formule, aucun poids,
//     aucun seuil, aucune règle financière, aucune règle de conservation ou de
//     purge. `_clotureInjectee` et `_horlogeCloture` existaient déjà et sont
//     `@visibleForTesting` depuis les raccordements antérieurs.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/cloture_temporelle_pronostic.dart';
import 'package:pronostic_hippique/services/cote_tracker_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';

// ─────────────────────── Clôture retenue sur un Completer ────────────────

/// Sous-classe de la clôture de production : `appliquer` attend que le témoin
/// libère la barrière. C'est la SEULE différence — le reste est hérité.
///
/// Utilisée pour rendre observable la fenêtre « le chargement réseau est
/// terminé mais le cycle est encore en vol ».
class _ClotureRetenue extends ClotureTemporellePronostic {
  _ClotureRetenue() : super();

  final Completer<void> barriere = Completer<void>();
  int appels = 0;

  @override
  Future<ResultatCloture> appliquer({
    required List<dynamic> reunions,
    required DateTime instant,
  }) async {
    appels++;
    if (reunions.isNotEmpty) {
      await barriere.future;
    }
    return const ResultatCloture(
      examinees: 0,
      issues: <String, IssueCloture>{},
      verrousPoses: 0,
      verrousDejaPoses: 0,
      echecs: 0,
      diagnostic: 'barrière de témoin H-04',
    );
  }
}

// ───────────────────────────── Réseau simulé ─────────────────────────────

/// Programme PMU minimal, une réunion, une course.
String _programmeJson(DateTime depart) => jsonEncode(<String, Object?>{
      'programme': <String, Object?>{
        'reunions': <Object?>[
          <String, Object?>{
            'numOfficiel': 1,
            'statut': 'PROGRAMME',
            'hippodrome': <String, Object?>{
              'libelleCourt': 'VINCENNES',
              'code': 'VIN',
              'libelleLong': 'HIPPODROME DE VINCENNES',
            },
            'courses': <Object?>[
              <String, Object?>{
                'numReunion': 1,
                'numOrdre': 1,
                'libelle': 'PRIX H04 TEMOIN',
                'libelleCourt': 'PRIX H04 TEMOIN',
                'heureDepart': depart.millisecondsSinceEpoch,
                'distance': 2700,
                'discipline': 'ATTELE',
                'specialite': 'ATTELE',
                'montantPrix': 50000,
                'nombreDeclaresPartants': 2,
                'statut': 'PROGRAMME',
                'paris': <Object?>[],
              },
            ],
          },
        ],
      },
    });

/// Compte les appels « programme du jour » (chemin `.../programme/<date>`).
bool _estAppelProgramme(Uri u) {
  final segs = u.pathSegments;
  final i = segs.indexOf('programme');
  if (i < 0) return false;
  return segs.length == i + 2;
}

class _Pmu {
  final List<Uri> requetes = <Uri>[];

  /// Si non nul, la réponse « programme » attend ce `Completer`.
  Completer<void>? barriereReseau;

  http.Client get client => MockClient((http.Request request) async {
        requetes.add(request.url);
        final String chemin = request.url.path;
        final DateTime depart = DateTime.now().add(const Duration(hours: 3));

        if (chemin.contains('/participants')) {
          return http.Response(
            jsonEncode(<String, Object?>{
              'participants': <Object?>[
                <String, Object?>{
                  'numPmu': 1,
                  'nom': 'CHEVAL_H04_UN',
                  'statut': 'PARTANT',
                  'age': 6,
                  'sexe': 'H',
                },
              ],
            }),
            200,
            headers: const <String, String>{'content-type': 'application/json'},
          );
        }
        if (chemin.contains('/performances-detaillees')) {
          return http.Response('{"coursesCourues": []}', 200,
              headers: const <String, String>{'content-type': 'application/json'});
        }
        if (chemin.contains('/rapports-definitifs')) {
          return http.Response('[]', 200,
              headers: const <String, String>{'content-type': 'application/json'});
        }
        if (_estAppelProgramme(request.url)) {
          final Completer<void>? b = barriereReseau;
          if (b != null) await b.future;
          return http.Response(_programmeJson(depart), 200,
              headers: const <String, String>{'content-type': 'application/json'});
        }
        return http.Response(_programmeJson(depart), 200,
            headers: const <String, String>{'content-type': 'application/json'});
      });

  int get appelsProgramme => requetes.where(_estAppelProgramme).length;
}

void _preparer() {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  ZoneTurfService.viderCachePourResetComplet();
  DataRefreshService.instance.viderMemoirePourResetComplet();
  DataRefreshService.instance.retablirCloturePourTest();
  DataRefreshService.instance.retablirHorlogeCloturePourTest();
  CoteTrackerService.instance.arreter();
}

/// Laisse la machine asynchrone progresser (plusieurs microtâches + I/O
/// simulée). Aucun `pump` : ces témoins ne montent aucun widget.
Future<void> _laisserPasser({int tours = 25}) async {
  for (int i = 0; i < tours; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ═══════════════════════════════════════════════════════════════════════
  //  H04-1 — DEMANDES SIMULTANÉES : COALESCENCE (M5-a)
  //
  //  Deux `refresh()` réellement simultanés ne créent jamais deux cycles :
  //  le second voit `_loading == true` et ressort sans rien émettre.
  // ═══════════════════════════════════════════════════════════════════════
  test('H04-1 — deux demandes simultanées : un seul cycle', () async {
    _preparer();
    final pmu = _Pmu()..barriereReseau = Completer<void>();

    await http.runWithClient(() async {
      // Les deux demandes sont engagées AVANT tout `await` : elles sont
      // simultanées par construction.
      final f1 = DataRefreshService.instance.refresh();
      final f2 = DataRefreshService.instance.refresh();

      await _laisserPasser(tours: 12);
      // La première est en vol ; la seconde a été coalescée (ou mise en
      // attente, mais `_chargementTermine` est encore faux ⇒ coalescée).
      pmu.barriereReseau!.complete();
      await Future.wait(<Future<void>>[f1, f2]);
      await _laisserPasser();

      debugPrint('[MESURE H04-1] demandes simultanees : '
          'appelsProgramme=${pmu.appelsProgramme}');

      expect(pmu.appelsProgramme, 1,
          reason: 'deux demandes simultanées = UN cycle (verrou M5-a)');
    }, () => pmu.client);

    CoteTrackerService.instance.arreter();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  H04-2 — DEMANDE TARDIVE : REJOUÉE UNE FOIS
  //
  //  La demande arrive APRÈS la fin du chargement réseau : le cycle en vol a
  //  déjà lu la source, sa donnée peut être antérieure. Elle est mémorisée et
  //  rejouée UNE fois — donc deux cycles au total, pas trois.
  // ═══════════════════════════════════════════════════════════════════════
  test('H04-2 — demande tardive : rejouée exactement une fois', () async {
    _preparer();
    final pmu = _Pmu();
    final cloture = _ClotureRetenue();
    DataRefreshService.instance.injecterCloturePourTest(cloture);

    await http.runWithClient(() async {
      final cycle1 = DataRefreshService.instance.refresh();

      // Attendre que le cycle 1 ait fini son chargement réseau et se soit
      // arrêté sur la barrière de clôture (donc `_chargementTermine == true`).
      for (int i = 0; i < 40 && cloture.appels == 0; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(cloture.appels, greaterThan(0),
          reason: 'la clôture doit avoir été atteinte : la fenêtre est ouverte');
      expect(DataRefreshService.instance.loading, isTrue,
          reason: 'le cycle est encore EN VOL : la demande sera donc tardive');

      final int avantDemande = pmu.appelsProgramme;

      // ── La demande TARDIVE ───────────────────────────────────────────
      final tardive = DataRefreshService.instance.refresh();
      await _laisserPasser(tours: 6);

      // Elle n'a PAS émis de cycle immédiat : elle est mémorisée.
      expect(pmu.appelsProgramme, avantDemande,
          reason: 'une demande tardive est mémorisée, pas exécutée sur place');

      // ── Libérer la barrière : le cycle 1 se termine et rejoue ────────
      cloture.barriere.complete();
      await cycle1;
      await _laisserPasser(tours: 40);
      await tardive;

      debugPrint('[MESURE H04-2] demande tardive : '
          'appelsProgramme=${pmu.appelsProgramme} '
          '(attendu 2 = cycle initial + UN rejeu)');

      expect(pmu.appelsProgramme, 2,
          reason: 'demande tardive = UN rejeu, jamais deux (aucune boucle)');
      expect(DataRefreshService.instance.loading, isFalse);
    }, () => pmu.client);

    DataRefreshService.instance.retablirCloturePourTest();
    CoteTrackerService.instance.arreter();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  H04-3 — RESET PENDANT LE CHARGEMENT : AUCUNE RÉÉCRITURE
  //
  //  Le cycle est suspendu sur le réseau ; un reset complet s'exécute ; la
  //  réponse arrive ensuite. Rien ne doit être réécrit : ni les réunions, ni
  //  la date de dernière réussite.
  // ═══════════════════════════════════════════════════════════════════════
  test('H04-3 — reset pendant le chargement : aucune réécriture', () async {
    _preparer();
    final pmu = _Pmu()..barriereReseau = Completer<void>();

    await http.runWithClient(() async {
      final cycle = DataRefreshService.instance.refresh();
      await _laisserPasser(tours: 12);

      // Le cycle est en vol sur le réseau.
      expect(DataRefreshService.instance.loading, isTrue);

      // ── RESET COMPLET, pendant le chargement ─────────────────────────
      await DataRefreshService.instance.executerResetComplet(() async {});
      ZoneTurfService.viderCachePourResetComplet();

      expect(DataRefreshService.instance.reunions, isEmpty);
      expect(DataRefreshService.instance.lastRefresh, isNull);

      // ── La réponse arrive APRÈS le reset ──────────────────────────────
      pmu.barriereReseau!.complete();
      await cycle;
      await _laisserPasser();

      debugPrint('[MESURE H04-3] reset pendant chargement : '
          'reunions=${DataRefreshService.instance.reunions.length} '
          'lastRefresh=${DataRefreshService.instance.lastRefresh} '
          'lastError=${DataRefreshService.instance.lastError}');

      expect(DataRefreshService.instance.reunions, isEmpty,
          reason: 'un cycle antérieur au reset ne doit pas repeupler la RAM');
      expect(DataRefreshService.instance.lastRefresh, isNull,
          reason: 'une réussite antérieure au reset ne doit pas être publiée');
    }, () => pmu.client);

    CoteTrackerService.instance.arreter();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  H04-4 — RESET AVANT LE REJEU : LA DEMANDE NE SURVIT PAS
  //
  //  La demande tardive a été mémorisée. Un reset complet survient AVANT que
  //  le cycle ne se termine. Le rejeu doit être ANNULÉ : aucune relance issue
  //  d'un cycle antérieur au reset.
  // ═══════════════════════════════════════════════════════════════════════
  test('H04-4 — reset avant le rejeu : la demande est annulée', () async {
    _preparer();
    final pmu = _Pmu();
    final cloture = _ClotureRetenue();
    DataRefreshService.instance.injecterCloturePourTest(cloture);

    await http.runWithClient(() async {
      final cycle1 = DataRefreshService.instance.refresh();

      for (int i = 0; i < 40 && cloture.appels == 0; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(cloture.appels, greaterThan(0));

      // Demande TARDIVE mémorisée (génération courante).
      DataRefreshService.instance.refresh();
      await _laisserPasser(tours: 6);

      final int avantReset = pmu.appelsProgramme;

      // ── RESET COMPLET, avant la fin du cycle et avant le rejeu ────────
      await DataRefreshService.instance.executerResetComplet(() async {});
      ZoneTurfService.viderCachePourResetComplet();

      // ── Libérer le cycle : il se termine, mais ne doit RIEN relancer ──
      cloture.barriere.complete();
      await cycle1;
      await _laisserPasser(tours: 40);

      debugPrint('[MESURE H04-4] reset avant rejeu : '
          'appelsProgramme=$avantReset -> ${pmu.appelsProgramme}');

      expect(pmu.appelsProgramme, avantReset,
          reason: 'aucune relance ne doit naître d\'un cycle antérieur au reset');
      expect(DataRefreshService.instance.loading, isFalse);
      expect(DataRefreshService.instance.reunions, isEmpty,
          reason: 'le reset doit rester effectif après la reprise du cycle');
    }, () => pmu.client);

    DataRefreshService.instance.retablirCloturePourTest();
    CoteTrackerService.instance.arreter();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  H04-5 — AUCUNE RÉÉCRITURE APRÈS RESET (cache persistant)
  //
  //  Le cycle antérieur au reset ne doit laisser AUCUNE clé de cache derrière
  //  lui : ni la donnée, ni son horodatage.
  // ═══════════════════════════════════════════════════════════════════════
  test('H04-5 — reset pendant le chargement : aucune clé de cache réécrite',
      () async {
    _preparer();
    final pmu = _Pmu()..barriereReseau = Completer<void>();

    final List<String> clesAvant = <String>[];

    await http.runWithClient(() async {
      final cycle = DataRefreshService.instance.refresh();
      await _laisserPasser(tours: 12);

      await DataRefreshService.instance.executerResetComplet(() async {});
      ZoneTurfService.viderCachePourResetComplet();

      final prefs = await SharedPreferences.getInstance();
      clesAvant.addAll(prefs.getKeys());

      pmu.barriereReseau!.complete();
      await cycle;
      await _laisserPasser();

      final prefs2 = await SharedPreferences.getInstance();
      final List<String> nouvelles = prefs2
          .getKeys()
          .where((k) => k.startsWith('cache_reunions_'))
          .toList()
          .where((k) => !clesAvant.contains(k))
          .toList();

      debugPrint('[MESURE H04-5] cles de cache reecrites apres reset = '
          '${nouvelles.length} $nouvelles');

      expect(nouvelles, isEmpty,
          reason: 'aucune clé de cache de réunions ne doit être recréée par un '
              'cycle antérieur au reset');
    }, () => pmu.client);

    CoteTrackerService.instance.arreter();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  H04-6 — RÉCUPÉRATION LÉGITIME APRÈS RESET
  //
  //  Le reset ne doit pas rendre le service inutilisable : un rafraîchissement
  //  postérieur au reset fonctionne normalement et publie ses données.
  // ═══════════════════════════════════════════════════════════════════════
  test('H04-6 — après un reset, un rafraîchissement légitime aboutit', () async {
    _preparer();
    final pmu = _Pmu()..barriereReseau = Completer<void>();

    await http.runWithClient(() async {
      final cycle = DataRefreshService.instance.refresh();
      await _laisserPasser(tours: 12);
      pmu.barriereReseau!.complete();
      await cycle;
      await _laisserPasser();

      // Un reset complet est passé.
      await DataRefreshService.instance.executerResetComplet(() async {});
      ZoneTurfService.viderCachePourResetComplet();

      expect(DataRefreshService.instance.reunions, isEmpty);
      final int generationApres = DataRefreshService.instance.generationCache;

      // ── Un cycle POSTÉRIEUR au reset ─────────────────────────────────
      pmu.barriereReseau = null;
      await DataRefreshService.instance.refresh();
      await _laisserPasser();

      debugPrint('[MESURE H04-6] apres reset : '
          'generation=$generationApres reunions='
          '${DataRefreshService.instance.reunions.length} '
          'issue=${DataRefreshService.instance.derniereIssue?.name}');

      expect(DataRefreshService.instance.reunions, isNotEmpty,
          reason: 'le service doit rester utilisable après un reset');
      expect(DataRefreshService.instance.derniereIssue, IssueChargement.complet);
      expect(DataRefreshService.instance.generationCache, greaterThanOrEqualTo(generationApres),
          reason: 'la génération ne redescend jamais');
    }, () => pmu.client);

    CoteTrackerService.instance.arreter();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  H04-7 — M5-a ET M7-a PRÉSERVÉS
  //
  //  M5-a : deux demandes simultanées = UN cycle.
  //  M7-a : deux cycles SÉQUENTIELS = DEUX interrogations de la source.
  //  Le mécanisme H-04 ne doit avoir cassé ni l'un ni l'autre.
  // ═══════════════════════════════════════════════════════════════════════
  test('H04-7 — M7-a préservé : deux cycles séquentiels, deux interrogations',
      () async {
    _preparer();
    final pmu = _Pmu();

    await http.runWithClient(() async {
      await DataRefreshService.instance.refresh();
      await _laisserPasser();
      final int apres1 = pmu.appelsProgramme;

      await DataRefreshService.instance.refresh();
      await _laisserPasser();
      final int apres2 = pmu.appelsProgramme;

      debugPrint('[MESURE H04-7] M7-a : apres1=$apres1 apres2=$apres2');

      expect(apres1, 1, reason: 'premier cycle : une interrogation de la source');
      expect(apres2, 2,
          reason: 'deuxième cycle séquentiel : la source est réinterrogée '
              '(M7-a). H-04 ne doit pas avoir transformé cela en cache.');

      // ── M5-a, dans ce même état : simultané = UN seul cycle ──────────
      pmu.requetes.clear();
      pmu.barriereReseau = Completer<void>();
      final f1 = DataRefreshService.instance.refresh();
      final f2 = DataRefreshService.instance.refresh();
      await _laisserPasser(tours: 12);
      pmu.barriereReseau!.complete();
      await Future.wait(<Future<void>>[f1, f2]);
      await _laisserPasser();

      debugPrint('[MESURE H04-7] M5-a : appels=${pmu.appelsProgramme}');

      expect(pmu.appelsProgramme, 1,
          reason: 'M5-a : deux demandes simultanées restent UN cycle');
    }, () => pmu.client);

    CoteTrackerService.instance.arreter();
  });
}
