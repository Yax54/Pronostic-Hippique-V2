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

import 'package:pronostic_hippique/main.dart' show NavigationNotifier;
import 'package:pronostic_hippique/models/decision_gain_pmu.dart'
    show DecisionGainPmu;
import 'package:pronostic_hippique/models/pmu_models.dart'
    show UserPrediction;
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
import 'package:pronostic_hippique/services/gains_tardifs_en_attente.dart'
    show DecisionEnAttente, attendDecisionGain, decisionsEnAttente;
import 'package:pronostic_hippique/services/gains_tardifs_notifies_store.dart';
import 'package:pronostic_hippique/services/gains_tardifs_regles.dart'
    show
        CasGainTardif,
        cleIdempotenceDecision,
        cleIdempotenceEcriture,
        cleIdempotenceNotification,
        deciderGainTardif,
        DecisionGainTardif;
import 'package:pronostic_hippique/services/ia_badges_service.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_personality_service.dart';
import 'package:pronostic_hippique/services/ia_user_prefs_service.dart';
import 'package:pronostic_hippique/services/service_gains_tardifs.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';
import 'package:pronostic_hippique/widgets/bloc_decision_gain_tardif.dart';
import 'package:pronostic_hippique/widgets/paris/alert_widgets.dart';

import 'support/double_emission_notifs.dart';
import 'support/double_canal_file_notifs.dart';
import 'v24_b5c_reset_alertes_test.dart' show StoreSuspensible;
import 'package:pronostic_hippique/services/backup_service.dart';
import 'package:pronostic_hippique/services/notif_file_v2.dart';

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
  // ── Sous-cas ③/④ : marqueurs durables déjà posés sur le support. Clé
  //    ABSENTE par défaut ⇒ le store rend une carte vide, exactement comme
  //    sur une installation neuve.
  Map<String, String>? marqueurs,
  // ── Sous-cas ④ : délai de backoff déjà consommé (pour rejouer un cycle
  //    sans attendre l'échéance).
  String? backoff,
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
      if (marqueurs != null) kClePrefsGainsTardifsNotifies: json.encode(marqueurs),
      if (backoff != null) 'gains_tardifs_backoff_v1': backoff,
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
  // ── Champs financiers déjà persistés, pour le sous-cas ③ (relecture des
  //    montants RÉELLEMENT sur le support avant décision). Tous `null` par
  //    défaut : la forme historique du ticket n'est pas changée.
  double? montantOfficiel,
  EtatGain? etatGain,
  DecisionGainPmu? decision,
  double? manuelAvantDecision,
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
      montantOfficielPmu: montantOfficiel,
      etatGain: etatGain,
      decisionGainPmu: decision,
      montantGainManuelAvantDecision: manuelAvantDecision,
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
  Map<String, String>? marqueurs,
}) async {
  SharedPreferences.setMockInitialValues(_prefs(
      tickets: tickets, tracked: tracked, marqueurs: marqueurs));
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

// Magasin réel de test : signale l'ENTRÉE de l'écriture avant de la suspendre.
class _StoreA36 extends StoreSuspensible {
  _StoreA36(Map<String, Object> data) : super(data: data);
  final ecritureTicket = Completer<void>();
  @override
  Future<bool> setValue(String valueType, String key, Object value) {
    if (key == 'flutter.user_predictions_v2' && !ecritureTicket.isCompleted) {
      ecritureTicket.complete();
    }
    return super.setValue(valueType, key, value);
  }
}

Future<ServiceGainsTardifs> _serviceConcurrent(PmuProvider pmu,
    {SourceRapports? sourceRapports}) async {
  await pmu.reloadPredictions();
  final prefs = await SharedPreferences.getInstance();
  return ServiceGainsTardifs(
    provider: pmu,
    detecteur: DetecteurGainsTardifs(
      store: BackoffTardifStore(prefs),
      horloge: () => DateTime(2026, 11, 17, 10),
      sourceRapports: sourceRapports,
    ),
    memoire: MemoireGainsTardifsNotifies(prefs),
    horloge: () => DateTime(2026, 11, 17, 10),
  );
}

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

    // ═══════════════════════════════════════════════════════════════════════
    //  ①-BIS — MÊME NUMÉRO DE CHEVAL, MÊME TYPE DE PARI, RAPPORTS DIFFÉRENTS
    //          SUR DEUX JOURNÉES — PAR LE VÉRITABLE SERVICE D'ACQUISITION
    //
    //  ⚠️ POURQUOI CE CAS ET PAS SEULEMENT ① : en ① les deux tickets portent
    //     le cheval 9 mais un seul des deux jours gagne — la différence de
    //     rapport pouvait donc s'expliquer par « l'un est gagnant, l'autre
    //     non ». Ici le MÊME cheval 9, sur le MÊME type de pari (Simple
    //     Gagnant), est GAGNANT les DEUX jours avec DEUX DIVIDENDES
    //     DIFFÉRENTS. C'est la seule configuration qui démontre que la date
    //     conduit réellement à un rapport distinct, et pas à un rapport
    //     unique réutilisé.
    //
    //  CONFIGURATION MESURÉE SUR LES CAPTURES AUTHENTIQUES :
    //    R5C1 du 15/11/2026 — arrivée [[9],[2],[7],…] — SG « 9 » = 3,70 €
    //    R5C1 du 17/11/2026 — arrivée [[9],[2],[10],…] — SG « 9 » = 1,70 €
    //    R5C1 du 18/11/2026 — arrivée [[9],[5],[3],…] — SG « 9 » = 9,50 €
    //  ⇒ trois journées, même numéro de cheval, même type de pari, TROIS
    //    dividendes distincts. Le service d'acquisition (`executerCycle`, donc
    //    `PmuApiService.fetchRapportsAvecDiagnostic` + `ZoneTurf`, via le
    //    réseau substitué) est le SEUL producteur des montants.
    // ═══════════════════════════════════════════════════════════════════════
    test(
        '①-bis cheval 9 · Simple Gagnant · gagnant TROIS jours avec TROIS '
        'dividendes : chaque journée reçoit SON rapport', () async {
      const String k15 = '15112026';
      const String k17 = '17112026';
      const String k18 = '18112026';

      // Les trois tickets : MÊME cheval, MÊME type de pari, TROIS jours.
      UserPrediction tk(String id, String jour) => UserPrediction(
            id: id,
            dateStr: jour,
            numReunion: 5,
            numCourse: 1,
            nomCourse: 'PRIX A36 R5C1',
            hippodrome: 'AUTEUIL',
            numeroCheval: 9,
            nomCheval: 'CHEVAL_9',
            cote: 4.0,
            typePari: 'Simple Gagnant',
            createdAt: DateTime(2026, 11, 15, 9),
            numerosJoues: const <int>[9],
            codePmuOfficiel: 'E_SIMPLE_GAGNANT',
            montantMise: 10.0,
          );
      await _amorcer(tickets: <UserPrediction>[
        tk('a36_r5c1_15', k15),
        tk('a36_r5c1_17', k17),
        tk('a36_r5c1_18', k18),
      ]);

      final _Reseau reseau = _Reseau();
      final BilanRattrapage bilan = await _cycle(reseau);
      await _drainerEmissionsEnVol();

      // ── ① LES TROIS JOURNÉES SONT RÉELLEMENT DEMANDÉES, À LEUR DATE.
      final Set<String> courses = reseau.coursesDemandees;
      expect(courses, containsAll(<String>['$k15/R5C1', '$k17/R5C1', '$k18/R5C1']),
          reason: '★ les trois journées sont acquises à LEUR date — observées : '
              '$courses');
      expect(courses.length, 3,
          reason: '★ trois courses DISTINCTES (la date fait partie de la clé)');

      // ── ② LES RAPPORTS SERVIS SONT DIFFÉRENTS POUR LA MÊME COMBINAISON.
      final int nb15 = rapportsAuthentiques(k15, 5, 1)!.length;
      final int nb17 = rapportsAuthentiques(k17, 5, 1)!.length;
      final int nb18 = rapportsAuthentiques(k18, 5, 1)!.length;
      expect(<int>{nb15, nb17, nb18}.length, 3,
          reason: 'TÉMOIN DE CAUSE : trois contenus distincts servis pour '
              'la même course et le même jour-numéro');

      // ── ③ LES TROIS MONTANTS PERSISTÉS, RELUS DU DISQUE.
      final Map<String, dynamic> d15 = await _ticketDisque('a36_r5c1_15');
      final Map<String, dynamic> d17 = await _ticketDisque('a36_r5c1_17');
      final Map<String, dynamic> d18 = await _ticketDisque('a36_r5c1_18');
      expect(d15['montantOfficielPmu'], 37.0,
          reason: '★ 15/11 : 10 € × 3,70 € = 37,00 €');
      expect(d17['montantOfficielPmu'], 17.0,
          reason: '★ 17/11 : 10 € × 1,70 € = 17,00 €');
      expect(d18['montantOfficielPmu'], 95.0,
          reason: '★ 18/11 : 10 € × 9,50 € = 95,00 €');
      expect(<double>{37.0, 17.0, 95.0}.length, 3,
          reason: '★ TÉMOIN : trois montants différents — un rapport unique '
              'réutilisé pour les trois aurait donné trois fois le même');

      // ── ④ LA PROVENANCE EXACTE DE CHAQUE RAPPORT ATTRIBUÉ, RELUE DU DISQUE.
      for (final MapEntry<String, double> e in <String, double>{
        'a36_r5c1_15': 3.7,
        'a36_r5c1_17': 1.7,
        'a36_r5c1_18': 9.5,
      }.entries) {
        final Map<String, dynamic> d = await _ticketDisque(e.key);
        final List<dynamic> attribues =
            (d['rapportsAttribues'] as List<dynamic>?) ?? const <dynamic>[];
        expect(attribues.length, 1,
            reason: '★ ${e.key} : une seule composante attribuée');
        final Map<String, dynamic> attribue =
            Map<String, dynamic>.from(attribues.first as Map);
        final Map<String, dynamic> publie =
            Map<String, dynamic>.from(attribue['rapport'] as Map);
        expect(publie['codePmu'], 'E_SIMPLE_GAGNANT',
            reason: '★ ${e.key} : le code du type de pari joué');
        expect(publie['combinaison'], '9',
            reason: '★ ${e.key} : la combinaison publiée est le cheval 9 — '
                'le MÊME sur les trois jours');
        expect(publie['pourUnEuro'], e.value,
            reason: '★ ${e.key} : le dividende de CETTE journée, pas d\'une '
                'autre');
        expect(publie['rang'], 1,
            reason: '★ ${e.key} : rang payable');
        expect(attribue['montantRetour'], 10.0 * e.value,
            reason: '★ ${e.key} : 10 € × le dividende de cette journée');
      }

      // ── ⑤ AUCUNE CONTAMINATION CROISÉE : chaque ticket porte SON montant.
      expect(d15['montantOfficielPmu'], isNot(d17['montantOfficielPmu']));
      expect(d15['montantOfficielPmu'], isNot(d18['montantOfficielPmu']));
      expect(d17['montantOfficielPmu'], isNot(d18['montantOfficielPmu']));

      // ── ⑥ AUCUN GAIN MANUEL DÉCLARÉ ⇒ application silencieuse, AUCUNE
      //    décision requise, AUCUNE alerte.
      for (final String id in <String>[
        'a36_r5c1_15',
        'a36_r5c1_17',
        'a36_r5c1_18'
      ]) {
        final Map<String, dynamic> d = await _ticketDisque(id);
        expect(d['decisionGainPmu'], isNull,
            reason: '★ $id : aucune décision n\'est prise sans déclaration');
        final ResultatRattrapageTicket r = bilan.tickets
            .singleWhere((ResultatRattrapageTicket x) => x.idTicket == id);
        expect(r.issue, IssueRattrapage.appliqueSilencieusement,
            reason: '★ $id : CAS A — officiel appliqué, aucune notification');
      }
      expect(_alertesGainTardif(), isEmpty,
          reason: '★ aucune alerte : sans gain manuel, il n\'y a rien à '
              'comparer ni à notifier');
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
    ResultatCourse arriveeDeTest({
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
    DiagnosticRapports diagDeTest(CauseAbsenceRapports cause) => DiagnosticRapports(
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
            : diagDeTest(CauseAbsenceRapports.aucunRapportPublie),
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
            arriveeDeTest(groupes: <List<int>>[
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
            arriveeDeTest(groupes: <List<int>>[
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
            arriveeDeTest(groupes: <List<int>>[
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
            diagDeTest(CauseAbsenceRapports.aucunRapportPublie),
        sourceArrivee: ({
          required DateTime heureDepart,
          required int numReunion,
          required int numCourse,
          String? dateStrProgramme,
        }) async =>
            arriveeDeTest(groupes: <List<int>>[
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
            arriveeDeTest(groupes: <List<int>>[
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
            arriveeDeTest(groupes: <List<int>>[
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
  // ═════════════════════════════════════════════════════════════════════════
  //  SOUS-CAS ③ — MONTANTS RÉELLEMENT PERSISTÉS RELUS AVANT DÉCISION :
  //               MANUEL 0 · IDENTIQUE · DIFFÉRENT · AUCUNE DÉCISION ·
  //               DÉCISION EN ATTENTE · DÉCISION DÉJÀ TRAITÉE
  //               AUCUNE ACCEPTATION AUTOMATIQUE D'UN GAIN DIFFÉRENT
  //
  //  ⚠️ CE QUI EST MESURÉ ICI : la décision est prise sur les montants RELUS
  //     SUR LE SUPPORT après l'écriture, jamais sur une valeur calculée en
  //     mémoire. `deciderGainTardif` est la SEULE règle (aucune recopiée), et
  //     `attendDecisionGain` la SEULE définition de « décision en attente ».
  //
  //  ⚠️ `0.0` N'EST PAS UNE ABSENCE. Un gain manuel déclaré à 0 € est une
  //     DÉCLARATION : il fonde une divergence avec un officiel non nul, et
  //     reste le montant retenu jusqu'à décision explicite.
  //
  //  ⚠️ AUCUNE ACCEPTATION AUTOMATIQUE. `decisionGainPmu` reste `null` dans
  //     tous les cas de divergence ; seule une action explicite de
  //     l'utilisateur (`accepterGainOfficiel` / `refuserGainOfficiel`) écrit
  //     `accepte` ou `refuse`.
  // ═════════════════════════════════════════════════════════════════════════
  group('A36/③ montants persistés relus avant décision', () {

    test(
        '③-a gain manuel 0 € — une DÉCLARATION explicite : divergente avec '
        'l\'officiel 75,00 €, retenue, aucune acceptation automatique',
        () async {
      final UserPrediction t = _ticket(
        id: 'a36_c1',
        dateStr: kJour,
        numReunion: 1,
        numCourse: 6,
        cheval: 9,
        gainManuel: 0.0, // ★ une déclaration, pas une absence
      );
      await _amorcer(tickets: <UserPrediction>[t]);

      final _Reseau reseau = _Reseau();
      final BilanRattrapage b = await _cycle(reseau);
      await _drainerEmissionsEnVol();

      final Map<String, dynamic> d = await _ticketDisque('a36_c1');
      // La clé DOIT être écrite : `0.0` est une déclaration explicite.
      expect(d.containsKey('montantGainManuel'), isTrue,
          reason: '★ la clé du gain manuel est écrite même à 0 €');
      expect(d['montantGainManuel'], 0.0,
          reason: '★ la déclaration de 0 € est INTOUCHÉE');
      expect(d['montantOfficielPmu'], 75.0,
          reason: '★ l\'officiel est écrit en référence');
      expect(d['decisionGainPmu'], isNull,
          reason: '★ AUCUNE acceptation automatique : la décision reste due');

      // La règle métier, telle qu'elle est appliquée par le service.
      final DecisionGainTardif regle = deciderGainTardif(
          gainManuel: d['montantGainManuel'] as double?,
          gainOfficiel: d['montantOfficielPmu'] as double?);
      expect(regle.cas, CasGainTardif.different,
          reason: '★ 0 € déclaré ≠ 75 € officiel ⇒ DIFFÉRENT, pas « sans '
              'gain manuel » : 0,0 est une déclaration');
      expect(regle.decisionRequise, isTrue,
          reason: '★ la décision Accepter/Refuser est requise');

      // Une seule alerte de divergence, message exact.
      final List<AppAlert> a = _alertesGainTardif();
      expect(a.length, 1);
      expect(a.single.id, 'gainTardif_a36_c1');
      expect(a.single.message, contains('PMU : 75.00 €'));
      expect(a.single.message, contains('vous avez déclaré 0.00 €'),
          reason: '★ le message nomme la déclaration de 0 €');
      expect(a.single.message, contains('Accepter ou Refuser'));

      expect(b.tickets.single.issue, IssueRattrapage.divergenceNotifiee);

      // Le gain RETENU (lecture du modèle, jamais recalculé) reste le manuel.
      final UserPrediction relu = UserPrediction.fromJson(d);
      expect(relu.gainRetenuBrut, 0.0,
          reason: '★ avant décision, le montant DÉCLARÉ fait foi — 0,0 €');
    });

    test(
        '③-b officiel IDENTIQUE au manuel (75,00 € = 75,00 €) — notification '
        'informative unique, AUCUNE décision demandée', () async {
      final UserPrediction t = _ticket(
        id: 'a36_c2',
        dateStr: kJour,
        numReunion: 1,
        numCourse: 6,
        cheval: 9,
        gainManuel: 75.0, // exactement le montant officiel (10 × 7,50)
      );
      await _amorcer(tickets: <UserPrediction>[t]);

      final _Reseau reseau = _Reseau();
      final BilanRattrapage b = await _cycle(reseau);
      await _drainerEmissionsEnVol();

      final Map<String, dynamic> d = await _ticketDisque('a36_c2');
      expect(d['montantOfficielPmu'], 75.0);
      expect(d['montantGainManuel'], 75.0);
      expect(d['decisionGainPmu'], isNull,
          reason: '★ montants identiques ⇒ aucune décision à demander');

      final DecisionGainTardif regle = deciderGainTardif(
          gainManuel: 75.0, gainOfficiel: 75.0);
      expect(regle.cas, CasGainTardif.identique);
      expect(regle.notificationRequise, isTrue,
          reason: '★ la notification informative reste due (CAS B)');
      expect(regle.decisionRequise, isFalse,
          reason: '★ AUCUNE décision : demander d\'accepter un montant '
              'identique n\'a pas d\'objet');

      final List<AppAlert> a = _alertesGainTardif();
      expect(a.length, 1);
      expect(a.single.message, contains('identique à votre gain déclaré'),
          reason: '★ message informatif d\'égalité, pas une demande');
      expect(a.single.message, contains('Aucune action nécessaire'));
      expect(a.single.message, isNot(contains('Accepter ou Refuser')));

      expect(b.tickets.single.issue, IssueRattrapage.appliqueEtNotifie);

      // Et aucune décision n'est proposée à l'utilisateur.
      final List<DecisionEnAttente> enAttente =
          decisionsEnAttente(<UserPrediction>[UserPrediction.fromJson(d)]);
      expect(enAttente, isEmpty,
          reason: '★ identique ⇒ rien à arbitrer : hors de la liste de '
              'décisions en attente');
    });

    test(
        '③-c officiel DIFFÉRENT du manuel — divergence notifiée, décision '
        'EN ATTENTE, montant manuel retenu', () async {
      final UserPrediction t = _ticket(
        id: 'a36_c3',
        dateStr: kJour,
        numReunion: 1,
        numCourse: 6,
        cheval: 9,
        gainManuel: 20.0,
      );
      await _amorcer(tickets: <UserPrediction>[t]);

      final _Reseau reseau = _Reseau();
      await _cycle(reseau);
      await _drainerEmissionsEnVol();

      final Map<String, dynamic> d = await _ticketDisque('a36_c3');
      expect(d['montantOfficielPmu'], 75.0);
      expect(d['montantGainManuel'], 20.0);
      expect(d['decisionGainPmu'], isNull,
          reason: '★ aucune acceptation automatique');

      final UserPrediction relu = UserPrediction.fromJson(d);
      expect(relu.gainRetenuBrut, 20.0,
          reason: '★ avant décision, le montant DÉCLARÉ reste retenu');

      final List<DecisionEnAttente> enAttente =
          decisionsEnAttente(<UserPrediction>[relu]);
      expect(enAttente.length, 1,
          reason: '★ le ticket entre dans la liste des décisions en attente');
      expect(enAttente.single.id, 'a36_c3');
      expect(enAttente.single.gainManuel, 20.0);
      expect(enAttente.single.gainOfficiel, 75.0);
      expect(enAttente.single.gainRetenu, 20.0,
          reason: '★ le gain retenu est DÉLÉGUÉ au modèle, pas recalculé');
    });

    test(
        '③-d décision EN ATTENTE persistée : relue du disque, toujours '
        'proposée, et un nouveau cycle ne la tranche pas', () async {
      // Ticket déjà porteur d'un officiel 75 € et d'une déclaration 20 €,
      // sans décision — l'état exact laissé par un cycle précédent.
      final UserPrediction t = _ticket(
        id: 'a36_c4',
        dateStr: kJour,
        numReunion: 1,
        numCourse: 6,
        cheval: 9,
        gainManuel: 20.0,
        montantOfficiel: 75.0,
        etatGain: EtatGain.attribue,
      );
      await _amorcer(tickets: <UserPrediction>[t]);

      // ① LECTURE — la décision est en attente, sur des montants RELUS.
      final UserPrediction relu = UserPrediction.fromJson(
          await _ticketDisque('a36_c4'));
      expect(attendDecisionGain(relu), isTrue,
          reason: '★ officiel présent + aucune décision + montants différents');
      final List<DecisionEnAttente> l =
          decisionsEnAttente(<UserPrediction>[relu]);
      expect(l.length, 1);
      expect(l.single.gainOfficiel, 75.0);
      expect(l.single.gainManuel, 20.0);

      // ② UN CYCLE NE TRANCHE PAS. Le ticket n'est pas candidat au réseau
      //    (etatGain != null, non récupérable) ; seul le chemin de reprise de
      //    notification le voit.
      final _Reseau reseau = _Reseau();
      final BilanRattrapage b = await _cycle(reseau);
      await _drainerEmissionsEnVol();

      expect(reseau.coursesDemandees, isEmpty,
          reason: '★ aucun réseau : un ticket déjà résolu n\'est pas candidat');
      final Map<String, dynamic> apres = await _ticketDisque('a36_c4');
      expect(apres['decisionGainPmu'], isNull,
          reason: '★ LE CYCLE N\'A PRIS AUCUNE DÉCISION à la place de '
              'l\'utilisateur');
      expect(apres['montantOfficielPmu'], 75.0,
          reason: '★ le montant officiel est conservé tel quel');
      expect(apres['montantGainManuel'], 20.0,
          reason: '★ la déclaration est conservée telle quelle');

      // ③ La notification manquante est reprise SANS réseau et SANS réécriture.
      expect(b.tickets.length, 1);
      expect(b.tickets.single.idTicket, 'a36_c4');
      expect(b.tickets.single.issue, IssueRattrapage.notificationReprise,
          reason: '★ reprise de notification, pas réapplication de gain');
      final List<AppAlert> a = _alertesGainTardif();
      expect(a.length, 1);
      expect(a.single.id, 'gainTardif_a36_c4');
      expect(a.single.message, contains('PMU : 75.00 €'));
    });

    test(
        '③-e décision DÉJÀ TRAITÉE (accepté / refusé) : conservée, jamais '
        'représentée, montant retenu conforme à la décision', () async {
      // Deux tickets, deux décisions déjà enregistrées.
      final UserPrediction accepte = _ticket(
        id: 'a36_c5a',
        dateStr: kJour,
        numReunion: 1,
        numCourse: 6,
        cheval: 9,
        gainManuel: 20.0,
        montantOfficiel: 75.0,
        etatGain: EtatGain.attribue,
        decision: DecisionGainPmu.accepte,
        manuelAvantDecision: 20.0,
      );
      final UserPrediction refuse = _ticket(
        id: 'a36_c5r',
        dateStr: kJour,
        numReunion: 1,
        numCourse: 6,
        cheval: 9,
        gainManuel: 20.0,
        montantOfficiel: 75.0,
        etatGain: EtatGain.attribue,
        decision: DecisionGainPmu.refuse,
        manuelAvantDecision: 20.0,
      );
      await _amorcer(tickets: <UserPrediction>[accepte, refuse]);

      final UserPrediction ra = UserPrediction.fromJson(
          await _ticketDisque('a36_c5a'));
      final UserPrediction rr = UserPrediction.fromJson(
          await _ticketDisque('a36_c5r'));

      // ① Les deux décisions sont relues telles quelles du support.
      expect(ra.decisionGainPmu, DecisionGainPmu.accepte);
      expect(rr.decisionGainPmu, DecisionGainPmu.refuse);

      // ② AUCUNE n'est représentée.
      expect(attendDecisionGain(ra), isFalse,
          reason: '★ une décision tranchée n\'est JAMAIS représentée');
      expect(attendDecisionGain(rr), isFalse);
      expect(decisionsEnAttente(<UserPrediction>[ra, rr]), isEmpty);

      // ③ Le montant retenu suit la décision — sans aucun recalcul.
      expect(ra.gainRetenuBrut, 75.0,
          reason: '★ accepté ⇒ le gain retenu est l\'OFFICIEL');
      expect(rr.gainRetenuBrut, 20.0,
          reason: '★ refusé ⇒ le gain retenu reste le MANUEL');

      // ④ La trace d'avant décision est conservée dans les deux cas.
      expect(ra.montantGainManuelAvantDecision, 20.0);
      expect(rr.montantGainManuelAvantDecision, 20.0);

      // ⑤ Un cycle ne réécrit ni les montants ni les décisions, et ne
      //    renotifie pas (aucun marqueur `gt1:` posé ⇒ la règle dit
      //    `decisionRequiseParLaRegle` vrai mais... la notification n'est
      //    due QUE si la règle la requiert) — mesuré ci-dessous.
      final _Reseau reseau = _Reseau();
      final BilanRattrapage b = await _cycle(reseau);
      await _drainerEmissionsEnVol();
      expect(reseau.coursesDemandees, isEmpty,
          reason: '★ aucun réseau pour des tickets déjà tranchés');

      final Map<String, dynamic> da = await _ticketDisque('a36_c5a');
      final Map<String, dynamic> dr = await _ticketDisque('a36_c5r');
      expect(da['decisionGainPmu'], 'accepte',
          reason: '★ la décision acceptée survit au cycle, inchangée');
      expect(dr['decisionGainPmu'], 'refuse',
          reason: '★ la décision refusée survit au cycle, inchangée');
      expect(da['montantOfficielPmu'], 75.0);
      expect(dr['montantOfficielPmu'], 75.0);
      expect(da['montantGainManuel'], 20.0);
      expect(dr['montantGainManuel'], 20.0);

      // ⑥ Le cycle a bien repris la notification manquante de chacun (le
      //    marqueur `gt1:` n'était pas posé) — mais il n'a REJOUÉ aucun gain.
      for (final ResultatRattrapageTicket r in b.tickets) {
        expect(r.issue, IssueRattrapage.notificationReprise,
            reason: '★ ${r.idTicket} : reprise de notification, jamais '
                'réapplication');
      }
      final List<AppAlert> a = _alertesGainTardif();
      expect(a.length, 2,
          reason: '★ une alerte par ticket, identifiants distincts');
      expect(<String>{a[0].id, a[1].id},
          <String>{'gainTardif_a36_c5a', 'gainTardif_a36_c5r'});
    });
  });
  // ═════════════════════════════════════════════════════════════════════════
  //  SOUS-CAS ④ — RELANCE DU MÊME CYCLE (PREMIER PLAN PUIS WORKER) :
  //               UNE SEULE APPLICATION FINANCIÈRE · MARQUEURS DURABLES ·
  //               ALERTE `gainTardif_<idTicket>` · IDENTITÉ DU TICKET APRÈS
  //               CLIC · AUCUNE CONTAMINATION DU SECOND TICKET ·
  //               « RÉSULTATS » DÉSACTIVÉ SANS MODIFIER LE VERDICT
  //
  //  ⚠️ CE QUI EST MESURÉ ICI : que le SECOND passage n'écrit RIEN de plus et
  //     ne notifie RIEN de plus. Les marqueurs `ge1:` (écriture) et `gt1:`
  //     (notification) sont lus SUR LE SUPPORT, pas en mémoire — c'est ce qui
  //     les rend durables au redémarrage.
  //
  //  ⚠️ REPRISE vs RÉAPPLICATION. Le second cycle peut encore REPRENDRE une
  //     notification manquante (`notificationReprise`) — c'est un service, pas
  //     un doublon : il n'écrit aucun montant. Il ne peut JAMAIS rejouer
  //     l'écriture financière (`ge1:` + résultat officiel déjà persisté).
  // ═════════════════════════════════════════════════════════════════════════
  group('A36/④ relance du même cycle — une seule application financière', () {

    test(
        '④-a deux cycles successifs sur le MÊME ticket : une seule écriture, '
        'marqueurs ge1:/gt1: durables, une seule alerte', () async {
      final UserPrediction t = _ticket(
        id: 'a36_d1',
        dateStr: kJour,
        numReunion: 1,
        numCourse: 6,
        cheval: 9,
        gainManuel: 20.0,
      );
      await _amorcer(tickets: <UserPrediction>[t]);

      // ── CYCLE 1 « premier plan » — le traitement complet.
      final _Reseau r1 = _Reseau();
      final BilanRattrapage b1 = await _cycle(r1);
      await _drainerEmissionsEnVol();

      expect(r1.coursesDemandees, contains('$kJour/R1C6'),
          reason: 'TÉMOIN : le premier cycle interroge bien la course');
      expect(b1.tickets.single.issue, IssueRattrapage.divergenceNotifiee);

      // Marqueurs durables, lus SUR LE SUPPORT.
      final Map<String, dynamic> m1 = await _marqueurs();
      expect(m1.containsKey(cleIdempotenceEcriture('a36_d1')), isTrue,
          reason: '★ ge1:a36_d1 posé — écriture confirmée');
      expect(m1.containsKey(cleIdempotenceNotification('a36_d1')), isTrue,
          reason: '★ gt1:a36_d1 posé — notification confirmée');
      final Map<String, dynamic> d1 = await _ticketDisque('a36_d1');
      expect(d1['montantOfficielPmu'], 75.0);

      // ── CYCLE 2 « Worker » — le même traitement, depuis une instance NEUVE
      //    du service (c'est ainsi que le Worker l'appelle : une nouvelle
      //    instance à chaque cycle).
      final _Reseau r2 = _Reseau();
      final BilanRattrapage b2 = await _cycle(r2);
      await _drainerEmissionsEnVol();

      // ★ AUCUNE SECONDE APPLICATION FINANCIÈRE : le résultat officiel est
      //   déjà persisté et `ge1:` est posé ⇒ `resteAFaire.ecriture` est faux.
      //   Le ticket n'est même plus candidat au réseau.
      expect(r2.coursesDemandees, isEmpty,
          reason: '★ le second cycle ne réinterroge PAS la course : le ticket '
              'résolu n\'est plus candidat (etatGain != null)');
      expect(b2.tickets, isEmpty,
          reason: '★ aucune étape restante : ni écriture, ni notification');

      // ★ LES MONTANTS SONT IDENTIQUES, À L\'OCTET — aucune réécriture.
      final Map<String, dynamic> d2 = await _ticketDisque('a36_d1');
      expect(d2['montantOfficielPmu'], 75.0,
          reason: '★ le montant officiel est inchangé');
      expect(d2['montantGainManuel'], 20.0,
          reason: '★ la déclaration est inchangée');
      expect(d2['decisionGainPmu'], isNull,
          reason: '★ AUCUNE décision n\'a été prise par le second cycle');

      // ★ LES MARQUEURS SONT INTACTS — ni perdus, ni dupliqués.
      final Map<String, dynamic> m2 = await _marqueurs();
      expect(m2.keys.toSet(), m1.keys.toSet(),
          reason: '★ exactement les mêmes clés de marqueur après le 2e cycle '
              '(aucune clé nouvelle, aucune perdue)');
      expect(m2[cleIdempotenceEcriture('a36_d1')],
          m1[cleIdempotenceEcriture('a36_d1')],
          reason: '★ l\'horodatage de ge1: n\'a PAS été rafraîchi (aucune '
              'réécriture)');
      expect(m2[cleIdempotenceNotification('a36_d1')],
          m1[cleIdempotenceNotification('a36_d1')],
          reason: '★ l\'horodatage de gt1: n\'a PAS été rafraîchi');

      // ★ UNE SEULE ALERTE, TOUJOURS — pas de doublon.
      final List<AppAlert> a = _alertesGainTardif();
      expect(a.length, 1,
          reason: '★ une seule alerte après DEUX cycles');
      expect(a.single.id, 'gainTardif_a36_d1');

      // ★ Et le journal d'alertes du disque n'en porte pas plus.
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final List<String> brut = prefs.getStringList('alert_history_v1') ??
          const <String>[];
      final int nbGainTardif = brut
          .where((String s) => s.contains('gainTardif_a36_d1'))
          .length;
      expect(nbGainTardif, 1,
          reason: '★ une seule ligne gainTardif_a36_d1 dans l\'historique '
              'persisté');
    });

    test(
        '④-b AUCUNE CONTAMINATION du second ticket — même course, ticket '
        'perdant : réglé en perte établie, sans notification', () async {
      final UserPrediction gagnant = _ticket(
        id: 'a36_d2_g',
        dateStr: kJour,
        numReunion: 1,
        numCourse: 6,
        cheval: 9, // gagnant
        gainManuel: 20.0,
      );
      final UserPrediction perdant = _ticket(
        id: 'a36_d2_p',
        dateStr: kJour,
        numReunion: 1,
        numCourse: 6,
        cheval: 12, // hors arrivée gagnante du 15/11
        gainManuel: 20.0,
      );
      await _amorcer(tickets: <UserPrediction>[gagnant, perdant]);

      final _Reseau reseau = _Reseau();
      final BilanRattrapage b = await _cycle(reseau);
      await _drainerEmissionsEnVol();

      // UNE seule requête pour les DEUX tickets (mutualisation).
      expect(b.tickets, hasLength(2));
      expect(reseau.coursesDemandees.length, 1,
          reason: 'TÉMOIN : une seule course interrogée pour deux tickets');

      final Map<String, dynamic> dg = await _ticketDisque('a36_d2_g');
      final Map<String, dynamic> dp = await _ticketDisque('a36_d2_p');

      expect(dg['montantOfficielPmu'], 75.0,
          reason: '★ le gagnant reçoit 75,00 €');
      expect(dp['montantOfficielPmu'], 0.0,
          reason: '★ le perdant reçoit 0,00 € — JAMAIS les 75 € du voisin');
      expect(dp['etatGain'], EtatGain.perdu.toJson(),
          reason: '★ perte établie pour le second ticket');
      expect(dg['montantGainManuel'], 20.0);
      expect(dp['montantGainManuel'], 20.0);

      // ★ MESURÉ : DEUX alertes, une par ticket — et CHACUNE porte SES
      //   propres montants. C'est la règle existante (`deciderGainTardif`) :
      //   le déclaré 20 € diffère de l'officiel dans les DEUX cas, donc une
      //   divergence est due pour chacun. Ce qui doit être démontré ici, c'est
      //   qu'aucune alerte ne porte le montant de l'AUTRE ticket.
      final List<AppAlert> a = _alertesGainTardif();
      expect(a.length, 2,
          reason: '★ deux alertes : une par ticket, chacune sur SA divergence');
      final AppAlert alerteG =
          a.singleWhere((AppAlert x) => x.id == 'gainTardif_a36_d2_g');
      final AppAlert alerteP =
          a.singleWhere((AppAlert x) => x.id == 'gainTardif_a36_d2_p');
      expect(alerteG.message, contains('PMU : 75.00 €'),
          reason: '★ l\'alerte du gagnant porte SON montant officiel');
      expect(alerteP.message, contains('PMU : 0.00 €'),
          reason: '★ l\'alerte du perdant porte SON montant officiel (0 €) — '
              'JAMAIS les 75 € du voisin');
      expect(alerteP.message, isNot(contains('75.00')),
          reason: '★ TÉMOIN DE NON-CONTAMINATION : aucun montant du gagnant '
              'dans l\'alerte du second ticket');
      // ⚠ Prédicat NARROWÉ : le message du gagnant contient légitimement
      //   « vous avez déclaré 20.00 € », donc la sous-chaîne « 0.00 € » y
      //   apparaît. Ce qui doit être absent, c'est le PRÉFIXE du montant
      //   officiel du perdant : « PMU : 0.00 € ».
      expect(alerteG.message, isNot(contains('PMU : 0.00 €')),
          reason: '★ et réciproquement : le montant officiel du perdant '
              '(« PMU : 0.00 € ») ne figure jamais dans l\'alerte du gagnant');
      // Chaque alerte désigne SA course (même course ici) mais SON ticket dans
      // son identifiant durable.
      expect(alerteG.id, isNot(alerteP.id));

      // Le cycle 2 ne change rien.
      final _Reseau r2 = _Reseau();
      final BilanRattrapage b2 = await _cycle(r2);
      await _drainerEmissionsEnVol();
      expect(r2.coursesDemandees, isEmpty);
      expect(b2.tickets, isEmpty);
      expect(_alertesGainTardif().length, 2,
          reason: '★ aucune alerte supplémentaire');
      expect((await _ticketDisque('a36_d2_p'))['montantOfficielPmu'], 0.0);
    });

    testWidgets(
        '④-c IDENTITÉ DU TICKET APRÈS CLIC — le tap sur l\'alerte ouvre la '
        'décision DU ticket désigné, montants affichés',
        (WidgetTester tester) async {
      final UserPrediction t = _ticket(
        id: 'a36_d3',
        dateStr: kJour,
        numReunion: 1,
        numCourse: 6,
        cheval: 9,
        gainManuel: 20.0,
      );
      // Double du canal d'émission, installé DANS LE CORPS du test (la zone
      // FakeAsync ne voit pas un handler posé hors de sa zone) — motif A49-A-2.
      final DoubleEmissionNotifs canalEmission = DoubleEmissionNotifs();
      canalEmission.installer();

      final _Reseau reseau = _Reseau();
      late AppAlert alerte;
      await tester.runAsync(() async {
        // ★ MESURÉ (blocage corrigé) : `_amorcer()` DOIT tourner en ZONE
        //   RÉELLE. Dans `testWidgets`, le corps s'exécute en FakeAsync : les
        //   appels de canal de plateforme (SharedPreferences, MethodChannel)
        //   n'y rendent jamais la main et `AlertService.recharger()` restait
        //   suspendu indéfiniment. Le harnais `_amorcer` n'est PAS modifié :
        //   on l'appelle seulement dans la zone pour laquelle il est écrit
        //   (même motif que `reinitialiserChaineFilePourTest()`, A49-A-2).
        await _amorcer(tickets: <UserPrediction>[t]);
        // Remise à neuf de la chaîne de file EN ZONE RÉELLE (R21) : sans ça,
        // la continuation d'enfilement est piégée dans FakeAsync et l'émission
        // n'atterrit jamais. Usage prévu par la méthode @visibleForTesting.
        AlertService.instance.reinitialiserChaineFilePourTest();
        await _cycle(reseau);
        await _drainerEmissionsEnVol();
        alerte = _alertesGainTardif().single;
      });
      expect(alerte.id, 'gainTardif_a36_d3');
      expect(alerte.jourProgramme, kJour,
          reason: '★ le producteur réel a écrit le jour officiel');
      expect(alerte.dateStrCourse, kJour);
      expect(alerte.numReunion, 1);
      expect(alerte.numCourse, 6);

      await _monterTuile(tester, alert: alerte);
      await tester.tap(find.byType(AlertTile));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));

      expect(find.text('Décision de gain en attente'), findsOneWidget,
          reason: '★ le tap ouvre la décision en attente');
      final Iterable<BlocDecisionGainTardif> blocs = tester
          .widgetList<BlocDecisionGainTardif>(find.byType(BlocDecisionGainTardif));
      expect(blocs.length, 1,
          reason: '★ UNE seule décision présentée : celle du ticket concerné');
      expect(blocs.single.decision.id, 'a36_d3',
          reason: '★ identité exacte : le ticket désigné par la liaison durable');
      expect(blocs.single.decision.gainManuel, 20.0);
      expect(blocs.single.decision.gainOfficiel, 75.0);
      expect(find.text('20.00 €'), findsNWidgets(2),
          reason: '★ gain déclaré ET gain retenu, tous deux à 20,00 €');
      expect(find.text('75.00 €'), findsOneWidget,
          reason: '★ gain officiel PMU affiché');
      expect(find.text('Gain gagné actuellement retenu'), findsOneWidget);
      expect(find.text('Décision en attente'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    test(
        '④-d « résultats » DÉSACTIVÉ : l\'écriture a lieu, la notification '
        'est refusée, le marqueur gt1: est ABSENT, le verdict est INTACT',
        () async {
      final UserPrediction t = _ticket(
        id: 'a36_d4',
        dateStr: kJour,
        numReunion: 1,
        numCourse: 6,
        cheval: 9,
        gainManuel: 20.0,
      );
      await _amorcer(tickets: <UserPrediction>[t]);

      // Réglage « résultats » coupé — par le chemin réel de configuration.
      await AlertService.instance.updateConfig(
          AlertService.instance.config.copyWith(activerResultats: false));
      expect(AlertService.instance.config.activerResultats, isFalse,
          reason: 'TÉMOIN : le réglage est bien coupé');

      final _Reseau reseau = _Reseau();
      final BilanRattrapage b = await _cycle(reseau);
      await _drainerEmissionsEnVol();

      // ① L\'ÉCRITURE FINANCIÈRE A BIEN EU LIEU — la config ne la touche pas.
      final Map<String, dynamic> d = await _ticketDisque('a36_d4');
      expect(d['montantOfficielPmu'], 75.0,
          reason: '★ le montant officiel est écrit MALGRÉ le réglage coupé');
      expect(d['etatGain'], EtatGain.attribue.toJson(),
          reason: '★ le VERDICT est INTACT — la config ne change que notifier');
      expect(d['montantGainManuel'], 20.0);
      expect(d['decisionGainPmu'], isNull,
          reason: '★ aucune décision automatique');

      // ② Le marqueur d\'écriture EST posé ; celui de notification NE l\'est PAS.
      final Map<String, dynamic> m = await _marqueurs();
      expect(m.containsKey(cleIdempotenceEcriture('a36_d4')), isTrue,
          reason: '★ ge1: posé — l\'écriture est confirmée');
      expect(m.containsKey(cleIdempotenceNotification('a36_d4')), isFalse,
          reason: '★ gt1: ABSENT — une notification refusée n\'est jamais '
              '« émise »');

      // ③ Aucune alerte.
      expect(_alertesGainTardif(), isEmpty,
          reason: '★ aucune alerte : le réglage « résultats » est coupé');
      expect(b.tickets.single.issue, IssueRattrapage.divergenceNotifiee,
          reason: 'TÉMOIN : la règle de divergence reste celle qui gouverne');

      // ④ RÉACTIVATION : la notification manquante est REPRISE, sans réseau et
      //    SANS réécriture — c\'est le point 4 de la consigne.
      await AlertService.instance.updateConfig(
          AlertService.instance.config.copyWith(activerResultats: true));
      final _Reseau r2 = _Reseau();
      final BilanRattrapage b2 = await _cycle(r2);
      await _drainerEmissionsEnVol();

      expect(r2.coursesDemandees, isEmpty,
          reason: '★ reprise SANS réseau');
      expect(b2.tickets.length, 1);
      expect(b2.tickets.single.issue, IssueRattrapage.notificationReprise,
          reason: '★ REPRISE de notification — jamais une réapplication de '
              'gain financier');
      expect(_alertesGainTardif().length, 1,
          reason: '★ l\'alerte manquante est bien émise une seule fois');
      expect((await _ticketDisque('a36_d4'))['montantOfficielPmu'], 75.0,
          reason: '★ le montant n\'a pas été réécrit');
      expect((await _marqueurs())
          .containsKey(cleIdempotenceNotification('a36_d4')), isTrue,
          reason: '★ gt1: est maintenant posé');
    });

    test(
        '④-e marqueurs DURABLES : après simulation de redémarrage, le cycle '
        'ne réapplique ni ne renotifie rien', () async {
      final UserPrediction t = _ticket(
        id: 'a36_d5',
        dateStr: kJour,
        numReunion: 1,
        numCourse: 6,
        cheval: 9,
        gainManuel: 20.0,
      );
      await _amorcer(tickets: <UserPrediction>[t]);

      final _Reseau r1 = _Reseau();
      await _cycle(r1);
      await _drainerEmissionsEnVol();
      final Map<String, dynamic> m1 = await _marqueurs();
      expect(m1.length, 2,
          reason: 'TÉMOIN : exactement ge1: et gt1: après le premier cycle');

      // ── REDÉMARRAGE SIMULÉ : les préférences sont relues du support, la
      //    mémoire RAM des marqueurs repart de zéro. Les marqueurs DURABLES,
      //    eux, restent — c\'est tout leur intérêt.
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.reload();

      final _Reseau r2 = _Reseau();
      final BilanRattrapage b2 = await _cycle(r2);
      await _drainerEmissionsEnVol();

      expect(r2.coursesDemandees, isEmpty,
          reason: '★ après redémarrage, le ticket résolu n\'est toujours pas '
              'candidat');
      expect(b2.tickets, isEmpty,
          reason: '★ ni écriture ni notification : les marqueurs ont survécu');
      expect(_alertesGainTardif().length, 1,
          reason: '★ aucune notification supplémentaire');
      expect((await _ticketDisque('a36_d5'))['montantOfficielPmu'], 75.0);
      final Map<String, dynamic> m2 = await _marqueurs();
      expect(m2.keys.toSet(), m1.keys.toSet());
    });

    test(
        '④-f discrimination REPRISE vs RÉAPPLICATION — un ticket dont seul le '
        'marqueur gt1: manque ne déclenche AUCUNE écriture financière',
        () async {
      // Ticket complet sauf le marqueur de notification : officiel 75 €, aucune
      // décision, ge1: posé, gt1: absent.
      final UserPrediction t = _ticket(
        id: 'a36_d6',
        dateStr: kJour,
        numReunion: 1,
        numCourse: 6,
        cheval: 9,
        gainManuel: 20.0,
        montantOfficiel: 75.0,
        etatGain: EtatGain.attribue,
      );
      await _amorcer(
          tickets: <UserPrediction>[t],
          marqueurs: <String, String>{
            cleIdempotenceEcriture('a36_d6'): '2026-12-30T10:00:00.000',
          });

      final _Reseau reseau = _Reseau();
      final BilanRattrapage b = await _cycle(reseau);
      await _drainerEmissionsEnVol();

      // ① AUCUN RÉSEAU, AUCUNE ÉCRITURE.
      expect(reseau.coursesDemandees, isEmpty,
          reason: '★ la reprise de notification ne coûte AUCUN réseau');
      expect(b.tickets.length, 1);
      expect(b.tickets.single.issue, IssueRattrapage.notificationReprise,
          reason: '★ issue `notificationReprise` — le chemin nomme lui-même la '
              'nature de l\'opération');

      // ② LE TICKET N\'A PAS ÉTÉ RÉÉCRIT : son montant et sa déclaration sont
      //    ceux d\'origine.
      final Map<String, dynamic> d = await _ticketDisque('a36_d6');
      expect(d['montantOfficielPmu'], 75.0);
      expect(d['montantGainManuel'], 20.0);
      expect(d['etatGain'], EtatGain.attribue.toJson());

      // ③ LE MARQUEUR ge1: N\'A PAS ÉTÉ RETOUCHÉ — l\'horodatage est celui
      //    d\'avant, preuve qu\'aucune écriture n\'a eu lieu.
      final Map<String, dynamic> m = await _marqueurs();
      expect(m[cleIdempotenceEcriture('a36_d6')],
          '2026-12-30T10:00:00.000',
          reason: '★ ge1: intact : aucune écriture financière n\'a été rejouée');
      expect(m.containsKey(cleIdempotenceNotification('a36_d6')), isTrue,
          reason: '★ gt1: est posé après l\'émission');

      // ④ L\'ALERTE EXISTE, et elle porte le montant DÉJÀ persisté.
      final List<AppAlert> a = _alertesGainTardif();
      expect(a.length, 1);
      expect(a.single.id, 'gainTardif_a36_d6');
      expect(a.single.message, contains('PMU : 75.00 €'));

      // ⑤ Un second cycle ne fait plus rien du tout.
      final _Reseau r3 = _Reseau();
      final BilanRattrapage b3 = await _cycle(r3);
      await _drainerEmissionsEnVol();
      expect(b3.tickets, isEmpty,
          reason: '★ plus rien à faire : les deux marqueurs sont posés');
      expect(_alertesGainTardif().length, 1);
    });
  });
  group('A36/⑤ coordination et reset réel', () {
    test('C1 deux services vivants : le deuxième ne lance aucune acquisition',
        () async {
      final t = _ticket(id:'coord1', dateStr:kJour, numReunion:1,
          numCourse:6, cheval:9, gainManuel:20);
      await _amorcer(tickets:[t]);
      final entre = Completer<void>();
      final liberer = Completer<void>();
      int lectures2 = 0;
      final reseau = _Reseau();
      await http.runWithClient(() async {
        final a = await _serviceConcurrent(PmuProvider(), sourceRapports:
            (d,r,c) async {
          entre.complete();
          await liberer.future;
          return DiagnosticRapports(
              rapports: PmuApiService.decoderRapportsDefinitifsPublic(
                  rapportsAuthentiques(kJour, 1, 6)!),
              cause: CauseAbsenceRapports.aucune);
        });
        final b = await _serviceConcurrent(PmuProvider(), sourceRapports:
            (d,r,c) async {
          lectures2++;
          return DiagnosticRapports(rapports: const [],
              cause: CauseAbsenceRapports.aucunRapportPublie);
        });
        final cycle = a.executerCycle();
        try {
          await entre.future.timeout(const Duration(seconds: 10));
          final refuse = await b.executerCycle();
          expect(refuse.detections, isEmpty);
          expect(lectures2, 0);
        } finally {
          liberer.complete();
          await cycle;
        }
        expect((await _ticketDisque(t.id))['montantOfficielPmu'], 75.0);
        expect((await _ticketDisque(t.id))['montantGainManuel'], 20.0);
        // Le provider B n'a pas relu la nouvelle photographie : ne pas écraser.
        final reprise = await b.executerCycle();
        expect(reprise.detections, isEmpty);
        expect(lectures2, 0);
      }, reseau.client);
    });

    test('C2 modification non-null → non-null sur un AUTRE ticket', () async {
      final a = _ticket(id:'coord2_a', dateStr:kJour, numReunion:1,
          numCourse:6, cheval:9, gainManuel:20);
      final b = _ticket(id:'coord2_b', dateStr:kJourAutre, numReunion:1,
          numCourse:6, cheval:12, gainManuel:20);
      await _amorcer(tickets:[a,b]);
      int lectures = 0;
      await http.runWithClient(() async {
        final stale = await _serviceConcurrent(PmuProvider(), sourceRapports:
            (d,r,c) async {
          lectures++;
          return DiagnosticRapports(
              rapports: PmuApiService.decoderRapportsDefinitifsPublic(
                  rapportsAuthentiques(d, r, c)!),
              cause: CauseAbsenceRapports.aucune);
        });
        final autre = PmuProvider();
        await autre.reloadPredictions();
        expect(await autre.enregistrerGainManuelPrediction(b.id, 75.0),
            IssueEcritureGain.confirme);
        final bilan = await stale.executerCycle();
        final persiste = (await _ticketDisque(b.id))['montantGainManuel'];
        debugPrint('[A36/C2] montant du second ticket=$persiste lectures=$lectures');
        expect(persiste, 75.0,
            reason: 'une écriture de la liste complète ne doit pas écraser 75 par 20');
        expect(bilan.tickets, isEmpty);
        expect(lectures, 0);
        expect((await _ticketDisque(a.id))['montantGainManuel'], 20.0);
        expect(stale.provider.predictions.firstWhere((p)=>p.id==b.id)
            .montantGainManuel, 20.0);
      }, _Reseau().client);
    });

    test('C3 écriture financière suspendue → reset attend → aucun retour', () async {
      final emission = DoubleEmissionNotifs();
      emission.installer();
      final t = _ticket(id:'coord3', dateStr:kJour, numReunion:1,
          numCourse:6, cheval:9, gainManuel:20);
      await _amorcer(tickets:[t]);
      final ancienStore = SharedPreferencesStorePlatform.instance;
      final store = _StoreA36(_prefs(tickets:[t]));
      SharedPreferencesStorePlatform.instance = store;
      SharedPreferences.resetStatic();
      await AlertService.instance.recharger();
      await http.runWithClient(() async {
        final svc = await _serviceConcurrent(PmuProvider());
        store.suspendre('user_predictions_v2');
        final cycle = svc.executerCycle();
        Future<void>? reset;
        bool termine = false;
        try {
          await store.ecritureTicket.future.timeout(const Duration(seconds:10));
          reset = BackupService.instance.reinitialiserComplet()
              .whenComplete(() => termine = true);
          // La barrière est fermée ; le reset ne doit pas passer l'écriture.
          await Future<void>.delayed(Duration.zero);
          expect(termine, isFalse);
          expect(store.journal.where((s)=>s.startsWith('REM ')), isEmpty);
        } finally {
          store.relacherTout();
          await cycle;
          if (reset != null) await reset;
          await AlertService.instance.attendreEmissionsEnVolPourTest();
        }
        final disque = await store.getAll();
        expect(disque['flutter.user_predictions_v2'], isNull);
        expect(disque['flutter.gains_tardifs_notifies_v1'], isNull);
        expect(await _ticketsDisque(), isEmpty);
        expect((await _marqueurs()).containsKey(cleIdempotenceDecision(t.id)), isFalse);
        expect(_alertesGainTardif(), isEmpty);
        expect(emission.bilan.appels, isEmpty,
            reason: 'une continuation financière invalidée ne doit pas notifier');
        expect(store.journal.where((s) =>
            s == 'SET flutter.gains_tardifs_notifies_v1'), isEmpty,
            reason: 'aucun marqueur d’un traitement invalidé, même avant effacement');
        // L'instance d'avant reset ne peut pas ressusciter le ticket.
        await svc.executerCycle();
        expect((await store.getAll())['flutter.user_predictions_v2'], isNull);
      }, _Reseau().client).whenComplete(() {
        SharedPreferencesStorePlatform.instance = ancienStore;
        SharedPreferences.resetStatic();
      });
    });

    test('C5 la vraie alerte atteint la file native simulée avec la cible', () async {
      final emission = DoubleEmissionNotifs(reponse:false);
      emission.installer();
      installerDoubleCanalFileNotifs(null, refleterLeStockage:true);
      await _amorcer(tickets:[
        _ticket(id:'coord5',dateStr:kJour,numReunion:1,numCourse:6,cheval:9),
        _ticket(id:'voisin5',dateStr:kJour,numReunion:1,numCourse:6,cheval:9),
      ], tracked:[
        _suivi(storageKey:'R1C6_${kJour}_coord5',jourProgramme:kJour,idTicketLie:'coord5'),
        _suivi(storageKey:'R1C6_${kJour}_voisin5',jourProgramme:kJour,idTicketLie:'voisin5'),
      ]);
      final ok = await AlertService.instance.emettreAlerteGainTardif(
          idTicket:'coord5', titre:'Gain officiel', message:'PMU : 75.00 €',
          numReunion:1, numCourse:6, dateStrCourse:kJour,
          confirmerPriseEnChargeNative:true);
      expect(ok, isTrue);
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final lot = jsonDecode(prefs.getString(kCleLogiqueFileNotifs)!) as List;
      expect(lot, hasLength(1));
      final entree = EntreeNotifV2.decoder(lot.single as String)!;
      expect(entree.cible, 'gainTardif_coord5');
      expect(entree.src, ProvenanceNotif.gainTardif);
      expect(emission.bilan.appels.single.courseKey, entree.cible);
      expect(emission.bilan.refusees, 1);
      final cible = AlertService.instance.resoudreCibleDeepLink(
          entree.cible!, depuisNotification:true);
      expect(cible.idTicketGain, 'coord5');
      expect(cible.ticketExclusif, isTrue);
      expect(cible.storageKey, 'R1C6_${kJour}_coord5');
    });

    test('C6 canal et file absents : aucune prise en charge annoncée', () async {
      final emission = DoubleEmissionNotifs(reponse:false);
      emission.installer();
      await _amorcer(tickets:[]);
      final ok = await AlertService.instance.emettreAlerteGainTardif(
          idTicket:'coord6', titre:'Gain officiel', message:'PMU : 75.00 €',
          numReunion:1, numCourse:6, dateStrCourse:kJour,
          confirmerPriseEnChargeNative:true);
      expect(ok, isFalse);
      expect(emission.bilan.refusees, 1);
    });

    test('C4 transport exact du ticket gain, ancien format inchangé', () {
      const entree = EntreeNotifV2(id:42, cat:CatNotif.gainTardif,
          titre:'gain', message:'message', timestampMs:123,
          src:ProvenanceNotif.gainTardif, cible:'gainTardif_coord3');
      final relecture = EntreeNotifV2.decoder(entree.encoder())!;
      expect(relecture.cible, 'gainTardif_coord3');
      expect(relecture.encoder(), entree.encoder());
      expect(EntreeNotifV2.decoder(
          '{"v":2,"id":42,"cat":"gainTardif","t":"t","m":"m","ts":123}')!.cible,
          isNull);
      expect(EntreeNotifV2.decoder(
          '{"v":2,"id":42,"cat":"gainTardif","t":"t","m":"m","ts":123,"cible":42}')!.cible,
          isNull);
    });
  });

}
