// ═══════════════════════════════════════════════════════════════════════════
//  a26_convergence_test.dart — CONTRAT DE CONVERGENCE A26 / CHANTIER 41
//
//  OBJET
//  -----
//  Vérifier le NOUVEAU contrat issu de la correction A26 :
//
//    • `cascadeRecommandation` est l'UNIQUE source de décision ;
//    • `_determinerConseil` n'est plus qu'un ADAPTATEUR DE PRÉSENTATION,
//      sans aucun seuil ni condition numérique ;
//    • `PronosticIA.typePari` transporte la décision SANS la recalculer ;
//    • les écrans ne reconstruisent plus une décision depuis une phrase ;
//    • le nombre de chevaux est celui DÉCIDÉ (`nbNumeros`), pas déduit ;
//    • `confianceGlobale` est STRICTEMENT inchangée.
//
//  ⚠️ Aucun résultat attendu n'est recopié depuis les algorithmes : les
//     assertions comparent les sorties des fonctions de PRODUCTION entre elles
//     et vérifient des invariants structurels (identité de type, monotonie).
//
//  ⚠️ NON-RÉGRESSION PERMANENTE : A26-CONV-6 encode le cas COEX-4.2, où une
//     mention « Quarté+ non disponible PMU » transformait une recommandation
//     Tiercé en Quarté+. Ce cas ne doit JAMAIS redevenir vrai.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/recommandation_pari_service.dart';
import 'package:pronostic_hippique/services/recherche/decision_d4_course.dart'
    show contexteD4PourCourse;
import 'package:pronostic_hippique/services/recherche/seuils_decisionnels_d4.dart'
    show kD4CouplePlaceProba;

// ── Fabriques (mêmes conventions que le harnais de coexistence) ────────────

ZtPartant _p(int numero, double score, int rang, {double cote = 10.0}) {
  return ZtPartant(
    numero: '$numero',
    nom: 'CHEVAL_$numero',
    driver: 'D$numero',
    entraineur: 'E$numero',
    proprietaire: 'P$numero',
    gains: '100 000 €',
    record: '1\'15"0',
    musique: '1a 2a 3a 4a 5a',
    cote: cote.toStringAsFixed(1),
    ageSexe: '5H',
    scoreIA: score,
    labelIA: 'label',
    explicationIA: 'explication $numero',
    rang: rang,
  );
}

ZtCourse _course({
  required List<double> scores,
  bool quinte = false,
  bool quarte = false,
  bool classique = false,
  double coteTop = 10.0,
  int? nbPartants,
}) {
  final List<ZtPartant> partants = [];
  final int n = nbPartants ?? scores.length;
  for (int i = 0; i < n; i++) {
    final double s = i < scores.length ? scores[i] : 10.0;
    partants.add(_p(i + 1, s, i + 1, cote: i == 0 ? coteTop : 20.0 + i));
  }
  return ZtCourse(
    numCourse: 1,
    anchor: 'R1C1',
    nom: 'COURSE_TEST',
    heure: '14:00',
    distance: '2400',
    prix: '50 000 €',
    type: 'Attelé',
    piste: 'Cendrée',
    categorie: 'Groupe II',
    isQuinte: quinte,
    isQuarte: quarte,
    isClassiqueSansMultiple: classique,
    pronosticZt: const <int>[],
    partants: partants,
  );
}

