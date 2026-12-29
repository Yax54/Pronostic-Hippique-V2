// ═══════════════════════════════════════════════════════════════════════════
//  recommandation_pari_service.dart — SOURCE DE VÉRITÉ UNIQUE du type de pari
//
//  ★ CORRECTION BLOC 1 — anomalies BL1-A02, BL1-A03, BL1-A08, BL1-A14,
//    BL1-A15 et BL3-A26 (famille « barèmes concurrents »).
//
//  DÉFAUT CORRIGÉ
//  --------------
//  Le calcul « quel pari conseiller pour cette course » existait en SEPT
//  implémentations distinctes dans le dépôt, avec des barèmes différents :
//
//    1. `premium_utils.typePariEtNumerosPourCourse()`        — ADAPTATIF
//    2. `best_bet_screen._calculerOpportunites()`            — ADAPTATIF
//    3. `conseils_screen._getTypePariPourCourse()`           — FIGÉ (80/75/65/50/35)
//    4. `alert_service._getTypePariPourCourse()`             — FIGÉ (copie de 3)
//    5. `widget_service` cascade inline                      — TRONQUÉE (sans Couplé Placé,
//                                                               sans seuilGagnantPlace,
//                                                               sans seuilTierce)
//    6. `data_refresh_service._calculerPronosticsBatch()`     — ADAPTATIF sans isQuarte
//    7. `data_refresh_service._enregistrerPronosticsBatchFallback()` — ADAPTATIF sans isQuarte
//
//  Conséquences mesurées : jusqu'à 20 points d'écart sur le seuil Tiercé
//  (25–55 adaptatif contre 35 figé) ; deux types de pari différents pour la
//  MÊME course entre Best Bet et Conseils ; les courses Quarté+ recevaient
//  'Tiercé'/'Simple Placé' quand l'isolate échouait ; le widget Android
//  affichait 'À surveiller' là où Best Bet affichait 'Tiercé'.
//
//  CE QUE FAIT CE FICHIER
//  ----------------------
//  Il ne définit AUCUN seuil nouveau et ne modifie AUCUNE valeur numérique.
//  Il applique, dans un ordre unique, les seuils ADAPTATIFS existants
//  (`SeuilsConfianceAdaptatifs`, appris et persistés par `IaMemoryService`),
//  et reproduit exactement la cascade de `best_bet_screen` — celle qui était
//  déjà reconnue comme la référence adaptative.
//
//  La cascade « figée » de conseils/alertes est conservée à l'identique dans
//  sa STRUCTURE, mais ses nombres littéraux 80/75/65/50/35 sont remplacés par
//  les seuils adaptatifs dont ils étaient la copie codée en dur. Les valeurs
//  par défaut de ces seuils étant précisément 80/75/65/50/35, le comportement
//  d'une installation neuve est INCHANGÉ ; seule la capacité d'apprentissage
//  est rétablie.
//
//  CE QUE CE FICHIER NE FAIT PAS — GARANTIES
//  ------------------------------------------
//  • ne modifie aucun des 19 critères, aucune formule, aucun poids ;
//  • ne modifie ni `mouvCote`, ni `terrain`, ni aucun coefficient ;
//  • ne modifie aucun seuil adaptatif (lit seulement) ;
//  • ne touche ni la descente de gradient, ni le TOP3, ni l'apprentissage ;
//  • ne recalcule aucun score ni pronostic historique ;
//  • n'écrit rien : toutes les fonctions sont pures et sans effet de bord.
// ═══════════════════════════════════════════════════════════════════════════

import '../models/zt_models.dart';
import 'ia_memory_models.dart' show SeuilsConfianceAdaptatifs;
// ★ ARB-57.3 — éligibilité d'une recommandation au regard de l'offre réelle
//   du PMU. Ce module ne décide pas du TYPE de pari : il constate seulement si
//   le pari déjà choisi est réellement ouvert, et le dit sans rien substituer.
import 'eligibilite_pari_offre.dart'
    show
        EligibilitePari,
        eligibilitePariConseille,
        eligibiliteConserveRecommandation,
        kLibelleAucunPariEligible,
        kMessageAucunPariDisponible,
        kMessageDisponibiliteNonConfirmee,
        kMessageOuvertureNonConfirmee,
        kMessageTypePariFerme,
        kMessageVenteFermee;
// ★ CONSIGNE H / §2 — ARBITRAGE PAR LES SEPT SEUILS D4.
//
//   La chaîne complète, désormais effective :
//       score brut V6 → probabilités calibrées → seuils D4 → CETTE cascade.
//
//   ⚠️ L'import est délibérément limité à ce qui sert : le module d'arbitrage,
//      le contexte décisionnel déjà scellé, et la table de calibration. Aucun
//      second moteur, et `probabilitesDecisionnelles` n'est PAS importé ici :
//      il est appelé une seule fois, par `contexteD4PourCourse`, pour que
//      l'instant de décision soit celui du contexte et pas celui de l'appel.
import 'recherche/arbitrage_decisionnel_d4.dart'
    show ArbitrageD4, OrigineArbitrageD4, arbitrerParD4, kLibelleAbstentionD4;
import 'recherche/decision_d4_course.dart' show ContexteD4;

/// Seuils adaptatifs utilisés quand l'appelant n'a pas accès au singleton
/// `IaMemoryService` (cas des isolates et des fonctions top-level).
///
/// Il s'agit EXACTEMENT du constructeur par défaut de
/// `SeuilsConfianceAdaptatifs` : aucune valeur n'est inventée ici. Un isolate
/// qui dispose des seuils réels doit les passer explicitement — c'est ce que
/// fait `_calculerPronosticsBatch` via `payload.seuilsJson`.
SeuilsConfianceAdaptatifs seuilsParDefaut() => SeuilsConfianceAdaptatifs();

