// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 2/3 — RATTRAPAGE DES GAINS OFFICIELS TARDIFS (ORCHESTRATEUR)
// ═══════════════════════════════════════════════════════════════════════════
//
//  ★ CE QUE CE FICHIER FAIT — ET C'EST TOUT
//
//  Il RACCORDE les composants déjà existants, sans en réécrire aucun :
//    ① `DetecteurGainsTardifs`        → quand interroger, et comment classer ;
//    ② `BackoffTardifStore`           → temporisation persistante entre cycles ;
//    ③ `chargerResultatOfficielCourse`→ le résultat officiel d'UNE course ;
//    ④ `PmuProvider.appliquerVerdictGainPredictionSecurise`
//                                     → la SEULE écriture financière ;
//    ⑤ `deciderGainTardif`            → les règles métier A/B/C du chantier ;
//    ⑥ `MemoireGainsTardifsNotifies`  → l'unicité durable des notifications ;
//    ⑦ `AlertService`                 → la remontée visible à l'utilisateur.
//
//  ⚠️ AUCUN SECOND MOTEUR FINANCIER, AUCUN SECOND CONVERTISSEUR PMU.
//     Ce fichier ne contient AUCUNE formule monétaire, AUCUN calcul de
//     dividende, AUCUNE sélection de rapport. Il ordonne des appels.
//
//  ★ CORRECTION DU DÉFAUT DE `dcb4b49` — TROIS ÉTAPES DISSOCIÉES
//
//  DÉFAUT MESURÉ : un seul marqueur servait à la fois de preuve d'écriture et
//  de preuve de traitement. Un ticket dont l'écriture réussissait mais dont la
//  notification échouait (ou était refusée parce que les notifications étaient
//  désactivées) sortait des candidats — `ticketsARattraper()` écarte tout
//  ticket dont `etatGain != null` — et la notification attendue disparaissait
//  DÉFINITIVEMENT.
//
//  CORRECTION : les trois étapes sont désormais calculées séparément par
//  `resteAFaire(...)` (pur, testable) :
//    ① ÉCRITURE du résultat officiel — marqueur `ge1:` ;
//    ② NOTIFICATION — marqueur `gt1:`, calculée INDÉPENDAMMENT de ① ;
//    ③ DÉCISION Accepter/Refuser — vérité portée par le TICKET
//      (`decisionGainPmu`), marqueur d'audit `gd1:`.
//
//  ⚠️ CONSÉQUENCES DIRECTES, chacune exigée par la consigne :
//    • une notification encore nécessaire est REPRISE SANS RÉSEAU et SANS
//      RÉÉCRITURE du résultat officiel ([reprendreNotifications]) ;
//    • une notification refusée par la configuration n'est PAS marquée comme
//      émise : elle sera reprise à la réactivation ;
//    • une décision en attente reste accessible même si l'historique des
//      alertes est purgé, puisqu'elle se déduit du ticket.
//
//  ⚠️ L'IDENTIFICATION EST EXACTE ET NON HEURISTIQUE.
//     Un ticket n'est rattaché à une course que par le tuple
//     `(dateStr, numReunion, numCourse)` qu'il PORTE lui-même. Deux courses de
//     dates différentes portant les mêmes numéros sont DEUX courses : la date
//     fait partie de la clé de regroupement (`IdentiteCourseTardive.cle`), et
//     elle est aussi transmise à l'API, qui compose son URL avec elle.
//
//  ⚠️ LA DÉTECTION NE DÉPEND PAS DE `tracked_courses_v1`.
//     La source est `PmuProvider.predictions` — les tickets DURABLES, jamais
//     purgés. Une course dont le suivi temporaire a été purgé à 24 h reste donc
//     parfaitement rattrapable des jours plus tard.
// ═══════════════════════════════════════════════════════════════════════════


import 'package:flutter/foundation.dart';

import '../models/pmu_models.dart' show UserPrediction;
import '../providers/pmu_provider.dart';
import '../services/alert_service.dart' show AlertService;
import '../services/coordination_gains_tardifs.dart';
import '../services/detection_gains_tardifs.dart';
import '../services/gains_tardifs_notifies_store.dart';
import '../services/gains_tardifs_regles.dart';
import 'branchement_verdict_course.dart';
// ★ MANDAT 23/12 — RÉSOLUTION AVANT ÉCRITURE : le moteur B-3 officiel est
//   réutilisé ici pour CONNAÎTRE le verdict avant de décider d'écrire. Aucun
//   second moteur : c'est la MÊME fonction que celle de la voie sécurisée.
import 'resolution_gain_ticket_pmu.dart'
    show ResultatOfficielCourse, resoudreGainTicketDepuisDonnees;
// ── CHANTIER 56 / É1-B — conservation des pronostics SQLite ────────────────
//    Ces deux symboles sont les SEULS points d'entrée utilisés par ce fichier
//    pour la conservation. Aucun autre symbole de la chaîne officielle n'est
//    importé : la dépendance reste minimale et sans effet sur les gains.
import 'chaine_financiere_officielle.dart'
    show
        raccorderResultatOfficielDejaObtenu,
        persisterResultatOfficielDejaObtenu,
        RapportRaccordement,
        StatutRaccordement;
import 'resultat_officiel_repository.dart' show IdentiteCoursePmu;

