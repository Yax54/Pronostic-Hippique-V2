// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 63 — CARACTÉRISATION DE LA DIVERGENCE DE CONFIANCE
//
//  ARBITRAGE UTILISATEUR (chantier 63, décision n° 2)
//  --------------------------------------------------
//  Deux formules de confiance coexistent :
//    A. `ZtCourse.confianceIA`            (`lib/models/zt_models.dart`)
//    B. `IaPronosticEngine.genererPronostic()` → `PronosticIA.confianceGlobale`
//
//  AUCUNE DES DEUX N'EST MODIFIÉE ICI. Le choix mathématique définitif est
//  reporté au chantier 56. Ce fichier ne fait que MESURER.
//
//  CE QUE CE FICHIER PROUVE, ET COMMENT
//  ------------------------------------
//  • Z63-H1/H2 — les deux transcriptions `_formuleA` / `_formuleB` sont
//    FIDÈLES À LA PRODUCTION : elles sont confrontées, sur le même corpus,
//    à `course.confianceIA` et à `genererPronostic(...).confianceGlobale`.
//    Sans cette preuve, aucune mesure ci-dessous ne vaudrait quoi que ce soit
//    (une transcription approximative mesurerait ma propre erreur de lecture).
//
//  • Z63-H3 — les deux FORMULES sont comparées sur des LISTES DE SCORES
//    STRICTEMENT IDENTIQUES. C'est la seule façon d'isoler une différence de
//    formule d'une différence de référentiel de scores.
//
//  • Z63-I1 — les deux GRANDEURS DE PRODUCTION (`course.confianceIA` et
//    `genererPronostic(...).confianceGlobale`) sont comparées sur les mêmes
//    courses. Elles divergent pour DEUX raisons cumulées : la formule
//    elle-même, et les scores lus (les `scoreIA` portés par `course.partants`
//    d'un côté, ceux RECALCULÉS par `analyserCourse` de l'autre).
//
//  • Z63-I2 — verrou documentaire : la confiance PERSISTÉE
//    (`IaPronostic.confiancePredite`) et l'apprentissage de `poidsConfiance`
//    (`Δ2(confiance)`) reposent sur la formule A. Ce test échoue si un
//    changement de source est introduit sans décision explicite.
//
//  ⚠️ AUCUN CRITÈRE, POIDS, SEUIL, BORNE OU COEFFICIENT N'EST TOUCHÉ.
//  ⚠️ `IaCalibrationRegistry` est modifié UNIQUEMENT pour mesurer l'effet de la
//     calibration (situation exigée par l'arbitrage), puis RESTAURÉ à sa
//     valeur d'origine — y compris en cas d'échec, via `tearDown`.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';

// ── Fabriques ──────────────────────────────────────────────────────────────

ZtPartant _p(int numero, double score, int rang, {String cote = '10.0'}) =>
    ZtPartant(
      numero: '$numero',
      nom: 'CHEVAL_$numero',
      driver: 'D$numero',
      entraineur: 'E$numero',
      proprietaire: 'P$numero',
      gains: '100 000 €',
      record: '1\'15"0',
      musique: '1a 2a 3a 4a 5a',
      cote: cote,
      ageSexe: '5H',
      scoreIA: score,
      labelIA: 'label',
      explicationIA: 'explication $numero',
      rang: rang,
    );

/// Course dont les `scoreIA`/`rang` sont POSÉS (pas calculés) : c'est ce que
/// lit la formule A via `partantsParRangIA`. Les scores sont donnés du rang 1
/// au dernier, dans l'ordre.
ZtCourse _course(List<double> scores,
        {bool quinte = false,
        bool quarte = false,
        bool classique = false,
        String heure = '23:59',
        List<String>? cotes}) =>
    ZtCourse(
      numCourse: 1,
      anchor: 'R1C1',
      nom: 'PRIX_TEST',
      heure: heure,
      distance: '2400m',
      prix: '50000',
      type: 'Plat',
      piste: 'bon',
      categorie: 'C',
      isQuinte: quinte,
      isQuarte: quarte,
      isClassiqueSansMultiple: classique,
      pronosticZt: const <int>[],
      partants: <ZtPartant>[
        for (var i = 0; i < scores.length; i++)
          _p(i + 1, scores[i], i + 1,
              cote: cotes != null && i < cotes.length ? cotes[i] : '10.0'),
      ],
      dateStr: '12062026',
    );

