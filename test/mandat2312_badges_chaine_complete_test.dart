// ═══════════════════════════════════════════════════════════════════════════
//  ★ MANDAT 23/12 — BADGES : CHAÎNE COMPLÈTE SUR LES QUATRE CONSOMMATEURS
//                       ARRÊTÉS PAR L'UTILISATEUR
//
//  CONSOMMATEURS DE RÉFÉRENCE (arbitrage définitif) :
//    1. `IaBadgesService.verifierTout`      → l'ATTRIBUTION ;
//    2. `profile_profil_tab.dart`           → l'AFFICHAGE PRINCIPAL ;
//    3. `widget_service.dart`               → l'AFFICHAGE DU NOMBRE ;
//    4. `coordinateur_resynchronisation_ram.dart` → COHÉRENCE mémoire/disque.
//
//  ── CE QUI EST VÉRIFIÉ ───────────────────────────────────────────────────
//    B1   Chaîne d'attribution : des seuils atteints donnent EXACTEMENT les
//         badges attendus, et AUCUN badge injustifié.
//    B2   Un âge d'IA INDÉTERMINÉ (`null`) n'attribue aucun badge d'ancienneté
//         — sans qu'aucun seuil ne soit modifié (30 / 180 / 365).
//    B3   Persistance : `ia_badges_v1` porte les identités ET les dates.
//    B4   Aucun doublon : rejouer `verifierTout` ne change ni le nombre ni
//         les dates de déblocage.
//    B5   Affichage principal (`ProfileProfilTab`) : le compteur « N/total »
//         rendu est EXACTEMENT `badgesDebloques.length` et le total catalogue.
//    B6   Affichage du nombre (`WidgetService`) : la charge envoyée au widget
//         natif porte « N badge(s) » = `badgesDebloques.length`.
//    B7   Redémarrage : `viderMemoirePourResetComplet()` puis `init()` relit
//         les mêmes badges, mêmes dates.
//    B8   Cohérence (`CoordinateurResynchronisationRam`) : RAM ≡ disque
//         (identités ET dates), y compris après remplacement du disque.
//    B9   Accord entre les quatre consommateurs : même N partout.
//    B10  Aucune perte de badge après resynchronisation.
//
//  ⚠️ AUCUN seuil, aucune condition d'attribution n'est modifié.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/providers/pmu_provider.dart';
import 'package:pronostic_hippique/services/coordinateur_resynchronisation_ram.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/ia_badges_service.dart';
import 'package:pronostic_hippique/services/ia_personality_service.dart';
import 'package:pronostic_hippique/services/ia_user_prefs_service.dart';
import 'package:pronostic_hippique/services/widget_service.dart';
import 'package:pronostic_hippique/widgets/profile/profile_profil_tab.dart';

import 'support/double_canal_file_notifs.dart';

// ─────────────────────────── Disque isolé ──────────────────────────────────

class _FakePathProvider extends PathProviderPlatform {
  _FakePathProvider(this.racine);
  final String racine;

  @override
  Future<String?> getTemporaryPath() async => racine;

  @override
  Future<String?> getApplicationDocumentsPath() async => racine;
}

// ─────────────────────────── Canal du widget natif ─────────────────────────

const MethodChannel _canalWidget =
    MethodChannel('com.racepredictor.predict/widget');

/// Charge réellement envoyée au widget natif par `updateWidget`.
late Map<String, String>? derniereChargeWidget;

void _installerCanalWidget() {
  derniereChargeWidget = null;
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_canalWidget, (MethodCall call) async {
    if (call.method == 'updateWidget') {
      derniereChargeWidget =
          Map<String, String>.from(call.arguments as Map<dynamic, dynamic>);
    }
    return true;
  });
}

void _retirerCanalWidget() {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_canalWidget, null);
}

// ─────────────────────────── Fixtures du widget ────────────────────────────

String _ddmmyyyy(DateTime d) => '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