/// Signature EXACTE du chargeur de résultat officiel d'une course.
///
/// ★ É1-B (§5) — Un `typedef` plutôt qu'une nouvelle classe : il décrit la
///   dépendance sans en créer une seconde implémentation. La fonction de
///   production `chargerResultatOfficielCourse` y satisfait telle quelle,
///   ce qui garantit qu'aucune conversion n'est nécessaire en production.
typedef ChargeurResultatOfficielCourse = Future<ResultatOfficielCourse?>
    Function({
  required DateTime date,
  required int numReunion,
  required int numCourse,
  String? dateStrProgramme,
});

/// Issue d'un cycle de rattrapage, ticket par ticket. FERMÉE : aucun cas
/// « autre » ne peut masquer une situation non prévue.
enum IssueRattrapage {
  /// Aucun gain officiel établi : rien n'a été écrit, rien n'a été notifié.
  rienAAppliquer,

  /// CAS A — officiel appliqué, aucun gain manuel : aucune notification.
  appliqueSilencieusement,

  /// CAS B — officiel identique au manuel : appliqué + notification unique.
  appliqueEtNotifie,

  /// CAS C — officiel différent du manuel : écrit en référence, notification,
  /// décision Accepter/Refuser requise. Le manuel reste retenu.
  divergenceNotifiee,

  /// L'écriture financière a échoué ou a été remplacée : AUCUNE notification
  /// n'est produite, et le ticket redevient éligible au cycle suivant.
  ///
  /// ⚠️ ON NE NOTIFIE JAMAIS UNE ÉCRITURE QUI N'A PAS EU LIEU. Une
  ///    notification annoncerait un gain que le disque ne porte pas.
  echecEcriture,

  /// Le même ticket avait DÉJÀ été traité (marqueurs présents) : rien n'est
  /// réécrit et aucune notification n'est reproduite.
  dejaTraite,

  /// Une notification encore nécessaire a été REPRISE sans réseau et sans
  /// réécriture du résultat officiel déjà persisté.
  notificationReprise,
}

/// Résultat lisible d'un ticket traité.
///
/// Ce type est un RAPPORT, jamais une source de vérité : la vérité financière
/// est le ticket persisté. Aucun appelant ne doit en déduire un montant.
@immutable
class ResultatRattrapageTicket {
  final String idTicket;
  final IssueRattrapage issue;
  final double? gainManuel;
  final double? gainOfficiel;

  const ResultatRattrapageTicket({
    required this.idTicket,
    required this.issue,
    this.gainManuel,
    this.gainOfficiel,
  });

  @override
  String toString() => 'ResultatRattrapageTicket($idTicket → ${issue.name}'
      '${gainManuel == null ? '' : ' | manuel=$gainManuel'}'
      '${gainOfficiel == null ? '' : ' | officiel=$gainOfficiel'})';
}

/// Cycle complet d'un lot de courses.
@immutable
class BilanRattrapage {
  final List<ResultatDetectionCourse> detections;
  final List<ResultatRattrapageTicket> tickets;

  const BilanRattrapage({
    required this.detections,
    required this.tickets,
  });

  int compter(IssueRattrapage issue) =>
      tickets.where((t) => t.issue == issue).length;

  @override
  String toString() =>
      'BilanRattrapage(detections=${detections.length}, '
      'tickets=${tickets.length})';
}

/// Le service d'orchestration.
///
/// ⚠️ IL EST LE SEUL À SAVOIR « QUAND » ET « DANS QUEL ORDRE ». Il ne sait NI
///    calculer un gain, NI décider une politique financière : ces deux savoirs
///    appartiennent respectivement au moteur B-3 et à l'enregistreur B-4.3.
class ServiceGainsTardifs {
  final PmuProvider provider;
  final DetecteurGainsTardifs detecteur;
  final MemoireGainsTardifsNotifies memoire;

  /// Horloge injectable — aucun `DateTime.now()` en dur, donc testable.
  final DateTime Function() horloge;

  /// Un cycle est-il déjà en cours ? Garantit qu'aucun cycle ne s'empile.
  bool _cycleEnCours = false;

  // Un seul cycle par isolate, même si plusieurs instances sont créées.
  final _coordination = CoordinationGainsTardifs.instance;
  final int _generationNaissance = CoordinationGainsTardifs.instance.generation;
  int cyclesRefusesParBail = 0;
  int ecrituresRefuseesObsoletes = 0;
  int ecrasementsEvites = 0;

  bool _traitementObsolete() =>
      _coordination.obsolete(_generationNaissance);

  // Comparaison de la photographie ENTIÈRE, pas uniquement du ticket traité.
  // Un autre ticket modifié ou effacé suffirait à rendre une réécriture
  // globale dangereuse. Aucun reload qui écraserait la RAM de l'utilisateur.
  Future<bool> _photographieUtilisable() async {
    if (_traitementObsolete()) {
      ecrituresRefuseesObsoletes++;
      return false;
    }
    if (!await provider.photographiePersistantePourGainsTardifs()) {
      ecrasementsEvites++;
      return false;
    }
    if (_traitementObsolete()) {
      ecrituresRefuseesObsoletes++;
      return false;
    }
    return true;
  }

  /// Nombre de cycles terminés, pour l'observabilité (jamais une preuve).
  int cyclesTermines = 0;

  /// ── CHANTIER 56 / É1-B — OBSERVABILITÉ DE LA CONSERVATION ───────────────
  ///
  /// Compteurs de diagnostic. Ils ne sont lus par AUCUNE règle métier, ne
  /// modifient AUCUN gain, et ne conditionnent AUCUNE notification : ce sont
  /// des traces, pas des décisions. Ils existent parce qu'une erreur de
  /// conservation interceptée doit rester VISIBLE (§8 : « une erreur
  /// interceptée par un try/catch ne doit pas devenir une erreur silencieusement
  /// abandonnée ») — la course reste par ailleurs candidate au cycle suivant.
  int raccordementsEchoues = 0;

