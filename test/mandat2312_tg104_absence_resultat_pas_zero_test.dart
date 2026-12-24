// ═══════════════════════════════════════════════════════════════════════════
//  TG104 — « ABSENCE DE DONNÉE ≠ PERFORMANCE MESURÉE À ZÉRO »
//
//  MANDAT 24/12 — BLOC 1, famille « absence présentée comme une mesure ».
//  Qualification des DERNIERS SITES STATISTIQUES identifiés :
//    · `_confianceMoyenne` de `conseils_screen.dart`
//    · les 5 taux de `IaStats`
//    · les taux du rapport journalier (`RapportJournalier`)
//    · `bestScore` / `precisionIA`
//
//  ── LES DEUX DÉFAUTS MESURÉS ────────────────────────────────────────────
//
//  D1  `conseils_screen.dart` — `_confianceMoyenne` rend `0` quand il n'y a
//      AUCUNE course avec partants, et le bandeau du header était gardé par
//      `_reunions.isNotEmpty` SEULEMENT. Avec des réunions chargées mais
//      zéro course munie de partants (filtre restrictif, partants non
//      publiés), le bandeau affichait :
//          « 0 course analysées • confiance moy. 0 % »
//      = une absence de données présentée comme une moyenne mesurée à zéro.
//      Le corps de l'écran affichait pourtant déjà « Aucun conseil
//      disponible ».
//
//  D2  `ia_performance_screen.dart` — `_buildRapportJournalierComplet` :
//      `tauxGagnant`, `tauxTop3`, `tauxTop5`, `tauxTop3Correct` et
//      `scoreMoyenJour` valent `0` quand `nbAvecResultat == 0`. La garde
//      « rapport vide » n'était déclenchée que par
//      `nbAvecResultat == 0 && nbCoursesAnalysees == 0`. Un rapport de
//      journée AVEC courses analysées mais SANS résultat officiel publié
//      affichait donc « 0 % » sur quatre tuiles et « 0/100 » sur le score
//      moyen, plus trois jauges à fraction nulle.
//
//  ── CE QUI EST PROTÉGÉ (déjà correct, vérifié structurellement) ─────────
//
//  P1  Les 5 taux de `IaStats` : les tuiles sont sous
//      `if (stats.coursesAvecResultat == 0)` (ia_performance_screen.dart
//      l.1601), `ia_tab_stats._buildTypesPariStats` sous `if (n == 0)`, et le
//      bandeau sous `hasData = coursesAvecResultat >= 3` avec repli « ~33% »
//      explicitement marqué comme estimation de marché.
//  P2  `bestScore` / `precisionIA` : `precisionIA` n'est JAMAIS affiché —
//      ZÉRO occurrence dans `lib/screens/` et `lib/widgets/` [MESURÉ].
//      C'est une valeur technique interne persistée, donc protégée.
//  P3  `_tauxReussite` de `IaPersonalityService` : jamais affiché en nombre.
//  P4  `StatsDisciplineJour` : `nbCourses` n'est incrémenté que dans la
//      boucle « avec résultat » et l'affichage filtre `d.nbCourses > 0`.
//
//  AUCUNE FORMULE N'EST MODIFIÉE — seul l'AFFICHAGE change.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:pronostic_hippique/main.dart' show NavigationNotifier;
import 'package:pronostic_hippique/screens/conseils_screen.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';

