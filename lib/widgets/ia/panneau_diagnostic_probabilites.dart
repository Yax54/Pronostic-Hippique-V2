// ═══════════════════════════════════════════════════════════════════════════
//  ARB-A11 — PANNEAU DU DIAGNOSTIC DE PROBABILITÉS (Laboratoire IA)
//
//  ★ RACCORDEMENT EFFECTIF : ce panneau est le CONSOMMATEUR qui manquait.
//    Avant lui, le diagnostic était calculé dans deux services et affiché
//    nulle part (`kArbA11BasculeAffichage` n'était lu par personne).
//
//  CE QU'IL MONTRE, ET DANS QUEL ORDRE
//  ────────────────────────────────────
//  Les quatre grandeurs d'ARB-A11, SÉPARÉES, dans l'ordre où l'arbitrage les
//  distingue — jamais fusionnées en un « taux de réussite » :
//    ① le SCORE (note relative, pas une probabilité) ;
//    ② la probabilité de VICTOIRE (softmax, somme à 1) ;
//    ③ la probabilité de PAIEMENT (Harville, avec sa réserve mesurée) ;
//    ④ l'ESPÉRANCE DE RENDEMENT NET (p(victoire) × multiplicateur − 1), avec
//       le décompte, par CHEVAL, des calculs faits et des exclusions motivées.
//
//  CE QU'IL NE FAIT PAS
//  ────────────────────
//   · il ne modifie AUCUN seuil, aucune mise, aucun apprentissage ;
//   · il ne relance PAS le moteur ;
//   · il n'affiche RIEN par défaut : `kArbA11BasculeAffichage = false` est
//     respecté, et l'écran le dit au lieu de faire croire à une absence.
//   · il ne présente JAMAIS la log-loss par partant comme meilleure que la
//     log-loss par course : le libellé explique qu'elles ne se comparent pas.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter/material.dart';

import '../../data/connaissances/_adapters/pont_elo.dart' show PontElo;
import '../../services/diagnostic_probabilites_ia.dart'
    show kArbA11BasculeAffichage;
import '../../services/laboratoire/diagnostic_probabilites_cohorte.dart';
import '../../services/laboratoire/lecture_cohorte_probabilites.dart';

/// Panneau du diagnostic de probabilités ARB-A11.
///
/// [afficherParDefaut] permet à un écran expert de forcer la vue sans
/// changer la constante globale. ⚠️ Par défaut, on suit la constante : c'est
/// elle qui porte l'autorisation du 14/12/2026.
class PanneauDiagnosticProbabilites extends StatefulWidget {
  const PanneauDiagnosticProbabilites({
    super.key,
    this.afficherParDefaut,
    this.limite = 400,
  });

  final bool? afficherParDefaut;
  final int limite;

  @override
  State<PanneauDiagnosticProbabilites> createState() =>
      _PanneauDiagnosticProbabilitesState();
}

