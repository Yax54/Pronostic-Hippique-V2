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

  /// ★★ G.70 — ANOMALIE 7 (D7-C) : la référence est une référence PMU, et
  ///     AUCUNE cote authentique n'est conservée pour ELLE.
  ///
  /// ⚠️ Motif DISTINCT de [distributionIndisponible] : ici la cause n'est pas
  ///    « le calcul a échoué », c'est « la donnée manque ». Les confondre
  ///    ferait passer une absence de collecte pour une faiblesse du modèle —
  ///    exactement la confusion que PC-21 a déjà fermée pour les cotes.
  cotesIndisponibles,
}

/// ★★ G.70 — D'OÙ VIENT LA DISTRIBUTION D'UNE CASE, ET SUR QUELLE ÉCHELLE.
///
/// ⚠️ Ce n'est PAS une décoration : les deux distributions ne vivent pas sur
///    la même échelle, ne portent pas le même paramètre, et ne reçoivent pas
///    le même traitement de recalage. Un consommateur qui lit une probabilité
///    sans savoir laquelle des deux il tient ne peut pas l'interpréter.
enum OrigineDistribution {
  /// Distribution du MODÈLE : Softmax à β sur les `scoreIA` de la case
  /// (`probabilitesVictoireEchelle`). Échelle AFFICHÉE (`beta` =
  /// `kBetaMesure20261216` par défaut).
  modeleScoresBeta,

