// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 2 — §5.2 : CHAÎNE COMPLÈTE DES GAINS TARDIFS SOUMISE À
//  L'IDENTITÉ DE COURSE — TÉMOINS PERMANENTS DE BOUT EN BOUT
//
//  ── CE QUE CES TÉMOINS EXIGENT, DANS L'ORDRE RÉEL DE LA PRODUCTION ──────
//
//   ① ACQUISITION : le détecteur ET le chargeur officiel interrogent la course
//      au JOUR OFFICIEL DU PROGRAMME porté par le ticket (`dateStr`), jamais au
//      jour civil d'un instant de départ. Preuve : toutes les URL émises pour
//      la course portent `/programme/15112026/` — la contre-épreuve 16112026
//      existe dans les captures, donc une mauvaise date produirait un AUTRE
//      résultat, pas du vide ;
//   ② PERSISTANCE : le montant officiel n'est écrit QUE sur le ticket légitime
//      (étape ③ de `appliquerTicket`, relecture du ticket persisté, puis du
//      disque) ;
//   ③ NOTIFICATION : l'identifiant durable est exactement
//      `gainTardif_<idTicket>`, et l'alerte porte le jour officiel ;
//   ④ NAVIGATION : l'ouverture depuis la notification présente la décision DU
//      TICKET CONCERNÉ ;
//   ⑤ NON-CONTAMINATION : un ticket d'une AUTRE JOURNÉE ou d'une AUTRE
//      RÉUNION n'hérite jamais du montant d'une course homonyme ;
//   ⑥ DEUX TICKETS, UNE SEULE COURSE : un seul bénéficie du gain tardif ;
//   ⑦ SUIVI ÉTRANGER : l'unique suivi correspondant à la course appartient à
//      un AUTRE ticket — la navigation ne doit PAS le substituer au ticket
//      réellement concerné par la liaison durable.
//
//  ── CHEMIN DE PRODUCTION EXERCÉ, SANS AUCUN CONTOURNEMENT ────────────────
//
//      ServiceGainsTardifs.executerCycle()                     (public)
//        → DetecteurGainsTardifs.executerCycle()               (public)
//            → PmuApiService.fetchRapportsAvecDiagnostic()     (réel)
//            → ZoneTurfService.chargerResultatsCourseComplet() (réel)
//        → ServiceGainsTardifs.appliquerCourse()
//            → chargerResultatOfficielCourse()                 (réel, défaut)
//            → PmuProvider.appliquerVerdictGainPredictionSecurise()
//            → deciderGainTardif() → _notifier()
//                → AlertService.emettreAlerteGainTardif()       (réel)
//      AlertTile.onTap                                         (réel)
//        → decisionsEnAttenteDeCourse()                        (réel)
//
//  ⚠️ FICHIER DE TEST UNIQUEMENT. Aucune formule, aucun seuil, aucun poids,
//     aucun critère n'est touché. Le réseau PMU est substitué par
//     `http.runWithClient` + `MockClient` servant les CAPTURES AUTHENTIQUES
//     (`test/fixtures/recherche_pmu/multi/`), et les points d'entrée publics
//     du service réel sont les seuls producteurs d'écritures et d'alertes.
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
import 'package:pronostic_hippique/models/pmu_models.dart' show UserPrediction;
import 'package:pronostic_hippique/providers/pmu_provider.dart';
import 'package:pronostic_hippique/screens/paris_detail_screen.dart';
import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/arrivee_officielle_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/detection_gains_tardifs.dart';
import 'package:pronostic_hippique/services/gain_pmu_types.dart' show EtatGain;
import 'package:pronostic_hippique/services/gains_tardifs_notifies_store.dart';
import 'package:pronostic_hippique/services/ia_badges_service.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_personality_service.dart';
import 'package:pronostic_hippique/services/ia_user_prefs_service.dart';
import 'package:pronostic_hippique/services/service_gains_tardifs.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';
import 'package:pronostic_hippique/widgets/bloc_decision_gain_tardif.dart';
import 'package:pronostic_hippique/widgets/paris/alert_widgets.dart';

import 'support/double_canal_file_notifs.dart';
import 'support/double_emission_notifs.dart';
import 'support/harnais_pmu_officiel.dart';

// ─────────────────────────── Constantes de scénario ─────────────────────────
//
// Captures AUTHENTIQUES mesurées :
//   prog_15112026 R1C6 : PRIX LA HAYE JOUSSELIN, 15 déclarés, arrivée
//                        [[9],[4],[15],[10],[1],[11],[7]], définitive ;
//                        E_SIMPLE_GAGNANT combinaison 9 → 750 centimes ⇒
//                        7,50 € pour 1 €.
//   prog_16112026 R1C6 : arrivée [[12],[8],[6],[3],[4],[9],[11],[10]],
//                        E_SIMPLE_GAGNANT combinaison 12 → 26,80 €.
//   prog_17112026 R2C6 : PRIX KALEE, arrivée [[3],[9],[1],[8],[4],[7],[6],
//                        [2],[5]], E_SIMPLE_GAGNANT combinaison 3 → 3,00 €.

const String kJour = '15112026';
const String kJourAutre = '16112026';
const String kJourAutreReunion = '17112026';

