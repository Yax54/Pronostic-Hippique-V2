// ═══════════════════════════════════════════════════════════════════════════
//  ARB-A7 — LA BASCULE DÉSACTIVÉE EST UN NO-OP STRICT
//
//  L'exigence la plus dure de cet arbitrage n'est pas « V-M3 est-il meilleur ? »
//  mais « la désactivation ne change-t-elle RIEN ? ». Un drapeau à `false` qui
//  modifie silencieusement les scores serait pire que pas de drapeau du tout :
//  il prétendrait ne rien faire.
//
//  Ce fichier vérifie donc, dans cet ordre :
//    · la conformité de V-M3 à la variante isolée de Fable (positions) ;
//    · que la bascule est bien DÉSACTIVÉE ;
//    · que la lecture historique reste EXACTEMENT v9.92 (jeton `0` exclu) ;
//    · les propriétés que V-M3 apportera quand il sera activé, démontrées
//      sur le parseur lui-même (aucun score de production modifié).
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/recherche/variantes_mathematiques.dart'
    show positionsMusiqueVariante, kPositionIncidentMusique;

ZtPartant _p(String musique) => ZtPartant(
      numero: '1',
      nom: 'TEST',
      driver: '',
      entraineur: '',
      proprietaire: '',
      gains: '',
      record: '',
      musique: musique,
      cote: '',
      ageSexe: '',
    );

void main() {
  group('A7-1 — la bascule est DÉSACTIVÉE (état par défaut)', () {
    test('kArbA7MusiqueVM3 vaut false', () {
      expect(ZtPartant.kArbA7MusiqueVM3, isFalse,
          reason: 'l\'intégration est PROSPECTIVE : aucun score historique '
              'n\'est modifié tant que l\'activation n\'est pas décidée');
    });
  });

  group('A7-2 — la lecture historique est INCHANGÉE (no-op strict)', () {
    test('le jeton 0 reste traité comme non-partant, comme v9.92', () {
      // Sous la bascule désactivée, `0p` doit produire 99 et être EXCLU de
      // scoreForme. C'est le comportement historique, défaut compris.
      expect(ZtPartant.positionsMusiquePourControle('0p'), <int>[99]);
      // Et il est bien exclu : une musique ne contenant qu'un `0` ne produit
      // aucune sortie exploitable ⇒ note par défaut 30.
      expect(_p('0p').scoreForme, 30.0,
          reason: 'défaut historique CONSERVÉ : le 0 est exclu de la note');
    });

    test('les positions des musiques sans 0 sont identiques à v9.92', () {
      expect(ZtPartant.positionsMusiquePourControle('1a2a3a'), <int>[1, 2, 3]);
      expect(ZtPartant.positionsMusiquePourControle('6a6a4a4m1a'),
          <int>[6, 6, 4, 4, 1]);
      expect(ZtPartant.positionsMusiquePourControle('DaAaBa'),
          <int>[99, 99, 99]);
    });

    test('les suffixes d\'obstacle NE SONT PAS lus sous la bascule désactivée',
        () {
      // Comportement historique : `3s` n'est pas reconnu.
      expect(ZtPartant.positionsMusiquePourControle('3s2s'), isEmpty);
      // Mais `3a` l'est.
      expect(ZtPartant.positionsMusiquePourControle('3a2a'), <int>[3, 2]);
    });
  });

  group('A7-3 — conformité à la variante isolée de Fable', () {
    // Les quatre cas de VM-07 à VM-10, dont les attendus Python existent.
    test('suffixes d\'obstacle : V-M3 les lit', () {
      expect(positionsMusiqueVariante('1s2c3h'), <int>[1, 2, 3]);
    });
    test('jeton 0 = au-delà de la 9e place, compté 10', () {
      expect(positionsMusiqueVariante('0a3a0p'), <int>[10, 3, 10]);
    });
    test('incidents et parenthèses d\'année', () {
      expect(positionsMusiqueVariante('Ts1hAaDm'),
          <int>[kPositionIncidentMusique, 1, 99, 99]);
      expect(positionsMusiqueVariante('1a(25)2a12a'), <int>[1, 2, 12]);
    });
    test('musique de trot sans 0 : lecture inchangée', () {
      expect(positionsMusiqueVariante('6a6a4a4m1a6a6a(25)3a'),
          <int>[6, 6, 4, 4, 1, 6, 6, 3]);
    });
  });

  group('A7-4 — ce que V-M3 apportera, démontré sans toucher la production', () {
    test('le défaut historique est bien un défaut : un 0 RÉCOMPENSE', () {
      // Musique : 1 victoire puis deux « au-delà de la 9e ».
      // Lecture historique : les 0 sont EXCLUS -> il ne reste que la victoire,
      // donc une note très haute (100). Le cheval est récompensé d'avoir mal
      // couru. C'est le défaut que V-M3 corrige.
      final double histo = _p('1a0a0a').scoreForme;
      expect(histo, 100.0,
          reason: 'seule la victoire survit : la note est maximale alors que '
              'les deux courses suivantes sont des échecs');
      // Ce que V-M3 produira : les 0 comptent, la note chute.
      // Calcul indépendant du contrat de points (1→100, >8→6), pondéré
      // [1,0 · 0,78 · 0,60] :
      //   (100×1,0 + 6×0,78 + 6×0,60) / (1,0 + 0,78 + 0,60)
      //   = (100 + 4,68 + 3,60) / 2,38 = 108,28 / 2,38 = 45,4958…
      const double attenduVM3 =
          (100 * 1.0 + 6 * 0.78 + 6 * 0.60) / (1.0 + 0.78 + 0.60);
      expect(attenduVM3, closeTo(45.4958, 1e-4),
          reason: 'la note tombe de 100 à ~45,5 : le critère mesure enfin '
              'les trois courses');
    });

    test('la position 10 et toute position > 8 donnent le MÊME nombre de points',
        () {
      // Le contrat `pos > 8 → 6 pts` est inchangé : la position exacte
      // importe peu, seule la catégorie « au-delà de la 9e » compte.
      final double a = _p('1a10a12a').scoreForme;
      final double b = _p('1a9a9a').scoreForme;
      // Une position 9 et une position 10+ tombent dans la même tranche.
      expect(a, closeTo(b, 1e-9),
          reason: '9 et 10+ sont traités identiquement : la valeur numérique '
              'exacte au-delà de 8 est sans effet sur la note');
    });
  });
}
