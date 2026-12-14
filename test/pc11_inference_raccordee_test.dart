// ═══════════════════════════════════════════════════════════════════════════
//  PC-11 — PREUVE DE RACCORDEMENT (mesure, pas déclaration)
//
//  Ce fichier ne teste pas la théorie : il teste que le module d'inférence
//  est ATTEIGNABLE depuis le Laboratoire et qu'il n'a touché aucun mécanisme
//  protégé. Les gardes de branchement lisent le CODE des .dart (commentaires
//  retirés), pour ne pas confondre « cité » et « utilisé ».
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/services/laboratoire/outils_statistiques_pc11.dart';

/// Code sans commentaires : évite de confondre mention et usage.
String _codeDe(String chemin) {
  final String brut = File(chemin).readAsStringSync();
  return brut
      .split('\n')
      .where((String l) {
        final String t = l.trimLeft();
        return !t.startsWith('//') &&
            !t.startsWith('///') &&
            !t.startsWith('*') &&
            !t.startsWith('/*');
      })
      .join('\n');
}

void main() {
  // ── A. Le module est MONTÉ dans le Laboratoire ────────────────────────────
  test('PC11-A le Laboratoire IA monte le panneau d\'inférence', () {
    final String code = _codeDe('lib/screens/simulation_screen.dart');
    expect(code.contains('PanneauInferencePc11'), isTrue,
        reason: 'Le panneau doit être effectivement monté, pas seulement écrit.');
    expect(
        code.contains("import '../widgets/ia/panneau_inference_pc11.dart';"),
        isTrue);
  });

  test('PC11-A2 le panneau consomme le module d\'inférence', () {
    final String code = _codeDe('lib/widgets/ia/panneau_inference_pc11.dart');
    for (final String f in <String>[
      'intervalleConfianceMoyenne',
      'comparerApparie',
      'corrigerBonferroni',
      'kEffectifMinimalPc11',
    ]) {
      expect(code.contains(f), isTrue, reason: '$f doit être appelé.');
    }
  });

  // ── B. Indépendance vis-à-vis de l'apprentissage de production ───────────
  test('PC11-B le module d\'inférence ne touche aucun mécanisme protégé', () {
    final String code =
        _codeDe('lib/services/laboratoire/outils_statistiques_pc11.dart');
    // ⚠️ `kSeptSeuilsProduction` NOMME les sept seuils : c'est une liste de
    //    grandeurs MESURABLES, pas une valeur de seuil. Interdire le mot
    //    reviendrait à interdire au Laboratoire de savoir ce qu'il mesure.
    //    On interdit donc l'AFFECTATION de seuils et l'APPEL au moteur.
    for (final String interdit in <String>[
      'IaMemoryService',
      'SharedPreferences',
      'Hive',
      'DateTime.now',
      'setState',
      'await ',
      'Future<',
      'cascadeRecommandation',
      'descenteGradient',
      'SimulationService',
      'IaPoidsAdaptatifs',
    ]) {
      expect(code.contains(interdit), isFalse,
          reason: 'PC-11 est un module PUR : « $interdit » est interdit.');
    }
    // Aucun seuil n'est AFFECTÉ ici (uniquement listé par son nom).
    expect(RegExp(r'seuil\w*\s*=').hasMatch(code), isFalse,
        reason: 'Aucune valeur de seuil ne doit être écrite par PC-11.');
  });

  test('PC11-B2 le panneau ne modifie ni seuil ni multiplicateur', () {
    final String code =
        _codeDe('lib/widgets/ia/panneau_inference_pc11.dart');
    expect(code.contains('SimulationParams('), isFalse,
        reason: 'Aucun multiplicateur ne doit être construit.');
    expect(code.contains('.multiplicateurs'), isFalse);
    expect(code.contains('SimulationService'), isFalse,
        reason: 'Le panneau n\'entre pas dans le moteur de simulation.');
    expect(code.contains('IaMemoryService'), isFalse,
        reason: 'Indépendance vis-à-vis de l\'apprentissage de production.');
  });

  // ── C. Les protections déclarées sont PRÉSENTES et inchangées ────────────
  test('PC11-C scénarios historiques et neutralité préservés', () {
    expect(kMultiplicateurNeutrePc11, 1.00);
    expect(kScenariosHistoriquesPc11, <double>[1.40, 1.30, 0.00]);
    expect(kSeptSeuilsProduction.length, 7);
    expect(kSeptSeuilsProduction.first, 'seuilSimpleGagnant');
    expect(kSeptSeuilsProduction.last, 'seuilQuinte');
  });

  // ── D. Déterminisme : deux exécutions, un seul intervalle ────────────────
  test('PC11-D le bootstrap est DÉTERMINISTE (graine fixe)', () {
    final List<double> obs = <double>[
      for (int i = 0; i < 40; i++) (i % 4).toDouble(),
    ];
    final IntervalleConfiance a = intervalleConfianceMoyenne(observations: obs);
    final IntervalleConfiance b = intervalleConfianceMoyenne(observations: obs);
    expect(a.estDisponible, isTrue);
    expect(a.borneBasse, b.borneBasse);
    expect(a.borneHaute, b.borneHaute);
    expect(a.graine, kGraineBootstrapPc11);
  });

  test('PC11-D2 sous l\'effectif minimal, on REFUSE au lieu d\'inventer', () {
    final IntervalleConfiance ic = intervalleConfianceMoyenne(
        observations: <double>[1, 2, 3]);
    expect(ic.estDisponible, isFalse);
    expect(ic.motifIndisponibilite, kMotifEffectifInsuffisant);
    expect(ic.effectif, 3);
    expect(ic.borneBasse, isNull);
  });

  // ── E. Appariement : séries de longueurs différentes REFUSÉES ────────────
  test('PC11-E comparer des séries non appariables est refusé', () {
    final ComparaisonAppariee c = comparerApparie(
      a: List<double>.filled(35, 2.0),
      b: List<double>.filled(34, 2.0),
    );
    expect(c.estDisponible, isFalse);
    expect(c.motifIndisponibilite, kMotifSeriesNonAppariables);
    expect(c.ecartMoyen, isNull);
  });

  test('PC11-E2 un écart nul n\'est PAS déclaré établi', () {
    final ComparaisonAppariee c = comparerApparie(
      a: List<double>.filled(60, 2.0),
      b: List<double>.filled(60, 2.0),
    );
    expect(c.estDisponible, isTrue);
    expect(c.ecartMoyen, 0.0);
    expect(c.ecartEtabli, isFalse,
        reason: 'Un intervalle contenant zéro ne prouve aucune supériorité.');
    expect(c.nbEgalites, 60);
  });

  // ── F. Bonferroni : l'UNITÉ de la correction ─────────────────────────────
  //
  //  ⚠️ DÉFAUT DE PRODUCTION RÉEL, CORRIGÉ LE 14/12/2026 — PAS UN TEST AJUSTÉ.
  //
  //  L'ancienne fonction s'appelait `niveauCorrigeBonferroni` et rendait
  //  `max(α / m, 0,50)`. Comme `α / m ≤ 0,05 < 0,50` pour toute entrée
  //  plausible, le plancher mordait TOUJOURS : elle rendait 0,50 quelle que
  //  soit la valeur — soit un α de 50 %, c'est-à-dire aucune correction.
  //
  //  L'attendu correct n'est pas 0,50 pour α = 0,05 et m = 3 : c'est
  //  0,0166667. Ce test le vérifie par trois chemins indépendants.
  test('PC11-F Bonferroni corrige α, et α/3 vaut bien 0,0166667', () {
    final CorrectionBonferroni c = corrigerBonferroni(nbComparaisons: 3);
    expect(c.alphaNominal, 0.05);
    expect(c.alphaCorrige, closeTo(0.05 / 3, 1e-12));
    expect(c.alphaCorrige, closeTo(0.0166667, 1e-6),
        reason: 'α corrigé = α / m. Rendre 0,50 serait un α de 50 %.');
    expect(c.alphaCorrigeExact, closeTo(0.0166667, 1e-6));
    expect(c.plancherApplique, isFalse);
    expect(c.estComplete, isTrue);
  });

  test('PC11-F2 α et niveau de confiance ne sont PAS la même grandeur', () {
    final CorrectionBonferroni c = corrigerBonferroni(nbComparaisons: 3);
    // α DIMINUE avec la correction…
    expect(c.alphaCorrige < c.alphaNominal, isTrue);
    // …et le niveau de confiance AUGMENTE.
    expect(c.niveauConfianceCorrige, closeTo(1.0 - 0.05 / 3, 1e-12));
    expect(c.niveauConfianceCorrige, greaterThan(0.95));
    expect(c.niveauConfianceCorrige, closeTo(0.9833333, 1e-6));
  });

  test('PC11-F3 le plancher porte sur α, et se DÉCLARE quand il mord', () {
    // m = 171 (19 réglages) ⇒ α exact = 0,000292, sous le plancher 0,001.
    final CorrectionBonferroni c = corrigerBonferroni(nbComparaisons: 171);
    expect(c.alphaCorrigeExact, lessThan(kSeuilSignificativiteMinimalPc11));
    expect(c.alphaCorrige, kSeuilSignificativiteMinimalPc11);
    expect(c.plancherApplique, isTrue);
    expect(c.estComplete, isFalse,
        reason: 'Une correction partielle ne doit pas passer pour complète.');
    expect(c.motifIncompletude, kMotifCorrectionIncomplete);
  });

  test('PC11-F4 aucune comparaison ⇒ aucune correction inventée', () {
    expect(nbComparaisonsPaireADeux(3), 3);
    expect(nbComparaisonsPaireADeux(1), 0);
    expect(nbComparaisonsPaireADeux(19), 171);
    final CorrectionBonferroni c = corrigerBonferroni(nbComparaisons: 0);
    expect(c.alphaCorrige, c.alphaNominal);
    expect(c.plancherApplique, isFalse);
  });

  // ── G. Le panneau n'affiche AUCUN chiffre sans cohorte ───────────────────
  test('PC11-G aucune valeur inventée sur cohorte indisponible', () {
    // ⚠️ On lit le CONTENU RÉEL du fichier, sans retirer les commentaires :
    //    les messages de réserve sont dans des chaînes Dart, où l'apostrophe
    //    est échappée (`n\'est`). Comparer la chaîne après `_codeDe` la
    //    retirerait de toute façon ; ici on teste la PRÉSENCE du message
    //    d'indisponibilité, pas son échappement.
    final String brut =
        File('lib/widgets/ia/panneau_inference_pc11.dart').readAsStringSync();
    expect(brut.contains('estDisponible'), isTrue);
    expect(brut.replaceAll(r"\'", "'").contains("Aucun intervalle n'est inventé"),
        isTrue,
        reason: 'L\'indisponibilité doit être DITE, pas laissée vide.');
    expect(brut.contains('ne permet pas de conclure'), isTrue,
        reason: 'Un écart non établi ne doit jamais être lu comme une égalité.');
  });
}
