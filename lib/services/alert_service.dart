import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'file_notifs_native.dart'; // ★ R21 §3 — propriétaire natif de la file
import 'ia_memory_service.dart';
// ★ §2/§3 — point d'entrée UNIQUE des consommateurs : il lit la décision
//   persistée à T0, et ne décide à l'instant que s'il n'y en a aucune.
import 'decision_persistee_course.dart' show deciderOuLire;
// ★ A6 : décision d'arrivée partagée (L0 prioritaire + contrôle d'appartenance).
// `arrivee_pmu_ordonnee.dart` n'est plus importé ici : la décision P5 ne
// consulte plus directement `analyserRapportsPmu` (mesuré : 0 occurrence).
import '../data/connaissances/_acquisition/acquisition_pmu.dart';
import 'arrivee_officielle_prioritaire.dart'; // ★ A6 : L0 prioritaire + appartenance
import 'arrivee_officielle_service.dart'; // ★ A6 : lecture L0 en RAM (copie profonde)
import 'zone_turf_service.dart';
import 'data_refresh_service.dart';
import '../models/zt_models.dart';
import '../providers/pmu_provider.dart';
import 'resultat_ecriture_gain.dart'; // ★ B1-T12 lot 2-C — issue des écritures
import '../utils/format_euros.dart';
// ★ BLOC 3 / LOT 2 — A05/A29 ; ★ A48 : autorité centralisée de concordance de
//   l'identité mémoire IA (`verifierCleMemoireIa`) — les cinq sites de lecture
//   et d'écriture y sont raccordés.
import '../utils/date_utils.dart'
    show
        jjmmaaaaDepuisDateStr,
        verifierCleMemoireIa,
        CleMemoireIa,
        identiteCourseDemontree,
        identiteDepuisCourseKey; // ★ MANDAT IDENTITE (§5.3) — résolution deep-link
import '../utils/type_pari_utils.dart'; // ★ A-0 — reconnaissance Gagnant+Placé
// ★ ÉTAPE 2 — référentiel central : reconnaissance EN LECTURE des types de
//   paris historiques. Module pur, sans état et sans import : aucune boucle
//   possible. Utilisé UNIQUEMENT par des getters dérivés de `TrackedCourse`.
import 'referentiel_paris_pmu.dart';
// ★ R10 : source UNIQUE du nombre de chevaux attendu. Fichier pur (0 import).
import 'gain_ticket_calculator.dart'
    show TypePariJoue, typePariDepuisLibelle, tailleCombinaisonAttendue, exigeOrdreExact;
// ★ LOT B-1 — types purs des gains PMU structurés (modèle jumeau de
//   `UserPrediction`). `gain_pmu_types.dart` n'importe que
//   `gain_ticket_calculator.dart` (0 import) : chaîne fermée, aucun cycle.
import 'gain_pmu_types.dart'
    show
        EtatGain,
        EtatTirelire,
        MotifNonDetermination,
        RapportAttribue;
// ★ B1-T12 / étape 1 (complément) — la copie déliée de `TrackedCourse` est
//   une EXTENSION déclarée dans ce fichier (classe `TrackedCourseCopy`), pas
//   une méthode de la classe. Sans cet import, `delierSuivi` ne compile pas :
//   mesuré — « The method 'copieDeliee' isn't defined for the type
//   'TrackedCourse' ». Cet import est le SEUL motif de la dépendance, et il
//   ne touche aucune logique de verdict de ce fichier.
import 'enregistreur_verdict_gain_suivi.dart' show TrackedCourseCopy;
// ★ R21 §15 — Mode Sommeil : logique pure de plage horaire + décision
//   report/abandon. Module sans état, sans dépendance, testé isolément.
import 'mode_sommeil.dart';
// ★ R21 §7 — file de notifications V2 (JSON par entrée, sans perte).
import 'notif_file_v2.dart';
// ★ R21 §ELO — surveillance des chevaux en progression ELO.
//   `surveillance_elo_criteres.dart` est du Dart pur (les trois seuils y sont
//   écrits UNE seule fois) et `surveillance_elo_service.dart` ne fait que
//   persister la liste. Aucun calcul ELO n'est touché : rien n'est importé
//   depuis `elo_service.dart`, donc aucun accès aux ratings ni aux formules.
import 'surveillance_elo_criteres.dart';
import 'surveillance_elo_service.dart';
// ★ CORRECTION 1 (mandat 22/12) — chaîne OFFICIELLE de résolution financière.
//   Aucun second moteur : on réutilise la récupération officielle déjà
//   existante (`obtenirResultatOfficiel`), l'identité de course du dépôt
//   (`IdentiteCoursePmu`) et l'écriture sécurisée du fournisseur
//   (`appliquerVerdictGainPredictionSecurise`). Aucune formule recopiée ici.
import 'branchement_verdict_course.dart'
    show
        construireResultatOfficiel,
        construireTicketPrediction,
        dateCourseDepuisDateStr;
import 'chaine_financiere_officielle.dart'
    show obtenirResultatOfficiel, RecuperationOfficielle;
// ★ MANDAT 23/12 — RÉSOLUTION AVANT ÉCRITURE. `resoudreGainTicketDepuisDonnees`
//   est le moteur B-3 officiel, déjà employé par la voie sécurisée du
//   fournisseur. On le réutilise ici pour CONNAÎTRE le verdict avant de décider
//   d'écrire : un verdict `nonDetermine` ne justifie AUCUNE écriture sur un
//   ticket vierge, sans quoi le ticket serait gravé et le rattrapage bloqué.
//   Le type du verdict reste INFÉRÉ : aucun nom du socle fermé n'est écrit ici.
import 'resolution_gain_ticket_pmu.dart'
    show ResultatOfficielCourse, resoudreGainTicketDepuisDonnees;
// ★ MANDAT 23/12 — CONDITION COMMUNE ET TYPÉE de reprise d'un ancien
//   `nonDetermine` (module PUR, sans I/O). Elle est la MÊME que celle du
//   parcours tardif : une seule règle, deux appelants.
import 'gains_tardifs_regles.dart' show repriseIndetermineEligible;
import 'pmu_api_service.dart' show PmuApiService;
import 'resultat_officiel_repository.dart' show IdentiteCoursePmu;

/// ═══════════════════════════════════════════════════════════════════════════
/// AlertService — Gestion complète des alertes Pronostic Hippique v3.0 (Lot 2)
///
/// NOUVEAUTÉS v3.0 :
///   ★ ajouterAlertNonPartant() : alerte push quand un cheval est retiré
///   ★ Notifications enrichies : arrivée officielle + gain/perte calculé
///   ★ signalerResultat() enrichi avec arriveeOfficielle + gainNet
///
/// Fonctionnement :
///   • Alertes in-app  : SnackBar / overlay (fonctionne toujours)
///   • Permissions     : demande automatique sur Android 13+
///   • Surveillance    : timer périodique qui vérifie les paris suivis
///
/// Types d'alertes :
///   - courseImminente   : course dans < X min
///   - courseCommence    : course démarre maintenant
///   - courseEnCours     : course en cours (rappel)
///   - resultatsGagnant  : pari gagné 🎉
///   - resultatsNon      : pari perdu
///   - rappelMise        : rappel de miser avant le départ
/// ═══════════════════════════════════════════════════════════════════════════

// ─── Types d'alertes ─────────────────────────────────────────────────────────
enum AlertType {
  courseImminente,
  courseCommence,
  courseEnCours,
  resultatsGagnant,
  resultatsPerdant,
  rappelMise,
  conseilIA,     // ★ v10.23 : cours entrant dans les critères Conseils IA
  derniereChance,// ★ v10.24 : 30min avant départ, pas encore misé
  gainTardif,    // ★ CHANTIER 2/3 : gain officiel PMU arrivé après coup
  progressionElo,// ★ R21 §ELO : cheval surveillé partant d'une course
}

extension AlertTypeExt on AlertType {
  String get label {
    switch (this) {
      case AlertType.courseImminente:  return '⏰ Course imminente';
      case AlertType.courseCommence:   return '🏇 Départ !';
      case AlertType.courseEnCours:    return '🔴 En cours';
      case AlertType.resultatsGagnant: return '🎉 Paris gagnant !';
      case AlertType.resultatsPerdant: return '😔 Paris perdu';
      case AlertType.rappelMise:       return '💰 Rappel de mise';
      case AlertType.conseilIA:        return '🎯 Conseil IA';
      case AlertType.derniereChance:   return '⏰ Dernière chance';
      case AlertType.gainTardif:       return '🏆 Gain officiel disponible';
      case AlertType.progressionElo:   return '📈 ELO en progression';
    }
  }

  Color get color {
    switch (this) {
      case AlertType.courseImminente:  return const Color(0xFFFFB74D);
      case AlertType.courseCommence:   return const Color(0xFF4CAF7D);
      case AlertType.courseEnCours:    return const Color(0xFF64B5F6);
      case AlertType.resultatsGagnant: return const Color(0xFFFFD700);
      case AlertType.resultatsPerdant: return const Color(0xFFEF5350);
      case AlertType.rappelMise:       return const Color(0xFFFF9800);
      case AlertType.conseilIA:        return const Color(0xFF4CAF7D);
      case AlertType.derniereChance:   return const Color(0xFFFF6F00);
      case AlertType.gainTardif:       return const Color(0xFFFFD700);
      case AlertType.progressionElo:   return const Color(0xFF7E57C2);
    }
  }

  IconData get icon {
    switch (this) {
      case AlertType.courseImminente:  return Icons.timer;
      case AlertType.courseCommence:   return Icons.flag;
      case AlertType.courseEnCours:    return Icons.radio_button_checked;
      case AlertType.resultatsGagnant: return Icons.emoji_events;
      case AlertType.resultatsPerdant: return Icons.sentiment_dissatisfied;
      case AlertType.rappelMise:       return Icons.payments;
      case AlertType.conseilIA:        return Icons.stars;
      case AlertType.derniereChance:   return Icons.alarm;
      case AlertType.gainTardif:       return Icons.emoji_events;
      case AlertType.progressionElo:   return Icons.trending_up;
    }
  }
}

// ─── Modèle d'une alerte ─────────────────────────────────────────────────────
class AppAlert {
  final String id;
  final AlertType type;
  final String titre;
  final String message;
  final DateTime timestamp;
  bool isRead;
  // ★ Lien vers la course pour navigation depuis l'historique
  final int? numReunion;
  final int? numCourse;
  final String? dateStrCourse; // format 'YYYYMMDD' pour l'API PMU
  /// ★ MANDAT IDENTITE (§5.2) — JOUR OFFICIEL DU PROGRAMME (`JJMMAAAA`),
  ///   écrit SEULEMENT lorsqu'il est établi, lu de manière tolérante.
  ///
  /// Pourquoi un champ distinct : `dateStrCourse` est bâti, dans plusieurs
  /// producteurs historiques, sur l'INSTANT DE DÉPART (`heureDepart`). Une
  /// course du programme du 27 partant le 28 à 00h15 y figure au 28 — une
  /// date bien formée qui n'est PAS une preuve d'identité. Ce champ-ci porte la
  /// seule date PROUVÉE.
  ///   • absent ⇒ comportement historique intact, aucune réinterprétation des
  ///     anciennes notifications, aucune clé stockée modifiée ;
  ///   • présent ⇒ identité officielle utilisable pour un rapprochement.
  final String? jourProgramme;
  /// Clé durable EXISTANTE du suivi émetteur ; null si alerte de course/globale
  /// ou historique sans liaison. Ne sert ni au calcul ni à la déduplication.
  final String? storageKeySuivi;
  final DateTime? heureDepart;  // heure réelle de la course (pour affichage)

  /// ★ BLOC 3 / LOT 4 — A31 : PROVENANCE de l'alerte (événement d'origine),
  /// ou `null` si elle n'est pas déclarée.
  ///
  /// PORTÉE EXACTE : ce champ ne sert QU'À la décision de l'ultime contrôle
  /// avant émission (`AlertConfig` désactivé après mise en file) et à la
  /// transport de la provenance dans la file V2 (champ `src`). Il ne modifie
  /// AUCUNE règle métier : aucun seuil, aucun poids, aucun critère IA, aucun
  /// identifiant, aucune déduplication.
  ///
  /// POURQUOI IL EST NÉCESSAIRE : `CatNotif.depart10` est un CANAL, pas un
  /// ÉVÉNEMENT — elle reçoit `courseCommence` et les deux producteurs
  /// `rappelMise` (confirmation de suivi, rappel quotidien). Sans provenance,
  /// « raccorder le réglage correspondant » serait une devinette.
  ///
  /// RÉTROCOMPATIBILITÉ : `toJson` n'écrit la clé QUE si elle est non nulle
  /// (même contrat que `jourProgramme` / `priseEnCharge`) — le cas historique
  /// reste donc IDENTIQUE au caractère près, et `fromJson` d'une ancienne
  /// sauvegarde rend `null`.
  // ★ R21 tour 19 (§2/§3) — ÉTAT DE PRISE EN CHARGE, DISTINCT DE L'ENREGISTREMENT.
  //
  //   SÉMANTIQUE, EXACTEMENT CE QUE LE SYSTÈME PEUT GARANTIR. Ce champ ne dit
  //   PAS que l'utilisateur a reçu, vu ou entendu la notification : le canal
  //   natif ne le sait pas. `NotificationManager.notify()` rend la main sans
  //   confirmer l'affichage, et un mode Ne pas déranger peut tout supprimer.
  //   Il dit une chose plus faible, mais VRAIE et vérifiable :
  //
  //       « au moins une voie de remise a PRIS EN CHARGE cette notification »
  //
  //   c'est-à-dire, dans les termes exacts de `_sendNativeNotification` :
  //   émission native confirmée (`reponse == true`) OU entrée réellement
  //   persistée dans la file que le Worker lit.
  //
  //   ⚠️ POURQUOI LE DÉFAUT EST `true`, ET NON `false` — CHOIX MESURÉ.
  //
  //     Un défaut `false` paraît plus prudent, et il est FAUX. `_addAlert`
  //     insère l'alerte puis persiste AVANT que le verdict natif ne soit connu.
  //     Un export, une sauvegarde ou un arrêt pris dans cette fenêtre capture
  //     alors une alerte NON consolidée. Après restauration, `_load()` ne
  //     consolide pas son identifiant, donc la réémission n'est plus dédupliquée :
  //     c'est un DOUBLON. Mesuré : `f6` P5.7 « après restauration, relancer
  //     l'émission ne crée AUCUN doublon » → `Expected: <1> / Actual: <2>`.
  //     C'est exactement la fenêtre que `cedfcf6` avait fermée, et que le
  //     défaut `false` rouvrait.
  //
  //     Le défaut `true` rétablit l'état d'avant ce tour : une alerte
  //     ENREGISTRÉE est réputée consommée. Seul un ÉCHEC AVÉRÉ — quand
  //     `_sendNativeNotification` a rendu `false`, c'est-à-dire quand NI le
  //     canal NI la file n'ont pris la notification en charge — rétrograde le
  //     champ. C'est l'exception, explicitement constatée, jamais une supposition.
  //
  //     Le compromis est donc le même que celui assumé par `cedfcf6` : dans le
  //     doute (processus tué avant le verdict), on préfère un doublon possible
  //     à une perte certaine. Choix réparable contre choix irréparable.
  //
  //   COMPATIBILITÉ AVEC LES ANCIENNES DONNÉES :
  //     • sauvegarde antérieure au champ → clé absente → `fromJson` rend `true`,
  //       ce qui est l'état normal décrit ci-dessus. Aucune réémission en masse.
  //     • sauvegarde nouvelle lue par une version antérieure : `toJson` n'écrit
  //       la clé QUE si elle vaut `false`, donc dans le cas normal le JSON est
  //       IDENTIQUE à l'ancien format. Rien à ignorer, rien à migrer.
  bool priseEnCharge;

  /// ★ A31 — voir la déclaration sur `heureDepart` pour la portée exacte.
  final String? provenance;


  AppAlert({
    required this.id,
    required this.type,
    required this.titre,
    required this.message,
    required this.timestamp,
    this.isRead = false,
    this.numReunion,
    this.numCourse,
    this.dateStrCourse,
    this.jourProgramme,
    this.storageKeySuivi,
    this.heureDepart,
    this.priseEnCharge = true,
    this.provenance,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type.index,
    'titre': titre,
    'message': message,
    'timestamp': timestamp.toIso8601String(),
    'isRead': isRead,
    'numReunion': numReunion,
    'numCourse': numCourse,
    'dateStrCourse': dateStrCourse,
    // ⚠️ ÉCRIT SEULEMENT QUAND IL PORTE UNE INFORMATION (même contrat que
    //    `priseEnCharge` : le cas historique reste IDENTIQUE au caractère près,
    //    donc aucune version antérieure n'a rien à ignorer).
    if (jourProgramme != null) 'jourProgramme': jourProgramme,
    if (storageKeySuivi != null) 'storageKeySuivi': storageKeySuivi,
    'heureDepart': heureDepart?.toIso8601String(),
    // ★ A31 — ÉCRIT SEULEMENT QUAND IL PORTE UNE INFORMATION (même contrat
    //   que `jourProgramme` / `priseEnCharge`).
    if (provenance != null) 'provenance': provenance,
    // ⚠️ ÉCRIT SEULEMENT QUAND IL PORTE UNE INFORMATION.
    //   Le cas normal (alerte prise en charge) est CELUI D'AVANT : le champ
    //   n'existe pas dans le JSON. Conséquence mesurée et voulue — un export
    //   pris dans la fenêtre asynchrone reste LISIBLE et cohérent, et une
    //   version antérieure de l'application n'a strictement rien à ignorer.
    if (!priseEnCharge) 'priseEnCharge': false,
  };

  factory AppAlert.fromJson(Map<String, dynamic> j) => AppAlert(
    id: j['id'] as String,
    type: AlertType.values[j['type'] as int],
    titre: j['titre'] as String,
    message: j['message'] as String,
    timestamp: DateTime.parse(j['timestamp'] as String),
    isRead: j['isRead'] as bool? ?? false,
    numReunion: j['numReunion'] as int?,
    numCourse: j['numCourse'] as int?,
    dateStrCourse: j['dateStrCourse'] as String?,
    jourProgramme: j['jourProgramme'] as String?,
    storageKeySuivi: j['storageKeySuivi'] is String
        ? j['storageKeySuivi'] as String
        : null,
    heureDepart: j['heureDepart'] != null
        ? DateTime.tryParse(j['heureDepart'] as String)
        : null,
    // ⚠️ `?? true` — VOIR LA JUSTIFICATION COMPLÈTE SUR LE CHAMP : la clé
    //    n'est écrite que lorsqu'elle vaut `false` (échec avéré), donc son
    //    absence signifie « cas normal », c'est-à-dire prise en charge.
    priseEnCharge: j['priseEnCharge'] as bool? ?? true,
    provenance: j['provenance'] is String ? j['provenance'] as String : null,
  );
}

// ─── Périmètre de surveillance des alertes ────────────────────────────────────
// ★ MANDAT IDENTITE (§5.3) — CIBLE RÉSOLUE D'UN DEEP-LINK.
//
// [storageKey] non nul ⇒ le ticket à cibler est DÉMONTRÉ (identifiant durable
// exact, ou identité officielle unique). `null` avec [ouvrirSuivi] vrai ⇒
// ouvrir l'onglet Suivi sans sélection arbitraire (aucun ticket ou plusieurs).
// `ouvrirSuivi` faux ⇒ aucune cible démontrée : ouvrir Mes Paris sans scroll.
// [ticketExclusif] interdit toute substitution par une course ou un autre
// pari. [autoriseRepliCourse] n'est vrai que pour une véritable alerte de
// course à l'identité démontrée. [idTicketGain] n'est renseigné que si la
// provenance de l'alerte gainTardif est cohérente ; ce champ autorise une
// recherche du seul pari durable même si son suivi temporaire a disparu.
class CibleDeepLink {
  final String? storageKey;
  final bool ouvrirSuivi;
  final String motif;
  final bool ticketExclusif;
  final bool autoriseRepliCourse;
  final String? idTicketGain;

  const CibleDeepLink({
    this.storageKey,
    required this.ouvrirSuivi,
    required this.motif,
    this.ticketExclusif = false,
    this.autoriseRepliCourse = false,
    this.idTicketGain,
  });

  @override
  String toString() =>
      'CibleDeepLink(storageKey: $storageKey, ouvrirSuivi: $ouvrirSuivi, '
      'motif: $motif, ticketExclusif: $ticketExclusif, '
      'autoriseRepliCourse: $autoriseRepliCourse, '
      'idTicketGain: $idTicketGain)';
}

enum AlertScope {
  toutesLesCourses,
  coursesFavoris,
  coursesSuivies,
}

// ★ v10.16 : Extension conservée pour l'affichage UI (label, icon, color, description)
extension AlertScopeExt on AlertScope {
  String get label {
    switch (this) {
      case AlertScope.toutesLesCourses: return 'Toutes les courses';
      case AlertScope.coursesFavoris:   return 'Courses en favoris';
      case AlertScope.coursesSuivies:   return 'Courses suivies';
    }
  }

  String get description {
    switch (this) {
      case AlertScope.toutesLesCourses: return 'Alertes pour toutes les courses du suivi';
      case AlertScope.coursesFavoris:   return 'Alertes uniquement pour vos ★ favoris';
      case AlertScope.coursesSuivies:   return 'Alertes uniquement pour vos paris validés';
    }
  }

  IconData get icon {
    switch (this) {
      case AlertScope.toutesLesCourses: return Icons.notifications_active;
      case AlertScope.coursesFavoris:   return Icons.star;
      case AlertScope.coursesSuivies:   return Icons.bookmark;
    }
  }

  Color get color {
    switch (this) {
      case AlertScope.toutesLesCourses: return const Color(0xFF64B5F6);
      case AlertScope.coursesFavoris:   return const Color(0xFFFFD700);
      case AlertScope.coursesSuivies:   return const Color(0xFF4CAF7D);
    }
  }
}

// ─── Configuration des alertes ────────────────────────────────────────────────
class AlertConfig {
  final bool activerCourseImminente;   // X min avant
  final bool activerCourseCommence;    // au départ
  final bool activerCourseEnCours;     // pendant la course
  final bool activerResultats;         // résultat final
  final bool activerRappelMise;        // rappel de miser
  final int minutesAvantDepart;        // 5, 10, 15, 30 min
  final bool vibrationsActivees;       // vibration pour les alertes
  final bool sonsActives;              // son pour les alertes importantes
  // ★ v10.16 : 3 flags indépendants (multi-sélection) — remplace scopeAlerte
  final bool scopeToutes;    // toutes les courses du suivi
  final bool scopeFavoris;   // courses marquées ★ favori
  final bool scopeSuivies;   // courses avec un pari engagé (mise > 0)
  // ★ v10.23 : Alerte Conseil IA — notif quand une course entre dans les critères
  final bool activerConseilIA;
  // ★ v10.24 : Alerte Cote qui chute — notif si cote baisse ≥ 20% en 1h
  final bool activerCoteChute;
  // ★ v10.24 : Alerte Dernière chance — notif 30min avant départ si pas encore misé
  final bool activerDerniereChance;
  // ★ v10.24 : Rappel quotidien à heure fixe
  final bool activerRappelQuotidien;
  final int rappelHeure;    // 0-23
  final int rappelMinute;   // 0-59
  // ★ R21 §ELO — réglage DÉDIÉ à la surveillance ELO.
  //
  //  ⚠️ MESURE PRÉALABLE : aucun réglage ELO n'existait dans `AlertConfig`
  //     (recherche `activerElo|notifElo|notificationsElo` dans `lib/` : zéro
  //     occurrence). Il n'y avait donc AUCUN réglage ELO existant à respecter,
  //     contrairement à ce que la consigne supposait.
  //
  //  Choix retenu, et sa justification : `true` par défaut, comme les autres
  //  alertes d'information de l'application (`activerConseilIA`,
  //  `activerDerniereChance`). Le critère est une information de course, pas
  //  un rappel personnel : le désactiver par défaut reviendrait à livrer une
  //  fonctionnalité muette. Ce défaut est SIGNALÉ dans le rapport comme
  //  décision à valider, et il est modifiable par l'utilisateur.
  //
  //  `fromJson` utilise `?? true` : un réglage ABSENT (ancienne sauvegarde)
  //  prend ce défaut. Aucune donnée existante n'est réécrite ni perdue.
  final bool activerProgressionElo;

  const AlertConfig({
    this.activerCourseImminente  = true,
    this.activerCourseCommence   = true,
    this.activerCourseEnCours    = false,
    this.activerResultats        = true,
    this.activerRappelMise       = true,
    this.minutesAvantDepart      = 15,
    this.vibrationsActivees      = true,
    this.sonsActives             = true,
    this.scopeToutes             = true,
    this.scopeFavoris            = false,
    this.scopeSuivies            = false,
    this.activerConseilIA        = true,
    this.activerCoteChute        = true,   // ★ v10.24 : activé par défaut
    this.activerDerniereChance   = true,   // ★ v10.24 : activé par défaut
    this.activerRappelQuotidien  = false,  // ★ v10.24 : désactivé par défaut
    this.rappelHeure             = 9,      // 9h00 par défaut
    this.rappelMinute            = 0,
    this.activerProgressionElo   = true,   // ★ R21 §ELO
  });

  static const AlertConfig defaut = AlertConfig();

  Map<String, dynamic> toJson() => {
    'courseImminente':  activerCourseImminente,
    'courseCommence':   activerCourseCommence,
    'courseEnCours':    activerCourseEnCours,
    'resultats':        activerResultats,
    'rappelMise':       activerRappelMise,
    'minutesAvant':     minutesAvantDepart,
    'vibrations':       vibrationsActivees,
    'sons':             sonsActives,
    // ★ v10.16 : 3 flags indépendants
    'scopeToutes':      scopeToutes,
    'scopeFavoris':     scopeFavoris,
    'scopeSuivies':     scopeSuivies,
    'activerConseilIA':       activerConseilIA,
    'activerCoteChute':       activerCoteChute,
    'activerDerniereChance':  activerDerniereChance,
    'activerRappelQuotidien': activerRappelQuotidien,
    'rappelHeure':            rappelHeure,
    'rappelMinute':           rappelMinute,
    'activerProgressionElo':  activerProgressionElo,  // ★ R21 §ELO
  };

  /// ★ BLOC 3 / LOT 4 — A31 : lecture TOLÉRANTE PAR CHAMP, alignée sur
  /// `AlertConfigNative` (Kotlin).
  ///
  /// DÉFAUT MESURÉ AVANT CORRECTION (31/12/2026, corpus `corpus_alert_config`)
  ///   `j['x'] as bool? ?? défaut` ne couvre QUE la clé ABSENTE. Un TYPE
  ///   INADÉQUAT (`"true"`, `3.7`, `1`, `{}`, `[]`) LÈVE `_TypeError` ;
  ///   l'exception remontait jusqu'au `catch` de `_load()`, et TOUTE la
  ///   configuration retombait alors sur `AlertConfig.defaut` — y compris les
  ///   réglages parfaitement valides que l'utilisateur avait choisis.
  ///   Mesuré : 8 des 20 cas du corpus ; le cas
  ///   `{"rappelMise":1,"resultats":false,"rappelHeure":7}` perdait
  ///   `resultats=false` et `rappelHeure=7`.
  ///
  /// APRÈS : seul le champ fautif prend son défaut ; tous les autres sont
  ///   restitués tels quels. C'est la règle déjà appliquée côté Kotlin.
  ///
  /// CE QUI N'EST PAS FAIT, VOLONTAIREMENT
  ///   • AUCUNE écriture : une valeur corrompue n'est ni « réparée » ni
  ///     effacée du disque par la lecture (le texte reste tel quel et sera
  ///     relu à l'identique au démarrage suivant) ;
  ///   • AUCUNE valeur n'est CONVERTIE : `"true"` n'est pas un booléen,
  ///     `3.7` n'est pas un entier (`as bool?` / `as int?` le refusaient
  ///     déjà) — donc aucune origine n'est inventée ;
  ///   • les champs du PÉRIMÈTRE gardent leur migration d'origine
  ///     (`scopeToutes` présent seul décide du branchement, sinon l'ancien
  ///     index `scopeAlerte` 0/1/2 est migré et borné).
  static bool _luBool(Object? v, bool defaut) => v is bool ? v : defaut;

  static int _luInt(Object? v, int defaut) => v is int ? v : defaut;

  /// Décode le TEXTE BRUT de la clé ; rend `null` s'il n'est pas un OBJET
  /// JSON (texte non JSON, tableau, nombre, `null`). Dans ce cas il n'y a
  /// aucun champ à préserver : l'appelant retombe sur `AlertConfig.defaut`.
  static Map<String, dynamic>? decoderObjet(String? brut) {
    if (brut == null) return null;
    try {
      final Object? d = json.decode(brut);
      return d is Map<String, dynamic> ? d : null;
    } catch (_) {
      return null;
    }
  }

  factory AlertConfig.fromJson(Map<String, dynamic> j) {
    // ★ v10.16 : migration rétrocompatible depuis l'ancien scopeAlerte (index)
    bool defToutes = true, defFavoris = false, defSuivies = false;
    if (j.containsKey('scopeToutes')) {
      // Nouveau format v10.16
      defToutes   = _luBool(j['scopeToutes'],  true);
      defFavoris  = _luBool(j['scopeFavoris'], false);
      defSuivies  = _luBool(j['scopeSuivies'], false);
    } else if (j.containsKey('scopeAlerte')) {
      // Ancien format : migrer l'index vers les flags
      final idx = _luInt(j['scopeAlerte'], 0).clamp(0, 2);
      defToutes  = idx == 0;
      defFavoris = idx == 1;
      defSuivies = idx == 2;
    }
    return AlertConfig(
      activerCourseImminente: _luBool(j['courseImminente'], true),
      activerCourseCommence:  _luBool(j['courseCommence'],  true),
      activerCourseEnCours:   _luBool(j['courseEnCours'],   false),
      activerResultats:       _luBool(j['resultats'],       true),
      activerRappelMise:      _luBool(j['rappelMise'],      true),
      minutesAvantDepart:     _luInt(j['minutesAvant'],     15),
      vibrationsActivees:     _luBool(j['vibrations'],      true),
      sonsActives:            _luBool(j['sons'],            true),
      scopeToutes:            defToutes,
      scopeFavoris:           defFavoris,
      scopeSuivies:           defSuivies,
      activerConseilIA:       _luBool(j['activerConseilIA'],       true),
      activerCoteChute:       _luBool(j['activerCoteChute'],       true),
      activerDerniereChance:  _luBool(j['activerDerniereChance'],  true),
      activerRappelQuotidien: _luBool(j['activerRappelQuotidien'], false),
      rappelHeure:            _luInt(j['rappelHeure'],            9),
      rappelMinute:           _luInt(j['rappelMinute'],           0),
      activerProgressionElo:  _luBool(j['activerProgressionElo'],  true),
    );
  }

  AlertConfig copyWith({
    bool? activerCourseImminente,
    bool? activerCourseCommence,
    bool? activerCourseEnCours,
    bool? activerResultats,
    bool? activerRappelMise,
    int?  minutesAvantDepart,
    bool? vibrationsActivees,
    bool? sonsActives,
    bool? scopeToutes,
    bool? scopeFavoris,
    bool? scopeSuivies,
    bool? activerConseilIA,
    bool? activerCoteChute,
    bool? activerDerniereChance,
    bool? activerRappelQuotidien,
    int?  rappelHeure,
    int?  rappelMinute,
    bool? activerProgressionElo,
  }) => AlertConfig(
    activerCourseImminente:  activerCourseImminente  ?? this.activerCourseImminente,
    activerCourseCommence:   activerCourseCommence   ?? this.activerCourseCommence,
    activerCourseEnCours:    activerCourseEnCours    ?? this.activerCourseEnCours,
    activerResultats:        activerResultats        ?? this.activerResultats,
    activerRappelMise:       activerRappelMise       ?? this.activerRappelMise,
    minutesAvantDepart:      minutesAvantDepart      ?? this.minutesAvantDepart,
    vibrationsActivees:      vibrationsActivees      ?? this.vibrationsActivees,
    sonsActives:             sonsActives             ?? this.sonsActives,
    scopeToutes:             scopeToutes             ?? this.scopeToutes,
    scopeFavoris:            scopeFavoris            ?? this.scopeFavoris,
    scopeSuivies:            scopeSuivies            ?? this.scopeSuivies,
    activerConseilIA:        activerConseilIA        ?? this.activerConseilIA,
    activerCoteChute:        activerCoteChute        ?? this.activerCoteChute,
    activerDerniereChance:   activerDerniereChance   ?? this.activerDerniereChance,
    activerRappelQuotidien:  activerRappelQuotidien  ?? this.activerRappelQuotidien,
    rappelHeure:             rappelHeure             ?? this.rappelHeure,
    rappelMinute:            rappelMinute            ?? this.rappelMinute,
    activerProgressionElo:   activerProgressionElo   ?? this.activerProgressionElo,
  );
}

// ─── État des permissions ────────────────────────────────────────────────────
enum NotificationPermissionStatus {
  notChecked,
  granted,
  denied,
  permanentlyDenied,
}

// ─── Service principal ────────────────────────────────────────────────────────
class AlertService extends ChangeNotifier {
  static final AlertService _instance = AlertService._();
  static AlertService get instance => _instance;
  AlertService._();

  // Référence au PmuProvider pour mettre à jour isCorrect automatiquement
  // Initialisée depuis main.dart après le build du contexte
  PmuProvider? _pmuProvider;
  void setPmuProvider(PmuProvider p) { _pmuProvider = p; }

  // ★ R21 §3 — callback `setCotesChuteCallback` SUPPRIMÉ : il n'alimentait
  //   que `verifierCotesChute()`, elle-même supprimée.

  // ★ v10.24 : Timer dédié pour le rappel quotidien à heure fixe
  Timer? _rappelTimer;

  static const String _configKey       = 'alert_config_v2';
  static const String _alertsKey       = 'alert_history_v1';
  static const String _trackedKey      = 'tracked_courses_v1';
  // ★ Clé pour les favoris non pariés — lue par HippiqueWorker (Kotlin)
  // Format : liste JSON de {numR, numC, nomCourse, hippodrome, scoreIA, dejaParI}
  static const String _favoritesKey    = 'hippique_favorites_v1';
  // ★ Clé publique — utilisée par favori_button.dart et mes_paris_screen.dart
  static const String favoritesKey     = _favoritesKey;
  static const String _sentIdsKey      = 'alert_sent_ids_v1';      // ← persistance anti-doublons
  static const String _resultatsKey    = 'alert_resultats_verifies_v1'; // ← persistance résultats
  // ★ R21 §1 — `_coteChuteKey = 'alert_cote_chute_notifies_v1'` SUPPRIMÉE.
  //   Autorisation explicite : la clé ne servait qu'à l'anti-doublon de la
  //   famille « cote qui chute », elle-même supprimée en §3. Son producteur
  //   (`_coteChuteNotifies.add(...)`) a disparu avec `verifierCotesChute()` :
  //   la liste restante était condamnée à ne plus jamais recevoir d'entrée.

  AlertConfig _config = AlertConfig.defaut;
  final List<AppAlert> _alerts = [];
  // Courses suivies : key = "R${numR}C${numC}", value = DateHeure départ
  final Map<String, TrackedCourse> _trackedCourses = {};
  // ─────────────────────────────────────────────────────────────────────────
  //  ★ B1-T12 / étape 1 (complément) — GÉNÉRATEUR D'IDENTIFIANTS UNIQUES
  // ─────────────────────────────────────────────────────────────────────────
  //
  //  DÉFAUT MESURÉ AVANT D'ÉCRIRE : `UserPrediction.id` et la `storageKey`
  //  étaient fabriqués à partir de `DateTime.now().millisecondsSinceEpoch`.
  //  Deux tickets créés dans la MÊME milliseconde recevaient donc le même
  //  identifiant. Conséquence sur `UserPrediction` (identité de première
  //  classe — 5 usages de production : `validatePrediction`, `updateMise`,
  //  `enregistrerDividendePmu`, `appliquerVerdictGainPrediction` via
  //  `indexWhere((p) => p.id == id)`, et `removePrediction` via `removeWhere`) :
  //  un gain saisi pour l'un s'appliquait au PREMIER trouvé, et une
  //  suppression en emportait DEUX. C'est la confusion de gains interdite.
  //
  //  POURQUOI LE COMPTEUR PROPOSÉ N'EST PAS RETENU : un compteur incrémental
  //  doit, au redémarrage, retrouver sa dernière valeur. Or les tickets
  //  purgés au chargement (`_load`, purge > 24 h et clés sans date) ne sont
  //  plus lisibles : le compteur redémarrerait plus bas et RÉÉMETTRAIT des
  //  identifiants déjà utilisés — exactement la collision qu'on veut éviter.
  //  Il ne garantirait donc pas l'unicité « y compris après redémarrage ».
  //
  //  SOLUTION RETENUE — unicité SANS ÉTAT, donc valable à travers les
  //  redémarrages : horodatage en RÉSOLUTION DE LA MICROSECONDE (`microsecondsSinceEpoch`,
  //  1 000 fois plus fine) + désambiguïsation par compteur MONOTONE EN MÉMOIRE
  //  qui n'est JAMAIS persisté et ne conditionne pas l'unicité de la première
  //  occurrence. Deux tickets consécutifs ne peuvent donc pas partager un
  //  identifiant, et aucun état survivant n'est nécessaire.
  //
  //  GARANTIE ANTI-ÉCRASEMENT, structurelle et non probabiliste : avant de
  //  publier un identifiant, on vérifie qu'il n'existe NI dans le store de
  //  suivi (`_trackedCourses`) NI dans la réserve des identifiants de profil.
  //  Si l'un des deux le détient, on passe au candidat suivant. Aucun suivi
  //  existant ne peut être écrasé, aucun profil ne peut être confondu.
  // ─────────────────────────────────────────────────────────────────────────

  /// Dernier horodatage distribué. `0` = jamais utilisé dans ce processus.
  /// ⚠️ VOLONTAIREMENT NON PERSISTÉ : il ne sert qu'à garantir que deux
  /// appels consécutifs du même processus ne rendent pas la même valeur.
  int _dernierHorodatageIdentifiant = 0;

  /// Désambiguïsation monotone du dernier horodatage distribué.
  int _compteurIdentifiant = 0;

  /// Identifiants de profil déjà distribués mais peut-être pas encore
  /// enregistrés (la création fait deux écritures distinctes, non
  /// transactionnelles). Réserve **en mémoire uniquement**, jamais écrite
  /// sur disque, donc elle ne peut pas grossir indéfiniment.
  final Set<String> _idsPredictionReserves = {};
  /// IDs de profil connus par l'appelant (`PmuProvider.predictions`), mis à
  /// jour à chaque publication. Rend la transaction de `bet_bottom_sheet`
  /// **rejouable** et donc vérifiable en test : la seconde écriture peut
  /// échouer puis être retentée avec exactement le même identifiant.
  final Set<String> _idsProfilConnus = {};

  /// Source de l'horodatage des identifiants.
  ///
  /// ⚠️ POINT D'INJECTION POUR LES TESTS — ajouté parce qu'une GARDE
  /// INATTEIGNABLE N'EST PAS UNE GARDE PROUVÉE. Mesuré : avec l'horloge
  /// réelle, la monotonie rend le repli « candidat déjà pris » pratiquement
  /// inaccessible, donc son test ne pouvait pas échouer — et une mutation
  /// qui supprimait ce repli n'était détectée par AUCUN test. Exposer
  /// l'horloge permet de FORCER un candidat déjà occupé et de vérifier que
  /// le repli fonctionne réellement. En production, la valeur reste
  /// `DateTime.now().microsecondsSinceEpoch` : comportement inchangé.
  int Function() sourceHorodatageIdentifiant =
      () => DateTime.now().microsecondsSinceEpoch;

  /// Déclare les IDs de profil actuellement connus de l'appelant.
  ///
  /// Sans effet sur l'unicité (qui est garantie sans état) : c'est une
  /// information de vérification, pour le repli anti-écrasement et pour
  /// permettre une reprise après échec de la seconde écriture.
  void declarerIdsProfil(Iterable<String> ids) {
    _idsProfilConnus
      ..clear()
      ..addAll(ids);
  }

  /// Fabrique le candidat proposé à partir de l'horodatage courant.
  ///
  /// ⚠️ POINT D'INJECTION POUR LES TESTS, ET RAISON MESURÉE DE SON EMPLACEMENT :
  /// ma première tentative exposait l'HORLOGE. Elle ne prouvait rien — deux
  /// mutations successives supprimant le repli anti-écrasement n'étaient
  /// détectées par AUCUN test, parce que la monotonie changeait la valeur
  /// avant que la garde ne soit consultée. Exposer la FABRIQUE DU CANDIDAT
  /// cible la garde elle-même, sans court-circuiter la procédure.
  ///
  /// En production, c'est la construction exacte d'origine. Le repli
  /// anti-écrasement, lui, reste TOUJOURS dans la boucle et ne peut pas être
  /// neutralisé par un test.
  String Function(String baseKey, int horodatage, int compteur) fabriqueCandidat =
      (baseKey, horodatage, compteur) =>
          '${baseKey}_$horodatage${compteur == 0 ? '' : '-$compteur'}';

  /// Publie un identifiant de ticket UNIQUE, pour le suivi ET le profil.
  ///
  /// [baseKey] doit être la clé de base `R<n>C<n>_<ddmmyyyy>` : elle est
  /// conservée EN PRÉFIXE à l'identique, car deux mécanismes existants en
  /// dépendent — `estDejaEnSuivi` (`k == baseKey || k.startsWith('${baseKey}_')`)
  /// et la purge au chargement (`RegExp(r'R\d+C\d+_\d{8}')` sur la clé).
  ///
  /// Synchrone À DESSEIN : le seul appelant (`bet_bottom_sheet._valider`)
  /// l'est, et le générateur ne doit rien attendre pour rester atomique du
  /// point de vue de l'appelant.
  String genererIdentifiantTicket(String baseKey, {Set<String>? idsProfil}) {
    final reserve = idsProfil ?? const <String>{};
    String candidat;
    // Borne de sécurité : chaque tour consomme un horodatage PLUS GRAND, donc
    // le repli progresse toujours. Sans cette borne, une source d'horodatage
    // figée (test, horloge gelée) ferait tourner la boucle sans fin.
    var tours = 0;
    do {
      if (tours++ > 100000) {
        throw StateError(
            'genererIdentifiantTicket : impossible de publier un identifiant '
            'unique après $tours tentatives (base « $baseKey »)');
      }
      final maintenant = sourceHorodatageIdentifiant();
      if (maintenant > _dernierHorodatageIdentifiant) {
        _dernierHorodatageIdentifiant = maintenant;
        _compteurIdentifiant = 0;
      } else {
        // Horloge revenue en arrière, ou même microseconde : on force la
        // monotonie. L'identifiant reste unique même si l'horloge régresse.
        _dernierHorodatageIdentifiant += 1;
        _compteurIdentifiant += 1;
      }
      candidat = fabriqueCandidat(
          baseKey, _dernierHorodatageIdentifiant, _compteurIdentifiant);
    } while (_trackedCourses.containsKey(candidat) ||
        _idsPredictionReserves.contains(candidat) ||
        _idsProfilConnus.contains(candidat) ||
        reserve.contains(candidat));

    _idsPredictionReserves.add(candidat);
    _idsProfilConnus.add(candidat);
    return candidat;
  }

  /// Libère un identifiant de profil réservé mais finalement NON enregistré.
  ///
  /// Appelé quand la seconde écriture (profil) échoue : sans libération, la
  /// réserve grossirait à chaque échec. Un identifiant libéré n'est PAS
  /// réutilisé, il redevient simplement candidat-vérifiable comme les autres.
  void libererIdentifiantTicket(String id) {
    _idsPredictionReserves.remove(id);
  }

  /// Alertes déjà envoyées pour éviter les doublons
  final Set<String> _sentAlertIds = {};

  // ★ R21 tour 19 (§2/§4) — RÉSERVATION TEMPORAIRE, SÉPARÉE DE LA CONFIRMATION.
  //
  //   LES TROIS RESPONSABILITÉS QUE `_alerts` PORTAIT SEUL, DÉSORMAIS SÉPARÉES :
  //     1. HISTORIQUE ........... `_alerts` — ce que l'utilisateur consulte.
  //     2. RÉSERVATION .......... `_reservations` (ce champ) — « un appel est
  //                               en cours sur cet identifiant ».
  //     3. CONFIRMATION DURABLE . `_sentAlertIds` + `_alerts[].priseEnCharge`
  //                               — « la notification a été prise en charge ».
  //
  //   ⚠️ POURQUOI LA RÉSERVATION NE DOIT **PAS** ÊTRE PERSISTÉE. C'est le point
  //      que les tentatives précédentes ont manqué, et il se démontre :
  //      persister une réservation, c'est écrire sur le disque « identifiant
  //      consommé » AVANT de savoir si quoi que ce soit portera la notification.
  //      Une interruption brutale dans cette fenêtre (processus tué entre le
  //      `_save()` et le verdict natif) laisse sur le disque un identifiant
  //      consommé pour une notification JAMAIS remise. Au redémarrage suivant,
  //      la nouvelle tentative est refusée comme doublon : la notification est
  //      PERDUE DÉFINITIVEMENT. C'est la perte silencieuse du §2, et elle est
  //      inatteignable si la réservation ne vit qu'en mémoire — un processus
  //      mort emporte sa mémoire, donc la réservation disparaît avec lui, et la
  //      notification redevient éligible. Exactement le comportement voulu.
  //
  //      Corollaire assumé, et il est le bon : après une interruption brutale,
  //      la notification peut être réémise. C'est préférable à une perte, et
  //      c'est la seule des deux issues que ce champ permet de choisir. Aucune
  //      atomicité entre la mémoire Dart et le disque Android n'est revendiquée
  //      ici : on choisit simplement l'erreur réparable (doublon possible) plutôt
  //      que l'erreur irréparable (perte certaine).
  //
  //   PORTÉE : uniquement consulté par `_addAlert`. Aucun autre consommateur,
  //   aucune sérialisation, aucun export, aucune migration.
  final Set<String> _reservations = {};

  // ══════════════════════════════════════════════════════════════════════════
  //  ★ ARB-45 (§1/§2/§3) — REGISTRE DES ÉMISSIONS RÉELLEMENT EN VOL
  //
  //  DÉFAUT MESURÉ, 3/3 reproductible (diagnostic instrumenté) :
  //
  //      DIAG A-1 -> resultats=[true, false] nbSentIds=0
  //      DIAG A-1 -> identifiants consommés : []
  //      DIAG A-2 apres attente -> nbSentIds=2
  //      DIAG A-2 contenu=[elo::ALPHA|...::R1C1, elo::BETA|...::R1C2]
  //
  //  L'identifiant ALPHA (celui du test A-1) atterrit PENDANT l'attente de
  //  A-2 et s'ajoute à son comptage : « 2 » est la mesure de DEUX opérations
  //  distinctes. Une opération née avant un remplacement d'état pouvait donc
  //  modifier l'état neuf APRÈS coup.
  //
  //  ⚠️ POURQUOI `_ecrituresEnCours` N'EST PAS RÉUTILISÉ ICI (§2 : « si leur
  //     contrat le permet » — il ne le permet pas, et c'est démontrable).
  //
  //     Le drain du reset (l.4527) attend TOUTES les futures du registre.
  //     Or la chaîne d'émission contient `invokeMethod('showNotification')`,
  //     que ce fichier documente LUI-MÊME comme échappant à la barrière :
  //     « R-11 ne peut pas être totalement fermé : MethodChannel
  //     .invokeMethod('showNotification') dans [_sendNativeNotification] n'est
  //     pas une écriture SharedPreferences et échappe à la barrière »
  //     (l.4504-4507). Enregistrer cette chaîne dans `_ecrituresEnCours`
  //     ferait donc attendre le reset sur un appel natif dont la durée ne
  //     dépend pas de Dart : c'est exactement l'interblocage qu'ARB-45 §2
  //     interdit d'introduire, et la contre-épreuve D-1 le rendrait infini.
  //
  //     Ce registre n'est DONC PAS un mécanisme de coordination concurrent
  //     redondant : il ne sert jamais à ATTENDRE avant d'agir. Le reset ne
  //     l'attend pas (aucun interblocage) ; il sert à (a) savoir ce qui est
  //     RÉELLEMENT en vol, (b) offrir une attente de test qui ne simule rien,
  //     (c) garantir qu'une continuation née dans un état révolu ne touche
  //     plus l'état neuf grâce à [_generationEtat].
  final Set<Future<void>> _emissionsEnVol = <Future<void>>{};

  /// ★ MANDAT CORRECTIF (§3) — RÉCUPÉRATIONS DE RÉSULTAT RÉELLEMENT EN VOL.
  ///
  /// Même rôle et même contrat que [_emissionsEnVol] : une BARRIÈRE
  /// D'OBSERVATION, jamais un mécanisme de décision.
  ///   • aucune coordination : la production ne l'attend jamais ;
  ///   • aucune décision métier : rien n'y est consommé, rien n'y est simulé ;
  ///   • elle sert uniquement à remplacer, dans les témoins, une attente
  ///     ARBITRAIRE de durée (« 4 secondes ») par une attente d'ÉVÉNEMENT :
  ///     « la récupération du résultat de CETTE course est terminée ».
  ///
  /// Le mandat §3 impose une attente déterministe : une durée fixe ne
  /// démontre rien (une écriture peut survenir après, ou n'être jamais
  /// tentée). `_fetchResultatAuto` est lancé par `unawaited(...)`
  /// (l.4078) : son achèvement doit donc être observable ailleurs.
  final Set<Future<void>> _resultatsEnVol = <Future<void>>{};

  /// ★ MANDAT CORRECTIF (§3) — ATTEND L'ACHÈVEMENT DES RÉCUPÉRATIONS DE
  /// RÉSULTAT RÉELLEMENT EN VOL.
  ///
  /// Boucle unique, même forme que `attendreEmissionsEnVolPourTest` : la
  /// complétion d'un future et le retrait du registre (`whenComplete`) sont
  /// deux événements distincts, un `Future.wait` unique pourrait donc rendre
  /// la main avant le retrait. On reboucle jusqu'à ce que le registre soit
  /// vide ET que plus aucune continuation ne soit en attente.
  ///
  /// Aucun `Future.delayed`, aucun vidage de collection, aucune simulation :
  /// si la récupération n'a jamais été lancée, la méthode rend la main
  /// immédiatement (et l'absence d'écriture est alors MESURABLE, ce que
  /// l'attente arbitraire rendait indiscernable d'une lenteur).
  @visibleForTesting
  Future<void> attendreResultatsEnVolPourTest() async {
    while (_resultatsEnVol.isNotEmpty) {
      final enVol = List<Future<void>>.from(_resultatsEnVol);
      try {
        await Future.wait(enVol);
      } catch (_) {
        // `_fetchResultatAuto` ne rend jamais de future en erreur (son `try`
        // couvre tout le corps) ; ce rattrapage est une ceinture.
      }
      // Laisse tourner les continuations (`whenComplete`) avant de
      // recontrôler : sinon la boucle peut sortir sur un registre encore
      // peuplé.
      await Future<void>.delayed(Duration.zero);
    }
  }

  /// ★ ARB-45 §2 — IDENTITÉ DE L'ÉTAT DE RÉFÉRENCE.
  ///
  /// Incrémenté à chaque remplacement de l'état de référence : reset complet
  /// réussi ET restauration (`recharger()`). Une continuation capture cette
  /// valeur à sa NAISSANCE (synchronement, avant tout `await`) et la compare
  /// au moment d'atterrir. Si elles diffèrent, l'état sur lequel elle allait
  /// écrire n'existe plus : elle libère sa réservation et n'écrit RIEN — ni
  /// RAM (`_sentAlertIds`, `priseEnCharge`) ni disque (`_save()`).
  ///
  /// ⚠️ Ce n'est pas un verrou : rien n'attend dessus, donc aucun interblocage.
  ///    C'est une ESTAMPILLE d'identité, la même idée que `_generationCache`
  ///    pour les écritures, mais sur un axe distinct : `_generationCache`
  ///    n'est incrémenté que par le reset, or la restauration doit aussi
  ///    invalider les continuations (ARB-45 §3).
  int _generationEtat = 0;

  /// ★ ARB-45 §4 — NOMBRE DE RÉSERVATIONS VIVANTES. Diagnostic seul.
  ///
  /// La lecture est en LECTURE SEULE et ne modifie rien. Elle existe parce
  /// qu'un compteur de consommation (`nbSentIdsPourTest`) ne dit pas si une
  /// réservation fantôme subsiste : sans cette mesure, l'exigence « aucune
  /// réservation fantôme après reset » ne serait pas vérifiable.
  @visibleForTesting
  int get nbReservationsPourDiag => _reservations.length;

  // ──────────────────────────────────────────────────────────────────────────
  //  ★ ARB-45 §4 — COMPTEURS DE DIAGNOSTIC DES CINQ ISSUES
  //
  //  Le §4 exige de ne pas confondre cinq états. Deux d'entre eux sont déjà
  //  observables sans champ nouveau — « écriture en cours » par
  //  [nbEcrituresEnCours], « écriture échouée » par [derniereErreurEcriture] —
  //  mais les trois autres ne l'étaient pas :
  //
  //    • ÉMISSION ACCEPTÉE ......... `_addAlert` a rendu `true`. Ce n'est PAS
  //                                  une consommation : à cet instant rien
  //                                  n'est consommé, et c'est voulu (R21).
  //    • CONSOMMATION DURABLE ...... le stockage a CONFIRMÉ l'écriture. C'est
  //      CONFIRMÉE                   la seule preuve acceptable — « une RAM
  //                                  correcte avec un disque vide » est
  //                                  explicitement disqualifiée par le §4.
  //    • CONTINUATION OBSOLÈTE ..... la garde d'état a refusé d'écrire parce
  //                                  que l'état de référence a été remplacé.
  //
  //  Ces compteurs ne modifient AUCUNE décision : ils n'observent que des
  //  branches déjà existantes. Aucun chemin de production ne les lit.
  // ──────────────────────────────────────────────────────────────────────────
  int _diagEmissionsAcceptees = 0;
  int _diagConsommationsConfirmees = 0;
  int _diagEcrituresEchouees = 0;
  int _diagContinuationsObsoletes = 0;

  /// ★ ARB-45 §4 — INSTANTANÉ DES CINQ ISSUES, EN LECTURE SEULE.
  ///
  /// « Écriture en cours » réutilise le registre existant
  /// ([nbEcrituresEnCours]) au lieu d'un compteur parallèle : c'est la même
  /// grandeur, et deux compteurs pour un même fait seraient une redondance
  /// capable de diverger.
  @visibleForTesting
  Map<String, int> get etatsEmissionPourDiag => Map<String, int>.unmodifiable(
        <String, int>{
          'emissionsAcceptees': _diagEmissionsAcceptees,
          'emissionsEnVol': _emissionsEnVol.length,
          'ecrituresEnCours': _ecrituresEnCours.length,
          'consommationsConfirmees': _diagConsommationsConfirmees,
          'ecrituresEchouees': _diagEcrituresEchouees,
          'continuationsObsoletes': _diagContinuationsObsoletes,
          'reservations': _reservations.length,
        },
      );

  /// ★ ARB-45 §4 — DÉCLENCHE UNE ÉCRITURE ET REND SA FUTURE SANS L'ATTENDRE.
  ///
  /// Permet de mesurer, de façon SYNCHRONE, que l'écriture est ENREGISTRÉE
  /// avant sa première suspension : juste après cet appel, sans aucun `await`,
  /// [nbEcrituresEnCours] doit déjà valoir 1. Avant la correction, il valait 0
  /// — l'écriture était engagée mais invisible du registre.
  ///
  /// Réutilise `_save()` : aucune écriture nouvelle, aucun chemin parallèle.
  @visibleForTesting
  Future<bool> declencherEcriturePourTest() => _save();

  /// Courses dont le résultat a déjà été récupéré automatiquement
  ///
  /// ★ MANDAT 23/12 — CE SET NE CONTIENT PLUS QUE DES TRAITEMENTS
  ///   **EFFECTIVEMENT TERMINÉS**, ET RIEN D'AUTRE.
  ///
  ///   ── DÉFAUT MESURÉ (témoin K-5 du mandat2212_c1_contre_epreuves) ────────
  ///   La clé était posée AVANT la récupération, puis conservée dès que le
  ///   traitement n'avait pas rendu la main par une erreur. Une arrivée
  ///   PROVISOIRE (`arriveeDefinitive: false`) traversait donc tout le chemin
  ///   sans écrire (correctement : aucune perte n'est prononcée), mais en
  ///   LAISSANT LA CLÉ EN PLACE. Résultat mesuré : `etatGain = null` puis plus
  ///   AUCUNE sollicitation — la course devenue définitive dix secondes plus
  ///   tard n'était plus jamais interrogée dans le même processus. Le
  ///   rattrapage était consommé par une tentative infructueuse.
  ///
  ///   ── LES TROIS ÉTATS, DÉSORMAIS SÉPARÉS ────────────────────────────────
  ///     ① EN COURS    → `_resultatsEnCours` (RAM seule, jamais persisté) :
  ///                     interdit deux sollicitations simultanées de la même
  ///                     course, sans rien décider pour l'avenir.
  ///     ② PROVISOIRE  → la clé N'EST PAS dans `_resultatsVerifies`. Elle est
  ///                     retirée à la sortie, donc une sollicitation ultérieure
  ///                     reste possible. Aucune écriture financière n'a eu lieu,
  ///                     aucune notification n'a été émise : rien n'est consommé.
  ///     ③ TERMINÉ     → seul ce cas ajoute la clé, et la persiste par `_save()`.
  ///                     C'est la course dont le résultat DÉFINITIF a été traité.
  ///
  ///   ⚠️ `remove` sur une clé absente est un non-op : les points de retrait
  ///      existants (échec réseau, arrivée absente, ex æquo, exception)
  ///      conservent exactement leur effet — rendre la course réinterrogeable.
  final Set<String> _resultatsVerifies = {};

  /// ★ MANDAT 23/12 — Courses dont la récupération est EN COURS.
  ///
  /// Protection de CONCURRENCE uniquement : la clé est posée avant le premier
  /// `await` et retirée dans un `whenComplete`. Elle n'est JAMAIS persistée et
  /// ne dit RIEN de l'issue : une tentative infructueuse ou provisoire ne
  /// consomme donc plus la possibilité de récupérer le résultat.
  final Set<String> _resultatsEnCours = {};
  // ★ Tracking DQ : statuts PMU connus par courseKey pour ne notifier qu'une fois
  // Clé : courseKey, Valeur : set des numéros déjà identifiés comme DQ/RETRAIT
  final Map<String, Set<int>> _disqDetectes = {};
  // ★ Clé de re-analyse en cours pour éviter les appels simultanés
  final Set<String> _reanalyseEnCours = {};
  Timer? _watchdogTimer;

  // ══════════════════════════════════════════════════════════════════════════
  //  ★ B5c — Barrière d'écriture unifiée
  //
  //  Le reset complet efface les clés du disque. Sans barrière, une écriture
  //  déjà engagée peut se terminer APRÈS l'effacement et recréer les clés
  //  avec les anciennes données : c'est le défaut B5c, variante 5.
  //
  //  Le service possède HUIT chemins d'écriture SharedPreferences :
  //    1. _save()                                  (6 clés)
  //    2. _sendNativeNotification()                (file de notifications)
  //    3. ajouterFavoriPourWorker()                (hippique_favorites_v1)
  //    4. marquerFavoriCommeParI()                 (hippique_favorites_v1)
  //    5. nettoyerFavorisObsoletes()               (hippique_favorites_v1)
  //    6. _sauvegarderConseilIANotifies()          (conseil_ia_notifies_v1)
  //    7. _resetConseilIANotifiesIfNewDay()        (_date + liste, en un bloc)
  //    8. verifierCoursesConseilIA()               (conseil_ia_resume_date)
  //
  //  Les huit passent OBLIGATOIREMENT par [_ecrireProtege], seul point
  //  d'enregistrement dans [_ecrituresEnCours].
  // ══════════════════════════════════════════════════════════════════════════

  /// Barrière temporelle : vraie du début du reset à la fin de l'effacement.
  bool _resetEnCours = false;

  /// Verrou définitif : ne redescend jamais. Couvre les écritures dont le
  /// `SharedPreferences.getInstance()` se résout APRÈS la libération de
  /// [_resetEnCours] dans le `finally` du reset.
  int _generationCache = 0;

  /// Registre des écritures RÉELLEMENT EXÉCUTANTES (contrôle 2 franchi, action
  /// en cours ou sur le point de démarrer). C'est le SEUL ensemble que le drain
  /// du reset attend.
  final Set<Future<bool>> _ecrituresEnCours = <Future<bool>>{};

  /// ★ ARB-45 §2 (complément) — REGISTRE DES ÉCRITURES NÉES MAIS PAS ENCORE
  /// EXÉCUTANTES : elles existent, elles sont engagées, et elles sont
  /// suspendues sur `SharedPreferences.getInstance()` — donc EN DEÇÀ du
  /// contrôle 2.
  ///
  /// POURQUOI DEUX REGISTRES, ET POURQUOI CE N'EST PAS UNE REDONDANCE.
  ///
  ///   Le défaut mesuré était l'inverse : ces écritures n'étaient dans AUCUN
  ///   registre, donc invisibles de tout observateur.
  ///
  ///   Les mettre dans [_ecrituresEnCours] ferme la fenêtre d'observation mais
  ///   CRÉE UN INTERBLOCAGE, mesuré 2/2 sur `v25_b5c_mutations_garde_ordre_test`
  ///   (V25-M3) : le drain du reset attend alors une écriture suspendue dans
  ///   `getInstance()`, qui ne peut reprendre qu'une fois le reset terminé. Le
  ///   §3 du complément l'interdit explicitement.
  ///
  ///   La distinction est donc la même que celle exigée pour les émissions
  ///   natives : « écriture ENGAGÉE mais pas encore exécutante » n'est pas
  ///   « écriture EXÉCUTANTE ». Une écriture de cet ensemble ne peut pas
  ///   écrire : elle sera refusée par le contrôle 2 (reset en cours, ou
  ///   génération changée) au moment où elle reprendra. Le drain n'a donc rien
  ///   à attendre d'elle, et l'attendre serait précisément le blocage à éviter.
  ///
  ///   En revanche elle est VISIBLE — c'est ce que le complément demande :
  ///   [nbEcrituresEnCours] compte les deux ensembles, donc plus aucun
  ///   observateur ne peut conclure « plus rien en vol » à tort.
  final Set<Future<bool>> _ecrituresEnAttente = <Future<bool>>{};

  /// Diagnostic : nombre d'écritures encore en vol, TOUTES phases confondues.
  ///
  /// Miroir de `CoteTrackerService.nbEcrituresEnCours`, étendu depuis ARB-45 :
  /// une écriture née mais suspendue dans `getInstance()` est EN VOL, même si
  /// elle n'est pas encore exécutante. C'est exactement la confusion que le
  /// complément demande de rendre impossible.
  int get nbEcrituresEnCours =>
      _ecrituresEnCours.length + _ecrituresEnAttente.length;

  /// ★ ARB-45 §4 — Nombre d'écritures engagées mais pas encore exécutantes.
  /// Permet de distinguer « née et suspendue » de « en train d'écrire ».
  int get nbEcrituresEnAttentePourDiag => _ecrituresEnAttente.length;

  /// ★ ARB-45 §4 — Nombre d'écritures RÉELLEMENT exécutantes (contrôle 2
  /// franchi). C'est exactement ce que le drain du reset attend.
  int get nbEcrituresExecutantesPourDiag => _ecrituresEnCours.length;

  /// ★ B5c — Instantané des courses déjà connues au moment du dernier reset.
  ///
  /// Capturé AVANT le drain, donc sur le cache `_coursesMatchingConseils`
  /// d'entrée. Consommé une seule fois par clé (via `remove`).
  /// Il empêche de rejouer une rafale d'alertes « conseil IA » sur des courses
  /// que l'utilisateur voyait déjà, tout en laissant passer les courses
  /// réellement nouvelles.
  ///
  /// ⚠️ R-21 (limite assumée) : cet instantané vit en RAM et disparaît au
  ///    redémarrage. Après un reset suivi d'une relance AVANT tout refresh,
  ///    le premier refresh notifie une fois chaque course du jour encore dans
  ///    les critères. Ce ne sont pas d'anciennes alertes (les jours précédents
  ///    ne sont plus dans le cache), et aucune donnée ne survit au reset.
  ///    Rendre cet instantané persistant contredirait la décision de vidage.
  Set<String> _conseilIASilencieux = <String>{};

  // État des permissions de notification
  NotificationPermissionStatus _permissionStatus = NotificationPermissionStatus.notChecked;

  AlertConfig get config => _config;
  List<AppAlert> get alerts => List.unmodifiable(_alerts.reversed);

  // ★ MANDAT CORRECTIF R2 (§2.2) — ACCÈS EN LECTURE SEULE À L'ESTAMPE D'ÉTAT.
  //
  //   Déplacer une annonce APRÈS un `await` (le recalcul IA) expose à un
  //   reset / rechargement survenu pendant l'attente : une notification
  //   « née » dans l'ancien état ne doit pas être réémise dans le nouveau.
  //   Ces deux accès réutilisent l'estampille DÉJÀ incrémentée par le reset
  //   et par `recharger()` et le verrou DÉJÀ contrôlé dans `_addAlert`.
  //   Aucun nouveau compteur, aucune nouvelle barrière.
  int get generationEtatPourEmission => _generationEtat;

  bool generationEtatAutoriseEmission(int generation) =>
      !_resetEnCours && generation == _generationEtat;
  int get unreadCount => _alerts.where((a) => !a.isRead).length;
  Map<String, TrackedCourse> get trackedCourses => Map.unmodifiable(_trackedCourses);

  /// Retourne les numéros des chevaux DQ/retirés détectés pour une course.
  /// [courseKey] : clé de la course (ex: "R1C3")
  /// Retourne une liste vide si aucun DQ détecté.
  List<int> disqPourCourse(String courseKey) {
    return (_disqDetectes[courseKey] ?? {}).toList()..sort();
  }

  /// Numéros DQ/retirés d'une course désignée par son identité OFFICIELLE
  /// (jour du programme + n° réunion + n° course).
  ///
  /// ★ MANDAT IDENTITE (§6) — `_disqDetectes` est écrit sous la clé datée
  ///   par le JOUR DU PROGRAMME. Lire avec `TrackedCourse.key` quand
  ///   `jourProgramme` est inconnu fabriquerait une clé depuis `heureDepart`
  ///   et pourrait rencontrer l'entrée d'une AUTRE course de mêmes R/C.
  ///   Ici, jour non établi ⇒ aucune lecture : liste vide, jamais une
  ///   identification par ressemblance.
  List<int> disqPourCourseIdentite({
    required int numReunion,
    required int numCourse,
    required String? jourProgramme,
  }) {
    final jp = jjmmaaaaDepuisDateStr(jourProgramme);
    if (jp == null) return const <int>[];
    final cle = 'R${numReunion}C${numCourse}_$jp';
    return (_disqDetectes[cle] ?? {}).toList()..sort();
  }
  // ★ MANDAT CORRECTIF R1 (§1.4) — RÉSOLUTION DE PROVENANCE STRICTE D'UN
  //   DEEP-LINK / D'UN TAP D'ALERTE.
  //
  //   Le payload natif (`courseKey` = `alert.id`) porte un IDENTIFIANT
  //   D'ALERTE, pas une identité officielle de course. Trois éléments sont
  //   distingués et jamais confondus :
  //     (a) l'ID d'alerte, conservé exactement (anti-doublon) ;
  //     (b) la clé durable du suivi / l'ID durable du pari, conservé exactement ;
  //     (c) l'identité officielle : jour du programme + réunion + course.
  //
  //   DÉFAUT MESURÉ AVANT CORRECTION : un identifiant composé
  //   `'${storageKey}_imminent'` (ou `_encours`, `_depart_…`, `_resultat`,
  //   `_disq_final`, `_added_`, `_result_`) n'égalait aucune `storageKey` ; la
  //   résolution passait alors par `identiteDepuisCourseKey(brut)`, qui TOLÈRE
  //   un suffixe et lit la date DANS LA CLÉ. Cette date peut provenir d'une clé
  //   historique (jour civil du départ) et n'est PAS une preuve officielle :
  //   un tap sur la notification du ticket A pouvait ouvrir le ticket B de
  //   mêmes R/C dont le jour officiel coïncidait.
  //
  //   Ici : aucune date n'est jamais lue dans un ID de notification. Seules
  //   les métadonnées officielles de l'alerte exacte, ou une liaison durable
  //   EXACTE à un suivi dont le jour officiel est établi, autorisent une cible.
  //   Un suffixe non reconnu ne vaut pas preuve ; une absence de preuve rend
  //   simplement une navigation générale, sans rien détruire.

  // Formats historiques réellement émis par les producteurs de suivi.
  // Le groupe 1 est la clé d'origine, PAS le jour officiel du programme.
  static final RegExp _idSuiviCompose = RegExp(
    r'^(.+)_(?:imminent|encours|depart_[0-9]{3,6}|'
    r'[0-9]{6,8}_(?:resultat|disq_final))$',
  );
  static final RegExp _idIndividuelAncienSansLien = RegExp(
    r'_(?:added|result)_[0-9]{6,8}$',
  );
  static final RegExp _idCourseCanonique = RegExp(
    r'^R[0-9]+C[0-9]+_(?:[0-9]{8}|[0-9]{4}-[0-9]{2}-[0-9]{2})$',
  );
  static final RegExp _idAlerteDeCourse = RegExp(
    r'^(R[0-9]+C[0-9]+_(?:[0-9]{8}|[0-9]{4}-[0-9]{2}-[0-9]{2}))'
    r'_(?:np_[0-9]+(?:_[0-9]+)*|disq_[0-9]+(?:_[0-9]+)*|'
    r'retrait_[0-9]+(?:_[0-9]+)*|reanalyse)$',
  );

  bool _accordAlerteSuivi(AppAlert? a, TrackedCourse tc) {
    final jour = jjmmaaaaDepuisDateStr(tc.jourProgramme);
    if (jour == null) return false;
    if (a == null) return true;
    if (a.numReunion != null && a.numReunion != tc.numReunion) return false;
    if (a.numCourse != null && a.numCourse != tc.numCourse) return false;
    // Un jour historique absent n'est pas inventé : le lien EXACT à un
    // suivi dont le jour officiel est établi est une preuve indépendante.
    if (a.jourProgramme != null &&
        jjmmaaaaDepuisDateStr(a.jourProgramme) != jour) {
      return false;
    }
    return true;
  }

  CibleDeepLink _cibleIdentiteOfficielle({
    required int numR,
    required int numC,
    required String jour,
    bool autoriseRepliCourse = false,
  }) {
    final correspondants = <String>[];
    for (final e in _trackedCourses.entries) {
      final tc = e.value;
      if (identiteCourseDemontree(
        numReunionTicket: tc.numReunion,
        numCourseTicket: tc.numCourse,
        jourProgrammeTicket: tc.jourProgramme,
        codeReunionCourse: 'R$numR',
        numCourseCourse: numC,
        jourProgrammeCourse: jour,
      )) {
        correspondants.add(e.key);
      }
    }
    return CibleDeepLink(
      storageKey: correspondants.length == 1
          ? correspondants.single
          : null,
      ouvrirSuivi: correspondants.isNotEmpty,
      motif: correspondants.length == 1
          ? 'identité officielle, suivi unique'
          : 'identité officielle, sans sélection individuelle',
      autoriseRepliCourse: autoriseRepliCourse,
    );
  }

  CibleDeepLink resoudreCibleDeepLink(
    String payload, {
    bool depuisNotification = false,
    AppAlert? alerte,
  }) {
    final brut = payload.trim();
    CibleDeepLink refus(String motif, {bool individuel = false}) =>
        CibleDeepLink(
          ouvrirSuivi: false,
          motif: motif,
          ticketExclusif: individuel,
        );

    if (brut.isEmpty) return refus('payload vide');
    final enHistorique = _alerts.where((a) => a.id == brut).toList();
    if (enHistorique.length > 1) {
      return refus('alerte ambiguë', individuel: true);
    }
    if (alerte != null && alerte.id != brut) {
      return refus('alerte contradictoire', individuel: true);
    }
    final AppAlert? a = alerte ??
        (enHistorique.isEmpty ? null : enHistorique.single);
    // Si une alerte est fournie ET existe en historique, les champs de
    // provenance doivent rester cohérents. Ne jamais choisir arbitrairement.
    if (alerte != null && enHistorique.isNotEmpty) {
      final h = enHistorique.single;
      if (h.type != alerte.type ||
          h.storageKeySuivi != alerte.storageKeySuivi ||
          h.numReunion != alerte.numReunion ||
          h.numCourse != alerte.numCourse ||
          h.jourProgramme != alerte.jourProgramme) {
        return refus('métadonnées d’alerte contradictoires',
            individuel: true);
      }
    }

    // Gain tardif : l'id durable du pari est sa provenance exclusive.
    const gainPrefix = 'gainTardif_';
    if (brut.startsWith(gainPrefix) || a?.type == AlertType.gainTardif) {
      if (!brut.startsWith(gainPrefix) ||
          (a != null && a.type != AlertType.gainTardif)) {
        return refus('gain tardif sans lien exact', individuel: true);
      }
      final id = brut.substring(gainPrefix.length);
      if (id.isEmpty || a?.storageKeySuivi != null) {
        return refus('gain tardif sans provenance cohérente',
            individuel: true);
      }
      final suivis = _trackedCourses.entries.where(
        (e) => e.value.idTicketLie == id,
      ).toList();
      if (suivis.length != 1 ||
          !_accordAlerteSuivi(a, suivis.single.value)) {
        // Le suivi peut avoir disparu : autoriser uniquement la recherche
        // du pari durable exact dans le profil, PAS une recherche de course.
        return CibleDeepLink(
          ouvrirSuivi: false,
          motif: 'pas de suivi certain pour ce gain',
          ticketExclusif: true,
          idTicketGain: id,
        );
      }
      return CibleDeepLink(
        storageKey: suivis.single.key,
        ouvrirSuivi: true,
        motif: 'gain tardif, lien durable exact',
        ticketExclusif: true,
        idTicketGain: id,
      );
    }

    final compose = _idSuiviCompose.firstMatch(brut);
    final lienExplicite = a?.storageKeySuivi;
    if (lienExplicite != null ||
        compose != null ||
        _idIndividuelAncienSansLien.hasMatch(brut)) {
      final lienHistorique = compose?.group(1);
      // Seules les familles de producteurs inventoriées sont individuelles.
      if (lienExplicite != null && compose == null &&
          !_idIndividuelAncienSansLien.hasMatch(brut)) {
        return refus('liaison portée par un type d’ID inconnu',
            individuel: true);
      }
      if (lienExplicite != null && lienHistorique != null &&
          lienExplicite != lienHistorique) {
        return refus('liaison explicite et ID composé contradictoires',
            individuel: true);
      }
      final cle = lienExplicite ?? lienHistorique;
      // Les _added_/_result_ historiques sans référence durable exacte
      // ne désignent pas un pari. Ne jamais retomber sur R/C/jour.
      final suivis = _trackedCourses.entries.where((e) =>
          cle != null && cle.isNotEmpty &&
          e.key == cle && e.value.storageKey == cle).toList();
      if (suivis.length != 1 ||
          !_accordAlerteSuivi(a, suivis.single.value)) {
        return refus('ticket de cette alerte absent ou indéterminé',
            individuel: true);
      }
      return CibleDeepLink(
        storageKey: suivis.single.key,
        ouvrirSuivi: true,
        motif: 'ticket de l’alerte démontré par liaison durable',
        ticketExclusif: true,
      );
    }

    // Un identifiant durable brut EXACT (contrat antérieur A48-S).
    final exacts = _trackedCourses.entries.where(
      (e) => e.key == brut && e.value.storageKey == brut,
    ).toList();
    if (exacts.isNotEmpty) {
      if (exacts.length != 1 || !_accordAlerteSuivi(a, exacts.single.value)) {
        return refus('suivi exact mais identité non établie',
            individuel: true);
      }
      return CibleDeepLink(
        storageKey: exacts.single.key,
        ouvrirSuivi: true,
        motif: 'liaison durable exacte',
        ticketExclusif: true,
      );
    }

    // Une notification de COURSE est résolue sur ses métadonnées réelles,
    // lues depuis l'alerte exacte. L'ID seul ne suffit pas.
    if (a != null) {
      final jr = jjmmaaaaDepuisDateStr(a.jourProgramme);
      final nr = a.numReunion;
      final nc = a.numCourse;
      if (jr == null || nr == null || nc == null || nr <= 0 || nc <= 0) {
        return refus('alerte sans identité officielle établie');
      }
      final m = _idAlerteDeCourse.firstMatch(brut);
      if (m != null) {
        // Ici le préfixe est produit par une source officielle de course.
        // Il faut encore le confronter aux métadonnées, jamais s'y fier seul.
        final ident = identiteDepuisCourseKey(m.group(1)!);
        if (ident == null || ident.jour != jr ||
            ident.numReunion != nr || ident.numCourse != nc) {
          return refus('identité de l’alerte de course contradictoire');
        }
      } else {
        // Familles non individuelles dont le jour peut être absent dans
        // l'ancienne version : si absent le garde ci-dessus a déjà refusé.
        // Leur nom ou date historique n'est jamais utilisé comme preuve.
        final estFamilleCourse =
            a.type == AlertType.conseilIA ||
            a.type == AlertType.derniereChance ||
            a.type == AlertType.progressionElo;
        if (!estFamilleCourse) {
          return refus('provenance de l’alerte non démontrée');
        }
      }
      return _cibleIdentiteOfficielle(
        numR: nr, numC: nc, jour: jr, autoriseRepliCourse: true,
      );
    }

    // Contrat A48-S : uniquement une identité officielle CANONIQUE fournie
    // par un appelant de course connu, JAMAIS par le canal des notifications.
    if (!depuisNotification && _idCourseCanonique.hasMatch(brut)) {
      final ident = identiteDepuisCourseKey(brut);
      if (ident != null && ident.jour != null) {
        return _cibleIdentiteOfficielle(
          numR: ident.numReunion,
          numC: ident.numCourse,
          jour: ident.jour!,
        );
      }
    }
    return refus('aucune provenance officielle démontrée');
  }

  NotificationPermissionStatus get permissionStatus => _permissionStatus;
  bool get hasNotificationPermission => _permissionStatus == NotificationPermissionStatus.granted;

  // ── Initialisation ────────────────────────────────────────────────────────

  static Future<void> init() async {
    await _instance._load();
    _instance._startWatchdog();
  }

  /// Recharge toutes les données AlertService depuis SharedPreferences.
  /// Appelé après une restauration backup pour activer immédiatement
  /// les données restaurées sans redémarrer l'application.
  Future<void> recharger() async {
    // ★ ARB-45 §2/§3 — LA RESTAURATION REMPLACE L'ÉTAT DE RÉFÉRENCE.
    //
    //   Sans cette ligne, une émission née AVANT la restauration atterrissait
    //   APRÈS `_load()` et réécrivait `_sentAlertIds` — que `_load()` vient
    //   précisément de REMPLACER par le contenu restauré. La déduplication de
    //   l'état restauré se retrouvait donc polluée par un identifiant de
    //   l'état antérieur, et le `_save()` de la continuation persistait cette
    //   pollution : c'est le contrat du §2 (« ne doit pas pouvoir modifier
    //   tardivement le nouvel état RAM ou persistant »).
    //
    //   ⚠️ Les réservations encore VIVANTES sont PRÉSERVÉES : `_load()` ne
    //   touche pas `_reservations`, et on ne le vide pas ici non plus. Le §3
    //   l'exige : « préserver les réservations encore légitimes et traiter les
    //   opérations en vol avant de remplacer leur état de référence ». Le
    //   traitement consiste précisément à les invalider par l'estampille :
    //   chacune libérera elle-même sa réservation en atterrissant, sans rien
    //   écrire dans l'état restauré.
    _generationEtat++;
    await _load();
    notifyListeners();
  }

  /// ★ BLOC 3 / LOT 3 — A07 : RELECTURE DEPUIS LE STOCKAGE RÉEL.
  ///
  ///   `recharger()` passe par `SharedPreferences.getInstance()`, qui sert son
  ///   CACHE EN MÉMOIRE. Or le greffon met ce cache à jour AVANT d'écrire :
  ///   quand le magasin refuse (`setString` rend `false`, sans lever), le cache
  ///   porte DÉJÀ la valeur refusée alors que le disque ne l'a jamais prise.
  ///   `recharger()` seul relisait donc la valeur refusée — le réalignement
  ///   était faux.
  ///
  ///   `SharedPreferences.reload()` est l'API prévue pour cela : elle relit la
  ///   photographie du stockage et remplace le cache. On l'appelle donc AVANT
  ///   de recharger l'état du service.
  ///
  ///   Aucune clé, aucune valeur, aucun ordre d'écriture n'est modifié : on ne
  ///   fait que rendre la relecture fidèle au disque.
  Future<void> rechargerDepuisLeDisque() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    await recharger();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // ★ R21 §6 — migration de la file de notifications (une seule fois).
      await _migrerFileNotificationsSiBesoin(prefs);
      // ★ R21 §3 — PRÉ-REMPLISSAGE DU CACHE DE PLAGE DE SOMMEIL.
      //
      //   La porte d'émission est désormais SYNCHRONE (aucun `await` avant
      //   `_ecrireProtege`, pour ne pas rouvrir la résurrection R-13). Elle ne
      //   peut donc plus charger la plage elle-même : elle lit ce cache.
      //   Sans ce pré-remplissage, le cache resterait `null` et la porte
      //   retomberait sur `PlageSommeil.inactive` — le mode Sommeil deviendrait
      //   silencieusement INERTE pour tout utilisateur ayant configuré une
      //   plage. `_load()` est le point de chargement du service, et il est
      //   déjà appelé au démarrage comme après `recharger()`.
      _plageSommeilCache =
          PlageSommeil.depuisJson(prefs.getString('alerte_sommeil_v1'));
      // Config
      final cfgStr = prefs.getString(_configKey);
      if (cfgStr != null) {
        // ★ A31 — LE DÉCODAGE NE LÈVE PLUS SUR UN CHAMP FAUTIF.
        //
        //   AVANT : `json.decode(cfgStr) as Map<String, dynamic>` puis
        //   `AlertConfig.fromJson(...)`. Un type inadéquat dans UN champ
        //   levait, l'exception fuyait jusqu'au `catch` de cette méthode, et
        //   `_config` gardait alors la valeur d'initialisation
        //   (`AlertConfig.defaut`) : TOUS les réglages valides étaient perdus.
        //
        //   APRÈS : `decoderObjet` rend `null` UNIQUEMENT si le texte n'est pas
        //   un OBJET JSON. S'il l'est, `fromJson` est désormais tolérant par
        //   champ et rend la configuration complète, seul le champ fautif
        //   prenant son défaut.
        //
        //   ⚠️ AUCUNE ÉCRITURE : le texte corrompu reste sur le disque tel quel.
        final Map<String, dynamic>? objet = AlertConfig.decoderObjet(cfgStr);
        _config = objet != null ? AlertConfig.fromJson(objet) : AlertConfig.defaut;
      } else {
        // ★ ARB-42 §2 — LA CONFIG RAM NE SURVIT PAS À L'ABSENCE DE LA CLÉ.
        //
        //   DÉFAUT MESURÉ : sans cette branche, `_config` CONSERVAIT la
        //   configuration d'un chargement antérieur quand `alert_config_v2`
        //   avait disparu du stockage. Une restauration qui ne portait pas
        //   cette clé laissait donc en RAM une configuration que le disque ne
        //   contenait plus : la RAM affichait des alertes actives, une heure
        //   de rappel, des portées, alors que le disque était vide.
        //
        //   ⚠️ `AlertConfig.defaut` EST la valeur d'initialisation du champ
        //      (l.504 : `AlertConfig _config = AlertConfig.defaut;`) et celle
        //      que le reset complet réinstalle (l.4509). On RESTAURE donc le
        //      contrat existant : on n'invente aucun réglage, on n'en modifie
        //      aucun, et aucune préférence utilisateur n'est « décidée » ici —
        //      c'est la valeur que le service aurait à son premier démarrage.
        //
        //   ⚠️ AUCUNE ÉCRITURE : cette branche ne touche pas au disque. La
        //      clé absente RESTE absente, ce qui permet au rollback de la
        //      restituer telle quelle (même raisonnement qu'ARB-33 pour
        //      `ia_date_installation`).
        _config = AlertConfig.defaut;
      }
      // Historique alertes (50 dernières)
      final alertsRaw = prefs.getStringList(_alertsKey) ?? [];
      _alerts.clear();
      for (final s in alertsRaw) {
        try {
          _alerts.add(AppAlert.fromJson(json.decode(s) as Map<String, dynamic>));
        } catch (_) {}
      }
      // Courses suivies
      final trackedRaw = prefs.getStringList(_trackedKey) ?? [];
      _trackedCourses.clear();
      for (final s in trackedRaw) {
        try {
          final tc = TrackedCourse.fromJson(json.decode(s) as Map<String, dynamic>);
          // Utiliser la storageKey persistée (avec timestamp) si disponible
          // sinon fallback sur tc.key (anciens paris sans storageKey)
          final loadKey = tc.storageKey ?? tc.key;
          _trackedCourses[loadKey] = tc;
        } catch (_) {}
      }
      // ★ Option B — Nettoyage automatique renforcé (v9.44)
      // 1) Purge les courses de plus de 24h (évite collisions entre journées)
      // 2) Purge les clés au format ancien sans date (ex: "R3C3" au lieu de "R3C3_23042026")
      //    Ces vieilles clés causaient l'écran gris en faisant croire qu'une course
      //    était déjà suivie alors qu'elle venait d'un autre jour.
      final now = DateTime.now();
      _trackedCourses.removeWhere((key, tc) {
        // Clé ancienne format (sans date, ex: "R3C3") → purger immédiatement
        final hasDate = RegExp(r'R\d+C\d+_\d{8}').hasMatch(key);
        if (!hasDate) return true;
        // Clé valide mais trop ancienne → purger après 24h
        return now.difference(tc.heureDepart).inHours > 24;
      });
      // ★ R21 §10.3 — SUBSTITUTION AU LIEU D'UN `addAll` ADDITIF.
      //
      //   ⚠️ ANOMALIE MESURÉE AVANT CETTE CORRECTION. Les deux lignes
      //      faisaient `addAll` SANS `clear()`. Ce n'était pas une erreur de
      //      test, c'était un défaut de production, démontrable sur trois
      //      chemins réels :
      //
      //      1. `recharger()` (`backup_service.dart:2400`) appelle `_load()`
      //         après restauration. Les identifiants de l'état ANTÉRIEUR
      //         (jusqu'à 200) survivaient dans `_sentAlertIds`, donc APRÈS
      //         restauration le service refusait d'émettre des alertes dont
      //         l'identifiant figurait dans l'ancien état et PAS dans l'état
      //         restauré. La déduplication était plus stricte que la donnée :
      //         des notifications légitimes devenaient impossibles.
      //      2. Le même `addAll` rendait l'ensemble STRICTEMENT CROISSANT : une
      //         fois 200 identifiants atteints, `_save()` n'en persiste que 200
      //         (`_sentAlertIds.take(200)`) alors que la RAM en garde
      //         davantage. Au rechargement suivant, RAM et disque divergeaient :
      //         le disque ne décrivait plus l'état réel.
      //      3. Après un `_load()` sur un stockage VIDE (reset en cours ou
      //         restauration d'une sauvegarde sans ces clés), les anciens
      //         identifiants restaient en mémoire sans aucune contrepartie
      //         persistée — et le `_save()` suivant les réécrivait.
      //
      //   ✅ CE QUI EST FAIT : on REMPLACE le contenu par ce que le stockage
      //      contient, comme le fait déjà `_alerts` (`_alerts.clear()` ligne
      //      précédente) et `_trackedCourses`. Aucune règle de déduplication
      //      n'est modifiée : même clé, même plafond, même mécanisme de garde
      //      dans `_addAlert`. Seul l'état chargé devient fidèle au stockage.
      //
      //   ⚠️ Un stockage ABSENT (`?? []`) produit donc une liste VIDE, et non
      //      « on garde ce qu'on avait » : c'est bien ce que décrit le disque.
      //      Le reset, lui, vide déjà explicitement ces deux ensembles
      //      (`executerResetComplet`, l.3865-3866) — aucune régression.
      final sentIds = prefs.getStringList(_sentIdsKey) ?? [];
      _sentAlertIds
        ..clear()
        ..addAll(sentIds);
      // ★ R21 tour 16 (§2) — RÉCONCILIATION HISTORIQUE ↔ DÉDUPLICATION.
      //
      //   ANOMALIE MESURÉE (journal réel de P5.7, pas raisonnement) :
      //
      //       [Backup] ALT alert_history_v1   -> 1 entrees
      //       [Backup] ALT alert_sent_ids_v1  -> 0 entrees
      //
      //   puis, après restauration de ce backup : `nbSent = 0`, et la
      //   réémission PRODUIT UN SECOND DOUBLON. Le disque décrivait donc un
      //   état INCOHÉRENT : une alerte présente dans l'historique, mais son
      //   identifiant absent de l'ensemble de déduplication.
      //
      //   POURQUOI CET ÉTAT EXISTE. La consommation de l'identifiant est
      //   asynchrone (elle attend le verdict de `_sendNativeNotification`).
      //   Entre `_alerts.insert(0, alert)` — immédiat — et la consommation,
      //   il existe une FENÊTRE. Un export, une sauvegarde ou un arrêt du
      //   processus dans cette fenêtre fige un état où l'alerte est déjà
      //   dans l'historique sans être encore dédupliquée.
      //
      //   POURQUOI ON RÉCONCILIE PLUTÔT QUE D'IGNORER. `_alerts` EST
      //   l'historique des alertes réellement émises : un identifiant qui y
      //   figure a donc, par construction, déjà été émis. Refuser de le
      //   considérer comme consommé ne « préserve » rien : cela autorise la
      //   réémission d'une notification l'utilisateur a déjà vue, c'est-à-dire
      //   exactement le doublon que ce mécanisme doit empêcher.
      //
      //   ⚠️ CE QUE CELA NE FAIT PAS :
      //      • on n'invente AUCUN identifiant : on ne fait que relire ceux de
      //        l'historique persisté (`AppAlert.id`), déjà écrits par le
      //        producteur ;
      //      • on n'AJOUTE aucune déduplication nouvelle : même clé, même
      //        ensemble, même plafond de 200 ;
      //      • on ne touche NI seuil, NI poids, NI formule, NI critère IA ;
      //      • dans le cas NORMAL (aucune fenêtre), cette réconciliation est
      //        sans effet : l'identifiant est déjà présent, l'ajout est
      //        idempotent.
      //   L'état chargé devient cohérent avec lui-même au lieu de dépendre
      //   du moment où un export a été pris.
      // ★ R21 tour 18 (§4) — SEULES LES ALERTES DÉLIVRÉES SONT RÉCONCILIÉES.
      //
      //   ANOMALIE MESURÉE : réconcilier TOUTES les alertes de l'historique
      //   faisait ressusciter l'identifiant d'une alerte dont l'émission avait
      //   ÉCHOUÉ (elle reste dans l'historique pour rester consultable, mais
      //   son identifiant est retiré de la déduplication). `recharger()` le
      //   ré-ajoutait, la nouvelle tentative était refusée, et la notification
      //   était PERDUE DÉFINITIVEMENT : la perte silencieuse que le §2 interdit,
      //   réintroduite par le correctif lui-même.
      //
      //   ⚠️ LA JUSTIFICATION DE `cedfcf6` RESTE ENTIÈRE : une alerte DÉLIVRÉE
      //      doit bien voir son identifiant consolidé, même si l'export a été
      //      pris dans la fenêtre asynchrone. `delivree` vaut `true` par défaut
      //      — et pour toute sauvegarde antérieure au champ — donc le
      //      comportement d'origine est INCHANGÉ dans le cas normal.
      for (final AppAlert a in _alerts) {
        if (a.id.isNotEmpty && a.priseEnCharge) _sentAlertIds.add(a.id);
      }
      // ★ Bug fix : charger les résultats déjà vérifiés pour éviter re-fetch au redémarrage
      final resultatsIds = prefs.getStringList(_resultatsKey) ?? [];
      _resultatsVerifies
        ..clear()
        ..addAll(resultatsIds);
      // ★ R21 §1 — lecture de `alert_cote_chute_notifies_v1` SUPPRIMÉE avec la
      //   clé : plus personne ne produit ces identifiants, les relire ne
      //   restaurait donc rien d'exploitable.
      //
      // ★ R21 §2 — COMPLÉTION DES FAVORIS DÉJÀ ENREGISTRÉS SANS HEURE.
      //   Le correctif de `ajouterFavoriPourWorker` ne concerne que les
      //   NOUVEAUX favoris. Ceux déjà présents sur l'appareil, enregistrés
      //   avant la correction, portent encore `heure: ''` : ils resteraient
      //   définitivement inatteignables pour le rappel 30 min et l'alerte
      //   10 min. On les complète ici, à partir de la SEULE source fiable
      //   déjà chargée juste au-dessus (`_trackedCourses`) et selon la même
      //   règle d'identité complète. Aucune heure n'est inventée : sans
      //   correspondance, la valeur reste `''` (mécanisme d'heure inconnue
      //   déjà honoré par les deux producteurs Kotlin) et le favori est
      //   CONSERVÉ, jamais supprimé.
      await _completerHeureFavorisExistants();
    } catch (e) {
      if (kDebugMode) debugPrint('AlertService._load error: $e');
    }
  }

  /// ★ R21 §2 — complète en place l'heure des favoris déjà persistés.
  ///
  /// N'écrit QUE si au moins un favori a réellement été complété : une
  /// installation déjà correcte ne subit aucune écriture au démarrage.
  /// Idempotent : un favori déjà pourvu d'une heure n'est jamais modifié.
  /// Passe par la barrière d'écriture comme tout autre enregistrement.
  Future<void> _completerHeureFavorisExistants() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_favoritesKey);
    if (raw == null || raw.isEmpty) return;

    List<dynamic> list;
    try {
      list = json.decode(raw) as List<dynamic>;
    } catch (_) {
      // Favoris illisibles : on ne les détruit pas, on ne devine rien.
      return;
    }

    var modifie = false;
    for (final e in list) {
      if (e is! Map) continue;
      final heure = e['heure'];
      if (heure is String && heure.trim().isNotEmpty) continue; // déjà connue
      final numR = e['numR'];
      final numC = e['numC'];
      if (numR is! int || numC is! int) continue;
      final retrouvee = _heureFiablePourFavori(
        heureFournie: '',
        numR: numR,
        numC: numC,
      );
      // Aucune source fiable : on laisse `''`. Le favori reste intact.
      if (retrouvee.isEmpty) continue;
      e['heure'] = retrouvee;
      modifie = true;
    }

    if (!modifie) return; // aucune écriture inutile

    await _ecrireProtege((p) async {
      await _ecrireOuRefuser(p, _favoritesKey, json.encode(list));
    });
    if (kDebugMode) {
      debugPrint('AlertService[§2] heure(s) de favori complétée(s) depuis '
          'les courses suivies');
    }
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  ★ B5c — Enveloppe d'écriture protégée (SEUL point d'enregistrement)
  // ══════════════════════════════════════════════════════════════════════════

  /// Dernière erreur d'écriture, conservée pour diagnostic.
  /// Les écritures ne propagent pas d'exception (une écriture « fire and
  /// forget » ne doit pas produire d'erreur asynchrone non gérée), mais
  /// l'erreur est journalisée et mémorisée ici : elle reste diagnostiquable.
  Object? _derniereErreurEcriture;
  Object? get derniereErreurEcriture => _derniereErreurEcriture;

  /// Exécute [action] sous barrière de reset. Renvoie `true` si l'écriture a
  /// été exécutée et CONFIRMÉE par le stockage, `false` si elle a été refusée
  /// (barrière active) ou si elle a échoué.
  ///
  /// ⚠️ POINT CRUCIAL — L'ENREGISTREMENT PRÉCÈDE LA PREMIÈRE SUSPENSION.
  ///
  ///    La version précédente était `async` et procédait ainsi :
  ///
  ///        final prefs = await SharedPreferences.getInstance();   // ← suspend
  ///        ...
  ///        _ecrituresEnCours.add(f);                              // ← enregistre
  ///
  ///    FENÊTRE MESURÉE : entre l'appel et la résolution de `getInstance()`,
  ///    l'écriture était ENGAGÉE mais ABSENTE du registre. Tout observateur
  ///    (et le drain du reset lui-même) pouvait donc conclure « plus rien en
  ///    vol » alors qu'une écriture allait encore s'exécuter. Constaté sur la
  ///    contre-épreuve B-1 : la RAM portait la consommation, le disque non, et
  ///    l'attente avait pourtant rendu la main.
  ///
  ///    CORRECTION : cette méthode n'est PLUS `async`. Il n'existe donc plus
  ///    aucun point de suspension entre son entrée et l'`add` — la fenêtre est
  ///    fermée par construction, et non par convention. La future est créée
  ///    puis enregistrée dans le même bloc synchrone ; `getInstance()` est
  ///    appelée À L'INTÉRIEUR de cette future.
  ///
  ///    ⚠️ Les CONTRÔLES D'AUTORISATION NE SONT PAS ÉLARGIS, ils sont
  ///    DÉPLACÉS au bon endroit :
  ///      • contrôle 1 (naissance) reste AVANT l'enregistrement, donc une
  ///        écriture née pendant un reset n'est jamais enregistrée ni exécutée ;
  ///      • contrôle 2 (génération) reste APRÈS la résolution de
  ///        `getInstance()`, c'est-à-dire à la frontière asynchrone, donc une
  ///        écriture suspendue quand un reset démarre est toujours refusée
  ///        avant d'écrire quoi que ce soit. Aucune fenêtre d'écriture tardive
  ///        après reset ou restauration n'est créée.
  ///
  /// ⚠️ Il n'y a QU'UN `add` et QU'UN `whenComplete` par écriture : un
  ///    appelant ne doit jamais enregistrer lui-même sa future.
  Future<bool> _ecrireProtege(
      Future<void> Function(SharedPreferences prefs) action) {
    // Contrôle 1 — à la naissance : aucune écriture ne doit pouvoir DÉMARRER,
    // et une écriture refusée ici n'entre dans aucun registre (sinon le drain
    // attendrait une future qui n'écrira rien).
    if (_resetEnCours) return Future<bool>.value(false);

    final generation = _generationCache;

    // ↓ AUCUN `await` n'est possible entre ces lignes : la méthode est
    //   synchrone. Aucune autre tâche ne peut s'intercaler, donc aucune
    //   écriture engagée n'est invisible. ↓
    final Future<bool> f = _executerEcritureProtegee(generation, action);
    _ecrituresEnAttente.add(f);
    f.whenComplete(() {
      // Retrait INCONDITIONNEL : la future ne reste dans aucun des deux
      // ensembles après son issue, succès ou échec.
      _ecrituresEnAttente.remove(f);
      _ecrituresEnCours.remove(f);
    }).ignore();
    // ↑
    return f;
  }

  /// Corps protégé de l'écriture, créé APRÈS son enregistrement.
  ///
  /// Rend `true` seulement si l'action a été exécutée ET que le stockage l'a
  /// confirmée ; `false` dans les trois autres cas, qui restent distincts dans
  /// le diagnostic :
  ///   • contrôle 2 refusé (reset en cours ou génération changée) ;
  ///   • `getInstance()` en échec ;
  ///   • action en échec (exception ou refus silencieux du support).
  Future<bool> _executerEcritureProtegee(
      int generation,
      Future<void> Function(SharedPreferences prefs) action) async {
    final SharedPreferences prefs;
    try {
      prefs = await SharedPreferences.getInstance();
    } catch (e, st) {
      _derniereErreurEcriture = e;
      debugPrint('AlertService._ecrireProtege (getInstance) error: $e\n$st');
      return false;
    }

    // Contrôle 2 — à la frontière asynchrone : rattrape les écritures
    // suspendues sur `getInstance()` au moment où un reset a démarré, et
    // celles dont la génération a changé entre-temps.
    if (_resetEnCours || generation != _generationCache) return false;

    // ★ ARB-45 §2 (complément) — BASCULE DES REGISTRES, SANS AUCUN `await`.
    //
    //   À partir d'ici l'écriture est EXÉCUTANTE : elle va réellement appeler
    //   l'action. C'est le seul moment où elle devient quelque chose que le
    //   drain doit attendre. Le passage d'un ensemble à l'autre se fait dans
    //   un bloc synchrone, donc sans fenêtre où elle serait dans les deux ou
    //   dans aucun.
    //
    //   ⚠️ La future est DÉJÀ dans `_ecrituresEnAttente` depuis sa naissance :
    //   c'est SA PROPRE future qui se retire, via le `whenComplete` posé à
    //   l'enregistrement. On ne fait donc ici qu'ajouter l'autre appartenance,
    //   et le retrait final reste unique.
    final Future<bool> fCourante = _executerEcriture(prefs, action);
    _ecrituresEnCours.add(fCourante);
    fCourante
        .whenComplete(() => _ecrituresEnCours.remove(fCourante))
        .ignore();
    return fCourante;
  }

  /// Corps de l'écriture, isolé pour que [_ecrireProtege] obtienne la future
  /// AVANT le premier `await`. `_executerEcriture` étant `async`, son corps
  /// s'exécute synchroniquement jusqu'à `await action(prefs)`.
  ///
  /// L'exception est capturée ici, journalisée et mémorisée : le drain peut
  /// attendre la future sans risque d'erreur asynchrone non gérée, et
  /// l'erreur reste visible pour le diagnostic.
  Future<bool> _executerEcriture(
      SharedPreferences prefs,
      Future<void> Function(SharedPreferences prefs) action) async {
    try {
      await action(prefs);
      return true;
    } catch (e, st) {
      _derniereErreurEcriture = e;
      debugPrint('AlertService._ecrireProtege error: $e\n$st');
      return false;
    }
  }

  /// Refus SILENCIEUX d'une écriture de `SharedPreferences` : le support a
  /// rendu `false` sans lever d'exception.
  ///
  /// ⚠️ POURQUOI UNE EXCEPTION, ET POURQUOI PRIVÉE.
  ///    `_ecrireProtege` a UN SEUL chemin d'échec fiable : `_executerEcriture`
  ///    capture les exceptions et rend `false`. Réutiliser ce chemin évite de
  ///    toucher à la barrière de reset, donc de rouvrir un mécanisme déjà
  ///    validé par la suite B5c. Le type est privé : il ne fait pas partie de
  ///    l'API publique et ne peut pas fuiter chez un appelant.
  ///
  ///    Le refus n'est PAS avalé : il devient `false` ET il est mémorisé
  ///    dans [derniereErreurEcriture], donc diagnostiquable.
  ///
  /// ★ TG74 — écriture dont le booléen de retour DOIT être consommé.
  ///
  ///   MÊME FAMILLE QUE TG69→TG73. Le dépôt possède DÉJÀ le mécanisme :
  ///   [_EcritureAlertesRefusee] (LOT 2-C, `_save()` tout-ou-rien). Ce helper
  ///   se contente de l'APPLIQUER aux autres écritures du service, sans rien
  ///   créer de nouveau : le refus devient une exception, `_executerEcriture`
  ///   la transforme en `false` et la mémorise dans [derniereErreurEcriture].
  ///
  ///   Aucune clé, aucune valeur, aucun ordre d'écriture n'est modifié.
  Future<void> _ecrireOuRefuser(
      SharedPreferences prefs, String cle, String valeur) async {
    final bool ok = await prefs.setString(cle, valeur);
    if (!ok) {
      if (kDebugMode) {
        debugPrint('[AlertService] ⚠️ écriture REFUSÉE par le magasin : $cle');
      }
      throw const _EcritureAlertesRefusee();
    }
  }

  /// ★ TG74 — version `setStringList` du helper : le TYPE stocké ne doit
  ///   JAMAIS changer (`conseil_ia_notifies_v1` est une LISTE relue par
  ///   `getStringList`). Même mécanisme, même exception.
  Future<void> _ecrireListeOuRefuser(
      SharedPreferences prefs, String cle, List<String> valeur) async {
    final bool ok = await prefs.setStringList(cle, valeur);
    if (!ok) {
      if (kDebugMode) {
        debugPrint('[AlertService] ⚠️ écriture REFUSÉE par le magasin : $cle');
      }
      throw const _EcritureAlertesRefusee();
    }
  }

  /// Sauvegarde l'état complet de l'AlertService.
  ///
  /// Rend `true` si les CINQ écritures ont réellement abouti.
  ///
  /// ★ LOT 2-C — `_ecrireProtege` rendait déjà un `bool` fiable (mesuré :
  /// `false` sur exception via `_executerEcriture`, `false` si un reset est en
  /// cours). `_save` le JETAIT. On le PROPAGE : c'est la seule façon de
  /// n'annoncer une décision enregistrée QUE si sa persistance est confirmée.
  ///
  /// ⚠️ DÉFAUT MESURÉ, CORRIGÉ ICI — `SharedPreferences.setStringList` rend un
  ///    `bool`. Les appels ci-dessous IGNORAIENT cette valeur (mesuré :
  ///    `grep -c "if (!await prefs.setString"` → **0**, aucune capture du tout).
  ///    Un support qui REFUSE sans lever d'exception (`return false`) était donc
  ///    indiscernable d'un succès : `_ecrireProtege` ne bascule sur `false` que
  ///    s'il y a une EXCEPTION, et il n'y en avait pas. Le service annonçait
  ///    alors « suivi écrit » sur une écriture refusée — un faux succès, ce que
  ///    ce lot doit rendre impossible.
  ///
  ///    Correctif MINIMAL : chaque écriture est capturée ; si l'une d'elles a
  ///    été refusée, l'action lève [_EcritureAlertesRefusee], que
  ///    `_executerEcriture` transforme déjà en `false` (chemin existant, aucune
  ///    signature modifiée) et mémorise dans [derniereErreurEcriture].
  ///
  ///    Politique TOUT-OU-RIEN assumée : si une seule des cinq écritures est
  ///    refusée, on ne prétend pas que la sauvegarde a réussi. Le sens est
  ///    conservateur — on peut annoncer `durableSeul` alors que le suivi a
  ///    partiellement abouti, jamais l'inverse.
  ///
  /// ⚠️ LES SIX ÉCRITURES SONT INCHANGÉES, à l'octet près (mêmes clés, mêmes
  ///    valeurs, même ordre). Seuls le type de retour, la CAPTURE des cinq
  ///    résultats et la valeur rendue changent.
  Future<bool> _save() async {
    // ★ B5c : _save ne gère pas le registre, il délègue entièrement.
    return _ecrireProtege((prefs) async {
      final configEcrit =
          await prefs.setString(_configKey, json.encode(_config.toJson()));
      final alertsToSave = _alerts.take(50).map((a) => json.encode(a.toJson())).toList();
      final alertsEcrit = await prefs.setStringList(_alertsKey, alertsToSave);
      final trackedToSave = _trackedCourses.values.map((tc) => json.encode(tc.toJson())).toList();
      final trackedEcrit = await prefs.setStringList(_trackedKey, trackedToSave);
      // ★ Bug fix : persister les IDs envoyés (max 200 pour limiter la taille)
      final sentToSave = _sentAlertIds.take(200).toList();
      final sentEcrit = await prefs.setStringList(_sentIdsKey, sentToSave);
      // ★ Bug fix : persister les résultats vérifiés (max 100)
      final resultatsToSave = _resultatsVerifies.take(100).toList();
      final resultatsEcrit =
          await prefs.setStringList(_resultatsKey, resultatsToSave);
      // ★ R21 §1 — écriture de `alert_cote_chute_notifies_v1` SUPPRIMÉE.
      //   Les CINQ écritures restantes sont tentées dans TOUS les cas (aucun
      //   court-circuit : une écriture non tentée serait un autre mensonge).
      //   On ne tranche qu'après.
      if (!configEcrit ||
          !alertsEcrit ||
          !trackedEcrit ||
          !sentEcrit ||
          !resultatsEcrit) {
        throw const _EcritureAlertesRefusee();
      }
    });
  }

  // ── Gestion des permissions Android 13+ ──────────────────────────────────

  /// Vérifie et demande les permissions de notification
  /// Returns true si accordées
  Future<bool> requestNotificationPermission(BuildContext context) async {
    // Sur Android < 13, les notifications sont accordées par défaut
    // Sur Android 13+, on doit demander explicitement
    try {
      // Utiliser le MethodChannel pour vérifier / demander les permissions
      const channel = MethodChannel('com.racepredictor.predict/permissions');
      final bool granted = await channel.invokeMethod('requestNotificationPermission');
      _permissionStatus = granted
          ? NotificationPermissionStatus.granted
          : NotificationPermissionStatus.denied;
      notifyListeners();
      return granted;
    } catch (e) {
      // Si le canal n'est pas implémenté (mode debug web ou ancien Android),
      // on considère que les permissions sont accordées
      if (kDebugMode) debugPrint('Permission channel not available: $e');
      _permissionStatus = NotificationPermissionStatus.granted;
      notifyListeners();
      return true;
    }
  }

  /// Ouvre les paramètres de notification de l'application
  Future<void> ouvrirParametresNotification() async {
    try {
      const channel = MethodChannel('com.racepredictor.predict/permissions');
      await channel.invokeMethod('openNotificationSettings');
    } catch (e) {
      if (kDebugMode) debugPrint('openNotificationSettings error: $e');
    }
  }

  /// Vérifie l'état actuel des permissions sans les demander
  Future<void> checkPermissionStatus() async {
    try {
      const channel = MethodChannel('com.racepredictor.predict/permissions');
      final bool granted = await channel.invokeMethod('checkNotificationPermission');
      _permissionStatus = granted
          ? NotificationPermissionStatus.granted
          : NotificationPermissionStatus.denied;
      notifyListeners();
    } catch (e) {
      // Si le canal n'est pas disponible, supposer accordé (compatibilité)
      _permissionStatus = NotificationPermissionStatus.granted;
      notifyListeners();
    }
  }

  // ── Configuration ─────────────────────────────────────────────────────────

  Future<bool> updateConfig(AlertConfig newConfig) async {
    // ★ B5c : pendant le reset, la config RAM doit rester `AlertConfig.defaut`.
    //   Sans ce garde, `_config` serait écrasée par l'ancienne config (RAM)
    //   alors que sa clé est effacée : `_save()` bloqué, mais l'état RAM
    //   redeviendrait incohérent avec le disque et pourrait être persisté
    //   plus tard, restaurant l'ancienne configuration.
    if (_resetEnCours) return false;
    final ancienRappel = _config.activerRappelQuotidien;
    final ancienHeure  = _config.rappelHeure;
    final ancienMinute = _config.rappelMinute;
    _config = newConfig;
    notifyListeners();
    // ★ BLOC 3 / LOT 3 — A07 : le booléen de `_save()` (tout-ou-rien) n'est
    //   plus jeté. Il est RENDU à l'appelant, qui peut ainsi distinguer une
    //   préférence réellement enregistrée d'une préférence refusée par le
    //   stockage. Aucune clé, aucune valeur, aucun ordre d'écriture ne change :
    //   seul le résultat, auparavant perdu, remonte.
    final bool ok = await _save();
    // ★ v10.24 : redémarrer le timer rappel si la config change
    if (newConfig.activerRappelQuotidien != ancienRappel ||
        newConfig.rappelHeure  != ancienHeure  ||
        newConfig.rappelMinute != ancienMinute) {
      _demarrerRappelQuotidien();
    }
    return ok;
  }

  // ── Suivi des courses ─────────────────────────────────────────────────────

  bool isSuivi(String key) => _trackedCourses.containsKey(key);

  /// ★ Fix doublon : vérifie si une course avec cette baseKey (sans timestamp)
  /// est déjà en suivi — utile car les storageKeys incluent un timestamp.
  /// Ex: cherche 'R4C7_23042026' parmi 'R4C7_23042026_1745000000000'
  bool estDejaEnSuivi(String baseKey) =>
      _trackedCourses.keys.any((k) => k == baseKey || k.startsWith('${baseKey}_'));

  Future<void> ajouterSuivi(TrackedCourse course, {String? overrideKey}) async {
    // ★ B5c : pendant le reset, un pari ajouté resterait en RAM (map déjà
    //   vidée) sans jamais atteindre le disque (clé effacée, `_save()` bloqué).
    //   Ce serait un « pari fantôme » visible jusqu'au redémarrage.
    if (_resetEnCours) return;
    // ★ Fix option A : plusieurs paris possibles sur la même course
    // On ajoute un timestamp à la clé pour que chaque pari soit unique
    // Ex: R4C7_23042026 → R4C7_23042026_1745000000000
    final baseKey = overrideKey ?? course.key;
    // ★ B1-T12 / étape 1 (complément) — UNE SEULE GÉNÉRATION D'IDENTIFIANT.
    //
    //  DÉFAUT MESURÉ AVANT CETTE CORRECTION : cette ligne ajoutait TOUJOURS un
    //  second horodatage, même quand l'appelant fournissait déjà une clé
    //  complète via `overrideKey`. Depuis que `bet_bottom_sheet` fabrique la
    //  clé de liaison, la valeur réellement persistée devenait donc
    //  `<baseKey>_<ts1>_<ts2>`, alors que `UserPrediction.idTicketLie`
    //  pointait sur `<baseKey>_<ts1>` : la LIAISON RETOUR ÉTAIT PENDANTE.
    //  `tracked.idTicketLie` visait juste, mais `prediction.idTicketLie` non.
    //
    //  RÈGLE CORRIGÉE : un identifiant fourni par l'appelant est utilisé TEL
    //  QUEL (il est déjà complet et unique) ; sinon on en génère un. Plus
    //  aucune concaténation aveugle, donc plus de désalignement possible.
    final storageKey = overrideKey ?? genererIdentifiantTicket(baseKey);
    // Créer une copie du course avec la storageKey intégrée pour la persistance
    final courseAvecKey = TrackedCourse(
      numReunion: course.numReunion,
      numCourse: course.numCourse,
      nomCourse: course.nomCourse,
      hippodrome: course.hippodrome,
      heureDepart: course.heureDepart,
      // ★ MANDAT CORRECTIF (§3) : le jour du PROGRAMME doit survivre au
      //   ré-ajout au suivi. Sans cette ligne, `key` retomberait sur le jour
      //   de l'instant de départ — l'identité changerait à l'entrée du suivi.
      jourProgramme: course.jourProgramme,
      nomCheval: course.nomCheval,
      numeroCheval: course.numeroCheval,
      miseEngagee: course.miseEngagee,
      // ★ LOT B2-C : sans ces deux lignes, la ventilation serait perdue
      //   ici même — exactement le défaut corrigé par R1 sur `storageKey`.
      miseGagnant: course.miseGagnant,
      misePlace: course.misePlace,
      // ★ SOUS-LOT B : même piège R1 — les deux cotes par composante aussi.
      coteGagnant: course.coteGagnant,
      cotePlace: course.cotePlace,
      addedAt: course.addedAt,
      typePari: course.typePari,
      numerosJoues: course.numerosJoues,
      iaMemKey: course.iaMemKey,
      scoreIA: course.scoreIA,
      cote: course.cote,
      isGagne: course.isGagne,
      arriveeFinale: course.arriveeFinale,
      messageResultat: course.messageResultat,
      dividendePmuReel: course.dividendePmuReel,
      combinaisonPmu: course.combinaisonPmu,
      // ★ LOT B-2 : l'arrivée structurée suit `arriveeFinale`, qui est
      //   recopiée telle quelle deux lignes plus haut. Les groupes restent
      //   donc cohérents par construction. Sans ces deux lignes, un ticket
      //   ré-ajouté perdrait ses ex æquo et son caractère définitif.
      arriveeGroupes: course.arriveeGroupes,
      arriveeDefinitive: course.arriveeDefinitive,
      // ★ ÉTAPE 4-F : les quatre champs de capture DOIVENT survivre à cette
      //   reconstruction. Sans ces lignes, tout ticket tiercé/couplé ordre
      //   perdrait sa variante et son ordre dès l'appel à `ajouterSuivi`,
      //   c'est-à-dire AVANT même la première sauvegarde — même piège que
      //   `storageKey` (R1) et que la ventilation G+P (B2-C).
      codePmuOfficiel: course.codePmuOfficiel,
      varianteChoisie: course.varianteChoisie,
      numerosDansOrdre: course.numerosDansOrdre,
      formulePari: course.formulePari,
      // ★ LOT B-1 : MÊME PIÈGE, CINQUIÈME OCCURRENCE. Cette reconstruction
      //   champ-par-champ oublierait les sept champs de gain PMU exactement
      //   comme elle oubliait `storageKey` (R1), la ventilation G+P (B2-C) et
      //   la capture 4-F. Les sept lignes ci-dessous ferment ce point de
      //   perte AVANT qu'un gain existe : aujourd'hui les deux seuls
      //   appelants de `ajouterSuivi` (mes_paris_screen.dart:3083 et
      //   bet_bottom_sheet.dart:3116) créent des tickets neufs, donc sans
      //   gain. Le jour où un ticket déjà résolu sera ré-ajouté (reprise,
      //   duplication, resynchronisation), il perdrait son gain sans ces
      //   lignes — et un ticket sans état de gain est un ticket dont le
      //   « Gain gagné » retomberait silencieusement à néant.
      etatGain: course.etatGain,
      rapportsAttribues: course.rapportsAttribues,
      etatTirelire: course.etatTirelire,
      dividendeGagnant: course.dividendeGagnant,
      dividendePlace: course.dividendePlace,
      miseBaseCentimesUtilisee: course.miseBaseCentimesUtilisee,
      motifNonDetermination: course.motifNonDetermination,
      // ★ B1-T12 / étape 1 — SIXIÈME OCCURRENCE DU PIÈGE R1.
      //   Cette reconstruction champ-par-champ oublierait le gain manuel et
      //   la liaison exactement comme elle oubliait `storageKey` (R1), la
      //   ventilation G+P (B2-C), la capture 4-F et les sept champs B-1.
      //   Un ticket porteur d'un gain déclaré par l'utilisateur perdrait ce
      //   gain dès le ré-ajout au suivi s'il n'était pas recopié ici.
      montantGainManuel: course.montantGainManuel,
      idTicketLie: course.idTicketLie,
      // ★ CHANTIER 1/3 — le remboursement officiel survit au ré-ajout au suivi.
      remboursementPmu: course.remboursementPmu,
      storageKey: storageKey,
    );
    _trackedCourses[storageKey] = courseAvecKey;
    notifyListeners();
    await _save();
    // Alerte immédiate de confirmation
    // ★ Fix Source 3 : ID stable basé sur baseKey + date (sans milliseconde)
    // Evite de renvoyer la notif si l'utilisateur rouvre le sheet par erreur
    final now2 = DateTime.now();
    final confirmedId = '${baseKey}_added_${now2.year}${now2.month}${now2.day}';
    _addAlert(AppAlert(
      id: confirmedId,
      type: AlertType.rappelMise,
      // ★ A31 — PROVENANCE : confirmation de suivi. Réglage applicable =
      //   `activerRappelMise` (l'écran porte sur cette commande le libellé
      //   « Rappel de mise » et le sous-titre « Confirmation quand vous
      //   ajoutez un suivi »). Ce n'est PAS un rappel de mise avant départ.
      provenance: ProvenanceNotif.confirmationSuivi,
      titre: '✅ Course suivie',
      message: '${course.nomCourse} — ${course.hippodrome}\n'
               'Mise enregistrée : ${course.miseEngagee != null ? fmtEuros(course.miseEngagee!) : '?'} €\n'
               'Départ prévu : ${_formatHeure(course.heureDepart)}',
      timestamp: now2,
      numReunion: course.numReunion,
      numCourse: course.numCourse,
      storageKeySuivi: storageKey,
      jourProgramme: _jourProgrammeOfficiel(courseAvecKey),
    ));
  }

  /// ★ B1-T12 / étape 2 (lot 2-A) — ENREGISTRE UN GAIN DÉCLARÉ PAR L'UTILISATEUR.
  ///
  /// Écrit `montantGainManuel` sur LE ticket désigné par sa CLÉ PERSISTANTE.
  ///
  /// [storageKey] est la clé RÉELLE du ticket (`trackedCourses.keys`), jamais
  /// une clé reconstituée : aucun rapprochement par réunion, course ou heure.
  ///
  /// [montant] à `null` ANNULE la déclaration (retour au calcul PMU).
  ///
  /// ★ LOT 2-C — CE QUI A CHANGÉ : le lot 2-A n'écrivait que le suivi
  /// TEMPORAIRE (`tracked_courses_v1`), purgé après 24 h. Le gain déclaré
  /// disparaissait donc avec lui. Il est désormais écrit AUSSI dans
  /// `UserPrediction`, qui n'est jamais purgé — quand la liaison est CERTAINE.
  ///
  /// ⚠️ CONTRAT HISTORIQUE PRÉSERVÉ (aucun test modifié) : `true` = le gain
  ///    est retenu, `false` = rien n'a été enregistré. La version détaillée
  ///    ci-dessous nomme l'issue ; celle-ci la réduit à ce contrat.
  Future<bool> enregistrerGainManuel(String storageKey, double? montant) async {
    final r = await enregistrerGainManuelDetaille(storageKey, montant);
    return r == ResultatEcritureGain.complet ||
        r == ResultatEcritureGain.durableSeul ||
        r == ResultatEcritureGain.nonLie;
  }

  /// ★ LOT 2-C — MÊME ÉCRITURE, ISSUE NOMMÉE, ORDRE FINANCIER RESPECTÉ.
  ///
  /// ORDRE IMPÉRATIF : ① écriture FINANCIÈRE durable → ② confirmation réelle
  /// → ③ écriture du suivi temporaire → ④ confirmation.
  ///
  /// Un échec ① interrompt TOUT : on n'a encore rien touché d'autre, donc
  /// rien à défaire. Un échec ③ sur un ticket lié conserve le durable
  /// (`durableSeul`). Un échec ③ sur un ticket NON lié réaligne la mémoire
  /// sur le disque : on n'affiche jamais un montant que le disque n'a pas.
  Future<ResultatEcritureGain> enregistrerGainManuelDetaille(
      String storageKey, double? montant) async {
    final tc = _trackedCourses[storageKey];
    if (tc == null) return ResultatEcritureGain.ticketIntrouvable;

    final pmu = _pmuProvider;
    // ⚠️ NOM DE VARIABLE CONTRAINT PAR LA BARRIÈRE B4.4/10.13 (mesurée) :
    //    ce fichier ne doit contenir AUCUNE des trois appellations de clé de
    //    profil que le test recherche, pas même dans un commentaire.
    //    `TrackedCourse` ne porte que sa propre clé, `idTicketLie`.
    final cleTicketProfil = tc.idTicketLie;
    // LIAISON STRICTE : uniquement l'identifiant persistant. Jamais une
    // déduction par réunion, course, date ou type de pari.
    final liee = pmu != null && cleTicketProfil != null;

    if (liee) {
      // ① + ② — l'unique écriture qui survit à la purge.
      final issue =
          await pmu.enregistrerGainManuelPrediction(cleTicketProfil, montant);
      if (issue == IssueEcritureGain.echec) {
        return ResultatEcritureGain.echecFinancier;
      }
      if (issue == IssueEcritureGain.echecNonReconcilie) {
        return ResultatEcritureGain.echecNonReconcilie;
      }
      if (issue == IssueEcritureGain.remplacee) {
        // Une modification plus récente fait foi : on n'écrit PAS le suivi
        // (il décrirait un montant qui n'est plus en vigueur) et on le DIT.
        return ResultatEcritureGain.remplaceeParPlusRecente;
      }
      // `confirme` : on poursuit vers le suivi temporaire.
    }

    // ③ — suivi temporaire, écriture inchangée.
    if (tc.montantGainManuel != montant) {
      _trackedCourses[storageKey] = tc.copieAvecGainManuel(montant);
      notifyListeners();
    }
    // ④ — le résultat de cette écriture est CAPTURÉ, plus jamais ignoré.
    final suiviEcrit = await _save();

    if (suiviEcrit) {
      return liee ? ResultatEcritureGain.complet : ResultatEcritureGain.nonLie;
    }
    if (liee) return ResultatEcritureGain.durableSeul;
    // Rien de durable, suivi non écrit ⇒ réalignement de la mémoire sur le
    // disque : aucun montant trompeur n'est laissé à l'écran.
    _trackedCourses[storageKey] = tc;
    notifyListeners();
    return ResultatEcritureGain.echecFinancier;
  }

  Future<void> retirerSuivi(String key) async {
    _trackedCourses.remove(key);
    notifyListeners();
    await _save();
  }

  /// ★ B1-T12 / étape 1 (complément) — DÉLIE un suivi de son ticket de profil.
  ///
  /// RAISON D'ÊTRE : la création d'un pari fait DEUX écritures distinctes et
  /// non transactionnelles (`ajouterSuivi` puis `addPrediction`). Si la
  /// seconde échoue, le suivi survivrait en prétendant être lié à un ticket
  /// de profil qui n'existe pas. Cette méthode remet `idTicketLie` à `null`
  /// pour que l'état publié soit « non lié » — une information honnête,
  /// jamais une association erronée.
  ///
  /// Ne touche À RIEN d'autre : ni le verdict, ni les rapports, ni les sept
  /// champs B-1, ni `dividendePmuReel`. Un ticket non lié conserve donc
  /// l'intégralité de son contenu et son propre gain manuel.
  Future<void> delierSuivi(String storageKey) async {
    final tc = _trackedCourses[storageKey];
    if (tc == null) return;
    if (tc.idTicketLie == null) return; // déjà non lié : rien à faire
    // ⚠️ AUCUNE COPIE LOCALE ICI : le test B4.4/12.3 verrouille le fait que
    //   ce fichier n'en contient aucune (une seule occurrence, AlertConfig).
    //   La copie déliée est fournie par l'extension TrackedCourseCopy, dans
    //   `enregistreur_verdict_gain_suivi.dart`, où elle a sa place.
    _trackedCourses[storageKey] = tc.copieDeliee();
    notifyListeners();
    await _save();
  }

  /// ★ Nouveau — Persiste le résultat d'un pari dans TrackedCourse
  /// Appelé automatiquement depuis _TrackedCourseCardState quand le résultat est connu.
  /// Le résultat est ainsi conservé même après navigation / fermeture de l'app.
  Future<void> enregistrerResultatPari(
    String courseKey, {
    required bool isGagne,
    required List<int> arrivee,
    required String message,
    // ★ LOT B-2 bis — arrivée structurée, facultative. `null` = groupes
    //   inconnus ou arrivée provisoire. Jamais déduite de `arrivee`.
    List<List<int>>? arriveeGroupes,
    bool? arriveeDefinitive,
  }) async {
    final tc = _trackedCourses[courseKey];
    if (tc == null) return;
    if (tc.isGagne != null) return; // déjà enregistré, ne pas écraser
    _trackedCourses[courseKey] = tc.withResultat(
      isGagne: isGagne,
      arrivee: arrivee,
      message: message,
      arriveeGroupes: arriveeGroupes,
      arriveeDefinitive: arriveeDefinitive,
    );
    notifyListeners();
    await _save();
  }

  /// Persiste le dividende PMU réel dans TrackedCourse après la course
  /// Appelé depuis paris_detail_screen ou mes_paris_screen une fois le dividende récupéré.
  /// ★ Fix : vérifie que le pari est réellement gagnant avant d'enregistrer
  Future<void> enregistrerDividendePmuTracked(
    String courseKey, {
    required double dividende,
    required String combinaison,
  }) async {
    final tc = _trackedCourses[courseKey];
    if (tc == null) return;
    if (tc.dividendePmuReel != null) return; // déjà enregistré
    // ★ Fix bug profil : ne jamais enregistrer un dividende sur un pari perdu
    // isGagne == false → pari perdu, on n'enregistre rien
    // isGagne == null  → résultat inconnu, on n'enregistre pas encore
    // isGagne == true  → pari gagné, on enregistre
    if (tc.isGagne != true) return;
    _trackedCourses[courseKey] = tc.withDividende(
      dividende: dividende,
      combinaison: combinaison,
    );
    notifyListeners();
    await _save();
  }

  /// ★ LOT B-4.5 — Persiste un ticket DÉJÀ RÉSOLU par l'enregistreur B-4.4.
  ///
  /// POURQUOI CETTE MÉTHODE EXISTE : `ajouterSuivi` fabrique TOUJOURS une
  /// nouvelle `storageKey` (`${baseKey}_${millisecondes}`), donc elle ne peut
  /// pas mettre à jour un ticket existant sans en créer un doublon. Or un
  /// verdict doit s'écrire sur le ticket EXISTANT.
  ///
  /// ⚠️ ELLE N'ÉCRIT AUCUNE DÉCISION : le ticket reçu est celui que
  ///    l'enregistreur B-4.4 a produit. Cette méthode le range sous sa clé et
  ///    sauvegarde, rien de plus. Aucun `isGagne`, aucun `dividendePmuReel`,
  ///    aucun `messageResultat` n'y est calculé ni modifié.
  ///
  /// ⚠️ ELLE NE DÉCLENCHE AUCUNE SYNCHRONISATION IA : elle n'appelle ni
  ///    `PmuProvider.enregistrerDividendePmu`, ni `_syncStatsTypesIA`, ni
  ///    `IaMemoryService`.
  ///
  /// Rend `true` si le ticket existait et a été remplacé, `false` sinon.
  Future<bool> appliquerVerdictGainSuivi(
    String courseKey,
    TrackedCourse ticketResolu,
  ) async {
    final existant = _trackedCourses[courseKey];
    if (existant == null) return false;
    // La clé de rangement est conservée : aucun doublon n'est créé.
    _trackedCourses[courseKey] = ticketResolu;
    notifyListeners();
    await _save();
    return true;
  }

  // ── Ajout d'alerte ────────────────────────────────────────────────────────

  /// Rend `true` si l'alerte a été EFFECTIVEMENT enregistrée, `false` si elle
  /// a été écartée (doublon dans `_sentAlertIds`, ou reset en cours).
  ///
  /// ★ R21 §2 — L'IDENTIFIANT DE DÉDUPLICATION N'EST PLUS BRÛLÉ AVANT LA
  ///   PERSISTANCE.
  ///
  ///   ANOMALIE MESURÉE ET CORRIGÉE ICI. Jusqu'ici, l'ordre était :
  ///     1. `_sentAlertIds.add(id)`     ← l'identifiant est « consommé »
  ///     2. `_save()`                   (non attendu)
  ///     3. `_sendNativeNotification()` (non attendu)
  ///   Or `_sendNativeNotification` ENFILE dans la file persistée, puis émet.
  ///   Si l'enfilement ÉCHOUE — canal natif indisponible, refus du stockage,
  ///   reset concurrent — l'identifiant restait malgré tout dans
  ///   `_sentAlertIds`. Une seconde tentative sur la même alerte était alors
  ///   rejetée comme « doublon » : la notification était PERDUE SILENCIEUSEMENT
  ///   ET DÉFINITIVEMENT, sans avoir jamais été persistée. C'est exactement la
  ///   « perte silencieuse » que le §2 interdit.
  ///
  ///   Ce défaut était inatteignable tant que l'écriture Dart directe ne pouvait
  ///   pas échouer sans exception. Depuis que la file a un propriétaire natif
  ///   qui PROPAGE honnêtement ses refus, il est devenu atteignable.
  ///
  ///   CE QUI CHANGE, ET RIEN DE PLUS : l'identifiant n'est consommé QU'APRÈS
  ///   un verdict de persistance positif. Les deux gardes, l'insertion, le
  ///   plafond à 100, `notifyListeners()`, `_save()` et l'ordre des opérations
  ///   sont INCHANGÉS. `_addAlert` reste SYNCHRONE (contrat de ses appelants) :
  ///   la consommation se fait dans la continuation.
  ///
  ///   AUCUNE POLITIQUE DE RÉESSAI N'EST CRÉÉE : on rend simplement l'alerte de
  ///   nouveau éligible, exactement comme avant sa première tentative. Un
  ///   nouvel appel à `_addAlert` avec le même identifiant suivra le chemin
  ///   normal.
  bool _addAlert(AppAlert alert) {
    // ★ B5c : pendant le reset, aucune alerte ne doit être émise. Sans ce
    //   garde, `_sendNativeNotification` écrirait la file de notifications
    //   natives (chemin d'écriture n°2) hors de tout enregistrement, et
    //   `_alerts` se repeuplerait juste avant d'être vidé.
    if (_resetEnCours) return false;
    // Déjà PRISE EN CHARGE (durable) ou EN COURS de traitement (réservation) :
    // dans les deux cas, une seconde émission serait un doublon.
    if (_sentAlertIds.contains(alert.id)) return false;
    if (_reservations.contains(alert.id)) return false;

    // ★ R21 tour 18 (§4) — COURSE ASYNCHRONE MESURÉE, PUIS FERMÉE.
    //
    //   Jusqu'ici `_sentAlertIds` n'était alimenté QUE dans la continuation de
    //   `_sendNativeNotification`, donc APRÈS plusieurs `await` (enfilement,
    //   puis émission). Entre la garde `contains` ci-dessus et ce `add`, DEUX
    //   appels sur le MÊME identifiant franchissaient donc TOUS LES DEUX la
    //   garde, et DEUX demandes d'émission étaient formulées.
    //
    //   MESURÉ, avec un double de canal qui COMPTE les appels et une barrière
    //   maintenant la première émission EN VOL (`zz_sonde_course_test.dart`,
    //   conservée dans l'historique du commit) :
    //
    //       appels = 2   acceptees = 2   refusees = 0   exceptions = 0
    //       resultats = [true, true]     nbSent = 1
    //
    //   LECTURE DES CINQ INDICATEURS (consigne §2), sans les confondre :
    //     • appels au canal natif ............ 2   ← le doublon est LÀ
    //     • émissions acceptées .............. 2
    //     • identifiants consommés (en RAM) .. 1   (l'`Set` absorbe le second)
    //     • alertes enregistrées localement .. 2   (`_alerts` en contient 2)
    //     • notifications actives ............ 1   (même `notifId`, Android
    //                                                écrase)
    //
    //   ⚠️ LE POINT DÉCISIF : « notifications actives = 1 » NE DÉMONTRE PAS
    //      l'absence de doublon. Android écrase l'AFFICHAGE, mais chaque appel
    //      traverse `NotificationManager.notify()`, qui redéclenche son et
    //      vibration, et qui RÉAPPARAÎT si l'utilisateur avait balayé la
    //      première. Deux appels produisent donc bien deux alertes logiques
    //      dans l'historique de l'application, et deux sollicitations du
    //      système. C'est cette anomalie que le correctif ferme.
    //
    //   LE CORRECTIF — MINIMAL, ET RÉVERSIBLE.
    //      La garde devient une RÉSERVATION SYNCHRONE, exécutée AVANT tout
    //      `await`, exactement ce que la documentation de cette méthode
    //      revendiquait déjà. Un second appel concurrent voit l'identifiant
    //      réservé et rend `false` : une seule émission, une seule alerte.
    //
    //   ⚠️ POURQUOI UNE RÉSERVATION ET NON UNE CONSOMMATION DÉFINITIVE.
    //      La garantie de `r21_t8` est IMPÉRATIVE : si rien ne porte la
    //      notification (canal absent ET enfilement refusé), l'identifiant
    //      doit redevenir ÉLIGIBLE. Les deux branches d'échec ci-dessous
    //      RETIRENT donc la réservation — en mémoire ET sur le disque, car le
    //      `_save()` de cette méthode a déjà persisté la réservation et un
    //      simple retrait en mémoire laisserait une consommation fantôme qui
    //      ressusciterait au redémarrage (leçon de `76cacc4`).
    //
    //   Aucun seuil, aucun poids, aucune formule, aucun critère IA, aucun TOP3
    //   ne sont touchés. Le plafond de 200 de `_save()` reste inchangé.
    // ★ ARB-45 §2 — ESTAMPILLE D'IDENTITÉ, CAPTURÉE AVANT TOUT `await`.
    //   `_addAlert` est SYNCHRONE : à cet instant, aucune autre opération ne
    //   peut s'intercaler, donc l'estampille décrit exactement l'état sur
    //   lequel cette émission va travailler.
    final int etatNaissance = _generationEtat;

    // ★ ARB-45 §4 — « ÉMISSION ACCEPTÉE » n'est PAS « CONSOMMATION DURABLE » :
    //   on compte ici l'acceptation, qui est le seul fait acquis à cet instant.
    _diagEmissionsAcceptees++;

    _reservations.add(alert.id);

    _alerts.insert(0, alert);
    if (_alerts.length > 100) _alerts.removeLast();
    notifyListeners();
    _save();

    // L'émission n'est pas attendue : `_addAlert` est SYNCHRONE et le reste.
    // La consommation de l'identifiant est déplacée dans la continuation, qui
    // seule connaît le verdict réel.
    //
    // ★ ARB-45 §2 — LA CONTINUATION EST `async` POUR QUE LA CHAÎNE COUVRE
    //   LA CONSOMMATION DURABLE. Le type homogène (`FutureOr<void> Function`)
    //   impose que TOUTES les branches rendent la même chose : d'où
    //   `return;` sur la branche d'invalidation et `await _save();` ailleurs.
    //   La chaîne se termine donc réellement APRÈS l'écriture.
    final Future<void> chaineEmission =
        _sendNativeNotification(alert).then((bool traitee) async {
      // ★ ARB-45 §2 — GARDE D'ÉTAT, PREMIER CONTRÔLE DE LA CONTINUATION.
      //
      //   L'opération est née dans l'état `etatNaissance`. Si l'état de
      //   référence a été REMPLACÉ depuis (reset complet ou restauration),
      //   cette continuation appartient à un état révolu : elle libère SA
      //   réservation (l'opération est terminée, sa réservation ne doit pas
      //   lui survivre — §3) et n'écrit RIEN d'autre. En particulier elle ne
      //   consomme pas l'identifiant dans le nouvel état, ne marque pas
      //   `priseEnCharge`, et ne persiste rien (`_save()` non appelé).
      if (etatNaissance != _generationEtat) {
        _reservations.remove(alert.id);
        // ★ ARB-45 §4 — « CONTINUATION OBSOLÈTE » : comptée distinctement de
        //   l'échec et du succès. Rien n'a été écrit, et c'est bien le but.
        _diagContinuationsObsoletes++;
        if (kDebugMode) {
          debugPrint('AlertService[ARB-45] continuation d\'un état révolu '
              'neutralisée (génération $etatNaissance → $_generationEtat) : '
              '${alert.id}');
        }
        return;
      }
      if (traitee) {
        // ★ R21 tour 19 (§4) — CONFIRMATION DURABLE.
        //   La réservation devient une CONSOMMATION : la notification est prise
        //   en charge par au moins une voie, donc l'identifiant reste consommé
        //   après redémarrage et la déduplication survit.
        _sentAlertIds.add(alert.id);
        _reservations.remove(alert.id);
        alert.priseEnCharge = true;
        // ★ R21 tour 16 (§2) — LA CONSOMMATION DOIT ÊTRE PERSISTÉE.
        //
        //   ANOMALIE MESURÉE (sonde, pas raisonnement) : sans cette ligne,
        //   l'identifiant consommé n'existait QU'EN RAM. Le `_save()` de
        //   `_addAlert` est appelé AVANT cette continuation, donc l'état
        //   écrit sur le disque ne contenait jamais le nouvel identifiant :
        //
        //       emis=true  nbSent RAM=0  puis 1
        //       disque juste après l'émission : []
        //       disque après 200 ms            : []
        //       RAM et disque concordent ? false
        //
        //   CONSÉQUENCE RÉELLE (pas théorique) : au redémarrage suivant,
        //   `_load()` reconstruit `_sentAlertIds` à partir du DISQUE, donc
        //   VIDE. La déduplication ne survit pas au redémarrage : une
        //   notification déjà émise peut être RÉÉMISE, c'est-à-dire un
        //   doublon visible par l'utilisateur. C'est exactement le défaut
        //   n°2 décrit dans `_load()` (« RAM et disque divergeaient : le
        //   disque ne décrivait plus l'état réel »).
        //
        //   Ce correctif ne rouvre PAS R-13 ni la perte silencieuse corrigée
        //   par `be516e4` : l'identifiant n'est toujours consommé qu'APRÈS
        //   un verdict de persistance POSITIF. On ne fait que rendre durable
        //   une consommation déjà décidée. Aucune politique de réessai n'est
        //   créée, aucun seuil, aucun poids, aucune formule ne sont touchés.
        //
        //   L'écriture passe par `_save()`, donc par `_ecrireProtege` : la
        //   garde de reset, la génération de cache et le registre
        //   `_ecrituresEnCours` s'appliquent comme partout ailleurs.
        //
        //   ★ ARB-45 §2 — LA CHAÎNE NE SE TERMINE QU'APRÈS LA CONSOMMATION
        //     DURABLE (l'ancien `_save().ignore()` est devenu `return _save();`).
        //     POURQUOI, MESURÉ : `_ecrireProtege` COMMENCE par
        //     `await SharedPreferences.getInstance()` (l.1059) AVANT d'ajouter
        //     sa future à `_ecrituresEnCours` (l.1067). Pendant cet `await`,
        //     l'écriture est invisible du registre. Un observateur pouvait donc
        //     constater « plus rien en vol » alors que la consommation durable
        //     n'était pas encore écrite — constaté sur la contre-épreuve B-1
        //     (disque `[]` pour une RAM correcte). En rendant cette future
        //     membre de la chaîne, on enregistre son achèvement effectif, ce que
        //     le §2 exige au titre de la « consommation durable de
        //     l'identifiant ».
        //
        //     ⚠️ Le comportement d'ÉCRITURE est rigoureusement identique (même
        //     `_save()`, mêmes clés, même protection) : seule la future de la
        //     chaîne enveloppe désormais celle de l'écriture. Aucun appelant
        //     n'attend `_addAlert`, et `_emissionsEnVol` est drainé par
        //     `.whenComplete` — donc aucun producteur n'est ralenti.
        //
        //   ★ ARB-45 §4 — ON VÉRIFIE LE RÉSULTAT RÉEL, PAS L'ABSENCE D'EXCEPTION.
        //     `_save()` rend le booléen de `_ecrireProtege`, qui n'est `true`
        //     que si le stockage a CONFIRMÉ les cinq écritures. Une RAM
        //     correcte avec un disque vide n'est donc plus comptée comme un
        //     succès : elle tombe dans 「 écriture échouée ».
        final bool confirmee = await _save();
        if (confirmee) {
          _diagConsommationsConfirmees++;
        } else {
          _diagEcrituresEchouees++;
          debugPrint('AlertService[ARB-45 §4] consommation NON confirmée par '
              'le stockage : ${alert.id} (la RAM la porte, le disque non)');
        }
      } else {
        // ★ R21 tour 18 (§4) — ROLLBACK DE LA RÉSERVATION.
        //
        //   Non persistée ET non émise : rien ne porte la notification, donc
        //   l'identifiant doit redevenir ÉLIGIBLE — c'est la garantie de
        //   `r21_t8` (« aucune perte silencieuse »), qui prime.
        //
        //   ⚠️ LE RETRAIT SEUL EN MÉMOIRE NE SUFFIT PAS. Le `_save()` de
        //      `_addAlert` a DÉJÀ persisté la réservation (il lit
        //      `_sentAlertIds` à cet instant). Sans réécriture, le disque
        //      garderait une CONSOMMATION FANTÔME et `_load()` la relirait au
        //      redémarrage : l'alerte serait perdue définitivement — exactement
        //      le défaut mesuré lors de `76cacc4`. On réécrit donc après
        //      retrait, par le même chemin protégé que partout ailleurs.
        // ★ R21 tour 19 (§2/§5) — ÉCHEC : LIBÉRER LA RÉSERVATION, CONSERVER
        //   L'ALERTE, LA MARQUER NON PRISE EN CHARGE.
        //
        //   LES DEUX EXIGENCES QUI SE CONTREDISAIENT, ET QUI SONT ICI TOUTES
        //   DEUX SATISFAITES SIMULTANÉMENT :
        //     • l'alerte RESTE dans l'historique, à l'identique, pour rester
        //       consultable. Aucune alerte n'est jamais retirée de `_alerts` à
        //       cause d'un échec de remise (arbitrage du §1) : ce qui était
        //       visible avant redémarrage reste visible après.
        //     • son identifiant n'est PAS consolidé au redémarrage, grâce à
        //       `priseEnCharge = false`, sinon la notification serait perdue.
        //   Et la RÉSERVATION est libérée : une nouvelle tentative doit pouvoir
        //   aboutir (`r21_t8`). `_sentAlertIds` n'a jamais reçu cet identifiant
        //   dans cette branche, puisque `_addAlert` ne le persiste plus — il n'y
        //   a donc rien à y retirer, et aucune écriture disque n'est nécessaire
        //   pour annuler une réservation qui n'a jamais quitté la mémoire.
        _reservations.remove(alert.id);
        _sentAlertIds.remove(alert.id);
        alert.priseEnCharge = false;
        // ★ ARB-45 §2/§4 — même raisonnement que dans la branche de succès :
        //   la chaîne ne se termine qu'après la tentative de consommation
        //   durable, et le RÉSULTAT est vérifié, pas supposé.
        final bool confirmee = await _save();
        if (!confirmee) _diagEcrituresEchouees++;
        return;
      }
    }).catchError((Object e) async {
      // ★ ARB-45 §2/§3 — MÊME GARDE SUR LE CHEMIN D'EXCEPTION.
      //   « Ne pas oublier les chemins de refus, d'échec et d'exception » (§3).
      //   La réservation est libérée dans TOUS les cas : c'est elle qui ne doit
      //   pas survivre à l'opération. Rien d'autre n'est touché si l'état a
      //   été remplacé.
      if (etatNaissance != _generationEtat) {
        _reservations.remove(alert.id);
        return;
      }
      // Une exception équivaut à « non traitée » : même rollback qu'au-dessus,
      // mémoire, marquage ET disque, pour les mêmes raisons.
      _reservations.remove(alert.id);
      _sentAlertIds.remove(alert.id);
      alert.priseEnCharge = false;
      debugPrint('AlertService[§2] émission échouée, identifiant rendu '
          'éligible : ${alert.id} — $e');
      // ★ ARB-45 §2/§4 — tentative de consommation durable, résultat vérifié.
      final bool confirmee = await _save();
      if (!confirmee) _diagEcrituresEchouees++;
      return;
    });

    // ★ ARB-45 §1 — ENREGISTREMENT DE L'ÉMISSION RÉELLEMENT EN VOL.
    //
    //   Même discipline que `_ecrireProtege` (l.1065-1068) : il n'y a AUCUN
    //   `await` entre la création de la future et son `add`, donc aucune chaîne
    //   ne peut exister sans être vue du registre. `whenComplete` la retire à
    //   sa complétion, quelle qu'en soit l'issue (succès, refus, exception
    //   capturée par le `catchError` ci-dessus).
    _emissionsEnVol.add(chaineEmission);
    chaineEmission
        .whenComplete(() => _emissionsEnVol.remove(chaineEmission))
        .ignore();
    return true;
  }

  /// Envoie une notification système Android
  /// ★ v9.6 Fix arrière-plan : double stratégie
  ///   1. MethodChannel (app ouverte) → immédiat
  ///   2. SharedPreferences (app fermée) → Worker Kotlin lit et envoie
  Future<bool> _sendNativeNotification(AppAlert alert) async {
    // ★ R21 §3 — PORTE DU SOMMEIL RENDUE SYNCHRONE (anti-résurrection).
    //
    //   Défaut mesuré dans la version précédente de cette porte (§15) : elle
    //   appelait `await _plageSommeilCourante()` — donc `await
    //   SharedPreferences.getInstance()` — AVANT `_ecrireProtege`, qui est le
    //   point où l'écriture est ENREGISTRÉE dans le registre `_ecrituresEnCours`
    //   que le reset draine. Pendant cet `await`, une écriture de notification
    //   n'était ni refusée par `_resetEnCours` (contrôle 1 pas encore atteint)
    //   ni vue par le drain : elle pouvait se terminer APRÈS l'effacement et
    //   RECRÉER la file. C'est exactement la résurrection R-13.
    //
    //   Correctif : on ne fait plus AUCUN `await` avant `_ecrireProtege`.
    //   La décision de sommeil est calculée en SYNCHRONE sur le cache, et le
    //   chargement éventuel du cache est déplacé À L'INTÉRIEUR de l'écriture
    //   protégée, c'est-à-dire sous la barrière.
    //
    //   ⚠️ Aucune règle métier n'est modifiée : `deciderSousSommeil` est
    //   appelée avec les mêmes arguments et rend les mêmes issues.
    final PlageSommeil plage = _plageSommeilCache;
    IssueSommeil issue;
    try {
      issue = deciderSousSommeil(
        type: alert.type.name,
        heureDepart: alert.heureDepart,
        instant: DateTime.now(),
        plage: plage,
      );
    } catch (e) {
      // Le mode Sommeil ne doit JAMAIS bloquer une notification :
      // en cas d'anomalie de décision, on émet normalement.
      debugPrint('AlertService[§15] décision sommeil échouée : $e');
      issue = IssueSommeil.emettreMaintenant;
    }

    if (issue == IssueSommeil.abandonnerObsolete) {
      // Rappel périmé (départ antérieur à la sortie de plage) : on ne
      // l'émet pas — « ne pas émettre tardivement un rappel obsolète ».
      debugPrint('AlertService[§15] rappel obsolète non émis : ${alert.id}'
          ' (${alert.type.name})');
      // Abandon VOULU : ce n'est pas une perte, la notification est obsolète.
      // On rend `true` pour que l'identifiant soit consommé et qu'elle ne soit
      // pas retentée indéfiniment.
      return true;
    }
    if (issue == IssueSommeil.conserverPourLaSortie) {
      // ★ Report : la notification reste dans la file persistée. Le Worker
      //   Kotlin la retrouve à la sortie de la plage. Rien n'est supprimé ici.
      final String? entreeReportee = await _enfilerNotifPersistee(alert);
      // Traitée = réellement persistée pour la sortie de plage.
      return entreeReportee != null;
    }

    final notifId = alert.id.hashCode.abs() % 100000;

    // ══════════════════════════════════════════════════════════════════════
    // ★ R21 §2/§3 — ARTICULATION CANAL / FILE (arbitrage utilisateur).
    //
    //   COMPORTEMENT ATTENDU (prescrit) :
    //     • émission native CONFIRMÉE  → pas de seconde émission par le Worker ;
    //     • émission native en ÉCHEC ou
    //       INDISPONIBLE               → traitement différé conservé ;
    //     • les notifications survivent aux interruptions et à la destruction
    //       du processus.
    //
    //   ⚠️ CE QUI ÉTAIT FAUX AVANT : les deux stratégies s'exécutaient SANS
    //      `return`. Le canal émettait TOUJOURS, puis la file recevait
    //      TOUJOURS l'entrée. Comme le Worker a été corrigé (§4/§5, il lit
    //      désormais vraiment la file), il aurait émis une SECONDE
    //      notification pour chaque alerte : doublons visibles.
    //
    //   ⚠️ POURQUOI UN SIMPLE `return` NE SUFFIT PAS (exigence explicite) :
    //      si l'application est tuée entre l'émission et l'enregistrement, ou
    //      si le processus meurt juste après, une notification déjà affichée
    //      reste perdue du point de vue de la file — acceptable — MAIS si le
    //      `return` intervient avant que le système ait réellement posté la
    //      notification, elle est perdue DÉFINITIVEMENT. C'est pourquoi
    //      l'ordre retenu est : ENFILER D'ABORD, PUIS ÉMETTRE, PUIS RETIRER
    //      l'entrée sur confirmation. Une interruption à n'importe quel point
    //      laisse l'entrée dans la file : le Worker la traitera — au pire avec
    //      un doublon rattrapable, jamais avec une perte.
    //
    //   DÉDUPLICATION (exigence) : la clé de déduplication est l'`id` de
    //   notification déjà utilisé par `_addAlert` (`_sentAlertIds`) ET par le
    //   canal (`'id': notifId` → `NotificationManager.notify(notifId, …)`).
    //   Le Worker, lui, déduplique par `NotifCodec.Entree.id` sur le même
    //   identifiant d'entrée. On réutilise donc l'identifiant EXISTANT, sans
    //   en inventer un nouveau.
    // ══════════════════════════════════════════════════════════════════════

    // 1) ENFILER D'ABORD. Si le processus meurt maintenant, la notification
    //    n'est pas perdue : le Worker la trouvera.
    //    Rend l'entrée encodée si l'écriture a été CONFIRMÉE, sinon `null`
    //    (écriture refusée par le stockage ou par la barrière de reset).
    final String? entreeEnfilee =
        await _enfilerNotifPersistee(alert, notifId: notifId);

    // 2) ÉMETTRE. `invokeMethod` ne rend la main QUE si le handler natif a
    //    appelé `result.success(...)`, c'est-à-dire APRÈS
    //    `NotificationManager.notify(...)` (MainActivity.kt, « showNotification »).
    //    Aucune exception ET un retour `true` = émission native confirmée.
    bool emissionConfirmee = false;
    try {
      const channel = MethodChannel('com.racepredictor.predict/permissions');
      final Object? reponse = await channel.invokeMethod<Object?>(
        'showNotification',
        {
          'title': alert.titre,
          'body': alert.message,
          'id': notifId,
          'courseKey': alert.id, // ★ v9.84 : deep link vers le pari concerné
        },
      );
      emissionConfirmee = reponse == true;
    } catch (_) {
      // Canal absent (iOS, test, processus sans Activity) ou refus natif :
      // la notification reste dans la file, le Worker la traitera.
      emissionConfirmee = false;
    }

    // 3) RETIRER L'ENTRÉE SEULEMENT SI L'ÉMISSION EST CONFIRMÉE.
    //    Sinon, on la laisse : c'est le « filet de sécurité » demandé.
    if (emissionConfirmee && entreeEnfilee != null) {
      await _retirerEntreeFile(entreeEnfilee);
    }

    // ★ R21 §2 — VERDICT DE TRAITEMENT, rendu à l'appelant.
    //
    //   « Traitée » signifie : la notification est soit ÉMISE, soit PERSISTÉE
    //   dans la file (que le Worker traitera). Dans les deux cas elle ne sera
    //   pas perdue, et l'identifiant de déduplication doit être consommé.
    //
    //   « Non traitée » signifie : l'émission a échoué ET l'enfilement a
    //   échoué. Rien ne porte la notification. L'appelant ne doit alors PAS
    //   consommer l'identifiant, sinon une nouvelle tentative serait rejetée
    //   comme doublon et la notification serait perdue définitivement.
    return emissionConfirmee || entreeEnfilee != null;
  }

  /// ★ R21 §15 — file persistée des notifications, isolée pour être
  /// partagée entre « émission normale » et « report pour cause de sommeil ».
  /// ★ R21 §7 — sérialisation V2 (JSON par entrée) : plus aucune perte sur
  ///   `|`, sauts de ligne, accents, emoji ou données structurées.
  Future<String?> _enfilerNotifPersistee(AppAlert alert, {int? notifId}) async {
    final id = notifId ?? (alert.id.hashCode.abs() % 100000);
    final entree = EntreeNotifV2(
      id: id,
      cat: catDepuisTypeAlerte(alert.type.name),
      titre: alert.titre,
      message: alert.message,
      timestampMs: DateTime.now().millisecondsSinceEpoch,
      // ★ A31 — PROVENANCE transmise à la file (champ optionnel `src`).
      //   `null` quand l'alerte n'en porte pas ⇒ l'entrée reste, au caractère
      //   près, l'ancien format (rétrocompatibilité totale).
      src: alert.provenance,
      cible: alert.type == AlertType.gainTardif ? alert.id : null,
    ).encoder();

    // ★ R21 §3/§5 — L'ENFILEMENT PASSE PAR LE PROPRIÉTAIRE NATIF UNIQUE.
    //
    //   CE QUI ÉTAIT FAUX (mesuré, pas supposé) : ce chemin lisait la file
    //   avec `prefs.getString(...)`, or l'API legacy de `shared_preferences`
    //   sert une COPIE mémoire (`_preferenceCache`, ligne 130 de
    //   `shared_preferences_legacy.dart`) qui n'est JAMAIS rafraîchie par les
    //   écritures du Worker Kotlin. La liste reconstruite ici pouvait donc
    //   dater d'avant une écriture native, et la réécriture l'écrasait.
    //
    //   La chaîne `_chaineFile` sérialisait les écrivains DART entre eux : elle
    //   reste utile et reste en place, mais elle ne pouvait rien contre un
    //   instantané périmé ni contre le Worker. La correction est donc un
    //   propriétaire natif unique (`FileNotifsNative.kt`) qui tient la séquence
    //   lecture→modification→écriture d'un seul bloc, sous un verrou commun.
    //
    //   Dart ne transmet plus une LISTE : il transmet UNE ENTRÉE. La règle du
    //   plafond de 10 est appliquée par le natif, à l'identique.
    //
    //   Indisponibilité du canal (isolate, test, plateforme non Android) : on
    //   ne réécrit RIEN par un autre chemin. Laisser la file intacte est
    //   toujours préférable à l'écraser avec un instantané périmé.
    return _enchainerEcritureFile<String?>(() async {
      if (_resetEnCours) return null;
      final ResultatFileNative r = await FileNotifsDart.ajouter(entree);
      if (r.estIndisponible) {
        debugPrint('AlertService[§3] file : propriétaire natif indisponible, '
            'enfilement NON effectué (aucune écriture de repli)');
        return null;
      }
      if (!r.ok) {
        // ★ R21 §6/§8 — UN REFUS LAISSE UN ÉTAT FANTÔME EN MÉMOIRE.
        //
        //   Mesuré sur la source AOSP : `commitToMemory()` écrit dans `mMap`
        //   AVANT `writeToFile` ; en cas d'échec, `mMap` n'est PAS restaurée.
        //   Mesuré par le harnais (G12 cas A) : un ajout ultérieur réécrit la
        //   carte entière et PERSISTE donc l'entrée fantôme. Une notification
        //   reçue comme « refusée » finirait ainsi émise.
        //
        //   ⚠️ AUCUNE API PUBLIQUE NE PERMET DE NETTOYER CETTE MÉMOIRE. Une
        //      première version appelait `resynchroniserDepuisDisque()`, fondée
        //      sur `SharedPreferences.reload()` — méthode INEXISTANTE, prouvé
        //      par `error: unresolved reference 'reload'` contre le vrai SDK.
        //      Elle a été supprimée.
        //
        //   La garde est donc NATIVE : le propriétaire refuse toute écriture
        //   tant que l'incertitude dure, ce qui empêche la propagation. Côté
        //   Dart, on n'annonce simplement pas la persistance : on retourne
        //   `null`, l'identifiant de déduplication n'est pas consommé (§2), et
        //   l'entrée pourra être réessayée après un redémarrage du processus.
        debugPrint('AlertService[§6] écriture de file refusée '
            '(${r.motif}) — l\'entrée n\'est PAS persistée ; le propriétaire '
            'natif suspend ses écritures jusqu\'à réparation, aucune '
            'confirmation n\'est annoncée');
        return null;
      }
      return entree;
    });
  }

  /// ★ R21 tour 5 (§6/C1a) — Corps UNIQUE de l'enfilement, extrait du dessus
  /// sans en changer une instruction.
  ///
  /// Il n'existe donc qu'UN seul chemin « ajouter à la file » : celui utilisé
  /// par la production (`_enfilerNotifPersistee`) ET par le point d'entrée de
  /// test (`enfilerNotifPourTest`). Un test qui passerait par un second chemin
  /// ne prouverait rien du chemin réel.
  /// ★ R21 tour 5 (§6) — SONDE DE MESURE, nulle en production.
  ///
  /// Permet à un test d'OBSERVER la concurrence réelle des sections critiques
  /// (combien d'écritures de file sont simultanément « entre la lecture et
  /// l'écriture »). Elle ne modifie aucune décision : en production elle vaut
  /// `null`, et le `?.call()` ne coûte alors qu'un test de nullité.
  ///
  /// Sans elle, la propriété de sérialisation n'était pas mesurable : dans
  /// l'environnement simulé, `setString` met le cache à jour de façon
  /// synchrone, donc une perte d'entrée ne se produit pas et un test « naïf »
  /// passe aussi bien avec que sans la chaîne — ce qui ne prouve rien.
  Future<void> Function()? _sondeSuspensionPourTest;

  /// Installe la sonde. Rend la valeur précédente, pour restauration.
  @visibleForTesting
  Future<void> Function()? installerSondeSuspensionPourTest(
      Future<void> Function()? sonde) {
    final Future<void> Function()? precedent = _sondeSuspensionPourTest;
    _sondeSuspensionPourTest = sonde;
    return precedent;
  }

  /// ★ R21 §3 — Entrée de test qui emprunte EXACTEMENT le même chemin que la
  /// production (`_enfilerNotifPersistee`), sans la sonde de suspension.
  ///
  /// Conservée pour que les tests existants continuent de vérifier le chemin
  /// RÉEL. Un test qui passerait par un second chemin ne prouverait rien.
  @visibleForTesting
  Future<String?> enfilerNotifPourTest(String entree) =>
      _enchainerEcritureFile<String?>(() async {
        if (_resetEnCours) return null;
        await _sondeSuspensionPourTest?.call();
        final ResultatFileNative r = await FileNotifsDart.ajouter(entree);
        if (r.estIndisponible) return null;
        return r.ok ? entree : null;
      });

  /// ★ R21 §3 — TÉMOIN NÉGATIF : même corps que l'ANCIEN enfilement Dart
  /// (lecture du cache Dart puis réécriture de la liste entière), SANS passer
  /// par le propriétaire natif. Sert uniquement à démontrer que la sonde
  /// détecte bien le chevauchement, et que la perte est réelle, quand le
  /// mécanisme commun est absent.
  ///
  /// ⚠️ N'est appelé par AUCUN chemin de production. Le nom le dit.
  @visibleForTesting
  Future<String?> enfilerHorsChainePourMesure(String entree) async {
    final bool ecrit = await _ecrireProtege((prefs) async {
      await _sondeSuspensionPourTest?.call();
      final existing = prefs.getString(kCleLogiqueFileNotifs);
      final pending = existing != null
          ? List<String>.from(jsonDecode(existing) as List)
          : <String>[];
      pending.add(entree);
      await _ecrireOuRefuser(prefs, kCleLogiqueFileNotifs, jsonEncode(pending));
    });
    return ecrit ? entree : null;
  }

  /// Retire de la file persistée UNE entrée précise, désignée par son encodage
  /// exact. Utilisé après confirmation d'émission native.
  ///
  /// Ne retire RIEN si l'entrée n'est plus présente (le Worker l'a déjà
  /// traitée) : l'opération est donc idempotente et sans effet de bord.
  /// Passe par la même chaîne que l'enfilement : aucun entrelacement possible.
  Future<void> _retirerEntreeFile(String entreeEncodee) async {
    await _enchainerEcritureFile<void>(() async {
      // ★ R21 §3 — LE RETRAIT PASSE PAR LE PROPRIÉTAIRE NATIF UNIQUE.
      //
      //   L'ancien corps relisait la file depuis le cache Dart, reconstruisait
      //   la liste et la réécrivait EN ENTIER. Deux défauts cumulés :
      //     • la relecture pouvait être un instantané antérieur à une écriture
      //       native, donc la réécriture l'écrasait ;
      //     • une réécriture globale peut perdre toute entrée ajoutée par un
      //       autre producteur entre sa lecture et son écriture.
      //
      //   Désormais Dart ne transmet QUE l'entrée à retirer. Le natif tient la
      //   séquence lecture→retrait→écriture d'un bloc, sous son verrou. Le
      //   retrait reste idempotent : si l'entrée n'est plus là (le Worker l'a
      //   déjà traitée), rien n'est réécrit.
      if (_resetEnCours) return;
      final ResultatFileNative r = await FileNotifsDart.retirer(entreeEncodee);
      if (r.estIndisponible) {
        debugPrint('AlertService[§3] file : propriétaire natif indisponible, '
            'retrait NON effectué (aucune écriture de repli)');
        return;
      }
      if (!r.ok) {
        debugPrint('AlertService[§3] retrait refusé par le stockage : ${r.motif}');
      }
    });
  }

  /// Chaîne d'écriture de la file de notifications : deux opérations sur
  /// `hippique_pending_notifs` ne peuvent plus s'entrelacer.
  ///
  /// C'est EXACTEMENT le patron déjà utilisé dans le dépôt
  /// (`arrivee_officielle_service.dart:1046-1047` et
  /// `resultat_officiel_repository.dart:835-836`) : on ne crée ni primitive,
  /// ni dépendance, ni classe nouvelles.
  ///
  /// Rend `null` si l'opération a échoué (exception) : l'appelant distingue
  /// ainsi « pas écrit » de « écrit ». La chaîne, elle, n'est jamais rompue.
  Future<void> _chaineFile = Future<void>.value();

  /// ★ R21 tour 15 (§5) — EXPOSITION EN LECTURE SEULE de la chaîne, pour que
  /// la mesure puisse vérifier qu'elle est ACHEVÉE avant toute remise à neuf.
  ///
  /// Sans cette exposition, « remettre la chaîne à neuf » et « abandonner une
  /// écriture en vol » seraient indiscernables de l'extérieur : dans les deux
  /// cas la chaîne repart de zéro. Le test doit pouvoir observer la chaîne
  /// RÉELLE (la même que la production) et constater qu'elle se termine.
  ///
  /// Elle ne rend qu'une lecture : aucun appelant ne peut la modifier.
  @visibleForTesting
  Future<void> chaineFilePourSonde() => _chaineFile;

  /// ★ R21 — REMET LA CHAÎNE D'ÉCRITURE À NEUF. Réservé aux tests.
  ///
  /// MESURÉ (sonde J2, supprimée après mesure) : attacher un `.then` à une
  /// `Future` allouée dans une AUTRE zone que la zone courante ne planifie
  /// jamais la continuation — elle est enfilée dans la zone d'origine, qui ne
  /// la dépilera pas. `_chaineFile` retient donc la zone de sa création.
  ///
  /// En PRODUCTION la zone est unique et stable : la chaîne peut être réutilisée
  /// indéfiniment, la sérialisation des écrivains fonctionne comme prévu.
  /// Dans un fichier `testWidgets`, chaque test a SA propre zone `FakeAsync` :
  /// une chaîne composée par le test 1 puis réutilisée par le test 2 enfile ses
  /// continuations dans la zone FERMÉE du test 1, qui ne les exécutera jamais.
  /// La 2ᵉ opération de file ne part plus et `recharger()` ne rend plus la main.
  ///
  /// Ce n'est pas un contournement : la sérialisation reste intacte, on remet
  /// seulement son point de départ à zéro entre deux zones de test
  /// indépendantes — comme le fait déjà `IaArchiveService
  /// .oublierChargementPourTest()` pour son cache.
  ///
  /// AUCUN chemin de production n'appelle cette méthode.
  @visibleForTesting
  void reinitialiserChaineFilePourTest() {
    _chaineFile = Future<void>.value();
  }

  Future<T?> _enchainerEcritureFile<T>(Future<T?> Function() action) {
    final Future<T?> resultat = _chaineFile
        .then<T?>((_) => action())
        .catchError((Object e) {
      debugPrint('AlertService[§3] écriture de file échouée : $e');
      return null;
    });
    _chaineFile = resultat.then<void>((_) {}, onError: (_) {});
    return resultat;
  }

  /// ★ R21 §15/§3 — plage de sommeil en cache mémoire.
  ///
  /// `PlageSommeil.inactive` est la valeur de départ EXACTE de
  /// `PlageSommeil.depuisJson(null)` : une absence de configuration se traduit
  /// par « aucune plage », donc aucune retenue. Ce n'est pas une règle
  /// nouvelle, c'est la valeur par défaut déjà définie par le module.
  ///
  /// Le cache est PRÉ-REMPLI par `_load()` et n'est jamais remis à `null` :
  /// la porte d'émission est synchrone, elle ne peut pas attendre une lecture
  /// disque. Une invalidation conserve donc l'ancienne valeur le temps de la
  /// relecture — mieux vaut appliquer un instant l'ancienne plage que
  /// d'émettre en pleine plage de sommeil parce que le cache serait vide.
  PlageSommeil _plageSommeilCache = PlageSommeil.inactive;

  Future<PlageSommeil> _plageSommeilCourante() async {
    final prefs = await SharedPreferences.getInstance();
    final p = PlageSommeil.depuisJson(prefs.getString('alerte_sommeil_v1'));
    _plageSommeilCache = p;
    return p;
  }

  /// Force la relecture de la plage après modification des réglages.
  ///
  /// Volontairement SYNCHRONE du point de vue de l'appelant (le widget de
  /// réglages n'a rien à attendre) : la relecture se fait en arrière-plan et
  /// remplace le cache dès qu'elle aboutit.
  void invaliderPlageSommeil() {
    _plageSommeilCourante().ignore();
  }

  /// ★ R21 §3 — diagnostic en LECTURE SEULE de la plage réellement appliquée.
  ///
  /// Exposé uniquement pour permettre à un test de mesurer l'état du cache
  /// sans le modifier. Ne participe à aucune décision métier.
  PlageSommeil plageSommeilPourDiagnostic() => _plageSommeilCache;

  // ══════════════════════════════════════════════════════════════════════
  // ★ R21 §6 — MIGRATION de la file de notifications.
  //
  // Ancienne situation : le code écrivait la clé logique
  //   'flutter.hippique_pending_notifs'
  // que `shared_preferences` préfixait une seconde fois, produisant la clé
  // physique 'flutter.flutter.hippique_pending_notifs'. Kotlin, lui, lit
  // 'flutter.hippique_pending_notifs'. Les notifications n'étaient jamais lues.
  //
  // Règles de sécurité appliquées :
  //   1. On ne supprime l'ancienne clé QUE si la fusion a réellement abouti
  //      et que la relecture confirme la présence de toutes les entrées.
  //   2. Aucune entrée n'est perdue : les doublons (même id + même timestamp)
  //      sont fusionnés, pas écrasés.
  //   3. Une entrée illisible est CONSERVÉE telle quelle.
  //   4. La migration est idempotente : la relancer ne duplique rien.
  //   5. En cas d'interruption avant la suppression, l'ancienne clé reste
  //      présente et la migration sera rejouée au prochain démarrage.
  // ══════════════════════════════════════════════════════════════════════
  Future<bool> _migrerFileNotificationsSiBesoin(SharedPreferences prefs) async {
    // ★ R21 §7/C1a — LA MIGRATION PASSE PAR LE PROPRIÉTAIRE NATIF UNIQUE.
    //
    //   DÉFAUTS CORRIGÉS, dans l'ordre où ils ont été mesurés :
    //     1. La migration lisait et réécrivait `kCleLogiqueFileNotifs` HORS de
    //        la chaîne Dart, alors que l'enfilement et le retrait y passent :
    //        une migration concurrente d'un enfilement écrasait la notification
    //        tout juste ajoutée. La fusion étant calculée sur une lecture
    //        antérieure puis réécrite EN ENTIER, toute entrée apparue
    //        entre-temps était définitivement perdue.
    //     2. Même sérialisée côté Dart, elle restait exposée au Worker Kotlin et
    //        à la lecture d'un instantané Dart périmé (`_preferenceCache`).
    //
    //   La séquence complète — lire l'ancienne clé, lire la courante, fusionner
    //   avec déduplication, écrire, RELIRE pour vérifier, puis seulement
    //   supprimer l'ancienne clé — est désormais tenue d'un bloc par le natif.
    //   Aucune règle de fusion n'est modifiée : l'ordre (courantes puis
    //   anciennes), la clé `id@timestamp`, la conservation des entrées
    //   illisibles et la vérification avant suppression sont reproduits à
    //   l'identique dans `FileNotifsNative.migrer`.
    //
    //   En cas d'indisponibilité du natif, on ne migre PAS et on ne supprime
    //   RIEN : l'ancienne clé reste en place, la migration sera rejouée.
    final bool? resultat =
        await _enchainerEcritureFile<bool>(() async {
      if (_resetEnCours) return false;
      final ResultatFileNative r = await FileNotifsDart.migrer();
      if (r.estIndisponible) {
        debugPrint('AlertService[§6] migration NON effectuée : '
            'propriétaire natif indisponible (ancienne clé conservée)');
        return false;
      }
      if (r.motif == 'rien a migrer') return true;
      return r.ok;
    });
    return resultat ?? false;
  }

  /// Clé de déduplication d'une entrée, ou `null` si elle est illisible
  /// (auquel cas elle n'est jamais dédupliquée, donc jamais perdue).
  ///
  /// ⚠️ R21 §3 — Cette règle a été DÉPLACÉE dans `FileNotifsNative.migrer`,
  ///    seule autorité sur la migration. Cette fonction n'est conservée que
  ///    pour les tests qui vérifient la MÊME règle côté Dart. Elle ne participe
  ///    plus à aucune écriture : un seul propriétaire applique la règle.
  @visibleForTesting
  String? cleDedupPourTest(String s) => _cleDedupEntree(s);

  String? _cleDedupEntree(String s) {
    final e = EntreeNotifV2.decoder(s);
    if (e == null) return null;
    return '${e.id}@${e.timestampMs}';
  }

  /// Appel externe pour signaler un résultat de course
  /// L'ID est stable (basé sur courseKey + date du jour) pour éviter les doublons
  // ══════════════════════════════════════════════════════════════════════════
  // ★ GESTION DES FAVORIS POUR LE WORKER ARRIÈRE-PLAN (HippiqueWorker.kt)
  // ══════════════════════════════════════════════════════════════════════════

  /// Ajoute une course aux "favoris" pour que le Worker en arrière-plan
  /// surveille ses cotes et alerte si une bonne opportunité se présente.
  /// À appeler depuis l'UI quand l'utilisateur marque une course comme favorite.
  Future<void> ajouterFavoriPourWorker({
    required int numR,
    required int numC,
    required String nomCourse,
    required String hippodrome,
    required double scoreIA,
    String heure = '',      // ★ v9.5 : heure de départ pour alerte 10 min avant
    String distance = '',
    String prix = '',
  }) async {
    // ★ B5c — chemin d'écriture n°3 : passe par la barrière.
    await _ecrireProtege((prefs) async {
      final raw = prefs.getString(_favoritesKey) ?? '[]';
      final List<dynamic> list = json.decode(raw) as List<dynamic>;

      // Éviter les doublons
      list.removeWhere((e) =>
        (e as Map)['numR'] == numR && e['numC'] == numC);

      // ★ R21 §2 — RÉCUPÉRATION DE L'HEURE MANQUANTE DEPUIS UNE SOURCE FIABLE.
      //
      //   DÉFAUT MESURÉ : `heure` vaut `''` par défaut. Les deux producteurs
      //   Kotlin ignorent d'emblée un favori dont l'heure est vide
      //   (`heureStr.length < 5` dans `alerterDepartProchain`,
      //   `heureStr.isEmpty()` dans `alerter30MinAvantDepart`). Un favori
      //   enregistré sans heure rendait donc STRUCTURELLEMENT inatteignables
      //   le rappel 30 min et l'alerte 10 min.
      //
      //   SOURCE UNIQUE AUTORISÉE : `TrackedCourse`, déjà exploitée par
      //   l'application, jamais une donnée inventée. On ne retient la course
      //   que si son IDENTITÉ COMPLÈTE concorde :
      //     • même réunion   (numReunion == numR) ;
      //     • même course    (numCourse  == numC) ;
      //     • même DATE DE DÉPART — lue sur `tc.key`, qui vaut
      //       'R{numR}C{numC}_{ddmmyyyy}' (cf. `TrackedCourse.key`), donc la
      //       date réelle du départ et non la date du jour.
      //
      //   Ce que cela garantit vis-à-vis du « changement d'heure de départ » :
      //   un décalage HORAIRE de la même course est récupéré (c'est
      //   précisément une heure plus récente et fiable) ; un décalage de DATE
      //   ne l'est pas (l'identité datée ne concorde plus) et le favori
      //   conserve alors `''`. Dans les deux cas on n'écrit jamais une heure
      //   qui ne provienne pas de `TrackedCourse`.
      //
      //   Si aucune course ne concorde : on laisse `heure` tel quel (donc `''`).
      //   Ce n'est PAS un champ nouveau : `''` est le mécanisme d'heure
      //   inconnue DÉJÀ en place et déjà honoré par les deux producteurs
      //   natifs. Le favori est conservé, jamais supprimé.
      final String heureRetenue = _heureFiablePourFavori(
        heureFournie: heure,
        numR: numR,
        numC: numC,
      );

      list.add({
        'numR': numR,
        'numC': numC,
        'nomCourse': nomCourse,
        'hippodrome': hippodrome,
        'scoreIA': scoreIA,
        'heure': heureRetenue,  // ★ v9.5, complétée par R21 §2 si vide
        'distance': distance,   // ★ v9.5
        'prix': prix,           // ★ v9.5
        'dejaParI': false,
        'ajouteLe': DateTime.now().toIso8601String(),
      });

      // Garder les 20 derniers favoris max
      final trimmed = list.length > 20
          ? list.sublist(list.length - 20)
          : list;

      await _ecrireOuRefuser(prefs, _favoritesKey, json.encode(trimmed));
    });
  }

  /// ★ R21 §2 — heure de départ fiable d'un favori, ou `''` si inconnue.
  ///
  /// Ne PRÉSUPPOSE jamais une heure : elle ne peut provenir que d'un
  /// `TrackedCourse` dont l'identité complète (réunion + course + date de
  /// départ) concorde avec le favori. Aucune valeur n'est fabriquée, aucune
  /// valeur par défaut n'est appliquée.
  ///
  /// Rend `heureFournie` inchangé si elle est déjà renseignée : on ne remplace
  /// jamais une heure existante. Rend `''` si aucune source fiable ne concorde
  /// — `''` étant le mécanisme d'heure inconnue déjà honoré par Kotlin.
  String _heureFiablePourFavori({
    required String heureFournie,
    required int numR,
    required int numC,
  }) {
    // Une heure déjà transmise par l'appelant n'est jamais écrasée.
    if (heureFournie.trim().isNotEmpty) return heureFournie;

    TrackedCourse? correspondance;
    for (final tc in _trackedCourses.values) {
      if (tc.numReunion != numR || tc.numCourse != numC) continue;
      correspondance = tc;
      break;
    }
    if (correspondance == null) return '';

    // Identité datée : `key` = 'R{numR}C{numC}_{ddmmyyyy}'. On vérifie que la
    // date portée par la clé est bien celle du départ effectif, ce qui écarte
    // les courses homonymes d'un autre jour.
    final d = correspondance.heureDepart;
    final dateAttendue = '${d.day.toString().padLeft(2, '0')}'
        '${d.month.toString().padLeft(2, '0')}'
        '${d.year}';
    if (!correspondance.key.endsWith('_$dateAttendue')) return '';

    final h = d.hour.toString().padLeft(2, '0');
    final m = d.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  /// ★ AUDIT 24/12 — CORRECTION n°74 / n°67 : RETRAIT D'UN FAVORI EN PASSANT
  ///   PAR LE POINT D'ENREGISTREMENT UNIQUE DU SERVICE.
  ///
  ///   ── LE DÉFAUT MESURÉ ────────────────────────────────────────────────
  ///   `hippique_favorites_v1` était modifié par DEUX widgets qui écrivaient
  ///   directement dans `SharedPreferences` :
  ///     · `favori_button.dart::_retirerFavori()`  (n°74) affichait
  ///       « Retiré des favoris » après un `setString` dont le booléen était
  ///       jeté — faux succès si le magasin refusait ;
  ///     · `mes_paris_screen.dart::_supprimer()`   (n°67) retirait la ligne de
  ///       la liste en RAM puis écrivait sans consulter le booléen ni signaler
  ///       l'échec — la ligne disparaissait de l'écran alors que le favori
  ///       restait sur le disque (réapparition au prochain chargement).
  ///
  ///   ── POURQUOI CETTE MÉTHODE ICI, ET RIEN DE NOUVEAU ──────────────────
  ///   `AlertService` possède DÉJÀ la clé (`_favoritesKey`), la barrière
  ///   (B5c/R21), le helper TG74 (`_ecrireOuRefuser`) et le diagnostic
  ///   (`derniereErreurEcriture`). Les deux widgets réutilisent donc ce
  ///   chemin unique au lieu de dupliquer une écriture ou un mécanisme.
  ///
  ///   Rend `true` seulement si le magasin a CONFIRMÉ l'écriture. Le booléen
  ///   est propagé : l'appelant ne peut plus annoncer un retrait qui n'a pas
  ///   eu lieu.
  Future<bool> retirerFavori({required int numR, required int numC}) async {
    // ★ B5c — chemin d'écriture n°3bis : passe par la barrière, comme les
    //   quatre autres chemins qui touchent `_favoritesKey`.
    return _ecrireProtege((prefs) async {
      final raw = prefs.getString(_favoritesKey) ?? '[]';
      final List<dynamic> list = json.decode(raw) as List<dynamic>;
      list.removeWhere(
          (e) => (e as Map)['numR'] == numR && e['numC'] == numC);
      // TG74 : un refus du magasin devient une exception, que
      // `_executerEcriture` transforme en `false` et mémorise.
      await _ecrireOuRefuser(prefs, _favoritesKey, json.encode(list));
    });
  }

  /// Marque un favori comme "déjà parié" pour éviter les alertes redondantes.
  /// À appeler quand l'utilisateur place un pari sur cette course.
  Future<void> marquerFavoriCommeParI(int numR, int numC) async {
    // ★ B5c — chemin d'écriture n°4 : passe par la barrière.
    await _ecrireProtege((prefs) async {
      final raw = prefs.getString(_favoritesKey) ?? '[]';
      final List<dynamic> list = json.decode(raw) as List<dynamic>;
      for (final e in list) {
        if ((e as Map)['numR'] == numR && e['numC'] == numC) {
          e['dejaParI'] = true;
        }
      }
      await _ecrireOuRefuser(prefs, _favoritesKey, json.encode(list));
    });
  }

  /// Supprime les favoris des jours passés (nettoyage automatique).
  Future<void> nettoyerFavorisObsoletes() async {
    // ★ B5c — chemin d'écriture n°5 : passe par la barrière.
    await _ecrireProtege((prefs) async {
      final raw = prefs.getString(_favoritesKey) ?? '[]';
      final List<dynamic> list = json.decode(raw) as List<dynamic>;
      final hier = DateTime.now().subtract(const Duration(days: 1));
      list.removeWhere((e) {
        final ajouteLe = DateTime.tryParse((e as Map)['ajouteLe'] as String? ?? '');
        return ajouteLe != null && ajouteLe.isBefore(hier);
      });
      await _ecrireOuRefuser(prefs, _favoritesKey, json.encode(list));
    });
  }

  void signalerResultat({
    required String courseKey,
    required String nomCourse,
    required String hippodrome,
    required bool gagnant,
    required int? position,
    double? gainEstime,
    // ★ v3.0 : paramètres enrichis
    List<int> arriveeOfficielle = const [],
    double? miseEngagee,
    double? gainNet,
    String? nomCheval,
    int? numeroCheval,
    String? storageKeySuivi,
    String? jourProgramme,
  }) {
    if (!_config.activerResultats) return;

    final type = gagnant ? AlertType.resultatsGagnant : AlertType.resultatsPerdant;
    final now  = DateTime.now();
    final stableId = '${courseKey}_result_${now.year}${now.month}${now.day}';

    // ★ v3.0 : Construire une notification enrichie
    final String titre;
    final String message;

    if (gagnant) {
      final gainStr = gainNet != null && gainNet > 0
          ? '+${fmtEuros(gainNet)} €'
          : gainEstime != null && gainEstime > 0
              ? '+${fmtEuros(gainEstime)} €'
              : 'Vérifiez PMU';
      titre   = '🏆 GAGNÉ — $gainStr !';
      final chevalStr = (nomCheval != null && nomCheval.isNotEmpty)
          ? '$nomCheval (N°${numeroCheval ?? "?"}) '
          : '';
      final arriveeStr = arriveeOfficielle.isNotEmpty
          ? '\nArrivée : ${arriveeOfficielle.take(5).map((n) => "N°$n").join(" - ")}'
          : '';
      final miseStr = miseEngagee != null && miseEngagee > 0
          ? '\nMise : ${fmtEuros(miseEngagee)} € → Gain : $gainStr'
          : '';
      message = '$chevalStr$nomCourse\n$hippodrome$arriveeStr$miseStr';
    } else {
      final posStr = position != null ? ' (${position}e)' : '';
      final arriveeStr = arriveeOfficielle.isNotEmpty
          ? '\nArrivée : ${arriveeOfficielle.take(5).map((n) => "N°$n").join(" - ")}'
          : '';
      final miseStr = miseEngagee != null && miseEngagee > 0
          ? '\nMise perdue : ${fmtEuros(miseEngagee)} €'
          : '';
      titre   = '😔 Paris Perdu$posStr';
      message = '$nomCourse\n$hippodrome$arriveeStr$miseStr';
    }

    // Extraire numR et numC depuis courseKey (format R3C5_23042026)
    int? numR, numC;
    final mKey = RegExp(r'R(\d+)C(\d+)').firstMatch(courseKey);
    if (mKey != null) {
      numR = int.tryParse(mKey.group(1)!);
      numC = int.tryParse(mKey.group(2)!);
    }
    _addAlert(AppAlert(
      id:        stableId,
      type:      type,
      titre:     titre,
      message:   message,
      timestamp: now,
      numReunion: numR,
      numCourse:  numC,
      storageKeySuivi: storageKeySuivi,
      jourProgramme: jjmmaaaaDepuisDateStr(jourProgramme),
    ));
  }

  // ★ CHANTIER 2/3 ── Alerte de GAIN OFFICIEL TARDIF ───────────────────────
  //
  /// Émet LA notification de remontée tardive pour le ticket [idTicket].
  ///
  /// Rend `true` SEULEMENT si l'alerte a réellement été enregistrée ET que sa
  /// persistance a été confirmée par [_save]. Un `false` ne dit donc jamais
  /// « notification produite » : l'appelant (`ServiceGainsTardifs`) s'en sert
  /// pour décider de NE PAS poser son marqueur d'idempotence, afin que le
  /// ticket reste renotifiable au cycle suivant.
  ///
  /// ⚠️ IDENTIFIANT STABLE, JAMAIS HORODATÉ.
  ///    `signalerResultat` compose `'${courseKey}_result_${aaaa}${m}${j}'`,
  ///    ce qui autorise UNE alerte par course et par jour. Ici l'exigence est
  ///    « une seule par TICKET, à vie » : l'identifiant est donc dérivé du
  ///    seul `idTicket`. Deux cycles de détection, deux rafraîchissements, un
  ///    redémarrage ou une nouvelle récupération du même rapport produisent
  ///    le MÊME identifiant, donc une seule entrée (`_sentAlertIds` la
  ///    refuse, et `_addAlert` la refuse une seconde fois).
  ///
  /// ⚠️ CE QUE CETTE MÉTHODE NE FAIT PAS — ET NE DOIT JAMAIS FAIRE :
  ///    • elle n'écrit AUCUN montant, ne décide RIEN (une notification lue ou
  ///      fermée ne vaut ni acceptation ni refus) ;
  ///    • elle n'est PAS la preuve durable de l'idempotence : `_sentAlertIds`
  ///      et `_alerts` sont purgés (reset, plafond de 100, restauration). La
  ///      preuve durable est `MemoireGainsTardifsNotifies`, hors de ce fichier.
  Future<bool> emettreAlerteGainTardif({
    required String idTicket,
    required String titre,
    required String message,
    required int numReunion,
    required int numCourse,
    String? dateStrCourse,
    String? jourProgramme,
    bool confirmerPriseEnChargeNative = false,
  }) async {
    // Le filtre de configuration le plus proche du sens métier : un
    // utilisateur qui coupe les alertes de résultats ne veut pas non plus
    // être relancé sur un gain officiel. On n'invente pas de nouveau flag.
    if (!_config.activerResultats) return false;

    final id = 'gainTardif_$idTicket';
    // Déjà enregistrée (mémoire ou disque rechargé) : rien à refaire. On rend
    // `true` car la notification EXISTE — c'est un succès idempotent, pas un
    // échec, et le marqueur durable peut donc être posé sans mentir.
    if (_sentAlertIds.contains(id)) return true;

    _addAlert(AppAlert(
      id: id,
      type: AlertType.gainTardif,
      // ★ A31 — gain officiel : même réglage que les résultats.
      provenance: ProvenanceNotif.gainTardif,
      titre: titre,
      message: message,
      timestamp: DateTime.now(),
      numReunion: numReunion,
      numCourse: numCourse,
      dateStrCourse: dateStrCourse,
      // ★ MANDAT IDENTITE (§5.2) — jour OFFICIEL du programme, seulement s'il
      // est établi ; `null` ⇒ le champ n'est pas écrit (aucune réinterprétation
      // des anciennes notifications).
      jourProgramme:
          jjmmaaaaDepuisDateStr(jourProgramme) ??
          jjmmaaaaDepuisDateStr(dateStrCourse),
    ));

    // ⚠️ `_addAlert` ne rend rien et `_save()` est lancé sans être attendu à
    //    l'intérieur : on attend ICI la persistance réelle, puis on confirme
    //    par une relecture du disque. Un `setStringList` refusé sans exception
    //    est déjà transformé en `false` par `_save` (capture des six retours).
    final persiste = await _save();
    if (!persiste) return false;
    if (confirmerPriseEnChargeNative) {
      await attendreFinEmissions();
      if (!_sentAlertIds.contains(id)) return false;
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final brut = prefs.getStringList(_alertsKey) ?? const <String>[];
    for (final ligne in brut) {
      try {
        final j = json.decode(ligne) as Map<String, dynamic>;
        if (j['id'] == id) return true;
      } catch (_) {
        // Ligne illisible : elle ne prouve rien, on continue.
      }
    }
    return false;
  }

  // ★ v3.0 ── Alerte non-partant (appelée par DataRefreshService) ─────────
  //
  // ★ CHANTIER 2/3 — VIDE L'HISTORIQUE DES ALERTES, POUR LES TESTS SEULEMENT.
  //
  //  Il reproduit exactement ce que fait la purge réelle sur `_alerts` et
  //  `_sentAlertIds`, SANS toucher aux autres clés. Il permet donc de
  //  DÉMONTRER que l'idempotence des gains tardifs ne repose pas sur
  //  l'historique temporaire — ce qui est l'exigence du chantier.
  //
  //  ⚠️ Aucun écran, aucun service de production ne l'appelle.
  @visibleForTesting
  Future<void> reinitialiserHistoriquePourTest() async {
    // ⚠️ ARB-45 §5 — CETTE MÉTHODE NE VIDE **PAS** `_reservations`.
    //   Ce n'est pas un oubli : vider ici escamoterait le défaut (une
    //   réservation survivante resterait invisible), alors que la consigne dit
    //   « elle ne doit pas […] vider artificiellement les collections ». Un
    //   harnais qui veut partir d'un état propre doit ATTENDRE les émissions en
    //   vol (§5, `attendreEmissionsEnVolPourTest`), pas effacer leurs traces.
    _alerts.clear();
    _sentAlertIds.clear();
    notifyListeners();
    await _save();
  }

  /// ★ R21 §10.3 — Nombre d'identifiants de déduplication actuellement EN
  /// MÉMOIRE. Sert à prouver qu'un rechargement REMPLACE l'ensemble au lieu
  /// de l'accumuler. Aucun écran, aucun service de production ne l'appelle.
  @visibleForTesting
  int get nbSentIdsPourTest => _sentAlertIds.length;

  /// ★ ARB-45 §5 — ATTEND L'ACHÈVEMENT DES ÉMISSIONS RÉELLEMENT EN VOL.
  ///
  /// Ce que cette méthode fait : elle attend les véritables futures du
  /// registre [_emissionsEnVol], exactement comme le drain du reset attend
  /// [_ecrituresEnCours] (boucle + `Future.wait`, l.4527-4535).
  ///
  /// Ce qu'elle ne fait PAS, et qui est la raison d'être de cette liste :
  ///   • aucun `Future.delayed` — l'attente est un ÉVÉNEMENT, pas une durée ;
  ///   • aucun vidage de collection (`_reservations`, `_sentAlertIds`,
  ///     `_alerts` restent intacts : vider masquerait précisément le défaut
  ///     qu'on cherche, et fabriquerait un état que la production n'atteint
  ///     pas) ;
  ///   • aucune simulation de succès : si le natif n'a pas répondu, rien n'est
  ///     consommé et la réservation reste posée ;
  ///   • aucune décision métier : elle n'appelle ni `_addAlert`, ni `_save`,
  ///     ni `_sendNativeNotification`.
  ///
  /// Elle est donc une simple barrière d'observation, ce qui est exactement ce
  /// que le §5 autorise.
  @visibleForTesting
  Future<void> attendreEmissionsEnVolPourTest() => attendreFinEmissions();

  /// Drain réel utilisé avant la destruction du moteur d'arrière-plan.
  Future<void> attendreFinEmissions() async {
    // Boucle unique drainant DEUX registres jusqu'à ce que les deux soient
    // vides. `whenComplete` s'exécute en microtâche APRÈS la complétion, donc
    // un `Future.wait` unique peut se résoudre alors que le `remove` du
    // registre n'a pas encore tourné : même raison que le drain du reset.
    //
    // ★ POURQUOI [_ecrituresEnCours] S'Y AJOUTE, ET POURQUOI C'EST LICITE.
    //
    //   La chaîne d'émission se termine par `_save().ignore()` : la
    //   CONSOMMATION DURABLE est donc une écriture « fire-and-forget », que le
    //   §2 cite explicitement parmi les étapes à couvrir (« consommation
    //   durable de l'identifiant »). S'arrêter à `_emissionsEnVol` vide
    //   laisserait l'attente s'achever AVANT que le disque ne porte la
    //   consommation. MESURÉ : sans ce second drain, la contre-épreuve B-1
    //   lisait un disque encore vide (`Actual: []`) alors que la RAM était
    //   correcte.
    //
    //   Le contrat de `_ecrituresEnCours` le permet ici : il ne contient que
    //   des écritures SharedPreferences, qui se TERMINENT toujours — le reset
    //   le draine déjà sans interblocage (l.4527-4535). C'est exactement la
    //   différence de contrat qui interdit d'y enregistrer la chaîne
    //   d'émission elle-même : celle-ci contient un appel natif arbitraire
    //   (`showNotification`), que le reset ne doit jamais attendre.
    while (_emissionsEnVol.isNotEmpty || _ecrituresEnCours.isNotEmpty) {
      if (_emissionsEnVol.isNotEmpty) {
        final enVol = List<Future<void>>.from(_emissionsEnVol);
        try {
          await Future.wait(enVol);
        } catch (_) {
          // Une chaîne qui échoue ne doit jamais faire échouer l'attente.
          // L'erreur est déjà journalisée par le `catchError` de `_addAlert`.
        }
      }
      if (_ecrituresEnCours.isNotEmpty) {
        final ecritures = List<Future<bool>>.from(_ecrituresEnCours);
        try {
          await Future.wait(ecritures);
        } catch (_) {
          // Idem : une écriture qui échoue est déjà journalisée et mémorisée
          // par `_executerEcriture`.
        }
      }
    }
  }

  /// ★ DIAGNOSTIC TEMPORAIRE — contenu exact de l'ensemble de déduplication.
  ///
  /// Lit [\_sentAlertIds] en LECTURE SEULE (copie non modifiable). N'écrit
  /// rien, ne modifie aucune règle. Sert à établir QUEL identifiant est compté
  /// en trop lorsqu'une assertion de comptage échoue : un compteur ne dit pas
  /// sa composition, donc un `2` au lieu de `1` est ininterprétable sans elle.
  ///
  /// ⚠️ À RETIRER une fois le diagnostic clos. Aucun chemin de production ne
  /// l'appelle.
  @visibleForTesting
  List<String> get identifiantsConsommesPourDiag =>
      List<String>.unmodifiable(_sentAlertIds.toList()..sort());

  /// ★ ARB-45 — MARQUE UNE ALERTE COMME « NON PRISE EN CHARGE », ET LE PERSISTE.
  ///
  /// Réservé aux contre-épreuves de restauration. N'existe pas pour arranger
  /// une assertion : il rend l'état VRAI d'une émission encore en vol, dont on
  /// sait qu'elle n'a pas été délivrée. `priseEnCharge` vaut `true` par défaut
  /// à la construction (l.212), ce qui décrit une alerte dont l'émission a
  /// abouti ; pour une émission retenue, c'est faux.
  ///
  /// ⚠️ POURQUOI PAS UNE MUTATION DIRECTE DU CHAMP. `_load()` RELIT le disque
  ///    et réapplique `j['priseEnCharge'] as bool? ?? true` (l.250) : toute
  ///    mutation faite en RAM avant un `recharger()` est donc écrasée. Constaté
  ///    en exécution, pas supposé. Il faut donc écrire, puis relire.
  ///
  /// Ne touche ni l'identifiant, ni le message, ni le type : `_save()` réécrit
  /// l'historique avec la seule valeur `priseEnCharge` modifiée. Aucune règle
  /// de déduplication n'est altérée — la réconciliation de `_load()` (l.1035)
  /// exclut précisément les alertes non prises en charge, par conception.
  @visibleForTesting
  Future<void> marquerCommeNonPriseEnChargePourTest(String id) async {
    for (final AppAlert a in _alerts) {
      if (a.id == id) a.priseEnCharge = false;
    }
    await _save();
  }

  /// ★ R21 §10.3 — Émet une alerte par le chemin de PRODUCTION `_addAlert`
  /// (mêmes gardes, même persistance, même émission), et rend le `bool` réel.
  ///
  /// Ne contourne rien : construit un [AppAlert] minimal et le confie à
  /// `_addAlert`, exactement comme `signalerProgressionElo`. Utilisé pour
  /// prouver le sens de la déduplication après rechargement.
  @visibleForTesting
  Future<bool> emettreAlertePourTest({
    required String id,
    required String titre,
    required String message,
  }) async {
    final bool ok = _addAlert(AppAlert(
      id: id,
      type: AlertType.conseilIA,
      // ★ A31 — sonde de test du chemin de production ; provenance déclarée
      //   pour que la porte ne soit pas laissée « inconnue ».
      provenance: ProvenanceNotif.conseilIA,
      titre: titre,
      message: message,
      timestamp: DateTime.now(),
    ));
    return ok;
  }

  /// ★ R21 tour 5 (§6/C1a) — Points d'entrée de test pour LA FILE PERSISTÉE.
  ///
  /// Ces deux méthodes n'existent QUE pour permettre d'observer, depuis un
  /// test, la sérialisation RÉELLE de la file. Elles appellent le code de
  /// production à l'identique — `_enfilerNotifPersistee` et
  /// `_migrerFileNotificationsSiBesoin` — sans recopier une ligne de leur
  /// logique. Un test qui recopierait l'algorithme ne prouverait que sa
  /// propre copie.
  ///
  /// ⚠️ Aucun écran, aucun service de production ne les appelle.
  /// ★ R21 §3 — le doublon d'`enfilerNotifPourTest` a été SUPPRIMÉ : il n'y a
  ///   plus qu'UNE définition, celle qui passe par le propriétaire natif. Deux
  ///   définitions du même nom dans la même classe ne compilent pas, et un
  ///   test qui emprunterait un chemin distinct de la production ne prouverait
  ///   rien.
  @visibleForTesting
  Future<bool> migrerFilePourTest(SharedPreferences prefs) {
    return _migrerFileNotificationsSiBesoin(prefs);
  }

  /// Envoie une notification push quand un cheval est retiré/non-partant.
  /// ★ v10.20 FIX : respecte le filtre scope (favoris / suivies / toutes)
  ///
  /// ★ MANDAT CORRECTIF R2 (§2.2) — LE SUCCÈS N'EST ANNONCÉ QUE S'IL EST RÉEL.
  ///
  ///   DÉFAUT MESURÉ AVANT CORRECTION : `DataRefreshService._detecterNonPartants`
  ///   écrivait l'alerte PUIS affichait la bulle AVANT d'appeler
  ///   `reAnalyserCourse`, dont le bool de retour était ignoré. Le message
  ///   « Pronostic IA recalculé automatiquement. » était donc affiché même
  ///   lorsque le recalcul REFUSAIT (aucun partant actif, identité non
  ///   démontrée, reset en cours…).
  ///
  ///   APRÈS : le message dépend du résultat RÉEL du calcul, transmis par
  ///   l'appelant. Un appel direct sans preuve (anciens témoins, anciens
  ///   appelants) reçoit `false` — le seul défaut sûr.
  ///
  ///   [jourProgramme] est le jour OFFICIEL de la course effectivement
  ///   détectée (jamais l'heure, jamais une date lue dans une clé
  ///   historique). Le retrait est un événement de la COURSE ENTIÈRE :
  ///   aucun `storageKeySuivi` n'est écrit ici.
  void ajouterAlertNonPartant({
    required String alertId,
    required String courseKey,
    required String nomCourse,
    required String hippodrome,
    required String numsStr,
    bool recalculReel = false,
    String? jourProgramme,
  }) {
    // ★ v10.20 : vérifier le filtre scope AVANT d'envoyer la notification
    if (!_coursePasseFiltreByCourseKey(courseKey)) return;

    int? numR, numC;
    final mKey = RegExp(r'R(\d+)C(\d+)').firstMatch(courseKey);
    if (mKey != null) {
      numR = int.tryParse(mKey.group(1)!);
      numC = int.tryParse(mKey.group(2)!);
    }
    _addAlert(AppAlert(
      id:    alertId,
      type:  AlertType.courseImminente,
      // ★ A31 — événement de course SANS réglage dédié dans AlertConfig :
      //   aucun drapeau ne le commande, on n'en invente pas.
      provenance: ProvenanceNotif.nonPartant,
      titre: '⚠️ Non-partant(s) — $nomCourse',
      message: '$numsStr retiré(s) de $nomCourse\n'
               '$hippodrome\n'
               '${recalculReel
                   ? "Pronostic IA recalculé automatiquement."
                   : "Recalcul IA non confirmé."}',
      timestamp: DateTime.now(),
      numReunion: numR,
      numCourse:  numC,
      jourProgramme: jjmmaaaaDepuisDateStr(jourProgramme),
    ));
  }

  // ══════════════════════════════════════════════════════════════════════════
  // ★ R21 §ELO — ÉMISSION D'UNE NOTIFICATION « CHEVAL EN PROGRESSION ELO »
  //
  // POINT D'ENTRÉE PUBLIC unique de cette famille. Il n'existe pas de second
  // service de notifications : tout passe par `_addAlert`, donc par les mêmes
  // protections que les neuf autres types.
  //
  // CE QUI EST RÉUTILISÉ, SANS AUCUNE DUPLICATION :
  //   • `_config.activerProgressionElo`  — réglage dédié (voir `AlertConfig`) ;
  //   • déduplication par `id` dans `_addAlert` (`_sentAlertIds`), persistée
  //     dans `alert_sent_ids_v1` et donc conservée après redémarrage ;
  //   • `_resetEnCours` : aucune émission pendant un reset autorisé ;
  //   • `_save()` puis `_sendNativeNotification`, cette dernière appliquant la
  //     porte du mode Sommeil et la file persistée `hippique_pending_notifs`
  //     que le Worker Kotlin consomme.
  //
  // ★ DÉCISION UTILISATEUR (§3) — FILTRE DE PÉRIMÈTRE VOLONTAIREMENT NON APPLIQUÉ.
  //
  //   Ma version précédente appliquait `_coursePasseFiltreByCourseKey(courseKey)`,
  //   par analogie avec `ajouterAlertNonPartant`. C'ÉTAIT UNE CONTRADICTION avec
  //   la décision reçue : « la surveillance ELO doit fonctionner indépendamment
  //   des courses favorites, des courses suivies, des chevaux suivis
  //   manuellement. Un filtre existant ne doit pas contredire cette décision. »
  //
  //   Conséquence mesurée de mon ancienne version : un utilisateur ayant coché
  //   « alertes uniquement pour mes favoris » (structure PAR DÉFAUT de
  //   `AlertConfig` quand `scopeToutes` est décoché) ne recevait AUCUNE
  //   notification ELO, alors que la surveillance, elle, continuait de
  //   fonctionner — donc une fonctionnalité silencieusement inerte pour une
  //   partie des utilisateurs.
  //
  //   Le filtre est donc RETIRÉ de cette famille. Il reste appliqué, inchangé,
  //   aux familles auxquelles il appartient (non-partants, dernière chance,
  //   rappels de mise) : aucune de ces lignes n'est touchée.
  //
  //   ⚠️ CE QUI RESTE APPLIQUÉ : le réglage dédié, la déduplication, la porte
  //      de reset et le mode Sommeil. Rien d'autre n'est contourné.
  //
  // IDENTIFIANT DE DÉDUPLICATION — « une seule notification ELO par cheval et
  // par course » (§4) :
  //   `elo::<nomNormalisé>|<discipline>::<dateStr>::R<numR>C<numC>`
  //   Le nom normalisé et la discipline sont obtenus par les fonctions
  //   PUBLIQUES de `SurveillanceEloService`, c'est-à-dire exactement celles qui
  //   constituent la clé ELO : il n'existe pas deux normalisations.
  //   Conséquence mesurée et voulue : deux homonymes de disciplines
  //   différentes produisent DEUX identifiants, donc deux notifications — ce
  //   sont deux chevaux distincts au sens du système ELO.
  //
  // CE QU'ELLE NE FAIT PAS :
  //   • aucun calcul ELO, aucune lecture de rating, aucun recalcul de
  //     progression : les valeurs affichées sont celles de l'état surveillé,
  //     lui-même recopié d'`EloScore` ;
  //   • aucune influence sur les pronostics, le classement ou l'ordre des
  //     partants ;
  //   • aucune écriture dans la liste de surveillance (elle est en LECTURE) ;
  //   • aucune recherche par le seul nom : la correspondance est établie par
  //     l'appelant (`DataRefreshService`) sur la clé nom+discipline.
  //
  // Rend `true` si l'alerte a été effectivement soumise à `_addAlert`,
  // `false` si elle a été écartée (réglage désactivé, périmètre, doublon,
  // reset en cours). Ce booléen n'est pas une preuve d'affichage système :
  // il atteste seulement que l'alerte a franchi les portes de ce service.
  // ══════════════════════════════════════════════════════════════════════════
  bool signalerProgressionElo({
    required ChevalSurveille cheval,
    required String nomCourse,
    required String hippodrome,
    required String dateStr,
    required int numReunion,
    required int numCourse,
    DateTime? heureDepart,
  }) {
    // ── Porte 1 : le réglage dédié. Placée AVANT toute construction d'objet,
    //    comme `envoyerNotifResultatsDisponibles` le fait pour `activerResultats`.
    if (!_config.activerProgressionElo) return false;

    // ── ★ AUCUN filtre de périmètre ici (décision utilisateur §3).
    //    Les deux lignes ci-dessous REMPLACENT le filtre retiré :
    //      • la surveillance ELO est indépendante des favoris et des suivis ;
    //      • elle respecte en revanche le réglage dédié (porte 1) et la
    //        déduplication de `_addAlert`.
    //
    //    La seule condition conservée est l'existence d'une identité de course
    //    exploitable : sans `numReunion` ni `numCourse`, l'identifiant de
    //    déduplication serait ambigu (« une notification par cheval et par
    //    course » ne serait plus garanti). Ce n'est pas un filtre de
    //    périmètre, c'est une condition d'intégrité de l'identifiant.
    if (numReunion <= 0 || numCourse <= 0) return false;

    // ── Identité de déduplication. `nomNormalise` et `normaliserDiscipline`
    //    sont les fonctions publiques qui composent la clé ELO réelle.
    final String courseKey = 'R${numReunion}C$numCourse';
    final String id = 'elo::'
        '${SurveillanceEloService.nomNormalise(cheval.nom)}'
        '|${SurveillanceEloService.normaliserDiscipline(cheval.discipline)}'
        '::$dateStr::$courseKey';

    final EtatEloCheval etat = cheval.etat;
    final StringBuffer msg = StringBuffer()
      ..writeln('ELO : ${etat.ratingAffiche} — '
          'Progression : ${etat.progressionAffichee} points/mois')
      ..writeln('$nomCourse — $hippodrome')
      ..write('Réunion $numReunion, course $numCourse');
    if (heureDepart != null) {
      final String h = heureDepart.hour.toString().padLeft(2, '0');
      final String m = heureDepart.minute.toString().padLeft(2, '0');
      msg.write(' — départ $h:$m');
    }

    // `heureDepart` est transmis à la porte du mode Sommeil : ce type d'alerte
    // n'est PAS dans `typesLiesAuDepart`, il est donc conservé pour la sortie
    // de plage, jamais abandonné. On transmet quand même l'heure réelle :
    // c'est l'information exacte, et elle rend l'affichage correct.
    // ★ R21 §A3 — on PROPAGE le résultat réel de `_addAlert` au lieu de
    //   supposer un succès. Rend donc `false` sur doublon ou reset en cours.
    return _addAlert(AppAlert(
      id:          id,
      type:        AlertType.progressionElo,
      // ★ A31 — progression ELO : réglage `activerProgressionElo`.
      provenance: ProvenanceNotif.progressionElo,
      titre:       '📈 ${cheval.nom} — ELO en progression',
      message:     msg.toString(),
      timestamp:   DateTime.now(),
      numReunion:  numReunion,
      numCourse:   numCourse,
      dateStrCourse: dateStr,
      heureDepart: heureDepart,
    ));
  }

  /// ★ v9.79 : Notification "Résultats disponibles" — envoyée automatiquement
  /// quand DataRefreshService récupère des arrivées officielles PMU.
  /// Anti-doublon via _sentAlertIds : une seule notif push par journée calendaire.
  /// _addAlert() appelle déjà _sendNativeNotification() → push Android garanti.
  // ★ R21 §3 — `ajouterAlertConvergenceIACote()` SUPPRIMÉE (famille
  //   « convergence IA + cote »). Les mouvements de cote qui l'alimentaient
  //   restent calculés et stockés par `CoteTrackerService` : rien n'est perdu
  //   côté données ni côté IA.

  /// ★ v10.20 FIX : Résultats — toujours envoyé (pas de filtre par course,
  /// c'est une info globale de la journée, pas une alerte de course spécifique).
  /// En revanche, on ne l'envoie que si au moins un flag d'alerte est activé.
  Future<void> envoyerNotifResultatsDisponibles(int nbResultats) async {
    // ★ v10.20 : ne pas notifier si toutes les alertes sont désactivées
    final aucunFlag = !_config.scopeToutes && !_config.scopeFavoris && !_config.scopeSuivies;
    if (aucunFlag) return;
    // Les résultats sont une info globale → pas de filtre par course individuelle
    if (!_config.activerResultats) return;

    final now = DateTime.now();
    final dayKey = 'resultats_'
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';

    final label = nbResultats == 1
        ? '1 résultat officiel disponible'
        : '$nbResultats résultats officiels disponibles';

    _addAlert(AppAlert(
      id:        dayKey,
      type:      AlertType.courseImminente,
      // ★ A31 — résultats du jour : réglage `activerResultats`.
      provenance: ProvenanceNotif.resultats,
      titre:     '🏁 Résultats PMU du jour disponibles',
      message:   '$label — Ouvrez l\'onglet IA Stats pour lancer '
                 'l\'analyse et améliorer les pronostics.',
      timestamp: now,
    ));
  }

  /// Marquer toutes les alertes comme lues
  // ── ★ v10.23 : Alerte Conseil IA ─────────────────────────────────────────
  // Clé prefs pour mémoriser les courseKeys déjà notifiées (anti-spam)
  static const String _conseilIANotifiesKey = 'conseil_ia_notifies_v1';
  // Clé prefs pour le résumé matinal (1 seul par jour)
  static const String _conseilIAResumeDateKey = 'conseil_ia_resume_date';
  // Cache interne des courseKeys déjà notifiées ce jour
  final Set<String> _conseilIANotifies = {};

  /// Charge les courseKeys déjà notifiées depuis SharedPreferences.
  Future<void> _chargerConseilIANotifies() async {
    final prefs = await SharedPreferences.getInstance();
    final list  = prefs.getStringList(_conseilIANotifiesKey) ?? [];
    _conseilIANotifies.addAll(list);
  }

  /// Sauvegarde les courseKeys notifiées.
  /// ★ B5c — chemin d'écriture n°6 : passe par la barrière.
  Future<void> _sauvegarderConseilIANotifies() async {
    await _ecrireProtege((prefs) async {
      await _ecrireListeOuRefuser(
          prefs, _conseilIANotifiesKey, _conseilIANotifies.toList());
    });
  }

  /// Réinitialise les courseKeys notifiées (appelé au changement de jour).
  ///
  /// ★ B5c — chemin d'écriture n°7 : les DEUX écritures (`_date` et la liste)
  ///   sont regroupées dans UN SEUL bloc protégé. Séparées, un reset pourrait
  ///   s'intercaler entre les deux et laisser `_date` réapparaître sur le
  ///   disque sans sa liste. Groupées, le drain attend le bloc entier :
  ///   soit les deux écritures passent puis sont effacées, soit aucune.
  Future<void> _resetConseilIANotifiesIfNewDay() async {
    final prefs   = await SharedPreferences.getInstance();
    final today   = DateTime.now();
    final todayKey = '${today.year}${today.month.toString().padLeft(2, '0')}${today.day.toString().padLeft(2, '0')}';
    final stored  = prefs.getString('${_conseilIANotifiesKey}_date') ?? '';
    if (stored != todayKey) {
      _conseilIANotifies.clear();
      await _ecrireProtege((prefs) async {
        await _ecrireOuRefuser(prefs, '${_conseilIANotifiesKey}_date', todayKey);
        await _ecrireListeOuRefuser(
            prefs, _conseilIANotifiesKey, _conseilIANotifies.toList());
      });
    }
  }

  /// ★ v10.23 — Résumé matinal : combien de courses correspondent aux critères.
  /// Appelé à la 1ère connexion du jour depuis HomeScreen.
  /// Retourne le message IA à afficher dans la bulle (ou null si rien à dire).
  Future<String?> verifierCoursesConseilIA(List<ZtReunion> reunions) async {
    // ★ B5c : pendant le reset, aucune écriture `conseil_ia_resume_date` et
    //   aucune mutation de `_conseilIANotifies` ne doivent avoir lieu.
    if (_resetEnCours) return null;
    if (!_config.activerConseilIA) return null;
    await _resetConseilIANotifiesIfNewDay();
    await _chargerConseilIANotifies();

    final courses = _filtrerCoursesSelonCriteresConseils(reunions);

    // ── Résumé matinal (1 fois par jour) ────────────────────────────
    final prefs   = await SharedPreferences.getInstance();
    final today   = DateTime.now();
    final todayKey = '${today.year}${today.month.toString().padLeft(2, '0')}${today.day.toString().padLeft(2, '0')}';
    final resumeDate = prefs.getString(_conseilIAResumeDateKey) ?? '';
    String? messageBulle;

    if (resumeDate != todayKey) {
      // ★ B5c — chemin d'écriture n°8 : passe par la barrière.
      await _ecrireProtege((prefs) async {
        await _ecrireOuRefuser(prefs, _conseilIAResumeDateKey, todayKey);
      });
      if (courses.isEmpty) {
        messageBulle = '🎯 Aucune course ne correspond à tes critères pour aujourd\'hui.';
      } else {
        final n = courses.length;
        final noms = courses.take(2).map((c) => c.course.nom.split(' ').take(3).join(' ')).join(', ');
        messageBulle = '🎯 $n course${n > 1 ? 's correspondent' : ' correspond'} à tes critères aujourd\'hui : $noms${n > 2 ? '...' : ''}.';
      }
    }

    return messageBulle;
  }

  /// ★ v10.23 — Vérification continue : notifie seulement les NOUVELLES courses.
  /// Appelé à chaque refresh des données (DataRefreshService).
  Future<void> verifierNouvellesCoursesConseilIA(List<ZtReunion> reunions) async {
    // ★ B5c : pendant le reset, la boucle ne doit pas repartir — elle
    //   déclencherait `_addAlert` → `_save` (bloqué) mais aussi
    //   `_sauvegarderConseilIANotifies` après le drain.
    if (_resetEnCours) return;
    if (!_config.activerConseilIA) return;
    await _resetConseilIANotifiesIfNewDay();
    await _chargerConseilIANotifies();

    final courses = _filtrerCoursesSelonCriteresConseils(reunions);

    for (final item in courses) {
      // ★ v10.25 — Filtre périmètre : respecter scope favoris/suivies/toutes
      final courseKey = '${item.reunion.code}C${item.course.numCourse}';
      if (!_coursePasseFiltreByCourseKey(courseKey)) continue;

      final key = '${item.course.nom}_${item.reunion.lieu}';
      if (_conseilIANotifies.contains(key)) continue; // déjà notifié

      // ★ B5c — S1 : course déjà connue AVANT le dernier reset. On l'enregistre
      //   comme annoncée sans émettre d'alerte, pour ne pas rejouer une rafale
      //   sur des courses que l'utilisateur voyait déjà. `remove` (et non
      //   `contains`) garantit qu'une clé n'est tue qu'UNE fois : si elle
      //   réapparaît plus tard, elle suivra le chemin normal.
      //   Une course ABSENTE de cet instantané est réellement nouvelle → elle
      //   est notifiée normalement.
      //   ⚠️ R-21 : cet instantané vit en RAM ; il disparaît au redémarrage.
      //   Après un reset suivi d'une relance avant tout refresh, le premier
      //   refresh notifie une fois les courses du jour (limite documentée).
      if (_conseilIASilencieux.remove(key)) {
        _conseilIANotifies.add(key);
        continue;
      }

      _conseilIANotifies.add(key);

      // Score top 1
      final score = item.course.partantsParRangIA.isNotEmpty
          ? item.course.partantsParRangIA.first.scoreIA.round()
          : 0;
      final typePari = _getTypePariPourCourse(item.course);
      final alertId  = 'conseil_ia_${key.replaceAll(' ', '_')}';

      _addAlert(AppAlert(
        id:        alertId,
        type:      AlertType.conseilIA,
        // ★ A31 — conseil IA : réglage `activerConseilIA`.
        provenance: ProvenanceNotif.conseilIA,
        titre:     '🎯 Nouvelle course dans tes critères',
        message:   '${item.course.nom} — $score% confiance, $typePari\n${item.reunion.lieu} • ${item.course.heure}',
        timestamp: DateTime.now(),
      ));
    }

    if (courses.isNotEmpty) {
      await _sauvegarderConseilIANotifies();
    }
  }

  /// Filtre les courses selon les critères Conseils IA sauvegardés en prefs.
  List<({ZtCourse course, ZtReunion reunion})> _filtrerCoursesSelonCriteresConseils(
      List<ZtReunion> reunions) {
    // Lire les critères sauvegardés (même clés que conseils_screen.dart)
    return _coursesMatchingConseils;
  }

  // ★ v10.63 : caches synchrones pour bandeau Home (sans FutureBuilder)
  // mis à jour par recalculerCoursesConseilIA() après chaque refresh/changement.
  List<({ZtCourse course, ZtReunion reunion})> _coursesMatchingConseils    = [];
  List<({ZtCourse course, ZtReunion reunion})> _toutesCoursesConseilIALst  = [];
  bool     _conseilsFiltresActifs      = true;
  List<String> _conseilsFiltresTypes   = [];
  List<String> _conseilsFiltresHippos  = [];
  List<String> _conseilsFiltresDiscs   = [];
  int      _conseilsFiltresConfMin     = 0;

  // Getters synchrones utilisés par _buildBandeauConseilIA() via context.watch
  bool         get conseilsFiltresActifs      => _conseilsFiltresActifs;
  List<String> get conseilsFiltresTypesParis  => _conseilsFiltresTypes;
  List<String> get conseilsFiltresHippodromes => _conseilsFiltresHippos;
  List<String> get conseilsFiltresDisciplines => _conseilsFiltresDiscs;
  int          get conseilsFiltresConfianceMin => _conseilsFiltresConfMin;

  /// Toutes les courses IA disponibles AVANT filtres (bouton ON + aucun critère).
  List<({ZtCourse course, ZtReunion reunion})> get toutesCoursesConseilIA => _toutesCoursesConseilIALst;

  /// Recalcule les courses correspondant aux critères Conseils IA.
  /// ★ v10.63 : logique 3 états (OFF / ON+aucunCritère / ON+critères)
  /// Appelé après chaque refresh ET au retour de la page Conseils IA.
  Future<int> recalculerCoursesConseilIA(List<ZtReunion> reunions) async {
    final prefs = await SharedPreferences.getInstance();

    // ── Lire l'état bouton ON/OFF ──────────────────────────────────────
    final filtresActifs = prefs.getBool('conseils_filtres_actifs') ?? true;
    final types   = prefs.getStringList('conseils_filtres_types_paris')  ?? [];
    final hippos  = prefs.getStringList('conseils_filtres_hippodromes')  ?? [];
    final discs   = prefs.getStringList('conseils_filtres_disciplines')  ?? [];
    final confMin = prefs.getInt('conseils_filtres_confiance_min')       ?? 0;

    // Mettre à jour les caches synchrones (lus par le bandeau Home)
    _conseilsFiltresActifs   = filtresActifs;
    _conseilsFiltresTypes    = types;
    _conseilsFiltresHippos   = hippos;
    _conseilsFiltresDiscs    = discs;
    _conseilsFiltresConfMin  = confMin;

    // ── Construire la liste de TOUTES les courses IA (avant filtres) ──
    // Utilisée par le cas ON+aucun critère pour afficher le vrai total.
    final toutesIA = <({ZtCourse course, ZtReunion reunion})>[];
    for (final r in reunions) {
      for (final c in r.courses) {
        if (c.partants.isNotEmpty) toutesIA.add((course: c, reunion: r));
      }
    }
    _toutesCoursesConseilIALst = toutesIA;

    // ── État 1 : bouton OFF → liste vide (pas d'alerte Dernière chance) ──
    if (!filtresActifs) {
      _coursesMatchingConseils = [];
      notifyListeners();
      return 0;
    }

    // ── État 2 : bouton ON + aucun critère → toutes les courses IA ──
    // RÈGLE MÉTIER : ON sans critère = "Tous les conseils IA"
    final aucunCritere = types.isEmpty && hippos.isEmpty &&
        discs.isEmpty && confMin <= 0;
    if (aucunCritere) {
      _coursesMatchingConseils = toutesIA;
      notifyListeners();
      return toutesIA.length;
    }

    // ── État 3 : bouton ON + critères → filtrage ──────────────────────
    final result = <({ZtCourse course, ZtReunion reunion})>[];
    for (final r in reunions) {
      for (final c in r.courses) {
        if (c.partants.isEmpty) continue;
        final score    = c.partantsParRangIA.isNotEmpty
            ? c.partantsParRangIA.first.scoreIA : 0.0;
        final typePari = _getTypePariPourCourse(c);
        final hippo    = r.lieu.toUpperCase();
        final disc     = r.discipline.isEmpty ? ''
            : r.discipline[0].toUpperCase() + r.discipline.substring(1).toLowerCase();

        if (types.isNotEmpty   && !types.contains(typePari))  continue;
        if (confMin > 0        && score < confMin)            continue;
        if (hippos.isNotEmpty  && !hippos.contains(hippo))    continue;
        if (discs.isNotEmpty   && !discs.contains(disc))      continue;

        result.add((course: c, reunion: r));
      }
    }

    _coursesMatchingConseils = result;
    notifyListeners(); // met à jour le bandeau HomeScreen
    return result.length;
  }

  /// Getter public pour le bandeau HomeScreen (liste filtrée selon état actuel).
  List<({ZtCourse course, ZtReunion reunion})> get coursesConseilIA => _coursesMatchingConseils;

  /// Résumé des critères actifs pour l'affichage (rétrocompatibilité).
  /// ★ v10.63 : lit correctement le bouton ON/OFF ('conseils_filtres_actifs').
  Future<Map<String, dynamic>> getCriteresConseilIA() async {
    final prefs   = await SharedPreferences.getInstance();
    final actifs  = prefs.getBool('conseils_filtres_actifs') ?? true;
    final types   = prefs.getStringList('conseils_filtres_types_paris')  ?? [];
    final hippos  = prefs.getStringList('conseils_filtres_hippodromes')  ?? [];
    final discs   = prefs.getStringList('conseils_filtres_disciplines')  ?? [];
    final confMin = prefs.getInt('conseils_filtres_confiance_min')       ?? 0;
    return {
      'actifs':   actifs,   // bouton ON/OFF réel
      'types':    types,
      'hippos':   hippos,
      'discs':    discs,
      'confMin':  confMin,
    };
  }

  /// Calcule le type de pari recommandé pour une course.
  ///
  /// ★ CORRECTION BLOC 1 (BL1-A02 / BL1-A08 / BL1-A14 / BL3-A26) — SOURCE UNIQUE
  ///
  ///   AVANT : cette méthode était une COPIE de celle de `conseils_screen`
  ///   (son propre commentaire l'admettait : « copie de conseils_screen »),
  ///   donc une cascade FIGÉE n'ayant jamais accès aux seuils adaptatifs.
  ///   L'alerte « Dernière chance » pouvait donc annoncer un type de pari
  ///   différent de celui affiché par Best Bet pour la même course.
  ///
  ///   APRÈS : délégation à `cascadeRecommandation()`. Aucune valeur
  ///   numérique n'est modifiée ; les seuils appris sont enfin respectés par
  ///   les notifications comme par les écrans.
  String _getTypePariPourCourse(ZtCourse course) {
    final sorted = course.partantsParRangIA;
    if (sorted.isEmpty) return 'À surveiller';
    // ★ §3 DE L'ARBITRAGE — une alerte ne décide pas : elle LIT la décision
    //   prise à T0. Recalculer ici produirait une décision que ni l'écran, ni
    //   la fiche persistée ne connaissent.
    return deciderOuLire(course: course).recommandation.typePari;
  }

  // ★ R21 §1 — `_coteChuteNotifies` SUPPRIMÉ (ensemble anti-doublon de la
  //   famille « cote qui chute »). Aucun producteur ne subsistait après §3,
  //   donc il ne pouvait plus que rester vide.

  // ★ R21 §3 — `verifierCotesChute()` SUPPRIMÉE (famille « variation/chute
  //   de cote »). Aucun appelant n'existait. Les données de mouvement de cote
  //   restent acquises et stockées par `CoteTrackerService`.

  // ── ★ v10.24 : Feature #9 — Rappel quotidien à heure fixe ───────────────────
  /// Démarre ou redémarre le timer de rappel quotidien.
  /// Appelé à chaque modification de la config.
  void _demarrerRappelQuotidien() {
    _rappelTimer?.cancel();
    _rappelTimer = null;
    if (!_config.activerRappelQuotidien) return;

    // Vérifier toutes les minutes si l'heure de rappel est atteinte
    _rappelTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      _verifierRappelQuotidien();
    });
    _verifierRappelQuotidien();
  }

  void _verifierRappelQuotidien() {
    if (!_config.activerRappelQuotidien) return;
    final now = DateTime.now();
    if (now.hour != _config.rappelHeure || now.minute != _config.rappelMinute) return;

    // Anti-doublon : 1 rappel par jour
    final todayKey = 'rappel_quotidien_${now.year}${now.month.toString().padLeft(2,'0')}${now.day.toString().padLeft(2,'0')}';
    if (_sentAlertIds.contains(todayKey)) return;

    // Compter les courses disponibles aujourd'hui
    final nb = _coursesMatchingConseils.length;
    final nbStr = nb > 0 ? '$nb course${nb > 1 ? "s" : ""} dans tes critères' : 'Consulte les pronostics du jour';

    _addAlert(AppAlert(
      id:      todayKey,
      type:    AlertType.rappelMise,
      // ★ A31 — rappel quotidien : réglages `activerRappelQuotidien` +
      //   heure/minute. Ce n'est PAS un rappel de mise avant départ, même si
      //   le type historique est `rappelMise`.
      provenance: ProvenanceNotif.rappelQuotidien,
      titre:   '🌅 Bonjour — Pronostics du jour disponibles',
      message: '$nbStr\nOuvre l\'app pour voir les conseils IA.',
      timestamp: now,
    ));
  }

  void markAllRead() {
    for (final a in _alerts) {
      a.isRead = true;
    }
    notifyListeners();
    _save();
  }

  void markRead(String id) {
    final idx = _alerts.indexWhere((a) => a.id == id);
    if (idx >= 0) {
      _alerts[idx].isRead = true;
      notifyListeners();
      _save();
    }
  }

  /// Supprimer une alerte individuelle par son ID
  void deleteAlert(String id) {
    _alerts.removeWhere((a) => a.id == id);
    notifyListeners();
    _save();
  }

  void clearHistory() {
    _alerts.clear();
    _sentAlertIds.clear();
    notifyListeners();
    _save();
  }

  // ── Watchdog : vérifie les alertes toutes les 60 secondes ────────────────

  void _startWatchdog() {
    _watchdogTimer?.cancel();
    _watchdogTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      _checkAlerts();
    });
    // ★ v10.24 : démarrer le timer de rappel quotidien
    _demarrerRappelQuotidien();
    // Vérifier immédiatement
    _checkAlerts();
  }

  /// ★ v10.16 : Filtre multi-flags — OR entre les options cochées.
  /// Si aucun flag activé → fallback toutes les courses (sécurité).
  /// scopeToutes  = true → toujours accepté
  /// scopeSuivies = true → accepté si mise engagée > 0
  /// scopeFavoris = true → accepté si dans hippique_favorites_v1
  bool _coursePasseFiltre(TrackedCourse tc) {
    // Fallback : si aucune case cochée, on laisse tout passer
    final aucunFlag = !_config.scopeToutes && !_config.scopeFavoris && !_config.scopeSuivies;
    if (aucunFlag || _config.scopeToutes) return true;

    // Vérification favoris
    if (_config.scopeFavoris) {
      final estFavori = _favorisSet.any(
        (f) => f['numR'] == tc.numReunion && f['numC'] == tc.numCourse,
      );
      if (estFavori) return true;
    }

    // Vérification suivies (avec mise engagée)
    if (_config.scopeSuivies) {
      if (tc.miseEngagee != null && tc.miseEngagee! > 0) return true;
    }

    return false;
  }

  /// ★ v9.94 : Accès public pour data_refresh_service (bulles nonPartant scope)
  bool coursePasseFiltrePublic(String courseKey) => _coursePasseFiltreByCourseKey(courseKey);

  /// ★ v10.20 — Variante du filtre scope utilisant directement la courseKey
  /// (format "R{n}C{n}...") pour les alertes externes (non-partants, convergence).
  /// Utilisée par ajouterAlertNonPartant() et ajouterAlertConvergenceIACote()
  /// qui reçoivent une courseKey mais pas un objet TrackedCourse.
  bool _coursePasseFiltreByCourseKey(String courseKey) {
    // Fallback sécurité : aucun flag → laisser passer
    final aucunFlag = !_config.scopeToutes && !_config.scopeFavoris && !_config.scopeSuivies;
    if (aucunFlag || _config.scopeToutes) return true;

    // Extraire numR / numC depuis la courseKey (ex: "R3C5_...")  
    final m = RegExp(r'R(\d+)C(\d+)').firstMatch(courseKey);
    final numR = m != null ? int.tryParse(m.group(1)!) : null;
    final numC = m != null ? int.tryParse(m.group(2)!) : null;

    // Vérification favoris : numR + numC dans _favorisSet
    if (_config.scopeFavoris && numR != null && numC != null) {
      final estFavori = _favorisSet.any(
        (f) => f['numR'] == numR && f['numC'] == numC,
      );
      if (estFavori) return true;
    }

    // Vérification suivies : course présente dans _trackedCourses avec mise > 0
    if (_config.scopeSuivies) {
      final tc = _trackedCourses.values.where((t) =>
        t.numReunion == numR && t.numCourse == numC
      ).firstOrNull;
      if (tc != null && tc.miseEngagee != null && tc.miseEngagee! > 0) return true;
    }

    return false;
  }

  // Cache des favoris chargé au démarrage et mis à jour en tâche de fond
  List<Map<String, dynamic>> _favorisSet = [];

  /// Recharge le cache des favoris depuis SharedPreferences
  Future<void> _rechargerFavoris() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_favoritesKey) ?? '[]';
      final List<dynamic> list = json.decode(raw) as List<dynamic>;
      _favorisSet = list.cast<Map<String, dynamic>>();
    } catch (_) {}
  }

  void _checkAlerts() {
    // Rafraîchir le cache favoris de manière asynchrone à chaque cycle
    _rechargerFavoris();
    // ★ v10.24 : vérification rappel quotidien
    _verifierRappelQuotidien();
    final now = DateTime.now();

    // ★ v10.24 : Feature #10 — Alerte "Dernière chance"
    // Vérifier les courses des critères Conseils IA qui partent dans 25-35 min
    // et pour lesquelles aucun pari n'a encore été enregistré
    if (_config.activerDerniereChance) {
      for (final item in _coursesMatchingConseils) {
        // ★ v10.25 — Filtre périmètre : respecter scope favoris/suivies/toutes
        final courseKeyDC = '${item.reunion.code}C${item.course.numCourse}';
        if (!_coursePasseFiltreByCourseKey(courseKeyDC)) continue;

        final diffMin = item.course.heureDateTime.difference(now).inMinutes;
        // Fenêtre 25-35 min avant départ
        if (diffMin < 25 || diffMin > 35) continue;

        // Vérifier qu'aucun pari n'est déjà enregistré pour cette course
        //
        // ★ MANDAT IDENTITE (§5.2) — l'ancienne comparaison `numCourse` +
        //   `hippodrome` (C + nom d'hippodrome) rapprochait le suivi d'une
        //   AUTRE course : deux courses de même numéro dans deux réunions du
        //   même hippodrome, ou la même course un autre jour, supprimaient
        //   l'alerte légitime. L'identité se démontre désormais par le triplet
        //   OFFICIEL (jour du programme + code réunion + n° course) via
        //   `identiteCourseDemontree`. Une identité indéterminée ne supprime
        //   pas l'alerte : elle ne démontre rien.
        final estMise = _trackedCourses.values.any((tc) =>
          tc.miseEngagee != null &&
          tc.miseEngagee! > 0 &&
          identiteCourseDemontree(
            numReunionTicket: tc.numReunion,
            numCourseTicket: tc.numCourse,
            jourProgrammeTicket: tc.jourProgramme,
            codeReunionCourse: item.reunion.code,
            numCourseCourse: item.course.numCourse,
            jourProgrammeCourse: item.course.jourProgrammeJjmmaaaa,
          )
        );
        if (estMise) continue;

        final alertId = 'derniere_chance_${item.course.nom}_${item.reunion.lieu}_${now.year}${now.month}${now.day}';
        final top = item.course.partantsParRangIA.isNotEmpty
            ? item.course.partantsParRangIA.first
            : null;
        final topStr = top != null
            ? ' — N°${top.numero} ${top.nom} (${top.scoreIA.round()}%)'
            : '';

        _addAlert(AppAlert(
          id:      alertId,
          type:    AlertType.derniereChance,
          // ★ A31 — dernière chance : réglage `activerDerniereChance`.
          provenance: ProvenanceNotif.derniereChance,
          titre:   '⏰ Dernière chance ! Départ dans $diffMin min',
          message: '${item.course.nom}$topStr\n'
                   '${item.reunion.lieu} • ${item.course.heure}\n'
                   'Cette course est dans tes critères — tu n\'as pas encore misé.',
          timestamp: now,
        ));
      }
    }

    for (final tc in _trackedCourses.values) {
      // ── Filtre périmètre : sauter les courses hors scope ──
      if (!_coursePasseFiltre(tc)) continue;
      final diff = tc.heureDepart.difference(now);
      final diffMin = diff.inMinutes;

      // Alerte imminente (X min avant)
      // ★ v9.93 : UNE SEULE alerte par course — ID fixe basé sur la course uniquement.
      // L'ancien système de "tranches" générait 2-3 alertes (10 min + 5 min + 1 min)
      // car chaque tranche produisait un ID différent (_imminent_t2, _imminent_t1…).
      // Désormais l'ID est stable toute la durée d'approche → 1 seule entrée dans la liste.
      if (_config.activerCourseImminente) {
        final threshold = _config.minutesAvantDepart;
        if (diffMin <= threshold && diffMin > 0) {
          // ID stable : ne change jamais pour cette course → _addAlert est idempotent
          final alertId = '${(tc.storageKey ?? tc.key)}_imminent';
          // ★ v9.94 Amél. 5 : Ligne cheval parié OU favori IA
          final String favorIaLine;
          if (tc.nomCheval != null) {
            // Pari existant : nom du cheval + score IA si disponible
            final scoreStr = (tc.scoreIA > 0)
                ? ' (${tc.scoreIA.round()} pts IA)'
                : '';
            favorIaLine = 'Votre cheval : ${tc.nomCheval}$scoreStr';
          } else {
            // Pas de pari : chercher le favori IA depuis la mémoire
            //
            // ★ BLOC 3 / LOT 2 — A05/A29 (famille F1, site 4).
            //   AVANT : `'R${tc.numReunion}C${tc.numCourse}'` — clé SANS DATE.
            //   Or `IaMemoryService` n'enregistre QUE des clés datées
            //   (`ia_memory_service.dart:9380` : `R{nR}C{nC}_JJMMAAAA`, et
            //   `alert_service.dart:5285` : même format). `getPronostic` fait
            //   un `firstWhere(p.courseKey == courseKey)` STRICT : la clé non
            //   datée ne correspondait donc JAMAIS — le favori IA n'était
            //   jamais affiché dans cette alerte (défaut déterministe).
            //   APRÈS : clé datée, construite avec le helper centralisé ;
            //   si la date est inexploitable, la clé historique (non datée)
            //   est conservée et le `getPronostic` rend `null` comme avant :
            //   aucune donnée n'est inventée.
            //   ★ MANDAT CORRECTIF (4ᵉ passe) : LE REPLI SUR LE JOUR CIVIL DE
            //   `heureDepart` EST SUPPRIMÉ. Il forgeait `28122026` pour une
            //   course du programme du 27/12 partie le 28/12 à 00h15, et
            //   affichait donc le favori IA d'une AUTRE journée dans l'alerte.
            //   La clé mémoire est une IDENTITÉ : elle vient du seul jour du
            //   programme. Sans lui, la clé historique non datée est conservée
            //   (`getPronostic` rend `null`) — aucune date inventée.
            //   ★ A48 : `iaMemKey` n'est plus une preuve d'identité. La clé
            //   utilisée est décidée par l'autorité centrale
            //   (`verifierCleMemoireIa`) : la clé historique n'est retenue que
            //   si elle CONCORDE avec le jour du programme + réunion + course ;
            //   sinon la clé canonique est construite depuis la seule identité
            //   officielle ; sans identité démontrée, aucune lecture (`null`).
            final CleMemoireIa decisionCle =
                verifierCleMemoireIa(
              iaMemKey: tc.iaMemKey,
              numReunion: tc.numReunion,
              numCourse: tc.numCourse,
              jourProgramme: tc.jourProgramme,
              ecriture: false,
            );
            final String? courseKey = decisionCle.cle;
            final prono = courseKey == null
                ? null
                : IaMemoryService.instance.getPronostic(courseKey);
            if (prono != null &&
                prono.favoriIaNom != null &&
                prono.favoriIaNom!.isNotEmpty) {
              // Récupérer le score du favori (numéro le mieux classé dans scoresIA)
              double scoreFavori = 0;
              if (prono.scoresIA.isNotEmpty) {
                scoreFavori = prono.scoresIA.values
                    .reduce((a, b) => a > b ? a : b);
              }
              final scoreStr = scoreFavori > 0
                  ? ' (${scoreFavori.round()} pts)'
                  : '';
              favorIaLine = '⭐ Favori IA : ${prono.favoriIaNom}$scoreStr';
            } else {
              favorIaLine = '';
            }
          }
          _addAlert(AppAlert(
            id: alertId,
            type: AlertType.courseImminente,
            // ★ A31 — annonce « dans X minutes » : réglage
            //   `activerCourseImminente` + `minutesAvant`.
            provenance: ProvenanceNotif.courseImminente,
            titre: '⏰ Départ dans $diffMin min',
            message: '${tc.nomCourse}\n${tc.hippodrome} — ${_formatHeure(tc.heureDepart)}'
                     '${favorIaLine.isNotEmpty ? "\n$favorIaLine" : ""}',
            timestamp: now,
            numReunion: tc.numReunion,
            numCourse:  tc.numCourse,
            dateStrCourse: _dateStrYYYYMMDD(tc.heureDepart),
            jourProgramme: _jourProgrammeOfficiel(tc),
            storageKeySuivi: tc.storageKey,
            heureDepart: tc.heureDepart,
          ));
        }
      }

      // Alerte départ (dans la minute qui suit l'heure prévue)
      if (_config.activerCourseCommence) {
        if (diffMin <= 0 && diffMin >= -2) {
          // ★ v9.94 Amél. 5 (cohérence) : cheval parié OU favori IA au départ
          final String selectionDepart;
          if (tc.nomCheval != null) {
            selectionDepart = 'Votre sélection : ${tc.nomCheval}';
          } else {
            // ★ BLOC 3 / LOT 2 — A05/A29 (famille F1, site 5) : même correction
            //   que le site 4 — la clé mémoire doit porter la date.
            //   ★ MANDAT CORRECTIF (4ᵉ passe) : le repli sur le jour civil de
            //   `heureDepart` est supprimé ici aussi — voir le site 4.
            //   ★ A48 : même autorité centrale qu'au site 4 — aucune clé
            //   historique contradictoire n'est exploitée comme identité.
            final CleMemoireIa decisionCleD =
                verifierCleMemoireIa(
              iaMemKey: tc.iaMemKey,
              numReunion: tc.numReunion,
              numCourse: tc.numCourse,
              jourProgramme: tc.jourProgramme,
              ecriture: false,
            );
            final String? courseKeyD = decisionCleD.cle;
            final pronoD = courseKeyD == null
                ? null
                : IaMemoryService.instance.getPronostic(courseKeyD);
            if (pronoD != null &&
                pronoD.favoriIaNom != null &&
                pronoD.favoriIaNom!.isNotEmpty) {
              selectionDepart = '⭐ Favori IA : ${pronoD.favoriIaNom}';
            } else {
              selectionDepart = '';
            }
          }
          _addAlert(AppAlert(
            id: '${(tc.storageKey ?? tc.key)}_depart_${tc.heureDepart.day}${tc.heureDepart.hour}${tc.heureDepart.minute}',
            type: AlertType.courseCommence,
            // ★ A31 — DÉPART EFFECTIF : réglage `activerCourseCommence`.
            //   Réduit à `depart10` par la catégorisation — la provenance est
            //   donc ce qui permet de le distinguer des rappels `rappelMise`.
            provenance: ProvenanceNotif.courseCommence,
            titre: '🏇 C\'est parti !',
            message: '${tc.nomCourse} démarre maintenant !'
                     '${selectionDepart.isNotEmpty ? "\n$selectionDepart" : ""}\n'
                     '${tc.hippodrome}',
            timestamp: now,
            numReunion: tc.numReunion,
            numCourse:  tc.numCourse,
            dateStrCourse: _dateStrYYYYMMDD(tc.heureDepart),
            jourProgramme: _jourProgrammeOfficiel(tc),
            storageKeySuivi: tc.storageKey,
            heureDepart: tc.heureDepart,
          ));
        }
      }

      // Alerte en cours — UNE SEULE notification par course (ID fixe, sans diffMin)
      if (_config.activerCourseEnCours) {
        if (diffMin < -2 && diffMin > -30) {
          // ★ Fix doublon : alertId fixe basé sur la clé de course uniquement
          // L'ancienne formule `_encours_${diffMin ~/ 3}` générait un nouvel ID
          // à chaque cycle (ex: _encours_-1, _encours_-2…) → spam de notifications.
          // Désormais l'ID est stable : une seule alerte par course.
          // ★ Fix alertes doublons : storageKey unique par pari
          final alertId = '${(tc.storageKey ?? tc.key)}_encours';
          _addAlert(AppAlert(
            id: alertId,
            type: AlertType.courseEnCours,
            // ★ A31 — course en cours : réglage `activerCourseEnCours`.
            provenance: ProvenanceNotif.courseEnCours,
            titre: '🔴 Course en cours',
            message: '${tc.nomCourse} — ${tc.hippodrome}\n'
                     '${tc.nomCheval != null ? "Votre cheval : ${tc.nomCheval}" : ""}',
            timestamp: now,
            numReunion: tc.numReunion,
            numCourse:  tc.numCourse,
            dateStrCourse: _dateStrYYYYMMDD(tc.heureDepart),
            jourProgramme: _jourProgrammeOfficiel(tc),
            storageKeySuivi: tc.storageKey,
            heureDepart: tc.heureDepart,
          ));
        }
      }

      // ── Récupération automatique du résultat ──────────────────────────
      // ★ Fix délai : on tente l'API dès -10 min (résultats PMU souvent dispo à H+5/10)
      // L'ancienne valeur -25 retardait inutilement la clôture du pari.
      // En cas d'échec (API pas encore prête) le resultKey est retiré → retry au prochain cycle.
      if (_config.activerResultats && diffMin <= -10) {
        // ★ Fix : storageKey unique pour le résultat de chaque pari
        final resultKey = '${(tc.storageKey ?? tc.key)}_${tc.heureDepart.day}${tc.heureDepart.month}${tc.heureDepart.year}';
        // ★ MANDAT 23/12 — TROIS ÉTATS, TROIS CONDITIONS, JAMAIS CONFONDUS :
        //   ① déjà TERMINÉ (résultat définitif traité) → on ne redemande rien ;
        //   ② déjà EN COURS (une sollicitation est en vol) → on ne double pas ;
        //   ③ sinon → on sollicite. La clé n'est AJOUTÉE à `_resultatsVerifies`
        //      que par le chemin qui a réellement traité un résultat définitif.
        //
        //   ⚠️ DÉLAI CONSERVÉ : `diffMin <= -10` est INCHANGÉ (même fenêtre).
        if (!_resultatsVerifies.contains(resultKey) &&
            !_resultatsEnCours.contains(resultKey)) {
          _resultatsEnCours.add(resultKey);
          // ★ MANDAT 23/12 — LE VERROU DE CONCURRENCE EST LIBÉRÉ À LA SORTIE,
          //   QUELLE QUE SOIT L'ISSUE. La clé n'est AJOUTÉE à
          //   `_resultatsVerifies` que par le chemin qui a réellement traité un
          //   résultat DÉFINITIF (voir la fin de `_fetchResultatAuto`).
          //   `whenComplete` s'exécute aussi en cas d'exception : une tentative
          //   infructueuse ne consomme donc jamais la possibilité de réessayer.
          final Future<void> vol = _fetchResultatAuto(tc, resultKey)
              .whenComplete(() => _resultatsEnCours.remove(resultKey));
          // ★ MANDAT CORRECTIF (§3) — le future est AUSSI enregistré dans le
          //   registre d'OBSERVATION [_resultatsEnVol], pour qu'un témoin
          //   puisse attendre un ÉVÉNEMENT (« la récupération est terminée »)
          //   au lieu d'une durée arbitraire. Aucun effet sur la production :
          //   ce registre n'est jamais attendu par un chemin métier. Le
          //   retrait a lieu dans `whenComplete`, donc après la complétion.
          _resultatsEnVol.add(vol);
          vol.whenComplete(() => _resultatsEnVol.remove(vol));
          unawaited(vol);
        }
      }

      // ── Détection DQ / Retrait / Blessure PENDANT la course ──────────
      // Polling léger : on interroge l'API statuts uniquement pendant
      // la fenêtre [-2 min … -30 min] pour détecter les chevaux hors course.
      // Quand un nouveau DQ est détecté : notification + re-analyse IA.
      if (diffMin < -1 && diffMin > -35) {
        _detecterDisqPendantCourse(tc);
      }
    }
    notifyListeners();
  }

  // ── Détection des DQ / Retraits / Blessures en cours de course ─────────────
  /// Interroge l'API statuts des partants pendant la course.
  /// Si un nouveau cheval est DQ/ARRETE/TOMBE par rapport au dernier état connu :
  ///  1. Envoie une notification "Alerte DQ"
  ///  2. Déclenche la re-analyse IA sans ce cheval
  ///
  /// Fréquence : appelé à chaque tick du watchdog (60 s) pendant [-2 … -35 min]
  /// mais le polling réseau n'est fait qu'une fois par minute (protection anti-spam).
  Future<void> _detecterDisqPendantCourse(TrackedCourse tc) async {
    // ★ MANDAT IDENTITE (§4.1) — L'IDENTITE EST LE JOUR OFFICIEL DU PROGRAMME,
    //   jamais l'instant du depart. Sans jour de programme ETABLI, aucune
    //   acquisition n'est engagee (aucune date n'est invente depuis
    //   `heureDepart`). La cle de deduplication est elle aussi datee par le
    //   jour du programme, ce qui separe deux courses de memes numeros a deux
    //   jours differents.
    final jourProgramme = jjmmaaaaDepuisDateStr(tc.jourProgramme);
    if (jourProgramme == null) return;
    final courseKey = 'R${tc.numReunion}C${tc.numCourse}_$jourProgramme';

    // Anti-spam : une seule requête à la fois par course
    if (_reanalyseEnCours.contains(courseKey)) return;
    _reanalyseEnCours.add(courseKey);

    try {
      final statuts = await ZoneTurfService.chargerStatutsPartants(
        heureDepart: tc.heureDepart,
        numReunion: tc.numReunion,
        numCourse: tc.numCourse,
        dateStrProgramme: jourProgramme,
      );

      if (statuts == null) return;

      // Statuts "hors course" qu'on veut détecter
      const statutsHorsCourse = {
        'DISQUALIFIE', 'DISQUALIFIED', 'ARRETE', 'TOMBE', 'NON_PARTANT', 'RETRAIT'
      };

      // Numéros actuellement hors course selon l'API
      final nouveauxHorsCourse = <int>[];
      for (final entry in statuts.entries) {
        if (statutsHorsCourse.contains(entry.value.toUpperCase())) {
          nouveauxHorsCourse.add(entry.key);
        }
      }

      if (nouveauxHorsCourse.isEmpty) return;

      // Comparer avec ce qu'on connaît déjà pour cette course
      final dejaConnus = _disqDetectes[courseKey] ?? {};
      final vraimentNouveaux = nouveauxHorsCourse
          .where((n) => !dejaConnus.contains(n))
          .toList();

      if (vraimentNouveaux.isEmpty) return;

      // Mettre à jour notre état connu
      _disqDetectes[courseKey] = {...dejaConnus, ...vraimentNouveaux};

      // Séparer DQ (pendant la course) des retraits (avant départ)
      final disqPendant = <int>[];
      final retraitsAvant = <int>[];
      for (final n in vraimentNouveaux) {
        final s = statuts[n]?.toUpperCase() ?? '';
        if (s == 'NON_PARTANT' || s == 'RETRAIT') {
          retraitsAvant.add(n);
        } else {
          disqPendant.add(n);
        }
      }

      // ── Notification utilisateur ──────────────────────────────────────
      if (disqPendant.isNotEmpty) {
        final numsStr = disqPendant.map((n) => 'N°$n').join(', ');
        final alertId = '${courseKey}_disq_${disqPendant.join("_")}';
        _addAlert(AppAlert(
          id: alertId,
          type: AlertType.courseEnCours,
          // ★ A31 — disqualification : événement sans réglage dédié.
          provenance: ProvenanceNotif.disqualification,
          titre: '⚠️ Disqualification — ${tc.nomCourse}',
          message: '$numsStr disqualifié(s) dans ${tc.nomCourse}\n'
                   '${tc.hippodrome}\n'
                   'Nouveau pronostic IA en cours de calcul…',
          timestamp: DateTime.now(),
          numReunion: tc.numReunion,
          numCourse:  tc.numCourse,
          dateStrCourse: _dateStrYYYYMMDD(tc.heureDepart),
          jourProgramme: _jourProgrammeOfficiel(tc),
        ));
        if (kDebugMode) {
          if (kDebugMode) debugPrint('[AlertService] DQ détecté: $numsStr dans $courseKey');
        }
      }

      if (retraitsAvant.isNotEmpty) {
        final numsStr = retraitsAvant.map((n) => 'N°$n').join(', ');
        final alertId = '${courseKey}_retrait_${retraitsAvant.join("_")}';
        _addAlert(AppAlert(
          id: alertId,
          type: AlertType.courseImminente,
          // ★ A31 — retrait : événement sans réglage dédié.
          provenance: ProvenanceNotif.retrait,
          titre: '⚠️ Retrait — ${tc.nomCourse}',
          message: '$numsStr retiré(s) de ${tc.nomCourse}\n'
                   '${tc.hippodrome}\n'
                   'Nouveau pronostic IA en cours de calcul…',
          timestamp: DateTime.now(),
          numReunion: tc.numReunion,
          numCourse:  tc.numCourse,
          dateStrCourse: _dateStrYYYYMMDD(tc.heureDepart),
          jourProgramme: _jourProgrammeOfficiel(tc),
        ));
      }

      // ── Re-analyse IA ───────────────────────────────────────────────────
      // On demande à DataRefreshService de recalculer le pronostic.
      // DataRefreshService récupère les partants actifs et recalcule les scores.
      // On passe par la clé de la course pour trouver la ZtCourse correspondante.
      await _triggerReanalyseCourse(
        tc: tc,
        statutsOfficiels: statuts,
        disqualifies: disqPendant,
        retraits: retraitsAvant,
      );

    } catch (e) {
      if (kDebugMode) debugPrint('[AlertService] _detecterDisqPendantCourse: $e');
    } finally {
      _reanalyseEnCours.remove(courseKey);
    }
  }

  /// Déclenche la re-analyse IA après un DQ/retrait.
  ///
  /// ★ MANDAT IDENTITE (§4.2) — LA CLÉ ET LA COURSE SONT IDENTIFIÉES PAR LE
  /// TRIPLET jour officiel du programme + n° réunion + n° course.
  ///
  /// DÉFAUTS MESURÉS AVANT CORRECTION :
  ///   • la clé mémoire était reconstruite à partir du jour civil de
  ///     `heureDepart` — pour une course du programme du 27 partant le 28 à
  ///     00h15, la clé devenait `…_28122026`, donc l'écriture IA visait une
  ///     AUTRE journée que celle du pronostic réel ;
  ///   • la course était cherchée par le SEUL couple R/C et s'arrêtait au
  ///     premier même numéro — y compris dans une autre journée ou une autre
  ///     réunion ;
  ///   • un `refresh()` sur absence était annoncé comme un recalcul.
  ///
  /// APRÈS : la clé vient de l'autorité centralisée (`verifierCleMemoireIa`,
  /// symétrie lecture/écriture d'A48-R) ; le rapprochement exige
  /// `identiteCourseDemontree` avec le VRAI `reunion.code` et le vrai jour du
  /// programme ; la course et son code de réunion parente sont conservés
  /// ENSEMBLE ; la confirmation n'est émise que si le recalcul a réellement
  /// eu lieu (retour d'exécution explicite de `reAnalyserCourse`).
  ///
  /// Rend `true` seulement si un recalcul a réellement été effectué et
  /// réinjecté. Aucun cours minimal n'est inventé.
  Future<bool> _triggerReanalyseCourse({
    required Map<int, String> statutsOfficiels,
    required TrackedCourse tc,
    List<int> disqualifies = const [],
    List<int> retraits = const [],
  }) async {
    try {
      // ── Clé mémoire : autorité centralisée, symétrie lecture/écriture ──
      final decision = verifierCleMemoireIa(
        iaMemKey: tc.iaMemKey,
        numReunion: tc.numReunion,
        numCourse: tc.numCourse,
        jourProgramme: tc.jourProgramme,
        ecriture: true,
      );
      final memKey = decision.cle;
      if (memKey == null) {
        if (kDebugMode) {
          debugPrint('[AlertService] reanalyse R${tc.numReunion}'
              'C${tc.numCourse} : identité non démontrée — aucun recalcul, '
              'aucune écriture');
        }
        return false;
      }

      // ── Course réelle : trois critères, vrai code de réunion parente ──
      ZtReunion? foundReunion;
      ZtCourse? ztCourse;
      final reunions = DataRefreshService.instance.reunions;
      for (final reunion in reunions) {
        for (final course in reunion.courses) {
          if (!identiteCourseDemontree(
            numReunionTicket: tc.numReunion,
            numCourseTicket: tc.numCourse,
            jourProgrammeTicket: tc.jourProgramme,
            codeReunionCourse: reunion.code,
            numCourseCourse: course.numCourse,
            jourProgrammeCourse: course.jourProgrammeJjmmaaaa,
          )) {
            continue;
          }
          foundReunion = reunion;
          ztCourse = course;
          break;
        }
        if (ztCourse != null) break;
      }

      if (ztCourse == null || foundReunion == null) {
        // La bonne course est ABSENTE du programme chargé. On conserve le
        // rafraîchissement légitime existant (il rechargera les partants),
        // mais on N'INVENTE aucune course minimale et on n'annonce AUCUN
        // recalcul : il n'en a pas eu lieu.
        if (kDebugMode) {
          debugPrint('[AlertService] Course $memKey absente du programme '
              'chargé → refresh programme (aucun recalcul annoncé)');
        }
        await DataRefreshService.instance.refresh();
        return false;
      }

      // ── Re-analyse : la réunion parente est transmise TELLE QUELLE ──
      final recalculReel = await DataRefreshService.instance.reAnalyserCourse(
        courseKey: memKey,
        course: ztCourse,
        codeReunionSource: foundReunion.code,
        statutsOfficiels: statutsOfficiels,
        disqualifies: disqualifies,
        retraits: retraits,
      );

      if (!recalculReel) {
        // Refus d'identité, reset intervenu, aucun partant actif ou échec :
        // le recalcul n'a PAS eu lieu — aucune confirmation n'est émise.
        return false;
      }

      // Mettre à jour la notification précédente pour confirmer le recalcul
      if (disqualifies.isNotEmpty || retraits.isNotEmpty) {
        final tous = [...disqualifies, ...retraits];
        final alertId = '${tc.key}_reanalyse';
        _addAlert(AppAlert(
          id: alertId,
          type: AlertType.courseEnCours,
          // ★ A31 — confirmation de re-analyse : événement sans réglage dédié.
          provenance: ProvenanceNotif.reanalyse,
          titre: '🔄 Pronostic IA mis à jour — ${tc.nomCourse}',
          message: 'Suite au retrait de ${tous.map((n) => "N°$n").join(", ")}\n'
                   'Le pronostic IA a été recalculé sans ces chevaux.\n'
                   'Consultez la fiche course pour les nouvelles recommandations.',
          timestamp: DateTime.now(),
          numReunion: tc.numReunion,
          numCourse:  tc.numCourse,
          dateStrCourse: _dateStrYYYYMMDD(tc.heureDepart),
          jourProgramme: _jourProgrammeOfficiel(tc),
        ));
      }
      return true;
    } catch (e) {
      if (kDebugMode) debugPrint('[AlertService] _triggerReanalyseCourse: $e');
      return false;
    }
  }

  /// Interroge l'API PMU pour récupérer le résultat officiel de la course
  /// Jour civil d'une `dateStr` de pari, ou `null` si elle est inexploitable.
  ///
  /// ★ CORRECTION 1 — l'identité d'une course comprend sa DATE. Le lecteur
  ///   commun `dateCourseDepuisDateStr` (branchement_verdict_course.dart)
  ///   accepte les deux formats déjà écrits sur disque — ISO `AAAA-MM-JJ` et
  ///   `JJMMAAAA` — avec validité calendaire stricte. Aucune date n'est
  ///   devinée, aucune n'est remplacée par « aujourd'hui ».
  DateTime? _jourCivilDeDateStr(String? dateStr) {
    final d = dateCourseDepuisDateStr(dateStr);
    if (d == null) return null;
    return DateTime(d.year, d.month, d.day);
  }

  Future<void> _fetchResultatAuto(TrackedCourse tc, String resultKey) async {
    try {
      // Formater la date au format PMU : JJMMAAAA
      //
      // ★ BLOC 3 / LOT 2 — MANDAT CORRECTIF (§3) : L'ACQUISITION DES DONNÉES
      //   PMU SE FAIT SUR LE JOUR DU PROGRAMME, jamais sur le jour civil de
      //   l'instant de départ.
      //
      //   DÉFAUT MESURÉ AVANT CORRECTION : `dateStr` était construit depuis
      //   `tc.heureDepart`. Pour une course du programme du 27/12 partant le
      //   28/12 à 00h15, la requête partait sur `programme/28122026/…` — une
      //   journée où la course n'existe PAS : le PMU répond « pas de donnée »
      //   et le résultat officiel n'est JAMAIS récupéré. C'est le troisième
      //   site de la famille PC-02 / NA-02.
      //
      //   Repli : calcul historique (instant de départ) quand le jour du
      //   programme n'est pas établi — aucun ticket historique ne change.
      //   ⚠️ MANDAT CORRECTIF (3ᵉ passe) : LE REPLI SUR `heureDepart` EST
      //   SUPPRIMÉ. `heureDepart` porte le jour CIVIL de l'instant de départ :
      //   pour une course du programme du 27/12 partant le 28/12 à 00h15, il
      //   forge `28122026`. Ce n'est PAS une date démontrée — c'est une date
      //   incertaine présentée comme certaine, exactement le défaut interdit.
      //   Sans jour de programme établi, AUCUNE requête n'est émise : la
      //   course reste récupérable au cycle suivant, et rien n'est écrit.
      final String? dateStr = jjmmaaaaDepuisDateStr(tc.jourProgramme);
      if (dateStr == null) {
        if (kDebugMode) {
          debugPrint('[AlertService] rapport R${tc.numReunion}'
              'C${tc.numCourse} : jour de programme non établi — aucune '
              'acquisition (aucune date n\'est inventée)');
        }
        _resultatsVerifies.remove(resultKey);
        return;
      }

      // ── ★ ACQUISITION CANONIQUE ────────────────────────────────────────
      //  Plus d'URL ni de délai construits ici : point de passage unique.
      //  ⚠️ DÉFAUT CORRIGÉ AU PASSAGE : `jsonDecode(resp.body)` sur un corps
      //     non-JSON levait une exception non rattrapée dans ce bloc, alors que
      //     HTTP 200 était déjà considéré comme un succès. Une réponse
      //     illisible interrompait donc le cycle d'alertes au lieu d'être
      //     simplement signalée.
      //  ⚠️ DÉLAI CONSERVÉ À 15 s (valeur historique de ce site).
      final reponsePmu = await AcquisitionPmu.get(
        'programme/$dateStr/R${tc.numReunion}/C${tc.numCourse}'
        '/rapports-definitifs',
        delai: const Duration(seconds: 15),
      );

      if (!reponsePmu.estSucces) {
        // Cause NOMMÉE. L'absence de données n'est pas une erreur : on
        // réessaiera au prochain cycle, comme avant, mais pour la bonne raison.
        if (kDebugMode) {
          debugPrint('[AlertService] rapports R${tc.numReunion}'
              'C${tc.numCourse} : ${reponsePmu.nature.name}');
        }
        _resultatsVerifies.remove(resultKey);
        return;
      }

      final charge = reponsePmu.charge;
      if (charge is! List) {
        if (kDebugMode) {
          debugPrint('[AlertService] rapports R${tc.numReunion}'
              'C${tc.numCourse} : charge non-listable');
        }
        _resultatsVerifies.remove(resultKey);
        return;
      }

      final List<dynamic> rapports = charge;

      // ★ FINALISATION A6 (P5) : L0 PRIORITAIRE, décision PARTAGÉE avec
      //   P1, P2 et P3.
      //
      //   AVANT : ce chemin ne consultait QUE les rapports PMU ordonnés. Une
      //   égalité officielle CONNUE (L0) pouvait donc être écrasée par un
      //   ordre PMU aplati — exactement ce que le mandat interdit.
      //
      //   APRÈS : `deciderArriveeOfficielle` lit L0 d'abord (lecture PURE,
      //   copie profonde `arrivee_officielle_service.dart:593-599`) et ne
      //   retombe sur le repli PMU ordonné que si L0 est ABSENT.
      //
      //   `tc.key` est déjà au format L0 exact
      //   (`R{numReunion}C{numCourse}_JJMMAAAA`, alert_service.dart:2965-2969).
      //
      //   CONTRÔLE D'APPARTENANCE : les partants fiables sont ceux du
      //   programme déjà en mémoire (`DataRefreshService.instance.reunions`),
      //   comme `_triggerReanalyseCourse` le fait l.1977-1993. Liste absente
      //   → contrôle IMPOSSIBLE, donc aucune arrivée refusée pour ce motif ;
      //   aucune liste n'est inventée depuis la longueur de l'arrivée.
      final DecisionArriveeOfficielle decision = deciderArriveeOfficielle(
        groupesL0: ArriveeOfficielleService.instance.arrivee(tc.key),
        rapportsPmu: rapports,
        partants: _partantsDeLaCourse(tc),
      );

      // ── Extraire TOUS les résultats utiles depuis l'API PMU ──────────────
      String? numGagnant;
      double? coteGagnant;
      // ★ É10 — rapport Simple Placé PAR CHEVAL payé (numéro → rapport pour
      //   1 €). Avant, une seule « cote Placé » était retenue : celle du
      //   PREMIER cheval du rapport, appliquée à n'importe quel cheval joué.
      final Map<int, double> dividendesPlace = <int, double>{};
      final List<int> placesOfficielles = [];  // chevaux payés au Simple Placé
      double? dividendeTierce;         // Tiercé ORDRE
      double? dividendeTierceDesordre; // Tiercé DÉSORDRE
      double? dividendeQuarte;         // Quarté+ ORDRE
      double? dividendeQuarteDesordre; // Quarté+ DÉSORDRE
      double? dividendeQuinte;         // Quinté+ ORDRE
      double? dividendeQuinteDesordre; // Quinté+ DÉSORDRE
      double? dividendeQuinte4sur5;    // Quinté+ BONUS 4/5
      double? dividendeCouple;         // Couplé Gagnant
      double? dividendeCouplePlace;    // Couplé Placé

      for (final r in rapports) {
        final typePari = r['typePari'] as String? ?? '';
        final rList = (r['rapports'] as List<dynamic>? ?? []);

        // ── Helper local : extraire dividende et combinaison ──────────────
        double? div(Map<String, dynamic> rap) {
          final d = rap['dividendePourUnEuro'];
          return d != null ? (d as num).toDouble() / 100.0 : null;
        }

        // ── Simple Gagnant → gagnant officiel + cote réelle ───────────────
        // ⚠️ A6 (P5) : ce bloc ne sert PLUS à constituer une arrivée. Il ne
        //    fournit que le numéro gagnant officiel (identique à
        //    `decision.gagnant`) et sa cote. La liste d'arrivée vient
        //    uniquement de `decision.ordre`.
        if (typePari == 'E_SIMPLE_GAGNANT' && rList.isNotEmpty) {
          final rap = rList.first as Map<String, dynamic>;
          numGagnant ??= rap['combinaison']?.toString();
          coteGagnant ??= div(rap);
        }

        // ── Simple Placé → places + cote Placé (JAMAIS un classement) ─────
        if (typePari == 'E_SIMPLE_PLACE' && rList.isNotEmpty) {
          for (final p in rList) {
            final n = int.tryParse((p as Map)['combinaison']?.toString() ?? '');
            if (n != null && !placesOfficielles.contains(n)) {
              placesOfficielles.add(n);
            }
            final d = div(Map<String, dynamic>.from(p));
            if (n != null && d != null) dividendesPlace.putIfAbsent(n, () => d);
          }
        }

        // ── Tiercé ORDRE ──────────────────────────────────────────────────
        if (rList.isNotEmpty &&
            (typePari == 'E_TIERCE' || typePari == 'E_TIERCE_ORDRE' ||
             typePari == 'TIERCE'   || typePari == 'TIERCE_ORDRE') &&
            !typePari.contains('DESORDRE') && !typePari.contains('DÉSORDRE')) {
          // ⚠️ A6 (P5) : le dividende est conservé ; la combinaison n'alimente
          //    PLUS l'arrivée — celle-ci vient uniquement de `decision.ordre`.
          dividendeTierce ??= div(rList.first as Map<String, dynamic>);
        }

        // ── Tiercé DÉSORDRE ───────────────────────────────────────────────
        if (rList.isNotEmpty &&
            (typePari == 'TIERCE_DESORDRE' || typePari == 'E_TIERCE_DESORDRE' ||
             typePari == 'TIERCE_DÉSORDRE' || typePari.contains('TIERCE') &&
             (typePari.contains('DESORDRE') || typePari.contains('DÉSORDRE')))) {
          final rap = rList.first as Map<String, dynamic>;
          dividendeTierceDesordre ??= div(rap);
        }

        // ── Quarté+ ORDRE ─────────────────────────────────────────────────
        if (rList.isNotEmpty &&
            (typePari == 'E_QUARTE' || typePari == 'E_QUARTE_PLUS' ||
             typePari == 'QUARTE'   || typePari == 'QUARTE_PLUS') &&
            !typePari.contains('DESORDRE') && !typePari.contains('DÉSORDRE')) {
          // ⚠️ A6 (P5) : dividende conservé, combinaison non utilisée.
          dividendeQuarte ??= div(rList.first as Map<String, dynamic>);
        }

        // ── Quarté+ DÉSORDRE ──────────────────────────────────────────────
        if (rList.isNotEmpty &&
            (typePari == 'QUARTE_DESORDRE' || typePari == 'E_QUARTE_DESORDRE' ||
             typePari == 'QUARTE_DÉSORDRE' || typePari.contains('QUARTE') &&
             (typePari.contains('DESORDRE') || typePari.contains('DÉSORDRE')))) {
          final rap = rList.first as Map<String, dynamic>;
          dividendeQuarteDesordre ??= div(rap);
        }

        // ── Quinté+ ORDRE ─────────────────────────────────────────────────
        if (rList.isNotEmpty &&
            (typePari == 'E_QUINTE' || typePari == 'E_QUINTE_PLUS' ||
             typePari == 'QUINTE'   || typePari == 'QUINTE_PLUS') &&
            !typePari.contains('DESORDRE') && !typePari.contains('DÉSORDRE') &&
            !typePari.contains('4SUR5') && !typePari.contains('4/5')) {
          // ⚠️ A6 (P5) : dividende conservé, combinaison non utilisée.
          dividendeQuinte ??= div(rList.first as Map<String, dynamic>);
        }

        // ── Quinté+ DÉSORDRE ──────────────────────────────────────────────
        if (rList.isNotEmpty &&
            (typePari == 'QUINTE_DESORDRE' || typePari == 'E_QUINTE_DESORDRE' ||
             typePari == 'QUINTE_DÉSORDRE' || typePari.contains('QUINTE') &&
             (typePari.contains('DESORDRE') || typePari.contains('DÉSORDRE')))) {
          final rap = rList.first as Map<String, dynamic>;
          dividendeQuinteDesordre ??= div(rap);
        }

        // ── Quinté+ BONUS 4/5 ─────────────────────────────────────────────
        if (rList.isNotEmpty &&
            (typePari.contains('4SUR5') || typePari.contains('4_SUR_5') ||
             typePari.contains('QUINTE') && typePari.contains('4'))) {
          final rap = rList.first as Map<String, dynamic>;
          dividendeQuinte4sur5 ??= div(rap);
        }

        // ── Couplé Gagnant ────────────────────────────────────────────────
        if (rList.isNotEmpty &&
            (typePari == 'COUPLE_GAGNANT' || typePari == 'E_COUPLE_GAGNANT' ||
             typePari == 'COUPLÉ_GAGNANT' || typePari == 'COUPLE' ||
             typePari.contains('COUPLE') && typePari.contains('GAGNANT'))) {
          final rap = rList.first as Map<String, dynamic>;
          dividendeCouple ??= div(rap);
        }

        // ── Couplé Placé ──────────────────────────────────────────────────
        if (rList.isNotEmpty &&
            (typePari == 'COUPLE_PLACE' || typePari == 'E_COUPLE_PLACE' ||
             typePari == 'COUPLÉ_PLACÉ' ||
             typePari.contains('COUPLE') && typePari.contains('PLACE'))) {
          final rap = rList.first as Map<String, dynamic>;
          dividendeCouplePlace ??= div(rap);
        }
      }

      // ═══════════════════════════════════════════════════════════════════
      //  ★ FINALISATION A6 (P5) — ARRIVÉE ET GAGNANT ISSUS D'UNE DÉCISION
      //  PARTAGÉE, PLUS DE FABRICATION DE GAIN DEPUIS UN RAPPORT PLACÉ.
      //
      //  AVANT (l.2213-2215) :
      //      if (numGagnant == null && arriveeOfficielle.isNotEmpty) {
      //        numGagnant = arriveeOfficielle.first.toString();
      //      }
      //  Ce repli promouvait le PREMIER cheval d'une liste construite par
      //  empilement des rapports `E_SIMPLE_PLACE` — un cheval simplement PLACÉ —
      //  au rang de GAGNANT, puis `estGagnant` devenait vrai et un gain était
      //  ANNONCÉ. C'est exactement « fabriquer un gain à partir d'un rapport
      //  PLACÉ », que le mandat interdit.
      //
      //  APRÈS : `numGagnant` ne provient PLUS QUE du rapport
      //  `E_SIMPLE_GAGNANT` officiel (`decision.gagnant`), et `arriveeOfficielle`
      //  ne provient PLUS QUE d'un rapport ORDONNÉ, d'au moins
      //  `kLongueurMinimaleArrivee` chevaux, cohérent avec le Simple Gagnant
      //  lorsqu'il existe. `placesOfficielles` reste ce qu'elle est : la liste
      //  des placés, jamais un classement.
      //
      //  Ce qui est PRÉSERVÉ à l'identique : la logique de paiement
      //  `Gagnant+Placé` (CAS 1), les dividendes Tiercé / Quarté / Quinté et
      //  leurs variantes DÉSORDRE, et les alertes non liées au résultat.
      // ═══════════════════════════════════════════════════════════════════

      // Si ni gagnant officiel ni arrivée exploitable → réessayer plus tard.
      if (numGagnant == null && !decision.disponible) {
        // Résultats pas encore disponibles → réessayer au prochain cycle
        _resultatsVerifies.remove(resultKey);
        return;
      }

      // ⚠️ A6 (P5) : EX ÆQUO OFFICIEL → AUCUNE notification de résultat et
      //    AUCUN enregistrement. `IaPronostic.arriveeReelle` est `List<int>?`
      //    (ia_memory_models.dart:285) : aplatir `[[7,12],[8]]` en `[7,12,8]`
      //    inventerait un rang pour 12 et fausserait `rangFavoriIaDansArrivee`,
      //    `nbTop3`, `nbTop5`, `scorePerformance` puis l'ELO. L0 reste intact :
      //    l'affichage des ex æquo passe par les écrans, jamais par ce chemin.
      if (decision.aDesExAequo) {
        if (kDebugMode) {
          debugPrint('[AlertService] ⚠️ ${tc.key} : ${decision.motif}');
        }
        _resultatsVerifies.remove(resultKey);
        return;
      }

      // ⚠️ A6 (P5) : la liste transmise à la mémoire IA est la liste RETENUE,
      //    jamais la liste empilée. Si la décision est refusée, `arriveeRetenue`
      //    est vide et l'enregistrement l.2649 est sauté : rien n'est appris, et
      //    la course reste récupérable au cycle suivant.
      final List<int> arriveeRetenue = decision.arriveePlate;

      // ⚠️ A6 (P5) : plus AUCUNE promotion du premier placé en gagnant.
      //    Si `numGagnant` est null, `estGagnant` reste faux et le message
      //    « Perdu » ne peut plus nommer un gagnant inexistant.

      // ── Analyser le résultat selon le type de pari enregistré ───────────
      final mise = tc.miseEngagee ?? 0.0;
      final typePari = tc.typePari;
      final mesNumeros = tc.numerosJoues;
      final monNumero = tc.numeroCheval?.toString();

      // Top 3 officiels (pour Tiercé, Placé)
      final top3 = arriveeRetenue.take(3).toList();
      final top4 = arriveeRetenue.take(4).toList();
      final top5 = arriveeRetenue.take(5).toList();

      // Résumé de l'arrivée à afficher
      final arriveeStr = arriveeRetenue.take(5).map((n) => 'N°$n').join(' - ');

      String titre;
      String messageResultat;
      AlertType alertType;
      double gainNet = 0.0;

      // ── CAS 1 : Simple Gagnant / Placé ─────────────────────────────────
      // Aussi déclenché si le pari est Tiercé/Quarté/Quinté mais avec 1 seul numéro
      // (fallback rétrocompatible pour les anciens paris sans numerosJoues)
      final estPariMulti = (typePari == 'Tiercé' || typePari == 'Quarté+' || typePari == 'Quinté+')
                           && mesNumeros.length >= 3;
      final estCouple = (typePari == 'Couplé Gagnant' || typePari == 'Couplé Placé')
                        && mesNumeros.length >= 2;

      // ═══════════════════════════════════════════════════════════════════
      //  ★ CORRECTION 1 (mandat 22/12) — LIBELLÉ INCONNU : AUCUNE
      //    ATTRIBUTION FINANCIÈRE.
      //
      //  DÉFAUT MESURÉ AVANT CORRECTION : la cascade ci-dessous se terminait
      //  par le repli `|| mesNumeros.length <= 1`, qui attrapait N'IMPORTE
      //  QUEL libellé. Un ticket dont le type n'est pas répertorié (« Autre »,
      //  libellé vide, libellé corrompu) entrait donc dans le CAS 1, où
      //  `typeReconnu` valait `false`, ce qui rendait `estGagnant` égal au
      //  SEUL fait brut « mon cheval est le gagnant ». Un rapport Gagnant
      //  était alors attribué à un pari dont on ignore la nature : un montant
      //  était annoncé sur une donnée non lisible.
      //
      //  RÈGLE APPLIQUÉE : le repli rétrocompatible n'est autorisé QUE pour un
      //  libellé RÉPERTORIÉ. Un libellé inconnu tombe dans la branche neutre
      //  du CAS 5 : elle affiche l'arrivée officielle, sans aucun montant.
      //  Aucun pourcentage, aucune cote, aucun rapport ne lui est appliqué.
      // ═══════════════════════════════════════════════════════════════════
      final bool typePariRepertorie = typePari == 'Simple Gagnant' ||
          typePari == 'Simple Placé' ||
          typePari == 'Gagnant+Placé' ||
          typePari == 'Placé' ||
          typePari == 'Couplé Gagnant' ||
          typePari == 'Couplé Placé' ||
          typePari == 'Couplé Ordre' ||
          typePari == 'Couplé Désordre' ||
          typePari == 'Tiercé' ||
          typePari == 'Tiercé Ordre' ||
          typePari == 'Tiercé Désordre' ||
          typePari == 'Quarté+' ||
          typePari == 'Quinté+';
      if (estCouple) {
        // ── CAS Couplé Gagnant : les 2 chevaux dans le top 2 ──────────────
        // ── CAS Couplé Placé   : les 2 chevaux dans le top 3 ──────────────
        final mesNums = mesNumeros.take(2).toSet();
        final top2Set = arriveeRetenue.take(2).toSet();
        final top3Set = arriveeRetenue.take(3).toSet();
        final estCoupleGagne = typePari == 'Couplé Gagnant'
            ? mesNums.length == 2 && mesNums.containsAll(top2Set) && top2Set.containsAll(mesNums)
            : mesNums.length == 2 && mesNums.every((n) => top3Set.contains(n));
        if (estCoupleGagne) {
          // Dividende réel PMU si disponible, sinon estimation
          final divC = typePari == 'Couplé Gagnant' ? dividendeCouple : dividendeCouplePlace;
          if (divC != null) {
            gainNet = mise * divC - mise;
            titre = '🏆 COUPLÉ ${typePari == "Couplé Gagnant" ? "GAGNANT" : "PLACÉ"} — +${fmtEuros(gainNet)} €';
          } else {
            // ★ CORRECTION 1 (mandat 22/12) — AUCUNE ESTIMATION FINANCIÈRE.
            //   Ici se trouvait `gainNet = mise * (Couplé Gagnant ? 8.0 : 4.0)` :
            //   un DIVIDENDE INVENTÉ (×8 / ×4) employé comme gain réalisé.
            //   Aucun rapport n'était publié, donc aucun montant n'est
            //   démontrable : le texte le dit et ne chiffre rien.
            gainNet = 0;
            titre = '🏆 COUPLÉ GAGNÉ — montant non établi';
          }
          alertType = AlertType.resultatsGagnant;
          messageResultat =
              '🎉 COUPLÉ ${typePari == "Couplé Gagnant" ? "GAGNANT" : "PLACÉ"} VALIDÉ !\n'
              '${tc.nomCourse} — ${tc.hippodrome}\n'
              'Vos 2 chevaux : ${mesNums.map((n) => "N°$n").join(" + ")}\n'
              'Arrivée : $arriveeStr\n'
              'Mise : ${fmtEuros(mise)} €'
              '${divC != null ? " → Gain : +${fmtEuros(gainNet)} €" : "\nVérifiez le dividende exact sur PMU.fr"}';
        } else {
          final nbBons = typePari == 'Couplé Gagnant'
              ? mesNums.intersection(top2Set).length
              : mesNums.intersection(top3Set).length;
          titre = '😔 Couplé perdu ($nbBons/2 bons)';
          alertType = AlertType.resultatsPerdant;
          messageResultat =
              '😔 Couplé non validé — $nbBons cheval(aux) sur 2 dans le top.\n'
              '${tc.nomCourse} — ${tc.hippodrome}\n'
              'Vos 2 chevaux : ${mesNums.map((n) => "N°$n").join(" + ")}\n'
              'Arrivée : $arriveeStr\n'
              'Mise perdue : ${fmtEuros(mise)} €';
        }
      } else if (typePariRepertorie &&
          !estPariMulti &&
          (typePari == 'Simple Gagnant' ||
              typePari == 'Gagnant+Placé' ||
              typePari == 'Simple Placé' ||
              typePari == 'Placé' ||
              mesNumeros.length <= 1)) {
        final estGagnantBrut = monNumero == numGagnant;
        // Placé = dans les placesOfficielles PMU OU dans les 3 premiers de l'arrivée officielle
        final monNumeroInt = int.tryParse(monNumero ?? '');
        final estPlaceViaArrivee = monNumeroInt != null && arriveeRetenue.take(3).contains(monNumeroInt);
        // ★ É10 — le rapport `E_SIMPLE_PLACE` publié FAIT FOI : il liste
        //   exactement les chevaux payés (deux de 4 à 7 inscrits, trois à
        //   partir de 8, ex æquo compris). Avant, « dans les 3 premiers de
        //   l'arrivée » suffisait même quand le rapport ne payait que deux
        //   chevaux. Sans rapport publié, le comportement antérieur est
        //   conservé tel quel (aucun gain n'est alors chiffré).
        final estPlaceBrut = placesOfficielles.isNotEmpty
            ? (monNumeroInt != null && placesOfficielles.contains(monNumeroInt))
            : estPlaceViaArrivee;
        // Rapport Placé DU cheval joué ; `null` s'il n'est pas publié.
        final double? cotePlace =
            monNumeroInt == null ? null : dividendesPlace[monNumeroInt];

        // ★ CORRECTION 1 — LE VERDICT APPARTIENT AU TYPE DU PARI.
        //   DÉFAUT MESURÉ (témoin mandat2212_c1, avant correction) :
        //     Simple Gagnant cheval 4 (2e)  → isCorrect=true,  +64 €  (attendu −20 €)
        //     Simple Placé  cheval 7 (1er)  → isCorrect=true, +340 €  (attendu  +64 €)
        //   La condition `estGagnant` était PARTAGÉE par le Simple Gagnant,
        //   le Gagnant+Placé, le Simple Placé et le Plaqué : un Simple Placé
        //   sur le premier recevait le rapport GAGNANT, et un Simple Gagnant
        //   arrivé deuxième recevait le rapport PLACÉ. « Être dans les trois
        //   premiers » ne prouve pas qu'un ticket est payé : chaque type a
        //   son propre rapport.
        //   • Gagnant : seul un pari Gagnant (ou G+P) peut l'être ;
        //   • Placé   : seuls un pari Placé (ou G+P) peuvent l'être ;
        //   • libellé hors référentiel (fallback rétrocompatible
        //     `mesNumeros.length <= 1`) : comportement antérieur conservé.
        final typeReconnu = typePari == 'Simple Gagnant' ||
            typePari == 'Gagnant+Placé' ||
            typePari == 'Simple Placé' ||
            typePari == 'Placé';
        final joueGagnant =
            typePari == 'Simple Gagnant' || typePari == 'Gagnant+Placé';
        final jouePlace = typePari == 'Simple Placé' ||
            typePari == 'Placé' ||
            typePari == 'Gagnant+Placé';
        final estGagnant = (typeReconnu ? joueGagnant : true) && estGagnantBrut;
        final estPlace = (typeReconnu ? jouePlace : true) && estPlaceBrut;

        if (estGagnant) {
          // ★ CORRECTION 1 (mandat 22/12) — LE MONTANT VIENT DU RAPPORT
          //   OFFICIEL, JAMAIS D'UNE COTE ESTIMÉE.
          //   DÉFAUT MESURÉ AVANT CORRECTION : `final cote = coteGagnant ??
          //   tc.cote;` — quand l'API n'avait pas publié de rapport Gagnant,
          //   la COTE SAISIE PAR L'UTILISATEUR au moment du pari devenait le
          //   dividende, et `mise * cote - mise` était annoncé comme un gain
          //   RÉALISÉ. Une cote d'estimation n'est pas un dividende.
          //   Désormais : rapport publié → montant démontré (tel quel) ;
          //   rapport absent → aucun montant, et le texte le dit.
          final cote = coteGagnant;
          if (cote != null) {
            gainNet = mise * cote - mise;
            titre = '🏆 GAGNÉ — +${fmtEuros(gainNet)} €';
            messageResultat =
                '🎉 ${tc.nomCheval ?? "Votre cheval"} (N°$monNumero) a GAGNÉ !\n'
                '${tc.nomCourse} — ${tc.hippodrome}\n'
                'Cote officielle : ×${cote.toStringAsFixed(2)}\n'
                'Mise : ${fmtEuros(mise)} € → Retour : ${fmtEuros(mise * cote)} € (gain net : +${fmtEuros(gainNet)} €)\n'
                'Arrivée : $arriveeStr';
          } else {
            gainNet = 0;
            titre = '🏆 GAGNÉ — montant non établi';
            messageResultat =
                '🎉 ${tc.nomCheval ?? "Votre cheval"} (N°$monNumero) a GAGNÉ !\n'
                '${tc.nomCourse} — ${tc.hippodrome}\n'
                'Rapport Gagnant non publié : aucun montant n\'est établi.\n'
                'Arrivée : $arriveeStr';
          }
          alertType = AlertType.resultatsGagnant;
        } else if (estPlace && typePari == 'Gagnant+Placé') {
          // Cote Placé réelle PMU disponible ?
          final cpReel = cotePlace;
          if (cpReel != null) {
            gainNet = mise * cpReel - mise * 2; // mise réelle = ×2
            titre = '🥈 Placé (G+P) — ${gainNet >= 0 ? "+" : ""}${fmtEuros(gainNet)} €';
            alertType = AlertType.resultatsGagnant;
            messageResultat =
                '🥈 ${tc.nomCheval ?? "Votre cheval"} (N°$monNumero) est Placé !\n'
                '${tc.nomCourse} — ${tc.hippodrome}\n'
                'Cote Placé officielle : ×${cpReel.toStringAsFixed(2)}\n'
                'Mise réelle : ${fmtEuros(mise * 2)} € → Retour Placé : ${fmtEuros(mise * cpReel)} €\n'
                'Résultat net : ${gainNet >= 0 ? "+" : ""}${fmtEuros(gainNet)} €\n'
                'Arrivée : $arriveeStr';
          } else {
            titre = '🥈 Placé (G+P) — vérifiez PMU';
            alertType = AlertType.resultatsPerdant;
            messageResultat =
                '🥈 ${tc.nomCheval ?? "Votre cheval"} (N°$monNumero) est Placé !\n'
                '${tc.nomCourse} — ${tc.hippodrome}\n'
                'Gagnant : N°$numGagnant — Arrivée : $arriveeStr\n'
                'Vérifiez votre gain Placé sur PMU.fr';
          }
        } else if (estPlace) {
          final cpReel = cotePlace;
          if (cpReel != null) {
            gainNet = mise * cpReel - mise;
            titre = '🥈 Placé — +${fmtEuros(gainNet)} €';
            alertType = AlertType.resultatsGagnant;
            messageResultat =
                '🥈 ${tc.nomCheval ?? "Votre cheval"} (N°$monNumero) est Placé (top 3)\n'
                '${tc.nomCourse} — ${tc.hippodrome}\n'
                'Cote Placé officielle : ×${cpReel.toStringAsFixed(2)}\n'
                'Mise : ${fmtEuros(mise)} € → Retour : ${fmtEuros(mise * cpReel)} € (gain net : +${fmtEuros(gainNet)} €)\n'
                'Arrivée : $arriveeStr';
          } else {
            titre = '🥈 Placé — vérifiez PMU';
            alertType = AlertType.resultatsPerdant;
            messageResultat =
                '🥈 ${tc.nomCheval ?? "Votre cheval"} (N°$monNumero) est Placé (top 3)\n'
                '${tc.nomCourse} — ${tc.hippodrome}\n'
                'Gagnant : N°$numGagnant — Arrivée : $arriveeStr\n'
                'Vérifiez votre gain Placé sur PMU.fr';
          }
        } else {
          titre = '😔 Perdu — N°$numGagnant gagnant';
          alertType = AlertType.resultatsPerdant;
          messageResultat =
              '😔 ${tc.nomCheval ?? "Votre cheval"} (N°$monNumero) n\'a pas gagné.\n'
              '${tc.nomCourse} — ${tc.hippodrome}\n'
              'Arrivée officielle : $arriveeStr\n'
              'Mise perdue : ${fmtEuros(mise)} €';
        }

      // ── CAS 2 : Tiercé (3 chevaux dans le top 3, ordre libre) ──────────
      } else if (typePari == 'Tiercé' && mesNumeros.length >= 3) {
        final mesTop3 = mesNumeros.take(3).toSet();
        final officielTop3 = top3.toSet();
        final estTierceDesordre = mesTop3.containsAll(officielTop3) && officielTop3.containsAll(mesTop3);
        final estTierceOrdre = mesNumeros.take(3).toList().toString() == top3.toString();
        final nbBons = mesTop3.intersection(officielTop3).length;

        if (estTierceOrdre) {
          // Dividende officiel disponible → gain exact, sinon estimation
          final divT = dividendeTierce;
          if (divT != null) {
            // ★ CORRECTION 1 (mandat 22/12) — BRUT ≠ NET.
            //   `gainNet = mise * divT` écrivait le RETOUR BRUT sous le nom
            //   « gain net » : la mise n'était pas retranchée. La mise est
            //   désormais retranchée, comme pour tous les autres paris.
            gainNet = mise * divT - mise;
            titre = '🏆 TIERCÉ ORDRE — +${fmtEuros(gainNet)} €';
          } else {
            gainNet = 0;
            titre = '🏆 TIERCÉ ORDRE GAGNÉ — montant non établi';
          }
          alertType = AlertType.resultatsGagnant;
          messageResultat =
              '🎉 TIERCÉ DANS L\'ORDRE GAGNÉ !\n'
              '${tc.nomCourse} — ${tc.hippodrome}\n'
              'Vos numéros : ${mesNumeros.take(3).map((n) => "N°$n").join(" - ")}\n'
              'Arrivée : $arriveeStr\n'
              'Mise : ${fmtEuros(mise)} € → Gain : +${fmtEuros(gainNet)} €';
        } else if (estTierceDesordre) {
          // Priorité : dividende désordre réel PMU
          // Fallback : ~40% du dividende ordre (règle PMU approximative)
          final divTD = dividendeTierceDesordre;
          if (divTD != null) {
            gainNet = mise * divTD - mise;
            titre = '🥇 TIERCÉ DÉSORDRE — +${fmtEuros(gainNet)} €';
          } else {
            // ★ CORRECTION 1 (mandat 22/12) — SUPPRESSION DE L'ESTIMATION
            //   `mise * divTO * 0.4 - mise` (« ~40 % du dividende ordre »).
            //   Ce n'était pas un rapport PMU : c'était un pourcentage inventé,
            //   affiché comme un gain. Aucun rapport désordre publié ⇒ aucun
            //   montant. Le dividende ORDRE n'est jamais recyclé en désordre.
            gainNet = 0;
            titre = '🥇 TIERCÉ DÉSORDRE GAGNÉ — montant non établi';
          }
          alertType = AlertType.resultatsGagnant;
          final gainStr = divTD != null
              ? 'Gain : +${fmtEuros(gainNet)} €'
              : 'Rapport Désordre non publié : aucun montant n\'est établi.';
          messageResultat =
              '🎉 TIERCÉ DANS LE DÉSORDRE GAGNÉ !\n'
              '${tc.nomCourse} — ${tc.hippodrome}\n'
              'Vos numéros : ${mesNumeros.take(3).map((n) => "N°$n").join(" - ")}\n'
              'Arrivée : $arriveeStr\n'
              'Mise : ${fmtEuros(mise)} € → $gainStr';
        } else if (nbBons == 2) {
          titre = '👍 2/3 du Tiercé — pas tout à fait';
          alertType = AlertType.resultatsPerdant;
          messageResultat =
              '😔 2 chevaux sur 3 bons pour le Tiercé.\n'
              '${tc.nomCourse} — ${tc.hippodrome}\n'
              'Vos numéros : ${mesNumeros.take(3).map((n) => "N°$n").join(" - ")}\n'
              'Arrivée : $arriveeStr\n'
              'Il manquait : ${officielTop3.difference(mesTop3).map((n) => "N°$n").join(", ")}';
        } else {
          titre = '😔 Tiercé perdu — $nbBons/3 bons';
          alertType = AlertType.resultatsPerdant;
          messageResultat =
              '😔 Tiercé non validé ($nbBons/3 chevaux corrects).\n'
              '${tc.nomCourse} — ${tc.hippodrome}\n'
              'Vos numéros : ${mesNumeros.take(3).map((n) => "N°$n").join(" - ")}\n'
              'Arrivée : $arriveeStr';
        }

      // ── CAS 3 : Quarté (4 chevaux dans le top 4) ────────────────────────
      } else if (typePari == 'Quarté+' && mesNumeros.length >= 4) {
        final mesTop4 = mesNumeros.take(4).toSet();
        final officielTop4 = top4.toSet();
        final nbBons = mesTop4.intersection(officielTop4).length;
        final estQuarteDesordre = nbBons == 4;
        final estQuarteOrdre = mesNumeros.take(4).toList().toString() == top4.toString();

        if (estQuarteOrdre) {
          final divQ = dividendeQuarte;
          if (divQ != null) {
            // ★ CORRECTION 1 (mandat 22/12) — BRUT ≠ NET (voir Tiercé ORDRE).
            gainNet = mise * divQ - mise;
            titre = '🏆 QUARTÉ ORDRE — +${fmtEuros(gainNet)} €';
          } else {
            gainNet = 0;
            titre = '🏆 QUARTÉ ORDRE GAGNÉ — montant non établi';
          }
          alertType = AlertType.resultatsGagnant;
          messageResultat =
              '🎉 QUARTÉ DANS L\'ORDRE GAGNÉ !\n'
              '${tc.nomCourse} — ${tc.hippodrome}\n'
              'Vos numéros : ${mesNumeros.take(4).map((n) => "N°$n").join(" - ")}\n'
              'Arrivée : $arriveeStr\n'
              'Mise : ${fmtEuros(mise)} € → Gain : +${fmtEuros(gainNet)} €';
        } else if (estQuarteDesordre) {
          final divQD = dividendeQuarteDesordre;
          if (divQD != null) {
            gainNet = mise * divQD - mise;
            titre = '🥇 QUARTÉ DÉSORDRE — +${fmtEuros(gainNet)} €';
          } else {
            // ★ CORRECTION 1 (mandat 22/12) — SUPPRESSION DE L'ESTIMATION
            //   `mise * divQO * 0.12 - mise` (« ~12 % du dividende ordre »).
            gainNet = 0;
            titre = '🥇 QUARTÉ DÉSORDRE GAGNÉ — montant non établi';
          }
          alertType = AlertType.resultatsGagnant;
          final gainStr = divQD != null
              ? 'Gain : +${fmtEuros(gainNet)} €'
              : 'Rapport Désordre non publié : aucun montant n\'est établi.';
          messageResultat =
              '🎉 QUARTÉ DANS LE DÉSORDRE GAGNÉ !\n'
              '${tc.nomCourse} — ${tc.hippodrome}\n'
              'Vos numéros : ${mesNumeros.take(4).map((n) => "N°$n").join(" - ")}\n'
              'Arrivée : $arriveeStr\n'
              'Mise : ${fmtEuros(mise)} € → $gainStr';
        } else {
          titre = '😔 Quarté perdu — $nbBons/4 bons';
          alertType = AlertType.resultatsPerdant;
          messageResultat =
              '😔 Quarté non validé ($nbBons/4 chevaux corrects).\n'
              '${tc.nomCourse} — ${tc.hippodrome}\n'
              'Vos numéros : ${mesNumeros.take(4).map((n) => "N°$n").join(" - ")}\n'
              'Arrivée : $arriveeStr';
        }

      // ── CAS 4 : Quinté+ (5 chevaux dans le top 5) ───────────────────────
      } else if (typePari == 'Quinté+' && mesNumeros.length >= 5) {
        final mesTop5 = mesNumeros.take(5).toSet();
        final officielTop5 = top5.toSet();
        final nbBons = mesTop5.intersection(officielTop5).length;
        final estQuinteOrdre = mesNumeros.take(5).toList().toString() == top5.toString();
        final estQuinteDesordre = nbBons == 5;

        if (estQuinteOrdre) {
          final divQn = dividendeQuinte;
          if (divQn != null) {
            // ★ CORRECTION 1 (mandat 22/12) — BRUT ≠ NET (voir Tiercé ORDRE).
            gainNet = mise * divQn - mise;
            titre = '🏆 QUINTÉ ORDRE — +${fmtEuros(gainNet)} €';
          } else {
            gainNet = 0;
            titre = '🏆 QUINTÉ ORDRE GAGNÉ — montant non établi';
          }
          alertType = AlertType.resultatsGagnant;
          messageResultat =
              '🎉🎉 QUINTÉ+ DANS L\'ORDRE GAGNÉ ! 🎉🎉\n'
              '${tc.nomCourse} — ${tc.hippodrome}\n'
              'Vos numéros : ${mesNumeros.take(5).map((n) => "N°$n").join(" - ")}\n'
              'Arrivée : $arriveeStr\n'
              'Mise : ${fmtEuros(mise)} € → Gain : +${fmtEuros(gainNet)} €';
        } else if (estQuinteDesordre) {
          final divQnD = dividendeQuinteDesordre;
          if (divQnD != null) {
            gainNet = mise * divQnD - mise;
            titre = '🥇 QUINTÉ DÉSORDRE — +${fmtEuros(gainNet)} €';
          } else {
            // ★ CORRECTION 1 (mandat 22/12) — SUPPRESSION DE L'ESTIMATION
            //   `mise * divQnO * 0.06 - mise` (« ~6 % du dividende ordre »).
            gainNet = 0;
            titre = '🥇 QUINTÉ+ DÉSORDRE GAGNÉ — montant non établi';
          }
          alertType = AlertType.resultatsGagnant;
          final gainStr = divQnD != null
              ? 'Gain : +${fmtEuros(gainNet)} €'
              : 'Rapport Désordre non publié : aucun montant n\'est établi.';
          messageResultat =
              '🎉 QUINTÉ+ DANS LE DÉSORDRE GAGNÉ !\n'
              '${tc.nomCourse} — ${tc.hippodrome}\n'
              'Vos numéros : ${mesNumeros.take(5).map((n) => "N°$n").join(" - ")}\n'
              'Arrivée : $arriveeStr\n'
              'Mise : ${fmtEuros(mise)} € → $gainStr';
        } else if (nbBons == 4) {
          final div4 = dividendeQuinte4sur5;
          if (div4 != null) {
            gainNet = mise * div4 - mise;
            titre = '⭐ 4/5 Quinté — +${fmtEuros(gainNet)} €';
          } else {
            gainNet = 0;
            titre = '⭐ 4/5 du Quinté — Bonus possible !';
          }
          alertType = AlertType.resultatsGagnant;
          messageResultat =
              '⭐ 4 chevaux sur 5 bons pour le Quinté+ !\n'
              '${tc.nomCourse} — ${tc.hippodrome}\n'
              'Vos numéros : ${mesNumeros.take(5).map((n) => "N°$n").join(" - ")}\n'
              'Arrivée : $arriveeStr\n'
              'Mise : ${fmtEuros(mise)} €'
              '${div4 != null ? " → Bonus : +${fmtEuros(gainNet)} €" : "\nVérifiez si un bonus de consolation s'applique sur PMU.fr"}';
        } else if (nbBons == 3) {
          titre = '👍 3/5 du Quinté — pas cette fois';
          alertType = AlertType.resultatsPerdant;
          messageResultat =
              '😔 3 chevaux sur 5 bons pour le Quinté+.\n'
              '${tc.nomCourse} — ${tc.hippodrome}\n'
              'Vos numéros : ${mesNumeros.take(5).map((n) => "N°$n").join(" - ")}\n'
              'Arrivée : $arriveeStr';
        } else {
          titre = '😔 Quinté+ perdu — $nbBons/5 bons';
          alertType = AlertType.resultatsPerdant;
          messageResultat =
              '😔 Quinté+ non validé ($nbBons/5 chevaux corrects).\n'
              '${tc.nomCourse} — ${tc.hippodrome}\n'
              'Vos numéros : ${mesNumeros.take(5).map((n) => "N°$n").join(" - ")}\n'
              'Arrivée : $arriveeStr';
        }

      // ── CAS 5 : Pas de numéros enregistrés → résultat brut ──────────────
      } else {
        // Branche NEUTRE. Elle reçoit désormais aussi les libellés inconnus
        // (★ CORRECTION 1) : aucun montant, aucun rapport, aucune perte
        // annoncée — seulement le fait sportif.
        titre = '📋 Résultat : ${tc.nomCourse}';
        alertType = AlertType.courseEnCours;
        messageResultat =
            'Arrivée officielle : $arriveeStr\n'
            '${tc.hippodrome}'
            '${typePariRepertorie ? '' : "\nType de pari non répertorié (« $typePari ») : aucun montant n'est établi."}';
      }

      // ★ v3.0 : Notification enrichie avec arrivée + gain calculé
      // ★ Anti-doublon push : UN SEUL _addAlert ici — _addAlert appelle déjà
      //   _sendNativeNotification() → supprimer l'ancien appel signalerResultat()
      //   qui créait un 2ème push avec un ID différent (${courseKey}_result_YYYYMMDD)
      //   et contournait ainsi le filtre _sentAlertIds.
      _addAlert(AppAlert(
        id: '${resultKey}_resultat',
        type: alertType,
        // ★ A31 — résultat officiel : réglage `activerResultats`.
        provenance: ProvenanceNotif.resultatOfficiel,
        titre: titre,
        message: messageResultat,
        timestamp: DateTime.now(),
        numReunion: tc.numReunion,
        numCourse:  tc.numCourse,
        dateStrCourse: _dateStrYYYYMMDD(tc.heureDepart),
        jourProgramme: _jourProgrammeOfficiel(tc),
        storageKeySuivi: tc.storageKey,
        heureDepart: tc.heureDepart,
      ));

      // ★ Notification supplémentaire si l'arrivée finale contient des DQ
      // (chevaux disqualifiés APRÈS la course qui modifient le classement)
      // ★ MANDAT IDENTITE (§6) — lecture SYMÉTRIQUE de l'écriture : la clé du
      //   détecteur est datée par le jour du programme. `tc.key` peut, pour un
      //   ticket sans jour de programme établi, fabriquer une clé depuis
      //   `heureDepart` et rencontrer l'entrée d'une autre course. On passe
      //   donc par l'accesseur d'identité, qui refuse toute lecture sans jour.
      final disqFinaux = disqPourCourseIdentite(
        numReunion: tc.numReunion,
        numCourse: tc.numCourse,
        jourProgramme: tc.jourProgramme,
      ).toSet();
      // On considère qu'il y a un DQ significatif si on en a détecté pendant
      // la course ET qu'il n'est pas dans l'arrivée officielle
      final disqNonDansArrivee = disqFinaux.where(
          (n) => !arriveeRetenue.contains(n)).toList();
      if (disqNonDansArrivee.isNotEmpty) {
        final disqStr = disqNonDansArrivee.map((n) => 'N°$n').join(', ');
        _addAlert(AppAlert(
          id: '${resultKey}_disq_final',
          type: AlertType.courseEnCours,
          // ★ A31 — DQ confirmé : événement sans réglage dédié.
          provenance: ProvenanceNotif.disqualification,
          titre: '⚠️ DQ confirmé — arrivée officielle recalculée',
          message: '$disqStr disqualifié(s) — arrivée officielle :\n'
                   '$arriveeStr\n'
                   '${tc.nomCourse} — ${tc.hippodrome}',
          timestamp: DateTime.now(),
          numReunion: tc.numReunion,
          numCourse:  tc.numCourse,
          jourProgramme: _jourProgrammeOfficiel(tc),
          heureDepart: tc.heureDepart,
          storageKeySuivi: tc.storageKey,
        ));
      }

      // ═══════════════════════════════════════════════════════════════════
      // ★ CORRECTION 1 (mandat 22/12) — RÉSOLUTION OFFICIELLE PAR TICKET.
      //
      // ── DÉFAUTS MESURÉS AVANT CORRECTION (témoin mandat2212_c1) ───────
      //   • la boucle propageait le booléen du TYPE D'ALERTE et le montant
      //     calculé POUR LE SUIVI à TOUTES les prédictions de la course ;
      //   • le filtre ne vérifiait que `numReunion` / `numCourse` et
      //     `isCorrect == null` : ni la DATE, ni le cheval, ni la combinaison,
      //     ni la mise du destinataire n'étaient contrôlés — l'ordre d'arrivée
      //     des réponses changeait donc le résultat ;
      //   • `validatePrediction` possède son propre repli sur la cote
      //     (`(old.cote × mise) − mise`), qui transformait une absence de
      //     rapport en gain réalisé.
      //
      // ── LA RÈGLE APPLIQUÉE ICI ─────────────────────────────────────────
      //   ① Le FAIT SPORTIF et le TEXTE DE L'ALERTE (calculés plus haut)
      //      n'écrivent AUCUNE valeur financière : une notification n'est
      //      jamais une preuve comptable.
      //   ② La seule source du résultat financier est la chaîne OFFICIELLE
      //      `obtenirResultatOfficiel()` : elle rend un `ResultatOfficielCourse`
      //      portant l'arrivée groupée, le drapeau `arriveeDefinitive` et les
      //      rapports ; elle sert d'abord le STOCKAGE (aucun réseau), et ne
      //      fait qu'UNE tentative réseau ensuite.
      //   ③ Chaque ticket est résolu SÉPARÉMENT par le moteur officiel, via
      //      `appliquerVerdictGainPredictionSecurise` : celui-ci relit l'état
      //      frais, construit SON ticket avec SES numéros, SON ordre, SA
      //      variante et SA mise, applique `resoudreGainTicketDepuisDonnees`
      //      puis la politique d'écriture B-4.3. Aucun montant n'est transmis
      //      d'un ticket à un autre, aucun `firstWhere`, aucune propagation.
      //   ④ Aucune écriture si la chaîne n'a rien rendu : une information
      //      provisoire ou incomplète ne doit JAMAIS provoquer une écriture
      //      prématurée — `ticketsARattraper()` écarte les tickets dont
      //      `etatGain != null`, le rattrapage ultérieur les reprendra.
      //   ⑤ `arriveeDefinitive == null` ne produit AUCUNE perte : le moteur
      //      exige `arriveeDefinitive == true` pour prononcer une perte
      //      (`_blocEstDemontreComplet`), mais accepte un GAIN démontré par un
      //      rapport publié.
      //   ⑥ La garde A-0 est conservée : un Gagnant+Placé ne reçoit AUCUNE
      //      écriture depuis cette voie simplifiée (deux composantes, deux
      //      mises : il est résolu par la chaîne B-4.5).
      // ═══════════════════════════════════════════════════════════════════
      // ★ MANDAT 23/12 — TROISIÈME ÉTAT : « TRAITEMENT EFFECTIVEMENT TERMINÉ ».
      //
      //   `_resultatsVerifies` ne doit contenir QUE des traitements FINIS. La
      //   question posée ici est donc : « le fait officiel dont dépend le
      //   traitement est-il ÉTABLI ? ». Deux lectures concourent, dans l'ordre
      //   de leur autorité :
      //     ① le DRAPEAU DÉFINITIF de l'arrivée, lu par la chaîne officielle
      //        (`arriveeDefinitive`), et
      //     ② le FAIT OFFICIEL déjà obtenu (au moins un ticket de la course
      //        porte un verdict ET un résultat officiel persisté — aujourd'hui
      //        ou par une exécution antérieure).
      //   Si aucun des deux n'est vrai, RIEN n'est consommé : la course reste
      //   récupérable au cycle suivant. C'est exactement ce que le mandat exige
      //   (« empêcher qu'une tentative infructueuse ou provisoire consomme
      //   définitivement la possibilité de récupérer un résultat »).
      //
      //   ⚠️ Aucun marqueur nouveau n'est persisté : `_resultatsVerifies` garde
      //      son format, sa clé et son plafond (`take(100)`), donc la
      //      compatibilité des sauvegardes existantes est intacte.
      // ═══════════════════════════════════════════════════════════════════
      bool faitOfficielEtabli = false;
      // ★ MANDAT 23/12 — « TRAITEMENT EFFECTIVEMENT TERMINÉ » : la marque n'est
      //   posée que si le FAIT OFFICIEL est établi ET si AUCUN ticket candidat
      //   n'est resté dans un état indéterminé. Un seul ticket laissé
      //   `nonDetermine` suffit à conserver la course récupérable : la même
      //   course sera réinterrogée au cycle suivant, sans attendre un
      //   redémarrage.
      bool resteIndetermine = false;

      if (_pmuProvider != null) {
        // ★ MANDAT CORRECTIF (3ᵉ passe) : L'IDENTITÉ OFFICIELLE VIENT DU JOUR
        //   DU PROGRAMME, jamais du jour civil de l'instant de départ.
        //   DÉFAUT MESURÉ AVANT : `date: tc.heureDepart` forgeait `28122026`
        //   pour une course du programme du 27/12 partie le 28/12 à 00h15. Le
        //   résultat officiel était alors demandé sur une journée où cette
        //   course n'existe PAS : soit rien n'arrivait, soit — pire — la
        //   réponse d'une AUTRE course (mêmes numéros, autre journée) était
        //   prise pour ce résultat et écrite sur le ticket.
        //   Sans jour de programme démontré, `identiteCourse` reste `null` et
        //   RIEN n'est demandé ni écrit.
        final jourProgPmu = jjmmaaaaDepuisDateStr(tc.jourProgramme);
        final identiteCourse = jourProgPmu == null
            ? null
            : IdentiteCoursePmu.construire(
                date: DateTime(
                  int.parse(jourProgPmu.substring(4, 8)),
                  int.parse(jourProgPmu.substring(2, 4)),
                  int.parse(jourProgPmu.substring(0, 2)),
                ),
                numReunion: tc.numReunion,
                numCourse: tc.numCourse,
              );
        ResultatOfficielCourse? resultatOfficiel;
        if (identiteCourse != null) {
          final RecuperationOfficielle recup = await obtenirResultatOfficiel(
            identite: identiteCourse,
            autoriserReseau: true,
          );
          resultatOfficiel = recup.resultat;
          if (kDebugMode) {
            debugPrint('[AlertService] résultat officiel '
                '${identiteCourse.courseKey} : '
                '${recup.estDisponible ? "disponible" : recup.cause?.name}');
          }
          // ★ MANDAT 23/12 — LE FAIT OFFICIEL EST ÉTABLI QUAND LA CHAÎNE A
          //   RENDU UN RÉSULTAT **NON PROVISOIRE**.
          //   `estProvisoire` vaut `arriveeDefinitive == false` : une arrivée
          //   explicitement provisoire n'établit RIEN et ne consomme donc pas
          //   la possibilité de réinterroger la course. Un drapeau `null`
          //   (API muette) n'est pas « provisoire » : la chaîne a publié une
          //   arrivée et des rapports, ce qui est un fait exploitable — le
          //   moteur en tirera ce qu'il peut démontrer, et le ticket restera
          //   rattrapable s'il ne peut rien démontrer.
          if (resultatOfficiel != null && !resultatOfficiel.estProvisoire) {
            faitOfficielEtabli = true;
          }
        }

        // ── REPLI : preuves DÉJÀ EN MAIN, aucune requête supplémentaire ────
        // La chaîne officielle n'a rien rendu (course absente du dépôt et
        // endpoint par course muet, par exemple). Les rapports définitifs
        // viennent d'être lus pour CETTE course, et l'arrivée groupée vient
        // d'être décidée par `deciderArriveeOfficielle` (L0 prioritaire, repli
        // PMU ordonné). On construit donc le résultat officiel à partir de ces
        // deux faits, SANS nouvelle acquisition.
        //
        // ⚠️ `arriveeDefinitive` reste `null` ici : l'API est muette par cette
        //    voie, et ce silence n'est JAMAIS traduit en « définitif ». Le
        //    moteur prononcera donc ses motifs fermés au lieu d'une perte : un
        //    GAIN reste démontrable par le RAPPORT PUBLIÉ, une PERTE exige
        //    `arriveeDefinitive == true`.
        if (resultatOfficiel == null && decision.groupes.isNotEmpty) {
          final rapportsDecodes =
              PmuApiService.decoderRapportsDefinitifsPublic(jsonEncode(rapports));
          if (rapportsDecodes.isNotEmpty) {
            resultatOfficiel = construireResultatOfficiel(
              arriveeGroupes: decision.groupes,
              arriveeDefinitive: null,
              rapports: rapportsDecodes,
            );
          }
        }

        if (resultatOfficiel != null) {
          // ★ MANDAT CORRECTIF (§3) : L'IDENTITÉ EST LE JOUR DU PROGRAMME.
          //   `p.dateStr` porte désormais le jour du PROGRAMME (écrit par
          //   `bet_bottom_sheet`). Comparer au jour civil de `heureDepart`
          //   ferait échouer la correspondance pour une course du 27/12
          //   partie le 28/12 à 00h15 : le verdict ne serait jamais écrit.
          //   Repli historique (ticket sans `jourProgramme`).
          final jourProgTc = jjmmaaaaDepuisDateStr(tc.jourProgramme);
          // ⚠️ MANDAT CORRECTIF (2ᵉ passe) : le jour civil de `heureDepart`
          //   n'est PAS le jour du programme — pour une course partie après
          //   minuit il porte J+1. L'utiliser comme identité écrivait un
          //   verdict officiel sur le pari d'une AUTRE journée.
          //   ⇒ sans jour de programme démontré, AUCUNE écriture.
          if (jourProgTc == null) {
            // Rien n'est écrit : le ticket reste en attente, sa donnée est
            // conservée intacte.
          } else {
          final jourCourse = DateTime(
                  int.parse(jourProgTc.substring(4, 8)),
                  int.parse(jourProgTc.substring(2, 4)),
                  int.parse(jourProgTc.substring(0, 2)),
                );
          // Instantané pris AVANT la boucle : la boucle relit l'état frais
          // ticket par ticket (méthode `appliquerVerdictGainPredictionSecurise`).
          final candidats = _pmuProvider!.predictions.where((p) {
            if (p.numReunion != tc.numReunion) return false;
            if (p.numCourse != tc.numCourse) return false;
            // IDENTITÉ COMPLÈTE : la DATE fait partie de la course. Deux
            // courses de jours différents portant les mêmes numéros sont
            // DEUX courses distinctes.
            final jour = _jourCivilDeDateStr(p.dateStr);
            if (jour == null) return false; // date inexploitable : aucune écriture
            if (jour != jourCourse) return false;
            // Un ticket déjà arbitré n'est jamais réécrit par cette voie —
            // ★ MANDAT 23/12 : SAUF un ancien `nonDetermine` RÉCUPÉRABLE, que
            //   la condition COMMUNE et TYPÉE autorise à réexaminer. Un verdict
            //   définitif, un remboursement établi, une perte établie, une
            //   décision prise ou un motif inexploitable restent exclus.
            if (p.etatGain != null) {
              return repriseIndetermineEligible(
                etatEstIndetermine: p.etatGainEstIndetermine,
                resultatOfficielPersiste: p.resultatOfficielPmuPersiste,
                decisionEnregistree: p.decisionGainPmu != null,
                nomMotifNonDetermination: p.motifNonDetermination?.name,
              );
            }
            return true;
          }).toList();

          for (final pred in candidats) {
            // ★ LOT A-0 (protection P3) — Gagnant+Placé : deux composantes,
            //   deux mises. Aucune écriture depuis la voie simplifiée.
            if (estTypeGagnantPlace(pred.typePari)) continue; // A-0
            // ★ MANDAT 23/12 — RÉSOLUTION AVANT ÉCRITURE, SUR L'ÉTAT FRAIS.
            //   Un `VerdictGain.nonDetermine` est une réponse valide du moteur,
            //   mais il ne justifie AUCUNE écriture de règlement : sur un
            //   ticket vierge, l'écrire le graverait (`etatGain != null` écarte
            //   ensuite le ticket du rattrapage) et la reprise deviendrait
            //   impossible quand le rapport sortira. On résout donc ici, avec
            //   le MÊME moteur B-3 que la voie sécurisée, et on ne va plus loin
            //   que si le verdict est concluant.
            //
            //   ⚠️ Le verdict est calculé sur le ticket TEL QU'IL EST
            //      MAINTENANT. `appliquerVerdictGainPredictionSecurise` le
            //      recalcule ensuite sur son propre état frais : ce contrôle est
            //      un FILTRE D'ENTRÉE, il ne remplace pas la résolution de la
            //      voie sécurisée et ne transmet aucun montant.
            final fraisIci = _pmuProvider!.predictions.firstWhere(
              (p) => p.id == pred.id,
              orElse: () => pred,
            );
            final construit = construireTicketPrediction(fraisIci);
            if (!construit.estExploitable) {
              // Capture inexploitable : `ticketsARattraper()` la reprendra,
              // mais le traitement n'est PAS terminé pour autant.
              resteIndetermine = true;
              continue; // capture inexploitable
            }
            final verdictAvant = resoudreGainTicketDepuisDonnees(
              ticket: construit.ticket!,
              resultat: resultatOfficiel,
            );
            // ⚠️ `estNonDetermine` : accesseur du verdict, LU, jamais recopié.
            if (verdictAvant.estNonDetermine) {
              // Réponse valide mais INCONCLUANTE : aucune écriture, le ticket
              // reste « en attente » et donc rattrapable au cycle suivant.
              //
              // ★ MANDAT 23/12 — ET LA COURSE RESTE RÉCUPÉRABLE ELLE AUSSI :
              //   `resteIndetermine` empêche la pose de la marque « TERMINÉ »
              //   dans `_resultatsVerifies`. Sans ce drapeau, une arrivée
              //   publiée mais insuffisante à démontrer le sort d'UN ticket
              //   consommerait la seule chance de réinterroger la course dans
              //   le processus — c'est précisément le défaut mesuré par K-5.
              resteIndetermine = true;
              continue;
            }
            // Résolution INDIVIDUELLE : le moteur officiel construit le ticket
            // du destinataire avec ses propres données, puis écrit.
            await _pmuProvider!.appliquerVerdictGainPredictionSecurise(
              pred.id,
              resultatOfficiel,
              enregistrerMontantOfficiel: true,
              intent: IntentEcritureVerdict.actualisationOfficielle,
            );

            // ── FAIT SPORTIF, dérivé du SEUL verdict officiel ────────────
            // L'état frais est relu APRÈS l'attente. `isCorrect` et
            // `gainRealise` sont ensuite écrits à partir du verdict, JAMAIS
            // d'une cote ni du type d'alerte :
            //   • attribue  → gagnant, net = brut officiel − mise ;
            //   • perdu     → perdant, net = −mise (perte DÉMONTRÉE) ;
            //   • rembourse → aucun gain, aucun net (remboursement distinct) ;
            //   • nonDetermine ou aucun verdict → AUCUNE écriture : le ticket
            //     reste « en attente » et donc rattrapable.
            final frais = _pmuProvider!.predictions.firstWhere(
              (p) => p.id == pred.id,
              orElse: () => pred,
            );
            final etat = frais.etatGain;
            if (etat == EtatGain.attribue) {
              final brut = frais.montantOfficielPmu;
              final miseFrais = frais.montantMise;
              if (brut != null && miseFrais > 0) {
                _pmuProvider!.validatePrediction(
                  pred.id,
                  isCorrect: true,
                  montantMise: miseFrais,
                  gainRealise: brut - miseFrais,
                );
              }
            } else if (etat == EtatGain.perdu) {
              final miseFrais = frais.montantMise;
              if (miseFrais > 0) {
                _pmuProvider!.validatePrediction(
                  pred.id,
                  isCorrect: false,
                  montantMise: miseFrais,
                  gainRealise: -miseFrais,
                );
              }
            }
          }
        }
      }
      }

      // ── Notifier la mémoire IA du résultat réel ──────────────────────────
      // La mémoire IA compare les pronostics et ajuste les poids adaptatifs.
      // On utilise iaMemKey si disponible (clé précise depuis le pari),
      // sinon on construit la clé standard pour rétrocompatibilité.
      if (arriveeRetenue.isNotEmpty) {
        // ★ MANDAT CORRECTIF (§3) : la clé de mémoire IA porte le JOUR DU
        //   PROGRAMME — c'est le format canonical de `IaMemoryService`
        //   (`R{nR}C{nC}_JJMMAAAA`). L'ancienne construction recollait le
        //   jour civil de l'instant de départ (faux de 24 h pour une course
        //   partie après minuit) et produisait une clé à double date.
        // ⚠️ MANDAT CORRECTIF (2ᵉ passe) : le jour civil de `heureDepart`
        //   n'est pas le jour du programme ⇒ aucun repli. Sans jour de
        //   programme démontré, aucune clé mémoire n'est forgée.
        //   ★ A48 : le jour officiel est désormais résolu À L'INTÉRIEUR du
        //   helper centralisé (`verifierCleMemoireIa`), qui ne rend une clé
        //   que si l'identité est démontrée — plus de variable locale ici.
        //   ⚠️ MANDAT CORRECTIF (3ᵉ passe) : LE REPLI `tc.key` EST SUPPRIMÉ.
        //   `tc.key` est construit sur `heureDepart` (convention historique,
        //   conservée intacte) : pour une course partie après minuit il porte
        //   J+1. Transmettre cette clé à `IaMemoryService` enregistrerait le
        //   résultat officiel sous une AUTRE journée que celle du pronostic —
        //   c'est exactement la contamination de la mémoire IA à interdire.
        //   Sans jour de programme démontré NI `iaMemKey` démontré, on
        //   n'enregistre RIEN : la mémoire n'est pas nourrie d'une identité
        //   incertaine. Le résultat sportif reste porté par le ticket.
        //
        // ★ MANDAT CORRECTIF A48 (§2) — `tc.iaMemKey` N'EST PLUS PRIORITAIRE
        //   SANS CONTRÔLE. L'autorité d'identité est le triptyque
        //   (jour officiel du programme, numéro de réunion, numéro de course) ;
        //   `iaMemKey` n'est qu'une clé STOCKÉE, exploitable seulement si elle
        //   CONCORDE. Une clé historique portant le jour civil du DÉPART (J+1)
        //   ou un autre RR/CC enregistrait sinon le résultat officiel sous
        //   l'identité d'une AUTRE course. La décision est prise par le helper
        //   centralisé (`date_utils.dart`) : clé historique concordante
        //   conservée TELLE QUELLE, sinon clé canonique si l'identité
        //   officielle est démontrée, sinon AUCUNE clé (état indéterminé).
        final CleMemoireIa decisionMemKey = verifierCleMemoireIa(
          iaMemKey: tc.iaMemKey,
          numReunion: tc.numReunion,
          numCourse: tc.numCourse,
          jourProgramme: tc.jourProgramme,
          ecriture: true,
        );
        final String? memKey = decisionMemKey.cle;
        if (memKey != null) {
        await IaMemoryService.instance.enregistrerResultat(
          courseKey: memKey,
          arriveeReelle: arriveeRetenue,
          // ★ ARB-57 / ARB-A6 bis — EFFECTIF RÉGLEMENTAIRE AUTHENTIQUE.
          //   Lu depuis les données officielles conservées (L0 puis dépôt),
          //   jamais déduit de la longueur de l'arrivée. `null` si la source
          //   est muette : on n'invente pas un effectif.
          nbParticipantsDeclares:
              IaMemoryService.instance.effectifInscritOfficiel(memKey),
        );
        }
        if (kDebugMode) {
          if (memKey != null) {
            debugPrint('IA Mémoire : résultat enregistré pour $memKey - '
              'Arrivée: ${arriveeRetenue.take(5).join("-")}');
          } else {
            debugPrint('IA Mémoire : résultat NON enregistré '
                '(identité de programme non démontrée) — '
                'Arrivée: ${arriveeRetenue.take(5).join("-")}');
          }
        }
      }

      // ═══════════════════════════════════════════════════════════════════
      // ★ MANDAT 23/12 — TROISIÈME ÉTAT : POSE DE LA MARQUE « TERMINÉ ».
      //
      //   Une seule condition, et elle est stricte :
      //       faitOfficielEtabli && !resteIndetermine
      //   • `faitOfficielEtabli` : le fait officiel existe réellement et n'est
      //     pas explicitement provisoire (voir plus haut) ;
      //   • `!resteIndetermine` : AUCUN ticket candidat n'est resté dans un
      //     état indéterminé (verdict `nonDetermine`, ou capture
      //     inexploitable).
      //   Autrement dit : « travail effectivement terminé », et rien d'autre.
      //
      //   ⚠️ Une tentative infructueuse, une panne réseau, une arrivée
      //      provisoire et une information incomplète laissent la clé ABSENTE
      //      de `_resultatsVerifies` : la course sera réinterrogée au cycle
      //      suivant, dans le MÊME processus, sans redémarrage et sans
      //      effacement de cache.
      //   ⚠️ La marque est prise AVANT la sauvegarde, et la sauvegarde est
      //      ATTENDUE : sans cela la marque ne survivrait pas à un arrêt
      //      immédiat, et le disque décrirait un état différent de la RAM.
      //      Le plafond `take(100)` et la clé `alert_resultats_verifies_v1`
      //      restent inchangés (compatibilité des sauvegardes).
      // ═══════════════════════════════════════════════════════════════════
      if (faitOfficielEtabli && !resteIndetermine) {
        _resultatsVerifies.add(resultKey);
        await _save();
      } else {
        // Ceinture ET bretelles : la marque ne doit JAMAIS préexister ici.
        _resultatsVerifies.remove(resultKey);
      }

      notifyListeners();
    } catch (e) {
      if (kDebugMode) debugPrint('_fetchResultatAuto error: $e');
      // En cas d'erreur réseau, on retire la clé pour réessayer
      _resultatsVerifies.remove(resultKey);
    }
  }

  /// ★ A6 (P5) — Liste FIABLE des partants d'une course suivie, ou `null`.
  ///
  /// Lit le programme déjà en mémoire (`DataRefreshService.programme`), exactement
  /// comme le fait déjà ce fichier pour retrouver une course (l.2085-2103).
  /// `ZtEquivHorse.numero` est une **String** (`z_models.dart:94`) : elle est
  /// convertie, jamais concaténée.
  ///
  /// Renvoie `null` si la course est absente du programme chargé ou si sa liste
  /// de partants est vide. Ce `null` signifie « vérification impossible », et
  /// **jamais** « arrivée suspecte » : l'appelant ne refuse rien dans ce cas.
  /// Aucune liste n'est jamais déduite de la longueur de l'arrivée.
  Set<int>? _partantsDeLaCourse(TrackedCourse tc) {
    // ★ MANDAT CORRECTIF (§3, 5ᵉ passe) — LE JOUR DU PROGRAMME EST UN
    //   CRITÈRE D'IDENTITÉ, ICI AUSSI. DÉFAUT MESURÉ (sonde du témoin T-DJ-1,
    //   même famille que le site jumeau de `DataRefreshService`) :
    //   l'arrivée officielle demandée pour le jour DU PROGRAMME était
    //   contrôlée contre les partants de la course de MÊMES NUMÉROS chargés
    //   depuis le programme du JOUR COURANT. Mesure exacte :
    //   « repli PMU contient des numéros absents des partants (7, 4, 9, 1) —
    //   arrivée refusée ». Le résultat officiel n'était donc jamais écrit.
    //   • jour de programme non établi → `null` : contrôle impossible, aucun
    //     rejet prononcé (règle conservée) ;
    //   • partants en mémoire d'une AUTRE journée → `null`, même règle ;
    //   • même journée → les numéros de CETTE course-là.
    final String? jourDuTicket = jjmmaaaaDepuisDateStr(tc.jourProgramme);
    if (jourDuTicket == null) return null;
    for (final reunion in DataRefreshService.instance.reunions) {
      final rMatch = RegExp(r'R(\d+)').firstMatch(reunion.code);
      final rNum =
          rMatch != null ? int.tryParse(rMatch.group(1) ?? '') ?? 0 : 0;
      if (rNum != tc.numReunion) continue;
      ZtCourse? course;
      for (final c in reunion.courses) {
        if (c.numCourse == tc.numCourse) {
          course = c;
          break;
        }
      }
      if (course == null || course.partants.isEmpty) return null;
      final String? jourEnMemoire = course.jourProgrammeJjmmaaaa;
      if (jourEnMemoire == null || jourEnMemoire != jourDuTicket) return null;
      final numeros = <int>{};
      for (final p in course.partants) {
        final n = int.tryParse(p.numero);
        if (n != null) numeros.add(n);
      }
      return numeros.isEmpty ? null : numeros;
    }
    return null;
  }

  // ── Affichage in-app overlay ──────────────────────────────────────────────

  static void showInAppAlert(BuildContext context, AppAlert alert) {
    final color = alert.type.color;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 5),
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xFF0A1F12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: color.withValues(alpha: 0.6)),
        ),
        margin: const EdgeInsets.all(12),
        content: Row(children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(alert.type.icon, color: color, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(alert.titre,
                  style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 12)),
              Text(alert.message,
                  style: const TextStyle(color: Colors.white60, fontSize: 10),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis),
            ]),
          ),
        ]),
      ),
    );
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  static String _formatHeure(DateTime dt) =>
      '${dt.hour.toString().padLeft(2, '0')}h${dt.minute.toString().padLeft(2, '0')}';

  /// Formate une date en 'YYYYMMDD' pour l'API PMU et RaceDetailScreen.
  static String _dateStrYYYYMMDD(DateTime dt) =>
      '${dt.year}${dt.month.toString().padLeft(2, '0')}${dt.day.toString().padLeft(2, '0')}';

  /// ★ MANDAT IDENTITE (§5.2) — JOUR OFFICIEL DU PROGRAMME d'un suivi, en
  /// `JJMMAAAA`, ou `null` s'il n'est PAS ÉTABLI.
  ///
  /// Ne retombe JAMAIS sur `heureDepart` : une date « bien formée » tirée de
  /// l'instant de départ n'est pas une preuve officielle d'identité.
  static String? _jourProgrammeOfficiel(TrackedCourse tc) =>
      jjmmaaaaDepuisDateStr(tc.jourProgramme);

  // ══════════════════════════════════════════════════════════════════════════
  //  ★ B5c — Reset complet sous barrière d'écriture
  // ══════════════════════════════════════════════════════════════════════════

  /// Vide la RAM d'AlertService PUIS exécute [supprimerLesCles], le tout sous
  /// une barrière qui empêche les huit chemins d'écriture du service de
  /// réécrire le disque après son effacement.
  ///
  /// Appelé exclusivement par `BackupService.reinitialiserComplet()`, en TÊTE,
  /// avant les cinq autres services.
  ///
  /// Pourquoi `AlertService` encadre-t-il l'effacement, contrairement aux
  /// autres services ? Parce qu'il est le seul à posséder cette barrière.
  /// Les autres (`EloService`, `CoteTrackerService`, `PronosticResultats`…)
  /// sont appelés APRÈS l'effacement, comme validé en B5, B5b et B5c-1..4.
  ///
  /// Pourquoi ne pas passer par `recharger()` ? Parce que `_load()` relit le
  /// disque — vide — mais ne jette pas les collections dont les clés sont
  /// absentes (`addAll` sans `clear` sur `_sentAlertIds`, `_resultatsVerifies`
  /// et `_resultatsVerifies`), et surtout parce que le prochain `_save()`
  /// réécrirait intégralement l'ancien contenu.
  ///
  /// Ordre imposé :
  ///   1. barrière ON               → aucune écriture ne peut NAÎTRE ;
  ///   2. génération++              → verrou définitif sur les suspendues ;
  ///   3. capture S1                → périmètre déjà connu, avant le drain ;
  ///   4. drain                     → les écritures engagées se terminent ;
  ///   5. vidage RAM + config défaut ;
  ///   6. [supprimerLesCles]        → l'effacement, ENCORE sous barrière ;
  ///   7. `finally`                 → barrière OFF + rappel resynchronisé.
  ///
  /// ⚠️ [supprimerLesCles] ne doit contenir que des `prefs.remove()` : toute
  ///    écriture y serait bloquée par la barrière (comportement voulu).
  ///
  /// ⚠️ R-11 ne peut pas être totalement fermé : `MethodChannel
  ///    .invokeMethod('showNotification')` dans [_sendNativeNotification]
  ///    n'est pas une écriture SharedPreferences et échappe à la barrière.
  ///    Le garde placé en tête de [_addAlert] ferme ce chemin à la source.
  Future<void> executerResetComplet(
      Future<void> Function() supprimerLesCles) async {
    _resetEnCours = true;   // 1. plus aucune écriture ne NAÎT
    _generationCache++;     // 2. verrou définitif sur les suspendues
    // ★ ARB-45 §2 — 2 bis. ESTAMPILLE D'ÉTAT : toute continuation d'émission
    //   née AVANT ce point atterrira sur une génération différente et sera
    //   neutralisée (elle libérera sa réservation sans rien écrire). C'est ce
    //   qui garantit qu'« une opération commencée avant un reset ne peut pas
    //   modifier tardivement le nouvel état RAM ou persistant ».
    _generationEtat++;
    try {
      // 3. Capture S1 — AVANT le drain, donc sur le cache d'entrée.
      //    `recalculerCoursesConseilIA` peut modifier ce cache pendant la
      //    fenêtre ; on veut le périmètre tel que l'utilisateur le voyait.
      _conseilIASilencieux = {
        for (final item in _coursesMatchingConseils)
          '${item.course.nom}_${item.reunion.lieu}',
      };

      // 4. Drain : on attend la fin de TOUTES les écritures engagées, y
      //    compris les sept chemins indépendants (registre unifié).
      //    Boucle plutôt qu'un `Future.wait` unique : `whenComplete` s'exécute
      //    en microtâche APRÈS la complétion, donc `Future.wait` peut se
      //    résoudre alors que le `remove` du registre n'a pas encore tourné.
      //    La condition garantit qu'on ne sort que registre réellement vide.
      while (_ecrituresEnCours.isNotEmpty) {
        final enVol = List<Future<bool>>.from(_ecrituresEnCours);
        try {
          await Future.wait(enVol);
        } catch (_) {
          // Une écriture qui échoue ne doit jamais faire échouer le reset.
          // L'erreur est déjà journalisée et mémorisée par _executerEcriture.
        }
      }

      // 5. État RAM neuf.
      //
      // ★ ARB-45 §3 — `_reservations` N'EST PAS VIDÉ ICI, ET C'EST VOLONTAIRE.
      //
      //   La consigne est explicite : « Ne jamais vider aveuglément
      //   `_reservations` pendant qu'une émission peut encore aboutir. » Or
      //   chaque entrée de `_reservations` correspond, PAR CONSTRUCTION, à une
      //   chaîne d'émission lancée (le `add` précède immédiatement le
      //   `_sendNativeNotification(...)`, sans `await` intermédiaire) : toutes
      //   sont donc susceptibles d'aboutir encore, et un `clear()` ici serait
      //   exactement le vidage aveugle interdit.
      //
      //   Ce qui est fait à la place — la REMISE, pas le vidage :
      //     • l'estampille `_generationEtat` vient d'être incrémentée, donc
      //       chaque continuation en vol est NEUTRALISÉE à l'atterrissage ;
      //     • chacune libère alors SA réservation (premier `remove` de chaque
      //       branche de la continuation) ;
      //     • aucune réservation ne survit donc à l'opération qui l'a créée, et
      //       après atterrissage de toutes les chaînes, `_reservations` est
      //       vide : « lors d'un reset complet réussi, aucune réservation
      //       fantôme provenant de l'ancien état ne subsiste ».
      //   Entre-temps, l'identifiant reste RÉSERVÉ : c'est ce qui empêche
      //   qu'une alerte identique soit réémise alors que son émission est
      //   encore physiquement en vol (absence de doublons, §6).
      //
      //   ⚠️ Limite assumée [DÉCLARÉ] : si un appel natif ne rendait JAMAIS la
      //      main, sa réservation resterait posée. C'est le seul cas où une
      //      réservation survivrait indéfiniment ; il est inatteignable par le
      //      chemin Dart (le canal rend la main ou lève), et le vider
      //      aveuglément pour s'en prémunir rouvrirait le doublon ci-dessus.
      _alerts.clear();
      _trackedCourses.clear();
      _sentAlertIds.clear();
      _resultatsVerifies.clear();
      _disqDetectes.clear();
      _conseilIANotifies.clear();
      _config = AlertConfig.defaut;

      // ★ R21 tour 6 (§2) — LE CACHE DE PLAGE DE SOMMEIL REVIENT A `inactive`.
      //
      //   DÉFAUT MESURÉ : l'étape 5 remet `_config` à `AlertConfig.defaut`,
      //   mais NE TOUCHAIT PAS `_plageSommeilCache`. Conséquence exacte : la
      //   clé `alerte_sommeil_v1` était bien SUPPRIMÉE du disque, mais le
      //   cache RAM conservait l'ancienne plage jusqu'au prochain `_load()`.
      //   Or `_sendNativeNotification` lit UNIQUEMENT ce cache (porte rendue
      //   synchrone en §3 du tour 4, pour ne pas rouvrir R-13). Une
      //   notification émise après le reset aurait donc encore été retenue
      //   — voire reportée dans la file — selon une plage que l'utilisateur
      //   venait précisément de réinitialiser.
      //
      //   VALEUR UTILISÉE : `PlageSommeil.inactive`, qui est l'état EXACT de
      //   `PlageSommeil.depuisJson(null)` — donc exactement ce que le disque
      //   effacé produira au prochain chargement. Aucune valeur par défaut
      //   nouvelle n'est inventée : on applique celle déjà définie par le
      //   module, et identique côté Kotlin (`KEY_SOMMEIL` absent → `inactif`,
      //   mêmes 22h00/07h00 et `actif=false`).
      //
      //   PORTÉE : c'est de l'hygiène de cache, pas une décision métier. Le
      //   réglage lui-même reste inchangé en fonctionnement normal, et il est
      //   PRÉSERVÉ par les resets partiels qui ne concernent pas les
      //   notifications : `reinitialiserIA()` n'efface que `_keysIA`, donc ni
      //   la clé ni ce cache ne bougent.
      _plageSommeilCache = PlageSommeil.inactive;

      // 6. Effacement disque — TOUJOURS sous barrière.
      await supprimerLesCles();
    } finally {
      // 7. Libération inconditionnelle, même sur exception : sans ce finally,
      //    une erreur laisserait le service muet jusqu'au redémarrage.
      _resetEnCours = false;
      // Rappel quotidien resynchronisé sur la config par défaut.
      // `_demarrerRappelQuotidien()` commence par `cancel()` puis sort
      // immédiatement (activerRappelQuotidien == false) : le timer s'arrête.
      // Il redémarrera si l'utilisateur réactive l'option (updateConfig).
      // Le watchdog de 60 s n'est PAS touché.
      _demarrerRappelQuotidien();
    }
    if (kDebugMode) {
      debugPrint('[AlertService] 🧹 Reset complet effectué '
          '(génération $_generationCache, '
          '${_conseilIASilencieux.length} courses déjà connues, '
          'disque non réécrit)');
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _watchdogTimer?.cancel();
    super.dispose();
  }
}

// ─── Modèle de course suivie ──────────────────────────────────────────────────
class TrackedCourse {
  final int numReunion;
  final int numCourse;
  final String nomCourse;
  final String hippodrome;
  final DateTime heureDepart;
  final String? nomCheval;          // cheval principal sélectionné
  final int? numeroCheval;          // numéro du cheval principal
  final double? miseEngagee;        // mise en €
  // ★ LOT B2-C : ventilation Gagnant / Placé (C-2a : mises seules, aucune cote).
  //   null = composante non renseignée (autre type de pari, ou donnée antérieure).
  final double? miseGagnant;        // mise engagée sur le Gagnant, en €
  final double? misePlace;          // mise engagée sur le Placé, en €
  // ★ SOUS-LOT B : cotes RÉELLEMENT connues au moment du pari, par composante.
  //   Elles servent uniquement au « Gain potentiel » AVANT l'arrivée : après
  //   la course, seuls les rapports officiels font foi. null = inconnue.
  //   Aucune valeur par défaut n'est jamais inventée (ni ×2, ni ×2.5, ni ×3).
  final double? coteGagnant;
  final double? cotePlace;
  final DateTime addedAt;
  // ★ Clé de stockage unique (avec timestamp) — persiste entre redémarrages
  final String? storageKey;

  /// ★ BLOC 3 / LOT 2 — MANDAT CORRECTIF (§3) : JOUR DU PROGRAMME (JJMMAAAA)
  ///   — l'AUTORITÉ D'IDENTITÉ du ticket.
  ///
  /// SÉPARATION IMPOSÉE PAR LE MANDAT :
  ///   • identité officielle de la course → jour du programme + R + C ;
  ///   • heure réelle du départ            → instant officiel (`heureDepart`) ;
  ///   • échéances T0 / T−10              → instant réel du départ.
  ///
  /// DÉFAUT MESURÉ AVANT CETTE CORRECTION : `key` dérivait le jour de
  /// `heureDepart` (l'INSTANT). Pour une course du programme du 27/12 partant
  /// le 28/12 à 00h15, la clé devenait `R1C3_28122026` — le LENDEMAIN — et ne
  /// retrouvait plus ni le programme (`dateStr = '27122026'`), ni l'arrivée
  /// officielle rangée sous `R1C3_27122026` (`zone_turf_service.dart:925`), ni
  /// le pronostic (`iaMemKey` construit de la même façon). C'est la famille de
  /// défauts PC-02 / NA-02 réintroduite sur l'identité.
  ///
  /// `null` ⇒ comportement HISTORIQUE INTACT : la clé continue d'être dérivée
  /// de `heureDepart`, exactement comme avant. Aucune clé historique n'est
  /// réécrite, aucune migration, aucun remplissage rétroactif.
  final String? jourProgramme;

  // ── Nouveaux champs (rétrocompatibles) ──────────────────────────
  final String typePari;            // 'Simple Gagnant','Simple Placé','Gagnant+Placé','Couplé Gagnant','Couplé Placé','Tiercé','Quarté+','Quinté+'
  final List<int> numerosJoues;     // tous les numéros joués (ex: [7,4,2,10,3] pour Quinté)
  // ── Clé mémoire IA (lien entre pari et pronostic enregistré) ────
  final String? iaMemKey;           // clé utilisée dans IaMemoryService
  // ── Score de confiance IA du cheval sélectionné ───────────────────
  final double scoreIA;             // score IA 0–100
  // ── Cote du cheval au moment du pari ─────────────────────────────
  final double cote;               // cote PMU ex: 6.5 → gain = mise × cote
  // ── Résultat persisté (★ nouveau – évite de reperdre le résultat à la navigation) ──
  final bool? isGagne;             // null = inconnu, true = gagné, false = perdu
  final List<int> arriveeFinale;   // ordre d'arrivée officiel persisté
  final String? messageResultat;   // message affiché lors du résultat
  // ── Dividende PMU réel (récupéré post-course via API rapports-definitifs) ──
  final double? dividendePmuReel;  // ex: 45.2 → retour pour 1€ misé (null = pas encore récupéré)
  final String? combinaisonPmu;    // ex: "5-12-3" → numéros gagnants PMU officiels

  // ══════════════════════════════════════════════════════════════════════════
  //  ★ LOT B-2 — ARRIVÉE OFFICIELLE STRUCTURÉE (2 champs FACULTATIFS)
  //
  //  POURQUOI CES CHAMPS EXISTENT — mesuré, pas supposé :
  //  `arriveeFinale` (ci-dessus) est une `List<int>` APLATIE. Elle ne peut pas
  //  représenter deux chevaux ex æquo : `[5, 7]` et `[7, 5]` y sont
  //  indiscernables, et le rang de chaque cheval devient indéterminable.
  //  Trois courses réelles portent un ex æquo dans les captures :
  //    prog_17112026 R5C5  [[2],[4],[5,7],[8],[3],[6]]
  //    prog_17112026 R6C5  [[12],[1,7],[9],[2],[10],[8],[6],[13],[5]]
  //    prog_20112026 R5C7  [[4],[6],[1,5],[2]]
  //
  //  RÈGLES ABSOLUES DE CE LOT :
  //   • `arriveeFinale` GARDE son format et son fonctionnement, à l'identique.
  //     Ces deux champs sont ADDITIFS et ne la remplacent pas.
  //   • Aucun groupe n'est JAMAIS reconstruit à partir d'une liste aplatie :
  //     `arriveeGroupes` ne peut contenir qu'une structure reçue telle quelle.
  //   • `null` = « groupes non connus ». Ce n'est PAS « pas d'ex æquo ».
  //     Un ticket historique n'aura jamais de groupes inventés.
  // ══════════════════════════════════════════════════════════════════════════

  /// Groupes d'arrivée EXACTS tels que publiés par l'API (`List<List<int>>`),
  /// chaque sous-liste étant un rang (plusieurs numéros = ex æquo).
  /// `null` = informations non disponibles. Jamais déduit d'[arriveeFinale].
  final List<List<int>>? arriveeGroupes;

  /// Caractère DÉFINITIF de l'arrivée.
  /// `null` = inconnu (ticket historique, ou API muette). `false` = provisoire.
  /// Une arrivée provisoire ne doit JAMAIS être présentée ni exploitée comme
  /// définitive ; l'absence d'information n'autorise pas à conclure « définitive ».
  final bool? arriveeDefinitive;

  /// `true` s'il y a au moins un ex æquo dans les groupes CONNUS.
  /// `false` si les groupes sont inconnus : on n'affirme pas l'absence.
  bool get aDesExAequo => arriveeGroupes?.any((g) => g.length > 1) ?? false;

  /// ★ LOT B-2 — les groupes connus décrivent-ils EXACTEMENT cette liste plate ?
  ///
  /// Comparaison stricte, dans l'ordre : un aplatissement de groupes est
  /// ordonné par rangs, donc la comparaison positionnelle est la bonne.
  /// Sert uniquement à décider si une donnée DÉJÀ STOCKÉE reste valable après
  /// le remplacement de `arriveeFinale`. Ne fabrique jamais de groupes.
  static bool _groupesCoherentsAvec(
    List<List<int>>? groupes,
    List<int> plate,
  ) {
    if (groupes == null) return false;
    final aplati = <int>[for (final g in groupes) ...g];
    if (aplati.length != plate.length) return false;
    for (var i = 0; i < aplati.length; i++) {
      if (aplati[i] != plate[i]) return false;
    }
    return true;
  }

  /// Aplatit les groupes SANS PERTE, en conservant l'ordre des rangs.
  /// Retourne `null` si les groupes sont inconnus : un appelant ne peut pas
  /// fabriquer une arrivée plate à partir de rien.
  List<int>? get arriveeGroupesAplatis =>
      arriveeGroupes == null ? null : <int>[for (final g in arriveeGroupes!) ...g];

  // ══════════════════════════════════════════════════════════════════════════
  //  ★ ÉTAPE 4-F — CAPTURE DU PARI RÉELLEMENT JOUÉ (4 champs FACULTATIFS)
  //
  //  Contrat STRICTEMENT identique à celui de `UserPrediction` :
  //   • les QUATRE champs sont `null` pour tout ticket antérieur à 4-F ;
  //   • aucune valeur n'est jamais déduite, devinée ni reconstituée ;
  //   • `numerosJoues` GARDE sa signification historique (ensemble trié) ;
  //   • `typePari` reste inchangé : la variante vit dans [varianteChoisie].
  //
  //  ⚠️ CES CHAMPS DOIVENT ÊTRE PROPAGÉS PAR TOUTES LES RECONSTRUCTIONS.
  //     Ce fichier reconstruit `TrackedCourse` champ par champ à trois endroits
  //     (`ajouterSuivi`, `withResultat`, `withDividende`). Oublier une ligne
  //     ici perd la donnée en silence — exactement le défaut déjà rencontré
  //     sur `storageKey` (lot R1) puis sur la ventilation G+P (lot B2-C).
  // ══════════════════════════════════════════════════════════════════════════

  /// Code API PMU réellement visé (`'E_TIERCE'`, `'E_QUARTE_PLUS'`…).
  /// `null` = non capturé. Aucune valeur par défaut.
  final String? codePmuOfficiel;

  /// Variante **choisie par le parieur** : `'ordre'` ou `'desordre'`.
  /// Renseignée uniquement pour Tiercé Ordre/Désordre et Couplé Ordre.
  /// Reste `null` pour Quarté+/Quinté+ (le rapport officiel tranche).
  final String? varianteChoisie;

  /// Ordre des chevaux tel que saisi, lorsque le pari exige l'ordre.
  /// Invariant : le tri de ce champ doit être égal à [numerosJoues].
  final List<int>? numerosDansOrdre;

  /// Formule Multi / Mini Multi (`'en4'`…`'en7'`). Toujours `null` dans ce lot.
  final String? formulePari;

  // ═════════════════════════════════════════════════════════════════════════
  //  ★ LOT B-1 — GAINS PMU STRUCTURÉS (tous facultatifs)
  //
  //  Modèle JUMEAU de `UserPrediction` : contrat strictement identique, pour
  //  qu'aucune des deux représentations du même ticket ne puisse diverger.
  //
  //  RÈGLE DE COMPATIBILITÉ — ABSOLUE
  //   • `null` = ticket HISTORIQUE : le chemin de calcul actuel s'applique,
  //     strictement inchangé. Aucun recalcul rétroactif.
  //   • Les clés JSON ne sont écrites QUE si `etatGain != null` : un ticket
  //     historique relu puis réécrit garde EXACTEMENT 28 clés (verrou mesuré).
  //   • `dividendePmuReel` est CONSERVÉ et reste lu partout. Il n'est plus
  //     alimenté par le nouveau moteur, mais il n'est ni supprimé ni
  //     réinterprété.
  // ═════════════════════════════════════════════════════════════════════════

  /// État du gain, ou `null` pour un ticket historique (chemin legacy).
  final EtatGain? etatGain;

  /// Rapports officiels RÉELLEMENT attribués. `null` = jamais résolu.
  final List<RapportAttribue>? rapportsAttribues;

  /// État de la Tirelire, INDÉPENDANT du rapport Ordre.
  final EtatTirelire? etatTirelire;

  /// Dividende de la composante Gagnant d'un Gagnant+Placé, pour 1 €.
  final double? dividendeGagnant;

  /// Dividende de la composante Placé d'un Gagnant+Placé, pour 1 €.
  final double? dividendePlace;

  /// `miseBase` du bloc PMU employé, en centimes — AUDIT UNIQUEMENT (R17).
  final int? miseBaseCentimesUtilisee;

  /// Motif fermé expliquant un `etatGain == nonDetermine`.
  final MotifNonDetermination? motifNonDetermination;

  // ══════════════════════════════════════════════════════════════════════════
  //  ★ B1-T12 / ÉTAPE 1 — GAIN MANUEL ET LIAISON CERTAINE (côté suivi)
  //
  //  Mêmes règles que sur `UserPrediction`, et mêmes raisons :
  //    • `montantGainManuel` est le montant BRUT reçu, déclaré par
  //      l'utilisateur. Il est DISTINCT de `dividendePmuReel` et des sept
  //      champs B-1, qui restent les données OFFICIELLES du PMU. Aucune
  //      saisie manuelle n'écrit dans les champs PMU.
  //    • `null` = aucune saisie. `0.0` = l'utilisateur a déclaré 0 €.
  //    • `idTicketLie` porte l'`id` du `UserPrediction` jumeau, et `null`
  //      signifie « non lié » — jamais « à deviner ». Aucun rapprochement
  //      par réunion/course/heure n'est autorisé.
  // ══════════════════════════════════════════════════════════════════════════

  /// Montant BRUT réellement reçu, déclaré par l'utilisateur, en euros.
  /// `null` = aucune saisie → le PMU fait foi.
  final double? montantGainManuel;

  /// `id` du `UserPrediction` jumeau, si et seulement si la correspondance
  /// a été établie au moment de la création du pari. `null` = non lié.
  final String? idTicketLie;

  // ══════════════════════════════════════════════════════════════════════════
  //  ★ CHANTIER 1/3 — LE REMBOURSEMENT, DISTINCT DU GAIN (côté suivi)
  //
  //  Contrat STRICTEMENT IDENTIQUE à `UserPrediction.remboursementPmu` : même
  //  signification, même distinction absence / 0 €, même alimentation
  //  exclusivement officielle. Les deux représentations du même ticket ne
  //  peuvent donc pas diverger sur ce montant.
  //
  //  ⚠️ Clé JSON ÉCRITE UNIQUEMENT si la valeur est non nulle : un ticket
  //     historique relu puis réécrit garde EXACTEMENT ses 28 clés.
  // ══════════════════════════════════════════════════════════════════════════

  /// Somme des mises EFFECTIVEMENT reversées au joueur, en euros.
  ///
  /// `null` = aucun remboursement établi (PAS un 0 € officiel).
  /// Ne participe JAMAIS à un gain, ni à `isGagne`, ni à `dividendePmuReel`.
  final double? remboursementPmu;

  /// ★ R10 — Le ticket a-t-il de quoi identifier sa variante **sans deviner** ?
  ///
  /// CONTRAT STRICTEMENT IDENTIQUE à `UserPrediction.capturePariComplete`
  /// (approche FACTUELLE). L'ancienne version rendait `true` dès que le code
  /// PMU était présent, ce qui était faux dans cinq cas mesurés (Quinté+ sans
  /// numéro, Tiercé à deux numéros, ticket vide avec code forcé, ordre
  /// incohérent, Multi sans formule).
  ///
  /// `true` exige donc TOUT ceci : code PMU connu, type identifié, nombre de
  /// numéros EXACTEMENT celui attendu par le règlement, ordre réellement
  /// capturé si le pari l'impose (et cohérent avec `numerosJoues`), variante
  /// explicitement choisie s'il en faut une.
  ///
  /// ⚠️ Ne dit RIEN de la calculabilité financière : une mise absente ou un
  ///    rapport officiel manquant ne changent pas ce verdict.
  ///
  /// Getter DÉRIVÉ : jamais persisté.
  bool get capturePariComplete {
    if (codePmuOfficiel == null) return false;

    final type = typePariDepuisLibelle(typePari);
    if (type == TypePariJoue.inconnu) return false;

    final attendu = tailleCombinaisonAttendue(type);
    if (attendu == null || numerosJoues.length != attendu) return false;

    if (exigeOrdreExact(type)) {
      final ordre = numerosDansOrdre;
      if (ordre == null) return false;
      if (ordre.length != numerosJoues.length) return false;
      final triOrdre = List<int>.from(ordre)..sort();
      final triJoues = List<int>.from(numerosJoues)..sort();
      for (var i = 0; i < triOrdre.length; i++) {
        if (triOrdre[i] != triJoues[i]) return false;
      }
    }

    final exigeVariante = typePari == 'Tiercé Ordre' ||
        typePari == 'Tiercé Désordre' ||
        typePari == 'Couplé Ordre';
    return exigeVariante ? varianteChoisie != null : true;
  }

  /// ★ LOT B2-C — Mise totale réellement engagée (contrat B1) :
  /// - les deux composantes nulles → `miseEngagee` (pari historique mono-composante)
  /// - une seule nulle → `null` (état incomplet : aucun total inventé)
  /// - les deux présentes → somme des deux composantes
  /// Règle métier : 10 € saisis = 10 € Gagnant + 10 € Placé = 20 € engagés.
  double? get miseTotaleEngagee {
    if (miseGagnant == null && misePlace == null) return miseEngagee;
    if (miseGagnant == null || misePlace == null) return null;
    return miseGagnant! + misePlace!;
  }

  /// ★ LOT B2-C — Vrai si une seule des deux composantes est renseignée.
  bool get misesGagnantPlaceIncompletes =>
      (miseGagnant == null) != (misePlace == null);

  // ────────────────────────────────────────────────────────────────────────
  //  ★ B1-T12 / ÉTAPE 1 — LE GAIN RETENU (côté suivi), MÊME RÈGLE QUE LE
  //  MODÈLE `UserPrediction`, POUR QUE LES DEUX ÉCRANS NE DIVERGENT JAMAIS.
  //
  //  PRIORITÉ : ① gain manuel ② gain officiel PMU ③ indéterminé (`null`).
  //
  //  ⚠️ `dividendePmuReel` ET LES SEPT CHAMPS B-1 NE SONT PAS TOUCHÉS.
  //  Ils gardent leur sens officiel, et `affichageGainSuivi` continue de les
  //  lire comme avant. `gainRetenuBrut` est une VUE, pas une réécriture.
  // ────────────────────────────────────────────────────────────────────────

  /// Le montant BRUT retenu : manuel s'il existe, sinon celui établi par le
  /// verdict PMU, sinon `null` (= indéterminé, on n'affirme rien).
  double? get gainRetenuBrut {
    // ① La déclaration de l'utilisateur est prioritaire. `0.0` est un montant.
    final manuel = montantGainManuel;
    if (manuel != null) return manuel;

    // ② Le PMU fait foi quand l'utilisateur n'a rien déclaré.
    //
    //    ⚠️ MESURÉ AVANT D'ÉCRIRE : `EtatGain` est un ENUM d'ÉTATS
    //    (nonDetermine / attribue / perdu / rembourse) — il NE PORTE AUCUN
    //    MONTANT. Le montant brut officiel vit dans `rapportsAttribues[]`,
    //    chaque `RapportAttribue` exposant `montantRetour` (déjà calculé à
    //    sa construction comme `miseAppliquee × rapport.pourUnEuro`).
    //
    //    On se contente donc de SOMMER des montants DÉJÀ CALCULÉS. Aucune
    //    formule PMU n'est réappliquée ici, aucun rapport n'est reconstruit.
    //    On ne somme QUE si le verdict est `attribue` : un état
    //    `nonDetermine` ne porte aucun montant fiable, `perdu` vaut 0 brut
    //    et `rembourse` est un remboursement, pas un gain.
    if (etatGain == EtatGain.attribue) {
      final rapports = rapportsAttribues;
      if (rapports != null && rapports.isNotEmpty) {
        var total = 0.0;
        for (final r in rapports) {
          total += r.montantRetour;
        }
        return total;
      }
    }

    // ③ Rien de fiable : indéterminé. On ne retombe PAS sur la cote : ce
    //    serait exactement le défaut mesuré en B1-T12.
    return null;
  }

  /// Le gain NET retenu, ou `null` si la mise engagée est inconnue.
  ///
  /// Net = brut − mise réellement engagée.
  ///
  /// ⚠️ `mise > 0` et non `mise != null` : PARITÉ STRICTE avec
  /// `UserPrediction.gainRetenuNet`. Côté `UserPrediction`, `montantMise` est
  /// un `double` de défaut `0.0`, donc une mise absente s'y présente comme
  /// `0.0` ; le modèle y traite donc déjà `<= 0` comme « non renseignée ».
  /// Si ce getter-ci acceptait `0.0` comme une mise connue, le MÊME pari
  /// afficherait un net chiffré ici et `null` côté PROFIL. Une garde qui ne
  /// peut que transformer un nombre inventé en « indéterminé » explicite,
  /// jamais l'inverse — et qui n'a, à ce jour, AUCUN consommateur de
  /// production (mesuré : grep vide sur `gainRetenuNet` hors définitions).
  double? get gainRetenuNet {
    final brut = gainRetenuBrut;
    if (brut == null) return null;
    final mise = miseTotaleEngagee;
    if (mise == null || mise <= 0) return null;
    return brut - mise;
  }

  /// Un gain manuel a-t-il été déclaré ? (`0.0` compte comme déclaré.)
  bool get aGainManuel => montantGainManuel != null;

  /// Le ticket est-il lié de façon certaine à son `UserPrediction` jumeau ?
  bool get estLieAuProfil => idTicketLie != null;

  // ★ ÉTAPE 2 — INTERPRÉTATION EN LECTURE DU TYPE DE PARI.
  //
  //  Contrat strict :
  //   • `typePari` n'est JAMAIS modifié, normalisé ni réécrit ;
  //   • aucun getter ci-dessous n'écrit quoi que ce soit ;
  //   • `toJson` reste inchangé, et `fromJson` conserve son défaut existant
  //     (`?? 'Simple Gagnant'`) : ces valeurs sont DÉRIVÉES, jamais stockées ;
  //   • les anciens tickets gardent leur `storageKey` et leurs champs intacts.
  //
  //  ⚠️ POINT DÉLICAT, MESURÉ ET NON CORRIGÉ ICI : `fromJson` applique
  //     `j['typePari'] as String? ?? 'Simple Gagnant'`. Un ticket enregistré
  //     SANS clé `typePari` est donc relu comme « Simple Gagnant » — une
  //     supposition faite EN AMONT, dans le désérialiseur. La présente étape
  //     ne la modifie pas (elle changerait le comportement de chargement des
  //     anciens tickets, ce qui est interdit) ; elle ne peut donc pas la
  //     distinguer d'un vrai Simple Gagnant. C'est une limite assumée,
  //     documentée ici pour l'étape 3.

  /// Type de pari PMU canonique, ou `null` si le libellé enregistré n'est pas
  /// répertorié. Lecture seule.
  ///
  /// Un ticket « Gagnant+Placé » rend `null` : ce n'est pas un pari PMU mais
  /// un ticket applicatif à deux composantes.
  TypePariPmu? get typePmu => typePmuDepuisLibelleHistorique(typePari);

  /// `true` si le libellé enregistré est reconnu par le référentiel.
  bool get typePariReconnu => typePmu != null;

  /// `true` si le libellé est le ticket applicatif à deux composantes
  /// (« Gagnant+Placé »), volontairement hors référentiel PMU.
  bool get typePariHorsReferentielPmu =>
      estTicketApplicatifHorsReferentielPmu(typePari);

  /// `true` si le type est absent, vide ou inconnu : aucune interprétation
  /// possible. État signalé, jamais comblé par un type par défaut.
  bool get typePariNonResolu => typePmu == null && !typePariHorsReferentielPmu;

  TrackedCourse({
    required this.numReunion,
    required this.numCourse,
    required this.nomCourse,
    required this.hippodrome,
    required this.heureDepart,
    this.jourProgramme,
    this.storageKey,
    this.nomCheval,
    this.numeroCheval,
    this.miseEngagee,
    this.miseGagnant,
    this.misePlace,
    this.coteGagnant,
    this.cotePlace,
    DateTime? addedAt,
    this.typePari = 'Simple Gagnant',
    this.numerosJoues = const [],
    this.iaMemKey,
    this.scoreIA = 0.0,
    this.cote = 0.0,
    this.isGagne,
    this.arriveeFinale = const [],
    this.messageResultat,
    this.dividendePmuReel,
    this.combinaisonPmu,
    // ★ LOT B-2 — arrivée structurée (tous facultatifs, null par défaut)
    this.arriveeGroupes,
    this.arriveeDefinitive,
    // ★ ÉTAPE 4-F — capture du pari réellement joué (tous facultatifs)
    this.codePmuOfficiel,
    this.varianteChoisie,
    this.numerosDansOrdre,
    this.formulePari,
    // ★ LOT B-1 — gains PMU structurés (tous facultatifs, null par défaut)
    this.etatGain,
    this.rapportsAttribues,
    this.etatTirelire,
    this.dividendeGagnant,
    this.dividendePlace,
    this.miseBaseCentimesUtilisee,
    this.motifNonDetermination,
    // ★ B1-T12 / étape 1 — gain manuel et liaison certaine
    this.montantGainManuel,
    this.idTicketLie,
    // ★ CHANTIER 1/3 — remboursement officiel, distinct du gain
    this.remboursementPmu,
  }) : addedAt = addedAt ?? DateTime.now();

  /// Crée une copie avec résultat mis à jour (pour persister sans muter)
  TrackedCourse withResultat({
    required bool isGagne,
    required List<int> arrivee,
    required String message,
    List<List<int>>? arriveeGroupes,
    bool? arriveeDefinitive,
  }) => TrackedCourse(
    numReunion: numReunion,
    numCourse: numCourse,
    nomCourse: nomCourse,
    hippodrome: hippodrome,
    heureDepart: heureDepart,
    // ★ MANDAT CORRECTIF (§3) : le jour du PROGRAMME survit à la copie.
    //   Sans cette ligne, enregistrer un résultat ferait retomber `key` sur le
    //   jour de l'instant de départ — l'identité changerait au moment même où
    //   le résultat est écrit. Même piège que `storageKey` (R1).
    jourProgramme: jourProgramme,
    nomCheval: nomCheval,
    numeroCheval: numeroCheval,
    miseEngagee: miseEngagee,
    // ★ LOT B2-C : les deux composantes doivent survivre à la copie.
    miseGagnant: miseGagnant,
    misePlace: misePlace,
    // ★ SOUS-LOT B : les deux cotes par composante aussi (piège R1).
    coteGagnant: coteGagnant,
    cotePlace: cotePlace,
    addedAt: addedAt,
    typePari: typePari,
    numerosJoues: numerosJoues,
    iaMemKey: iaMemKey,
    scoreIA: scoreIA,
    cote: cote,
    isGagne: isGagne,
    arriveeFinale: arrivee,
    messageResultat: message,
    // ★ LOT B-2 — arrivée structurée. DEUX SOURCES, UNE SEULE VÉRITÉ.
    //
    //   `arrivee` (paramètre) REMPLACE `arriveeFinale` : la nouvelle arrivée
    //   fait foi. Propager aveuglément `this.arriveeGroupes` associerait donc
    //   des groupes à une liste plate qui ne leur correspond plus — exactement
    //   le genre d'incohérence silencieuse que ce chantier traque.
    //
    //   Choix retenu, explicite :
    //     • si l'appelant FOURNIT des groupes, ils sont retenus (chemin neuf) ;
    //     • sinon, on CONSERVE les groupes déjà connus UNIQUEMENT s'ils sont
    //       cohérents avec la nouvelle liste plate — c'est-à-dire s'ils
    //       s'aplatissent exactement dessus. Sinon `null` : « inconnus ».
    //   `arriveeDefinitive` ne dépend pas de la forme de l'arrivée : elle est
    //   conservée si l'appelant n'en fournit pas.
    arriveeGroupes: arriveeGroupes ??
        (_groupesCoherentsAvec(this.arriveeGroupes, arrivee)
            ? this.arriveeGroupes
            : null),
    arriveeDefinitive: arriveeDefinitive ?? this.arriveeDefinitive,
    dividendePmuReel: dividendePmuReel,
    combinaisonPmu: combinaisonPmu,
    // ★ ÉTAPE 4-F : capture du pari propagée. Un ticket Tiercé Ordre dont le
    //   résultat est enregistré doit conserver son ordre saisi et sa variante,
    //   sinon l'information disparaît à la première mise à jour de résultat.
    codePmuOfficiel: codePmuOfficiel,
    varianteChoisie: varianteChoisie,
    numerosDansOrdre: numerosDansOrdre,
    formulePari: formulePari,
    // ★ LOT B-1 : les gains structurés DOIVENT survivre à la copie.
    //   Sans ces sept lignes, une mise à jour de résultat effacerait les
    //   rapports attribués — exactement le défaut corrigé en 4-F pour les
    //   quatre champs de capture.
    etatGain: etatGain,
    rapportsAttribues: rapportsAttribues,
    etatTirelire: etatTirelire,
    dividendeGagnant: dividendeGagnant,
    dividendePlace: dividendePlace,
    miseBaseCentimesUtilisee: miseBaseCentimesUtilisee,
    motifNonDetermination: motifNonDetermination,
    // ★ B1-T12 / étape 1 — le gain manuel et la liaison survivent à la copie.
    //   Sans ces deux lignes, enregistrer un résultat effacerait le montant
    //   déclaré par l'utilisateur — même piège que 4-F, B-1 et R1.
    montantGainManuel: montantGainManuel,
    idTicketLie: idTicketLie,
    // ★ CHANTIER 1/3 — LE REMBOURSEMENT SURVIT À LA COPIE.
    //   Sans cette ligne, enregistrer un résultat effacerait le remboursement
    //   officiel : `totalReverse` et `resultatNet` deviendraient faux alors que
    //   les rapports, eux, seraient conservés. Même piège que 4-F / B-1 / R1.
    remboursementPmu: remboursementPmu,
    // ★ LOT R1 : `storageKey` DOIT être propagée.
    //   Sans cette ligne, la copie renvoyée par `withResultat()` perdait sa
    //   clé (mesuré : 0 occurrence de `storageKey` dans ce corps, contre 1
    //   dans `withDividende()` — asymétrie non intentionnelle).
    //   NB : la référence était un numéro de ligne (« l.3041 »), devenu faux
    //   après les insertions de B2-C → remplacé par le nom du champ.
    //   `_save()` sérialise ensuite `'storageKey': null` (l.611 → toJson) et
    //   `_load()` retombe sur `tc.storageKey ?? tc.key` (l.509) : au
    //   rechargement, l'entrée réapparaissait sous une clé SANS horodatage,
    //   distincte de la clé d'origine — la persistance demandée par R1
    //   échouait alors même que la session paraissait correcte.
    storageKey: storageKey,
  );

  /// Crée une copie avec le dividende PMU réel mis à jour
  TrackedCourse withDividende({
    required double dividende,
    required String combinaison,
  }) => TrackedCourse(
    numReunion: numReunion,
    numCourse: numCourse,
    nomCourse: nomCourse,
    hippodrome: hippodrome,
    heureDepart: heureDepart,
    nomCheval: nomCheval,
    numeroCheval: numeroCheval,
    miseEngagee: miseEngagee,
    // ★ LOT B2-C : les deux composantes doivent survivre à la copie.
    miseGagnant: miseGagnant,
    misePlace: misePlace,
    // ★ SOUS-LOT B : les deux cotes par composante aussi (piège R1).
    coteGagnant: coteGagnant,
    cotePlace: cotePlace,
    addedAt: addedAt,
    typePari: typePari,
    numerosJoues: numerosJoues,
    iaMemKey: iaMemKey,
    scoreIA: scoreIA,
    cote: cote,
    isGagne: isGagne ?? true,
    // ★ MANDAT CORRECTIF (§3) : le jour du PROGRAMME survit aussi à
    //   `withDividende` (même classe de défaut que `storageKey` / R1).
    jourProgramme: jourProgramme,
    arriveeFinale: arriveeFinale,
    messageResultat: messageResultat,
    dividendePmuReel: dividende,
    combinaisonPmu: combinaison,
    // ★ LOT B-2 : l'arrivée structurée survit à `withDividende`.
    //   `arriveeFinale` n'est PAS modifiée par ce chemin : les groupes restent
    //   donc cohérents par construction, et sont propagés tels quels.
    arriveeGroupes: arriveeGroupes,
    arriveeDefinitive: arriveeDefinitive,
    // ★ LOT B-1 : les gains structurés survivent aussi à `withDividende`.
    //   Ce chemin est utilisé par l'ancien moteur (`enregistrerDividendePmu`) ;
    //   il ne doit ni perdre ni écraser les rapports attribués par le nouveau.
    etatGain: etatGain,
    rapportsAttribues: rapportsAttribues,
    etatTirelire: etatTirelire,
    dividendeGagnant: dividendeGagnant,
    dividendePlace: dividendePlace,
    miseBaseCentimesUtilisee: miseBaseCentimesUtilisee,
    motifNonDetermination: motifNonDetermination,
    codePmuOfficiel: codePmuOfficiel,
    varianteChoisie: varianteChoisie,
    numerosDansOrdre: numerosDansOrdre,
    formulePari: formulePari,
    // ★ CHANTIER 1/3 — ASYMÉTRIE FERMÉE (même classe de défaut que R1).
    //
    //   `withResultat` propageait déjà `montantGainManuel`, `idTicketLie` et
    //   `remboursementPmu` ; `withDividende` — l'autre reconstructeur du même
    //   objet — ne les propageait PAS. Une simple mise à jour de dividende
    //   effaçait donc le remboursement officiel d'un ticket déjà résolu : le
    //   résultat financier devenait faux après une opération sans rapport.
    //   Mesuré : 0 occurrence des trois champs dans ce corps avant correction,
    //   contre 3 dans `withResultat()`.
    montantGainManuel: montantGainManuel,
    idTicketLie: idTicketLie,
    remboursementPmu: remboursementPmu,
    storageKey: storageKey,
  );

  /// Clé unique incluant la date du jour → évite les collisions entre journées
  /// Format identique à buildCourseKey() : R3C5_23042026  (ddmmyyyy)
  ///
  /// ★ BLOC 3 / LOT 2 — MANDAT CORRECTIF (§3) : LE JOUR VIENT DU PROGRAMME.
  ///
  /// Quand [jourProgramme] est connu (`JJMMAAAA` validé), c'est LUI qui porte
  /// l'identité — une course du programme du 27/12 partant le 28/12 à 00h15
  /// reste `R1C3_27122026`, comme le programme, l'arrivée officielle et le
  /// pronostic IA. L'INSTANT réel du départ reste `heureDepart`, inchangé.
  ///
  /// `jourProgramme == null` (ticket historique, ou jour non établi) ⇒ calcul
  /// HISTORIQUE sur `heureDepart`, au caractère près : aucune clé existante ne
  /// change et aucune donnée n'est réécrite.
  String get key {
    final jp = jjmmaaaaDepuisDateStr(jourProgramme);
    if (jp != null) return 'R${numReunion}C${numCourse}_$jp';
    final d = heureDepart;
    final dateStr = '${d.day.toString().padLeft(2,'0')}${d.month.toString().padLeft(2,'0')}${d.year}';
    return 'R${numReunion}C${numCourse}_$dateStr';
  }

  /// Le jour du PROGRAMME est-il établi pour ce ticket ?
  ///
  /// `true` seulement si [jourProgramme] porte une date calendaire valide.
  /// `false` = identité dérivée de l'instant de départ (comportement
  /// historique) : un consommateur qui a besoin de l'identité officielle doit
  /// le savoir plutôt que de croire que le jour du programme est connu.
  bool get jourProgrammeConnu => jjmmaaaaDepuisDateStr(jourProgramme) != null;

  String get statutLabel {
    final diff = heureDepart.difference(DateTime.now());
    if (diff.inMinutes > 60) return 'À venir dans ${diff.inHours}h${diff.inMinutes % 60}min';
    if (diff.inMinutes > 0)  return 'Dans ${diff.inMinutes} min';
    // ★ Fix seuil : "En cours" jusqu'à -45 min (courses jusqu'à 40 min de durée)
    // Ancienne valeur -20 trop courte → pari restait affiché "Terminé" avant résultat
    if (diff.inMinutes > -20) return '🔴 En cours';
    return '✅ Terminée';
  }

  Color get statutColor {
    final diff = heureDepart.difference(DateTime.now());
    if (diff.inMinutes > 60) return const Color(0xFF64B5F6);
    if (diff.inMinutes > 15) return const Color(0xFFFFB74D);
    if (diff.inMinutes > 0)  return const Color(0xFFFF9800);
    if (diff.inMinutes > -20) return const Color(0xFFEF5350);
    return const Color(0xFF4CAF7D);
  }

  Map<String, dynamic> toJson() => {
    'numReunion': numReunion,
    'numCourse': numCourse,
    'nomCourse': nomCourse,
    'hippodrome': hippodrome,
    'heureDepart': heureDepart.toIso8601String(),
    // ★ BLOC 3 / LOT 2 — MANDAT CORRECTIF (§3) : le JOUR DU PROGRAMME.
    //   ÉCRITURE CONDITIONNELLE, ET C'EST VOLONTAIRE : un ticket historique
    //   (ou une course dont le jour du programme n'est pas établi) ne doit
    //   PAS gagner de clé — le verrou de forme `expect(json.length, 28)` est
    //   respecté, et la forme des sauvegardes historiques reste identique.
    ...?jourProgramme == null
        ? null
        : <String, dynamic>{'jourProgramme': jourProgramme},
    'nomCheval': nomCheval,
    'numeroCheval': numeroCheval,
    'miseEngagee': miseEngagee,
    // ★ LOT B2-C : ventilation Gagnant / Placé (null pour les autres paris)
    'miseGagnant': miseGagnant,
    'misePlace': misePlace,
    // ★ SOUS-LOT B : cotes par composante (null pour les paris historiques)
    'coteGagnant': coteGagnant,
    'cotePlace': cotePlace,
    'addedAt': addedAt.toIso8601String(),
    'typePari': typePari,
    'numerosJoues': numerosJoues,
    'iaMemKey': iaMemKey,
    'scoreIA': scoreIA,
    'cote': cote,
    // ★ Résultat persisté
    'isGagne': isGagne,
    'arriveeFinale': arriveeFinale,
    'messageResultat': messageResultat,
    // ★ Dividende PMU réel post-course
    'dividendePmuReel': dividendePmuReel,
    'combinaisonPmu': combinaisonPmu,
    // ★ Clé de stockage unique — persiste le timestamp entre redémarrages
    'storageKey': storageKey,
    // ★ ÉTAPE 4-F — capture du pari réellement joué.
    //   Toujours écrites, y compris à `null`, comme les clés B2-C ci-dessus.
    'codePmuOfficiel': codePmuOfficiel,
    'varianteChoisie': varianteChoisie,
    'numerosDansOrdre': numerosDansOrdre,
    'formulePari': formulePari,
    // ★ LOT B-2 — arrivée structurée, ÉCRITURE CONDITIONNELLE.
    //
    //   Même raisonnement que pour B-1 : un ticket historique relu puis
    //   réécrit doit conserver EXACTEMENT 28 clés. Ces deux clés ne sont donc
    //   écrites que si l'une des deux au moins est connue. Un ticket sans
    //   arrivée structurée ne grossit pas.
    //
    //   `arriveeDefinitive` peut être connue seule (arrivée définitive mais
    //   groupes non récupérés) : les deux clés sont alors écrites ensemble,
    //   la seconde valant `null`, pour que la forme soit stable et lisible.
    ...?(arriveeGroupes == null && arriveeDefinitive == null)
        ? null
        : <String, dynamic>{
            'arriveeGroupes': arriveeGroupes
                ?.map((g) => List<int>.from(g))
                .toList(growable: false),
            'arriveeDefinitive': arriveeDefinitive,
          },
    // ★ LOT B-1 — gains PMU structurés.
    //
    //   ⚠️ ÉCRITURE CONDITIONNELLE, ET C'EST VOLONTAIRE.
    //   Les quatre clés 4-F ci-dessus sont inconditionnelles : un ticket
    //   historique relu puis réécrit conserve donc 28 clés exactement.
    //   Écrire ici sept clés inconditionnelles ferait passer ce même ticket à
    //   35 clés, romprait le verrou mesuré `expect(json.length, 28)` et
    //   modifierait la FORME des sauvegardes historiques.
    ...?etatGain == null
        ? null
        : <String, dynamic>{
            'etatGain': etatGain!.toJson(),
            'rapportsAttribues':
                rapportsAttribues?.map((a) => a.toJson()).toList(),
            'etatTirelire': etatTirelire?.toJson(),
            'dividendeGagnant': dividendeGagnant,
            'dividendePlace': dividendePlace,
            'miseBaseCentimesUtilisee': miseBaseCentimesUtilisee,
            'motifNonDetermination': motifNonDetermination?.toJson(),
          },
    // ★ B1-T12 / étape 1 — gain manuel et liaison certaine.
    //
    //   ⚠️ ÉCRITURE CONDITIONNELLE, MÊME RAISONNEMENT QUE B-1 ET B-2.
    //   Le verrou mesuré `expect(json.length, 28)` protège la FORME des
    //   sauvegardes historiques. Un ticket sans gain manuel et sans liaison
    //   ne doit pas grossir : les deux clés ne sont écrites que si l'une des
    //   deux au moins est renseignée.
    //
    //   `montantGainManuel` à `0.0` DOIT être écrit (déclaration explicite,
    //   distincte de l'absence) : le test est `!= null`, pas un test de
    //   véracité, qui aurait perdu le 0 €.
    ...?(montantGainManuel == null && idTicketLie == null)
        ? null
        : <String, dynamic>{
            'montantGainManuel': montantGainManuel,
            'idTicketLie': idTicketLie,
          },
    // ★ CHANTIER 1/3 — LE REMBOURSEMENT, CLÉ FACULTATIVE.
    //
    //   Écrite DÈS QUE la valeur est non nulle, `0.0` COMPRIS (convention
    //   validée, opération 4). Un ticket historique relu puis réécrit garde
    //   donc 28 clés exactement (verrou mesuré), et l'ABSENCE de la clé se
    //   relit en `null` — jamais en `0 €` officiel. Un remboursement
    //   officiellement établi à `0 €` est une information : il s'écrit.
    ...?(remboursementPmu == null)
        ? null
        : <String, dynamic>{'remboursementPmu': remboursementPmu},
  };

  factory TrackedCourse.fromJson(Map<String, dynamic> j) => TrackedCourse(
    numReunion:   j['numReunion']   as int,
    numCourse:    j['numCourse']    as int,
    nomCourse:    j['nomCourse']    as String,
    hippodrome:   j['hippodrome']   as String,
    heureDepart:  DateTime.parse(j['heureDepart'] as String),
    // ★ BLOC 3 / LOT 2 — MANDAT CORRECTIF (§3) : lecture TOLÉRANTE du jour du
    //   programme. Clé absente (ticket historique) ⇒ `null` ⇒ identité dérivée
    //   de `heureDepart`, exactement comme avant. Aucune date n'est inventée.
    jourProgramme: j['jourProgramme'] as String?,
    storageKey:   j['storageKey']   as String?,
    nomCheval:    j['nomCheval']    as String?,
    numeroCheval: j['numeroCheval'] as int?,
    miseEngagee:  (j['miseEngagee'] as num?)?.toDouble(),
    // ★ LOT B2-C : clés absentes des données antérieures → null (rétrocompatible)
    miseGagnant:  (j['miseGagnant'] as num?)?.toDouble(),
    misePlace:    (j['misePlace'] as num?)?.toDouble(),
    // ★ SOUS-LOT B : rétrocompatible — absentes des données antérieures ⇒ null
    coteGagnant:  (j['coteGagnant'] as num?)?.toDouble(),
    cotePlace:    (j['cotePlace'] as num?)?.toDouble(),
    addedAt:      j['addedAt'] != null ? DateTime.parse(j['addedAt'] as String) : null,
    // Rétrocompatibles : valeurs par défaut si absent (anciens paris sauvegardés)
    typePari:     j['typePari']     as String? ?? 'Simple Gagnant',
    numerosJoues: (j['numerosJoues'] as List<dynamic>? ?? [])
                      .map((e) => (e as num).toInt()).toList(),
    iaMemKey:     j['iaMemKey']     as String?,
    scoreIA:      (j['scoreIA'] as num?)?.toDouble() ?? 0.0,
    cote:         (j['cote'] as num?)?.toDouble() ?? 0.0,
    // ★ Résultat persisté (rétrocompatible)
    isGagne:         j['isGagne'] as bool?,
    arriveeFinale:   (j['arriveeFinale'] as List<dynamic>? ?? [])
                         .map((e) => (e as num).toInt()).toList(),
    messageResultat: j['messageResultat'] as String?,
    // ★ Dividende PMU réel (rétrocompatible)
    dividendePmuReel: (j['dividendePmuReel'] as num?)?.toDouble(),
    combinaisonPmu:   j['combinaisonPmu'] as String?,
    // ★ ÉTAPE 4-F — lecture TOLÉRANTE : clé absente ⇒ `null`.
    //   Aucune variante, aucun ordre et aucune formule ne sont inventés.
    //   `numerosDansOrdre` reste `null` (et non `[]`) si la clé manque :
    //   « non capturé » ≠ « aucun cheval dans l'ordre ».
    codePmuOfficiel:  j['codePmuOfficiel'] as String?,
    varianteChoisie:  j['varianteChoisie'] as String?,
    numerosDansOrdre: (j['numerosDansOrdre'] as List<dynamic>?)
                          ?.map((e) => (e as num).toInt()).toList(),
    formulePari:      j['formulePari'] as String?,
    // ★ LOT B-2 — lecture STRICTE de l'arrivée structurée.
    //
    //   `null` si les groupes sont absents, mal formés, ou vides : on ne
    //   reconstruit JAMAIS des groupes à partir de `arriveeFinale`. Mieux vaut
    //   « groupes inconnus » qu'une structure inventée qui ferait croire à des
    //   ex æquo là où il n'y en a pas — ou l'inverse.
    arriveeGroupes: _lireArriveeGroupes(j['arriveeGroupes']),
    //   Lecture TOLÉRANTE : `as bool?` LÈVE une exception si la valeur est
    //   d'un autre type (mesuré : `type 'String' is not a subtype of type
    //   'bool?' in type cast`). Une sauvegarde corrompue ferait alors échouer
    //   la restauration du ticket ENTIER. On rend `null` — « inconnu » — et
    //   `null` n'est jamais interprété comme « définitif ».
    arriveeDefinitive:
        j['arriveeDefinitive'] is bool ? j['arriveeDefinitive'] as bool : null,
    // ★ LOT B-1 — lecture TOLÉRANTE des gains structurés.
    //   Clé absente ⇒ `null` ⇒ chemin legacy inchangé. Aucun état déduit,
    //   aucun rapport reconstruit, aucun montant complété.
    etatGain: EtatGain.fromJson(j['etatGain']),
    rapportsAttribues: _lireRapportsAttribuesJ(j['rapportsAttribues']),
    etatTirelire: EtatTirelire.fromJson(j['etatTirelire']),
    dividendeGagnant: (j['dividendeGagnant'] as num?)?.toDouble(),
    dividendePlace: (j['dividendePlace'] as num?)?.toDouble(),
    miseBaseCentimesUtilisee: (j['miseBaseCentimesUtilisee'] as num?)?.toInt(),
    motifNonDetermination:
        MotifNonDetermination.fromJson(j['motifNonDetermination']),
    // ★ B1-T12 / étape 1 — lecture TOLÉRANTE : clé absente ⇒ `null`.
    //   Un ticket historique reste « aucun gain manuel » et « non lié »,
    //   ce qui est la vérité. Aucun gain n'est recalculé au chargement et
    //   aucun rapprochement n'est tenté (interdictions du mandat).
    montantGainManuel: (j['montantGainManuel'] as num?)?.toDouble(),
    idTicketLie: j['idTicketLie'] as String?,
    // ★ CHANTIER 1/3 — lecture TOLÉRANTE : clé absente ⇒ `null` ⇒ « aucun
    //   remboursement établi ». Ce `null` n'est JAMAIS converti en `0.0` :
    //   l'absence d'information n'est pas un remboursement officiel nul.
    remboursementPmu: (j['remboursementPmu'] as num?)?.toDouble(),
  );

  /// Relecture tolérante d'une liste de rapports attribués.
  ///
  /// Rend `null` — et non une liste vide — quand la clé est absente ou n'est
  /// pas une liste : « non résolu » et « résolu sans rapport » ne sont pas le
  /// même état. Un élément illisible est IGNORÉ, jamais fabriqué ; s'il n'en
  /// reste aucun, on rend `null` pour ne pas affirmer une résolution.
  static List<RapportAttribue>? _lireRapportsAttribuesJ(dynamic valeur) {
    if (valeur is! List) return null;
    final out = <RapportAttribue>[];
    for (final item in valeur) {
      if (item is! Map) continue;
      try {
        out.add(RapportAttribue.fromJson(Map<String, dynamic>.from(item)));
      } on FormatException {
        continue; // élément illisible : ignoré, jamais deviné
      }
    }
    return out.isEmpty ? null : out;
  }

  /// ★ LOT B-2 — lit `arriveeGroupes` de façon STRICTE.
  ///
  /// Rend `null` — et n'invente RIEN — si :
  ///   • la valeur n'est pas une liste, ou est vide ;
  ///   • un « rang » n'est pas une liste non vide ;
  ///   • un numéro n'est pas un entier > 0.
  ///
  /// Un seul élément invalide fait refuser l'ENSEMBLE : mieux vaut « groupes
  /// inconnus » qu'une arrivée partielle présentée comme complète. En
  /// particulier, cette fonction ne consulte JAMAIS `arriveeFinale` : aucun
  /// regroupement n'est reconstruit par déduction.
  static List<List<int>>? _lireArriveeGroupes(dynamic valeur) {
    if (valeur is! List || valeur.isEmpty) return null;
    final out = <List<int>>[];
    for (final g in valeur) {
      if (g is! List || g.isEmpty) return null;
      final groupe = <int>[];
      for (final n in g) {
        if (n is int && n > 0) {
          groupe.add(n);
        } else if (n is num && n > 0 && n == n.toInt()) {
          groupe.add(n.toInt());
        } else {
          return null;
        }
      }
      out.add(List<int>.unmodifiable(groupe));
    }
    return List<List<int>>.unmodifiable(out);
  }
}

/// Refus silencieux d'une écriture de `SharedPreferences` (`false` sans
/// exception). Voir [AlertService._save] : c'est ce type qui transforme un
/// refus muet en échec de sauvegarde réellement observable.
class _EcritureAlertesRefusee implements Exception {
  const _EcritureAlertesRefusee();
  @override
  String toString() =>
      'EcritureAlertesRefusee: le stockage a refusé une écriture (false)';
}
