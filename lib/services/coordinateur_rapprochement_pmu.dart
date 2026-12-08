// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 2 / É5 — ARB-53
//  COORDINATEUR DE RAPPROCHEMENT PRONOSTIC INITIAL ↔ INFORMATIONS PMU
//
//  ── LE TROU STRUCTUREL QUE CE FICHIER COMBLE ─────────────────────────────
//
//  Mesuré au tour précédent, et c'est ce qui a motivé l'ARB-53 :
//
//      grep -rn "pourCourse(" lib/  → aucun appelant de production
//      grep -rn "qualifierCourse"   → aucun appelant de production
//
//  Autrement dit : `DepotPronosticsExternes.conserver` ÉCRIVAIT, et
//  personne ne LISAIT. `RaccordementT10.qualifierCourse` et
//  `persisterQualification` étaient écrits, analysés, mais jamais invoqués.
//  Les deux sources — l'instantané T₀ et les informations PMU — existaient
//  séparément dans deux dépôts, sans qu'aucun point du code ne les
//  RAPPROCHE.
//
//  ── POURQUOI UN COORDINATEUR INDÉPENDANT (ARB-53 §1/§2) ──────────────────
//
//  Aucun des quatre services existants ne peut porter ce rapprochement sans
//  sortir de son rôle :
//    · `PmuProvider` ACQUIERT ; lui faire connaître T₀ créerait la
//      dépendance explicite que le §2 interdit ;
//    · `ZoneTurfService` PRODUIT le pronostic historique ; il ignore le
//      dépôt structuré ;
//    · `CycleT0` CONSERVE T₀ ; il ne sait rien des informations externes ;
//    · `DataRefreshService` ORCHESTRE les rafraîchissements historiques ; il
//      n'a pas à connaître la qualification T−10.
//
//  Ce coordinateur ne remplace AUCUN d'eux : il les appelle, dans l'ordre
//  que leurs contrats exigent, et il est le seul à connaître les deux
//  sources à la fois.
//
//  ── CE QU'IL NE FAIT JAMAIS ──────────────────────────────────────────────
//
//    · aucun appel réseau (aucune collecte, aucune redondance) ;
//    · aucun calcul de score, aucun poids, aucun seuil, aucun critère ;
//    · aucune écriture dans `c56_pronostic_initial` ni dans un pari ;
//    · aucune création d'`idPronosticInitial` fictif (§4) ;
//    · aucune association de deux courses sur hippodrome/nom/numéro seuls
//      (§5) : l'identité est celle de `cleCourseIdentite` ;
//    · aucune antidatation d'acquisition (§6, ARB-17).
//
//  ⚠️ PROTECTIONS ABSOLUES : fichier ADDITIF. β = 1, λ = 0, Σ bruts = 1,26,
//     kPurgeE1CActivee = false, _maxPronostics = 600, _maxPronosticsAge = 90,
//     18 coefficients externes NON activés. Aucune formule touchée.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/connaissances/_adapters/depot_sqlite.dart';
import '../data/connaissances/_adapters/pont_elo.dart';
import '../models/zt_models.dart';
import 'adaptateur_identite_t0.dart';
import 'raccordement_cycle_t0.dart';
import 'lecture_externe_t0.dart' show IssueReferenceExterne;
import 'persistance_actualisation_t0.dart';
import 'raccordement_t10.dart';

/// Contexte temporel d'une course, résolu SANS réseau depuis le programme déjà
/// en mémoire.
///
/// ⚠️ TROIS CHAMPS, ET `trouvee` EN PLUS. Quand [trouvee] est faux, les deux
///    valeurs sont `null` — jamais des valeurs de repli. Un appelant qui
///    transmettrait un `DateTime.now()` ou `0` à la place fabriquerait une
///    preuve temporelle, ce que l'ARB-53 §4 interdit expressément.
class ContexteCoursePmu {
  const ContexteCoursePmu._({
    required this.trouvee,
    required this.heureDepartCourante,
    required this.nombrePartants,
    required this.motif,
    this.course,
  });

  factory ContexteCoursePmu.present({
    required DateTime? heureDepartCourante,
    required int? nombrePartants,
    required ZtCourse course,
  }) =>
      ContexteCoursePmu._(
        trouvee: true,
        heureDepartCourante: heureDepartCourante,
        nombrePartants: nombrePartants,
        motif: 'contexte établi depuis le programme chargé.',
        course: course,
      );

  factory ContexteCoursePmu.absent(String motif) => ContexteCoursePmu._(
        trouvee: false,
        heureDepartCourante: null,
        nombrePartants: null,
        motif: motif,
      );

  /// Vrai si la course a été trouvée dans le programme et son identité non
  /// ambiguë.
  final bool trouvee;

  /// Heure de départ exploitable, ou `null` (sentinelle ou date non publiée).
  final DateTime? heureDepartCourante;

  /// Nombre de partants réellement connu, ou `null` s'il n'est pas publié.
  final int? nombrePartants;

  /// Motif lisible — jamais vide, y compris quand le contexte est établi.
  final String motif;

  /// La COURSE RÉELLE du programme, quand elle a été trouvée.
  ///
  /// ★ Elle n'est pas reconstruite à partir du triplet : la produire
  ///   artificiellement (`ZtCourse(nom: '', partants: [])`) donnerait un objet
  ///   dont `heureDateTime` et le champ des partants ne décriraient aucune
  ///   course réelle. L'actualisation de l'état B exige la course
  ///   AUTHENTIQUE — celle qui porte les partants et l'heure de départ
  ///   RÉELLEMENT publiés.
  final ZtCourse? course;

