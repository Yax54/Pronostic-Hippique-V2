// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 3 / É8 — COMPOSANTS COMMUNS : LES DEUX PRONOSTICS
// ═══════════════════════════════════════════════════════════════════════════
///
///  Ce fichier contient les composants RÉUTILISABLES exigés par §25 :
///   • [LignePronosticView] — UNE ligne de pronostic (IA initiale, ou IA + PMU) ;
///   • [DoublePronosticView] — les DEUX lignes, plus l'état temporel.
///
///  ── CE QUE CES COMPOSANTS NE FONT PAS ────────────────────────────────────
///
///  §26 : « La présentation graphique ne doit contenir aucune nouvelle règle
///  métier de calcul des pronostics. » Ces widgets ne calculent AUCUN score,
///  ne réordonnent AUCUN classement, ne réattribuent AUCUNE aura. Ils affichent
///  un [`ProjectionPronostics`] déjà entièrement construit par
///  `ProjectionPronosticsService` — la SOURCE UNIQUE.
///
///  Conséquence directe : deux écrans qui affichent la même course ne peuvent
///  pas présenter deux classements différents, puisqu'ils lisent le même
///  service.
///
///  ⚠️ ARB-51 : aucune variante orange. Les seules couleurs d'aura sont celles
///     de [CouleursAura], qui n'en produit pas.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter/material.dart';

import '../../services/projection_pronostics_pmu.dart';
import 'aura_cheval.dart';
import 'fenetre_explication_aura.dart';

// ═══════════════════════════════════════════════════════════════════════════
//  1. UNE LIGNE DE PRONOSTIC
// ═══════════════════════════════════════════════════════════════════════════

/// Affiche UNE ligne de pronostic : son en-tête, sa sélection, et — pour la
/// ligne IA + PMU — les auras et le commentaire d'état.
///
/// [afficherAuras] distingue les deux lignes : §17 exige que les auras ne
/// concernent **que** la ligne IA + PMU. La ligne IA initiale est donc rendue
/// avec `afficherAuras: false`, et ses partants ne portent d'ailleurs aucune
/// aura (le service le garantit).
class LignePronosticView extends StatelessWidget {
  const LignePronosticView({
    super.key,
    required this.ligne,
    this.afficherAuras = false,
    this.onChevalTape,
    this.taillePastille = 34,
  });

  final LignePronostic ligne;
  final bool afficherAuras;

  /// Appelé au clic sur un cheval. `null` ⇒ non cliquable.
  final void Function(PartantPronostic partant)? onChevalTape;

