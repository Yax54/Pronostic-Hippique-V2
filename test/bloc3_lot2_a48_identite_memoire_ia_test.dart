// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 2 — MANDAT CORRECTIF A48
//  IDENTITÉ DE LA MÉMOIRE IA : SEPT TÉMOINS OBLIGATOIRES (§3)
//
//  ── DÉFAUT VISÉ (mesuré avant correction) ─────────────────────────────────
//  La clé historique `iaMemKey` d'un ticket était utilisée COMME IDENTITÉ de
//  la mémoire IA, sans contrôle de concordance :
//    • avant l'écriture du résultat officiel (`alert_service.dart`) ;
//    • avant deux lectures de favori IA (`alert_service.dart`) ;
//    • dans `mes_paris_screen._blocReussiteTicket` et
//      `paris_detail_screen._ficheTicket` ;
//    • et jusque dans le PRODUCTEUR (`bet_bottom_sheet`), qui forgeait
//      `(99, numCourse + 1000)` et `'${overrideKey}_ia'` quand `overrideKey`
//      était fourni.
//  Conséquence : une clé portant le jour civil du DÉPART (J+1) ou un couple
//  réunion/course contradictoire devenait une PREUVE d'identité, et le
//  résultat d'une course pouvait être enregistré sous l'identité d'une AUTRE.
//
//  ── AUTORITÉ (mandat §2) ──────────────────────────────────────────────────
//  jour officiel du PROGRAMME + numéro de réunion + numéro de course.
//  `iaMemKey` n'est qu'une clé STOCKÉE : elle n'est exploitable que si elle
//  CONCORDE. Sinon : clé canonique si l'identité officielle est démontrée,
//  sinon état indéterminé — AUCUNE écriture erronée.
//
//  ── ISOLEMENT RÉEL DE `AlertService` (mandat §3, 3ᵉ témoin de méthode) ────
//  Ce fichier n'appelle JAMAIS `DataRefreshService.init()`, ni
//  `DataRefreshService.refresh()`, ni aucune de ses récupérations. Le seul
//  chemin exercé est :
//      AlertService.instance.ajouterSuivi(...)
//      AlertService.init()  →  _checkAlerts()  →  _fetchResultatAuto()
//                           →  IaMemoryService.enregistrerResultat()
//
//  PREUVE D'ISOLATION (témoin T-A48-ISO) : sans `AlertService.init()`, et
//  sans aucun appel de `DataRefreshService`, RIEN n'est écrit. Le seul fait
//  d'ouvrir le watchdog produit l'écriture. L'attribution est donc certaine —
//  aucune récupération parallèle ne peut masquer un défaut.
//
//  ⚠️ AUCUNE assertion n'est affaiblie, aucune méthode privée n'est appelée,
//     aucune formule de production n'est touchée (gradient, poids, seuils,
//     TOP3, ELO, formules financières, règles de conservation : intacts).
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/arrivee_officielle_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/elo_service.dart';
import 'package:pronostic_hippique/services/ia_archive_service.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';
import 'support/double_canal_file_notifs.dart';

// ─────────────────────────── Outils de formatage ───────────────────────────

String _fmt(DateTime d) => '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

/// Arrivée officielle du jour de PROGRAMME (servie par le faux serveur).
const List<int> _arriveeOfficielle = <int>[7, 4, 2, 9, 1];

const Map<String, double> _scoresA = <String, double>{
  '7': 95.0, '4': 88.0, '2': 70.0, '9': 60.0, '1': 55.0,
  '3': 40.0, '5': 30.0, '6': 20.0, '8': 25.0,
};
const Map<String, double> _scoresB = <String, double>{
  '3': 95.0, '5': 88.0, '6': 70.0, '8': 60.0, '2': 55.0,
  '7': 40.0, '4': 30.0, '1': 20.0, '9': 25.0,
};

