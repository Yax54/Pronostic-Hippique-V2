// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 2 / É5 — RACCORDEMENT 3
//  INDÉPENDANCE DE L'ACQUISITION PMU VIS-À-VIS DE LA VALIDATION DES PARIS
//
//  ── LE CONSTAT MESURÉ, ET IL EST DÉCISIF ─────────────────────────────────
//
//  Avant d'écrire quoi que ce soit, l'acquisition a été RECENSÉE :
//
//    • `grep -rn "arreter()" lib/`  →  UN SEUL site : `main.dart:896`
//      (`_planificateur?.arreter()` — arrêt du planificateur de gains tardifs
//      au `dispose`, sans lien avec les paris).
//    • `grep -rn "CoteTrackerService.instance.arreter" lib/` → AUCUN.
//    • `addPrediction` (`pmu_provider.dart:1342`) n'appelle QUE `_savePredictions`
//      et `notifyListeners`. Aucun effet sur l'acquisition.
//    • `_doRefresh` (`data_refresh_service.dart:763`) est armé par un
//      `Timer.periodic(15 min)` INCONDITIONNEL (`:416`) et appelle
//      `_recupererResultatsAuto()` de façon explicitement INCONDITIONNELLE
//      (`:944`, commentaire : « les résultats officiels dépendent du TEMPS,
//      pas d'un changement de programme »).
//    • `PmuProvider.loadProgramme` → `loadPronosticsExternes()` : déclenché au
//      chargement du programme, sans référence à un pari quelconque.
//
//  ⇒ L'INDÉPENDANCE EST STRUCTURELLE, PAS DÉCLARATIVE. Il n'existe aucun
//    garde qui conditionne l'acquisition à l'état des paris. Mais une
//    propriété « structurelle » n'est pas une propriété PROUVÉE : rien ne
//    mesurait qu'entre deux checkpoints contractuels l'acquisition a
//    réellement progressé.
//
//  ── CE QUE CE FICHIER FAIT ───────────────────────────────────────────────
//
//  Il NE crée AUCUNE collecte. C'est une exigence explicite de la consigne
//  (« ne créer aucune collecte redondante »), et c'est aussi la raison pour
//  laquelle ce fichier n'a ni timer, ni requête réseau, ni boucle :
//
//    • il LIT l'état d'acquisition déjà produit par les services existants
//      (`DataRefreshService.derniereTentative`, `.lastRefresh`,
//      `CoteTrackerService.nbMisesAJourPourMesure`) ;
//    • il NOTE des checkpoints contractuels (avant pari / après pari /
//      avant T−10 / après T−10 / résultats officiels) avec la photographie
//      de cet état ;
//    • il rend un VERDICT motivé : l'acquisition a-t-elle progressé entre
//      les checkpoints, ou a-t-elle été interrompue ;
//    • il rend une EMPREINTE des paris persistés, pour qu'une contre-épreuve
//      puisse prouver qu'aucun pari n'a été modifié par une donnée tardive.
//
//  ⚠️ IL N'ÉCRIT AUCUN PARI, NE SUPPRIME AUCUN PARI, ET NE TOUCHE PAS
//     `user_predictions_v2`. L'empreinte est une LECTURE.
//
//  ⚠️ PROTECTIONS ABSOLUES : fichier ADDITIF. Aucun poids, aucune formule,
//     aucun seuil, aucun critère, aucun calcul de gain, aucune notification,
//     aucune règle financière, aucun mécanisme R21 n'est touché. β = 1,
//     λ = 0, Σ = 1,26, `kPurgeE1CActivee = false`, `_maxPronostics = 600`,
//     `_maxPronosticsAge = 90`.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cote_tracker_service.dart';
import 'data_refresh_service.dart';
import 'lecture_externe_t0.dart';

/// Checkpoints contractuels de l'acquisition PMU (§3 du contrat).
///
/// ★ L'ORDRE de déclaration est l'ordre CONTRACTUEL, et il est significatif :
///   un checkpoint ne peut pas être noté avant celui qui le précède. Ce n'est
///   pas une contrainte de code, c'est une contrainte de LECTURE — un
///   rapport qui présenterait « après T−10 » avant « avant pari » décrirait
///   une séquence qui n'a pas eu lieu.
enum CheckpointAcquisition {
  /// Avant qu'un pari ne soit validé par l'utilisateur.
  avantValidationPari,

