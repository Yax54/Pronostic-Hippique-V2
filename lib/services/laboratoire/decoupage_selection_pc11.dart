// ═══════════════════════════════════════════════════════════════════════════
//  PC-11 ③ — DÉCOUPAGE SÉLECTION / INDÉPENDANTE, PAR DATE DE RUPTURE
//
//  POURQUOI CE FICHIER EXISTE, ET CE QU'IL N'EST PAS.
//
//  `controlerSurapprentissage` (`outils_statistiques_pc11.dart`) est calculé et
//  prouvé, mais il exige DEUX séries DISTINCTES : une période de SÉLECTION et
//  une période INDÉPENDANTE. Aucune ne lui était fournie, donc il n'était
//  jamais appelé, donc le §3 du panneau affichait un texte statique au lieu
//  d'un contrôle. Le manque n'était pas un calcul : c'était le DÉCOUPAGE.
//
//  Ce module ne calcule AUCUNE statistique. Il ne fait que PARTITIONNER des
//  observations datées, et il refuse de le faire quand la partition ne serait
//  pas honnête. Le calcul reste entièrement dans les outils existants.
//
//  ⚠️ RÈGLE CENTRALE : LE DÉCOUPAGE EST CHRONOLOGIQUE, JAMAIS ALÉATOIRE.
//     Un découpage aléatoire placerait des courses de la même journée de part
//     et d'autre de la rupture ; les deux périodes partageraient alors des
//     conditions de piste, de météo et de forme des chevaux, et le contrôle ne
//     mesurerait plus rien. C'est le défaut classique (« leakage ») que ce
//     fichier doit rendre IMPOSSIBLE PAR CONSTRUCTION.
//
//  ⚠️ ET IL N'EST PAS SEULEMENT CHRONOLOGIQUE : LA RUPTURE EST LA MÉDIANE DES
//     DATES DISTINCTES. Toutes les courses d'un même jour tombent donc du MÊME
//     côté. Un découpage « moitié des lignes » couperait une journée en deux,
//     ce qui reviendrait à faire fuiter l'information de cette journée.
//
//  ⚠️ ADMISSIBILITÉ TEMPORELLE (exigence transverse du dépôt) : la SÉLECTION
//     ne contient QUE des dates STRICTEMENT antérieures à la rupture. Aucune
//     observation postérieure ne participe à la période de sélection. C'est la
//     même règle que celle appliquée aux cotes et aux paris : on ne construit
//     pas un passé avec des informations du futur.
//
//  Aucune horloge, aucun disque, aucun réseau, aucune graine aléatoire : ce
//  module est PUR et DÉTERMINISTE. Deux exécutions sur les mêmes entrées
//  rendent le même découpage. C'est vérifiable par témoin.
// ═══════════════════════════════════════════════════════════════════════════

import 'outils_statistiques_pc11.dart' show kEffectifMinimalPc11;

/// Motif : la clé d'identité ne porte aucune date exploitable.
const String kMotifDecoupageDateIllisible = 'date_illisible';

/// Motif : toutes les observations tombent le même jour — aucune rupture
/// chronologique n'est possible sans couper une journée en deux.
const String kMotifDecoupageUneSeuleDate = 'une_seule_date';

/// Motif : la rupture existe, mais un des deux côtés est trop petit.
const String kMotifDecoupageEffectifInsuffisant = 'effectif_insuffisant';

/// Motif : aucune observation fournie.
const String kMotifDecoupageAucuneObservation = 'aucune_observation';

/// Une observation datée, réduite à ce dont le découpage a besoin.
///
/// ⚠️ Le découpage ne connaît NI le mode, NI la performance : il ne voit
///    qu'une date et une valeur. C'est ce qui garantit qu'il ne peut pas
///    « choisir » un découpage favorable à un mode plutôt qu'à un autre.
class ObservationDatee {
  const ObservationDatee({required this.date, required this.valeur});

  /// Date de la course. Comparée par `DateTime.compareTo`, sans heur d'horloge.
  final DateTime? date;

  /// La mesure transportée. Son sens appartient à l'appelant.
  final double valeur;

  @override
  String toString() => 'ObservationDatee($date, $valeur)';
}

/// Le résultat : deux périodes, ou un motif d'indisponibilité.
class DecoupageTemporal {
  const DecoupageTemporal.disponible({
    required this.selection,
    required this.independante,
    required this.dateRupture,
  })  : motifIndisponibilite = null,
        nbDatesDistinctes = 0;

  const DecoupageTemporal.indisponible({
    required String this.motifIndisponibilite,
    this.nbDatesDistinctes = 0,
  })  : selection = const <double>[],
        independante = const <double>[],
        dateRupture = null;

  final List<double> selection;
  final List<double> independante;

  /// La date de rupture : la sélection est STRICTEMENT antérieure.
  final DateTime? dateRupture;

  final String? motifIndisponibilite;

  /// Nombre de journées distinctes rencontrées — utile pour expliquer un refus.
  final int nbDatesDistinctes;

  bool get estDisponible => motifIndisponibilite == null;

  int get nbSelection => selection.length;
  int get nbIndependante => independante.length;

  @override
  String toString() => estDisponible
      ? 'DecoupageTemporal($nbSelection / $nbIndependante, rupture=$dateRupture)'
      : 'DecoupageTemporal.indisponible($motifIndisponibilite)';
}

