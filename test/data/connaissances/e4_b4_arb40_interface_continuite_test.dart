// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 1 — ★ ARB-40 §4/§5 (tour 7)
//  BLOCAGE À CHAUD DE L'INTERFACE, CONTINUITÉ APRÈS REDÉMARRAGE, LIBÉRATION
//
//  POURQUOI CE FICHIER EST SÉPARÉ DE
//  `e4_b4_arb40_suspension_effective_test.dart`
//
//    Les groupes K/L/M de ce fichier-là prouvent que les PRODUCTEURS sont
//    refusés. Ils ne prouvent pas que l'UTILISATEUR ne peut plus se servir de
//    l'écran normal, ni que la protection survit à un REDÉMARRAGE, ni que la
//    libération se voit. Ces trois preuves exigent de monter des widgets.
//
//    ⚠️ MESURÉ : les ajouter au fichier existant faisait échouer le compilateur
//       Dart (« The Dart compiler exited unexpectedly ») après 6 min 36 s — le
//       fichier, qui importe déjà le dépôt SQLite, le restaurateur et les
//       services, franchissait une limite de ressources de compilation en y
//       ajoutant l'arbre Material. La séparation n'est donc pas une commodité :
//       c'est la condition pour que la preuve soit exécutable.
//
//  ⚠️ CE QUE CE FICHIER NE PROUVE TOUJOURS PAS : le comportement sur un
//     APPAREIL ANDROID RÉEL. Ici, `flutter_test` monte les widgets dans un
//     moteur de test et `sqflite_common_ffi` fournit le dépôt. Les vérifications
//     sur appareil réel restent obligatoires à l'étape de validation prévue et
//     ne sont PAS revendiquées par ce fichier.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_sauvegarde/restaurateur.dart'
    show Restaurateur;
import 'package:pronostic_hippique/screens/ecran_recuperation.dart';
import 'package:pronostic_hippique/services/amorcage_restauration.dart';
import 'package:pronostic_hippique/services/backup_service.dart';
import 'package:pronostic_hippique/services/coordination_restauration.dart';

class _FakePathProvider extends PathProviderPlatform {
  _FakePathProvider(this.tmpPath);
  final String tmpPath;

  @override
  Future<String?> getTemporaryPath() async => tmpPath;
}

