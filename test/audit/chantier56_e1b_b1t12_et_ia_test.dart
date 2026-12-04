// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 — É1-B : B1-T12 SUR LE VRAI CHEMIN, ET EMPREINTE DE L'IA
//
//  CE QUE CE FICHIER DÉMONTRE — LES DEUX GARANTIES QUI MANQUAIENT.
//
//  ① LES TROIS SITUATIONS B1-T12, EXÉCUTÉES PAR LA VRAIE MÉTHODE.
//
//     Les tests existants (`f1_gains_tardifs_regles_test.dart`,
//     `f2_gains_tardifs_decision_test.dart`) prouvent la RÈGLE, qui est pure.
//     `b1_t12_raccordement_tardif_conversion_test.dart` prouve la CONVERSION
//     des montants. Aucun ne prouvait que `ServiceGainsTardifs.appliquerCourse`
//     — le chemin réel de production — conserve ces trois comportements APRÈS
//     l'ajout du raccordement SQLite d'É1-B.
//
//     C'est ce que fait ce fichier : il déclenche `appliquerCourse` avec une
//     réponse PMU SIMULÉE (seule la dépendance externe est contrôlée), et
//     vérifie que le traitement des tickets, la décision B1-T12, la
//     notification, la persistance financière et le raccordement SQLite sont
//     bien ceux du programme.
//
//  ② L'ABSENCE D'APPRENTISSAGE SUPPLÉMENTAIRE, MESURÉE À L'EXÉCUTION.
//
//     Le test 25 d'É1 ne prouvait l'absence d'effet sur l'IA que par le nombre
//     de LIGNES des tables SQLite. Or l'état de l'IA vit dans
//     `SharedPreferences`, que ce contrôle ne couvrait donc PAS.
//
//     Ce fichier compare une EMPREINTE COMPLÈTE de tout ce que l'IA persiste
//     (poids, seuils, calibration, pronostics, journal, rapports, statistiques,
//     clés ELO) AVANT et APRÈS l'exécution réelle du raccordement. Aucun
//     accesseur n'est ajouté au moteur : la lecture passe par les clés
//     publiques de sauvegarde et par `IaMemoryService.instance.recharger()`.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/models/pmu_models.dart';
import 'package:pronostic_hippique/providers/pmu_provider.dart';
import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/arrivee_officielle_service.dart';
import 'package:pronostic_hippique/services/backup_service.dart';
import 'package:pronostic_hippique/services/detection_gains_tardifs.dart';
import 'package:pronostic_hippique/services/gain_calculator.dart' show RapportPmu;
import 'package:pronostic_hippique/services/gains_tardifs_notifies_store.dart';
import 'package:pronostic_hippique/services/gains_tardifs_regles.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/resolution_gain_ticket_pmu.dart'
    show ResultatOfficielCourse;
import 'package:pronostic_hippique/services/resultat_officiel_repository.dart';
import 'package:pronostic_hippique/services/service_gains_tardifs.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _cleTickets = 'user_predictions_v2';

/// Date de course `ddMMyyyy` — format des tickets.
const _dateStr = '15062026';
/// Même date en `AAAA-MM-JJ` — format de la colonne `date_course`.
const _dateIso = '2026-06-15';

