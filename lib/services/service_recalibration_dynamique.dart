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
import 'laboratoire/lecture_cohorte_probabilites.dart'
    show
        LectureObservationsConservees,
        ObservationCourseConservee;
import 'recherche/calibration_probabilites.dart'
    show kS82BetaFige, probabilitesVictoireEchelle;
import 'recherche/empreinte_corpus_recalibration.dart'
    show
        DescripteurCourseEmpreinte,
        PaireEmpreinte,
        empreinteCorpusCanonique;
import 'recherche/probabilites_pari_ia.dart'
    show ProbabilitesPariIa, probabilitesPourPari, placesPayeesReglementaires;
import 'recherche/recalibration_dynamique.dart'
    show
        CourseCalibrable,
        MotifRefusRecalibration,
        comparerDistributionsDatees,
        ObjetCalibrationDate,
        PaireCalibration,
        ResultatRecalibration,
        kEffectifMinimalRecalibration,
        kOrigineCalibrationReestimee,
        objetCalibrationInitial,
        recalibrer;
import 'recherche/score_brut_v6.dart'
    show poidsV6Projetes, scoresBrutsV6DepuisNotes;
import 'resultat_officiel_repository.dart' show IdentiteCoursePmu;
import 'statistiques_comparatives.dart'
    show
        ConcordanceL0L1,
        LectureArriveeOfficielle,
        StatistiquesComparatives;

/// Identifiant stable des décisions journalisées.
///
/// ⚠️ Chaînes littérales et NON des codes numériques : un journal relu doit
///    rester lisible sans le code qui l'a écrit.
const String kDecisionEchecEcritureCalibration = 'recalibration_echec_ecriture';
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
    this.empreinteCorpus,
  });

  /// ★★ G.69 — ANOMALIE 6 (A6-2) : L'IDENTITÉ DES DONNÉES QUI ONT SERVI.
  ///
  /// ⚠️ C'est l'empreinte de la LISTE EXACTE passée à `executerRecalibration`,
  ///    calculée sur cette liste et sur elle seule. Elle n'est pas relue
  ///    ailleurs, ni avant, ni après : elle accompagne le résultat depuis
  ///    l'instant où les données ont été construites.
  ///
  /// ⚠️ `null` signifie « non renseignée » (bilan construit par un appelant
  ///    qui n'a pas calculé d'empreinte). Cela ne signifie JAMAIS « corpus
  ///    inchangé » : le gestionnaire de déclenchement refuse d'enregistrer une
  ///    empreinte nulle.
  final String? empreinteCorpus;

  /// Le même bilan, porteur de l'empreinte des données réellement utilisées.
  ///
  /// ⚠️ Rend un NOUVEAU bilan : le bilan rendu par `executerRecalibration`
  ///    reste tel quel pour ses appelants existants, qui n'ont pas à connaître
  ///    cette information pour fonctionner.
  BilanRecalibration avecEmpreinteCorpus(String empreinte) => BilanRecalibration(
        etatRestauration: etatRestauration,
        objetServi: objetServi,
        resultat: resultat,
        persistee: persistee,
        journalisee: journalisee,
        effectifDisponible: effectifDisponible,
        empreinteCorpus: empreinte,
      );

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

  /// Un candidat armé qui échoue au stockage ne constitue ni une
  /// abstention statistique ni un corpus identique.
  bool get echecEcriture =>
      !persistee && (resultat?.objet?.declencheurArme ?? false);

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
  bool verifierPoidsActifs = false,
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
  final double? betaActif = objetServi != null &&
      objetServi.estReestimee && objetServi.plattSurBetaPublie &&
      objetServi.parametres.betaDecisionnelValide &&
      !objetServi.estPerimeePour(ponderations)
      ? objetServi.parametres.beta : null;
  final ResultatRecalibration resultat = recalibrer(
    courses: courses,
    ponderations: ponderations,
    maintenant: maintenant,
    // ★★ G.66 — ANOMALIE 3 : le recalcul typé fourni par CE module, qui possède
    //   `probabilitesPourPari`. `recalibration_dynamique.dart` ne l'importe
    //   pas (R-13.1) : il reçoit une fonction pure, sans `dynamic`.
    recalculateurPaires: _recalculerLesSeptPaires,
    betaReference: betaActif,
  );

  final int effectif = courses.length;

  if (!resultat.estReussie) {
    // ★★ G.69 — ANOMALIE 6 : ON REND CE QUE LA JOURNALISATION A RÉELLEMENT FAIT.
    //
    //  ⚠️ `journalisee: true` ÉTAIT UNE AFFIRMATION NON VÉRIFIÉE. Depuis que le
    //     magasin porte une barrière de génération (G.69/A6-5), une
    //     journalisation peut être REFUSÉE. Continuer à rendre `true`
    //     reviendrait à confirmer par le bilan une écriture qui n'a pas eu
    //     lieu — exactement ce que le mandat interdit.
    final bool journalise = await magasin.journaliser(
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
      journalisee: journalise,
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
    final bool journalise = await magasin.journaliser(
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
      journalisee: journalise,
      effectifDisponible: effectif,
    );
  }

  // ── ④ PERSISTANCE — REFUSÉE SI INCOHÉRENT, DERNIER ÉTAT VALIDE CONSERVÉ ─
  // Un déclenchement justifie l'examen du candidat, jamais son adoption
  // automatique. Comparaison appariée sur les seules journées indépendantes.
  final rupture = objet.dateRupture;
  final comparaison = rupture == null ? null : comparerDistributionsDatees(
    courses: courses, rupture: rupture,
    betaServi: betaActif ?? kS82BetaFige,
    betaCandidat: objet.parametres.beta,
    effectifAttendu: objet.nbCoursesEvaluation,
  );
  final ancien = objet.ecartApres;
  final suivant = objet.ecartApresCandidat;
  final trace = comparaison == null
      ? 'comparaison indépendante impossible'
      : 'gain log=${comparaison.gainLog} ET jour=${comparaison.erreurParJour} '
        'jours=${comparaison.jours} courses=${comparaison.courses}';
  if (comparaison == null || !comparaison.favorable ||
      ancien == null || suivant == null ||
      !ancien.ecart.isFinite || !suivant.ecart.isFinite ||
      suivant.ecart.abs() > ancien.ecart.abs()) {
    final motif = 'Modèle en place conservé. $trace. '
        'Écart premier ${ancien?.ecart} → ${suivant?.ecart}';
    final journal = await magasin.journaliser(
      decision: kDecisionRecalibrationRefusee,
      detail: motif, origine: MotifRefusRecalibration.ameliorationNonDemontree.name,
    );
    return BilanRecalibration(
      etatRestauration: restauration.etat, objetServi: objetServi,
      resultat: ResultatRecalibration.refusee(
        MotifRefusRecalibration.ameliorationNonDemontree, motif),
      persistee: false, journalisee: journal, effectifDisponible: effectif,
    );
  }
  if (verifierPoidsActifs && objet.estPerimeePour(poidsV6Projetes(null))) {
    throw StateError('Pondérations modifiées pendant la validation');
  }
  final bool ok = await magasin.enregistrer(objet);
  if (ok) {
    // ── ⑤ L'OBJET RÉELLEMENT SERVI DEVIENT CELUI QUI VIENT D'ÊTRE PERSISTÉ.
    //    Ce n'est pas une convention : il a été RELU à l'identique par
    //    `enregistrer`, qui compare date de mesure, empreinte et β.
    objetServi = magasin.lire() ?? objet;
  }

  // ★★ G.69 — ANOMALIE 6 : LA JOURNALISATION NE CONFIRME QUE CE QUI A EU LIEU.
  //
  //  ⚠️ Le libellé « écriture acceptée » est écrit APRÈS l'écriture, et il dit
  //     ce que `enregistrer` a RÉELLEMENT rendu. Et la journalisation rend son
  //     propre verdict : depuis G.69/A6-5, le magasin peut la refuser (barrière
  //     de génération), et `journalisee` doit alors valoir `false`.
  final bool journalise = await magasin.journaliser(
    decision: ok ? kDecisionRecalibrationAcceptee : kDecisionEchecEcritureCalibration,
    detail: '$trace. β ${objet.parametres.beta.toStringAsFixed(6)}, '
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
    journalisee: journalise,
    effectifDisponible: effectif,
  );
}