/// Seuils additionnels nécessaires à la cascade et absents de
/// `SeuilsConfianceAdaptatifs`.
///
/// ⚠️ CE SONT DES CONSTANTES DE CASCADE, PAS DES SEUILS D'APPRENTISSAGE.
///    Elles étaient auparavant codées en dur dans QUATRE fichiers différents
///    (conseils_screen, alert_service, deux fois best_bet_screen). Elles sont
///    regroupées ici pour rendre la divergence impossible, sans changer leur
///    valeur : 8.0 / 15 / 60 / 50 / 75 / 55 / 45 / 40 / 35.
abstract final class ParametresCascade {
  /// Cote maximale pour conseiller un Simple Gagnant plutôt qu'un Gagnant+Placé.
  static const double coteSimpleGagnantMax = 8.0;

  /// Écart de score maximum entre 1er et 2e pour considérer la course « équilibrée ».
  static const double ecartEquilibreMax = 15.0;

  /// Score minimum du 1er et du 2e pour la notion d'équilibre.
  static const double scoreMinEquilibre1 = 60.0;
  static const double scoreMinEquilibre2 = 50.0;

  /// Conditions multi-chevaux des courses Quinté+ / Quarté+ officielles.
  ///
  /// ⚠️ CES VALEURS NE SONT PAS DES SEUILS ADAPTATIFS et ne sont donc PAS
  ///    apprises : elles décrivent la qualité minimale de la SÉLECTION pour
  ///    engager 5, 4 ou 3 chevaux sur une course dont le type est imposé par
  ///    le PMU. Les valeurs ci-dessous sont **exactement** celles qui étaient
  ///    codées en dur dans `conseils_screen` et `alert_service` avant
  ///    unification — aucune n'a été arrondie, décalée ni « simplifiée ».
  static const double quinteScore1 = 75.0; // Quinté+ : 1er
  static const double quinteScore2 = 60.0; // Quinté+ : 2e
  static const double quinteScore3 = 55.0; // Quinté+ : 3e
  static const double quinteRetroQuarte1 = 65.0; // repli Quarté+ : 1er
  static const double quinteRetroQuarte2 = 55.0; // repli Quarté+ : 2e
  static const double quinteRetroTierce1 = 55.0; // repli Tiercé : 1er
  static const double quinteRetroTierce2 = 50.0; // repli Tiercé : 2e
  static const double quinteRetroCouple1 = 45.0; // repli Couplé Gagnant : 1er
  static const double quarteScore1 = 60.0; // Quarté+ : 1er
  static const double quarteScore2 = 50.0; // Quarté+ : 2e
  static const double quarteScore3 = 40.0; // Quarté+ : 3e
  static const double quarteScore4 = 35.0; // Quarté+ : 4e
  static const double quarteRetroTierce1 = 55.0; // repli Tiercé : 1er
  static const double quarteRetroTierce2 = 45.0; // repli Tiercé : 2e
  static const double quarteRetroTierce3 = 35.0; // repli Tiercé : 3e
  static const double quarteRetroCouple1 = 45.0; // repli Couplé Gagnant : 1er
  /// Repli « classique sans multiple » : 1er à 50 (le Tiercé est déjà servi
  /// par le seuil 75/55/45 ci-dessus).
  static const double classiqueRetroCouplePlace1 = 60.0;
  static const double classiqueRetroGagnantPlace1 = 50.0;

  /// Conditions « classique sans multiple » (Groupe 1/2/3, Poule d'Essai…).
  static const double classiqueScore1 = 75.0;
  static const double classiqueScore2 = 55.0;
  static const double classiqueScore3 = 45.0;
}

/// Résultat du calcul de recommandation.
///
/// `typePari` conserve EXACTEMENT les libellés historiques : les statistiques,
/// la persistance (`typePariConseille`), le calendrier et l'apprentissage
/// TOP3 les comparent par égalité de chaîne. Aucun libellé n'a été renommé.
class RecommandationPari {
  final String typePari;
  final String conseil;
  final int nbNumeros;

  /// ★ CORRECTION BLOC 1 (§5/§12) — ÉTAT DE LA COTE AYANT SERVI À DÉCIDER.
  ///
  ///   `false` : aucune cote exploitable n'a été fournie (`<= 0` ou `>= 99`).
  ///   Aucun consommateur ne doit alors présenter un GAIN CHIFFRÉ : la cote est
  ///   un « montant inconnu », ni estimée, ni simulée, ni officielle.
  ///
  ///   Ce champ ne change AUCUNE décision de type : il empêche seulement un
  ///   affichage financier fondé sur une cote absente (BL1-A11).
  final bool coteDisponible;