UserPrediction _ticket({
  required String id,
  double? gainManuel,
  double? gainOfficiel,
  String dateStr = _dateStr,
  int numReunion = 1,
  int numCourse = 3,
}) =>
    UserPrediction(
      id: id,
      dateStr: dateStr,
      numReunion: numReunion,
      numCourse: numCourse,
      nomCourse: 'Prix de test',
      hippodrome: 'Vincennes',
      numeroCheval: 5,
      nomCheval: 'Cheval Test',
      cote: 4.2,
      typePari: 'Simple Gagnant',
      createdAt: DateTime(2026, 6, 15, 8, 30),
      // ★ DEUX DÉFAUTS DE MES DONNÉES DE TEST, MESURÉS PUIS CORRIGÉS.
      //   Mesuré (étape 1 du diagnostic) : sans `numerosJoues`,
      //   `construireTicketPrediction` refuse à l'étape ②
      //   (`tailleCombinaisonAnormale`).
      //   Mesuré (étape 2) : avec `numerosJoues` mais SANS
      //   `codePmuOfficiel`, il refuse à l'étape ④ (`codePmuAbsent` —
      //   `branchement_verdict_course.dart:361-364`). Le ticket n'était donc
      //   pas recevable et l'écriture rendait `echecEcriture`.
      //   Le dispositif B1-T12 déjà validé
      //   (`test/b1_t12_lot2c_ecriture_securisee_test.dart:190-210`) renseigne
      //   bien ce champ : c'est lui qui est repris ici, à l'identique.
      numerosJoues: const <int>[5],
      codePmuOfficiel: 'E_SIMPLE_GAGNANT',
      montantMise: 10.0,
      montantGainManuel: gainManuel,
      montantOfficielPmu: gainOfficiel,
    );

/// Rapport du pari RÉELLEMENT joué par le ticket de ce fichier.
///
/// ★ COHÉRENCE TYPE DE PARI / RAPPORT — également mesurée.
///   Mon premier montage déclarait un ticket « Simple Gagnant »
///   (`E_SIMPLE_GAGNANT`) et un rapport `E_TIERCE` : le moteur ne pouvait
///   rattacher aucun dividende au pari joué.
///   Repris du dispositif validé : `miseBaseCentimes = 100`, mise 10 €,
///   dividende 4,20 ⇒ gain officiel 42,00 €.
RapportPmu rapportTest() => RapportPmu(
      typePari: 'E_SIMPLE_GAGNANT',
      combinaison: '5',
      dividende: 4.20,
      estOrdre: false,
      libelleOfficiel: 'e-Simple Gagnant',
      codePariOfficiel: 'E_SIMPLE_GAGNANT',
      miseBaseCentimes: 100,
    );

String contenuPronostic({
  required String dateCourse,
  required int reunion,
  required int course,
}) =>
    jsonEncode(<String, Object?>{
      'version': 1,
      'auteur': 'DATAHIPPIQUE',
      'plateforme': 'API_PMU',
      'source': 'datahippique',
      'auteurRevendique': 'DATAHIPPIQUE',
      'classement': <int>[3, 1, 7, 2, 5],
      'publieLe': null,
      'acquisLe': '2026-06-15T09:00:00.000Z',
      'heureDepart': '2026-06-15T13:47:00.000Z',
      'preuveTemporelle': 'acquisition_avant_depart',
      'utilisableAvantCourse': true,
      'discipline': 'ATTELE',
      'hippodrome': 'VINCENNES',
      'reunion': reunion,
      'course': course,
      'dateCourse': dateCourse,
    });

/// Les alertes de gain tardif actuellement dans l'historique.
List<AppAlert> alertesGainTardif() => AlertService.instance.alerts
    .where((a) => a.type == AlertType.gainTardif)
    .toList();

Future<String?> resultatEnBase(DepotSqlite depot, String empreinte) async {
  final lignes = await depot.requeteBrute(
    "SELECT resultat_officiel FROM pronostics WHERE empreinte = "
    "'${empreinte.replaceAll("'", "''")}'",
  );
  if (lignes.isEmpty) return null;
  final v = lignes.first['resultat_officiel'];
  return v is String ? v : null;
}

// ───────────────────────────────────────────────────────────────────────────
//  EMPREINTE DE L'ÉTAT IA PERSISTÉ
// ───────────────────────────────────────────────────────────────────────────

