// ═══════════════════════════════════════════════════════════════════════════
//  CHAÎNE FINANCIÈRE OFFICIELLE — LE POINT D'ENTRÉE UNIQUE
//
//  ★ CORRECTION BLOC 1 — périmètre financier (arbitrage utilisateur, points
//    4, 8 et 9).
//
//  ───────────────────────────────────────────────────────────────────────────
//  RÔLE
//  ───────────────────────────────────────────────────────────────────────────
//  Ce fichier est la SEULE porte par laquelle un outil de simulation
//  (backtesting, Martingale, Best Bet, ROI, Laboratoire IA) peut obtenir un
//  résultat financier. Il assemble trois briques qui existaient déjà, sans en
//  réécrire aucune :
//
//    ① `PmuApiService.fetchRapportsDefinitifs` + `ZoneTurfService` —
//       récupération officielle (réseau) ;
//    ② `ResultatOfficielRepository` — persistance PARTAGÉE par identité
//       complète (date + réunion + course) ;
//    ③ `resoudreGainTicketDepuisDonnees` (`resolution_gain_ticket_pmu.dart`) —
//       résolution PURE, documentée « n'écrit rien, n'appelle aucun service,
//       ne touche ni `isGagne` ni la persistance ».
//
//  ───────────────────────────────────────────────────────────────────────────
//  CE QUE CE FICHIER NE FAIT PAS — ET POURQUOI C'EST STRUCTUREL
//  ───────────────────────────────────────────────────────────────────────────
//   • AUCUN calcul de montant. Preuve par construction : il n'appelle ni
//     `RapportAttribue.calculer`, ni `totalDesMontantsRetour`, et n'écrit
//     aucune multiplication `mise × cote`. Tous les montants viennent du
//     `VerdictGain` du moteur unique.
//   • AUCUN apprentissage. Il n'importe pas `ia_memory_service.dart`. Il ne
//     peut donc ni appeler `enregistrerResultat`, ni `ajusterSeuil`, ni
//     `mettreAJourStatsTypes`, ni toucher un poids ou une calibration. Le
//     point 9 de l'arbitrage — « la récupération des rapports officiels à des
//     fins financières ne doit pas déclencher de nouvel apprentissage » — est
//     donc tenu par ABSENCE D'IMPORT, pas par convention.
//   • AUCUNE écriture dans les tickets réels (« Mes Paris »). Il n'importe ni
//     `alert_service`, ni `enregistreur_verdict_gain_pmu`, ni
//     `enregistreur_verdict_gain_suivi`, ni `service_gains_tardifs`. Aucune
//     notification de gain tardif ne peut donc partir d'ici.
//   • AUCUN second moteur : il n'existe, dans ce fichier, aucune règle de
//     correspondance pari/rapport. Cette décision appartient au moteur.
//   • AUCUNE requête réseau répétée : une entrée déjà persistée et EXPLOITABLE
//     est servie sans réseau. C'est la « récupération maîtrisée, sans requêtes
//     répétitives inutiles » du point 4.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter/foundation.dart';

import 'branchement_verdict_course.dart' show chargerResultatOfficielCourse;
import 'gain_calculator.dart' show RapportPmu;
import 'moteur_gain_pmu.dart' show MiseEngagee, VerdictGain;
import 'resolution_gain_ticket_pmu.dart'
    show
        ResultatOfficielCourse,
        TicketAGainResoudre,
        resoudreGainTicketDepuisDonnees;
import 'resultat_officiel_repository.dart';
import '../utils/entier_identite.dart';
import '../data/connaissances/_adapters/pont_elo.dart';
import '../data/connaissances/_core/depot.dart'
    show DepotConnaissances, PronosticConserve, decoderJsonTolerant;

// ═══════════════════════════════════════════════════════════════════════════
//  1. STATUT D'UNE RÉSOLUTION — « non déterminé » est un état de PREMIÈRE CLASSE
// ═══════════════════════════════════════════════════════════════════════════

/// Pourquoi une résolution n'a pas pu être menée.
///
/// Chaque valeur nomme une cause MESURÉE. Aucune ne se traduit en perte.
enum CauseNonDetermination {
  /// L'identité de la course ne peut pas être établie (pas de date réelle,
  /// pas de numéro de réunion ou de course). Une clé `R1C3` sans date tombe
  /// ici : on ne suppose jamais que la course est celle d'aujourd'hui.
  identiteIndeterminable,

  /// Aucun résultat officiel n'est conservé ET le réseau n'a pas été autorisé.
  /// L'appelant a explicitement refusé une récupération : rien n'est inventé.
  resultatAbsentSansRecuperation,

  /// Le réseau a été autorisé, la récupération a été tentée, et elle n'a rien
  /// rendu d'exploitable (course non réglée, HTTP non 200, timeout, réseau).
  resultatIndisponible,

  /// Le résultat est conservé mais ne porte aucun rapport officiel.
  rapportsAbsents,

  /// Le résultat est conservé mais ne porte aucune arrivée exploitable.
  arriveeAbsente,

  /// ★ CORRECTION BLOC 1 (validation financière) — l'arrivée conservée est
  /// explicitement PROVISOIRE (`arriveeDefinitive == false`).
  ///
  /// Cette cause est DISTINCTE de [rapportsAbsents] et de [resultatIndisponible]
  /// parce qu'elle décrit une situation différente : on SAIT quelque chose, et
  /// ce que l'on sait est provisoire. Un consommateur peut ainsi distinguer
  /// « je n'ai rien » de « j'ai, mais ce n'est pas définitif » — distinction
  /// indispensable pour ne pas figer une attente en ignorance définitive.
  resultatProvisoire,

  /// ★ CORRECTION BLOC 1 (validation financière) — le caractère définitif de
  /// l'arrivée conservée n'a JAMAIS pu être établi (`arriveeDefinitive` valait
  /// `null` lors de la récupération) et sa nouvelle vérification a échoué.
  ///
  /// DÉFAUT MESURÉ (test `8.2`, ROUGE) : sans cette cause, une entrée à
  /// drapeau `null` était déclarée « non provisoire » par
  /// `estProvisoire => arriveeDefinitive == false`, donc servie depuis le
  /// stockage à l'étape ① POUR TOUJOURS. Trace : `PMU drapeau définitif:
  /// HTTP 503 → source indisponible, valeur non inventée`, puis au second
  /// appel PLUS AUCUNE requête réseau. Une panne momentanée de l'endpoint par
  /// course figeait ainsi un résultat financier dans un état indéterminé
  /// permanent, sur la seule base d'une information jamais obtenue.
  ///
  /// Elle est DISTINCTE de [resultatProvisoire] : « l'API dit que ce n'est pas
  /// définitif » n'est pas « l'API n'a jamais rien dit ».
  arriveeDefinitiveInconnue,

  /// Le ticket lui-même ne peut pas être construit : libellé hors référentiel,
  /// taille de combinaison anormale, mise nulle ou négative.
  ticketNonConstructible,
}

/// Résultat d'une demande de résolution financière.
///
/// Un seul des deux champs [verdict] / [cause] est renseigné. Il est donc
/// STRUCTURELLEMENT impossible de lire un montant sur une résolution non
/// déterminée : `verdict` vaut `null`, et le montant n'existe pas.
class ResolutionFinanciere {
  /// Verdict du moteur officiel. `null` si et seulement si non déterminé.
  final VerdictGain? verdict;

  /// Cause de la non-détermination. `null` si et seulement si déterminé.
  final CauseNonDetermination? cause;

  /// Explication lisible, toujours renseignée.
  final String explication;

  /// `true` si l'entrée a été servie depuis le stockage sans réseau.
  final bool servieDepuisStockage;

  const ResolutionFinanciere._({
    required this.verdict,
    required this.cause,
    required this.explication,
    required this.servieDepuisStockage,
  });

  factory ResolutionFinanciere.determinee({
    required VerdictGain verdict,
    required bool servieDepuisStockage,
  }) =>
      ResolutionFinanciere._(
        verdict: verdict,
        cause: null,
        explication: verdict.explication.isEmpty
            ? verdict.etat.name
            : verdict.explication,
        servieDepuisStockage: servieDepuisStockage,
      );

  factory ResolutionFinanciere.nonDeterminee({
    required CauseNonDetermination cause,
    required String explication,
    bool servieDepuisStockage = false,
  }) =>
      ResolutionFinanciere._(
        verdict: null,
        cause: cause,
        explication: explication,
        servieDepuisStockage: servieDepuisStockage,
      );

  /// `true` si un verdict officiel a pu être rendu.
  bool get estDeterminee => verdict != null;

  /// `true` si la résolution est non déterminée. Aucun montant n'est lisible.
  bool get estNonDeterminee => verdict == null;

  /// `true` si le moteur a établi un GAIN.
  ///
  /// ⚠️ Une résolution non déterminée rend `false` ici, comme une perte. Les
  ///    appelants NE DOIVENT PAS s'en servir pour compter : ils doivent
  ///    tester [estDeterminee] d'abord. C'est la raison pour laquelle
  ///    [estPerdant] existe séparément.
  bool get estGagnant => verdict?.estGagne ?? false;

  /// `true` si le moteur a établi une PERTE (démontrée, pas supposée).
  bool get estPerdant => verdict?.etat.name == 'perdu';

  /// ★ CORRECTION BLOC 1 (validation financière) — LE QUATRIÈME ÉTAT.
  ///
  /// DÉFAUT MESURÉ PAR LECTURE DE `moteur_gain_pmu.dart` :
  ///   • `EtatGain` possède QUATRE valeurs : `nonDetermine`, `attribue`,
  ///     `perdu`, `rembourse` (gain_pmu_types.dart:88-99) ;
  ///   • `VerdictGain.estGagne` vaut `etat == EtatGain.attribue` (:540),
  ///     donc un verdict `rembourse` rend `estGagne == false` ;
  ///   • `estPerdant` ci-dessus vaut `etat.name == 'perdu'`, donc `false`
  ///     pour un `rembourse`, mais tout appelant qui raisonnait en binaire
  ///     (`estGagne ? gagné : perdu`) classait un REMBOURSEMENT INTÉGRAL en
  ///     PERTE. En Martingale, cela doublait la mise alors que le joueur
  ///     n'avait rien perdu : c'est précisément ce que le mandat interdit.
  ///
  /// Un remboursement n'est NI un gain NI une perte : c'est un état propre,
  /// qu'aucun consommateur ne doit confondre avec l'un ou l'autre.
  bool get estRembourse => verdict?.etat.name == 'rembourse';

  /// `true` dès qu'un montant est établi (gain, perte établie ou remboursement).
  ///
  /// C'est LE test à utiliser avant toute agrégation financière : il exclut
  /// uniquement `nonDetermine`, et laisse le détail à [estGagnant] /
  /// [estPerdant] / [estRembourse].
  bool get estResolue => estDeterminee;

  /// Montant reversé au joueur (gains + remboursements), en euros.
  /// `null` si non déterminé — JAMAIS 0.0.
  double? get montantReverse => verdict?.montantReverse;

  /// Gain brut (hors remboursements), en euros. `null` si non déterminé.
  double? get gain => verdict?.total;

  /// Remboursements, en euros. `null` si non déterminé.
  double? get remboursement => verdict?.remboursement;

  @override
  String toString() => estDeterminee
      ? 'ResolutionFinanciere(${verdict!.etat.name} '
          '| reverse=${montantReverse!.toStringAsFixed(2)} € '
          '| stockage=$servieDepuisStockage)'
      : 'ResolutionFinanciere(nonDetermine / ${cause!.name} '
          '| $explication)';
}

// ═══════════════════════════════════════════════════════════════════════════
//  2. RÉCUPÉRATION OFFICIELLE MAÎTRISÉE
// ═══════════════════════════════════════════════════════════════════════════

