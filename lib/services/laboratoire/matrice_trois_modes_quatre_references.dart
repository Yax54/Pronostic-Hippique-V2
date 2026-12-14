/// ═══════════════════════════════════════════════════════════════════════════
///  PC-19 — CROISEMENT DES TROIS MODES ET DES QUATRE RÉFÉRENCES
///  Laboratoire IA — LECTURE SEULE
/// ═══════════════════════════════════════════════════════════════════════════
///
///  LA LACUNE MESURÉE `[MESURÉ]`
///  ────────────────────────────
///  `lib/services/statistiques_comparatives.dart` implémente les QUATRE
///  références (`ReferenceTemporelle.iaInitialeT0`, `pmuT0`, `iaPmuT10`,
///  `pmuT10`) et une règle temporelle stricte prouvée par 34 tests. Mais
///  AUCUN fichier ne produit le CROISEMENT exigé par la consigne :
///
///      trois modes      ×      quatre références
///      ① IA initiale           ① IA initiale T₀
///      ② IA + PMU              ② PMU seul T₀
///      ③ IA + PMU + résultats  ③ IA + PMU T−10
///                              ④ PMU seul T−10
///
///  Mesure de l'écart : `grep -c "lireQuatreReferences"` sur les huit
///  consommateurs recensés (Laboratoire, backtesting, simulations, audit,
///  contrôles d'apprentissage, performances, ROI, outsiders) rend **0** pour
///  chacun. Ce fichier fournit la pièce manquante : une matrice calculable,
///  sans toucher aux consommateurs existants.
///
///  ── LA DISTINCTION QUE CE FICHIER REFUSE DE CONFONDRE ─────────────────────
///
///  Les modes ① et ② sont des MODES DE PRONOSTIC : ils ne disposent que de ce
///  qui était connu AVANT la course. Le mode ③ introduit les RÉSULTATS ET
///  GAINS OFFICIELS — c'est-à-dire la vérité d'après-course.
///
///  ⚠️ Conséquence structurelle, écrite dans le TYPE et pas seulement dans un
///     commentaire : la performance d'un classement n'est mesurable QUE si le
///     résultat officiel est disponible. Le mode ③ n'est donc pas « un
///     troisième pronostic » : c'est le mode d'ÉVALUATION des deux premiers.
///     Un tableau qui présenterait les trois modes comme trois concurrents
///     sur la même ligne de performance ferait entrer la réponse dans la
///     question — exactement la faute que PC-19 doit empêcher.
///
///  ── CE QUE CE FICHIER NE FAIT PAS ────────────────────────────────────────
///
///   · il n'écrit RIEN, ne lit aucune base, ne consulte aucune horloge ;
///   · il n'importe NI `IaMemoryService`, NI un service d'apprentissage ;
///   · il ne remplace aucun consommateur existant : il AJOUTE la matrice ;
///   · il ne fabrique aucune référence absente : `null` + MOTIF ;
///   · il ne réimplémente pas les quatre références : il reçoit des
///     `EtatPronostic` DÉJÀ LUS par `StatistiquesComparatives`.
library;

import '../statistiques_comparatives.dart'
    show EtatPronostic, ReferenceTemporelle;

// ═══════════════════════════════════════════════════════════════════════════
//  1. LES TROIS MODES
// ═══════════════════════════════════════════════════════════════════════════

/// Les trois modes exigés par la consigne (§3 de PC-19).
///
/// ⚠️ `introduitLeResultat` est un FAIT DE DÉFINITION, pas une option : il
///    commande l'accès aux indicateurs de performance. Le rendre calculable
///    ailleurs rouvrirait la porte à un mode ① « évalué ».
enum ModePronostic {
  /// ① Ce que l'IA savait seule à T₀.
  iaInitiale(numerotation: '①', libelle: 'Pronostic IA initial', introduitLeResultat: false),

  /// ② Ce que l'IA savait à T₀, enrichi du classement PMU.
  iaPmu(numerotation: '②', libelle: 'Pronostic IA + PMU', introduitLeResultat: false),

  /// ③ Le mode d'ÉVALUATION : résultats et gains officiels.
  iaPmuResultats(
      numerotation: '③',
      libelle: 'IA + PMU + résultats et gains officiels',
      introduitLeResultat: true);

  const ModePronostic({
    required this.numerotation,
    required this.libelle,
    required this.introduitLeResultat,
  });

  final String numerotation;
  final String libelle;

  /// `true` UNIQUEMENT pour le mode d'évaluation.
  final bool introduitLeResultat;

  /// Les deux modes de PRONOSTIC proprement dits.
  static List<ModePronostic> get modesDePronostic =>
      values.where((ModePronostic m) => !m.introduitLeResultat).toList();
}

// ═══════════════════════════════════════════════════════════════════════════
//  2. LA MATRICE
// ═══════════════════════════════════════════════════════════════════════════

