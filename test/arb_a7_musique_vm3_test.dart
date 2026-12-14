// ═══════════════════════════════════════════════════════════════════════════
//  ARB-A7 / V-M3 — UNE SEULE LECTURE DE LA MUSIQUE EN PRODUCTION
//
//  L'arbitrage a été rendu : il n'existe plus qu'UNE lecture de la musique en
//  production. Le booléen `kArbA7MusiqueVM3` a été SUPPRIMÉ, ainsi que le
//  paramètre `vm3` du parseur : un drapeau `true` laissait croire que deux
//  comportements coexistaient, ce qui est exactement le défaut d'architecture
//  à éliminer.
//
//  La lecture v9.92 n'a pas disparu pour autant : elle est FIGÉE dans
//  `lib/services/laboratoire/lecture_musique_v992.dart`, strictement isolée,
//  sans aucun consommateur de production. C'est ce qui permet de conserver la
//  valeur scientifique des mesures déjà faites SANS réintroduire un double
//  chemin dans le moteur.
//
//  Ce fichier vérifie donc :
//    · A7-1 qu'aucune bascule ne subsiste (ni constante, ni paramètre) ;
//    · A7-2 que la lecture v9.92 reste EXACTEMENT rejouable, dans le
//        Laboratoire, pour que les anciennes mesures restent reproductibles ;
//    · A7-3 la conformité de la lecture de production à la variante isolée ;
//    · A7-4 que le défaut historique est bien corrigé en production ;
//    · A7-5 l'ISOLATION du module historique (garde structurelle).
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/laboratoire/lecture_musique_v992.dart';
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

/// Retire les commentaires `//` d'un source Dart, pour que les gardes
/// structurelles portent sur le CODE et non sur les commentaires explicatifs.
String _sansCommentaires(String src) => src
    .split('\n')
    .map((String l) {
      final int i = l.indexOf('//');
      return i >= 0 ? l.substring(0, i) : l;
    })
    .join('\n');

