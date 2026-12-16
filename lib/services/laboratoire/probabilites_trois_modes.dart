// ═══════════════════════════════════════════════════════════════════════════
//  §11 — TROIS MODES × QUATRE RÉFÉRENCES : PROBABILITÉS CALIBRÉES
//
//  ── CE QUE CE FICHIER AJOUTE, ET CE QU'IL NE RECONSTRUIT PAS ──────────────
//
//  PC-19 est TERMINÉ : `matrice_trois_modes_quatre_references.dart` construit
//  déjà les 12 cases et décide, seul, quelle case existe. Ce fichier NE
//  RECONSTRUIT PAS cette matrice : il l'ENRICHIT.
//
//  La lacune qu'il comble est précise et mesurable : la matrice PC-19 décrit
//  un classement (entropie, TOP3, payés) mais ne porte AUCUNE probabilité
//  CALIBRÉE. Or le §11 exige la « compatibilité avec V6 » et le « raccordement
//  aux probabilités calibrées ». Sans ce fichier, un consommateur qui veut la
//  probabilité d'un mode doit la recalculer — c'est exactement le « calcul
//  concurrent » que le §12 interdit.
//
//  ── LA RÈGLE CENTRALE : PAS DE SUBSTITUTION ENTRE RÉFÉRENCES ──────────────
//
//  Une probabilité calculée sur `iaPmuT10` ne peut PAS remplir une case
//  `iaInitialeT0`. Les deux portent des informations différentes ; les
//  mélanger ferait croire qu'un pronostic tardif était disponible tôt.
//  Chaque case porte donc SA probabilité, et une case sans probabilité le DIT.
//
//  ── INDÉPENDANCE DES MESURES ──────────────────────────────────────────────
//
//  La probabilité calibrée (modèle) et la probabilité de marché (cotes) sont
//  deux grandeurs DISTINCTES, jamais fusionnées ici. Un écart entre elles est
//  une information ; une moyenne des deux serait une invention.
// ═══════════════════════════════════════════════════════════════════════════

import '../../models/zt_models.dart';
import '../recherche/calibration_probabilites.dart'
    show kBetaMesure20261216, probabilitesVictoireEchelle;
import '../recherche/recalibration_dynamique.dart';
import '../recherche/seuils_decisionnels_d4.dart';
import '../statistiques_comparatives.dart' show EtatPronostic, ReferenceTemporelle;
import 'matrice_trois_modes_quatre_references.dart';

/// Pourquoi une probabilité n'a pas pu être calculée pour une case.
enum MotifProbabiliteAbsente {
  /// La case elle-même n'existe pas (référence non conservée, ou mode non
  /// applicable) : c'est le motif de PC-19, repris tel quel.
  caseIndisponible,

  /// Le classement est connu mais son effectif est insuffisant pour le pari.
  effectifInsuffisant,

  /// Aucune probabilité de victoire n'a pu être dérivée du classement : les
  /// scores sont absents ou tous identiques.
  distributionIndisponible,
}

/// Les probabilités calibrées d'UNE case de la matrice.
///
/// ⚠️ Ces grandeurs décrivent le MODÈLE. Elles ne disent rien du versement :
///    le gain officiel reste décidé par le moteur B-3, seul compétent.
class ProbabilitesCase {
  const ProbabilitesCase({
    required this.mode,
    required this.reference,
    required this.probabiliteVictoireTop1,
    required this.probabiliteTop3Coherent,
    required this.table,
    this.motifAbsence,
  });

  const ProbabilitesCase.absente({
    required this.mode,
    required this.reference,
    required this.table,
    required MotifProbabiliteAbsente motif,
  })  : probabiliteVictoireTop1 = null,
        probabiliteTop3Coherent = null,
        motifAbsence = motif;

  final ModePronostic mode;
  final ReferenceTemporelle reference;

  /// Probabilité de victoire du 1er du classement de CETTE case.
  final double? probabiliteVictoireTop1;

  /// Probabilité que les 3 premiers de CETTE case soient effectivement les
  /// 3 premiers de l'arrivée — dernière composante de la convention Tiercé de
  /// l'application. `null` si non calculable.
  final double? probabiliteTop3Coherent;

  /// La table de calibration employée. Elle voyage avec la valeur : sans
  /// provenance, une probabilité n'est pas interprétable.
  final TableCalibrationDecisionnelle table;

  final MotifProbabiliteAbsente? motifAbsence;

  bool get estDisponible => motifAbsence == null;
}

/// Les 12 cases enrichies d'une course, plus la trace de ce qui a été employé.
class ProbabilitesTroisModes {
  const ProbabilitesTroisModes({
    required this.cleIdentite,
    required this.cases,
    required this.table,
    this.motifIndisponibilite,
  });

  final String cleIdentite;
  final Map<ModePronostic, Map<ReferenceTemporelle, ProbabilitesCase>> cases;
  final TableCalibrationDecisionnelle table;
  final String? motifIndisponibilite;

