// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 3 — §3.1 A02-4 : FIGEAGE RÉEL + PANNE 503 + RETRAIT + TOP5
//
//  TÉMOIN AUTONOME. Il est volontairement SÉPARÉ du fichier groupé
//  `bloc3_lot3_a02_conseil_accueil_test.dart` : mettre le singleton
//  `DataRefreshService` et sa chaîne de figeage dans un fichier partagé
//  provoque une pollution du stockage simulé (`premium_widgets_selection_
//  jour_v1` laissé sur le disque simulé par le témoin précédent), ce qui
//  faisait échouer l'assertion « HARNAIS : aucune sélection n'est préremplie ».
//
//  CAUSE ATTESTÉE DU BLOCAGE PRÉCÉDENT (harnais archivé) :
//    Le témoin antérieur ouvrait `tester.runAsync(...)` et y appelait
//    `attendreTachesEnVol()`. Sous `testWidgets`, la zone `FakeAsync` ne fait
//    avancer les `Timer` que par `tester.pump(Duration)` ; une boucle
//    `Future.wait` sous `runAsync` ne se dénoue donc jamais → blocage à vie
//    (mesuré > 5 min avant arrêt par signal).
//
//  MÉTHODE QUI REND LA MAIN (mesurée en ~2 s) :
//    ①  Toute l'initialisation (cache / prefs / Alert) dans la MÊME zone
//        `testWidgets` — aucun `runAsync`.
//    ②  `MockClient` sous `http.runWithClient` DIRECTEMENT.
//    ③  Attente par BOUCLE BORNÉE de `tester.pump` sur
//        `DataRefreshService.loading` (80 × 100 ms).
//    ④  Aucun `attendreTachesEnVol()`, aucun drain bloquant, aucune
//        modification de la production.
//
//  ⚠️ FICHIER DE TEST UNIQUEMENT. Réseau substitué (`MockClient`).
//     Chemin de production traversé : restauration du cache local →
//     DataRefreshService.init → ZoneTurfService (HTTP 503) →
//     deciderOuLire → HomeScreen monté (minuteur 2 s de la bulle matinale)
//     → premium_widgets_selection_jour_v1 → reAnalyserCourse → rechargement
//     mémoire → remontage.
//
//  ⚠️ Le remontage Flutter + `recharger()` n'est PAS un redémarrage Android
//     réel : la preuve est nommée « remontage + rechargement mémoire ».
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
import 'package:pronostic_hippique/services/ia_memory_models.dart'
    show SelectionWidgetPremiumDuJour;
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/decision_persistee_course.dart'
    show deciderOuLire, DecisionCourse;
import 'package:pronostic_hippique/services/zone_turf_service.dart';
import 'package:pronostic_hippique/utils/premium_utils.dart'
    show typePariEtNumerosPourCourse;
import 'package:pronostic_hippique/widgets/ia/ligne_double_compacte.dart';

import 'support/double_canal_file_notifs.dart';
import 'support/double_emission_notifs.dart';

// ─────────────────────────────── Outils ────────────────────────────────────

String _fmt(DateTime d) => '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

/// Clé de cache local du jour : `cache_reunions_<jjmmaaaa>`.
String _cleCache() => 'cache_reunions_${_fmt(DateTime.now())}';

/// Préférences de base de l'apprentissage IA (aucune fiche T0 n'est semée).
Map<String, Object> _prefsBase() => <String, Object>{
      'ia_precision_migrated_v3': true,
      'ia_poids_v3': json.encode(<String, dynamic>{
        'forme': 0.25,
        'gains': 0.13,
        'record': 0.10,
        'nbMisesAJour': 0,
        'calibrationScore': 50.0,
      }),
      'ia_seuils_v1': json.encode(<String, Object>{}),
      'ia_precision_v2': json.encode(<String, Object>{}),
      'ia_stats_labels_v1': json.encode(<String, Object>{}),
      'ia_stats_types_v1': <String>[],
      'ia_journal_v2': <String>[],
    };

