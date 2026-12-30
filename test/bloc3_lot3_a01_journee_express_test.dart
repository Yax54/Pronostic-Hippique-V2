// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 3 — §3.1 A01 : « JOURNÉE EXPRESS » ET COHÉRENCE DES CARTES
//
//  DÉFAUT MESURÉ SUR LA BASE `b227428` :
//    `_buildJourneeExpress()` (home_screen.dart ~2737) décide de la PROVENANCE
//    de sa sélection par le seul test `conseilCourses.isNotEmpty` :
//
//        final conseilCourses = alertSvc.coursesConseilIA;
//        if (conseilCourses.isNotEmpty) { … } else { … toutes les courses … }
//        final source = conseilCourses.isNotEmpty ? '🎯 Selon tes critères'
//                                                  : '🏆 Meilleures scores IA';
//
//    Or `coursesConseilIA` est VIDE dans deux cas de sens opposé :
//      (a) le bouton `conseils_filtres_actifs` est OFF
//          → l'utilisateur a DÉSACTIVÉ les filtres ;
//      (b) le bouton est ON avec des critères et ZÉRO correspondance
//          → l'utilisateur a des critères actifs qui ne retiennent rien.
//    Dans les deux cas, le `else` remplit silencieusement la carte avec une
//    sélection générale de TOUTES les courses de la journée.
//
//  LA CONSIGNE (§3.1 A01) EXIGE :
//    • filtres actifs + zéro correspondance → afficher l'absence, ne pas
//      remplir les places avec une sélection générale ;
//    • filtres inactifs → décrire le tri réel (« scores »), sans lui donner
//      la valeur d'un conseil validé.
//
//  ⚠️ FICHIER DE TEST UNIQUEMENT. Réseau substitué par `http.runWithClient`
//     + `MockClient`. Le chemin de production est traversé
//     (réseau → ZoneTurfService → DataRefreshService.refresh →
//      recalculerCoursesConseilIA → HomeScreen monté).
// ═══════════════════════════════════════════════════════════════════════════

library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/main.dart' show NavigationNotifier;
import 'package:pronostic_hippique/screens/home_screen.dart';
import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/cote_tracker_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';

import 'support/double_canal_file_notifs.dart';

// ─────────────────────────────── Réseau simulé ─────────────────────────────

String _fmt(DateTime d) => '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

/// Trois courses réparties sur DEUX réunions, toutes dans la fenêtre de 30 min.
///   • R1 VINCENNES   C1 — 2850 m — « PRIX VINCENNES C1 »
///   • R1 VINCENNES   C2 — 2200 m — « PRIX VINCENNES C2 »
///   • R2 DEAUVILLE   C1 — 2100 m — « PRIX DEAUVILLE C1 » (trot attelé)
String _corpsProgramme(DateTime maintenant) {
  final int ts = maintenant.add(const Duration(hours: 2)).millisecondsSinceEpoch;
  final String date = _fmt(maintenant);

  Map<String, Object?> course(int numOrdre, String libelle, int distance) =>
      <String, Object?>{
        'numOrdre': numOrdre,
        'libelle': libelle,
        'distance': distance,
        'montantPrix': 60000,
        'discipline': 'TROT_ATTELE',
        'nombreDeclaresPartants': 2,
        'heureDepart': ts,
        'dateStr': date,
        'paris': <Map<String, Object?>>[
          <String, Object?>{'typePari': 'E_SIMPLE_GAGNANT'}
        ],
      };

  return jsonEncode(<String, Object?>{
    'programme': <String, Object?>{
      'reunions': <Map<String, Object?>>[
        <String, Object?>{
          'numOfficiel': 1,
          'statut': 'PROGRAMMEE',
          'hippodrome': <String, Object?>{
            'libelleLong': 'VINCENNES (FRANCE)',
            'libelleCourt': 'VINCENNES',
          },
          'courses': <Map<String, Object?>>[
            course(1, 'PRIX VINCENNES C1', 2850),
            course(2, 'PRIX VINCENNES C2', 2200),
          ],
        },
        <String, Object?>{
          'numOfficiel': 2,
          'statut': 'PROGRAMMEE',
          'hippodrome': <String, Object?>{
            'libelleLong': 'DEAUVILLE (FRANCE)',
            'libelleCourt': 'DEAUVILLE',
          },
          'courses': <Map<String, Object?>>[
            course(1, 'PRIX DEAUVILLE C1', 2100),
          ],
        },
      ],
    },
  });
}

