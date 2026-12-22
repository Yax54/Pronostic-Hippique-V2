// ═══════════════════════════════════════════════════════════════════════════
//  AFFICHAGE UNIFIÉ DES PROBABILITÉS — LE COMPOSANT COMMUN (§4 à §8)
// ═══════════════════════════════════════════════════════════════════════════
//
//  ── RÔLE ───────────────────────────────────────────────────────────────────
//
//  C'est LE composant unique qui porte, sous la ligne « Pronostic IA » de
//  TOUS les écrans de l'application :
//
//      Réussite du pari : XX,X %
//      Détails IA                              ⌄
//
//  … et, quand on déplie, le panneau à QUATRE COLONNES :
//
//      Cheval | Score IA (pts, neutre) | Victoire (% vert) | Placement (% bleu)
//
//  ── POURQUOI UN SEUL COMPOSANT, ET PAS UN PAR ÉCRAN ───────────────────────
//
//  Le §4 l'exige : « Réutiliser un composant d'affichage commun lorsque cela
//  permet de garantir la cohérence des libellés, des couleurs et des
//  valeurs ». Les couleurs, les unités et les libellés sont donc écrits ICI,
//  une seule fois. Aucun écran ne les recompose.
//
//  ── CE QU'IL NE FAIT JAMAIS ───────────────────────────────────────────────
//
//  ⚠️ Il ne calcule AUCUNE probabilité : elles viennent de
//     `reussiteCompleteDuPari` (§5) et de `probabilitesParCheval` (§7), qui
//     reçoivent la distribution publiée par le producteur UNIQUE.
//  ⚠️ Il ne remplace JAMAIS une probabilité complète par une partielle : la
//     partielle est affichée SOUS SON NOM, sur sa propre ligne.
//  ⚠️ Il ne touche ni à la ligne IA + PMU (§9), ni à l'Arrivée réelle (§10).
//  ⚠️ Il ne lit aucune horloge : l'instant de référence est fourni.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter/material.dart';

import '../../models/zt_models.dart';
import '../../services/presentation_probabilites_ia.dart'
    show formaterPourcentage, formaterScorePoints, kUniteScoreIa;
import '../../services/decision_persistee_course.dart'
    show DecisionCourse, deciderOuLire;
import '../../services/recherche/decision_d4_course.dart'
    show ContexteD4, contexteD4PourCourse;
import '../../services/recherche/probabilites_par_cheval.dart';
// ★ É10/§11 — LECTURE des probabilités CONSERVÉES à T0. Le composant ne les
//   recalcule jamais : il lit la capture écrite au moment de la décision.
import '../../services/recherche/capture_probabilites_t0.dart'
    show
        CaptureProbabilitesT0,
        ProbabiliteChevalT0,
        reussiteConserveePourSelection;
import '../../services/recherche/raccordement_seuils_d4.dart'
    show ProbabilitesDecisionnelles, MotifIndisponibiliteDecision;
import '../../services/recherche/reussite_pari_complet.dart';
import 'fenetre_explication_aura.dart';

// ── LES COULEURS, ÉCRITES UNE SEULE FOIS (§7) ───────────────────────────────
//
// ★ Le §7 est catégorique : « Victoire : VERT, Placement : BLEU. Ne pas
//   inverser ces couleurs. » Elles sont donc publiées ici, et aucun écran ne
//   les redéfinit.
const Color kCouleurProbabiliteVictoire = Color(0xFF4CAF7D);
const Color kCouleurProbabilitePlacement = Color(0xFF64B5F6);
const Color kCouleurScoreIaNeutre = Color(0xFFB0BEC5);

/// Le libellé EXACT de la ligne de réussite (§5).
const String kLibelleReussitePari = 'Réussite du pari';

/// Le libellé EXACT du bouton dépliable (§6).
const String kLibelleDetailsIa = 'Détails IA';

/// Les quatre en-têtes du panneau, dans l'ordre imposé par le §7.
const String kEnTeteCheval = 'Cheval';
const String kEnTeteScoreIa = 'Score IA';
const String kEnTeteVictoire = 'Victoire';
const String kEnTetePlacement = 'Placement';

// ═══════════════════════════════════════════════════════════════════════════
//  1. LA DONNÉE PRÉPARÉE — PURE, TESTABLE SANS INTERFACE
// ═══════════════════════════════════════════════════════════════════════════

/// Une ligne du panneau : un cheval et ses TROIS grandeurs distinctes.
class LigneDetailIa {
  const LigneDetailIa({
    required this.numero,
    required this.scorePoints,
    required this.probabiliteVictoire,
    required this.probabilitePlacement,
    this.probabilitePlacementHarville,
    this.placementCalibre,
  });

  final String numero;

  /// Le score technique, en POINTS. `null` s'il n'est pas connu.
  final double? scorePoints;

  /// La probabilité calibrée de victoire, en FRACTION ]0,1[.
  final double? probabiliteVictoire;

  /// ★★ G.68 — LA PROBABILITÉ DE PLACEMENT **PUBLIÉE** à l'écran.
  ///
  /// Pour le PREMIER cheval du classement IA, c'est la valeur CALIBRÉE
  /// (`simple_place_gp`, son domaine démontré). Pour les autres rangs, c'est
  /// la **Harville exacte** — et son nom le dit —, car aucune calibration n'y
  /// est démontrée. `null` seulement quand l'effectif réglementaire est
  /// indéterminé (G.67).
  final double? probabilitePlacement;

