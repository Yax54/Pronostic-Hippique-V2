// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 3 / É9 — BRIQUE 4
//  STATISTIQUES COMPARATIVES, SUR LES ÉTATS AUTHENTIQUES CONSERVÉS
// ═══════════════════════════════════════════════════════════════════════════
///
///  RÔLE
///  ────
///  Produire les indicateurs comparatifs du pronostic IA initial (B) et du
///  pronostic IA + PMU (S), à partir des états RÉELLEMENT conservés par les
///  LOTS 1, 2 et 3, et du résultat officiel réel.
///
///  ── L'ARBITRAGE MATHÉMATIQUE, ET POURQUOI C N'EST PAS UNE DONNÉE ─────────
///
///  La formule validée est :
///
///      S_i(t) = B_i + [C_i(t) − C_i(t₀)] + λ·E_i(t)
///
///  avec `B_i = C_i(t₀)`, `β = 1` et **λ = 0**. Le terme `λ·E_i(t)` est donc
///  identiquement nul, et l'expression se réduit à `S_i(t) = C_i(t)`.
///
///  ⚠️ CONSÉQUENCE DIRECTE, ET C'EST ELLE QUI GOUVERNE CE FICHIER :
///     **C et S sont le MÊME état mathématique**. Il n'existe donc aucune
///     raison de persister deux fois la même chose, et surtout aucune raison
///     d'en fabriquer une seconde copie. L'état S authentiquement conservé
///     (`c56_actualisation`) TIENT LIEU de C.
///
///  ⚠️ CE QUI EST MESURÉ, ET CE QUI EST DÉDUIT. La distinction est
///     explicite dans le code, et elle doit l'être dans l'affichage :
///
///       · M1 = P(S) − P(B)  est MESURÉ, sur deux états distincts et réels ;
///       · M3 = P(S) − P(B)  est la MÊME mesure, écrite autrement ;
///       · M2 = P(S) − P(C) = 0  est DÉDUIT de `C = S`, donc de λ = 0.
///         Ce n'est **pas** une mesure expérimentale de l'apport des
///         coefficients externes : c'est une conséquence de leur non-activation.
///
///  ⚠️ CETTE ÉQUIVALENCE NE VAUT QUE POUR λ = 0. Si λ devenait non nul, C et S
///     se sépareraient, et M2 devrait être MESURÉ sur deux états distincts.
///     Le code refuse explicitement de généraliser (voir `MesureIndisponible`).
///
///  ── CE QUE CE FICHIER NE FAIT PAS ─────────────────────────────────────────
///
///   • il ne relance PAS le moteur IA : aucune reconstruction rétroactive ;
///   • il n'écrit RIEN : ni table, ni ligne, ni préférence ;
///   • il ne fabrique AUCUNE donnée : un état absent rend la mesure
///     INDISPONIBLE, jamais nulle ;
///   • il n'entre PAS dans l'apprentissage : les statistiques comparatives
///     sont strictement séparées de `IaMemoryService`.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:convert';

import 'persistance_actualisation_t0.dart'
    show LecturePreuveSansEvolution, PersistanceActualisationT0;
// ★★ G.70 — ANOMALIE 7 (D7-C) : la lecture des cotes AUTHENTIQUES d'une
//    référence PMU. Module SANS import du moteur de recalibration : la garde
//    R-13.1 reste à CINQ importateurs.
import 'laboratoire/lecture_cotes_reference.dart';
import '../data/connaissances/_adapters/depot_sqlite.dart';
import '../data/connaissances/_core/identifiants.dart' show cleCourseIdentite;
import '../models/zt_models.dart' show ZtPartant;
import '../utils/intervalle_wilson.dart';
import 'arrivee_officielle_service.dart';
import 'recherche/probabilites_pari_ia.dart' show placesPayeesReglementaires;
import 'chaine_financiere_officielle.dart' show identiteDepuisContenu;
//   ★ AUCUN import du socle `gain_pmu_types.dart` — la garde architecturale
//     B0/1 reste FERMÉE à neuf importateurs. L'issue d'un verdict est
//     dérivée des getters PUBLICS de `VerdictGain` (`estGagne`,
//     `estNonDetermine`, `aUnRemboursement`) et des montants que le moteur a
//     déjà établis. Aucun montant n'est recalculé ici.
import 'mesure_m1_m2_m3.dart'
    show EntreeMesure, IndicateurPerformance, MesureM1M2M3, MesuresM1M2M3;
import 'moteur_gain_pmu.dart' show VerdictGain;
import 'resolution_gain_ticket_pmu.dart'
    show
        ResultatOfficielCourse,
        TicketAGainResoudre,
        resoudreGainTicketDepuisDonnees;
import 'resultat_officiel_repository.dart'
    show EntreeResultatOfficiel, IdentiteCoursePmu, ResultatOfficielRepository;

/// Une référence temporelle du contrat (§12).
///
/// ⚠️ CES QUATRE RÉFÉRENCES SONT DISTINCTES, et le restent : les deux
///    références PMU ne sont PAS l'équivalence `C = S`. L'équivalence porte sur
///    les états du MOTEUR (analyse de contrôle vs pronostic PMU) ; une
///    référence PMU désigne, elle, un classement publié par un tiers.
enum ReferenceTemporelle {
  /// ① IA initiale à T₀ — l'état A conservé.
  iaInitialeT0,

  /// ② PMU à T₀ — référence externe acquise à T₀.
  pmuT0,

  /// ③ IA + PMU à T−10 — l'état S conservé au verrou.
  iaPmuT10,

  /// ④ PMU à T−10 — référence externe acquise à T−10.
  pmuT10,
}

//   ★★ G.70 — les constantes de provenance `kProvenanceCotesInstantaneT0` et
//   `kProvenanceCotesActualisationT10` sont DÉFINIES dans
//   `laboratoire/lecture_cotes_reference.dart`, et RÉEXPORTÉES ici par
//   l'import ci-dessus. Deux définitions de la même provenance finiraient par
//   diverger, et une provenance qui diverge ne prouve plus rien.

/// Un état de pronostic, réduit à ce dont les indicateurs ont besoin.
///
/// ★ LA LECTURE EST SÉPARÉE DU CALCUL. Ce fichier lit ; `MesureM1M2M3`
///   calcule. Aucun indicateur n'est réimplémenté ici.
class EtatPronostic {
  const EtatPronostic({
    required this.cleIdentite,
    required this.reference,
    required this.classement,
    required this.instant,
    this.cotes = const <String, double>{},
    this.provenanceCotes,
    this.scoresNormalisesConserves,
  });

  final String cleIdentite;
  final ReferenceTemporelle reference;

  /// ★★ G.70 — ANOMALIE 7 (D7-C) : LES COTES AUTHENTIQUES DE **CETTE**
  ///     RÉFÉRENCE, quand elle en porte.
  ///
  /// ── LE DÉFAUT MESURÉ QUE CE CHAMP FERME ──────────────────────────────────
  /// `EtatPronostic` ne portait QUE le classement (`List<ZtPartant>` dont les
  /// `scoreIA` valent `0.0` pour toute référence PMU, cf. `_partant`). Le
  /// module `probabilites_trois_modes.dart` calculait alors un Softmax sur ces
  /// scores — c'est-à-dire sur RIEN. Mesuré par sonde : `pmuT0 top1 = null`.
  /// Une référence PMU ne se décrit pas par des scores IA : elle se décrit par
  /// des COTES. Ce champ est le seul endroit où elles entrent, et elles
  /// n'entrent QUE pour la référence qui les a réellement produites.
  ///
  /// ── LA RÈGLE DE DOMAINE, DÉCIDÉE ET NON DEVINÉE ─────────────────────────
  ///   · `pmuT0`  ne porte QUE les cotes de `cotes_t0` (l'instantané T₀) ;
  ///   · `pmuT10` ne porte QUE les cotes de `c56_actualisation.contenu['cotes']`
  ///     ET SEULEMENT si leur provenance et leur rattachement au verrou sont
  ///     DÉMONTRÉS ([provenanceCotes] le dit) ;
  ///   · jamais de substitution silencieuse d'une cote de T₀ à une référence
  ///     T−10 : c'est la consigne, et c'est ce que [provenanceCotes] rend
  ///     vérifiable.
  ///
  /// ⚠️ VIDE (`{}`) ⇒ cette référence n'a AUCUNE cote authentique. Le
  ///    consommateur doit alors publier `distributionIndisponible` avec un
  ///    motif explicite : il ne reconstruit JAMAIS une probabilité depuis le
  ///    seul classement — ce serait « inventer un marché ».
  final Map<String, double> cotes;

  /// Fourni par les lecteurs B et S. Une carte vide conserve le classement
  /// mais indique que les scores normalisés historiques manquent.
  /// Les états construits directement en mémoire gardent leur contrat.
  final Map<String, double>? scoresNormalisesConserves;

  /// D'où viennent [cotes]. `null` s'il n'y en a pas.
  ///
  /// Valeurs employées (constantes ci-dessous) :
  ///   · [kProvenanceCotesInstantaneT0]  — `c56_pronostic_initial.contenu`
  ///     → `cotes_t0`, scellé, pour `pmuT0` ;
  ///   · [kProvenanceCotesActualisationT10] — `c56_actualisation.contenu`
  ///     → `cotes`, provenance ET instant de calcul vérifiés, pour `pmuT10`.
  final String? provenanceCotes;

  bool get porteDesCotes => cotes.isNotEmpty;

  /// Le classement RÉEL, du rang 1 au dernier. Jamais retrié ici : l'ordre
  /// d'arrivée du service de projection fait foi.
  final List<ZtPartant> classement;

  /// Instant de production de l'état, tel que conservé.
  final String instant;

  bool get estVide => classement.isEmpty;

  /// Numéros du TOP n, dans l'ordre du classement.
  List<String> top(int n) => classement
      .take(n)
      .map((ZtPartant p) => p.numero)
      .toList(growable: false);

  /// Rang (1-based) d'un numéro, ou `null` s'il n'est pas classé.
  int? rangDe(String numero) {
    for (int i = 0; i < classement.length; i++) {
      if (classement[i].numero == numero) return i + 1;
    }
    return null;
  }
}

/// L'état d'une mesure : disponible avec ses valeurs, ou indisponible AVEC sa
/// cause. Jamais une valeur nulle déguisée en résultat.
class MesureIndisponible {
  const MesureIndisponible(this.cause);
  final String cause;

  @override
  String toString() => 'MesureIndisponible($cause)';
}

/// Le résultat d'une simulation comparative : soit une valeur, soit une
/// INDISPONIBILITÉ MOTIVÉE.
///
/// ⚠️ Pourquoi une classe plutôt qu'un simple `double?` : « pas de gain »
///    (`0.0`, un fait établi par le moteur) et « gain non déterminé » (aucune
///    conclusion possible) sont deux choses différentes. Les confondre
///    reviendrait à compter un cheval non-partant comme un échec de pronostic.
class ResultatSimule<T> {
  const ResultatSimule.disponible(this.valeur) : motifIndisponibilite = null;

  const ResultatSimule.indisponible(String this.motifIndisponibilite)
      : valeur = null;

  final T? valeur;
  final String? motifIndisponibilite;

  bool get estDisponible => motifIndisponibilite == null;

  @override
  String toString() => estDisponible
      ? 'ResultatSimule.disponible($valeur)'
      : 'ResultatSimule.indisponible($motifIndisponibilite)';
}

/// Issue d'un verdict, projetée dans un vocabulaire FERMÉ et LOCAL.
///
/// ⚠️ Cette énumération n'est PAS une seconde autorité : elle ne décide rien.
///    Elle nomme, pour l'affichage et l'agrégation, ce que les getters publics
///    de `VerdictGain` ont DÉJÀ établi. Aucun montant n'en est déduit.
///
/// La projection est totale et injective sur les quatre états réels du socle :
///
///   • `estNonDetermine`                     → [nonDetermine] ;
///   • `estGagne`                            → [attribue]    ;
///   • `aUnRemboursement`                    → [rembourse]   ;
///   • aucun des trois (perte établie)       → [perdu]       .
///
/// MESURÉ avant d'écrire cette projection : les trois sites de construction de
/// `VerdictGain.rembourse` garantissent `remboursement > 0` (`totalRembourse >
/// 0` ou `mise`), donc `aUnRemboursement` est vrai pour CHACUN d'eux. Et un
/// verdict `attribue` peut aussi porter un remboursement (Gagnant+Placé dont le
/// Placé est rendu) : on teste donc `estGagne` AVANT le remboursement, faute de
/// quoi un gain réel serait requalifié en remboursement.
///
/// Un remboursement n'est ni un gain ni une perte : les trois ne sont jamais
/// fusionnés, ni en comptage, ni en montant.
enum IssueSimulation {
  /// Gain attribué par le moteur — hors remboursement.
  attribue,

  /// Perte établie.
  perdu,

  /// Mise rendue par l'opérateur. Ce n'est PAS un gain.
  rembourse,

  /// Aucun montant démontrable — motif fermé côté moteur.
  nonDetermine,
}

/// L'issue d'une course pour une sélection donnée, sous une règle de pari
/// explicitement nommée et une mise identique.
///
/// ⚠️ CE N'EST PAS UN GAIN ENCAISSÉ. Aucun ticket de ce type n'a forcément été
///    joué. C'est le résultat qu'AURAIT produit la sélection si elle avait été
///    jouée à cette mise, selon les rapports officiels réellement publiés.
class ResultatSimulationPari {
  const ResultatSimulationPari({
    required this.libelleTypePari,
    required this.numerosJoues,
    required this.miseParCourse,
    required this.montantReverse,
    required this.montantGagne,
    required this.montantRembourse,
    required this.etat,
  });

  /// Libellé EXACT passé au moteur unique (`'Quinté+'`, `'Tiercé'`…).
  final String libelleTypePari;

  final List<int> numerosJoues;

  /// Mise identique pour toutes les courses comparées — condition de
  /// comparabilité. Elle est FOURNIE par l'appelant, jamais inventée ici.
  final double miseParCourse;

  /// Total reversé au joueur (gains + remboursements), tel que le moteur l'a
  /// établi (`VerdictGain.montantReverse`).
  final double montantReverse;

  /// Gains seuls, hors remboursements (`VerdictGain.total`).
  final double montantGagne;

  /// Remboursements seuls (`VerdictGain.remboursement`).
  final double montantRembourse;

  /// Issue projetée depuis `VerdictGain` — voir [IssueSimulation].
  final IssueSimulation etat;

  /// `true` seulement si une conclusion ferme a été établie.
  bool get estDetermine => etat != IssueSimulation.nonDetermine;

  /// `true` si le ticket a produit un gain (hors remboursement).
  bool get estGagnant => etat == IssueSimulation.attribue;

  /// Bénéfice net de CETTE course : `reversé − mise`.
  ///
  /// ⚠️ Peut être négatif : c'est le sens d'un ROI. Aucune valeur absolue.
  double get beneficeNet => montantReverse - miseParCourse;

  @override
  String toString() => 'ResultatSimulationPari($libelleTypePari, '
      '$numerosJoues, mise=$miseParCourse, reversé=$montantReverse, '
      'état=${etat.name})';
}

