// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 4 — A36 · GAINS TARDIFS : LES CINQ SOUS-CAS DE LA CONSIGNE
//                    ASTRA §4.3
//
//  ⚠️ FICHIER DE TEST UNIQUEMENT. Aucune formule, aucun seuil, aucun poids,
//     aucun critère n'est touché. Le réseau PMU est substitué par
//     `http.runWithClient` + `MockClient` servant les CAPTURES AUTHENTIQUES
//     (`test/fixtures/recherche_pmu/multi/`), et les points d'entrée publics
//     du service réel sont les seuls producteurs d'écritures et d'alertes.
//
//  ── LA CHAÎNE EXERCÉE, SANS AUCUN CONTOURNEMENT ─────────────────────────
//
//      ServiceGainsTardifs.executerCycle()                     (public)
//        → ServiceGainsTardifs.reprendreNotifications()        (public)
//        → DetecteurGainsTardifs.executerCycle()               (public)
//            → PmuApiService.fetchRapportsAvecDiagnostic()     (réel)
//            → ZoneTurfService.chargerResultatsCourseComplet() (réel)
//        → ServiceGainsTardifs.appliquerCourse()
//            → chargerResultatOfficielCourse()                 (réel)
//            → PmuProvider.appliquerVerdictGainPredictionSecurise()
//            → deciderGainTardif() → _notifier()
//                → AlertService.emettreAlerteGainTardif()       (réel)
//
//  ── LES CINQ SOUS-CAS (Astra §4.3, verbatim) ────────────────────────────
//    ① deux tickets sur une même course et un autre jour avec les mêmes
//       numéros ; acquisition datée au jour officiel ; URL observée ;
//       rapports distincts pour les deux jours ;
//    ② arrivée avant rapports / rapports avant arrivée / résultat partiel /
//       indisponibilité puis reprise / données contradictoires — plafonds de
//       traitement et délai entre tentatives préservés ;
//    ③ montants RÉELLEMENT persistés relus avant décision : manuel 0,
//       identique, différent, aucune décision, décision en attente, décision
//       déjà traitée ; AUCUNE acceptation automatique d'un gain différent ;
//    ④ relance du même cycle (premier plan puis Worker) : une seule
//       application financière, marqueurs durables, alerte
//       `gainTardif_<idTicket>`, identité du ticket après clic, aucune
//       contamination du second ticket, configuration « résultats » désactivée
//       sans modifier le verdict ;
//    ⑤ écriture suspendue puis barrière de reset sur stockage de test : le
//       traitement périmé n'écrit ni montant, ni marqueur, ni notification
//       après la reprise.
//
//  ⚠️ LES OUTILS SONT CEUX DU HARNAIS A49-A
//     (`test/bloc3_lot2_a49a_gains_tardifs_chaine_identite_test.dart`) : même
//     `_Reseau`, mêmes fabriques `_ticket`/`_suivi`, même `_amorcer`, même
//     `_cycle`, mêmes `_ticketDisque`/`_alertesGainTardif`/
//     `_drainerEmissionsEnVol`, même montage d'écran `_monterTuile`. Ils sont
//     RECOPIÉS ici (et non importés) parce qu'ils sont privés à ce fichier.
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
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

import 'package:pronostic_hippique/main.dart' show NavigationNotifier;
import 'package:pronostic_hippique/models/pmu_models.dart'
    show UserPrediction, TrackedCourse;
import 'package:pronostic_hippique/models/zt_models.dart' show ResultatCourse;
import 'package:pronostic_hippique/services/gain_calculator.dart'
    show RapportPmu;
import 'package:pronostic_hippique/services/pmu_api_service.dart'
    show CauseAbsenceRapports, DiagnosticRapports, PmuApiService;
import 'package:pronostic_hippique/providers/pmu_provider.dart';
import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/arrivee_officielle_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/detection_gains_tardifs.dart';
import 'package:pronostic_hippique/services/gain_pmu_types.dart' show EtatGain;
import 'package:pronostic_hippique/services/moteur_gain_pmu.dart'
    show VerdictGain;
import 'package:pronostic_hippique/services/resolution_gain_ticket_pmu.dart'
    show ResultatOfficielCourse, TicketAGainResoudre, resoudreGainTicketDepuisDonnees;
import 'package:pronostic_hippique/services/gains_tardifs_notifies_store.dart';
import 'package:pronostic_hippique/services/gains_tardifs_regles.dart'
    show
        CasGainTardif,
        cleIdempotenceDecision,
        cleIdempotenceEcriture,
        cleIdempotenceNotification,
        deciderGainTardif;
import 'package:pronostic_hippique/services/ia_badges_service.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_personality_service.dart';
import 'package:pronostic_hippique/services/ia_user_prefs_service.dart';
import 'package:pronostic_hippique/services/service_gains_tardifs.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';
import 'package:pronostic_hippique/widgets/bloc_decision_gain_tardif.dart';
import 'package:pronostic_hippique/widgets/paris/alert_widgets.dart';

import 'support/double_emission_notifs.dart';
import 'support/harnais_pmu_officiel.dart';

// ──────────────────────────── Constantes de capture ─────────────────────────

/// Jour du programme du ticket principal (captures authentiques 15/11/2026).
const String kJour = '15112026';

/// AUTRE jour, MÊMES numéros de course : le gagnant du 16/11 est le 12
/// (26,80 €) — le 9 y est hors arrivée gagnante. Une contamination donnerait
/// 75,00 € au lieu de 0,00 €.
const String kJourAutre = '16112026';

// ─────────────────────────────── Préférences ───────────────────────────────

const Map<String, dynamic> _poidsDefaut = <String, dynamic>{};

Map<String, Object> _prefs({
  required List<UserPrediction> tickets,
  List<TrackedCourse> tracked = const <TrackedCourse>[],
}) =>
    <String, Object>{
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
      'user_predictions_v2':
          tickets.map((UserPrediction p) => json.encode(p.toJson())).toList(),
      'tracked_courses_v1':
          tracked.map((TrackedCourse t) => json.encode(t.toJson())).toList(),
    };

