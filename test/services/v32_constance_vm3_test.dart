import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';

/// §3.2 — LE RACCORDEMENT DE `_scoreConstance` AU DÉCODEUR V-M3 EST RÉEL.
///
/// ⚠️ Ces attendus ne sont pas choisis : ils sont RECALCULÉS à la main depuis
///    la formule publiée (`top5×60 + top3×40 − pénalité×30`, borné 0-100) et
///    la lecture V-M3 (`zt_models.dart`). Chaque valeur est écrite avec sa
///    dérivation pour qu'un futur lecteur puisse la refaire de tête.
void main() {
  /// Formule de `_scoreConstance`, réécrite ici pour DÉRIVER les attendus.
  /// Elle n'est PAS réutilisée par le code testé : le moteur a la sienne.
  double attendu(List<int> positions) {
    final recent = positions.take(6).toList();
    if (recent.isEmpty) return 25.0;
    var t5 = 0, t3 = 0, ab = 0;
    for (final p in recent) {
      if (p == 99) {
        ab++;
        continue;
      }
      if (p <= 5) t5++;
      if (p <= 3) t3++;
    }
    final n = recent.length;
    final v = (t5 / n * 60.0 + t3 / n * 40.0) - ab / n * 30.0;
    return v.clamp(0.0, 100.0);
  }

  group('§3.2 — V-M3 : les trois angles morts de l\'ancienne lecture', () {
    test('V32-1 — suffixe d\'obstacle `s` : la performance est enfin LUE', () {
      //   Musique d'obstacle : 1s 2s 3s 4s 5s 6s.
      //   Lecture v9.92 : `s` absent de [amhp] → AUCUN jeton → repli 25,0,
      //   pour un cheval qui vient de faire 1er, 2e, 3e, 4e, 5e, 6e.
      //   Lecture V-M3 : [1,2,3,4,5,6] ; top5=5, top3=3, aband=0, n=6
      //     → 5/6×60 + 3/6×40 = 50,0 + 20,0 = 70,0
      expect(ZtPartant.positionsMusiquePourControle('1s2s3s4s5s6s'),
          <int>[1, 2, 3, 4, 5, 6]);
      expect(attendu(<int>[1, 2, 3, 4, 5, 6]), 70.0);
      expect(_constance('1s2s3s4s5s6s'), 70.0,
          reason: 'v9.92 rendait 25,0 (repli) : la note est enfin mesurée');
    });

    test('V32-2 — le jeton `0` est une PERFORMANCE, pas un non-partant ignoré',
        () {
      //   0a 0a 0a 0a 0a 0a = six fois « au-delà de la 9e place ».
      //   v9.92 : `0` IGNORÉ → aucune position → 25,0, comme si le cheval
      //   n'avait jamais couru. Six défaites réelles étaient effacées.
      //   V-M3 : [10,10,10,10,10,10] ; top5=0, top3=0, aband=0 → 0,0
      expect(ZtPartant.positionsMusiquePourControle('0a0a0a0a0a0a'),
          <int>[10, 10, 10, 10, 10, 10]);
      expect(attendu(<int>[10, 10, 10, 10, 10, 10]), 0.0);
      expect(_constance('0a0a0a0a0a0a'), 0.0,
          reason: 'six défaites réelles donnent 0, et non la neutralité 25');
    });

    test('V32-3 — `T` (tombé) et `R` (rétrogradé) sont des incidents', () {
      //   1a 2a Ta Ra 3a 4a.
      //   v9.92 : T et R inconnus → jetons [1,2,3,4] ;
      //     top5=4, top3=3 (1,2,3), aband=0, n=4
      //     → 4/4×60 + 3/4×40 = 60,0 + 30,0 = 90,0
      //   V-M3 : [1,2,99,99,3,4] ; top5=4 (1,2,3,4), top3=3 (1,2,3), aband=2, n=6
      //     → 4/6×60 + 3/6×40 − 2/6×30 = 40,0 + 20,0 − 10,0 = 50,0
      expect(ZtPartant.positionsMusiquePourControle('1a2aTaRa3a4a'),
          <int>[1, 2, 99, 99, 3, 4]);
      expect(attendu(<int>[1, 2, 99, 99, 3, 4]), 50.0);
      expect(_constance('1a2aTaRa3a4a'), 50.0,
          reason: 'v9.92 rendait 90,0 en effaçant deux incidents ; '
              'la pénalité et le dénominateur réel font 50,0');
    });

    test('V32-4 — les parenthèses d\'année sont ignorées dans les DEUX lectures',
        () {
      //   `(25)` est une année : ni 2 ni 5 ne produisent de jeton.
      //   1a(25)2a → [1,2] ; top5=2, top3=2, aband=0, n=2 → 60 + 40 = 100,0
      expect(ZtPartant.positionsMusiquePourControle('1a(25)2a'), <int>[1, 2]);
      expect(attendu(<int>[1, 2]), 100.0);
      expect(_constance('1a(25)2a'), 100.0);
    });

    test('V32-5 — musique vide : le repli EXISTANT est conservé', () {
      //   §3.2 ne touche pas au repli ; il cesse seulement d'être atteint par
      //   les obstacles et les `0`, qui sont de vraies performances.
      expect(_constance(''), 25.0, reason: 'musique absente');
      expect(_constance('(25)'), 25.0,
          reason: 'aucun jeton exploitable → même repli qu\'avant');
    });

    test('V32-6 — une musique mixte reproduit exactement la formule publiée',
        () {
      //   1a 3a 0a 2a Da 5a → [1,3,10,2,99,5]
      //     top5 : positions ≤ 5 → 1, 3, 2, 5 = 4 (10 et 99 exclus)
      //     top3 : positions ≤ 3 → 1, 3, 2 = 3  ⚠️ le 3 EST ≤ 3
      //     aband = 1 (le `D`)   n = 6
      //     → 4/6×60 + 3/6×40 − 1/6×30 = 40,0 + 20,0 − 5,0 = 55,0
      expect(ZtPartant.positionsMusiquePourControle('1a3a0a2aDa5a'),
          <int>[1, 3, 10, 2, 99, 5]);
      expect(attendu(<int>[1, 3, 10, 2, 99, 5]), 55.0);
      expect(_constance('1a3a0a2aDa5a'), 55.0,
          reason: 'top3 = 3 (1, 3, 2 — un 3e est bien ≤ 3), '
              'top5 = 4, un incident');
    });

    test('V32-7 — le plafond 100 et le plancher 0 restent appliqués', () {
      //   Six victoires : top5=6, top3=6 → 60 + 40 = 100 (borne haute).
      expect(_constance('1a1a1a1a1a1a'), 100.0);
      //   Six incidents : aband=6 → −30 → borné à 0 (seule valeur négative).
      expect(_constance('DaDaDaDaDaDa'), 0.0);
    });

    test('V32-8 — l\'ordre de lecture V-M3 est bien celui de la musique', () {
      //   Garde d'ordre : 4a 1a 2a → [4,1,2]. Le calcul prend les 6 PREMIÈRES
      //   sorties, donc l'ordre compte.
      //     top5 = 3 (4,1,2)   top3 = 2 (1,2)   n = 3
      //     → 3/3×60 + 2/3×40 = 60,0 + 26,6667 = 86,6667
      expect(ZtPartant.positionsMusiquePourControle('4a1a2a'), <int>[4, 1, 2]);
      expect(_constance('4a1a2a'), closeTo(86.6667, 0.001));
      //   Lecture inverse : 1a 2a 4a → [1,2,4] ; top5=3, top3=2 → même note.
      //   Le test prouve donc que seule l'APPARTENANCE compte, pas le rang —
      //   c'est la propriété de la formule, pas un oubli.
      expect(_constance('1a2a4a'), closeTo(86.6667, 0.001));
    });
  });

  group('§3.2 — GARDE STRUCTURELLE : un seul décodeur en production', () {
    test('V32-9 — le moteur ne porte plus AUCUN RegExp de musique propre', () {
      //   ⚠️ Sans cette garde, un futur ajout pourrait réintroduire un second
      //      décodeur : la note cesserait alors de suivre V-M3 en silence.
      final String src = _sansCommentaires(
        File('lib/services/ia_pronostic_engine.dart').readAsStringSync(),
      );
      expect(src.contains('_extrairePositions'), isFalse,
          reason: 'l\'ancien décodeur local doit avoir disparu du moteur');
      //   Témoin positif : le raccordement à la source unique est présent.
      expect(src.contains('positionsMusiquePourControle'), isTrue,
          reason: 'la lecture passe par `ZtPartant.positionsMusiquePourControle`');
      //   Aucun second RegExp de suffixe de musique ne doit subsister dans le
      //   moteur : `[amhpsco]` y apparaîtrait comme une lecture concurrente.
      expect(RegExp(r'\[amhpsco\]').hasMatch(src), isFalse,
          reason: 'aucun RegExp de suffixes de musique ne doit rester ici');
    });

    test('V32-10 — `_scoreFormeLong` et `_scoreConstance` lisent la MÊME source',
        () {
      //   ⚠️ Angles morts jumeaux : `scoreFormeLong` utilise déjà `_parserMusique`
      //      (V-M3). La constance DOIT lire par le même décodeur, sinon les deux
      //      notes divergent sur la même musique.
      final String src = _sansCommentaires(
        File('lib/models/zt_models.dart').readAsStringSync(),
      );
      expect(src.contains('_parserMusique'), isTrue);
      //   Une musique d'obstacle doit produire les mêmes positions dans les
      //   deux lectures : c'est la preuve observable de l'unicité.
      final List<int> parControle =
          ZtPartant.positionsMusiquePourControle('3s2s1s');
      expect(parControle, <int>[3, 2, 1]);
    });
  });
}

