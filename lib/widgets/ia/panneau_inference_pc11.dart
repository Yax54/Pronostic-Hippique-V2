// ═══════════════════════════════════════════════════════════════════════════
//  PC-11 — PANNEAU D'INFÉRENCE DU LABORATOIRE IA
//
//  ★ RACCORDEMENT EFFECTIF : avant lui, le Laboratoire comparait deux
//    réglages sans dire si l'écart dépassait le hasard. `grep` sur
//    « intervalle | bootstrap | surapprentissage | IC 95 » rendait 0 dans
//    `simulation_service.dart` et `simulation_models.dart`.
//
//  CE QUE CE PANNEAU PUBLIE, ET DANS QUEL ORDRE
//    ① l'intervalle de confiance de la performance, par bootstrap à graine
//      FIXE (deux exécutions rendent le même résultat) ;
//    ② la comparaison appariée entre deux modes — la SEULE forme qui
//      réponde à « A est-il meilleur que B » sans confondre l'effet du
//      réglage avec l'effet du corpus ;
//    ③ le contrôle de surapprentissage, sélection contre période indépendante ;
//    ④ le niveau corrigé (Bonferroni) quand plusieurs comparaisons sont faites.
//
//  ⚠️ CE PANNEAU NE MODIFIE RIEN : ni multiplicateur (1,00 reste neutre), ni
//     seuil, ni poids, ni apprentissage. Il mesure, il ne décide pas.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter/material.dart';

import '../../data/connaissances/_adapters/depot_sqlite.dart' show DepotSqlite;
import '../../data/connaissances/_adapters/pont_elo.dart' show PontElo;
import '../../services/laboratoire/agenceur_cohorte_pc19.dart';
import '../../services/laboratoire/matrice_trois_modes_quatre_references.dart';
import '../../services/laboratoire/outils_statistiques_pc11.dart';
import '../../services/statistiques_comparatives.dart'
    show ReferenceTemporelle;

class PanneauInferencePc11 extends StatefulWidget {
  const PanneauInferencePc11({super.key, this.limite = 200});

  final int limite;

  @override
  State<PanneauInferencePc11> createState() => _PanneauInferencePc11State();
}

class _PanneauInferencePc11State extends State<PanneauInferencePc11> {
  static const Color _card = Color(0xFF111F30);
  static const Color _or = Color(0xFFFFD700);
  static const Color _gris = Colors.white54;

