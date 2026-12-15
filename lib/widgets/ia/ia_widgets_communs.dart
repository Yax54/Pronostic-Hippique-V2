import 'package:flutter/material.dart';

/// Widget utilitaire partagé entre les onglets de IaPerformanceScreen.
/// Extrait lors du découpage v9.90 — un seul endroit à modifier si le style change.

Widget iaSectionTitle(String title) {
  return Text(
    title,
    style: const TextStyle(
      color: Colors.white,
      fontSize: 15,
      fontWeight: FontWeight.bold,
    ),
  );
}

// ══════════════════════════════════════════════════════════════════════════
//  ★ PC-15 / BL2-A17 — RÈGLE DIAGNOSTIQUE COMMUNE « UTILITÉ D'UN CRITÈRE »
//
//  AVANT : deux onglets diagnostiquaient le MÊME objet — l'écart de score
//  moyen d'un critère entre les chevaux du top 3 et ceux hors du top 5 —
//  avec deux jeux de règles :
//    • `ia_tab_audit.dart`      comparait `delta > 8.0` puis `delta > 4.0` ;
//    • `ia_tab_discipline.dart` comparait `delta >= 8.0` puis `delta >= 4.0`.
//  Un critère dont le delta valait EXACTEMENT 8,0 (ou 4,0) était donc classé
//  « Utile » ici et « Très utile » là. Les mêmes données produisaient deux
//  diagnostics différents.
//
//  Désormais : une seule fonction, ici, appelée par les deux onglets.
//
//  ⚠️ Ce sont des SEUILS D'AFFICHAGE DIAGNOSTIQUE, pas les seuils décisionnels
//     protégés de l'IA (aucun poids, aucun seuil d'apprentissage, aucun
//     critère de décision n'est touché). Aucune nouvelle valeur n'a été
//     choisie : les quatre nombres existaient déjà dans les deux onglets
//     (8.0 / 4.0 / 1.5 / −1.5) — c'est leur COMPARAISON qui divergeait.
//     La convention retenue est `>=`, la plus permissive, afin qu'aucun
//     critère ne bascule vers une catégorie inférieure au passage.
//
//  ℹ️ DIFFÉRENCE LÉGITIME PRÉSERVÉE — Les deux onglets n'excluent PAS les
//     mêmes critères, et c'est voulu car ils ne servent pas le même objectif :
//       • `ia_tab_audit.dart`   diagnostique TOUS les critères, y compris les
//         critères morts — c'est précisément son objet (onglet « Audit ») ;
//       • `ia_tab_discipline.dart` restreint son tableau aux critères VIVANTS
//         (≥ 30 valeurs mesurées et σ ≥ 2.0) car il enchaîne sur des
//         corrélations de Pearson, non définies sur un critère constant.
//     Ces exclusions ne sont donc PAS unifiées : elles ne mesurent pas le
//     même objet. Seule la CLASSIFICATION d'un delta identique est unifiée.
// ══════════════════════════════════════════════════════════════════════════

/// Seuil d'affichage « très utile » (existant, inchangé : 8.0).
const double kSeuilDiagnosticTresUtile = 8.0;

/// Seuil d'affichage « utile » (existant, inchangé : 4.0).
const double kSeuilDiagnosticUtile = 4.0;

/// Seuil d'affichage « léger signal » (existant, inchangé : 1.5).
const double kSeuilDiagnosticLegerSignal = 1.5;

/// Seuil d'affichage « neutre » (existant, inchangé : −1.5).
const double kSeuilDiagnosticNeutre = -1.5;

/// Libellé de diagnostic d'utilité d'un critère, POUR TOUS LES ONGLETS.
/// Cinq paliers — mêmes libellés que les deux onglets avant unification.
String iaDiagnosticUtiliteCritere(double delta) {
  if (delta >= kSeuilDiagnosticTresUtile)   return 'Très utile';
  if (delta >= kSeuilDiagnosticUtile)       return 'Utile';
  if (delta >= kSeuilDiagnosticLegerSignal) return 'Léger signal';
  if (delta >  kSeuilDiagnosticNeutre)      return 'Neutre';
  return 'Trompeur ?';
}

/// Couleur associée au diagnostic d'utilité — même règle que ci-dessus.
Color iaCouleurDiagnosticUtiliteCritere(double delta) {
  if (delta >= kSeuilDiagnosticTresUtile)   return const Color(0xFF00E676);
  if (delta >= kSeuilDiagnosticUtile)       return const Color(0xFF2196F3);
  if (delta >= kSeuilDiagnosticLegerSignal) return const Color(0xFFFF6D00);
  if (delta >  kSeuilDiagnosticNeutre)      return Colors.white38;
  return const Color(0xFFEF5350);
}
