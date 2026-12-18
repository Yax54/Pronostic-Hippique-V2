// ═══════════════════════════════════════════════════════════════════════════
//  §6 / §8.4 — SERVICE DE LA RECALIBRATION DYNAMIQUE
//              RACCORDEMENT OPÉRATIONNEL, ET RIEN D'AUTRE
//
//  ── LE DÉFAUT QUE CE FICHIER FERME ─────────────────────────────────────────
//
//  `recherche/recalibration_dynamique.dart` expose `recalibrer()` : un
//  calcul PUR, complet, conforme au §8.4 (effectif ≥ 2 000, découpage
//  chronologique par la rupture, ajustement sur la seule période antérieure,
//  évaluation indépendante sur la seule période postérieure, objet daté
//  porteur de l'empreinte des pondérations).
//
//  `recalibration_dynamique_store.dart` expose `MagasinCalibration` :
//  persistance, restauration, conservation du dernier état valide,
//  journalisation bornée.
//
//  **Les deux existaient et AUCUN D'EUX n'était appelé par la production.**
//  Mesuré : `grep -rn "recalibrer(" lib/` → 1 occurrence, sa propre
//  définition. `grep -rn "magasin:" lib/` → 0 site de production fournissant
//  un magasin, si bien que `servirTableDecisionnelle` rendait TOUJOURS
//  « aucun magasin : table livrée de Fable ». La calibration réestimée
//  n'aurait donc jamais pu être servie, même dûment calculée et persistée.
//
//  ── CE QUE CE FICHIER FAIT, ET CE QU'IL NE FAIT PAS ───────────────────────
//
//  IL FAIT, dans cet ordre, et l'appelant peut tout lire :
//    ① RESTAURE l'état persisté et PUBLIE ce qu'il a trouvé (absent /
//      restauré / illisible) — jamais un objet inventé ;
//    ② TENTE `recalibrer()` sur les courses fournies, avec les pondérations
//      EFFECTIVES de l'instant (empreinte) ;
//    ③ VÉRIFIE le déclencheur statistique déjà validé (`declencheurArme`) :
//      seule une réestimation qui FRANCHIT le seuil est persistée ;
//    ④ PERSISTE par `MagasinCalibration.enregistrer`, qui REFUSE un objet
//      incohérent avant écriture — le dernier état valide reste intact ;
//    ⑤ JOURNALISE la décision, acceptée ou refusée, avec son motif exact.
//
//  IL NE FAIT PAS :
//    · il ne décide RIEN : aucun seuil D4, aucune mise, aucun type de pari ;
//    · il ne touche NI les 19 poids, NI V6, NI le TOP3 Learning ;
//    · il ne réimplémente AUCUNE formule : `recalibrer()` est appelé tel quel ;
//    · il ne lit aucune horloge dans son corps de calcul (`maintenant` est
//      fourni par l'appelant) ;
//    · il n'écrit AUCUN paramètre de décision : le magasin ne sert que la
//      table de calibration du laboratoire D4.
//
//  ── CE QUE LE RACCORDEMENT CHANGE, ET CE QU'IL NE CHANGE PAS ──────────────
//
//  La servie de la table reste `servirTableDecisionnelle`, qui applique déjà :
//  objet périmé pour les pondérations courantes ⇒ table livrée ; objet
//  illisible ⇒ table livrée ; objet restauré et cohérent ⇒ objet réestimé.
//  Ce fichier ne fait qu'ALIMENTER cette chaîne en paramètre `magasin`, qui
//  était toujours `null` en production.
// ═══════════════════════════════════════════════════════════════════════════

import 'recalibration_dynamique_store.dart'
    show
        EtatRestaurationCalibration,
        MagasinCalibration,
        RestaurationCalibration;
import 'recherche/recalibration_dynamique.dart'
    show
        CourseCalibrable,
        ObjetCalibrationDate,
        ResultatRecalibration,
        kEffectifMinimalRecalibration,
        kOrigineCalibrationReestimee,
        objetCalibrationInitial,
        recalibrer;

/// Identifiant stable des décisions journalisées.
///
/// ⚠️ Chaînes littérales et NON des codes numériques : un journal relu doit
///    rester lisible sans le code qui l'a écrit.
const String kDecisionRecalibrationAcceptee = 'recalibration_acceptee';
const String kDecisionRecalibrationRefusee = 'recalibration_refusee';
const String kDecisionRecalibrationNonArmee = 'recalibration_non_armee';
const String kDecisionRecalibrationRestauree = 'calibration_restauree';
const String kDecisionRecalibrationIllisible = 'calibration_illisible';

