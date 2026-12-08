// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 2 / É2 — L2-2.16
//  CYCLE APPLICATIF T₀ — ORCHESTRATION DE LA CAPTURE AUTHENTIQUE
//
//  ── LE CONSTAT QUI A RENDU CE FICHIER NÉCESSAIRE, ET IL FAUT LE DIRE ─────
//
//  Mesuré dans ce tour : `grep -rn "PersistanceT0" lib/` ne rend QUE la
//  définition de la classe, dans `persistance_t0.dart` lui-même. Aucun code
//  de production ne l'appelle.
//
//  Autrement dit, à la fin de l'étape 4, le cycle T₀ existait en PIÈCES
//  DÉTACHÉES : le moteur savait produire un instantané
//  (`analyserCourseAvecBruts`), le service savait l'écrire de façon
//  transactionnelle (`PersistanceT0.capturer`), mais RIEN ne les enchaînait.
//  L'exigence L2-2.16 ne demande pas une pièce de plus : elle demande que le
//  CYCLE soit exercé. Sans ce fichier, il ne pouvait pas l'être.
//
//  ── CE QUE CE FICHIER FAIT, ET CE QU'IL NE FAIT PAS ─────────────────────
//
//  IL FAIT le raccordement, et rien de plus :
//    • il prend une course, une instance de dépôt et un instant T₀ ;
//    • il appelle la méthode sœur du moteur pour produire la capture ;
//    • il persiste l'instantané par le service transactionnel existant ;
//    • il rend un compte rendu qui DISTINGUE les issues.
//
//  IL NE FAIT PAS :
//    • aucun affichage, aucune fenêtre, aucun onglet — c'est le LOT 3, et il
//      n'est pas engagé ;
//    • aucune modification des six appelants historiques : ce service est un
//      NOUVEAU point d'entrée, il ne remplace aucun site d'appel existant ;
//    • aucun apprentissage, aucun recalcul de poids, aucun seuil, aucun ELO,
//      aucune écriture dans les tables historiques : il n'appelle aucun
//      service d'apprentissage (vérifié par recensement : les seuls imports
//      sont le dépôt, le modèle et le moteur) ;
//    • aucune actualisation du premier instantané : `c56_actualisation` n'est
//      pas écrite ici. Une « actualisation » ultérieure est une SECONDE
//      capture, qui est refusée comme divergence — c'est la mesure de
//      L2-2.16, et elle est faite par le test, pas par ce service.
//
//  ⚠️ PROTECTIONS ABSOLUES : fichier ADDITIF. Aucune formule, aucun poids,
//     aucun seuil, aucun critère n'est touché. β = 1, λ = 0, Σ = 1,26,
//     `kPurgeE1CActivee = false`, `_maxPronostics = 600`,
//     `_maxPronosticsAge = 90` : inchangés.
// ═══════════════════════════════════════════════════════════════════════════

import '../data/connaissances/_adapters/depot_sqlite.dart';
import '../models/zt_models.dart';
import 'ia_pronostic_engine.dart';
import 'ia_memory_models.dart';
import 'instantane_t0.dart';
import 'persistance_t0.dart';

/// Issue d'un cycle T₀ complet. Ce n'est PAS un booléen, pour la même raison
/// que [StatutCaptureT0] : « capturé », « déjà capturé » et « refusé » sont
/// trois issues distinctes, et deux d'entre elles ont des conséquences
/// opposées sur ce que l'application peut afficher.
enum IssueCycleT0 {
  /// L'instantané a été produit ET écrit par cet appel.
  captureEcrite,

  /// L'instantané existait déjà à l'identique : rien n'a été écrit, l'original
  /// reste la référence. Ce n'est PAS un échec.
  captureDejaPresente,

  /// Même identité, contenu DIFFÉRENT : la première capture est conservée,
  /// la seconde est refusée. Ce n'est pas un échec technique, c'est le
  /// comportement exigé par l'immuabilité.
  captureAnterieureConservee,

  /// Une capture a été écrite, mais l'instantané relu ne correspond pas à
  /// celui qui a été produit : anomalie grave, signalée explicitement.
  incoherenceApresEcriture,

  /// Aucune capture : la course n'est pas identifiable de façon déterministe
  /// (ou n'a pas de partant). Le pronostic, lui, a bien été rendu.
  sansCapture,
}

/// Compte rendu d'un cycle. Chaque champ est renseigné ou nul, jamais deviné.
class ResultatCycleT0 {
  final IssueCycleT0 issue;

  /// Les partants classés — TOUJOURS rendus, même sans capture : refuser la
  /// capture ne doit jamais priver l'appelant de son pronostic.
  final List<ZtPartant> partants;