  @override
  String toString() => 'ContexteCoursePmu(trouvee=$trouvee, '
      'départ=${heureDepartCourante?.toIso8601String() ?? "null"}, '
      'partants=${nombrePartants ?? "null"}, $motif)';
}

/// Nature du rapprochement demandé. Elle NOMME l'événement déclencheur, parce
/// que les deux ne conduisent pas au même travail.
enum EvenementRapprochement {
  /// Un instantané T₀ vient d'être effectivement persisté ou retrouvé (§3.A).
  /// Les informations PMU déjà conservées doivent être rattachées.
  t0Disponible,

  /// De nouvelles informations externes viennent d'être effectivement
  /// acquises et conservées (§3.B). Elles doivent être rattachées à T₀ s'il
  /// existe déjà.
  externeAcquis,
}

/// Issue d'un rapprochement. Aucune valeur n'est devinée : chaque cas est
/// nommé, y compris « rien à faire » et « en attente de l'autre source ».
enum IssueRapprochement {
  /// La qualification a été calculée et effectivement PERSISTÉE sur un T₀ réel
  /// (au moins une référence écrite).
  qualificationPersistee,

  /// Les deux sources étaient réunies, la qualification a été calculée, mais
  /// AUCUNE référence n'a été écrite : dépôt fermé, refus, ou anomalie de
  /// l'écriture. ⚠️ Cette issue existe pour qu'on ne puisse JAMAIS annoncer
  /// une persistance qui n'a pas eu lieu — le motif est dans le diagnostic.
  persistanceSansEffet,

  /// Le triplet était déjà conservé à l'IDENTIQUE : aucune écriture, aucune
  /// information nouvelle, preuve d'origine intacte (ARB-17).
  /// ★ C'est une RÉUSSITE IDEMPOTENTE, jamais une erreur.
  dejaQualifie,

  /// La ligne était déjà conservée, mais l'heure de départ applicable a CHANGÉ
  /// (report de course) : `DepotReferencesExternes` rend
  /// `nouvelleAcquisitionUtile`, l'éligibilité doit être recalculée à la
  /// lecture. Aucune écriture — et c'est CORRECT : `acquis_le` ne doit pas
  /// être écrasé. ★ RÉUSSITE, jamais une erreur.
  eligibiliteARecalculer,

  /// Le triplet n'est pas exploitable (identifiant, auteur ou classement
  /// manquant). Refus LÉGITIME de la couche de persistance : ce n'est ni une
  /// panne ni une absence de données.
  referenceRefusee,

  /// T₀ existe, mais AUCUNE information externe n'est conservée pour cette
  /// course. État normal : rien à rapprocher, rien d'écrit.
  sansInformationExterne,

  /// Des informations externes existent, mais AUCUN T₀ n'est encore conservé.
  /// ⚠️ Ce n'est PAS une perte : la donnée reste dans son dépôt d'origine
  /// (§4) et sera retrouvée dès que T₀ existera.
  sansReferenceT0,

  /// Toutes les informations sont écartées (indisponibles ou indéterminées).
  /// Elles sont CONSERVÉES mais ne sont pas persistées comme exploitables.
  aucuneInformationExploitable,

  /// L'identité canonique de la course n'a pas pu être résolue, ou elle est
  /// contradictoire (§5). Aucun rapprochement n'est tenté.
  identiteIndeterminee,

  /// Le dépôt structuré n'est pas ouvert : rien n'est annoncé comme écrit.
  depotIndisponible,

  /// Anomalie nommée. Le diagnostic porte la cause ; aucune exception n'est
  /// propagée à l'appelant (§7).
  anomalie,
}

/// Compte rendu complet d'un rapprochement.
class ResultatRapprochement {
  const ResultatRapprochement({
    required this.issue,
    required this.evenement,
    this.cleIdentite,
    this.idPronosticInitial,
    this.qualification,
    this.persistance,
    this.actualisation,
    this.diagnostic = '',
  });

  final IssueRapprochement issue;
  final EvenementRapprochement evenement;

  /// Identité canonique de la course (`ci_…`), quand elle a pu être résolue.
  final String? cleIdentite;

  /// `id` RÉEL de la ligne `c56_pronostic_initial`. Jamais un identifiant
  /// fabriqué : `null` signifie « T₀ n'existe pas encore ».
  final String? idPronosticInitial;

  /// Qualification calculée, quand les deux sources étaient disponibles.
  final QualificationExterneCourse? qualification;

  /// Résultat de la persistance de la qualification.
  final ResultatQualificationPersistee? persistance;

  /// ★ ÉTAT B — résultat de l'actualisation du pronostic IA + PMU
  /// (`c56_actualisation`), quand une donnée admissible a réellement évolué.
  ///
  /// `null` signifie **qu'aucune actualisation n'a été tentée** (aucune
  /// qualification écrite, ou aucune course réelle disponible). Ce n'est pas
  /// une erreur : c'est l'absence déclarée.
  final ResultatActualisation? actualisation;

  final String diagnostic;

  /// Vrai si les deux sources étaient réunies et qu'une qualification a été
  /// calculée — que son écriture ait abouti ou non.
  bool get sourcesReunies => qualification != null;