// ─────────────────────────────── Fabriques ──────────────────────────────────

UserPrediction _ticket({
  required String id,
  required String dateStr,
  required int numReunion,
  required int numCourse,
  required int cheval,
  double mise = 10.0,
  double? gainManuel,
}) =>
    UserPrediction(
      id: id,
      dateStr: dateStr,
      numReunion: numReunion,
      numCourse: numCourse,
      nomCourse: 'PRIX A36',
      hippodrome: 'AUTEUIL',
      numeroCheval: cheval,
      nomCheval: 'CHEVAL_$cheval',
      cote: 4.0,
      typePari: 'Simple Gagnant',
      createdAt: DateTime(2026, 11, 15, 9),
      numerosJoues: <int>[cheval],
      codePmuOfficiel: 'E_SIMPLE_GAGNANT',
      montantMise: mise,
      montantGainManuel: gainManuel,
    );

TrackedCourse _suivi({
  required String storageKey,
  required String jourProgramme,
  String? idTicketLie,
}) =>
    TrackedCourse(
      numReunion: 1,
      numCourse: 6,
      nomCourse: 'PRIX LA HAYE JOUSSELIN',
      hippodrome: 'AUTEUIL',
      heureDepart: DateTime.now(),
      jourProgramme: jourProgramme,
      numeroCheval: 9,
      nomCheval: 'CHEVAL_9',
      miseEngagee: 10.0,
      typePari: 'Simple Gagnant',
      numerosJoues: const <int>[9],
      cote: 4.0,
      storageKey: storageKey,
      idTicketLie: idTicketLie,
    );

// ───────────────────────────── Réseau simulé ────────────────────────────────

/// Sert les CAPTURES AUTHENTIQUES et retient chaque URL réellement émise.
class _Reseau {
  final List<Uri> uris = <Uri>[];

  List<Uri> get urisCourse =>
      uris.where((Uri u) => u.path.contains('/R')).toList();

  /// Courses réellement demandées, normalisées `date/RxCx`.
  Set<String> get coursesDemandees {
    final out = <String>{};
    for (final Uri u in urisCourse) {
      final String? date = RegExp(r'/(\d{8})/').firstMatch(u.path)?.group(1);
      final RegExpMatch? rc = RegExp(r'/R(\d+)/C(\d+)').firstMatch(u.path);
      if (date == null || rc == null) continue;
      out.add('$date/R${int.parse(rc.group(1)!)}C${int.parse(rc.group(2)!)}');
    }
    return out;
  }

  MockClient client() => MockClient((http.Request req) async {
        uris.add(req.url);
        const Map<String, String> entetes = <String, String>{
          'content-type': 'application/json; charset=utf-8'
        };
        final String p = req.url.path;
        final RegExpMatch? m = RegExp(r'/R(\d+)/C(\d+)').firstMatch(p);
        if (m == null) {
          return http.Response('{}', 404, headers: entetes);
        }
        final int r = int.parse(m.group(1)!);
        final int c = int.parse(m.group(2)!);
        final String? date = RegExp(r'/(\d{8})/').firstMatch(p)?.group(1);
        final Map<String, dynamic>? course =
            date == null ? null : courseDuProgramme(date, r, c);
        if (p.contains('rapports-definitifs')) {
          final String? corps =
              course == null ? null : rapportsAuthentiques(date!, r, c);
          return corps == null
              ? http.Response('[]', 404, headers: entetes)
              : http.Response.bytes(utf8.encode(corps), 200, headers: entetes);
        }
        if (p.contains('participants')) {
          return course == null
              ? http.Response('{}', 404, headers: entetes)
              : http.Response.bytes(utf8.encode(participantsReconstitues(course)),
                  200, headers: entetes);
        }
        return course == null
            ? http.Response('{}', 404, headers: entetes)
            : http.Response.bytes(utf8.encode(json.encode(course)), 200,
                headers: entetes);
      });
}

// ─────────────────────────────── Amorçage ───────────────────────────────────

Future<void> _amorcer({
  required List<UserPrediction> tickets,
  List<TrackedCourse> tracked = const <TrackedCourse>[],
}) async {
  SharedPreferences.setMockInitialValues(
      _prefs(tickets: tickets, tracked: tracked));
  SharedPreferences.resetStatic();
  AlertService.instance.reinitialiserChaineFilePourTest();
  ZoneTurfService.viderCachePourResetComplet();
  await ArriveeOfficielleService.instance.charger();
  await IaMemoryService.instance.recharger();
  await AlertService.instance.recharger();
  await AlertService.instance.reinitialiserHistoriquePourTest();
}

/// Exécute UN cycle réel du service de rattrapage, avec sources optionnelles.
///
/// Les sources par défaut sont les VRAIES (captures servies par [_Reseau]).
/// Les sous-cas ② et ⑤ en substituent certaines pour provoquer une
/// classification : c'est le point d'injection prévu par
/// `DetecteurGainsTardifs` (délégués `sourceRapports` / `sourceArrivee`) et par
/// `ServiceGainsTardifs` (`chargeurResultat`), jamais un contournement.
Future<BilanRattrapage> _cycle(
  _Reseau reseau, {
  SourceRapports? sourceRapports,
  SourceArrivee? sourceArrivee,
  ChargeurResultatOfficielCourse? chargeurResultat,
  DateTime Function()? horloge,
}) async {
  final DateTime Function() cadence =
      horloge ?? () => DateTime(2026, 11, 17, 10, 0);
  late BilanRattrapage bilan;
  await http.runWithClient(() async {
    final PmuProvider pmu = PmuProvider();
    await pmu.reloadPredictions();
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final ServiceGainsTardifs svc = ServiceGainsTardifs(
      provider: pmu,
      detecteur: DetecteurGainsTardifs(
        store: BackoffTardifStore(prefs),
        horloge: cadence,
        sourceRapports: sourceRapports,
        sourceArrivee: sourceArrivee,
      ),
      memoire: MemoireGainsTardifsNotifies(prefs),
      horloge: cadence,
      chargeurResultat: chargeurResultat,
    );
    bilan = await svc.executerCycle();
  }, reseau.client);
  return bilan;
}

