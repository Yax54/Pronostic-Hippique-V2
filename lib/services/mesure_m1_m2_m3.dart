// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 2 / É6 — LES TROIS MESURES, DANS LES DÉFINITIONS IMPOSÉES
//
//  ── CE QUE CE FICHIER EST, ET CE QU'IL N'EST PAS ──────────────────────────
//
//  C'est un SERVICE DE MESURE. Il ne pronostique rien, il ne parie rien, il
//  n'écrit rien. Sa seule fonction est de produire trois nombres à partir de
//  TROIS états de pronostic déjà calculés ailleurs, et de rendre ces nombres
//  vérifiables.
//
//  ⚠️ AUCUN FICHIER `ia_*` N'EST MODIFIÉ PAR CE LOT. Ce fichier IMPORTE le
//     moteur, il ne le change pas. L'état B et l'état C sont produits par les
//     points d'entrée EXISTANTS du moteur (`controlerCourseT0`), et l'état A est
//     lu dans l'instantané déjà capturé par É5.
//
//  ── LES DÉFINITIONS, IMPOSÉES, SANS LATITUDE ──────────────────────────────
//
//      M1 = P(C) − P(B)      B = pronostic IA initial (T₀)
//      M2 = P(S) − P(C)      C = analyse IA de contrôle actualisée
//      M3 = P(S) − P(B)      S = pronostic IA + PMU
//
//      Identité :  M3 = M1 + M2      (ALGÉBRIQUE, pas un résidu)
//      λ = 0    ⇒  S = C  ⇒  M2 = 0 et M3 = M1
//      M1 reste LIBRE et peut être ≠ 0
//
//  ── POURQUOI L'IDENTITÉ EST ALGÉBRIQUE, ET POURQUOI CELA SE PROUVE ───────
//
//  `M3 = P(S) − P(B)`. Or `M1 + M2 = [P(C) − P(B)] + [P(S) − P(C)]`. La somme
//  se réduit à `P(S) − P(B)` par simple associativité de l'addition : AUCUN
//  terme n'est ajouté, aucun terme d'interaction n'existe. C'est ce que le plan
//  technique appelle « algébrique, PAS un résidu » : `M3` n'est pas ce qui reste
//  après avoir retiré `M1` et `M2`, c'est une mesure de même nature qu'elles.
//
//  ⚠️ CE QUI REND L'IDENTITÉ NON TRIVIALE, ET QU'IL FAUT DIRE.
//     En arithmétique flottante, `(a − b) + (c − a)` n'est pas toujours
//     exactement `c − b`. L'identité est donc VRAIE PAR CONSTRUCTION mais
//     l'égalité NUMÉRIQUE doit être MESURÉE, pas supposée. La tolérance
//     imposée est 1e-12.
//
//  ── LA DISTINCTION QUI FONDE L2-6.5, ET QUI EST LE CŒUR D'É6 ──────────────
//
//  Deux causes RADICALEMENT différentes peuvent faire bouger `M1` :
//
//    (i)  UNE VARIATION D'INFORMATION — le champ des partants est IDENTIQUE,
//         mais les DONNÉES d'un ou plusieurs partants ont changé (cote, gains,
//         musique, ELO...). L'IA recalcule les mêmes chevaux avec d'autres
//         faits. `[M1 ≠ 0]` mesure alors un apport d'INFORMATION.
//
//    (ii) UNE VARIATION DU CHAMP — ce sont les PARTANTS EUX-MÊMES qui changent
//         (retrait d'un non-partant, par exemple). L'ensemble des chevaux sur
//         lequel `P` est mesuré n'est plus le même. `[M1 ≠ 0]` mesure alors un
//         changement de CHAMP, et non un apport d'information.
//
//  ⚠️ AUCUN TERME D'INTERACTION N'EST INTRODUIT. Le service ne calcule jamais
//     `M1_champ × M1_information`, ni aucune décomposition de ce genre. Il
//     NOMME la cause, il ne la quantifie pas séparément. C'est exactement ce
//     que le §0.1 du plan technique a retiré (erreur 2).
//
//  ── CE QUE `P` EST, ET POURQUOI LE MÊME POUR LES TROIS ────────────────────
//
//  `P` est l'INDICATEUR DE PERFORMANCE du pronostic. Il est fourni par
//  l'appelant sous forme d'une fonction `P: PronosticMesure -> double?`, et le
//  service l'applique IDENTIQUEMENT aux trois états. Il n'existe donc qu'UN
//  seul chemin de calcul de `P` dans tout ce fichier : `_pSeul`. Un état sans
//  valeur (`null`) ne devient JAMAIS 0 — il rend la mesure INDISPONIBLE, ce qui
//  est un état distinct et nommé.
//
//  ⚠️ POURQUOI `double?` ET PAS `double` : un pronostic vide n'a pas de
//     performance. La remplacer par 0 fabriquerait une mesure. Voir
//     `DisponibiliteMesure`.
// ═══════════════════════════════════════════════════════════════════════════

