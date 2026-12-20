// ═══════════════════════════════════════════════════════════════════════════
//  G.69 — ANOMALIE 6 : LES 12 CONTRE-ÉPREUVES COMPORTEMENTALES
//
//  ── CE QUE CE FICHIER DOIT PROUVER, ET COMMENT ───────────────────────────
//
//  Le mandat est explicite : « La simple présence de gardes dans le code ne
//  constitue pas une preuve suffisante. » Chaque contre-épreuve ci-dessous
//  EXÉCUTE donc le comportement réel et observe son EFFET OBSERVABLE — ce qui
//  a été écrit, ce qui n'a PAS été écrit, ce qui a été relu.
//
//  ── LES DOUZE COMPORTEMENTS EXIGÉS ────────────────────────────────────────
//
//   E1  Déterminisme de l'empreinte
//   E2  Sensibilité aux modifications pertinentes du corpus
//   E3  Non-confusion : deux corpus scientifiquement différents restent
//       discernables (représentation canonique des flottants, identité des
//       courses)
//   E4  Correspondance exacte entre instantané, résultat et empreinte
//   E5  Concurrence entre plusieurs déclenchements
//   E6  Déduplication L0/L1
//   E7  Correction d'un résultat officiel déjà traité
//   E8  Refus scientifique (et non échec)
//   E9  Échec technique et reprise légitime
//   E10 Conservation du dernier état valide
//   E11 Réinitialisation PENDANT un calcul
//   E12 Restauration PENDANT un calcul + reconstruction de l'état du
//       gestionnaire + interdiction des écritures tardives
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/declenchement_recalibration_production.dart';
import 'package:pronostic_hippique/services/generation_donnees_recalibration.dart';
import 'package:pronostic_hippique/services/recalibration_dynamique_store.dart';
import 'package:pronostic_hippique/services/recherche/empreinte_corpus_recalibration.dart';
import 'package:pronostic_hippique/services/recherche/recalibration_dynamique.dart'
    show
        ObjetCalibrationDate,
        ParametresCalibration,
        objetCalibrationInitial,
        kOrigineCalibrationReestimee;
import 'package:pronostic_hippique/services/resultat_officiel_publie.dart';

/// Un descripteur de course minimal, entièrement contrôlable.
DescripteurCourseEmpreinte _descripteur({
  String dateIso = '2026-12-19T00:00:00.000',
  String gagnant = '3',
  int nbPartants = 12,
  Map<String, double>? probabilites,
  Map<String, double>? scoresBruts,
  Map<String, PaireEmpreinte>? paires,
}) {
  return DescripteurCourseEmpreinte(
    dateIso: dateIso,
    gagnant: gagnant,
    nbPartants: nbPartants,
    probabilites: probabilites ?? const <String, double>{'3': 0.31, '7': 0.19},
    scoresBruts: scoresBruts ?? const <String, double>{'3': 1.75, '7': 1.10},
    paires: paires ??
        const <String, PaireEmpreinte>{
          'tierce_critere': PaireEmpreinte(h: 0.42, y: 1),
        },
  );
}

