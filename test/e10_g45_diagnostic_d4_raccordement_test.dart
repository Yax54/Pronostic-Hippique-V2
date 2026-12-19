// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 2 / §5.3 — CONTRE-ÉPREUVES DU RACCORDEMENT DU DIAGNOSTIC DÉCISIONNEL D4
//
//  ── CE QUE CE FICHIER DOIT DÉMONTRER, ET PAS SEULEMENT VÉRIFIER ────────────
//
//  Un test qui constaterait la présence d'un import passerait aussi bien sur un
//  panneau jamais monté. Chaque groupe mesure donc une propriété qui ÉCHOUE si
//  le raccordement est retiré ou cassé :
//
//    A. le panneau est ATTEINT depuis la fiche course (source) ET il est
//       réellement CONSTRUIT dans l'arbre de widgets monté ;
//    B. il publie les grandeurs RÉELLEMENT produites par `diagnostiquerDecisionD4`
//       (probabilité comparée, seuil appliqué) — et non des valeurs recopiées ;
//    C. les TROIS origines sont DISTINGUÉES et libellées différemment :
//       abstention D4 / D4 indisponible / hors périmètre D4 ;
//    D. la PROVENANCE des paramètres est publiée : origine de la table §8.4,
//       motif de provenance, β et γ ;
//    E. les gardes structurelles existantes restent INTACTES : aucun écran ni
//       widget n'appelle `probabilitesDecisionnelles(`, la liste R-13.1 reste
//       exactement les quatre modules autorisés, et aucun écran n'appelle
//       `cascadeRecommandation(` nue.
//
//  ⚠️ Aucun test existant n'est supprimé ni affaibli : ce fichier s'AJOUTE.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/diagnostic_decisionnel_d4.dart';
import 'package:pronostic_hippique/services/recherche/arbitrage_decisionnel_d4.dart'
    show OrigineArbitrageD4;
import 'package:pronostic_hippique/services/ia_memory_models.dart'
    show SeuilsConfianceAdaptatifs;
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/widgets/ia/panneau_diagnostic_decisionnel_d4.dart';

// ═══════════════════════════════════════════════════════════════════════════
//  1. FIXTURES
// ═══════════════════════════════════════════════════════════════════════════

ZtPartant _p(int num, double score, String cote) => ZtPartant(
      numero: '$num',
      nom: 'CHEVAL $num',
      driver: 'DRIVER $num',
      entraineur: 'ENTRAINEUR $num',
      proprietaire: 'PROPRIETAIRE $num',
      gains: '10000',
      record: "1'15\"0",
      musique: '1a2a3a1a5a',
      cote: cote,
      ageSexe: 'H5',
      scoreIA: score,
      rang: num,
    );

ZtCourse _course({
  required List<double> scores,
  required List<String> cotes,
  required int numCourse,
  bool isQuarte = false,
}) =>
    ZtCourse(
      numCourse: numCourse,
      anchor: 'R1C$numCourse',
      nom: 'PRIX DE PREUVE',
      heure: '15:15',
      distance: '2400m',
      prix: '30000',
      type: 'Plat',
      piste: 'bon',
      categorie: '',
      isQuinte: false,
      isQuarte: isQuarte,
      isClassiqueSansMultiple: false,
      pronosticZt: const <int>[],
      partants: <ZtPartant>[
        for (int i = 0; i < scores.length; i++) _p(i + 1, scores[i], cotes[i])
      ],
      dateStr: '17022027',
    );

/// Course dont la cascade sort un Couplé Gagnant et dont P_CG est SOUS le
/// seuil D4 : D4 statue donc en ABSTENTION.
ZtCourse _courseAbstention() => _course(
      scores: const <double>[90, 89, 87, 80, 70, 60],
      cotes: const <String>['2.5', '3.0', '4.0', '9', '12', '15'],
      numCourse: 50,
    );

/// Course dont le champ est TROP COURT : la distribution est indisponible.
ZtCourse _courseIndisponible() => _course(
      scores: const <double>[90, 78, 66, 55],
      cotes: const <String>['2.0', '9', '12', '15'],
      numCourse: 42,
    );