// ═══════════════════════════════════════════════════════════════════════════
//  ★★ ARBITRAGE DU 18/12/2026 — LE CORPUS DE RECALIBRATION
//
//  ── LES TROIS CONVENTIONS D3, TRANSCRITES DU SCRIPT g45 ──────────────────
//
//  Le script `g45_platt_enumeration_exacte.py` (validé par Fable) définit
//  TROIS événements par un couple (k, m) :
//
//      T3  (tierce_critere)      k=3, m=2   ≥ 2 des 3 premiers IA dans les 3 premiers
//      T3x (trio_reel)           k=3, m=3   les 3 premiers IA dans les 3 premiers
//      Q4  (quarte_plus_critere) k=4, m=3   ≥ 3 des 4 premiers IA dans les 4 premiers
//
//  La règle OBSERVÉE (fonction `observes()` de g45) est :
//      trier les partants par score DÉCROISSANT (départage stable),
//      prendre les k premiers,
//      compter combien occupent les places officielles 1..k,
//      y = (nb >= m).
//
//  C'est cette règle, et elle seule, qui est transcrite ci-dessous. Aucune
//  autre n'est écrite : les quatre autres événements (SG, SP/GP, CG, CP) se
//  déduisent directement de l'arrivée, sans critère partiel.
// ═══════════════════════════════════════════════════════════════════════════

// ═══════════════════════════════════════════════════════════════════════════
//  1. L'ARRIVÉE OFFICIELLE → LES PLACES, EX AEQUO COMPRIS
// ═══════════════════════════════════════════════════════════════════════════

/// Décode la colonne texte `arrivee_groupes` en GROUPES de numéros.
///
/// Format réel de la colonne : `"3,7,1"` (un groupe par défaut), et `-` entre
/// groupes pour les ex aequo (`"5,7-1-3"` = 5 et 7 ex aequo premiers).
///
/// ⚠️ Rend une liste VIDE si la chaîne est absente ou ne porte aucun numéro :
///    on ne fabrique aucune arrivée. Les jetons non numériques sont IGNORÉS.
List<List<String>> groupesArriveeDepuisTexte(String? texte) {
  if (texte == null) return const <List<String>>[];
  final String s = texte.trim();
  if (s.isEmpty) return const <List<String>>[];
  final List<List<String>> groupes = <List<String>>[];
  for (final String bloc in s.split('-')) {
    final List<String> groupe = <String>[];
    for (final String jeton in bloc.split(',')) {
      final String t = jeton.trim();
      if (t.isEmpty) continue;
      final int? n = int.tryParse(t);
      if (n == null || n <= 0) continue;
      groupe.add(t);
    }
    if (groupe.isNotEmpty) groupes.add(groupe);
  }
  return groupes;
}

/// Les places officielles par numéro, EX AEQUO TRANCHÉS PAR LA RÈGLE DU CORPUS.
///
/// `[MESURÉ]` — la règle est celle de `06_jeu_analyse.py:15-18` :
///
///     pour i, groupe dans enumerate(ordreArrivee) :
///         pos = 1 + somme(taille des groupes PRÉCÉDENTS)
///         pour chaque numéro du groupe : place[numéro] = pos
///
/// Deux chevaux ex aequo portent donc la MÊME place (le rang du groupe), et le
/// groupe suivant commence après la totalité du groupe précédent. Ce n'est PAS
/// un rang dense : `"5,7-1"` donne 5 → 1, 7 → 1, 1 → 3.
Map<String, int> placesOfficielles(List<List<String>> groupes) {
  final Map<String, int> places = <String, int>{};
  int pos = 1;
  for (final List<String> groupe in groupes) {
    for (final String numero in groupe) {
      places.putIfAbsent(numero, () => pos);
    }
    pos += groupe.length;
  }
  return places;
}

// ═══════════════════════════════════════════════════════════════════════════
//  2. `observes()` — TRANSCRIPTION DE LA RÈGLE g45
// ═══════════════════════════════════════════════════════════════════════════

/// L'issue OBSERVÉE d'un événement à critère partiel, pour UNE course.
///
/// Transcription EXACTE de `observes()` de g45 :
///
///     o    = argsort(-score)          // classement par score décroissant
///     sel  = o[:k]                    // les k premiers
///     nb   = |{ numéro de sel : place ∈ [1, k] }|
///     y    = (nb >= m)
///
/// ⚠️ Le tri est STABLE et le départage est DÉTERMINISTE : à scores égaux, on
///    retient la plus petite clé numérique (comme `CourseCalibrable.
///    observationPremier`). Un départage arbitraire rendrait la mesure
///    dépendante de l'ordre d'itération d'une `Map`.
///
/// Rend `null` — c'est-à-dire « indéterminé », JAMAIS « échec » — quand :
///   · l'effectif est inférieur à `k` (le pari n'existe pas, g45 : `n < k`);
///   · un des k premiers n'a pas de place officielle (arrivée incomplète).
int? issueObserveeCriterePartiel({
  required Map<String, double> scores,
  required Map<String, int> places,
  required int k,
  required int m,
}) {
  if (scores.length < k || k <= 0 || m <= 0 || m > k) return null;
  final List<String> cles = scores.keys.toList()
    ..sort((String a, String b) {
      final int c = (scores[b]!).compareTo(scores[a]!);
      if (c != 0) return c;
      // Départage déterministe : plus petite clé numérique d'abord.
      final int na = int.tryParse(a) ?? -1;
      final int nb = int.tryParse(b) ?? -1;
      return na.compareTo(nb);
    });
  final List<String> sel = cles.take(k).toList(growable: false);
  int nb = 0;
  for (final String numero in sel) {
    final int? p = places[numero];
    // ⚠️ Une place inconnue n'est NI comptée NI ignorée en silence : l'issue
    //    n'est pas déterminable, on rend `null` (indéterminé).
    if (p == null) return null;
    if (p >= 1 && p <= k) nb++;
  }
  return nb >= m ? 1 : 0;
}

