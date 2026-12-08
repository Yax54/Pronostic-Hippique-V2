// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 2 / É5 — RACCORDEMENT 1
//  `CycleT0` SUR LE VÉRITABLE CHEMIN DE PRODUCTION
//
//  ── LE CONSTAT MESURÉ QUI A RENDU CE FICHIER NÉCESSAIRE ──────────────────
//
//  `grep -rn "CycleT0" lib/` hors `lib/services/cycle_t0.dart` ne rendait
//  AUCUNE occurrence. `CycleT0` était une unité de service TESTÉE (C1–C9,
//  Q1–Q8) mais JAMAIS APPELÉE par l'application. Un service isolé n'est pas
//  un raccordement : c'est ce que la checklist §14.4 écrivait noir sur blanc.
//
//  Les SEULS producteurs de pronostic en production sont `[MESURÉ]` :
//    • `zone_turf_service.dart:2336`  `analyserCourse(courseTmp)`
//    • `zone_turf_service.dart:2791`  `analyserCourse(course)`
//    • `ia_pronostic_engine.dart:1803`
//    • `data_refresh_service.dart:147 / :1222 / :1499`
//      (`analyserCourseAvecCriteres`)
//    • `ia_memory_service.dart:6927`  (`analyserCourseAvecCriteres`)
//  ⇒ les SIX appelants historiques de L2-2.9. AUCUN d'eux n'est modifié par
//    ce fichier : il est APPELÉ À CÔTÉ d'eux, jamais À LEUR PLACE.
//
//  ── CE QUE CE FICHIER FAIT, ET RIEN DE PLUS ─────────────────────────────
//
//   1. Il résout l'identité canonique de la course par l'ADAPTATEUR DÉDIÉ
//      (`resoudreIdentiteT0`), jamais par une troisième convention.
//   2. Il RELIT d'abord la référence T₀ existante. Si elle existe, il
//      s'arrête là : AUCUN recalcul, AUCUNE écriture. C'est la garantie
//      d'IMMUABILITÉ au coût le plus bas — et non une garantie affirmée
//      après avoir recalculé.
//   3. Seulement en l'absence de référence, il exécute le cycle réel
//      (`CycleT0.executer`) avec un instant MESURÉ (`DateTime.now()`).
//      ⚠️ AUCUN instant T₀ n'est reconstruit rétroactivement : la consigne
//         l'interdit explicitement, et `instantT0: null` laisse le moteur
//         mesurer l'instant réel.
//
//  ── CE QU'IL NE FAIT PAS ────────────────────────────────────────────────
//
//   • aucune formule, aucun poids, aucun seuil, aucun critère : il n'importe
//     même pas `ia_memory_service` ;
//   • aucun apprentissage, aucune écriture dans `ia_poids_v3` ;
//   • aucune modification du pronostic rendu : il capture un instantané À
//     CÔTÉ du pronostic déjà produit ;
//   • aucun écran, aucun widget : LOT 3 non engagé.
//
//  ⚠️ PROTECTIONS ABSOLUES : fichier ADDITIF. β = 1, λ = 0, Σ = 1,26,
//     `kPurgeE1CActivee = false`, `_maxPronostics = 600`,
//     `_maxPronosticsAge = 90` : inchangés.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter/foundation.dart';

import '../data/connaissances/_adapters/depot_sqlite.dart';
import '../data/connaissances/_adapters/pont_elo.dart';
import '../models/zt_models.dart';
import 'adaptateur_identite_t0.dart';
import 'admissibilite_temporelle_r.dart' show kAnneeSentinelleHeureDepart;
import 'cycle_t0.dart';
import 'instantane_t0.dart';

/// Issue d'un appel de raccordement. Elle NOMME ce qui s'est passé, y compris
/// « rien à faire » et « dépôt indisponible » — qui ne sont pas des pannes.
enum IssueRaccordementT0 {
  /// Une référence T₀ existait déjà : elle est rendue TELLE QUELLE, sans
  /// recalcul ni écriture. C'est l'issue NOMINALE des actualisations.
  referenceDejaPresente,