/// Bilan agrégé d'une simulation sur une COHORTE de courses.
///
/// ⚠️ Les effectifs sont publiés AVEC l'indicateur. Un taux calculé sur 3
///    courses n'a pas la même valeur qu'un taux calculé sur 300, et le lecteur
///    doit pouvoir le voir sans le deviner.
class BilanSimulation {
  const BilanSimulation({
    required this.libelleTypePari,
    required this.miseParCourse,
    required this.nbCoursesExaminees,
    required this.nbCoursesSimulables,
    required this.nbCoursesExclues,
    required this.motifsExclusion,
    required this.nbGagnantes,
    required this.nbPerdantes,
    required this.nbRemboursees,
    required this.nbNonDeterminees,
    required this.misesEngagees,
    required this.montantReverse,
  });

  final String libelleTypePari;
  final double miseParCourse;

  /// Courses soumises à la simulation.
  final int nbCoursesExaminees;

  /// Courses où le moteur a rendu un verdict EXPLOITABLE.
  final int nbCoursesSimulables;

  final int nbCoursesExclues;

  /// Motif lisible → nombre de courses. Jamais un total muet.
  final Map<String, int> motifsExclusion;

  final int nbGagnantes;
  final int nbPerdantes;
  final int nbRemboursees;
  final int nbNonDeterminees;

  /// `nbCoursesSimulables × miseParCourse`. Aucune mise inventée.
  final double misesEngagees;

  /// Somme des `montantReverse` des courses simulables.
  final double montantReverse;

  /// `true` si au moins une course a pu être simulée.
  bool get estExploitable => nbCoursesSimulables > 0;

  /// Bénéfice net de la cohorte.
  double get beneficeNet => montantReverse - misesEngagees;

  /// ROI = bénéfice / mises. `null` si aucune mise : on ne divise pas par 0.
  double? get roi =>
      misesEngagees > 0 ? beneficeNet / misesEngagees : null;

  /// Proportion de courses gagnantes parmi les courses SIMULABLES.
  ///
  /// ⚠️ Dénominateur = courses simulables, JAMAIS les courses examinées : les
  ///    exclusions ne sont ni des échecs ni des réussites.
  double? get tauxReussite => nbCoursesSimulables > 0
      ? nbGagnantes / nbCoursesSimulables
      : null;

  @override
  String toString() => 'BilanSimulation($libelleTypePari, '
      'simulables=$nbCoursesSimulables/$nbCoursesExaminees, '
      'gagnantes=$nbGagnantes, mises=$misesEngagees, '
      'reversé=$montantReverse)';
}

/// L'amplitude des variations de classement entre deux états.
///
/// ⚠️ CE N'EST PAS UN INDICATEUR D'AMÉLIORATION. Il mesure un DÉPLACEMENT.
///    Un cheval qui descend de 5 places et un cheval qui monte de 5 places
///    contribuent identiquement à `ecartMoyen` : c'est voulu, et c'est ce qui
///    empêche de lire une « amélioration » dans un simple mouvement.
class AmplitudeVariations {
  const AmplitudeVariations({
    required this.nbChevauxCommuns,
    required this.ecartMaximal,
    required this.ecartMoyen,
    required this.nbChevauxDeplaces,
  });

  /// Nombre de chevaux présents dans les DEUX états. C'est la taille de la
  /// cohorte réellement comparée — jamais le nombre total de partants.
  final int nbChevauxCommuns;

  final int ecartMaximal;
  final double ecartMoyen;

  /// Nombre de chevaux dont le rang a EFFECTIVEMENT changé.
  final int nbChevauxDeplaces;

  @override
  String toString() => 'AmplitudeVariations($nbChevauxCommuns chevaux, '
      'max=$ecartMaximal, moy=$ecartMoyen, déplacés=$nbChevauxDeplaces)';
}

/// Les mouvements entre deux classements.
class MouvementsClassement {
  const MouvementsClassement({
    required this.entrees,
    required this.sorties,
    required this.ordreIdentique,
    required this.champIdentique,
  });

  /// Numéros présents dans S mais pas dans B (modification du champ).
  final List<String> entrees;

  /// Numéros présents dans B mais pas dans S.
  final List<String> sorties;

  /// `true` si les chevaux COMMUNS sont dans le même ordre.
  final bool ordreIdentique;

  /// `true` si les deux états portent exactement le même ensemble de numéros.
  final bool champIdentique;

  /// `true` si le pronostic est IDENTIQUE : même champ ET même ordre.
  ///
  /// ⚠️ C'est cette conjonction, et elle seule, qui autorise à dire « aucun
  ///    changement ». Un même champ dans un ordre différent n'est PAS identique.
  bool get identique => champIdentique && ordreIdentique;

  @override
  String toString() {
    final String champ = champIdentique ? 'identique' : 'modifié';
    final String ordre = ordreIdentique ? 'identique' : 'modifié';
    return 'MouvementsClassement(champ=$champ, ordre=$ordre, '
        'entrées=$entrees, sorties=$sorties)';
  }
}

/// Sens de lecture d'un indicateur de performance.
///
/// ★ POURQUOI CE TYPE EXISTE, ET POURQUOI IL EST OBLIGATOIRE.
///
///   Les indicateurs n'ont pas tous le même sens. `indicateurTopN` et
///   `indicateurPremierCheval` rendent une valeur où **plus grand est
///   meilleur** ; `indicateurRangMoyen` rend un RANG, où **plus petit est
///   meilleur**. Comparer les deux avec la même règle de signe produirait une
///   qualification INVERSÉE : un ajustement qui améliore le rang moyen (donc
///   le fait BAISSER) serait déclaré « défavorable ».
///
///   Le sens est donc DÉCLARÉ par l'appelant, en même temps que l'indicateur.
///   Il n'est jamais deviné, et il n'existe aucun cas par défaut : les deux
///   valeurs doivent être nommées.
enum SensPerformance {
  /// Une valeur SUPÉRIEURE est une meilleure performance.
  superieurEstMeilleur,

  /// Une valeur INFÉRIEURE est une meilleure performance (`indicateurRangMoyen`).
  inferieurEstMeilleur,
}

/// Qualification d'un ajustement, POUR UN INDICATEUR DONNÉ.
///
/// ★ EXIGENCE CONTRACTUELLE : §5.5 du plan fonctionnel (l. 806-809) demande le
///   nombre d'ajustements « bénéfiques », « défavorables » et « sans effet ».
///   Voir ARB-52.
///
/// ⚠️ IL N'Y A AUCUN SCORE GLOBAL, AUCUNE PONDÉRATION, AUCUNE NOTE.
///    La qualification est PAR INDICATEUR et ne s'agrège jamais en une valeur
///    unique : un ajustement peut améliorer le TOP3 ET dégrader le TOP1, et les
///    deux qualifications coexistent sans être réconciliées de force.
///
/// ⚠️ AUCUN SEUIL. La règle est celle du SIGNE de `P(S) − P(B)`, après
///    application du [SensPerformance] déclaré. Pas de `0,01`, pas de
///    « marge significative », pas de bande morte : ce serait un seuil inventé.
///
/// ⚠️ ÉVOLUTION DU CLASSEMENT ≠ AMÉLIORATION DE PERFORMANCE. Un cheval qui
///    monte de trois places ne rend pas le pronostic meilleur : seule la
///    variation d'un indicateur rapporté au RÉSULTAT OFFICIEL AUTHENTIQUE
///    qualifie un ajustement. Les mouvements de classement sont mesurés par
///    `MouvementsClassement` / `AmplitudeVariations`, qui ne concluent RIEN sur
///    la performance.
enum QualificationAjustement {
  /// La performance mesurée s'est AMÉLIORÉE.
  benefique,

  /// La performance mesurée s'est DÉGRADÉE.
  defavorable,

  /// La performance mesurée est STRICTEMENT IDENTIQUE.
  ///
  /// ⚠️ Ce n'est PAS une absence d'information : les deux valeurs existent,
  ///    et elles sont égales. Distinct de [nonEvaluable].
  sansEffet,

  /// Au moins une des deux valeurs MANQUE : on ne peut pas conclure.
  ///
  /// ⚠️ Ce n'est PAS « sans effet ». Rendre `sansEffet` faute de données
  ///    reviendrait à compter une égalité qui n'a jamais été mesurée.
  nonEvaluable,
}

/// Le résultat de la qualification d'UN ajustement, pour UN indicateur.
///
/// ★ Les DEUX valeurs mesurées sont publiées avec la qualification : sans
///   elles, la qualification ne serait pas vérifiable. Un lecteur doit pouvoir
///   refaire `P(S) − P(B)` lui-même.
class AjustementQualifie {
  const AjustementQualifie({
    required this.libelleIndicateur,
    required this.sens,
    required this.valeurB,
    required this.valeurS,
    required this.qualification,
    required this.motif,
  });

  /// Nom de l'indicateur tel qu'il doit être lu par l'utilisateur.
  final String libelleIndicateur;

  /// Sens de lecture DÉCLARÉ pour cet indicateur.
  final SensPerformance sens;

  /// `P(B)` — performance de l'IA initiale. `null` si non mesurable.
  final double? valeurB;

  /// `P(S)` — performance de l'IA + PMU. `null` si non mesurable.
  final double? valeurS;

  final QualificationAjustement qualification;

  /// Motif lisible, jamais vide. Pour [QualificationAjustement.nonEvaluable],
  /// il nomme LAQUELLE des deux valeurs manque.
  final String motif;

  /// `P(S) − P(B)`, ou `null` si l'une des deux valeurs manque.
  double? get difference =>
      (valeurB == null || valeurS == null) ? null : valeurS! - valeurB!;

  @override
  String toString() => 'AjustementQualifie($libelleIndicateur, '
      'B=$valeurB, S=$valeurS, ${qualification.name}, ${sens.name})';
}

/// Décompte des ajustements pour UN indicateur.
///
/// ⚠️ Les effectifs sont publiés AVEC les catégories, et `nonEvaluable` n'est
///    jamais fondu dans `sansEffet`.
class BilanAjustements {
  const BilanAjustements({
    required this.libelleIndicateur,
    required this.sens,
    required this.nbBenefiques,
    required this.nbDefavorables,
    required this.nbSansEffet,
    required this.nbNonEvaluables,
  });

  final String libelleIndicateur;
  final SensPerformance sens;

  final int nbBenefiques;
  final int nbDefavorables;
  final int nbSansEffet;
  final int nbNonEvaluables;

  /// Courses réellement CONCLUES : les non-évaluables sont exclues.
  ///
  /// ⚠️ Dénominateur des taux, jamais le total examiné.
  int get nbEvalues => nbBenefiques + nbDefavorables + nbSansEffet;

  /// Toutes les courses soumises, évaluables ou non.
  int get nbExamines => nbEvalues + nbNonEvaluables;

  /// Proportion de bénéfiques parmi les courses ÉVALUÉES. `null` si aucune.
  double? get tauxBenefiques =>
      nbEvalues > 0 ? nbBenefiques / nbEvalues : null;

  double? get tauxDefavorables =>
      nbEvalues > 0 ? nbDefavorables / nbEvalues : null;

  double? get tauxSansEffet => nbEvalues > 0 ? nbSansEffet / nbEvalues : null;

  @override
  String toString() => 'BilanAjustements($libelleIndicateur, '
      'bénéfiques=$nbBenefiques, défavorables=$nbDefavorables, '
      'sansEffet=$nbSansEffet, nonÉvaluables=$nbNonEvaluables)';
}

/// Pourquoi une identité `ci_<16>` a — ou n'a pas — pu être rapprochée d'une
/// identité PMU authentique.
///
/// ⚠️ CE N'EST PAS UN DÉTAIL DE DIAGNOSTIC. « Aucune donnée » et « identité non
///    rapprochable » sont DEUX INDISPONIBILITÉS DIFFÉRENTES, et les fondre
///    ferait afficher « pas de résultat » là où le fait est « on ne sait pas à
///    quelle course PMU cette identité correspond ». La consigne exige que
///    l'indisponibilité soit DÉCLARÉE, pas maquillée.
enum MotifRapprochementIdentite {
  /// Aucune résolution n'a été tentée.
  nonTente,

  /// La clé d'identité fournie est vide : rien à rapprocher.
  cleVide,

  /// Identité retrouvée dans les composantes d'un `contenu` de `pronostics`
  /// (`identiteDepuisContenu` — le chemin DÉJÀ employé par la production).
  resolueParContenu,

  /// Identité retrouvée dans les entrées officielles conservées
  /// (`ResultatOfficielRepository`), par `cleCourseIdentite`.
  resolueParEntree,

  /// Aucune source existante ne porte cette identité. Ce n'est pas « pas de
  /// résultat » : c'est « course PMU inconnue ».
  introuvable,

  /// Deux identités PMU DISTINCTES se réclament de la même clé canonique. Une
  /// telle contradiction ne se tranche pas : on refuse de choisir.
  ambigu,

  /// La source porte une identité mais ses composantes se contredisent (date
  /// inexistante, numéros non positifs). Aucun rapprochement n'est tenté.
  contradictoire,

  /// L'identité lue est syntaxiquement présente mais invalide.
  invalide,
}

/// Ce que l'index de rapprochement retient pour UNE clé canonique `ci_<16>`.
///
/// ⚠️ `identites` est un `Set` : deux sources décrivant la MÊME course ne
///    doivent pas la faire passer pour ambiguë. L'égalité d'`IdentiteCoursePmu`
///    porte sur `(réunion, course, jour)` — c'est exactement la définition de
///    « la même course » retenue par l'utilisateur.
class ResolutionIdentitePmu {
  final Set<IdentiteCoursePmu> identites = <IdentiteCoursePmu>{};

  /// Motif de résolution retenu pour cette clé.
  MotifRapprochementIdentite motif = MotifRapprochementIdentite.nonTente;

  /// `true` si AU MOINS UNE source porte une identité inexploitable pour cette
  /// clé. Une telle contradiction interdit le rapprochement : elle n'est ni
  /// ignorée, ni arbitrée.
  bool contradictoire = false;

  /// `true` si l'identité provient des entrées officielles conservées.
  bool parEntree = false;

  /// La résolution publiée pour cette clé : identité ET motif, COHÉRENTS.
  ///
  /// ⚠️ Contradiction ⇒ refuse de choisir. Deux identités distinctes pour la
  ///    même clé canonique ⇒ refuse de choisir. Ensemble vide sans
  ///    contradiction ⇒ la source ne portait rien d'exploitable. Dans les trois
  ///    cas l'identité rendue est `null` : aucun rapprochement approximatif.
  ({IdentiteCoursePmu? identite, MotifRapprochementIdentite motif})
      get resolution {
    if (contradictoire) {
      return (
        identite: null,
        motif: MotifRapprochementIdentite.contradictoire,
      );
    }
    if (identites.length > 1) {
      return (identite: null, motif: MotifRapprochementIdentite.ambigu);
    }
    if (identites.isEmpty) {
      return (identite: null, motif: MotifRapprochementIdentite.invalide);
    }
    return (identite: identites.first, motif: motif);
  }
}

/// ★ E10-06 — ce que disent ENSEMBLE les deux sources d'arrivée officielle.
enum ConcordanceL0L1 {
  /// Aucune des deux sources ne porte d'arrivée.
  aucune,

  /// Une seule source porte une arrivée : rien à comparer.
  uneSeuleSource,

  /// Les deux sources portent la même arrivée.
  identiques,

  /// Les deux sources portent des arrivées DIFFÉRENTES sur les places
  /// qu'elles ont en commun.
  contradictoires,

  /// Mêmes premières places, mais L1 en connaît davantage que L0.
  l1PlusComplete,

  /// Mêmes premières places, mais L0 en connaît davantage que L1.
  l0PlusComplete,
}