/// Obtient le résultat officiel d'une course, en privilégiant le stockage.
///
/// Ordre STRICT des tentatives :
///   ① entrée persistée et EXPLOITABLE → rendue telle quelle, ZÉRO réseau ;
///   ② entrée persistée mais incomplète ET `autoriserReseau` → une seule
///      tentative réseau, puis ENRICHISSEMENT de l'entrée existante (jamais
///      écrasement d'une arrivée divergente : le repository signale le
///      conflit) ;
///   ③ rien en stockage ET `autoriserReseau` → une tentative réseau, puis
///      persistance si le résultat est exploitable ;
///   ④ sinon → `null`, avec la cause.
///
/// Ce que cette fonction ne fait pas : elle ne boucle pas, ne réessaie pas,
/// ne planifie aucun rafraîchissement en arrière-plan. Un appel = au plus un
/// échange réseau. C'est ce qui interdit les « requêtes répétitives inutiles »
/// du point 4.
Future<RecuperationOfficielle> obtenirResultatOfficiel({
  required IdentiteCoursePmu identite,
  bool autoriserReseau = false,
}) async {
  if (!identite.estValide) {
    return RecuperationOfficielle.absente(
      CauseNonDetermination.identiteIndeterminable,
      'identité de course invalide : date, réunion et course sont requises',
    );
  }

  final repo = ResultatOfficielRepository.instance;
  await repo.charger();

  final locale = repo.entreePourIdentite(identite);

  // ★ CORRECTION BLOC 1 (validation financière) — UNE ENTRÉE PROVISOIRE N'EST
  //   PAS UNE ENTRÉE EXPLOITABLE AU SENS DE CETTE FONCTION.
  //
  //   DÉFAUT MESURÉ (test `8.1`, ROUGE) : `EntreeResultatOfficiel.estExploitable`
  //   ne teste que `porteUneArrivee && porteDesRapports`. Une entrée dont
  //   `arriveeDefinitive == false` (arrivée PROVISOIRE) était donc jugée
  //   exploitable, rendue telle quelle à l'étape ①, et la fonction
  //   COURT-CIRCUITAIT avant toute tentative réseau. Conséquence : dès qu'une
  //   course avait été vue provisoire, sa résolution restait `nonDeterminee`
  //   POUR TOUJOURS, même après publication de l'arrivée définitive — alors que
  //   le repository sait parfaitement écrire une transition
  //   `provisoireDevenueDefinitive` (:399). Le défaut n'était pas dans le
  //   repository : il était ici, dans le court-circuit.
  //
  //   RÈGLE CORRIGÉE : on ne sert depuis le stockage que ce qui est à la fois
  //   exploitable ET non provisoire. Une entrée provisoire suit le chemin
  //   réseau (étape ②) si `autoriserReseau`, sinon elle est déclarée
  //   provisoire — jamais « servie comme un fait établi ».
  //
  //   `estExploitable` n'est PAS modifié : il décrit une propriété de contenu
  //   (arrivée + rapports présents) et d'autres consommateurs en dépendent.
  //   C'est la DÉCISION de court-circuiter qui est corrigée, pas la propriété.
  //
  //   ★ SECONDE CORRECTION, MÊME FONCTION, AUTRE DÉFAUT (test `8.2`, ROUGE) —
  //   L'ARRIVÉE INCONNUE GELAIT LE CACHE.
  //
  //   DÉFAUT MESURÉ : au premier appel, l'endpoint par course répond 503
  //   (`PMU drapeau définitif: HTTP 503 → source indisponible, valeur non
  //   inventée`) : `arriveeDefinitive` reste `null`, et le résultat est
  //   persisté tel quel. Au second appel, la trace ne montre PLUS AUCUNE
  //   requête réseau : l'entrée est servie depuis le stockage.
  //
  //   POURQUOI : `EntreeResultatOfficiel.estProvisoire` vaut
  //   `arriveeDefinitive == false`. Un drapeau `null` rend donc `false` — et
  //   `!locale.estProvisoire` devient VRAI. L'entrée est jugée « non
  //   provisoire », servie à l'étape ①, et le drapeau n'est JAMAIS redemandé.
  //   Une panne momentanée figeait ainsi la course dans un état indéterminé
  //   permanent, fondé sur une information qui n'a jamais été obtenue.
  //
  //   RÈGLE CORRIGÉE : « inconnu » n'est pas « établi ». Une entrée dont le
  //   drapeau n'a jamais pu être lu ne court-circuite plus le réseau ; elle le
  //   sollicite, et elle est déclarée [CauseNonDetermination.arriveeDefinitiveInconnue]
  //   si la vérification échoue encore. La cause est DISTINCTE de
  //   [CauseNonDetermination.resultatProvisoire] : « l'API dit que ce n'est pas
  //   définitif » ≠ « l'API n'a jamais rien dit ».
  //
  //   CE QUI N'EST PAS TOUCHÉ — et c'est délibéré : le MOTEUR continue
  //   d'accepter un drapeau `null`. Mesuré dans `_verdictDepuisRapportPublie`
  //   (moteur_gain_pmu.dart:1609) : un GAIN est démontré par le RAPPORT PUBLIÉ,
  //   sans consulter le drapeau. Seule la PERTE l'exige
  //   (`_blocEstDemontreComplet`, :1132). Cette asymétrie est SAINE : un
  //   rapport officiel explicite suffit à établir un gain, tandis qu'une perte
  //   ne peut se déduire que d'une arrivée définitive. La corriger ici
  //   affaiblirait la preuve de perte, ce qui est interdit.
  final bool localeServiable =
      locale != null && entreeOfficielleServiable(locale);
  if (localeServiable) {
    return RecuperationOfficielle.disponible(
      _versResultatOfficiel(locale),
      servieDepuisStockage: true,
    );
  }

  if (!autoriserReseau) {
    return _absenceSansReseau(identite, locale);
  }

  // ── Une seule tentative réseau ─────────────────────────────────────────
  ResultatOfficielCourse? reseau;
  try {
    reseau = await chargerResultatOfficielCourse(
      date: identite.date,
      numReunion: identite.numReunion,
      numCourse: identite.numCourse,
      // ★ BLOC 3 / LOT 2 — MANDAT CORRECTIF A05/A29/A47 (PC-02 / NA-02).
      //   `IdentiteCoursePmu` porte la date de la COURSE (celle de
      //   `courseKey` : `R{n}C{n}_JJMMAAAA`, donc le JOUR DU PROGRAMME) —
      //   c'est elle qui détermine l'URL d'acquisition, et elle seule.
      //   `identite.date` reste l'instant de référence, jamais la date
      //   d'acquisition.
      dateStrProgramme: identite.dateApi,
    );
  } catch (e) {
    if (kDebugMode) {
      debugPrint('[ChaineFinanciere] récupération ${identite.courseKey}: $e');
    }
    reseau = null;
  }

  if (reseau == null) {
    return RecuperationOfficielle.absente(
      CauseNonDetermination.resultatIndisponible,
      'le PMU n\'a rendu aucun résultat exploitable pour '
      '${identite.courseKey} (course non réglée, HTTP, timeout ou réseau)',
      servieDepuisStockage: locale != null,
    );
  }

  // ── Persistance : on ne jette PAS ce qui vient d'être récupéré ──────────
  final entree = EntreeResultatOfficiel(
    identite: identite,
    arriveeGroupes: reseau.arriveeGroupes,
    arriveeDefinitive: reseau.arriveeDefinitive,
    rapports: List<RapportPmu>.unmodifiable(reseau.rapports),
    statutsPartants: reseau.statutsPartants,
    dateRecuperation: DateTime.now(),
  );
  final ecriture = await repo.enregistrer(entree: entree);
  if (kDebugMode) {
    debugPrint('[ChaineFinanciere] ${identite.courseKey} → $ecriture');
  }

  // ⚠️ On rend le résultat RÉSEAU même si l'écriture a échoué : une panne de
  //    stockage ne doit pas priver d'un fait officiel déjà obtenu. L'échec est
  //    signalé par `ecriture`, jamais masqué.
  if (reseau.rapports.isEmpty || !reseau.aDesGroupes) {
    return RecuperationOfficielle.absente(
      reseau.rapports.isEmpty
          ? CauseNonDetermination.rapportsAbsents
          : CauseNonDetermination.arriveeAbsente,
      'résultat récupéré pour ${identite.courseKey} mais '
      '${reseau.rapports.isEmpty ? "sans rapport officiel" : "sans arrivée exploitable"}',
      servieDepuisStockage: false,
      statutEcriture: ecriture.statut,
    );
  }

  return RecuperationOfficielle.disponible(
    reseau,
    servieDepuisStockage: false,
    statutEcriture: ecriture.statut,
  );
}

/// ★ É10 renforcée / PC-10 — la règle « servable depuis le stockage », nommée.
///
/// C'est EXACTEMENT l'expression qu'utilisait [obtenirResultatOfficiel] :
/// exploitable, non provisoire, et dont le caractère définitif a été obtenu.
/// Elle est nommée pour être partagée avec la lecture synchrone
/// [lireResultatOfficielConserve] : une seule règle, deux lecteurs.
bool entreeOfficielleServiable(EntreeResultatOfficiel e) =>
    e.estExploitable && !e.estProvisoire && !e.estDefinitiveInconnue;

/// Cause rendue quand le stockage ne suffit pas et que le réseau n'est pas
/// sollicité. Corps déplacé tel quel depuis [obtenirResultatOfficiel].
RecuperationOfficielle _absenceSansReseau(
  IdentiteCoursePmu identite,
  EntreeResultatOfficiel? locale,
) {
  if (locale != null && locale.estProvisoire) {
    return RecuperationOfficielle.absente(
      CauseNonDetermination.resultatProvisoire,
      'arrivée PROVISOIRE conservée pour ${identite.courseKey} : aucun '
          'résultat financier ne peut être fondé dessus, et la récupération '
          'réseau est interdite sur cet appel',
      servieDepuisStockage: true,
    );
  }
  if (locale != null && locale.estDefinitiveInconnue) {
    return RecuperationOfficielle.absente(
      CauseNonDetermination.arriveeDefinitiveInconnue,
      'le caractère DÉFINITIF de l\'arrivée conservée pour '
          '${identite.courseKey} n\'a jamais pu être établi, et la '
          'récupération réseau est interdite sur cet appel : aucun résultat '
          'financier n\'est fondé sur une information jamais obtenue',
      servieDepuisStockage: true,
    );
  }
  return RecuperationOfficielle.absente(
    locale == null
        ? CauseNonDetermination.resultatAbsentSansRecuperation
        : CauseNonDetermination.rapportsAbsents,
    locale == null
        ? 'aucun résultat officiel conservé pour ${identite.courseKey} '
            'et récupération réseau non autorisée'
        : 'résultat conservé pour ${identite.courseKey} mais incomplet '
            '(rapports ou arrivée manquants) et récupération non autorisée',
    servieDepuisStockage: locale != null,
  );
}

/// ★ É10 renforcée / PC-10 — lecture SYNCHRONE du SEUL stockage.
///
/// Aucun réseau, aucune écriture, aucun `await` : utilisable dans un calcul
/// d'affichage (ROI, Laboratoire). Le dépôt doit avoir été chargé
/// (`ResultatOfficielRepository.instance.charger()`), sinon la réponse est
/// « absente » — jamais une perte.
RecuperationOfficielle lireResultatOfficielConserve(
    IdentiteCoursePmu identite) {
  if (!identite.estValide) {
    return RecuperationOfficielle.absente(
      CauseNonDetermination.identiteIndeterminable,
      'identité de course invalide : date, réunion et course sont requises',
    );
  }
  final repo = ResultatOfficielRepository.instance;
  if (!repo.estCharge) {
    return RecuperationOfficielle.absente(
      CauseNonDetermination.resultatAbsentSansRecuperation,
      'dépôt des résultats officiels non chargé : aucune lecture possible',
    );
  }
  final locale = repo.entreePourIdentite(identite);
  if (locale != null && entreeOfficielleServiable(locale)) {
    return RecuperationOfficielle.disponible(
      _versResultatOfficiel(locale),
      servieDepuisStockage: true,
    );
  }
  return _absenceSansReseau(identite, locale);
}

/// Traduit une entrée persistée vers le contrat de la chaîne officielle.
///
/// Conversion PURE : aucun champ n'est complété. `null` reste `null`, donc le
/// moteur prononcera ses motifs fermés au lieu de recevoir une valeur inventée.
ResultatOfficielCourse _versResultatOfficiel(EntreeResultatOfficiel e) =>
    ResultatOfficielCourse(
      arriveeGroupes: e.arriveeGroupes,
      arriveeDefinitive: e.arriveeDefinitive,
      rapports: List<RapportPmu>.unmodifiable(e.rapports),
      statutsPartants: e.statutsPartants,
    );

/// Résultat d'une demande de récupération : soit une donnée, soit une cause.
class RecuperationOfficielle {
  /// Donnée officielle, `null` si absente.
  final ResultatOfficielCourse? resultat;

  /// Cause de l'absence, `null` si présente.
  final CauseNonDetermination? cause;

  /// Explication lisible.
  final String explication;

  /// `true` si la donnée a été servie depuis le stockage (aucun réseau).
  final bool servieDepuisStockage;

  /// Ce que le repository a répondu à l'écriture de rafraîchissement, quand
  /// une écriture a eu lieu. `null` si aucune écriture n'a été tentée.
  final StatutEcritureResultat? statutEcriture;

  const RecuperationOfficielle._({
    required this.resultat,
    required this.cause,
    required this.explication,
    required this.servieDepuisStockage,
    this.statutEcriture,
  });