void main() {
  group('A7-1 — aucune bascule : une seule lecture en production', () {
    test('la constante kArbA7MusiqueVM3 a été SUPPRIMÉE', () {
      final String code = _sansCommentaires(
        File('lib/models/zt_models.dart').readAsStringSync(),
      );
      expect(code.contains('kArbA7MusiqueVM3'), isFalse,
          reason: 'un booléen de lecture laissait coexister deux '
              'comportements en production : il est définitivement retiré');
    });

    test('le parseur n\'accepte plus aucun mode : signature à un paramètre',
        () {
      final String code = _sansCommentaires(
        File('lib/models/zt_models.dart').readAsStringSync(),
      );
      expect(code.contains('vm3'), isFalse,
          reason: 'plus aucun paramètre de rejeu dans le code de production : '
              'le rejeu vit dans le Laboratoire');
      expect(code.contains('_parserMusique(String musique)'), isTrue,
          reason: 'la signature de production prend la seule musique');
    });
  });

  group('A7-2 — la lecture v9.92 reste REJOUABLE, dans le Laboratoire', () {
    test('sous la lecture historique, le 0 reste un non-partant', () {
      // La lecture figée reproduit EXACTEMENT v9.92. C'est ce qui prouve que
      // les mesures passées restent reproductibles et comparables.
      expect(positionsMusiqueV992('0p'), <int>[99]);
      expect(positionsMusiqueV992('1a0a0a'), <int>[1, 99, 99]);
      expect(lireMusiqueV992('0p').single.estNonPartant, isTrue);
    });

    test('les positions des musiques sans 0 sont identiques aux deux lectures',
        () {
      for (final String m in <String>['1a2a3a', '6a6a4a4m1a']) {
        expect(positionsMusiqueV992(m),
            ZtPartant.positionsMusiquePourControle(m),
            reason: 'sans 0 ni suffixe d\'obstacle, V-M3 ne change rien');
      }
      expect(positionsMusiqueV992('1a2a3a'), <int>[1, 2, 3]);
      expect(positionsMusiqueV992('6a6a4a4m1a'), <int>[6, 6, 4, 4, 1]);
    });

    test('les suffixes d\'obstacle ne sont lus QUE par la lecture V-M3', () {
      // Lecture historique figée : `3s` n'est pas reconnu.
      expect(positionsMusiqueV992('3s2s'), isEmpty);
      // Lecture de production : `3s` est reconnu.
      expect(ZtPartant.positionsMusiquePourControle('3s2s'), <int>[3, 2]);
      expect(positionsMusiqueV992('3a2a'), <int>[3, 2]);
    });
  });

  group('A7-3 — conformité de la production à la variante isolée', () {
    // Les quatre cas de VM-07 à VM-10, dont les attendus Python existent.
    test('suffixes d\'obstacle : V-M3 les lit', () {
      expect(positionsMusiqueVariante('1s2c3h'), <int>[1, 2, 3]);
      expect(ZtPartant.positionsMusiquePourControle('1s2c3h'), <int>[1, 2, 3]);
    });
    test('jeton 0 = au-delà de la 9e place, compté 10', () {
      expect(positionsMusiqueVariante('0a3a0p'), <int>[10, 3, 10]);
      expect(ZtPartant.positionsMusiquePourControle('0a3a0p'), <int>[10, 3, 10]);
      expect(positionsMusiqueV992('0a3a0p'), <int>[99, 3, 99],
          reason: 'la référence historique exclut le 0 : c\'est le défaut');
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

  group('A7-4 — le défaut est CORRIGÉ en production, l\'historique reste '
      'rejouable', () {
    test('le défaut historique est un défaut : un 0 RÉCOMPENSAIT', () {
      // Musique : 1 victoire puis deux « au-delà de la 9e ».
      //
      // LECTURE HISTORIQUE : les 0 sont EXCLUS -> il ne reste que la victoire,
      // donc une note maximale. Le cheval était récompensé d'avoir mal couru.
      expect(positionsMusiqueV992('1a0a0a'), <int>[1, 99, 99],
          reason: 'les 0 sont traduits en non-partants et EXCLUS de la note');

      // LECTURE DE PRODUCTION (V-M3) : les 0 comptent.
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

  group('A7-5 — ISOLATION du module historique (garde structurelle)', () {
    test('aucun fichier de production hors Laboratoire ne nomme la référence',
        () {
      const String moduleHistorique =
          'lib/services/laboratoire/lecture_musique_v992.dart';
      final List<String> appelants = <String>[];
      for (final FileSystemEntity f in Directory('lib').listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        if (f.path.endsWith('laboratoire/lecture_musique_v992.dart')) continue;
        final String code = _sansCommentaires(f.readAsStringSync());
        if (code.contains('lecture_musique_v992') ||
            code.contains('positionsMusiqueV992') ||
            code.contains('lireMusiqueV992')) {
          appelants.add(f.path);
        }
      }
      expect(appelants, isEmpty,
          reason: 'la lecture historique est une RÉFÉRENCE EXPÉRIMENTALE : '
              'aucun fichier de production ne doit la consommer. '
              'Consommateurs constatés : $appelants ; module : $moduleHistorique');
    });

    test('le module historique ne dépend d\'aucun service de décision', () {
      final String code = _sansCommentaires(
        File('lib/services/laboratoire/lecture_musique_v992.dart')
            .readAsStringSync(),
      );
      expect(code.contains('import '), isFalse,
          reason: 'aucun import : la référence est un calcul pur, sans '
              'dépendance au moteur, à la mémoire IA ni à une horloge');
      expect(code.contains('DateTime.now'), isFalse,
          reason: 'aucune horloge');
      expect(code.contains('SharedPreferences'), isFalse,
          reason: 'aucune écriture persistante');
    });
  });
}
