// ═══════════════════════════════════════════════════════════════════════════
//  MANDAT 22/12 — CORRECTION 6 : « RATTRAPER LES BONNES DATES AUTOUR DES
//  CHANGEMENTS D'HEURE »
//
//  ── LE DÉFAUT, MESURÉ ────────────────────────────────────────────────────
//  `lib/screens/ia_performance_screen.dart` calculait les jours de rattrapage
//  par `now.subtract(Duration(days: j))` (lignes 551, 691 et 700 du jalon
//  contrôlé). Retirer 24 h × j à un instant LOCAL ne donne pas la veille
//  civile aux deux changements d'heure :
//
//    | Instant de départ (Paris) | `subtract(Duration(days: 1))` | Veille due |
//    | 30/03/2026 à 00 h 30      | 28/03 à 23 h 30               | 29/03      |
//    | 25/10/2026 à 23 h 30      | 25/10 à 00 h 30               | 24/10      |
//
//  Le statut de fichier, les fichiers lus et la date transmise à
//  `analyseJourneeComplete()` portaient donc le mauvais jour.
//
//  ── CE QUE PROUVE CE FICHIER ────────────────────────────────────────────
//  Les témoins exercent le PARCOURS RÉEL : l'écran est monté, le bouton réel
//  « 🔍 Analyser la journée » est actionné, et les deux observables sont ceux
//  que l'utilisateur voit :
//    • le NOM des fichiers lus → le statut 'ok'/'absent' décide du rattrapage ;
//    • le LIBELLÉ du jour transmis → visible dans le compte-rendu affiché.
//
//  Chaque transition est jouée deux fois :
//    A) les fichiers des BONS jours civils existent → aucun rattrapage ;
//       (le code fautif, lui, cherchait 28/03 et 27/03 : deux rattrapages)
//    B) aucun fichier → les libellés affichés sont les bons jours civils ;
//       (le code fautif affichait 28/03 et 27/03)
//
//  ── POURQUOI LE FUSEAU EST FORCÉ PAR LE TEST ────────────────────────────
//  Le défaut n'existe qu'à partir d'un fuseau à changement d'heure. Le sandbox
//  tourne en UTC, où `subtract(Duration(days: 1))` tombe juste. Le témoin
//  pose donc lui-même `TZ=Europe/Paris` (libc `setenv` + `tzset`, mesuré
//  opérant sous `flutter test`) : la preuve ne dépend pas de l'environnement.
//
//  ── CE QUI N'EST PAS TOUCHÉ ─────────────────────────────────────────────
//  `analyseJourneeComplete()` n'est pas modifiée : elle reçoit seulement des
//  dates calendaires justes. « Aujourd'hui » reste en temps réel.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:ffi' hide Size;
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/providers/pmu_provider.dart';
import 'package:pronostic_hippique/screens/ia_performance_screen.dart';
import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/arrivee_officielle_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/elo_service.dart';
import 'package:pronostic_hippique/services/ia_archive_service.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';
import 'package:pronostic_hippique/utils/date_utils.dart';

import '../support/double_canal_file_notifs.dart';

// ─────────────────────── Forçage du fuseau Europe/Paris ─────────────────────

typedef _SetenvC = Int32 Function(Pointer<Uint8>, Pointer<Uint8>, Int32);
typedef _SetenvD = int Function(Pointer<Uint8>, Pointer<Uint8>, int);
typedef _MallocC = Pointer<Uint8> Function(IntPtr);
typedef _MallocD = Pointer<Uint8> Function(int);

Pointer<Uint8> _cstr(DynamicLibrary libc, String s) {
  final _MallocD malloc = libc.lookupFunction<_MallocC, _MallocD>('malloc');
  final List<int> bytes = s.codeUnits;
  final Pointer<Uint8> p = malloc(bytes.length + 1);
  final List<int> list = p.asTypedList(bytes.length + 1).cast<int>();
  for (var i = 0; i < bytes.length; i++) {
    list[i] = bytes[i];
  }
  list[bytes.length] = 0;
  return p;
}

