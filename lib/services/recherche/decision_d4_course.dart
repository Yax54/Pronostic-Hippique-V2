/// ═══════════════════════════════════════════════════════════════════════════
///  CONSIGNE H / §2 — PRODUCTEUR UNIQUE DU CONTEXTE DÉCISIONNEL D4
///
///  ── POURQUOI CE FICHIER EXISTE, ET POURQUOI IL EST LE SEUL ────────────────
///
///  Le §2 impose une chaîne effective :
///
///      Score V6 authentique → probabilités calibrées → seuils D4
///            → cascade de recommandation existante → consommateurs
///
///  Il impose AUSSI deux contraintes qui, prises ensemble, interdisent les
///  deux solutions naïves :
///
///   ① « Le calcul doit rester pur et utiliser exclusivement les données,
///      pondérations et paramètres de calibration correspondant à l'instant de
///      décision. »
///   ② « Les widgets, alertes et autres consommateurs doivent exploiter la
///      décision ou son contexte temporel correspondant, et non produire
///      chacun une nouvelle décision autonome. »
///
///  · Solution naïve A — appeler `probabilitesDecisionnelles` DANS la cascade :
///    la cascade lirait `IaMemoryService.instance.thetaV6` (via
///    `scoresBrutsV6`) et cesserait d'être pure. Or sa pureté est verrouillée
///    par `test/z63_purete_cascade_test.dart` (Q.1 signature exacte, Q.2
///    aucune lecture d'état évolutif, Q.3 dépendances pures) — et c'est cette
///    pureté qui rend valides tous les comparatifs de décision du dépôt.
///    La casser pour brancher D4 reviendrait à détruire la propriété qui
///    garantit la reproductibilité de la décision.
///
///  · Solution naïve B — laisser chaque écran calculer ses propres
///    probabilités : dix producteurs de décision concurrents, exactement ce
///    que le ② interdit et ce que le BLOC 1 avait supprimé.
///
///  ✅ SOLUTION RETENUE : UN producteur ([contexteD4PourCourse]) lit les
///     données de l'INSTANT de décision et scelle le résultat dans un
///     [ContexteD4] immuable. La cascade reçoit ce contexte en paramètre
///     EXPLICITE : elle reste PURE (deux appels avec le même contexte rendent
///     le même verdict) et l'instant employé est celui du contexte, jamais
///     celui de l'appel.
///
///  ── CE QUE CE FICHIER NE FABRIQUE JAMAIS ──────────────────────────────────
///
///  · aucune probabilité inventée : la distribution vient de
///    `probabilitesDecisionnelles`, donc de `scoresBrutsV6` (Σ wᵢ·noteᵢ,
///    poids projetés) puis de β = 0,0871 et du recalage §8.4 ;
///  · aucune valeur de repli quand la distribution est indisponible : le
///    contexte porte alors `probabilites.indisponible` ET son motif, et
///    l'arbitrage CONSERVE la décision historique en le disant ;
///  · aucun second drapeau : le seul interrupteur reste `kSeuilsD4Actifs`.
///
///  ── LA CALIBRATION : LE MÉCANISME EXISTANT, RIEN DE NEUF ──────────────────
///
///  La table vient de `servirTableDecisionnelle`, c'est-à-dire du mécanisme
///  DÉJÀ ÉCRIT (§8.4) : table livrée de Fable par défaut, ou table réestimée
///  restituée depuis `MagasinCalibration`. Aucun stockage concurrent n'est
///  créé — la persistance reste `recalibration_dynamique_store.dart`.
///
///  ⚠️ Ce fichier n'importe PAS `recalibration_dynamique.dart` : la garde
///     R-13.1 n'autorise que quatre importateurs directs, et l'on n'en ajoute
///     pas un cinquième. `MagasinCalibration` et `TableServie` transitent par
///     `raccordement_seuils_d4.dart`, qui est l'un des quatre autorisés.
// ═══════════════════════════════════════════════════════════════════════════
library;

