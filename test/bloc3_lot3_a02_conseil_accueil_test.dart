// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 3 — §3.1 A02 : « CONSEIL DE L'ACCUEIL »
//
//  DEUX CONSTATS À MESURER, SUR LE VRAI ÉCRAN MONTÉ :
//
//  ① `_conseilIA` (home_screen.dart ~218) sélectionne la course par sa propre
//     formule (seuil 85, bonus de dotation, bonus d'heure, Quinté+ d'abord,
//     repli sans seuil). La consigne (§3.1 A02) exige : « établir séparément
//     quelle règle sélectionne une course et quelle règle détermine le type
//     de pari » et « utiliser la décision commune quand elle existe ».
//     QUESTION MESURÉE ICI : le type de pari affichée sur la carte du Conseil
//     est-il celui de `deciderOuLire` (autorité unique), ou celui d'une autre
//     cascade ?
//
//  ② `_buildConseilIA` (~1510) lit la course FIGÉE (`_selectionsFigees`)
//     mais prend le `top3` du calcul DYNAMIQUE (`conseil.top3`). Deux
//     sélections divergentes sur la même carte produisent donc un en-tête
//     d'une course et un classement d'une AUTRE — ou de la même course avec
//     des chevaux différents.
//
//  ⚠️ FICHIER DE TEST UNIQUEMENT. Réseau substitué par `http.runWithClient`
//     + `MockClient`. Chemin de production traversé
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
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/screens/home_screen.dart';
import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/cote_tracker_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/decision_persistee_course.dart'
    show deciderOuLire;
import 'package:pronostic_hippique/services/zone_turf_service.dart';
import 'package:pronostic_hippique/screens/course_detail_screen.dart';


import 'support/double_canal_file_notifs.dart';

// ─────────────────────────────── Réseau simulé ─────────────────────────────

String _fmt(DateTime d) => '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

/// DEUX réunions, DEUX courses, chevaux DISTINCTS — pour le scénario de
/// divergence A02-3 (course figée A = R1C1 / chevaux 1,2 ; dynamique B = R2C1
/// / chevaux 9,8).
String _corpsProgrammeDeuxReunions(DateTime maintenant) {
  final int ts = maintenant.add(const Duration(hours: 2)).millisecondsSinceEpoch;
  final String date = _fmt(maintenant);

  Map<String, Object?> uneCourse(
          int numOrdre, String libelle, int distance, String typePari) =>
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
          <String, Object?>{'typePari': typePari}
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
            uneCourse(1, 'PRIX A02 FIGEE', 2850, 'E_SIMPLE_GAGNANT'),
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
            uneCourse(1, 'PRIX A02 DYNAMIQUE', 2100, 'E_QUINTE_PLUS'),
          ],
        },
      ],
    },
  });
}