/// ★ E10-06 — lecture d'une arrivée officielle, avec sa provenance et la
/// concordance des deux sources.
class LectureArriveeOfficielle {
  const LectureArriveeOfficielle({
    required this.arrivee,
    required this.source,
    required this.concordance,
  });

  /// L'arrivée RETENUE (règle inchangée : L0 d'abord, L1 sinon), ou `null`.
  final List<List<int>>? arrivee;

  /// `'L0'`, `'L1'`, ou `null` si aucune arrivée n'est retenue.
  final String? source;

  final ConcordanceL0L1 concordance;
}

/// ★ E10-07 — ce qu'une profondeur (TOP k) permet de dire.
enum EtatMesureProfondeur {
  /// La cohorte ne contient aucune course : il n'y a rien à mesurer.
  cohorteVide,

  /// Des courses existent, mais aucune ne réunit les deux états et un
  /// résultat officiel : la mesure est INDISPONIBLE faute de données.
  indisponible,

  /// Des courses ont été interrogées à cette profondeur, mais aucune n'a
  /// permis de conclure (arrivée officielle trop courte) : NON ÉVALUABLE.
  nonEvaluable,

  /// Au moins une course a été mesurée. La valeur affichée — même zéro —
  /// est une MESURE.
  mesuree,
}

class StatistiquesComparatives {
  StatistiquesComparatives({required DepotSqlite depot}) : _depot = depot;

  final DepotSqlite _depot;

  /// Courses dont la dernière actualisation retenue existe mais n'a pas pu
  /// être lue, avec le motif. Renseigné par [lireDernierEtatS].
  final Map<String, String> _etatsSIllisibles = <String, String>{};

  /// Motif pour lequel l'état S de [cleIdentite] est illisible, ou `null` s'il
  /// est lisible, absent, ou n'a pas encore été lu.
  String? motifEtatSIllisible(String cleIdentite) =>
      _etatsSIllisibles[cleIdentite];

  /// ★ NA-08 — courses dont l'état S est établi par la PREUVE d'un contrôle
  /// sans évolution (et non par une ligne d'actualisation), avec l'instant de
  /// ce contrôle. Renseigné par [lireDernierEtatS].
  final Map<String, String> _etatsSSansEvolution = <String, String>{};

  /// Instant du contrôle sans évolution qui établit l'état S de
  /// [cleIdentite], ou `null` si l'état S vient d'une actualisation, est
  /// absent, ou n'a pas encore été lu.
  String? preuveSansEvolution(String cleIdentite) =>
      _etatsSSansEvolution[cleIdentite];

  /// ★ NA-08 — pourquoi aucune actualisation ni preuve n'établit l'état S.
  final Map<String, String> _motifsSansEtatS = <String, String>{};

  /// Ce que la trace des contrôles dit d'une course SANS état S : `null` si
  /// aucun contrôle n'est tracé (ou si l'état S existe).
  String? motifControleSansEtatS(String cleIdentite) =>
      _motifsSansEtatS[cleIdentite];

  /// ★ NA-08 — état S établi par un contrôle SANS ÉVOLUTION, ou `null`.
  ///
  /// N'est appelé que lorsqu'AUCUNE actualisation n'est conservée. L'état
  /// n'est rendu que si TOUT ce qui suit est établi par des données
  /// conservées :
  ///   · une trace lisible porte un contrôle sans évolution ;
  ///   · ce contrôle a comparé à l'état initial A (aucun état B n'existe) ;
  ///   · son instant est lisible et, si un verrou existe, antérieur ou égal à
  ///     la cible T−10 ;
  ///   · le classement qu'il a produit est EXACTEMENT celui de l'état initial.
  /// Sinon `null`, et le motif est gardé. Une absence de trace n'est JAMAIS
  /// lue comme une évolution nulle.
  Future<EtatPronostic?> _lireEtatSSansEvolution(String cleIdentite) async {
    _etatsSSansEvolution.remove(cleIdentite);
    _motifsSansEtatS.remove(cleIdentite);
    //   ★ SOURCE UNIQUE : la validation de la preuve vit dans
    //     `PersistanceActualisationT0.lirePreuveSansEvolution`, lue aussi par
    //     la projection et la conservation.
    final LecturePreuveSansEvolution l =
        await PersistanceActualisationT0(_depot)
            .lirePreuveSansEvolution(cleIdentite);
    if (!l.etablie) {
      if (l.motif != null) _motifsSansEtatS[cleIdentite] = l.motif!;
      return null;
    }
    final EtatPronostic? b = await lireEtatB(cleIdentite);
    if (b == null) {
      _motifsSansEtatS[cleIdentite] =
          'preuve du contrôle incohérente avec l\'état initial';
      return null;
    }
    _etatsSSansEvolution[cleIdentite] = l.instant!;
    return EtatPronostic(
      cleIdentite: cleIdentite,
      reference: ReferenceTemporelle.iaPmuT10,
      classement: b.classement,
      scoresNormalisesConserves: b.scoresNormalisesConserves,
      instant: l.instant!,
    );
  }

  // ═══════════════════════════════════════════════════════════════════════
  //  1. LA LECTURE DES ÉTATS AUTHENTIQUES
  // ═══════════════════════════════════════════════════════════════════════

  /// Lit l'état B (IA initiale) réellement conservé pour une course.
  ///
  /// `null` si aucun état n'est conservé : la mesure sera INDISPONIBLE.
  Future<EtatPronostic?> lireEtatB(String cleIdentite) async {
    final List<Map<String, Object?>> lignes =
        await _depot.requeteBruteParametree(
      'SELECT p.id, p.instant_t0, s.numero, s.rang_initial, s.score_normalise '
      'FROM c56_pronostic_initial p '
      'JOIN c56_score_normalise s ON s.id_pronostic_initial = p.id '
      'WHERE p.cle_identite = ? '
      'ORDER BY s.rang_initial ASC',
      <Object?>[cleIdentite],
    );
    if (lignes.isEmpty) return null;

    final List<ZtPartant> classement = <ZtPartant>[];
    final Map<String, double> notes = <String, double>{};
    for (final Map<String, Object?> l in lignes) {
      final String? numeroLu = l['numero'] as String?;
      if (numeroLu == null || numeroLu.isEmpty) continue;
      final Object? valeur = l['score_normalise'];
      if (valeur is num && valeur.isFinite) notes[numeroLu] = valeur.toDouble();
      classement.add(_partant(numero: numeroLu));
    }
    if (classement.isEmpty) return null;

    return EtatPronostic(
      cleIdentite: cleIdentite,
      reference: ReferenceTemporelle.iaInitialeT0,
      classement: classement,
      scoresNormalisesConserves: Map<String, double>.unmodifiable(notes),
      instant: (lignes.first['instant_t0'] as String?) ?? '',
    );
  }

  /// Lit le dernier état S (IA + PMU) réellement conservé pour une course.
  ///
  /// ★ L'ÉTAT S TIENT LIEU DE C, par l'arbitrage λ = 0 (voir l'en-tête).
  ///   Aucun second état n'est lu, aucun n'est fabriqué.
  Future<EtatPronostic?> lireDernierEtatS(String cleIdentite) async {
    // ★ É10 renforcée (E10-05) — L'ÉTAT « T−10 » EST BORNÉ PAR LE VERROU.
    //
    //   Avant : la dernière actualisation était rendue, quelle que soit sa
    //   date. Le chemin d'écriture refuse déjà un instant postérieur au
    //   verrou ; la lecture ne le vérifiait pas. Désormais, quand un verrou
    //   existe, seule une actualisation antérieure ou égale à sa cible T−10
    //   peut être rendue. Une actualisation postérieure (donnée importée,
    //   altérée) n'est jamais substituée à l'état verrouillé : s'il n'en
    //   reste aucune, l'état est INDISPONIBLE (`null`).
    final List<Map<String, Object?>> entetes =
        await _depot.requeteBruteParametree(
      'SELECT a.id, a.instant_actualisation, a.contenu, '
      '(SELECT v.cible_t10 FROM c56_verrou v '
      ' WHERE v.id_pronostic_initial = p.id LIMIT 1) AS cible_t10 '
      'FROM c56_actualisation a '
      'JOIN c56_pronostic_initial p ON p.id = a.id_pronostic_initial '
      'WHERE p.cle_identite = ? '
      'ORDER BY a.instant_actualisation DESC LIMIT 50',
      <Object?>[cleIdentite],
    );
    // ★ NA-08 — aucune actualisation conservée : l'état S n'existe que si un
    //   contrôle SANS ÉVOLUTION est PROUVÉ. Avant, la course était exclue
    //   comme si elle n'avait jamais été contrôlée.
    if (entetes.isEmpty) return _lireEtatSSansEvolution(cleIdentite);
    _etatsSSansEvolution.remove(cleIdentite);
    _motifsSansEtatS.remove(cleIdentite);

    Map<String, Object?>? retenue;
    for (final Map<String, Object?> ligne in entetes) {
      final DateTime? cible =
          DateTime.tryParse((ligne['cible_t10'] as String?) ?? '');
      if (cible == null) {
        retenue = ligne; // aucun verrou : comportement antérieur
        break;
      }
      final DateTime? instant = DateTime.tryParse(
          (ligne['instant_actualisation'] as String?) ?? '');
      if (instant != null && !instant.isAfter(cible)) {
        retenue = ligne;
        break;
      }
    }
    if (retenue == null) return null;

    final Map<String, Object?> e = retenue;
    final String contenuBrut = (e['contenu'] as String?) ?? '';
    final LectureClassement lecture = lireClassementDepuisContenu(contenuBrut);
    if (lecture.motifIllisible != null) {
      // ★ PC-13 (E10-03) : l'actualisation EXISTE mais son contenu n'est pas
      //   lisible. L'état reste indisponible (`null`), et le motif est gardé :
      //   « illisible » n'est pas « absent ».
      _etatsSIllisibles[cleIdentite] = lecture.motifIllisible!;
      return null;
    }
    _etatsSIllisibles.remove(cleIdentite);
    final List<ZtPartant> classement = <ZtPartant>[
      for (final String n in lecture.numeros) _partant(numero: n),
    ];
    if (classement.isEmpty) return null;

    return EtatPronostic(
      cleIdentite: cleIdentite,
      reference: ReferenceTemporelle.iaPmuT10,
      classement: classement,
      scoresNormalisesConserves: lecture.scoresNormalises,
      instant: (e['instant_actualisation'] as String?) ?? '',
    );
  }

  // ═══════════════════════════════════════════════════════════════════════
  //  1.bis LES DEUX RÉFÉRENCES PMU — RÈGLE TEMPORELLE STRICTE
  // ═══════════════════════════════════════════════════════════════════════

  /// Lit une référence PMU conservée dans `c56_reference_externe`.
  ///
  /// ── LA RÈGLE, ET POURQUOI ELLE EST STRICTE ────────────────────────────
  ///
  ///   Le classement PMU de la référence [pmuT0] est celui qui était
  ///   DISPONIBLE À T₀, c'est-à-dire acquis AU PLUS TARD à `instant_t0`.
  ///   Celui de [pmuT10] est celui qui était disponible AU VERROU, c'est-à-dire
  ///   acquis avant `heure_depart − 10 min`, ce que la colonne
  ///   `disponible_avant_t10` établit déjà (`true` / `false` / `null`).
  ///
  ///   ⚠️ CONSÉQUENCE, ET C'EST LE POINT DÉLICAT :
  ///      on ne remplace JAMAIS une référence manquante par une référence plus
  ///      récente. Si la seule acquisition conservée date de T−3, elle ne peut
  ///      PAS servir de `pmuT0` : à T₀ elle n'existait pas encore. Le service
  ///      rend alors `null`, et l'indisponibilité est publiée telle quelle.
  ///
  ///   ⚠️ On n'exige PAS `acquis_le == instant_t0` : une acquisition antérieure
  ///      à T₀ était, elle aussi, disponible à T₀. L'exigence porte sur `<=`.
  ///
  /// ── CE QUE CETTE LECTURE NE FAIT PAS ──────────────────────────────────
  ///
  ///   • aucun recalcul : `classement` est lu tel que conservé (liste de
  ///     numéros, dans l'ordre publié par la source) ;
  ///   • aucune sélection par `retenu` : `retenu` dit si la référence a été
  ///     RETENUE pour le verrou, ce qui est une autre question. Un classement
  ///     non retenu reste un classement PMU réel, consultable ;
  ///   • aucune reconstruction : une référence absente reste absente.
  ///
  /// ── POURQUOI `auteur` N'EST PAS FILTRÉ ────────────────────────────────
  ///
  ///   Filtrer sur un auteur précis supposerait de connaître celui qui fait
  ///   foi, ce qui n'est établi nulle part dans le schéma. Filtrer au hasard
  ///   sélectionnerait une source arbitraire. On prend donc la référence la
  ///   PLUS RÉCENTE qui satisfait la contrainte temporelle, et l'auteur retenu
  ///   est PUBLIÉ dans l'état (`auteurSource`) pour que le lecteur sache de
  ///   quelle source il s'agit.
  Future<EtatPronostic?> lireReferencePmu({
    required String cleIdentite,
    required ReferenceTemporelle reference,
  }) async {
    if (reference != ReferenceTemporelle.pmuT0 &&
        reference != ReferenceTemporelle.pmuT10) {
      throw ArgumentError.value(
        reference,
        'reference',
        'lireReferencePmu ne sert que pmuT0 et pmuT10 ; '
            'iaInitialeT0 et iaPmuT10 ont leurs propres lectures',
      );
    }

    //   L'instant T₀ est nécessaire aux deux règles : pour pmuT0 c'est la
    //   borne, pour pmuT10 c'est le départ qui détermine le verrou.
    final List<Map<String, Object?>> entete =
        await _depot.requeteBruteParametree(
      //   ★★ G.70 — `contenu` est désormais lu : c'est LUI qui porte
      //   `cotes_t0`, la seule source de cotes de `pmuT0`.
      'SELECT p.id, p.instant_t0, p.heure_depart, p.contenu '
      'FROM c56_pronostic_initial p WHERE p.cle_identite = ? LIMIT 1',
      <Object?>[cleIdentite],
    );
    if (entete.isEmpty) return null;

    final String? idInitial = entete.first['id'] as String?;
    if (idInitial == null || idInitial.isEmpty) return null;

    final DateTime? instantT0 = _dateDepuis(entete.first['instant_t0']);
    if (instantT0 == null) {
      //   Sans T₀, la contrainte temporelle n'est pas vérifiable. On ne
      //   publie donc RIEN : une référence non vérifiée temporellement serait
      //   exactement la fuite que la consigne interdit.
      return null;
    }

    final List<Map<String, Object?>> lignes =
        await _depot.requeteBruteParametree(
      'SELECT auteur, classement, acquis_le, disponible_avant_t10 '
      'FROM c56_reference_externe '
      'WHERE id_pronostic_initial = ? '
      'ORDER BY acquis_le DESC',
      <Object?>[idInitial],
    );

    for (final Map<String, Object?> l in lignes) {
      final DateTime? acquisLe = _dateDepuis(l['acquis_le']);
      if (acquisLe == null) continue;

      if (reference == ReferenceTemporelle.pmuT0) {
        //   ⚠️ STRICTEMENT `<=` T₀. Une acquisition postérieure à T₀ ne peut
        //      pas être la référence de T₀ — on passe à la suivante, et s'il
        //      n'y en a pas, on rend `null`.
        if (acquisLe.isAfter(instantT0)) continue;
      } else {
        //   pmuT10 : la colonne `disponible_avant_t10` fait foi. Elle est
        //   tri-état ; seul `1` satisfait la contrainte. `null` (information
        //   absente) n'est PAS traité comme `1`.
        final Object? dispo = l['disponible_avant_t10'];
        if (dispo is! int || dispo != 1) continue;
      }

      final List<ZtPartant> classement =
          _classementDepuisListeNumeros(l['classement']);
      if (classement.isEmpty) continue;

      // ── ★★ G.70 — ANOMALIE 7 (D7-C) : LES COTES AUTHENTIQUES DE LA RÉFÉRENCE ──
      //
      //  · `pmuT0`  ← `c56_pronostic_initial.contenu['cotes_t0']`, et RIEN
      //    d'autre : c'est la décision de chantier — « les cotes `cotes_t0`
      //    alimentent EXCLUSIVEMENT `pmuT0` ».
      //  · `pmuT10` ← la ligne d'ACTUALISATION retenue par le verrou, par
      //    `_cotesActualisationRetenue`, qui exige provenance et rattachement
      //    DÉMONTRÉS. Jamais les cotes de T₀ : ce serait faire croire qu'un
      //    marché tardif était connu tôt.
      //
      //  ⚠️ Si aucune cote n'est établie, la table reste VIDE et l'état le dit
      //     (`porteDesCotes == false`). Le consommateur publiera
      //     `distributionIndisponible` avec un motif explicite, plutôt que de
      //     reconstruire une probabilité depuis le seul classement.
      LectureCotesReference? lectureCotes;
      if (reference == ReferenceTemporelle.pmuT0) {
        lectureCotes = lireCotesInstantaneT0(entete.first['contenu'], instantT0: instantT0);
      } else {
        lectureCotes = await _cotesActualisationRetenue(idInitial, acquisLe);
      }

      return EtatPronostic(
        cleIdentite: cleIdentite,
        reference: reference,
        classement: classement,
        instant: acquisLe.toUtc().toIso8601String(),
        cotes: lectureCotes.estDisponible
            ? lectureCotes.cotes
            : const <String, double>{},
        provenanceCotes:
            lectureCotes.estDisponible ? lectureCotes.provenance : null,
      );
    }

    return null;
  }