import '../../models/zt_models.dart';
import '../ia_memory_models.dart' show SeuilsConfianceAdaptatifs;
// ★ §3.3 — ANOMALIE 1 : la LICENSE de lecture du magasin de production.
//   `IaMemoryService` est le SEUL service déjà chargé au démarrage et déjà lu
//   par tous les chemins de décision (`seuilsConfiance`). L'import est
//   `show IaMemoryService` : rien d'autre de ce service n'est atteignable
//   depuis ce fichier. Aucun cycle nouveau n'est créé — `ia_memory_service`
//   importe déjà `decision_d4_course` (le cycle est préexistant).
import '../ia_memory_service.dart' show IaMemoryService;
import '../recalibration_dynamique_store.dart' show MagasinCalibration;
import '../recommandation_pari_service.dart'
    show RecommandationPari, cascadeRecommandation;
import 'score_brut_v6.dart' show poidsV6Projetes;
import 'raccordement_seuils_d4.dart'
    show
        ProbabilitesDecisionnelles,
        TableServie,
        probabilitesDecisionnelles,
        servirTableDecisionnelle;
import 'seuils_decisionnels_d4.dart'
    show TableCalibrationDecisionnelle, kSeuilsD4Actifs;

/// Le contexte décisionnel D4 d'UNE course, À UN instant donné.
///
/// ⚠️ Immuable et complet : il porte les probabilités calibrées ET la table
///    qui les a produites. Une probabilité dont on ignore la provenance n'est
///    pas décisionnelle — la table voyage donc avec elle.
class ContexteD4 {
  const ContexteD4({
    required this.probabilites,
    required this.table,
    required this.motifProvenance,
  });

  /// Les probabilités calibrées de la course. Elles peuvent être
  /// INDISPONIBLES : c'est un état explicite, porté par
  /// `probabilites.disponible` et `probabilites.motifIndisponibilite`.
  final ProbabilitesDecisionnelles probabilites;

  /// La table §8.4 qui a produit ces valeurs.
  final TableCalibrationDecisionnelle table;

  /// D'où viennent les données de cet instant, en clair.
  final String motifProvenance;

  @override
  String toString() => 'ContexteD4(${table.origine}, $motifProvenance, '
      'disponible=${probabilites.disponible})';
}

