import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../main.dart' show NavigationNotifier; // ★ Fix navigation En attente
import '../../providers/pmu_provider.dart';
import '../../models/pmu_models.dart';

import '../../utils/format_euros.dart';

import 'profile_common_widgets.dart';
import '../../services/data_refresh_service.dart';   // ★ A15 — état d'acquisition
import '../../services/zone_turf_service.dart' show IssueChargement; // ★ A15

// Onglet Stats du ProfileScreen

class ProfileStatsTab extends StatelessWidget {
  final PmuProvider provider;
  final DateTime? dateDebut;
  final DateTime? dateFin;
  final List<UserPrediction> allFiltered;
  final double gainsNet;
  final double miseTotal;
  final int nbGagnes;
  final int nbPerdus;
  final int nbAttente;
  final double taux;
  final VoidCallback onPickDate;
  final VoidCallback onResetDate;

  const ProfileStatsTab({super.key, 
    required this.provider,
    required this.dateDebut,
    required this.dateFin,
    required this.allFiltered,
    required this.gainsNet,
    required this.miseTotal,
    required this.nbGagnes,
    required this.nbPerdus,
    required this.nbAttente,
    required this.taux,
    required this.onPickDate,
    required this.onResetDate,
  });

  @override
  Widget build(BuildContext context) {
    final gainsNetsAll = provider.totalGainsNet;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // ── Bannière totaux depuis le début ──────────────────────────────────
        ProfileTotauxCard(
          gainsNet: gainsNetsAll,
          miseTotal: provider.totalMise,
          totalGagnes: provider.totalGagnes,
          totalPerdu: provider.totalPerdu,
          totalRemboursements: provider.totalRemboursements,
          totalPreds: provider.totalPredictions,
        ),

        const SizedBox(height: 14),

        // ── Filtre de dates ──────────────────────────────────────────────────
        ProfileDateFilterBar(
          dateDebut: dateDebut,
          dateFin: dateFin,
          onPickDate: onPickDate,
          onReset: onResetDate,
        ),

        const SizedBox(height: 14),

        // ── Titre période ─────────────────────────────────────────────────────
        Text(
          dateDebut == null
              ? 'Toutes les périodes (${allFiltered.length} paris)'
              : '${allFiltered.length} paris — ${_fmt(dateDebut!)} → ${_fmt(dateFin!)}',
          style: const TextStyle(color: Colors.white54, fontSize: 14),
        ),
        const SizedBox(height: 10),

        // ── Grille de stats ───────────────────────────────────────────────────
        ProfileStatsGrid(
          nbGagnes: nbGagnes,
          nbPerdus: nbPerdus,
          nbAttente: nbAttente,
          taux: taux,
          gainsNet: gainsNet,
          miseTotal: miseTotal,
        ),

        const SizedBox(height: 14),

        // ── Barre de progression victoires + ventilation par type de pari ─────
        if (allFiltered.isNotEmpty) ProfileProgressBar(nbGagnes: nbGagnes, nbPerdus: nbPerdus, nbAttente: nbAttente, allFiltered: allFiltered),

        const SizedBox(height: 14),

        // ── Connexion PMU ─────────────────────────────────────────────────────
        ProfileApiStatusCard(provider: provider),
      ]),
    );
  }

  String _fmt(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
}

// ══════════════════════════════════════════════════════════════════════════════
//  Onglet HISTORIQUE
// ══════════════════════════════════════════════════════════════════════════════

class ProfileTotauxCard extends StatelessWidget {
  final double gainsNet;
  final double miseTotal;
  final double totalGagnes;
  final double totalPerdu;
  final int totalPreds;

  /// ★ CHANTIER 1/3 — montant total des mises RESTITUÉES (remboursements).
  ///
  /// Statistique FINANCIÈRE distincte des gains et des pertes. Défaut `0.0`
  /// pour que tout appelant existant compile et affiche exactement comme
  /// avant : sans remboursement, la carte ne change pas d'un caractère.
  final double totalRemboursements;