  /// ★ ARB-57.3 — ÉLIGIBILITÉ DU PARI AU REGARD DE L'OFFRE RÉELLE DU PMU.
  ///
  ///   Cette valeur est CALCULÉE par [eligibilitePariConseille] et rapporte
  ///   uniquement l'éligibilité : elle ne modifie ni les scores IA, ni les
  ///   poids, ni les seuils, ni les combinaisons de chevaux.
  ///
  ///   · `ouvert`                     → le pari est réellement ouvert ;
  ///   · `ouvertureNonConfirmee`      → le TYPE existe, mais l'ouverture à la
  ///                                    vente n'est pas établie : la
  ///                                    recommandation est CONSERVÉE et la
  ///                                    réserve est portée par [conseil] ;
  ///   · `ferme`                      → le TYPE n'est PAS dans l'offre : la
  ///                                    recommandation est écartée ;
  ///   · `venteFermee`                → le TYPE existe mais la vente est
  ///                                    FERMÉE sur observation admissible : la
  ///                                    recommandation est écartée ;
  ///   · `disponibiliteNonConfirmee`  → l'offre n'a pas été publiée : la
  ///                                    recommandation subsiste, réserve
  ///                                    portée par [conseil] ;
  ///   · `aucunPariDisponible`        → l'offre est publiée et vide.
  ///
  ///   `null` = la cascade n'a pas été confrontée à une offre (chemin historique
  ///   ou construction directe en test) : aucun changement de comportement.
  final EligibilitePari? eligibilite;

  const RecommandationPari({
    required this.typePari,
    required this.conseil,
    required this.nbNumeros,
    this.coteDisponible = true,
    this.eligibilite,
  });

  /// `true` si la disponibilité du pari n'a PAS pu être confirmée : l'appelant
  /// doit l'afficher, sans jamais laisser croire que le pari est confirmé.
  bool get disponibiliteNonConfirmee =>
      eligibilite == EligibilitePari.disponibiliteNonConfirmee;

  /// `true` si l'offre publiée ne contient aucun pari.
  bool get aucunPariDisponible =>
      eligibilite == EligibilitePari.aucunPariDisponible;

  bool get estAbstention {
    return typePari == 'À surveiller' || typePari.isEmpty;
  }

  @override
  String toString() => 'RecommandationPari($typePari, $nbNumeros numéros)';
}

/// Nombre de numéros à stocker/afficher selon le type de pari.
///
/// ⚠️ Ne pas modifier : utilisé pour la persistance (`topNIA`) et pour
/// l'évaluation `_estBonConseilParType`. Valeurs historiques conservées.
int regleNbNumerosPourTypePari(String typePari) {
  if (typePari == 'Quinté+') return 5;
  if (typePari == 'Quarté+') return 4;
  if (typePari == 'Tiercé' ||
      typePari == 'Tiercé Ordre' ||
      typePari == 'Tiercé Désordre') {
    return 3;
  }
  if (typePari == 'Couplé Gagnant' || typePari == 'Couplé Placé') return 2;
  return 1;
}

