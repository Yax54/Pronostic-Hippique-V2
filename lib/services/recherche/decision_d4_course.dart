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
import '../recalibration_dynamique_store.dart' show MagasinCalibration;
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
    final TableServie servie = servirTableDecisionnelle(magasin: magasin);
    tableEmployee = servie.table;
    motifTable = servie.motif ?? 'table ${servie.table.origine}';
  }

  final ProbabilitesDecisionnelles p = probabilitesDecisionnelles(
    course: course,
    table: tableEmployee,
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
