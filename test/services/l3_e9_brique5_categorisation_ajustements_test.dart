// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 3 / É9 — BRIQUE 5
//  CATÉGORISATION DES AJUSTEMENTS (bénéfique / défavorable / sans effet /
//  non évaluable) — exigence §5.5 du plan fonctionnel, ARB-52
// ═══════════════════════════════════════════════════════════════════════════
///
///  CE QUI EST ÉPROUVÉ ICI, ET COMMENT
///  ──────────────────────────────────
///    AJ-1  la règle est celle du SIGNE de `P(S) − P(B)`, sans AUCUN seuil :
///          une différence de 1e-9 est qualifiée, elle n'est pas absorbée ;
///    AJ-2  le SENS est respecté : pour `inferieurEstMeilleur` (rang moyen),
///          une valeur qui BAISSE est BÉNÉFIQUE. Sans cette contre-épreuve,
///          une inversion silencieuse resterait verte ;
///    AJ-3  l'égalité STRICTE est « sans effet », et une valeur manquante est
///          « non évaluable » — JAMAIS « sans effet » ;
///    AJ-4  la qualification est PAR INDICATEUR : un même ajustement peut être
///          bénéfique sur le TOP3 et défavorable sur le TOP1. Aucun score
///          global n'est produit ;
///    AJ-5  les indicateurs RÉELLEMENT publiés portent le bon sens, et sont
///          confrontés à leurs propres mesures sur les mêmes partants ;
///    AJ-6  l'agrégation ne fond jamais « non évaluable » dans « sans effet »,
///          et les taux portent sur les courses ÉVALUÉES ;
///    AJ-7  la lecture des états réels rend `nonEvaluable` — et le motif dit
///          LEQUEL des deux états manque.
///
///  ⚠️ AUCUN TEST ICI NE TOUCHE À L'APPRENTISSAGE, À UN POIDS, À UN SEUIL OU
///     À UNE FORMULE. La catégorisation est une statistique d'observation.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart'
    show inMemoryDatabasePath, databaseFactoryFfi;

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/statistiques_comparatives.dart';

ZtPartant _p(String n) => ZtPartant(
      numero: n,
      nom: 'C$n',
      driver: '',
      entraineur: '',
      proprietaire: '',
      gains: '',
      record: '',
      musique: '',
      cote: '',
      ageSexe: '',
    );

List<ZtPartant> _sel(List<String> numeros) =>
    <ZtPartant>[for (final String n in numeros) _p(n)];

/// Une arrivée au format PAR GROUPES : un groupe par cheval, sinon deux
/// numéros dans le même groupe valent EX Æ QUO et le rang n'est plus tranché.
List<List<int>> _arrivee(List<int> numeros) =>
    <List<int>>[for (final int n in numeros) <int>[n]];