  /// Aucune référence n'existait : le cycle réel a écrit la première.
  captureEcrite,

  /// La capture a été refusée par le service transactionnel (divergence,
  /// empreinte déjà utilisée). La référence antérieure est conservée.
  captureAnterieureConservee,

  /// Course non identifiable de façon déterministe : AUCUNE capture, et
  /// aucune identité inventée.
  sansCaptureIdentiteIndeterminee,

  /// Course sans partant : aucune mesure à capturer (motif distinct du
  /// précédent, pour ne pas confondre deux causes).
  sansCaptureChampVide,

  /// **Aucune capture n'a été tentée parce que la course n'est pas
  /// authentiquement antérieure à son départ.**
  ///
  ///   C'est le garde-fou explicite contre l'instantané rétroactif. La
  ///   consigne interdit de « reconstruire rétroactivement un instantané T₀
  ///   fictif ». Capturer aujourd'hui une course déjà courue, ou dont l'heure
  ///   de départ est indéterminable, produirait exactement cela : un T₀ daté
  ///   d'après l'arrivée, ou daté sur une heure inventée. On refuse donc, en
  ///   NOMMANT la raison, et aucune ligne n'est écrite.
  nonCaptureDepartementNonFutur,

  /// Le dépôt structuré n'est pas ouvert : rien n'est lu, rien n'est écrit.
  /// L'application continue de fonctionner sans référence T₀ — et le dit.
  depotIndisponible,

  /// Anomalie : une capture a été annoncée écrite mais la relecture ne la
  /// corrobore pas, ou la référence stockée est illisible.
  incoherence,

  /// ★ AUD5-A02 — La référence T₀ retrouvée appartient à un état ANTÉRIEUR au
  /// dernier reset volontaire, et elle est INEXPLOITABLE sous ce reset.
  ///
  /// Distincte de `referenceDejaPresente` parce que la conséquence n'est pas
  /// la même : ici la référence n'est **ni rendue ni réutilisée**, et aucune
  /// écriture n'a lieu. La cause exacte est nommée dans le diagnostic.
  referenceInvalideeParReset,
}

/// Compte rendu. Chaque champ est renseigné ou nul, jamais deviné.
class ResultatRaccordementT0 {
  const ResultatRaccordementT0({
    required this.issue,
    this.cleIdentite,
    this.reference,
    this.captureEffectuee = false,
    this.diagnostic = '',
  });

  final IssueRaccordementT0 issue;

  /// Clé d'identité canonique, quand elle a pu être résolue.
  final String? cleIdentite;

  /// Référence T₀ disponible à l'issue de l'appel — la PREMIÈRE, toujours.
  final InstantaneT0? reference;

  /// Vrai UNIQUEMENT si cet appel a réellement écrit une nouvelle référence.
  final bool captureEffectuee;

  final String diagnostic;

  /// Vrai si une référence T₀ est exploitable à l'issue de l'appel.
  bool get referenceDisponible => reference != null;

  @override
  String toString() => 'ResultatRaccordementT0(${issue.name}'
      '${cleIdentite == null ? '' : ', $cleIdentite'}'
      '${reference == null ? '' : ', id=${reference!.id}'}'
      '${diagnostic.isEmpty ? '' : ', $diagnostic'})';
}

/// Raccordement applicatif du cycle T₀.
///
/// Injecter un [depot] rend le service testable sur une base temporaire ; en
/// production, `pont_elo` est la source du dépôt — c'est-à-dire EXACTEMENT le
/// dépôt que la sauvegarde, la restauration et ELO utilisent déjà. Aucun
/// second magasin n'est ouvert (interdiction explicite du §4).
class RaccordementCycleT0 {
  RaccordementCycleT0({DepotSqlite? depot}) : _depotForce = depot;

  final DepotSqlite? _depotForce;

  /// Le dépôt réellement utilisé. `null` ⇒ dépôt de production indisponible.
  DepotSqlite? get depot => _depotForce ?? PontElo.instance.depotPourSauvegarde;

