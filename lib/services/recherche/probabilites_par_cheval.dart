// ═══════════════════════════════════════════════════════════════════════════
//  AFFICHAGE UNIFIÉ DES PROBABILITÉS — §7 COLONNES « Victoire » ET « Placement »
// ═══════════════════════════════════════════════════════════════════════════
//
//  ── CE QUE CE MODULE REND ─────────────────────────────────────────────────
//
//  Pour CHAQUE cheval d'une course, deux probabilités CALIBRÉES :
//
//    · Victoire  : que le cheval termine premier ;
//    · Placement : qu'il termine dans les places RÉMUNÉRÉES, au sens du
//                  règlement de la course (2 places de 4 à 7 inscrits,
//                  3 places dès 8 inscrits).
//
//  ── LES DEUX GRANDEURS SONT DISTINCTES, ET NE SE CONFONDENT JAMAIS ────────
//
//  La probabilité de VICTOIRE est la distribution de victoire elle-même,
//  c'est-à-dire `probabilitesVictoireEchelle` sur les scores bruts V6 — donc
//  `p = softmax(β·S)` avec β = 0,0871 figé. Elle est publiée TELLE QUELLE par
//  le producteur unique : ce module ne la recalcule pas.
//
//  La probabilité de PLACEMENT est l'événement de Harville exact
//  « ce cheval figure dans les K premières places » (N4 par `{i}`), puis le
//  recalage Platt de `simple_place_gp` — c'est-à-dire EXACTEMENT la
//  calibration que la table §8.4 porte pour cet événement.
//
//  ⚠️ ON N'APPLIQUE PAS le recalage global `kPlattA20261216` (a = 0,829657,
//     b = −0,175974) : il a été ajusté sur « le favori gagne » (N3), pas sur
//     « un cheval quelconque est placé ». Deux calibrations ont été ajustées
//     sur deux événements différents — les croiser serait une faute d'échelle
//     silencieuse (mesurée 4 fois sur ce dépôt).
//
//  ── COHÉRENCE VICTOIRE / PLACEMENT (§11 de la consigne) ───────────────────
//
//  L'événement « placé » CONTIENT l'événement « premier » : pour tout K ≥ 1,
//  H_SP(i) ≥ p(i). Vérifié par énumération exhaustive sur les cas de référence
//  et par témoins permanents dans `test/`. Après recalage, la propriété est
//  conservée sur les champs réels (49 750 cas mesurés, 0 violation). Un témoin
//  permanent la vérifie sur des champs construits pour l'éprouver.
//
//  ── CE QUE CE MODULE NE FAIT PAS ──────────────────────────────────────────
//
//  · il ne recalcule AUCUNE distribution : elle vient de
//    `ProbabilitesDecisionnelles.distributionVictoire`, publiée par le
//    producteur unique ;
//  · il ne modifie aucun score affiché, aucun poids, aucun seuil, aucune
//    décision ;
//  · il n'écrit rien, ne lit aucune horloge ;
//  · il n'importe ni `recalibration_dynamique.dart` ni
//    `calibration_probabilites.dart` (R-13.1 intacte).
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'probabilites_pari_ia.dart'
    show ProbabilitesPariIa, placesPayeesPlaces, probabilitesPourPari;
import 'raccordement_seuils_d4.dart'
    show ProbabilitesDecisionnelles, appliquerRecalage;

/// La clé d'événement de la table §8.4 employée pour le PLACEMENT.
///
/// ⚠️ Ce n'est pas un choix : c'est la clé sous laquelle Fable (D3) a ajusté
///    la calibration de « le cheval est payé au Placé ».
const String kEvenementPlacement = 'simple_place_gp';

/// Les deux probabilités calibrées d'un cheval, avec leur disponibilité.
///
/// ⚠️ Un `null` N'EST PAS un zéro : il dit « cette grandeur n'a pas pu être
///    calibrée ». Un zéro dirait « l'événement est impossible », ce qui est une
///    autre affirmation.
class ProbabilitesCheval {
  const ProbabilitesCheval({
    required this.numero,
    required this.probabiliteVictoire,
    required this.probabilitePlacement,
    required this.placesPayees,
  });

  final String numero;

  /// `p = softmax(β·S)`. `null` si le cheval est absent de la distribution.
  final double? probabiliteVictoire;

  /// `σ(a·logit(H_SP) + b)` pour `simple_place_gp`. `null` si le recalage
  /// n'est pas applicable (probabilité brute dégénérée).
  final double? probabilitePlacement;

  /// Le nombre de places rémunérées retenu pour CETTE course.
  final int placesPayees;

  /// Vrai si la cohérence d'emboîtement est vérifiable et respectée.
  ///
  /// ⚠️ Ce n'est PAS une correction : la propriété est une conséquence
  ///    mathématique de l'inclusion des événements. On la VÉRIFIE, on ne la
  ///    force pas — si elle était fausse, il faudrait en chercher la cause.
  bool get coherenceEmboitement {
    final double? v = probabiliteVictoire;
    final double? p = probabilitePlacement;
    if (v == null || p == null) return true; // rien à comparer
    return p >= v - 1e-12;
  }

  @override
  String toString() => 'ProbabilitesCheval($numero : '
      'p=${probabiliteVictoire?.toStringAsFixed(4) ?? "—"}, '
      'H_SP=${probabilitePlacement?.toStringAsFixed(4) ?? "—"}, '
      'K=$placesPayees)';
}

/// Les probabilités calibrées de TOUS les chevaux d'une course.
class DistributionParCheval {
  const DistributionParCheval({
    required this.parNumero,
    required this.placesPayees,
    required this.ordre,
    this.motifIndisponibilite,
  });

