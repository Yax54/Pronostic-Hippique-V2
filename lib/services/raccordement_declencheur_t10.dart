// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 2 / É5 — ARB-55
//  RACCORDEMENT DU DÉCLENCHEUR T−10 AU CYCLE DE VIE RÉEL
//
//  ── LE DÉFAUT MESURÉ QUE CE FICHIER CORRIGE ──────────────────────────────
//
//  `DeclencheurTemporelT10` existait, était testé, et N'AVAIT AUCUN APPELANT
//  DE PRODUCTION. Un service sans appelant n'est pas une fonctionnalité : c'est
//  du code écrit. Ce fichier est le seul chaînon qui manquait.
//
//  ── CE QUE CE FICHIER EST, ET CE QU'IL N'EST PAS ─────────────────────────
//
//  C'est un ADAPTATEUR, pas un second déclencheur : il possède l'instance
//  UNIQUE, s'abonne au programme, et transmet les réunions. Il ne calcule
//  aucune échéance, ne décide aucune clôture, n'écrit rien lui-même.
//
//  ⚠️ AUCUN NOUVEAU SERVICE CENTRALISATEUR. Le reset et la restauration
//     restent la propriété de `DataRefreshService` et de
//     `CoordinationRestauration` ; ce fichier les INTERROGE, il ne les
//     remplace pas.
//
//  ── LES GARDE-FOUS, ET POURQUOI ILS SONT ICI ─────────────────────────────
//
//  1. UNE NOTIFICATION N'EST PAS UN NOUVEAU PROGRAMME. `DataRefreshService`
//     appelle `notifyListeners()` AU DÉBUT de son rafraîchissement, quand les
//     réunions ne sont pas encore arrivées. Replanifier sur une liste VIDE
//     déclencherait le balayage « courses disparues » et ANNULERAIT tous les
//     minuteurs en cours — exactement l'« annulation prématurée sur programme
//     transitoire » que l'ARB-55 interdit. On ne replanifie donc que sur un
//     programme NON VIDE.
//
//  2. UN RESET N'EST PAS UN PROGRAMME. Pendant `_resetEnCours`, les réunions
//     sont en cours d'effacement : replanifier armerait des minuteurs sur un
//     état transitoire, et une clôture pourrait écrire pendant l'effacement.
//     On s'abstient, et on le DIT.
//
//  3. UNE SUSPENSION DURABLE N'EST PAS UN PROGRAMME NON PLUS. Idem : on
//     s'abstient avant même de toucher au déclencheur.
//
//  ── CE QUE CE FICHIER NE FAIT JAMAIS ─────────────────────────────────────
//
//    · aucun accès réseau : il lit `reunions` en mémoire, rien d'autre ;
//    · aucun blocage du démarrage : `installer()` ne fait qu'abonner, et la
//      première planification est demandée en `unawaited` ;
//    · il ne modifie AUCUNE fréquence de rafraîchissement.
//
//  ⚠️ AUCUNE FORMULE, AUCUN POIDS, AUCUN SEUIL, AUCUN CRITÈRE N'EST TOUCHÉ.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/connaissances/_adapters/depot_sqlite.dart';
import '../models/zt_models.dart';
import 'coordination_restauration.dart';
import 'declencheur_temporel_t10.dart';

/// Pourquoi une planification n'a pas eu lieu, quand elle n'a pas eu lieu.
///
/// ★ CES MOTIFS NE SONT PAS INTERCHANGEABLES. Les fondre en un « pas
///   planifié » unique rendrait « programme pas encore arrivé » (normal)
///   indiscernable de « reset en cours » (protection active), et le diagnostic
///   mentirait sur l'état réel du système.
enum MotifNonPlanifie {
  /// Une planification était déjà en cours : la nouvelle demande est absorbée.
  dejaEnCours,

  /// Le programme est vide : rien à planifier, et surtout RIEN À ANNULER.
  programmeVide,

  /// `DataRefreshService._resetEnCours` est vrai : effacement en cours.
  resetEnCours,

  /// `CoordinationRestauration` refuse les écritures : suspension ou durable.
  ecritureSuspendue,

  /// `replanifier` a réellement été appelé.
  planifie,
}

/// Adaptateur de cycle de vie du déclencheur T−10.
class RaccordementDeclencheurT10 {
  RaccordementDeclencheurT10({
    DepotSqlite? depot,
    DeclencheurTemporelT10? declencheur,
    ChangeNotifier? source,
    List<ZtReunion> Function()? programme,
    bool Function()? resetEnCours,
  })  : _declencheur = declencheur ?? DeclencheurTemporelT10(depot: depot),
        _source = source,
        _programme = programme,
        _resetEnCours = resetEnCours;

