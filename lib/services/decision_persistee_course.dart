/// ═══════════════════════════════════════════════════════════════════════════
///  §3 DE L'ARBITRAGE — LIRE UNE DÉCISION EXISTANTE, NE JAMAIS LA REFAIRE
///
///  ── LA RÈGLE, ET CE QU'ELLE INTERDIT ──────────────────────────────────────
///
///  « Les écrans, alertes et widgets ne doivent jamais reconstruire une
///   décision historique avec les paramètres actuels de l'IA. »
///
///  Un écran qui affiche le pronostic d'une course passée ne décide de RIEN :
///  la décision a été prise à T0, elle a été PERSISTÉE (`IaPronostic
///  .typePariConseille`), et c'est CETTE valeur qui doit être affichée. La
///  recalculer aujourd'hui avec les seuils appris depuis, ou avec les
///  pondérations actuelles, produirait une décision qui n'a jamais eu lieu —
///  et rendrait fausse toute comparaison avec l'arrivée réelle.
///
///  ── LES DEUX CAS, ET POURQUOI ILS NE SE CONFONDENT PAS ────────────────────
///
///  ① DÉCISION PERSISTÉE → on la LIT, telle quelle. Aucun calcul. C'est le cas
///     des cinq consommateurs d'affichage (Best Bet, Conseils, Alertes, Widget
///     Android, feuille de conseil) dès qu'une fiche T0 existe.
///
///  ② AUCUNE DÉCISION PERSISTÉE → il faut bien décider. C'est le cas d'une
///     course jamais calculée (ou dont la fiche a été purgée). On produit alors
///     une décision d'INSTANT, avec les paramètres de l'instant, par le chemin
///     unique [deciderPari].
///
///  ⚠️ Le repli ② n'est PAS une reconstruction historique : il n'existe aucun
///     historique à reconstruire. La différence est portée explicitement dans
///     [OrigineDecision] et elle est publiée — jamais silencieuse.
///
///  ── CE QUE CE FICHIER NE FAIT PAS ─────────────────────────────────────────
///
///  · aucune écriture : il ne persiste rien, ne rafraîchit rien ;
///  · aucun second stockage : la source est `IaMemoryService`, inchangée ;
///  · aucune valeur inventée : une fiche absente reste absente (`null`), et
///    c'est l'appelant qui choisit le repli, EN LE DISANT.
// ═══════════════════════════════════════════════════════════════════════════
library;

import '../models/zt_models.dart';
import 'ia_memory_models.dart' show IaPronostic;
import 'ia_memory_service.dart' show IaMemoryService;
import 'recalibration_dynamique_store.dart' show MagasinCalibration;
import 'recherche/decision_d4_course.dart' show deciderPari;
import 'recherche/seuils_decisionnels_d4.dart'
    show TableCalibrationDecisionnelle;
import 'eligibilite_pari_offre.dart'
    show EligibilitePari, eligibilitePariConseille;
import 'recommandation_pari_service.dart'
    show RecommandationPari, regleNbNumerosPourTypePari;

/// D'où vient la décision rendue. Publié pour que l'audit puisse distinguer
/// une lecture d'une production — sans quoi les deux se confondraient.
enum OrigineDecision {
  /// La décision a été LUE dans la fiche T0 persistée. Aucun calcul.
  persisteeT0,

  /// Aucune fiche T0 : décision produite à l'instant de l'appel, par le
  /// chemin unique `deciderPari`. Ce n'est pas une reconstruction historique.
  instantSansFiche,
}

/// La décision d'une course, avec sa provenance et sa fiche d'origine.
class DecisionCourse {
  const DecisionCourse({
    required this.recommandation,
    required this.origine,
    required this.pronostic,
  });

  final RecommandationPari recommandation;
  final OrigineDecision origine;

  /// La fiche T0 lue, quand elle existe. `null` en repli.
  final IaPronostic? pronostic;

  bool get estLueT0 => origine == OrigineDecision.persisteeT0;

  @override
  String toString() =>
      'DecisionCourse(${recommandation.typePari}, ${origine.name})';
}