  /// ★★ G.68 — LA HARVILLE EXACTE, pour mémoire et pour les témoins.
  /// `null` si l'effectif réglementaire est indéterminé.
  final double? probabilitePlacementHarville;
  final bool? placementCalibre;

  /// Le score formaté, unité comprise — `'88 pts'`, ou `'—'`.
  ///
  /// ⚠️ Le score n'est JAMAIS formaté en pourcentage : un score de 88 points
  ///    ne signifie pas 88 % (§7, littéral).
  String get texteScore {
    final String? v = formaterScorePoints(scorePoints);
    return v == null ? '—' : '$v $kUniteScoreIa';
  }

  /// La victoire formatée — `'32,0 %'`, ou `'—'`.
  String get texteVictoire => _pourcent(probabiliteVictoire);

  /// Le placement formaté — `'61,0 %'`, ou `'—'`.
  String get textePlacement => _pourcent(probabilitePlacement);

  static String _pourcent(double? v) {
    final String? s = formaterPourcentage(v);
    return s == null ? '—' : '$s %';
  }
}

/// Tout ce que le composant doit afficher, préparé UNE fois.
///
/// ⚠️ Préparer cet objet ne déclenche AUCUN recalcul lourd quand le panneau
///    est fermé : il ne fait que lire des grandeurs déjà produites.
class DonneesAffichageProbabilites {
  const DonneesAffichageProbabilites({
    required this.typePari,
    required this.reussite,
    required this.lignes,
    this.placesPayees,
    this.motifDistribution,
    this.motifPlacementNonCalibre,
  });

  final String typePari;
  final ReussitePari reussite;

  /// Les chevaux de la SÉLECTION EFFECTIVE, dans l'ordre de la sélection.
  final List<LigneDetailIa> lignes;

  /// Nombre de places rémunérées de la course, quand il est connu.
  final int? placesPayees;

  /// Motif de refus du producteur, quand la distribution manque.
  final String? motifDistribution;

  /// ★★ G.68 — Motif de la NON-calibration du placement aux rangs autres que
  /// le premier : le recalage `simple_place_gp` n'a été ajusté que sur le
  /// 1er cheval IA. L'écran doit le nommer plutôt que de laisser croire que
  /// la Harville exacte des autres rangs est une grandeur calibrée.
  final String? motifPlacementNonCalibre;

  /// Le texte exact de la ligne « Réussite du pari : … ».
  ///
  /// Rend « 18,5 % » quand la réussite complète est publiée, et
  /// « Non disponible » sinon — jamais un chiffre de remplacement.
  String get texteReussite {
    if (!reussite.disponible) return kReussiteNonDisponible;
    final String? v = formaterPourcentage(reussite.probabilite);
    return v == null ? kReussiteNonDisponible : '$v %';
  }

  /// La ligne complète, telle qu'elle doit être lue.
  String get ligneReussite => '$kLibelleReussitePari : $texteReussite';

  /// Le motif d'indisponibilité, en clair, ou `null`.
  String? get motifIndisponibilite {
    if (reussite.disponible) return null;
    final MotifReussiteIndisponible? m = reussite.motifIndisponibilite;
    if (m != null) return libelleMotifReussiteIndisponible(m);
    return motifDistribution;
  }

  /// Vrai s'il existe une grandeur partielle à nommer sous la ligne.
  bool get aUneGrandeurPartielle =>
      !reussite.disponible && reussite.aUneGrandeurPartielle;

  /// Le texte de la grandeur partielle, sous SON NOM EXACT.
  String? get texteGrandeurPartielle {
    if (!aUneGrandeurPartielle) return null;
    final String? v = formaterPourcentage(reussite.probabilitePartielle);
    if (v == null) return null;
    final String nom = reussite.libelleGrandeurPartielle ?? 'grandeur partielle';
    return '$nom : $v %';
  }
}

