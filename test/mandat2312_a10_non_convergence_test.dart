// ═══════════════════════════════════════════════════════════════════════════
//  MANDAT 24/12 — CONSTAT A10 :
//  CONVERGENCE DES ESTIMATEURS DE RECALIBRATION
// ═══════════════════════════════════════════════════════════════════════════
//
//  ── LE CONSTAT INITIAL ────────────────────────────────────────────────────
//  « certains estimateurs peuvent retourner leur dernier résultat après
//    épuisement des itérations sans que la convergence soit effectivement
//    démontrée. »
//
//  ── CE QUE LE CODE FAIT (mesuré) ──────────────────────────────────────────
//  ① `estimerV6()` (v6_estimateur.dart) RETOURNE toujours un `ResultatV6`,
//     mais son champ `converge` est STRICTEMENT calculé :
//         pasAccepte && it <= iterationsMax && pasMax < tolerance &&
//         pasMax < 1e-8 && gradient fini && information finie
//     ⇒ épuiser `iterationsMax` SANS que le pas soit < tolerance donne
//       `converge == false`. Le résultat n'est donc PAS « annoncé convergent ».
//  ② Le seul consommateur de production (IaMemoryService, chemin V6) refuse
//     de publier un résultat non convergent :
//         if (!res.converge || … || res.theta.any((v) => !v.isFinite) …)
//           return;   // « État validé conservé »
//  ③ Un résultat non fini (NaN/infini) ne peut pas être publié non plus,
//     `converge` exigeant gradient et information finis.
//
//  Ces témoins ÉPINGLENT ce contrat (et casseraient si le garde-fou tombait).
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/recherche/v6_estimateur.dart';

/// Corpus sain : 6 courses de 4 partants, notes toutes distinctes.
List<List<List<double>>> _notes(int courses) => <List<List<double>>>[
      for (int r = 0; r < courses; r++)
        <List<double>>[
          <double>[1.0 + r * 0.01, 2.0, 0.5],
          <double>[0.2, 1.5 + r * 0.01, 3.0],
          <double>[2.5, 0.3, 1.2 + r * 0.01],
          <double>[0.9, 2.2, 0.1],
        ],
    ];