/// Les k premiers par score décroissant — la SÉLECTION IA de la course.
///
/// Même départage déterministe que [issueObserveeCriterePartiel].
List<String> selectionIaParScore(Map<String, double> scores, int k) {
  if (scores.isEmpty || k <= 0) return const <String>[];
  final List<String> cles = scores.keys.toList()
    ..sort((String a, String b) {
      final int c = (scores[b]!).compareTo(scores[a]!);
      if (c != 0) return c;
      final int na = int.tryParse(a) ?? -1;
      final int nb = int.tryParse(b) ?? -1;
      return na.compareTo(nb);
    });
  return cles.take(k).toList(growable: false);
}

// ═══════════════════════════════════════════════════════════════════════════
//  3. LE CONSTRUCTEUR DE CORPUS — DES OBSERVATIONS AUX `CourseCalibrable`
// ═══════════════════════════════════════════════════════════════════════════

/// Pourquoi une observation conservée n'a PAS produit de `CourseCalibrable`.
///
/// ⚠️ Un motif est PUBLIÉ, jamais déduit du silence. « Pas d'arrivée » et
///    « identité non rapprochable » sont deux faits distincts.
enum MotifExclusionCorpus {
  /// Aucune arrivée officielle : ni la colonne, ni L0, ni L1.
  arriveeIndisponible,

  /// L'arrivée officielle désigne un partant qui n'est pas dans les notes.
  arriveeHorsChamp,

  /// L'arrivée s'appuie sur une identité PMU non rapprochable (introuvable,
  /// ambiguë ou contradictoire) ET la colonne `arrivee_groupes` est vide.
  identiteNonRapprochee,

  /// Aucun score n'a pu être produit (notes inexploitables).
  scoresIndisponibles,

  /// Moins de deux partants : `CourseCalibrable.estExploitable` serait faux.
  effectifInsuffisant,

  /// ★★ G.67 — ANOMALIE 4. L'effectif RÉGLEMENTAIRE de la course est
  /// indéterminé : moins de 8 chevaux analysés ET inscrits inconnus, donc
  /// aucune place payée ne peut être établie (ARB-57.7). La course est
  /// ÉCARTÉE plutôt que d'estimer `simple_place_gp` sur un « 2 places » qui
  /// n'est qu'une borne inférieure non démontrée.
  ///
  /// ⚠️ On n'écarte QUE si la course entre réellement dans un événement qui
  ///    dépend des places : une course sans `simple_place_gp` publiable ne
  ///    perd pas les six autres événements.
  effectifReglementaireIndetermine,
}

/// Le corpus construit, avec ses exclusions comptées par motif.
class CorpusRecalibration {
  // Les poids ayant réellement produit les scores, avant toute lecture asynchrone.
  final Map<String, double> ponderationsUtilisees;

  const CorpusRecalibration({
    this.ponderationsUtilisees = const <String, double>{},
    required this.courses,
    required this.exclusions,
    required this.parL0,
    required this.parL1,
    required this.parColonne,
    required this.concordances,
  });

  final List<CourseCalibrable> courses;
  final Map<MotifExclusionCorpus, int> exclusions;

  /// Nombre de courses dont l'arrivée vient de la colonne, de L0, ou de L1.
  final int parColonne;
  final int parL0;
  final int parL1;

  /// Concordance L0/L1 observée (publiée telle quelle, jamais arbitrée ici).
  final Map<ConcordanceL0L1, int> concordances;
}