/// Partitions [observations] en deux périodes par MÉDIANE DES DATES DISTINCTES.
///
/// Rend un [DecoupageTemporal.disponible] seulement si :
///   • au moins deux journées distinctes existent ;
///   • la sélection (dates STRICTEMENT antérieures à la rupture) contient au
///     moins [effectifMinimal] observations ;
///   • la période indépendante (dates à partir de la rupture) en contient au
///     moins [effectifMinimal] aussi.
///
/// Sinon rend [DecoupageTemporal.indisponible] avec le motif exact. **Aucun
/// découpage de secours n'est tenté** : un contrôle de surapprentissage calculé
/// sur un découpage douteux serait pire qu'aucun contrôle.
///
/// PURE et DÉTERMINISTE. Aucune horloge, aucune graine, aucun accès disque.
DecoupageTemporal decouperParDateDeRupture(
  List<ObservationDatee> observations, {
  int effectifMinimal = kEffectifMinimalPc11,
}) {
  if (observations.isEmpty) {
    return const DecoupageTemporal.indisponible(
        motifIndisponibilite: kMotifDecoupageAucuneObservation);
  }

  // ① Toute observation sans date rend le découpage IMPOSSIBLE : on ne
  //    fabrique aucune date de remplacement, on ne l'écarte pas non plus, car
  //    l'écarter silencieusement changerait l'effectif sans le dire.
  final List<ObservationsAvecDate> datees = <ObservationsAvecDate>[];
  for (final ObservationDatee o in observations) {
    if (o.date == null) {
      return const DecoupageTemporal.indisponible(
          motifIndisponibilite: kMotifDecoupageDateIllisible);
    }
    datees.add(ObservationsAvecDate(o.date!, o.valeur));
  }

  // ② Journées DISTINCTES (comparées au jour près, pas à la milliseconde).
  final List<DateTime> journees = <DateTime>[];
  for (final ObservationsAvecDate o in datees) {
    final DateTime j = DateTime(o.date.year, o.date.month, o.date.day);
    if (!journees.any((DateTime d) => d == j)) journees.add(j);
  }
  journees.sort((DateTime a, DateTime b) => a.compareTo(b));

  if (journees.length < 2) {
    return DecoupageTemporal.indisponible(
      motifIndisponibilite: kMotifDecoupageUneSeuleDate,
      nbDatesDistinctes: journees.length,
    );
  }

  // ③ La rupture est la MÉDIANE des journées distinctes. Elle est prise sur la
  //    liste des JOURS, pas sur celle des observations : une journée très
  //    fournie ne peut donc pas déplacer la frontière à elle seule.
  final DateTime rupture = journees[journees.length ~/ 2];

  final List<double> selection = <double>[];
  final List<double> independante = <double>[];
  for (final ObservationsAvecDate o in datees) {
    final DateTime jour = DateTime(o.date.year, o.date.month, o.date.day);
    // STRICTEMENT antérieur ⇒ sélection. Aucune observation du jour de
    // rupture n'entre dans la sélection.
    if (jour.isBefore(rupture)) {
      selection.add(o.valeur);
    } else {
      independante.add(o.valeur);
    }
  }

  if (selection.length < effectifMinimal || independante.length < effectifMinimal) {
    return DecoupageTemporal.indisponible(
      motifIndisponibilite: kMotifDecoupageEffectifInsuffisant,
      nbDatesDistinctes: journees.length,
    );
  }

  return DecoupageTemporal.disponible(
    selection: selection,
    independante: independante,
    dateRupture: rupture,
  );
}

/// Paire (date, valeur) non nulle — interne au découpage.
class ObservationsAvecDate {
  const ObservationsAvecDate(this.date, this.valeur);
  final DateTime date;
  final double valeur;
}

/// Lit une date dans une clé d'identité PMU `R{n}C{m}_ddmmyyyy`.
///
/// Rend `null` si la clé ne porte pas une date CALENDAIRE VALIDE — jamais de
/// date de remplacement. Aligné sur `IdentiteCoursePmu.depuisCourseKey`, qui
/// refuse déjà 31/02 et 29/02 non bissextile.
///
/// PURE. N'utilise pas `DateTime.parse`, qui accepte des dépassements
/// silencieux (`2026-02-31` → 3 mars) : on reconstruit la date puis on
/// VÉRIFIE qu'aucun champ n'a débordé.
DateTime? dateDepuisCleIdentite(String cle) {
  final String c = cle.trim();
  if (c.isEmpty) return null;

  // ⚠️ LA DATE N'EST PAS FORCÉMENT LE DERNIER SEGMENT.
  //    Formats réels rencontrés dans le dépôt :
  //      • `R1C1_15032026`
  //      • `R2C3_01012026_1735000`   (suffixe de millisecondes)
  //      • `R1C1_15032026_ia`        (suffixe de marquage)
  //    On examine donc CHAQUE segment séparé par `_`, et on retient le premier
  //    qui soit un ddmmyyyy CALENDAIRE VALIDE. Aucune date de remplacement.
  final RegExp motif = RegExp(r'^(\d{2})(\d{2})(\d{4})$');
  for (final String segment in c.split('_')) {
    final RegExpMatch? m = motif.firstMatch(segment);
    if (m == null) continue;

    final int jour = int.parse(m.group(1)!);
    final int mois = int.parse(m.group(2)!);
    final int annee = int.parse(m.group(3)!);
    if (mois < 1 || mois > 12 || jour < 1 || jour > 31) continue;

    final DateTime d = DateTime(annee, mois, jour);
    // Débordement silencieux ⇒ la date n'existe pas réellement (31/02, etc.).
    if (d.year != annee || d.month != mois || d.day != jour) continue;
    return d;
  }
  return null;
}