  /// L'instantané concerné, tel que produit par le moteur. `null` seulement
  /// pour [IssueCycleT0.sansCapture].
  final InstantaneT0? instantane;

  /// L'instantané tel que RELU depuis la base après écriture. `null` si rien
  /// n'a été écrit, ou si la relecture n'a pas été possible.
  final InstantaneT0? instantaneRelu;

  /// Compte rendu du service de persistance. `null` si aucune persistance
  /// n'a été tentée (cas [IssueCycleT0.sansCapture]).
  final ResultatCaptureT0? persistance;

  /// Motif du refus de capture, lorsque [issue] vaut
  /// [IssueCycleT0.sansCapture].
  final String? motifSansCapture;

  /// Diagnostic lisible du refus ou de l'anomalie. `null` en cas nominal.
  final String? diagnostic;

  const ResultatCycleT0({
    required this.issue,
    required this.partants,
    this.instantane,
    this.instantaneRelu,
    this.persistance,
    this.motifSansCapture,
    this.diagnostic,
  });

  /// Vrai UNIQUEMENT si cet appel a réellement écrit un nouvel instantané.
  bool get aEcrit => issue == IssueCycleT0.captureEcrite;

  /// Vrai si une référence T₀ existe en base à l'issue de ce cycle — qu'elle
  /// vienne de cet appel ou d'un précédent.
  bool get referenceDisponible =>
      issue == IssueCycleT0.captureEcrite ||
      issue == IssueCycleT0.captureDejaPresente ||
      issue == IssueCycleT0.captureAnterieureConservee;

  @override
  String toString() => 'ResultatCycleT0(${issue.name}, '
      'id=${instantane?.id ?? "—"}, '
      'partants=${partants.length}'
      '${motifSansCapture == null ? '' : ', motif=$motifSansCapture'}'
      '${diagnostic == null ? '' : ', diag=$diagnostic'})';
}

/// Orchestrateur du cycle T₀.
///
/// Une instance porte un dépôt : c'est ce qui permet de l'ouvrir, de le
/// fermer et de le rouvrir dans un test de redémarrage, sans état statique
/// caché.
class CycleT0 {
  final DepotSqlite depot;
  final PersistanceT0 _persistance;

  CycleT0(this.depot) : _persistance = PersistanceT0(depot);

  /// Exécute le cycle complet pour une course.
  ///
  /// Ordre STRICT, et il n'est pas interchangeable :
  ///   1. production du pronostic et de la capture par le moteur (une seule
  ///      passe, cf. `analyserCourseAvecBruts` qui appelle `analyserCourse`) ;
  ///   2. persistance transactionnelle de l'instantané, si capture il y a ;
  ///   3. relecture depuis la base et confrontation à ce qui a été produit.
  ///
  /// L'étape 3 n'est pas décorative : c'est elle qui empêche d'annoncer une
  /// capture réussie sur la seule foi du code qui l'a écrite.
  ///
  /// ⚠️ CETTE MÉTHODE PRODUIT SON PROPRE PRONOSTIC. Elle est le point d'entrée
  ///    AUTONOME (tests, outils), pas le point d'entrée du raccordement
  ///    applicatif. Le raccordement, lui, doit capturer le pronostic que la
  ///    production vient de rendre : il utilise [capturerDepuisPartants].
  Future<ResultatCycleT0> executer(
    ZtCourse course, {
    IaPoidsAdaptatifs? poidsOverride,
    DateTime? instantT0,
  }) async {
    // ── 1. Production + capture ────────────────────────────────────────────
    final capture = IaPronosticEngine.analyserCourseAvecBruts(
      course,
      poidsOverride: poidsOverride,
      instantT0: instantT0,
    );
    return _finaliser(course, capture);
  }

  /// ══════════════════════════════════════════════════════════════════════
  ///  CYCLE SANS SECONDE ANALYSE — RACCORDEMENT APPLICATIF (É5, §2)
  /// ══════════════════════════════════════════════════════════════════════
  ///
  /// [partants] sont les partants que la PRODUCTION a réellement rendus (ceux
  /// d'`analyserCourse`, tels quels). La capture est construite À PARTIR
  /// D'EUX par `IaPronosticEngine.capturerDepuisPartants`, qui ne relance
  /// AUCUNE analyse : ni ELO, ni `CoteTrackerService`, ni diagnostic de
  /// discipline, ni tri.
  ///
  /// ★ POURQUOI C'EST LA SEULE FORME ACCEPTABLE POUR UN RACCORDEMENT.
  ///   `executer` produit son propre pronostic. Si le raccordement l'appelait
  ///   après que la production a rendu le sien, l'instantané décrirait une
  ///   SECONDE analyse — deux appels successifs pouvant différer (mouvements
  ///   de cotes, ELO répliqué, discipline). L'instantané ne serait alors plus
  ///   la référence du pronostic AFFICHÉ. C'est précisément ce que la consigne
  ///   interdit sous le nom d'« instantané fictif ».
  Future<ResultatCycleT0> capturerDepuisPartants(
    ZtCourse course,
    List<ZtPartant> partants, {
    IaPoidsAdaptatifs? poidsOverride,
    DateTime? instantT0,
  }) async {
    final capture = IaPronosticEngine.capturerDepuisPartants(
      course,
      partants,
      poidsOverride: poidsOverride,
      instantT0: instantT0,
    );
    return _finaliser(course, capture);
  }