/// Construit les `CourseCalibrable` à partir des observations conservées.
///
/// ── LA CHAÎNE, ET ELLE SEULE ────────────────────────────────────────────────
///
///   ① le lecteur HISTORIQUE rend les notes conservées à T₀ (aucune
///      recomposition rétrospective : ce sont les notes réellement écrites) ;
///   ② `poidsV6Projetes` + `scoresBrutsV6DepuisNotes` produisent le score
///      décisionnel canonique `sᵢ = Σⱼ wⱼ·noteᵢⱼ` (Σw = 1) — la fonction
///      validée au commit 4220897, jamais une formule concurrente ;
///   ③ `probabilitesVictoireEchelle(β = kS82BetaFige)` produit les probabilités
///      de victoire — la MÊME grandeur que celle servie à la décision ;
///   ④ l'arrivée officielle vient de la colonne conservée si elle est
///      renseignée, sinon du rapprochement officiel (`lireArriveeOfficielle`,
///      L0 puis L1), jamais d'une troisième source ;
///   ⑤ `probabilitesPourPari` produit le `H` de chaque événement calibré ;
///   ⑥ `issueObserveeCriterePartiel` (transcription g45) produit le `y`.
///
/// ⚠️ Aucune donnée manquante n'est fabriquée pour atteindre un effectif : la
///    course est EXCLUE avec son motif. Le plancher de 2 000 appartient à
///    `recalibrer()`, pas ici.
Future<CorpusRecalibration> construireCorpusRecalibration({
  required LectureObservationsConservees lecture,
  required StatistiquesComparatives statistiques,
  List<double>? theta,
}) async {
  final Map<String, double> poids = poidsV6Projetes(theta);

  final List<CourseCalibrable> courses = <CourseCalibrable>[];
  final Map<MotifExclusionCorpus, int> exclusions = <MotifExclusionCorpus, int>{};
  void exclure(MotifExclusionCorpus m) =>
      exclusions[m] = (exclusions[m] ?? 0) + 1;
  int parColonne = 0, parL0 = 0, parL1 = 0;
  final Map<ConcordanceL0L1, int> concordances = <ConcordanceL0L1, int>{};

  for (final ObservationCourseConservee o in lecture.observations) {
    // ── ① LES SCORES, par la chaîne canonique ──────────────────────────────
    final Map<String, double> scores =
        scoresBrutsV6DepuisNotes(notes: o.notes, poidsProjetes: o.poidsScelles ?? poids);
    if (scores.length < 2 || scores.length != o.notes.length) {
      exclure(MotifExclusionCorpus.scoresIndisponibles);
      continue;
    }

    // ── ② L'ARRIVÉE OFFICIELLE ────────────────────────────────────────────
    List<List<String>> groupes =
        groupesArriveeDepuisTexte(o.arriveeGroupesTexte);
    bool depuisColonne = groupes.isNotEmpty;
    String? source;

    if (!depuisColonne) {
      //   Le rapprochement officiel : identité PMU puis L0/L1.
      final IdentiteCoursePmu? identite =
          await statistiques.identitePmuPour(o.cleIdentite);
      if (identite == null) {
        exclure(MotifExclusionCorpus.identiteNonRapprochee);
        continue;
      }
      final LectureArriveeOfficielle le =
          StatistiquesComparatives.lireArriveeOfficielle(identite);
      concordances[le.concordance] =
          (concordances[le.concordance] ?? 0) + 1;
      final List<List<int>>? arrivee = le.arrivee;
      if (arrivee == null || arrivee.isEmpty) {
        exclure(MotifExclusionCorpus.arriveeIndisponible);
        continue;
      }
      groupes = <List<String>>[
        for (final List<int> g in arrivee)
          <String>[for (final int n in g) '$n'],
      ];
      source = le.source;
      if (source == 'L0') {
        parL0++;
      } else if (source == 'L1') {
        parL1++;
      }
    } else {
      parColonne++;
    }

    // ── ③ LES PLACES, ex aequo tranchés par la règle du corpus ────────────
    final Map<String, int> places = placesOfficielles(groupes);
    if (places.isEmpty) {
      exclure(MotifExclusionCorpus.arriveeIndisponible);
      continue;
    }
    //   L'arrivée doit désigner des partants CONNUS : sinon la course n'est
    //   pas exploitable et on le dit.
    final bool arriveeDansChamp =
        places.keys.any((String n) => scores.containsKey(n));
    if (!arriveeDansChamp) {
      exclure(MotifExclusionCorpus.arriveeHorsChamp);
      continue;
    }

    // ── ④ LES PROBABILITÉS DE VICTOIRE, à β = 0,0871 ──────────────────────
    final Map<String, double> probs = probabilitesVictoireEchelle(
      scores,
      beta: kS82BetaFige,
    );
    if (probs.length < 2) {
      exclure(MotifExclusionCorpus.scoresIndisponibles);
      continue;
    }

    //   Le gagnant : la place 1 officielle. ⚠️ En cas d'ex aequo au premier
    //   rang, `CourseCalibrable` n'accepte qu'UN gagnant : la course est
    //   écartée plutôt que de trancher arbitrairement.
    final List<String> premiers = <String>[
      for (final MapEntry<String, int> e in places.entries)
        if (e.value == 1) e.key,
    ];
    if (premiers.length != 1 || !probs.containsKey(premiers.first)) {
      exclure(MotifExclusionCorpus.arriveeHorsChamp);
      continue;
    }
    final String gagnant = premiers.first;

    // ★★ G.67 — ANOMALIE 4 : LA SOURCE CANONIQUE DE L'EFFECTIF RÉGLEMENTAIRE.
    //
    //   ⚠️ AVANT : `o.nombrePartants > 0 ? o.nombrePartants : scores.length`.
    //      Le repli sur `scores.length` était FAUX : `scores.length` est le
    //      nombre de chevaux ANALYSÉS, pas l'effectif réglementaire. Une
    //      course à 8 inscrits dont 1 non-partant n'a que 7 chevaux analysés
    //      et pourtant 3 places restent payées (ARB-57).
    //
    //   ⚠️ `o.nombrePartants` n'est pas davantage l'effectif réglementaire :
    //      la lecture de cohorte le remplit avec le nombre de chevaux
    //      conservés (`np is int ? np : notes.length`). C'est une BORNE
    //      INFÉRIEURE des inscrits — d'où son passage en `nbPartantsAnalyses`.
    //
    //   Aucune résolution d'identité PMU n'est tentée ici : elle exécuterait
    //   du SQL et lèverait sur un dépôt non ouvert (contre-épreuves g65).
    //   On applique donc la marche ARB-57 canonique telle quelle.
    final int nbPartantsAnalyses = o.nombrePartants > 0 ? o.nombrePartants : scores.length;
    final int? placesReglementaires = placesPayeesReglementaires(
      nbInscrits: null,
      nbPartantsAnalyses: nbPartantsAnalyses,
    );

    //   La paire `simple_place_gp` dépend des places payées. Quand elles sont
    //   indéterminées, on n'invente pas « 2 places » : la paire est OMISE,
    //   comme l'est toute paire à `y` indéterminé. Les six autres événements
    //   ne dépendent pas des places et restent publiés.
    final Map<String, PaireCalibration> paires = _pairesDesSeptEvenements(
      probs: probs,
      scores: scores,
      places: places,
      nbPartants: nbPartantsAnalyses,
      placesReglementaires: placesReglementaires,
    );

    courses.add(CourseCalibrable(
      date: o.jourCourse ?? o.date,
      probabilites: probs,
      scoresBruts: scores,
      gagnant: gagnant,
      // ★ G.66 — l'effectif RÉGLEMENTAIRE voyage avec la course : c'est lui qui
      //   commande les places payées et les combinatoires, donc les `H`
      //   recalculées à la température retenue (§5 de la consigne).
      //   ★ G.67 — il est désormais la BORNE INFÉRIEURE mesurée, jamais le
      //   repli `scores.length` déguisé en effectif.
      nbPartants: nbPartantsAnalyses,
      paires: paires,
      // ★★ G.70 — ANOMALIE 7 (D7-A) : LES COTES AUTHENTIQUES DE T₀.
      //
      //   Le chaînon qui manquait à `ajusterGammaPmu()` : sans cotes dans le
      //   corpus, γ n'était jamais réestimé (il restait la valeur livrée
      //   1,018) alors que l'arbitrage D2 le prescrit « ré-estimée avec β ».
      //
      //   ⚠️ `o.cotesT0` porte les multiplicateurs BRUTS du Simple Gagnant
      //      capturés à T₀ et jugés EXPLOITABLES par le décodeur existant.
      //      Il est transmis TEL QUEL : aucune cote n'est ajoutée, complétée
      //      ni remplacée. Une course sans cote est simplement ÉCARTÉE de
      //      l'estimation de γ par `recalibrer()`.
      cotes: o.cotesT0,
    ));
  }

  return CorpusRecalibration(
    ponderationsUtilisees: Map<String, double>.unmodifiable(poids),
    courses: courses,
    exclusions: exclusions,
    parL0: parL0,
    parL1: parL1,
    parColonne: parColonne,
    concordances: concordances,
  );
}

// ═══════════════════════════════════════════════════════════════════════════
//  4. LES SEPT PAIRES (H, y) — H par `probabilitesPourPari`, y par l'arrivée
// ═══════════════════════════════════════════════════════════════════════════

/// ★ ANOMALIE 2 — la grandeur que `H` lit dans `probabilitesPourPari`.
///
/// `probabilitesPourPari` rend DEUX probabilités distinctes pour un même type
/// de pari. Elles ne décrivent pas le même événement :
///
///   · [pronostic] — `probabiliteReussitePronostic`, la convention de
///     l'APPLICATION. Pour un Tiercé : N4(3,2), « au moins 2 des 3 premiers
///     sont parmi les 3 joués » ;
///   · [pari] — `probabiliteReussitePari`, la règle de la CATÉGORIE jouée.
///     Pour un Tiercé sans ordre : N2 (`probabiliteDesordre`), « les 3 joués
///     occupent les 3 premières places, ordre indifférent ».
///
/// ⚠️ Les confondre apparie un `H` et un `y` qui ne mesurent pas le même
///    événement. Le choix est donc EXPLICITE, événement par événement.
enum GrandeurH {
  /// Convention de l'application — `probabiliteReussitePronostic`.
  pronostic,

  /// Règle de la catégorie jouée — `probabiliteReussitePari`.
  pari,
}

