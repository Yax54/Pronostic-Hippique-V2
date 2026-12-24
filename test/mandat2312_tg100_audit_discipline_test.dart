// ═══════════════════════════════════════════════════════════════════════════
//  TG100 — ONGLET AUDIT PAR DISCIPLINE : DEUX DÉFAUTS MESURÉS
//
//  DÉFAUT 1 — UNE DISCIPLINE RÉELLE ÉTAIT ÉCARTÉE SILENCIEUSEMENT
//  ──────────────────────────────────────────────────────────────
//  `ia_tab_discipline.dart :: _groupeDisc` comparait des chaînes EXACTES
//  ('Plat' | 'Attelé' | 'Monté' | 'Haies' | 'Steeple'). Or
//  `ZoneTurfService._pmuDisciplineToZt` produit, pour la source PMU réelle :
//      'STEEPLECHASE' / 'STEEPLE' → 'Steeple Chase'
//      'CROSS'                    → 'Cross'
//  et ce libellé est CELUI CONSERVÉ dans `IaPronostic.discipline`
//  (`ia_memory_service.dart:4578` : `discipline: course.type`). Toutes les
//  courses de steeple-chase et de cross rendaient donc `null` et étaient
//  ignorées : l'onglet « Obstacle » affichait un sous-effectif muet.
//  Le commentaire de `diagnostic_probabilites_cohorte.dart:512` affirmait
//  pourtant que les deux regroupements sont « les mêmes ».
//  Correction : délégation à la fonction CANONIQUE normaliserDisciplineCohorte.
//
//  DÉFAUT 2 — UN GROUPE VIDE TRAITÉ COMME UNE MOYENNE ZÉRO
//  ────────────────────────────────────────────────────────
//  `t3.isEmpty ? 0.0` / `ht5.isEmpty ? 0.0` fabriquait un delta ⇒ diagnostic
//  « Trompeur ? » par fabrication (consigne complémentaire §8.3). Correction
//  identique à l'onglet Audit : moyennes nullables, « Insuffisant », « — ».
//
//  TÉMOINS (widget réel IaTabDiscipline, mémoire amorcée par le disque) :
//    D1 — des courses 'Steeple Chase' sont comptées dans « Obstacle ».
//    D2 — des courses 'Cross' aussi.
//    D3 — la valeur inconnue reste ignorée (aucune estimation inventée).
//    D4 — groupe hors top 5 vide ⇒ « Insuffisant », jamais « Trompeur ? ».
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/widgets/ia/ia_tab_discipline.dart';

Future<void> _pomper(WidgetTester tester, {int n = 12}) async {
  for (int i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
}

Future<void> _demonter(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 1));
  await tester.binding.setSurfaceSize(null);
}

const String _kPoids =
    '{"forme":0.25,"gains":0.13,"record":0.10,"cote":0.08,"constance":0.09,'
    '"victoires":0.04,"discipline":0.02,"distSpec":0.08,"jockey":0.07,'
    '"repos":0.03,"hippo":0.04,"entraineur":0.04,"elo":0.05,"terrain":0.05,'
    '"divergence":0.04,"poidsRel":0.03,"progression":0.03,"mouvCote":0.06,'
    '"placeDepart":0.03,"nbMisesAJour":0,"calibrationScore":50.0}';

/// Scores VARIÉS (σ ≫ 2,0) : sans variance, aucun critère n'est « vivant »
/// et l'onglet n'affiche aucun tableau — le témoin serait vide.
ScoresCriteres _scoresVaries(double v) => ScoresCriteres(
      forme: v,
      gains: v,
      record: v,
      cote: v,
      constance: v,
      victoires: v,
      discipline: v,
      distSpec: v,
      jockey: v,
      repos: v,
      hippo: v,
      entraineur: v,
      elo: v,
      terrain: v,
      divergence: v,
      poidsRel: v,
      progression: v,
      mouvCote: v,
      placeDepart: v,
    );

