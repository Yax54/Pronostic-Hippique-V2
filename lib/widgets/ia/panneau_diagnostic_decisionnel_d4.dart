// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 2 / §5.3 — PANNEAU DU DIAGNOSTIC DÉCISIONNEL D4
//
//  ★ RACCORDEMENT EFFECTIF : ce panneau est le CONSOMMATEUR DE PRODUCTION qui
//    manquait. Avant lui, `diagnostiquerDecisionD4()`
//    (`lib/services/diagnostic_decisionnel_d4.dart:197`) n'avait AUCUN
//    consommateur hors de son propre fichier de test : mesuré, une seule
//    occurrence dans tout `test/`, zéro dans `lib/`. Un diagnostic qui n'est
//    lu nulle part ne documente aucune décision.
//
//  CE QU'IL PUBLIE, ET DANS QUEL ORDRE
//  ───────────────────────────────────
//   ① la DÉCISION : type historique de la cascade → type retenu par D4 ;
//   ② l'ORIGINE de l'arbitrage, en trois états JAMAIS confondus :
//      D4 a statué (confirmation ou abstention) / D4 indisponible /
//      hors périmètre D4 ;
//   ③ le MOTIF, mot pour mot celui du module d'arbitrage ;
//   ④ les GRANDEURS comparées : probabilité réellement confrontée, seuil
//      réellement appliqué ;
//   ⑤ l'ÉTAT de la distribution, avec son motif d'indisponibilité nommé ;
//   ⑥ la PROVENANCE DES PARAMÈTRES : origine de la table de calibration §8.4
//      et raison de son choix (`ContexteD4.motifProvenance`), plus la version
//      du format et les paramètres publiés β / γ.
//
//  CE QU'IL NE FAIT PAS
//  ────────────────────
//   · il ne DÉCIDE rien : il appelle `diagnostiquerDecisionD4`, qui RAPporte ;
//   · il ne RECALCULE aucune probabilité : le producteur reste
//     `probabilitesDecisionnelles`, atteint par le producteur unique
//     `contexteD4PourCourse` — jamais appelé en direct ici (garde R-6.7) ;
//   · il n'appelle PAS `cascadeRecommandation(` nue (garde R-6.6) ;
//   · il n'importe NI `recalibration_dynamique.dart`, NI
//     `calibration_probabilites.dart` (garde R-13.1) ;
//   · il n'écrit RIEN : ni table, ni préférence, ni ligne SQLite ;
//   · il ne consulte AUCUNE horloge dans son corps de calcul : le diagnostic
//     est produit UNE fois, à l'instant de la construction de l'écran, et
//     n'est jamais réévalué au fil des reconstructions.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter/material.dart';

import '../../models/zt_models.dart';
import '../../services/recherche/arbitrage_decisionnel_d4.dart'
    show OrigineArbitrageD4;
import '../../services/diagnostic_decisionnel_d4.dart';
import '../../services/ia_memory_models.dart' show SeuilsConfianceAdaptatifs;
import '../../services/ia_memory_service.dart' show IaMemoryService;
import '../../services/recherche/raccordement_seuils_d4.dart'
    show MotifIndisponibiliteDecision;

/// Panneau de publication du diagnostic décisionnel D4.
///
/// [scoresClasses] doit être le classement EFFECTIVEMENT employé par la
/// cascade : publier un diagnostic sur un autre classement documenterait une
/// décision qui n'a pas eu lieu.
class PanneauDiagnosticDecisionnelD4 extends StatefulWidget {
  const PanneauDiagnosticDecisionnelD4({
    super.key,
    required this.course,
    this.scoresClasses,
    this.seuils,
    this.ouvertParDefaut = false,
  });

  final ZtCourse course;

  /// Classement employé par la cascade. `null` ⇒ `course.partantsParRangIA`,
  /// qui est le classement officiel de la course.
  final List<ZtPartant>? scoresClasses;

  /// Seuils de confiance adaptatifs. `null` ⇒ ceux de l'application, ce qui
  /// est exactement ce qu'emploie `deciderOuLire` en repli.
  final SeuilsConfianceAdaptatifs? seuils;

  /// Ouvre la vue détaillée au premier rendu (écran expert).
  final bool ouvertParDefaut;