const Map<String, double> _poidsDefaut = <String, double>{
  'forme': 0.25, 'gains': 0.13, 'record': 0.10, 'cote': 0.08,
  'constance': 0.09, 'victoires': 0.04, 'discipline': 0.02,
  'distSpec': 0.08, 'jockey': 0.07, 'repos': 0.03, 'hippo': 0.04,
  'entraineur': 0.04, 'elo': 0.05, 'terrain': 0.05, 'divergence': 0.04,
  'poidsRel': 0.03, 'progression': 0.03, 'mouvCote': 0.06,
  'placeDepart': 0.03,
};

// ─────────────────────── Faux serveur PMU discriminant ─────────────────────

/// Journal des dates réellement demandées (prouve la discrimination).
final List<String> _datesRapports = <String>[];
void _viderJournal() => _datesRapports.clear();

/// Jour de PROGRAMME du scénario courant (JJMMAAAA).
late String _jourProgramme;

/// Jour civil de l'INSTANT DE DÉPART (JJMMAAAA).
late String _jourDepart;

/// Instant officiel du départ : 40 minutes avant maintenant.
///
/// −40 min choisit DÉTERMINISTEMENT le seul chemin « résultat » de
/// `_checkAlerts` (`diffMin <= -10`), sans fenêtre imminente (0 < d <= 15),
/// sans alerte de départ (−2..0), sans alerte « en cours » (−30..−2, et
/// désactivée par défaut) : aucun autre chemin n'est sollicité.
late DateTime _depart;

void _fixerCas({bool departApresMinuit = false}) {
  final DateTime maintenant = DateTime.now();
  final DateTime depart = maintenant.subtract(const Duration(minutes: 40));
  if (departApresMinuit) {
    // Cas PC-02 : la course du programme de J part à J+1 (jour civil du départ
    // ≠ jour du programme). On garde l'instant de départ dans les 24 h pour
    // que `AlertService._load()` ne purge pas le ticket.
    _jourDepart = _fmt(depart);
    _jourProgramme = _fmt(depart.subtract(const Duration(days: 1)));
  } else {
    _jourDepart = _fmt(depart);
    _jourProgramme = _fmt(depart);
  }
  _depart = depart;
}

Map<String, dynamic> _bloc(String type, List<String> combinaisons,
        int centimes, {required String libelle}) =>
    <String, dynamic>{
      'typePari': type,
      'rapports': <Map<String, dynamic>>[
        for (final c in combinaisons)
          <String, dynamic>{
            'combinaison': c,
            'libelle': libelle,
            'dividendePourUnEuro': centimes,
          },
      ],
    };

String _rapportsDuJour() => json.encode(<dynamic>[
      _bloc('E_SIMPLE_GAGNANT', <String>['7'], 1800,
          libelle: 'e-Simple Gagnant'),
      _bloc('E_SIMPLE_PLACE', <String>['7', '4', '2'], 420,
          libelle: 'e-Simple Placé'),
      _bloc('E_QUINTE_PLUS', <String>[_arriveeOfficielle.join('-')], 12000,
          libelle: 'e-Quinté+ Ordre'),
    ]);

String? _dateDansUrl(Uri url) {
  final m = RegExp(r'/programme/(\d{8})').firstMatch(url.path);
  return m?.group(1);
}

/// Sert les rapports UNIQUEMENT pour le jour de programme demandé ; toute
/// autre journée reçoit un 404 motivé. Aucun corps n'est prérempli à la place
/// de la production.
Future<T> _avecPmu<T>(Future<T> Function() action) {
  final client = MockClient((http.Request request) async {
    const Map<String, String> entetes = {'content-type': 'application/json'};
    final String p = request.url.path;
    final String? date = _dateDansUrl(request.url);
    if (p.contains('rapports-definitifs')) {
      _datesRapports.add(date ?? '?');
      if (date == _jourProgramme) {
        return http.Response(_rapportsDuJour(), 200, headers: entetes);
      }
      return http.Response('[]', 404, headers: entetes);
    }
    // Aucun autre appel n'est attendu sur ce chemin isolé.
    return http.Response('{"message":"non sollicite"}', 404, headers: entetes);
  });
  return http.runWithClient(action, () => client);
}

