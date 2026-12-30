// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 3 — A07 : SONS ET VIBRATIONS
// ═══════════════════════════════════════════════════════════════════════════
//
//  DIAGNOSTIC ÉTABLI (rappel, mesuré avant ce lot)
//  ───────────────────────────────────────────────
//  `grep -rn "vibrationsActivees\|sonsActives" android/app/src/main/kotlin/`
//  rend 0 occurrence : aucun code natif ne lit ces deux préférences. Les
//  canaux Android sont créés une seule fois, dans
//  `HippiqueWorker.createNotificationChannels()`, avec `enableVibration`
//  CODÉ EN DUR (true pour CHANNEL_DEPART, false pour les quatre autres).
//  Les interrupteurs « Sons » et « Vibrations » mémorisaient donc une
//  préférence sans commande d'effet : leurs libellés promettaient un effet
//  qui n'existe pas.
//
//  CE QUE CE LOT CORRIGE (et RIEN de plus)
//  ───────────────────────────────────────
//  1. LES LIBELLÉS, aux DEUX sites de `alert_settings_widgets.dart` :
//     titre « Vibrations (préférence enregistrée) » / « Sons (préférence
//     enregistrée) », et un sous-titre qui dit que les canaux Android
//     actuels ne lisent pas cette préférence. La distinction préférence
//     ENREGISTRÉE / effet APPLIQUÉ par Android est donc explicite.
//  2. LE RÉSULTAT D'ÉCRITURE n'est plus jeté : `AlertService.updateConfig`
//     rend le booléen de `_save()` (tout-ou-rien) ; le widget réaligne la
//     RAM sur le disque par `recharger()` et annonce le refus en rouge.
//     Aucune confirmation de succès n'est affichée : l'interrupteur, réaligné
//     sur la configuration relue, en est la seule preuve.
//
//  CE QUE CE LOT NE FAIT PAS (interdits explicites de la consigne)
//  ──────────────────────────────────────────────────────────────
//  • AUCUN canal Android créé, AUCUN canal existant modifié : les cinq
//    `createNotificationChannel` de HippiqueWorker et celui de MainActivity
//    restent tels quels (invariants statiques vérifiés par le témoin A07-9).
//  • AUCUNE prétention d'avoir vérifié une émission sonore ou une vibration
//    RÉELLE : le harnais est un magasin en mémoire, sans appareil. Ce qui
//    est mesuré ici est la PRÉFÉRENCE PERSISTÉE, pas l'effet physique.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/widgets/paris/alert_settings_widgets.dart';

import 'support/double_canal_file_notifs.dart';
import 'support/store_refuseur.dart';

const String kCleConfig = 'alert_config_v2';
const String kCleConfigFlutter = 'flutter.$kCleConfig';

/// Libellés attendus aux DEUX sites (onglet pleine page et feuille).
const String kTitreVibrations = 'Vibrations (préférence enregistrée)';
const String kTitreSons = 'Sons (préférence enregistrée)';

/// Sous-titres du site pleine page : ils doivent dire que la préférence
/// n'ordonne AUCUN effet Android.
const String kSousTitreVibrations =
    'Enregistrée dans l\'application. Les canaux Android '
    'actuels ne lisent pas cette préférence : aucune vibration '
    'n\'est commandée par cet interrupteur.';
const String kSousTitreSons =
    'Enregistrée dans l\'application. Les canaux Android '
    'actuels ne lisent pas cette préférence : aucun son n\'est '
    'commandé par cet interrupteur.';

/// Début du texte du refus d'écriture (SnackBar rouge).
const String kRefusPrefixe = 'Préférence NON enregistrée';

late StoreRefuseur store;

/// Configuration d'alertes sérialisée, telle que la production l'écrit.
String configJson({required bool sons, required bool vibrations}) =>
    json.encode(<String, dynamic>{
      'courseImminente': true,
      'courseCommence': true,
      'courseEnCours': false,
      'resultats': true,
      'rappelMise': true,
      'minutesAvant': 15,
      'vibrations': vibrations,
      'sons': sons,
      'scopeToutes': true,
      'scopeFavoris': false,
      'scopeSuivies': false,
      'activerConseilIA': true,
      'activerCoteChute': true,
      'activerDerniereChance': true,
      'activerRappelQuotidien': false,
      'rappelHeure': 9,
      'rappelMinute': 0,
      'activerProgressionElo': true,
    });