import '../models/zt_models.dart';

/// Identité des trois états comparés.
///
/// ★ CES TROIS VALEURS SONT LES SEULES QUI EXISTENT. Il n'y a pas de quatrième
///   état, pas d'état « combiné », pas d'état intermédiaire.
enum EtatMesure {
  /// **B** — pronostic IA INITIAL, produit à T₀. Référence immuable.
  bInitial,

  /// **C** — analyse IA de CONTRÔLE actualisée. Mesure l'évolution naturelle
  /// des critères existants (notamment R), SANS apport PMU.
  cControle,

  /// **S** — pronostic IA **+ PMU**. C'est C, augmenté de l'information
  /// effectivement collectée auprès du PMU.
  sPmu,
}

/// Cause d'une variation de `M1`.
///
/// ⚠️ CE N'EST PAS UNE DÉCOMPOSITION, C'EST UNE QUALIFICATION. Le service dit
///    LAQUELLE des deux causes est en jeu, il ne mesure pas leur part
///    respective. Aucun terme d'interaction n'existe.
enum CauseVariationM1 {
  /// Le champ des partants est IDENTIQUE, seules les DONNÉES ont changé.
  information,

  /// L'ensemble des partants a changé : la mesure porte sur un autre champ.
  champ,

  /// `M1` est nul (ou non mesurable) : aucune cause à qualifier.
  aucune,
}

/// Pourquoi une mesure est disponible ou non.
enum DisponibiliteMesure {
  /// Les trois `P` sont connus : `M1`, `M2` et `M3` sont calculables.
  disponible,

  /// Au moins un des trois `P` est inconnu (pronostic vide, champ sans
  /// correspondance, état non produit).
  ///
  /// ★ ON N'INVENTE RIEN. Une mesure indisponible n'est jamais rendue comme
  ///   valant 0 : ce serait une mesure fabriquée.
  indisponible,

  /// Le champ de B et celui de C/S ne se recouvrent pas : `P` ne peut pas être
  /// comparé d'un état à l'autre. Distinct de `indisponible`, parce que la
  /// cause est identifiable et qu'elle doit être nommée.
  champsDisjoints,
}

/// Les trois mesures, avec tout ce qu'il faut pour les VÉRIFIER.
///
/// ★ CHAQUE CHAMP EST SOIT MESURÉ, SOIT NUL. Aucune valeur n'est devinée, et
///   aucun `null` n'est remplacé par un zéro commode.
class MesuresM1M2M3 {
  const MesuresM1M2M3({
    required this.pB,
    required this.pC,
    required this.pS,
    required this.m1,
    required this.m2,
    required this.m3,
    required this.sommeM1M2,
    required this.ecartIdentite,
    required this.disponibilite,
    required this.causeM1,
    required this.lambda,
    required this.champIdentique,
    required this.motif,
  });

  /// `P(B)` — performance du pronostic IA initial. `null` si non mesurable.
  final double? pB;

  /// `P(C)` — performance de l'analyse de contrôle actualisée.
  final double? pC;

  /// `P(S)` — performance du pronostic IA + PMU.
  final double? pS;

  /// `M1 = P(C) − P(B)`.
  final double? m1;

  /// `M2 = P(S) − P(C)`.
  final double? m2;

  /// `M3 = P(S) − P(B)`.
  final double? m3;