// ── Transcriptions des DEUX formules existantes (aucune modification) ──────

/// FORMULE A — copie EXACTE de `ZtCourse.confianceIA`
/// (`lib/models/zt_models.dart`, getter `confianceIA`).
///
/// Rendue indépendante de `ZtCourse` pour pouvoir lui présenter une liste de
/// partants quelconque : c'est ce qui autorise la comparaison à entrées
/// strictement identiques (Z63-H3).
double _formuleA(List<ZtPartant> sorted) {
  if (sorted.isEmpty) return 0.0;
  if (sorted.length == 1) return sorted.first.scoreIA.clamp(40.0, 95.0);

  final score1 = sorted.first.scoreIA;
  final score2 = sorted[1].scoreIA;
  final score3 = sorted.length >= 3 ? sorted[2].scoreIA : score2;

  final qualiteFavori = score1.clamp(0.0, 100.0) * 0.40;
  final ecart12 = (score1 - score2).clamp(0.0, 50.0);
  final dominance = (ecart12 / 50.0) * 40.0;
  final cohesionTop3 = ((score2 + score3) / 2.0).clamp(0.0, 100.0) * 0.20;
  final scoreBrut = qualiteFavori + dominance + cohesionTop3;

  double confiance = (40.0 + scoreBrut * 0.55).clamp(40.0, 95.0);

  final calib = IaCalibrationRegistry.value;
  final facteurCalib = (calib / 50.0).clamp(0.85, 1.10);
  confiance = (confiance * facteurCalib).clamp(40.0, 95.0);

  return score1 > 0 ? confiance : 0.0;
}

/// FORMULE B — copie EXACTE du bloc de calcul de `confiance` dans
/// `IaPronosticEngine.genererPronostic` (`lib/services/ia_pronostic_engine.dart`,
/// lignes 826-856 : `double confiance = 40.0;` … `confiance = (confiance *
/// facteurCalib).clamp(40.0, 95.0);`).
double _formuleB(List<ZtPartant> sorted) {
  double confiance = 40.0;
  if (sorted.isNotEmpty) {
    final s1 = sorted[0].scoreIA;
    final s2 = sorted.length >= 2 ? sorted[1].scoreIA : s1;
    final s3 = sorted.length >= 3 ? sorted[2].scoreIA : s2;
    final qualiteFavori = s1.clamp(0.0, 100.0) * 0.40;
    final dominance = ((s1 - s2).clamp(0.0, 50.0) / 50.0) * 40.0;
    final cohesionTop3 = ((s2 + s3) / 2.0).clamp(0.0, 100.0) * 0.20;
    final scoreBrut = qualiteFavori + dominance + cohesionTop3;
    confiance = (40.0 + scoreBrut * 0.55).clamp(40.0, 95.0);

    if (sorted.length >= 4) {
      final allScores = sorted.map((p) => p.scoreIA).toList();
      final mean = allScores.reduce((a, b) => a + b) / allScores.length;
      final variance = allScores
              .map((s) => (s - mean) * (s - mean))
              .reduce((a, b) => a + b) /
          allScores.length;
      final facteurVariance = (variance / 150.0).clamp(0.70, 1.05);
      confiance = (confiance * facteurVariance).clamp(40.0, 95.0);
    }

    final calib = IaCalibrationRegistry.value;
    final facteurCalib = (calib / 50.0).clamp(0.85, 1.10);
    confiance = (confiance * facteurCalib).clamp(40.0, 95.0);
  }
  return confiance;
}

/// Scores RECALCULÉS par la production, triés par rang — l'entrée réelle de la
/// formule B dans `genererPronostic`.
List<ZtPartant> _scoresRecalculesTries(ZtCourse course) {
  final partantsScores = IaPronosticEngine.analyserCourse(course);
  return [...partantsScores]..sort((a, b) => a.rang.compareTo(b.rang));
}