/// Pose `TZ` dans le processus de test et recharge la table de fuseaux.
///
/// Mesuré : sous `flutter test`, `DateTime(2026, 3, 30).timeZoneName` passe de
/// `UTC` à `CEST` après cet appel. Retourne `false` si la libc ne le permet
/// pas — le témoin le signale alors explicitement au lieu de conclure à tort.
bool _forcerFuseauParis() {
  try {
    final DynamicLibrary libc = DynamicLibrary.process();
    final _SetenvD setenv =
        libc.lookupFunction<_SetenvC, _SetenvD>('setenv');
    final void Function() tzset =
        libc.lookupFunction<Void Function(), void Function()>('tzset');
    setenv(_cstr(libc, 'TZ'), _cstr(libc, 'Europe/Paris'), 1);
    tzset();
    return true;
  } catch (_) {
    return false;
  }
}

// ─────────────────────────── Disque isolé ──────────────────────────────────

class _FakePathProvider extends PathProviderPlatform {
  _FakePathProvider(this.racine);
  final String racine;

  @override
  Future<String?> getTemporaryPath() async => racine;

  @override
  Future<String?> getApplicationDocumentsPath() async => racine;
}

// ─────────────────────────── Outils d'écriture ─────────────────────────────

/// Écrit un rapport journalier COMPLET pour une date donnée.
///
/// Nom produit par `_nomFichierJour(date, heure:)` de l'écran :
/// `ia_analyse_JJMMAA_HHMM.json`. Le contenu porte
/// `nbNouveauxResultats > 0`, seule condition du statut 'ok' (`l.538`).
void _ecrireRapport(Directory racine, DateTime date) {
  final Directory dir =
      Directory('${racine.path}/ia_analyses')..createSync(recursive: true);
  final String jj = date.day.toString().padLeft(2, '0');
  final String mm = date.month.toString().padLeft(2, '0');
  final String aa = date.year.toString();
  File('${dir.path}/ia_analyse_$jj$mm${aa}_1430.json').writeAsStringSync(
    json.encode(<String, dynamic>{
      'date': '$jj/$mm/$aa',
      'heureAnalyse': '14:30',
      'nbCoursesAnalysees': 3,
      'nbNouveauxResultats': 1,
      'nbSansResultat': 0,
      'nbCoursesFutures': 0,
      'nbMisesAJour': 0,
      'succes': true,
      'complet': true,
    }),
  );
}

// ─────────────────────── Remise à zéro des services ────────────────────────

const Map<String, double> _poidsDefaut = <String, double>{
  'forme': 0.25,
  'gains': 0.13,
  'record': 0.10,
  'cote': 0.08,
  'constance': 0.09,
  'victoires': 0.04,
  'discipline': 0.02,
  'distSpec': 0.08,
  'jockey': 0.07,
  'repos': 0.03,
  'hippo': 0.04,
  'entraineur': 0.04,
  'elo': 0.05,
  'terrain': 0.05,
  'divergence': 0.04,
  'poidsRel': 0.03,
  'progression': 0.03,
  'mouvCote': 0.06,
  'placeDepart': 0.03,
};

Future<void> _reset({required Directory tmp}) async {
  PathProviderPlatform.instance = _FakePathProvider(tmp.path);
  SharedPreferences.setMockInitialValues(<String, Object>{
    'ia_precision_migrated_v3': true,
    'ia_poids_v3': json.encode(<String, dynamic>{
      ..._poidsDefaut,
      'nbMisesAJour': 0,
      'calibrationScore': 50.0,
    }),
    'ia_seuils_v1': json.encode(<String, dynamic>{}),
    'ia_precision_v2': json.encode(<String, dynamic>{}),
    'ia_stats_labels_v1': json.encode(<String, dynamic>{}),
    'ia_stats_types_v1': <String>[],
    'ia_journal_v2': <String>[],
    'user_predictions_v2': <String>[],
    'tracked_courses_v1': <String>[],
  });
  SharedPreferences.resetStatic();
  installerDoubleCanalFileNotifs(null);
  AlertService.instance.reinitialiserChaineFilePourTest();
  ZoneTurfService.viderCachePourResetComplet();
  DataRefreshService.instance.viderMemoirePourResetComplet();
  IaArchiveService.instance.oublierChargementPourTest();
  ArriveeOfficielleService.instance.viderMemoireSeulement();
  await ArriveeOfficielleService.instance.charger();
  await EloService.instance.reinitialiser();
  await IaMemoryService.instance.recharger();
  await AlertService.instance.recharger();
}

