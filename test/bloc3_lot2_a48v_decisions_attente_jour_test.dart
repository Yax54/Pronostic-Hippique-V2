// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 2 — §5.1 : `decisionsEnAttenteDeCourse(jourProgramme)`
//  LE JOUR OFFICIEL DU PROGRAMME FILTRE LES DÉCISIONS — TÉMOINS PERMANENTS
//
//  ── LE DÉFAUT QUE CES TÉMOINS INTERDISENT DE RÉINTRODUIRE ────────────────
//
//  Le jour était dérivé de `heureDepart` (`jourAuFormatTicket(heureDepart)`), et
//  `p.dateStr` était comparé sans normalisation. Pour une course du programme
//  du 27 partant le 28 à 00h15 (PC-02), le filtre portait le 28 : la décision
//  du ticket de J+1 était proposée sur l'écran de la course de J.
//
//  ── CE QUE CES TÉMOINS EXIGENT ───────────────────────────────────────────
//
//   ① le jour vient du PARAMÈTRE officiel, jamais de `heureDepart` ;
//   ② un ticket d'une AUTRE journée n'est jamais retenu, à numéros égaux ;
//   ③ sans jour de programme démontré, AUCUN rapprochement par ressemblance
//      R/C : seule la liaison certaine (`idTicketLie`) peut être présentée ;
//   ④ la liaison certaine reste présentée (fonctionnement légitime) ;
//   ⑤ aucune décision n'est inventée pour un ticket sans gain officiel.
//
//  ⚠️ FICHIER DE TEST UNIQUEMENT. Aucune ligne de production n'est modifiée,
//     aucune formule, aucun seuil, aucun poids n'est touché.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/models/pmu_models.dart' show UserPrediction;
import 'package:pronostic_hippique/services/decisions_en_attente_course.dart';
import 'package:pronostic_hippique/services/gains_tardifs_en_attente.dart'
    show DecisionEnAttente;

// ─────────────────────────────── Outils ────────────────────────────────────

/// Ticket en ATTENTE de décision : gain officiel publié, aucun gain manuel
/// décidé, donc `attendDecisionGain` est vrai.
UserPrediction _ticket({
  required String id,
  required String dateStr,
  int numReunion = 1,
  int numCourse = 1,
}) =>
    UserPrediction(
      id: id,
      dateStr: dateStr,
      numReunion: numReunion,
      numCourse: numCourse,
      nomCourse: 'PRIX A48-V',
      hippodrome: 'VINCENNES',
      numeroCheval: 7,
      nomCheval: 'CHEVAL_7',
      cote: 2.5,
      typePari: 'Simple Gagnant',
      createdAt: DateTime(2026, 12, 27, 9),
      numerosJoues: const <int>[7],
      codePmuOfficiel: 'E_SIMPLE_GAGNANT',
      montantMise: 10.0,
      montantGainManuel: 0.0,
      montantOfficielPmu: 12.0,
    );

