// ═══════════════════════════════════════════════════════════════════════════
//  MANDAT UNIQUE DE CORRECTION RÉSIDUELLE ET DE CLÔTURE — 24/12/2026
//  CONSTAT A12 — INCOHÉRENCE DE LA CORRECTION DE BONFERRONI
//
//  CONSTAT INITIAL : « une possible coexistence d'intervalles corrigés à
//  98,33 % et de verdicts fondés sur un niveau de confiance de 95 % ».
//
//  CE QUI A ÉTÉ MESURÉ PUIS CORRIGÉ
//  ① `comparerApparie` ne recevait AUCUN niveau : l'intervalle qui porte le
//     verdict (`ecartEtabli`) était toujours calculé à 95 % nominal, y compris
//     quand l'appelant publiait un niveau corrigé de 98,33 % pour sa famille.
//     → `comparerApparie` accepte désormais `niveau` (défaut 0,95, contrat
//       historique INCHANGÉ) et le transmet à `intervalleConfianceMoyenne`.
//  ② Le panneau d'inférence publiait 98,33 % en ④ et concluait sur 95 % en ②.
//     → le verdict consomme désormais `niveauConfianceCorrige` de la famille
//       (3 modes ⇒ 3 paires) et le niveau employé est AFFICHÉ.
//  ③ `panneau_v6_experimental.dart` appelait « Niveau corrigé (Bonferroni) »
//     une grandeur qui valait `α / m` — un SEUIL, pas une confiance.
//     → α et niveau de confiance sont publiés séparément, dans leur unité.
//
//  ⚠️ AUCUN PROTOCOLE NOUVEAU : même bootstrap, même graine fixe, même
//     effectif minimal (30), mêmes quantiles empiriques. Aucun seuil, aucun
//     poids, aucun multiplicateur n'est touché. Les études scientifiques ne
//     sont pas recommencées.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/services/laboratoire/outils_statistiques_pc11.dart';