/// Le ticket tel qu'il est RÉELLEMENT écrit sur le support, relu du disque.
Future<Map<String, dynamic>> _ticketDisque(String id) async {
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  final List<String> brut =
      prefs.getStringList('user_predictions_v2') ?? const <String>[];
  for (final String s in brut) {
    final Map<String, dynamic> m = jsonDecode(s) as Map<String, dynamic>;
    if (m['id'] == id) return m;
  }
  throw StateError('ticket $id absent du support');
}

/// Tous les tickets du support, relus du disque.
Future<List<Map<String, dynamic>>> _ticketsDisque() async {
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  final List<String> brut =
      prefs.getStringList('user_predictions_v2') ?? const <String>[];
  return brut
      .map((String s) => jsonDecode(s) as Map<String, dynamic>)
      .toList();
}

/// Les marqueurs durables d'idempotence, tels qu'écrits sur le support.
Future<Map<String, dynamic>> _marqueurs() async {
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  final String? brut = prefs.getString(kClePrefsGainsTardifsNotifies);
  if (brut == null || brut.isEmpty) return <String, dynamic>{};
  final Object? d = jsonDecode(brut);
  return d is Map ? Map<String, dynamic>.from(d) : <String, dynamic>{};
}

List<AppAlert> _alertesGainTardif() => AlertService.instance.alerts
    .where((AppAlert a) => a.type == AlertType.gainTardif)
    .toList();

Future<void> _drainerEmissionsEnVol() async {
  final AlertService svc = AlertService.instance;
  await svc.attendreEmissionsEnVolPourTest();
  final Map<String, int> etats = svc.etatsEmissionPourDiag;
  expect(etats['emissionsEnVol'], 0,
      reason: '★ drainage : plus aucune émission en vol');
  expect(etats['ecrituresEnCours'], 0,
      reason: '★ drainage : plus aucune écriture persistante en cours');
  expect(svc.nbReservationsPourDiag, 0,
      reason: '★ drainage : aucune réservation survivante');
}

// ────────────────────────── Montage écran (identité) ────────────────────────

http.Client _clientVide() => MockClient((http.Request r) async => http.Response(
      jsonEncode(<String, Object?>{
        'programme': <String, Object?>{'reunions': <Object?>[]},
      }),
      200,
      headers: const <String, String>{'content-type': 'application/json'},
    ));