// ─────────────────────────────── État simulé ───────────────────────────────

IaPronostic _pronostic({
  required String cle,
  required DateTime date,
  required Map<String, double> scores,
}) =>
    IaPronostic(
      courseKey: cle,
      nomCourse: 'PRIX A48',
      hippodrome: 'VINCENNES',
      discipline: 'Trot Attelé',
      datePronostic: date,
      scoresIA: scores,
      scoresCriteres: const <String, ScoresCriteres>{},
      confiancePredite: 70.0,
      typePariConseille: 'Simple Gagnant',
      resultatsReels: false,
      arriveeReelle: null,
    );

Map<String, Object> _prefs({
  List<String> pronostics = const <String>[],
  List<String> tracked = const <String>[],
}) =>
    <String, Object>{
      'ia_precision_migrated_v3': true,
      'ia_poids_v3': json.encode({
        ..._poidsDefaut,
        'nbMisesAJour': 0,
        'calibrationScore': 50.0,
      }),
      'ia_seuils_v1': json.encode({}),
      'ia_precision_v2': json.encode({}),
      'ia_stats_labels_v1': json.encode({}),
      'ia_stats_types_v1': <String>[],
      'ia_journal_v2': <String>[],
      'ia_pronostics_v2': pronostics,
      'tracked_courses_v1': tracked,
    };

/// Remise à zéro complète, SANS aucun appel de `DataRefreshService` autre que
/// le vidage de sa mémoire (méthode publique de test, sans réseau ni écriture).
Future<void> _reset({
  List<IaPronostic> pronostics = const <IaPronostic>[],
  List<TrackedCourse> tracked = const <TrackedCourse>[],
}) async {
  SharedPreferences.setMockInitialValues(_prefs(
    pronostics:
        pronostics.map((p) => json.encode(p.toJson())).toList(growable: false),
    tracked:
        tracked.map((t) => json.encode(t.toJson())).toList(growable: false),
  ));
  SharedPreferences.resetStatic();
  ZoneTurfService.viderCachePourResetComplet();
  DataRefreshService.instance.viderMemoirePourResetComplet();
  AlertService.instance.reinitialiserChaineFilePourTest();
  await EloService.instance.reinitialiser();
  await ArriveeOfficielleService.instance.charger();
  IaArchiveService.instance.oublierChargementPourTest();
  await IaMemoryService.instance.recharger();
  await AlertService.instance.recharger();
}

/// Attend la fin RÉELLE des traitements d'`AlertService` : récupérations en
/// vol et écritures en vol, sans durée arbitraire.
Future<void> _attendreFinDesTraitements() async {
  await AlertService.instance.attendreResultatsEnVolPourTest();
  await AlertService.instance.attendreEmissionsEnVolPourTest();
  for (var passe = 0; passe < 5; passe++) {
    await Future<void>.delayed(Duration.zero);
    await AlertService.instance.attendreResultatsEnVolPourTest();
    await AlertService.instance.attendreEmissionsEnVolPourTest();
  }
}

Future<void> _viderSuivi() async {
  for (final k in AlertService.instance.trackedCourses.keys.toList()) {
    await AlertService.instance.retirerSuivi(k);
  }
}

/// Ticket tel que la PRODUCTION le construit (mêmes champs, même identité).
TrackedCourse _ticket({
  required String storageKey,
  String? jourProgramme,
  String? iaMemKey,
  int numReunion = 1,
  int numCourse = 1,
}) =>
    TrackedCourse(
      numReunion: numReunion,
      numCourse: numCourse,
      nomCourse: 'PRIX A48',
      hippodrome: 'VINCENNES',
      heureDepart: _depart,
      jourProgramme: jourProgramme,
      numeroCheval: 7,
      nomCheval: 'CHEVAL_7',
      miseEngagee: 20.0,
      typePari: 'Simple Gagnant',
      numerosJoues: const <int>[7],
      numerosDansOrdre: const <int>[7],
      codePmuOfficiel: 'E_SIMPLE_GAGNANT',
      cote: 18.0,
      scoreIA: 70.0,
      iaMemKey: iaMemKey,
      storageKey: storageKey,
    );

