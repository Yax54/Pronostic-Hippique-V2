// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 1 — ★ ARB-40 §5 — PORTÉE, EXPIRATION ET USURPATION DU
//  JETON DE SUSPENSION
//
//  ══ CE QUE CE FICHIER DOIT DÉMONTRER, ET POURQUOI IL N'EXISTAIT PAS ═══════
//
//    `cf7e0fa` a rendu l'expiration RÉELLE (génération de période) et a rendu
//    observable l'issue des opérations internes. Mais AUCUN test ne mesurait
//    ces deux propriétés : le code était corrigé sans preuve comportementale.
//    Une correction sans contre-épreuve n'existe pas dans cette checklist.
//
//    Les quatre propriétés exigées, et leur contre-épreuve :
//      A. le jeton est LIMITÉ à l'opération autorisée ;
//      B. il ne peut PAS être réutilisé après expiration ;
//      C. un jeton ÉTRANGER ne bénéficie d'aucune autorisation ;
//      D. une opération ASYNCHRONE DIFFÉRÉE héritant d'un ancien contexte de
//         zone ne peut ni écrire ni refermer une nouvelle période critique.
//
//  ⚠️ CE QUI N'EST PAS PROUVÉ ICI : le comportement sur un appareil Android
//     réel. Tout est mesuré sur la coordination en mémoire, sans E/S.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/coordination_restauration.dart';

CoordinationRestauration get _coord => CoordinationRestauration.instance;

/// Exécute [action] dans le périmètre de restauration porté par [jeton], en
/// refermant TOUJOURS la période — comme le fait la production.
Future<T> _dansPerimetre<T>({
  required JetonSuspension jeton,
  required Future<T> Function() action,
}) =>
    _coord.ouvrirPerimetreDeRestauration<T>(jeton: jeton, action: action);

