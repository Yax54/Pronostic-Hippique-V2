// ═══════════════════════════════════════════════════════════════════════════
//  ARB-57.3 — ÉLIGIBILITÉ D'UNE RECOMMANDATION AU REGARD DE L'OFFRE RÉELLE PMU
//
//  PÉRIMÈTRE, ET IL EST ÉTROIT PAR CONSTRUCTION.
//
//  Ce module ne décide PAS quel pari conseiller : cette décision appartient
//  entièrement à `cascadeRecommandation` (`recommandation_pari_service.dart`),
//  avec ses scores, ses poids, ses seuils et ses combinaisons de chevaux. Rien
//  de tout cela n'est lu, ni modifié, ni recalculé ici.
//
//  Il répond à UNE seule question, la seule que la consigne lui confie :
//  « ce pari, que la cascade a déjà choisi de proposer, est-il RÉELLEMENT
//  ouvert par le PMU sur cette course ? »
//
//  Les quatre règles, et rien de plus :
//    ① pari OUVERT          → la recommandation est conservée telle quelle ;
//    ② pari FERMÉ           → la recommandation est écartée ;
//    ③ offre INCONNUE       → la recommandation est conservée, et il est dit
//                             que la disponibilité N'A PAS PU être confirmée ;
//    ④ offre CONNUE et VIDE → aucune recommandation de pari n'est disponible.
//
//  ⚠️ AUCUNE TABLE DE SUBSTITUTION. Un Couplé Placé indisponible ne devient
//     JAMAIS un Couplé Ordre, ni un Tiercé, ni quoi que ce soit d'autre. Le
//     repli autorisé est d'une autre nature : la cascade POURSUIT son ordre de
//     sélection existant, et chaque pari suivant doit satisfaire INDÉPENDAMMENT
//     ses propres conditions IA **et** appartenir à l'offre réelle. Autrement
//     dit : on ne remplace pas un pari par un autre, on continue de descendre
//     une liste qui existe déjà — et l'on s'arrête dès qu'aucun candidat ne
//     satisfait les deux conditions à la fois.
//
//  ⚠️ `enVente` : DEUX QUESTIONS DISTINCTES, ET IL A FALLU LES SÉPARER.
//
//     MESURE, INCHANGÉE DEPUIS L'ORIGINE : sur les 2 228 entrées `paris[]` des
//     programmes du corpus, `enVente` vaut `false` 2 228 fois et `true` 0 fois.
//     Ces courses sont DÉJÀ COURUES ; une course courue n'est plus en vente. La
//     valeur a donc été relevée APRÈS le départ, et elle ne peut RIEN dire de
//     ce qui était ouvert AVANT. S'en servir comme filtre écarterait toutes les
//     recommandations du corpus : c'est précisément ce qu'interdit la consigne
//     « ne pas réinterpréter rétroactivement les données historiques à partir
//     d'informations relevées après le départ ».
//
//     CE QUI A CHANGÉ, ET SEULEMENT CELA : la question « le type de pari
//     existe-t-il dans l'offre ? » et la question « sa vente est-elle ouverte ? »
//     étaient confondues. Elles sont maintenant posées séparément, et la
//     seconde n'est tranchée QUE sur une observation temporellement admissible
//     (`observationAvantDepart == true`). Aucune cascade, aucun poids, aucun
//     seuil n'est touché : la seule chose ajoutée est un verdict en plus, rendu
//     sur la même donnée, avec sa condition d'admissibilité explicite.
//
//     Conséquence vérifiable sur le corpus : `observationAvantDepart` y vaut
//     `null` (inconnue) ⇒ `pariEnVente` rend `null` ⇒ verdict
//     `ouvertureNonConfirmee` ⇒ recommandation CONSERVÉE. Le corpus n'est donc
//     pas filtré davantage qu'avant. Une course réelle en temps réel, observée
//     avant le départ, peut désormais rendre `venteFermee` et écarter un pari
//     réellement non jouable — ce que l'ancien code ne savait pas faire.
//
//  ⚠️ UN CHAMP ABSENT N'EST JAMAIS « VENTE FERMÉE » NI « OFFRE VIDE ».
//     Une offre absente rend `null` = INCONNUE, et non une liste vide. C'est
//     toute la différence entre « le PMU n'ouvre aucun pari » et « je ne sais
//     pas ce que le PMU ouvre » — la première retire une recommandation, la
//     seconde n'autorise simplement aucune conclusion.
// ═══════════════════════════════════════════════════════════════════════════

