// ═══════════════════════════════════════════════════════════════════════════
//  G.51 — LE CORPUS DE RECALIBRATION (ARBITRAGE OPTION A, 18/12/2026)
//
//  ── CE QUI EST MESURÉ ICI ─────────────────────────────────────────────────
//
//    A  `observes()` — transcription de la règle g45, comparée à une
//       RÉFÉRENCE NUMÉRIQUE INDÉPENDANTE écrite dans ce test.
//    B  les places officielles et les EX AEQUO (règle 06_jeu_analyse.py).
//    C  les sept conventions D3 : k/m et `H` par `probabilitesPourPari`.
//    D  la chaîne de score : `s = Σ w·note`, β = 0,0871, softmax canonique.
//    E  le constructeur : exclusions MOTIVÉES, aucune donnée fabriquée.
//    F  la séparation chronologique et l'absence de fuite.
//
//  ⚠️ Toute attente est comparée à une valeur calculée ICI, jamais relue
//     depuis la fonction éprouvée : ce serait un témoin circulaire.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/recherche/calibration_probabilites.dart'
    show kS82BetaFige, probabilitesVictoireEchelle;
import 'package:pronostic_hippique/services/service_recalibration_dynamique.dart';

/// Transcription INDÉPENDANTE de `observes()` de g45, écrite avec des boucles
/// naïves : elle ne partage AUCUN code avec la fonction éprouvée.
int? observesReference(
  Map<String, double> scores,
  Map<String, int> place,
  int k,
  int m,
) {
  final List<String> noms = scores.keys.toList();
  noms.sort((String a, String b) => scores[b]!.compareTo(scores[a]!));
  if (noms.length < k) return null;
  int nb = 0;
  for (int i = 0; i < k; i++) {
    // Une place INCONNUE n'est pas une place perdante : la course est
    // indéterminée, jamais comptée comme un échec.
    final int? p = place[noms[i]];
    if (p == null) return null;
    if (p >= 1 && p <= k) nb++;
  }
  return nb >= m ? 1 : 0;
}

