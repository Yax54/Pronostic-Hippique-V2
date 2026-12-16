// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 2 / É5 — ARB-53 §2 : BRANCHEMENT APPLICATIF RÉEL
//
//  ── CE QUE CE FICHIER PROUVE, ET CE QU'IL REFUSE DE SUPPOSER ─────────────
//
//  Le §2 est explicite :
//
//      « Ne pas considérer un appel direct au coordinateur comme une preuve
//        suffisante de son branchement applicatif. »
//
//  Un test qui appellerait `CoordinateurRapprochementPmu().apresAcquisitionExterne`
//  prouverait que la MÉTHODE fonctionne. Il ne prouverait RIEN du branchement.
//
//  Ce fichier part donc de l'autre bout — du seul chemin public par lequel une
//  acquisition PMU arrive en production :
//
//      PmuProvider.loadEquidiaPronostics(PmuCourse)
//          → PmuApiService.fetchPronostics        (client HTTP simulé)
//          → PmuProvider._conserverPronostic      (service d'écriture réel)
//          → DepotPronosticsExternes.conserver    (dépôt SQLite réel)
//          → PmuProvider.surConservationConfirmee (callback branché)
//          → coordinateur de rapprochement        (appelé)
//
//  Ce qui est mesuré :
//    1. le callback N'EST PAS notifié quand rien n'a été conservé ;
//    2. il l'EST après une conservation RÉELLE en base ;
//    3. la notification porte l'identité exacte de la course ;
//    4. un échec de persistance ne notifie PAS ;
//    5. le déclencheur de clôture T−10 est ATTEINT depuis `DataRefreshService`,
//       sans aucun pari, sans aucune fiche, sans aucune acquisition PMU.
//
//  ── CE QU'IL NE FABRIQUE PAS ─────────────────────────────────────────────
//
//    · aucun appel direct au coordinateur pour « simuler » l'événement B ;
//    · aucun `acquistLe` antidaté : l'écriture passe par le service réel ;
//    · aucune heure de départ inventée : elle vient de `PmuCourse`.
//
//  ⚠️ AUCUNE FORMULE, AUCUN POIDS, AUCUN SEUIL, AUCUN CRITÈRE N'EST TOUCHÉ.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/models/pmu_models.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/providers/pmu_provider.dart';
import 'package:pronostic_hippique/utils/fuseau_paris.dart';
import 'package:pronostic_hippique/services/cloture_temporelle_pronostic.dart';
import 'package:pronostic_hippique/services/cote_tracker_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/services/raccordement_cycle_t0.dart';

// ─── Identité de la course suivie ──────────────────────────────────────────

/// ═══════════════════════════════════════════════════════════════════════════
///  ★ DÉFAUT DE HARNAIS MESURÉ ET CORRIGÉ ICI — UNE SEULE SOURCE TEMPORELLE
///
///  La date venait d'un `DateTime.now()`, tandis que le départ des courses de
///  ce fichier était figé à `'20:00'`. Entre 20:00 et minuit, ce départ est
///  DÉJÀ PASSÉ, et `RaccordementCycleT0` refuse alors de capturer une référence
///  (`nonCaptureDepartementNonFutur`) — mesuré à 22:04 sur la suite complète,
///  vert à 06:18. Ce n'était pas un défaut de production : c'était deux sources
///  temporelles indépendantes pour une même identité de course.
///
///  ✅ Désormais TOUT dérive de [kDepartCourse] : date PMU, date ISO, heure
///     `HH:mm`, et les frontières T−10 via `ZtCourse.heureDateTime`.
///  ❌ Aucune assertion, aucun seuil, aucune tolérance, aucun skip modifié.
/// ═══════════════════════════════════════════════════════════════════════════