/// ★ §6 — CE QUE LA PRODUCTION A RÉELLEMENT TROUVÉ ET FAIT.
///
/// Chaque champ DISTINGUE un état d'un autre : « pas de calibration
/// persistée » n'est pas « calibration illisible », qui n'est pas « calibration
/// refusée faute d'effectif ». Les fondre rendrait le diagnostic impossible.
class BilanRecalibration {
  const BilanRecalibration({
    required this.etatRestauration,
    required this.objetServi,
    required this.resultat,
    required this.persistee,
    required this.journalisee,
    required this.effectifDisponible,
  });

  /// Ce que le magasin a trouvé sur le disque au démarrage de l'opération.
  final EtatRestaurationCalibration etatRestauration;

  /// L'objet de calibration RÉELLEMENT servi après cette opération :
  /// l'objet réestimé s'il vient d'être accepté, sinon celui restauré,
  /// sinon `null` (les paramètres livrés de Fable restent alors seuls en
  /// vigueur).
  final ObjetCalibrationDate? objetServi;

  /// Le résultat brut de la tentative, ou `null` si aucune tentative n'a eu
  /// lieu (déclencheur non armé, effectif insuffisant levé avant l'appel).
  final ResultatRecalibration? resultat;

  /// Vrai si un objet réestimé a été persisté ET relu à l'identique.
  final bool persistee;

  /// Vrai si la décision a été écrite dans le journal borné.
  final bool journalisee;

  /// Nombre de courses admissibles présentées à `recalibrer()`.
  final int effectifDisponible;

  /// Vrai si les paramètres réestimés sont désormais ceux qui SERONT servis.
  ///
  /// ⚠️ C'est la seule chose que le mandat demande de démontrer : qu'une
  ///    calibration réestimée satisfaisant les conditions validées est
  ///    RÉELLEMENT utilisée par les consommateurs.
  bool get calibraisonReestimeeServie =>
      objetServi != null && objetServi!.origine == kOrigineCalibrationReestimee;

  /// Vrai si le plancher d'effectif du §8.4 est atteint par les données
  /// disponibles — indépendamment de tout autre motif de refus.
  bool get effectifSuffisant =>
      effectifDisponible >= kEffectifMinimalRecalibration;

  /// Libellé lisible, sans chiffre inventé.
  String get libelle {
    final String base = switch (etatRestauration) {
      EtatRestaurationCalibration.absent =>
        'aucune calibration persistée (installation neuve ou réinitialisée)',
      EtatRestaurationCalibration.restaure =>
        'calibration persistée restaurée (origine : '
            '${objetServi?.origine ?? "inconnue"})',
      EtatRestaurationCalibration.illisible =>
        'calibration persistée ILLISIBLE : paramètres livrés conservés',
    };
    if (resultat == null) {
      return '$base — aucune tentative de réestimation '
          '($effectifDisponible course(s) admissible(s))';
    }
    if (!resultat!.estReussie) {
      return '$base — réestimation REFUSÉE '
          '(${resultat!.motif?.name} : ${resultat!.detail})';
    }
    return '$base — réestimation ACCEPTÉE et '
        '${persistee ? "persistée" : "NON persistée"} '
        '(${resultat!.objet!.nbCoursesAjustement} ajustement / '
        '${resultat!.objet!.nbCoursesEvaluation} évaluation)';
  }
}

/// Construit l'objet de calibration INITIAL, avec l'empreinte des pondérations
/// EFFECTIVES.
///
/// ⚠️ Délégué à `objetCalibrationInitial` du module validé : aucune seconde
///    définition des paramètres de Fable n'est écrite ici.
ObjetCalibrationDate objetInitialPour(Map<String, double> ponderations) =>
    objetCalibrationInitial(ponderations: ponderations);