/// Les sept événements calibrés, avec leur `H` et leur `y` RÉELLEMENT OBSERVÉ.
///
/// ── LE `H` ────────────────────────────────────────────────────────────────
/// `[MESURÉ]` Il vient de `probabilitesPourPari`, le module du §9 validé :
/// la convention de réussite et N1/N2/N4 sont écrits là, une seule fois.
/// On ne les réécrit pas.
///
/// ★★ ANOMALIE 2 (§4) — DEUX GRANDEURS DISTINCTES, DEUX ÉVÉNEMENTS DISTINCTS.
///
///   ── LE DÉFAUT MESURÉ ────────────────────────────────────────────────────
///   `hDe` lisait `probabiliteReussitePronostic` POUR TOUS LES ÉVÉNEMENTS.
///   Or, pour `typePari: 'Tiercé'`, `probabilitesPourPari` en produit DEUX :
///
///     · `probabiliteReussitePronostic` = `probabilitePartielle(3, 2)`
///       → « au moins 2 des 3 premiers sont parmi les 3 joués »  (N4, k=3,m=2)
///     · `probabiliteReussitePari`       = `probabiliteDesordre`
///       → « les 3 joués occupent les 3 premières places, ordre indifférent »
///         (N2, k=3,m=3)
///
///   Le `y` de `trio_reel` est `issueObserveeCriterePartiel(k: 3, m: 3)` —
///   donc l'événement N2, pas N4(3,2). La paire `(H, y)` de `trio_reel`
///   appariait donc `H = P(au moins 2 des 3)` à `y = (les 3 dans les 3)` :
///   `H` décrivait un événement BEAUCOUP plus large que celui que `y` mesure.
///
///   ── LE CAS DE RÉFÉRENCE, À HUIT CHEVAUX ÉQUIPROBABLES ───────────────────
///   `P(au moins 2 des 3 nommés parmi les 3 premiers)` = 16/56 = 28,5714286 %
///   `P(les 3 nommés dans les 3 premiers, ordre indifférent)` = 1/56
///       = 1,7857143 %
///   Rapport = 16. Une paire ainsi appariée est un ajustement de Platt sur une
///   probabilité qui n'est pas celle de l'événement observé.
///
///   ── CE QUI CHANGE ────────────────────────────────────────────────────────
///   `hDe` reçoit désormais le NOM de la grandeur à lire (`ProbabilitePourH`).
///   `trio_reel` lit `probabiliteReussitePari`. `tierce_critere` continue de
///   lire `probabiliteReussitePronostic` — c'est bien N4(3,2), et son `y` est
///   `issueObserveeCriterePartiel(k: 3, m: 2)`. Aucune formule combinatoire
///   n'est écrite ici : `probabiliteDesordre` et `probabilitePartielle` restent
///   les seules écrites, dans le module du §9.
///
///     simple_gagnant      Simple Gagnant, {1er IA}      → N1    `pronostic`
///     simple_place_gp     Simple Placé,   {1er IA}      → N4(places, 1) `pronostic`
///     couple_gagnant      Couplé Gagnant, {1er,2e IA}   → N2    `pronostic`
///     couple_place        Couplé Placé,   {1er,2e IA}   → N4(3, 2) `pronostic`
///     tierce_critere      Tiercé,         {3 premiers}  → N4(3, 2) k=3,m=2 `pronostic`
///     trio_reel           Tiercé,         {3 premiers}  → N2      k=3,m=3 `pari` ★
///     quarte_plus_critere Quarté+,        {4 premiers}  → N4(4, 3) k=4,m=3 `pronostic`
///
/// ── LE `y` ────────────────────────────────────────────────────────────────
/// `y` est l'issue OBSERVÉE sur l'ARRIVÉE OFFICIELLE, par la règle de
/// `observes()` (transcrite ci-dessus). Pour les trois événements à critère
/// partiel, c'est `issueObserveeCriterePartiel`. Pour les quatre autres,
/// l'issue se lit directement dans les places officielles.
///
/// ⚠️ Un événement dont le `y` est INDÉTERMINÉ n'est pas publié : la paire est
///    OMISE (donc l'événement n'entre pas dans l'estimation Platt). On ne
///    remplace jamais un indéterminé par 0 — ce serait inventer un échec.
Map<String, PaireCalibration> _pairesDesSeptEvenements({
  required Map<String, double> probs,
  required Map<String, double> scores,
  required Map<String, int> places,
  required int nbPartants,
  /// ★★ G.67 — ANOMALIE 4. Les places payées RÉGLEMENTAIRES, ou `null` si
  /// l'effectif réglementaire est indéterminé. Paramètre ADDITIF et TYPÉ :
  /// la signification de `nbPartants` (effectif analysé) est INCHANGÉE.
  required int? placesReglementaires,
}) {
  final Map<String, PaireCalibration> paires = <String, PaireCalibration>{};
  if (probs.length < 2 || scores.length < 2) return paires;

  void ajouter(String evenement, String? typePari, List<String> numeros,
      int? y,
      {GrandeurH grandeur = GrandeurH.pronostic}) {
    if (y == null) return;
    final String? hs = _hDe(
      probs: probs,
      nbPartants: nbPartants,
      placesReglementaires: placesReglementaires,
      typePari: typePari!,
      numeros: numeros,
      grandeur: grandeur,
    );
    if (hs == null) return;
    paires[evenement] =
        PaireCalibration(h: double.parse(hs), y: y);
  }

  final List<String> premierIa = selectionIaParScore(scores, 1);
  final List<String> deuxPremiersIa = selectionIaParScore(scores, 2);
  final List<String> troisPremiersIa = selectionIaParScore(scores, 3);
  final List<String> quatrePremiersIa = selectionIaParScore(scores, 4);

  // ── ① simple_gagnant : le 1er IA gagne ────────────────────────────────
  if (premierIa.length == 1) {
    final int? p1 = places[premierIa.first];
    ajouter('simple_gagnant', 'Simple Gagnant', premierIa,
        p1 == null ? null : (p1 == 1 ? 1 : 0));
  }

  // ── ② simple_place_gp : le 1er IA est payé au Placé ────────────────────
  //
  //   ★★ G.67 — la règle « 8 ⇒ 3 places, sinon 2 » n'est PLUS écrite ici :
  //   elle venait en doublon de `placesPayeesReglementaires`. On consomme la
  //   source canonique. Quand les places sont INDÉTERMINÉES (`null`), le `y`
  //   est indéterminé ⇒ la paire est omise, exactement comme pour toute issue
  //   non établie : on n'invente pas un échec.
  if (premierIa.length == 1 && placesReglementaires != null) {
    final int? p1 = places[premierIa.first];
    final int payes = placesReglementaires;
    ajouter('simple_place_gp', 'Simple Placé', premierIa,
        p1 == null ? null : (p1 >= 1 && p1 <= payes ? 1 : 0));
  }

  // ── ③ couple_gagnant : les 2 premiers IA aux 2 premières places ────────
  if (deuxPremiersIa.length == 2) {
    final List<int?> pl = <int?>[places[deuxPremiersIa[0]], places[deuxPremiersIa[1]]];
    final int? y = pl.contains(null)
        ? null
        : (pl[0]! <= 2 && pl[1]! <= 2 && pl[0] != pl[1] ? 1 : 0);
    ajouter('couple_gagnant', 'Couplé Gagnant', deuxPremiersIa, y);
  }

  // ── ④ couple_place : les 2 premiers IA dans les 3 premiers ─────────────
  if (deuxPremiersIa.length == 2) {
    final List<int?> pl = <int?>[places[deuxPremiersIa[0]], places[deuxPremiersIa[1]]];
    int? y;
    if (!pl.contains(null)) {
      final int nb =
          pl.where((int? p) => p != null && p >= 1 && p <= 3).length;
      y = nb >= 2 ? 1 : 0;
    }
    ajouter('couple_place', 'Couplé Placé', deuxPremiersIa, y);
  }

  // ── ⑤ tierce_critere : k=3, m=2 (critère de l'application) ─────────────
  if (troisPremiersIa.length == 3) {
    ajouter('tierce_critere', 'Tiercé', troisPremiersIa,
        issueObserveeCriterePartiel(
            scores: scores, places: places, k: 3, m: 2));
  }

  // ── ⑥ trio_reel : k=3, m=3 (les 3 premiers IA dans les 3 premiers) ─────
  if (troisPremiersIa.length == 3) {
    // ★★ ANOMALIE 2 — `y` mesure N2 (les 3 dans les 3, ordre indifférent) ;
    //    `H` doit donc être N2, c'est-à-dire `probabiliteReussitePari`
    //    (`probabiliteDesordre`), et NON `probabiliteReussitePronostic`
    //    (N4(3,2), le critère partiel « au moins 2 des 3 »). À 8 chevaux
    //    équiprobables : 1/56 = 1,7857143 % contre 16/56 = 28,5714286 %.
    ajouter('trio_reel', 'Tiercé', troisPremiersIa,
        issueObserveeCriterePartiel(
            scores: scores, places: places, k: 3, m: 3),
        grandeur: GrandeurH.pari);
  }

  // ── ⑦ quarte_plus_critere : k=4, m=3 ───────────────────────────────────
  if (quatrePremiersIa.length == 4) {
    ajouter('quarte_plus_critere', 'Quarté+', quatrePremiersIa,
        issueObserveeCriterePartiel(
            scores: scores, places: places, k: 4, m: 3));
  }

  return paires;
}