  /// Instance adossée au dépôt de PRODUCTION.
  static RaccordementCycleT0 production() => RaccordementCycleT0();

  /// ★ AUD5-A02 — GÉNÉRATION DE DONNÉES COURANTE, ENREGISTRÉE DANS `meta`.
  ///
  /// ── POURQUOI UNE GÉNÉRATION, ET NON UNE DATE ─────────────────────────────
  ///
  ///   Ma première version comparait la date de création de la référence à
  ///   `DateTime.now()`. **Ce n'était pas une preuve de reset**, et c'était
  ///   réfutable pour deux raisons :
  ///     · un horodatage n'est pas la trace d'un reset : une écriture
  ///       simplement plus récente serait jugée « postérieure » sans aucun
  ///       rapport avec un effacement ;
  ///     · deux horloges qui se croisent (producteur écrit à T, lecteur lit à
  ///       T-δ) suffisent à produire un refus, donc à condamner une
  ///       persistance parfaitement légitime.
  ///
  ///   Une GÉNÉRATION est un fait, pas une déduction temporelle : elle est
  ///   incrémentée par le reset lui-même, et seulement par lui. Une référence
  ///   porte l'instant de son T₀ ; si cet instant est ANTÉRIEUR à la génération
  ///   courante, la référence appartient à un état aboli. Si l'instant lui est
  ///   POSTÉRIEUR, elle est née après le reset : elle est valide, et on ne la
  ///   touche pas.
  ///
  /// ── CE QUI EST ÉCRIT, ET CE QUI N'EST PAS ÉCRIT ───────────────────────────
  ///
  ///   On écrit UNE ligne de métadonnée (`meta`, clé `c56_generation_reset`).
  ///   **Aucune table `c56_*` n'est purgée. Aucun schéma n'est modifié.**
  ///   La table `meta` existe depuis la v1 et sert déjà à cela
  ///   (`version_schema`, `index_identite_naturelle_differe`).
  static const String kCleGenerationReset = 'c56_generation_reset';