import '../models/zt_models.dart';

/// Résultat de la confrontation d'UN pari conseillé à l'offre réelle.
enum EligibilitePari {
  /// Le pari est réellement ouvert : la recommandation est conservée.
  ouvert,

  /// Le TYPE DE PARI n'appartient pas à l'offre publiée (ou l'offre est
  /// publiée sans ce type) : la recommandation est ÉCARTÉE.
  ///
  /// ⚠️ Ne pas confondre avec [venteFermee] : ici le PMU ne propose pas ce
  ///    type sur cette course ; là, il le propose mais n'en ouvre pas la vente.
  ferme,

  /// Le TYPE EXISTE dans l'offre, mais une observation ADMISSIBLE (relevée
  /// AVANT le départ) établit que la vente est FERMÉE.
  ///
  /// La recommandation est ÉCARTÉE : proposer un pari dont la vente est
  /// fermée serait une promesse que l'utilisateur ne peut pas honorer.
  ///
  /// Ce verdict ne peut être rendu que sur une observation temporellement
  /// admissible (`observationAvantDepart == true`). Une valeur relevée après
  /// le départ ne produit JAMAIS ce verdict — elle produit
  /// [ouvertureNonConfirmee].
  venteFermee,

  /// Le TYPE EXISTE dans l'offre, mais l'OUVERTURE EFFECTIVE À LA VENTE n'est
  /// pas établie : aucune observation, ou observation TARDIVE (relevée après
  /// le départ, donc inadmissible pour conclure sur ce qui était jouable).
  ///
  /// La recommandation est CONSERVÉE, mais l'écran doit dire que l'ouverture
  /// n'est pas confirmée. C'est le seul verdict honnête : ni affirmer
  /// « jouable » sur une information absente, ni supprimer la recommandation
  /// sur cette même absence.
  ouvertureNonConfirmee,

  /// L'offre n'a pas été publiée : la recommandation est conservée, mais sa
  /// disponibilité N'EST PAS CONFIRMÉE. L'appelant doit le dire.
  disponibiliteNonConfirmee,

  /// L'offre est publiée et VIDE : aucun pari n'est disponible sur la course.
  aucunPariDisponible,
}

/// Le libellé de recommandation correspond-il à un code API PMU ?
///
/// Rend `null` pour un libellé qui n'a AUCUN équivalent PMU — et non un code
/// choisi par défaut. Deux cas réels et volontairement non résolus :
///   • `'Gagnant+Placé'` est un ticket applicatif à DEUX composantes
///     (un Simple Gagnant + un Simple Placé). Ce n'est pas un pari PMU : il
///     n'existe aucun code à interroger, et l'assimiler à l'un des deux
///     reviendrait à décider à la place du PMU. Il tombe donc en
///     « disponibilité non confirmée » ;
///   • `'À surveiller'` n'est pas un pari du tout (abstention).
///
/// Les autres libellés sont résolus par une table FERMÉE, alignée sur les codes
/// réellement observés dans les programmes et les rapports.
String? codePmuPourLibelleRecommandation(String? libelle) {
  switch ((libelle ?? '').trim()) {
    case 'Simple Gagnant':
      return 'E_SIMPLE_GAGNANT';
    case 'Simple Placé':
      return 'E_SIMPLE_PLACE';
    case 'Couplé Gagnant':
    case 'Couplé Désordre':
      // Le PMU ne publie pas de Couplé Désordre distinct : le Couplé Gagnant EST
      // le couplé sans ordre. Rattachement exact, pas une assimilation.
      return 'E_COUPLE_GAGNANT';
    case 'Couplé Placé':
      return 'E_COUPLE_PLACE';
    case 'Couplé Ordre':
      return 'E_COUPLE_ORDRE';
    case 'Tiercé':
    case 'Tiercé Ordre':
    case 'Tiercé Désordre':
      return 'E_TIERCE';
    case 'Quarté+':
      return 'E_QUARTE_PLUS';
    case 'Quinté+':
      return 'E_QUINTE_PLUS';
    default:
      // `Gagnant+Placé`, `À surveiller`, libellé vide ou inconnu.
      return null;
  }
}