/// Appelle la porte de production avec le jeton hérité de la zone courante.
///
/// ⚠️ `jeton: null` VOLONTAIREMENT : c'est exactement ce que fait une
///    restauration interne du chemin JSON (`QGP.importerDepuisBackup` sans
///    argument). La porte doit alors substituer le jeton de la zone.
Future<ResultatOperationInterne> _operationInterneSansJetonExplicite(
    {required String nom}) =>
    _coord.executerOperationInterneObservable(
      operation: nom,
      jeton: null,
      action: () async {},
      controle: () async => null,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    _coord.reinitialiserPourTest();
  });

  tearDown(() {
    _coord.reinitialiserPourTest();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  GROUPE A — PORTÉE : le jeton ne vaut que pour SON opération
  // ═══════════════════════════════════════════════════════════════════════
  group('A — portée du jeton', () {
    test('A1 — le jeton ouvre la porte pour l\'opération qu\'il autorise',
        () async {
      final jeton = await _coord.suspendre(motif: 'A1');

      final res = await _dansPerimetre(
        jeton: jeton,
        action: () => _operationInterneSansJetonExplicite(nom: 'A1.interne'),
      );

      expect(res.issue, IssueOperationInterne.appliquee,
          reason: '★ le propriétaire de la période DOIT pouvoir écrire, sinon '
              'la restauration ne restaurerait rien (défaut T13)');
      expect(res.appliquee, isTrue);

      _coord.reparer(jeton);
    });

    test('A2 — CONTRE-ÉPREUVE : HORS du périmètre, la MÊME opération est '
        'REFUSÉE pendant la période critique', () async {
      final jeton = await _coord.suspendre(motif: 'A2');

      // MÊME appel, mais exécuté hors de la zone portant le jeton : c'est un
      // producteur ordinaire du point de vue de la porte.
      final res = await _operationInterneSansJetonExplicite(nom: 'A2.hors');

      expect(res.issue, IssueOperationInterne.refusee,
          reason: '★ sans le périmètre, aucun jeton n\'est hérité : la porte '
              'doit refuser, sinon la portée ne serait pas limitée');
      expect(res.appliquee, isFalse);
      expect(_coord.nbRefus, greaterThan(0),
          reason: 'le refus doit être COMPTÉ, pas seulement contourné');

      _coord.reparer(jeton);
    });

    test('A3 — le périmètre ne fuit pas hors de son bloc : après lui, la même '
        'opération est de nouveau refusée', () async {
      final jeton = await _coord.suspendre(motif: 'A3');

      final dedans = await _dansPerimetre(
        jeton: jeton,
        action: () => _operationInterneSansJetonExplicite(nom: 'A3.dedans'),
      );
      final dehors = await _operationInterneSansJetonExplicite(nom: 'A3.apres');

      expect(dedans.appliquee, isTrue);
      expect(dehors.issue, IssueOperationInterne.refusee,
          reason: '★ `runZoned` ne doit pas laisser le jeton dans la zone de '
              'l\'appelant : la portée est le BLOC, pas le reste du programme');

      _coord.reparer(jeton);
    });

    test('A4 — un producteur ordinaire reste refusé pendant la période, même '
        's\'il connaît l\'existence du mécanisme', () async {
      final jeton = await _coord.suspendre(motif: 'A4');

      await _coord.executerOperationInterne<void>(
        operation: 'A4.producteur',
        jeton: null,
        action: () async => fail(
            'la mutation NE DOIT PAS avoir lieu : la porte devait refuser'),
        lorsqueRefuse: () {},
      );
      // `Future<void>` : rien à lire. Ce qui compte est que l'action ci-dessus
      // n'ait PAS été atteinte — le `fail` n'est jamais levé.
      expect(_coord.demanderAutorisationEcriture(), isFalse,
          reason: '★ l\'écriture ordinaire est refusée en parallèle');

      _coord.reparer(jeton);
      expect(_coord.demanderAutorisationEcriture(), isTrue,
          reason: 'période refermée ⇒ les producteurs écrivent de nouveau');
      _coord.terminerEcriture();
    });

    test('A5 — la réentrance LÉGITIME reste possible : deux opérations '
        'internes imbriquées dans le MÊME périmètre', () async {
      final jeton = await _coord.suspendre(motif: 'A5');

      final res = await _dansPerimetre(
        jeton: jeton,
        action: () async {
          final a = await _operationInterneSansJetonExplicite(nom: 'A5.a');
          final b = await _dansPerimetre(
            jeton: jeton,
            action: () => _operationInterneSansJetonExplicite(nom: 'A5.b'),
          );
          return <ResultatOperationInterne>[a, b];
        },
      );

      expect(res[0].appliquee, isTrue, reason: 'QGP/Repo (1er niveau)');
      expect(res[1].appliquee, isTrue,
          reason: '★ imbrication dans le MÊME jeton : autorisée sans fermer '
              'la protection des autres producteurs');

      _coord.reparer(jeton);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  GROUPE B — EXPIRATION : un jeton refermé ne vaut plus rien
  // ═══════════════════════════════════════════════════════════════════════
  group('B — expiration du jeton', () {
    test('B1 — après `reparer()`, le jeton n\'est plus actif', () async {
      final jeton = await _coord.suspendre(motif: 'B1');
      expect(jeton.estActif, isTrue);

      _coord.reparer(jeton);

      expect(jeton.estActif, isFalse,
          reason: '★ l\'expiration doit être OBSERVABLE sur le jeton lui-même, '
              'pas seulement déduite de l\'état global');
      expect(_coord.etat, EtatCoordination.disponible);
    });

    test('B2 — ★ CONTRE-ÉPREUVE DÉCISIVE : un jeton PÉRIMÉ ne redevient PAS '
        'actif quand une NOUVELLE période s\'ouvre', () async {
      final perime = await _coord.suspendre(motif: 'B2.ancienne');
      _coord.reparer(perime);
      expect(perime.estActif, isFalse);

      // Une AUTRE opération ouvre une nouvelle période.
      final nouveau = await _coord.suspendre(motif: 'B2.nouvelle');

      // ⚠️ C'EST LA MESURE QUI COMPTE : avec l'ancienne implémentation
      //    (`estActif => _coordination._suspendu`), cette ligne répondait
      //    `true` — le jeton périmé se croyait vivant parce qu'UNE période
      //    était ouverte, n'importe laquelle.
      expect(perime.estActif, isFalse,
          reason: '★ un jeton périmé doit rester PÉRIMÉ : son autorisation ne '
              'se réactive pas parce qu\'un tiers a ouvert une période');
      expect(perime.estDeLaPeriodeCourante, isFalse);
      expect(nouveau.estActif, isTrue);
      expect(nouveau.estDeLaPeriodeCourante, isTrue);

      _coord.reparer(nouveau);
    });

    test('B3 — un jeton périmé n\'ouvre plus la porte, même si une période '
        'est ouverte par un autre', () async {
      final perime = await _coord.suspendre(motif: 'B3.ancienne');
      _coord.reparer(perime);
      final actuel = await _coord.suspendre(motif: 'B3.actuelle');

      // On demande explicitement l'autorisation avec le jeton PÉRIMÉ.
      final res = await _coord.executerOperationInterneObservable(
        operation: 'B3.perime',
        jeton: perime,
        action: () async {},
        controle: () async => null,
      );

      expect(res.issue, IssueOperationInterne.refusee,
          reason: '★ jeton explicite mais périmé ⇒ REFUS, exactement comme '
              'l\'absence de jeton');

      _coord.reparer(actuel);
    });

    test('B4 — un jeton périmé ne peut PAS refermer la période d\'un autre',
        () async {
      final perime = await _coord.suspendre(motif: 'B4.ancienne');
      _coord.reparer(perime);
      final actuel = await _coord.suspendre(motif: 'B4.actuelle');

      // ⚠️ AVANT `cf7e0fa`, cet appel fermait la période ouverte SANS regarder
      //    le jeton : la protection tombait au milieu de l'opération en cours.
      _coord.reparer(perime);

      expect(_coord.etat, EtatCoordination.suspendu,
          reason: '★ la période de l\'AUTRE opération doit rester OUVERTE : un '
              'jeton périmé ne referme rien');
      expect(actuel.estActif, isTrue);

      _coord.reparer(actuel);
      expect(_coord.etat, EtatCoordination.disponible);
    });

    test('B5 — `suspendre()` refuse une seconde ouverture simultanée', () async {
      final jeton = await _coord.suspendre(motif: 'B5');

      await expectLater(
        () => _coord.suspendre(motif: 'B5.bis'),
        throwsA(isA<StateError>()),
        reason: '★ deux périodes simultanées ne peuvent pas partager la même '
            'mémoire : on refuse, on ne réécrit pas',
      );

      _coord.reparer(jeton);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  GROUPE C — JETON ÉTRANGER : recouvrement refusé
  // ═══════════════════════════════════════════════════════════════════════
  group('C — jeton étranger', () {
    test('C1 — un périmètre déjà ouvert par un AUTRE jeton actif est REFUSÉ',
        () async {
      final jetonA = await _coord.suspendre(motif: 'C1');
      // Un second jeton de la MÊME période (donc actif) mais d'identité DIFFÉRENTE.
      final jetonB = _coord.jetonDeTestPourLaPeriodeCourante();

      expect(jetonB.estActif, isTrue,
          reason: 'il désigne bien la période courante');

      await expectLater(
        () => _dansPerimetre(
          jeton: jetonA,
          action: () => _dansPerimetre(
            jeton: jetonB,
            action: () async => fail('ne doit pas être atteint'),
          ),
        ),
        throwsA(isA<StateError>()),
        reason: '★ deux opérations ne peuvent pas PARTAGER le périmètre de '
            'l\'une d\'elles : recouvrir un jeton par un autre est refusé',
      );

      _coord.reparer(jetonA);
    });

    test('C2 — CONTRE-ÉPREUVE : le MÊME jeton peut se réimbriquer sans lever',
        () async {
      final jeton = await _coord.suspendre(motif: 'C2');

      final res = await _dansPerimetre(
        jeton: jeton,
        action: () async {
          // Même jeton ⇒ simple imbrication, PAS un recouvrement.
          return _dansPerimetre(
            jeton: jeton,
            action: () => _operationInterneSansJetonExplicite(nom: 'C2'),
          );
        },
      );

      expect(res.appliquee, isTrue,
          reason: '★ la réentrance légitime ne doit pas être cassée par le '
              'refus de recouvrement');

      _coord.reparer(jeton);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  GROUPE D — OPÉRATION DIFFÉRÉE héritant d'un ancien contexte de zone
  // ═══════════════════════════════════════════════════════════════════════
  group('D — opération différée héritant d\'un ancien contexte', () {
    test('D1 — ★ une tâche DÉMARRÉE dans le périmètre puis exécutée APRÈS sa '
        'fermeture ne peut plus écrire', () async {
      final jeton = await _coord.suspendre(motif: 'D1');
      final declencheur = Completer<void>();

      // La tâche est CRÉÉE dans la zone portant le jeton : elle en hérite.
      // Mais elle ATTEND, et n'exécutera son action qu'après la fermeture.
      final differee = _dansPerimetre(
        jeton: jeton,
        action: () async {
          await declencheur.future; // suspendue ici
          var aEcrit = false;
          final r = await _coord.executerOperationInterneObservable(
            operation: 'D1.differee',
            jeton: null, // hérite du jeton PÉRIMÉ de la zone
            action: () async => aEcrit = true,
            controle: () async => null,
          );
          return <String, dynamic>{'res': r, 'aEcrit': aEcrit};
        },
      );

      // La période se referme AVANT que la tâche ne reprenne.
      _coord.reparer(jeton);
      expect(jeton.estActif, isFalse);
      expect(_coord.etat, EtatCoordination.disponible);

      // Maintenant seulement, la tâche reprend.
      declencheur.complete();
      final sortie = await differee;

      final res = sortie['res'] as ResultatOperationInterne;
      // ⚠️ ICI LA PÉRIODE EST FERMÉE : la porte laisse donc passer, en tant que
      //    PRODUCTEUR ORDINAIRE. C'est le comportement VOULU (`executer
      //    OperationInterne` : « si aucune période n'est ouverte, le
      //    comportement est celui d'un producteur ordinaire »).
      //
      //    ⚠️ CE QUI EST DÉMONTRÉ ICI N'EST DONC PAS « elle est refusée », mais
      //       « elle n'a bénéficié d'AUCUNE autorisation de restauration » :
      //       le jeton périmé hérité ne lui a rien ouvert. La contre-épreuve
      //       D2 démontre, elle, le REFUS lorsque la période d'un AUTRE est
      //       ouverte — c'est là que l'usurpation serait possible.
      expect(sortie['aEcrit'], isTrue,
          reason: 'période fermée ⇒ producteur ordinaire : l\'écriture est '
              'normale, aucune protection n\'est active');
      expect(jeton.estActif, isFalse,
          reason: '★ le jeton hérité est PÉRIMÉ : il n\'a ouvert aucune porte');
      expect(res.issue, IssueOperationInterne.appliquee);
      expect(res.absorbee, isFalse);
    });

    test('D2 — ★ CONTRE-ÉPREUVE DÉCISIVE : la même tâche différée, exécutée '
        'pendant qu\'une AUTRE période est ouverte, est REFUSÉE', () async {
      final ancien = await _coord.suspendre(motif: 'D2.ancienne');
      final declencheur = Completer<void>();

      final differee = _dansPerimetre(
        jeton: ancien,
        action: () async {
          await declencheur.future;
          var aEcrit = false;
          final r = await _coord.executerOperationInterneObservable(
            operation: 'D2.differee',
            jeton: null,
            action: () async => aEcrit = true,
            controle: () async => null,
          );
          return <String, dynamic>{'res': r, 'aEcrit': aEcrit};
        },
      );

      _coord.reparer(ancien);

      // ⚠️ LE POINT DE LA CONTRE-ÉPREUVE : une NOUVELLE période est ouverte
      //    par un autre avant que la tâche différée ne reprenne. C'est le
      //    scénario exact où l'ancienne implémentation laissait passer : le
      //    jeton périmé se croyait actif parce qu'UNE période était ouverte.
      final nouveau = await _coord.suspendre(motif: 'D2.nouvelle');

      declencheur.complete();
      final sortie = await differee;

      final res = sortie['res'] as ResultatOperationInterne;
      expect(sortie['aEcrit'], isFalse,
          reason: '★ la tâche différée NE DOIT PAS écrire : son jeton est '
              'périmé, la période ouverte ne lui appartient pas');
      expect(res.issue, IssueOperationInterne.refusee,
          reason: '★ elle est traitée comme un producteur ordinaire pendant la '
              'période d\'un autre — c\'est la garantie anti-usurpation');

      _coord.reparer(nouveau);
    });

    test('D3 — une tâche différée ne peut pas REFERMER la nouvelle période',
        () async {
      final ancien = await _coord.suspendre(motif: 'D3.ancienne');
      final declencheur = Completer<void>();

      final differee = Future<void>(() async {
        await declencheur.future;
        // Elle tente de refermer avec le jeton hérité de son ANCIENNE période.
        _coord.reparer(ancien);
      });

      _coord.reparer(ancien);
      final nouveau = await _coord.suspendre(motif: 'D3.nouvelle');

      declencheur.complete();
      await differee;

      expect(_coord.etat, EtatCoordination.suspendu,
          reason: '★ la période du NOUVEAU propriétaire doit survivre à la '
              'tentative de fermeture par un jeton périmé');
      expect(nouveau.estActif, isTrue);

      _coord.reparer(nouveau);
      expect(_coord.etat, EtatCoordination.disponible);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  GROUPE E — CONSOMMATION : l'issue rendue est-elle crédible ?
  // ═══════════════════════════════════════════════════════════════════════
  group('E — consommation effective des résultats', () {
    test('E1 — une opération aboutie rend `appliquee`', () async {
      final res = await _coord.executerOperationInterneObservable(
        operation: 'E1',
        jeton: null,
        action: () async {},
        controle: () async => null,
      );
      expect(res.appliquee, isTrue);
      expect(res.absorbee, isFalse);
      expect(res.nonAboutie, isFalse);
    });

    test('E2 — ★ CONTRE-ÉPREUVE : le contrôle d\'application DÉTECTE une '
        'application partielle malgré l\'absence de toute exception', () async {
      // L'action ne lève PAS, mais l'état attendu n'est pas là. C'est
      // exactement ce que produit un `try/catch` qui avale l'exception.
      final res = await _coord.executerOperationInterneObservable(
        operation: 'E2',
        jeton: null,
        action: () async {
          // aucune levée, aucune donnée appliquée
        },
        controle: () async => 'signaux : 2 attendu(s), 0 présent(s)',
      );

      expect(res.appliquee, isFalse,
          reason: '★ « aucune exception remontée » N\'EST PAS « application '
              'réussie » : c\'est le faux succès que ce contrôle ferme');
      expect(res.absorbee, isTrue,
          reason: 'l\'absence de levée alors que le contrat n\'est pas rempli '
              'EST la signature d\'une exception absorbée');
      expect(res.ecart, contains('0 présent'));
      expect(res.nonAboutie, isTrue);
    });

    test('E3 — une action qui LÈVE rend `echouee`, jamais `appliquee`',
        () async {
      final res = await _coord.executerOperationInterneObservable(
        operation: 'E3',
        jeton: null,
        action: () async => throw StateError('panne interne'),
        controle: () async => fail('le contrôle ne doit pas être appelé sur une levée'),
      );

      expect(res.issue, IssueOperationInterne.echouee);
      expect(res.appliquee, isFalse);
      expect(res.erreur, contains('panne interne'));
    });

    test('E4 — ★ CONTRE-ÉPREUVE : un REFUS ne consulte PAS le contrôle '
        'd\'application', () async {
      final jeton = await _coord.suspendre(motif: 'E4');

      var controleAppele = false;
      final res = await _coord.executerOperationInterneObservable(
        operation: 'E4',
        jeton: null, // hors périmètre ⇒ refus
        action: () async => fail('ne doit pas être atteint'),
        controle: () async {
          controleAppele = true;
          return null;
        },
      );

      expect(res.issue, IssueOperationInterne.refusee);
      expect(controleAppele, isFalse,
          reason: '★ un refus n\'a rien appliqué : confronter un état attendu à '
              'un état jamais appliqué décrirait un écart trompeur, dont la '
              'cause réelle serait le refus');

      _coord.reparer(jeton);
    });

    test('E5 — l\'issue d\'un refus est DISTINCTE de celle d\'un échec',
        () async {
      final jeton = await _coord.suspendre(motif: 'E5');
      final refus = await _coord.executerOperationInterneObservable(
        operation: 'E5.refus',
        jeton: null,
        action: () async {},
        controle: () async => null,
      );
      _coord.reparer(jeton);

      final echec = await _coord.executerOperationInterneObservable(
        operation: 'E5.echec',
        jeton: null,
        action: () async => throw StateError('boum'),
        controle: () async => null,
      );

      expect(refus.issue, IssueOperationInterne.refusee);
      expect(echec.issue, IssueOperationInterne.echouee);
      expect(refus.issue, isNot(echec.issue),
          reason: '★ un refus n\'a RIEN touché, un échec a TOUT tenté : les '
              'confondre ferait affirmer « rien n\'a changé » sans preuve');
    });
  });
}
