// ═══════════════════════════════════════════════════════════════════════════
//  §9 — RACCORDEMENT DES PROBABILITÉS DES PARIS COMPLEXES (N1 À N6)
//
//  ── POURQUOI CE FICHIER EXISTE ────────────────────────────────────────────
//
//  Le module `probabilites_paris_complexes.dart` (N1 à N6) était CORRECT mais
//  n'avait AUCUN consommateur en production : il n'était importé que par son
//  propre test. Le §9 exige de « terminer les raccordements manquants » et de
//  « ne pas réduire un pari complexe à la probabilité de victoire d'un seul
//  cheval ». C'est ce que fait ce fichier : il TRADUIT une distribution de
//  probabilités de victoire en probabilités de PARI, et rien d'autre.
//
//  ── LES QUATRE GRANDEURS QUE LE §9 IMPOSE DE DISTINGUER ───────────────────
//
//  La consigne les nomme un par un, et interdit de les confondre :
//
//    ① P(réussite du PRONOSTIC IA)      → convention PROPRE À L'APPLICATION
//       (par exemple « Tiercé » = au moins 2 des 3 premiers, cf. §8.2).
//       C'est ce que l'historique mesure quand il dit « bon conseil ».
//
//    ② P(réussite du PARI EFFECTIVEMENT JOUÉ) → règle de la catégorie jouée,
//       dans l'ordre ou en désordre selon ce qui a été demandé au ticket.
//
//    ③ P(GAIN OFFICIEL) → règle de l'OPÉRATEUR, y compris les catégories de
//       consolation (Bonus) et l'inclusion de l'ordre dans le désordre payé
//       quand l'opérateur ne publie qu'un seul rapport. C'est la seule des
//       quatre qui décrive un VERSEMENT.
//
//    ④ ESPÉRANCE MATHÉMATIQUE DE RENDEMENT → `P(gain) × rapport / mise`.
//       Elle vaut `null` dès que le rapport ou la mise sont inconnus : on
//       n'invente JAMAIS un rapport PMU (cf. `estimation_best_bet.dart`, où
//       une cote Gagnant ne peut pas servir de dividende d'un Quinté+).
//
//  Ces quatre nombres ne sont pas des variantes d'écriture : ils peuvent
//  différer du simple au triple sur la même course. Les confondre reviendrait
//  à annoncer un taux de réussite qui ne correspond à aucun versement.
//
//  ── CE QUE CE MODULE NE FAIT PAS ──────────────────────────────────────────
//
//  · il ne calcule AUCUN montant officiel : le moteur B0–B4 de résolution des
//    gains (`moteur_gain_pmu.dart`, `chaine_financiere_officielle.dart`) reste
//    le SEUL à décider d'un versement ;
//  · il ne modifie AUCUNE règle de ticket, AUCUNE mise, AUCUN seuil ;
//  · il n'écrit rien, ne lit aucune horloge, ne dépend d'aucun état ;
//  · il ne remplace pas les probabilités de MARCHÉ (`probabilite_pari_marche`),
//    qui viennent des cotes : les deux sont calculées séparément et ne sont
//    jamais mélangées.
// ═══════════════════════════════════════════════════════════════════════════

import 'probabilites_paris_complexes.dart';

/// Ce que la probabilité de réussite du PRONOSTIC mesure exactement.
///
/// ⚠️ Cette convention appartient à l'APPLICATION. Elle n'est pas la règle de
///    paiement du PMU, et le libellé le dit pour qu'aucun écran ne puisse
///    présenter l'une comme l'autre.
enum ConventionReussitePronostic {
  /// Le cheval désigné doit être 1er.
  premierSeul,

  /// Le cheval désigné doit figurer dans les places payées du Simple Placé.
  dansLesPlaces,

  /// Les deux chevaux désignés doivent occuper les deux premières places,
  /// dans n'importe quel ordre.
  coupleDeuxPremiers,

  /// Les deux chevaux désignés doivent figurer parmi les trois premiers.
  coupleParmiTrois,

  /// Le Tiercé de l'application : au moins 2 des 3 premiers figurent dans la
  /// sélection de 3 (critère du §8.2, plus permissif que la règle officielle).
  tierceAuMoinsDeux,

  /// Le Quarté+ de l'application : au moins 3 des 4 premiers figurent dans la
  /// sélection de 4 (critère du §8.2).
  quarteAuMoinsTrois,