  /// ★★ G.70 — LES COTES DE LA RÉFÉRENCE `pmuT10`.
  ///
  /// Source UNIQUE : `c56_actualisation.contenu['cotes']` de la ligne que le
  /// VERROU T−10 retient — exactement la ligne que `lireDernierEtatS` retient
  /// pour le classement de l'état S. Les deux lectures désignent ainsi le MÊME
  /// instant, et l'écart entre elles ne peut pas devenir un décalage temporel
  /// silencieux.
  ///
  /// ⚠️ Aucune ligne retenue ⇒ table VIDE. Jamais un repli sur `cotes_t0`.
  Future<LectureCotesReference> _cotesActualisationRetenue(String idInitial, DateTime acquisLe) async {
    final List<Map<String, Object?>> lignes =
        await _depot.requeteBruteParametree(
      'SELECT a.instant_actualisation, a.contenu, '
      '(SELECT v.cible_t10 FROM c56_verrou v '
      ' WHERE v.id_pronostic_initial = a.id_pronostic_initial LIMIT 1) '
      ' AS cible_t10 '
      'FROM c56_actualisation a '
      'WHERE a.id_pronostic_initial = ? '
      'ORDER BY a.instant_actualisation DESC LIMIT 50',
      <Object?>[idInitial],
    );
    if (lignes.isEmpty) {
      return const LectureCotesReference.indisponible(kMotifCoteNonConservee);
    }

    //   La ligne retenue est choisie par la MÊME règle que `lireDernierEtatS` :
    //   la plus récente dont l'instant n'est PAS postérieur à la cible T−10.
    //   Sans date de verrou prouvée, la probabilité est indisponible.
    Map<String, Object?>? retenue;
    for (final Map<String, Object?> ligne in lignes) {
      final DateTime? cible = _dateDepuis(ligne['cible_t10']);
      if (cible == null || acquisLe.isAfter(cible)) continue;
      final DateTime? instant = _dateDepuis(ligne['instant_actualisation']);
      if (instant != null && !instant.isAfter(cible)) {
        retenue = ligne;
        break;
      }
    }
    if (retenue == null) {
      return const LectureCotesReference.indisponible(
        kMotifCoteNonConservee,
      );
    }

    return lireCotesActualisationT10(
      contenuBrut: retenue['contenu'],
      instantActualisation: retenue['instant_actualisation'] as String?,
      instantReferenceAttendu: null,
      idInitialAttendu: idInitial,
      cibleT10: retenue['cible_t10'] as String?,
    );
  }

  /// Les deux références PMU d'une course, chacune avec son indisponibilité
  /// propre.
  ///
  /// ⚠️ Les deux sont rendues SÉPARÉMENT : une course peut avoir une référence
  ///    à T₀ et aucune à T−10, ou l'inverse. Un `null` global masquerait cette
  ///    distinction.
  Future<Map<ReferenceTemporelle, EtatPronostic?>> lireReferencesPmu(
      String cleIdentite) async {
    return <ReferenceTemporelle, EtatPronostic?>{
      ReferenceTemporelle.pmuT0: await lireReferencePmu(
        cleIdentite: cleIdentite,
        reference: ReferenceTemporelle.pmuT0,
      ),
      ReferenceTemporelle.pmuT10: await lireReferencePmu(
        cleIdentite: cleIdentite,
        reference: ReferenceTemporelle.pmuT10,
      ),
    };
  }

  /// Les QUATRE références d'une course, chacune avec sa disponibilité.
  Future<Map<ReferenceTemporelle, EtatPronostic?>> lireQuatreReferences(
      String cleIdentite) async {
    final Map<ReferenceTemporelle, EtatPronostic?> pmu =
        await lireReferencesPmu(cleIdentite);
    return <ReferenceTemporelle, EtatPronostic?>{
      ReferenceTemporelle.iaInitialeT0: await lireEtatB(cleIdentite),
      ReferenceTemporelle.pmuT0: pmu[ReferenceTemporelle.pmuT0],
      ReferenceTemporelle.iaPmuT10: await lireDernierEtatS(cleIdentite),
      ReferenceTemporelle.pmuT10: pmu[ReferenceTemporelle.pmuT10],
    };
  }

  /// Lit `classement` de `c56_reference_externe`.
  ///
  /// ⚠️ FORMAT RÉEL, VÉRIFIÉ À LA SOURCE : ce n'est PAS du JSON. Le producteur
  ///    écrit `classement.join(',')` (`cleClassement`,
  ///    `lecture_externe_t0.dart:497`) — donc `"3,7,1"`.
  ///
  ///    Un premier jet de ce décodeur supposait une liste JSON. Il aurait rendu
  ///    un classement VIDE sur toute base réelle, et l'indisponibilité aurait
  ///    été publiée à tort. Le format est donc décodé pour ce qu'il est.
  ///
  /// ⚠️ L'ordre de la chaîne EST l'ordre du classement publié : elle n'est
  ///    jamais retriée. Aucun rang n'est recalculé, aucun cheval n'est ajouté.
  List<ZtPartant> _classementDepuisListeNumeros(Object? brut) {
    if (brut is! String) return const <ZtPartant>[];
    final String texte = brut.trim();
    if (texte.isEmpty) return const <ZtPartant>[];

    final List<ZtPartant> out = <ZtPartant>[];
    for (final String morceau in texte.split(',')) {
      final String num = morceau.trim();
      if (num.isEmpty) continue;
      //   Un numéro doit être un entier strictement positif. Toute autre
      //   valeur est ignorée plutôt que convertie : on ne fabrique pas un
      //   partant à partir d'une chaîne illisible.
      final int? n = int.tryParse(num);
      if (n == null || n <= 0) continue;
      out.add(_partant(numero: num));
    }
    return out;
  }

  /// Convertit un horodatage conservé en `DateTime`, ou `null`.
  ///
  /// ⚠️ `null` n'est jamais remplacé par « maintenant » : un horodatage
  ///    illisible rend la contrainte temporelle invérifiable, et
  ///    l'invérifiable ne doit pas passer pour vérifié.
  static DateTime? _dateDepuis(Object? brut) {
    if (brut is! String || brut.isEmpty) return null;
    return DateTime.tryParse(brut);
  }

  /// Extrait le classement d'un contenu d'actualisation, tel que conservé.
  ///
  /// Le numéro, le rang et le score normalisé sont relus. Les scores
  ///    ne sont pas réinterprétés ici.
  ///
  /// ★ É10 renforcée / PC-13 (NA-17, E10-03) — UN SEUL DÉCODEUR.
  ///
  ///   Ce contenu était relu par un décodeur maison, alors que
  ///   `projection_pronostics_pmu.dart` relit le même contenu avec
  ///   `jsonDecode`. Mesuré sur 17 contenus
  ///   (`journaux/E10_PC13_SONDE_DECODEUR_AVANT.log`) : les deux concordent
  ///   sur tous les contenus VALIDES, et divergent sur 11 contenus altérés,
  ///   que le décodeur maison acceptait :
  ///     • un rang illisible (`1-2`, `1e2e3`) devenait `0.0`, et le partant
  ///       disparaissait du classement SANS SIGNAL ;
  ///     • un contenu tronqué rendait un classement PARTIEL, présenté comme
  ///       complet.
  ///   Le décodeur standard refuse ces contenus : ils sont désormais
  ///   illisibles, avec un motif, au lieu d'être servis amputés.
  ///
  ///   De même, un partant dont le rang ou le numéro n'est pas exploitable
  ///   n'est plus retiré en silence : le classement entier est illisible.
  ///   Un classement auquel il manque un cheval n'est pas un classement.
  static LectureClassement lireClassementDepuisContenu(String contenuBrut) {
    if (contenuBrut.isEmpty) {
      return const LectureClassement.illisible('contenu vide');
    }
    final Object? decode;
    try {
      decode = jsonDecode(contenuBrut);
    } on FormatException catch (e) {
      return LectureClassement.illisible('contenu non décodable : ${e.message}');
    }
    if (decode is! Map) {
      return const LectureClassement.illisible('contenu non objet');
    }
    final Object? scores = decode['scores'];
    if (scores is! List) {
      return const LectureClassement.illisible('champ « scores » absent');
    }
    final List<({String numero, int rang})> entrees =
        <({String numero, int rang})>[];
    final Set<String> numeros = <String>{};
    final Map<String, double> notes = <String, double>{};
    for (final Object? o in scores) {
      if (o is! Map) {
        return const LectureClassement.illisible('score non objet');
      }
      final Object? n = o['numero'];
      final Object? r = o['rang'];
      if (n is! String || n.isEmpty) {
        return const LectureClassement.illisible('numéro de partant illisible');
      }
      if (r is! int) {
        return LectureClassement.illisible(
            'rang illisible pour le n° $n (${r == null ? 'absent' : r.runtimeType})');
      }
      if (!numeros.add(n)) {
        return LectureClassement.illisible('n° $n présent plusieurs fois');
      }
      final Object? valeur = o['score_normalise'];
      if (valeur is num && valeur.isFinite) notes[n] = valeur.toDouble();
      entrees.add((numero: n, rang: r));
    }
    entrees.sort((a, b) => a.rang.compareTo(b.rang));
    return LectureClassement.lisible(<String>[
      for (final ({String numero, int rang}) x in entrees) x.numero,
    ], Map<String, double>.unmodifiable(notes));
  }

  // ═══════════════════════════════════════════════════════════════════════
  //  1.ter RAPPROCHEMENT DES IDENTITÉS — LE PONT QUI MANQUAIT
  // ═══════════════════════════════════════════════════════════════════════
  //
  //  ── LE DÉFAUT MESURÉ QUE CE BLOC CORRIGE ────────────────────────────────
  //
  //  `[MESURÉ]` : le panneau transmettait `c56_pronostic_initial.cle_course`
  //  (`co_d77d1db067ebcbbc` — un CONDENSÉ) à `arriveeOfficielle`, qui attend
  //  une clé `R{réunion}C{course}_{ddmmyyyy}`. Les deux conventions sont
  //  IRRECONCILIABLES par simple jointure de texte :
  //
  //    • `co_<16 hex>` est calculé sur `date|R|C|hippodrome` ;
  //    • `R7C14_10122026` est la forme publiée par `TrackedCourse`.
  //
  //  Conséquence observée : le panneau annonçait « résultat officiel
  //  exploitable : 0 » alors qu'un résultat AUTHENTIQUE existait, et D1 à D4
  //  restaient invisibles à l'écran — non par défaut de calcul, mais par
  //  impossibilité de LIRE le résultat.
  //
  //  ── CE QUE CE BLOC NE FAIT PAS ──────────────────────────────────────────
  //
  //    • Il n'invente AUCUNE troisième convention : il n'emploie que
  //      `cleCourseIdentite` (clé de RAPPROCHEMENT), `identiteDepuisContenu`
  //      (lecture des composantes déjà employée par la production) et
  //      `IdentiteCoursePmu.courseKey` (forme exigée par les services PMU).
  //    • Il ne modifie NI le schéma, NI la capture T₀, NI `upsertCourse`, NI
  //      le moteur IA, NI le déclencheur T−10, NI la résolution des gains.
  //    • Il n'écrit RIEN : l'index est construit en mémoire, en lecture seule.
  //    • Il ne DÉPEND PAS de la table `courses` : les sources authentiques
  //      existantes suffisent. La correction doit fonctionner `courses` VIDE,
  //      et c'est explicitement éprouvé par la contre-épreuve CP-14.
  //    • Il n'effectue AUCUN rapprochement approximatif. Une identité absente,
  //      invalide, ambiguë ou contradictoire rend `null`, et l'indisponibilité
  //      est PUBLIÉE telle quelle par [MotifRapprochementIdentite].

  /// Une identité PMU, ou l'AVEU motivé de son absence.
  ///
  /// ⚠️ Le motif accompagne TOUJOURS la résolution : un `null` nu serait
  ///    interprété comme « pas de résultat », ce qui est un autre fait.
  ({IdentiteCoursePmu? identite, MotifRapprochementIdentite motif})
      _resoudre(MotifRapprochementIdentite motif, [IdentiteCoursePmu? id]) =>
          (identite: id, motif: motif);

  // L'arrivée postérieure à T0 ne doit jamais être recopiée dans T0.
  static Map<String, int> rangsDepuisGroupes(List<List<int>>? groupes) {
    final Map<String, int> rangs = <String, int>{};
    for (final List<int> groupe in groupes ?? const <List<int>>[]) {
      if (groupe.isEmpty) return const <String, int>{};
      final int rang = rangs.length + 1;
      for (final int n in groupe) {
        if (n <= 0 || rangs.containsKey('$n')) return const <String, int>{};
        rangs['$n'] = rang;
      }
    }
    return Map<String, int>.unmodifiable(rangs);
  }

  // Pour les trois lecteurs du laboratoire uniquement. Le format historique
  // plat ("3,7,1") de ces lecteurs garde son ordre. Lorsqu'un séparateur de
  // groupes est explicite ("1-2-3,4"), la dernière place peut être partagée.
  static Map<String, int> rangsDuLaboratoire(String texte) {
    final bool groupes = texte.contains('-');
    final List<List<int>> rangs = <List<int>>[];
    for (final bloc in texte.split(groupes ? '-' : ',')) {
      final List<int> ligne = <int>[];
      for (final jeton in bloc.split(',')) {
        final n = int.tryParse(jeton.trim());
        if (n == null || n < 1) return const <String, int>{};
        ligne.add(n);
      }
      rangs.add(ligne);
    }
    return rangsDepuisGroupes(rangs);
  }