class _PanneauDiagnosticProbabilitesState
    extends State<PanneauDiagnosticProbabilites> {
  static const Color _card = Color(0xFF111F30);
  static const Color _or = Color(0xFFFFD700);
  static const Color _gris = Colors.white54;

  bool _ouvert = false;
  bool _chargement = false;
  LectureCohorte? _lecture;

  bool get _affiche => widget.afficherParDefaut ?? kArbA11BasculeAffichage;

  Future<void> _charger() async {
    final depot = PontElo.instance.depotPourSauvegarde;
    if (depot == null) {
      setState(() {
        _chargement = false;
        _lecture = const LectureCohorte.indisponible(kMotifDepotIndisponible);
      });
      return;
    }
    setState(() => _chargement = true);
    final LectureCohorte l = await lireCohorteProbabilites(
      depot: depot,
      limite: widget.limite,
    );
    if (!mounted) return;
    setState(() {
      _chargement = false;
      _lecture = l;
    });
  }

  @override
  Widget build(BuildContext context) {
    // ⚠️ Quand la bascule est fermée, on ne calcule RIEN et on ne prétend
    //    rien : l'encart explique l'état au lieu d'afficher un vide ambigu.
    if (!_affiche) {
      return Container(
        margin: const EdgeInsets.only(top: 16),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: _card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: const <Widget>[
            Text('🎯 Diagnostic de probabilités (ARB-A11)',
                style: TextStyle(
                    color: _or, fontSize: 15, fontWeight: FontWeight.w600)),
            SizedBox(height: 6),
            Text(
              'Calculé, non affiché : la bascule d\'affichage est fermée '
              '(autorisation « lecture seule » du 14/12/2026). '
              'Aucun seuil, aucune mise et aucun apprentissage n\'en dépendent.',
              style: TextStyle(color: _gris, fontSize: 12),
            ),
          ],
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _or.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Expanded(
                child: Text('🎯 Diagnostic de probabilités (ARB-A11)',
                    style: TextStyle(
                        color: _or,
                        fontSize: 15,
                        fontWeight: FontWeight.w600)),
              ),
              if (!_ouvert)
                TextButton(
                  onPressed: () {
                    setState(() => _ouvert = true);
                    _charger();
                  },
                  child: const Text('Mesurer'),
                )
              else
                IconButton(
                  icon: const Icon(Icons.refresh, size: 18, color: _gris),
                  onPressed: _charger,
                ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Lecture seule sur la cohorte conservée. '
            'Ces nombres ne modifient ni les sept seuils, ni la mise, '
            'ni l\'apprentissage.',
            style: TextStyle(color: _gris, fontSize: 11),
          ),
          if (_chargement)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(
                  child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2))),
            )
          else if (_lecture != null)
            _corps(_lecture!),
        ],
      ),
    );
  }

  Widget _corps(LectureCohorte l) {
    if (!l.estDisponible) {
      return Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Text(
          _libelleIndisponibilite(l.motifIndisponibilite),
          style: const TextStyle(color: Colors.orangeAccent, fontSize: 12),
        ),
      );
    }
    final DiagnosticCohorte c = l.cohorte!;
    if (c.estVide) {
      return Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text('Aucune course mesurable dans la cohorte lue.',
                style: TextStyle(color: Colors.orangeAccent, fontSize: 12)),
            const SizedBox(height: 6),
            Text('Courses lues : ${c.nbCoursesLues}',
                style: const TextStyle(color: _gris, fontSize: 11)),
            ..._exclusions(c),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const SizedBox(height: 8),
        _titre('① Score — une NOTE, pas une probabilité'),
        _ligne('Score brut du gagnant (moyenne)',
            _moy(c.lignes.map((MesureCourseProbabilites m) => m.scoreBrutGagnant))),
        const SizedBox(height: 10),
        _titre('② Probabilité de VICTOIRE — softmax(β·C), somme à 1'),
        _ligne('Log-loss par COURSE, softmax',
            _fmt(c.logLossParCourseSoftmax)),
        _ligne('Log-loss par COURSE, lecture historique score/100',
            _fmt(c.logLossParCourseHistorique)),
        const SizedBox(height: 6),
        const Text(
          'La lecture « score/100 » n\'est pas une probabilité : sa somme par '
          'course vaut environ 5,4. Elle est affichée pour que l\'écart reste '
          'visible.',
          style: TextStyle(color: _gris, fontSize: 11),
        ),
        _ligne('Brier par PARTANT, softmax (≠ ci-dessus)',
            _fmt(c.brierParPartantSoftmax)),
        const SizedBox(height: 10),
        _titre('③ Probabilité de PAIEMENT (Harville) — avec réserve'),
        _ligne('Courses évaluables', '${c.top3Evaluables}'),
        _ligne('TOP 3 contenant 3 payés',
            _freq(c.top3PayesSoftmax, 3, c.top3Evaluables)),
        _ligne('TOP 3 contenant 2 payés ou plus',
            '${_auMoins(c.top3PayesSoftmax, 2)} / ${c.top3Evaluables}'),
        const SizedBox(height: 6),
        const Text(
          '⚠️ Mesuré trop optimiste par la recherche (80,7 % prévus contre '
          '64,3 % payés sur les favoris) : cette grandeur décrit un modèle, '
          'pas un taux de réussite observé.',
          style: TextStyle(color: Colors.orangeAccent, fontSize: 11),
        ),
        const SizedBox(height: 10),
        _titre('④ Espérance de RENDEMENT NET (≠ probabilité)'),
        const Text(
          'Espérance de rendement net : p(victoire) × multiplicateur brut − 1, '
          'où le multiplicateur (cote Simple Gagnant, mise incluse) est la '
          'cote conservée à T₀. Ce n\'est PAS une probabilité de bénéfice, '
          'et PAS un ROI officiel : c\'est une espérance, jamais une preuve '
          'de rentabilité.',
          style: TextStyle(color: _gris, fontSize: 11),
        ),
        const SizedBox(height: 6),
        _ligne('Chevaux avec espérance calculée', '${c.nbEsperancesExploitables}'),
        _ligne('Chevaux exclus du calcul', '${c.nbEsperancesNonExploitables}'),
        ..._motifsEsperance(c),
        const SizedBox(height: 6),
        const Text(
          'Unité de comptage : le CHEVAL (un partant d\'une course). Une cote '
          'absente, illisible ou non admissible EXCLUT le cheval du calcul ; '
          'elle n\'est jamais remplacée par zéro et ne supprime aucune autre '
          'mesure sportive.',
          style: TextStyle(color: _gris, fontSize: 11),
        ),
        const SizedBox(height: 12),
        // ★ BLOC 2 / §5.1 — LA MÊME MESURE, VENTILÉE PAR DISCIPLINE.
        //
        //   Les grandeurs ci-dessus sont calculées sur la population ENTIÈRE.
        //   Deux disciplines de natures différentes y sont donc fondues en un
        //   seul nombre, et ce nombre ne décrit fidèlement ni l'une ni l'autre.
        //   Ce bloc publie le MÊME calcul, sur chaque sous-population.
        //
        //   ⚠️ Ce n'est PAS un diagnostic concurrent : c'est la même fonction,
        //      le même β, la même formule. Seule la POPULATION change.
        ..._parDiscipline(c),
        const SizedBox(height: 12),
        Divider(color: Colors.white12),
        Text(
          'Cohorte : ${c.nbCoursesLues} courses lues, '
          '${c.nbCoursesMesurables} mesurables, '
          '${c.nbCoursesAvecPlacesPayees} avec places payées · '
          'effectif cumulé ${c.effectifCumule}',
          style: const TextStyle(color: _gris, fontSize: 11),
        ),
        if (c.versionFormule != null)
          Text('Version méthodologique : ${c.versionFormule}',
              style: const TextStyle(color: _gris, fontSize: 11)),
        ..._exclusions(c),
      ],
    );
  }

  /// ★ BLOC 2 / §5.1 — PUBLIE LA VENTILATION PAR DISCIPLINE.
  ///
  /// Trois états, jamais confondus :
  ///   · aucune discipline représentée  → on le dit, sans inventer de valeur ;
  ///   · discipline sous l'effectif minimal → les courses sont comptées, mais
  ///     AUCUN taux n'est affiché (ce n'est pas « 0 % », c'est « pas de taux ») ;
  ///   · discipline publiable → le taux, avec son effectif, pour qu'il ne soit
  ///     jamais lu hors de sa population.
  List<Widget> _parDiscipline(DiagnosticCohorte c) {
    if (c.parDiscipline.isEmpty) {
      return const <Widget>[
        SizedBox(height: 14),
        Text('Aucune discipline conservée pour cette cohorte.',
            style: TextStyle(color: _gris, fontSize: 11)),
      ];
    }
    return <Widget>[
      const SizedBox(height: 14),
      _titre('⑤ MÊME MESURE, PAR DISCIPLINE — critère de cohorte'),
      const Text(
        'Un critère de cohorte, PAS une pondération : la discipline découpe la '
        'population, elle ne réintroduit aucun apprentissage par discipline. '
        'Deux disciplines ne se comparent jamais sans leur effectif.',
        style: TextStyle(color: _gris, fontSize: 11),
      ),
      const SizedBox(height: 6),
      for (final MapEntry<String, DiagnosticParDiscipline> e
          in c.parDiscipline.entries)
        ..._ligneDiscipline(e.value),
    ];
  }

  List<Widget> _ligneDiscipline(DiagnosticParDiscipline d) {
    final String nom = d.discipline == kDisciplineInconnue
        ? 'discipline NON CONSERVÉE'
        : d.discipline;
    return <Widget>[
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(
          '$nom — ${d.nbCoursesLues} courses lues, '
          '${d.nbCoursesMesurables} mesurables, '
          'effectif cumulé ${d.effectifCumule}',
          style: const TextStyle(
              color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ),
      if (!d.estPubliable)
        Text(
          'Sous l\'effectif minimal de publication ($kEffectifMinimalParDiscipline '
          'courses mesurables) : aucun taux n\'est publié. Ce n\'est pas un '
          'taux nul, c\'est une mesure absente.',
          style: const TextStyle(color: Colors.orangeAccent, fontSize: 11),
        )
      else ...<Widget>[
        _ligne('Log-loss par COURSE, softmax', _fmt(d.logLossParCourseSoftmax)),
        _ligne('Log-loss par COURSE, lecture historique',
            _fmt(d.logLossParCourseHistorique)),
        _ligne('Brier par PARTANT, softmax', _fmt(d.brierParPartantSoftmax)),
        _ligne('Brier par PARTANT, lecture historique',
            _fmt(d.brierParPartantHistorique)),
        _ligne('TOP 3 contenant 3 payés', d.tauxTop3Complet == null
            ? '—'
            : '${(d.tauxTop3Complet! * 100).toStringAsFixed(1)} % '
                'sur ${d.top3Evaluables} courses évaluables'),
      ],
      if (d.exclusions.isNotEmpty)
        Text(
          'Exclusions de cette discipline : '
          '${d.exclusions.entries.map((MapEntry<String, int> x) => '${_libelleMotif(x.key)} = ${x.value}').join(', ')}',
          style: const TextStyle(color: _gris, fontSize: 11),
        ),
    ];
  }

  List<Widget> _exclusions(DiagnosticCohorte c) {
    if (c.exclusions.isEmpty) return const <Widget>[];
    return <Widget>[
      const SizedBox(height: 8),
      const Text('Exclusions, par motif (jamais un total muet) :',
          style: TextStyle(color: _gris, fontSize: 11)),
      for (final MapEntry<String, int> e in c.exclusions.entries)
        Text('· ${_libelleMotif(e.key)} : ${e.value}',
            style: const TextStyle(color: _gris, fontSize: 11)),
    ];
  }

  Widget _titre(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text(t,
            style: const TextStyle(
                color: _or, fontSize: 12.5, fontWeight: FontWeight.w600)),
      );

  Widget _ligne(String label, String valeur) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: <Widget>[
            Expanded(
                child: Text(label,
                    style: const TextStyle(color: _gris, fontSize: 12))),
            Text(valeur,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontFeatures: <FontFeature>[FontFeature.tabularFigures()])),
          ],
        ),
      );

  static String _fmt(double? v) => v == null ? '—' : v.toStringAsFixed(4);

  static String _moy(Iterable<double?> xs) {
    double s = 0.0;
    int n = 0;
    for (final double? x in xs) {
      if (x == null) continue;
      s += x;
      n++;
    }
    return n == 0 ? '—' : (s / n).toStringAsFixed(2);
  }

  static String _freq(Map<int, int> m, int k, int total) {
    if (total == 0) return '—';
    final int n = m[k] ?? 0;
    return '$n / $total (${(n / total * 100).toStringAsFixed(1)} %)';
  }

  static String _auMoins(Map<int, int> m, int k) {
    int n = 0;
    m.forEach((int key, int v) {
      if (key >= k) n += v;
    });
    return '$n';
  }

  static String _libelleIndisponibilite(String? motif) {
    switch (motif) {
      case kMotifDepotIndisponible:
        return 'Base de connaissances non ouverte sur cet appareil.';
      case kMotifAucuneCourseConservee:
        return 'Aucun pronostic conservé : rien à mesurer.';
      case kMotifLectureEchouee:
        return 'Lecture de la cohorte impossible. Aucun chiffre n\'est affiché '
            'plutôt qu\'un chiffre faux.';
      default:
        return 'Indisponible${motif == null ? '' : ' ($motif)'}.';
    }
  }

  static String _libelleMotif(String motif) {
    switch (motif) {
      case kMotifSansArrivee:
        return 'arrivée absente ou illisible';
      case kMotifSansBruts:
        return 'aucun score brut conservé';
      case kMotifGagnantHorsDistribution:
        return 'gagnant hors distribution';
      default:
        return motif;
    }
  }

  /// ★ PC-21 — les motifs de non-calcul de l'espérance, par libellé STABLE.
  ///
  /// ⚠️ Jamais un total muet : chaque cause distincte est nommée, et aucune
  ///    n'est confondue avec une autre (« non conservée » ≠ « absente pour ce
  ///    numéro » ≠ « illisible » ≠ « non admissible »).
  List<Widget> _motifsEsperance(DiagnosticCohorte c) {
    if (c.motifsEsperanceExclusion.isEmpty) return const <Widget>[];
    return <Widget>[
      const SizedBox(height: 4),
      for (final MapEntry<String, int> e
          in c.motifsEsperanceExclusion.entries)
        Text('· ${_libelleMotifEsperance(e.key)} : ${e.value}',
            style: const TextStyle(color: _gris, fontSize: 11)),
    ];
  }

  static String _libelleMotifEsperance(String motif) {
    switch (motif) {
      case kMotifBeneficeCoteNonConservee:
        return 'aucune cote conservée pour la course';
      case kMotifBeneficeCoteAbsente:
        return 'cote absente pour ce numéro';
      case kMotifBeneficeCoteIllisible:
        return 'cote conservée illisible';
      case kMotifBeneficeCoteNonAdmissible:
        return 'cote non admissible (multiplicateur < 1)';
      case kMotifBeneficeProbabiliteAbsente:
        return 'probabilité de victoire absente';
      default:
        return motif;
    }
  }
}