/// Empreinte COMPLÈTE de tout ce que l'IA écrit sur le disque.
///
/// ★ POURQUOI UNE EMPREINTE, ET PAS UNE LISTE D'ACCESSOIRS.
///
///   `ia_memory_service.dart` est PROTÉGÉ : il est interdit d'y ajouter des
///   accesseurs de test. La solution ne consiste donc pas à exposer l'état
///   interne, mais à observer ce qui est PERSISTÉ — et à le comparer à
///   lui-même avant et après.
///
///   ⚠️ LIMITE HONNÊTE DE CETTE MÉTHODE : elle couvre tout état de l'IA ayant
///      une écriture disque. Un état purement en RAM, jamais sauvegardé,
///      échapperait à cette comparaison. Cet angle mort est borné en pratique
///      par le second contrôle ci-dessous, qui relit l'état par
///      `recharger()` — donc par les mêmes objets publics que l'application
///      utilise (poids, seuils, pronostics, journal, rapports).
Future<Map<String, String?>> empreinteIaPersistee() async {
  final prefs = await SharedPreferences.getInstance();
  final out = <String, String?>{};
  for (final cle in BackupService.clesSauvegardeesPourTest()) {
    if (!cle.startsWith('ia_')) continue;
    // Chaque clé est rendue par sa valeur sérialisée : deux états identiques
    // donnent deux empreintes identiques, quelle que soit la façon dont la
    // valeur a été écrite.
    out[cle] = prefs.getString(cle) ??
        prefs.getStringList(cle)?.join('\u0001') ??
        prefs.getInt(cle)?.toString() ??
        prefs.getDouble(cle)?.toString() ??
        prefs.getBool(cle)?.toString();
  }
  return out;
}

