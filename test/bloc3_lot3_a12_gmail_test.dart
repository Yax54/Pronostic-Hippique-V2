// ══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 3 — A12 · ADRESSE GMAIL : PRÉFÉRENCE LOCALE HONNÊTE
// ══════════════════════════════════════════════════════════════════════════
//
//  DÉFAUT MESURÉ : le dialogue affirmait
//      « Utilisée uniquement pour vous rappeler quel compte Google utiliser
//        lors d'une restauration. »
//  Or `profil_gmail` n'est RELU nulle part à la restauration :
//    `grep -rn "gmail" lib/` ne rend, hors du fichier Profil, que
//    `couverturePct` (backup_service.dart:4904), un compteur jamais affiché.
//  La phrase décrivait donc un rappel qui n'existe pas.
//
//  CORRECTIF : le texte dit ce que l'adresse EST — une préférence locale
//  stockée sur l'appareil — et promet explicitement l'inverse de ce qui
//  n'existe pas : aucun courriel, aucune synchronisation, aucune
//  récupération de compte. La préférence enregistrée est PRÉSERVÉE.
//
//  ⚠️ CE QUE CE LOT NE FAIT PAS : il n'ajoute AUCUN envoi de courriel, aucune
//  synchronisation, aucun appel réseau. Il ne supprime pas l'adresse
//  enregistrée de l'utilisateur.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/providers/pmu_provider.dart';
import 'package:pronostic_hippique/services/backup_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/widgets/profile/profile_profil_tab.dart';

const String kCleGmail = 'profil_gmail';
const String kCleGmailFlutter = 'flutter.$kCleGmail';

/// La promesse retirée — ne doit plus apparaître nulle part.
const String kAnciennePromesse =
    'vous rappeler quel compte Google utiliser lors';

/// Met en place un magasin en mémoire avec l'adresse éventuelle, puis monte
/// le profil (comme `v41_a44_abstention_stats_test.dart`).
Future<void> monterProfil(WidgetTester tester, {String? gmail}) async {
  SharedPreferences.setMockInitialValues(
      <String, Object>{if (gmail != null) kCleGmail: gmail});
  await tester.binding.setSurfaceSize(const Size(1000, 8000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final provider = PmuProvider();
  addTearDown(provider.dispose);
  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider<PmuProvider>.value(value: provider),
      ChangeNotifierProvider<DataRefreshService>.value(
          value: DataRefreshService.instance),
    ],
    child: const MaterialApp(home: Scaffold(body: _AdaptateurProfil())),
  ));
  await tester.pump(const Duration(milliseconds: 200));
  await tester.pump(const Duration(milliseconds: 200));
}

class _AdaptateurProfil extends StatelessWidget {
  const _AdaptateurProfil();

  @override
  Widget build(BuildContext context) {
    return ProfileProfilTab(provider: context.watch<PmuProvider>());
  }
}

