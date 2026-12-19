// ═══════════════════════════════════════════════════════════════════════════
//  G.60 — §15 : LES NOTIFICATIONS, PROUVÉES PAR LE COMPORTEMENT
//
//  ── LA LACUNE MESURÉE QUE CE FICHIER FERME ────────────────────────────────
//
//  G.54 (groupe D) prouve les notifications par le TEXTE des sources :
//      D.1  L0 publie APRÈS `dernierEcritureConfirmee = moisEchoues.isEmpty;`
//      D.2  L1 publie seulement si `_persisterShard` a rendu `true`
//      D.3  la publication ne lève jamais, ne rend rien
//      D.4  un seul écouteur (pas de `addListener`)
//
//  Ces quatre preuves sont NÉCESSAIRES et restent valables, mais elles sont
//  TEXTUELLES : elles établissent qu'un appel figure au bon endroit dans le
//  source, PAS qu'il s'exécute, ni que l'écouteur reçoit réellement le fait,
//  ni qu'un écouteur défaillant ne corrompt pas l'écriture.
//
//  Un appel correctement placé peut parfaitement ne jamais s'exécuter (garde
//  mal évaluée, boucle vide, `moisEcrits` vide). Ce fichier mesure donc le
//  COMPORTEMENT, avec les VRAIS producteurs, sur le stockage mocké :
//
//    N1  L0 réel : `enregistrerGroupe` ⇒ l'écouteur reçoit le fait, avec le
//        BON mois, la BONNE courseKey et la source 'L0'.
//    N2  L1 réel : `ResultatOfficielRepository.enregistrer` ⇒ l'écouteur
//        reçoit le fait, source 'L1', clé au format `mois/courseKey`.
//    N3  Un écouteur qui LÈVE ne fait pas échouer l'écriture : le résultat
//        rendu par L0/L1 est exactement celui d'un écouteur absent.
//    N4  Un écouteur installé REMPLACE le précédent : le premier ne reçoit
//        plus rien (l'écouteur est unique, pas une liste).
//    N5  Aucun écouteur ⇒ aucune exception, aucune écriture perdue.
//
//  ── CE QUI N'EST PAS REFABRIQUÉ ──────────────────────────────────────────
//
//  Aucun second moteur, aucun second stockage : on emploie `ArriveeOfficielleService`
//  et `ResultatOfficielRepository` tels quels, avec le stockage mocké déjà
//  utilisé par `l0_arrivee_officielle_storage_test.dart` et
//  `g58_rattrapage_demarrage_test.dart`.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/arrivee_officielle_service.dart';
import 'package:pronostic_hippique/services/gain_calculator.dart'
    show RapportPmu;
import 'package:pronostic_hippique/services/resultat_officiel_publie.dart';
import 'package:pronostic_hippique/services/resultat_officiel_repository.dart';

/// Un espion qui retient chaque fait reçu, dans l'ordre.
class _Espion {
  final List<ResultatOfficielPersiste> faits = <ResultatOfficielPersiste>[];
  void recevoir(ResultatOfficielPersiste f) => faits.add(f);

  /// Les clés au format EXACT de la notification : `mois/courseKey`.
  List<String> get cles => <String>[
        for (final ResultatOfficielPersiste f in faits) '${f.mois}/${f.courseKey}',
      ];