  /// `M1 + M2`, calculé SÉPARÉMENT de `M3`.
  ///
  /// ★ POURQUOI CE CHAMP EXISTE : l'identité ne se vérifie pas en comparant
  ///   `M3` à lui-même. Il faut que `M1 + M2` soit une grandeur CALCULÉE, et
  ///   que l'écart avec `M3` soit MESURÉ. C'est le seul moyen de rendre la
  ///   preuve falsifiable.
  final double? sommeM1M2;

  /// `|M3 − (M1 + M2)|`, mesuré en valeur absolue.
  ///
  /// ⚠️ L'identité est vraie PAR CONSTRUCTION. Cet écart mesure donc
  ///    l'arithmétique flottante, pas une propriété métier. La tolérance
  ///    imposée par le contrat est 1e-12, et elle est vérifiée dans les tests.
  final double? ecartIdentite;

  final DisponibiliteMesure disponibilite;

  /// Cause de la variation de `M1`, quand il y en a une.
  final CauseVariationM1 causeM1;

  /// Valeur de λ RÉELLEMENT utilisée pour produire S. Lue sur l'état, jamais
  /// supposée. `0.0` aujourd'hui, et c'est un fait mesurable.
  final double lambda;

  /// `true` si le champ des partants de B est IDENTIQUE à celui de C/S.
  ///
  /// ★ C'EST CE CHAMP QUI SÉPARE « variation d'information » de « variation du
  ///   champ ». Il est calculé sur les NUMÉROS, pas sur les scores : deux
  ///   pronostics peuvent porter des scores différents sur le même champ.
  final bool champIdentique;

  /// Motif lisible, jamais vide.
  final String motif;

  bool get estDisponible => disponibilite == DisponibiliteMesure.disponible;

  /// `true` si S a été produit avec `λ = 0`.
  ///
  /// ★ CONSÉQUENCE ATTENDUE, ET ELLE EST MESURÉE AILLEURS : `λ = 0` doit
  ///   entraîner `S = C`, donc `M2 = 0` et `M3 = M1`. Ce getter ne fait que
  ///   constater la valeur de λ ; c'est `L2-6.7` qui vérifie la CONSÉQUENCE.
  bool get lambdaNul => lambda == 0.0;

  @override
  String toString() => 'MesuresM1M2M3(${disponibilite.name}, '
      'P(B)=$pB, P(C)=$pC, P(S)=$pS, '
      'M1=$m1, M2=$m2, M3=$m3, '
      'M1+M2=$sommeM1M2, |M3−(M1+M2)|=$ecartIdentite, '
      'cause=${causeM1.name}, champIdentique=$champIdentique, λ=$lambda)';
}

/// Entrée du service : les TROIS états, et la fonction `P`.
///
/// ⚠️ LES TROIS ÉTATS SONT FOURNIS PAR L'APPELANT, déjà calculés par le moteur.
///    Ce service ne lance AUCUN calcul de pronostic : il ne connaît ni les
///    critères, ni les poids, ni les formules. C'est ce qui garantit qu'il est
///    « hors du moteur » (L2-6.1) et qu'il ne peut pas en modifier le
///    comportement.
class EntreeMesure {
  const EntreeMesure({
    required this.partantsB,
    required this.partantsC,
    required this.partantsS,
    required this.lambda,
  });

  /// Partants de l'état **B** — pronostic IA initial (T₀).
  ///
  /// La liste est celle que le moteur a produite. Elle sert à DEUX choses :
  /// fournir les scores à `P`, et établir le CHAMP (les numéros présents).
  final List<ZtPartant> partantsB;

  /// Partants de l'état **C** — analyse IA de contrôle actualisée.
  final List<ZtPartant> partantsC;

  /// Partants de l'état **S** — pronostic IA + PMU.
  final List<ZtPartant> partantsS;

  /// λ RÉELLEMENT utilisé pour produire S. Lu sur la constante du moteur par
  /// l'appelant, jamais saisi à la main dans un calcul.
  final double lambda;
}

/// Fonction `P` — l'indicateur de performance.
///
/// ★ UNE SEULE SIGNATURE POUR LES TROIS MESURES. C'est la traduction
///   STRUCTURELLE de L2-6.4 : il est impossible d'appliquer un indicateur
///   différent à B, C et S sans écrire un second chemin de calcul.
typedef IndicateurPerformance = double? Function(List<ZtPartant> partants);