  static int? placesDepuisBorne(int n) => placesPayeesReglementaires(
    nbInscrits: null,
    nbPartantsAnalyses: n,
  );

  Future<({Map<String, int> rangs, String source})> rangsPourBilan(
      String cle, Map<String, Object?> ligne) async {
    final Object? texte = ligne['arrivee_groupes'];
    if (texte is String && texte.trim().isNotEmpty &&
        ligne['arrivee_definitive'] == 1) {
      final rangs = rangsDuLaboratoire(texte);
      if (rangs.isNotEmpty) return (rangs: rangs, source: 'C56');
    }
    final IdentiteCoursePmu? id = await identitePmuPour(cle);
    if (id == null) {
      return (rangs: const <String, int>{}, source: 'identité non résolue');
    }
    final LectureArriveeOfficielle lu = lireArriveeOfficielle(id);
    final rangs = rangsDepuisGroupes(lu.arrivee);
    if (rangs.isEmpty) {
      return (rangs: rangs, source: 'arrivée non confirmée ou illisible');
    }
    return (rangs: rangs, source: lu.concordance == ConcordanceL0L1.contradictoires
        ? 'L0 retenue en désaccord avec L1' : lu.source!);
  }

  Future<({List<String> payes, String source})> placesPourComparaison(
      String cle, Map<String, Object?> ligne) async {
    final Object? n = ligne['nombre_partants'];
    final int? k = placesDepuisBorne(n is int ? n : 0);
    if (k == null) {
      return (payes: const <String>[], source: 'effectif réglementaire inconnu');
    }
    final lu = await rangsPourBilan(cle, ligne);
    if (lu.rangs.length < k) {
      return (payes: const <String>[],
          source: lu.rangs.isEmpty ? lu.source : 'arrivée incomplète');
    }
    return (payes: <String>[for (final e in lu.rangs.entries) if (e.value <= k) e.key],
        source: lu.source);
  }

  /// L'identité PMU authentique d'une course, retrouvée depuis sa clé
  /// d'identité canonique `ci_<16>`.
  ///
  /// Rend `null` ⇒ AUCUNE identité PMU ne peut être établie : l'indisponibilité
  /// est alors publiée par [dernierMotifRapprochement].
  ///
  /// ⚠️ L'INDEX EST CONSTRUIT UNE SEULE FOIS POUR TOUTE LA COHORTE
  ///    ([construireIndexIdentites]), JAMAIS par course : le coût est linéaire
  ///    en nombre d'entrées conservées, pas en `courses × entrées`.
  Future<IdentiteCoursePmu?> identitePmuPour(String cleIdentite) async {
    final ({IdentiteCoursePmu? identite, MotifRapprochementIdentite motif})
        r = await resoudreIdentitePmu(cleIdentite);
    dernierMotifRapprochement = r.motif;
    return r.identite;
  }

  /// La résolution COMPLÈTE — identité ET motif, en un seul appel.
  ///
  /// Le panneau emploie celle-ci : il a besoin des deux, et deux appels
  /// séparés pourraient laisser un motif périmé.
  Future<({IdentiteCoursePmu? identite, MotifRapprochementIdentite motif})>
      resoudreIdentitePmu(String cleIdentite) async {
    if (cleIdentite.trim().isEmpty) {
      return _resoudre(MotifRapprochementIdentite.cleVide);
    }

    final Map<String, ResolutionIdentitePmu> index =
        await construireIndexIdentites();

    final ResolutionIdentitePmu? r = index[cleIdentite];
    if (r == null) {
      return _resoudre(MotifRapprochementIdentite.introuvable);
    }
    //   ★ LA RÈGLE DE DÉCISION EST ÉCRITE UNE SEULE FOIS, dans
    //     `ResolutionIdentitePmu.resolution`. La réécrire ici créerait deux
    //     arbitrages susceptibles de diverger — et c'est exactement le genre
    //     d'écart qui attribuerait un résultat à la mauvaise course.
    return r.resolution;
  }

  /// L'INDEX DE RAPPROCHEMENT — `cle_identite` → identités PMU authentiques.
  ///
  /// Construit UNE fois, en lecture seule, à partir de DEUX sources déjà
  /// employées par la production, dans cet ordre :
  ///
  ///   ① les `contenu` de la table `pronostics`, lus par
  ///      [identiteDepuisContenu] — le chemin de `PurgePronosticsSqlite` et de
  ///      `ConservationComparativeT0._existeResultatOfficielPour` ;
  ///   ② les entrées officielles conservées dans
  ///      [ResultatOfficielRepository.toutesLesEntrees] — y compris celles qui
  ///      ne portent AUCUN rapport financier. Une arrivée officielle existe
  ///      sans rapport ; exclure une course des statistiques SPORTIVES pour
  ///      cette raison confondrait deux indisponibilités distinctes.
  ///
  /// ⚠️ `SELECT contenu FROM pronostics` est exécuté SANS filtre sur
  ///    `resultat_officiel` : un pronostic conservé décrit son identité même
  ///    lorsque son résultat n'a pas encore été enregistré. Le filtre
  ///    n'écarterait que des courses réellement résolues, ce qui ne sert ici à
  ///    rien et masquerait des identités.
  Future<Map<String, ResolutionIdentitePmu>> construireIndexIdentites() async {
    final Map<String, ResolutionIdentitePmu>? cache = _cacheIndexIdentites;
    if (cache != null) return cache;

    final Map<String, ResolutionIdentitePmu> index =
        <String, ResolutionIdentitePmu>{};

    void ajouter(String cle, IdentiteCoursePmu? id, bool invalide) {
      final ResolutionIdentitePmu r = index.putIfAbsent(
        cle,
        () => ResolutionIdentitePmu(),
      );
      if (invalide) {
        r.contradictoire = true;
        return;
      }
      if (id != null && id.estValide) r.identites.add(id);
    }

    // ── ① Les composantes conservées dans les `contenu` de `pronostics` ────
    final List<Map<String, Object?>> lignes = await _depot.requeteBruteParametree(
      'SELECT contenu FROM pronostics WHERE contenu IS NOT NULL',
      const <Object?>[],
    );
    for (final Map<String, Object?> ligne in lignes) {
      final Object? brut = ligne['contenu'];
      if (brut is! String || brut.trim().isEmpty) continue;
      //   Le contenu est lu TEL QUEL, jamais resérialisé : une resérialisation
      //   peut différer d'un octet et désigner une autre identité.
      final IdentiteCoursePmu? id = identiteDepuisContenu(brut);
      if (id == null) continue;
      final String cle = cleCourseIdentite(
        dateCourse: _isoDepuisIdentitePmu(id),
        reunion: id.numReunion,
        course: id.numCourse,
      );
      ajouter(cle, id, !id.estValide);
    }

    // ── ② Les entrées officielles conservées ───────────────────────────────
    for (final EntreeResultatOfficiel e
        in ResultatOfficielRepository.instance.toutesLesEntrees) {
      final IdentiteCoursePmu id = e.identite;
      final String cle = cleCourseIdentite(
        dateCourse: _isoDepuisIdentitePmu(id),
        reunion: id.numReunion,
        course: id.numCourse,
      );
      ajouter(cle, id, !id.estValide);
      if (id.estValide) {
        index[cle]!.motif = MotifRapprochementIdentite.resolueParEntree;
        index[cle]!.parEntree = true;
      }
    }

    //   Le motif `resolueParContenu` est conservé dès qu'une identité a été
    //   lue dans un `contenu` : c'est la source la plus ancienne, donc la plus
    //   proche du pronostic lui-même.
    for (final ResolutionIdentitePmu r in index.values) {
      if (!r.parEntree && r.identites.isNotEmpty) {
        r.motif = MotifRapprochementIdentite.resolueParContenu;
      }
    }

    _cacheIndexIdentites = index;
    return index;
  }

  Map<String, ResolutionIdentitePmu>? _cacheIndexIdentites;

  /// Motif de la DERNIÈRE résolution d'identité tentée.
  ///
  /// Publié pour que le panneau distingue « aucune donnée » de « identité non
  /// rapprochable » : ce sont deux indisponibilités différentes, et les fondre
  /// serait exactement la confusion que la consigne interdit.
  MotifRapprochementIdentite dernierMotifRapprochement =
      MotifRapprochementIdentite.nonTente;

  /// `AAAA-MM-JJ` depuis les composantes entières d'une identité PMU.
  ///
  /// ⚠️ Aucune locale, aucun `toString()` de `DateTime` : le format doit être
  ///    identique, à l'octet près, à celui attendu par `cleCourseIdentite`.
  static String _isoDepuisIdentitePmu(IdentiteCoursePmu identite) {
    final int annee = identite.date.year;
    final int mois = identite.date.month;
    final int jour = identite.date.day;
    return '${annee.toString().padLeft(4, '0')}-'
        '${mois.toString().padLeft(2, '0')}-'
        '${jour.toString().padLeft(2, '0')}';
  }

  // ═══════════════════════════════════════════════════════════════════════
  //  2. LE RÉSULTAT OFFICIEL — TOUJOURS AUTHENTIQUE, JAMAIS INVENTÉ
  // ═══════════════════════════════════════════════════════════════════════

  /// L'arrivée officielle réelle, quand elle existe.
  ///
  /// ⚠️ `null` = résultat NON DISPONIBLE. Ce n'est pas « aucun cheval n'a
  ///    gagné » : c'est « on ne sait pas ». Les mesures qui en dépendent
  ///    seront déclarées indisponibles.
  ///
  /// [cleCourse] est la clé de type `R1C6_ddmmyyyy` que le service d'arrivée
  /// utilise (`buildCourseKey`). Elle n'est PAS la clé d'identité `ci_<16>`.
  List<List<int>>? arriveeOfficielle(String cleCourse) {
    return ArriveeOfficielleService.instance.arrivee(cleCourse);
  }

  /// L'arrivée officielle d'une course désignée par son IDENTITÉ PMU, lue sur
  /// les DEUX sources authentiques de l'application.
  ///
  /// ═══════════════════════════════════════════════════════════════════════
  ///  POURQUOI DEUX SOURCES, ET POURQUOI AUCUNE N'EST UNE APPROXIMATION
  ///
  ///  `[MESURÉ]` — le panneau n'interrogeait que [ArriveeOfficielleService]
  ///  (niveau L0, alimenté par `zone_turf_service` à partir du programme PMU).
  ///  Or le moteur de simulation, lui, lit [ResultatOfficielRepository]
  ///  (niveau L1, alimenté par `ChaineFinanciereOfficielle`). Une course dont
  ///  le résultat a été obtenu par la chaîne financière — cas réel d'une course
  ///  dont le programme n'a pas été rechargé depuis l'appareil — possédait donc
  ///  une arrivée officielle AUTHENTIQUE en L1 et était néanmoins déclarée
  ///  « résultat indisponible » par les statistiques.
  ///
  ///  La consigne l'interdit explicitement : « Ne pas exclure une course des
  ///  statistiques sportives simplement parce que ses rapports financiers sont
  ///  indisponibles. » Le raisonnement vaut aussi dans l'autre sens — une
  ///  arrivée conservée quelque part ne doit pas être ignorée ailleurs.
  ///
  ///  ⚠️ LES DEUX SOURCES SONT LUES PAR LA MÊME IDENTITÉ, jamais par
  ///     ressemblance de texte. L0 est prioritaire (ordre inchangé pour la
  ///     production) ; L1 ne sert que de SECONDE source, jamais de
  ///     remplacement. Aucune arrivée n'est reconstruite ni interpolée.
  /// ═══════════════════════════════════════════════════════════════════════
  List<List<int>>? arriveeOfficiellePourIdentite(IdentiteCoursePmu identite) =>
      lireArriveeOfficielle(identite).arrivee;

  /// ★ E10-06 (12/12/2026) — LES DEUX SOURCES SONT LUES, ET COMPARÉES.
  ///
  /// Avant : dès que L0 répondait, L1 n'était pas consultée. Une divergence
  /// entre les deux sources n'était donc ni vue, ni comptée, ni affichée.
  ///
  /// ⚠️ LA RÈGLE DE PRIORITÉ N'EST PAS MODIFIÉE : L0 d'abord, L1 sinon.
  ///    L'arrivée rendue est exactement celle d'avant. Seule s'ajoute la
  ///    CONSTATATION de la concordance. Choisir autrement en cas de
  ///    contradiction serait une règle métier nouvelle.
  ///
  /// ⚠️ AUCUNE arrivée ⇒ `null`, jamais une liste vide présentée comme un
  ///    résultat : « on ne sait pas » et « aucun cheval n'est arrivé » sont
  ///    deux faits distincts.
  static LectureArriveeOfficielle lireArriveeOfficielle(
      IdentiteCoursePmu identite) {
    if (!identite.estValide) {
      return const LectureArriveeOfficielle(
          arrivee: null, source: null, concordance: ConcordanceL0L1.aucune);
    }
    final List<List<int>>? l0Brut =
        ArriveeOfficielleService.instance.arrivee(identite.courseKey);
    final EntreeResultatOfficiel? entree =
        ResultatOfficielRepository.instance.entreePourIdentite(identite);
    // Le chargement d'un shard ne garantit pas la confirmation du résultat.
    // Les rapports financiers ne sont pas requis pour un rang sportif.
    final List<List<int>>? l1Brut =
        entree != null && entree.arriveeDefinitive == true
            ? entree.arriveeGroupes
            : null;
    final List<List<int>>? l0 =
        (l0Brut != null && l0Brut.isNotEmpty) ? l0Brut : null;
    final List<List<int>>? l1 =
        (l1Brut != null && l1Brut.isNotEmpty) ? l1Brut : null;

    if (l0 == null && l1 == null) {
      return const LectureArriveeOfficielle(
          arrivee: null, source: null, concordance: ConcordanceL0L1.aucune);
    }
    if (l0 == null || l1 == null) {
      return LectureArriveeOfficielle(
        arrivee: l0 ?? l1,
        source: l0 != null ? 'L0' : 'L1',
        concordance: ConcordanceL0L1.uneSeuleSource,
      );
    }
    return LectureArriveeOfficielle(
      arrivee: l0,
      source: 'L0',
      concordance: comparerArrivees(l0, l1),
    );
  }

  /// Compare deux arrivées place par place. À l'intérieur d'une même place,
  /// l'ordre des ex æquo ne compte pas.
  static ConcordanceL0L1 comparerArrivees(
      List<List<int>> l0, List<List<int>> l1) {
    final int communs = l0.length < l1.length ? l0.length : l1.length;
    for (int i = 0; i < communs; i++) {
      final List<int> a = List<int>.from(l0[i])..sort();
      final List<int> b = List<int>.from(l1[i])..sort();
      if (a.length != b.length) return ConcordanceL0L1.contradictoires;
      for (int j = 0; j < a.length; j++) {
        if (a[j] != b[j]) return ConcordanceL0L1.contradictoires;
      }
    }
    if (l0.length == l1.length) return ConcordanceL0L1.identiques;
    return l1.length > l0.length
        ? ConcordanceL0L1.l1PlusComplete
        : ConcordanceL0L1.l0PlusComplete;
  }