/// ★★ G.66 — LE `H` D'UN ÉVÉNEMENT, POUR UNE DISTRIBUTION DONNÉE.
///
/// Extrait de `_pairesDesSeptEvenements` pour être RÉUTILISÉ — et non réécrit
/// — par le recalcul à la température retenue β̂. Une seule écriture de la
/// règle, y compris la distinction G.65 (`GrandeurH`) : `trio_reel` lit
/// `probabiliteReussitePari`, les six autres `probabiliteReussitePronostic`.
///
/// ⚠️ Rend `null` plutôt qu'une valeur approchée : hors ]0 ; 1[, la paire
///    n'est pas publiable et l'événement sort de l'ajustement Platt.
String? _hDe({
  required Map<String, double> probs,
  required int nbPartants,
  /// ★★ G.67 — ANOMALIE 4 (VOIE B, arbitrée) : les places payées
  /// réglementaires, transmises ADDITIVEMENT et TYPÉEMENT.
  ///
  /// ⚠️ `nbPartants` reste l'EFFECTIF ANALYSÉ — on ne lui substitue JAMAIS
  ///    un nombre de places. C'est la condition pour que la contre-épreuve
  ///    CP-2.b de G.66 (le recalculateur reçoit `nbPartants == 8`) demeure
  ///    vraie sans être affaiblie.
  ///
  /// ⚠️ Quand les informations réglementaires sont ABSENTES (`null`), on ne
  ///    prétend pas les résoudre à partir du seul effectif analysé pour un
  ///    pari qui dépend des places : si `probs.length` — la seule borne
  ///    inférieure disponible — atteint 8, la marche ARB-57.7 s'applique
  ///    (au moins 8 inscrits ⇒ 3 places, sans ambiguïté) ; en dessous, la
  ///    valeur rendue est `null` et l'événement sort de l'ajustement.
  required int? placesReglementaires,
  required String typePari,
  required List<String> numeros,
  required GrandeurH grandeur,
}) {
  final int? places = placesReglementaires ??
      ((probs.length >= 8) ? 3 : null);
  //   ⚠️ Les types qui dépendent des places : sans elles, pas de chiffre.
  final bool dependDesPlaces = typePari == 'Simple Placé';
  if (dependDesPlaces && places == null) return null;
  final ProbabilitesPariIa r = probabilitesPourPari(
    typePari: typePari,
    numeros: numeros,
    probabilitesVictoireBrutes: probs,
    nbPartants: nbPartants,
    placesReglementaires: places,
  );
  if (!r.exploitable) return null;
  // ⚠️ `probabiliteReussitePronostic` = convention de l'APPLICATION
  //    (N4(3,2) pour le Tiercé) ; `probabiliteReussitePari` = règle de la
  //    CATÉGORIE jouée (N2 désordre pour un Tiercé sans ordre). Le choix
  //    est fait par l'APPELANT, événement par événement.
  final double h = grandeur == GrandeurH.pronostic
      ? r.probabiliteReussitePronostic
      : r.probabiliteReussitePari;
  return (h.isFinite && h > 0.0 && h < 1.0) ? h.toString() : null;
}

/// La description d'un événement calibré : le pari, les numéros joués, et la
/// grandeur que son `H` doit lire. Tout cela ne dépend QUE des scores.
class _DescriptionEvenement {
  const _DescriptionEvenement({
    required this.evenement,
    required this.typePari,
    required this.numeros,
    required this.grandeur,
  });

  final String evenement;
  final String typePari;
  final List<String> numeros;
  final GrandeurH grandeur;
}

/// Les sept événements, décrits à partir des SEULS scores.
///
/// ⚠️ `selectionIaParScore` est déterministe (départage sur la plus petite clé
///    numérique) : la sélection ne dépend donc PAS de β. C'est ce qui permet de
///    recalculer les `H` à une autre température sans jamais retoucher les
///    numéros joués — donc sans changer l'événement mesuré.
List<_DescriptionEvenement> _decrireLesSeptEvenements(
  Map<String, double> scores,
) {
  final List<_DescriptionEvenement> out = <_DescriptionEvenement>[];
  if (scores.length < 2) return out;
  void decrire(String evenement, String typePari, int k,
      {GrandeurH grandeur = GrandeurH.pronostic}) {
    final List<String> numeros = selectionIaParScore(scores, k);
    if (numeros.length != k) return;
    out.add(_DescriptionEvenement(
      evenement: evenement,
      typePari: typePari,
      numeros: numeros,
      grandeur: grandeur,
    ));
  }

  decrire('simple_gagnant', 'Simple Gagnant', 1);
  decrire('simple_place_gp', 'Simple Placé', 1);
  decrire('couple_gagnant', 'Couplé Gagnant', 2);
  decrire('couple_place', 'Couplé Placé', 2);
  decrire('tierce_critere', 'Tiercé', 3);
  // ★ ANOMALIE 2 — `trio_reel` lit la règle de la CATÉGORIE jouée (N2).
  decrire('trio_reel', 'Tiercé', 3, grandeur: GrandeurH.pari);
  decrire('quarte_plus_critere', 'Quarté+', 4);
  return out;
}