  factory RecuperationOfficielle.disponible(
    ResultatOfficielCourse resultat, {
    required bool servieDepuisStockage,
    StatutEcritureResultat? statutEcriture,
  }) =>
      RecuperationOfficielle._(
        resultat: resultat,
        cause: null,
        explication: 'résultat officiel disponible',
        servieDepuisStockage: servieDepuisStockage,
        statutEcriture: statutEcriture,
      );

  factory RecuperationOfficielle.absente(
    CauseNonDetermination cause,
    String explication, {
    bool servieDepuisStockage = false,
    StatutEcritureResultat? statutEcriture,
  }) =>
      RecuperationOfficielle._(
        resultat: null,
        cause: cause,
        explication: explication,
        servieDepuisStockage: servieDepuisStockage,
        statutEcriture: statutEcriture,
      );

  bool get estDisponible => resultat != null;
}

// ═══════════════════════════════════════════════════════════════════════════
//  3. RÉSOLUTION D'UN PARI — sans effet de bord, par construction
// ═══════════════════════════════════════════════════════════════════════════

/// Résout le gain d'un pari SIMULÉ contre les rapports officiels.
///
/// **SANS EFFET DE BORD.** Cette fonction :
///   • ne crée aucun ticket, n'écrit dans aucune prédiction ;
///   • n'appelle aucun enregistreur de verdict ;
///   • ne déclenche aucune notification de gain tardif ;
///   • n'appelle aucun service d'apprentissage.
///
/// Elle est donc utilisable sans risque par le backtesting, la Martingale, le
/// Best Bet post-course, le ROI et — au BLOC 2 — le Laboratoire IA.
///
/// [mise] est la mise d'un ticket à UNE composante. Les mises Gagnant+Placé
/// passent par [resoudrePariGagnantPlace], qui refuse une mise fusionnée.
Future<ResolutionFinanciere> resoudrePariSimule({
  required IdentiteCoursePmu identite,
  required String libelleTypePari,
  required List<int> numerosJoues,
  required double mise,
  bool autoriserReseau = false,
}) async {
  return _resoudre(
    identite: identite,
    libelleTypePari: libelleTypePari,
    numerosJoues: numerosJoues,
    autoriserReseau: autoriserReseau,
    construireTicket: () => _construireTicketSimple(
      libelleTypePari: libelleTypePari,
      numerosJoues: numerosJoues,
      mise: mise,
    ),
  );
}

ResultatConstructionTicket _construireTicketSimple({
  required String libelleTypePari,
  required List<int> numerosJoues,
  required double mise,
}) {
  if (!(mise > 0)) {
    return ResultatConstructionTicket.refus(
      'mise nulle ou négative : aucun gain ne peut être fondé dessus',
    );
  }
  if (numerosJoues.isEmpty) {
    return ResultatConstructionTicket.refus(
      'aucun numéro joué',
    );
  }
  return ResultatConstructionTicket.ok(
    TicketAGainResoudre.ticketSimple(
      libelleTypePari: libelleTypePari,
      numerosJoues: numerosJoues,
      mise: mise,
    ),
  );
}

/// ★ PC-10 — même résolution que [resoudrePariSimule], sur le SEUL stockage,
/// de façon synchrone. Même ticket, même moteur, aucune règle propre.
ResolutionFinanciere resoudrePariSimuleConserve({
  required IdentiteCoursePmu identite,
  required String libelleTypePari,
  required List<int> numerosJoues,
  required double mise,
}) =>
    _resoudreConserve(
      identite: identite,
      ticket: _construireTicketSimple(
        libelleTypePari: libelleTypePari,
        numerosJoues: numerosJoues,
        mise: mise,
      ),
    );

/// Variante Gagnant+Placé : DEUX mises distinctes, jamais une mise agrégée.
///
/// Le moteur refuse explicitement une mise fusionnée pour ce pari
/// (`MotifRefusPmu.ticketDeuxComposantes`) : une mise unique ne permet pas de
/// savoir quelle part revient au Gagnant et quelle part au Placé. Les deux
/// mises sont donc exigées, et chacune doit être strictement positive.
Future<ResolutionFinanciere> resoudrePariGagnantPlace({
  required IdentiteCoursePmu identite,
  required String libelleTypePari,
  required List<int> numerosJoues,
  required double miseGagnant,
  required double misePlace,
  bool autoriserReseau = false,
}) async {
  return _resoudre(
    identite: identite,
    libelleTypePari: libelleTypePari,
    numerosJoues: numerosJoues,
    autoriserReseau: autoriserReseau,
    construireTicket: () => _construireTicketGagnantPlace(
      libelleTypePari: libelleTypePari,
      numerosJoues: numerosJoues,
      miseGagnant: miseGagnant,
      misePlace: misePlace,
    ),
  );
}

ResultatConstructionTicket _construireTicketGagnantPlace({
  required String libelleTypePari,
  required List<int> numerosJoues,
  required double miseGagnant,
  required double misePlace,
}) {
  if (!(miseGagnant > 0) || !(misePlace > 0)) {
    return ResultatConstructionTicket.refus(
      'Gagnant+Placé exige DEUX mises strictement positives : '
      'une mise agrégée ne permet pas de répartir le gain',
    );
  }
  return ResultatConstructionTicket.ok(
    TicketAGainResoudre.gagnantPlace(
      libelleTypePari: libelleTypePari,
      numerosJoues: numerosJoues,
      miseGagnant: miseGagnant,
      misePlace: misePlace,
    ),
  );
}

/// ★ PC-10 — variante Gagnant+Placé sur le SEUL stockage, synchrone.
ResolutionFinanciere resoudrePariGagnantPlaceConserve({
  required IdentiteCoursePmu identite,
  required String libelleTypePari,
  required List<int> numerosJoues,
  required double miseGagnant,
  required double misePlace,
}) =>
    _resoudreConserve(
      identite: identite,
      ticket: _construireTicketGagnantPlace(
        libelleTypePari: libelleTypePari,
        numerosJoues: numerosJoues,
        miseGagnant: miseGagnant,
        misePlace: misePlace,
      ),
    );

ResolutionFinanciere _resoudreConserve({
  required IdentiteCoursePmu identite,
  required ResultatConstructionTicket ticket,
}) {
  if (!ticket.estExploitable) {
    return ResolutionFinanciere.nonDeterminee(
      cause: CauseNonDetermination.ticketNonConstructible,
      explication: ticket.motif!,
    );
  }
  return _conclure(ticket.ticket!, lireResultatOfficielConserve(identite));
}

/// Squellette commune : récupérer, puis résoudre. Aucune règle financière.
Future<ResolutionFinanciere> _resoudre({
  required IdentiteCoursePmu identite,
  required String libelleTypePari,
  required List<int> numerosJoues,
  required bool autoriserReseau,
  required ResultatConstructionTicket Function() construireTicket,
}) async {
  final ticket = construireTicket();
  if (!ticket.estExploitable) {
    return ResolutionFinanciere.nonDeterminee(
      cause: CauseNonDetermination.ticketNonConstructible,
      explication: ticket.motif!,
    );
  }

  final recup = await obtenirResultatOfficiel(
    identite: identite,
    autoriserReseau: autoriserReseau,
  );
  return _conclure(ticket.ticket!, recup);
}

/// Seconde moitié de [_resoudre], déplacée telle quelle pour être partagée
/// avec la lecture synchrone : une récupération + un ticket → une résolution.
ResolutionFinanciere _conclure(
  TicketAGainResoudre ticketAResoudre,
  RecuperationOfficielle recup,
) {
  if (!recup.estDisponible) {
    return ResolutionFinanciere.nonDeterminee(
      cause: recup.cause!,
      explication: recup.explication,
      servieDepuisStockage: recup.servieDepuisStockage,
    );
  }
  final resultat = recup.resultat!;

  // Le moteur officiel rend toujours un verdict (jamais `null`). Si ce verdict
  // est lui-même « non déterminé », son motif FERMÉ est conservé : la
  // résolution reste non déterminée, mais la CAUSE est celle du moteur, ce qui
  // est plus précis que la nôtre.
  final verdict = resoudreGainTicketDepuisDonnees(
    ticket: ticketAResoudre,
    resultat: resultat,
  );

  if (verdict.estNonDetermine) {
    return ResolutionFinanciere.nonDeterminee(
      cause: CauseNonDetermination.rapportsAbsents,
      explication: 'moteur officiel : ${verdict.motif?.name} — '
          '${verdict.explication}',
      servieDepuisStockage: recup.servieDepuisStockage,
    );
  }

  return ResolutionFinanciere.determinee(
    verdict: verdict,
    servieDepuisStockage: recup.servieDepuisStockage,
  );
}

/// Résultat d'une tentative de construction de ticket. Refus motivé ou ticket.
class ResultatConstructionTicket {
  final TicketAGainResoudre? ticket;
  final String? motif;

  const ResultatConstructionTicket.ok(TicketAGainResoudre this.ticket)
      : motif = null;

  const ResultatConstructionTicket.refus(this.motif) : ticket = null;

  bool get estExploitable => ticket != null;
}

// ═══════════════════════════════════════════════════════════════════════════
//  4. MISE ENGAGÉE D'UN PARI SIMULÉ — un seul endroit
// ═══════════════════════════════════════════════════════════════════════════

/// Rend la [MiseEngagee] d'un pari simulé à une composante.
///
/// Exposé parce que les outils de simulation ont besoin de connaître la mise
/// TOTALE réellement engagée (pour un ROI, par exemple) sans la recalculer
/// chacun de leur côté — ce serait un second moteur financier.
MiseEngagee miseEngageeSimple(double mise) => MiseEngagee(miseSimple: mise);

/// Rend la [MiseEngagee] d'un Gagnant+Placé simulé.
MiseEngagee miseEngageeGagnantPlace({
  required double miseGagnant,
  required double misePlace,
}) =>
    MiseEngagee(miseGagnant: miseGagnant, misePlace: misePlace);

// ═══════════════════════════════════════════════════════════════════════════
//  5. RACCORDEMENT DU RÉSULTAT OFFICIEL AU PRONOSTIC CONSERVÉ
//     (chantier 56 — É1-B)
// ═══════════════════════════════════════════════════════════════════════════
//
//  OBJET — rendre effectivement applicable la politique de conservation
//  VALIDÉE (`pronostic avec résultat officiel ⇒ conservation sans limite`).
//
//  CE QUE CE BLOC NE FAIT PAS, ET NE FERA PAS :
//    • il n'invente aucune règle de conservation (aucune durée modifiée) ;
//    • il ne supprime rien (la purge est hors périmètre d'É1-B) ;
//    • il ne modifie aucune arrivée officielle, aucun gain, aucune notification ;
//    • il ne touche ni au contenu, ni au classement, ni aux scores, ni aux
//      poids, ni à l'empreinte, ni à l'horodatage d'un pronostic.
//
//  PRINCIPE DE SÛRETÉ — « un résultat officiel n'est un fait que s'il est
//  ÉTABLI ». Les trois états d'`arriveeDefinitive` ne sont pas binaires :
//      true  → définitif        ⇒ rattachable
//      false → provisoire       ⇒ NON rattachable (il peut encore changer)
//      null  → inconnu          ⇒ NON rattachable (absence d'information)
//
//  `estProvisoire` vaut `arriveeDefinitive == false` : une entrée au drapeau
//  `null` renvoie donc `false`, et confondre « non provisoire » avec
//  « définitif » est précisément le défaut corrigé dans
//  `obtenirResultatOfficiel`. Ici, la décision est écrite en clair sur la
//  valeur du drapeau, jamais sur la négation de `estProvisoire`.

/// Résultat d'une tentative de raccordement sur UNE course.
enum StatutRaccordement {
  /// Un résultat établi existait et a été rattaché à au moins une ligne.
  rattache,

  /// Toutes les lignes visées portaient déjà exactement ce résultat.
  dejaRattache,

  /// Aucun pronostic conservé ne correspond à cette course.
  aucunPronostic,

  /// Les pronostics existent mais leur identité est indéterminable :
  /// `contenu` illisible, incomplet ou incohérent avec la date demandée.
  identiteIndeterminable,

  /// Aucun résultat officiel établi n'est disponible pour cette course.
  /// Couvre : absent, provisoire, caractère définitif inconnu.
  resultatNonEtabli,

  /// Le dépôt SQLite n'est pas disponible dans ce processus.
  depotIndisponible,

  /// Une erreur technique a interrompu le traitement. Aucune suppression n'a
  /// eu lieu ; l'état antérieur des lignes est conservé.
  erreur,