  const ProfileTotauxCard({super.key, 
    required this.gainsNet,
    required this.miseTotal,
    required this.totalGagnes,
    required this.totalPerdu,
    required this.totalPreds,
    this.totalRemboursements = 0.0,
  });

  @override
  Widget build(BuildContext context) {
    final isPositif = gainsNet >= 0;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isPositif
              ? [const Color(0xFF1B5E20), const Color(0xFF0D2A4A)]
              : [const Color(0xFF7F1919), const Color(0xFF3D0D0D)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isPositif ? const Color(0xFF4CAF7D) : const Color(0xFFEF5350),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: (isPositif ? const Color(0xFF4CAF7D) : const Color(0xFFEF5350)).withValues(alpha: 0.15),
            blurRadius: 12,
          ),
        ],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.account_balance_wallet,
              color: isPositif ? const Color(0xFFFFD700) : const Color(0xFFEF9A9A), size: 20),
          const SizedBox(width: 8),
          const Text('TOTAL DEPUIS LE DÉBUT',
              style: TextStyle(color: Colors.white70, fontSize: 14, fontWeight: FontWeight.bold,
                  letterSpacing: 0.5)),
        ]),
        const SizedBox(height: 10),

        // Gains net en grand
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(
            '${isPositif ? '+' : ''}${gainsNet.toStringAsFixed(2)} €',
            style: TextStyle(
              color: isPositif ? const Color(0xFF69F0AE) : const Color(0xFFFF5252),
              fontSize: 36,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(width: 8),
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              'gains nets',
              style: TextStyle(color: Colors.white.withValues(alpha: 0.5), fontSize: 13),
            ),
          ),
        ]),

        const SizedBox(height: 12),

        // Détails en 3 colonnes
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          ProfileMiniStat(
            label: 'Total misé',
            value: '${miseTotal.toStringAsFixed(0)} €',
            color: Colors.white70,
            icon: Icons.payments_outlined,
          ),
          ProfileMiniStat(
            label: 'Gains bruts',
            value: '${fmtEuros(totalGagnes)} €',
            color: const Color(0xFF4CAF7D),
            icon: Icons.trending_up,
          ),
          ProfileMiniStat(
            label: 'Pertes',
            value: '-${fmtEuros(totalPerdu)} €',
            color: const Color(0xFFEF5350),
            icon: Icons.trending_down,
          ),
        ]),

        // ★ CHANTIER 1/3 — LE REMBOURSEMENT, STATISTIQUE FINANCIÈRE DISTINCTE.
        //
        //   Rendue UNIQUEMENT si un remboursement officiel est établi : sans
        //   remboursement, la carte est identique à l'historique.
        //
        //   Elle ne peut pas être confondue avec « Gains bruts » (retours
        //   encaissés) ni avec « Pertes » : c'est une restitution de mise.
        //   C'est aussi ce qui rend lisible la correction de `totalPerdu`, qui
        //   ne compte plus une mise rendue comme une perte.
        //
        //   AUCUNE statistique d'IA n'est alimentée ici : c'est de la
        //   comptabilité d'affichage.
        if (totalRemboursements > 0) ...[
          const SizedBox(height: 10),
          ProfileMiniStat(
            label: 'Remboursements',
            value: '${fmtEuros(totalRemboursements)} €',
            color: const Color(0xFF81D4FA),
            icon: Icons.undo_outlined,
          ),
        ],
      ]),
    );
  }
}

class ProfileMiniStat extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final IconData icon;

  const ProfileMiniStat({super.key, required this.label, required this.value, required this.color, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Icon(icon, color: color, size: 12),
        const SizedBox(width: 4),
        Text(label, style: TextStyle(color: color.withValues(alpha: 0.7), fontSize: 13)),
      ]),
      Text(value,
          style: TextStyle(color: color, fontSize: 16, fontWeight: FontWeight.bold)),
    ]);
  }
}