/// ═══════════════════════════════════════════════════════════════════════════
///  ★ DEUX RÉFÉRENTIELS DISTINCTS, ISSUS D'UNE SEULE LECTURE D'HORLOGE
///    [MESURÉ] Ce fichier mélange deux natures de date, et les confondre est
///    précisément ce qui produisait l'échec B1 :
///
///    ① IDENTITÉ PMU — la date à laquelle `PmuProvider` interroge et range la
///       connaissance. Elle vaut `_todayDateStr()` (pmu_provider.dart:76/80),
///       c'est-à-dire la date du JOUR. Elle n'est pas injectable : le dépôt de
///       connaissances refuse une donnée annoncée pour une autre date
///       (`jourIso != dateIso → return`, pmu_provider.dart:593), et la
///       notification porte cette date-là (l.542/664), JAMAIS celle de la
///       réunion passée en argument (l.470). Un départ à +24 h porte donc
///       légitimement J+1 alors que l'identité PMU reste J — les deux sont
///       vrais en même temps, ce ne sont pas les mêmes objets.
///
///    ② RÉFÉRENTIEL DE COURSE — le départ effectivement interprété par
///       `ZtCourse.heureDateTime` (date PMU `ddmmyyyy` recombinée avec
///       `HH:mm`). C'est de LUI que se dérivent les frontières T−10, jamais
///       d'un `DateTime.now()` indépendant.
///
///  Une SEULE lecture d'horloge ([kInstantDeReference]) alimente les deux, ce
///  qui interdit qu'ils divergent — y compris au passage à minuit.
///
///  ✅ Aucune assertion, aucun seuil, aucune tolérance, aucun skip modifié.
/// ═══════════════════════════════════════════════════════════════════════════

/// Instant unique de référence du fichier, ancré sur la minute, lu UNE fois.
final DateTime kInstantDeReference = () {
  final DateTime n = DateTime.now();
  return DateTime(n.year, n.month, n.day, n.hour, n.minute);
}();

/// ① Date d'IDENTITÉ PMU (`ddmmyyyy`) — celle du jour, comme le provider.
String get _dateStr =>
    '${kInstantDeReference.day.toString().padLeft(2, '0')}'
    '${kInstantDeReference.month.toString().padLeft(2, '0')}'
    '${kInstantDeReference.year}';

String get _dateIso =>
    '${_dateStr.substring(4, 8)}-${_dateStr.substring(2, 4)}-'
    '${_dateStr.substring(0, 2)}';

/// ═══════════════════════════════════════════════════════════════════════════
///  ★ `dateReunion` DE LA SOURCE — DÉFAUT DE FIXTURE MESURÉ ET CORRIGÉ ICI
///
///  ── LA CHAÎNE RÉELLE, MESURÉE DE BOUT EN BOUT ────────────────────────────
///
///  La date attendue par le contrôle d'identité N'EST PAS choisie par ce
///  fichier : `PmuProvider.loadEquidiaPronostics` la transmet lui-même depuis
///  `_dateStr`, c'est-à-dire `_todayDateStr()` (pmu_provider.dart:76/80/472)
///  — le jour **UTC** de la machine. Le `dateStr: …` d'un `PmuReunion` passé
///  en argument n'y change RIEN : il n'alimente que l'affichage.
///  [MESURÉ] : la toute première correction tentée avait modifié ce
///  `PmuReunion` ; le message d'échec est resté IDENTIQUE au caractère près.
///
///  La date ANNONCÉE, elle, vient de `EquidiaPronostics.fromJson`, qui
///  interprète `dateReunion` comme un instant **UTC**
///  (`DateTime.fromMillisecondsSinceEpoch(…, isUtc: true)`) puis en extrait
///  le jour CALENDAIRE DE PARIS via `jourParis()` (règle DST européenne
///  réelle) — pmu_models.dart:668-680.
///
///  ── POURQUOI LA FIXTURE ÉTAIT FAUSSE ─────────────────────────────────────
///
///  Elle publiait `kInstantDeReference.millisecondsSinceEpoch`, soit
///  l'instant « maintenant ». Or Paris est en avance sur UTC : dès que
///  l'heure UTC dépasse 22:00 ou 23:00 selon la saison, le jour parisien est
///  déjà J+1 alors que le jour UTC — donc `_dateStr` — est encore J.
///  [MESURÉ] le 16/12/2026 à 23:24 UTC : annoncée `2026-12-17`, attendue
///  `2026-12-16`, refus, zéro écriture, zéro notification. À 06:18 le même
///  fichier passait. Deux lectures d'horloge indépendantes pour une même
///  identité : exactement la classe de défaut déjà corrigée plus haut.
///
///  ── CORRECTION : UNE FIXTURE DÉTERMINISTE, PAS UN CONTRÔLE ASSOUPLI ──────
///
///  On publie le MIDI SOLAIRE UTC du jour d'identité. Paris vaut UTC+1 ou
///  UTC+2 : midi UTC y tombe entre 13:00 et 14:00, donc TOUJOURS le même jour
///  calendaire. La coïncidence `jourParis(dateReunion) == _dateIso` est vraie
///  à toute heure, toute saison, tout fuseau de machine — elle ne dépend plus
///  d'aucune lecture d'horloge.
///
///  ⚠️ Le jour d'identité est celui des CHAMPS CALENDAIRES de
///     [kInstantDeReference] — exactement ceux que `_todayDateStr()` lit sur
///     `DateTime.now()`. [MESURÉ] : partir de `jourParis(kInstantDeReference)`
///     rendait le jour PARISIEN (17), donc publiait encore J+1 ; c'est le jour
///     d'identité qu'il faut publier, pas le jour parisien.
///  ❌ Le contrôle d'identité de production n'est ni retiré, ni désactivé, ni
///     contourné : B4 prouve toujours qu'une réponse d'une AUTRE course est
///     refusée. Seule la donnée servie devient cohérente avec sa propre
///     affirmation.
///  ❌ La date du système n'est pas touchée.
/// ═══════════════════════════════════════════════════════════════════════════
int get _dateReunionSourceMs => DateTime.utc(
      kInstantDeReference.year,
      kInstantDeReference.month,
      kInstantDeReference.day,
      12,
    ).millisecondsSinceEpoch;