  /// Libellé d'une concordance À SIGNALER, ou `null` s'il n'y a rien à
  /// signaler (aucune source, une seule, ou deux sources identiques).
  static String? libelleConcordance(ConcordanceL0L1 c) {
    switch (c) {
      case ConcordanceL0L1.contradictoires:
        return 'Résultat officiel : sources L0 et L1 contradictoires '
            '(L0 retenue, règle inchangée)';
      case ConcordanceL0L1.l1PlusComplete:
        return 'Résultat officiel : L1 plus complète que L0 '
            '(L0 retenue, règle inchangée)';
      case ConcordanceL0L1.l0PlusComplete:
        return 'Résultat officiel : L0 plus complète que L1';
      case ConcordanceL0L1.aucune:
      case ConcordanceL0L1.uneSeuleSource:
      case ConcordanceL0L1.identiques:
        return null;
    }
  }

  /// ★ E10-07 — état d'une profondeur, à partir de trois effectifs :
  /// courses de la cohorte, courses interrogées à cette profondeur, courses
  /// réellement mesurées.
  static EtatMesureProfondeur etatMesureProfondeur({
    required int nbCourses,
    required int examinables,
    required int mesurables,
  }) {
    if (mesurables > 0) return EtatMesureProfondeur.mesuree;
    if (examinables > 0) return EtatMesureProfondeur.nonEvaluable;
    if (nbCourses > 0) return EtatMesureProfondeur.indisponible;
    return EtatMesureProfondeur.cohorteVide;
  }

  static String libelleEtatProfondeur({
    required int nbCourses,
    required int examinables,
    required int mesurables,
  }) {
    switch (etatMesureProfondeur(
        nbCourses: nbCourses,
        examinables: examinables,
        mesurables: mesurables)) {
      case EtatMesureProfondeur.mesuree:
        return 'mesurée sur $mesurables course(s) — un zéro est une mesure';
      case EtatMesureProfondeur.nonEvaluable:
        return 'non évaluable : $examinables course(s) interrogée(s), '
            'arrivée trop courte pour cette profondeur';
      case EtatMesureProfondeur.indisponible:
        return 'indisponible : aucune course avec les deux états et un '
            'résultat officiel';
      case EtatMesureProfondeur.cohorteVide:
        return 'cohorte vide : aucune course';
    }
  }

  /// ★ PC-09 — bornes de l'intervalle de Wilson à 95 % de `succes/effectif`,
  /// en pourcentage. `—` si la proportion n'existe pas (effectif nul) : aucun
  /// intervalle n'est affiché pour une proportion qui n'a pas été mesurée.
  static String bornesWilson95(int succes, int effectif) {
    final IntervalleProportion? ic = intervalleWilson(succes, effectif);
    if (ic == null) return '—';
    return '[${(ic.bas * 100).toStringAsFixed(1)} ; '
        '${(ic.haut * 100).toStringAsFixed(1)}]';
  }

  /// `true` si l'arrivée officielle ne contient qu'un seul rang renseigné —
  /// c'est-à-dire que seul le vainqueur est connu.
  static bool _vainqueurConnu(List<List<int>> arrivee) {
    if (arrivee.isEmpty) return false;
    final List<int> premier = arrivee.first;
    return premier.isNotEmpty;
  }

  // ═══════════════════════════════════════════════════════════════════════
  //  3. PREMIER INDICATEUR : RÉUSSITE DU PREMIER CHEVAL
  // ═══════════════════════════════════════════════════════════════════════

  /// `P` — réussite du premier cheval : `1.0` si le numéro de tête du
  /// pronostic est le vainqueur officiel, `0.0` sinon, `null` si le résultat
  /// officiel n'est pas connu.
  ///
  /// ⚠️ `null` ET NON `0.0` : sans résultat officiel, on ne sait pas. Rendre
  ///    zéro reviendrait à compter une défaite qui n'a pas eu lieu.
  IndicateurPerformance indicateurPremierCheval(List<List<int>> arrivee) {
    return (List<ZtPartant> partants) {
      if (partants.isEmpty) return null;
      if (!_vainqueurConnu(arrivee)) return null;
      final String tete = partants.first.numero;
      final String vainqueur = '${arrivee.first.first}';
      return tete == vainqueur ? 1.0 : 0.0;
    };
  }

  /// Les numéros réellement arrivés, tous rangs confondus.
  ///
  /// ⚠️ Un rang absent (arrivée partielle) n'est PAS compté : il n'y a pas de
  ///    « non-arrivé » inventé pour compléter la liste.
  static Set<String> _arrives(List<List<int>> arrivee) {
    final Set<String> out = <String>{};
    for (final List<int> groupe in arrivee) {
      for (final int n in groupe) {
        out.add('$n');
      }
    }
    return out;
  }

  /// `P` — réussite du TOP n : proportion des n premiers chevaux du pronostic
  /// qui sont arrivés DANS LES n PREMIÈRES PLACES, dans `[0, 1]`. Sans ordre
  /// à l'intérieur de ces places.
  ///
  /// ★ C'est une PROPORTION, pas un comptage : elle reste comparable entre un
  ///   pronostic de 16 chevaux et un pronostic de 5, et `P(B)` et `P(S)`
  ///   portent sur la même échelle.
  ///
  /// ⚠️ Si l'arrivée officielle ne renseigne QUE le vainqueur, la mesure est
  ///    INDISPONIBLE pour n > 1 : on ne peut pas affirmer qu'un cheval n'est
  ///    pas arrivé alors qu'on ne connaît qu'une place.
  IndicateurPerformance indicateurTopN(List<List<int>> arrivee, int n) {
    return (List<ZtPartant> partants) {
      if (partants.isEmpty || n <= 0) return null;
      final List<List<int>> nonVides = <List<int>>[
        for (final List<int> g in arrivee)
          if (g.isNotEmpty) g,
      ];
      if (nonVides.isEmpty) return null;

      //   ★ LA GARDE PORTE SUR CE QUI EST EFFECTIVEMENT INTERROGÉ, PAS SUR n.
      //
      //   Défaut corrigé, mesuré par D2 et D4 : la garde comparait `n` aux
      //   places connues, alors que le nombre de chevaux réellement examinés
      //   vaut `pris = min(n, partants.length)`. Sur un champ de 3 partants,
      //   un TOP5 n'interroge que 3 chevaux et n'a besoin que de 3 places.
      //   La garde rendait pourtant `null` : un champ court était déclaré
      //   non mesurable pour une information qui était, en fait, disponible.
      //
      //   On calcule donc `pris` D'ABORD, et la garde porte sur `pris`.
      final int pris = partants.length < n ? partants.length : n;
      final int placesConnues = nonVides.length;
      if (pris > 1 && placesConnues < pris) {
        //   On ne peut pas prétendre qu'un cheval examiné n'est pas arrivé :
        //   la mesure serait fabriquée.
        return null;
      }

      // ★ É10 renforcée / PC-03 (NA-01) — PRÉSENCE PARMI LES n PREMIERS.
      //
      //   Avant : un cheval comptait s'il figurait dans l'arrivée publiée À
      //   N'IMPORTE QUELLE PLACE. Sur une arrivée complète de 10 chevaux, un
      //   pronostic exact et un pronostic inversé valaient tous deux 1,0 de
      //   TOP1 à TOP5 (mesuré, sonde S1). L'ancienne définition reste
      //   disponible sous son vrai nom : [indicateurPresenceArrivee].
      //
      //   Désormais : un cheval compte s'il est arrivé dans les `pris`
      //   premières places. Aucun ordre n'est exigé À L'INTÉRIEUR de ces
      //   places : c'est une réussite sans ordre.
      final Set<String> tete = _premieresPlaces(nonVides, pris);
      int trouves = 0;
      for (int i = 0; i < pris; i++) {
        if (tete.contains(partants[i].numero)) trouves++;
      }
      return trouves / pris;
    };
  }

  /// Numéros arrivés dans les [k] premières places. Un groupe d'ex æquo à
  /// cheval sur la limite est pris EN ENTIER : deux chevaux classés 3ᵉ ex æquo
  /// sont tous deux « dans les trois premiers ».
  static Set<String> _premieresPlaces(List<List<int>> nonVides, int k) {
    final Set<String> out = <String>{};
    for (final List<int> groupe in nonVides) {
      if (out.length >= k) break;
      for (final int n in groupe) {
        out.add('$n');
      }
    }
    return out;
  }

  /// RECOUVREMENT avec l'arrivée publiée — définition historique du « TOP n »
  /// (avant le 12/12/2026) : proportion des n premiers du pronostic qui
  /// figurent dans l'arrivée publiée, QUELLE QUE SOIT LEUR PLACE.
  ///
  /// ⚠️ Ce n'est pas une réussite à la profondeur n : quand l'arrivée publie
  ///    tout le champ, la valeur est 1,0 pour tout pronostic. Conservé pour la
  ///    comparaison avec les mesures antérieures, sous un nom qui dit ce qu'il
  ///    mesure.
  IndicateurPerformance indicateurPresenceArrivee(
      List<List<int>> arrivee, int n) {
    return (List<ZtPartant> partants) {
      if (partants.isEmpty || n <= 0) return null;
      final List<List<int>> nonVides = <List<int>>[
        for (final List<int> g in arrivee)
          if (g.isNotEmpty) g,
      ];
      if (nonVides.isEmpty) return null;
      final int pris = partants.length < n ? partants.length : n;
      if (pris > 1 && nonVides.length < pris) return null;
      final Set<String> arrives = _arrives(arrivee);
      int trouves = 0;
      for (int i = 0; i < pris; i++) {
        if (arrives.contains(partants[i].numero)) trouves++;
      }
      return trouves / pris;
    };
  }

  /// CLASSEMENT EXACT DANS L'ORDRE : `1.0` si les n premiers du pronostic sont
  /// les n premiers arrivés, à la même place ; `0.0` sinon ; `null` si l'on ne
  /// connaît pas n places. Un ex æquo occupe la même place : l'un ou l'autre
  /// des chevaux du groupe y est accepté.
  IndicateurPerformance indicateurOrdreExact(List<List<int>> arrivee, int n) {
    return (List<ZtPartant> partants) {
      if (partants.isEmpty || n <= 0) return null;
      final List<Set<String>> admis = <Set<String>>[];
      for (final List<int> g in arrivee) {
        if (g.isEmpty) continue;
        // Un groupe de k ex æquo occupe k rangs consécutifs.
        for (int i = 0; i < g.length; i++) {
          admis.add(<String>{for (final int x in g) '$x'});
        }
      }
      final int pris = partants.length < n ? partants.length : n;
      if (admis.length < pris) return null;
      final Set<String> vus = <String>{};
      for (int i = 0; i < pris; i++) {
        final String numero = partants[i].numero;
        if (!admis[i].contains(numero) || !vus.add(numero)) return 0.0;
      }
      return 1.0;
    };
  }

  /// Rang moyen des n premiers du pronostic, SANS pénalité arbitraire.
  ///
  /// ★ É10 renforcée / PC-03 (NA-09). [indicateurRangMoyen] donne 99 à un
  ///   cheval non classé : un seul non-classé domine la moyenne
  ///   ((1 + 2 + 99) / 3 = 34). Ici, un non-classé reçoit le rang MOYEN des
  ///   places que l'arrivée n'attribue pas : avec `c` chevaux classés sur un
  ///   champ de `N`, c'est `(c + 1 + N) / 2`. C'est l'espérance de son rang
  ///   si l'on ne sait rien d'autre. PLUS PETIT EST MEILLEUR.
  IndicateurPerformance indicateurRangMoyenCensure(
      List<List<int>> arrivee, int n) {
    return (List<ZtPartant> partants) {
      if (partants.isEmpty || n <= 0) return null;
      final Map<String, int> rangParNumero = <String, int>{};
      int classes = 0;
      for (final List<int> g in arrivee) {
        if (g.isEmpty) continue;
        final int rang = classes + 1;
        for (final int numero in g) {
          rangParNumero['$numero'] = rang;
        }
        classes += g.length;
      }
      if (classes == 0) return null;
      final int champ = partants.length > classes ? partants.length : classes + 1;
      final double rangNonClasse = (classes + 1 + champ) / 2;
      final int pris = partants.length < n ? partants.length : n;
      double somme = 0;
      for (int i = 0; i < pris; i++) {
        final int? r = rangParNumero[partants[i].numero];
        somme += r == null ? rangNonClasse : r.toDouble();
      }
      return somme / pris;
    };
  }

  /// `P` — rang moyen des n premiers chevaux dans l'arrivée officielle.
  ///
  /// ★ PLUS PETIT EST MEILLEUR. Le service `MesureM1M2M3` ne suppose aucun
  ///   sens de lecture : il calcule `P(C) − P(B)`, donc une valeur NÉGATIVE
  ///   signifie ici une AMÉLIORATION. C'est pourquoi les statistiques
  ///   publient aussi le sens de lecture (voir `sensDeLecture`).
  ///
  /// ⚠️ Un cheval du TOP n qui n'est PAS dans l'arrivée officielle reçoit un
  ///    rang de pénalité égal à `nonClasse`, fourni par l'appelant et TOUJOURS
  ///    supérieur à tout rang réel. On ne le remplace jamais par 0, qui
  ///    serait lu comme « premier ».
  IndicateurPerformance indicateurRangMoyen(
    List<List<int>> arrivee,
    int n, {
    required int nonClasse,
  }) {
    return (List<ZtPartant> partants) {
      if (partants.isEmpty || n <= 0) return null;
      final Set<String> arrives = _arrives(arrivee);
      if (arrives.isEmpty) return null;

      //   Rangs réels, par numéro.
      final Map<String, int> rangParNumero = <String, int>{};
      for (int g = 0; g < arrivee.length; g++) {
        for (final int numero in arrivee[g]) {
          rangParNumero['$numero'] = g + 1;
        }
      }

      final int pris = partants.length < n ? partants.length : n;
      int somme = 0;
      for (int i = 0; i < pris; i++) {
        somme += rangParNumero[partants[i].numero] ?? nonClasse;
      }
      return somme / pris;
    };
  }

  // ═══════════════════════════════════════════════════════════════════════
  //  4. PERFORMANCES PAR PROFONDEUR DE SÉLECTION
  // ═══════════════════════════════════════════════════════════════════════

  /// Profondeurs évaluées : celles des paris PMU réels, et pas d'autres.
  ///
  ///   1 → Simple Gagnant / Simple Placé ;
  ///   2 → Couplé Gagnant / Couplé Placé ;
  ///   3 → Tiercé ;
  ///   4 → Quarté+ ;
  ///   5 → Quinté+.
  ///
  /// ⚠️ Ce sont les MÊMES valeurs que `regleNbNumerosPourTypePari`
  ///    (`recommandation_pari_service.dart`), qui est la définition unique et
  ///    protégée. Elles sont recopiées ici comme CONSTANTE DE MESURE, pas comme
  ///    règle métier : `StatistiquesComparatives` ne décide jamais d'un pari.
  static const List<int> kProfondeursPari = <int>[1, 2, 3, 4, 5];

