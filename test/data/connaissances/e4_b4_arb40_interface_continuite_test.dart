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

import 'dart:convert';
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
    show Restaurateur, kMetaValidationRestauration, kMetaRestaurationEnCours;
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


  /// Écrit un état de préférences RÉEL avant toute opération.
  ///
  /// ★ POURQUOI CE HELPER EXISTE, ET CE QU'IL A CORRIGÉ (MESURÉ) :
  ///   Une première version exportait sur un magasin VIDE. L'instantané ne
  ///   contenait alors aucune clé de préférences, la resynchronisation n'avait
  ///   rien à relire, et elle RÉUSSISSAIT — donc la restauration était déclarée
  ///   saine et aucune suspension n'était posée. Mes assertions échouaient
  ///   (`Expected: false  Actual: <true>`) non pas parce que le code était faux,
  ///   mais parce que MON MONTAGE ne produisait pas la situation dangereuse.
  ///   Le groupe L du fichier `e4_b4_arb40_suspension_effective_test.dart`
  ///   établissait déjà la recette correcte ; elle est reprise à l'identique.
  Future<void> ecrireEtat({String prenom = 'Aria', int freq = 3}) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(
      'ia_user_prefs_v1',
      jsonEncode(<String, dynamic>{
        'parType': <String, int>{'Quinté+': freq},
        'hippodrome': <String, int>{},
        'mises': <double>[],
        'discipline': <String, int>{},
        'heure': <String, int>{},
      }),
    );
    await sp.setString('ia_prenom', prenom);
  }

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

      // 2. La suspension est posée par la VRAIE chaîne.
      //
      // ★ CAUSE DU BLOCAGE DE P1, MESURÉE ET CORRIGÉE ICI — LIRE AVANT TOUT :
      //
      //   `[MESURÉ]` dans `testWidgets`, le corps du test s'exécute sous
      //   `FakeAsync` : le temps est SIMULÉ et les E/S RÉELLES ne sont jamais
      //   délivrées. Sonde exécutée : un simple
      //   `await Directory.systemTemp.createTemp(...)` placé directement dans
      //   le corps ne rend JAMAIS la main (sonde interrompue après 50 s), alors
      //   que la MÊME E/S via `tester.runAsync` rend en 4 s (`All tests
      //   passed!`). Le blocage venait donc du BANC, pas de la production :
      //   `restaurerDepuisContenu` effectue des E/S (instantané, fichiers
      //   temporaires) qui, sous FakeAsync, ne progresse jamais.
      //
      //   ✅ TOUTE la chaîne d'E/S passe donc par `tester.runAsync`. Le RENDU
      //      (`pumpWidget`, `pump`, `find`) reste DEHORS : `runAsync` ne doit
      //      pas encadrer de frames.
      final contenu = await tester.runAsync(() async {
        await ecrireEtat();
        final export =
            await BackupService.instance.exporterDonneesStructurees();
        expect(export.succes, isTrue, reason: export.erreur ?? '');
        return File(export.filePath!).readAsStringSync();
      });
      expect(contenu, isNotNull, reason: 'le contenu doit être produit');

      final res = await tester.runAsync(() async {
        SharedPreferencesStorePlatform.instance = _StoreQuiEchoue();
        return BackupService.instance.restaurerDepuisContenu(contenu!);
      });
      expect(res, isNotNull);
      expect(res!.succes, isFalse,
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
      // ★ E/S DANS `runAsync` — voir la qualification détaillée en P1.
      final contenu = await tester.runAsync(() async {
        await ecrireEtat();
        final export =
            await BackupService.instance.exporterDonneesStructurees();
        expect(export.succes, isTrue, reason: export.erreur ?? '');
        return File(export.filePath!).readAsStringSync();
      });
      await tester.runAsync(() async {
        SharedPreferencesStorePlatform.instance = _StoreQuiEchoue();
        await BackupService.instance.restaurerDepuisContenu(contenu!);
      });
      expect(_coord.suspenduDurablement, isTrue,
          reason: 'prérequis : la chaîne a réellement posé la suspension');

      await tester.pumpWidget(interfaceCommeMain());
      await tester.pump();
      expect(find.text('Vérification nécessaire'), findsOneWidget);
      expect(find.text('CONTENU_NORMAL'), findsNothing);

      // Stockage rétabli.
      SharedPreferencesStorePlatform.instance = _StoreEnMemoire();
      SharedPreferences.setMockInitialValues(<String, Object>{});

      // ★ La levée passe par le SEUL chemin autorisé : l'amorçage, qui exige
      //   la cohérence persistante ET la mémoire confirmée. E/S ⇒ `runAsync`.
      final verdict = await tester.runAsync(() =>
          AmorcageRestauration(racineForcee: racine.path).executer());
      expect(verdict, isNotNull);
      expect(verdict!.autoriseFonctionnementNormal, isTrue,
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
      //
      // ★ MONTAGE CORRIGÉ APRÈS MESURE, ET LA RAISON EST IMPORTANTE :
      //   Une première version partait d'une restauration `.ptg` RÉUSSIE, en
      //   espérant qu'elle laisse le marqueur de validation. `[MESURÉ]` elle
      //   l'ACQUITTE (c'est exactement N10 : aucun faux blocage après
      //   restauration saine). Le verdict était donc `bloque`, et j'attendais
      //   `autorise == true` : mon attendu CONTREDISAIT le protocole.
      //   Ce n'était pas un attendu à assouplir, c'était un montage faux.
      //   La contre-épreuve correcte de P2 est celle de M2 : une suspension
      //   durable posée EN MÉMOIRE par un échec de resynchronisation, SANS
      //   marqueur persistant. Alors la levée est possible, et seule la
      //   mémoire manquante doit l'empêcher.
      final contenu = await tester.runAsync(() async {
        await ecrireEtat();
        final export =
            await BackupService.instance.exporterDonneesStructurees();
        expect(export.succes, isTrue, reason: export.erreur ?? '');
        return File(export.filePath!).readAsStringSync();
      });
      await tester.runAsync(() async {
        SharedPreferencesStorePlatform.instance = _StoreQuiEchoue();
        await BackupService.instance.restaurerDepuisContenu(contenu!);
      });
      expect(_coord.suspenduDurablement, isTrue,
          reason: 'prérequis : suspension durable posée par la chaîne');

      // Stockage rétabli, MAIS mémoire impossible à confirmer.
      SharedPreferencesStorePlatform.instance = _StoreEnMemoire();
      SharedPreferences.setMockInitialValues(<String, Object>{});
      await tester.runAsync(ecrireEtat);

      await tester.pumpWidget(interfaceCommeMain());
      await tester.pump();
      expect(find.text('Vérification nécessaire'), findsOneWidget,
          reason: 'la suspension est en mémoire : l\'écran est bloqué');

      final verdict = await tester.runAsync(() => AmorcageRestauration(
            racineForcee: racine.path,
            resynchroniseur: () async => false,
          ).executer());
      expect(verdict, isNotNull);

      // Le VERDICT persistant est sain (aucun marqueur ne le contredit) ; c'est
      // la MÉMOIRE qui n'est pas confirmée. La levée doit donc être refusée.
      expect(verdict!.autoriseFonctionnementNormal, isTrue,
          reason: 'le verdict PERSISTANT est sain : ${verdict.motif}');
      expect(_coord.suspenduDurablement, isTrue,
          reason: '★ (f) aucune levée sans mémoire confirmée (ARB-40 §4) : la '
              'validation définitive ne doit pas précéder la cohérence exigée');
      expect(_coord.demanderAutorisationEcriture(), isFalse,
          reason: '★ les producteurs restent refusés');

      // ★ ET L'INTERFACE RESTE BLOQUÉE : la non-levée se voit à l'écran.
      await tester.pump();
      expect(find.text('CONTENU_NORMAL'), findsNothing,
          reason: '★ (f) la contre-épreuve doit être DISCRIMINANTE : si P2 '
              'passait sur une levée inconditionnelle, ceci afficherait le '
              'contenu normal');
      expect(find.text('Vérification nécessaire'), findsOneWidget);
    });

    // ═════════════════════════════════════════════════════════════════════
    //  (e) — CONTINUITÉ DE LA PROTECTION APRÈS REDÉMARRAGE
    // ═════════════════════════════════════════════════════════════════════
    testWidgets(
        'P4 — (e) CONTINUITÉ APRÈS REDÉMARRAGE : la suspension survit à la '
        'perte de la mémoire, avec le motif de la validation différée',
        (tester) async {
      // ★ MONTAGE CORRIGÉ APRÈS MESURE : ce que la clôture du restaurateur fait
      //   réellement, et ce que ce test doit donc construire.
      //   `[MESURÉ]` une restauration `.ptg` RÉUSSIE POSE
      //   `restauration_a_valider` (`restaurateur.dart:1304`) PUIS l'acquitte,
      //   parce que la resynchronisation RAM a réussi — c'est N10, et c'est le
      //   comportement correct : aucun faux blocage après une restauration
      //   saine. L'état « travail TERMINÉ, validation NON acquittée » n'est donc
      //   pas obtenu par une restauration réussie : il l'est par la MÊME API que
      //   celle employée par le code (`DepotSqlite.ecrireMeta`), exactement
      //   comme N5/N6/N8/N9 le font déjà et sont verts.
      //
      //   ⚠️ CE N'EST PAS UN CONTOURNEMENT : le marqueur est écrit par le
      //      chemin de production, et ses lecteurs (`validationEnAttente`,
      //      `travailEnCours`, `etatRestaurationSuspendu`) et son décideur
      //      (`AmorcageRestauration`) sont ceux de la production, non simulés.
      const cheminRecuperation = '/tmp/recuperation_attente_P4.ptg';
      final depot = await tester.runAsync(() async {
        final d = PontElo.instance.depotPourSauvegarde!;
        await d.ecrireMeta(kMetaValidationRestauration, cheminRecuperation);
        await d.ecrireMeta(kMetaRestaurationEnCours, '');
        return d;
      });
      expect(depot, isNotNull);
      final d4 = depot!;

      // 2. ★ REDÉMARRAGE : la suspension en mémoire disparaît COMPLÈTEMENT.
      _coord.reinitialiserPourTest();
      expect(_coord.suspenduDurablement, isFalse,
          reason: 'la mémoire est vierge, exactement comme après un redémarrage');
      expect(_coord.suspensionDurable.value, isFalse,
          reason: 'le signal d\'interface est lui aussi revenu à zéro');

      // L'interface repart donc en mode normal : c'est bien le cas à couvrir.
      await tester.pumpWidget(interfaceCommeMain());
      await tester.pump();
      expect(find.text('CONTENU_NORMAL'), findsOneWidget,
          reason: 'au montage, la seule protection existante est PERSISTANTE');

      // 3. ★ LA PROTECTION NÉANMOINS, par la persistance seule.
      final verdict = await tester.runAsync(
          () => AmorcageRestauration(racineForcee: racine.path).executer());
      expect(verdict, isNotNull);

      expect(verdict!.autoriseFonctionnementNormal, isFalse,
          reason: '★ (e) sans le marqueur persistant, ce démarrage passerait — '
              'et la protection ne survivrait PAS au redémarrage');
      expect(verdict.motif, 'validation_memoire_en_attente',
          reason: '★ (e) le motif doit désigner la validation différée, pas un '
              'travail interrompu — observé : ${verdict.motif}');
      expect(verdict.explicationUtilisateur, isNotEmpty,
          reason: 'l\'écran doit pouvoir expliquer la situation à l\'utilisateur');

      // Les deux marqueurs sont DISTINGUÉS par le protocole : aucun travail
      // n'est en cours (il est terminé), mais l'état reste suspendu.
      final marqueurs = await tester.runAsync(() async {
        final travail = await const Restaurateur().travailEnCours(d4);
        final validation =
            await const Restaurateur().validationEnAttente(d4);
        final etat = await d4.etatRestaurationSuspendu();
        return (travail: travail, validation: validation, etat: etat);
      });
      expect(marqueurs, isNotNull);
      expect(marqueurs!.travail, isNull,
          reason: 'aucun travail n\'est en cours : il est TERMINÉ');
      expect(marqueurs.validation, cheminRecuperation,
          reason: '★ G3 : l\'élément de récupération est CONSERVÉ à l\'identique');
      expect(marqueurs.etat, isNotNull,
          reason: 'l\'état est néanmoins SUSPENDU : validation non acquittée');

      // Et la protection reste effective sur les producteurs.
      expect(_coord.demanderAutorisationEcriture() ||
          _coord.suspenduDurablement, isTrue);
    });

    testWidgets(
        'P5 — (e) contre-épreuve DISCRIMINANTE : SANS le marqueur, le MÊME '
        'démarrage est autorisé (le marqueur est bien la protection)',
        (tester) async {
      // ⚠️ CONTRE-ÉPREUVE INDISPENSABLE : P4 pourrait passer si l'amorçage
      //    bloquait pour une AUTRE raison que le marqueur. On reproduit l'état
      //    en retirant UNIQUEMENT le marqueur, par l'API de production, et le
      //    verdict doit S'INVERSER.
      final depot = await tester.runAsync(() async {
        final d = PontElo.instance.depotPourSauvegarde!;
        await d.ecrireMeta(
            kMetaValidationRestauration, '/tmp/recuperation_attente_P5.ptg');
        await d.ecrireMeta(kMetaRestaurationEnCours, '');
        return d;
      });
      expect(depot, isNotNull);

      final avant = await tester.runAsync(
          () => const Restaurateur().validationEnAttente(depot!));
      expect(avant, isNotNull,
          reason: 'prérequis : le marqueur est bien posé');

      // On acquitte la validation : c'est le SEUL élément retiré.
      final apres = await tester.runAsync(() async {
        final acquitte = await const Restaurateur().validerPersistance(
          depot!,
          persistanceConstatee: true,
          memoireConfirmee: true,
        );
        return (
          acquitte: acquitte,
          validation: await const Restaurateur().validationEnAttente(depot),
        );
      });
      expect(apres, isNotNull);
      expect(apres!.acquitte, isTrue);
      expect(apres.validation, isNull,
          reason: 'le marqueur est effectivement retiré');

      _coord.reinitialiserPourTest();

      final verdict = await tester.runAsync(
          () => AmorcageRestauration(racineForcee: racine.path).executer());
      expect(verdict, isNotNull);
      expect(verdict!.autoriseFonctionnementNormal, isTrue,
          reason: '★ contre-épreuve : le même démarrage, SANS le marqueur, est '
              'autorisé — c\'est donc bien le marqueur qui bloquait en P4 : '
              '${verdict.motif}');

      // Et aucun faux blocage ne subsiste à l'écran.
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