/// (sons, vibrations) EFFECTIVEMENT présents dans le magasin.
({bool sons, bool vibrations}) configPersistee() {
  final Object? brut = store.valeurs[kCleConfigFlutter];
  if (brut == null) {
    return (sons: AlertConfig.defaut.sonsActives,
        vibrations: AlertConfig.defaut.vibrationsActivees);
  }
  final Map<String, dynamic> j =
      json.decode(brut as String) as Map<String, dynamic>;
  return (
    sons: j['sons'] as bool? ?? AlertConfig.defaut.sonsActives,
    vibrations:
        j['vibrations'] as bool? ?? AlertConfig.defaut.vibrationsActivees,
  );
}

/// Installe le magasin avec la combinaison voulue, puis fait relire le service.
///
/// ⚠️ PIÈGE MESURÉ : `_chaineFile` d'`AlertService` retient la ZONE de sa
/// création. Appelée depuis `tester.runAsync`, la chaîne naît dans la zone
/// réelle ; le `_save()` déclenché plus tard par un `tap`, lui, s'exécute dans
/// la zone FakeAsync du témoin — dont la continuation n'est jamais dépilée par
/// la première. Le témoin se bloquait alors jusqu'au timeout. On remet donc la
/// chaîne à neuf APRÈS `preparer`, dans la zone du témoin.
Future<void> preparer({
  required bool sons,
  required bool vibrations,
  Map<String, Object>? extra,
}) async {
  reinitialiserCacheGreffon();
  store = installerStoreRefuseur(initial: <String, Object>{
    kCleConfig: configJson(sons: sons, vibrations: vibrations),
    ...?extra,
  });
  installerDoubleCanalFileNotifs(null, refleterLeStockage: true);
  AlertService.instance.reinitialiserChaineFilePourTest();
  await AlertService.instance.recharger();
}

/// Vide le cache statique du greffon (simule un redémarrage).
void reinitialiserCacheGreffon() => simulerRedemarrage();

/// Le `Switch` portant ce libellé dans son bloc.
Finder switchDuLibelle(WidgetTester tester, String libelle) {
  final Finder bloc = find.ancestor(
    of: find.text(libelle),
    matching: find.byType(Row),
  );
  return find.descendant(of: bloc.first, matching: find.byType(Switch));
}

bool arbreContient(WidgetTester tester, String texte) =>
    find.text(texte).evaluate().isNotEmpty;