String _corpsPartants() => jsonEncode(<String, Object?>{
      'participants': <Map<String, Object?>>[
        <String, Object?>{'numPmu': 7, 'nom': 'CHEVAL_A', 'cote': 2.5},
        <String, Object?>{'numPmu': 3, 'nom': 'CHEVAL_B', 'cote': 8.0},
      ],
    });

/// Partants dont le PREMIER par cote est « non partant » : il ne doit pas
/// apparaître comme cheval du top de la carte (partantsParRangIA l'exclut).
String _corpsPartantsAvecHorsCourse() => jsonEncode(<String, Object?>{
      'participants': <Map<String, Object?>>[
        <String, Object?>{
          'numPmu': 7,
          'nom': 'CHEVAL_HORSE_COURSE',
          'cote': 1.5,
          'statutPmu': 'NON_PARTANT',
        },
        <String, Object?>{'numPmu': 3, 'nom': 'CHEVAL_ACTIF', 'cote': 8.0},
      ],
    });

/// Programme dont les trois courses ont des départs ÉCHELONNÉS (bornes de la
/// fenêtre de 30 minutes : « depuis maintenant − 30 min »).
String _corpsProgrammeBornes(DateTime maintenant) {
  String ts(DateTime d) => d.millisecondsSinceEpoch.toString();
  final String date = _fmt(maintenant);

  Map<String, Object?> course(int numOrdre, String libelle, int distance,
          DateTime depart) =>
      <String, Object?>{
        'numOrdre': numOrdre,
        'libelle': libelle,
        'distance': distance,
        'montantPrix': 60000,
        'discipline': 'TROT_ATTELE',
        'nombreDeclaresPartants': 2,
        'heureDepart': int.parse(ts(depart)),
        'dateStr': date,
        'paris': <Map<String, Object?>>[
          <String, Object?>{'typePari': 'E_SIMPLE_GAGNANT'}
        ],
      };

  return jsonEncode(<String, Object?>{
    'programme': <String, Object?>{
      'reunions': <Map<String, Object?>>[
        <String, Object?>{
          'numOfficiel': 1,
          'statut': 'PROGRAMMEE',
          'hippodrome': <String, Object?>{
            'libelleLong': 'VINCENNES (FRANCE)',
            'libelleCourt': 'VINCENNES',
          },
          'courses': <Map<String, Object?>>[
            // HORS fenêtre (départ il y a 31 minutes)
            course(1, 'PRIX HORS FENETRE', 2850,
                maintenant.subtract(const Duration(minutes: 31))),
            // DANS la fenêtre (départ il y a 29 minutes)
            course(2, 'PRIX DANS FENETRE', 2200,
                maintenant.subtract(const Duration(minutes: 29))),
            // DANS la fenêtre (départ dans 2 heures)
            course(3, 'PRIX A VENIR', 2100,
                maintenant.add(const Duration(hours: 2))),
          ],
        },
      ],
    },
  });
}

Future<T> _avecReseau<T>(
  Future<T> Function() action, {
  required DateTime maintenant,
}) {
  final String programme = _corpsProgramme(maintenant);
  final String partants = _corpsPartants();
  final MockClient client = MockClient((http.Request request) async {
    const Map<String, String> entetes = <String, String>{
      'content-type': 'application/json'
    };
    final String p = request.url.path;
    if (p.contains('rapports-definitifs')) {
      return http.Response('[]', 200, headers: entetes);
    }
    if (p.contains('participants')) {
      return http.Response(partants, 200, headers: entetes);
    }
    if (p.contains('programme')) {
      return http.Response(programme, 200, headers: entetes);
    }
    return http.Response('{}', 200, headers: entetes);
  });
  return http.runWithClient(action, () => client);
}

