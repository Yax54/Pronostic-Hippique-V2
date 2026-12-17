// ══════════════════════════════════════════════════════════════════════════════
//  roi_officiel_widgets.dart — ROI aux rapports officiels (É10 / PC-10)
//
//  Affichage seul. Aucun montant n'est calculé ici : tout vient de
//  `BilanFinancierSimule`, produit par le simulateur officiel.
//
//  Trois grandeurs sont tenues SÉPARÉES :
//    • mises engagées     — ce qui a été joué sur les paris chiffrés ;
//    • montant reversé    — ce que le PMU paie (gains + remboursements) ;
//    • résultat net       — reversé − mises : le bénéfice ou la perte.
// ══════════════════════════════════════════════════════════════════════════════

import 'package:flutter/material.dart';

import '../../services/finance_simulateur_officiel.dart';
import '../../services/laboratoire/outils_statistiques_pc11.dart'
    show IntervalleConfiance;
import '../../services/roi_value_service.dart';

Color couleurRoiOfficiel(BilanFinancierSimule b) {
  final r = b.roi;
  if (r == null) return Colors.white38;
  return r >= 0 ? Colors.greenAccent : Colors.redAccent;
}

String libelleEffectifOfficiel(BilanFinancierSimule b) =>
    '${b.nbDetermines}/${b.nbParis} chiffrés';

String _euros(double v) => '${v.toStringAsFixed(2)} €';

class CarteRoiOfficiel extends StatelessWidget {
  final BilanFinancierSimule bilan;
  final Color cardColor;

  const CarteRoiOfficiel({
    super.key,
    required this.bilan,
    this.cardColor = const Color(0xFF132035),
  });

  @override
  Widget build(BuildContext context) {
    final b = bilan;
    final couleur = couleurRoiOfficiel(b);
    final stats = <Widget>[
      _stat('Paris chiffrés', '${b.nbDetermines} / ${b.nbParis}', Colors.white),
      _stat('Résultat net', libelleNetOfficiel(b), couleur),
      _stat('Mises engagées', _euros(b.misesEngagees), Colors.white70),
      _stat('Montant reversé', _euros(b.gainsBruts + b.remboursements),
          Colors.white70),
      _stat('Payés par le PMU', '${b.nbGagnes}', Colors.greenAccent),
      _stat('Perdus', '${b.nbPerdus}', Colors.redAccent),
      _stat('Remboursés', '${b.nbRembourses}', Colors.white70),
      _stat('Indéterminés', '${b.nbNonDetermines}', Colors.white38),
    ];
    return Container(
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: couleur.withValues(alpha: 0.35)),
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Text('ROI aux rapports officiels',
                    style: TextStyle(color: Colors.white70, fontSize: 16)),
              ),
              const SizedBox(width: 8),
              Text(
                libelleRoiOfficiel(b),
                style: TextStyle(
                    color: couleur, fontSize: 26, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const Divider(color: Colors.white12, height: 20),
          for (var i = 0; i < stats.length; i += 2) ...[
            if (i > 0) const SizedBox(height: 10),
            Row(children: [
              Expanded(child: stats[i]),
              Expanded(child: stats[i + 1]),
            ]),
          ],
          if (b.nbNonDetermines > 0) ...[
            const SizedBox(height: 10),
            Text(
              '${b.nbNonDetermines} pari(s) sans résultat officiel conservé ou '
              'établi (${_euros(b.misesIndeterminees)} de mises) : hors mises '
              'et hors ROI, ni gagnés ni perdus.',
              style: const TextStyle(color: Colors.white54, fontSize: 13),
            ),
          ],
          if (b.nbDetermines > 0 && b.couvertureInsuffisante) ...[
            const SizedBox(height: 6),
            Text(
              'Moins de la moitié des paris sont chiffrés '
              '(${b.couvertureOfficielle.toStringAsFixed(0)} %) : ce ROI ne '
              'représente pas le périmètre.',
              style: const TextStyle(color: Colors.orange, fontSize: 13),
            ),
          ],
        ],
      ),
    );
  }

  Widget _stat(String label, String value, Color valueColor) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: const TextStyle(color: Colors.white38, fontSize: 14)),
          const SizedBox(height: 2),
          Text(value,
              style: TextStyle(
                  color: valueColor,
                  fontSize: 18,
                  fontWeight: FontWeight.bold)),
        ],
      );
}

/// ★ É10 / E10-L3-19 — ligne d'intervalle de confiance du ROI officiel.
///
/// PRÉSENTATION COMMUNE aux deux chemins d'affichage du ROI par type de pari
/// (`roi_tab_type_pari.dart` et `_itemsTypePari()` de l'écran). Elle ne
/// calcule RIEN : bornes, niveau, effectif et motif viennent du
/// `IntervalleConfiance` produit par le service (PC-11, graine fixe).
///
/// Un intervalle indisponible est AFFICHÉ avec son motif : laisser la ligne
/// vide se lirait comme « aucune incertitude », ce qui est l'inverse du sens.
class LigneIntervalleRoiOfficiel extends StatelessWidget {
  final IntervalleConfiance? intervalle;

  const LigneIntervalleRoiOfficiel({super.key, required this.intervalle});

  @override
  Widget build(BuildContext context) {
    final ic = intervalle;
    if (ic == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Text(
        libelleIntervalleRoiOfficiel(ic),
        style: TextStyle(
          color: ic.estDisponible ? Colors.white54 : Colors.white38,
          fontSize: 13,
        ),
      ),
    );
  }
}