/// ★★ G.66 — ANOMALIE 3 : LES SEPT `H` RECALCULÉES À LA TEMPÉRATURE RETENUE.
///
/// ── CE QUE CETTE FONCTION EST ─────────────────────────────────────────────
/// Le recalculateur transmis à `recalibrer()` : PUR et TYPÉ (aucun `dynamic`),
/// il recalcule les `H` à partir de la distribution produite à β̂, en
/// RÉUTILISANT `_hDe` — donc `probabilitesPourPari` et la distinction G.65.
///
/// ── CE QU'ELLE NE TOUCHE PAS ──────────────────────────────────────────────
/// Les `y` : ils viennent de l'ARRIVÉE OFFICIELLE et ne dépendent pas de β.
/// Ils sont REPRIS tels quels de [pairesEtablies] — jamais recalculés, jamais
/// dupliqués. Un événement absent de [pairesEtablies] — donc d'issue
/// indéterminée — reste absent : on n'invente aucun échec.
///
/// ⚠️ Rend `null` si la distribution ou les scores manquent : `recalibrer`
///    refusera avec `pairesNonRecalculables` plutôt que d'associer des
///    paramètres Platt ajustés à une autre température.
Map<String, PaireCalibration>? _recalculerLesSeptPaires({
  required Map<String, double> probabilites,
  required Map<String, double> scores,
  required Map<String, PaireCalibration> pairesEtablies,
  required int nbPartants,
}) {
  if (probabilites.length < 2 || scores.length < 2 || nbPartants <= 0) {
    return null;
  }
  //   ★★ G.67 — la signature de ce rappel est celle du typedef
  //   `RecalculateurPairesCalibrees` : elle porte `nbPartants`, qui est
  //   l'EFFECTIF ANALYSÉ, et elle n'est PAS modifiée (CP-2.b de G.66 reste
  //   vraie telle quelle). Les données réglementaires ne parviennent pas
  //   jusqu'ici : on n'en invente aucune, et on applique la marche ARB-57.7
  //   sur la seule borne inférieure honnêtement disponible.
  final int? placesReglementaires = placesPayeesReglementaires(
    nbInscrits: null,
    nbPartantsAnalyses: probabilites.length,
  );
  final Map<String, PaireCalibration> out = <String, PaireCalibration>{};
  for (final _DescriptionEvenement d in _decrireLesSeptEvenements(scores)) {
    final PaireCalibration? etablie = pairesEtablies[d.evenement];
    // ⚠️ Issue indéterminée à l'origine ⇒ reste non publiée. On ne remplace
    //    jamais un indéterminé par une valeur, même à la nouvelle température.
    if (etablie == null) continue;
    final String? hs = _hDe(
      probs: probabilites,
      nbPartants: nbPartants,
      placesReglementaires: placesReglementaires,
      typePari: d.typePari,
      numeros: d.numeros,
      grandeur: d.grandeur,
    );
    if (hs == null) continue;
    out[d.evenement] = PaireCalibration(h: double.parse(hs), y: etablie.y);
  }
  return out.isEmpty ? null : out;
}

// ═══════════════════════════════════════════════════════════════════════════
//  ★★ G.52 — LE TRAVAIL LOURD, LIÉ, POUR LE DÉCLENCHEMENT DE PRODUCTION
//
//  ── POURQUOI ICI ─────────────────────────────────────────────────────────
//
//  Le gestionnaire de déclenchement (`declenchement_recalibration_production
//  .dart`) doit décider QUAND sans savoir COMMENT. Ce module-ci est le seul
//  propriétaire légitime du moteur : c'est lui qui connaît `CourseCalibrable`,
//  `recalibrer`, `MagasinCalibration` — et c'est donc lui qui lie les
//  paramètres. Le gestionnaire reçoit une fonction déjà liée.
//
//  Cette répartition est la seule qui satisfasse à la fois :
//    · R-13.1 — la liste EXACTE des importateurs de `recalibration_dynamique
//      .dart` reste inchangée (ce fichier l'importe déjà ; le gestionnaire, non) ;
//    · le raccordement léger — le gestionnaire ne connaît aucun type du moteur.
//
//  ⚠️ CE MODULE CI N'A AUCUN APPELANT IMPLICITE : cette fonction n'est liée
//     qu'à l'amorçage (`lib/main.dart`). Aucun écran ne l'atteint.
// ═══════════════════════════════════════════════════════════════════════════

/// Construit le corpus ET exécute la recalibration, en une seule opération liée.
///
/// ── CE QUE CETTE FONCTION N'INVENTE PAS ────────────────────────────────────
///
/// [maintenant] est FOURNI par l'appelant : aucune horloge n'est lue ici.
/// Les pondérations viennent de `poidsV6Projetes` : elles ne sont ni
/// réestimées, ni modifiées, ni même recopiées.
///
/// Rend `null` si le dépôt SQLite n'est pas ouvert, ou si la lecture du corpus
/// est indisponible : dans ce cas RIEN n'a été tenté, et surtout rien n'est
/// présenté comme fait.
Future<BilanRecalibration?> recalibrerDepuisObservationsConservees({
  required LectureObservationsConservees lecture,
  required StatistiquesComparatives statistiques,
  required MagasinCalibration magasin,
  List<double>? theta,
  DateTime? maintenant,
}) async {
  final CorpusRecalibration corpus = await construireCorpusRecalibration(
    lecture: lecture,
    statistiques: statistiques,
    theta: theta,
  );
  final List<CourseCalibrable> courses = corpus.courses;
  // ★★ G.69 — ANOMALIE 6 (A6-2) : L'EMPREINTE EST CELLE DES DONNÉES QUI ONT
  //     SERVI AU CALCUL, ET D'ELLES SEULES.
  //
  //  ── LE DÉFAUT MESURÉ QUE CE BLOC FERME ──────────────────────────────────
  //
  //  Avant G.69, le gestionnaire de déclenchement lisait l'empreinte du corpus
  //  (`lireCorpus()`), PUIS lançait le calcul (`executer()`) — DEUX lectures
  //  distinctes, séparées par le temps du calcul. Si le corpus changeait entre
  //  les deux (une arrivée officielle corrigée, par exemple), le résultat
  //  persisté était celui calculé sur le corpus B, tandis que l'empreinte
  //  enregistrée était celle du corpus A. Le résultat était donc publié sous
  //  une empreinte ÉTRANGÈRE aux données qui l'avaient produit, et une
  //  réestimation ultérieure sur le corpus A était alors jugée « déjà
  //  traitée » alors qu'elle n'avait jamais eu lieu.
  //
  //  ── CE QUI EST FAIT ICI ─────────────────────────────────────────────────
  //
  //  L'empreinte est calculée SUR LA LISTE `courses` QUE L'ON VIENT DE
  //  CONSTRUIRE, et cette MÊME liste est celle passée à `executerRecalibration`.
  //  Il n'y a plus deux lectures : il y en a une, et son empreinte accompagne
  //  le résultat jusqu'à son appelant. `BilanRecalibration.empreinteCorpus`
  //  publie donc l'identité EXACTE des données utilisées.
  final String empreinte = empreinteCorpusDepuisCourses(courses, poidsActivation: corpus.ponderationsUtilisees);
  final BilanRecalibration bilan = await executerRecalibration(
    courses: courses,
    ponderations: corpus.ponderationsUtilisees,
    verifierPoidsActifs: theta == null,
    magasin: magasin,
    maintenant: maintenant,
  );
  return bilan.avecEmpreinteCorpus(empreinte);
}