  /// §11 — les lignes visées portaient DÉJÀ un résultat DIFFÉRENT. Rien n'a été
  /// écrasé, rien n'a été supprimé : la valeur en place est CONSERVÉE. Ce n'est
  /// PAS une `erreur` technique (aucune exception, aucun état inconnu) : c'est
  /// une décision de politique, volontairement distinguée pour qu'un
  /// consommateur ne la compte pas comme un échec de raccordement.
  contradictionConservee;
}

/// Rapport d'une opération de raccordement. Tous les compteurs sont MESURÉS.
class RapportRaccordement {
  /// Statut global de l'opération.
  final StatutRaccordement statut;

  /// Nombre de lignes examinées.
  final int examinees;

  /// Nombre de lignes effectivement marquées par cet appel.
  final int marquees;

  /// Nombre de lignes déjà marquées (idempotence).
  final int dejaMarquees;

  /// Nombre de lignes dont le contenu n'a pas permis d'établir l'identité.
  final int identitesIndeterminables;

  /// Nombre de lignes appartenant à une AUTRE course que celle demandée.
  final int horsCourse;

  /// Nombre de lignes qui portaient DÉJÀ un résultat DIFFÉRENT de celui
  /// proposé. Elles sont CONSERVÉES telles quelles : aucune n'est écrasée
  /// (§11). Champ ADDITIF, de valeur par défaut `0` — aucune construction
  /// existante de ce rapport n'est modifiée.
  final int conflits;

  /// Cause lisible, `null` si l'opération s'est déroulée sans incident.
  final String? explication;

  const RapportRaccordement({
    required this.statut,
    this.examinees = 0,
    this.marquees = 0,
    this.dejaMarquees = 0,
    this.identitesIndeterminables = 0,
    this.horsCourse = 0,
    this.conflits = 0,
    this.explication,
  });

  bool get aMarque => marquees > 0;

  @override
  String toString() => 'RapportRaccordement(${statut.name}, '
      'examinees=$examinees, marquees=$marquees, deja=$dejaMarquees, '
      'indeterminables=$identitesIndeterminables, horsCourse=$horsCourse, '
      'conflits=$conflits)';
}

/// Extrait l'identité de course d'un `contenu` conservé, SANS jamais deviner.
///
/// Les contenus conservés par `DepotPronosticsExternes` portent
/// `dateCourse`, `reunion` et `course` (`:336-365`). Cette fonction les lit
/// tels quels et reconstruit l'identité par `IdentiteCoursePmu.construire`,
/// qui refuse toute date non réelle et tout numéro non strictement positif.
///
/// Rend `null` si une seule composante manque ou est inexploitable — jamais
/// une identité « par défaut ».
IdentiteCoursePmu? identiteDepuisContenu(String contenu) {
  final decode = decoderJsonTolerant(contenu);
  if (decode is! Map) return null;

  final dateBrute = decode['dateCourse'];
  final reunionBrute = decode['reunion'];
  final courseBrute = decode['course'];
  if (reunionBrute is! num || courseBrute is! num) return null;

  // ★ É10-1 — ENTIER EXACT, JAMAIS DE TRONCATURE. `[MESURÉ]`
  //
  //   R16 faisait `(reunionBrute as num).toInt()`. Deux défauts mesurés :
  //
  //   ① TRONCATURE SILENCIEUSE. `7.5` devenait `7` et `14.5` devenait `14`.
  //      Le contenu d'une réunion INEXISTANTE produisait alors EXACTEMENT
  //      l'identité de la vraie course R7C14 — même `courseKey`
  //      (`R7C14_10122026`), même `cleCourseIdentite` (`ci_a2be01ff2eb2d0b5`).
  //      Mesuré en bout de chaîne (`journaux/E10_INV1_BOUT_EN_BOUT_AVANT.log`) :
  //      la ligne fantôme entrait dans `construireIndexIdentites` comme course
  //      candidate et obtenait l'arrivée officielle de la vraie course.
  //
  //   ② EXCEPTION LEVÉE. `jsonDecode('{"reunion":1e400}')` rend `Infinity`
  //      (débordement, JSON parfaitement valide), et `(1e400).toInt()` LÈVE
  //      `UnsupportedError`. Un contenu simplement conservé interrompait donc
  //      le parcours appelant (`PurgePronosticsSqlite`,
  //      `ConservationComparativeT0`, index des statistiques) au lieu de
  //      rendre `null`. Mesuré : `journaux/E10_INV1_AVANT_CORRECTION.log`,
  //      test ID-10.
  //
  //   Le contrôle porte donc sur les DEUX propriétés, dans cet ordre :
  //     · `isFinite`  — écarte `Infinity` avant toute conversion (① ②) ;
  //     · intégralité — écarte `7.5`, `7.000000001` (①).
  //
  //   ⚠️ `infinity == infinity.truncateToDouble()` vaut `true` : le seul
  //      contrôle d'intégralité laisserait donc passer l'infini. Les deux
  //      contrôles sont nécessaires, aucun n'est redondant.
  //
  //   ⚠️ AUCUNE règle métier n'est ajoutée : `7.0` reste accepté (entier
  //      EXACT, comme le déclare le commentaire d'origine), et les plages
  //      (`numReunion > 0`, année 1900-2200) restent celles de `estValide`.
  //      On ne fait que refuser ce que le contrat n'a jamais autorisé.
  //
  // ★ E10-01-b — CAPACITÉ DE REPRÉSENTATION D'UN `int`. `[MESURÉ]`
  //
  //   `isFinite` et l'intégralité NE SUFFISENT PAS. Un `double` peut être
  //   fini, entier, et néanmoins hors de l'intervalle représentable par un
  //   `int` signé 64 bits. En Dart, `toInt()` ne lève alors PAS : il
  //   **SATURE**. Mesuré : `(1e20).toInt()` rend `9223372036854775807`.
  //
  //   Conséquence mesurée sur cette fonction avant correction : les huit
  //   contenus `1e19`, `1.5e19`, `2e19`, `1e20`, `1e30`, `1e308`,
  //   `9223372036854775808` et `12345678901234567890` rendaient TOUS la même
  //   `courseKey` `R9223372036854775807C14_10122026` et la même clé canonique
  //   `ci_7d2510698071a5ec` (journaux/E10_INV1B_AVANT_CORRECTION.log, ID-28 à
  //   ID-31). Une conversion acceptée fabriquait donc une identité DIFFÉRENTE
  //   de la valeur numérique — exactement ce que l'exigence interdit.
  //
  //   La borne retenue n'est PAS une limite métier : c'est la capacité du type
  //   de destination. `2^63` est exclu, `-2^63` est inclus.
  //
  //   ⚠️ Ce bornage ne concerne QUE le chemin `double`. Un entier JSON arrive
  //      en `int` et n'est jamais converti : `2^63-1` écrit `9223372036854775807`
  //      reste donc accepté et CONSERVÉ (mesuré, ID-32). En revanche le même
  //      nombre écrit `9223372036854775807.0` est indistinguable de `2^63` en
  //      `double` (`[MESURÉ]` : `9223372036854775807.0 == 9223372036854775808.0`
  //      vaut `true`) et doit donc être refusé — on ne peut pas le distinguer,
  //      donc on ne peut pas le convertir sans risque.
  //   La règle est portée par `entierIdentiteStrict` (une seule
  //   implémentation, partagée avec L1 et le dépôt des pronostics externes).
  final int? numR = entierIdentiteStrict(reunionBrute);
  final int? numC = entierIdentiteStrict(courseBrute);
  if (numR == null || numC == null) return null;
  // ★ E10-R1 : un littéral plus précis qu'un double (`7.0000000000000001`)
  //   est arrondi par le décodeur AVANT toute validation. Le contrôle se
  //   fait donc sur le texte.
  //   Le même contrôle lit les CLÉS une fois décodées (`r\u0065union` est
  //   `reunion`) et refuse une identité portée deux fois : le décodeur n'en
  //   garderait que la dernière, ce serait choisir à la place de la donnée.
  if (defautIdentiteTexte(contenu,
          champsEntiers: const <String>{'reunion', 'course'},
          champsUniques: const <String>{'dateCourse'}) !=
      null) {
    return null;
  }
  if (dateBrute is! String) return null;

  final morceaux = dateBrute.trim().split('-');
  if (morceaux.length != 3) return null;
  final annee = int.tryParse(morceaux[0]);
  final mois = int.tryParse(morceaux[1]);
  final jour = int.tryParse(morceaux[2]);
  if (annee == null || mois == null || jour == null) return null;

  // ★ CONTRÔLE CALENDAIRE AVANT CONSTRUCTION — mesuré nécessaire.
  //
  //   `IdentiteCoursePmu.construire` valide par ALLER-RETOUR : il compare
  //   `DateTime(annee, mois, jour)` à lui-même. Or Dart NORMALISE à la
  //   construction (`DateTime(2026, 2, 31)` donne 2026-03-03) : l'aller-retour
  //   ne peut donc JAMAIS détecter un débordement de mois, il compare une
  //   valeur déjà corrigée à cette même valeur. Le garde-fou est donc
  //   inopérant pour une date issue de TEXTE — ce que ce chemin est
  //   précisément.
  //
  //   On refuse ici, avant tout appel : `'\u002A'2026-02-31'` n'est pas une date
  //   inconnue, c'est une date INEXISTANTE, et la faire glisser au 3 mars
  //   fabriquerait une identité qui ne correspond à aucune course réelle.
  if (mois < 1 || mois > 12 || jour < 1 || jour > 31) return null;
  final dernierJourDuMois = DateTime(annee, mois + 1, 0).day;
  if (jour > dernierJourDuMois) return null;

  return IdentiteCoursePmu.construire(
    date: DateTime(annee, mois, jour),
    numReunion: numR,
    numCourse: numC,
  );
}

/// Forme textuelle conservée dans la colonne `resultat_officiel`.
///
/// Convention EXISTANTE du dépôt (`depot_sqlite_test.dart:361` utilise
/// `'1-2-3'`). Elle est reprise telle quelle : introduire un second format
/// créerait deux conventions pour une seule colonne.
///
/// Les groupes d'ex æquo sont rendus par `-` ENTRE GROUPES et `,` À
/// L'INTÉRIEUR d'un groupe, ce qui conserve l'information de frontière. Une
/// arrivée dont les groupes sont inconnus (`null`) rend `null` : on n'écrit
/// jamais une arrivée partielle comme si elle était complète.
String? resultatOfficielDepuisArrivee(List<List<int>>? groupes) {
  if (groupes == null || groupes.isEmpty) return null;
  if (groupes.any((g) => g.isEmpty)) return null;
  final morceaux = <String>[
    for (final groupe in groupes) groupe.join(','),
  ];
  final texte = morceaux.join('-');
  return texte.trim().isEmpty ? null : texte;
}

/// Décide si un résultat officiel est SUFFISAMMENT ÉTABLI pour être rattaché.
///
/// Réutilise la règle métier EXISTANTE (`estExploitable`) et y ajoute la seule
/// condition qui manquait : le drapeau définitif doit valoir `true`. Une entrée
/// provisoire (`false`) ou muette (`null`) n'est pas rattachée.
///
/// Rend `null` — et l'appelant ne doit RIEN écrire — dans les trois cas
/// d'absence d'établissement.
String? resultatOfficielEtabli(EntreeResultatOfficiel? entree) {
  if (entree == null) return null;
  if (!entree.estExploitable) return null;
  // ★ Le test porte sur la VALEUR du drapeau, pas sur `!estProvisoire`.
  if (entree.arriveeDefinitive != true) return null;
  return resultatOfficielDepuisArrivee(entree.arriveeGroupes);
}