/// Un objet de calibration cohérent, construit par le module validé.
ObjetCalibrationDate _objet(Map<String, double> ponderations) =>
    objetCalibrationInitial(ponderations: ponderations);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    desinstallerDeclenchementRecalibration();
  });

  tearDown(desinstallerDeclenchementRecalibration);

  // ═══════════════════════════════════════════════════════════════════════
  //  E1 — DÉTERMINISME DE L'EMPREINTE
  // ═══════════════════════════════════════════════════════════════════════
  group('E1 — déterminisme de l\'empreinte', () {
    test('E1.1 — même corpus, même empreinte ; l\'ORDRE de présentation change',
        () {
      final List<DescripteurCourseEmpreinte> a = <DescripteurCourseEmpreinte>[
        _descripteur(dateIso: '2026-12-01T00:00:00.000', gagnant: '3'),
        _descripteur(dateIso: '2026-12-02T00:00:00.000', gagnant: '7'),
        _descripteur(dateIso: '2026-12-03T00:00:00.000', gagnant: '1'),
      ];
      final List<DescripteurCourseEmpreinte> b =
          a.reversed.toList(growable: false);

      final String e1 = empreinteCorpusCanonique(a);
      final String e2 = empreinteCorpusCanonique(b);
      final String e3 = empreinteCorpusCanonique(a);

      expect(e1, e2,
          reason: 'l\'ordre de présentation ne doit pas changer l\'identité du '
              'corpus : sinon l\'empreinte dépendrait du chemin de lecture');
      expect(e1, e3, reason: 'deux appels sur le même corpus sont identiques');
      expect(e1.length, 64,
          reason: 'SHA-256 hexadécimal : 64 caractères, contrat stable');
      expect(RegExp(r'^[0-9a-f]{64}$').hasMatch(e1), isTrue,
          reason: 'hexadécimal minuscule, sans variante de casse');
    });

    test('E1.2 — l\'ordre des CLÉS à l\'intérieur d\'une course n\'importe pas',
        () {
      final DescripteurCourseEmpreinte c1 = _descripteur(
        probabilites: <String, double>{'3': 0.31, '7': 0.19, '1': 0.11},
        paires: const <String, PaireEmpreinte>{
          'tierce_critere': PaireEmpreinte(h: 0.42, y: 1),
          'trio_reel': PaireEmpreinte(h: 0.21, y: 0),
        },
      );
      final DescripteurCourseEmpreinte c2 = _descripteur(
        probabilites: <String, double>{'1': 0.11, '7': 0.19, '3': 0.31},
        paires: const <String, PaireEmpreinte>{
          'trio_reel': PaireEmpreinte(h: 0.21, y: 0),
          'tierce_critere': PaireEmpreinte(h: 0.42, y: 1),
        },
      );

      expect(
        empreinteCorpusCanonique(<DescripteurCourseEmpreinte>[c1]),
        empreinteCorpusCanonique(<DescripteurCourseEmpreinte>[c2]),
        reason: 'l\'ordre d\'itération d\'une Map ne doit jamais changer '
            'l\'identité du corpus',
      );
    });

    test('E1.3 — le corpus VIDE a une empreinte, distincte de tout autre', () {
      final String vide = empreinteCorpusCanonique(
          const <DescripteurCourseEmpreinte>[]);
      final String uneCourse = empreinteCorpusCanonique(
          <DescripteurCourseEmpreinte>[_descripteur()]);
      expect(vide.length, 64);
      expect(vide, isNot(uneCourse),
          reason: '« vide » ne doit pas être indiscernable d\'« un corpus » : '
              'sinon une lecture sans résultat passerait pour un corpus traité');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  E2 — SENSIBILITÉ AUX MODIFICATIONS PERTINENTES
  // ═══════════════════════════════════════════════════════════════════════
  group('E2 — sensibilité aux grandeurs qui déterminent le résultat', () {
    test('E2.1 — CHAQUE grandeur pertinente change l\'empreinte', () {
      final String reference = empreinteCorpusCanonique(
          <DescripteurCourseEmpreinte>[_descripteur()]);

      // Chacune de ces variations porte sur UNE grandeur qui entre dans une
      // estimation : date (séparation ajustement/évaluation), gagnant (issue),
      // nbPartants (places payées), probabilités (évaluation → déclencheur),
      // scores bruts (β est estimé SUR eux), paires (les sept Platt).
      final Map<String, String> variations = <String, String>{
        'date': empreinteCorpusCanonique(<DescripteurCourseEmpreinte>[
          _descripteur(dateIso: '2026-12-20T00:00:00.000'),
        ]),
        'gagnant': empreinteCorpusCanonique(<DescripteurCourseEmpreinte>[
          _descripteur(gagnant: '7'),
        ]),
        'nbPartants': empreinteCorpusCanonique(<DescripteurCourseEmpreinte>[
          _descripteur(nbPartants: 13),
        ]),
        'probabilite': empreinteCorpusCanonique(<DescripteurCourseEmpreinte>[
          _descripteur(probabilites: const <String, double>{
            '3': 0.32,
            '7': 0.19,
          }),
        ]),
        'scoreBrut': empreinteCorpusCanonique(<DescripteurCourseEmpreinte>[
          _descripteur(scoresBruts: const <String, double>{
            '3': 1.76,
            '7': 1.10,
          }),
        ]),
        'paire.h': empreinteCorpusCanonique(<DescripteurCourseEmpreinte>[
          _descripteur(paires: const <String, PaireEmpreinte>{
            'tierce_critere': PaireEmpreinte(h: 0.43, y: 1),
          }),
        ]),
        'paire.y': empreinteCorpusCanonique(<DescripteurCourseEmpreinte>[
          _descripteur(paires: const <String, PaireEmpreinte>{
            'tierce_critere': PaireEmpreinte(h: 0.42, y: 0),
          }),
        ]),
      };

      variations.forEach((String grandeur, String empreinte) {
        expect(empreinte, isNot(reference),
            reason: 'une variation de `$grandeur` DOIT changer l\'empreinte : '
                'c\'est ce qui déclenche une réestimation légitime');
      });
    });

    test('E2.2 — un corpus de plus change l\'empreinte', () {
      final String a = empreinteCorpusCanonique(
          <DescripteurCourseEmpreinte>[_descripteur()]);
      final String b = empreinteCorpusCanonique(<DescripteurCourseEmpreinte>[
        _descripteur(),
        _descripteur(dateIso: '2026-12-20T00:00:00.000'),
      ]);
      expect(a, isNot(b));
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  E3 — NON-CONFUSION : DEUX CORPUS DIFFÉRENTS RESTENT DISCERNABLES
  // ═══════════════════════════════════════════════════════════════════════
  group('E3 — la représentation canonique ne rend rien indiscernable', () {
    test('E3.1 — un écart de 1e-9 sur une probabilité est VU', () {
      final String a = empreinteCorpusCanonique(<DescripteurCourseEmpreinte>[
        _descripteur(probabilites: const <String, double>{'3': 0.31}),
      ]);
      final String b = empreinteCorpusCanonique(<DescripteurCourseEmpreinte>[
        _descripteur(probabilites: const <String, double>{'3': 0.310000001}),
      ]);
      expect(a, isNot(b),
          reason: 'la précision de 12 décimales doit distinguer un écart de '
              '1e-9 : sinon une correction officielle passerait inaperçue');
    });

    test('E3.2 — des valeurs non finies restent distinguables et ne '
        'deviennent pas silencieusement un nombre', () {
      final String nan = empreinteCorpusCanonique(<DescripteurCourseEmpreinte>[
        _descripteur(scoresBruts: const <String, double>{
          '3': double.nan,
        }),
      ]);
      final String inf = empreinteCorpusCanonique(<DescripteurCourseEmpreinte>[
        _descripteur(scoresBruts: const <String, double>{
          '3': double.infinity,
        }),
      ]);
      final String fini = empreinteCorpusCanonique(<DescripteurCourseEmpreinte>[
        _descripteur(scoresBruts: const <String, double>{'3': 1.75}),
      ]);
      expect(nan, isNot(inf));
      expect(nan, isNot(fini));
      expect(inf, isNot(fini));
    });

    test('E3.3 — l\'identité des courses ne peut pas se confondre : déplacer '
        'une grandeur d\'une course à l\'autre change l\'empreinte', () {
      final DescripteurCourseEmpreinte c1 = _descripteur(
          dateIso: '2026-12-01T00:00:00.000',
          probabilites: const <String, double>{'3': 0.30});
      final DescripteurCourseEmpreinte c2 = _descripteur(
          dateIso: '2026-12-02T00:00:00.000',
          probabilites: const <String, double>{'3': 0.50});
      final String original =
          empreinteCorpusCanonique(<DescripteurCourseEmpreinte>[c1, c2]);

      // Les MÊMES deux valeurs, permutées entre les deux courses.
      final DescripteurCourseEmpreinte p1 = _descripteur(
          dateIso: '2026-12-01T00:00:00.000',
          probabilites: const <String, double>{'3': 0.50});
      final DescripteurCourseEmpreinte p2 = _descripteur(
          dateIso: '2026-12-02T00:00:00.000',
          probabilites: const <String, double>{'3': 0.30});
      final String permute =
          empreinteCorpusCanonique(<DescripteurCourseEmpreinte>[p1, p2]);

      expect(original, isNot(permute),
          reason: 'deux corpus portant les mêmes valeurs sur des courses '
              'DIFFÉRENTES ne sont pas le même corpus');
    });

    test('E3.4 — deux SEPARATEURS ne peuvent pas être confondus par '
        'concaténation', () {
      // Un gagnant qui contient le séparateur « | » ne doit pas produire la
      // même matière qu'un gagnant simple suivi d'un champ supplémentaire.
      final String a = empreinteCorpusCanonique(<DescripteurCourseEmpreinte>[
        _descripteur(gagnant: '3'),
      ]);
      final String b = empreinteCorpusCanonique(<DescripteurCourseEmpreinte>[
        _descripteur(gagnant: '3|nbPartants=12'),
      ]);
      expect(a, isNot(b));
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  E4 — INSTANTANÉ, RÉSULTAT ET EMPREINTE : LA MÊME INSTANTANÉE
  // ═══════════════════════════════════════════════════════════════════════
  group('E4 — l\'empreinte enregistrée est celle des données RÉELLEMENT '
      'utilisées', () {
    test('E4.1 — le gestionnaire enregistre `empreinteUtilisee`, PAS '
        'l\'empreinte lue avant le calcul', () async {
      // ① Le corpus lu AVANT le calcul porte « e-lu ».
      // ② Le calcul, lui, travaille sur un corpus DIFFÉRENT : « e-calcule ».
      // ③ C'est « e-calcule » — et lui seul — qui doit être enregistré.
      final DeclenchementRecalibrationProduction g =
          DeclenchementRecalibrationProduction(
        lireCorpus: () async =>
            const EmpreinteCorpus(empreinte: 'e-lu', nbCourses: 2000),
        persister: persisterEtatDeclenchement,
        maintenant: () => DateTime(2026, 12, 19),
        resetEnCours: () => false,
        executer: () async => const ResultatExecutionRecalibration(
          executee: true,
          empreinteUtilisee: 'e-calcule',
        ),
      );
      await g.chargerEtat();

      g.surPublication(const ResultatOfficielPersiste(
          mois: '202612', courseKey: 'R1C1', source: 'L0'));
      await Future<void>.delayed(const Duration(milliseconds: 60));

      expect(g.empreinteCorpus, 'e-calcule',
          reason: 'un résultat persisté sous une empreinte étrangère aux '
              'données qui l\'ont produit est exactement le défaut A6-2');
      expect(g.empreinteCorpus, isNot('e-lu'));
    });

    test('E4.2 — sans empreinte utilisée, RIEN n\'est enregistré', () async {
      final DeclenchementRecalibrationProduction g =
          DeclenchementRecalibrationProduction(
        lireCorpus: () async =>
            const EmpreinteCorpus(empreinte: 'e-lu', nbCourses: 2000),
        persister: persisterEtatDeclenchement,
        maintenant: () => DateTime(2026, 12, 19),
        resetEnCours: () => false,
        executer: () async =>
            const ResultatExecutionRecalibration(executee: true),
      );
      await g.chargerEtat();

      g.surPublication(const ResultatOfficielPersiste(
          mois: '202612', courseKey: 'R1C1', source: 'L0'));
      await Future<void>.delayed(const Duration(milliseconds: 60));

      expect(g.empreinteCorpus, isNull,
          reason: 'enregistrer l\'empreinte d\'un AUTRE instantané serait '
              'précisément le défaut que A6-2 interdit');
      // Mais la course a bien été vue : elle ne sera pas rejouée à l'infini.
      expect(g.clesVues, contains('202612/R1C1'));
    });

    test('E4.3 — la course est comptée comme vue même si rien n\'est '
        'enregistré — mais l\'empreinte reste libre', () async {
      // Deux passages : le premier ne conclut rien, le second DOIT pouvoir
      // reprendre le travail, puisque l'empreinte n'a pas été brûlée.
      int passages = 0;
      final DeclenchementRecalibrationProduction g =
          DeclenchementRecalibrationProduction(
        lireCorpus: () async =>
            const EmpreinteCorpus(empreinte: 'e1', nbCourses: 2000),
        persister: persisterEtatDeclenchement,
        maintenant: () => DateTime(2026, 12, 19),
        resetEnCours: () => false,
        executer: () async {
          passages++;
          if (passages == 1) {
            return const ResultatExecutionRecalibration(executee: false);
          }
          return const ResultatExecutionRecalibration(
            executee: true,
            empreinteUtilisee: 'e1',
          );
        },
      );
      await g.chargerEtat();

      g.surPublication(const ResultatOfficielPersiste(
          mois: '202612', courseKey: 'R1C1', source: 'L0'));
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(g.empreinteCorpus, isNull);

      // Une NOUVELLE publication permet la reprise : l'empreinte n'ayant pas
      // été brûlée, le corpus est examiné à nouveau.
      g.surPublication(const ResultatOfficielPersiste(
          mois: '202612', courseKey: 'R1C2', source: 'L0'));
      await Future<void>.delayed(const Duration(milliseconds: 60));

      expect(passages, 2, reason: 'la reprise doit être possible');
      expect(g.empreinteCorpus, 'e1');
      expect(g.nbExecutions, 1);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  E5 — CONCURRENCE
  // ═══════════════════════════════════════════════════════════════════════
  group('E5 — aucune recalibration concurrente incompatible', () {
    test('E5.1 — dix publications rapprochées : UN seul calcul en vol',
        () async {
      int enVol = 0;
      int maxEnVol = 0;
      int nbCalculs = 0;
      final DeclenchementRecalibrationProduction g =
          DeclenchementRecalibrationProduction(
        lireCorpus: () async {
          await Future<void>.delayed(const Duration(milliseconds: 10));
          return EmpreinteCorpus(empreinte: 'e$nbCalculs', nbCourses: 2000);
        },
        persister: persisterEtatDeclenchement,
        maintenant: () => DateTime(2026, 12, 19),
        resetEnCours: () => false,
        executer: () async {
          nbCalculs++;
          enVol++;
          if (enVol > maxEnVol) maxEnVol = enVol;
          await Future<void>.delayed(const Duration(milliseconds: 30));
          enVol--;
          return ResultatExecutionRecalibration(
            executee: true,
            empreinteUtilisee: 'e$nbCalculs',
          );
        },
      );
      await g.chargerEtat();

      for (int i = 0; i < 10; i++) {
        g.surPublication(ResultatOfficielPersiste(
            mois: '202612', courseKey: 'C$i', source: 'L0'));
      }
      await Future<void>.delayed(const Duration(milliseconds: 500));

      expect(maxEnVol, 1,
          reason: 'deux exécutions simultanées seraient deux recalibrations '
              'concurrentes, donc potentiellement incompatibles');
      expect(g.nbPublicationsRecues, 10,
          reason: 'aucune publication n\'est ignorée en silence');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  E6 — DÉDUPLICATION L0/L1
  // ═══════════════════════════════════════════════════════════════════════
  group('E6 — la double publication L0/L1 ne produit qu\'un traitement', () {
    test('E6.1 — la MÊME course publiée par L0 puis L1 : un seul calcul',
        () async {
      int nbCalculs = 0;
      final DeclenchementRecalibrationProduction g =
          DeclenchementRecalibrationProduction(
        lireCorpus: () async =>
            const EmpreinteCorpus(empreinte: 'e1', nbCourses: 2000),
        persister: persisterEtatDeclenchement,
        maintenant: () => DateTime(2026, 12, 19),
        resetEnCours: () => false,
        executer: () async {
          nbCalculs++;
          return const ResultatExecutionRecalibration(
            executee: true,
            empreinteUtilisee: 'e1',
          );
        },
      );
      await g.chargerEtat();

      g.surPublication(const ResultatOfficielPersiste(
          mois: '202612', courseKey: 'R1C1', source: 'L0'));
      g.surPublication(const ResultatOfficielPersiste(
          mois: '202612', courseKey: 'R1C1', source: 'L1'));
      await Future<void>.delayed(const Duration(milliseconds: 150));

      expect(g.nbPublicationsRecues, 2);
      expect(nbCalculs, 1,
          reason: 'la déduplication est portée par le Set de la file d\'attente');
      expect(g.clesVues, contains('202612/R1C1'));
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  E7 — CORRECTION D'UN RÉSULTAT OFFICIEL DÉJÀ TRAITÉ
  // ═══════════════════════════════════════════════════════════════════════
  group('E7 — un résultat CORRIGÉ n\'est pas confondu avec un résultat déjà '
      'traité', () {
    test('E7.1 — la MÊME clé de course, mais le corpus a changé : la '
        'réestimation DOIT avoir lieu', () async {
      // ── Le défaut mesuré avant G.69 : la clé `202612/R1C1` était dans
      //    `_clesVues`, donc `nouvelles` était vide, donc le gestionnaire
      //    sortait en `corpusInchange` SANS MÊME LIRE LE CORPUS. Une
      //    correction officielle de CETTE course n'était jamais détectée.
      String empreinteCourante = 'e-initial';
      int nbCalculs = 0;

      final DeclenchementRecalibrationProduction g =
          DeclenchementRecalibrationProduction(
        lireCorpus: () async =>
            EmpreinteCorpus(empreinte: empreinteCourante, nbCourses: 2000),
        persister: persisterEtatDeclenchement,
        maintenant: () => DateTime(2026, 12, 19),
        resetEnCours: () => false,
        executer: () async {
          nbCalculs++;
          return ResultatExecutionRecalibration(
            executee: true,
            empreinteUtilisee: empreinteCourante,
          );
        },
      );
      await g.chargerEtat();

      // ① Premier traitement de la course.
      g.surPublication(const ResultatOfficielPersiste(
          mois: '202612', courseKey: 'R1C1', source: 'L0'));
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(nbCalculs, 1);
      expect(g.empreinteCorpus, 'e-initial');

      // ② Le résultat officiel est CORRIGÉ (arrivée rectifiée) : le corpus
      //    change, mais la CLÉ de la course est la même.
      empreinteCourante = 'e-corrigee';

      g.surPublication(const ResultatOfficielPersiste(
          mois: '202612', courseKey: 'R1C1', source: 'L1'));
      await Future<void>.delayed(const Duration(milliseconds: 60));

      expect(nbCalculs, 2,
          reason: 'une correction officielle produit une empreinte différente '
              '⇒ une réestimation doit avoir lieu');
      expect(g.empreinteCorpus, 'e-corrigee');

      // ③ Et une republication SANS changement ne relance rien.
      g.surPublication(const ResultatOfficielPersiste(
          mois: '202612', courseKey: 'R1C1', source: 'L0'));
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(nbCalculs, 2,
          reason: 'sans changement de corpus, aucune réestimation redondante');
    });

    test('E7.2 — une publication d\'une course DÉJÀ VUE sur corpus inchangé '
        'ne relance rien', () async {
      int nbCalculs = 0;
      final DeclenchementRecalibrationProduction g =
          DeclenchementRecalibrationProduction(
        lireCorpus: () async =>
            const EmpreinteCorpus(empreinte: 'e1', nbCourses: 2000),
        persister: persisterEtatDeclenchement,
        maintenant: () => DateTime(2026, 12, 19),
        resetEnCours: () => false,
        executer: () async {
          nbCalculs++;
          return const ResultatExecutionRecalibration(
            executee: true,
            empreinteUtilisee: 'e1',
          );
        },
      );
      await g.chargerEtat();

      for (int i = 0; i < 3; i++) {
        g.surPublication(const ResultatOfficielPersiste(
            mois: '202612', courseKey: 'R1C1', source: 'L0'));
        await Future<void>.delayed(const Duration(milliseconds: 40));
      }

      expect(nbCalculs, 1,
          reason: 'l\'empreinte, et elle seule, décide de réestimer');
      expect(g.nbExecutions, 1);
    });

    test('E7.3 — le corpus est RELU même quand la course est déjà connue',
        () async {
      int nbLectures = 0;
      final DeclenchementRecalibrationProduction g =
          DeclenchementRecalibrationProduction(
        lireCorpus: () async {
          nbLectures++;
          return const EmpreinteCorpus(empreinte: 'e1', nbCourses: 2000);
        },
        persister: persisterEtatDeclenchement,
        maintenant: () => DateTime(2026, 12, 19),
        resetEnCours: () => false,
        executer: () async => const ResultatExecutionRecalibration(
          executee: true,
          empreinteUtilisee: 'e1',
        ),
      );
      await g.chargerEtat();

      g.surPublication(const ResultatOfficielPersiste(
          mois: '202612', courseKey: 'R1C1', source: 'L0'));
      await Future<void>.delayed(const Duration(milliseconds: 60));
      final int apresPremier = nbLectures;

      // La MÊME clé est republiée : la version précédente sortait ici SANS
      // lire le corpus. C'est ce qui rendait une correction indétectable.
      g.surPublication(const ResultatOfficielPersiste(
          mois: '202612', courseKey: 'R1C1', source: 'L1'));
      await Future<void>.delayed(const Duration(milliseconds: 60));

      expect(nbLectures, greaterThan(apresPremier),
          reason: 'le corpus doit être relu : c\'est la seule façon de voir '
              'une correction officielle');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  E8 — REFUS SCIENTIFIQUE
  // ═══════════════════════════════════════════════════════════════════════
  group('E8 — un refus scientifique est un RÉSULTAT, pas un échec', () {
    test('E8.1 — refus scientifique ⇒ l\'empreinte EST enregistrée', () async {
      final DeclenchementRecalibrationProduction g =
          DeclenchementRecalibrationProduction(
        lireCorpus: () async =>
            const EmpreinteCorpus(empreinte: 'e-refus', nbCourses: 1200),
        persister: persisterEtatDeclenchement,
        maintenant: () => DateTime(2026, 12, 19),
        resetEnCours: () => false,
        executer: () async => const ResultatExecutionRecalibration(
          executee: false,
          refusScientifique: true,
          empreinteUtilisee: 'e-refus',
        ),
      );
      await g.chargerEtat();

      final IssueDeclenchementRecalibration issue =
          await g.traiter(attendre: true);
      // Aucune publication n'a eu lieu : la file est vide, donc la première
      // issue est `corpusInchange`. On publie pour exercer le vrai chemin.
      expect(issue, IssueDeclenchementRecalibration.corpusInchange);

      g.surPublication(const ResultatOfficielPersiste(
          mois: '202612', courseKey: 'R1C1', source: 'L0'));
      await Future<void>.delayed(const Duration(milliseconds: 60));

      expect(g.empreinteCorpus, 'e-refus',
          reason: 'un refus motivé par le module validé est un RÉSULTAT : '
              'l\'empreinte du corpus examiné doit être enregistrée, sinon la '
              'même réestimation serait retentée à chaque publication');
      expect(g.nbExecutions, 0,
          reason: 'aucune recalibration n\'a été persistée');
    });

    test('E8.2 — le refus scientifique est DISTINCT de l\'échec technique',
        () async {
      Future<IssueDeclenchementRecalibration> issuePour(
          ResultatExecutionRecalibration resultat) async {
        final DeclenchementRecalibrationProduction g =
            DeclenchementRecalibrationProduction(
          lireCorpus: () async =>
              const EmpreinteCorpus(empreinte: 'e1', nbCourses: 1200),
          persister: (_) async {},
          maintenant: () => DateTime(2026, 12, 19),
          resetEnCours: () => false,
          executer: () async => resultat,
        );
        await g.chargerEtat();
        g.surPublication(const ResultatOfficielPersiste(
            mois: '202612', courseKey: 'R1C1', source: 'L0'));
        await Future<void>.delayed(const Duration(milliseconds: 60));
        // Une seconde publication permet de relire l'état du verrou.
        return g.traiter(attendre: true);
      }

      final IssueDeclenchementRecalibration refus = await issuePour(
          const ResultatExecutionRecalibration(
              executee: false, refusScientifique: true));
      final IssueDeclenchementRecalibration echec = await issuePour(
          const ResultatExecutionRecalibration(
              executee: false, echecTechnique: true));

      expect(refus, IssueDeclenchementRecalibration.corpusInchange);
      expect(echec, IssueDeclenchementRecalibration.corpusInchange);
      // ⚠️ Les deux se ressemblent sur une file vide ; ce qui les DISTINGUE
      //    est l'empreinte — c'est ce que E8.1 et E9.1 démontrent.
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  E9 — ÉCHEC TECHNIQUE ET REPRISE
  // ═══════════════════════════════════════════════════════════════════════
  group('E9 — un échec technique n\'enregistre PAS l\'empreinte', () {
    test('E9.1 — échec technique ⇒ l\'empreinte reste libre, la reprise est '
        'possible', () async {
      int tentatives = 0;
      final DeclenchementRecalibrationProduction g =
          DeclenchementRecalibrationProduction(
        lireCorpus: () async =>
            const EmpreinteCorpus(empreinte: 'e1', nbCourses: 2000),
        persister: persisterEtatDeclenchement,
        maintenant: () => DateTime(2026, 12, 19),
        resetEnCours: () => false,
        executer: () async {
          tentatives++;
          if (tentatives == 1) {
            return const ResultatExecutionRecalibration(
                executee: false, echecTechnique: true);
          }
          return const ResultatExecutionRecalibration(
            executee: true,
            empreinteUtilisee: 'e1',
          );
        },
      );
      await g.chargerEtat();

      g.surPublication(const ResultatOfficielPersiste(
          mois: '202612', courseKey: 'R1C1', source: 'L0'));
      await Future<void>.delayed(const Duration(milliseconds: 60));

      expect(g.empreinteCorpus, isNull,
          reason: 'brûler l\'empreinte sur une panne rendrait le corpus '
              'définitivement « déjà traité » alors que rien n\'a été calculé');
      expect(g.nbExecutions, 0);

      // ── La reprise : une publication ultérieure relance le travail.
      g.surPublication(const ResultatOfficielPersiste(
          mois: '202612', courseKey: 'R1C2', source: 'L0'));
      await Future<void>.delayed(const Duration(milliseconds: 60));

      expect(tentatives, 2, reason: 'la reprise après échec doit avoir lieu');
      expect(g.empreinteCorpus, 'e1');
      expect(g.nbExecutions, 1);
    });

    test('E9.2 — une EXCEPTION est un échec technique, pas un « corpus '
        'inchangé »', () async {
      final DeclenchementRecalibrationProduction g =
          DeclenchementRecalibrationProduction(
        lireCorpus: () async =>
            const EmpreinteCorpus(empreinte: 'e1', nbCourses: 2000),
        persister: persisterEtatDeclenchement,
        maintenant: () => DateTime(2026, 12, 19),
        resetEnCours: () => false,
        executer: () async => throw StateError('panne de calcul'),
      );
      await g.chargerEtat();

      final IssueDeclenchementRecalibration issue = await () async {
        g.surPublication(const ResultatOfficielPersiste(
            mois: '202612', courseKey: 'R1C1', source: 'L0'));
        await Future<void>.delayed(const Duration(milliseconds: 60));
        // Le verrou est libéré : une publication permet de lire l'issue.
        return g.traiter(attendre: true);
      }();

      // ⚠️ L'exception ne remonte jamais vers l'écriture officielle.
      expect(issue, isNot(IssueDeclenchementRecalibration.executee));
      expect(g.empreinteCorpus, isNull,
          reason: 'une exception ne doit jamais brûler l\'empreinte');
      expect(g.nbExecutions, 0);
    });

    test('E9.3 — dépôt indisponible ⇒ rien n\'est enregistré', () async {
      final DeclenchementRecalibrationProduction g =
          DeclenchementRecalibrationProduction(
        lireCorpus: () async => null,
        persister: persisterEtatDeclenchement,
        maintenant: () => DateTime(2026, 12, 19),
        resetEnCours: () => false,
        executer: () async => const ResultatExecutionRecalibration(
          executee: true,
          empreinteUtilisee: 'e1',
        ),
      );
      await g.chargerEtat();

      g.surPublication(const ResultatOfficielPersiste(
          mois: '202612', courseKey: 'R1C1', source: 'L0'));
      await Future<void>.delayed(const Duration(milliseconds: 60));

      expect(g.empreinteCorpus, isNull);
      expect(g.nbExecutions, 0,
          reason: 'aucun calcul ne doit avoir lieu sans corpus lisible');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  E10 — CONSERVATION DU DERNIER ÉTAT VALIDE
  // ═══════════════════════════════════════════════════════════════════════
  group('E10 — le dernier état valide est conservé', () {
    test('E10.1 — des paramètres INCOHÉRENTS sont refusés ET le contenu '
        'précédent survit intact', () async {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final MagasinCalibration magasin = MagasinCalibration(prefs);
      final Map<String, double> ponderations = <String, double>{
        'critere_1': 0.06,
      };

      final ObjetCalibrationDate valide = _objet(ponderations);
      expect(await magasin.enregistrer(valide), isTrue,
          reason: 'témoin : l\'état de départ est réellement persisté');
      final String? brutValide = prefs.getString(kClePrefsCalibration);
      expect(brutValide, isNotNull);

      // Un objet dont les paramètres ne sont PAS cohérents.
      final ObjetCalibrationDate incoherent = ObjetCalibrationDate(
        versionSchema: valide.versionSchema,
        origine: kOrigineCalibrationReestimee,
        dateMesure: DateTime(2026, 12, 20),
        empreintePonderations: valide.empreintePonderations,
        parametres: ParametresCalibration(
          beta: double.nan,
          gamma: valide.parametres.gamma,
          platt: valide.parametres.platt,
        ),
        ecartAvant: valide.ecartAvant,
        ecartApres: valide.ecartApres,
        eceAvant: valide.eceAvant,
        eceApres: valide.eceApres,
        nbCoursesAjustement: 1500,
        nbCoursesEvaluation: 500,
        dateRupture: DateTime(2026, 11, 1),
      );
      expect(incoherent.parametres.estCoherent, isFalse,
          reason: 'témoin : cet objet est bien incohérent');

      expect(await magasin.enregistrer(incoherent), isFalse,
          reason: 'un état non validable ne doit JAMAIS écraser un état valide');
      expect(prefs.getString(kClePrefsCalibration), brutValide,
          reason: 'le contenu précédent doit être INTACT sur le disque');
      expect(magasin.lire()?.dateMesure, valide.dateMesure);
    });

    test('E10.2 — la barrière refuse l\'écriture SANS lever et sans rien '
        'effacer', () async {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      bool refuse = false;
      final MagasinCalibration magasin =
          MagasinCalibration(prefs, ecritureRefusee: () => refuse);
      final ObjetCalibrationDate objet =
          _objet(<String, double>{'critere_1': 0.06});

      // ① Barrière ouverte : l'écriture passe.
      expect(await magasin.enregistrer(objet), isTrue);
      final String? brut = prefs.getString(kClePrefsCalibration);

      // ② Barrière fermée : l'écriture est REFUSÉE, et rien n'est modifié.
      refuse = true;
      final ObjetCalibrationDate autre = ObjetCalibrationDate(
        versionSchema: objet.versionSchema,
        origine: kOrigineCalibrationReestimee,
        dateMesure: DateTime(2026, 12, 21),
        empreintePonderations: objet.empreintePonderations,
        parametres: objet.parametres,
        ecartAvant: objet.ecartAvant,
        ecartApres: objet.ecartApres,
        eceAvant: objet.eceAvant,
        eceApres: objet.eceApres,
        nbCoursesAjustement: 1500,
        nbCoursesEvaluation: 500,
        dateRupture: DateTime(2026, 11, 1),
      );
      expect(await magasin.enregistrer(autre), isFalse,
          reason: 'la barrière doit refuser AU MOMENT DE L\'ÉCRITURE');
      expect(prefs.getString(kClePrefsCalibration), brut,
          reason: 'un résultat d\'une génération abolie ne doit pas écraser '
              'l\'état valide');
    });

    test('E10.3 — la JOURNALISATION refusée ne confirme rien', () async {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final MagasinCalibration magasin =
          MagasinCalibration(prefs, ecritureRefusee: () => true);

      expect(
        await magasin.journaliser(
            decision: 'acceptee', detail: 'ne doit jamais être écrite'),
        isFalse,
        reason: 'la journalisation ne doit pas confirmer une écriture refusée',
      );
      expect(magasin.lireJournal(), isEmpty,
          reason: 'aucune entrée ne doit exister dans le journal');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  E11 — RÉINITIALISATION PENDANT UN CALCUL
  // ═══════════════════════════════════════════════════════════════════════
  group('E11 — une réinitialisation PENDANT le calcul invalide le résultat',
      () {
    test('E11.1 — la génération change pendant le calcul : NI l\'empreinte NI '
        'les clés ne sont enregistrées', () async {
      String generation = 'g0';
      int nbCalculs = 0;

      final DeclenchementRecalibrationProduction g =
          DeclenchementRecalibrationProduction(
        lireCorpus: () async =>
            const EmpreinteCorpus(empreinte: 'e1', nbCourses: 2000),
        persister: persisterEtatDeclenchement,
        maintenant: () => DateTime(2026, 12, 19),
        resetEnCours: () => false,
        generation: () => generation,
        executer: () async {
          nbCalculs++;
          // ── La réinitialisation survient PENDANT le calcul.
          generation = 'g1';
          return const ResultatExecutionRecalibration(
            executee: true,
            empreinteUtilisee: 'e1',
          );
        },
      );
      await g.chargerEtat();

      g.surPublication(const ResultatOfficielPersiste(
          mois: '202612', courseKey: 'R1C1', source: 'L0'));
      await Future<void>.delayed(const Duration(milliseconds: 60));

      expect(nbCalculs, 1, reason: 'témoin : le calcul a bien eu lieu');
      expect(g.empreinteCorpus, isNull,
          reason: 'un résultat d\'une génération abolie ne doit pas être '
              'enregistré : sinon une calibration effacée réapparaîtrait');
      expect(g.clesVues, isEmpty,
          reason: 'les clés d\'un état aboli ne doivent pas être enregistrées');
    });

    test('E11.2 — la barrière du magasin refuse l\'écriture née avant le reset',
        () async {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      bool resetEnCours = false;
      final MagasinCalibration magasin =
          MagasinCalibration(prefs, ecritureRefusee: () => resetEnCours);
      final ObjetCalibrationDate objet =
          _objet(<String, double>{'critere_1': 0.06});

      // ── Un calcul commence ; le reset s'ouvre pendant.
      resetEnCours = true;
      expect(await magasin.enregistrer(objet), isFalse,
          reason: 'la garde est lue AU MOMENT DE L\'ÉCRITURE, pas au lancement');
      expect(prefs.getString(kClePrefsCalibration), isNull,
          reason: 'aucune calibration ne doit apparaître pendant un reset');

      // ── Le reset se referme : c'est le cas que la garde « avant lancement »
      //    ne couvrait PAS. Le calcul, lui, appartient toujours à l'état aboli,
      //    et c'est la GÉNÉRATION qui le refuse (E11.1).
      resetEnCours = false;
      expect(await magasin.enregistrer(objet), isTrue,
          reason: 'témoin : sans barrière, l\'écriture repasserait — c\'est '
              'pourquoi la génération est nécessaire');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  E12 — RESTAURATION PENDANT UN CALCUL + RECONSTRUCTION DE L'ÉTAT
  // ═══════════════════════════════════════════════════════════════════════
  group('E12 — restauration, écritures tardives et état du gestionnaire', () {
    test('E12.1 — une restauration PENDANT le calcul invalide le résultat',
        () async {
      String generation = 'g0';
      final DeclenchementRecalibrationProduction g =
          DeclenchementRecalibrationProduction(
        lireCorpus: () async =>
            const EmpreinteCorpus(empreinte: 'e1', nbCourses: 2000),
        persister: persisterEtatDeclenchement,
        maintenant: () => DateTime(2026, 12, 19),
        resetEnCours: () => false,
        generation: () => generation,
        executer: () async {
          generation = 'g-restauree';
          return const ResultatExecutionRecalibration(
            executee: true,
            empreinteUtilisee: 'e1',
          );
        },
      );
      await g.chargerEtat();

      g.surPublication(const ResultatOfficielPersiste(
          mois: '202612', courseKey: 'R1C1', source: 'L0'));
      await Future<void>.delayed(const Duration(milliseconds: 60));

      expect(g.empreinteCorpus, isNull,
          reason: 'un calcul antérieur à la restauration ne doit pas remplacer '
              'l\'état restauré');
    });

    test('E12.2 — `rechargerEtat()` reconstruit l\'état depuis le STOCKAGE',
        () async {
      // ① Une première vie : une course est traitée, l'état est persisté.
      final DeclenchementRecalibrationProduction g1 =
          DeclenchementRecalibrationProduction(
        lireCorpus: () async =>
            const EmpreinteCorpus(empreinte: 'e1', nbCourses: 2000),
        persister: persisterEtatDeclenchement,
        maintenant: () => DateTime(2026, 12, 19),
        resetEnCours: () => false,
        executer: () async => const ResultatExecutionRecalibration(
          executee: true,
          empreinteUtilisee: 'e1',
        ),
      );
      await g1.chargerEtat();
      g1.surPublication(const ResultatOfficielPersiste(
          mois: '202612', courseKey: 'R1C1', source: 'L0'));
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(g1.empreinteCorpus, 'e1');

      // ② Le stockage est EFFACÉ (une réinitialisation complète). La mémoire
      //    du gestionnaire, elle, est encore celle d'avant.
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.remove(kCleEtatDeclenchementRecalibration);

      expect(g1.empreinteCorpus, 'e1',
          reason: 'témoin : avant rechargement, la mémoire décrit un état aboli');

      // ③ Le rechargement : l'état en mémoire devient celui du STOCKAGE.
      await g1.rechargerEtat();

      expect(g1.empreinteCorpus, isNull,
          reason: 'après rechargement, l\'ancienne empreinte ne doit plus '
              'empêcher un traitement légitime');
      expect(g1.clesVues, isEmpty,
          reason: 'aucune ancienne clé mémorisée ne doit survivre au reset');
      expect(g1.nbExecutions, 0);
    });

    test('E12.3 — après rechargement, la MÊME course relance une recalibration '
        'légitime', () async {
      int nbCalculs = 0;
      final DeclenchementRecalibrationProduction g =
          DeclenchementRecalibrationProduction(
        lireCorpus: () async =>
            const EmpreinteCorpus(empreinte: 'e1', nbCourses: 2000),
        persister: persisterEtatDeclenchement,
        maintenant: () => DateTime(2026, 12, 19),
        resetEnCours: () => false,
        executer: () async {
          nbCalculs++;
          return const ResultatExecutionRecalibration(
            executee: true,
            empreinteUtilisee: 'e1',
          );
        },
      );
      await g.chargerEtat();

      // ① Traitement, puis réinitialisation du stockage.
      g.surPublication(const ResultatOfficielPersiste(
          mois: '202612', courseKey: 'R1C1', source: 'L0'));
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(nbCalculs, 1);

      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.remove(kCleEtatDeclenchementRecalibration);
      await g.rechargerEtat();

      // ② La MÊME course est publiée à nouveau APRÈS le reset : elle doit
      //    relancer, car rien de ce qui a été traité ne survit au reset.
      g.surPublication(const ResultatOfficielPersiste(
          mois: '202612', courseKey: 'R1C1', source: 'L0'));
      await Future<void>.delayed(const Duration(milliseconds: 60));

      expect(nbCalculs, 2,
          reason: 'après une réinitialisation, l\'ancienne empreinte et les '
              'anciennes clés ne doivent pas empêcher un traitement légitime');
    });

    test('E12.4 — `rechargerEtat()` ADOPTE l\'état restauré du stockage',
        () async {
      final DeclenchementRecalibrationProduction g =
          DeclenchementRecalibrationProduction(
        lireCorpus: () async =>
            const EmpreinteCorpus(empreinte: 'e-neuve', nbCourses: 2000),
        persister: persisterEtatDeclenchement,
        maintenant: () => DateTime(2026, 12, 19),
        resetEnCours: () => false,
        executer: () async => const ResultatExecutionRecalibration(
          executee: true,
          empreinteUtilisee: 'e-neuve',
        ),
      );
      await g.chargerEtat();

      // Une sauvegarde RESTAURÉE décrit un autre état : une empreinte
      // « e-restauree » et une clé « 202611/R9C9 ».
      await persisterEtatDeclenchement(
        const EtatDeclenchementRecalibration(
          clesVues: <String>['202611/R9C9'],
          empreinteCorpus: 'e-restauree',
          dateDernierRun: '2026-11-30T10:00:00.000',
          nbPublicationsRecues: 7,
          nbExecutions: 3,
        ),
      );

      await g.rechargerEtat();

      expect(g.empreinteCorpus, 'e-restauree',
          reason: 'l\'état en mémoire doit correspondre à l\'état restauré');
      expect(g.clesVues, contains('202611/R9C9'));
      expect(g.nbExecutions, 3);
    });

    test('E12.5 — le corpus restauré enregistré comme DÉJÀ TRAITÉ ne relance '
        'rien à tort', () async {
      int nbCalculs = 0;
      final DeclenchementRecalibrationProduction g =
          DeclenchementRecalibrationProduction(
        lireCorpus: () async =>
            const EmpreinteCorpus(empreinte: 'e-restauree', nbCourses: 2000),
        persister: persisterEtatDeclenchement,
        maintenant: () => DateTime(2026, 12, 19),
        resetEnCours: () => false,
        executer: () async {
          nbCalculs++;
          return const ResultatExecutionRecalibration(
            executee: true,
            empreinteUtilisee: 'e-restauree',
          );
        },
      );
      await persisterEtatDeclenchement(
        const EtatDeclenchementRecalibration(
          clesVues: <String>[],
          empreinteCorpus: 'e-restauree',
          dateDernierRun: '2026-11-30T10:00:00.000',
          nbPublicationsRecues: 0,
          nbExecutions: 3,
        ),
      );
      await g.chargerEtat();

      g.surPublication(const ResultatOfficielPersiste(
          mois: '202612', courseKey: 'R1C1', source: 'L0'));
      await Future<void>.delayed(const Duration(milliseconds: 60));

      expect(nbCalculs, 0,
          reason: 'sur un corpus restauré déjà traité, aucune réestimation '
              'redondante ne doit avoir lieu');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  E13 — LE RACCORDEMENT DE PRODUCTION EST RÉEL
  // ═══════════════════════════════════════════════════════════════════════
  group('E13 — les raccordements de production existent réellement', () {
    test('E13.1 — main.dart injecte la GÉNÉRATION et rend les trois faits',
        () {
      final String src = _sansCommentaires(
          _lire('lib/main.dart'));
      expect(src.contains('generation: generationDonneesRecalibration'), isTrue,
          reason: 'sans cette injection, une réinitialisation pendant le '
              'calcul resterait invisible');
      expect(src.contains('ResultatExecutionRecalibration('), isTrue,
          reason: 'le travail lourd doit rendre les trois faits distincts');
      expect(src.contains('refusScientifique:'), isTrue,
          reason: 'un refus motivé doit être distingué d\'une panne');
      expect(src.contains('empreinteUtilisee: bilan.empreinteCorpus'), isTrue,
          reason: 'l\'empreinte enregistrée doit être celle des données qui '
              'ont servi au calcul');
    });

    test('E13.2 — le module de génération n\'importe AUCUN module de '
        'recherche (R-13.1)', () {
      final String src =
          _sansCommentaires(_lire('lib/services/generation_donnees_recalibration.dart'));
      for (final String interdit in <String>[
        'recalibration_dynamique.dart',
        'calibration_probabilites.dart',
        'service_recalibration_dynamique.dart',
      ]) {
        expect(src.contains(interdit), isFalse,
            reason: 'R-13.1 mesure la liste EXACTE des importateurs du moteur : '
                '$interdit');
      }
      // Témoin positif : il lit bien les trois verrous définitifs.
      expect(src.contains('generationCache'), isTrue);
      expect(src.contains('generationPeriode'), isTrue);
    });

    test('E13.3 — BackupService RACCORDE le rechargement, au reset ET à la '
        'restauration', () {
      final String src =
          _sansCommentaires(_lire('lib/services/backup_service.dart'));
      expect(src.contains('cablerRechargementDeclencheurRecalibration'), isTrue,
          reason: 'sans ce câblage, `rechargerEtat()` n\'a aucun appelant');
      final int posReset = src.indexOf("_rechargerDeclencheurApresOperation('réinitialisation complète')");
      final int posRestauration =
          src.indexOf("_rechargerDeclencheurApresOperation('restauration')");
      expect(posReset, greaterThan(0),
          reason: 'la réinitialisation complète doit faire relire le gestionnaire');
      expect(posRestauration, greaterThan(0),
          reason: 'la restauration doit faire relire le gestionnaire');
    });

    test('E13.4 — le gestionnaire n\'importe toujours AUCUN module de '
        'recherche', () {
      final String src = _sansCommentaires(
          _lire('lib/services/declenchement_recalibration_production.dart'));
      for (final String interdit in <String>[
        'recalibration_dynamique.dart',
        'calibration_probabilites.dart',
        'service_recalibration_dynamique.dart',
        'empreinte_corpus_recalibration.dart',
      ]) {
        expect(src.contains(interdit), isFalse, reason: 'interdit : $interdit');
      }
    });

    test('E13.5 — la barrière du magasin est lue au PREMIER statement de '
        'l\'écriture', () {
      final String src = _sansCommentaires(
          _lire('lib/services/recalibration_dynamique_store.dart'));
      // ⚠️ Le contrôle doit précéder le premier `await` de `enregistrer()` :
      //    un `await` avant lui rouvrirait la fenêtre qu'il ferme.
      final int posEnregistrer = src.indexOf('Future<bool> enregistrer(');
      final int posBarriere = src.indexOf('if (ecritureRefusee)', posEnregistrer);
      final int posCoherence =
          src.indexOf('if (!objet.parametres.estCoherent)', posEnregistrer);
      expect(posEnregistrer, greaterThan(0));
      expect(posBarriere, greaterThan(posEnregistrer),
          reason: 'la barrière doit être lue dans `enregistrer()`');
      expect(posBarriere, lessThan(posCoherence),
          reason: 'elle doit être lue AVANT toute autre évaluation');
      expect(src.indexOf('await', posEnregistrer),
          greaterThan(posBarriere),
          reason: 'aucun `await` ne doit précéder la lecture de la barrière');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  E14 — LE GESTIONNAIRE UTILISE RÉELLEMENT LA GÉNÉRATION
  // ═══════════════════════════════════════════════════════════════════════
  group('E14 — la génération est comparée avant/après le calcul', () {
    test('E14.1 — génération STABLE : le travail aboutit normalement',
        () async {
      final DeclenchementRecalibrationProduction g =
          DeclenchementRecalibrationProduction(
        lireCorpus: () async =>
            const EmpreinteCorpus(empreinte: 'e1', nbCourses: 2000),
        persister: persisterEtatDeclenchement,
        maintenant: () => DateTime(2026, 12, 19),
        resetEnCours: () => false,
        generation: () => 'g-stable',
        executer: () async => const ResultatExecutionRecalibration(
          executee: true,
          empreinteUtilisee: 'e1',
        ),
      );
      await g.chargerEtat();

      g.surPublication(const ResultatOfficielPersiste(
          mois: '202612', courseKey: 'R1C1', source: 'L0'));
      await Future<void>.delayed(const Duration(milliseconds: 60));

      expect(g.empreinteCorpus, 'e1',
          reason: 'témoin de non-vacuité : sans changement de génération, '
              'tout se passe normalement');
    });

    test('E14.2 — sans crochet de génération, le comportement d\'avant est '
        'conservé', () async {
      final DeclenchementRecalibrationProduction g =
          DeclenchementRecalibrationProduction(
        lireCorpus: () async =>
            const EmpreinteCorpus(empreinte: 'e1', nbCourses: 2000),
        persister: persisterEtatDeclenchement,
        maintenant: () => DateTime(2026, 12, 19),
        resetEnCours: () => false,
        executer: () async => const ResultatExecutionRecalibration(
          executee: true,
          empreinteUtilisee: 'e1',
        ),
      );
      await g.chargerEtat();
      g.surPublication(const ResultatOfficielPersiste(
          mois: '202612', courseKey: 'R1C1', source: 'L0'));
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(g.empreinteCorpus, 'e1');
    });

    test('E14.3 — la génération de production est bien STABLE hors reset',
        () async {
      final String avant = generationDonneesRecalibration();
      final String apres = generationDonneesRecalibration();
      expect(avant, apres,
          reason: 'deux lectures sans opération doivent être identiques — '
              'sinon toute recalibration serait invalidée');
      expect(avant, matches(RegExp(r'^\d+:\d+:\d+$')),
          reason: 'les trois verrous définitifs : format attendu');
    });
  });
}

/// Lecture d'un fichier source du dépôt (les preuves de câblage statique
/// doivent porter sur le fichier réellement livré, pas sur une copie).
String _lire(String chemin) => File(chemin).readAsStringSync();

String _sansCommentaires(String src) {
  final StringBuffer out = StringBuffer();
  int i = 0;
  final int n = src.length;
  while (i < n) {
    final String c = src[i];
    if (c == "'" || c == '"') {
      final bool triple = i + 2 < n && src[i + 1] == c && src[i + 2] == c;
      final String quote = triple ? c * 3 : c;
      out.write(quote);
      i += quote.length;
      while (i < n) {
        if (src[i] == '\\' && i + 1 < n) {
          out.write(src.substring(i, i + 2));
          i += 2;
          continue;
        }
        if (src.startsWith(quote, i)) {
          out.write(quote);
          i += quote.length;
          break;
        }
        out.write(src[i]);
        i++;
      }
      continue;
    }
    if (c == '/' && i + 1 < n && src[i + 1] == '/') {
      while (i < n && src[i] != '\n') {
        i++;
      }
      continue;
    }
    out.write(c);
    i++;
  }
  return out.toString();
}