/// Service de mesure des trois écarts de performance.
///
/// ★ CE SERVICE EST UNE FONCTION PURE. Il ne touche à AUCUN état global, ne
///   lit AUCUNE préférence, n'écrit RIEN. Deux appels avec les mêmes entrées
///   rendent les mêmes sorties, ce qui rend chaque mesure reproductible.
class MesureM1M2M3 {
  const MesureM1M2M3();

  /// Tolérance imposée par le contrat pour l'identité `M3 = M1 + M2`.
  ///
  /// ⚠️ C'est une tolérance d'ARITHMÉTIQUE FLOTTANTE, pas une tolérance métier.
  ///    Elle est nommée ici pour que le test la cite au lieu de la recopier.
  static const double kToleranceIdentite = 1e-12;

  /// Calcule `M1`, `M2` et `M3` à partir de trois états et d'un indicateur `P`.
  ///
  /// Ordre des opérations, et il est volontaire :
  ///   1. le CHAMP est établi AVANT tout calcul, sur les numéros ;
  ///   2. `P` est appliqué aux trois états par LE MÊME chemin ;
  ///   3. les trois mesures sont calculées séparément ;
  ///   4. `M1 + M2` est calculé COMME UNE GRANDEUR À PART, puis confronté à
  ///      `M3` — c'est ce qui rend l'identité mesurée et non postulée.
  MesuresM1M2M3 mesurer({
    required EntreeMesure entree,
    required IndicateurPerformance P,
  }) {
    // ── 1. LE CHAMP, ÉTABLI SUR LES NUMÉROS ─────────────────────────────
    //
    //   ★ « Même champ » signifie : le MÊME ENSEMBLE DE NUMÉROS. Pas le même
    //     nombre de partants, pas les mêmes scores — les mêmes CHEVAUX.
    //     Deux champs de 8 partants dont un numéro diffère ne sont PAS le même
    //     champ, et le dire est le rôle de `champIdentique`.
    final Set<String> champB = <String>{
      for (final ZtPartant p in entree.partantsB) p.numero,
    };
    final Set<String> champC = <String>{
      for (final ZtPartant p in entree.partantsC) p.numero,
    };
    final Set<String> champS = <String>{
      for (final ZtPartant p in entree.partantsS) p.numero,
    };

    final bool champIdentique = _setsEgaux(champB, champC) &&
        _setsEgaux(champB, champS);

    // ── 2. `P` APPLIQUÉ PAR LE MÊME CHEMIN AUX TROIS ÉTATS ──────────────
    //
    //   ⚠️ Aucun état n'a de traitement privilégié. Les trois passent par le
    //      même appel, avec le même indicateur. C'est L2-6.4.
    final double? pB = _pSeul(P, entree.partantsB);
    final double? pC = _pSeul(P, entree.partantsC);
    final double? pS = _pSeul(P, entree.partantsS);

    // ── 3. DISPONIBILITÉ, NOMMÉE AVANT LES CALCULS ──────────────────────
    //
    //   ★ On ne calcule pas des mesures dont les opérandes manquent. Une
    //     mesure indisponible est DÉCLARÉE, jamais remplacée par zéro.
    if (!champIdentique) {
      // Le champ a changé : les trois P peuvent exister, mais la comparaison
      // garde un sens — c'est même l'objet de L2-6.9. On ne refuse donc pas la
      // mesure ; on la DÉCLARE comme portant sur un champ différent.
      if (pB == null || pC == null || pS == null) {
        return _indisponible(
          pB: pB,
          pC: pC,
          pS: pS,
          lambda: entree.lambda,
          champIdentique: false,
          disponibilite: DisponibiliteMesure.indisponible,
          motif: 'champ DIFFÉRENT et au moins une performance non mesurable : '
              'aucune des trois mesures n\'est calculable sans inventer P.',
        );
      }
    } else if (pB == null || pC == null || pS == null) {
      return _indisponible(
        pB: pB,
        pC: pC,
        pS: pS,
        lambda: entree.lambda,
        champIdentique: true,
        disponibilite: DisponibiliteMesure.indisponible,
        motif: 'au moins une des trois performances est NULLE : '
            'P(B)=$pB, P(C)=$pC, P(S)=$pS. Aucune mesure n\'est fabriquée.',
      );
    }

    // ── 4. LES TROIS MESURES, CALCULÉES SÉPARÉMENT ──────────────────────
    //
    //   ★ CHAQUE MESURE PORTE SUR LES DEUX MÊMES GRANDEURS, DANS L'ORDRE DE SA
    //     DÉFINITION. Aucune n'est déduite d'une autre.
    final double m1 = pC - pB; // M1 = P(C) − P(B)
    final double m2 = pS - pC; // M2 = P(S) − P(C)
    final double m3 = pS - pB; // M3 = P(S) − P(B)

    // ── 5. `M1 + M2` COMME GRANDEUR À PART, PUIS L'ÉCART AVEC `M3` ──────
    //
    //   ⚠️ SI `M3` ÉTAIT DÉFINI COMME `m1 + m2`, la vérification serait
    //      TAUTOLOGIQUE : on comparerait une valeur à elle-même et le test
    //      passerait sans rien démontrer. `M3` est donc calculé depuis
    //      `P(S) − P(B)`, et `sommeM1M2` depuis `M1 + M2`. Les deux chemins
    //      sont indépendants, et l'écart mesure leur accord.
    final double sommeM1M2 = m1 + m2;
    final double ecartIdentite = (m3 - sommeM1M2).abs();

    // ── 6. QUALIFICATION DE LA CAUSE DE VARIATION DE M1 ─────────────────
    final CauseVariationM1 cause;
    if (m1 == 0.0) {
      cause = CauseVariationM1.aucune;
    } else if (champIdentique) {
      cause = CauseVariationM1.information;
    } else {
      cause = CauseVariationM1.champ;
    }

    return MesuresM1M2M3(
      pB: pB,
      pC: pC,
      pS: pS,
      m1: m1,
      m2: m2,
      m3: m3,
      sommeM1M2: sommeM1M2,
      ecartIdentite: ecartIdentite,
      disponibilite: DisponibiliteMesure.disponible,
      causeM1: cause,
      lambda: entree.lambda,
      champIdentique: champIdentique,
      motif: 'trois mesures calculées sur ${champB.length} partant(s) ; '
          'champ ${champIdentique ? "IDENTIQUE" : "DIFFÉRENT"} ; '
          'cause de M1 : ${cause.name}.',
    );
  }

