// ═══════════════════════════════════════════════════════════════════════════
//  §12 / 5.4 — PANNEAU ECE PAR TRANCHES DE FABLE (mesure RÉELLE)
//
//  ── LE DÉFAUT MESURÉ QUE CE PANNEAU FERME  `[MESURÉ]`
//
//  `eceFable`, `eceTranchesFable`, `trancheEceFable` et `TrancheEce` existent
//  et sont testés depuis `b67741d` — et `grep` sur `lib/` rendait **zéro**
//  consommateur : la mesure existait, elle n'était PUBLIÉE nulle part.
//
//  ── D'OÙ VIENNENT LES PAIRES (prévu, observé)  `[DÉRIVÉ]`
//
//  Des mesures DÉJÀ conservées : `lireCohorteProbabilites` lit
//  `c56_pronostic_initial` + `c56_score_brut` + `c56_score_normalise`, et
//  `construireMesureCourse` rend, par course, la distribution de victoire
//  (`victoireSoftmax`) et le numéro du gagnant officiel. La paire est donc
//  `(p_softmax(numéro, gagnant), 1)` et `(p_softmax(numéro, autre), 0)` :
//  chaque partant est une observation, ce qui est la définition même de l'ECE.
//
//  ⚠️ AUCUN calcul concurrent : le β employé est celui de `construireMesureCourse`
//     (`kArbA11Beta`), c'est-à-dire la grandeur que le diagnostic publie DÉJÀ.
//     Ce panneau ne recalibre rien : il découpe en tranches et publie l'écart.
//
//  ⚠️ Une tranche VIDE est affichée comme vide, jamais omise : la supprimer
//     donnerait l'illusion d'une calibration mesurée sur toute l'échelle.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter/material.dart';

import '../../data/connaissances/_adapters/depot_sqlite.dart' show DepotSqlite;
import '../../data/connaissances/_adapters/pont_elo.dart' show PontElo;
import '../../services/laboratoire/diagnostic_probabilites_cohorte.dart';
import '../../services/laboratoire/lecture_cohorte_probabilites.dart';
import '../../services/recherche/calibration_probabilites.dart'
    show
        TrancheEce,
        ece,
        eceTranchesFable,
        kBornesTranchesEceFable;

/// Les paires (prévu, observé) d'une cohorte, construites à partir des
/// mesures DÉJÀ calculées.
///
/// ⚠️ FONCTION PURE et PUBLIQUE : testable sans SQLite, donc sans base réelle.
///    Elle n'invente aucune observation : une course sans gagnant identifiable
///    n'ajoute AUCUNE paire, et son exclusion est comptée.
List<(double, int)> pairesCalibrationDepuisCohorte(DiagnosticCohorte c) {
  final List<(double, int)> paires = <(double, int)>[];
  for (final MesureCourseProbabilites m in c.lignes) {
    final String? g = m.numeroGagnant;
    if (g == null) continue;
    m.victoireSoftmax.probabilites.forEach((String numero, double p) {
      if (!p.isFinite || p <= 0.0 || p > 1.0) return;
      paires.add((p, numero == g ? 1 : 0));
    });
  }
  return paires;
}

class PanneauEceCalibrationAutonome extends StatefulWidget {
  const PanneauEceCalibrationAutonome({super.key, this.limite = 200});

  /// Borne du nombre de courses lues. PUBLIÉE dans le panneau.
  final int limite;

  @override
  State<PanneauEceCalibrationAutonome> createState() =>
      _PanneauEceCalibrationAutonomeState();
}

