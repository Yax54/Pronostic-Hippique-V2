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

  // ═══════════════════════════════════════════════════════════════════════════
  //  ★ AUD3-A01 / AUD5-A01 — PORTE DE SUSPENSION POUR LE RESET.
  //
  //  ── LE DÉFAUT MESURÉ QUE CES MEMBRES FERMENT ──────────────────────────────
  //
  //  `DataRefreshService.executerResetComplet` ferme sa barrière d'écriture,
  //  draine son registre, efface le disque et vide sa mémoire — mais elle
  //  n'avait AUCUN MOYEN d'atteindre ce raccordement : les minuteurs T−10
  //  restaient armés pendant et après un reset. Un minuteur qui expirait dans
  //  cette fenêtre appelait `_cloturerMaintenant`, donc
  //  `ClotureTemporellePronostic`, donc une écriture SQLite sur un état que le
  //  reste de l'application avait cessé de connaître.
  //
  //  ── POURQUOI UN BOOLÉEN LOCAL, ET NON UN ÉTAT LU AILLEURS ─────────────────
  //
  //  `planifier()` consulte déjà `_resetEnCours` (fourni par le propriétaire)
  //  et `CoordinationRestauration.ecritureRefusee`. Ces deux gardes sont
  //  CONSERVÉES mais ne suffisent pas, pour deux raisons distinctes :
  //    · `_resetEnCours` n'est vrai que PENDANT l'effacement. Or un minuteur
  //      expirant APRÈS l'effacement trouve `_resetEnCours == false` et un
  //      verrou SQLite toujours présent (cf. AUD5-A02) : il clôture sur une
  //      référence d'avant le reset.
  //    · `ecritureRefusee` n'est vrai que pendant une RESTAURATION. Le reset
  //      volontaire n'ouvre aucune période critique — mesuré : les deux seuls
  //      appels à `CoordinationRestauration.suspendre()` de la chaîne sont
  //      dans le chemin de restauration (`backup_service.dart:1864, 1963`).
  //
  //  Ce booléen est donc l'état MANQUANT, et il est local parce qu'il décrit
  //  l'état de CE déclencheur, pas celui du rafraîchissement.
  //
  //  ⚠️ IL N'EST JAMAIS LEVÉ PAR UNE NOTIFICATION, NI PAR UN RETOUR AU PREMIER
  //     PLAN, NI PAR UN CYCLE DE RAFRAÎCHISSEMENT : seule une réactivation
  //     EXPLICITE le lève, et elle exige un programme non vide.
  // ═══════════════════════════════════════════════════════════════════════════
  bool _suspenduPourReset = false;

  /// Vrai entre `suspendrePourReset()` et `rearmerApresReset()`.
  ///
  /// Exposé pour la MESURE et le diagnostic : c'est ce qui permet de
  /// démontrer qu'un reset a réellement fermé la porte, au lieu de le croire.
  bool get suspenduPourReset => _suspenduPourReset;

  /// ★ ARB-55 §3 — LA MÊME PORTE, SOUS SON NOM NEUTRE.
  ///
  /// ── POURQUOI CE SECOND NOM EXISTE ────────────────────────────────────────
  ///
  ///   Le champ s'appelle `_suspenduPourReset` et l'observable
  ///   `suspenduPourReset` depuis l'époque où SEUL un reset fermait la porte.
  ///   Depuis ARB-55 §3, une RESTAURATION la ferme aussi — et « ne pas
  ///   assimiler une restauration à un reset volontaire » interdit de laisser
  ///   croire que le même geste a eu lieu.
  ///
  ///   Le réservoir et le lecteur sont pourtant BEL ET BIEN les mêmes : c'est
  ///   ce qui garantit qu'il n'existe pas deux portes concurrentes, donc
  ///   qu'aucun minuteur ne peut naître par un second chemin pendant que le
  ///   premier est fermé. Seul le VOCABULAIRE change, et il change
  ///   lisiblement.
  ///
  /// ⚠️ Aucun des deux noms n'est déprécié : `suspenduPourReset` reste
  ///    l'observable des contre-épreuves R1–R13, `estSuspendu` celui du
  ///    diagnostic neutre. Les deux rendent la MÊME valeur.
  bool get estSuspendu => _suspenduPourReset;

  /// La planification RÉELLEMENT en cours, pour pouvoir l'ATTENDRE.
  ///
  /// ★ POURQUOI CE CHAMP EXISTE : `planifier()` absorbe une demande arrivée
  ///   pendant une planification (`dejaEnCours`). C'est correct — deux
  ///   `replanifier` concurrents armeraient des minuteurs concurrents. Mais
  ///   l'appelant qui avait besoin de savoir « quand est-ce fini ? » n'avait
  ///   alors AUCUN moyen de le faire, et continuait sur un état supposé.
  ///   Ce champ rend l'attente possible sans dé-sérialiser quoi que ce soit.
  Future<void>? _planificationEnCoursFuture;

  // ═══════════════════════════════════════════════════════════════════════════
  //  ★ AUD4-A01 — COALESCENCE DES DEMANDES CONCURRENTES.
  //
  //  Une demande arrivée PENDANT une planification n'était pas seulement
  //  retardée : elle était ABANDONNÉE. Un report d'heure de départ, une course
  //  nouvellement connue ou une course retirée, signalés dans cette fenêtre,
  //  n'étaient donc traités qu'au cycle de rafraîchissement suivant
  //  (15 minutes) — ou jamais.
  //
  //  `_demandeEnAttente` est un drapeau, PAS une file : N demandes valent UN
  //  rejeu, parce qu'un rejeu relit le programme courant et rend l'état
  //  DÉSIRÉ, pas les opérations demandées. C'est ce qui rend la coalescence
  //  idempotente et sûre.
  // ═══════════════════════════════════════════════════════════════════════════
  bool _demandeEnAttente = false;
  String? _origineEnAttente;

  /// Nombre de demandes coalescées pendant le cycle en cours (diagnostic).
  int _nbDemandesCoalescees = 0;

  /// Vrai si une demande a été coalescée et attend son rejeu.
  ///
  /// Exposé pour la MESURE : c'est ce qui permet de démontrer qu'une demande
  /// concurrente a bien été ENREGISTRÉE au lieu d'être perdue.
  bool get demandeEnAttente => _demandeEnAttente;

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

  /// ★ AUD3-A01 / AUD5-A01 — SUSPEND LE DÉCLENCHEUR AVANT UN RESET.
  ///
  /// Trois actes, dans cet ordre, et l'ordre est porteur de sens :
  ///
  ///   1. **Fermer la porte d'abord.** `_suspenduPourReset = true` avant tout
  ///      `await` : à partir de cette instruction, `planifier()` refuse, donc
  ///      plus aucun minuteur ne peut NAÎTRE. Fermer la porte après avoir
  ///      annulé laisserait une fenêtre où une notification concurrente
  ///      réarmerait ce qu'on vient d'annuler.
  ///   2. **Annuler les minuteurs ensuite.** `_declencheur.arreter()` annule le
  ///      balayage et tous les `Timer` armés, puis vide la table. C'est
  ///      l'annulation des ANCIENS minuteurs, demandée par le contrat.
  ///   3. **Attendre les clôtures ENGAGÉES.** Un minuteur déjà expiré a pu
  ///      entrer dans `_cloturerMaintenant` : son `Timer` n'existe plus, donc
  ///      `arreter()` ne l'atteint pas. On attend qu'il retombe.
  ///
  /// Rend `true` si aucune clôture n'est restée engagée au-delà du délai.
  /// Un `false` n'est PAS un échec du reset : c'est un signal que
  /// l'effacement ne doit pas être annoncé comme parfaitement isolé. Le reset
  /// reste protégé par la période critique que `BackupService` ouvre de toute
  /// façon (voir `backup_service.dart`) — c'est cette période, et non ce
  /// booléen, qui empêche réellement l'écriture tardive.
  ///
  /// ⚠️ NE LÈVE JAMAIS : un reset ne doit pas échouer parce que le
  ///    déclencheur est indisponible. L'absence de minuteur n'est pas un
  ///    danger ; c'est un minuteur ARMÉ qui en est un.
  ///
  /// ★ ARB-55 §3 — CE CORPS EST DÉSORMAIS UNE DÉLÉGATION À [fermerLaPorte].
  ///   Le comportement est INCHANGÉ (mêmes trois actes, même ordre, même
  ///   valeur de retour) ; seule la porte est partagée avec la restauration,
  ///   pour qu'il n'en existe jamais deux. Un second réservoir aurait autorisé
  ///   un minuteur à naître par un chemin pendant que l'autre était fermé.
  Future<bool> suspendrePourReset({
    Duration delaiAttente = CoordinationRestauration.delaiAttenteEcritures,
  }) =>
      fermerLaPorte(
        delai: delaiAttente,
        origine: 'reset complet',
      );

  // ═══════════════════════════════════════════════════════════════════════════
  //  ★ ARB-55 §3 — LES DEUX PRIMITIVES NEUTRES, ET POURQUOI ELLES EXISTENT
  //
  //  ── LE DÉFAUT MESURÉ QU'ELLES FERMENT ────────────────────────────────────
  //
  //  `restaurerDepuisContenu()` n'appelait JAMAIS le cycle de vie T−10 : les
  //  callbacks n'étaient sollicités que par `reinitialiserComplet()`. Mesuré
  //  par contre-épreuve différentielle, MÊME câblage posé :
  //
  //      restauration  →  suspendre = 0,  réarmer = 0
  //      reset         →  suspendre = 1,  réarmer = 1
  //
  //  Conséquence mesurée (DIAG W, preuve `/home/user/preuves_tests/
  //  diag_rest_w.log`) : un minuteur armé SURVIVAIT à la restauration
  //  (`armes APRÈS = 1`), expirait ensuite, et POSAIT UN VERROU
  //  (`c56_verrou` 0 → 1) à partir d'une cible calculée sur l'ANCIEN état. La
  //  restauration remplaçait le stockage pendant que l'ancienne génération
  //  continuait d'écrire.
  //
  //  ── POURQUOI DEUX PRIMITIVES, ET NON UN APPEL DIRECT AUX DEUX MÉTHODES ───
  //
  //  `suspendrePourReset()` / `rearmerApresReset()` portent, dans leur NOM et
  //  dans leur diagnostic, l'identité d'une opération. Les appeler depuis une
  //  restauration rendrait le journal FAUX — et l'exigence est explicite :
  //  « ne pas assimiler une restauration à un reset volontaire ».
  //
  //  Les primitives ci-dessous ne portent AUCUN verdict : elles ferment et
  //  rouvrent une porte mécanique. Le VERDICT (faut-il réarmer ?) appartient à
  //  l'appelant, qui seul connaît l'issue RÉELLE de son opération.
  //
  //  ⚠️ UN SEUL RÉSERVOIR. Les deux méthodes historiques sont désormais
  //     exprimées EN TERMES de ces primitives : il n'existe pas deux portes,
  //     donc aucun minuteur ne peut naître par un second chemin.
  // ═══════════════════════════════════════════════════════════════════════════

  /// Ferme la porte et annule TOUS les minuteurs et le balayage, puis attend
  /// que les clôtures ENGAGÉES retombent.
  ///
  /// Rend `true` si aucune clôture n'est restée engagée au-delà de [delai].
  /// Un `false` n'est pas un échec : c'est le signal que l'isolation n'est pas
  /// parfaite, et que l'appelant doit le SAVOIR avant d'annoncer une réussite.
  ///
  /// ⚠️ NE LÈVE JAMAIS. Un minuteur ARMÉ est un danger ; un déclencheur
  ///    indisponible n'en est pas un.
  Future<bool> fermerLaPorte({
    Duration delai = CoordinationRestauration.delaiAttenteEcritures,
    String origine = 'fermeture de la porte',
  }) async {
    final bool deja = _suspenduPourReset;

    // 1. Fermer d'abord — aucun `await` avant cette ligne, sinon une
    //    notification concurrente réarmerait ce qu'on annule à l'instant 2.
    _suspenduPourReset = true;

    // 2. Annuler les minuteurs et le balayage.
    _declencheur.arreter();

    // 3. Attendre les clôtures déjà éngagées (`arreter()` n'atteint pas un
    //    `Timer` déjà échu, qui a retiré sa propre entrée).
    final bool degage = await _attendreCloturesEnCours(delai);

    _dernierDiagnostic = deja
        ? 'PORTE DÉJÀ FERMÉE ($origine, idempotente) : minuteurs déjà '
            'annulés ; clôtures engagées '
            '${degage ? "retombées" : "ENCORE EN COURS"}.'
        : 'PORTE FERMÉE ($origine) : minuteurs annulés ; clôtures engagées '
            '${degage ? "retombées" : "ENCORE EN COURS"}.';
    if (kDebugMode) debugPrint('[T10/raccord] $_dernierDiagnostic');
    return degage;
  }

  /// Lève la porte SI, ET SEULEMENT SI, les trois conditions de sûreté sont
  /// réunies. Ne réarme RIEN par elle-même : la planification est conduite par
  /// l'appelant, qui décide sur QUELLES données elle doit porter.
  ///
  /// ── LES TROIS REFUS, ET POURQUOI ILS SONT EXPLICITES ──────────────────────
  ///
  ///   · **Suspension durable** → refus. `CoordinationRestauration` a jugé
  ///     l'intégrité non garantie. Aucun réarmement — reset, restauration ou
  ///     retour au premier plan — ne peut contourner ce verdict.
  ///   · **Écritures encore suspendues** → refus. La période critique est
  ///     encore ouverte : on n'arme pas sur un état en cours de remplacement.
  ///   · **Programme vide** → refus. Un programme vide n'est pas un programme :
  ///     réarmer dessus déclarerait opérationnel un déclencheur qui n'a rien à
  ///     surveiller.
  ///
  /// Rend `true` si la porte a réellement été levée. La porte reste FERMÉE
  /// sur tout refus.
  bool leverLaPorteSiAutorise({required String origine}) {
    if (!_suspenduPourReset) return false;

    if (CoordinationRestauration.instance.suspenduDurablement) {
      _dernierDiagnostic = 'PORTE NON LEVÉE ($origine) : suspension durable '
          'posée (${CoordinationRestauration.instance.motifSuspensionDurable ?? "sans motif"}). '
          'Aucun réarmement ne contourne ce verdict.';
      if (kDebugMode) debugPrint('[T10/raccord] $_dernierDiagnostic');
      return false;
    }

    if (CoordinationRestauration.instance.ecritureRefusee) {
      _dernierDiagnostic = 'PORTE NON LEVÉE ($origine) : écritures encore '
          'suspendues (${CoordinationRestauration.instance.etat.name}).';
      if (kDebugMode) debugPrint('[T10/raccord] $_dernierDiagnostic');
      return false;
    }

    final List<ZtReunion> Function()? prog = _programme;
    final List<ZtReunion> reunions =
        prog == null ? const <ZtReunion>[] : prog();
    if (reunions.isEmpty) {
      _dernierDiagnostic = 'PORTE NON LEVÉE ($origine) : programme vide ou '
          'absent. Une notification ultérieure ne l\'ouvrira pas non plus.';
      if (kDebugMode) debugPrint('[T10/raccord] $_dernierDiagnostic');
      return false;
    }

    _suspenduPourReset = false;
    return true;
  }


  /// ★ AUD3-A01 / AUD5-A01 — RÉARME LE DÉCLENCHEUR APRÈS LE RESET.
  ///
  /// ── CE QU'ELLE N'EST PAS ──────────────────────────────────────────────────
  ///
  /// Ce n'est PAS `suspendrePourReset(false)`. Rouvrir la porte sans programme
  /// armerait zéro minuteur tout en laissant croire que le déclencheur est
  /// opérationnel, et la première notification suivante armerait sur un état
  /// non vérifié. La réactivation est donc CONDITIONNELLE.
  ///
  /// ── LES TROIS REFUS, ET POURQUOI ILS SONT EXPLICITES ──────────────────────
  ///
  ///   · **Programme vide** → on refuse sans lever la porte. Un programme vide
  ///     n'est pas un programme : c'est l'état d'un rafraîchissement qui n'a
  ///     pas encore rendu ses réunions. Réarmer là-dessus reviendrait à
  ///     déclarer opérationnel un déclencheur qui n'a rien à surveiller.
  ///   · **Suspension durable** → on refuse. `CoordinationRestauration` a
  ///     décidé que l'intégrité n'est plus garantie ; un réarmement ne peut
  ///     pas contourner cette décision, même après un reset réussi.
  ///   · **Écritures encore suspendues** → on refuse. La période critique est
  ///     probablement encore ouverte.
  ///
  /// Rend `true` si les minuteurs ont réellement été réarmés.
  ///
  /// ★ ARB-55 §3 — CE CORPS EST DÉSORMAIS UNE DÉLÉGATION À
  ///   [leverLaPorteSiAutorise], SUIVIE DE LA MÊME PLANIFICATION.
  ///   Les trois refus, leur ORDRE et leurs effets sont INCHANGÉS (R5 et R9
  ///   les verrouillent). Ce qui change est que la restauration peut elle
  ///   aussi fermer puis rouvrir la porte, sans se faire passer pour un reset.
  Future<bool> rearmerApresReset() async {
    if (!_suspenduPourReset) return false;
    return rearmerSurDonneesValidees(origine: 'réarmement après reset');
  }

  /// ★ ARB-55 §3 — RÉARME LA SURVEILLANCE SUR LES DONNÉES **DÉJÀ** VALIDÉES.
  ///
  /// C'est le seul chemin de réarmement qui ne présume RIEN de l'opération qui
  /// a fermé la porte. L'appelant — `BackupService` — ne l'appelle qu'après
  /// avoir établi le VERDICT de son opération :
  ///
  ///   · restauration réussie (`integriteSaine`)      → réarmement ;
  ///   · retour arrière réussi (état antérieur rétabli) → réarmement ;
  ///   · refus avant écriture (rien n'a bougé)          → réarmement SI la
  ///     porte était ouverte avant l'opération (c'est l'appelant qui le sait,
  ///     et c'est pourquoi il ne l'appelle pas dans le cas contraire) ;
  ///   · intégrité indéterminée ou retour arrière ÉCHOUÉ → **AUCUN APPEL** :
  ///     la suspension durable vient d'être posée, et un réarmement la
  ///     contournerait — ce que le contrat interdit explicitement.
  ///
  /// ⚠️ LA PORTE N'EST LEVÉE QUE PAR [leverLaPorteSiAutorise] : les trois
  ///    refus (suspension durable, écritures encore suspendues, programme
  ///    vide) s'appliquent ici EXACTEMENT comme après un reset. Ce n'est donc
  ///    pas un contournement déguisé.
  ///
  /// Rend `true` si une planification RÉELLE a eu lieu.
  Future<bool> rearmerSurDonneesValidees({
    String origine = 'réarmement sur données validées',
  }) async {
    if (_suspenduPourReset && !leverLaPorteSiAutorise(origine: origine)) {
      return false;
    }
    await planifier(origine: origine);
    return _dernierMotif == MotifNonPlanifie.planifie;
  }

  /// Vrai si une clôture est ACTUELLEMENT engagée.
  ///
  /// Raccourci de diagnostic vers `DeclencheurTemporelT10.clotureEnCours` :
  /// c'est l'état que `_attendreCloturesEnCours()` sonde, et le seul point
  /// d'observation d'un minuteur DÉJÀ ÉCHU. L'exposer ici permet de vérifier,
  /// dans une contre-épreuve, que l'attente bornée a expiré pour la BONNE
  /// raison — et non d'après une valeur supposée.
  ///
  /// ⚠️ LECTURE SEULE : ne décide rien, ne pilote rien, n'écrit rien.
  bool get clotureEnCours => _declencheur.clotureEnCours;

  /// Vrai si un cycle de planification est ACTUELLEMENT en cours.
  ///
  /// Distinct de [demandeEnAttente] : celui-ci décrit le travail en cours,
  /// celui-là décrit une demande mise en file pour rejeu.
  bool get planificationEnCours => _planificationEnCours;

  /// Attend que la clôture éventuellement ENGAGÉE retombe.
  ///
  /// ── POURQUOI UNE ATTENTE PAR SONDAGE, ET NON UN `Future` ──────────────────
  ///
  /// `_cloturerMaintenant` est déclenchée depuis un `Timer` par
  /// `unawaited(_cloturerMaintenant(...))` : sa `Future` n'est donc retenue
  /// par personne, et il n'existe aucun point où l'attendre. Le seul état
  /// observable est son drapeau `_enCours`, déjà exposé par
  /// `DeclencheurTemporelT10.clotureEnCours`.
  ///
  /// ⚠️ Le sondage est BORNÉ (`delai`). Une clôture bloquée ne doit pas
  ///    bloquer le reset indéfiniment : `false` est rendu, le reset continue
  ///    sous la période critique, et le diagnostic dit que l'isolation n'est
  ///    pas garantie — au lieu de mentir.
  Future<bool> _attendreCloturesEnCours(Duration delai) async {
    final Stopwatch chrono = Stopwatch()..start();
    while (_declencheur.clotureEnCours && chrono.elapsed < delai) {
      await Future<void>.delayed(CoordinationRestauration.pasAttente);
    }
    return !_declencheur.clotureEnCours;
  }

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
  ///
  /// ── ★ AUD4-A01 — COALESCENCE AVEC REJEU DE LA DERNIÈRE DEMANDE UTILE ──────
  ///
  /// ── LE DÉFAUT MESURÉ QUE CE BLOC FERME ────────────────────────────────────
  ///
  /// La version précédente rendait immédiatement sur une demande concurrente :
  ///
  /// ```dart
  /// if (_planificationEnCours) {
  ///   _dernierMotif = MotifNonPlanifie.dejaEnCours;
  ///   return;                       // ← la demande était PERDUE
  /// }
  /// ```
  ///
  /// C'était correct pour éviter deux `replanifier` concurrents — mais la
  /// demande elle-même était **abandonnée**. Conséquence mesurée : une
  /// modification du programme arrivée PENDANT une planification — report
  /// d'heure de départ, course nouvellement connue, course retirée — n'était
  /// jamais traitée. Le programme de référence restait celui d'AVANT la
  /// modification jusqu'à la notification suivante, c'est-à-dire jusqu'au
  /// cycle de rafraîchissement de 15 minutes suivant. Une course dont l'heure
  /// de départ avait été avancée pouvait donc dépasser son T−10 sans aucun
  /// minuteur armé.
  ///
  /// ── CE QUE FAIT LA COALESCENCE, ET POURQUOI ELLE EST SÛRE ─────────────────
  ///
  ///   1. Une demande arrivée pendant une planification est ENREGISTRÉE
  ///      (`_demandeEnAttente`), pas exécutée. Deux `replanifier` concurrents
  ///      restent donc impossibles : on ne désérialise rien.
  ///   2. Les demandes multiples sont COALESCÉES en une seule : N notifications
  ///      pendant un cycle produit UN seul rejeu, pas N.
  ///   3. Le rejeu lit le programme **AU MOMENT DU REJEU**, pas au moment de
  ///      la demande. Une demande obsolète est donc sans effet : c'est un
  ///      IDEMPOTENT (état désiré), pas une file d'opérations. C'est
  ///      exactement `replanifier`, qui compare cibles et programmes réels.
  ///   4. Le rejeu a lieu immédiatement après le cycle courant, dans un
  ///      `while` qui s'arrête dès qu'aucune nouvelle demande n'est apparue.
  ///
  /// ⚠️ LE REJEU N'EST PAS UN CONTOURNEMENT DE GARDE. Il rappelle `planifier`,
  ///    donc il retraverse GARDE-FOU 0 (suspension pour reset) et les trois
  ///    autres : un rejeu qui survient après un reset est REFUSÉ comme
  ///    n'importe quelle autre demande. C'est ce qui garantit qu'une
  ///    coalescence ne peut pas réactiver une ancienne génération.
  ///
  /// ⚠️ `attendrePlanification()` attend désormais le REJEU AUSSI : après son
  ///    retour, aucune planification n'est plus en cours, ni en attente.
  /// ⚠️ `attendrePlanification()` attend désormais le REJEU AUSSI : après son
  ///    retour, aucune planification n'est plus en cours, ni en attente.
  ///
  /// ── ★ POURQUOI ON ATTEND LE REJEU AVANT DE RENDRE ─────────────────────────
  ///
  ///   Un appelant qui vient de demander une planification a besoin de savoir
  ///   quand le travail qu'il a demandé est FAIT — et pas seulement quand le
  ///   cycle qui l'a précédé est fini. Sans cette attente, `planifier()` rend
  ///   alors que la demande vient d'être coalescée : l'appelant observe un
  ///   `_dernierMotif` qui décrit encore le cycle PRÉCÉDENT, et peut conclure
  ///   à tort que sa demande n'a rien produit.
  ///
  ///   C'est exactement ce qui faisait échouer `rearmerApresReset()` dès la
  ///   première contre-épreuve de la coalescence : il lisait
  ///   `_dernierMotif == planifie` alors que la planification qu'il venait de
  ///   demander n'avait pas encore eu lieu, et rendait `false` — donc la porte
  ///   du déclencheur restait fermée alors que le programme était valide.
  ///
  ///   Ce n'est PAS une modification de `attendrePlanification()` au bénéfice
  ///   d'un test : c'est la définition correcte de « la demande est traitée ».
  ///   Les appelants existants qui l'utilisent pour attendre ne peuvent qu'y
  ///   gagner en exactitude.
  Future<void> planifier({String origine = 'appel direct'}) async {
    // ── UN SEUL CYCLE À LA FOIS, MAIS AUCUNE DEMANDE PERDUE ──────────────
    // Deux `replanifier` concurrents itéreraient sur le même programme et
    // pourraient armer deux minuteurs pour une même course : le second
    // annulerait le premier puis en poserait un autre, mais l'ordre
    // d'achèvement des `Future` n'est pas garanti. On sérialise donc — et on
    // REJOUE la demande au lieu de la jeter.
    if (_planificationEnCours) {
      _demandeEnAttente = true;
      _origineEnAttente = origine;
      _nbDemandesCoalescees++;
      _dernierMotif = MotifNonPlanifie.dejaEnCours;
      _dernierDiagnostic = 'DEMANDE COALESCÉE ($origine) : une planification '
          'est en cours. La demande n\'est PAS perdue — elle sera rejouée dès '
          'la fin du cycle courant, en relisant le programme À CE MOMENT-LÀ '
          '($_nbDemandesCoalescees demande(s) coalescée(s) sur ce cycle).';
      if (kDebugMode) debugPrint('[T10/raccord] $_dernierDiagnostic');
      // ★ On attend le cycle courant ET son rejeu éventuel. Sans cette
      //   attente, l'appelant lirait un motif qui décrit le cycle précédent.
      await attendrePlanification();
      return;
    }

    final Completer<void> fin = Completer<void>();
    _planificationEnCoursFuture = fin.future;
    _planificationEnCours = true;

    // GARDE ANTI-BOUCLE-INFINIE : un programme qui notifierait à chaque
    // passage relancerait un rejeu indéfiniment. On borne à une valeur
    // LARGE — le rejeu est idempotent, donc au-delà de quelques tours il ne
    // change plus rien — et un dépassement est TRACÉ, jamais silencieux.
    int rejeux = 0;
    const int kRejeuxMax = 8;

    try {
      // ══════════════════════════════════════════════════════════════════
      //  UN CYCLE, PUIS REJEU TANT QUE DES DEMANDES SONT APPARUES
      // ══════════════════════════════════════════════════════════════════
      bool premierCycle = true;
      do {
        _demandeEnAttente = false;
        final String origineCycle =
            premierCycle ? origine : (_origineEnAttente ?? origine);
        premierCycle = false;

        await _executerUnCycle(origineCycle);

        // Le rejeu n'a lieu QUE si une demande est arrivée pendant le cycle.
        // On ne reboucle pas « pour vérifier » : `replanifier` est idempotent,
        // mais une boucle qui ne s'arrête que sur une absence de notification
        // est une boucle dont la terminaison dépend de l'extérieur.
        if (_demandeEnAttente) rejeux++;
      } while (_demandeEnAttente && rejeux <= kRejeuxMax);

      if (rejeux > kRejeuxMax) {
        _dernierDiagnostic = 'PLANIFICATION BORNÉE : $kRejeuxMax rejeux '
            'atteints, des demandes arrivent plus vite qu\'elles ne sont '
            'traitées. Le dernier état traité est celui du dernier cycle ; '
            'la notification suivante le rattrapera.';
        if (kDebugMode) debugPrint('[T10/raccord] $_dernierDiagnostic');
      }
    } finally {
      _demandeEnAttente = false;
      _origineEnAttente = null;
      _nbDemandesCoalescees = 0;
      _planificationEnCours = false;
      _planificationEnCoursFuture = null;
      if (!fin.isCompleted) fin.complete();
    }
  }

  /// Exécute UN cycle de planification, gardes comprises.
  ///
  /// ⚠️ Séparée de `planifier()` pour que la boucle de rejeu soit LISIBLE, et
  ///    surtout pour qu'elle retraverse EXACTEMENT les mêmes gardes à chaque
  ///    tour. Aucune garde n'est court-circuitée par le rejeu.
  Future<void> _executerUnCycle(String origine) async {
    try {
      // ── GARDE-FOU 0 : SUSPENSION POUR RESET (AUD3-A01 / AUD5-A01) ──────
      //
      // ★ CETTE GARDE PASSE AVANT TOUTES LES AUTRES, ET CE N'EST PAS UN
      //   DÉTAIL D'ORDRE : les trois gardes suivantes sont des conditions
      //   d'INSTANT (`resetEnCours` vrai maintenant, coordination suspendue
      //   maintenant). Elles deviennent fausses dès que l'effacement est
      //   terminé — c'est-à-dire précisément quand un réarmement serait le
      //   plus dangereux. Celle-ci, au contraire, SURVIT : elle ne tombe
      //   qu'à la réactivation explicite.
      //
      // ⚠️ Elle s'applique AUSSI au réarmement automatique (`retour premier
      //    plan`, notification du programme). Une notification émise par le
      //    `notifyListeners()` de fin de reset ne doit donc PAS réarmer : le
      //    programme qu'elle porte peut être vide ou transitoire, et
      //    `rearmerApresReset()` est le seul chemin qui vérifie qu'il est
      //    exploitable AVANT d'armer.
      if (_suspenduPourReset) {
        _dernierMotif = MotifNonPlanifie.resetEnCours;
        _dernierDiagnostic = 'NON PLANIFIÉ ($origine) : la porte du '
            'déclencheur est FERMÉE — par une purge ou une restauration, '
            'elle-même déjà terminée. Aucun minuteur n\'est armé. Seule une '
            'réactivation EXPLICITE, sur des données DÉJÀ restaurées et sur un '
            'programme non vide, lèvera cette porte ; une notification du '
            'programme ne le fera jamais.';
        if (kDebugMode) debugPrint('[T10/raccord] $_dernierDiagnostic');
        return;
      }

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
    }
  }
}