/// Un partant synthétique. `rang: num` fixe le classement IA (1 → 6).
ZtPartant _pSon(int num, double score, String cote) => ZtPartant(
      numero: '$num',
      nom: 'CHEVAL_$num',
      driver: 'DRIVER_$num',
      entraineur: 'ENTRAINEUR_$num',
      proprietaire: 'PROPRIETAIRE_$num',
      gains: '100000',
      record: '1\'12"0',
      musique: '1a2a3a1a5a',
      cote: cote,
      ageSexe: 'H5',
      scoreIA: score,
      rang: num,
    );

/// Fixture POSITIVE validée : six partants, scores [88,70,62,55,48,42],
/// cotes ['2.5','9','12','15','20','25'], offre `E_SIMPLE_GAGNANT`.
/// `deciderOuLire` y rend « Simple Gagnant » et le n°1, sans fiche T0.
ZtCourse _courseFavoriNetSix({required String dateStr}) {
  const List<double> scores = <double>[88, 70, 62, 55, 48, 42];
  const List<String> cotes = <String>['2.5', '9', '12', '15', '20', '25'];

  final List<ZtPartant> partants = <ZtPartant>[
    for (int i = 0; i < 6; i++)
      _pSon(i + 1, scores[i], cotes[i]),
  ];

  return ZtCourse(
    numCourse: 1,
    anchor: 'R1C1',
    nom: 'PRIX A02-4',
    heure: '15:15',
    distance: '2850',
    prix: '60000',
    type: 'Attelé',
    piste: 'Grande piste',
    categorie: 'D',
    isQuinte: false,
    isQuarte: false,
    pronosticZt: const <int>[1, 2, 3],
    partants: partants,
    dateStr: dateStr,
    nombreDeclaresPartants: 6,
    offreParisPmu: const <String>['E_SIMPLE_GAGNANT'],
  );
}

// ───────────────────────────── Réseau simulé ───────────────────────────────

/// Panne HTTP 503 du programme PMU : toute requête est servie en erreur 503
/// et son URI est enregistrée pour un contrôle STRICT.
http.Client _clientPanne503(List<Uri> uris) => MockClient((http.Request r) async {
      uris.add(r.url);
      return http.Response(
        jsonEncode(<String, Object?>{'message': 'indisponible (panne simulée 503)'}),
        503,
        headers: const <String, String>{'content-type': 'application/json'},
      );
    });

