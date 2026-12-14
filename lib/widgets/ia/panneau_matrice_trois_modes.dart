// ═══════════════════════════════════════════════════════════════════════════
//  PC-19 — PANNEAU DE LA MATRICE `3 MODES × 4 RÉFÉRENCES`
//
//  Un SEUL panneau, réutilisé par tous les consommateurs raccordés
//  (backtesting, Laboratoire, audit, ROI…). Huit copies d'affichage
//  redonneraient huit lectures ; ici la lecture est unique, et seule la
//  place change.
//
//  CE QUE LE TABLEAU MONTRE, ET DANS QUEL ORDRE
//  ───────────────────────────────────────────
//  Les 3 modes en LIGNES, les 4 références en COLONNES. Une case affiche :
//    · « — » quand la référence n'est pas conservée ;
//    · « n/a » quand le mode est INCOMPATIBLE avec la référence (mode ① sur
//      PMU seul) — ce n'est pas une donnée manquante, c'est une question
//      mal posée ;
//    · « requis » quand le résultat officiel manque au mode ③ ;
//    · le nombre de payés du TOP 3 (sur 3) quand la case est évaluée.
//
//  ⚠️ CE QUE CE TABLEAU REFUSE DE FAIRE : présenter les trois modes comme
//     trois concurrents sur une même ligne de performance. Les modes ① et ②
//     n'ont pas accès au résultat ; le mode ③ est celui qui ÉVALUE. La
//     légende le dit, et la colonne « nature » du tableau le rappelle.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter/material.dart';

import '../../services/laboratoire/agenceur_cohorte_pc19.dart';
import '../../services/laboratoire/matrice_trois_modes_quatre_references.dart';
import '../../services/statistiques_comparatives.dart'
    show ReferenceTemporelle;

class PanneauMatriceTroisModes extends StatelessWidget {
  const PanneauMatriceTroisModes({super.key, required this.cohorte});

  final CohorteTroisModes cohorte;

  static const Color _card = Color(0xFF111F30);
  static const Color _or = Color(0xFFFFD700);
  static const Color _gris = Colors.white54;

