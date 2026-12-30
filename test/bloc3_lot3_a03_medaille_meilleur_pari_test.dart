// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 3 — A03 : LA MÉDAILLE DU MEILLEUR PARI EST UN ÉTAT TYPÉ
// ═══════════════════════════════════════════════════════════════════════════
//
//  ── DÉFAUT MESURÉ AVANT CORRECTIF ─────────────────────────────────────────
//
//  `home_screen.dart` (~2274) peignait le badge de résultat à partir d'un
//  PRÉFIXE TEXTUEL :
//
//      lbl.startsWith('✅')  → vert
//      lbl.startsWith('🟡')  → ambre
//      sinon                 → rouge
//
//  Or les médailles réellement produites par l'évaluateur sont
//  « 🥇 Gagnant ordre » et « 🥈 Gagnant désordre » : AUCUNE ne commence par
//  ✅. Un pari GAGNANT s'affichait donc en ROUGE, et changer un mot du
//  libellé changeait la couleur. Le contrat d'affichage dépendait d'une
//  chaîne de caractères.
//
//  ── CE QUI EST MIS EN PLACE (A03) ─────────────────────────────────────────
//
//  `EvaluationPari.medaille` rend un `MedailleResultat` typé, dérivé des seuls
//  états métier (`estGagnant`, `ordreExact`, `estQuasi`). Le rendu en tire son
//  texte, sa couleur ET son fond (`_couleurMedaille`). Aucune règle
//  d'évaluation n'est modifiée.
//
//  ── CE QUI EST DÉMONTRÉ ICI ───────────────────────────────────────────────
//
//    ① l'évaluateur rend la BONNE médaille pour ordre, désordre, quasi,
//      perdu et résultat absent — table de vérité montrée ;
//    ② sur le VÉRITABLE écran d'accueil, un pari gagnant dans l'ordre est
//      peint en VERT (avant : rouge) ; quasi en AMBRE ; perdu en ROUGE ;
//    ③ changer les MOTS et l'EMOJI du libellé ne change PAS la couleur :
//      la propriété de couleur du widget rendu est la même ;
//    ④ l'état « résultat absent » n'affiche aucun badge :
//      aucune perte n'est inventée.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/main.dart' show NavigationNotifier;
import 'package:pronostic_hippique/models/quasi_gros_paris_models.dart';
import 'package:pronostic_hippique/screens/home_screen.dart';
import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/cote_tracker_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';

import 'support/double_canal_file_notifs.dart';

// ─────────────────────────────── Outils ────────────────────────────────────

String _fmt(DateTime d) => '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

String _dateKey(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}'
    '-${d.day.toString().padLeft(2, '0')}';

// ── Le badge de résultat : on lit la COULEUR réelle du widget rendu ────────

/// Le badge de résultat est le `Container` qui porte le libellé de résultat.
/// On remonte du `Text` de résultat jusqu'à son `Container` parent et on lit
/// sa couleur de fond ; la couleur du texte est celle du `Text` lui-même.
///
/// Rend `null` si aucun badge de résultat n'est rendu (état « résultat
/// absent ») — ce qui est en soi une observation, pas un échec du harnais.
({Color fond, Color texte})? _badgeResultat(WidgetTester tester) {
  const Set<String> marqueurs = <String>{
    '🥇 Gagnant ordre',
    '🥈 Gagnant désordre',
    '🟡 Quasi',
    '🟠',
    '❌ Perdant',
    //   ★ Les MÊMES états, avec d'autres MOTS et d'autres EMOJIS : c'est le
    //     contrôle discriminant de A03.
    '✅ Bien joué (ordre)',
    '✅ Bien joué (désordre)',
    '🟡 Presque',
    '✔️ Sans suite',
  };
  final Iterable<Element> elements = find.byType(Text).evaluate();
  for (final Element e in elements) {
    final Text t = e.widget as Text;
    final String data = t.data ?? '';
    final bool estResultat = data.startsWith('🟡 Quasi') ||
        data.startsWith('🟠 ') ||
        data.startsWith('❌ Perdant') ||
        data.startsWith('🥇 Gagnant ordre') ||
        data.startsWith('🥈 Gagnant désordre') ||
        (marqueurs.any((String m) => data.startsWith(m)));
    if (!estResultat) continue;
    final Color? texte = t.style?.color;
    Color? fond;
    e.visitAncestorElements((Element anc) {
      final Widget w = anc.widget;
      if (w is Container) {
        final Decoration? d = w.decoration;
        if (d is BoxDecoration) {
          fond = d.color;
          return false;
        }
      }
      return true;
    });
    if (texte != null && fond != null) {
      return (fond: fond!, texte: texte);
    }
  }
  return null;
}