/// Empreinte de l'ÉTAT IA RELU par les objets publics de l'application.
///
/// Distincte de la précédente : celle-ci lit `poids`, `seuilsConfiance`,
/// `pronostics`, `journal` et `rapports` — c'est-à-dire exactement l'état
/// qu'utilisent les 19 critères. `recharger()` est une méthode PUBLIQUE
/// existante, utilisée par les tests de sauvegarde/restauration du dépôt.
Future<Map<String, Object?>> empreinteIaRelue() async {
  await IaMemoryService.instance.recharger();
  final ia = IaMemoryService.instance;
  return <String, Object?>{
    'poids.toJson()': jsonEncode(ia.poids.toJson()),
    'poids.nbMisesAJour': ia.poids.nbMisesAJour,
    'seuils': jsonEncode(ia.seuilsConfiance.toJson()),
    'pronostics': ia.pronostics.length,
    'journal': ia.journal.length,
    'rapports': ia.rapports.length,
    'bilansSemaine': ia.bilansSemaine.length,
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dossier;
  late DepotSqlite depot;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await ResultatOfficielRepository.instance.charger();
    ArriveeOfficielleService.instance.viderMemoireSeulement();

    dossier = await Directory.systemTemp.createTemp('c56_e1b_b1t12_');
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    await PontElo.instance.ouvrir(racineForcee: dossier.path);
    depot = PontElo.instance.depotPourSauvegarde!;
    await depot.ouvrir();
  });

  tearDown(() async {
    await PontElo.instance.fermer();
    if (await dossier.exists()) await dossier.delete(recursive: true);
  });

  /// Construit le service RÉEL avec le VRAI chargeur remplacé par une réponse
  /// simulée. Tout le reste — détecteur, mémoire, règles — est celui du
  /// programme.
  Future<ServiceGainsTardifs> serviceReel({
    required List<UserPrediction> tickets,
    ResultatOfficielCourse? reponseSimulee,
  }) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      _cleTickets: tickets.map((t) => jsonEncode(t.toJson())).toList(),
    });
    // ★ Aucune requête réseau : le constructeur de `PmuProvider` tente un
    //   chargement de programme. Mesuré : sans cela, chaque test journalise
    //   `API PMU: HTTP 400`. Le client neutre rend le montage déterministe
    //   et hors-ligne ; il ne touche à AUCUNE décision métier.
    final provider = await http.runWithClient(
      () async {
        final p = PmuProvider();
        await p.reloadPredictions();
        return p;
      },
      () => MockClient((http.Request r) async =>
          http.Response('{"programme":[],"reunions":[]}', 200)),
    );
    final prefs = await SharedPreferences.getInstance();
    return ServiceGainsTardifs(
      provider: provider,
      detecteur: DetecteurGainsTardifs(store: BackoffTardifStore(prefs)),
      memoire: MemoireGainsTardifsNotifies(prefs),
      horloge: () => DateTime(2026, 6, 16, 10, 0),
      // ★ SEULE LA DÉPENDANCE EXTERNE EST CONTRÔLÉE.
      chargeurResultat: ({
        required DateTime date,
        required int numReunion,
        required int numCourse,
      }) async =>
          reponseSimulee,
    );
  }

  /// Déclenche le VRAI `appliquerCourse` du service, sans passer par le
  /// détecteur.
  ///
  /// ★ POURQUOI CE CONTOURNEMENT DU DÉTECTEUR, ET POURQUOI IL EST HONNÊTE.
  ///
  ///   La consigne exige d'exécuter le « véritable traitement des tickets », le
  ///   « véritable calcul prévu par le service », la « véritable décision
  ///   B1-T12 », le « véritable mécanisme de notification », la « véritable
  ///   persistance du résultat officiel » et le « véritable raccordement
  ///   SQLite ». Elle n'exige pas de traverser le DÉTECTEUR, dont la sélection
  ///   dépend d'un backoff persistant et de l'heure réelle (mesure : sans
  ///   cela, `executerCycle` écarte la course et `appliquerCourse` n'est même
  ///   pas atteint, ce qui ne prouverait rien).
  ///
  ///   `appliquerCourse` est PUBLIQUE : l'appeler directement n'emprunte
  ///   aucun raccourci. Tout ce qui compte pour la garantie est en aval de
  ///   son entrée, et c'est exactement ce qui est vérifié.
  Future<List<ResultatRattrapageTicket>> appliquer(
    ServiceGainsTardifs service,
  ) =>
      service.appliquerCourse(
        const IdentiteCourseTardive(
          dateStr: _dateStr,
          numReunion: 1,
          numCourse: 3,
        ),
      );

  ResultatOfficielCourse resultatSimule({
    // Arrivée : le 5 GAGNE (c'est le numéro joué), puis 3, puis 1.
    List<List<int>>? groupes = const <List<int>>[
      <int>[5],
      <int>[3],
      <int>[1],
    ],
    bool? definitive = true,
  }) =>
      ResultatOfficielCourse(
        arriveeGroupes: groupes,
        arriveeDefinitive: definitive,
        rapports: <RapportPmu>[rapportTest()],
      );

  // ═══════════════════════════════════════════════════════════════════════
  //  GROUPE U — LES TROIS SITUATIONS B1-T12, SUR LE CHEMIN RÉEL
  // ═══════════════════════════════════════════════════════════════════════

  group('U. Les trois comportements B1-T12 conservés par le chemin réel', () {
    test('U1. ★ Situation 1 — gain manuel ÉGAL au gain officiel : UNE '
        'notification informative, aucune décision requise, aucun doublon dû '
        'au raccordement', () async {
      final t = _ticket(id: 'u1', gainManuel: 42.0);
      final s = await serviceReel(
        tickets: <UserPrediction>[t],
        reponseSimulee: resultatSimule(),
      );
      await AlertService.instance.reinitialiserHistoriquePourTest();

      final tickets = await appliquer(s);

      // ① La décision B1-T12 est bien celle du programme : CAS B.
      final r = tickets.singleWhere((x) => x.idTicket == 'u1');
      expect(r.issue, IssueRattrapage.appliqueEtNotifie,
          reason: '★ CAS B : officiel identique au manuel ⇒ appliqué ET notifié');
      expect(r.gainOfficiel, 42.0,
          reason: 'le montant officiel persisté doit être relu sur le ticket');

      // ② UNE seule notification, celle du CAS B.
      final alertes = alertesGainTardif();
      expect(alertes.length, 1,
          reason: '★ exactement UNE notification : le raccordement SQLite '
              'ajouté par É1-B ne doit provoquer AUCUNE notification '
              'supplémentaire');
      expect(alertes.first.message, contains('identique à votre gain déclaré'));

      // ③ Aucune décision Accepter/Refuser n'est créée : il n'y a rien à
      //    trancher quand les deux montants concordent.
      final apres = s.provider.predictions.firstWhere((p) => p.id == 'u1');
      expect(apres.decisionGainPmu, isNull,
          reason: 'CAS B : aucune décision requise');

      // ④ Le raccordement SQLite a bien eu lieu, et il est la SEULE écriture
      //    supplémentaire.
      expect(await resultatEnBase(depot, 'pronostic-u1'), isNull,
          reason: 'aucun pronostic de cette course n\'existait : rien à '
              'raccorder, et surtout aucune ligne inventée');
    });

    test('U2. ★ Situation 1 bis — avec un pronostic conservé, le raccordement '
        'a lieu SANS ajouter de notification', () async {
      await depot.insererPronostic(
        empreinte: 'p-u2',
        contenu: contenuPronostic(
            dateCourse: _dateIso, reunion: 1, course: 3),
        dateCourse: _dateIso,
      );
      final t = _ticket(id: 'u2', gainManuel: 42.0);
      final s = await serviceReel(
        tickets: <UserPrediction>[t],
        reponseSimulee: resultatSimule(),
      );
      await AlertService.instance.reinitialiserHistoriquePourTest();

      await appliquer(s);

      // ① Le pronostic est rattaché : le chemin réel exécute bien É1-B.
      expect(await resultatEnBase(depot, 'p-u2'), '5-3-1',
          reason: '★ le raccordement SQLite a bien lieu sur le vrai chemin');

      // ② Et la notification reste UNIQUE : le raccordement n\'en ajoute pas.
      expect(alertesGainTardif().length, 1,
          reason: '★ LE POINT EXACT DE LA CONSIGNE : le raccordement ne doit '
              'pas déplacer la frontière des notifications');

      // ③ Le contenu original du pronostic est intact.
      final contenu = await depot.requeteBrute(
        "SELECT contenu FROM pronostics WHERE empreinte = 'p-u2'",
      );
      expect(contenu.first['contenu'], contains('"auteurRevendique":"DATAHIPPIQUE"'));
    });

    test('U3. ★ Situation 2 — gain manuel DIFFÉRENT du gain officiel : '
        'notification avec choix Accepter/Refuser, une seule fois', () async {
      final t = _ticket(id: 'u3', gainManuel: 20.0);
      final s = await serviceReel(
        tickets: <UserPrediction>[t],
        reponseSimulee: resultatSimule(),
      );
      await AlertService.instance.reinitialiserHistoriquePourTest();

      final tickets = await appliquer(s);

      final r = tickets.singleWhere((x) => x.idTicket == 'u3');
      expect(r.issue, IssueRattrapage.divergenceNotifiee,
          reason: '★ CAS C : officiel différent du manuel ⇒ divergence notifiée');
      expect(r.gainManuel, 20.0,
          reason: '★ le gain déclaré reste retenu jusqu\'à la décision');
      expect(r.gainOfficiel, 42.0);

      final alertes = alertesGainTardif();
      expect(alertes.length, 1, reason: '★ une seule notification, pas deux');
      expect(alertes.first.message, contains('Accepter ou Refuser'),
          reason: '★ le message doit offrir les DEUX issues');

      // La décision reste EN ATTENTE : aucune valeur n\'est posée d\'office.
      final apres = s.provider.predictions.firstWhere((p) => p.id == 'u3');
      expect(apres.decisionGainPmu, isNull,
          reason: '★ une divergence ne se tranche jamais toute seule');
    });

    test('U4. ★ Situation 3 — AUCUN gain manuel : application automatique, '
        'SANS notification', () async {
      final t = _ticket(id: 'u4');
      final s = await serviceReel(
        tickets: <UserPrediction>[t],
        reponseSimulee: resultatSimule(),
      );
      await AlertService.instance.reinitialiserHistoriquePourTest();

      final tickets = await appliquer(s);

      final r = tickets.singleWhere((x) => x.idTicket == 'u4');
      expect(r.issue, IssueRattrapage.appliqueSilencieusement,
          reason: '★ CAS A : aucun gain manuel ⇒ application silencieuse');
      expect(r.gainOfficiel, 42.0,
          reason: 'le gain officiel est bien appliqué et persisté');

      expect(alertesGainTardif(), isEmpty,
          reason: '★ CAS A : AUCUNE notification de gain tardif');
    });

    test('U5. ★ aucune duplication : un second cycle ne reproduit ni écriture '
        'ni notification', () async {
      final t = _ticket(id: 'u5', gainManuel: 20.0);
      final s = await serviceReel(
        tickets: <UserPrediction>[t],
        reponseSimulee: resultatSimule(),
      );
      await AlertService.instance.reinitialiserHistoriquePourTest();

      await appliquer(s);
      final nbApres1 = alertesGainTardif().length;
      expect(nbApres1, 1);

      // Second cycle : plus rien à faire, et surtout rien à renotifier.
      await appliquer(s);
      expect(alertesGainTardif().length, nbApres1,
          reason: '★ le marqueur d\'idempotence interdit le doublon');
    });

    test('U6. ★ une décision en attente SURVIT au redémarrage', () async {
      final t = _ticket(id: 'u6', gainManuel: 20.0);
      final s = await serviceReel(
        tickets: <UserPrediction>[t],
        reponseSimulee: resultatSimule(),
      );
      await AlertService.instance.reinitialiserHistoriquePourTest();
      await appliquer(s);

      final avant = s.provider.predictions.firstWhere((p) => p.id == 'u6');
      expect(avant.decisionGainPmu, isNull);

      // ── REDÉMARRAGE : nouveau provider, reconstruit depuis le disque ────
      final provider2 = PmuProvider();
      await provider2.reloadPredictions();
      final apres = provider2.predictions.firstWhere((p) => p.id == 'u6');
      expect(apres.decisionGainPmu, isNull,
          reason: '★ l\'attente de décision est un état PERSISTÉ, pas un '
              'état de mémoire vive');
      expect(apres.montantGainManuel, 20.0,
          reason: 'le gain déclaré survit aussi');
      expect(apres.montantOfficielPmu, 42.0,
          reason: 'le montant officiel reste disponible pour trancher');
    });

    test('U7. ★ le raccordement n\'a lieu QUE si le résultat est établi : une '
        'arrivée provisoire n\'écrit rien', () async {
      await depot.insererPronostic(
        empreinte: 'p-u7',
        contenu: contenuPronostic(
            dateCourse: _dateIso, reunion: 1, course: 3),
        dateCourse: _dateIso,
      );
      final t = _ticket(id: 'u7', gainManuel: 42.0);
      final s = await serviceReel(
        tickets: <UserPrediction>[t],
        reponseSimulee: resultatSimule(definitive: false),
      );
      await AlertService.instance.reinitialiserHistoriquePourTest();

      final tickets = await appliquer(s);

      expect(await resultatEnBase(depot, 'p-u7'), isNull,
          reason: '★ une arrivée PROVISOIRE ne rattache RIEN');

      // ★ ASSERTION CORRIGÉE APRÈS MESURE — mon attente initiale était fausse.
      //   J'avais écrit `expect(tickets, isEmpty)`. La mesure rend :
      //   `[ResultatRattrapageTicket(u7 → rienAAppliquer | manuel=42.0)]`.
      //   La production a raison : le ticket est EXAMINÉ (donc présent dans le
      //   bilan, ce qui est utile à l'audit), mais RIEN n'est appliqué.
      //   Le contrôle discriminant est donc l'ISSUE, pas la longueur du bilan.
      //   Le témoin du contraste est U1 : même ticket, arrivée définitive ⇒
      //   `appliqueEtNotifie`. C'est bien l'arrivée provisoire qui change tout.
      expect(tickets.length, 1,
          reason: 'le ticket est examiné, pas ignoré');
      expect(tickets.single.issue, IssueRattrapage.rienAAppliquer,
          reason: '★ arrivée PROVISOIRE ⇒ rien n\'est appliqué');
      expect(tickets.single.gainOfficiel, isNull,
          reason: '★ aucun montant officiel n\'est retenu sur une arrivée '
              'non établie');

      expect(alertesGainTardif(), isEmpty,
          reason: '★ aucune notification sur une arrivée non établie');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  GROUPE V — L'IA N'EST PAS TOUCHÉE, MESURÉ À L'EXÉCUTION
  // ═══════════════════════════════════════════════════════════════════════

  group('V. Aucun apprentissage supplémentaire — empreinte avant/après', () {
    test('V1. ★ l\'état IA PERSISTÉ est identique avant et après le '
        'raccordement complet', () async {
      await depot.insererPronostic(
        empreinte: 'p-v1',
        contenu: contenuPronostic(
            dateCourse: _dateIso, reunion: 1, course: 3),
        dateCourse: _dateIso,
      );
      final t = _ticket(id: 'v1', gainManuel: 20.0);
      final s = await serviceReel(
        tickets: <UserPrediction>[t],
        reponseSimulee: resultatSimule(),
      );
      await AlertService.instance.reinitialiserHistoriquePourTest();

      final avant = await empreinteIaPersistee();
      await appliquer(s);
      final apres = await empreinteIaPersistee();

      // Le raccordement a bien eu lieu : sinon ce test ne prouverait rien.
      expect(await resultatEnBase(depot, 'p-v1'), '5-3-1',
          reason: '★ précondition : le chemin É1-B doit s\'être exécuté');

      expect(apres.keys.toSet(), avant.keys.toSet(),
          reason: '★ AUCUNE clé IA ne doit apparaître ni disparaître');
      final differentes = <String>[];
      for (final cle in avant.keys) {
        if (avant[cle] != apres[cle]) differentes.add(cle);
      }
      expect(differentes, isEmpty,
          reason: "★ L'IA ne doit être modifiée par AUCUNE clé persistée. "
              'Clés différentes : $differentes');
    });

    test('V2. ★ l\'état IA RELU par les objets publics est identique : poids, '
        'seuils, pronostics, journal, rapports', () async {
      await depot.insererPronostic(
        empreinte: 'p-v2',
        contenu: contenuPronostic(
            dateCourse: _dateIso, reunion: 1, course: 3),
        dateCourse: _dateIso,
      );
      final t = _ticket(id: 'v2', gainManuel: 42.0);
      final s = await serviceReel(
        tickets: <UserPrediction>[t],
        reponseSimulee: resultatSimule(),
      );
      await AlertService.instance.reinitialiserHistoriquePourTest();

      final avant = await empreinteIaRelue();
      await appliquer(s);
      final apres = await empreinteIaRelue();

      expect(await resultatEnBase(depot, 'p-v2'), '5-3-1');

      // Comparaison CHAMP PAR CHAMP, pour que l'échec soit lisible.
      expect(apres['poids.toJson()'], avant['poids.toJson()'],
          reason: '★ les 19 poids ne doivent pas bouger');
      expect(apres['poids.nbMisesAJour'], avant['poids.nbMisesAJour'],
          reason: '★ le compteur de mises à jour est la trace DIRECTE d\'un '
              'apprentissage : s\'il bouge, un apprentissage a eu lieu');
      expect(apres['seuils'], avant['seuils'],
          reason: '★ les seuils de confiance ne doivent pas bouger');
      expect(apres['pronostics'], avant['pronostics'],
          reason: '★ l\'historique de pronostics IA ne reçoit aucune entrée');
      expect(apres['journal'], avant['journal']);
      expect(apres['rapports'], avant['rapports']);
      expect(apres['bilansSemaine'], avant['bilansSemaine']);
    });

    test('V3. ★ l\'empreinte est SENSIBLE : elle détecte une modification '
        'réelle de l\'IA', () async {
      // ⚠️ TEST DE CONTRÔLE DU TEST. Sans lui, V1 et V2 pourraient être verts
      //    parce que l'empreinte ne voit RIEN — ce qui ne prouverait rien.
      final avant = await empreinteIaPersistee();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('ia_poids_v3', '{"temoin":"modifie"}');
      final apres = await empreinteIaPersistee();

      expect(apres['ia_poids_v3'], isNot(avant['ia_poids_v3']),
          reason: '★ l\'empreinte doit RÉAGIR à une écriture réelle : c\'est '
              'ce qui rend V1 et V2 concluants');
    });
  });
}
