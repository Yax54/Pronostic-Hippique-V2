// ═══════════════════════════════════════════════════════════════════════════
//  É10 — OBLIGATION §E n° 2 / E10-L1-22
//
//  « RACCORDEMENTS RÉELS AVEC LA PRODUCTION »
//  Contre-épreuve exigée : « partir du point d'entrée de production réel
//  (`main.dart`) et vérifier que le câblage est atteint ».
//
//  ── CE QUI EXISTAIT DÉJÀ, ET QUI EST RÉUTILISÉ SANS ÊTRE RECOMMENCÉ ────────
//
//  `b1_a02_garde_structurel_consommateurs_test.dart` (6 tests, commit `ed9769e`)
//  PROUVE PAR LECTURE DU CODE que les dix sites consommateurs passent par un
//  point d'entrée décisionnel réel. C'est une garde STRUCTURELLE : elle lit
//  les sources. Elle ne prouve donc pas que le câblage est ATTEINT À
//  L'EXÉCUTION.
//
//  ⚠️ CE QU'IL MANQUAIT — et c'est le manque que E10-L1-22 nomme : aucune
//     contre-épreuve ne partait du POINT D'ENTRÉE DE PRODUCTION (`main()`)
//     pour mesurer l'état des services APRÈS le démarrage réel.
//
//  ── CE QUE CE FICHIER AJOUTE, ET RIEN DE PLUS ────────────────────────────
//
//  Un seul démarrage réel de `main()`, dans `testWidgets` + `runAsync`,
//  avec le cache local du jour PRÉREMPLI. Puis :
//
//   Q.1  l'amorçage a rendu un verdict qui AUTORISE le fonctionnement normal ;
//   Q.2  `_initialiserConsommateurs()` a réellement abouti : les services
//        consommateurs sont dans leur état CHARGÉ (pas seulement instanciés) ;
//   Q.3  `_effetsDeDemarrage()` a réellement abouti : le branchement
//        `PmuProvider.surConservationConfirmee` est posé, et
//        `DataRefreshService.init()` a eu lieu ;
//   Q.4  le programme est RELU DEPUIS LE CACHE LOCAL (pas depuis le réseau) ;
//   Q.5  le cycle réseau réel a échoué (HTTP 400 du binding de test) et
//        l'échec n'a PAS effacé la connaissance valide du cache ;
//   Q.6  l'arbre de widgets est bien monté (`MainNavigation` présent) ;
//   Q.7  les erreurs de rendu observées sont CONSIGNÉES et sont TOUTES des
//        débordements de `RenderFlex` — aucune autre erreur Flutter.
//
//  ── SUR LES DÉBORDEMENTS DE RENDU (Q.7) ─────────────────────────────────
//
//  « A RenderFlex overflowed by 2.0 pixels on the bottom » (`_ReunionCard`,
//  `lib/screens/home_screen.dart`) et, en surface portrait, quelques dizaines
//  de pixels à droite. Ils sont ABSORBÉS — donc le test peut poursuivre — mais
//  ils ne sont PAS MASQUÉS : chaque message est consigné et la nature de
//  CHAQUE erreur est vérifiée. Un débordement n'est pas requalifié en « artefact
//  du harnais » par décret : le test se contente de constater qu'aucune erreur
//  d'une AUTRE nature n'est apparue, et imprime les mesures.
//
//  ⚠️ Ce fichier n'entreprend PAS le chantier général d'affichage adaptatif
//     (BLOC 3) et ne corrige rien dans `home_screen.dart`.
//
//  Aucun critère, aucun poids, aucune formule, aucun seuil, aucun schéma n'est
//  modifié. Aucune purge n'est activée.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show FlutterExceptionHandler;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/main.dart' as app;
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/providers/pmu_provider.dart';
import 'package:pronostic_hippique/services/amorcage_restauration.dart';
import 'package:pronostic_hippique/services/arrivee_officielle_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/ia_archive_service.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';

import 'support/double_canal_file_notifs.dart';