IaPronostic _prono({
  required String courseKey,
  required String discipline,
  required int nbPartants,
  required List<int> arrivee,
}) =>
    IaPronostic(
      courseKey: courseKey,
      nomCourse: 'PRIX TG100 $courseKey',
      hippodrome: 'AUTEUIL',
      discipline: discipline,
      datePronostic: DateTime(2026, 12, 20, 13, 30),
      scoresIA: <String, double>{
        for (int i = 1; i <= nbPartants; i++) '$i': 100.0 - i,
      },
      // Score croissant avec le numéro : les 3 premiers de l'arrivée ont les
      // scores les plus BAS, donc delta NÉGATIF — un « Trompeur ? » légitime
      // quand les deux groupes sont peuplés.
      scoresCriteres: <String, ScoresCriteres>{
        for (int i = 1; i <= nbPartants; i++)
          '$i': _scoresVaries(i == 1 ? 10.0 : (i == 2 ? 60.0 : i * 20.0)),
      },
      varianceScores: 130.0,
      confiancePredite: 64.0,
      typePariConseille: 'Quinté+',
      tauxReussiteAuMoment: 50.0,
      precisionIA: 60.0,
      arriveeReelle: arrivee,
      dateResultat: DateTime(2026, 12, 20, 14, 30),
      resultatsReels: true,
      rangFavoriIaDansArrivee: 1,
      nbTop3DansArriveeReelle: 3,
      nbTop5DansArriveeReelle: 5,
      scorePerformance: 71.0,
    );

Future<void> _amorcer(List<IaPronostic> pronostics) async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    'ia_precision_migrated_v3': true,
    'ia_poids_v3': _kPoids,
    'ia_seuils_v1': '{}',
    'ia_pronostics_v2':
        pronostics.map((p) => json.encode(p.toJson())).toList(),
  });
  SharedPreferences.resetStatic();
  await IaMemoryService.instance.recharger();
  expect(IaMemoryService.instance.pronostics.length, pronostics.length,
      reason: 'TÉMOIN : la cohorte est chargée depuis le disque');
}

Future<void> _pomperDiscipline(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(900, 4200));
  await tester.pumpWidget(const MaterialApp(
    home: Scaffold(body: IaTabDiscipline()),
  ));
  await _pomper(tester, n: 16);
}