/// Décalage du départ de la course suivie, depuis [kInstantDeReference].
///
/// ⚠️ +24 h : le départ doit tomber STRICTEMENT dans le futur quel que soit le
///    moment d'exécution (§`nonCaptureDepartementNonFutur`), et le décalage
///    d'un jour entier garantit qu'aucune heure de la journée ne le rend passé.
const Duration kDecalageDepartParDefaut = Duration(hours: 24);

/// ② Instant de départ de la course, dans le référentiel de COURSE.
final DateTime kDepartCourse = kInstantDeReference.add(kDecalageDepartParDefaut);

/// Identité `ddmmyyyy` du DÉPART — distincte de [_dateStr] (jour d'identité
/// PMU) dès que le départ franchit minuit.
String get kDateStrDepart =>
    '${kDepartCourse.day.toString().padLeft(2, '0')}'
    '${kDepartCourse.month.toString().padLeft(2, '0')}'
    '${kDepartCourse.year}';

/// Heure `HH:mm` du départ — dérivée, jamais écrite en dur.
String get kHeureDepartParDefaut =>
    '${kDepartCourse.hour.toString().padLeft(2, '0')}:'
    '${kDepartCourse.minute.toString().padLeft(2, '0')}';

/// Frontière T−10 de la course, calculée DEPUIS `heureDateTime` (point 5 de la
/// consigne) — donc depuis l'heure réellement interprétée par les modèles.
DateTime departDeLaCourse({String? heure, String? dateStr}) {
  final ZtCourse c = ZtCourse(
    numCourse: kCourse,
    anchor: 'R${kReunion}C$kCourse',
    nom: 'PRIX_ARB53_BRANCHEMENT',
    heure: heure ?? kHeureDepartParDefaut,
    distance: '2700',
    prix: '50000',
    type: 'Trot Attelé',
    piste: 'Sable',
    categorie: 'D',
    isQuinte: true,
    pronosticZt: const <int>[1, 2, 3],
    partants: const <ZtPartant>[],
    dateStr: dateStr ?? kDateStrDepart,
  );
  return c.heureDateTime;
}

DateTime instantEgalT10({String? heure, String? dateStr}) =>
    departDeLaCourse(heure: heure, dateStr: dateStr)
        .subtract(const Duration(minutes: 10));

DateTime instantAvantT10({String? heure, String? dateStr}) =>
    instantEgalT10(heure: heure, dateStr: dateStr)
        .subtract(const Duration(seconds: 1));

