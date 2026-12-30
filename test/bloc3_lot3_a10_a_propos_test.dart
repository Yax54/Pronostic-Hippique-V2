// ══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 3 — A10 · FICHE « À PROPOS »
// ══════════════════════════════════════════════════════════════════════════
//
//  DÉFAUT CORRIGÉ : `profile_profil_tab.dart` portait
//      ProfileSettingItem(label: 'À propos', onTap: () {}),
//  soit un geste de l'utilisateur SANS EFFET.
//
//  ARBITRAGE APPLIQUÉ : la version affichée est la version RÉELLEMENT
//  INSTALLÉE, lue auprès du `PackageManager` Android via le canal
//  `com.racepredictor.predict/permissions` (méthode `versionApplication`).
//    • PAS la constante `_versionApplication` du service de restauration
//      (elle décrit les instantanés, pas l'APK installé) ;
//    • PAS « 9.94.0+184 » écrit en dur ;
//    • AUCUNE dépendance, AUCUN asset ajouté.
//  Si le système ne répond pas : « Version non disponible ».
//
//  CE QUE CE FICHIER MESURE
//    T1 — le geste : taper « À propos » ouvre bien une fiche (avant : rien)
//    T2 — les métadonnées transmises : la version vient du canal, pas du code
//    T3 — deux réponses différentes donnent deux affichages différents
//         (preuve que la valeur n'est pas une constante recopiée)
//    T4 — indisponibilité : erreur de plateforme → « Version non disponible »
//    T5 — indisponibilité : canal absent (`MissingPluginException`)
//    T6 — fermeture : « Fermer » referme la fiche, l'onglet reste affiché
//    T7 — lecture en vol : aucun chiffre affiché avant la réponse
//    T8 — Kotlin : la méthode existe dans le canal permissions, lit
//         `versionName` ET `versionCode`, et n'ajoute aucun canal
//    T9 — service seul : forme inattendue → indisponible, jamais d'exception

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/providers/pmu_provider.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/version_application_service.dart';
import 'package:pronostic_hippique/widgets/profile/profile_profil_tab.dart';

const String kCanalPermissions = 'com.racepredictor.predict/permissions';

// ── Métadonnées absentes de l'affichage de la fiche ────────────────────────
const String kVersionEnDur = '9.94.0+184'; // celle du pubspec : NE DOIT JAMAIS
// apparaître comme résultat d'un canal indisponible.

/// Installe un handler du canal permissions où `versionApplication` répond
/// [reponse]. Les autres méthodes (permissions de notification) répondent
/// `true` — sans quoi l'écran Profil part en vol.
void installerCanal(Object? Function() reponse) {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
    const MethodChannel(kCanalPermissions),
    (MethodCall call) async {
      if (call.method == 'versionApplication') return reponse();
      return true;
    },
  );
  addTearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel(kCanalPermissions), null);
  });
}

/// Monte le profil, comme le fait `v41_a44_abstention_stats_test.dart`.
Future<PmuProvider> monterProfil(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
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
    child: const MaterialApp(
      home: Scaffold(body: _AdaptateurProfil()),
    ),
  ));
  await tester.pump(const Duration(milliseconds: 200));
  await tester.pump(const Duration(milliseconds: 200));
  return provider;
}

class _AdaptateurProfil extends StatelessWidget {
  const _AdaptateurProfil();

  @override
  Widget build(BuildContext context) {
    return ProfileProfilTab(provider: context.watch<PmuProvider>());
  }
}