  final DeclencheurTemporelT10 _declencheur;

  /// Le propriétaire du programme, en production `DataRefreshService.instance`.
  final ChangeNotifier? _source;
  final List<ZtReunion> Function()? _programme;
  final bool Function()? _resetEnCours;

  bool _installe = false;
  bool _planificationEnCours = false;

  /// La planification RÉELLEMENT en cours, pour pouvoir l'ATTENDRE.
  ///
  /// ★ POURQUOI CE CHAMP EXISTE : `planifier()` absorbe une demande arrivée
  ///   pendant une planification (`dejaEnCours`). C'est correct — deux
  ///   `replanifier` concurrents armeraient des minuteurs concurrents. Mais
  ///   l'appelant qui avait besoin de savoir « quand est-ce fini ? » n'avait
  ///   alors AUCUN moyen de le faire, et continuait sur un état supposé.
  ///   Ce champ rend l'attente possible sans dé-sérialiser quoi que ce soit.
  Future<void>? _planificationEnCoursFuture;

  int _nbPlanifications = 0;
  int _nbNotifications = 0;
  MotifNonPlanifie? _dernierMotif;
  String _dernierDiagnostic = 'aucune planification demandée';

  /// Vrai si le listener est réellement posé.
  bool get installe => _installe;

  /// Le déclencheur possédé. Exposé pour l'OBSERVATION (nombre d'armements,
  /// cible d'une course), jamais pour être piloté depuis un autre endroit.
  DeclencheurTemporelT10 get declencheur => _declencheur;

  int get nbPlanifications => _nbPlanifications;
  int get nbNotifications => _nbNotifications;
  MotifNonPlanifie? get dernierMotif => _dernierMotif;
  String get dernierDiagnostic => _dernierDiagnostic;

  /// Attend la fin de la planification éventuellement en cours.
  ///
  /// Rend immédiatement s'il n'y en a pas. Ne déclenche AUCUNE planification :
  /// c'est uniquement une attente, ce qui la rend sûre à appeler depuis un
  /// test comme depuis un diagnostic.
  Future<void> attendrePlanification() async {
    while (_planificationEnCoursFuture != null) {
      await _planificationEnCoursFuture;
    }
  }

  /// Abonne le raccordement à la source de programme, puis planifie
  /// IMMÉDIATEMENT avec ce qui est DÉJÀ disponible.
  ///
  /// ★ POURQUOI PLANIFIER SANS ATTENDRE UNE NOTIFICATION : au démarrage,
  ///   `DataRefreshService` a pu charger son programme AVANT que ce
  ///   raccordement ne soit installé (`init()` est appelé depuis `main()`,
  ///   bien avant le premier `initState`). Attendre une notification
  ///   supplémentaire laisserait alors les courses de la journée SANS
  ///   minuteur jusqu'au prochain cycle de 15 minutes — précisément le défaut
  ///   que le déclencheur existe pour corriger.
  void installer() {
    if (_installe) {
      // Idempotent : un second appel ne pose pas un second listener.
      unawaited(planifier(origine: 'installation (déjà installé)'));
      return;
    }
    final ChangeNotifier? s = _source;
    s?.addListener(_surNotificationProgramme);
    _installe = true;
    unawaited(planifier(origine: 'installation'));
  }

  /// À appeler au retour au premier plan : les échéances ont pu être manquées
  /// pendant la suspension de l'application.
  Future<void> retourPremierPlan() =>
      planifier(origine: 'retour premier plan');

  /// Retire le listener et arrête tous les minuteurs.
  ///
  /// ★ L'ORDRE COMPTE : on retire d'abord l'abonnement, on arrête ensuite.
  ///   L'inverse laisserait une fenêtre où une notification tardive
  ///   replanifierait des minuteurs juste après leur arrêt.
  void arreter() {
    final ChangeNotifier? s = _source;
    s?.removeListener(_surNotificationProgramme);
    _installe = false;
    _declencheur.arreter();
    _dernierDiagnostic = 'raccordement arrêté : listener retiré, minuteurs '
        'annulés';
  }

  void _surNotificationProgramme() {
    _nbNotifications++;
    unawaited(planifier(origine: 'notification du programme'));
  }

