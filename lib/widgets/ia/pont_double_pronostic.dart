// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 3 / É8 — PONT D'ÉCRAN VERS LES DEUX PRONOSTICS
// ═══════════════════════════════════════════════════════════════════════════
///
///  RÔLE
///  ────
///  Raccorder un ÉCRAN RÉEL au service de projection, sans que l'écran ait à
///  connaître :
///   • l'identité de course (`ci_<16>`) : elle est obtenue par la FABRIQUE DE
///     PRODUCTION `resoudreIdentiteT0()` (`adaptateur_identite_t0.dart:233`),
///     la même que celle employée par la chaîne T₀ — aucune réimplémentation
///     du calcul de clé ;
///   • le dépôt SQLite : il est obtenu par le pont de production
///     `PontElo.instance.depotPourSauvegarde`, comme les autres services ;
///   • la gestion des états (chargement, erreur, indisponibilité).
///
///  ── POURQUOI UN PONT SÉPARÉ ──────────────────────────────────────────────
///
///  §25 : « Ne pas créer une implémentation différente par écran. » Ce pont est
///  donc l'UNIQUE point de raccordement : les écrans d'É9 l'utiliseront tel
///  quel, sans dupliquer ni le calcul d'identité ni l'appel au service.
///
///  ⚠️ Ce fichier n'ajoute AUCUNE règle métier : il traduit une
///     [`ResolutionIdentiteT0`] en un état d'affichage, et rien de plus.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter/foundation.dart';

import '../../models/zt_models.dart';
import '../../services/adaptateur_identite_t0.dart';
import '../../services/projection_pronostics_pmu.dart';
import '../../services/source_projections.dart';

/// L'état de chargement d'une projection pour un écran.
enum EtatChargementProjection {
  /// Aucune demande n'a encore abouti.
  initial,

  /// Lecture en cours.
  chargement,

  /// Projection disponible.
  disponible,

  /// L'identité de la course n'a pas pu être résolue (date ou ancre
  /// inexploitable). Aucune projection n'est tentée : on n'invente pas de clé.
  identiteIndisponible,

  /// Le dépôt structuré n'est pas ouvert. Aucune donnée `c56_*` n'existe
  /// encore : ce n'est pas une erreur d'affichage, c'est un état de
  /// l'application au démarrage.
  depotIndisponible,

  /// La lecture a échoué. La cause est publiée dans [message].
  erreur,
}

/// L'état complet d'une projection, prêt pour un widget.
///
/// ⚠️ `projection == null` n'est JAMAIS remplacé par une projection vide
///    fabriquée : l'écran doit distinguer « rien à afficher » d'un défaut.
class EtatProjection {
  const EtatProjection({
    required this.etat,
    this.projection,
    this.cleIdentite,
    this.message,
    this.dateIso,
    this.reunion,
    this.course,
  });

  final EtatChargementProjection etat;
  final ProjectionPronostics? projection;

  /// La clé d'identité réellement résolue, `null` si elle ne l'est pas.
  final String? cleIdentite;

  /// Message destiné à l'écran, pour les états non nominaux. Jamais vide
  /// lorsqu'il est renseigné.
  final String? message;

  /// ★ É8 — les TROIS composantes de l'identité authentique, telles que la
  /// fabrique de production les a résolues. Elles sont transmises à la fenêtre
  /// explicative pour relire la composition nominative conservée
  /// (`observations` / `composition_course`).
  ///
  /// ⚠️ Ce sont des valeurs DÉJÀ CALCULÉES par `resoudreIdentiteT0()` : elles
  ///    ne sont ni recalculées ici, ni déduites de la clé par découpage.
  final String? dateIso;
  final int? reunion;
  final int? course;

  const EtatProjection.initial()
      : etat = EtatChargementProjection.initial,
        projection = null,
        cleIdentite = null,
        message = null,
        dateIso = null,
        reunion = null,
        course = null;
}

/// Le pont : résout l'identité, ouvre la projection.
class PontDoublePronostic {
  const PontDoublePronostic();

  Listenable get actualisations => SourceProjections.instance.actualisations;

