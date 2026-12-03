// ══════════════════════════════════════════════════════════════════════════
// R21 §10 — PREUVES DES TROIS ANOMALIES DE PRODUCTION CORRIGÉES.
//
// Ces trois anomalies ont été trouvées par les tests de chaîne ELO, mais elles
// ne sont PAS des erreurs de test : ce sont des défauts du code de production,
// démontrables sur des chemins réels (restauration de sauvegarde, rechargement,
// réinitialisation).
//
// Ce fichier ne modifie aucune règle : il vérifie que l'état chargé est FIDÈLE
// au stockage, et que la surveillance reste une PROJECTION des ratings ELO.
//
// DISTINCTION DES PREUVES (§15)
//   • Ces tests s'exécutent sur le VRAI code de production, avec le VRAI
//     SharedPreferences simulé (`setMockInitialValues`) et les VRAIS
//     singletons. Ce ne sont ni des simulations de maquette ni des prototypes.
//   • Ils ne prouvent RIEN du comportement Android réel (émission, Worker,
//     redémarrage du processus). Cette limite est explicitement reconnue.
// ══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/backup_service.dart';
import 'package:pronostic_hippique/services/elo_service.dart';
import 'package:pronostic_hippique/services/surveillance_elo_criteres.dart';
import 'package:pronostic_hippique/services/surveillance_elo_service.dart';

/// Fabrique un partant minimal pour les mises à jour ELO réelles.
ZtPartant partant({required String nom, required String numero}) => ZtPartant(
      numero: numero,
      nom: nom,
      driver: '',
      entraineur: '',
      proprietaire: '',
      gains: '',
      record: '',
      musique: '',
      cote: '',
      ageSexe: '',
    );