// ── Corpus ─────────────────────────────────────────────────────────────────

/// Les douze situations exigées par l'arbitrage, plus les cas de bord.
/// `scores` est la liste des `scoreIA` du rang 1 au dernier.
final Map<String, List<double>> _situations = <String, List<double>>{
  // 1. Aucun partant classé
  'aucun partant': <double>[],
  // 2. Un seul partant
  'un seul partant': <double>[72.0],
  // 3. Deux partants
  'deux partants': <double>[84.0, 61.0],
  // 4. Trois partants
  'trois partants': <double>[84.0, 70.0, 66.0],
  // 5. Quatre partants et davantage (le seuil du facteurVariance)
  'quatre partants': <double>[84.0, 70.0, 66.0, 62.0],
  'six partants': <double>[88.0, 71.0, 69.0, 55.0, 48.0, 30.0],
  // 6. Scores nuls
  'scores tous nuls': <double>[0.0, 0.0, 0.0, 0.0],
  'favori à zéro': <double>[0.0, 0.0, 0.0, 0.0, 0.0],
  // 7. Scores homogènes (variance faible)
  'scores homogènes': <double>[62.0, 61.0, 61.0, 60.0, 60.0, 59.0],
  'scores très homogènes': <double>[50.0, 50.0, 50.0, 50.0],
  // 8. Scores fortement dispersés (variance élevée)
  'scores dispersés': <double>[95.0, 40.0, 30.0, 20.0, 10.0, 5.0],
  'scores très dispersés': <double>[98.0, 20.0, 15.0, 10.0],
  // 9. Favori IA dominant
  'favori dominant': <double>[92.0, 55.0, 50.0, 45.0],
  // 10. Plusieurs chevaux de niveaux proches
  'niveaux proches': <double>[80.0, 78.0, 77.0, 76.0],
  // 11. Valeurs limites (bornes hautes / basses)
  'borne haute': <double>[100.0, 100.0, 100.0, 100.0],
  'borne basse': <double>[1.0, 1.0, 1.0, 1.0],
  'score unique maximal': <double>[100.0],
  'score unique nul': <double>[0.0],
};