/// ★ PRODUIT le contexte D4 d'une course à l'instant de l'appel.
///
/// C'est le SEUL endroit du dépôt qui décide QUELLES données servent à
/// l'arbitrage D4. Les consommateurs appellent la cascade ; aucun d'eux ne
/// choisit ses probabilités.
///
/// Rend `null` UNIQUEMENT si l'arbitrage est désactivé ([seuilsActifs] faux) :
/// la cascade retrouve alors son comportement historique EXACT, sans aucun
/// coût de calcul supplémentaire, et c'est le seul chemin où D4 n'a pas
/// participé.
///
/// ⚠️ Une distribution INDISPONIBLE ne rend PAS `null` : elle rend un contexte
///    porteur du refus motivé. La différence est décisive — `null` signifie
///    « D4 ne participe pas », tandis qu'un contexte indisponible signifie
///    « D4 a examiné et n'a pas pu statuer ». Le second est une preuve, le
///    premier un silence. Le §4 exige précisément que les données
///    indisponibles ne deviennent jamais une valeur inventée : elles doivent
///    rester VISIBLES.
ContexteD4? contexteD4PourCourse(
  ZtCourse course, {
  TableCalibrationDecisionnelle? table,
  MagasinCalibration? magasin,
  List<double>? theta,
  bool seuilsActifs = kSeuilsD4Actifs,
}) {
  if (!seuilsActifs) return null;

  final TableCalibrationDecisionnelle tableEmployee;
  final String motifTable;
  if (table != null) {
    // Une table fournie explicitement par l'appelant (rejeu documenté, test,
    // ou calibration déjà résolue en amont) est employée TELLE QUELLE : elle
    // porte sa propre date et sa propre origine.
    tableEmployee = table;
    motifTable = "table fournie par l'appelant (${table.origine})";
  } else {
    // ★ G.53 — §4 : LES PONDÉRATIONS COURANTES SONT TRANSMISES.
    //
    //  DÉFAUT MESURÉ (corrigé ici) : cet appel passait `magasin: magasin` SEUL,
    //  sans `ponderationsCourantes`. Or `servirTableDecisionnelle` ne compare
    //  l'empreinte des pondérations QUE si elle les reçoit : la branche
    //  « calibration PÉRIMÉE (pondérations changées) » était donc INATTEIGNABLE
    //  en production. Une calibration réestimée SURVIVAIT à un changement des
    //  19 poids et continuait d'être servie — elle décrivait alors une autre
    //  formule que celle qui produit les scores.
    //
    //  ⚠️ Les pondérations transmises sont EXACTEMENT celles qui servent à
    //     construire les scores de cette décision : `poidsV6Projetes` — la même
    //     chaîne canonique, ni une copie, ni une valeur inventée. Le `theta`
    //     éventuellement fourni par l'appelant est celui-là même qui alimente
    //     `probabilitesDecisionnelles` juste en dessous : aucun décalage n'est
    //     possible entre l'empreinte vérifiée et le score calculé.
    // ★★ ANOMALIE 1 (§3.3) — LA CALIBRATION VALIDE EST SERVIE ICI, UNE FOIS
    //    POUR TOUS, PLUS SEULEMENT PAR `deciderOuLire`.
    //
    //  ── LE DÉFAUT MESURÉ ────────────────────────────────────────────────────
    //  Un magasin VALIDE n'était résolu qu'à UN SEUL endroit du dépôt
    //  (`deciderOuLire`, `decision_persistee_course.dart`). Tout autre appelant
    //  de `contexteD4PourCourse` — l'affichage des conseils, le diagnostic D4,
    //  la capture T0, le panneau 3×4, la ligne de réussite — laissait `magasin`
    //  à `null` : `servirTableDecisionnelle` rendait donc TOUJOURS « aucun
    //  magasin : table livrée de Fable », et une calibration dûment réestimée,
    //  persistée et ARMÉE restait INERTE sur ces consommateurs. Elle était
    //  enregistrée, jamais appliquée.
    //
    //  ── CE QUI CHANGE ───────────────────────────────────────────────────────
    //  Le repli sur le magasin de production est fait ICI, dans le PRODUCTEUR
    //  UNIQUE du contexte, et NULLE PART ailleurs. Chaque consommateur qui
    //  appelle `contexteD4PourCourse` obtient donc l'état décisionnel réel de
    //  l'instant sans rien savoir du magasin. Un magasin fourni EXPLICITEMENT
    //  par l'appelant garde la priorité (`??`) : le test, le rejeu documenté et
    //  le laboratoire restent maîtres de leur entrée.
    //
    //  ⚠️ `magasinCalibrationEffectif()` rend `null` tant que la préparation n'a
    //     pas eu lieu : dans ce cas le comportement d'avant est STRICTEMENT
    //     conservé (table livrée, et le motif le dit). Aucune I/O n'est ajoutée
    //     sur un chemin de décision — c'est un accès mémoire.
    //  ⚠️ Aucune règle de calibration n'est ajoutée : `servirTableDecisionnelle`
    //     applique déjà ses gardes (objet périmé ⇒ table livrée, illisible ⇒
    //     table livrée, incohérent ⇒ table livrée).
    final MagasinCalibration? magasinEmploye =
        magasin ?? IaMemoryService.instance.magasinCalibrationEffectif();
    final TableServie servie = servirTableDecisionnelle(
      magasin: magasinEmploye,
      ponderationsCourantes: poidsV6Projetes(theta),
    );
    tableEmployee = servie.table;
    motifTable = servie.motif ?? 'table ${servie.table.origine}';
  }

  final ProbabilitesDecisionnelles p = probabilitesDecisionnelles(
    course: course,
    table: tableEmployee,
    theta: theta,
  );
  return ContexteD4(
    probabilites: p,
    table: tableEmployee,
    motifProvenance: p.disponible
        ? motifTable
        : '$motifTable ; distribution indisponible '
            '(${p.motifIndisponibilite?.name})',
  );
}

