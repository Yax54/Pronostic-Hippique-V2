// ═══════════════════════════════════════════════════════════════════════════
//  PC-11 — TÉMOINS D'EXÉCUTION RÉELLE DE V6 DEPUIS LE LABORATOIRE
//
//  Ce que ces témoins prouvent, et rien de plus :
//    ① V6 s'EXÉCUTE réellement sur un jeu de notes, et rend k coefficients ;
//    ② l'exécution est DÉTERMINISTE (deux appels ⇒ même résultat) ;
//    ③ la pénalité ρ a un effet RÉEL (ρ grand ⇒ coefficients plus petits) ;
//    ④ les poids normalisés somment à 1 quand ils sont non nuls ;
//    ⑤ le panneau du Laboratoire APPELLE effectivement V6 et la normalisation —
//       c'est le raccordement, pas seulement l'existence de la fonction ;
//    ⑥ rien de protégé n'est touché : le panneau n'écrit aucun poids.
//
//  ⚠️ Ces témoins ne mesurent AUCUNE performance. Ils prouvent une chaîne de
//     calcul et un raccordement, pas une supériorité de V6.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/services/recherche/variantes_mathematiques.dart';

/// Petit jeu : 3 courses × 4 partants × 2 critères.
List<List<List<double>>> _notes() => <List<List<double>>>[
      <List<double>>[
        <double>[0.9, 0.2],
        <double>[0.5, 0.6],
        <double>[0.2, 0.8],
        <double>[0.1, 0.3],
      ],
      <List<double>>[
        <double>[0.3, 0.7],
        <double>[0.8, 0.1],
        <double>[0.4, 0.4],
        <double>[0.2, 0.9],
      ],
      <List<double>>[
        <double>[0.7, 0.3],
        <double>[0.2, 0.9],
        <double>[0.9, 0.2],
        <double>[0.4, 0.5],
      ],
    ];

void main() {
  group('PC-11 — V6 exécutable', () {
    test('① V6 rend k coefficients sur un jeu réel', () {
      final List<double> theta =
          estimerCoefficientsParVraisemblance(_notes(), const <int>[0, 1, 2]);
      expect(theta.length, 2, reason: 'un coefficient par critère (k = 2)');
      expect(theta.every((double v) => v.isFinite), isTrue,
          reason: 'aucun coefficient infini ou NaN');
    });

    test('② l\'exécution est DÉTERMINISTE', () {
      final List<double> a =
          estimerCoefficientsParVraisemblance(_notes(), const <int>[0, 1, 2]);
      final List<double> b =
          estimerCoefficientsParVraisemblance(_notes(), const <int>[0, 1, 2]);
      expect(a, b, reason: 'Newton depuis zéro, sans aléa : même résultat');
    });

    test('③ la pénalité ρ a un effet RÉEL', () {
      final List<double> faible = estimerCoefficientsParVraisemblance(
          _notes(), const <int>[0, 1, 2],
          rho: 0.001);
      final List<double> forte = estimerCoefficientsParVraisemblance(
          _notes(), const <int>[0, 1, 2],
          rho: 10.0);
      final double normeFaible =
          faible.fold<double>(0.0, (double s, double v) => s + v.abs());
      final double normeForte =
          forte.fold<double>(0.0, (double s, double v) => s + v.abs());
      expect(normeForte, lessThan(normeFaible),
          reason: 'ρ = 10 doit rétrécir les coefficients face à ρ = 0,001');
    });

    test('④ les poids normalisés somment à 1 quand ils sont non nuls', () {
      final List<double> theta =
          estimerCoefficientsParVraisemblance(_notes(), const <int>[0, 1, 2]);
      final List<double> w = poidsPositifsNormalises(theta);
      final double somme = w.fold<double>(0.0, (double s, double v) => s + v);
      if (w.every((double v) => v == 0.0)) {
        expect(somme, 0.0, reason: 'aucune part positive ⇒ pas de poids inventé');
      } else {
        expect(somme, closeTo(1.0, 1e-9));
      }
      expect(w.every((double v) => v >= 0.0), isTrue,
          reason: 'les parties négatives sont ramenées à zéro, jamais inversées');
    });

    test('⑤ le panneau du Laboratoire APPELLE réellement V6', () {
      // ⚠️ On lit le CODE EN RETIRANT LES COMMENTAIRES : le panneau CITE ces
      //    noms dans sa prose pour expliquer ce qu'il fait. Confondre
      //    « mentionné » et « appelé » était exactement le défaut d'origine.
      final String brut =
          File('lib/widgets/ia/panneau_v6_experimental.dart').readAsStringSync();
      final String code = brut
          .split('\n')
          .where((String l) => !l.trimLeft().startsWith('//'))
          .join('\n');

      expect(code.contains('estimerCoefficientsParVraisemblance'),
          isTrue,
          reason: 'V6 doit être EXÉCUTÉ par le panneau, pas seulement importé');
      expect(code.contains('poidsPositifsNormalises'), isTrue);
      expect(code.contains('verdictPlaceAvecEffectifInconnu'), isTrue);
      expect(code.contains('effectifMinimalComparaison'), isTrue,
          reason: 'la fonction d\'origine reste utilisée');
    });

    test('⑥ le panneau n\'écrit aucun poids de production', () {
      final String brut =
          File('lib/widgets/ia/panneau_v6_experimental.dart').readAsStringSync();
      // ⚠️ TROIS FILTRES, ET ILS SONT NÉCESSAIRES : on retire (a) les lignes de
      //    commentaire, (b) les littéraux de chaîne entre guillemets simples ou
      //    doubles. Sans (b), le message d'avertissement « `IaPoidsAdaptatifs`
      //    reste à appliquer » serait pris pour un USAGE — c'est exactement le
      //    faux positif que ce témoin a rencontré au premier essai.
      final String sansCommentaires = brut
          .split('\n')
          .where((String l) => !l.trimLeft().startsWith('//'))
          .join('\n');
      final String code = sansCommentaires
          .replaceAll(RegExp(r"'[^'\n]*'"), "''")
          .replaceAll(RegExp(r'"[^"\n]*"'), '""');

      for (final String interdit in <String>[
        'IaMemoryService',
        'IaPoidsAdaptatifs',
        'setDouble(',
        'sauvegarder',
        'apprendre',
      ]) {
        expect(code.contains(interdit), isFalse,
            reason: 'le panneau ne doit pas EMPLOYER `$interdit` '
                '(il peut le CITER dans un message)');
      }
    });
  });
}