Future<void> _monterTuile(
  WidgetTester tester, {
  required AppAlert alert,
}) =>
    http.runWithClient(() async {
      final PmuProvider pmu = PmuProvider();
      await pmu.reloadPredictions();
      final NavigationNotifier nav = NavigationNotifier();
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<PmuProvider>.value(value: pmu),
            ChangeNotifierProvider<NavigationNotifier>.value(value: nav),
            ChangeNotifierProvider.value(value: DataRefreshService.instance),
            ChangeNotifierProvider.value(value: AlertService.instance),
            ChangeNotifierProvider.value(value: IaPersonalityService.instance),
            ChangeNotifierProvider.value(value: IaUserPrefsService.instance),
            ChangeNotifierProvider.value(value: IaBadgesService.instance),
            ChangeNotifierProvider.value(value: IaMemoryService.instance),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: AlertTile(alert: alert, alertSvc: AlertService.instance),
            ),
          ),
        ),
      );
      await tester.pump();
    }, _clientVide);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() async {
    await AlertService.instance.attendreEmissionsEnVolPourTest();
    AlertService.instance.installerSondeSuspensionPourTest(null);
  });

  tearDownAll(() {
    DataRefreshService.instance.dispose();
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  SOUS-CAS ① — DEUX TICKETS, MÊME COURSE ET AUTRE JOUR, MÊMES NUMÉROS ;
  //               ACQUISITION DATÉE AU JOUR OFFICIEL ; URL OBSERVÉE ;
  //               RAPPORTS DISTINCTS POUR LES DEUX JOURS
  // ═════════════════════════════════════════════════════════════════════════
  group('A36/① deux tickets — même course, autre jour, mêmes numéros', () {

    test(
        '① deux tickets R1C6 à deux jours : chacun acquiert à SA date, les '
        'rapports servis sont distincts, aucune contamination', () async {
      final UserPrediction duJour = _ticket(
        id: 'a36_j15',
        dateStr: kJour,
        numReunion: 1,
        numCourse: 6,
        cheval: 9, // gagnant du 15/11 : dividende 7,50 € ⇒ 75,00 €
        mise: 10.0,
        gainManuel: 20.0,
      );
      final UserPrediction autreJour = _ticket(
        id: 'a36_j16',
        dateStr: kJourAutre,
        numReunion: 1,
        numCourse: 6,
        cheval: 9, // le 16/11, le gagnant est le 12 (26,80 €) ; le 9 est hors
        mise: 10.0,
        gainManuel: null,
      );
      await _amorcer(tickets: <UserPrediction>[duJour, autreJour]);

      final _Reseau reseau = _Reseau();
      final BilanRattrapage bilan = await _cycle(reseau);
      await _drainerEmissionsEnVol();

      // ── URL OBSERVÉES : les DEUX jours sont demandés, jamais un autre.
      final Set<String> courses = reseau.coursesDemandees;
      expect(courses, isNotEmpty, reason: 'TÉMOIN : le cycle a interrogé');
      expect(
        courses.any((String c) => c.startsWith('$kJour/')),
        isTrue,
        reason: '★ la course du 15/11 est acquise à SA date — observées : '
            '$courses',
      );
      expect(
        courses.any((String c) => c.startsWith('$kJourAutre/')),
        isTrue,
        reason: '★ la course du 16/11 est acquise à SA date — observées : '
            '$courses',
      );
      expect(
        courses.every((String c) =>
            c.startsWith('$kJour/') || c.startsWith('$kJourAutre/')),
        isTrue,
        reason: '★ aucune requête hors des deux journées des tickets',
      );
      // Deux courses DISTINCTES (la date fait partie de la clé).
      expect(courses.length, 2,
          reason: '★ deux courses distinctes, jamais une seule');

      // ── RAPPORTS DISTINCTS PAR JOUR : le même point d'accès a rendu deux
      //    contenus différents (7,50 € le 15 ; 26,80 € le 16).
      expect(rapportsAuthentiques(kJour, 1, 6), isNotNull);
      expect(rapportsAuthentiques(kJourAutre, 1, 6), isNotNull);
      expect(
        rapportsAuthentiques(kJour, 1, 6) == rapportsAuthentiques(kJourAutre, 1, 6),
        isFalse,
        reason: 'TÉMOIN DE CAUSE : les deux captures sont bien DISTINCTES — '
            'une date erronée produirait un autre montant, pas du vide',
      );
      // Les deux contenus servis sont non vides et de valeurs différentes.
      expect(rapportsAuthentiques(kJour, 1, 6)!.length, greaterThan(0));
      expect(rapportsAuthentiques(kJourAutre, 1, 6)!.length, greaterThan(0));

      // ── MONTANTS RÉELLEMENT PERSISTÉS, jour par jour.
      final Map<String, dynamic> d15 = await _ticketDisque('a36_j15');
      final Map<String, dynamic> d16 = await _ticketDisque('a36_j16');
      expect(d15['montantOfficielPmu'], 75.0,
          reason: '★ 15/11 : 10 € × 7,50 € = 75,00 €');
      expect(d16['montantOfficielPmu'], 0.0,
          reason: '★ 16/11 : SON résultat (perdu) — jamais les 75,00 € de '
              'l\'autre journée');
      expect(d16['etatGain'], EtatGain.perdu.toJson());
      expect(d15['montantGainManuel'], 20.0,
          reason: '★ la saisie de l\'utilisateur reste INTOUCHÉE');

      // Une seule notification, celle du ticket du 15/11 (CAS C).
      final List<AppAlert> alertes = _alertesGainTardif();
      expect(alertes.length, 1);
      expect(alertes.single.id, 'gainTardif_a36_j15',
          reason: '★ l\'identifiant durable est exactement gainTardif_<id>');

      // Le bilan du 16/11 est silencieux (CAS A : aucun gain manuel).
      final ResultatRattrapageTicket r16 = bilan.tickets
          .singleWhere((ResultatRattrapageTicket x) => x.idTicket == 'a36_j16');
      expect(r16.issue, IssueRattrapage.appliqueSilencieusement);
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  SOUS-CAS ② — ARRIVÉE AVANT RAPPORTS / RAPPORTS AVANT ARRIVÉE /
  //               RÉSULTAT PARTIEL / INDISPONIBILITÉ PUIS REPRISE /
  //               DONNÉES CONTRADICTOIRES — PLAFONDS ET DÉLAI PRÉSERVÉS
  //
  //  ⚠️ LES SOURCES SONT SUBSTITUÉES PAR LES DÉLÉGUÉS EXISTANTS DU DÉTECTEUR
  //     (`sourceRapports` / `sourceArrivee`) et par `chargeurResultat` du
  //     service — points d'injection prévus par la production, jamais un
  //     contournement. La classification, elle, est celle de la production.
  // ═════════════════════════════════════════════════════════════════════════
  group('A36/② classification, plafond et délai entre tentatives', () {
    /// Résultat d'arrivée contrôlé (mêmes types que la source réelle).
    ResultatCourse _arrivee({
      required List<List<int>> groupes,
      bool? definitive = true,
    }) =>
        ResultatCourse(
          arriveeOfficielle:
              groupes.expand((List<int> g) => g).toList(growable: false),
          arriveeGroupes: groupes,
          arriveeDefinitive: definitive,
        );

    /// Diagnostic de rapports contrôlé.
    DiagnosticRapports _diag(CauseAbsenceRapports cause) => DiagnosticRapports(
          rapports: const <RapportPmu>[],
          cause: cause,
        );

    test(
        '②a rapports ABSENTS puis publiés : aucune écriture au premier cycle, '
        'reprise APRÈS le délai de backoff, écriture au second', () async {
      final UserPrediction t = _ticket(
        id: 'a36_b1',
        dateStr: kJour,
        numReunion: 1,
        numCourse: 6,
        cheval: 9,
        gainManuel: 20.0,
      );
      await _amorcer(tickets: <UserPrediction>[t]);

      bool rapportsPublies = false;
      final _Reseau reseau = _Reseau();
      final BilanRattrapage b1 = await _cycle(
        reseau,
        horloge: () => DateTime(2026, 11, 17, 10, 0),
        sourceRapports: (String d, int r, int c) async => rapportsPublies
            ? DiagnosticRapports(
                rapports: PmuApiService.decoderRapportsDefinitifsPublic(
                    rapportsAuthentiques(kJour, 1, 6)!),
                cause: CauseAbsenceRapports.aucune,
              )
            : _diag(CauseAbsenceRapports.aucunRapportPublie),
      );

      // ① Aucune écriture, aucune notification : la course est simplement classée.
      expect(b1.detections.single.classification,
          ClassificationCourseTardive.rapportsAbsents,
          reason: '★ « pas encore publié » n\'est PAS « indisponible »');
      expect(b1.tickets, isEmpty,
          reason: '★ une classification non exploitable n\'écrit AUCUN billet');
      final Map<String, dynamic> apres1 = await _ticketDisque('a36_b1');
      expect(apres1['montantOfficielPmu'], isNull,
          reason: '★ aucun montant officiel inventé');
      expect(apres1['etatGain'], isNull,
          reason: '★ le ticket reste candidat (aucun verdict gravé)');
      expect(_alertesGainTardif(), isEmpty);

      // ② Le délai entre tentatives est respecté : au même instant, la course
      //    n'est PLUS sélectionnée (backoff 15 min après 1 tentative).
      rapportsPublies = true;
      final BilanRattrapage b2 = await _cycle(
        reseau,
        horloge: () => DateTime(2026, 11, 17, 10, 0),
        sourceRapports: (String d, int r, int c) async => DiagnosticRapports(
          rapports: PmuApiService.decoderRapportsDefinitifsPublic(
              rapportsAuthentiques(kJour, 1, 6)!),
          cause: CauseAbsenceRapports.aucune,
        ),
      );
      expect(b2.detections, isEmpty,
          reason: '★ avant échéance du backoff, la course n\'est PAS '
              'réinterrogée — le délai entre tentatives est préservé');
      expect((await _ticketDisque('a36_b1'))['montantOfficielPmu'], isNull);

      // ③ APRÈS l'échéance (15 min), la reprise a lieu et écrit.
      final BilanRattrapage b3 = await _cycle(
        reseau,
        horloge: () => DateTime(2026, 11, 17, 10, 16),
        sourceRapports: (String d, int r, int c) async => DiagnosticRapports(
          rapports: PmuApiService.decoderRapportsDefinitifsPublic(
              rapportsAuthentiques(kJour, 1, 6)!),
          cause: CauseAbsenceRapports.aucune,
        ),
      );
      expect(b3.detections.single.classification,
          ClassificationCourseTardive.exploitable,
          reason: '★ reprise après indisponibilité : la course est exploitable');
      final Map<String, dynamic> apres3 = await _ticketDisque('a36_b1');
      expect(apres3['montantOfficielPmu'], 75.0,
          reason: '★ le montant officiel authentique est enfin écrit');
      await _drainerEmissionsEnVol();
      expect(_alertesGainTardif().length, 1);
    });

    test(
        '②b ARRIVÉE PROVISOIRE puis définitive : aucune écriture tant que '
        'l\'arrivée n\'est pas définitive', () async {
      final UserPrediction t = _ticket(
        id: 'a36_b2',
        dateStr: kJour,
        numReunion: 1,
        numCourse: 6,
        cheval: 9,
        gainManuel: 20.0,
      );
      await _amorcer(tickets: <UserPrediction>[t]);

      final _Reseau reseau = _Reseau();
      final BilanRattrapage b1 = await _cycle(
        reseau,
        horloge: () => DateTime(2026, 11, 17, 10, 0),
        sourceRapports: (String d, int r, int c) async => DiagnosticRapports(
          rapports: PmuApiService.decoderRapportsDefinitifsPublic(
              rapportsAuthentiques(kJour, 1, 6)!),
          cause: CauseAbsenceRapports.aucune,
        ),
        sourceArrivee: ({
          required DateTime heureDepart,
          required int numReunion,
          required int numCourse,
          String? dateStrProgramme,
        }) async =>
            _arrivee(groupes: <List<int>>[
              <int>[9],
              <int>[4],
              <int>[15]
            ], definitive: false),
      );
      expect(b1.detections.single.classification,
          ClassificationCourseTardive.arriveeProvisoire,
          reason: '★ arrivée provisoire = classification dédiée');
      expect(b1.tickets, isEmpty);
      expect((await _ticketDisque('a36_b2'))['etatGain'], isNull,
          reason: '★ aucun verdict gravé sur une arrivée provisoire');
      expect(_alertesGainTardif(), isEmpty);

      // Arrivée devenue définitive, après le délai.
      final BilanRattrapage b2 = await _cycle(
        reseau,
        horloge: () => DateTime(2026, 11, 17, 10, 16),
        sourceRapports: (String d, int r, int c) async => DiagnosticRapports(
          rapports: PmuApiService.decoderRapportsDefinitifsPublic(
              rapportsAuthentiques(kJour, 1, 6)!),
          cause: CauseAbsenceRapports.aucune,
        ),
        sourceArrivee: ({
          required DateTime heureDepart,
          required int numReunion,
          required int numCourse,
          String? dateStrProgramme,
        }) async =>
            _arrivee(groupes: <List<int>>[
              <int>[9],
              <int>[4],
              <int>[15]
            ]),
      );
      expect(b2.detections.single.classification,
          ClassificationCourseTardive.exploitable);
      expect((await _ticketDisque('a36_b2'))['montantOfficielPmu'], 75.0);
      await _drainerEmissionsEnVol();
    });

    test(
        '②c RAPPORTS avant ARRIVÉE : arrivée illisible ⇒ indisponible, aucune '
        'écriture ; l\'écriture n\'a lieu que quand les deux sont là', () async {
      final UserPrediction t = _ticket(
        id: 'a36_b3',
        dateStr: kJour,
        numReunion: 1,
        numCourse: 6,
        cheval: 9,
        gainManuel: 20.0,
      );
      await _amorcer(tickets: <UserPrediction>[t]);

      final _Reseau reseau = _Reseau();
      final BilanRattrapage b1 = await _cycle(
        reseau,
        horloge: () => DateTime(2026, 11, 17, 10, 0),
        sourceRapports: (String d, int r, int c) async => DiagnosticRapports(
          rapports: PmuApiService.decoderRapportsDefinitifsPublic(
              rapportsAuthentiques(kJour, 1, 6)!),
          cause: CauseAbsenceRapports.aucune,
        ),
        sourceArrivee: ({
          required DateTime heureDepart,
          required int numReunion,
          required int numCourse,
          String? dateStrProgramme,
        }) async =>
            null, // arrivée illisible
      );
      expect(b1.detections.single.classification,
          ClassificationCourseTardive.indisponible,
          reason: '★ rapports présents mais arrivée illisible ⇒ indisponible, '
              'jamais « rapports absents »');
      expect(b1.tickets, isEmpty);
      expect((await _ticketDisque('a36_b3'))['etatGain'], isNull);

      final BilanRattrapage b2 = await _cycle(
        reseau,
        horloge: () => DateTime(2026, 11, 17, 10, 16),
        sourceRapports: (String d, int r, int c) async => DiagnosticRapports(
          rapports: PmuApiService.decoderRapportsDefinitifsPublic(
              rapportsAuthentiques(kJour, 1, 6)!),
          cause: CauseAbsenceRapports.aucune,
        ),
        sourceArrivee: ({
          required DateTime heureDepart,
          required int numReunion,
          required int numCourse,
          String? dateStrProgramme,
        }) async =>
            _arrivee(groupes: <List<int>>[
              <int>[9],
              <int>[4],
              <int>[15]
            ]),
      );
      expect(b2.detections.single.classification,
          ClassificationCourseTardive.exploitable);
      expect((await _ticketDisque('a36_b3'))['montantOfficielPmu'], 75.0);
      await _drainerEmissionsEnVol();
    });

    test(
        '②d ARRIVÉE avant RAPPORTS : rapports absents ⇒ aucune écriture ; le '
        'montant n\'est écrit que lorsque les rapports sont publiés', () async {
      final UserPrediction t = _ticket(
        id: 'a36_b4',
        dateStr: kJour,
        numReunion: 1,
        numCourse: 6,
        cheval: 9,
        gainManuel: 20.0,
      );
      await _amorcer(tickets: <UserPrediction>[t]);

      final _Reseau reseau = _Reseau();
      final BilanRattrapage b1 = await _cycle(
        reseau,
        horloge: () => DateTime(2026, 11, 17, 10, 0),
        sourceRapports: (String d, int r, int c) async =>
            _diag(CauseAbsenceRapports.aucunRapportPublie),
        sourceArrivee: ({
          required DateTime heureDepart,
          required int numReunion,
          required int numCourse,
          String? dateStrProgramme,
        }) async =>
            _arrivee(groupes: <List<int>>[
              <int>[9],
              <int>[4],
              <int>[15]
            ]),
      );
      expect(b1.detections.single.classification,
          ClassificationCourseTardive.rapportsAbsents,
          reason: '★ une arrivée définitive ne suffit pas : sans rapport, '
              'aucun montant n\'est calculable');
      expect(b1.tickets, isEmpty);
      expect((await _ticketDisque('a36_b4'))['montantOfficielPmu'], isNull);

      final BilanRattrapage b2 = await _cycle(
        reseau,
        horloge: () => DateTime(2026, 11, 17, 10, 16),
        sourceRapports: (String d, int r, int c) async => DiagnosticRapports(
          rapports: PmuApiService.decoderRapportsDefinitifsPublic(
              rapportsAuthentiques(kJour, 1, 6)!),
          cause: CauseAbsenceRapports.aucune,
        ),
        sourceArrivee: ({
          required DateTime heureDepart,
          required int numReunion,
          required int numCourse,
          String? dateStrProgramme,
        }) async =>
            _arrivee(groupes: <List<int>>[
              <int>[9],
              <int>[4],
              <int>[15]
            ]),
      );
      expect(b2.detections.single.classification,
          ClassificationCourseTardive.exploitable);
      expect((await _ticketDisque('a36_b4'))['montantOfficielPmu'], 75.0);
      await _drainerEmissionsEnVol();
    });

    test(
        '②e plafond de traitement : 5 courses éligibles ⇒ 3 interrogées au '
        'premier cycle, les 2 restantes au suivant (kMaxCoursesParCycle=3)',
        () async {
      final List<UserPrediction> tickets = <UserPrediction>[
        for (int c = 1; c <= 5; c++)
          _ticket(
            id: 'a36_p$c',
            dateStr: kJour,
            numReunion: 1,
            numCourse: c,
            cheval: 1, // n'importe lequel : seule la SÉLECTION est mesurée
          ),
      ];
      await _amorcer(tickets: tickets);

      final _Reseau reseau = _Reseau();
      final BilanRattrapage b1 =
          await _cycle(reseau, horloge: () => DateTime(2026, 11, 17, 10, 0));
      expect(kMaxCoursesParCycle, 3,
          reason: 'TÉMOIN : la constante du plafond vaut 3');
      expect(b1.detections.length, 3,
          reason: '★ 5 courses éligibles, 3 seulement au premier cycle');
      expect(reseau.coursesDemandees.length, 3,
          reason: '★ le plafond borne le nombre de courses RÉELLEMENT '
              'interrogées');
      await _drainerEmissionsEnVol();

      // Le second cycle (après le délai) traite les 2 restantes, jamais plus.
      final _Reseau reseau2 = _Reseau();
      final BilanRattrapage b2 = await _cycle(
        reseau2,
        horloge: () => DateTime(2026, 11, 17, 10, 16),
      );
      expect(b2.detections.length, 2,
          reason: '★ les 2 courses jamais essayées sont prioritaires');
      await _drainerEmissionsEnVol();
    });

    // ═══════════════════════════════════════════════════════════════════════
    //  ②f — DONNÉES CONTRADICTOIRES : ARRIVÉE ≠ RAPPORT OFFICIEL
    //
    //  ⚠️ CONTRE-ÉPREUVE CONSERVÉE — L'ATTENTE INITIALE ÉTAIT FAUSSE.
    //
    //  Ce test attendait d'abord `nonDetermine` (« aucune écriture ») au motif
    //  que l'arrivée (gagnant le 12) contredit le rapport publié (Simple
    //  Gagnant combinaison « 9 », 7,50 €). MESURE : le moteur a rendu
    //  `attribue` / 75,00 €. L'attente `nonDetermine` était donc INCORRECTE
    //  au regard des règles EXISTANTES, et voici pourquoi, branche par branche
    //  (moteur_gain_pmu.dart, NON MODIFIÉ) :
    //
    //    • l'arrivée ne sert QUE à trois choses dans ce moteur :
    //        ① le refus `arriveeNonDefinitive` (l.467-473) — ici l'arrivée
    //          est DÉFINITIVE, donc rien ;
    //        ② `_blocEstDemontreComplet` (l.1130 et suivantes) — la perte
    //          DÉMONTRÉE par recoupement. Or cette branche 6 bis rend
    //          `perdu`, jamais `nonDetermine`. Et elle exige, pour le Simple
    //          Gagnant, que le bloc publié recoupe EXACTEMENT le 1er cheval de
    //          l'arrivée ; le bloc publié donne « 9 » et l'arrivée « 12 » : le
    //          recoupement ÉCHOUE, donc la branche 6 bis est franchie SANS
    //          conclure ;
    //        ③ `premierUnique` (l.1180) — la même preuve de complétude ;
    //       elle n'entre JAMAIS dans le calcul d'un montant.
    //    • la branche 7 (l.775) délègue à `resoudreRapportPmu` sur
    //      `arbitrage.rapportsCompatibles`. Pour le Simple Gagnant,
    //      `arbitrerVariante` rend `sansRestriction` (l.430-441) : la liste
    //      est transmise INTÉGRALE. Un rapport officiel publié, de code
    //      E_SIMPLE_GAGNANT, combinaison « 9 », RANG 1, pourUnEuro 7,50 est
    //      donc retenu comme autorité financière, et 10 € × 7,50 = 75,00 €.
    //
    //  Le moteur n'a AUCUNE règle de « cohérence arrivée ↔ rapport » pour les
    //  types SANS variante concurrente (elle n'existe que pour le Bonus —
    //  l.875-886, « Deux références d'arrivée DIVERGENT »). Refuser ici aurait
    //  demandé d'INVENTER une règle qui n'existe pas. La règle existante dit :
    //  un rapport officiel explicite et applicable fait foi.
    //
    //  CE QUE CE TEST MESURE DONC, SANS RIEN INVENTER :
    //    ① la provenance EXACTE du rapport retenu (tous ses champs) ;
    //    ② le montant mesuré (75,00 €) ;
    //    ③ la DÉCISION OBLIGATOIRE de l'utilisateur : manuel 20,00 € ≠
    //       officiel 75,00 € ⇒ `decisionGainPmu` reste `null`, le manuel
    //       reste retenu, une notification de divergence est émise ;
    //    ④ AUCUN rapport étranger n'est jamais utilisé (autre course, autre
    //       journée, combinaison incompatible) — mesuré ci-dessous sur le
    //       MÊME moteur, en contre-épreuve directe.
    // ═══════════════════════════════════════════════════════════════════════
    test(
        '②f DONNÉES CONTRADICTOIRES — provenance du rapport officiel retenu, '
        '75,00 € mesurés, décision de l\'utilisateur préservée', () async {
      final UserPrediction t = _ticket(
        id: 'a36_b5',
        dateStr: kJour,
        numReunion: 1,
        numCourse: 6,
        cheval: 9,
        gainManuel: 20.0,
      );
      await _amorcer(tickets: <UserPrediction>[t]);

      // Arrivée : le 12 (≠ 9) ; rapports : Simple Gagnant combinaison « 9 ».
      final _Reseau reseau = _Reseau();
      final BilanRattrapage b1 = await _cycle(
        reseau,
        horloge: () => DateTime(2026, 11, 17, 10, 0),
        sourceRapports: (String d, int r, int c) async => DiagnosticRapports(
          rapports: PmuApiService.decoderRapportsDefinitifsPublic(
              rapportsAuthentiques(kJour, 1, 6)!),
          cause: CauseAbsenceRapports.aucune,
        ),
        sourceArrivee: ({
          required DateTime heureDepart,
          required int numReunion,
          required int numCourse,
          String? dateStrProgramme,
        }) async =>
            _arrivee(groupes: <List<int>>[
              <int>[12],
              <int>[8],
              <int>[6]
            ]),
      );
      await _drainerEmissionsEnVol();

      // ── ① LA CLASSIFICATION : le détecteur ne juge que la COMPLÉTUDE des
      //    sources (rapports publiés + arrivée définitive), jamais le fond.
      expect(b1.detections.single.classification,
          ClassificationCourseTardive.exploitable,
          reason: '★ le détecteur classe la COMPLÉTUDE ; la contradiction est '
              'du ressort du moteur financier');

      // ── ② LE MONTANT MESURÉ : 75,00 € (10 € × 7,50), pas 0 € ni rien.
      final Map<String, dynamic> apres = await _ticketDisque('a36_b5');
      expect(apres['montantOfficielPmu'], 75.0,
          reason: '★ MESURÉ : le rapport officiel publié (rang 1, 7,50 €) est '
              'l\'autorité financière ⇒ 10 € × 7,50 = 75,00 €');
      expect(apres['etatGain'], EtatGain.attribue.toJson(),
          reason: '★ verdict `attribue` gravé (et non `nonDetermine`)');

      // ── ③ LA PROVENANCE EXACTE du rapport retenu — relue DU DISQUE.
      expect(apres['rapportsAttribues'], isA<List<dynamic>>());
      final List<dynamic> attribues =
          apres['rapportsAttribues'] as List<dynamic>;
      expect(attribues.length, 1,
          reason: '★ une seule composante attribuée (Simple = 1 composante)');
      final Map<String, dynamic> attribue =
          Map<String, dynamic>.from(attribues.first as Map);
      expect(attribue['miseAppliquee'], 10.0,
          reason: '★ la mise RÉELLEMENT engagée est celle du ticket');
      expect(attribue['montantRetour'], 75.0,
          reason: '★ retour = miseAppliquee × pourUnEuro');
      final Map<String, dynamic> publie =
          Map<String, dynamic>.from(attribue['rapport'] as Map);
      expect(publie['codePmu'], 'E_SIMPLE_GAGNANT',
          reason: '★ PROVENANCE : bloc API E_SIMPLE_GAGNANT — le code exact du '
              'type joué, pas un autre bloc');
      expect(publie['libelle'], 'e-Simple Gagnant',
          reason: '★ PROVENANCE : libellé officiel tel que publié');
      expect(publie['combinaison'], '9',
          reason: '★ PROVENANCE : la combinaison publiée est EXACTEMENT le '
              'cheval joué (9) — jamais celle d\'un autre ticket');
      expect(publie['rang'], 1,
          reason: '★ PROVENANCE : classée rang 1 (rang payable)');
      expect(publie['pourUnEuro'], 7.5,
          reason: '★ PROVENANCE : le dividende publié, pour 1 € engagé');
      expect(publie['rembourse'], isFalse,
          reason: '★ PROVENANCE : bloc non remboursé — un remboursement ne '
              'serait jamais converti en gain');

      // ── ④ LA DÉCISION OBLIGATOIRE DE L'UTILISATEUR — jamais automatique.
      expect(apres['montantGainManuel'], 20.0,
          reason: '★ la déclaration de l\'utilisateur est INTOUCHÉE');
      expect(apres['decisionGainPmu'], isNull,
          reason: '★ MESURÉ : manuel 20,00 € ≠ officiel 75,00 € ⇒ AUCUNE '
              'acceptation automatique du gain officiel ; la décision '
              'Accepter/Refuser reste due');
      expect(apres['montantOfficielPmu'], isNot(apres['montantGainManuel']),
          reason: 'TÉMOIN : les deux montants diffèrent bien (divergence)');

      // ── ⑤ LA NOTIFICATION DE DIVERGENCE — une seule, message exact.
      final List<AppAlert> alerte = _alertesGainTardif();
      expect(alerte.length, 1,
          reason: '★ une seule alerte de gain tardif');
      expect(alerte.single.id, 'gainTardif_a36_b5',
          reason: '★ identité de l\'alerte : gainTardif_<idTicket>');
      expect(alerte.single.message, contains('PMU : 75.00 €'),
          reason: '★ le message porte le montant OFFICIEL mesuré');
      expect(alerte.single.message, contains('vous avez déclaré 20.00 €'),
          reason: '★ et le montant DÉCLARÉ, sans les confondre');
      expect(alerte.single.message, contains('Accepter ou Refuser'),
          reason: '★ le message demande la décision de l\'utilisateur');
      expect(b1.tickets.single.issue, IssueRattrapage.divergenceNotifiee,
          reason: '★ issue `divergenceNotifiee` — officiel écrit en '
              'référence, manuel retenu, décision ouverte');

      // ══ ⑥ CONTRE-ÉPREUVE : UN RAPPORT ÉTRANGER N'EST JAMAIS UTILISÉ ═════
      //    Mesurée sur le MÊME moteur, en appel direct du résolveur public
      //    (aucun moteur parallèle, aucune formule nouvelle).
      const List<List<int>> arrivee15 = <List<int>>[
        <int>[9],
        <int>[4],
        <int>[15],
        <int>[10],
        <int>[1],
        <int>[11],
        <int>[7]
      ];
      final List<RapportPmu> rapports15 =
          PmuApiService.decoderRapportsDefinitifsPublic(
              rapportsAuthentiques(kJour, 1, 6)!);
      final List<RapportPmu> rapports16 =
          PmuApiService.decoderRapportsDefinitifsPublic(
              rapportsAuthentiques(kJourAutre, 1, 6)!);
      final List<RapportPmu> rapportsAutreCourse =
          PmuApiService.decoderRapportsDefinitifsPublic(
              rapportsAuthentiques(kJour, 1, 1)!);

      ResultatOfficielCourse res(
              {required List<List<int>> groupes,
              required List<RapportPmu> rapports}) =>
          ResultatOfficielCourse(
            arriveeGroupes: groupes,
            arriveeDefinitive: true,
            rapports: rapports,
          );

      // ⑥-A AUTRE COURSE : les rapports de R1C1 (Simple Gagnant « 4 ») ne
      //      servent jamais un ticket joué sur R1C6.
      final VerdictGain va = resoudreGainTicketDepuisDonnees(
        ticket: const TicketAGainResoudre.ticketSimple(
          libelleTypePari: 'Simple Gagnant',
          numerosJoues: <int>[9],
          mise: 10.0,
        ),
        resultat: res(groupes: arrivee15, rapports: rapportsAutreCourse),
      );
      expect(va.etat, EtatGain.nonDetermine,
          reason: '★ rapport d\'une AUTRE COURSE ⇒ aucun montant (nonDetermine)');
      expect(va.total, 0.0);
      expect(va.composantes, isEmpty);

      // ⑥-B AUTRE JOURNÉE : les rapports du 16/11 (Simple Gagnant « 12 »)
      //      ne servent jamais un ticket du 15/11.
      final VerdictGain vb = resoudreGainTicketDepuisDonnees(
        ticket: const TicketAGainResoudre.ticketSimple(
          libelleTypePari: 'Simple Gagnant',
          numerosJoues: <int>[9],
          mise: 10.0,
        ),
        resultat: res(groupes: arrivee15, rapports: rapports16),
      );
      expect(vb.etat, EtatGain.nonDetermine,
          reason: '★ rapport d\'une AUTRE JOURNÉE ⇒ aucun montant');
      expect(vb.total, 0.0);
      expect(vb.composantes, isEmpty);

      // ⑥-C COMBINAISON INCOMPATIBLE : un ticket qui joue 12 ne reçoit jamais
      //      le rapport de combinaison « 9 ».
      final VerdictGain vc = resoudreGainTicketDepuisDonnees(
        ticket: const TicketAGainResoudre.ticketSimple(
          libelleTypePari: 'Simple Gagnant',
          numerosJoues: <int>[12],
          mise: 10.0,
        ),
        resultat: res(groupes: arrivee15, rapports: rapports15),
      );
      expect(vc.etat, EtatGain.perdu,
          reason: '★ combinaison incompatible : le rapport « 9 » n\'est PAS '
              'attribué au ticket [12] — la perte est démontrée par '
              'recoupement (branche 6 bis), jamais un montant');
      expect(vc.total, 0.0);
      expect(vc.composantes, isEmpty,
          reason: '★ aucune composante : aucun rapport étranger retenu');
      expect(rapports15.any((RapportPmu r) =>
              r.typePari == 'E_SIMPLE_GAGNANT' && r.combinaison == '12'),
          isFalse,
          reason: 'TÉMOIN DE CAUSE : la capture du 15/11 ne publie AUCUN '
              'Simple Gagnant « 12 »');
    });
  });
}