  /// Planifie, SI l'état réel du système l'autorise.
  Future<void> planifier({String origine = 'appel direct'}) async {
    // ── UNE SEULE PLANIFICATION À LA FOIS ────────────────────────────────
    // Deux `replanifier` concurrents itéreraient sur le même programme et
    // pourraient armer deux minuteurs pour une même course : le second
    // annulerait le premier puis en poserait un autre, mais l'ordre
    // d'achèvement des `Future` n'est pas garanti. On sérialise.
    if (_planificationEnCours) {
      _dernierMotif = MotifNonPlanifie.dejaEnCours;
      return;
    }
    final Completer<void> fin = Completer<void>();
    _planificationEnCoursFuture = fin.future;
    _planificationEnCours = true;
    try {
      // ── GARDE-FOU 1 : RESET EN COURS ───────────────────────────────────
      // Les réunions sont en cours d'effacement. Armer sur cet état
      // reviendrait à planifier sur un programme qui n'existe plus.
      final bool Function()? reset = _resetEnCours;
      if (reset != null && reset()) {
        _dernierMotif = MotifNonPlanifie.resetEnCours;
        _dernierDiagnostic = 'NON PLANIFIÉ ($origine) : reset en cours. Aucun '
            'minuteur n\'est armé ni annulé pendant un effacement.';
        if (kDebugMode) debugPrint('[T10/raccord] $_dernierDiagnostic');
        return;
      }

      // ── GARDE-FOU 2 : SUSPENSION DE COORDINATION ───────────────────────
      // Une restauration en cours (ou une suspension durable) interdit toute
      // écriture : armer des minuteurs qui écriraient plus tard serait
      // inutile, et surtout trompeur.
      if (CoordinationRestauration.instance.ecritureRefusee) {
        _dernierMotif = MotifNonPlanifie.ecritureSuspendue;
        _dernierDiagnostic = 'NON PLANIFIÉ ($origine) : écritures suspendues '
            '(${CoordinationRestauration.instance.motifSuspensionDurable ?? CoordinationRestauration.instance.motifSuspension ?? "sans motif"}).';
        if (kDebugMode) debugPrint('[T10/raccord] $_dernierDiagnostic');
        return;
      }

      // ── GARDE-FOU 3 : PROGRAMME VIDE ───────────────────────────────────
      // ★ C'EST CELUI QUI COMPTE LE PLUS. `replanifier` annule les minuteurs
      //   des courses ABSENTES du programme fourni. Appelé avec une liste
      //   vide — ce que fait une notification émise au DÉBUT du
      //   rafraîchissement — il annulerait TOUS les armements en cours.
      final List<ZtReunion> Function()? prog = _programme;
      final List<ZtReunion> reunions =
          prog == null ? const <ZtReunion>[] : prog();
      if (reunions.isEmpty) {
        _dernierMotif = MotifNonPlanifie.programmeVide;
        _dernierDiagnostic = 'NON PLANIFIÉ ($origine) : programme vide. Cette '
            'notification peut précéder l\'arrivée des données ; on ne touche '
            'PAS aux minuteurs en cours (aucune annulation prématurée).';
        if (kDebugMode) debugPrint('[T10/raccord] $_dernierDiagnostic');
        return;
      }

      // ── PLANIFICATION RÉELLE ───────────────────────────────────────────
      final List<ArmementCourse> detail =
          await _declencheur.replanifier(reunions: reunions);
      _nbPlanifications++;
      _dernierMotif = MotifNonPlanifie.planifie;

      final int armes = detail.where((ArmementCourse a) =>
          a.etat == EtatArmement.arme).length;
      final int rattrapes = detail.where((ArmementCourse a) =>
          a.etat == EtatArmement.rattrapageImmediat).length;
      final int indetermines = detail.where((ArmementCourse a) =>
          a.etat == EtatArmement.departIndetermine).length;
      _dernierDiagnostic = 'PLANIFIÉ ($origine) : ${detail.length} course(s) '
          'examinée(s), $armes armée(s), $rattrapes rattrapage(s) immédiat(s), '
          '$indetermines départ(s) indéterminé(s)';
      if (kDebugMode) debugPrint('[T10/raccord] $_dernierDiagnostic');
    } catch (e) {
      // Une panne de planification ne doit jamais interrompre le cycle de vie.
      _dernierMotif = null;
      _dernierDiagnostic = 'ÉCHEC de planification ($origine) : $e. '
          'Aucun minuteur n\'est présumé armé.';
      if (kDebugMode) debugPrint('[T10/raccord] $_dernierDiagnostic');
    } finally {
      _planificationEnCours = false;
      _planificationEnCoursFuture = null;
      if (!fin.isCompleted) fin.complete();
    }
  }
}