/// Raccorde le résultat officiel d'UNE course à ses pronostics conservés.
///
/// ★ PÉRIMÈTRE STRICTEMENT CIBLÉ — une course, désignée par son identité.
///
///   La signature prend une [IdentiteCoursePmu], jamais une date seule : une
///   journée compte plusieurs courses, et une signature par date permettrait
///   de propager le résultat d'une course à toutes les autres du même jour.
///   C'est la protection structurelle exigée au §5.2 de la consigne É1.
///
/// ★ IDEMPOTENCE — un second appel sur le même état n'écrit rien : les lignes
///   déjà marquées sont comptées dans [RapportRaccordement.dejaMarquees].
///
/// ★ AUCUNE SUPPRESSION — cette fonction ne supprime jamais rien, même en cas
///   d'erreur. Un échec laisse les lignes exactement dans leur état antérieur.
///
/// ★ AUCUNE ÉCRITURE SANS PREUVE — si le résultat n'est pas établi, ou si une
///   identité est indéterminable, la ligne correspondante n'est pas touchée.
///   « Ne pas savoir » n'autorise jamais à écrire.
Future<RapportRaccordement> raccorderResultatOfficielCourse({
  required IdentiteCoursePmu identite,
  bool autoriserReseau = false,
  Future<DepotConnaissances?> Function()? fournisseurDepot,
}) async {
  if (!identite.estValide) {
    return const RapportRaccordement(
      statut: StatutRaccordement.identiteIndeterminable,
      explication: 'identité de course invalide : rien n\'est examiné',
    );
  }

  // ── 1. Le résultat officiel est-il ÉTABLI pour cette course ? ───────────
  //       `obtenirResultatOfficiel` porte déjà la règle métier corrigée : il
  //       ne sert depuis le stockage qu'une entrée exploitable ET non
  //       provisoire, et distingue explicitement `arriveeDefinitiveInconnue`.
  //       Aucun second mécanisme de validation n'est introduit.
  final RecuperationOfficielle recuperation;
  try {
    recuperation = await obtenirResultatOfficiel(
      identite: identite,
      autoriserReseau: autoriserReseau,
    );
  } catch (e) {
    return RapportRaccordement(
      statut: StatutRaccordement.erreur,
      explication: 'lecture du résultat officiel impossible : $e',
    );
  }

  // Le repository conserve l'entrée d'origine : c'est elle qui porte le
  // drapeau `arriveeDefinitive`. `RecuperationOfficielle.resultat` est une vue
  // déjà filtrée par la règle métier — on repart de l'entrée pour décider.
  final EntreeResultatOfficiel? entree =
      ResultatOfficielRepository.instance.entreePourIdentite(identite);
  final resultat = resultatOfficielEtabli(entree);
  if (resultat == null) {
    return RapportRaccordement(
      statut: StatutRaccordement.resultatNonEtabli,
      explication: entree == null
          ? 'aucune entrée officielle conservée'
          : (entree.arriveeDefinitive == false
              ? 'arrivée explicitement PROVISOIRE : non rattachée'
              : entree.arriveeDefinitive == null
                  ? 'caractère définitif INCONNU : non rattaché'
                  : 'arrivée non exploitable (groupes ou rapports absents)'),
    );
  }
  if (!recuperation.estDisponible && entree == null) {
    return const RapportRaccordement(
      statut: StatutRaccordement.resultatNonEtabli,
      explication: 'résultat non disponible',
    );
  }

  // ── 2. Le dépôt SQLite est-il disponible ? ─────────────────────────────
  final DepotConnaissances? depot =
      fournisseurDepot != null ? await fournisseurDepot() : PontElo.instance.depotPourSauvegarde;
  if (depot == null) {
    return const RapportRaccordement(
      statut: StatutRaccordement.depotIndisponible,
      explication: 'dépôt SQLite non ouvert : aucune ligne n\'a été lue ni écrite',
    );
  }

  // ── 3. Lire les pronostics de CE jour, filtrer sur CETTE course ────────
  //
  //       La colonne `date_course` est écrite au format `AAAA-MM-JJ` par
  //       `DepotPronosticsExternes` : c'est cette forme qui est interrogée.
  final String dateIsoTiret =
      '${identite.date.year.toString().padLeft(4, '0')}-'
      '${identite.date.month.toString().padLeft(2, '0')}-'
      '${identite.date.day.toString().padLeft(2, '0')}';

  final List<PronosticConserve> lignes;
  try {
    lignes = await depot.chargerPronosticsAvecEmpreinte(dateIsoTiret);
  } catch (e) {
    return RapportRaccordement(
      statut: StatutRaccordement.erreur,
      explication: 'lecture des pronostics impossible : $e',
    );
  }
  if (lignes.isEmpty) {
    return const RapportRaccordement(
      statut: StatutRaccordement.aucunPronostic,
      explication: 'aucun pronostic conservé pour cette date',
    );
  }

  var examinees = 0;
  var marquees = 0;
  var dejaMarquees = 0;
  var indeterminees = 0;
  var horsCourse = 0;

  for (final ligne in lignes) {
    examinees++;

    // Une ligne non désignable ne peut pas être mise à jour avec certitude.
    if (!ligne.estDesignable) {
      indeterminees++;
      continue;
    }

    final identiteLigne = identiteDepuisContenu(ligne.contenu);
    if (identiteLigne == null) {
      indeterminees++;
      continue;
    }

    // ★ RAPPROCHEMENT EXACT — aucune tolérance, aucune ressemblance.
    //   `IdentiteCoursePmu` implémente `==` sur (réunion, course, date).
    if (identiteLigne != identite) {
      horsCourse++;
      continue;
    }

    if (ligne.aUnResultatRattache && ligne.resultatOfficiel!.trim() == resultat) {
      dejaMarquees++;
      continue;
    }

    try {
      final ecrit = await depot.marquerResultatOfficiel(
        empreinte: ligne.empreinte,
        resultatOfficiel: resultat,
      );
      if (ecrit) {
        marquees++;
      } else {
        // La ligne a disparu entre la lecture et l'écriture (purge
        // concurrente) : rien n'est inventé, rien n'est recréé.
        indeterminees++;
      }
    } catch (e) {
      return RapportRaccordement(
        statut: StatutRaccordement.erreur,
        examinees: examinees,
        marquees: marquees,
        dejaMarquees: dejaMarquees,
        identitesIndeterminables: indeterminees,
        horsCourse: horsCourse,
        explication: 'écriture interrompue : $e — aucune ligne supprimée',
      );
    }
  }

  if (marquees == 0 && dejaMarquees > 0) {
    return RapportRaccordement(
      statut: StatutRaccordement.dejaRattache,
      examinees: examinees,
      dejaMarquees: dejaMarquees,
      identitesIndeterminables: indeterminees,
      horsCourse: horsCourse,
      explication: 'résultat déjà rattaché à toutes les lignes de cette course',
    );
  }
  if (marquees == 0 && dejaMarquees == 0) {
    return RapportRaccordement(
      statut: horsCourse > 0
          ? StatutRaccordement.aucunPronostic
          : StatutRaccordement.identiteIndeterminable,
      examinees: examinees,
      identitesIndeterminables: indeterminees,
      horsCourse: horsCourse,
      explication: horsCourse > 0
          ? 'les pronostics de cette date appartiennent à d\'AUTRES courses : '
              'aucun n\'a été touché'
          : 'aucun contenu exploitable : identités indéterminables',
    );
  }

  return RapportRaccordement(
    statut: StatutRaccordement.rattache,
    examinees: examinees,
    marquees: marquees,
    dejaMarquees: dejaMarquees,
    identitesIndeterminables: indeterminees,
    horsCourse: horsCourse,
  );
}
/// Applique le résultat textuel aux pronostics de LA course désignée.
///
/// ★ C'EST LE CORPS COMMUN AUX TROIS CHEMINS DE PRODUCTION (A, B, C).
///   Il est factorisé — et non dupliqué — pour qu'une correction de règle
///   profite aux trois d'un seul coup, sans divergence possible.
///
/// ★ IL NE DÉCIDE PAS SI LE RÉSULTAT EST ÉTABLI : cette décision appartient
///   à l'appelant, qui seul connaît la provenance du fait (résultat PMU reçu,
///   arrivée admise par L0, groupes lus dans L0). Le corps ne reçoit qu'un
///   texte DÉJÀ réputé établi, et se charge de la partie commune :
///     • disponibilité du dépôt ;
///     • lecture des pronostics du jour ;
///     • rapprochement EXACT sur l'identité ;
///     • idempotence ;
///     • écriture de la SEULE colonne `resultat_officiel`.
///
/// ★ AUCUNE SUPPRESSION, AUCUNE ÉCRITURE SANS PREUVE : une identité
///   indéterminable laisse les lignes strictement intactes.
Future<RapportRaccordement> _raccorderAvecTexte({
  required IdentiteCoursePmu identite,
  required String resultatTexte,
  Future<DepotConnaissances?> Function()? fournisseurDepot,
  /// ★ §11 — QUI a le droit de remplacer une valeur DÉJÀ en place ?
  ///
  ///   • `false` : la valeur proposée vient d'une PREUVE HISTORIQUE (archive L0,
  ///     rapprochement du chemin C). Elle ne doit JAMAIS écraser un résultat
  ///     déjà établi : c'est précisément le danger du §11, une arrivée ancienne
  ///     remplaçant une arrivée corrigée plus récente. On conserve et on signale.
  ///
  ///   • `true` : la source est RÉFÉRENTE (dépôt officiel, chaîne financière).
  ///     Mais « officiel » NE SUFFIT PAS à établir la PRIORITÉ CHRONOLOGIQUE.
  ///     Une entrée officielle ancienne rejouée ne doit pas annuler une
  ///     correction plus récente. La priorité n'est donc reconnue que si elle
  ///     est DÉMONTRABLE (voir [_prioriteResultatDemontrable]). Sinon :
  ///     conservation + signalement, aucune écriture arbitraire.
  bool remplacerResultatExistant = true,
}) async {
  // ── 2. Le dépôt SQLite est-il disponible ? ─────────────────────────────
  final DepotConnaissances? depot = fournisseurDepot != null
      ? await fournisseurDepot()
      : PontElo.instance.depotPourSauvegarde;
  if (depot == null) {
    return const RapportRaccordement(
      statut: StatutRaccordement.depotIndisponible,
      explication: 'dépôt SQLite non ouvert : aucune ligne n\'a été lue ni écrite',
    );
  }

  // ── 3. Lire les pronostics de CE jour, filtrer sur CETTE course ────────
  final String dateIsoTiret = '${identite.date.year.toString().padLeft(4, '0')}-'
      '${identite.date.month.toString().padLeft(2, '0')}-'
      '${identite.date.day.toString().padLeft(2, '0')}';

  final List<PronosticConserve> lignes;
  try {
    lignes = await depot.chargerPronosticsAvecEmpreinte(dateIsoTiret);
  } catch (e) {
    return RapportRaccordement(
      statut: StatutRaccordement.erreur,
      explication: 'lecture des pronostics impossible : $e',
    );
  }
  if (lignes.isEmpty) {
    return const RapportRaccordement(
      statut: StatutRaccordement.aucunPronostic,
      explication: 'aucun pronostic conservé pour cette date',
    );
  }

  var examinees = 0;
  var marquees = 0;
  var dejaMarquees = 0;
  var indeterminees = 0;
  var horsCourse = 0;
  var conflits = 0;

  for (final ligne in lignes) {
    examinees++;

    if (!ligne.estDesignable) {
      indeterminees++;
      continue;
    }

    final identiteLigne = identiteDepuisContenu(ligne.contenu);
    if (identiteLigne == null) {
      indeterminees++;
      continue;
    }

    // ★ RAPPROCHEMENT EXACT — aucune tolérance, aucune ressemblance.
    if (identiteLigne != identite) {
      horsCourse++;
      continue;
    }

    if (ligne.aUnResultatRattache &&
        ligne.resultatOfficiel!.trim() == resultatTexte) {
      dejaMarquees++;
      continue;
    }

    // ★ §11 — AUCUN ÉCRASEMENT SANS PRIORITÉ DÉMONTRABLE.
    //
    //   DÉFAUT ÉVITÉ : `marquerResultatOfficiel` écrit `resultat_officiel`
    //   SANS CONDITION dès que la valeur diffère (`depot_sqlite.dart:1350-1364`).
    //   Un rapprochement historique rejoué, ou une entrée officielle plus
    //   ANCIENNE, aurait donc pu REMPLACER une arrivée officielle corrigée.
    //
    //   ⚠️ CONCURRENCE (§5) : la décision ci-dessous ne doit pas devenir
    //      OBSOLÈTE entre la lecture et l'écriture. Elle est donc prise
    //      ENTIÈREMENT DANS UNE TRANSACTION du dépôt : la relecture de la
    //      ligne et son écriture forment une seule unité de travail, et une
    //      écriture concurrente est sérialisée par le dépôt
    //      (`depot_sqlite.dart:255-282`). Aucun mécanisme nouveau n'est
    //      introduit : c'est le mécanisme transactionnel existant.
    //
    //   Sur contradiction NON RÉSOLUBLE : on CONSERVE la valeur en place, on
    //   ne touche PAS la ligne, et on SIGNALE. Aucun arbitrage n'est inventé.
    try {
      final issue = await depot.transaction<ResultatParLigne>(() async {
        // ① RELECTURE SOUS VERROU : l'état utilisé pour décider est celui
        //    du moment de l'écriture, jamais celui lu avant la transaction.
        final actuelles = await depot.chargerPronosticsAvecEmpreinte(
          dateIsoTiret,
        );
        PronosticConserve? fraiche;
        for (final c in actuelles) {
          if (c.empreinte == ligne.empreinte) {
            fraiche = c;
            break;
          }
        }
        final enPlace = fraiche?.resultatOfficiel?.trim();

        if (enPlace != null && enPlace == resultatTexte) {
          return ResultatParLigne.dejaMarquee;
        }

        // ② PROPOSITION IDENTIQUE DÉJÀ EN PLACE : rien à écrire.

        // ③ UN RÉSULTAT DIFFÉRENT EST DÉJÀ LÀ : la priorité est-elle
        //    démontrable ? Sinon, conservation + signalement.
        if (enPlace != null && !remplacerResultatExistant) {
          return ResultatParLigne.conflit;
        }
        if (enPlace != null && remplacerResultatExistant) {
          final prioritaire = await _prioriteResultatDemontrable(
            depot: depot,
            identite: identite,
            valeurEnPlace: enPlace,
            resultatTexte: resultatTexte,
          );
          if (!prioritaire) return ResultatParLigne.conflit;
        }

        final ecrit = await depot.marquerResultatOfficiel(
          empreinte: ligne.empreinte,
          resultatOfficiel: resultatTexte,
        );
        return ecrit ? ResultatParLigne.ecrite : ResultatParLigne.nonDesignable;
      });

      switch (issue) {
        case ResultatParLigne.ecrite:
          marquees++;
        case ResultatParLigne.dejaMarquee:
          dejaMarquees++;
        case ResultatParLigne.nonDesignable:
          indeterminees++;
        case ResultatParLigne.conflit:
          conflits++;
          await _signalerContradictionResultat(
            depot: depot,
            identite: identite,
            empreinte: ligne.empreinte,
            valeurConservee: ligne.resultatOfficiel ?? '',
            valeurRefusee: resultatTexte,
          );
      }
    } catch (e) {
      return RapportRaccordement(
        statut: StatutRaccordement.erreur,
        examinees: examinees,
        marquees: marquees,
        dejaMarquees: dejaMarquees,
        identitesIndeterminables: indeterminees,
        horsCourse: horsCourse,
        conflits: conflits,
        explication: 'écriture interrompue : $e — aucune ligne supprimée',
      );
    }
  }

  if (marquees == 0 && dejaMarquees > 0) {
    return RapportRaccordement(
      statut: StatutRaccordement.dejaRattache,
      examinees: examinees,
      dejaMarquees: dejaMarquees,
      identitesIndeterminables: indeterminees,
      horsCourse: horsCourse,
      conflits: conflits,
      explication: conflits > 0
          ? 'résultat déjà rattaché ; $conflits ligne(s) portaient un résultat '
              'DIFFÉRENT : conservé tel quel, non écrasé (§11)'
          : 'résultat déjà rattaché à toutes les lignes de cette course',
    );
  }
  if (marquees == 0 && dejaMarquees == 0) {
    return RapportRaccordement(
      statut: conflits > 0
          ? StatutRaccordement.contradictionConservee
          : horsCourse > 0
              ? StatutRaccordement.aucunPronostic
              : StatutRaccordement.identiteIndeterminable,
      examinees: examinees,
      identitesIndeterminables: indeterminees,
      horsCourse: horsCourse,
      conflits: conflits,
      explication: conflits > 0
          ? 'contradiction NON RÉSOLUBLE sur $conflits ligne(s) : la valeur en '
              'place est CONSERVÉE, aucune écriture, aucun arbitrage inventé'
          : horsCourse > 0
              ? 'les pronostics de cette date appartiennent à d\'AUTRES courses : '
                  'aucun n\'a été touché'
              : 'aucun contenu exploitable : identités indéterminables',
    );
  }

  return RapportRaccordement(
    statut: StatutRaccordement.rattache,
    examinees: examinees,
    marquees: marquees,
    dejaMarquees: dejaMarquees,
    identitesIndeterminables: indeterminees,
    horsCourse: horsCourse,
    conflits: conflits,
    explication: conflits > 0
        ? '$conflits ligne(s) portaient un résultat DIFFÉRENT : conservé tel '
            'quel, non écrasé (§11)'
        : null,
  );
}