/// Semer le cache local du jour et le lire SOUS PANNE 503 — en zone NORMALE
/// de `testWidgets` : aucune `runAsync`, aucun `attendreTachesEnVol`.
Future<void> _semerCacheEtLireEnPanne503(
    WidgetTester tester, ZtCourse course) async {
  final DateTime maintenant = DateTime.now();
  final String cle = _cleCache();
  final ZtReunion reunion = ZtReunion(
    code: 'R1',
    lieu: 'VINCENNES',
    discipline: 'Plat',
    dateStr: course.dateStr,
    courses: <ZtCourse>[course],
  );

  SharedPreferences.setMockInitialValues(<String, Object>{
    ..._prefsBase(),
    cle: json.encode(<Object?>[reunion.toJson()]),
    '${cle}_ts': maintenant.millisecondsSinceEpoch,
  });

  // DEUX doubles de canal, puis remise à zéro de la chaîne de fichiers.
  installerDoubleCanalFileNotifs(null);
  DoubleEmissionNotifs().installer();
  AlertService.instance.reinitialiserChaineFilePourTest();

  ZoneTurfService.viderCachePourResetComplet();
  DataRefreshService.instance.viderMemoirePourResetComplet();
  await IaMemoryService.instance.recharger();
  await AlertService.instance.recharger();

  final List<Uri> uris = <Uri>[];
  await http.runWithClient(() async {
    await DataRefreshService.init();
    // ★ BOUCLE BORNÉE de `pump` sur `loading` : pas de drain bloquant.
    for (var i = 0; i < 80 && DataRefreshService.instance.loading; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }, () => _clientPanne503(uris));

  final String dateStr = course.dateStr;
  final List<Uri> imprevues = uris
      .where((Uri u) =>
          u.host != 'turfinfo.api.pmu.fr' ||
          u.path != '/rest/client/7/programme/$dateStr' ||
          u.queryParameters['specialisation'] != 'INTERNET')
      .toList();
  debugPrint('[URLS A02-4] ${uris.map((Uri u) => u.toString()).toList()}');

  expect(imprevues, isEmpty,
      reason: 'HARNAIS : aucune URI imprévue n\'est appelée (reçu : '
          '${uris.map((Uri u) => u.toString()).toList()})');
  expect(uris, isNotEmpty,
      reason: 'HARNAIS : le programme PMU a bien été demandé (panne simulée)');
  expect(DataRefreshService.instance.loading, isFalse,
      reason: 'HARNAIS : le chargement est TERMINÉ (boucle bornée sortie)');
  expect(DataRefreshService.instance.derniereIssue?.name, 'erreurServeur',
      reason: 'HARNAIS : le 503 est qualifié `erreurServeur`');
  expect(DataRefreshService.instance.reunions.length, 1,
      reason: '★ la panne 503 CONSERVE le cache local (1 réunion)');

  debugPrint('[MESURE A02-4] panne 503 → '
      'uris=${uris.map((Uri u) => '${u.host}${u.path}').toList()} '
      'imprevues=${imprevues.length} '
      'issue=${DataRefreshService.instance.derniereIssue?.name} '
      'reunions=${DataRefreshService.instance.reunions.length} '
      'loading=${DataRefreshService.instance.loading}');
}

/// Montage de `HomeScreen` en zone NORMALE : le minuteur de 2 s de
/// `_declencherBulleMatinale()` s'exécute réellement au `pump(2 s)`.
Future<void> _monterAccueilZoneNormale(WidgetTester tester) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = const Size(900, 4000);
  addTearDown(tester.view.reset);

  final void Function(FlutterErrorDetails)? ancien = FlutterError.onError;
  FlutterError.onError = (FlutterErrorDetails d) {
    if (d.toString().contains('overflowed')) return;
    ancien?.call(d);
  };
  try {
    await tester.pumpWidget(MultiProvider(
      providers: <ChangeNotifierProvider<ChangeNotifier>>[
        ChangeNotifierProvider<DataRefreshService>.value(
            value: DataRefreshService.instance),
        ChangeNotifierProvider<NavigationNotifier>(
            create: (_) => NavigationNotifier()),
        ChangeNotifierProvider<AlertService>.value(
            value: AlertService.instance),
      ],
      child: const MaterialApp(home: HomeScreen()),
    ));
  } finally {
    FlutterError.onError = ancien;
  }
}

/// Textes de la carte « Conseil IA du Jour » uniquement.
/// Ancrage : le badge `🧠 SÉLECTION IA`, remonté jusqu'à son ancêtre
/// `Container` de carte portant le dégradé `0xFF1A1A3A → 0xFF0D1B2A`.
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