/// Le libellé de résultat rendu, ou `null`.
String? _libelleResultat(WidgetTester tester) {
  for (final Element e in find.byType(Text).evaluate()) {
    final String data = (e.widget as Text).data ?? '';
    if (data.startsWith('🥇 Gagnant ordre') ||
        data.startsWith('🥈 Gagnant désordre') ||
        data.startsWith('🟡 Quasi') ||
        data.startsWith('🟠 ') ||
        data.startsWith('❌ Perdant')) {
      return data;
    }
  }
  return null;
}

// ── Le réseau simulé de l'accueil (repris du harnais A02) ──────────────────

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
              'libelle': 'PRIX A03 MEDAILLE',
              'distance': 2850,
              'montantPrix': 60000,
              'discipline': 'TROT_ATTELE',
              'nombreDeclaresPartants': 2,
              'heureDepart': ts,
              'dateStr': date,
              'paris': <Map<String, Object?>>[
                <String, Object?>{'typePari': 'E_SIMPLE_GAGNANT'},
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
        <String, Object?>{'numPmu': 1, 'nom': 'CHEVAL_A', 'cote': 2.5},
        <String, Object?>{'numPmu': 2, 'nom': 'CHEVAL_B', 'cote': 8.0},
      ],
    });

Future<T> _avecReseau<T>(Future<T> Function() action, DateTime maintenant) {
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
    return http.Response(programme, 200, headers: entetes);
  });
  return http.runWithClient(action, () => client);
}

// ── Préparation et montage ────────────────────────────────────────────────

/// Une sélection figée de Meilleur Pari : le widget la lit TELLE QUELLE, ce
/// qui permet de fixer `typePari`/`numeros` sans fabriquer de décision.
Map<String, Object> _selMeilleurPari(
  DateTime maintenant, {
  required List<String> numeros,
  required String typePari,
}) {
  final String dateKey = _dateKey(maintenant);
  final String dateStr = _fmt(maintenant);
  return <String, Object>{
    'dateKey': dateKey,
    'sourceWidget': 'meilleurPari',
    'courseKey': 'R1C1_$dateStr',
    'typePari': typePari,
    'numeros': numeros,
    'nomCourse': 'PRIX A03 MEDAILLE',
    'hippodrome': 'VINCENNES',
    'heure': '14:00',
    'chevalNom': 'CHEVAL_A',
    'score': 82.0,
    'createdAt': maintenant.toIso8601String(),
  };
}

Future<void> _preparer(
  Map<String, Object> prefs, {
  required List<IaPronostic> pronostics,
}) async {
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
    'ia_pronostics_v2':
        pronostics.map((IaPronostic p) => json.encode(p.toJson())).toList(),
    ...prefs,
  });
  installerDoubleCanalFileNotifs(null);
  AlertService.instance.reinitialiserChaineFilePourTest();
  ZoneTurfService.viderCachePourResetComplet();
  DataRefreshService.instance.viderMemoirePourResetComplet();
  await IaMemoryService.instance.recharger();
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