  /// Le Quinté+ de l'application : au moins 4 des 5 premiers figurent dans la
  /// sélection de 5.
  quinteAuMoinsQuatre,
}

/// Les quatre grandeurs distinctes, plus les deux grandeurs de COÛT (N6).
///
/// Aucune de ces valeurs n'est un montant versé : ce sont des probabilités et
/// des effectifs. Le rapport officiel, quand il est fourni, ne sert qu'à
/// l'espérance — il n'est ni recopié ni transformé.
class ProbabilitesPariIa {
  const ProbabilitesPariIa({
    required this.typePari,
    required this.numeros,
    required this.probabilitesVictoire,
    required this.probabiliteReussitePronostic,
    required this.conventionPronostic,
    required this.probabiliteReussitePari,
    required this.probabiliteGainOfficiel,
    required this.esperanceRendement,
    required this.nbCombinaisons,
    required this.coutTotal,
    required this.coteConnue,
    required this.rapportUtilise,
    required this.miseUnitaire,
    this.motifInexploitabilite,
  });

  /// Construction d'un résultat INEXPLOITABLE — jamais un zéro déguisé.
  ///
  /// `probabiliteReussitePari` et `probabiliteGainOfficiel` valent 0 parce
  /// qu'AUCUNE combinaison n'est jouable ; `esperanceRendement` vaut `null`
  /// parce qu'aucun rendement n'existe.
  factory ProbabilitesPariIa.inexploitable({
    required String typePari,
    required List<String> numeros,
    required String motif,
  }) {
    return ProbabilitesPariIa(
      typePari: typePari,
      numeros: numeros,
      probabilitesVictoire: const <String, double>{},
      probabiliteReussitePronostic: 0.0,
      conventionPronostic: ConventionReussitePronostic.premierSeul,
      probabiliteReussitePari: 0.0,
      probabiliteGainOfficiel: 0.0,
      esperanceRendement: null,
      nbCombinaisons: 0,
      coutTotal: null,
      coteConnue: false,
      rapportUtilise: null,
      miseUnitaire: null,
      motifInexploitabilite: motif,
    );
  }

  final String typePari;
  final List<String> numeros;

  /// Distribution de victoire utilisée (somme 1), telle qu'elle a été fournie
  /// après normalisation. Conservée pour que le diagnostic soit auditable.
  final Map<String, double> probabilitesVictoire;

  /// ① Convention de l'APPLICATION.
  final double probabiliteReussitePronostic;
  final ConventionReussitePronostic conventionPronostic;

  /// ② Règle de la CATÉGORIE jouée (ordre/désordre demandé).
  final double probabiliteReussitePari;

  /// ③ Règle de l'OPÉRATEUR, Bonus et inclusions compris.
  final double probabiliteGainOfficiel;

  /// ④ `P(gain officiel) × rapport / mise`. `null` si le rapport ou la mise
  ///    sont inconnus — jamais un rendement fabriqué.
  final double? esperanceRendement;

  /// N6 — nombre de combinaisons distinctes du ticket.
  final int nbCombinaisons;

  /// `nbCombinaisons × miseUnitaire`. `null` si la mise est inconnue.
  final double? coutTotal;

  /// Une cote/rapport exploitable a-t-elle été fournie ?
  final bool coteConnue;

  /// Le rapport effectivement utilisé pour l'espérance, ou `null`.
  final double? rapportUtilise;

  /// La mise unitaire effectivement utilisée, ou `null`.
  final double? miseUnitaire;

  /// Renseigné UNIQUEMENT par [ProbabilitesPariIa.inexploitable].
  final String? motifInexploitabilite;

  bool get exploitable => motifInexploitabilite == null;

  /// Écart entre la convention de l'application et la règle de l'opérateur.
  /// Positif ⇒ l'application est plus PERMISSIVE que le paiement réel.
  double get ecartConventionVsOfficiel =>
      probabiliteReussitePronostic - probabiliteGainOfficiel;

  @override
  String toString() => 'ProbabilitesPariIa($typePari ${numeros.join("-")} : '
      'pronostic=${probabiliteReussitePronostic.toStringAsFixed(4)}, '
      'pari=${probabiliteReussitePari.toStringAsFixed(4)}, '
      'officiel=${probabiliteGainOfficiel.toStringAsFixed(4)}, '
      'E=${esperanceRendement?.toStringAsFixed(4) ?? "—"}, '
      'N6=$nbCombinaisons)';
}