/// Exécute le chemin isolé : suivi → watchdog → acquisition → mémoire IA.
Future<void> _jouerLeCheminIsole(TrackedCourse ticket) async {
  await AlertService.instance.ajouterSuivi(ticket, overrideKey: ticket.storageKey);
  await _avecPmu(() async {
    await AlertService.init();
    await _attendreFinDesTraitements();
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    // Le double de canal est le préalable documenté de `AlertService.recharger()`
    // (voir `test/support/double_canal_file_notifs.dart`).
    installerDoubleCanalFileNotifs(null);
    _fixerCas();
    _viderJournal();
  });

  tearDown(_viderSuivi);

  // ══════════════════════════════════════════════════════════════════════
  //  T-A48-ISO — ATTRIBUTION CERTAINE DE L'ÉCRITURE À `AlertService`
  //  (isolement RÉEL vis-à-vis de `DataRefreshService`)
  // ══════════════════════════════════════════════════════════════════════
  test('T-A48-ISO — l\'écriture ne peut venir que d\'AlertService : sans son '
      'watchdog, rien n\'est écrit, et DataRefreshService n\'est jamais '
      'sollicité', () async {
    final String cleProg = 'R1C1_$_jourProgramme';
    await _reset(pronostics: <IaPronostic>[
      _pronostic(
        cle: cleProg,
        date: DateTime.parse(
          '${_jourProgramme.substring(4, 8)}-${_jourProgramme.substring(2, 4)}'
          '-${_jourProgramme.substring(0, 2)}',
        ),
        scores: _scoresA,
      ),
    ]);

    // Le ticket est créé et suivi, MAIS `AlertService.init()` n'est pas appelé.
    final TrackedCourse ticket = _ticket(
      storageKey: '${cleProg}_iso',
      jourProgramme: _jourProgramme,
      iaMemKey: cleProg,
    );
    await AlertService.instance
        .ajouterSuivi(ticket, overrideKey: ticket.storageKey);

    // ① Aucun watchdog, aucun rafraîchissement : rien ne doit être écrit.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(IaMemoryService.instance.getPronostic(cleProg)!.resultatsReels, isFalse,
        reason: '① sans chemin de production, la mémoire IA reste intacte');
    expect(DataRefreshService.instance.reunions, isEmpty,
        reason: '① ISOLEMENT : aucune donnée de programme n\'est chargée — '
            'aucune récupération parallèle ne peut écrire à notre place');
    expect(_datesRapports, isEmpty,
        reason: '① ISOLEMENT : aucune requête n\'est partie');

    // ② Le seul fait d'ouvrir le watchdog produit l'écriture.
    await _avecPmu(() async {
      await AlertService.init();
      await _attendreFinDesTraitements();
    });

    expect(IaMemoryService.instance.getPronostic(cleProg)!.resultatsReels, isTrue,
        reason: '② l\'écriture est produite par le SEUL chemin AlertService');
    expect(_datesRapports, isNotEmpty,
        reason: '② l\'acquisition a bien eu lieu');
    expect(DataRefreshService.instance.reunions, isEmpty,
        reason: '② ISOLEMENT : toujours aucun programme chargé — la preuve '
            'd\'attribution n\'est pas masquée par DataRefreshService');
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T-A48-1 — TÉMOIN 1 : clé historique CONCORDANTE
  // ══════════════════════════════════════════════════════════════════════
  test('T-A48-1 — clé historique concordante : elle est conservée et le '
      'résultat officiel est enregistré sous SON identité', () async {
    final String cle = 'R1C1_$_jourProgramme';
    await _reset(pronostics: <IaPronostic>[
      _pronostic(cle: cle, date: _depart, scores: _scoresA),
    ]);

    await _jouerLeCheminIsole(_ticket(
      storageKey: '${cle}_t1',
      jourProgramme: _jourProgramme,
      iaMemKey: cle,
    ));

    final IaPronostic? p = IaMemoryService.instance.getPronostic(cle);
    // ignore: avoid_print
    print('[MESURE T-A48-1] cle=$cle resultatsReels=${p?.resultatsReels} '
        'arrivee=${p?.arriveeReelle}');
    expect(p, isNotNull);
    expect(p!.resultatsReels, isTrue,
        reason: 'le résultat officiel est enregistré sous la clé historique '
            'concordante — elle est CONSERVÉE telle quelle');
    expect(p.arriveeReelle, isNotNull);
    expect(p.arriveeReelle!.take(5).toList(), _arriveeOfficielle);
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T-A48-2 — TÉMOIN 2 : clé historique portant le jour du DÉPART (J+1)
  // ══════════════════════════════════════════════════════════════════════
  test('T-A48-2 — clé historique portant le jour civil du DÉPART : elle est '
      'écartée, et le résultat est écrit sous le jour du PROGRAMME', () async {
    _fixerCas(departApresMinuit: true);
    final String cleProg = 'R1C1_$_jourProgramme';
    final String cleDepart = 'R1C1_$_jourDepart';
    expect(cleProg, isNot(cleDepart),
        reason: 'HARNAIS : les deux journées sont distinctes (cas PC-02)');

    await _reset(pronostics: <IaPronostic>[
      _pronostic(cle: cleProg, date: _depart, scores: _scoresA),
    ]);

    await _jouerLeCheminIsole(_ticket(
      storageKey: '${cleProg}_t2',
      jourProgramme: _jourProgramme,
      iaMemKey: cleDepart, // ← clé contradictoire : jour du départ
    ));

    final IaPronostic? prog = IaMemoryService.instance.getPronostic(cleProg);
    final IaPronostic? depart = IaMemoryService.instance.getPronostic(cleDepart);
    // ignore: avoid_print
    print('[MESURE T-A48-2] cleProg=$cleProg resultatsReels=${prog?.resultatsReels}'
        ' | cleDepart=$cleDepart pronostic=${depart == null ? "absent" : depart.resultatsReels}');

    expect(prog, isNotNull);
    expect(prog!.resultatsReels, isTrue,
        reason: '★ le résultat officiel va au pronostic du JOUR DU PROGRAMME : '
            'la clé contradictoire a été écartée, la clé canonique utilisée');
    expect(prog.arriveeReelle!.take(5).toList(), _arriveeOfficielle);
    expect(depart, isNull,
        reason: '★ AUCUNE identité n\'a été créée sous le jour civil du départ');
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T-A48-3 — TÉMOIN 3 : clé historique à réunion / course CONTRADICTOIRES
  // ══════════════════════════════════════════════════════════════════════
  test('T-A48-3 — clé historique portant une autre réunion et une autre '
      'course : elle est écartée, aucune écriture sur une autre course',
      () async {
    final String cleProg = 'R1C1_$_jourProgramme';
    final String cleEtrangere = 'R2C5_$_jourProgramme';
    await _reset(pronostics: <IaPronostic>[
      _pronostic(cle: cleProg, date: _depart, scores: _scoresA),
      _pronostic(cle: cleEtrangere, date: _depart, scores: _scoresB),
    ]);

    await _jouerLeCheminIsole(_ticket(
      storageKey: '${cleProg}_t3',
      jourProgramme: _jourProgramme,
      iaMemKey: cleEtrangere, // ← réunion/course contradictoires
    ));

    final IaPronostic? prog = IaMemoryService.instance.getPronostic(cleProg);
    final IaPronostic? etranger =
        IaMemoryService.instance.getPronostic(cleEtrangere);
    // ignore: avoid_print
    print('[MESURE T-A48-3] prog.resultatsReels=${prog?.resultatsReels} '
        'etranger.resultatsReels=${etranger?.resultatsReels}');

    expect(prog!.resultatsReels, isTrue,
        reason: '★ le résultat est écrit sous la SEULE identité officielle '
            '(R1C1 du jour du programme), jamais sous la clé étrangère');
    expect(etranger!.resultatsReels, isFalse,
        reason: '★ le pronostic de l\'AUTRE course reste intact : aucune '
            'contamination, aucune écriture sur une course étrangère');
    expect(etranger.arriveeReelle, isNull);
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T-A48-4 — TÉMOIN 4 : aucune clé historique, identité officielle démontrée
  // ══════════════════════════════════════════════════════════════════════
  test('T-A48-4 — clé absente, identité officielle démontrée : la clé '
      'canonique rattache le résultat au bon pronostic', () async {
    final String cleProg = 'R1C1_$_jourProgramme';
    await _reset(pronostics: <IaPronostic>[
      _pronostic(cle: cleProg, date: _depart, scores: _scoresA),
    ]);

    await _jouerLeCheminIsole(_ticket(
      storageKey: '${cleProg}_t4',
      jourProgramme: _jourProgramme,
      iaMemKey: null, // ← aucune clé historique
    ));

    final IaPronostic? prog = IaMemoryService.instance.getPronostic(cleProg);
    // ignore: avoid_print
    print('[MESURE T-A48-4] resultatsReels=${prog?.resultatsReels} '
        'arrivee=${prog?.arriveeReelle}');
    expect(prog!.resultatsReels, isTrue,
        reason: 'la clé canonique R{nR}C{nC}_JJMMAAAA est construite depuis la '
            'seule identité officielle, et rattache le résultat au pronostic');
    expect(prog.arriveeReelle!.take(5).toList(), _arriveeOfficielle);
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T-A48-5 — TÉMOIN 5 : identité officielle INDÉTERMINÉE
  // ══════════════════════════════════════════════════════════════════════
  test('T-A48-5 — identité officielle indéterminée (jour du programme absent) : '
      'AUCUNE écriture, même avec une clé historique présente', () async {
    final String cleProg = 'R1C1_$_jourProgramme';
    await _reset(pronostics: <IaPronostic>[
      _pronostic(cle: cleProg, date: _depart, scores: _scoresA),
    ]);

    // Variante A : clé historique présente, jour de programme ABSENT.
    await _jouerLeCheminIsole(_ticket(
      storageKey: '${cleProg}_t5a',
      numReunion: 1,
      numCourse: 1,
      jourProgramme: null, // ← identité non démontrée
      iaMemKey: cleProg,
    ));

    // ignore: avoid_print
    print('[MESURE T-A48-5] datesRapports=${_datesRapports.toList()} '
        'resultatsReels=${IaMemoryService.instance.getPronostic(cleProg)?.resultatsReels}');

    expect(IaMemoryService.instance.getPronostic(cleProg)!.resultatsReels,
        isFalse,
        reason: '★ état indéterminé conservé : NI lecture, NI écriture — la clé '
            'historique n\'est pas une preuve d\'identité');
    expect(_datesRapports, isEmpty,
        reason: '★ aucune acquisition n\'est tentée : aucune date n\'est '
            'inventée (l\'instant de départ n\'est pas un jour de programme)');

    // Variante B : ni clé historique, ni jour de programme.
    await _viderSuivi();
    await _jouerLeCheminIsole(_ticket(
      storageKey: '${cleProg}_t5b',
      jourProgramme: null,
      iaMemKey: null,
    ));
    expect(IaMemoryService.instance.getPronostic(cleProg)!.resultatsReels,
        isFalse,
        reason: '★ sans identité démontrée, aucune écriture erronée n\'est '
            'possible — dans aucune des deux variantes');
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T-A48-6 — TÉMOIN 6 : deux pronostics, mêmes numéros, deux journées
  //             (mémoire ACTIVE et ARCHIVE)
  // ══════════════════════════════════════════════════════════════════════
  test('T-A48-6 — deux pronostics R1C1 sur deux journées : la clé historique '
      'désignant l\'AUTRE journée ne contamine ni la mémoire active ni '
      'l\'archive', () async {
    _fixerCas(departApresMinuit: true);
    final String cleProg = 'R1C1_$_jourProgramme';
    final String cleAutre = 'R1C1_$_jourDepart';
    await _reset(pronostics: <IaPronostic>[
      _pronostic(cle: cleProg, date: _depart, scores: _scoresA),
      _pronostic(cle: cleAutre, date: _depart, scores: _scoresB),
    ]);
    await IaArchiveService.instance.charger();

    // ── SÉMAGE DE L'ARCHIVE (témoin strict, aucune assertion conditionnelle) :
    //    une version ARCHIVÉE de la journée concurrente existe AVANT le
    //    chemin de production. Elle doit rester sans résultat et intacte.
    await IaArchiveService.instance.securiser(
      _pronostic(cle: cleAutre, date: _depart, scores: _scoresB),
      motif: 'graine_a48_temoin6',
    );
    final IaPronostic? archiveAvant =
        IaArchiveService.instance.versionRetenue(cleAutre);
    expect(archiveAvant, isNotNull,
        reason: 'HARNAIS : l\'archive de la journée concurrente est bien '
            'sécurisée AVANT l\'exécution du chemin de production');
    expect(archiveAvant!.resultatsReels, isFalse);

    // La clé historique du ticket désigne l'AUTRE journée (contradictoire).
    await _jouerLeCheminIsole(_ticket(
      storageKey: '${cleProg}_t6',
      jourProgramme: _jourProgramme,
      iaMemKey: cleAutre,
    ));

    final IaPronostic? prog = IaMemoryService.instance.getPronostic(cleProg);
    final IaPronostic? autre = IaMemoryService.instance.getPronostic(cleAutre);
    // ignore: avoid_print
    print('[MESURE T-A48-6] prog=${prog?.resultatsReels}/${prog?.arriveeReelle} '
        '| autre=${autre?.resultatsReels}/${autre?.arriveeReelle}');

    expect(prog!.resultatsReels, isTrue,
        reason: 'la journée du programme reçoit SON résultat officiel');
    expect(prog.arriveeReelle!.take(5).toList(), _arriveeOfficielle);
    expect(autre!.resultatsReels, isFalse,
        reason: '★ la journée concurrente n\'est PAS touchée : la clé '
            'historique qui la désignait a été écartée');
    expect(autre.arriveeReelle, isNull,
        reason: '★ aucune arrivée ne fuit vers l\'autre journée');
    expect(prog.scoresIA['7'], greaterThan(prog.scoresIA['3'] ?? 0),
        reason: 'les deux favoris IA restent distincts');
    expect(autre.scoresIA['3'], greaterThan(autre.scoresIA['7'] ?? 0));

    // ── ARCHIVE : la version retenue de l'autre journée reste sans résultat ──
    final IaPronostic? archivee =
        IaArchiveService.instance.versionRetenue(cleAutre);
    // ignore: avoid_print
    print('[MESURE T-A48-6b] archive(autre)='
        '${archivee == null ? "absente" : "resultats=${archivee.resultatsReels}"}');
    expect(archivee, isNotNull,
        reason: '★ l\'archive de la journée concurrente est TOUJOURS là — la '
            'correction n\'a supprimé ni migré aucune donnée');
    expect(archivee!.resultatsReels, isFalse,
        reason: '★ l\'ARCHIVE de l\'autre journée ne porte aucun résultat '
            'contaminant');
    expect(archivee.arriveeReelle, isNull,
        reason: '★ aucune arrivée n\'a fui dans l\'archive');
    expect(archivee.scoresIA['3'], 95.0,
        reason: '★ son contenu historique est intact');
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T-A48-7 — TÉMOIN 7 : conservation et relecture des données historiques
  //             après restauration
  // ══════════════════════════════════════════════════════════════════════
  test('T-A48-7 — clé spécifique légitime (_ia) conservée telle quelle, et '
      'données historiques intactes après sauvegarde puis restauration',
      () async {
    final String cleSpecifique = 'R1C1_${_jourProgramme}_ia';
    final String cleConcurrente = 'R1C1_${_jourDepart}_ia';

    await _reset(pronostics: <IaPronostic>[
      _pronostic(cle: cleSpecifique, date: _depart, scores: _scoresA),
    ]);
    await IaArchiveService.instance.charger();

    // Donnée HISTORIQUE placée dans l'archive (clé spécifique légitime).
    final IaPronostic historique = _pronostic(
      cle: cleConcurrente,
      date: _depart,
      scores: _scoresB,
    );
    await IaArchiveService.instance.securiser(historique, motif: 'test_a48');
    final Map<String, dynamic> sauvegarde =
        await IaArchiveService.instance.exporterPourBackup();
    // ignore: avoid_print
    print('[MESURE T-A48-7a] sauvegarde.mois=${sauvegarde['mois']}');

    // Le ticket porte la clé spécifique légitime, concordante.
    await _jouerLeCheminIsole(_ticket(
      storageKey: '${cleSpecifique}_t7',
      jourProgramme: _jourProgramme,
      iaMemKey: cleSpecifique,
    ));

    final IaPronostic? reluSpecifique =
        IaMemoryService.instance.getPronostic(cleSpecifique);
    // ignore: avoid_print
    print('[MESURE T-A48-7b] cleSpecifique=$cleSpecifique '
        'resultatsReels=${reluSpecifique?.resultatsReels} '
        'arrivee=${reluSpecifique?.arriveeReelle}');
    expect(reluSpecifique, isNotNull);
    expect(reluSpecifique!.resultatsReels, isTrue,
        reason: '★ la clé spécifique légitime (_ia) est CONSERVÉE TELLE QUELLE '
            'et c\'est elle qui porte le résultat — aucune réécriture');
    expect(reluSpecifique.arriveeReelle!.take(5).toList(), _arriveeOfficielle);

    // ── RESTAURATION : l'archive est vidée puis reconstruite depuis la
    //    sauvegarde exportée. Aucune donnée historique n\'est perdue.
    await IaArchiveService.instance.viderPourTest();
    expect(IaArchiveService.instance.versionRetenue(cleConcurrente), isNull,
        reason: 'HARNAIS : l\'archive est bien vide avant restauration');

    final ResultatRestaurationArchive res =
        await IaArchiveService.instance.restaurerDepuisBackup(sauvegarde);
    // ignore: avoid_print
    print('[MESURE T-A48-7c] restauration -> $res');

    expect(res.succes, isTrue,
        reason: 'la restauration de la sauvegarde réussit');
    expect(res.versionsAjoutees, greaterThan(0),
        reason: 'les versions historiques sont bien réintégrées');

    final IaPronostic? historiqueRelu =
        IaArchiveService.instance.versionRetenue(cleConcurrente);
    expect(historiqueRelu, isNotNull,
        reason: '★ la donnée HISTORIQUE est conservée et relue après '
            'restauration — aucune suppression, aucune migration');
    expect(historiqueRelu!.courseKey, cleConcurrente);
    expect(historiqueRelu.scoresIA['3'], 95.0,
        reason: '★ son contenu est intact (favori 3 à 95)');
    expect(historiqueRelu.resultatsReels, isFalse,
        reason: '★ et elle n\'a reçu aucun résultat parasite');

    // ── RELECTURE de la mémoire active après rechargement ────────────────
    await IaMemoryService.instance.recharger();
    final IaPronostic? apresRechargement =
        IaMemoryService.instance.getPronostic(cleSpecifique);
    expect(apresRechargement, isNotNull);
    expect(apresRechargement!.resultatsReels, isTrue,
        reason: '★ le résultat enregistré sous la clé spécifique survit au '
            'rechargement');
    expect(apresRechargement.arriveeReelle!.take(5).toList(), _arriveeOfficielle);
  });
}
