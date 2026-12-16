// ═══════════════════════════════════════════════════════════════════════════
//  §3.6 — PROBABILITÉS DES PARIS COMPLEXES : PREUVES MATHÉMATIQUES
//
//  Chaque assertion est une PROPRIÉTÉ de la formule de Harville, pas une
//  valeur recopiée. Aucun test ne dépend d'un tirage, d'une horloge ou d'un
//  état : le module est pur.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/services/recherche/probabilites_paris_complexes.dart';

/// Distribution de référence : 5 partants, nette hiérarchie.
const List<double> kP = <double>[0.40, 0.25, 0.15, 0.12, 0.08];

void main() {
  // ════════════════════════════════════════════════════════════════════════
  //  N1 — ORDRE EXACT
  // ════════════════════════════════════════════════════════════════════════
  test('N1 — l ordre exact d un seul cheval EST sa probabilité de victoire', () {
    for (int i = 0; i < kP.length; i++) {
      final double p1 = probabiliteOrdreExact(kP, <int>[i]);
      expect(p1, closeTo(kP[i], 1e-15),
          reason: 'Harville à 1 place : p[i]/(1−0) = p[i] · attendu '
              '${kP[i]} pour le cheval $i');
    }
  });

  test('N1 — l ordre exact à 2 places satisfait la formule de Harville', () {
    // P(i 1er, j 2e) = p[i] · p[j]/(1 − p[i])
    final double attendu = kP[0] * kP[1] / (1.0 - kP[0]);
    final double obtenu = probabiliteOrdreExact(kP, <int>[0, 1]);
    expect(obtenu, closeTo(attendu, 1e-15),
        reason: 'formule explicite attendue $attendu, obtenue $obtenu');
  });

  test('N1 — un ordre impossible (cheval répété ou hors champ) rend 0.0', () {
    expect(probabiliteOrdreExact(kP, <int>[0, 0]), 0.0,
        reason: 'le même cheval ne peut occuper deux places');
    expect(probabiliteOrdreExact(kP, <int>[0, 99]), 0.0,
        reason: 'indice hors de la course');
    expect(probabiliteOrdreExact(kP, <int>[-1]), 0.0);
  });

  // ════════════════════════════════════════════════════════════════════════
  //  PROPRIÉTÉ CENTRALE DE NORMALISATION
  // ════════════════════════════════════════════════════════════════════════
  test('N1/N2 — la somme des ordres exacts sur k places vaut exactement 1', () {
    // Le classement réel est nécessairement l'un des k-uplets ordonnés.
    // Pour k = 3 : 5·4·3 = 60 ordres exacts, dont la somme doit valoir 1.
    final List<int> tous = <int>[0, 1, 2, 3, 4];
    double somme = 0.0;
    int compte = 0;
    for (final int a in tous) {
      for (final int b in tous) {
        if (b == a) continue;
        for (final int c in tous) {
          if (c == a || c == b) continue;
          somme += probabiliteOrdreExact(kP, <int>[a, b, c]);
          compte++;
        }
      }
    }
    expect(compte, 60, reason: '5·4·3 = 60 ordres distincts');
    expect(somme, closeTo(1.0, 1e-12),
        reason: 'Σ P(ordre exact) = 1 sur tous les k-uplets : mesuré $somme');
  });

  test('N2 — la somme des désordres sur C(n,k) combinaisons vaut exactement 1',
      () {
    for (int k = 1; k <= 5; k++) {
      final double ecart = ecartNormalisationDesordre(kP, k);
      expect(ecart, lessThan(1e-12),
          reason: 'k = $k : Σ P(désordre) sur les C(5,$k) combinaisons doit '
              'valoir 1. Écart mesuré : $ecart');
    }
  });

  // ════════════════════════════════════════════════════════════════════════
  //  N2 — DÉSORDRE
  // ════════════════════════════════════════════════════════════════════════
  test('N2 — le désordre d un ensemble à 2 chevaux = somme des deux ordres', () {
    final double attendu = probabiliteOrdreExact(kP, <int>[0, 1]) +
        probabiliteOrdreExact(kP, <int>[1, 0]);
    final double obtenu = probabiliteDesordre(kP, <int>[0, 1]);
    expect(obtenu, closeTo(attendu, 1e-15),
        reason: 'k! = 2 permutations : $attendu vs $obtenu');
    // Forme fermée de Harville : p0·p1/(1−p0) + p1·p0/(1−p1)
    final double ferme = kP[0] * kP[1] / (1.0 - kP[0]) +
        kP[1] * kP[0] / (1.0 - kP[1]);
    expect(obtenu, closeTo(ferme, 1e-15),
        reason: 'forme fermée du désordre à 2 : $ferme');
  });

  test('N2 — le désordre est STRICTEMENT plus probable que l ordre exact', () {
    final double ordre = probabiliteOrdreExact(kP, <int>[0, 1, 2]);
    final double desordre = probabiliteDesordre(kP, <int>[0, 1, 2]);
    expect(desordre, greaterThan(ordre),
        reason: 'le désordre contient l ordre et 5 autres permutations : '
            '$desordre doit dépasser $ordre');
    expect(desordre / ordre, closeTo(6.0, 2.0),
        reason: 'rapport de l ordre de k! = 6 (mesuré '
            '${(desordre / ordre).toStringAsFixed(3)})');
  });

  test('N2 — un ensemble invalide (doublon, taille > 5) rend 0.0', () {
    expect(probabiliteDesordre(kP, <int>[0, 0]), 0.0);
    expect(probabiliteDesordre(kP, <int>[0, 1, 2, 3, 4, 0]), 0.0,
        reason: 'doublon dans un ensemble');
  });

  test('N2 — monotonie : un cheval plus probable donne un désordre plus fort',
      () {
    final List<double> p2 = <double>[0.15, 0.25, 0.40, 0.12, 0.08];
    // Même ensemble {0,1} mais les probabilités de 0 et 2 sont échangées :
    // le désordre suit la masse de probabilité de l'ensemble.
    final double a = probabiliteDesordre(kP, <int>[0, 1]);
    final double b = probabiliteDesordre(p2, <int>[0, 1]);
    expect(a, greaterThan(b),
        reason: 'l ensemble {0,1} pèse 0,65 dans kP et 0,40 dans p2 : '
            '$a doit dépasser $b');
  });

  // ════════════════════════════════════════════════════════════════════════
  //  N3 — INCLUSION
  // ════════════════════════════════════════════════════════════════════════
  test('N3 — jouer TOUS les chevaux donne une probabilité de 1', () {
    final double p = probabiliteInclusion(
        kP, <int>[0, 1, 2, 3, 4],
        nbPremieres: 3);
    expect(p, closeTo(1.0, 1e-12),
        reason: 'si l on joue les 5 chevaux, les 3 premières places sont '
            'nécessairement dans le jeu : mesuré $p');
  });

  test('N3 — jouer exactement k chevaux pour k places = le désordre', () {
    final double inc =
        probabiliteInclusion(kP, <int>[0, 1, 2], nbPremieres: 3);
    final double des = probabiliteDesordre(kP, <int>[0, 1, 2]);
    expect(inc, closeTo(des, 1e-15),
        reason: 'C(3,3) = 1 sous-ensemble : l inclusion coïncide avec le '
            'désordre');
  });

  test('N3 — l inclusion croît strictement avec le nombre de chevaux joués',
      () {
    double precedent = 0.0;
    for (int m = 3; m <= 5; m++) {
      final double v = probabiliteInclusion(
          kP, <int>[for (int i = 0; i < m; i++) i],
          nbPremieres: 3);
      expect(v, greaterThanOrEqualTo(precedent),
          reason: 'ajouter un cheval au jeu ne peut pas réduire la '
              'probabilité d inclusion ($m chevaux : $v)');
      precedent = v;
    }
    expect(precedent, closeTo(1.0, 1e-12));
  });

  test('N3 — jouer moins de chevaux que de places rend 0.0', () {
    expect(
        probabiliteInclusion(kP, <int>[0, 1], nbPremieres: 3), 0.0,
        reason: 'deux chevaux ne peuvent pas occuper trois places');
  });

  // ════════════════════════════════════════════════════════════════════════
  //  N4 — PARTIELLE (Bonus 4 sur 5, Bonus 3)
  // ════════════════════════════════════════════════════════════════════════
  test('N4 — exiger TOUTES les places = la probabilité d inclusion', () {
    final double partielle = probabilitePartielle(
        kP, <int>[0, 1, 2],
        nbPremieres: 3, minimumRequis: 3);
    final double inclusion =
        probabiliteInclusion(kP, <int>[0, 1, 2], nbPremieres: 3);
    expect(partielle, closeTo(inclusion, 1e-15),
        reason: 'minimumRequis = nbPremieres ⇒ aucune place « hors jeu » '
            'autorisée, donc égalité avec l inclusion');
  });

  test('N4 — « au moins 1 » est plus probable que « au moins 2 »', () {
    final double auMoins1 = probabilitePartielle(
        kP, <int>[0, 1],
        nbPremieres: 3, minimumRequis: 1);
    final double auMoins2 = probabilitePartielle(
        kP, <int>[0, 1],
        nbPremieres: 3, minimumRequis: 2);
    expect(auMoins1, greaterThan(auMoins2),
        reason: 'l événement « au moins 1 » CONTIENT « au moins 2 » : '
            '$auMoins1 doit dépasser $auMoins2');
    expect(auMoins1, lessThanOrEqualTo(1.0));
  });

  test('N4 — Bonus 4 sur 5 : au moins 4 des 5 premiers dans le jeu', () {
    final double bonus = probabilitePartielle(
        kP, <int>[0, 1, 2, 3],
        nbPremieres: 5, minimumRequis: 4);
    // Le jeu de 4 chevaux ne peut pas contenir les 5 premiers : il faut donc
    // exactement 4 d'entre eux classés dans les 5 premières places.
    expect(bonus, greaterThan(0.0),
        reason: 'un jeu de 4 chevaux parmi 5 partants a une probabilité non '
            'nulle de placer 4 des 5 premiers');
    expect(bonus, lessThanOrEqualTo(1.0));
  });

  test('N4 — minimumRequis > nbPremieres rend 0.0 (exigence impossible)', () {
    expect(
        probabilitePartielle(kP, <int>[0, 1, 2],
            nbPremieres: 3, minimumRequis: 4),
        0.0);
  });

  // ════════════════════════════════════════════════════════════════════════
  //  N5 — COMBINAISON PMU
  // ════════════════════════════════════════════════════════════════════════
  test('N5 — en règle « ordre inclus », le désordre n est pas recompté', () {
    final double inclus = probabiliteCombinaisonPmu(
      kP,
      combinaison: <int>[0, 1, 2],
      ordreJoue: <int>[0, 1, 2],
      regle: RegleOrdrePmu.ordreInclus,
    );
    expect(inclus, closeTo(probabiliteDesordre(kP, <int>[0, 1, 2]), 1e-15),
        reason: 'l ordre exact est déjà compté dans le désordre : l ajouter '
            'serait payer deux fois le même ticket');
  });

  test('N5 — en règle « ordre séparé », la catégorie désordre reste le désordre',
      () {
    final double separe = probabiliteCombinaisonPmu(
      kP,
      combinaison: <int>[0, 1, 2],
      ordreJoue: <int>[0, 1, 2],
      regle: RegleOrdrePmu.ordreSepare,
    );
    expect(separe, closeTo(probabiliteDesordre(kP, <int>[0, 1, 2]), 1e-15),
        reason: 'les deux catégories sont distinctes ; la probabilité de la '
            'catégorie désordre est inchangée');
    // L'ordre exact, lui, reste lisible séparément.
    expect(probabiliteOrdreExact(kP, <int>[0, 1, 2]),
        lessThan(separe));
  });

  // ════════════════════════════════════════════════════════════════════════
  //  N6 — NOMBRE DE COMBINAISONS
  // ════════════════════════════════════════════════════════════════════════
  test('N6 — le nombre de combinaisons reproduit les valeurs du barème PMU', () {
    expect(nombreCombinaisonsN6(6, 5), 6,
        reason: 'C(6,5) = 6 : un Quinté+ désordre à 6 chevaux = 6 combinaisons');
    expect(nombreCombinaisonsN6(5, 5), 1);
    expect(nombreCombinaisonsN6(5, 3), 10, reason: 'C(5,3) = 10');
    expect(nombreCombinaisonsN6(8, 4), 70, reason: 'C(8,4) = 70');
    expect(nombreCombinaisonsN6(7, 2), 21);
  });

  test('N6 — en ordre, les arrangements valent n!/(n−k)!', () {
    expect(nombreCombinaisonsN6(5, 3, ordre: true), 60, reason: '5·4·3 = 60');
    expect(nombreCombinaisonsN6(5, 2, ordre: true), 20);
    expect(nombreCombinaisonsN6(5, 1, ordre: true), 5);
  });

  test('N6 — le nombre de combinaisons ÉGALE le nombre de termes sommés', () {
    // Contrôle croisé : la somme de l inclusion sur 4 chevaux pour 2 places
    // porte sur C(4,2) = 6 sous-ensembles. On vérifie que le compte annoncé
    // par N6 correspond bien au nombre de termes réellement sommé.
    final int attendu = nombreCombinaisonsN6(4, 2);
    expect(attendu, 6);
    // Somme manuelle des 6 désordres : elle doit égaler l inclusion.
    const List<int> joues = <int>[0, 1, 2, 3];
    double manuel = 0.0;
    for (int i = 0; i < 4; i++) {
      for (int j = i + 1; j < 4; j++) {
        manuel += probabiliteDesordre(kP, <int>[joues[i], joues[j]]);
      }
    }
    final double fonction = probabiliteInclusion(kP, joues, nbPremieres: 2);
    expect(fonction, closeTo(manuel, 1e-15),
        reason: 'inclusion = somme des C(4,2) = 6 désordres : '
            '$fonction vs $manuel');
  });

  // ════════════════════════════════════════════════════════════════════════
  //  GARDES NUMÉRIQUES
  // ════════════════════════════════════════════════════════════════════════
  test('normalisation — une distribution quelconque est ramenée à 1', () {
    final Map<String, double> brut = <String, double>{
      '1': 4.0,
      '2': 3.0,
      '3': 2.0,
      '4': 1.0,
    };
    final Map<String, double> n = normaliserProbabilites(brut);
    final double somme = n.values.reduce((double a, double b) => a + b);
    expect(somme, closeTo(1.0, 1e-15));
    expect(n['1'], closeTo(0.4, 1e-15));
  });

  test('normalisation — une somme nulle rend une distribution UNIFORME', () {
    final Map<String, double> n =
        normaliserProbabilites(<String, double>{'1': 0.0, '2': 0.0});
    expect(n['1'], closeTo(0.5, 1e-15),
        reason: 'aucune masse : mieux vaut une table neutre qu un NaN');
    expect(n['2'], closeTo(0.5, 1e-15));
  });

  test('normalisation — une valeur négative est ramenée à 0, pas propagée', () {
    final Map<String, double> n = normaliserProbabilites(
        <String, double>{'1': 0.6, '2': 0.4, '3': -0.5});
    expect(n['3'], 0.0);
    final double somme = n.values.reduce((double a, double b) => a + b);
    expect(somme, closeTo(1.0, 1e-15));
  });

  test('GARDE — aucun quotient par zéro : p = [1.0, 0.0, 0.0]', () {
    const List<double> p = <double>[1.0, 0.0, 0.0];
    // Le favori certain occupe la 1ʳᵉ place, reste = 0 pour la suite.
    expect(probabiliteOrdreExact(p, <int>[0, 1]), 0.0,
        reason: 'reste = 1 − 1 = 0 : la suite est impossible, donc 0.0 — '
            'jamais une division par zéro');
    expect(probabiliteOrdreExact(p, <int>[0]), closeTo(1.0, 1e-15));
    // Le désordre {0,1} reste bien défini et nul.
    expect(probabiliteDesordre(p, <int>[0, 1]), 0.0);
  });

  test('GARDE — une table vide rend 0.0 partout, sans exception', () {
    const List<double> vide = <double>[];
    expect(probabiliteOrdreExact(vide, <int>[0]), 0.0);
    expect(probabiliteDesordre(vide, <int>[0]), 0.0);
    expect(probabiliteInclusion(vide, <int>[0], nbPremieres: 1), 0.0);
    expect(
        probabilitePartielle(vide, <int>[0], nbPremieres: 1, minimumRequis: 1),
        0.0);
    expect(normaliserProbabilites(<String, double>{}), isEmpty);
  });

  test('GARDE — toutes les probabilités restent dans [0 ; 1]', () {
    final List<int> tous = <int>[0, 1, 2, 3, 4];
    for (int a = 0; a < 5; a++) {
      for (int b = 0; b < 5; b++) {
        if (b == a) continue;
        final double v = probabiliteOrdreExact(kP, <int>[a, b]);
        expect(v, inInclusiveRange(0.0, 1.0));
      }
    }
    for (int k = 1; k <= 5; k++) {
      final double v = probabiliteInclusion(kP, tous, nbPremieres: k);
      expect(v, inInclusiveRange(0.0, 1.0),
          reason: 'inclusion sur les 5 chevaux, $k places');
    }
  });
}