// ─── Barre filtre de dates ─────────────────────────────────────────────────────
class ProfileStatsGrid extends StatelessWidget {
  final int nbGagnes;
  final int nbPerdus;
  final int nbAttente;
  final double taux;
  final double gainsNet;
  final double miseTotal;

  const ProfileStatsGrid({super.key, 
    required this.nbGagnes,
    required this.nbPerdus,
    required this.nbAttente,
    required this.taux,
    required this.gainsNet,
    required this.miseTotal,
  });

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: 3,
      crossAxisSpacing: 10,
      mainAxisSpacing: 10,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      childAspectRatio: 1.1,
      children: [
        ProfileStatCell(
          label: 'Gagnés',
          value: '$nbGagnes',
          color: const Color(0xFF4CAF7D),
          icon: Icons.check_circle,
        ),
        ProfileStatCell(
          label: 'Perdus',
          value: '$nbPerdus',
          color: const Color(0xFFEF5350),
          icon: Icons.cancel,
        ),
        ProfileStatCell(
          label: 'En attente',
          value: '$nbAttente',
          color: const Color(0xFFFFB74D),
          icon: Icons.watch_later,
          // ★ Fix : tap → ouvre directement l'onglet Mes Paris
          // ★ v9.92 : navigue vers Mes Paris onglet Suivi (index 1)
          onTap: nbAttente > 0 ? () {
            context.read<NavigationNotifier>().requestMesParisSuivi();
          } : null,
        ),
        ProfileStatCell(
          label: 'Taux réussite',
          value: '${taux.toStringAsFixed(0)}%',
          color: const Color(0xFF64B5F6),
          icon: Icons.percent,
        ),
        ProfileStatCell(
          label: 'Gains nets',
          value: '${gainsNet >= 0 ? '+' : ''}${fmtEuros(gainsNet)}€',
          color: gainsNet >= 0 ? const Color(0xFF69F0AE) : const Color(0xFFEF5350),
          icon: Icons.account_balance_wallet,
        ),
        ProfileStatCell(
          label: 'Total misé',
          value: '${miseTotal.toStringAsFixed(0)}€',
          color: Colors.white70,
          icon: Icons.payments,
        ),
      ],
    );
  }
}

class ProfileStatCell extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final IconData icon;
  final VoidCallback? onTap; // ★ Fix : navigation optionnelle au tap

  const ProfileStatCell({super.key, 
    required this.label,
    required this.value,
    required this.color,
    required this.icon,
    this.onTap, // ★
  });

  @override
  Widget build(BuildContext context) {
    final widget = Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: onTap != null ? 0.6 : 0.3),
            width: onTap != null ? 1.5 : 1),
      ),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(height: 6),
        Text(value,
            style: TextStyle(color: color, fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 2),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text(label,
              style: const TextStyle(color: Colors.white38, fontSize: 14),
              textAlign: TextAlign.center),
          if (onTap != null) ...[
            const SizedBox(width: 3),
            Icon(Icons.arrow_forward_ios, color: color.withValues(alpha: 0.6), size: 10),
          ],
        ]),
      ]),
    );
    if (onTap != null) {
      return GestureDetector(onTap: onTap, child: widget);
    }
    return widget;
  }
}

// ─── Barre de progression ──────────────────────────────────────────────────────
class ProfileProgressBar extends StatelessWidget {
  final int nbGagnes;
  final int nbPerdus;
  final int nbAttente;
  final List<UserPrediction> allFiltered;

  const ProfileProgressBar({super.key, 
    required this.nbGagnes,
    required this.nbPerdus,
    required this.nbAttente,
    required this.allFiltered,
  });