  bool _lance = false;
  bool _chargement = false;
  CohorteTroisModes? _cohorte;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _charger());
  }

  Future<void> _charger() async {
    if (_lance) return;
    _lance = true;
    final DepotSqlite? depot = PontElo.instance.depotPourSauvegarde;
    if (depot == null) {
      if (!mounted) return;
      setState(() => _cohorte = const CohorteTroisModes.indisponible(
          kMotifAgenceurDepotIndisponible));
      return;
    }
    setState(() => _chargement = true);
    final CohorteTroisModes c =
        await lireCohorteTroisModes(depot: depot, limite: widget.limite);
    if (!mounted) return;
    setState(() {
      _chargement = false;
      _cohorte = c;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _or.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Text('📐 Inférence statistique (PC-11)',
              style: TextStyle(
                  color: _or, fontSize: 14, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          const Text(
            'Intervalles de confiance, comparaisons appariées, contrôle de '
            'surapprentissage. Aucun seuil, aucun multiplicateur, aucun '
            'poids n\'est modifié.',
            style: TextStyle(color: _gris, fontSize: 11),
          ),
          const SizedBox(height: 10),
          if (_chargement)
            const Row(children: <Widget>[
              SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2)),
              SizedBox(width: 10),
              Text('Mesure en cours…',
                  style: TextStyle(color: _gris, fontSize: 12)),
            ])
          else if (_cohorte == null)
            const Text('En attente de la cohorte.',
                style: TextStyle(color: _gris, fontSize: 12))
          else
            _corps(_cohorte!),
        ],
      ),
    );
  }

  Widget _corps(CohorteTroisModes c) {
    if (!c.estDisponible || c.estVide) {
      return Text(
        'Indisponible (${c.motifIndisponibilite ?? "cohorte vide"}). '
        'Aucun intervalle n\'est inventé.',
        style: const TextStyle(color: Colors.orangeAccent, fontSize: 12),
      );
    }

    // ── ① Performance par mode : payés du TOP 3, une valeur PAR COURSE ─────
    //
    //   ⚠️ L'unité est la COURSE, pas le partant : ce sont les courses qui
    //      sont indépendantes entre elles. Prendre les partants comme unités
    //      surestimerait la précision (pseudo-réplication).
    final Map<ModePronostic, List<double>> parMode =
        <ModePronostic, List<double>>{};
    for (final ModePronostic mode in ModePronostic.values) {
      final List<double> vals = <double>[];
      for (final CourseMatrice cc in c.courses) {
        final CaseMatrice? cs =
            cc.matrice.caseDe(mode, ReferenceTemporelle.iaInitialeT0);
        final int? p = cs?.payesDansTop3;
        if (p == null) continue;
        vals.add(p.toDouble());
      }
      parMode[mode] = vals;
    }

    final List<double> iaSeule = parMode[ModePronostic.iaInitiale]!;

    final IntervalleConfiance icIa =
        intervalleConfianceMoyenne(observations: iaSeule);

    // ── ② Comparaison appariée IA seule vs IA+PMU, MÊMES courses ───────────
    //
    //   ⚠️ On n'apparie QUE les courses où les DEUX modes sont évalués :
    //      comparer des listes de longueurs différentes mesurerait l'effet
    //      du corpus, pas l'effet du PMU.
    final List<double> a = <double>[];
    final List<double> b = <double>[];
    for (final CourseMatrice cc in c.courses) {
      final CaseMatrice? c1 =
          cc.matrice.caseDe(ModePronostic.iaInitiale, ReferenceTemporelle.iaInitialeT0);
      final CaseMatrice? c2 =
          cc.matrice.caseDe(ModePronostic.iaPmu, ReferenceTemporelle.iaPmuT10);
      final int? p1 = c1?.payesDansTop3;
      final int? p2 = c2?.payesDansTop3;
      if (p1 == null || p2 == null) continue;
      a.add(p1.toDouble());
      b.add(p2.toDouble());
    }
    final ComparaisonAppariee comparaison = comparerApparie(a: a, b: b);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _titre('① Intervalle de confiance — IA seule, IA T₀'),
        _ligne('Courses mesurées', '${icIa.effectif}'),
        if (icIa.estDisponible) ...<Widget>[
          _ligne('Moyenne des payés du TOP 3',
              '${icIa.moyenne!.toStringAsFixed(3)} / 3'),
          _ligne(
              'IC ${(icIa.niveau * 100).toStringAsFixed(0)} %',
              '[${icIa.borneBasse!.toStringAsFixed(3)} ; '
                  '${icIa.borneHaute!.toStringAsFixed(3)}]'),
          _ligne('Largeur de l\'intervalle', icIa.largeur!.toStringAsFixed(3)),
          const SizedBox(height: 4),
          Text('Graine fixe : ${icIa.graine} — deux exécutions rendent '
              'le même intervalle.',
              style: const TextStyle(color: _gris, fontSize: 10.5)),
        ] else
          Text(
            'Non calculable : ${_motif(icIa.motifIndisponibilite!)} '
            '(effectif ${icIa.effectif}, minimum $kEffectifMinimalPc11).',
            style: const TextStyle(color: Colors.orangeAccent, fontSize: 11),
          ),
        const SizedBox(height: 12),
        _titre('② Comparaison appariée — IA seule contre IA + PMU'),
        if (comparaison.estDisponible) ...<Widget>[
          _ligne('Paires comparables', '${comparaison.nbPaires}'),
          _ligne('Écart moyen (IA+PMU − IA)',
              comparaison.ecartMoyen!.toStringAsFixed(3)),
          if (comparaison.intervalleEcart != null &&
              comparaison.intervalleEcart!.estDisponible)
            _ligne(
                'IC ${(comparaison.intervalleEcart!.niveau * 100).toStringAsFixed(1)} % de l\'écart',
                '[${comparaison.intervalleEcart!.borneBasse!.toStringAsFixed(3)} ; '
                    '${comparaison.intervalleEcart!.borneHaute!.toStringAsFixed(3)}]'),
          _ligne('IA meilleure / IA+PMU meilleure / égalités',
              '${comparaison.nbFoisBMeilleur} / '
                  '${comparaison.nbFoisAMeilleur} / ${comparaison.nbEgalites}'),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: comparaison.ecartEtabli
                  ? const Color(0xFF1B3A2B)
                  : Colors.white.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              comparaison.ecartEtabli
                  ? 'Écart ÉTABLI : l\'intervalle exclut zéro.'
                  : 'Écart NON établi : l\'intervalle contient zéro. '
                      'Cela ne prouve PAS l\'égalité — cela dit que ce corpus '
                      'ne permet pas de conclure.',
              style: TextStyle(
                color: comparaison.ecartEtabli
                    ? const Color(0xFF4CAF7D)
                    : Colors.orangeAccent,
                fontSize: 11,
              ),
            ),
          ),
        ] else
          Text(
            'Non calculable : ${_motif(comparaison.motifIndisponibilite!)}.',
            style: const TextStyle(color: Colors.orangeAccent, fontSize: 11),
          ),
        const SizedBox(height: 12),
        _titre('③ Contrôle de surapprentissage'),
        const Text(
          'Nécessite une période de SÉLECTION et une période INDÉPENDANTE '
          'distinctes. Sans découpage déclaré, aucun contrôle n\'est affiché '
          'plutôt qu\'un contrôle sur les mêmes données.',
          style: TextStyle(color: Colors.orangeAccent, fontSize: 11),
        ),
        const SizedBox(height: 12),
        _titre('④ Comparaisons multiples'),
        // ⚠️ DEUX grandeurs distinctes, et le libellé le dit :
        //    α (seuil de significativité) DIMINUE avec la correction,
        //    1 − α (niveau de confiance) AUGMENTE. Les confondre était le
        //    défaut corrigé le 14/12/2026 : l'ancienne fonction rendait
        //    0,50 pour toute entrée, donc aucune correction.
        _ligne('α nominal (seuil)', '0,0500'),
        _ligne('Comparaisons pour 3 réglages',
            '${nbComparaisonsPaireADeux(3)}'),
        _ligne('α corrigé (Bonferroni)',
            _bonf(3).alphaCorrige.toStringAsFixed(5)),
        _ligne('Niveau de confiance correspondant',
            '${(_bonf(3).niveauConfianceCorrige * 100).toStringAsFixed(2)} %'),
        if (!_bonf(3).estComplete)
          _ligne('Réserve', 'plancher : correction INCOMPLÈTE'),
        const SizedBox(height: 4),
        const Text(
          'α diminue avec la correction, le niveau de confiance augmente : ce '
          'ne sont pas les mêmes grandeurs. Sans correction, comparer '
          'plusieurs réglages finit toujours par produire un « gagnant » qui '
          'n\'est que du bruit.',
          style: TextStyle(color: _gris, fontSize: 10.5),
        ),
        const SizedBox(height: 12),
        Divider(color: Colors.white12),
        const Text(
          'Multiplicateur neutre : 1,00 — scénarios historiques préservés : '
          '1,40 / 1,30 / 0,00. Aucun n\'est écrit dans l\'apprentissage.',
          style: TextStyle(color: _gris, fontSize: 10.5),
        ),
      ],
    );
  }

  /// Correction de Bonferroni pour [nbReglages] réglages comparés deux à deux.
  CorrectionBonferroni _bonf(int nbReglages) =>
      corrigerBonferroni(nbComparaisons: nbComparaisonsPaireADeux(nbReglages));

  Widget _titre(String t) => Padding(        padding: const EdgeInsets.only(bottom: 4),
        child: Text(t,
            style: const TextStyle(
                color: _or, fontSize: 12, fontWeight: FontWeight.w600)),
      );

  Widget _ligne(String label, String valeur) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: <Widget>[
            Expanded(
                child: Text(label,
                    style: const TextStyle(color: _gris, fontSize: 11.5))),
            Text(valeur,
                style: const TextStyle(color: Colors.white, fontSize: 11.5)),
          ],
        ),
      );

  static String _motif(String m) {
    switch (m) {
      case kMotifEffectifInsuffisant:
        return 'effectif insuffisant';
      case kMotifSeriesNonAppariables:
        return 'séries non appariables';
      case kMotifAucuneObservation:
        return 'aucune observation';
      default:
        return m;
    }
  }
}
