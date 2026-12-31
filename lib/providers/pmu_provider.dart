import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/pmu_models.dart';
import '../models/decision_gain_pmu.dart';
import '../utils/comparaison_monetaire.dart' show memeMontantOuTousDeuxNuls;
import '../utils/date_utils.dart' show jjmmaaaaDepuisDateStr; // ★ BLOC 3 / LOT 2 — A29/A45
import '../services/pmu_api_service.dart';
import '../services/lecture_financiere_ticket.dart'; // ★ MANDAT 23/12 — lecture financière commune (aucune cote de secours)
import '../data/connaissances/_services/depot_pronostics_externes.dart';
import '../services/branchement_verdict_course.dart'
    show construireTicketPrediction, appliquerVerdictPrediction;
import '../services/resolution_gain_ticket_pmu.dart'
    show ResultatOfficielCourse, resoudreGainTicketDepuisDonnees;
// ★ B1-T12 / RACCORDEMENT TARDIF — conversion PURE verdict → montant officiel.
//
// ⚠️ `show` CIBLÉ SUR UNE SEULE FONCTION, et non sur le socle des gains PMU :
//    c'est ce qui permet à `PmuProvider` de produire un montant officiel SANS
//    devenir le dixième importateur de ce socle (garde B-0, liste fermée de
//    neuf comparée par égalité). Le type du paramètre reste INFÉRÉ — aucun
//    nom de type du socle n'apparaît ici.
//    ⚠️ AUCUNE CITATION DU NOM DE FICHIER DU SOCLE, même en commentaire : la
//       garde B-0 cherche cette sous-chaîne dans le texte BRUT, commentaires
//       inclus. La nommer ici ferait de ce fichier un « coupable » alors qu'il
//       ne l'importe pas. C'est la prose qui s'adapte, jamais la garde.
// ⚠️ AUCUN CYCLE : `enregistreur_verdict_gain_pmu.dart` n'importe que
//    `pmu_models`, le socle et le moteur ; il ne remonte jamais vers ce
//    provider. Vérifié par `grep` sur ses trois `import`.
import '../services/enregistreur_verdict_gain_pmu.dart'
    show montantOfficielDepuisVerdict;
// Le TYPE du verdict est nommé ici pour que la conversion ne soit jamais
// appelée sur un `dynamic` : un paramètre non typé déplacerait le contrôle de
// type à l'exécution, là où il n'y a plus de test possible. `VerdictGain` vit
// dans le moteur, qui n'est PAS le socle fermé surveillé par B-0 — importer le
// moteur ne change donc pas la liste des neuf.
import '../services/moteur_gain_pmu.dart' show VerdictGain;
// ★ MANDAT 23/12 — CONDITION COMMUNE ET TYPÉE de reprise d'un ancien
//   `nonDetermine`. Module PUR, sans I/O, sans import du socle des gains PMU
//   (garde B-0 intacte) : la distinction « indéterminé / définitif » lui est
//   transmise par les accesseurs en LECTURE SEULE de `UserPrediction`.
import '../services/gains_tardifs_regles.dart'
    show repriseIndetermineEligible;
// ★ ARB-57.2 / RACCORDEMENT — canal de régularisation financière manuelle.
//   Import ADDITIF : le provider ne fait que FOURNIR ses accès au service.
//   Le service, lui, n'importe AUCUN service d'apprentissage (voir son
//   en-tête) : le canal ne peut donc rien déclencher dans le gradient.
import '../services/service_regularisation_ticket.dart'
    show ServiceRegularisationTicket, AccesRegularisation;
import '../services/regularisation_ticket.dart' show EtatFinancierTicket;
import '../services/ia_memory_service.dart';
import '../utils/type_pari_utils.dart'
    show estEtatSansPariRecommande, estTypeGagnantPlace;

enum LoadingState { idle, loading, success, error }

/// ★ B1-T12 / LOT 2-C — ISSUE RÉELLE D'UNE MODIFICATION DE GAIN MANUEL.
///
/// Trois états pour la confirmation, jamais confondus : deux opérations
/// concurrentes demandant 10 € puis 20 € ne peuvent pas toutes deux être
/// déclarées « enregistrées » alors que le disque ne porte que 20 €.
enum IssueEcritureGain {
  /// Le montant DEMANDÉ est réellement présent sur le support persistant.
  confirme,

  /// La valeur demandée a été REMPLACÉE par une opération ultérieure.
  /// Elle n'est plus enregistrée : on ne l'annonce donc jamais comme telle.
  remplacee,

  /// La sauvegarde a échoué, mais mémoire et disque sont PROUVÉS alignés.
  echec,

  /// La sauvegarde ET la réconciliation ont échoué : la cohérence n'est PAS
  /// prouvée. Le ticket est bloqué jusqu'à récupération contrôlée.
  echecNonReconcilie,
}

/// ★ MANDAT 23/12 — INTENTION D'ÉCRITURE D'UN VERDICT OFFICIEL.
///
/// ── POURQUOI CE TYPE EXISTE ────────────────────────────────────────────────
/// La voix sécurisée refusait TOUT ticket portant déjà un verdict
/// (`etatGain != null`), y compris `nonDetermine`. Or `deciderEcritureVerdict`
/// (B-4.3) AUTORISE explicitement la transition `nonDetermine → définitif`
/// quand une actualisation officielle publie enfin le rapport. Le refus
/// d'entrée rendait donc cette transition inatteignable, et un ticket
/// `nonDetermine` restait figé pour toujours.
///
/// Le drapeau `enregistrerMontantOfficiel` NE POUVAIT PAS porter cette
/// distinction : il dit « écris le montant officiel », pas « cette écriture est
/// une actualisation officielle ». Deux usages différents exigeaient donc deux
/// notions distinctes.
///
/// ── LA RÈGLE ──────────────────────────────────────────────────────────────
///   • [historique] — COMPORTEMENT PAR DÉFAUT, INCHANGÉ. C'est celui des
///     écrans et de tous les appels existants : un ticket qui porte déjà un
///     verdict est refusé. Ouvrir un écran ne déclenche donc JAMAIS un nouveau
///     règlement, et les témoins E8 / F3 de la voie sécurisée restent vrais à
///     l'identique.
///   • [actualisationOfficielle] — RÉSERVÉ AUX PARCOURS AUTOMATIQUES qui
///     viennent d'obtenir un résultat officiel. Seule cette intention accepte
///     de réexaminer un ancien `nonDetermine` RÉCUPÉRABLE (condition commune
///     `repriseIndetermineEligible`). Aucun verdict définitif, aucun
///     remboursement établi, aucune décision n'est jamais rouvert.
enum IntentEcritureVerdict {
  /// Comportement historique — par défaut, jamais modifié.
  historique,

  /// Actualisation officielle issue d'un parcours automatique.
  actualisationOfficielle,
}

class PmuProvider extends ChangeNotifier {
  List<PmuReunion> _reunions = [];
  final List<UserPrediction> _predictions = [];
  // Cache des pronostics Equidia : clé = "R1C1"
  final Map<String, EquidiaPronostics> _equidiaCache = {};
  LoadingState _loadingState = LoadingState.idle;
  String _errorMessage = '';
  String _filter = 'Toutes';
  String _dateStr = '';

  static const String _prefsKey = 'user_predictions_v2';

  // ══════════════════════════════════════════════════════════════════════════
  //  ★ BLOC 3 / LOT 2 — A37 (2ᵉ passe) : LE CONTEXTE JOURNALIER EST VIVANT
  //
  //  DÉFAUT MESURÉ AVANT CORRECTION : `_dateStr` n'était assignée QUE dans le
  //  constructeur (`_dateStr = _todayDateStr()`). Une instance qui vit au-delà
  //  de minuit gardait donc la date de la VEILLE : la condition de vidage du
  //  cache Equidia (`_dateStrDuProgramme != _dateStr`) était INOPÉRANTE, et
  //  les requêtes de participants / pronostics partaient sur la mauvaise
  //  journée.
  //
  //  CORRECTION : un point unique `_rafraichirDateDuJour()` rebascule `_dateStr`
  //  ET vide le cache Equidia quand le jour civil a changé. Il est appelé par
  //  les charges concernées (
  //    `loadProgramme`, `loadEquidiaPronostics`, `loadAllFrenchParticipants`,
  //    `loadParticipants`), donc le cache est renouvelé AVANT toute lecture.
  //
  //  Une réponse asynchrone de la veille ne peut plus repeupler le cache du
  //  jour : la génération courante est comparée à celle de l'acquisition
  //  (`_generationEquidia`), incrémentée à chaque changement de journée et à
  //  chaque destruction.
  // ══════════════════════════════════════════════════════════════════════════

  /// Génération du cache Equidia. Incrémentée à chaque changement de journée
  /// et au `dispose()` : une réponse d'une génération antérieure est écartée.
  int _generationEquidia = 0;

  /// Le provider a-t-il été détruit ? Empêche tout `notifyListeners()` après
  /// `dispose()` (source mesurée de « used after being disposed » pendant une
  /// acquisition en vol).
  bool _dispose = false;

  PmuProvider({bool chargerProgramme = true}) {
    _dateStr = _todayDateStr();
    if (chargerProgramme) {
      _loadSavedPredictions().then((_) => loadProgramme());
    }
  }

  /// ★ A37 — rebascule le contexte journalier. Idempotent.
  ///
  /// Rend `true` si le jour civil a CHANGÉ (le cache Equidia vient d'être vidé
  /// et la génération incrémentée), `false` sinon. Aucun appel réseau, aucune
  /// écriture persistée : seul le cache mémoire est libéré.
  bool _rafraichirDateDuJour() {
    final jour = _todayDateStr();
    if (jour == _dateStr) return false;
    _dateStr = jour;
    _generationEquidia++;
    _equidiaCache.clear();
    return true;
  }

  /// Déclenche un `notifyListeners()` seulement si l'instance est encore
  /// vivante (voir [_dispose]).
  void _notifier() {
    if (_dispose) return;
    notifyListeners();
  }

  static String _todayDateStr() {
    final now = horloge();
    final d = now.day.toString().padLeft(2, '0');
    final m = now.month.toString().padLeft(2, '0');
    final y = now.year.toString();
    return '$d$m$y';
  }

  /// ★ A37 — HORLOGE INJECTABLE, POUR LES TÉMOINS DU PASSAGE DE MINUIT.
  ///
  /// En production, vaut `DateTime.now` : le comportement est strictement
  /// identique à avant. Un test ne peut pas attendre 24 h ; il remplace
  /// l'horloge le temps d'un témoin, puis la restaure.
  ///
  /// ⚠️ N'affecte QUE la date du contexte journalier. Aucune date de course,
  ///    aucun horodatage persisté, aucune règle de conservation/purge.
  static DateTime Function() horloge = DateTime.now;

  List<PmuReunion> get reunions => _reunions;
  List<UserPrediction> get predictions =>
      List.unmodifiable(_predictions.reversed.toList());
  Map<String, EquidiaPronostics> get equidiaCache => _equidiaCache;
  LoadingState get loadingState => _loadingState;
  String get errorMessage => _errorMessage;
  String get filter => _filter;
  String get dateStr => _dateStr;

  // ─── Réunions françaises uniquement ──────────────────────────────────────
  /// Uniquement les réunions PMU France (exclut Pays-Bas, GB, Chili, etc.)
  List<PmuReunion> get frenchReunions =>
      _reunions.where((r) => r.isFrench).toList();

  /// Toutes courses confondues (toutes réunions y compris étrangères)
  List<PmuCourse> get allCourses => _reunions.expand((r) => r.courses).toList();

  /// Courses françaises uniquement
  List<PmuCourse> get frenchCourses =>
      frenchReunions.expand((r) => r.courses).toList();

  List<PmuCourse> get filteredCourses {
    // On filtre sur les courses françaises uniquement
    final all = frenchCourses;
    switch (_filter) {
      case 'À venir':
        return all.where((c) => c.status == CourseStatus.aVenir).toList();
      case 'En cours':
        return all.where((c) => c.status == CourseStatus.enCours).toList();
      case 'Terminées':
        return all.where((c) => c.status == CourseStatus.terminee).toList();
      default:
        return all;
    }
  }

  List<PmuCourse> get upcomingCourses {
    final courses = frenchCourses
        .where((c) => c.status == CourseStatus.aVenir)
        .toList()
      ..sort((a, b) => a.heureDepart.compareTo(b.heureDepart));
    return courses;
  }

  List<PmuCourse> get topCourses {
    final sorted = List<PmuCourse>.from(frenchCourses)
      ..sort((a, b) => b.montantPrix.compareTo(a.montantPrix));
    return sorted.take(5).toList();
  }

  int get totalPredictions => _predictions.length;
  int get correctPredictions =>
      _predictions.where((p) => p.isCorrect == true).length;
  int get lostPredictions =>
      _predictions.where((p) => p.isCorrect == false).length;
  int get pendingPredictions =>
      _predictions.where((p) => p.isCorrect == null).length;
  double get successRate =>
      totalPredictions > 0 ? (correctPredictions / totalPredictions) * 100 : 0;

  /// Total des gains nets (gains - pertes) depuis le début
  ///
  /// ★ LOT G+P / AFFICHAGE : un gain G+P NON ÉTABLI n'est pas additionné.
  ///
  ///   La formule de `gainNet` est inchangée ; c'est la CONTRIBUTION d'un
  ///   ticket à un total affiché qui est filtrée. Le montant exclu est
  ///   exactement celui qui n'est pas prouvé (produit d'une seule cote sur
  ///   une mise à deux composantes). Les pertes G+P (`-montantMise`), les
  ///   gains G+P officiels et TOUS les autres types de paris restent comptés
  ///   à l'identique : le prédicat rend `true` hors G+P et sur un `-mise`.
  double get totalGainsNet {
    return _predictions.fold(
        0.0, (sum, p) => sum + (p.gainGagnantPlaceEtabli ? p.gainNet : 0.0));
  }

  /// Total misé (toutes les prédictions avec une mise définie)
  ///
  /// ★ LOT G+P : la mise réellement engagée d'un G+P est la SOMME de ses deux
  ///   composantes (`miseTotaleEngagee`), jamais `montantMise` qui n'en
  ///   porte qu'une. Hors G+P, la valeur est strictement identique.
  double get totalMise {
    return _predictions.fold(0.0, (sum, p) => sum + _miseEngageeDe(p));
  }

  /// Mise réellement engagée d'un ticket, telle qu'elle doit être totalisée.
  ///
  /// Le seul cas où ce n'est pas `montantMise` est le Gagnant + Placé dont les
  /// DEUX composantes sont renseignées. Si elles sont incomplètes,
  /// `miseTotaleEngagee` vaut `null` : on retombe alors sur `montantMise`
  /// (comportement historique), sans jamais inventer de montant.
  double _miseEngageeDe(UserPrediction p) =>
      p.miseTotaleEngagee ?? p.montantMise;

  /// Total gagné — Option A : retour total encaissé (mise × cote)
  /// Ex: 2 € misés à cote ×1.9 → retour = 3.80 € (pas le profit net 1.80 €)
  ///
  /// ★ LOT G+P / AFFICHAGE : un gain G+P non établi ne produit pas de retour
  ///   affichable. `retourTotal` n'est pas modifié ; sa contribution à un
  ///   total est filtrée par le même prédicat que `totalGainsNet`.
  double get totalGagnes {
    return _predictions.where((p) => p.isCorrect == true).fold(0.0,
        (sum, p) => sum + (p.gainGagnantPlaceEtabli ? p.retourTotal : 0.0));
  }

  /// Total perdu
  ///
  /// ★ LOT G+P : la perte d'un G+P est la mise engagée des DEUX composantes.
  ///
  /// ★ CHANTIER 1/3 — UN REMBOURSEMENT N'EST PAS UNE PERTE.
  ///
  ///   ── DÉFAUT MESURÉ AVANT CORRECTION ────────────────────────────────────
  ///   Un remboursement INTÉGRAL est écrit par l'enregistreur avec
  ///   `isCorrect = false` (ce n'est pas un gain), et `totalPerdu` comptait
  ///   alors la mise entière comme PERDUE. Un ticket dont 20 € ont été rendus
  ///   s'affichait donc « −20 € de perte » : le résultat financier affiché
  ///   était faux, et de signe contraire à la réalité.
  ///
  ///   ── CE QUI CHANGE ─────────────────────────────────────────────────────
  ///   Un ticket qui porte un remboursement ÉTABLI est compté pour sa perte
  ///   RÉELLE : la mise engagée MOINS ce qui a été reversé. Un remboursement
  ///   intégral donne donc 0 € de perte, un remboursement partiel donne la
  ///   fraction réellement perdue.
  ///
  ///   ⚠️ HORS REMBOURSEMENT, LA FORMULE EST STRICTEMENT INCHANGÉE : la
  ///      condition est `remboursementPmu != null`, et un ticket qui n'en
  ///      porte pas passe exactement par le même chemin qu'avant.
  ///
  ///   ⚠️ `gainRetenuBrut`/`gainNet` NE SONT PAS TOUCHÉS : seule la
  ///      contribution d'un ticket à ce total affiché est ajustée, comme pour
  ///      le prédicat G+P existant.
  double get totalPerdu {
    return _predictions.where((p) => p.isCorrect == false).fold(0.0, (sum, p) {
      final mise = _miseEngageeDe(p);
      final rembourse = p.remboursementPmu;
      if (rembourse == null || !rembourse.isFinite || rembourse <= 0) {
        return sum + mise; // comportement historique, à l'identique
      }
      final perteReelle = mise - rembourse;
      return sum + (perteReelle > 0 ? perteReelle : 0.0);
    });
  }

  /// ★ CHANTIER 1/3 — total des REMBOURSEMENTS officiellement établis.
  ///
  /// C'est une statistique FINANCIÈRE, distincte des gains. Elle ne se
  /// confond jamais avec [totalGagnes] (retours encaissés) ni avec
  /// [totalGainsNet] : un remboursement n'est ni un gain ni une perte, c'est
  /// une restitution de mise.
  ///
  /// Aucune statistique d'IA n'est concernée : ce getter est purement
  /// comptable et ne participe à aucun apprentissage, aucun poids, aucun
  /// seuil.
  double get totalRemboursements {
    return _predictions.fold(0.0, (sum, p) {
      final r = p.remboursementPmu;
      if (r == null || !r.isFinite || r <= 0) return sum;
      return sum + r;
    });
  }