  static const Map<ReferenceTemporelle, String> _libellesRef =
      <ReferenceTemporelle, String>{
    ReferenceTemporelle.iaInitialeT0: 'IA T₀',
    ReferenceTemporelle.pmuT0: 'PMU T₀',
    ReferenceTemporelle.iaPmuT10: 'IA+PMU T−10',
    ReferenceTemporelle.pmuT10: 'PMU T−10',
  };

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
          const Text('🔀 Trois modes × quatre références (PC-19)',
              style: TextStyle(
                  color: _or, fontSize: 14, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          const Text(
            'Modes ① et ② = pronostics (aucun accès au résultat). '
            'Mode ③ = ÉVALUATION : il compare les deux premiers à la vérité '
            'officielle. Les trois ne sont donc pas concurrents.',
            style: TextStyle(color: _gris, fontSize: 11),
          ),
          const SizedBox(height: 10),
          if (!cohorte.estDisponible)
            Text(
              'Indisponible (${cohorte.motifIndisponibilite ?? "—"}). '
              'Aucune comparaison n\'est inventée.',
              style: const TextStyle(color: Colors.orangeAccent, fontSize: 12),
            )
          else ...<Widget>[
            _entetes(),
            const SizedBox(height: 6),
            for (final ModePronostic mode in ModePronostic.values) _ligne(mode),
            const SizedBox(height: 10),
            Divider(color: Colors.white12),
            Text(
              'Cohorte : ${cohorte.courses.length} courses construites sur '
              '${cohorte.nbCoursesInventoriees} inventoriées.',
              style: const TextStyle(color: _gris, fontSize: 11),
            ),
            const SizedBox(height: 4),
            const Text(
              'moyenne des payés du TOP 3 sur les courses évaluées · c. = '
              'nombre de courses · — référence non conservée · n/a mode '
              'incompatible · requis résultat officiel manquant',
              style: TextStyle(color: _gris, fontSize: 10.5),
            ),
            if (cohorte.exclusions.isNotEmpty) ...<Widget>[
              const SizedBox(height: 6),
              for (final MapEntry<String, int> e in cohorte.exclusions.entries)
                Text('· exclues (${e.key}) : ${e.value}',
                    style: const TextStyle(color: _gris, fontSize: 10.5)),
            ],
          ],
        ],
      ),
    );
  }

  Widget _entetes() => Row(
        children: <Widget>[
          const SizedBox(width: 86),
          for (final ReferenceTemporelle ref in ReferenceTemporelle.values)
            Expanded(
              child: Center(
                child: Text(_libellesRef[ref] ?? ref.name,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: _gris, fontSize: 10)),
              ),
            ),
        ],
      );

  Widget _ligne(ModePronostic mode) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: <Widget>[
            SizedBox(
              width: 86,
              child: Text(
                '${mode.numerotation} ${_court(mode)}',
                style: TextStyle(
                  color: mode.introduitLeResultat ? Colors.orangeAccent : _or,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            for (final ReferenceTemporelle ref in ReferenceTemporelle.values)
              Expanded(child: Center(child: _case(mode, ref))),
          ],
        ),
      );

  /// AGRÉGAT sur TOUTE la cohorte — pas un exemplaire de structure.
  ///
  /// Pour chaque case (mode, référence) :
  ///   · `nbEval` = nombre de courses ÉVALUÉES (mode ③ avec résultat) ;
  ///   · `moy`    = moyenne des payés du TOP 3 sur ces courses ;
  ///   · `nbDispo`= nombre de courses où la case est disponible.
  ///
  /// ⚠️ Aucune moyenne n'est affichée si `nbEval == 0` : « pas de donnée »
  ///    n'est pas « 0 payé ». C'est la distinction que PC-19 doit préserver.
  Widget _case(ModePronostic mode, ReferenceTemporelle ref) {
    final int nbDispo = cohorte.compteCases(mode, ref);
    final int nbEval = cohorte.compteEvaluees(mode, ref);
    final double? moy = cohorte.moyennePayesDansTop3(mode, ref);

    if (nbDispo == 0) {
      // Aucune course disponible : il faut en donner la RAISON, pas un tiret.
      final String? motif = _motifDominant(mode, ref);
      final bool incompatible = motif == kMotifModeNonApplicable;
      final bool requis = motif == kMotifResultatRequis;
      return Text(
        incompatible ? 'n/a' : (requis ? 'requis' : '—'),
        style: TextStyle(
          color: incompatible
              ? Colors.white24
              : (requis ? Colors.orangeAccent : Colors.white38),
          fontSize: 10,
          fontStyle: FontStyle.italic,
        ),
      );
    }

    if (nbEval > 0 && moy != null) {
      return Column(
        children: <Widget>[
          Text('${moy.toStringAsFixed(2)}/3',
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w600)),
          Text('$nbEval c.',
              style: const TextStyle(color: Colors.white30, fontSize: 9)),
        ],
      );
    }
    return Column(
      children: <Widget>[
        const Text('lu',
            style: TextStyle(color: Colors.white38, fontSize: 10)),
        Text('$nbDispo c.',
            style: const TextStyle(color: Colors.white30, fontSize: 9)),
      ],
    );
  }

  /// Motif d'indisponibilité le plus fréquent pour une case.
  String? _motifDominant(ModePronostic mode, ReferenceTemporelle ref) {
    final Map<String, int> comptes = <String, int>{};
    for (final CourseMatrice c in cohorte.courses) {
      final CaseMatrice? cs = c.matrice.caseDe(mode, ref);
      final String? m = cs?.motifIndisponibilite;
      if (m == null) continue;
      comptes[m] = (comptes[m] ?? 0) + 1;
    }
    if (comptes.isEmpty) return null;
    final List<MapEntry<String, int>> e = comptes.entries.toList()
      ..sort((MapEntry<String, int> a, MapEntry<String, int> b) =>
          b.value.compareTo(a.value));
    return e.first.key;
  }

  static String _court(ModePronostic m) {
    switch (m) {
      case ModePronostic.iaInitiale:
        return 'IA seule';
      case ModePronostic.iaPmu:
        return 'IA+PMU';
      case ModePronostic.iaPmuResultats:
        return 'IA+PMU+rés.';
    }
  }
}