  /// Performance d'un état, à chaque profondeur de sélection.
  ///
  /// Rend une entrée par profondeur de [kProfondeursPari]. Une profondeur dont
  /// la mesure est INDISPONIBLE (arrivée partielle, état vide) porte `null` —
  /// elle n'est jamais omise et jamais remplacée par zéro, de sorte que
  /// l'absence soit visible à la place qu'elle occupe.
  ///
  /// ── ⚠️ LIMITE DE COUVERTURE, MESURÉE ET NON CONTOURNABLE ──────────────
  ///
  ///   Le TYPE DE PARI DÉCIDÉ n'est conservé NULLE PART :
  ///     · aucune colonne `type_pari` dans `c56_pronostic_initial`
  ///       (schémas v5 et v6 vérifiés) ;
  ///     · aucun champ de pari dans `InstantaneT0.toJson()`, donc rien dans la
  ///       colonne `contenu`.
  ///
  ///   Il est donc IMPOSSIBLE de mesurer « la performance des courses où l'IA
  ///   avait conseillé un Quinté+ ». Ce qui EST mesurable — et ce que fait
  ///   cette méthode — c'est la performance du classement conservé lorsqu'on
  ///   n'en retient que les k premiers. Un taux à k = 5 n'est PAS le taux des
  ///   Quinté+ conseillés : c'est le taux d'un TOP5 appliqué rétrospectivement.
  ///   Confondre les deux serait fabriquer une attribution de décision.
  Map<int, double?> performanceParProfondeur(
    EtatPronostic etat,
    List<List<int>> arrivee,
  ) {
    final Map<int, double?> resultat = <int, double?>{};
    for (final int k in kProfondeursPari) {
      resultat[k] = indicateurTopN(arrivee, k)(etat.classement);
    }
    return resultat;
  }

  /// Comparaison B → S à chaque profondeur de sélection.
  ///
  /// Rend une entrée par profondeur de [kProfondeursPari]. La valeur est
  /// `MesureM1M2M3` complète, ou `null` si l'un des deux états manque pour
  /// cette profondeur — jamais une mesure partielle.
  ///
  /// ⚠️ `P` est ici construit pour chaque profondeur ; l'arbitrage λ = 0 est
  ///    appliqué par `mesurerPourCourse`, en un seul endroit.
  Future<Map<int, MesuresM1M2M3?>> mesurerParProfondeur({
    required String cleIdentite,
    required String cleCourse,
    required List<List<int>> arrivee,
  }) async {
    final Map<int, MesuresM1M2M3?> resultat = <int, MesuresM1M2M3?>{};
    for (final int k in kProfondeursPari) {
      resultat[k] = await mesurerPourCourse(
        cleIdentite: cleIdentite,
        cleCourse: cleCourse,
        P: indicateurTopN(arrivee, k),
      );
    }
    return resultat;
  }

  /// Résultat comparatif complet pour une course, sur l'indicateur demandé.
  ///
  /// Rend `null` si l'un des états est absent : AUCUNE mesure n'est alors
  /// publiée, pas même partielle.
  /// ★ PC-16 (OPT-1) — ÉTATS B/S DÉJÀ LUS (paramètres optionnels).
  ///
  /// Le panneau lit déjà `b` et `s` UNE FOIS par course pour ses autres
  /// sections. Les rappeler par profondeur (5 fois) et par indicateur (5 fois
  /// de plus) produisait ~22 requêtes SQL par course là où 2 suffisent.
  ///
  /// ⚠️ AUCUNE SECONDE DÉFINITION DU CALCUL : le corps est inchangé, seule la
  ///    LECTURE est partagée quand l'appelant fournit déjà les états. Sans
  ///    paramètres, le comportement est exactement celui d'avant (relecture).
  Future<MesuresM1M2M3?> mesurerPourCourse({
    required String cleIdentite,
    required String cleCourse,
    required IndicateurPerformance P,
    EtatPronostic? bDejaLu,
    EtatPronostic? sDejaLu,
  }) async {
    final EtatPronostic? b = bDejaLu ?? await lireEtatB(cleIdentite);
    final EtatPronostic? s = sDejaLu ?? await lireDernierEtatS(cleIdentite);
    if (b == null || s == null) return null;

    //   ★ L'ARBITRAGE λ = 0, EXPRIMÉ ICI ET NULLE PART AILLEURS :
    //     C et S sont le même état. On passe donc `partantsS` deux fois.
    //     Ce n'est pas une commodité : c'est `S_i(t) = C_i(t)` écrit tel quel.
    return const MesureM1M2M3().mesurer(
      entree: EntreeMesure(
        partantsB: b.classement,
        partantsC: s.classement,
        partantsS: s.classement,
        lambda: 0.0,
      ),
      P: P,
    );
  }

  // ═══════════════════════════════════════════════════════════════════════
  //  6. LES INDICATEURS DE MOUVEMENT (sans aucun résultat officiel)
  // ═══════════════════════════════════════════════════════════════════════

  /// Amplitude des variations de classement entre B et S.
  ///
  /// Rend, pour chaque cheval présent dans les DEUX états, l'écart absolu de
  /// rang. `null` si aucun cheval n'est commun.
  ///
  /// ⚠️ Aucune conclusion d'amélioration n'est tirée d'une amplitude : une
  ///    amplitude élevée signifie que le classement a bougé, pas qu'il s'est
  ///    amélioré (§5 de la consigne : « aucune conclusion automatique
  ///    d'amélioration de notre IA à partir d'une simple variation »).
  AmplitudeVariations? amplitudeVariations(EtatPronostic b, EtatPronostic s) {
    final List<int> ecarts = <int>[];
    for (int i = 0; i < b.classement.length; i++) {
      final String numero = b.classement[i].numero;
      final int? rangS = s.rangDe(numero);
      if (rangS == null) continue;
      ecarts.add((i + 1 - rangS).abs());
    }
    if (ecarts.isEmpty) return null;

    int max = 0;
    int somme = 0;
    for (final int e in ecarts) {
      if (e > max) max = e;
      somme += e;
    }
    return AmplitudeVariations(
      nbChevauxCommuns: ecarts.length,
      ecartMaximal: max,
      ecartMoyen: somme / ecarts.length,
      nbChevauxDeplaces: ecarts.where((int e) => e > 0).length,
    );
  }

  /// Fréquence et nature des changements d'ordre entre B et S.
  ///
  /// ⚠️ « Pronostics identiques » et « changement d'ordre » sont deux faits
  ///    DISTINCTS : deux classements peuvent contenir les mêmes chevaux dans un
  ///    ordre différent.
  MouvementsClassement mouvements(EtatPronostic b, EtatPronostic s) {
    final Set<String> champB = <String>{
      for (final ZtPartant p in b.classement) p.numero,
    };
    final Set<String> champS = <String>{
      for (final ZtPartant p in s.classement) p.numero,
    };

    final List<String> entrees = <String>[
      for (final String n in champS)
        if (!champB.contains(n)) n,
    ]..sort();
    final List<String> sorties = <String>[
      for (final String n in champB)
        if (!champS.contains(n)) n,
    ]..sort();

    final List<String> ordreB = <String>[
      for (final ZtPartant p in b.classement)
        if (champS.contains(p.numero)) p.numero,
    ];
    final List<String> ordreS = <String>[
      for (final ZtPartant p in s.classement)
        if (champB.contains(p.numero)) p.numero,
    ];

    bool identique = ordreB.length == ordreS.length;
    if (identique) {
      for (int i = 0; i < ordreB.length; i++) {
        if (ordreB[i] != ordreS[i]) {
          identique = false;
          break;
        }
      }
    }

    return MouvementsClassement(
      entrees: entrees,
      sorties: sorties,
      ordreIdentique: identique,
      champIdentique: entrees.isEmpty && sorties.isEmpty,
    );
  }

  // ═══════════════════════════════════════════════════════════════════════
  //  4.bis · CATÉGORISATION DES AJUSTEMENTS — §5.5, ARB-52
  //
  //  ★ CE QUE CETTE SECTION FAIT, ET RIEN DE PLUS.
  //  Elle qualifie, POUR UN INDICATEUR DONNÉ, l'effet d'un ajustement sur la
  //  PERFORMANCE RÉELLEMENT MESURÉE. Elle ne calcule aucune performance : les
  //  deux valeurs `P(B)` et `P(S)` lui sont FOURNIES, ou sont obtenues par un
  //  indicateur déjà existant (`indicateurTopN`, `indicateurPremierCheval`,
  //  `indicateurRangMoyen`) appliqué aux états réellement conservés.
  //
  //  ⚠️ ELLE N'ÉCRIT RIEN, NE MODIFIE AUCUN POIDS, NE TOUCHE À AUCUN SEUIL.
  //     C'est une statistique d'OBSERVATION. L'apprentissage n'en dépend pas.
  // ═══════════════════════════════════════════════════════════════════════

  /// Qualifie l'effet d'un ajustement sur UN indicateur, à partir des deux
  /// valeurs déjà mesurées.
  ///
  /// `[DÉCIDÉ]` La règle est celle du **signe** de `P(S) − P(B)`, après
  /// application du [sens] **déclaré**. **Aucun seuil** n'intervient :
  /// l'égalité est l'égalité exacte des `double` mesurés, telle que la produit
  /// l'arithmétique du moteur. On ne qualifie pas « presque égal ».
  ///
  /// ⚠️ Le `sens` est un paramètre OBLIGATOIRE, sans valeur par défaut. C'est
  ///    délibéré : `indicateurRangMoyen` s'améliore quand sa valeur BAISSE, et
  ///    un sens supposé produirait une qualification inversée, silencieusement.
  static AjustementQualifie qualifierAjustement({
    required String libelleIndicateur,
    required SensPerformance sens,
    required double? valeurB,
    required double? valeurS,
  }) {
    // ── ① NON ÉVALUABLE : une des deux valeurs manque. ──────────────────
    //
    //  ⚠️ On NOMME laquelle. Dire « données insuffisantes » sans dire quoi
    //     interdirait de savoir si le défaut est côté B ou côté S.
    if (valeurB == null || valeurS == null) {
      final String manque;
      if (valeurB == null && valeurS == null) {
        manque = 'P(B) et P(S) manquent';
      } else if (valeurB == null) {
        manque = 'P(B) manque (IA initiale non mesurable)';
      } else {
        manque = 'P(S) manque (IA + PMU non mesurable)';
      }
      return AjustementQualifie(
        libelleIndicateur: libelleIndicateur,
        sens: sens,
        valeurB: valeurB,
        valeurS: valeurS,
        qualification: QualificationAjustement.nonEvaluable,
        motif: '$libelleIndicateur : non évaluable — $manque.',
      );
    }

    final double difference = valeurS - valeurB;

    // ── ② SANS EFFET : égalité STRICTE. ─────────────────────────────────
    //
    //  ⚠️ Aucune tolérance. Une tolérance fixerait un seuil, et un seuil est
    //     précisément ce que le contrat interdit d'inventer. Si deux valeurs
    //     sont numériquement égales, elles le sont ; sinon la différence est
    //     publiée telle qu'elle est mesurée.
    if (difference == 0.0) {
      return AjustementQualifie(
        libelleIndicateur: libelleIndicateur,
        sens: sens,
        valeurB: valeurB,
        valeurS: valeurS,
        qualification: QualificationAjustement.sansEffet,
        motif: '$libelleIndicateur : sans effet — P(S) = P(B) = $valeurB.',
      );
    }

    // ── ③ BÉNÉFIQUE ou DÉFAVORABLE : le signe, APRÈS application du sens. ──
    //
    //  ★ C'EST ICI QUE LE SENS COMPTE, ET NULLE PART AILLEURS.
    //    · superieurEstMeilleur : une différence POSITIVE améliore.
    //    · inferieurEstMeilleur : une différence NÉGATIVE améliore (rang).
    //  Inverser cette lecture déclarerait « défavorable » un ajustement qui
    //  fait baisser le rang moyen, c'est-à-dire qui l'améliore.
    final bool ameliore = sens == SensPerformance.superieurEstMeilleur
        ? difference > 0.0
        : difference < 0.0;

    return AjustementQualifie(
      libelleIndicateur: libelleIndicateur,
      sens: sens,
      valeurB: valeurB,
      valeurS: valeurS,
      qualification: ameliore
          ? QualificationAjustement.benefique
          : QualificationAjustement.defavorable,
      motif: ameliore
          ? '$libelleIndicateur : bénéfique — P(B)=$valeurB → P(S)=$valeurS '
              '(sens : ${sens == SensPerformance.superieurEstMeilleur ? "supérieur = meilleur" : "inférieur = meilleur"}).'
          : '$libelleIndicateur : défavorable — P(B)=$valeurB → P(S)=$valeurS '
              '(sens : ${sens == SensPerformance.superieurEstMeilleur ? "supérieur = meilleur" : "inférieur = meilleur"}).',
    );
  }

  /// Qualifie l'ajustement pour une course et un indicateur, en LISANT les
  /// états réellement conservés.
  ///
  /// Rend un [AjustementQualifie]. Si l'un des états est absent, la
  /// qualification est [QualificationAjustement.nonEvaluable] et le motif le
  /// dit — jamais `null`, pour que l'appelant n'ait pas à interpréter une
  /// absence.
  ///
  /// ⚠️ COHORTES APPARIÉES : les deux valeurs portent sur LA MÊME course, avec
  ///    LE MÊME indicateur et LE MÊME résultat officiel. Sans cette condition,
  ///    la comparaison n'aurait aucun sens.
  /// ★ PC-16 (OPT-1) — `bDejaLu`/`sDejaLu` : mêmes états que ceux déjà lus
  /// par l'appelant. `cleIdentite` reste nécessaire au seul MOTIF
  /// d'indisponibilité (il lit les traces). Corps inchangé.
  Future<AjustementQualifie> qualifierAjustementPourCourse({
    required String libelleIndicateur,
    required String cleIdentite,
    required SensPerformance sens,
    required IndicateurPerformance P,
    EtatPronostic? bDejaLu,
    EtatPronostic? sDejaLu,
  }) async {
    final EtatPronostic? b = bDejaLu ?? await lireEtatB(cleIdentite);
    final EtatPronostic? s = sDejaLu ?? await lireDernierEtatS(cleIdentite);
    if (b == null || s == null) {
      return AjustementQualifie(
        libelleIndicateur: libelleIndicateur,
        sens: sens,
        valeurB: null,
        valeurS: null,
        qualification: QualificationAjustement.nonEvaluable,
        motif: '$libelleIndicateur : non évaluable — '
            '${b == null ? "état IA initial (B) absent" : (motifEtatSIllisible(cleIdentite) != null ? "actualisation conservée mais illisible (S) : ${motifEtatSIllisible(cleIdentite)}" : "aucune actualisation conservée (S)")}.',
      );
    }
    return qualifierAjustement(
      libelleIndicateur: libelleIndicateur,
      sens: sens,
      valeurB: P(b.classement),
      valeurS: P(s.classement),
    );
  }