  /// Après validation d'un pari — l'acquisition NE DOIT PAS s'arrêter.
  apresValidationPari,

  /// Avant T−10 (pronostic encore mobile).
  avantT10,

  /// Après T−10 (pronostic verrouillé, acquisition encore active).
  apresT10,

  /// Jusqu'aux résultats officiels (acquisition des arrivées).
  jusquAuxResultatsOfficiels,
}

/// Photographie de l'état d'acquisition RÉELLEMENT produit par les services
/// existants. Aucune valeur n'est calculée ici : tout est LU.
class EtatAcquisition {
  const EtatAcquisition({
    required this.instant,
    required this.derniereTentativeProgramme,
    required this.dernierSuccesProgramme,
    required this.nbMisesAJourTracker,
    required this.programmeCharge,
  });

  final DateTime instant;

  /// Dernière TENTATIVE de rafraîchissement du programme (réussie ou non).
  /// `null` si aucun cycle n'a encore eu lieu.
  final DateTime? derniereTentativeProgramme;

  /// Dernier rafraîchissement RÉUSSI. `null` si aucun.
  final DateTime? dernierSuccesProgramme;

  /// Compteur d'appels réels à `CoteTrackerService.mettreAJourReunions` —
  /// c'est-à-dire le nombre de fois où le suivi de cotes a été (ré)armé.
  final int nbMisesAJourTracker;

  /// Vrai si le service de rafraîchissement porte au moins une réunion.
  final bool programmeCharge;

  /// Empreinte stable de l'état observable. Deux photographies identiques
  /// signifient « l'acquisition n'a pas progressé entre les deux » — c'est
  /// exactement ce qu'une interruption produirait.
  String get empreinte => <String>[
        derniereTentativeProgramme?.toUtc().toIso8601String() ?? '—',
        dernierSuccesProgramme?.toUtc().toIso8601String() ?? '—',
        '$nbMisesAJourTracker',
        programmeCharge ? '1' : '0',
      ].join('|');

  @override
  String toString() => 'EtatAcquisition(tentative='
      '${derniereTentativeProgramme?.toUtc().toIso8601String() ?? "—"}, '
      'succès=${dernierSuccesProgramme?.toUtc().toIso8601String() ?? "—"}, '
      'majTracker=$nbMisesAJourTracker, chargé=$programmeCharge)';
}

/// Une observation : un checkpoint, son instant, et la photographie prise.
class ObservationAcquisition {
  const ObservationAcquisition({
    required this.checkpoint,
    required this.courseKey,
    required this.instant,
    required this.etat,
    this.note = '',
  });

  final CheckpointAcquisition checkpoint;
  final String courseKey;
  final DateTime instant;
  final EtatAcquisition etat;
  final String note;

  @override
  String toString() => 'ObservationAcquisition(${checkpoint.name}, '
      '$courseKey, ${etat.empreinte})';
}

/// Verdict de continuité. TROIS VALEURS, JAMAIS DEUX.
enum VerdictContinuiteAcquisition {
  /// Chaque checkpoint a progressé par rapport au précédent : l'acquisition
  /// n'a pas été interrompue.
  continu,

  /// Au moins un checkpoint est IDENTIQUE au précédent : l'acquisition n'a
  /// pas progressé entre deux étapes contractuelles. C'est une interruption
  /// OBSERVÉE, et elle est nommée.
  interruptionObservee,

  /// Moins de deux observations, ou une seule empreinte disponible : aucune
  /// conclusion n'est possible. **Jamais `continue` par défaut.**
  indetermine,
}

/// Verdict motivé.
class ResultatContinuiteAcquisition {
  const ResultatContinuiteAcquisition({
    required this.verdict,
    required this.observations,
    required this.interruptions,
    required this.motif,
  });

  final VerdictContinuiteAcquisition verdict;
  final List<ObservationAcquisition> observations;

  /// Les couples (checkpoint précédent → checkpoint suivant) dont l'empreinte
  /// n'a PAS progressé, avec le détail. Vide si tout a progressé.
  final List<String> interruptions;