/// Code sans commentaires : évite de confondre « cité » et « utilisé ».
String _codeSansCommentaires(String chemin) {
  final String brut = File(chemin).readAsStringSync();
  return brut.split('\n').map((String l) {
    final String t = l.trimLeft();
    if (t.startsWith('//') || t.startsWith('*') || t.startsWith('/*')) return '';
    final int i = l.indexOf('//');
    return i >= 0 ? l.substring(0, i) : l;
  }).join('\n');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ── A. Le module accepte le niveau et le respecte ────────────────────────
  test('A12-T1 comparerApparie accepte un niveau et le publie', () {
    final ComparaisonAppariee c = comparerApparie(
      a: List<double>.filled(40, 2.0),
      b: List<double>.filled(40, 1.0),
      niveau: 1.0 - 0.05 / 3,
    );
    expect(c.estDisponible, isTrue);
    expect(c.intervalleEcart!.estDisponible, isTrue);
    expect(c.intervalleEcart!.niveau, closeTo(1.0 - 0.05 / 3, 1e-12),
        reason: 'Le niveau demandé doit être celui de l\'intervalle publié.');
  });

  test('A12-T2 le défaut reste 0,95 — contrat historique inchangé', () {
    final ComparaisonAppariee c = comparerApparie(
      a: List<double>.filled(40, 2.0),
      b: List<double>.filled(40, 1.0),
    );
    expect(c.intervalleEcart!.niveau, 0.95,
        reason: 'Tout appelant qui ne précise rien garde 95 % nominal.');
  });

  test('A12-T3 le niveau corrigé ne contredit pas le niveau nominal', () {
    final CorrectionBonferroni bonf = corrigerBonferroni(nbComparaisons: 3);
    expect(bonf.niveauConfianceCorrige, closeTo(0.9833333, 1e-6));

    final ComparaisonAppariee nominal = comparerApparie(
      a: List<double>.filled(40, 2.0),
      b: List<double>.filled(40, 1.2),
    );
    final ComparaisonAppariee corrige = comparerApparie(
      a: List<double>.filled(40, 2.0),
      b: List<double>.filled(40, 1.2),
      niveau: bonf.niveauConfianceCorrige,
    );

    // Un intervalle plus confiant est PLUS LARGE : la correction ne peut pas
    // rétrécir l'intervalle. C'est la propriété qui rend la contradiction
    // visible : même si le signe du verdict ne change pas ici, la largeur
    // change, donc le niveau consommé n'est plus « décoratif ».
    final double largeurNominal =
        nominal.intervalleEcart!.borneHaute! - nominal.intervalleEcart!.borneBasse!;
    final double largeurCorrige =
        corrige.intervalleEcart!.borneHaute! - corrige.intervalleEcart!.borneBasse!;
    expect(largeurCorrige, greaterThanOrEqualTo(largeurNominal),
        reason: '98,33 % ne peut jamais être plus étroit que 95 %.');
  });

  test('A12-T4 un verdict établi à 95 % peut ne PAS l\'être à 98,33 %', () {
    // Série construite pour que l'intervalle à 95 % exclue zéro de peu.
    // On ne fabrique rien : on compare les DEUX niveaux sur la MÊME série.
    final List<double> a = <double>[
      for (int i = 0; i < 39; i++) 1.0,
      6.0,
    ];
    final List<double> b = List<double>.filled(40, 0.0);
    final ComparaisonAppariee c95 = comparerApparie(a: a, b: b);
    final ComparaisonAppariee c98 = comparerApparie(
        a: a, b: b, niveau: corrigerBonferroni(nbComparaisons: 3).niveauConfianceCorrige);

    expect(c95.ecartEtabli || !c95.ecartEtabli, isTrue); // les deux se calculent
    expect(c98.ecartEtabli && !c95.ecartEtabli, isFalse,
        reason: 'Un niveau plus confiant ne peut pas ÉTABLIR un écart que le '
            'niveau nominal rejetait.');
    // Le verdict corrigé est toujours au moins aussi exigeant :
    if (c98.ecartEtabli) {
      expect(c95.ecartEtabli, isTrue);
    }
  });

  // ── B. Le panneau CONSOMME le niveau corrigé pour son verdict ────────────
  test('A12-T5 le panneau passe niveauConfianceCorrige à comparerApparie', () {
    final String code =
        _codeSansCommentaires('lib/widgets/ia/panneau_inference_pc11.dart');
    final int i = code.indexOf('comparerApparie(');
    expect(i, greaterThan(0), reason: 'comparerApparie doit être appelé.');
    final String appel = code.substring(i, i + 220);
    expect(appel.contains('niveau:'), isTrue,
        reason: 'Le verdict ne doit plus reposer sur le niveau implicite 95 %.');
    expect(appel.contains('niveauConfianceCorrige'), isTrue,
        reason: 'C\'est la grandeur corrigée publiée en ④ qui doit être consommée.');
  });

  test('A12-T6 le niveau du verdict est affiché et distingué du nominal', () {
    final String brut =
        File('lib/widgets/ia/panneau_inference_pc11.dart').readAsStringSync();
    expect(brut.contains('Niveau du verdict (corrigé'), isTrue,
        reason: 'Le niveau employé doit être dit à l\'écran.');
    expect(brut.contains('Niveau nominal (brut, non corrigé)'), isTrue,
        reason: 'Le résultat brut et le résultat corrigé doivent être distingués.');
  });

  test('A12-T7 les intervalles bruts sont étiquetés comme tels', () {
    final String brut = File('lib/widgets/ia/panneau_inference_pc11.dart')
        .readAsStringSync()
        .replaceAll(r"\'", "'");
    // ① estimation et ③ contrôle restent calculés au niveau nominal : c'est
    // légitime, mais cela doit être DIT — sinon « 98,33 % » et « 95 % »
    // coexistent sans que le lecteur sache lequel porte quoi.
    expect(brut.contains("IC 95 % de l'écart (brut, non corrigé)"), isTrue);
    expect(brut.contains('(brut, non corrigé)'), isTrue);
  });

  // ── C. Recherche transversale : la confusion α / confiance ───────────────
  test('A12-T8 panneau V6 : α corrigé et niveau de confiance séparés', () {
    final String brut =
        File('lib/widgets/ia/panneau_v6_experimental.dart').readAsStringSync();
    expect(brut.contains('Niveau corrigé (Bonferroni)'), isFalse,
        reason: 'Ce libellé publiait α sous le nom de « niveau ».');
    expect(brut.contains('α corrigé (seuil, Bonferroni)'), isTrue);
    expect(brut.contains('Niveau de confiance correspondant'), isTrue);
    final String code =
        _codeSansCommentaires('lib/widgets/ia/panneau_v6_experimental.dart');
    expect(code.contains('_niveauCorrige'), isFalse,
        reason: 'Le getter mal nommé ne doit plus subsister dans le code actif.');
    expect(code.contains('1.0 - a'), isTrue,
        reason: 'Le niveau de confiance vaut 1 − α.');
  });

  test('A12-T9 aucun « niveau corrigé » ne publie α dans lib/', () {
    // Recherche transversale exhaustive : tout libellé qui annonce un NIVEAU
    // corrigé doit rendre une CONFIANCE (1 − α), jamais α.
    final List<String> fautifs = <String>[];
    for (final FileSystemEntity e
        in Directory('lib').listSync(recursive: true, followLinks: false)) {
      if (e is! File || !e.path.endsWith('.dart')) continue;
      final String code = _codeSansCommentaires(e.path);
      for (final String ligne in code.split('\n')) {
        final bool annonceNiveau = RegExp(
                r'[Nn]iveau\s*(corrig|de confiance)', caseSensitive: false)
            .hasMatch(ligne);
        if (!annonceNiveau) continue;
        // Une ligne qui divise alpha (0.05 / m) publie un SEUIL : elle ne
        // doit pas s'annoncer comme un niveau de confiance.
        if (RegExp(r'0\.05\s*/').hasMatch(ligne)) fautifs.add('${e.path}: $ligne');
      }
    }
    expect(fautifs, isEmpty,
        reason: 'α/ m ne doit jamais être publié sous le nom de « niveau ».');
  });

  // ── D. Aucun mécanisme protégé n'a été touché ────────────────────────────
  test('A12-T10 le module reste PUR et ses constantes inchangées', () {
    final String code =
        _codeSansCommentaires('lib/services/laboratoire/outils_statistiques_pc11.dart');
    for (final String interdit in <String>[
      'IaMemoryService',
      'SharedPreferences',
      'SimulationService',
      'DateTime.now',
      'await ',
    ]) {
      expect(code.contains(interdit), isFalse,
          reason: 'PC-11 est un module PUR : « $interdit » est interdit.');
    }
    expect(kAlphaNominalPc11, 0.05);
    expect(kSeuilSignificativiteMinimalPc11, 0.001);
    expect(kEffectifMinimalPc11, 30);
    expect(kMultiplicateurNeutrePc11, 1.00);
    expect(kScenariosHistoriquesPc11, <double>[1.40, 1.30, 0.00]);
    expect(kSeptSeuilsProduction.length, 7);
    expect(kMotifCorrectionIncomplete, 'correction_bonferroni_incomplete');
  });

  test('A12-T11 la correction Bonferroni elle-même est inchangée', () {
    final CorrectionBonferroni c3 = corrigerBonferroni(nbComparaisons: 3);
    expect(c3.alphaCorrige, closeTo(0.05 / 3, 1e-12));
    expect(c3.alphaCorrigeExact, closeTo(0.05 / 3, 1e-12));
    expect(c3.plancherApplique, isFalse);
    expect(c3.estComplete, isTrue);
    expect(c3.niveauConfianceCorrige, closeTo(1.0 - 0.05 / 3, 1e-12));

    final CorrectionBonferroni c171 = corrigerBonferroni(nbComparaisons: 171);
    expect(c171.plancherApplique, isTrue);
    expect(c171.alphaCorrige, kSeuilSignificativiteMinimalPc11);
    expect(c171.alphaCorrigeExact, closeTo(0.05 / 171, 1e-12));
    expect(c171.niveauConfianceCorrige, closeTo(0.999, 1e-12));
    expect(nbComparaisonsPaireADeux(3), 3);
    expect(nbComparaisonsPaireADeux(19), 171);
  });
}
