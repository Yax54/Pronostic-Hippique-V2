// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 2 — §5.3 : RÉSOLUTION DE LA CIBLE D'UN DEEP-LINK D'ALERTE
//  `AlertService.resoudreCibleDeepLink` — TÉMOINS PERMANENTS
//
//  ── LE DÉFAUT QUE CES TÉMOINS INTERDISENT DE RÉINTRODUIRE ────────────────
//
//  Le payload natif (`deep_link_course_key`) porte un **`id` d'alerte**, pas
//  une identité officielle. L'ancien code le rapprochait des suivis par
//  `contains`, puis par `identitesCompatibles` (jour inconnu ⇒ `true`), et
//  `_scrollToCourse` retombait sur la PREMIÈRE carte. Un tap sur une
//  notification d'hier pouvait ainsi ouvrir le suivi d'aujourd'hui.
//
//  ── CE QUE CES TÉMOINS EXIGENT, ET QUE LA PRODUCTION DOIT TENIR ──────────
//
//   ① une liaison durable EXACTE (`payload == storageKey` d'un suivi) dont le
//      suivi porte un JOUR DE PROGRAMME ÉTABLI est CONSERVÉE : la supprimer
//      arbitrairement empêcherait d'ouvrir un ticket parfaitement identifié ;
//   ② une liaison durable EXACTE dont le suivi n'a PAS de jour de programme
//      établi est REFUSÉE : l'identité officielle est indéterminée ;
//   ③ un payload qui n'est pas une `storageKey` n'est retenu que si l'identité
//      est DÉMONTRÉE à trois critères (réunion, course, jour du programme)
//      contre les données RÉELLES des suivis ;
//   ④ R1C1 ne désigne JAMAIS R1C10 ; une autre journée n'est jamais retenue ;
//   ⑤ aucune donnée n'est supprimée, migrée ni réécrite par la résolution.
//
//  ⚠️ FICHIER DE TEST UNIQUEMENT. Aucune ligne de production n'est modifiée,
//     aucune formule, aucun seuil, aucun poids n'est touché.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/alert_service.dart';

// ─────────────────────────────── Outils ────────────────────────────────────

String _fmt(DateTime d) => '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

/// Ticket suivi.
///
/// `storageKey` est la clé DURABLE publiée par `genererIdentifiantTicket` :
/// `'<baseKey>_<horodatage>'`. Elle est UNIQUE par construction.
///
/// `jourProgramme` est le JOUR OFFICIEL DU PROGRAMME — jamais déduit de
/// `heureDepart` : on peut le laisser `null` pour l'état « indéterminé ».
TrackedCourse _ticket({
  required int numReunion,
  required int numCourse,
  required String storageKey,
  required String? jourProgramme,
}) =>
    TrackedCourse(
      numReunion: numReunion,
      numCourse: numCourse,
      nomCourse: 'PRIX A48-S',
      hippodrome: 'VINCENNES',
      // Départ dans 2 h : le ticket n'est pas purgé au chargement (`_load()`
      // retire les suivis de plus de 24 h).
      heureDepart: DateTime.now().add(const Duration(hours: 2)),
      jourProgramme: jourProgramme,
      numeroCheval: 7,
      nomCheval: 'CHEVAL_7',
      miseEngagee: 20.0,
      typePari: 'Simple Gagnant',
      numerosJoues: const <int>[7],
      numerosDansOrdre: const <int>[7],
      codePmuOfficiel: 'E_SIMPLE_GAGNANT',
      cote: 2.5,
      scoreIA: 70.0,
      storageKey: storageKey,
    );

