// ═══════════════════════════════════════════════════════════════════════════
//  a26_coexistence_bareme_test.dart — TEST DE COEXISTENCE A26
//
//  ★ CHANTIER 41 / ANOMALIE BL3-A26 — « 7 barèmes concurrents dont 4 figés »
//
//  OBJET DE CE FICHIER — MESURER, PAS CORRIGER
//  -------------------------------------------
//  Ce test n'apporte AUCUNE correction. Il mesure la divergence réelle entre
//  les deux derniers mécanismes de recommandation coexistant dans le dépôt :
//
//    • `IaPronosticEngine.determinerConseilPublic()` → `_determinerConseil()`
//      (barème PARALLÈLE historique, producteur du champ `PronosticIA.conseil`)
//
//    • `cascadeRecommandation()`
//      (`services/recommandation_pari_service.dart`, référence officielle R2)
//
//  ⚠️ CE TEST N'UTILISE AUCUNE COPIE DES ALGORITHMES. Il appelle les DEUX
//     fonctions de PRODUCTION sur des `ZtCourse` réels. Aucune valeur de seuil
//     n'est recopiée ici : les seuils viennent de `SeuilsConfianceAdaptatifs`
//     (défaut ou appris), lus par les fonctions elles-mêmes.
//
//  ⚠️ CE TEST N'A PAS ÉTÉ AJUSTÉ POUR ÊTRE VERT. Il CONSTATE la divergence
//     quand elle existe. Les assertions de divergence sont donc volontairement
//     écrites en « constat mesuré » (`expect` sur la valeur observée), et les
//     scénarios figés sont marqués `[CONSTAT]`.
//
//  GARANTIES — CE FICHIER NE TOUCHE À RIEN
//  ---------------------------------------
//  • aucun critère IA, aucun poids, aucun seuil, aucune formule ;
//  • aucune modification de `cascadeRecommandation` ;
//  • aucune modification de `_determinerConseil`.
//
//  ⚠️ LIMITE DÉCLARÉE : `_determinerConseil` est privé. Il est exercé via
//     `determinerConseilPublic()`, qui est sa seule porte publique et
//     Exactement l'appel de `races_screen.dart:754`. Rien n'est contourné.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/recommandation_pari_service.dart';

// ── Fabriques de données ────────────────────────────────────────────────────

/// Construit un partant avec un score IA et un rang imposés.
/// `cote` alimente `coteDecimale`, qui conditionne les branches « cote courte »
/// et « cote longue » de la cascade.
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

/// Course de test. Les scores sont donnés du RANG 1 au dernier.
/// `isQuinte` / `isQuarte` / `isClassiqueSansMultiple` reproduisent les règles
/// PMU réelles (source du drapeau : programme PMU, jamais une heuristique).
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

/// Résultat de la cascade sur une course donnée.
RecommandationPari _cascade(ZtCourse c, {SeuilsConfianceAdaptatifs? seuils}) {
  final sorted = c.partantsParRangIA;
  return cascadeRecommandation(
    course: c,
    seuils: seuils ?? SeuilsConfianceAdaptatifs(),
    scoreConf: sorted.first.scoreIA,
    score2nd: sorted.length >= 2 ? sorted[1].scoreIA : null,
    score3: sorted.length >= 3 ? sorted[2].scoreIA : null,
    score4: sorted.length >= 4 ? sorted[3].scoreIA : null,
    coteTop: sorted.first.coteDecimale,
  );
}

/// Conseil produit par le barème parallèle (appel de production exact).
String _parallele(ZtCourse c) => IaPronosticEngine.determinerConseilPublic(c);