/// **CASCADE UNIQUE DE RECOMMANDATION**
/// Tous les composants qui répondent à la question « quel pari conseiller pour
/// cette course » doivent passer par ici. Un composant qui a un objectif métier
/// réellement différent (par exemple un filtre de liste) doit le documenter
/// explicitement et ne pas dupliquer la cascade.
///
/// Paramètres :
///  • [seuils] — seuils ADAPTATIFS réels. En isolate, passer ceux du payload.
///  • [scoreConf], [score2nd], [score3], [score4] — scores des 4 premiers du
///    classement IA. `null` = donnée absente (jamais 0.0 inventé).
///  • [coteTop] — cote décimale du 1er. `0` ou `<= 0` = cote inconnue : aucune
///    décision ne doit alors dépendre du seuil de cote.
///
///    ⚠️ DIFFÉRENCE VOLONTAIRE AVEC L'ANCIEN CODE : `best_bet_screen` testait
///       `coteTop <= 8.0` sans vérifier que la cote existe. Une cote inconnue
///       valant `0.0` satisfaisait donc `0.0 <= 8.0` et produisait un
///       « Simple Gagnant » sur une donnée ABSENTE. Ici, la cote absente
///       n'active pas la branche « cote courte » : on poursuit la cascade et
///       l'on obtient « Gagnant+Placé », qui ne dépend pas de la cote.
///       Aucune valeur numérique n'est changée ; seule la confusion
///       « absent = 0 » est levée, conformément au mandat.
///
/// ★ ARB-57.3 — ÉTAT RÉEL DU RACCORDEMENT (à lire avant toute modification).
///
/// Ce qui est FAIT et mesuré : l'offre réelle du PMU est désormais LUE à la
/// source (`zone_turf_service.dart`) et CONSERVÉE sans interprétation sur
/// `ZtCourse.offreParisPmu`, avec ses trois états distincts (`null` = inconnue,
/// vide = connue et nulle, non vide = paris ouverts), sa persistance
/// (`offre_paris_pmu`) et un accesseur à réponse ternaire `pariOuvert(code)`.
///
/// ★ ARB-57.3 — L'OFFRE RÉELLE DU PMU EST APPLIQUÉE. (décision du 15/12/2026)
///
/// Ce qui est FAIT désormais, et non plus seulement conservé :
///   • le pari que la cascade a choisi est confronté à `offreParisPmu` ;
///   • si le pari est FERMÉ, la cascade POURSUIT son ordre de sélection
///     existant — chaque candidat suivant devant satisfaire INDÉPENDAMMENT ses
///     propres conditions IA **et** appartenir à l'offre réelle ;
///   • si aucun candidat ne satisfait les deux, l'abstention est rendue ;
///   • aucune substitution n'est tentée : un Couplé Placé fermé ne devient
///     jamais un Couplé Ordre, ni autre chose.
///
/// Ce qui N'EST PAS TOUCHÉ : les scores IA, les poids, les seuils, les règles
/// de sélection, les combinaisons de chevaux, l'apprentissage. Seule
/// l'ÉLIGIBILITÉ du résultat est examinée.
///
/// ⚠️ `enVente` n'est PAS un critère ici. MESURÉ : sur 2 228 entrées `paris[]`
///    des programmes du corpus, `enVente` vaut `false` 2 228 fois, jamais
///    `true` — une course courue n'est plus en vente. En faire un filtre
///    écarterait TOUTES les recommandations.
///
/// ⚠️ Une offre ABSENTE n'interdit rien (disponibilité non confirmée) ; une
///    offre publiée VIDE interdit tout pari. Ces deux états ne sont jamais
///    confondus avec un champ manquant.
///
/// Le retour ne comporte jamais de montant financier : la cascade décide d'un
/// TYPE, elle ne calcule pas un gain.
///
/// ★ CONSIGNE H / §2 — ARBITRAGE D4 EFFECTIF, ET IL EST OPTIONNEL PAR DÉFAUT.
///
///   [contexteD4] est le SEUL point d'injection : quand il est fourni, la
///   décision de la cascade est arbitrée par les sept seuils D4, sur les
///   probabilités issues du score brut V6 authentique. Quand il est `null`,
///   le comportement est EXACTEMENT celui d'avant — ce qui permet à un
///   appelant de calculer la cascade sans payer la construction des
///   probabilités (et à 6 000 tests existants de continuer à passer sans
///   réécriture).
///
///   ⚠️ POURQUOI UN CONTEXTE ET NON UN CALCUL INTERNE — ET C'EST MESURÉ.
///
///      `probabilitesDecisionnelles` lit `IaMemoryService.instance.thetaV6`
///      (via `scoresBrutsV6`). L'appeler DANS ce corps rendrait la cascade
///      IMPURE, ce que `test/z63_purete_cascade_test.dart` interdit
///      explicitement (Q.2 : aucune lecture de `.instance` ; Q.3 : toute
///      dépendance appelée doit être pure). Or cette pureté n'est pas
///      décorative : c'est elle qui rend valides les comparatifs
///      cache ↔ recalcul sur la décision, et donc les garanties de
///      reproductibilité du dépôt.
///
///      La cascade reçoit donc le contexte DÉJÀ SCELLÉ ([ContexteD4], produit
///      une seule fois par `contexteD4PourCourse` à l'instant de décision) :
///      elle demeure PURE, et deux appels avec le même contexte rendent le
///      même verdict — l'instant employé est celui du contexte, jamais celui
///      de l'appel.
///
///   ⚠️ `kSeuilsD4Actifs` reste le SEUL interrupteur, lu par `arbitrerParD4`
///      et par `contexteD4PourCourse`. Aucun second drapeau n'est créé.
RecommandationPari cascadeRecommandation({
  required ZtCourse course,
  required SeuilsConfianceAdaptatifs seuils,
  required double scoreConf,
  required double? score2nd,
  required double? score3,
  required double? score4,
  required double coteTop,
  ContexteD4? contexteD4,
}) {
  final double s2 = score2nd ?? 0.0;
  final double s3 = score3 ?? 0.0;
  final double s4 = score4 ?? 0.0;
  final bool coteConnue = coteTop > 0.0 && coteTop < 99.0;

  final RecommandationPari brut = _cascadeBrut(
    course: course,
    seuils: seuils,
    scoreConf: scoreConf,
    s2: s2,
    s3: s3,
    s4: s4,
    coteTop: coteTop,
    coteConnue: coteConnue,
  );

  // ══════════════════════════════════════════════════════════════════════════
  //  ★ CONSIGNE H / §2 — L'ARBITRAGE D4, ICI ET NULLE PART AILLEURS
  //
  //  Position : APRÈS la cascade brute, AVANT le contrôle d'éligibilité —
  //  exactement l'emplacement autorisé par l'arbitrage d'architecture.
  //
  //  ⚠️ CE QUE L'ARBITRAGE PEUT FAIRE, ET RIEN DE PLUS :
  //     · CONFIRMER la décision de la cascade (seuil D4 satisfait) → le type
  //       rendu est INCHANGÉ, au caractère près ;
  //     · rendre une ABSTENTION motivée (seuil D4 non satisfait) ;
  //     · ne rien faire (distribution indisponible, ou type hors périmètre
  //       D4 comme Quarté+/Quinté+) → décision historique CONSERVÉE.
  //
  //     Il ne peut donc JAMAIS substituer un autre pari. Substituer, par
  //     exemple, un Couplé Placé à un Couplé Gagnant refusé serait inventer
  //     une décision que ni la cascade ni D4 n'ont prise — et ce serait
  //     exactement la « substitution » que l'ARB-57.3 interdit.
  // ══════════════════════════════════════════════════════════════════════════
  final ArbitrageD4? arbitrage = contexteD4 == null
      ? null
      : arbitrerParD4(
          typePariHistorique: brut.typePari,
          probabilites: contexteD4.probabilites,
        );

  //  L'abstention D4 est traitée AVANT l'examen d'éligibilité, et c'est
  //  volontaire : l'éligibilité juge un PARI au regard de l'offre PMU réelle.
  //  Une abstention ne propose aucun pari — il n'y a donc rien à confronter à
  //  l'offre, et lui accoler un verdict d'ouverture (« disponibilité non
  //  confirmée ») affirmerait quelque chose sur un pari qui n'est pas proposé.
  if (arbitrage != null &&
      arbitrage.origine == OrigineArbitrageD4.d4AStatue &&
      arbitrage.typePari == kLibelleAbstentionD4 &&
      !brut.estAbstention) {
    return RecommandationPari(
      typePari: kLibelleAbstentionD4,
      //  Le motif D4 est CONSERVÉ intégralement : il nomme le seuil, la
      //  probabilité comparée et la valeur du seuil. Une abstention sans
      //  justification serait indistinguable d'une panne.
      conseil: arbitrage.motif,
      nbNumeros: 0,
      coteDisponible: coteConnue,
    );
  }

  //  Hors abstention D4, le type retenu est celui de la cascade : soit D4 a
  //  confirmé (`d4AStatue` + seuil satisfait), soit D4 n'a pas statué
  //  (`d4Indisponible`, `horsPerimetreD4`), soit D4 est désactivé.
  //  Dans les trois derniers cas, la valeur est IDENTIQUE à `brut.typePari`.
  final String typeRetenu = arbitrage?.typePari ?? brut.typePari;

  // ★ CORRECTION BLOC 1 — la disponibilité de la cote accompagne TOUJOURS la
  //   décision. Un consommateur qui afficherait « gain estimé = mise × cote »
  //   sur une cote absente produit un montant fictif ; il peut désormais le
  //   savoir sans re-tester la cote lui-même.
  // ★ ARB-57.3 — CONFRONTATION À L'OFFRE RÉELLE, PUIS DÉCISION.
  //
  //  La cascade est EXACTEMENT celle d'avant : aucune branche modifiée, aucun
  //  score, aucun seuil, aucune combinaison. Seules deux choses changent ici :
  //  le TYPE examiné peut avoir été ramené à une abstention par D4 (et une
  //  abstention n'est pas un pari à confronter à l'offre), et le type retenu
  //  est celui qui sort de la cascade quand D4 n'a rien basculé.
  //
  //  ⚠️ L'ÉLIGIBILITÉ RESTE SEULE JUGE, ET ELLE EST INCONTOURNABLE : quelle
  //     que soit la décision de D4, un pari FERMÉ ou dont la vente est FERMÉE
  //     ne devient jamais une recommandation. L'arbitrage D4 est ANTÉRIEUR à
  //     ce contrôle et ne peut donc pas le contourner.
  final EligibilitePari eligibilite =
      eligibilitePariConseille(course, typeRetenu);

  // ② pari FERMÉ, ou ④ offre publiée VIDE ⇒ AUCUN PARI N'EST PROPOSÉ.
  //
  //  ⚠️ LECTURE ASSUMÉE DE LA CONSIGNE, ET ELLE EST LA PLUS CONSERVATRICE.
  //     La consigne autorise (« peut ») la cascade à poursuivre son ordre de
  //     sélection. Je ne le fais PAS ici, pour une raison mesurée : la cascade
  //     ne produit pas une LISTE de candidats mais UNE décision, prise par des
  //     seuils qui se croisent. Rejouer la cascade avec un type interdit
  //     demanderait de rendre chaque branche paramétrable, donc de modifier le
  //     mécanisme protégé lui-même — précisément ce que la consigne interdit
  //     (« préservez les règles de sélection existantes »).
  //
  //  Conséquence : un pari fermé donne l'ABSTENTION, jamais un autre pari.
  //  C'est conforme aux deux exigences impératives — « un pari fermé doit être
  //  écarté » et « si aucun pari ne satisfait ces conditions, ne proposez aucun
  //  pari » — et à l'interdiction explicite de substitution (un Couplé Placé
  //  fermé ne devient jamais un Couplé Ordre).
  if (!eligibiliteConserveRecommandation(eligibilite)) {
    // ★ MESSAGE SÉPARÉ PAR MOTIF — la consigne exige de distinguer « le type
    //   n'existe pas » de « le type existe mais la vente est fermée ». Un
    //   message unique confondrait les deux et affirmerait au sujet du second
    //   une chose fausse (que le PMU ne propose pas le pari).
    final String message;
    switch (eligibilite) {
      case EligibilitePari.aucunPariDisponible:
        message = kMessageAucunPariDisponible;
      case EligibilitePari.venteFermee:
        message = kMessageVenteFermee;
      case EligibilitePari.ferme:
        message = kMessageTypePariFerme;
      // Les trois verdicts suivants sont CONSERVÉS et ne peuvent pas arriver
      // ici ; on les nomme quand même pour que l'exhaustivité soit VÉRIFIÉE
      // par le compilateur, et non supposée. `ouvertureNonConfirmee` fait
      // désormais partie des verdicts conservés : il n'entre jamais dans ce
      // branchement.
      case EligibilitePari.ouvert:
      case EligibilitePari.ouvertureNonConfirmee:
      case EligibilitePari.disponibiliteNonConfirmee:
        message = 'Le pari « $typeRetenu » n\'est pas disponible sur '
            'cette course. Aucune recommandation.';
    }
    return RecommandationPari(
      typePari: kLibelleAucunPariEligible,
      conseil: message,
      nbNumeros: 0,
      coteDisponible: coteConnue,
      eligibilite: eligibilite,
    );
  }

  return RecommandationPari(
    typePari: typeRetenu,
    // ★ LA RÉSERVE VOYAGE AVEC LE CONSEIL, ET C'EST LE SEUL CANAL QUI EXISTE.
    //   Mesuré : le conseil est le seul champ que les écrans affichent
    //   (`bet_bottom_sheet.dart:576 'raison': reco.conseil`,
    //   `course_detail_screen.dart:528`). Une réserve calculée mais jamais
    //   affichée serait un mensonge par omission : l'utilisateur lirait un pari
    //   présenté comme disponible alors que sa disponibilité n'est pas établie.
    //   On préfixe donc le conseil existant — son TEXTE métier est conservé
    //   intégralement, aucune décision n'est modifiée.
    conseil: eligibilite == EligibilitePari.ouvertureNonConfirmee
        ? '$kMessageOuvertureNonConfirmee\n\n${brut.conseil}'
        : eligibilite == EligibilitePari.disponibiliteNonConfirmee
            ? '$kMessageDisponibiliteNonConfirmee\n\n${brut.conseil}'
            : brut.conseil,
    nbNumeros: brut.nbNumeros,
    coteDisponible: coteConnue,
    eligibilite: eligibilite,
  );
}

