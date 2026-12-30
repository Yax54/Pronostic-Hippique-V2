// ══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 3 — A13 · REMISE À ZÉRO DES ALERTES : CONFIRMATION
// ══════════════════════════════════════════════════════════════════════════
//
//  DÉFAUT CORRIGÉ : les DEUX entrées de remise à zéro écrivaient
//  IMMÉDIATEMENT, sans confirmation —
//    • onglet pleine page  : `TextButton.icon('Remettre par défaut')`
//    • feuille glissante   : `TextButton('Réinitialiser')`
//  Un appui involontaire effaçait tous les réglages d'alertes.
//
//  CORRECTIF : une confirmation COMMUNE (`demanderConfirmationResetAlertes`)
//  qui ANNONCE LE PÉRIMÈTRE EXACT. L'écriture reste celle validée en A07 :
//  `updateConfig` → booléen (tout-ou-rien), `rechargerDepuisLeDisque()` en cas
//  de refus, `StoreRefuseur` comme magasin. AUCUN mécanisme reconstruit.
//
//  CE QUE CE FICHIER MESURE
//    T1 — l'onglet ouvre la confirmation au lieu d'écrire (avant : écriture
//         immédiate, aucun dialogue)
//    T2 — « Annuler » : RIEN n'est modifié, ni disque ni RAM
//    T3 — le retour Android (pop) laisse l'état intact
//    T4 — la validation écrit UNE fois, puis la relecture rend les défauts
//    T5 — la feuille ouvre la MÊME confirmation (site 2 raccordé)
//    T6 — la feuille : « Annuler » ne modifie rien
//    T7 — refus d'écriture : disque intact, RAM réalignée, erreur annoncée
//    T8 — le texte annonce le périmètre ET dit ce qui n'est PAS touché
//    T9 — « Recommencer » sur un état déjà par défaut : l'écriture aboutit
//    T10 — témoin : le magasin enregistre bien les écritures acceptées

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/widgets/paris/alert_settings_widgets.dart';

import 'support/double_canal_file_notifs.dart';
import 'support/store_refuseur.dart';

const String kCleConfig = 'alert_config_v2';
const String kCleConfigFlutter = 'flutter.$kCleConfig';

late StoreRefuseur store;

/// Configuration NON conforme aux défauts : tout coché, portée « favoris »,
/// délai 30 min, rappel quotidien à 06:45, Sons/Vibrations désactivés.
/// Si la remise à zéro écrit vraiment, cette configuration laisse place à
/// `AlertConfig.defaut` : la comparaison est donc discriminante.
String configNonDefaut() => json.encode(<String, dynamic>{
      'courseImminente': false,
      'courseCommence': false,
      'courseEnCours': true,
      'resultats': false,
      'rappelMise': false,
      'minutesAvant': 30,
      'vibrations': false,
      'sons': false,
      'scopeToutes': false,
      'scopeFavoris': true,
      'scopeSuivies': false,
      'activerConseilIA': false,
      'activerCoteChute': false,
      'activerDerniereChance': false,
      'activerRappelQuotidien': true,
      'rappelHeure': 6,
      'rappelMinute': 45,
      'activerProgressionElo': false,
    });

/// Configuration EFFECTIVEMENT présente sur le magasin (jamais le cache).
Map<String, dynamic> configDisque() {
  final Object? brut = store.valeurs[kCleConfigFlutter];
  if (brut == null) return <String, dynamic>{};
  return json.decode(brut as String) as Map<String, dynamic>;
}

bool estEgaleAuxDefauts(Map<String, dynamic> j) {
  final Map<String, dynamic> d = AlertConfig.defaut.toJson();
  if (j.length != d.length) return false;
  for (final e in d.entries) {
    if (j[e.key] != e.value) return false;
  }
  return true;
}

/// Nombre d'écritures RÉELLEMENT acceptées (le magasin les trace).
int ecrituresAcceptees() => store.ecrituresAcceptees;

Future<void> preparer({bool refuser = false}) async {
  simulerRedemarrage();
  store = installerStoreRefuseur(initial: <String, Object>{
    kCleConfig: configNonDefaut(),
  });
  if (refuser) store.refuser(<String>[kCleConfig]);
  installerDoubleCanalFileNotifs(null, refleterLeStockage: true);
  AlertService.instance.reinitialiserChaineFilePourTest();
  await AlertService.instance.recharger();
}

Future<void> monterOnglet(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(900, 4000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  AlertService.instance.reinitialiserChaineFilePourTest();
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(body: AlertSettingsTab(alertSvc: AlertService.instance)),
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 200));
}