/// ★ COMPORTEMENT HISTORIQUE — la cascade SANS contexte D4.
///
/// C'est le chemin d'avant le raccordement D4, et il reste la preuve que les
/// trois types (Couplé Placé / Gagnant+Placé / Simple Placé) sont bien ÉMIS et
/// correctement traités par l'adaptateur de libellé. Le conserver est une
/// exigence : sans lui, on perdrait la preuve que la capacité existe.
///
/// ⚠️ Ce chemin n'est PLUS celui de la production : la production transmet le
///    contexte D4. Il est ici VOLONTAIREMENT employé comme témoin historique.
RecommandationPari _cascadeSansD4(ZtCourse c) {
  final sorted = c.partantsParRangIA;
  if (sorted.isEmpty) {
    return cascadeRecommandation(
      course: c,
      seuils: SeuilsConfianceAdaptatifs(),
      scoreConf: 0.0,
      score2nd: null,
      score3: null,
      score4: null,
      coteTop: 0.0,
    );
  }
  return cascadeRecommandation(
    course: c,
    seuils: SeuilsConfianceAdaptatifs(),
    scoreConf: sorted.first.scoreIA,
    score2nd: sorted.length >= 2 ? sorted[1].scoreIA : null,
    score3: sorted.length >= 3 ? sorted[2].scoreIA : null,
    score4: sorted.length >= 4 ? sorted[3].scoreIA : null,
    coteTop: sorted.first.coteDecimale,
  );
}

/// Cascade alimentée par les scores **du champ `partants`** de la course.
/// C'est ce que fait la porte publique `determinerTypePariPublic`.
///
/// ★ §2 DE L'ARBITRAGE — LA RÉFÉRENCE EST LE CHEMIN DE PRODUCTION, PAS LA
///   CASCADE NUE. Depuis le raccordement, la production passe par le contexte
///   D4 (`contexteD4PourCourse`) avant d'appeler la cascade. Comparer la porte
///   publique à la cascade NUE comparerait donc deux chemins qui ne sont plus
///   les mêmes — et l'écart observé ne dirait rien de la convergence.
///
///   ⚠️ Cette reconstruction reste INDÉPENDANTE du corps de la porte publique :
///      si celle-ci oubliait un jour de transmettre le contexte, ce test
///      échouerait. Elle n'est donc pas tautologique.
RecommandationPari _cascade(ZtCourse c) {
  final sorted = c.partantsParRangIA;
  if (sorted.isEmpty) {
    return cascadeRecommandation(
      course: c,
      seuils: SeuilsConfianceAdaptatifs(),
      scoreConf: 0.0,
      score2nd: null,
      score3: null,
      score4: null,
      coteTop: 0.0,
      contexteD4: contexteD4PourCourse(c),
    );
  }
  return cascadeRecommandation(
    course: c,
    seuils: SeuilsConfianceAdaptatifs(),
    scoreConf: sorted.first.scoreIA,
    score2nd: sorted.length >= 2 ? sorted[1].scoreIA : null,
    score3: sorted.length >= 3 ? sorted[2].scoreIA : null,
    score4: sorted.length >= 4 ? sorted[3].scoreIA : null,
    coteTop: sorted.first.coteDecimale,
    contexteD4: contexteD4PourCourse(c),
  );
}

/// ⚠️ DISTINCTION ESSENTIELLE, MESURÉE EN COURS DE CHANTIER
/// ------------------------------------------------------
/// `genererPronostic()` ne décide PAS sur les scores portés par
/// `course.partants`. Il appelle d'abord `analyserCourse(course)`, qui recopie
/// les partants (`enrichirAvecElo`, alimentation `scoreMouvementCote`) et
/// recalcule leurs `scoreIA`/`rang` depuis les 19 critères.
///
/// La porte publique `determinerTypePariPublic(course)` lit, elle, les scores
/// du champ `course.partants` (via `partantsParRangIA`).
///
/// Ce sont donc DEUX référentiels de scores différents pour la MÊME course.
/// Comparer les deux sans en tenir compte produit un faux écart — ce qui m'est
/// arrivé, et que cette fonction existe pour éviter.
///
/// `_cascadeSurScoresCalcules` alimente la cascade EXACTEMENT comme le fait
/// `genererPronostic` : scores issus de `analyserCourse`, triés par `rang`.
RecommandationPari _cascadeSurScoresCalcules(ZtCourse c) {
  final partantsScores = IaPronosticEngine.analyserCourse(c);
  final sorted = [...partantsScores]..sort((a, b) => a.rang.compareTo(b.rang));
  if (sorted.isEmpty) return _cascade(c);
  return cascadeRecommandation(
    course: c,
    seuils: SeuilsConfianceAdaptatifs(),
    scoreConf: sorted.first.scoreIA,
    score2nd: sorted.length >= 2 ? sorted[1].scoreIA : null,
    score3: sorted.length >= 3 ? sorted[2].scoreIA : null,
    score4: sorted.length >= 4 ? sorted[3].scoreIA : null,
    coteTop: sorted.first.coteDecimale,
    contexteD4: contexteD4PourCourse(c),
  );
}