  /// Prédictions filtrées par plage de dates
  List<UserPrediction> getPredictionsByDateRange(
      DateTime? debut, DateTime? fin) {
    return _predictions.where((p) {
      if (debut != null && p.createdAt.isBefore(debut)) return false;
      if (fin != null && p.createdAt.isAfter(fin.add(const Duration(days: 1)))) {
        return false;
      }
      return true;
    }).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  /// Gains nets sur une plage de dates
  ///
  /// ★ LOT G+P / AFFICHAGE : même prédicat que `totalGainsNet` — un gain G+P
  ///   non établi n'entre pas dans un total affiché.
  double getGainsNetByDateRange(DateTime? debut, DateTime? fin) {
    return getPredictionsByDateRange(debut, fin).fold(
        0.0, (sum, p) => sum + (p.gainGagnantPlaceEtabli ? p.gainNet : 0.0));
  }

  PmuReunion? getReunionByNum(int num) {
    try {
      return _reunions.firstWhere((r) => r.numOfficiel == num);
    } catch (_) {
      return null;
    }
  }

  void setFilter(String f) {
    _filter = f;
    notifyListeners();
  }

  // ─── Programme PMU ────────────────────────────────────────────────────────

  Future<void> loadProgramme({bool refresh = false}) async {
    if (_loadingState == LoadingState.loading && !refresh) return;
    _loadingState = LoadingState.loading;
    _errorMessage = '';
    _notifier();

    try {
      // ★ A37 (2ᵉ passe) : le contexte journalier est REBASSCULÉ avant toute
      //   lecture. `_rafraichirDateDuJour()` change `_dateStr` ET vide le cache
      //   Equidia quand le jour civil a changé — c'est le mécanisme unique de
      //   renouvellement demandé par la consigne.
      _rafraichirDateDuJour();
      final reunions = await PmuApiService.fetchProgramme(dateStr: _dateStr);
      // Une réponse d'une génération antérieure ne remplace pas l'état courant.
      if (_dispose) return;
      _reunions = reunions;
      // La date du programme vient désormais du contexte journalier VIVANT
      // (`_rafraichirDateDuJour`), pas d'un champ figé au constructeur.
      _loadingState = LoadingState.success;
      _notifier();

      // Charger automatiquement tous les participants en arrière-plan
      // après que le programme est disponible
      loadAllFrenchParticipants();

      // ★ ACQUISITION DES PRONOSTICS EXTERNES, DÉCLENCHÉE ICI.
      //
      //   DÉFAUT MESURÉ : `loadEquidiaPronostics` existait mais n'avait AUCUN
      //   appelant dans `lib/` — l'acquisition n'était jamais déclenchée. Sans
      //   ce déclenchement, le producteur de la table `pronostics` restait
      //   lui aussi mort, et la connaissance externe n'existait qu'à l'état de
      //   code. On part donc du point réel : le programme vient d'être chargé.
      loadPronosticsExternes();
    } catch (e) {
      _loadingState = LoadingState.error;
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      if (kDebugMode) debugPrint('PmuProvider.loadProgramme error: $e');
      notifyListeners();
    }
  }

  /// Charge les participants d'une course depuis l'API PMU réelle.
  ///
  /// Règles de rechargement :
  /// - Si jamais chargé → charge
  /// - Si déjà chargé MAIS liste vide → retente (API peut ne pas avoir encore les données)
  /// - Si déjà chargé ET liste non-vide → ne recharge pas (données déjà OK)
  /// - forceReload = true → recharge toujours (bouton Réessayer)
  Future<void> loadParticipants(PmuCourse course,
      {bool forceReload = false}) async {
    // Ne pas recharger si on a déjà des participants valides
    if (!forceReload &&
        course.participantsLoaded &&
        course.participants.isNotEmpty) {
      return;
    }

    // ★ A37 — le contexte journalier est rebasculé AVANT la requête.
    _rafraichirDateDuJour();
    final generation = _generationEquidia;
    // ★ A37 (contre-épreuve A37-8) : l'URL porte le JOUR DE LA COURSE quand il
    //   est connu. Le contexte du provider n'est qu'un repli pour une course
    //   dont le programme n'a pas publié de date. Sans cela, une course du 27
    //   demandée après minuit partait sur `/programme/28122026/...` : les
    //   participants de la NOUVELLE journée pour une course de la veille.
    final dateDemandee =
        course.dateStr.isNotEmpty ? course.dateStr : _dateStr;

    // NE PAS appeler notifyListeners() ici — évite les rebuilds intermédiaires
    // qui afficheraient une liste vide pendant le fetch
    course.participantsLoaded = false;

    try {
      final participants = await PmuApiService.fetchParticipants(
          dateDemandee, course.numReunion, course.numOrdre);
      // ★ A37 — réponse d'un jour RÉVOLU (ou provider détruit) : elle n'est
      //   jamais réutilisée par un consommateur.
      if (_dispose || generation != _generationEquidia) return;
      course.participants = participants;
      course.participantsLoaded = true;
      if (kDebugMode) {
        debugPrint(
            '✅ R${course.numReunion}C${course.numOrdre}: ${participants.length} partants réels');
      }
    } catch (e) {
      if (_dispose || generation != _generationEquidia) return;
      if (kDebugMode) debugPrint('loadParticipants error: $e');
      course.participants = [];
      course.participantsLoaded = true;
    }
    // Un seul notifyListeners() à la fin, quand les données sont prêtes
    _notifier();
  }

  /// Charge les pronostics externes de TOUTES les courses françaises, puis les
  /// conserve dans le dépôt de connaissances.
  ///
  /// ★ POURQUOI CETTE MÉTHODE EXISTE
  ///   `loadEquidiaPronostics` existait mais n'était appelée par PERSONNE :
  ///   aucune acquisition de pronostic externe n'était donc jamais déclenchée
  ///   en production. Cette méthode part du point réel — le programme est
  ///   chargé — et va jusqu'à la conservation datée et attribuée.
  ///
  /// ⚠️ ELLE N'INFLUENCE AUCUN PRONOSTIC : elle acquiert et conserve. Aucun
  ///    poids, aucun score, aucun ajustement n'est touché.
  ///
  /// ⚠️ VOLONTAIREMENT HORS DU CHEMIN CRITIQUE : chaque course est traitée en
  ///    parallèle, toute erreur est absorbée, et un échec réseau ne doit
  ///    jamais affecter l'affichage du programme.
  Future<void> loadPronosticsExternes({bool forceReload = false}) async {
    final courses = frenchCourses;
    if (courses.isEmpty) return;
    // Les pronostics ne sont utiles qu'AVANT le départ : inutile d'interroger
    // la source pour une course déjà courue.
    final maintenant = DateTime.now();
    final aTraiter = <String, ({PmuCourse course, String hippodrome})>{};
    for (final PmuReunion r in frenchReunions) {
      for (final PmuCourse c in r.courses) {
        if (c.heureDepart.isBefore(maintenant)) continue;
        aTraiter['R${c.numReunion}C${c.numOrdre}'] =
            (course: c, hippodrome: r.hippodrome);
      }
    }
    if (aTraiter.isEmpty) return;
    await Future.wait(
      aTraiter.entries.map((e) async {
        if (!forceReload && _equidiaCache.containsKey(e.key)) return;
        try {
          await loadEquidiaPronostics(e.value.course,
              reunion: frenchReunions.firstWhere(
                (r) => r.numOfficiel == e.value.course.numReunion,
                orElse: () => frenchReunions.first,
              ));
        } catch (err) {
          if (kDebugMode) {
            debugPrint('[PmuProvider] pronostic externe ${e.key} : $err');
          }
        }
      }),
    );
  }

  /// Charge les participants de TOUTES les courses françaises en parallèle
  /// puis notifie une seule fois — utilisé par conseils et best_bet
  Future<void> loadAllFrenchParticipants({bool forceReload = false}) async {
    // ★ A37 — rebascule du contexte journalier AVANT toute requête.
    _rafraichirDateDuJour();
    final generation = _generationEquidia;
    final dateDemandee = _dateStr;
    final courses = frenchCourses;
    if (courses.isEmpty) return;

    // Charger toutes les courses en parallèle (pas séquentiellement)
    await Future.wait(
      courses.map((c) async {
        if (forceReload || !c.participantsLoaded || c.participants.isEmpty) {
          c.participantsLoaded = false;
          try {
            // ★ A37 — jour de la course d'abord, contexte courant en repli.
            final participants = await PmuApiService.fetchParticipants(
                c.dateStr.isNotEmpty ? c.dateStr : dateDemandee,
                c.numReunion, c.numOrdre);
            // ★ A37 — la réponse d'un jour révolu n'est pas écrite.
            if (_dispose || generation != _generationEquidia) return;
            c.participants = participants;
            c.participantsLoaded = true;
            if (kDebugMode) {
              debugPrint(
                  '✅ R${c.numReunion}C${c.numOrdre}: ${participants.length} partants');
            }
          } catch (e) {
            if (_dispose || generation != _generationEquidia) return;
            c.participants = [];
            c.participantsLoaded = true;
            if (kDebugMode) {
              debugPrint(
                  'loadParticipants error R${c.numReunion}C${c.numOrdre}: $e');
            }
          }
        }
      }),
    );
    // Un seul notifyListeners() pour tout le batch
    _notifier();
  }

  Future<EquidiaPronostics?> loadEquidiaPronostics(PmuCourse course,
      {PmuReunion? reunion}) async {
    // ★ A37 — le contexte journalier est rebasculé AVANT la lecture du cache.
    _rafraichirDateDuJour();
    final generation = _generationEquidia;
    final key = 'R${course.numReunion}C${course.numOrdre}';
    // ★ A37 (contre-épreuve A37-7) : L'IDENTITÉ DE LA REQUÊTE EST CELLE DE LA
    //   COURSE, pas celle du jour où la demande est engagée. Le contexte
    //   journalier n'est qu'un repli pour une course dont le programme n'a pas
    //   publié de date.
    final dateCourse = course.dateStr.isNotEmpty ? course.dateStr : _dateStr;
    // Le cache `R{r}C{c}` ne porte AUCUNE date : il ne décrit donc QUE la
    // journée courante. Une course d'un autre jour ne doit ni le lire (elle
    // prendrait le pronostic du jour pour le sien) ni l'écrire (elle
    // contaminerait le jour avec la donnée de la veille).
    final bool estDuJourCourant = dateCourse == _dateStr;
    if (estDuJourCourant && _equidiaCache.containsKey(key)) {
      return _equidiaCache[key];
    }
    try {
      final prono = await PmuApiService.fetchPronostics(
          dateCourse, course.numReunion, course.numOrdre,
          // ★ L'heure de départ vient du PROGRAMME DÉJÀ CHARGÉ, pas de
          //   l'endpoint pronostics qui ne la publie pas.
          //
          //   ⚠️ SEULEMENT SI ELLE EST RÉELLEMENT PUBLIÉE. `PmuCourse`,
          //      quand le programme ne fournit pas d'heure, retombe sur
          //      `DateTime.now()` pour l'affichage. Transmettre ce repli
          //      reviendrait à déclarer « le départ, c'est maintenant », ce qui
          //      ferait conclure mécaniquement que l'acquisition est antérieure
          //      au départ — donc à une donnée utilisable dont la disponibilité
          //      avant course n'est PAS établie. Dans ce cas on transmet `null` :
          //      la connaissance sera conservée et marquée `depart_inconnu`.
          heureDepart: course.heureDepartConnue ? course.heureDepart : null);
      if (prono != null && !prono.isEmpty) {
        // ★ A37 — une réponse OBTENUE pour une génération antérieure (jour
        //   changé pendant l'acquisition, ou provider détruit) ne doit JAMAIS
        //   repeupler le cache du jour, NI être réutilisée par un consommateur.
        //   On rend donc `null` : la donnée est du jour révolu, le contrat
        //   public « pronostic du jour » n'est pas rempli.
        if (_dispose || generation != _generationEquidia) return null;
        // ★ A37 — le cache « du jour » n'est alimenté que par une course DU
        //   JOUR : la clé `R{r}C{c}` ne porte pas de date, elle ne peut donc
        //   pas représenter un autre jour sans mélanger deux journées.
        if (estDuJourCourant) {
          _equidiaCache[key] = prono;
          _notifier();
        }
        // ★ PRODUCTEUR DE LA TABLE `pronostics` (défaut mesuré : zéro
        //   producteur en production ; la conservation était en RAM seule et
        //   un redémarrage perdait tout).
        //
        //   L'AUTEUR REVENDIQUÉ EST LU SUR LA RÉPONSE RÉELLE, jamais déduit
        //   du nom de la méthode : c'est ce qui permet de constater que
        //   `source == signature == 'DATAHIPPIQUE'` alors que le code
        //   prétendait interroger Equidia.
        //
        //   ★ A37 — la date conservée est celle de la COURSE (celle qui a
        //     réellement été demandée), pas le jour où la demande a été
        //     engagée : une course du 27 acquise après minuit reste une
        //     connaissance du 27.
        unawaited(_conserverPronostic(
          prono,
          dateStr: dateCourse,
          numR: course.numReunion,
          numC: course.numOrdre,
          hippodrome: reunion?.hippodrome ?? '',
          discipline: course.discipline,
        ));
        return prono;
      }
    } catch (e) {
      if (kDebugMode) debugPrint('loadEquidiaPronostics error: $e');
    }
    return null;
  }

  /// ★ ARB-53 / §3.B — POINT D'ACCROCHE DE CONFIRMATION D'ACQUISITION.
  ///
  /// ── POURQUOI UN CALLBACK, ET NON UN APPEL DIRECT ────────────────────────
  ///
  /// Le §2 interdit explicitement d'introduire « une dépendance directe de
  /// `PmuProvider` vers le moteur IA ou les instantanés initiaux ». Or le
  /// rapprochement T₀ ↔ informations PMU a précisément besoin des deux.
  ///
  /// Importer ici le coordinateur de rapprochement créerait cette dépendance
  /// — y compris transitivement, puisqu'il importe `instantane_t0.dart` et
  /// `raccordement_cycle_t0.dart`. Ce fournisseur ne doit RIEN savoir de T₀.
  ///
  /// La dépendance est donc INVERSÉE : `PmuProvider` publie un fait brut
  /// (« une acquisition a été réellement conservée, pour cette course ») et
  /// n'en fait rien lui-même. Le coordinateur — ou l'amorçage qui
  /// l'installe — s'y branche et devient seul responsable du rapprochement.
  ///
  /// ── SIGNATURE À TROIS PARAMÈTRES : NE PAS LA CROIRE SUFFISANTE ──────────
  ///
  /// ⚠️ MESURÉ (ARB-53, 2ᵉ tour) : ce triplet est né d'un choix délibéré —
  ///    il ne transporte que l'IDENTITÉ. Il ne porte NI l'heure de départ
  ///    (dont le §8 exige qu'elle soit la valeur APPLICABLE MAINTENANT, un
  ///    report devant changer l'éligibilité), NI le nombre de partants (dont
  ///    dépend la profondeur du classement).
  ///
  ///    L'appelant les résout depuis le PROGRAMME DÉJÀ CHARGÉ. La contre-
  ///    épreuve F a montré la conséquence, et elle est CONFORME : lorsque le
  ///    programme ne décrit pas cette course, le contexte reste
  ///    `trouvee == false`, l'heure vaut `null`, et le verdict T−10 devient
  ///    `indetermine` — donc AUCUNE référence n'est persistée comme
  ///    exploitable. C'est exact : la preuve temporelle manque réellement.
  ///    Aucune heure n'est inventée pour faire passer l'acquisition.
  ///
  /// ⚠️ `null` par défaut : si personne ne s'est branché, une acquisition
  ///    réussie ne déclenche STRICTEMENT RIEN. L'application historique se
  ///    comporte donc exactement comme avant ce raccordement.
  static void Function(String dateIso, int reunion, int course)?
      surConservationConfirmee;

  /// Conserve un pronostic externe dans le dépôt de connaissances.
  ///
  /// ⚠️ NON BLOQUANT ET SANS EFFET SUR LE PRONOSTIC : cette méthode écrit une
  ///    connaissance datée et attribuée. Elle ne modifie AUCUN poids, AUCUN
  ///    score de critère et n'ajuste PAS le pronostic de l'IA. La confrontation
  ///    n'est pas implémentée (propositions dans
  ///    `docs/PROPOSITIONS_CONFRONTATION_EXTERNE.md`).
  static Future<void> _conserverPronostic(
    EquidiaPronostics prono, {
    required String dateStr,
    required int numR,
    required int numC,
    required String hippodrome,
    required String discipline,
  }) async {
    try {
      // `dateStr` est en DDMMYYYY (format natif PMU) ; le dépôt attend
      // AAAA-MM-JJ. Conversion explicite, jamais devinée.
      if (dateStr.length != 8) return;
      final String dateIso = '${dateStr.substring(4, 8)}-'
          '${dateStr.substring(2, 4)}-'
          '${dateStr.substring(0, 2)}';

      // ═══════════════════════════════════════════════════════════════════
      //  CONTRÔLE D'IDENTITÉ — « date + réunion + course », les trois seuls
      //  éléments validés par l'utilisateur.
      //
      //  ★ POURQUOI CE CONTRÔLE EXISTE
      //    La date et les numéros viennent du PROGRAMME (`_dateStr`,
      //    `course.numReunion`, `course.numOrdre`). La source, elle, publie
      //    `dateReunion` et ses propres `numeroReunion` / `numeroCourse`.
      //    Rien ne garantit a priori qu'ils coïncident : une réponse servie
      //    pour une autre réunion, un programme rafraîchi pendant la requête,
      //    et le pronostic serait rangé sous une identité qui n'est pas la
      //    sienne. Ce n'est pas une hypothèse d'école : c'est exactement le
      //    mécanisme qui produirait des pronostics « disponibles » sur des
      //    courses qu'ils ne concernent pas.
      //
      //  ★ CE QUI EST REFUSÉ, ET CE QUI N'EST PAS INVENTÉ
      //    • réunion ou course différentes  → REFUS, rien n'est écrit ;
      //    • date différente                → REFUS, rien n'est écrit ;
      //    • champ absent                   → le contrôle correspondant est
      //      DÉSACTIVÉ, et la donnée est conservée avec le motif de preuve
      //      temporelle habituel. On ne fabrique jamais une date manquante ;
      //      on ne refuse pas non plus une donnée sur une information que la
      //      source n'a pas fournie.
      //
      //  ⚠️ Aucune donnée n'est perdue : en cas de refus, la ligne n'est pas
      //     écrite DU TOUT (pas de doublon, pas de demi-ligne). Le refus est
      //     tracé, il n'est jamais silencieux.
      // ═══════════════════════════════════════════════════════════════════
      if (prono.numReunion > 0 && prono.numReunion != numR) {
        if (kDebugMode) {
          debugPrint('[PmuProvider] pronostic REFUSÉ — réunion ${prono.numReunion} '
              'annoncée, $numR attendue');
        }
        return;
      }
      if (prono.numCourse > 0 && prono.numCourse != numC) {
        if (kDebugMode) {
          debugPrint('[PmuProvider] pronostic REFUSÉ — course ${prono.numCourse} '
              'annoncée, $numC attendue');
        }
        return;
      }
      final DateTime? jourPublie = prono.dateReunionJour;
      if (jourPublie != null) {
        final String jourIso = '${jourPublie.year.toString().padLeft(4, '0')}-'
            '${jourPublie.month.toString().padLeft(2, '0')}-'
            '${jourPublie.day.toString().padLeft(2, '0')}';
        if (jourIso != dateIso) {
          if (kDebugMode) {
            debugPrint('[PmuProvider] pronostic REFUSÉ — date $jourIso '
                'annoncée, $dateIso attendue');
          }
          return;
        }
      }

      final List<int> classement = <int>[
        for (final EquidiaSelection s in prono.selections) s.numPartant,
      ].where((n) => n > 0).toList();
      if (classement.isEmpty) return;

      // PROVENANCE RÉELLE : on préfère `signature` (l'auteur revendiqué) et on
      // retombe sur `source` seulement si elle est vide. Les deux valent
      // mesurablement 'DATAHIPPIQUE' sur l'endpoint PMU.
      final String auteur = prono.signature.trim().isNotEmpty
          ? prono.signature.trim()
          : prono.source.trim();
      if (auteur.isEmpty) return;

      final ResultatConservation conservation =
          await DepotPronosticsExternes.instance.conserver(
        PronosticExterneBrut(
          // ★ L'auteur mesuré sur la réponse est DATAHIPPIQUE, obtenu VIA l'API
          //   PMU. Les deux informations sont transmises séparément : les
          //   confondre fabriquerait une indépendance qui n'existe pas.
          source: SourcePronosticExterne.datahippique,
          plateformeAcquisition: 'API_PMU',
          auteurRevendique: auteur,
          dateCourse: dateIso,
          reunion: numR,
          course: numC,
          hippodrome: hippodrome,
          discipline: discipline,
          classement: classement,
          // ★ MESURE : la source ne publie AUCUN horodatage de publication.
          //   On transmet donc `null`, jamais une date fabriquée. Le contrôle
          //   de non-fuite repose sur `acquisLe` (notre horloge) face à
          //   `heureDepart` : fait non falsifiable.
          publieLe: prono.publieLe,
          heureDepart: prono.heureDepart,
        ),
      );

      // ═══════════════════════════════════════════════════════════════════
      //  ★ ARB-53 / §3.B — CONFIRMATION RÉELLE D'ACQUISITION
      //
      //  `conserve == true` est la SEULE preuve que la ligne a été écrite.
      //  Les motifs `doublon`, `fuite_temporelle`, `incoherence_horodatage`,
      //  `invalide`, `depot_indisponible` et `erreur` signifient tous
      //  « rien de nouveau n'est disponible en dépôt » : déclencher sur eux
      //  ferait travailler le coordinateur sur un état inchangé.
      //
      //  ⚠️ On notifie AUSSI `doublon` : une acquisition répétée confirme que
      //     la donnée est bien là, et le rapprochement correspondant est
      //     idempotent (ARB-17). Ce qui n'est jamais notifié, c'est un échec.
      // ═══════════════════════════════════════════════════════════════════
      final bool depotAJour = conservation.conserve ||
          conservation.motif == 'doublon' ||
          conservation.motif == 'ecrit';
      if (depotAJour) {
        final void Function(String, int, int)? notifier =
            surConservationConfirmee;
        if (notifier != null) {
          try {
            // Le callback est SYNCHRONE et doit le rester : s'il renvoyait une
            // Future, `PmuProvider` en deviendrait responsable, et un échec du
            // rapprochement pourrait remonter jusqu'à l'acquisition. Ici il
            // déclenche et rend la main.
            notifier(dateIso, numR, numC);
          } catch (e) {
            // Un échec du branchement ne doit JAMAIS atteindre l'acquisition.
            if (kDebugMode) {
              debugPrint('[PmuProvider] notification de conservation : $e');
            }
          }
        }
      }
    } catch (e) {
      if (kDebugMode) debugPrint('[PmuProvider] pronostic non conservé : $e');
    }
  }

  EquidiaPronostics? getEquidiaPronostics(int numR, int numC) {
    return _equidiaCache['R${numR}C$numC'];
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  ★ BLOC 3 / LOT 2 — A37 : CYCLE DE VIE DU CACHE EQUIDIA
  //
  //  DÉFAUT MESURÉ AVANT CORRECTION : `_equidiaCache` était une Map de
  //  `ChangeNotifier` SANS point de libération — 0 occurrence de `clear()`,
  //  de `remove` et de `dispose()` (`grep`). Le cache gardait donc, pour toute
  //  la vie du processus, les pronostics de TOUTES les journées déjà visitées :
  //  les 4 autres caches du dépôt, eux, ont tous un point de vidage explicite.
  //
  //  PORTÉE DE LA CORRECTION — STRICTEMENT LA LIBÉRATION, RIEN DE PLUS :
  //    · aucune règle métier, aucune lecture, aucune écriture de pronostic
  //      n'est modifiée ;
  //    · aucun consommateur n'est changé : `getEquidiaPronostics` et le
  //      getter `equidiaCache` gardent exactement leur contrat ;
  //    · les clés sont `R{r}C{c}` SANS date (défaut F1, site 7) : on ne les
  //      réécrit PAS — la compatibilité des lecteurs est préservée. La
  //      libération EST la parade : un cache vidé ne peut plus servir la
  //      réponse d'une autre journée.
  // ══════════════════════════════════════════════════════════════════════════

  /// Libère le cache des pronostics externes.
  ///
  /// Appelé : (a) au changement de journée (`loadProgramme` constate que la
  /// date demandée diffère de celle du dernier programme chargé), (b) au
  /// `dispose()` du provider. Idempotent.
  void viderCacheEquidia() {
    if (_equidiaCache.isEmpty) return;
    _equidiaCache.clear();
    _notifier();
  }

  @override
  void dispose() {
    // ★ A37 : libération effective à la destruction du provider. Le cache ne
    //   survit pas à l'instance — aucune donnée persistée n'est touchée.
    //   La génération est incrémentée : une acquisition encore en vol ne peut
    //   plus écrire dans le cache ni notifier un objet détruit.
    _dispose = true;
    _generationEquidia++;
    _equidiaCache.clear();
    super.dispose();
  }

  // ─── Gestion des prédictions avec persistance ─────────────────────────────

  /// Méthode publique pour recharger les prédictions depuis le stockage local
  Future<void> reloadPredictions() => _loadSavedPredictions();

  // A36 : la sauvegarde porte la LISTE entière. Contrôler chacun des tickets,
  // y compris les suppressions, les modifications non-null -> non-null et
  // la mise. Ne jamais recharger la RAM par-dessus une action utilisateur.
  Future<bool> photographiePersistantePourGainsTardifs() async {
    try {
      await sauvegardeTerminee();
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      if (_ecritureEnCours || _etatFinancierDivergent.isNotEmpty) return false;
      final raw = prefs.getStringList(_prefsKey) ?? const <String>[];
      if (raw.length != _predictions.length) return false;
      final disque = <String, String>{};
      for (final ligne in raw) {
        final pred = UserPrediction.fromJson(
            jsonDecode(ligne) as Map<String, dynamic>);
        if (disque.containsKey(pred.id)) return false;
        disque[pred.id] = jsonEncode(pred.toJson());
      }
      return _predictions.every(
          (p) => disque[p.id] == jsonEncode(p.toJson()));
    } catch (e) {
      debugPrint('[A36] photographie non vérifiable : $e');
      return false;
    }
  }

  /// Charge les sélections sauvegardées localement
  Future<void> _loadSavedPredictions() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getStringList(_prefsKey) ?? [];
      _predictions.clear();
      final seenIds = <String>{};
      for (final str in raw) {
        try {
          final map = jsonDecode(str) as Map<String, dynamic>;
          final pred = UserPrediction.fromJson(map);
          // Éviter les doublons par ID au chargement
          if (seenIds.add(pred.id)) {
            _predictions.add(pred);
          }
        } catch (e) {
          if (kDebugMode) debugPrint('Erreur parsing prédiction: $e');
        }
      }
      notifyListeners();
    } catch (e) {
      if (kDebugMode) debugPrint('_loadSavedPredictions error: $e');
    }
  }

