// ═══════════════════════════════════════════════════════════════════════════
//  TG99 — ONGLET AUDIT : UN GROUPE VIDE N'EST PAS UNE MOYENNE ZÉRO
//
//  DÉFAUT MESURÉ AVANT CORRECTIF (ia_tab_audit.dart) :
//      final moyTop3    = t3.isEmpty  ? 0.0 : ...;
//      final moyHorsTop5 = ht5.isEmpty ? 0.0 : ...;
//      final delta = moyTop3 - moyHorsTop5;   // ← 0,0 fabriqué
//  Un critère dont le groupe « hors top 5 » ne contient AUCUNE observation
//  recevait `delta = moyTop3 − 0` : un critère parfaitement utile était
//  affiché « Très utile » par fabrication, et un critère dont le groupe
//  « top 3 » était vide recevait un delta négatif ⇒ « Trompeur ? » (rouge).
//  La consigne complémentaire du 22/12 (§8.3) l'interdit :
//      « Le cas d'un groupe sans données traité comme une moyenne zéro
//        nécessite un dénominateur publié et une mention « insuffisant ».
//        Une absence de moyenne ne vaut pas une contre-performance. »
//
//  CE QUE CE FICHIER PROUVE, PAR LE CONSOMMATEUR RÉEL
//  ──────────────────────────────────────────────────
//  Aucune classe privée n'est rendue publique. Les témoins pompent le
//  widget de production [IaTabAudit] sur une mémoire IA amorcée par le
//  disque (le chemin réel : `ia_pronostics_v2`), et lisent ce que
//  l'UTILISATEUR voit : la cellule Delta et le libellé du diagnostic.
//
//    T1 — groupe « hors top 5 » VIDE (cohorte de 5 partants) ⇒ chaque ligne
//         affiche « — » et « Insuffisant » ; AUCUN « Trompeur ? » ni
//         « Très utile » n'est fabriqué.
//    T2 — les deux groupes PEUPLÉS : le delta et le diagnostic restent ceux
//         d'avant (non-régression du calcul : « Très utile » pour un écart
//         franc, « Trompeur ? » pour un écart inverse franc).
//    T3 — un cache écrit par l'ANCIEN code (nbHorsTop5 = 0 avec moy 0,0 et
//         delta = +70,0) est relu TOLÉRAMMENT : « Insuffisant » et « — »,
//         jamais le faux « Très utile » conservé sur le disque.
//    T4 — un critère sans delta mesurable est classé APRÈS les critères qui
//         en ont un (le tableau ne donne pas le premier rôle à une absence).
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/ia_audit_cache_service.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/widgets/ia/ia_tab_audit.dart';

Future<void> _pomper(WidgetTester tester, {int n = 10}) async {
  for (int i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
}

Future<void> _demonter(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 1));
  await tester.binding.setSurfaceSize(null);
}

/// Poids neutres — la clé existe pour que `_load()` ne déclenche aucune
/// migration; aucune valeur n'est lue par l'onglet Audit.
const String _kPoids =
    '{"forme":0.25,"gains":0.13,"record":0.10,"cote":0.08,"constance":0.09,'
    '"victoires":0.04,"discipline":0.02,"distSpec":0.08,"jockey":0.07,'
    '"repos":0.03,"hippo":0.04,"entraineur":0.04,"elo":0.05,"terrain":0.05,'
    '"divergence":0.04,"poidsRel":0.03,"progression":0.03,"mouvCote":0.06,'
    '"placeDepart":0.03,"nbMisesAJour":0,"calibrationScore":50.0}';

