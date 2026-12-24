// ═══════════════════════════════════════════════════════════════════════════
//  MANDAT 24/12 — CONSTAT A13 :
//  VALEURS NON FINIES DANS LES CALCULS STATISTIQUES (BOOTSTRAP, INFÉRENCE)
// ═══════════════════════════════════════════════════════════════════════════
//
//  Constat initial : « certaines protections contre les valeurs non finies
//  ou les données statistiques invalides peuvent être insuffisantes ».
//
//  Ce témoin MESURE, sur le moteur de production (outils_statistiques_pc11),
//  ce qui se produit pour : NaN, infinis, échantillon vide, effectif
//  insuffisant, variance nulle, dénominateur nul, séries non appariables.
//
//  Règle appliquée : une valeur NON MESURABLE ne doit jamais être transformée
//  en résultat numérique apparemment valide.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/laboratoire/outils_statistiques_pc11.dart';

List<double> _sain(int n) => <double>[for (int i = 0; i < n; i++) i * 1.0];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ═════════════════════════════════════════════════════════════════════════
  //  T1 — ÉCHANTILLON VIDE : indisponible, jamais une moyenne à 0.
  // ═════════════════════════════════════════════════════════════════════════
  test('A13-T1 — échantillon vide : INDISPONIBLE (aucune moyenne inventée)',
      () {
    final IntervalleConfiance i =
        intervalleConfianceMoyenne(observations: const <double>[]);
    // ignore: avoid_print
    print('[A13-T1] disponible=${i.estDisponible} motif=${i.motifIndisponibilite}');

    expect(i.estDisponible, isFalse);
    expect(i.motifIndisponibilite, kMotifAucuneObservation);
    expect(i.moyenne, isNull);
    expect(i.borneBasse, isNull);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  T2 — EFFECTIF INSUFFISANT : indisponible (borne de prudence publiée).
  // ═════════════════════════════════════════════════════════════════════════
  test('A13-T2 — effectif insuffisant (< ${kEffectifMinimalPc11}) : '
      'INDISPONIBLE', () {
    final IntervalleConfiance i =
        intervalleConfianceMoyenne(observations: _sain(5));
    // ignore: avoid_print
    print('[A13-T2] motif=${i.motifIndisponibilite} effectif=${i.effectif}');

    expect(i.estDisponible, isFalse);
    expect(i.motifIndisponibilite, kMotifEffectifInsuffisant);
    expect(i.effectif, 5);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  T3 — NIVEAU HORS BORNES : refusé.
  // ═════════════════════════════════════════════════════════════════════════
  test('A13-T3 — niveau hors ]0,1[ : refusé (aucun intervalle fabriqué)', () {
    final IntervalleConfiance i0 =
        intervalleConfianceMoyenne(observations: _sain(40), niveau: 0.0);
    final IntervalleConfiance i1 =
        intervalleConfianceMoyenne(observations: _sain(40), niveau: 1.0);
    // ignore: avoid_print
    print('[A13-T3] motifs=${i0.motifIndisponibilite} / '
        '${i1.motifIndisponibilite}');

    expect(i0.estDisponible, isFalse);
    expect(i1.estDisponible, isFalse);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  T4 — OBSERVATION NaN : le point discriminant.
  //  Une observation NaN rend la moyenne NaN. Un intervalle « disponible »
  //  porteur de NaN serait un résultat APPAREMENT valide produit par une
  //  donnée invalide ⇒ défaut A13.
  // ═════════════════════════════════════════════════════════════════════════
  test('A13-T4 — une observation NaN ne doit pas produire un intervalle '
      'DISponible', () {
    final List<double> avecNaN = _sain(40);
    avecNaN[7] = double.nan;

    final IntervalleConfiance i =
        intervalleConfianceMoyenne(observations: avecNaN);
    // ignore: avoid_print
    print('[A13-T4] disponible=${i.estDisponible} '
        'moyenne=${i.moyenne} bas=${i.borneBasse} haut=${i.borneHaute} '
        'motif=${i.motifIndisponibilite}');

    // État mesuré attendu : soit l'intervalle est déclaré indisponible, soit
    // il est disponible mais AUCUNE de ses grandeurs n'est non finie.
    final bool publieDesNonFinis = i.estDisponible &&
        ((i.moyenne != null && !i.moyenne!.isFinite) ||
            (i.borneBasse != null && !i.borneBasse!.isFinite) ||
            (i.borneHaute != null && !i.borneHaute!.isFinite));

    expect(publieDesNonFinis, isFalse,
        reason: 'A13 : aucune grandeur NaN/infinie ne doit être publiée comme '
            'un intervalle valide');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  T5 — OBSERVATION INFINIE : même exigence.
  // ═════════════════════════════════════════════════════════════════════════
  test('A13-T5 — une observation infinie ne doit pas produire un intervalle '
      'DISponible porteur d\'infini', () {
    final List<double> avecInf = _sain(40);
    avecInf[3] = double.infinity;

    final IntervalleConfiance i =
        intervalleConfianceMoyenne(observations: avecInf);
    // ignore: avoid_print
    print('[A13-T5] disponible=${i.estDisponible} moyenne=${i.moyenne} '
        'bas=${i.borneBasse} motif=${i.motifIndisponibilite}');

    final bool publieDesNonFinis = i.estDisponible &&
        ((i.moyenne != null && !i.moyenne!.isFinite) ||
            (i.borneBasse != null && !i.borneBasse!.isFinite) ||
            (i.borneHaute != null && !i.borneHaute!.isFinite));

    expect(publieDesNonFinis, isFalse,
        reason: 'A13 : un infini ne doit pas être publié comme borne valide');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  T6 — DÉNOMINATEUR NUL du rapport de sommes : le rapport N'EXISTE PAS.
  // ═════════════════════════════════════════════════════════════════════════
  test('A13-T6 — rapport de sommes à dénominateur nul : refusé '
      '(un rapport inexistant n\'est pas zéro)', () {
    final IntervalleConfiance i = intervalleConfianceRapportDeSommes(
      numerateurs: List<double>.filled(40, 3.0),
      denominateurs: List<double>.filled(40, 0.0),
    );
    // ignore: avoid_print
    print('[A13-T6] disponible=${i.estDisponible} '
        'motif=${i.motifIndisponibilite}');

    expect(i.estDisponible, isFalse);
    expect(i.motifIndisponibilite, kMotifDenominateurNul);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  T7 — SÉRIES NON APPARIABLES : refusées (l'appariement est exigé).
  // ═════════════════════════════════════════════════════════════════════════
  test('A13-T7 — séries de longueurs différentes : refusées '
      '(appariement exigé)', () {
    final ComparaisonAppariee c = comparerApparie(
      a: _sain(40),
      b: _sain(39),
    );
    // ignore: avoid_print
    print('[A13-T7] disponible=${c.estDisponible} '
        'motif=${c.motifIndisponibilite}');

    expect(c.estDisponible, isFalse);
    expect(c.motifIndisponibilite, kMotifSeriesNonAppariables);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  T8 — VARIANCE NULLE (observations identiques) : l'intervalle reste
  //  calculable et ses bornes sont finies et égales à la moyenne.
  // ═════════════════════════════════════════════════════════════════════════
  test('A13-T8 — variance nulle : bornes finies, égales à la moyenne', () {
    final IntervalleConfiance i =
        intervalleConfianceMoyenne(observations: List<double>.filled(40, 5.0));
    // ignore: avoid_print
    print('[A13-T8] disponible=${i.estDisponible} moyenne=${i.moyenne} '
        'bas=${i.borneBasse} haut=${i.borneHaute}');

    expect(i.estDisponible, isTrue);
    expect(i.moyenne, 5.0);
    expect(i.borneBasse, 5.0);
    expect(i.borneHaute, 5.0);
    expect(i.borneBasse!.isFinite, isTrue);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  T9 — GRAINE FIXE : le bootstrap est déterministe.
  // ═════════════════════════════════════════════════════════════════════════
  test('A13-T9 — graine fixe : deux exécutions rendent le même intervalle',
      () {
    final IntervalleConfiance a =
        intervalleConfianceMoyenne(observations: _sain(40));
    final IntervalleConfiance b =
        intervalleConfianceMoyenne(observations: _sain(40));

    expect(a.borneBasse, b.borneBasse);
    expect(a.borneHaute, b.borneHaute);
    expect(a.graine, kGraineBootstrapPc11);
  });
}