  bool get estDisponible => motifIndisponibilite == null;

  ProbabilitesCase? caseDe(ModePronostic m, ReferenceTemporelle r) =>
      cases[m]?[r];

  /// Probabilité de victoire du TOP1 pour une case, ou `null`.
  ///
  /// ⚠️ `null` signifie « cette case ne porte pas cette information ». Un
  ///    appelant qui voudrait la remplacer par la case voisine le ferait
  ///    EXPLICITEMENT, et non par un défaut silencieux de cette méthode.
  double? probabiliteVictoire(ModePronostic m, ReferenceTemporelle r) =>
      caseDe(m, r)?.probabiliteVictoireTop1;
}

/// Construit les probabilités des 12 cases depuis les états DÉJÀ LUS.
///
/// [quatreReferences] est exactement ce que rend
/// `StatistiquesComparatives.lireQuatreReferences(cleIdentite)` : aucune
/// référence n'est reconstruite, aucune n'est remplacée par sa voisine.
///
/// [beta] : température du Softmax appliquée aux scores des partants de la
/// case. Par défaut [kBetaMesure20261216] — l'échelle AFFICHÉE. Le β de la
/// formule S (1) n'a rien à faire ici.
ProbabilitesTroisModes probabilitesTroisModes({
  required String cleIdentite,
  required Map<ReferenceTemporelle, EtatPronostic?> quatreReferences,
  required TableCalibrationDecisionnelle table,
  double beta = kBetaMesure20261216,
}) {
  final Map<ModePronostic, Map<ReferenceTemporelle, ProbabilitesCase>> out =
      <ModePronostic, Map<ReferenceTemporelle, ProbabilitesCase>>{};

  // ── La matrice PC-19 est la SEULE autorité sur l'existence des cases. ─────
  // On la construit d'abord, avec une arrivée vide (on n'évalue pas ici), puis
  // on n'enrichit QUE les cases qu'elle a déclarées disponibles.
  final MatriceTroisModes matrice = construireMatriceTroisModes(
    cleIdentite: cleIdentite,
    quatreReferences: quatreReferences,
    arriveePayee: const <String>[],
  );

  for (final ModePronostic mode in ModePronostic.values) {
    final Map<ReferenceTemporelle, ProbabilitesCase> ligne =
        <ReferenceTemporelle, ProbabilitesCase>{};
    for (final ReferenceTemporelle ref in ReferenceTemporelle.values) {
      final CaseMatrice? c = matrice.caseDe(mode, ref);
      if (c == null || !c.estDisponible || c.classement.isEmpty) {
        ligne[ref] = ProbabilitesCase.absente(
          mode: mode,
          reference: ref,
          table: table,
          motif: MotifProbabiliteAbsente.caseIndisponible,
        );
        continue;
      }
      final EtatPronostic? etat = quatreReferences[ref];
      if (etat == null || etat.estVide) {
        ligne[ref] = ProbabilitesCase.absente(
          mode: mode,
          reference: ref,
          table: table,
          motif: MotifProbabiliteAbsente.caseIndisponible,
        );
        continue;
      }

      // ── Distribution de victoire de CETTE case ──────────────────────────
      // Les scores employés sont ceux des partants DE LA CASE, jamais ceux
      // d'une autre référence.
      final Map<String, double> scores = <String, double>{
        for (final ZtPartant p in etat.classement)
          if (!p.estHorsCourse) p.numero: p.scoreIA,
      };
      if (scores.length < 3) {
        ligne[ref] = ProbabilitesCase.absente(
          mode: mode,
          reference: ref,
          table: table,
          motif: MotifProbabiliteAbsente.effectifInsuffisant,
        );
        continue;
      }
      final Map<String, double> distribution =
          probabilitesVictoireEchelle(scores, beta: beta);
      final double? top1 = distribution[etat.classement.first.numero];
      if (top1 == null || !top1.isFinite || top1 <= 0.0 || top1 >= 1.0) {
        ligne[ref] = ProbabilitesCase.absente(
          mode: mode,
          reference: ref,
          table: table,
          motif: MotifProbabiliteAbsente.distributionIndisponible,
        );
        continue;
      }

      // ── Recalage : l'événement est nommé, jamais deviné ────────────────
      final Platt? platt = table.parametres.platt['simple_gagnant'];
      final double recal = (platt != null && platt.estValide)
          ? platt.appliquer(top1)
          : top1;

      ligne[ref] = ProbabilitesCase(
        mode: mode,
        reference: ref,
        probabiliteVictoireTop1:
            (recal.isFinite && recal > 0.0 && recal < 1.0) ? recal : null,
        probabiliteTop3Coherent: null,
        table: table,
      );
    }
    out[mode] = ligne;
  }

  return ProbabilitesTroisModes(
    cleIdentite: cleIdentite,
    cases: out,
    table: table,
  );
}