// ─────────────────────────── Montage de l'écran ────────────────────────────

Future<void> _monter(WidgetTester tester, PmuProvider pmu) async {
  await tester.binding.setSurfaceSize(const Size(900, 30000));
  await tester.pumpWidget(
    ChangeNotifierProvider<PmuProvider>.value(
      value: pmu,
      child: MaterialApp(
        home: Scaffold(
          body: IaPerformanceScreen(alertService: AlertService.instance),
        ),
      ),
    ),
  );
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
  // `_autoRecreerSiVide()` attend 600 ms avant d'agir.
  await tester.pump(const Duration(milliseconds: 700));
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

Future<void> _demonter(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 900));
  await tester.binding.setSurfaceSize(null);
}

/// Aucun réseau réel : `analyseJourneeComplete` ne doit appeler que
/// `AcquisitionPmu.get`, qui répond ici « pas de programme ».
MockClient _client() => MockClient((http.Request r) async {
      const Map<String, String> json = <String, String>{
        'content-type': 'application/json',
      };
      return http.Response('{"programme":{"reunions":[]}}', 200,
          headers: json);
    });

/// Texte de TOUS les widgets `Text` actuellement rendus.
List<String> _textesRendus(WidgetTester tester) => tester
    .widgetList<Text>(find.byType(Text))
    .map((Text t) => t.data ?? t.textSpan?.toPlainText() ?? '')
    .toList();

/// Actionne le bouton réel et attend la FIN réelle du parcours.
Future<void> _appuyerAnalyser(WidgetTester tester) async {
  final Finder bouton = find.text('🔍 Analyser la journée');
  expect(bouton, findsOneWidget,
      reason: 'TÉMOIN : le bouton réel « 🔍 Analyser la journée » doit '
          'exister. S\'il est absent, c\'est un défaut de HARNAIS.');
  await tester.ensureVisible(bouton);
  await tester.pump();
  await tester.tap(bouton);
  await tester.pump();

  // Le parcours enchaîne statut disque → rattrapage → analyse du jour, avec
  // des attentes réelles de 300 ms. On alterne temps réel (`runAsync`) et
  // rendu (`pump`) jusqu'au compte-rendu final.
  for (var i = 0; i < 600; i++) {
    await tester.runAsync(() async {
      await http.runWithClient(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
        _client,
      );
    });
    await tester.pump(const Duration(milliseconds: 10));
    if (_parcoursTermine(tester)) break;
  }
}

/// Texte rendu regroupé en un seul bloc (facilite la recherche).
String _texteRendu(WidgetTester tester) =>
    _textesRendus(tester).join(' \u0001 ');

/// Vrai quand le parcours d'analyse est TERMINÉ : le compte-rendu final est
/// affiché. Dans une mémoire vide, il porte « Aucune course trouvée ».
bool _parcoursTermine(WidgetTester tester) =>
    _texteRendu(tester).contains('Aucune course trouvée');