  final String motif;

  bool get estContinue => verdict == VerdictContinuiteAcquisition.continu;

  @override
  String toString() => 'ResultatContinuiteAcquisition(${verdict.name}, '
      '${observations.length} observation(s), '
      '${interruptions.length} interruption(s))';
}

/// Superviseur ADDITIF de l'acquisition PMU.
///
/// ★ PAS DE SINGLETON PAR DÉFAUT, ET C'EST VOLONTAIRE : une instance par
///   session de mesure évite qu'un état de mesure survivé à un test et
///   fausse le suivant. Le service de production n'a pas besoin d'un
///   singleton — il n'est pas appelé par l'interface.
class SuperviseurAcquisitionPmu {
  final List<ObservationAcquisition> _observations = <ObservationAcquisition>[];

  /// Photographie de l'état d'acquisition, LU sur les services existants.
  ///
  /// ⚠️ LECTURE SEULE. Aucun `refresh`, aucun `fetch`, aucun timer armé.
  ///    Appeler cette méthode ne déclenche AUCUNE collecte : c'est
  ///    précisément ce qui interdit la « collecte redondante ».
  EtatAcquisition photographier({DateTime? instant}) {
    final dr = DataRefreshService.instance;
    return EtatAcquisition(
      instant: instant ?? DateTime.now(),
      derniereTentativeProgramme: dr.derniereTentative,
      dernierSuccesProgramme: dr.lastRefresh,
      nbMisesAJourTracker: CoteTrackerService.instance.nbMisesAJourPourMesure,
      programmeCharge: dr.reunions.isNotEmpty,
    );
  }

  /// Note un checkpoint contractuel.
  ///
  /// [note] est libre : elle sert à écrire POURQUOI ce checkpoint a été noté
  /// (par exemple « pari validé, 23 min avant le départ »). Elle n'est jamais
  /// interprétée.
  ObservationAcquisition noter({
    required CheckpointAcquisition checkpoint,
    required String courseKey,
    DateTime? instant,
    String note = '',
  }) {
    final obs = ObservationAcquisition(
      checkpoint: checkpoint,
      courseKey: courseKey,
      instant: instant ?? DateTime.now(),
      etat: photographier(instant: instant),
      note: note,
    );
    _observations.add(obs);
    return obs;
  }

  /// Observations notées pour une course, dans l'ordre de notation.
  List<ObservationAcquisition> observationsPour(String courseKey) =>
      _observations.where((o) => o.courseKey == courseKey).toList(
          growable: false);

  /// Toutes les observations, dans l'ordre de notation.
  List<ObservationAcquisition> get observations =>
      List<ObservationAcquisition>.unmodifiable(_observations);

  /// Efface les observations. N'affecte AUCUN service de production.
  void reinitialiser() => _observations.clear();