void main() {
  // ═══════════════════════════════════════════════════════════════════════
  //  AJ-1 · LE SIGNE, ET L'ABSENCE DE TOUT SEUIL
  // ═══════════════════════════════════════════════════════════════════════
  group('AJ-1 · règle du signe, sans seuil', () {
    test('AJ-1.1 — différence positive sur un indicateur « supérieur = '
        'meilleur » ⇒ BÉNÉFIQUE', () {
      final AjustementQualifie a = StatistiquesComparatives.qualifierAjustement(
        libelleIndicateur: 'TOP3',
        sens: SensPerformance.superieurEstMeilleur,
        valeurB: 1 / 3,
        valeurS: 3 / 3,
      );
      expect(a.qualification, QualificationAjustement.benefique,
          reason: 'P(S) > P(B) doit être un gain de performance');
      expect(a.difference, closeTo(2 / 3, 1e-12));
    });

    test('AJ-1.2 — différence négative sur le même indicateur ⇒ DÉFAVORABLE',
        () {
      final AjustementQualifie a = StatistiquesComparatives.qualifierAjustement(
        libelleIndicateur: 'TOP3',
        sens: SensPerformance.superieurEstMeilleur,
        valeurB: 1.0,
        valeurS: 1 / 3,
      );
      expect(a.qualification, QualificationAjustement.defavorable);
    });

    test('AJ-1.3 — ⛔ AUCUN SEUIL : une différence de 1e-9 est QUALIFIÉE, '
        'pas absorbée', () {
      const double epsilon = 1e-9;
      final AjustementQualifie a = StatistiquesComparatives.qualifierAjustement(
        libelleIndicateur: 'TOP1',
        sens: SensPerformance.superieurEstMeilleur,
        valeurB: 0.0,
        valeurS: epsilon,
      );
      //   Si un seuil (0,01 / 0,05 / « marge significative ») avait été
      //   introduit, cette différence serait déclarée sans effet. Elle est
      //   ici BÉNÉFIQUE : la règle est le SIGNE, et rien d'autre.
      expect(a.qualification, QualificationAjustement.benefique,
          reason: 'aucun seuil ne doit exister : le signe seul qualifie');
      expect(a.difference, epsilon);
    });

    test('AJ-1.4 — l\'égalité EXACTE est « sans effet »', () {
      final AjustementQualifie a = StatistiquesComparatives.qualifierAjustement(
        libelleIndicateur: 'TOP5',
        sens: SensPerformance.superieurEstMeilleur,
        valeurB: 0.6,
        valeurS: 0.6,
      );
      expect(a.qualification, QualificationAjustement.sansEffet);
      expect(a.difference, 0.0);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  AJ-2 · LE SENS EST RESPECTÉ — LA CONTRE-ÉPREUVE QUI COMPTE
  // ═══════════════════════════════════════════════════════════════════════
  group('AJ-2 · sens de lecture, notamment le rang moyen', () {
    test('AJ-2.1 — rang moyen qui BAISSE ⇒ BÉNÉFIQUE (plus petit = meilleur)',
        () {
      final AjustementQualifie a = StatistiquesComparatives.qualifierAjustement(
        libelleIndicateur: 'Rang moyen TOP3',
        sens: SensPerformance.inferieurEstMeilleur,
        valeurB: 4.33,
        valeurS: 2.00,
      );
      expect(a.qualification, QualificationAjustement.benefique,
          reason: 'un rang moyen qui diminue est une AMÉLIORATION');
      //   La différence brute est NÉGATIVE : si le sens n'était pas appliqué,
      //   la qualification serait « défavorable ». C'est exactement le défaut
      //   que cette contre-épreuve interdit.
      expect(a.difference, lessThan(0));
    });

    test('AJ-2.2 — rang moyen qui MONTE ⇒ DÉFAVORABLE', () {
      final AjustementQualifie a = StatistiquesComparatives.qualifierAjustement(
        libelleIndicateur: 'Rang moyen TOP3',
        sens: SensPerformance.inferieurEstMeilleur,
        valeurB: 2.00,
        valeurS: 4.33,
      );
      expect(a.qualification, QualificationAjustement.defavorable);
      expect(a.difference, greaterThan(0));
    });

    test('AJ-2.3 — contre-épreuve du sens : la MÊME différence, les DEUX '
        'sens, donnent des qualifications OPPOSÉES', () {
      const double b = 2.0;
      const double s = 3.0;
      final AjustementQualifie sup = StatistiquesComparatives.qualifierAjustement(
        libelleIndicateur: 'X',
        sens: SensPerformance.superieurEstMeilleur,
        valeurB: b,
        valeurS: s,
      );
      final AjustementQualifie inf = StatistiquesComparatives.qualifierAjustement(
        libelleIndicateur: 'X',
        sens: SensPerformance.inferieurEstMeilleur,
        valeurB: b,
        valeurS: s,
      );
      expect(sup.qualification, QualificationAjustement.benefique);
      expect(inf.qualification, QualificationAjustement.defavorable,
          reason: 'le sens doit réellement changer la conclusion');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  AJ-3 · NON ÉVALUABLE ≠ SANS EFFET
  // ═══════════════════════════════════════════════════════════════════════
  group('AJ-3 · absence de données', () {
    test('AJ-3.1 — P(B) manquant ⇒ non évaluable, et le motif le NOMME', () {
      final AjustementQualifie a = StatistiquesComparatives.qualifierAjustement(
        libelleIndicateur: 'TOP3',
        sens: SensPerformance.superieurEstMeilleur,
        valeurB: null,
        valeurS: 0.5,
      );
      expect(a.qualification, QualificationAjustement.nonEvaluable);
      expect(a.qualification, isNot(QualificationAjustement.sansEffet));
      expect(a.motif, contains('P(B)'));
      expect(a.difference, isNull);
    });

    test('AJ-3.2 — P(S) manquant ⇒ non évaluable, motif nommé', () {
      final AjustementQualifie a = StatistiquesComparatives.qualifierAjustement(
        libelleIndicateur: 'TOP3',
        sens: SensPerformance.superieurEstMeilleur,
        valeurB: 0.5,
        valeurS: null,
      );
      expect(a.qualification, QualificationAjustement.nonEvaluable);
      expect(a.motif, contains('P(S)'));
    });

    test('AJ-3.3 — les deux manquants ⇒ non évaluable, motif nomme les deux',
        () {
      final AjustementQualifie a = StatistiquesComparatives.qualifierAjustement(
        libelleIndicateur: 'TOP3',
        sens: SensPerformance.superieurEstMeilleur,
        valeurB: null,
        valeurS: null,
      );
      expect(a.qualification, QualificationAjustement.nonEvaluable);
      expect(a.motif, contains('P(B) et P(S)'));
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  AJ-4 · PAR INDICATEUR, JAMAIS DE SCORE GLOBAL
  // ═══════════════════════════════════════════════════════════════════════
  group('AJ-4 · qualification par indicateur, sans agrégat', () {
    test('AJ-4.1 — ⛔ UN MÊME AJUSTEMENT PEUT AMÉLIORER LE TOP3 ET DÉGRADER '
        'LE TOP1', () {
      //   Pronostic B : [1, 2, 3] — l'arrivée est [1, 5, 6, 7, …]
      //     TOP1(B) : « 1 » est vainqueur            ⇒ 1.0
      //     TOP3(B) : 1 arrive, 2 et 3 non           ⇒ 1/3
      //   Pronostic S : [2, 5, 6] — le même cheval « 1 » a été retiré du TOP1
      //     TOP1(S) : « 2 » n'est pas vainqueur      ⇒ 0.0   → DÉGRADÉ
      //     TOP3(S) : 5 et 6 arrivent, 2 non         ⇒ 2/3   → AMÉLIORÉ
      final List<List<int>> arrivee = _arrivee(<int>[1, 5, 6, 7]);
      final List<ZtPartant> b = _sel(<String>['1', '2', '3']);
      final List<ZtPartant> s = _sel(<String>['2', '5', '6']);
      final StatistiquesComparatives st = StatistiquesComparatives(
        depot: DepotSqlite(chemin: inMemoryDatabasePath),
      );

      final AjustementQualifie top1 =
          StatistiquesComparatives.qualifierAjustement(
        libelleIndicateur: 'TOP1',
        sens: SensPerformance.superieurEstMeilleur,
        valeurB: st.indicateurTopN(arrivee, 1)(b),
        valeurS: st.indicateurTopN(arrivee, 1)(s),
      );
      final AjustementQualifie top3 =
          StatistiquesComparatives.qualifierAjustement(
        libelleIndicateur: 'TOP3',
        sens: SensPerformance.superieurEstMeilleur,
        valeurB: st.indicateurTopN(arrivee, 3)(b),
        valeurS: st.indicateurTopN(arrivee, 3)(s),
      );

      //   Mesures d'abord : sans elles, la qualification ne serait pas fondée.
      expect(top1.valeurB, 1.0);
      expect(top1.valeurS, 0.0);
      expect(top3.valeurB, closeTo(1 / 3, 1e-12));
      expect(top3.valeurS, closeTo(2 / 3, 1e-12));

      //   Les deux qualifications coexistent et se CONTREDISENT : c'est
      //   précisément ce qu'un score global masquerait.
      expect(top1.qualification, QualificationAjustement.defavorable);
      expect(top3.qualification, QualificationAjustement.benefique);
      expect(top1.qualification, isNot(top3.qualification),
          reason: 'aucune réconciliation en une note unique');
    });

    test('AJ-4.2 — la structure rendue est une carte PAR INDICATEUR, sans '
        'champ de score global', () {
      final Map<String, (Object, SensPerformance)> carte =
          StatistiquesComparatives(
        depot: DepotSqlite(chemin: inMemoryDatabasePath),
      ).indicateursQualifiables(arrivee: _arrivee(<int>[1, 2, 3]));
      expect(carte.keys, contains('TOP1'));
      expect(carte.keys, contains('TOP3'));
      expect(carte.keys, contains('TOP5'));
      expect(carte.keys, contains('Rang moyen TOP3'));
      expect(carte.keys, contains('Premier cheval (gagnant)'));
      //   Aucune clé « global », « score », « note », « synthese ».
      for (final String cle in carte.keys) {
        expect(cle.toLowerCase(), isNot(contains('global')));
        expect(cle.toLowerCase(), isNot(contains('score')));
        expect(cle.toLowerCase(), isNot(contains('note')));
      }
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  AJ-5 · LES INDICATEURS PUBLIÉS PORTENT LE BON SENS
  // ═══════════════════════════════════════════════════════════════════════
  group('AJ-5 · sens déclaré des indicateurs réellement publiés', () {
    test('AJ-5.1 — la carte déclare « inférieur = meilleur » pour le rang '
        'moyen, et « supérieur = meilleur » pour les TOP n', () {
      final Map<String, (Object, SensPerformance)> carte =
          StatistiquesComparatives(
        depot: DepotSqlite(chemin: inMemoryDatabasePath),
      ).indicateursQualifiables(arrivee: _arrivee(<int>[1, 2, 3]));

      expect(carte['Rang moyen TOP3']!.$2,
          SensPerformance.inferieurEstMeilleur);
      expect(carte['TOP1']!.$2, SensPerformance.superieurEstMeilleur);
      expect(carte['TOP3']!.$2, SensPerformance.superieurEstMeilleur);
      expect(carte['TOP5']!.$2, SensPerformance.superieurEstMeilleur);
      expect(carte['Premier cheval (gagnant)']!.$2,
          SensPerformance.superieurEstMeilleur);
    });

    test('AJ-5.2 — le rang moyen rendu par le service est COHÉRENT avec le '
        'sens déclaré : un meilleur classement donne une valeur plus PETITE',
        () {
      final List<List<int>> arrivee = _arrivee(<int>[1, 2, 3, 4, 5]);
      final StatistiquesComparatives st = StatistiquesComparatives(
        depot: DepotSqlite(chemin: inMemoryDatabasePath),
      );
      //   Pronostic parfaitement ordonné ⇒ rang moyen 2.0 sur un TOP3.
      final double? rmBon = st.indicateurRangMoyen(arrivee, 3, nonClasse: 99)(
          _sel(<String>['1', '2', '3']));
      //   Pronostic désordonné ⇒ rang moyen plus grand.
      final double? rmMauvais = st.indicateurRangMoyen(arrivee, 3, nonClasse: 99)(
          _sel(<String>['4', '5', '1']));
      expect(rmBon, 2.0);
      expect(rmMauvais, greaterThan(rmBon!),
          reason: 'un moins bon pronostic DOIT donner un rang moyen plus grand');

      //   ⇒ et donc, la qualification doit dire « bénéfique » pour rmBon
      //     lorsque B est le mauvais et S le bon.
      final AjustementQualifie a = StatistiquesComparatives.qualifierAjustement(
        libelleIndicateur: 'Rang moyen TOP3',
        sens: SensPerformance.inferieurEstMeilleur,
        valeurB: rmMauvais,
        valeurS: rmBon,
      );
      expect(a.qualification, QualificationAjustement.benefique);
    });

    test('AJ-5.3 — TOP1 utilise bien la MÊME mesure que « Premier cheval » sur '
        'le gagnant', () {
      final StatistiquesComparatives st = StatistiquesComparatives(
        depot: DepotSqlite(chemin: inMemoryDatabasePath),
      );
      final List<List<int>> arrivee = _arrivee(<int>[7, 8, 9]);
      final List<ZtPartant> selection = _sel(<String>['7', '1', '2']);
      expect(st.indicateurPremierCheval(arrivee)(selection), 1.0);
      expect(st.indicateurTopN(arrivee, 1)(selection), 1.0);

      final List<ZtPartant> mauvaise = _sel(<String>['3', '7', '8']);
      expect(st.indicateurPremierCheval(arrivee)(mauvaise), 0.0);
      expect(st.indicateurTopN(arrivee, 1)(mauvaise), 0.0);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  AJ-6 · AGRÉGATION
  // ═══════════════════════════════════════════════════════════════════════
  group('AJ-6 · agrégation par indicateur', () {
    test('AJ-6.1 — non évaluable n\'est JAMAIS compté comme sans effet', () {
      final Map<String, BilanAjustements> bilan =
          StatistiquesComparatives.agregerAjustements(<Map<String, AjustementQualifie>>[
        <String, AjustementQualifie>{
          'TOP3': StatistiquesComparatives.qualifierAjustement(
            libelleIndicateur: 'TOP3',
            sens: SensPerformance.superieurEstMeilleur,
            valeurB: 0.5,
            valeurS: 1.0,
          ),
        },
        <String, AjustementQualifie>{
          'TOP3': StatistiquesComparatives.qualifierAjustement(
            libelleIndicateur: 'TOP3',
            sens: SensPerformance.superieurEstMeilleur,
            valeurB: 0.5,
            valeurS: 0.5,
          ),
        },
        <String, AjustementQualifie>{
          'TOP3': StatistiquesComparatives.qualifierAjustement(
            libelleIndicateur: 'TOP3',
            sens: SensPerformance.superieurEstMeilleur,
            valeurB: null,
            valeurS: 0.5,
          ),
        },
      ]);

      final BilanAjustements b = bilan['TOP3']!;
      expect(b.nbBenefiques, 1);
      expect(b.nbSansEffet, 1);
      expect(b.nbNonEvaluables, 1,
          reason: 'la valeur manquante ne devient pas un « sans effet »');
      expect(b.nbDefavorables, 0);
      expect(b.nbEvalues, 2, reason: 'les non-évaluables sont exclues');
      expect(b.nbExamines, 3);
      expect(b.tauxBenefiques, 0.5);
      expect(b.tauxSansEffet, 0.5);
    });

    test('AJ-6.2 — deux indicateurs distincts ne sont JAMAIS additionnés', () {
      final Map<String, BilanAjustements> bilan =
          StatistiquesComparatives.agregerAjustements(<Map<String, AjustementQualifie>>[
        <String, AjustementQualifie>{
          'TOP1': StatistiquesComparatives.qualifierAjustement(
            libelleIndicateur: 'TOP1',
            sens: SensPerformance.superieurEstMeilleur,
            valeurB: 1.0,
            valeurS: 0.0,
          ),
          'TOP3': StatistiquesComparatives.qualifierAjustement(
            libelleIndicateur: 'TOP3',
            sens: SensPerformance.superieurEstMeilleur,
            valeurB: 0.0,
            valeurS: 1.0,
          ),
        },
      ]);
      expect(bilan.keys.length, 2);
      expect(bilan['TOP1']!.nbDefavorables, 1);
      expect(bilan['TOP1']!.nbBenefiques, 0);
      expect(bilan['TOP3']!.nbBenefiques, 1);
      expect(bilan['TOP3']!.nbDefavorables, 0);
    });

    test('AJ-6.3 — aucun taux n\'est inventé sur une cohorte vide', () {
      final Map<String, BilanAjustements> bilan =
          StatistiquesComparatives.agregerAjustements(
              <Map<String, AjustementQualifie>>[]);
      expect(bilan, isEmpty,
          reason: 'aucune entrée n\'est créée pour un indicateur jamais mesuré');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  AJ-7 · LECTURE DES ÉTATS RÉELS
  // ═══════════════════════════════════════════════════════════════════════
  group('AJ-7 · qualification depuis les états conservés', () {
    test('AJ-7.1 — un dépôt VIDE rend non évaluable, motif nommé', () async {
      //   ★ Le dépôt est réellement OUVERT puis initialisé au schéma v6 : c'est
      //     la seule façon d'obtenir une absence d'ÉTATS, et non une erreur de
      //     connexion. Sans cela le test prouverait que le dépôt n'est pas
      //     ouvert, ce qui n'a aucun rapport avec la qualification.
      final DepotSqlite depot = DepotSqlite(
          chemin: inMemoryDatabasePath, fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      final StatistiquesComparatives st =
          StatistiquesComparatives(depot: depot);
      final AjustementQualifie a = await st.qualifierAjustementPourCourse(
        libelleIndicateur: 'TOP3',
        cleIdentite: 'course_inexistante',
        sens: SensPerformance.superieurEstMeilleur,
        P: st.indicateurTopN(_arrivee(<int>[1, 2, 3]), 3),
      );
      expect(a.qualification, QualificationAjustement.nonEvaluable);
      expect(a.valeurB, isNull);
      expect(a.valeurS, isNull);
      expect(a.motif, contains('absent'));
    });

    test('AJ-7.2 — la qualification par course couvre TOUS les indicateurs '
        'publiés, et reste non évaluable sans états conservés', () async {
      final DepotSqlite depot = DepotSqlite(
          chemin: inMemoryDatabasePath, fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      final StatistiquesComparatives st =
          StatistiquesComparatives(depot: depot);
      final Map<String, AjustementQualifie> tout =
          await st.qualifierAjustementsCourse(
        cleIdentite: 'course_inexistante',
        arrivee: _arrivee(<int>[1, 2, 3]),
      );
      expect(tout.length, 5);
      for (final AjustementQualifie a in tout.values) {
        expect(a.qualification, QualificationAjustement.nonEvaluable);
        expect(a.motif, isNotEmpty);
      }
      //   Et l'agrégation de ces non-évaluables ne produit AUCUN « sans effet ».
      final Map<String, BilanAjustements> bilan =
          StatistiquesComparatives.agregerAjustements(<Map<String, AjustementQualifie>>[
        tout,
      ]);
      for (final BilanAjustements b in bilan.values) {
        expect(b.nbSansEffet, 0);
        expect(b.nbNonEvaluables, 1);
        expect(b.nbEvalues, 0);
        expect(b.tauxBenefiques, isNull,
            reason: 'aucun taux sur une cohorte non évaluée');
      }
    });
  });
}