  /// Les indicateurs de performance PUBLIÉS, avec leur sens de lecture.
  ///
  /// ★ C'EST LA LISTE DE RÉFÉRENCE de la catégorisation : elle ne contient que
  ///   des indicateurs DÉJÀ implémentés dans ce fichier, et chacun y est
  ///   accompagné du sens qui lui revient. Aucun indicateur nouveau n'est
  ///   inventé pour les besoins de la catégorisation.
  ///
  /// ⚠️ `nonClasse` est celui déjà retenu par le panneau (99) : il est
  ///    SUPÉRIEUR à tout rang réel, donc un cheval non arrivé est
  ///    correctement pénalisé. Il n'est jamais remplacé par 0.
  ///
  /// ⚠️ Méthode d'INSTANCE, et non `static` : les indicateurs sont des méthodes
  ///    d'instance de cette classe. Les rendre statiques ici exigerait de
  ///    dupliquer leur corps, ce qui créerait une SECONDE vérité de calcul.
  ///    Les indicateurs étant purs (ils ne touchent jamais `_depot`), les
  ///    appeler sur `this` est sans effet de bord.
  Map<String, (IndicateurPerformance, SensPerformance)> indicateursQualifiables({
    required List<List<int>> arrivee,
    int nonClasse = 99,
  }) {
    return <String, (IndicateurPerformance, SensPerformance)>{
      'Premier cheval (gagnant)': (
        indicateurPremierCheval(arrivee),
        SensPerformance.superieurEstMeilleur,
      ),
      'TOP1': (
        indicateurTopN(arrivee, 1),
        SensPerformance.superieurEstMeilleur,
      ),
      'TOP3': (
        indicateurTopN(arrivee, 3),
        SensPerformance.superieurEstMeilleur,
      ),
      'TOP5': (
        indicateurTopN(arrivee, 5),
        SensPerformance.superieurEstMeilleur,
      ),
      // ★ PC-03 (NA-09) : rang moyen sans la pénalité arbitraire de 99.
      //   `nonClasse` reste accepté pour la compatibilité des appelants.
      'Rang moyen TOP3': (
        indicateurRangMoyenCensure(arrivee, 3),
        // ★ SENS INVERSÉ, ET IL EST DÉCLARÉ ICI, PAS SUPPOSÉ.
        SensPerformance.inferieurEstMeilleur,
      ),
    };
  }

  /// Qualifie les ajustements d'UNE course sur TOUS les indicateurs publiés.
  ///
  /// ★ Rend une entrée PAR INDICATEUR. Aucune agrégation, aucune note globale :
  ///   un ajustement peut améliorer le TOP3 et dégrader le TOP1, et les deux
  ///   qualifications sont rendues telles quelles.
  /// ★ PC-16 (OPT-1) — `bDejaLu`/`sDejaLu` : la boucle appelait
  /// `qualifierAjustementPourCourse` N fois, donc relisait B et S N fois.
  /// Ici les deux états sont lus UNE fois par l'appelant et passés tels
  /// quels. Corps inchangé, aucune valeur nouvelle.
  Future<Map<String, AjustementQualifie>> qualifierAjustementsCourse({
    required String cleIdentite,
    required List<List<int>> arrivee,
    int nonClasse = 99,
    EtatPronostic? bDejaLu,
    EtatPronostic? sDejaLu,
  }) async {
    final Map<String, (IndicateurPerformance, SensPerformance)> indicateurs =
        indicateursQualifiables(arrivee: arrivee, nonClasse: nonClasse);
    final Map<String, AjustementQualifie> resultat =
        <String, AjustementQualifie>{};
    for (final MapEntry<String, (IndicateurPerformance, SensPerformance)> e
        in indicateurs.entries) {
      resultat[e.key] = await qualifierAjustementPourCourse(
        libelleIndicateur: e.key,
        cleIdentite: cleIdentite,
        sens: e.value.$2,
        P: e.value.$1,
        bDejaLu: bDejaLu,
        sDejaLu: sDejaLu,
      );
    }
    return resultat;
  }

  /// Agrège des qualifications DÉJÀ produites, par indicateur.
  ///
  /// ⚠️ AUCUN SCORE GLOBAL N'EST CALCULÉ. Le résultat est une carte
  ///    indicateur → décompte, et rien d'autre. Sommer des « bénéfiques » de
  ///    nature différente (une proportion de TOP3 et un rang moyen) produirait
  ///    un nombre qui ne veut rien dire.
  static Map<String, BilanAjustements> agregerAjustements(
    Iterable<Map<String, AjustementQualifie>> parCourse,
  ) {
    //  Les libellés et sens sont pris sur les qualifications réellement
    //  observées : on n'invente aucune entrée pour un indicateur jamais mesuré.
    final Map<String, BilanAjustements> resultat = <String, BilanAjustements>{};
    final Map<String, int> benefiques = <String, int>{};
    final Map<String, int> defavorables = <String, int>{};
    final Map<String, int> sansEffet = <String, int>{};
    final Map<String, int> nonEvaluables = <String, int>{};
    final Map<String, SensPerformance> sens = <String, SensPerformance>{};

    for (final Map<String, AjustementQualifie> course in parCourse) {
      for (final AjustementQualifie a in course.values) {
        sens[a.libelleIndicateur] = a.sens;
        benefiques[a.libelleIndicateur] =
            (benefiques[a.libelleIndicateur] ?? 0) +
            (a.qualification == QualificationAjustement.benefique ? 1 : 0);
        defavorables[a.libelleIndicateur] =
            (defavorables[a.libelleIndicateur] ?? 0) +
            (a.qualification == QualificationAjustement.defavorable ? 1 : 0);
        sansEffet[a.libelleIndicateur] = (sansEffet[a.libelleIndicateur] ?? 0) +
            (a.qualification == QualificationAjustement.sansEffet ? 1 : 0);
        nonEvaluables[a.libelleIndicateur] =
            (nonEvaluables[a.libelleIndicateur] ?? 0) +
            (a.qualification == QualificationAjustement.nonEvaluable ? 1 : 0);
      }
    }

    for (final String libelle in sens.keys) {
      resultat[libelle] = BilanAjustements(
        libelleIndicateur: libelle,
        sens: sens[libelle]!,
        nbBenefiques: benefiques[libelle] ?? 0,
        nbDefavorables: defavorables[libelle] ?? 0,
        nbSansEffet: sansEffet[libelle] ?? 0,
        nbNonEvaluables: nonEvaluables[libelle] ?? 0,
      );
    }
    return resultat;
  }

  // ═══════════════════════════════════════════════════════════════════════
  //  5. SIMULATION COMPARATIVE — RAPPORTS OFFICIELS RÉELLEMENT PUBLIÉS
  // ═══════════════════════════════════════════════════════════════════════

  /// Les règles de pari simulables, avec le libellé EXACT attendu par le
  /// référentiel central (`referentiel_paris_pmu.dart`).
  ///
  /// ⚠️ Pourquoi ces cinq-là : ce sont les seules dont la taille de
  ///    combinaison égale une profondeur de classement (1 à 5) ET dont le
  ///    libellé est répertorié. Chaque libellé a été vérifié présent dans
  ///    `kLibellesHistoriquesVersTypePmu` — aucun n'est supposé reconnu.
  ///
  /// ⚠️ Ce que cette table NE fait PAS : elle ne prétend pas que ces paris ont
  ///    été conseillés ni joués. C'est un jeu de RÈGLES de simulation.
  static const Map<int, String> kLibellePariParProfondeur = <int, String>{
    1: 'Simple Gagnant',
    2: 'Couplé Gagnant',
    3: 'Tiercé',
    4: 'Quarté+',
    5: 'Quinté+',
  };

  /// Résout, pour une course, ce qu'aurait produit une sélection jouée selon un
  /// libellé de pari et une mise donnés — à partir des rapports officiels
  /// RÉELLEMENT conservés.
  ///
  /// Rend :
  ///   • `ResultatSimule.indisponible` si aucun résultat officiel exploitable
  ///     n'est conservé, ou si le moteur prononce `nonDetermine` ;
  ///   • `ResultatSimule.disponible(ResultatSimulationPari)` sinon.
  ///
  /// ⚠️ AUCUN montant n'est calculé ici. Tous viennent du `VerdictGain` du
  ///    moteur unique (`resoudreGainTicketDepuisDonnees`). Ce fichier ne
  ///    multiplie jamais une mise par un dividende.
  ///
  /// ⚠️ `libelleTypePari` est passé TEL QUEL au moteur. Si le libellé n'est pas
  ///    répertorié, le moteur refuse — il ne substitue aucun type par défaut,
  ///    et la simulation est alors déclarée indisponible avec le motif du
  ///    refus. C'est le comportement voulu : aucun type n'est inventé.
  ResultatSimule<ResultatSimulationPari> simulerPari({
    required String courseKey,
    required String libelleTypePari,
    required List<ZtPartant> selection,
    required double miseParCourse,
    EntreeResultatOfficiel? entreeOfficielle,
  }) {
    if (selection.isEmpty) {
      return const ResultatSimule<ResultatSimulationPari>.indisponible(
        'sélection vide : aucun numéro à jouer',
      );
    }
    if (miseParCourse <= 0) {
      return const ResultatSimule<ResultatSimulationPari>.indisponible(
        'mise non fournie ou nulle : aucune simulation de ROI possible',
      );
    }

    final EntreeResultatOfficiel? entree =
        entreeOfficielle ?? ResultatOfficielRepository.instance
            .entreePourCourseKey(courseKey);
    if (entree == null) {
      return const ResultatSimule<ResultatSimulationPari>.indisponible(
        'aucun résultat officiel conservé pour cette course',
      );
    }
    if (!entree.porteUneArrivee || !entree.porteDesRapports) {
      return const ResultatSimule<ResultatSimulationPari>.indisponible(
        'résultat officiel conservé incomplet (arrivée ou rapports manquants)',
      );
    }

    final List<int> numeros = <int>[
      for (final ZtPartant p in selection) int.tryParse(p.numero) ?? -1,
    ];
    if (numeros.any((int n) => n <= 0)) {
      return const ResultatSimule<ResultatSimulationPari>.indisponible(
        'numéro de partant illisible dans la sélection',
      );
    }

    final ResultatOfficielCourse resultat = ResultatOfficielCourse(
      arriveeGroupes: entree.arriveeGroupes,
      arriveeDefinitive: entree.arriveeDefinitive,
      rapports: entree.rapports,
      statutsPartants: entree.statutsPartants,
    );

    final VerdictGain verdict = resoudreGainTicketDepuisDonnees(
      ticket: TicketAGainResoudre.ticketSimple(
        libelleTypePari: libelleTypePari,
        numerosJoues: numeros,
        mise: miseParCourse,
      ),
      resultat: resultat,
    );

    if (verdict.estNonDetermine) {
      //   ⚠️ On remonte le motif du MOTEUR, sans le reformuler : la raison du
      //      refus appartient au moteur, et la réécrire ici risquerait d'en
      //      changer le sens.
      return ResultatSimule<ResultatSimulationPari>.indisponible(
        verdict.explication,
      );
    }

    final IssueSimulation issue = _issueDepuisVerdict(verdict);

    return ResultatSimule<ResultatSimulationPari>.disponible(
      ResultatSimulationPari(
        libelleTypePari: libelleTypePari,
        numerosJoues: numeros,
        miseParCourse: miseParCourse,
        montantReverse: verdict.montantReverse,
        montantGagne: verdict.total,
        montantRembourse: verdict.remboursement,
        etat: issue,
      ),
    );
  }

  /// Projette un [VerdictGain] vers l'issue locale, SANS jamais lire ni
  /// recalculer un montant.
  ///
  /// Les trois getters publics sont consultés dans un ordre qui préserve la
  /// sémantique du moteur :
  ///   1. `estNonDetermine` — aucune conclusion ; un remboursement éventuel n'y
  ///      change rien, le moteur n'a rien établi ;
  ///   2. `estGagne` — AVANT le remboursement, car un gain peut coexister avec
  ///      un remboursement partiel et doit rester un GAIN ;
  ///   3. `aUnRemboursement` — mise rendue, ni gain ni perte ;
  ///   4. sinon — perte établie.
  ///
  /// ⚠️ Un verdict ni non-déterminé, ni gagnant, ni remboursé est une PERTE
  ///    établie par le moteur, jamais une perte supposée par ce fichier.
  static IssueSimulation _issueDepuisVerdict(VerdictGain verdict) {
    if (verdict.estNonDetermine) return IssueSimulation.nonDetermine;
    if (verdict.estGagne) return IssueSimulation.attribue;
    if (verdict.aUnRemboursement) return IssueSimulation.rembourse;
    return IssueSimulation.perdu;
  }

  /// Agrège N courses simulées en un bilan de cohorte.
  ///
  /// `resultats` associe une clé de course à son résultat de simulation. Les
  /// indisponibilités sont COMPTÉES ET MOTIVÉES, jamais écartées en silence :
  /// c'est ce qui permet de distinguer « aucune évolution » de « aucune
  /// donnée ».
  ///
  /// ⚠️ Les taux publiés portent sur `nbCoursesSimulables`, pas sur
  ///    `nbCoursesExaminees`. Comparer deux bilans dont les effectifs simulables
  ///    diffèrent est possible, mais les taux ne sont alors PAS comparables
  ///    directement — voir `comparabiliteAvec`.
  static BilanSimulation agreger({
    required String libelleTypePari,
    required double miseParCourse,
    required Map<String, ResultatSimule<ResultatSimulationPari>> resultats,
  }) {
    int simulables = 0;
    int gagnantes = 0;
    int perdantes = 0;
    int remboursees = 0;
    int nonDeterminees = 0;
    double reverse = 0.0;
    final Map<String, int> motifs = <String, int>{};

    for (final ResultatSimule<ResultatSimulationPari> r in resultats.values) {
      if (!r.estDisponible) {
        final String motif = r.motifIndisponibilite!;
        motifs[motif] = (motifs[motif] ?? 0) + 1;
        continue;
      }
      final ResultatSimulationPari v = r.valeur!;
      simulables++;
      reverse += v.montantReverse;
      switch (v.etat) {
        case IssueSimulation.attribue:
          gagnantes++;
        case IssueSimulation.perdu:
          perdantes++;
        case IssueSimulation.rembourse:
          remboursees++;
        case IssueSimulation.nonDetermine:
          //   Ne devrait pas arriver : `simulerPari` convertit ce cas en
          //   indisponibilité. Compté tout de même, pour qu'un chemin futur
          //   qui le laisserait passer soit visible plutôt que silencieux.
          nonDeterminees++;
      }
    }

    return BilanSimulation(
      libelleTypePari: libelleTypePari,
      miseParCourse: miseParCourse,
      nbCoursesExaminees: resultats.length,
      nbCoursesSimulables: simulables,
      nbCoursesExclues: resultats.length - simulables,
      motifsExclusion: Map<String, int>.unmodifiable(motifs),
      nbGagnantes: gagnantes,
      nbPerdantes: perdantes,
      nbRemboursees: remboursees,
      nbNonDeterminees: nonDeterminees,
      misesEngagees: simulables * miseParCourse,
      montantReverse: reverse,
    );
  }


  // ═══════════════════════════════════════════════════════════════════════
  //  6. UTILITAIRES
  // ═══════════════════════════════════════════════════════════════════════

  /// Les indicateurs de classement utilisent les numéros seuls. Les
  /// scores normalisés sont relus séparément sur le même état B ou S.
  static ZtPartant _partant({required String numero}) => ZtPartant(
        numero: numero,
        nom: '',
        driver: '',
        entraineur: '',
        proprietaire: '',
        gains: '',
        record: '',
        musique: '',
        cote: '',
        ageSexe: '',
      );
}

/// Lecture du classement d'une actualisation : soit les numéros dans l'ordre
/// des rangs conservés, soit le motif pour lequel le contenu est illisible.
class LectureClassement {
  const LectureClassement.lisible(this.numeros,
      [this.scoresNormalises = const <String, double>{}])
      : motifIllisible = null;
  final Map<String, double> scoresNormalises;
  const LectureClassement.illisible(String motif)
      : numeros = const <String>[],
        scoresNormalises = const <String, double>{},
        motifIllisible = motif;

  final List<String> numeros;

  /// `null` si le contenu a été lu.
  final String? motifIllisible;
}