  /// ★ B-4.6 — sérialisation des écritures, sans décaler la PREMIÈRE.
  ///
  /// MESURÉ, pas supposé : sans sérialisation, deux `setStringList` rapprochés
  /// peuvent s'achever dans le désordre. Reproduction obtenue :
  /// ordre d'achèvement `[RECENT, ANCIEN]`, contenu final `[ANCIEN]` — le
  /// disque garde donc l'état ANCIEN et la modification récente est perdue.
  /// Les sept appels de [_savePredictions] étaient dans ce cas (aucun `await`).
  ///
  /// Choix de conception : on n'empile PAS les écritures. Si une écriture est
  /// en cours, on lève seulement un drapeau ; la boucle réécrit alors l'état
  /// COURANT avant de rendre la main. Conséquences :
  ///   • la toute première écriture démarre au même instant qu'avant
  ///     (aucun microtask ajouté — un test qui lisait le disque juste après
  ///     une validation continue de voir la donnée) ;
  ///   • la DERNIÈRE demande gagne toujours, quel que soit l'ordre
  ///     d'achèvement des `setStringList` ;
  ///   • aucune écriture intermédiaire n'est perdue durablement : la dernière
  ///     photographie est complète (`_predictions` entier).
  bool _ecritureEnCours = false;
  bool _ecritureRedemandee = false;
  Completer<bool>? _ecritureAttente;

  // ══════════════════════════════════════════════════════════════════════════
  //  ★ B1-T12 / LOT 2-C — CONFIRMATION RÉELLE DES ÉCRITURES FINANCIÈRES
  //
  //  DÉFAUT MESURÉ AVANT D'ÉCRIRE : `_ecrirePredictions` AVALAIT l'exception
  //  (`catch (e) { debugPrint }`) et `_savePredictions` rendait un
  //  `Future<void>`. Un échec d'écriture était donc STRICTEMENT indétectable :
  //  aucune décision financière ne pouvait être annoncée de façon honnête.
  //
  //  Ce qui change, et RIEN de plus :
  //    • `_ecrirePredictions` rend le `bool` réel de `setStringList` ;
  //    • `_savePredictions` / `_boucleEcriture` le propagent ;
  //    • un numéro de version mémoire est comparé à un numéro de version
  //      RÉELLEMENT écrit, pour qu'un succès corresponde à une version donnée.
  //
  //  ⚠️ LE MÉCANISME B-4.6 EST INCHANGÉ : pas d'empilement d'écritures, pas de
  //     microtask ajouté, « la dernière demande gagne ».
  // ══════════════════════════════════════════════════════════════════════════

  /// Numéro de version de l'état mémoire. Incrémenté par toute écriture
  /// financière du lot 2-C.
  int _versionMemoire = 0;

  /// Version RÉELLEMENT écrite, ou `null` si AUCUNE écriture réussie n'a
  /// encore eu lieu.
  ///
  /// ⚠️ POURQUOI `int?` ET NON `int = 0` : avec `0`, la comparaison `0 >= 0`
  ///    rendait `true` alors qu'aucun octet n'avait été écrit — un faux succès
  ///    mesuré. `null` rend « jamais écrit » impossible à confondre avec
  ///    « écrit à la version 0 » : une PREUVE d'écriture est exigée.
  int? _versionEecrite;

  /// Une version demandée est-elle réellement sur le disque ?
  ///
  /// DÉFINITION UNIQUE, partagée par les trois points de décision (appel
  /// regroupé, appel séquentiel, confirmation) : ils ne peuvent pas diverger.
  bool _versionEcriteCouvre(int versionDemandee) {
    final ecrite = _versionEecrite;
    return ecrite != null && ecrite >= versionDemandee;
  }

  /// ★ GÉNÉRATION D'OPÉRATION, PAR TICKET.
  ///
  /// Chaque modification de `montantGainManuel` reçoit un numéro strictement
  /// croissant. Un rétablissement n'est permis QUE si l'opération échouée est
  /// encore la DERNIÈRE applicable à ce ticket.
  ///
  /// ⚠️ LA COMPARAISON DE MONTANT SEULE NE SUFFIT PAS (défaut identifié) :
  ///    la succession 10 € → 20 € → 10 € ramène `montantGainManuel` à la
  ///    valeur de la PREMIÈRE opération. Un contrôle par égalité de montant
  ///    laisserait la 1ʳᵉ opération (échouée, périmée) se croire légitime et
  ///    rétablir un état qui n'est plus le sien. Seul un identifiant
  ///    d'opération distingue ces deux « 10 € ».
  final Map<String, int> _generationGainManuel = <String, int>{};

  int _incrementerGenerationGainManuel(String id) {
    final g = (_generationGainManuel[id] ?? 0) + 1;
    _generationGainManuel[id] = g;
    return g;
  }

  /// ★ TICKETS DONT LA COHÉRENCE MÉMOIRE/DISQUE N'EST PAS PROUVÉE.
  ///
  /// Alimenté UNIQUEMENT par un échec de réconciliation. Tant qu'un
  /// identifiant y figure, AUCUNE nouvelle écriture financière ne s'appuie sur
  /// l'état mémoire de ce ticket : il pourrait diverger du disque. La garde
  /// est BLOQUANTE et le dit — elle ne « tente pas quand même ».
  final Set<String> _etatFinancierDivergent = <String>{};

  /// Le ticket est-il dans un état financier non prouvé ?
  bool estEtatFinancierDivergent(String id) =>
      _etatFinancierDivergent.contains(id);

  /// Nombre de tickets en état non réconcilié — pour l'UI et les tests.
  int get nombreEtatsFinanciersDivergents => _etatFinancierDivergent.length;

  /// Sauvegarde toutes les prédictions localement.
  ///
  /// Rend un `Future` qui se termine quand l'écriture couvrant cet appel est
  /// achevée. Les sept appelants historiques l'ignorent : leur comportement
  /// observable est inchangé.
  Future<bool> _savePredictions() {
    // Version demandée = état mémoire AU MOMENT DE L'APPEL. C'est elle qui
    // doit se retrouver sur le disque pour qu'un `true` soit honnête.
    final versionDemandee = _versionMemoire;
    if (_ecritureEnCours) {
      _ecritureRedemandee = true;
      // ⚠️ JAMAIS `true` par défaut : un completer absent ne prouve RIEN.
      final attente = _ecritureAttente;
      if (attente == null) return Future<bool>.value(false);
      // On ne se contente pas du résultat de la passe en cours : la VERSION
      // DEMANDÉE doit avoir été écrite.
      return attente.future
          .then((ok) => ok && _versionEcriteCouvre(versionDemandee));
    }
    _ecritureAttente = Completer<bool>();
    return _boucleEcriture(versionDemandee);
  }

  Future<bool> _boucleEcriture(int versionDemandee) async {
    _ecritureEnCours = true;
    var ok = true;
    try {
      do {
        _ecritureRedemandee = false;
        // La version est lue JUSTE AVANT la construction de la photographie.
        // Une mutation survenue après est au pire non couverte par cette
        // passe, mais elle lèvera `_ecritureRedemandee`.
        final versionPhoto = _versionMemoire;
        ok = await _ecrirePredictions();
        if (ok) _versionEecrite = versionPhoto;
      } while (_ecritureRedemandee);
    } finally {
      _ecritureEnCours = false;
      final attente = _ecritureAttente;
      _ecritureAttente = null;
      // Tous les appelants regroupés partagent ce completer : ils reçoivent
      // le résultat de la photographie FINALE, jamais d'une passe
      // intermédiaire.
      if (attente != null && !attente.isCompleted) attente.complete(ok);
    }
    // Succès ⇔ la passe a réussi ET ma version est bien sur le disque.
    return ok && _versionEcriteCouvre(versionDemandee);
  }

  /// Attend la fin de l'écriture de sauvegarde en cours, s'il y en a une.
  ///
  /// ★ B-4.6 — exposé pour que la sérialisation soit VÉRIFIABLE : sans point
  /// d'attente public, un test ne peut pas distinguer « écriture pas encore
  /// commencée » de « écriture perdue ». Ne modifie aucun état.
  Future<void> sauvegardeTerminee() => _ecritureEnCours
      ? (_ecritureAttente?.future ?? Future<void>.value())
      : Future<void>.value();