List<int> _gagnants(int courses) => <int>[for (int r = 0; r < courses; r++) r % 4];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ═════════════════════════════════════════════════════════════════════════
  //  T1 — CAS CONVERGENT : le drapeau dit la vérité (converge == true).
  // ═════════════════════════════════════════════════════════════════════════
  test('A10-T1 — cas convergent : `converge` vaut true', () {
    final ResultatV6 r = estimerV6(_notes(6), _gagnants(6));
    // ignore: avoid_print
    print('[A10-T1] converge=${r.converge} iterations=${r.iterations}');

    expect(r.converge, isTrue);
    expect(r.iterations, greaterThan(0));
    expect(r.theta.every((v) => v.isFinite), isTrue);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  T2 — CAS NON CONVERGENT : budget d'itérations épuisé.
  //  Le résultat rendu DOIT dire `converge == false` — il ne doit pas se
  //  présenter comme convergent.
  // ═════════════════════════════════════════════════════════════════════════
  test('A10-T2 — budget d\'itérations épuisé : `converge` vaut FALSE '
      '(le résultat ne se prétend pas convergent)', () {
    final ResultatV6 r =
        estimerV6(_notes(6), _gagnants(6), iterationsMax: 1);
    // ignore: avoid_print
    print('[A10-T2] converge=${r.converge} iterations=${r.iterations}');

    expect(r.converge, isFalse,
        reason: 'un pas > tolérance après seulement 1 itération ne démontre '
            'aucune convergence : le drapeau doit être false');
    expect(r.iterations, lessThanOrEqualTo(1));
    // Le theta reste un theta (on ne fabrique pas de valeur), mais il est
    // explicitement NON convergé.
    expect(r.theta.every((v) => v.isFinite), isTrue);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  T3 — VALEURS NON FINIES REFUSÉES : entrées NaN/infini lèvent.
  // ═════════════════════════════════════════════════════════════════════════
  test('A10-T3 — entrées non finies : refus explicite (aucun résultat publié)',
      () {
    final List<List<List<double>>> avecNaN = _notes(6);
    avecNaN[0][0][0] = double.nan;

    expect(() => estimerV6(avecNaN, _gagnants(6)), throwsArgumentError,
        reason: 'une note NaN ne doit pas produire un θ');
    expect(
        () => estimerV6(_notes(6), _gagnants(6), tolerance: double.nan),
        throwsArgumentError,
        reason: 'une tolérance non finie est refusée');
    expect(() => estimerV6(_notes(6), _gagnants(6), rho: double.infinity),
        throwsArgumentError,
        reason: 'un ρ non fini est refusé');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  T4 — DÉGÉNÉRÉ : critère CONSTANT (variance nulle) ⇒ non identifiable.
  //  σ infini et z null sont publiés (jamais σ = 1,0 ni z = 0 inventés).
  // ═════════════════════════════════════════════════════════════════════════
  test('A10-T4 — critère constant : σ infini et z null, jamais une valeur '
      'inventée', () {
    final List<List<List<double>>> notes = <List<List<double>>>[
      for (int r = 0; r < 6; r++)
        <List<double>>[
          <double>[5.0, 2.0, 0.5 + r * 0.01], // critère 0 constant
          <double>[5.0, 1.5 + r * 0.01, 3.0],
          <double>[5.0, 0.3, 1.2],
        ],
    ];
    final ResultatV6 r = estimerV6(
        notes, <int>[for (int c = 0; c < 6; c++) c % 3]);
    // ignore: avoid_print
    print('[A10-T4] constantes=${r.criteresConstantes} '
        'sigma0=${r.ecartType[0]} z0=${r.z[0]}');

    expect(r.criteresConstantes.contains(0), isTrue);
    expect(r.ecartType[0], double.infinity,
        reason: 'un critère constant n\'a pas d\'écart-type fini');
    expect(r.z[0], isNull,
        reason: 'aucun z n\'est fabriqué pour un critère non identifiable');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  T5 — GARDE STRUCTURELLE : le consommateur de production refuse de
  //  publier un résultat non convergent ou non fini.
  // ═════════════════════════════════════════════════════════════════════════
  test('A10-T5 — garde structurelle : `!res.converge` interdit la publication '
      'des poids', () async {
    final String src =
        await File('lib/services/ia_memory_service.dart').readAsString();

    expect(src.contains('if (!res.converge'), isTrue,
        reason: 'le consommateur doit tester la convergence avant publication');
    expect(src.contains('res.theta.any((v) => !v.isFinite)'), isTrue,
        reason: 'une valeur non finie interdit aussi la publication');
    expect(src.contains('État validé conservé'),
        isTrue,
        reason: 'le contrat est « conserver le dernier état valide »');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  T6 — GARDE STRUCTURELLE : `converge` exige le pas < tolérance ET des
  //  dérivées finies — pas seulement « on a fini les itérations ».
  // ═════════════════════════════════════════════════════════════════════════
  test('A10-T6 — garde structurelle : `converge` exige pasMax < tolerance '
      'et des dérivées finies', () async {
    final String src =
        await File('lib/services/recherche/v6_estimateur.dart').readAsString();

    expect(src.contains('converge: pasAccepte && it <= iterationsMax &&'),
        isTrue);
    expect(src.contains('pasMax < tolerance'), isTrue);
    expect(src.contains("finales.gradient.every((v) => v.isFinite)"), isTrue);
    expect(src.contains("info.every((ligne) => ligne.every((x) => x.isFinite))"),
        isTrue,
        reason: 'un résultat non fini ne peut pas être annoncé convergent');
  });
}