/// UNE seule course, Quinté+, avec deux partants — la carte Conseil IA la
/// retiendra donc quel que soit le chemin (seuil 85 non atteint → repli).
String _corpsProgramme(DateTime maintenant) {
  final int ts = maintenant.add(const Duration(hours: 2)).millisecondsSinceEpoch;
  final String date = _fmt(maintenant);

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
            <String, Object?>{
              'numOrdre': 1,
              'libelle': 'PRIX CONSEIL A02',
              'distance': 2850,
              'montantPrix': 60000,
              'discipline': 'TROT_ATTELE',
              'nombreDeclaresPartants': 2,
              'heureDepart': ts,
              'dateStr': date,
              'paris': <Map<String, Object?>>[
                <String, Object?>{'typePari': 'E_SIMPLE_GAGNANT'}
              ],
            },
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

/// Même programme, mais le cheval n°7 est devenu NON_PARTANT (retrait tardif).
String _corpsPartantsRetrait() => jsonEncode(<String, Object?>{
      'participants': <Map<String, Object?>>[
        <String, Object?>{
          'numPmu': 7,
          'nom': 'CHEVAL_A',
          'cote': 2.5,
          'statut': 'NON_PARTANT',
        },
        <String, Object?>{'numPmu': 3, 'nom': 'CHEVAL_B', 'cote': 8.0},
      ],
    });

/// Partants DISTINCTS par course (§1.2 : « différencier les réponses par date
/// et réunion »). Clés : `'R1C1'`, `'R2C1'` … extraites du chemin d'URL
/// `/programme/<date>/R<n>/C<m>/participants`.
String _partantsCourse(List<(int, String)> chevaux) =>
    jsonEncode(<String, Object?>{
      'participants': <Map<String, Object?>>[
        for (int i = 0; i < chevaux.length; i++)
          <String, Object?>{
            'numPmu': chevaux[i].$1,
            'nom': chevaux[i].$2,
            'cote': 2.0 + i * 3.0,
          },
      ],
    });

Future<T> _avecReseau<T>(
  Future<T> Function() action, {
  required DateTime maintenant,
  String? partantsCorps,
  String? programmeCorps,
  Map<String, String>? partantsParCourse,
}) {
  final String programme = programmeCorps ?? _corpsProgramme(maintenant);
  final String partants = partantsCorps ?? _corpsPartants();
  final List<String> urlsVues = <String>[];
  final RegExp courseRe = RegExp(r'/R0?(\d+)/C0?(\d+)(?:/participants)?$');
  final MockClient client = MockClient((http.Request request) async {
    const Map<String, String> entetes = <String, String>{
      'content-type': 'application/json'
    };
    final String p = request.url.path;
    urlsVues.add(p);

    // §1.2 : une URL imprévue fait ÉCHOUER le test.
    final bool estRapports = p.contains('rapports-definitifs');
    final bool estParticipants = p.contains('participants');
    final bool estProgramme = p.contains('/programme/');
    if (!estRapports && !estParticipants && !estProgramme) {
      fail('URL IMPRÉVUE rencontrée par le réseau simulé : $p');
    }

    if (estRapports) {
      return http.Response('[]', 200, headers: entetes);
    }
    if (estParticipants) {
      if (partantsParCourse != null) {
        final RegExpMatch? m = courseRe.firstMatch(p);
        if (m == null) {
          fail('URL participants sans course identifiable : $p');
        }
        final String cle = 'R${m.group(1)}C${m.group(2)}';
        final String? corps = partantsParCourse[cle];
        if (corps == null) {
          fail('Aucun corps prévu pour la course $cle (URL $p)');
        }
        return http.Response(corps, 200, headers: entetes);
      }
      return http.Response(partants, 200, headers: entetes);
    }
    return http.Response(programme, 200, headers: entetes);
  });
  return http.runWithClient(action, () => client).whenComplete(() {
    debugPrint('[URLS A02] ${urlsVues.toSet().toList()}');
  });
}

// ─────────────────────────────── Outils ────────────────────────────────────



/// Textes de la carte « Conseil IA du Jour » uniquement.
/// Ancrage : le badge `🧠 SÉLECTION IA` (unique dans home_screen.dart:1693),
/// remonté jusqu'à son ancêtre `Container` de carte portant le dégradé
/// `0xFF1A1A3A → 0xFF0D1B2A`.
List<String> _textesConseilIA(WidgetTester tester) {
  final Finder badge = find.text('🧠 SÉLECTION IA');
  if (badge.evaluate().isEmpty) return <String>[];
  Finder carte = badge;
  for (int i = 0; i < 14; i++) {
    final Finder parent = find.ancestor(of: carte, matching: find.byType(Container));
    if (parent.evaluate().isEmpty) break;
    final Widget w = tester.widget(parent.first);
    if (w is Container && w.decoration is BoxDecoration) {
      final BoxDecoration d = w.decoration! as BoxDecoration;
      final Gradient? g = d.gradient;
      if (g is LinearGradient &&
          g.colors.length == 2 &&
          g.colors[0].toARGB32() == 0xFF1A1A3A &&
          g.colors[1].toARGB32() == 0xFF0D1B2A) {
        carte = parent.first;
        break;
      }
    }
    carte = parent.first;
  }
  return tester
      .widgetList<Text>(
          find.descendant(of: carte, matching: find.byType(Text)))
      .map((Text t) => t.data ?? '')
      .where((String s) => s.isNotEmpty)
      .toList();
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
  //  A02-1 — L'ACCUEIL RESPECTE L'ABSTENTION DE L'AUTORITÉ COMMUNE
  //
  //  La consigne (§3.1 A02) exige de « comparer au type de pari transporté
  //  par deciderOuLire » et de « respecter l'abstention ».
  //  MESURE : pour cette course, l'autorité commune rend « À surveiller »
  //  (= abstention). La carte du Conseil IA ne doit alors présenter AUCUN
  //  type de pari : une abstention ne se transforme pas en pari conseillé.
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets(
      'A02-1 — quand l\'autorité commune s\'abstient (« À surveiller »), la '
      'carte Conseil IA n\'affiche aucun type de pari',
      (WidgetTester tester) async {
    final DateTime maintenant = DateTime.now();
    await _preparer(<String, Object>{});

    await _avecReseau(() async {
      await _monterAccueil(tester);
      await DataRefreshService.instance.refresh();
      for (int i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }

      final List<String> textes = _textesConseilIA(tester);
      expect(textes, isNotEmpty,
          reason: 'TÉMOIN : la carte Conseil IA est bien rendue');

      final ZtReunion reunion = DataRefreshService.instance.reunions.first;
      final ZtCourse course = reunion.courses.first;

      final String typePariAutorite =
          deciderOuLire(course: course).recommandation.typePari;

      const List<String> libellesPari = <String>[
        'Simple Gagnant', 'Simple Placé', 'Couplé Gagnant', 'Couplé Placé',
        'Tiercé', 'Quarté+', 'Quinté+', 'Gagnant+Placé',
      ];
      final List<String> pariAffiches = textes
          .where((String t) => libellesPari.any((String l) => t.contains(l)))
          .toList();

      debugPrint('[MESURE A02-1] typePariAutorite="$typePariAutorite" '
          'pariAffiches=$pariAffiches');

      expect(typePariAutorite, 'À surveiller',
          reason: 'TÉMOIN : l\'autorité commune s\'abstient pour cette course');
      expect(pariAffiches, isEmpty,
          reason: '★ l\'abstention doit être respectée : la carte ne doit '
              'afficher aucun type de pari (affichés=$pariAffiches)');

      CoteTrackerService.instance.arreter();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
    }, maintenant: maintenant);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A02-2 — RETRAIT TARDIF : UN CHEVAL SORTI NE DOIT PAS ÊTRE REPUBLIÉ
  //
  //  La sélection figée du jour porte les numéros [7, 3] (cheval n°7 en tête).
  //  Le cheval n°7 est ensuite déclaré NON_PARTANT (retrait tardif).
  //  La consigne : « Une recommandation actuelle ne doit pas republier un
  //  cheval sorti sous prétexte d'une capture antérieure. »
  //  La carte doit cesser de présenter le n°7 comme un partant classé.
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets(
      'A02-2 — retrait tardif : la carte Conseil IA ne republie pas comme '
      'partant classé le cheval sorti figurant dans la sélection figée',
      (WidgetTester tester) async {
    final DateTime maintenant = DateTime.now();
    final String dateKey =
        '${maintenant.year}-${maintenant.month.toString().padLeft(2, '0')}-${maintenant.day.toString().padLeft(2, '0')}';
    final String dateStr = _fmt(maintenant);

    await _preparer(<String, Object>{
      'premium_widgets_selection_jour_v1': json.encode(<String, Object>{
        dateKey: <String, Object>{
          'conseilJour': <String, Object>{
            'dateKey': dateKey,
            'sourceWidget': 'conseilJour',
            'courseKey': 'R1C1_$dateStr',
            'typePari': 'Simple Gagnant',
            'numeros': <String>['7', '3'],
            'nomCourse': 'PRIX CONSEIL A02',
            'hippodrome': 'VINCENNES',
            'heure': '14:00',
            'chevalNom': 'CHEVAL_A',
            'score': 71.0,
            'createdAt': maintenant.toIso8601String(),
          },
        },
      }),
    });

    await _avecReseau(() async {
      await _monterAccueil(tester);
      await DataRefreshService.instance.refresh();
      for (int i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }

      final List<String> textes = _textesConseilIA(tester);
      expect(textes, isNotEmpty,
          reason: 'TÉMOIN : la carte Conseil IA est bien rendue');

      final ZtReunion reunion = DataRefreshService.instance.reunions.first;
      final ZtCourse course = reunion.courses.first;
      final List<ZtPartant> actifs = course.partantsParRangIA;

      // ① Le producteur a bien travaillé : le NON_PARTANT est écarté dès le
      //    parsing (`zone_turf_service.dart` — filtre `== 'NON_PARTANT' ⇒
      //    continue`), donc il n'est ni dans `partants` ni dans le classement.
      final bool septDansOfficiels =
          course.partants.any((ZtPartant p) => p.numero == '7');
      final bool septActif =
          actifs.any((ZtPartant p) => p.numero == '7');
      final bool troisActif =
          actifs.any((ZtPartant p) => p.numero == '3');

      debugPrint('[MESURE A02-2] septDansOfficiels=$septDansOfficiels '
          'septActif=$septActif troisActif=$troisActif '
          'textes=$textes');

      expect(septDansOfficiels, isFalse,
          reason: 'TÉMOIN : le NON_PARTANT est écarté par le parser');
      expect(septActif, isFalse,
          reason: 'TÉMOIN : partantsParRangIA exclut bien le n°7');
      expect(troisActif, isTrue,
          reason: 'TÉMOIN : le n°3 reste actif');

      // ② La carte ne doit pas présenter le cheval sorti comme classé.
      expect(textes.contains('CHEVAL_A'), isFalse,
          reason: '★ la carte ne doit pas republier le cheval sorti '
              '(CHEVAL_A / n°7) comme partant classé');

      CoteTrackerService.instance.arreter();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
    }, maintenant: maintenant, partantsCorps: _corpsPartantsRetrait());
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A02-3 — DIVERGENCE : COURSE FIGÉE « A » ≠ COURSE DYNAMIQUE « B »
  //
  //  La sélection figée `conseilJour` désigne la R1C1 (PRIX A02 FIGEE,
  //  VINCENNES, chevaux 1/2). Le calcul dynamique `_conseilIA` désigne une
  //  AUTRE course (R2C1, PRIX A02 DYNAMIQUE, DEAUVILLE, chevaux 9/8).
  //  Consigne §3.1 A02 : établir que « le titre, la réunion, le classement
  //  affiché et la navigation concernent tous la même course ».
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets(
      'A02-3 — course figée A ≠ course dynamique B : titre, réunion, '
      'classement et navigation doivent concerner la MÊME course',
      (WidgetTester tester) async {
    final DateTime maintenant = DateTime.now();
    final String dateKey =
        '${maintenant.year}-${maintenant.month.toString().padLeft(2, '0')}-${maintenant.day.toString().padLeft(2, '0')}';
    final String dateStr = _fmt(maintenant);

    await _preparer(<String, Object>{
      'premium_widgets_selection_jour_v1': json.encode(<String, Object>{
        dateKey: <String, Object>{
          'conseilJour': <String, Object>{
            'dateKey': dateKey,
            'sourceWidget': 'conseilJour',
            'courseKey': 'R1C1_$dateStr',
            'typePari': 'Simple Gagnant',
            'numeros': <String>['1', '2'],
            'nomCourse': 'PRIX A02 FIGEE',
            'hippodrome': 'VINCENNES',
            'heure': '14:00',
            'chevalNom': 'CHEVAL_FIGE_1',
            'score': 71.0,
            'createdAt': maintenant.toIso8601String(),
          },
        },
      }),
    });

    await _avecReseau(() async {
      await _monterAccueil(tester);
      await DataRefreshService.instance.refresh();
      for (int i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }

      final List<String> textes = _textesConseilIA(tester);
      expect(textes, isNotEmpty,
          reason: 'TÉMOIN : la carte Conseil IA est rendue');

      // Qui est la course dynamique ?
      final List<ZtReunion> reunions = DataRefreshService.instance.reunions;
      debugPrint('[MESURE A02-3] reunions=${reunions.map((r) => '${r.code}/${r.lieu}').toList()}');
      final ZtReunion r1 = reunions.firstWhere((r) => r.code == 'R1');
      final ZtReunion r2 = reunions.firstWhere((r) => r.code == 'R2');
      final ZtCourse c1 = r1.courses.first;
      final ZtCourse c2 = r2.courses.first;
      debugPrint('[MESURE A02-3] R1C1="${c1.nom}" chevaux=${c1.partantsParRangIA.map((p) => p.numero).toList()} '
          'R2C1="${c2.nom}" chevaux=${c2.partantsParRangIA.map((p) => p.numero).toList()}');

      // ── ① Le titre affiché est celui de la course FIGÉE A (R1C1) ─────
      final bool titreFige = textes.contains('PRIX A02 FIGEE');
      final bool titreDyn = textes.contains('PRIX A02 DYNAMIQUE');
      // ── ② Le lieu affiché est celui de la réunion de la course FIGÉE ─
      final bool lieuFige = textes.any((t) => t.contains('VINCENNES'));
      final bool lieuDyn = textes.any((t) => t.contains('DEAUVILLE'));

      // ── ③ Le classement affiché doit être celui de la course FIGÉE ───
      //    Les chevaux de la R1C1 sont 1 et 2 ; ceux de la R2C1 sont 9 et 8.
      final bool classeAvecChevauxFiges =
          textes.contains('CHEVAL_FIGE_1') || textes.contains('CHEVAL_FIGE_2');
      final bool classeAvecChevauxDyn =
          textes.contains('CHEVAL_DYN_9') || textes.contains('CHEVAL_DYN_8');

      debugPrint('[MESURE A02-3] titreFige=$titreFige titreDyn=$titreDyn '
          'lieuFige=$lieuFige lieuDyn=$lieuDyn '
          'classeAvecChevauxFiges=$classeAvecChevauxFiges '
          'classeAvecChevauxDyn=$classeAvecChevauxDyn');

      expect(titreFige, isTrue,
          reason: '★ le titre doit être celui de la course FIGÉE A');
      expect(titreDyn, isFalse,
          reason: '★ le titre de la course dynamique B ne doit pas apparaître '
              'dans la carte du Conseil');
      expect(lieuFige, isTrue,
          reason: '★ la réunion affichée doit être celle de la course FIGÉE A');
      expect(lieuDyn, isFalse,
          reason: '★ la réunion de la course dynamique B ne doit pas '
              'apparaître dans la carte du Conseil');
      expect(classeAvecChevauxFiges, isTrue,
          reason: '★ le CLASSEMENT affiché doit être celui des chevaux de la '
              'course FIGÉE A (CHEVAL_FIGE_1 / CHEVAL_FIGE_2)');
      expect(classeAvecChevauxDyn, isFalse,
          reason: '★ AUCUN cheval de la course dynamique B ne doit apparaître '
              'dans le classement de la carte (CHEVAL_DYN_9 / CHEVAL_DYN_8)');

      // ── ④ La navigation doit ouvrir la MÊME course (R1C1) ────────────
      final Finder bouton = find.text("Voir l'analyse complète");
      expect(bouton, findsOneWidget,
          reason: 'TÉMOIN : le bouton d\'analyse est présent');
      await tester.tap(bouton, warnIfMissed: false);
      for (int i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }

      expect(find.byType(CourseDetailScreen), findsOneWidget,
          reason: '★ le toucher pousse l\'écran de la course');
      final CourseDetailScreen ecran =
          tester.widget<CourseDetailScreen>(find.byType(CourseDetailScreen));
      debugPrint('[MESURE A02-3] navigation → reunion=${ecran.reunion.code} '
          'lieu=${ecran.reunion.lieu} course="${ecran.course.nom}" '
          'chevaux=${ecran.course.partantsParRangIA.map((p) => p.numero).toList()}');

      expect(ecran.reunion.code, 'R1',
          reason: '★ la navigation doit ouvrir la réunion de la course FIGÉE A');
      expect(ecran.course.nom, 'PRIX A02 FIGEE',
          reason: '★ la navigation doit ouvrir la course FIGÉE A');
      expect(ecran.course.partantsParRangIA.map((p) => p.numero).toList(),
          <String>['1', '2'],
          reason: '★ les chevaux de la course ouverte sont ceux de A');

      CoteTrackerService.instance.arreter();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
    },
        maintenant: maintenant,
        programmeCorps: _corpsProgrammeDeuxReunions(maintenant),
        partantsParCourse: <String, String>{
          // §1.2 — réponses DIFFÉRENCIÉES par réunion : les deux courses
          // n'ont AUCUN cheval en commun.
          'R1C1': _partantsCourse(<(int, String)>[
            (1, 'CHEVAL_FIGE_1'),
            (2, 'CHEVAL_FIGE_2'),
          ]),
          'R2C1': _partantsCourse(<(int, String)>[
            (9, 'CHEVAL_DYN_9'),
            (8, 'CHEVAL_DYN_8'),
          ]),
        });
  });

}