  /// Couleur par type de pari
  static Color _couleurType(String type) {
    final t = type.toLowerCase();
    if (t.contains('quinté'))  return const Color(0xFF9C27B0);
    if (t.contains('quarté'))  return const Color(0xFF2196F3);
    if (t.contains('tiercé'))  return const Color(0xFF00BCD4);
    if (t.contains('couplé'))  return const Color(0xFFFF9800);
    if (t.contains('gagnant')) return const Color(0xFF4CAF7D);
    if (t.contains('placé'))   return const Color(0xFF8BC34A);
    return const Color(0xFF607D8B);
  }

  /// Emoji par type de pari
  static String _emojiType(String type) {
    final t = type.toLowerCase();
    if (t.contains('quinté'))  return '🏆';
    if (t.contains('quarté'))  return '🥇';
    if (t.contains('tiercé'))  return '🎯';
    if (t.contains('couplé'))  return '🔗';
    if (t.contains('gagnant')) return '✅';
    if (t.contains('placé'))   return '📍';
    return '🎲';
  }

  @override
  Widget build(BuildContext context) {
    final total = nbGagnes + nbPerdus + nbAttente;
    if (total == 0) return const SizedBox.shrink();

    final pGagne = nbGagnes / total;
    final pPerdu = nbPerdus / total;

    // ── Ventilation par type de pari ─────────────────────────────────────────
    final Map<String, int> parType = {};
    for (final p in allFiltered) {
      final t = p.typePari.trim().isEmpty ? 'Autre' : p.typePari.trim();
      parType[t] = (parType[t] ?? 0) + 1;
    }
    // Trier par ordre préférentiel puis par count décroissant
    const ordre = ['Quinté+', 'Quarté+', 'Tiercé', 'Tiercé Ordre', 'Tiercé Désordre',
                   'Couplé Gagnant', 'Couplé Placé', 'Simple Gagnant', 'Simple Placé'];
    final entries = parType.entries.toList()
      ..sort((a, b) {
        final iA = ordre.indexWhere((o) => a.key.toLowerCase().contains(o.toLowerCase()));
        final iB = ordre.indexWhere((o) => b.key.toLowerCase().contains(o.toLowerCase()));
        if (iA != -1 && iB != -1) return iA.compareTo(iB);
        if (iA != -1) return -1;
        if (iB != -1) return 1;
        return b.value.compareTo(a.value);
      });

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      // ─ Titre ─
      const Text('Répartition des paris',
          style: TextStyle(color: Colors.white54, fontSize: 14, fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),

      // ─ Barre résultats (Gagnés / Perdus / En attente) ─
      ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          height: 12,
          child: Row(children: [
            if (pGagne > 0)
              Expanded(
                flex: (pGagne * 100).round(),
                child: Container(color: const Color(0xFF4CAF7D)),
              ),
            if (pPerdu > 0)
              Expanded(
                flex: (pPerdu * 100).round(),
                child: Container(color: const Color(0xFFEF5350)),
              ),
            if (nbAttente > 0)
              Expanded(
                flex: (nbAttente * 100 / total).round(),
                child: Container(color: const Color(0xFFFFB74D).withValues(alpha: 0.5)),
              ),
          ]),
        ),
      ),
      const SizedBox(height: 6),
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        ProfileLegendDot(color: const Color(0xFF4CAF7D), label: 'Gagnés ($nbGagnes)'),
        ProfileLegendDot(color: const Color(0xFFEF5350), label: 'Perdus ($nbPerdus)'),
        ProfileLegendDot(color: const Color(0xFFFFB74D), label: 'Attente ($nbAttente)'),
      ]),

      // ─ Ventilation par type de pari ─
      if (entries.isNotEmpty) ...[
        const SizedBox(height: 16),
        const Text('Types de paris joués',
            style: TextStyle(color: Colors.white54, fontSize: 14, fontWeight: FontWeight.bold)),
        const SizedBox(height: 10),
        ...entries.map((e) {
          final pct = e.value / total;
          final couleur = _couleurType(e.key);
          final emoji = _emojiType(e.key);
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(children: [
              // Label + emoji
              SizedBox(
                width: 130,
                child: Text(
                  '$emoji ${e.key}',
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              // Barre
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: SizedBox(
                    height: 10,
                    child: Row(children: [
                      Expanded(
                        flex: (pct * 100).round().clamp(1, 100),
                        child: Container(color: couleur.withValues(alpha: 0.75)),
                      ),
                      if ((pct * 100).round() < 100)
                        Expanded(
                          flex: 100 - (pct * 100).round().clamp(1, 100),
                          child: Container(color: Colors.white.withValues(alpha: 0.05)),
                        ),
                    ]),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // Compteur
              Text(
                '${e.value}',
                style: TextStyle(
                  color: couleur,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ]),
          );
        }),
      ],
    ]);
  }
}