/// Confronte un libellé de recommandation à l'offre réelle de [course].
///
/// PURE : aucune horloge, aucune écriture, aucun accès disque. Ne lit que
/// `course.offreParisPmu` — jamais le nombre de chevaux, jamais les scores.
EligibilitePari eligibilitePariConseille(ZtCourse course, String? libelle) {
  final offre = course.offreParisPmu;

  // ③ Offre INCONNUE : aucun pari n'est écarté, mais rien n'est confirmé.
  if (offre == null) return EligibilitePari.disponibiliteNonConfirmee;

  // ④ Offre publiée et VIDE : plus rien à proposer.
  if (offre.isEmpty) return EligibilitePari.aucunPariDisponible;

  final code = codePmuPourLibelleRecommandation(libelle);
  // Aucun code API interrogeable (ticket applicatif à deux composantes, ou
  // abstention) : on ne peut ni confirmer ni infirmer.
  if (code == null) return EligibilitePari.disponibiliteNonConfirmee;

  // ① EXISTENCE — le type figure-t-il dans l'offre publiée ?
  final existe =
      offre.contains(code) || offre.contains(code.toLowerCase());
  if (!existe) return EligibilitePari.ferme;

  // ① bis OUVERTURE EFFECTIVE À LA VENTE — QUESTION DISTINCTE, ET ELLE DOIT
  //      ÊTRE POSÉE AVANT DE DIRE « JOUABLE ».
  //
  //      ⚠️ ON NE CONCLUT QUE SUR UNE OBSERVATION ADMISSIBLE.
  //         `pariEnVente` rend `null` si aucune observation n'a eu lieu, ou si
  //         elle est TARDIVE (`observationAvantDepart != true`). Dans ce cas on
  //         ne peut RIEN affirmer sur l'ouverture : le pari EXISTE (donc la
  //         recommandation survit), mais l'écran doit dire que l'ouverture à la
  //         vente n'a pas été confirmée — et surtout, on n'invalide JAMAIS une
  //         recommandation historique avec une valeur relevée après le départ.
  final ouverture = course.pariEnVente(code);
  if (ouverture == false) {
    // Observation ADMISSIBLE et négative : le pari est EXPLICITEMENT fermé.
    // Il ne doit jamais être présenté comme jouable.
    return EligibilitePari.venteFermee;
  }
  if (ouverture == null) {
    // Le type EXISTE, mais l'ouverture n'est pas établie. On conserve la
    // recommandation en le DISANT, plutôt que de la supprimer sur une
    // information absente (ce qui serait une perte de service inventée) ou de
    // l'annoncer jouable (ce qui serait un mensonge).
    return EligibilitePari.ouvertureNonConfirmee;
  }

  return EligibilitePari.ouvert;
}

/// Ce verdict d'éligibilité laisse-t-il la recommandation SURVIVRE ?
///
/// `ouvert`, `ouvertureNonConfirmee` et `disponibiliteNonConfirmee` ⇒ oui ;
/// `ferme`, `venteFermee` et `aucunPariDisponible` ⇒ non.
///
/// ⚠️ LA DISTINCTION EST EXACTEMENT CELLE DEMANDÉE :
///    • `ferme`           → le TYPE n'est pas dans l'offre : rien à proposer ;
///    • `venteFermee`     → le type existe mais la vente est FERMÉE : proposer
///                          serait une promesse non tenue ;
///    • `ouvertureNonConfirmee` → le type existe, l'ouverture est inconnue :
///                          on propose en le disant.
bool eligibiliteConserveRecommandation(EligibilitePari e) =>
    e == EligibilitePari.ouvert ||
    e == EligibilitePari.ouvertureNonConfirmee ||
    e == EligibilitePari.disponibiliteNonConfirmee;

/// Libellé de repli quand un pari est écarté faute d'être ouvert.
///
/// ⚠️ IL N'Y A AUCUN REPLI AUTOMATIQUE. Cette fonction rend l'abstention, et
///    c'est volontaire : la consigne interdit toute table de substitution. La
///    poursuite de l'ordre de sélection existant est faite par la CASCADE
///    elle-même, candidat par candidat, chacun devant satisfaire ses propres
///    conditions IA *et* appartenir à l'offre (voir
///    [prochainTypePariEligible]).
const String kLibelleAucunPariEligible = 'À surveiller';

/// Message exact à afficher quand la disponibilité n'a PAS pu être confirmée.
///
/// Formulé pour ne jamais laisser croire que le pari est disponible : il dit
/// que la confirmation est impossible, et pourquoi rien n'est affirmé.
const String kMessageDisponibiliteNonConfirmee =
    'Disponibilité non confirmée : l\'offre de paris du PMU n\'a pas été '
    'publiée pour cette course. Le pari est proposé sous cette réserve.';

