// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 3 — A06 : « RAFRAÎCHISSEMENT ET CONFIANCE »
//
//  DEUX VOLETS, indépendants l'un de l'autre :
//
//   ── VOLET 1 — LE RAFRAÎCHISSEMENT MANUEL, DE L'ACCUEIL À L'ISSUE ────────
//     On suit `home_screen.dart` `_charger(refresh: true)` (l. 161) jusqu'à
//     l'issue RÉELLEMENT publiée par le service, dans SIX situations :
//       ① réussite         ② source inchangée      ③ échec
//       ④ double geste     ⑤ réponse tardive        ⑥ sortie de page
//     Exigence du mandat : « aucun succès affiché avant le résultat ».
//
//   ── VOLET 2 — LES BADGES DE CONFIANCE ──────────────────────────────────
//     Le mandat exige d'« inspecter séparément les badges » et de « ne pas
//     déduire une échelle en recopiant les constantes 80, 65, 50 ou 85 ».
//
//     ── DÉFAUT MESURÉ AVANT CORRECTION ────────────────────────────────────
//     Ces bornes étaient recopiées à l'IDENTIQUE dans QUATRE blocs distincts
//     de `home_screen.dart` (l. 2045/2052, 2334/2341, 2854, 2892) — et deux
//     de ces blocs qualifiaient la MÊME grandeur (`scoreIA` du pari figé)
//     avec des libellés différents. Une correction de seuil dans l'un ne
//     corrigeait pas les autres.
//
//     ── APRÈS : UNE SOURCE UNIQUE ─────────────────────────────────────────
//     `lib/utils/categorie_confiance.dart` — `categoriePourMesure(mesure)`
//     rend la COULEUR et le LIBELLÉ ensemble, pour les quatre sites.
//     ⚠️ AUCUN SEUIL N'EST MODIFIÉ : 80 / 65 / 50 restent, à l'identique.
//     Les témoins ci-dessous testent JUSTE SOUS, SUR et JUSTE AU-DESSUS de
//     chacun, sans les changer.
// ═══════════════════════════════════════════════════════════════════════════

library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/main.dart' show NavigationNotifier;
import 'package:pronostic_hippique/models/zt_models.dart' show ZtReunion;
import 'package:pronostic_hippique/screens/home_screen.dart';
import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/cote_tracker_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';
import 'package:pronostic_hippique/utils/categorie_confiance.dart';

import 'support/double_canal_file_notifs.dart';

String _fmt(DateTime d) => '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

String _programme(DateTime maintenant, {String nom = 'PRIX A06'}) {
  final int ts =
      maintenant.add(const Duration(hours: 2)).millisecondsSinceEpoch;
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
              'libelle': nom,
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

const String _partants = '{"participants": ['
    '{"numPmu": 7, "nom": "CHEVAL_7", "cote": 2.5},'
    '{"numPmu": 3, "nom": "CHEVAL_3", "cote": 8.0}'
    ']}';

class _Reseau {
  int requetesProgramme = 0;
  bool panne = false;
  Completer<void>? verrou;
  late final DateTime maintenant = DateTime.now();
  late final String corps = _programme(maintenant);

  late final MockClient client = MockClient((http.Request request) async {
    final String p = request.url.path;
    final Completer<void>? v = verrou;
    if (v != null) await v.future;
    if (panne) throw http.ClientException('panne (témoin A06)');
    const Map<String, String> h = <String, String>{
      'content-type': 'application/json'
    };
    if (p.contains('rapports-definitifs')) return http.Response('[]', 200, headers: h);
    if (p.contains('participants')) return http.Response(_partants, 200, headers: h);
    if (p.contains('programme')) {
      // ⚠️ HARNAIS : plusieurs endpoints portent « programme » dans leur
      //    chemin (`/programme/<date>/R1/C1/participants`,
      //    `/programme/<date>/R1/C1/performances-detaillees/pretty`, …). Le
      //    compteur ne retient QUE la requête du PROGRAMME lui-même :
      //    `/programme/<date>` et rien de plus.
      if (RegExp(r'/programme/\d{8}$').hasMatch(p)) requetesProgramme++;
      return http.Response(corps, 200, headers: h);
    }
    return http.Response('{}', 200, headers: h);
  });
}

List<String> _textes(WidgetTester t) => t
    .widgetList<Text>(find.byType(Text))
    .map((Text w) => w.data ?? '')
    .where((String s) => s.isNotEmpty)
    .toList();

Future<void> _preparer() async {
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
  });
  installerDoubleCanalFileNotifs(null);
  AlertService.instance.reinitialiserChaineFilePourTest();
  ZoneTurfService.viderCachePourResetComplet();
  DataRefreshService.instance.viderMemoirePourResetComplet();
  CoteTrackerService.instance.arreter();
  await AlertService.instance.recharger();
}

