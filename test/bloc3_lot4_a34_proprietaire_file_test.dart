// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 4 — A34 : PROPRIÉTAIRE UNIQUE DE LA FILE DES NOTIFICATIONS
//
//  TÉMOIN DART — la chaîne complète d'UN identifiant, de son origine à
//  l'ouverture du ticket exact.
// ═══════════════════════════════════════════════════════════════════════════
//
//  CE QUE LA CONSIGNE ASTRA §4.4 EXIGE (verbatim)
//    « Ne pas réintroduire un écrivain Dart concurrent. Suivre un identifiant
//      depuis son origine jusqu'à la réservation, `file_notifs`, la lecture
//      native, le canal, la reprise et l'ouverture. Rejouer A51 avec
//      l'identifiant réellement émis. Provoquer deux producteurs simultanés,
//      un envoi refusé, une écriture native refusée et une interruption avant
//      acquittement. Attendre la fin des émissions avant la réinitialisation
//      de test. Vérifier la notification effective sur appareil, une cible
//      ouverte exacte, aucune substitution par un ticket voisin si la cible a
//      disparu. Conserver les journaux de réservation et de libération, sans
//      vider manuellement les collections. »
//
//  ── CE QUE CE TÉMOIN MESURE, ET SUR QUEL CHEMIN ──────────────────────────
//
//    R1  UN SEUL ÉCRIVAIN. Recensement exhaustif des appels qui écrivent la
//        clé `hippique_pending_notifs` : un seul chemin de production
//        (`FileNotifsDart.ajouter` → `FileNotifsNative.ajouter`). Le seul autre
//        écrivain déclaré est `enfilerHorsChainePourMesure`, marqué
//        `@visibleForTesting` et appelé par AUCUN chemin de production —
//        vérifié par recherche, pas par affirmation.
//
//    R2  LA CHAÎNE D'UN IDENTIFIANT RÉEL. L'identifiant est produit par le
//        producteur de production (`_checkAlerts` → `_imminent`), PAS fabriqué
//        dans le test. On suit ensuite, dans l'ordre :
//          origine → réservation → file_notifs (entrée V2 sur disque) →
//          lecture native → canal (`showNotification`) → reprise (le Worker
//          relit la file) → ouverture (`resoudreCibleDeepLink`).
//
//    R3  DEUX PRODUCTEURS SIMULTANÉS. Sonde de suspension installée : deux
//        enfilements concurrents ne se chevauchent JAMAIS (max = 1) et les
//        deux entrées arrivent, aucune perdue.
//
//    R4  ENVOI REFUSÉ. Le canal d'émission répond `false` : l'entrée RESTE
//        dans la file (le Worker la traitera), l'identifiant n'est pas consommé.
//
//    R5  ÉCRITURE NATIVE REFUSÉE. `file_notifs` répond `ok:false` : aucune
//        confirmation, l'identifiant n'est pas consommé, une nouvelle tentative
//        est possible (règle r21_t8, rejouée par le chemin de production).
//
//    R6  INTERRUPTION AVANT ACQUITTEMENT. Le canal d'émission ne répond
//        jamais (barrière) : l'entrée est DÉJÀ dans la file — c'est l'ordre
//        voulu (« enfiler d'abord »). Après libération, l'acquittement arrive
//        et l'entrée est retirée.
//
//    R7  AUCUN DOUBLON. Deux émissions concurrentes sur le MÊME identifiant
//        n'atteignent le canal natif qu'UNE fois.
//
//    R8  ATTENTE AVANT RÉINITIALISATION. `attendreEmissionsEnVolPourTest()`
//        draine les chaînes réelles avant toute réinitialisation de test ;
//        `nbReservationsPourDiag` revient à 0 SANS `clear()`, ce qui prouve
//        que la libération vient de la production.
//
//    R9  OUVERTURE EXACTE, SANS SUBSTITUTION. Rejeu d'A51 avec l'identifiant
//        réellement émis : la cible désigne le ticket exact ; si ce ticket a
//        disparu du suivi, la résolution NE SE RABAT PAS sur un ticket voisin.
//
//  ⚠️ CE QUE CE TÉMOIN NE PROUVE PAS — ET QUI RESTE UNE OBLIGATION PHYSIQUE
//     (consigne Astra §4.2 et §4.4 : « A32 et A34 doivent être validés sur un
//      appareil ») :
//       • la notification RÉELLEMENT affichée par Android (son, vibration,
//         absorption par le système) ;
//       • la réception utilisateur réelle ;
//       • l'exécution réelle du Worker Kotlin sur un appareil (ici, la
//         « reprise » est vérifiée du côté des données : l'entrée est bien
//         présente sur disque sous la clé PHYSIQUE que le Worker lit ;
//         l'exécution du Worker elle-même appartient au harnais JVM, groupe
//         G*, qui compile le Kotlin de PRODUCTION contre le vrai `android.jar`) ;
//       • l'atomicité entre la mémoire Dart et le disque Android.
//     Aucune de ces validations n'est déduite d'un témoin logiciel.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/file_notifs_native.dart';
import 'package:pronostic_hippique/services/notif_file_v2.dart';