/// Petite clé JSON pour un affichage de tableau à deux colonnes.
String _pct(double v) => '${(v * 100).toStringAsFixed(2)} %';

/// Tous les textes réellement rendus.
List<String> _textes(WidgetTester tester) => tester
    .widgetList<Text>(find.byType(Text))
    .map((Text t) => t.data ?? '')
    .where((String s) => s.isNotEmpty)
    .toList();

/// Pompage borné (jamais `pumpAndSettle` : l'écran hôte porte un
/// `Timer.periodic` qui ne se stabilise jamais).
Future<void> _pomper(WidgetTester tester) async {
  for (int i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

/// Source d'un fichier, commentaires retirés, littéraux de chaîne préservés.
String _sansCommentaires(String src) {
  final StringBuffer out = StringBuffer();
  int i = 0;
  final int n = src.length;
  while (i < n) {
    final String c = src[i];
    if (c == "'" || c == '"') {
      final bool triple = i + 2 < n && src[i + 1] == c && src[i + 2] == c;
      final String q = triple ? c * 3 : c;
      out.write(q);
      i += q.length;
      while (i < n && !src.startsWith(q, i)) {
        if (src[i] == r'\') {
          out.write(src[i]);
          i++;
          if (i < n) {
            out.write(src[i]);
            i++;
          }
          continue;
        }
        out.write(src[i]);
        i++;
      }
      if (i < n) {
        out.write(q);
        i += q.length;
      }
      continue;
    }
    if (i + 1 < n && src[i] == '/' && src[i + 1] == '/') {
      while (i < n && src[i] != '\n') {
        i++;
      }
      continue;
    }
    if (i + 1 < n && src[i] == '/' && src[i + 1] == '*') {
      i += 2;
      while (i + 1 < n && !(src[i] == '*' && src[i + 1] == '/')) {
        i++;
      }
      i += 2;
      continue;
    }
    out.write(c);
    i++;
  }
  return out.toString();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await IaMemoryService.instance.recharger();
  });

  // ═════════════════════════════════════════════════════════════════════════
  group('A — LE PANNEAU EST ATTEINT DEPUIS LA FICHE COURSE', () {
    test('A.1 `diagnostiquerDecisionD4` a désormais un appelant de PRODUCTION', () {
      final List<String> appelants = <String>[];
      for (final FileSystemEntity e
          in Directory('lib').listSync(recursive: true)) {
        if (e is! File || !e.path.endsWith('.dart')) continue;
        final String src = _sansCommentaires(e.readAsStringSync());
        // On compte les APPELS, pas la déclaration : la déclaration porte le
        // type de retour, pas une parenthèse d'appel suivie d'un `;` ou d'un
        // argument nommé.
        final int appels =
            RegExp(r'diagnostiquerDecisionD4\(').allMatches(src).length;
        final int declarations =
            RegExp(r'DiagnosticDecisionnelD4\s+diagnostiquerDecisionD4')
                .allMatches(src)
                .length;
        if (appels - declarations > 0) {
          appelants.add('${e.path.replaceAll(r'\', '/')} ×${appels - declarations}');
        }
      }

      // ignore: avoid_print
      print('[A.1] appelants de production : $appelants');

      expect(appelants, isNotEmpty,
          reason: 'le diagnostic D4 n\'a AUCUN appelant de production : il ne '
              'documente donc aucune décision réelle');
      expect(
          appelants
              .any((String a) =>
                  a.contains('widgets/ia/panneau_diagnostic_decisionnel_d4.dart')),
          isTrue,
          reason: 'le consommateur attendu est le panneau de publication : '
              '$appelants');
      // Aucun ÉCRAN ne l'appelle en direct : la garde R-6.7 interdit aux
      // écrans de fabriquer eux-mêmes des grandeurs décisionnelles.
      expect(
          appelants.any((String a) => a.startsWith('lib/screens/')), isFalse,
          reason: 'un écran appelle le diagnostic en direct : $appelants');
    });

    test('A.2 la fiche course MONTE le panneau', () {
      final String src = File('lib/screens/course_detail_screen.dart')
          .readAsStringSync();
      expect(src.contains('PanneauDiagnosticDecisionnelD4('), isTrue,
          reason: 'la fiche course doit instancier le panneau : sans cela le '
              'diagnostic reste sans consommateur');
      // Le classement transmis doit être CELUI de la cascade de cette fiche.
      expect(src.contains('scoresClasses: _pronostic.top5'), isTrue,
          reason: 'le diagnostic doit porter sur le classement réellement '
              'employé par la cascade ; `course.partantsParRangIA` décrirait '
              'une décision qui n\'a pas eu lieu');
    });

    testWidgets('A.3 le panneau est RÉELLEMENT construit dans l\'arbre',
        (WidgetTester tester) async {
      final ZtCourse c = _courseAbstention();
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: PanneauDiagnosticDecisionnelD4(
              course: c,
              scoresClasses: c.partantsParRangIA,
              seuils: SeuilsConfianceAdaptatifs(),
              ouvertParDefaut: true,
            ),
          ),
        ),
      ));
      await _pomper(tester);

      expect(find.byType(PanneauDiagnosticDecisionnelD4).evaluate().length, 1,
          reason: 'TÉMOIN : sans montage, toutes les assertions suivantes '
              'seraient vides');
      final List<String> t = _textes(tester);
      // ignore: avoid_print
      print('[A.3] ${t.length} textes rendus');
      expect(t.any((String s) => s.contains('Diagnostic décisionnel D4')),
          isTrue,
          reason: 'le titre du panneau doit être rendu : $t');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  group('B — LE PANNEAU PUBLIE LES GRANDEURS RÉELLEMENT PRODUITES', () {
    testWidgets('B.1 la probabilité et le seuil affichés sont CEUX du moteur',
        (WidgetTester tester) async {
      final ZtCourse c = _courseAbstention();
      final SeuilsConfianceAdaptatifs s = SeuilsConfianceAdaptatifs();
      final DiagnosticDecisionnelD4 d = diagnostiquerDecisionD4(
        course: c,
        seuils: s,
        scoresClasses: c.partantsParRangIA,
      );

      // TÉMOIN DE NON-VACUITÉ : le cas doit réellement produire une abstention
      // chiffrée, sinon l'assertion d'affichage porterait sur du vide.
      expect(d.arbitrage?.origine, OrigineArbitrageD4.d4AStatue);
      expect(d.probabiliteComparee, isNotNull);
      expect(d.seuilApplique, isNotNull);

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: PanneauDiagnosticDecisionnelD4(
              course: c,
              scoresClasses: c.partantsParRangIA,
              seuils: s,
              ouvertParDefaut: true,
            ),
          ),
        ),
      ));
      await _pomper(tester);

      final List<String> t = _textes(tester);
      // ignore: avoid_print
      print('[B.1] P=${_pct(d.probabiliteComparee!)} '
          'seuil=${_pct(d.seuilApplique!)} | textes=$t');

      expect(t, contains(_pct(d.probabiliteComparee!)),
          reason: 'la probabilité comparée doit être publiée telle que le '
              'moteur l\'a produite');
      expect(t, contains(_pct(d.seuilApplique!)),
          reason: 'le seuil appliqué doit être publié tel que le moteur l\'a '
              'appliqué');
    });

    testWidgets('B.2 une CONFIRMATION et une ABSTENTION ne se lisent pas pareil',
        (WidgetTester tester) async {
      final ZtCourse confirmee = _course(
        scores: const <double>[88, 70, 62, 55, 48, 42],
        cotes: const <String>['2.5', '9', '12', '15', '20', '25'],
        numCourse: 30,
      );
      final ZtCourse abstention = _courseAbstention();

      Future<List<String>> rendre(ZtCourse c) async {
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PanneauDiagnosticDecisionnelD4(
                key: ValueKey<String>(c.anchor),
                course: c,
                scoresClasses: c.partantsParRangIA,
                seuils: SeuilsConfianceAdaptatifs(),
                ouvertParDefaut: true,
              ),
            ),
          ),
        ));
        await _pomper(tester);
        return _textes(tester);
      }

      final List<String> tc = await rendre(confirmee);
      final List<String> ta = await rendre(abstention);

      // ignore: avoid_print
      print('[B.2] confirmée → ${tc.where((s) => s.contains('D4 a statué'))} | '
          'abstention → ${ta.where((s) => s.contains('D4 a statué'))}');

      expect(tc.any((String s) => s.contains('CONFIRMÉE')), isTrue,
          reason: 'une confirmation doit être libellée comme telle : $tc');
      expect(ta.any((String s) => s.contains('ABSTENTION')), isTrue,
          reason: 'une abstention doit être libellée comme telle : $ta');
      // Le témoin qui échoue si les deux libellés étaient confondus.
      expect(tc.any((String s) => s.contains('ABSTENTION')), isFalse,
          reason: 'une confirmation ne doit JAMAIS être présentée comme une '
              'abstention : $tc');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  group('C — LES TROIS ORIGINES SONT DISTINGUÉES', () {
    testWidgets('C.1 D4 INDISPONIBLE est nommé, avec son motif',
        (WidgetTester tester) async {
      final ZtCourse c = _courseIndisponible();
      final DiagnosticDecisionnelD4 d = diagnostiquerDecisionD4(
        course: c,
        seuils: SeuilsConfianceAdaptatifs(),
        scoresClasses: c.partantsParRangIA,
      );
      expect(d.arbitrage?.origine, OrigineArbitrageD4.d4Indisponible,
          reason: 'TÉMOIN : le cas doit réellement être une indisponibilité');

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: PanneauDiagnosticDecisionnelD4(
              course: c,
              scoresClasses: c.partantsParRangIA,
              seuils: SeuilsConfianceAdaptatifs(),
              ouvertParDefaut: true,
            ),
          ),
        ),
      ));
      await _pomper(tester);
      final List<String> t = _textes(tester);
      // ignore: avoid_print
      print('[C.1] ${t.where((s) => s.contains('INDISPONIBLE'))}');

      expect(t.any((String s) => s.contains('INDISPONIBLE')), isTrue,
          reason: 'une indisponibilité doit être dite : $t');
      expect(t.any((String s) => s.contains('effectif INSUFFISANT')), isTrue,
          reason: 'l\'état de distribution doit être nommé : $t');
      // Une indisponibilité ne doit jamais être présentée comme une abstention.
      expect(t.any((String s) => s.contains('ABSTENTION')), isFalse,
          reason: 'indisponibilité ≠ abstention : $t');
    });

    testWidgets('C.2 HORS PÉRIMÈTRE D4 est nommé', (WidgetTester tester) async {
      // Un Quarté+ : D4 n'a pas de seuil validé pour ce type.
      final ZtCourse c = _course(
        scores: const <double>[95, 60, 55, 50, 48, 45],
        cotes: const <String>['1.5', '11', '14', '18', '22', '26'],
        numCourse: 77,
        isQuarte: true,
      );
      final DiagnosticDecisionnelD4 d = diagnostiquerDecisionD4(
        course: c,
        seuils: SeuilsConfianceAdaptatifs(),
        scoresClasses: c.partantsParRangIA,
      );
      // ignore: avoid_print
      print('[C.2] historique=${d.typeHistorique} origine=${d.arbitrage?.origine.name}');

      expect(d.arbitrage?.origine, OrigineArbitrageD4.horsPerimetreD4,
          reason: 'TÉMOIN : le Quarté+ doit sortir du périmètre D4 (type réel '
              'mesuré : ${d.typeHistorique})');

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: PanneauDiagnosticDecisionnelD4(
              course: c,
              scoresClasses: c.partantsParRangIA,
              seuils: SeuilsConfianceAdaptatifs(),
              ouvertParDefaut: true,
            ),
          ),
        ),
      ));
      await _pomper(tester);
      final List<String> t = _textes(tester);
      expect(t.any((String s) => s.contains('hors périmètre D4')), isTrue,
          reason: 'un hors-périmètre doit être dit, et non laissé muet : $t');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  group('D — LA PROVENANCE DES PARAMÈTRES EST PUBLIÉE', () {
    testWidgets('D.1 origine de table, motif, β et γ sont rendus',
        (WidgetTester tester) async {
      final ZtCourse c = _courseAbstention();
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: PanneauDiagnosticDecisionnelD4(
              course: c,
              scoresClasses: c.partantsParRangIA,
              seuils: SeuilsConfianceAdaptatifs(),
              ouvertParDefaut: true,
            ),
          ),
        ),
      ));
      await _pomper(tester);
      final List<String> t = _textes(tester);

      final DiagnosticDecisionnelD4 d = diagnostiquerDecisionD4(
        course: c,
        seuils: SeuilsConfianceAdaptatifs(),
        scoresClasses: c.partantsParRangIA,
      );
      final String origine = d.contexte!.table.origine;
      final double beta = d.contexte!.table.parametres.beta;
      final double gamma = d.contexte!.table.parametres.gamma;

      // ignore: avoid_print
      print('[D.1] origine=$origine β=$beta γ=$gamma '
          'motif=${d.contexte!.motifProvenance}');

      expect(t.any((String s) => s.contains('Provenance des paramètres')),
          isTrue,
          reason: 'la section provenance doit exister : $t');
      expect(t, contains(origine),
          reason: 'l\'origine réelle de la table §8.4 doit être publiée');
      expect(t, contains('$beta'),
          reason: 'β doit être publié tel quel : aucune valeur recopiée');
      expect(t, contains('$gamma'),
          reason: 'γ doit être publié tel quel');
      expect(t, contains(d.contexte!.motifProvenance),
          reason: 'le motif de provenance doit être publié mot pour mot');
      // Témoin de non-vacuité : le motif ne doit pas être un tiret vide.
      expect(d.contexte!.motifProvenance, isNot('—'));
      expect(d.contexte!.motifProvenance.length, greaterThan(5));
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  group('E — LES GARDES STRUCTURELLES RESTENT INTACTES', () {
    test('E.1 aucun ÉCRAN ni WIDGET n\'appelle `probabilitesDecisionnelles(`',
        () {
      final List<String> fabricants = <String>[];
      for (final FileSystemEntity f
          in Directory('lib').listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        final String p = f.path.replaceAll(r'\', '/');
        if (!p.startsWith('lib/screens/') && !p.startsWith('lib/widgets/')) {
          continue;
        }
        if (_sansCommentaires(f.readAsStringSync())
            .contains('probabilitesDecisionnelles(')) {
          fabricants.add(p);
        }
      }
      expect(fabricants, isEmpty,
          reason: '★ R-6.7 : un écran fabrique ses propres probabilités '
              'décisionnelles : $fabricants');
    });

    test('E.2 R-13.1 : la liste des importateurs est INCHANGÉE', () {
      // ── G.62 — CE MOTIF ÉTAIT FAUX DE DEUX FAÇONS, MESURÉES ENSEMBLE ─────
      //
      //  Le motif employé ici était `[^'"]*recalibration_dynamique\.dart`, qui
      //  accepte N'IMPORTE QUELLE chaîne avant `recalibration_dynamique.dart`.
      //  Deux erreurs en résultaient, dans le MÊME relevé :
      //
      //   ① FAUX POSITIF : `lib/main.dart` était compté comme importateur du
      //      MOTEUR parce qu'un COMMENTAIRE mentionne
      //      `services/recherche/recalibration_dynamique.dart` et qu'un import
      //      de `service_recalibration_dynamique.dart` (le SERVICE, autorisé)
      //      contient la même sous-chaîne. `main.dart` ne fait NI l'un NI
      //      l'autre : il importe le service, jamais le moteur.
      //      (Vérifié : `grep -n "recalibration_dynamique" lib/main.dart` rend
      //      une ligne de commentaire l.77 et l'import du service l.83.)
      //
      //   ② FAUX NÉGATIF, plus grave : `service_recalibration_dynamique.dart`
      //      — qui importe le moteur pour de bon (l.68 :
      //      `import 'recherche/recalibration_dynamique.dart';`) — était
      //      ABSENT de la liste, donc invisible. La garde ne voyait QUE QUATRE
      //      consommateurs là où il y en a CINQ, et elle ne voyait pas celui
      //      qui fait le travail lourd.
      //
      //  Le motif ci-dessous exige un CHEMIN DE FICHIER (aucun `/` ni quote
      //  dans la partie intermédiaire) et non une sous-chaîne quelconque :
      //  c'est exactement le motif validé par la garde autoritaire
      //  (`test/services/recalibration_dynamique_test.dart`, G.57), appliqué
      //  ici avec la MÊME exigence. La liste attendue est celle de G.49 : les
      //  CINQ consommateurs autorisés, `lib/main.dart` EXCLU.
      final RegExp directive = RegExp(
          r'''^\s*(?:import|export)\s+['"](?:[^'"]*/)?recalibration_dynamique\.dart['"]''',
          multiLine: true);
      final List<String> consommateurs = <String>[];
      for (final FileSystemEntity f
          in Directory('lib').listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        // Exclusion par ÉGALITÉ DE CHEMIN EXACT : le moteur lui-même.
        if (f.path.replaceAll(r'\', '/') ==
            'lib/services/recherche/recalibration_dynamique.dart') {
          continue;
        }
        if (f.readAsStringSync().split('\n').any(directive.hasMatch)) {
          consommateurs.add(f.path.replaceAll(r'\', '/'));
        }
      }
      consommateurs.sort();
      expect(consommateurs, <String>[
        'lib/services/laboratoire/probabilites_trois_modes.dart',
        'lib/services/recalibration_dynamique_store.dart',
        'lib/services/recherche/raccordement_seuils_d4.dart',
        'lib/services/recherche/seuils_decisionnels_d4.dart',
        'lib/services/service_recalibration_dynamique.dart',
      ], reason: 'liste mesurée : $consommateurs');
      // TÉMOIN DE NON-AVEUGLEMENT : les deux pièges de nom sont réellement vus.
      expect(consommateurs.contains('lib/main.dart'), isFalse,
          reason: 'main.dart importe le SERVICE, pas le moteur : il ne doit '
              'jamais être compté');
      expect(
          consommateurs
              .contains('lib/services/service_recalibration_dynamique.dart'),
          isTrue,
          reason: 'le service qui importe réellement le moteur doit être VU, '
              'sinon la garde est aveugle à celui qui fait le travail lourd');
    });

    test('E.3 aucun ÉCRAN n\'appelle `cascadeRecommandation(` nue', () {
      final List<String> fautifs = <String>[];
      for (final FileSystemEntity f
          in Directory('lib/screens').listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        if (_sansCommentaires(f.readAsStringSync())
            .contains('cascadeRecommandation(')) {
          fautifs.add(f.path.replaceAll(r'\', '/'));
        }
      }
      expect(fautifs, isEmpty,
          reason: '★ R-6.6 : un écran court-circuite le point d\'entrée '
              'décisionnel : $fautifs');
    });

    test('E.4 le panneau n\'importe NI la recalibration NI la calibration brute',
        () {
      final String src = _sansCommentaires(
          File('lib/widgets/ia/panneau_diagnostic_decisionnel_d4.dart')
              .readAsStringSync());
      expect(src.contains('recalibration_dynamique.dart'), isFalse);
      expect(src.contains('calibration_probabilites.dart'), isFalse);
      // Témoin de non-vacuité : le dépouillement n'a pas vidé le fichier.
      expect(src.length, greaterThan(2000),
          reason: 'mesure=${src.length} caractères de code');
    });

    test('E.5 le panneau n\'ÉCRIT rien et ne lit aucune horloge', () {
      final String src = _sansCommentaires(
          File('lib/widgets/ia/panneau_diagnostic_decisionnel_d4.dart')
              .readAsStringSync());
      for (final String interdit in <String>[
        'DateTime.now',
        'SharedPreferences',
        'Hive',
        'setString',
        'enregistrerPronostic',
      ]) {
        expect(src.contains(interdit), isFalse,
            reason: '« $interdit » est interdit : le diagnostic RAPporte, il '
                'n\'écrit pas');
      }
    });
  });
}
