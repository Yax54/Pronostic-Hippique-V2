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

import '../../data/connaissances/_adapters/pont_elo.dart';
import '../../models/zt_models.dart';
import '../../services/adaptateur_identite_t0.dart';
import '../../services/projection_pronostics_pmu.dart';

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

  /// Charge la projection d'une course pour [nombreAffiche] chevaux.
  ///
  /// [nombreAffiche] est le nombre attendu par l'ÉCRAN (§7). Il n'est pas
  /// normalisé ici : imposer 5 partout serait précisément l'erreur que §7
  /// interdit.
  Future<EtatProjection> charger({
    required ZtCourse course,
    ZtReunion? reunion,
    required int nombreAffiche,
    ProjectionPronosticsService? service,
  }) async {
    // ── 1. L'IDENTITÉ, par la fabrique de production ──────────────────────
    final ResolutionIdentiteT0 resolution =
        resoudreIdentiteT0(course: course, reunion: reunion);
    final IdentiteCourseT0? identite = resolution.identite;
    if (identite == null) {
      return EtatProjection(
        etat: EtatChargementProjection.identiteIndisponible,
        message: resolution.diagnosticRefus ??
            'Identité de course indisponible : aucune projection n\'est '
                'possible sans date et sans ancre authentiques.',
      );
    }

    //   Les trois composantes authentiques sont mémorisées dès qu'elles sont
    //   connues, y compris pour les états d'échec : ainsi la fenêtre
    //   explicative peut toujours tenter de rapprocher un nom, sans jamais
    //   reconstruire l'identité à partir de la clé opaque.
    final String dateIso = identite.dateIso;
    final int numReunion = identite.reunion;
    final int numCourse = identite.course;

    // ── 2. LE DÉPÔT, par le pont de production ────────────────────────────
    final ProjectionPronosticsService svc;
    if (service != null) {
      svc = service;
    } else {
      final dynamic depot = PontElo.instance.depotPourSauvegarde;
      if (depot == null) {
        return EtatProjection(
          etat: EtatChargementProjection.depotIndisponible,
          cleIdentite: identite.cleIdentite,
          message: 'Le dépôt structuré n\'est pas encore ouvert : aucune '
              'référence T₀ n\'est disponible.',
        );
      }
      svc = ProjectionPronosticsService(depot: depot);
    }

    // ── 3. LA PROJECTION ──────────────────────────────────────────────────
    try {
      final ProjectionPronostics p = await svc.projeter(
        cleIdentite: identite.cleIdentite,
        nombreAffiche: nombreAffiche,
      );
      if (kDebugMode && p.avertissements.isNotEmpty) {
        debugPrint('[PontDoublePronostic] ${identite.cleIdentite} : '
            '${p.avertissements.join(' · ')}');
      }
      return EtatProjection(
        etat: EtatChargementProjection.disponible,
        projection: p,
        cleIdentite: identite.cleIdentite,
        dateIso: dateIso,
        reunion: numReunion,
        course: numCourse,
      );
    } catch (e) {
      return EtatProjection(
        etat: EtatChargementProjection.erreur,
        cleIdentite: identite.cleIdentite,
        dateIso: dateIso,
        reunion: numReunion,
        course: numCourse,
        message: 'Lecture des pronostics impossible : $e',
      );
    }
  }
}