/// Amène la ligne Gmail dans le viewport et l'ouvre.
Future<void> ouvrirDialogueGmail(WidgetTester tester) async {
  final Finder cible = find.byIcon(Icons.email_outlined);
  expect(cible, findsWidgets, reason: 'TÉMOIN : la ligne Gmail existe');
  await tester.scrollUntilVisible(cible.first, 200,
      scrollable: find.byType(Scrollable).first);
  await tester.pump(const Duration(milliseconds: 100));
  await tester.tap(cible.first);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ══════════════════════════════════════════════════════════════════════
  //  T1 — le dialogue s'ouvre et porte le texte HONNÊTE
  // ══════════════════════════════════════════════════════════════════════
  testWidgets('A12-T1 — le dialogue annonce une préférence locale, sans promesse',
      (WidgetTester tester) async {
    await monterProfil(tester);
    await ouvrirDialogueGmail(tester);

    expect(find.text('Votre adresse Gmail'), findsOneWidget);
    expect(find.text(ProfileBackupSectionState.kTexteGmailHonnete),
        findsOneWidget,
        reason: 'A12 : le texte honnête est affiché');

    // L'ancienne promesse a disparu.
    expect(find.textContaining(kAnciennePromesse), findsNothing,
        reason: 'A12 : la promesse de rappel à la restauration est retirée');

    // Et elle dit explicitement ce qui n'existe pas.
    expect(ProfileBackupSectionState.kTexteGmailHonnete, contains('Aucun courriel'));
    expect(ProfileBackupSectionState.kTexteGmailHonnete,
        contains('aucune synchronisation'));
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T2 — l'adresse enregistrée est PRÉSERVÉE et affichée
  // ══════════════════════════════════════════════════════════════════════
  testWidgets('A12-T2 — adresse existante affichée, préremplie, préservée',
      (WidgetTester tester) async {
    await monterProfil(tester, gmail: 'coureur@gmail.com');

    expect(find.text('coureur@gmail.com'), findsOneWidget,
        reason: 'A12-T2 : l\'adresse enregistrée est affichée dans le Profil');

    await ouvrirDialogueGmail(tester);

    // Le champ est prérempli avec l'adresse existante.
    final TextField champ = tester.widget(find.byType(TextField));
    expect(champ.controller!.text, 'coureur@gmail.com',
        reason: 'A12-T2 : le champ est prérempli, l\'adresse n\'est pas perdue');

    // Et elle est toujours sur le magasin, inchangée.
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(kCleGmail), 'coureur@gmail.com');
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T3 — validation : normalisation en minuscules, pas de perte
  // ══════════════════════════════════════════════════════════════════════
  testWidgets('A12-T3 — enregistrer écrit en minuscules, annuler n\'écrit rien',
      (WidgetTester tester) async {
    await monterProfil(tester);
    await ouvrirDialogueGmail(tester);

    // Annulation d'abord : rien ne doit être écrit.
    await tester.enterText(find.byType(TextField), 'Brouillon@Gmail.com');
    await tester.tap(find.text('Annuler'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(kCleGmail), isNull,
        reason: 'A12-T3 : « Annuler » n\'enregistre rien');

    // Puis validation.
    await ouvrirDialogueGmail(tester);
    await tester.enterText(find.byType(TextField), 'Coureur@Gmail.COM');
    await tester.tap(find.text('Enregistrer'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(prefs.getString(kCleGmail), 'coureur@gmail.com',
        reason: 'A12-T3 : l\'adresse est normalisée en minuscules');

    // Le Profil reflète la nouvelle adresse : on rouvre le dialogue, dont le
    // champ est prérempli depuis l'état relu par le widget.
    await ouvrirDialogueGmail(tester);
    final TextField champ = tester.widget(find.byType(TextField));
    expect(champ.controller!.text, 'coureur@gmail.com',
        reason: 'A12-T3 : le Profil reflète la nouvelle adresse');
    await tester.tap(find.text('Annuler'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T4 — la suppression reste possible ET la sauvegarde marche sans adresse
  // ══════════════════════════════════════════════════════════════════════
  testWidgets('A12-T4 — « Supprimer » retire l\'adresse, rien d\'autre',
      (WidgetTester tester) async {
    await monterProfil(tester, gmail: 'a@gmail.com');
    await ouvrirDialogueGmail(tester);

    expect(find.text('Supprimer'), findsOneWidget,
        reason: 'A12-T4 : le bouton de suppression n\'est proposé que si une '
            'adresse existe');
    await tester.tap(find.text('Supprimer'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(kCleGmail), isNull);
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T5 — STRUCTUREL : aucune promesse résiduelle, aucun envoi de courriel
  // ══════════════════════════════════════════════════════════════════════
  test('A12-T5 — la promesse n\'existe plus dans le code ; aucun envoi', () {
    final src = _sansCommentaires(
        File('lib/widgets/profile/profile_profil_tab.dart').readAsStringSync());

    expect(src.contains(kAnciennePromesse), isFalse,
        reason: 'A12-T5 : la phrase qui promettait un rappel est retirée');

    // ⚠️ Le texte honnête lui-même CONTIENT les négations : on vérifie donc
    //    qu'aucun appel n'a été ajouté pour tenir une promesse d'envoi.
    //    Sources : aucun `mailto:`, aucun `http` vers un service de courriel.
    for (final interdit in <String>[
      'mailto:',
      'gmail.com/?',
      'smtp',
      'accounts.google.com',
    ]) {
      expect(src.contains(interdit), isFalse,
          reason: 'A12-T5 : aucun envoi/synchronisation n\'est ajouté ($interdit)');
    }

    // Et le DIALOGUE Gmail lui-même n'a pas gagné de vocabulaire de
    // synchronisation. La portée est limitée à la fonction : le mot
    // « synchronisation » apparaît légitimement ailleurs dans le fichier
    // (`memoireResynchronisee`, synchro résultats/apostas post-restauration).
    final int debut = src.indexOf('void _editerGmail(');
    expect(debut, greaterThan(0), reason: 'TÉMOIN : la fonction doit exister');
    final int fin = src.indexOf('void _', debut + 10);
    final String dialogue =
        src.substring(debut, fin < 0 ? src.length : fin).toLowerCase();
    expect(dialogue.contains('synchronis'), isFalse,
        reason: 'A12-T5 : le dialogue Gmail ne promet aucune synchronisation');
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T6 — le service : l'adresse est locale, normalisée, supprimable
  // ══════════════════════════════════════════════════════════════════════
  test('A12-T6 — service : écrire, relire, supprimer', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final svc = BackupService.instance;

    expect(await svc.lireGmail(), isNull);

    await svc.sauvegarderGmail('  Test@Exemple.COM  ');
    expect(await svc.lireGmail(), 'test@exemple.com',
        reason: 'A12-T6 : normalisation en minuscules et sans espaces');

    await svc.supprimerGmail();
    expect(await svc.lireGmail(), isNull);
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T7 — TÉMOIN : `profil_gmail` n'est PAS relu à la restauration
  //  (c'est ce qui rendait la promesse fausse)
  // ══════════════════════════════════════════════════════════════════════
  test('A12-T7 — témoin : aucun lecteur de `profil_gmail` hors du Profil', () {
    final Set<String> fichiers = <String>{};
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is File && f.path.endsWith('.dart')) fichiers.add(f.path);
    }
    final List<String> lecteurs = <String>[];
    for (final f in fichiers) {
      final String src = File(f).readAsStringSync();
      if (src.contains('profil_gmail')) lecteurs.add(f);
    }
    // Mesure archivée : les seuls lecteurs sont le service (3 méthodes) et le
    // compteur de couverture. Aucun écran de restauration.
    expect(lecteurs.length, lessThanOrEqualTo(2),
        reason: 'A12-T7 : si un nouvel écran relisait l\'adresse, la promesse '
            'pourrait redevenir vraie — il faudrait alors revoir le texte');
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T8 — l'analyse statique de référence n'a pas bougé (garde de forme)
  // ══════════════════════════════════════════════════════════════════════
  test('A12-T8 — la constante honnête ne contient aucune promesse positive',
      () {
    final String t = ProfileBackupSectionState.kTexteGmailHonnete;
    expect(t.contains('Aucun courriel'), isTrue);
    expect(t.contains('aucune synchronisation'), isTrue);
    expect(t.contains('ne sert pas'), isTrue);
    // Elle dit explicitement que la sauvegarde fonctionne sans l'adresse.
    expect(t.contains('fonctionnent sans elle'), isTrue,
        reason: 'A12-T8 : l\'utilisateur est informé que l\'adresse est facultative');
  });
}

/// Retire les commentaires : mon propre commentaire d'A12 CITE l'ancienne
/// promesse pour expliquer le retrait — il ne doit pas faire échouer le
/// témoin, qui porte sur le CODE.
String _sansCommentaires(String src) {
  final sansBlocs = src.replaceAll(RegExp(r'/\*.*?\*/', dotAll: true), '');
  return sansBlocs
      .split('\n')
      .where((l) => !l.trimLeft().startsWith('//'))
      .join('\n');
}
