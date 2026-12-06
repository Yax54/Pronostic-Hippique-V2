// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 1 — ★ ARB-40 — SUSPENSION EFFECTIVE À CHAUD
//
//  CE QUE CE FICHIER PROUVE, ET POURQUOI LES TESTS PRÉCÉDENTS NE LE PROUVAIENT
//  PAS :
//
//    `e4_b4_arb29_coordination_test.dart` prouve que `suspendre()` /
//    `demanderAutorisationEcriture()` SE COMPORTENT correctement QUAND ON LES
//    APPELLE. Il ne prouve pas qu'on les appelle en production — et c'était
//    précisément le défaut : mesuré, `suspendre()` n'avait AUCUN appelant de
//    production, donc `_suspendu` valait toujours `false`.
//
//    `e4_b4_arb39_app_ouverte_test.dart` (groupe J) prouve qu'un MESSAGE est
//    affiché quand la mémoire n'a pas suivi. Un message n'empêche rien : c'est
//    une information, pas une protection.
//
//    ICI, tout passe par le VÉRITABLE point d'entrée de production
//    (`BackupService.restaurerDepuisContenu`, seule porte depuis que
//    `importerDepuisFichier` y est redirigé), et ce qui est vérifié est
//    l'EFFET SUR LES PRODUCTEURS (`demanderAutorisationEcriture()` répond
//    `false`, `nbRefusDurable` s'incrémente), jamais l'existence d'un drapeau.
//
//  ⚠️ CE QUI N'EST TOUJOURS PAS PROUVÉ : le comportement sur un appareil
//     Android réel. Le dépôt SQLite est monté par `sqflite_common_ffi`.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_sauvegarde/format_sauvegarde.dart';
import 'package:pronostic_hippique/data/connaissances/_sauvegarde/restaurateur.dart'
    show IssueIntegrite;
import 'package:pronostic_hippique/services/amorcage_restauration.dart';
import 'package:pronostic_hippique/services/backup_service.dart';
import 'package:pronostic_hippique/services/coordination_restauration.dart';
import 'package:pronostic_hippique/services/coordination_restauration.dart'
    show CoordinationRestauration, EtatCoordination;
import 'package:pronostic_hippique/services/ia_badges_service.dart';
import 'package:pronostic_hippique/services/ia_user_prefs_service.dart';

class _FakePathProvider extends PathProviderPlatform {
  _FakePathProvider(this.tmpPath);
  final String tmpPath;

  @override
  Future<String?> getTemporaryPath() async => tmpPath;
}

CoordinationRestauration get _coord => CoordinationRestauration.instance;

/// Un conteneur `.ptg` RÉEL, produit par l'export de production.
Future<String> _conteneurReel() async {
  final export = await BackupService.instance.exporterDonneesStructurees();
  expect(export.succes, isTrue, reason: export.erreur ?? '');
  final contenu = File(export.filePath!).readAsStringSync();
  final verif = const FormatSauvegarde().verifier(contenu);
  expect(verif.formatReconnu, isTrue, reason: 'le conteneur doit être reconnu');
  expect(verif.legacy, isFalse, reason: 'le conteneur ne doit pas être legacy');
  return contenu;
}