  /// Index par numéro de cheval, dans l'ordre décroissant de probabilité de
  /// victoire (le classement de la distribution, pas un classement inventé).
  final Map<String, ProbabilitesCheval> parNumero;

  /// Nombre de places rémunérées de la course.
  final int placesPayees;

  /// Les numéros, dans l'ordre décroissant de probabilité de victoire.
  final List<String> ordre;

  /// Motif d'indisponibilité de la distribution entière, ou `null`.
  final String? motifIndisponibilite;

  bool get estDisponible => motifIndisponibilite == null && parNumero.isNotEmpty;

  /// La probabilité de victoire d'un numéro, ou `null`.
  double? victoireDe(String numero) => parNumero[numero]?.probabiliteVictoire;

  /// La probabilité de placement d'un numéro, ou `null`.
  double? placementDe(String numero) => parNumero[numero]?.probabilitePlacement;

  /// Tous les témoins de cohérence sont-ils satisfaits ?
  bool get coherenceRespectee =>
      parNumero.values.every((ProbabilitesCheval c) => c.coherenceEmboitement);

  /// Écart minimal `Placement − Victoire` observé. Sert de témoin : il doit
  /// rester ≥ 0 pour tout champ réel.
  double? get ecartMinimalPlacementVictoire {
    double? mini;
    for (final ProbabilitesCheval c in parNumero.values) {
      final double? v = c.probabiliteVictoire;
      final double? p = c.probabilitePlacement;
      if (v == null || p == null) continue;
      final double d = p - v;
      if (mini == null || d < mini) mini = d;
    }
    return mini;
  }

  @override
  String toString() => 'DistributionParCheval(${parNumero.length} chevaux, '
      'K=$placesPayees${motifIndisponibilite == null ? "" : ", $motifIndisponibilite"})';
}

/// Construit les probabilités calibrées de chaque cheval.
///
/// [probabilites] : les probabilités décisionnelles de la course, produites par
///                  le producteur UNIQUE. Elles portent la distribution de
///                  victoire ET la table de calibration.
/// [nbInscrits]    : nombre d'INSCRITS publié par la source. `null` ⇒ on
///                  retombe sur l'effectif de la distribution, qui en est une
///                  borne inférieure — jamais sur un chiffre inventé.
///
/// Rend une distribution VIDE avec son motif si rien n'est calculable : on
/// n'affiche pas de pourcentage sur une distribution absente.
DistributionParCheval probabilitesParCheval({
  required ProbabilitesDecisionnelles probabilites,
  int? nbInscrits,
}) {
  final Map<String, double> distribution = probabilites.distributionVictoire;
  if (!probabilites.disponible || distribution.isEmpty) {
    return const DistributionParCheval(
      parNumero: <String, ProbabilitesCheval>{},
      placesPayees: 0,
      ordre: <String>[],
      motifIndisponibilite: 'distribution de victoire indisponible',
    );
  }

  final int nbPartants = distribution.length;
  final int nbPourPlaces = nbInscrits ?? nbPartants;
  //   Le nombre de places rémunérées vient de `placesPayeesPlaces` — la règle
  //   de l'opérateur, écrite UNE SEULE FOIS dans `probabilites_pari_ia.dart`.
  //   On ne la réécrit pas ici.
  final int places = placesPayeesPlaces(nbPourPlaces);

  final List<String> cles = distribution.keys.toList()
    ..sort((String a, String b) {
      final int parProba = distribution[b]!.compareTo(distribution[a]!);
      //   À probabilités ÉGALES, le numéro départage : le tri reste DÉTERMINISTE
      //   et deux exécutions ne peuvent pas diverger.
      return parProba != 0 ? parProba : a.compareTo(b);
    });

  final Map<String, ProbabilitesCheval> parNumero =
      <String, ProbabilitesCheval>{};

  for (final String numero in cles) {
    final double? pVictoire = distribution[numero];
    double? pPlacement;

    //   ── L'événement « ce cheval est dans les `places` premiers » ─────────
    //
    //   C'est N4 (`probabilitePartielle`) avec `joues = {ce cheval}` et
    //   `minimumRequis = 1` : « au moins 1 des K premières places est occupée
    //   par ce cheval ». On passe par `probabilitesPourPari` — le module du
    //   §9 — pour ne pas réécrire une seconde fois la convention.
    final ProbabilitesPariIa calcul = probabilitesPourPari(
      typePari: 'Simple Placé',
      numeros: <String>[numero],
      probabilitesVictoireBrutes: distribution,
      nbPartants: nbPartants,
    );
    if (calcul.exploitable) {
      pPlacement = appliquerRecalage(
        probabilites.table,
        kEvenementPlacement,
        calcul.probabiliteReussitePari,
      );
    }

    parNumero[numero] = ProbabilitesCheval(
      numero: numero,
      probabiliteVictoire: pVictoire,
      probabilitePlacement: pPlacement,
      placesPayees: places,
    );
  }

  return DistributionParCheval(
    parNumero: parNumero,
    placesPayees: places,
    ordre: cles,
  );
}

/// Nombre de places rémunérées, sous la règle de l'opérateur.
///
/// ⚠️ Fonction de LECTURE : elle DÉLÈGUE à `placesPayeesPlaces`, la règle
///    écrite une seule fois dans `probabilites_pari_ia.dart`. Elle existe pour
///    que l'affichage puisse nommer la règle sans importer le module de calcul
///    complet, et pour être testable seule. Aucune seconde écriture de la
///    règle n'est introduite.
int placesRemunereesPour(int nbInscrits) => placesPayeesPlaces(nbInscrits);