DateTime instantApresT10({String? heure, String? dateStr}) =>
    instantEgalT10(heure: heure, dateStr: dateStr)
        .add(const Duration(seconds: 1));

const int kReunion = 2;
const int kCourse = 3;

/// Timestamp PMU (ms) d'un départ situé [dans] après [kInstantDeReference].
///
/// ⚠️ RELATIF À L'INSTANT DE RÉFÉRENCE UNIQUE, jamais un `DateTime.now()`
///    indépendant : deux lectures d'horloge pour une même course laisseraient
///    le départ et son identité diverger. Aucune date absolue non plus — elle
///    deviendrait un jour passé, et le contrôle de non-fuite refuserait alors,
///    à juste titre, une acquisition que le test croit légitime.
int _departDans(Duration dans) =>
    kInstantDeReference.add(dans).millisecondsSinceEpoch;

/// Course PMU telle que `PmuProvider` la reçoit — l'heure est CONNUE.
PmuCourse _coursePmu({Duration dans = const Duration(hours: 4)}) => PmuCourse(
      numReunion: kReunion,
      numOrdre: kCourse,
      libelle: 'PRIX_ARB53_BRANCHEMENT',
      libelleCourt: 'PRIX_ARB53',
      heureDepart: DateTime.fromMillisecondsSinceEpoch(_departDans(dans)),
      heureDepartConnue: true,
      distance: 2700,
      discipline: 'TROT_ATTELE',
      specialite: 'TROT_ATTELE',
      montantPrix: 50000,
      nombrePartants: 9,
      statut: 'PROGRAMME',
      participantsLoaded: false,
    );