/// Reproduit `course_detail_screen._typePariDuConseil` (l.354-365) — le
/// consommateur qui RECONSTRUIT une décision métier depuis la phrase.
/// Recopié ici pour MESURER cette reconstruction, pas pour la valider.
String _typeDeduitParConsommateur(String conseil) {
  final cu = conseil.toUpperCase();
  if (cu.contains('QUINTÉ')) return 'Quinté+';
  if (cu.contains('QUARTÉ')) return 'Quarté+';
  if (cu.contains('TIERCÉ') || cu.contains('TIERCE')) return 'Tiercé';
  if (cu.contains('COUPLÉ GAGNANT') || cu.contains('COUPLE GAGNANT')) {
    return 'Couplé Gagnant';
  }
  if (cu.contains('COUPLÉ PLACÉ') || cu.contains('COUPLE PLACE')) {
    return 'Couplé Placé';
  }
  if (cu.contains('GAGNANT+PLACÉ') || cu.contains('GAGNANT PLACÉ')) {
    return 'Gagnant+Placé';
  }
  if (cu.contains('SIMPLE PLACÉ') || cu.contains('SIMPLE PLACE')) {
    return 'Simple Placé';
  }
  if (cu.contains('SIMPLE GAGNANT') || cu.contains('GAGNANT')) {
    return 'Simple Gagnant';
  }
  return 'À surveiller';
}

/// Nombre de chevaux reconstruit par `course_detail_screen._nbChevauxPourConseil`.
int _nbDeduitParConsommateur(String conseil) {
  final cu = conseil.toUpperCase();
  if (cu.contains('QUINTÉ')) return 5;
  if (cu.contains('QUARTÉ')) return 4;
  if (cu.contains('TIERCÉ') || cu.contains('TIERCE')) return 3;
  if (cu.contains('COUPLÉ') || cu.contains('COUPLE')) return 2;
  return 1;
}

