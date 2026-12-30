// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 3 — A18 : CONCORDANCE DU TYPE DE PARI SUR TOUTE LA CHAÎNE
//                          Recommandation → filtre → conseil → alerte →
//                          feuille de pari → mémorisation
// ═══════════════════════════════════════════════════════════════════════════
//
//  ── LA CONSIGNE ───────────────────────────────────────────────────────────
//  « Vérifier la concordance du type de pari sur toute la chaîne : Recommandation
//    → filtre → conseil → alerte → feuille de pari → mémorisation.
//    Contrôler les cas d'abstention, de chevaux hors course, de changement de
//    statut et de modification manuelle du pari par l'utilisateur.
//    Réutiliser les protections A26 et raccordement_consommateurs_d4.
//    Aucun nouveau barème, aucune modification des règles de recommandation ou
//    du moteur IA. »
//
//  ── CE QUI A ÉTÉ MESURÉ AVANT CORRECTIF (et corrigé ici) ─────────────────
//  D1  `typePariEtNumerosPourCourse` (lib/utils/premium_utils.dart) rendait
//      `('', [])` dès que le classement IA était VIDE — c'est-à-dire quand TOUS
//      les chevaux sont hors course — alors que `deciderOuLire`, la cascade, le
//      filtre de Conseils et l'alerte rendent tous « À surveiller » pour la
//      MÊME course. Mesuré par sonde :
//        tous hors course → reco="À surveiller" (0) | public tp="" nums=[]
//        zéro partant     → reco="À surveiller" (0) | public tp="" nums=[]
//      → DEUX libellés pour un même état, donc deux réponses à la question
//      « quel pari conseiller ? ».
//      APRÈS : le helper emploie la constante d'abstention déjà définie par la
//      source unique (`kLibelleAucunPariEligible` = « À surveiller ») et rend
//      ZÉRO numéro. Aucun littéral recopié, aucune règle nouvelle.
//  D2  `home_screen.dart` (l.2036) : `final typePari = tp.isEmpty ? 'Simple
//      Gagnant' : tp;` FABRIQUAIT un type de pari sur une abstention. Le widget
//      d'accueil annonçait alors « Simple Gagnant » — un pari jouable — que la
//      cascade n'avait JAMAIS recommandé.
//      APRÈS : l'abstention est affichée comme telle, `numeros` est vide,
//      l'emoji est celui de l'abstention. Aucun type n'est fabriqué.
//  D3  `home_screen.dart` (l.766 et l.798) : deux gardes
//      `if (tp.isNotEmpty && nums.isNotEmpty)` — `isNotEmpty` était VRAI pour
//      « À surveiller », donc une abstention pouvait être prise pour une
//      recommandation positive. APRÈS : l'abstention est nommée et exclue.
//  D4  `home_screen.dart` (l.706 et l.734, enregistrement premium) : une
//      abstention (zéro numéro) entrait dans `PremiumPronosticDuJour`, c'est-à-
//      dire dans l'HISTORIQUE et la statistique du widget. APRÈS : un pronostic
//      premium n'est enregistré que s'il désigne au moins un numéro.
//
//  ── CE QUI EST PROUVÉ ICI, PAR EXÉCUTION ─────────────────────────────────
//  T1  le MÊME type pour la MÊME course, chez TOUS les consommateurs sans
//      `BuildContext` : cascade directe, `deciderOuLire`, `typePariEtNumeros-
//      PourCourse`, et le nombre de chevaux par `regleNbNumerosPourTypePari` ;
//  T2  FILTRE RÉEL : l'écran `ConseilsScreen` MONTÉ (harnais éprouvé de
//      `bloc3_lot3_top5_raccordement_test.dart`, cache de réunions semé)
//      n'affiche QUE les courses dont le type correspond au filtre choisi —
//      l'identité des courses rendues est contrôlée, avec un témoin POSITIF
//      (sans filtre, les deux courses sont affichées) ;
//  T3  ABSTENTION / CHEVAUX HORS COURSE : tous les chevaux hors course ⇒
//      « À surveiller » ET ZÉRO numéro, partout — aucune exception levée,
//      aucun type fabriqué (c'est le défaut D1 corrigé) ;
//  T4  CHANGEMENT DE STATUT : un pari FERMÉ (absent de l'offre) ou une VENTE
//      FERMÉE ne devient JAMAIS une recommandation — la cascade rend
//      l'abstention, jamais un autre pari ; une offre non publiée CONSERVE le
//      type et fait voyager la réserve dans le conseil ;
//  T5  FILTRE d'ALERTES : `recalculerCoursesConseilIA` sélectionne les MÊMES
//      courses que le filtre de Conseils pour le même critère de type ;
//  T6  MODIFICATION MANUELLE : sur la feuille RÉELLEMENT MONTÉE, changer le
//      type à la main puis valider écrit un pari qui porte le type CHOISI
//      (et son nombre de numéros) — le choix de l'utilisateur prime, il n'est
//      ni écrasé ni « corrigé » par la recommandation.
//
//  ⚠️ AUCUN seuil, AUCUN poids, AUCUNE règle de recommandation, AUCUN moteur
//     IA (`ia_pronostic_engine.dart` reste GELÉ). Aucune décision historique
//     figée n'est touchée : les correctifs ne portent que sur la LECTURE d'une
//     décision d'abstention et sur son refus d'être prise pour un pari.
//     Aucune assertion existante affaiblie, aucun skip.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/main.dart' show NavigationNotifier;
import 'package:pronostic_hippique/models/pmu_models.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/providers/pmu_provider.dart';
import 'package:pronostic_hippique/screens/conseils_screen.dart';
import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/cote_tracker_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/decision_persistee_course.dart';
import 'package:pronostic_hippique/services/eligibilite_pari_offre.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/recommandation_pari_service.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';
import 'package:pronostic_hippique/utils/premium_utils.dart';
import 'package:pronostic_hippique/widgets/bet_bottom_sheet.dart';
import 'package:pronostic_hippique/widgets/type_pari_badge.dart';