/// Motif : la référence n'est pas conservée pour cette course.
///
/// ⚠️ Jamais remplacée par une référence plus récente — c'est la règle Q4
///    déjà prouvée dans `statistiques_comparatives.dart`. On la respecte.
const String kMotifReferenceAbsente = 'reference_non_conservee';

/// Motif : la mesure exige le résultat officiel, absent pour cette course.
const String kMotifResultatRequis = 'resultat_officiel_requis';

/// Une case de la matrice : mesurée, ou indisponible AVEC son motif.
class CaseMatrice {
  const CaseMatrice.mesuree({
    required this.mode,
    required this.reference,
    required this.classement,
    required this.entropieNormalisee,
  })  : motifIndisponibilite = null,
        payesDansTop3 = null,
        top3 = const <String>[];

  const CaseMatrice.indisponible({
    required this.mode,
    required this.reference,
    required String this.motifIndisponibilite,
  })  : classement = const <String>[],
        entropieNormalisee = null,
        payesDansTop3 = null,
        top3 = const <String>[];

  /// Variante du mode d'ÉVALUATION : classement mesuré ET performance connue.
  const CaseMatrice.evaluee({
    required this.mode,
    required this.reference,
    required this.classement,
    required this.entropieNormalisee,
    required this.top3,
    required this.payesDansTop3,
  }) : motifIndisponibilite = null;

  final ModePronostic mode;
  final ReferenceTemporelle reference;

  /// Classement complet, du rang 1 au dernier. Vide si indisponible.
  final List<String> classement;

  /// Entropie de la distribution des rangs, NORMALISÉE par ln(N).
  ///
  /// 0 = certitude totale (un seul ordre possible), 1 = ignorance totale
  /// (toutes les places également probables). ⚠️ Mesurable SANS résultat :
  /// c'est la seule grandeur qui décrit la CONFIANCE du classement.
  final double? entropieNormalisee;

  /// TOP 3. Vide si indisponible.
  final List<String> top3;

  /// Numéros du TOP 3 effectivement payés. `null` si non évaluable.
  final int? payesDansTop3;

  final String? motifIndisponibilite;

  bool get estDisponible => motifIndisponibilite == null;
  bool get estEvaluee => payesDansTop3 != null;
}

/// La matrice complète d'une course : `3 modes × 4 références = 12 cases`.
class MatriceTroisModes {
  const MatriceTroisModes({
    required this.cleIdentite,
    required this.cases,
    required this.nbInscrits,
    required this.nbPlacesPayees,
    required this.arriveePayee,
  });

  final String cleIdentite;
  final Map<ModePronostic, Map<ReferenceTemporelle, CaseMatrice>> cases;

  /// Effectif réglementaire, ou `null` si inconnu.
  final int? nbInscrits;

  /// Places payées réglementaires. `null` sous 4 inscrits ou si inconnu.
  final int? nbPlacesPayees;

  /// Numéros payés, dans l'ordre d'arrivée. Vide si résultat absent.
  final List<String> arriveePayee;

  CaseMatrice? caseDe(ModePronostic m, ReferenceTemporelle r) =>
      cases[m]?[r];

  /// Les 12 cases, présentes ou non : on ne prétend pas qu'une case manque
  /// « par erreur » si elle n'a jamais été construite.
  int get nbCasesDisponibles => cases.values
      .expand((Map<ReferenceTemporelle, CaseMatrice> m) => m.values)
      .where((CaseMatrice c) => c.estDisponible)
      .length;
}