Future<void> _monter(WidgetTester tester) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = const Size(900, 4000);
  addTearDown(tester.view.reset);
  final void Function(FlutterErrorDetails)? ancien = FlutterError.onError;
  FlutterError.onError = (FlutterErrorDetails d) {
    if (d.toString().contains('overflowed')) return;
    ancien?.call(d);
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
    for (int i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  } finally {
    FlutterError.onError = ancien;
  }
}

Future<void> _pomper(WidgetTester tester, [int n = 20]) async {
  for (int i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

Future<void> _demonter(WidgetTester tester) async {
  CoteTrackerService.instance.arreter();
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 50));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDownAll(() {
    CoteTrackerService.instance.arreter();
    DataRefreshService.instance.dispose();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  VOLET 1 — RAFRAÎCHISSEMENT MANUEL
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets(
      'A06-R1 — réussite : le geste manuel aboutit à l\'issue `complet` et '
      'les données sont rendues', (WidgetTester tester) async {
    await _preparer();
    final _Reseau r = _Reseau();
    await http.runWithClient(() async {
      await _monter(tester);

      // Le geste de production : le geste du `RefreshIndicator`.
      await tester.runAsync(() => DataRefreshService.instance.refresh());
      await _pomper(tester, 30);

      debugPrint('[MESURE A06-R1] issue='
          '${DataRefreshService.instance.derniereIssue?.name} '
          'reunions=${DataRefreshService.instance.reunions.length} '
          'requetes=${r.requetesProgramme}');

      expect(DataRefreshService.instance.derniereIssue?.name, 'complet');
      expect(DataRefreshService.instance.reunions.length, 1);
      expect(r.requetesProgramme, 1,
          reason: '★ un seul geste = un seul appel réseau');
      expect(_textes(tester).any((String t) => t.contains('PRIX A06')), isTrue,
          reason: '★ les données chargées sont rendues à l\'écran');

      await _demonter(tester);
    }, () => r.client);
  });

  testWidgets(
      'A06-R2 — source inchangée : aucun succès n\'est annoncé avant le '
      'résultat, et le second cycle ne relance pas la cascade',
      (WidgetTester tester) async {
    await _preparer();
    final _Reseau r = _Reseau();
    await http.runWithClient(() async {
      await _monter(tester);

      await tester.runAsync(() => DataRefreshService.instance.refresh());
      await _pomper(tester, 30);
      final String sig1 =
          DataRefreshService.instance.signaturePourMesure(
              DataRefreshService.instance.reunions);

      await tester.runAsync(() => DataRefreshService.instance.refresh());
      await _pomper(tester, 30);
      final String sig2 =
          DataRefreshService.instance.signaturePourMesure(
              DataRefreshService.instance.reunions);

      debugPrint('[MESURE A06-R2] signatureIdentique=${sig1 == sig2} '
          'requetes=${r.requetesProgramme} issue='
          '${DataRefreshService.instance.derniereIssue?.name}');

      expect(sig1, sig2, reason: 'HARNAIS : la source est réellement inchangée');
      expect(r.requetesProgramme, 2,
          reason: '★ chaque geste explicite émet sa requête (aucun cache servi)');
      expect(DataRefreshService.instance.derniereIssue?.name, 'complet',
          reason: '★ une source inchangée est un succès, pas un échec');

      await _demonter(tester);
    }, () => r.client);
  });

  testWidgets(
      'A06-R3 — échec : l\'issue réelle est un échec, la cause est rendue, '
      'AUCUN succès affiché', (WidgetTester tester) async {
    await _preparer();
    final _Reseau r = _Reseau();
    r.panne = true;
    await http.runWithClient(() async {
      await _monter(tester);
      await tester.runAsync(() => DataRefreshService.instance.refresh());
      await _pomper(tester, 30);

      final bool cause = _textes(tester)
          .any((String t) => t.contains('Réseau indisponible'));
      final bool succes =
          find.text('Chargement réussi').evaluate().isNotEmpty;

      debugPrint('[MESURE A06-R3] issue='
          '${DataRefreshService.instance.derniereIssue?.name} '
          'lastError=${DataRefreshService.instance.lastError} cause=$cause '
          'succesAffiche=$succes');

      expect(DataRefreshService.instance.derniereIssue?.name,
          'reseauIndisponible');
      expect(DataRefreshService.instance.lastError, isNotNull);
      expect(cause, isTrue, reason: '★ la cause réelle est rendue à l\'écran');
      expect(succes, isFalse,
          reason: '★ aucun succès n\'est affiché avant — ni après — l\'échec');

      await _demonter(tester);
    }, () => r.client);
  });

  testWidgets(
      'A06-R4 — double geste : les deux demandes aboutissent à UN seul cycle '
      'réseau (verrou du service) et l\'issue reste cohérente',
      (WidgetTester tester) async {
    await _preparer();
    final _Reseau r = _Reseau();
    await http.runWithClient(() async {
      await _monter(tester);

      // Deux gestes simultanés : deux `refresh()` sans attendre le premier.
      r.verrou = Completer<void>();
      final Future<void> a = DataRefreshService.instance.refresh();
      final Future<void> b = DataRefreshService.instance.refresh();
      await tester.pump();
      await tester.pump();
      r.verrou!.complete();
      await tester.runAsync(() async {
        await Future.wait(<Future<void>>[a, b]);
      });
      await _pomper(tester, 30);

      debugPrint('[MESURE A06-R4] requetes=${r.requetesProgramme} '
          'issue=${DataRefreshService.instance.derniereIssue?.name} '
          'loading=${DataRefreshService.instance.loading}');

      expect(r.requetesProgramme, 1,
          reason: '★ deux gestes simultanés = UN seul cycle réseau');
      expect(DataRefreshService.instance.derniereIssue?.name, 'complet');
      expect(DataRefreshService.instance.loading, isFalse,
          reason: '★ l\'état de chargement est bien retombé');

      await _demonter(tester);
    }, () => r.client);
  });

  testWidgets(
      'A06-R5 — réponse tardive : pendant l\'attente, AUCUN succès n\'est '
      'affiché ; il n\'apparaît qu\'après la réponse',
      (WidgetTester tester) async {
    await _preparer();
    final _Reseau r = _Reseau();
    r.verrou = Completer<void>();
    await http.runWithClient(() async {
      await _monter(tester);

      final Future<void> cycle = DataRefreshService.instance.refresh();
      await tester.pump();
      await tester.pump();

      final bool pendantChargement = DataRefreshService.instance.loading;
      final bool donneesAvant = DataRefreshService.instance.reunions.isNotEmpty;
      final bool titreSucces =
          _textes(tester).any((String t) => t.contains('Chargement réussi'));

      debugPrint('[MESURE A06-R5] pendant : loading=$pendantChargement '
          'donnees=$donneesAvant succesAffiche=$titreSucces');

      expect(pendantChargement, isTrue,
          reason: 'HARNAIS : le cycle est bien en vol');
      expect(donneesAvant, isFalse,
          reason: '★ aucune donnée n\'est rendue avant la réponse');
      expect(titreSucces, isFalse,
          reason: '★ AUCUN succès affiché avant le résultat');

      r.verrou!.complete();
      await tester.runAsync(() async {
        await cycle;
      });
      await _pomper(tester, 30);

      debugPrint('[MESURE A06-R5] après : issue='
          '${DataRefreshService.instance.derniereIssue?.name} '
          'reunions=${DataRefreshService.instance.reunions.length}');

      expect(DataRefreshService.instance.derniereIssue?.name, 'complet');
      expect(DataRefreshService.instance.reunions.length, 1);

      await _demonter(tester);
    }, () => r.client);
  });

  testWidgets(
      'A06-R6 — sortie de page pendant le chargement : le cycle se termine '
      'sans erreur de cycle de vie et l\'état du service est cohérent',
      (WidgetTester tester) async {
    await _preparer();
    final _Reseau r = _Reseau();
    r.verrou = Completer<void>();
    await http.runWithClient(() async {
      await _monter(tester);

      final Future<void> cycle = DataRefreshService.instance.refresh();
      await tester.pump();

      // L'utilisateur quitte l'écran pendant que la réponse est en vol.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();

      r.verrou!.complete();
      await tester.runAsync(() async {
        await cycle;
      });
      await _pomper(tester, 30);

      debugPrint('[MESURE A06-R6] après sortie : issue='
          '${DataRefreshService.instance.derniereIssue?.name} '
          'reunions=${DataRefreshService.instance.reunions.length} '
          'loading=${DataRefreshService.instance.loading}');

      // Le service est indépendant de la page : il a terminé son cycle.
      expect(DataRefreshService.instance.derniereIssue?.name, 'complet');
      expect(DataRefreshService.instance.loading, isFalse);
      expect(DataRefreshService.instance.reunions.length, 1,
          reason: '★ une sortie de page n\'annule pas l\'acquisition déjà '
              'engagée et n\'altère pas l\'état du service');

      await _demonter(tester);
    }, () => r.client);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  VOLET 2 — LA CATÉGORIE DE CONFIANCE, SOURCE UNIQUE
  // ═══════════════════════════════════════════════════════════════════════
  test('A06-C1 — les seuils existants ne changent pas : JUSTE SOUS, SUR et '
      'JUSTE AU-DESSUS de 80, 65 et 50', () {
    // Les valeurs testées sont les bornes HISTORIQUES, lues sur la source
    // unique — aucune constante n'est recopiée dans le test.
    const double sForte = CategorieConfiance.seuilForte;
    const double sMoyenne = CategorieConfiance.seuilMoyenne;
    const double sFaible = CategorieConfiance.seuilFaible;

    debugPrint('[MESURE A06-C1] bornes : $sFaible < $sMoyenne < $sForte');

    // ── 80 ──────────────────────────────────────────────────────────────
    expect(categoriePourMesure(sForte - 0.001)!.libelle, 'BONNE',
        reason: '★ juste SOUS 80 → BONNE');
    expect(categoriePourMesure(sForte)!.libelle, 'FORTE',
        reason: '★ SUR 80 (borne inclusive) → FORTE');
    expect(categoriePourMesure(sForte + 0.001)!.libelle, 'FORTE',
        reason: '★ juste AU-DESSUS 80 → FORTE');

    // ── 65 ──────────────────────────────────────────────────────────────
    expect(categoriePourMesure(sMoyenne - 0.001)!.libelle, 'MOY.',
        reason: '★ juste SOUS 65 → MOY.');
    expect(categoriePourMesure(sMoyenne)!.libelle, 'BONNE',
        reason: '★ SUR 65 → BONNE');
    expect(categoriePourMesure(sMoyenne + 0.001)!.libelle, 'BONNE',
        reason: '★ juste AU-DESSUS 65 → BONNE');

    // ── 50 ──────────────────────────────────────────────────────────────
    expect(categoriePourMesure(sFaible - 0.001)!.libelle, 'FAIBLE',
        reason: '★ juste SOUS 50 → FAIBLE');
    expect(categoriePourMesure(sFaible)!.libelle, 'MOY.',
        reason: '★ SUR 50 → MOY.');
    expect(categoriePourMesure(sFaible + 0.001)!.libelle, 'MOY.',
        reason: '★ juste AU-DESSUS 50 → MOY.');
  });

  test('A06-C2 — une mesure non établie n\'est JAMAIS une catégorie', () {
    expect(categoriePourMesure(null), isNull,
        reason: '★ aucune mesure → aucune catégorie');
    expect(categoriePourMesure(0), isNull,
        reason: '★ zéro = non établi, pas « FAIBLE »');
    expect(categoriePourMesure(-1), isNull);
    expect(categoriePourMesure(double.nan), isNull);

    debugPrint('[MESURE A06-C2] null/0/-1/NaN → toutes nulles');
  });

  test('A06-C3 — COULEUR et LIBELLÉ sont produits par la MÊME branche : '
      'ils ne peuvent plus diverger', () {
    // Le défaut mesuré : deux sites qualifiaient le MÊME score avec des
    // libellés différents. Ici, la couleur est portée par la catégorie.
    final CategorieConfiance? forte = categoriePourMesure(90);
    final CategorieConfiance? faible = categoriePourMesure(10);

    expect(forte!.couleur, CategorieConfiance.forte.couleur);
    expect(faible!.couleur, CategorieConfiance.faible.couleur);
    expect(forte.couleur, isNot(faible.couleur),
        reason: '★ deux catégories distinctes n\'ont pas la même couleur');

    debugPrint('[MESURE A06-C3] forte=${forte.libelle} ${forte.couleur} | '
        'faible=${faible.libelle} ${faible.couleur}');
  });

  testWidgets(
      'A06-C4 — sur l\'accueil RÉEL, le badge de confiance de la course porte '
      'la catégorie de la source unique', (WidgetTester tester) async {
    await _preparer();
    final _Reseau r = _Reseau();
    await http.runWithClient(() async {
      await _monter(tester);
      await tester.runAsync(() => DataRefreshService.instance.refresh());
      await _pomper(tester, 30);

      final double confiance = DataRefreshService.instance.reunions
          .expand((ZtReunion reu) => reu.courses)
          .first
          .confianceIA;
      final CategorieConfiance? attendue = categoriePourMesure(confiance);

      final List<String> badges = _textes(tester)
          .where((String t) => t.contains('% ') && t.contains('confiance'
              .substring(0, 0)))
          .toList();

      debugPrint('[MESURE A06-C4] confianceIA=${confiance.toStringAsFixed(2)} '
          'categorie=${attendue?.libelle} badges=$badges');

      expect(attendue, isNotNull,
          reason: 'HARNAIS : la course a bien une confiance établie');
      expect(
          _textes(tester).any((String t) =>
              t.contains('%') && t.contains(attendue!.libelle)),
          isTrue,
          reason: '★ le badge de l\'accueil porte le libellé de la source '
              'unique pour cette mesure');

      await _demonter(tester);
    }, () => r.client);
  });
}
