// ═══════════════════════════════════════════════════════════════════════════
//  §11 — PANNEAU DES PROBABILITÉS CALIBRÉES `3 MODES × 4 RÉFÉRENCES`
//
//  Il publie, à côté de la matrice PC-19 (qui décrit des CLASSEMENTS), la
//  probabilité CALIBRÉE de chaque case — la pièce que le §11 exigeait et qui
//  n'avait aucun consommateur.
//
//  ⚠️ CE PANNEAU NE REMPLACE PAS CELUI DE PC-19. La matrice dit « voici le
//     classement et combien de ses TOP 3 sont payés » ; celui-ci dit « voici
//     la probabilité de victoire du 1er de ce classement ». Deux affirmations
//     différentes, deux panneaux, jamais fusionnées.
//
//  ⚠️ UNE CASE SANS PROBABILITÉ AFFICHE SON MOTIF, jamais un tiret muet ni un
//     zéro : « non calculable » et « probabilité nulle » sont deux choses.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter/material.dart';

import '../../services/laboratoire/matrice_trois_modes_quatre_references.dart';
import '../../services/laboratoire/service_probabilites_trois_modes.dart';
import '../../services/statistiques_comparatives.dart'
    show ReferenceTemporelle;

class PanneauProbabilitesTroisModes extends StatelessWidget {
  const PanneauProbabilitesTroisModes({
    super.key,
    required this.cohorte,
  });

  final CohortesProbabilitesTroisModes cohorte;

  static const Color _card = Color(0xFF111F30);
  static const Color _or = Color(0xFFFFD700);
  static const Color _gris = Colors.white54;
  static const Color _cyan = Color(0xFF4DD0E1);