/// Amène « À propos » dans le viewport puis le tape.
Future<void> taperAPropos(WidgetTester tester) async {
  final cible = find.text('À propos');
  expect(cible, findsWidgets,
      reason: 'TÉMOIN : la ligne « À propos » doit exister dans le Profil');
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
  //  T1 à T6 — LA FICHE PAR LE GESTE RÉEL
  // ══════════════════════════════════════════════════════════════════════

  testWidgets('A10-T1/T2 — le tap ouvre la fiche, la version vient du canal',
      (tester) async {
    installerCanal(
        () => <String, Object>{'versionName': '9.94.0', 'versionCode': 184});
    await monterProfil(tester);

    // AVANT : aucun dialogue.
    expect(find.byType(AlertDialog), findsNothing,
        reason: 'TÉMOIN : rien n\'est ouvert avant le geste');

    await taperAPropos(tester);

    // APRÈS : une fiche, qui porte le nom, la description et la version.
    expect(find.byType(AlertDialog), findsOneWidget,
        reason: 'A10 : « À propos » doit OUVRIR une fiche (avant : onTap vide)');
    expect(find.text('Pronostic Hippique'), findsWidgets);
    expect(find.text('Application IA de pronostics PMU.'), findsOneWidget);
    expect(find.text('Version 9.94.0 (build 184)'), findsOneWidget,
        reason: 'A10-T2 : la version affichée est celle rendue par le canal');

    // La valeur affichée n'est PAS celle du pubspec écrite en dur.
    expect(find.textContaining(kVersionEnDur), findsNothing,
        reason: 'A10 : la version du pubspec ne doit pas être codée en dur');
  });

  testWidgets('A10-T3 — changer la réponse du canal change l\'affichage',
      (tester) async {
    installerCanal(
        () => <String, Object>{'versionName': '12.3.1', 'versionCode': 999});
    await monterProfil(tester);
    await taperAPropos(tester);

    expect(find.text('Version 12.3.1 (build 999)'), findsOneWidget,
        reason: 'la fiche reflète la réponse du canal, quelle qu\'elle soit');
  });

  testWidgets('A10-T4 — erreur de plateforme → « Version non disponible »',
      (tester) async {
    installerCanal(() {
      throw PlatformException(code: 'VERSION_ERROR', message: 'boum');
    });
    await monterProfil(tester);
    await taperAPropos(tester);

    expect(find.text('Version non disponible'), findsOneWidget);
    expect(find.textContaining('9.94'), findsNothing,
        reason: 'aucune valeur de repli chiffrée n\'est fabriquée');
  });

  testWidgets('A10-T5 — canal sans handler → « Version non disponible »',
      (tester) async {
    installerCanal(() {
      throw MissingPluginException('sans handler');
    });
    await monterProfil(tester);
    await taperAPropos(tester);

    expect(find.text('Version non disponible'), findsOneWidget);
  });

  testWidgets('A10-T6 — « Fermer » referme la fiche, l\'onglet demeure',
      (tester) async {
    installerCanal(
        () => <String, Object>{'versionName': '9.94.0', 'versionCode': 184});
    await monterProfil(tester);
    await taperAPropos(tester);
    expect(find.byType(AlertDialog), findsOneWidget);

    await tester.tap(find.text('Fermer'));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing,
        reason: 'A10-T6 : la fiche doit se refermer');
    expect(find.text('À propos'), findsWidgets,
        reason: 'l\'onglet Profil est toujours là après fermeture');
  });

  testWidgets('A10-T7 — pendant la lecture, AUCUN chiffre n\'est affiché',
      (tester) async {
    final completer = Completer<Map<String, Object>>();
    installerCanal(() => throw StateError('remplacé ci-dessous'));
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel(kCanalPermissions),
      (MethodCall call) async {
        if (call.method == 'versionApplication') return completer.future;
        return true;
      },
    );
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
              const MethodChannel(kCanalPermissions), null);
    });

    await monterProfil(tester);
    await taperAPropos(tester);

    expect(find.text('Lecture de la version…'), findsOneWidget,
        reason: 'A10-T7 : tant que le canal n\'a pas répondu, pas de chiffre');
    expect(find.textContaining('Version 9'), findsNothing);
    expect(find.textContaining(kVersionEnDur), findsNothing);

    completer.complete(<String, Object>{
      'versionName': '9.94.0',
      'versionCode': 184,
    });
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Version 9.94.0 (build 184)'), findsOneWidget,
        reason: 'la fiche se complète dès que le canal répond');
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T8 — LE CÔTÉ KOTLIN
  // ══════════════════════════════════════════════════════════════════════
  test('A10-T8 — Kotlin : méthode présente, lit versionName ET versionCode, '
      'aucun canal créé', () {
    final src = _lire(
        'android/app/src/main/kotlin/com/racepredictor/predict/MainActivity.kt');
    final code = _sansCommentaires(src);

    expect(code.contains('"versionApplication" ->'), isTrue,
        reason: 'A10-T8 : la branche Kotlin doit exister');

    // La branche doit lire la source système, pas une constante.
    final i = code.indexOf('"versionApplication" ->');
    final bloc = code.substring(i, (i + 1400).clamp(0, code.length));
    expect(bloc.contains('getPackageInfo'), isTrue,
        reason: 'la source est le PackageManager');
    expect(bloc.contains('versionName'), isTrue);
    expect(bloc.contains('longVersionCode'), isTrue,
        reason: 'A10 : versionCode doit être lu aussi');
    expect(bloc.contains('result.success('), isTrue);

    // Aucun nouveau canal : toujours exactement 4 MethodChannel construits
    // dans MainActivity.kt (deep_link n'apparaît pas dans un MethodChannel
    // construit ici : il est créé ad hoc plus haut).
    final nombreCanaux =
        RegExp(r'MethodChannel\(flutterEngine\.dartExecutor\.binaryMessenger')
            .allMatches(code)
            .length;
    expect(nombreCanaux, 3,
        reason: 'A10 : la méthode est ajoutée au canal permissions EXISTANT');

    // Et aucun `versionName` codé en dur dans le Kotlin.
    expect(code.contains('"9.94'), isFalse,
        reason: 'aucune version en dur côté natif');
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T9 — LE SERVICE SEUL
  // ══════════════════════════════════════════════════════════════════════
  test('A10-T9 — réponses de forme inattendue → indisponible, sans exception',
      () async {
    Future<VersionInstallee> avec(Object? Function() reponse) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel(kCanalPermissions),
        (MethodCall call) async => reponse(),
      );
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
                const MethodChannel(kCanalPermissions), null);
      });
      return VersionApplicationService.instance.lire();
    }

    expect((await avec(() => null)).disponible, isFalse);
    expect((await avec(() => 'oups')).disponible, isFalse);
    expect(
        (await avec(() => <String, Object>{'versionName': '9.94.0'}))
            .disponible,
        isFalse,
        reason: 'versionCode manquant → indisponible');
    expect(
        (await avec(() => <String, Object>{
              'versionName': '',
              'versionCode': 184
            }))
            .disponible,
        isFalse,
        reason: 'versionName vide → indisponible');
    expect(
        (await avec(() => <String, Object>{
              'versionName': '1.2.3',
              'versionCode': 'pas-un-int'
            }))
            .disponible,
        isFalse);

    final ok = await avec(
        () => <String, Object>{'versionName': '1.2.3', 'versionCode': 7});
    expect(ok.disponible, isTrue);
    expect(ok.libelle, 'Version 1.2.3 (build 7)');

    // TÉMOIN de forme : le libellé d'indisponibilité est bien celui attendu.
    expect(const VersionInstallee.indisponible('x').libelle,
        'Version non disponible');
  });
}

// ── Utilitaires ────────────────────────────────────────────────────────────
String _lire(String chemin) => File(chemin).readAsStringSync();

/// Retire les COMMENTAIRES seulement : un commentaire qui CITE la méthode ne
/// doit pas suffire à faire passer le témoin. Les chaînes sont conservées,
/// car ce sont elles qui portent les noms de méthode du canal.
String _sansCommentaires(String src) {
  final sansBlocs = src.replaceAll(RegExp(r'/\*.*?\*/', dotAll: true), '');
  final sansLignes = sansBlocs
      .split('\n')
      .where((l) => !l.trimLeft().startsWith('//'))
      .join('\n');
  return sansLignes;
}