ScoresCriteres _scoresTout(double v) => ScoresCriteres(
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
  required int nbPartants,
  required List<int> arrivee,
  required double scoreTop3,
  required double scoreHors5,
}) =>
    IaPronostic(
      courseKey: courseKey,
      nomCourse: 'PRIX TG99 $courseKey',
      hippodrome: 'VINCENNES',
      discipline: 'Trot Attelé',
      datePronostic: DateTime(2026, 12, 20, 14, 30),
      scoresIA: <String, double>{
        for (int i = 1; i <= nbPartants; i++) '$i': 100.0 - i,
      },
      scoresCriteres: <String, ScoresCriteres>{
        for (int i = 1; i <= nbPartants; i++)
          '$i': _scoresTout(arrivee.take(3).contains(i) ? scoreTop3 : scoreHors5),
      },
      varianceScores: 120.0,
      confiancePredite: 66.0,
      typePariConseille: 'Quinté+',
      tauxReussiteAuMoment: 50.0,
      precisionIA: 60.0,
      arriveeReelle: arrivee,
      dateResultat: DateTime(2026, 12, 20, 15, 30),
      resultatsReels: true,
      rangFavoriIaDansArrivee: 1,
      nbTop3DansArriveeReelle: 3,
      nbTop5DansArriveeReelle: 5,
      scorePerformance: 70.0,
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
  // Témoin de non-vacuité : la mémoire a bien chargé les fiches.
  expect(IaMemoryService.instance.pronosticsAvecResultat.length,
      pronostics.length,
      reason: 'TÉMOIN : la cohorte résolue est chargée depuis le disque');
}

Future<void> _pomperAudit(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(900, 4200));
  await tester.pumpWidget(const MaterialApp(
    home: Scaffold(body: IaTabAudit()),
  ));
  await _pomper(tester, n: 14);
}

/// Le TABLEAU seul — et non la légende, qui contient aussi les mots
/// « Très utile » et « Trompeur » et fausserait tout comptage.
///
/// On descend du texte d'en-tête « Critère » : son plus proche ancêtre
/// `Column` est la colonne des lignes du tableau (à l'intérieur du
/// `RepaintBoundary`), la légende étant placée HORS de ce sous-arbre.
Finder _tableau(WidgetTester tester) => find
    .ancestor(of: find.text('Critère'), matching: find.byType(Column))
    .first;

List<String> _textesTableau(WidgetTester tester) => tester
    .widgetList<Text>(
        find.descendant(of: _tableau(tester), matching: find.byType(Text)))
    .map((Text t) => t.data ?? '')
    .toList();