/// Message exact quand l'offre est publiée et vide.
const String kMessageAucunPariDisponible =
    'Aucun pari n\'est ouvert sur cette course : le PMU n\'a publié aucune '
    'offre.';

/// Message exact quand le TYPE de pari n'appartient pas à l'offre publiée.
///
/// ⚠️ Formulation volontairement différente de [kMessageVenteFermee] : ici le
///    PMU ne PROPOSE PAS ce type sur cette course, il n'y a donc rien à ouvrir.
const String kMessageTypePariFerme =
    'Le PMU ne propose ce type de pari sur cette course. Aucun pari du même '
    'type n\'est disponible.';

/// Message exact quand le type existe mais que la VENTE est explicitement
/// fermée sur une observation admissible.
///
/// ⚠️ Ne jamais dire « le PMU ne propose pas ce pari » : il le propose, mais
///    n'en ouvre pas la vente. La distinction est exigée par la consigne.
const String kMessageVenteFermee =
    'Le pari est explicitement fermé à la vente : le PMU le propose sur cette '
    'course, mais les jeux sont clos. Il ne peut pas être joué.';

/// Message exact quand le type existe mais que l'ouverture à la vente n'a pas
/// pu être établie (aucune observation, ou observation tardive donc
/// inadmissible).
///
/// ⚠️ Ne jamais présenter ce cas comme « fermé » : rien n'a été observé
///    d'exploitable. Ne jamais le présenter comme « ouvert » non plus.
const String kMessageOuvertureNonConfirmee =
    'Ouverture à la vente non confirmée : le PMU propose ce type de pari sur '
    'cette course, mais aucune observation faite avant le départ n\'établit '
    'que la vente était ouverte. Le pari est proposé sous cette réserve.';

/// Parcourt, dans l'ORDRE EXISTANT de la cascade, des candidats déjà calculés,
/// et rend le PREMIER qui satisfait à la fois ses propres conditions IA et
/// l'offre réelle.
///
/// [candidats] doit être la suite des recommandations que la cascade produit
/// déjà, dans son ordre. Chaque candidat porte son propre verdict de conditions
/// IA : un candidat dont les conditions ne sont pas satisfaites n'est pas dans
/// la liste. Cette fonction N'INVENTE AUCUN CANDIDAT.
///
/// Rend `null` si aucun candidat ne convient : l'appelant doit alors répondre
/// l'abstention. Aucune substitution n'est tentée.
///
/// PURE. Aucune écriture, aucun accès disque, aucune horloge.
ZtRecommandationCandidate? prochainTypePariEligible({
  required ZtCourse course,
  required List<ZtRecommandationCandidate> candidats,
}) {
  for (final c in candidats) {
    if (!c.conditionsIaSatisfaites) continue;
    final e = eligibilitePariConseille(course, c.typePari);
    if (eligibiliteConserveRecommandation(e)) {
      return ZtRecommandationCandidate(
        typePari: c.typePari,
        conseil: c.conseil,
        nbNumeros: c.nbNumeros,
        conditionsIaSatisfaites: true,
        eligibilite: e,
      );
    }
  }
  return null;
}

/// Un candidat de recommandation : ce que la cascade SAVAIT déjà décider, plus
/// son verdict d'éligibilité à l'offre.
///
/// Ce type ne recopie aucun score : il ne transporte qu'un libellé, un conseil
/// rédigé, un nombre de numéros, et deux booléens/enums de décision.
class ZtRecommandationCandidate {
  final String typePari;
  final String conseil;
  final int nbNumeros;

  /// `true` si la cascade a estimé que ses conditions IA étaient réunies pour
  /// ce type. Un candidat dont les conditions ne sont pas réunies n'aurait pas
  /// dû être construit : le champ existe pour rendre la vérification
  /// structurelle plutôt que de la supposer.
  final bool conditionsIaSatisfaites;

  /// Verdict d'éligibilité. `null` = pas encore confronté à l'offre.
  final EligibilitePari? eligibilite;

  const ZtRecommandationCandidate({
    required this.typePari,
    required this.conseil,
    required this.nbNumeros,
    required this.conditionsIaSatisfaites,
    this.eligibilite,
  });

  @override
  String toString() =>
      'ZtRecommandationCandidate($typePari, $eligibilite, '
      'ia=$conditionsIaSatisfaites)';
}