// ═══════════════════════════════════════════════════════════════════════════
//  LE TÉMOIN
// ═══════════════════════════════════════════════════════════════════════════

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ═══════════════════════════════════════════════════════════════════════
  //  A02-4 — CONCORDANCE DU TYPE DE PARI ET DES NUMÉROS PERSISTÉS
  //          (recommandation POSITIVE), RETRAIT APRÈS FIGEAGE, REMONTAGE
  //
  //  MÉTHODE (validée indépendamment sur le code du LOT 2 livré) :
  //   ①  Aucune fiche T0 n'est imposée : on ne remplace pas une abstention
  //       réelle par un `typePariConseille` choisi à la main.
  //   ②  Fixture positive validée : scores [88,70,62,55,48,42],
  //       cotes ['2.5','9','12','15','20','25'], offre ['E_SIMPLE_GAGNANT'].
  //   ③  Course chargée par le mécanisme RÉEL de restauration du cache
  //       `cache_reunions_<jour>` + son timestamp, sérialisée par
  //       `ZtReunion.toJson()`.
  //   ④  Panne HTTP 503 du programme PMU, URI contrôlées strictement : le
  //       mécanisme existant CONSERVE le cache et ne crée AUCUNE fiche T0
  //       concurrente (sortie avant `_enregistrerPronosticsAuto`).
  //   ⑤  `deciderOuLire` rend `instantSansFiche` + « Simple Gagnant » + n°1.
  //   ⑥  HomeScreen monté dans la zone NORMALE de `testWidgets` : le minuteur
  //       de 2 s de `_declencherBulleMatinale()` s'exécute réellement ; on
  //       sonde la clé `premium_widgets_selection_jour_v1` — SANS
  //       `tester.runAsync` et SANS démonter l'accueil avant le figeage.
  //   ⑦  Sélection relue, puis `reAnalyserCourse` de PRODUCTION avec
  //       `retraits: [1]` et `statutsOfficiels: {1: 'NON_PARTANT'}`.
  //   ⑧  Exclusion du n°1 du classement actif ET conservation intégrale de la
  //       sélection historique ; rechargement mémoire, remontage, revérification.
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets(
      'A02-4 — figeage réel, recalcul réel après retrait : le type de pari et '
      'les numéros persistés concordent avec l\'autorité commune, le cheval '
      'sorti n\'est pas republié, la capture historique reste intacte et la '
      'profondeur comparative du comparatif est de CINQ rangs (TOP5)',
      (WidgetTester tester) async {
    final DateTime maintenant = DateTime.now();
    final String dateStr = _fmt(maintenant);
    final String dateKey =
        '${maintenant.year}-${maintenant.month.toString().padLeft(2, '0')}-${maintenant.day.toString().padLeft(2, '0')}';
    final String courseKeyAttendue = 'R1C1_$dateStr';

    // ── ③ + ④ : cache local du jour + panne HTTP 503 du programme ────────
    //   ⚠️ AUCUN `SharedPreferences.getInstance()` avant cette étape : dans un
    //      fichier autonome, aucun mock n'existe encore et l'await ne se
    //      dénouerait jamais sous `FakeAsync`. Le mock est posé PAR
    //      `_semerCacheEtLireEnPanne503` (via `setMockInitialValues`).
    await _semerCacheEtLireEnPanne503(
        tester, _courseFavoriNetSix(dateStr: dateStr));

    final SharedPreferences prefs = await SharedPreferences.getInstance();

    final ZtReunion reunion = DataRefreshService.instance.reunions.first;
    final ZtCourse course = reunion.courses.first;

    // ── ⑤ L'autorité commune statue POSITIVEMENT, sans aucune fiche T0 ───
    final DecisionCourse decision = deciderOuLire(course: course);
    final String typeAutorite = decision.recommandation.typePari;
    final ({String tp, List<String> nums}) autorite =
        typePariEtNumerosPourCourse(course);
    debugPrint('[MESURE A02-4] autorité → origine=${decision.origine.name} '
        'type="$typeAutorite" tp="${autorite.tp}" nums=${autorite.nums} '
        'actifs=${course.partantsParRangIA.map((p) => p.numero).toList()} '
        'offre=${course.offreParisPmu} quinte=${course.isQuinte} '
        'dateStr=${course.dateStr}');

    expect(decision.pronostic, isNull,
        reason: 'HARNAIS : la panne 503 n\'a créé AUCUNE fiche T0 concurrente');
    expect(decision.origine.name, 'instantSansFiche',
        reason: 'HARNAIS : aucune décision persistée — la décision est '
            'd\'instant, et elle est dite comme telle');
    expect(typeAutorite, 'Simple Gagnant',
        reason: 'HARNAIS : la fixture validée produit une recommandation '
            'POSITIVE (sinon ce témoin ne mesure rien)');
    expect(autorite.nums, <String>['1'],
        reason: 'HARNAIS : le numéro retenu par l\'autorité est le n°1');
    expect(course.partantsParRangIA.map((p) => p.numero).toList(),
        <String>['1', '2', '3', '4', '5', '6'],
        reason: 'HARNAIS : six chevaux actifs, classés de 1 à 6');

    // HARNAIS : rien n'est encore figé avant le montage.
    expect(prefs.getString('premium_widgets_selection_jour_v1'), isNull,
        reason: 'HARNAIS : aucune sélection n\'est préremplie par le test');

    // ── ⑥ Le parcours réel de l'accueil FIGE la sélection du jour ────────
    //   Zone normale de `testWidgets` : le minuteur de 2 s s'exécute.
    //   AUCUNE sélection n'est préremplie ; on ne démonte pas l'accueil.
    await _monterAccueilZoneNormale(tester);
    await tester.pump();

    // ★ PROFONDEUR COMPARATIVE — indépendante du pari réellement sélectionné
    //   (« Simple Gagnant » ici) : la consigne exige CINQ rangs affichables.
    final List<int> profondeurs = tester
        .widgetList<LigneDoubleCompacte>(find.byType(LigneDoubleCompacte))
        .map((LigneDoubleCompacte w) => w.nombreAffiche)
        .toList();
    debugPrint('[MESURE A02-4] TOP5 ACCUEIL type=Simple Gagnant '
        'profondeurs=$profondeurs');

    // ── Séquence EXACTE de la méthode validée : deux frames, dont celle qui
    //    fait échoir le minuteur de 2 s de `_declencherBulleMatinale()`.
    await tester.pump(const Duration(seconds: 2));
    for (var i = 0;
        i < 80 && prefs.getString('premium_widgets_selection_jour_v1') == null;
        i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final String? brut = prefs.getString('premium_widgets_selection_jour_v1');
    debugPrint('[MESURE A02-4] disque → '
        'premium_widgets_selection_jour_v1=${brut == null ? 'ABSENT' : 'PRÉSENT'}');
    expect(brut, isNotNull,
        reason: '★ le parcours réel a ÉCRIT `premium_widgets_selection_jour_v1` '
            'pour conseilJour (aucune sélection n\'était préremplie)');

    final Map<String, dynamic> tous =
        Map<String, dynamic>.from(jsonDecode(brut!) as Map);
    final Map<String, dynamic> fige =
        Map<String, dynamic>.from((tous[dateKey] as Map)['conseilJour'] as Map);

    // ── ⑦ Concordance des données RÉELLEMENT PERSISTÉES ──────────────────
    final String typePersiste = fige['typePari'] as String? ?? '';
    final List<String> numsPersistes =
        List<String>.from(fige['numeros'] as List? ?? const <Object?>[])
            .map((Object? e) => '$e')
            .toList();
    debugPrint('[MESURE A02-4] persisté → courseKey=${fige['courseKey']} '
        'type="$typePersiste" nums=$numsPersistes '
        'nomCourse=${fige['nomCourse']} createdAt=${fige['createdAt']} '
        'dateKey=${fige['dateKey']}');

    expect(fige['courseKey'], courseKeyAttendue,
        reason: '★ la clé de course persistée est celle de la course réelle');
    expect(fige['dateKey'], dateKey);
    expect(fige['sourceWidget'], 'conseilJour');
    expect(fige['createdAt'], isNotEmpty,
        reason: '★ la capture figée PORTE son instant de création');
    expect(typePersiste, typeAutorite,
        reason: '★ le type de pari PERSISTÉ doit être celui de l\'autorité '
            'commune (persisté="$typePersiste", autorité="$typeAutorite")');
    expect(numsPersistes, autorite.nums,
        reason: '★ les numéros PERSISTÉS doivent être ceux de l\'autorité '
            '(persistés=$numsPersistes, autorité=${autorite.nums})');

    // Concordance avec ce qui est AFFICHÉ
    final List<String> textesAvant = _textesConseilIA(tester);
    expect(textesAvant, isNotEmpty,
        reason: 'TÉMOIN : la carte Conseil IA est rendue');
    expect(textesAvant.contains('PRIX A02-4'), isTrue,
        reason: '★ la carte affiche la course dont la sélection est figée');

    // ── ⑧ RETRAIT APRÈS FIGEAGE par le RECALCUL DE PRODUCTION ────────────
    //   Aucune réécriture du disque par le test : c'est `reAnalyserCourse`
    //   qui retire le partant, via les arguments de production.
    bool? recalcul;
    Object? erreurRecalcul;
    void lancerRecalcul() {
      DataRefreshService.instance
          .reAnalyserCourse(
            courseKey: courseKeyAttendue,
            course: course,
            codeReunionSource: reunion.code,
            retraits: const <int>[1],
            statutsOfficiels: const <int, String>{1: 'NON_PARTANT'},
          )
          .then((bool v) {
        recalcul = v;
      }, onError: (Object e) {
        erreurRecalcul = e;
      });
    }

    lancerRecalcul();
    for (var i = 0; i < 80 && recalcul == null && erreurRecalcul == null; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    debugPrint('[MESURE A02-4] reAnalyserCourse → $recalcul '
        'erreur=$erreurRecalcul');
    expect(erreurRecalcul, isNull);
    expect(recalcul, isTrue,
        reason: '★ le recalcul de production a EU LIEU et la course a été '
            'réinjectée en RAM');

    final ZtCourse courseApres = DataRefreshService.instance.reunions
        .firstWhere((ZtReunion r) => r.code == 'R1')
        .courses
        .firstWhere((ZtCourse c) => c.numCourse == 1);
    final List<String> actifsApres =
        courseApres.partantsParRangIA.map((ZtPartant p) => p.numero).toList();
    final ZtPartant un =
        courseApres.partants.firstWhere((ZtPartant p) => p.numInt == 1);
    debugPrint('[MESURE A02-4] après recalcul → actifs=$actifsApres '
        'n°1 statut=${un.statutPmu} horsCourse=${un.estHorsCourse}');

    expect(actifsApres, <String>['2', '3', '4', '5', '6'],
        reason: '★ le n°1 retiré est EXCLU du classement actif');
    expect(un.estHorsCourse, isTrue,
        reason: '★ le mécanisme de production marque bien le n°1 hors course');

    // Conservation INTÉGRALE de la sélection historique
    final String figeApresBrut =
        prefs.getString('premium_widgets_selection_jour_v1')!;
    expect(figeApresBrut, brut,
        reason: '★ la capture figée N\'EST PAS réécrite par le retrait');

    // ── ⑨ RECHARGEMENT MÉMOIRE + REMONTAGE (pas un redémarrage Android) ──
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 50));

    await IaMemoryService.instance.recharger();
    final Map<String, SelectionWidgetPremiumDuJour> relu =
        await IaMemoryService.instance
            .chargerSelectionsWidgetsPremiumDuJour(DateTime.now());
    debugPrint('[MESURE A02-4] après rechargement → '
        'sources=${relu.keys.toList()} '
        'conseilJour=${relu['conseilJour']?.typePari} '
        '${relu['conseilJour']?.numeros}');
    expect(relu.containsKey('conseilJour'), isTrue,
        reason: '★ la sélection figée survit au rechargement mémoire');
    expect(relu['conseilJour']!.numeros, numsPersistes,
        reason: '★ les numéros relus sont ceux persistés');
    expect(relu['conseilJour']!.typePari, typePersiste);

    await _monterAccueilZoneNormale(tester);
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 5));
    final List<String> textesRemonte = _textesConseilIA(tester);
    debugPrint('[MESURE A02-4] textes carte après remontage = $textesRemonte');
    expect(textesRemonte, isNotEmpty,
        reason: 'TÉMOIN : la carte Conseil IA est rendue après remontage');
    expect(textesRemonte.any((String t) => t == 'CHEVAL_1'), isFalse,
        reason: '★ après remontage, le cheval sorti n\'est PAS republié comme '
            'partant classé sous prétexte de la capture antérieure');
    expect(textesRemonte.contains('CHEVAL_2'), isTrue,
        reason: '★ le classement affiché est celui des partants ACTIFS '
            '(CHEVAL_2 en tête)');
    expect(textesRemonte.contains('PRIX A02-4'), isTrue,
        reason: '★ la carte désigne toujours la même course');

    // ★ TOP5 — la profondeur comparative ne dépend PAS du pari conseillé :
    //   « Simple Gagnant » (1 numéro joué) affiche néanmoins CINQ rangs.
    expect(profondeurs, <int>[5],
        reason: '★ la profondeur comparative de l\'accueil est de CINQ rangs, '
            'indépendamment du pari réellement sélectionné (mesuré : '
            '$profondeurs)');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 100));
    // ★ Fin du TÉMOIN AUTONOME : `dispose()` annule le minuteur périodique
    //   de 15 min armé par `DataRefreshService.init()` (sinon `!timersPending`
    //   échoue à la sortie). Ce fichier est isolé, donc ce dispose ne peut pas
    //   s'exécuter au milieu d'une suite réutilisant le singleton.
    CoteTrackerService.instance.arreter();
    DataRefreshService.instance.dispose();
  });
}