// ──────────────────────────── Préférences simulées ──────────────────────────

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

/// Ticket Simple Gagnant d'une course, dans l'état où la production le laisse
/// AVANT tout règlement officiel : `etatGain == null`, aucun montant officiel.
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
      nomCourse: 'PRIX A49-A',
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

  /// URL émises pour les points d'accès portant une identité de course.
  List<Uri> get urisCourse =>
      uris.where((Uri u) => u.path.contains('/R')).toList();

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
        final String? date =
            RegExp(r'/(\d{8})/').firstMatch(p)?.group(1);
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
              : http.Response.bytes(
                  utf8.encode(participantsReconstitues(course)), 200,
                  headers: entetes);
        }
        return course == null
            ? http.Response('{}', 404, headers: entetes)
            : http.Response.bytes(utf8.encode(json.encode(course)), 200,
                headers: entetes);
      });
}

/// Prépare le support et l'état mémoire : préférences, canal natif, caches.
///
/// ★ ARB-50 §3 — DRAIN PRÉALABLE DES ÉMISSIONS EN VOL.
///
///   Référence : `test/audit/r21_section4_atomicite_dedup_test.dart` (setUp :
///   le test suivant vérifie `nbReservationsPourDiag == 0`) et
///   `test/audit/arb50_contamination_r21_test.dart` (CP-6 : un test ne doit
///   pas voler l'identifiant que le test suivant doit émettre).
///
///   POURQUOI ICI, ET AVANT `setMockInitialValues` : deux témoins de ce fichier
///   partagent le même identifiant d'alerte (`gainTardif_a49a_ticketA`). La
///   chaîne d'émission du premier se termine APRÈS la fin du `test` (la
///   réservation est posée de façon synchrone dans `_addAlert`, l.2268, et
///   n'est libérée que dans la continuation, l.2296/2407/2424/2429).
///   `reinitialiserHistoriquePourTest()` ne vide PAS `_reservations`
///   (l.3297 : c'est délibéré, vider escamoterait le défaut). Une réservation
///   survivante fait donc rendre `false` à l'émission légitime du témoin
///   suivant (`if (_reservations.contains(alert.id)) return false;`, l.2208),
///   et sa notification n'existe jamais.
///
///   On attend les ÉMISSIONS RÉELLEMENT EN VOL par le mécanisme de production
///   existant (`attendreEmissionsEnVolPourTest`, ARB-45 §5), qui draine AUSSI
///   les écritures persistantes en cours. Aucun vidage de collection, aucune
///   durée arbitraire, aucun mécanisme nouveau.
///
///   ⚠️ L'ATTENTE EST FAITE PAR LE `tearDown` DE FICHIER, PAS ICI : dans un
///   `testWidgets`, le corps du test tourne en zone FakeAsync, où les futures
///   réelles (MethodChannel, greffon SharedPreferences) ne se résolvent
///   jamais. Un `tearDown` du paquet `test` s'exécute HORS de cette zone.
Future<void> _amorcer({
  required List<UserPrediction> tickets,
  List<TrackedCourse> tracked = const <TrackedCourse>[],
}) async {
  SharedPreferences.setMockInitialValues(
      _prefs(tickets: tickets, tracked: tracked));
  SharedPreferences.resetStatic();
  installerDoubleCanalFileNotifs(null);
  AlertService.instance.reinitialiserChaineFilePourTest();
  ZoneTurfService.viderCachePourResetComplet();
  await ArriveeOfficielleService.instance.charger();
  await IaMemoryService.instance.recharger();
  await AlertService.instance.recharger();
  await AlertService.instance.reinitialiserHistoriquePourTest();
}

/// Exécute UN cycle réel du service de rattrapage et rend son bilan.
Future<BilanRattrapage> _cycle(_Reseau reseau) async {
  late BilanRattrapage bilan;
  await http.runWithClient(() async {
    final PmuProvider pmu = PmuProvider();
    await pmu.reloadPredictions();
    final prefs = await SharedPreferences.getInstance();
    final ServiceGainsTardifs svc = ServiceGainsTardifs(
      provider: pmu,
      detecteur: DetecteurGainsTardifs(store: BackoffTardifStore(prefs)),
      memoire: MemoireGainsTardifsNotifies(prefs),
      // Horloge injectée : les captures sont datées de novembre 2026.
      horloge: () => DateTime(2026, 11, 17, 10, 0),
    );
    bilan = await svc.executerCycle();
  }, reseau.client);
  return bilan;
}

/// Le ticket tel qu'il est RÉELLEMENT écrit sur le support, relu du disque.
Future<Map<String, dynamic>> _ticketDisque(String id) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  final List<String> brut =
      prefs.getStringList('user_predictions_v2') ?? const <String>[];
  for (final String s in brut) {
    final Map<String, dynamic> m = jsonDecode(s) as Map<String, dynamic>;
    if (m['id'] == id) return m;
  }
  throw StateError('ticket $id absent du support');
}

List<AppAlert> _alertesGainTardif() => AlertService.instance.alerts
    .where((AppAlert a) => a.type == AlertType.gainTardif)
    .toList();