/// Sème les suivis dans le stockage, puis recharge `AlertService` par le
/// chemin de PRODUCTION (`_load()`). Aucun état n'est fabriqué à la main.
Future<void> _semer(List<TrackedCourse> suivis) async {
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
    'tracked_courses_v1':
        suivis.map((TrackedCourse t) => json.encode(t.toJson())).toList(),
  });
  AlertService.instance.reinitialiserChaineFilePourTest();
  await AlertService.instance.recharger();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final DateTime aujourdhui = DateTime.now();
  final DateTime hier = aujourdhui.subtract(const Duration(days: 1));
  final String jourJ = _fmt(aujourdhui);
  final String jourJ1 = _fmt(hier);

  // ═════════════════════════════════════════════════════════════════════
  //  ① LIAISON DURABLE EXACTE — CONSERVÉE quand le jour est établi
  // ═════════════════════════════════════════════════════════════════════
  test('A48-S-1 — liaison durable exacte + jour de programme établi ⇒ le '
      'ticket est ciblé (la liaison n\'est PAS supprimée)', () async {
    final String storageKey = 'R1C1_$jourJ';
    await _semer(<TrackedCourse>[
      _ticket(
        numReunion: 1,
        numCourse: 1,
        storageKey: '${storageKey}_1735000000000',
        jourProgramme: jourJ,
      ),
    ]);

    final CibleDeepLink cible = AlertService.instance
        .resoudreCibleDeepLink('${storageKey}_1735000000000');

    expect(cible.ouvrirSuivi, isTrue,
        reason: '★ un ticket parfaitement identifié doit pouvoir être ouvert : '
            'la liaison durable exacte est conservée');
    expect(cible.storageKey, '${storageKey}_1735000000000',
        reason: '★ la cible est CE ticket, et aucun autre');
  });

  // ═════════════════════════════════════════════════════════════════════
  //  ② LIAISON DURABLE EXACTE — REFUSÉE si le jour n'est pas établi
  // ═════════════════════════════════════════════════════════════════════
  test('A48-S-2 — liaison durable exacte mais jour du programme NON établi ⇒ '
      'refus : l\'identité officielle est indéterminée', () async {
    await _semer(<TrackedCourse>[
      _ticket(
        numReunion: 1,
        numCourse: 1,
        storageKey: 'R1C1_${jourJ}_1735000000000',
        jourProgramme: null,
      ),
    ]);

    final CibleDeepLink cible = AlertService.instance
        .resoudreCibleDeepLink('R1C1_${jourJ}_1735000000000');

    expect(cible.ouvrirSuivi, isFalse,
        reason: '★ une clé de stockage datée du jour du DÉPART n\'est pas une '
            'preuve d\'identité : sans jour de programme établi, aucune cible');
    expect(cible.storageKey, isNull);
  });

  // ═════════════════════════════════════════════════════════════════════
  //  ③ Payload porteur d'une identité — trois critères exigés
  // ═════════════════════════════════════════════════════════════════════
  test('A48-S-3 — payload identitaire `R1C1_<jour>` : identité démontrée ⇒ '
      'le ticket est ciblé', () async {
    await _semer(<TrackedCourse>[
      _ticket(
        numReunion: 1,
        numCourse: 1,
        storageKey: 'R1C1_${jourJ}_1735000000000',
        jourProgramme: jourJ,
      ),
    ]);

    final CibleDeepLink cible =
        AlertService.instance.resoudreCibleDeepLink('R1C1_$jourJ');

    expect(cible.ouvrirSuivi, isTrue);
    expect(cible.storageKey, 'R1C1_${jourJ}_1735000000000');
  });

  test('A48-S-4 — payload identitaire d\'une AUTRE journée ⇒ aucune cible',
      () async {
    await _semer(<TrackedCourse>[
      _ticket(
        numReunion: 1,
        numCourse: 1,
        storageKey: 'R1C1_${jourJ}_1735000000000',
        jourProgramme: jourJ,
      ),
    ]);

    final CibleDeepLink cible =
        AlertService.instance.resoudreCibleDeepLink('R1C1_$jourJ1');

    expect(cible.ouvrirSuivi, isFalse,
        reason: '★ mêmes numéros, autre journée : la date du payload ne porte '
            'pas l\'identité du ticket');
    expect(cible.storageKey, isNull);
  });

  test('A48-S-5 — R1C1 ne désigne JAMAIS R1C10 (et réciproquement)', () async {
    await _semer(<TrackedCourse>[
      _ticket(
        numReunion: 1,
        numCourse: 1,
        storageKey: 'R1C1_${jourJ}_1735000000000',
        jourProgramme: jourJ,
      ),
    ]);

    final CibleDeepLink versC10 =
        AlertService.instance.resoudreCibleDeepLink('R1C10_$jourJ');
    expect(versC10.ouvrirSuivi, isFalse,
        reason: '★ C10 n\'existe pas dans les suivis : aucune cible');

    // Réciproque : un suivi R1C10 ne doit pas être ciblé par un payload R1C1.
    await _semer(<TrackedCourse>[
      _ticket(
        numReunion: 1,
        numCourse: 10,
        storageKey: 'R1C10_${jourJ}_1735000000000',
        jourProgramme: jourJ,
      ),
    ]);
    final CibleDeepLink versC1 =
        AlertService.instance.resoudreCibleDeepLink('R1C1_$jourJ');
    expect(versC1.ouvrirSuivi, isFalse,
        reason: '★ R1C1 ne doit jamais retomber sur R1C10');
  });

  test('A48-S-6 — payload SANS identité (aucun R/C/jour) ⇒ aucune cible',
      () async {
    await _semer(<TrackedCourse>[
      _ticket(
        numReunion: 1,
        numCourse: 1,
        storageKey: 'R1C1_${jourJ}_1735000000000',
        jourProgramme: jourJ,
      ),
    ]);

    for (final String payload in <String>[
      'conseil_ia_PRIX_A48-S',
      'derniere_chance_VINCENNES_28122026',
      'gainTardif_ticket_42',
      'R1C1',
    ]) {
      final CibleDeepLink cible =
          AlertService.instance.resoudreCibleDeepLink(payload);
      expect(cible.ouvrirSuivi, isFalse,
          reason: '★ « $payload » ne porte aucune identité officielle '
              'complète : aucune cible ne peut être devinée');
      expect(cible.storageKey, isNull);
    }
  });

  test('A48-S-7 — PLUSIEURS tickets démontrés pour une même course ⇒ on ouvre '
      'le suivi sans cible arbitraire', () async {
    await _semer(<TrackedCourse>[
      _ticket(
        numReunion: 1,
        numCourse: 1,
        storageKey: 'R1C1_${jourJ}_1735000000001',
        jourProgramme: jourJ,
      ),
      _ticket(
        numReunion: 1,
        numCourse: 1,
        storageKey: 'R1C1_${jourJ}_1735000000002',
        jourProgramme: jourJ,
      ),
    ]);

    final CibleDeepLink cible =
        AlertService.instance.resoudreCibleDeepLink('R1C1_$jourJ');

    expect(cible.ouvrirSuivi, isTrue,
        reason: '★ l\'onglet Suivi s\'ouvre : il y a bien des tickets');
    expect(cible.storageKey, isNull,
        reason: '★ mais AUCUNE sélection arbitraire entre deux tickets '
            'également démontrés');
  });

  test('A48-S-8 — la résolution ne supprime, ne migre et ne réécrit aucune '
      'donnée', () async {
    await _semer(<TrackedCourse>[
      _ticket(
        numReunion: 1,
        numCourse: 1,
        storageKey: 'R1C1_${jourJ}_1735000000000',
        jourProgramme: null, // indéterminé : le refus ne doit rien détruire
      ),
    ]);
    final int avant = AlertService.instance.trackedCourses.length;

    AlertService.instance.resoudreCibleDeepLink('R1C1_$jourJ');
    AlertService.instance.resoudreCibleDeepLink('inconnu');

    expect(AlertService.instance.trackedCourses.length, avant,
        reason: '★ un refus est un refus : le ticket historique reste présent');
    expect(
        AlertService.instance.trackedCourses.values.first.jourProgramme, isNull,
        reason: '★ aucune migration : le jour inconnu reste inconnu');
  });
}