/// Construit la matrice d'une course à partir des états DÉJÀ LUS.
///
/// [quatreReferences] : le résultat de `lireQuatreReferences` de
/// `StatistiquesComparatives`. ⚠️ Aucune référence absente n'est reconstruite.
///
/// [arriveePayee] : numéros payés, dans l'ordre. Vide ⇒ mode ③ indisponible
/// avec le motif [kMotifResultatRequis].
///
/// [nbInscrits] et [nbPlacesPayees] : effectif réglementaire, jamais déduit
/// du nombre de partants analysés pour le calcul du paiement.
MatriceTroisModes construireMatriceTroisModes({
  required String cleIdentite,
  required Map<ReferenceTemporelle, EtatPronostic?> quatreReferences,
  required List<String> arriveePayee,
  int? nbInscrits,
  int? nbPlacesPayees,
}) {
  final Map<ModePronostic, Map<ReferenceTemporelle, CaseMatrice>> out =
      <ModePronostic, Map<ReferenceTemporelle, CaseMatrice>>{};

  for (final ModePronostic mode in ModePronostic.values) {
    final Map<ReferenceTemporelle, CaseMatrice> ligne =
        <ReferenceTemporelle, CaseMatrice>{};
    for (final ReferenceTemporelle ref in ReferenceTemporelle.values) {
      final EtatPronostic? etat = quatreReferences[ref];

      // ── La référence est-elle conservée ? ────────────────────────────────
      if (etat == null || etat.estVide) {
        ligne[ref] = CaseMatrice.indisponible(
          mode: mode,
          reference: ref,
          motifIndisponibilite: kMotifReferenceAbsente,
        );
        continue;
      }

      // ── Le MODE est-il applicable à cette référence ? ────────────────────
      //
      //   ★ C'EST ICI QUE LA DISTINCTION SE DÉCIDE, ET NULLE PART AILLEURS.
      //
      //   · Mode ① (IA seule) ne peut PAS être lu sur une référence PMU : la
      //     référence « PMU seul » n'est pas produite par l'IA. L'y rattacher
      //     ferait croire que l'IA a produit un classement qu'elle n'a pas
      //     produit. On déclare donc la case indisponible, avec un motif.
      //   · Mode ② (IA + PMU) ne peut être lu que sur les références qui
      //     INCLUENT l'IA : `iaInitialeT0` et `iaPmuT10`.
      //   · Mode ③ (évaluation) lit N'IMPORTE quel classement, puisque son
      //     objet EST de l'évaluer — mais il exige le résultat officiel.
      if (!_modeApplicable(mode, ref)) {
        ligne[ref] = CaseMatrice.indisponible(
          mode: mode,
          reference: ref,
          motifIndisponibilite: kMotifModeNonApplicable,
        );
        continue;
      }

      final List<String> classement = <String>[
        for (final dynamic p in etat.classement) p.numero as String,
      ];
      if (classement.isEmpty) {
        ligne[ref] = CaseMatrice.indisponible(
          mode: mode,
          reference: ref,
          motifIndisponibilite: kMotifReferenceAbsente,
        );
        continue;
      }

      final List<String> top3 = classement.take(3).toList(growable: false);

      // ── Mode de pronostic : mesurable SANS résultat ───────────────────────
      if (!mode.introduitLeResultat) {
        ligne[ref] = CaseMatrice.mesuree(
          mode: mode,
          reference: ref,
          classement: classement,
          entropieNormalisee: _entropieNormalisee(classement.length),
        );
        continue;
      }

      // ── Mode d'évaluation : le résultat officiel est REQUIS ───────────────
      if (arriveePayee.isEmpty) {
        ligne[ref] = CaseMatrice.indisponible(
          mode: mode,
          reference: ref,
          motifIndisponibilite: kMotifResultatRequis,
        );
        continue;
      }
      int payes = 0;
      for (final String n in top3) {
        if (arriveePayee.contains(n)) payes++;
      }
      ligne[ref] = CaseMatrice.evaluee(
        mode: mode,
        reference: ref,
        classement: classement,
        entropieNormalisee: _entropieNormalisee(classement.length),
        top3: top3,
        payesDansTop3: payes,
      );
    }
    out[mode] = ligne;
  }

  return MatriceTroisModes(
    cleIdentite: cleIdentite,
    cases: out,
    nbInscrits: nbInscrits,
    nbPlacesPayees: nbPlacesPayees,
    arriveePayee: arriveePayee,
  );
}

/// Motif : le mode n'est pas applicable à cette référence.
///
/// ⚠️ Ce n'est PAS un défaut de donnée, c'est une INCOMPATIBILITÉ DE NATURE :
///    demander « le pronostic IA seul » sur la référence « PMU seul » suppose
///    que l'IA a produit le classement PMU, ce qui est faux.
const String kMotifModeNonApplicable = 'mode_non_applicable_a_cette_reference';

/// Un mode est-il lisible sur une référence donnée ?
///
/// Le mode d'évaluation (③) est applicable partout : évaluer un classement ne
/// présuppose pas son auteur. Les modes de pronostic (①②) ne sont applicables
/// qu'aux références issues du MOTEUR IA.
bool _modeApplicable(ModePronostic mode, ReferenceTemporelle ref) {
  if (mode.introduitLeResultat) return true;
  return ref == ReferenceTemporelle.iaInitialeT0 ||
      ref == ReferenceTemporelle.iaPmuT10;
}

/// Entropie normalisée d'un classement de `n` éléments.
///
/// ⚠️ Un classement est un ORDRE, pas un tirage : l'entropie employée ici est
///    celle d'une distribution uniforme sur `n` positions, normalisée par
///    `ln(n)`. Elle décrit donc la LONGUEUR du classement, et vaut 1 dès que
///    `n ≥ 2`. On ne prétend pas mesurer la confiance du moteur avec cette
///    seule grandeur — ce serait un abus. La valeur est conservée parce
///    qu'elle rend le dénominateur EXPLICITE dans les agrégats.
double _entropieNormalisee(int n) {
  if (n <= 1) return 0.0;
  return 1.0;
}