  /// ── ★ TG86-c — MARQUEURS D'IDEMPOTENCE NON PERSISTÉS ─────────────────────
  ///
  /// Un marqueur dont l'écriture a été REFUSÉE par le magasin reste VU en RAM
  /// (`MemoireGainsTardifsNotifies` : superposition). Ces deux champs ne sont
  /// qu'un SIGNAL : ils ne conditionnent aucune décision et ne rouvrent aucune
  /// notification.
  int marqueursNonPersistes = 0;
  String? derniereErreurMarqueur;

  /// Pose un marqueur d'idempotence en CONSOMMANT le booleen du magasin.
  ///
  /// ⚠️ Le refus n'annule PAS l'effet métier : le marqueur reste vu en RAM,
  ///    donc aucune notification n'est réémise. Il est seulement SIGNALÉ.
  Future<bool> _marquer(String cleIdempotence) async {
    if (_traitementObsolete()) return false;
    final bool ok = await memoire.marquer(cleIdempotence, quand: horloge());
    if (!ok) {
      marqueursNonPersistes++;
      derniereErreurMarqueur =
          'marqueur « $cleIdempotence » NON écrit sur le support : '
          'l\'idempotence repose sur la RAM, le disque est en retard';
      debugPrint('[GainsTardifs] ⚠️ $derniereErreurMarqueur');
    }
    return ok;
  }

  /// Dernier rapport de raccordement obtenu, `null` si aucun n'a encore eu lieu.
  RapportRaccordement? dernierRaccordement;

  ServiceGainsTardifs({
    required this.provider,
    required this.detecteur,
    required this.memoire,
    DateTime Function()? horloge,
    ChargeurResultatOfficielCourse? chargeurResultat,
    this.confirmerPriseEnChargeNative = false,
  })  : horloge = horloge ?? DateTime.now,
        _chargeurResultat = chargeurResultat ?? chargerResultatOfficielCourse;

  /// Chargeur du résultat officiel d'UNE course.
  ///
  /// ★ CHANTIER 56 / É1-B — POINT D'INJECTION (§5 de la consigne de clôture).
  ///
  ///   POURQUOI IL EXISTE : `appliquerCourse` est le SEUL endroit où le
  ///   programme obtient un résultat officiel pour les TICKETS. Cette
  ///   dépendance était auparavant un appel direct à une fonction de haut
  ///   niveau, donc non contrôlable en test : aucune preuve d'exécution des
  ///   trois situations B1-T12 n'était possible sur le VRAI chemin.
  ///
  ///   CE QU'IL CHANGE, ET SURTOUT CE QU'IL NE CHANGE PAS :
  ///     • en production, aucune valeur n'est fournie ⇒ c'est EXACTEMENT
  ///       `chargerResultatOfficielCourse` qui est appelée, comme avant ;
  ///     • en test, une réponse PMU simulée peut être fournie ;
  ///     • le traitement des tickets, le calcul du service, la décision
  ///       B1-T12, la notification, la persistance du résultat officiel et le
  ///       raccordement SQLite restent ceux du programme : SEULE la
  ///       récupération externe est contrôlée ;
  ///     • aucune branche conditionnelle « si test » n'existe dans le code
  ///       métier : le même corps de méthode s'exécute dans les deux cas.
  final ChargeurResultatOfficielCourse _chargeurResultat;
  final bool confirmerPriseEnChargeNative;

  bool get cycleEnCours => _cycleEnCours;

  /// Construit le service en production, avec les vrais composants.
  static Future<ServiceGainsTardifs> creer(PmuProvider provider,
      {bool confirmerPriseEnChargeNative = false}) async {
    final backoff = await BackoffTardifStore.ouvrir();
    final notifies = await MemoireGainsTardifsNotifies.ouvrir();
    return ServiceGainsTardifs(
      provider: provider,
      detecteur: DetecteurGainsTardifs(store: backoff),
      memoire: notifies,
      confirmerPriseEnChargeNative: confirmerPriseEnChargeNative,
    );
  }

  // ═════════════════════════════════════════════════════════════════════════
  //  1. IDENTIFICATION — tickets durables → courses, SANS rien supposer
  // ═════════════════════════════════════════════════════════════════════════

  /// Les tickets dont l'ÉCRITURE officielle reste à faire.
  ///
  /// ⚠️ FILTRES, chacun justifié :
  ///   • `etatGain != null` ⇒ le verdict est DÉJÀ posé (définitif ou
  ///     nonDeterminé). Le retraiter rouvrirait une course réglée : c'est
  ///     exactement la boucle infinie que le chantier interdit. Un ticket
  ///     `perdu` ou `rembourse` est donc DÉFINITIVEMENT hors périmètre de
  ///     récupération réseau — SAUF si sa notification manque encore, cas
  ///     traité séparément par [reprendreNotifications], qui n'utilise PAS le
  ///     réseau.
  ///
  /// ★ CORRECTION DU DÉFAUT `dcb4b49` : ce filtre ne sert PLUS à décider de
  ///   l'opportunité d'une notification. Il ne gouverne QUE la récupération du
  ///   rapport officiel. La notification a son propre calcul.
  List<UserPrediction> ticketsARattraper() {
    final out = <UserPrediction>[];
    for (final p in provider.predictions) {
      // ★ MANDAT 23/12 — UN ANCIEN `nonDetermine` RÉCUPÉRABLE EST DE NOUVEAU
      //   CANDIDAT. Sans cette exception, un ticket dont le rapport officiel
      //   est publié APRÈS COUP ne pouvait plus jamais être repris, alors que
      //   `deciderEcritureVerdict` (B-4.3) autorise explicitement la
      //   transition `nonDetermine → définitif`.
      //
      //   ⚠️ L'EXCEPTION EST CELLE DE LA CONDITION COMMUNE ET TYPÉE, et elle
      //      ne couvre QUE `nonDetermine` : un `attribue`, `perdu` ou
      //      `rembourse` reste DÉFINITIVEMENT hors périmètre réseau. Un
      //      remboursement établi, une perte réelle à 0 €, une décision prise
      //      ou un motif inexploitable sont également exclus — aucune boucle
      //      infinie n'est rouverte.
      if (p.etatGain != null && !_repriseEligible(p)) continue;
      out.add(p);
    }
    out.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return List<UserPrediction>.unmodifiable(out);
  }