  @override
  State<PanneauDiagnosticDecisionnelD4> createState() =>
      _PanneauDiagnosticDecisionnelD4State();
}

class _PanneauDiagnosticDecisionnelD4State
    extends State<PanneauDiagnosticDecisionnelD4> {
  static const Color _card = Color(0xFF111F30);
  static const Color _or = Color(0xFFFFD700);
  static const Color _gris = Colors.white54;

  late bool _ouvert;
  DiagnosticDecisionnelD4? _diag;

  @override
  void initState() {
    super.initState();
    _ouvert = widget.ouvertParDefaut;
    _diag = _calculer();
  }

  /// ⚠️ UN SEUL calcul, à la construction. Recalculer à chaque `build`
  ///    reproduirait le coût que le §11 demande de mesurer, sans rien
  ///    apporter : les paramètres de l'instant ne changent pas entre deux
  ///    reconstructions de la même fiche.
  DiagnosticDecisionnelD4 _calculer() => diagnostiquerDecisionD4(
        course: widget.course,
        seuils: widget.seuils ?? IaMemoryService.instance.seuilsConfiance,
        scoresClasses: widget.scoresClasses ?? widget.course.partantsParRangIA,
      );

  @override
  Widget build(BuildContext context) {
    final DiagnosticDecisionnelD4? d = _diag;
    if (d == null) return const SizedBox.shrink();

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
                child: Text('⚖️ Diagnostic décisionnel D4',
                    style: TextStyle(
                        color: _or,
                        fontSize: 15,
                        fontWeight: FontWeight.w600)),
              ),
              TextButton(
                onPressed: () => setState(() => _ouvert = !_ouvert),
                child: Text(_ouvert ? 'Réduire' : 'Détail'),
              ),
            ],
          ),
          const SizedBox(height: 2),
          _decision(d),
          if (_ouvert) ...<Widget>[
            const SizedBox(height: 10),
            const Divider(color: Colors.white12, height: 1),
            const SizedBox(height: 8),
            _etatDistribution(d),
            _origine(d),
            _motif(d),
            _grandeurs(d),
            const SizedBox(height: 8),
            const Divider(color: Colors.white12, height: 1),
            const SizedBox(height: 8),
            _provenance(d),
            const SizedBox(height: 6),
            const Text(
              'Ces grandeurs sont RAPPORTÉES : elles ne modifient ni le type '
              'retenu, ni la mise, ni les sept seuils, ni l\'apprentissage.',
              style: TextStyle(color: _gris, fontSize: 11),
            ),
          ],
        ],
      ),
    );
  }

  // ── ① La décision ────────────────────────────────────────────────────────
  Widget _decision(DiagnosticDecisionnelD4 d) {
    final bool bascule = d.aBascule;
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(
            bascule
                ? '${d.typeHistorique} → ${d.typeRetenu}'
                : d.typeRetenu,
            style: TextStyle(
                color: bascule ? Colors.orangeAccent : Colors.white,
                fontSize: 13.5,
                fontWeight: FontWeight.w600),
          ),
        ),
        if (bascule)
          const Text('bascule par D4',
              style: TextStyle(color: Colors.orangeAccent, fontSize: 11)),
      ],
    );
  }

  // ── ⑤ L'état de la distribution, jamais un vide muet ─────────────────────
  Widget _etatDistribution(DiagnosticDecisionnelD4 d) {
    final String libelle = _libelleEtat(d.etat);
    return _ligne('Distribution', libelle);
  }

  // ── ② L'origine de l'arbitrage, en trois états distincts ─────────────────
  Widget _origine(DiagnosticDecisionnelD4 d) {
    final OrigineArbitrageD4? o = d.arbitrage?.origine;
    String libelle;
    if (o == null) {
      libelle = d.seuilsActifs
          ? 'aucun arbitrage produit'
          : 'seuils D4 désactivés — D4 ne participe pas';
    } else {
      switch (o) {
        case OrigineArbitrageD4.d4AStatue:
          libelle = d.estAbstentionD4
              ? 'D4 a statué : ABSTENTION motivée'
              : 'D4 a statué : décision CONFIRMÉE';
        case OrigineArbitrageD4.d4Indisponible:
          libelle = 'D4 INDISPONIBLE — décision historique conservée';
        case OrigineArbitrageD4.horsPerimetreD4:
          libelle = 'hors périmètre D4 — décision historique conservée';
      }
    }
    return _ligne('Arbitrage', libelle);
  }

  // ── ③ Le motif, mot pour mot ─────────────────────────────────────────────
  Widget _motif(DiagnosticDecisionnelD4 d) {
    final String? motif = d.arbitrage?.motif;
    if (motif == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Text(motif, style: const TextStyle(color: _gris, fontSize: 11.5)),
    );
  }

  // ── ④ Les grandeurs réellement comparées ────────────────────────────────
  Widget _grandeurs(DiagnosticDecisionnelD4 d) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _ligne('Probabilité comparée', _pct(d.probabiliteComparee)),
        _ligne('Seuil appliqué', _pct(d.seuilApplique)),
        if (d.motifIndisponibilite != null)
          _ligne('Motif d\'indisponibilité',
              _libelleMotif(d.motifIndisponibilite!)),
      ],
    );
  }

  // ── ⑥ La provenance des paramètres ──────────────────────────────────────
  Widget _provenance(DiagnosticDecisionnelD4 d) {
    final String origineTable =
        d.contexte?.table.origine ?? 'aucune table (D4 désactivé)';
    final String motif = d.contexte?.motifProvenance ?? '—';
    final double? beta = d.contexte?.table.parametres.beta;
    final double? gamma = d.contexte?.table.parametres.gamma;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const Text('Provenance des paramètres',
            style: TextStyle(
                color: _or, fontSize: 12.5, fontWeight: FontWeight.w600)),
        const SizedBox(height: 3),
        _ligne('Origine de la table §8.4', origineTable),
        _ligne('Motif de provenance', motif),
        _ligne('β (température Softmax)', beta == null ? '—' : '$beta'),
        _ligne('γ (exposant référence PMU)', gamma == null ? '—' : '$gamma'),
        _ligne('Seuils D4 actifs', d.seuilsActifs ? 'oui' : 'non'),
      ],
    );
  }

  // ── Fabriques de lignes ─────────────────────────────────────────────────
  Widget _ligne(String label, String valeur) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2.5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              flex: 4,
              child: Text(label,
                  style: const TextStyle(color: _gris, fontSize: 11.5)),
            ),
            Expanded(
              flex: 5,
              child: Text(valeur,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontFeatures: <FontFeature>[
                        FontFeature.tabularFigures()
                      ])),
            ),
          ],
        ),
      );

  static String _pct(double? v) =>
      v == null ? '—' : '${(v * 100).toStringAsFixed(2)} %';

  static String _libelleEtat(EtatDistributionD4 e) {
    switch (e) {
      case EtatDistributionD4.disponible:
        return 'disponible — D4 peut statuer';
      case EtatDistributionD4.champVide:
        return 'champ VIDE — aucun partant admissible';
      case EtatDistributionD4.effectifInsuffisant:
        return 'effectif INSUFFISANT — le pari n\'existe pas';
      case EtatDistributionD4.coteInconnue:
        return 'cote INCONNUE — aucune cote exploitable';
      case EtatDistributionD4.horsPerimetre:
        return 'hors PÉRIMÈTRE D4 — Quarté+ / Quinté+';
      case EtatDistributionD4.indetermine:
        return 'INDÉTERMINÉE — distribution non produite';
      case EtatDistributionD4.desactive:
        return 'DÉSACTIVÉE — seuils D4 inactifs';
    }
  }

  static String _libelleMotif(MotifIndisponibiliteDecision m) {
    switch (m) {
      case MotifIndisponibiliteDecision.champVide:
        return 'champ vide';
      case MotifIndisponibiliteDecision.effectifInsuffisant:
        return 'effectif insuffisant';
      case MotifIndisponibiliteDecision.coteInconnue:
        return 'cote inconnue';
      case MotifIndisponibiliteDecision.horsPerimetreD4:
        return 'hors périmètre D4';
      case MotifIndisponibiliteDecision.distributionIndisponible:
        return 'distribution indisponible (score brut V6 ou Softmax)';
    }
  }
}