  final double taillePastille;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                ligne.entete,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (ligne.selection.isNotEmpty)
              Text(
                '${ligne.selection.length} chevaux',
                style: theme.textTheme.bodySmall,
              ),
          ],
        ),
        const SizedBox(height: 8),
        //   La sélection est extraite du classement COMPLET par le service.
        //   Ce widget ne la recalcule pas et n'y ajoute rien.
        Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            for (final PartantPronostic p in ligne.selection)
              _ChevalLigne(
                partant: p,
                afficherAura: afficherAuras,
                taillePastille: taillePastille,
                onTape: onChevalTape == null ? null : () => onChevalTape!(p),
              ),
          ],
        ),
        if (ligne.commentaire != null) ...<Widget>[
          const SizedBox(height: 8),
          Text(
            ligne.commentaire!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

class _ChevalLigne extends StatelessWidget {
  const _ChevalLigne({
    required this.partant,
    required this.afficherAura,
    required this.taillePastille,
    this.onTape,
  });

  final PartantPronostic partant;
  final bool afficherAura;
  final double taillePastille;
  final VoidCallback? onTape;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    //   §17 : une aura ne s'affiche QUE sur la ligne IA + PMU.
    final Aura aura = afficherAura ? partant.aura : Aura.aucune;
    final CouleursAura c = CouleursAura.pour(aura, theme.brightness);

    final Widget contenu = Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        PastilleNumeroAura(
          numero: partant.numero,
          aura: aura,
          taille: taillePastille,
        ),
        const SizedBox(height: 3),
        //   Le rang est celui du CLASSEMENT COMPLET, jamais la position dans
        //   la sélection : c'est ce qui rend l'entrée d'un 13ᵉ vérifiable.
        Text(
          '${partant.rang}ᵉ',
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        if (aura != Aura.aucune)
          Text(
            libelleAura(aura),
            style: theme.textTheme.labelSmall?.copyWith(
              color: c.libelle,
              fontWeight: FontWeight.w700,
            ),
          ),
      ],
    );

    if (onTape == null) return contenu;

    return Semantics(
      button: true,
      label: 'Cheval ${partant.numero}, rang ${partant.rang}'
          '${aura == Aura.aucune ? '' : ', ${libelleAura(aura)}'}',
      child: InkWell(
        onTap: onTape,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: contenu,
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
//  2. LES DEUX LIGNES
// ═══════════════════════════════════════════════════════════════════════════

/// Affiche les DEUX pronostics d'une course, dans l'ordre contractuel :
///   1. **Pronostic IA** — authentique et immuable (§4) ;
///   2. **Pronostic IA + PMU** — évolutif jusqu'à T−10, verrouillé ensuite (§5).
///
/// ⚠️ Les deux lignes peuvent être PARFAITEMENT IDENTIQUES : c'est un résultat
///    normal, pas un défaut (§2.5, précision fondamentale). Le widget ne force
///    aucune différence. Il l'annonce explicitement quand c'est le cas, pour
///    qu'un lecteur ne prenne pas une égalité pour un bug d'affichage.
class DoublePronosticView extends StatelessWidget {
  const DoublePronosticView({
    super.key,
    required this.projection,
    required this.cleIdentite,
    this.taillePastille = 34,
    this.onExpliquer,
    this.sousLigneInitiale,
  });

  final ProjectionPronostics projection;

  /// Clé d'identité de la course, transmise à la fenêtre explicative. Le
  /// service la relit ; le widget ne la déduit pas du classement.
  final String cleIdentite;

  final double taillePastille;

  /// Ouvre la fenêtre explicative d'un cheval. Par défaut :
  /// [FenetreExplicationAura.ouvrir].
  final Future<void> Function(BuildContext context, String numero)? onExpliquer;

  /// ★ AFFICHAGE UNIFIÉ DES PROBABILITÉS — §4, §6, §9.
  ///
  /// Rend un contenu SOUS LA LIGNE 1 (le pronostic IA initial), et AU-DESSUS
  /// de la ligne 2. C'est exactement la place que la maquette validée assigne
  /// à « Réussite du pari » et à « Détails IA ⌄ ».
  ///
  /// ⚠️ `null` ⇒ rien n'est rendu : ce composant reste utilisable tel quel
  ///    par un appelant qui ne fournit pas de course.
  /// ⚠️ Le contenu est fourni par l'appelant, qui seul connaît la COURSE :
  ///    `DoublePronosticView` ne fabrique aucune probabilité.
  final Widget? sousLigneInitiale;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    final Future<void> Function(BuildContext, String) ouvrir =
        onExpliquer ??
            (BuildContext ctx, String numero) =>
                FenetreExplicationAura.ouvrir(ctx, cleIdentite, numero);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        // ── LIGNE 1 — IA INITIALE, jamais modifiée par l'état B ────────────
        LignePronosticView(
          ligne: projection.ligneInitiale,
          afficherAuras: false,
          taillePastille: taillePastille,
          onChevalTape: (PartantPronostic p) => ouvrir(context, p.numero),
        ),

        //   ★ §4 : la ligne « Réussite du pari » et le bouton « Détails IA ⌄ »
        //     viennent SOUS la ligne 1 et AVANT la ligne 2. Un seul panneau
        //     pour tout le ticket (§9).
        if (sousLigneInitiale != null) ...<Widget>[
          const SizedBox(height: 6),
          sousLigneInitiale!,
        ],

        const SizedBox(height: 14),
        Divider(color: theme.colorScheme.outlineVariant, height: 1),
        const SizedBox(height: 14),

        // ── LIGNE 2 — IA + PMU, avec auras et état temporel ────────────────
        LignePronosticView(
          ligne: projection.lignePmu,
          afficherAuras: true,
          taillePastille: taillePastille,
          onChevalTape: (PartantPronostic p) => ouvrir(context, p.numero),
        ),

        const SizedBox(height: 10),
        _EtatTemporel(projection: projection),

        if (projection.identique &&
            projection.situation != null &&
            projection.avertissements.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Aucune évolution : les deux pronostics sont identiques.',
              style: theme.textTheme.bodySmall?.copyWith(
                fontStyle: FontStyle.italic,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),

        if (projection.avertissements.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            //   §26 : les réserves sont PUBLIÉES, jamais absorbées.
            child: Text(
              projection.avertissements.join(' · '),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }
}

/// L'état temporel de la ligne 2 : verrouillé ou non, et à quel instant.
class _EtatTemporel extends StatelessWidget {
  const _EtatTemporel({required this.projection});

  final ProjectionPronostics projection;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool verrouille = projection.verrouille;

    return Row(
      children: <Widget>[
        Icon(
          verrouille ? Icons.lock_outline : Icons.schedule,
          size: 14,
          color: theme.colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: 5),
        Expanded(
          child: Text(
            verrouille
                ? 'Pronostic IA + PMU verrouillé à T−10'
                : 'Pronostic IA + PMU susceptible d\'évoluer jusqu\'à T−10',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}
