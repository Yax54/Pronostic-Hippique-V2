// ═══════════════════════════════════════════════════════════════════════════
//  ★ BLOC 3 / LOT 3 — A06 : LA CATÉGORIE DE CONFIANCE, SOURCE UNIQUE
//
//  ── DÉFAUT MESURÉ AVANT CORRECTION ─────────────────────────────────────────
//
//  `home_screen.dart` recopiait les seuils 80 / 65 / 50 dans QUATRE endroits
//  distincts :
//
//      l. 2045  confianceColor  … confiance >= 80 ? … : >= 65 ? … : >= 50 …
//      l. 2052  confianceLabel  … 'FORTE' / 'BONNE' / 'MOY.' / 'FAIBLE'
//      l. 2334  confianceColor  … score >= 80 ? …        (même échelle)
//      l. 2341  confianceLabel  … score >= 80 ? …        (même échelle)
//      l. 2854  _iaBadge(score) … score >= 80 ? … : >= 65 ? … : >= 50 …
//      l. 2892  _confianceBadgeHome(confiance) … >= 80 / >= 65 / >= 50
//
//  Quatre copies de la MÊME échelle, avec des libellés qui divergeaient
//  (`FORTE` contre `🔥 FORTE`, `HAUTE` ailleurs). Corriger un seuil dans l'une
//  ne corrigeait pas les autres : deux badges pouvaient qualifier le MÊME
//  nombre différemment.
//
//  ── CE QUE FAIT CE FICHIER, ET RIEN DE PLUS ────────────────────────────────
//
//  Une fonction de LECTURE, sans état, qui rend la catégorie d'une mesure
//  bornée [0,100] : sa COULEUR et son LIBELLÉ, lus ensemble pour qu'ils ne
//  puissent plus diverger.
//
//  ⚠️ AUCUN SEUIL N'EST MODIFIÉ. Les bornes 80 / 65 / 50 sont celles qui
//     étaient déjà écrites dans l'accueil, à l'identique. Ce fichier ne fait
//     que NOMMER la table qui existait en quatre exemplaires. Aucun score n'est
//     recalculé, aucune mesure n'est inventée : la fonction reçoit la valeur
//     déjà produite par la production.
//
//  ⚠️ ORDRE DE GRANDEUR D'ORIGINE DE VOLONTAIREMENT NEUTRE : quand la mesure
//     n'est pas établie, `categoriePourMesure` rend `null` — l'appelant garde
//     son état particulier (« IA en calcul… », « — »). Une absence de mesure
//     n'est jamais assimilée à « FAIBLE ».
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter/painting.dart';

/// Catégorie d'une mesure bornée [0,100] : « FAIBLE » / « MOY. » / « BONNE » /
/// « FORTE ». La COULEUR et le LIBELLÉ sont produits ENSEMBLE par la même
/// branche, ce qui rend leur divergence impossible.
class CategorieConfiance {
  const CategorieConfiance({required this.libelle, required this.couleur});

  final String libelle;
  final Color couleur;

  /// Bornes historiques de l'accueil — valeurs INCHANGÉES.
  static const double seuilFaible = 50;
  static const double seuilMoyenne = 65;
  static const double seuilForte = 80;

  static const CategorieConfiance forte =
      CategorieConfiance(libelle: 'FORTE', couleur: Color(0xFF00E676));
  static const CategorieConfiance bonne =
      CategorieConfiance(libelle: 'BONNE', couleur: Color(0xFFFFEA00));
  static const CategorieConfiance moyenne =
      CategorieConfiance(libelle: 'MOY.', couleur: Color(0xFFFF6D00));
  static const CategorieConfiance faible =
      CategorieConfiance(libelle: 'FAIBLE', couleur: Color(0xFFFF1744));
}

/// Catégorie pour une mesure [0,100] DÉJÀ ÉTABLIE.
///
/// Rend `null` pour une mesure non établie (`double.isNaN` ou `<= 0`) : c'est
/// une ABSENCE, jamais une catégorie. L'appelant conserve alors son propre état
/// (par exemple « IA en calcul… »).
///
/// Les bornes sont INCLUSIVES par le bas : `80` est « FORTE », `79.999…` est
/// « BONNE ». C'est exactement le comportement des quatre copies remplacées.
CategorieConfiance? categoriePourMesure(double? mesure) {
  if (mesure == null || mesure.isNaN || mesure <= 0) return null;
  if (mesure >= CategorieConfiance.seuilForte) return CategorieConfiance.forte;
  if (mesure >= CategorieConfiance.seuilMoyenne) return CategorieConfiance.bonne;
  if (mesure >= CategorieConfiance.seuilFaible) {
    return CategorieConfiance.moyenne;
  }
  return CategorieConfiance.faible;
}

/// Couleur seule d'une mesure, pour les sites qui n'affichent pas de libellé.
Color? couleurPourMesure(double? mesure) => categoriePourMesure(mesure)?.couleur;