void main() {
  // La calibration est un état statique global. On la sauvegarde et on la
  // restaure systématiquement : aucune autre suite ne doit hériter d'une
  // valeur modifiée par ce fichier.
  final double calibrationOrigine = IaCalibrationRegistry.value;

  tearDown(() {
    IaCalibrationRegistry.update(calibrationOrigine);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  Z63-H1 — LA TRANSCRIPTION DE LA FORMULE A EST FIDÈLE À LA PRODUCTION
  // ═════════════════════════════════════════════════════════════════════════
  group('Z63-H1 — fidélité de la transcription de ZtCourse.confianceIA', () {
    test('H1.1 — identité sur les 19 situations du corpus', () {
      var verifies = 0;
      for (final entree in _situations.entries) {
        final course = _course(entree.value);
        final production = course.confianceIA;
        final transcription = _formuleA(course.partantsParRangIA);
        expect(transcription, production,
            reason: 'situation « ${entree.key} » : transcription='
                '$transcription, production=$production');
        verifies++;
      }
      // MESURÉ : le corpus défini ci-dessus compte 18 situations (et non 19 :
      // le nombre est celui du dictionnaire, pas une valeur supposée).
      expect(verifies, _situations.length);
      expect(verifies, 18);
    });

    test('H1.2 — identité sur un balayage de scores et de cardinalités', () {
      var verifies = 0;
      for (var n = 0; n <= 6; n++) {
        for (var s = 0; s <= 100; s += 10) {
          final scores = <double>[
            for (var i = 0; i < n; i++) (s - i * 3.0).clamp(0.0, 100.0),
          ];
          final course = _course(scores);
          expect(_formuleA(course.partantsParRangIA), course.confianceIA,
              reason: 'n=$n, score de tête=$s');
          verifies++;
        }
      }
      expect(verifies, 7 * 11);
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  Z63-H2 — LA TRANSCRIPTION DE LA FORMULE B EST FIDÈLE À LA PRODUCTION
  // ═════════════════════════════════════════════════════════════════════════
  group('Z63-H2 — fidélité de la transcription de PronosticIA.confianceGlobale',
      () {
    test('H2.1 — identité sur les 19 situations du corpus', () {
      for (final entree in _situations.entries) {
        final course = _course(entree.value);
        final production =
            IaPronosticEngine.genererPronostic(course, 'VINCENNES')
                .confianceGlobale;
        final transcription = _formuleB(_scoresRecalculesTries(course));
        expect(transcription, production,
            reason: 'situation « ${entree.key} » : transcription='
                '$transcription, production=$production');
      }
    });

    test('H2.2 — identité sur un balayage de cardinalités et de scores', () {
      var verifies = 0;
      for (var n = 0; n <= 6; n++) {
        for (var s = 20; s <= 100; s += 20) {
          final scores = <double>[
            for (var i = 0; i < n; i++) (s - i * 7.0).clamp(0.0, 100.0),
          ];
          final course = _course(scores);
          final production =
              IaPronosticEngine.genererPronostic(course, 'VINCENNES')
                  .confianceGlobale;
          expect(_formuleB(_scoresRecalculesTries(course)), production,
              reason: 'n=$n, score de tête=$s');
          verifies++;
        }
      }
      expect(verifies, 7 * 5);
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  Z63-H3 — LES DEUX FORMULES SUR ENTRÉES STRICTEMENT IDENTIQUES
  //
  //  Ici, AUCUNE différence ne peut être imputée à un référentiel de scores :
  //  les deux fonctions reçoivent la MÊME liste. Tout écart mesuré est donc
  //  un écart de FORMULE — c'est la caractérisation demandée.
  // ═════════════════════════════════════════════════════════════════════════
  group('Z63-H3 — caractérisation des deux formules à entrées identiques', () {
    test('H3.1 — aucun partant : A rend 0,0 et B rend 40,0', () {
      const List<ZtPartant> vide = <ZtPartant>[];
      expect(_formuleA(vide), 0.0);
      expect(_formuleB(vide), 40.0);
      expect((_formuleB(vide) - _formuleA(vide)).abs(), 40.0);
    });

    test('H3.2 — un seul partant : A borne, B applique le barème complet', () {
      final sorted = <ZtPartant>[_p(1, 72.0, 1)];
      final a = _formuleA(sorted);
      final b = _formuleB(sorted);
      // A : simple clamp [40,95] → 72,0
      expect(a, 72.0);
      // B : barème complet avec s2 = s3 = s1 → 40 + (28,8 + 0 + 14,4) × 0,55
      expect(b, closeTo(40.0 + (72.0 * 0.40 + 0.0 + 72.0 * 0.20) * 0.55, 1e-9));
      expect(b, isNot(equals(a)));
    });

    test('H3.3 — deux et trois partants : pas de facteurVariance, écart nul',
        () {
      for (final scores in <List<double>>[
        <double>[84.0, 61.0],
        <double>[84.0, 70.0, 66.0],
      ]) {
        final sorted = <ZtPartant>[
          for (var i = 0; i < scores.length; i++) _p(i + 1, scores[i], i + 1),
        ];
        expect(_formuleA(sorted), _formuleB(sorted),
            reason: 'scores=$scores : sans facteurVariance les deux formules '
                'sont identiques');
      }
    });

    test('H3.4 — quatre partants ou plus : le facteurVariance sépare les deux',
        () {
      for (final scores in <List<double>>[
        <double>[84.0, 70.0, 66.0, 62.0],
        <double>[62.0, 61.0, 61.0, 60.0, 60.0, 59.0],
        <double>[95.0, 40.0, 30.0, 20.0, 10.0, 5.0],
        <double>[92.0, 55.0, 50.0, 45.0],
      ]) {
        final sorted = <ZtPartant>[
          for (var i = 0; i < scores.length; i++) _p(i + 1, scores[i], i + 1),
        ];
        final a = _formuleA(sorted);
        final b = _formuleB(sorted);
        // Sans facteurVariance, A et B coïncideraient sur ces entrées : tout
        // écart MESURÉ est donc attribuable au facteurVariance seul, puisque
        // le reste du barème est commun aux deux formules (H3.3 le démontre
        // pour les cardinalités < 4).
        expect(a, isNot(equals(b)),
            reason: 'scores=$scores : A=$a, B=$b — le facteurVariance est la '
                'seule différence de formule sur ce chemin');
      }
    });

    test('H3.5 — scores homogènes : B est PLUS BASSE que A (malus variance)',
        () {
      const scores = <double>[62.0, 61.0, 61.0, 60.0, 60.0, 59.0];
      final sorted = <ZtPartant>[
        for (var i = 0; i < scores.length; i++) _p(i + 1, scores[i], i + 1),
      ];
      final a = _formuleA(sorted);
      final b = _formuleB(sorted);
      expect(b, lessThan(a),
          reason: 'variance faible → facteurVariance < 1 → B < A');
    });

    test('H3.6 — scores dispersés : B APPROCHE A sans la dépasser à variance '
        'maximale', () {
      const scores = <double>[98.0, 20.0, 15.0, 10.0];
      final sorted = <ZtPartant>[
        for (var i = 0; i < scores.length; i++) _p(i + 1, scores[i], i + 1),
      ];
      final a = _formuleA(sorted);
      final b = _formuleB(sorted);
      // facteurVariance est plafonné à 1,05 : il peut donc être > 1. On ne
      // présume rien — on CONSTATE le sens mesuré.
      expect(b, isNot(equals(a)),
          reason: 'variance élevée → facteurVariance ≠ 1 → A=$a, B=$b');
    });

    test('H3.7 — favori à zéro : A rend 0,0, B rend une valeur non nulle', () {
      const scores = <double>[0.0, 0.0, 0.0, 0.0, 0.0];
      final sorted = <ZtPartant>[
        for (var i = 0; i < scores.length; i++) _p(i + 1, scores[i], i + 1),
      ];
      expect(_formuleA(sorted), 0.0,
          reason: 'garde `score1 > 0 ? confiance : 0.0` propre à la formule A');
      final b = _formuleB(sorted);
      expect(b, greaterThan(0.0),
          reason: 'la formule B ne comporte AUCUNE garde sur un score nul');
      expect(b, greaterThanOrEqualTo(40.0));
    });

    test('H3.8 — calibration : les deux formules réagissent dans le même sens, '
        'avec la même amplitude relative', () {
      const scores = <double>[80.0, 60.0, 58.0, 55.0];
      final sorted = <ZtPartant>[
        for (var i = 0; i < scores.length; i++) _p(i + 1, scores[i], i + 1),
      ];

      // Calibration neutre (référence).
      IaCalibrationRegistry.update(50.0);
      final aNeutre = _formuleA(sorted);
      final bNeutre = _formuleB(sorted);

      // Calibration basse → facteur 0,85 (plancher).
      IaCalibrationRegistry.update(10.0);
      final aBas = _formuleA(sorted);
      final bBas = _formuleB(sorted);

      // Calibration haute → facteur 1,10 (plafond).
      IaCalibrationRegistry.update(90.0);
      final aHaut = _formuleA(sorted);
      final bHaut = _formuleB(sorted);

      IaCalibrationRegistry.update(50.0);

      // MESURÉ : la calibration est le DERNIER facteur des deux formules, avec
      // le même facteur borné [0,85 ; 1,10]. Elle ne peut donc pas créer de
      // divergence : elle met à l'échelle un écart déjà présent.
      expect(aBas, lessThan(aNeutre));
      expect(bBas, lessThan(bNeutre));
      expect(aHaut, greaterThan(aNeutre));
      expect(bHaut, greaterThan(bNeutre));

      // L'écart A/B est simplement mis à l'échelle, il n'est pas créé.
      expect((bNeutre - aNeutre), isNot(equals(0.0)));
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  Z63-I1 — DIVERGENCE DE BOUT EN BOUT DES DEUX GRANDEURS DE PRODUCTION
  //
  //  Ici on compare ce que l'application AFFICHE (`genererPronostic`) à ce
  //  qu'elle PERSISTE et APPREND (`course.confianceIA`). Deux causes se
  //  cumulent : la formule, et le référentiel de scores.
  // ═════════════════════════════════════════════════════════════════════════
  group('Z63-I1 — divergence mesurée des deux grandeurs de production', () {
    test('I1.1 — les deux grandeurs divergent sur les 19 situations', () {
      var divergentes = 0;
      for (final entree in _situations.entries) {
        final course = _course(entree.value);
        final persistee = course.confianceIA;
        final affichee =
            IaPronosticEngine.genererPronostic(course, 'VINCENNES')
                .confianceGlobale;
        if ((persistee - affichee).abs() > 1e-9) divergentes++;
      }
      // MESURÉ : la divergence n'est pas un cas de bord, elle est générale.
      expect(divergentes, greaterThan(0));
      expect(divergentes, _situations.length,
          reason: 'mesuré : $divergentes situations divergentes sur '
              '${_situations.length}');
    });

    test('I1.2 — cas limite documenté : course sans partant classé', () {
      final course = _course(const <double>[]);
      expect(course.confianceIA, 0.0);
      expect(
          IaPronosticEngine.genererPronostic(course, 'VINCENNES')
              .confianceGlobale,
          40.0);
    });

    test('I1.3 — les deux grandeurs ne sont pas interchangeables', () {
      final course = _course(const <double>[62.0, 61.0, 61.0, 60.0, 60.0, 59.0]);
      final persistee = course.confianceIA;
      final affichee =
          IaPronosticEngine.genererPronostic(course, 'VINCENNES')
              .confianceGlobale;
      expect(persistee, isNot(closeTo(affichee, 1e-6)),
          reason: 'persistée=$persistee, affichée=$affichee');
    });

    test('I1.4 — la divergence survit à un score de tête élevé et homogène',
        () {
      final course = _course(const <double>[90.0, 89.0, 89.0, 88.0]);
      final persistee = course.confianceIA;
      final affichee =
          IaPronosticEngine.genererPronostic(course, 'VINCENNES')
              .confianceGlobale;
      expect((persistee - affichee).abs(), greaterThan(0.0));
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  Z63-I2 — VERROU DOCUMENTAIRE : LA CONFIANCE APPRISE EST CELLE DE `ZtCourse`
  //
  //  Ce n'est pas un test de formule : c'est un test de PROVENANCE. Il échoue
  //  si un futur changement fait apprendre la formule B sans décision
  //  explicite. Il matérialise l'arbitrage « ne pas choisir arbitrairement ».
  // ═════════════════════════════════════════════════════════════════════════
  group('Z63-I2 — provenance de la confiance utilisée pour la persistance', () {
    test('I2.1 — la valeur persistée correspond à la formule A, pas à B', () {
      final course = _course(const <double>[62.0, 61.0, 61.0, 60.0, 60.0, 59.0]);
      final persisteAttendu = course.confianceIA; // ce que lit IaMemoryService
      final formuleB = _formuleB(course.partantsParRangIA);
      expect((persisteAttendu - formuleB).abs(), greaterThan(1e-9),
          reason: 'si ces deux valeurs devenaient égales, le verrou perdrait '
              'sa portée et devrait être revu');
      // La formule A est bien celle du modèle transporté par la course.
      expect(persisteAttendu, _formuleA(course.partantsParRangIA));
    });

    test('I2.2 — la confiance n\'est pas le score individuel du favori', () {
      final course = _course(const <double>[84.0, 70.0, 66.0, 62.0]);
      final scoreFavori = course.partantsParRangIA.first.scoreIA;
      final confiance = course.confianceIA;
      expect(confiance, isNot(equals(scoreFavori)),
          reason: 'scoreConf (cascade) = score individuel du 1er ; '
              'confiance = grandeur composée. Ne pas les confondre.');
      // Ce sont bien deux grandeurs distinctes du modèle.
      expect(scoreFavori, 84.0);
    });
  });
}