import 'support/double_canal_file_notifs.dart';
import 'support/double_emission_notifs.dart';

// ════════════════════════════ Outils ═══════════════════════════════════════

String _fmt(DateTime d) => '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

/// Attente d'ÉVÉNEMENT (jamais une durée arbitraire) : on pompe la boucle
/// jusqu'à ce que [condition] devienne vraie, et l'échec est explicite.
Future<void> _attendreQue(
  bool Function() condition, {
  required String description,
  int maxTours = 2000,
}) async {
  for (int i = 0; i < maxTours; i++) {
    if (condition()) return;
    await Future<void>.delayed(Duration.zero);
  }
  throw StateError(
    'attendreQue : « $description » n\'est jamais devenu vrai après '
    '$maxTours tours. Ce n\'est pas une lenteur, c\'est un état faux.',
  );
}

/// Un ticket suivi, dans la forme que `_load()` relit réellement
/// (`tracked_courses_v1` → `TrackedCourse.fromJson`).
Map<String, dynamic> _ticketJson({
  required String storageKey,
  required String? jourProgramme,
  required DateTime heureDepart,
  int numReunion = 1,
  int numCourse = 1,
  double mise = 20.0,
}) =>
    <String, dynamic>{
      'numReunion': numReunion,
      'numCourse': numCourse,
      'nomCourse': 'PRIX A34 R$numReunion C$numCourse',
      'hippodrome': 'VINCENNES',
      'heureDepart': heureDepart.toIso8601String(),
      'jourProgramme': jourProgramme,
      'numeroCheval': 7,
      'nomCheval': 'CHEVAL_7',
      'miseEngagee': mise,
      'typePari': 'Simple Gagnant',
      'numerosJoues': <int>[7],
      'numerosDansOrdre': <int>[7],
      'codePmuOfficiel': 'E_SIMPLE_GAGNANT',
      'cote': 2.5,
      'scoreIA': 70.0,
      'storageKey': storageKey,
    };

/// Configuration minimale : seule l'alerte imminente est active. Les autres
/// producteurs sont coupés pour que le test mesure UN producteur, et pour que
/// la vérification ne déclenche aucun accès réseau (`activerResultats: false`).
Map<String, Object?> _configJson({bool imminente = true}) =>
    <String, Object?>{
      'activerCourseImminente': imminente,
      'activerCourseCommence': false,
      'activerCourseEnCours': false,
      'activerResultats': false,
      'activerRappelMise': false,
      'minutesAvantDepart': 15,
      'vibrationsActivees': true,
      'sonsActives': true,
      'scopeToutes': true,
      'scopeFavoris': false,
      'scopeSuivies': false,
      'activerConseilIA': false,
      'activerCoteChute': false,
      'activerDerniereChance': false,
      'activerRappelQuotidien': false,
      'rappelHeure': 9,
      'rappelMinute': 0,
      'activerProgressionElo': false,
    };

Map<String, Object> _prefsAvecTicket(Map<String, dynamic> ticket) =>
    <String, Object>{
      'ia_precision_migrated_v3': true,
      'tracked_courses_v1': <String>[json.encode(ticket)],
      'alert_config_v1': json.encode(_configJson()),
    };

/// L'état de la file sur DISQUE, sous la clé PHYSIQUE que le Worker lit.
Future<List<String>> _fileSurDisque() async {
  final SharedPreferences p = await SharedPreferences.getInstance();
  final String? brut = p.getString(kCleLogiqueFileNotifs);
  if (brut == null) return <String>[];
  final Object? d = jsonDecode(brut);
  if (d is List) return d.map((e) => e.toString()).toList();
  return <String>[brut];
}