  /// ★ MANDAT 23/12 — LA CONDITION COMMUNE, APPLIQUÉE AU MODÈLE.
  ///
  /// Un seul endroit lit les champs du ticket ; la RÈGLE elle-même vit dans
  /// `gains_tardifs_regles.dart` (`repriseIndetermineEligible`), partagée avec
  /// `AlertService` et `PmuProvider`. Aucune règle n'est recopiée ici.
  bool _repriseEligible(UserPrediction p) => repriseIndetermineEligible(
        etatEstIndetermine: p.etatGainEstIndetermine,
        resultatOfficielPersiste: p.resultatOfficielPmuPersiste,
        decisionEnregistree: p.decisionGainPmu != null,
        nomMotifNonDetermination: p.motifNonDetermination?.name,
      );

  /// Les COURSES à interroger, déduites des tickets ci-dessus.
  ///
  /// Dédoublonnage par `IdentiteCourseTardive.cle`, qui INCLUT la date : deux
  /// courses de dates différentes aux mêmes numéros sont deux courses.
  ///
  /// ⚠️ C'EST LA MUTUALISATION EXIGÉE : N tickets d'une même course ne
  ///    produisent qu'UNE entrée ici, donc UNE requête dans `appliquerCourse`.
  List<IdentiteCourseTardive> coursesCandidates() {
    final vues = <String>{};
    final out = <IdentiteCourseTardive>[];
    for (final p in ticketsARattraper()) {
      final id = IdentiteCourseTardive(
        dateStr: p.dateStr,
        numReunion: p.numReunion,
        numCourse: p.numCourse,
      );
      if (id.date == null) continue; // date inexploitable : écartée, pas devinée
      if (!vues.add(id.cle)) continue;
      out.add(id);
    }
    return List<IdentiteCourseTardive>.unmodifiable(out);
  }

  /// Tickets d'UNE course — le regroupement qui mutualise les requêtes.
  List<UserPrediction> ticketsDeCourse(IdentiteCourseTardive id) =>
      List<UserPrediction>.unmodifiable(ticketsARattraper().where((p) =>
          p.dateStr == id.dateStr &&
          p.numReunion == id.numReunion &&
          p.numCourse == id.numCourse));

  // ═════════════════════════════════════════════════════════════════════════
  //  2. LE CYCLE
  // ═════════════════════════════════════════════════════════════════════════

  /// Exécute UN cycle borné : reprise des notifications, puis détection et
  /// application aux tickets.
  ///
  /// ⚠️ NON RÉENTRANT. Un second appel pendant un cycle rend immédiatement un
  ///    bilan vide, sans toucher au réseau : deux cycles concurrents
  ///    écriraient le même ticket deux fois.
  ///
  /// ★ ORDRE : les notifications REPRISES passent EN PREMIER, parce qu'elles
  ///   ne coûtent aucun réseau et qu'elles sont la correction du défaut. Un
  ///   cycle qui échouerait ensuite sur le réseau a quand même rendu le
  ///   service attendu.
  Future<BilanRattrapage> executerCycle() async {
    if (_cycleEnCours) {
      return const BilanRattrapage(
        detections: <ResultatDetectionCourse>[],
        tickets: <ResultatRattrapageTicket>[],
      );
    }
    if (!_coordination.commencer(_generationNaissance)) {
      cyclesRefusesParBail++;
      return const BilanRattrapage(detections: [], tickets: []);
    }
    _cycleEnCours = true;
    try {
      if (!await _photographieUtilisable()) {
        return const BilanRattrapage(detections: [], tickets: []);
      }
      final tickets = <ResultatRattrapageTicket>[];
      tickets.addAll(await reprendreNotifications());

      if (_traitementObsolete()) {
        return BilanRattrapage(detections: const [], tickets: tickets);
      }
      final candidates = coursesCandidates();
      final detections = await detecteur.executerCycle(candidates);

      for (final d in detections) {
        if (_traitementObsolete()) break;
        // Le détecteur est le SEUL juge de l'exploitabilité : une arrivée
        // provisoire, des rapports absents ou une panne réseau ne produisent
        // donc AUCUNE écriture et AUCUNE notification. On n'invente rien.
        if (!d.classification.permetEcriture) continue;
        tickets.addAll(await appliquerCourse(d.identite));
      }

      cyclesTermines++;
      return BilanRattrapage(
        detections: detections,
        tickets: List<ResultatRattrapageTicket>.unmodifiable(tickets),
      );
    } finally {
      _coordination.terminer();
      _cycleEnCours = false;
    }
  }

