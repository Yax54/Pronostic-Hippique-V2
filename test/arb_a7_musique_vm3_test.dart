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
  group('A7-1 — la bascule est ACTIVÉE au 2026-12-14', () {
    test('kArbA7MusiqueVM3 vaut true', () {
      expect(ZtPartant.kArbA7MusiqueVM3, isTrue,
          reason: 'l\'intégration V-M3 est ACTIVÉE le 2026-12-14 : les notes '
              'calculées DÉSORMAIS lisent le 0 comme une performance. Les '
              'notes déjà enregistrées gardent leur valeur — rien n\'est '
              'recalculé rétroactivement');
    });
  });

  group('A7-2 — la lecture historique reste REJOUABLE (no-op vérifiable)', () {
    test('sous la lecture historique, le 0 reste un non-partant', () {
      // vm3: false rejoue EXACTEMENT la lecture v9.92. C'est ce qui prouve
      // qu'aucune donnée passée ne change : on peut toujours reproduire
      // l'ancienne lecture, à l'identique.
      expect(ZtPartant.positionsMusiquePourControle('0p', vm3: false),
          <int>[99]);
      expect(ZtPartant.positionsMusiquePourControle('1a0a0a', vm3: false),
          <int>[1, 99, 99]);
    });

    test('les positions des musiques sans 0 sont identiques aux deux lectures',
        () {
      for (final m in ['1a2a3a', '6a6a4a4m1a']) {
        expect(ZtPartant.positionsMusiquePourControle(m, vm3: false),
            ZtPartant.positionsMusiquePourControle(m, vm3: true),
            reason: 'sans 0 ni suffixe d\'obstacle, V-M3 ne change rien');
      }
      expect(ZtPartant.positionsMusiquePourControle('1a2a3a', vm3: false),
          <int>[1, 2, 3]);
      expect(ZtPartant.positionsMusiquePourControle('6a6a4a4m1a', vm3: false),
          <int>[6, 6, 4, 4, 1]);
    });

    test('les suffixes d\'obstacle ne sont lus QUE par la lecture V-M3', () {
      // Lecture historique : `3s` n'est pas reconnu.
      expect(ZtPartant.positionsMusiquePourControle('3s2s', vm3: false),
          isEmpty);
      // Lecture V-M3 (production actuelle) : `3s` est reconnu.
      expect(ZtPartant.positionsMusiquePourControle('3s2s', vm3: true),
          <int>[3, 2]);
      expect(ZtPartant.positionsMusiquePourControle('3a2a', vm3: false),
          <int>[3, 2]);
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

  group('A7-4 — le défaut est CORRIGÉ en production, l\'historique reste rejouable',
      () {
    test('le défaut historique est un défaut : un 0 RÉCOMPENSAIT', () {
      // Musique : 1 victoire puis deux « au-delà de la 9e ».
      //
      // LECTURE HISTORIQUE (vm3: false) : les 0 sont EXCLUS -> il ne reste que
      // la victoire, donc une note maximale. Le cheval était récompensé
      // d'avoir mal couru. C'est le défaut, encore reproductible pour preuve.
      expect(ZtPartant.positionsMusiquePourControle('1a0a0a', vm3: false),
          <int>[1, 99, 99],
          reason: 'les 0 sont traduits en non-partants et EXCLUS de la note');

      // LECTURE DE PRODUCTION (V-M3, désormais active) : les 0 comptent.
      //   (100×1,0 + 6×0,78 + 6×0,60) / (1,0 + 0,78 + 0,60)
      //   = (100 + 4,68 + 3,60) / 2,38 = 108,28 / 2,38 = 45,4958…
      const double attenduVM3 =
          (100 * 1.0 + 6 * 0.78 + 6 * 0.60) / (1.0 + 0.78 + 0.60);
      expect(attenduVM3, closeTo(45.4958, 1e-4));
      expect(_p('1a0a0a').scoreForme, closeTo(attenduVM3, 1e-9),
          reason: 'la note tombe de 100 à ~45,5 : le critère mesure enfin les '
              'trois courses. C\'est la correction ARB-A7, ACTIVE.');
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