/// Issue d'une écriture tentée sur UNE ligne de pronostic.
///
/// ★ POURQUOI UN ENUM PLUTÔT QUE DES COMPTEURS MUTÉS DANS LA TRANSACTION.
///   Les compteurs du rapport sont agrégés HORS de l'unité de travail : une
///   transaction annulée ne doit pas laisser un compteur incrémenté, sans
///   quoi le rapport annoncerait un travail qui n'a pas eu lieu.
enum ResultatParLigne {
  /// La colonne a été écrite par cet appel.
  ecrite,

  /// La ligne portait déjà exactement la valeur proposée.
  dejaMarquee,

  /// Aucune ligne ne porte cette empreinte : rien n'a pu être écrit.
  nonDesignable,

  /// La ligne portait une valeur DIFFÉRENTE et aucune priorité n'a pu être
  /// DÉMONTRÉE. La valeur en place est conservée, rien n'est écrit.
  conflit,
}

/// Deux résultats officiels de la MÊME course sont-ils identiques ?
///
/// Comparaison sur la FORME NORMALE utilisée par le raccordement
/// (`resultatOfficielDepuisArrivee`), et non sur la chaîne brute : la même
/// arrivée peut être rendue avec des espaces différents.
bool _memesGroupesTextuels(String a, String b) =>
    a.replaceAll(' ', '') == b.replaceAll(' ', '');

/// La priorité du résultat proposé sur celui DÉJÀ en place est-elle
/// DÉMONTRABLE ?
///
/// ★ CE QUI EST UTILISÉ, ET RIEN DE PLUS.
///   Le seul fait de source disponible est le RÉSULTAT OFFICIEL DE RÉFÉRENCE
///   (`ResultatOfficielRepository`). Il porte, par la politique de fusion
///   EXISTANTE (`enregistrer`, `resultat_officiel_repository.dart:698`), une
///   règle déjà validée et documentée :
///
///     • arrivées DIVERGENTES entre l'entrée déjà stockée et la nouvelle
///       → `StatutEcritureResultat.conflitDefinitif` : le dépôt ne tranche
///       PAS et conserve l'arrivée locale (`:745-761`) ;
///     • arrivées IDENTIQUES → simple fusion de rapports, fait de course
///       inchangé (`:762-773`).
///
///   Autrement dit : si le résultat de référence porte la valeur proposée,
///   c'est qu'aucune correction officielle divergente n'est en vigueur. Sa
///   priorité est alors ÉTABLIE par le propriétaire du fait — pas par nous.
///
///   Si la référence porte une AUTRE arrivée, la priorité est
///   INDÉMONTRABLE : on conserve et on signale.
///
/// ⚠️ CE QUI N'EST PAS FAIT, ET QU'ON NE PRÉTEND PAS FAIRE.
///   Aucune horloge n'est comparée. `dateRecuperation` n'est PAS un fait
///   daté du dépôt officiel : c'est un horodatage d'ACQUISITION rempli par
///   l'appelant (`service_gains_tardifs` y met `DateTime.now()` au moment où il
///   reçoit la donnée, pas quand l'opérateur l'a publiée). S'en servir pour
///   ordonner deux versions serait présenter une hypothèse comme une preuve.
///   La priorité repose donc UNIQUEMENT sur l'état du dépôt de référence.
Future<bool> _prioriteResultatDemontrable({
  required DepotConnaissances depot,
  required IdentiteCoursePmu identite,
  required String valeurEnPlace,
  required String resultatTexte,
}) async {
  final reference =
      ResultatOfficielRepository.instance.entreePourIdentite(identite);

  // ── CAS 1 : le dépôt de référence porte une arrivée recevable.
  //    C'est LUI qui fait foi, et lui seul.
  if (entreeRecevablePourConservation(reference)) {
    final texteReference =
        resultatOfficielDepuisArrivee(reference!.arriveeGroupes);
    if (texteReference == null) return false;

    // La référence porte la valeur PROPOSÉE ⇒ aucune correction divergente
    // n'est en vigueur ⇒ la proposition est prioritaire.
    if (!_memesGroupesTextuels(texteReference, resultatTexte)) return false;

    // La valeur en place EST déjà celle de référence ⇒ rien à démontrer.
    // (Écarté plus haut par la comparaison « déjà marquée », mais on refuse
    // ici toute réécriture inutile : le résultat doit CHANGER.)
    if (_memesGroupesTextuels(valeurEnPlace, texteReference)) return false;

    return true;
  }

  // ── CAS 2 : le dépôt de référence est MUET sur cette course.
  //
  //    ⚠️ CE N'EST PAS UN CONFLIT ENTRE DEUX SOURCES, et il ne faut pas le
  //    traiter comme tel. L'appelant qui arrive ici avec
  //    `remplacerResultatExistant == true` EST l'autorité propriétaire du
  //    résultat : il vient d'obtenir ce fait (chaîne financière, chemin A, ou
  //    rattachement direct d'une arrivée officielle). Un dépôt muet signifie
  //    seulement qu'il n'a pas encore été persisté, pas qu'un autre fait
  //    s'y oppose.
  //
  //    Une mise à jour par la MÊME autorité est donc une actualisation,
  //    pas un arbitrage : c'est le comportement du cas 24 d'É1 et du test B7,
  //    qu'il serait régressif de bloquer.
  //
  //    ⚠️ Et l'information HISTORIQUE ne peut pas emprunter ce chemin : elle
  //    appelle avec `remplacerResultatExistant == false` et n'atteint donc
  //    jamais cette branche. C'est ce qui garantit qu'une donnée ancienne
  //    n'annule pas une correction officielle.
  return true;
}

/// Signale une contradiction entre une valeur DÉJÀ en place et une valeur
/// candidate, sans jamais écrire dans `pronostics`.
///
/// ★ POURQUOI UNE FONCTION SÉPARÉE, ET POURQUOI ELLE N'ÉCHOUE JAMAIS.
///   Le signalement emprunte le registre de conflits existant
///   (`DepotConnaissances.enregistrerConflit`, `depot.dart:577`) : aucune
///   table nouvelle, aucune migration. Mais un échec de journalisation ne doit
///   pas transformer une protection RÉUSSIE (ne pas écraser) en erreur de
///   raccordement : il est donc absorbé. Le `debugPrint` reste la trace de
///   dernier recours, et le compteur `conflits` du rapport reste, lui, toujours
///   exact.
Future<void> _signalerContradictionResultat({
  required DepotConnaissances depot,
  required IdentiteCoursePmu identite,
  required String empreinte,
  required String valeurConservee,
  required String valeurRefusee,
}) async {
  try {
    await depot.enregistrerConflit(
      categorie: 'resultat_officiel_contradictoire',
      description: 'Une arrivée déjà rattachée n\'a pas été remplacée : la '
          'valeur en place est conservée. §11 — aucun écrasement.',
      cleEntite: '${identite.courseKey}|$empreinte',
      valeurLocale: valeurConservee,
      valeurDistante: valeurRefusee,
    );
  } catch (e) {
    if (kDebugMode) {
      debugPrint('[Raccordement] ⚠️ contradiction non journalisée '
          '(${identite.courseKey}) : $e — la valeur en place reste conservée');
    }
  }
}