/// Nombre affiché à côté du libellé `libelle` (« courses », « avec résultat »…)
/// dans les puces du bandeau de la discipline. On se limite au sous-arbre de
/// l'onglet d'affichage pour ne pas compter les autres onglets du TabBarView.
/// Toutes les valeurs affichées pour la puce `libelle`. Le `TabBarView` garde
/// les onglets voisins montés : on rend la LISTE, et chaque témoin vérifie la
/// présence de l'effectif attendu (et non la première occurrence, qui
/// appartiendrait à un autre onglet).
List<int> _valeursStat(WidgetTester tester, String libelle) {
  final List<String> t =
      tester.widgetList<Text>(find.byType(Text)).map((Text e) => e.data ?? '').toList();
  final List<int> out = <int>[];
  for (int i = 1; i < t.length; i++) {
    if (t[i] == libelle) {
      final int? v = int.tryParse(t[i - 1]);
      if (v != null) out.add(v);
    }
  }
  return out;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ─────────────────────────────────────────────────────────────────────────
  //  D1 — Les courses 'Steeple Chase' sont comptées dans « Obstacle »
  // ─────────────────────────────────────────────────────────────────────────
  testWidgets(
      'TG100-D1 — des courses de steeple-chase (libellé réel « Steeple '
      'Chase ») sont comptées dans l\'onglet Obstacle',
      (WidgetTester tester) async {
    await _amorcer(<IaPronostic>[
      for (int c = 1; c <= 8; c++)
        _prono(
          courseKey: 'R1C${c}_20122026',
          discipline: 'Steeple Chase',
          nbPartants: 6,
          arrivee: const <int>[1, 2, 3, 4, 5, 6],
        ),
    ]);

    await _pomperDiscipline(tester);
    await tester.tap(find.text('🚧 Obstacle'));
    await _pomper(tester, n: 8);

    final List<int> courses = _valeursStat(tester, 'courses');
    // ignore: avoid_print
    print('[TG100-D1] courses=$courses');

    expect(courses, contains(8),
        reason: '★ les 8 courses de steeple-chase sont comptées dans '
            '« Obstacle » (avant : 0 — libellé « Steeple Chase » ignoré)');

    await _demonter(tester);
  });

  // ─────────────────────────────────────────────────────────────────────────
  //  D2 — Les courses 'Cross' aussi
  // ─────────────────────────────────────────────────────────────────────────
  testWidgets(
      'TG100-D2 — des courses de cross-country (libellé « Cross ») sont '
      'comptées dans l\'onglet Obstacle',
      (WidgetTester tester) async {
    await _amorcer(<IaPronostic>[
      for (int c = 1; c <= 5; c++)
        _prono(
          courseKey: 'R2C${c}_20122026',
          discipline: 'Cross',
          nbPartants: 6,
          arrivee: const <int>[1, 2, 3, 4, 5, 6],
        ),
    ]);

    await _pomperDiscipline(tester);
    await tester.tap(find.text('🚧 Obstacle'));
    await _pomper(tester, n: 8);

    final List<int> courses = _valeursStat(tester, 'courses');
    // ignore: avoid_print
    print('[TG100-D2] courses=$courses');

    expect(courses, contains(5),
        reason: '★ les 5 courses de cross sont comptées (avant : 0)');

    await _demonter(tester);
  });

  // ─────────────────────────────────────────────────────────────────────────
  //  D3 — Une discipline INCONNUE reste ignorée (aucune estimation inventée)
  // ─────────────────────────────────────────────────────────────────────────
  testWidgets(
      'TG100-D3 — une discipline inconnue reste ignorée : aucun des trois '
      'onglets ne se l\'approprie',
      (WidgetTester tester) async {
    await _amorcer(<IaPronostic>[
      for (int c = 1; c <= 4; c++)
        _prono(
          courseKey: 'R3C${c}_20122026',
          discipline: 'Inconnue',
          nbPartants: 6,
          arrivee: const <int>[1, 2, 3, 4, 5, 6],
        ),
    ]);

    await _pomperDiscipline(tester);

    await tester.tap(find.text('🔄 Trot'));
    await _pomper(tester, n: 6);
    await tester.tap(find.text('🚧 Obstacle'));
    await _pomper(tester, n: 6);

    final List<int> courses = _valeursStat(tester, 'courses');
    // ignore: avoid_print
    print('[TG100-D3] courses=$courses');

    expect(courses.every((int v) => v == 0), isTrue,
        reason: '★ un libellé inconnu n\'est rangé dans aucune discipline');

    await _demonter(tester);
  });

  // ─────────────────────────────────────────────────────────────────────────
  //  D4 — Groupe hors top 5 VIDE ⇒ « Insuffisant », jamais « Trompeur ? »
  // ─────────────────────────────────────────────────────────────────────────
  testWidgets(
      'TG100-D4 — cohorte de 5 partants : le groupe hors top 5 est vide ⇒ '
      '« Insuffisant », aucun « Trompeur ? » fabriqué',
      (WidgetTester tester) async {
    await _amorcer(<IaPronostic>[
      for (int c = 1; c <= 8; c++)
        _prono(
          courseKey: 'R4C${c}_20122026',
          discipline: 'Plat',
          nbPartants: 5,
          // 5 partants ⇒ top 5 = tous : groupe hors top 5 VIDE.
          arrivee: const <int>[1, 2, 3, 4, 5],
        ),
    ]);

    await _pomperDiscipline(tester);

    int nbInsuffisant = 0;
    int nbTrompeur = 0;
    int nbTirets = 0;
    for (final Text t in tester.widgetList<Text>(find.byType(Text))) {
      final String s = t.data ?? '';
      if (s == 'Insuffisant') nbInsuffisant++;
      if (s == 'Trompeur ?') nbTrompeur++;
      if (s == '—') nbTirets++;
    }

    // ignore: avoid_print
    print('[TG100-D4] Insuffisant=$nbInsuffisant | Trompeur=$nbTrompeur | '
        'tirets=$nbTirets');

    expect(nbInsuffisant, greaterThan(0),
        reason: '★ le diagnostic est nommé « Insuffisant »');
    expect(nbTrompeur, 0,
        reason: '★ AUCUN « Trompeur ? » — une absence n\'est pas une '
            'contre-performance (consigne §8.3)');

    await _demonter(tester);
  });
}
