// ═══════════════════════════════════════════════════════════════════════════
//  §9 — HARNAIS DE VALIDATION DU RACCORDEMENT DES PARIS COMPLEXES
//
//  ── PRINCIPE DE MESURE ────────────────────────────────────────────────────
//
//  AUCUNE valeur attendue n'est recopiée depuis le module testé. Toutes les
//  probabilités de référence ont été calculées par ÉNUMÉRATION EXHAUSTIVE
//  indépendante (script `/tmp/verif9.py`, permutations et combinaisons
//  explicites de itertools), puis inscrites ici comme CONSTANTES LITTÉRALES.
//  Le harnais vérifie donc que le module retrouve une valeur qu'il n'a pas
//  produite : c'est un témoin EXTERNE, pas une relecture de sa propre sortie.
//
//  Les grandeurs couvertes, une par une :
//    N1 ordre exact · N2 désordre · N3 inclusion · N4 partiel et Bonus ·
//    N5 combinaison opérateur · N6 nombre de combinaisons.
//  Puis les QUATRE grandeurs que le §9 interdit de confondre :
//    ① P(réussite du pronostic IA)  ② P(réussite du pari joué)
//    ③ P(gain officiel)             ④ espérance de rendement.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/recherche/probabilites_pari_ia.dart';
import 'package:pronostic_hippique/services/recherche/probabilites_paris_complexes.dart';

/// Distribution A — 5 partants. Somme exactement 1.
/// Référence : calcul indépendant, `sum(pA) = 1.000000000000000`.
const List<double> kP = <double>[0.40, 0.25, 0.18, 0.10, 0.07];

/// Distribution B — 8 partants (donc 3 places payées au Simple Placé).
const List<double> kPB = <double>[
  0.30, 0.20, 0.14, 0.10, 0.08, 0.07, 0.06, 0.05,
];

const double kTol = 1e-12;

/// Construit la distribution A sous forme de `Map` indexée « 1 »..« 5 ».
Map<String, double> _mapA() => <String, double>{
      for (int i = 0; i < kP.length; i++) '${i + 1}': kP[i],
    };

Map<String, double> _mapB() => <String, double>{
      for (int i = 0; i < kPB.length; i++) '${i + 1}': kPB[i],
    };