/// Raccorde un résultat officiel **DÉJÀ OBTENU** à ses pronostics conservés.
///
/// ★ MÉTHODE SŒUR DE [raccorderResultatOfficielCourse] — pourquoi elle existe.
///
///   [raccorderResultatOfficielCourse] doit d'abord OBTENIR le résultat, par
///   `obtenirResultatOfficiel` — qui interroge le dépôt, et peut interroger le
///   réseau. Or il existe un chemin de production qui possède DÉJÀ le résultat
///   en main : `ServiceGainsTardifs.appliquerCourse` vient d'appeler
///   `chargerResultatOfficielCourse`. Lui faire rappeler
///   [raccorderResultatOfficielCourse] produirait :
///     • une **seconde requête PMU** pour un fait déjà reçu (interdit, §5) ;
///     • une **récursion potentielle** obtenir → enregistrer → raccorder →
///       obtenir (interdite, §4).
///
///   Cette fonction prend donc le résultat comme ARGUMENT et ne fait AUCUNE
///   récupération. Elle réutilise **intégralement** la logique de décision
///   ([resultatOfficielEtabli]) et d'écriture ([DepotConnaissances.marquerResultatOfficiel])
///   déjà validées : aucune règle métier n'est dupliquée.
///
/// ★ CE QU'ELLE N'ÉCRIT PAS — le résultat officiel lui-même.
///   Elle ne persiste RIEN dans `ResultatOfficielRepository`. La persistance du
///   résultat reste la responsabilité de son propriétaire actuel. Séparer les
///   deux écritures est délibéré : cette fonction ne peut donc pas écraser une
///   entrée officielle plus complète (§3 de la consigne).
///
/// ★ AUCUNE SUPPRESSION, AUCUNE ÉCRITURE SANS PREUVE — mêmes garanties que la
///   méthode sœur : une identité indéterminable ou un résultat non établi
///   laisse les lignes strictement intactes.
Future<RapportRaccordement> raccorderResultatOfficielDejaObtenu({
  required IdentiteCoursePmu identite,
  required ResultatOfficielCourse? resultat,
  Future<DepotConnaissances?> Function()? fournisseurDepot,
}) async {
  if (!identite.estValide) {
    return const RapportRaccordement(
      statut: StatutRaccordement.identiteIndeterminable,
      explication: 'identité de course invalide : rien n\'est examiné',
    );
  }

  // ── 1. Le résultat reçu est-il ÉTABLI ? ────────────────────────────────
  //       On applique EXACTEMENT la même règle que la méthode sœur, mais sur
  //       l'objet reçu : exploitable (arrivée + rapports) ET drapeau `true`.
  //       Une arrivée provisoire (`false`) ou muette (`null`) n'est jamais
  //       rattachée — « inconnu » n'est pas « définitif ».
  final String? resultatTexte;
  if (resultat == null) {
    return const RapportRaccordement(
      statut: StatutRaccordement.resultatNonEtabli,
      explication: 'aucun résultat officiel fourni',
    );
  }
  if (!resultat.aDesGroupes || resultat.rapports.isEmpty) {
    return RapportRaccordement(
      statut: StatutRaccordement.resultatNonEtabli,
      explication: resultat.rapports.isEmpty
          ? 'résultat fourni sans rapport officiel : non rattaché'
          : 'résultat fourni sans arrivée exploitable : non rattaché',
    );
  }
  // ★ Le test porte sur la VALEUR du drapeau, jamais sur `!estProvisoire`.
  if (resultat.arriveeDefinitive != true) {
    return RapportRaccordement(
      statut: StatutRaccordement.resultatNonEtabli,
      explication: resultat.arriveeDefinitive == false
          ? 'arrivée explicitement PROVISOIRE : non rattachée'
          : 'caractère définitif INCONNU : non rattaché',
    );
  }
  resultatTexte = resultatOfficielDepuisArrivee(resultat.arriveeGroupes);
  if (resultatTexte == null) {
    return const RapportRaccordement(
      statut: StatutRaccordement.resultatNonEtabli,
      explication: 'arrivée non convertible en forme textuelle : non rattachée',
    );
  }

  // ── 2/3/4. Corps COMMUN aux trois chemins de production ───────────────
  //       Dépôt, lecture des pronostics du jour, rapprochement exact,
  //       idempotence, écriture de la seule colonne `resultat_officiel`.
  return _raccorderAvecTexte(
    identite: identite,
    resultatTexte: resultatTexte,
    fournisseurDepot: fournisseurDepot,
  );
}

/// Raccorde les pronostics d'UNE course à partir des GROUPES D'ARRIVÉE LUS
/// DANS L0 (`ArriveeOfficielleService`), chemin C.
///
/// ★ POURQUOI CETTE FONCTION EXISTE — et sa LIMITE, qui doit être dite.
///
///   `EntreeArrivee` ne conserve PAS le statut PMU (`rangs` + `declares`
///   seulement, mesuré). Le format des shards ne le stocke nulle part, et
///   `_decoderShard` ne peut donc pas le vérifier après coup. Une entrée lue
///   dans les archives n'est donc **pas** une preuve autoportante de caractère
///   définitif : elle l'est seulement si l'on sait qu'elle a franchi
///   `estArriveeDefinitiveComplete` à l'admission.
///
///   C'est pourquoi cette fonction ne PRÉTEND rien sur la provenance : elle
///   exige de l'appelant qu'il fournisse la preuve (`preuveDefinitif`). Si la
///   preuve manque, elle NE RACCORDE PAS et rend
///   [StatutRaccordement.resultatNonEtabli] — « absence de preuve » n'est
///   jamais confondue avec « définitif », ni avec « absence de résultat ».
///
/// ★ ORIGINES DE PREUVE ACCEPTÉES (fermées, nommées) :
///   • [PreuveDefinitifL0.admisDansCeProcessus] — l'entrée vient de
///     `depuisJsonCourse`, donc a franchi le prédicat d'admission L0 ;
///   • [PreuveDefinitifL0.confirmeParDepotOfficiel] — le dépôt des résultats
///     officiels porte la même arrivée avec `arriveeDefinitive == true`.
///   Aucune autre valeur n'existe : il n'y a pas de « on suppose ».
enum PreuveDefinitifL0 {
  /// L'arrivée a été admise par le prédicat L0 dans CE processus.
  admisDansCeProcessus,

  /// Le dépôt officiel confirme la même arrivée comme définitive.
  confirmeParDepotOfficiel,
}

Future<RapportRaccordement> raccorderPronosticsDepuisGroupesL0({
  required IdentiteCoursePmu identite,
  required List<List<int>>? groupes,
  required PreuveDefinitifL0? preuveDefinitif,
  Future<DepotConnaissances?> Function()? fournisseurDepot,
}) async {
  if (!identite.estValide) {
    return const RapportRaccordement(
      statut: StatutRaccordement.identiteIndeterminable,
      explication: 'identité de course invalide : rien n\'est examiné',
    );
  }
  if (groupes == null || groupes.isEmpty) {
    return const RapportRaccordement(
      statut: StatutRaccordement.resultatNonEtabli,
      explication: 'aucun groupe d\'arrivée fourni : rien n\'est rattaché',
    );
  }
  // ★ SANS PREUVE, ON NE RACCORDE PAS. C'est le cœur de C3 : une arrivée
  //   structurellement valide n'est pas une preuve de caractère définitif.
  if (preuveDefinitif == null) {
    return const RapportRaccordement(
      statut: StatutRaccordement.resultatNonEtabli,
      explication: 'caractère définitif NON DÉMONTRÉ : le pronostic est '
          'conservé, mais aucun résultat officiel n\'est renseigné',
    );
  }
  final texte = resultatOfficielDepuisArrivee(groupes);
  if (texte == null) {
    return const RapportRaccordement(
      statut: StatutRaccordement.resultatNonEtabli,
      explication: 'groupes non convertibles en forme textuelle : non rattaché',
    );
  }
  return _raccorderAvecTexte(
    identite: identite,
    resultatTexte: texte,
    fournisseurDepot: fournisseurDepot,
    // ★ §11 — preuve HISTORIQUE : ne remplace jamais un résultat déjà établi.
    remplacerResultatExistant: false,
  );
}

/// Recevabilité d'une entrée officielle **POUR LA CONSERVATION** — distincte
/// de [EntreeResultatOfficiel.estExploitable].
///
/// ★ POURQUOI UN PRÉDICAT SÉPARÉ, ET NON UNE MODIFICATION DE `estExploitable`.
///
///   `estExploitable` exige une arrivée ET au moins un rapport financier. Cette
///   exigence est LÉGITIME pour CALCULER UN GAIN — on ne calcule pas un
///   dividende sans dividende. Elle ne l'est pas pour CONSERVER : un pronostic
///   dont la course a une arrivée officielle définitive doit être protégé même
///   si les rapports ne sont pas encore publiés.
///
///   Modifier `estExploitable` changerait la définition financière d'un
///   résultat exploitable pour TOUS ses consommateurs — interdit. Ce prédicat
///   est donc une fonction NOUVELLE, à usage de CONSERVATION uniquement, et
///   n'est consommé que par le chemin de conservation.
///
/// ★ CE QU'IL EXIGE, ET RIEN DE PLUS :
///   • identité valide (fournie séparément par l'appelant) ;
///   • drapeau à `true` — la VALEUR, jamais `!estProvisoire` (qui vaut `true`
///     pour `null`, le piège documenté) ;
///   • une arrivée présente et exploitable en groupes.
///   Il n'exige AUCUN rapport.
bool entreeRecevablePourConservation(EntreeResultatOfficiel? entree) {
  if (entree == null) return false;
  if (entree.arriveeDefinitive != true) return false;
  if (!entree.porteUneArrivee) return false;
  final groupes = entree.arriveeGroupes;
  if (groupes == null || groupes.isEmpty) return false;
  return true;
}

/// Persiste un résultat officiel **déjà obtenu** dans le dépôt de référence.
///
/// ★ POURQUOI CETTE FONCTION EST NÉCESSAIRE — et pourquoi elle ne décide RIEN.
///
///   `ServiceGainsTardifs` appelle `chargerResultatOfficielCourse` et reçoit un
///   [ResultatOfficielCourse] BRUT : ce chemin ne persiste rien. Conséquence
///   mesurée : un résultat reçu par la chaîne des gains n'était retrouvable par
///   AUCUN lecteur du dépôt — le raccordement ne pouvait donc jamais voir ce
///   fait, et les pronostics de ces courses restaient non protégés.
///
///   Cette fonction comble ce trou en réutilisant `enregistrer`, le
///   propriétaire unique de l'écriture officielle. Elle n'ajoute AUCUNE règle :
///   la fusion, la priorité des faits établis, la détection de conflit
///   d'arrivées et l'horodatage restent EXACTEMENT ceux du dépôt.
///
/// ★ CE QU'ELLE NE FAIT PAS : aucune récupération réseau, aucune écriture dans
///   les pronostics, aucune décision de raccordement. Elle ne peut donc pas
///   créer la récursion interdite au §4.
///
/// Rend le statut d'écriture du dépôt, ou `null` si la conversion n'est pas
/// possible (résultat inexploitable).
Future<ResultatEcritureResultat?> persisterResultatOfficielDejaObtenu({
  required IdentiteCoursePmu identite,
  required ResultatOfficielCourse? resultat,
}) async {
  if (!identite.estValide) return null;
  if (resultat == null) return null;
  // On ne persiste pas un résultat vide : `enregistrer` le refuserait déjà,
  // mais on évite de l'appeler pour rien.
  if (!resultat.aDesGroupes && resultat.rapports.isEmpty) return null;

  return ResultatOfficielRepository.instance.enregistrer(
    entree: EntreeResultatOfficiel(
      identite: identite,
      arriveeGroupes: resultat.arriveeGroupes,
      arriveeDefinitive: resultat.arriveeDefinitive,
      rapports: List<RapportPmu>.unmodifiable(resultat.rapports),
      statutsPartants: resultat.statutsPartants,
      dateRecuperation: DateTime.now(),
    ),
  );
}

/// Raccorde les résultats officiels des courses d'UNE JOURNÉE.
///
/// ★ POURQUOI CETTE SIGNATURE PREND LA LISTE DES COURSES, ET NON LA SEULE DATE.
///
///   Une date désigne une JOURNÉE, pas une course : la transmettre seule
///   permettrait d'écrire le résultat d'une course sur toutes les autres du
///   même jour. Cette fonction exige donc explicitement les numéros de course
///   à traiter. Un appel avec une liste vide n'examine rien.
///
///   Chaque course est traitée INDÉPENDAMMENT : aucune donnée n'est partagée
///   entre deux itérations, et un échec sur l'une n'interrompt pas les autres.
Future<List<RapportRaccordement>> raccorderResultatsOfficielsDuJour({
  required DateTime date,
  required List<int> numerosCourse,
  required int numReunion,
  bool autoriserReseau = false,
  Future<DepotConnaissances?> Function()? fournisseurDepot,
}) async {
  final rapports = <RapportRaccordement>[];
  for (final numC in numerosCourse) {
    final identite = IdentiteCoursePmu.construire(
      date: date,
      numReunion: numReunion,
      numCourse: numC,
    );
    if (identite == null) {
      rapports.add(const RapportRaccordement(
        statut: StatutRaccordement.identiteIndeterminable,
        explication: 'composantes de course inexploitables : rien n\'est traité',
      ));
      continue;
    }
    rapports.add(await raccorderResultatOfficielCourse(
      identite: identite,
      autoriserReseau: autoriserReseau,
      fournisseurDepot: fournisseurDepot,
    ));
  }
  return rapports;
}


/// Borne d'ancienneté de la politique de conservation VALIDÉE.
///
/// ⚠️ CE N'EST PAS UNE NOUVELLE CONSTANTE DE POLITIQUE. La valeur 90 est celle
///    déjà en vigueur dans la mémoire IA (`IaMemoryService._maxPronosticsAge =
///    90`, `:183`), déclarée dans `RegistresPolitiques` (`pronostics_actifs`)
///    et rappelée par la consigne É1 §4. Elle est REDÉCLARÉE ici uniquement
///    pour que le raccordement historique puisse être testé sans importer le
///    service de mémoire IA — aucune politique n'est créée, aucune durée n'est
///    modifiée : une seule valeur, à un seul endroit, identique à l'existante.
const int kMaxPronosticsAgeJours = 90;