  /// Verdict de continuité pour une course.
  ///
  /// ⚠️ La règle est STRICTE et elle est la seule honnête :
  ///    deux observations consécutives dont l'empreinte est IDENTIQUE
  ///    signifient que RIEN n'a progressé entre elles — donc que
  ///    l'acquisition n'a pas eu lieu à ce checkpoint. Ce n'est pas une
  ///    preuve d'arrêt définitif (un cycle de 15 min peut simplement ne pas
  ///    être tombé entre les deux), et c'est pourquoi le verdict est
  ///    `interruptionObservee` et non « acquisition arrêtée ».
  ///
  ///    Un verdict `continue` n'est rendu que si CHAQUE couple consécutif a
  ///    progressé. Avec moins de deux observations, il n'y a rien à
  ///    comparer : `indetermine`.
  ResultatContinuiteAcquisition evaluer({required String courseKey}) {
    final List<ObservationAcquisition> obs = observationsPour(courseKey);
    if (obs.length < 2) {
      return ResultatContinuiteAcquisition(
        verdict: VerdictContinuiteAcquisition.indetermine,
        observations: obs,
        interruptions: const <String>[],
        motif: '${obs.length} observation(s) : aucun couple consécutif à '
            'comparer. Aucune conclusion n\'est tirée.',
      );
    }

    final List<String> interruptions = <String>[];
    for (var i = 1; i < obs.length; i++) {
      final avant = obs[i - 1];
      final apres = obs[i];
      if (apres.etat.empreinte == avant.etat.empreinte) {
        interruptions.add(
          '${avant.checkpoint.name} → ${apres.checkpoint.name} : état '
          'd\'acquisition IDENTIQUE (${apres.etat.empreinte}). Aucune '
          'progression observée entre les deux checkpoints.',
        );
      }
    }

    if (interruptions.isEmpty) {
      return ResultatContinuiteAcquisition(
        verdict: VerdictContinuiteAcquisition.continu,
        observations: obs,
        interruptions: const <String>[],
        motif: '${obs.length} checkpoints, chacun en progression par rapport '
            'au précédent : l\'acquisition a continué de part et d\'autre de '
            'la validation du pari, de T−10 et jusqu\'aux résultats.',
      );
    }
    return ResultatContinuiteAcquisition(
      verdict: VerdictContinuiteAcquisition.interruptionObservee,
      observations: obs,
      interruptions: interruptions,
      motif: '${interruptions.length} couple(s) sans progression sur '
          '${obs.length} checkpoints. L\'interruption est OBSERVÉE et nommée, '
          'elle n\'est pas interprétée comme un arrêt définitif.',
    );
  }

  /// Empreinte CANONIQUE des paris persistés, lue depuis `user_predictions_v2`.
  ///
  /// Sert à prouver qu'aucun pari n'a été modifié : deux empreintes égales
  /// avant et après une acquisition tardive signifient que le contenu
  /// persistant est IDENTIQUE — pas « probablement identique ».
  ///
  /// ⚠️ LECTURE SEULE. Aucun `setString`, aucun `remove`.
  /// ⚠️ La liste est TRIÉE avant hachage ? NON — et c'est délibéré. L'ordre
  ///    d'écriture fait partie de l'état persistant : le normaliser
  ///    masquerait un réordonnancement réel, qui serait déjà une modification.
  Future<String> empreinteParisPersistes() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final List<String> brut =
          prefs.getStringList(PmuProviderKeys.userPredictionsV2) ??
              const <String>[];
      if (brut.isEmpty) {
        // Une liste ABSENTE et une liste VIDE ne sont pas distinguées ici :
        // aucune des deux ne porte de pari, et prétendre les distinguer
        // exigerait de lire une clé qui n'existe pas.
        return 'vide';
      }
      return sha256.convert(brut.join('\u0000').codeUnits).toString();
    } catch (e) {
      // Un échec de lecture n'est PAS une empreinte : il est nommé.
      if (kDebugMode) {
        debugPrint('[SuperviseurAcquisitionPmu] empreinte paris : $e');
      }
      return 'illisible:$e';
    }
  }

  /// Nombre de paris persistés, sans en révéler le contenu.
  Future<int> nombreParisPersistes() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return (prefs.getStringList(PmuProviderKeys.userPredictionsV2) ?? const <String>[])
          .length;
    } catch (_) {
      return -1;
    }
  }
}

/// Clés de préférence LUES par ce supervisseur.
///
/// ★ Elles sont DÉCLARÉES ICI plutôt qu'importées de `PmuProvider`, pour que
///   ce fichier ne dépende pas d'un `ChangeNotifier` d'interface. La valeur
///   est celle du contrat existant, et le test du raccordement vérifie son
///   identité avec `PmuProvider` — si l'une dérive, le test échoue.
class PmuProviderKeys {
  const PmuProviderKeys._();

  /// `PmuProvider._prefsKey` (`pmu_provider.dart`, valeur mesurée).
  static const String userPredictionsV2 = 'user_predictions_v2';
}

/// La fenêtre T−10 utilisée par ce fichier est CELLE DU CONTRAT.
///
/// ★ Aucune valeur numérique n'est recopiée : elle est réexportée depuis
///   `lecture_externe_t0.dart`, seule définition de T−10. C'est ce qui
///   garantit qu'un changement de la fenêtre ne laisse pas ce fichier
///   silencieusement en retard.
const Duration kFenetreT10Superviseur = kFenetreVerrouillageT10;