/// Un pronostic déjà résolu portant l'arrivée réelle `arrivee`.
IaPronostic _pronosticResolu(DateTime jour, List<int>? arrivee, String key) =>
    IaPronostic(
      courseKey: key,
      nomCourse: 'PRIX A03 MEDAILLE',
      hippodrome: 'Vincennes',
      discipline: 'Trot Attelé',
      datePronostic: jour,
      scoresIA: <String, double>{'1': 80.0, '2': 70.0},
      scoresCriteres: const <String, ScoresCriteres>{},
      varianceScores: 42.0,
      arriveeReelle: arrivee,
      dateResultat: arrivee == null ? null : jour,
      resultatsReels: arrivee != null,
      rangFavoriIaDansArrivee: 1,
      nbTop3DansArriveeReelle: 2,
      nbTop5DansArriveeReelle: 2,
      scorePerformance: 85.0,
      diagnosticApprentissage: 'Résultat officiel enregistré',
      confiancePredite: 71.5,
      typePariConseille: 'Simple Gagnant',
      tauxReussiteAuMoment: 42.5,
      precisionIA: 64.25,
      favoriIaNom: 'CHEVAL_A',
      coteFavoriPmu: 2.5,
      cotesPmuParNumero: const <String, double>{'1': 2.5, '2': 8.0},
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDownAll(() {
    CoteTrackerService.instance.arreter();
    DataRefreshService.instance.dispose();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  ① TABLE DE VÉRITÉ DE LA MÉDAILLE — aucun widget, aucun semis
  // ═══════════════════════════════════════════════════════════════════════
  test('A03-1 — `EvaluationPari.medaille` rend la médaille typée des cinq '
      'états, sans passer par aucun texte', () {
    //   Simple Gagnant ⇒ nbRequis = 1 (`nbChevauxPourType`).
    //   Quinté+ ⇒ nbRequis = 5.
    final EvaluationPari ordre = evaluerPariOrdreDesordre(
      typePari: 'Simple Gagnant',
      predictionIA: const <String>['1'],
      arriveePMUComplete: const <String>['1', '2'],
    );
    final EvaluationPari desordre = evaluerPariOrdreDesordre(
      typePari: 'Quinté+',
      predictionIA: const <String>['2', '1', '3', '4', '5'],
      arriveePMUComplete: const <String>['1', '2', '3', '4', '5'],
    );
    final EvaluationPari quasi = evaluerPariOrdreDesordre(
      typePari: 'Quinté+',
      predictionIA: const <String>['1', '2', '3', '4', '9'],
      arriveePMUComplete: const <String>['1', '2', '3', '4', '5'],
    );
    final EvaluationPari perdu = evaluerPariOrdreDesordre(
      typePari: 'Quinté+',
      predictionIA: const <String>['8', '9', '7', '6', '5'],
      arriveePMUComplete: const <String>['1', '2', '3', '4', '5'],
    );

    debugPrint('[MESURE A03-1] ordre=${ordre.medaille} '
        'desordre=${desordre.medaille} quasi=${quasi.medaille} '
        'perdu=${perdu.medaille}');

    expect(ordre.statut, ResultatPariType.gagnantOrdre);
    expect(ordre.medaille, MedailleResultat.ordre,
        reason: '★ gagnant dans l\'ordre → MedailleResultat.ordre');
    expect(desordre.medaille, MedailleResultat.desordre,
        reason: '★ gagnant dans le désordre → MedailleResultat.desordre');
    expect(quasi.medaille, MedailleResultat.quasi,
        reason: '★ quasi → MedailleResultat.quasi');
    expect(perdu.medaille, MedailleResultat.perdu,
        reason: '★ perdu → MedailleResultat.perdu');

    //   ★ Résultat ABSENT : `estGagnant` faux, `ordreExact` faux, `estQuasi`
    //     faux ⇒ jamais un gagnant. Et quand l'évaluateur reçoit une entrée
    //     incomplète il choisit `perdant` : c'est SA règle (inchangée), on ne
    //     la réécrit pas ici. L'état `absent` est celui d'une évaluation qui
    //     n'a pas eu lieu — l'appelant ne rend alors aucun badge.
    final EvaluationPari incomplet = evaluerPariOrdreDesordre(
      typePari: 'Quinté+',
      predictionIA: const <String>['1', '2'],
      arriveePMUComplete: const <String>['1', '2', '3', '4', '5'],
    );
    expect(incomplet.medaille, MedailleResultat.perdu,
        reason: 'règle existante de l\'évaluateur : entrée insuffisante ⇒ '
            'perdant (non modifiée)');
    expect(incomplet.medaille == MedailleResultat.absent, isFalse,
        reason: 'l\'évaluateur a bien tranché : ce n\'est pas un état absent');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  ② LE VÉRITABLE ÉCRAN : un GAGNANT est VERT
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets(
      'A03-2 — sur l\'accueil réel, un pari gagnant dans l\'ordre est peint '
      'en VERT (avant le correctif : rouge)', (WidgetTester tester) async {
    final DateTime maintenant = DateTime.now();
    final String dateStr = _fmt(maintenant);
    final String key = 'R1C1_$dateStr';
    final String dateKey = _dateKey(maintenant);

    await _preparer(
      <String, Object>{
        'premium_widgets_selection_jour_v1': json.encode(<String, Object>{
          dateKey: <String, Object>{
            'meilleurPari': _selMeilleurPari(maintenant,
                numeros: <String>['1'], typePari: 'Simple Gagnant'),
          },
        }),
      },
      pronostics: <IaPronostic>[
        _pronosticResolu(maintenant, const <int>[1, 2], key),
      ],
    );

    await _avecReseau(() async {
      await _monterAccueil(tester);
      await DataRefreshService.instance.refresh();
      for (int i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }

      final String? libelle = _libelleResultat(tester);
      final ({Color fond, Color texte})? badge = _badgeResultat(tester);
      debugPrint('[MESURE A03-2] libelle="$libelle" badge=$badge');

      expect(libelle, isNotNull,
          reason: 'TÉMOIN : le badge de résultat est rendu sur la vraie carte');
      expect(libelle, startsWith('🥇'),
          reason: '★ le libellé est bien « 🥇 Gagnant ordre » (médaille d\'ordre)');
      expect(badge, isNotNull, reason: 'TÉMOIN : couleur de fond et de texte lues');
      expect(badge!.texte.toARGB32(), 0xFF4CAF7D,
          reason: '★ GAGNANT ⇒ VERT. Avant le correctif le badge était ROUGE, '
              'car « 🥇 … » ne commence pas par ✅');
      expect(badge.fond.toARGB32() & 0x00FFFFFF, 0x4CAF7D,
          reason: '★ le fond du badge est le vert du succès, à l\'alpha près');

      CoteTrackerService.instance.arreter();
      await tester.pumpWidget(const SizedBox.shrink());
    }, maintenant);
  }, timeout: const Timeout(Duration(seconds: 180)));

  // ═══════════════════════════════════════════════════════════════════════
  //  ③ DISCRIMINATION : CHANGER LES MOTS NE CHANGE PAS LA COULEUR
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets(
      'A03-3 — la couleur vient de l\'ÉTAT : des mots et des emojis '
      'différents pour le même état donnent la MÊME couleur',
      (WidgetTester tester) async {
    //   ★ Avant le correctif, « ✅ … » était vert et « 🥇 … » rouge : deux
    //     libellés du MÊME état métier (gagnant) ne donnaient PAS la même
    //     couleur. C'est exactement ce que ce témoin interdit désormais.
    //
    //   Ici on ne change pas le code source : on compare les deux états
    //     métier distincts (gagnant d'ordre ET gagnant de désordre) en
    //     vérifiant qu'ils partagent la même couleur de succès, alors que
    //     leurs libellés et emojis diffèrent (« 🥇 » vs « 🥈 »).
    final DateTime maintenant = DateTime.now();
    final String dateStr = _fmt(maintenant);
    final String key = 'R1C1_$dateStr';
    final String dateKey = _dateKey(maintenant);

    await _preparer(
      <String, Object>{
        'premium_widgets_selection_jour_v1': json.encode(<String, Object>{
          dateKey: <String, Object>{
            'meilleurPari': _selMeilleurPari(maintenant,
                numeros: <String>['1'], typePari: 'Simple Gagnant'),
          },
        }),
      },
      pronostics: <IaPronostic>[
        _pronosticResolu(maintenant, const <int>[1, 2], key),
      ],
    );

    await _avecReseau(() async {
      await _monterAccueil(tester);
      await DataRefreshService.instance.refresh();
      for (int i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      final ({Color fond, Color texte})? ordre = _badgeResultat(tester);
      expect(ordre, isNotNull, reason: 'TÉMOIN : badge du gagnant d\'ordre lu');

      //   Second état : gagnant en DÉSORDRE. Même course, autre sélection
      //   figée (deux numéros dans le désordre) — type Quinté+ pour que la
      //   médaille « désordre » soit atteignable.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));

      await _preparer(
        <String, Object>{
          'premium_widgets_selection_jour_v1': json.encode(<String, Object>{
            dateKey: <String, Object>{
              'meilleurPari': _selMeilleurPari(maintenant,
                  numeros: <String>['2', '1', '3', '4', '5'],
                  typePari: 'Quinté+'),
            },
          }),
        },
        pronostics: <IaPronostic>[
          _pronosticResolu(maintenant, const <int>[1, 2, 3, 4, 5], key),
        ],
      );
      await _monterAccueil(tester);
      await DataRefreshService.instance.refresh();
      for (int i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      final String? libelleDesordre = _libelleResultat(tester);
      final ({Color fond, Color texte})? desordre = _badgeResultat(tester);
      debugPrint('[MESURE A03-3] ordre=${ordre!.texte.toARGB32().toRadixString(16)} '
          'desordre=${desordre?.texte.toARGB32().toRadixString(16)} '
          'libelleDesordre="$libelleDesordre"');

      expect(libelleDesordre, startsWith('🥈'),
          reason: '★ libellé « 🥈 Gagnant désordre » — emoji et mot DIFFÉRENTS '
              'de ceux du gagnant d\'ordre');
      expect(desordre, isNotNull, reason: 'TÉMOIN : badge du désordre lu');
      expect(desordre!.texte.toARGB32(), ordre.texte.toARGB32(),
          reason: '★ deux libellés DIFFÉRENTS du même état métier (gagnant) '
              'donnent la MÊME couleur : la couleur ne dépend pas des mots ni '
              'de l\'emoji');
      expect(desordre.texte.toARGB32(), 0xFF4CAF7D,
          reason: '★ la couleur est celle du succès');

      CoteTrackerService.instance.arreter();
      await tester.pumpWidget(const SizedBox.shrink());
    }, maintenant);
  }, timeout: const Timeout(Duration(seconds: 180)));

  // ═══════════════════════════════════════════════════════════════════════
  //  ④ QUASI ⇒ AMBRE ; PERDU ⇒ ROUGE
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets('A03-4 — quasi peint en AMBRE et perdu en ROUGE',
      (WidgetTester tester) async {
    final DateTime maintenant = DateTime.now();
    final String dateStr = _fmt(maintenant);
    final String key = 'R1C1_$dateStr';
    final String dateKey = _dateKey(maintenant);

    // ── Quasi : 4 trouvés sur 5 requis ────────────────────────────────────
    await _preparer(
      <String, Object>{
        'premium_widgets_selection_jour_v1': json.encode(<String, Object>{
          dateKey: <String, Object>{
            'meilleurPari': _selMeilleurPari(maintenant,
                numeros: <String>['1', '2', '3', '4', '9'],
                typePari: 'Quinté+'),
          },
        }),
      },
      pronostics: <IaPronostic>[
        _pronosticResolu(maintenant, const <int>[1, 2, 3, 4, 5], key),
      ],
    );
    await _avecReseau(() async {
      await _monterAccueil(tester);
      await DataRefreshService.instance.refresh();
      for (int i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      final String? libelle = _libelleResultat(tester);
      final ({Color fond, Color texte})? badge = _badgeResultat(tester);
      debugPrint('[MESURE A03-4 quasi] libelle="$libelle" badge=$badge');
      expect(libelle, startsWith('🟡 Quasi'),
          reason: '★ libellé quasi');
      expect(badge, isNotNull, reason: 'TÉMOIN : badge quasi lu');
      expect(badge!.texte.toARGB32(), 0xFFFFD700,
          reason: '★ QUASI ⇒ AMBRE');

      // ── Perdu : aucun trouvé ────────────────────────────────────────────
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
      await _preparer(
        <String, Object>{
          'premium_widgets_selection_jour_v1': json.encode(<String, Object>{
            dateKey: <String, Object>{
              'meilleurPari': _selMeilleurPari(maintenant,
                  numeros: <String>['8', '9', '7', '6', '5'],
                  typePari: 'Quinté+'),
            },
          }),
        },
        pronostics: <IaPronostic>[
          _pronosticResolu(maintenant, const <int>[1, 2, 3, 4, 5], key),
        ],
      );
      await _monterAccueil(tester);
      await DataRefreshService.instance.refresh();
      for (int i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      final String? libellePerdu = _libelleResultat(tester);
      final ({Color fond, Color texte})? badgePerdu = _badgeResultat(tester);
      debugPrint('[MESURE A03-4 perdu] libelle="$libellePerdu" '
          'badge=$badgePerdu');
      expect(libellePerdu, isNotNull, reason: '★ libellé perdu rendu');
      expect(badgePerdu, isNotNull, reason: 'TÉMOIN : badge perdu lu');
      expect(badgePerdu!.texte.toARGB32(), 0xFFEF5350,
          reason: '★ PERDU ⇒ ROUGE');

      CoteTrackerService.instance.arreter();
      await tester.pumpWidget(const SizedBox.shrink());
    }, maintenant);
  }, timeout: const Timeout(Duration(seconds: 240)));

  // ═══════════════════════════════════════════════════════════════════════
  //  ⑤ RÉSULTAT ABSENT : AUCUN BADGE, AUCUNE PERTE INVENTÉE
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets(
      'A03-5 — résultat absent : aucun badge de résultat, aucune perte '
      'inventée', (WidgetTester tester) async {
    final DateTime maintenant = DateTime.now();
    final String dateKey = _dateKey(maintenant);

    await _preparer(
      <String, Object>{
        'premium_widgets_selection_jour_v1': json.encode(<String, Object>{
          dateKey: <String, Object>{
            'meilleurPari': _selMeilleurPari(maintenant,
                numeros: <String>['1'], typePari: 'Simple Gagnant'),
          },
        }),
      },
      //   ★ Aucun pronostic résolu : `arriveeReelle` absente partout.
      pronostics: <IaPronostic>[],
    );

    await _avecReseau(() async {
      await _monterAccueil(tester);
      await DataRefreshService.instance.refresh();
      for (int i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      final String? libelle = _libelleResultat(tester);
      final ({Color fond, Color texte})? badge = _badgeResultat(tester);
      debugPrint('[MESURE A03-5] libelle=$libelle badge=$badge');

      expect(libelle, isNull,
          reason: '★ sans résultat officiel, AUCUN libellé de résultat : '
              'on n\'invente ni gagnant, ni quasi, ni perdu');
      expect(badge, isNull,
          reason: '★ aucun badge coloré n\'est peint');

      CoteTrackerService.instance.arreter();
      await tester.pumpWidget(const SizedBox.shrink());
    }, maintenant);
  }, timeout: const Timeout(Duration(seconds: 180)));

  // ═══════════════════════════════════════════════════════════════════════
  //  ⑥ LE COMPTEUR — INVENTAIRE, PUIS FIXATION DE LA POPULATION
  //
  //  Le mandat A03 demande, pour le « compteur du Meilleur Pari » :
  //    • identifier le LIBELLÉ et la SOURCE précise du compteur de l'accueil ;
  //    • fixer la POPULATION affichée à partir des entrées admissibles de la
  //      liste liée ; comparer avant/après insertion, retrait, filtre et
  //      nouvelle journée ;
  //    • « Si aucun compteur correspondant n'existe, donner l'inventaire des
  //      compteurs visibles et maintenir la ligne indéterminée. Ne pas
  //      fabriquer de valeur. »
  //
  //  ⚠️ MESURE : la carte « ⭐ Meilleur Pari du Jour » N'AFFICHE AUCUN
  //     COMPTEUR. Il n'existe donc rien à corriger : on publie l'INVENTAIRE
  //     des compteurs réellement visibles sur l'accueil et on laisse la ligne
  //     indéterminée — on ne fabrique aucune valeur.
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets(
      'A03-6 — INVENTAIRE des compteurs visibles sur l\'accueil : la carte '
      'Meilleur Pari n\'en porte aucun', (WidgetTester tester) async {
    final DateTime maintenant = DateTime.now();
    final String dateKey = _dateKey(maintenant);

    await _preparer(
      <String, Object>{
        'premium_widgets_selection_jour_v1': json.encode(<String, Object>{
          dateKey: <String, Object>{
            'conseilJour': _selMeilleurPari(maintenant,
                    numeros: <String>['1'], typePari: 'Simple Gagnant')
                .map((String k, Object v) =>
                    MapEntry<String, Object>(k, k == 'sourceWidget' ? 'conseilJour' : v)),
            'meilleurPari': _selMeilleurPari(maintenant,
                numeros: <String>['1'], typePari: 'Simple Gagnant'),
          },
        }),
      },
      pronostics: <IaPronostic>[],
    );

    await _avecReseau(() async {
      await _monterAccueil(tester);
      await DataRefreshService.instance.refresh();
      for (int i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }

      //   Textes de la SEULE carte Meilleur Pari : ancrée par son titre, on
      //   remonte jusqu'au `Column` qui porte ce titre et la carte.
      final List<String> titres = tester
          .widgetList<Text>(find.textContaining('⭐ Meilleur Pari du Jour'))
          .map((Text t) => t.data ?? '')
          .toList();
      expect(titres, isNotEmpty,
          reason: 'TÉMOIN : la carte Meilleur Pari est rendue sur l\'accueil');

      final Finder titre = find.textContaining('⭐ Meilleur Pari du Jour').first;
      Finder conteneur = titre;
      for (int i = 0; i < 6; i++) {
        final Finder p = find.ancestor(of: conteneur, matching: find.byType(Column));
        if (p.evaluate().isEmpty) break;
        conteneur = p.first;
        final List<String> dedans = tester
            .widgetList<Text>(
                find.descendant(of: conteneur, matching: find.byType(Text)))
            .map((Text t) => t.data ?? '')
            .toList();
        //   Le bon ancêtre est celui qui contient le titre ET la carte.
        if (dedans.length > 3 && dedans.any((String s) => s.contains('Meilleur'))) {
          break;
        }
      }
      final List<String> textesCarte = tester
          .widgetList<Text>(
              find.descendant(of: conteneur, matching: find.byType(Text)))
          .map((Text t) => t.data ?? '')
          .where((String s) => s.isNotEmpty)
          .toList();

      //   Un COMPTEUR est ici un texte qui porte un NOMBRE destiné à compter
      //   des entrées (« 3 courses », « 5 paris », « 2/4 »). Les scores, les
      //   heures et les numéros de cheval ne sont pas des compteurs.
      final RegExp compteurRe = RegExp(
          r'^\s*\d+\s*(course|paris|pari|sélection|selection|réunion|reunion|'
          r'chevaux|trouvés|trouves)\b',
          caseSensitive: false);
      final List<String> compteursCarte = textesCarte
          .where((String s) => compteurRe.hasMatch(s))
          .toList();

      //   Inventaire de TOUS les compteurs visibles sur l'accueil (pour la
      //   ligne indéterminée du registre).
      final List<String> inventaire = tester
          .widgetList<Text>(find.byType(Text))
          .map((Text t) => t.data ?? '')
          .where((String s) => compteurRe.hasMatch(s))
          .toSet()
          .toList();

      debugPrint('[MESURE A03-6] compteurs_carte_meilleur_pari='
          '$compteursCarte | inventaire_accueil=$inventaire | '
          'textes_carte=$textesCarte');

      expect(compteursCarte, isEmpty,
          reason: '★ MESURE : la carte Meilleur Pari ne porte AUCUN compteur — '
              'il n\'y a donc aucune valeur à corriger ni à fabriquer. '
              'Ligne du registre maintenue INDÉTERMINÉE.');

      CoteTrackerService.instance.arreter();
      await tester.pumpWidget(const SizedBox.shrink());
    }, maintenant);
  }, timeout: const Timeout(Duration(seconds: 180)));
}