import 'support/double_canal_file_notifs.dart';

// ───────────────────────────────────────────────────────────────────────────
//  Fixtures. Course ORDINAIRE (ni Quinté+, ni Quarté+) : section où la
//  cascade s'applique sans branche multiple officielle.
// ───────────────────────────────────────────────────────────────────────────
ZtPartant _partant(
  String numero,
  double score,
  int rang, {
  String cote = '12.0',
  String statut = 'PARTANT',
}) =>
    ZtPartant(
      numero: numero,
      nom: 'CHEVAL $numero',
      driver: 'D$numero',
      entraineur: 'E$numero',
      proprietaire: 'P$numero',
      gains: '10000',
      record: "1'15\"0",
      musique: '1a2a3a1a5a',
      cote: cote,
      ageSexe: 'H5',
      scoreIA: score,
      rang: rang,
      statutPmu: statut,
    );

ZtCourse _course({
  required List<double> scores,
  String cote = '12.0',
  String dateStr = '15122026',
  String heure = '14:15',
  String distance = '2400m',
  String nom = 'PRIX A18',
  int numCourse = 3,
  String anchor = 'R2C3',
  List<String>? offre,
  List<String>? enVente,
  bool? avant,
  List<ZtPartant>? partants,
}) {
  final List<ZtPartant> ps = partants ??
      <ZtPartant>[
        for (int i = 0; i < scores.length; i++)
          _partant('${i + 1}', scores[i], i + 1, cote: cote),
      ];
  return ZtCourse(
    numCourse: numCourse,
    anchor: anchor,
    nom: nom,
    heure: heure,
    distance: distance,
    prix: '30000',
    type: 'Plat',
    piste: 'bon',
    categorie: '',
    isQuinte: false,
    isQuarte: false,
    isClassiqueSansMultiple: false,
    pronosticZt: const <int>[],
    partants: ps,
    dateStr: dateStr,
    offreParisPmu: offre,
    parisEnVente: enVente,
    observationAvantDepart: avant,
  );
}

ZtReunion _reunion(List<ZtCourse> courses) => ZtReunion(
      code: 'R2',
      lieu: 'VINCENNES',
      discipline: 'Plat',
      dateStr: '15122026',
      courses: courses,
    );

/// Recommandation de la SOURCE UNIQUE, calculée sur le classement IA réel de
/// la course — c'est la même entrée que tous les consommateurs emploient.
RecommandationPari _recoDe(ZtCourse course) {
  final sorted = course.partantsParRangIA;
  return cascadeRecommandation(
    course: course,
    seuils: IaMemoryService.instance.seuilsConfiance,
    scoreConf: sorted.isNotEmpty ? sorted.first.scoreIA : 0.0,
    score2nd: sorted.length >= 2 ? sorted[1].scoreIA : null,
    score3: sorted.length >= 3 ? sorted[2].scoreIA : null,
    score4: sorted.length >= 4 ? sorted[3].scoreIA : null,
    coteTop: sorted.isNotEmpty ? sorted.first.coteDecimale : 0.0,
  );
}

// ── Harnais de montage de la feuille (identique à A26) ────────────────────
http.Client _clientToutCourt() =>
    MockClient((http.Request r) async => http.Response('{}', 200));

http.Client Function() _fabriqueClient() => _clientToutCourt;