  /// REPRISE DES NOTIFICATIONS ENCORE NÉCESSAIRES — SANS RÉSEAU, SANS
  /// RÉÉCRITURE.
  ///
  /// ★ C'EST LA CORRECTION DU DÉFAUT. Sont concernés les tickets dont le
  ///   résultat officiel est DÉJÀ persisté (`etatGain != null`) mais dont la
  ///   notification manque : échec d'émission, notifications désactivées au
  ///   moment du traitement, ou interruption entre l'écriture et la
  ///   notification.
  ///
  /// ⚠️ AUCUN APPEL RÉSEAU : le montant officiel est lu sur le ticket. C'est
  ///    ce qui rend la reprise possible même quand le rapport n'est plus
  ///    récupérable, et ce qui évite de « réécrire inutilement le résultat
  ///    financier officiel à chaque tentative » (exigence littérale).
  ///
  /// ⚠️ UN TICKET DÉJÀ NOTIFIÉ N'EST PAS RENOTIFIÉ : le marqueur `gt1:` est
  ///    consulté AVANT toute émission.
  Future<List<ResultatRattrapageTicket>> reprendreNotifications() async {
    final out = <ResultatRattrapageTicket>[];
    for (final ancien in provider.predictions) {
      // La relecture peut attendre une écriture manuelle. Décider ensuite
      // sur le ticket FRAIS, jamais sur la photo antérieure à cette attente.
      if (ancien.etatGain == null) continue;
      if (!await _photographieUtilisable()) break;
      final frais = provider.predictions.where((p) => p.id == ancien.id);
      if (frais.length != 1) continue;
      final p = frais.single;
      // L'écriture doit être faite : sinon c'est le cycle normal qui s'en
      // charge, avec le réseau.
      if (p.etatGain == null) continue;

      final decision = deciderGainTardif(
        gainManuel: p.montantGainManuel,
        gainOfficiel: p.montantOfficielPmu,
      );
      final etapes = resteAFaire(
        resultatOfficielPersiste: _resultatOfficielPersiste(p),
        ecritureDejaConfirmee: memoire.dejaMarque(cleIdempotenceEcriture(p.id)),
        notificationDejaEmise:
            memoire.dejaMarque(cleIdempotenceNotification(p.id)),
        decisionEnregistree: p.decisionGainPmu != null,
        decisionRequiseParLaRegle: decision.notificationRequise,
      );
      if (!etapes.notification) continue;

      final emise = await _notifier(p, decision);
      if (emise) {
        // ★ TG86-c : le booleen est CONSOMME (avant : jete).
        await _marquer(cleIdempotenceNotification(p.id));
      }
      out.add(ResultatRattrapageTicket(
        idTicket: p.id,
        issue: emise
            ? IssueRattrapage.notificationReprise
            : IssueRattrapage.echecEcriture,
        gainManuel: p.montantGainManuel,
        gainOfficiel: p.montantOfficielPmu,
      ));
    }
    return List<ResultatRattrapageTicket>.unmodifiable(out);
  }

  /// Applique le résultat officiel à TOUS les tickets d'UNE course.
  ///
  /// UNE requête, N tickets : c'est la mutualisation exigée. Chaque ticket est
  /// ensuite résolu SÉPARÉMENT par le moteur, avec ses propres numéros, ordre,
  /// variante et mise — aucun `firstWhere`, aucune propagation d'un montant
  /// d'un pari vers un autre.
  ///
  /// ★ CHANTIER 56 — É1-B : RACCORDEMENT DU RÉSULTAT AUX PRONOSTICS SQLITE.
  ///   Le résultat reçu ici est un fait officiel déjà payé en réseau. Il était
  ///   jusqu'ici utilisé pour les SEULS tickets, jamais rendu visible au dépôt
  ///   de résultats : les pronostics conservés de cette course ne pouvaient donc
  ///   jamais recevoir leur `resultat_officiel`, et restaient exposés à une
  ///   future purge. Les deux appels ci-dessous comblent ce trou.
  ///
  ///   ⚠️ PÉRIMÈTRE STRICTEMENT BORNÉ — chaque appel est enveloppé dans son
  ///      propre `try/catch`, et AUCUNE exception n'en sort :
  ///        • le résultat financier des tickets est calculé APRÈS, sur le même
  ///          `resultat` local, inchangé ;
  ///        • un échec de persistance ou de raccordement ne retire ni n'ajoute
  ///          aucun ticket à `out` ;
  ///        • aucune notification, aucun apprentissage, aucune décision
  ///          Accepter/Refuser n'est déclenché par ces deux appels.
  ///      Une erreur est CONSIGNÉE et retentée au cycle suivant (le détecteur
  ///      re-sélectionne la course tant que ses tickets ne sont pas traités) —
  ///      elle n'est jamais silencieusement abandonnée (§8 de la consigne).
  Future<List<ResultatRattrapageTicket>> appliquerCourse(
      IdentiteCourseTardive id) async {
    final date = id.date;
    if (date == null) return const <ResultatRattrapageTicket>[];

    final tickets = ticketsDeCourse(id);
    if (tickets.isEmpty) return const <ResultatRattrapageTicket>[];

    // ★ BLOC 3 / LOT 2 — MANDAT CORRECTIF A05/A29/A47 (PC-02 / NA-02).
    //   L'IDENTITÉ EST LE JOUR DU PROGRAMME : `id.dateStr` est la date portée
    //   par les tickets persistés (`DDMMYYYY`). Elle est PROPAGÉE telle
    //   quelle. `date` (l'instant dérivé de `id.dateStr`) reste l'instant de
    //   référence et n'est jamais converti en date d'acquisition par le
    //   chargeur : celui-ci exige `dateStrProgramme`.
    final resultat = await _chargeurResultat(
      date: date,
      numReunion: id.numReunion,
      numCourse: id.numCourse,
      dateStrProgramme: id.dateStr,
    );
    // Aucun résultat officiel : on ne fabrique ni perte ni remboursement.
    // Les tickets restent éligibles au cycle suivant (backoff du détecteur).
    if (resultat == null || !await _photographieUtilisable()) {
      return const <ResultatRattrapageTicket>[];
    }

    // ── CHANTIER 56 / É1-B — conservation du pronostic, AVANT le financier ─
    //    L'ordre est délibéré : si le financier échoue, la conservation a déjà
    //    eu lieu. L'inverse n'est pas vrai et n'est pas souhaité.
    await _conserverPronosticDeCourse(
      date: date,
      numReunion: id.numReunion,
      numCourse: id.numCourse,
      resultat: resultat,
    );

    final out = <ResultatRattrapageTicket>[];
    for (final t in tickets) {
      out.add(await appliquerTicket(t, resultat));
    }
    return List<ResultatRattrapageTicket>.unmodifiable(out);
  }