// ★ MANDAT 23/12 — helper `_analyseEnCours` RETIRÉ : déclaré, jamais appelé
//   (une seule occurrence dans tout le dépôt, la déclaration elle-même).
//   `flutter analyze --no-fatal-infos` le signalait par un AVERTISSEMENT
//   `unused_element` (l.283), hérité de `db4a50b` et déjà présent sur
//   `origin/main`. Aucun témoin, aucune assertion n'est touché : seule une
//   fonction morte disparaît, et l'analyse revient à 0 avertissement.

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final bool fuseauForce = _forcerFuseauParis();

  late Directory tmp;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('mandat2212_c6_');
  });

  tearDown(() {
    IaPerformanceScreen.horlogeAnalyseJournee = null;
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T-C6-0 — TÉMOIN DE FUSEAU : sans fuseau à changement d'heure, le défaut
  //  n'existe pas. Ce contrôle rend la preuve non équivoque.
  // ═══════════════════════════════════════════════════════════════════════
  test('T-C6-0 — le témoin tourne bien en fuseau à changement d\'heure', () {
    // ignore: avoid_print
    print('─── MESURE T-C6-0 (fuseau du témoin) ────────────────────────');
    // ignore: avoid_print
    print('  fuseau forcé  : $fuseauForce');
    // ignore: avoid_print
    print('  zone mars     : ${DateTime(2026, 3, 30, 0, 30).timeZoneName} '
        '(${DateTime(2026, 3, 30, 0, 30).timeZoneOffset})');
    // ignore: avoid_print
    print('  zone octobre  : ${DateTime(2026, 10, 25, 23, 30).timeZoneName} '
        '(${DateTime(2026, 10, 25, 23, 30).timeZoneOffset})');
    // ignore: avoid_print
    print('─────────────────────────────────────────────────────────────');

    expect(fuseauForce, isTrue,
        reason: 'TÉMOIN : le forçage du fuseau a échoué — les deux contrôles '
            'suivants ne mesureraient rien.');
    // 30/03/2026 à 00 h 30 est APRÈS le passage à l'heure d'été (UTC+2).
    expect(DateTime(2026, 3, 30, 0, 30).timeZoneOffset,
        const Duration(hours: 2),
        reason: 'le 30/03/2026 à 00 h 30, Paris est en heure d\'été (UTC+2)');
    // 25/10/2026 à 23 h 30 est APRÈS le retour à l'heure d'hiver (UTC+1).
    expect(DateTime(2026, 10, 25, 23, 30).timeZoneOffset,
        const Duration(hours: 1),
        reason: 'le 25/10/2026 à 23 h 30, Paris est en heure d\'hiver (UTC+1)');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T-C6-1 — LE DÉFAUT REPRODUIT, PUIS LA CORRECTION, SUR LES DEUX
  //  TRANSITIONS.
  //
  //  Le même helper est comparé au calcul fautif : c'est la mesure qui rend
  //  le témoin discriminant (le code d'avant est reproduit ici, à côté).
  // ═══════════════════════════════════════════════════════════════════════
  test('T-C6-1 — jourCivil rend la veille civile aux deux changements '
      'd\'heure, contrairement à subtract(Duration(days: j))', () {
    String fs(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';

    // Transition 1 : nuit du 28 au 29 mars 2026 (heure d'été).
    final DateTime t1 = DateTime(2026, 3, 30, 0, 30);
    expect(fs(t1.subtract(const Duration(days: 1))), '2026-03-28',
        reason: 'DÉFAUT REPRODUIT : 24 h retirées donnent le 28/03');
    expect(fs(t1.subtract(const Duration(days: 2))), '2026-03-27',
        reason: 'DÉFAUT REPRODUIT : 48 h retirées donnent le 27/03');

    expect(fs(jourCivil(t1, 1)), '2026-03-29',
        reason: 'CORRECTION : la veille civile du 30/03 est le 29/03');
    expect(fs(jourCivil(t1, 2)), '2026-03-28',
        reason: 'CORRECTION : l\'avant-veille civile est le 28/03');
    expect(fs(jourCivil(t1, 0)), '2026-03-30',
        reason: 'CORRECTION : J-0 reste le jour courant');

    // Transition 2 : nuit du 24 au 25 octobre 2026 (heure d'hiver).
    final DateTime t2 = DateTime(2026, 10, 25, 23, 30);
    expect(fs(t2.subtract(const Duration(days: 1))), '2026-10-25',
        reason: 'DÉFAUT REPRODUIT : 24 h retirées restent le 25/10');
    expect(fs(t2.subtract(const Duration(days: 2))), '2026-10-24',
        reason: 'DÉFAUT REPRODUIT : 48 h retirées donnent le 24/10');

    expect(fs(jourCivil(t2, 1)), '2026-10-24',
        reason: 'CORRECTION : la veille civile du 25/10 est le 24/10');
    expect(fs(jourCivil(t2, 2)), '2026-10-23',
        reason: 'CORRECTION : l\'avant-veille civile est le 23/10');

    // Trois jours DISTINCTS, sans doublon.
    final Set<String> trois = <String>{
      fs(jourCivil(t2, 0)),
      fs(jourCivil(t2, 1)),
      fs(jourCivil(t2, 2)),
    };
    expect(trois.length, 3,
        reason: 'les trois jours civils doivent être distincts');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T-C6-2 — PARCOURS RÉEL, TRANSITION 1 (30/03/2026 à 00 h 30).
  //
  //  Les rapports existent pour les BONS jours civils (29/03 et 28/03).
  //  Attendu : aucun rattrapage — donc les fichiers des bons jours ont bien
  //  été lus. Le code fautif, qui cherchait 28/03 et 27/03, aurait déclenché
  //  DEUX rattrapages.
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets(
      'T-C6-2 — 30/03/2026 00 h 30 : les fichiers des BONS jours civils '
      '(29/03 et 28/03) sont lus, aucun rattrapage', (WidgetTester tester) async {
    final DateTime instant = DateTime(2026, 3, 30, 0, 30);
    IaPerformanceScreen.horlogeAnalyseJournee = () => instant;

    await _reset(tmp: tmp);
    _ecrireRapport(tmp, DateTime(2026, 3, 29)); // veille civile
    _ecrireRapport(tmp, DateTime(2026, 3, 28)); // avant-veille civile
    // Les jours que le code FAUTIF cherchait, laissés absents : 28/03 existe
    // (il sert deux fois), 27/03 est absent.
    expect(Directory('${tmp.path}/ia_analyses').listSync().length, 2,
        reason: 'TÉMOIN : deux rapports écrits, pour 29/03 et 28/03');

    await tester.runAsync(() async {
      await _monter(tester, PmuProvider());
    });
    await _appuyerAnalyser(tester);

    final List<String> textes = _textesRendus(tester);
    final List<String> avecRattrapage =
        textes.where((String t) => t.contains('Rattrapage')).toList();

    // ignore: avoid_print
    print('─── MESURE T-C6-2 (30/03/2026 00 h 30 — fichiers des bons jours) ──');
    // ignore: avoid_print
    print('  fichiers écrits : 29032026 (ok), 28032026 (ok)');
    // ignore: avoid_print
    print('  lignes « Rattrapage » affichées : ${avecRattrapage.length}');
    // ignore: avoid_print
    print('  → $avecRattrapage');
    // ignore: avoid_print
    print('────────────────────────────────────────────────────────────────────');

    expect(avecRattrapage, isEmpty,
        reason: 'CORRECTION : 29/03 et 28/03 sont les veilles civiles du '
            '30/03/2026. Leurs rapports existent, donc AUCUN rattrapage ne '
            'doit être déclenché. Un rattrapage ici signifierait que le code '
            'cherche encore 28/03 et 27/03 (défaut DST). Mesuré : '
            '$avecRattrapage');

    await _demonter(tester);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T-C6-3 — PARCOURS RÉEL, TRANSITION 1, AUCUN FICHIER.
  //
  //  Cette fois les libellés transmis sont observables : le compte-rendu
  //  affiché porte les jours civils 29/03 et 28/03.
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets(
      'T-C6-3 — 30/03/2026 00 h 30, aucun fichier : les dates transmises '
      'sont 29/03 (J-1) et 28/03 (J-2)', (WidgetTester tester) async {
    final DateTime instant = DateTime(2026, 3, 30, 0, 30);
    IaPerformanceScreen.horlogeAnalyseJournee = () => instant;

    await _reset(tmp: tmp);
    await tester.runAsync(() async {
      await _monter(tester, PmuProvider());
    });
    await _appuyerAnalyser(tester);

    final List<String> textes = _textesRendus(tester);
    final List<String> rattrapage =
        textes.where((String t) => t.contains('Rattrapage')).toList();

    // ignore: avoid_print
    print('─── MESURE T-C6-3 (30/03/2026 00 h 30 — aucun fichier) ─────────────');
    // ignore: avoid_print
    print('  compte-rendu : $rattrapage');
    // ignore: avoid_print
    print('────────────────────────────────────────────────────────────────────');

    expect(rattrapage, isNotEmpty,
        reason: 'TÉMOIN : sans aucun rapport, le rattrapage doit se déclencher '
            '(sinon le parcours mesuré serait vide)');

    final String compteRendu = rattrapage.join(' | ');
    expect(compteRendu, contains('29/03'),
        reason: 'CORRECTION : J-1 du 30/03/2026 est le 29/03 (le code fautif '
            'affichait 28/03). Mesuré : $compteRendu');
    expect(compteRendu, contains('28/03'),
        reason: 'CORRECTION : J-2 du 30/03/2026 est le 28/03 (le code fautif '
            'affichait 27/03). Mesuré : $compteRendu');
    expect(compteRendu, isNot(contains('27/03')),
        reason: 'DÉFAUT : le 27/03 n\'est ni la veille ni l\'avant-veille du '
            '30/03/2026. Mesuré : $compteRendu');

    await _demonter(tester);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T-C6-4 — PARCOURS RÉEL, TRANSITION 2 (25/10/2026 à 23 h 30), fichiers
  //  des bons jours civils (24/10 et 23/10) → aucun rattrapage.
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets(
      'T-C6-4 — 25/10/2026 23 h 30 : les fichiers des BONS jours civils '
      '(24/10 et 23/10) sont lus, aucun rattrapage', (WidgetTester tester) async {
    final DateTime instant = DateTime(2026, 10, 25, 23, 30);
    IaPerformanceScreen.horlogeAnalyseJournee = () => instant;

    await _reset(tmp: tmp);
    _ecrireRapport(tmp, DateTime(2026, 10, 24)); // veille civile
    _ecrireRapport(tmp, DateTime(2026, 10, 23)); // avant-veille civile
    expect(Directory('${tmp.path}/ia_analyses').listSync().length, 2,
        reason: 'TÉMOIN : deux rapports écrits, pour 24/10 et 23/10');

    await tester.runAsync(() async {
      await _monter(tester, PmuProvider());
    });
    await _appuyerAnalyser(tester);

    final List<String> textes = _textesRendus(tester);
    final List<String> avecRattrapage =
        textes.where((String t) => t.contains('Rattrapage')).toList();

    // ignore: avoid_print
    print('─── MESURE T-C6-4 (25/10/2026 23 h 30 — fichiers des bons jours) ──');
    // ignore: avoid_print
    print('  fichiers écrits : 24102026 (ok), 23102026 (ok)');
    // ignore: avoid_print
    print('  lignes « Rattrapage » affichées : ${avecRattrapage.length}');
    // ignore: avoid_print
    print('  → $avecRattrapage');
    // ignore: avoid_print
    print('────────────────────────────────────────────────────────────────────');

    expect(avecRattrapage, isEmpty,
        reason: 'CORRECTION : 24/10 et 23/10 sont les veilles civiles du '
            '25/10/2026 à 23 h 30. Le code fautif cherchait 25/10 et 24/10 : '
            '25/10 est son propre jour, donc son rapport n\'existe pas et un '
            'rattrapage indû était déclenché. Mesuré : $avecRattrapage');

    await _demonter(tester);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T-C6-5 — PARCOURS RÉEL, TRANSITION 2, AUCUN FICHIER.
  //  Les libellés transmis sont 24/10 (J-1) et 23/10 (J-2).
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets(
      'T-C6-5 — 25/10/2026 23 h 30, aucun fichier : les dates transmises '
      'sont 24/10 (J-1) et 23/10 (J-2)', (WidgetTester tester) async {
    final DateTime instant = DateTime(2026, 10, 25, 23, 30);
    IaPerformanceScreen.horlogeAnalyseJournee = () => instant;

    await _reset(tmp: tmp);
    await tester.runAsync(() async {
      await _monter(tester, PmuProvider());
    });
    await _appuyerAnalyser(tester);

    final List<String> textes = _textesRendus(tester);
    final List<String> rattrapage =
        textes.where((String t) => t.contains('Rattrapage')).toList();

    // ignore: avoid_print
    print('─── MESURE T-C6-5 (25/10/2026 23 h 30 — aucun fichier) ────────────');
    // ignore: avoid_print
    print('  compte-rendu : $rattrapage');
    // ignore: avoid_print
    print('────────────────────────────────────────────────────────────────────');

    expect(rattrapage, isNotEmpty,
        reason: 'TÉMOIN : sans aucun rapport, le rattrapage doit se déclencher');

    final String compteRendu = rattrapage.join(' | ');
    expect(compteRendu, contains('24/10'),
        reason: 'CORRECTION : J-1 du 25/10/2026 est le 24/10 (le code fautif '
            'affichait 25/10). Mesuré : $compteRendu');
    expect(compteRendu, contains('23/10'),
        reason: 'CORRECTION : J-2 du 25/10/2026 est le 23/10. '
            'Mesuré : $compteRendu');

    await _demonter(tester);
  });
}