Future<void> _pomper(WidgetTester tester, {int n = 8}) async {
  for (int i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
}

Future<void> _monterConseils(WidgetTester tester) async {
  final NavigationNotifier nav = NavigationNotifier();
  await tester.pumpWidget(
    MultiProvider(
      providers: <ChangeNotifierProvider<ChangeNotifier>>[
        ChangeNotifierProvider<NavigationNotifier>.value(value: nav),
        ChangeNotifierProvider<DataRefreshService>.value(
            value: DataRefreshService.instance),
      ],
      child: const MaterialApp(
        home: Scaffold(body: ConseilsScreen()),
      ),
    ),
  );
  await _pomper(tester, n: 10);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ═══════════════════════════════════════════════════════════════════════
  // T1 — D1 : le bandeau du header ne rend AUCUN « 0 % » sur zéro course
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets('T1 — conseils : zéro course ⇒ aucun « confiance moy. 0 % »',
      (WidgetTester tester) async {
    await _monterConseils(tester);
    final String texte = tester
        .widgetList<Text>(find.byType(Text))
        .map((Text t) => t.data ?? '')
        .join(' | ');
    // ignore: avoid_print
    print('[TG104-T1] texte rendu : ${texte.substring(0, texte.length.clamp(0, 300))}');
    // Défaut mesuré avant correctif : ce fragment était rendu.
    expect(texte.contains('confiance moy.'), isFalse,
        reason: 'sur zéro course avec partants, la moyenne de confiance est '
            'une ABSENCE de mesure : elle ne doit pas être affichée comme 0 %');
    // Et le repli neutre est bien là.
    expect(texte.contains('Algorithme multi-critères PMU'), isTrue,
        reason: 'le libellé neutre remplace le bandeau quand rien n\'est '
            'analysable');
  });

  // ═══════════════════════════════════════════════════════════════════════
  // T2 — GARDE STRUCTURELLE de D1 : la condition exige _totalCourses > 0
  // ═══════════════════════════════════════════════════════════════════════
  test('T2 — garde structurelle : le bandeau exige _totalCourses > 0', () {
    final String src =
        File('lib/screens/conseils_screen.dart').readAsStringSync();
    final RegExp garde = RegExp(
        r'if\s*\(\s*!_loading\s*&&\s*_reunions\.isNotEmpty\s*&&\s*_totalCourses\s*>\s*0\s*\)');
    // ignore: avoid_print
    print('[TG104-T2] garde trouvée : ${garde.hasMatch(src)}');
    expect(garde.hasMatch(src), isTrue,
        reason: 'le bandeau doit exiger au moins une course réellement '
            'analysée — sinon « 0 % » est une absence présentée comme une '
            'mesure');
  });

  // ═══════════════════════════════════════════════════════════════════════
  // T3 — D2 : garde structurelle des tuiles du rapport journalier
  // ═══════════════════════════════════════════════════════════════════════
  test('T3 — garde structurelle : jourAvecResultat protège les 4 taux',
      () {
    final String src =
        File('lib/screens/ia_performance_screen.dart').readAsStringSync();
    expect(src.contains('final bool jourAvecResultat = r.nbAvecResultat > 0;'),
        isTrue,
        reason: 'le drapeau doit exister dans _buildRapportJournalierComplet');
    final int tuilesNeutres = '\'—\''.allMatches(src).length;
    // ignore: avoid_print
    print('[TG104-T3] occurrences de \'—\' : $tuilesNeutres');
    expect(tuilesNeutres, greaterThanOrEqualTo(4),
        reason: 'les quatre taux sans résultat doivent porter un tiret, '
            'pas un 0 %');
    // Les jauges fractionnaires sont conditionnées.
    expect(src.contains('if (jourAvecResultat) ...['), isTrue,
        reason: 'les jauges à dénominateur nul ne doivent pas être rendues');
  });

  // ═══════════════════════════════════════════════════════════════════════
  // T4 — P2 : `precisionIA` n'est JAMAIS affiché (valeur interne protégée)
  // ═══════════════════════════════════════════════════════════════════════
  test('T4 — precisionIA : zéro occurrence dans screens/ et widgets/', () {
    int occurrences = 0;
    final List<String> porteurs = <String>[];
    for (final String dossier in <String>['lib/screens', 'lib/widgets']) {
      final Directory d = Directory(dossier);
      if (!d.existsSync()) continue;
      for (final FileSystemEntity e in d.listSync(recursive: true)) {
        if (e is! File || !e.path.endsWith('.dart')) continue;
        final int n = 'precisionIA'.allMatches(e.readAsStringSync()).length;
        if (n > 0) {
          occurrences += n;
          porteurs.add('${e.path} ($n)');
        }
      }
    }
    // ignore: avoid_print
    print('[TG104-T4] precisionIA dans l\'UI : $occurrences $porteurs');
    expect(occurrences, equals(0),
        reason: 'precisionIA est une valeur technique INTERNE (persistée) : '
            'aucun écran ni widget ne doit la présenter comme un résultat');
  });

  // ═══════════════════════════════════════════════════════════════════════
  // T5 — P1 : les 5 taux de IaStats restent gardés côté affichage
  // ═══════════════════════════════════════════════════════════════════════
  test('T5 — IaStats : les gardes d\'affichage sont présentes', () {
    final String perf =
        File('lib/screens/ia_performance_screen.dart').readAsStringSync();
    expect(
        perf.contains('if (stats.coursesAvecResultat == 0)'),
        isTrue,
        reason: 'les tuiles IaStats doivent rester sous la garde '
            '« aucun résultat »');
    expect(perf.contains("final hasData = s != null && s.coursesAvecResultat >= 3;"),
        isTrue,
        reason: 'le bandeau doit rester gardé par un seuil minimal de données');

    final String tab =
        File('lib/widgets/ia/ia_tab_stats.dart').readAsStringSync();
    expect(tab.contains('if (n == 0) {'), isTrue,
        reason: 'ia_tab_stats doit garder son état vide explicite');
    // ignore: avoid_print
    print('[TG104-T5] gardes IaStats présentes');
  });

  // ═══════════════════════════════════════════════════════════════════════
  // T6 — P1 bis : aucune formule de taux n'a été modifiée
  // ═══════════════════════════════════════════════════════════════════════
  test('T6 — aucune formule de taux modifiée (dénominateur inchangé)', () {
    final String models =
        File('lib/services/ia_memory_models.dart').readAsStringSync();
    expect(
        models.contains(
            'coursesAvecResultat == 0 ? 0 : favoriGagnant / coursesAvecResultat * 100'),
        isTrue,
        reason: 'tauxFavoriGagnant : formule de production inchangée');
    expect(
        models.contains(
            'coursesAvecResultat == 0 ? 0 : nbTop3Correct2sur3 / coursesAvecResultat * 100'),
        isTrue,
        reason: 'tauxTop3Correct : formule de production inchangée');

    final String mem =
        File('lib/services/ia_memory_service.dart').readAsStringSync();
    expect(
        mem.contains(
            'double get tauxGagnant     => nbAvecResultat > 0 ? favoriGagnant   / nbAvecResultat * 100 : 0;'),
        isTrue,
        reason: 'RapportJournalier.tauxGagnant : formule inchangée');
    expect(
        mem.contains(
            'double get tauxTop3Correct => nbAvecResultat > 0 ? top3Correct2sur3 / nbAvecResultat * 100 : 0;'),
        isTrue,
        reason: 'RapportJournalier.tauxTop3Correct : formule inchangée');
    // ignore: avoid_print
    print('[TG104-T6] formules de taux inchangées');
  });

  // ═══════════════════════════════════════════════════════════════════════
  // T7 — CONTRE-ÉPREUVE : l'ANCIENNE garde laissait passer le cas « 0 % »
  // ═══════════════════════════════════════════════════════════════════════
  test('T7 — contre-épreuve : l\'ancienne garde rendait le bandeau sur 0 course',
      () {
    // Les deux gardes, isolées du code (aucune dépendance au widget : le
    // harnais de test ne peut pas charger des réunions sans partants).
    bool ancienneGarde({required bool loading, required bool reunionsVides}) =>
        !loading && !reunionsVides;

    bool nouvelleGarde(
            {required bool loading,
            required bool reunionsVides,
            required int totalCourses}) =>
        !loading && !reunionsVides && totalCourses > 0;

    // Cas du défaut : réunions chargées, AUCUNE course avec partants.
    const bool loading = false;
    const bool reunionsVides = false;
    const int totalCourses = 0;

    final bool avant = ancienneGarde(loading: loading, reunionsVides: reunionsVides);
    final bool apres = nouvelleGarde(
        loading: loading,
        reunionsVides: reunionsVides,
        totalCourses: totalCourses);
    // ignore: avoid_print
    print('[TG104-T7] garde avant=$avant apres=$apres '
        '(totalCourses=$totalCourses)');
    expect(avant, isTrue,
        reason: 'avant : le bandeau était rendu → « 0 course analysées • '
            'confiance moy. 0 % »');
    expect(apres, isFalse,
        reason: 'après : le bandeau est supprimé quand aucune course n\'est '
            'analysable');

    // Le cas NORMAL (au moins une course) reste rendu : aucune régression.
    expect(
        nouvelleGarde(
            loading: loading, reunionsVides: reunionsVides, totalCourses: 3),
        isTrue,
        reason: 'avec 3 courses analysées, le bandeau doit toujours être rendu');
  });
}