/// Places payées du Simple Placé selon l'effectif réel de la course.
///
/// ⚠️ RÈGLE DE L'OPÉRATEUR, réutilisée telle quelle : 2 places jusqu'à 7
///    partants, 3 places à partir de 8. On ne la redéfinit pas ici — elle est
///    portée par `probabilite_pari_marche.dart` (`placesPayeesSimplePlace`) et
///    par `variantes_mathematiques.dart`. Cette fonction n'existe que parce que
///    le module N1–N6 est volontairement sans dépendance de modèle de course.
int placesPayeesPlaces(int nbPartants) => nbPartants >= 8 ? 3 : 2;

/// ★★ G.67 — ANOMALIE 4 : L'EFFECTIF RÉGLEMENTAIRE, ET SON INCERTITUDE.
///
/// ── LE DÉFAUT QUE CETTE FONCTION FERME ───────────────────────────────────
/// `probabilitesPourPari` ne recevait qu'un `nbPartants`, et tous ses
/// appelants lui passaient `distribution.length` — la LONGUEUR DE L'UNIVERS
/// PROBABILISTE. Or ce n'est pas l'effectif réglementaire : le règlement PMU
/// compte les **INSCRITS** (`nombreDeclaresPartants`, ARB-57), non-partants
/// compris. Avec 8 inscrits dont 1 non-partant, il n'y a que 7 chevaux
/// analysés, et pourtant **3 places** restent payées.
///
///   Mesuré : l'affichage annonçait 3 places (calculées sur `nbInscrits`
///   quand il était connu) tandis que la probabilité de placement était
///   calculée avec 2 places (`nbPartants = 7`). Deux nombres de places pour
///   une seule course.
///
/// ── LA RÈGLE, ET ELLE N'EST PAS NOUVELLE ──────────────────────────────────
/// C'est exactement la marche de `verdictPlace` (ARB-57, déjà arbitré) :
///   ① les inscrits sont CONNUS  ⇒ la règle de l'opérateur s'applique telle
///      quelle (`placesPayeesPlaces`), et moins de 4 inscrits ne donnent
///      aucun pari ;
///   ② les inscrits sont INCONNUS ⇒ `nbPartantsAnalyses` est une borne
///      INFÉRIEURE des inscrits : à 8 partants analysés, il y a forcément au
///      moins 8 inscrits, donc 3 places, sans deviner l'effectif exact ;
///   ③ sinon ⇒ **indéterminé** (`null`). On ne suppose jamais l'effectif le
///      plus favorable, et on n'assimile JAMAIS la longueur de la
///      distribution à l'effectif réglementaire.
///
/// ⚠️ Un cheval NON ANALYSÉ n'est pas un non-partant : il est simplement
///    absent de l'univers probabiliste. Il ne réduit donc jamais l'effectif
///    réglementaire — seul un non-partant officiel le fait, et il est déjà
///    compté hors des inscrits par la source.
int? placesPayeesReglementaires({
  required int? nbInscrits,
  required int nbPartantsAnalyses,
}) {
  if (nbInscrits != null && nbInscrits > 0) {
    if (nbInscrits < 4) return null;
    return placesPayeesPlaces(nbInscrits);
  }
  if (nbPartantsAnalyses >= 8) return 3;
  return null;
}

/// Index de chaque numéro dans la liste TRIÉE des clés.
///
/// ⚠️ Le tri rend la correspondance DÉTERMINISTE : sans lui, l'ordre
///    d'itération d'une `Map` déciderait du résultat, et deux exécutions
///    pourraient diverger. C'est la condition pour que N1–N6, qui travaillent
///    sur des INDICES, désignent toujours les mêmes chevaux.
Map<String, int> indexDesNumeros(Map<String, double> probabilites) {
  final List<String> cles = probabilites.keys.toList()..sort();
  return <String, int>{for (int i = 0; i < cles.length; i++) cles[i]: i};
}

/// Distribution de victoire sous forme de LISTE, dans l'ordre de
/// [indexDesNumeros]. C'est la représentation qu'attendent N1 à N6.
List<double> listeDesProbabilites(Map<String, double> probabilites) {
  final List<String> cles = probabilites.keys.toList()..sort();
  return <double>[for (final String c in cles) probabilites[c]!];
}