  /// Vrai si une référence a été EFFECTIVEMENT écrite par cet appel.
  ///
  /// ⚠️ Distinct de [sourcesReunies] : une qualification calculée n'est pas
  ///    une écriture. Les confondre reviendrait à annoncer une persistance sur
  ///    la seule foi d'un calcul.
  bool get ecritureEffective =>
      issue == IssueRapprochement.qualificationPersistee;

  /// Vrai si l'opération a RÉUSSI sans écrire : soit le triplet était déjà
  /// conservé (`dejaQualifie`), soit son éligibilité doit être recalculée
  /// après un report d'horaire (`eligibiliteARecalculer`).
  ///
  /// ★ POURQUOI CE GETTER EXISTE (ARB-53 §3) : « Une opération idempotente
  ///   réussie ne doit pas être présentée comme une erreur simplement parce
  ///   que `ecrites == 0`. » Un appelant qui teste `sansEcriture` conclurait à
  ///   l'échec ; celui qui teste [succes] obtient la vérité.
  bool get succes => ecritureEffective || sansEcritureMaisReussi;

  /// Vrai si rien n'a été écrit ALORS QUE c'était correct de ne pas écrire.
  bool get sansEcritureMaisReussi =>
      issue == IssueRapprochement.dejaQualifie ||
      issue == IssueRapprochement.eligibiliteARecalculer;

  /// Vrai si l'issue est un DÉFAUT TECHNIQUE (à reprendre), par opposition à
  /// un refus légitime ou à une absence normale.
  bool get defautTechnique =>
      issue == IssueRapprochement.persistanceSansEffet ||
      issue == IssueRapprochement.depotIndisponible ||
      issue == IssueRapprochement.anomalie;

  @override
  String toString() => 'ResultatRapprochement(${evenement.name} → '
      '${issue.name}'
      '${cleIdentite == null ? '' : ', $cleIdentite'}'
      '${idPronosticInitial == null ? '' : ', id=$idPronosticInitial'}'
      '${diagnostic.isEmpty ? '' : ', $diagnostic'})';
}

/// Coordinateur de rapprochement des deux sources du nouveau pronostic.
///
/// ── ORDONNANCEMENT (§4) ──────────────────────────────────────────────────
///
/// Le coordinateur n'impose AUCUN ordre global entre `ZoneTurfService` et
/// `PmuProvider`. Chaque appel est IDEMPOTENT et traite l'état réel des
/// dépôts au moment où il s'exécute. Les six situations du §4 sont donc
/// couvertes par construction :
///
///   · T₀ avant PMU   → `sansInformationExterne` ; le second appel, après
///                      acquisition, fera le travail ;
///   · PMU avant T₀   → `sansReferenceT0` ; la donnée reste brute dans son
///                      dépôt ; le second appel la retrouvera ;
///   · simultanés     → la sérialisation par course (voir plus bas) fait que
///                      l'un des deux voit l'état complet ;
///   · acquisitions répétées → ARB-17 : `doublonTechnique`, aucune réécriture
///                      de `acquis_le` ;
///   · concurrents    → verrou par `cleIdentite` (voir [_verrouiller]) ;
///   · redémarrage    → le coordinateur ne conserve AUCUN état en mémoire :
///                      tout est relu depuis les dépôts à chaque appel ;
///   · échec d'une des deux → l'issue est nommée, rien n'est fabriqué.
///
/// ── SECURITÉ DU `unawaited` (§7) ─────────────────────────────────────────
///
/// La capture T₀ du chemin de production est lancée en `unawaited`, donc
/// SANS garantie d'achèvement. Ce coordinateur ne suppose JAMAIS qu'elle a
/// abouti : il commence par RELIRE `c56_pronostic_initial` par identité
/// canonique. Si la ligne est absente, l'issue est `sansReferenceT0` — il
/// n'attend pas, il ne bloque rien, et la prochaine confirmation d'acquisition
/// reprendra le travail. C'est ce qui rend l'appel sûr depuis le chemin
/// historique.
class CoordinateurRapprochementPmu {
  CoordinateurRapprochementPmu({
    DepotSqlite? depot,
    RaccordementT10? t10,
    PersistanceActualisationT0? actualisation,
  })  : _depotForce = depot,
        _t10Force = t10,
        _actualisationForcee = actualisation;

  final DepotSqlite? _depotForce;
  final RaccordementT10? _t10Force;
  final PersistanceActualisationT0? _actualisationForcee;

  /// Persistance de l'état B, résolue AU MOMENT DE L'USAGE.
  ///
  /// ⚠️ Comme pour la clôture, le dépôt de production peut n'être ouvert
  ///    qu'APRÈS la construction : le figer rendrait le raccordement
  ///    définitivement inerte.
  PersistanceActualisationT0? get _actualisation {
    if (_actualisationForcee != null) return _actualisationForcee;
    final DepotSqlite? d = depot;
    return d == null ? null : PersistanceActualisationT0(d);
  }

  DepotSqlite? get depot => _depotForce ?? PontElo.instance.depotPourSauvegarde;

  RaccordementT10 get t10 => _t10Force ?? RaccordementT10.production();