  /// Les sources vues ('L0' ou 'L1').
  List<String> get sources =>
      <String>[for (final ResultatOfficielPersiste f in faits) f.source];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // ⚠️ L'écouteur est UNIQUE et GLOBAL : on le remet à `null` avant chaque
    //    test, sinon un espion laissé par le test précédent recevrait encore
    //    des faits et les compteurs seraient faux.
    surResultatOfficielPersiste = null;
    // Les singletons de L0/L1 gardent leur état en mémoire : on les recharge
    // sur un stockage vidé pour que chaque mesure parte propre.
    ArriveeOfficielleService.instance.viderMemoireSeulement();
    await ArriveeOfficielleService.instance.charger();
    await ResultatOfficielRepository.instance.charger();
  });

  tearDown(() {
    surResultatOfficielPersiste = null;
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('N — la notification, mesurée par le comportement', () {
    test('N1 — L0 réel : `enregistrerGroupe` notifie le fait PERSISTÉ', () async {
      final _Espion espion = _Espion();
      surResultatOfficielPersiste = espion.recevoir;

      final ResultatEcriture res =
          await ArriveeOfficielleService.instance.enregistrerGroupe(
        <EntreeArrivee>[
          EntreeArrivee(
            courseKey: 'R1C1_19122026',
            rangs: const <List<int>>[
              <int>[3],
              <int>[7],
              <int>[1],
            ],
          ),
        ],
      );

      // Témoin de non-vacuité : l'écriture a RÉELLEMENT eu lieu.
      expect(res.succes, isTrue, reason: 'erreur éventuelle : ${res.erreur}');
      expect(res.nbEcrites, 1);

      // LE FAIT MESURÉ : l'écouteur a reçu la notification.
      expect(espion.faits, isNotEmpty,
          reason: 'le producteur L0 doit notifier l\'écouteur installé — '
              'un appel correctement placé mais jamais exécuté ne prouverait '
              'rien du §15');
      expect(espion.cles, contains('2026-12/R1C1_19122026'),
          reason: 'le mois doit être DÉRIVÉ de la courseKey, et la clé au '
              'format exact `mois/courseKey`');
      expect(espion.sources, contains('L0'));
    });

    test('N2 — L1 réel : `enregistrer` notifie le fait PERSISTÉ', () async {
      final _Espion espion = _Espion();
      surResultatOfficielPersiste = espion.recevoir;

      final IdentiteCoursePmu id = IdentiteCoursePmu(
        numReunion: 1,
        numCourse: 1,
        date: DateTime(2026, 12, 19),
      );
      final ResultatEcritureResultat r =
          await ResultatOfficielRepository.instance.enregistrer(
        entree: EntreeResultatOfficiel(
          identite: id,
          arriveeGroupes: const <List<int>>[
            <int>[3],
            <int>[7],
            <int>[1],
          ],
          arriveeDefinitive: true,
          rapports: const <RapportPmu>[],
          statutsPartants: null,
        ),
      );
      expect(r.statut, StatutEcritureResultat.creee,
          reason: 'témoin : l\'entrée est réellement créée (motif ${r.motif})');

      expect(espion.faits, isNotEmpty,
          reason: 'le producteur L1 doit notifier l\'écouteur installé');
      expect(espion.cles, contains('2026-12/R1C1_19122026'));
      expect(espion.sources, contains('L1'));
    });

    test('N3 — un écouteur qui LÈVE ne fait pas échouer l\'écriture', () async {
      // ① Écriture SANS écouteur : c'est la référence.
      ArriveeOfficielleService.instance.viderMemoireSeulement();
      await ArriveeOfficielleService.instance.charger();
      final ResultatEcriture sansEcouteur =
          await ArriveeOfficielleService.instance.enregistrerGroupe(
        <EntreeArrivee>[
          EntreeArrivee(
            courseKey: 'R1C2_19122026',
            rangs: const <List<int>>[
              <int>[2],
              <int>[5],
            ],
          ),
        ],
      );

      // ② Même écriture, sur une AUTRE course, avec un écouteur DÉFAILLANT.
      ArriveeOfficielleService.instance.viderMemoireSeulement();
      await ArriveeOfficielleService.instance.charger();
      int appels = 0;
      surResultatOfficielPersiste = (ResultatOfficielPersiste f) {
        appels++;
        throw StateError('écouteur défaillant (simulé)');
      };
      final ResultatEcriture avecEcouteurQuiLeve =
          await ArriveeOfficielleService.instance.enregistrerGroupe(
        <EntreeArrivee>[
          EntreeArrivee(
            courseKey: 'R1C2_19122026',
            rangs: const <List<int>>[
              <int>[2],
              <int>[5],
            ],
          ),
        ],
      );

      // L'écouteur a bien été appelé — donc l'exception a bien été levée
      // à l'intérieur de `publierResultatOfficielPersiste`.
      expect(appels, greaterThan(0),
          reason: 'témoin : l\'écouteur défaillant DOIT avoir été appelé, '
              'sinon ce test ne prouve rien');
      // Et pourtant l'écriture rend EXACTEMENT le même résultat.
      expect(avecEcouteurQuiLeve.succes, isTrue,
          reason: 'une écriture réussie ne doit pas devenir un échec parce '
              'qu\'un abonné a levé');
      expect(avecEcouteurQuiLeve.nbEcrites, sansEcouteur.nbEcrites);
      expect(avecEcouteurQuiLeve.erreur, sansEcouteur.erreur);
    });

    test('N4 — un écouteur installé REMPLACE le précédent', () async {
      final _Espion premier = _Espion();
      final _Espion second = _Espion();
      surResultatOfficielPersiste = premier.recevoir;
      expect(ecouteurResultatOfficielPersiste, isNotNull);

      // ② On installe le second : le premier ne doit PLUS rien recevoir.
      surResultatOfficielPersiste = second.recevoir;
      expect(ecouteurResultatOfficielPersiste, isNotNull);

      await ArriveeOfficielleService.instance.enregistrerGroupe(
        <EntreeArrivee>[
          EntreeArrivee(
            courseKey: 'R1C3_19122026',
            rangs: const <List<int>>[
              <int>[1],
              <int>[4],
            ],
          ),
        ],
      );

      expect(second.faits, isNotEmpty,
          reason: 'témoin de non-vacuité : le second écouteur reçoit bien');
      expect(premier.faits, isEmpty,
          reason: 'l\'écouteur est UNIQUE : un rappel remplacé ne doit plus '
              'être appelé, sinon un gestionnaire désinstallé continuerait '
              'd\'être notifié');
    });

    test('N5 — aucun écouteur : aucune exception, aucune écriture perdue',
        () async {
      expect(ecouteurResultatOfficielPersiste, isNull,
          reason: 'témoin : aucun écouteur à ce stade');
      final ResultatEcriture res =
          await ArriveeOfficielleService.instance.enregistrerGroupe(
        <EntreeArrivee>[
          EntreeArrivee(
            courseKey: 'R1C4_19122026',
            rangs: const <List<int>>[
              <int>[6],
              <int>[8],
            ],
          ),
        ],
      );
      expect(res.succes, isTrue,
          reason: 'l\'absence d\'abonné est un cas NORMAL (avant l\'amorçage '
              'des effets de démarrage) : elle ne doit rien casser');
      expect(res.nbEcrites, 1);
      // Et le fait est bien DURABLE : une relecture le retrouve. C'est ce qui
      // rend le rattrapage de G.58 possible.
      ArriveeOfficielleService.instance.viderMemoireSeulement();
      await ArriveeOfficielleService.instance.charger();
      expect(ArriveeOfficielleService.instance.contient('R1C4_19122026'),
          isTrue,
          reason: 'le fait non notifié doit rester PERSISTÉ : c\'est la '
              'condition du rattrapage au démarrage');
    });
  });
}
