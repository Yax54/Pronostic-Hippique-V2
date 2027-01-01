/// Chantier 56 / É4-B4 — AMORÇAGE : LA REPRISE DÉCIDE DU DÉMARRAGE (ARB-19).
///
/// ★ CE QUE CE FICHIER DÉMONTRE — ET SUR QUELLE MESURE
///
///   Audit indépendant §9, verbatim :
///   > « Le résultat de reprise n'est pas utilisé par main.dart pour décider si
///   > le fonctionnement normal est autorisé. » et « exigerEtatSain() n'a aucun
///   > appelant de production ».
///
///   Ce fichier teste le **coordinateur réellement consulté par `main.dart`**,
///   pas un garde isolé : `AmorcageRestauration` est instancié avec sa
///   configuration de PRODUCTION (aucune injection sauf la racine), ce qui
///   signifie que les callbacks exécutés sont réellement
///   `PontElo.instance.ouvrir()` et
///   `RepriseRestaurationService.instance.executerAuDemarrage()`, sur une base
///   SQLite réelle (`sqflite_common_ffi`), avec de vrais fichiers `.ptg`.
///
/// ★ CONTRE-ÉPREUVE — CE QUI DOIT ÉCHOUER SUR LE CODE D'AVANT
///
///   Avant correction, aucune décision n'existait : `main.dart` appelait la
///   reprise et jetait le résultat. Les cas T6, T7 et T9 ci-dessous décrivent
///   des états où la reprise ne peut pas aboutir ; sur l'ancien code, RIEN ne
///   les distinguait d'un démarrage normal. Ils échoueraient donc par absence
///   de verdict, et non par hasard.
///
/// ★ LIMITE ASSUMÉE, ET DITE
///
///   `main()` ne peut pas être exécuté tel quel dans un test : il appelle
///   `runApp()`. Deux natures de preuve sont donc produites, et elles sont
///   distinctes :
///
///     • T1–T8 : comportement RÉEL du coordinateur sur une base réelle ;
///     • T9 : contrôle de STRUCTURE de `main.dart` (ordre des appels et
///       consommation du verdict). Il ne prouve pas un comportement
///       d'exécution ; il empêche la régression précise constatée par l'audit —
///       remettre l'appel derrière les consommateurs, ou le rendre muet.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_sauvegarde/restaurateur.dart';
import 'package:pronostic_hippique/data/connaissances/_sauvegarde/transaction_globale.dart';
import 'package:pronostic_hippique/services/amorcage_restauration.dart';
import 'package:pronostic_hippique/services/reprise_restauration_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Coordinateur de PRODUCTION sur une racine isolée.
///
/// Aucun callback n'est injecté : `_ouvreur` et `_reprise` sont donc les
/// implémentations réelles. C'est la condition pour que ce fichier teste la
/// chaîne et non un double.
AmorcageRestauration _amorcageReel(String racine) =>
    AmorcageRestauration(racineForcee: racine);

/// Bilan de reprise fabriqué, pour les cas qu'il est impossible de provoquer
/// sur une base saine (exception, retour arrière en échec).
BilanRepriseDemarrage _bilan({
  required ResultatReprise? resultat,
  String? erreur,
}) =>
    BilanRepriseDemarrage(
      executee: resultat != null && !resultat.rienAFaire,
      resultat: resultat,
      erreur: erreur,
    );

const ResultatAnnulation _annulationReussie = ResultatAnnulation(
  reussie: true,
  eloRestaures: 0,
  prefsEcrites: 0,
  prefsSupprimees: 0,
  fichiersRestaures: 0,
);