class ProfileLegendDot extends StatelessWidget {
  final Color color;
  final String label;
  const ProfileLegendDot({super.key, required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
      const SizedBox(width: 4),
      Text(label, style: const TextStyle(color: Colors.white38, fontSize: 13)),
    ]);
  }
}

// ─── Statut API ────────────────────────────────────────────────────────────────

/// ★ BLOC 3 / LOT 3 — A15 : ÉTAT RÉEL DE L'ACQUISITION.
///
/// DÉFAUT MESURÉ AVANT CORRECTION : `ProfileApiStatusCard` affichait en DUR
///   « PMU — Données en temps réel »  +  `Icons.check_circle` vert,
/// sans lire AUCUNE donnée d'acquisition. Une panne réseau totale, un premier
/// lancement sans réponse, ou un simple chargement en cours produisaient donc
/// exactement le même écran qu'une réussite : un échec présenté comme une
/// réussite.
///
/// CORRECTIF : l'état est DÉRIVÉ des faits publiés par `DataRefreshService`
/// (`derniereIssue`, `derniereTentative`, `lastRefresh`, `loading`,
/// `reunions`) et par `PmuProvider` (`loadingState`, `errorMessage`,
/// `reunions`). Quatre états DISTINCTS, jamais confondus :
///
///   • [StatuApi.attente]        rien n'a encore été tenté
///   • [StatuApi.chargement]     une tentative est en vol
///   • [StatuApi.reussite]       la source a répondu exploitablement
///                               (complet / incomplet / aucuneCourse)
///   • [StatuApi.cache]          données présentes mais issues d'une lecture
///                               antérieure — la dernière tentative a échoué
///   • [StatuApi.panne]          aucune réponse exploitable ET rien en réserve
///
/// ⚠️ AUCUNE REQUÊTE N'EST ÉMISE PAR CETTE CARTE : elle ne fait que LIRE un
///    état déjà calculé. Sa reconstruction ne provoque donc aucun appel réseau.
enum StatutApi { attente, chargement, reussite, cache, panne }

/// Ce que la carte doit montrer — fonction PURE, donc vérifiable sans widget.
@immutable
class EtatApiAffiche {
  final StatutApi statut;
  final String titre;
  final String detail;
  final IconData icone;
  final Color couleur;

  const EtatApiAffiche({
    required this.statut,
    required this.titre,
    required this.detail,
    required this.icone,
    required this.couleur,
  });

  @override
  String toString() => 'EtatApiAffiche(${statut.name})';
}