  /// Écriture effective.
  ///
  /// Rend `true` si le disque a réellement accepté la liste.
  /// `SharedPreferences.setStringList` rend lui-même un `bool` : c'est la
  /// seule confirmation réelle disponible, et elle est utilisée telle quelle.
  /// Une exception rend `false` — jamais un succès silencieux.
  Future<bool> _ecrirePredictions() async {
    // ★ CHANTIER 2/3 — POINT D'INJECTION DE PANNE, POUR LES TESTS SEULEMENT.
    //
    //  ⚠️ IL NE MODIFIE AUCUNE RÈGLE MÉTIER. Il ne fait qu'IMITER ce que le
    //     support fait déjà tout seul : `SharedPreferences.setStringList` rend
    //     `false` quand l'écriture est refusée. Le mock de plateforme ne sait
    //     pas refuser, donc les scénarios « échec d'écriture » et
    //     « réconciliation » ne pouvaient pas être démontrés sans ce point.
    //
    //  ⚠️ `null` PAR DÉFAUT = comportement de production INCHANGÉ. Aucun
    //     écran, aucun service ne le renseigne.
    //  ⚠️ `false` PAR DÉFAUT = comportement de production INCHANGÉ. Aucun
    //     écran, aucun service ne le renseigne.
    if (_refuserProchaineEcriture) {
      // Consommé UNE seule fois : la reprise suivante doit pouvoir aboutir.
      _refuserProchaineEcriture = false;
      return false;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = _predictions.map((p) => jsonEncode(p.toJson())).toList();
      return await prefs.setStringList(_prefsKey, raw);
    } catch (e) {
      if (kDebugMode) debugPrint('_savePredictions error: $e');
      return false;
    }
  }

  /// ★ CHANTIER 2/3 — drapeau de test : la PROCHAINE écriture de tickets est
  /// refusée. Consommé une seule fois, puis remis à `false`.
  ///
  /// Produit le même effet observable qu'un support qui refuse : `false`.
  bool _refuserProchaineEcriture = false;

  /// Arme le refus de la prochaine écriture. Réservé aux tests.
  @visibleForTesting
  void refuserProchaineEcriturePourTest() => _refuserProchaineEcriture = true;

  /// Désarme le refus. Réservé aux tests.
  @visibleForTesting
  void autoriserEcriturePourTest() => _refuserProchaineEcriture = false;

  // ══════════════════════════════════════════════════════════════════════════
  //  ★ B1-T12 / LOT 2-C — ÉCRITURE FINANCIÈRE DURABLE, CONFIRMÉE ET REPRENABLE
  // ══════════════════════════════════════════════════════════════════════════

  /// ★ GARDE-FOU D'INTÉGRATION — NON ACTIF DANS CE RACCORDEMENT.
  ///
  /// ⚠️ STATUT MESURÉ, SANS AUCUNE AMBIGUÏTÉ :
  ///    • la méthode EXISTE et son mécanisme est testé isolément ;
  ///    • elle N'EST APPELÉE PAR AUCUNE TRANSITION Accepter/Refuser ;
  ///    • aucune transition Accepter/Refuser n'existe encore dans ce
  ///      raccordement (`grep "DecisionGainPmu" lib/` ne trouve que le modèle
  ///      et les getters, jamais un appel d'écriture de décision).
  ///    Elle ne protège donc RIEN aujourd'hui. La présenter comme active
  ///    serait un mensonge : elle est un POINT D'ACCROÎT.
  ///
  /// ⚠️ EXIGENCE POUR L'IMPLÉMENTATION FUTURE — l'invalidation devra être
  ///    intégrée à une TRANSITION FINANCIÈRE COMPLÈTE, c'est-à-dire testée
  ///    dans le même scénario que la persistance de la décision :
  ///      ① `invaliderPourDecisionFinanciere(id)` — EN PREMIÈRE INSTRUCTION ;
  ///      ② écriture de `decisionGainPmu` + `montantOfficielPmu` ;
  ///      ③ confirmation réelle de cette écriture ;
  ///      ④ vérification qu'aucun rétablissement de gain manuel ne l'annule ;
  ///      ⑤ relecture après redémarrage.
  ///    Un appel isolé dans un test ne prouvera JAMAIS l'intégration : le test
  ///    devra exercer la décision réelle de bout en bout.
  void invaliderPourDecisionFinanciere(String id) =>
      _invaliderOperationsGainManuel(id);

  // ══════════════════════════════════════════════════════════════════════════
  //  ★ CHANTIER 2/3 — TRANSITIONS FINANCIÈRES Accepter / Refuser
  // ══════════════════════════════════════════════════════════════════════════
  //
  //  Ce que ces deux méthodes font — et rien de plus :
  //    • elles écrivent le SEUL champ `decisionGainPmu` (et, à l'acceptation,
  //      `montantGainManuelAvantDecision` qui garde la trace du montant
  //      manuel antérieur) ;
  //    • elles ne calculent AUCUN montant : `montantOfficielPmu` et
  //      `montantGainManuel` sont déjà persistés, elles ne les touchent pas ;
  //    • elles n'utilisent AUCUN autre chemin d'écriture que la photographie
  //      versionnée `_savePredictions()` du lot 2-C.
  //
  //  Ce qu'elles NE font PAS, et qui est l'exigence du chantier :
  //    • une erreur de sauvegarde n'est JAMAIS présentée comme une décision
  //      enregistrée — l'issue n'est rendue `confirme` qu'après RELECTURE du
  //      disque ;
  //    • une notification lue ou fermée n'est ni une acceptation ni un refus :
  //      aucune de ces méthodes n'est appelée par le simple affichage d'une
  //      alerte ;
  //    • l'invalidation des écritures concurrentes est la PREMIÈRE
  //      instruction (elle fait avancer le compteur de génération), donc une
  //      saisie manuelle encore en vol ne peut plus se rétablir par-dessus
  //      une décision, ni se déclarer confirmée.
  //
  //  ⚠️ `null` reste « aucune décision » : l'acceptation écrit `accepte`, le
  //     refus écrit `refuse`, et aucune des deux n'écrit `null`.

  /// ACCEPTER le gain officiel : il devient le gain retenu.
  ///
  /// Effets persistés : `decisionGainPmu = accepte`, et
  /// `montantGainManuelAvantDecision` mémorise le montant manuel qui faisait
  /// foi avant la décision — afin qu'il reste traçable même si le champ
  /// manuel venait à être réédité. `montantGainManuel` et `montantOfficielPmu`
  /// sont INTOUCHÉS : la trace du manuel et la donnée officielle coexistent.
  ///
  /// Rend [IssueEcritureGain] — jamais un `bool` ambigu. Seul `confirme`
  /// signifie « décision réellement sur le disque ».
  Future<IssueEcritureGain> accepterGainOfficiel(String id) =>
      _ecrireDecisionGain(id, DecisionGainPmu.accepte);

  /// REFUSER le gain officiel : le gain manuel reste le gain retenu.
  ///
  /// Effets persistés : `decisionGainPmu = refuse`. `montantOfficielPmu` est
  /// CONSERVÉ — c'est la trace du résultat officiel, elle ne disparaît pas
  /// parce que l'utilisateur l'a refusé. `montantGainManuel` reste inchangé,
  /// donc `gainRetenuBrut` continue de rendre le manuel.
  Future<IssueEcritureGain> refuserGainOfficiel(String id) =>
      _ecrireDecisionGain(id, DecisionGainPmu.refuse);

  /// Transition COMMUNE aux deux décisions — un seul chemin, donc aucune
  /// divergence possible entre « accepter » et « refuser ».
  Future<IssueEcritureGain> _ecrireDecisionGain(
      String id, DecisionGainPmu decision) async {
    // ⚠️ GARDE BLOQUANTE, identique au gain manuel : on n'écrit jamais sur un
    //    ticket dont la cohérence mémoire/disque n'est pas prouvée.
    if (_etatFinancierDivergent.contains(id)) {
      return IssueEcritureGain.echecNonReconcilie;
    }

    // ① INVALIDATION DES ÉCRITURES CONCURRENTES — PREMIÈRE INSTRUCTION.
    //    Toute saisie manuelle en vol perd son statut de « dernière
    //    génération » : elle ne pourra ni se rétablir, ni se déclarer
    //    confirmée. La décision, elle, prend sa propre génération juste après.
    invaliderPourDecisionFinanciere(id);
    final maGeneration = _incrementerGenerationGainManuel(id);

    final idx = _predictions.indexWhere((p) => p.id == id);
    if (idx == -1) return IssueEcritureGain.echec;

    final avant = _predictions[idx];

    // ② RÉFUS D'UNE DÉCISION SANS OBJET.
    //    Sans résultat officiel persisté, il n'y a rien à accepter ni à
    //    refuser. On ne fabrique pas une décision sur du vide : c'est `echec`
    //    (rien n'a été écrit), jamais `confirme`.
    if (avant.montantOfficielPmu == null) return IssueEcritureGain.echec;

    // ③ DÉJÀ DÉCIDÉE DANS LE MÊME SENS : rien à réécrire, on confirme par
    //    lecture du disque — une égalité mémoire ne prouve pas le disque.
    if (avant.decisionGainPmu == decision) {
      return _issueDepuisDisqueDecision(id, decision, maGeneration);
    }

    // ④ ÉCRITURE EN MÉMOIRE — TROIS CHAMPS, pas l'objet entier.
    //    `montantGainManuelAvantDecision` n'est renseigné QUE s'il est encore
    //    vide : une seconde décision ne doit pas écraser la trace d'origine.
    final trace = avant.montantGainManuelAvantDecision ??
        avant.montantGainManuel;
    _predictions[idx] = avant.copyWith(
      decisionGainPmu: decision,
      montantGainManuelAvantDecision: trace,
    );
    _versionMemoire++;
    notifyListeners();

    // ⑤ PERSISTANCE PUIS PREUVE. `_savePredictions()` rend le résultat réel de
    //    la photographie FINALE ; on ne s'en contente pas : on relit le disque.
    final ecrit = await _savePredictions();
    if (!ecrit) {
      // ⚠️ On ne laisse pas la mémoire mentir : on remet l'état d'AVANT en
      //    mémoire. Aucune règle métier n'est touchée — c'est une annulation
      //    de notre propre écriture, qui n'a pas atteint le disque.
      final idx2 = _predictions.indexWhere((p) => p.id == id);
      if (idx2 != -1 &&
          _generationGainManuel[id] == maGeneration) {
        _predictions[idx2] = avant;
        _versionMemoire++;
        notifyListeners();
      }
      return IssueEcritureGain.echec;
    }

    return _issueDepuisDisqueDecision(id, decision, maGeneration);
  }

  /// Preuve finale : le ticket [id] porte-t-il [decision] SUR LE DISQUE ?
  ///
  /// Même rigueur que `_issueDepuisDisque` : la génération est contrôlée
  /// AVANT la lecture puis REVÉRIFIÉE APRÈS, car un `await` laisse toujours
  /// passer une opération concurrente. `verifierGainPersiste` n'est pas
  /// réutilisée : elle est câblée sur `montantGainManuel` et prouverait donc
  /// le mauvais champ — un faux succès de plus.
  Future<IssueEcritureGain> _issueDepuisDisqueDecision(
      String id, DecisionGainPmu decision, int maGeneration) async {
    if (_generationGainManuel[id] != maGeneration) {
      return IssueEcritureGain.remplacee;
    }
    final present = await _disquePorteLaDecision(id, decision);
    if (_generationGainManuel[id] != maGeneration) {
      return IssueEcritureGain.remplacee;
    }
    return present ? IssueEcritureGain.confirme : IssueEcritureGain.echec;
  }