/// Réunion d'une course À VENIR (heure = maintenant + 2 h), avec partants
/// analysables → `WidgetService.updateFromReunions` retient la course.
ZtReunion _reunionFuture() {
  final DateTime depart = DateTime.now().add(const Duration(hours: 2));
  final String hhmm =
      '${depart.hour.toString().padLeft(2, '0')}:${depart.minute.toString().padLeft(2, '0')}';
  final String dateStr = _ddmmyyyy(depart);

  final List<ZtPartant> partants = <ZtPartant>[
    for (int i = 1; i <= 6; i++)
      ZtPartant(
        numero: '$i',
        nom: 'CHEVAL_$i',
        driver: 'D$i',
        entraineur: 'E$i',
        proprietaire: 'P$i',
        gains: '10 000 €',
        record: "1'15\"0",
        musique: '1a 2a 3a',
        cote: '${2.0 + i}',
        ageSexe: '5H',
        scoreIA: 100.0 - i * 5.0,
        rang: i,
      ),
  ];

  return ZtReunion(
    code: 'R1',
    lieu: 'VINCENNES',
    discipline: 'Trot Attelé',
    dateStr: dateStr,
    courses: <ZtCourse>[
      ZtCourse(
        numCourse: 1,
        anchor: 'R1C1',
        nom: 'PRIX DES BADGES',
        heure: hhmm,
        distance: '2100',
        prix: '30 000 €',
        type: 'ATTELE',
        piste: 'GRANDE PISTE',
        categorie: 'CLASSE 2',
        isQuinte: false,
        isQuarte: false,
        pronosticZt: const <int>[],
        partants: partants,
        dateStr: dateStr,
      ),
    ],
  );
}

/// Adaptateur minimal : `ProfileProfilTab` exige un `provider` mais son
/// `build()` lit `PmuProvider` via `context.watch`.
class _ProfilAvecProviders extends StatelessWidget {
  const _ProfilAvecProviders();

  @override
  Widget build(BuildContext context) {
    return ProfileProfilTab(provider: context.watch<PmuProvider>());
  }
}

/// Monte le profil RÉEL et rend le texte « N/total » de la section Badges.
Future<void> _monterProfil(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(1200, 8000));
  final PmuProvider provider = PmuProvider();
  addTearDown(provider.dispose);
  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider<PmuProvider>.value(value: provider),
      ChangeNotifierProvider<DataRefreshService>.value(
          value: DataRefreshService.instance),
    ],
    child: const MaterialApp(
      home: Scaffold(body: _ProfilAvecProviders()),
    ),
  ));
  await tester.pump(const Duration(milliseconds: 200));
  await tester.pump(const Duration(milliseconds: 200));
}

Future<void> _demonter(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 100));
  await tester.binding.setSurfaceSize(null);
}

/// Le compteur « N/total » du bloc Badges du profil.
String? _compteurBadgesProfil(WidgetTester tester) {
  final RegExp motif = RegExp(r'^\d+/\d+$');
  for (final Text t in tester.widgetList<Text>(find.byType(Text))) {
    final String? d = t.data;
    if (d != null && motif.hasMatch(d)) return d;
  }
  return null;
}