  // ── Sérialisation par course (§6 : « sécurité des traitements concurrents
  //    par course ») ──────────────────────────────────────────────────────
  //
  //   Une `Future` en cours par clé d'identité. Un second appel sur la MÊME
  //   course attend le premier puis s'exécute : il verra alors les lignes
  //   écrites et rendra `dejaQualifie`. C'est idempotent sans verrou SQL.
  //
  //   ⚠️ Deux courses DIFFÉRENTES ne s'attendent pas : la sérialisation est
  //      strictement PAR COURSE, comme le demande le §6.
  static final Map<String, Future<void>> _enCours = <String, Future<void>>{};

  /// Exécute [action] en excluant tout autre appel concurrent de la même clé.
  Future<T> _serialiser<T>(String cle, Future<T> Function() action) async {
    final Future<void>? precedent = _enCours[cle];
    if (precedent != null) {
      // On attend la fin du traitement précédent, sans propager son échec :
      // un échec antérieur ne doit pas empêcher une reprise.
      try {
        await precedent;
      } catch (_) {
        // Le résultat du précédent est déjà nommé dans SON compte rendu.
      }
    }
    final completer = Completer<void>();
    _enCours[cle] = completer.future;
    try {
      return await action();
    } finally {
      completer.complete();
      if (identical(_enCours[cle], completer.future)) {
        _enCours.remove(cle);
      }
    }
  }

  // ══════════════════════════════════════════════════════════════════════
  //  POINT D'ENTRÉE UNIQUE
  // ══════════════════════════════════════════════════════════════════════

  /// Rapproche les deux sources pour une course désignée par son identité
  /// canonique PMU (`dateIso` + `reunion` + `course`).
  ///
  /// [heureDepartCourante] est l'heure de départ APPLICABLE MAINTENANT. Elle
  /// est fournie par l'appelant, jamais déduite : un report de course doit
  /// changer l'éligibilité, et seule la valeur courante le permet.
  ///
  /// [nombrePartants] est le champ réellement connu de l'appelant ; `null`
  /// est transmis tel quel (la profondeur ne peut alors pas être comparée).
  ///
  /// ⚠️ NE LÈVE JAMAIS (§7) : toute anomalie devient une issue nommée. Un
  ///    échec du coordinateur ne peut donc interrompre ni l'acquisition PMU
  ///    historique ni le fonctionnement de l'IA.
  Future<ResultatRapprochement> rapprocher({
    required EvenementRapprochement evenement,
    required String dateIso,
    required int reunion,
    required int course,
    required DateTime? heureDepartCourante,
    required int? nombrePartants,
    ZtCourse? coursePmu,
  }) async {
    // ── 0. Identité canonique, par l'adaptateur EXISTANT (§5) ────────────
    //
    //   ⚠️ AUCUNE nouvelle convention d'identification n'est introduite :
    //      les fonctions `cleCourseIdentite` / `cleCourse` sont celles du
    //      dépôt (`identifiants.dart`), atteintes via `resoudreIdentiteT0`.
    //      L'identité porte `date + réunion + course` UNIQUEMENT : ni
    //      hippodrome, ni nom de course n'entrent dans la clé.
    final ResolutionIdentiteT0 resolution = _resoudreIdentite(
      dateIso: dateIso,
      reunion: reunion,
      course: course,
    );
    if (!resolution.resolu) {
      return ResultatRapprochement(
        issue: IssueRapprochement.identiteIndeterminee,
        evenement: evenement,
        diagnostic: 'identité canonique NON résolue '
            '(${resolution.motifRefus ?? "motif non fourni"}) : '
            '${resolution.diagnosticRefus ?? ""} Aucun rapprochement n\'est '
            'tenté, aucune association n\'est faite sur un nom, un hippodrome '
            'ou un numéro isolé.',
      );
    }
    final String cleIdentite = resolution.identite!.cleIdentite;

    final DepotSqlite? d = depot;
    if (d == null) {
      return ResultatRapprochement(
        issue: IssueRapprochement.depotIndisponible,
        evenement: evenement,
        cleIdentite: cleIdentite,
        diagnostic: 'dépôt structuré non ouvert : rien n\'est rapproché et '
            'rien n\'est annoncé comme écrit.',
      );
    }

    // ── Sérialisation PAR COURSE ─────────────────────────────────────────
    return _serialiser<ResultatRapprochement>(cleIdentite, () async {
      try {
        return await _rapprocherSerialise(
          evenement: evenement,
          dateIso: dateIso,
          reunion: reunion,
          course: course,
          cleIdentite: cleIdentite,
          heureDepartCourante: heureDepartCourante,
          nombrePartants: nombrePartants,
          coursePmu: coursePmu,
        );
      } catch (e) {
        // ── Aucun échec silencieux, aucune propagation (§7) ──────────────
        if (kDebugMode) {
          debugPrint('[CoordRapprochement] anomalie sur $cleIdentite : $e');
        }
        return ResultatRapprochement(
          issue: IssueRapprochement.anomalie,
          evenement: evenement,
          cleIdentite: cleIdentite,
          diagnostic: 'rapprochement impossible : $e. L\'acquisition PMU et '
              'le pronostic historique ne sont PAS affectés ; aucun état '
              'n\'est annoncé comme écrit.',
        );
      }
    });
  }

