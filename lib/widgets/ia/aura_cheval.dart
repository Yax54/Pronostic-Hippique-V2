// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 3 / É8 — COMPOSANTS COMMUNS : HALO D'AURA
// ═══════════════════════════════════════════════════════════════════════════
///
///  §17 — PRÉSENTATION GRAPHIQUE DES AURAS
///  ─────────────────────────────────────
///   • lumineuse, facilement identifiable, suffisamment visible ;
///   • adaptée aux THÈMES CLAIR et SOMBRE ;
///   • cohérente dans tous les écrans, à toutes les tailles ;
///   • lisible lorsque PLUSIEURS chevaux côte à côte portent une aura ;
///   • halo lumineux AUTOUR DU NUMÉRO ;
///   • la couleur du numéro n'est pas modifiée inutilement, les textes ne
///     deviennent pas moins lisibles, un halo ne masque pas un voisin ;
///   • aucun clignotement agressif.
///
///  ⚠️ ARB-51 : il n'existe **que deux** auras colorées — jaune et rouge.
///     Aucune variante orange ne doit subsister. Ce fichier n'en produit
///     aucune, et `Aura` ne peut pas en exprimer.
///
///  ⚠️ §26 : ce fichier ne contient AUCUNE règle métier. Il traduit une
///     [`Aura`] déjà attribuée en pixels. Aucun score, aucun rang, aucune
///     cause n'est recalculé ici.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter/material.dart';

import '../../services/projection_pronostics_pmu.dart' show Aura;

// ═══════════════════════════════════════════════════════════════════════════
//  1. COULEURS DES AURAS — une seule source de vérité
// ═══════════════════════════════════════════════════════════════════════════

/// Couleurs des auras, distinctes par mode d'affichage.
///
/// ⚠️ La teinte de base est la MÊME dans les deux thèmes ; seule la LUMINOSITÉ
///    change, parce qu'un jaune saturé sur fond clair devient illisible
///    (§17 : « Ne pas rendre les textes moins lisibles »). Les valeurs du
///    thème sombre sont plus claires et plus lumineuses, celles du thème clair
///    plus profondes.
class CouleursAura {
  const CouleursAura({
    required this.coeur,
    required this.halo,
    required this.libelle,
  });

  /// Couleur du liseré porté par la pastille du numéro.
  final Color coeur;

  /// Couleur du halo diffus. Toujours plus transparente que [coeur].
  final Color halo;

  /// Couleur du texte du libellé (`« Amélioration »`, `« Dégradation »`).
  final Color libelle;

  /// Les couleurs de l'aura [a] pour le thème [brightness].
  ///
  /// `Aura.aucune` rend les couleurs neutres : aucun halo n'est dessiné.
  static CouleursAura pour(Aura a, Brightness brightness) {
    final bool sombre = brightness == Brightness.dark;
    switch (a) {
      case Aura.jaune:
        return sombre
            ? const CouleursAura(
                coeur: Color(0xFFFFE24A),
                halo: Color(0x66FFE24A),
                libelle: Color(0xFFFFE98A),
              )
            : const CouleursAura(
                coeur: Color(0xFFB8860B),
                halo: Color(0x55C99A10),
                libelle: Color(0xFF8A6508),
              );
      case Aura.rouge:
        return sombre
            ? const CouleursAura(
                coeur: Color(0xFFFF5A6E),
                halo: Color(0x66FF5A6E),
                libelle: Color(0xFFFF8A97),
              )
            : const CouleursAura(
                coeur: Color(0xFFC62828),
                halo: Color(0x55D32F2F),
                libelle: Color(0xFFA01818),
              );
      case Aura.aucune:
        return sombre
            ? const CouleursAura(
                coeur: Color(0xFFB0BEC5),
                halo: Color(0x00000000),
                libelle: Color(0xFFB0BEC5),
              )
            : const CouleursAura(
                coeur: Color(0xFF607D8B),
                halo: Color(0x00000000),
                libelle: Color(0xFF546E7A),
              );
    }
  }
}

/// Le libellé humain d'une aura (§17 : « facilement identifiable »).
///
/// ⚠️ Un libellé n'est PAS une justification. La justification complète est
///    donnée par la fenêtre explicative (§19) à partir de `MotifAura`. Ce
///    texte ne fait que nommer la couleur.
String libelleAura(Aura a) {
  switch (a) {
    case Aura.jaune:
      return 'Amélioration';
    case Aura.rouge:
      return 'Dégradation';
    case Aura.aucune:
      return '';
  }
}

// ═══════════════════════════════════════════════════════════════════════════
//  2. LA PASTILLE DE NUMÉRO AVEC HALO
// ═══════════════════════════════════════════════════════════════════════════

/// Le numéro d'un cheval, entouré d'un halo si une aura lui est attribuée.
///
/// ⚠️ Le halo est **autour** de la pastille, jamais sur le chiffre : le
///    numéro conserve sa couleur de texte, donc sa lisibilité (§17).
///    Aucune animation : pas de clignotement agressif, et aucune reconstruction
///    graphique inutile lorsque plusieurs auras sont affichées côte à côte.
class PastilleNumeroAura extends StatelessWidget {
  const PastilleNumeroAura({
    super.key,
    required this.numero,
    this.aura = Aura.aucune,
    this.taille = 34,
    this.couleurFond,
    this.couleurTexte,
  });

  final String numero;
  final Aura aura;
  final double taille;
  final Color? couleurFond;
  final Color? couleurTexte;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final CouleursAura c = CouleursAura.pour(aura, theme.brightness);
    final bool aUneAura = aura != Aura.aucune;

    final large = MediaQuery.textScalerOf(context).scale(taille * .42) / .42;
    final diametre = large > taille ? large : taille;
    final Widget pastille = Container(
      width: diametre,
      height: diametre,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: couleurFond ?? theme.colorScheme.surfaceContainerHighest,
        border: Border.all(
          color: aUneAura ? c.coeur : theme.colorScheme.outlineVariant,
          width: aUneAura ? 2.0 : 1.0,
        ),
      ),
      child: Text(
        numero,
        style: TextStyle(
          color: couleurTexte ?? theme.colorScheme.onSurface,
          fontSize: taille * 0.42,
          fontWeight: FontWeight.w800,
        ),
      ),
    );

    if (!aUneAura) return pastille;

    //   Le halo est une OMBRE PORTÉE, pas un second cercle plus grand : il ne
    //   participe pas à la mise en page et ne peut donc pas décaler ni masquer
    //   une pastille voisine (§17).
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: <BoxShadow>[
          BoxShadow(color: c.halo, blurRadius: taille * 0.42, spreadRadius: 2),
          BoxShadow(color: c.halo, blurRadius: taille * 0.16, spreadRadius: 1),
        ],
      ),
      child: pastille,
    );
  }
}