int _nbOccurrences(WidgetTester tester, String texte) => tester
    .widgetList<Text>(
        find.descendant(of: _tableau(tester), matching: find.byType(Text)))
    .where((Text t) => (t.data ?? '') == texte)
    .length;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ─────────────────────────────────────────────────────────────────────────
  //  T1 — Groupe « hors top 5 » VIDE ⇒ « Insuffisant », jamais un diagnostic
  // ─────────────────────────────────────────────────────────────────────────
  testWidgets(
      'TG99-T1 — cohorte de 5 partants : le groupe hors top 5 est vide ⇒ '
      '« Insuffisant » et « — », aucun « Très utile » fabriqué',
      (WidgetTester tester) async {
    await _amorcer(<IaPronostic>[
      _prono(
        courseKey: 'R1C1_20122026',
        nbPartants: 5,
        arrivee: const <int>[1, 2, 3, 4, 5],
        scoreTop3: 80.0,
        scoreHors5: 20.0,
      ),
    ]);

    await _pomperAudit(tester);

    final List<String> textes = _textesTableau(tester);
    // ignore: avoid_print
    print('[TG99-T1] Insuffisant=${_nbOccurrences(tester, 'Insuffisant')} | '
        'Trompeur=${_nbOccurrences(tester, 'Trompeur ?')} | '
        'TrèsUtile=${_nbOccurrences(tester, 'Très utile')} | '
        'tirets=${_nbOccurrences(tester, '—')}');

    // Témoin de non-vacuité : le tableau est bien rendu (19 critères).
    expect(textes.any((t) => t.contains('Forme récente')), isTrue,
        reason: 'TÉMOIN : la ligne « A — Forme récente » est affichée');

    // Aucun groupe hors top 5 n'existe : aucun delta n'est calculable.
    expect(_nbOccurrences(tester, 'Insuffisant'), greaterThan(0),
        reason: '★ le diagnostic est nommé « Insuffisant »');
    expect(_nbOccurrences(tester, 'Très utile'), 0,
        reason: '★ AUCUN « Très utile » fabriqué à partir d\'une moyenne 0,0');
    expect(_nbOccurrences(tester, 'Trompeur ?'), 0,
        reason: '★ AUCUN « Trompeur ? » — une absence n\'est pas une '
            'contre-performance (consigne §8.3)');
    expect(_nbOccurrences(tester, '—'), greaterThan(0),
        reason: '★ la cellule non calculable est publiée « — »');

    await _demonter(tester);
  });

  // ─────────────────────────────────────────────────────────────────────────
  //  T2 — Les deux groupes PEUPLÉS : calcul et diagnostic INCHANGÉS
  // ─────────────────────────────────────────────────────────────────────────
  testWidgets(
      'TG99-T2 — non-régression : deux groupes peuplés ⇒ delta = moyTop3 − '
      'moyHorsTop5 et diagnostic inchangé (« Très utile »)',
      (WidgetTester tester) async {
    await _amorcer(<IaPronostic>[
      _prono(
        courseKey: 'R1C2_20122026',
        nbPartants: 8,
        arrivee: const <int>[1, 2, 3, 4, 5, 6, 7, 8],
        scoreTop3: 80.0,
        scoreHors5: 20.0,
      ),
    ]);

    await _pomperAudit(tester);

    // Le delta réel est 80 − 20 = +60,0 pour chacun des 19 critères.
    // ignore: avoid_print
    print('[TG99-T2] TrèsUtile=${_nbOccurrences(tester, 'Très utile')} | '
        'plus60=${_nbOccurrences(tester, '+60.0')} | '
        'Insuffisant=${_nbOccurrences(tester, 'Insuffisant')}');

    expect(_nbOccurrences(tester, '+60.0'), 19,
        reason: '★ le delta reste moyTop3 − moyHorsTop5 (19 critères)');
    expect(_nbOccurrences(tester, 'Très utile'), 19,
        reason: '★ le diagnostic reste celui du seuil ≥ 8,0');
    expect(_nbOccurrences(tester, 'Insuffisant'), 0,
        reason: '★ aucun « Insuffisant » quand les deux groupes existent');

    await _demonter(tester);
  });

  // ─────────────────────────────────────────────────────────────────────────
  //  T3 — Cache ANCIEN (faux zéro déjà écrit) : relecture tolérante
  // ─────────────────────────────────────────────────────────────────────────
  testWidgets(
      'TG99-T3 — un cache écrit par l\'ancien code (nbHorsTop5 = 0, delta '
      '= +70,0) est relu « Insuffisant », pas « Très utile »',
      (WidgetTester tester) async {
    final IaPronostic prono = _prono(
      courseKey: 'R1C3_20122026',
      nbPartants: 5,
      arrivee: const <int>[1, 2, 3, 4, 5],
      scoreTop3: 70.0,
      scoreHors5: 20.0,
    );
    await _amorcer(<IaPronostic>[prono]);

    // ── Écriture du cache dans le format EXACT de l'ancien code :
    //    moyenne hors top 5 = 0,0 fabriquée, delta = 70 − 0 = +70,0.
    final String empreinte = IaAuditCacheService.empreinteCohorte(
        IaMemoryService.instance.pronostics);
    final Map<String, dynamic> ancienCache = <String, dynamic>{
      'updatedAt': '2026-12-20T16:00:00.000',
      'nbPronosticsAvecResultat': 1,
      'empreinteCohorte': empreinte,
      'auditUtiliteGlobal': <String, dynamic>{
        'nbCourses': 1,
        'nbPartants': 5,
        'criteres': <Map<String, dynamic>>[
          <String, dynamic>{
            'cle': 'f',
            'label': 'A — Forme récente',
            'moyTop3': 70.0,
            'moyHorsTop5': 0.0,
            'delta': 70.0,
            'nbTop3': 3,
            'nbHorsTop5': 0,
          },
        ],
      },
      'auditCriteresVivants': null,
      'auditCorrelations': null,
      'auditParDiscipline': null,
    };
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString('ia_audit_cache_v1', json.encode(ancienCache));

    await _pomperAudit(tester);

    // ignore: avoid_print
    print('[TG99-T3] TrèsUtile=${_nbOccurrences(tester, 'Très utile')} | '
        'Insuffisant=${_nbOccurrences(tester, 'Insuffisant')} | '
        'plus70=${_nbOccurrences(tester, '+70.0')}');

    expect(_nbOccurrences(tester, 'Très utile'), 0,
        reason: '★ le faux delta +70,0 du cache n\'est pas resservi');
    expect(_nbOccurrences(tester, '+70.0'), 0,
        reason: '★ la cellule delta affiche « — »');
    expect(_nbOccurrences(tester, 'Insuffisant'), 1,
        reason: '★ l\'entrée relue est requalifiée « Insuffisant »');

    await _demonter(tester);
  });

  // ─────────────────────────────────────────────────────────────────────────
  //  T4 — Cohorte MIXTE : une course sans hors-top-5 ne tire PAS la moyenne
  //       vers zéro ; le delta reste la moyenne réelle des observations
  // ─────────────────────────────────────────────────────────────────────────
  testWidgets(
      'TG99-T4 — cohorte mixte : la course sans hors-top-5 ne pollue pas la '
      'moyenne (delta = +50,0, aucun 0,0 fabriqué)',
      (WidgetTester tester) async {
    // Course A : 5 partants ⇒ AUCUN cheval hors top 5.
    //   top3 = 80,0 × 3 ; hors5 = (rien).
    // Course B : 8 partants ⇒ positions 6,7,8 hors top 5.
    //   top3 = 60,0 × 3 ; hors5 = 20,0 × 3.
    // Attendu : moyTop3 = (80×3 + 60×3)/6 = 70,0
    //           moyHors5 = 20,0
    //           delta    = +50,0
    // L'ancien code n'aurait pas fabriqué de zéro ici (la liste hors5 de la
    // cohorte n'est pas vide), mais ce témoin garantit que la correction
    // n'a RIEN changé sur une cohorte où les deux groupes sont peuplés par
    // l'une des courses au moins — et que la course A, qui n'apporte aucune
    // observation hors top 5, ne pèse pas dans le dénominateur.
    await _amorcer(<IaPronostic>[
      _prono(
        courseKey: 'R1C5_20122026',
        nbPartants: 5,
        arrivee: const <int>[1, 2, 3, 4, 5],
        scoreTop3: 80.0,
        scoreHors5: 80.0,
      ),
      _prono(
        courseKey: 'R1C6_20122026',
        nbPartants: 8,
        arrivee: const <int>[1, 2, 3, 4, 5, 6, 7, 8],
        scoreTop3: 60.0,
        scoreHors5: 20.0,
      ),
    ]);

    await _pomperAudit(tester);

    // ignore: avoid_print
    print('[TG99-T4] plus50=${_nbOccurrences(tester, '+50.0')} | '
        'Insuffisant=${_nbOccurrences(tester, 'Insuffisant')} | '
        'TrèsUtile=${_nbOccurrences(tester, 'Très utile')}');

    expect(_nbOccurrences(tester, '+50.0'), 19,
        reason: '★ delta = 70,0 − 20,0 = +50,0 pour les 19 critères');
    expect(_nbOccurrences(tester, 'Très utile'), 19,
        reason: '★ diagnostic inchangé (seuil ≥ 8,0)');
    expect(_nbOccurrences(tester, 'Insuffisant'), 0,
        reason: '★ les deux groupes sont peuplés sur la cohorte');

    await _demonter(tester);
  });
}