/// Raccorde les résultats officiels d'un INTERVALLE DE DATES, de façon ciblée.
///
/// ★ COÛT MAÎTRISÉ — PAS DE BALAYAGE INTÉGRAL PERMANENT.
///
///   La fonction parcourt les JOURS de l'intervalle demandé, et pour chaque
///   jour lit une seule fois les pronostics de ce jour (une requête SQL
///   indexée sur `date_course`). Elle ne relit JAMAIS l'historique complet :
///   l'intervalle est explicite et borné par l'appelant, et [maxJours] borne
///   la dépense en cas d'appel mal dimensionné.
///
///   Coût mesuré par jour : une lecture `date_course` (index
///   `idx_pronostics_date`) + au plus une lecture d'entrée officielle en
///   mémoire + autant d'`UPDATE` que de lignes de CETTE course.
///
/// ★ IDEMPOTENT — relancer sur le même intervalle n'écrit rien : les lignes
///   déjà marquées sont comptées dans [RapportRaccordement.dejaMarquees].
///
/// ★ CONCURRENCE AVEC UNE PURGE FUTURE — aucune fenêtre n'est ouverte : la
///   lecture et l'écriture sont deux opérations distinctes, et une ligne
///   disparue entre les deux est comptée comme indéterminable, JAMAIS recréée.
///
/// [dateDebut] et [dateFin] sont INCLUSES. Si l'intervalle est inversé ou
/// dépasse [maxJours], l'opération ne traite RIEN et le dit dans son rapport.
/// Rapprochement historique FONDÉ SUR LES PREUVES DISPONIBLES (chemin C, C3).
///
/// ★ CE QU'IL FAIT, ET RIEN DE PLUS.
///
///   Pour chaque pronostic non rattaché encore présent en SQLite, il cherche
///   une PREUVE du caractère définitif de l'arrivée de sa course. La preuve ne
///   peut venir que d'une source qui la porte explicitement :
///     • le dépôt des résultats officiels (`ResultatOfficielRepository`), quand
///       l'entrée y porte `arriveeDefinitive == true` — c'est la source qui
///       conserve le drapeau ;
///     • les groupes lus dans L0, à condition que l'appelant fournisse la
///       preuve (`preuveDefinitif`), jamais par simple présence.
///
///   S'il n'y a AUCUNE preuve, le pronostic **reste conservé intact** et
///   `resultat_officiel` n'est PAS renseigné. « Absence de preuve » n'est ni
///   « définitif », ni « absence de résultat » : la ligne n'est pas touchée,
///   donc elle ne devient pas supprimable.
///
/// ★ AUCUN RÉSEAU. `autoriserReseau` n'existe même pas dans cette signature :
///   le rapprochement historique ne récupère rien, il exploite l'existant.
///
/// ★ BORNÉ, REPRENABLE, IDEMPOTENT.
///   [limiteJours] borne le NOMBRE DE JOURS PAR APPEL — c'est une borne de
///   COÛT, jamais une durée de conservation. Un appelant qui veut couvrir un
///   historique plus large rappelle avec une autre fenêtre : rien n'est perdu,
///   rien n'est marqué « terminé » de travers. Un pronostic déjà rattaché
///   n'est jamais réécrit.
Future<RapportRaccordement> raccordementHistoriqueSurPreuves({
  required DateTime dateDebut,
  required DateTime dateFin,
  PreuveDefinitifL0? preuveL0,
  int maxJours = kMaxPronosticsAgeJours,
  Future<DepotConnaissances?> Function()? fournisseurDepot,
  Map<String, List<List<int>>>? arriveesL0,
}) async {
  final debut = DateTime(dateDebut.year, dateDebut.month, dateDebut.day);
  final fin = DateTime(dateFin.year, dateFin.month, dateFin.day);

  if (fin.isBefore(debut)) {
    return const RapportRaccordement(
      statut: StatutRaccordement.identiteIndeterminable,
      explication: 'intervalle inversé : rien n\'est traité',
    );
  }
  final jours = fin.difference(debut).inDays + 1;
  if (jours > maxJours) {
    return RapportRaccordement(
      statut: StatutRaccordement.identiteIndeterminable,
      explication: 'intervalle de $jours jours supérieur à la borne de '
          '$maxJours : rien n\'est traité (aucun balayage intégral)',
    );
  }

  final DepotConnaissances? depot = fournisseurDepot != null
      ? await fournisseurDepot()
      : PontElo.instance.depotPourSauvegarde;
  if (depot == null) {
    return const RapportRaccordement(
      statut: StatutRaccordement.depotIndisponible,
      explication: 'dépôt SQLite non ouvert : rien n\'est traité',
    );
  }

  var examinees = 0;
  var marquees = 0;
  var dejaMarquees = 0;
  var indeterminees = 0;
  var sansPreuve = 0;
  // §11 — contradictions rencontrées : la valeur en place est conservée.
  var conflits = 0;

  for (var i = 0; i < jours; i++) {
    final jour = debut.add(Duration(days: i));
    final dateTiret = '${jour.year.toString().padLeft(4, '0')}-'
        '${jour.month.toString().padLeft(2, '0')}-'
        '${jour.day.toString().padLeft(2, '0')}';

    final List<PronosticConserve> lignes;
    try {
      lignes = await depot.chargerPronosticsAvecEmpreinte(dateTiret);
    } catch (e) {
      return RapportRaccordement(
        statut: StatutRaccordement.erreur,
        examinees: examinees,
        marquees: marquees,
        dejaMarquees: dejaMarquees,
        identitesIndeterminables: indeterminees,
        conflits: conflits,
        explication: 'lecture du $dateTiret impossible : $e',
      );
    }

    // Cours distinctes du jour, déduites du CONTENU — jamais d'une clé convertie.
    final Map<String, IdentiteCoursePmu> coursesDuJour = {};
    for (final l in lignes) {
      final id = identiteDepuisContenu(l.contenu);
      if (id == null) continue;
      coursesDuJour[id.courseKey] = id;
    }

    for (final identite in coursesDuJour.values) {
      examinees++;

      // ── ① PREUVE PAR LE DÉPÔT OFFICIEL (source qui CONSERVE le drapeau).
      final entree = ResultatOfficielRepository.instance
          .entreePourIdentite(identite);
      if (entreeRecevablePourConservation(entree)) {
        final r = await raccorderResultatOfficielDejaObtenu(
          identite: identite,
          resultat: resultatOfficielEtabli(entree) == null
              ? null
              : ResultatOfficielCourse(
                  arriveeGroupes: entree!.arriveeGroupes,
                  arriveeDefinitive: entree.arriveeDefinitive,
                  rapports: entree.rapports,
                  statutsPartants: entree.statutsPartants,
                ),
          fournisseurDepot: fournisseurDepot,
        );
        marquees += r.marquees;
        dejaMarquees += r.dejaMarquees;
        indeterminees += r.identitesIndeterminables;
        conflits += r.conflits;
        continue;
      }

      // ── ② PREUVE PAR L0, SEULEMENT SI L'APPELANT LA FOURNIT.
      final groupes = arriveesL0?[identite.courseKey];
      if (groupes != null && groupes.isNotEmpty) {
        if (preuveL0 == null) {
          sansPreuve++; // conservé, non renseigné, jamais supprimé
          continue;
        }
        final r = await raccorderPronosticsDepuisGroupesL0(
          identite: identite,
          groupes: groupes,
          preuveDefinitif: preuveL0,
          fournisseurDepot: fournisseurDepot,
        );
        marquees += r.marquees;
        dejaMarquees += r.dejaMarquees;
        indeterminees += r.identitesIndeterminables;
        conflits += r.conflits;
        continue;
      }

      // ── ③ AUCUNE ARRIVÉE CONNUE : rien n'est inventé, rien n'est supprimé.
      sansPreuve++;
    }
  }

  // Cause lisible, composée des deux motifs possibles — jamais inventée.
  String? motif() {
    final parties = <String>[];
    if (sansPreuve > 0) {
      parties.add('$sansPreuve course(s) sans preuve suffisante : conservées, '
          'resultat_officiel non renseigné');
    }
    if (conflits > 0) {
      parties.add('$conflits ligne(s) portaient un résultat DIFFÉRENT : '
          'conservé tel quel, non écrasé (§11)');
    }
    return parties.isEmpty ? null : parties.join(' ; ');
  }

  if (marquees > 0) {
    return RapportRaccordement(
      statut: StatutRaccordement.rattache,
      examinees: examinees,
      marquees: marquees,
      dejaMarquees: dejaMarquees,
      identitesIndeterminables: indeterminees,
      conflits: conflits,
      explication: motif(),
    );
  }
  return RapportRaccordement(
    statut: conflits > 0
        ? StatutRaccordement.contradictionConservee
        : dejaMarquees > 0
            ? StatutRaccordement.dejaRattache
            : StatutRaccordement.resultatNonEtabli,
    examinees: examinees,
    dejaMarquees: dejaMarquees,
    identitesIndeterminables: indeterminees,
    conflits: conflits,
    explication: motif(),
  );
}

Future<RapportRaccordement> raccordementHistorique({
  required DateTime dateDebut,
  required DateTime dateFin,
  int? numReunion,
  bool autoriserReseau = false,
  int maxJours = kMaxPronosticsAgeJours,
  Future<DepotConnaissances?> Function()? fournisseurDepot,
}) async {
  final debut = DateTime(dateDebut.year, dateDebut.month, dateDebut.day);
  final fin = DateTime(dateFin.year, dateFin.month, dateFin.day);

  if (fin.isBefore(debut)) {
    return const RapportRaccordement(
      statut: StatutRaccordement.identiteIndeterminable,
      explication: 'intervalle inversé : rien n\'est traité',
    );
  }
  final jours = fin.difference(debut).inDays + 1;
  if (jours > maxJours) {
    return RapportRaccordement(
      statut: StatutRaccordement.identiteIndeterminable,
      explication: 'intervalle de $jours jours supérieur à la borne '
          'de $maxJours : rien n\'est traité (aucun balayage intégral)',
    );
  }

  final DepotConnaissances? depot =
      fournisseurDepot != null ? await fournisseurDepot() : PontElo.instance.depotPourSauvegarde;
  if (depot == null) {
    return const RapportRaccordement(
      statut: StatutRaccordement.depotIndisponible,
      explication: 'dépôt SQLite non ouvert : rien n\'est traité',
    );
  }

  var examinees = 0;
  var marquees = 0;
  var dejaMarquees = 0;
  var indeterminees = 0;

  for (var i = 0; i < jours; i++) {
    final jour = debut.add(Duration(days: i));
    final dateTiret = '${jour.year.toString().padLeft(4, '0')}-'
        '${jour.month.toString().padLeft(2, '0')}-'
        '${jour.day.toString().padLeft(2, '0')}';

    final List<PronosticConserve> lignes;
    try {
      lignes = await depot.chargerPronosticsAvecEmpreinte(dateTiret);
    } catch (e) {
      return RapportRaccordement(
        statut: StatutRaccordement.erreur,
        examinees: examinees,
        marquees: marquees,
        dejaMarquees: dejaMarquees,
        identitesIndeterminables: indeterminees,
        explication: 'lecture du $dateTiret impossible : $e',
      );
    }

    // Les courses distinctes présentes CE jour-là, déduites du CONTENU.
    final Map<String, IdentiteCoursePmu> coursesDuJour =
        <String, IdentiteCoursePmu>{};
    for (final l in lignes) {
      final id = identiteDepuisContenu(l.contenu);
      if (id == null) continue;
      if (numReunion != null && id.numReunion != numReunion) continue;
      coursesDuJour[id.courseKey] = id;
    }

    for (final identite in coursesDuJour.values) {
      final rapport = await raccorderResultatOfficielCourse(
        identite: identite,
        autoriserReseau: autoriserReseau,
        fournisseurDepot: fournisseurDepot,
      );
      examinees += rapport.examinees;
      marquees += rapport.marquees;
      dejaMarquees += rapport.dejaMarquees;
      indeterminees += rapport.identitesIndeterminables;
    }
  }

  if (marquees > 0) {
    return RapportRaccordement(
      statut: StatutRaccordement.rattache,
      examinees: examinees,
      marquees: marquees,
      dejaMarquees: dejaMarquees,
      identitesIndeterminables: indeterminees,
    );
  }
  return RapportRaccordement(
    statut: dejaMarquees > 0
        ? StatutRaccordement.dejaRattache
        : StatutRaccordement.resultatNonEtabli,
    examinees: examinees,
    dejaMarquees: dejaMarquees,
    identitesIndeterminables: indeterminees,
  );
}