  /// Lit la génération courante. `null` si elle n'a jamais été posée.
  Future<DateTime?> lireGenerationReset(DepotSqlite depot) async {
    try {
      final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
        'SELECT valeur FROM meta WHERE cle = ?',
        <Object?>[kCleGenerationReset],
      );
      if (l.isEmpty) return null;
      return DateTime.tryParse('${l.first['valeur']}');
    } catch (_) {
      return null;
    }
  }

  /// Pose la génération courante. Appelée par le reset, APRÈS l'effacement.
  ///
  /// Rend l'instant posé, ou `null` si l'écriture a échoué. Un échec n'est
  /// pas silencieux : il est rendu à l'appelant.
  Future<DateTime?> poserGenerationReset(DepotSqlite depot) async {
    final DateTime maintenant = DateTime.now().toUtc();
    try {
      await depot.ecrireMeta(
        kCleGenerationReset,
        maintenant.toIso8601String(),
      );
      return maintenant;
    } catch (_) {
      return null;
    }
  }

  /// Le T₀ de [reference] appartient-il à un état ABOLI par le dernier reset ?
  ///
  /// Rend le motif du refus, ou `null` si la référence est exploitable.
  ///
  /// ⚠️ SANS GÉNÉRATION POSÉE, ON N'INVALIDE RIEN : l'absence de reset est
  ///    l'état normal, et l'absence d'information n'est pas une preuve.
  Future<String?> _motifInvalidation(
    DepotSqlite depot,
    String cleIdentite,
    InstantaneT0 reference,
  ) async {
    final DateTime? generation = await lireGenerationReset(depot);
    if (generation == null) return null;
    if (!reference.instantT0.toUtc().isBefore(generation)) return null;

    return 'référence T₀ APPARTENANT À UN ÉTAT ABOLI : son instant T₀ '
        '« ${reference.instantT0.toUtc().toIso8601String()} » est ANTÉRIEUR à '
        'la génération de données courante '
        '« ${generation.toIso8601String()} », posée par le dernier reset '
        'volontaire. Elle n\'est NI rendue NI réutilisée. La ligne n\'est pas '
        'supprimée pour autant (aucune purge) : elle reste intacte et '
        'reproductible, elle cesse simplement d\'être la référence du calcul. '
        'Une capture ultérieure pourra être refusée par l\'unicité de '
        '`cle_identite`, ce qui est préférable à la réutilisation silencieuse '
        'd\'un état effacé.';
  }

  /// Capture le PREMIER pronostic authentique de la course, si et seulement
  /// si aucune référence n'existe déjà.
  ///
  /// [instantReference] est l'instant à partir duquel on juge qu'une capture
  /// est encore « première ». Il vaut `DateTime.now()` par défaut en
  /// production, et il est PARAMÉTRABLE pour que la contre-épreuve puisse le
  /// fixer sans dépendre de l'horloge de la machine (même motif que
  /// `IaPronosticEngine.controlerCourseT0`).
  ///
  /// [partantsProduits] sont les partants que la PRODUCTION vient de rendre.
  ///
  /// ★ QUAND ILS SONT FOURNIS, L'INSTANTANÉ EST CONSTRUIT À PARTIR D'EUX et
  ///   AUCUNE analyse n'est relancée. C'est la seule forme qui garantisse que
  ///   l'instantané décrit le pronostic RÉELLEMENT rendu. Quand ils sont
  ///   `null`, le cycle produit sa propre analyse — comportement de secours,
  ///   EXPLICITEMENT signalé dans le diagnostic du compte rendu, pour qu'on ne
  ///   puisse pas confondre les deux situations.
  ///
  /// ⚠️ NE LÈVE JAMAIS. Un échec de capture ne doit pas empêcher l'affichage
  ///    du programme ni la production du pronostic. L'échec est NOMMÉ dans le
  ///    compte rendu rendu, jamais avalé en silence.
  Future<ResultatRaccordementT0> capturerSiAbsent(
    ZtCourse course, {
    List<ZtPartant>? partantsProduits,
    DateTime? instantReference,
  }) async {
    final DepotSqlite? d = depot;
    if (d == null) {
      return const ResultatRaccordementT0(
        issue: IssueRaccordementT0.depotIndisponible,
        diagnostic: 'dépôt structuré non ouvert — aucune référence T₀ '
            'n\'est disponible pour cette course, et rien n\'est inventé.',
      );
    }

    // ── 1. Identité canonique, par l'adaptateur dédié (ARB-46) ───────────
    final resolution = resoudreIdentiteT0(course: course);
    if (!resolution.resolu) {
      return ResultatRaccordementT0(
        issue: IssueRaccordementT0.sansCaptureIdentiteIndeterminee,
        diagnostic: resolution.diagnosticRefus ??
            'identité de course indéterminable : aucune capture, aucune '
                'identité inventée.',
      );
    }
    final String cleIdentite = resolution.identite!.cleIdentite;

    try {
      final cycle = CycleT0(d);

      // ── 2. IMMUABILITÉ D'ABORD : relire AVANT de recalculer ────────────
      //
      //   ⚠️ C'est le point central du raccordement. Si l'on commençait par
      //      recalculer, on dépenserait une passe complète du moteur à chaque
      //      actualisation (toutes les 15 min) pour aboutir à un refus. Et
      //      surtout, on ne PROUVERAIT pas l'immuabilité au niveau du
      //      raccordement : on se contenterait de la garantir en aval.
      final InstantaneT0? existante = await cycle.relireReference(cleIdentite);
      if (existante != null) {
        // ★ AUD5-A02 — LE RESET N'A AUCUN EFFET SUR UNE RÉFÉRENCE ANTÉRIEURE
        //   TANT QU'ELLE RESTE LISIBLE : on la rendait telle quelle. On refuse
        //   désormais celles qui sont IMPOSSIBLES (voir `_motifInvalidation`),
        //   sans jamais purger ni réécrire quoi que ce soit.
        final String? motifInvalidation =
            await _motifInvalidation(d, cleIdentite, existante);
        if (motifInvalidation != null) {
          return ResultatRaccordementT0(
            issue: IssueRaccordementT0.referenceInvalideeParReset,
            cleIdentite: cleIdentite,
            diagnostic: motifInvalidation,
          );
        }
        return ResultatRaccordementT0(
          issue: IssueRaccordementT0.referenceDejaPresente,
          cleIdentite: cleIdentite,
          reference: existante,
          diagnostic: 'référence T₀ existante relue telle quelle '
              '(empreinte « ${existante.empreinte} », '
              't₀ « ${existante.instantT0.toUtc().toIso8601String()} ») : '
              'aucun recalcul, aucune écriture.',
        );
      }

      // ── 2 bis. GARDE-FOU CONTRE L'INSTANTANÉ RÉTROACTIF ────────────────
      //
      //   ⚠️ CE CONTRÔLE N'EST PAS UNE PRÉCAUTION DE STYLE : il est la
      //      traduction littérale de « ne jamais reconstruire rétroactivement
      //      un instantané T₀ fictif ».
      //
      //      L'instantané porte `instantT0 = maintenant`. Si `maintenant` est
      //      POSTÉRIEUR au départ, l'instantané prétendrait décrire un état
      //      antérieur au départ alors qu'il a été mesuré après — exactement
      //      un T₀ fictif. Et si le départ est INDÉTERMINABLE (sentinelle
      //      année 2000 de `heureDateTime`), aucune antériorité ne peut être
      //      établie : on ne date pas un T₀ sur une heure inventée.
      //
      //   ⚠️ Une course déjà courue n'est PAS privée de pronostic : elle est
      //      privée de RÉFÉRENCE T₀. C'est le comportement correct — un T₀
      //      post-arrivée n'est pas une référence, c'est une reconstruction.
      //
      //   ★ ARB-52 — [reference] EST L'INSTANT DE L'ANALYSE, PAS CELUI DE LA
      //     DÉCISION. Les deux coïncident quand l'appelant ne fournit rien
      //     (production : il mesure juste après `analyserCourse`), mais ils
      //     sont DISTINCTS dans une contre-épreuve, où [instantReference] est
      //     fixé pour simuler une analyse menée à cet instant-là.
      //
      //     Le contrat du paramètre est donc : « instant de référence
      //     AUTHENTIQUE de l'analyse IA initiale ». Il est validé ci-dessous
      //     contre le départ, puis TRANSMIS À L'INSTANTANÉ — c'est ce qui
      //     garantit que le T₀ stocké est exactement celui qu'on a contrôlé.
      //     Un second `DateTime.now()` dans la chaîne de capture ferait
      //     diverger les deux, et le garde-fou porterait sur une heure qui
      //     n'est pas celle de la référence.
      final DateTime reference = instantReference ?? DateTime.now();
      final DateTime depart = course.heureDateTime;
      final bool departIndeterminable =
          depart.year == kAnneeSentinelleHeureDepart;
      if (departIndeterminable) {
        return ResultatRaccordementT0(
          issue: IssueRaccordementT0.nonCaptureDepartementNonFutur,
          cleIdentite: cleIdentite,
          diagnostic: 'heure de départ INDÉTERMINABLE (sentinelle '
              '$kAnneeSentinelleHeureDepart de `ZtCourse.heureDateTime`) : '
              'aucune antériorité ne peut être établie, donc aucune capture. '
              'Aucune heure n\'est inventée pour justifier un T₀.',
        );
      }
      if (!depart.isAfter(reference)) {
        return ResultatRaccordementT0(
          issue: IssueRaccordementT0.nonCaptureDepartementNonFutur,
          cleIdentite: cleIdentite,
          diagnostic: 'départ « ${depart.toIso8601String()} » NON POSTÉRIEUR '
              'à l\'instant de référence « ${reference.toIso8601String()} » : '
              'capturer maintenant produirait un instantané T₀ POSTÉRIEUR au '
              'départ, c\'est-à-dire un T₀ fictif. Aucune capture.',
        );
      }

      // ── 3. Première capture — instant TRANSMIS, jamais reconstruit ───────
      //
      //   `instantT0: reference` n'est pas un détail de style : c'est la
      //   condition pour que l'instantané porte EXACTEMENT l'instant validé
      //   ci-dessus. Sans ce passage, `capturerDepuisPartants` retombe sur
      //   `DateTime.now()` (`ia_pronostic_engine.dart`, étape 9) et l'on
      //   obtient deux défauts mesurés :
      //     · un T₀ postérieur au départ alors que le garde-fou avait validé
      //       un instant antérieur (contre-épreuve R7.1) ;
      //     · cinq empreintes DIFFÉRENTES pour cinq appels concurrents, car
      //       `instant_t0` entre dans le contenu haché (contre-épreuve R3.1).
      //   Le premier défaut fabriquait un T₀ fictif, le second rendait
      //   l'idempotence inopérante.
      final ResultatCycleT0 r = partantsProduits == null
          ? await cycle.executer(course, instantT0: reference)
          : await cycle.capturerDepuisPartants(
              course,
              partantsProduits,
              instantT0: reference,
            );

      // ── 3 bis. POST-CONDITION : le T₀ STOCKÉ est celui qui a été contrôlé ─
      //
      //   ⚠️ Ce n'est PAS une redondance du garde-fou : c'est la vérification
      //      que la chaîne de capture n'a pas substitué son propre horodatage.
      //      Si une évolution future réintroduisait un `DateTime.now()` en aval,
      //      cette post-condition le rendrait VISIBLE au lieu de le laisser
      //      produire un T₀ incohérent en silence.
      final InstantaneT0? produit = r.instantane;
      if (produit != null && produit.instantT0 != reference) {
        if (kDebugMode) {
          debugPrint('[RaccordementT0] T₀ substitué : stocké '
              '« ${produit.instantT0.toUtc().toIso8601String()} », contrôlé '
              '« ${reference.toUtc().toIso8601String()} »');
        }
        return ResultatRaccordementT0(
          issue: IssueRaccordementT0.incoherence,
          cleIdentite: cleIdentite,
          reference: r.instantaneRelu,
          diagnostic: 'T₀ SUBSTITUÉ : l\'instantané produit porte '
              '« ${produit.instantT0.toUtc().toIso8601String()} » alors que '
              'l\'instant de référence contrôlé était '
              '« ${reference.toUtc().toIso8601String()} ». La chaîne de '
              'capture a donc introduit son propre horodatage. Aucune '
              'référence n\'est annoncée comme authentique.',
        );
      }

      // Le pronostic est rendu par le cycle, mais ce raccordement ne
      // l'utilise pas : la production a déjà rendu le sien. Le champ
      // `partants` du compte rendu est délibérément ignoré ici pour qu'on ne
      // puisse pas confondre « pronostic capturé » et « pronostic affiché ».
      switch (r.issue) {
        case IssueCycleT0.captureEcrite:
          return ResultatRaccordementT0(
            issue: IssueRaccordementT0.captureEcrite,
            cleIdentite: cleIdentite,
            reference: r.instantaneRelu ?? r.instantane,
            captureEffectuee: true,
            diagnostic: 'première capture T₀ écrite et relue : '
                'id « ${r.instantane?.id ?? "—"} », T₀ '
                '« ${produit!.instantT0.toUtc().toIso8601String()} » '
                '(instant de référence de l\'analyse, transmis tel quel) — '
                'construite depuis '
                '${partantsProduits == null ? "une analyse PROPRE au cycle (aucun partant fourni : l instantané ne décrit PAS le pronostic rendu par la production)" : "les ${partantsProduits.length} partants RÉELLEMENT produits par l application, sans seconde analyse"}.',
          );

        case IssueCycleT0.captureDejaPresente:
          return ResultatRaccordementT0(
            issue: IssueRaccordementT0.referenceDejaPresente,
            cleIdentite: cleIdentite,
            reference: r.instantane,
            diagnostic: 'capture idempotente : une référence de même empreinte '
                'existait déjà et reste la référence T₀.',
          );

        case IssueCycleT0.captureAnterieureConservee:
          return ResultatRaccordementT0(
            issue: IssueRaccordementT0.captureAnterieureConservee,
            cleIdentite: cleIdentite,
            reference: r.instantane,
            diagnostic: r.diagnostic ??
                'capture refusée : la première référence authentique est '
                    'conservée, la seconde n\'a pas été écrite.',
          );

        case IssueCycleT0.incoherenceApresEcriture:
          return ResultatRaccordementT0(
            issue: IssueRaccordementT0.incoherence,
            cleIdentite: cleIdentite,
            reference: r.instantaneRelu,
            diagnostic: r.diagnostic ?? 'incohérence après écriture.',
          );

        case IssueCycleT0.sansCapture:
          return ResultatRaccordementT0(
            issue: r.motifSansCapture == kMotifCaptureChampVide
                ? IssueRaccordementT0.sansCaptureChampVide
                : IssueRaccordementT0.sansCaptureIdentiteIndeterminee,
            cleIdentite: cleIdentite,
            diagnostic: r.diagnostic ??
                'aucune capture : ${r.motifSansCapture ?? "motif non fourni"}',
          );
      }
    } catch (e) {
      // ── Aucun échec silencieux : nommé, jamais propagé au programme ────
      if (kDebugMode) {
        debugPrint('[RaccordementT0] capture impossible pour $cleIdentite : $e');
      }
      return ResultatRaccordementT0(
        issue: IssueRaccordementT0.incoherence,
        cleIdentite: cleIdentite,
        diagnostic: 'capture impossible : $e. Aucune référence n\'est '
            'annoncée ; le pronostic rendu par la production est inchangé.',
      );
    }
  }

  /// Relit la référence T₀ d'une course SANS rien produire ni écrire.
  ///
  /// Rend `null` si aucune référence n'existe, ou si le dépôt est
  /// indisponible. Une référence stockée mais illisible LÈVE, comme
  /// `CycleT0.relireReference` : un `null` silencieux ferait croire à une
  /// absence.
  Future<InstantaneT0?> relire(String cleIdentite) async {
    final DepotSqlite? d = depot;
    if (d == null) return null;
    return CycleT0(d).relireReference(cleIdentite);
  }

  /// Rend l'`id` de la ligne `c56_pronostic_initial` pour une clé d'identité
  /// canonique, ou `null` si elle n'existe pas encore.
  ///
  /// ★ ARB-53 §5/§6 — POURQUOI CETTE MÉTHODE EST ADDITIVE ET MINIMALE.
  ///
  ///   Le coordinateur doit rattacher une qualification externe à un
  ///   `id_pronostic_initial` (`c56_reference_externe` porte une clé étrangère
  ///   vers cette ligne). Il ne peut donc pas travailler sur une identité
  ///   « en attente » : soit T₀ existe et l'`id` est réel, soit T₀ n'existe
  ///   pas encore et il n'y a RIEN à rattacher — et il est hors de question
  ///   d'inventer un identifiant fictif (§4).
  ///
  ///   La lecture est celle de `RaccordementT10._lireReferenceBrute`, dont la
  ///   requête est identique ; elle est exposée ici pour que le coordinateur
  ///   n'ouvre pas un troisième chemin d'accès à la même table.
  Future<String?> idPronosticInitial(String cleIdentite) async {
    final DepotSqlite? d = depot;
    if (d == null) return null;
    final List<Map<String, Object?>> lignes = await d.requeteBruteParametree(
      'SELECT id FROM c56_pronostic_initial WHERE cle_identite = ?',
      <Object?>[cleIdentite],
    );
    if (lignes.isEmpty) return null;
    final Object? id = lignes.first['id'];
    return id is String && id.isNotEmpty ? id : null;
  }
}
