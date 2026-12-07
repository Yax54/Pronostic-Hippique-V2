// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 1 — ARB-35 — SCÉNARIO J1 (FICHIER DÉDIÉ)
//
//  ── POURQUOI CE FICHIER EXISTE ─────────────────────────────────────────────
//
//  J1 exige `EloService.ratingsChargesEnRam == false`, c'est-à-dire un état
//  ELO AUTHENTIQUEMENT NON CHARGÉ. Or il était déclaré DANS
//  `e4_b4_arb35_elo_lecture_seule_test.dart`, où les scénarios J2, J3 et J4
//  appellent `elo.rechargerDepuisStockage()`, qui fait `_charge = false;` puis
//  `await _charger();` et laisse donc `_charge == true` (elo_service.dart
//  l.2492-2493). `viderMemoirePourResetComplet()` ne le remet PAS à `false` :
//  le commentaire l.4801-4804 d'`elo_service.dart` le dit explicitement —
//  « `_charge` n'est PAS touché : il reste `true`. C'est mesuré et voulu
//  (V29-C) — repasser `_charge` à `false` ferait relire le disque par
//  `_charger()` et IMPORTERAIT les données résiduelles. »
//
//  Mesure du défaut, sans supposition : dès que J1 s'exécute APRÈS J2/J3/J4
//  dans le même isolate — ce que la randomisation d'ordre provoque, graine
//  20260612 — sa précondition `ratingsChargesEnRam == false` échoue avec
//  `Expected: false / Actual: <true>`. C'est l'échec observé dans la suite B
//  (`-1: e4_b4_arb35_elo_lecture_seule_test.dart: J1`, assertion l.57).
//
//  ── CE QUI A ÉTÉ FAIT, ET RIEN DE PLUS ─────────────────────────────────────
//
//  J1 a été DÉPLACÉ dans ce fichier, à l'identique. Chaque fichier de test
//  `flutter test` s'exécute dans son propre isolate : `_charge` y repart donc
//  de sa valeur d'initialisation, `false` (l.894). L'état attendu par J1 est
//  alors obtenu par le mécanisme NATUREL de la plateforme de test
//  (isolation de processus), sans aucun état artificiel de production.
//
//  Aucune modification de `EloService` : pas de nouvelle API, `_charge`
//  intact, `viderMemoirePourResetComplet()` intact, `rechargerDepuisStockage()`
//  intact. V29-C et ARB-35 sont préservés. Aucune assertion n'a été
//  simplifiée, affaiblie ni supprimée : le contrat de lecture seule est
//  intégralement conservé.
//
//  ── CORRESPONDANCE ─────────────────────────────────────────────────────────
//
//    Ancien emplacement : `test/services/e4_b4_arb35_elo_lecture_seule_test.dart`
//                         lignes 49-75 (bloc `test('J1 — …')`)
//    Nouvel emplacement : ce fichier, bloc `test('J1 — …')` ci-dessous.
//    Identifiant, titre, données, préconditions, assertions : IDENTIQUES.
//    Le fichier historique conserve J2 → J6 (5 tests) ; ce fichier porte J1
//    (1 test). Le total reste 6 : aucune preuve perdue, aucun test dupliqué.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/elo_service.dart';

/// Helper recopié à l'identique depuis le fichier historique : il ne sert
/// qu'à construire les données de J1 (« CHEVAL A », rating 1700.0).
EloScore _s(String nom, double rating, {int nb = 10, double v = 0.0}) =>
    EloScore(nomCheval: nom, rating: rating, nbCourses: nb, variationMois: v);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final elo = EloService.instance;

  // `setUp`/`tearDown` recopiés du fichier historique. Ils ne déclenchent
  // AUCUN chargement : `viderMemoirePourResetComplet()` ne fait que
  // `_ratings.clear()` et ne touche ni `_charge` ni le disque (l.4771-4773).
  // La précondition de J1 n'est donc pas fabriquée par le harnais : elle est
  // l'état réel de l'isolate au démarrage.
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    elo.viderMemoirePourResetComplet();
  });

  tearDown(() {
    elo.viderMemoirePourResetComplet();
  });

  // ─────────────────────────────────────────────────────────────────────────
  //  J1 — L'ACCESSEUR NE CHARGE RIEN ET N'ÉCRIT RIEN
  //  (corps repris MOT POUR MOT du fichier historique)
  // ─────────────────────────────────────────────────────────────────────────
  test('J1 — l\'accesseur ne déclenche AUCUN chargement et n\'écrit RIEN',
      () async {
    // On place une entrée sur le disque, SANS charger : si l'accesseur
    // chargeait, il la remonterait.
    final sp = await SharedPreferences.getInstance();
    await sp.setString(
      'elo_ratings_v2',
      jsonEncode(<String, dynamic>{'CHEVAL A|Plat': _s('CHEVAL A', 1700.0).toJson()}),
    );

    expect(elo.ratingsChargesEnRam, isFalse,
        reason: 'la RAM ne doit pas être marquée chargée après un simple '
            'setString — sinon le test ne prouve rien');

    final Map<String, EloScore> vu = elo.instantaneRatingsRam;

    // ⚠️ LE CŒUR : une RAM non chargée reste vide. Si l'accesseur appelait
    //    `_charger()`, il verrait « CHEVAL A|Plat » et la test échouerait.
    expect(vu, isEmpty,
        reason: 'l\'accesseur ne doit PAS charger : une RAM vide reste vide');
    expect(elo.ratingsChargesEnRam, isFalse,
        reason: 'l\'accesseur ne doit pas modifier `_charge`');

    // Et il n'a rien écrit : la clé disque est intacte.
    final sp2 = await SharedPreferences.getInstance();
    expect(sp2.getString('elo_ratings_v2'), isNotNull);
  });
}