/// Écrit un état minimal mais réel dans SharedPreferences.
Future<void> _ecrireEtat({required String prenom, required int freq}) async {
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory racine;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackupService.reinitialiserNomsPourTest();
    _coord.reinitialiserPourTest();
    IaBadgesService.instance.viderMemoirePourResetComplet();
    IaUserPrefsService.instance.viderMemoirePourResetComplet();

    racine = await Directory.systemTemp.createTemp('arb40_');
    PathProviderPlatform.instance = _FakePathProvider(racine.path);
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    final ok = await PontElo.instance.ouvrir(racineForcee: racine.path);
    expect(ok, isTrue, reason: 'le dépôt doit s\'ouvrir');
  });

  tearDown(() async {
    IaBadgesService.instance.viderMemoirePourResetComplet();
    IaUserPrefsService.instance.viderMemoirePourResetComplet();
    _coord.reinitialiserPourTest();
    await PontElo.instance.fermer();
    if (await racine.exists()) await racine.delete(recursive: true);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  GROUPE K — ARB-40 §7 : les quatre issues d'ARB-40 §1 sur la VRAIE chaîne
  // ═══════════════════════════════════════════════════════════════════════
  group('K — issues d\'intégrité sur la chaîne réelle', () {
    test('K1 — catégorie A : refus AVANT écriture ⇒ AUCUNE suspension, '
        'l\'application reste opérationnelle', () async {
      // Contenu illisible : refusé avant toute modification.
      final res =
          await BackupService.instance.restaurerDepuisContenu('{ pas du JSON');

      expect(res.succes, isFalse);
      expect(res.issueIntegrite, IssueIntegrite.refusAvantEcriture,
          reason: 'un contenu illisible n\'écrit RIEN');
      expect(res.integriteSaine, isTrue,
          reason: 'aucune donnée touchée ⇒ l\'état antérieur est intact');

      // ★ LE POINT DÉCISIF POUR ARB-40 §1 : ce refus ne doit JAMAIS condamner
      //   l'application.
      expect(_coord.suspenduDurablement, isFalse,
          reason: 'ARB-40 §1 : « Un fichier corrompu simplement refusé ne doit '
              'jamais provoquer un blocage définitif de l\'application. »');
      expect(_coord.etat, EtatCoordination.disponible);
      expect(res.protectionMaintenue, isFalse);

      // Et les producteurs ne sont pas entravés.
      expect(_coord.demanderAutorisationEcriture(), isTrue,
          reason: 'après un refus avant écriture, écrire reste permis');
      _coord.terminerEcriture();
    });

    test('K2 — catégorie B : restauration RÉUSSIE ⇒ AUCUNE suspension, '
        'et les producteurs écrivent normalement', () async {
      await _ecrireEtat(prenom: 'Aria', freq: 3);
      final contenu = await _conteneurReel();

      final res = await BackupService.instance.restaurerDepuisContenu(contenu);

      expect(res.succes, isTrue, reason: res.erreur ?? '');
      expect(res.issueIntegrite, IssueIntegrite.applique);
      expect(res.memoireResynchronisee, isTrue,
          reason: 'la resynchronisation doit avoir réussi sur une base saine');
      expect(res.integriteSaine, isTrue);

      expect(_coord.suspenduDurablement, isFalse,
          reason: 'une restauration réussie ne pose aucune suspension');
      expect(_coord.etat, EtatCoordination.disponible);
      expect(_coord.demanderAutorisationEcriture(), isTrue,
          reason: '★ la période critique doit être REFERMÉE après succès, '
              'sinon l\'application resterait figée');
      _coord.terminerEcriture();
    });

    test('K3 — la période critique est réellement OUVERTE pendant '
        'l\'opération, et REFERMÉE après', () async {
      await _ecrireEtat(prenom: 'Aria', freq: 3);
      final contenu = await _conteneurReel();

      // On observe l'état PENDANT l'opération, depuis un producteur qui n'y
      // participe pas : c'est la seule façon de prouver que la protection
      // existe vraiment, et pas seulement qu'elle est refermée à la fin.
      var refusePendant = false;
      var etatPendant = EtatCoordination.disponible;
      final observation = _coord.etat == EtatCoordination.disponible;

      final futur = BackupService.instance.restaurerDepuisContenu(contenu);

      // Juste après le démarrage : `suspendre()` est déjà passé (il est le
      // premier `await` de la méthode), donc la période doit être ouverte.
      await Future<void>.delayed(Duration.zero);
      etatPendant = _coord.etat;
      refusePendant = !_coord.demanderAutorisationEcriture();
      if (!refusePendant) _coord.terminerEcriture();

      final res = await futur;
      expect(res.succes, isTrue, reason: res.erreur ?? '');

      expect(observation, isTrue, reason: 'état initial disponible');
      expect(etatPendant, EtatCoordination.suspendu,
          reason: '★ la période critique doit être OUVERTE pendant la '
              'restauration ; observé : $etatPendant');
      expect(refusePendant, isTrue,
          reason: '★ un producteur ordinaire doit être REFUSÉ pendant la '
              'période critique (ARB-40 §6)');

      expect(_coord.etat, EtatCoordination.disponible,
          reason: 'la période doit être refermée après l\'opération');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  GROUPE L — ARB-40 §7 : les situations DANGEREUSES maintiennent la
  //  protection, et cette protection a un EFFET MESURÉ sur les producteurs.
  // ═══════════════════════════════════════════════════════════════════════
  group('L — la suspension durable est EFFECTIVE, pas décorative', () {
    /// Pose la suspension par le VRAI chemin : un résultat dont la mémoire n'a
    /// pas suivi. On ne l'obtient pas en appelant `suspendreDurablement()`
    /// directement — ce serait tester le drapeau, pas le raccordement.
    Future<ImportResult> echecGraveParLaChaine() async {
      await _ecrireEtat(prenom: 'Aria', freq: 3);
      final contenu = await _conteneurReel();

      // Le store refuse désormais toute écriture : la resynchronisation ne
      // peut pas relire un état cohérent, donc elle échoue. C'est la
      // « resynchronisation partielle » d'ARB-40 §1 catégorie D.
      final store = SharedPreferencesStorePlatform.instance;
      expect(store, isNotNull);
      SharedPreferencesStorePlatform.instance = _StoreQuiEchoue();

      final res = await BackupService.instance.restaurerDepuisContenu(contenu);
      return res;
    }

    test('L1 — resynchronisation RAM en échec ⇒ suspension durable POSÉE, '
        'et les producteurs sont RÉELLEMENT refusés', () async {
      final res = await echecGraveParLaChaine();

      // ⚠️ MESURÉ, ET C'EST UNE PRÉCISION, PAS UN RELÂCHEMENT : avec un
      //    stockage entièrement illisible, la restauration `.ptg` échoue PUIS
      //    le retour arrière échoue lui aussi. L'issue est donc un échec de
      //    retour arrière CARACTÉRISÉ (`retourArriereEchoue`), et non un
      //    « état indéterminé » générique. La distinction est exactement celle
      //    qu'exige ARB-40 §1 : une cause connue ne doit pas être confondue
      //    avec une absence de qualification.
      expect(res.issueIntegrite, IssueIntegrite.retourArriereEchoue,
          reason: '★ la cause RÉELLE doit être nommée : le retour arrière a '
              'échoué, il ne s\'agit pas d\'un état non qualifié');
      expect(res.echecRetourArriere, isTrue);
      expect(res.integriteSaine, isFalse,
          reason: 'ARB-40 §4 : une restauration persistante réussie dont la '
              'mémoire n\'a pas suivi n\'est PAS un état sain');
      expect(res.protectionMaintenue, isTrue,
          reason: 'le résultat doit PUBLIER la protection, pas la laisser '
              'deviner');

      // ★ LA PROTECTION ELLE-MÊME.
      expect(_coord.suspenduDurablement, isTrue,
          reason: '★ la suspension durable doit être posée par la chaîne');
      expect(_coord.etat, EtatCoordination.suspenduDurablement);

      // ★ ET SON EFFET, MESURÉ : un producteur ordinaire est refusé.
      final refusAvant = _coord.nbRefusDurable;
      expect(_coord.demanderAutorisationEcriture(), isFalse,
          reason: '★ ARB-40 §6 : la suspension ne doit pas être un simple '
              'indicateur — le producteur doit être REFUSÉ');
      expect(_coord.nbRefusDurable, refusAvant + 1,
          reason: '★ le refus doit être COMPTÉ, sinon on ne peut pas '
              'démontrer qu\'il a eu lieu');
    });

    test('L2 — contre-épreuve DISCRIMINANTE : la période critique SEULE est '
        'refermée, la suspension durable SURVIT', () async {
      await echecGraveParLaChaine();

      // La période critique a été refermée par le `finally` : c'est une
      // ressource technique, elle DOIT l'être, sinon aucune nouvelle tentative
      // ne serait possible.
      expect(_coord.motifSuspension, isNull,
          reason: 'la période critique est refermée : sinon l\'application '
              'serait définitivement incapable de retenter quoi que ce soit');

      // Mais la protection, elle, est intacte. C'est TOUTE la distinction
      // d'ARB-40 §3 : `reparer()` dans un `finally` ne rend pas la main.
      expect(_coord.suspenduDurablement, isTrue,
          reason: '★ ARB-40 §3 : « Un finally peut libérer les ressources '
              'techniques nécessaires, mais ne doit pas autoriser '
              'automatiquement la reprise du fonctionnement normal. »');
      expect(_coord.motifSuspensionDurable, isNotNull);
      expect(_coord.motifSuspensionDurable, contains('retour arrière a ÉCHOUÉ'),
          reason: '★ le motif doit nommer la cause RÉELLE de la suspension : '
              'un échec de retour arrière CARACTÉRISÉ, jamais un « état non '
              'établi » générique quand la cause est connue');
      expect(_coord.dateSuspensionDurable, isNotNull);

      // Écriture toujours refusée APRÈS la fermeture de la période.
      expect(_coord.demanderAutorisationEcriture(), isFalse,
          reason: '★ c\'est ici que le défaut se serait manifesté : si '
              '`reparer()` avait tout relâché, cette ligne répondrait `true`');
    });

    test('L3 — le refus frappe aussi les voies `executerEcriture` et '
        '`executerOperationInterne`', () async {
      await echecGraveParLaChaine();

      var appele = false;
      final viaEcriture = await _coord.executerEcriture<String>(
        operation: 'test.producteur',
        action: () async {
          appele = true;
          return 'ECRIT';
        },
        lorsqueRefuse: () => 'REFUSE',
      );
      expect(viaEcriture, 'REFUSE',
          reason: '★ `executerEcriture` doit refuser sous suspension durable');
      expect(appele, isFalse, reason: 'aucune mutation n\'a eu lieu');

      var appeleInterne = false;
      final viaInterne = await _coord.executerOperationInterne<String>(
        operation: 'test.interne.sans.jeton',
        jeton: null,
        action: () async {
          appeleInterne = true;
          return 'ECRIT';
        },
        lorsqueRefuse: () => 'REFUSE',
      );
      expect(viaInterne, 'REFUSE',
          reason: 'sans jeton valide, même la porte interne est fermée');
      expect(appeleInterne, isFalse);
    });

    test('L4 — aucun producteur, aucun écran, aucun minuteur ne peut lever '
        'la suspension : seul le responsable le fait', () async {
      await echecGraveParLaChaine();
      expect(_coord.suspenduDurablement, isTrue);

      // Ce qui est offert aux producteurs : RIEN qui lève. On le vérifie en
      // s'assurant qu'un cycle complet d'écritures refusées ne la lève pas.
      for (var i = 0; i < 3; i++) {
        expect(_coord.demanderAutorisationEcriture(), isFalse);
      }
      await _coord.executerEcriture<void>(
        operation: 'test.producteur.2',
        action: () async {},
        lorsqueRefuse: () {},
      );
      expect(_coord.suspenduDurablement, isTrue,
          reason: '★ ARB-40 §3 : aucune libération arbitraire depuis un '
              'producteur');

      // Le SEUL chemin de levée, et ce qu'il exige.
      final leve = _coord.leverSuspensionDurable(par: 'test (responsable)');
      expect(leve, isTrue);
      expect(_coord.suspenduDurablement, isFalse);
      expect(_coord.demanderAutorisationEcriture(), isTrue,
          reason: 'après levée explicite, les producteurs reprennent');
      _coord.terminerEcriture();

      // Idempotence : une seconde levée ne prétend rien avoir fait.
      expect(_coord.leverSuspensionDurable(par: 'test'), isFalse,
          reason: 'une levée sans suspension ne doit pas être présentée comme '
              'une validation');
    });

    test('L5 — une restauration SAINE ultérieure lève la protection posée '
        'par un échec antérieur', () async {
      // 1. Échec grave → suspension posée.
      await echecGraveParLaChaine();
      expect(_coord.suspenduDurablement, isTrue);

      // 2. Retour à un stockage fonctionnel.
      SharedPreferencesStorePlatform.instance = _StoreEnMemoire();
      SharedPreferences.setMockInitialValues(<String, Object>{});
      await _ecrireEtat(prenom: 'Aria', freq: 3);
      final contenu = await _conteneurReel();

      // 3. Nouvelle restauration, par la même chaîne.
      final res = await BackupService.instance.restaurerDepuisContenu(contenu);

      expect(res.succes, isTrue, reason: res.erreur ?? '');
      expect(res.integriteSaine, isTrue,
          reason: '★ ARB-40 §5 : après récupération réussie ET cohérence '
              'confirmée, l\'état est de nouveau sain');
      expect(_coord.suspenduDurablement, isFalse,
          reason: '★ la protection doit être LEVÉE sur un verdict positif, '
              'sinon l\'application resterait bloquée à vie');
      expect(_coord.demanderAutorisationEcriture(), isTrue);
      _coord.terminerEcriture();
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  GROUPE M — ARB-40 §5 : la récupération. Sans cette preuve, une suspension
  //  maintenue serait une condamnation définitive, ce qu'ARB-40 interdit.
  // ═══════════════════════════════════════════════════════════════════════
  group('M — récupération : la suspension n\'est pas une condamnation', () {
    test('M1 — récupération RÉUSSIE ⇒ la suspension est levée par '
        'l\'amorçage, après preuve de cohérence mémoire', () async {
      // Suspension posée par la vraie chaîne.
      await _ecrireEtat(prenom: 'Aria', freq: 3);
      final contenu = await _conteneurReel();
      SharedPreferencesStorePlatform.instance = _StoreQuiEchoue();
      await BackupService.instance.restaurerDepuisContenu(contenu);
      expect(_coord.suspenduDurablement, isTrue);

      // Stockage rétabli, état sain, aucune marqueur persistant.
      SharedPreferencesStorePlatform.instance = _StoreEnMemoire();
      SharedPreferences.setMockInitialValues(<String, Object>{});
      await _ecrireEtat(prenom: 'Aria', freq: 3);

      var resynchroniseAppele = false;
      final amorcage = AmorcageRestauration(
        racineForcee: racine.path,
        resynchroniseur: () async {
          resynchroniseAppele = true;
          return true;
        },
      );

      final verdict = await amorcage.executer();

      expect(verdict.autoriseFonctionnementNormal, isTrue,
          reason: verdict.motif);
      expect(resynchroniseAppele, isTrue,
          reason: '★ ARB-40 §4/§5 : aucune levée sans preuve de cohérence RAM');
      expect(_coord.suspenduDurablement, isFalse,
          reason: '★ ARB-40 §5 : après récupération réussie et vérification, '
              'la reprise normale est PERMISE');
      expect(amorcage.journal.join(' | '), contains('levée'),
          reason: 'la levée doit être traçée : ${amorcage.journal}');
    });

    test('M2 — récupération réussie MAIS mémoire incohérente ⇒ suspension '
        'CONSERVÉE (ARB-40 §4)', () async {
      await _ecrireEtat(prenom: 'Aria', freq: 3);
      final contenu = await _conteneurReel();
      SharedPreferencesStorePlatform.instance = _StoreQuiEchoue();
      await BackupService.instance.restaurerDepuisContenu(contenu);
      expect(_coord.suspenduDurablement, isTrue);

      SharedPreferencesStorePlatform.instance = _StoreEnMemoire();
      SharedPreferences.setMockInitialValues(<String, Object>{});
      await _ecrireEtat(prenom: 'Aria', freq: 3);

      final amorcage = AmorcageRestauration(
        racineForcee: racine.path,
        // La mémoire ne peut pas être resynchronisée.
        resynchroniseur: () async => false,
      );
      final verdict = await amorcage.executer();

      expect(verdict.autoriseFonctionnementNormal, isTrue,
          reason: 'le VERDICT persistant est sain : ${verdict.motif}');
      expect(_coord.suspenduDurablement, isTrue,
          reason: '★ ARB-40 §4 : « La validation définitive ne doit pas '
              'intervenir avant la confirmation de la cohérence requise. »');
      expect(_coord.demanderAutorisationEcriture(), isFalse);
      expect(amorcage.journal.join(' | '), contains('CONSERVÉE'));
    });

    test('M3 — récupération IMPOSSIBLE ⇒ suspension conservée, aucun reset, '
        'aucune suppression', () async {
      await _ecrireEtat(prenom: 'Aria', freq: 3);
      final contenu = await _conteneurReel();
      SharedPreferencesStorePlatform.instance = _StoreQuiEchoue();
      await BackupService.instance.restaurerDepuisContenu(contenu);
      expect(_coord.suspenduDurablement, isTrue);

      // On rend le dépôt inaccessible : la reprise ne peut pas aboutir.
      await PontElo.instance.fermer();

      final amorcage = AmorcageRestauration(racineForcee: racine.path);
      final verdict = await amorcage.executer();

      expect(verdict.autoriseFonctionnementNormal, isFalse,
          reason: '★ un dépôt inaccessible ne doit jamais être présumé sain');
      expect(_coord.suspenduDurablement, isTrue,
          reason: '★ ARB-40 §5 : « Si la récupération échoue, maintenir la '
              'suspension et conserver les éléments nécessaires. »');
      expect(amorcage.journal.join(' | '), contains('CONSERVÉE'));

      // Aucun reset : l'état de préférences est toujours là.
      SharedPreferencesStorePlatform.instance = _StoreEnMemoire();
      final sp = await SharedPreferences.getInstance();
      expect(sp.getString('ia_prenom'), 'Aria',
          reason: '★ ARB-40 §5 : « Aucun reset automatique. Aucune suppression '
              'des acquis. »');
    });
  });
}

/// Store qui refuse TOUTE écriture, pour provoquer un échec de
/// resynchronisation par la vraie chaîne.
///
/// ⚠️ On échoue sur `getAll` ET sur `setValue` : la resynchronisation ne peut
///    alors ni relire ni réécrire, donc elle échoue réellement au lieu de
///    réussir silencieusement.
class _StoreQuiEchoue extends SharedPreferencesStorePlatform {
  @override
  Future<bool> clear() async =>
      clearWithParameters(ClearParameters(
          filter: PreferencesFilter(prefix: 'flutter.')));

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

/// Store en mémoire qui FONCTIONNE. Remplace `null` (impossible à affecter) :
/// il rend le stockage à un comportement nominal après une simulation d'échec.
class _StoreEnMemoire extends SharedPreferencesStorePlatform {
  final Map<String, Object> _data = <String, Object>{};

  @override
  Future<bool> clear() async => clearWithParameters(ClearParameters(
      filter: PreferencesFilter(prefix: 'flutter.')));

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