void main() {
  // ── Clés physiques (préfixe 'flutter.' du paquet shared_preferences) ──
  //
  // ⚠️ R21 finalisation — trois constantes ont été RETIRÉES ici :
  //    `kEloV2`, `kSurveillance`, `kSentIds`. Mesure : 1 occurrence chacune
  //    dans tout le fichier, c'est-à-dire leur seule déclaration. Aucune
  //    assertion ne les utilisait, aucun test ne dépendait d'elles.
  //    L'analyse statique les signalait comme `unused_local_variable` — trois
  //    des quatre seuls AVERTISSEMENTS du dépôt, tous introduits par R21.
  //    Les conserver « pour plus tard » aurait maintenu un avertissement
  //    permanent ; les retirer ne retire AUCUNE couverture.

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await AlertService.instance.reinitialiserHistoriquePourTest();
    await AlertService.instance.updateConfig(AlertConfig.defaut);
    await EloService.instance.executerResetComplet(() async {});
    await EloService.instance.rechargerDepuisStockage();
    await SurveillanceEloService.instance.reinitialiser();
  });

  // ══════════════════════════════════════════════════════════════════════
  //  §10.2 — EloService._charger() doit refléter le stockage, pas la RAM.
  // ══════════════════════════════════════════════════════════════════════
  group('§10.2 EloService._charger() — fidélité au stockage', () {
    test('D2-1 une entrée en RAM absente du stockage DISPARAÎT au rechargement',
        () async {
      // 1. État A : un cheval obtient un rating réel par de vraies arrivées.
      for (int i = 0; i < 6; i++) {
        await EloService.instance.mettreAJourApresArrivee(
          arrivee: <int>[1, 2, 3],
          partants: <ZtPartant>[
            partant(nom: 'ALPHA', numero: '1'),
            partant(nom: 'BETA', numero: '2'),
            partant(nom: 'GAMMA', numero: '3'),
          ],
          discipline: 'Trot Attelé',
          courseKey: 'R1C1_01012025_$i',
        );
      }
      expect(EloService.instance.nbChevauxSuivis, greaterThan(0),
          reason: 'l\'état A doit contenir au moins un rating');

      // 2. Le stockage est REMPLACÉ par un état B qui ne contient pas ALPHA.
      final Map<String, dynamic> etatB = <String, dynamic>{
        'DELTA|TROT_ATTELE': <String, dynamic>{
          'nom': 'DELTA',
          'rating': 1700.0,
          'nb': 10,
          'var': 90.0,
        },
      };
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('elo_ratings_v2', jsonEncode(etatB));
      // Le marqueur de bascule doit désigner prefs comme référence pour ce test.
      await prefs.remove('elo_registre_v3');

      // 3. Rechargement forcé — c'est exactement ce que fait une restauration.
      await EloService.instance.rechargerDepuisStockage();

      // 4. L'état chargé doit être l'état B, et RIEN d'autre.
      final Map<String, dynamic> apres =
          EloService.instance.exporterPourBackup();
      expect(apres.keys, isNot(contains('ALPHA|TROT_ATTELE')),
          reason: '§10.2 : ALPHA n\'existe plus dans le stockage, il ne doit '
              'plus exister en mémoire');
      expect(apres.keys, contains('DELTA|TROT_ATTELE'),
          reason: '§10.2 : l\'état B doit être chargé');
      expect(apres.length, 1,
          reason: '§10.2 : l\'état chargé doit être EXACTEMENT le stockage, '
              'pas une fusion avec l\'état antérieur');
    });

    test('D2-2 une lecture ILLISIBLE ne détruit pas l\'état mémoire', () async {
      // 1. État A réel en mémoire.
      for (int i = 0; i < 6; i++) {
        await EloService.instance.mettreAJourApresArrivee(
          arrivee: <int>[1, 2, 3],
          partants: <ZtPartant>[
            partant(nom: 'ALPHA', numero: '1'),
            partant(nom: 'BETA', numero: '2'),
            partant(nom: 'GAMMA', numero: '3'),
          ],
          discipline: 'Trot Attelé',
          courseKey: 'R1C1_01012025_$i',
        );
      }
      final int avant = EloService.instance.nbChevauxSuivis;
      expect(avant, greaterThan(0));

      // 2. Le stockage devient CORROMPU : JSON valide, mais aucune entrée
      //    décodable (valeurs qui ne sont pas des objets).
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('elo_ratings_v2',
          jsonEncode(<String, dynamic>{'X|PLAT': 'pas un map'}));
      await prefs.remove('elo_registre_v3');

      // 3. Rechargement.
      await EloService.instance.rechargerDepuisStockage();

      // 4. §10.2 : « une lecture corrompue ne doit pas entraîner une nouvelle
      //    perte de données ». L'état mémoire est CONSERVÉ.
      expect(EloService.instance.nbChevauxSuivis, avant,
          reason: '§10.2 : une lecture illisible ne doit pas vider la mémoire');
    });

    test('D2-3 un stockage ABSENT ne vide pas non plus la mémoire', () async {
      for (int i = 0; i < 6; i++) {
        await EloService.instance.mettreAJourApresArrivee(
          arrivee: <int>[1, 2, 3],
          partants: <ZtPartant>[
            partant(nom: 'ALPHA', numero: '1'),
            partant(nom: 'BETA', numero: '2'),
            partant(nom: 'GAMMA', numero: '3'),
          ],
          discipline: 'Trot Attelé',
          courseKey: 'R1C1_01012025_$i',
        );
      }
      final int avant = EloService.instance.nbChevauxSuivis;

      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('elo_ratings_v2');
      await prefs.remove('elo_ratings_v1');
      await prefs.remove('elo_registre_v3');

      await EloService.instance.rechargerDepuisStockage();

      expect(EloService.instance.nbChevauxSuivis, avant,
          reason: '§10.2 : « le disque est vide » n\'est pas une preuve que '
              'les ratings sont faux — les détruire serait une perte');
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  //  §10.3 — AlertService._load() doit remplacer, pas accumuler.
  // ══════════════════════════════════════════════════════════════════════
  group('§10.3 AlertService._load() — déduplication fidèle au stockage', () {
    test('D3-1 un identifiant absent du stockage ne bloque plus l\'émission',
        () async {
      final prefs = await SharedPreferences.getInstance();
      // Le stockage ne contient QUE 'autre::id'.
      await prefs.setStringList('alert_sent_ids_v1', <String>['autre::id']);

      // On recharge (chemin réel de `recharger()`).
      await AlertService.instance.recharger();

      // Un identifiant qui n'est PAS dans le stockage doit pouvoir être émis.
      final resultat = await AlertService.instance.emettreAlertePourTest(
        id: 'elo::ALPHA|TROT_ATTELE::01012025::R1C1',
        titre: 'test',
        message: 'test',
      );
      expect(resultat, isTrue,
          reason: '§10.3 : l\'identifiant n\'est pas dans le stockage, '
              'il doit donc être émissible');
    });

    test('D3-2 un identifiant PRÉSENT dans le stockage est bien refusé',
        () async {
      const String id = 'elo::ALPHA|TROT_ATTELE::01012025::R1C1';
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('alert_sent_ids_v1', <String>[id]);

      await AlertService.instance.recharger();

      final resultat = await AlertService.instance.emettreAlertePourTest(
        id: id,
        titre: 'test',
        message: 'test',
      );
      expect(resultat, isFalse,
          reason: 'la déduplication doit fonctionner dans le sens positif');
    });

    test('D3-3 deux rechargements successifs ne font pas grossir l\'ensemble',
        () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('alert_sent_ids_v1', <String>['a', 'b']);

      await AlertService.instance.recharger();
      final int taille1 = AlertService.instance.nbSentIdsPourTest;
      await AlertService.instance.recharger();
      final int taille2 = AlertService.instance.nbSentIdsPourTest;

      expect(taille1, 2, reason: 'l\'ensemble doit refléter le stockage');
      expect(taille2, 2,
          reason: '§10.3 : sans `clear()`, un second rechargement aurait '
              'accumulé — ici il doit rester fidèle au stockage');
    });

    test('D3-4 un stockage vidé (reset) vide bien l\'ensemble en mémoire',
        () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('alert_sent_ids_v1', <String>['a', 'b', 'c']);
      await AlertService.instance.recharger();
      expect(AlertService.instance.nbSentIdsPourTest, 3);

      await prefs.remove('alert_sent_ids_v1');
      await AlertService.instance.recharger();

      expect(AlertService.instance.nbSentIdsPourTest, 0,
          reason: '§10.3 : après un effacement, aucun identifiant ne doit '
              'survivre en mémoire');
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  //  §10.1 — La surveillance est une PROJECTION des ratings ELO.
  // ══════════════════════════════════════════════════════════════════════
  group('§10.1 surveillance_elo_v1 — reconstructibilité et périmètre', () {
    test('D1-1 la clé est dans le périmètre réellement sauvegardé', () async {
      final List<String> cles = BackupService.clesSauvegardeesPourTest();
      expect(cles, contains('surveillance_elo_v1'),
          reason: '§10.1 : la clé doit appartenir au périmètre sauvegardé ET '
              'réinitialisé (même constante `_toutesLesCles`)');
    });

    test(
        'D1-2 la synchronisation STRICTE retire un cheval dont les ratings '
        'ont disparu', () async {
      // 1. Un cheval éligible entre en surveillance par de vraies arrivées.
      for (int i = 0; i < 6; i++) {
        await EloService.instance.mettreAJourApresArrivee(
          arrivee: <int>[1, 2, 3],
          partants: <ZtPartant>[
            partant(nom: 'ALPHA', numero: '1'),
            partant(nom: 'BETA', numero: '2'),
            partant(nom: 'GAMMA', numero: '3'),
          ],
          discipline: 'Trot Attelé',
          courseKey: 'R1C1_01012025_$i',
        );
      }
      final Map<String, dynamic> ratings =
          EloService.instance.exporterPourBackup();
      final List<EtatEloCheval> etats = <EtatEloCheval>[];
      ratings.forEach((String cle, dynamic v) {
        if (v is! Map) return;
        etats.add(EtatEloCheval(
          nom: (v['nom'] as String?) ?? cle.split('|').first,
          discipline: cle.substring(cle.indexOf('|') + 1),
          rating: (v['rating'] as num).toDouble(),
          progressionMois: (v['var'] as num).toDouble(),
          nbCourses: (v['nb'] as num).toInt(),
        ));
      });
      await SurveillanceEloService.instance
          .synchroniserStrictementDepuisElo(etats);
      final Map<String, ChevalSurveille> apresEntree =
          await SurveillanceEloService.instance.charger();
      expect(apresEntree, isNotEmpty,
          reason: 'au moins un cheval doit être éligible après 6 victoires');

      // 2. Les ratings sont REMPLACÉS par un état qui ne contient plus ALPHA.
      final Map<String, dynamic> etatB = <String, dynamic>{
        'DELTA|TROT_ATTELE': <String, dynamic>{
          'nom': 'DELTA',
          'rating': 1500.0,
          'nb': 3,
          'var': 5.0,
        },
      };
      final Map<String, EtatEloCheval> etatsB = <String, EtatEloCheval>{
        'DELTA|TROT_ATTELE': const EtatEloCheval(
          nom: 'DELTA',
          discipline: 'Trot Attelé',
          rating: 1500.0,
          progressionMois: 5.0,
          nbCourses: 3,
        ),
      };

      // 3. Synchronisation stricte avec l'état B.
      final BilanSurveillance bilan = await SurveillanceEloService.instance
          .synchroniserStrictementDepuisElo(etatsB.values);

      // 4. Plus aucun cheval de l'état A ne doit rester.
      final Map<String, ChevalSurveille> apres =
          await SurveillanceEloService.instance.charger();
      expect(bilan.retires, greaterThan(0),
          reason:
              '§10.1 : les chevaux absents des ratings doivent être retirés');
      expect(apres, isEmpty,
          reason: '§10.1 : DELTA n\'est pas éligible (rating 1500), et ALPHA '
              'n\'a plus de données ELO — la liste doit être vide');
      expect(etatB.isNotEmpty, isTrue);
    });

    test('D1-3 la synchronisation stricte ne MODIFIE jamais les ratings ELO',
        () async {
      for (int i = 0; i < 6; i++) {
        await EloService.instance.mettreAJourApresArrivee(
          arrivee: <int>[1, 2, 3],
          partants: <ZtPartant>[
            partant(nom: 'ALPHA', numero: '1'),
            partant(nom: 'BETA', numero: '2'),
            partant(nom: 'GAMMA', numero: '3'),
          ],
          discipline: 'Trot Attelé',
          courseKey: 'R1C1_01012025_$i',
        );
      }
      final Map<String, dynamic> avant =
          EloService.instance.exporterPourBackup();

      await SurveillanceEloService.instance
          .synchroniserStrictementDepuisElo(<EtatEloCheval>[
        const EtatEloCheval(
          nom: 'INTRUS',
          discipline: 'Plat',
          rating: 2000.0,
          progressionMois: 300.0,
          nbCourses: 50,
        ),
      ]);

      final Map<String, dynamic> apres =
          EloService.instance.exporterPourBackup();
      expect(apres, equals(avant),
          reason: '§10.1 / §14 : la surveillance LIT les ratings, elle ne les '
              'écrit jamais. Un cheval inventé ne doit pas apparaître dans ELO');
      expect(apres.keys, isNot(contains('INTRUS|PLAT')));
    });

    test('D1-4 un cheval éligible absent de la mémoire n\'est PAS inventé',
        () async {
      final BilanSurveillance bilan = await SurveillanceEloService.instance
          .synchroniserStrictementDepuisElo(<EtatEloCheval>[]);
      final Map<String, ChevalSurveille> liste =
          await SurveillanceEloService.instance.charger();
      expect(liste, isEmpty);
      expect(bilan.ajoutes, 0);
    });

    test('D1-5 la première entrée est CONSERVÉE lors d\'une actualisation',
        () async {
      const EtatEloCheval etat = EtatEloCheval(
        nom: 'ALPHA',
        discipline: 'Trot Attelé',
        rating: 1700.0,
        progressionMois: 90.0,
        nbCourses: 10,
      );
      await SurveillanceEloService.instance
          .synchroniserStrictementDepuisElo(<EtatEloCheval>[etat]);
      final String entree1 = (await SurveillanceEloService.instance.charger())
          .values
          .first
          .premiereEntree;
      expect(entree1, isNotEmpty);

      // Valeurs différentes → actualisation, mais la date d'entrée est gardée.
      const EtatEloCheval etat2 = EtatEloCheval(
        nom: 'ALPHA',
        discipline: 'Trot Attelé',
        rating: 1750.0,
        progressionMois: 120.0,
        nbCourses: 11,
      );
      await SurveillanceEloService.instance
          .synchroniserStrictementDepuisElo(<EtatEloCheval>[etat2]);
      final ChevalSurveille apres =
          (await SurveillanceEloService.instance.charger()).values.first;
      expect(apres.premiereEntree, entree1,
          reason: '§10.1 : la date de première entrée est une donnée '
              'd\'historique non reconstructible — elle doit être conservée');
      expect(apres.rating, 1750.0);
    });
  });
}