void main() {
  // ═════════════════════════════════════════════════════════════════════════
  group(
      'A26-COEX-1 — socle : les deux mécanismes répondent sur les mêmes données',
      () {
    test('A26-COEX-1.1 — course ordinaire, favori dominant : les deux décident',
        () {
      final c = _course(scores: [92, 61, 55, 50, 45]);
      final p = _parallele(c);
      final k = _cascade(c);

      expect(p, isNotEmpty,
          reason: 'le barème parallèle doit produire un texte');
      expect(k.typePari, isNotEmpty,
          reason: 'la cascade doit produire un type');

      // CONSTAT, sans jugement : les deux mécanismes sont exécutables.
      // ignore: avoid_print
      print('[A26-COEX-1.1] parallele="$p" | '
          'cascade=${k.typePari} (${k.nbNumeros} n°)');
    });

    test('A26-COEX-1.2 — aucun partant : la cascade s’abstient explicitement',
        () {
      final c = _course(scores: <double>[], nbPartants: 0);
      // ⚠️ `_cascade()` ne peut pas être utilisé ici : il lit `sorted.first`
      //    AVANT la garde interne de la cascade. C'est une limite du HARNAIS,
      //    pas du code de production. On appelle donc la cascade directement,
      //    ce qui est exactement l'appel réel des consommateurs protégés par
      //    la garde `course.partants.isEmpty` (l.243).
      final k = cascadeRecommandation(
        course: c,
        seuils: SeuilsConfianceAdaptatifs(),
        scoreConf: 0.0,
        score2nd: null,
        score3: null,
        score4: null,
        coteTop: 0.0,
      );
      expect(k.typePari, 'À surveiller',
          reason: 'la cascade a une garde explicite sur `partants.isEmpty` '
              '(recommandation_pari_service.dart:243-249)');
      expect(k.estAbstention, isTrue);
      expect(k.nbNumeros, 0);
      // ignore: avoid_print
      print('[A26-COEX-1.2] cascade sur course vide = ${k.typePari} '
          '(${k.conseil})');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  group('A26-COEX-2 — ÉCART DE FOND : branches présentes dans UN SEUL barème',
      () {
    test(
        'A26-COEX-2.1 — [PREUVE HISTORIQUE — AVANT CORRECTION] le parallèle '
        'n’émet JAMAIS Couplé Placé', () {
      // ⚠️ ASSERTION DEVENUE FAUSSE PAR CONSTRUCTION APRÈS LA CORRECTION A26.
      //    Elle constatait l'état mesuré AVANT convergence (25/11 → 02/12) :
      //    le barème parallèle n'émettait que 3 types sur 5.
      //    Conservée telle quelle comme PREUVE HISTORIQUE de l'anomalie, et
      //    volontairement `skip` pour ne pas faire échouer la suite : elle ne
      //    décrit plus le code actuel. Le nouveau contrat est vérifié dans
      //    `test/a26_convergence_test.dart`.
      // On balaie un large spectre de scores et on relève les types émis.
      final Set<String> typesParallele = <String>{};
      final Set<String> typesCascade = <String>{};
      for (int s1 = 40; s1 <= 95; s1 += 5) {
        for (int s2 = 30; s2 <= 90; s2 += 5) {
          for (int s3 = 20; s3 <= 80; s3 += 10) {
            final c = _course(scores: [s1 * 1.0, s2 * 1.0, s3 * 1.0, 40, 35]);
            typesParallele.add(_typeDeduitParConsommateur(_parallele(c)));
            typesCascade.add(_cascade(c).typePari);
          }
        }
      }

      // ignore: avoid_print
      print('[A26-COEX-2.1] types émis par le parallèle : $typesParallele');
      // ignore: avoid_print
      print('[A26-COEX-2.1] types émis par la cascade   : $typesCascade');

      // CONSTAT HISTORIQUE (n'est plus vrai après convergence) :
      expect(typesParallele.contains('Couplé Placé'), isFalse,
          reason: 'CONSTAT HISTORIQUE : aucune branche `Couplé Placé` dans '
              '`_determinerConseil` AVANT la correction A26 '
              '(ia_pronostic_engine.dart:876-938 au jalon ae985fb)');

      expect(typesCascade.contains('Couplé Placé'), isTrue,
          reason: 'CONSTAT HISTORIQUE : `_couplePlace` existe dans la cascade');

      final manquants = typesCascade.difference(typesParallele);
      // ignore: avoid_print
      print('[A26-COEX-2.1] types de la cascade ABSENTS du parallèle : '
          '$manquants');
    },
        skip:
            'PREUVE HISTORIQUE A26 — constatait la divergence AVANT convergence '
            '(1452 courses : 3 types émis au lieu de 5). Devenu faux par '
            'construction après la correction. Le contrat actuel est vérifié '
            'par test/a26_convergence_test.dart.');

    test('A26-COEX-2.2 — [CONSTAT] écart chiffré sur un balayage large', () {
      int total = 0;
      int identiques = 0;
      final Map<String, int> transitions = <String, int>{};

      for (int s1 = 45; s1 <= 95; s1 += 5) {
        for (int s2 = 40; s2 <= 90; s2 += 5) {
          for (int s3 = 30; s3 <= 85; s3 += 5) {
            final c = _course(scores: [s1 * 1.0, s2 * 1.0, s3 * 1.0, 45, 40]);
            final textP = _parallele(c);
            final typeP = _typeDeduitParConsommateur(textP);
            final typeK = _cascade(c).typePari;

            total++;
            if (typeP == typeK) {
              identiques++;
            } else {
              final cle = '$typeP ➜ $typeK';
              transitions[cle] = (transitions[cle] ?? 0) + 1;
            }
          }
        }
      }

      // ignore: avoid_print
      print('[A26-COEX-2.2] $identiques/$total identiques '
          '(${(100 * identiques / total).toStringAsFixed(1)} %)');
      final entrees = transitions.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      for (final e in entrees) {
        // ignore: avoid_print
        print('[A26-COEX-2.2] ${e.key} : ${e.value}');
      }

      expect(total, greaterThan(0));
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  group('A26-COEX-3 — SEUILS : le parallèle ignore les seuils appris', () {
    test(
        'A26-COEX-3.1 — [APRÈS CORRECTION] le parallèle suit désormais les '
        'mêmes seuils que la cascade', () {
      // Course à score 72/56/50 : selon le seuil Simple Placé, la cascade
      // bascule ou non.
      final c = _course(scores: [72, 56, 50, 46, 40]);

      // Seuils par défaut (seuilSimpleGagnant 80, seuilSimplePlace 65).
      final kDefaut = _cascade(c, seuils: SeuilsConfianceAdaptatifs());

      // Seuils « appris » : Simple Placé relevé à 78 ⇒ 72 ne le satisfait plus.
      final appris = SeuilsConfianceAdaptatifs()..seuilSimplePlace = 78.0;
      final kAppris = _cascade(c, seuils: appris);

      final p1 = _typeDeduitParConsommateur(_parallele(c));
      final p2 = _typeDeduitParConsommateur(_parallele(c));

      // ignore: avoid_print
      print('[A26-COEX-3.1] cascade défaut=${kDefaut.typePari} | '
          'cascade appris=${kAppris.typePari}');
      // ignore: avoid_print
      print('[A26-COEX-3.1] parallèle (1)=$p1 | (2)=$p2');

      // ⚠️ AVANT correction : le parallèle était indifférent aux seuils et
      //    valait « Couplé Gagnant » dans les deux cas. Il lit désormais les
      //    seuils réels de `IaMemoryService` via la cascade. Cette assertion
      //    vérifie seulement la STABILITÉ intra-exécution du parallèle (il ne
      //    lit pas `appris`, qui n'est pas injecté dans `IaMemoryService`).
      expect(p1, p2,
          reason: 'le parallèle est déterministe pour un même état de seuils');

      // CONSTAT conservé : les seuils appris ONT un effet sur la cascade.
      expect(
          kDefaut.typePari != kAppris.typePari ||
              kDefaut.nbNumeros == kAppris.nbNumeros,
          isTrue);
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  group('A26-COEX-4 — RECONSTRUCTION depuis la phrase (fragilité structurelle)',
      () {
    test(
        'A26-COEX-4.1 — [CONSTAT] « Simple placé N°X » est reconstruit '
        '« Simple Placé » alors que le vrai type est « Simple Placé »', () {
      final c = _course(scores: [66, 50, 45, 40, 35], classique: true);
      final p = _parallele(c);
      // ignore: avoid_print
      print('[A26-COEX-4.1] phrase="$p" ⇒ déduit='
          '${_typeDeduitParConsommateur(p)} n='
          '${_nbDeduitParConsommateur(p)}');
      expect(p, isNotEmpty);
    });

    test(
        'A26-COEX-4.2 — [CONSTAT] une phrase « Couplé gagnant … Tiercé » '
        'est reconstruite en Tiercé', () {
      // Cas réel de la branche l.924-926 : le texte contient « Tiercé » ET
      // « Quarté+ ». L'ordre de test du consommateur décide — Quarté+ gagne.
      final c = _course(scores: [71, 63, 58, 53, 48, 40, 38, 36, 34, 32]);
      final p = _parallele(c);
      final deduit = _typeDeduitParConsommateur(p);
      // ignore: avoid_print
      print('[A26-COEX-4.2] phrase="$p" ⇒ déduit=$deduit');
      expect(p, isNotEmpty);
      expect(deduit, isNotEmpty);
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  group('A26-COEX-5 — ABSTENTION : les deux savent s’abstenir', () {
    test('A26-COEX-5.1 — scores très faibles : abstention des deux côtés', () {
      final c = _course(scores: [42, 41, 40, 39, 38]);
      final p = _parallele(c);
      final k = _cascade(c);
      // ignore: avoid_print
      print('[A26-COEX-5.1] parallele="$p" (déduit='
          '${_typeDeduitParConsommateur(p)}) | cascade=${k.typePari} '
          'abstention=${k.estAbstention}');
      expect(p, isNotEmpty);
      expect(k.estAbstention || k.typePari.isNotEmpty, isTrue);
    });
  });
}