/// Construit les quatre probabilités + N6 pour un pari donné.
///
/// [typePari]     : libellé EXACT de l'application (« Simple Gagnant »,
///                  « Gagnant+Placé », « Tiercé », « Quarté+ », « Quinté+ »,
///                  « Couplé Gagnant »…).
/// [numeros]      : chevaux engagés, dans l'ordre joué s'il y en a un.
/// [avecOrdre]    : le ticket demande-t-il l'ordre exact ?
/// [rapportOfficiel] : rapport publié pour CETTE catégorie. `null` ⇒ espérance
///                  inconnue. Jamais remplacé par une cote Gagnant.
/// [miseUnitaire] : mise d'UNE combinaison. `null` ⇒ coût inconnu.
/// [nbPartants]   : effectif de la course (pour les places payées).
/// [regleOrdre]   : règle de l'opérateur sur l'inclusion de l'ordre.
ProbabilitesPariIa probabilitesPourPari({
  required String typePari,
  required List<String> numeros,
  required Map<String, double> probabilitesVictoireBrutes,
  required int nbPartants,
  /// ★★ G.67 — ANOMALIE 4 : LE NOMBRE RÉGLEMENTAIRE DE PLACES PAYÉES.
  ///
  /// ⚠️ `nbPartants` est un paramètre HISTORIQUE qui, chez tous les appelants
  ///    de production, valait `distribution.length` — la longueur de
  ///    l'univers probabiliste, qui n'est PAS l'effectif réglementaire.
  ///    Ce paramètre-ci porte la grandeur que le règlement désigne, calculée
  ///    par [placesPayeesReglementaires]. Quand il est fourni, il gouverne ;
  ///    `nbPartants` reste accepté pour ne casser aucun appelant existant.
  int? placesReglementaires,
  bool avecOrdre = false,
  double? rapportOfficiel,
  double? miseUnitaire,
  RegleOrdrePmu regleOrdre = RegleOrdrePmu.ordreInclus,
}) {
  final Map<String, double> p = normaliserProbabilites(probabilitesVictoireBrutes);
  if (p.isEmpty || numeros.isEmpty) {
    return ProbabilitesPariIa.inexploitable(
      typePari: typePari,
      numeros: numeros,
      motif: 'distribution de victoire ou sélection vide',
    );
  }
  final Map<String, int> index = indexDesNumeros(p);
  final List<double> liste = listeDesProbabilites(p);
  // Les chevaux demandés doivent TOUS exister dans la distribution, et être
  // distincts : un numéro absent n'a pas de probabilité inventée.
  final Set<int> demandes = <int>{};
  for (final String n in numeros) {
    final int? i = index[n];
    if (i == null) {
      return ProbabilitesPariIa.inexploitable(
        typePari: typePari,
        numeros: numeros,
        motif: 'le numéro « $n » est absent de la distribution',
      );
    }
    if (!demandes.add(i)) {
      return ProbabilitesPariIa.inexploitable(
        typePari: typePari,
        numeros: numeros,
        motif: 'le numéro « $n » est répété : combinaison invalide',
      );
    }
  }
  final List<int> idx = demandes.toList()..sort();
  //   ★ G.67 — le nombre de places vient de l'EFFECTIF RÉGLEMENTAIRE quand il
  //   est fourni ; à défaut seulement, du paramètre historique. Un appelant de
  //   production qui connaît les inscrits DOIT le fournir.
  final int places = placesReglementaires ?? placesPayeesPlaces(nbPartants);
  final int k = idx.length;

  // ── ① CONVENTION DE L'APPLICATION ────────────────────────────────────────
  final ConventionReussitePronostic convention;
  double prog;
  switch (typePari) {
    case 'Simple Gagnant':
      convention = ConventionReussitePronostic.premierSeul;
      prog = probabiliteOrdreExact(liste, idx);
    case 'Simple Placé':
      convention = ConventionReussitePronostic.dansLesPlaces;
      // ⚠️ N4 (event partiel) et NON N3 (inclusion) : « ce cheval est dans les
      //    `places` premiers » est un evenement PARTIEL a m = 1 place occupee
      //    sur `places`. N3 exigerait que TOUTES les `places` soient dans le
      //    jeu, ce qui rend 0 des qu'on ne joue qu'un cheval — verifie
      //    numeriquement : N3(p=[.4,.25,.18,.10,.07], {0}, k=3) = 0, alors que
      //    la probabilite cherchee vaut 0,884810529782880.
      prog = probabilitePartielle(liste, idx,
          nbPremieres: places, minimumRequis: idx.length);
    case 'Gagnant+Placé':
      // La convention de l'application pour ce pari est « AU MOINS le Placé »
      // (`probabilite_pari_marche.dart` le dit explicitement).
      convention = ConventionReussitePronostic.dansLesPlaces;
      prog = probabilitePartielle(liste, idx,
          nbPremieres: places, minimumRequis: idx.length);
    case 'Couplé Gagnant':
      convention = ConventionReussitePronostic.coupleDeuxPremiers;
      prog = probabiliteDesordre(liste, idx);
    case 'Couplé Placé':
      convention = ConventionReussitePronostic.coupleParmiTrois;
      // ⚠️ N4 et non N3, même raison que ci-dessus : « les DEUX chevaux parmi
      //    les trois premiers » est un événement PARTIEL (2 places occupées
      //    sur 3). N3 exigerait que les TROIS places soient dans un jeu de
      //    deux chevaux, ce qui est impossible et rendrait 0 en silence.
      prog = probabilitePartielle(liste, idx,
          nbPremieres: 3, minimumRequis: idx.length);
    case 'Tiercé':
    case 'Tiercé Ordre':
    case 'Tiercé Désordre':
      convention = ConventionReussitePronostic.tierceAuMoinsDeux;
      prog = probabilitePartielle(liste, idx,
          nbPremieres: 3, minimumRequis: 2);
    case 'Quarté+':
      convention = ConventionReussitePronostic.quarteAuMoinsTrois;
      prog = probabilitePartielle(liste, idx,
          nbPremieres: 4, minimumRequis: 3);
    case 'Quinté+':
      convention = ConventionReussitePronostic.quinteAuMoinsQuatre;
      prog = probabilitePartielle(liste, idx,
          nbPremieres: 5, minimumRequis: 4);
    default:
      return ProbabilitesPariIa.inexploitable(
        typePari: typePari,
        numeros: numeros,
        motif: 'type de pari non couvert par le §9',
      );
  }

  // ── ② RÈGLE DE LA CATÉGORIE JOUÉE ────────────────────────────────────────
  // C'est la probabilité que le TICKET tel qu'il est rédigé rapporte.
  double pari;
  switch (typePari) {
    case 'Simple Gagnant':
      pari = probabiliteOrdreExact(liste, idx);
    case 'Simple Placé':
      pari = probabilitePartielle(liste, idx,
          nbPremieres: places, minimumRequis: idx.length);
    case 'Gagnant+Placé':
      // Deux composantes distinctes : on retient la PLUS FAIBLE exigence, qui
      // est celle qui paie au minimum (le Placé).
      pari = probabilitePartielle(liste, idx,
          nbPremieres: places, minimumRequis: idx.length);
    case 'Couplé Placé':
      // « Les deux chevaux parmi les trois premiers » = evenement partiel a
      // m = 2 places occupees sur 3 (les deux chevaux joues).
      pari = probabilitePartielle(liste, idx,
          nbPremieres: 3, minimumRequis: idx.length);
    case 'Couplé Gagnant':
    case 'Tiercé':
    case 'Tiercé Ordre':
    case 'Tiercé Désordre':
    case 'Quarté+':
    case 'Quinté+':
      pari = avecOrdre
          ? probabiliteOrdreExact(liste, idx)
          : probabiliteDesordre(liste, idx);
    default:
      return ProbabilitesPariIa.inexploitable(
        typePari: typePari,
        numeros: numeros,
        motif: 'type de pari non couvert par le §9',
      );
  }

  // ── ③ RÈGLE DE L'OPÉRATEUR, BONUS COMPRIS ────────────────────────────────
  //
  //  ⚠️ C'est ici que l'on ne confond PAS « l'app réussit » et « le PMU paie ».
  //     Pour les paris à catégories multiples, l'opérateur paie aussi des
  //     catégories de consolation, qui ÉLARGISSENT l'événement payant.
  double officiel;
  switch (typePari) {
    case 'Tiercé':
    case 'Tiercé Désordre':
      // ⚠️ PAS de bonus invente. Le referentiel du depot
      //    (`referentiel_paris_pmu.dart`, E_TIERCE) enumere exactement trois
      //    categories : « Ordre », « Désordre », « 1 NP ». L'ordre exact est
      //    CONTENU dans le desordre (le desordre somme TOUTES les
      //    permutations, ordre exact compris) : l'union vaut donc le desordre,
      //    et rien de plus. Le critere « au moins 2 des 3 » est celui de
      //    l'APPLICATION (§8.2) : il figure en ① et n'a pas sa place ici.
    case 'Tiercé Ordre':
      // La catégorie « ordre » paie l'ordre exact ; le désordre paie moins.
      // L'événement « un versement est dû » est l'UNION, donc le plus grand.
      officiel = officialMax(
        probabiliteOrdreExact(liste, idx),
        probabiliteDesordre(liste, idx),
      );
    case 'Quarté+':
      // Ordre, désordre ET Bonus (au moins 3 des 4) coexistent chez
      // l'opérateur. L'union est dominée par le Bonus, le plus large.
      officiel = probabiliteDesordre(liste, idx);
      final double bonus = probabilitePartielle(liste, idx,
          nbPremieres: 4, minimumRequis: 3);
      officiel = officialMax(officiel, bonus);
    case 'Quinté+':
      // Bonus 4 sur 5 : au moins 4 des 5 premiers.
      officiel = probabiliteDesordre(liste, idx);
      final double bonus = probabilitePartielle(liste, idx,
          nbPremieres: 5, minimumRequis: 4);
      officiel = officialMax(officiel, bonus);
    case 'Couplé Gagnant':
      // L'opérateur ne publie qu'un rapport : l'ordre exact y est inclus.
      officiel = probabiliteCombinaisonPmu(
        liste,
        combinaison: idx,
        ordreJoue: avecOrdre ? idx : null,
        regle: regleOrdre,
      );
    case 'Couplé Placé':
      officiel = probabilitePartielle(liste, idx,
          nbPremieres: 3, minimumRequis: idx.length);
    case 'Simple Gagnant':
      officiel = probabiliteOrdreExact(liste, idx);
    case 'Simple Placé':
    case 'Gagnant+Placé':
      officiel = probabilitePartielle(liste, idx,
          nbPremieres: places, minimumRequis: idx.length);
    default:
      return ProbabilitesPariIa.inexploitable(
        typePari: typePari,
        numeros: numeros,
        motif: 'type de pari non couvert par le §9',
      );
  }

  // ── N6 — NOMBRE DE COMBINAISONS ET COÛT ──────────────────────────────────
  final int combinaisons =
      nombreCombinaisonsN6(k, k, ordre: avecOrdre);

  // ── ④ ESPÉRANCE DE RENDEMENT ─────────────────────────────────────────────
  final bool rapportConnu = rapportOfficiel != null &&
      rapportOfficiel.isFinite &&
      rapportOfficiel > 0.0;
  final bool miseConnue = miseUnitaire != null &&
      miseUnitaire.isFinite &&
      miseUnitaire > 0.0;
  // ⚠️ Sans rapport OU sans mise, l'espérance est INCONNUE. Rendre 0,0
  //    laisserait croire à un rendement nul, ce qui est une autre affirmation.
  final double? esperance = (rapportConnu && miseConnue)
      ? officiel * rapportOfficiel / miseUnitaire
      : null;

  return ProbabilitesPariIa(
    typePari: typePari,
    numeros: numeros,
    probabilitesVictoire: p,
    probabiliteReussitePronostic: prog.clamp(0.0, 1.0),
    conventionPronostic: convention,
    probabiliteReussitePari: pari.clamp(0.0, 1.0),
    probabiliteGainOfficiel: officiel.clamp(0.0, 1.0),
    esperanceRendement: esperance,
    nbCombinaisons: combinaisons,
    coutTotal: miseConnue ? combinaisons * miseUnitaire : null,
    coteConnue: rapportConnu,
    rapportUtilise: rapportConnu ? rapportOfficiel : null,
    miseUnitaire: miseConnue ? miseUnitaire : null,
  );
}

/// Maximum de deux probabilités d'événements dont l'un CONTIENT l'autre.
///
/// ⚠️ C'est un maximum, PAS une somme : deux catégories payantes d'un même
///    ticket ne se cumulent pas (un ticket n'est jamais payé deux fois). Quand
///    la catégorie payante la plus large contient l'autre, l'union vaut
///    exactement la plus large. Le nom est explicite pour qu'aucun lecteur ne
///    prenne ce maximum pour une addition.
double officialMax(double a, double b) => a > b ? a : b;