  /// Rend le résultat officiel visible du dépôt, puis le raccorde aux
  /// pronostics SQLite de la course.
  ///
  /// ★ INDÉPENDANCE ABSOLUE — cette méthode ne rend JAMAIS d'exception et ne
  ///   rend aucune valeur : son résultat ne peut donc influencer aucun calcul
  ///   financier. Tout échec est capturé ici, compté, et rejoué au cycle
  ///   suivant puisque la course reste candidate.
  ///
  /// ★ AUCUNE SECONDE REQUÊTE RÉSEAU — le [resultat] est celui que
  ///   `appliquerCourse` vient d'obtenir. Aucune fonction de ce chemin ne
  ///   rappelle `chargerResultatOfficielCourse`, ni `obtenirResultatOfficiel`.
  ///
  /// ★ AUCUNE RÉCURSION (§4) — l'écriture du résultat passe par
  ///   `persisterResultatOfficielDejaObtenu`, qui appelle `enregistrer` du
  ///   dépôt ; le raccordement passe par
  ///   `raccorderResultatOfficielDejaObtenu`, qui ne lit QUE les pronostics et
  ///   n'obtient jamais de résultat. Les deux chemins sont disjoints et aucun
  ///   ne peut rappeler celui qui l'a invoqué.
  Future<void> _conserverPronosticDeCourse({
    required DateTime date,
    required int numReunion,
    required int numCourse,
    required ResultatOfficielCourse resultat,
  }) async {
    final identite = IdentiteCoursePmu.construire(
      date: date,
      numReunion: numReunion,
      numCourse: numCourse,
    );
    if (identite == null) {
      // Date ou numéros inexploitables : rien n'est tenté, rien n'est inventé.
      raccordementsEchoues++;
      return;
    }

    // ① PERSISTANCE — rend le fait visible des lecteurs du dépôt.
    try {
      await persisterResultatOfficielDejaObtenu(
        identite: identite,
        resultat: resultat,
      );
    } catch (e) {
      raccordementsEchoues++;
      if (kDebugMode) {
        debugPrint('[GainsTardifs] persistance résultat '
            '${identite.courseKey}: $e — la chaîne financière continue');
      }
    }

    // ② RACCORDEMENT — marque les pronostics de CETTE course.
    //    `raccorderResultatOfficielCourse` n'est PAS appelée : elle récupérerait
    //    le résultat une seconde fois.
    try {
      final rapport = await raccorderResultatOfficielDejaObtenu(
        identite: identite,
        resultat: resultat,
      );
      dernierRaccordement = rapport;
      if (rapport.statut == StatutRaccordement.erreur) {
        raccordementsEchoues++;
      }
    } catch (e) {
      raccordementsEchoues++;
      if (kDebugMode) {
        debugPrint('[GainsTardifs] raccordement '
            '${identite.courseKey}: $e — la chaîne financière continue');
      }
    }
  }

