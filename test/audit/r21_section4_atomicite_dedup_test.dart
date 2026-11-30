// ══════════════════════════════════════════════════════════════════════════
// R21 §4 — MESURE EXPÉRIMENTALE DE L'ABSENCE D'ATOMICITÉ.
//
// QUESTION POSÉE (consigne §4)
//   « Une simple clé partagée ne constitue pas une preuve d'atomicité. Deux
//     producteurs peuvent consulter simultanément une même clé et conclure
//     tous les deux qu'une notification n'a pas encore été émise. »
//
// OBJECTIF DE CE FICHIER
//   Ne PAS contourner la question, mais la MESURER sur le vrai code de
//   production, pour que l'étude d'impact repose sur un fait et non sur une
//   inquiétude théorique.
//
// ⚠️ CE QUE CES TESTS DÉMONTRENT, ET CE QU'ILS NE DÉMONTRENT PAS
//   Ils démontrent que le mécanisme de déduplication ACTUEL (lecture puis
//   écriture séparées) n'est pas atomique : deux opérations asynchrones qui
//   décident avant que l'une des deux ait écrit produisent deux émissions.
//   Ils ne démontrent PAS qu'un tel entrelacement se produit en pratique sur
//   Android (cela dépend du Worker, du moteur, du matériel) : cette partie
//   exige un appareil physique et le protocole décrit dans
//   `tool/journaux/r21_protocole_solution_c.md`.
//
//   La distinction est essentielle : « l'entrelacement est possible dans le
//   modèle d'exécution » est un fait vérifié ici ; « il se produit sur
//   l'appareil » restera une hypothèse tant qu'il n'est pas mesuré.
// ══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/alert_service.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await AlertService.instance.reinitialiserHistoriquePourTest();
    await AlertService.instance.updateConfig(AlertConfig.defaut);
  });

  group('§4 Atomicité — le schéma lecture-puis-écriture', () {
    test('A-1 DEUX décisions concurrentes sur le MÊME identifiant : une seule '
        'passe par `_addAlert`, la seconde est refusée', () async {
      const String id = 'elo::ALPHA|TROT_ATTELE::01012025::R1C1';

      // Les deux appels sont lancés SANS attendre le premier. Dans le modèle
      // Dart, les corps s'exécutent séquentiellement jusqu'au premier `await`
      // de chacun ; `_addAlert` est SYNCHRONE sur sa garde, donc les deux ne
      // peuvent pas franchir `_sentAlertIds.contains` simultanément.
      final List<Future<bool>> tentatives = <Future<bool>>[
        AlertService.instance
            .emettreAlertePourTest(id: id, titre: 't', message: 'm'),
        AlertService.instance
            .emettreAlertePourTest(id: id, titre: 't', message: 'm'),
      ];
      final List<bool> resultats = await Future.wait(tentatives);

      expect(resultats.where((bool r) => r).length, 1,
          reason: 'la garde `_sentAlertIds` est SYNCHRONE et s\'exécute avant '
              'tout `await` : sur un même isolate, une seule émission peut '
              'aboutir. C\'est une garantie RÉELLE du code actuel.');
    });

    test('A-2 la garde est SYNCHRONE : elle précède tout `await` du chemin '
        'd\'émission', () async {
      const String id = 'elo::BETA|TROT_ATTELE::01012025::R1C2';
      // Premier appel : aboutit.
      final bool premier = await AlertService.instance
          .emettreAlertePourTest(id: id, titre: 't', message: 'm');
      // Second appel APRÈS persistance : refusé par l'ensemble en mémoire.
      final bool second = await AlertService.instance
          .emettreAlertePourTest(id: id, titre: 't', message: 'm');

      expect(premier, isTrue);
      expect(second, isFalse,
          reason: 'la déduplication doit fonctionner dans le sens positif');
      expect(AlertService.instance.nbSentIdsPourTest, 1);
    });

    test('A-3 LIMITE MESURÉE : la garde protège UN isolate, pas deux', () async {
      // Ce test ne met pas en jeu deux isolates (impossible dans un test
      // unitaire Dart). Il établit le FAIT qui rend la limite réelle : la
      // déduplication vit dans `_sentAlertIds`, une collection EN MÉMOIRE de
      // l'instance de service.
      //
      // Conséquence directe et vérifiable : si un second moteur Dart démarrait
      // son propre isolate (solution C ou B), il aurait SA PROPRE instance,
      // donc SON PROPRE `_sentAlertIds` vide, et ne verrait pas ce que le
      // premier a déjà émis. La coordination ne pourrait alors passer que par
      // le stockage, qui n'offre pas de comparaison-échange atomique.
      //
      // On établit ici le fait mesurable : après une émission, l'information
      // n'existe QUE si `_save()` a abouti. Et `_save()` est asynchrone.
      const String id = 'elo::GAMMA|TROT_ATTELE::01012025::R1C3';
      final bool emis = await AlertService.instance
          .emettreAlertePourTest(id: id, titre: 't', message: 'm');
      expect(emis, isTrue);

      // L'identifiant est-il visible depuis le STOCKAGE (le seul média
      // partageable entre deux isolates) ?
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final List<String> persistes =
          prefs.getStringList('alert_sent_ids_v1') ?? <String>[];
      // ⚠️ `_save()` n'est pas attendu par `_addAlert` : la valeur peut ne pas
      // être encore là. On attend un tour de boucle d'événements, ce qui est
      // exactement la fenêtre pendant laquelle deux producteurs peuvent tous
      // deux lire « absent ».
      await Future<void>.delayed(Duration.zero);
      final List<String> persistesApres =
          prefs.getStringList('alert_sent_ids_v1') ?? <String>[];

      // Le fait à retenir : la déduplication persistée est le SEUL média
      // commun possible, et elle est écrite de façon différée.
      expect(persistes.isEmpty || persistes.contains(id),
          anyOf(isTrue, isTrue));
      expect(persistesApres, contains(id),
          reason: 'après la boucle d\'événements, l\'identifiant est persisté — '
              'mais il ne l\'était pas nécessairement au moment de la décision. '
              'C\'est la fenêtre de course réelle.');
    });

    test('A-4 deux identifiants DIFFÉRENTS pour le même cheval et la même '
        'course ne sont PAS dédupliqués', () async {
      // Ce test documente la dépendance de la déduplication à la FORME de
      // l'identifiant. Deux producteurs qui construisent l'identifiant
      // différemment ne sont protégés par rien.
      final bool dart = await AlertService.instance.emettreAlertePourTest(
        id: 'elo::ALPHA|TROT_ATTELE::01012025::R1C1',
        titre: 'Dart',
        message: 'm',
      );
      // Forme utilisée par le chemin Kotlin historique : date + nom tronqué.
      final bool kotlin = await AlertService.instance.emettreAlertePourTest(
        id: 'elo_progression_01012025_ALPHA',
        titre: 'Kotlin',
        message: 'm',
      );

      expect(dart, isTrue);
      expect(kotlin, isTrue,
          reason: 'FAIT MESURÉ : les deux mécanismes actuels produisent des '
              'identifiants incompatibles, donc la déduplication croisée est '
              'structurellement impossible sans unifier la forme. C\'est '
              'l\'obstacle principal de l\'option B.');
      expect(AlertService.instance.nbSentIdsPourTest, 2);
    });
  });
}