Future<T> _avecReseauBrut<T>(
  Future<T> Function() action, {
  required String programme,
  required String partants,
}) {
  final MockClient client = MockClient((http.Request request) async {
    const Map<String, String> entetes = <String, String>{
      'content-type': 'application/json'
    };
    final String p = request.url.path;
    if (p.contains('rapports-definitifs')) {
      return http.Response('[]', 200, headers: entetes);
    }
    if (p.contains('participants')) {
      return http.Response(partants, 200, headers: entetes);
    }
    if (p.contains('programme')) {
      return http.Response(programme, 200, headers: entetes);
    }
    return http.Response('{}', 200, headers: entetes);
  });
  return http.runWithClient(action, () => client);
}

// ─────────────────────────────── Outils ────────────────────────────────────

List<String> _textes(WidgetTester tester) => tester
    .widgetList<Text>(find.byType(Text))
    .map((Text t) => t.data ?? '')
    .where((String s) => s.isNotEmpty)
    .toList();

/// Les deux libellés de provenance possibles de la carte « Journée Express ».
/// Le libellé « critères » doit NOMMER les critères (consigne §3.1 A01) :
/// on accepte donc le préfixe, et on exige les critères dans le texte.
bool _provenanceCriteresRendue(WidgetTester tester) =>
    _textes(tester).any((String t) => t.startsWith('🎯 Selon tes critères'));
bool _provenanceScoresRendue(WidgetTester tester) =>
    _textes(tester).any((String t) => t == '🏆 Meilleures scores IA');

/// Compte les lignes de course rendues dans la carte Journée Express :
/// chaque ligne porte un badge de score « NN% » et un numéro d'ordre en cercle.
/// On s'appuie sur le libellé de la ligne pied de carte :
/// `'N course(s) — appuie pour voir les conseils'`.
int? _nbCoursesAnnonce(WidgetTester tester) {
  final List<String> ts = _textes(tester);
  for (final String t in ts) {
    final RegExpMatch? m = RegExp(r'^(\d+) courses? — appuie pour voir les conseils$')
        .firstMatch(t);
    if (m != null) return int.parse(m.group(1)!);
  }
  return null;
}

Future<void> _preparer(Map<String, Object> prefs) async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    'ia_precision_migrated_v3': true,
    'ia_poids_v3': json.encode(<String, double>{
      'forme': 0.25,
      'gains': 0.13,
      'record': 0.10,
    }),
    'ia_seuils_v1': json.encode(<String, Object>{}),
    'ia_precision_v2': json.encode(<String, Object>{}),
    'ia_stats_labels_v1': json.encode(<String, Object>{}),
    'ia_stats_types_v1': <String>[],
    'ia_journal_v2': <String>[],
    ...prefs,
  });
  installerDoubleCanalFileNotifs(null);
  AlertService.instance.reinitialiserChaineFilePourTest();
  ZoneTurfService.viderCachePourResetComplet();
  DataRefreshService.instance.viderMemoirePourResetComplet();
  await AlertService.instance.recharger();
}

/// Textes rendus **à l'intérieur de la carte « Journée Express » uniquement**.
/// La carte est le seul widget portant le dégradé `0xFF0F2027 → 0xFF1A1A3A`.
/// Restreindre la lecture évite de confondre les autres sections de l'accueil
/// (« Prochaines Courses », « Réunions », …) qui listent forcément TOUTES les
/// courses.
List<String> _textesJourneeExpress(WidgetTester tester) {
  final Finder cartes = find.byWidgetPredicate((Widget w) =>
      w is Container &&
      w.decoration is BoxDecoration &&
      (w.decoration! as BoxDecoration).gradient is LinearGradient &&
      ((w.decoration! as BoxDecoration).gradient! as LinearGradient)
              .colors
              .length == 2 &&
      ((w.decoration! as BoxDecoration).gradient! as LinearGradient)
              .colors[0]
              .toARGB32() ==
          0xFF0F2027);
  if (cartes.evaluate().isEmpty) return <String>[];
  final Finder cible = cartes.first;
  return tester
      .widgetList<Text>(find.descendant(of: cible, matching: find.byType(Text)))
      .map((Text t) => t.data ?? '')
      .where((String s) => s.isNotEmpty)
      .toList();
}