Future<void> _viderToutBadges() async {
  IaBadgesService.instance.viderMemoirePourResetComplet();
  IaUserPrefsService.instance.viderMemoirePourResetComplet();
  await IaPersonalityService.init();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final IaBadgesService badges = IaBadgesService.instance;
  const int totalCatalogue = 25; // compte de `IaBadge(id:` du catalogue

  late Directory tmp;

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('badges_test_');
    PathProviderPlatform.instance = _FakePathProvider(tmp.path);
    SharedPreferences.setMockInitialValues(<String, Object>{
      'ia_poids_v3': json.encode(<String, Object>{
        'forme': 0.25, 'gains': 0.13, 'record': 0.10, 'cote': 0.08,
        'constance': 0.09, 'victoires': 0.04, 'discipline': 0.02,
        'distSpec': 0.08, 'jockey': 0.07, 'repos': 0.03, 'hippo': 0.04,
        'entraineur': 0.04, 'elo': 0.05, 'terrain': 0.05,
        'divergence': 0.04, 'poidsRel': 0.03, 'progression': 0.03,
        'mouvCote': 0.06, 'placeDepart': 0.03,
        'nbMisesAJour': 0, 'calibrationScore': 50.0,
        // ★ Les 4 sous-clés attendues par la vérification de cohérence
        //   (`coordinateur_resynchronisation_ram.dart`, « mémoire IA/poids[...] »).
        //   Sans elles, le coordinateur signale « RAM={} mais disque=null » et
        //   le bilan échoue — c'est la FIXTURE qui était incomplète, pas le
        //   service. Aucune règle n'est modifiée.
        'poidsParDiscipline': <String, dynamic>{},
        'nbJourneesAtypiquesParMois': <String, dynamic>{},
        'poidsIndices': <String, dynamic>{'pc': 0.4, 'pco': 0.35, 'pr': 0.25},
        'correlations': <String, dynamic>{},
      }),
      'ia_seuils_v1': json.encode(<String, Object>{}),
      'ia_precision_migrated_v3': true,
      'ia_precision_v2': json.encode(<String, Object>{}),
      'ia_stats_labels_v1': json.encode(<String, Object>{}),
      'ia_stats_types_v1': <String>[],
      'ia_journal_v2': <String>[],
      'user_predictions_v2': <String>[],
      'tracked_courses_v1': <String>[],
    });
    SharedPreferences.resetStatic();
    installerDoubleCanalFileNotifs(null);
    await _viderToutBadges();
    _installerCanalWidget();
  });

  tearDown(() async {
    _retirerCanalWidget();
    await _viderToutBadges();
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  Future<Map<String, dynamic>> mapDisqueBadges() async {
    final SharedPreferences sp = await SharedPreferences.getInstance();
    final String? brut = sp.getString('ia_badges_v1');
    if (brut == null || brut.isEmpty) return <String, dynamic>{};
    return json.decode(brut) as Map<String, dynamic>;
  }

  Set<String> idsEnRam() => badges.tousLesBadges
      .where((b) => b.estDebloque)
      .map((b) => b.id)
      .toSet();

  // ═══════════════════════════════════════════════════════════════════════
  //  B1 — CHAÎNE D'ATTRIBUTION : SEUILS EXACTS, AUCUN BADGE INJUSTIFIÉ
  // ═══════════════════════════════════════════════════════════════════════
  test('B1 — verifierTout : une analyse journée = premier regard SEUL, '
      'aucun badge injustifié', () async {
    await badges.verifierTout(
      nbCoursesAnalysees: 0,
      nbAnalysesJournees: 1,
      tauxReussite: 10,
      nbParisTotal: 0,
      nbParisGagnes: 0,
      gainsNets: 0,
      serieGagnante: 0,
      seriePerdante: 0,
      aGagneQuinte: false,
      aGagneOutsider: false,
      ageIaEnJours: 1,
      prenomPersonnalise: false,
      backtestingLance: false,
    );

    // ignore: avoid_print
    print('[B1] après 1 analyse : ${idsEnRam()}');
    expect(idsEnRam(), <String>{'premiere_analyse'},
        reason: '★ seul le seuil « ≥ 1 analyse journée » est atteint');

    // Seuils hauts tous atteints d'un coup → liste EXACTE.
    await badges.verifierTout(
      nbCoursesAnalysees: 300,
      nbAnalysesJournees: 100,
      tauxReussite: 75,
      nbParisTotal: 50,
      nbParisGagnes: 10,
      gainsNets: 500,
      serieGagnante: 10,
      seriePerdante: 3,
      aGagneQuinte: true,
      aGagneOutsider: true,
      ageIaEnJours: 365,
      prenomPersonnalise: true,
      backtestingLance: true,
    );

    final Set<String> fin = idsEnRam();
    // ignore: avoid_print
    print('[B1] après seuils hauts (${fin.length}) : $fin');
    expect(fin.length, totalCatalogue,
        reason: '★ tous les seuils atteints → tout le catalogue (25)');
    expect(fin, hasLength(25));

    await _viderToutBadges();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  B2 — ÂGE INDÉTERMINÉ (`null`) : AUCUN BADGE D'ANCIENNETÉ
  // ═══════════════════════════════════════════════════════════════════════
  test('B2 — ageIaEnJours null n\'attribue aucun badge d\'ancienneté ; '
      'les seuils 30 / 180 / 365 restent intacts', () async {
    Future<void> verifierAge(int? age) async {
      await _viderToutBadges();
      await badges.verifierTout(
        nbCoursesAnalysees: 0,
        nbAnalysesJournees: 0,
        tauxReussite: 0,
        nbParisTotal: 0,
        nbParisGagnes: 0,
        gainsNets: 0,
        serieGagnante: 0,
        seriePerdante: 0,
        aGagneQuinte: false,
        aGagneOutsider: false,
        ageIaEnJours: age,
        prenomPersonnalise: false,
        backtestingLance: false,
      );
      return;
    }

    await verifierAge(null);
    // ignore: avoid_print
    print('[B2] age=null -> ${idsEnRam()}');
    expect(idsEnRam(), isEmpty,
        reason: '★ un âge indéterminé ne franchit aucun seuil');

    await verifierAge(29);
    expect(idsEnRam(), isEmpty, reason: '★ 29 jours < 30');

    await verifierAge(30);
    expect(idsEnRam(), <String>{'ia_1mois'}, reason: '★ seuil 30 jours');

    await verifierAge(179);
    expect(idsEnRam(), <String>{'ia_1mois'}, reason: '★ 179 < 180');

    await verifierAge(180);
    expect(idsEnRam(), <String>{'ia_1mois', 'ia_6mois'});

    await verifierAge(364);
    expect(idsEnRam(), <String>{'ia_1mois', 'ia_6mois'});

    await verifierAge(365);
    expect(idsEnRam(), <String>{'ia_1mois', 'ia_6mois', 'ia_1an'});

    await _viderToutBadges();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  B3 — PERSISTANCE : IDENTITÉS ET DATES
  // ═══════════════════════════════════════════════════════════════════════
  test('B3 — la persistance porte les identités ET les dates de déblocage',
      () async {
    await badges.verifierTout(
      nbCoursesAnalysees: 0,
      nbAnalysesJournees: 1,
      tauxReussite: 0,
      nbParisTotal: 1,
      nbParisGagnes: 0,
      gainsNets: 0,
      serieGagnante: 0,
      seriePerdante: 0,
      aGagneQuinte: false,
      aGagneOutsider: false,
      ageIaEnJours: null,
      prenomPersonnalise: false,
      backtestingLance: false,
    );

    final Map<String, dynamic> disque = await mapDisqueBadges();
    // ignore: avoid_print
    print('[B3] disque : $disque');
    expect(disque.keys.toSet(), <String>{'premiere_analyse', 'premier_pari'});
    for (final String id in disque.keys) {
      expect(DateTime.tryParse(disque[id] as String? ?? ''), isNotNull,
          reason: '★ la date de « $id » doit être relisible');
    }
    expect(idsEnRam(), disque.keys.toSet(),
        reason: '★ RAM et disque portent les MÊMES identités');

    await _viderToutBadges();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  B4 — AUCUN DOUBLON : REJOUER NE CHANGE NI LE NOMBRE NI LES DATES
  // ═══════════════════════════════════════════════════════════════════════
  test('B4 — rejouer verifierTout deux fois : même nombre, mêmes dates',
      () async {
    Future<void> jouer() => badges.verifierTout(
          nbCoursesAnalysees: 100,
          nbAnalysesJournees: 10,
          tauxReussite: 60,
          nbParisTotal: 10,
          nbParisGagnes: 1,
          gainsNets: 100,
          serieGagnante: 0,
          seriePerdante: 0,
          aGagneQuinte: false,
          aGagneOutsider: false,
          ageIaEnJours: 30,
          prenomPersonnalise: false,
          backtestingLance: false,
        );

    await jouer();
    final Map<String, DateTime> dates1 = badges.instantaneDebloques;
    final Map<String, dynamic> disque1 = await mapDisqueBadges();
    // ignore: avoid_print
    print('[B4] 1er passage : ${dates1.length} badges');

    await Future<void>.delayed(const Duration(milliseconds: 20));
    await jouer();
    await jouer();

    final Map<String, DateTime> dates2 = badges.instantaneDebloques;
    final Map<String, dynamic> disque2 = await mapDisqueBadges();
    // ignore: avoid_print
    print('[B4] 3e passage : ${dates2.length} badges');
    expect(dates2.length, dates1.length,
        reason: '★ aucun doublon : le nombre ne bouge pas');
    expect(dates2.keys.toSet(), dates1.keys.toSet());
    expect(disque2.length, disque1.length);
    for (final String id in dates1.keys) {
      expect(dates2[id], dates1[id],
          reason: '★ la date de « $id » ne doit pas être réécrite');
    }

    await _viderToutBadges();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  B5 — AFFICHAGE PRINCIPAL : ProfileProfilTab « N/total »
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets('B5 — ProfileProfilTab affiche « N/25 » = badgesDebloques.length',
      (tester) async {
    await tester.runAsync(() async {
      await badges.verifierTout(
        nbCoursesAnalysees: 0,
        nbAnalysesJournees: 1,
        tauxReussite: 0,
        nbParisTotal: 1,
        nbParisGagnes: 1,
        gainsNets: 0,
        serieGagnante: 0,
        seriePerdante: 0,
        aGagneQuinte: false,
        aGagneOutsider: false,
        ageIaEnJours: null,
        prenomPersonnalise: false,
        backtestingLance: false,
      );
    });

    final int n = badges.badgesDebloques.length;
    // ignore: avoid_print
    print('[B5] badgesDebloques.length=$n');

    await tester.runAsync(() => _monterProfil(tester));
    final String? compteur = _compteurBadgesProfil(tester);
    // ignore: avoid_print
    print('[B5] compteur affiché=$compteur (attendu $n/$totalCatalogue)');
    expect(compteur, '$n/$totalCatalogue',
        reason: '★ le compteur rendu doit être EXACTEMENT '
            'badgesDebloques.length / total catalogue');
    expect(compteur, '3/$totalCatalogue');

    // Un badge de plus → le profil se rafraîchit par son listener.
    await tester.runAsync(() async {
      await badges.debloquer('analyse_10');
    });
    await tester.pump(const Duration(milliseconds: 50));
    final String? apres = _compteurBadgesProfil(tester);
    // ignore: avoid_print
    print('[B5] après un badge de plus=$apres');
    expect(apres, '4/$totalCatalogue');

    await tester.runAsync(() => _demonter(tester));
    await _viderToutBadges();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  B6 — AFFICHAGE DU NOMBRE : WidgetService → widget natif
  // ═══════════════════════════════════════════════════════════════════════
  test('B6 — WidgetService envoie au widget natif « N badge(s) » = '
      'badgesDebloques.length', () async {
    await badges.verifierTout(
      nbCoursesAnalysees: 0,
      nbAnalysesJournees: 1,
      tauxReussite: 0,
      nbParisTotal: 0,
      nbParisGagnes: 0,
      gainsNets: 0,
      serieGagnante: 0,
      seriePerdante: 0,
      aGagneQuinte: false,
      aGagneOutsider: false,
      ageIaEnJours: null,
      prenomPersonnalise: false,
      backtestingLance: false,
    );
    expect(badges.badgesDebloques.length, 1);

    await WidgetService.instance.updateFromReunions(<ZtReunion>[_reunionFuture()]);
    // ignore: avoid_print
    print('[B6] charge widget : ${derniereChargeWidget?['widget_ia_badges']}');
    expect(derniereChargeWidget, isNotNull,
        reason: '★ le canal doit avoir reçu updateWidget');
    expect(derniereChargeWidget!['widget_ia_badges'], '1 badge',
        reason: '★ 1 badge → « 1 badge »');

    // Un second badge → pluriel.
    await badges.debloquer('premier_pari');
    await WidgetService.instance.updateFromReunions(<ZtReunion>[_reunionFuture()]);
    // ignore: avoid_print
    print('[B6] 2 badges : ${derniereChargeWidget?['widget_ia_badges']}');
    expect(derniereChargeWidget!['widget_ia_badges'], '2 badges');

    await _viderToutBadges();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  B7 — REDÉMARRAGE : MÊMES BADGES, MÊMES DATES
  // ═══════════════════════════════════════════════════════════════════════
  test('B7 — après redémarrage (vider RAM + init) : mêmes badges, mêmes dates',
      () async {
    await badges.verifierTout(
      nbCoursesAnalysees: 100,
      nbAnalysesJournees: 10,
      tauxReussite: 60,
      nbParisTotal: 10,
      nbParisGagnes: 1,
      gainsNets: 100,
      serieGagnante: 0,
      seriePerdante: 0,
      aGagneQuinte: false,
      aGagneOutsider: false,
      ageIaEnJours: 30,
      prenomPersonnalise: false,
      backtestingLance: false,
    );
    final Map<String, DateTime> avant = badges.instantaneDebloques;
    expect(avant, isNotEmpty);

    // Redémarrage : la RAM est vidée SANS toucher au disque, puis `init()`
    // relit le stockage (comme au démarrage de l'application).
    badges.viderMemoirePourResetComplet();
    expect(badges.nbDebloques, 0);
    await IaBadgesService.init();

    final Map<String, DateTime> apres = badges.instantaneDebloques;
    // ignore: avoid_print
    print('[B7] avant=${avant.length} apres=${apres.length}');
    expect(apres.keys.toSet(), avant.keys.toSet(),
        reason: '★ aucune perte, aucun ajout au redémarrage');
    for (final String id in avant.keys) {
      expect(apres[id], avant[id],
          reason: '★ la date de « $id » survit au redémarrage');
    }

    await _viderToutBadges();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  B8 — COHÉRENCE MEMOIRE/DISQUE : CoordinateurResynchronisationRam
  // ═══════════════════════════════════════════════════════════════════════
  test('B8 — le coordinateur remplace la RAM par le disque : '
      'identités ET dates, ni doublon ni perte', () async {
    // État A en RAM et sur le disque.
    await badges.debloquer('analyse_10');
    expect(badges.nbDebloques, 1);

    // Restauration d'un disque d'état B (deux autres badges).
    final SharedPreferences sp = await SharedPreferences.getInstance();
    await sp.setString(
      'ia_badges_v1',
      json.encode(<String, String>{
        'serie_3': '2025-06-01T09:00:00.000',
        'serie_5': '2025-06-02T09:00:00.000',
      }),
    );

    final BilanResynchronisation bilan =
        await CoordinateurResynchronisationRam.instance
            .resynchroniser(motif: 'mandat2312-B8');

    final Set<String> ids = idsEnRam();
    final Map<String, DateTime> dates = badges.instantaneDebloques;
    // ignore: avoid_print
    print('[B8] après resynchronisation : $ids bilanReussi=${bilan.reussi}');

    expect(bilan.reussi, isTrue);
    expect(ids, <String>{'serie_3', 'serie_5'},
        reason: '★ la RAM reflète le disque restauré, sans l\'ancien badge');
    expect(dates['serie_3'], DateTime(2025, 6, 1, 9));
    expect(dates['serie_5'], DateTime(2025, 6, 2, 9));

    // Une seconde resynchronisation sur le MÊME état ne perd rien et
    // n'émet aucun avertissement de divergence de badges.
    final BilanResynchronisation bilan2 =
        await CoordinateurResynchronisationRam.instance
            .resynchroniser(motif: 'mandat2312-B8-2');
    // ignore: avoid_print
    print('[B8] 2e passage avertissements=${bilan2.avertissements}');
    expect(idsEnRam(), <String>{'serie_3', 'serie_5'});
    expect(
      bilan2.avertissements.where((String a) => a.startsWith('badges:')),
      isEmpty,
      reason: '★ RAM ≡ disque : aucune divergence de badges signalée',
    );

    await _viderToutBadges();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  B9/B10 — ACCORD DES QUATRE CONSOMMATEURS ET AUCUNE PERTE
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets('B9/B10 — les quatre consommateurs annoncent le MÊME N, '
      'après attribution puis resynchronisation', (tester) async {
    await tester.runAsync(() async {
      await badges.verifierTout(
        nbCoursesAnalysees: 0,
        nbAnalysesJournees: 1,
        tauxReussite: 0,
        nbParisTotal: 1,
        nbParisGagnes: 1,
        gainsNets: 0,
        serieGagnante: 0,
        seriePerdante: 0,
        aGagneQuinte: false,
        aGagneOutsider: false,
        ageIaEnJours: null,
        prenomPersonnalise: false,
        backtestingLance: false,
      );
    });

    final int n1 = badges.badgesDebloques.length;
    final Set<String> ids1 = idsEnRam();

    // 2) Affichage principal.
    await tester.runAsync(() => _monterProfil(tester));
    final String? compteur = _compteurBadgesProfil(tester);

    // 3) Affichage du nombre.
    await tester.runAsync(() async {
      await WidgetService.instance
          .updateFromReunions(<ZtReunion>[_reunionFuture()]);
    });
    final String? widgetBadges = derniereChargeWidget?['widget_ia_badges'];

    // 4) Cohérence mémoire/disque.
    final BilanResynchronisation bilan =
        await tester.runAsync(() => CoordinateurResynchronisationRam.instance
            .resynchroniser(motif: 'mandat2312-B9')) as BilanResynchronisation;

    // ignore: avoid_print
    print('[B9] N=$n1 profil=$compteur widget=$widgetBadges '
        'bilanReussi=${bilan.reussi}');

    expect(compteur, '$n1/$totalCatalogue');
    expect(widgetBadges, n1 > 1 ? '$n1 badges' : '$n1 badge');
    expect(bilan.reussi, isTrue);
    expect(idsEnRam(), ids1, reason: '★ B10 : aucune perte après resynchro');
    expect(badges.badgesDebloques.length, n1);

    await tester.runAsync(() => _demonter(tester));
    await _viderToutBadges();
  });
}