  /// Étapes 2 et 3 du cycle : persistance puis relecture de corroboration.
  /// Partagé par [executer] et [capturerDepuisPartants] — la persistance n'est
  /// écrite qu'UNE fois, elle non plus n'est pas dupliquée.
  Future<ResultatCycleT0> _finaliser(
    ZtCourse course,
    CaptureT0 capture,
  ) async {
    if (!capture.capturee) {
      return ResultatCycleT0(
        issue: IssueCycleT0.sansCapture,
        partants: capture.partants,
        motifSansCapture: capture.motifSansCapture,
        diagnostic: capture.diagnosticSansCapture,
      );
    }

    final instantane = capture.instantane!;

    // ── 2. Persistance ─────────────────────────────────────────────────────
    final persistance = await _persistance.capturer(instantane);

    switch (persistance.statut) {
      case StatutCaptureT0.refuse:
        // Le service a refusé : on ne prétend RIEN avoir écrit.
        return ResultatCycleT0(
          issue: IssueCycleT0.sansCapture,
          partants: capture.partants,
          instantane: instantane,
          persistance: persistance,
          diagnostic: persistance.diagnostic,
        );

      case StatutCaptureT0.dejaPresent:
        return ResultatCycleT0(
          issue: IssueCycleT0.captureDejaPresente,
          partants: capture.partants,
          instantane: instantane,
          persistance: persistance,
          diagnostic: persistance.diagnostic,
        );

      case StatutCaptureT0.divergenceIdentite:
      case StatutCaptureT0.empreinteDejaUtilisee:
        return ResultatCycleT0(
          issue: IssueCycleT0.captureAnterieureConservee,
          partants: capture.partants,
          instantane: instantane,
          persistance: persistance,
          diagnostic: persistance.diagnostic,
        );

      case StatutCaptureT0.insere:
        // ── 3. Relecture et confrontation ─────────────────────────────────
        final relu = await _persistance.relire(instantane.cleIdentite);

        // ⚠️ CONTRÔLE : ce qui est en base doit être CE QUI A ÉTÉ PRODUIT.
        //    Un écart signale une anomalie d'écriture ou une corruption ; il
        //    est nommé, jamais absorbé.
        if (relu == null) {
          return ResultatCycleT0(
            issue: IssueCycleT0.incoherenceApresEcriture,
            partants: capture.partants,
            instantane: instantane,
            persistance: persistance,
            diagnostic: 'capture annoncée écrite, mais INTROUVABLE à la '
                'relecture pour l\'identité « ${instantane.cleIdentite} ». '
                'La réussite annoncée n\'est pas corroborée par la base : '
                'on ne la présente pas comme acquise.',
          );
        }
        if (relu.empreinte != instantane.empreinte) {
          return ResultatCycleT0(
            issue: IssueCycleT0.incoherenceApresEcriture,
            partants: capture.partants,
            instantane: instantane,
            instantaneRelu: relu,
            persistance: persistance,
            diagnostic: 'instantané relu d\'empreinte « ${relu.empreinte} », '
                'différente de celle produite « ${instantane.empreinte} ». '
                'La référence en base n\'est pas celle de cet appel.',
          );
        }

        return ResultatCycleT0(
          issue: IssueCycleT0.captureEcrite,
          partants: capture.partants,
          instantane: instantane,
          instantaneRelu: relu,
          persistance: persistance,
        );
    }
  }

  /// Relit la référence T₀ d'une course, sans rien produire ni écrire.
  ///
  /// Sert au redémarrage : après réouverture, l'application ne recalcule
  /// rien, elle RELIT. Lève si le contenu stocké est corrompu — un `null`
  /// silencieux ferait croire à une absence de référence.
  Future<InstantaneT0?> relireReference(String cleIdentite) =>
      _persistance.relire(cleIdentite);

  /// Ferme le dépôt. Explicite pour que le cycle de vie soit lisible dans un
  /// test de redémarrage.
  Future<void> fermer() => depot.fermer();
}