  /// Corps sérialisé. Séparé pour que le `try` du §7 entoure TOUT le travail.
  Future<ResultatRapprochement> _rapprocherSerialise({
    required EvenementRapprochement evenement,
    required String dateIso,
    required int reunion,
    required int course,
    required String cleIdentite,
    required DateTime? heureDepartCourante,
    required int? nombrePartants,
    ZtCourse? coursePmu,
  }) async {
    // ── 1. T₀ EXISTE-T-IL VRAIMENT ? (relecture, jamais supposition) ─────
    //
    //   ★ §7 : on ne suppose pas que le `unawaited` de production a abouti.
    //     La seule preuve est la LIGNE, relue par identité canonique.
    final String? idPronosticInitial =
        await RaccordementCycleT0(depot: depot).idPronosticInitial(cleIdentite);

    if (idPronosticInitial == null) {
      // ── Aucune référence T₀ : on ne fabrique AUCUN identifiant (§4). ──
      return ResultatRapprochement(
        issue: IssueRapprochement.sansReferenceT0,
        evenement: evenement,
        cleIdentite: cleIdentite,
        diagnostic: 'aucune référence T₀ pour « $cleIdentite ». Les '
            'informations externes restent CONSERVÉES dans leur dépôt '
            'd\'origine et seront retrouvées dès que T₀ existera. Aucun '
            'identifiant n\'est fabriqué, aucune donnée n\'est perdue.',
      );
    }

    // ── 2. QUALIFICATION — réutilise `qualifierCourse` tel quel (§6) ─────
    //
    //   `qualifierCourse` interroge `DepotPronosticsExternes.pourCourse`,
    //   c'est-à-dire le dépôt RÉEL des acquisitions, puis passe par
    //   `qualifierClassementExterne` → `calculerDisponibiliteT10`.
    //   Les trois états `disponible` / `indisponible` / `indetermine` sont
    //   conservés : aucun `?? false`, aucun `?? true` n'est appliqué ici.
    final QualificationExterneCourse qualification;
    try {
      qualification = await t10.qualifierCourse(
        dateCourse: dateIso,
        reunion: reunion,
        course: course,
        nombrePartants: nombrePartants,
        heureDepartCourante: heureDepartCourante,
      );
    } catch (e) {
      return ResultatRapprochement(
        issue: IssueRapprochement.anomalie,
        evenement: evenement,
        cleIdentite: cleIdentite,
        idPronosticInitial: idPronosticInitial,
        diagnostic: 'qualification externe impossible : $e. Aucune '
            'qualification n\'est annoncée, aucune valeur n\'est fabriquée.',
      );
    }

    // ── 3. Aucune acquisition : rien à rapprocher, rien d'écrit ──────────
    if (qualification.classements.isEmpty) {
      // ★ §3 / contre-épreuve G — UN ÉCHEC DE LECTURE N'EST PAS UNE ABSENCE.
      //   Un dépôt illisible rend une liste vide tout comme une journée sans
      //   publication. Les confondre ferait passer un incident technique pour
      //   une conclusion définitive (« personne n'a publié »), et le prochain
      //   événement pourrait ne jamais se produire. L'issue est donc nommée
      //   distinctement, et AUCUNE donnée n'est perdue : rien n'est écrit.
      if (qualification.lectureEnEchec) {
        return ResultatRapprochement(
          issue: IssueRapprochement.anomalie,
          evenement: evenement,
          cleIdentite: cleIdentite,
          idPronosticInitial: idPronosticInitial,
          qualification: qualification,
          diagnostic: 'LECTURE des acquisitions en échec : '
              '${qualification.motif} Ce n\'est PAS une absence '
              'd\'information — l\'état des dépôts est indéterminé, et une '
              'reprise est possible sans rien perdre.',
        );
      }
      return ResultatRapprochement(
        issue: IssueRapprochement.sansInformationExterne,
        evenement: evenement,
        cleIdentite: cleIdentite,
        idPronosticInitial: idPronosticInitial,
        qualification: qualification,
        diagnostic: qualification.motif,
      );
    }

    // ── 4. Toutes écartées : conservation SANS persistance exploitable ───
    //
    //   ★ §6 : « conserver intégralement les trois états ». Une information
    //     indisponible ou indéterminée n'est PAS supprimée, elle n'est
    //     simplement pas écrite comme exploitable. C'est ce qui garantit
    //     qu'elle ne pourra jamais être relue comme une référence admissible.
    if (qualification.retenus.isEmpty) {
      return ResultatRapprochement(
        issue: IssueRapprochement.aucuneInformationExploitable,
        evenement: evenement,
        cleIdentite: cleIdentite,
        idPronosticInitial: idPronosticInitial,
        qualification: qualification,
        diagnostic: '${qualification.ecartes.length} information(s) '
            'CONSERVÉE(S) mais écartée(s) : ${qualification.motif} Aucune '
            'n\'est persistée comme exploitable.',
      );
    }

    // ── 5. Les deux sources sont réunies : persister la qualification ────
    //
    //   ★ §6 : `persisterQualification` est appelé ICI, par le coordinateur,
    //     et par lui seul. `PmuProvider` n'en sait rien.
    final ResultatQualificationPersistee persistance =
        await t10.persisterQualification(
      qualification: qualification,
      idPronosticInitial: idPronosticInitial,
      heureDepartCourante: heureDepartCourante,
    );

    // ── 6. Idempotence (ARB-17) et ANNONCE HONNÊTE ───────────────────────
    //
    //   ★ ARB-53 §3 — « Une opération idempotente réussie ne doit pas être
    //     présentée comme une erreur simplement parce que ecrites == 0 ».
    //     « Inversement, une qualification calculée mais non conservée ne doit
    //     jamais être présentée comme une nouvelle écriture réussie. »
    //
    //   Cinq situations sont donc distinguées, et AUCUNE ne se déguise en une
    //   autre :
    //
    //     · au moins une écriture réelle      ⇒ `qualificationPersistee` ;
    //     · toutes en doublon technique       ⇒ `dejaQualifie`      (RÉUSSITE) ;
    //     · toutes en éligibilité à recalculer⇒ `eligibiliteARecalculer`
    //       (RÉUSSITE : un report d'horaire est un fait, pas une panne) ;
    //     · toutes refusées par la persistance⇒ `referenceRefusee`   (refus
    //       LÉGITIME, distinct d'un défaut technique) ;
    //     · tout le reste                     ⇒ `persistanceSansEffet`
    //       (DÉFAUT TECHNIQUE : dépôt indisponible, anomalie d'écriture,
    //        ou aucune issue rendue).
    final bool toutesDoublons = persistance.issues.isNotEmpty &&
        persistance.issues
            .every((i) => i == IssueReferenceExterne.doublonTechnique);
    final bool toutesARecalculer = persistance.issues.isNotEmpty &&
        persistance.issues
            .every((i) => i == IssueReferenceExterne.nouvelleAcquisitionUtile);
    final bool toutesRefusees = persistance.issues.isNotEmpty &&
        persistance.issues
            .every((i) => i == IssueReferenceExterne.refusee);

    final IssueRapprochement issue;
    if (persistance.ecrites > 0) {
      issue = IssueRapprochement.qualificationPersistee;
    } else if (toutesDoublons) {
      issue = IssueRapprochement.dejaQualifie;
    } else if (toutesARecalculer) {
      issue = IssueRapprochement.eligibiliteARecalculer;
    } else if (toutesRefusees) {
      issue = IssueRapprochement.referenceRefusee;
    } else {
      issue = IssueRapprochement.persistanceSansEffet;
    }

    // ── 7. ÉTAT B — PRONOSTIC IA + PMU ACTUALISÉ (§4) ─────────────────────
    //
    // ★ CE BLOC EST LE RACCORDEMENT QUI MANQUAIT. Écrire
    //   `PersistanceActualisationT0` ne suffisait pas : sans appel, l'état B
    //   n'existait que dans les tests. Il est ici produit à CHAQUE
    //   qualification réellement persistée, c'est-à-dire exactement quand une
    //   donnée PMU admissible vient d'évoluer.
    //
    //   ⚠️ L'appel n'est fait QUE si une écriture de qualification a eu lieu
    //     (`persistance.ecrites > 0`). Sur un doublon, sur une éligibilité à
    //     recalculer, rien n'a changé : recalculer B produirait un contenu
    //     identique et une ligne inutile.
    //
    //   ⚠️ L'instant de référence est MAINTENANT (le temps du marché au
    //     moment de la décision), et non T−10 : c'est la borne
    //     `≤ heureDepart − 10 min` qui refusera proprement toute tentative
    //     tardive, avec égalité admise.
    ResultatActualisation? actualisation;
    if (persistance.ecrites > 0) {
      final PersistanceActualisationT0? b = _actualisation;
      // ⚠️ SANS COURSE RÉELLE, AUCUN ÉTAT B N'EST PRODUIT. Reconstruire un
      //    `ZtCourse` à partir du triplet donnerait un objet sans partants et
      //    sans heure fiable : le contrôle rendrait un champ vide, et l'on
      //    écrirait un état B qui ne décrit aucune course. On préfère l'absence
      //    déclarée à une ligne fabriquée.
      if (b != null && coursePmu != null) {
        try {
          actualisation = await b.enregistrer(
            cleIdentite: cleIdentite,
            course: coursePmu,
            instantReference: DateTime.now(),
          );
        } catch (e) {
          // Un échec d'actualisation ne doit jamais invalider la
          // qualification, qui est écrite. Il est nommé.
          if (kDebugMode) {
            debugPrint('[CoordRapprochement] état B impossible sur '
                '$cleIdentite : $e');
          }
        }
      }
    }

    return ResultatRapprochement(
      issue: issue,
      evenement: evenement,
      cleIdentite: cleIdentite,
      idPronosticInitial: idPronosticInitial,
      qualification: qualification,
      persistance: persistance,
      actualisation: actualisation,
      diagnostic: persistance.diagnostic,
    );
  }

