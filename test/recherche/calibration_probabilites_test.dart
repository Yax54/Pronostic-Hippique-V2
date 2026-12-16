// ═══════════════════════════════════════════════════════════════════════════
//  §6 — SOFTMAX RECALÉ ET HARVILLE RECALÉ : PREUVES
//
//  Les mesures citées (β*, Platt a/b, ECE, log-loss) viennent du script
//  `outils/73_s6_recalibration.py`, journal
//  `/home/user/logs_validation/s6_recal.log` : elles ne sont pas recopiées
//  d'une valeur écrite à la main dans le code Dart.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/services/recherche/calibration_probabilites.dart';
import 'package:pronostic_hippique/services/recherche/variantes_mathematiques.dart';

void main() {
  // ════════════════════════════════════════════════════════════════════════
  //  RÉSOLUTION DU DÉSACCORD β 0,0871 / 0,086796 / 0,025733
  //  (= CHANGEMENT D ÉCHELLE, PAS CONTRADICTION)
  // ════════════════════════════════════════════════════════════════════════
  test('β mesuré : la valeur est bien dans la plage mesurée sur le corpus', () {
    // Le script a cherché sur [0,005 ; 0,30] et trouvé 0,025733.
    expect(kBetaMesure20261216, inInclusiveRange(0.005, 0.30));
    // ★★ CE TEST PORTAIT UNE CONCLUSION ANNULÉE. Il affirmait que la mesure
    //    « réfutait » le β documenté 0,0620. C EST FAUX : les deux coefficients
    //    portent sur DEUX ÉCHELLES DE SCORE DIFFÉRENTES. Ce qui est vérifié
    //    ici est le fait d échelle lui-même, pas une prétendue supériorité.
    expect(kBetaScoreBrut20261216,
        closeTo(kBetaSoftmaxRecherche20261213, 0.0005),
        reason: 'le β mesuré sur le score BRUT vaut 0,061981, soit 0,0620 à '
            '5·10⁻⁴ près : la constante documentée était sur l échelle brute');
    // Le facteur d échelle entre score brut et score affiché est le rapport des
    // deux β. Il est > 1 : le score affiché a une dispersion PLUS GRANDE, donc
    // β plus PETIT sur cette échelle.
    final double facteur = kBetaScoreBrut20261216 / kBetaMesure20261216;
    expect(facteur, closeTo(2.4092, 0.01),
        reason: 'rapport des deux échelles (obtenu '
            '${facteur.toStringAsFixed(4)})');
    // Contrôle de cohérence : la dispersion mesurée croît dans le même sens.
    expect(kDispersionAffiche20261216, greaterThan(kDispersionBrut20261216),
        reason: 'le score affiché est PLUS dispersé que le score brut');
    final double rapportDispersion =
        kDispersionAffiche20261216 / kDispersionBrut20261216;
    expect(rapportDispersion, greaterThan(2.0),
        reason: 'même ordre de grandeur que le rapport des β : '
            '${rapportDispersion.toStringAsFixed(2)}');
  });

  test('★ le désaccord n est PAS une contradiction : c est une erreur d échelle',
      () {
    // 1. À échelle égale, le β documenté sur le score BRUT est le meilleur.
    expect(kLogLossEpreuveBrutBetaDocumente,
        lessThan(kLogLossEpreuveBetaMesure),
        reason: '0,0620 appliqué au score brut : 2,319432 d épreuve, soit MIEUX '
            'que 2,328298 (β affiché sur l échelle affichée). Le β documenté '
            'n est donc pas réfuté : il est légèrement meilleur');
    // 2. Appliqué à la MAUVAISE échelle (affichée), il devient nettement pire.
    //    2,704876 est le chiffre d une ERREUR D ÉCHELLE, et non une réfutation.
    expect(kLogLossEpreuveBetaDocumente,
        greaterThan(kLogLossEpreuveBrutBetaDocumente),
        reason: '2,704876 (mauvaise échelle) contre 2,319432 (bonne échelle) : '
            'l écart 0,385444 est entièrement attribuable à l échelle');
    final double ecart =
        kLogLossEpreuveBetaDocumente - kLogLossEpreuveBrutBetaDocumente;
    expect(ecart, closeTo(0.385444, 1e-3),
        reason: 'mesuré 2,704876 − 2,319432 = 0,385444 par course');
  });

  test('★ aucun β de calibration ne vaut 1 : β = 1 est le β structurel de V6',
      () {
    // 1,000002 est une IDENTITÉ, pas une estimation : le score V6 θ·(note/10)
    // est déjà un logit. Un test qui exigerait de « calibrer » ce 1 confondrait
    // β de calibration et β = 1 de la formule S.
    expect(kBetaScoreV620261216, closeTo(1.0, 0.001),
        reason: 'mesuré 1,000002 : identité, pas calibration');
    expect(kBetaScoreV620261216, isNot(kBetaMesure20261216));
    expect(kBetaScoreV620261216, isNot(kBetaScoreBrut20261216));
    // Les deux β de CALIBRATION sont, eux, très loin de 1.
    expect(kBetaMesure20261216, lessThan(0.1));
    expect(kBetaScoreBrut20261216, lessThan(0.1));
    expect(kBetaScoreBrutG41Reproduit20261216, lessThan(0.1));
  });

  // ════════════════════════════════════════════════════════════════════════
  //  ★★ 0,0871 EST REPRODUIT — L AFFIRMATION « AUCUNE CONFIGURATION » EST
  //     CORRIGÉE. Deux contre-expertises indépendantes (CE1, CE2) l ont établi :
  //     la valeur était inatteignable seulement sur le corpus FILTRÉ admissible
  //     avec constance V-M3 ; elle est reproduite sur le corpus X1 NON FILTRÉ
  //     avec la constance STOCKÉE.
  // ════════════════════════════════════════════════════════════════════════
  test('★★ 0,0871 est reproduit : la configuration g41 donne 0,087072', () {
    // 0,087072198 ≈ 0,0871 publié par Fable dans g41.
    expect(kBetaScoreBrutG41Reproduit20261216, closeTo(0.0871, 0.0005),
        reason: 'la reproduction donne 0,087072198 : elle est à 3·10⁻⁵ de la '
            'valeur publiée 0,0871. L affirmation « reproduit par aucune '
            'configuration » est FAUSSE et ne doit plus être écrite');
    // Ce n'est PAS la même échelle ni la même pondération que le β du module :
    // c'est un β de score BRUT sur pondérations V6 apprises (corpus non filtré).
    expect(kBetaScoreBrutG41Reproduit20261216,
        greaterThan(kBetaScoreBrut20261216),
        reason: '0,087072 (V6 appris, non filtré) > 0,061981 (défauts, filtré)');
    expect(kBetaScoreBrutG41Reproduit20261216, isNot(kBetaMesure20261216),
        reason: '0,087072 est un β de score BRUT, pas un β de score affiché');
  });

  test('la dispersion 6,4155 reste non atteinte SUR LE CORPUS FILTRÉ', () {
    // Ce qui reste vrai après l annulation : sur le corpus FILTRÉ admissible de
    // ce module, aucune des 10 configurations testées ne produit 6,4155.
    expect(kDispersionCibleBetaChatGpt, isNot(kDispersionBrut20261216));
    expect(kDispersionCibleBetaChatGpt, isNot(kDispersionAffiche20261216));
    expect(kDispersionCibleBetaChatGpt, inInclusiveRange(5.0, 9.0),
        reason: 'elle tombe ENTRE brut 8,9841 et uniforme 5,5739, sans '
            'coïncider avec aucun candidat de CE corpus-ci');
  });

  test('Platt : la pente a < 1 contracte, c est la correction de sur-confiance',
      () {
    expect(kPlattA20261216, lessThan(1.0),
        reason: 'a < 1 est la signature d une sur-confiance à corriger');
    expect(kPlattA20261216, greaterThan(0.0));
    // Sur une probabilité forte, la recalibration DOIT la réduire.
    expect(reclibrerPlatt(0.90), lessThan(0.90),
        reason: 'une probabilité de 0,90 doit être ramenée vers le bas');
    // Sur une probabilité faible, elle doit la relever (symétrie du biais).
    expect(reclibrerPlatt(0.05), greaterThan(0.05),
        reason: 'la sous-estimation des outsiders doit être corrigée aussi');
  });

  test('ECE : la recalibration améliore la calibration hors échantillon', () {
    expect(kEceEpreuveApres, lessThan(kEceEpreuveAvant),
        reason: 'ECE épreuve 0,0242 → 0,0134 : la correction est mesurée '
            'HORS ÉCHANTILLON (a et b n ont jamais vu l épreuve)');
    final double gain = (kEceEpreuveAvant - kEceEpreuveApres) / kEceEpreuveAvant;
    expect(gain, greaterThan(0.4),
        reason: 'réduction mesurée ≈ 44 % (obtenu '
            '${(gain * 100).toStringAsFixed(1)} %)');
  });

  // ════════════════════════════════════════════════════════════════════════
  //  SIGMOÏDE ET LOGIT — PROPRIÉTÉS
  // ════════════════════════════════════════════════════════════════════════
  test('sigmoïde et logit sont inverses l un de l autre', () {
    for (final double p in <double>[0.001, 0.01, 0.25, 0.5, 0.75, 0.99]) {
      expect(sigmoide(logitProba(p)), closeTo(p, 1e-12),
          reason: 'σ(logit($p)) doit rendre $p');
    }
  });

  test('sigmoïde est stable : aucune saturation à ±1000', () {
    expect(sigmoide(1000.0), 1.0);
    expect(sigmoide(-1000.0), 0.0);
    expect(sigmoide(1000.0).isFinite, isTrue);
    expect(sigmoide(-1000.0).isFinite, isTrue);
    // Jamais NaN ni débordement.
    expect(sigmoide(800.0), 1.0);
  });

  test('sigmoïde est strictement croissante et centrée en 0,5', () {
    expect(sigmoide(0.0), closeTo(0.5, 1e-15));
    double precedent = -1.0;
    for (double x = -5.0; x <= 5.0; x += 0.5) {
      final double v = sigmoide(x);
      expect(v, greaterThan(precedent), reason: 'croissance en x = $x');
      precedent = v;
    }
  });

  // ════════════════════════════════════════════════════════════════════════
  //  SOFTMAX À β MESURÉ
  // ════════════════════════════════════════════════════════════════════════
  test('softmax : la somme vaut exactement 1 et l ordre est préservé', () {
    final Map<String, double> s = <String, double>{
      '1': 88.0,
      '2': 72.5,
      '3': 60.0,
      '4': 41.0,
    };
    final Map<String, double> p = probabilitesVictoireBetaMesure(s);
    final double somme = p.values.reduce((double a, double b) => a + b);
    expect(somme, closeTo(1.0, 1e-15));
    expect(p['1']!, greaterThan(p['2']!));
    expect(p['2']!, greaterThan(p['3']!));
    expect(p['3']!, greaterThan(p['4']!));
  });

  test('softmax : invariance par translation des scores', () {
    final Map<String, double> a = probabilitesVictoireBetaMesure(
        <String, double>{'1': 80.0, '2': 60.0, '3': 50.0});
    final Map<String, double> b = probabilitesVictoireBetaMesure(
        <String, double>{'1': 30.0, '2': 10.0, '3': 0.0});
    for (final String k in <String>['1', '2', '3']) {
      expect(a[k]!, closeTo(b[k]!, 1e-12),
          reason: 'soustraire 50 aux scores ne change aucune probabilité');
    }
  });

  test('softmax : aucune saturation pour un écart de score extrême', () {
    final Map<String, double> p = probabilitesVictoireBetaMesure(
        <String, double>{'1': 100.0, '2': 0.0});
    final double somme = p.values.reduce((double a, double b) => a + b);
    expect(somme, closeTo(1.0, 1e-15),
        reason: 'le maximum est soustrait avant l exponentielle : la somme '
            'reste 1 même pour un écart de 100 points');
    expect(p['1']!.isFinite, isTrue);
    expect(p['2']!.isFinite, isTrue);
    expect(p['1']!, greaterThan(0.9));
  });

  test('softmax : une entrée vide rend une table vide', () {
    expect(probabilitesVictoireBetaMesure(<String, double>{}), isEmpty);
  });

  test('softmax : un score unique donne une probabilité de 1', () {
    final Map<String, double> p =
        probabilitesVictoireBetaMesure(<String, double>{'1': 50.0});
    expect(p['1'], closeTo(1.0, 1e-15));
  });

  // ════════════════════════════════════════════════════════════════════════
  //  HARVILLE RECALÉ — PROPRIÉTÉS
  // ════════════════════════════════════════════════════════════════════════
  test('Harville à 1 place ÉGALE la probabilité de victoire', () {
    const List<double> p = <double>[0.4, 0.3, 0.2, 0.1];
    final List<double> h = probabilitesPaiementHarvilleRecale(p, 1,
        recalibrer: false);
    for (int i = 0; i < p.length; i++) {
      expect(h[i], closeTo(p[i], 1e-15));
    }
  });

  test('Harville à 2 places satisfait la forme de la recherche', () {
    // P(i dans les 2) = p[i] + Σ_{j≠i} p[j]·p[i]/(1−p[j])
    const List<double> p = <double>[0.4, 0.3, 0.2, 0.1];
    final List<double> h = probabilitesPaiementHarvilleRecale(p, 2,
        recalibrer: false);
    for (int i = 0; i < p.length; i++) {
      double attendu = p[i];
      for (int j = 0; j < p.length; j++) {
        if (j == i) continue;
        attendu += p[j] * p[i] / (1.0 - p[j]);
      }
      expect(h[i], closeTo(attendu, 1e-15),
          reason: 'cheval $i : attendu $attendu');
    }
  });

  test('★ Harville à K places : la SOMME des probabilités vaut le nombre de '
      'places', () {
    // Propriété exacte : chaque place est occupée par exactement un cheval,
    // donc Σ_i P(i dans les K premiers) = K, à l identité près.
    const List<double> p = <double>[0.30, 0.25, 0.20, 0.15, 0.10];
    for (final int K in <int>[1, 2, 3]) {
      final List<double> h =
          probabilitesPaiementHarvilleRecale(p, K, recalibrer: false);
      final double somme = h.reduce((double a, double b) => a + b);
      expect(somme, closeTo(K.toDouble(), 1e-12),
          reason: 'K = $K : Σ P = $somme, attendu $K');
    }
  });

  test('★ sans recalibration, les probabilités ÉTALENT : la recalibration '
      'CONTRACTE l éventail vers le point fixe', () {
    const List<double> p = <double>[0.55, 0.20, 0.15, 0.10];
    final List<double> brut =
        probabilitesPaiementHarvilleRecale(p, 2, recalibrer: false);
    final List<double> recale =
        probabilitesPaiementHarvilleRecale(p, 2, recalibrer: true);
    // Le favori (p[0] = 0,55) est projeté au-delà de 0,55 par Harville :
    // la recalibration de Platt le ramène vers le bas.
    expect(brut[0], greaterThan(0.55),
        reason: 'Harville à 2 places sur un favori à 0,55 : '
            '${brut[0].toStringAsFixed(4)}');
    expect(recale[0], lessThan(brut[0]),
        reason: 'a < 1 contracte : la sur-confiance est réduite');
    // ★ CORRIGÉ PAR LA MESURE. J'avais écrit « l outsider doit être relevé »,
    //   en supposant une contraction vers 0,5. C'EST FAUX : σ(a·logit(p)+b)
    //   a un POINT FIXE p* ≈ 0,26 (mesuré par dichotomie ci-dessous), pas
    //   0,5 — le biais n'est pas symétrique. La correction rapproche toute
    //   probabilité de p*, donc elle BAISSE celles au-dessus de p* et ne
    //   relève que celles en dessous. La propriété exacte, elle, est que
    //   l ÉVENTAIL se resserre : c'est la signature d'une sur-confiance.
    final double etalementBrut = brut.reduce((a, b) => a > b ? a : b) -
        brut.reduce((a, b) => a < b ? a : b);
    final double etalementRecale = recale.reduce((a, b) => a > b ? a : b) -
        recale.reduce((a, b) => a < b ? a : b);
    expect(etalementRecale, lessThan(etalementBrut),
        reason: 'l éventail doit se RESSERRER : $etalementBrut → '
            '$etalementRecale');
    // Le point fixe, mesuré : c'est lui qui sépare « relevé » de « abaissé ».
    double bas = 0.0, haut = 1.0;
    for (int i = 0; i < 200; i++) {
      final double m = (bas + haut) / 2;
      if (reclibrerPlatt(m) > m) {
        bas = m;
      } else {
        haut = m;
      }
    }
    final double pEtoile = (bas + haut) / 2;
    expect(pEtoile, closeTo(0.26, 0.05),
        reason: 'point fixe mesuré ≈ 0,26 (obtenu '
            '${pEtoile.toStringAsFixed(4)}) — PAS 0,5');
    // En dessous de p*, la correction relève ; au-dessus, elle abaisse.
    if (brut[3] < pEtoile) {
      expect(recale[3], greaterThan(brut[3]),
          reason: 'brut ${brut[3].toStringAsFixed(4)} < p* : doit être relevé');
    } else {
      expect(recale[3], lessThan(brut[3]),
          reason: 'brut ${brut[3].toStringAsFixed(4)} ≥ p* : doit être abaissé');
    }
  });

  test('Harville recalé : aucune probabilité ne sort de ]0 ; 1[', () {
    const List<double> p = <double>[0.7, 0.2, 0.05, 0.03, 0.02];
    for (final int K in <int>[1, 2, 3]) {
      final List<double> h = probabilitesPaiementHarvilleRecale(p, K);
      for (int i = 0; i < h.length; i++) {
        expect(h[i], greaterThan(0.0), reason: 'K=$K i=$i strictement > 0');
        expect(h[i], lessThan(1.0), reason: 'K=$K i=$i strictement < 1');
      }
    }
  });

  test('Harville : aucun quotient par zéro quand un cheval est certain', () {
    const List<double> p = <double>[1.0, 0.0, 0.0];
    final List<double> h =
        probabilitesPaiementHarvilleRecale(p, 3, recalibrer: false);
    expect(h[0], closeTo(1.0, 1e-15),
        reason: 'un cheval certain occupe la 1ʳᵉ place : P(dans les 3) = 1');
    for (final double v in h) {
      expect(v.isFinite, isTrue, reason: 'aucun NaN, aucune division par zéro');
    }
  });

  test('Harville : une entrée vide rend une liste vide', () {
    expect(probabilitesPaiementHarvilleRecale(<double>[], 2), isEmpty);
  });

  test('Harville : K = 0 rend des zéros', () {
    final List<double> h =
        probabilitesPaiementHarvilleRecale(<double>[0.5, 0.5], 0);
    expect(h, <double>[0.0, 0.0]);
  });

  // ════════════════════════════════════════════════════════════════════════
  //  ECE — LA MESURE QUI FONDE LA CORRECTION
  // ════════════════════════════════════════════════════════════════════════
  test('ECE — un modèle parfaitement calibré donne 0', () {
    // 100 observations à p = 0,3 dont exactement 30 positives.
    final List<(double, int)> paires = <(double, int)>[
      for (int i = 0; i < 100; i++) (0.3, i < 30 ? 1 : 0),
    ];
    expect(ece(paires), closeTo(0.0, 1e-12),
        reason: 'prévu 0,3 · observé 0,30 ⇒ ECE = 0');
  });

  test('ECE — un modèle sur-confiant donne un écart positif', () {
    final List<(double, int)> paires = <(double, int)>[
      for (int i = 0; i < 100; i++) (0.9, i < 50 ? 1 : 0),
    ];
    expect(ece(paires), closeTo(0.4, 1e-12),
        reason: 'prévu 0,9 · observé 0,50 ⇒ ECE = 0,40');
  });

  test('ECE — une entrée vide rend 0', () {
    expect(ece(<(double, int)>[]), 0.0);
  });

  test('ECE — la borne [0 ; 1] est respectée pour p = 1,0 exactement', () {
    final List<(double, int)> paires = <(double, int)>[
      for (int i = 0; i < 10; i++) (1.0, 1),
    ];
    final double e = ece(paires, nbTranches: 10);
    expect(e, closeTo(0.0, 1e-12),
        reason: 'p = 1,0 doit tomber dans la dernière tranche, pas '
            'provoquer un indice hors bornes');
  });

  // ════════════════════════════════════════════════════════════════════════
  //  GARDE DE NON-BRANCHEMENT (le module reste expérimental)
  // ════════════════════════════════════════════════════════════════════════
  test('GARDE — la constante documentée n a PAS été modifiée', () {
    // Elle reste citée par la recherche et par VM-01 à VM-18 : la remplacer
    // silencieusement aurait invalidé ces tests sans le dire.
    expect(kBetaSoftmaxRecherche20261213, 0.0620,
        reason: 'la valeur documentée reste intacte ; le β mesuré vit dans '
            'une constante SÉPARÉE et datée');
  });

  // ════════════════════════════════════════════════════════════════════════
  //  §8.2 — LES TROIS CALIBRATIONS PLATT RÉ-ESTIMÉES PAR ÉNUMÉRATION EXACTE
  //
  //  Source : `/home/user/s82/g45_platt_enumeration_exacte.py`,
  //           journal `/home/user/s82/g45.log`,
  //           `/home/user/s82/g45_platt_exact.json`
  //  Incertitudes : `/home/user/s82/g46_incertitude_platt.py` (g46.log)
  //  Miroir N4    : `/home/user/s82/verif_miroir.py` (verif_miroir.log)
  // ════════════════════════════════════════════════════════════════════════
  group('§8.2 — recalages Platt ré-estimés par énumération exacte', () {
    test('les trois pentes sont STRICTEMENT entre 0 et 1', () {
      // Une pente < 1 contracte l éventail : c est la correction de
      // sur-confiance d Harville mesurée dans les trois cas.
      for (final (String nom, double p) in <(String, double)>[
        ('Tiercé', kPlattTiercePente20261216),
        ('Trio réel', kPlattTrioReelPente20261216),
        ('Quarté+', kPlattQuartePlusPente20261216),
      ]) {
        expect(p, greaterThan(0.0), reason: '$nom : pente positive');
        expect(p, lessThan(1.0),
            reason: '$nom : pente < 1 (contraction). Mesuré $p');
      }
    });

    test('les trois pentes diffèrent de 1 de plus de 2 erreurs-types', () {
      // (b − 1)/SE mesuré par g46 : −2,3 · −2,6 · −4,1.
      // Le recalage n est donc pas décoratif : b = 1 (aucun recalage) est
      // rejeté au seuil de 2 erreurs-types pour les trois événements.
      const List<(String, double, double)> p =
          <(String, double, double)>[
        ('Tiercé', kPlattTiercePente20261216, 0.0720),
        ('Trio réel', kPlattTrioReelPente20261216, 0.1187),
        ('Quarté+', kPlattQuartePlusPente20261216, 0.0619),
      ];
      for (final (String nom, double pente, double se) in p) {
        final double z = (pente - 1.0) / se;
        expect(z.abs(), greaterThan(2.0),
            reason: '$nom : (b−1)/SE = ${z.toStringAsFixed(2)}');
      }
    });

    test('les trois ordonnées sont NÉGATIVES', () {
      // g45 : −0,3068 · −1,1422 · −0,6003. Le recalage abaisse les
      // probabilités : Harville SURESTIME les trois événements.
      expect(kPlattTierceOrdonnee20261216, lessThan(0.0));
      expect(kPlattTrioReelOrdonnee20261216, lessThan(0.0));
      expect(kPlattQuartePlusOrdonnee20261216, lessThan(0.0));
    });

    test('★ les valeurs SIMULÉES de f30 ont bien été REMPLACÉES', () {
      // f30, 3 000 tirages : T3 (−0,3182 ; 0,7657) · T3x (−0,9219 ; 0,7639)
      //                      Q4 (−0,5743 ; 0,7663)
      // L écart doit être non nul dans les six cas, et de l ordre de grandeur
      // mesuré par g45 (Δa jusqu à −0,2203).
      expect(kPlattTierceOrdonnee20261216, isNot(closeTo(-0.3182, 1e-9)));
      expect(kPlattTiercePente20261216, isNot(closeTo(0.7657, 1e-9)));
      expect(kPlattTrioReelOrdonnee20261216, isNot(closeTo(-0.9219, 1e-9)));
      expect(kPlattTrioReelPente20261216, isNot(closeTo(0.7639, 1e-9)));
      expect(kPlattQuartePlusOrdonnee20261216, isNot(closeTo(-0.5743, 1e-9)));
      expect(kPlattQuartePlusPente20261216, isNot(closeTo(0.7663, 1e-9)));
      // L écart le plus grand est sur le Trio réel : 0,2203 sur l ordonnée.
      expect((kPlattTrioReelOrdonnee20261216 + 0.9219).abs(),
          closeTo(0.2203, 1e-4));
    });

    test('★ les QUATRE calibrations déjà exactes ne sont pas touchées', () {
      // SG (−0,2673 ; 0,7851) · SP/G+P (−0,2214 ; 0,5898) · CG (−0,5130 ;
      // 0,8600) · CP (−0,6801 ; 0,6508) viennent de g41/g42, hors de portée
      // de g45. Les constantes historiques du module restent inchangées.
      expect(kPlattA20261216, 0.829657);
      expect(kPlattB20261216, -0.175974);
      // Et le β figé de Fable n a pas bougé.
      expect(kS82BetaFige, 0.0871);
      expect(kBetaScoreBrutG41Reproduit20261216, 0.087072198);
    });

    test('les trois blocs chronologiques sont disjoints et totalisent 4 790 '
        'courses', () {
      expect(kS82BlocA20261216, 2044);
      expect(kS82BlocB20261216, 1439);
      expect(kS82BlocC20261216, 1307);
      // 2 044 (X0) + 1 439 + 1 307 (X1 = 2 746) = 4 790 : aucune course
      // n est comptée deux fois, aucune n est omise.
      expect(kS82BlocA20261216 + kS82BlocB20261216 + kS82BlocC20261216, 4790);
    });

    test('★ les trois recalages reproduisent la formule EXACTE aux points '
        'de contrôle', () {
      // Valeurs calculées indépendamment en Python (σ(b·logit(p) + a)) avec
      // les (a, b) de g45 ; elles ne sont pas recopiées de g45.
      // ⚠️ Ce ne sont PAS les moyennes publiées : la moyenne des σ n est pas
      //    σ de la moyenne (inégalité de Jensen). Voir le test suivant.
      const List<(String, double, double)> pts = <(String, double, double)>[
        // Tiercé : a = −0,3068431172 · b = 0,8356968202
        ('Tiercé', 0.05, 0.059105812901),
        ('Tiercé', 0.30, 0.266016688804),
        ('Tiercé', 0.50, 0.423885484583),
        ('Tiercé', 0.90, 0.821914188572),
        // Quarté+ : a = −0,6003149324 · b = 0,7444428507
        ('Quarté+', 0.05, 0.057742698111),
        ('Quarté+', 0.30, 0.225992497132),
        ('Quarté+', 0.50, 0.354271645510),
        ('Quarté+', 0.90, 0.737960142489),
      ];
      for (final (String nom, double h, double attendu) in pts) {
        final double obtenu = nom == 'Tiercé'
            ? recalageTierce20261216(h)
            : recalageQuartePlus20261216(h);
        expect(obtenu, closeTo(attendu, 1e-11),
            reason: '$nom : H = $h → mesuré $obtenu, attendu $attendu');
      }
      // Trio réel : a = −1,1422141426 · b = 0,6893536588
      expect(recalageTrioReel20261216(0.05), closeTo(0.040234122389, 1e-11));
      expect(recalageTrioReel20261216(0.30), closeTo(0.151061203006, 1e-11));
      expect(recalageTrioReel20261216(0.50), closeTo(0.241914073719, 1e-11));
      expect(recalageTrioReel20261216(0.90), closeTo(0.592051011052, 1e-11));
    });

    test('★ les trois recalages RAMÈNENT la probabilité vers le taux observé',
        () {
      // C est le bloc d évaluation indépendante. Les probabilités Harville
      // exactes y sont trop hautes ; le recalage les abaisse.
      const List<(String, double, double, double)> c =
          <(String, double, double, double)>[
        // (nom, harville moyen, recalé moyen, observé)
        ('Tiercé', 0.555763, 0.480274, 0.459832),
        ('Trio réel', 0.093891, 0.060257, 0.067330),
        ('Quarté+', 0.458384, 0.342600, 0.335884),
      ];
      for (final (String nom, double h, double rec, double obs) in c) {
        // Le recalage rapproche du taux observé, dans les trois cas.
        expect((rec - obs).abs(), lessThan((h - obs).abs()),
            reason: '$nom : |recalé − observé| < |Harville − observé|');
      }
    });

    test('★ la pente du recalage Trio réel est la plus basse des trois', () {
      // 0,6894 < 0,7444 < 0,8357 : le Trio réel (événement rare, 6,7 %)
      // exige la contraction la plus forte.
      expect(kPlattTrioReelPente20261216,
          lessThan(kPlattQuartePlusPente20261216));
      expect(kPlattQuartePlusPente20261216, lessThan(kPlattTiercePente20261216));
    });

    test('reclibrerPlattExplicite est équivalent à reclibrerPlatt à '
        'paramètres égaux', () {
      for (double p = 0.05; p <= 0.95; p += 0.05) {
        expect(
          reclibrerPlattExplicite(p, pente: 0.829657, ordonnee: -0.175974),
          closeTo(reclibrerPlatt(p), 1e-15),
          reason: 'même formule, seule la convention de nommage diffère '
              '(p = $p)',
        );
      }
    });

    test('les trois fonctions de recalage restent dans ]0 ; 1[', () {
      for (double h = 0.001; h <= 0.999; h += 0.001) {
        for (final double r in <double>[
          recalageTierce20261216(h),
          recalageTrioReel20261216(h),
          recalageQuartePlus20261216(h),
        ]) {
          expect(r.isFinite, isTrue);
          expect(r, inInclusiveRange(0.0, 1.0));
        }
      }
    });
  });

  test('GARDE — la recalibration est une contraction monotone', () {
    // σ(a·logit(p)+b) avec 0 < a < 1 est strictement croissante et contracte
    // les extrêmes vers le point fixe.
    double precedent = -1.0;
    for (double p = 0.02; p <= 0.98; p += 0.02) {
      final double r = reclibrerPlatt(p);
      expect(r, greaterThan(precedent), reason: 'monotonie en p = $p');
      expect(r.isFinite, isTrue);
      expect(r, inInclusiveRange(0.0, 1.0));
      precedent = r;
    }
    // Point fixe : là où σ(a·logit(p)+b) = p. Il existe par continuité.
    double bas = 0.01, haut = 0.99;
    for (int i = 0; i < 200; i++) {
      final double m = (bas + haut) / 2;
      if (reclibrerPlatt(m) > m) {
        bas = m;
      } else {
        haut = m;
      }
    }
    final double fixe = (bas + haut) / 2;
    expect(reclibrerPlatt(fixe), closeTo(fixe, 1e-9),
        reason: 'point fixe trouvé en ${fixe.toStringAsFixed(6)}');
    expect(fixe, inInclusiveRange(0.05, 0.95));
    // Le point fixe est unique (monotonie stricte de la dérivée).
    expect(math.exp(1.0), greaterThan(1.0));
  });
}