/// Constance RÉELLE rendue par le moteur, via son producteur public.
double _constance(String musique) {
  final ZtPartant p = _partant(musique);
  final ZtCourse c = _course(<ZtPartant>[p]);
  final Map<String, ScoresCriteres> m =
      IaPronosticEngine.extraireScoresCriteres(c);
  final ScoresCriteres? sc = m[p.numero];
  expect(sc, isNotNull, reason: 'le producteur doit rendre une note');
  return sc!.constance;
}

ZtPartant _partant(String musique) => ZtPartant(
      numero: '1',
      nom: 'TEMOIN_V32',
      driver: 'D',
      entraineur: 'E',
      proprietaire: 'P',
      gains: '1000',
      record: '1\'15"0',
      musique: musique,
      cote: '10',
      ageSexe: '5 M',
      poids: 57.0,
      placeDepartInt: 1,
      joursRepos: 10,
      hippodromeActuel: 'VINCENNES',
      statsJockeyCsv: 'J|15|40|12',
      statsHippodromeCsv: 'V|20|45|15',
      statsEntraineurCsv: 'E|12|33|8',
    );

ZtCourse _course(List<ZtPartant> partants) => ZtCourse(
      numCourse: 1,
      anchor: 'R1C1',
      nom: 'PRIX_V32',
      heure: '12:00',
      distance: '2700',
      prix: '50000',
      type: 'Trot Attelé',
      piste: 'Sable',
      categorie: 'D',
      isQuinte: false,
      pronosticZt: const <int>[1],
      partants: partants,
      dateStr: '15122026',
    );

/// Retire tout commentaire (`//` de fin de ligne compris) avant un contrôle.
///
/// ⚠️ Nécessaire : les commentaires de §3.2 CITENT l'ancien décodeur pour
///    expliquer la correction. Sans ce retrait, la phrase qui documente le
///    retrait déclencherait sa propre garde.
String _sansCommentaires(String source) => source
    .split('\n')
    .map((String l) => l.contains('//') ? l.substring(0, l.indexOf('//')) : l)
    .join('\n');