/// Clé d'identité d'une course, dans le format EXACT employé par la
/// persistance (`R{numRéunion}C{numCourse}_JJMMAAAA`).
///
/// ⚠️ Cette clé est celle de `IaMemoryService`, `DataRefreshService` et
///    `CoteTrackerService` : la recalculer ailleurs avec une autre convention
///    ferait lire une fiche qui n'est pas celle de cette course. Elle est
///    dérivée de `course.anchor` (`R2C3`), qui porte déjà le numéro de
///    réunion, et du JOUR DU PROGRAMME (§3).
///
/// ★ BLOC 3 / LOT 2 — MANDAT CORRECTIF (§3, 4ᵉ passe) : LE JOUR VIENT DU
///   PROGRAMME (`dateStr`), PAS DE `heureDateTime`. Ce dernier porte l'INSTANT
///   RÉEL de départ : pour une course du programme du 27/12 partant le 28/12 à
///   00h15, la clé forgée était `R1C3_28122026`, qui n'est la clé d'AUCUNE
///   fiche T0 — la fiche réelle, elle, est rangée sous `R1C3_27122026`. La
///   lecture d'une décision PERSISTÉE manquait donc systématiquement, et
///   `deciderOuLire` retombait sur une décision d'INSTANT : exactement la
///   reconstruction historique que le §3 interdit.
///
/// Rend `null` quand le jour du programme n'est pas établi : aucune date n'est
/// inventée, et l'appelant dit alors l'indétermination au lieu de fabriquer
/// une clé (aucune neutralisation silencieuse).
String? cleCoursePourDecision(ZtCourse course) {
  final String? jourProg = course.jourProgrammeJjmmaaaa;
  if (jourProg == null) return null;
  final RegExpMatch? m = RegExp(r'R(\d+)').firstMatch(course.anchor);
  final int numR = m != null ? int.tryParse(m.group(1) ?? '1') ?? 1 : 1;
  return 'R${numR}C${course.numCourse}_$jourProg';
}

/// Lit une décision DÉJÀ PRISE, sans rien recalculer.
///
/// Rend `null` s'il n'existe aucune fiche T0, ou si la fiche existe mais ne
/// porte pas de `typePariConseille` exploitable — un `null` n'est pas une
/// décision, et on ne le remplace pas par une valeur inventée.
///
/// ⚠️ `RecommandationPari.nbNumeros` est dérivé du type LU, par la règle
///    officielle `regleNbNumerosPourTypePari` : aucune valeur locale.
///    `eligibilite` reste `null` — l'offre PMU de l'instant T0 n'a pas été
///    conservée, et on n'affirme rien sur elle.
DecisionCourse? lireDecisionPersistee(ZtCourse course) {
  final String? cle = cleCoursePourDecision(course);
  // ★ MANDAT CORRECTIF (§3, 4ᵉ passe) : sans jour de programme établi, aucune
  //   fiche ne peut être désignée. On rend `null` — l'appelant publiera
  //   `instantSansFiche`, c'est-à-dire l'indétermination, sans écrire ni
  //   fabriquer d'identité.
  if (cle == null) return null;
  final IaPronostic? p = IaMemoryService.instance.getPronostic(cle);
  if (p == null) return null;
  final String? type = p.typePariConseille;
  if (type == null || type.isEmpty) return null;
  return DecisionCourse(
    recommandation: RecommandationPari(
      typePari: type,
      conseil: '',
      nbNumeros: regleNbNumerosPourTypePari(type),
    ),
    origine: OrigineDecision.persisteeT0,
    pronostic: p,
  );
}