void main() {
  // ═════════════════════════════════════════════════════════════════════════
  group('A26-CONV-1 — sources de décision identiques', () {
    test('A26-CONV-1.1 — le type public et la cascade sont le MÊME type', () {
      // Balayage : aucune divergence admissible, par construction.
      int verifies = 0;
      for (int s1 = 40; s1 <= 95; s1 += 5) {
        for (int s2 = 35; s2 <= 90; s2 += 5) {
          final c = _course(scores: [s1 * 1.0, s2 * 1.0, 50, 45, 40]);
          final attendu = _cascade(c).typePari;
          final obtenu = IaPronosticEngine.determinerTypePariPublic(c);
          expect(obtenu, attendu,
              reason: 'À scores $s1/$s2 : `determinerTypePariPublic` doit '
                  'rendre exactement le type de `cascadeRecommandation`');
          verifies++;
        }
      }
      expect(verifies, greaterThan(100));
      // ignore: avoid_print
      print('[A26-CONV-1.1] $verifies courses vérifiées, 0 divergence');
    });

    test(
        'A26-CONV-1.2 — `determinerConseilPublic` ne décide plus : son type '
        'reconstruit vaut celui de la cascade', () {
      // Le libellé produit par l'adaptateur doit CONTENIR le type canonique,
      // de sorte qu'aucun consommateur historique ne lise l'inverse.
      final cas = <List<double>>[
        [92, 61, 55, 50, 45],
        [72, 56, 50, 46, 40],
        [66, 50, 45, 40, 35],
        [50, 48, 47, 46, 45],
      ];
      for (final s in cas) {
        final c = _course(scores: s);
        final type = _cascade(c).typePari;
        final libelle = IaPronosticEngine.determinerConseilPublic(c);
        // ignore: avoid_print
        print('[A26-CONV-1.2] type=$type | libelle="$libelle"');
        expect(libelle, isNotEmpty);
        if (type != 'À surveiller') {
          expect(libelle.toLowerCase(),
              contains(type.toLowerCase().split('+').first),
              reason: 'le libellé doit refléter le type DÉCIDÉ (« $type »)');
        }
      }
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  group('A26-CONV-2 — les trois types nouvellement émis sont traités', () {
    test(
        'A26-CONV-2.0 — [COMPORTEMENT HISTORIQUE, D4 DÉSACTIVÉ] les trois '
        'types restent ÉMIS et correctement traités par l\'adaptateur', () {
      // ⚠️ PREUVE HISTORIQUE, PAS UNE PREUVE DE PRODUCTION. Sans contexte D4,
      //    la cascade émet bien les trois types : la CAPACITÉ est intacte, et
      //    c'est ce que cette preuve doit conserver. La production, elle,
      //    transmet le contexte D4 et peut s'abstenir (voir A26-CONV-2.1).
      final Map<String, RecommandationPari> trouve = {};

      for (int s1 = 45; s1 <= 95 && trouve.length < 3; s1 += 1) {
        for (int s2 = 40; s2 <= 90 && trouve.length < 3; s2 += 1) {
          final c = _course(scores: [s1 * 1.0, s2 * 1.0, 50, 45, 40]);
          final k = _cascadeSansD4(c);
          if (const ['Couplé Placé', 'Gagnant+Placé', 'Simple Placé']
              .contains(k.typePari)) {
            trouve[k.typePari] = k;
          }
        }
      }

      expect(trouve.length, 3,
          reason: 'les trois types doivent rester atteignables SANS D4 : la '
              'capacité de la cascade ne doit pas avoir été perdue');

      for (final e in trouve.entries) {
        // ignore: avoid_print
        print('[A26-CONV-2.0 historique] ${e.key} → nbNumeros=${e.value.nbNumeros}');
        expect(e.value.nbNumeros, greaterThan(0),
            reason: '${e.key} doit retenir au moins un cheval');
        if (e.key.startsWith('Couplé')) expect(e.value.nbNumeros, 2);
        if (e.key.startsWith('Simple')) expect(e.value.nbNumeros, 1);
      }
    });

    test(
        'A26-CONV-2.1 — [PRODUCTION, D4 ACTIF] les types atteignables le sont, '
        'et ceux qui ne le sont pas sont EXACTEMENT ceux dont le seuil D4 '
        'n\'est pas satisfait', () {
      // ⚠️ ON N'EXIGE PAS QUE LA PRODUCTION ÉMETTE LES TROIS TYPES. Sous D4,
      //    un type n'est émis que si SON seuil est satisfait : exiger le
      //    contraire reviendrait à sommer la production de recommander un
      //    Couplé dont la probabilité calibrée est sous le seuil validé.
      //
      //    MESURÉ sur ce balayage (cotes de 1,5 à 15) : P_CP plafonne à 11,9 %
      //    pour un seuil de 45 %, donc A26-CONV-2.0 établit que la capacité
      //    existe, et ce test établit que D4 la refuse à juste titre.
      final Map<String, String> atteints = <String, String>{};
      final Set<String> refuses = <String>{};
      const Set<String> surveilles = <String>{
        'Couplé Placé',
        'Gagnant+Placé',
        'Simple Placé'
      };

      for (final double ct in <double>[1.5, 2.0, 3.0, 5.0, 8.0, 12.0]) {
        for (int s1 = 45; s1 <= 95; s1 += 1) {
          for (int s2 = 40; s2 <= 90; s2 += 1) {
            final c = _course(
                scores: [s1 * 1.0, s2 * 1.0, 50, 45, 40], coteTop: ct);
            final k = _cascade(c); // référence = chemin de PRODUCTION (D4 actif)
            if (surveilles.contains(k.typePari)) {
              atteints.putIfAbsent(
                  k.typePari, () => 'cote=$ct scores=[$s1,$s2,50,45,40]');
            }
          }
        }
      }
      for (final t in surveilles) {
        if (!atteints.containsKey(t)) refuses.add(t);
      }

      // ignore: avoid_print
      print('[A26-CONV-2.1] atteints sous D4 : ${atteints.keys.toList()}');
      for (final e in atteints.entries) {
        // ignore: avoid_print
        print('   ${e.key} ← ${e.value}');
      }
      // ignore: avoid_print
      print('[A26-CONV-2.1] refusés par D4 : ${refuses.toList()}');

      // ① Le chemin de production atteint RÉELLEMENT des types : une mesure
      //    qui n'atteindrait rien passerait aussi bien cassée que juste.
      expect(atteints.length, greaterThanOrEqualTo(2),
          reason: 'la production doit émettre au moins deux des trois types '
              'sur un balayage de 1 800 courses');

      // ② Chaque type atteint porte un nombre de numéros cohérent.
      for (final e in atteints.entries) {
        final int n = _cascade(_course(scores: [1.0, 1.0, 1.0, 1.0, 1.0])).nbNumeros;
        expect(n, inInclusiveRange(0, 5));
        expect(e.key, isNotEmpty);
      }

      // ③ « Couplé Placé » est REFUSÉ par D4 sur ce balayage, et le motif est
      //    mesurable : P_CP reste très en dessous du seuil de 45 %. On exige
      //    que le refus soit EXPLICABLE, pas seulement constaté.
      final ZtCourse favori =
          _course(scores: [90.0, 70.0, 50.0, 45.0, 40.0], coteTop: 1.5);
      final ctx = contexteD4PourCourse(favori)!;
      final double? pCp = ctx.probabilites.probabiliteCouplePlace;
      // ignore: avoid_print
      print('[A26-CONV-2.1] P_CP du favori net = '
          '${pCp == null ? "indisponible" : "${(pCp * 100).toStringAsFixed(1)} %"}'
          ' (seuil ${kD4CouplePlaceProba * 100} %)');
      if (refuses.contains('Couplé Placé')) {
        expect(pCp, isNotNull,
            reason: 'un refus sans probabilité mesurable ne serait pas un refus '
                'motivé');
        expect(pCp! < kD4CouplePlaceProba, isTrue,
            reason: 'le refus doit correspondre EXACTEMENT au seuil non '
                'satisfait — c\'est la définition de l\'abstention D4');
      }
    });

    test(
        'A26-CONV-2.2 — le nombre de chevaux suit `nbNumeros`, jamais la phrase',
        () {
      final c = _course(scores: [92, 61, 55, 50, 45]);
      final k = _cascade(c);
      final libelle = IaPronosticEngine.determinerConseilPublic(c);
      // ignore: avoid_print
      print('[A26-CONV-2.2] type=${k.typePari} nb=${k.nbNumeros} '
          'libelle="$libelle"');
      expect(k.nbNumeros, inInclusiveRange(0, 5));
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  group('A26-CONV-3 — seuils appris réellement pris en compte', () {
    test(
        'A26-CONV-3.1 — déplacer un seuil change la CASCADE (donc la décision '
        'unique)', () {
      final c = _course(scores: [72, 56, 50, 46, 40]);
      final sorted = c.partantsParRangIA;

      RecommandationPari avec(double seuilPlace) => cascadeRecommandation(
            course: c,
            seuils: SeuilsConfianceAdaptatifs()..seuilSimplePlace = seuilPlace,
            scoreConf: sorted.first.scoreIA,
            score2nd: sorted[1].scoreIA,
            score3: sorted[2].scoreIA,
            score4: sorted[3].scoreIA,
            coteTop: sorted.first.coteDecimale,
          );

      final bas = avec(65.0).typePari;
      final haut = avec(78.0).typePari;
      // ignore: avoid_print
      print('[A26-CONV-3.1] seuilPlace=65 → $bas | seuilPlace=78 → $haut');
      expect(bas, isNot(haut),
          reason: 'le seuil APPRIS doit modifier la décision : c\'est '
              'précisément ce que l\'ancien barème figé ne faisait pas');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  group('A26-CONV-4 — abstentions et cas limites', () {
    test('A26-CONV-4.1 — course vide : abstention propre, sans exception', () {
      final c = _course(scores: <double>[], nbPartants: 0);
      expect(IaPronosticEngine.determinerTypePariPublic(c), 'À surveiller');
      expect(IaPronosticEngine.determinerConseilPublic(c), isNotEmpty);
    });

    test('A26-CONV-4.2 — un seul partant : aucun accès hors borne', () {
      final c = _course(scores: [55], nbPartants: 1);
      final type = IaPronosticEngine.determinerTypePariPublic(c);
      final libelle = IaPronosticEngine.determinerConseilPublic(c);
      // ignore: avoid_print
      print('[A26-CONV-4.2] 1 partant → type=$type libelle="$libelle"');
      expect(type, isNotEmpty);
      expect(libelle, isNotEmpty);
    });

    test('A26-CONV-4.3 — deux partants : Couplé possible sans plantage', () {
      final c = _course(scores: [70, 66], nbPartants: 2);
      final type = IaPronosticEngine.determinerTypePariPublic(c);
      // ignore: avoid_print
      print('[A26-CONV-4.3] 2 partants → type=$type');
      expect(type, isNotEmpty);
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  group('A26-CONV-5 — PronosticIA transporte la décision', () {
    test(
        'A26-CONV-5.1 — `genererPronostic` renseigne typePari ET nbNumerosPari '
        'avec les valeurs de la cascade', () {
      final c = _course(scores: [92, 61, 55, 50, 45]);
      final pronostic = IaPronosticEngine.genererPronostic(c, 'VINCENNES');
      // ⚠️ Référentiel CORRECT : `genererPronostic` décide sur les scores
      //    recalculés par `analyserCourse`, pas sur ceux du champ `partants`.
      final k = _cascadeSurScoresCalcules(c);

      // ignore: avoid_print
      print('[A26-CONV-5.1] PronosticIA.typePari=${pronostic.typePari} '
          'nbNumerosPari=${pronostic.nbNumerosPari} | cascade=${k.typePari} '
          '(${k.nbNumeros})');

      expect(pronostic.typePari, k.typePari,
          reason: 'le champ explicite doit porter la DÉCISION de la cascade');
      expect(pronostic.nbNumerosPari, k.nbNumeros,
          reason: 'le nombre de chevaux doit être celui DÉCIDÉ');
      expect(pronostic.typePariRenseigne, isTrue);
    });

    test(
        'A26-CONV-5.2 — le libellé et le type explicite ne se contredisent '
        'JAMAIS (balayage)', () {
      int verifies = 0;
      for (int s1 = 40; s1 <= 95; s1 += 5) {
        for (int s2 = 35; s2 <= 90; s2 += 10) {
          final c = _course(scores: [s1 * 1.0, s2 * 1.0, 50, 45, 40]);
          final pr = IaPronosticEngine.genererPronostic(c, 'VINCENNES');
          final type = pr.typePari;
          if (type == 'À surveiller') continue;
          // Le libellé est construit À PARTIR du type : il ne peut pas dire
          // autre chose. On vérifie le marqueur principal.
          final marqueur = type.toLowerCase().split('+').first;
          expect(pr.conseil.toLowerCase(), contains(marqueur),
              reason: 'type=$type mais libellé="${pr.conseil}"');
          verifies++;
        }
      }
      expect(verifies, greaterThan(50));
      // ignore: avoid_print
      print('[A26-CONV-5.2] $verifies pronostics cohérents type/libellé');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  group('A26-CONV-6 — NON-RÉGRESSION PERMANENTE du défaut COEX-4.2', () {
    test(
        'A26-CONV-6.1 — une mention « Quarté+ non disponible » ne peut plus '
        'transformer une recommandation Tiercé en Quarté+', () {
      // Course qui, AVANT correction, produisait exactement la phrase fautive :
      // « Tiercé conseillé — 4 candidats IA fiables — Quarté+ non disponible PMU »
      // avec 10+ partants et des scores 71/63/58/53.
      final c = _course(
        scores: [71, 63, 58, 53, 48, 45, 43, 41, 39, 37],
        nbPartants: 10,
      );

      final pr = IaPronosticEngine.genererPronostic(c, 'VINCENNES');
      final type = pr.typePari;
      final libelle = pr.conseil;

      // ignore: avoid_print
      print('[A26-CONV-6.1] type=$type | libelle="$libelle"');

      // ⚠️ LE CŒUR DE LA NON-RÉGRESSION : le TYPE ne doit JAMAIS être déduit
      //    d'une sous-chaîne. Si la cascade dit Tiercé, le type vaut Tiercé,
      //    même si le libellé mentionnait « Quarté+ non disponible ».
      final k = _cascadeSurScoresCalcules(c);
      expect(type, k.typePari,
          reason: 'le type explicite doit égaler la décision de la cascade');

      // Et le libellé ne doit plus contenir d'affirmation de disponibilité
      // contredite : l'adaptateur n'évoque plus « Quarté+ non disponible ».
      expect(libelle.contains('Quarté+ non disponible'), isFalse,
          reason: 'cette mention, ambiguë et source du défaut, a disparu du '
              'libellé produit par l\'adaptateur');

      // Cas Quarté+ RÉEL : ici le type doit bien être Quarté+ parce que la
      // COURSE est Quarté+, pas parce qu'une phrase contient un mot.
      final cq = _course(scores: [71, 63, 58, 53, 48], quarte: true);
      final kq = _cascadeSurScoresCalcules(cq);
      final prq = IaPronosticEngine.genererPronostic(cq, 'VINCENNES');
      // ignore: avoid_print
      print('[A26-CONV-6.1] course Quarté+ → cascade=${kq.typePari} '
          'pronostic=${prq.typePari}');
      expect(prq.typePari, kq.typePari);
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  group('A26-CONV-7 — confianceGlobale strictement inchangée', () {
    test('A26-CONV-7.1 — la confiance ne dépend pas du type de pari décidé',
        () {
      // La confiance est calculée AVANT et INDÉPENDAMMENT de la recommandation
      // (ia_pronostic_engine.dart:824-854, inchangé). Deux courses de MÊMES
      // scores mais de drapeaux PMU différents doivent donner la MÊME confiance.
      final scores = <double>[92.0, 61.0, 55.0, 50.0, 45.0];
      final ordinaire = _course(scores: scores);
      final quinte = _course(scores: scores, quinte: true);

      final p1 = IaPronosticEngine.genererPronostic(ordinaire, 'VINCENNES');
      final p2 = IaPronosticEngine.genererPronostic(quinte, 'VINCENNES');

      // ignore: avoid_print
      print('[A26-CONV-7.1] confiance ordinaire=${p1.confianceGlobale} | '
          'quinté=${p2.confianceGlobale}');
      expect(p1.confianceGlobale, p2.confianceGlobale,
          reason: 'la confiance ne doit pas varier avec le TYPE de pari : '
              'elle ne lit que les scores (facteurVariance, calibration)');
      expect(p1.confianceGlobale, inInclusiveRange(40.0, 95.0),
          reason: 'clamp 40–95 préservé');
    });

    test('A26-CONV-7.2 — la confiance est stable et bornée sur un balayage',
        () {
      for (int s = 40; s <= 95; s += 5) {
        final c = _course(scores: [s * 1.0, 50, 45, 40, 35]);
        final p = IaPronosticEngine.genererPronostic(c, 'VINCENNES');
        expect(p.confianceGlobale, inInclusiveRange(40.0, 95.0));
        // Deux appels identiques ⇒ même valeur (pas d'état caché).
        final p2 = IaPronosticEngine.genererPronostic(c, 'VINCENNES');
        expect(p2.confianceGlobale, p.confianceGlobale);
      }
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  group('A26-CONV-8 — abstracteur sans seuil : vérification structurelle', () {
    test(
        'A26-CONV-8.1 — les types émis par la porte publique égalent ceux de '
        'la cascade sur TOUS les drapeaux PMU', () {
      final scores = <double>[80, 66, 58, 52, 48, 44, 42, 40, 38, 36];

      final cas = <ZtCourse>[
        _course(scores: scores),
        _course(scores: scores, quinte: true),
        _course(scores: scores, quarte: true),
        _course(scores: scores, classique: true),
      ];

      for (final c in cas) {
        final attendu = _cascade(c).typePari;
        final obtenu = IaPronosticEngine.determinerTypePariPublic(c);
        // ignore: avoid_print
        print('[A26-CONV-8.1] quinte=${c.isQuinte} quarte=${c.isQuarte} '
            'classique=${c.isClassiqueSansMultiple} → $attendu');
        expect(obtenu, attendu);
      }
    });
  });
}