CoordinationRestauration get _coord => CoordinationRestauration.instance;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory racine;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    SharedPreferencesStorePlatform.instance = _StoreEnMemoire();
    BackupService.reinitialiserNomsPourTest();
    _coord.reinitialiserPourTest();

    racine = await Directory.systemTemp.createTemp('arb40_ihm_');
    PathProviderPlatform.instance = _FakePathProvider(racine.path);
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    final ok = await PontElo.instance.ouvrir(racineForcee: racine.path);
    expect(ok, isTrue, reason: 'le dépôt doit s\'ouvrir');
  });

  tearDown(() async {
    _coord.reinitialiserPourTest();
    SharedPreferencesStorePlatform.instance = _StoreEnMemoire();
    await PontElo.instance.fermer();
    if (await racine.exists()) await racine.delete(recursive: true);
  });

  /// Monte l'interface telle que `main.dart` la construit : le MÊME
  /// `ValueListenableBuilder`, sur le MÊME `ValueNotifier`, vers le même
  /// `EcranRecuperation`, avec un contenu normal reconnaissable.
  ///
  /// ⚠️ ON N'APPELLE PAS `MyApp` : il construirait dix écrans, des services
  ///    réseau et des planificateurs, hors du périmètre de la protection
  ///    testée. Ce qui doit être prouvé ici est la SEULE propriété demandée :
  ///    la valeur du signal décide de l'affichage de l'interface normale.
  Widget interfaceCommeMain() {
    return MaterialApp(
      home: ValueListenableBuilder<bool>(
        valueListenable: _coord.suspensionDurable,
        builder: (context, suspendu, _) {
          if (suspendu) {
            return EcranRecuperation(
              verdictInitial: const VerdictAmorcage(
                etat: EtatAmorcage.bloque,
                motif: 'suspension_durable_a_chaud',
              ),
              construireApplicationNormale: (_) =>
                  const Scaffold(body: Center(child: Text('CONTENU_NORMAL'))),
            );
          }
          return const Scaffold(body: Center(child: Text('CONTENU_NORMAL')));
        },
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════
  //  (d) — BLOCAGE À CHAUD DE L'INTERFACE NORMALE
  // ═══════════════════════════════════════════════════════════════════════
  group('P — interface et continuité de la protection', () {
    testWidgets(
        'P1 — (d) BLOCAGE À CHAUD : dès que la chaîne pose la suspension, '
        'l\'interface normale DISPARAÎT au profit de la récupération',
        (tester) async {
      // 1. Aucune suspension : le contenu normal est affiché.
      await tester.pumpWidget(interfaceCommeMain());
      expect(find.text('CONTENU_NORMAL'), findsOneWidget,
          reason: 'au départ, l\'application normale est affichée');
      expect(find.text('Vérification nécessaire'), findsNothing);

      // 2. La suspension est posée par la VRAIE chaîne : stockage illisible,
      //    donc resynchronisation (et retour arrière) impossibles.
      //    ⚠️ L'EXPORT SE FAIT AVANT de casser le stockage : un export sur un
      //    store qui lève ne produirait aucun contenu, et le test échouerait
      //    sur une erreur de mon montage, pas sur le comportement testé.
      final export = await BackupService.instance.exporterDonneesStructurees();
      expect(export.succes, isTrue, reason: export.erreur ?? '');
      final contenu = File(export.filePath!).readAsStringSync();
      SharedPreferencesStorePlatform.instance = _StoreQuiEchoue();

      final res = await BackupService.instance.restaurerDepuisContenu(contenu);
      expect(res.succes, isFalse,
          reason: 'un stockage entièrement illisible ne peut pas restaurer');
      expect(_coord.suspenduDurablement, isTrue,
          reason: 'prérequis : la chaîne a réellement posé la suspension');

      // 3. ★ LE BLOCAGE À CHAUD, SANS AUCUNE ACTION DE L'UTILISATEUR.
      //    Aucun redémarrage, aucune navigation, aucun clic : le seul
      //    changement de valeur du signal doit substituer l'écran.
      await tester.pump();

      expect(find.text('CONTENU_NORMAL'), findsNothing,
          reason: '★ (d) l\'interface NORMALE doit être RETIRÉE : une '
              'suspension qui laisse lire des données dont l\'intégrité n\'est '
              'pas garantie n\'est pas une suspension');
      expect(find.text('Vérification nécessaire'), findsOneWidget,
          reason: '★ (d) l\'écran de récupération doit être affiché à la place');
      expect(find.text('Relancer la vérification'), findsOneWidget,
          reason: 'une nouvelle tentative est proposée, sans aucun bouton de '
              'contournement');
    });

    // ═════════════════════════════════════════════════════════════════════
    //  (f) — LIBÉRATION APRÈS RÉCUPÉRATION AUTORISÉE, ET SEULEMENT ALORS
    // ═════════════════════════════════════════════════════════════════════
    testWidgets(
        'P2 — (f) la levée se VOIT : après récupération autorisée à cohérence '
        'démontrée, l\'interface normale revient', (tester) async {
      // Suspension réelle par la chaîne, interface montée.
      // ⚠️ L'EXPORT SE FAIT AVANT de casser le stockage (voir P1).
      final export = await BackupService.instance.exporterDonneesStructurees();
      expect(export.succes, isTrue, reason: export.erreur ?? '');
      final contenu = File(export.filePath!).readAsStringSync();
      SharedPreferencesStorePlatform.instance = _StoreQuiEchoue();
      await BackupService.instance.restaurerDepuisContenu(contenu);
      expect(_coord.suspenduDurablement, isTrue);

      await tester.pumpWidget(interfaceCommeMain());
      await tester.pump();
      expect(find.text('Vérification nécessaire'), findsOneWidget);
      expect(find.text('CONTENU_NORMAL'), findsNothing);

      // Stockage rétabli.
      SharedPreferencesStorePlatform.instance = _StoreEnMemoire();
      SharedPreferences.setMockInitialValues(<String, Object>{});

      // ★ La levée passe par le SEUL chemin autorisé : l'amorçage, qui exige
      //   la cohérence persistante ET la mémoire confirmée.
      final verdict =
          await AmorcageRestauration(racineForcee: racine.path).executer();
      expect(verdict.autoriseFonctionnementNormal, isTrue,
          reason: verdict.motif);
      expect(_coord.suspenduDurablement, isFalse,
          reason: '★ la suspension a été levée par le responsable autorisé');

      // ★ (f) ET CELA SE VOIT : le signal a changé, l'écran a suivi.
      await tester.pump();
      expect(find.text('CONTENU_NORMAL'), findsOneWidget,
          reason: '★ (f) après récupération autorisée, l\'interface normale '
              'doit revenir — sinon l\'application resterait bloquée à vie, ce '
              'qu\'ARB-40 §5 interdit');
      expect(find.text('Vérification nécessaire'), findsNothing);
    });

    testWidgets(
        'P3 — (f) contre-épreuve DISCRIMINANTE : sans mémoire confirmée, la '
        'suspension n\'est PAS levée et le blocage persiste', (tester) async {
      // ⚠️ SANS CE TEST, P2 POURRAIT PASSER SUR UNE LEVÉE INCONDITIONNELLE.
      final export = await BackupService.instance.exporterDonneesStructurees();
      final contenu = File(export.filePath!).readAsStringSync();
      await BackupService.instance.restaurerDepuisContenu(contenu);

      // Redémarrage : la mémoire est vierge, seul le marqueur persiste.
      _coord.reinitialiserPourTest();
      await tester.pumpWidget(interfaceCommeMain());
      await tester.pump();

      // La persistance est saine, mais la mémoire ne peut pas être confirmée.
      final verdict = await AmorcageRestauration(
        racineForcee: racine.path,
        resynchroniseur: () async => false,
      ).executer();

      expect(verdict.autoriseFonctionnementNormal, isTrue,
          reason: 'le verdict PERSISTANT est sain : ${verdict.motif}');
      expect(_coord.suspenduDurablement, isTrue,
          reason: '★ (f) aucune levée sans mémoire confirmée (ARB-40 §4) : la '
              'validation définitive ne doit pas précéder la cohérence exigée');
      expect(_coord.demanderAutorisationEcriture(), isFalse,
          reason: '★ les producteurs restent refusés');
    });

    // ═════════════════════════════════════════════════════════════════════
    //  (e) — CONTINUITÉ DE LA PROTECTION APRÈS REDÉMARRAGE
    // ═════════════════════════════════════════════════════════════════════
    testWidgets(
        'P4 — (e) CONTINUITÉ APRÈS REDÉMARRAGE : la suspension survit à la '
        'perte de la mémoire, avec le motif de la validation différée',
        (tester) async {
      // 1. Une restauration .ptg RÉELLE laisse le marqueur de validation
      //    différée, que l'on n'acquitte pas (mémoire non confirmée).
      final export = await BackupService.instance.exporterDonneesStructurees();
      expect(export.succes, isTrue, reason: export.erreur ?? '');
      final contenu = File(export.filePath!).readAsStringSync();
      final res = await BackupService.instance.restaurerDepuisContenu(contenu);
      expect(res.succes, isTrue, reason: res.erreur ?? '');

      final depot = PontElo.instance.depotPourSauvegarde!;
      expect(await const Restaurateur().validationEnAttente(depot), isNotNull,
          reason: 'la clôture a posé le marqueur de validation différée');

      // 2. ★ REDÉMARRAGE : la suspension en mémoire disparaît COMPLÈTEMENT.
      _coord.reinitialiserPourTest();
      expect(_coord.suspenduDurablement, isFalse,
          reason: 'la mémoire est vierge, exactement comme après un redémarrage');
      expect(_coord.suspensionDurable.value, isFalse,
          reason: 'le signal d\'interface est lui aussi revenu à zéro');

      // L'interface repart donc en mode normal : c'est bien le cas à couvrir.
      await tester.pumpWidget(interfaceCommeMain());
      await tester.pump();
      expect(find.text('CONTENU_NORMAL'), findsOneWidget);

      // 3. ★ LA PROTECTION NÉANMOINS, par la persistance seule.
      final verdict =
          await AmorcageRestauration(racineForcee: racine.path).executer();

      expect(verdict.autoriseFonctionnementNormal, isFalse,
          reason: '★ (e) sans le marqueur persistant, ce démarrage passerait — '
              'et la protection ne survivrait PAS au redémarrage');
      expect(verdict.motif, 'validation_memoire_en_attente',
          reason: '★ (e) le motif doit désigner la validation différée, pas un '
              'travail interrompu — observé : ${verdict.motif}');
      expect(verdict.explicationUtilisateur, isNotEmpty,
          reason: 'l\'écran doit pouvoir expliquer la situation à l\'utilisateur');

      // Les deux marqueurs sont DISTINGUÉS par le protocole : aucun travail
      // n'est en cours (il est terminé), mais l'état reste suspendu.
      expect(await const Restaurateur().travailEnCours(depot), isNull,
          reason: 'aucun travail n\'est en cours : il est TERMINÉ');
      expect(await depot.etatRestaurationSuspendu(), isNotNull,
          reason: 'l\'état est néanmoins SUSPENDU : validation non acquittée');
    });

    testWidgets(
        'P5 — (e) contre-épreuve : SANS le marqueur persistant, le même '
        'démarrage serait autorisé (le marqueur est bien la protection)',
        (tester) async {
      // ⚠️ CONTRE-ÉPREUVE INDISPENSABLE : P4 pourrait passer si l'amorçage
      //    bloquait pour une autre raison. On reproduit le même état en
      //    retirant UNIQUEMENT le marqueur, et le verdict doit s'inverser.
      final export = await BackupService.instance.exporterDonneesStructurees();
      final contenu = File(export.filePath!).readAsStringSync();
      await BackupService.instance.restaurerDepuisContenu(contenu);

      final depot = PontElo.instance.depotPourSauvegarde!;
      expect(await const Restaurateur().validationEnAttente(depot), isNotNull);

      // On acquitte la validation : c'est le seul élément retiré.
      final acquitte = await const Restaurateur().validerPersistance(
        depot,
        persistanceConstatee: true,
        memoireConfirmee: true,
      );
      expect(acquitte, isTrue);
      expect(await const Restaurateur().validationEnAttente(depot), isNull);

      _coord.reinitialiserPourTest();

      final verdict =
          await AmorcageRestauration(racineForcee: racine.path).executer();
      expect(verdict.autoriseFonctionnementNormal, isTrue,
          reason: '★ contre-épreuve : le même démarrage, SANS le marqueur, est '
              'autorisé — c\'est donc bien le marqueur qui bloquait en P4 : '
              '${verdict.motif}');

      // Et aucun faux blocage ne subsiste.
      await tester.pumpWidget(interfaceCommeMain());
      await tester.pump();
      expect(find.text('CONTENU_NORMAL'), findsOneWidget);
      expect(find.text('Vérification nécessaire'), findsNothing);
    });
  });
}

/// Store qui refuse TOUTE écriture et TOUTE lecture, pour provoquer un échec de
/// resynchronisation par la vraie chaîne de production.
class _StoreQuiEchoue extends SharedPreferencesStorePlatform {
  @override
  Future<bool> clear() async => clearWithParameters(
      ClearParameters(filter: PreferencesFilter(prefix: 'flutter.')));

  @override
  Future<bool> clearWithParameters(ClearParameters parameters) async => true;

  @override
  Future<Map<String, Object>> getAll() async =>
      throw StateError('stockage illisible (simulation ARB-40)');

  @override
  Future<Map<String, Object>> getAllWithParameters(
          GetAllParameters parameters) async =>
      throw StateError('stockage illisible (simulation ARB-40)');

  @override
  Future<bool> remove(String key) async =>
      throw StateError('stockage indisponible (simulation ARB-40)');

  @override
  Future<bool> setValue(String valueType, String key, Object value) async =>
      throw StateError('stockage indisponible (simulation ARB-40)');
}

/// Store en mémoire FONCTIONNEL : `SharedPreferencesStorePlatform.instance` ne
/// peut pas être affecté `null`, il faut un store réel pour revenir au nominal.
class _StoreEnMemoire extends SharedPreferencesStorePlatform {
  final Map<String, Object> _data = <String, Object>{};

  @override
  Future<bool> clear() async => clearWithParameters(
      ClearParameters(filter: PreferencesFilter(prefix: 'flutter.')));

  @override
  Future<bool> clearWithParameters(ClearParameters parameters) async {
    final f = parameters.filter;
    for (final k in _data.keys
        .where((k) => k.startsWith(f.prefix))
        .toList()) {
      _data.remove(k);
    }
    return true;
  }

  @override
  Future<Map<String, Object>> getAll() async => getAllWithParameters(
      GetAllParameters(filter: PreferencesFilter(prefix: 'flutter.')));

  @override
  Future<Map<String, Object>> getAllWithParameters(
      GetAllParameters parameters) async {
    final f = parameters.filter;
    final res = Map<String, Object>.from(_data);
    res.removeWhere((k, _) => !k.startsWith(f.prefix));
    return res;
  }

  @override
  Future<bool> remove(String key) async {
    _data.remove(key);
    return true;
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    _data[key] = value;
    return true;
  }
}