/// Prépare un processus NEUF : magasin vide, canal de file stateful, service
/// remis à plat. Aucune collection n'est vidée « à la main » : la remise à
/// plat passe par les chemins de production (`recharger`).
Future<void> _resetProcessus({
  Map<String, Object>? initial,
  bool refleterLeStockage = true,
}) async {
  SharedPreferences.setMockInitialValues(initial ?? <String, Object>{});
  SharedPreferences.resetStatic();
  installerDoubleCanalFileNotifs(null, refleterLeStockage: refleterLeStockage);
  AlertService.instance.reinitialiserChaineFilePourTest();
  FileNotifsDart.reinitialiserDiagnosticPourTest();
  await AlertService.instance.recharger();
  await AlertService.instance.reinitialiserHistoriquePourTest();
  await AlertService.instance.updateConfig(
    AlertConfig.fromJson(_configJson()),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() async {
    // ⚠️ ATTENDRE LES ÉMISSIONS AVANT TOUTE RÉINITIALISATION (consigne §4.4).
    //    C'est le registre de production qui draine : aucun `clear()`.
    await AlertService.instance.attendreEmissionsEnVolPourTest();
    AlertService.instance.installerSondeSuspensionPourTest(null);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  R1 — UN SEUL ÉCRIVAIN DE LA FILE
  // ═════════════════════════════════════════════════════════════════════════
  group('A34/R1 — un seul écrivain de la file', () {
    test('R1 — un seul chemin d\'écriture de production, recensé', () {
      final String src = File('lib/services/alert_service.dart').readAsStringSync();

      // ① DELTA DES APPELS AU PROPRIÉTAIRE NATIF, mesuré (pas souhaité).
      final List<String> operations = <String>[
        'ajouter',
        'retirer',
        'retirerLot',
        'migrer',
        'remplacer',
        'effacer',
        'nettoyerPerimees',
      ];
      final Map<String, int> compte = <String, int>{
        for (final String op in operations)
          op: RegExp('FileNotifsDart\\.$op\\(').allMatches(src).length,
      };
      // ② ÉCRITURE DIRECTE DE LA CLÉ : une seule occurrence, dans le témoin
      //    négatif marqué `@visibleForTesting`.
      final int ecrituresDirectes = RegExp(
        r'_ecrireOuRefuser\(\s*prefs,\s*kCleLogiqueFileNotifs',
      ).allMatches(src).length;

      // ignore: avoid_print
      print('[A34/R1] appelsNatif=$compte ecrituresDirectes=$ecrituresDirectes');

      expect(compte['ajouter'], greaterThan(0),
          reason: 'TÉMOIN : l\'enfilement passe par le propriétaire natif');
      expect(ecrituresDirectes, 1,
          reason: 'UNE seule écriture directe de la clé doit subsister — le '
              'témoin négatif `enfilerHorsChainePourMesure`. Une seconde '
              'signalerait un écrivain Dart concurrent réintroduit.');
    });

    test('R1b — l\'unique écriture directe est un témoin de test, sans appelant',
        () {
      final String src = File('lib/services/alert_service.dart').readAsStringSync();

      // Elle est déclarée `@visibleForTesting` et son nom le dit.
      final int idx = src.indexOf('Future<String?> enfilerHorsChainePourMesure(');
      expect(idx, greaterThan(0),
          reason: 'le témoin négatif déclaré doit être présent');
      final String avant = src.substring(
          idx - 400 < 0 ? 0 : idx - 400, idx);
      expect(avant.contains('@visibleForTesting'), isTrue,
          reason: 'il doit être marqué @visibleForTesting');

      // Et AUCUN appelant dans lib/.
      final List<File> fichiers = Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((File f) => f.path.endsWith('.dart'))
          .toList();
      int appelants = 0;
      for (final File f in fichiers) {
        final int n = RegExp(r'\.enfilerHorsChainePourMesure\(')
            .allMatches(f.readAsStringSync())
            .length;
        appelants += n;
      }
      expect(appelants, 0,
          reason: '★ aucun chemin de production ne doit appeler le témoin '
              'négatif : ce serait un second écrivain Dart concurrent');
      // ignore: avoid_print
      print('[A34/R1b] appelantsEnProduction=$appelants');
    });

    test('R1c — le Worker lit la clé que Dart écrit (même clé PHYSIQUE)', () async {
      await _resetProcessus();
      final String entree = EntreeNotifV2(
        id: 77,
        cat: CatNotif.courseImminente,
        titre: 't',
        message: 'm',
        timestampMs: 1000,
      ).encoder();
      await AlertService.instance.enfilerNotifPourTest(entree);

      final SharedPreferences p = await SharedPreferences.getInstance();
      // La clé PHYSIQUE est `flutter.` + clé LOGIQUE.
      final String? brut = p.getString(kCleLogiqueFileNotifs);
      expect(brut, isNotNull);

      final String worker = File(
              'android/app/src/main/kotlin/com/racepredictor/predict/HippiqueWorker.kt')
          .readAsStringSync();
      expect(worker.contains(kClePhysiqueFileNotifs), isTrue,
          reason: 'le Worker doit lire EXACTEMENT $kClePhysiqueFileNotifs');
      expect(kClePhysiqueFileNotifs, 'flutter.$kCleLogiqueFileNotifs');
      // ignore: avoid_print
      print('[A34/R1c] clePhysique=$kClePhysiqueFileNotifs '
          'entreePresente=${brut != null}');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  R2 — LA CHAÎNE D'UN IDENTIFIANT RÉELLEMENT ÉMIS
  // ═════════════════════════════════════════════════════════════════════════
  group('A34/R2 — d\'un identifiant réel : origine → ouverture', () {
    test(
        'R2 — l\'identifiant produit par `_checkAlerts` traverse réservation, '
        'file, canal et reprise, puis résout le ticket EXACT', () async {
      final DateTime now = DateTime.now();
      final String jour = _fmt(now);
      final String skA = 'R1C1_${jour}_111';
      final String skB = 'R1C1_${jour}_222';

      // A : dans la fenêtre imminente, jour officiel ÉTABLI (sinon aucune
      // cible ne peut être démontrée).
      final Map<String, dynamic> ticketA = _ticketJson(
        storageKey: skA,
        jourProgramme: jour,
        heureDepart: now.add(const Duration(minutes: 10)),
      );
      final Map<String, dynamic> ticketB = _ticketJson(
        storageKey: skB,
        jourProgramme: jour,
        heureDepart: now.add(const Duration(hours: 5)),
      );

      await _resetProcessus(initial: <String, Object>{
        ..._prefsAvecTicket(ticketA),
        'tracked_courses_v1': <String>[
          json.encode(ticketA),
          json.encode(ticketB),
        ],
      });

      // ── Le canal d'émission est un double qui COMPTE les appels ──────────
      final DoubleEmissionNotifs canal = DoubleEmissionNotifs();
      canal.installer();

      // ── ORIGINE : le producteur de production, par le chemin de production.
      //    `init()` → `_load()` → `_startWatchdog()` → `_checkAlerts()`.
      await AlertService.init();

      await _attendreQue(
        () => AlertService.instance.alerts.any((AppAlert a) => a.id.endsWith('_imminent')),
        description: 'le producteur `_imminent` a émis son alerte',
      );
      await AlertService.instance.attendreEmissionsEnVolPourTest();

      final AppAlert alerte = AlertService.instance.alerts
          .firstWhere((AppAlert a) => a.id.endsWith('_imminent'));

      // ① ORIGINE — l'identifiant est celui que la PRODUCTION a fabriqué.
      expect(alerte.id, '${skA}_imminent',
          reason: 'l\'identifiant est composé par le producteur réel');
      expect(alerte.provenance, ProvenanceNotif.courseImminente);

      // ② CANAL — la notification a réellement été demandée au natif, avec
      //    EXACTEMENT cet identifiant comme cible d'ouverture.
      final BilanEmission bilan = canal.bilan;
      expect(bilan.appels, isNotEmpty,
          reason: 'au moins une demande d\'émission est parvenue au canal');
      final AppelEmission appel = bilan.appels
          .firstWhere((AppelEmission a) => a.courseKey == alerte.id);
      expect(appel.courseKey, alerte.id,
          reason: '★ le payload natif est EXACTEMENT l\'identifiant de l\'alerte');
      expect(appel.notifId, isNot(-1),
          reason: 'la notification a été présentée avec un identifiant Android');

      // ③ RÉSERVATION LIBÉRÉE — la chaîne est allée jusqu'au bout : après
      //    acquittement, la réservation a disparu SANS qu'aucun `clear()`
      //    n'ait été appelé (preuve : `nbReservationsPourDiag` est revenu à 0
      //    par la production elle-même).
      expect(AlertService.instance.nbReservationsPourDiag, 0,
          reason: '★ la réservation est libérée par la production à '
              'l\'atterrissage de la chaîne');
      expect(AlertService.instance.nbSentIdsPourTest, greaterThanOrEqualTo(1),
          reason: 'l\'identifiant a été consommé durablement après acquittement');

      // ④ FILE — le canal a confirmé l'émission, donc l'entrée a été RETIRÉE
      //    de la file (ordre : enfiler → émettre → retirer sur confirmation).
      final List<String> disque = await _fileSurDisque();
      final bool presente = disque.any((String e) {
        final EntreeNotifV2? d = EntreeNotifV2.decoder(e);
        return d != null && d.id == appel.notifId;
      });
      expect(presente, isFalse,
          reason: 'émission confirmée ⇒ l\'entrée ne doit plus attendre dans '
              'la file (le Worker ne doit pas ré-émettre un doublon)');

      // ⑤ REPRISE — ce que le Worker relirait est vide : aucune reprise
      //    parasite. On le vérifie en LISANT par le propriétaire natif.
      final ResultatFileNative relu = await FileNotifsDart.lire();
      expect(relu.ok, isTrue);
      expect(relu.entrees, isEmpty,
          reason: 'après émission confirmée, la file est vide');
      expect(AlertService.instance.nbEcrituresEnAttentePourDiag, 0);

      // ⑥ OUVERTURE — l'identifiant RÉELLEMENT ÉMIS résout le ticket EXACT,
      //    et jamais son voisin (rejeu d'A51 avec l'id de production).
      final CibleDeepLink cible = AlertService.instance.resoudreCibleDeepLink(
        appel.courseKey,
        depuisNotification: true,
        alerte: alerte,
      );
      expect(cible.storageKey, skA,
          reason: '★ l\'ouverture désigne le ticket A, celui de l\'alerte');
      expect(cible.storageKey, isNot(skB),
          reason: '★ jamais le ticket voisin B');
      expect(cible.ouvrirSuivi, isTrue);
      expect(cible.ticketExclusif, isTrue);

      // ignore: avoid_print
      print('[A34/R2] id=${alerte.id} notifId=${appel.notifId} '
          'reservations=${AlertService.instance.nbReservationsPourDiag} '
          'file=${disque.length} cible=${cible.storageKey}');
    });

    test(
        'R2b — la cible a DISPARU du suivi : aucune substitution par le '
        'ticket voisin', () async {
      final DateTime now = DateTime.now();
      final String jour = _fmt(now);
      final String skA = 'R1C1_${jour}_111';
      final String skB = 'R1C1_${jour}_222';

      final Map<String, dynamic> ticketA = _ticketJson(
        storageKey: skA,
        jourProgramme: jour,
        heureDepart: now.add(const Duration(minutes: 10)),
      );
      final Map<String, dynamic> ticketB = _ticketJson(
        storageKey: skB,
        jourProgramme: jour,
        heureDepart: now.add(const Duration(hours: 5)),
      );

      await _resetProcessus(initial: <String, Object>{
        ..._prefsAvecTicket(ticketA),
        'tracked_courses_v1': <String>[
          json.encode(ticketA),
          json.encode(ticketB),
        ],
      });
      final DoubleEmissionNotifs canal = DoubleEmissionNotifs();
      canal.installer();
      await AlertService.init();
      await _attendreQue(
        () => AlertService.instance.alerts.any((AppAlert a) => a.id.endsWith('_imminent')),
        description: 'le producteur `_imminent` a émis son alerte',
      );
      await AlertService.instance.attendreEmissionsEnVolPourTest();

      final AppAlert alerte = AlertService.instance.alerts
          .firstWhere((AppAlert a) => a.id.endsWith('_imminent'));
      final String idReel = alerte.id;

      // ── Le ticket A DISPARAÎT du suivi ; B reste (voisin, même course/jour).
      SharedPreferences.setMockInitialValues(<String, Object>{
        ..._prefsAvecTicket(ticketA),
        'tracked_courses_v1': <String>[json.encode(ticketB)],
      });
      SharedPreferences.resetStatic();
      await AlertService.instance.recharger();

      final CibleDeepLink cible = AlertService.instance.resoudreCibleDeepLink(
        idReel,
        depuisNotification: true,
      );

      expect(cible.storageKey, isNot(skB),
          reason: '★ JAMAIS le ticket voisin quand la cible a disparu');
      expect(cible.storageKey, isNull,
          reason: 'aucune cible : la disparition de A ne se rabat pas sur B');
      // ignore: avoid_print
      print('[A34/R2b] id=$idReel cible=${cible.storageKey} motif=${cible.motif}');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  R3 — DEUX PRODUCTEURS SIMULTANÉS
  // ═════════════════════════════════════════════════════════════════════════
  group('A34/R3 — deux producteurs simultanés', () {
    test('R3 — la chaîne sérialise : aucun chevauchement, aucune perte',
        () async {
      await _resetProcessus();

      // Sonde de suspension : compte combien d'opérations sont SIMULTANÉMENT
      // entre la lecture et l'écriture de la file.
      int enCours = 0;
      int max = 0;
      Future<void> sonde() async {
        enCours++;
        if (enCours > max) max = enCours;
        await Future<void>.delayed(Duration.zero);
        enCours--;
      }

      AlertService.instance.installerSondeSuspensionPourTest(sonde);

      final List<String> entrees = <String>[
        for (int i = 500; i < 505; i++)
          EntreeNotifV2(
            id: i,
            cat: CatNotif.courseImminente,
            titre: 't$i',
            message: 'm$i',
            timestampMs: 7000 + i,
          ).encoder(),
      ];

      await Future.wait<String?>(<Future<String?>>[
        for (final String e in entrees)
          AlertService.instance.enfilerNotifPourTest(e),
      ]);

      expect(max, 1,
          reason: '★ `_chaineFile` garantit qu\'UNE seule opération de file '
              'est en vol côté Dart à un instant donné');

      final List<String> disque = await _fileSurDisque();
      expect(disque.length, 5,
          reason: 'les cinq entrées concurrentes sont toutes arrivées');
      expect(
        disque.map((String e) => EntreeNotifV2.decoder(e)?.id).toSet(),
        <int?>{500, 501, 502, 503, 504},
        reason: 'aucune entrée perdue dans la course',
      );
      // ignore: avoid_print
      print('[A34/R3] chevauchementMax=$max entreesSurDisque=${disque.length}');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  R4 — ENVOI REFUSÉ
  // ═════════════════════════════════════════════════════════════════════════
  group('A34/R4 — envoi refusé par le canal', () {
    test('R4 — refus : l\'entrée RESTE dans la file, l\'identifiant EST '
        'consommé (la notification est portée par la file)', () async {
      await _resetProcessus();

      // Le canal d'émission refuse (réponse `false`).
      final DoubleEmissionNotifs canal = DoubleEmissionNotifs(reponse: false);
      canal.installer();

      const String id = 'R1C1_01012027_999_imminent';
      final bool accepte = await AlertService.instance.emettreAlertePourTest(
        id: id,
        titre: 't',
        message: 'm',
      );
      expect(accepte, isTrue, reason: 'l\'alerte est acceptée par `_addAlert`');

      await AlertService.instance.attendreEmissionsEnVolPourTest();

      // ① Le canal a bien été sollicité, et a refusé.
      expect(canal.bilan.appels.length, 1);
      expect(canal.bilan.refusees, 1);

      // ② L'entrée est DANS la file : rien n'est perdu, le Worker la traitera.
      final List<String> disque = await _fileSurDisque();
      expect(disque.length, 1,
          reason: '★ envoi refusé ⇒ l\'entrée reste dans la file (filet de '
              'sécurité), elle n\'est retirée que sur confirmation');

      // ③ L'identifiant EST consommé — et c'est la RÈGLE, pas un défaut.
      //
      //    ★ MESURÉ CONTRE MON HYPOTHÈSE INITIALE. J'avais écrit
      //      `nbSentIdsPourTest == 0` en croyant que « refus du canal ⇒ non
      //      traité ». La règle de production est autre, et elle est écrite
      //      dans le source (alert_service.dart:2875-2883) :
      //
      //          « Traitée signifie : la notification est soit ÉMISE, soit
      //            PERSISTÉE dans la file (que le Worker traitera). Dans les
      //            deux cas elle ne sera pas perdue, et l'identifiant de
      //            déduplication doit être consommé. »
      //
      //      Le refus du canal laisse l'entrée dans la file : la notification
      //      EST portée. Consommer l'identifiant est donc correct — sinon une
      //      seconde tentative enverrait un DOUBLON pour une notification déjà
      //      en file. L'assertion mesurée est donc 1, et non 0.
      expect(AlertService.instance.nbSentIdsPourTest, 1,
          reason: '★ enfilement réussi ⇒ notification portée ⇒ identifiant '
              'consommé (règle §2, alert_service.dart:2883)');
      expect(AlertService.instance.nbReservationsPourDiag, 0,
          reason: 'la réservation est libérée dans tous les cas');

      // ④ Et la conséquence de cette consommation, mesurée : une seconde
      //    tentative est bien refusée comme doublon — pas de seconde entrée
      //    dans la file pour la même notification.
      final bool seconde = await AlertService.instance.emettreAlertePourTest(
        id: id,
        titre: 't',
        message: 'm',
      );
      expect(seconde, isFalse,
          reason: '★ la consommation empêche un doublon : la file garde UNE '
              'seule entrée');
      await AlertService.instance.attendreEmissionsEnVolPourTest();
      expect((await _fileSurDisque()).length, 1);

      // ignore: avoid_print
      print('[A34/R4] appels=${canal.bilan.appels.length} '
          'refusees=${canal.bilan.refusees} file=${disque.length} '
          'sentIds=${AlertService.instance.nbSentIdsPourTest}');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  R5 — ÉCRITURE NATIVE REFUSÉE
  // ═════════════════════════════════════════════════════════════════════════
  group('A34/R5 — écriture native refusée', () {
    test('R5 — `file_notifs` répond ok:false : aucune confirmation, '
        'identifiant non consommé, nouvelle tentative possible', () async {
      await _resetProcessus();

      // Le propriétaire natif de la file REFUSE, et le canal d'émission aussi
      // (sinon l'émission réussie masquerait le refus d'écriture).
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(canalFileNotifs, (MethodCall call) async {
        return <String, Object>{
          'ok': false,
          'entrees': <String>[],
          'motif': 'refus_simule',
        };
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(canalFileNotifs, null);
      });
      final DoubleEmissionNotifs canal = DoubleEmissionNotifs(reponse: false);
      canal.installer();

      const String id = 'R1C1_01012027_888_imminent';
      await AlertService.instance.emettreAlertePourTest(
        id: id,
        titre: 't',
        message: 'm',
      );
      await AlertService.instance.attendreEmissionsEnVolPourTest();

      expect(AlertService.instance.nbSentIdsPourTest, 0,
          reason: '★ écriture refusée ET émission refusée ⇒ rien ne porte la '
              'notification ⇒ l\'identifiant ne doit PAS être consommé');
      expect(AlertService.instance.nbReservationsPourDiag, 0);

      // Nouvelle tentative ACCEPTÉE : l'identifiant est resté éligible.
      final bool seconde = await AlertService.instance.emettreAlertePourTest(
        id: id,
        titre: 't',
        message: 'm',
      );
      expect(seconde, isTrue,
          reason: '★ règle r21_t8 rejouée par le chemin de production : '
              'après un refus, l\'identifiant est de nouveau éligible');

      await AlertService.instance.attendreEmissionsEnVolPourTest();
      // ignore: avoid_print
      print('[A34/R5] sentIdsApresRefus=0 secondePasse=$seconde');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  R6 — INTERRUPTION AVANT ACQUITTEMENT
  // ═════════════════════════════════════════════════════════════════════════
  group('A34/R6 — interruption avant acquittement', () {
    test(
        'R6 — le canal ne répond pas : l\'entrée est DÉJÀ dans la file '
        '(« enfiler d\'abord »), puis retirée à l\'acquittement', () async {
      await _resetProcessus();

      // Barrière : l'appel au canal reste SUSPENDU.
      final DoubleEmissionNotifs canal = DoubleEmissionNotifs();
      canal.installer();
      canal.bloquer();

      const String id = 'R1C1_01012027_777_imminent';
      await AlertService.instance.emettreAlertePourTest(
        id: id,
        titre: 't',
        message: 'm',
      );
      await canal.attendreEnVol(1);

      // ── À CET INSTANT, la notification est EN VOL, non acquittée.
      //    Ce que l'« interruption du processus » laisserait derrière elle :
      final List<String> disque = await _fileSurDisque();
      expect(disque.length, 1,
          reason: '★ ORDRE VOULU : l\'entrée est enfiletée AVANT l\'émission. '
              'Une mort du processus maintenant laisse la file intacte, donc '
              'le Worker traitera la notification — aucune perte');
      expect(AlertService.instance.nbReservationsPourDiag, 1,
          reason: 'la réservation est POSÉE pendant le vol');
      expect(AlertService.instance.nbSentIdsPourTest, 0,
          reason: 'rien n\'est consommé avant le verdict natif');

      // ── Libération : l'acquittement arrive et l'entrée est retirée.
      canal.liberer();
      await AlertService.instance.attendreEmissionsEnVolPourTest();

      final List<String> apres = await _fileSurDisque();
      expect(apres, isEmpty,
          reason: 'acquittement confirmé ⇒ l\'entrée quitte la file');
      expect(AlertService.instance.nbReservationsPourDiag, 0);
      expect(AlertService.instance.nbSentIdsPourTest, 1);
      // ignore: avoid_print
      print('[A34/R6] filePendantVol=${disque.length} fileApres=${apres.length} '
          'reservationsPendant=${1}');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  R7 — AUCUN DOUBLON
  // ═════════════════════════════════════════════════════════════════════════
  group('A34/R7 — aucun doublon', () {
    test('R7 — deux émissions concurrentes sur le MÊME identifiant : '
        'UNE seule demande au canal', () async {
      await _resetProcessus();

      final DoubleEmissionNotifs canal = DoubleEmissionNotifs();
      canal.installer();

      const String id = 'R1C1_01012027_666_imminent';
      final List<bool> resultats = await Future.wait<bool>(<Future<bool>>[
        AlertService.instance.emettreAlertePourTest(
            id: id, titre: 't', message: 'm'),
        AlertService.instance.emettreAlertePourTest(
            id: id, titre: 't', message: 'm'),
      ]);

      await AlertService.instance.attendreEmissionsEnVolPourTest();

      expect(resultats.where((bool r) => r).length, 1,
          reason: 'la garde est SYNCHRONE : une seule tentative passe');
      expect(canal.bilan.appels.length, 1,
          reason: '★ une seule demande d\'émission atteint le canal natif — '
              'aucun appel « écraseur » (Android masquerait le symptôme, pas '
              'le doublon sonore)');
      // ignore: avoid_print
      print('[A34/R7] tentativesAcceptees=${resultats.where((bool r) => r).length} '
          'appelsCanal=${canal.bilan.appels.length}');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  R8 — ATTENTE AVANT RÉINITIALISATION
  // ═════════════════════════════════════════════════════════════════════════
  group('A34/R8 — l\'attente précède la réinitialisation', () {
    test('R8 — la file et les réservations sont vidées par la PRODUCTION, '
        'pas par une remise à zéro manuelle', () async {
      await _resetProcessus();
      final DoubleEmissionNotifs canal = DoubleEmissionNotifs();
      canal.installer();

      const String id = 'R1C1_01012027_555_imminent';
      await AlertService.instance.emettreAlertePourTest(
          id: id, titre: 't', message: 'm');
      await AlertService.instance.attendreEmissionsEnVolPourTest();

      // L'état est cohérent après drainage — et il l'est SANS que le test ait
      // vidé une seule collection.
      expect(AlertService.instance.etatsEmissionPourDiag['emissionsEnVol'], 0);
      expect(AlertService.instance.etatsEmissionPourDiag['ecrituresEnCours'], 0);
      expect(AlertService.instance.nbReservationsPourDiag, 0);
      expect(canal.enVol, 0);

      // ignore: avoid_print
      print('[A34/R8] diag=${AlertService.instance.etatsEmissionPourDiag}');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  R9 — REPRISE : l'entrée survit à un redémarrage du processus
  // ═════════════════════════════════════════════════════════════════════════
  group('A34/R9 — reprise après redémarrage', () {
    test('R9 — l\'entrée enfilée survit à un processus neuf et reste lisible '
        'par le propriétaire natif', () async {
      await _resetProcessus();

      final String entree = EntreeNotifV2(
        id: 9001,
        cat: CatNotif.courseImminente,
        titre: 'Départ dans 10 min',
        message: 'PRIX A34',
        timestampMs: DateTime.now().millisecondsSinceEpoch,
        src: ProvenanceNotif.courseImminente,
      ).encoder();

      final String? r =
          await AlertService.instance.enfilerNotifPourTest(entree);
      expect(r, isNotNull);

      // ── « Redémarrage » : cache du greffon vidé, magasin CONSERVÉ.
      SharedPreferences.resetStatic();
      final SharedPreferences p2 = await SharedPreferences.getInstance();

      // Le successeur (Worker) lit la clé PHYSIQUE — c'est ce que fait Kotlin.
      final String? brut = p2.getString(kCleLogiqueFileNotifs);
      expect(brut, isNotNull, reason: 'l\'entrée survit au redémarrage');

      final List<String> relu = await _fileSurDisque();
      expect(relu.length, 1);
      final EntreeNotifV2? d = EntreeNotifV2.decoder(relu.first);
      expect(d, isNotNull);
      expect(d!.id, 9001);
      expect(d.src, ProvenanceNotif.courseImminente,
          reason: 'la provenance src survit aussi (A31)');

      // Et le propriétaire natif (via le canal stateful) la rend encore.
      final ResultatFileNative lue = await FileNotifsDart.lire();
      expect(lue.ok, isTrue);
      expect(lue.entrees.length, 1);
      // ignore: avoid_print
      print('[A34/R9] entreeRelue=${d.id} src=${d.src} '
          'entreesNatives=${lue.entrees.length}');
    });
  });
}