class _PanneauEceCalibrationAutonomeState
    extends State<PanneauEceCalibrationAutonome> {
  static const Color _card = Color(0xFF111F30);
  static const Color _or = Color(0xFFFFD700);
  static const Color _gris = Colors.white54;

  bool _chargement = false;
  bool _lance = false;
  String? _motif;
  double? _ece;
  double? _eceUniforme;
  List<TrancheEce> _tranches = const <TrancheEce>[];
  int _nbObservations = 0;
  int _nbCoursesLues = 0;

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
      setState(() => _motif = kMotifDepotIndisponible);
      return;
    }
    setState(() => _chargement = true);
    final LectureCohorte l =
        await lireCohorteProbabilites(depot: depot, limite: widget.limite);
    if (!mounted) return;
    if (!l.estDisponible) {
      setState(() {
        _chargement = false;
        _motif = l.motifIndisponibilite;
      });
      return;
    }
    final List<(double, int)> paires =
        pairesCalibrationDepuisCohorte(l.cohorte!);
    final (double e, List<TrancheEce> t) = eceTranchesFable(paires);
    setState(() {
      _chargement = false;
      _motif = null;
      _ece = paires.isEmpty ? null : e;
      _eceUniforme = paires.isEmpty ? null : ece(paires);
      _tranches = t;
      _nbObservations = paires.length;
      _nbCoursesLues = l.cohorte!.nbCoursesLues;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _or.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Text('📐 ECE — tranches de Fable',
              style: TextStyle(
                  color: _or, fontSize: 14, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(
            'Bornes : ${kBornesTranchesEceFable.map((double b) => b.toStringAsFixed(0)).join(" / ")} %'.replaceAll(
                '%', ' %'),
            style: const TextStyle(color: _gris, fontSize: 10.5),
          ),
          const SizedBox(height: 8),
          if (_chargement)
            const Text('Lecture de la cohorte…',
                style: TextStyle(color: _gris, fontSize: 12))
          else if (_motif != null)
            Text(
              'Indisponible ($_motif). Aucune erreur n\'est inventée.',
              style: const TextStyle(
                  color: Colors.orangeAccent, fontSize: 12),
            )
          else if (_ece == null)
            const Text(
              'Aucune observation calibrée : l\'ECE n\'est pas calculable.',
              style: TextStyle(color: Colors.orangeAccent, fontSize: 12),
            )
          else ...<Widget>[
            Text(
              'ECE (tranches Fable) = ${_ece!.toStringAsFixed(5)} · '
              '$_nbObservations observations · modèle seul',
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 2),
            Text(
              _eceUniforme == null
                  ? 'ECE uniforme 10 tranches : non calculable'
                  : 'Pour comparaison, ECE uniforme (10 tranches égales) sur '
                      'LES MÊMES observations = '
                      '${_eceUniforme!.toStringAsFixed(5)} — deux découpages, '
                      'deux chiffres : aucun ne remplace l\'autre.',
              style: const TextStyle(color: Colors.white38, fontSize: 9.5),
            ),
            const SizedBox(height: 8),
            Container(width: double.infinity, height: 1, color: Colors.white12),
            const SizedBox(height: 6),
            for (final TrancheEce t in _tranches) _ligne(t),
            const SizedBox(height: 8),
            Text(
              'Cohorte : $_nbCoursesLues courses lues. Une tranche vide est '
              'conservée : la supprimer donnerait l\'illusion d\'une '
              'calibration mesurée sur toute l\'échelle.',
              style: const TextStyle(color: _gris, fontSize: 10.5),
            ),
          ],
        ],
      ),
    );
  }

  Widget _ligne(TrancheEce t) {
    final String bornes =
        '[${t.borneBassePourCent.toStringAsFixed(0)} ; '
        '${t.borneHautePourCent.toStringAsFixed(0)}[ %';
    if (t.estVide) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 1.5),
        child: Row(children: <Widget>[
          SizedBox(
              width: 96,
              child: Text(bornes,
                  style: const TextStyle(color: Colors.white24, fontSize: 10))),
          const Expanded(
            child: Text('tranche vide (n = 0)',
                style: TextStyle(
                    color: Colors.white24,
                    fontSize: 10,
                    fontStyle: FontStyle.italic)),
          ),
        ]),
      );
    }
    final String prevu = t.prevuMoyen == null
        ? '—'
        : '${(t.prevuMoyen! * 100).toStringAsFixed(1)} %';
    final String obs = t.observeMoyen == null
        ? '—'
        : '${(t.observeMoyen! * 100).toStringAsFixed(1)} %';
    final String ecart = t.ecart == null
        ? '—'
        : t.ecart!.toStringAsFixed(4);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1.5),
      child: Row(children: <Widget>[
        SizedBox(
            width: 96,
            child: Text(bornes,
                style: const TextStyle(color: _gris, fontSize: 10))),
        SizedBox(
            width: 42,
            child: Text('n=${t.effectif}',
                style: const TextStyle(color: Colors.white30, fontSize: 10))),
        Expanded(
            child: Text('prévu $prevu',
                style: const TextStyle(color: Colors.white70, fontSize: 10))),
        Expanded(
            child: Text('observé $obs',
                style: const TextStyle(color: Colors.white70, fontSize: 10))),
        SizedBox(
            width: 56,
            child: Text('Δ $ecart',
                textAlign: TextAlign.right,
                style: const TextStyle(color: Colors.white, fontSize: 10))),
      ]),
    );
  }
}