Future<void> _monterAccueil(WidgetTester tester) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = const Size(900, 4000);
  addTearDown(tester.view.reset);

  final void Function(FlutterErrorDetails)? ancien = FlutterError.onError;
  FlutterError.onError = (FlutterErrorDetails details) {
    if (details.toString().contains('overflowed')) return;
    ancien?.call(details);
  };
  try {
    await tester.pumpWidget(
      MultiProvider(
        providers: <ChangeNotifierProvider<ChangeNotifier>>[
          ChangeNotifierProvider<DataRefreshService>.value(
              value: DataRefreshService.instance),
          ChangeNotifierProvider<NavigationNotifier>(
              create: (_) => NavigationNotifier()),
          ChangeNotifierProvider<AlertService>.value(
              value: AlertService.instance),
        ],
        child: const MaterialApp(home: HomeScreen()),
      ),
    );
    for (int i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  } finally {
    FlutterError.onError = ancien;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDownAll(() {
    CoteTrackerService.instance.arreter();
    DataRefreshService.instance.dispose();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A01-1 — FILTRES ACTIFS, ZÉRO CORRESPONDANCE
  //
  //  L'utilisateur a le bouton ON et un critère d'hippodrome qui ne retient
  //  AUCUNE course (hippodrome « PARIS-LONGCHAMP » absent du programme).
  //  Le bandeau doit déjà dire « aucun résultat » ; la carte Journée Express
  //  ne doit PAS, elle, se remplir avec les trois courses de la journée.
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets(
      'A01-1 — filtres ACTIFS + zéro correspondance : Journée Express ne doit '
      'pas se remplir avec une sélection générale',
      (WidgetTester tester) async {
    final DateTime maintenant = DateTime.now();
    await _preparer(<String, Object>{
      'conseils_filtres_actifs': true,
      'conseils_filtres_hippodromes': <String>['PARIS-LONGCHAMP'],
    });

    await _avecReseau(() async {
      await _monterAccueil(tester);
      await DataRefreshService.instance.refresh();
      for (int i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }

      // ── État produit par le service (la référence) ──────────────────
      final AlertService svc = AlertService.instance;
      debugPrint('[MESURE A01-1] conseilsFiltresActifs=${svc.conseilsFiltresActifs} '
          'hippos=${svc.conseilsFiltresHippodromes} '
          'coursesConseilIA=${svc.coursesConseilIA.length} '
          'toutesCoursesConseilIA=${svc.toutesCoursesConseilIA.length} '
          'reunions=${DataRefreshService.instance.reunions.length}');

      expect(svc.conseilsFiltresActifs, isTrue,
          reason: 'TÉMOIN : le bouton filtres est bien actif');
      expect(svc.conseilsFiltresHippodromes, <String>['PARIS-LONGCHAMP']);
      expect(svc.coursesConseilIA, isEmpty,
          reason: 'TÉMOIN : aucune course ne correspond à cet hippodrome');
      expect(svc.toutesCoursesConseilIA.length, 3,
          reason: 'TÉMOIN : trois courses IA existent réellement');

      // ── Rendu de la carte Journée Express ──────────────────────────
      final bool criteres = _provenanceCriteresRendue(tester);
      final bool scores = _provenanceScoresRendue(tester);
      final int? nbAnnonce = _nbCoursesAnnonce(tester);
      final List<String> textes = _textes(tester);
      final bool absenceAffichee = textes.any((String t) =>
          t.contains('Aucune course disponible') ||
          t.contains('Aucune course ne correspond') ||
          t.contains('Aucune correspondance'));

      debugPrint('[MESURE A01-1] rendu : provenanceCriteres=$criteres '
          'provenanceScores=$scores nbCoursesAnnonce=$nbAnnonce '
          'absenceAffichee=$absenceAffichee');

      expect(absenceAffichee, isTrue,
          reason: '★ filtres actifs + zéro correspondance : la carte doit '
              'afficher l\'ABSENCE de correspondance, pas une sélection '
              'générale (consigne §3.1 A01)');
      expect(nbAnnonce, isNull,
          reason: '★ aucune ligne de course ne doit être annoncée quand '
              'aucun résultat ne correspond aux critères actifs '
              '(annoncé=$nbAnnonce)');

      CoteTrackerService.instance.arreter();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
    }, maintenant: maintenant);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A01-2 — FILTRES INACTIFS (bouton OFF)
  //
  //  Le bouton OFF doit produire un tri réel des scores, décrit comme tel
  //  (« scores ») et surtout NON étiqueté comme un conseil validé.
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets(
      'A01-2 — filtres INACTIFS : la provenance affichée décrit le tri réel '
      'des scores, jamais un conseil issu des critères',
      (WidgetTester tester) async {
    final DateTime maintenant = DateTime.now();
    await _preparer(<String, Object>{
      'conseils_filtres_actifs': false,
    });

    await _avecReseau(() async {
      await _monterAccueil(tester);
      await DataRefreshService.instance.refresh();
      for (int i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }

      final AlertService svc = AlertService.instance;
      debugPrint('[MESURE A01-2] conseilsFiltresActifs=${svc.conseilsFiltresActifs} '
          'coursesConseilIA=${svc.coursesConseilIA.length} '
          'toutesCoursesConseilIA=${svc.toutesCoursesConseilIA.length}');

      expect(svc.conseilsFiltresActifs, isFalse,
          reason: 'TÉMOIN : le bouton filtres est bien désactivé');
      expect(svc.coursesConseilIA, isEmpty,
          reason: 'TÉMOIN : bouton OFF ⇒ liste filtrée vide');

      final bool criteres = _provenanceCriteresRendue(tester);
      final bool scores = _provenanceScoresRendue(tester);
      final int? nbAnnonce = _nbCoursesAnnonce(tester);

      debugPrint('[MESURE A01-2] rendu : provenanceCriteres=$criteres '
          'provenanceScores=$scores nbCoursesAnnonce=$nbAnnonce');

      expect(criteres, isFalse,
          reason: '★ filtres DÉSACTIVÉS : la carte ne doit jamais se '
              'présenter comme « Selon tes critères »');
      expect(scores, isTrue,
          reason: '★ filtres DÉSACTIVÉS : la provenance doit décrire le tri '
              'réel des scores');
      expect(nbAnnonce, isNotNull,
          reason: '★ les trois courses restent visibles (tri par scores) : '
              'la carte n\'est pas vide non plus');

      CoteTrackerService.instance.arreter();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
    }, maintenant: maintenant);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A01-3 — CONTRÔLE POSITIF : FILTRES ACTIFS AVEC CORRESPONDANCE
  //
  //  Ici le comportement attendu est déjà correct sur la base : la carte
  //  affiche « Selon tes critères » et seulement les courses admissibles.
  //  Ce témoin est VERT avant et après : il protège le cas positif.
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets(
      'A01-3 — filtres ACTIFS avec correspondance : « Selon tes critères » + '
      'uniquement les courses admissibles (contrôle positif)',
      (WidgetTester tester) async {
    final DateTime maintenant = DateTime.now();
    await _preparer(<String, Object>{
      'conseils_filtres_actifs': true,
      'conseils_filtres_hippodromes': <String>['DEAUVILLE'],
    });

    await _avecReseau(() async {
      await _monterAccueil(tester);
      await DataRefreshService.instance.refresh();
      for (int i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }

      final AlertService svc = AlertService.instance;
      debugPrint('[MESURE A01-3] coursesConseilIA=${svc.coursesConseilIA.length} '
          'lieux=${svc.coursesConseilIA.map((e) => e.reunion.lieu).toList()}');

      expect(svc.coursesConseilIA.length, 1,
          reason: 'TÉMOIN : un seul hippodrome correspond (DEAUVILLE)');
      expect(svc.coursesConseilIA.first.reunion.lieu, 'DEAUVILLE');

      final bool criteres = _provenanceCriteresRendue(tester);
      final int? nbAnnonce = _nbCoursesAnnonce(tester);
      debugPrint('[MESURE A01-3] rendu : provenanceCriteres=$criteres '
          'nbCoursesAnnonce=$nbAnnonce');

      expect(criteres, isTrue,
          reason: 'filtres actifs + correspondance : « Selon tes critères »');
      expect(nbAnnonce, 1,
          reason: '★ uniquement l\'élément admissible est affiché');

      CoteTrackerService.instance.arreter();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
    }, maintenant: maintenant);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A01-4 — BORNES DE LA FENÊTRE DE 30 MINUTES
  //
  //  La carte applique `heureDateTime.isAfter(now − 30 min)` : une course
  //  partie il y a 31 minutes doit être EXCLUE, une course partie il y a
  //  29 minutes doit être INCLUSE. On vérifie que le titre des courses
  //  rendues le confirme, dans la carte (le libellé de la ligne de course).
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets(
      'A01-4 — fenêtre de 30 min : la course partie il y a 31 min est exclue, '
      'celle partie il y a 29 min est incluse',
      (WidgetTester tester) async {
    final DateTime maintenant = DateTime.now();
    await _preparer(<String, Object>{'conseils_filtres_actifs': false});

    await _avecReseauBrut(() async {
      await _monterAccueil(tester);
      await DataRefreshService.instance.refresh();
      for (int i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }

      final List<String> textes = _textesJourneeExpress(tester);
      final bool horsFenetre = textes.any((String t) => t.contains('PRIX HORS FENETRE'));
      final bool dansFenetre = textes.any((String t) => t.contains('PRIX DANS FENETRE'));
      final int? nbAnnonce = _nbCoursesAnnonce(tester);

      debugPrint('[MESURE A01-4] horsFenetre=$horsFenetre '
          'dansFenetre=$dansFenetre nbCoursesAnnonce=$nbAnnonce');

      expect(horsFenetre, isFalse,
          reason: '★ la course partie il y a 31 min est HORS de la fenêtre de '
              '30 min : elle ne doit pas figurer dans la carte');
      expect(dansFenetre, isTrue,
          reason: '★ la course partie il y a 29 min est DANS la fenêtre : '
              'elle doit être affichée');
      expect(nbAnnonce, 2,
          reason: '★ exactement deux courses dans la fenêtre : la « DANS » et '
              'la « A VENIR »');

      CoteTrackerService.instance.arreter();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
    },
        programme: _corpsProgrammeBornes(maintenant),
        partants: _corpsPartants());
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A01-5 — UN CHEVAL SORTI DU CLASSEMENT NE DOIT PAS ÊTRE REPUBLIÉ
  //
  //  Le cheval n°7 est NON_PARTANT et premier par cote : `partantsParRangIA`
  //  doit l'exclure, et la ligne de course doit présenter l'autre cheval.
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets(
      'A01-5 — un cheval hors course (NON_PARTANT) n\'apparaît jamais comme '
      'cheval du top de la carte',
      (WidgetTester tester) async {
    final DateTime maintenant = DateTime.now();
    await _preparer(<String, Object>{
      'conseils_filtres_actifs': true,
      'conseils_filtres_hippodromes': <String>['DEAUVILLE'],
    });

    await _avecReseauBrut(() async {
      await _monterAccueil(tester);
      await DataRefreshService.instance.refresh();
      for (int i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }

      final List<String> textes = _textesJourneeExpress(tester);
      final bool chevalHorsCourse = textes.any((String t) => t.contains('CHEVAL_HORSE_COURSE'));
      final bool chevalActif = textes.any((String t) => t.contains('CHEVAL_ACTIF'));

      debugPrint('[MESURE A01-5] chevalHorsCourse=$chevalHorsCourse '
          'chevalActif=$chevalActif');

      expect(chevalHorsCourse, isFalse,
          reason: '★ un cheval NON_PARTANT ne doit jamais être republié comme '
              'cheval du top');
      expect(chevalActif, isTrue,
          reason: '★ le cheval actif est bien celui qui est présenté');

      CoteTrackerService.instance.arreter();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
    },
        programme: _corpsProgramme(maintenant),
        partants: _corpsPartantsAvecHorsCourse());
  });
}