/// Même simulation que `l3_e8_durabilite_nominale_test.dart` (l. 78-86) et
/// `e10_l1_11_observation_permanente_test.dart`, réutilisée telle quelle :
/// `getApplicationSupportPath` est INDISPENSABLE, sinon `PontElo` retombe sur
/// `SharedPreferences` et le démarrage mesurerait un autre stockage que SQLite.
class _FakePathProvider extends PathProviderPlatform {
  _FakePathProvider(this.tmpPath);
  final String tmpPath;

  @override
  Future<String?> getTemporaryPath() async => tmpPath;

  @override
  Future<String?> getApplicationSupportPath() async => tmpPath;
}

/// Format `ddmmyyyy` — MÊME règle que `DataRefreshService._todayDateStr()`
/// (l. 2109), reproduite ici parce que la méthode est privée. Si la production
/// changeait ce format, la clé préremplie cesserait d'être trouvée et Q.4
/// échouerait immédiatement : le test ne peut donc pas passer par accident.
String _dateDuJourDdmmyyyy() {
  final DateTime now = DateTime.now();
  return '${now.day.toString().padLeft(2, '0')}'
      '${now.month.toString().padLeft(2, '0')}'
      '${now.year}';
}

/// Attend qu'un FAIT observable soit établi, sans jamais parier sur une durée.
///
/// ── POURQUOI CE HELPER EXISTE ────────────────────────────────────────────
///
/// `main()` est `void main() async` : l'appeler rend la main immédiatement et
/// la séquence de démarrage poursuit sa course en arrière-plan. Attendre un
/// délai FIXE est un pari : mesuré instable (800 ms suffisaient un jour, pas
/// l'autre), et l'échec se manifestait APRÈS la fin du test, sous la forme
/// trompeuse `'inTest': is not true` sur `runApp` (main.dart:186).
///
/// Ici on n'attend pas « assez longtemps » : on attend qu'un observable RÉEL
/// soit vrai. La borne haute n'est qu'un garde-fou — si elle est atteinte, le
/// test ÉCHOUE explicitement en nommant ce qui manquait, au lieu de laisser
/// une assertion d'infrastructure parler à sa place.
Future<void> _attendreJusqua(
  bool Function() condition, {
  required Duration delaiMax,
  required String quoi,
}) async {
  final Stopwatch chrono = Stopwatch()..start();
  while (!condition()) {
    if (chrono.elapsed > delaiMax) {
      fail('DÉLAI DÉPASSÉ (${delaiMax.inSeconds} s) en attendant : $quoi. '
          'Le démarrage n\'a pas atteint l\'état attendu — c\'est une '
          'défaillance RÉELLE du démarrage, pas un problème de minuterie.');
    }
    // `Future.delayed` réel : nous sommes dans `runAsync`, donc hors FakeAsync.
    await Future<void>.delayed(const Duration(milliseconds: 25));
  }
}

/// Vrai si l'arbre de widgets MONTÉ contient un widget de type [T].
///
/// ── POURQUOI CE VISITEUR, ET PAS `WidgetsBinding.instance.rootElement != null`
///
/// MESURÉ : sous `testWidgets`, `rootElement` vaut DÉJÀ `RootElement:<[root]>`
/// avant tout `runApp()`. Ce prédicat ne prouve donc RIEN sur le démarrage.
/// Ce qui prouve que `main()` a atteint `runApp(const PronosticHippiqueApp())`
/// (main.dart:186), c'est la présence du widget de production LUI-MÊME dans
/// l'arbre monté — et cela s'observe sans `pump`, car `runApp` →
/// `attachRootWidget` monte l'élément de façon synchrone.
bool _arbreContient<T extends Widget>() {
  final Element? racine = WidgetsBinding.instance.rootElement;
  if (racine == null) return false;
  bool trouve = false;
  void visiter(Element e) {
    if (trouve) return;
    if (e.widget is T) {
      trouve = true;
      return;
    }
    e.visitChildren(visiter);
  }

  visiter(racine);
  return trouve;
}