List<String> _ids(List<DecisionEnAttente> l) =>
    l.map((DecisionEnAttente d) => d.id).toList();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('A48-V-1 — le ticket de la BONNE journée est retenu', () {
    final List<DecisionEnAttente> out = decisionsEnAttenteDeCourse(
      <UserPrediction>[
        _ticket(id: 'bon', dateStr: '27122026'),
      ],
      numReunion: 1,
      numCourse: 1,
      jourProgramme: '27122026',
    );

    expect(_ids(out), <String>['bon']);
  });

  test('A48-V-2 — un ticket d\'une AUTRE journée, à numéros égaux, n\'est '
      'jamais retenu', () {
    final List<DecisionEnAttente> out = decisionsEnAttenteDeCourse(
      <UserPrediction>[
        _ticket(id: 'jour27', dateStr: '27122026'),
        _ticket(id: 'jour28', dateStr: '28122026'),
      ],
      numReunion: 1,
      numCourse: 1,
      jourProgramme: '27122026', // course du PROGRAMME du 27
    );

    expect(_ids(out), <String>['jour27'],
        reason: '★ un ticket du 28 ne doit pas présenté sa décision sur '
            'l\'écran de la course du 27 : mêmes numéros, autre journée');
  });

  test('A48-V-3 — les deux formats persistés du jour (JJMMAAAA et ISO) sont '
      'reconnus', () {
    final List<DecisionEnAttente> out = decisionsEnAttenteDeCourse(
      <UserPrediction>[
        _ticket(id: 'jjmm', dateStr: '27122026'),
        _ticket(id: 'iso', dateStr: '2026-12-27'),
      ],
      numReunion: 1,
      numCourse: 1,
      jourProgramme: '27122026',
    );

    expect(_ids(out).toSet(), <String>{'jjmm', 'iso'},
        reason: '★ les deux formats persistés décrivent la MÊME course');
  });

  test('A48-V-4 — sans jour de programme démontré, AUCUN rapprochement par '
      'ressemblance R/C : la liste est vide', () {
    final List<DecisionEnAttente> out = decisionsEnAttenteDeCourse(
      <UserPrediction>[
        _ticket(id: 'jour27', dateStr: '27122026'),
        _ticket(id: 'jour28', dateStr: '28122026'),
      ],
      numReunion: 1,
      numCourse: 1,
      jourProgramme: null, // identité de la course indéterminée
    );

    expect(out, isEmpty,
        reason: '★ sans jour démontré, rien n\'est rattaché par ressemblance');
  });

  test('A48-V-5 — une réunion ou une course différente n\'est jamais retenue',
      () {
    final List<DecisionEnAttente> out = decisionsEnAttenteDeCourse(
      <UserPrediction>[
        _ticket(id: 'r1c1', dateStr: '27122026'),
        _ticket(id: 'r2c1', dateStr: '27122026', numReunion: 2),
        _ticket(id: 'r1c3', dateStr: '27122026', numCourse: 3),
      ],
      numReunion: 1,
      numCourse: 1,
      jourProgramme: '27122026',
    );

    expect(_ids(out), <String>['r1c1']);
  });

  test('A48-V-6 — la liaison certaine (`idTicketLie`) est présentée même sans '
      'jour de programme : elle ne dépend pas du jour', () {
    final UserPrediction lie =
        _ticket(id: 'lie', dateStr: '28122026');

    final List<DecisionEnAttente> out = decisionsEnAttenteDeCourse(
      <UserPrediction>[
        _ticket(id: 'autre', dateStr: '27122026'),
      ],
      numReunion: 1,
      numCourse: 1,
      jourProgramme: null,
      ticketLie: lie,
    );

    expect(_ids(out), <String>['lie'],
        reason: '★ liaison durable exacte : elle désigne CE ticket et aucun '
            'autre, elle n\'a pas besoin du jour pour cela');
  });

  test('A48-V-7 — un ticket sans gain officiel publié ne produit AUCUNE '
      'décision (aucune décision inventée)', () {
    final UserPrediction sansOfficiel = UserPrediction(
      id: 'sansOfficiel',
      dateStr: '27122026',
      numReunion: 1,
      numCourse: 1,
      nomCourse: 'PRIX A48-V',
      hippodrome: 'VINCENNES',
      numeroCheval: 7,
      nomCheval: 'CHEVAL_7',
      cote: 2.5,
      typePari: 'Simple Gagnant',
      createdAt: DateTime(2026, 12, 27, 9),
      numerosJoues: const <int>[7],
      codePmuOfficiel: 'E_SIMPLE_GAGNANT',
      montantMise: 10.0,
      montantGainManuel: 0.0,
    );

    final List<DecisionEnAttente> out = decisionsEnAttenteDeCourse(
      <UserPrediction>[sansOfficiel],
      numReunion: 1,
      numCourse: 1,
      jourProgramme: '27122026',
    );

    expect(out, isEmpty,
        reason: '★ sans gain officiel, il n\'y a rien à accepter ni à refuser');
  });
}
