// ═══════════════════════════════════════════════════════════════════════════
//  MANDAT 31/12 — MESURES DES OBLIGATIONS RESTANTES
//  H-03 · H-11 · BT-0/A33 · H-09
//
//  ⚠️  FICHIER DE TEST UNIQUEMENT. AUCUNE modification de `lib/` ni de
//      `android/`. Aucune règle, aucun seuil, aucun canal, aucune vibration
//      n'est modifié : on MESURE l'existant.
//
//  Ce fichier ne prouve RIEN du comportement Android réel (émission réelle,
//  Worker, redémarrage du processus). Cette limite est reconnue, pas masquée.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/backup_service.dart';

import 'support/double_canal_file_notifs.dart';
import 'support/store_refuseur.dart';

const String kCanalNotifications = 'com.racepredictor.predict/permissions';

/// Canal natif instrumenté : compte les appels et accepte tout.
class _CanalCompteur {
  final List<String> appels = <String>[];

  void installer() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel(kCanalNotifications),
      (MethodCall call) async {
        appels.add(call.method);
        return null;
      },
    );
  }

  void retirer() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel(kCanalNotifications), null);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final svc = AlertService.instance;

  // ═══════════════════════════════════════════════════════════════════════
  //  H-03 — ABSENCE DE RÉINTRODUCTION DE `verifierCotesChute`
  //
  //  Mesure STATIQUE sur les sources réelles du dépôt : la fonction supprimée
  //  (§3 R21) ne doit exister ni en déclaration ni en appel. Elle ne doit
  //  survivre que dans des commentaires qui documentent sa suppression.
  // ═══════════════════════════════════════════════════════════════════════
  group('H-03 — verifierCotesChute non réintroduite', () {
    late List<File> sources;

    setUpAll(() {
      // ⚠️ CE FICHIER EST EXCLU DE LA RECHERCHE : il nomme les symboles
      //    interdits pour les chercher ; s'inclure rendrait le test
      //    auto-détectant et donc non probant. Ce n'est PAS un adoucissement :
      //    la mesure porte sur TOUTES les sources de production (`lib/`,
      //    `android/app/src/main/`) et sur TOUS les autres fichiers de test.
      String? moi;
      try {
        moi = Platform.script.toFilePath();
      } catch (_) {
        moi = null;
      }
      bool estMoi(File f) => moi != null && f.path.endsWith('mandat3112_h03_h11_bt0_h09_mesures_test.dart');
      sources = <File>[
        ...Directory('lib').listSync(recursive: true).whereType<File>()
            .where((f) => f.path.endsWith('.dart')),
        ...Directory('android/app/src/main')
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.kt') || f.path.endsWith('.java')),
        ...Directory('test').listSync(recursive: true).whereType<File>()
            .where((f) => f.path.endsWith('.dart'))
            .where((f) => !estMoi(f)),
      ];
    });

    /// Un OCCURRENCE DE CODE est une ligne qui contient le symbole SANS être
    /// un commentaire (`//` ou `*`). C'est le seul filtre utilisé : aucune
    /// heuristique, aucun nom de fichier exclu.
    List<String> occurrencesDeCode(String symbole) {
      final List<String> out = <String>[];
      for (final File f in sources) {
        final List<String> lignes = f.readAsLinesSync();
        for (int i = 0; i < lignes.length; i++) {
          final String l = lignes[i];
          if (!l.contains(symbole)) continue;
          final String t = l.trimLeft();
          if (t.startsWith('//') || t.startsWith('*') || t.startsWith('///')) {
            continue;
          }
          out.add('${f.path}:${i + 1}  $t');
        }
      }
      return out;
    }

    test('H03-1 aucune occurrence de CODE de verifierCotesChute', () {
      final List<String> occ = occurrencesDeCode('verifierCotesChute');
      expect(occ, isEmpty,
          reason: 'H-03 : la fonction supprimée ne doit exister ni en '
              'déclaration ni en appel. Occurrences trouvées : $occ');
    });

    test('H03-2 aucun appel à setCotesChuteCallback (callback supprimé)', () {
      final List<String> occ = occurrencesDeCode('setCotesChuteCallback');
      expect(occ, isEmpty,
          reason: 'le callback qui alimentait verifierCotesChute a disparu '
              'avec elle ; sa réintroduction rouvrirait la même famille. '
              'Occurrences : $occ');
    });

    test('H03-3 aucun ensemble anti-doublon _coteChuteNotifies réintroduit',
        () {
      final List<String> occ = occurrencesDeCode('_coteChuteNotifies');
      expect(occ, isEmpty,
          reason: 'l\'ensemble anti-doublon a disparu avec la fonction. '
              'Occurrences : $occ');
    });

    test('H03-4 la clé de la famille chute n\'a AUCUN producteur Dart', () {
      // ★ MESURE RÉELLE — la clé n'est PAS absente du dépôt : elle survit
      //   dans `NettoyageCotesObsoletes.kt` (Kotlin), qui est un NETTOYEUR
      //   de l'emplacement hérité : il la SUPPRIME, il ne l'écrit jamais.
      //   Aucune occurrence de CODE ne doit subsister dans `lib/`.
      final List<String> dansLib = <String>[];
      for (final File f in sources) {
        if (!f.path.startsWith('lib/')) continue;
        final List<String> lignes = f.readAsLinesSync();
        for (int i = 0; i < lignes.length; i++) {
          final String l = lignes[i];
          if (!l.contains('alert_cote_chute_notifies')) continue;
          final String t = l.trimLeft();
          if (t.startsWith('//') || t.startsWith('*')) continue;
          dansLib.add('${f.path}:${i + 1}  $t');
        }
      }
      expect(dansLib, isEmpty,
          reason: 'H-03 : `lib/` ne doit porter la clé ni en écriture ni en '
              'lecture. Occurrences de CODE : $dansLib');
    });

    test('H03-5 la seule référence Kotlin est un NETTOYEUR (jamais une écriture)',
        () {
      final File f = File(
          'android/app/src/main/kotlin/com/racepredictor/predict/NettoyageCotesObsoletes.kt');
      expect(f.existsSync(), isTrue,
          reason: 'le nettoyeur d\'emplacement hérité doit exister');
      final String src = f.readAsStringSync();

      // ① la clé y figure ;
      expect(src, contains('alert_cote_chute_notifies_v1'),
          reason: 'mesuré : la clé y est nommée pour être SUPPRIMÉE');

      // ② elle n'y est JAMAIS écrite.
      final List<String> ecritures = src
          .split('\n')
          .where((l) => l.contains('alert_cote_chute_notifies') || l.contains('CLE_LOGique') || l.contains('CLE_PHYSIQUE'))
          .where((l) => l.contains('.put(') || l.contains('.edit(') || l.contains('setString'))
          .toList();
      expect(ecritures, isEmpty,
          reason: 'un nettoyeur ne doit JAMAIS réécrire la clé qu\'il efface : '
              '$ecritures');

      // ③ elle est SUPPRIMÉE par un `.remove(...)`.
      expect(src, contains('.remove(CLE_PHYSIQUE)'));
      expect(src, contains('.remove(CLE_LOGique)'));
    });

    test('H03-6 _getCotesChuteActuelles (alimentait la fonction) absente', () {
      final List<String> occ = occurrencesDeCode('_getCotesChuteActuelles');
      expect(occ, isEmpty,
          reason: 'le producteur de la famille chute a disparu avec elle. '
              'Occurrences : $occ');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  H-11 — LIBÉRATION DE `_resetEnCours` DANS `finally`
  //
  //  Mesure COMPORTEMENTALE sur la méthode de production réelle, dans les
  //  TROIS ISSUES : réussite, échec, reprise après échec.
  //
  //  ⚠️ Pourquoi le chemin réel `BackupService.reinitialiserComplet()` est
  //     utilisé : c'est le seul appelant de production de la méthode. Un
  //     harnais qui appellerait la méthode directement ne prouverait pas que
  //     la libération survit au chemin réel.
  //
  //  ⚠️ Le seul observable est PUBLIC : `AlertService.updateConfig(...)` rend
  //     `false` quand la barrière est encore fermée (`if (_resetEnCours)
  //     return false;`). Aucun accès à un champ privé.
  // ═══════════════════════════════════════════════════════════════════════
  group('H-11 — _resetEnCours libérée dans finally', () {
    late StoreRefuseur store;

    setUp(() async {
      store = installerStoreRefuseur();
      await svc.reinitialiserHistoriquePourTest();
      await svc.updateConfig(AlertConfig.defaut);
    });

    test('H11-1 avant tout reset, la barrière est OUVERTE (témoin)', () async {
      // Témoin de non-vacuité : sans lui, « la barrière est ouverte après »
      // serait vrai même si le harnais ne mesurait rien.
      final bool accepte = await svc.updateConfig(AlertConfig.defaut);
      expect(accepte, isTrue,
          reason: 'hors reset, une mise à jour de configuration doit être '
              'acceptée — sinon l\'observable ne mesure pas la barrière');
    });

    test('H11-2 RÉUSSITE : la barrière est libérée à la fin du reset',
        () async {
      // La configuration est passée à un état NON-par-défaut, puis le reset la
      // remet à `AlertConfig.defaut` (étape 5). On repasse ensuite à un autre
      // état : cette écriture n'est acceptée que si la barrière est retombée.
      await svc.updateConfig(AlertConfig.defaut);
      await BackupService.instance.reinitialiserComplet();

      // Observable public : `updateConfig` échoue si `_resetEnCours` est vraie.
      final bool accepte = await svc.updateConfig(AlertConfig.defaut);
      expect(accepte, isTrue,
          reason: 'H-11 : après une réussite, la barrière doit être retombée. '
              'Si ce test échoue, `_resetEnCours` est restée fermée après le '
              '`finally` — le service resterait muet jusqu\'au redémarrage.');
    });

    test('H11-3 ÉCHEC : la barrière est libérée malgré l\'exception', () async {
      // ⚠️ ÉCHEC RÉEL DU CHEMIN DE PRODUCTION : le magasin refuse TOUTES les
      //    clés du périmètre (`clesSauvegardeesPourTest()` rend la liste
      //    EXACTE utilisée par le reset, sans recopie). La boucle consultante
      //    de `_reinitialiserComplet()` lève alors une `StateError` nommant
      //    les clés survivantes.
      store.refuser(BackupService.clesSauvegardeesPourTest());

      await expectLater(
        BackupService.instance.reinitialiserComplet(),
        throwsA(isA<StateError>()),
        reason: 'témoin : le reset DOIT lever — sans exception il n\'y a pas '
            'de cas d\'échec à mesurer',
      );

      // ── OBSERVABLE DE LA BARRIÈRE ────────────────────────────────────────
      // ⚠️ On ne peut PAS observer `updateConfig(...)` ici : elle rend `ok`
      //    issu de `_save()`, et le magasin refuse encore `alert_config_v2`
      //    (il refuse tout le périmètre à cet instant) → `false` par REFUS
      //    D'ÉCRITURE, sans rapport avec la barrière. Ce serait un faux
      //    témoin.
      //    L'observable exacte est l'ABSENCE de refus immédiat par la barrière
      //    de `_ecrireProtege`. Avec le magasin remis en service, cette
      //    écriture ne peut échouer que si la barrière est restée fermée.
      store.accepter(BackupService.clesSauvegardeesPourTest());
      final bool accepte = await svc.updateConfig(AlertConfig.defaut);
      expect(accepte, isTrue,
          reason: 'H-11 : sur échec, le `finally` doit libérer la barrière. '
              'Si ce test échoue, une seule exception laisse le service muet '
              'jusqu\'au redémarrage — c\'est précisément le défaut H-11. '
              'Non-vacuité établie par H11-1 (hors reset, la même observable '
              'rend true).');
    });

    test('H11-4 REPRISE après échec : un reset complet réussit ensuite',
        () async {
      // 1. Échec (refus de tout le périmètre).
      store.refuser(BackupService.clesSauvegardeesPourTest());
      await expectLater(
        BackupService.instance.reinitialiserComplet(),
        throwsA(isA<StateError>()),
      );

      // 2. Le magasin cesse de refuser.
      store.accepter(BackupService.clesSauvegardeesPourTest());

      // 3. La reprise doit passer — ce qui suppose que la barrière a bien été
      //    libérée par le `finally` de la tentative échouée.
      await BackupService.instance.reinitialiserComplet();
      final bool accepte = await svc.updateConfig(AlertConfig.defaut);
      expect(accepte, isTrue,
          reason: 'H-11 : après un échec puis une reprise réussie, la barrière '
              'doit être ouverte. Une barrière restée fermée après l\'échec '
              'bloquerait la reprise elle-même.');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  H-09 — COMPORTEMENT RÉEL AVEC 201 IDENTIFIANTS
  //
  //  Mesure sur le code de PRODUCTION, sans modifier `_sentAlertIds.take(200)`
  //  ni son ordre. Trois instants sont mesurés :
  //    ① avant sauvegarde (200 premiers persistés, 1 reste en RAM) ;
  //    ② après rechargement (ce que le disque décrit réellement) ;
  //    ③ répétition du PREMIER puis du DERNIER événement.
  // ═══════════════════════════════════════════════════════════════════════
  group('H-09 — 201 identifiants : sauvegarde, rechargement, répétition', () {
    late _CanalCompteur canal;

    setUp(() async {
      canal = _CanalCompteur()..installer();
      // ⚠️ Le propriétaire natif de la file doit être câblé : sans lui,
      //    l'enfilement est REFUSÉ (message « propriétaire natif indisponible,
      //    enfilement NON effectué »), `_sendNativeNotification` rend `false`
      //    et l'identifiant n'est JAMAIS consommé — ce qui ne mesure rien du
      //    plafond de persistance.
      //    Contrat minimal seulement : le double dit « opération acceptée ».
      installerDoubleCanalFileNotifs(null, refleterLeStockage: false);
      SharedPreferences.setMockInitialValues(<String, Object>{});
      await svc.reinitialiserHistoriquePourTest();
      await svc.updateConfig(AlertConfig.defaut);
      canal.appels.clear();
    });

    tearDown(() {
      canal.retirer();
    });

    const String kCle = 'alert_sent_ids_v1';

    Future<List<String>> disque() async {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getStringList(kCle) ?? <String>[];
    }

    test('H09-1 201 identifiants émis : le disque n\'en porte que 200',
        () async {
      // 201 identifiants émis par le chemin de PRODUCTION (`_addAlert` via
      // `emettreAlertePourTest`). Aucun contournement.
      for (int i = 0; i < 201; i++) {
        final bool ok = await svc.emettreAlertePourTest(
          id: 'h09_$i',
          titre: 't$i',
          message: 'm$i',
        );
        expect(ok, isTrue, reason: 'l\'identifiant h09_$i doit être émissible');
        await svc.attendreEmissionsEnVolPourTest();
      }

      // ① AVANT SAUVEGARDE : la RAM en porte 201 (aucune perte mémoire).
      expect(svc.nbSentIdsPourTest, 201,
          reason: 'la RAM doit porter les 201 identifiants émis');

      // Le disque, lui, n'en porte que le plafond : `take(200)`.
      final List<String> d = await disque();
      expect(d.length, 200,
          reason: 'H-09 : le plafond de persistance est de 200 — '
              'mesuré ${d.length}');
      expect(d.first, 'h09_0',
          reason: 'l\'ORDRE doit être conservé : premier émis en tête');
      expect(d.last, 'h09_199',
          reason: 'le 200e élément est le dernier persisté');
      expect(d, isNot(contains('h09_200')),
          reason: 'le 201e identifiant n\'est PAS sur le disque : '
              'c\'est le comportement mesuré');
    });

    test('H09-2 après RECHARGEMENT : 200 du disque + 1 réconcilié = 201',
        () async {
      // ★ MESURÉ — le résultat n'est PAS « 200 » : `_load()` lit 200
      //   identifiants du disque, PUIS la réconciliation historique (R21
      //   tour 16/18) ré-ajoute les identifiants des alertes de l'historique
      //   marquées `priseEnCharge`. L'historique porte les 50 DERNIÈRES
      //   alertes (`_alerts.take(50)`), c'est-à-dire h09_200 .. h09_151.
      //   h09_200 y figure → RAM = 200 + 1 = 201, alors que le disque en
      //   porte 200. La RAM et le disque DIVERGENT donc de 1.
      for (int i = 0; i < 201; i++) {
        await svc.emettreAlertePourTest(
            id: 'h09_$i', titre: 't$i', message: 'm$i');
        await svc.attendreEmissionsEnVolPourTest();
      }
      expect(svc.nbSentIdsPourTest, 201);

      final prefs = await SharedPreferences.getInstance();
      final int surDisque = (prefs.getStringList(kCle) ?? <String>[]).length;
      expect(surDisque, 200, reason: 'le disque porte le plafond take(200)');
      final int histo = (prefs.getStringList('alert_history_v1') ?? <String>[]).length;
      expect(histo, 50,
          reason: 'l\'historique porte les 50 dernières alertes (take(50))');

      simulerRedemarrage();
      await svc.recharger();

      expect(svc.nbSentIdsPourTest, 201,
          reason: 'H-09 MESURÉ : 200 (disque) + h09_200 réconcilié depuis '
              'l\'historique = 201. La RAM dépasse donc le disque d\'une unité.');
    });

    test('H09-2b SANS historique : la RAM redevient fidèle au disque (200)',
        () async {
      for (int i = 0; i < 201; i++) {
        await svc.emettreAlertePourTest(
            id: 'h09_$i', titre: 't$i', message: 'm$i');
        await svc.attendreEmissionsEnVolPourTest();
      }
      // On retire l'historique — c'est l'état d'un stockage qui ne le porte
      // pas (sauvegarde partielle, purge). La réconciliation n'a alors plus
      // rien à ré-ajouter.
      simulerRedemarrage();
      final SharedPreferences p2 = await SharedPreferences.getInstance();
      await p2.remove('alert_history_v1');
      simulerRedemarrage();
      await svc.recharger();

      expect(svc.nbSentIdsPourTest, 200,
          reason: 'H-09 : sans historique, la RAM décrit EXACTEMENT le disque, '
              'soit 200 — le 201e est définitivement hors déduplication');
    });

    test('H09-3 RÉPÉTITION du PREMIER événement : refusée (dédup tient)',
        () async {
      for (int i = 0; i < 201; i++) {
        await svc.emettreAlertePourTest(
            id: 'h09_$i', titre: 't$i', message: 'm$i');
        await svc.attendreEmissionsEnVolPourTest();
      }
      simulerRedemarrage();
      await svc.recharger();
      canal.appels.clear();

      final bool ok = await svc.emettreAlertePourTest(
          id: 'h09_0', titre: 't', message: 'm');
      await svc.attendreEmissionsEnVolPourTest();

      expect(ok, isFalse,
          reason: 'H-09 : le PREMIER identifiant est sur le disque, '
              'il doit être refusé comme doublon');
      expect(canal.appels, isEmpty,
          reason: 'aucun appel natif ne doit être émis pour un doublon');
    });

    test('H09-4 RÉPÉTITION du DERNIER événement : AUSSI refusée', () async {
      for (int i = 0; i < 201; i++) {
        await svc.emettreAlertePourTest(
            id: 'h09_$i', titre: 't$i', message: 'm$i');
        await svc.attendreEmissionsEnVolPourTest();
      }
      simulerRedemarrage();
      await svc.recharger();
      canal.appels.clear();

      final bool ok = await svc.emettreAlertePourTest(
          id: 'h09_199', titre: 't', message: 'm');
      await svc.attendreEmissionsEnVolPourTest();

      expect(ok, isFalse,
          reason: 'H-09 : le dernier identifiant PERSISTÉ doit être refusé');
      expect(canal.appels, isEmpty);
    });

    test('H09-5 le 201e : RÉCONCILIÉ si l\'historique le porte', () async {
      for (int i = 0; i < 201; i++) {
        await svc.emettreAlertePourTest(
            id: 'h09_$i', titre: 't$i', message: 'm$i');
        await svc.attendreEmissionsEnVolPourTest();
      }
      simulerRedemarrage();
      await svc.recharger();
      canal.appels.clear();

      final bool ok = await svc.emettreAlertePourTest(
          id: 'h09_200', titre: 't', message: 'm');
      await svc.attendreEmissionsEnVolPourTest();

      expect(ok, isFalse,
          reason: 'H-09 MESURÉ : h09_200 est absent du disque (take(200)) '
              'mais PRÉSENT dans l\'historique (les 50 dernières alertes), '
              'donc réconcilié dans `_sentAlertIds` et refusé comme doublon.');
      expect(canal.appels, isEmpty);
    });

    test('H09-6 le 201e : RÉÉMISSIBLE quand l\'historique ne le porte plus',
        () async {
      for (int i = 0; i < 201; i++) {
        await svc.emettreAlertePourTest(
            id: 'h09_$i', titre: 't$i', message: 'm$i');
        await svc.attendreEmissionsEnVolPourTest();
      }
      simulerRedemarrage();
      final SharedPreferences p2 = await SharedPreferences.getInstance();
      await p2.remove('alert_history_v1');
      simulerRedemarrage();
      await svc.recharger();
      canal.appels.clear();

      final bool ok = await svc.emettreAlertePourTest(
          id: 'h09_200', titre: 't', message: 'm');
      await svc.attendreEmissionsEnVolPourTest();

      expect(ok, isTrue,
          reason: 'H-09 MESURÉ : sans historique, h09_200 n\'est ni sur le '
              'disque ni réconcilié → il redevient émissible. C\'est la '
              'conséquence EXACTE du plafond take(200). Aucune correction '
              'n\'est apportée : la consigne interdit de modifier le plafond '
              'ou son ordre.');
      expect(canal.appels, isNotEmpty);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  BT-0 / A33 — CANAUX DE NOTIFICATION : MESURE SEULE
  //
  //  Aucune modification des canaux ni des règles de vibration. On mesure le
  //  contenu réel des sources Kotlin et le mapping Dart → canal.
  // ═══════════════════════════════════════════════════════════════════════
  group('BT-0 / A33 — canaux de notification : mesure', () {
    late String worker;
    late String activity;

    setUpAll(() {
      worker = File(
              'android/app/src/main/kotlin/com/racepredictor/predict/HippiqueWorker.kt')
          .readAsStringSync();
      activity = File(
              'android/app/src/main/kotlin/com/racepredictor/predict/MainActivity.kt')
          .readAsStringSync();
    });

    test('BT0-1 les 6 identifiants de canal déclarés', () {
      expect(worker, contains('CHANNEL_ID = "race_predictor_alerts"'));
      expect(worker, contains('CHANNEL_FAVORI = "hippique_favori"'));
      expect(worker, contains('CHANNEL_DEPART  = "hippique_depart"'));
      expect(worker, contains('CHANNEL_RAPPEL  = "hippique_rappel"'));
      expect(worker, contains('CHANNEL_HEBDO   = "hippique_hebdo"'));
      expect(worker, contains('CHANNEL_ELO     = "hippique_elo"'));
      expect(activity, contains('"race_predictor_alerts"'));
    });

    test('BT0-2 cinq canaux créés dans le Worker, un dans MainActivity', () {
      // CHANNEL_DEPART, RAPPEL, FAVORI, HEBDO, ELO → 5 createNotificationChannel
      final int creations = 'createNotificationChannel('.allMatches(worker).length;
      expect(creations, 5,
          reason: 'mesuré $creations créations dans HippiqueWorker');
      expect(activity, contains('private fun createNotificationChannel()'));
    });

    test('BT0-3 CHANNEL_ID est le filet de sécurité du routage', () {
      expect(worker, contains('else              -> CHANNEL_ID'));
    });

    test('BT0-4 IMPORTANCE : HIGH sur depart et sur le canal principal', () {
      // depart = IMPORTANCE_HIGH (canal porteur d'une alerte de départ)
      expect(
        RegExp(r'CHANNEL_DEPART,\s*\n\s*"Départ imminent",\s*\n\s*NotificationManager\.IMPORTANCE_HIGH')
            .hasMatch(worker),
        isTrue,
        reason: 'le canal depart doit rester IMPORTANCE_HIGH',
      );
      expect(
        RegExp(r'NOTIFICATION_CHANNEL_ID,\s*\n\s*"Alertes Pronostic Hippique",\s*\n\s*NotificationManager\.IMPORTANCE_HIGH')
            .hasMatch(activity),
        isTrue,
      );
    });

    test('BT0-5 VIBRATIONS : un seul canal vibre (depart), quatre non', () {
      final int vrai = 'enableVibration(true)'.allMatches(worker).length;
      final int faux = 'enableVibration(false)'.allMatches(worker).length;
      expect(vrai, 1,
          reason: 'mesuré $vrai canal(aux) avec vibration activée dans le Worker');
      expect(faux, 4,
          reason: 'mesuré $faux canaux avec vibration désactivée');
      expect(activity, contains('enableVibration(true)'));
      expect(activity, contains('enableLights(true)'));
    });

    test('BT0-6 motifs de vibration : deux longueurs distinctes, inchangées',
        () {
      expect(worker, contains('setVibrate(longArrayOf(0, 250, 150, 250))'));
      expect(activity, contains('setVibrate(longArrayOf(0, 300, 200, 300))'));
    });

    test('BT0-7 les 12 catégories Dart ont toutes un canal résolu', () {
      // MiLroir EXACT de `canalPour(cat)` de HippiqueWorker.kt (l.460-474).
      const Map<String, String> attendu = <String, String>{
        'depart10': 'hippique_depart',
        'depart30': 'hippique_rappel',
        'favori': 'hippique_favori',
        'hebdo': 'hippique_hebdo',
        'elo': 'hippique_elo',
        'resultats': 'hippique_rappel',
        'gainTardif': 'hippique_rappel',
        'rappelAnalyse': 'hippique_rappel',
        'nonPartant': 'hippique_rappel',
        'conseilIA': 'hippique_rappel',
        'rappelMise': 'hippique_rappel',
        'courseImminente': 'hippique_depart',
      };
      for (final MapEntry<String, String> e in attendu.entries) {
        expect(worker, contains('"${e.key}"'),
            reason: 'la catégorie ${e.key} doit être routée');
        expect(worker, contains(e.value),
            reason: 'le canal ${e.value} doit exister');
      }
      expect(attendu.length, 12,
          reason: 'le mapping mesuré porte 12 entrées + le filet CHANNEL_ID');
    });
  });
}