/// La réunion du cache local. Contenu ARBITRAIRE ET NOMMÉ, pour que la
/// relecture soit imputable à CE cache et à aucun autre.
ZtReunion _reunionDeCache(String dateStr) => ZtReunion(

      code: 'R1',
      lieu: 'CACHE-LOCAL-TEMOIN',
      discipline: 'Trot',
      dateStr: dateStr,
      courses: <ZtCourse>[
        ZtCourse(
          numCourse: 1,
          anchor: 'R1C1',
          nom: 'PRIX DU CACHE LOCAL',
          heure: '12:00',
          distance: '2000',
          prix: '20000',
          type: 'Attelé',
          piste: 'Sable',
          categorie: 'Course D',
          isQuinte: false,
          pronosticZt: const <int>[1, 2, 3],
          partants: const <ZtPartant>[],
          dateStr: dateStr,
        ),
      ],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();


  late Directory racine;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    // Le cache local est prérempli par CE fichier, avant tout appel à `main()`.
    SharedPreferences.setMockInitialValues(<String, Object>{});
    racine = Directory.systemTemp.createTempSync('e10_l1_22_depart_');
    PathProviderPlatform.instance = _FakePathProvider(racine.path);
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    await PontElo.instance.fermer();
  });

  tearDown(() async {
    await PontElo.instance.fermer();
    if (racine.existsSync()) racine.deleteSync(recursive: true);
  });

  testWidgets(
      'Q — E10-L1-22 : le départ réel depuis main() atteint le câblage et '
      'relit le programme depuis le cache local', (WidgetTester tester) async {
    // ════════════════════════════════════════════════════════════════════════
    //  PRÉPARATION — cache local du jour, comme l'aurait laissé un cycle
    //  de rafraîchissement réussi lors d'une exécution précédente.
    // ════════════════════════════════════════════════════════════════════════
    final String dateStr = _dateDuJourDdmmyyyy();
    final String cle = 'cache_reunions_$dateStr';
    final String cleTs = '${cle}_ts';
    final int ts = DateTime.now().millisecondsSinceEpoch;

    SharedPreferences.setMockInitialValues(<String, Object>{
      cle: jsonEncode(<Map<String, dynamic>>[
        _reunionDeCache(dateStr).toJson(),
      ]),
      cleTs: ts,
    });

    // ★ Le canal natif de la file de notifications n'a pas de handler sous
    //   `testWidgets` : `AlertService.init()` → `_load()` →
    //   `FileNotifsDart.migrer()` resterait suspendu indéfiniment (piège
    //   MESURÉ, documenté dans `test/support/double_canal_file_notifs.dart`).
    installerDoubleCanalFileNotifs(null);

    // ════════════════════════════════════════════════════════════════════════
    //  TÉMOINS DE PRÉPARATION — l'état AVANT le démarrage est nommé.
    // ════════════════════════════════════════════════════════════════════════
    expect(DataRefreshService.instance.reunions, isEmpty,
        reason: 'TÉMOIN DE PRÉPARATION : aucune réunion en RAM avant '
            '`main()` — sinon Q.4 ne mesurerait rien');
    expect(PmuProvider.surConservationConfirmee, isNull,
        reason: 'TÉMOIN DE PRÉPARATION : le branchement n\'est pas posé '
            'avant `main()`');
    expect(ArriveeOfficielleService.instance.estCharge, isFalse,
        reason: 'TÉMOIN DE PRÉPARATION : le service d\'arrivées n\'est pas '
            'chargé avant `main()`');
    expect(DataRefreshService.instance.derniereTentative, isNull,
        reason: 'TÉMOIN DE PRÉPARATION : aucune tentative avant `main()`');
    // ⚠️ PAS de témoin sur `WidgetsBinding.instance.rootElement` : MESURÉ
    //    qu'il vaut déjà `RootElement:<[root]>` sous `testWidgets` (le binding
    //    de test attache son propre élément racine). L'utiliser comme témoin
    //    « rien n'est monté » était donc FAUX — c'était une erreur de MON
    //    harnais, pas un fait sur `runApp()`. La montée est mesurée autrement,
    //    en Q.6, par la présence des widgets de production eux-mêmes.


    // ════════════════════════════════════════════════════════════════════════
    //  CAPTURE DES ERREURS DE RENDU — harnais de
    //  `test/a6_mes_paris_ecran_reel_test.dart` (l. 707-822), réutilisé tel
    //  quel : capture à la source des `FlutterErrorDetails` COMPLETS, puis
    //  RESTAURATION dans un `finally`, y compris en cas d'échec.
    // ════════════════════════════════════════════════════════════════════════
    final List<String> erreursRendu = <String>[];
    final FlutterExceptionHandler? ancienOnError = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails details) {
      erreursRendu.add(details.toString().replaceAll('\n', ' '));
    };

    // ════════════════════════════════════════════════════════════════════════
    //  ★ LE DÉPART RÉEL — `main()` de production, sans aucun raccourci.
    //
    //  `runAsync` est OBLIGATOIRE : en `test(...)` simple, `runApp` lève
    //  « 'inTest': is not true » (main.dart:186). Mesuré en G.24.
    // ════════════════════════════════════════════════════════════════════════
    try {
      await tester.runAsync(() async {
        // ★ `main()` est déclaré `void main() async` : son type de retour est
        //   `void`, il ne peut donc pas être attendu. L'appeler rend la main
        //   IMMÉDIATEMENT et la séquence de démarrage poursuit sa course de
        //   façon asynchrone.
        //
        //  ⚠️ DÉFAUT DE HARNAIS MESURÉ ET CORRIGÉ ICI : ma première version
        //     attendait un délai FIXE de 800 ms, puis le test se terminait. Le
        //     démarrage n'avait alors pas encore atteint `runApp` (main.dart:186),
        //     qui levait APRÈS la fin du test :
        //       « 'package:flutter_test/src/binding.dart': Failed assertion:
        //         line 1460 pos 12: 'inTest': is not true »
        //     (voir `AutomatedTestWidgetsFlutterBinding.scheduleAttachRootWidget`,
        //      qui porte `assert(inTest)`). L'échec dépendait donc du temps de
        //     machine : instable, et sans rapport avec le code mesuré.
        //
        //  ✅ Ce qui le remplace : une attente CONDITIONNELLE sur des
        //     observables RÉELS du démarrage, avec borne haute. On n'attend
        //     jamais « assez longtemps » : on attend qu'un fait soit établi.
        app.main();

        // ① `PronosticHippiqueApp` est dans l'arbre ⇒ `runApp()` a eu lieu ;
        // ② le cycle `_doRefresh` a rendu son verdict ⇒ `_effetsDeDemarrage()`
        //    est allé jusqu'au bout.
        //
        // ⚠️ On n'utilise PAS `rootElement != null` : MESURÉ qu'il est déjà
        //    non nul sous `testWidgets` avant tout `runApp()`.
        await _attendreJusqua(
          () =>
              _arbreContient<app.PronosticHippiqueApp>() &&
              DataRefreshService.instance.derniereTentative != null,
          delaiMax: const Duration(seconds: 30),
          quoi: 'le montage de PronosticHippiqueApp (runApp) ET le verdict du '
              'cycle d\'actualisation',
        );
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    } finally {
      // Restauration AVANT toute assertion, garantie même en cas d'échec.
      FlutterError.onError = ancienOnError;
    }

    // ════════════════════════════════════════════════════════════════════════
    //  Q.1 — L'AMORÇAGE A AUTORISÉ LE FONCTIONNEMENT NORMAL
    // ════════════════════════════════════════════════════════════════════════
    final VerdictAmorcage? verdict = AmorcageRestauration.instance.dernier;
    expect(verdict, isNotNull,
        reason: 'Q.1 : `main()` a exécuté `AmorcageRestauration.executer()` — '
            'un verdict doit exister');
    expect(verdict!.autoriseFonctionnementNormal, isTrue,
        reason: 'Q.1 : le démarrage normal a été autorisé (motif : '
            '${verdict.motif})');
    expect(verdict.etat, isNot(EtatAmorcage.bloque),
        reason: 'Q.1 : aucun blocage d\'amorçage');

    // ════════════════════════════════════════════════════════════════════════
    //  Q.2 — `_initialiserConsommateurs()` A RÉELLEMENT ABOUTI
    //
    //  On mesure l'état CHARGÉ des services, pas leur simple instanciation :
    //  un singleton non initialisé existe déjà avant `main()`.
    // ════════════════════════════════════════════════════════════════════════
    expect(ArriveeOfficielleService.instance.estCharge, isTrue,
        reason: 'Q.2 : `ArriveeOfficielleService.charger()` a été exécuté par '
            '`_initialiserConsommateurs()`');
    expect(IaArchiveService.instance.archiveDisponible, isTrue,
        reason: 'Q.2 : `IaArchiveService.charger()` a été exécuté par '
            '`_initialiserConsommateurs()` et a réussi');

    // ════════════════════════════════════════════════════════════════════════
    //  Q.3 — `_effetsDeDemarrage()` A RÉELLEMENT ABOUTI
    // ════════════════════════════════════════════════════════════════════════
    expect(PmuProvider.surConservationConfirmee, isNotNull,
        reason: 'Q.3 : le branchement ARB-53 est posé par `_effetsDeDemarrage()`'
            ' — sans lui, une acquisition conservée ne déclenche RIEN');
    expect(DataRefreshService.instance.derniereTentative, isNotNull,
        reason: 'Q.3 : `DataRefreshService.init()` a bien été appelé par '
            '`_effetsDeDemarrage()` (le cycle `_doRefresh` a eu lieu)');

    // ════════════════════════════════════════════════════════════════════════
    //  Q.4 — LE PROGRAMME EST RELU DEPUIS LE CACHE LOCAL
    // ════════════════════════════════════════════════════════════════════════
    final List<ZtReunion> reunions = DataRefreshService.instance.reunions;
    expect(reunions.length, 1,
        reason: 'Q.4 : le cache local prérempli porte UNE réunion — '
            '`_chargerCacheLocal()` l\'a relue');
    expect(reunions.first.code, 'R1',
        reason: 'Q.4 : c\'est bien la réunion du cache, pas une autre');
    expect(reunions.first.lieu, 'CACHE-LOCAL-TEMOIN',
        reason: 'Q.4 : le lieu porte le marqueur écrit par ce test');
    expect(reunions.first.dateStr, dateStr,
        reason: 'Q.4 : la date de la réunion relue est celle du cache');
    expect(reunions.first.courses.length, 1,
        reason: 'Q.4 : la course de la réunion est relue');
    expect(reunions.first.courses.first.nom, 'PRIX DU CACHE LOCAL',
        reason: 'Q.4 : le contenu de la course est intact');

    // ════════════════════════════════════════════════════════════════════════
    //  Q.5 — L'ÉCHEC RÉSEAU N'A PAS EFFACÉ LA CONNAISSANCE VALIDE
    //
    //  Sous `flutter_test`, `_MockHttpOverrides` répond 400 : le cycle réel de
    //  `_doRefresh` se termine donc en `erreurServeur`. C'est ATTENDU, et cela
    //  rend la mesure utile : après un échec, `_reunions` doit être INTACT.
    // ════════════════════════════════════════════════════════════════════════
    expect(DataRefreshService.instance.derniereIssue,
        IssueChargement.erreurServeur,
        reason: 'Q.5 : le binding de test répond 400 à toute requête HTTP '
            'réelle — issue attendue');
    expect(DataRefreshService.instance.derniereTentativeReussie, isFalse,
        reason: 'Q.5 : l\'issue d\'échec n\'est pas présentée comme une '
            'réussite');
    expect(DataRefreshService.instance.reunions.length, 1,
        reason: 'Q.5 : l\'échec d\'actualisation n\'a PAS effacé les '
            'connaissances valides issues du cache');
    expect(DataRefreshService.instance.reunions.first.lieu,
        'CACHE-LOCAL-TEMOIN',
        reason: 'Q.5 : le contenu du cache est toujours là après l\'échec');

    // ════════════════════════════════════════════════════════════════════════
    //  Q.6 — L'ARBRE DE WIDGETS EST MONTÉ
    // ════════════════════════════════════════════════════════════════════════
    expect(find.byType(app.MainNavigation), findsOneWidget,
        reason: 'Q.6 : `main()` a bien appelé `runApp(const '
            'PronosticHippiqueApp())` et la navigation racine est montée');
    expect(find.byType(app.PronosticHippiqueApp), findsOneWidget,
        reason: 'Q.6 : la racine de production est l\'application réelle');

    // ════════════════════════════════════════════════════════════════════════
    //  Q.7 — ERREURS DE RENDU : CONSIGNÉES, JAMAIS MASQUÉES
    //
    //  L'assertion n'est PAS « aucune erreur » : elle est « aucune erreur
    //  d'une AUTRE nature qu'un débordement de RenderFlex ». Un débordement
    //  est une défaillance de CONTENU dans une boîte contrainte ; toute autre
    //  erreur (assertion, null, exception de build) fait échouer le test.
    // ════════════════════════════════════════════════════════════════════════
    for (final String e in erreursRendu) {
      debugPrint('[E10-L1-22 Q.7] erreur de rendu observée : $e');
    }
    debugPrint('[E10-L1-22 Q.7] nombre d\'erreurs de rendu : '
        '${erreursRendu.length}');

    final List<String> autresErreurs = erreursRendu
        .where((String e) => !e.contains('RenderFlex overflowed'))
        .toList();
    expect(autresErreurs, isEmpty,
        reason: 'Q.7 : SEULS des débordements de RenderFlex sont tolérés dans '
            'cette contre-épreuve ; toute autre erreur de rendu est une '
            'anomalie réelle et doit faire échouer le test. Observé : '
            '$autresErreurs');

    // ★★ BLOC 1 §4 (17/12/2026) — LA TOLÉRANCE DEVIENT INTERDICTION.
    //
    //   Ce test tolérait les débordements et se contentait de les consigner :
    //   c'était l'attitude correcte TANT QU'ILS N'ÉTAIENT PAS CORRIGÉS. Les
    //   trois débordements mesurés (2 px en bas, 118 px et 93 px à droite)
    //   étant désormais corrigés À LA CAUSE, la tolérance devient un angle
    //   mort : sans cette assertion, une réapparition passerait inaperçue.
    //   L'assertion est donc RENFORCÉE — jamais affaiblie.
    expect(erreursRendu, isEmpty,
        reason: '§4 : AUCUN débordement de rendu n\'est admissible depuis la '
            'correction. Observé : ${erreursRendu.map((String e) => e.length > 220 ? e.substring(0, 220) : e).toList()}');

    // ════════════════════════════════════════════════════════════════════════
    //  Q.8 — LE MÊME DÉBORDEMENT OU PAS EN SURFACE PORTRAIT RÉALISTE ?
    //
    //  Mesure, pas conclusion : on refait un rendu à la surface d'un téléphone
    //  portrait courant (1080×2340 @3 ⇒ 360×780 dp) et on CONSIGNE. Le test
    //  n'exige pas la disparition du débordement : il établit si oui ou non il
    //  subsiste hors de la surface par défaut 800×600. C'est ce qui permet de
    //  dire si le débordement est un artefact de la surface de test ou une
    //  défaillance qui atteindrait un appareil réel.
    // ════════════════════════════════════════════════════════════════════════
    final int avantPortrait = erreursRendu.length;
    tester.view.devicePixelRatio = 3.0;
    tester.view.physicalSize = const Size(1080, 2340);
    addTearDown(tester.view.reset);

    final FlutterExceptionHandler? ancien2 = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails details) {
      erreursRendu.add(details.toString().replaceAll('\n', ' '));
    };
    try {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    } finally {
      FlutterError.onError = ancien2;
    }

    final List<String> enPortrait =
        erreursRendu.sublist(avantPortrait);
    for (final String e in enPortrait) {
      debugPrint('[E10-L1-22 Q.8] en surface portrait : $e');
    }
    debugPrint('[E10-L1-22 Q.8] erreurs en surface portrait : '
        '${enPortrait.length}');

    // ★★ §4 : même renforcement en surface portrait RÉELLE (360×780 dp).
    expect(enPortrait, isEmpty,
        reason: '§4 : aucun débordement admissible sur une surface portrait '
            'réelle. Observé : ${enPortrait.map((String e) => e.length > 220 ? e.substring(0, 220) : e).toList()}');

    // ★ L'ARBRE SURVIT À LA SURFACE PORTRAIT : la navigation est toujours
    //   montée, aucune exception de construction n'est survenue.
    expect(find.byType(app.MainNavigation), findsOneWidget,
        reason: 'Q.8 : après changement de surface, l\'arbre reste monté');
  });
}