/// Prépare l'affichage depuis des probabilités DÉJÀ produites.
///
/// Fonction PURE : c'est elle que les tests éprouvent sans monter d'interface.
DonneesAffichageProbabilites preparerAffichageProbabilites({
  required String typePari,
  required ProbabilitesDecisionnelles probabilites,
  required List<String> numerosSelection,
  required Map<String, double> scoresParNumero,
  int? nbInscrits,
}) {
  final int? nb = nbInscrits ?? (scoresParNumero.isEmpty
      ? null
      : scoresParNumero.length);

  final ReussitePari reussite = reussiteCompleteDuPari(
    typePari: typePari,
    probabilites: probabilites,
    numeros: numerosSelection.isEmpty ? null : numerosSelection,
  );

  final DistributionParCheval distribution =
      probabilitesParCheval(probabilites: probabilites, nbInscrits: nb);

  //   ⚠️ LES CHEVAUX DU PANNEAU SONT CEUX DE LA SÉLECTION EFFECTIVE, dans
  //      l'ordre où elle est jouée — jamais « les trois premiers » par
  //      défaut, jamais un nombre imposé (§6).
  //
  //   ★ Si l'appelant n'a fourni AUCUNE sélection, on reprend celle que le
  //     module §5 a EFFECTIVEMENT évaluée (`reussite.numeros`) : c'est la
  //     sélection de la décision, celle que D4 a examinée. On n'affiche donc
  //     jamais un panneau vide alors qu'une probabilité a été publiée, et on
  //     n'invente aucune liste.
  final List<String> aDetallier = numerosSelection.isNotEmpty
      ? numerosSelection
      : reussite.numeros;

  final List<LigneDetailIa> lignes = <LigneDetailIa>[
    for (final String numero in aDetallier)
      LigneDetailIa(
        numero: numero,
        scorePoints: scoresParNumero[numero],
        probabiliteVictoire: distribution.victoireDe(numero),
        //   ★★ G.68 — la grandeur PUBLIÉE : la calibrée quand elle existe
        //   (domaine démontré : le 1er IA), sinon la Harville exacte.
        probabilitePlacement: distribution.placementDe(numero) ??
            distribution.placementHarvilleDe(numero),
        probabilitePlacementHarville: distribution.placementHarvilleDe(numero),
        placementCalibre: distribution.placementDe(numero) != null
            ? true
            : (distribution.placementHarvilleDe(numero) != null ? false : null),
      ),
  ];

  return DonneesAffichageProbabilites(
    typePari: typePari,
    reussite: reussite,
    lignes: lignes,
    placesPayees: distribution.placesPayees > 0 ? distribution.placesPayees : null,
    motifDistribution: libelleMotifDistribution(
      probabilites.motifIndisponibilite,
    ),
    motifPlacementNonCalibre: distribution.motifPlacementNonCalibre,
  );
}

/// Les chevaux de la sélection EFFECTIVE pour un type de pari, lus sur la
/// course telle que l'écran la connaît.
///
/// ⚠️ Pour un ticket RÉELLEMENT JOUÉ, l'appelant fournit SA sélection : c'est
///    la règle du §9 (« ne jamais afficher la probabilité du pari conseillé à
///    la place de celle du pari réellement joué »). Cette fonction n'est que
///    le repli du pronostic conseillé.
List<String> selectionEffectiveDepuisCourse({
  required String typePari,
  required List<ZtPartant> partantsParRangIA,
}) {
  final int? profondeur = profondeurSelectionPourType(typePari);
  if (profondeur == null) return const <String>[];
  if (partantsParRangIA.length < profondeur) {
    return <String>[for (final ZtPartant p in partantsParRangIA) p.numero];
  }
  return <String>[
    for (int i = 0; i < profondeur; i++) partantsParRangIA[i].numero
  ];
}

// ═══════════════════════════════════════════════════════════════════════════
//  2. LE COMPOSANT
// ═══════════════════════════════════════════════════════════════════════════

/// Le composant commun d'affichage des probabilités d'un pari.
///
/// [donnees] est DÉJÀ préparé par l'appelant : ce widget ne calcule rien.
/// [couleurFond] / [couleurTexte] permettent de l'insérer dans un encart
/// sombre (les cartes de Conseils IA) ou clair sans reconstruire l'interface.
class LigneReussitePariIa extends StatefulWidget {
  const LigneReussitePariIa({
    super.key,
    required this.donnees,
    this.couleurTexte,
    this.couleurFond,
    this.titreCheval,
    this.compact = false,
  });

  final DonneesAffichageProbabilites donnees;

  /// Couleur du texte. `null` ⇒ `onSurface` du thème.
  final Color? couleurTexte;

  /// Couleur de fond du panneau déplié. `null` ⇒ transparente.
  final Color? couleurFond;

  /// `Cheval n° 7 — NOM` quand l'appelant peut le fournir, pour que la
  /// fenêtre de notion nomme le cheval sans le deviner.
  final String? titreCheval;

  /// Rendu plus serré, pour les tuiles et les listes denses.
  final bool compact;

  @override
  State<LigneReussitePariIa> createState() => _LigneReussitePariIaState();
}

class _LigneReussitePariIaState extends State<LigneReussitePariIa> {
  /// ★ FERMÉ PAR DÉFAUT (§6, littéral : « Être fermé par défaut »).
  bool _ouvert = false;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Color texte = widget.couleurTexte ?? theme.colorScheme.onSurface;
    final DonneesAffichageProbabilites d = widget.donnees;
    final double taille = widget.compact ? 10.5 : 11.5;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        // ── LA LIGNE « Réussite du pari : XX,X % » ────────────────────────
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                d.ligneReussite,
                style: TextStyle(
                  color: texte.withValues(alpha: 0.85),
                  fontSize: taille,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),