Future<void> _pomper(WidgetTester tester, [int tours = 30]) async {
  for (int i = 0; i < tours; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

List<String> _textes(WidgetTester tester) => tester
    .widgetList<Text>(find.byType(Text))
    .map((Text t) => t.data ?? t.textSpan?.toPlainText() ?? '')
    .where((String s) => s.isNotEmpty)
    .toList();

Future<void> _resetSingletons() async {
  installerDoubleCanalFileNotifs(null);
  AlertService.instance.reinitialiserChaineFilePourTest();
  ZoneTurfService.viderCachePourResetComplet();
  DataRefreshService.instance.viderMemoirePourResetComplet();
  await IaMemoryService.instance.recharger();
}

/// Noms des deux courses de la fixture du filtre. Déclarés au niveau du
/// fichier : le client HTTP en a besoin pour distinguer l'état d'offre.
const String nomPositive = 'PRIX A18 POSITIVE';
const String nomAbstention = 'PRIX A18 ABSTENTION';

// ── Harnais de montage de ConseilsScreen (repris de TOP5 raccordement) ────
String _fmt(DateTime d) => '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

String _cleCache(DateTime maintenant) => 'cache_reunions_${_fmt(maintenant)}';

/// Course EFFECTIVE telle que servie par le service APRÈS le refresh.
///
/// ★ BLOC 3 / LOT 3 — A18 : les `scoreIA` semés dans la fixture ne survivent
/// pas au refresh — le moteur les RECALCULE. Le type de pari à vérifier est
/// donc celui des courses réellement servies, jamais celui de la fixture
/// d'avant refresh (mesuré : la sonde rend « Tiercé » / « À surveiller »).
ZtCourse _courseEffective(String nom) => DataRefreshService.instance.reunions
    .expand((ZtReunion r) => r.courses)
    .firstWhere((ZtCourse c) => c.nom == nom);

/// Client qui répond 200 avec le programme ET les participants de la fixture.
///
/// ★ BLOC 3 / LOT 3 — A18 : l'OFFRE de paris est publiée PAR COURSE. Les deux
/// courses de la fixture sont volontairement placées dans deux ÉTATS
/// différents, pour que le filtre ait quelque chose de réel à séparer :
///   • `PRIX A18 POSITIVE`   → l'offre contient le type que la cascade décide
///     ET le pari est ouvert à la vente ⇒ recommandation POSITIVE ;
///   • `PRIX A18 ABSTENTION` → l'offre est publiée mais NE CONTIENT PAS le type
///     décidé ⇒ `EligibilitePari.ferme` ⇒ la cascade rend l'ABSTENTION
///     (« À surveiller », 0 numéro). C'est un état de STATUT, pas un score :
///     il est donc déterministe et ne dépend d'aucun seuil.
///   ⚠️ AUCUN `E_QUINTE_PLUS` / `E_QUARTE_PLUS` : la course reste ordinaire.
http.Client _clientFixture(ZtReunion reunion) {
  final String dateStr = reunion.dateStr;
  final int ts =
      DateTime.now().add(const Duration(hours: 3)).millisecondsSinceEpoch;
  final Map<String, Object?> programme = <String, Object?>{
    'programme': <String, Object?>{
      'reunions': <Map<String, Object?>>[
        <String, Object?>{
          'numOfficiel': 2,
          'statut': 'PROGRAMMEE',
          'hippodrome': <String, Object?>{
            'libelleLong': 'VINCENNES (FRANCE)',
            'libelleCourt': 'VINCENNES',
          },
          'courses': <Map<String, Object?>>[
            for (final ZtCourse c in reunion.courses)
              <String, Object?>{
                'numOrdre': c.numCourse,
                'libelle': c.nom,
                'distance': 2400,
                'montantPrix': 30000,
                'discipline': 'PLAT',
                'nombreDeclaresPartants': c.partants.length,
                'heureDepart': ts,
                'dateStr': dateStr,
                'paris': c.nom == nomAbstention
                    // OFFRE PUBLIÉE ET VIDE : `EligibilitePari.aucunPariDisponible`
                    // ⇒ la cascade rend l'ABSTENTION quel que soit le type
                    // qu'elle avait décidé. Déterministe et indépendant des
                    // scores (qui sont recalculés par le moteur au refresh).
                    // Aucun type n'est remplacé par un autre.
                    ? <Map<String, Object?>>[]
                    // Offerte ET ouverte : la recommandation survit.
                    : <Map<String, Object?>>[
                        <String, Object?>{
                          'typePari': 'E_SIMPLE_GAGNANT',
                          'enVente': true,
                        },
                        <String, Object?>{
                          'typePari': 'E_SIMPLE_PLACE',
                          'enVente': true,
                        },
                        <String, Object?>{
                          'typePari': 'E_COUPLE_GAGNANT',
                          'enVente': true,
                        },
                        <String, Object?>{
                          'typePari': 'E_COUPLE_PLACE',
                          'enVente': true,
                        },
                        <String, Object?>{
                          'typePari': 'E_TIERCE',
                          'enVente': true,
                        },
                      ],
              },
          ],
        },
      ],
    },
  };
  final Map<String, Object?> participants = <String, Object?>{
    'participants': <Map<String, Object?>>[
      for (final ZtCourse c in reunion.courses)
        for (final ZtPartant p in c.partants)
          <String, Object?>{
            'numPmu': int.tryParse(p.numero) ?? 0,
            'nom': p.nom,
            'cote': 12.0,
            'statut': 'PARTANT',
          },
    ],
  };

  return MockClient((http.Request request) async {
    const Map<String, String> h = <String, String>{
      'content-type': 'application/json',
    };
    final String p = request.url.path;
    if (p.contains('participants')) {
      return http.Response(jsonEncode(participants), 200, headers: h);
    }
    if (p.contains('rapports-definitifs')) {
      return http.Response('[]', 200, headers: h);
    }
    if (p.contains('programme')) {
      return http.Response(jsonEncode(programme), 200, headers: h);
    }
    return http.Response('{}', 200, headers: h);
  });
}

/// Pose le cache du jour puis charge par `DataRefreshService.init()`.
///
/// `prefsSupplementaires` : clés d'ENVIRONNEMENT à conserver entre deux
/// appels (les filtres de Conseils). ⚠️ `setMockInitialValues` REMPLACE toute
/// la carte : sans cette surcharge, un filtre posé AVANT l'init était effacé.
Future<void> _poserCacheEtInit(
    WidgetTester tester, ZtReunion reunion,
    {Map<String, Object> prefsSupplementaires = const <String, Object>{}}) async {
  final DateTime maintenant = DateTime.now();
  final String cle = _cleCache(maintenant);

  SharedPreferences.setMockInitialValues(<String, Object>{
    ...prefsSupplementaires,
    'ia_precision_migrated_v3': true,
    'ia_poids_v3': json.encode(<String, dynamic>{
      'forme': 0.25,
      'gains': 0.13,
      'record': 0.10,
      'nbMisesAJour': 20,
      'calibrationScore': 50.0,
    }),
    'ia_seuils_v1': json.encode(<String, Object>{}),
    'ia_precision_v2': json.encode(<String, Object>{}),
    'ia_stats_labels_v1': json.encode(<String, Object>{}),
    'ia_stats_types_v1': <String>[],
    'ia_journal_v2': <String>[],
    cle: json.encode(<Object?>[reunion.toJson()]),
    '${cle}_ts': maintenant.millisecondsSinceEpoch,
  });

  await _resetSingletons();
  await AlertService.instance.recharger();

  await http.runWithClient(() async {
    await DataRefreshService.init();
    for (var i = 0; i < 80 && DataRefreshService.instance.loading; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }, () => _clientFixture(reunion));
}

/// Monte `ConseilsScreen` dans un `MultiProvider` minimal (mêmes providers que
/// l'application) — harnais éprouvé de `bloc3_lot3_top5_raccordement_test.dart`.
Future<void> _monterConseils(WidgetTester tester) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = const Size(1000, 6000);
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
      ],
      child: const MaterialApp(home: ConseilsScreen()),
    ));
    await _pomper(tester, 60);
  } finally {
    FlutterError.onError = ancien;
  }
}