/// Dérive l'affichage de l'état RÉEL de l'acquisition.
///
/// Toutes les entrées sont des OBSERVATIONS, aucune n'est un jugement :
/// `issuDerniereTentative` est l'`IssueChargement` publiée par
/// `DataRefreshService.derniereIssue` (ou `null` avant toute tentative),
/// `enVol` vaut `DataRefreshService.loading`, `enReserve` dit si des réunions
/// sont déjà en mémoire (donc « quelque chose à montrer »).
EtatApiAffiche deriverEtatApi({
  required IssueChargement? issuDerniereTentative,
  required bool enVol,
  required bool enReserve,
  required DateTime? derniereReussite,
  required DateTime? derniereTentative,
}) {
  // 1. Une tentative est EN VOL : c'est la première vérité, quel que soit
  //    l'état antérieur — annoncer « en temps réel » pendant la requête
  //    serait prématuré.
  if (enVol) {
    return const EtatApiAffiche(
      statut: StatutApi.chargement,
      titre: 'PMU — interrogation en cours…',
      detail: 'Connexion aux données PMU en cours.',
      icone: Icons.sync,
      couleur: Color(0xFFFFB74D),
    );
  }

  // 2. Rien n'a encore été tenté dans ce processus.
  if (issuDerniereTentative == null) {
    return const EtatApiAffiche(
      statut: StatutApi.attente,
      titre: 'PMU — aucune tentative',
      detail: 'Aucune acquisition n\'a encore été tentée.',
      icone: Icons.hourglass_empty,
      couleur: Colors.white54,
    );
  }

  // 3. La dernière tentative a RÉUSSI (complet / incomplet / aucuneCourse).
  if (issuDerniereTentative.estReussite) {
    final String qd = _quand(derniereReussite);
    return EtatApiAffiche(
      statut: StatutApi.reussite,
      titre: 'PMU — données acquises',
      detail: 'Dernière réussite : $qd.',
      icone: Icons.check_circle,
      couleur: const Color(0xFF4CAF7D),
    );
  }

  // 4. La dernière tentative a ÉCHOUÉ, mais des données sont en réserve :
  //    on montre le CACHE, daté, et on dit que l'actualisation a échoué.
  if (enReserve) {
    final String qd = _quand(derniereReussite);
    return EtatApiAffiche(
      statut: StatutApi.cache,
      titre: 'PMU — données en cache',
      detail: 'Dernière réussite : $qd. Dernière tentative : '
          '${_quand(derniereTentative)} (échec).',
      icone: Icons.history,
      couleur: const Color(0xFF64B5F6),
    );
  }

  // 5. Échec ET Rien en réserve : PANNE assumée.
  return EtatApiAffiche(
    statut: StatutApi.panne,
    titre: 'PMU — données indisponibles',
    detail: 'Dernière tentative : ${_quand(derniereTentative)} (échec). '
        'Aucune donnée en réserve.',
    icone: Icons.error_outline,
    couleur: const Color(0xFFEF5350),
  );
}

/// Horodatage lisible, ou « jamais » s'il n'y en a pas.
String _quand(DateTime? d) {
  if (d == null) return 'jamais';
  String p2(int v) => v.toString().padLeft(2, '0');
  return '${p2(d.day)}/${p2(d.month)}/${d.year} '
      '${p2(d.hour)}:${p2(d.minute)}';
}

class ProfileApiStatusCard extends StatelessWidget {
  final PmuProvider provider;
  const ProfileApiStatusCard({super.key, required this.provider});

  @override
  Widget build(BuildContext context) {
    // Lecture seule : aucune requête n'est déclenchée ici.
    final DataRefreshService refresh = context.watch<DataRefreshService>();
    final bool enReserve = refresh.reunions.isNotEmpty ||
        provider.reunions.isNotEmpty;

    final EtatApiAffiche etat = deriverEtatApi(
      issuDerniereTentative: refresh.derniereIssue,
      enVol: refresh.loading,
      enReserve: enReserve,
      derniereReussite: refresh.lastRefresh,
      derniereTentative: refresh.derniereTentative,
    );

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF1A2A3A).withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: etat.couleur.withValues(alpha: 0.4)),
      ),
      child: Row(children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
              color: const Color(0xFF0A1628),
              borderRadius: BorderRadius.circular(8)),
          child: Icon(Icons.auto_awesome, color: etat.couleur, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(etat.titre,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.bold)),
                Text(etat.detail,
                    style: const TextStyle(
                        color: Colors.white54, fontSize: 12, height: 1.3)),
              ]),
        ),
        Icon(etat.icone, color: etat.couleur, size: 20),
      ]),
    );
  }
}

// ─── Carte historique ──────────────────────────────────────────────────────────