/// ★ ARB-50 §3 — DRAINE LES ÉMISSIONS EN VOL PAR LE MÉCANISME DE PRODUCTION
///   EXISTANT, puis vérifie que l'état est bien terminal.
///
///   Références : `test/audit/r21_section4_atomicite_dedup_test.dart`
///   (`attendreEmissionsEnVolPourTest` + contrôle de cohérence) et
///   `test/mandat2312_tg97_b1t12_redemarrage_reel_test.dart` D1 (drain avant
///   de lire l'état consommé). Aucun vidage de collection, aucune durée.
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

// ────────────────────────────── Montage écran ───────────────────────────────

http.Client _clientVide() => MockClient((http.Request r) async =>
    http.Response(
      jsonEncode(<String, Object?>{
        'programme': <String, Object?>{'reunions': <Object?>[]},
      }),
      200,
      headers: const <String, String>{'content-type': 'application/json'},
    ));

Future<PmuProvider> _monterTuile(
  WidgetTester tester, {
  required AppAlert alert,
}) =>
    http.runWithClient(() async {
      // ★ CONSTRUCTION SOUS LE CLIENT : le constructeur de `PmuProvider`
      //   déclenche `loadProgramme()`.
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
      return pmu;
    }, _clientVide);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDownAll(() {
    DataRefreshService.instance.dispose();
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  A49-A-1 — CHAÎNE COMPLÈTE : ACQUISITION AU JOUR DU PROGRAMME,
  //            PERSISTANCE SUR LE TICKET LÉGITIME, NOTIFICATION À
  //            L'IDENTIFIANT DURABLE EXACT
  // ═════════════════════════════════════════════════════════════════════════
  test(
      'A49-A-1 — gain tardif d\'un Simple Gagnant gagnant : rapports acquis au '
      'JOUR DU PROGRAMME, montant officiel persisté, notification unique à '
      'l\'identifiant durable exact', () async {
    final UserPrediction a = _ticket(
      id: 'a49a_ticketA',
      dateStr: kJour,
      numReunion: 1,
      numCourse: 6,
      cheval: 9, // gagnant authentique du 15/11 : dividende 7,50 €
      mise: 10.0,
      gainManuel: 20.0, // CAS C : divergence ⇒ notification + décision
    );
    await _amorcer(tickets: <UserPrediction>[a]);

    // ★ ARB-50 §3 — BARRIÈRE DU DOUBLE D'ÉMISSION : LES TÉMOINS DE CAUSE
    //   DOIVENT ÊTRE NÉCESSAIRES PAR CONSTRUCTION, PAS PROBABLES.
    //
    //   Le constat « émission en vol à la sortie du cycle » est un ALÉA si on
    //   l'observe sans rien faire : dans un `test()`, la chaîne d'émission
    //   peut légitimement atterrir avant le drainage, et l'assertion
    //   `emissionsEnVol > 0` échouerait alors pour une raison de VITESSE, pas
    //   pour une raison de fond.
    //
    //   Le double instrumenté du canal d'émission (`support/double_emission_notifs.dart`,
    //   R21 tour 18) sait RETENIR la réponse native : `bloquer()` maintient
    //   `invokeMethod('showNotification')` suspendu jusqu'à `liberer()`. Tant
    //   que la barrière est posée, la chaîne d'émission NE PEUT PAS atterrir :
    //   `_emissionsEnVol` la contient et la réservation de l'identifiant est
    //   posée. Les deux mesures de cause deviennent alors CERTAINES.
    //
    //   Ce que cela ne change pas : la production n'est pas touchée, la chaîne
    //   suit son chemin réel, `_addAlert`, la réservation et la consommation
    //   durable se font comme d'habitude. On ne fait que CHOISIR l'instant où
    //   la réponse native est rendue — ce que la production ne contrôle pas et
    //   qu'aucune assertion ne doit présumer.
    final DoubleEmissionNotifs canalEmission = DoubleEmissionNotifs();
    canalEmission.installer();
    canalEmission.bloquer();

    final _Reseau reseau = _Reseau();
    final BilanRattrapage bilan = await _cycle(reseau);

    // ① ACQUISITION AU JOUR OFFICIEL — toutes les URL de course portent le
    //    jour du programme du ticket ; aucune ne porte un autre jour.
    final List<Uri> uris = reseau.urisCourse;
    expect(uris, isNotEmpty,
        reason: 'TÉMOIN : le cycle a bien interrogé le réseau pour la course');
    expect(
      uris.every((Uri u) => u.path.contains('/$kJour/')),
      isTrue,
      reason: '★ toutes les URL de course portent le jour du PROGRAMME '
          '($kJour) — observées : ${uris.map((Uri u) => u.toString()).toList()}',
    );
    expect(
      uris.any((Uri u) => u.path.contains('rapports-definitifs')),
      isTrue,
      reason: '★ les rapports officiels ont été demandés au bon jour',
    );
    expect(
      uris.any((Uri u) => u.path.contains('participants')),
      isTrue,
      reason: '★ l\'arrivée officielle aussi',
    );

    // ② PERSISTANCE — le verdict officiel est écrit sur le ticket, mémoire ET
    //    disque, et le montant est CELUI DU DIVIDENDE AUTHENTIQUE :
    //    10 € × 7,50 € = 75,00 €.
    final ResultatRattrapageTicket r = bilan.tickets
        .singleWhere((ResultatRattrapageTicket x) => x.idTicket == 'a49a_ticketA');
    expect(r.issue, IssueRattrapage.divergenceNotifiee,
        reason: '★ CAS C : officiel 75,00 € ≠ manuel 20,00 € ⇒ divergence');
    final Map<String, dynamic> disque = await _ticketDisque('a49a_ticketA');
    expect(disque['montantOfficielPmu'], 75.0,
        reason: '★ 10 € × 7,50 € = 75,00 € — montant officiel réellement '
            'persisté sur le disque');
    expect(disque['etatGain'], EtatGain.attribue.toJson());
    expect(disque['montantGainManuel'], 20.0,
        reason: '★ la saisie de l\'utilisateur reste INTOUCHÉE');

    // ★ ARB-50 §3 — DRAIN DES ÉMISSIONS EN VOL AVANT TOUTE OBSERVATION
    //   DE L'ÉTAT, ET AVANT TOUT RECHARGEMENT.
    //
    //   La notification est produite par le producteur réel ; son identifiant
    //   est RÉSERVÉ de façon synchrone (`_addAlert`, l.2268) et n'est libéré
    //   que dans la continuation de la chaîne d'émission (l.2296/2407/2424/
    //   2429). Tant que cette chaîne n'a pas atterri, la réservation survit —
    //   et `reinitialiserHistoriquePourTest()` ne la vide pas (l.3297).
    //   A49-A-2 de ce même fichier émet le MÊME identifiant
    //   (`gainTardif_a49a_ticketA`) : sans drainage, sa réservation héritée
    //   ferait rendre `false` à `_addAlert` (l.2208) et sa notification
    //   n'existerait jamais. C'est le motif de contamination ARB-50 / CP-6.
    //
    //   Le drainage est le mécanisme de PRODUCTION existant
    //   (`attendreEmissionsEnVolPourTest`, ARB-45 §5), qui couvre les émissions
    //   ET les écritures persistantes en cours. Références : 
    //   `test/audit/r21_section4_atomicite_dedup_test.dart` (setUp vérifiant
    //   `nbReservationsPourDiag == 0`) et
    //   `test/mandat2312_tg97_b1t12_redemarrage_reel_test.dart` D1 (drain avant
    //   de lire l'état consommé).
    //
    //   MESURE AVANT / APRÈS — pour DÉMONTRER la cause, pas pour la masquer.
    final AlertService svcDrain = AlertService.instance;
    final Map<String, int> etatsAvant = Map<String, int>.from(
        svcDrain.etatsEmissionPourDiag);
    final int reservationsAvant = svcDrain.nbReservationsPourDiag;

    // ★ LIBÉRATION DE LA BARRIÈRE AVANT L'ATTENTE (jamais l'inverse).
    //
    //   Consigne : « Si un double de canal retient volontairement une émission,
    //   libérer sa barrière avant d'attendre. » Sans cette libération,
    //   `attendreEmissionsEnVolPourTest()` attendrait indéfiniment une chaîne
    //   que le double retient — l'interblocage qu'ARB-50 §3 interdit de
    //   réintroduire. La libération rend la réponse native (`true`), donc
    //   l'émission est CONFIRMÉE et la chaîne atterrit réellement.
    canalEmission.liberer();

    await svcDrain.attendreEmissionsEnVolPourTest();

    final Map<String, int> etatsApres = Map<String, int>.from(
        svcDrain.etatsEmissionPourDiag);
    final int reservationsApres = svcDrain.nbReservationsPourDiag;
    // TÉMOIN DE CAUSE : au moins une émission était en vol, et son atterrissage
    // a libéré la réservation. Ces DEUX mesures sont l'observation du mécanisme.
    expect(etatsAvant['emissionsEnVol'], greaterThan(0),
        reason: 'TÉMOIN DE CAUSE : la chaîne d\'émission était EN VOL à la '
            'sortie du cycle — c\'est elle qui porte la réservation');
    expect(reservationsAvant, greaterThan(0),
        reason: 'TÉMOIN DE CAUSE : l\'identifiant est RÉSERVÉ tant que la '
            'chaîne n\'a pas atterri');
    expect(etatsApres['emissionsEnVol'], 0,
        reason: '★ après drainage, plus aucune émission en vol');
    expect(etatsApres['ecrituresEnCours'], 0,
        reason: '★ après drainage, plus aucune écriture persistante en cours');
    expect(reservationsApres, 0,
        reason: '★ après drainage, plus AUCUNE réservation survivante — '
            'l\'identifiant est rendu à l\'état où `_addAlert` l.2208 '
            'l\'accepte (mesures : $etatsAvant / $reservationsAvant → '
            '$etatsApres / $reservationsApres)');

    // ③ NOTIFICATION — identifiant durable exact, jour officiel porté.
    final List<AppAlert> alertes = _alertesGainTardif();
    expect(alertes.length, 1, reason: '★ une seule notification de gain tardif');
    expect(alertes.single.id, 'gainTardif_a49a_ticketA',
        reason: '★ l\'identifiant durable est exactement '
            '`gainTardif_<idTicket>`');
    expect(alertes.single.jourProgramme, kJour,
        reason: '★ l\'alerte porte le JOUR OFFICIEL du programme');
    expect(alertes.single.numReunion, 1);
    expect(alertes.single.numCourse, 6);

    // La notification survit à un rechargement du service (elle est sur le
    // support, pas seulement en RAM).
    await AlertService.instance.recharger();
    final List<AppAlert> apres = _alertesGainTardif();
    expect(apres.length, 1);
    expect(apres.single.id, 'gainTardif_a49a_ticketA');
    expect(apres.single.jourProgramme, kJour);

    // La décision est bien EN ATTENTE sur ce ticket (aucune décision
    // automatique n'a été prise à la place de l'utilisateur).
    expect(disque['decisionGainPmu'], isNull,
        reason: '★ aucune décision Accepter/Refuser automatique');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  A49-A-2 — LA NOTIFICATION OUVRE LA DÉCISION EXACTE DU TICKET CONCERNÉ
  // ═════════════════════════════════════════════════════════════════════════
  testWidgets(
      'A49-A-2 — depuis la notification réelle, le tap ouvre la décision DU '
      'ticket lié, avec ses montants persistés', (WidgetTester tester) async {
    final UserPrediction a = _ticket(
      id: 'a49a_ticketA',
      dateStr: kJour,
      numReunion: 1,
      numCourse: 6,
      cheval: 9,
      mise: 10.0,
      gainManuel: 20.0,
    );
    await _amorcer(tickets: <UserPrediction>[a]);

    // ★ ARB-50 §3 — DOUBLE DU CANAL D'ÉMISSION, INSTALLÉ DANS LE CORPS DU TEST.
    //
    //   MESURÉ (sonde) : sous `testWidgets`, `invokeMethod('showNotification')`
    //   n'a AUCUN handler et sa réponse est acheminée par la vraie boucle de
    //   messages de la plateforme, qui ne tourne pas en zone FakeAsync. La
    //   `Future` reste donc suspendue POUR TOUJOURS : `emissionsEnVol` reste à
    //   1 et la réservation de l'identifiant n'est jamais libérée.
    //
    //   Le dépôt fournit déjà le double instrumenté du canal d'émission
    //   (`test/support/double_emission_notifs.dart`, R21 tour 18) : il répond
    //   `true`, donc l'émission est CONFIRMÉE, la chaîne atterrit, la
    //   réservation est libérée et l'identifiant est consommé durablement.
    //   Aucune barrière n'est posée ici : rien n'est retenu.
    //
    //   À installer dans le CORPS du test (et non dans un `setUp`) : un handler
    //   posé hors de la zone du test n'est pas visible de la zone FakeAsync
    //   (constat documenté dans le support, en-tête l.279+).
    final DoubleEmissionNotifs canalEmission = DoubleEmissionNotifs();
    canalEmission.installer();

    // ★ La notification est produite par le PRODUCTEUR RÉEL, dans le cycle
    //   réel : c'est la chaîne complète (acquisition → écriture → règle →
    //   notification), pas une émission isolée.
    final _Reseau reseau = _Reseau();
    await tester.runAsync(() async {
      // ★ R21 « remise à neuf de la chaîne de file » — MESURÉ, pas supposé.
      //
      //   `AlertService._chaineFile` (l.2779) retient la ZONE de sa création
      //   (documenté l.2798-2809). Or `_amorcer()` ci-dessus appelle
      //   `reinitialiserChaineFilePourTest()` en zone `testWidgets`
      //   (FakeAsync) : la chaîne neuve appartient donc à cette zone.
      //   `_enfilerNotifPersistee` passe par `_enchainerEcritureFile` (l.2632)
      //   qui attache un `.then` à cette chaîne : la continuation est enfilée
      //   dans la zone FakeAsync, qui ne la dépilera jamais pendant
      //   `runAsync`. Mesuré : le cycle rend la main avec
      //   `emissionsEnVol: 1 | reservations: 1` et ZÉRO appel au canal
      //   d'émission (`bilan.nbAppels == 0`) — la chaîne est bloquée AVANT
      //   `showNotification`, dans l'enfilement.
      //
      //   Remettre la chaîne à neuf ICI, en zone réelle (dans `runAsync`), lui
      //   donne son point de départ dans la zone qui s'exécute. Mesure après
      //   ce seul changement : `bilan.nbAppels == 1, acceptees == 1`, puis
      //   drainage → `emissionsEnVol: 0 | ecrituresEnCours: 0 | reservations: 0`.
      //   C'est exactement l'usage pour lequel cette méthode `@visibleForTesting`
      //   existe (l.2805), et ce n'est pas un contournement : la sérialisation
      //   des écrivains de file reste intacte.
      AlertService.instance.reinitialiserChaineFilePourTest();
      await _cycle(reseau);
      // ★ ARB-50 §3 — L'ÉMISSION DOIT AVOIR ATTERRI AVANT L'ASSERTION.
      //   `.single` ci-dessous lit `alerts` ; l'alerte est insérée de façon
      //   synchrone, mais sa chaîne d'émission porte la réservation de
      //   l'identifiant. On draine donc par le mécanisme de production
      //   (`attendreEmissionsEnVolPourTest`, qui couvre émissions ET écritures),
      //   comme `test/audit/r21_section4_atomicite_dedup_test.dart`. Aucune
      //   assertion de ce test n'est modifiée ; seul l'INSTANT d'observation
      //   devient certain. Le `runAsync` est nécessaire pour que les futures
      //   réelles puissent se résoudre hors FakeAsync.
      final AlertService svcDrain = AlertService.instance;
      await svcDrain.attendreEmissionsEnVolPourTest();
      expect(svcDrain.etatsEmissionPourDiag['emissionsEnVol'], 0,
          reason: '★ A49-A-2 : l\'émission a atterri avant l\'assertion');
      expect(svcDrain.etatsEmissionPourDiag['ecrituresEnCours'], 0,
          reason: '★ A49-A-2 : aucune écriture persistante en cours');
      expect(svcDrain.nbReservationsPourDiag, 0,
          reason: '★ A49-A-2 : aucune réservation survivante');
    });
    final AppAlert alerte = _alertesGainTardif().single;
    expect(alerte.id, 'gainTardif_a49a_ticketA');
    expect(alerte.jourProgramme, kJour,
        reason: '★ le producteur réel a écrit le jour officiel');
    // Le montant officiel est bien persisté, donc la décision existe.
    expect((await _ticketDisque('a49a_ticketA'))['montantOfficielPmu'], 75.0);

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
    expect(blocs.single.decision.id, 'a49a_ticketA',
        reason: '★ c\'est bien le ticket désigné par la liaison durable');
    expect(blocs.single.decision.gainManuel, 20.0);
    expect(blocs.single.decision.gainOfficiel, 75.0);
    // Les montants sont AFFICHÉS, pas seulement portés par le modèle.
    // `20.00 €` apparaît DEUX fois, et c'est attendu : « Gain déclaré » ET
    // « Gain gagné actuellement retenu » (le manuel reste retenu avant
    // décision). `75.00 €` n'apparaît qu'une fois : le gain officiel.
    expect(find.text('20.00 €'), findsNWidgets(2),
        reason: '★ gain déclaré ET gain retenu, tous deux à 20,00 €');
    expect(find.text('75.00 €'), findsOneWidget,
        reason: '★ gain officiel PMU affiché');
    expect(find.text('Gain gagné actuellement retenu'), findsOneWidget);
    expect(find.text('Décision en attente'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  A49-A-3 — DEUX TICKETS D'UNE MÊME COURSE : UN SEUL BÉNÉFICIE DU GAIN
  // ═════════════════════════════════════════════════════════════════════════
  test(
      'A49-A-3 — deux tickets de la MÊME course : un seul reçoit le gain '
      'tardif, l\'autre est réglé en perte établie sans notification', () async {
    final UserPrediction gagnant = _ticket(
      id: 'a49a_gagnant',
      dateStr: kJour,
      numReunion: 1,
      numCourse: 6,
      cheval: 9, // gagnant
      mise: 10.0,
      gainManuel: 20.0,
    );
    final UserPrediction perdant = _ticket(
      id: 'a49a_perdant',
      dateStr: kJour,
      numReunion: 1,
      numCourse: 6,
      cheval: 12, // non placé au Simple Gagnant (arrivée 9-4-15)
      mise: 10.0,
      gainManuel: null, // CAS A : aucun gain manuel déclaré
    );
    await _amorcer(tickets: <UserPrediction>[gagnant, perdant]);

    final _Reseau reseau = _Reseau();
    final BilanRattrapage bilan = await _cycle(reseau);
    // ★ ARB-50 §3 — drain des émissions en vol (même discipline qu'A49-A-1),
    //   pour que l'identifiant émis ici ne reste pas réservé après ce témoin.
    await _drainerEmissionsEnVol();

    // MUTUALISATION : la course n'est désignée qu'UNE fois, à UNE date.
    // `detection_gains_tardifs.dart` interroge les rapports pour CLASSER, puis
    // `chargerResultatOfficielCourse` les redemande pour ÉCRIRE : deux requêtes
    // de même URL sont donc normales. Ce qui ne doit jamais arriver, c'est
    // qu'une AUTRE course soit interrogée.
    final Set<String> coursesInterrogees = reseau.urisCourse.map((Uri u) {
      final String date =
          RegExp(r'/(\d{8})/').firstMatch(u.path)?.group(1) ?? '?';
      final RegExpMatch? rc = RegExp(r'/R(\d+)/C(\d+)').firstMatch(u.path);
      // Numéros NORMALISÉS en entiers : `R1/C6` et `R01/C06` sont la MÊME
      // course — le zéro-padding vient de l'URL, pas d'une autre course.
      return '$date/R${int.parse(rc!.group(1)!)}C${int.parse(rc.group(2)!)}';
    }).toSet();
    expect(coursesInterrogees.length, 1,
        reason: '★ une seule et unique course interrogée — observées : '
            '$coursesInterrogees');

    final ResultatRattrapageTicket rg = bilan.tickets
        .singleWhere((ResultatRattrapageTicket x) => x.idTicket == 'a49a_gagnant');
    final ResultatRattrapageTicket rp = bilan.tickets
        .singleWhere((ResultatRattrapageTicket x) => x.idTicket == 'a49a_perdant');
    expect(rg.issue, IssueRattrapage.divergenceNotifiee);
    expect(rp.issue, IssueRattrapage.appliqueSilencieusement,
        reason: '★ CAS A : aucun gain manuel ⇒ aucune notification');

    final Map<String, dynamic> dg = await _ticketDisque('a49a_gagnant');
    final Map<String, dynamic> dp = await _ticketDisque('a49a_perdant');
    expect(dg['montantOfficielPmu'], 75.0);
    expect(dp['montantOfficielPmu'], 0.0,
        reason: '★ perte établie à 0,00 € — le gain de l\'autre ticket n\'est '
            'JAMAIS propagé');
    expect(dp['etatGain'], EtatGain.perdu.toJson());

    // Une seule notification, celle du gagnant.
    final List<AppAlert> alertes = _alertesGainTardif();
    expect(alertes.length, 1);
    expect(alertes.single.id, 'gainTardif_a49a_gagnant');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  A49-A-4 — AUCUNE CONTAMINATION D'UN TICKET D'UNE AUTRE JOURNÉE
  // ═════════════════════════════════════════════════════════════════════════
  test(
      'A49-A-4 — ticket de MÊMES R/C mais d\'une AUTRE JOURNÉE : son propre '
      'résultat est acquis à SA date, jamais le gain de l\'autre jour', () async {
    final UserPrediction duJour = _ticket(
      id: 'a49a_dujour',
      dateStr: kJour,
      numReunion: 1,
      numCourse: 6,
      cheval: 9,
      mise: 10.0,
      gainManuel: 20.0,
    );
    // ★ MÊMES R1C6, AUTRE JOUR : le 16/11 le gagnant est le 12 (26,80 €) —
    //   le 9 y est 6e de l'arrivée. Une contamination donnerait 75,00 €.
    final UserPrediction autreJour = _ticket(
      id: 'a49a_autrejour',
      dateStr: kJourAutre,
      numReunion: 1,
      numCourse: 6,
      cheval: 9,
      mise: 10.0,
      gainManuel: null,
    );
    await _amorcer(tickets: <UserPrediction>[duJour, autreJour]);

    final _Reseau reseau = _Reseau();
    await _cycle(reseau);
    await _drainerEmissionsEnVol();

    // Chaque course est interrogée à SA date.
    expect(
      reseau.urisCourse.every((Uri u) =>
          u.path.contains('/$kJour/') || u.path.contains('/$kJourAutre/')),
      isTrue,
      reason: '★ aucune requête hors des deux journées des tickets — '
          'observées : ${reseau.urisCourse.map((Uri u) => u.toString()).toList()}',
    );
    final bool demandeAutreJour = reseau.urisCourse
        .any((Uri u) => u.path.contains('/$kJourAutre/'));
    expect(demandeAutreJour, isTrue,
        reason: 'TÉMOIN : la course du 16/11 a bien été acquise à sa date');

    final Map<String, dynamic> dj = await _ticketDisque('a49a_dujour');
    final Map<String, dynamic> da = await _ticketDisque('a49a_autrejour');
    expect(dj['montantOfficielPmu'], 75.0,
        reason: '★ le ticket du 15/11 reçoit le gain du 15/11');
    expect(da['montantOfficielPmu'], 0.0,
        reason: '★ le ticket du 16/11 reçoit SON résultat (perdu), jamais les '
            '75,00 € de l\'autre journée');
    expect(da['etatGain'], EtatGain.perdu.toJson());
    // Et aucune notification pour le ticket de l'autre journée (CAS A).
    expect(_alertesGainTardif().length, 1);
    expect(_alertesGainTardif().single.id, 'gainTardif_a49a_dujour');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  A49-A-5 — AUCUNE CONTAMINATION D'UN TICKET D'UNE AUTRE RÉUNION
  // ═════════════════════════════════════════════════════════════════════════
  test(
      'A49-A-5 — ticket de MÊME NUMÉRO DE COURSE mais d\'une AUTRE RÉUNION : '
      'aucune contamination', () async {
    final UserPrediction r1c6 = _ticket(
      id: 'a49a_r1c6',
      dateStr: kJour,
      numReunion: 1,
      numCourse: 6,
      cheval: 9,
      mise: 10.0,
      gainManuel: 20.0,
    );
    // ★ R2C6 du 17/11 : arrivée [[3],[9],...] — le 9 est 2e, donc PERDANT au
    //   Simple Gagnant. Une contamination par R1C6 donnerait un gain.
    final UserPrediction r2c6 = _ticket(
      id: 'a49a_r2c6',
      dateStr: kJourAutreReunion,
      numReunion: 2,
      numCourse: 6,
      cheval: 9,
      mise: 10.0,
      gainManuel: null,
    );
    await _amorcer(tickets: <UserPrediction>[r1c6, r2c6]);

    final _Reseau reseau = _Reseau();
    await _cycle(reseau);
    await _drainerEmissionsEnVol();

    final bool demandeR2 = reseau.urisCourse
        .any((Uri u) => u.path.contains('/R2/C6/') || u.path.contains('/R02/C06/'));
    expect(demandeR2, isTrue,
        reason: 'TÉMOIN : la course R2C6 a bien été acquise à sa réunion — '
            'observées : ${reseau.urisCourse.map((Uri u) => u.toString()).toList()}');

    final Map<String, dynamic> d1 = await _ticketDisque('a49a_r1c6');
    final Map<String, dynamic> d2 = await _ticketDisque('a49a_r2c6');
    expect(d1['montantOfficielPmu'], 75.0);
    expect(d2['montantOfficielPmu'], 0.0,
        reason: '★ le ticket de R2C6 reçoit son propre résultat (perdu)');
    expect(_alertesGainTardif().length, 1);
    expect(_alertesGainTardif().single.id, 'gainTardif_a49a_r1c6');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  A49-A-6 — L'UNIQUE SUIVI CORRESPONDANT APPARTIENT À UN AUTRE TICKET :
  //            LA NAVIGATION NE LE SUBSTITUE PAS AU TICKET CONCERNÉ
  // ═════════════════════════════════════════════════════════════════════════
  testWidgets(
      'A49-A-6 — un suivi unique de mêmes R/C/jour lié à un AUTRE ticket ne '
      'remplace pas le ticket désigné par la liaison durable ; et la décision '
      'reste atteignable après purge du suivi temporaire',
      (WidgetTester tester) async {
    // Deux tickets de la même course : A est concerné par la notification,
    // B est le ticket auquel appartient l'unique suivi temporaire.
    final UserPrediction a = _ticket(
      id: 'a49a_concerne',
      dateStr: kJour,
      numReunion: 1,
      numCourse: 6,
      cheval: 9,
      mise: 10.0,
      gainManuel: 20.0,
    );
    final UserPrediction b = _ticket(
      id: 'a49a_autre',
      dateStr: kJour,
      numReunion: 1,
      numCourse: 6,
      cheval: 12,
      mise: 10.0,
      // Aucun gain manuel déclaré : ce ticket est réglé en perte établie et ne
      // produit AUCUNE notification — l'unique alerte du scénario est donc
      // celle du ticket A, et le suivi temporaire reste le sien de B.
      gainManuel: null,
    );
    // ↓ le suivi temporaire de la course, lié au ticket B.
    final TrackedCourse suivi = _suivi(
      storageKey: 'R1C6_${kJour}_a49a',
      jourProgramme: kJour,
      idTicketLie: 'a49a_autre',
    );
    await _amorcer(tickets: <UserPrediction>[a, b], tracked: <TrackedCourse>[suivi]);

    // ★ ARB-50 §3 — même raison qu'A49-A-2 : sans handler du canal
    //   `showNotification`, la chaîne d'émission reste suspendue pour toujours
    //   en zone FakeAsync et le drainage ne rendrait jamais la main.
    final DoubleEmissionNotifs canalEmission = DoubleEmissionNotifs();
    canalEmission.installer();

    // ★ Chaîne réelle complète : l'alerte provient du cycle, donc le montant
    //   officiel est RÉELLEMENT persisté sur le ticket A.
    final _Reseau reseau = _Reseau();
    await tester.runAsync(() async {
      // ★ R21 — même raison qu'A49-A-2 : `_amorcer()` a remis la chaîne de
      //   file à neuf en zone FakeAsync, où ses continuations ne s'exécutent
      //   jamais. On la remet à neuf ici, en zone réelle.
      AlertService.instance.reinitialiserChaineFilePourTest();
      await _cycle(reseau);
      await _drainerEmissionsEnVol();
    });
    final AppAlert alerte = _alertesGainTardif().single;
    expect(alerte.id, 'gainTardif_a49a_concerne');

    await _monterTuile(tester, alert: alerte);
    await tester.tap(find.byType(AlertTile));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));

    // ★ Le suivi étranger n'est PAS ouvert à la place du ticket concerné.
    expect(find.byType(ParisDetailScreen), findsNothing,
        reason: '★ l\'unique suivi de mêmes R/C/jour appartient à un AUTRE '
            'ticket : il ne doit pas être substitué au ticket réellement '
            'concerné par la liaison durable');
    expect(find.text('Décision de gain en attente'), findsOneWidget,
        reason: '★ la décision du ticket concerné est bien présentée');
    final Iterable<BlocDecisionGainTardif> blocs = tester
        .widgetList<BlocDecisionGainTardif>(find.byType(BlocDecisionGainTardif));
    expect(
      blocs.map((BlocDecisionGainTardif x) => x.decision.id),
      contains('a49a_concerne'),
      reason: '★ la décision du ticket désigné par la liaison durable est '
          'présentée',
    );
    expect(blocs.first.decision.id, 'a49a_concerne',
        reason: '★ elle passe EN TÊTE (liaison durable certaine)');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();

    // ── PURGE DU SUIVI TEMPORAIRE : la décision reste atteignable ──────────
    for (final String k in AlertService.instance.trackedCourses.keys.toList()) {
      await AlertService.instance.retirerSuivi(k);
    }
    expect(AlertService.instance.trackedCourses, isEmpty);

    await _monterTuile(tester, alert: alerte);
    await tester.tap(find.byType(AlertTile));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));

    expect(find.text('Décision de gain en attente'), findsOneWidget,
        reason: '★ sans suivi temporaire, la décision reste présentée');
    final Iterable<BlocDecisionGainTardif> apres = tester
        .widgetList<BlocDecisionGainTardif>(find.byType(BlocDecisionGainTardif));
    expect(apres.first.decision.id, 'a49a_concerne');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
