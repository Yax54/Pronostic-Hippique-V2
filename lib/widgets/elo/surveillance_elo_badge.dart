// ══════════════════════════════════════════════════════════════════════════
// R21 §ELO — INDICATEUR VISUEL « ELO en progression ».
//
// SOURCE DE RÉFÉRENCE UNIQUE (§5 et §10)
//   Ce widget ne calcule RIEN. Il interroge
//   `CoordinationSurveillanceElo.indicateurPour(nom, discipline)`, qui lit le
//   cache de la MÊME liste persistée (`surveillance_elo_v1`) que celle utilisée
//   par la détection et la notification. Les trois ne peuvent donc pas se
//   contredire : il n'existe qu'une liste.
//
// DYNAMIQUE, PAR CONSTRUCTION
//   Le widget n'écrit aucun état : si le cheval sort de la surveillance, la
//   recherche rend `null` et le widget rend `SizedBox.shrink()` — l'indicateur
//   DISPARAÎT. S'il réintègre la liste, il réapparaît au prochain rendu.
//
// CE QU'IL NE FAIT PAS
//   • aucun changement d'ordre, de tri, de classement ni de sélection IA ;
//   • aucun bonus, aucun score, aucune écriture ;
//   • il n'apparaît que dans les cartes de partants, à une place qui ne
//     déplace aucun autre élément existant (il est ajouté à la suite).
// ══════════════════════════════════════════════════════════════════════════

import 'package:flutter/material.dart';

import '../../services/surveillance_elo_coordination.dart';
import '../../services/surveillance_elo_service.dart';

/// Couleur de la famille ELO — identique à celle du type d'alerte
/// `progressionElo` dans `AlertService`, pour que la pastille de notification
/// et l'indicateur de course soient visuellement cohérents.
const Color kCouleurEloProgression = Color(0xFF7E57C2);

class BadgeEloProgression extends StatelessWidget {
  const BadgeEloProgression({
    super.key,
    required this.nomCheval,
    required this.discipline,
    this.compact = false,
  });

  final String nomCheval;

  /// Discipline telle que la course la porte (`course.type`). La normalisation
  /// est faite par `SurveillanceEloService`, avec la même fonction que la clé
  /// ELO : aucune seconde normalisation n'existe.
  final String discipline;

  /// Version condensée (une ligne), pour les listes denses.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    // ★ R21 §5 — ABONNEMENT AU CHANGEMENT DE LA LISTE.
    //
    //   Anomalie mesurée avant correction : le badge lisait le cache une fois
    //   au `build`. `course_detail_screen` n'écoutant aucun notifier, un
    //   cheval entrant ou sortant de surveillance pendant que l'écran était
    //   ouvert ne modifiait l'affichage qu'après un autre `setState`, ou après
    //   fermeture/réouverture de la course. §5 exige le contraire.
    //
    //   `ListenableBuilder` reconstruit UNIQUEMENT ce badge, et le service ne
    //   notifie que si la signature du cache a réellement changé : aucun
    //   travail superflu pour les autres cartes.
    return ListenableBuilder(
      listenable: CoordinationSurveillanceElo.instance,
      builder: (BuildContext context, Widget? _) =>
          _contenu(CoordinationSurveillanceElo.instance.indicateurPour(
        nom: nomCheval,
        discipline: discipline,
      )),
    );
  }

  Widget _contenu(ChevalSurveille? c) {
    // Non surveillé ⇒ aucun élément visuel. Ce n'est pas un masquage : il n'y
    // a simplement rien à signaler.
    if (c == null) return const SizedBox.shrink();

    final String elo = c.etat.ratingAffiche;
    final String prog = c.etat.progressionAffichee;

    if (compact) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: kCouleurEloProgression.withValues(alpha: 0.13),
          borderRadius: BorderRadius.circular(5),
          border: Border.all(
              color: kCouleurEloProgression.withValues(alpha: 0.40)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Text('📈', style: TextStyle(fontSize: 11)),
          const SizedBox(width: 4),
          Text('ELO $elo · $prog',
              style: const TextStyle(
                  color: kCouleurEloProgression,
                  fontSize: 11,
                  fontWeight: FontWeight.w700)),
        ]),
      );
    }

    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: kCouleurEloProgression.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
            color: kCouleurEloProgression.withValues(alpha: 0.40)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        const Text('📈', style: TextStyle(fontSize: 13)),
        const SizedBox(width: 6),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('ELO en progression',
                style: TextStyle(
                    color: kCouleurEloProgression,
                    fontSize: 12,
                    fontWeight: FontWeight.w700)),
            const SizedBox(height: 1),
            Text(
              'ELO : $elo — Progression : $prog points/mois',
              style: TextStyle(
                  color: kCouleurEloProgression.withValues(alpha: 0.85),
                  fontSize: 11),
            ),
          ],
        ),
      ]),
    );
  }
}