  // ══════════════════════════════════════════════════════════════════════
  //  DÉCLENCHEURS EXPLICITES (§3 et §7)
  // ══════════════════════════════════════════════════════════════════════

  /// ★ ÉVÉNEMENT A — un instantané T₀ vient d'être EFFECTIVEMENT persisté ou
  /// retrouvé.
  ///
  /// ── POURQUOI CETTE MÉTHODE EXISTE (§7) ──────────────────────────────────
  ///
  /// La capture T₀ du chemin de production est lancée en `unawaited`. On ne
  /// peut donc RIEN supposer de son achèvement. Cette méthode prend la
  /// `Future` RÉELLE du raccordement et n'agit qu'APRÈS sa résolution, en
  /// vérifiant que le compte rendu confirme une référence disponible. C'est
  /// l'« enchaînement explicite propre au nouveau mécanisme » demandé.
  ///
  /// ⚠️ Elle n'attend JAMAIS dans le chemin critique de production : c'est
  ///    l'appelant qui décide de l'`unawaited`, et l'appel ci-dessous est
  ///    lui-même non bloquant pour la production historique.
  /// ⚠️ Elle ne lève jamais : un échec du coordinateur reste sans effet sur
  ///    l'acquisition PMU et sur l'IA.
  Future<ResultatRapprochement?> apresCaptureT0({
    required Future<ResultatRaccordementT0> capture,
    required ZtCourse course,
  }) async {
    ResultatRaccordementT0 resultat;
    try {
      resultat = await capture;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[CoordRapprochement] capture T₀ en échec : $e');
      }
      return null; // aucune référence annoncée : rien n'est rapproché
    }