void main() {
  // ═══════════════════════════════════════════════════════════════════════
  //  N-1 — LES PRIMITIVES N1 À N6, CONTRE L'ÉNUMÉRATION EXHAUSTIVE
  // ═══════════════════════════════════════════════════════════════════════
  group('N-1 — primitives N1 à N6 contre énumération exhaustive', () {
    test('N-1.1 — N1 ordre exact : la probabilité du favori est SA probabilité',
        () {
      // Pour un ordre de LONGUEUR 1, N1 vaut exactement p[0] : la probabilité
      // de victoire. C'est le seul cas où les deux grandeurs coïncident, et
      // c'est ce qui rend le témoin lisible.
      expect(probabiliteOrdreExact(kP, <int>[0]), closeTo(0.40, kTol));
      expect(probabiliteOrdreExact(kP, <int>[1]), closeTo(0.25, kTol));
    });

    test('N-1.2 — N1 ordre exact sur 3 chevaux : 0,085714285714286', () {
      // Calcul indépendant : p0 · p1/(1−p0) · p2/(1−p0−p1)
      //   = 0,40 · 0,25/0,60 · 0,18/0,35 = 0,0857142857142857…
      expect(probabiliteOrdreExact(kP, <int>[0, 1, 2]),
          closeTo(0.085714285714286, 1e-14));
    });

    test('N-1.3 — N1 refuse un ordre IMPOSSIBLE sans inventer de valeur', () {
      expect(probabiliteOrdreExact(kP, <int>[0, 0]), 0.0,
          reason: 'cheval répété : ordre impossible');
      expect(probabiliteOrdreExact(kP, <int>[9]), 0.0,
          reason: 'indice hors distribution');
      expect(probabiliteOrdreExact(const <double>[], <int>[0]), 0.0);
      expect(probabiliteOrdreExact(kP, const <int>[]), 0.0);
      // Masse épuisée : p = [1,0,0] puis deux chevaux → le second facteur
      // aurait un dénominateur nul. Doit rendre 0, jamais NaN ni infini.
      expect(probabiliteOrdreExact(const <double>[1.0, 0.0, 0.0], <int>[0, 1]),
          0.0);
    });

    test('N-1.4 — N2 désordre = SOMME des N1 sur les permutations', () {
      // 0,300000000000000 (calcul indépendant)
      expect(probabiliteDesordre(kP, <int>[0, 1]), closeTo(0.30, 1e-14));
      // Sur 3 chevaux : 0,358595268659454
      expect(probabiliteDesordre(kP, <int>[0, 1, 2]),
          closeTo(0.358595268659454, 1e-14));
      // ⚠️ Le désordre CONTIENT l'ordre exact : il ne peut pas être inférieur.
      expect(
        probabiliteDesordre(kP, <int>[0, 1, 2]),
        greaterThan(probabiliteOrdreExact(kP, <int>[0, 1, 2])),
        reason: 'le désordre somme TOUTES les permutations, ordre compris',
      );
    });

    test('N-1.5 — N2 : la somme sur tous les sous-ensembles vaut EXACTEMENT 1',
        () {
      // C'est la propriété qui prouve que N2 est une probabilité et non un
      // score : un et un seul sous-ensemble est le classement réel.
      for (final int k in <int>[1, 2, 3]) {
        double total = 0.0;
        final List<int> tous = <int>[for (int i = 0; i < kP.length; i++) i];
        for (final List<int> s in _sousEnsembles(tous, k)) {
          total += probabiliteDesordre(kP, s);
        }
        expect(total, closeTo(1.0, 1e-12),
            reason: 'k=$k : la distribution doit être normalisée');
      }
    });

    test('N-1.6 — N3 inclusion : le jeu CONTIENT les k premiers', () {
      // N3 exige |joues| ≥ k. Sur un jeu de 2 chevaux pour 2 places :
      // 0,300000000000000 (identique au désordre, le jeu est exactement le
      // classement).
      expect(probabiliteInclusion(kP, <int>[0, 1], nbPremieres: 2),
          closeTo(0.30, 1e-14));
      // ⚠️ TÉMOIN DISCRIMINANT : pour le PLACÉ sur UN SEUL cheval, N3 rend 0 —
      //    ce n'est PAS la grandeur cherchée. Le harnais le CONSTATE pour que
      //    le choix de N4 en production soit justifié par une mesure, pas par
      //    une intuition.
      expect(probabiliteInclusion(kP, <int>[0], nbPremieres: 3), 0.0,
          reason: 'N3 sur 1 cheval pour 3 places : impossible par définition');
    });

    test('N-1.7 — N4 partiel : au moins m des k premiers', () {
      // Tiercé de l'application, m = 2 sur 3 : 0,933940460106854
      expect(
        probabilitePartielle(kP, <int>[0, 1, 2],
            nbPremieres: 3, minimumRequis: 2),
        closeTo(0.933940460106854, 1e-14),
      );
      // Quarté+, m = 3 sur 4 : 1,0 (les 4 chevaux joués couvrent les 4 places).
      expect(
        probabilitePartielle(kP, <int>[0, 1, 2, 3],
            nbPremieres: 4, minimumRequis: 3),
        closeTo(1.0, 1e-14),
      );
    });

    test('N-1.8 — N4 avec m = |joues| : c\'est le PLACÉ, et il somme à k', () {
      // TÉMOIN ARITHMÉTIQUE DÉCISIF : Σᵢ P(le cheval i est dans le top 3)
      // doit valoir EXACTEMENT 3, puisque 3 chevaux occupent 3 places.
      // C'est ce qui prouve que N4(m = 1, k = 3) mesure bien « être dans les
      // trois premiers » et non autre chose.
      double somme = 0.0;
      for (int i = 0; i < kP.length; i++) {
        somme += probabilitePartielle(kP, <int>[i],
            nbPremieres: 3, minimumRequis: 1);
      }
      expect(somme, closeTo(3.0, 1e-12),
          reason: 'trois places ⇒ la somme des appartenances vaut 3');
      // Valeur du favori : 0,884810529782880 (calcul indépendant).
      expect(
        probabilitePartielle(kP, <int>[0],
            nbPremieres: 3, minimumRequis: 1),
        closeTo(0.884810529782880, 1e-14),
      );
    });

    test('N-1.9 — N5 combinaison opérateur : l\'ordre n\'est jamais compté deux fois',
        () {
      // Règle `ordreInclus` : la valeur rendue est le désordre, point.
      final double inclus = probabiliteCombinaisonPmu(
        kP,
        combinaison: <int>[0, 1],
        ordreJoue: <int>[0, 1],
        regle: RegleOrdrePmu.ordreInclus,
      );
      expect(inclus, closeTo(0.30, 1e-14));
      // Règle `ordreSepare` : idem, car l'ordre est une AUTRE catégorie lue
      // ailleurs. Un même ticket ne peut pas être payé deux fois.
      final double separe = probabiliteCombinaisonPmu(
        kP,
        combinaison: <int>[0, 1],
        ordreJoue: <int>[0, 1],
        regle: RegleOrdrePmu.ordreSepare,
      );
      expect(separe, closeTo(0.30, 1e-14));
      expect(inclus, closeTo(separe, kTol),
          reason: 'aucune des deux règles ne cumule les catégories');
    });

    test('N-1.10 — N6 nombre de combinaisons et coût du ticket', () {
      // C(3,3) = 1 ; 3! = 6 ; C(4,4) = 1 ; 4! = 24 (calcul indépendant).
      expect(nombreCombinaisonsN6(3, 3), 1);
      expect(nombreCombinaisonsN6(3, 3, ordre: true), 6);
      expect(nombreCombinaisonsN6(4, 4), 1);
      expect(nombreCombinaisonsN6(4, 4, ordre: true), 24);
      // Un multi de 6 chevaux pour 5 places au Quinté+ désordre = C(6,5) = 6.
      expect(nombreCombinaisonsN6(6, 5), 6);
      // Cas dégénérés : jamais de valeur négative inventée.
      expect(nombreCombinaisonsN6(-1, 2), 0);
      expect(nombreCombinaisonsN6(2, 5), 0);
    });

    test('N-1.11 — garde de normalisation : aucun NaN possible', () {
      expect(normaliserProbabilites(const <String, double>{}),
          isEmpty);
      // Somme nulle : distribution UNIFORME, jamais un quotient par zéro.
      final Map<String, double> uni =
          normaliserProbabilites(<String, double>{'1': 0.0, '2': 0.0});
      expect(uni['1'], closeTo(0.5, kTol));
      expect(uni['2'], closeTo(0.5, kTol));
      // Valeur négative : neutralisée à 0, pas propagée.
      final Map<String, double> neg = normaliserProbabilites(
          <String, double>{'1': 2.0, '2': -1.0});
      expect(neg['2'], 0.0);
      expect(neg['1'], closeTo(1.0, kTol));
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  P-1 — LES QUATRE GRANDEURS DU §9, DISTINGUÉES ET MESURÉES
  // ═══════════════════════════════════════════════════════════════════════
  group('P-1 — les quatre grandeurs du §9 sont distinctes', () {
    test('P-1.1 — Simple Gagnant : ①②③ coïncident, ④ dépend du rapport', () {
      final ProbabilitesPariIa r = probabilitesPourPari(
        typePari: 'Simple Gagnant',
        numeros: <String>['1'],
        probabilitesVictoireBrutes: _mapA(),
        nbPartants: 5,
        rapportOfficiel: 4.2,
        miseUnitaire: 2.0,
      );
      expect(r.exploitable, isTrue);
      // ① = ② = ③ = p[0] = 0,40 : pour un Gagnant sec, la convention de
      // l'application, la règle du ticket et la règle de l'opérateur sont
      // nécessairement IDENTIQUES. C'est le seul pari dans ce cas.
      expect(r.probabiliteReussitePronostic, closeTo(0.40, kTol));
      expect(r.probabiliteReussitePari, closeTo(0.40, kTol));
      expect(r.probabiliteGainOfficiel, closeTo(0.40, kTol));
      // ④ = 0,40 · 4,2 / 2,0 = 0,84
      expect(r.esperanceRendement, closeTo(0.40 * 4.2 / 2.0, 1e-12));
      expect(r.coutTotal, closeTo(2.0, kTol),
          reason: 'N6 = 1 combinaison ⇒ coût = 1 × mise');
      expect(r.nbCombinaisons, 1);
    });

    test('P-1.2 — Tiercé : la convention de l\'app est PLUS PERMISSIVE que l\'opérateur',
        () {
      // C'est LE point du §9 : ne pas annoncer un taux de réussite qui ne
      // correspond à aucun versement.
      final ProbabilitesPariIa r = probabilitesPourPari(
        typePari: 'Tiercé',
        numeros: <String>['1', '2', '3'],
        probabilitesVictoireBrutes: _mapB(),
        nbPartants: 8,
      );
      // ① convention de l'application (au moins 2 des 3) : 0,659482731073614
      expect(r.probabiliteReussitePronostic,
          closeTo(0.659482731073614, 1e-14));
      expect(r.conventionPronostic,
          ConventionReussitePronostic.tierceAuMoinsDeux);
      // ② pari joué en désordre : 0,114578677136817
      expect(r.probabiliteReussitePari, closeTo(0.114578677136817, 1e-14));
      // ③ gain officiel : le désordre payé contient déjà l'ordre exact.
      //    Le référentiel n'énumère AUCUN bonus pour le Tiercé : ③ = ②.
      expect(r.probabiliteGainOfficiel, closeTo(0.114578677136817, 1e-14));
      // ⚠️ TÉMOIN DISCRIMINANT : ① dépasse ③ de plus de 54 points. Confondre
      //    les deux reviendrait à annoncer 66 % de réussite sur un pari qui
      //    n'est payé que dans 11 % des cas.
      expect(r.ecartConventionVsOfficiel, greaterThan(0.54),
          reason: 'écart mesuré = ${r.ecartConventionVsOfficiel}');
      // ④ inconnue : aucun rapport, aucune mise → null, JAMAIS 0.
      expect(r.esperanceRendement, isNull,
          reason: 'sans rapport ni mise, le rendement est INCONNU');
      expect(r.coutTotal, isNull);
      expect(r.coteConnue, isFalse);
    });

    test('P-1.3 — Tiercé : ④ connue quand rapport ET mise sont fournis', () {
      final ProbabilitesPariIa r = probabilitesPourPari(
        typePari: 'Tiercé',
        numeros: <String>['1', '2', '3'],
        probabilitesVictoireBrutes: _mapB(),
        nbPartants: 8,
        rapportOfficiel: 42.0,
        miseUnitaire: 2.0,
      );
      // 0,114578677136817 · 42 / 2 = 2,406152219873151
      expect(r.esperanceRendement, closeTo(2.406152219873151, 1e-12));
      expect(r.rapportUtilise, closeTo(42.0, kTol));
      expect(r.coutTotal, closeTo(2.0, kTol));
    });

    test('P-1.4 — Tiercé dans l\'ORDRE : ② devient l\'ordre exact', () {
      final ProbabilitesPariIa r = probabilitesPourPari(
        typePari: 'Tiercé Ordre',
        numeros: <String>['1', '2', '3'],
        probabilitesVictoireBrutes: _mapB(),
        nbPartants: 8,
        avecOrdre: true,
      );
      // ② = ordre exact de {0,1,2} sur la distribution B.
      final double ordreExact = probabiliteOrdreExact(kPB, <int>[0, 1, 2]);
      expect(r.probabiliteReussitePari, closeTo(ordreExact, 1e-14));
      // ③ = union(ordre exact, désordre) = désordre, qui contient l'ordre.
      expect(r.probabiliteGainOfficiel,
          closeTo(0.114578677136817, 1e-14));
      // L'ordre exact est STRICTEMENT plus petit que le désordre : le ticket
      // « dans l'ordre » est donc plus dur à gagner, et le harnais le mesure.
      expect(r.probabiliteReussitePari,
          lessThan(r.probabiliteGainOfficiel),
          reason: 'un ticket dans l\'ordre est plus exigeant');
    });

    test('P-1.5 — Quarté+ : ③ inclut le Bonus, ② non', () {
      final ProbabilitesPariIa r = probabilitesPourPari(
        typePari: 'Quarté+',
        numeros: <String>['1', '2', '3', '4'],
        probabilitesVictoireBrutes: _mapB(),
        nbPartants: 8,
      );
      // ① convention app : au moins 3 des 4 → 0,610383555364805
      expect(r.probabiliteReussitePronostic,
          closeTo(0.610383555364805, 1e-14));
      // ② désordre strict : 0,095723906619814
      expect(r.probabiliteReussitePari, closeTo(0.095723906619814, 1e-14));
      // ③ l'opérateur paie AUSSI le Bonus (au moins 3 des 4) : la catégorie
      //    la plus large l'emporte, donc ③ = 0,610383555364805.
      expect(r.probabiliteGainOfficiel,
          closeTo(0.610383555364805, 1e-14));
      // ⚠️ ③ > ② PROUVE que les deux grandeurs sont distinctes sur ce pari.
      expect(r.probabiliteGainOfficiel,
          greaterThan(r.probabiliteReussitePari + 0.5));
    });

    test('P-1.6 — Quinté+ : quatre grandeurs, quatre valeurs différentes', () {
      final ProbabilitesPariIa r = probabilitesPourPari(
        typePari: 'Quinté+',
        numeros: <String>['1', '2', '3', '4', '5'],
        probabilitesVictoireBrutes: _mapB(),
        nbPartants: 8,
        rapportOfficiel: 1500.0,
        miseUnitaire: 2.0,
      );
      // ① au moins 4 des 5 → 0,631954188169307
      expect(r.probabiliteReussitePronostic,
          closeTo(0.631954188169307, 1e-14));
      // ② désordre strict → 0,099834982412185
      expect(r.probabiliteReussitePari, closeTo(0.099834982412185, 1e-14));
      // ③ Bonus 4 sur 5 inclus → la plus large
      expect(r.probabiliteGainOfficiel,
          closeTo(0.631954188169307, 1e-14));
      // ④ = 0,631954188169307 · 1500 / 2
      expect(r.esperanceRendement,
          closeTo(0.631954188169307 * 1500.0 / 2.0, 1e-9));
      // Les quatre valeurs sont DISTINCTES deux à deux (sauf ①=③ par
      // coïncidence de la catégorie la plus large) : on vérifie au moins que
      // ② diffère des autres, ce qui interdit de les confondre.
      expect(r.probabiliteReussitePari,
          isNot(closeTo(r.probabiliteReussitePronostic, 0.01)));
    });

    test('P-1.7 — Simple Placé : N4 et non N3, vérifié sur la valeur', () {
      final ProbabilitesPariIa r = probabilitesPourPari(
        typePari: 'Simple Placé',
        numeros: <String>['1'],
        probabilitesVictoireBrutes: _mapA(),
        nbPartants: 5,
      );
      // 5 partants ⇒ 2 places payées. Valeur : 0,695690182708279
      expect(r.probabiliteReussitePari, closeTo(0.695690182708279, 1e-14));
      expect(r.conventionPronostic, ConventionReussitePronostic.dansLesPlaces);
      // ⚠️ ANTI-RÉGRESSION : si quelqu'un rebranchait N3 ici, la valeur
      //    tomberait à 0,0 et l'assertion échouerait immédiatement.
      expect(r.probabiliteReussitePari, greaterThan(0.5));
    });

    test('P-1.8 — 8 partants ⇒ 3 places payées, et la valeur change', () {
      final ProbabilitesPariIa r5 = probabilitesPourPari(
        typePari: 'Simple Placé',
        numeros: <String>['1'],
        probabilitesVictoireBrutes: _mapB(),
        nbPartants: 8,
      );
      // 8 partants ⇒ 3 places. Valeur : 0,723539297030794
      expect(r5.probabiliteReussitePari, closeTo(0.723539297030794, 1e-14));
      // Témoin de la règle de l'opérateur : 7 partants ⇒ 2 places seulement.
      expect(placesPayeesPlaces(7), 2);
      expect(placesPayeesPlaces(8), 3);
      expect(placesPayeesPlaces(16), 3);
    });

    test('P-1.9 — Couplé Placé : les DEUX chevaux dans les trois premiers', () {
      final ProbabilitesPariIa r = probabilitesPourPari(
        typePari: 'Couplé Placé',
        numeros: <String>['1', '2'],
        probabilitesVictoireBrutes: _mapA(),
        nbPartants: 5,
      );
      // 0,658480623678531 (calcul indépendant)
      expect(r.probabiliteReussitePari, closeTo(0.658480623678531, 1e-14));
      expect(r.conventionPronostic, ConventionReussitePronostic.coupleParmiTrois);
    });

    test('P-1.10 — Couplé Gagnant : les deux premiers, ordre indifférent', () {
      final ProbabilitesPariIa r = probabilitesPourPari(
        typePari: 'Couplé Gagnant',
        numeros: <String>['1', '2'],
        probabilitesVictoireBrutes: _mapA(),
        nbPartants: 5,
      );
      expect(r.probabiliteReussitePari, closeTo(0.30, 1e-14));
      expect(r.conventionPronostic,
          ConventionReussitePronostic.coupleDeuxPremiers);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  G-1 — GARDE DE COHÉRENCE : aucune entrée ne produit de valeur inventée
  // ═══════════════════════════════════════════════════════════════════════
  group('G-1 — refus explicites, jamais de valeur inventée', () {
    test('G-1.1 — distribution vide ⇒ inexploitable, espérance null', () {
      final ProbabilitesPariIa r = probabilitesPourPari(
        typePari: 'Tiercé',
        numeros: <String>['1'],
        probabilitesVictoireBrutes: const <String, double>{},
        nbPartants: 8,
      );
      expect(r.exploitable, isFalse);
      expect(r.motifInexploitabilite, isNotNull);
      expect(r.esperanceRendement, isNull);
      expect(r.nbCombinaisons, 0);
    });

    test('G-1.2 — numéro absent de la distribution ⇒ refus nommé', () {
      final ProbabilitesPariIa r = probabilitesPourPari(
        typePari: 'Tiercé',
        numeros: <String>['9'],
        probabilitesVictoireBrutes: _mapA(),
        nbPartants: 5,
      );
      expect(r.exploitable, isFalse);
      expect(r.motifInexploitabilite, contains('9'));
    });

    test('G-1.3 — numéro répété ⇒ refus nommé', () {
      final ProbabilitesPariIa r = probabilitesPourPari(
        typePari: 'Couplé Gagnant',
        numeros: <String>['1', '1'],
        probabilitesVictoireBrutes: _mapA(),
        nbPartants: 5,
      );
      expect(r.exploitable, isFalse);
      expect(r.motifInexploitabilite, contains('répété'));
    });

    test('G-1.4 — type non couvert ⇒ refus explicite, jamais un zéro silencieux',
        () {
      final ProbabilitesPariIa r = probabilitesPourPari(
        typePari: 'Trio',
        numeros: <String>['1', '2', '3'],
        probabilitesVictoireBrutes: _mapA(),
        nbPartants: 5,
      );
      expect(r.exploitable, isFalse);
      expect(r.motifInexploitabilite, contains('non couvert'));
    });

    test('G-1.5 — rapport nul ou négatif ⇒ espérance null, jamais 0', () {
      for (final double? rapport in <double?>[0.0, -3.0]) {
        final ProbabilitesPariIa r = probabilitesPourPari(
          typePari: 'Simple Gagnant',
          numeros: <String>['1'],
          probabilitesVictoireBrutes: _mapA(),
          nbPartants: 5,
          rapportOfficiel: rapport,
          miseUnitaire: 2.0,
        );
        expect(r.esperanceRendement, isNull,
            reason: 'rapport $rapport : aucun rendement calculable');
        expect(r.coteConnue, isFalse);
        // La probabilité, elle, reste parfaitement définie : un rapport
        // inconnu n'empêche pas de connaître la chance de gagner.
        expect(r.probabiliteGainOfficiel, closeTo(0.40, kTol));
      }
    });

    test('G-1.6 — mise nulle ⇒ coût et espérance inconnus, probabilité intacte',
        () {
      final ProbabilitesPariIa r = probabilitesPourPari(
        typePari: 'Simple Gagnant',
        numeros: <String>['1'],
        probabilitesVictoireBrutes: _mapA(),
        nbPartants: 5,
        rapportOfficiel: 4.2,
        miseUnitaire: 0.0,
      );
      expect(r.esperanceRendement, isNull);
      expect(r.coutTotal, isNull);
      expect(r.probabiliteGainOfficiel, closeTo(0.40, kTol));
    });

    test('G-1.7 — la distribution est NORMALISÉE, pas seulement lue', () {
      // Le module reçoit une somme de 10 : il doit rendre la même chose
      // qu'avec la distribution normalisée, sinon β et l'échelle changeraient
      // le résultat du pari.
      final Map<String, double> brute = <String, double>{
        for (final MapEntry<String, double> e in _mapA().entries)
          e.key: e.value * 10.0,
      };
      final ProbabilitesPariIa normalisee = probabilitesPourPari(
        typePari: 'Simple Gagnant',
        numeros: <String>['1'],
        probabilitesVictoireBrutes: _mapA(),
        nbPartants: 5,
      );
      final ProbabilitesPariIa decalee = probabilitesPourPari(
        typePari: 'Simple Gagnant',
        numeros: <String>['1'],
        probabilitesVictoireBrutes: brute,
        nbPartants: 5,
      );
      expect(decalee.probabiliteGainOfficiel,
          closeTo(normalisee.probabiliteGainOfficiel, 1e-14));
      // La distribution rendue somme à 1 : c'est vérifiable et vérifié.
      double somme = 0.0;
      decalee.probabilitesVictoire.forEach((String _, double v) => somme += v);
      expect(somme, closeTo(1.0, 1e-12));
    });

    test('G-1.8 — le module ne nomme NI gradient NI discipline supprimés', () {
      // Garde statique : le raccordement du §9 ne doit pas réintroduire un
      // mécanisme retiré au §4, ni toucher aux poids.
      final String src =
          File('lib/services/recherche/probabilites_pari_ia.dart')
              .readAsStringSync();
      for (final String interdit in <String>[
        '_apprendreParGradient',
        '_apprendreParDiscipline',
        'poidsParDiscipline',
        'DateTime.now()',
        'SharedPreferences',
      ]) {
        expect(src.contains(interdit), isFalse,
            reason: '« $interdit » ne doit pas apparaître dans le §9');
      }
      // Témoin de non-vacuité : le fichier a bien été lu en entier.
      expect(src.length, greaterThan(10000),
          reason: 'mesure=${src.length} caractères');
      expect(src.contains('probabilitesPourPari('), isTrue);
    });
  });
}

/// Sous-ensembles de taille [k], pour le témoin de normalisation N2.
List<List<int>> _sousEnsembles(List<int> source, int k) {
  if (k <= 0) return <List<int>>[<int>[]];
  if (source.length < k) return <List<int>>[];
  final List<List<int>> out = <List<int>>[];
  void rec(int debut, List<int> courant) {
    if (courant.length == k) {
      out.add(List<int>.from(courant));
      return;
    }
    for (int i = debut; i < source.length; i++) {
      courant.add(source[i]);
      rec(i + 1, courant);
      courant.removeLast();
    }
  }

  rec(0, <int>[]);
  return out;
}