  bool actualisationConcerne({required ZtCourse course, ZtReunion? reunion}) {
    final cle = resoudreIdentiteT0(course: course, reunion: reunion).identite?.cleIdentite;
    return cle != null && SourceProjections.instance.actualisations.value?.cle == cle;
  }


  /// Charge la projection d'une course pour [nombreAffiche] chevaux.
  ///
  /// [nombreAffiche] est le nombre attendu par l'ÉCRAN (§7). Il n'est pas
  /// normalisé ici : imposer 5 partout serait précisément l'erreur que §7
  /// interdit.
  ///
  ///  ── É9 / BRIQUE 2 : LE PONT PASSE DÉSORMAIS PAR LA SOURCE COMMUNE ──────
  ///
  ///  Avant ce tour, cette méthode résolvait elle-même l'identité puis
  ///  construisait un `ProjectionPronosticsService` NEUF à chaque appel. Deux
  ///  écrans affichant la même course produisaient donc deux lectures SQLite
  ///  complètes des mêmes états `c56_*`, et rien ne partageait le classement.
  ///  C'est exactement ce que §3 interdit. Le pont délègue maintenant à
  ///  [SourceProjections], qui :
  ///    · résout l'identité par la MÊME fabrique de production ;
  ///    · partage le classement complet entre consommateurs ;
  ///    · vérifie la profondeur réellement chargeable avant de servir ;
  ///    · publie des états explicites, jamais une projection fabriquée.
  ///
  ///  ⚠️ Le pont ne conserve AUCUNE règle propre : il traduit
  ///     `ResultatSourceProjection` en [EtatProjection], et rien de plus.
  Future<EtatProjection> charger({
    required ZtCourse course,
    ZtReunion? reunion,
    required int nombreAffiche,
    ProjectionPronosticsService? service,
  }) async {
    //   ⚠️ Le service injecté n'est valable que pour CET appel : il est
    //      transmis à `obtenirAvecService`, qui le libère ensuite. Aucun
    //      consommateur de production ne peut donc hériter d'un service de
    //      test, et le réglage `servicePourTest` reste réservé aux tests.
    final ResultatSourceProjection r =
        await SourceProjections.instance.obtenirAvecService(
      course: course,
      reunion: reunion,
      nombreAffiche: nombreAffiche,
      service: service,
    );

    switch (r.etat) {
      case EtatSourceProjection.identiteIndisponible:
        return EtatProjection(
          etat: EtatChargementProjection.identiteIndisponible,
          message: r.message ??
              'Identité de course indisponible : aucune projection n\'est '
                  'possible sans date et sans ancre authentiques.',
        );

      case EtatSourceProjection.depotIndisponible:
        return const EtatProjection(
          etat: EtatChargementProjection.depotIndisponible,
          message: 'Le dépôt structuré n\'est pas encore ouvert : aucune '
              'référence T₀ n\'est disponible.',
        );

      case EtatSourceProjection.erreur:
        return EtatProjection(
          etat: EtatChargementProjection.erreur,
          cleIdentite: r.cleIdentite,
          message: r.message ?? 'Lecture des pronostics impossible.',
        );

      case EtatSourceProjection.disponible:
        final ProjectionPronostics? p = r.projection;
        if (p == null) {
          // Inatteignable par construction, mais un état incohérent ne doit
          // jamais être présenté comme une projection valide.
          return const EtatProjection(
            etat: EtatChargementProjection.erreur,
            message: 'Projection indisponible.',
          );
        }
        if (kDebugMode && p.avertissements.isNotEmpty) {
          debugPrint('[PontDoublePronostic] ${r.cleIdentite} : '
              '${p.avertissements.join(' · ')}');
        }
        // Les trois composantes authentiques sont obtenues de la MÊME
        // résolution d'identité que celle employée par la source : elles ne
        // sont ni recalculées ici, ni découpées depuis la clé opaque.
        final IdentiteCourseT0? identite = resoudreIdentiteT0(
          course: course,
          reunion: reunion,
        ).identite;
        return EtatProjection(
          etat: EtatChargementProjection.disponible,
          projection: p,
          cleIdentite: r.cleIdentite,
          dateIso: identite?.dateIso,
          reunion: identite?.reunion,
          course: identite?.course,
        );
    }
  }
}