Future<void> monterOnglet(WidgetTester tester) async {
  // Fenêtre haute : l'onglet est un long `SingleChildScrollView`, et un `tap`
  // sur un interrupteur hors écran ne l'atteint pas (avertissement mesuré :
  // Offset(741, 2140) hors de Size(800, 600)). On agrandit la surface de
  // test, sans toucher à la production.
  await tester.binding.setSurfaceSize(const Size(900, 4000));
  addTearDown(() => tester.binding.setSurfaceSize(null));

  // ★ La chaîne d'écriture est remise à neuf DANS LA ZONE DU TÉMOIN : celle
  //   composée par `preparer` (sous `runAsync`) appartient à la zone réelle et
  //   ne serait jamais dépilée ici (piège décrit sur `preparer`).
  AlertService.instance.reinitialiserChaineFilePourTest();

  await tester.pumpWidget(MaterialApp(
    home: Scaffold(body: AlertSettingsTab(alertSvc: AlertService.instance)),
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 200));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ── Volet 1 : les quatre combinaisons ────────────────────────────────────
  //
  // Pour chacune : l'interrupteur affiche la préférence, le disque la porte,
  // et le service la relit identique. La préférence persistée est intacte.
  final combinaisons = <({bool sons, bool vibrations, String nom})>[
    (sons: true, vibrations: true, nom: 'Activés / Activées'),
    (sons: true, vibrations: false, nom: 'Activés / Désactivées'),
    (sons: false, vibrations: true, nom: 'Désactivés / Activées'),
    (sons: false, vibrations: false, nom: 'Désactivés / Désactivées'),
  ];

  for (final c in combinaisons) {
    testWidgets('A07-1 « ${c.nom} » : la préférence est affichée, '
        'persistée et relue à l\'identique', (WidgetTester tester) async {
      await tester.runAsync(() => preparer(
            sons: c.sons,
            vibrations: c.vibrations,
          ));
      await monterOnglet(tester);

      // 1. Le service a bien relu la combinaison semée.
      expect(AlertService.instance.config.sonsActives, c.sons,
          reason: 'TÉMOIN : le service relit « sons » depuis le magasin');
      expect(AlertService.instance.config.vibrationsActivees, c.vibrations,
          reason: 'TÉMOIN : le service relit « vibrations » depuis le magasin');

      // 2. Les deux interrupteurs affichent cette combinaison.
      final Switch swSons = tester.widget<Switch>(
          switchDuLibelle(tester, kTitreSons));
      final Switch swVib = tester.widget<Switch>(
          switchDuLibelle(tester, kTitreVibrations));
      expect(swSons.value, c.sons);
      expect(swVib.value, c.vibrations);

      // 3. Le magasin porte la combinaison, inchangée par l'affichage.
      final p = configPersistee();
      expect(p.sons, c.sons);
      expect(p.vibrations, c.vibrations);

      // ignore: avoid_print
      print('[A07-1 ${c.nom}] affiche=(sons=${swSons.value}, '
          'vibrations=${swVib.value}) disque=(sons=${p.sons}, '
          'vibrations=${p.vibrations})');
    });
  }

  // ── Volet 2 : les libellés distinguent préférence / effet Android ────────
  testWidgets('A07-2 — les libellés des deux sites disent « préférence '
      'enregistrée » et nient tout effet Android', (WidgetTester tester) async {
    await tester.runAsync(() => preparer(sons: true, vibrations: true));
    await monterOnglet(tester);

    expect(arbreContient(tester, kTitreVibrations), isTrue,
        reason: 'le titre « Vibrations » porte la mention « préférence »');
    expect(arbreContient(tester, kTitreSons), isTrue,
        reason: 'le titre « Sons » porte la mention « préférence »');
    expect(arbreContient(tester, kSousTitreVibrations), isTrue,
        reason: 'le sous-titre dit qu\'aucune vibration n\'est commandée');
    expect(arbreContient(tester, kSousTitreSons), isTrue,
        reason: 'le sous-titre dit qu\'aucun son n\'est commandé');

    // Les anciens libellés, qui promettaient un effet, ont disparu.
    expect(arbreContient(tester, 'Faire vibrer le téléphone lors des alertes importantes'),
        isFalse,
        reason: '★ DÉFAUT CORRIGÉ : la promesse d\'effet a disparu');
    expect(arbreContient(tester, 'Son de notification pour les alertes critiques'),
        isFalse,
        reason: '★ DÉFAUT CORRIGÉ : la promesse d\'effet a disparu');

    // ignore: avoid_print
    print('[A07-2] titres=(vib=$kTitreVibrations | sons=$kTitreSons) '
        'sousTitres=true promessesRetirees=true');
  });

  // ── Volet 3 : la feuille (site 2) porte la même distinction ──────────────
  testWidgets('A07-3 — la feuille porte le même libellé de préférence',
      (WidgetTester tester) async {
    await tester.runAsync(() => preparer(sons: true, vibrations: true));

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (BuildContext ctx) => TextButton(
            onPressed: () => showModalBottomSheet<void>(
              context: ctx,
              builder: (_) => const AlertSettingsSheet(),
            ),
            child: const Text('ouvrir'),
          ),
        ),
      ),
    ));
    await tester.pump();
    await tester.tap(find.text('ouvrir'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    // La feuille est un `ListView` : ses enfants hors viewport ne sont PAS
    // construits. On fait donc défiler jusqu'au libellé avant de le chercher.
    final Finder cible = find.text(kTitreVibrations);
    await tester.scrollUntilVisible(
      cible,
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pump(const Duration(milliseconds: 100));

    // ignore: avoid_print
    print('[A07-3] feuille : titreVibrations=$kTitreVibrations '
        'présent=${cible.evaluate().isNotEmpty}');

    expect(cible, findsOneWidget,
        reason: 'le site 2 (feuille) porte la mention « préférence »');
  });

  // ── Volet 4 : conservation après rechargement ────────────────────────────
  testWidgets('A07-4 — la combinaison survit à un rechargement du service',
      (WidgetTester tester) async {
    await tester.runAsync(() => preparer(sons: true, vibrations: false));
    await monterOnglet(tester);

    // On bascule le son à Désactivé par l'interrupteur : l'état devient
    // (sons=false, vibrations=false).
    await tester.tap(switchDuLibelle(tester, kTitreSons));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    final p1 = configPersistee();
    expect(p1.sons, isFalse, reason: 'le basculement a été écrit');
    expect(p1.vibrations, isFalse, reason: 'vibrations restée désactivée');

    // REDÉMARRAGE : cache statique vidé, puis relecture.
    await tester.runAsync(() async {
      simulerRedemarrage();
      // La chaîne vit dans la zone du témoin : on la remet à neuf ici, sinon
      // `recharger()` attendrait une continuation d'une autre zone.
      AlertService.instance.reinitialiserChaineFilePourTest();
      await AlertService.instance.recharger();
    });

    final p2 = configPersistee();
    expect(p2.sons, p1.sons, reason: 'sons conservés après rechargement');
    expect(p2.vibrations, p1.vibrations,
        reason: 'vibrations conservées après rechargement');
    expect(AlertService.instance.config.sonsActives, isFalse);
    expect(AlertService.instance.config.vibrationsActivees, isFalse);

    // ignore: avoid_print
    print('[A07-4] avantRechargement=(sons=${p1.sons}, '
        'vibrations=${p1.vibrations}) apresRechargement=(sons=${p2.sons}, '
        'vibrations=${p2.vibrations})');
  });

  // ── Volet 5 : refus d'écriture — aucune confirmation mensongère ──────────
  testWidgets('A07-5 — refus d\'écriture : la préférence n\'est pas écrite, '
      'l\'interrupteur revient en arrière, aucun succès n\'est annoncé',
      (WidgetTester tester) async {
    await tester.runAsync(() => preparer(sons: true, vibrations: true));
    await monterOnglet(tester);

    // Le magasin refuse désormais l'écriture de la configuration.
    store.refuser(<String>[kCleConfig]);

    await tester.tap(switchDuLibelle(tester, kTitreVibrations));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // 1. Rien n'a été écrit : le disque porte encore (true, true).
    final p = configPersistee();
    expect(p.vibrations, isTrue,
        reason: '★ DÉFAUT : le magasin a refusé, la préférence reste « activée »');
    expect(store.contient(kCleConfig), isTrue,
        reason: 'la clé existait déjà et n\'a pas été supprimée');

    // 2. L'interrupteur est REALIGNÉ sur le disque.
    final Switch swVib = tester.widget<Switch>(
        switchDuLibelle(tester, kTitreVibrations));
    expect(swVib.value, isTrue,
        reason: '★ DÉFAUT CORRIGÉ : l\'interrupteur ne ment pas sur '
            'l\'état réellement enregistré');

    // 3. Le refus est ANNONCÉ en rouge ; aucun texte de succès n'est affiché.
    expect(find.textContaining(kRefusPrefixe), findsOneWidget,
        reason: 'le refus est annoncé');
    expect(find.textContaining('enregistrée avec succès'), findsNothing,
        reason: '★ AUCUNE CONFIRMATION MENSONGÈRE');
    expect(find.textContaining('Préférence enregistrée'), findsNothing,
        reason: '★ AUCUNE CONFIRMATION MENSONGÈRE');

    // ignore: avoid_print
    print('[A07-5] disqueVibrations=${p.vibrations} '
        'interrupteurVibrations=${swVib.value} refusAnnonce=true '
        'confirmationMensongere=false');
  });

  testWidgets('A07-6 — refus d\'écriture : la RAM est réalignée sur le disque '
      'par recharger()', (WidgetTester tester) async {
    await tester.runAsync(() => preparer(sons: true, vibrations: true));
    await monterOnglet(tester);

    store.refuser(<String>[kCleConfig]);
    await tester.tap(switchDuLibelle(tester, kTitreSons));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // La RAM du service ne doit PAS porter la valeur refusée.
    expect(AlertService.instance.config.sonsActives, isTrue,
        reason: '★ DÉFAUT CORRIGÉ : la RAM ne diverge pas du disque');
    expect(AlertService.instance.derniereErreurEcriture, isNotNull,
        reason: 'le refus est mémorisé pour diagnostic');

    // ignore: avoid_print
    print('[A07-6] ranSons=${AlertService.instance.config.sonsActives} '
        'disqueSons=${configPersistee().sons} '
        'erreurMemoiree=true');
  });

  testWidgets('A07-7 — écriture acceptée : la préférence est écrite et '
      'l\'interrupteur la montre, sans message de succès',
      (WidgetTester tester) async {
    await tester.runAsync(() => preparer(sons: true, vibrations: true));
    await monterOnglet(tester);

    await tester.tap(switchDuLibelle(tester, kTitreSons));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final p = configPersistee();
    expect(p.sons, isFalse, reason: 'l\'écriture a été acceptée');
    expect(
        tester.widget<Switch>(switchDuLibelle(tester, kTitreSons)).value,
        isFalse);
    expect(find.textContaining(kRefusPrefixe), findsNothing,
        reason: 'aucun refus à annoncer');
    // Aucune confirmation de succès : l'interrupteur en est la seule preuve.
    expect(find.byType(SnackBar), findsNothing,
        reason: 'aucune confirmation de sauvegarde n\'est affichée');

    // ignore: avoid_print
    print('[A07-7] disqueSons=${p.sons} interrupteurSons=false '
        'snackBars=0');
  });

  // ── Volet 6 : invariants natifs — aucun canal créé ni modifié ────────────
  test('A07-9 — invariants natifs : aucune lecture des préférences, '
      'enableVibration codé en dur, canaux inchangés', () async {
    final Directory kotlin = Directory('android/app/src/main/kotlin');
    expect(kotlin.existsSync(), isTrue,
        reason: 'TÉMOIN : les sources natives sont bien présentes');

    final List<File> fichiers = kotlin
        .listSync(recursive: true)
        .whereType<File>()
        .where((File f) => f.path.endsWith('.kt'))
        .toList();

    int lecturesPrefs = 0;
    int canauxWorker = 0;
    int vibrationsVraies = 0;
    int vibrationsFausses = 0;
    int canauxActivity = 0;

    for (final File f in fichiers) {
      final String src = f.readAsStringSync();
      lecturesPrefs += RegExp(r'vibrationsActivees|sonsActives')
          .allMatches(src)
          .length;
      // Les `enableVibration(...)` sont comptés sur TOUTES les sources
      // natives : le canal de MainActivity en porte un aussi.
      vibrationsVraies +=
          RegExp(r'enableVibration\(true\)').allMatches(src).length;
      vibrationsFausses +=
          RegExp(r'enableVibration\(false\)').allMatches(src).length;
      if (f.path.endsWith('HippiqueWorker.kt')) {
        canauxWorker +=
            RegExp(r'mgr\.createNotificationChannel\(').allMatches(src).length;
      }
      if (f.path.endsWith('MainActivity.kt')) {
        canauxActivity +=
            RegExp(r'notifManager\.createNotificationChannel\(')
                .allMatches(src)
                .length;
      }
    }

    // ignore: avoid_print
    print('[A07-9] fichiersKt=${fichiers.length} lecturesPrefs=$lecturesPrefs '
        'canauxWorker=$canauxWorker canauxActivity=$canauxActivity '
        'enableVibrationTrue=$vibrationsVraies '
        'enableVibrationFalse=$vibrationsFausses');

    expect(lecturesPrefs, 0,
        reason: '★ CONSTAT A07 : aucun Kotlin ne lit ces préférences');
    expect(canauxWorker, 5,
        reason: 'les 5 canaux de HippiqueWorker sont inchangés');
    expect(canauxActivity, 1,
        reason: 'le canal de MainActivity est inchangé');
    expect(vibrationsVraies, 2,
        reason: 'enableVibration(true) reste codé en dur (Worker + Activity)');
    expect(vibrationsFausses, 4,
        reason: 'les 4 canaux secondaires restent sans vibration');
  });
}