  static const Map<ReferenceTemporelle, String> _libelles =
      <ReferenceTemporelle, String>{
    ReferenceTemporelle.iaInitialeT0: 'IA T₀',
    ReferenceTemporelle.pmuT0: 'PMU T₀',
    ReferenceTemporelle.iaPmuT10: 'IA+PMU T−10',
    ReferenceTemporelle.pmuT10: 'PMU T−10',
  };

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _cyan.withValues(alpha: 0.32)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Text('🎯 Probabilités de victoire (3 × 4)',
              style: TextStyle(
                  color: _cyan, fontSize: 14, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          const Text(
            'Chaque colonne mesure la probabilité de son propre premier. '
            'Les scores normalisés conservés et les cotes PMU sont utilisés '
            'sans recalage Platt. Les effectifs peuvent différer.',
            style: TextStyle(color: _gris, fontSize: 11),
          ),
          const SizedBox(height: 8),
          _bandeauTable(),
          const SizedBox(height: 10),
          if (!cohorte.estDisponible)
            Text(
              'Indisponible (${cohorte.motifIndisponibilite ?? "—"}). '
              'Aucune probabilité inventée.',
              style: const TextStyle(
                  color: Colors.orangeAccent, fontSize: 12),
            )
          else ...<Widget>[
            _entetes(),
            const SizedBox(height: 6),
            for (final ModePronostic m in ModePronostic.values) _ligne(m),
            const SizedBox(height: 8),
            _comparaison(ReferenceTemporelle.iaInitialeT0, ReferenceTemporelle.pmuT0, 'T0'),
            _comparaison(ReferenceTemporelle.iaPmuT10, ReferenceTemporelle.pmuT10, 'T−10'),
            const Divider(color: Colors.white12),
            Text(
              'Cohorte : ${cohorte.courses.length} courses porteuses '
              'sur ${cohorte.nbCoursesLues} lues.',
              style: const TextStyle(color: _gris, fontSize: 11),
            ),
            for (final e in cohorte.decompteArrivees.entries)
              Text('Arrivées · ${e.key} · ${e.value}',
                  style: const TextStyle(color: _gris, fontSize: 10.5)),
            if (cohorte.exclusions.isNotEmpty) ...<Widget>[
              const SizedBox(height: 4),
              for (final MapEntry<String, int> e in cohorte.exclusions.entries)
                Text('· exclues (${e.key}) : ${e.value}',
                    style: const TextStyle(color: _gris, fontSize: 10.5)),
            ],
          ],
        ],
      ),
    );
  }

  /// Provenance de la table : sans elle, une probabilité n'est pas lisible.
  Widget _comparaison(ReferenceTemporelle ia, ReferenceTemporelle pmu, String instant) {
    final paire = cohorte.comparerPremiers(ModePronostic.iaPmuResultats, ia, pmu);
    final String valeur = paire.ecart == null
        ? 'indisponible'
        : '${(100 * paire.ecart!).toStringAsFixed(2)} points';
    return Text('③ $instant · écart de confiance IA − PMU sur ${paire.n} courses communes · $valeur',
        style: const TextStyle(color: _gris, fontSize: 11));
  }

  Widget _bandeauTable() {
    final bool reestimee = cohorte.table.estReestimee;
    return Text(
      'Table : ${reestimee ? "RÉESTIMÉE" : "LIVRÉE de Fable"} · '
      'β=${cohorte.table.parametres.beta.toStringAsFixed(6)} · '
      'γ=${cohorte.table.parametres.gamma.toStringAsFixed(3)}'
      '${!reestimee ? " initial" : cohorte.table.gammaReestime == null ? " (origine non conservée)" : cohorte.table.gammaReestime! ? " réestimé" : " initial de repli"}'
      '${cohorte.table.gammaCourses == null ? "" : " · ${cohorte.table.gammaCourses} courses admissibles"}'
      '${cohorte.tableServie.motif == null ? "" : " · ${cohorte.tableServie.motif}"}',
      style: TextStyle(
        color: reestimee ? Colors.orangeAccent : _gris,
        fontSize: 10.5,
      ),
    );
  }

  Widget _entetes() => Row(
        children: <Widget>[
          const SizedBox(width: 92),
          for (final ReferenceTemporelle r in ReferenceTemporelle.values)
            Expanded(
              child: Center(
                child: Text(_libelles[r] ?? r.name,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: _gris, fontSize: 10)),
              ),
            ),
        ],
      );

  Widget _ligne(ModePronostic m) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: <Widget>[
            SizedBox(
              width: 92,
              child: Text(
                '${m.numerotation} ${_court(m)}',
                style: TextStyle(
                  color: m.introduitLeResultat ? Colors.orangeAccent : _or,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            for (final ReferenceTemporelle r in ReferenceTemporelle.values)
              Expanded(child: Center(child: _case(m, r))),
          ],
        ),
      );

  Widget _case(ModePronostic m, ReferenceTemporelle r) {
    final AgregatCaseProbabilites? a = cohorte.agregatDe(m, r);
    if (a == null) {
      return const Text('—',
          style: TextStyle(color: Colors.white38, fontSize: 10));
    }
    final double? p = a.moyenneProbabilite;
    if (p == null) {
      // Aucune probabilité : on donne le MOTIF dominant, jamais un zéro.
      final String motif = _motifDominant(a.motifs);
      return Column(children: <Widget>[
        Text(_abrege(motif),
            style: const TextStyle(
                color: Colors.white38,
                fontSize: 9.5,
                fontStyle: FontStyle.italic)),
        Text('${a.nbCases} c.',
            style: const TextStyle(color: Colors.white24, fontSize: 9)),
      ]);
    }
    return Column(children: <Widget>[
      Text('${(p * 100).toStringAsFixed(1)} %',
          style: const TextStyle(
              color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600)),
      Text('${a.nbDisponibles} c.',
          style: const TextStyle(color: Colors.white30, fontSize: 9)),
    ]);
  }

  static String _motifDominant(Map<String, int> motifs) {
    if (motifs.isEmpty) return '—';
    final List<MapEntry<String, int>> e = motifs.entries.toList()
      ..sort((MapEntry<String, int> a, MapEntry<String, int> b) =>
          b.value.compareTo(a.value));
    return e.first.key;
  }

  /// Abrégé LISIBLE d'un motif, sans le renommer : la clé reste dans les
  /// données, seule la largeur de colonne impose une forme courte.
  static String _abrege(String motif) {
    switch (motif) {
      case 'caseIndisponible':
      case 'case_absente':
        return 'n/a';
      case 'effectifInsuffisant':
        return 'eff.';
      case 'distributionIndisponible':
        return 'dist.';
      default:
        return motif.length > 8 ? motif.substring(0, 8) : motif;
    }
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