/// Réponse réelle de l'endpoint `/pronostics` (structure mesurée).
///
/// ⚠️ `cote_prob` EST UNE CHAÎNE de la forme `"6/1"`, pas un nombre.
///    `EquidiaSelection.fromJson` fait `as String?` : y placer un `double`
///    lève un `TypeError`, absorbé par le `catch` de `fetchPronostics`, qui
///    rend alors `null`. Mesure : c'était la cause des trois échecs B1/B4/B5 —
///    un défaut de FIXTURE, pas de production. La forme réelle est donc
///    reproduite ici telle que la source la publie.
Map<String, Object?> _reponsePronostics({
  int numR = kReunion,
  int numC = kCourse,
  List<int> classement = const <int>[5, 2, 7, 1, 9],
  String signature = 'DATAHIPPIQUE',
}) {
  return <String, Object?>{
    // ★ MIDI SOLAIRE UTC du jour d'identité : voir [_dateReunionSourceMs].
    //   L'ancienne valeur (`kInstantDeReference`, soit « maintenant ») pouvait
    //   basculer en J+1 côté Paris alors que `_dateStr` restait en J côté UTC.
    'dateReunion': _dateReunionSourceMs,
    'numeroReunion': numR,
    'numeroCourse': numC,
    'source': 'DATAHIPPIQUE',
    'signature': signature,
    'selection': <Object?>[
      for (int i = 0; i < classement.length; i++)
        <String, Object?>{
          'rang': i + 1,
          'num_partant': classement[i],
          'cote_prob': '${6 - i}/1',
        },
    ],
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory racine;
  late DepotSqlite depot;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    // ── Isolation ARB-50 ────────────────────────────────────────────────
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await IaMemoryService.instance.recharger();
    await PontElo.instance.fermer();

    racine = Directory.systemTemp.createTempSync('l2_e5_branchement_');
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    final bool ok = await PontElo.instance.ouvrir(racineForcee: racine.path);
    expect(ok, isTrue);
    depot = PontElo.instance.depotPourSauvegarde!;

    CoteTrackerService.instance.arreter();
    await CoteTrackerService.instance.viderCachePourResetComplet();
  });

  tearDown(() async {
    PmuProvider.surConservationConfirmee = null;
    DataRefreshService.instance.retablirHorlogeCloturePourTest();
    DataRefreshService.instance.retablirCloturePourTest();
    CoteTrackerService.instance.arreter();
    await CoteTrackerService.instance.viderCachePourResetComplet();
    await PontElo.instance.fermer();
    if (racine.existsSync()) racine.deleteSync(recursive: true);
  });

  // ─── Outils ────────────────────────────────────────────────────────────

  /// Exécute [corps] avec un client HTTP simulé qui sert [reponse] à
  /// l'endpoint `/pronostics` et une réponse vide partout ailleurs.
  Future<T> avecReponsePronostics<T>(
    Map<String, Object?> reponse,
    Future<T> Function() corps, {
    int codePronostics = 200,
  }) {
    final http.Client client = MockClient((http.Request request) async {
      final String chemin = request.url.path;
      if (chemin.contains('/pronostics')) {
        return http.Response(
          jsonEncode(reponse),
          codePronostics,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      }
      // Tout le reste : programme vide, contrat minimal, jamais une exception.
      return http.Response(
        jsonEncode(<String, Object?>{
          'programme': <String, Object?>{'reunions': <Object?>[]},
        }),
        200,
        headers: const <String, String>{'content-type': 'application/json'},
      );
    });
    return http.runWithClient(corps, () => client);
  }

  /// Provider dont le chargement initial est TERMINÉ (réseau simulé vide).
  Future<PmuProvider> providerPret() async {
    return avecReponsePronostics(
      _reponsePronostics(),
      () async {
        final PmuProvider p = PmuProvider();
        await p.sauvegardeTerminee();
        await p.reloadPredictions();
        return p;
      },
    );
  }

  /// Compte les lignes de `pronostics` RÉELLEMENT en base.
  Future<int> compterAcquisitions() async {
    final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
      'SELECT COUNT(*) AS n FROM pronostics',
      const <Object?>[],
    );
    return (l.first['n'] as num).toInt();
  }

  // ═══════════════════════════════════════════════════════════════════════
  //  B-1 → B-4 — L'ÉVÉNEMENT B PAR LE VRAI CHEMIN PUBLIC
  // ═══════════════════════════════════════════════════════════════════════
  group('B — événement B par PmuProvider.loadEquidiaPronostics', () {
    test('B1 — la conservation RÉELLE notifie le callback, une seule fois',
        () async {
      // ── Le callback est BRANCHÉ comme `main.dart` le branche. ─────────
      final List<({String dateIso, int reunion, int course})> recus =
          <({String dateIso, int reunion, int course})>[];
      PmuProvider.surConservationConfirmee = (String d, int r, int c) {
        recus.add((dateIso: d, reunion: r, course: c));
      };

      final PmuProvider provider = await providerPret();
      expect(await compterAcquisitions(), 0,
          reason: '★ aucune acquisition avant l\'appel');

      // ── La FIXTURE se prouve elle-même cohérente AVANT d'être servie. ──
      //    Sans cette mesure, une dérive de la fixture ne se manifesterait que
      //    par un refus du contrôle d'identité — donc serait indistinguable
      //    d'un défaut de production. On rejoue ici EXACTEMENT le parsing de
      //    `EquidiaPronostics.fromJson` (instant UTC → jour de Paris) sur la
      //    valeur réellement publiée.
      expect(
        jourParis(DateTime.fromMillisecondsSinceEpoch(
          _dateReunionSourceMs,
          isUtc: true,
        )).toIso8601String().substring(0, 10),
        _dateIso,
        reason: '★ la source annonce le jour que le provider interroge',
      );

      // ── LE CHEMIN PUBLIC, avec le VRAI client HTTP simulé. ───────────
      final EquidiaPronostics? prono = await avecReponsePronostics(
        _reponsePronostics(),
        () => provider.loadEquidiaPronostics(
          _coursePmu(),
          reunion: PmuReunion(
            numOfficiel: kReunion,
            hippodrome: 'VINCENNES',
            hippodromeCode: 'VIN',
            hippodromeLong: 'HIPPODROME DE PARIS-VINCENNES',
            dateStr: _dateStr,
            courses: <PmuCourse>[_coursePmu()],
          ),
        ),
      );

      expect(prono, isNotNull, reason: '★ le pronostic a bien été récupéré');

      // `_conserverPronostic` est lancé sans attente (`unawaited`) : on laisse
      // l'écriture aboutir avant de mesurer. Sans cette attente, on mesurerait
      // « pas encore commencée », pas « perdue ».
      await Future<void>.delayed(const Duration(milliseconds: 200));

      // ── 1. La ligne existe VRAIMENT en base. ─────────────────────────
      expect(await compterAcquisitions(), 1,
          reason: '★ la conservation a réellement eu lieu');

      // ── 2. Le callback a été notifié APRÈS cette écriture. ───────────
      expect(recus, hasLength(1),
          reason: '★ l\'événement B est notifié UNE fois');
      expect(recus.single.dateIso, _dateIso,
          reason: '★ la notification porte l\'identité canonique');
      expect(recus.single.reunion, kReunion);
      expect(recus.single.course, kCourse);

      provider.dispose();
    });

    test('B2 — aucun callback quand la réponse est VIDE (rien n\'est conservé)',
        () async {
      int notifications = 0;
      PmuProvider.surConservationConfirmee = (String d, int r, int c) {
        notifications++;
      };

      final PmuProvider provider = await providerPret();

      // `selection` vide : `loadEquidiaPronostics` rend `null` sans écrire.
      final EquidiaPronostics? prono = await avecReponsePronostics(
        <String, Object?>{
          // ★ MIDI SOLAIRE UTC du jour d'identité : voir [_dateReunionSourceMs].
          'dateReunion': _dateReunionSourceMs,
          'numeroReunion': kReunion,
          'numeroCourse': kCourse,
          'source': 'DATAHIPPIQUE',
          'signature': 'DATAHIPPIQUE',
          'selection': <Object?>[],
        },
        () => provider.loadEquidiaPronostics(_coursePmu()),
      );

      expect(prono, isNull, reason: '★ une sélection vide n\'est pas un pronostic');
      await Future<void>.delayed(const Duration(milliseconds: 150));

      expect(await compterAcquisitions(), 0,
          reason: '★ RIEN n\'a été écrit');
      expect(notifications, 0,
          reason: '★ ★ l\'événement B n\'est PAS notifié sans conservation '
              'réelle — c\'est précisément ce que le §2 exige');

      provider.dispose();
    });

    test('B3 — un échec HTTP ne notifie PAS (aucune conservation)', () async {
      int notifications = 0;
      PmuProvider.surConservationConfirmee = (String d, int r, int c) {
        notifications++;
      };

      final PmuProvider provider = await providerPret();

      final EquidiaPronostics? prono = await avecReponsePronostics(
        _reponsePronostics(),
        () => provider.loadEquidiaPronostics(_coursePmu()),
        codePronostics: 503,
      );

      expect(prono, isNull, reason: '★ HTTP 503 ⇒ aucun pronostic');
      await Future<void>.delayed(const Duration(milliseconds: 150));

      expect(await compterAcquisitions(), 0,
          reason: '★ ★ aucune écriture en base');
      expect(notifications, 0,
          reason: '★ ★ aucune notification : un échec n\'est jamais présenté '
              'comme une acquisition réussie');

      provider.dispose();
    });

    test('B4 — une réponse d\'une AUTRE course est refusée, sans notification',
        () async {
      int notifications = 0;
      PmuProvider.surConservationConfirmee = (String d, int r, int c) {
        notifications++;
      };

      final PmuProvider provider = await providerPret();

      // La source répond pour R5C8 alors qu'on interroge R2C3.
      final EquidiaPronostics? prono = await avecReponsePronostics(
        _reponsePronostics(numR: 5, numC: 8),
        () => provider.loadEquidiaPronostics(_coursePmu()),
      );

      expect(prono, isNotNull,
          reason: 'la couche HTTP rend la réponse telle quelle');
      await Future<void>.delayed(const Duration(milliseconds: 200));

      expect(await compterAcquisitions(), 0,
          reason: '★ ★ le contrôle d\'identité REFUSE : rien n\'est rangé sous '
              'une identité qui n\'est pas la sienne');
      expect(notifications, 0,
          reason: '★ ★ un refus n\'est pas une acquisition');

      provider.dispose();
    });

    test('B5 — deux acquisitions successives notifient DEUX fois, sans doublon',
        () async {
      final List<int> notifies = <int>[];
      PmuProvider.surConservationConfirmee = (String d, int r, int c) {
        notifies.add(c);
      };

      final PmuProvider provider = await providerPret();

      await avecReponsePronostics(
        _reponsePronostics(classement: const <int>[5, 2, 7, 1, 9]),
        () => provider.loadEquidiaPronostics(_coursePmu()),
      );
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(await compterAcquisitions(), 1);

      // ★ Le cache RAM du provider retiendrait la seconde requête : on le vide
      //   par le moyen que le provider expose — un provider NEUF, comme après
      //   un redémarrage. C'est le cas réel d'un second rafraîchissement.
      final PmuProvider second = await providerPret();
      await avecReponsePronostics(
        _reponsePronostics(classement: const <int>[7, 5, 1, 2, 9]),
        () => second.loadEquidiaPronostics(_coursePmu()),
      );
      await Future<void>.delayed(const Duration(milliseconds: 200));

      expect(await compterAcquisitions(), 2,
          reason: '★ un classement DIFFÉRENT est une nouvelle acquisition');
      expect(notifies, hasLength(2),
          reason: '★ ★ chaque conservation réelle notifie, et elle seule');

      provider.dispose();
      second.dispose();
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  R4 — LE DÉCLENCHEUR DE CLÔTURE EST ATTEINT DEPUIS LE SERVICE RÉEL
  //  §5 : « ne pas dépendre exclusivement d'une acquisition PMU, d'une fiche
  //        ouverte ou d'un pari validé ».
  // ═══════════════════════════════════════════════════════════════════════
  group('R4 — la clôture T−10 est branchée dans DataRefreshService', () {
    test('R4-1 — la clôture est ATTEINTE par le service, sans pari ni fiche',
        () async {
      // ── Un T₀ réel, écrit par le cycle transactionnel. ────────────────
      //    ⚠️ Le départ est dans le référentiel de COURSE ([kDateStrDepart]) :
      //       c'est cette identité que `ZtCourse.heureDateTime` recombinera.
      final ZtCourse course = ZtCourse(
        numCourse: kCourse,
        anchor: 'R${kReunion}C$kCourse',
        nom: 'PRIX_ARB53_BRANCHEMENT',
        heure: kHeureDepartParDefaut,
        distance: '2700',
        prix: '50000',
        type: 'Trot Attelé',
        piste: 'Sable',
        categorie: 'D',
        isQuinte: true,
        pronosticZt: const <int>[1, 2, 3, 4, 5],
        partants: List<ZtPartant>.generate(
          9,
          (int i) => ZtPartant(
            numero: '${i + 1}',
            nom: 'CHEVAL_${i + 1}',
            driver: 'D${i + 1}',
            entraineur: 'E${i + 1}',
            proprietaire: 'P${i + 1}',
            gains: '${1000 * (i + 1)}',
            record: '1\'10"${i % 10}',
            musique: '1a2a3a${(i % 5) + 1}a',
            cote: '${3.0 + i + 1}',
            ageSexe: '5 M',
            poids: 57.0 + i + 1,
            placeDepartInt: i + 1,
            joursRepos: 10 + i + 1,
            hippodromeActuel: 'VINCENNES',
            statsJockeyCsv: 'J${i + 1}|15|40|12',
            statsHippodromeCsv: 'V|20|45|15',
            statsEntraineurCsv: 'E${i + 1}|12|33|8',
            eloRating: 1500.0 + (i + 1) * 12.0,
            eloNbCourses: 18,
            eloVariationMois: 3.0,
            statsTerrainCsv: 'bon|6|2|4',
            gainsDernierAn: (i + 1) * 5000,
          ),
        ),
        dateStr: kDateStrDepart,
      );

      final ResultatRaccordementT0 t0 =
          await RaccordementCycleT0(depot: depot).capturerSiAbsent(
        course,
        partantsProduits: IaPronosticEngine.analyserCourse(course),
        instantReference: kInstantDeReference,
      );
      expect(t0.issue, IssueRaccordementT0.captureEcrite, reason: '$t0');

      // ── L'instant injecté est APRÈS T−10 du départ réel (20:00). ─────
      final DateTime depart = course.heureDateTime;
      DataRefreshService.instance.injecterHorlogeCloturePourTest(
        () => depart.subtract(const Duration(minutes: 5)),
      );

      // ── ★ ON APPELLE LE SERVICE, pas le déclencheur : c'est ce qui
      //    distingue « méthode qui marche » de « branchement effectif ».
      final ResultatCloture c = await DataRefreshService.instance
          .cloturerPronosticsT10PourTest(<ZtReunion>[
        ZtReunion(
          code: 'R$kReunion',
          lieu: 'VINCENNES',
          discipline: 'Trot',
          dateStr: kDateStrDepart,
          courses: <ZtCourse>[course],
        ),
      ]);

      expect(c.verrousPoses, 1, reason: '★ ${c.diagnostic}');
      expect(c.ecritureEffective, isTrue);

      // ── Le verrou est réellement en base. ────────────────────────────
      final List<Map<String, Object?>> v = await depot.requeteBruteParametree(
        'SELECT COUNT(*) AS n FROM c56_verrou',
        const <Object?>[],
      );
      expect((v.first['n'] as num).toInt(), 1,
          reason: '★ ★ le verrou existe en base, posé par le SERVICE');

      // ── ★ ET SANS AUCUN PARI, SANS AUCUNE ACQUISITION PMU. ───────────
      expect(await compterAcquisitions(), 0,
          reason: '★ aucune acquisition PMU n\'était nécessaire');
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList('user_predictions_v2'), isNull,
          reason: '★ aucun pari n\'existait, et la clôture n\'en a créé aucun');
    });

    test('R4-2 — sans T₀ ni pari ni acquisition, le service reste inoffensif',
        () async {
      // ⚠️ CORRECTION D'UN ATTENDU FAUX, CONSERVÉE ICI.
      //    J'avais injecté `DateTime.now()`. Or le départ est à 20:00 et
      //    l'instant courant peut fort bien être ANTÉRIEUR à T−10 : le
      //    déclencheur rendait alors `encoreOuvert` — à juste titre. C'est mon
      //    attendu qui était faux, pas le comportement. On se place donc
      //    FRANCHEMENT après T−10 pour mesurer le cas « il n'y a rien à figer ».
      final ZtCourse course = ZtCourse(
        numCourse: kCourse,
        anchor: 'R${kReunion}C$kCourse',
        nom: 'PRIX_ARB53_BRANCHEMENT',
        heure: kHeureDepartParDefaut,
        distance: '2700',
        prix: '50000',
        type: 'Trot Attelé',
        piste: 'Sable',
        categorie: 'D',
        isQuinte: true,
        pronosticZt: const <int>[1, 2, 3],
        partants: const <ZtPartant>[],
        dateStr: kDateStrDepart,
      );

      DataRefreshService.instance.injecterHorlogeCloturePourTest(
        () => course.heureDateTime.subtract(const Duration(minutes: 1)),
      );

      final ResultatCloture c = await DataRefreshService.instance
          .cloturerPronosticsT10PourTest(<ZtReunion>[
        ZtReunion(
          code: 'R$kReunion',
          lieu: 'VINCENNES',
          discipline: 'Trot',
          dateStr: kDateStrDepart,
          courses: <ZtCourse>[course],
        ),
      ]);

      // ★ Aucun T₀ : rien à figer, et ce n'est PAS un défaut technique.
      expect(c.ecritureEffective, isFalse,
          reason: '★ rien n\'est annoncé comme écrit');
      expect(c.defautTechnique, isFalse,
          reason: '★ « rien à figer » n\'est pas un échec : ${c.diagnostic}');
      expect(c.issues.values, contains(IssueCloture.sansReferenceT0));

      final List<Map<String, Object?>> v = await depot.requeteBruteParametree(
        'SELECT COUNT(*) AS n FROM c56_verrou',
        const <Object?>[],
      );
      expect((v.first['n'] as num).toInt(), 0,
          reason: '★ aucun verrou inventé');
    });
  });
}