Future<void> monterFeuille(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(900, 4000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  AlertService.instance.reinitialiserChaineFilePourTest();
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
}

/// Amène le bouton de remise à zéro dans le viewport et le tape.
Future<void> taperRemiseAZero(WidgetTester tester, String libelle) async {
  final Finder cible = find.text(libelle);
  await tester.scrollUntilVisible(cible, 200,
      scrollable: find.byType(Scrollable).first);
  await tester.pump(const Duration(milliseconds: 100));
  await tester.tap(cible);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ══════════════════════════════════════════════════════════════════════
  //  T1 à T4 — L'ONGLET PLEINE PAGE
  // ══════════════════════════════════════════════════════════════════════

  testWidgets('A13-T1 — taper « Remettre par défaut » OUVRE une confirmation',
      (WidgetTester tester) async {
    await tester.runAsync(() => preparer());
    await monterOnglet(tester);

    // AVANT : pas de dialogue, et le disque porte la config non-défaut.
    expect(find.byType(AlertDialog), findsNothing);
    expect(estEgaleAuxDefauts(configDisque()), isFalse,
        reason: 'TÉMOIN : la configuration de départ n\'est pas celle par défaut');

    await taperRemiseAZero(tester, 'Remettre par défaut');

    expect(find.text(kTitreConfirmationResetAlertes), findsOneWidget,
        reason: 'A13 : l\'écriture immédiate est remplacée par une confirmation');
    expect(find.byType(AlertDialog), findsOneWidget);

    // Et surtout : RIEN n'a encore été écrit.
    expect(estEgaleAuxDefauts(configDisque()), isFalse,
        reason: 'aucune écriture tant que l\'utilisateur n\'a pas validé');
  });

  testWidgets('A13-T2 — « Annuler » : le disque ET la RAM restent intacts',
      (WidgetTester tester) async {
    await tester.runAsync(() => preparer());
    await monterOnglet(tester);
    final int avant = ecrituresAcceptees();

    await taperRemiseAZero(tester, 'Remettre par défaut');
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(estEgaleAuxDefauts(configDisque()), isFalse,
        reason: 'A13-T2 : « Annuler » ne doit RIEN écrire');
    expect(ecrituresAcceptees(), avant,
        reason: 'A13-T2 : aucune écriture acceptée sur le magasin');

    // La RAM est restée sur la configuration non-défaut.
    expect(AlertService.instance.config.rappelHeure, 6);
    expect(AlertService.instance.config.minutesAvantDepart, 30);
  });

  testWidgets('A13-T3 — retour Android (pop du dialogue) : état intact',
      (WidgetTester tester) async {
    await tester.runAsync(() => preparer());
    await monterOnglet(tester);
    final int avant = ecrituresAcceptees();

    await taperRemiseAZero(tester, 'Remettre par défaut');
    expect(find.byType(AlertDialog), findsOneWidget);

    // Simule la touche retour : le dialogue se ferme avec `null`.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(estEgaleAuxDefauts(configDisque()), isFalse,
        reason: 'A13-T3 : une sortie sans validation n\'écrit rien');
    expect(ecrituresAcceptees(), avant);
    expect(AlertService.instance.config.rappelHeure, 6);
  });

  testWidgets('A13-T4 — validation : UNE écriture, puis relecture des défauts',
      (WidgetTester tester) async {
    await tester.runAsync(() => preparer());
    await monterOnglet(tester);

    await taperRemiseAZero(tester, 'Remettre par défaut');
    // Le bouton de validation est celui du DIALOGUE (le dernier dans l'arbre).
    await tester.tap(find.text('Remettre par défaut').last);
    // ⚠️ PAS de `pumpAndSettle` : le SnackBar de confirmation programme une
    //    minuterie de 4 s, et `pumpAndSettle` la ferait tourner jusqu'au bout
    //    en avançant l'horloge du témoin — mesuré comme un blocage. Trois
    //    `pump` bornés suffisent à laisser le dialogue se refermer.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byType(AlertDialog), findsNothing,
        reason: 'le dialogue se ferme après validation');
    expect(estEgaleAuxDefauts(configDisque()), isTrue,
        reason: 'A13-T4 : le disque porte désormais les valeurs par défaut');

    // Relecture d'une INSTANCE NEUVE depuis le magasin : la remise à zéro est
    // persistée. On relit par `SharedPreferences` directement, sans repasser
    // par les minuteurs du service (hors zone FakeAsync).
    simulerRedemarrage();
    final prefs = await tester.runAsync(() => SharedPreferences.getInstance());
    final String? brut = prefs!.getString(kCleConfig);
    expect(brut, isNotNull, reason: 'A13-T4 : la clé est toujours présente');
    expect(estEgaleAuxDefauts(json.decode(brut!) as Map<String, dynamic>), isTrue,
        reason: 'A13-T4 : la remise à zéro survit à un redémarrage');
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T5 à T6 — LA FEUILLE GLISSANTE (SITE 2)
  // ══════════════════════════════════════════════════════════════════════

  testWidgets('A13-T5 — la feuille ouvre la MÊME confirmation',
      (WidgetTester tester) async {
    await tester.runAsync(() => preparer());
    await monterFeuille(tester);

    expect(find.text('Réinitialiser'), findsOneWidget,
        reason: 'TÉMOIN : le bouton du site 2 existe');
    await tester.tap(find.text('Réinitialiser'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text(kTitreConfirmationResetAlertes), findsOneWidget,
        reason: 'A13-T5 : le site 2 est raccordé à la confirmation commune');
    expect(estEgaleAuxDefauts(configDisque()), isFalse,
        reason: 'aucune écriture avant validation, site 2 inclus');
  });

  testWidgets('A13-T6 — feuille : « Annuler » ne modifie rien',
      (WidgetTester tester) async {
    await tester.runAsync(() => preparer());
    await monterFeuille(tester);
    final int avant = ecrituresAcceptees();

    await tester.tap(find.text('Réinitialiser'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();

    expect(estEgaleAuxDefauts(configDisque()), isFalse);
    expect(ecrituresAcceptees(), avant);
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T7 — REFUS D'ÉCRITURE (mécanisme A07 réutilisé, non reconstruit)
  // ══════════════════════════════════════════════════════════════════════
  testWidgets('A13-T7 — refus : disque intact, RAM réalignée, erreur annoncée',
      (WidgetTester tester) async {
    await tester.runAsync(() => preparer(refuser: true));
    await monterOnglet(tester);

    await taperRemiseAZero(tester, 'Remettre par défaut');
    await tester.tap(find.text('Remettre par défaut').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    // Le refus est ANNONCÉ (SnackBar rouge du mécanisme A07).
    expect(find.textContaining('Réinitialisation NON enregistrée'), findsOneWidget,
        reason: 'A13-T7 : un refus ne doit jamais passer pour un succès');
    expect(find.textContaining('Paramètres réinitialisés'), findsNothing);

    // Le disque n'a rien pris : la configuration non-défaut demeure.
    expect(estEgaleAuxDefauts(configDisque()), isFalse,
        reason: 'A13-T7 : le magasin a refusé, le disque est intact');

    // La RAM est réalignée sur le disque (mécanisme A07).
    expect(AlertService.instance.config.rappelHeure, 6,
        reason: 'A13-T7 : la RAM ne porte pas la valeur refusée');
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T8 — LE PÉRIMÈTRE EST ANNONCÉ
  // ══════════════════════════════════════════════════════════════════════
  test('A13-T8 — le texte annonce le périmètre et ce qui n\'est PAS touché',
      () {
    expect(kPerimetreResetAlertes.contains('remis à zéro'), isTrue);
    expect(kPerimetreResetAlertes.contains('NON modifié'.toLowerCase()) ||
        kPerimetreResetAlertes.contains('PAS modifié'), isTrue,
        reason: 'A13-T8 : le hors-périmètre est nommé');
    // Les deux familles citées doivent l'être explicitement.
    for (final mot in <String>['pronostics', 'paris', 'sauvegardes']) {
      expect(kPerimetreResetAlertes.toLowerCase().contains(mot), isTrue,
          reason: 'A13-T8 : « $mot » doit figurer dans le hors-périmètre');
    }
    // Le titre pose une QUESTION : c'est une confirmation, pas un constat.
    expect(kTitreConfirmationResetAlertes.endsWith('?'), isTrue);
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T9 — validation sur un état DÉJÀ par défaut : l'écriture aboutit
  // ══════════════════════════════════════════════════════════════════════
  testWidgets('A13-T9 — déjà par défaut : la validation écrit toujours',
      (WidgetTester tester) async {
    simulerRedemarrage();
    store = installerStoreRefuseur(initial: <String, Object>{
      kCleConfig: json.encode(AlertConfig.defaut.toJson()),
    });
    installerDoubleCanalFileNotifs(null, refleterLeStockage: true);
    await tester.runAsync(() async {
      AlertService.instance.reinitialiserChaineFilePourTest();
      await AlertService.instance.recharger();
    });
    await monterOnglet(tester);

    await taperRemiseAZero(tester, 'Remettre par défaut');
    expect(find.text(kTitreConfirmationResetAlertes), findsOneWidget,
        reason: 'T9 : la confirmation est posée même si l\'état est déjà par défaut');
    await tester.tap(find.text('Remettre par défaut').last);
    await tester.pumpAndSettle();

    expect(find.textContaining('Paramètres réinitialisés'), findsOneWidget,
        reason: 'T9 : une écriture acceptée s\'annonce en vert');
    expect(estEgaleAuxDefauts(configDisque()), isTrue);
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T10 — TÉMOIN du magasin : il TRACE réellement les écritures
  // ══════════════════════════════════════════════════════════════════════
  test('A13-T10 — témoin : le magasin trace les écritures acceptées', () async {
    simulerRedemarrage();
    store = installerStoreRefuseur();
    final int avant = ecrituresAcceptees();
    expect(avant, 0, reason: 'TÉMOIN : magasin neuf, aucune écriture');

    store.refuser(<String>[kCleConfig]);
    await store.setValue('String', kCleConfigFlutter, 'x');
    expect(ecrituresAcceptees(), 0,
        reason: 'TÉMOIN : une écriture REFUSÉE n\'est pas comptée');

    store.accepter(<String>[kCleConfig]);
    await store.setValue('String', kCleConfigFlutter, 'x');
    expect(ecrituresAcceptees(), 1,
        reason: 'TÉMOIN : une écriture ACCEPTÉE est comptée — donc T2/T3/T6 '
            'mesurent bien l\'absence d\'écriture');
  });
}