  /// Le SEUL chemin d'application de `P` dans tout ce fichier.
  ///
  /// ★ POURQUOI CETTE MÉTHODE EXISTE, ET POURQUOI ELLE EST PRIVÉE.
  ///   L2-6.4 exige que les trois mesures partagent le même indicateur. Une
  ///   exigence de ce type se démontre STRUCTURELLEMENT, pas par une
  ///   assertion : s'il n'existe qu'UN point d'appel, il est impossible
  ///   d'appliquer un indicateur à B et un autre à S sans écrire une seconde
  ///   méthode. Le test structurel de L2-6.10 s'appuie là-dessus.
  double? _pSeul(IndicateurPerformance P, List<ZtPartant> partants) {
    final double? v = P(partants);
    // ⚠️ Un NaN n'est pas une performance : il est traité comme une absence,
    //    et une absence n'est jamais convertie en zéro.
    if (v == null || v.isNaN || v.isInfinite) return null;
    return v;
  }

  MesuresM1M2M3 _indisponible({
    required double? pB,
    required double? pC,
    required double? pS,
    required double lambda,
    required bool champIdentique,
    required DisponibiliteMesure disponibilite,
    required String motif,
  }) =>
      MesuresM1M2M3(
        pB: pB,
        pC: pC,
        pS: pS,
        m1: null,
        m2: null,
        m3: null,
        sommeM1M2: null,
        ecartIdentite: null,
        disponibilite: disponibilite,
        causeM1: CauseVariationM1.aucune,
        lambda: lambda,
        champIdentique: champIdentique,
        motif: motif,
      );

  static bool _setsEgaux(Set<String> a, Set<String> b) {
    if (a.length != b.length) return false;
    for (final String x in a) {
      if (!b.contains(x)) return false;
    }
    return true;
  }
}