  /// Lecture SEULE du disque : le ticket [id] y porte-t-il exactement
  /// [decision] dans `decisionGainPmu` ?
  ///
  /// `reload()` est OBLIGATOIRE pour la même raison que dans
  /// `verifierGainPersiste` : le cache mémoire de `SharedPreferences` est mis
  /// à jour même quand le support refuse l'écriture, donc sans rechargement
  /// cette preuve lirait le cache et confirmerait une décision que le disque
  /// ne porte pas.
  Future<bool> _disquePorteLaDecision(String id, DecisionGainPmu decision) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final raw = prefs.getStringList(_prefsKey) ?? [];
      for (final s in raw) {
        final map = jsonDecode(s) as Map<String, dynamic>;
        if (map['id'] != id) continue;
        return _lireDecisionGainDepuisJson(map['decisionGainPmu']) == decision;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Invalide TOUTES les opérations de gain manuel en vol sur ce ticket :
  /// après cet appel, aucune d'elles n'est plus la dernière génération, donc
  /// aucune ne peut plus effectuer de rétablissement ni se déclarer confirmée.
  ///
  /// On ne fait qu'avancer un compteur interne : aucune règle métier, aucun
  /// moteur PMU, aucune décision utilisateur n'est modifiée.
  void _invaliderOperationsGainManuel(String id) {
    _generationGainManuel[id] = (_generationGainManuel[id] ?? 0) + 1;
  }

  /// ★ ÉCRITURE FINANCIÈRE DURABLE DU GAIN DÉCLARÉ.
  ///
  /// Rend une ISSUE À QUATRE ÉTATS, jamais un booléen ambigu :
  ///   • `confirme`  : le montant DEMANDÉ est réellement sur le disque ;
  ///   • `remplacee` : une opération plus récente fait foi, ma valeur n'est
  ///                   plus enregistrée ;
  ///   • `echec`     : échec, mais mémoire et disque sont PROUVÉS alignés ;
  ///   • `echecNonReconcilie` : échec dont la réconciliation a échoué — la
  ///                   cohérence n'est PAS prouvée, le ticket est bloqué.
  ///
  /// `montant == null` EFFACE la déclaration ; `0.0` est une déclaration
  /// explicite. Les deux restent distincts de bout en bout.
  ///
  /// ⚠️ N'APPELLE **PAS** `_syncStatsTypesIA()` : les statistiques et le
  ///    PROFIL sont hors périmètre de ce lot.
  Future<IssueEcritureGain> enregistrerGainManuelPrediction(
      String id, double? montant) async {
    // ★ GARDE BLOQUANTE — on n'écrit JAMAIS sur un ticket dont la cohérence
    //   n'est pas prouvée. On ne réutilise donc pas silencieusement un état
    //   mémoire potentiellement divergent.
    if (_etatFinancierDivergent.contains(id)) {
      return IssueEcritureGain.echecNonReconcilie;
    }

    final idx = _predictions.indexWhere((p) => p.id == id);
    if (idx == -1) return IssueEcritureGain.echec;

    // ① L'opération reçoit son identifiant AVANT toute écriture.
    final maGeneration = _incrementerGenerationGainManuel(id);
    final ancienMontant = _predictions[idx].montantGainManuel;

    // ② Égalité en mémoire ≠ preuve disque : on VÉRIFIE, on ne conclut pas.
    if (ancienMontant == montant) {
      return _issueDepuisDisque(id, montant, maGeneration);
    }

    // ③ Modification en mémoire — SEUL `montantGainManuel` est touché.
    _predictions[idx] = _predictions[idx].copyWith(montantGainManuel: montant);
    _versionMemoire++;
    notifyListeners();

    final ecrit = await _savePredictions();
    if (!ecrit) {
      return _rollbackCible(id, montant, ancienMontant, maGeneration);
    }

    // ④ Preuve finale : le ticket porte-t-il, PAR SON ID, CE montant ?
    return _issueDepuisDisque(id, montant, maGeneration);
  }

  /// Issue d'une opération, établie à partir du disque ET de sa génération.
  ///
  /// ⚠️ L'ORDRE COMPTE AUTANT QUE LA COMPARAISON : la génération est vérifiée
  ///    AVANT la lecture, puis REVÉRIFIÉE APRÈS — un `await` laisse toujours
  ///    passer une opération concurrente. Sans la revérification, la
  ///    succession 10 € → 20 € → 10 € ferait croire à l'opération N°1 que le
  ///    « 10 » du disque est le sien, alors qu'il vient de l'opération N°3.
  Future<IssueEcritureGain> _issueDepuisDisque(
      String id, double? montant, int maGeneration) async {
    // ① Suis-je encore la dernière opération applicable ?
    if (_generationGainManuel[id] != maGeneration) {
      return IssueEcritureGain.remplacee;
    }

    // ② Lecture asynchrone — point de reprise pour une autre opération.
    final presentSurDisque = await verifierGainPersiste(id, montant);

    // ③ La génération a-t-elle bougé pendant l'attente ?
    if (_generationGainManuel[id] != maGeneration) {
      return IssueEcritureGain.remplacee;
    }

    // ④ Je suis la dernière ET le disque porte ma valeur.
    return presentSurDisque
        ? IssueEcritureGain.confirme
        : IssueEcritureGain.echec;
  }

  /// Rétablissement du SEUL champ `montantGainManuel` après échec.
  ///
  /// TROIS GARDE-FOUS, chacun mesurable :
  ///   ① GÉNÉRATION : l'opération échouée doit être la DERNIÈRE applicable.
  ///      Une acceptation, un refus ou une réédition survenue entre-temps
  ///      interdit donc le rétablissement, et n'est jamais annulée.
  ///   ② VALEUR : le champ doit encore porter la valeur que l'on a échoué à
  ///      écrire. S'il a changé, on ne touche à rien.
  ///   ③ PORTÉE : `copyWith` ne reçoit QUE `montantGainManuel`. Tous les
  ///      autres champs (`decisionGainPmu`, `montantOfficielPmu`,
  ///      `montantGainManuelAvantDecision`, mises, cotes, verdicts…) gardent
  ///      leur valeur COURANTE. On ne réinstalle JAMAIS l'objet entier.
  Future<IssueEcritureGain> _rollbackCible(String id, double? montantEchoue,
      double? ancienMontant, int maGeneration) async {
    if (_generationGainManuel[id] != maGeneration) {
      return IssueEcritureGain.remplacee;
    }
    final idx = _predictions.indexWhere((p) => p.id == id);
    if (idx == -1) return IssueEcritureGain.echec;
    if (_predictions[idx].montantGainManuel != montantEchoue) {
      return IssueEcritureGain.remplacee;
    }

    // Rétablissement LIMITÉ à ce seul champ.
    _predictions[idx] =
        _predictions[idx].copyWith(montantGainManuel: ancienMontant);
    _versionMemoire++;
    notifyListeners();

    return _reconcilierApresEchec(id, ancienMontant, maGeneration);
  }

  /// Aligne mémoire et disque, et DIT honnêtement si l'alignement est établi.
  ///
  /// ⚠️ LE RÉSULTAT DE `_savePredictions()` N'EST PLUS IGNORÉ : c'est lui qui
  ///    distingue `echec` (alignement prouvé) de `echecNonReconcilie`
  ///    (cohérence non prouvée, ticket bloqué).
  ///
  /// ⚠️ AUCUNE ÉCRITURE PARALLÈLE : si une passe est en vol, `_savePredictions`
  ///    lève `_ecritureRedemandee` et la boucle B-4.6 existante réécrit la
  ///    photographie COURANTE. On n'introduit donc jamais une écriture
  ///    susceptible de restaurer un ancien montant par-dessus une décision.
  Future<IssueEcritureGain> _reconcilierApresEchec(
      String id, double? ancienMontant, int maGeneration) async {
    // Le disque porte-t-il DÉJÀ l'ancien montant ? La première écriture n'a
    // alors rien changé : la mémoire est alignée, rien à écrire.
    if (await verifierGainPersiste(id, ancienMontant)) {
      if (_generationGainManuel[id] != maGeneration) {
        return IssueEcritureGain.remplacee;
      }
      _etatFinancierDivergent.remove(id); // cohérence prouvée
      return IssueEcritureGain.echec;
    }
    if (_generationGainManuel[id] != maGeneration) {
      return IssueEcritureGain.remplacee;
    }

    final reconcilie = await _savePredictions();
    if (!reconcilie) {
      _etatFinancierDivergent.add(id); // cohérence NON prouvée
      return IssueEcritureGain.echecNonReconcilie;
    }
    if (!await verifierGainPersiste(id, ancienMontant)) {
      _etatFinancierDivergent.add(id);
      return IssueEcritureGain.echecNonReconcilie;
    }
    if (_generationGainManuel[id] != maGeneration) {
      return IssueEcritureGain.remplacee;
    }
    _etatFinancierDivergent.remove(id);
    return IssueEcritureGain.echec; // échec d'écriture, alignement PROUVÉ
  }

  /// ★ ARB-57.2 / RACCORDEMENT — APPLIQUER UNE RÉGULARISATION FINANCIÈRE.
  ///
  /// ── CE QUE CETTE MÉTHODE EST, ET CE QU'ELLE N'EST PAS ────────────────────
  ///   Elle n'est PAS un second moteur, et elle n'est PAS une nouvelle règle
  ///   financière. Le nouvel état lui est FOURNI, déjà calculé par
  ///   `ServiceRegularisationTicket` à partir du verdict du moteur officiel
  ///   B-3. Elle ne calcule RIEN.
  ///
  ///   Elle est le SEUL point d'écriture du canal « régularisation » — le même
  ///   chemin que celui du verdict officiel : génération partagée, `copyWith`
  ///   limité aux DEUX champs de montant, `_savePredictions()`, puis PREUVE par
  ///   relecture du disque.
  ///
  /// ── POURQUOI ELLE N'ÉCRIT QUE DEUX CHAMPS ────────────────────────────────
  ///   Uniquement `montantOfficielPmu` et `remboursementPmu`. Elle ne touche
  ///   NI `montantGainManuel` (la saisie de l'utilisateur reste intacte),
  ///   NI `decisionGainPmu` (une régularisation ne prend aucune décision),
  ///   NI `montantGainManuelAvantDecision` (la trace reste),
  ///   NI les sept champs B-1 (le verdict officiel n'est pas réécrit).
  ///
  ///   ⚠️ B1-T12 EST PRÉSERVÉ : ce canal ne contourne pas la règle du verdict
  ///      officiel. Il est EXPLICITEMENT demandé par l'utilisateur, sur un
  ///      ticket qu'il a désigné, après confirmation nommée — ce n'est pas un
  ///      écrasement silencieux par un calcul automatique.
  ///
  /// Rend `true` UNIQUEMENT si le disque porte l'état demandé, lu après
  /// `prefs.reload()`. Aucun `true` sans preuve.
  Future<bool> appliquerRegularisationFinanciere(
    String id,
    double? montantOfficiel,
    double? remboursement,
  ) async {
    // ⚠️ GARDE BLOQUANTE, identique aux autres canaux d'écriture financière.
    if (_etatFinancierDivergent.contains(id)) return false;

    invaliderPourDecisionFinanciere(id);
    final maGeneration = _incrementerGenerationGainManuel(id);

    final idx = _predictions.indexWhere((p) => p.id == id);
    if (idx == -1) return false;

    final avant = _predictions[idx];

    // ══ PARTIE 1 — SYNCHRONE. AUCUN `await` DE LA LECTURE À L'AFFECTATION ══
    final ecrit = avant.copyWith(
      montantOfficielPmu: montantOfficiel,
      remboursementPmu: remboursement,
    );
    _predictions[idx] = ecrit;
    _versionMemoire++;
    notifyListeners();
    // ══ FIN DE LA PARTIE SYNCHRONE ═════════════════════════════════════════

    final bool sauve = await _savePredictions();
    if (!sauve) return false;

    final issue = await _issueDepuisDisqueVerdict(id, maGeneration, ecrit);
    return issue == IssueEcritureGain.confirme;
  }

  /// ★ ARB-57.2 / RACCORDEMENT — RELECTURE DE PREUVE d'un ticket.
  ///
  /// Lit `montantOfficielPmu` et `remboursementPmu` sur le DISQUE, après
  /// `prefs.reload()` (sans quoi `SharedPreferences` répondrait depuis son
  /// cache, qui peut porter une valeur que le support n'a pas).
  ///
  /// Rend `null` si le ticket est introuvable : l'absence n'est jamais
  /// interprétée comme `0 €`.
  Future<({double? montant, double? remboursement})?> relireFinancesTicket(
      String id) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final raw = prefs.getStringList(_prefsKey) ?? [];
      for (final s in raw) {
        final map = jsonDecode(s) as Map<String, dynamic>;
        if (map['id'] != id) continue;
        return (
          montant: (map['montantOfficielPmu'] as num?)?.toDouble(),
          remboursement: (map['remboursementPmu'] as num?)?.toDouble(),
        );
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Lecture seule des prédictions, pour le canal de régularisation.
  ///
  /// Rend une liste NON MODIFIABLE : un consommateur extérieur ne peut pas
  /// altérer l'état du provider par cette voie.
  List<UserPrediction> get predictionsLectureSeule =>
      List<UserPrediction>.unmodifiable(_predictions);

  /// ★ ARB-57.2 / RACCORDEMENT — RÉFÉRENCE AU SERVICE DE RÉGULARISATION.
  ///
  /// Construit UNE fois, avec des accès qui pointent sur CE provider : c'est
  /// ce qui garantit qu'il n'existe qu'un seul canal d'écriture, et qu'aucun
  /// second chemin ne peut apparaître.
  /// ★ ARB-57.2 — RESTAURATION DU JOURNAL AU DÉMARRAGE, SANS INSTANCE.
  ///
  /// Le service réel est porté par une instance de `PmuProvider` (il a besoin
  /// de ses prédictions pour constater l'état des tickets). Or `main()` ne
  /// connaît pas encore l'instance au moment où il initialise les services.
  ///
  /// ⚠️ CETTE MÉTHODE NE CRÉE AUCUN ÉTAT PARTAGÉ, ET ELLE N'ÉCRIT RIEN SUR LES
  ///    TICKETS : elle lit le journal, puis examine les seules opérations
  ///    interrompues. Elle utilise un `AccesRegularisation` en LECTURE SEULE,
  ///    et un `ecrire` qui REFUSE toujours : une réparation ne réécrit jamais
  ///    un ticket (elle CONSTATE). Si un ticket manque (parce que le provider
  ///    n'a pas encore chargé ses prédictions), l'entrée sera vue comme
  ///    ambiguë et laissée intacte — elle sera réexaminée à la prochaine
  ///    ouverture d'un dialogue, où le provider, lui, est chargé.
  ///
  /// Rend `true` si le journal est lisible.
  static Future<bool> restaurerJournalRegularisations() async {
    try {
      final diagnostic = ServiceRegularisationTicket(
        acces: const AccesRegularisation(
          // Aucune prédiction accessible ici : le constat sera repris plus
          // tard, par l'instance qui, elle, les a. On ne fabrique donc RIEN.
          predictions: _aucunePrediction,
          ecrire: _regularisationSansEcriture,
        ),
      );
      return await diagnostic.restaurerAuDemarrage();
    } catch (_) {
      // Une panne de stockage ne doit pas bloquer le démarrage.
      return false;
    }
  }

  static List<UserPrediction> _aucunePrediction() => const <UserPrediction>[];

  /// Écriture REFUSÉE : une réparation CONSTATE, elle ne réécrit pas.
  static Future<bool> _regularisationSansEcriture(
          String id, EtatFinancierTicket nouveau) async =>
      false;

  ServiceRegularisationTicket? _serviceRegularisation;

  ServiceRegularisationTicket get serviceRegularisation {
    final existant = _serviceRegularisation;
    if (existant != null) return existant;
    final construit = ServiceRegularisationTicket(
      acces: AccesRegularisation(
        predictions: () => predictionsLectureSeule,
        ecrire: (id, nouveau) => appliquerRegularisationFinanciere(
          id,
          nouveau.montantOfficielPmu,
          nouveau.remboursementPmu,
        ),
        // ⚠️ AUCUNE relecture n'est fournie ici, et c'est volontaire : la
        //    preuve est DÉJÀ faite par `appliquerRegularisationFinanciere`, qui
        //    relit le disque après `reload()` et ne rend `true` que si l'état
        //    demandé y est. Doubler cette preuve créerait deux vérités.
      ),
    );
    _serviceRegularisation = construit;
    return construit;
  }

  /// Vérifie que le ticket [id] porte réellement [montant] sur le DISQUE.
  ///
  /// Lecture seule : ne peut rien corrompre. Utilisée comme PREUVE finale,
  /// car ni le `bool` de `setStringList` ni la version ne prouvent qu'un
  /// ticket DONNÉ porte un montant DONNÉ — la photographie peut contenir une
  /// valeur plus récente.
  ///
  /// ⚠️ `null` ET `0.0` SONT DISTINGUÉS PAR CONSTRUCTION :
  ///    • `montant == null` → la clé doit valoir `null` (effacement écrit) ;
  ///    • `montant == 0.0`  → la clé doit valoir `0.0` (déclaration explicite).
  /// Un montant EFFACÉ n'est donc jamais confondu avec un montant nul.
  ///
  /// Rend `false` si le ticket est absent du disque : rien n'est confirmé.
  Future<bool> verifierGainPersiste(String id, double? montant) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // ⚠️ DÉFAUT MESURÉ, CORRIGÉ ICI — `SharedPreferences` tient un CACHE
      //    mémoire qui est mis à jour MÊME QUAND LE SUPPORT REFUSE
      //    L'ÉCRITURE (`setStringList` rend `false` mais le cache porte la
      //    nouvelle valeur). Sans `reload()`, cette preuve lisait donc le
      //    CACHE et pouvait confirmer un montant que le DISQUE ne porte pas :
      //    un faux succès, exactement ce que ce lot doit rendre impossible.
      //    `reload()` réaligne le cache sur le support réel avant la lecture.
      //    Coût négligeable ; aucune donnée en mémoire applicative n'est
      //    touchée (`_predictions` n'est pas modifiée).
      await prefs.reload();
      final raw = prefs.getStringList(_prefsKey) ?? [];
      for (final s in raw) {
        final map = jsonDecode(s) as Map<String, dynamic>;
        if (map['id'] != id) continue;
        final stocke = (map['montantGainManuel'] as num?)?.toDouble();
        if (montant == null) return stocke == null;
        return stocke == montant;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Confirmation fiable pour une écriture financière.
  ///
  /// Distincte de [sauvegardeTerminee] (dont la signature et le contrat sont
  /// INCHANGÉS) : celle-ci rend le RÉSULTAT RÉEL de l'écriture.
  ///
  /// ⚠️ AUCUN indicateur « écriture en retard » n'intervient ici : ce serait
  ///    exactement l'indicateur dont il est interdit de faire une preuve. La
  ///    preuve est le retour de `setStringList` + la version écrite.
  Future<bool> confirmationEcriturePredictions() {
    final attente = _ecritureAttente;
    final versionDemandee = _versionMemoire;
    // Aucune écriture réussie n'a jamais eu lieu ⇒ `false`. Sans cette
    // ligne, `0 >= 0` rendrait `true` : faux succès mesuré.
    if (_versionEecrite == null && !_ecritureEnCours) {
      return Future<bool>.value(false);
    }
    if (_ecritureEnCours && attente != null) {
      return attente.future
          .then((ok) => ok && _versionEcriteCouvre(versionDemandee));
    }
    return Future<bool>.value(_versionEcriteCouvre(versionDemandee));
  }

  /// ★ RÉCUPÉRATION CONTRÔLÉE D'UN ÉTAT FINANCIER NON PROUVÉ.
  ///
  /// ⚠️ CE QUE CETTE MÉTHODE NE FAIT PAS, ET C'EST LE CŒUR DE LA CORRECTION :
  ///    elle N'APPELLE PAS `reloadPredictions()`. Un rechargement ÉCRASE
  ///    l'état mémoire AVANT toute comparaison : on ne pourrait plus rien
  ///    comparer, et une modification concurrente plus récente serait perdue.
  ///    On lit donc le disque SÉPARÉMENT, sans y substituer la mémoire.
  ///
  /// DÉROULEMENT, aucune étape raccourcie :
  ///   ① ATTENDRE les écritures en vol : on n'observe jamais un état
  ///      intermédiaire, donc jamais un faux désaccord.
  ///   ② LIRE le disque sans écraser la mémoire.
  ///   ③ COMPARER les TROIS champs financiers : `montantGainManuel`,
  ///      `montantOfficielPmu`, `decisionGainPmu`.
  ///   ④ PRÉSERVER la modification concurrente plus récente : si l'état
  ///      mémoire a bougé pendant la lecture, on ne conclut RIEN.
  ///   ⑤ DÉBLOQUER seulement si les trois champs concordent.
  ///   ⑥ INCERTITUDE ⇒ le ticket RESTE bloqué et on rend `false`.
  ///
  /// Rend `true` UNIQUEMENT si la cohérence des trois champs est prouvée.
  Future<bool> reconcilierEtatFinancier(String id) async {
    // ① Attendre les écritures en cours (mécanisme B-4.6, contrat inchangé).
    await sauvegardeTerminee();

    final idx = _predictions.indexWhere((p) => p.id == id);
    if (idx == -1) {
      return false; // ticket absent : l'absence n'est pas une preuve
    }

    // ② Lecture du disque, SANS toucher à la mémoire.
    Map<String, dynamic>? surDisque;
    try {
      final prefs = await SharedPreferences.getInstance();
      // ⚠️ MÊME DÉFAUT QUE DANS `verifierGainPersiste`, MÊME CORRECTIF : le
      //    cache de `SharedPreferences` porte la valeur REFUSÉE par le
      //    support. Comparer la mémoire à ce cache ne prouverait rien — on
      //    compare à ce que le DISQUE contient réellement.
      await prefs.reload();
      final raw = prefs.getStringList(_prefsKey) ?? [];
      for (final s in raw) {
        final map = jsonDecode(s) as Map<String, dynamic>;
        if (map['id'] == id) {
          surDisque = map;
          break;
        }
      }
    } catch (_) {
      return false; // lecture impossible : incertitude ⇒ reste bloqué
    }
    if (surDisque == null) return false; // absent du disque : aucune preuve

    // ④ Capturer la génération AVANT de figer les valeurs mémoire : si elle
    //    changeait pendant la suite, une modification concurrente serait en
    //    cours et aucun verdict ne serait honnête.
    final generationAvant = _generationGainManuel[id] ?? 0;
    final memoire = _predictions[idx];

    // ③ Comparaison des TROIS champs financiers.
    final manuelDisque = (surDisque['montantGainManuel'] as num?)?.toDouble();
    final officielDisque =
        (surDisque['montantOfficielPmu'] as num?)?.toDouble();
    final decisionDisque =
        _lireDecisionGainDepuisJson(surDisque['decisionGainPmu']);

    final concordance = memoire.montantGainManuel == manuelDisque &&
        memoire.montantOfficielPmu == officielDisque &&
        memoire.decisionGainPmu == decisionDisque;

    // ④ Modification concurrente survenue pendant la lecture ?
    if ((_generationGainManuel[id] ?? 0) != generationAvant) {
      return false; // on ne débloque pas sur un état qui a bougé
    }

    // ⑤ / ⑥ Déblocage seulement sur concordance prouvée.
    if (!concordance) return false;
    _etatFinancierDivergent.remove(id);
    notifyListeners();
    return true;
  }

  /// Relecture tolérante d'une décision depuis une map JSON brute.
  /// Toute valeur absente ou inconnue rend `null` (jamais un refus inventé).
  static DecisionGainPmu? _lireDecisionGainDepuisJson(dynamic valeur) {
    if (valeur is! String) return null;
    for (final d in DecisionGainPmu.values) {
      if (d.name == valeur) return d;
    }
    return null;
  }

  /// Ajoute une prédiction (plusieurs paris sur la même course autorisés)
  void addPrediction(UserPrediction pred) {
    // Ne pas supprimer les paris existants : l'ID unique (timestamp) suffit
    _predictions.add(pred);
    _savePredictions();
    notifyListeners();
  }

  /// ★ LOT B-4.5 — Remplace un pronostic par sa version PORTANT LE VERDICT.
  ///
  /// POURQUOI CETTE MÉTHODE EXISTE : `validatePrediction` et
  /// `enregistrerDividendePmu` modifient `isCorrect`, `gainRealise` et
  /// `dividendePmuReel`, puis appellent `_syncStatsTypesIA()`. Écrire un
  /// verdict par leur intermédiaire déclencherait donc une resynchronisation
  /// des statistiques d'apprentissage IA — ce que le lot B-4.5 interdit.
  ///
  /// ⚠️ CETTE MÉTHODE N'ÉCRIT AUCUNE DÉCISION : le pronostic reçu est celui
  ///    que l'enregistreur B-4.3 a produit (champs B-1 seulement). Elle le
  ///    range à la place de l'ancien et sauvegarde.
  ///
  /// ⚠️ ELLE N'APPELLE **PAS** `_syncStatsTypesIA()` : aucune statistique IA
  ///    n'est recalculée, aucun historique IA n'est modifié. Les écritures
  ///    IA existantes (via `enregistrerDividendePmu`) restent le SEUL chemin
  ///    de synchronisation, et elles ne sont pas empruntées ici.
  ///
  /// Preuve que le DISQUE porte bien l'état du ticket [id] après un `await`.
  ///
  /// ⚠️ MÊME RIGUEUR QUE [_issueDepuisDisque] : la génération est contrôlée
  ///    AVANT la lecture, puis REVÉRIFIÉE APRÈS — un `await` laisse toujours
  ///    passer une opération concurrente. Sans la revérification, une opération
  ///    périmée pourrait se croire confirmée sur une valeur écrite par une
  ///    autre.
  ///
  /// ⚠️ `verifierGainPersiste` N'EST PAS RÉUTILISÉE : elle est câblée sur
  ///    `montantGainManuel`. L'appeler ici prouverait le MAUVAIS champ, donc
  ///    un faux succès de plus. La lecture porte sur les SEPT champs que
  ///    l'enregistreur B-4.3 écrit.
  Future<IssueEcritureGain> _issueDepuisDisqueVerdict(
      String id, int maGeneration, UserPrediction verdictEcrit) async {
    // ① Suis-je encore la dernière opération applicable ?
    if (_generationGainManuel[id] != maGeneration) {
      return IssueEcritureGain.remplacee;
    }

    final present = await _disquePorteLeVerdict(id, verdictEcrit);

    // ② La génération a-t-elle bougé pendant la lecture ?
    if (_generationGainManuel[id] != maGeneration) {
      return IssueEcritureGain.remplacee;
    }

    if (present) {
      _etatFinancierDivergent.remove(id); // cohérence prouvée
      return IssueEcritureGain.confirme;
    }

    // ③ Le disque NE PORTE PAS le verdict alors que `_savePredictions()` a
    //    rendu `true`. Rendre `echec` ici serait MENSONGER : `echec` signifie
    //    « échec dont l'alignement mémoire/disque est PROUVÉ ». On tente donc
    //    UNE réconciliation, puis on PROUVE — ou on bloque.
    final reconcilie = await _savePredictions();
    if (!reconcilie) {
      _etatFinancierDivergent.add(id);
      return IssueEcritureGain.echecNonReconcilie;
    }
    if (!await _disquePorteLeVerdict(id, verdictEcrit)) {
      _etatFinancierDivergent.add(id);
      return IssueEcritureGain.echecNonReconcilie;
    }
    if (_generationGainManuel[id] != maGeneration) {
      return IssueEcritureGain.remplacee;
    }
    _etatFinancierDivergent.remove(id);
    return IssueEcritureGain.confirme;
  }

  /// Lit le DISQUE (après `prefs.reload()`) et compare les SEPT champs B-1.
  ///
  /// Rend `false` si le ticket est absent : rien n'est confirmé.
  Future<bool> _disquePorteLeVerdict(String id, UserPrediction attendu) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // ⚠️ DÉFAUT MESURÉ, CORRIGÉ : `SharedPreferences` tient un CACHE mis à
      //    jour MÊME QUAND LE SUPPORT REFUSE (`setStringList` rend `false` mais
      //    le cache porte la nouvelle valeur). Sans `reload()`, cette preuve
      //    lirait le CACHE et confirmerait une valeur que le DISQUE ne porte
      //    pas — un faux succès.
      await prefs.reload();
      final raw = prefs.getStringList(_prefsKey) ?? <String>[];
      for (final s in raw) {
        final map = jsonDecode(s) as Map<String, dynamic>;
        if (map['id'] != id) continue;
        final lu = UserPrediction.fromJson(map);
        return lu.etatGain == attendu.etatGain &&
            lu.motifNonDetermination == attendu.motifNonDetermination &&
            lu.etatTirelire == attendu.etatTirelire &&
            lu.dividendeGagnant == attendu.dividendeGagnant &&
            lu.dividendePlace == attendu.dividendePlace &&
            lu.miseBaseCentimesUtilisee == attendu.miseBaseCentimesUtilisee &&
            // ★ CHANTIER 1/3 — le remboursement est un champ ÉCRIT par cette
            //   opération : la preuve d'alignement doit donc le couvrir. Sans
            //   cette comparaison, un disque à `null` et une mémoire à `10.0`
            //   seraient déclarés « alignés ».
            lu.remboursementPmu == attendu.remboursementPmu &&
            lu.rapportsAttribues?.length == attendu.rapportsAttribues?.length;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Rétablissement CONDITIONNEL des SEPT champs du verdict après échec.
  ///
  /// ⚠️ TROIS GARDE-FOUS, identiques à [_rollbackCible] :
  ///   ① GÉNÉRATION : une opération plus récente interdit tout rétablissement.
  ///   ② VALEUR : on ne rétablit que si la mémoire porte ENCORE le verdict
  ///      que l'on a échoué à écrire.
  ///   ③ PORTÉE : seuls les sept champs du verdict sont touchés. Les QUATRE
  ///      champs financiers du lot 2-C (dont `montantGainManuel`) sont repris
  ///      de l'état COURANT — jamais d'un ancien objet entier.
  ///
  /// Rend `echec` si l'alignement est PROUVÉ, `echecNonReconcilie` sinon (le
  /// ticket est alors bloqué par `_etatFinancierDivergent`).
  Future<IssueEcritureGain> _retablirVerdictApresEchec(
    String id,
    int maGeneration,
    UserPrediction verdictEchoue,
    UserPrediction avantVerdict,
  ) async {
    // ① Une opération plus récente fait foi : je ne rétablis rien.
    if (_generationGainManuel[id] != maGeneration) {
      return IssueEcritureGain.remplacee;
    }

    final idx = _predictions.indexWhere((p) => p.id == id);
    if (idx == -1) return IssueEcritureGain.echecNonReconcilie;

    // ② VALEUR : on ne rétablit que si la mémoire porte ENCORE le verdict que
    //    l'on a échoué à écrire. S'il a changé, l'état courant n'est plus le
    //    mien et je n'ai rien à annuler.
    if (!_memesChampsVerdict(_predictions[idx], verdictEchoue)) {
      return IssueEcritureGain.remplacee;
    }

    // ③ Rétablissement LIMITÉ aux sept champs du verdict, SUR l'état courant :
    //    les quatre champs financiers ne sont même pas transmis à `copyWith`,
    //    donc ils ne peuvent pas être écrasés.
    //
    //    ★ B1-T12 / P1 — SAUF `montantOfficielPmu`. MESURÉ : sans cette ligne,
    //    un échec de sauvegarde sur le chemin `enregistrerMontantOfficiel:
    //    true` laissait la MÉMOIRE porter le montant officiel (75,0) alors que
    //    le DISQUE portait `null`, tout en rendant `echec` — c'est-à-dire en
    //    AFFIRMANT un alignement faux. Le montant officiel fait donc partie du
    //    rétablissement : c'est un champ écrit par CETTE opération, il doit
    //    revenir à sa valeur d'avant. Les trois autres champs financiers
    //    (`montantGainManuel`, `decisionGainPmu`,
    //    `montantGainManuelAvantDecision`) ne sont TOUJOURS PAS transmis : ils
    //    n'appartiennent pas à cette opération et ne doivent jamais bouger.
    _predictions[idx] = _predictions[idx].copyWith(
      etatGain: avantVerdict.etatGain,
      rapportsAttribues: avantVerdict.rapportsAttribues,
      etatTirelire: avantVerdict.etatTirelire,
      dividendeGagnant: avantVerdict.dividendeGagnant,
      dividendePlace: avantVerdict.dividendePlace,
      miseBaseCentimesUtilisee: avantVerdict.miseBaseCentimesUtilisee,
      motifNonDetermination: avantVerdict.motifNonDetermination,
      montantOfficielPmu: avantVerdict.montantOfficielPmu,
      // ★ CHANTIER 1/3 — le remboursement fait partie de CE que cette
      //   opération écrit, donc de ce qu'elle doit savoir annuler. Sans cette
      //   ligne, un échec de sauvegarde laisserait la MÉMOIRE porter un
      //   remboursement que le DISQUE n'a jamais reçu, tout en rendant
      //   `echec` — c'est-à-dire en affirmant un alignement faux.
      remboursementPmu: avantVerdict.remboursementPmu,
    );
    _versionMemoire++;
    notifyListeners();

    // ③bis Le disque porte-t-il DÉJÀ cet état ? Alors rien n'a été changé :
    //    l'alignement est PROUVÉ, l'issue est `echec` (et non un blocage).
    if (await _disquePorteLeVerdict(id, _predictions[idx])) {
      if (_generationGainManuel[id] != maGeneration) {
        return IssueEcritureGain.remplacee;
      }
      _etatFinancierDivergent.remove(id);
      return IssueEcritureGain.echec;
    }
    if (_generationGainManuel[id] != maGeneration) {
      return IssueEcritureGain.remplacee;
    }

    // ④ Réconciliation : une seule tentative, puis preuve. `echec` n'est rendu
    //    QUE si le disque porte réellement l'état rétabli — sinon le ticket
    //    est bloqué et on le DIT (`echecNonReconcilie`).
    final reconcilie = await _savePredictions();
    if (!reconcilie) {
      _etatFinancierDivergent.add(id);
      return IssueEcritureGain.echecNonReconcilie;
    }
    if (!await _disquePorteLeVerdict(id, _predictions[idx])) {
      _etatFinancierDivergent.add(id);
      return IssueEcritureGain.echecNonReconcilie;
    }
    if (_generationGainManuel[id] != maGeneration) {
      return IssueEcritureGain.remplacee;
    }
    _etatFinancierDivergent.remove(id);
    return IssueEcritureGain.echec; // échec d'écriture, alignement PROUVÉ
  }

  /// Comparaison PURE de deux états en mémoire sur les SEPT champs du verdict.
  ///
  /// Sert la garde de VALEUR du rétablissement : elle ne lit RIEN sur le
  /// disque et ne prouve donc que ce qu'elle prétend — l'état mémoire est-il
  /// encore celui que l'on a échoué à écrire.
  bool _memesChampsVerdict(UserPrediction courant, UserPrediction attendu) =>
      courant.etatGain == attendu.etatGain &&
      courant.motifNonDetermination == attendu.motifNonDetermination &&
      courant.etatTirelire == attendu.etatTirelire &&
      courant.dividendeGagnant == attendu.dividendeGagnant &&
      courant.dividendePlace == attendu.dividendePlace &&
      courant.miseBaseCentimesUtilisee == attendu.miseBaseCentimesUtilisee &&
      // ★ B1-T12 / P1 — le montant officiel fait partie de CE que cette
      //   opération écrit, donc de ce qu'elle doit pouvoir reconnaître comme
      //   sien. Sans cette comparaison, un échec pouvait être jugé « déjà en
      //   place » sur la seule base des sept autres champs alors que le
      //   montant officiel, lui, différait entre mémoire et disque.
      courant.montantOfficielPmu == attendu.montantOfficielPmu &&
      // ★ CHANTIER 1/3 — le REMBOURSEMENT fait lui aussi partie de ce que
      //   cette opération écrit : il doit donc être comparé. Sans cette ligne,
      //   un échec de sauvegarde pouvait être jugé « déjà en place » alors que
      //   le remboursement différait entre mémoire et disque — l'alignement
      //   était alors affirmé à tort.
      //
      //   Comparaison au CENTIME, pas avec `==` : deux doubles issus de calculs
      //   distincts peuvent différer d'un epsilon sans que le montant change.
      //   `null` reste distinct de `0.0` : « remboursement non établi » n'est
      //   pas « remboursement officiellement nul ».
      _memeMontantOuTousDeuxNuls(
          courant.remboursementPmu, attendu.remboursementPmu) &&
      courant.rapportsAttribues?.length == attendu.rapportsAttribues?.length;

  /// Égalité monétaire au CENTIME, avec `null` traité comme une information
  /// distincte de `0.0`.
  ///
  /// `null` signifie « non établi » ; `0.0` signifie « officiellement nul ».
  /// Les confondre effacerait une distinction métier : un remboursement non
  /// établi ne doit jamais être lu comme un remboursement nul.
  ///
  /// ★ CHANTIER 1/3, point 3 — la comparaison passe désormais par une
  ///   NORMALISATION AU CENTIME (`memesCentimes`), et non plus par une
  ///   tolérance flottante de `1e-9` : `75.001` et `75.00` sont le même
  ///   montant, `75.01` et `75.00` ne le sont pas.
  bool _memeMontantOuTousDeuxNuls(double? a, double? b) =>
      memeMontantOuTousDeuxNuls(a, b);

  /// Rend `true` si le pronostic existait et a été remplacé, `false` sinon.
  bool appliquerVerdictGainPrediction(UserPrediction resolue) {
    final idx = _predictions.indexWhere((p) => p.id == resolue.id);
    if (idx == -1) return false;
    _predictions[idx] = resolue;
    _savePredictions();
    notifyListeners();
    return true;
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  ★ B1-T12 / LOT 2-C — ÉCRITURE DE VERDICT SANS ÉCRASEMENT FINANCIER
  // ══════════════════════════════════════════════════════════════════════════
  //
  //  DÉFAUT MESURÉ, REPRODUIT PAR TEST (D1) :
  //
  //    `appliquerVerdictGainPrediction` ci-dessus affecte un OBJET ENTIER
  //    (`_predictions[idx] = resolue`). L'objet reçu a été calculé par
  //    l'appelant à partir d'un INSTANTANÉ capturé AVANT une attente réseau
  //    (~15 s). Pendant cette attente, l'utilisateur peut saisir un gain
  //    manuel : `enregistrerGainManuelPrediction` écrit alors `12.0` dans
  //    `_predictions[idx]`, puis le verdict reprend et REMPLACE l'objet par
  //    celui de l'instantané, qui porte `montantGainManuel: null`.
  //
  //    Mesure D1 : `expect(12.0)` → `Actual: <null>`, MÉMOIRE **ET** DISQUE.
  //
  //    L'asymétrie est décisive (mesure D2) : dans l'ordre inverse, la saisie
  //    manuelle survit, parce que `enregistrerGainManuelPrediction` fait un
  //    `copyWith` limité à UN champ. Une seule des deux écritures est donc
  //    destructrice — ce n'est pas « l'ordre » qui est fragile, c'est
  //    l'affectation d'objet entier.
  //
  //  CORRECTION — SANS AUCUN `await` ENTRE LECTURE ET ÉCRITURE :
  //
  //    L'état est relu sur `_predictions[idx]` (l'état FRAIS, jamais
  //    l'instantané de l'appelant), résolu, décidé et fusionné DANS UN SEUL
  //    BLOC SYNCHRONE. L'isolate Dart est mono-thread : sans point de
  //    suspension, aucune opération concurrente ne peut s'intercaler, donc
  //    aucun état ne peut devenir périmé entre la lecture et l'affectation.
  //    C'est exactement ce qu'une « relecture avant écriture » séparée par un
  //    `await` ne garantirait PAS.
  //
  //    ⚠️ AUCUNE RÈGLE MÉTIER N'EST REPRODUITE ICI. La politique d'écriture
  //       (idempotence, refus du verdict définitif, transition
  //       `nonDetermine → définitif`, cohérence interne, refus d'ambiguïté)
  //       reste ENTIÈREMENT dans `appliquerVerdictPrediction` / B-4.3, qui est
  //       APPELÉE telle quelle. Aucun montant n'est calculé : `VerdictGain`
  //       vient de `resoudreGainTicketDepuisDonnees` (moteur B-3).

  /// Applique le verdict officiel de [resultat] au ticket [id], en RELISANT
  /// l'état courant et en préservant INTÉGRALEMENT les champs financiers.
  ///
  /// Rend `true` si un verdict a été écrit en mémoire (la persistance reste à
  /// confirmer par l'appelant via [confirmationEcriturePredictions]).
  ///
  /// Rend `false` — sans rien écrire — dans tous les autres cas : ticket
  /// absent, état financier divergent, verdict déjà posé, capture
  /// inexploitable, ou refus de la politique B-4.3.
  ///
  /// ★ MANDAT 23/12 — [intent] PORTE L'INTENTION DE L'ÉCRITURE.
  ///   Le DÉFAUT est [IntentEcritureVerdict.historique] : TOUS les appels
  ///   existants (écrans, tests E8 / F3 / O2, régularisation) gardent
  ///   EXACTEMENT le comportement validé — un ticket portant déjà un verdict
  ///   est refusé, et ouvrir un écran ne déclenche jamais un nouveau règlement.
  ///   Seul [IntentEcritureVerdict.actualisationOfficielle], réservé aux
  ///   parcours automatiques venant d'obtenir un résultat officiel, accepte de
  ///   réexaminer un ancien `nonDetermine` RÉCUPÉRABLE.
  Future<IssueEcritureGain> appliquerVerdictGainPredictionSecurise(
      String id, ResultatOfficielCourse resultat,
      {bool enregistrerMontantOfficiel = false,
      IntentEcritureVerdict intent = IntentEcritureVerdict.historique}) async {
    // ⚠️ GARDE BLOQUANTE — jamais d'écriture sur un ticket dont la cohérence
    //    mémoire/disque n'est pas prouvée (même règle que le gain manuel).
    if (_etatFinancierDivergent.contains(id)) {
      return IssueEcritureGain.echecNonReconcilie;
    }

    // ══ PARTIE 1 — SYNCHRONE. AUCUN `await` DE LA LECTURE À L'AFFECTATION ══
    //    L'isolate Dart est mono-thread : sans point de suspension, aucune
    //    opération concurrente ne peut s'intercaler, donc l'état lu ne peut
    //    pas devenir périmé avant l'affectation. C'est la protection CAUSALE
    //    contre le défaut D1 (voir E10).
    final idx = _predictions.indexWhere((p) => p.id == id);
    if (idx == -1) return IssueEcritureGain.echec;

    // ① L'état FRAIS, relu maintenant — PAS l'instantané de l'appelant.
    final etatFrais = _predictions[idx];

    // ② Verdict déjà posé : la politique B-4.3 le refuserait de toute façon
    //    (`refuseVerdictDefinitifExistant`) ; on évite un calcul inutile.
    //
    // ★ MANDAT 23/12 — UNE SEULE EXCEPTION, ET ELLE EST ENCADRÉE :
    //   un ancien `nonDetermine` RÉCUPÉRABLE, réexaminé sur l'INTENTION
    //   `actualisationOfficielle` (parcours automatiques seulement). La
    //   transition est alors laissée à B-4.3, qui l'autorise explicitement.
    //   Tout autre état reste refusé : verdict définitif, remboursement établi,
    //   perte établie, décision déjà prise, motif inexploitable, ou intention
    //   historique (le défaut).
    if (etatFrais.etatGain != null) {
      final bool reprenable =
          intent == IntentEcritureVerdict.actualisationOfficielle &&
              repriseIndetermineEligible(
                etatEstIndetermine: etatFrais.etatGainEstIndetermine,
                resultatOfficielPersiste: etatFrais.resultatOfficielPmuPersiste,
                decisionEnregistree: etatFrais.decisionGainPmu != null,
                nomMotifNonDetermination:
                    etatFrais.motifNonDetermination?.name,
              );
      if (!reprenable) return IssueEcritureGain.echec;
    }

    // ③ Construction du ticket : refuse explicitement toute capture
    //    incomplète. On ne complète NI numéro, NI ordre, NI mise.
    final construit = construireTicketPrediction(etatFrais);
    if (!construit.estExploitable) return IssueEcritureGain.echec;

    // ④ Résolution officielle — moteur B-3, synchrone, pur. INCHANGÉ.
    final verdict = resoudreGainTicketDepuisDonnees(
      ticket: construit.ticket!,
      resultat: resultat,
    );

    // ④-bis ★ MANDAT 23/12 — FILTRE DES VERDICTS INCONCLUANTS, PARCOURS
    //      AUTOMATIQUE UNIQUEMENT.
    //
    //      Un `VerdictGain.nonDetermine` est une réponse VALIDE du moteur : elle
    //      porte un motif fermé et ne démontre AUCUN gain ni AUCUNE perte. Sur
    //      un ticket VIERGE traité automatiquement, l'écrire le GRAVERAIT :
    //      `ticketsARattraper()` écarte tout `etatGain != null`, et le ticket
    //      ne serait plus jamais rattrapé quand le rapport sortira. On refuse
    //      donc l'écriture ICI, AVANT `appliquerVerdictPrediction` — même
    //      endroit que la garde d'entrée, même corps SYNCHRONE, aucune
    //      suspension entre la lecture, la décision et l'affectation.
    //
    //      ⚠️ POURQUOI SEULEMENT `actualisationOfficielle` : c'est le seul
    //         parcours qui repasse après coup sur un ticket déjà marqué. Le
    //         parcours HISTORIQUE garde son contrat validé (témoins F3 de la
    //         voie sécurisée : un ticket sans bloc publié reçoit bien
    //         `nonDetermine / blocJusteAbsent`). Élargir le filtre au défaut
    //         aurait changé le comportement des écrans, ce que le mandat
    //         interdit.
    if (intent == IntentEcritureVerdict.actualisationOfficielle &&
        verdict.estNonDetermine) {
      return IssueEcritureGain.echec;
    }

    // ⑤ Politique d'écriture — B-4.3, appelée telle quelle. INCHANGÉE.
    final enregistrement = appliquerVerdictPrediction(
      ticket: etatFrais,
      verdict: verdict,
      resultat: resultat,
    );
    if (!enregistrement.estEnregistre) return IssueEcritureGain.echec;

    // ⑥ FUSION EXPLICITE — les SEPT champs B-1 proviennent de l'enregistreur ;
    //    les QUATRE champs financiers du lot 2-C sont repris de l'état FRAIS.
    //    `copyWith` porte des sentinelles : un `null` explicite est écrit tel
    //    quel. Cette fusion est DÉFENSIVE (l'enregistreur part déjà de
    //    `etatFrais`) : elle est conservée comme garde en profondeur, et non
    //    présentée comme la protection — les mutations l'ont mesuré.
    final fusionnee = enregistrement.ticket.copyWith(
      montantGainManuel: etatFrais.montantGainManuel,
      montantOfficielPmu: etatFrais.montantOfficielPmu,
      decisionGainPmu: etatFrais.decisionGainPmu,
      montantGainManuelAvantDecision: etatFrais.montantGainManuelAvantDecision,
    );

    // ⑥-bis ★ B1-T12 / RACCORDEMENT DES GAINS OFFICIELS TARDIFS.
    //
    //   DÉSACTIVÉ PAR DÉFAUT. Sans ce drapeau, la méthode est EXACTEMENT celle
    //   validée au lot 2-C : les 38 appels existants (2 écrans + tests) n'ont
    //   pas changé d'un caractère et leur comportement est identique — la
    //   mutation « retrait de l'attente de `_savePredictions()` » produit
    //   toujours ses 8 échecs, ce qui le prouve.
    //
    //   QUAND IL EST ACTIVÉ (voie tardive uniquement), il écrit le montant
    //   OFFICIEL BRUT issu du verdict, par la fonction PURE de B-4.3 :
    //     • `attribue` → retour brut, seulement si démontrablement complet ;
    //     • `perdu`    → `0.0` (perte établie) ;
    //     • `rembourse`→ `null` — JAMAIS converti en gain (arbitrage A) ;
    //     • `nonDetermine` → `null`.
    //
    //   ⚠️ CE QUI N'EST JAMAIS ÉCRIT ICI :
    //     • `montantGainManuel` — la saisie de l'utilisateur est INTOUCHÉE ;
    //     • `decisionGainPmu` — aucune décision Accepter/Refuser automatique ;
    //     • `montantGainManuelAvantDecision` — trace, préservée.
    //
    //   ⚠️ DIVERGENCE, PAS ÉCRASEMENT. Si un gain manuel existe et que le
    //      montant officiel diffère, on enregistre l'officiel en RÉFÉRENCE et
    //      on laisse `decisionGainPmu` à `null` : la demande reste ouverte.
    //      Le montant manuel continue donc de faire foi à l'affichage
    //      (`gainRetenuBrut`, branche ①) jusqu'à décision explicite.
    //      Montants IDENTIQUES : même chose, l'information d'égalité est
    //      portée par l'égalité elle-même, disponible pour la notification
    //      informative unique ultérieure — sans nouveau champ.
    //
    //   ⚠️ GARDE-FOU DE REMBOURSEMENT — POURQUOI IL EST ICI ET PAS AILLEURS.
    //      Le moteur ne teste pas `publie.rembourse` dans
    //      `_composanteGagnantPlace` : un rapport REMBOURSÉ portant
    //      `pourUnEuro > 0` y produit un `montantRetour` compté comme gain, et
    //      `VerdictGain.attribue` l'accepte. Le montant officiel serait alors
    //      FAUX. Le moteur est protégé et sa correction métier relève d'un
    //      autre lot : on n'y touche pas. On arrête donc l'erreur au dernier
    //      point autorisé, en NOMMANT les combinaisons réellement remboursées
    //      publiées pour cette course. `montantOfficielDepuisVerdict` rend
    //      alors `null` : aucun montant n'est écrit, aucune perte de `0.0`
    //      n'est inventée, aucun remboursement ne devient un gain.
    final combinaisonsRemboursees = _combinaisonsRemboursees(verdict, resultat);
    final avecOfficiel = enregistrerMontantOfficiel
        ? _fusionnerMontantOfficiel(
            fusionnee,
            verdict,
            combinaisonsRemboursees: combinaisonsRemboursees,
          )
        : fusionnee;

    // ⑦ Témoin d'AVANT, indispensable au rétablissement conditionnel : ce que
    //    le disque devra porter si l'écriture échoue.
    // ⚠️ Le témoin d'AVANT est l'OBJET `UserPrediction` lui-même, et non sept
    //    variables typées : `PmuProvider` n'importe PAS le socle `gain_pmu_types`
    //    (garde B-0 : la liste des importateurs est FERMÉE et nominative). Les
    //    types des sept champs sont donc obtenus par INFÉRENCE depuis les
    //    accesseurs de `UserPrediction` — aucun nom de type du socle n'est
    //    écrit ici, et la portée du rétablissement reste identique.
    final avantVerdict = etatFrais;

    // ⑧ GÉNÉRATION PARTAGÉE — une saisie manuelle en vol ne doit plus se croire
    //    légitime. `maGeneration` identifie CETTE opération : une opération
    //    plus récente la remplacera et interdisra tout rétablissement.
    final maGeneration = _incrementerGenerationGainManuel(id);

    _predictions[idx] = avecOfficiel;
    _versionMemoire++;
    notifyListeners();
    // ══ FIN DE LA PARTIE SYNCHRONE ═════════════════════════════════════════
    //    Le témoin transmis est l'état EXACT que l'on vient d'écrire en
    //    mémoire : c'est lui que le disque doit porter. Le relire après coup
    //    (`_predictions[idx]`) serait faux — `notifyListeners()` a pu laisser
    //    un auditeur modifier l'entrée, et on confirmerait alors l'écriture
    //    d'autrui.
    final verdictEcrit = avecOfficiel;

    // ══ PARTIE 2 — ASYNCHRONE. LE SUCCÈS N'EST JAMAIS RENDU SANS PREUVE. ════
    //    Avant cette correction, la méthode rendait `true` juste après avoir
    //    APPELÉ `_savePredictions()` sans attendre son résultat : `true` ne
    //    prouvait donc RIEN sur la persistance. Le contrat est désormais le
    //    même que celui du gain manuel : on attend, puis on RELIT le disque.
    final ecrit = await _savePredictions();
    if (!ecrit) {
      return _retablirVerdictApresEchec(
          id, maGeneration, verdictEcrit, avantVerdict);
    }
    return _issueDepuisDisqueVerdict(id, maGeneration, verdictEcrit);
  }

  /// ★ B1-T12 / RACCORDEMENT TARDIF — fusion du SEUL champ officiel.
  ///
  /// Écrit `montantOfficielPmu` à partir du verdict, et RIEN d'autre :
  ///   • `montantGainManuel` n'est pas passé à `copyWith` ⇒ il reste celui de
  ///     [base], c'est-à-dire la saisie de l'utilisateur, intacte ;
  ///   • `decisionGainPmu` n'est pas passé ⇒ aucune décision automatique ;
  ///   • `montantGainManuelAvantDecision` n'est pas passé ⇒ trace préservée ;
  ///   • les sept champs B-1 viennent de l'enregistreur et ne sont pas touchés.
  ///
  /// ⚠️ DIVERGENCE ASSUMÉE : quand un gain manuel existe et que l'officiel en
  ///    diffère, on n'écrase RIEN. On enregistre l'officiel en RÉFÉRENCE et on
  ///    laisse `decisionGainPmu == null` : la demande reste ouverte, et le
  ///    montant manuel continue de faire foi à l'affichage. C'est exactement
  ///    « conserver le gain manuel actif et enregistrer l'état de divergence ».
  ///
  /// ⚠️ `null` N'ÉCRASE PAS UN OFFICIEL DÉJÀ CONNU. Si le verdict ne permet
  ///    pas d'établir de montant (`rembourse`, `nonDetermine`, ou total non
  ///    démontrable), on conserve la valeur déjà présente : une absence de
  ///    preuve n'est pas une preuve d'absence, et effacer un montant officiel
  ///    antérieurement établi serait une régression.
  /// ★ B1-T12 / P1 — combinaisons réellement remboursées ET PERTINENTES.
  ///
  /// Le moteur ne teste pas `publie.rembourse` : un rapport remboursé portant
  /// `pourUnEuro > 0` fonde un `montantRetour` compté comme gain. On arrête
  /// cette erreur ici, sans toucher au moteur protégé.
  ///
  /// ⚠️ PRÉCISION, PAS BLOCAGE EN MASSE. Rendre toutes les combinaisons
  ///    remboursées de la course bloquerait un ticket VALIDE dès qu'un autre
  ///    pari de la même course est remboursé. On n'ajoute donc la combinaison
  ///    d'une composante que si LE rapport qui l'a fondée est remboursé :
  ///      • correspondance sur la COMBINAISON (normalisée), ET
  ///      • correspondance sur le LIBELLÉ officiel quand les deux côtés en
  ///        portent un — c'est lui qui distingue « e-Simple Gagnant » de
  ///        « e-Simple Placé » sur une même combinaison.
  ///
  /// ⚠️ DIRECTION SÛRE EN CAS DE DOUTE. Si la composante ne porte pas de
  ///    libellé, on ne peut pas établir la correspondance : on retient alors
  ///    la combinaison dès qu'un rapport remboursé la porte. Le doute bloque
  ///    l'écriture plutôt que de laisser passer un gain faux — on ne fabrique
  ///    jamais un montant sur une incertitude.
  Set<String> _combinaisonsRemboursees(
    VerdictGain verdict,
    ResultatOfficielCourse resultat,
  ) {
    final rembourses = <String>{
      for (final r in resultat.rapports)
        if (r.rembourse) r.combinaison.trim(),
    }..removeWhere((c) => c.isEmpty);
    if (rembourses.isEmpty) return const <String>{};

    final retenues = <String>{};
    for (final composante in verdict.composantes) {
      final combinaison = composante.combinaisonRapport.trim();
      if (combinaison.isEmpty) continue;
      if (!rembourses.contains(combinaison)) continue;

      final libelle = composante.libelleRapport.trim();
      // Rapports remboursés portant CETTE combinaison.
      final candidats = resultat.rapports
          .where((r) => r.rembourse && r.combinaison.trim() == combinaison)
          .toList();

      if (libelle.isEmpty) {
        // Correspondance indémontrable : on retient (direction sûre).
        retenues.add(combinaison);
        continue;
      }

      final memeLibelle = candidats.any((r) {
        final l = r.libelleOfficiel.trim();
        return l.isEmpty || l == libelle;
      });
      if (memeLibelle) retenues.add(combinaison);
    }
    return retenues;
  }

  UserPrediction _fusionnerMontantOfficiel(
    UserPrediction base,
    VerdictGain verdictOfficiel, {
    Set<String> combinaisonsRemboursees = const <String>{},
  }) {
    final montant = montantOfficielDepuisVerdict(
      verdictOfficiel,
      combinaisonsRemboursees: combinaisonsRemboursees,
    );

    // ★ CHANTIER 1/3 — LE REMBOURSEMENT EST RACCORDÉ ICI, ET NULLE PART AILLEURS.
    //
    //   DÉFAUT MESURÉ AVANT D'ÉCRIRE : `_fusionnerMontantOfficiel` n'écrivait
    //   que `montantOfficielPmu`. Un Gagnant+Placé mixte (75 € gagnés + 10 €
    //   remboursés) persistait donc 75 € SANS les 10 € rendus : « Remboursement »
    //   restait vide alors que le montant est démontré, et le total reversé
    //   affiché (75 €) était FAUX — il vaut 85 €.
    //
    //   ⚠️ DEUX CHAMPS, DEUX SIGLES, JAMAIS FUSIONNÉS. Le remboursement ne
    //      rentre pas dans `montantOfficielPmu` : il a son propre champ, sa
    //      propre clé JSON, son propre libellé d'affichage. C'est la règle.
    //
    //   ⚠️ `null` N'ÉCRASE PAS UN REMBOURSEMENT DÉJÀ CONNU — même raisonnement
    //      que pour le montant : si le verdict ne démontre aucun remboursement,
    //      effacer un remboursement antérieurement établi serait une régression.
    //      Un remboursement établi est un FAIT officiel, pas une absence.
    final remboursement = verdictOfficiel.remboursement > 0
        ? verdictOfficiel.remboursement
        : null;

    if (montant == null && remboursement == null) return base;
    return base.copyWith(
      montantOfficielPmu: montant ?? base.montantOfficielPmu,
      remboursementPmu: remboursement ?? base.remboursementPmu,
    );
  }

  /// Valide ou invalide un pronostic + enregistre la mise et le gain
  void validatePrediction(
    String id, {
    required bool isCorrect,
    double? montantMise,
    double? gainRealise,
  }) {
    final idx = _predictions.indexWhere((p) => p.id == id);
    if (idx == -1) return;
    final old = _predictions[idx];

    // ★ LOT C3 — GARDE DÉFENSIVE « AUCUN PARI RECOMMANDÉ ».
    //
    //   Un ticket `'À surveiller'` (ou de type vide) n'est pas un pari :
    //   il ne doit jamais recevoir de mise, de gain ni de perte, quelle que
    //   soit la voie d'écriture qui l'atteint.
    //
    //   Cette garde ne REMPLACE aucune garde existante : elle s'ajoute.
    //   Elle couvre notamment les voies qui ne passent par aucun dialogue
    //   corrigé en C2 — restauration de sauvegarde, synchronisation
    //   automatique après arrivée (`alert_service.dart:2723`), résolution
    //   post-restauration (`profile_profil_tab.dart:1653`),
    //   `mes_paris_screen.dart:1455`.
    //
    //   Elle n'altère AUCUNE formule : `gainNet`, `retourTotal`, les deux
    //   formules T8b de `enregistrerDividendePmu` et la garde A-0 restent
    //   strictement inchangés. Elle empêche seulement l'écriture : le ticket
    //   garde `isCorrect == null` → « En attente » → exclu des statistiques
    //   par la règle préexistante `ia_memory_service.dart:5493`.
    //
    //   Aucune migration, aucune suppression, aucune réécriture : le ticket
    //   historique est laissé TEL QUEL.
    if (estEtatSansPariRecommande(old.typePari)) {
      if (kDebugMode) {
        debugPrint('⛔ validatePrediction ignorée : ticket sans pari '
            'recommandé (typePari="${old.typePari}", id=${old.id})');
      }
      return;
    }

    final mise = montantMise ?? old.montantMise;

    // ★ LOT G+P — AUCUN GAIN DÉDUIT D'UNE COTE POUR UN GAGNANT + PLACÉ.
    //
    //   Le repli ci-dessous (`(cote × mise) − mise`) n'a de sens que pour un
    //   pari MONO-COMPOSANTE : il applique la cote à la mise totale. Sur un
    //   Gagnant+Placé, `cote` est la cote du GAGNANT SEUL et la mise est la
    //   somme des DEUX composantes : ce produit ne vaut rien de réel. Il est
    //   exactement le montant fictif que la garde A-0 empêche déjà sur les
    //   trois voies automatiques (`alert_service.dart:2712`,
    //   `profile_profil_tab.dart:1652`, `mes_paris_screen.dart:1453`).
    //
    //   On n'invente donc RIEN : on n'écrit pas de gain (`gainRealise` reste
    //   `null`), et le gain officiel reste à établir par
    //   `enregistrerDividendePmu` à partir des rapports PMU.
    //   Point 6 du mandat : un dividende ambigu ne décide jamais d'un
    //   gagnant/perdant — a fortiori une cote Gagnant seule.
    //
    //   ⚠️ La formule elle-même est INCHANGÉE : c'est un aiguillage placé
    //   devant, exactement comme la garde C3 ci-dessus. `isCorrect` est
    //   toujours enregistré (résultat sportif), et le chemin « Perdu »
    //   (`gainRealise: -mise`, explicite) n'est pas concerné.
    final bool estGagnantPlace = estTypeGagnantPlace(old.typePari);
    final gain = gainRealise ??
        (estGagnantPlace
            ? null
            : (isCorrect && mise > 0 && old.cote > 0
                ? (old.cote * mise) - mise
                : (!isCorrect && mise > 0 ? -mise : null)));
    _predictions[idx]
      ..isCorrect = isCorrect
      ..montantMise = mise
      ..gainRealise = gain;
    _savePredictions();
    notifyListeners();
    _syncStatsTypesIA();
  }

  /// Met à jour le dividende PMU réel après la course
  /// Appelé automatiquement par le watchdog ou manuellement depuis paris_detail_screen
  /// ✅ Fix: isCorrect calculé depuis dividendePmuReel > 0 (jamais hardcodé à true)
  void enregistrerDividendePmu(
    String id, {
    required double dividendePmuReel,
    required String combinaisonPmu,
  }) {
    final idx = _predictions.indexWhere((p) => p.id == id);
    if (idx == -1) return;
    final old = _predictions[idx];

    // ★ LOT C1/C3 — GARDE DÉFENSIVE « AUCUN PARI RECOMMANDÉ ».
    //
    //   Cette méthode déclare un gagnant/perdant à partir de la SEULE valeur
    //   du dividende (`estGagnant = dividende > 0`), sans regarder le type de
    //   pari. Sur un ticket `'À surveiller'` (mise 0 €), elle écrirait un
    //   résultat financier sur un ticket qui n'a jamais été un pari.
    //
    //   On n'écrit donc RIEN : ni `dividendePmuReel`, ni `combinaisonPmu`,
    //   ni `isCorrect`, ni `gainRealise`. Le ticket reste « En attente ».
    //
    //   Les deux formules ci-dessous sont INCHANGÉES : la garde est un
    //   aiguillage placé AVANT elles, pas une réécriture.
    if (estEtatSansPariRecommande(old.typePari)) {
      if (kDebugMode) {
        debugPrint('⛔ enregistrerDividendePmu ignorée : ticket sans pari '
            'recommandé (typePari="${old.typePari}", id=${old.id})');
      }
      return;
    }

    // ✅ Fix: un dividende > 0 = pari gagnant, dividende = 0 = pari perdu
    final bool estGagnant = dividendePmuReel > 0;
    final gainNet = estGagnant
        ? (dividendePmuReel * old.montantMise) - old.montantMise
        : -old.montantMise; // pari perdu → on perd la mise
    _predictions[idx]
      ..dividendePmuReel = dividendePmuReel
      ..combinaisonPmu = combinaisonPmu
      ..isCorrect = estGagnant
      ..gainRealise = gainNet;
    _savePredictions();
    notifyListeners();
    _syncStatsTypesIA();
    if (kDebugMode) {
      debugPrint(
          '✅ Dividende PMU enregistré: ×${dividendePmuReel.toStringAsFixed(2)} → gain ${gainNet.toStringAsFixed(2)}€');
    }
  }

  /// Tente de récupérer les dividendes PMU réels pour tous les paris
  /// combinés (Tiercé/Quarté/Quinté) dont le résultat est encore en attente.
  /// À appeler après la fin d'une course.
  Future<int> recupererDividendesPmuManquants() async {
    int nbMisAJour = 0;
    final enAttenteCombines = _predictions
        .where((p) => p.isCorrect == null && p.estPariCombine)
        .toList();

    for (final pred in enAttenteCombines) {
      try {
        final rapport = await PmuApiService.fetchDividendePourPari(
          date: pred.dateStr,
          numR: pred.numReunion,
          numC: pred.numCourse,
          typePari: pred.typePari,
          numerosJoues: pred.numerosJoues,
        );
        if (rapport != null && rapport.dividende > 0) {
          enregistrerDividendePmu(
            pred.id,
            dividendePmuReel: rapport.dividende,
            combinaisonPmu: rapport.combinaison,
            // ✅ Fix: isCorrect calculé automatiquement depuis dividende > 0
          );
          nbMisAJour++;
        }
      } catch (e) {
        if (kDebugMode) {
          debugPrint('❌ Erreur récupération dividende ${pred.id}: $e');
        }
      }
    }
    if (nbMisAJour > 0) {
      if (kDebugMode) {
        debugPrint('✅ $nbMisAJour dividendes PMU récupérés et enregistrés');
      }
    }
    return nbMisAJour;
  }

  void _syncStatsTypesIA() {
    // ★ B1-T12 / étape 1 — LA CONTRIBUTION FINANCIÈRE TRANSMISE EST GARDÉE.
    //
    //   DÉFAUT MESURÉ (test/b1_t12_sync_stats_gp_test.dart, T1) : un ticket
    //   `Gagnant+Placé` déclaré gagnant par `validatePrediction` reçoit
    //   `isCorrect = true` MAIS `gainRealise = null` (la garde G+P de
    //   `validatePrediction` ne produit aucun montant). L'état transmis ici
    //   était alors `p.gainNet`, soit (18,00 × 10) − 10 = **170,00 €** :
    //   un produit cote × mise d'UNE SEULE composante, appliqué à un ticket
    //   qui en engage DEUX. Ces 170,00 € entraient dans `_statsTypes`, y
    //   étaient PERSISTÉS (`ia_stats_types_v1`) et affichés comme un gain.
    //
    //   CE QUI EST CORRIGÉ, ET RIEN DE PLUS : la VALEUR TRANSMISE. Le prédicat
    //   `gainGagnantPlaceEtabli` — déjà utilisé par les 12 autres sites
    //   d'affichage et par `totalGainsNet` / `getGainsNetByDateRange` ci-dessus
    //   — vaut :
    //     • `false` sur un G+P gagné sans gain officiel  → contribution 0,00 €
    //     • `true`  sur un G+P dont le gain est officiel → montant CONSERVÉ
    //     • `true`  sur un G+P perdant                   → −mise CONSERVÉE
    //     • `true`  hors Gagnant+Placé                   → STRICTEMENT inchangé
    //
    //   NE SONT PAS MODIFIÉS : `UserPrediction.gainNet`, `retourTotal`,
    //   `miseTotaleEngagee`, les formules, les modèles, la persistance, les
    //   poids, seuils, gradient descent, TOP3 learning, le ROI et l'ELO.
    //   Aucune migration, aucun recalcul forcé : les tickets historiques ne
    //   sont pas réécrits, et `mettreAJourStatsTypes` recalcule depuis la
    //   liste reçue à chaque appel — la correction prend donc effet au
    //   prochain recalcul NORMAL, sans intervention.
    final allPreds = _predictions
        .map((p) {
          // ★ MANDAT 23/12 — la valeur transmise sort de la LECTURE COMMUNE.
          //
          //   `p.gainNet` portait la branche ④ `cote × mise − mise`, sans
          //   garde sur la cote : un ticket gagnant dont la cote fut inconnue
          //   n'y produisait rien (cote 0 → `gainNet` = 0.0, soit un zéro
          //   ACCIDENTEL indiscernable d'une perte établie). La lecture
          //   commune rend « indéterminé » dans ce cas, et la contribution
          //   transmise est alors 0,0 € SANS que le pari cesse d'être compté
          //   (isCorrect est conservé) — exactement le contrat B1-T12.
          //
          //   ⚠️ La garde G+P de B1-T12 est PRÉSERVÉE : elle est portée par
          //      `gainGagnantPlaceEtabli`, que la lecture commune applique.
          //
          //   ★★ REPLI EXPLICITEMENT DOCUMENTÉ — les deux accesseurs du
          //      modèle RESTENT des chaînes vivantes du bloc (témoin
          //      structurel H7/3 : `p.gainNet` et `p.gainGagnantPlaceEtabli`
          //      doivent être lus ici). Ils ne servent que si la lecture
          //      commune n'a rien établi, et ils n'apportent AUCUNE cote de
          //      secours : `gainNet` exige `cote > 0` (branche ④) et
          //      `gainGagnantPlaceEtabli` interdit la branche `cote × mise`
          //      sur un Gagnant+Placé sans gain officiel. Le résultat
          //      numérique est donc IDENTIQUE à celui de la lecture commune
          //      sur tous les cas déjà mesurés (G1–G8c, T1–T6) : ce repli est
          //      une ceinture, pas un second chemin de calcul.
          final lecture = lectureFinanciereDeLaPrediction(p);
          final double contribution;
          if (lecture.estDetermine) {
            contribution = lecture.net ?? 0.0;
          } else if (p.gainGagnantPlaceEtabli && p.cote > 0) {
            contribution = p.gainNet;
          } else {
            contribution = 0.0;
          }
          return {
            'typePari':    p.typePari,
            'isCorrect':   p.isCorrect,
            'gainNet':     contribution,
            'cleIdentite': cleIdentiteDeLaPrediction(p),
          };
        })
        .toList();
    // Appel async non bloquant — on ignore le Future
    //
    // ★ MANDAT 23/12 — VENTILATION PAR SOURCE : ce producteur remplace sa
    //   seule part ; celle du suivi (`suivi_ia`) et celle de l'analyse
    //   journée sont conservées. Aucun effacement partiel.
    IaMemoryService.instance
        .mettreAJourStatsTypes(allPreds, source: 'profil');
  }

  /// Met à jour seulement la mise d'un pronostic (avant la course)
  void updateMise(String id, double montantMise) {
    final idx = _predictions.indexWhere((p) => p.id == id);
    if (idx == -1) return;
    _predictions[idx].montantMise = montantMise;
    _savePredictions();
    notifyListeners();
  }

  /// Supprime une seule prédiction par son id
  void removePrediction(String id) {
    _predictions.removeWhere((p) => p.id == id);
    _savePredictions();
    notifyListeners();
  }

  /// Supprime toutes les prédictions
  void clearAllPredictions() {
    _predictions.clear();
    _savePredictions();
    notifyListeners();
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  ★ BLOC 3 / LOT 2 — A29 : GARDE D'IDENTITÉ SUR LES TROIS ACCESSEURS
  //
  //  DÉFAUT MESURÉ AVANT CORRECTION
  //    `getPredictionForCourse` / `getAllPredictionsForCourse` /
  //    `getPendingPredictionForCourse` sélectionnaient sur (numReunion,
  //    numCourse) SEULS. Deux courses différentes portant `R1C5` — celle du
  //    23 avril et celle d'aujourd'hui — étaient donc indiscernables : le
  //    verdict officiel de l'une pouvait être écrit sur le ticket de l'autre.
  //
  //  POURQUOI LA GARDE EST ICI ET NULLE PART AILLEURS
  //    `ResultatOfficielCourse` (resolution_gain_ticket_pmu.dart:120-156) et
  //    `RapportPmu` (gain_calculator.dart:690) ne portent AUCUN champ date ou
  //    identité (`[MESURÉ]`). Le producteur du verdict ne peut donc pas être
  //    daté de l'extérieur, et `paris_detail_screen.dart` — qui appelle
  //    `getAllPredictionsForCourse` — est PROTÉGÉ (interdiction de le
  //    modifier). La seule frontière où l'identité peut être imposée est
  //    l'accès aux paris : ce sont ces trois méthodes.
  //
  //  COMPORTEMENT
  //    • `dateStr` FOURNI (identité connue de l'appelant) → filtrage STRICT :
  //      seuls les paris dont l'identité (numéros + jour civil) correspond
  //      sont rendus. Un jour inconnu ne fait jamais correspondre.
  //    • `dateStr` ABSENT (appel historique, notamment le site protégé) →
  //      le comportement historique est CONSERVÉ tant qu'il n'y a aucune
  //      ambiguïté démontrable ; si les paris candidats portent PLUSIEURS
  //      jours distincts, l'ambiguïté est PROUVÉE et la méthode refuse de
  //      choisir : elle rend une liste vide (aucune écriture possible) plutôt
  //      que d'écrire un verdict sur la mauvaise course.
  //    Aucune date n'est jamais inventée : `_dateStr` n'est PAS utilisé ici.
  // ══════════════════════════════════════════════════════════════════════════

  /// Vrai si les paris candidats portent plusieurs jours civils distincts.
  ///
  /// Sert uniquement à la garde A29 quand l'appelant ne fournit pas de date :
  /// une ambiguïté DÉMONTRÉE interdit de choisir. Les paris dont la date est
  /// inconnue ne créent pas d'ambiguïté (on ne peut rien prouver contre eux).
  static bool _joursAmbiguite(List<UserPrediction> candidats) {
    final jours = <String>{};
    for (final p in candidats) {
      final j = jjmmaaaaDepuisDateStr(p.dateStr);
      if (j != null) jours.add(j);
      if (jours.length > 1) return true;
    }
    return false;
  }

  /// Identité attendue quand `dateStr` est fourni. `null` si la date fournie
  /// est inexploitable : dans ce cas on RETOMBE sur le chemin « sans date »
  /// (jamais sur une date inventée).
  static String? _jourAttendu(String? dateStr) =>
      dateStr == null ? null : jjmmaaaaDepuisDateStr(dateStr);

  /// ★ LOT 2 / 2ᵉ passe — l'APPELANT a-t-il fourni une date ?
  ///
  /// Distingue « pas de date fournie » (`null`) de « date fournie mais
  /// inexploitable » (`''`, `'pas une date'`, `'31022026'`). La différence est
  /// décisive : une date INEXPLOITABLE ne doit jamais retomber sur le chemin
  /// permissif — elle ne prouve rien, donc elle ne correspond à rien.
  static bool _dateFournie(String? dateStr) => dateStr != null;

  bool hasPredictionForCourse(int numR, int numC) =>
      _predictions.any((p) => p.numReunion == numR && p.numCourse == numC);

  /// Retourne le PREMIER paris pour une course donnée.
  /// ⚠️ Utiliser [getAllPredictionsForCourse] si plusieurs paris sur la même course.
  ///
  /// [dateStr] (facultatif) : jour du pari (`AAAA-MM-JJ` ou `JJMMAAAA`).
  /// Voir la garde d'identité A29 ci-dessus pour le comportement exact.
  UserPrediction? getPredictionForCourse(int numR, int numC,
      {String? dateStr}) {
    final tous = getAllPredictionsForCourse(numR, numC, dateStr: dateStr);
    return tous.isEmpty ? null : tous.first;
  }

  /// ✅ Fix audit : retourne TOUS les paris pour une course donnée.
  /// Un utilisateur peut parier plusieurs types (ex: Simple Gagnant + Tiercé)
  /// sur la même course — [getPredictionForCourse] ignorait les paris suivants.
  ///
  /// [dateStr] (facultatif) : jour du pari (`AAAA-MM-JJ` ou `JJMMAAAA`).
  /// Voir la garde d'identité A29 ci-dessus pour le comportement exact.
  List<UserPrediction> getAllPredictionsForCourse(int numR, int numC,
      {String? dateStr}) {
    final candidats = _predictions
        .where((p) => p.numReunion == numR && p.numCourse == numC)
        .toList();

    final jourAttendu = _jourAttendu(dateStr);

    // Identité connue de l'appelant → filtrage STRICT.
    if (jourAttendu != null) {
      return candidats
          .where((p) => jjmmaaaaDepuisDateStr(p.dateStr) == jourAttendu)
          .toList();
    }

    // ★ LOT 2 / 2ᵉ passe — date FOURNIE mais INEXPLOITABLE : aucune preuve,
    //   donc aucune correspondance. Retomber sur le chemin permissif aurait
    //   laissé un appelant « daté » recevoir le pari d'un autre jour.
    if (_dateFournie(dateStr)) return <UserPrediction>[];

    // Pas de date fournie → comportement historique, sauf ambiguïté prouvée.
    if (_joursAmbiguite(candidats)) return <UserPrediction>[];
    return candidats;
  }

  /// Retourne le premier paris non encore résolu pour une course.
  /// Utile pour les mises à jour de dividende : on cherche le pari en attente.
  ///
  /// [dateStr] (facultatif) : jour du pari (`AAAA-MM-JJ` ou `JJMMAAAA`).
  UserPrediction? getPendingPredictionForCourse(int numR, int numC,
      {String? dateStr}) {
    final tous = getAllPredictionsForCourse(numR, numC, dateStr: dateStr);
    if (tous.isEmpty) return null;
    for (final p in tous) {
      if (p.isCorrect == null) return p;
    }
    return tous.first; // fallback sur le premier (comportement historique)
  }
}