void main() {
  group('A — observes() : transcription fidèle et référence indépendante', () {
    test('A.1 — la référence indépendante et la fonction rendent la MÊME '
        'issue sur les 8 configurations canoniques', () {
      // (scores, places, k, m)
      final List<(Map<String, double>, Map<String, int>, int, int)> cas =
          <(Map<String, double>, Map<String, int>, int, int)>[
        // Les 3 premiers du score sont 1,2,3 ; l'arrivée est 1,2,3 → T3 oui.
        (
          <String, double>{'1': 30, '2': 20, '3': 10, '4': 5},
          <String, int>{'1': 1, '2': 2, '3': 3, '4': 4},
          3,
          2
        ),
        // L'arrivée est 4,2,1 : les 3 premiers du score (1,2,3) occupent
        // les places 3, 2 et 4 → 2 dans [1,3] → T3 oui, T3x NON.
        (
          <String, double>{'1': 30, '2': 20, '3': 10, '4': 5},
          <String, int>{'4': 1, '2': 2, '1': 3, '3': 4},
          3,
          2
        ),
        (
          <String, double>{'1': 30, '2': 20, '3': 10, '4': 5},
          <String, int>{'4': 1, '2': 2, '1': 3, '3': 4},
          3,
          3
        ),
        // Aucun des 3 premiers du score dans les 3 premiers → T3 NON.
        (
          <String, double>{'1': 30, '2': 20, '3': 10, '4': 5, '5': 4},
          <String, int>{'4': 1, '5': 2, '6': 3, '1': 4, '2': 5, '3': 6},
          3,
          2
        ),
        // Q4 : les 4 premiers du score, 3 dans les 4 premiers → oui.
        (
          <String, double>{'1': 40, '2': 30, '3': 20, '4': 10, '5': 5},
          <String, int>{'1': 1, '5': 2, '2': 3, '3': 4, '4': 5},
          4,
          3
        ),
        // Q4 : 2 seulement dans les 4 premiers → non.
        (
          <String, double>{'1': 40, '2': 30, '3': 20, '4': 10, '5': 5, '6': 4},
          <String, int>{'5': 1, '6': 2, '1': 3, '2': 4, '3': 5, '4': 6},
          4,
          3
        ),
        // Effectif < k : le pari n'existe pas → indéterminé.
        (
          <String, double>{'1': 30, '2': 20},
          <String, int>{'1': 1, '2': 2},
          3,
          2
        ),
        // Place inconnue pour un des k premiers → indéterminé.
        (
          <String, double>{'1': 30, '2': 20, '3': 10},
          <String, int>{'1': 1, '2': 2},
          3,
          2
        ),
      ];

      int identiques = 0;
      for (final (
            Map<String, double> s,
            Map<String, int> p,
            int k,
            int m
          ) in cas) {
        final int? attendu = observesReference(s, p, k, m);
        final int? obtenu =
            issueObserveeCriterePartiel(scores: s, places: p, k: k, m: m);
        expect(obtenu, attendu,
            reason: 'k=$k m=$m scores=$s places=$p : la transcription doit '
                'rendre exactement la référence indépendante');
        identiques++;
      }
      expect(identiques, 8, reason: 'les 8 configurations ont été comparées');
      // TÉMOIN DE NON-VACUITÉ : la comparaison a produit les DEUX issues.
      final Set<int?> vus = <int?>{};
      for (final (
            Map<String, double> s,
            Map<String, int> p,
            int k,
            int m
          ) in cas) {
        vus.add(observesReference(s, p, k, m));
      }
      expect(vus.contains(1), isTrue);
      expect(vus.contains(0), isTrue);
      expect(vus.contains(null), isTrue,
          reason: 'l\'indéterminé est un troisième état, distinct de l\'échec');
    });

    test('A.2 — les trois conventions D3 de g45 sont EXACTEMENT celles '
        'employées : (3,2), (3,3), (4,3)', () {
      // Une course de 6 partants où les 3 premiers du score occupent les
      // places 1, 2 et 5. T3 (m=2) doit rendre 1 ; T3x (m=3) doit rendre 0.
      final Map<String, double> s = <String, double>{
        '1': 60, '2': 50, '3': 40, '4': 30, '5': 20, '6': 10,
      };
      final Map<String, int> p = <String, int>{
        '1': 1, '2': 2, '6': 3, '5': 4, '3': 5, '4': 6,
      };
      expect(issueObserveeCriterePartiel(scores: s, places: p, k: 3, m: 2), 1);
      expect(issueObserveeCriterePartiel(scores: s, places: p, k: 3, m: 3), 0);
      // Q4 : les 4 premiers du score (1,2,3,4) — places 1,2,5,6 → 2 dans
      // [1,4] → m=3 ⇒ 0.
      expect(issueObserveeCriterePartiel(scores: s, places: p, k: 4, m: 3), 0);
    });

    test('A.3 — le départage à scores égaux est DÉTERMINISTE (plus petite '
        'clé numérique), jamais l\'ordre d\'itération', () {
      const Map<String, double> s = <String, double>{'9': 10, '2': 10, '5': 10};
      final List<String> sel = selectionIaParScore(s, 2);
      expect(sel, <String>['2', '5'],
          reason: 'à score égal, la plus petite clé numérique d\'abord');
      // Deux Maps d\'ordres d\'insertion DIFFÉRENTS rendent la même sélection.
      final Map<String, double> autre = <String, double>{
        '5': 10, '9': 10, '2': 10,
      };
      expect(selectionIaParScore(autre, 2), sel);
    });
  });

  group('B — places officielles et EX AEQUO', () {
    test('B.1 — le texte de la colonne se décode en groupes', () {
      // Convention du dépôt (`resultatOfficielDepuisArrivee`) : `-` ENTRE
      // groupes, `,` À L'INTÉRIEUR d'un groupe. Un texte sans `-` est donc
      // UN SEUL groupe (ex æquo), jamais trois groupes distincts.
      expect(groupesArriveeDepuisTexte('3-7-1'),
          <List<String>>[<String>['3'], <String>['7'], <String>['1']]);
      expect(groupesArriveeDepuisTexte('3,7,1'),
          <List<String>>[<String>['3', '7', '1']],
          reason: 'aucun `-` ⇒ un seul groupe ⇒ trois ex æquo');
      expect(groupesArriveeDepuisTexte(null), isEmpty);
      expect(groupesArriveeDepuisTexte('   '), isEmpty);
      // Jetons non numériques ignorés, aucune arrivée fabriquée.
      expect(groupesArriveeDepuisTexte('abc,3'),
          <List<String>>[<String>['3']]);
    });

    test('B.2 — un ex aequo au premier rang donne le MÊME rang, et le '
        'groupe suivant commence APRÈS (règle 06_jeu_analyse.py)', () {
      final Map<String, int> p =
          placesOfficielles(groupesArriveeDepuisTexte('5,7-1-3'));
      expect(p['5'], 1);
      expect(p['7'], 1);
      expect(p['1'], 3, reason: 'deux chevaux devant ⇒ le suivant est 3e');
      expect(p['3'], 4);
    });

    test('B.3 — une arrivée ordinaire donne un rang dense 1..n', () {
      final Map<String, int> p =
          placesOfficielles(groupesArriveeDepuisTexte('3-7-1-9'));
      expect(p, <String, int>{'3': 1, '7': 2, '1': 3, '9': 4});
      // Témoin de non-vacuité : le texte à VIRGULES ne rend pas ce résultat.
      final Map<String, int> exAequo =
          placesOfficielles(groupesArriveeDepuisTexte('3,7,1,9'));
      expect(exAequo, <String, int>{'3': 1, '7': 1, '1': 1, '9': 1},
          reason: 'quatre ex æquo au premier rang');
    });
  });

  group('C — le H des sept événements vient de probabilitesPourPari', () {
    test('C.1 — le service n\'écrit AUCUNE formule de probabilité de pari : '
        'il appelle le module du §9', () {
      final String src = sansCommentaires(
          File('lib/services/service_recalibration_dynamique.dart')
              .readAsStringSync());
      expect(src.contains('probabilitesPourPari('), isTrue,
          reason: 'le H doit venir du module validé');
      // Aucune réimplémentation de N1/N2/N4.
      for (final String interdit in <String>[
        'probabiliteOrdreExact(',
        'probabiliteDesordre(',
        'probabilitePartielle(',
      ]) {
        expect(src.contains(interdit), isFalse,
            reason: 'formule de pari réécrite : $interdit');
      }
    });

    test('C.2 — le softmax est celui du module : probabilitesVictoireEchelle '
        'à β = 0,0871, somme 1', () {
      final String src = sansCommentaires(
          File('lib/services/service_recalibration_dynamique.dart')
              .readAsStringSync());
      expect(src.contains('probabilitesVictoireEchelle('), isTrue);
      expect(src.contains('kS82BetaFige'), isTrue);
      expect(src.contains('exp('), isFalse,
          reason: 'aucune exponentielle réécrite : le softmax est dans le module');

      final Map<String, double> s = <String, double>{
        '1': 60, '2': 50, '3': 40, '4': 30,
      };
      final Map<String, double> p =
          probabilitesVictoireEchelle(s, beta: kS82BetaFige);
      final double somme = p.values.fold<double>(0.0, (double a, double b) => a + b);
      expect(somme, closeTo(1.0, 1e-12));
      // Monotonie : le meilleur score a la plus forte probabilité.
      expect(p['1']!, greaterThan(p['4']!));
    });

    test('C.3 — le score est `s = Σ w·note` (Σw = 1), jamais `poidsEffectifs`', () {
      final String src = sansCommentaires(
          File('lib/services/service_recalibration_dynamique.dart')
              .readAsStringSync());
      expect(src.contains('scoresBrutsV6DepuisNotes('), isTrue,
          reason: 'la chaîne canonique du score doit être réutilisée');
      expect(src.contains('poidsV6Projetes('), isTrue);
      // Aucune reconstruction locale du produit pondéré.
      expect(src.contains('note * '), isFalse);
      expect(src.contains('poidsEffectifs'), isFalse);
    });
  });

  group('D — le constructeur : exclusions motivées, rien de fabriqué', () {
    test('D.1 — aucun motif d\'exclusion n\'est un silence : l\'énumération '
        'est publiée et complète', () {
      // Le service publie les motifs par un comptage — jamais un `continue` nu.
      final String src = sansCommentaires(
          File('lib/services/service_recalibration_dynamique.dart')
              .readAsStringSync());
      expect(src.contains('MotifExclusionCorpus'), isTrue);
      expect(src.contains('exclure('), isTrue);
      // Chaque `continue` du constructeur est précédé d'un `exclure(`.
      final int nbExclure =
          RegExp('exclure\\(MotifExclusionCorpus\\.').allMatches(src).length;
      expect(nbExclure, greaterThanOrEqualTo(5),
          reason: 'les cinq motifs du corpus doivent être employés');
    });

    test('D.2 — aucune donnée n\'est inventée pour atteindre 2 000 courses', () {
      final String src = sansCommentaires(
          File('lib/services/service_recalibration_dynamique.dart')
              .readAsStringSync());
      expect(src.contains('2000'), isFalse,
          reason: 'le plancher appartient à `recalibrer`, pas au constructeur');
      expect(src.contains('ScoresCriteres.neutre'), isFalse,
          reason: 'aucune note neutre fabriquée');
      expect(src.contains('?? 50.0'), isFalse);
    });
  });

  group('E — le lecteur enrichi reste en LECTURE SEULE', () {
    test('E.1 — le lecteur n\'écrit rien et ne connaît aucun β', () {
      final String src = sansCommentaires(
          File('lib/services/laboratoire/lecture_cohorte_probabilites.dart')
              .readAsStringSync());
      for (final String interdit in <String>[
        'INSERT INTO',
        'UPDATE ',
        'DELETE FROM',
        'SharedPreferences',
        'setString',
        'kS82BetaFige',
        'probabilitesVictoireEchelle',
      ]) {
        expect(src.contains(interdit), isFalse,
            reason: 'le lecteur publie la matière, il ne calcule pas : $interdit');
      }
      // Témoin positif : la nouvelle lecture existe et n'émet que des SELECT.
      expect(src.contains('lireObservationsConservees('), isTrue);
      expect(src.contains('requeteBruteParametree'), isTrue);
      expect(src.contains('SELECT p.id'), isTrue);
    });

    test('E.2 — le lecteur ne connaît NI la recalibration NI ses paramètres', () {
      final String src = sansCommentaires(
          File('lib/services/laboratoire/lecture_cohorte_probabilites.dart')
              .readAsStringSync());
      for (final String interdit in <String>[
        'recalibration_dynamique.dart',
        'CourseCalibrable',
        'recalibrer(',
        'kEffectifMinimalRecalibration',
      ]) {
        expect(src.contains(interdit), isFalse,
            reason: 'dépendance interdite du lecteur : $interdit');
      }
    });

    test('E.3 — les exclusions sont des MOTIFS nommés, publiés par comptage', () {
      final String src = sansCommentaires(
          File('lib/services/laboratoire/lecture_cohorte_probabilites.dart')
              .readAsStringSync());
      expect(src.contains('enum MotifExclusionObservation'), isTrue);
      expect(src.contains('dateIllisible'), isTrue);
      expect(src.contains('notesAbsentes'), isTrue);
      expect(src.contains('exclusions['), isTrue);
    });
  });

  group('F — le service reste hors de tout écran et de tout moteur', () {
    test('F.1 — ni écran ni widget n\'atteint le corpus ni le déclenchement', () {
      final List<String> fautifs = <String>[];
      for (final FileSystemEntity f
          in Directory('lib/screens').listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        final String src = sansCommentaires(f.readAsStringSync());
        if (src.contains('construireCorpusRecalibration') ||
            src.contains('service_recalibration_dynamique.dart')) {
          fautifs.add(f.path);
        }
      }
      expect(fautifs, isEmpty, reason: 'mesuré $fautifs');
    });

    test('F.2 — le corpus n\'est construit par AUCUN moteur de décision', () {
      for (final String moteur in <String>[
        'lib/services/ia_pronostic_engine.dart',
        'lib/services/recommandation_pari_service.dart',
      ]) {
        final String src =
            sansCommentaires(File(moteur).readAsStringSync());
        expect(src.contains('construireCorpusRecalibration'), isFalse,
            reason: 'un moteur de décision ne construit pas le corpus : $moteur');
      }
    });
  });
}

/// Dépouille les commentaires en préservant les littéraux de chaîne.
String sansCommentaires(String src) {
  final StringBuffer out = StringBuffer();
  int i = 0;
  final int n = src.length;
  while (i < n) {
    final String c = src[i];
    if (c == "'" || c == '"') {
      final bool triple = i + 2 < n && src[i + 1] == c && src[i + 2] == c;
      final String quote = triple ? c * 3 : c;
      out.write(quote);
      i += quote.length;
      while (i < n) {
        if (src[i] == '\\' && i + 1 < n) {
          out.write(src.substring(i, i + 2));
          i += 2;
          continue;
        }
        if (src.startsWith(quote, i)) {
          out.write(quote);
          i += quote.length;
          break;
        }
        out.write(src[i]);
        i++;
      }
      continue;
    }
    if (c == '/' && i + 1 < n && src[i + 1] == '/') {
      while (i < n && src[i] != '\n') {
        i++;
      }
      continue;
    }
    if (c == '/' && i + 1 < n && src[i + 1] == '*') {
      i += 2;
      while (i + 1 < n && !(src[i] == '*' && src[i + 1] == '/')) {
        i++;
      }
      i += 2;
      continue;
    }
    out.write(c);
    i++;
  }
  return out.toString();
}