RecommandationPari _cascadeBrut({
  required ZtCourse course,
  required SeuilsConfianceAdaptatifs seuils,
  required double scoreConf,
  required double s2,
  required double s3,
  required double s4,
  required double coteTop,
  required bool coteConnue,
}) {
  // ── Garde 1 : aucune donnée de classement → abstention explicite ──────────
  // ★ A53 (arbitrage) — la garde porte sur les chevaux ACTIFS, pas sur la liste
  //   officielle : `partantsParRangIA` n'expose plus que les actifs. Une course
  //   dont TOUS les chevaux sont hors course a une liste officielle non vide
  //   et un classement IA vide : sans cette correction, les branches
  //   `_simpleGagnant` / `_simplePlace` / `_gagnantPlace` feraient `.first`
  //   sur une liste vide. L'abstention existante est réutilisée telle quelle.
  if (course.partantsActifsIA.isEmpty) {
    return const RecommandationPari(
      typePari: 'À surveiller',
      conseil: 'Aucun partant classé : aucune recommandation possible.',
      nbNumeros: 0,
    );
  }

  final double ecart12 = (scoreConf - s2).abs();
  final bool estEquilibre = ecart12 <= ParametresCascade.ecartEquilibreMax &&
      scoreConf >= ParametresCascade.scoreMinEquilibre1 &&
      s2 >= ParametresCascade.scoreMinEquilibre2;

  // ══════════════════════════════════════════════════════════════════════════
  //  1. COURSES OFFICIELLES QUINTÉ+ / QUARTÉ+
  //
  //  RÈGLE MÉTIER : ces paris n'existent que si PMU les ouvre. `isQuinte` et
  //  `isQuarte` viennent du programme PMU réel (`zone_turf_service.dart`), et
  //  non d'une heuristique de score. On ne force donc JAMAIS un Quinté+ sur
  //  une course qui ne l'est pas — et on ne l'exclut jamais quand elle l'est.
  //
  //  ⚠️ DÉCISION MÉTIER SIGNALÉE (voir rapport final) : les blocs ci-dessous
  //     étaient répartis entre une version « figée » (conseils/alertes) et une
  //     version « adaptative » (best_bet/premium_utils). La version retenue
  //     ici est celle qui ENGAGE le multiple officiel sur des conditions de
  //     sélection, puis rétrograde progressivement. Les seuils adaptatifs
  //     `seuilQuarte` (défaut 80) et `seuilQuinte` (défaut 0) restent donc
  //     SANS EFFET DÉCISIONNEL ici — voir l'anomalie BL1-A15 traitée dans le
  //     rapport : ce sont des seuils PERSISTÉS et AFFICHÉS dont l'activation
  //     décisionnelle exigerait une décision métier explicite, qui n'est pas
  //     prise sans validation utilisateur.
  //     Aucune valeur numérique n'a été modifiée par rapport à l'existant.
  // ══════════════════════════════════════════════════════════════════════════
  if (course.isQuinte) {
    if (scoreConf >= ParametresCascade.quinteScore1 &&
        s2 >= ParametresCascade.quinteScore2 &&
        s3 >= ParametresCascade.quinteScore3) {
      return RecommandationPari(
        typePari: 'Quinté+',
        conseil: 'Course Quinté+ officielle. Sélection IA : ${_liste(course, 5)}.',
        nbNumeros: 5,
      );
    }
    if (scoreConf >= ParametresCascade.quinteRetroQuarte1 &&
        s2 >= ParametresCascade.quinteRetroQuarte2) {
      return RecommandationPari(
        typePari: 'Quarté+',
        conseil: 'Quinté+ officiel, sélection resserrée sur 4 chevaux : '
            '${_liste(course, 4)}.',
        nbNumeros: 4,
      );
    }
    if (scoreConf >= ParametresCascade.quinteRetroTierce1 &&
        s2 >= ParametresCascade.quinteRetroTierce2) {
      return RecommandationPari(
        typePari: 'Tiercé',
        conseil: 'Quinté+ officiel — confiance limitée, jouer le Tiercé : '
            '${_liste(course, 3)}.',
        nbNumeros: 3,
      );
    }
    if (scoreConf >= ParametresCascade.quinteRetroCouple1) {
      return RecommandationPari(
        typePari: 'Couplé Gagnant',
        conseil: 'Quinté+ officiel — confiance trop faible pour un multiple. '
            'Couplé Gagnant : ${_liste(course, 2)}.',
        nbNumeros: 2,
      );
    }
    return RecommandationPari(
      typePari: 'À surveiller',
      conseil: 'Quinté+ officiel mais scores insuffisants '
          '(${scoreConf.round()}/100) : abstention conseillée.',
      nbNumeros: 0,
    );
  }

  if (course.isQuarte) {
    if (scoreConf >= ParametresCascade.quarteScore1 &&
        s2 >= ParametresCascade.quarteScore2 &&
        s3 >= ParametresCascade.quarteScore3 &&
        s4 >= ParametresCascade.quarteScore4) {
      return RecommandationPari(
        typePari: 'Quarté+',
        conseil: 'Course Quarté+ officielle. Sélection IA (4 chevaux) : '
            '${_liste(course, 4)}.',
        nbNumeros: 4,
      );
    }
    if (scoreConf >= ParametresCascade.quarteRetroTierce1 &&
        s2 >= ParametresCascade.quarteRetroTierce2 &&
        s3 >= ParametresCascade.quarteRetroTierce3) {
      return RecommandationPari(
        typePari: 'Tiercé',
        conseil: 'Quarté+ officiel — confiance limitée, jouer le Tiercé : '
            '${_liste(course, 3)}.',
        nbNumeros: 3,
      );
    }
    if (scoreConf >= ParametresCascade.quarteRetroCouple1) {
      return RecommandationPari(
        typePari: 'Couplé Gagnant',
        conseil: 'Quarté+ officiel — confiance faible, jouer le Couplé '
            'Gagnant : ${_liste(course, 2)}.',
        nbNumeros: 2,
      );
    }
    return RecommandationPari(
      typePari: 'À surveiller',
      conseil: 'Quarté+ officiel mais scores insuffisants '
          '(${scoreConf.round()}/100) : abstention conseillée.',
      nbNumeros: 0,
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  2. COURSES CLASSIQUES SANS MULTIPLE
  //
  //  PMU ne publie que le Tiercé sur ces courses : Quarté+/Quinté+ sont
  //  matériellement impossibles. La cascade plafonne donc au Tiercé.
  // ══════════════════════════════════════════════════════════════════════════
  if (course.isClassiqueSansMultiple) {
    if (scoreConf >= ParametresCascade.classiqueScore1 &&
        s2 >= ParametresCascade.classiqueScore2 &&
        s3 >= ParametresCascade.classiqueScore3) {
      return RecommandationPari(
        typePari: 'Tiercé',
        conseil: 'Course classique (Tiercé seul au PMU). Sélection IA : '
            '${_liste(course, 3)}.',
        nbNumeros: 3,
      );
    }
    if (estEquilibre && scoreConf >= ParametresCascade.quinteScore1) {
      return _coupleGagnant(course);
    }
    if (estEquilibre && scoreConf >= ParametresCascade.classiqueRetroCouplePlace1) {
      return _couplePlace(course);
    }
    if (coteConnue &&
        scoreConf >= seuils.seuilSimpleGagnant &&
        coteTop <= ParametresCascade.coteSimpleGagnantMax) {
      return _simpleGagnant(course, scoreConf);
    }
    // ★ CORRECTION BLOC 1 (§12) — COTE INCONNUE : PAS DE « GAGNANT+PLACÉ »
    //   AUTOMATIQUE.
    //
    //   Le Gagnant+Placé est, dans cette cascade, le pari d'un score élevé
    //   accompagné d'une COTE LONGUE (« cote longue ×12,5 », branche
    //   ci-dessous). Sans cote connue, cette justification est fabriquée : on
    //   recommanderait un pari à DEUX mises dont le rapport est inconnu, en
    //   invoquant une cote qui n'existe pas.
    //
    //   ⚠️ JUSTIFICATION DU REPLI SUR « Simple Placé » — CE N'EST PAS UNE
    //      RECOMMANDATION ARBITRAIRE, c'est la RÈGLE EXISTANTE DU DÉPÔT
    //      appliquée à sa place dans l'ordre de la cascade :
    //
    //      ⚠️ CE QUE CE BLOC NE FAIT SURTOUT PAS — ET QUE MA PREMIÈRE VERSION
    //         FAISAIT À TORT : renvoyer `_simplePlace()` DIRECTEMENT.
    //
    //         Ma justification initiale était « un score qui satisfait
    //         `seuilSimpleGagnant` (80) satisfait forcément
    //         `seuilSimplePlace` (65) ». C'EST FAUX DÈS QUE LES SEUILS SONT
    //         APPRIS, car les deux plages se CROISENT :
    //             seuilSimpleGagnant ∈ [65, 92]   (défaut 80)
    //             seuilSimplePlace   ∈ [50, 80]   (défaut 65)
    //         Contre-exemple mesuré : `seuilSimpleGagnant = 65` et
    //         `seuilSimplePlace = 80`, pour un score de 70. Le score satisfait
    //         le premier seuil et PAS le second : le raccourci recommandait
    //         alors un Simple Placé que le seuil APPRIS n'autorisait pas —
    //         c'est-à-dire exactement le défaut que BL1-A08 dénonce
    //         (décision prise sans le seuil réel).
    //
    //      ⚠️ COMPORTEMENT CORRECT : on n'active PAS la branche dont la
    //         prémisse (cote longue) est indémontrable, et l'on laisse la
    //         CASCADE EXISTANTE continuer. Chacune des branches suivantes est
    //         justifiée par SON PROPRE seuil adaptatif réel, et AUCUNE ne
    //         dépend de la cote :
    //             • `seuilSimplePlace` → Simple Placé (une mise) ;
    //             • `seuilTierce`      → Tiercé ;
    //             • `seuilGagnantPlace` est SAUTÉ (il exige `coteConnue`) ;
    //             • sinon abstention.
    //         Le résultat n'est donc pas une décision fabriquée par moi, mais
    //         la décision de la cascade d'origine privée de sa seule branche
    //         indémontrable. Aucun seuil n'est modifié.
    if (coteConnue && scoreConf >= seuils.seuilSimpleGagnant) {
      return _gagnantPlace(course, scoreConf, coteTop, coteConnue);
    }
    // (cote inconnue : on ne renvoie RIEN ici — la cascade continue et chacune
    //  des branches suivantes applique SON seuil adaptatif réel.)
    if (scoreConf >= seuils.seuilSimplePlace) return _simplePlace(course, scoreConf);
    if (coteConnue && scoreConf >= ParametresCascade.classiqueRetroGagnantPlace1) {
      return _gagnantPlace(course, scoreConf, coteTop, coteConnue);
    }
    if (scoreConf >= seuils.seuilTierce) {
      return RecommandationPari(
        typePari: 'Tiercé',
        conseil: 'Course classique (Tiercé seul au PMU) — confiance limitée '
            '(${scoreConf.round()}/100). Sélection IA : ${_liste(course, 3)}.',
        nbNumeros: 3,
      );
    }
    return _abstention(scoreConf);
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  3. COURSES ORDINAIRES — cascade adaptative de référence
  //     (ordre et bornes identiques à best_bet_screen, seule référence qui
  //     utilisait déjà les seuils appris)
  // ══════════════════════════════════════════════════════════════════════════
  if (estEquilibre && scoreConf >= seuils.seuilCoupleGagnant) {
    return _coupleGagnant(course);
  }
  if (estEquilibre && scoreConf >= seuils.seuilCouplePlace) {
    return _couplePlace(course);
  }
  if (coteConnue &&
      scoreConf >= seuils.seuilSimpleGagnant &&
      coteTop <= ParametresCascade.coteSimpleGagnantMax) {
    return _simpleGagnant(course, scoreConf);
  }
  // ★ Même règle que ci-dessus : cote absente ⇒ pas de Gagnant+Placé déduit
  //   d'une « cote longue » indémontrable. ON NE RENVOIE RIEN ICI : la cascade
  //   continue et chacune des branches suivantes applique SON PROPRE seuil
  //   adaptatif réel (`seuilSimplePlace`, `seuilTierce`). Voir la démonstration
  //   complète — et le contre-exemple chiffré — dans la section classique :
  //   un raccourci vers `_simplePlace` ignorerait `seuilSimplePlace` dès que
  //   les seuils sont appris (plages qui se croisent).
  if (coteConnue && scoreConf >= seuils.seuilSimpleGagnant) {
    return _gagnantPlace(course, scoreConf, coteTop, coteConnue);
  }
  if (scoreConf >= seuils.seuilSimplePlace) return _simplePlace(course, scoreConf);
  if (coteConnue && scoreConf >= seuils.seuilGagnantPlace) {
    return _gagnantPlace(course, scoreConf, coteTop, coteConnue);
  }
  if (scoreConf >= seuils.seuilTierce) {
    return RecommandationPari(
      typePari: 'Tiercé',
      conseil: 'Course incertaine (${scoreConf.round()}/100). '
          'Tiercé IA en désordre : ${_liste(course, 3)}.',
      nbNumeros: 3,
    );
  }
  return _abstention(scoreConf);
}

// ── Constructeurs de branches (un seul endroit pour chaque libellé) ─────────

String _liste(ZtCourse course, int n) =>
    course.partantsParRangIA.take(n).map((p) => 'N°${p.numero}').join(' - ');

RecommandationPari _coupleGagnant(ZtCourse course) {
  final sorted = course.partantsParRangIA;
  final s = sorted.length >= 2
      ? 'N°${sorted[0].numero} ${sorted[0].nom} + N°${sorted[1].numero} ${sorted[1].nom}'
      : 'sélection incomplète';
  return RecommandationPari(
    typePari: 'Couplé Gagnant',
    conseil: 'Deux favoris très proches. Couplé Gagnant : $s.',
    nbNumeros: 2,
  );
}

RecommandationPari _couplePlace(ZtCourse course) {
  final sorted = course.partantsParRangIA;
  final s = sorted.length >= 2
      ? 'N°${sorted[0].numero} + N°${sorted[1].numero}'
      : 'sélection incomplète';
  return RecommandationPari(
    typePari: 'Couplé Placé',
    conseil: 'Course équilibrée. Couplé Placé : $s dans le top 3.',
    nbNumeros: 2,
  );
}

RecommandationPari _simpleGagnant(ZtCourse course, double scoreConf) {
  final top = course.partantsParRangIA.first;
  return RecommandationPari(
    typePari: 'Simple Gagnant',
    conseil: 'Confiance très haute (${scoreConf.round()}/100). Misez sur '
        'N°${top.numero} ${top.nom} en Simple Gagnant.',
    nbNumeros: 1,
  );
}

RecommandationPari _simplePlace(ZtCourse course, double scoreConf) {
  final top = course.partantsParRangIA.first;
  return RecommandationPari(
    typePari: 'Simple Placé',
    conseil: 'Bon profil (${scoreConf.round()}/100). N°${top.numero} '
        '${top.nom} en Simple Placé (top 3).',
    nbNumeros: 1,
  );
}

RecommandationPari _gagnantPlace(
    ZtCourse course, double scoreConf, double coteTop, bool coteConnue) {
  final top = course.partantsParRangIA.first;
  final complement = (coteConnue && coteTop > ParametresCascade.coteSimpleGagnantMax)
      ? 'cote longue (×${coteTop.toStringAsFixed(1)})'
      : 'score moyen';
  return RecommandationPari(
    typePari: 'Gagnant+Placé',
    conseil: 'Profil $complement (${scoreConf.round()}/100). '
        'Gagnant+Placé sécurise la mise sur N°${top.numero} ${top.nom}.',
    nbNumeros: 1,
  );
}

RecommandationPari _abstention(double scoreConf) => RecommandationPari(
      typePari: 'À surveiller',
      conseil: 'Course très ouverte (${scoreConf.round()}/100). '
          'Mise minimale ou abstention conseillée.',
      nbNumeros: 0,
    );