/// ★ POINT D'ENTRÉE DES CONSOMMATEURS D'AFFICHAGE.
///
/// Ordre STRICT, et il n'est pas commutatif :
///
///   1. une décision persistée existe  → on la lit ([lireDecisionPersistee]) ;
///   2. sinon                          → on décide à l'instant ([deciderPari]).
///
/// Le point 2 ne peut PAS précéder le point 1 : décider d'abord reviendrait à
/// écraser une décision historique par une décision d'aujourd'hui, ce que le §3
/// interdit nommément.
///
/// [table] / [magasin] / [theta] ne servent QU'AU repli ②. Ils sont ignorés au
/// point 1, et c'est voulu : la décision lue ne dépend d'aucun paramètre actuel.
///
/// ── `scores` : POURQUOI CE PARAMÈTRE EXISTE, ET CE QU'IL ÉVITE ─────────────
///
/// Un PRODUCTEUR qui vient de calculer ses propres scores (`genererPronostic`
/// via `analyserCourse`, un isolate, etc.) doit décider avec CEUX-LÀ.
/// Les remplacer par `course.partantsParRangIA` changerait le classement
/// employé : deux classements différents produisent deux branches différentes,
/// donc deux décisions différentes pour la même course. C'était la régression
/// mesurée du premier raccordement (Couplé Placé contre Gagnant+Placé sur une
/// même course).
///
/// ⚠️ `scores` est FACULTATIF et ne concerne que le repli ②. Absent, le
///    classement officiel de la course (`partantsParRangIA`) est employé — ce
///    que fait tout consommateur d'affichage, qui n'a pas de scores propres.
DecisionCourse deciderOuLire({
  required ZtCourse course,
  List<ZtPartant>? scores,
  TableCalibrationDecisionnelle? table,
  MagasinCalibration? magasin,
  List<double>? theta,
  bool seuilsActifs = true,
}) {
  final DecisionCourse? lue = lireDecisionPersistee(course);
  if (lue != null) return lue;

  // ★ §6 — LA CALIBRATION PERSISTÉE EST RÉELLEMENT SERVIE EN PRODUCTION.
  //
  //   DÉFAUT MESURÉ : `magasin` était un paramètre FACULTATIF fourni par AUCUN
  //   appelant de production (`grep -rn "magasin:" lib/` → 0 site). Chacun des
  //   12 appels de `deciderOuLire` le laissait donc `null`, et
  //   `servirTableDecisionnelle` rendait TOUJOURS « aucun magasin : table
  //   livrée de Fable ». Une calibration dûment réestimée et persistée par
  //   `executerRecalibration` n'aurait JAMAIS pu être servie.
  //
  //   La restauration est SYNCHRONE (`MagasinCalibration.restaurer()` lit un
  //   `SharedPreferences` déjà chargé par `IaMemoryService` au démarrage), donc
  //   elle ne peut pas bloquer un chemin de décision. Un magasin fourni
  //   EXPLICITEMENT par l'appelant reste prioritaire : le test et le
  //   laboratoire gardent la main.
  //
  //   ⚠️ La servie applique déjà ses propres gardes : objet périmé pour les
  //      pondérations courantes ⇒ table livrée ; objet illisible ⇒ table
  //      livrée. Ce raccordement n'ajoute AUCUNE règle de calibration.
  final MagasinCalibration? magasinEmploye =
      magasin ?? IaMemoryService.instance.magasinCalibrationEffectif();

  final List<ZtPartant> sorted = scores ?? course.partantsParRangIA;
  // ⚠️ Un classement VIDE n'est pas un cas de décision : c'est une course
  //    dont aucun partant n'est classable. On rend l'abstention explicite de
  //    la cascade (`_abstention`), sans jamais toucher `sorted.first`.
  if (sorted.isEmpty) {
    return DecisionCourse(
      recommandation: const RecommandationPari(
        typePari: 'À surveiller',
        conseil: 'À surveiller — aucun partant classé, '
            'aucune recommandation possible',
        nbNumeros: 0,
      ),
      origine: OrigineDecision.instantSansFiche,
      pronostic: null,
    );
  }

  final RecommandationPari reco = deciderPari(
    course: course,
    seuils: IaMemoryService.instance.seuilsConfiance,
    scoreConf: sorted.first.scoreIA,
    score2nd: sorted.length >= 2 ? sorted[1].scoreIA : null,
    score3: sorted.length >= 3 ? sorted[2].scoreIA : null,
    score4: sorted.length >= 4 ? sorted[3].scoreIA : null,
    coteTop: sorted.first.coteDecimale,
    table: table,
    magasin: magasinEmploye,
    theta: theta,
    seuilsActifs: seuilsActifs,
  );
  return DecisionCourse(
    recommandation: reco,
    origine: OrigineDecision.instantSansFiche,
    pronostic: null,
  );
}

/// Vérifie qu'un type de pari lu reste CONFRONTABLE à l'offre réelle sans
/// jamais la contourner.
///
/// ⚠️ Ce n'est pas un second contrôle d'éligibilité : c'est la PUBLICATION de
///    celui que la cascade applique déjà (`eligibilitePariConseille`). Les deux
///    ne peuvent pas diverger, puisqu'il n'y a qu'une implémentation.
EligibilitePari? eligibiliteDecision(ZtCourse course, RecommandationPari reco) =>
    eligibilitePariConseille(course, reco.typePari);