/// ★★ G.69 — ANOMALIE 6 : L'EMPREINTE DU CORPUS EFFECTIVEMENT UTILISÉ.
///
/// ⚠️ C'est L'UNIQUE calcul d'empreinte de tout le projet. Le helper
///    [empreinteCorpusRecalibration] — conservé pour ses appelants — passe par
///    ici, de sorte qu'il ne peut pas exister deux définitions divergentes de
///    « l'identité du corpus ».
String empreinteCorpusDepuisCourses(List<CourseCalibrable> courses,
    {Map<String, double>? poidsActivation}) {
  //  ⚠️ Ce service est un importateur AUTORISÉ du moteur : il CONVERTIT ses
  //     `CourseCalibrable` en descripteurs. Le module d'empreinte, lui,
  //     n'importe pas `recalibration_dynamique.dart` — R-13.1 reste intacte
  //     à CINQ importateurs.
  final List<DescripteurCourseEmpreinte> descripteurs =
      <DescripteurCourseEmpreinte>[
    for (final CourseCalibrable c in courses)
      DescripteurCourseEmpreinte(
        dateIso: c.date.toIso8601String(),
        gagnant: c.gagnant,
        nbPartants: c.nbPartants,
        probabilites: c.probabilites,
        scoresBruts: c.scoresBruts,
        paires: <String, PaireEmpreinte>{
          for (final MapEntry<String, PaireCalibration> e in c.paires.entries)
            e.key: PaireEmpreinte(h: e.value.h, y: e.value.y),
        },
        // ⚠️ ★★ G.70 — ANOMALIE 7 (D7-A) : les cotes qui servent à estimer γ
        //    entrent dans l'identité du corpus, comme les scores qui servent
        //    à estimer β. Sans elles, une cote corrigée changerait γ sans
        //    changer l'empreinte, et la garantie de G.69 serait rompue par
        //    le raccordement même de γ.
        cotes: c.cotes,
      ),
  ];
  return empreinteCorpusCanonique(descripteurs, poidsActivation: poidsActivation);
}

/// Le seul fragment de [construireCorpusRecalibration] que le raccordement
/// consomme : la liste des courses admissibles.
///
/// ⚠️ Fonction de DÉLÉGATION, pas une seconde construction : elle appelle la
///    même fonction et publie le même résultat. Aucune formule n'est dupliquée.
Future<List<CourseCalibrable>> construireCorpusRecalibrationCourses({
  required LectureObservationsConservees lecture,
  required StatistiquesComparatives statistiques,
  List<double>? theta,
}) async {
  final CorpusRecalibration corpus = await construireCorpusRecalibration(
    lecture: lecture,
    statistiques: statistiques,
    theta: theta,
  );
  return corpus.courses;
}

/// ── G.57 — L'EMPREINTE DU CORPUS ADMISSIBLE, CALCULÉE LÀ OÙ LE TYPE EST CONNU ──
///
/// ── LE DÉFAUT QUE CE HELPER FERME ─────────────────────────────────────────
/// Le gestionnaire de déclenchement a besoin de savoir si le corpus admissible
/// a CHANGÉ depuis la dernière réestimation — c'est son critère de
/// non-redondance. Il lui faut donc l'empreinte du corpus, c'est-à-dire une
/// chose qui se calcule sur `CourseCalibrable`.
///
/// ⚠️ `CourseCalibrable` appartient au moteur pur : le gestionnaire ne
///    l'importe pas (garde C.3) et `lib/main.dart` ne l'importe pas non plus
///    (garde C.2 et R-13.1). Tant que ce calcul vivait dans `main.dart`, il
///    fallait bien nommer la variable d'itération — et c'est un `dynamic` qui
///    avait été employé. Ce contournement est INTERDIT : il remplace une
///    vérification de type par une résolution à l'exécution, sur un chemin
///    d'amorçage, exactement là où une erreur de champ deviendrait une
///    exception silencieuse.
///
/// ── CE QUE CE HELPER EST, ET CE QU'IL N'EST PAS ───────────────────────────
/// · C'est une lecture PURE : elle ne modifie rien, n'écrit rien, ne décide
///   rien. Elle rend une chaîne et le nombre de courses qui l'ont produite.
/// · Ce n'est PAS une seconde construction du corpus : elle appelle
///   [construireCorpusRecalibrationCourses], donc la même fonction, le même
///   lecteur, les mêmes exclusions motivées.
/// · Ce n'est PAS une signature cryptographique : deux corpus distincts
///   donnent deux empreintes distinctes dans le périmètre réel (dates, rangs
///   et nombre de partants), et un corpus inchangé redonne la même — ce qui
///   est exactement le seul usage : interdire une réestimation inutile.
///   ⚠️ Une collision ferait au pire MANQUER une réestimation ; elle ne
///      pourrait jamais en déclencher une à tort sur un corpus inchangé.
///
/// ⚠️ Aucune horloge n'est lue ici, aucun β, aucun seuil : la décision
///    « faut-il réestimer ? » reste entière au gestionnaire.
Future<({String empreinte, int nbCourses})> empreinteCorpusRecalibration({
  required LectureObservationsConservees lecture,
  required StatistiquesComparatives statistiques,
  List<double>? theta,
}) async {
  final CorpusRecalibration corpus = await construireCorpusRecalibration(
    lecture: lecture,
    statistiques: statistiques,
    theta: theta,
  );
  final courses = corpus.courses;
  // L’empreinte porte sur les scores historiques et sur la version à activer.
  //
  //  ── LES DEUX DÉFAUTS MESURÉS QUE CE BLOC FERME ────────────────────────
  //  ① l'empreinte ne retenait que `date|gagnant|nbProbabilites`. Un résultat
  //     officiel CORRIGÉ ultérieurement — même date, même gagnant, même
  //     effectif, mais probabilités, scores ou paires différents — laissait
  //     l'empreinte IDENTIQUE, donc le gestionnaire concluait « corpus
  //     inchangé » et AUCUNE réestimation n'était relancée alors que le
  //     corpus qui la fonde avait changé ;
  //  ② `String.hashCode` n'est pas un contrat entre versions ni entre
  //     plateformes : une empreinte persistée puis relue ailleurs pouvait
  //     différer sans qu'aucune donnée n'ait bougé.
  //
  //  ── CE QUI EST FAIT ─────────────────────────────────────────────────
  //  Un SHA-256 hexadécimal (64 caractères, stable par contrat), calculé par
  //  `empreinteCorpusCanonique` sur des descripteurs COMPLETS : date,
  //  gagnant, effectif réglementaire, probabilités de victoire, scores
  //  bruts V6, et les sept paires (H, y). Chacune de ces grandeurs entre
  //  dans une estimation — aucune n'est décorative.
  //
  //  ⚠️ La conversion `CourseCalibrable → DescripteurCourseEmpreinte` n'est
  //     PLUS écrite ici : elle vit dans `empreinteCorpusDepuisCourses`, qui
  //     est l'UNIQUE définition de l'identité du corpus. Ce helper-ci se
  //     contente de l'appeler. Deux définitions de « l'identité du corpus »
  //     seraient exactement le défaut que G.69 ferme : l'une des deux
  //     finirait par diverger de l'autre.
  return (
    empreinte: empreinteCorpusDepuisCourses(courses, poidsActivation: corpus.ponderationsUtilisees),
    nbCourses: courses.length,
  );
}