        // ── LE MOTIF, quand la réussite complète est indisponible ─────────
        //
        //   ⚠️ Un motif est TOUJOURS affiché : « Non disponible » sans motif
        //      serait indiscernable d'une panne d'affichage.
        if (!d.reussite.disponible && d.motifIndisponibilite != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              'ⓘ ${d.motifIndisponibilite}',
              style: TextStyle(
                color: texte.withValues(alpha: 0.55),
                fontSize: taille - 1.0,
                height: 1.25,
              ),
            ),
          ),

        // ── LA GRANDEUR PARTIELLE, SOUS SON NOM EXACT ────────────────────
        //
        //   Le §5 interdit de la présenter comme la réussite du ticket. Elle
        //   n'apparaît donc QUE quand la complète est indisponible, sur sa
        //   propre ligne, avec son nom complet.
        if (d.texteGrandeurPartielle != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              d.texteGrandeurPartielle!,
              style: TextStyle(
                color: texte.withValues(alpha: 0.55),
                fontSize: taille - 1.0,
                height: 1.25,
                fontStyle: FontStyle.italic,
              ),
            ),
          ),

        // ── LE BOUTON « Détails IA ⌄ » ────────────────────────────────────
        Semantics(
          button: true,
          label: '$kLibelleDetailsIa, ${_ouvert ? 'ouvert' : 'fermé'}',
          child: InkWell(
            onTap: () => setState(() => _ouvert = !_ouvert),
            borderRadius: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    kLibelleDetailsIa,
                    style: TextStyle(
                      color: kCouleurProbabilitePlacement,
                      fontSize: taille,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(
                    //   ★ Le chevron S'INVERSE quand le panneau est ouvert.
                    _ouvert ? Icons.expand_less : Icons.expand_more,
                    size: 16,
                    color: kCouleurProbabilitePlacement,
                  ),
                ],
              ),
            ),
          ),
        ),

        // ── LE PANNEAU, UNIQUEMENT QUAND IL EST OUVERT ────────────────────
        if (_ouvert) _panneau(context, theme, texte, taille),
      ],
    );
  }

  Widget _panneau(BuildContext context, ThemeData theme, Color texte, double taille) {
    final DonneesAffichageProbabilites d = widget.donnees;

    if (d.lignes.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Text(
          'Aucun cheval sélectionné à détailler pour ce pari.',
          style: TextStyle(
            color: texte.withValues(alpha: 0.55),
            fontSize: taille - 1.0,
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
      decoration: BoxDecoration(
        color: widget.couleurFond ?? Colors.transparent,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          // ── L'EN-TÊTE : 4 colonnes ──────────────────────────────────────
          Row(
            children: <Widget>[
              const SizedBox(width: 30, child: Text(kEnTeteCheval, style: _styleEnTete)),
              const SizedBox(width: 4),
              const Expanded(
                flex: 3,
                child: Text(kEnTeteScoreIa, style: _styleEnTete, textAlign: TextAlign.right),
              ),
              const SizedBox(width: 4),
              //   ★ « Victoire » est CLIQUABLE (§8) : petite icône d'info.
              Expanded(
                flex: 3,
                child: _titreCliquable(
                  context,
                  kEnTeteVictoire,
                  NotionProbabilite.victoire,
                  texte,
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                flex: 3,
                child: _titreCliquable(
                  context,
                  kEnTetePlacement,
                  NotionProbabilite.placement,
                  texte,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Divider(
            height: 1,
            color: texte.withValues(alpha: 0.15),
          ),
          // ── LES LIGNES ──────────────────────────────────────────────────
          for (final LigneDetailIa l in d.lignes)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Row(
                children: <Widget>[
                  SizedBox(
                    width: 30,
                    child: Text(
                      l.numero,
                      style: TextStyle(
                        color: texte,
                        fontSize: taille,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  //   ★ Score : unité « pts », couleur NEUTRE.
                  Expanded(
                    flex: 3,
                    child: Text(
                      l.texteScore,
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        color: kCouleurScoreIaNeutre,
                        fontSize: taille,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  //   ★ Victoire : VERT.
                  Expanded(
                    flex: 3,
                    child: Text(
                      l.texteVictoire,
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                        color: kCouleurProbabiliteVictoire,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  //   ★ Placement : BLEU.
                  Expanded(
                    flex: 3,
                    child: Text(
                      l.textePlacement,
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                        color: kCouleurProbabilitePlacement,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (d.lignes.any((l) => l.probabilitePlacement != null))
            Text(
              d.lignes.where((l) => l.probabilitePlacement != null).map((l) {
                final String methode = l.placementCalibre == null
                    ? 'méthode non conservée'
                    : (l.placementCalibre! ? 'Platt' : 'Harville sans recalage');
                return 'N° ${l.numero} · $methode';
              }).join('  /  '),
              style: TextStyle(color: texte.withValues(alpha: 0.75), fontSize: taille - 1),
            ),
          if (d.placesPayees != null && d.placesPayees! > 0)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Text(
                'Placement : ${d.placesPayees} places rémunérées pour cette course.',
                style: TextStyle(
                  color: texte.withValues(alpha: 0.5),
                  fontSize: taille - 1.5,
                ),
              ),
            ),
        ],
      ),
    );
  }

  static const TextStyle _styleEnTete = TextStyle(
    color: Colors.white70,
    fontSize: 10.0,
    fontWeight: FontWeight.w700,
  );

  /// Un titre de colonne CLIQUABLE, avec sa petite icône d'information (§8).
  ///
  /// Le clic ouvre [FenetreNotionProbabilite] — le MÊME système de fenêtres
  /// que la fenêtre des numéros de la ligne IA + PMU.
  Widget _titreCliquable(
    BuildContext context,
    String titre,
    NotionProbabilite notion,
    Color texte,
  ) {
    final Color couleur = notion == NotionProbabilite.victoire
        ? kCouleurProbabiliteVictoire
        : kCouleurProbabilitePlacement;

    return Semantics(
      button: true,
      label: 'Expliquer $titre',
      child: InkWell(
        onTap: () => FenetreNotionProbabilite.ouvrir(
          context,
          notion: notion,
          titreCheval: widget.titreCheval,
          placesRemunerees: widget.donnees.placesPayees,
        ),
        borderRadius: BorderRadius.circular(4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: <Widget>[
            Flexible(
              child: Text(
                titre,
                textAlign: TextAlign.right,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: couleur,
                  fontSize: 10.0,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 1),
            Icon(Icons.info_outline_rounded, size: 11, color: couleur),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
//  3. LE POINT D'ENTRÉE DE PRODUCTION — « une seule porte »
// ═══════════════════════════════════════════════════════════════════════════

/// Construit les données d'affichage depuis une COURSE, en passant par le
/// producteur UNIQUE (`contexteD4PourCourse`).
///
/// ⚠️ C'est le SEUL endroit où un écran doit appeler cette construction. Tout
///    appel direct à la fabrique des probabilités décisionnelles depuis
///    `lib/screens/` ou `lib/widgets/` est déjà interdit par la garde R-6.7 ;
///    cette fonction est la porte de l'affichage.
///
/// Rend `null` quand D4 est désactivé (seuils inactifs) ou quand la course
/// n'a pas de distribution : l'écran n'affiche alors AUCUNE probabilité.
DonneesAffichageProbabilites? donneesAffichageDepuisCourse({
  required ZtCourse course,
  required String typePari,
  List<String>? numerosSelection,
  Map<String, double>? scoresParNumero,
}) {
  final ContexteD4? ctx = contexteD4PourCourse(course);
  if (ctx == null) return null;

  final List<ZtPartant> selectionnes = course.partantsParRangIA;
  final List<String> selection = numerosSelection ??
      selectionEffectiveDepuisCourse(
        typePari: typePari,
        partantsParRangIA: selectionnes,
      );

  final Map<String, double> scores = scoresParNumero ??
      <String, double>{
        for (final ZtPartant p in course.partants) p.numero: p.scoreIA,
      };

  return preparerAffichageProbabilites(
    typePari: typePari,
    probabilites: ctx.probabilites,
    numerosSelection: selection,
    scoresParNumero: scores,
    nbInscrits: course.nombreDeclaresPartants,
  );
}

/// Données d'affichage quand la probabilité ne peut PAS être publiée :
/// ancien pronostic dont la distribution n'a pas été conservée, ou décision
/// lue à T0.
///
/// ⚠️ §10 de la consigne : « Si les données historiques n'existent pas,
///    afficher “Non disponible” avec le motif approprié. » On ne recalcule
///    JAMAIS une probabilité T0 avec les pondérations d'aujourd'hui : ce
///    serait décrire une décision qui n'a pas eu lieu.

/// ★ É10/§11 — CONSTRUIT l'affichage depuis les probabilités CONSERVÉES À T0.
///
/// ── POURQUOI CETTE FONCTION EXISTE ──────────────────────────────────────────
///
///  Une fiche T0 ne peut pas être recalculée : sa distribution n'est plus
///  disponible, et la reconstituer avec les paramètres d'aujourd'hui
///  décrirait une décision qui n'a pas eu lieu (§10). La SEULE manière
///  honnête d'afficher « Victoire 32 % » sur un pronostic enregistré est donc
///  de lire ce qui a été ÉCRIT à T0.
///
///  C'est ce que porte `IaPronostic.captureProbabilites`, et c'est ce que
///  cette fonction rend — SANS aucun calcul.
///
/// ── LES TROIS CAS, ET ILS NE SE CONFONDENT PAS ─────────────────────────────
///
///  ① capture présente et exploitable → on affiche SES valeurs, telles quelles ;
///  ② capture absente (`null`) → « Non disponible » + motif « probabilités non
///     conservées » : c'est une information qui n'a pas été enregistrée, et on
///     ne la fabrique pas ;
///  ③ capture présente mais portant un motif d'indisponibilité (distribution
///     refusée par le producteur au moment T0) → « Non disponible » + CE motif,
///     qui est une PREUVE, pas un silence.
///
/// ⚠️ La sélection affichée reste celle de l'appelant quand il la fournit
///    (ticket joué) : un ticket Trio 5-3-9 lit les probabilités DE 5, 3 et 9,
///    même si la sélection conseillée était différente.
DonneesAffichageProbabilites donneesDepuisCaptureT0({
  required CaptureProbabilitesT0 capture,
  required String typePari,
  List<String>? numerosSelection,
  Map<String, double>? scoresParNumero,
}) {
  final List<String> selection = (numerosSelection != null &&
          numerosSelection.isNotEmpty)
      ? numerosSelection
      : capture.selection;

  final List<LigneDetailIa> lignes = <LigneDetailIa>[
    for (final String numero in selection)
      LigneDetailIa(
        numero: numero,
        //   Le score vient de la capture quand elle le porte ; à défaut, du
        //   dictionnaire fourni par l'appelant. Aucune valeur inventée.
        scorePoints: _scoreCapture(capture, numero) ?? scoresParNumero?[numero],
        probabiliteVictoire: capture.victoireDe(numero),
        probabilitePlacement: capture.placementDe(numero),
        placementCalibre: capture.placementCalibreDe(numero),
      ),
  ];

  // ── LA RÉUSSITE PUBLIÉE DOIT DÉCRIRE LA SÉLECTION AFFICHÉE ──────────────
  //
  //  ⚠️ DÉFAUT FERMÉ ICI : la version précédente affichait les chevaux de
  //     `selection` mais publiait `capture.probabiliteReussiteComplete`, qui ne
  //     décrit QUE `capture.selection`. Un ticket Tiercé joué 5-3-9 sous un
  //     conseil 1-2-3 montrait donc la probabilité de 1-2-3 sous les numéros
  //     5-3-9 — deux affirmations incompatibles dans le même bloc.
  //
  //  Trois cas, et ils ne se confondent pas :
  //   ① type ET sélection identiques à la capture → les valeurs CONSERVÉES sont
  //     déjà celles de la sélection affichée : on les publie telles quelles ;
  //   ② type ou sélection différents → on REJOUE la réussite de la sélection
  //     demandée avec les grandeurs CONSERVÉES (distribution de victoire et
  //     table de calibration de la capture) via le module validé
  //     `reussiteConserveePourSelection` ; aucun autre ticket n'est emprunté ;
  //   ③ le rejeu est impossible (provenance non reconstituable, distribution
  //     vide, sélection non exploitable) → « Non disponible » + MOTIF, jamais
  //     une valeur approchée ni celle d'un autre ticket.
  final bool selectionConservee = _memeSelection(capture.selection, selection);
  final bool typeConserve = capture.typePari == typePari;

  final ReussitePari reussite;
  final String? motifDistribution;

  if (selectionConservee && typeConserve) {
    reussite = ReussitePari(
      typePari: typePari,
      numeros: capture.selection,
      probabilite: capture.probabiliteReussiteComplete,
      definitionEvenement: capture.definitionEvenement,
      libelleGrandeurPartielle: capture.libelleGrandeurPartielle,
      probabilitePartielle: capture.probabilitePartielle,
      motifIndisponibilite: capture.motifIndisponibilite == null
          ? (capture.probabiliteReussiteComplete == null
              ? MotifReussiteIndisponible.distributionIndisponible
              : null)
          : _motifDepuisNom(capture.motifIndisponibilite!),
      evenementCalibre: capture.evenementCalibre,
    );
    motifDistribution = capture.motifIndisponibilite == null
        ? (capture.probabiliteReussiteComplete == null
            ? 'probabilités conservées à T0 sans réussite complète '
                'pour ce type de pari'
            : null)
        : libelleMotifDistribution(
            _motifDistributionDepuisNom(capture.motifIndisponibilite!),
          );
  } else {
    final ReussitePari? rejouee = reussiteConserveePourSelection(
      capture: capture,
      typePari: typePari,
      numeros: selection,
    );
    if (rejouee != null) {
      reussite = rejouee;
      motifDistribution = null;
    } else {
      //   ★ Indisponibilité MOTIVÉE. On nomme la cause réelle : la provenance
      //     de calibration conservée ne permet pas de reconstituer la table, ou
      //     la distribution conservée ne porte pas la sélection jouée. On ne
      //     publie NI la probabilité du conseil, NI une valeur approchée.
      reussite = ReussitePari(
        typePari: typePari,
        numeros: selection,
        probabilite: null,
        definitionEvenement: definitionEvenementPourType(typePari),
        motifIndisponibilite: MotifReussiteIndisponible.distributionIndisponible,
      );
      motifDistribution =
          'sélection jouée différente de celle conservée à T0 : sa réussite '
          'n\'est pas reconstituable depuis les grandeurs enregistrées '
          '(calibration conservée : ${capture.origineCalibration})';
    }
  }

  return DonneesAffichageProbabilites(
    typePari: typePari,
    reussite: reussite,
    lignes: lignes,
    placesPayees: capture.placesPayees > 0 ? capture.placesPayees : null,
    motifDistribution: motifDistribution,
  );
}

/// Deux sélections sont-elles la MÊME ? L'ordre compte : pour `Tiercé Ordre`,
/// une permutation est un autre pari.
bool _memeSelection(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (int i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

double? _scoreCapture(CaptureProbabilitesT0 capture, String numero) {
  for (final ProbabiliteChevalT0 c in capture.probabilitesParCheval) {
    if (c.numero == numero) return c.scorePoints;
  }
  return null;
}

MotifReussiteIndisponible _motifDepuisNom(String nom) {
  for (final MotifReussiteIndisponible m in MotifReussiteIndisponible.values) {
    if (m.name == nom) return m;
  }
  return MotifReussiteIndisponible.distributionIndisponible;
}

/// Le motif du PRODUCTEUR, relu depuis son nom enregistré.
///
/// ⚠️ On ne réinvente aucun libellé : on retrouve l'énumération qui a été
///    sérialisée, et on rend son libellé officiel. Un nom inconnu (format
///    futur) retombe sur « distribution indisponible » plutôt que d'inventer.
MotifIndisponibiliteDecision? _motifDistributionDepuisNom(String nom) {
  for (final MotifIndisponibiliteDecision m
      in MotifIndisponibiliteDecision.values) {
    if (m.name == nom) return m;
  }
  return null;
}
DonneesAffichageProbabilites donneesIndisponibles({
  required String typePari,
  required String motif,
  List<String> numerosSelection = const <String>[],
  Map<String, double> scoresParNumero = const <String, double>{},
}) {
  return DonneesAffichageProbabilites(
    typePari: typePari,
    reussite: ReussitePari(
      typePari: typePari,
      numeros: numerosSelection,
      probabilite: null,
      definitionEvenement: definitionEvenementPourType(typePari),
      motifIndisponibilite: MotifReussiteIndisponible.distributionIndisponible,
    ),
    //   ★ Aucune ligne de détail : sans distribution, il n'existe aucune
    //     probabilité par cheval, et on n'affiche pas un tableau de tirets
    //     qui laisserait croire à une mesure nulle.
    lignes: const <LigneDetailIa>[],
    motifDistribution: motif,
  );
}

// ═══════════════════════════════════════════════════════════════════════════
//  4. L'ENVELOPPE « DEPUIS UNE COURSE » — UNE SEULE RÉSOLUTION, JAMAIS PAR BUILD
// ═══════════════════════════════════════════════════════════════════════════

/// Le composant prêt à l'emploi : il prend une COURSE, résout les données UNE
/// fois, et les passe à [LigneReussitePariIa].
///
/// ── POURQUOI CETTE ENVELOPPE EXISTE (§18, É11) ───────────────────────────
///
/// `contexteD4PourCourse` lit une distribution, applique les recalages et
/// construit une table. L'appeler dans `build` la rejouerait à CHAQUE
/// reconstruction — c'est-à-dire à chaque `setState` d'un écran de liste.
/// Le §18 l'interdit explicitement : « Les détails IA fermés ne doivent pas
/// provoquer inutilement des recalculs mathématiques lourds. »
///
/// La résolution a donc lieu dans `initState` et dans `didUpdateWidget`
/// seulement, quand la COURSE ou le TYPE change. Le panneau fermé ne
/// déclenche AUCUN recalcul : il n'y a rien à recalculer, tout est déjà là.
class LigneReussitePariIaDepuisCourse extends StatefulWidget {
  const LigneReussitePariIaDepuisCourse({
    super.key,
    required this.course,
    required this.typePari,
    this.numerosSelection,
    this.scoresParNumero,
    this.couleurTexte,
    this.couleurFond,
    this.titreCheval,
    this.compact = false,
  });

  final ZtCourse course;

  /// Le type de pari du ticket affiché. Pour un ticket RÉELLEMENT JOUÉ,
  /// l'appelant transmet SON type, jamais celui du conseil IA (§9).
  final String typePari;

  /// La sélection EFFECTIVE. `null` ⇒ celle de la décision pour ce type.
  final List<String>? numerosSelection;

  /// Les scores techniques par numéro. `null` ⇒ `course.partants[i].scoreIA`.
  final Map<String, double>? scoresParNumero;

  final Color? couleurTexte;
  final Color? couleurFond;
  final String? titreCheval;
  final bool compact;

  @override
  State<LigneReussitePariIaDepuisCourse> createState() =>
      _LigneReussitePariIaDepuisCourseState();
}

class _LigneReussitePariIaDepuisCourseState
    extends State<LigneReussitePariIaDepuisCourse> {
  DonneesAffichageProbabilites? _donnees;

  @override
  void initState() {
    super.initState();
    _resoudre();
  }

  @override
  void didUpdateWidget(covariant LigneReussitePariIaDepuisCourse old) {
    super.didUpdateWidget(old);
    if (old.course != widget.course ||
        old.typePari != widget.typePari ||
        old.numerosSelection != widget.numerosSelection) {
      _resoudre();
    }
  }

  /// Résout les données, UNE fois par (course, type, sélection).
  ///
  /// ★ É10/§11 — UNE FICHE T0 LIT SES PROBABILITÉS CONSERVÉES.
  ///
  ///  Avant cette correction, `decision.estLueT0` suffisait à déclarer
  ///  l'indisponibilité : c'était vrai tant que `IaPronostic` ne conservait
  ///  aucune probabilité. Depuis que `captureProbabilites` est écrit à la
  ///  création de la fiche, la règle change, et elle change dans un seul sens :
  ///
  ///    · capture PRÉSENTE  → on l'affiche, telle qu'elle a été enregistrée.
  ///      C'est la seule lecture honnête : ces grandeurs décrivent la décision
  ///      qui a RÉELLEMENT eu lieu.
  ///    · capture ABSENTE   → « Non disponible » + motif. On ne recalcule
  ///      JAMAIS une probabilité T0 avec les pondérations d'aujourd'hui (§10).
  ///
  ///  ⚠️ Le recalcul n'est pas « désactivé » : il n'a jamais existé sur ce
  ///     chemin. Une capture enregistrée n'est jamais réécrite.
  void _resoudre() {
    final DecisionCourse decision =
        deciderOuLire(course: widget.course);

    // ── ① Une fiche T0 existe : on LIT ce qu'elle a conservé ──────────────
    if (decision.estLueT0) {
      final CaptureProbabilitesT0? capture =
          decision.pronostic?.captureProbabilites;

      if (capture != null) {
        _donnees = donneesDepuisCaptureT0(
          capture: capture,
          typePari: widget.typePari,
          numerosSelection: widget.numerosSelection,
          scoresParNumero: widget.scoresParNumero,
        );
        return;
      }

      //   ② Aucune capture conservée : on le DIT, avec son motif.
      _donnees = donneesIndisponibles(
        typePari: widget.typePari,
        motif: 'pronostic enregistré au départ (T0) : la distribution de '
            'victoire n\'a pas été conservée avec lui',
        numerosSelection: widget.numerosSelection ?? const <String>[],
      );
      return;
    }

    // ── ③ Aucune fiche : décision d'instant, distribution disponible ───────
    _donnees = donneesAffichageDepuisCourse(
      course: widget.course,
      typePari: widget.typePari,
      numerosSelection: widget.numerosSelection,
      scoresParNumero: widget.scoresParNumero,
    );
  }

  @override
  Widget build(BuildContext context) {
    final DonneesAffichageProbabilites? d = _donnees;
    //   Seuils D4 désactivés, ou course sans distribution : on n'affiche
    //   AUCUNE probabilité plutôt qu'un chiffre sans fondement.
    if (d == null) return const SizedBox.shrink();
    return LigneReussitePariIa(
      donnees: d,
      couleurTexte: widget.couleurTexte,
      couleurFond: widget.couleurFond,
      titreCheval: widget.titreCheval,
      compact: widget.compact,
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
//  5. L'ENVELOPPE « DEPUIS UNE FICHE PERSISTÉE » — POUR LE CALENDRIER IA
// ═══════════════════════════════════════════════════════════════════════════

/// Le composant prêt à l'emploi pour un pronostic DÉJÀ ENREGISTRÉ.
///
/// ── POURQUOI CETTE ENVELOPNE EXISTE, DISTINCTE DE LA PRÉCÉDENTE ────────────
///
///  `LigneReussitePariIaDepuisCourse` part d'une `ZtCourse` : elle interroge
///  `deciderOuLire`, donc elle a besoin de la course EN MAIN. Le Calendrier IA
///  n'a pas cela : il affiche des pronostics HISTORIQUES, dont la course a
///  disparu du programme courant. Il ne possède que le `IaPronostic`.
///
///  Cette enveloppe prend donc la fiche elle-même, et LIT sa capture. Aucune
///  course, aucune décision, aucun recalcul : c'est la seule lecture possible
///  pour un historique.
///
/// ⚠️ Elle rend `SizedBox.shrink()` quand la fiche ne porte AUCUNE capture :
///    il n'y a alors rien à afficher, et l'on n'affiche pas un panneau de
///    tirets qui laisserait croire à des mesures nulles.
class LigneReussitePariIaDepuisCapture extends StatefulWidget {
  const LigneReussitePariIaDepuisCapture({
    super.key,
    required this.capture,
    required this.typePari,
    this.numerosSelection,
    this.scoresParNumero,
    this.couleurTexte,
    this.couleurFond,
    this.titreCheval,
    this.compact = false,
  });

  /// La capture enregistrée à T0. `null` ⇒ rien à afficher.
  final CaptureProbabilitesT0? capture;

  /// Le type de pari DU TICKET affiché, jamais celui du conseil.
  final String typePari;

  /// La sélection EFFECTIVE. `null` ⇒ celle conservée dans la capture.
  final List<String>? numerosSelection;

  final Map<String, double>? scoresParNumero;
  final Color? couleurTexte;
  final Color? couleurFond;
  final String? titreCheval;
  final bool compact;

  @override
  State<LigneReussitePariIaDepuisCapture> createState() =>
      _LigneReussitePariIaDepuisCaptureState();
}

class _LigneReussitePariIaDepuisCaptureState
    extends State<LigneReussitePariIaDepuisCapture> {
  DonneesAffichageProbabilites? _donnees;

  @override
  void initState() {
    super.initState();
    _resoudre();
  }

  @override
  void didUpdateWidget(covariant LigneReussitePariIaDepuisCapture old) {
    super.didUpdateWidget(old);
    if (old.capture != widget.capture ||
        old.typePari != widget.typePari ||
        old.numerosSelection != widget.numerosSelection) {
      _resoudre();
    }
  }

  /// Résout UNE fois, dans `initState`/`didUpdateWidget` — jamais dans `build`.
  void _resoudre() {
    final CaptureProbabilitesT0? c = widget.capture;
    if (c == null) {
      _donnees = null;
      return;
    }
    _donnees = donneesDepuisCaptureT0(
      capture: c,
      typePari: widget.typePari,
      numerosSelection: widget.numerosSelection,
      scoresParNumero: widget.scoresParNumero,
    );
  }

  @override
  Widget build(BuildContext context) {
    final DonneesAffichageProbabilites? d = _donnees;
    if (d == null) return const SizedBox.shrink();
    return LigneReussitePariIa(
      donnees: d,
      couleurTexte: widget.couleurTexte,
      couleurFond: widget.couleurFond,
      titreCheval: widget.titreCheval,
      compact: widget.compact,
    );
  }
}