  /// Applique à UN ticket le résultat officiel de SA course.
  ///
  /// ORDRE IMPÉRATIF — aucun pas n'est optionnel :
  ///   ① ÉTAPES CALCULÉES : `resteAFaire` dit séparément ce qui manque.
  ///   ② ÉCRITURE SÉCURISÉE, uniquement si elle est nécessaire : le chemin
  ///      validé au chantier 1/3, avec `enregistrerMontantOfficiel: true`.
  ///      Aucun autre chemin d'écriture.
  ///   ③ CONFIRMATION RÉELLE : l'issue doit être `confirme`. Un échec, un
  ///      remplacement, ou un `echecNonReconcilie` interrompt TOUT : pas de
  ///      notification, pas de marqueur `ge1:`, donc nouvelle tentative.
  ///   ④ RÈGLE MÉTIER A/B/C sur les montants RÉELLEMENT persistés après
  ///      écriture — relus depuis le ticket, jamais recalculés.
  ///   ⑤ NOTIFICATION UNIQUE, puis marqueur `gt1:` SEME si elle a été émise.
  ///      ⚠️ Le marqueur n'est posé qu'APRÈS une émission réellement
  ///         confirmée : une notification refusée n'est jamais « émise ».
  Future<ResultatRattrapageTicket> appliquerTicket(
    UserPrediction ticket,
    ResultatOfficielCourse resultat,
  ) async {
    // ① ── ÉTAPES ──────────────────────────────────────────────────────────
    //
    // ★ MANDAT 23/12 — ANCIEN `nonDetermine` RÉCUPÉRABLE.
    //   Le marqueur `ge1:` posé lors de la PREMIÈRE écriture (celle du verdict
    //   indéterminé) bloquait la seconde : `resteAFaire` calculait
    //   `ecriture = !resultatOfficielPersiste && !ecritureDejaConfirmee`, donc
    //   l'écriture était déclarée inutile et le ticket tombait en `dejaTraite`
    //   POUR TOUJOURS — alors que le rapport officiel est publié depuis.
    //
    //   ⚠️ LA RÈGLE GÉNÉRALE DE `resteAFaire` N'EST PAS MODIFIÉE : elle
    //      continue de dire qu'un `ge1:` présent ferme l'écriture pour TOUS
    //      les autres tickets. Ici, et ici seulement, l'effet bloquant de CE
    //      SEUL marqueur est ignoré pour un ancien `nonDetermine` récupérable.
    //      Les autres marqueurs (`gt1:` notification, `gd1:` décision), les
    //      remboursements établis, les pertes réelles à 0 € et les décisions
    //      prises ne sont PAS touchés.
    final bool repriseIndetermine = _repriseEligible(ticket);
    final avant = deciderGainTardif(
      gainManuel: ticket.montantGainManuel,
      gainOfficiel: ticket.montantOfficielPmu,
    );
    final etapesAvant = resteAFaire(
      resultatOfficielPersiste: _resultatOfficielPersiste(ticket),
      ecritureDejaConfirmee:
          memoire.dejaMarque(cleIdempotenceEcriture(ticket.id)) &&
              !repriseIndetermine,
      notificationDejaEmise:
          memoire.dejaMarque(cleIdempotenceNotification(ticket.id)),
      decisionEnregistree: ticket.decisionGainPmu != null,
      decisionRequiseParLaRegle: avant.notificationRequise,
    );
    if (!etapesAvant.ecriture && !etapesAvant.notification) {
      return ResultatRattrapageTicket(
        idTicket: ticket.id,
        issue: IssueRattrapage.dejaTraite,
        gainManuel: ticket.montantGainManuel,
        gainOfficiel: ticket.montantOfficielPmu,
      );
    }

    // ② ── ÉCRITURE, SEULEMENT SI NÉCESSAIRE ──────────────────────────────
    if (etapesAvant.ecriture) {
      if (!await _photographieUtilisable()) {
        return ResultatRattrapageTicket(
          idTicket: ticket.id,
          issue: IssueRattrapage.echecEcriture,
          gainManuel: ticket.montantGainManuel,
          gainOfficiel: ticket.montantOfficielPmu,
        );
      }
      // ★ MANDAT 23/12 — RÉSOLUTION AVANT ÉCRITURE, SUR L'ÉTAT FRAIS.
      //   Un verdict `nonDetermine` est une réponse VALIDE du moteur, mais il
      //   ne justifie AUCUNE écriture de règlement. L'écrire graverait le
      //   ticket (`etatGain != null` l'écarte ensuite du rattrapage) et la
      //   reprise deviendrait impossible quand le rapport sortira.
      //
      //   ⚠️ « EN ATTENTE » N'EST PAS « ÉCHEC DE STOCKAGE ». On rend ici
      //      `rienAAppliquer` — aucun montant officiel, aucun marqueur — et
      //      NON `echecEcriture`, qui est réservé au refus réel de persistance.
      //      Le ticket reste candidat au cycle suivant, sous le backoff du
      //      détecteur.
      final fraisAvant = provider.predictions.firstWhere(
        (p) => p.id == ticket.id,
        orElse: () => ticket,
      );
      final construitAvant = construireTicketPrediction(fraisAvant);
      if (construitAvant.estExploitable) {
        final verdictAvant = resoudreGainTicketDepuisDonnees(
          ticket: construitAvant.ticket!,
          resultat: resultat,
        );
        if (verdictAvant.estNonDetermine) {
          return ResultatRattrapageTicket(
            idTicket: ticket.id,
            issue: IssueRattrapage.rienAAppliquer,
            gainManuel: ticket.montantGainManuel,
            gainOfficiel: ticket.montantOfficielPmu,
          );
        }
      }

      final issue = await provider.appliquerVerdictGainPredictionSecurise(
        ticket.id,
        resultat,
        enregistrerMontantOfficiel: true,
        intent: IntentEcritureVerdict.actualisationOfficielle,
      );
      if (issue != IssueEcritureGain.confirme || _traitementObsolete()) {
        return ResultatRattrapageTicket(
          idTicket: ticket.id,
          issue: IssueRattrapage.echecEcriture,
          gainManuel: ticket.montantGainManuel,
          gainOfficiel: ticket.montantOfficielPmu,
        );
      }
      // Marqueur d'ÉCRITURE posé dès la confirmation : il dit « le résultat
      // officiel est sur le ticket », PAS « gain trouvé » ni « notifié ».
      // ★ TG86-c : le booleen est CONSOMME (avant : jete).
      await _marquer(cleIdempotenceEcriture(ticket.id));
    }

    // ③ ── LECTURE DES MONTANTS RÉELLEMENT PERSISTÉS ──────────────────────
    if (!await _photographieUtilisable()) {
      return ResultatRattrapageTicket(
        idTicket: ticket.id,
        issue: IssueRattrapage.echecEcriture,
        gainManuel: ticket.montantGainManuel,
        gainOfficiel: ticket.montantOfficielPmu,
      );
    }
    final apres = provider.predictions.firstWhere(
      (p) => p.id == ticket.id,
      orElse: () => ticket,
    );
    final gainManuel = apres.montantGainManuel;
    final gainOfficiel = apres.montantOfficielPmu;
    final decision = deciderGainTardif(
      gainManuel: gainManuel,
      gainOfficiel: gainOfficiel,
    );

    // ④ ── NOTIFICATION, CALCULÉE INDÉPENDAMMENT DE L'ÉCRITURE ────────────
    if (!decision.notificationRequise) {
      // CAS A ou AUCUN : aucune notification de gain tardif, par exigence.
      return ResultatRattrapageTicket(
        idTicket: ticket.id,
        issue: decision.cas == CasGainTardif.sansGainManuel
            ? IssueRattrapage.appliqueSilencieusement
            : IssueRattrapage.rienAAppliquer,
        gainManuel: gainManuel,
        gainOfficiel: gainOfficiel,
      );
    }

    if (memoire.dejaMarque(cleIdempotenceNotification(ticket.id))) {
      // Une notification a déjà été émise pour ce ticket (marqueur séparé).
      return ResultatRattrapageTicket(
        idTicket: ticket.id,
        issue: IssueRattrapage.dejaTraite,
        gainManuel: gainManuel,
        gainOfficiel: gainOfficiel,
      );
    }

    final notifie = await _notifier(apres, decision);
    if (notifie && !_traitementObsolete()) {
      // ★ TG86-c : le booleen est CONSOMME (avant : jete).
      await _marquer(cleIdempotenceNotification(ticket.id));
    }

    return ResultatRattrapageTicket(
      idTicket: ticket.id,
      issue: decision.cas == CasGainTardif.identique
          ? IssueRattrapage.appliqueEtNotifie
          : IssueRattrapage.divergenceNotifiee,
      gainManuel: gainManuel,
      gainOfficiel: gainOfficiel,
    );
  }