/// ★ §6 — L'OPÉRATION COMPLÈTE, EN UN SEUL POINT.
///
/// [courses] : les courses admissibles, DÉJÀ datées (la séparation
///             chronologique est faite par `recalibrer`, pas ici).
/// [ponderations] : les 19 pondérations EFFECTIVES de l'instant. Elles ne sont
///             ni modifiées ni réestimées : elles servent à l'EMPREINTE, qui
///             permettra de déclarer l'objet périmé si elles changent.
/// [maintenant] : fourni par l'appelant. Aucune horloge n'est lue ici, ce qui
///             rend deux exécutions comparables.
Future<BilanRecalibration> executerRecalibration({
  required List<CourseCalibrable> courses,
  required Map<String, double> ponderations,
  required MagasinCalibration magasin,
  DateTime? maintenant,
}) async {
  // ── ① RESTAURATION, ET PUBLICATION DE CE QUI A ÉTÉ TROUVÉ ────────────────
  final RestaurationCalibration restauration = magasin.restaurer();
  ObjetCalibrationDate? objetServi = restauration.objet;

  if (restauration.etat == EtatRestaurationCalibration.illisible) {
    // ⚠️ Le contenu illisible n'est ni servi ni effacé : il reste sur le
    //    disque pour un diagnostic ultérieur. On le DIT.
    await magasin.journaliser(
      decision: kDecisionRecalibrationIllisible,
      detail: restauration.motif ?? 'motif non fourni',
      origine: restauration.etat.name,
    );
  } else if (restauration.etat == EtatRestaurationCalibration.restaure &&
      objetServi != null) {
    await magasin.journaliser(
      decision: kDecisionRecalibrationRestauree,
      detail: 'origine ${objetServi.origine}, '
          '${objetServi.nbCoursesAjustement} ajustement / '
          '${objetServi.nbCoursesEvaluation} évaluation',
      origine: objetServi.origine,
      dateMesureObjet: objetServi.dateMesure,
    );
  }

  // ── ② TENTATIVE DE RÉESTIMATION ──────────────────────────────────────────
  //
  //   ⚠️ `recalibrer` applique LUI-MÊME le plancher de 2 000 courses et rend
  //      un refus motivé. On ne duplique pas ce contrôle : le dupliquer
  //      rendrait possible une divergence entre deux planchers.
  final ResultatRecalibration resultat = recalibrer(
    courses: courses,
    ponderations: ponderations,
    maintenant: maintenant,
  );

  final int effectif = courses.length;

  if (!resultat.estReussie) {
    await magasin.journaliser(
      decision: kDecisionRecalibrationRefusee,
      detail: '${resultat.motif?.name} : ${resultat.detail} '
          '($effectif course(s) présentée(s), '
          'plancher $kEffectifMinimalRecalibration)',
      origine: resultat.motif?.name,
    );
    return BilanRecalibration(
      etatRestauration: restauration.etat,
      objetServi: objetServi,
      resultat: resultat,
      persistee: false,
      journalisee: true,
      effectifDisponible: effectif,
    );
  }

  final ObjetCalibrationDate objet = resultat.objet!;

  // ── ③ LE DÉCLENCHEUR STATISTIQUE EST CELUI DU MODULE VALIDÉ ─────────────
  //
  //   `declencheurArme` se calcule sur l'écart AVANT/APRÈS mesuré sur la
  //   période d'évaluation indépendante. Une réestimation qui ne franchit pas
  //   son seuil n'est PAS persistée : on ne remplace pas une calibration
  //   servie par une réestimation qui ne prouve rien de mieux.
  if (!objet.declencheurArme) {
    await magasin.journaliser(
      decision: kDecisionRecalibrationNonArmee,
      detail: 'réestimation calculée mais déclencheur NON ARMÉ : '
          'écart après = ${objet.ecartApres?.ecart.toStringAsFixed(4) ?? "n/a"}',
      origine: objet.origine,
      dateMesureObjet: objet.dateMesure,
    );
    return BilanRecalibration(
      etatRestauration: restauration.etat,
      objetServi: objetServi,
      resultat: resultat,
      persistee: false,
      journalisee: true,
      effectifDisponible: effectif,
    );
  }

  // ── ④ PERSISTANCE — REFUSÉE SI INCOHÉRENT, DERNIER ÉTAT VALIDE CONSERVÉ ─
  final bool ok = await magasin.enregistrer(objet);
  if (ok) {
    // ── ⑤ L'OBJET RÉELLEMENT SERVI DEVIENT CELUI QUI VIENT D'ÊTRE PERSISTÉ.
    //    Ce n'est pas une convention : il a été RELU à l'identique par
    //    `enregistrer`, qui compare date de mesure, empreinte et β.
    objetServi = magasin.lire() ?? objet;
  }

  await magasin.journaliser(
    decision: kDecisionRecalibrationAcceptee,
    detail: 'β ${objet.parametres.beta.toStringAsFixed(6)}, '
        'γ ${objet.parametres.gamma.toStringAsFixed(4)}, '
        'déclencheur ARMÉ, écriture ${ok ? "acceptée" : "REFUSÉE"}',
    origine: objet.origine,
    dateMesureObjet: objet.dateMesure,
  );

  return BilanRecalibration(
    etatRestauration: restauration.etat,
    objetServi: objetServi,
    resultat: resultat,
    persistee: ok,
    journalisee: true,
    effectifDisponible: effectif,
  );
}