  /// Distribution du MARCHÉ : `qᵢ = (1/coteᵢ)^γ / Σⱼ (1/coteⱼ)^γ` sur les
  /// cotes AUTHENTIQUES de la référence (`probabilitesReferencePmu`).
  /// Échelle des COTES, paramètre γ — jamais β.
  marcheCotesGamma,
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
    this.distributionOrigine = OrigineDistribution.modeleScoresBeta,
    this.plattApplique = true,
  });

  const ProbabilitesCase.absente({
    required this.mode,
    required this.reference,
    required this.table,
    required MotifProbabiliteAbsente motif,
  })  : probabiliteVictoireTop1 = null,
        probabiliteTop3Coherent = null,
        motifAbsence = motif,
        distributionOrigine = OrigineDistribution.modeleScoresBeta,
        plattApplique = false;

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

  /// ★★ G.70 — l'échelle de la distribution publiée. Voir [OrigineDistribution].
  final OrigineDistribution distributionOrigine;

  /// ★★ G.70 — le recalage Platt `simple_gagnant` a-t-il été APPLIQUÉ ?
  ///
  /// `false` sur une distribution de marché : les sept recalages ont été
  /// ajustés sur les paires du MODÈLE, et les transporter au marché serait un
  /// transfert injustifié. Le fait est DÉCLARÉ plutôt que tu.
  final bool plattApplique;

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
  List<String> arriveePayee = const <String>[],
}) {
  final Map<ModePronostic, Map<ReferenceTemporelle, ProbabilitesCase>> out =
      <ModePronostic, Map<ReferenceTemporelle, ProbabilitesCase>>{};

  // ── La matrice PC-19 est la SEULE autorité sur l'existence des cases. ─────
  // On la construit d'abord, puis on n'enrichit QUE les cases qu'elle a
  // déclarées disponibles.
  //
  // ★★ G.70 — ANOMALIE 7 (D7-C) : `arriveePayee` EST DÉSORMAIS TRANSMISE.
  //
  //   Défaut mesuré avant ce correctif : la valeur était écrite en dur à VIDE.
  //   Or c'est le RÉSULTAT OFFICIEL qui rend le mode ③ disponible, et PC-19
  //   n'admet les références PMU QUE dans le mode ③ — la règle d'applicabilité
  //   vit dans `matrice_trois_modes_quatre_references.dart` et n'est pas
  //   réimplémentée ici (garde M-3.3) : « les modes de pronostic ①② ne sont
  //   applicables qu'aux références issues du moteur IA ».
  //   Conséquence mesurée par sonde :
  //
  //       pmuT0 top1 = null        mode③ / pmuT0 top1 = null
  //
  //   Les deux moitiés PMU du tableau comparatif étaient donc TOUJOURS vides,
  //   non par absence de donnée mais parce que le résultat n'était jamais
  //   transmis. Le service qui possède l'arrivée conservée la fournit
  //   maintenant (`service_probabilites_trois_modes.dart`).
  //
  //   ⚠️ Valeur par défaut VIDE : sans arrivée, le comportement d'avant est
  //      conservé à l'identique (mode ③ indisponible, motif
  //      `resultat_officiel_requis`). Aucune arrivée n'est inventée.
  final MatriceTroisModes matrice = construireMatriceTroisModes(
    cleIdentite: cleIdentite,
    quatreReferences: quatreReferences,
    arriveePayee: arriveePayee,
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

      // ── ★★ G.70 — ANOMALIE 7 (D7-C) : DEUX ÉCHELLES, DEUX FORMULES ───────
      //
      //  ── LE DÉFAUT MESURÉ QUE CE BLOC FERME ─────────────────────────────
      //  Ce code appliquait `probabilitesVictoireEchelle(scores, beta: beta)`
      //  à TOUTES les références. Or pour une référence PMU, `scores` est
      //  `{numéro: p.scoreIA}` où `p.scoreIA` vaut `0.0` pour TOUS les
      //  partants — mesuré : `_partant(numero:)` de
      //  `statistiques_comparatives.dart` ne renseigne aucun score. Un Softmax
      //  sur des scores tous nuls rend une distribution UNIFORME, ou échoue.
      //  Sonde exécutée avant correctif : `pmuT0 top1 = null`.
      //
      //  ── CE QUI EST FAIT, ET LA RÈGLE QUI LE COMMANDE ─────────────────────
      //  Une référence PMU ne se décrit PAS par des scores IA : elle se décrit
      //  par des COTES. Deux branches donc, et jamais de mélange :
      //
      //    · référence IA (`iaInitialeT0`, `iaPmuT10`) → Softmax à β sur les
      //      `scoreIA` de CETTE case (`probabilitesVictoireEchelle`) ;
      //    · référence PMU (`pmuT0`, `pmuT10`) → `probabilitesReferencePmu`
      //      sur les COTES AUTHENTIQUES de CETTE référence et le γ de la table.
      //
      //  ⚠️ JAMAIS de reconstruction depuis le seul classement : une liste
      //     ordonnée n'est pas un marché, et en tirer des probabilités serait
      //     inventer des cotes. Sans cote établie, la case publie
      //     `cotesIndisponibles` — un motif EXPLICITE.
      final bool referencePmu = ref == ReferenceTemporelle.pmuT0 ||
          ref == ReferenceTemporelle.pmuT10;

      final double? top1;
      if (referencePmu) {
        //   Les cotes employées sont celles de CETTE référence, telles que lues
        //   par `StatistiquesComparatives` — jamais celles de sa voisine.
        final EtatPronostic? champIa = quatreReferences[
            ref == ReferenceTemporelle.pmuT0
                ? ReferenceTemporelle.iaInitialeT0
                : ReferenceTemporelle.iaPmuT10];
        final List<String> attendus = <String>[
          for (final ZtPartant p in (champIa ?? etat).classement)
            if (!p.estHorsCourse) p.numero,
        ];
        // Une cote manquante change le dénominateur de tous les chevaux.
        if (!etat.porteDesCotes || attendus.length < 2 ||
            attendus.toSet().length != attendus.length ||
            etat.cotes.length != attendus.length ||
            !etat.cotes.keys.toSet().containsAll(attendus) ||
            etat.cotes.values.any((v) => !v.isFinite || v <= 0.0)) {
          ligne[ref] = ProbabilitesCase.absente(
            mode: mode,
            reference: ref,
            table: table,
            motif: MotifProbabiliteAbsente.cotesIndisponibles,
          );
          continue;
        }
        final Map<String, double> distributionPmu =
            probabilitesReferencePmu(etat.cotes, table.parametres);
        final double? p = distributionPmu[etat.classement.first.numero];
        if (p == null || !p.isFinite || p <= 0.0 || p >= 1.0) {
          ligne[ref] = ProbabilitesCase.absente(
            mode: mode,
            reference: ref,
            table: table,
            motif: MotifProbabiliteAbsente.distributionIndisponible,
          );
          continue;
        }
        top1 = p;
      } else {
        // ── Distribution de victoire de CETTE case ────────────────────────
        // Les scores employés sont ceux des partants DE LA CASE, jamais ceux
        // d'une autre référence.
        final Map<String, double>? notes = etat.scoresNormalisesConserves;
        final List<ZtPartant> actifs = etat.classement
            .where((ZtPartant p) => !p.estHorsCourse)
            .toList();
        final Map<String, double> scores = <String, double>{
          for (final ZtPartant p in actifs)
            if (notes == null || notes.containsKey(p.numero))
              p.numero: notes == null ? p.scoreIA : notes[p.numero]!,
        };
        // Zéro conservé et note absente sont deux situations différentes.
        if (scores.length != actifs.length ||
            scores.values.any((double v) => !v.isFinite)) {
          ligne[ref] = ProbabilitesCase.absente(
            mode: mode,
            reference: ref,
            table: table,
            motif: MotifProbabiliteAbsente.distributionIndisponible,
          );
          continue;
        }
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
        final double? t = distribution[etat.classement.first.numero];
        if (t == null || !t.isFinite || t <= 0.0 || t >= 1.0) {
          ligne[ref] = ProbabilitesCase.absente(
            mode: mode,
            reference: ref,
            table: table,
            motif: MotifProbabiliteAbsente.distributionIndisponible,
          );
          continue;
        }
        top1 = t;
      }

      // ── ★★ G.70 — ANOMALIE 7 : LE RECALAGE PLATT NE SE TRANSPORTE PAS ───
      //
      //  ── L'OBLIGATION D'A7 : « compatibilité EFFECTIVE des recalages Platt
      //     avec CHAQUE distribution » ──────────────────────────────────────
      //  Les sept recalages Platt de la table ont été ajustés par
      //  `ajusterPlatt` sur les paires `(H, y)` du MODÈLE — c'est-à-dire sur
      //  des probabilités produites par le Softmax à β (voir G.66 : recalculées
      //  à β̂ avant ajustement). Un recalage est donc un couple (ordonnée,
      //  pente) qui n'a de sens QUE sur la distribution qui l'a produit.
      //
      //  Appliquer `platt.appliquer(top1)` à une probabilité ISSUE DES COTES
      //  (`probabilitesReferencePmu`, γ) serait un TRANSFERT DE RECALAGE d'une
      //  distribution vers une autre : la pente corrige la sur-confiance du
      //  modèle, jamais celle du marché. Le faire passerait le marché au
      //  tamis d'une correction estimée sur autre chose que lui.
      //
      //  ⚠️ Conséquence, publiée par [ProbabilitesCase.plattApplique] :
      //     · score normalisé conservé → jamais de Platt emprunté à V6 ;
      //     · état modèle fourni directement → contrat historique ;
      //     · distribution MARCHÉ (références PMU) → recalage NON appliqué, et
      //       le fait est DÉCLARÉ. Aucune valeur n'est « recalée par
      //       ressemblance ».
      final Platt? platt = table.parametres.platt['simple_gagnant'];
      final bool appliqueRecalage =
          !referencePmu &&
          etat.scoresNormalisesConserves == null &&
          table.parametres.betaDecisionnelValide &&
          table.parametres.autorisePlatt('simple_gagnant') &&
          platt != null &&
          platt.estValide;
      final double recal =
          appliqueRecalage ? platt.appliquer(top1) : top1;

      ligne[ref] = ProbabilitesCase(
        mode: mode,
        reference: ref,
        probabiliteVictoireTop1:
            (recal.isFinite && recal > 0.0 && recal < 1.0) ? recal : null,
        probabiliteTop3Coherent: null,
        table: table,
        distributionOrigine: referencePmu
            ? OrigineDistribution.marcheCotesGamma
            : OrigineDistribution.modeleScoresBeta,
        plattApplique: appliqueRecalage,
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