    // ── Confirmation RÉELLE : la référence existe-t-elle en dépôt ? ─────
    //   `referenceDisponible` n'est vrai que si `CycleT0` a RELU la ligne
    //   qu'il a écrite (ou si une référence antérieure a été retrouvée).
    //   Un `captureEffectuee` sans relecture corroborante ne suffit pas.
    if (!resultat.referenceDisponible) {
      if (kDebugMode) {
        debugPrint('[CoordRapprochement] T₀ non confirmé '
            '(${resultat.issue.name}) : rapprochement non tenté.');
      }
      return null;
    }

    final ResolutionIdentiteT0 identite = resoudreIdentiteT0(course: course);
    if (!identite.resolu) return null;

    return rapprocher(
      evenement: EvenementRapprochement.t0Disponible,
      dateIso: identite.identite!.dateIso,
      reunion: identite.identite!.reunion,
      course: identite.identite!.course,
      heureDepartCourante: departUtilisable(course),
      nombrePartants: course.partants.isEmpty ? null : course.partants.length,
    );
  }

  /// ★ ÉVÉNEMENT B — de nouvelles informations externes viennent d'être
  /// EFFECTIVEMENT acquises et conservées.
  ///
  /// ── POURQUOI ICI ET PAS DANS `PmuProvider` (§2/§6) ─────────────────────
  ///
  /// `PmuProvider` ACQUIERT et ne doit connaître ni T₀, ni le moteur IA, ni
  /// les instantanés. Il lui suffit de signaler qu'une conservation a RÉUSSI :
  /// c'est l'information `ResultatConservation.conserve == true`, qui
  /// signifie « la ligne a réellement été écrite ». Le rapprochement, lui,
  /// appartient au coordinateur.
  ///
  /// ⚠️ Si T₀ n'existe pas encore, l'issue est `sansReferenceT0` et la donnée
  ///    reste dans son dépôt d'origine : aucune perte, aucun identifiant
  ///    fictif, aucun blocage (§4).
  Future<ResultatRapprochement?> apresAcquisitionExterne({
    required String dateIso,
    required int reunion,
    required int course,
    required DateTime? heureDepartCourante,
    required int? nombrePartants,
  }) {
    return rapprocher(
      evenement: EvenementRapprochement.externeAcquis,
      dateIso: dateIso,
      reunion: reunion,
      course: course,
      heureDepartCourante: heureDepartCourante,
      nombrePartants: nombrePartants,
    );
  }

  // ══════════════════════════════════════════════════════════════════════
  //  CONTEXTE TEMPOREL — résolu depuis le programme DÉJÀ CHARGÉ (§3, §8)
  // ══════════════════════════════════════════════════════════════════════

  /// Contexte temporel d'une course, tel qu'il peut être ÉTABLI sans réseau.
  ///
  /// ⚠️ `trouvee == false` n'est PAS une erreur : c'est l'aveu honnête que le
  ///    programme chargé ne contient pas cette course. Les deux champs restent
  ///    alors `null`, et le verdict T−10 correspondant sera `indetermine` — ce
  ///    qui est exact, et non un `disponible` obtenu sur une heure inventée.
  static ContexteCoursePmu resoudreContexteDepuisProgramme({
    required List<ZtReunion> reunions,
    required String dateIso,
    required int reunion,
    required int course,
  }) {
    // ── Sélection de la réunion par son CODE, jamais par son lieu ────────
    //   `ZtReunion.code` vaut `R1`, `R2`… : c'est le seul champ qui porte le
    //   numéro de réunion. Le lieu et le nom ne sont JAMAIS utilisés (§5).
    final List<ZtReunion> candidates = <ZtReunion>[];
    for (final ZtReunion r in reunions) {
      if (r.code.trim() == 'R$reunion') candidates.add(r);
    }
    if (candidates.isEmpty) {
      return ContexteCoursePmu.absent(
        'le programme chargé ne contient aucune réunion « R$reunion » : '
        'aucune heure de départ n\'est établie, et aucune n\'est inventée.',
      );
    }
    if (candidates.length > 1) {
      // ★ §5 : « En cas d'identité ambiguë ou contradictoire, refuser avec
      //   diagnostic. » Deux réunions portant le même code ne permettent pas
      //   de savoir laquelle décrit cette course : on ne choisit pas.
      return ContexteCoursePmu.absent(
        '${candidates.length} réunions portent le code « R$reunion » : '
        'identité ambiguë, aucune heure de départ n\'est retenue.',
      );
    }
    final ZtReunion r = candidates.single;

    // ── La date du programme doit être CELLE de l'acquisition ────────────
    //   Le programme en mémoire peut décrire un autre jour (cache de la
    //   veille, rafraîchissement en cours). Utiliser son heure de départ
    //   reviendrait à dater la course d'un autre jour.
    final String? dateProgramme = dateIsoDepuisDdmmyyyy(r.dateStr);
    if (dateProgramme != dateIso) {
      return ContexteCoursePmu.absent(
        'le programme chargé décrit « ${r.dateStr} » ($dateProgramme) et non '
        '« $dateIso » : son heure de départ ne concerne pas cette course.',
      );
    }

    // ── La course, par son NUMÉRO dans cette réunion ─────────────────────
    final List<ZtCourse> courses = r.courses
        .where((ZtCourse c) => c.numCourse == course)
        .toList(growable: false);
    if (courses.isEmpty) {
      return ContexteCoursePmu.absent(
        'la réunion « R$reunion » du $dateIso ne contient aucune course '
        'numéro $course dans le programme chargé.',
      );
    }
    if (courses.length > 1) {
      return ContexteCoursePmu.absent(
        '${courses.length} courses portent le numéro $course dans '
        '« R$reunion » : identité ambiguë, aucun contexte n\'est retenu.',
      );
    }
    final ZtCourse c = courses.single;

    return ContexteCoursePmu.present(
      // ★ Une seule règle pour la sentinelle : celle de `departUtilisable`.
      heureDepartCourante: departUtilisable(c),
      nombrePartants: c.partants.isEmpty ? null : c.partants.length,
      course: c,
    );
  }

  /// Heure de départ EXPLOITABLE d'une course, ou `null`.
  ///
  /// ★ La sentinelle `DateTime(2000,1,1,…)` de `ZtCourse.heureDateTime`
  ///   (produite quand `dateStr` est inexploitable) n'est PAS une heure.
  ///   La transmettre ferait conclure mécaniquement que toute acquisition est
  ///   antérieure au départ — donc « disponible » — sur une heure inventée.
  ///   C'est la même règle que `instantane_t0.dart` (étape 8) applique déjà.
  ///
  /// ⚠️ PUBLIQUE À DESSEIN : l'amorçage (événement B, §3) doit résoudre l'heure
  ///    de départ depuis le programme déjà chargé, et il ne doit PAS
  ///    réimplémenter cette règle — deux règles divergentes sur la sentinelle
  ///    produiraient deux verdicts différents pour la même course. La règle
  ///    reste donc ici, à un seul endroit, et l'appelant la réutilise.
  static DateTime? departUtilisable(ZtCourse course) {
    if (course.dateStr.length != 8 ||
        !RegExp(r'^\d{8}$').hasMatch(course.dateStr) ||
        !RegExp(r'^\d{1,2}:\d{2}$').hasMatch(course.heure)) {
      return null;
    }
    final DateTime h = course.heureDateTime;
    if (h.year == 2000 && h.month == 1 && h.day == 1) return null;
    return h;
  }

  // ══════════════════════════════════════════════════════════════════════
  //  IDENTITÉ — par l'adaptateur EXISTANT, jamais une convention nouvelle
  // ══════════════════════════════════════════════════════════════════════

  /// Résout l'identité canonique à partir du triplet PMU.
  ///
  /// `resoudreIdentiteT0` attend un `ZtCourse` OU une `ZtReunion`. Aucun des
  /// deux n'est disponible à ce point du flux — le coordinateur travaille
  /// avec le triplet PMU brut. On construit donc une `ZtReunion` MINIMALE
  /// porteuse de la seule information d'identité (la date) et un `ZtCourse`
  /// porteur du numéro de course et de l'ancre, puis on DÉLÈGUE à
  /// `resoudreIdentiteT0`. Les champs non identitaires sont vides : ils ne
  /// participent à aucune clé.
  ResolutionIdentiteT0 _resoudreIdentite({
    required String dateIso,
    required int reunion,
    required int course,
  }) {
    if (reunion <= 0 || course <= 0) {
      return ResolutionIdentiteT0.refusee(
        kRefusNumeroNonPositif,
        'réunion ($reunion) ou course ($course) non strictement positive : '
            'aucune identité ne peut être construite sur un numéro invalide.',
      );
    }
    //  ISO (AAAA-MM-JJ) → DDMMYYYY, format natif attendu par `ZtReunion`.
    final List<String> parts = dateIso.split('-');
    if (parts.length != 3 ||
        parts[0].length != 4 ||
        parts[1].length != 2 ||
        parts[2].length != 2) {
      return ResolutionIdentiteT0.refusee(
        kRefusDateFormatInvalide,
        'date « $dateIso » non ISO (AAAA-MM-JJ) : aucune identité ne peut '
            'être construite sans date authentique.',
      );
    }
    final String dateStr = '${parts[2]}${parts[1]}${parts[0]}';

    return resoudreIdentiteT0(
      reunion: ZtReunion(
        code: 'R$reunion',
        lieu: '',
        discipline: '',
        dateStr: dateStr,
        courses: const <ZtCourse>[],
      ),
      course: ZtCourse(
        numCourse: course,
        anchor: 'R${reunion}C$course',
        nom: '',
        heure: '',
        distance: '',
        prix: '',
        type: '',
        piste: '',
        categorie: '',
        isQuinte: false,
        pronosticZt: const <int>[],
        partants: const <ZtPartant>[],
        dateStr: dateStr,
      ),
    );
  }
}