const ResultatAnnulation _annulationEchouee = ResultatAnnulation(
  reussie: false,
  eloRestaures: 0,
  prefsEcrites: 0,
  prefsSupprimees: 0,
  fichiersRestaures: 0,
  erreur: 'disque en lecture seule',
);

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late Directory dossier;

  setUp(() async {
    dossier = Directory.systemTemp.createTempSync('e4b4_amorcage_');
    SharedPreferences.setMockInitialValues(<String, Object>{});
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
  });

  tearDown(() async {
    await PontElo.instance.fermer();
    if (dossier.existsSync()) dossier.deleteSync(recursive: true);
  });

  // ══════════════════════════════════════════════════════════════════════
  //  A — ISSUE NORMALE : AUCUN TRAVAIL INTERROMPU
  // ══════════════════════════════════════════════════════════════════════

  group('A — aucun travail interrompu : le fonctionnement normal est autorisé',
      () {
    test('A1 — base saine et marqueur absent : verdict NORMAL, pas BLOQUÉ',
        () async {
      final verdict = await _amorcageReel(dossier.path).executer();

      expect(verdict.etat, EtatAmorcage.normal);
      expect(verdict.motif, 'aucun_travail');
      expect(verdict.autoriseFonctionnementNormal, isTrue);
      expect(verdict.suspendu, isNull);
    });

    test('A2 — l\'amorçage a réellement ouvert le dépôt de production',
        () async {
      final verdict = await _amorcageReel(dossier.path).executer();

      expect(verdict.autoriseFonctionnementNormal, isTrue);
      final depot = PontElo.instance.depotPourSauvegarde;
      expect(depot, isNotNull,
          reason: 'la reprise a besoin du dépôt réel ; sans ouverture, elle '
              'ne pourrait que constater « dépôt non ouvert »');
      // La base est utilisable : c'est ce que le fonctionnement normal exige.
      await depot!.ecrireMeta('temoin_amorcage', 'vivant');
      expect(await depot.lireMeta('temoin_amorcage'), 'vivant');
    });

    test('A3 — marqueur VIDE : état sain, pas de blocage (protocole terminé)',
        () async {
      await _amorcageReel(dossier.path).executer();
      final depot = PontElo.instance.depotPourSauvegarde!;
      await depot.ecrireMeta(kMetaRestaurationEnCours, '');

      final verdict = await _amorcageReel(dossier.path).executer();
      expect(verdict.etat, EtatAmorcage.normal);
      expect(verdict.autoriseFonctionnementNormal, isTrue);
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  //  B — REPRISE RÉUSSIE : DÉMARRAGE NORMAL APRÈS RÉCUPÉRATION
  // ══════════════════════════════════════════════════════════════════════

  group('B — restauration interrompue reprise avec succès', () {
    test('B1 — écritures interrompues : retour arrière réel, verdict RÉCUPÉRÉ',
        () async {
      // 1. Ouvrir le dépôt et écrire un état de référence.
      await _amorcageReel(dossier.path).executer();
      final depot = PontElo.instance.depotPourSauvegarde!;
      await depot.ecrireMeta('etat_initial', 'avant');

      // 2. Instantané réel, via le mécanisme de production.
      final transaction = TransactionGlobale(
        depot: depot,
        dossierTemp: '${dossier.path}/temp',
        dossierBase: dossier.path,
        versionLocale: '9.94',
      );
      final instantane = await transaction.capturer(nom: 'amorcage_b1');
      expect(File(instantane.chemin).existsSync(), isTrue);

      // 3. Reproduire EXACTEMENT ce que fait `restaurateur.dart:786-787` avant
      //    d'écrire : intention + marqueur posé, marqueur « appliquée » vide.
      await transaction.declarerIntention(
        operation: 'restauration_ptg',
        clesPrefsTouchees: const <String>[],
        cheminInstantane: instantane.chemin,
      );
      await depot.ecrireMeta(kMetaRestaurationEnCours, instantane.chemin);
      await depot.ecrireMeta(kMetaRestaurationAppliquee, '');

      // 4. Simuler la coupure : les données ont bougé depuis l'instantané.
      await depot.ecrireMeta('etat_initial', 'apres_coupure');

      // 5. Amorçage réel.
      final verdict = await _amorcageReel(dossier.path).executer();

      expect(verdict.etat, EtatAmorcage.recupere,
          reason: 'une reprise a réellement eu lieu');
      expect(verdict.autoriseFonctionnementNormal, isTrue);
      expect(verdict.suspendu, isNull,
          reason: 'aucun marqueur ne doit rester après reprise réussie');
      expect(verdict.bilan?.resultat?.action, ResultatReprise.actionAnnulee);

      // 6. L'état antérieur est réellement rétabli, pas seulement annoncé.
      expect(await depot.lireMeta('etat_initial'), 'avant');
    });

    test('B2 — reprise répétée : le second passage est NORMAL, pas RÉCUPÉRÉ',
        () async {
      await _amorcageReel(dossier.path).executer();
      final depot = PontElo.instance.depotPourSauvegarde!;
      final transaction = TransactionGlobale(
        depot: depot,
        dossierTemp: '${dossier.path}/temp',
        dossierBase: dossier.path,
        versionLocale: '9.94',
      );
      final instantane = await transaction.capturer(nom: 'amorcage_b2');
      await depot.ecrireMeta(kMetaRestaurationEnCours, instantane.chemin);
      await depot.ecrireMeta(kMetaRestaurationAppliquee, '');

      final premier = await _amorcageReel(dossier.path).executer();
      expect(premier.etat, EtatAmorcage.recupere);

      final second = await _amorcageReel(dossier.path).executer();
      expect(second.etat, EtatAmorcage.normal,
          reason: 'la reprise est idempotente : rien ne reste à faire');
      expect(second.motif, 'aucun_travail');
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  //  C — ISSUE BLOQUANTE : LE FONCTIONNEMENT NORMAL EST INTERDIT
  // ══════════════════════════════════════════════════════════════════════

  group('C — récupération impossible : aucun fonctionnement normal autorisé',
      () {
    test('C1 — instantané disparu : IRRECUPÉRABLE donc BLOQUÉ', () async {
      await _amorcageReel(dossier.path).executer();
      final depot = PontElo.instance.depotPourSauvegarde!;
      // Marqueur pointant un instantané qui n'existe pas.
      await depot.ecrireMeta(
          kMetaRestaurationEnCours, '${dossier.path}/temp/absent.ptg');

      final verdict = await _amorcageReel(dossier.path).executer();

      expect(verdict.etat, EtatAmorcage.bloque);
      expect(verdict.motif, 'irrecuperable');
      expect(verdict.autoriseFonctionnementNormal, isFalse);
      expect(verdict.explicationUtilisateur, contains('Aucune donnée'));
    });

    test('C2 — dépôt inaccessible : BLOQUÉ sans tentative de contournement',
        () async {
      final verdict = await AmorcageRestauration(
        ouvreur: () async => false,
      ).executer();

      expect(verdict.etat, EtatAmorcage.bloque);
      expect(verdict.motif, 'depot_inaccessible');
      expect(verdict.autoriseFonctionnementNormal, isFalse);
    });

    test('C3 — exception pendant l\'ouverture : BLOQUÉ, jamais propagée',
        () async {
      final verdict = await AmorcageRestauration(
        ouvreur: () async => throw const FileSystemException('disque absent'),
      ).executer();

      expect(verdict.etat, EtatAmorcage.bloque);
      expect(verdict.motif, 'depot_inaccessible');
      expect(verdict.erreur, contains('disque absent'));
    });

    test('C4 — exception pendant la reprise : BLOQUÉ, jamais propagée',
        () async {
      await _amorcageReel(dossier.path).executer();

      final verdict = await AmorcageRestauration(
        ouvreur: () => PontElo.instance.ouvrir(racineForcee: dossier.path),
        reprise: () async => throw StateError('panne simulée de la reprise'),
      ).executer();

      expect(verdict.etat, EtatAmorcage.bloque);
      expect(verdict.motif, 'reprise_impossible');
      expect(verdict.erreur, contains('panne simulée'));
    });

    test('C5 — le service annonce un échec sans avoir rien repris : BLOQUÉ',
        () async {
      await _amorcageReel(dossier.path).executer();

      final verdict = await AmorcageRestauration(
        ouvreur: () => PontElo.instance.ouvrir(racineForcee: dossier.path),
        reprise: () async =>
            _bilan(erreur: 'dépôt structuré non ouvert', resultat: null),
      ).executer();

      expect(verdict.etat, EtatAmorcage.bloque);
      expect(verdict.motif, 'reprise_impossible',
          reason: 'un échec du service ne doit pas être traité comme « rien à '
              'faire »');
    });

    // ──────────────────────────────────────────────────────────────────────
    //  C6 — CONTRE-ÉPREUVE DIRECTE DE L'AUDIT §9
    //  « Le diagnostic ne démontre pas la cohérence de l'état effectivement
    //    restauré. » Un marqueur qui SURVIT à la reprise interdit le démarrage,
    //  même si la reprise prétend avoir réussi.
    // ──────────────────────────────────────────────────────────────────────
    test('C6 — marqueur SURVIVANT après reprise « réussie » : BLOQUÉ',
        () async {
      await _amorcageReel(dossier.path).executer();
      final depot = PontElo.instance.depotPourSauvegarde!;
      const cheminFantome = '/data/restauration_suspendue.ptg';
      await depot.ecrireMeta(kMetaRestaurationEnCours, cheminFantome);

      final verdict = await AmorcageRestauration(
        ouvreur: () => PontElo.instance.ouvrir(racineForcee: dossier.path),
        // Le service prétend avoir tout repris…
        reprise: () async => _bilan(
          resultat: const ResultatReprise(
            action: ResultatReprise.actionControlesRejoues,
            instantane: cheminFantome,
            detail: 'contrôles rejoués',
          ),
        ),
      ).executer();

      // …mais l'état ne le confirme pas.
      expect(verdict.etat, EtatAmorcage.bloque,
          reason: 'la décision se prend sur l\'état RELU, pas sur la réponse '
              'du service');
      expect(verdict.motif, 'suspendu_persistant');
      expect(verdict.suspendu, cheminFantome);
      expect(verdict.autoriseFonctionnementNormal, isFalse);
    });

    test('C7 — retour arrière annoncé mais ÉCHOUÉ : BLOQUÉ', () async {
      await _amorcageReel(dossier.path).executer();

      final verdict = await AmorcageRestauration(
        ouvreur: () => PontElo.instance.ouvrir(racineForcee: dossier.path),
        reprise: () async => _bilan(
          resultat: const ResultatReprise(
            action: ResultatReprise.actionAnnulee,
            instantane: '/data/x.ptg',
            detail: 'retour arrière tenté',
            annulation: _annulationEchouee,
          ),
        ),
      ).executer();

      expect(verdict.etat, EtatAmorcage.bloque);
      expect(verdict.motif, 'retour_arriere_echoue');
      expect(verdict.erreur, contains('lecture seule'));
    });

    test('C8 — action inconnue : BLOQUÉE, jamais supposée bénigne', () async {
      await _amorcageReel(dossier.path).executer();

      final verdict = await AmorcageRestauration(
        ouvreur: () => PontElo.instance.ouvrir(racineForcee: dossier.path),
        reprise: () async => _bilan(
          resultat: const ResultatReprise(
            action: 'action_non_prevue_par_le_contrat',
            instantane: '/data/x.ptg',
            detail: 'inconnue',
          ),
        ),
      ).executer();

      expect(verdict.etat, EtatAmorcage.bloque);
      expect(verdict.motif, 'action_non_reconnue');
    });

    test('C9 — incohérence constatée puis retour arrière RÉUSSI : RÉCUPÉRÉ',
        () async {
      await _amorcageReel(dossier.path).executer();

      final verdict = await AmorcageRestauration(
        ouvreur: () => PontElo.instance.ouvrir(racineForcee: dossier.path),
        reprise: () async => _bilan(
          resultat: const ResultatReprise(
            action: ResultatReprise.actionIncoherence,
            instantane: '/data/x.ptg',
            detail: 'contrôles en échec, retour arrière appliqué',
            annulation: _annulationReussie,
            controles: <String>['clé critique PERDUE : elo_ratings'],
          ),
        ),
      ).executer();

      expect(verdict.etat, EtatAmorcage.recupere);
      expect(verdict.motif, 'incoherence_annulee');
      expect(verdict.autoriseFonctionnementNormal, isTrue);
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  //  D — CONSERVATION DES PREUVES SUR ÉCHEC
  // ══════════════════════════════════════════════════════════════════════

  group('D — l\'échec ne détruit aucune preuve nécessaire à la récupération',
      () {
    test('D1 — après un blocage, l\'instantané et le journal subsistent',
        () async {
      await _amorcageReel(dossier.path).executer();
      final depot = PontElo.instance.depotPourSauvegarde!;
      final transaction = TransactionGlobale(
        depot: depot,
        dossierTemp: '${dossier.path}/temp',
        dossierBase: dossier.path,
        versionLocale: '9.94',
      );
      final instantane = await transaction.capturer(nom: 'amorcage_d1');

      // Marqueur pointant un instantané ALTÉRÉ : la reprise ne peut pas
      // l'utiliser, donc elle échoue — et doit laisser le fichier en place.
      final f = File(instantane.chemin);
      await f.writeAsString('conteneur volontairement illisible', flush: true);
      await depot.ecrireMeta(kMetaRestaurationEnCours, instantane.chemin);

      final verdict = await _amorcageReel(dossier.path).executer();
      expect(verdict.etat, EtatAmorcage.bloque);

      expect(f.existsSync(), isTrue,
          reason: 'le conteneur est la preuve de ce qui a été tenté : sa '
              'suppression rendrait tout diagnostic impossible');
      expect(await f.readAsString(), 'conteneur volontairement illisible');

      final journal =
          await depot.journalDeLOperation('reprise_restauration');
      expect(journal, isNotEmpty,
          reason: 'une reprise qui échoue doit être TRACÉE, pas silencieuse');
    });

    test('D2 — aucune donnée métier n\'est supprimée par un amorçage bloqué',
        () async {
      await _amorcageReel(dossier.path).executer();
      final depot = PontElo.instance.depotPourSauvegarde!;
      await depot.ecrireMeta('meta_temoin', 'conservée');
      await depot.ecrireMeta(kMetaRestaurationEnCours, '/absent/x.ptg');

      final verdict = await _amorcageReel(dossier.path).executer();
      expect(verdict.etat, EtatAmorcage.bloque);

      expect(await depot.lireMeta('meta_temoin'), 'conservée',
          reason: 'un blocage n\'autorise aucune suppression de donnée');
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  //  E — STRUCTURE DE main.dart (garde anti-régression)
  // ══════════════════════════════════════════════════════════════════════

  group('E — main.dart : ordre réel et consommation du verdict', () {
    late String source;
    late String code;

    setUp(() {
      source = File('lib/main.dart').readAsStringSync();
      code = _sansCommentaires(source);
    });

    /// Position de la première occurrence de [aiguille] dans le CODE.
    ///
    /// ⚠️ La recherche se fait sur [code], pas sur [source] : un `main.dart`
    ///    qui EXPLIQUE la correction en commentaire ne doit pas être confondu
    ///    avec un `main.dart` qui l'APPLIQUE. Ce fichier teste un ordre
    ///    d'exécution, pas une intention.
    int pos(String aiguille) {
      final i = code.indexOf(aiguille);
      expect(i, greaterThanOrEqualTo(0),
          reason: '« $aiguille » est introuvable dans le code de lib/main.dart '
              '(hors commentaires) : le garde de structure ne peut pas conclure');
      return i;
    }

    test('E1 — la décision d\'amorçage précède TOUS les consommateurs', () {
      final amorcage = pos('await AmorcageRestauration.instance.executer()');

      expect(amorcage, lessThan(pos('await AlertService.init()')));
      expect(amorcage, lessThan(pos('await IaMemoryService.init()')));
      expect(amorcage, lessThan(pos('IaArchiveService.instance.charger()')));
      expect(amorcage, lessThan(pos('ArriveeOfficielleService.instance')));
      expect(amorcage, lessThan(pos('await EloService.init()')));
      expect(amorcage, lessThan(pos('CoordinationSurveillanceElo')));
      expect(amorcage, lessThan(pos('DataRefreshService.init()')));
      // LOT 4 / A36 : une seule exception pré-amorçage est légitime :
      // l'écran autonome de refus d'admission. Il ne consomme AUCUNE
      // donnée et sort immédiatement. Vérifier le bloc réel intégralement
      // plutôt que tolérer arbitrairement un premier runApp quelconque.
      // Les sept assertions sur les consommateurs ci-dessus restent intactes.
      final debut = pos('void main() async {');
      final debutVerdict = pos('final VerdictAmorcage verdict =');
      String compact(String texte) =>
          texte.replaceAll(RegExp(r'\s+'), ' ');
      expect(compact(code.substring(debut, debutVerdict)).trim(),
          compact('''
void main() async {
 WidgetsFlutterBinding.ensureInitialized();
 if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
   try {
     final autorise = await const MethodChannel(
             'com.racepredictor.predict/permissions')
         .invokeMethod<bool>('attendreMoteurGains');
     if (autorise != true) throw StateError('Moteur non autorisé');
   } catch (e) {
     debugPrint('[A36] démarrage refusé : \$e');
     runApp(const MaterialApp(builder: cadreAdaptatif, home: Scaffold(body: SafeArea(
       child: Center(child: SingleChildScrollView(
         child: Text('Stockage indisponible. Fermez puis rouvrez l’application.')))))));
     return;
   }
 }
''').trim(),
          reason: 'Avant amorçage : admission exclusive obligatoire ; '
              'seul le message autonome de refus suivi du return est permis.');
      final avantAmorcage = code.substring(0, amorcage);
      expect(RegExp(r'\brunApp\s*\(').allMatches(avantAmorcage).length, 1,
          reason: 'Aucun autre runApp avant amorçage, y compris hors main.');
      expect(code.indexOf('runApp(', pos('runApp(') + 'runApp('.length),
          greaterThan(amorcage),
          reason: 'Tout autre rendu, récupération comprise, suit l’amorçage.');
      expect(amorcage, lessThan(pos('runApp(const PronosticHippiqueApp())')));
    });

    test('E2 — le verdict est réellement consommé, pas jeté', () {
      expect(code, contains('final VerdictAmorcage verdict ='));
      expect(code, contains('verdict.autoriseFonctionnementNormal'),
          reason: 'le verdict doit CONDITIONNER la suite, sinon la correction '
              'n\'est qu\'un commentaire de plus');
      expect(code, contains('if (!verdict.autoriseFonctionnementNormal)'));
    });

    test('E3 — main.dart ne réintroduit pas un appel muet à la reprise', () {
      final occurrences = RegExp(
        r'RepriseRestaurationService\.instance\.executerAuDemarrage\(\)',
      ).allMatches(code).length;
      expect(occurrences, 0,
          reason: 'la reprise est exécutée une seule fois, par le '
              'coordinateur ; un second appel la rejouerait après les '
              'consommateurs');
    });

    test('E4 — un blocage affiche l\'écran de récupération et sort', () {
      expect(code, contains('EcranRecuperation('));
      final blocage = pos('if (!verdict.autoriseFonctionnementNormal)');
      final retour = code.indexOf('return;', blocage);
      expect(retour, greaterThan(blocage),
          reason: 'sur blocage, `main()` doit sortir AVANT les migrations et '
              '`runApp()`');
      expect(retour, lessThan(pos('QuasiGrosParisService.instance')));
    });

    test('E5 — l\'écran de récupération ne propose aucun contournement', () {
      final ecran = _sansCommentaires(
        File('lib/screens/ecran_recuperation.dart').readAsStringSync(),
      );
      // Aucun libellé d'action ne doit offrir de sortie sans récupération.
      for (final interdit in <String>[
        'démarrer quand même',
        'Démarrer quand même',
        'Ignorer',
        'Réinitialiser',
        'Effacer',
        'Tout supprimer',
      ]) {
        expect(ecran.contains(interdit), isFalse,
            reason: '« $interdit » serait un contournement des protections');
      }
      // Le seul bouton d'action relance la même procédure.
      expect(ecran, contains('_relancer'));
      expect(ecran, contains('_amorcage.executer()'));
      // Aucune suppression de fichier ni écriture dans l'écran.
      expect(RegExp(r'\bFile\(|\.delete\(|\.writeAs').hasMatch(ecran), isFalse,
          reason: 'l\'écran de récupération ne doit rien supprimer ni écrire');
    });

    // ═══════════════════════════════════════════════════════════════════════
    //  ★ AUDIT §3 — LA SORTIE DE RÉCUPÉRATION INITIALISE RÉELLEMENT
    // ═══════════════════════════════════════════════════════════════════════
    //
    //  DÉFAUT MESURÉ AVANT CORRECTION : `EcranRecuperation` recevait
    //  `(_) => const PronosticHippiqueApp()`. Sur blocage, `main()` a déjà fait
    //  `return`, donc AUCUN service consommateur n'a été initialisé : une
    //  récupération RÉUSSIE construisait l'application normale sur des
    //  singletons vides. Les gardes ci-dessous empêchent ce retour.

    test('E6 — la sortie de récupération passe par la séquence d\'initialisation',
        () {
      // Le constructeur du widget de sortie doit exister et être celui câblé.
      expect(code, contains('_ApplicationApresRecuperation('),
          reason: 'la sortie de récupération doit initialiser les services '
              'avant d\'afficher l\'application normale');
      // ⚠️ La régression PRÉCISE : rendre directement l'application normale.
      expect(
        RegExp(r'construireApplicationNormale:\s*\(_\)\s*=>\s*const\s+'
                r'PronosticHippiqueApp\(\)')
            .hasMatch(code),
        isFalse,
        reason: 'rendre `const PronosticHippiqueApp()` directement après une '
            'récupération afficherait une application dont AUCUN service n\'a '
            'chargé ses données — c\'est le défaut mesuré',
      );
    });

    test('E7 — une SEULE définition de la séquence d\'initialisation, '
        'utilisée par les DEUX chemins', () {
      // Une définition, pas deux : la dupliquer rendrait une divergence
      // possible entre démarrage ordinaire et sortie de récupération.
      final definitions = RegExp(r'Future<void> _initialiserConsommateurs\(\)')
          .allMatches(code)
          .length;
      expect(definitions, 1,
          reason: 'la séquence doit avoir UNE définition unique ; obtenu : '
              '$definitions');

      // Appelée par le chemin ordinaire…
      expect(RegExp(r'await _initialiserConsommateurs\(\);').allMatches(code)
          .length, greaterThanOrEqualTo(2),
          reason: 'la séquence doit être appelée par le démarrage ordinaire ET '
              'par la sortie de récupération');

      // …et le corps de la fonction contient bien les initialisations
      // critiques, pas seulement son nom.
      //
      // ★ ARB-33 — `IaPersonalityService.init()` reçoit désormais un MODE
      //   explicite : il ne peut plus être un « appel muet », puisque c'est ce
      //   mode qui décide si la date d'installation peut être écrite. Le test
      //   vérifie donc l'appel AVEC son argument, et non la forme littérale
      //   d'avant. L'intention d'origine — « l'initialisation est réellement
      //   présente dans la séquence » — est préservée et renforcée : la forme
      //   attendue est plus précise, pas plus permissive.
      for (final service in <String>[
        'await AlertService.init()',
        'await IaMemoryService.init()',
        'await EloService.init()',
      ]) {
        expect(code, contains(service),
            reason: '« $service » doit figurer dans la séquence d\'init');
      }
      expect(
        code,
        contains('await IaPersonalityService.init(mode: modePersonnalite)'),
        reason: 'la personnalité doit être initialisée AVEC son mode '
            'explicite (ARB-33) — un appel sans mode serait un appel muet',
      );

      // ★ ARB-36 — LE MODE NE PEUT PLUS VENIR DU CRITÈRE « PREFS VIDE ».
      //   Ce critère a été définitivement rejeté (faux dès qu'une écriture
      //   antérieure a eu lieu, indistinguable d'une sauvegarde vide, sans
      //   survie à une interruption ou à un rollback). Il est donc remplacé
      //   par `IdentificationInstallation.identifier()`, et le test vérifie
      //   les DEUX côtés : le nouveau mécanisme est présent, l'ancien a
      //   disparu. Un test qui ne vérifierait que la présence ne prouverait
      //   pas le remplacement.
      expect(
        code,
        contains('IdentificationInstallation.identifier('),
        reason: 'ARB-36 : l\'identification de première installation doit '
            'passer par le module dédié, seul à consulter le contexte de '
            'démarrage et le résultat de reprise avant toute inférence',
      );
      expect(
        code,
        isNot(contains('prefsAmorcage.getKeys().isEmpty')),
        reason: 'ARB-36 : le critère « magasin totalement vide » est '
            'DÉFINITIVEMENT rejeté — il ne doit plus subsister dans main.dart',
      );
      // Et le mode doit être calculé à partir d'une ISSUE EXPLICITE, jamais
      // d'un booléen implicite : `IssueInstallation.premiereInstallation` est
      // le SEUL cas qui autorise l'écriture de la date (ARB-36).
      expect(code, contains('IssueInstallation.premiereInstallation'),
          reason: 'le mode de première installation doit reposer sur une '
              'issue explicite et nommée, pas sur une supposition');
    });

    test('E8 — l\'initialisation après récupération est GARDÉE contre le '
        'double appel et n\'affiche pas l\'application si elle échoue', () {
      final app = _sansCommentaires(
        File('lib/main.dart').readAsStringSync(),
      );
      // Un garde d'exécution unique : sans lui, chaque rebuild relancerait
      // l'initialisation (rechargements disque, minuteurs en double).
      expect(app, contains('if (_lancee || !mounted) return;'),
          reason: 'la séquence doit être exécutée EXACTEMENT UNE FOIS');
      // L'application n'est rendue qu'APRÈS succès.
      expect(app, contains('if (_terminee) return const PronosticHippiqueApp();'),
          reason: 'l\'application normale ne doit être affichée qu\'une fois '
              'l\'initialisation terminée');
      // En cas d'échec, le message est posé et l'application n'est pas rendue.
      // ⚠️ La mesure porte sur la BRANCHE D'ERREUR elle-même, pas sur tout le
      //    fichier : `return const PronosticHippiqueApp();` existe légitimement
      //    dans `build` (après succès). Une première version de ce test
      //    cherchait la chaîne dans TOUT le code situé après la branche
      //    d'erreur — elle trouvait donc celle de `build` et produisait un faux
      //    échec. La garde est resserrée sur l'intervalle de la branche.
      final erreurIdx = app.indexOf('setState(() => _erreur');
      expect(erreurIdx, greaterThanOrEqualTo(0));
      final finBranche = app.indexOf('}\n  }', erreurIdx);
      expect(finBranche, greaterThan(erreurIdx),
          reason: 'la branche d\'erreur doit être délimitée');
      final brancheErreur = app.substring(erreurIdx, finBranche);
      expect(
        brancheErreur.contains('PronosticHippiqueApp'),
        isFalse,
        reason: 'une initialisation échouée ne doit JAMAIS mener à '
            'l\'application normale',
      );
    });

    test('E9 — le blocage ne supprime aucune preuve et n\'initialise rien', () {
      // Sur blocage, `main()` sort AVANT `_initialiserConsommateurs()`.
      final blocage = pos('if (!verdict.autoriseFonctionnementNormal)');
      final retour = code.indexOf('return;', blocage);
      final init = pos('await _initialiserConsommateurs();');
      expect(init, greaterThan(retour),
          reason: 'aucun consommateur ne doit être initialisé sur un état non '
              'établi — c\'était le défaut d\'ordre corrigé au §9');
    });
  });
}

/// Retire les lignes de commentaire d'un source Dart.
///
/// Volontairement simple : ne traite que les lignes dont le premier caractère
/// non blanc ouvre un commentaire `//` ou `///`. Suffisant pour distinguer
/// « le code fait X » de « le commentaire parle de X », qui est la seule
/// confusion que ces tests doivent éviter.
String _sansCommentaires(String src) {
  final buffer = StringBuffer();
  for (final ligne in src.split('\n')) {
    if (ligne.trimLeft().startsWith('//')) continue;
    buffer.writeln(ligne);
  }
  return buffer.toString();
}