/// Noms de course RÉELLEMENT rendus dans une carte de conseil.
List<String> _nomsAffiches(WidgetTester tester, List<String> candidats) {
  final Set<String> textes = _textes(tester).toSet();
  return candidats.where(textes.contains).toList();
}

/// Libellés de type de pari EFFECTIVEMENT rendus par les badges de l'écran.
List<String> _typesBadges(WidgetTester tester) => tester
    .widgetList<TypePariBadge>(find.byType(TypePariBadge))
    .map((TypePariBadge b) => b.type)
    .toList();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ═══════════════════════════════════════════════════════════════════════
  //  T1 — LE MÊME TYPE POUR LA MÊME COURSE, CHEZ TOUS LES CONSOMMATEURS
  // ═══════════════════════════════════════════════════════════════════════
  test('T1 — recommandation, décision lue, consommateur public et règle du '
      'nombre de chevaux rendent le MÊME type pour la MÊME course', () {
    final ZtCourse course = _course(
      scores: <double>[88.0, 55.0, 50.0, 45.0],
      offre: <String>['E_SIMPLE_GAGNANT', 'E_TIERCE'],
      enVente: <String>['E_SIMPLE_GAGNANT', 'E_TIERCE'],
      avant: true,
    );

    final RecommandationPari cascade = _recoDe(course);
    final RecommandationPari lue = deciderOuLire(course: course).recommandation;
    final ({String tp, List<String> nums}) depuisPublic =
        typePariEtNumerosPourCourse(course);

    // ignore: avoid_print
    print('[A18-T1] cascade="${cascade.typePari}"(${cascade.nbNumeros}) | '
        'deciderOuLire="${lue.typePari}"(${lue.nbNumeros}) | '
        'public="${depuisPublic.tp}"(${depuisPublic.nums.length}) | '
        'regleNbChevaux=${regleNbNumerosPourTypePari(cascade.typePari)}');

    expect(cascade.typePari, isNotEmpty,
        reason: 'HARNAIS : la fixture doit produire une décision');
    expect(lue.typePari, cascade.typePari,
        reason: 'la décision lue est la décision de la source unique');
    expect(depuisPublic.tp, cascade.typePari,
        reason: 'le consommateur public sans BuildContext rend le MÊME type');
    expect(depuisPublic.nums, hasLength(cascade.nbNumeros),
        reason: 'le nombre de numéros est celui que la cascade a décidé');
    expect(cascade.nbNumeros, regleNbNumerosPourTypePari(cascade.typePari),
        reason: 'une seule définition du nombre de chevaux');
    expect(lue.nbNumeros, regleNbNumerosPourTypePari(lue.typePari),
        reason: 'la décision lue dérive aussi son nombre de la règle');

    // Aucun numéro inventé.
    final Set<String> numerosCourse =
        course.partants.map((ZtPartant p) => p.numero).toSet();
    for (final String n in depuisPublic.nums) {
      expect(numerosCourse, contains(n));
    }
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T3 — ABSTENTION ET CHEVAUX HORS COURSE (défaut D1 corrigé)
  // ═══════════════════════════════════════════════════════════════════════
  test('T3 — TOUS les chevaux hors course : « À surveiller » et ZÉRO numéro, '
      'partout — aucun type fabriqué, aucune exception', () {
    final ZtCourse tousHorsCourse = _course(
      scores: const <double>[],
      partants: <ZtPartant>[
        _partant('1', 80.0, 1, statut: 'NON_PARTANT'),
        _partant('2', 70.0, 2, statut: 'DISQUALIFIE'),
        _partant('3', 60.0, 3, statut: 'TOMBE'),
        _partant('4', 50.0, 4, statut: 'ARRETE'),
        _partant('5', 40.0, 5, statut: 'RETRAIT'),
      ],
    );

    expect(tousHorsCourse.partants, isNotEmpty,
        reason: 'HARNAIS : la liste officielle n\'est PAS vide');
    expect(tousHorsCourse.partantsActifsIA, isEmpty,
        reason: 'HARNAIS : le classement ACTIF est vide — c\'est le cas éprouvé');
    expect(tousHorsCourse.partantsParRangIA, isEmpty,
        reason: 'HARNAIS : aucun cheval n\'a de rang IA');

    final RecommandationPari cascade = _recoDe(tousHorsCourse);
    final RecommandationPari lue = deciderOuLire(course: tousHorsCourse).recommandation;
    final ({String tp, List<String> nums}) public_ =
        typePariEtNumerosPourCourse(tousHorsCourse);

    // ignore: avoid_print
    print('[A18-T3] tous hors course → cascade="${cascade.typePari}"'
        '(${cascade.nbNumeros}) | deciderOuLire="${lue.typePari}"'
        '(${lue.nbNumeros}) | public="${public_.tp}"(${public_.nums.length})');

    expect(cascade.typePari, 'À surveiller');
    expect(cascade.nbNumeros, 0,
        reason: 'une abstention ne désigne aucun cheval');
    expect(lue.typePari, 'À surveiller');
    expect(lue.nbNumeros, 0);

    // ★ LE DÉFAUT D1 CORRIGÉ : le consommateur public rendait `''`.
    expect(public_.tp, isNotEmpty,
        reason: '★ D1 : le consommateur public ne rend plus une chaîne vide');
    expect(public_.tp, 'À surveiller',
        reason: '★ D1 : il rend le libellé d\'ABSTENTION de la source unique — '
            'le même que la cascade, pas un second libellé');
    expect(public_.nums, isEmpty,
        reason: '★ une abstention ne propose AUCUN numéro');
    // Le libellé est la CONSTANTE de la source unique, pas un littéral local.
    expect(public_.tp, kLibelleAucunPariEligible,
        reason: 'le libellé employé est bien celui de l\'abstention');
  });

  test('T3b — course SANS aucun partant : même abstention, aucun type '
      'fabriqué', () {
    final ZtCourse sansPartant = _course(
      scores: const <double>[],
      partants: const <ZtPartant>[],
    );

    final RecommandationPari lue = deciderOuLire(course: sansPartant).recommandation;
    final ({String tp, List<String> nums}) public_ =
        typePariEtNumerosPourCourse(sansPartant);

    // ignore: avoid_print
    print('[A18-T3b] zéro partant → deciderOuLire="${lue.typePari}"'
        '(${lue.nbNumeros}) | public="${public_.tp}"(${public_.nums.length})');

    expect(lue.typePari, 'À surveiller');
    expect(lue.nbNumeros, 0);
    expect(public_.tp, 'À surveiller');
    expect(public_.nums, isEmpty);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T4 — CHANGEMENT DE STATUT : pari FERMÉ, VENTE FERMÉE, offre INCONNUE
  // ═══════════════════════════════════════════════════════════════════════
  test('T4 — un pari FERMÉ ou une VENTE FERMÉE ne devient JAMAIS une '
      'recommandation (abstention, aucune substitution)', () {
    // Mesuré : [70,40,35,30] rend « Simple Placé » quand l'offre l'ouvre.
    final List<double> scores = <double>[70.0, 40.0, 35.0, 30.0];

    // ① LA RÉFÉRENCE : offre publiée ET pari ouvert → « Simple Placé ».
    final ZtCourse ouvert = _course(
      scores: scores,
      offre: <String>['E_SIMPLE_PLACE', 'E_SIMPLE_GAGNANT'],
      enVente: <String>['E_SIMPLE_PLACE', 'E_SIMPLE_GAGNANT'],
      avant: true,
    );
    final RecommandationPari rOuvert = _recoDe(ouvert);

    // ② LE TYPE N'EXISTE PAS DANS L'OFFRE → fermé.
    final ZtCourse typeFerme = _course(
      scores: scores,
      offre: <String>['E_SIMPLE_GAGNANT', 'E_TIERCE'],
      enVente: <String>['E_SIMPLE_GAGNANT', 'E_TIERCE'],
      avant: true,
    );
    final RecommandationPari rFerme = _recoDe(typeFerme);

    // ③ LE TYPE EXISTE MAIS LA VENTE EST FERMÉE.
    final ZtCourse venteFermee = _course(
      scores: scores,
      offre: <String>['E_SIMPLE_PLACE', 'E_SIMPLE_GAGNANT'],
      enVente: <String>['E_SIMPLE_GAGNANT'],
      avant: true,
    );
    final RecommandationPari rVenteFermee = _recoDe(venteFermee);

    // ④ OFFRE NON PUBLIÉE → le type est CONSERVÉ, la réserve voyage.
    final ZtCourse offreInconnue = _course(scores: scores);
    final RecommandationPari rInconnue = _recoDe(offreInconnue);

    // ignore: avoid_print
    print('[A18-T4] ouvert="${rOuvert.typePari}"(${rOuvert.nbNumeros}) '
        'elig=${rOuvert.eligibilite}');
    // ignore: avoid_print
    print('[A18-T4] type fermé="${rFerme.typePari}"(${rFerme.nbNumeros}) '
        'elig=${rFerme.eligibilite}');
    // ignore: avoid_print
    print('[A18-T4] vente fermée="${rVenteFermee.typePari}"'
        '(${rVenteFermee.nbNumeros}) elig=${rVenteFermee.eligibilite}');
    // ignore: avoid_print
    print('[A18-T4] offre inconnue="${rInconnue.typePari}"'
        '(${rInconnue.nbNumeros}) elig=${rInconnue.eligibilite}');

    // ① TÉMOIN POSITIF : sans lui, les trois assertions suivantes ne
    //    prouveraient rien (un système qui rend toujours l'abstention
    //    passerait).
    expect(rOuvert.typePari, 'Simple Placé',
        reason: 'HARNAIS : la fixture produit une recommandation POSITIVE '
            'quand le pari est réellement ouvert');
    expect(rOuvert.eligibilite, EligibilitePari.ouvert);

    // ② Le type fermé donne l'ABSTENTION — jamais un autre pari.
    expect(rFerme.eligibilite, EligibilitePari.ferme);
    expect(rFerme.typePari, 'À surveiller',
        reason: 'un pari fermé ne devient jamais une recommandation');
    expect(rFerme.nbNumeros, 0);
    expect(rFerme.typePari, isNot(rOuvert.typePari),
        reason: 'aucune SUBSTITUTION : le type refusé n\'est pas remplacé');

    // ③ La vente fermée donne aussi l'ABSTENTION.
    expect(rVenteFermee.eligibilite, EligibilitePari.venteFermee);
    expect(rVenteFermee.typePari, 'À surveiller');
    expect(rVenteFermee.nbNumeros, 0);

    // ④ Offre non publiée : le type est CONSERVÉ, avec la réserve.
    expect(rInconnue.eligibilite, EligibilitePari.disponibiliteNonConfirmee);
    expect(rInconnue.typePari, rOuvert.typePari,
        reason: 'une offre non publiée ne retire pas la recommandation');
    expect(rInconnue.conseil, contains(kMessageDisponibiliteNonConfirmee.trim()),
        reason: 'la réserve VOYAGE dans le conseil — elle est publiée');

    // ⑤ LE STATUT EST PROPAGÉ AUX CONSOMMATEURS, pas seulement à la cascade.
    final ({String tp, List<String> nums}) publicFerme =
        typePariEtNumerosPourCourse(typeFerme);
    final ({String tp, List<String> nums}) publicVente =
        typePariEtNumerosPourCourse(venteFermee);
    // ignore: avoid_print
    print('[A18-T4] public fermé="${publicFerme.tp}"(${publicFerme.nums.length})'
        ' | public vente fermée="${publicVente.tp}"(${publicVente.nums.length})');
    expect(publicFerme.tp, 'À surveiller');
    expect(publicFerme.nums, isEmpty);
    expect(publicVente.tp, 'À surveiller');
    expect(publicVente.nums, isEmpty);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T2 — FILTRE RÉEL : l'écran ConseilsScreen MONTÉ
  // ═══════════════════════════════════════════════════════════════════════
  Future<void> corpsT2(WidgetTester tester) async {
    final ZtCourse positive = _course(
      scores: <double>[88.0, 55.0, 50.0, 45.0],
      nom: nomPositive,
      numCourse: 1,
      anchor: 'R2C1',
    );
    // État de STATUT (et non de score) : son offre publiée ne contient PAS le
    // type que la cascade décide ⇒ `ferme` ⇒ ABSTENTION. Déterministe.
    final ZtCourse abstention = _course(
      scores: <double>[88.0, 55.0, 50.0, 45.0],
      nom: nomAbstention,
      numCourse: 2,
      anchor: 'R2C2',
      offre: <String>['E_SIMPLE_GAGNANT'],
      enVente: <String>['E_SIMPLE_GAGNANT'],
      avant: true,
    );
    final ZtReunion reunion = _reunion(<ZtCourse>[positive, abstention]);

    await _poserCacheEtInit(tester, reunion);

    // ★ Les scores semés sont RECALCULÉS par le moteur au refresh : les types
    //   EFFECTIFS se lisent sur les courses réellement servies, jamais sur la
    //   fixture d'avant refresh. (Mesure : sonde avant/après.)
    final String typePositive =
        deciderOuLire(course: _courseEffective(nomPositive))
            .recommandation
            .typePari;
    final String typeAbstention =
        deciderOuLire(course: _courseEffective(nomAbstention))
            .recommandation
            .typePari;
    // ignore: avoid_print
    print('[A18-T2] types EFFECTIFS : positive="$typePositive" '
        'abstention="$typeAbstention"');
    expect(typeAbstention, 'À surveiller',
        reason: '★ ABSTENTION : offre publiée et vide ⇒ décision commune');
    expect(typePositive, isNot('À surveiller'),
        reason: 'HARNAIS : la course positive n\'est pas une abstention');
    expect(DataRefreshService.instance.reunions, isNotEmpty,
        reason: 'HARNAIS : le cache du jour porte les deux courses de témoin');

    // ── ① TÉMOIN POSITIF : sans critère de type, LES DEUX courses sortent ──
    await _monterConseils(tester);
    List<String> noms = _nomsAffiches(
        tester, <String>[nomPositive, nomAbstention]);
    List<String> badges = _typesBadges(tester);
    // ignore: avoid_print
    print('[A18-T2] sans filtre de type → courses=$noms | badges=$badges');
    expect(noms, containsAll(<String>[nomPositive, nomAbstention]),
        reason: 'HARNAIS : les deux courses sont réellement rendues — sans ce '
            'témoin, le filtre ne prouverait rien');
    expect(badges, containsAll(<String>[typePositive, typeAbstention]),
        reason: 'chaque carte porte le badge du type DÉCIDÉ par la source unique');

    await tester.pumpWidget(const SizedBox.shrink());
    await _pomper(tester, 5);

    // ── ② FILTRE = type POSITIF → seule la course positive ────────────────
    //  ⚠️ Les clés de filtre sont transmises À `_poserCacheEtInit` : il
    //     remplace toute la carte de préférences mock.
    await _poserCacheEtInit(tester, reunion,
        prefsSupplementaires: <String, Object>{
          'conseils_filtres_actifs': true,
          'conseils_filtres_types_paris': <String>[typePositive],
          'conseils_filtres_hippodromes': <String>[],
          'conseils_filtres_disciplines': <String>[],
          'conseils_filtres_confiance_min': 0,
        });
    await _monterConseils(tester);
    noms = _nomsAffiches(tester, <String>[nomPositive, nomAbstention]);
    badges = _typesBadges(tester);
    // ignore: avoid_print
    print('[A18-T2] filtre="$typePositive" → courses=$noms | badges=$badges');
    expect(noms, contains(nomPositive),
        reason: 'la course au type filtré est rendue');
    expect(noms, isNot(contains(nomAbstention)),
        reason: '★ la course d\'un AUTRE type est exclue — le filtre emploie '
            'exactement le type de la recommandation');
    expect(badges, isNot(contains(typeAbstention)),
        reason: '★ aucun badge d\'abstention ne subsiste sous ce filtre');

    await tester.pumpWidget(const SizedBox.shrink());
    await _pomper(tester, 5);

    // ── ③ FILTRE = ABSTENTION → seule la course abstention ────────────────
    await _poserCacheEtInit(tester, reunion,
        prefsSupplementaires: <String, Object>{
          'conseils_filtres_actifs': true,
          'conseils_filtres_types_paris': <String>[typeAbstention],
          'conseils_filtres_hippodromes': <String>[],
          'conseils_filtres_disciplines': <String>[],
          'conseils_filtres_confiance_min': 0,
        });
    await _monterConseils(tester);
    noms = _nomsAffiches(tester, <String>[nomPositive, nomAbstention]);
    badges = _typesBadges(tester);
    // ignore: avoid_print
    print('[A18-T2] filtre="$typeAbstention" → courses=$noms | badges=$badges');
    expect(noms, contains(nomAbstention),
        reason: 'l\'abstention est un type FILTRABLE comme les autres');
    expect(noms, isNot(contains(nomPositive)),
        reason: '★ la course positive est exclue sous le filtre abstention');

    await tester.pumpWidget(const SizedBox.shrink());
    await _pomper(tester, 5);
    //  ⚠️ Les minuteurs pendants sont purgés UNE FOIS, à la fin du témoin
    //     groupé T2+T5 (motif du harnais éprouvé du LOT 3 : un seul
    //     `testWidgets`, arrêt des minuteurs puis `dispose()` en dernier).
  }

  // ═══════════════════════════════════════════════════════════════════════
  //  T5 — FILTRE D'ALERTES : mêmes courses que le filtre de Conseils
  // ═══════════════════════════════════════════════════════════════════════
  Future<void> corpsT5(WidgetTester tester) async {
    final ZtCourse positive = _course(
      scores: <double>[88.0, 55.0, 50.0, 45.0],
      nom: nomPositive,
      numCourse: 1,
      anchor: 'R2C1',
    );
    // État de STATUT (et non de score) : son offre publiée ne contient PAS le
    // type que la cascade décide ⇒ `ferme` ⇒ ABSTENTION. Déterministe.
    final ZtCourse abstention = _course(
      scores: <double>[88.0, 55.0, 50.0, 45.0],
      nom: nomAbstention,
      numCourse: 2,
      anchor: 'R2C2',
      offre: <String>['E_SIMPLE_GAGNANT'],
      enVente: <String>['E_SIMPLE_GAGNANT'],
      avant: true,
    );
    final ZtReunion reunion = _reunion(<ZtCourse>[positive, abstention]);

    await _poserCacheEtInit(tester, reunion);

    // ★ Types EFFECTIFS (recalculés par le moteur au refresh), comme en T2.
    final String typeAbstention =
        deciderOuLire(course: _courseEffective(nomAbstention))
            .recommandation
            .typePari;
    final String typePositive =
        deciderOuLire(course: _courseEffective(nomPositive))
            .recommandation
            .typePari;
    // ignore: avoid_print
    print('[A18-T5] types EFFECTIFS : positive="$typePositive" '
        'abstention="$typeAbstention"');

    // ── Critère : ABSTENTION ──────────────────────────────────────────────
    await _poserCacheEtInit(tester, reunion,
        prefsSupplementaires: <String, Object>{
          'conseils_filtres_actifs': true,
          'conseils_filtres_types_paris': <String>[typeAbstention],
          'conseils_filtres_hippodromes': <String>[],
          'conseils_filtres_disciplines': <String>[],
          'conseils_filtres_confiance_min': 0,
        });
    await AlertService.instance.recalculerCoursesConseilIA(DataRefreshService.instance.reunions);
    List<String> nomsAlertes = AlertService.instance.coursesConseilIA
        .map((e) => e.course.nom)
        .toList();
    // ignore: avoid_print
    print('[A18-T5] alertes, filtre="$typeAbstention" → $nomsAlertes');
    expect(nomsAlertes, contains(nomAbstention),
        reason: 'le filtre d\'alertes retient la course d\'abstention');
    expect(nomsAlertes, isNot(contains(nomPositive)),
        reason: '★ le filtre d\'alertes emploie le MÊME type que l\'écran');

    // ── Critère : type POSITIF ────────────────────────────────────────────
    await _poserCacheEtInit(tester, reunion,
        prefsSupplementaires: <String, Object>{
          'conseils_filtres_actifs': true,
          'conseils_filtres_types_paris': <String>[typePositive],
          'conseils_filtres_hippodromes': <String>[],
          'conseils_filtres_disciplines': <String>[],
          'conseils_filtres_confiance_min': 0,
        });
    await AlertService.instance.recalculerCoursesConseilIA(DataRefreshService.instance.reunions);
    nomsAlertes = AlertService.instance.coursesConseilIA
        .map((e) => e.course.nom)
        .toList();
    // ignore: avoid_print
    print('[A18-T5] alertes, filtre="$typePositive" → $nomsAlertes');
    expect(nomsAlertes, contains(nomPositive),
        reason: 'HARNAIS POSITIF : le filtre d\'alertes retient la course '
            'correspondante — il n\'est pas vide par construction');
    expect(nomsAlertes, isNot(contains(nomAbstention)));

    // ── Sans critère de type : les deux ───────────────────────────────────
    await _poserCacheEtInit(tester, reunion,
        prefsSupplementaires: <String, Object>{
          'conseils_filtres_actifs': true,
          'conseils_filtres_types_paris': <String>[],
          'conseils_filtres_hippodromes': <String>[],
          'conseils_filtres_disciplines': <String>[],
          'conseils_filtres_confiance_min': 0,
        });
    await AlertService.instance.recalculerCoursesConseilIA(DataRefreshService.instance.reunions);
    nomsAlertes = AlertService.instance.coursesConseilIA
        .map((e) => e.course.nom)
        .toList();
    // ignore: avoid_print
    print('[A18-T5] alertes, sans critère → $nomsAlertes');
    expect(nomsAlertes, containsAll(<String>[nomPositive, nomAbstention]),
        reason: 'TÉMOIN POSITIF : sans critère, les deux courses sont retenues');

  }

  // ═══════════════════════════════════════════════════════════════════════
  //  T6 — MODIFICATION MANUELLE DU PARI (feuille réellement montée)
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets('T6 — MODIFICATION MANUELLE : le pari écrit porte le type CHOISI '
      'par l\'utilisateur, jamais la recommandation', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'ia_precision_migrated_v3': true,
    });
    await _resetSingletons();

    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(900, 5000);
    addTearDown(tester.view.reset);

    final ZtCourse course =
        _course(scores: <double>[88.0, 55.0, 50.0, 45.0], cote: '12.0');
    final ZtReunion reunion = _reunion(<ZtCourse>[course]);
    final RecommandationPari attendu = _recoDe(course);
    // ignore: avoid_print
    print('[A18-T6] recommandation de la source unique : '
        '"${attendu.typePari}" (${attendu.nbNumeros})');
    expect(attendu.typePari, isNot('À surveiller'),
        reason: 'HARNAIS : la fixture doit produire une recommandation positive');

    // Le type que l'utilisateur va CHOISIR À LA MAIN — délibérément DIFFÉRENT
    // de la recommandation.
    const String typeChoisi = 'Tiercé';
    expect(typeChoisi, isNot(attendu.typePari),
        reason: 'HARNAIS : le choix manuel doit différer de la recommandation, '
            'sinon le témoin ne distingue rien');

    await http.runWithClient(() async {
      final PmuProvider pmu = PmuProvider();
      await tester.pumpWidget(MultiProvider(
        providers: <ChangeNotifierProvider<ChangeNotifier>>[
          ChangeNotifierProvider<PmuProvider>.value(value: pmu),
          ChangeNotifierProvider<DataRefreshService>.value(
              value: DataRefreshService.instance),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (BuildContext ctx) => TextButton(
                onPressed: () => showBetSheet(
                  ctx,
                  reunion: reunion,
                  course: course,
                  alertService: AlertService.instance,
                  onBetPlaced: () {},
                ),
                child: const Text('OUVRIR'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('OUVRIR'));
      await _pomper(tester, 40);

      // ── ① MODIFICATION MANUELLE : choisir un AUTRE type ────────────────
      //
      //   ⚠️ Le libellé « Tiercé » peut apparaître à plusieurs endroits (un
      //   rappel dans le récapitulatif, par exemple). Le CHIP du sélecteur est
      //   celui qui a un `GestureDetector` pour ancêtre — c'est celui-là, et
      //   lui seul, qui porte le `onTap` qui change `_typePariIndex`.
      final Finder chip = find.descendant(
        of: find.byType(GestureDetector),
        matching: find.text(typeChoisi),
      );
      // ignore: avoid_print
      print('[A18-T6] chips "$typeChoisi" (sous GestureDetector) : '
          '${chip.evaluate().length}');
      expect(chip, findsOneWidget,
          reason: 'le sélecteur de type est réellement rendu dans la feuille');
      await tester.ensureVisible(chip);
      await tester.pump();
      await tester.tap(chip);
      await _pomper(tester, 20);

      // ── ② VALIDER → le pari est écrit ──────────────────────────────────
      final Finder valider = find.textContaining('Valider —');
      expect(valider, findsWidgets, reason: 'un bouton Valider est présent');
      await tester.tap(valider.first);
      await _pomper(tester, 40);

      // ── ③ LE PARI ÉCRIT PORTE LE TYPE CHOISI ───────────────────────────
      final List<UserPrediction> preds = pmu.predictions;
      // ignore: avoid_print
      print('[A18-T6] prédictions écrites : ${preds.length}');
      for (final UserPrediction p in preds) {
        // ignore: avoid_print
        print('[A18-T6]   typePari="${p.typePari}" '
            'numeros=${p.numerosJoues} idTicketLie=${p.idTicketLie}');
      }
      expect(preds, isNotEmpty,
          reason: 'la validation écrit un pari dans le profil');

      final UserPrediction ecrit = preds.last;
      expect(ecrit.typePari, typeChoisi,
          reason: '★ le choix MANUEL prime : le pari écrit porte le type '
              'CHOISI, pas la recommandation « ${attendu.typePari} »');
      expect(ecrit.typePari, isNot(attendu.typePari),
          reason: '★ la recommandation n\'écrase pas le choix de l\'utilisateur');
      expect(ecrit.numerosJoues,
          hasLength(regleNbNumerosPourTypePari(typeChoisi)),
          reason: 'le nombre de numéros suit le type CHOISI (3 pour un Tiercé)');
      expect(ecrit.numerosJoues.toSet(), hasLength(3),
          reason: 'les trois numéros du Tiercé sont distincts');

      // ── ④ LE SUIVI PORTE LE MÊME TYPE CHOISI ───────────────────────────
      expect(ecrit.idTicketLie, isNotNull);
      final Iterable<TrackedCourse> suivis =
          AlertService.instance.trackedCourses.values
              .where((TrackedCourse t) => t.storageKey == ecrit.idTicketLie);
      // ignore: avoid_print
      print('[A18-T6] suivis liés : ${suivis.length}');
      expect(suivis, isNotEmpty,
          reason: 'le pari écrit est lié à un suivi réel');
      expect(suivis.first.typePari, typeChoisi,
          reason: '★ le suivi porte le MÊME type choisi que le pari écrit — '
              'aucune divergence entre les deux écritures');
    }, _fabriqueClient());

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T2 + T5 — TÉMOINS DE FILTRE (déclarés EN DERNIER, exécutés en DERNIER)
  //
  //  ⚠️ `DataRefreshService` démarre un minuteur périodique de 15 min
  //  (`_startAutoTimer`) et `CoteTrackerService` un minuteur de 3 min. Le
  //  binding refuse de clore un test tant qu'un minuteur court : on les arrête
  //  UNE SEULE FOIS, ici — motif exact du harnais éprouvé
  //  `bloc3_lot3_top5_raccordement_test.dart` (un seul `testWidgets`, puis
  //  `CoteTrackerService.instance.arreter()` et `dispose()` en dernier).
  //  Déclaré après T6 : `dispose()` rend le singleton inutilisable ensuite.
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets('T2+T5 — filtre ConseilsScreen MONTÉ et filtre d\'ALERTES : '
      'mêmes courses, mêmes types de pari, avec témoins positifs',
      (WidgetTester tester) async {
    await corpsT2(tester);
    await corpsT5(tester);
    CoteTrackerService.instance.arreter();
    DataRefreshService.instance.dispose();
  });
}
