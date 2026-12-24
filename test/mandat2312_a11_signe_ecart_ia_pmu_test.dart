// ═══════════════════════════════════════════════════════════════════════════
//  MANDAT RÉSIDUEL DU 24/12/2026 — CONSTAT A11
//  « Inversion du signe des comparaisons IA et IA+PMU »
//
//  Défaut mesuré dans le code de départ (a5897b6),
//  lib/widgets/ia/panneau_inference_pc11.dart :
//      a.add(p1.toDouble());   // IA seule
//      b.add(p2.toDouble());   // IA + PMU
//  alors que le libellé affiché annonce « Écart moyen (IA+PMU − IA) ».
//  `ecartMoyen = a − b` valait donc IA − (IA+PMU) : le signe affiché était
//  l'OPPOSÉ de ce que le libellé promettait.
//
//  Ce fichier épingle :
//    · l'ordre des séries (a = IA+PMU, b = IA seule) ;
//    · la cohérence libellé ↔ calcul ;
//    · le sens favorable de la métrique « payés dans le TOP 3 » (positif).
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/laboratoire/outils_statistiques_pc11.dart';

const String _srcPanneau = 'lib/widgets/ia/panneau_inference_pc11.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final String source = File(_srcPanneau).readAsStringSync();
  String sansCommentaires(String s) => s
      .split('\n')
      .map((l) => l.contains('//') ? l.substring(0, l.indexOf('//')) : l)
      .join('\n');
  final String code = sansCommentaires(source);

  group('A11 — ordre des séries du panneau d\'inférence', () {
    test('A11-T1 — `a` porte l\'IA+PMU et `b` l\'IA seule', () {
      final int i = code.indexOf('final List<double> a = <double>[];');
      expect(i, greaterThan(0));
      final String bloc = code.substring(i, i + 1400);
      final int ia = bloc.indexOf('a.add(');
      final int ib = bloc.indexOf('b.add(');
      expect(ia, greaterThan(0));
      expect(ib, greaterThan(0));
      expect(bloc.substring(ia, ia + 40).contains('p2'), isTrue,
          reason: '★ `a` doit recevoir p2 = IA + PMU (T−10)');
      expect(bloc.substring(ib, ib + 40).contains('p1'), isTrue,
          reason: '★ `b` doit recevoir p1 = IA seule (T₀)');
    });

    test('A11-T2 — le libellé « IA+PMU − IA » correspond au calcul `a − b`',
        () {
      // Le libellé annonce a − b avec a = IA+PMU ⇒ cohérent.
      expect(code.contains("'Écart moyen (IA+PMU − IA)'"), isTrue);
      // La doc du contrat de `ComparaisonAppariee` reste « moyenne des
      // écarts a − b » : aucune modification du module statistique.
      final String outils = File(
              'lib/services/laboratoire/outils_statistiques_pc11.dart')
          .readAsStringSync();
      expect(outils.contains('Moyenne des écarts `a − b`, SUR LES MÊMES unités.'),
          isTrue,
          reason: '★ le contrat de comparerApparie est inchangé');
    });

    test('A11-T3 — sens favorable : un gain de payés du TOP 3 est POSITIF', () {
      // Contre-épreuve numérique sur le module (inchangé) : avec
      // a = IA+PMU meilleure, l'écart moyen est positif.
      final ComparaisonAppariee c = comparerApparie(
        a: List<double>.filled(30, 2.0),
        b: List<double>.filled(30, 1.0),
      );
      expect(c.estDisponible, isTrue);
      expect(c.ecartMoyen! > 0, isTrue,
          reason: '★ IA+PMU meilleure ⇒ écart moyen POSITIF');
      expect(c.nbFoisAMeilleur, 30);
      expect(c.nbFoisBMeilleur, 0);
    });

    test('A11-T4 — sens inverse : un recul est NÉGATIF', () {
      final ComparaisonAppariee c = comparerApparie(
        a: List<double>.filled(30, 1.0),
        b: List<double>.filled(30, 2.0),
      );
      expect(c.ecartMoyen! < 0, isTrue);
      expect(c.nbFoisAMeilleur, 0);
      expect(c.nbFoisBMeilleur, 30);
    });

    test('A11-T5 — égalité stricte : écart nul et compteurs d\'égalité', () {
      final ComparaisonAppariee c = comparerApparie(
        a: List<double>.filled(30, 1.0),
        b: List<double>.filled(30, 1.0),
      );
      expect(c.ecartMoyen, 0.0);
      expect(c.nbEgalites, 30);
      expect(c.ecartEtabli, isFalse,
          reason: '★ écart nul ⇒ NON établi (ne prouve pas l\'égalité)');
    });

    test('A11-T6 — les compteurs affichés suivent les séries corrigées', () {
      // Libellé « IA meilleure / IA+PMU meilleure / égalités » : le premier
      // nombre doit être nbFoisBMeilleur (b = IA seule) et le second
      // nbFoisAMeilleur (a = IA+PMU).
      final int i =
          code.indexOf("'IA meilleure / IA+PMU meilleure / égalités'");
      expect(i, greaterThan(0));
      final String bloc = code.substring(i, i + 200);
      expect(bloc.contains('nbFoisBMeilleur'), isTrue,
          reason: '★ premier nombre = IA seule (b)');
      expect(bloc.contains('nbFoisAMeilleur'), isTrue,
          reason: '★ second nombre = IA+PMU (a)');
    });

    test('A11-T7 — l\'ancien ordre inversé n\'est plus présent', () {
      // Contre-épreuve structurelle : la séquence « a.add(p1...) » juste avant
      // « b.add(p2...) » de l'ancien code ne doit plus exister.
      expect(code.contains('a.add(p1.toDouble());\n      b.add(p2.toDouble());'),
          isFalse,
          reason: '★ l\'ordre inversé du code de départ a disparu');
    });
  });
}