  /// Le ticket porte-t-il un résultat officiel DÉJÀ persisté ?
  ///
  /// ⚠️ DEUX FORMES, toutes deux légitimes :
  ///    • un gain officiel (`montantOfficielPmu`, y compris `0.0` = perte) ;
  ///    • un remboursement officiel (`remboursementPmu`), qui n'est PAS un
  ///      gain mais qui prouve que le résultat a été écrit. Sans cette
  ///      seconde forme, un remboursement pur serait considéré comme « rien
  ///      d'écrit » et provoquerait une récupération réseau à chaque cycle —
  ///      exactement la boucle interdite.
  bool _resultatOfficielPersiste(UserPrediction p) =>
      p.montantOfficielPmu != null || p.remboursementPmu != null;

  /// Mémorise qu'une décision a été CONFIRMÉE, pour l'audit.
  ///
  /// ⚠️ N'EST JAMAIS UNE CONDITION DE CORRECTION : la vérité financière est
  ///    `decisionGainPmu` sur le ticket. Ce marqueur ne fait que tracer.
  Future<bool> memoriserDecision(String idTicket) =>
      _marquer(cleIdempotenceDecision(idTicket));

  /// Émet LA notification unique de remontée tardive.
  ///
  /// Rend `true` seulement si l'alerte a été réellement enregistrée ET
  /// persistée par `AlertService`. Le contenu est calculé pour être LISIBLE et
  /// VÉRIDIQUE : les deux montants sont affichés au CAS C, l'égalité est dite
  /// au CAS B, et un remboursement est nommé séparément — il n'est JAMAIS
  /// additionné au gain.
  Future<bool> _notifier(
      UserPrediction ticket, DecisionGainTardif decision) async {
    final manuel = decision.gainManuel;
    final officiel = decision.gainOfficiel;
    final remboursement = ticket.remboursementPmu;

    final String message;
    if (decision.cas == CasGainTardif.identique) {
      message = 'PMU : ${_euros(officiel)} € — identique à votre gain déclaré '
          '(${_euros(manuel)} €). Aucune action nécessaire.';
    } else {
      message = 'PMU : ${_euros(officiel)} € · vous avez déclaré '
          '${_euros(manuel)} €. Votre montant déclaré reste retenu jusqu\'à '
          'votre décision — Accepter ou Refuser le gain officiel.';
    }
    // Remboursement : information AJOUTÉE, jamais fusionnée au gain.
    final messageComplet = remboursement == null
        ? message
        : '$message\nRemboursement officiel : '
            '${_euros(remboursement)} € (distinct du gain).';

    try {
      return await AlertService.instance.emettreAlerteGainTardif(
        idTicket: ticket.id,
        titre: '🏆 Gain officiel disponible',
        message: messageComplet,
        numReunion: ticket.numReunion,
        numCourse: ticket.numCourse,
        dateStrCourse: ticket.dateStr,
        confirmerPriseEnChargeNative: confirmerPriseEnChargeNative,
      );
    } catch (_) {
      // Une panne de notification ne doit jamais faire échouer l'écriture
      // financière déjà confirmée. Le marqueur n'est simplement pas posé : le
      // ticket sera renotifiable au cycle suivant.
      return false;
    }
  }

  /// Formate un montant en euros sans jamais inventer de valeur.
  String _euros(double? v) {
    if (v == null) return '0.00';
    return v.toStringAsFixed(2);
  }
}