/// ★ LE SEUL POINT D'ENTRÉE QUE LES CONSOMMATEURS DOIVENT APPELER.
///
/// §2 de l'arbitrage : « Les widgets, alertes et autres consommateurs doivent
/// exploiter la décision ou son contexte temporel correspondant, et non
/// produire chacun une nouvelle décision autonome. »
///
/// Cette fonction ne décide RIEN elle-même : elle produit le contexte de
/// l'instant, puis le passe à la cascade canonique. Un consommateur qui
/// l'appelle obtient donc la décision ARBITRÉE, sans avoir eu à choisir de
/// probabilité, de table, ni de seuil. Il n'existe pas de second chemin.
///
/// ⚠️ Elle rend un `RecommandationPari` — le même type que la cascade : les
///    consommateurs n'ont AUCUNE adaptation à faire sur ce qu'ils reçoivent.
///    Seule l'entrée change, et elle devient unique.
RecommandationPari deciderPari({
  required ZtCourse course,
  required SeuilsConfianceAdaptatifs seuils,
  required double scoreConf,
  double? score2nd,
  double? score3,
  double? score4,
  required double coteTop,
  TableCalibrationDecisionnelle? table,
  MagasinCalibration? magasin,
  List<double>? theta,
  bool seuilsActifs = kSeuilsD4Actifs,
}) {
  return cascadeRecommandation(
    course: course,
    seuils: seuils,
    scoreConf: scoreConf,
    score2nd: score2nd,
    score3: score3,
    score4: score4,
    coteTop: coteTop,
    contexteD4: contexteD4PourCourse(
      course,
      table: table,
      magasin: magasin,
      theta: theta,
      seuilsActifs: seuilsActifs,
    ),
  );
}

/// ★ VARIANTE ISOLATE — même décision, même instant, aucun accès au singleton.
///
/// Un isolate a sa PROPRE mémoire : `IaMemoryService.instance` y est une
/// instance neuve dont `thetaV6` vaut `null` et dont le magasin de calibration
/// est vide. Appeler [contexteD4PourCourse] là-bas emploierait donc
/// silencieusement l'a priori d'initialisation et la table livrée — c'est-à-dire
/// une décision fondée sur un état qui n'est PAS celui de l'instant.
///
/// Cette variante exige donc que l'appelant TRANSPORTE ce qu'il a capturé
/// (`theta` du processus principal, et la table sérialisée par
/// `TableCalibrationDecisionnelle.versJson()`). Elle ne lit aucun singleton.
///
/// ⚠️ Si [tableJson] ne se reconstitue pas intégralement, on ne devine pas :
///    [contexteD4PourCourse] retombe alors sur son mécanisme habituel, et le
///    motif de provenance le DIT. Aucune calibration partielle n'est employée.
RecommandationPari deciderPariEnIsolate({
  required ZtCourse course,
  required SeuilsConfianceAdaptatifs seuils,
  required double scoreConf,
  double? score2nd,
  double? score3,
  double? score4,
  required double coteTop,
  Object? tableJson,
  List<double>? theta,
  bool seuilsActifs = kSeuilsD4Actifs,
}) {
  return deciderPari(
    course: course,
    seuils: seuils,
    scoreConf: scoreConf,
    score2nd: score2nd,
    score3: score3,
    score4: score4,
    coteTop: coteTop,
    table: TableCalibrationDecisionnelle.depuisJsonComplet(tableJson),
    theta: theta,
    seuilsActifs: seuilsActifs,
  );
}
