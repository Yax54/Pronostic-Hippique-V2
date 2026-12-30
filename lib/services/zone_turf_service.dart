// ═══════════════════════════════════════════════════════════════════
//  ZONE-TURF SERVICE — Données réelles via API PMU officielle
//  ⚠️ L'ancien proxy Python (localhost:5060) ne fonctionnait pas sur
//     mobile Android. Ce service utilise maintenant l'API PMU directement.
// ═══════════════════════════════════════════════════════════════════

import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../data/connaissances/_acquisition/acquisition_pmu.dart';
import '../data/connaissances/_adapters/pont_elo.dart';
import '../data/connaissances/_core/depot.dart' show DepotConnaissances;
import '../data/connaissances/_core/identifiants.dart' as ident;
import '../models/zt_models.dart';
// ★ BLOC 3 / LOT 2 — §4 A47 : validation calendaire du jour d'acquisition
//   (`estDateCourseCalendaireValide`, helpers A45). Import ADDITIF.
import '../utils/date_utils.dart'
    show estDateCourseCalendaireValide, jjmmaaaaDepuisDateStr;
import '../data/connaissances/_services/corpus_performances.dart';
import 'arrivee_officielle_service.dart';
import '../data/connaissances/_services/resolveur_identite.dart';
import 'ia_pronostic_engine.dart';
// ★ BLOC 3 / LOT 2 — A30 : mutualisation du transport « programme » avec
//   `PmuApiService.fetchProgramme`. Import ADDITIF.
import 'programme_brut_pmu.dart';
// ★ CHANTIER 56 / LOT 2 / É5 — RACCORDEMENT 1 : capture T₀ adossée au premier
//   pronostic réellement produit. Import ADDITIF ; aucun import existant touché.
import 'raccordement_cycle_t0.dart';
// ★ ARB-53 — coordinateur de rapprochement T₀ ↔ informations PMU. Import
//   ADDITIF. `ZoneTurfService` reste PRODUCTEUR de l'ancien pronostic : il
//   n'apprend rien des informations externes, il signale seulement à la fin
//   effective de sa capture qu'une référence T₀ existe.
import 'coordinateur_rapprochement_pmu.dart';
import 'chaine_financiere_officielle.dart'
    show
        raccorderPronosticsDepuisGroupesL0,
        PreuveDefinitifL0,
        raccordementHistoriqueSurPreuves,
        kMaxPronosticsAgeJours,
        StatutRaccordement;
import 'resultat_officiel_repository.dart' show IdentiteCoursePmu;
// ★ RM-05 (14/12/2026) — Additif : admissibilité temporelle de la cote.
import 'admissibilite_cote_pmu.dart';

/// Nature de l'issue d'un chargement de programme.
///
/// ═══════════════════════════════════════════════════════════════════════════
///  POURQUOI CET ENUM EXISTE — DÉFAUT MESURÉ AVANT SA CRÉATION
///
///  `chargerProgramme` rendait `[]` dans quatre situations de nature
///  DIFFÉRENTE, sans aucun moyen de les distinguer :
///
///    • journée légitimement sans course  → ne rien réessayer ;
///    • coupure réseau (aucune réponse)   → réessayer plus tard ;
///    • corps illisible (JSON invalide)   → réessayer, mais c'est un incident ;
///    • erreur serveur (HTTP ≠ 200)       → réessayer plus tard ;
///    • programme lu, tous partants en échec → programme INCOMPLET.
///
///  MESURE (test/audit/mecanismes_actualisation_mesure_test.dart, M6-a) :
///  les quatre premières produisaient toutes `length == 0`, et rien d'autre
///  n'était publié. L'appelant ne pouvait donc pas décider entre « réessayer »
///  et « cette journée n'a pas de course » — c'est exactement ce que §2 exige
///  de distinguer.
///
///  ⚠️ CET ENUM NE MODIFIE AUCUNE RÈGLE MÉTIER : il ne fait que NOMMER ce qui
///     était déjà vrai mais indicible. Les valeurs de retour de
///     `chargerProgramme` sont inchangées.
/// ═══════════════════════════════════════════════════════════════════════════
enum IssueChargement {
  /// Rien n'a encore été tenté dans ce processus.
  inconnue,

  /// Au moins une course a été lue avec ses partants : chargement exploitable.
  complet,

  /// Des réunions ont été lues, mais AUCUNE course n'a de partant.
  /// Le programme existe, il n'est simplement pas encore alimenté par le PMU.
  incomplet,

  /// Le PMU a répondu 200 avec zéro réunion : journée légitimement sans course.
  /// Ce n'est PAS une erreur et cela ne doit pas déclencher de réessai agressif.
  aucuneCourse,

  /// Aucune réponse n'a été obtenue (réseau coupé, délai dépassé).
  reseauIndisponible,

  /// Une réponse a été obtenue mais elle est inexploitable (JSON illisible,
  /// structure absente). Distinct de « aucune réponse » : la source est
  /// joignable, c'est son contenu qui ne l'est pas.
  reponseInvalide,

  /// La source a répondu par une erreur (HTTP ≠ 200).
  erreurServeur,

  /// Un chargement était déjà en vol pour cette date : aucune requête n'a été
  /// émise par cet appel, il partage le résultat du chargement en cours.
  mutualise;

  /// Vrai si cette issue atteste que la SOURCE a répondu de façon exploitable.
  ///
  /// ⚠️ `aucuneCourse` et `incomplet` sont des RÉUSSITES, et c'est important :
  ///    une journée sans course n'est pas une panne, et un programme encore
  ///    sans partant n'est pas un échec réseau. Les traiter comme des échecs
  ///    ferait afficher une erreur pour un état parfaitement normal, et
  ///    déclencherait des réessais inutiles (§2 : prévention des boucles et
  ///    des traitements redondants).
  ///
  /// ⚠️ `mutualise` n'est jamais publiée comme issue courante : elle ne décrit
  ///    qu'un appel, pas un chargement.
  bool get estReussite =>
      this == IssueChargement.complet ||
      this == IssueChargement.incomplet ||
      this == IssueChargement.aucuneCourse;
}

class ZoneTurfService {
  // API PMU officielle (accessible depuis mobile et web)
  /// ★ ACQUISITION CANONIQUE — `AcquisitionPmu.base` est l'unique autorité
  /// d'URL. Cette constante DÉLÈGUE ; elle ne redéfinit rien.
  static const String _pmuBase = AcquisitionPmu.base;
  static const String _pmuSpec = 'specialisation=INTERNET';

  // ══════════════════════════════════════════════════════════════════════════
  //  MUTUALISATION DES CHARGEMENTS SIMULTANÉS
  //
  //  ⚠️ DÉFAUT MESURÉ AVANT CETTE CORRECTION (M1-a) :
  //     deux appels simultanés de `chargerProgramme` pour la MÊME journée
  //     émettaient 2 requêtes `/programme`, 2 lots de `participants` et 2 lots
  //     de `performances-detaillees/pretty` — soit 6 requêtes mesurées.
  //     Le cache TTL ne pouvait rien y faire : aucune des deux requêtes
  //     n'était terminée quand la seconde a démarré, donc `_cache[dateStr]`
  //     était encore vide pour les deux.
  //
  //  CE QUE FAIT CETTE TABLE : elle associe à chaque date EN VOL le `Future`
  //  du chargement déjà commencé. Un second appel sur la même date reçoit CE
  //  future, sans émettre de requête.
  //
  //  ⚠️ CE QUE CE N'EST PAS :
  //    • ce n'est pas un cache : l'entrée est retirée dès que le chargement
  //      se termine, qu'il réussisse ou échoue. Un appel ultérieur refait donc
  //      le travail — c'est le TTL qui décide, pas cette table ;
  //    • ce n'est pas une fusion de dates : la clé EST la date. Deux dates
  //      distinctes restent deux chargements distincts (mesuré en M1-b).
  //    • cela ne change pas le résultat : le second appel reçoit exactement la
  //      liste du premier, sans copie ni reconstruction.
  // ══════════════════════════════════════════════════════════════════════════

  /// Une opération de chargement en vol, avec sa génération d'engagement.
  ///
  /// Deux opérations de générations différentes ne sont JAMAIS mutualisées :
  /// la seconde appartient à un état que la première ne décrit plus.
  /// L'identité de l'objet sert au retrait : seule l'opération qui a INSÉRÉ
  /// l'entrée peut la retirer.
  static final Map<String, _ChargementEnVol> _chargementsEnVol =
      <String, _ChargementEnVol>{};

  /// Nature de l'issue du DERNIER chargement terminé. Observée par les tests et
  /// exploitable par l'appelant. Ne conditionne aucune règle métier.
  static IssueChargement _issueCourante = IssueChargement.inconnue;
  static IssueChargement get issueCourante => _issueCourante;

  /// Nombre d'appels qui ont réellement ÉMIS des requêtes (par opposition à
  /// ceux qui ont partagé un chargement en vol). Mesure la mutualisation.
  static int _nbChargementsEmis = 0;
  static int get nbChargementsEmis => _nbChargementsEmis;

  /// Nombre d'appels qui ont PARTAGÉ un chargement en vol.
  static int _nbChargementsMutualises = 0;
  static int get nbChargementsMutualises => _nbChargementsMutualises;

  /// Remet les compteurs à zéro. Réservé aux tests de mesure.
  @visibleForTesting
  static void reinitialiserCompteursMutualisation() {
    _nbChargementsEmis = 0;
    _nbChargementsMutualises = 0;
  }

  // Proxy web uniquement (même origine)
  static String get _proxyBase {
    if (kIsWeb) {
      final origin = Uri.base.origin;
      return '$origin/api/pmu';
    }
    return _pmuBase;
  }

  static Map<String, String> get _headers => {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      };

  // Cache en mémoire pour éviter les requêtes répétées
  static final Map<String, List<ZtReunion>> _cache = {};
  static final Map<String, DateTime> _cacheTime = {};

  // Le cache réseau peut déjà contenir un programme plus récent.
  // Une publication locale ne crée aucune entrée et ne change jamais le TTL.
  static void remplacerProgrammeSiCourant(
      String jour, List<ZtReunion> avant, List<ZtReunion> apres) {
    if (identical(_cache[jour], avant)) _cache[jour] = apres;
  }

  // ── Cache des HISTORIQUES DÉTAILLÉS (`performances-detaillees/pretty`) ──
  //
  //   MESURES QUI JUSTIFIENT CE CACHE (mesurées le 26/11/2026, pas supposées):
  //     • `/programme/{date}/R{n}/performances-detaillees/pretty`  → HTTP 420
  //     • `/programme/{date}/performances-detaillees/pretty`       → HTTP 420
  //     • `/programme/{date}/R{n}/C{n}/performances-detaillees/pretty` → HTTP 200
  //   ⇒ AUCUNE mutualisation par réunion ni par journée n'est possible. Le seul
  //     niveau servi est celui de la COURSE (~47 Ko dans le cas mesuré).
  //
  //   CONSÉQUENCE ASSUMÉE ET MESURÉE : l'enrichissement coûte UN appel réseau
  //   supplémentaire PAR COURSE. Sans ce cache, un simple rafraîchissement de
  //   l'écran d'accueil (qui relit tout le programme) rejouerait 50 requêtes
  //   pour un programme de 50 courses. Le cache évite cela : une même course
  //   n'est téléchargée qu'une fois par fenêtre de validité.
  //
  //   Clé = `{dateStr}/R{nR}/C{nC}` — même identité que l'URL, donc aucune
  //   collision entre deux courses de même numéro sur des dates différentes.
  static final Map<String, Map<String, _HistoCheval>> _cachePerfDetail = {};
  static final Map<String, DateTime> _cachePerfDetailTime = {};

  // Composition des courses : PLUS AUCUN FICHIER.
  //
  // Historique de la correction, parce qu'elle est instructive :
  //   1. la composition vivait d'abord dans une map en mémoire → vidée par
  //      tout reset, corpus inexploitable hors ligne (mesuré : 0 critère
  //      alimenté sur 14 partants) ;
  //   2. elle a été déplacée dans `cache/index_noms_partants.json` → le
  //      problème du reset était réglé, mais la connaissance permanente
  //      dépendait d'un dossier JETABLE, ce qui est une faute de conception :
  //      vider `cache/` rendait le corpus muet ;
  //   3. elle est désormais stockée en SQLite, dans la table `observations`
  //      (déclarée PERMANENTE : jamais purgée, sauvegardée et restaurée avec
  //      le reste, indexée sur `id_course`).
  //
  // Elle est donc AUTOMATIQUEMENT RECONSTRUCTIBLE depuis la base : aucun
  // fichier temporaire n'est nécessaire, et aucun nettoyage de cache ne peut
  // rendre les connaissances inaccessibles.

  /// Durée de validité du cache d'historiques. Alignée sur la sémantique du
  /// cache de programme (15 min) : un historique de courses PASSÉES ne change
  /// plus, mais le cache reste borné pour ne pas retenir indéfiniment un
  /// programme dont la journée est terminée.
  static const Duration _ttlPerfDetail = Duration(minutes: 20);

  /// Nombre d'appels réseau réellement effectués vers
  /// `performances-detaillees/pretty` depuis le démarrage du processus.
  /// Sert UNIQUEMENT à mesurer le coût réel de l'enrichissement (tests et
  /// rapport d'audit). Ne conditionne aucune décision métier.
  static int _nbAppelsPerfDetail = 0;
  @visibleForTesting
  static int get nbAppelsPerfDetail => _nbAppelsPerfDetail;
  @visibleForTesting
  static void reinitialiserCompteurPerfDetail() {
    _nbAppelsPerfDetail = 0;
  }

  /// Hippodrome de la course en cours de chargement, renseigné par
  /// `chargerProgramme` juste avant d'appeler `_chargerPartants`.
  ///
  /// Pourquoi un champ statique plutôt qu'un paramètre : `_chargerPartants`
  /// est appelé depuis la boucle de `chargerProgramme`, qui dispose déjà du
  /// libellé de la réunion (`lieu`). Ajouter un paramètre aurait modifié la
  /// signature d'une méthode appelée depuis un seul endroit, mais ce champ
  /// évite de propager un 5ᵉ argument à travers un appel déjà dense. Il est
  /// réinitialisé à chaque réunion pour ne jamais fuiter d'une course à
  /// l'autre.

  /// Distance (en mètres) de la course en cours de chargement, renseignée par
  /// `chargerProgramme` avant l'appel à `_chargerPartants`. Sert au filtre
  /// ±100 m de la musique par distance.

  /// ★ L1 — Compteur de reset, incrémenté UNIQUEMENT par
  /// [viderCachePourResetComplet]. Il ne sert qu'à une chose : permettre à un
  /// `chargerProgramme()` EN VOL de constater qu'un reset a eu lieu pendant son
  /// appel réseau, et donc de ne PAS écrire la capture L0 d'un état aboli.
  ///
  /// Il ne protège pas le cache lui-même (c'est le rôle de la purge, inchangée)
  /// et ne conditionne AUCUN comportement existant : il n'est lu que par la
  /// capture L0.
  static int _generationReset = 0;

  /// Nombre de resets observés depuis le démarrage du processus. Exposé pour
  /// les tests ; ne doit pas être utilisé comme décision métier.
  @visibleForTesting
  static int get generationReset => _generationReset;

  // Rétro-compat supprimé (fix #5 — champs unused)

  // ──────────────────────────────────────────────────────────────────
  // CHARGER LE PROGRAMME COMPLET via API PMU officielle
  // Fonctionne sur mobile Android ET sur web
  // ──────────────────────────────────────────────────────────────────
  static Future<List<ZtReunion>> chargerProgramme({
    bool forceRefresh = false,
    DateTime? date,
  }) async {
    final dateStr = date != null ? _dateToStr(date) : _todayStr();

    // ── MUTUALISATION, RESTREINTE À LA GÉNÉRATION COURANTE ────────────────
    //  Placée AVANT tout `await`, donc dans la même section synchrone que la
    //  lecture de la table : deux appels réellement simultanés ne peuvent pas
    //  s'intercaler entre le test d'existence et l'enregistrement.
    //
    //  ⚠️ `forceRefresh: true` ne contourne PAS la mutualisation, et c'est
    //     délibéré : si un chargement est DÉJÀ en vol, sa requête est en cours
    //     d'exécution au moment où l'appelant demande la sienne. Émettre une
    //     seconde requête ne donnerait pas une donnée plus fraîche — elle
    //     donnerait la même, un instant plus tard. Le sens de `forceRefresh`
    //     est « ne pas servir le cache TTL », il n'est pas « dupliquer une
    //     requête déjà partie ».
    //
    //  ★ CHANTIER 63 — CORRECTION DU FRANCHISSEMENT DE RESET.
    //
    //  AVANT : la table ne retenait que le `Future`, sans sa génération. Un
    //  appelant entrant APRÈS un reset retrouvait donc l'opération engagée
    //  AVANT ce reset et s'y mutualisait — mesuré par le test U.2
    //  (`mutualisés=1`, `identical(rA, rB) == true`). L'appelant neuf recevait
    //  ainsi un résultat produit par un état que le reset avait aboli.
    //
    //  APRÈS : la mutualisation exige l'ÉGALITÉ DES GÉNÉRATIONS. Une opération
    //  d'une génération antérieure est simplement IGNORÉE — elle n'est ni
    //  annulée ni purgée (son détenteur doit pouvoir achever son propre
    //  nettoyage), elle cesse seulement d'être partageable. L'appelant de la
    //  génération courante engage sa propre opération.
    //
    //  ⚠️ CE N'EST PAS UNE PURGE : l'entrée ancienne reste en place jusqu'à ce
    //     que SON opération la retire (retrait par identité, plus bas). Aucune
    //     opération en vol ne se voit privée de sa référence.
    final dejaEnVol = _chargementsEnVol[dateStr];
    if (dejaEnVol != null && dejaEnVol.generation == _generationReset) {
      _nbChargementsMutualises++;
      final resultat = await dejaEnVol.future;
      // L'issue publiée reste celle du chargement réellement effectué : le
      // fait qu'un appelant ait partagé ne change pas la nature du résultat.
      return resultat;
    }

    // ★ L1 : témoin de reset. Photographié ICI, AVANT l'appel réseau, pour
    // pouvoir détecter un reset survenu PENDANT le chargement (le réseau peut
    // durer 20 s). Si la génération a bougé, la capture L0 ET l'écriture du
    // cache sont abandonnées : un chargement rendu obsolète par un reset ne
    // doit rien écrire.
    //
    // ★ CHANTIER 63 : ce témoin EST désormais propagé jusqu'aux deux lignes
    //   d'écriture du cache (`_cache` / `_cacheTime`), qui ne l'étaient pas.
    //   C'était la cause mesurée du défaut (a) : un chargement d'avant le
    //   reset ré-alimentait le cache après celui-ci.
    final generationResetAuDemarrage = _generationReset;

    // Vérifier le cache (valide 15 min)
    final cached = _cache[dateStr];
    final cTime = _cacheTime[dateStr];
    if (!forceRefresh &&
        cached != null &&
        cTime != null &&
        DateTime.now().difference(cTime).inMinutes < 15) {
      if (kDebugMode) debugPrint('PMU Cache: données valides pour $dateStr');
      return cached;
    }

    // Engagement du chargement : la table reçoit l'opération AVANT que la
    // méthode ne la complète, de sorte qu'un appelant entrant pendant les
    // `await` suivants la trouve — s'il appartient à la même génération.
    final operation = _ChargementEnVol(generationResetAuDemarrage);
    _chargementsEnVol[dateStr] = operation;
    _nbChargementsEmis++;

    try {
      final resultat = await _chargerProgrammeEffectif(
        dateStr: dateStr,
        forceRefresh: forceRefresh,
        generationResetAuDemarrage: generationResetAuDemarrage,
      );
      operation.completer.complete(resultat);
      return resultat;
    } catch (e, p) {
      // Un échec doit être transmis TEL QUEL aux appelants mutualisés : ils
      // partagent une issue, pas seulement un succès.
      operation.completer.completeError(e, p);
      rethrow;
    } finally {
      // ══════════════════════════════════════════════════════════════════════
      //  RETRAIT SYNCHRONE, ET RETRAIT PAR IDENTITÉ.
      //
      //  Le retrait doit être SYNCHRONE : `completer.complete()` programme la
      //  reprise des appelants en microtâche, et cette reprise passerait AVANT
      //  un retrait différé. Un appel SÉQUENTIEL retrouverait alors l'entrée
      //  et recevrait un résultat DÉJÀ TERMINÉ sans émettre de requête
      //  (régression M6-a mesurée, corrigée).
      //
      //  ★ CHANTIER 63 — LE RETRAIT VÉRIFIE L'IDENTITÉ.
      //
      //  AVANT : `_chargementsEnVol.remove(dateStr)` retirait l'entrée
      //  PRÉSENTE, quelle qu'elle fût. Or une opération ancienne (génération
      //  antérieure) peut se terminer APRÈS l'engagement d'une opération neuve
      //  sur la même date : elle supprimait alors du registre l'opération
      //  NEUVE, encore en vol. Celle-ci devenait introuvable pour les
      //  appelants suivants — double requête, et perte de la mutualisation
      //  légitime.
      //
      //  APRÈS : on ne retire que si l'entrée présente est encore CELLE de
      //  cette opération. Une opération qui a été remplacée ne supprime rien.
      // ══════════════════════════════════════════════════════════════════════
      if (identical(_chargementsEnVol[dateStr], operation)) {
        _chargementsEnVol.remove(dateStr);
      }
    }
  }

  /// Chargement EFFECTIF d'une journée : c'est ici que les requêtes partent.
  ///
  /// Extrait de `chargerProgramme` pour que la mutualisation et la publication
  /// d'issue restent lisibles séparément de la logique de lecture. Aucune
  /// règle de lecture n'est modifiée : le corps est celui d'origine.
  /// ★ §5 — LECTURE PURE DE L'OUVERTURE À LA VENTE, EXTRAITE POUR ÊTRE PROUVÉE.
  ///
  /// Rend `null` quand l'information est INCONNUE — et non une liste vide.
  /// C'est toute la correction du §5.2 : « absence de preuve » n'est pas
  /// « preuve de fermeture ».
  ///
  /// Paramètres et contrat :
  ///  • [instantDepartMs] : `heureDepart` publié par le PMU (ms epoch). `0` ou
  ///    négatif ⇒ inconnu.
  ///  • [instantAcquisitionMs] : instant AUTHENTIQUE de réception du programme.
  ///    ⚠️ Ce n'est JAMAIS l'instant de parsing : voir §5.1.
  ///  • [paris] : la liste `paris[]` du JSON, telle quelle.
  ///
  /// Rend :
  ///  • `null` si le départ est inconnu, si l'acquisition est postérieure au
  ///    départ, si `paris` n'est pas publié, ou si AUCUN `enVente` booléen
  ///    n'est lisible ;
  ///  • la liste des types EXPLICITEMENT OUVERTS (`enVente == true`) sinon,
  ///    éventuellement VIDE — et une liste vide signifie alors réellement
  ///    « connu et aucun ouvert ».
  ///
  /// ⚠️ Un pari dont le champ `enVente` est ABSENT n'entre ni dans la liste ni
  ///    dans les motifs de nullité : son ouverture est simplement inconnue, et
  ///    il n'est donc pas déclaré fermé par son absence.
  ///
  /// PURE : aucune horloge lue ici, aucune écriture, aucun accès disque.
  ///
  /// ───────────────────────────────────────────────────────────────────────────
  ///  ⚠️ CETTE FONCTION NE PORTE QUE LA LISTE DES OUVERTS. Elle est conservée
  ///  telle quelle parce qu'elle est le contrat prouvé des témoins ① à ⑦. Le
  ///  PARSEUR, lui, appelle [observationEnVenteDepuisParisJson], qui rend EN
  ///  PLUS les types dont le champ n'était pas renseigné (§5.2).
  /// ───────────────────────────────────────────────────────────────────────────
  static List<String>? parisEnVenteDepuisParisJson({
    required int instantDepartMs,
    required int instantAcquisitionMs,
    required Object? paris,
  }) =>
      _decoderEnVente(
        instantDepartMs: instantDepartMs,
        instantAcquisitionMs: instantAcquisitionMs,
        paris: paris,
      ).$1;

  /// ★ §5.2 — LE DÉCODAGE COMPLET : ouverts **ET** non renseignés.
  ///
  /// Même contrat d'admissibilité temporelle que
  /// [parisEnVenteDepuisParisJson] (départ connu, acquisition antérieure au
  /// départ, `paris` publié, au moins un `enVente` réellement lu). S'y ajoute
  /// le SECOND ensemble, sans lequel la distinction exigée par le §5.2 est
  /// perdue :
  ///
  ///  • `$1` = types EXPLICITEMENT OUVERTS (`enVente == true`) ;
  ///  • `$2` = types PRÉSENTS DANS L'OFFRE dont le champ `enVente` est ABSENT ou
  ///    MAL TYPÉ — donc dont l'ouverture n'est PAS ÉTABLIE.
  ///
  /// Les deux valent `null` ensemble quand aucune observation admissible n'a
  /// eu lieu. Un type FERMÉ n'appartient à aucun des deux ensembles : c'est
  /// précisément ce qui le distingue d'un type NON RENSEIGNÉ.
  ///
  /// PURE : aucune horloge lue ici, aucune écriture, aucun accès disque.
  static (List<String>?, List<String>?) observationEnVenteDepuisParisJson({
    required int instantDepartMs,
    required int instantAcquisitionMs,
    required Object? paris,
  }) =>
      _decoderEnVente(
        instantDepartMs: instantDepartMs,
        instantAcquisitionMs: instantAcquisitionMs,
        paris: paris,
      );

  static (List<String>?, List<String>?) _decoderEnVente({
    required int instantDepartMs,
    required int instantAcquisitionMs,
    required Object? paris,
  }) {
    // ① Admissibilité temporelle : le départ doit être STRICTEMENT postérieur
    //    à l'acquisition. Sinon la valeur a été relevée après le départ (ou à
    //    une date inconnue) : elle ne peut rien dire du jouable.
    if (instantDepartMs <= 0 || instantAcquisitionMs <= 0) {
      return (null, null);
    }
    if (instantDepartMs <= instantAcquisitionMs) return (null, null);

    // ② `paris` doit être PUBLIÉ et non vide. Absent ⇒ inconnu.
    if (paris is! List || paris.isEmpty) return (null, null);

    final List<String> ouverts = <String>[];
    // ★ §5.2 — LE SECOND ENSEMBLE, SANS LEQUEL LA DISTINCTION EST PERDUE.
    final List<String> nonRenseignes = <String>[];
    bool auMoinsUneInfoExploitable = false;
    for (final Object? p in paris) {
      if (p is! Map<String, dynamic>) continue;
      final String typePari = (p['typePari'] as String? ?? '').trim();
      if (typePari.isEmpty) continue;
      final Object? enVente = p['enVente'];
      // ③ Champ absent ou mal typé ⇒ INEXPLOITABLE. Il n'est NI ouvert NI
      //    fermé : il rejoint les « non renseignés », et son absence de
      //    `parisEnVente` ne pourra donc PAS être lue comme une fermeture.
      if (enVente is! bool) {
        if (!nonRenseignes.contains(typePari)) nonRenseignes.add(typePari);
        continue;
      }
      auMoinsUneInfoExploitable = true;
      if (enVente && !ouverts.contains(typePari)) ouverts.add(typePari);
    }

    // ④ Aucune information d'ouverture lisible ⇒ INCONNU, jamais « fermé ».
    if (!auMoinsUneInfoExploitable) return (null, null);
    return (ouverts, nonRenseignes);
  }

  static Future<List<ZtReunion>> _chargerProgrammeEffectif({
    required String dateStr,
    required bool forceRefresh,
    required int generationResetAuDemarrage,
  }) async {
    try {
      if (kDebugMode) debugPrint('PMU API: chargement programme $dateStr...');

      // ── Étape 1 : récupérer la liste des réunions ─────────────────
      final progUrl = kIsWeb
          ? '$_proxyBase/programme/$dateStr'
          : '$_pmuBase/programme/$dateStr?$_pmuSpec';

      final http.Response progResp;
      try {
        // ★ A30 — mutualisation du TRANSPORT avec l'autre source de programme
        //   (`PmuApiService.fetchProgramme`). Deux demandes simultanées sur la
        //   MÊME URL partagent la requête ; le parsing et le modèle
        //   `ZtReunion` restent les nôtres, inchangés.
        progResp = await ProgrammeBrutPmu.get(
          progUrl,
          headers: _headers,
          timeout: const Duration(seconds: 20),
        );
      } on Exception catch (e) {
        // Aucune réponse obtenue : réseau coupé, DNS, délai dépassé.
        _issueCourante = IssueChargement.reseauIndisponible;
        if (kDebugMode) {
          debugPrint('PMU API réseau indisponible pour $dateStr : $e');
        }
        return [];
      }

      if (progResp.statusCode != 200) {
        _issueCourante = IssueChargement.erreurServeur;
        if (kDebugMode) {
          debugPrint('PMU API erreur programme: HTTP ${progResp.statusCode}');
        }
        return []; // ★ v91 : pas de données fictives — erreur réelle
      }

      // ★ §5.1 — INSTANT AUTHENTIQUE D'ACQUISITION, ET NON INSTANT DE PARSING.
      //
      //  ⚠️ LE DÉFAUT CORRIGÉ ICI : le code utilisait
      //     `DateTime.now()` au moment du PARSING comme instant d'observation.
      //     Or le parsing peut survenir TRÈS LONGTEMPS après l'acquisition
      //     (mutualisation, reprise après un `await` long, rejeu). Substituer
      //     l'heure du parsing à l'heure d'acquisition pouvait donc déclarer
      //     « postérieur au départ » un programme acquis AVANT le départ — et
      //     perdre une observation légitime.
      //
      //  L'INSTANT RETENU EST CELUI DE LA RÉPONSE HTTP : `progResp` vient
      //  d'être reçue, et c'est le seul instant où l'on sait de façon certaine
      //  que les données étaient disponibles. Il est CAPTURÉ ICI, une seule
      //  fois, et propagé jusqu'au parsing.
      final int instantAcquisition = DateTime.now().millisecondsSinceEpoch;

      final Map<String, dynamic> progData;
      try {
        progData = jsonDecode(progResp.body) as Map<String, dynamic>;
      } catch (e) {
        // La source est joignable mais son contenu est inexploitable.
        _issueCourante = IssueChargement.reponseInvalide;
        if (kDebugMode) {
          debugPrint('PMU API réponse illisible pour $dateStr : $e');
        }
        return [];
      }

      final programme = progData['programme'];
      if (programme is! Map) {
        // StructurE absente : même famille qu'un JSON illisible.
        _issueCourante = IssueChargement.reponseInvalide;
        if (kDebugMode) {
          debugPrint('PMU API structure programme absente pour $dateStr');
        }
        return [];
      }

      final reunionsJson =
          (programme['reunions'] as List<dynamic>? ?? []);

      if (reunionsJson.isEmpty) {
        // ★ Cas LÉGITIME : journée sans course. Ce n'est pas une erreur.
        _issueCourante = IssueChargement.aucuneCourse;
        if (kDebugMode) {
          debugPrint('PMU API: aucune réunion trouvée pour $dateStr');
        }
        return []; // ★ v91 : API PMU vide = pas de courses aujourd'hui
      }

      // ── Étape 2 : convertir en ZtReunion et charger les partants ──
      final List<ZtReunion> reunions = [];

      // ★ L1 — Captures d'arrivées officielles complètes, accumulées pendant
      // les boucles puis écrites en UNE SEULE fois (voir l'appel groupé après
      // les boucles). Aucune écriture n'a lieu ici.
      final List<EntreeArrivee> arriveesACapturer = <EntreeArrivee>[];

      // ★ CHANTIER 56 / É1-B — CHEMIN B : identités dont l'arrivée est ADMISE.
      //   Accumulées au même endroit que les entrées L0, donc sous le même
      //   contrôle d'admission. Transmises telles quelles au raccordement.
      final List<IdentiteCoursePmu> coursesAdmises = <IdentiteCoursePmu>[];

      for (final rJson in reunionsJson) {
        final r = rJson as Map<String, dynamic>;
        final hippo = r['hippodrome'] as Map<String, dynamic>? ?? {};
        final hippodromeLong =
            (hippo['libelleLong'] as String? ?? '').toUpperCase();

        // Filtrer les réunions étrangères
        if (!_estHippodromeFrancais(hippodromeLong)) continue;

        final lieu = hippo['libelleCourt'] as String? ??
            hippo['libelle'] as String? ??
            'Inconnu';
        final numOfficiel = r['numOfficiel'] as int? ?? 0;
        final coursesJson = (r['courses'] as List<dynamic>? ?? []);

        // ★ ENRICHISSEMENT — hippodrome RÉEL de la réunion, exposé au
        //   chargement des partants pour alimenter le critère `hippodrome`.
        //   Source : `hippodrome.libelleCourt` du JSON `/programme/{date}`,
        //   c'est-à-dire exactement le même libellé que celui publié dans
        //   `coursesCourues[].hippodrome` des historiques détaillés (mesuré :
        //   « PORNICHET » dans les deux sources pour la même réunion).

        // Déduire la discipline principale
        String discipline = 'Plat';
        if (coursesJson.isNotEmpty) {
          final disc0 = (coursesJson.first
                  as Map<String, dynamic>)['discipline'] as String? ??
              '';
          discipline = _pmuDisciplineToZt(disc0);
        }

        // ── Étape 3 : charger les partants pour chaque course ────────
        final List<ZtCourse> courses = [];
        for (final cJson in coursesJson) {
          final c = cJson as Map<String, dynamic>;
          final numOrdre = c['numOrdre'] as int? ?? 0;
          final nomCourse =
              c['libelle'] as String? ?? c['libelleCourt'] as String? ?? '';
          final distanceM = c['distance'] as int? ?? 0;
          final montant = c['montantPrix'] as int? ?? 0;
          // ★ ARB-57 — EFFECTIF RÉGLEMENTAIRE lu au programme.
          //   `nombreDeclaresPartants` est publié par le PMU et compte les
          //   chevaux DÉCLARÉS, non-partants inclus : c'est LUI qui fixe le
          //   nombre de places payées au Simple Placé. Mesuré : concordance
          //   99,30 % avec `nParticipants` du manifest sur 2 579 courses.
          //   `null` ⇒ aucun verdict placé ne sera rendu (abstention).
            final declaresPartants = c['nombreDeclaresPartants'] as int?;
            final disc = _pmuDisciplineToZt(c['discipline'] as String? ?? '');
            // ★ v9.98 : categorieSpeciale n'existe PAS dans l'API PMU réelle.
            // La détection Quinté/Quarté se fait via la liste paris[].typePari.
            //
            // ★ ARB-57.3 — L'OFFRE RÉELLE EST CONSERVÉE TELLE QUELLE.
            //   Avant : cette liste était lue, puis immédiatement RÉDUITE à
            //   deux booléens (`isQuinte`, `isQuarte`) et JETÉE. Les 11 autres
            //   paris réellement ouverts (Couplé, Trio, Tiercé, 2sur4…) étaient
            //   donc indiscernables d'un pari inexistant : une recommandation
            //   pouvait proposer un pari que le PMU n'ouvrait pas, ou taire un
            //   pari qu'il ouvrait. La liste est désormais transmise INTÉGRALE
            //   et NON INTERPRÉTÉE (`offreParisPmu`).
            //
            //   ⚠️ Aucun tri, aucune déduplication, aucun filtre : la source est
            //      recopiée à l'identique. Une liste ABSENTE du JSON rend `null`
            //      (offre INCONNUE) et non une liste vide — les deux états sont
            //      distincts et le restent.
            final List<String>? offreParisPmu = (c['paris'] is List)
                ? <String>[
                    for (final p in c['paris'] as List)
                      if (p is Map<String, dynamic> &&
                          (p['typePari'] as String? ?? '').isNotEmpty)
                        (p['typePari'] as String).trim(),
                  ]
                : null;
            // ★ ARB-57.3 — `enVente` EST-IL EXPLOITÉ ? MESURE, PUIS DÉCISION.
            //
            //  MESURÉ sur les programmes du corpus : sur 2 228 entrées
            //  `paris[]`, `enVente` vaut `false` 2 228 fois et `true` 0 fois.
            //  C'est cohérent — une course déjà courue n'est plus en vente.
            //
            //  ⚠️ CONSÉQUENCE, ET JE LA DÉCLARE AU LIEU DE LA MASQUER : en
            //     faire un critère d'ÉLIGIBILITÉ écarterait TOUTES les
            //     recommandations du corpus (2 228 / 2 228 fermées). Je ne
            //     l'utilise donc PAS comme filtre.
            //
            //  ⚠️ ET IL N'EST PAS CAPTURÉ NON PLUS. Le stocker sans l'exploiter
            //     produirait un champ mort qui donnerait l'illusion d'une
            //     donnée prise en compte. L'analyse le signalait déjà
            //     (`enVenteParPari` jamais utilisé) : je le retire plutôt que
            //     de le laisser dormir. Il sera introduit le jour où une course
            //     FUTURE sera réellement disponible pour le mesurer — et pas
            //     avant, sur la foi d'un champ constant.
            //
            //  ★ MISE À JOUR ARB-57.3/§5 — LE RÉCEPTACLE EST DÉSORMAIS ALIMENTÉ.
            //    La question « le type est-il dans l'offre ? » et la question
            //    « sa vente est-elle ouverte ? » sont DISTINCTES : `offreParisPmu`
            //    (ci-dessus) porte la première ; `parisEnVente` +
            //    `observationAvantDepart` portent la seconde, et sont alimentés
            //    PLUS BAS, après lecture de `heureDepart` — seule source
            //    d'admissibilité temporelle.
            //    Sur le corpus historique, `heureDepart` est toujours antérieur à
            //    la lecture : rien n'est donc capturé, `pariEnVente` rend `null`,
            //    le verdict est `ouvertureNonConfirmee` et la recommandation est
            //    CONSERVÉE. Aucun passé n'est réécrit.
            //  ★ ARB-57.3/§5 — CAPTURE RÉELLE DE `enVente`, AVEC SON ADMISSIBILITÉ.
            //
            //  ⚠️ LA RÈGLE, ET ELLE NE SE NÉGOCIE PAS : on ne recopie `enVente`
            //     QUE si l'observation a été faite AVANT le départ. Une valeur
            //     lue après le départ ne dit RIEN de ce qui était jouable ; la
            //     recopier reviendrait à réécrire le passé avec le futur, ce que
            //     la consigne interdit explicitement.
            //
            //  COMMENT L'ADMISSIBILITÉ EST ÉTABLIE ICI, SANS HORLOGE INVENTÉE :
            //     `heureDepart` est le TIMESTAMP PUBLIÉ PAR LE PMU pour cette
            //     course (l. 702). On le compare à l'instant où le PROGRAMME a
            //     été reçu, `instantProgramme`. Si le départ est STRICTEMENT
            //     POSTÉRIEUR à la réception du programme, alors la valeur
            //     `enVente` contenue dans ce programme a nécessairement été
            //     observée avant le départ — c'est une déduction sur l'ordre des
            //     événements, pas une hypothèse sur l'heure locale de l'appareil.
            //
            //  ⚠️ SI `heureDepart` EST ABSENT (0) OU SI LE DÉPART EST DÉJÀ PASSÉ,
            //     ON NE CAPTURE RIEN : `parisEnVente` reste `null`, et
            //     `eligibilitePariConseille` rend `ouvertureNonConfirmee`. C'est
            //     exactement le cas du corpus historique (2 228/2 228 post-départ)
            //     et cela empêche toute réinterprétation rétroactive.
            //
            //  ⚠️ AUCUNE MODIFICATION DE LA CASCADE, DES SCORES, DES POIDS OU DES
            //     SEUILS. On ajoute UN fait horodaté, rien de plus.
            //
            //     ⚠️ La capture est faite PLUS BAS, après la lecture de
            //        `heureDepart` (l. 735), seule source d'admissibilité.
            final pariTypes = (c['paris'] as List<dynamic>? ?? [])
                .map((p) =>
                    (p as Map<String, dynamic>)['typePari'] as String? ?? '')
                .toList();
          final isQuinte = pariTypes.contains('E_QUINTE_PLUS');
          final isQuarte = pariTypes.contains('E_QUARTE_PLUS') && !isQuinte;

          // ★ v9.93 : Détecter les courses classiques sans Quarté/Quinté
          // (Groupe 1/2/3, Poule d'Essai, etc.) — PMU ne publie que le Tiercé
          // catSpec basé sur pariTypes maintenant (categorieSpeciale absent de l'API)
          final catSpec = pariTypes.join(' ');
          final nomUpper = nomCourse.toUpperCase();
          final isClassiqueSansMultiple = !isQuinte &&
              !isQuarte &&
              (disc == 'Plat' || disc == 'PLAT') &&
              montant >= 80000 &&
              // Pas de categorieSpeciale QUARTE/QUINTE = confirmation pas de paris multiples
              !catSpec.contains('QUARTE') &&
              !catSpec.contains('QUINTE') &&
              // Mots-clés des grandes courses classiques françaises
              (nomUpper.contains('GROUPE') ||
                  nomUpper.contains('GROUP') ||
                  nomUpper.contains('POULE') ||
                  nomUpper.contains("ARC DE") ||
                  nomUpper.contains('JOCKEY CLUB') ||
                  nomUpper.contains('DIANE') ||
                  nomUpper.contains('VERMEILLE') ||
                  nomUpper.contains('CADRAN') ||
                  nomUpper.contains('ROYAL OAK') ||
                  nomUpper.contains('MORNY') ||
                  nomUpper.contains('JEAN-LUC LAG') ||
                  nomUpper.contains('GANAY') ||
                  nomUpper.contains('OPÉRA') ||
                  nomUpper.contains('OPERA') ||
                  nomUpper.contains('CHAMPION') ||
                  nomUpper.contains('DERBY') ||
                  (montant >=
                      200000)); // Dotation très élevée = grande course classique

          // ★ CORRECTION BL3-A23 + BL3-A24 — PISTE ET CATÉGORIE : DE VRAIES
          //   DONNÉES, PLUS DE CONSTANTES.
          //
          //   DÉFAUTS MESURÉS (audit BLOC 3 §5.5 et §5.6) :
          //     • `piste: 'Pelouse'` — littéral constant pour 100 % des courses.
          //       Consommateur : `ZtPartant.scoreTerrain(course.piste)`
          //       (`zt_models.dart:549`), qui compare la clé normalisée de la
          //       course aux clés produites par `_normaliserTerrainPmu`
          //       (`:726`) — cette dernière ne rend JAMAIS `'pelouse'`.
          //       Résultat : `terrainStocke != terrainNorm` toujours vrai, la
          //       boucle s'épuise, `return 50.0`. Critère Terrain (poids 0.05)
          //       neutralisé même quand la donnée existe.
          //     • `categorie: ''` — littéral vide. Consommateur :
          //       `_scoreDisciplineCompatibilite` (`ia_pronostic_engine.dart:381`),
          //       dont les trois branches (`handicap` / `reclam` / `condition`)
          //       étaient inatteignables par construction.
          //
          //   SOURCES RÉELLES, VÉRIFIÉES SUR LES FIXTURES PMU DU DÉPÔT
          //   (`test/fixtures/recherche_pmu/`, 146 courses lues) :
          //     • `typePiste`      : 'HERBE' (84), 'GAZON' (78),
          //                          'POUZZOLANE' (8), absent (146)
          //     • `penetrometre`   : {'intitule': 'Bon' | 'Souple' | 'Collant' |
          //                          'PSF STANDARD', 'valeurMesure': '3,6', …}
          //     • `categorieParticularite` : 'HANDICAP' (40), 'HANDICAP_DIVISE'
          //                          (17), 'A_RECLAMER' (7), 'COURSE_A_CONDITIONS'
          //                          (80), 'GROUPE_I' (4), 'GROUPE_III' (5),
          //                          'INCONNU' (54), …
          //
          //   ⚠️ AUCUNE DONNÉE FICTIVE NE REMPLACE UNE DONNÉE MANQUANTE.
          //      `typePiste` absent (146 courses sur 316 dans les fixtures)
          //      produit la chaîne VIDE, et non « Pelouse » : le consommateur
          //      `scoreTerrain` teste `terrainCourse.isEmpty` avant tout calcul
          //      et rend 50.0 — comportement neutre EXPLICITE, pas une
          //      supposition. De même, `categorieParticularite == 'INCONNU'`
          //      n'est pas converti en une catégorie inventée : il reste vide.
          //
          //   ⚠️ AUCUNE FORMULE, AUCUN COEFFICIENT, AUCUN SEUIL N'EST MODIFIÉ.
          //      `terrain: 0.05`, les quatre modulations de catégorie
          //      (×0,92 / ×0,88 / ×1,06) et `scoreTerrain` sont intacts : seule
          //      la DONNÉE transmise cesse d'être une constante.
          final String pisteReelle = _pisteDepuisJsonPmu(c);
          final String categorieReelle = _categorieDepuisJsonPmu(c);

          // Heure de départ
          // ★ RESTAURÉ À L'ÉTAT VALIDÉ (`92d75af`), à l'identique.
          //
          //    Une version intermédiaire dérivait l'affichage de `heureParisHm`
          //    ET faisait porter l'heure murale parisienne par `heureDt`.
          //    Les deux étaient fautifs :
          //      • `heureDt` est un INSTANT, transmis à `_chargerPartants` puis
          //        à `_recordDepuisHistorique`, qui exige
          //        `dateLocale.isBefore(departCourse)` : une heure murale
          //        marquée UTC y accuse +1 h en hiver et +2 h en été, ce qui
          //        excluait des performances authentiques du calcul du record ;
          //      • `heureStr` subissait une double conversion.
          //
          //    ⚠️ CONSÉQUENCE MESURÉE DU RETOUR À L'ÉTAT VALIDÉ : sur un
          //       appareil réglé hors de Paris, l'heure affichée est celle de
          //       l'appareil. Manque d'apparence d'affichage, sans effet sur
          //       aucune décision métier — à traiter séparément, au seul point
          //       de rendu, après validation.
          final ts = c['heureDepart'] as int? ?? 0;
          final heureDt = ts > 0
              ? DateTime.fromMillisecondsSinceEpoch(ts).toLocal()
              : DateTime.now();
          final heureStr =
              '${heureDt.hour.toString().padLeft(2, '0')}:${heureDt.minute.toString().padLeft(2, '0')}';

          // ★ §5.1/§5.2 — CAPTURE DE `enVente` : HORODATAGE AUTHENTIQUE ET
          //   DISTINCTION STRICTE ENTRE « INCONNU », « PARTIEL » ET « FERMÉ ».
          //
          //  ⚠️ CE QUI A ÉTÉ CORRIGÉ, ET POURQUOI.
          //
          //  DÉFAUT 1 — HORODATAGE. La version précédente prenait
          //  `DateTime.now()` AU MOMENT DU PARSING. Or le parsing peut suivre
          //  l'acquisition de longtemps (mutualisation, reprise après `await`).
          //  On utilise désormais `instantAcquisition`, capturé à la RÉCEPTION
          //  de la réponse HTTP — seul instant où l'on sait que les données
          //  étaient disponibles. Aucun horodatage n'est fabriqué : si la
          //  provenance n'est pas réseau (rejeu, cache sans date), rien n'est
          //  capturé.
          //
          //  DÉFAUT 2 — CONFUSION « VIDE » / « INCONNU ». La version précédente
          //  construisait une liste VIDE quand `paris` était absent ou quand
          //  aucun `enVente == true` n'était trouvé. Cela assimilait :
          //      « le PMU n'ouvre aucun de ces paris »  (fermeture CONNUE)
          //  à   « je n'ai aucune information sur l'ouverture »  (INCONNU).
          //  Une absence de preuve devenait une preuve de fermeture. Corrigé :
          //  une liste n'est produite QUE si l'information d'ouverture est
          //  EXPLOITABLE ; sinon `null` (inconnu) est conservé.
          //
          //  ⚠️ LA DISTINCTION EST AUSSI PRÉSERVÉE PAR PARI : si certains types
          //     portent une information valide et d'autres non, la liste ne
          //     contient QUE les types réellement observés comme ouverts, et
          //     `pariEnVente` rend `false` pour ceux qui sont présents dans
          //     l'offre mais absents de cette liste — c'est-à-dire ceux dont
          //     l'ouverture a été observée et négative. Un type dont le champ
          //     `enVente` est ABSENT n'est pas capturé : il reste inconnu.
          final int instantAcquisitionLocale = instantAcquisition;
          final (List<String>?, List<String>?) observationEnVente =
              observationEnVenteDepuisParisJson(
            instantDepartMs: ts,
            instantAcquisitionMs: instantAcquisitionLocale,
            paris: c['paris'],
          );
          final List<String>? parisEnVente = observationEnVente.$1;
          // ★ §5.2 — les types dont le champ n'était PAS renseigné. Ils sont
          //   conservés à part pour que `pariEnVente` ne les déclare jamais
          //   fermés : une information partielle n'est pas une fermeture.
          final List<String>? parisNonRenseignes = observationEnVente.$2;

          // `observationAvantDepart` vaut `true` SEULEMENT si une capture a eu
          // lieu ; sinon `null` (inconnu). Jamais `false` : `false` signifierait
          // « observé tardivement », ce qui n'est pas la même chose.
          final bool? observationAvantDepart =
              parisEnVente != null ? true : null;

          // ★ L1 — Capture de l'arrivée officielle COMPLÈTE, lue DIRECTEMENT
          // sur le JSON brut de `/programme/{date}`. `ordreArrivee` est un
          // `List<List<int>>` natif : le passer tel quel préserve les ex æquo.
          //
          // `depuisJsonCourse` retourne `null` — et rien n'est alors capturé —
          // si le statut n'est pas `ARRIVEE_DEFINITIVE_COMPLETE`, si
          // `ordreArrivee` est absent/vide/mal typé, ou si une date est
          // illisible. Une course sans arrivée définitive est donc IGNORÉE
          // SANS ERREUR : c'est le cas normal d'une course à venir.
          //
          // Aucune reconstruction depuis `rapports-definitifs` : la source est
          // ici, et nulle part ailleurs.
          final courseKey = 'R${numOfficiel}C$numOrdre' '_$dateStr';
          final entree = ArriveeOfficielleService.depuisJsonCourse(
            c,
            courseKey: courseKey,
          );
          if (entree != null) {
            arriveesACapturer.add(entree);
            // ★ É1-B — l'admission a réussi : l'identité est mémorisée avec
            //   sa preuve. `construire` refuse une date non réelle, donc
            //   aucune identité inventée n'entre ici.
            //
            // ★ É10 renforcée / PC-02 (NA-02) : l'identité officielle d'une
            //   course porte la date de son PROGRAMME — celle de la clé sous
            //   laquelle l'arrivée vient d'être rangée. Avant, elle était
            //   construite avec la date LOCALE du départ (`heureDt`) : pour une
            //   course partant après minuit, l'identité (`…_16112026`) ne
            //   retrouvait plus l'arrivée (`…_15112026`) ; et sans heure connue
            //   (`ts == 0`), `heureDt` valait « maintenant ».
            final idAdmise = IdentiteCoursePmu.depuisCourseKey(courseKey);
            if (idAdmise != null) coursesAdmises.add(idAdmise);
          }

          // Charger les partants via API PMU
          final List<ZtPartant> partants =
              await _chargerPartants(dateStr, numOfficiel, numOrdre, heureDt,
                  discipline: disc,
                  // ★ RM-05b : `ts > 0 ? ts : null` — l'instant RÉEL, jamais
                  //   le substitut `DateTime.now()` de `heureDt`.
                  instantDepartReel: ts > 0
                      ? DateTime.fromMillisecondsSinceEpoch(ts).toUtc()
                      : null,
                  // ★ AUDIT 24/12/2026 — CONSTAT A15 : le contexte est
                  //   transmis EXPLICITEMENT (hippodrome de la réunion en
                  //   cours, distance de CETTE course), plus par un champ
                  //   statique partagé que deux chargements concurrents
                  //   pouvaient s'écraser mutuellement.
                  hippodromeCourse: lieu,
                  distanceCourse: distanceM);

          courses.add(ZtCourse(
            numCourse: numOrdre,
            // ★ CORRECTION BL3-A22 — L'ANCRE EST UNE IDENTITÉ, PAS UN CONCATÉNAT
            //
            //   DÉFAUT MESURÉ : `anchor` valait '$numOfficiel$numOrdre', soit
            //   « 35 » pour la course 5 de la réunion 3. Le seul consommateur
            //   du champ est `IaPronosticEngine._numReunionDepuisAnchor()`
            //   (`ia_pronostic_engine.dart:876`), qui applique
            //   `RegExp(r'^R(\d+)C\d+$')` : « 35 » ne correspond JAMAIS.
            //   Conséquence : le numéro de réunion n'était jamais extrait, la
            //   clé de mouvements de cotes valait '' et le critère R
            //   (`mouvCote`, 6 % du score) restait neutralisé à 50.0 pour
            //   TOUTES les courses, en permanence.
            //
            //   FORMAT PRODUIT : « R{nR}C{nC} » — exactement celui attendu par
            //   le consommateur, et identique à ce que le commentaire de
            //   `ia_pronostic_engine.dart:853` affirmait déjà à tort.
            //
            //   La formule du critère R, son coefficient `mouvCote: 0.06`, les
            //   19 poids et les scores historiques ne sont PAS touchés : seule
            //   la donnée d'identité transmise est corrigée.
            anchor: 'R${numOfficiel}C$numOrdre',
            nom: nomCourse,
            heure: heureStr,
            distance: '${distanceM}m',
            prix: '$montant',
            type: disc,
            piste: pisteReelle,
            categorie: categorieReelle,
            isQuinte: isQuinte,
            isQuarte: isQuarte,
            isClassiqueSansMultiple: isClassiqueSansMultiple, // ★ v9.93
            pronosticZt: const [],
            partants: partants,
            dateStr: dateStr, // date du PROGRAMME (identité, clés)
            // ★ PC-02 (NA-02) : instant réel du départ, quand la source le donne.
            departEpochMs: ts > 0 ? ts : null,
            // ★ CORRECTION BLOC 1 — le drapeau définitif est capturé ICI, sur
            //   l'objet course du JSON, donc là où le PMU le publie. Aucune
            //   requête supplémentaire : `c` EST déjà le JSON de la course.
            arriveeDefinitive: _lireDrapeauDefinitif(c),
            // ★ ARB-57 : effectif réglementaire, lu plus haut sur ce même
            //   objet course. Aucune requête supplémentaire.
            nombreDeclaresPartants: declaresPartants,
            // ★ ARB-57.3 : offre RÉELLE de paris, recopiée sans interprétation.
            //   `null` = inconnue ; vide = connue et nulle.
            offreParisPmu: offreParisPmu,
            parisEnVente: parisEnVente,
            observationAvantDepart: observationAvantDepart,
            parisNonRenseignes: parisNonRenseignes,
          ));

          // ★ PRODUCTEUR DE LA TABLE `courses` (défaut mesuré : zéro écrivain).
          //
          //   Sans cette ligne, AUCUNE course n'est jamais conservée, donc :
          //     • `pronostics.cle_course` ne peut désigner aucune ligne réelle ;
          //     • le rapprochement pronostic ↔ course ↔ résultat officiel est
          //       impossible ;
          //     • les 19 critères ne peuvent pas comparer une course à son
          //       passé par identité de course.
          //
          //   La clé est le mécanisme VALIDÉ `Identifiants.cleCourse`, le même
          //   que celui déjà produit par `DepotPronosticsExternes` : les deux
          //   tables partagent donc réellement le même espace de clés.
          //
            //   ⚠️ NON BLOQUANT : toute erreur SQLite est absorbée. Un dépôt
            //      indisponible ne doit jamais empêcher l'affichage du programme.
          unawaited(_persisterCourse(
            dateStr: dateStr,
            numR: numOfficiel,
            numC: numOrdre,
            hippodrome: lieu,
            libelle: nomCourse,
            discipline: disc,
            distance: distanceM,
            categorie: categorieReelle,
            etatTerrain: pisteReelle,
            nbParticipants: partants.length,
            arrivee: _arriveeDepuisJson(c),            statut: (c['statut'] as String?) ?? 'connue',
          ));
        }

        if (courses.isNotEmpty) {
          reunions.add(ZtReunion(
            code: 'R$numOfficiel',
            lieu: lieu,
            discipline: discipline,
            dateStr: dateStr,
            courses: courses,
          ));
        }
      }

      // ── L1 : UNE SEULE écriture groupée par cycle de chargement ──────────
      // Placée AVANT le retour anticipé « aucune réunion » : la capture ne
      // dépend pas du filtrage des réunions, seulement de ce que l'API a
      // réellement renvoyé.
      await _capturerArriveesOfficielles(
        arriveesACapturer,
        generationResetAuDemarrage: generationResetAuDemarrage,
        dateStr: dateStr,
        // ★ CHANTIER 56 / É1-B — CHEMIN B : les courses dont l'arrivée vient
        //   d'être ADMISE par `depuisJsonCourse`, donc par
        //   `estArriveeDefinitiveComplete`. C'est la PREUVE de caractère
        //   définitif : elle est portée jusqu'au raccordement, jamais supposée.
        coursesAdmises: coursesAdmises,
      );

      if (reunions.isEmpty) {
        // Toutes les réunions ont été filtrées comme étrangères : la source a
        // répondu, mais rien d'exploitable n'en sort. Ce n'est pas une journée
        // sans course — c'est un résultat vide APRÈS filtrage.
        _issueCourante = IssueChargement.aucuneCourse;
        if (kDebugMode) {
          debugPrint('PMU API: 0 réunion française après filtrage');
        }
        return []; // ★ v91 : aucune course française aujourd'hui
      }

      // ── Publication de l'issue : COMPLET ou INCOMPLET ──────────────────
      //  Mesure qui justifie ce test (M6-b) : un programme lu dont TOUTES les
      //  courses ont échoué côté participants produisait 1 réunion, 1 course et
      //  0 partant — et rien ne le signalait. L'appelant voyait une liste non
      //  vide et croyait avoir chargé un programme exploitable.
      //
      //  ⚠️ AUCUNE DONNÉE N'EST FABRIQUÉE ICI : on ne fait que constater le
      //     nombre de partants RÉELLEMENT lus. Un programme sans aucun partant
      //     reste rendu tel quel ; seule sa NATURE change.
      final nbPartantsTotal = reunions
          .expand((r) => r.courses)
          .fold<int>(0, (s, c) => s + c.partants.length);
      _issueCourante = nbPartantsTotal == 0
          ? IssueChargement.incomplet
          : IssueChargement.complet;

      // ── ★ CHANTIER 63 — ÉCRITURE DU CACHE GARDÉE PAR LA GÉNÉRATION ────
      //
      //  DÉFAUT MESURÉ AVANT CORRECTION (test U.1) : ce bloc écrivait sans
      //  jamais consulter `generationResetAuDemarrage`. Un chargement engagé
      //  AVANT un reset et s'achevant APRÈS lui ré-alimentait donc `_cache` et
      //  `_cacheTime` avec l'état qu'il avait lu — mesuré : `requêtes=0` au
      //  chargement suivant, `cote=5.0`, c'est-à-dire la valeur antérieure au
      //  reset, servie comme si le reset n'avait pas eu lieu.
      //
      //  CE QUI CHANGE, ET SON PÉRIMÈTRE EXACT : la vérification a lieu AU
      //  MOMENT EFFECTIF DE LA PUBLICATION, et non au démarrage. Le résultat
      //  est TOUJOURS rendu à l'appelant (qui l'a légitimement demandé), mais
      //  il n'est PLUS publié dans le cache partagé si la génération a changé
      //  pendant le vol. Aucune donnée n'est inventée, aucun résultat n'est
      //  retenu : seule la PUBLICATION est conditionnée.
      //
      //  ⚠️ Ce bloc n'est PAS un calcul : `_appliquerScoresIA` reste appelé
      //     tel quel, avec les mêmes entrées. Aucune formule n'est touchée.
      if (generationResetAuDemarrage != _generationReset) {
        if (kDebugMode) {
          debugPrint('[ZoneTurf] ⏭️ cache NON publié : reset survenu pendant '
              'le chargement ($generationResetAuDemarrage → $_generationReset)');
        }
        return reunions.isEmpty ? <ZtReunion>[] : _appliquerScoresIA(reunions);
      }

      // Appliquer les scores IA
      final withIA = _appliquerScoresIA(reunions);
      _cache[dateStr] = withIA;
      _cacheTime[dateStr] = DateTime.now();

      if (kDebugMode) {
        debugPrint(
            'PMU API: ${withIA.length} réunions françaises chargées pour $dateStr '
            '($nbPartantsTotal partants, ${_issueCourante.name})');
      }
      return withIA;
    } catch (e) {
      // Exception non prévue par les cas ci-dessus : on ne la classe pas en
      // « aucune course » — ce serait présenter une panne comme une journée
      // vide, exactement le défaut que cet enum corrige.
      _issueCourante = IssueChargement.reponseInvalide;
      if (kDebugMode) debugPrint('PMU API erreur: $e');
      return []; // ★ v91 : erreur réseau — pas de données fictives
    }
  }

  // ──────────────────────────────────────────────────────────────────
  // ★ L1 — CAPTURE DES ARRIVÉES OFFICIELLES COMPLÈTES
  //
  // But : alimenter le stockage L0 déjà validé (`ArriveeOfficielleService`)
  // avec les arrivées définitives complètes que l'API PMU renvoie DÉJÀ dans
  // le JSON de `/programme/{date}`. Aucune requête supplémentaire, aucune
  // reconstruction depuis `rapports-definitifs`.
  //
  // GARANTIES :
  //   • UNE SEULE écriture groupée par cycle de chargement (cet appel unique,
  //     hors des boucles). Un cycle = N arrivées → 1 écriture par mois.
  //   • Entrées vides → aucun appel de stockage du tout.
  //   • Les erreurs sont ABSORBÉES : ce `try/catch` ne relance rien et ne
  //     touche ni `reunions`, ni `_cache`, ni le code de retour. Une panne du
  //     stockage L0 ne peut donc pas bloquer le chargement du programme.
  //   • Chargement obsolète : si un reset est survenu entre l'entrée dans
  //     `chargerProgramme()` et cet appel, rien n'est écrit. Respecte les
  //     protections contre les chargements obsolètes sans en modifier aucune.
  //   • AUCUN effet sur l'IA : pas d'apprentissage, pas de poids, pas de
  //     seuil, pas d'ELO, pas de statistique. Ce service ne fait que stocker.
  // ──────────────────────────────────────────────────────────────────
  static Future<void> _capturerArriveesOfficielles(
    List<EntreeArrivee> entrees, {
    required int generationResetAuDemarrage,
    required String dateStr,
    List<IdentiteCoursePmu> coursesAdmises = const <IdentiteCoursePmu>[],
  }) async {
    // ⚠️ CHANTIER 56 / É1-B — PLUS DE RETOUR ANTICIPÉ ICI (§9 de la consigne).
    //
    //   Avant : `if (entrees.isEmpty) return;` — ce qui rendait le
    //   rapprochement historique INATTEIGNABLE les jours sans nouvelle arrivée,
    //   c'est-à-dire précisément quand il est utile. On ne force pas une
    //   capture artificielle pour le déclencher : on le déclenche pour lui-même.
    //
    //   ⚠️ AUCUN ACCÈS AU STOCKAGE L0 N'EST AJOUTÉ quand `entrees` est vide :
    //      `enregistrerGroupe` n'est simplement pas appelé.

    try {
      // Chargement obsolète : un reset a eu lieu pendant l'appel réseau.
      // Ce qui a été lu décrit un état aboli — on n'écrit rien.
      if (generationResetAuDemarrage != _generationReset) {
        if (kDebugMode) {
          debugPrint('[ZoneTurf] ⏭️ capture L0 abandonnée : reset survenu '
              'pendant le chargement ($generationResetAuDemarrage → '
              '$_generationReset)');
        }
        return;
      }

      // ★ L1 — CHARGEMENT AVANT ÉCRITURE (obligatoire).
      // `enregistrerGroupe` fusionne avec l'état EN MÉMOIRE (`_shards[mois]`).
      // Écrire sans avoir chargé écraserait les shards déjà présents sur le
      // disque par un ensemble vide. `charger()` est idempotent et absorbé :
      // il ne lève pas et ne modifie ni `reunions`, ni `_cache`.
      //
      // NOTE : cet appel est aussi le POINT D'INITIALISATION UNIQUE de L0 côté
      // production. Il déclenche, au premier chargement du processus, le rejeu
      // idempotent de la file d'attente durable (voir `_chargerInterne`).
      await ArriveeOfficielleService.instance.charger();

      // ⚠️ É1-B : écriture L0 SEULEMENT s'il y a quelque chose à écrire.
      //    L'accès au stockage reste donc strictement celui d'avant.
      final ResultatEcriture? r = entrees.isEmpty
          ? null
          : await ArriveeOfficielleService.instance.enregistrerGroupe(
              entrees,
            );

      // ══════════════════════════════════════════════════════════════════
      //  ★ CHANTIER 56 / É1-B — CHEMIN B : RACCORDEMENT DES PRONOSTICS
      //
      //  Ce bloc s'exécute APRÈS que la capture L0 a réussi, et UNIQUEMENT
      //  pour les courses dont l'arrivée a franchi `estArriveeDefinitiveComplete`
      //  (`coursesAdmises`). Il ne lit AUCUNE donnée nouvelle, ne fait AUCUNE
      //  requête réseau, et n'écrit RIEN dans L0.
      //
      //  ⚠️ ISOLATION STRICTE — trois protections distinctes :
      //     • il est dans son PROPRE `try/catch`, donc une erreur SQLite ne
      //       peut ni annuler la capture L0 déjà écrite, ni remonter au
      //       chargement du programme ;
      //     • il ne modifie NI `resultat`, NI les tickets, NI la mémoire IA,
      //       NI les notifications : aucun de ces objets n'est atteint ici ;
      //     • la garde de génération est REVÉRIFIÉE juste avant la boucle,
      //       parce que `enregistrerGroupe` est asynchrone : un reset peut
      //       être survenu PENDANT l'écriture L0 (§7 de la consigne).
      // ══════════════════════════════════════════════════════════════════
      await _raccorderPronosticsDesCoursesAdmises(
        coursesAdmises: coursesAdmises,
        entrees: entrees,
        generationResetAuDemarrage: generationResetAuDemarrage,
      );

      // ★ CHEMIN C (§9) — RAPPROCHEMENT HISTORIQUE, INDÉPENDANT DE LA CAPTURE.
      //   Il s'exécute même quand `entrees` est vide : c'est justement le cas
      //   « aucune nouvelle arrivée ». Il ne fait AUCUN réseau (la signature
      //   de `raccordementHistoriqueSurPreuves` n'a pas de paramètre pour
      //   cela) et il travaille sur la SEULE preuve conservée : le dépôt
      //   officiel, qui porte le drapeau définitif.
      await _rapprocherHistoriqueE1B(generationResetAuDemarrage);

      if (kDebugMode && r != null) {
        debugPrint('[ZoneTurf] 📥 capture L0 ($dateStr) : '
            '${entrees.length} arrivée(s) définitive(s) complète(s) — '
            'écrites=${r.nbEcrites}, enAttente=${r.nbEnAttente}, '
            'mois=${r.moisEcrits.join(",")}'
            '${r.moisEchoues.isEmpty ? "" : ", ÉCHECS=${r.moisEchoues.join(",")}"}'
            '${r.succes ? "" : " (échec partiel ou total, absorbé)"}');
      }
    } catch (e) {
      // Isolation stricte : une erreur L0 ne remonte JAMAIS au chargement du
      // programme. Le programme reste chargé, la capture est simplement perdue.
      if (kDebugMode) {
        debugPrint('[ZoneTurf] ⚠️ capture L0 échouée (absorbée, programme '
            'non affecté) : $e');
      }
    }
  }

  /// ★ CHANTIER 56 / É1-B — CHEMIN B (suite) : raccordement des pronostics.
  ///
  /// ⚠️ NE LÈVE JAMAIS. Toute erreur est ABSORBÉE et COMPTÉE : elle ne peut
  ///    donc ni faire échouer le chargement du programme, ni annuler la
  ///    capture L0 déjà écrite, ni toucher la chaîne financière, ni émettre
  ///    une notification, ni déclencher un apprentissage.
  ///
  /// ★ AUCUN RÉSEAU : les groupes sont lus dans `entrees`, DÉJÀ en main.
  ///   `raccorderPronosticsDepuisGroupesL0` ne lit que SQLite.
  ///
  /// ★ PREUVE PORTÉE, JAMAIS SUPPOSÉE : seules les courses présentes dans
  ///   `coursesAdmises` sont raccordées, et elles le sont avec
  ///   [PreuveDefinitifL0.admisDansCeProcessus]. Une entrée L0 présente mais
  ///   non admise dans cette exécution n'est jamais traitée ici.
  ///
  /// ★ REPRISE : un échec laisse la ligne SANS `resultat_officiel`. Elle reste
  ///   donc dans la population des pronostics à raccorder, et le prochain
  ///   chargement du programme (ou le rapprochement historique) la reprend.
  ///   Rien n'est marqué « terminé » à tort.
  static Future<void> _raccorderPronosticsDesCoursesAdmises({
    required List<IdentiteCoursePmu> coursesAdmises,
    required List<EntreeArrivee> entrees,
    required int generationResetAuDemarrage,
  }) async {
    if (coursesAdmises.isEmpty) return;

    // Groupes DÉJÀ en main, indexés par identité — aucune relecture du stockage.
    final Map<String, List<List<int>>> groupesParCle =
        <String, List<List<int>>>{};
    for (final e in entrees) {
      groupesParCle[e.courseKey] = e.rangs;
    }

    for (final identite in coursesAdmises) {
      // ★ §7 — REVÉRIFICATION APRÈS `await` : un reset peut être survenu
      //   pendant `enregistrerGroupe`. La garde textuellement antérieure ne
      //   suffit pas ; c'est ici, juste avant l'écriture SQLite, qu'elle doit
      //   être vraie. Une opération devenue obsolète n'écrit RIEN.
      if (generationResetAuDemarrage != _generationReset) {
        if (kDebugMode) {
          debugPrint('[ZoneTurf] ⏭️ raccordement É1-B abandonné : reset '
              'survenu pendant la capture ($generationResetAuDemarrage → '
              '$_generationReset)');
        }
        return;
      }

      final groupes = groupesParCle[identite.courseKey];
      if (groupes == null || groupes.isEmpty) continue;

      try {
        await raccorderPronosticsDepuisGroupesL0(
          identite: identite,
          groupes: groupes,
          preuveDefinitif: PreuveDefinitifL0.admisDansCeProcessus,
        );
      } catch (e) {
        // Compté, jamais tu : la ligne reste non rattachée, donc reprenable.
        _raccordementsEchoues++;
        if (kDebugMode) {
          debugPrint('[ZoneTurf] ⚠️ raccordement É1-B '
              '${identite.courseKey} échoué (absorbé, programme non affecté, '
              'capture L0 conservée) : $e');
        }
      }
    }
  }

  // ═══════════════════════════════════════════════════════════════════════
  //  ★ CHANTIER 56 / É1-B — CHEMIN C : ÉTAT DURABLE DU RAPPROCHEMENT
  //  ═══════════════════════════════════════════════════════════════════════
  //
  //  §8 de la consigne exige QUATRE états distincts, et pas un simple booléen
  //  qui bloquerait définitivement le processus après un échec :
  //
  //    • nonCommence  — rien n'a encore été tenté (ou l'état est illisible) ;
  //    • enCours      — une exécution est en vol (une seule à la fois) ;
  //    • termine      — la fenêtre a été traitée avec succès ;
  //    • interrompu   — tentative échouée ou abandonnée : REPRENABLE.
  //
  //  « termine » n'est écrit qu'APRÈS une exécution réussie. Un échec écrit
  //  « interrompu », ce qui autorise explicitement une nouvelle tentative.
  //
  //  ⚠️ PERSISTANCE : on utilise `ecrireMeta`/`lireMeta`, déjà présentes dans
  //     l'interface du dépôt (`depot.dart:596-597`). AUCUNE nouvelle table,
  //     AUCUNE migration — c'est la contrainte du §7.
  //
  //  ⚠️ APRÈS UN RESET (§7) : l'état est lu AVANT l'opération et revérifié
  //     APRÈS chaque `await`. Si un reset survient, on écrit « interrompu »,
  //     jamais « termine ».
  static const String _cleMetaRapprochementE1B = 'e1b_rapprochement_etat';

  /// Horodatage du dernier passage RÉUSSI, stocké SÉPARÉMENT de l'état.
  /// Une clé distincte évite de changer la forme des valeurs déjà écrites.
  static const String _cleMetaRapprochementE1BLe = 'e1b_rapprochement_le';

  /// ★ CURSEUR DURABLE DE COUVERTURE HISTORIQUE (§1).
  ///
  ///   Valeur : nombre de JOURS de recul du lot à examiner, par rapport à
  ///   aujourd'hui. `0` = lot le plus récent. Il avance d'un lot à chaque
  ///   passage RÉUSSI, ce qui permet d'atteindre progressivement des
  ///   pronostics de 120, 180, 365 jours — sans jamais balayer toute la base
  ///   en une fois, et sans jamais s'arrêter aux 90 derniers jours.
  ///
  ///   ⚠️ Il ne s'agit PAS d'une durée de conservation : les 90 jours de la
  ///      mémoire IA restent seuls régisseurs de la purge, inchangés.
  static const String _cleMetaCurseurE1B = 'e1b_rapprochement_curseur';

  /// Nombre de jours couverts par UN lot de rapprochement historique.
  /// ★ C'est le COÛT d'un passage, JAMAIS la portée de la recherche.
  static int get tailleLotRapprochementE1B => kMaxPronosticsAgeJours;

  /// Délai au bout duquel un état « termine » ne court-circuite plus rien.
  ///
  /// ★ POURQUOI UNE DURÉE, ET NON UN BOOLÉEN DÉFINITIF.
  ///   §8 interdit tout blocage permanent. Un rapprochement réussi ne doit pas
  ///   empêcher la découverte de preuves PLUS ANCIENNES (§10 : les pronostics
  ///   de plus de 90 jours restent couverts) ni d'une preuve arrivée après lui.
  ///   Une heure est très au-dessus du rythme de rafraîchissement du programme
  ///   (une passe de rapprochement coûte des lectures SQLite, pas de réseau),
  ///   et très en dessous de la fenêtre de conservation de 90 jours.
  static const Duration _delaiRepriseRapprochementE1B = Duration(hours: 1);

  /// Lecture seule de la fenêtre ci-dessus, pour l'audit et les tests.
  ///
  /// Aucune règle métier ne la consulte : c'est un paramètre d'ORCHESTRATION
  /// du seul chemin C, pas une durée de conservation. La conservation des
  /// pronostics reste régie par les 90 jours de la mémoire IA, inchangés.
  static Duration get delaiRepriseRapprochementE1B =>
      _delaiRepriseRapprochementE1B;

  static const String _valNonCommence = 'nonCommence';
  static const String _valEnCours = 'enCours';
  static const String _valTermine = 'termine';
  static const String _valInterrompu = 'interrompu';

  /// Garde NON RÉENTRANTE en mémoire : une seule exécution simultanée dans ce
  /// processus. Elle ne survit pas au redémarrage — c'est justement pourquoi
  /// l'état DURABLE ci-dessous existe.
  static bool _rapprochementE1BEnVol = false;

  // ────────────────────────────────────────────────────────────────────────
  //  INJECTION DES DÉPENDANCES D'ORCHESTRATION (chantier 56 / É1-B, §8 et §9)
  //
  //  ⚠️ CE QUE CES DEUX POINTS D'INJECTION SONT, ET CE QU'ILS NE SONT PAS.
  //
  //    Ils ne remplacent PAS `_rapprocherHistoriqueE1B` : la méthode réelle
  //    s'exécute intégralement, avec son contrôle d'état, sa fenêtre d'une
  //    heure, son curseur, ses lectures SQLite, ses décisions de raccordement,
  //    sa persistance de progression, sa gestion d'erreurs et ses protections
  //    contre les resets. Seules DEUX dépendances externes deviennent
  //    contrôlables :
  //      • le DÉPÔT à interroger (en production : `PontElo`, inchangé) ;
  //      • l'HORLOGE de l'orchestration (en production : `DateTime.now`,
  //        inchangée).
  //
  //    Aucune branche métier alternative n'existe : le même code s'exécute.
  //    Si aucune dépendance n'est fournie, le comportement est EXACTEMENT
  //    celui d'avant l'ajout de ces deux champs.
  //
  //  ⚠️ POURQUOI UN CHAMP STATIQUE ICI, ET NON UN PARAMÈTRE DE CONSTRUCTEUR :
  //    `ZoneTurfService` est une classe à méthodes STATIQUES, sans instance ni
  //    constructeur. Il n'existe donc aucun point d'injection par constructeur
  //    à étendre. Le champ statique est le seul point d'injection minimal
  //    possible sans refactorisation architecturale, que la consigne interdit.
  // ────────────────────────────────────────────────────────────────────────

  /// Dépôt fourni par un test, `null` en production (⇒ `PontElo`).
  static Future<DepotConnaissances?> Function()? _depotRapprochementE1B;

  /// Horloge fournie par un test, `null` en production (⇒ `DateTime.now`).
  ///
  /// ⚠️ PORTÉE STRICTEMENT BORNÉE : elle n'est lue QUE par
  ///    `_rapprocherHistoriqueE1B`. Elle ne touche ni les horaires de course,
  ///    ni le T−10, ni les dates PMU, ni aucun mécanisme temporel de l'IA.
  static DateTime Function()? _horlogeRapprochementE1B;

  /// Configure (ou retire) les dépendances d'orchestration du chemin C.
  ///
  /// Appelée avec des arguments `null` (ou sans argument), cette méthode
  /// rétablit le comportement de production.
  @visibleForTesting
  static void configurerDependancesRapprochementE1B({
    Future<DepotConnaissances?> Function()? fournisseurDepot,
    DateTime Function()? horloge,
  }) {
    _depotRapprochementE1B = fournisseurDepot;
    _horlogeRapprochementE1B = horloge;
  }

  /// Horloge effective de l'orchestration : injectée en test, réelle sinon.
  static DateTime _maintenantRapprochementE1B() =>
      (_horlogeRapprochementE1B ?? DateTime.now)();

  /// Exécute le VRAI rapprochement historique du chemin C, tel qu'il tourne en
  /// production, pour l'audit et les tests.
  ///
  /// ⚠️ C'est un POINT D'ENTRÉE, pas un double : la méthode déléguée est celle
  ///    du programme. La génération de reset courante est photographiée comme
  ///    le fait `chargerProgramme`.
  @visibleForTesting
  static Future<void> executerRapprochementHistoriqueE1BPourTest() =>
      _rapprocherHistoriqueE1B(_generationReset);

  /// Clé méta du curseur, exposée en LECTURE SEULE pour les tests.
  ///
  /// Aucune règle métier ne s'en sert : c'est le nom d'une clé, pas un
  /// paramètre de décision.
  @visibleForTesting
  static String get cleMetaCurseurE1BPourTest => _cleMetaCurseurE1B;

  /// Clé méta de l'état durable, exposée en LECTURE SEULE pour les tests.
  @visibleForTesting
  static String get cleMetaEtatRapprochementE1BPourTest =>
      _cleMetaRapprochementE1B;

  /// Clé méta de l'horodatage du dernier succès, exposée en LECTURE SEULE.
  @visibleForTesting
  static String get cleMetaHorodatageRapprochementE1BPourTest =>
      _cleMetaRapprochementE1BLe;

  /// État durable courant du rapprochement, pour l'audit et les tests.
  static String? etatRapprochementE1B;

  /// Nombre de courses examinées lors du dernier rapprochement réussi.
  static int dernierRapprochementExaminees = 0;

  /// Nombre de pronostics rattachés lors du dernier rapprochement réussi.
  static int dernierRapprochementMarquees = 0;

  /// Rapprochement historique du chemin C, borné et reprenable.
  ///
  /// ⚠️ NE LÈVE JAMAIS. Toute erreur est absorbée, l'état durable passe à
  ///    « interrompu », et AUCUNE capture L0 n'est annulée.
  static Future<void> _rapprocherHistoriqueE1B(
    int generationResetAuDemarrage,
  ) async {
    // ① UNE SEULE EXÉCUTION SIMULTANÉE.
    if (_rapprochementE1BEnVol) return;

    // ★ DÉPÔT : celui fourni par un test s'il existe, `PontElo` sinon.
    //   En production, `_depotRapprochementE1B` est `null` : le comportement
    //   est identique à celui d'avant l'ajout de ce point d'injection.
    final DepotConnaissances? depot = _depotRapprochementE1B != null
        ? await _depotRapprochementE1B!()
        : PontElo.instance.depotPourSauvegarde;
    if (depot == null) return; // dépôt non ouvert : rien à faire, rien à écrire

    _rapprochementE1BEnVol = true;
    String etatEcrit = _valInterrompu;
    try {
      // ② LIRE L'ÉTAT DURABLE. Sur une relance du processus, « enCours »
      //    signifie qu'une exécution a été INTERROMPUE : c'est reprenable.
      final lit = await depot.lireMeta(_cleMetaRapprochementE1B);
      // Aucun état durable lisible ⇒ « nonCommence » : rien n'a encore été
      // tenté dans une exécution précédente. Ce n'est PAS « termine ».
      etatRapprochementE1B = lit ?? _valNonCommence;

      // ② bis — LE COURT-CIRCUIT « termine » EST BORNÉ DANS LE TEMPS (§8).
      //
      //   Un état « termine » durable et sans échéance serait un BLOCAGE
      //   PERMANENT : les pronostics de plus de 90 jours, que §10 exige de
      //   couvrir, ne seraient jamais examinés, et une preuve arrivée APRÈS le
      //   passage ne serait jamais consommée. C'est exactement ce que §8
      //   interdit (« aucun blocage définitif »).
      //
      //   ⚠️ L'horodatage est écrit À CÔTÉ de l'état, dans une seconde clé méta
      //      (aucune nouvelle table, aucune migration) : ajouter un suffixe à la
      //      valeur aurait changé la valeur des clés déjà écrites par une
      //      version antérieure.
      final horodatageTermine = await depot.lireMeta(_cleMetaRapprochementE1BLe);
      if (lit == _valTermine && horodatageTermine != null) {
        final quand = DateTime.tryParse(horodatageTermine);
        if (quand != null) {
          final age = _maintenantRapprochementE1B().difference(quand);
          if (age < _delaiRepriseRapprochementE1B) {
            // Passage récent et réussi : on ne refait pas le travail maintenant.
            // Ce n'est PAS définitif — c'est borné par `_delaiReprise...`.
            return;
          }
        }
      }

      // ③ MARQUER « enCours » AVANT le travail, pour qu'une interruption
      //    laisse une trace lisible plutôt qu'un silence.
      await depot.ecrireMeta(_cleMetaRapprochementE1B, _valEnCours);
      etatRapprochementE1B = _valEnCours;

      // ④ FENÊTRE GLISSANTE PAR LOTS (§1 de la consigne de clôture).
      //
      //   ⚠️ DÉFAUT MESURÉ ET CORRIGÉ ICI. La version précédente examinait
      //   TOUJOURS l'intervalle [aujourd'hui-90j, aujourd'hui]. Un pronostic de
      //   200 jours était donc STRUCTURELLEMENT inatteignable par le chemin C :
      //   les 90 jours servaient de LIMITE DE RECHERCHE, ce que la consigne
      //   interdit. Ils ne sont qu'une durée de CONSERVATION.
      //
      //   CORRECTION : le lot examiné est choisi par un CURSEUR DURABLE qui
      //   recule d'un lot à chaque passage RÉUSSI, jusqu'à la plus ancienne
      //   ligne réellement présente en base, puis repart du présent. La
      //   couverture est donc PROGRESSIVE et COMPLÈTE, sans balayage intégral.
      //
      //   ⚠️ La taille du lot (90 jours) reste bornée : c'est le COÛT d'un
      //      passage, jamais la portée de la recherche.
      final aujourdhui = _maintenantRapprochementE1B();
      final jourCourant =
          DateTime(aujourdhui.year, aujourdhui.month, aujourdhui.day);

      // Recul du curseur : une seule lecture méta, déjà existante.
      //
      // ⚠️ Un curseur illisible ou négatif repart de `0`, c'est-à-dire du lot
      //    le plus récent. Ce n'est pas un blocage : au pire, la couverture
      //    recommence par le présent, ce qui est TOUJOURS correct.
      final curseurTexte = await depot.lireMeta(_cleMetaCurseurE1B);
      var recul = int.tryParse(curseurTexte ?? '') ?? 0;
      if (recul < 0) recul = 0;

      final dateFinLot = jourCourant.subtract(Duration(days: recul));
      final dateDebutLot =
          dateFinLot.subtract(const Duration(days: kMaxPronosticsAgeJours - 1));

      final rapport = await raccordementHistoriqueSurPreuves(
        dateDebut: dateDebutLot,
        dateFin: dateFinLot,
        maxJours: kMaxPronosticsAgeJours,
        fournisseurDepot: () async => depot,
      );

      // ⑤ §7 — RÉVÉRIFICATION APRÈS `await` : un reset survenu pendant le
      //    traitement rend le résultat OBSOLÈTE. On n'écrit alors PAS
      //    « termine » : l'opération est déclarée interrompue.
      if (generationResetAuDemarrage != _generationReset) {
        etatEcrit = _valInterrompu;
        if (kDebugMode) {
          debugPrint('[ZoneTurf] ⏭️ rapprochement É1-B non concluant : reset '
              'survenu pendant le traitement');
        }
      } else if (rapport.statut == StatutRaccordement.erreur ||
          rapport.statut == StatutRaccordement.depotIndisponible) {
        etatEcrit = _valInterrompu;
      } else {
        // ═══════════════════════════════════════════════════════════════════
        //  SUCCÈS D'UN LOT — CE N'EST PAS « TOUT LE RAPPROCHEMENT EST FAIT ».
        //
        //  ⚠️ DISTINCTION VOULUE PAR LA CONSIGNE (§3) : l'état `termine`
        //     qualifie LA RÉUSSITE DE CE LOT, pas l'achèvement de la
        //     couverture historique. Le curseur, lui, continue d'avancer vers
        //     le passé à chaque passage réussi.
        //
        //  ⚠️ L'AVANCEMENT DU CURSEUR EST ÉCRIT ICI, DANS LE `try`, ET NON
        //     DANS LE `finally`. Un avancement décidé sur un résultat que le
        //     `finally` a ensuite surclassé en `interrompu` (échec d'écriture
        //     d'état) aurait fait PERDRE une tranche : le lot suivant sauterait
        //     par-dessus les jours que personne n'a examinés.
        // ═══════════════════════════════════════════════════════════════════
        etatEcrit = _valTermine;
        dernierRapprochementExaminees = rapport.examinees;
        dernierRapprochementMarquees = rapport.marquees;

        await _avancerCurseurRapprochementE1B(
          depot: depot,
          jourCourant: jourCourant,
          reculCourant: recul,
        );
      }
    } catch (e) {
      etatEcrit = _valInterrompu;
      if (kDebugMode) {
        debugPrint('[ZoneTurf] ⚠️ rapprochement É1-B échoué (absorbé, '
            'programme et capture L0 non affectés) : $e');
      }
    } finally {
      _rapprochementE1BEnVol = false;
      try {
        await depot.ecrireMeta(_cleMetaRapprochementE1B, etatEcrit);
        etatRapprochementE1B = etatEcrit;
        // L'horodatage n'est posé QUE sur un succès réel : c'est lui qui borne
        // le court-circuit « termine ». Un échec ne doit pas repousser la
        // reprise d'une heure.
        if (etatEcrit == _valTermine) {
          await depot.ecrireMeta(
            _cleMetaRapprochementE1BLe,
            _maintenantRapprochementE1B().toUtc().toIso8601String(),
          );
        }
      } catch (_) {
        // Un échec d'écriture d'état ne doit rien casser : au pire, la
        // prochaine exécution retentera. Ce n'est pas une erreur métier.
      }
    }
  }

  /// Fait avancer le curseur de couverture historique APRÈS un lot réussi.
  ///
  /// ═══════════════════════════════════════════════════════════════════════
  ///  LES SEPT GARANTIES DU §3, ET COMMENT CHACUNE EST TENUE ICI.
  ///
  ///  1. COUVERTURE JUSQU'AU PLUS ANCIEN PRONOSTIC RÉELLEMENT PRÉSENT.
  ///     La borne de fin de progression n'est pas une constante : elle est lue
  ///     dans la base (`plusAncienneDatePronostic`). Aucune date plancher
  ///     arbitraire n'existe dans ce code.
  ///
  ///  2. PROGRESSION EFFECTIVE ENTRE LES LOTS.
  ///     Chaque succès ajoute exactement `kMaxPronosticsAgeJours` au recul.
  ///     Le curseur ne peut donc pas rester sur place après un succès.
  ///
  ///  3. CONSERVATION DU DERNIER POINT RÉELLEMENT RÉUSSI.
  ///     L'écriture n'a lieu que dans la branche de succès de l'appelant. Un
  ///     lot interrompu ou en erreur ne déplace RIEN : il sera rejoué.
  ///
  ///  4. ABSENCE DE JOURNÉE OUBLIÉE ENTRE DEUX FENÊTRES.
  ///     ⚠️ C'est le point le plus facile à casser, et la raison pour laquelle
  ///        l'arithmétique est écrite explicitement ci-dessous. Les fenêtres
  ///        doivent être CONTIGUËS, sans trou et sans recouvrement inutile.
  ///
  ///  5. ABSENCE DE BLOCAGE PERMANENT APRÈS ERREUR.
  ///     Un échec laisse le curseur intact ; le passage suivant (borné à une
  ///     heure) rejoue le MÊME lot. Rien n'interdit de réessayer.
  ///
  ///  6. ABSENCE DE BOUCLE INFINIE.
  ///     La progression est STRICTEMENT MONOTONE sur un cycle (le recul
  ///     augmente de `kMaxPronosticsAgeJours` à chaque succès) et repart à `0`
  ///     une fois le fond atteint. Le nombre de passages pour couvrir une
  ///     profondeur `D` est donc au plus `D / 90 + 1` : fini par construction.
  ///
  ///  7. PRISE EN COMPTE DES NOUVEAUX PRONOSTICS IMPORTÉS OU RESTAURÉS.
  ///     Le fond est RELU à chaque passage. Un pronostic plus ancien importé
  ///     après coup abaisse la borne, donc allonge la couverture — il n'est
  ///     jamais ignoré.
  ///
  ///  ⚠️ CE QUE CETTE MÉTHODE NE FAIT PAS : elle ne choisit pas la date
  ///     minimale (elle la LIT), elle ne supprime rien, elle ne crée ni table
  ///     ni index, et elle n'écrit qu'une seule clé méta déjà existante.
  /// ═══════════════════════════════════════════════════════════════════════
  static Future<void> _avancerCurseurRapprochementE1B({
    required DepotConnaissances depot,
    required DateTime jourCourant,
    required int reculCourant,
  }) async {
    // ── ARITHMÉTIQUE DES FENÊTRES — EXPLICITE, POURQUOI ELLE EST CELLE-CI ──
    //
    //   Un lot courant couvre `[F - (T-1), F]` où `F = jourCourant - recul`
    //   et `T = kMaxPronosticsAgeJours`. Il examine donc exactement `T` jours.
    //
    //   Le lot SUIVANT doit commencer le jour qui PRÉCÈDE immédiatement le
    //   début du lot courant, sinon une journée n'est jamais examinée :
    //       début suivant   = F - (T-1) - 1 = F - T
    //       fin suivante    = F - T
    //   ce qui correspond à un recul de `recul + T`. Le recouvrement est donc
    //   d'EXACTEMENT zéro jour, et le trou d'EXACTEMENT zéro jour.
    //
    //   ⚠️ Une progression de `T - 1` aurait laissé UNE JOURNÉE DE TROU à
    //      chaque lot, et une progression de `T + 1` aurait laissé une journée
    //      non examinée elle aussi (le jour F - T serait sauté).
    final prochainRecul = reculCourant + kMaxPronosticsAgeJours;

    // ── BORNE DE FIN : LE FOND RÉEL DU STOCK, LU DANS LA BASE ──────────────
    //
    //   Une erreur de lecture REMONTE (elle n'est pas convertie en « base
    //   vide ») et fait échouer ce passage : le curseur reste alors sur le lot
    //   courant, qui sera rejoué. C'est volontaire — avancer sans savoir où
    //   est le fond reviendrait à parier sur la profondeur du stock.
    final plusAncienneTexte = await depot.plusAncienneDatePronostic();
    // ★ DEUX LECTIONS DE LA MÊME DATE, ET POURQUOI ELLES SONT DISTINCTES.
    //
    //   Le dépôt ne rend que des dates de FORME `AAAA-MM-JJ` et
    //   CALENDAIREMENT VALIDES (il le prouve par un aller-retour de
    //   formatage). Une valeur rendue ici est donc déjà sûre ; mais la
    //   conversion en `DateTime` est refaite avec le MÊME critère d'aller-retour,
    //   pour que le curseur ne puisse pas avancer sur une date simplement
    //   NORMALISÉE par l'analyseur de Dart.
    //
    //   ⚠️ `DateTime.tryParse` ne rejette pas les dates impossibles, il les
    //      décale : mesure — '2026-02-31' → 2026-03-03, '2026-13-01' → 2027-01-01.
    //      Sans l'aller-retour ci-dessous, la borne de fin du curseur pourrait
    //      être calculée sur une date qui n'a jamais existé.
    final DateTime? plusAncienne = _dateCalendairementValide(plusAncienneTexte);

    // Début (inclus) du lot suivant.
    final debutSuivant =
        jourCourant.subtract(Duration(days: prochainRecul));

    // ── ★ DÉFAUT MESURÉ ET CORRIGÉ : LE FOND INDÉTERMINABLE ────────────────
    //
    //   `plusAncienneDatePronostic()` rend `null` dans DEUX cas distincts :
    //     (a) le stock est VIDE — il n'y a rien à couvrir ;
    //     (b) le stock n'a AUCUNE date exploitable (formes non conformes, ou
    //         dates impossibles au calendrier) — il y a des lignes, mais
    //         aucune borne de fin n'est connaissable.
    //
    //   ⚠️ AVANT CETTE CORRECTION, le cas (b) faisait DÉRIVER le curseur sans
    //      borne : la remise à `'0'` était conditionnée par `plusAncienne !=
    //      null`, donc jamais atteinte. Mesure sur une base de 3 lignes toutes
    //      impossibles : le curseur a reculé 90 → 180 → 270 → 360 → 450 sur
    //      cinq passages « terminés », chacun examinant une fenêtre de plus en
    //      plus ANCIENNE, donc de plus en plus vide. La couverture s'éloignait
    //      indéfiniment du présent sans jamais examiner les lignes du stock.
    //
    //   CORRECTION : quand le fond n'est pas déterminable, le lot suivant
    //   repart du PRÉSENT, exactement comme lorsqu'il dépasserait le fond.
    //   C'est le principe « LE DOUTE CONSERVE » : on ne conclut pas que le
    //   stock est épuisé (rien n'est marqué définitivement terminé), on
    //   revient à la seule fenêtre dont on sait qu'elle contient les données
    //   récentes. Aucune date n'est inventée, aucune ligne n'est supprimée,
    //   aucune erreur n'est présentée comme un succès — l'état durable reste
    //   `termine` pour CE lot, ce qui est exact : le lot a bien été traité.
    //
    //   Coût : un lot par passage, comme avant. Aucune boucle, aucune
    //   répétition non bornée.
    if (plusAncienne == null) {
      // Cas (a) stock vide : repartir du présent est neutre.
      // Cas (b) fond indéterminable : repartir du présent est la seule
      // position dont la pertinence soit démontrable.
      await depot.ecrireMeta(_cleMetaCurseurE1B, '0');
      return;
    }

    if (debutSuivant.isBefore(plusAncienne)) {
      // ── LE LOT SUIVANT DÉPASSERAIT LE FOND RÉEL ─────────────────────────
      //
      //   Couvrir davantage serait possible mais inutile : le lot suivant
      //   commencerait AVANT la plus ancienne ligne présente, donc n'examinerait
      //   aucune journée supplémentaire. Le cycle repart du PRÉSENT, ce qui
      //   permet de consommer les preuves arrivées depuis (§10) sans jamais
      //   s'arrêter définitivement.
      await depot.ecrireMeta(_cleMetaCurseurE1B, '0');
      return;
    }

    await depot.ecrireMeta(_cleMetaCurseurE1B, '$prochainRecul');
  }

  /// Convertit un `AAAA-MM-JJ` en `DateTime` SEULEMENT si la date existe
  /// réellement au calendrier ; rend `null` sinon.
  ///
  /// ⚠️ POURQUOI PAS `DateTime.tryParse` SEUL — MESURÉ :
  ///    `tryParse` NORMALISE au lieu de rejeter. `'2026-02-31'` donne
  ///    `2026-03-03`, `'2026-13-01'` donne `2027-01-01`. Le résultat n'est donc
  ///    pas `null`, et un contrôle de nullité seul laisserait passer une date
  ///    impossible. L'aller-retour de formatage est ce qui la distingue :
  ///    une date valide se réécrit à l'identique, une date normalisée non.
  static DateTime? _dateCalendairementValide(String? iso) {
    if (iso == null) return null;
    final v = iso.trim();
    if (v.length != 10) return null;
    final parsee = DateTime.tryParse(v);
    if (parsee == null) return null;
    if (parsee.toIso8601String().substring(0, 10) != v) return null;
    return DateTime.utc(parsee.year, parsee.month, parsee.day);
  }

  /// Nombre de raccordements É1-B échoués pendant la vie du processus.
  /// Compteur de DIAGNOSTIC : lu par aucune règle métier, il rend visible ce
  /// qu'un `try/catch` aurait sinon rendu muet (§8 de la consigne É1-B).
  static int _raccordementsEchoues = 0;

  /// Lecture seule du compteur ci-dessus, pour l'audit et les tests.
  /// Aucune règle métier ne la consulte : ce n'est pas une décision.
  static int get raccordementsE1BEchoues => _raccordementsEchoues;

  // ──────────────────────────────────────────────────────────────────
  // CHARGER LES PARTANTS D'UNE COURSE via API PMU
  // ──────────────────────────────────────────────────────────────────
  /// Verdict le plus défavorable entre les deux rapports d'un partant.
  ///
  /// ★ RM-05-a1 — Un partant sans cote retenue porte DEUX verdicts. Exposer
  ///   « exclu » quand les deux le sont, « indéterminé » dès qu'un seul l'est
  ///   et que l'autre est exclu, et « indéterminé » quand aucun n'a pu être
  ///   jugé : c'est la lecture la plus prudente, et elle ne confond jamais
  ///   « la source n'a rien publié » avec « la donnée a été écartée ».
  static AdmissibiliteCote _pireAdmissibilite(CoteRetenue r) {
    final List<AdmissibiliteCote?> v = <AdmissibiliteCote?>[
      r.verdictDirect?.admissibilite,
      r.verdictReference?.admissibilite,
    ];
    final List<AdmissibiliteCote> connus =
        v.whereType<AdmissibiliteCote>().toList();
    // Aucun verdict : les deux rapports étaient absents.
    if (connus.isEmpty) return AdmissibiliteCote.indetermine;
    if (connus.contains(AdmissibiliteCote.indetermine)) {
      return AdmissibiliteCote.indetermine;
    }
    // Tout est exclu : c'est la seule configuration restante.
    return AdmissibiliteCote.exclu;
  }

  static Future<List<ZtPartant>> _chargerPartants(
      String dateStr, int numR, int numC, DateTime heureDt,
      {String discipline = '',
      // ★ RM-05b (14/12/2026) — instant RÉEL du départ, quand la source le
      //   publie. `null` = heure de départ INDÉTERMINÉE. ⚠️ Ne pas confondre
      //   avec `heureDt`, qui vaut `DateTime.now()` dans ce cas : utiliser
      //   `heureDt` comme départ rendrait toute cote de plus de 10 minutes
      //   inadmissible, donc écarterait une cote valide par accident.
      DateTime? instantDepartReel,
      // ★ AUDIT 24/12/2026 — MANDAT RÉSIDUEL, CONSTAT A15.
      //   LE CONTEXTE DE LA COURSE VOYAGE DÉSORMAIS AVEC L'APPEL.
      //
      //   DÉFAUT MESURÉ : ce contexte (hippodrome, distance) était porté par
      //   deux champs STATIQUES (`_hippodromeCourant`, `_distanceCourante`),
      //   écrits par `chargerProgramme` puis relus ICI — après un `await`
      //   (`_chargerPerformancesDetaillees`, l.1854). Deux chargements
      //   concurrents (deux réunions, deux courses) s'entrelaçaient donc dans
      //   cette attente et le second écrasait le contexte du premier : la
      //   course A pouvait recevoir l'hippodrome et la distance de la course B
      //   dans son critère `hippodrome`, son filtre de musique par distance et
      //   son record. Reproduit par témoin (A15-T2).
      //
      //   SÉPARATION DES DEUX CANAUX :
      //     · `hippodromeCourse` est REQUIS : c'est un paramètre, plus un
      //       état partagé. `null` = contexte non déterminé (l'appelant le
      //       sait), jamais « la dernière valeur écrite par quelqu'un d'autre ».
      //     · `distanceCourse` est requis lui aussi, pour la même raison.
      //   Les champs statiques ne sont plus LUS dans cette méthode ; ils
      //   restent écrits pour les consommateurs historiques hors de ce chemin.
      required String? hippodromeCourse,
      required int distanceCourse}) async {
    try {
      // ★ ENRICHISSEMENT — HISTORIQUES DÉTAILLÉS (`performances-detaillees`)
      //
      //   Chargé AVANT la boucle des partants, une seule fois par course, et
      //   servi depuis le cache si la course a déjà été vue dans la fenêtre
      //   de validité (voir `_chargerPerformancesDetaillees`).
      //
      //   ⚠️ COÛT RÉEL ASSUMÉ : +1 requête réseau PAR COURSE (mesuré : la
      //      mutualisation par réunion et par journée renvoie HTTP 420). Le
      //      cache garantit qu'un rafraîchissement ne rejoue pas ces requêtes.
      //
      //   ⚠️ DÉGRADATION MAÎTRISÉE : cette map peut être VIDE (réseau, délai,
      //      JSON). Dans ce cas les critères concernés restent neutres selon
      //      leur définition, sans qu'aucune valeur ne soit inventée.
      final histos = await _chargerPerformancesDetaillees(
        dateStr,
        numR,
        numC,
        // Noms mémorisés lors d'un chargement précédent de CETTE course,
        // relus depuis l'INDEX DURABLE : ils survivent au reset du cache et au
        // redémarrage, et rendent le repli local réellement opérant.
        nomsParNumero: await CorpusPerformancesService.instance
            .chargerComposition(dateStr: dateStr, numR: numR, numC: numC),
      );

      // Hippodrome RÉEL de la course analysée, nécessaire au critère
      // `hippodrome` (comparer le passé sur le MÊME hippodrome).
      // ★ AUDIT 24/12/2026 — CONSTAT A15 : il vient du PARAMÈTRE
      //   `hippodromeCourse`, plus du champ statique partagé. Vide = non
      //   déterminé, jamais « la dernière course chargée par quelqu'un ».
      final String hippodromeLocal = hippodromeCourse ?? '';

      final url = kIsWeb
          ? '${Uri.base.origin}/api/pmu/programme/$dateStr/R$numR/C$numC/participants'
          : '$_pmuBase/programme/$dateStr/R$numR/C$numC/participants?$_pmuSpec';

      final resp = await http
          .get(Uri.parse(url), headers: _headers)
          .timeout(const Duration(seconds: 15));

      if (resp.statusCode != 200) return [];

      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      final participants = (data['participants'] as List<dynamic>? ?? []);

      // ══════════════════════════════════════════════════════════════════
      //  ★ CHANTIER 56 / LOT 3 / É8 — CONSERVATION NOMINATIVE DES PARTANTS
      //
      //  POURQUOI ICI, ET PAS SEULEMENT DANS `_chargerPerformancesDetaillees`.
      //
      //  ⚠️ DÉFAUT MESURÉ. Le seul appel à `enregistrerComposition()` en
      //     production (l. 3603) vit dans `_chargerPerformancesDetaillees`,
      //     c'est-à-dire dans un chemin qui :
      //       • exige que le PMU publie `coursesCourues` pour nommer un
      //         partant (`if (numPmu == null || cc is! List) continue;`) —
      //         un cheval débutant n'y figure donc JAMAIS ;
      //       • n'est atteint qu'après une réponse réseau volumineuse ;
      //       • ne couvre pas `chargerPartantsCourse` (ouverture directe
      //         d'une fiche course) avant l'appel des performances détaillées.
      //     Une course dont le pronostic est consulté sans que ces conditions
      //     soient réunies n'avait donc AUCUNE composition conservée.
      //
      //  ⚠️ CE QUI EST FAIT ICI. `_chargerPartants` est le point d'acquisition
      //     COMMUN aux deux parcours de production :
      //       • `chargerProgramme` (l. 670)          → programme complet ;
      //       • `chargerPartantsCourse` (l. 2331)    → fiche course directe.
      //     La correspondance `numéro PMU → nom publié` y est disponible
      //     DÉJÀ TÉLÉCHARGÉE (`numPmu`, `nom`), donc sans aucune requête
      //     réseau supplémentaire.
      //
      //  ⚠️ AVANT LE FILTRAGE DES NON-PARTANTS. La boucle ci-dessous écarte
      //     les `NON_PARTANT` (l. 1576). La composition est donc construite
      //     depuis `participants` BRUT, pour conserver aussi l'identité
      //     nominative des forfaits — sans quoi la fenêtre explicative d'un
      //     cheval déclaré non partant afficherait « Nom indisponible » alors
      //     que le PMU l'a publié.
      //
      //  ⚠️ IDENTITÉ DE COURSE : elle vient des paramètres RÉELS de cette
      //     acquisition (`dateStr`, `numR`, `numC`), jamais d'un numéro seul ni
      //     d'une clé reconstruite. `CorpusPerformancesService.cleCourse`
      //     bâtit la clé de rangement, exactement comme le faisait l'appel
      //     historique de la l. 3603 : aucun second mécanisme n'est introduit.
      //
      //  ⚠️ NON BLOQUANT ET NON BRUYANT. L'écriture est attendue (`await`)
      //     mais son échec est ABSORBÉ : une indisponibilité du dépôt ou du
      //     corpus ne doit jamais empêcher l'affichage des partants, le calcul
      //     du pronostic ni un verrouillage T−10. `false` signifie « rien de
      //     nouveau » ou « écriture refusée », et dans les deux cas la suite
      //     du chargement est identique.
      // ══════════════════════════════════════════════════════════════════
      final Map<String, String> nomsPourComposition = <String, String>{};
      // ★ QUALIFICATION (réserve R1, §2) — L'IDENTITÉ FOURNISSEUR EST DÉJÀ LÀ.
      //
      //   Défaut mesuré : une écriture NON qualifiée (le parcours
      //   `performances-detaillees`, qui ne publie que `nomCheval`) écrasait un
      //   nom déjà établi sous identité authentique. Mesure :
      //   `nom_attribue=CHEVAL_ETRANGER`, `place_lue=9` alors que le vrai
      //   cheval avait gagné. Un nom erroné fait lire les performances d'un
      //   AUTRE cheval via `_histosDepuisCorpus`, donc alimente les critères
      //   avec une identité fausse.
      //
      //   `idCheval` (`'<nom>-<mère>-<père>'`) est publié dans CETTE MÊME
      //   réponse `participants` : le transmettre ne coûte AUCUNE requête
      //   réseau, aucun schéma, aucun stockage parallèle. C'est le mécanisme de
      //   qualification D-11 déjà validé, simplement alimenté.
      final Map<String, String> identitesPourComposition = <String, String>{};
      for (final dynamic brut in participants) {
        if (brut is! Map) continue;
        final Object? numPmu = brut['numPmu'] ?? brut['numero'];
        final String nom = (brut['nom'] as String? ?? '').trim();
        if (numPmu == null || nom.isEmpty) continue;
        nomsPourComposition['$numPmu'] = nom;
        final String idCheval = (brut['idCheval'] as String? ?? '').trim();
        if (idCheval.isNotEmpty) identitesPourComposition['$numPmu'] = idCheval;
      }
      if (nomsPourComposition.isNotEmpty) {
        try {
          await CorpusPerformancesService.instance.enregistrerCompositionConfirmee(
            dateStr: dateStr,
            numR: numR,
            numC: numC,
            nomsParNumero: nomsPourComposition,
            identitesParNumero: identitesPourComposition,
          );
        } catch (e) {
          //  Jamais bloquant : la conservation nominative est une information
          //  de PRÉSENTATION. Son échec ne doit pas priver l'utilisateur de
          //  son pronostic.
          if (kDebugMode) {
            debugPrint('PMU composition R${numR}C$numC non conservée : $e');
          }
        }
      }

      final partants = <ZtPartant>[];
      // ★ CHANTIER ALIMENTATION — numéro PMU → nom d'entraîneur publié pour
      //   CETTE course. Alimenté dans la boucle, persisté après la boucle.
      final associationsEntr = <String, String>{};
      for (final p in participants) {
        final pm = p as Map<String, dynamic>;
        if ((pm['statut'] as String? ?? '') == 'NON_PARTANT') continue;
        final numPartant = '${pm['numPmu'] ?? pm['numero'] ?? 0}';

        // ★ RM-05 (14/12/2026) — ADMISSIBILITÉ TEMPORELLE DE LA COTE.
        //
        //   DÉFAUT MESURÉ : le rapport `dernierRapportDirect` était lu EN
        //   PREMIER et AUCUN des deux rapports n'était contrôlé en date. Or
        //   les deux portent `dateRapport` (epoch ms).
        //     • corpus témoin (captures authentiquement avant-course) :
        //       `dernierRapportDirect` présent chez 689 / 741 partants,
        //       0 / 689 postérieur au départ (médiane −244,4 min) ;
        //     • corpus brut (captures d'après-course) : direct postérieur au
        //       départ chez 31 389 / 31 453 (99,80 %), médiane +1,3 min.
        //   ⇒ Le direct n'est PAS une donnée d'après-course par nature. Le
        //     défaut est l'ABSENCE DE CONTRÔLE, pas la provenance.
        //
        //   CONSÉQUENCE MESURÉE : sur le témoin, la préférence directe
        //   s'écarte de la référence chez 615 / 676 couples comparables
        //   (91,0 %), avec un délai médian de 15,5 min. Les recherches
        //   (Fable 5.2) n'ont travaillé que sur `dernierRapportReference`
        //   (`06_jeu_analyse.py:31`, `coteRef`) : la production ne
        //   consommait donc pas la même cote qu'eux.
        //
        //   ⚠️ CE QUI N'EST PAS TOUCHÉ : acquisition réseau, `PmuParticipant`
        //      (`coteDirect`, `coteAffichee` → affichage temps réel et suivi
        //      toutes les trois minutes), `CoteTrackerService`, instantanés
        //      T0, formule S, β = 1, λ = 0, 18 coefficients, les 19 critères
        //      et leurs poids.
        //
        //   ⚠️ AUCUNE COTE DE SUBSTITUTION : si aucune des deux n'est
        //      admissible, `coteVal` reste 0 et la cote est écrite VIDE —
        //      l'état « donnée indisponible » que `_scoreCote` traite déjà
        //      par sa neutralité documentée (50,0).
        final CoteRetenue coteRetenue = selectionnerCoteAdmissible(
          rapportDirect: pm['dernierRapportDirect'],
          rapportReference: pm['dernierRapportReference'],
          // ⚠️ RM-05b : `instantDepartReel`, JAMAIS `heureDt`. `heureDt`
          //   vaut `DateTime.now()` quand la source ne publie pas l'heure
          //   de départ ; l'utiliser comme départ ferait passer une cote
          //   valide pour postérieure au verrou T−10. `null` rend
          //   `indetermine` : aucune conclusion n'est tirée.
          numeroAttendu: numPartant,
          heureDepart: instantDepartReel,
          instantDecision: DateTime.now(),
        );
        final double coteVal = coteRetenue.cote ?? 0.0;
        // ★ RM-05-a1 : l'ÉTAT de la cote reste OBSERVABLE jusqu'au modèle.
        //   `_scoreCote` continue de rendre 50,0 pour une cote vide (contrat
        //   historique inchangé) ; mais un diagnostic peut désormais
        //   distinguer « absente » de « indéterminée » et de « exclue ».
        final AdmissibiliteCote coteAdm = coteRetenue.source ==
                SourceCoteRetenue.aucune
            ? _pireAdmissibilite(coteRetenue)
            : AdmissibiliteCote.admissible;
        final ProvenanceCote? coteProv = coteRetenue.source ==
                SourceCoteRetenue.directe
            ? ProvenanceCote.directe
            : (coteRetenue.source == SourceCoteRetenue.reference
                ? ProvenanceCote.reference
                : null);

        // Extraire le nom du driver/jockey
        String driverNom = '';
        final driverField = pm['driver'] ?? pm['jockey'];
        if (driverField is Map) {
          driverNom = driverField['nom'] as String? ?? '';
        } else if (driverField is String) {
          driverNom = driverField;
        }

        // Extraire le nom de l'entraîneur
        String entraineurNom = '';
        final entrField = pm['entraineur'];
        if (entrField is Map) {
          entraineurNom = entrField['nom'] as String? ?? '';
        } else if (entrField is String) {
          entraineurNom = entrField;
        }
        // ★ CHANTIER ALIMENTATION — l'association datée « cheval → entraîneur »
        //   est MÉMORISÉE ici, au moment où l'information est réellement
        //   publiée. Elle sera conservée en base après la boucle des partants
        //   (voir `_persisterAssociationsEntraineur`). Aucune attribution
        //   rétroactive : on enregistre ce que le PMU affirme AUJOURD'HUI, pour
        //   CETTE course, et rien d'autre.
        if (entraineurNom.trim().isNotEmpty) {
          associationsEntr[numPartant] = entraineurNom.trim();
        }

        // Gains carrière — l'API PMU renvoie les gains en centimes
        // gainsCarriere en centimes → diviser par 100 pour obtenir des euros
        final gainsCarriereRaw = ((pm['gainsParticipant']
                    as Map<String, dynamic>?)?['gainsCarriere'] as num?)
                ?.toDouble() ??
            0.0;
        // Heuristique : si le montant est > 10000 → probable centimes → convertir
        final gainsCarriere = gainsCarriereRaw > 10000
            ? gainsCarriereRaw / 100.0
            : gainsCarriereRaw;

        final age = pm['age'] as int? ?? 0;
        final sexe = pm['sexe'] as String? ?? '';

        // ── ENRICHISSEMENT IA — NOUVEAUX CHAMPS ────────────────────────
        // A) POIDS PORTÉ — `handicapPoids` est en DIXIÈMES DE KILOGRAMME.
        //
        //    ⚠️ DÉFAUT MESURÉ ET CORRIGÉ : le code divisait par 1000, ce qui
        //       produisait des poids de 0,58 kg — manifestement incohérent et
        //       souligné au §10 du mandat.
        //
        //    PREUVE DE L'UNITÉ, PAR RECOUPEMENT AVEC UNE SOURCE INDÉPENDANTE.
        //    La course du 14/11/2026 R6C6 (PORNICHET, 1 700 m, PLAT) est la
        //    dernière course réellement disputée par VIKTOR RAPIDE. Pour cette
        //    MÊME course, deux sources PMU distinctes publient :
        //      • `/participants`          → `handicapPoids` (entier)
        //      • `performances-detaillees` → `poidsJockey` (réel, en kg)
        //    Résultat mesuré, 6 chevaux présents dans les deux sources :
        //
        //      MELEKS          580 → 58.0  | poidsJockey réel 58.0  ✔
        //      VIKTOR RAPIDE   580 → 58.0  | poidsJockey réel 58.0  ✔
        //      YES OR NO       565 → 56.5  | poidsJockey réel 56.5  ✔
        //      ACQUIRED        565 → 56.5  | poidsJockey réel 56.5  ✔
        //      VENETIAN BELLE  565 → 56.5  | poidsJockey réel 56.5  ✔
        //      BREIZH STORY    565 → 56.5  | poidsJockey réel 56.5  ✔
        //
        //    6 concordances sur 6. Une division par 100 donnerait 5,8 kg
        //    (enfant), par 1000 donnerait 0,58 kg (absurde). L'unité est donc
        //    le dixième de kilogramme, et la division correcte est par 10.
        //    Recoupement complémentaire : le trot monté publie 630, 620, 560,
        //    valeurs dans la plage réelle des poids de monte.
        //
        //    ⚠️ DISTINCTION EXIGÉE PAR LE §10, CONSERVÉE :
        //      • `handicapPoids`      = POIDS PORTÉ (ce qui est lu ici) ;
        //      • `handicapValeur`     = VALEUR de handicap (ex. 23,5) — ce
        //                               n'est PAS un poids, jamais converti ;
        //      • `poidsConditionMonte`= poids de condition (ex. 555 → 55,5 kg),
        //                               distinct et plus léger (mesuré : 530
        //                               pour ACQUIRED contre 565 de poids porté).
        //      Seul `handicapPoids` alimente `poids`, donc `scorePoids`.
        //
        //    ⚠️ AUCUNE FORMULE TOUCHÉE. `scorePoids`, son coefficient
        //       `poidsRel: 0.03` et sa neutralité hors galop sont intacts.
        //       Seule la CONVERSION D'UNITÉ est corrigée.
        final poidsDixiemesKg = (pm['handicapPoids'] as num?)?.toDouble() ?? 0.0;
        final poidsKg = poidsDixiemesKg > 0 ? poidsDixiemesKg / 10.0 : 0.0;

        // A2) RECORD PERSONNEL DU CHEVAL — Extraire depuis l'API PMU
        // L'API expose 'recordAbsolu' ou dans 'performances' le meilleur temps
        String recordStr = '';
        final recordAbsolu = pm['recordAbsolu'];
        if (recordAbsolu is Map) {
          // Format API : { "temps": 89.4, "distance": 1800 } ou { "tempsEnSecondes": 89.4 }
          final tempsSecondes = (recordAbsolu['temps'] as num?)?.toDouble() ??
              (recordAbsolu['tempsEnSecondes'] as num?)?.toDouble() ??
              0.0;
          if (tempsSecondes > 0) {
            // Convertir en "M'SS" → ex: 89.4s → "1'29"
            final minutes = (tempsSecondes / 60).floor();
            final secondes = (tempsSecondes % 60).floor();
            recordStr = "$minutes'${secondes.toString().padLeft(2, '0')}";
          }
        } else if (recordAbsolu is num && recordAbsolu > 0) {
          final tempsSecondes = recordAbsolu.toDouble();
          final minutes = (tempsSecondes / 60).floor();
          final secondes = (tempsSecondes % 60).floor();
          recordStr = "$minutes'${secondes.toString().padLeft(2, '0')}";
        }
        // Fallback : chercher dans 'performances' ou 'historiquePerformances'
        if (recordStr.isEmpty) {
          final perfs = pm['performances'] ?? pm['historiquePerformances'];
          if (perfs is List && perfs.isNotEmpty) {
            double bestTime = 9999.0;
            for (final perf in perfs) {
              if (perf is Map) {
                final t = (perf['temps'] as num?)?.toDouble() ??
                    (perf['tempsEnSecondes'] as num?)?.toDouble() ??
                    0.0;
                if (t > 0 && t < bestTime) bestTime = t;
              }
            }
            if (bestTime < 9999.0) {
              final minutes = (bestTime / 60).floor();
              final secondes = (bestTime % 60).floor();
              recordStr = "$minutes'${secondes.toString().padLeft(2, '0')}";
            }
          }
        }

        // A3) ★ CHANTIER ALIMENTATION — MEILLEUR CHRONO INDIVIDUEL AUTHENTIQUE
        //
        //  ⚠️ DÉFAUT MESURÉ. Les deux sources lues ci-dessus n'existent pas :
        //     sur 471 partants réels, `recordAbsolu` = 0/471, `performances` =
        //     0/471, `historiquePerformances` = 0/471. Le repli construit plus
        //     haut était donc du CODE MORT, et `record` restait vide pour
        //     CHAQUE partant. Conséquence en cascade mesurée sur 452 partants
        //     / 44 courses (`diagnostic_19_criteres_version_ref_test`) :
        //       • `record`     : moyenne 50.00, écart-type 0.0000, 1 valeur distincte ;
        //       • `discipline` : moyenne 50.00, écart-type 0.0000, 1 valeur distincte.
        //     1 défaut d'alimentation neutralise donc 2 critères, parce que
        //     `_scoreDisciplineCompatibilite` dérive la vitesse du record.
        //
        //  SOURCE AUTHENTIQUE, DÉJÀ TÉLÉCHARGÉE. `coursesCourues[]` porte, sur
        //     l'entrée `itsHim`, `reductionKilometrique` en MILLISECONDES PAR
        //     KILOMÈTRE et le `distance` de CETTE course passée. Preuve d'unité
        //     et d'individualité : voir `_CoursePassee.reductionKm`.
        //
        //  ⚠️ MÉTHODE : DISTANCE STRICTEMENT IDENTIQUE, SANS TOLÉRANCE.
        //     Le §7 interdit la tolérance de 500 m : « une erreur nulle à
        //     distance identique ne démontre pas la pertinence d'une tolérance
        //     de 500 mètres ». On ne retient donc QUE les courses passées dont
        //     la distance égale EXACTEMENT celle de la course analysée.
        //     Justification mesurée : sur 359 chevaux ayant couru ≥2 distances
        //     distinctes, le RK varie de −32,7 % à +37,3 % (médiane +1,73 %)
        //     selon la distance. Concaténer deux distances produirait un chrono
        //     qui n'a jamais été réalisé.
        //
        //  ⚠️ CE QUE CE CHRONO EST — ET CE QU'IL N'EST PAS.
        //     C'est la MEILLEURE PERFORMANCE CONNUE DU CHEVAL À CETTE DISTANCE
        //     dans notre historique, pas un « record officiel ». Aucun libellé
        //     ne doit le présenter comme un record officiel.
        //
        //  ⚠️ SÉLECTION DU TEMPS : on prend le RK LE PLUS BAS (le plus rapide),
        //     puis on le convertit en chrono de course par `RK × km`. Pour une
        //     distance strictement identique, cette conversion redonne le temps
        //     réellement couru : sur 1 707 / 1 710 vainqueurs vérifiés,
        //     `RK × km` reproduit `tempsDuPremier` à 2 % près.
        //
        //  ⚠️ FUITE TEMPORELLE : ne sont admises que les courses ANTÉRIEURES à
        //     la course analysée. `coursesCourues` ne contient par construction
        //     que des courses passées, mais on filtre explicitement sur la date
        //     pour que la garantie ne dépende pas d'une convention.
        if (recordStr.isEmpty) {
          // ★ AUDIT 24/12/2026 — CONSTAT A15 : distance du PARAMÈTRE, plus du
          //   champ statique partagé entre courses concurrentes.
          recordStr = _recordDepuisHistorique(
            histos[(pm['numPmu'] ?? pm['numero'] ?? 0).toString()],
            distanceCourse,
            heureDt,
          );
        }

        // B) POSITION AU DÉPART — `placeCorde`
        //
        //    ⚠️ DÉFAUT MESURÉ ET CORRIGÉ : le code lisait `placeDepartCourse`,
        //       clé qui N'EXISTE PAS dans `/participants` (mesuré : 0/98
        //       participants sur 8 courses / 4 disciplines). Le critère
        //       `placeDepart` était donc TOUJOURS à 0, donc toujours neutre.
        //
        //    SOURCE AUTHENTIQUE : `placeCorde`, publiée par le PMU.
        //    Mesures sur la journée du 26/11/2026 (50 courses) :
        //      • présent sur 330 participants ;
        //      • valeurs observées formant une PERMUTATION 1..n sur les
        //        courses où il est publié — donc ce n'est PAS le numéro du
        //        cheval. Contre-exemple mesuré : R2C1, le cheval n° 1 a
        //        `placeCorde = 6` ;
        //      • disciplines où il apparaît : PLAT et ATTELE (mesuré).
        //
        //    ⚠️ CORRECTION D'UNE DE MES AFFIRMATIONS ANTÉRIEURES : j'avais
        //       écrit « absent en TROT ATTELE (0/16) ». C'était FAUX — mesuré
        //       sur une seule course à départ volté, puis généralisé à tort.
        //       Le 26/11/2026, R1C5 (ATTELE, 2 100 m, AUTOSTART) publie bien
        //       `placeCorde` = 1..6. La présence dépend du MODE DE DÉPART,
        //       pas de la discipline.
        //
        //    ⚠️ LIMITE DÉCLARÉE, NON MASQUÉE : `placeCorde` est la position à
        //       la CORDE sur un hippodrome de galop. Elle ne représente NI la
        //       position derrière l'autostart, NI la première/deuxième ligne,
        //       NI les échelons de distance. Le §11 exige de distinguer ces
        //       notions : elles ne sont donc PAS fusionnées ici. En trot, le
        //       PMU publie `handicapDistance` (la distance réelle du cheval,
        //       ex. 2 850 m), qui encode le recul — mais `_scorePlaceDepart`
        //       n'a aucun paramètre pour l'exploiter, et l'inventer ici
        //       reviendrait à modifier la définition du critère.
        //
        //    ⇒ CE QUI EST FAIT : lecture de la clé authentique, sans
        //      substitution. Ce qui reste à décider (exploitation du recul en
        //      trot) est remonté au rapport final comme décision à valider.
        //
        //    ⚠️ LE CRITÈRE N'EST PAS SUPPRIMÉ EN TROT (§11) : si `placeCorde`
        //       est absent, la valeur reste 0 et `_scorePlaceDepart` rend sa
        //       neutralité documentée de 50.0.
        final int placeDepart = (pm['placeCorde'] as num?)?.toInt() ?? 0;

        // C) Musique globale
        final musiqueGlobale = pm['musique'] as String? ?? '';

        // D) JOURS DE REPOS
        //
        //    ⚠️ ÉTAT MESURÉ AVANT CORRECTION : les trois premières sources
        //       étaient TOUTES absentes de `/participants` — `nbJoursAbsence`
        //       0/98, `dateDernierePerformance` 0/98, `performances` et
        //       `historiquePerformances` 0/98. La valeur restait donc à 0 pour
        //       100 % des partants, et `scoreRepos` rendait 50.0
        //       (`if (joursRepos <= 0) return 50.0`).
        //
        //    SOURCE AUTHENTIQUE AJOUTÉE : la date de la dernière course
        //    EFFECTIVEMENT DISPUTÉE, lue dans
        //    `performances-detaillees/coursesCourues[].date`.
        //
        //    ⚠️ CE QUI N'EST PAS FAIT, CONFORMÉMENT AU §5 :
        //      • aucune écriture de zéro pour représenter une donnée inconnue.
        //        Un cheval DÉBUTANT (aucune course passée) reçoit `null`, donc
        //        `joursRepos` reste 0 et le critère rend sa neutralité LÉGITIME
        //        de 50.0 — laquelle est explicitement distinguée d'un repos de
        //        0 jour par la définition même de `scoreRepos`.
        //      • `coursesCourues` ne contient que des courses courues : une
        //        inscription, un non-partant ou une course future ne peuvent
        //        pas s'y trouver. Il n'y a donc rien à filtrer d'autre.
        //
        //    Ordre de priorité conservé, enrichi en dernier recours :
        //    1. `nbJoursAbsence` (champ direct, absent en pratique)
        //    2. `dateDernierePerformance` (absent en pratique)
        //    3. dates dans `performances[]` (absent en pratique)
        //    4. ★ NOUVEAU — historique détaillé `coursesCourues[].date`
        int joursRepos = 0;
        final nbJoursAbsence = pm['nbJoursAbsence'];
        if (nbJoursAbsence is int && nbJoursAbsence > 0) {
          joursRepos = nbJoursAbsence;
        } else if (nbJoursAbsence is num && nbJoursAbsence > 0) {
          joursRepos = nbJoursAbsence.toInt();
        } else {
          // Priorité 2 : dateDernierePerformance
          //
          // ★ AUDIT 24/12/2026 — MANDAT RÉSIDUEL, CONSTAT A16.
          //   AVANT : `DateTime.now().difference(parsed).inDays.abs()`.
          //   Deux défauts : (a) la date de référence était « maintenant » et
          //   non la DATE DE LA COURSE analysée (`heureDt`) ; (b) `.abs()`
          //   transformait une performance POSTÉRIEURE à la course en durée de
          //   repos POSITIVE. Un cheval dont la dernière performance est
          //   datée APRÈS la course étudiée ne doit pas produire de repos :
          //   c'est une incohérence temporelle, pas un repos de N jours.
          //   Désormais : différence SIGNÉE depuis `heureDt`, et une date
          //   postérieure (jours < 0) est REFUSÉE (aucun repos fabriqué).
          final dateDernPerf = pm['dateDernierePerformance'] as String?;
          if (dateDernPerf != null && dateDernPerf.isNotEmpty) {
            try {
              final parsed = DateTime.parse(dateDernPerf);
              final jours = heureDt.difference(parsed).inDays;
              if (jours >= 0) joursRepos = jours;
            } catch (_) {}
          }

          // Priorité 3 : extraire la date la plus récente dans performances[]
          if (joursRepos == 0) {
            final perfsRaw = pm['performances'] ?? pm['historiquePerformances'];
            if (perfsRaw is List && perfsRaw.isNotEmpty) {
              DateTime? plusRecente;
              for (final perf in perfsRaw) {
                if (perf is! Map) continue;
                // Champs possibles : 'date', 'datePerformance', 'jour'
                final dateRaw =
                    perf['date'] ?? perf['datePerformance'] ?? perf['jour'];
                if (dateRaw == null) continue;
                DateTime? dt;
                if (dateRaw is String && dateRaw.isNotEmpty) {
                  try {
                    dt = DateTime.parse(dateRaw);
                  } catch (_) {}
                  // Format FR : "JJ/MM/YYYY"
                  if (dt == null && dateRaw.contains('/')) {
                    try {
                      final parts = dateRaw.split('/');
                      if (parts.length == 3) {
                        dt = DateTime(int.parse(parts[2]), int.parse(parts[1]),
                            int.parse(parts[0]));
                      }
                    } catch (_) {}
                  }
                } else if (dateRaw is int) {
                  // Timestamp epoch millisecondes
                  try {
                    dt = DateTime.fromMillisecondsSinceEpoch(dateRaw);
                  } catch (_) {}
                }
                if (dt != null &&
                    (plusRecente == null || dt.isAfter(plusRecente))) {
                  plusRecente = dt;
                }
              }
              if (plusRecente != null) {
                // ★ AUDIT 24/12/2026 — CONSTAT A16 (même défaut que site 2) :
                //   référence = `heureDt` (date de la course), différence
                //   SIGNÉE, `.abs()` supprimé. Une performance postérieure à
                //   la course donne `jours < 0` et est REFUSÉE.
                final jours = heureDt.difference(plusRecente).inDays;
                // Sanity check : entre 1 et 500 jours (évite les dates aberrantes)
                if (jours >= 1 && jours <= 500) joursRepos = jours;
              }
            }
          }

          // ★ Priorité 4 — NOUVEAU : historique détaillé authentique.
          //   N'écrase jamais une valeur déjà obtenue par une source amont.
          if (joursRepos == 0) {
            final histo = histos[(pm['numPmu'] ?? pm['numero'] ?? 0).toString()];
            final jours = _joursReposDepuisHistorique(histo,
                dateReference: heureDt);
            if (jours != null) joursRepos = jours;
          }
        }

        // E) MUSIQUE FILTRÉE PAR DISTANCE ±100 m
        //
        //    ⚠️ ÉTAT MESURÉ AVANT CORRECTION : le code lisait
        //       `performancesParDistance`, clé ABSENTE de `/participants`
        //       (mesuré 0/98). Le champ restait donc vide pour 100 % des
        //       partants, et `_scoreDistanceSpecialite` tombait TOUJOURS sur
        //       son repli `p.scoreForme * 0.90` — le double comptage de la
        //       forme dénoncé au §8. Ce repli n'est PAS modifié.
        //
        //    SOURCE AUTHENTIQUE AJOUTÉE : `coursesCourues[].distance` +
        //    `coursesCourues[].place`, qui permettent de ne retenir que les
        //    courses passées à ±100 m de la distance du jour.
        //
        //    ⚠️ LE FORMAT PRODUIT EST CELUI ATTENDU PAR LES CONSOMMATEURS,
        //       ET CELA A ÉTÉ MESURÉ, PAS SUPPOSÉ. Une de mes affirmations
        //       antérieures qualifiait ce format d'« inanalysable » : c'était
        //       une déduction de lecture, et elle était FAUSSE. Le test
        //       `test/audit_dist_spec_format_test.dart` (F1) mesure que
        //       `"1700:0p9p4p4p0p6p7p"` et `"0p9p4p4p0p6p7p"` produisent
        //       EXACTEMENT le même score : 43.26315789473684 dans les deux cas.
        //       Le préfixe `distance:` est donc neutre pour le décodage.
        //
        //    ⚠️ CE QUI RESTE À VALIDER (remonté au rapport final) : le repli
        //       `forme × 0.90` lui-même reste intact, et il s'appliquera
        //       encore à un cheval dont AUCUNE course passée ne tombe à ±100 m.
        String musiqueDistSpe = '';
        final histoPourDist =
            histos[(pm['numPmu'] ?? pm['numero'] ?? 0).toString()];
        if (histoPourDist != null && histoPourDist.courses.isNotEmpty) {
          // La distance de la course du jour est passée par `_chargerPartants`
          // via le champ statique, comme l'hippodrome.
          musiqueDistSpe =
              _musiqueDistDepuisHistorique(histoPourDist, distanceCourse, heureDt);
        }

        // F) STATS JOCKEY — AUCUNE STATISTIQUE INVENTÉE
        //
        //    ⚠️ DÉFAUT MESURÉ ET CORRIGÉ : `_heuristiqueJockey` renvoyait des
        //       pourcentages fabriqués, présentés comme réels, avec un en-tête
        //       affirmant « Source : statistiques PMU saisons 2022-2024 » —
        //       source qui n'existe ni dans l'API ni dans le dépôt. Pour un
        //       jockey inconnu de la table, la fonction renvoyait littéralement
        //       `'$nom|9|28'`, c'est-à-dire 9 % de victoires et 28 % de places
        //       inventés. Mesure : `statsJockeyCsv` était renseigné pour
        //       41/41 partants, TOUS par cette table.
        //
        //    ⚠️ CE QUI REMPLACE CES VALEURS : la chaîne VIDE.
        //       `ZtPartant.jockeyTauxVictoire` rend alors -1, et
        //       `IaPronosticEngine._scoreJockey` rend 50.0 dès la première
        //       ligne (`if (tauxVic < 0) return 50.0;`). Le critère devient
        //       donc NEUTRE et l'ANNONCE honnêtement comme non alimenté,
        //       au lieu d'afficher un chiffre sans fondement.
        //
        //    ⚠️ CONFORMITÉ AU §9 : « Ne remplace pas une statistique inventée
        //       par une autre estimation arbitraire. » Aucune estimation n'est
        //       substituée. Les pistes de remplacement (statistiques locales
        //       calculées sur des historiques suffisamment complets) et leurs
        //       limites sont présentées au rapport final comme décisions à
        //       valider : elles changeraient la MÉTHODE du critère.
        //
        //    ⚠️ Le canal `indices.jockey` est conservé : s'il devenait un jour
        //       publié par le PMU, il serait exploité tel quel. Mesure actuelle
        //       : `indices` est absent de /participants (0/98).
        String statsJockeyCsv = '';
        final indices = pm['indices'];
        if (indices is Map) {
          final jockeyIdx = indices['jockey'];
          if (jockeyIdx is Map) {
            final nbCourses = (jockeyIdx['courses'] as num?)?.toInt() ?? 0;
            final nbVict = (jockeyIdx['victoires'] as num?)?.toInt() ?? 0;
            final nbPlace = (jockeyIdx['places'] as num?)?.toInt() ?? 0;
            if (nbCourses > 0) {
              final pctVic = (nbVict / nbCourses * 100).round();
              final pctPlc = (nbPlace / nbCourses * 100).round();
              statsJockeyCsv = '$driverNom|$pctVic|$pctPlc';
            }
          }
        }

        // ★ CHANTIER ALIMENTATION — REPLI JOCKEY SUR L'HISTORIQUE RÉEL
        //
        //  ⚠️ DÉFAUT MESURÉ. Avant ce bloc, `statsJockeyCsv` ne pouvait être
        //     rempli que par `indices.jockey`, canal ABSENT de `/participants`
        //     (mesuré, et déjà documenté plus haut). Aucun autre chemin
        //     n'existait : `grep "statsJockeyCsv:"` dans `lib/` ne rendait que
        //     le `fromJson`. Conséquence mesurée sur 471 partants réels :
        //     `scoreJockey` = 50.0 sur 6 spécialités sur 6, `distinct = 1`.
        //
        //  SOURCE AUTHENTIQUE, DÉJÀ TÉLÉCHARGÉE : `coursesCourues[].participants
        //     [nomJockey]`, présent sur 1 937 / 1 938 entrées `itsHim` (99,9 %).
        //     Cette donnée était lue par personne : `grep "nomJockey" lib/` ne
        //     rendait qu'un COMMENTAIRE.
        //
        //  ⚠️ CE QUE LA STATISTIQUE MESURE, ET CE QU'ELLE NE MESURE PAS.
        //     Elle mesure le taux de victoire / de top 3 du JOCKEY sur les
        //     courses passées où il a EFFECTIVEMENT monté CE cheval — c'est-à-dire
        //     exactement l'association datée que le PMU publie. Ce n'est PAS le
        //     taux de victoire global du jockey dans l'absolu : le PMU ne le
        //     publie pas (`/jockeys` → HTTP 420, mesuré), et l'inventer serait la
        //     donnée fabriquée que la décision D-10 interdit.
        //     C'est une statistique PLUS FAIBLE en volume mais AUTHENTIQUE, et
        //     `scoreJockey` reçoit un taux réel, non une valeur inventée.
        //
        //  ⚠️ AUCUN DOUBLON. Chaque course passée compte une seule fois : on
        //     agrège les `_CoursePassee` d'un même cheval, qui sont déjà
        //     dédupliquées par le PMU (une ligne par course disputée).
        //
        //  ⚠️ AUCUNE FORMULE TOUCHÉE. `scoreJockey`, ses paliers, son poids et
        //     son coefficient d'apprentissage sont intacts. Seule la DONNÉE
        //     d'entrée cesse d'être vide.
        //
        //  ⚠️ SEUIL DE FIABILITÉ : sous 3 courses observées, la statistique est
        //     une estimation trop fragile pour être présentée comme un taux. On
        //     laisse alors la chaîne vide, et `scoreJockey` rend sa neutralité
        //     légitime de 50.0. Ce n'est pas un oubli, c'est une abstention.
        if (statsJockeyCsv.isEmpty) {
          final histo =
              histos[(pm['numPmu'] ?? pm['numero'] ?? 0).toString()];
          statsJockeyCsv = _statsJockeyDepuisHistorique(histo, driverNom, heureDt);
        }

        // ★ CHANTIER ALIMENTATION — STATS ENTRAÎNEUR DEPUIS LES ASSOCIATIONS
        //   DATÉES CONSERVÉES.
        //
        //  ⚠️ CETTE VARIABLE N'EXISTAIT PAS AVANT CE CHANTIER : le champ n'avait
        //     littéralement aucun producteur dans `lib/` (452 / 452 partants à
        //     50.00, écart-type 0.0000). Elle est déclarée ici, vide par défaut,
        //     et n'est remplie que si — et seulement si — une association datée
        //     assez fournie existe réellement.
        //  ⚠️ DÉFAUT MESURÉ : `statsEntraineurCsv` n'avait AUCUN producteur
        //     (452 / 452 partants à 50.00, écart-type 0.0000). Il ne pouvait pas
        //     en avoir un par l'historique : `nomEntraineur` est absent des
        //     1 938 courses passées (0,0 %). La seule voie honnête est donc
        //     l'association datée observée, désormais conservée par
        //     `_persisterAssociationsEntraineur`.
        //
        //  ⚠️ CE QUE LA STATISTIQUE MESURE : le taux de victoire / top 3 des
        //     courses du cheval où CET entraîneur entraînait EFFECTIVEMENT, aux
        //     dates où l'association a été OBSERVÉE. Pas les courses d'avant :
        //     on ne réattribue jamais rétroactivement (§10).
        //
        //  ⚠️ SEUIL D'ABSTENTION : sous 3 observations, chaîne vide et
        //     neutralité de 50.0. Un taux sur une course n'est pas un taux.
        //
        //  ⚠️ AUCUNE FORMULE TOUCHÉE : `scoreEntraineur` et son poids sont
        //     intacts ; seule la donnée d'entrée cesse d'être systématiquement
        //     vide. Au démarrage, la table d'associations est vide : le critère
        //     reste donc légitimement neutre et s'enrichira course après course.
        String statsEntraineurCsv = '';
        if (statsEntraineurCsv.isEmpty && entraineurNom.trim().isNotEmpty) {
          statsEntraineurCsv = await _statsEntraineurDepuisCorpus(
            pm['nom'] as String? ?? '',
            entraineurNom,
          );
        }

        // G) STATS HIPPODROME
        //
        //    ⚠️ DÉFAUT MESURÉ ET CORRIGÉ : à défaut de
        //       `performancesParHippodrome` (clé ABSENTE, mesurée 0/98), le code
        //       appelait `_statsHippoDepuisMusique`, qui comptait les LETTRES de
        //       la musique comme des hippodromes. Or ces lettres sont les
        //       DISCIPLINES. Preuve mesurée à Lignières R2 : la même réunion
        //       héberge plat et obstacle sur le MÊME hippodrome, et la musique
        //       donne `{'p': 27}` côté plat contre `{'s': 55, 'h': 17, 'c': 7}`
        //       côté obstacle. Le commentaire d'origine du code affirmait
        //       « 'h' = Vincennes, 'p' = province » : c'est factuellement faux.
        //
        //    SOURCE AUTHENTIQUE : `coursesCourues[].hippodrome`, présent sur
        //    100 % des courses passées mesurées. On compte les courses, les
        //    victoires et les top 3 du cheval sur l'hippodrome DE LA COURSE
        //    ANALYSÉE, ce qui est exactement la définition du critère.
        //
        //    ⚠️ Le canal `performancesParHippodrome` est conservé en priorité
        //       s'il apparaît un jour : il n'est pas supprimé, seulement
        //       remplacé comme source de repli.
        String statsHippoCsv = '';
        final perfParHippo = pm['performancesParHippodrome'];
        if (perfParHippo is List && perfParHippo.isNotEmpty) {
          for (final entry in perfParHippo) {
            if (entry is Map) {
              final nbC = (entry['nbCourses'] as num?)?.toInt() ?? 0;
              final nbV = (entry['nbVictoires'] as num?)?.toInt() ?? 0;
              final nbT = (entry['nbPlaces'] as num?)?.toInt() ?? 0;
              if (nbC > 0) {
                statsHippoCsv = '$nbC|$nbV|$nbT';
                break;
              }
            }
          }
        }
        if (statsHippoCsv.isEmpty) {
          final histo =
              histos[(pm['numPmu'] ?? pm['numero'] ?? 0).toString()];
          statsHippoCsv =
              _statsHippoDepuisHistorique(histo, hippodromeLocal, heureDt);
        }

        // H) STATS TERRAIN
        //
        //    ⚠️ ÉTAT MESURÉ AVANT CORRECTION : le code lisait
        //       `performancesParTerrain` / `performancesParEtatTerrain` (les
        //       DEUX absentes, mesurées 0/98) puis `indices.terrain` (absent,
        //       `indices` lui-même absent 0/98). `statsTerrainCsv` était donc
        //       TOUJOURS vide et `scoreTerrain` rendait 50.0 — alors même que
        //       la correction BL3-A23 avait rendu `course.piste` exploitable.
        //
        //    SOURCE AUTHENTIQUE : `coursesCourues[].etatTerrain`, l'ÉTAT réel
        //    du terrain de chaque course passée.
        //
        //    ⚠️ LES DEUX EXIGENCES DU §7 SONT RESPECTÉES :
        //      ① surface ≠ état. On lit `etatTerrain` (« Bon », « Souple »,
        //         « PSF Standard »), JAMAIS `typePiste` (HERBE/GAZON/
        //         POUZZOLANE), qui est la nature du sol.
        //      ② pas de terrain forcé en trot. Mesure : `etatTerrain` est
        //         présent sur 100 % des courses passées en Plat/Obstacle/Cross
        //         mais sur 1 à 5 % seulement en Trot. En trot, la chaîne reste
        //         donc vide et le critère rend sa neutralité de 50.0. Aucune
        //         valeur de terrain n'est inventée pour le trot.
        //
        //    ⚠️ La normalisation employée est celle du CONSOMMATEUR
        //       (`ZtPartant._normaliserTerrain`), reproduite à l'identique par
        //       `_normaliserTerrainPourStockage`, sinon la comparaison
        //       d'égalité stricte de `scoreTerrain` échouerait.
        String statsTerrainCsv = '';
        final perfParTerrain =
            pm['performancesParTerrain'] ?? pm['performancesParEtatTerrain'];
        if (perfParTerrain is List && perfParTerrain.isNotEmpty) {
          final buf = StringBuffer();
          for (final entry in perfParTerrain) {
            if (entry is Map) {
              // L'API retournerait 'etatTerrain' ou 'terrain'
              final terrain =
                  ((entry['etatTerrain'] ?? entry['terrain']) as String? ?? '')
                      .toLowerCase();
              final nbC = (entry['nbCourses'] as num?)?.toInt() ?? 0;
              final nbV = (entry['nbVictoires'] as num?)?.toInt() ?? 0;
              final nbT = (entry['nbPlaces'] as num?)?.toInt() ?? 0;
              if (nbC > 0 && terrain.isNotEmpty) {
                if (buf.isNotEmpty) buf.write(';');
                final terrainNorm = _normaliserTerrainPmu(terrain);
                buf.write('$terrainNorm|$nbC|$nbV|$nbT');
              }
            }
          }
          statsTerrainCsv = buf.toString();
        }
        // Fallback depuis indices si disponible
        if (statsTerrainCsv.isEmpty && indices is Map) {
          final terrainIdx = indices['terrain'] ?? indices['etatTerrain'];
          if (terrainIdx is Map) {
            final terrain = (terrainIdx['etat'] as String? ?? '').toLowerCase();
            final nbC = (terrainIdx['courses'] as num?)?.toInt() ?? 0;
            final nbV = (terrainIdx['victoires'] as num?)?.toInt() ?? 0;
            final nbT = (terrainIdx['places'] as num?)?.toInt() ?? 0;
            if (nbC > 0 && terrain.isNotEmpty) {
              statsTerrainCsv =
                  '${_normaliserTerrainPmu(terrain)}|$nbC|$nbV|$nbT';
            }
          }
        }
        // ★ NOUVEAU — source authentique : historique détaillé.
        if (statsTerrainCsv.isEmpty) {
          final histo =
              histos[(pm['numPmu'] ?? pm['numero'] ?? 0).toString()];
          statsTerrainCsv = _statsTerrainDepuisHistorique(histo, heureDt);
        }

        // ★ v9.0 — I) GAINS DERNIER AN — extraire depuis l'API PMU
        //
        //    ⚠️ DÉCISION D-10 APPLIQUÉE (§4). L'ancien code fabriquait une
        //       valeur : `gainsDernierAn = (gainsCarriere * 0.20).round()`
        //       quand l'API ne fournissait rien. C'était une donnée INVENTÉE
        //       présentée comme une observation, et elle alimentait le critère
        //       de progression (`scoreProgression`, ratio gains 12 mois /
        //       gains carrière). Le fallback est SUPPRIMÉ.
        //
        //    ⚠️ DISTINCTION ABSENT / ZÉRO AUTHENTIQUE (§9, D-10) :
        //       `gainsDernierAnDisponible` porte cette distinction. Un zéro
        //       fourni par l'API est un zéro AUTHENTIQUE : il est conservé tel
        //       quel et n'est pas remplacé. Une absence n'est pas un zéro : le
        //       critère garde alors son comportement neutre existant
        //       (`scoreProgression` n'applique pas le bloc ratio, la formule
        //       n'est pas touchée).
        //
        //    ⚠️ AUCUNE FORMULE MODIFIÉE (§3) : seule la FABRICATION de la
        //       donnée d'entrée disparaît. Le calcul de `scoreProgression`
        //       reste identique, il reçoit simplement une entrée honnête.
        //
        //    ⚠️ ANNÉE CIVILE ≠ 12 DERNIERS MOIS (D-10) : `gainsSaison` est la
        //       seule grandeur réellement fournie par le PMU. On ne la
        //       présente pas comme « 12 derniers mois » : le champ
        //       `gainsDernierAnSource` conserve la provenance exacte, ce qui
        //       rend la limite visible au lieu de la masquer.
        int gainsDernierAn = 0;
        bool gainsDernierAnDisponible = false;
        String gainsDernierAnSource = 'absent';
        final gainsMap = pm['gainsParticipant'];
        if (gainsMap is Map) {
          final gainsSaison =
              (gainsMap['gainsSaison'] as num?)?.toDouble() ?? 0.0;
          final gainsAnnee =
              (gainsMap['gainsAnnee'] as num?)?.toDouble() ?? 0.0;
          if (gainsSaison > 0 || gainsAnnee > 0) {
            final raw = gainsSaison > 0 ? gainsSaison : gainsAnnee;
            // Convertir centimes → euros si nécessaire
            gainsDernierAn = (raw > 10000 ? raw / 100.0 : raw).round();
            gainsDernierAnDisponible = true;
            gainsDernierAnSource =
                gainsSaison > 0 ? 'pmu_gainsSaison' : 'pmu_gainsAnnee';
          }
        }
        // Aucun fallback : une absence reste une absence.

        // ═══════════════════════════════════════════════════════════════
        //  ★ DÉFAUT CORRIGÉ — LE STATUT HORS COURSE ÉTAIT JETÉ.
        //
        //  `ZtPartant.statutPmu` existe (`zt_models.dart:170`, défaut
        //  `'PARTANT'`, lu par `estHorsCourse`) et ce parseur ne le posait
        //  JAMAIS : tous les partants arrivaient avec le défaut. Un cheval
        //  publié `DISQUALIFIE` (ou `ARRETE`, `TOMBE`, …) restait donc
        //  `estHorsCourse == false` en RAM. C'est la cause du défaut mesuré
        //  par la sonde `zz_sonde_dq_dans_recalcul` (statuts observés
        //  `[PARTANT, PARTANT, PARTANT]` pour un cheval disqualifié).
        //
        //  ── CE QUI EST TRANSMIS, ET RIEN DE PLUS ───────────────────────
        //    Le statut BRUT est conservé tel quel quand il fait partie de la
        //    table FERMÉE des statuts « hors course » que `estHorsCourse`
        //    reconnaît déjà ; sinon la valeur par défaut `'PARTANT'` reste
        //    inchangée. Aucune table nouvelle, aucune normalisation nouvelle :
        //    le champ porte la valeur que le modèle déclarait attendre.
        //
        //  ⚠️ POURQUOI NE PAS TRANSMETTRE TOUT STATUT BRUT : les libellés
        //     d'administration (`DECLARE_PARTANT`, `PROGRAMME`, …) ne sont pas
        //     des états de course. Les verser dans `statutPmu` ferait de
        //     `statutPmu != 'PARTANT'` (lu par la surveillance ELO) un
        //     « non-partant » par défaut — une exclusion inventée. Seuls les
        //     états réellement hors course sont transportés.
        //
        //  ⚠️ NON-PARTANT : le filtre ci-dessus (`== 'NON_PARTANT' ⇒ continue`)
        //     reste en place, inchangé. Le comportement « un NON_PARTANT n'est
        //     plus dans `partants` » est celui que mesurent les témoins
        //     existants (A52-5b, A48-T) : il n'est pas touché.
        // ═══════════════════════════════════════════════════════════════
        final String statutBrut =
            (pm['statut'] as String? ?? '').trim().toUpperCase();
        const Set<String> statutsHorsCourse = <String>{
          'DISQUALIFIE', 'DISQUALIFIED', 'NON_PARTANT', 'ARRETE', 'TOMBE',
          'ABANDONNE', 'DISTANCE', 'RETRAIT',
        };
        final String statutPmu =
            statutsHorsCourse.contains(statutBrut) ? statutBrut : 'PARTANT';

        partants.add(ZtPartant(
          numero: (pm['numPmu'] ?? pm['numero'] ?? 0).toString(),
          nom: pm['nom'] as String? ?? '',
          driver: driverNom,
          entraineur: entraineurNom,
          proprietaire: pm['proprietaire'] as String? ?? '',
          gains: gainsCarriere > 0 ? '${gainsCarriere.round()}' : '',
          record: recordStr,
          musique: musiqueGlobale,
          cote: coteVal > 0 ? coteVal.toStringAsFixed(1) : '',
          statutPmu: statutPmu,
          // ★ RM-05-a1 : état observable (aucun consommateur existant ne
          //   le lit ; la formule et `_scoreCote` sont inchangés).
          coteAdmissibilite: coteAdm,
          coteProvenance: coteProv,
          ageSexe: '$sexe$age',
          poids: poidsKg,
          placeDepartInt: placeDepart,
          joursRepos: joursRepos,
          musiqueDistanceSpecifique: musiqueDistSpe,
          statsJockeyCsv: statsJockeyCsv,
          statsHippodromeCsv: statsHippoCsv,
          statsTerrainCsv: statsTerrainCsv, // ★ v9.0
          statsEntraineurCsv: statsEntraineurCsv,
          gainsDernierAn: gainsDernierAn, // ★ v9.0
          gainsDernierAnDisponible: gainsDernierAnDisponible, // D-10
          gainsDernierAnSource: gainsDernierAnSource, // D-10
          // ★ IDENTITÉ TRANSMISE (D-11) — le PMU publie `idCheval` sur 100 %
          //   des partants mesurés (471/471), valeur exactement
          //   `'<nom>-<mère>-<père>'`. Cette donnée était JETÉE ici : le
          //   moteur IA ne recevait aucun identifiant de cheval.
          //
          //   Le niveau est calculé par le mécanisme VALIDÉ
          //   (`identiteFournisseur`), jamais par une règle locale. Aucune
          //   fusion n'est opérée : on transporte l'identité, on ne joint pas.
          idFournisseur: (pm['idCheval'] as String? ?? '').trim(),
          niveauIdentite: (pm['idCheval'] as String? ?? '').trim().isNotEmpty
              ? 'fournisseur'
              : 'provisoire',
        ));
      }

      partants.sort((a, b) {
        final na = int.tryParse(a.numero) ?? 99;
        final nb = int.tryParse(b.numero) ?? 99;
        return na.compareTo(nb);
      });

      // ★ CHANTIER ALIMENTATION — CONSERVATION DATÉE DES ASSOCIATIONS
      //   « CHEVAL → ENTRAÎNEUR ».
      //
      //   ⚠️ DÉFAUT MESURÉ : `statsEntraineurCsv` n'avait AUCUN producteur
      //      (score `entraineur` = 50.00 sur 452 / 452 partants, écart-type
      //      0.0000, une seule valeur distincte). La reconstruction rétroactive
      //      est IMPOSSIBLE : `nomEntraineur` est absent des 1 938 courses
      //      passées (0,0 %), tandis que l'entraîneur ACTUEL est publié à
      //      100 % (471/471).
      //
      //   ⚠️ CE QUI EST FAIT : on conserve l'association OBSERVÉE, à la date de
      //      SA course. L'historique par entraîneur se construit course après
      //      course. On ne réattribue JAMAIS les anciennes performances d'un
      //      cheval à son entraîneur actuel.
      //
      //   ⚠️ NON BLOQUANT ET IDEMPOTENT : toute erreur SQLite est absorbée, et
      //      le dépôt ignore une empreinte déjà connue.
      // ★ PRODUCTEUR D'IDENTITÉ ET D'ENTITÉS (D-11).
      //
      //   DÉFAUT MESURÉ (rapport §A.3) : `upsertCheval`, `ajouterAlias` et
      //   `upsertEntiteNommee` avaient ZÉRO appelant dans `lib/`. Les tables
      //   `chevaux`, `chevaux_alias` et `entites_nommees` restaient donc vides,
      //   et la résolution d'identité de D-11 n'existait qu'à l'état de code.
      //
      //   Ce raccordement alimente les trois tables avec les données
      //   AUTHENTIQUES de la course : identifiant fournisseur, nom, graphie,
      //   rôle de chaque personne et hippodrome. Aucune fusion n'est faite :
      //   le niveau d'identité est celui que les données permettent.
      unawaited(_persisterIdentites(
          partants, discipline, hippodromeLocal));

      unawaited(_persisterAssociationsEntraineur(
        dateStr,
        numR,
        numC,
        associationsEntr,
        nomPourNumero: <String, String>{
          for (final ZtPartant p in partants) p.numero: p.nom,
        },
        idPourNumero: <String, String>{
          for (final ZtPartant p in partants) p.numero: p.idFournisseur,
        },
        discipline: discipline,
      ));

      return partants;
    } catch (e) {
      if (kDebugMode) debugPrint('PMU partants R${numR}C$numC erreur: $e');
      return [];
    }
  }

  // ──────────────────────────────────────────────────────────────────
  // CHARGER LES PARTANTS D'UNE ZtCourse (méthode publique) — ★ v91
  // Utilisée par BetBottomSheet quand les partants ne sont pas chargés
  // ──────────────────────────────────────────────────────────────────
  static Future<List<ZtPartant>> chargerPartantsCourse(
      ZtCourse course, ZtReunion reunion) async {
    // Extraire numR depuis le code de réunion (ex: "R3" → 3)
    final numR = int.tryParse(reunion.code.replaceAll('R', '')) ?? 0;
    final numC = course.numCourse;
    // ★ BLOC 3 / LOT 2 — §4 A47 : LE JOUR DE L'ACQUISITION EST CELUI DE LA
    //   COURSE, JAMAIS CELUI DU TÉLÉPHONE QUAND IL EST ÉTABLI.
    //
    //   DÉFAUT MESURÉ (contre-épreuve `bloc3_lot2_a47_charger_partants_jour_test`,
    //   A47-P2 / A47-P3) : `course.dateStr` vide ⇒ `_todayStr()`. [MESURÉ] le
    //   27/12, pour une course du 24/12 dont le jour était établi par sa
    //   RÉUNION (`reunion.dateStr`) ou par son INSTANT DE DÉPART publié
    //   (`departEpochMs`), l'acquisition partait sur
    //   `/programme/27122026/R1/C1/participants` — les partants d'une AUTRE
    //   journée. Deux sources fiables étaient ignorées au profit du jour
    //   courant.
    //
    //   ORDRE DE RÉSOLUTION (aucune date inventée, aucune secondaire ajoutée) :
    //     1. `course.dateStr` — le jour porté par la course ;
    //     2. `reunion.dateStr` — le jour porté par SA réunion ;
    //     3. sinon : AUCUNE IDENTITÉ DE JOUR ÉTABLIE ⇒ AUCUNE ACQUISITION.
    //
    //   FRONTIÈRE N° 1 — PROGRAMME DE J, DÉPART RÉEL À J+1 APRÈS MINUIT :
    //   le jour du PROGRAMME (`dateStr`) prime toujours. Le jour civil de
    //   l'instant de départ n'est PAS le jour du programme ; il ne doit donc
    //   jamais servir à choisir l'identité de l'acquisition. Témoin A47-P5.
    //
    //   FRONTIÈRE N° 2 — TOUTE DATE INCONNUE : l'ancien repli `_todayStr()`
    //   attribuait au jour COURANT les partants d'une course historique non
    //   identifiée. [MESURÉ] contre-épreuve A47-P4 : `/programme/27122026/...`
    //   partait pour une course dont AUCUNE date n'était connue. Une date
    //   SUPPOSÉE n'est pas une identité démontrée : on ne rapporte donc plus
    //   « aucun partant » comme une réponse — on rend une liste VIDE, sans
    //   aucune requête réseau. Motif identique à A47-I3 / A-3 : « ne rien
    //   écrire plutôt que d'inventer ».
    //
    //   Non-régression du chemin d'ouverture directe : une fiche course
    //   construite en production porte TOUJOURS `dateStr` (programme chargé,
    //   `ZtReunion.fromJson` propage la date, coordonnateur date ses courses) ;
    //   le seul cas où elle est vide est précisément une identité perdue.
    String jourValide(String brut) =>
        estDateCourseCalendaireValide(brut) ? brut : '';

    String dateStr = jourValide(course.dateStr);
    if (dateStr.isEmpty) dateStr = jourValide(reunion.dateStr);
    if (dateStr.isEmpty) {
      if (kDebugMode) {
        debugPrint('[ZoneTurf][A47] partants NON ACQUIS — identité de jour '
            'indéterminée : R$numR/C$numC (dateStr="${course.dateStr}", '
            'reunion.dateStr="${reunion.dateStr}") — aucune date supposée');
      }
      return [];
    }
    final partants =
        await _chargerPartants(dateStr, numR, numC, course.heureDateTime,
            discipline: course.type,
            // ★ RM-05b : l'instant publié par la source, ou `null` s'il
            //   n'est pas connu. `departEpochMs` est la MÊME valeur que
            //   celle écrite par `chargerProgramme` (l. 715).
            instantDepartReel: course.departEpochMs != null
                ? DateTime.fromMillisecondsSinceEpoch(course.departEpochMs!)
                    .toUtc()
                : null,
            // ★ AUDIT 24/12/2026 — CONSTAT A15 : ce chemin (fiche course
            //   ouverte tardivement) ne renseignait AUCUN des deux champs
            //   statiques : il consommait donc l'hippodrome et la distance de
            //   la DERNIÈRE réunion chargée par `chargerProgramme`, ou `''` et
            //   `0` si aucune. Le contexte vient désormais de la course et de
            //   sa réunion, portées par les objets reçus.
            hippodromeCourse: reunion.lieu,
            distanceCourse: int.tryParse(
                    course.distance.replaceAll(RegExp(r'[^0-9]'), '')) ??
                0);
    // Appliquer les scores IA
    if (partants.isNotEmpty) {
      // ★ CHANTIER 63 — RECONSTRUCTION REMPLACÉE PAR `copyWith`.
      //
      //   MÊME DÉFAUT QUE `_appliquerScoresIA` : la copie manuelle omettait
      //   `isQuarte`, `isClassiqueSansMultiple` et `arriveeDefinitive`. Cette
      //   course temporaire sert à CALCULER les scores, mais elle porte aussi
      //   les drapeaux PMU que les scores ne remplacent pas. La copie ne
      //   modifie donc que `partants` et `dateStr` (date effective du
      //   chargement, qui peut différer de celle de l'objet d'origine).
      final courseTmp = course.copyWith(partants: partants, dateStr: dateStr);
      // ★ A53 (arbitrage) — LE MOTEUR NE REÇOIT QUE LES CHEVAUX ACTIFS.
      //
      //   DÉFAUT MESURÉ (contrôle indépendant, 48ccdb4) : `analyserCourse` était
      //   appelée avec la course ENTIÈRE, chevaux hors course compris. Or
      //   `_normaliserScores` prend le min et le max de TOUS les chevaux reçus :
      //   un disqualifié faussait donc les scores des autres, et recevait
      //   lui-même un rang IA. Retirer le cheval après le calcul n'aurait pas
      //   suffi — il faut l'exclure AVANT les 19 critères.
      //
      //   ⚠️ `courseTmp` (donc `partants` publiés) reste INTACT : c'est la
      //      copie de travail `courseAnalyseIA` qui est transmise au moteur.
      final avecIA = IaPronosticEngine.analyserCourse(courseTmp.courseAnalyseIA);
      // ══════════════════════════════════════════════════════════════════════
      //  ★ CHANTIER 56 / LOT 2 / É5 — RACCORDEMENT 1 (SITE 2 : OUVERTURE TARDIVE)
      //
      //  Deuxième chemin de production du PREMIER pronostic : la fiche course
      //  ouverte directement (bet_bottom_sheet), sans passage par le
      //  chargement complet du programme. C'est typiquement le cas « première
      //  ouverture après T−10 mais avant le départ » que le §2 impose de
      //  couvrir : sans ce site, une telle course n'aurait AUCUN instantané.
      //
      //  L'appel ci-dessus est INCHANGÉ et `avecIA` reste le retour de la
      //  méthode. L'identité employée est celle de `courseTmp` — les données
      //  RÉELLEMENT soumises au moteur (partants chargés, date effective) —
      //  et non celles de l'objet `course` d'origine : capturer sous une
      //  identité qui ne correspond pas aux données utilisées produirait un
      //  instantané dont l'empreinte serait fausse.
      //
      //  ⚠️ `unawaited` : même contrat de non-ingérence que le site 1. Le
      //     retour de `chargerPartantsCourse` n'attend pas l'écriture ; une
      //     capture impossible ne peut pas empêcher l'affichage des partants.
      //
      //  ★ ARB-53 / §3.A — la capture est NOMMÉE et transmise au coordinateur,
      //    qui n'agit qu'après confirmation effective de la référence.
      final Future<ResultatRaccordementT0> captureT0 =
          RaccordementCycleT0.production()
              .capturerSiAbsent(courseTmp.courseAnalyseIA,
                  partantsProduits: avecIA);
      unawaited(CoordinateurRapprochementPmu()
          .apresCaptureT0(capture: captureT0, course: courseTmp.courseAnalyseIA));
      // ★ A53 (arbitrage) — FUSION : liste officielle reconstituée, les
      //   chevaux hors course conservés tels que publiés (aucun rang IA).
      return ZtCourse.fusionnerOfficielsEtClassement(
        officiels: partants,
        actifsClasses: avecIA,
      );
    }
    return partants;
  }

  // ──────────────────────────────────────────────────────────────────
  // ★ v9.0 — NORMALISATION DU TERRAIN PMU
  // Convertit les libellés terrain de l'API PMU en clés normalisées
  // ──────────────────────────────────────────────────────────────────
  static String _normaliserTerrainPmu(String terrain) {
    final t = terrain.toLowerCase().replaceAll('_', ' ').trim();
    if (t.contains('tres lourd') ||
        t.contains('très lourd') ||
        t.contains('very') ||
        t == 'tl') {
      return 'tres_lourd';
    }
    if (t.contains('lourd') || t == 'l') return 'lourd';
    if (t.contains('souple') || t.contains('soft') || t == 's') return 'souple';
    if (t.contains('bon') || t.contains('good') || t == 'b') return 'bon';
    if (t.contains('sable') || t.contains('sand')) return 'sable';
    // ★ CHANTIER ALIMENTATION — « PSF Standard » N'EST PLUS CONVERTI EN « bon ».
    //   ⚠️ DÉFAUT MESURÉ : la branche `standard`/`normal` ci-dessous assimilait
    //      une PISTE SYNTHÉTIQUE à un TERRAIN NATUREL « bon ». C'est la
    //      correspondance arbitraire que le §11 proscrit, et elle produisait une
    //      clé (`bon`) que l'historique n'employait pas pour cette valeur
    //      (`psf_standard`) : le critère terrain ne pouvait donc jamais
    //      s'apparier sur cette condition. La clé est désormais conservée telle
    //      quelle (`psf_standard`), identique à celle du stockage.
    if (t.contains('psf')) return t.replaceAll(' ', '_');
    if (t.contains('piste') || t.contains('all weather')) return 'sable';
    return t.replaceAll(' ', '_');
  }

  // ──────────────────────────────────────────────────────────────────
  // ★ CORRECTION BL3-A23 — PISTE RÉELLE depuis le JSON PMU
  //
  // Producteur corrigé : le champ `piste` de `ZtCourse` valait le littéral
  // `'Pelouse'` pour 100 % des courses.
  //
  // Consommateur : `ZtPartant.scoreTerrain(course.piste)`
  // (`zt_models.dart:549-575`), qui normalise via `_normaliserTerrain` puis
  // compare aux clés de `statsTerrainCsv` produites par `_normaliserTerrainPmu`
  // ci-dessus. Les deux tables rendent `tres_lourd / lourd / souple / bon /
  // sable` — JAMAIS `'pelouse'`. Toute comparaison échouait donc et le critère
  // Terrain (poids `terrain: 0.05`) restait à 50.0.
  //
  // ORDRE DE PRIORITÉ DES SOURCES, dans cet ordre exact :
  //   1. `penetrometre.intitule`  — l'état du terrain MESURÉ le jour J
  //      (« Bon », « Souple », « Collant », « PSF STANDARD », « Très lourd »…).
  //      C'est la source la plus précise : elle décrit l'état réel, pas la
  //      nature du sol.
  //   2. `typePiste`  — la nature du sol (« HERBE », « GAZON », « POUZZOLANE »).
  //      Moins précis (l'herbe peut être bonne ou lourde) mais réel.
  //   3. Chaîne VIDE si aucune des deux n'est exploitable.
  //
  // ⚠️ AUCUN REPLI FICTIF. La chaîne vide est le signal EXPRES attendu par
  //    `scoreTerrain` (`if (statsTerrainCsv.isEmpty || terrainCourse.isEmpty)
  //    return 50.0;`), donc « donnée absente ⇒ neutre », et non « donnée
  //    absente ⇒ Pelouse ». Aucun `'Pelouse'`, aucun `'bon'` par défaut.
  //
  // ⚠️ `typePiste` brut NE PEUT PAS être renvoyé tel quel : `'HERBE'` ou
  //    `'GAZON'` ne sont pas des clés du barème. Ils passent donc par
  //    `_normaliserTerrainPmu`, la MÊME fonction que celle qui produit
  //    `statsTerrainCsv` — donc même vocabulaire, aucune troisième table.
  //
  //    MESURE sur cette fonction : `'HERBE'` → `'herbe'`, `'GAZON'` →
  //    `'gazon'`, `'POUZZOLANE'` → `'pouzzolane'`. AUCUN de ces trois
  //    libellés n'est une clé du barème (`bon`/`souple`/`lourd`/`tres_lourd`/
  //    `sable`), donc `scoreTerrain` rendra 50.0 pour eux : le critère reste
  //    neutre quand seule la NATURE DU SOL est connue et non son ÉTAT.
  //    C'est le comportement honnête — on transmet la donnée réelle plutôt
  //    que de la convertir en une catégorie inventée. L'état mesuré
  //    (`penetrometre.intitule`), lui, donne 'bon' / 'souple' / 'lourd' /
  //    'tres_lourd' / 'collant' et active réellement le critère.
  //    Aucun repli fictif, aucune troisième table de correspondance.
  @visibleForTesting
  static String pisteDepuisJsonPmu(Map<String, dynamic> courseJson) =>
      _pisteDepuisJsonPmu(courseJson);

  static String _pisteDepuisJsonPmu(Map<String, dynamic> c) {
    // 1. État mesuré du terrain le plus proche de l'heure de départ.
    final penetro = c['penetrometre'];
    if (penetro is Map) {
      final intitule = penetro['intitule'];
      if (intitule is String && intitule.trim().isNotEmpty) {
        final norm = _normaliserTerrainPmu(intitule);
        if (norm.isNotEmpty) return norm;
      }
    }
    // 2. Nature du sol.
    final typePiste = c['typePiste'];
    if (typePiste is String && typePiste.trim().isNotEmpty) {
      final norm = _normaliserTerrainPmu(typePiste);
      if (norm.isNotEmpty) return norm;
    }
    // 3. Absence réelle de donnée : neutre explicite, jamais « Pelouse ».
    return '';
  }

  // ──────────────────────────────────────────────────────────────────
  // ★ CORRECTION BL3-A24 — CATÉGORIE RÉELLE depuis le JSON PMU
  //
  // Producteur corrigé : le champ `categorie` de `ZtCourse` valait le littéral
  // vide `''` pour 100 % des courses.
  //
  // Consommateur : `IaPronosticEngine._scoreDisciplineCompatibilite`
  // (`ia_pronostic_engine.dart:381-392`), qui teste par sous-chaîne
  // `handicap`, `reclam`/`claim`, `condition`/`listed`/`groupe`/`group`.
  // Avec `''`, les TROIS branches étaient inatteignables par construction.
  //
  // SOURCE RÉELLE : `categorieParticularite` du JSON PMU. Valeurs RE-MESURÉES
  // par `grep -rho '"categorieParticularite"' test/fixtures/ | sort | uniq -c`
  // sur l'ENSEMBLE des fixtures du dépôt — 316 occurrences, 24 valeurs
  // distinctes :
  //   'COURSE_A_CONDITIONS' (80), 'INCONNU' (54), 'HANDICAP' (40),
  //   'AUTOSTART' (39), 'HANDICAP_DIVISE' (17), 'NATIONALE' (16),
  //   'INTERNATIONALE_AUTOSTART' (7), 'HANDICAP_DE_CATEGORIE' (7),
  //   'A_RECLAMER' (7), 'HANDICAP_CATEGORIE_DIVISE' (6), 'GROUPE_III' (5),
  //   'EUROPEENNE' (5), 'AMATEURS' (5), 'GROUPE_I' (4),
  //   'APPRENTIS_LADS_JOCKEYS_AUTOSTART' (4), 'APPRENTIS_LADS_JOCKEYS' (4),
  //   'AMATEURS_AUTOSTART' (4), 'INTERNATIONALE' (3), 'EUROPEENNE_AUTOSTART' (3),
  //   'COURSE_A_CONDITION_QUALIF_HP' (2), 'QUALIFICATION_ACCAF' (1),
  //   'HANDICAP_A_RECLAMER' (1), 'AMATEURS_PRIORITE_AUX_PROPRIETAIRES' (1),
  //   'AMATEURS_NATIONALE' (1).
  //   ⚠️ Une version antérieure de ce commentaire annonçait « 224 courses » :
  //      c'était FAUX (mesure incomplète). Corrigé ici, sans changement de code.
  //
  // ⚠️ `'INCONNU'` EST UNE VALEUR DE SENTINELLE DE L'API, PAS UNE CATÉGORIE.
  //    Elle est convertie en chaîne vide pour que les trois branches du
  //    consommateur restent inactives : on n'applique jamais une modulation
  //    Handicap/Réclamer à une course dont la catégorie est inconnue.
  //    C'est la même règle que pour `piste` : absence ⇒ neutre, jamais
  //    une catégorie inventée.
  //
  // ⚠️ LA VALEUR EST RENVOYÉE EN MINUSCULES, conventions attendues par le
  //    consommateur (`cat.contains('handicap')`). Aucune modulation, aucun
  //    coefficient n'est modifié : ×0,92 / ×0,88 / ×1,06 restent intacts.
  @visibleForTesting
  static String categorieDepuisJsonPmu(Map<String, dynamic> courseJson) =>
      _categorieDepuisJsonPmu(courseJson);

  static String _categorieDepuisJsonPmu(Map<String, dynamic> c) {
    final raw = c['categorieParticularite'];
    if (raw is! String) return '';
    final t = raw.trim().toLowerCase();
    // Sentinelles d'absence de l'API : aucune information exploitable.
    if (t.isEmpty || t == 'inconnu' || t == 'inconnue') return '';
    return t;
  }

  // ──────────────────────────────────────────────────────────────────
  // STATS HIPPODROME depuis musique PMU
  // Analyse les lettres de piste dans la musique globale
  // Format musique PMU : "1a" = attelé, "1m" = monté, "1h" = Vincennes,
  //                       "1p" = province, "2e" = étranger
  // Retourne : "nbCourses|nbVictoires|nbTop3" (CSV)
  // Si pas assez de données : "" (chaîne vide → score neutre 50)
  // ──────────────────────────────────────────────────────────────────
  // ══════════════════════════════════════════════════════════════════════
  //  ⛔ `_statsHippoDepuisMusique` — DÉSARMÉE, CONSERVÉE POUR TRAÇABILITÉ
  // ══════════════════════════════════════════════════════════════════════
  //
  //  CETTE FONCTION N'EST PLUS APPELÉE (mesuré : 0 appelant dans `lib/`).
  //
  //  POURQUOI ELLE EST CONSERVÉE PLUTÔT QUE SUPPRIMÉE
  //    Elle reposait sur une prémisse FAUSSE, mesurée comme telle : compter
  //    les LETTRES de la musique comme des identifiants d'HIPPODROMES.
  //
  //    La musique PMU code la DISCIPLINE, pas le lieu. Preuve mesurée à
  //    Lignières R2, où plat et obstacle se courent sur le MÊME hippodrome :
  //      • musique côté PLAT     → {'p': 27}
  //      • musique côté OBSTACLE → {'s': 55, 'h': 17, 'c': 7}
  //    Si 'p', 's', 'h', 'c' étaient des hippodromes, la même réunion
  //    désignerait quatre lieux différents : c'est absurde.
  //
  //    Le commentaire d'origine du code affirmait « 'h' = Vincennes,
  //    'p' = province » : cette affirmation est factuellement fausse.
  //
  //  ⚠️ La fonction est conservée pour que la démonstration du défaut reste
  //     lisible dans le code, mais elle n'alimente plus AUCUN champ.
  //     La source authentique est `coursesCourues[].hippodrome` (100 % de
  //     présence mesurée), exploitée par `_statsHippoDepuisHistorique`.
  //
  //  ⚠️ NE PAS LA REBRANCHER.
  // ignore: unused_element
  static String _statsHippoDepuisMusique(String musique) {
    if (musique.isEmpty) return '';

    // Regex : capture token "positionLETTRE" ex: 1a, 2h, 3p, Ah, Dp
    final tokenRegex =
        RegExp(r'(\d+|[ADdQq])([ahmpetsr])', caseSensitive: false);
    final matches = tokenRegex.allMatches(musique);

    int nbCourses = 0;
    int nbVict = 0;
    int nbTop3 = 0;

    for (final m in matches) {
      final posStr = m.group(1) ?? '';
      // Ignorer abandons/disqualifications (A, D, Q)
      if (RegExp(r'[ADdQq]', caseSensitive: false).hasMatch(posStr)) continue;

      final pos = int.tryParse(posStr);
      if (pos == null) continue;

      nbCourses++;
      if (pos == 1) nbVict++;
      if (pos <= 3) nbTop3++;
    }

    // Minimum 3 courses pour avoir des stats significatives
    if (nbCourses < 3) return '';

    return '$nbCourses|$nbVict|$nbTop3';
  }

  // ──────────────────────────────────────────────────────────────────
  // HEURISTIQUE JOCKEY — Estimation du taux de victoire
  // Base de données des jockeys/drivers français les plus actifs
  // Format retourné : "nom|%victoire|%place"
  // ──────────────────────────────────────────────────────────────────
  // ══════════════════════════════════════════════════════════════════════
  //  ⛔ `_heuristiqueJockey` — DÉSARMÉE, CONSERVÉE POUR TRAÇABILITÉ
  // ══════════════════════════════════════════════════════════════════════
  //
  //  CETTE FONCTION N'EST PLUS APPELÉE (mesuré : 0 appelant dans `lib/`).
  //
  //  POURQUOI ELLE EST CONSERVÉE PLUTÔT QUE SUPPRIMÉE
  //    Le §9 du mandat interdit de présenter des pourcentages sans source
  //    vérifiable comme des statistiques réelles. La fonction fabriquait
  //    exactement cela :
  //      • un en-tête affirmant « Source : statistiques PMU saisons 2022-2024 »
  //        alors qu'aucune source de ce type n'existe dans l'API ni dans le
  //        dépôt (mesuré : `/jockeys` → HTTP 420, `/entraineurs` → HTTP 400,
  //        `/statistiques/*` → HTTP 420) ;
  //      • pour tout nom absent de ses deux tables, un retour littéral
  //        `'$nom|9|28'`, soit 9 % de victoires et 28 % de places INVENTÉS.
  //
  //    La supprimer effacerait la preuve du défaut. La laisser branchée
  //    perpétuerait une donnée fabriquée. Elle est donc CONSERVÉE mais
  //    CÂBLÉE À RIEN : le code qui l'appelait renvoie désormais la chaîne
  //    vide, ce qui rend `scoreJockey` neutre à 50.0 et l'annonce comme
  //    non alimenté.
  //
  //  ⚠️ NE PAS LA REBRANCHER. Si une source authentique de statistiques
  //     jockey devient disponible, elle doit être lue depuis cette source et
  //     non depuis cette table.
  // ignore: unused_element
  static String _heuristiqueJockey(String nom) {
    final nomUpper = nom.toUpperCase();

    // ═══════════════════════════════════════════════════════════════
    // BASE DE DONNÉES ÉLARGIE — Jockeys galop français
    // Format : 'NOM' → '%victoire|%placé top3'
    // Source : statistiques PMU saisons 2022-2024
    // ═══════════════════════════════════════════════════════════════
    const jockeysGalop = {
      // Elite internationale
      'GUYON': '18|48', 'SOUMILLON': '20|51', 'LEMAIRE': '22|53',
      'BOUDOT': '21|50', 'DEMURO': '16|44', 'PESLIER': '15|42',
      // Très bons jockeys
      'BENOIST': '14|40', 'PASQUIER': '13|39', 'MENDIZABAL': '14|41',
      'MOSSE': '15|43', 'THULLIEZ': '12|37', 'ABRIVARD': '13|38',
      'VELON': '12|36', 'CRASTUS': '12|37', 'FOULON': '12|36',
      // Réguliers
      'BERTRAS': '11|35', 'BLONDEL': '13|38', 'CHARRON': '10|33',
      'ROCHARD': '11|34', 'STASSE': '10|32', 'DOUMEN': '11|35',
      'BACHELOT': '11|34', 'LECOEUVRE': '12|36', 'HAMELIN': '11|35',
      'VERON': '12|37', 'LEFEBVRE': '11|35', 'TRULLIER': '11|34',
      'GRANDIN': '10|33', 'BOISSEAU': '10|32', 'JUSTUM': '10|32',
      'FAVRIAUX': '11|34', 'CLAUDIC': '10|33', 'MARIEN': '10|32',
      'SANTIAGO': '10|33', 'BAZIRE': '12|36', 'BOUTIN': '11|35',
      'WEISSMEIER': '10|33', 'MADAMET': '11|34', 'MEURY': '10|32',
    };

    // ═══════════════════════════════════════════════════════════════
    // BASE DE DONNÉES ÉLARGIE — Drivers trot français
    // ═══════════════════════════════════════════════════════════════
    const driversTrot = {
      // Elite trot
      'NIVARD': '20|52', 'JOSSELIN': '17|46', 'RAFFIN': '16|44',
      'MOTTIER': '15|43', 'BEKAERT': '14|41',
      // Très bons drivers
      'BIGEON': '12|37', 'VERROKEN': '13|38', 'BOURASSIN': '11|34',
      'MASSETEAU': '13|39', 'PLOQUIN': '11|35', 'BAUDOUIN': '12|36',
      'GALLIER': '11|34', 'ABRIVARD': '14|40', 'OUVRIE': '13|38',
      // Réguliers
      'LAGADEUC': '11|35', 'HENRY': '11|34', 'DEVRED': '10|33',
      'COUDRAY': '10|33', 'LERAY': '10|32', 'BREUIL': '10|32',
      'SENET': '11|34', 'POU': '10|33', 'BRIAND': '10|32',
      'MARTENS': '11|35', 'BARRIER': '10|33', 'PHILIPPE': '10|32',
    };

    for (final entry in jockeysGalop.entries) {
      if (nomUpper.contains(entry.key)) return '$nom|${entry.value}';
    }
    for (final entry in driversTrot.entries) {
      if (nomUpper.contains(entry.key)) return '$nom|${entry.value}';
    }
    // Valeur neutre si inconnu : % victoire estimé à 9%, place 28%
    // (légèrement sous la moyenne pour ne pas surestimer les inconnus)
    return '$nom|9|28';
  }

  // ──────────────────────────────────────────────────────────────────
  // FILTRE : hippodrome français (basé sur le libellé long PMU)
  // ──────────────────────────────────────────────────────────────────
  static bool _estHippodromeFrancais(String hippodromeLong) {
    // ★ Fix : filtrage par nom de pays (libelleLong avec pays)
    const foreignCountries = [
      ' P-B', ' GB', ' CHILI', ' USA', ' IRLANDE',
      ' BELGIQUE', ' ALLEMAGNE', ' ITALIE', ' ESPAGNE',
      ' SUEDE', ' DANEMARK', ' AUSTRALIE', ' JAPON',
      ' SUISSE', ' PORTUGAL', ' POLOGNE', ' HONGRIE',
      ' TCHEQUE', ' ARGENTINE', ' BRESIL', ' AFRIQUE DU SUD',
      ' EMIRATS', ' HONG KONG', ' SINGAPOUR', ' NOUVELLE-ZELANDE',
      ' CANADA', ' URUGUAY', ' CHINE',
      // Pays ajoutés ce matin
      ' MAROC', ' TUNISIE', ' ALGERIE', ' SENEGAL',
      ' TURQUIE', ' RUSSIE', ' UKRAINE', ' MEXIQUE',
      ' PEROU', ' VENEZUELA', ' COLOMBIE',
      // Abréviations courtes utilisées par l'API PMU
      ' ALL', // Allemagne (ex: GELSENKIRCHEN ALL, MUNICH-RIEM ALL)
      ' HK', // Hong Kong (ex: HAPPY VALLEY HK)
      ' ARG', // Argentine (ex: SAN ISIDRO ARG)
      ' ESP', // Espagne   (ex: SAN SEBASTIAN ESP)
    ];
    // ★ Fix : filtrage par nom d'hippodrome étranger connu
    // L'API PMU retourne parfois le nom sans le pays → on blackliste directement
    // ★ RM-02 (13/12/2026) : `CROISE LAROCHE` et `LE CROISE` RETIRÉS de la
    //   liste noire. Le PMU déclare `pays.code = FRA` (FRANCE) pour les 7
    //   réunions du Croisé-Laroche mesurées dans le corpus de recherche : cet
    //   hippodrome du Nord est français. L'écarter supprimait 54 courses
    //   réellement programmées. Preuve : docs/RECHERCHE_MATHEMATIQUE_CHANTIER56.md §14 (RM-02).
    const foreignTracks = [
      'PALERMO', // Argentine (Buenos Aires)
      'CASABLANCA', // Maroc
      'MEKNES', // Maroc
      'SOUSSE', // Tunisie
      'KSAR SAID', // Tunisie
      'DRAWBRIDGE', // USA
      'PARX', // USA
      'GULFSTREAM', // USA
      'SANTA ANITA', // USA
      'DEL MAR', // USA
      'CHURCHILL', // USA
      'BELMONT', // USA
      'SARATOGA', // USA
      'LEOPARDSTOWN', // Irlande
      'CURRAGH', // Irlande
      'DUNDALK', // Irlande
      'PUNCHESTOWN', // Irlande
      'NAAS', // Irlande
      'FAIRYHOUSE', // Irlande
      'GALWAY', // Irlande (hippodrome)
      'TIPPERARY', // Irlande
      'NAVAN', // Irlande
      'CORK', // Irlande (hippodrome)
      'GOODWOOD', // GB
      'NEWMARKET', // GB
      'ASCOT', // GB
      'NEWBURY', // GB
      'HAYDOCK', // GB
      'CHESTER', // GB
      'WOLVERHAMPTON', // GB
      'CHELTENHAM', // GB
      'SON PARDO', // Majorque/Espagne (ex: SON PARDO PALMA)
      'SOLVALLA', // Suède
      'JÄGERSRO', // Suède
      'ABY', // Suède
      'ROMME', // Suède
      'AXEVALLA', // Suède
      'BERGSAKER', // Norvège
      'BJERKE', // Norvège
      'MANTORP', // Suède
      'HAGMYREN', // Suède
      'UMAKER', // Suède
      'KALMAR', // Suède
      'GOTHENBURG', // Suède
      'GÖTEBORG', // Suède
      'STOCKHOLM', // Suède
      'ESKILSTUNA', // Suède
      // ★ RM-02 : `CAEN` RETIRÉ — le PMU déclare `pays.code = FRA` pour ses
      //   3 réunions (26 courses) du corpus. Hippodrome français.
    ];
    if (foreignCountries.any((m) => hippodromeLong.contains(m))) return false;
    if (foreignTracks.any((t) => hippodromeLong.contains(t))) return false;
    return true;
  }

  /// Convertit la discipline PMU en type lisible pour ZtCourse
  static String _pmuDisciplineToZt(String discipline) {
    switch (discipline.toUpperCase()) {
      case 'PLAT':
        return 'Plat';
      case 'HAIE':
      case 'HAIES':
        return 'Haies';
      case 'STEEPLECHASE':
      case 'STEEPLE':
        return 'Steeple Chase';
      case 'ATTELE':
      case 'TROT_ATTELE':
        return 'Attelé';
      case 'TROT_MONTE':
      case 'MONTE':
        return 'Monté';
      case 'CROSS':
        return 'Cross';
      default:
        return 'Plat';
    }
  }

  // Rétro-compat (conservé pour usage potentiel futur)
  // ignore: unused_element
  static bool _estReunionFrancaise(ZtReunion r) {
    final lieu = r.lieu.toUpperCase();
    const prefixesEtrangers = [
      'GB ',
      'USA ',
      'AUS ',
      'SAF ',
      'UAE ',
      'CHL ',
      'ARG ',
      'BEL ',
      'IRE ',
      'GER ',
      'ITA ',
      'ESP ',
      'POR ',
      'SWE ',
      'NOR ',
      'DEN ',
      'JPN ',
      'HKG ',
      'SGP ',
      'NZL ',
      'CAN ',
      'BRZ ',
      'URU ',
      'CHI ',
    ];
    for (final p in prefixesEtrangers) {
      if (lieu.startsWith(p)) return false;
    }
    return true;
  }

  // ──────────────────────────────────────────────────────────────────
  // APPLIQUER LES SCORES IA SUR TOUS LES PARTANTS
  // ──────────────────────────────────────────────────────────────────
  static List<ZtReunion> _appliquerScoresIA(List<ZtReunion> reunions) {
    return reunions.map((reunion) {
      final courses = reunion.courses.map((course) {
        if (course.partants.isNotEmpty) {
          // ★ A53 (arbitrage) — MÊME CORRECTION QUE LE SITE 1 : le moteur ne
          //   reçoit que la copie de travail `courseAnalyseIA` (chevaux actifs).
          //   `course` (liste officielle) n'est pas modifiée.
          final partantsAvecIA =
              IaPronosticEngine.analyserCourse(course.courseAnalyseIA);
          // ══════════════════════════════════════════════════════════════════
          //  ★ CHANTIER 56 / LOT 2 / É5 — RACCORDEMENT 1 (PREMIER PRONOSTIC)
          //
          //  L'appel ci-dessus est INCHANGÉ : c'est l'appelant historique, et
          //  `partantsAvecIA` reste exactement ce qu'il produisait.
          //
          //  Ce qui est AJOUTÉ ENSUITE : la capture T₀ de CE pronostic-là. On
          //  passe les partants RÉELLEMENT produits (`partantsAvecIA`) à
          //  `capturerSiAbsent`, qui construit l'instantané À PARTIR D'EUX —
          //  sans relancer d'analyse. L'instantané décrit donc ce que
          //  l'application affiche, et non une seconde exécution du moteur.
          //
          //  ⚠️ NON BLOQUANT ET SANS EFFET SUR LE RETOUR : `unawaited` place la
          //     capture hors du chemin critique du chargement du programme. Une
          //     panne de capture, un dépôt indisponible ou une identité
          //     indéterminable ne peuvent donc pas priver l'utilisateur de son
          //     programme ni de son pronostic — et la méthode ne lève jamais.
          //
          //  ⚠️ NE S'EXÉCUTE QUE SI LA CAPTURE EST ENCORE POSSIBLE : le
          //     raccordement refuse lui-même un départ non postérieur à
          //     l'instant de référence (aucun T₀ rétroactif). Ce contrôle est
          //     dans le service, pas ici : aucun second contrôle n'est dupliqué.
          //
          //  ★ ARB-53 / §3.A / §7 — ENCHAÎNEMENT EXPLICITE, PAS UNE SUPPOSITION
          //
          //    La `Future` de capture est désormais NOMMÉE puis transmise au
          //    coordinateur, qui n'agit qu'APRÈS sa résolution et seulement si
          //    le compte rendu CONFIRME une référence disponible (relue en
          //    base). Aucune hypothèse n'est faite sur l'achèvement.
          //
          //    ⚠️ Le `unawaited` est CONSERVÉ : la production historique ne
          //       bloque toujours pas, et un échec du coordinateur ne peut pas
          //       l'atteindre (`apresCaptureT0` ne lève jamais).
          final Future<ResultatRaccordementT0> captureT0 =
              RaccordementCycleT0.production()
                  .capturerSiAbsent(course.courseAnalyseIA,
                      partantsProduits: partantsAvecIA);
          unawaited(CoordinateurRapprochementPmu().apresCaptureT0(
              capture: captureT0, course: course.courseAnalyseIA));
          // ★ CHANTIER 63 — RECONSTRUCTION REMPLACÉE PAR `copyWith`.
          //
          //   DÉFAUT MESURÉ AVANT CORRECTION : cette reconstruction énumérait
          //   13 champs sur les 16 de `ZtCourse` et omettait `isQuarte`,
          //   `isClassiqueSansMultiple` et `arriveeDefinitive`. La course
          //   réinjectée dans le cache retombait donc sur `false`, `false`,
          //   `null` — valeurs par défaut du constructeur — alors que
          //   `cascadeRecommandation` lit `isQuarte` (l.320) et
          //   `isClassiqueSansMultiple` (l.364). Une course Quarté+ officielle
          //   mise en cache devenait indiscernable d'une course ordinaire, et
          //   la décision PMU pouvait changer sans qu'aucune donnée PMU n'ait
          //   changé.
          //
          //   Seul `partants` est modifié : c'est l'enrichissement des scores,
          //   l'unique objet de cette transformation. Tout le reste est
          //   conservé par construction.
          // ★ A53 (arbitrage) — FUSION : la liste OFFICIELLE est reconstituée.
          //   Les chevaux hors course sont conservés tels que publiés (statut
          //   intact, aucun rang ni score IA), les actifs reçoivent leurs
          //   nouveaux scores. Aucune suppression.
          return course.copyWith(
            partants: ZtCourse.fusionnerOfficielsEtClassement(
              officiels: course.partants,
              actifsClasses: partantsAvecIA,
            ),
          );
        }
        return course;
      }).toList();

      return ZtReunion(
        code: reunion.code,
        lieu: reunion.lieu,
        discipline: reunion.discipline,
        dateStr: reunion.dateStr,
        courses: courses,
      );
    }).toList();
  }

  // ──────────────────────────────────────────────────────────────────
  // CHARGER LES RÉSULTATS D'UNE COURSE TERMINÉE
  // Retourne la liste ordonnée des numéros arrivants (1er, 2ème, 3ème…)
  // Retourne null si la course n'est pas encore terminée ou API indispo
  // ──────────────────────────────────────────────────────────────────
  // ── Résultat étendu incluant les disqualifiés ───────────────────────────
  /// Lit le caractère définitif SANS RIEN SUPPOSER.
  ///
  /// Trois états, jamais deux :
  ///   • `false`  → l'API dit explicitement que l'arrivée n'est pas définitive ;
  ///   • `true`   → l'API dit explicitement qu'elle l'est ;
  ///   • `null`   → l'API ne le dit pas (clé absente, type inattendu).
  ///
  /// ⚠️ `statut` n'est volontairement PAS utilisé comme substitut : traduire un
  /// libellé en booléen serait exactement la décision métier inventée que ce
  /// lot s'interdit.
  static bool? _lireDrapeauDefinitif(Map<String, dynamic> data) {
    final direct = data['arriveeDefinitive'];
    if (direct is bool) return direct;
    final indirect = data['isArriveeDefinitive'];
    if (indirect is bool) return indirect;
    return null;
  }

  // ═══════════════════════════════════════════════════════════════════════
  //  ★ CORRECTION BLOC 1 — DÉFAUT D'ALIMENTATION DU DRAPEAU DÉFINITIF
  //
  //  DÉFAUT MESURÉ (et non supposé). Chaîne de preuve :
  //
  //   1. `chargerResultatsCourseComplet` appliquait `_lireDrapeauDefinitif`
  //      au corps de l'endpoint `/participants`.
  //   2. Réponse AUTHENTIQUE de cet endpoint, relevée le 25/11/2026 :
  //        GET .../programme/15112026/R01/C01/participants?specialisation=INTERNET
  //        → HTTP 200, 16 529 octets.
  //        Clés racine : ['participants', 'ecuries', 'spriteCasaques', 'cached'].
  //      Il n'y a NI `arriveeDefinitive` NI `isArriveeDefinitive` dans ce
  //      corps. `_lireDrapeauDefinitif` y rendait donc TOUJOURS `null`.
  //   3. `moteur_gain_pmu.dart` (`_blocEstDemontreComplet`) exige
  //      `etat.arriveeDefinitive == true` pour établir une perte.
  //   4. CONSÉQUENCE : par cette chaîne, une perte ne pouvait JAMAIS être
  //      établie, même sur une arrivée définitive et un bloc démontré complet.
  //
  //  LE DRAPEAU EXISTE AILLEURS, et c'est mesuré :
  //    GET .../programme/15112026/R01/C01?specialisation=INTERNET
  //      → HTTP 200. Clés racine : 71, dont
  //        `arriveeDefinitive`      = true
  //        `isArriveeDefinitive`    = true
  //        `statut`                 = 'ARRIVEE_DEFINITIVE_COMPLETE'
  //        `ordreArrivee`           = [[4],[6],[7],[9],[1],[3],[5]]
  //        `nombreDeclaresPartants` = 9
  //    Et sur les fixtures authentiques du dépôt
  //    (`test/fixtures/recherche_pmu/multi/prog_*.json`, 316 courses) :
  //        arriveeDefinitive → {True: 308, absent: 8}
  //
  //  CE QUE CETTE CORRECTION FAIT — et ne fait pas :
  //   • elle lit le drapeau là où le PMU le publie RÉELLEMENT ;
  //   • elle conserve `null` quand le PMU ne le dit pas (les 8/316 mesurés) :
  //     `null` n'est JAMAIS converti en `true` ni en `false` ;
  //   • elle n'invente aucune valeur depuis `statut` ;
  //   • elle ne touche NI le moteur (`moteur_gain_pmu.dart`), NI ses
  //     protections : la seule chose qui change est la DONNÉE fournie.
  //
  //  COÛT RÉSEAU — MESURÉ, ET VOLONTAIREMENT MINIMAL :
  //   • L'endpoint PAR COURSE `…/$dateStr/R$r/C$c` pèse 5 529 octets et porte
  //     `arriveeDefinitive` à sa racine. Il ne coûte donc qu'un petit GET, et
  //     seulement pour une course DÉJÀ TERMINÉE (l'appelant n'arrive ici
  //     qu'après avoir obtenu un classement).
  //   • Le programme du JOUR (≈ 400 Ko) n'est JAMAIS demandé pour ce drapeau.
  //   • Cache court (2 min) par course : un même écran qui résout plusieurs
  //     paris d'une même course ne relit qu'une fois.
  // ═══════════════════════════════════════════════════════════════════════

  /// Cache court du drapeau définitif, par identité de course.
  ///
  /// Volontairement SÉPARÉ de `_cache` (qui porte les listes de réunions) : la
  /// durée de validité n'a rien à voir, et un programme en cache ne doit pas
  /// faire croire que le drapeau d'une course a été relu.
  static final Map<String, ({bool? valeur, DateTime luLe})>
      _cacheDrapeauDefinitif = {};

  /// Durée de validité du drapeau. Courte : une arrivée provisoire doit pouvoir
  /// devenir définitive sans attendre 15 minutes.
  static const Duration _validiteDrapeauDefinitif = Duration(minutes: 2);

  /// Lit le caractère définitif sur l'endpoint PAR COURSE, là où le PMU le
  /// publie réellement.
  ///
  /// Résultat triple, et volontairement distingué :
  ///   • `sourceIndisponible == false` + `valeur == null`
  ///       → la source a RÉPONDU et ne publie pas le drapeau : le PMU est muet.
  ///         C'est une information, on ne la « complète » pas.
  ///   • `sourceIndisponible == false` + `valeur == true/false`
  ///       → le PMU l'affirme, on le transmet tel quel.
  ///   • `sourceIndisponible == true`
  ///       → on n'a pas pu joindre la source (HTTP ≠ 200, délai, exception).
  ///         On ne sait rien. Le cache local est alors consulté UNIQUEMENT pour
  ///         ne pas perdre un drapeau déjà mesuré — jamais pour en inventer un.
  ///
  /// On ne dérive JAMAIS le drapeau de `statut` : ce serait une décision métier
  /// inventée. Mesuré : `FIN_COURSE` existe (1 course sur 316 fixtures) à côté
  /// de `ARRIVEE_DEFINITIVE_COMPLETE` (93) ; les deux vocabulaires ne se
  /// traduisent pas l'un en l'autre.
  /// ★ CORRECTION BLOC 1 (validation financière) — CACHE DES ARRIVÉES
  ///   PROVISOIRES ET MUETTES, ET ACCÈS CONCURRENTS.
  ///
  /// DÉFAUT MESURÉ (test `8.1` puis `8.2` de
  /// `b1_fin_perimetre_financier_test.dart`, tous deux ROUGES) :
  ///   l'ancienne version mettait en cache TOUTE valeur lue, y compris
  ///   `false` (« arrivée provisoire ») et `null` (« le PMU ne le dit pas »),
  ///   pendant `_validiteDrapeauDefinitif` = 2 minutes. Conséquence : dès
  ///   qu'une course était vue provisoire, sa résolution financière restait
  ///   `nonDeterminee` pendant 2 minutes, MÊME si le PMU publiait l'arrivée
  ///   définitive entre-temps. C'est exactement ce que le mandat interdit :
  ///   « une indisponibilité temporaire de la source ne doit pas bloquer
  ///   définitivement la résolution ».
  ///
  /// RÈGLE CORRIGÉE — asymétrie justifiée par la nature de l'information :
  ///   • `true`  est STABLE : une arrivée définitive ne redevient pas
  ///     provisoire. On le met en cache — mais avec la MÊME validité de 2 min,
  ///     précisément pour préserver la possibilité d'une RECTIFICATION
  ///     OFFICIELLE ultérieure (correction d'arrivée, disqualification
  ///     tardive). Un cache éternel interdirait cette rectification ;
  ///   • `false` et `null` sont INSTABLES : ils décrivent un état transitoire
  ///     ou une ignorance. Ils ne sont JAMAIS mis en cache. Le coût est une
  ///     requête par appel, ce qui est le prix de la justesse — et il reste
  ///     borné, car l'appel est déjà dédupliqué par le cache de résultat
  ///     (`chargerResultatsCourseComplet`) en amont.
  ///
  /// MAÎTRISE DES ACCÈS CONCURRENTS (exigée explicitement) :
  ///   `_enVolDrapeauDefinitif` mémorise la requête EN COURS par clé. Deux
  ///   appels simultanés sur la même course PARTAGENT la même `Future` : une
  ///   seule requête réseau part, quel que soit le nombre d'appelants. Sans
  ///   cela, un écran qui reconstruit sa liste pendant un rafraîchissement
  ///   pouvait lancer N requêtes identiques.
  static final Map<String, Future<({bool? valeur, bool sourceIndisponible})>>
      _enVolDrapeauDefinitif = {};

  static Future<({bool? valeur, bool sourceIndisponible})>
      _drapeauDefinitifDepuisCourse({
    required String dateStr,
    required int numReunion,
    required int numCourse,
  }) {
    final rPad = numReunion.toString().padLeft(2, '0');
    final cPad = numCourse.toString().padLeft(2, '0');
    final cleCache = '$dateStr/R$rPad/C$cPad';

    // 0. Déduplication : si une requête est déjà en vol pour cette course,
    //    on partage son résultat au lieu d'en lancer une seconde.
    final enVol = _enVolDrapeauDefinitif[cleCache];
    if (enVol != null) return enVol;

    final future = _lireDrapeauDefinitifReseau(
      cleCache: cleCache,
      dateStr: dateStr,
      rPad: rPad,
      cPad: cPad,
    );
    _enVolDrapeauDefinitif[cleCache] = future;
    // Nettoyage garanti, succès comme échec : sans cela, une exception
    // laisserait la clé « en vol » pour toujours et bloquerait toute
    // résolution ultérieure de cette course.
    return future.whenComplete(() {
      _enVolDrapeauDefinitif.remove(cleCache);
    });
  }

  /// Corps réel de la lecture, après déduplication.
  static Future<({bool? valeur, bool sourceIndisponible})>
      _lireDrapeauDefinitifReseau({
    required String cleCache,
    required String dateStr,
    required String rPad,
    required String cPad,
  }) async {
    // 1. Cache court : uniquement pour une valeur STABLE (`true`).
    final enCache = _cacheDrapeauDefinitif[cleCache];
    if (enCache != null &&
        enCache.valeur == true &&
        DateTime.now().difference(enCache.luLe) < _validiteDrapeauDefinitif) {
      return (valeur: enCache.valeur, sourceIndisponible: false);
    }

    // 2. Une seule tentative réseau, sur l'endpoint par course.
    final url = kIsWeb
        ? '$_proxyBase/programme/$dateStr/R$rPad/C$cPad'
        : '$_pmuBase/programme/$dateStr/R$rPad/C$cPad?$_pmuSpec';
    try {
      if (kDebugMode) debugPrint('PMU drapeau définitif: GET $url');
      final resp = await http
          .get(Uri.parse(url), headers: _headers)
          .timeout(const Duration(seconds: 10));

      if (resp.statusCode != 200) {
        if (kDebugMode) {
          debugPrint('PMU drapeau définitif: HTTP ${resp.statusCode} '
              '→ source indisponible, valeur non inventée');
        }
        // Une panne ne doit pas détruire une mesure STABLE déjà obtenue ;
        // elle ne doit pas non plus la rafraîchir artificiellement.
        return (
          valeur: enCache?.valeur == true ? enCache!.valeur : null,
          sourceIndisponible: true,
        );
      }

      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      // Lecture TOLÉRANTE : `null` si le PMU ne le dit pas. `false` explicite
      // est conservé tel quel — c'est l'information qui empêche de traiter une
      // arrivée provisoire comme définitive.
      final valeur = _lireDrapeauDefinitif(data);

      // ★ SEUL `true` EST CACHÉ. Voir le bloc de commentaire ci-dessus.
      if (valeur == true) {
        _cacheDrapeauDefinitif[cleCache] =
            (valeur: valeur, luLe: DateTime.now());
      } else {
        // `false` / `null` : état instable. On PURGE toute valeur antérieure
        // afin qu'aucune lecture suivante ne puisse resservir un état périmé.
        _cacheDrapeauDefinitif.remove(cleCache);
      }
      return (valeur: valeur, sourceIndisponible: false);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('PMU drapeau définitif: lecture impossible ($e) '
            '→ source indisponible');
      }
      return (
        valeur: enCache?.valeur == true ? enCache!.valeur : null,
        sourceIndisponible: true,
      );
    }
  }

  /// Charge le résultat COMPLET (arrivée officielle, groupes, statuts,
  /// drapeau définitif) de LA course désignée par l'identité du programme.
  ///
  /// ★ BLOC 3 / LOT 2 — MANDAT CORRECTIF A05/A29/A47 (PC-02 / NA-02), site
  ///   « résultats complets ». LE DÉFAUT MESURÉ (témoin T-DJ-2) :
  ///
  ///   AVANT : `final dateStr = _dateToStr(heureDepart);` — l'URL PMU était
  ///   construite sur le JOUR CIVIL DE L'INSTANT DE DÉPART. Pour une course
  ///   du programme du 27/12/2026 partie le 28/12/2026 à 00h15, la requête
  ///   partait sur `…/programme/28122026/R01/C01/participants` : la course
  ///   n'y existe pas (elle appartient au programme du 27/12), la réponse ne
  ///   portait AUCUN partant, `arriveeGroupes` restait `null`, et le garde
  ///   `_majGainReelDansProfil` (`if (groupes == null) return;`) coupait
  ///   AVANT toute écriture du verdict et du gain sur le ticket suivi.
  ///   Mesuré : `GET …/programme/27122026/R01/C01/participants` alors que le
  ///   programme de la course est le 26/12.
  ///
  ///   APRÈS : la date de l'URL est `dateStrProgramme`, et ELLE SEULE.
  ///   `heureDepart` reste ce qu'il a toujours été — l'INSTANT RÉEL du
  ///   départ — et n'est JAMAIS converti en date d'acquisition. Aucune
  ///   reconstruction du jour du programme depuis `heureDepart`.
  ///
  ///   ⚠️ Le paramètre `dateStrProgramme` est OPTIONNEL pour préserver la
  ///   compatibilité des signatures, mais son ABSENCE ne réintroduit JAMAIS
  ///   le repli incorrect : sans jour de programme ÉTABLI (`jjmmaaaaDepuis
  ///   DateStr` refuse le vide, le malformé et le calendairement impossible),
  ///   la fonction rend `null` SANS AUCUNE REQUÊTE — aucune acquisition, donc
  ///   aucune écriture, fondée sur une date supposée.
  static Future<ResultatCourse?> chargerResultatsCourseComplet({
    required DateTime heureDepart,
    required int numReunion,
    required int numCourse,
    String? dateStrProgramme,
  }) async {
    try {
      // ★ L'IDENTITÉ EST LE JOUR DU PROGRAMME, ET LUI SEUL.
      final String? dateStr = jjmmaaaaDepuisDateStr(dateStrProgramme);
      if (dateStr == null) {
        if (kDebugMode) {
          debugPrint('PMU Résultats complet: jour de programme non établi '
              '(R$numReunion/C$numCourse) — AUCUNE acquisition, aucune date '
              'n\'est inventée');
        }
        return null;
      }
      final rPad = numReunion.toString().padLeft(2, '0');
      final cPad = numCourse.toString().padLeft(2, '0');

      final url = kIsWeb
          ? '$_proxyBase/programme/$dateStr/R$rPad/C$cPad/participants'
          : '$_pmuBase/programme/$dateStr/R$rPad/C$cPad/participants?$_pmuSpec';

      if (kDebugMode) debugPrint('PMU Résultats complet: GET $url');
      final resp = await http
          .get(Uri.parse(url), headers: _headers)
          .timeout(const Duration(seconds: 15));

      if (resp.statusCode != 200) {
        if (kDebugMode) {
          debugPrint('PMU Résultats complet: HTTP ${resp.statusCode}');
        }
        return null;
      }

      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      final participants = data['participants'] as List<dynamic>? ?? [];

      // ★ CORRECTION BLOC 1 — LECTURE DU DRAPEAU DÉFINITIF À LA BONNE SOURCE.
      //
      //   Le corps de CET endpoint ne le porte pas (mesuré : 4 clés racine
      //   ['participants','ecuries','spriteCasaques','cached']). On le lit donc
      //   sur l'objet COURSE de `/programme`, via le cache 15 min existant.
      //
      //   `sourceIndisponible` n'est vrai QUE si la source n'a pas pu être
      //   jointe. Un drapeau absent d'une source jointe reste `null` et n'est
      //   PAS requalifié : le PMU est muet, on ne comble pas son silence.
      final lectureDrapeau = await _drapeauDefinitifDepuisCourse(
        dateStr: dateStr,
        numReunion: numReunion,
        numCourse: numCourse,
      );

      // ★ LOT B-2 bis — CORRECTION DU DÉFAUT D'ÉCRASEMENT.
      //
      //   AVANT : `rangParNumero[rangInt] = num` dans une `Map<int,int>`
      //   indexée par RANG. Deux chevaux ex æquo partagent le même rang, donc
      //   le second ÉCRASAIT le premier et le cheval disparaissait de
      //   l'arrivée. Mesuré sur les trois courses réelles à ex æquo :
      //     R5C5 [[2],[4],[5,7],[8],[3],[6]]        → le 5 disparaissait
      //     R6C5 [[12],[1,7],[9],[2],[10],[8],[6],[13],[5]] → le 1 disparaissait
      //     R5C7 [[4],[6],[1,5],[2]]                → le 1 disparaissait
      //
      //   APRÈS : `rangsGroupes[rangInt]` est une LISTE. Tous les chevaux d'un
      //   même rang y sont ajoutés dans l'ordre de l'API. Aucun départage,
      //   aucun tri, aucun cheval écarté.
      final Map<int, List<int>> rangsGroupes = {};
      final List<int> disqualifies = [];
      final Map<int, String> statutsParNumero = {}; // numero -> statut PMU

      for (final p in participants) {
        final part = p as Map<String, dynamic>;
        final numStr = part['numPmu'] ?? part['numero'] ?? part['num'];
        final num =
            numStr is int ? numStr : int.tryParse(numStr?.toString() ?? '');
        if (num == null) continue;

        final statut = (part['statut'] as String? ?? '').toUpperCase();
        statutsParNumero[num] = statut;

        // Détecter les chevaux disqualifiés / retirés APRÈS la course
        // (DISQUALIFIE = DQ après arrivée, ARRETE = arrêt pendant la course,
        //  TOMBE = chute, RETRAIT = retiré avant départ)
        if (statut == 'DISQUALIFIE' ||
            statut == 'DISQUALIFIED' ||
            statut == 'ARRETE' ||
            statut == 'TOMBE') {
          if (!disqualifies.contains(num)) disqualifies.add(num);
          // Ne PAS inclure dans l'arrivée officielle
          continue;
        }

        // Ignorer les non-partants (retirés avant la course)
        if (statut == 'NON_PARTANT' || statut == 'RETRAIT') continue;

        final rang =
            part['ordreArrivee'] ?? part['placeCourse'] ?? part['rang'];
        final rangInt =
            rang is int ? rang : int.tryParse(rang?.toString() ?? '');
        if (rangInt != null && rangInt > 0) {
          // ★ B-2 bis : ajout dans la liste du rang, JAMAIS remplacement.
          //   L'ordre d'insertion est celui de l'API : deux ex æquo gardent
          //   l'ordre où le PMU les a publiés.
          rangsGroupes.putIfAbsent(rangInt, () => <int>[]).add(num);
        }
      }

      if (rangsGroupes.isEmpty && disqualifies.isEmpty) {
        if (kDebugMode) {
          debugPrint('PMU Résultats: pas de classement disponible');
        }
        return null;
      }

      // ★ B-2 bis : rangs triés, chaque rang rendant TOUS ses chevaux.
      final rangs = rangsGroupes.keys.toList()..sort();
      final groupes = <List<int>>[
        for (final r in rangs) List<int>.unmodifiable(rangsGroupes[r]!)
      ];
      // `arriveeOfficielle` reste un APLATISSEMENT de `groupes` : même contenu
      // qu'avant, mais désormais SANS PERTE. Le format `List<int>` est
      // préservé, seul le nombre d'éléments est enfin correct.
      final arrivee = <int>[for (final g in groupes) ...g];

      if (kDebugMode) {
        debugPrint(
            'PMU Résultats: arrivée officielle = $arrivee | DQ = $disqualifies');
      }

      return ResultatCourse(
        arriveeOfficielle: arrivee,
        disqualifies: disqualifies,
        statutsPartants: statutsParNumero,
        // ★ B-2 bis : les groupes EXACTS accompagnent l'aplatissement.
        arriveeGroupes: List<List<int>>.unmodifiable(groupes),
        // ★ CORRECTION BLOC 1 — le drapeau définitif est désormais lu LÀ OÙ LE
        //   PMU LE PUBLIE, c'est-à-dire sur l'objet COURSE de `/programme`.
        //
        //   AVANT : `_lireDrapeauDefinitif(data)` était appliqué au corps de
        //   `/participants`. Mesuré sur la réponse authentique (HTTP 200,
        //   16 529 octets) : ce corps n'a que 4 clés racine
        //   ['participants','ecuries','spriteCasaques','cached'] — le drapeau
        //   n'y figure pas, donc `null` était rendu SYSTÉMATIQUEMENT, et le
        //   moteur refusait toute perte (`_blocEstDemontreComplet` exige
        //   `arriveeDefinitive == true`).
        //
        //   APRÈS : la lecture se fait sur l'endpoint PAR COURSE, celui qui
        //   publie réellement `arriveeDefinitive`. Les trois états sont
        //   préservés : `true`, `false`, `null`. `null` reste `null`.
        //
        //   `sourceIndisponible` distingue honnêtement deux causes que le seul
        //   `null` confondait :
        //     • source JOINTE et drapeau absent → le PMU est muet sur cette
        //       course : `null` est la vérité, pas un manque d'information ;
        //     • source INJOIGNABLE → on ignore ce que dit le PMU ; on conserve
        //       alors une valeur DÉJÀ mesurée en cache, jamais une valeur
        //       inventée. `null` s'il n'y en a aucune.
        //   Aucune de ces deux branches n'invente `true`.
        arriveeDefinitive: lectureDrapeau.valeur,
      );
    } catch (e) {
      if (kDebugMode) debugPrint('PMU Résultats complet erreur: $e');
      return null;
    }
  }

  /// Arrivée officielle seule. ★ BLOC 3 / LOT 2 — A05/A47 : `dateStrProgramme`
  /// est PROPAGÉ tel quel à [chargerResultatsCourseComplet] ; il n'existe
  /// AUCUN repli sur le jour civil de `heureDepart`. Sans jour de programme
  /// établi, la sous-jacente ne fait aucune requête et rend `null`, donc ici
  /// aussi `null` — jamais une arrivée d'une autre journée.
  static Future<List<int>?> chargerResultatsCourse({
    required DateTime heureDepart,
    required int numReunion,
    required int numCourse,
    String? dateStrProgramme,
  }) async {
    final res = await chargerResultatsCourseComplet(
      heureDepart: heureDepart,
      numReunion: numReunion,
      numCourse: numCourse,
      dateStrProgramme: dateStrProgramme,
    );
    return res?.arriveeOfficielle;
  }

  /// Charge les statuts en temps réel des partants d'une course.
  /// Retourne null si la course n'est pas encore démarrée ou si l'API
  /// est indisponible. Permet de détecter les DISQUALIFIE/RETRAIT/ARRETE
  /// AVANT la fin de la course (pendant la course en cours).
  ///
  /// ★ MANDAT IDENTITE (§4.1) — L'IDENTITE DE LA COURSE EST LE JOUR OFFICIEL
  /// DU PROGRAMME, jamais l'instant du depart. La date de l'URL vient de
  /// [dateStrProgramme] normalisee par `jjmmaaaaDepuisDateStr` ; la
  /// reconstruction depuis `heureDepart` est SUPPRIMEE (un depart le 28 a
  /// 00h15 pour un programme du 27 doit viser le 27, pas le 28).
  /// Sans jour de programme ETABLI, aucune requete n'est emise : `null`.
  static Future<Map<int, String>?> chargerStatutsPartants({
    required DateTime heureDepart,
    required int numReunion,
    required int numCourse,
    String? dateStrProgramme,
  }) async {
    try {
      final String? dateStr = jjmmaaaaDepuisDateStr(dateStrProgramme);
      if (dateStr == null) {
        if (kDebugMode) {
          debugPrint('PMU statuts partants: jour de programme non etabli '
              '(R$numReunion/C$numCourse) — AUCUNE acquisition, aucune date '
              "n'est inventee");
        }
        return null;
      }
      final rPad = numReunion.toString().padLeft(2, '0');
      final cPad = numCourse.toString().padLeft(2, '0');

      final url = kIsWeb
          ? '$_proxyBase/programme/$dateStr/R$rPad/C$cPad/participants'
          : '$_pmuBase/programme/$dateStr/R$rPad/C$cPad/participants?$_pmuSpec';

      final resp = await http
          .get(Uri.parse(url), headers: _headers)
          .timeout(const Duration(seconds: 10));

      if (resp.statusCode != 200) return null;

      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      final participants = data['participants'] as List<dynamic>? ?? [];
      final Map<int, String> statuts = {};

      for (final p in participants) {
        final part = p as Map<String, dynamic>;
        final numStr = part['numPmu'] ?? part['numero'] ?? part['num'];
        final num =
            numStr is int ? numStr : int.tryParse(numStr?.toString() ?? '');
        if (num == null) continue;
        final statut = (part['statut'] as String? ?? 'PARTANT').toUpperCase();
        statuts[num] = statut;
      }
      return statuts.isEmpty ? null : statuts;
    } catch (_) {
      return null;
    }
  }

  static String _todayStr() {
    final now = DateTime.now(); // aujourd'hui
    return _dateToStr(now);
  }

  // ═══════════════════════════════════════════════════════════════════════
  //  ★ B5c-RDR-01-b — PURGE DU CACHE STATIQUE POUR LE RESET COMPLET.
  //
  //  POURQUOI : `_cache` et `_cacheTime` (l.33-34) sont des caches STATIQUES
  //  de 15 minutes. Ils ne sont purgés par AUCUN mécanisme : `grep
  //  clear|invalidate|purge` sur ce fichier ne renvoyait rien. Mesuré V31b
  //  R01-N : après un reset complet, un `chargerProgramme()` SANS
  //  `forceRefresh` — c'est le chemin des écrans (best_bet_screen l.182,
  //  conseils_screen l.184, races_screen l.67) — sert encore les réunions
  //  d'AVANT le reset, sans émettre le moindre appel réseau
  //  (`reunions=1 appelsRéseau=0`).
  //
  //  CE QUE CETTE MÉTHODE NE FAIT **PAS** :
  //    • elle ne touche NI à la durée d'expiration `_cacheLocalDuree` côté
  //      DataRefreshService, NI au seuil de 15 minutes de `chargerProgramme`
  //      (l.52-56) : les règles d'expiration sont INCHANGÉES ;
  //    • elle ne modifie AUCUN parseur ;
  //    • elle ne modifie pas le comportement de `forceRefresh` : le
  //      contournement du cache par `forceRefresh: true` fonctionne
  //      exactement comme avant (mesuré V31b R01-M) ;
  //    • elle n'émet aucune requête réseau et n'écrit rien sur le disque.
  //
  //  Une purge VIDER le cache : le prochain `chargerProgramme()` sans
  //  `forceRefresh` ne trouvera ni entrée ni horodatage et ira donc
  //  légitimement au réseau. C'est le comportement voulu après une remise à
  //  zéro — et c'est aussi pourquoi cette méthode n'est appelée QUE par le
  //  reset, jamais ailleurs.
  // ═══════════════════════════════════════════════════════════════════════
  static void viderCachePourResetComplet() {
    _cache.clear();
    _cacheTime.clear();
    // ★ CORRECTION BLOC 1 : le cache court du drapeau définitif fait partie de
    //   l'état en mémoire. Un reset doit l'effacer, sinon une valeur mesurée
    //   AVANT le reset pourrait être servie APRÈS — exactement ce qu'un reset
    //   doit rendre impossible.
    _cacheDrapeauDefinitif.clear();
    // ★ CORRECTION BLOC 1 (validation financière) : les requêtes EN VOL sont
    //   abandonnées elles aussi. Sans cette purge, une lecture lancée AVANT le
    //   reset pourrait, à son retour, réécrire dans le cache une valeur
    //   mesurée avant le reset — le reset ne serait alors que partiel.
    _enVolDrapeauDefinitif.clear();
    // ★ ENRICHISSEMENT : le cache d'historiques détaillés fait partie de
    //   l'état en mémoire. Un reset doit l'effacer, pour la même raison que
    //   les autres : aucune donnée mesurée avant un reset ne doit être servie
    //   après.
    _cachePerfDetail.clear();
    _cachePerfDetailTime.clear();
    // La composition n'est plus un état mémoire : elle est lue depuis SQLite
    // (table permanente `observations`). Rien à invalider ici, donc rien ne
    // peut être perdu par un reset.
    // ★ L1 : invalide toute capture L0 EN VOL (chargement réseau en cours au
    // moment du reset). Le compteur n'est jamais décrémenté.
    _generationReset++;
    if (kDebugMode) {
      debugPrint('[ZoneTurf] 🧹 Cache statique vidé (reset complet)');
    }
  }

  // ──────────────────────────────────────────────────────────────────
  // HISTORIQUES DÉTAILLÉS — chargement mutualisé et mis en cache
  // ──────────────────────────────────────────────────────────────────
  //
  //  Retourne une map `numPmu (String) → _HistoCheval`.
  //
  //  ⚠️ CETTE MÉTHODE NE LÈVE JAMAIS D'EXCEPTION et ne bloque jamais
  //     l'analyse : en cas d'erreur réseau, de délai dépassé, de code HTTP
  //     non-200 ou de JSON illisible, elle renvoie une map VIDE. Les critères
  //     concernés restent alors dans leur comportement neutre documenté
  //     (repos = 0 jour → neutre, hippodrome = 50.0, terrain = 50.0).
  //     C'est le comportement exigé par le §3 : « gestion des erreurs réseau,
  //     gestion des réponses partielles, fonctionnement avec une connexion
  //     dégradée ».
  /// ★★★ CONSTAT A17, TROISIÈME PASSE — AUCUNE HEURE N'EST DÉCLARÉE FIABLE
  ///     SUR LA SEULE PRÉSENCE D'UN CHAMP NI SUR UNE VALEUR ≠ MINUIT.
  ///
  /// ── LE DÉFAUT MESURÉ DE LA PASSE PRÉCÉDENTE ──────────────────────────────
  /// La seconde passe avait introduit `_sourcePublieUneHeureDeCourse(course)`,
  /// qui rendait `true` dès que la clé `heureDepart` / `heure` / `startTime` /
  /// `postTime` ÉTAIT PRÉSENTE dans l'objet :
  ///     `if (coursePassee.containsKey(c)) return true;`
  ///
  /// Or la PRÉSENCE d'un champ ne démontre RIEN :
  ///   · ni sa validité (il peut être `null`, vide, `"n/a"`, hors bornes) ;
  ///   · ni sa correspondance avec l'instant réellement décodé (le décodeur
  ///     lit `date` + `timezoneOffset`, PAS ce champ — une valeur contradictoire
  ///     passerait inaperçue) ;
  ///   · ni qu'il est bien un horodatage de DÉPART dans un fuseau maîtrisé.
  /// Un champ présent mais non lu par le décodage ne pouvait donc pas fonder
  /// une antériorité. C'était une fausse preuve d'antériorité.
  ///
  /// ── LA RÈGLE DÉFINITIVE, CONSERVATRICE ───────────────────────────────────
  /// Le contrat `coursesCourues[]` du PMU ne publie AUCUNE heure :
  /// [MESURÉ] 1 938 / 1 938 courses historiques des fixtures réelles, champs
  /// exacts : `date` (ms), `timezoneOffset` (ms), `hippodrome`, `nomPrix`,
  /// `discipline`, `allocation`, `distance`, `nbParticipants`, `tempsDuPremier`,
  /// `participants`. AUCUN champ horaire (balayage exhaustif).
  /// ⇒ La seule règle applicable est l'ANTÉRORITÉ STRICTE DU JOUR CIVIL.
  ///    Toute performance du JOUR MÊME de la course analysée est EXCLUE, quel
  ///    que soit l'encodage de sa composante horaire (minuit ou autre).
  ///
  /// ── AUCUNE PRISE EN CHARGE SPÉCULATIVE ───────────────────────────────────
  /// Le mécanisme `heureFiable` / le helper de détection de champ ont été
  /// SUPPRIMÉS, et non désactivés : il n'existe plus de chemin de code
  /// capable de déclarer une heure fiable sur la seule présence d'un champ.
  /// Une source horaire réellement utilisée exigerait : contrat établi, valeur
  /// présente + valide + correctement décodée, fuseau maîtrisé, usage effectif
  /// de cet horodatage dans la comparaison, antériorité stricte et
  /// disponibilité démontrée du résultat. Aucun de ces éléments n'existe
  /// aujourd'hui ⇒ rien n'est développé.
  ///
  /// ⚠️ AUCUNE FORMULE, AUCUN BARÈME, AUCUN SEUIL, AUCUN POIDS N'EST TOUCHÉ :
  ///    seul le PRÉDICAT D'ADMISSIBILITÉ est rendu conforme à la précision
  ///    RÉELLE de la donnée.
  static Future<Map<String, _HistoCheval>> _chargerPerformancesDetaillees(
    String dateStr,
    int numR,
    int numC, {
    /// Noms des partants, utilisés UNIQUEMENT pour le repli sur le corpus
    /// local quand le PMU ne répond rien. Vide ⇒ aucun repli possible, ce qui
    /// est le comportement d'avant (map vide) et jamais une régression.
    Map<String, String> nomsParNumero = const <String, String>{},
  }) async {
    final cle = '$dateStr/R$numR/C$numC';

    // ① Cache : une course déjà téléchargée dans la fenêtre n'est pas rejouée.
    final enCache = _cachePerfDetail[cle];
    final tEnCache = _cachePerfDetailTime[cle];
    if (enCache != null &&
        tEnCache != null &&
        DateTime.now().difference(tEnCache) < _ttlPerfDetail) {
      return enCache;
    }

    try {
      final url = kIsWeb
          ? '${Uri.base.origin}/api/pmu/programme/$dateStr/R$numR/C$numC'
              '/performances-detaillees/pretty'
          : '$_pmuBase/programme/$dateStr/R$numR/C$numC'
              '/performances-detaillees/pretty?$_pmuSpec';

      _nbAppelsPerfDetail++;
      final resp = await http
          .get(Uri.parse(url), headers: _headers)
          .timeout(const Duration(seconds: 12));

      if (resp.statusCode != 200) {
        // Réponse partielle / indisponible.
        //
        // ENSEMBLE 2 : on ne rend plus systématiquement une map vide alors que
        // le corpus local peut contenir la connaissance déjà payée. Le repli
        // est explicite et tracé ; il ne remplace JAMAIS une réponse
        // authentique (il n'intervient que sur échec), donc l'acquisition de
        // nouvelles connaissances PMU reste prioritaire.
        final noms = nomsParNumero.isNotEmpty
            ? nomsParNumero
            : await CorpusPerformancesService.instance.chargerComposition(
                dateStr: dateStr, numR: numR, numC: numC);
        final repli = await _histosDepuisCorpus(noms);
        _cachePerfDetail[cle] = repli;
        // TTL court conservé : la donnée PMU peut redevenir disponible, il faut
        // retenter. Le repli local, lui, ne périme pas — il sera reconstruit.
        _cachePerfDetailTime[cle] =
            DateTime.now().subtract(_ttlPerfDetail - const Duration(minutes: 5));
        return repli;
      }

      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      final participants = data['participants'];
      final resultat = <String, _HistoCheval>{};
      // Noms RÉELLEMENT rencontrés dans CETTE réponse. Une réponse partielle
      // (certains partants manquants) ne doit pas faire chercher au corpus des
      // chevaux qu'elle n'a pas nommés.
      final nomsDecouverts = <String, String>{};

      if (participants is List) {
        for (final raw in participants) {
          if (raw is! Map) continue;
          // ⚠️ NE PAS nommer cette variable `num` : cela masquerait le TYPE
          //    Dart `num` et casserait tous les `is num` / `as num` de la
          //    portée (mesuré : 5 erreurs `type_test_with_non_type`).
          final numPmu = raw['numPmu'];
          final nom = raw['nomCheval'] as String? ?? '';
          final cc = raw['coursesCourues'];
          if (numPmu == null || cc is! List) continue;

          final courses = <_CoursePassee>[];
          for (final cr in cc) {
            if (cr is! Map) continue;

            // ── Date : millisecondes + timezoneOffset, en heure locale ──
            final tsMs = cr['date'];
            final tzMs = cr['timezoneOffset'];
            if (tsMs is! num) continue;
            final offset = tzMs is num ? tzMs.toInt() : 0;
            final dateLocale = DateTime.fromMillisecondsSinceEpoch(
              tsMs.toInt() + offset,
              isUtc: true,
            );

            // ★★★ CONSTAT A17, TROISIÈME PASSE — LA DATE DÉCODÉE EST UNE DATE
            //     CIVILE NUE. AUCUNE HEURE N'EST DÉCLARÉE FIABLE.
            //
            //     Le contrat `coursesCourues[]` du PMU ne publie AUCUN champ
            //     horaire ([MESURÉ] 1 938 / 1 938 dates historiques à
            //     00:00:00 ; champs : date, timezoneOffset, hippodrome,
            //     nomPrix, discipline, allocation, distance, nbParticipants,
            //     tempsDuPremier, participants). `date` + `timezoneOffset`
            //     décrivent donc la DATE CIVILE, la composante horaire étant un
            //     zéro de remplissage.
            //
            //     ⇒ DEUX DÉDUCTIONS ONT ÉTÉ RETIRÉES, DÉFINITIVEMENT :
            //       · `dateLocale.hour != 0` (déduire l'heure de sa valeur) ;
            //       · la PRÉSENCE d'un champ `heureDepart`/`heure`/`startTime`/
            //         `postTime` — un champ présent ne démontre ni sa validité,
            //         ni sa correspondance avec l'instant décodé (le décodeur
            //         ne le lit pas).
            //     Le drapeau `heureFiable` et son helper ont été SUPPRIMÉS :
            //     il n'existe plus de chemin capable de promettre une heure.
            //
            //     Ce que cela produit : antériorité STRICTE DU JOUR CIVIL. Une
            //     performance du jour même est exclue, qu'elle soit encodée à
            //     minuit ou à 18 h. Aucune heure n'est inventée ni interprétée.
            // ── Place RÉELLE, chrono individuel et jockey du cheval étudié ──
            //    On ne lit QUE l'entrée `itsHim == true`. Une entrée absente
            //    signifie « le PMU n'a pas publié le détail » : la place reste
            //    0, ce qui n'est compté NI en victoire NI en top 3, mais la
            //    course est bien comptée comme disputée (elle a une date).
            //
            //  ⚠️ DÉFAUT MESURÉ ET CORRIGÉ ICI. Ce décodeur ne lisait que
            //     `place` : `reductionKilometrique` et `nomJockey` étaient
            //     abandonnés alors qu'ils sont publiés dans la MÊME entrée.
            //     Conséquence : `reductionKm` valait `null` en dur à la
            //     persistance (`_persisterCorpus`), et `nomJockey` n'était lu
            //     par aucun chemin (`grep "nomJockey" lib/` ne rendait qu'un
            //     commentaire). Deux connaissances authentiques étaient donc
            //     téléchargées puis jetées.
            //
            //  ⚠️ CE QUI N'EST TOUJOURS PAS LU, VOLONTAIREMENT :
            //     `tempsDuPremier` (temps du VAINQUEUR) — l'attribuer au cheval
            //     étudié serait exactement la donnée fabriquée que le §5
            //     interdit ; et le RK des AUTRES partants, inutile aux critères
            //     et coûteux à conserver.
            int place = 0;
            final partants = cr['participants'];
            int? reductionKm;
            String nomJockey = '';
            if (partants is List) {
              for (final q in partants) {
                if (q is! Map) continue;
                if (q['itsHim'] != true) continue;
                final pl = q['place'];
                if (pl is Map) {
                  final pv = pl['place'];
                  if (pv is num) place = pv.toInt();
                } else if (pl is num) {
                  place = pl.toInt();
                }
                // Millisecondes par kilomètre, individuelles (voir la
                // documentation de `_CoursePassee.reductionKm` pour la preuve
                // d'unité et la preuve d'individualité).
                final rk = q['reductionKilometrique'];
                if (rk is num && rk > 0) reductionKm = rk.toInt();
                final jk = q['nomJockey'];
                if (jk is String) nomJockey = jk.trim();
                break;
              }
            }

            courses.add(_CoursePassee(
              dateLocale: dateLocale,
              hippodrome: (cr['hippodrome'] as String? ?? '').trim(),
              discipline: (cr['discipline'] as String? ?? '').toUpperCase(),
              distance: (cr['distance'] as num?)?.toInt() ?? 0,
              etatTerrain: (cr['etatTerrain'] as String? ?? '').trim(),
              place: place,
              reductionKm: reductionKm,
              nomJockey: nomJockey,
            ));
          }

          final cleNum = numPmu.toString();
          resultat[cleNum] = _HistoCheval(nomCheval: nom, courses: courses);
          nomsDecouverts[cleNum] = nom;
        }
      }

      // ══════════════════════════════════════════════════════════════════
      //  ENSEMBLE 2 — PERSISTANCE DE CE QUE LE PMU VIENT DE PUBLIER
      //
      //  Avant ce raccordement, `resultat` vivait uniquement en mémoire avec
      //  un TTL de 20 minutes : au redémarrage, toute la connaissance
      //  historique était reperdue, et la même course était retéléchargée
      //  indéfiniment. La table `performances` existait dans le schéma mais
      //  n'était jamais écrite.
      //
      //  Ce qui est écrit : EXACTEMENT ce que le PMU a publié, sans
      //  interprétation, sans calcul de critère, sans fusion d'entités.
      //
      //  ⚠️ CE QUI N'EST JAMAIS ÉCRIT :
      //    • une place non publiée (0 chez le producteur) reste `null` en base,
      //      elle ne devient pas « dernier » (§9) ;
      //    • une distance absente reste `null`, elle ne devient pas 0 ;
      //    • un état de terrain absent reste vide.
      //
      //  L'écriture est idempotente (clé primaire déterministe) : rejouer la
      //  même course n'ajoute rien, mais une correction officielle du PMU est
      //  bien enregistrée (REPLACE, pas IGNORE).
      //
      //  Elle est aussi NON BLOQUANTE : `enregistrer` absorbe toute erreur
      //  SQLite et rend 0. Une panne du corpus ne casse donc jamais l'analyse
      //  d'une course en cours.
      // ══════════════════════════════════════════════════════════════════
      // Mémorisation des noms RÉELLEMENT vus : c'est ce qui rendra le repli
      // local possible plus tard, y compris après un redémarrage suivi d'une
      // coupure réseau (le corpus existerait sinon sans être interrogeable).
      // Écriture STRUCTURÉE en base (table permanente `observations`), plus
      // aucun fichier : la composition est reconstructible depuis SQLite.
      unawaited(CorpusPerformancesService.instance.enregistrerComposition(
        dateStr: dateStr,
        numR: numR,
        numC: numC,
        nomsParNumero: nomsDecouverts,
      ));

      // Écriture en tâche de fond, ASSUMÉE et documentée : elle ne bloque pas
      // l'analyse en cours d'une course. Si le processus est tué avant la fin
      // de l'écriture, aucune connaissance n'est perdue DÉFINITIVEMENT —
      // l'écriture est idempotente et sera rejouée au prochain chargement de
      // cette course ; seul le moment de la persistance est différé.
      unawaited(_persisterCorpus(dateStr, numR, numC, resultat));

      _cachePerfDetail[cle] = resultat;
      _cachePerfDetailTime[cle] = DateTime.now();
      return resultat;
    } catch (e) {
      // Panne réseau, délai dépassé, JSON invalide.
      //
      // ENSEMBLE 2 : repli sur le CORPUS LOCAL avant de déclarer l'absence de
      // connaissance. Conserver la connaissance déjà acquise est explicitement
      // exigé ; la perdre parce que le réseau est coupé ne l'est pas.
      if (kDebugMode) {
        debugPrint('PMU perf-detail R${numR}C$numC indisponible: $e');
      }
      final noms = nomsParNumero.isNotEmpty
          ? nomsParNumero
          : await CorpusPerformancesService.instance.chargerComposition(
              dateStr: dateStr, numR: numR, numC: numC);
      final repli = await _histosDepuisCorpus(noms);
      _cachePerfDetail[cle] = repli;
      _cachePerfDetailTime[cle] =
          DateTime.now().subtract(_ttlPerfDetail - const Duration(minutes: 5));
      return repli;
    }
  }

  // ══════════════════════════════════════════════════════════════════════
  //  ENSEMBLE 2 — RACCORDEMENT PRODUCTEUR → CORPUS LOCAL
  // ══════════════════════════════════════════════════════════════════════


  /// Convertit l'historique décodé en format de transport et l'enregistre.
  ///
  /// Cette méthode ne fait AUCUN calcul : elle transporte. La conversion
  /// « place 0 ⇒ null » est la seule transformation, et elle est requise par
  /// le §9 : chez le producteur, `place` vaut 0 aussi bien pour « non publié »
  /// que pour « non classé ». Écrire 0 en base reviendrait à affirmer une
  /// dernière place qui n'a jamais été constatée.
  static Future<void> _persisterCorpus(
    String dateStr,
    int numR,
    int numC,
    Map<String, _HistoCheval> histos,
  ) async {
    if (histos.isEmpty) return;
    try {
      final parNumero = <String, List<PerformancePmu>>{};
      histos.forEach((numPmu, histo) {
        if (histo.courses.isEmpty) return;
        parNumero[numPmu] = <PerformancePmu>[
          for (final c in histo.courses)
            PerformancePmu(
              nomCheval: histo.nomCheval,
              // Date locale sans fuseau : c'est ce que le producteur a résolu,
              // et le corpus ne prétend pas mieux savoir que lui.
              dateIso: _isoDateDe(c.dateLocale),
              hippodrome: c.hippodrome,
              discipline: c.discipline,
              distance: c.distance > 0 ? c.distance : null,
              // 0 chez le producteur = « non publié / non classé » ⇒ null (§9).
              place: c.place > 0 ? c.place : null,
              // ★ CHANTIER ALIMENTATION — le chrono individuel était jeté ici.
              //   `reductionKm: null` était ÉCRIT EN DUR, alors que le décodeur
              //   venait de recevoir la valeur. La chronologie était donc
              //   détruite au moment exact de la persistance : téléchargée,
              //   décodée, puis perdue. La conversion ms/km → double est une
              //   transmission, pas une formule : aucune valeur n'est modifiée.
              reductionKm: c.reductionKm?.toDouble(),
              gains: null,
              // L'état de terrain était déjà transporté ; il est conservé tel
              // quel, sans normalisation à ce niveau (la normalisation vit dans
              // `_normaliserTerrainPourStockage`).
              etatTerrain: c.etatTerrain,
              // ★ CHANTIER ALIMENTATION — l'association datée cheval↔jockey est
              //   désormais transmise au corpus, qui la conserve dans
              //   `charge_brute` (voir `CorpusPerformancesService.enregistrer`).
              nomJockey: c.nomJockey,
              chargeBrute: '{"origine":"performances-detaillees",'
                  '"R":$numR,"C":$numC,"numPmu":$numPmu}',
            ),
        ];
      });

      await CorpusPerformancesService.instance.enregistrer(
        dateStr: dateStr,
        numR: numR,
        numC: numC,
        parNumero: parNumero,
        source: 'pmu_performances_detaillees',
      );
    } catch (e) {
      // Aucune panne du corpus ne doit remonter : l'analyse continue.
      if (kDebugMode) debugPrint('[ZoneTurf] corpus non persisté : $e');
    }
  }

  /// `AAAA-MM-JJ` à partir d'une date locale. `null` si la date est absurde.
  static String? _isoDateDe(DateTime d) {
    if (d.year < 1900 || d.year > 2200) return null;
    final m = d.month.toString().padLeft(2, '0');
    final j = d.day.toString().padLeft(2, '0');
    return '${d.year}-$m-$j';
  }

  /// Reconstruit un historique exploitable depuis le CORPUS LOCAL.
  ///
  /// Utilisée **uniquement** quand le PMU n'a rien pu fournir (réseau coupé,
  /// délai dépassé, réponse illisible). Elle ne remplace jamais une réponse
  /// authentique : la source PMU reste prioritaire, conformément à l'exigence
  /// « la présence de connaissances locales ne doit pas empêcher l'acquisition
  /// de nouvelles connaissances PMU ».
  ///
  /// Elle restitue `place` à 0 quand la base porte `null`, ce qui est la
  /// convention du producteur pour « non publié » et laisse les critères dans
  /// leur comportement neutre documenté — aucune victoire ni top 3 inventés.
  static Future<Map<String, _HistoCheval>> _histosDepuisCorpus(
    Map<String, String> nomParNumero,
  ) async {
    if (nomParNumero.isEmpty) return const <String, _HistoCheval>{};
    try {
      final resultat = <String, _HistoCheval>{};
      for (final entree in nomParNumero.entries) {
        final lignes = await CorpusPerformancesService.instance.charger(
          nomBrut: entree.value,
          limite: 30,
        );
        if (lignes.isEmpty) continue;
        final courses = <_CoursePassee>[];
        for (final l in lignes) {
          final date = DateTime.tryParse(l.datePerf ?? '');
          if (date == null) continue;
          courses.add(_CoursePassee(
            dateLocale: date,
            hippodrome: l.hippodrome,
            discipline: l.discipline.toUpperCase(),
            distance: l.distanceMetres ?? 0,
            etatTerrain: l.etatTerrain,
            place: l.place ?? 0,
            // ★ CHANTIER ALIMENTATION — le corpus local restitue désormais le
            //   chrono individuel ET l'association jockey datée. Sans ces deux
            //   lignes, la connaissance aurait été écrite puis immédiatement
            //   rendue invisible au chemin de repli : récupérée, conservée, mais
            //   jamais retransmise.
            reductionKm: l.reductionKm?.round(),
            nomJockey: l.nomJockey,
          ));
        }
        if (courses.isEmpty) continue;
        resultat[entree.key] =
            _HistoCheval(nomCheval: entree.value, courses: courses);
      }
      if (resultat.isNotEmpty && kDebugMode) {
        debugPrint('[ZoneTurf] historique reconstitué depuis le CORPUS LOCAL '
            'pour ${resultat.length} cheval(aux) — PMU indisponible');
      }
      return resultat;
    } catch (e) {
      if (kDebugMode) debugPrint('[ZoneTurf] repli corpus impossible : $e');
      return const <String, _HistoCheval>{};
    }
  }

  /// Agrège l'historique d'un cheval en `statsHippodromeCsv`
  /// au format attendu par `ZtPartant.scoreHippodrome` : `nbCourses|nbVict|nbTop3`.
  ///
  /// ⚠️ CE N'EST PAS UNE STATISTIQUE « À L'HIPPODROME DE LA COURSE ACTUELLE ».
  ///    C'est la statistique du cheval sur l'hippodrome de la course analysée,
  ///    EXACTEMENT comme le demande la définition du critère (comparer les
  ///    performances passées sur le MÊME hippodrome). `hippodromeCible` est
  ///    donc le libellé court de l'hippodrome du jour.
  ///
  ///    Justification de la source : les lettres de la musique ne sont PAS des
  ///    hippodromes (mesuré à Lignières R2 : plat = {'p': 27} et obstacle =
  ///    {'s': 55, 'h': 17, 'c': 7} sur le MÊME hippodrome). L'ancienne
  ///    `_statsHippoDepuisMusique` construisait donc une statistique fausse.
  ///    La source authentique est `coursesCourues[].hippodrome` (100 %).
  ///
  /// ⚠️ Si l'hippodrome cible est inconnu, on renvoie la chaîne VIDE :
  ///    `scoreHippodrome` rend alors 50.0 (neutre explicite), et non une
  ///    statistique sur un hippodrome quelconque.
  /// ★★ AUDIT 25/12/2026 — CONSTAT A17, SECONDE PASSE : ADMISSIBILITÉ
  ///    TEMPORELLE FONDÉE SUR LA PRÉCISION RÉELLE DE LA SOURCE.
  ///
  /// ── LE DÉFAUT MESURÉ APRÈS LA PREMIÈRE CORRECTION ───────────────────────
  /// Le filtre ajouté par la première passe était :
  ///     `if (!c.dateLocale.isBefore(departCourse)) continue;`
  /// Il compare des INSTANTS. Or la source PMU (`coursesCourues[].date` +
  /// `timezoneOffset`) publie la DATE CIVILE DE LA COURSE, PAS l'heure de
  /// départ : la composante horaire est TOUJOURS minuit local.
  ///
  ///   [MESURÉ] 1 938 dates historiques sur les fixtures réelles
  ///   (`test/fixtures_corpus/*_perfdet.json`) : 1 938 / 1 938 à 00:00:00
  ///   heure locale, 0 avec une heure.
  ///
  /// Une performance disputée le JOUR MÊME de la course analysée — à 15 h —
  /// est donc publiée à 00 h 00 et déclarée « antérieure » par la
  /// comparaison d'instants. C'est une FUITE TEMPORELLE : le résultat de la
  /// course analysée pourrait alimenter sa propre analyse.
  ///
  /// ── LA RÈGLE APPLIQUÉE (contrat définitif en quatre cas) ─────────────────
  ///   1. jour civil STRICTEMENT antérieur ........ ADMIS ;
  ///   2. jour civil postérieur ................... INADMISIBLE ;
  ///   3. même jour, quel que soit l'encodage horaire ⇒ EXCLU : une date
  ///      civile ne démontre aucune antériorité (A17, 3ᵉ passe — le drapeau
  ///      `heureFiable`, qui promettait une heure sur la seule présence d'un
  ///      champ ou sur une valeur ≠ minuit, a été SUPPRIMÉ) ;
  ///   4. performance de la course analysée ........ exclue par identité.
  ///
  /// La précision est une propriété portée par la DONNÉE, pas devinée : la
  /// seule précision disponible est le JOUR CIVIL. Aucune heure n'est
  /// inventée, aucune date enregistrée n'est modifiée.
  ///
  /// ⚠️ AUCUNE FORMULE, AUCUN BARÈME, AUCUN SEUIL, AUCUN POIDS N'EST TOUCHÉ :
  ///    seul le PRÉDICAT D'ADMISSIBILITÉ est rendu conforme à la précision
  ///    réelle de la donnée.
  /// ★ AUDIT 25/12/2026 — CONSTAT A17 : cette statistique comparait les
  /// performances passées sur le même hippodrome SANS vérifier qu'elles sont
  /// antérieures. Défaut mesuré : une course datée après le départ entrait dans
  /// `statsHippodromeCsv`.
  static String _statsHippoDepuisHistorique(
    _HistoCheval? histo,
    String hippodromeCible,
    DateTime departCourse,
  ) {
    if (histo == null || histo.courses.isEmpty) return '';
    final cible = _cleHippodrome(hippodromeCible);
    if (cible.isEmpty) return '';

    int nbC = 0, nbV = 0, nbT3 = 0;
    for (final c in histo.courses) {
      // ★ A17 : antériorité stricte exigée.
      if (!c.estAdmissibleAvant(departCourse)) continue;
      // ⚠️ PAS d'égalité stricte : voir `_memeHippodrome` (défaut mesuré,
      //    4,3 % seulement de correspondances en égalité stricte).
      if (!_memeHippodrome(c.hippodrome, hippodromeCible)) continue;
      nbC++;
      if (c.place == 1) nbV++;
      if (c.place >= 1 && c.place <= 3) nbT3++;
    }
    if (nbC == 0) return '';
    return '$nbC|$nbV|$nbT3';
  }

  /// Agrège l'historique d'un cheval en `statsTerrainCsv`
  /// au format `terrain|nbC|nbV|nbTop3` séparé par `;`.
  ///
  /// ⚠️ DEUX EXIGENCES DU §7 SONT ICI RESPECTÉES LITTÉRALEMENT :
  ///
  ///  ① « Ne confonds pas la surface de la piste avec son état. »
  ///     Le champ lu est `etatTerrain` (« Bon », « Souple », « PSF Standard »…),
  ///     c'est-à-dire l'ÉTAT. La surface (`typePiste` : HERBE, GAZON,
  ///     POUZZOLANE) n'est PAS utilisée ici : elle ne renseigne pas l'état.
  ///
  ///  ② « Ne force pas l'alimentation du critère terrain en trot si les
  ///     données disponibles ne permettent pas une interprétation fiable. »
  ///     Mesure : `etatTerrain` est présent sur 100 % des courses passées en
  ///     Plat / Obstacle / Cross, mais sur 1 à 5 % seulement en Trot. Le code
  ///     n'invente donc rien : en trot, aucune entrée n'est produite et la
  ///     chaîne reste vide ⇒ `scoreTerrain` rend 50.0 (neutre explicite).
  ///     Aucune règle ne dit « si trot alors terrain = X ».
  ///
  /// ⚠️ La normalisation appliquée est celle du CONSOMMATEUR
  ///    (`ZtPartant._normaliserTerrain`), reprise à l'identique ci-dessous
  ///    via `_normaliserTerrainPourStockage`, afin que la chaîne stockée
  ///    puisse être comparée avec égalité stricte par `scoreTerrain`.
  /// Agrège l'historique d'un cheval en `statsJockeyCsv`
  /// au format attendu par `ZtPartant.jockeyTauxVictoire` / `jockeyTauxPlace` :
  /// `nom|%victoire|%place`.
  ///
  /// ──────────────────────────────────────────────────────────────────────────
  ///  CE QUE CETTE FONCTION MESURE EXACTEMENT
  ///
  ///  Le taux de victoire et de top 3 du jockey [nomJockey] sur les courses
  ///  PASSÉES du cheval où il l'a EFFECTIVEMENT monté. La source est
  ///  `coursesCourues[].participants[nomJockey]`, que le producteur vient
  ///  désormais de conserver dans `_CoursePassee.nomJockey`.
  ///
  ///  ⚠️ CE N'EST PAS le taux de victoire global du jockey. Le PMU ne le publie
  ///     pas (`/jockeys` → HTTP 420, `/entraineurs` → HTTP 400, mesurés). Cette
  ///     fonction ne l'invente pas et n'extrapole rien : elle compte ce qui est
  ///     réellement constaté. Une statistique plus étroite mais authentique vaut
  ///     mieux qu'une statistique large mais fabriquée (D-10).
  ///
  ///  ⚠️ DÉDUPLICATION. On ne compte une course qu'une fois, et seulement si
  ///     elle est attribuable au jockey demandé : une entrée d'un autre jockey
  ///     n'entre ni au numérateur ni au dénominateur. Les courses sans jockey
  ///     publié sont ignorées (elles ne sont pas des défaites).
  ///
  ///  ⚠️ SEUIL D'ABSTENTION. Sous [_kMinCoursesJockey] courses observées, la
  ///     chaîne vide est renvoyée : `scoreJockey` rend alors 50.0, sa neutralité
  ///     légitime. Présenter comme un « taux » le résultat d'une course unique
  ///     serait exactement le défaut dénoncé au §9.
  ///
  ///  ⚠️ AUCUNE FORMULE TOUCHÉE. Le barème de `scoreJockey` est intact ; seule
  ///     la donnée d'entrée cesse d'être systématiquement vide.
  ///
  ///  ⚠️ LIMITE RÉELLE, DÉCLARÉE. Si le cheval a changé de jockey, l'historique
  ///     ne contient que les courses de l'ancien : le taux ne décrit alors que
  ///     l'échantillon commun, et le seuil d'abstention évite de conclure sur
  ///     trop peu de courses. On ne suppose JAMAIS que le jockey actuel a
  ///     toujours monté ce cheval.
  static const int _kMinCoursesJockey = 3;

  /// ★ CHANTIER ALIMENTATION — LIT LES STATS ENTRAÎNEUR DEPUIS LE CORPUS DATÉ.
  ///
  /// Simple passe-plat vers le service de corpus, qui détient la seule source
  /// honnête : les associations cheval↔entraîneur OBSERVÉES puis conservées.
  ///
  /// ⚠️ NE LÈVE JAMAIS. Une panne SQLite rend la chaîne vide, donc la neutralité
  ///    légitime de `scoreEntraineur` (50.0). C'est une abstention, pas un défaut.
  static Future<String> _statsEntraineurDepuisCorpus(
    String nomCheval,
    String nomEntraineur,
  ) async {
    if (nomCheval.trim().isEmpty || nomEntraineur.trim().isEmpty) return '';
    try {
      return await CorpusPerformancesService.instance.statsEntraineurCsv(
        nomCheval: nomCheval,
        nomEntraineur: nomEntraineur,
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[ZoneTurf] stats entraîneur indisponibles : $e');
      }
      return '';
    }
  }

  /// ★ CHANTIER ALIMENTATION — CONSERVE LES ASSOCIATIONS DATÉES
  /// « CHEVAL → ENTRAÎNEUR » OBSERVÉES POUR CETTE COURSE.
  ///
  /// ⚠️ CE QUI EST ÉCRIT : uniquement ce que le PMU publie pour CETTE course,
  ///    à CETTE date. Aucune performance passée n'est réattribuée.
  ///
  /// ⚠️ IDENTITÉ DU CHEVAL. `nomsParNumero` fournit le nom publié du partant ;
  ///    c'est l'identité la plus fiable disponible À CE STADE (le corpus n'a pas
  ///    `idCheval` dans `/participants`, mesuré). La clé d'observation inclut
  ///    ce nom : deux chevaux distincts ne s'écrasent pas, et un homonyme reste
  ///    une limite déclarée (D-11) plutôt qu'une fusion devinée.
  ///
  /// ⚠️ ABSORBE TOUTE ERREUR : une panne du corpus ne doit jamais remonter.
  /// Alimente `chevaux`, `chevaux_alias` et `entites_nommees`.
  ///
  /// ⚠️ NON BLOQUANT : une panne du dépôt ne doit jamais casser l'analyse en
  ///    cours, comme pour les autres persistances de corpus.
  // ══════════════════════════════════════════════════════════════════════
  //  PRODUCTEUR DE LA TABLE `courses`
  //
  //  ★ DÉFAUT MESURÉ — la table `courses` existait dans le schéma v2 mais
  //    n'avait AUCUN écrivain ni AUCUN lecteur : aucune course n'était donc
  //    jamais conservée.
  //
  //  CONSÉQUENCES EN CASCADE MESURÉES :
  //    • `pronostics.cle_course` (colonne prévue) ne pouvait désigner aucune
  //      ligne réelle → le rapprochement pronostic ↔ course était impossible ;
  //    • aucune arrivée officielle n'était associée à une course conservée ;
  //    • les 19 critères ne pouvaient pas comparer une course à son passé par
  //      identité de course.
  //
  //  La clé est le mécanisme VALIDÉ `Identifiants.cleCourse` — EXACTEMENT le
  //  même que celui produit par `DepotPronosticsExternes` pour
  //  `pronostics.cle_course`. Les deux tables partagent donc réellement le
  //  même espace de clés, sans réimplémentation locale et sans nouvelle
  //  stratégie de clé primaire.
  // ══════════════════════════════════════════════════════════════════════

  static Future<void> _persisterCourse({
    required String dateStr,
    required int numR,
    required int numC,
    required String hippodrome,
    required String libelle,
    required String discipline,
    required int distance,
    required String categorie,
    required String etatTerrain,
    required int nbParticipants,
    required String? arrivee,
    required String statut,
  }) async {
    try {
      final depot = PontElo.instance.depotPourSauvegarde;
      if (depot == null) return;
      // `dateStr` arrive au format DDMMYYYY (format natif de l'API PMU et de
      // tous les producteurs de corpus). `cleCourse` et la colonne
      // `date_course` attendent AAAA-MM-JJ : la conversion est faite ICI, une
      // seule fois, jamais devinée par le consommateur.
      final String dateIso = _isoDepuisDdmmyyyy(dateStr);
      if (dateIso.isEmpty) return;
      final String cle = ident.cleCourse(
        dateCourse: dateIso,
        reunion: numR,
        course: numC,
        hippodrome: hippodrome,
      );
      await depot.upsertCourse(
        id: cle,
        dateCourse: dateIso,
        reunion: numR,
        course: numC,
        source: 'PMU_PROGRAMME',
        hippodrome: hippodrome,
        libelle: libelle,
        discipline: discipline,
        distance: distance > 0 ? distance : null,
        categorie: categorie,
        etatTerrain: etatTerrain,
        nbParticipants: nbParticipants,
        arrivee: arrivee,
        statut: statut,
      );
    } catch (e) {
      if (kDebugMode) debugPrint('[ZoneTurf] course non persistée : $e');
    }
  }

  /// `DDMMYYYY` → `AAAA-MM-JJ`. Rend `''` si la forme n'est pas reconnue :
  /// aucune date n'est inventée.
  static String _isoDepuisDdmmyyyy(String d) {
    final s = d.trim();
    if (s.length != 8) return '';
    final jour = int.tryParse(s.substring(0, 2));
    final mois = int.tryParse(s.substring(2, 4));
    final annee = int.tryParse(s.substring(4, 8));
    if (jour == null || mois == null || annee == null) return '';
    if (mois < 1 || mois > 12 || jour < 1 || jour > 31) return '';
    return '${annee.toString().padLeft(4, '0')}-'
        '${mois.toString().padLeft(2, '0')}-'
        '${jour.toString().padLeft(2, '0')}';
  }

  /// Arrivée officielle lue sur le JSON de course, via le mécanisme DÉJÀ
  /// VALIDÉ `ArriveeOfficielleService.lireOrdreArrivee` (qui préserve les ex
  /// æquo et REFUSE une structure partielle plutôt que de stocker une arrivée
  /// incomplète présentée comme complète).
  ///
  /// Rend `null` si la course n'a pas encore d'arrivée : c'est le cas NORMAL
  /// d'une course à venir.
  static String? _arriveeDepuisJson(Map<String, dynamic> c) {
    try {
      final groupes = ArriveeOfficielleService.lireOrdreArrivee(
          c['ordreArrivee']);
      if (groupes == null || groupes.isEmpty) return null;
      return jsonEncode(groupes);
    } catch (_) {
      return null;
    }
  }

  static Future<void> _persisterIdentites(
    List<ZtPartant> partants,
    String discipline,
    String hippodrome,
  ) async {
    if (partants.isEmpty) return;
    try {
      for (final ZtPartant p in partants) {
        if (p.nom.trim().isEmpty) continue;
        await ResolveurIdentite.instance.enregistrerCheval(
          nom: p.nom,
          idFournisseur: p.idFournisseur,
          // ⚠️ AUCUNE année de naissance n'est fournie : le PMU n'en publie
          //    pas, et l'âge n'en donne qu'une approximation à ±1 an. Passer
          //    cette approximation ferait prendre au mécanisme `composite` une
          //    déduction pour une preuve, ce qui créerait deux identités pour
          //    le même cheval. On reste donc explicitement au niveau permis.
          anneeNaissance: null,
          disciplineObservee: discipline,
        );
        await ResolveurIdentite.instance.enregistrerEntitesDuPartant(
          discipline: discipline,
          personne: p.driver,
          entraineur: p.entraineur,
          hippodrome: hippodrome,
        );
      }
    } catch (e) {
      if (kDebugMode) debugPrint('[ZoneTurf] identités non persistées : $e');
    }
  }

  static Future<void> _persisterAssociationsEntraineur(
    String dateStr,
    int numR,
    int numC,
    Map<String, String> associations, {
    Map<String, String> nomPourNumero = const <String, String>{},
    Map<String, String> idPourNumero = const <String, String>{},
    String discipline = '',
  }) async {
    if (associations.isEmpty) return;
    try {
      for (final e in associations.entries) {
        final nomCheval = (nomPourNumero[e.key] ?? '').trim();
        await CorpusPerformancesService.instance
            .enregistrerAssociationEntraineur(
          dateStr: dateStr,
          numR: numR,
          numC: numC,
          idCheval: nomCheval.isNotEmpty ? nomCheval : 'numPmu:${e.key}',
          nomEntraineur: e.value,
          discipline: discipline,
          // ★ IDENTITÉ FOURNISSEUR TRANSMISE (D-11).
          //   `idCheval` PMU = '<nom>-<mère>-<père>' (471/471 mesurés). Elle
          //   est conservée à côté de l'identité interne, jamais fusionnée :
          //   elle permet de trancher les homonymes que le nom ne distingue pas.
          idFournisseur: (idPourNumero[e.key] ?? '').trim(),
        );
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[ZoneTurf] associations entraîneur non persistées : $e');
      }
    }
  }

  /// ★ CHANTIER ALIMENTATION — MEILLEUR CHRONO CONNU À LA DISTANCE DE LA COURSE.
  ///
  /// Construit la chaîne `M'SS` (ou `M'SS"d` en dixièmes de trot) attendue par
  /// `ZtPartant.recordEnSecondes`, à partir des chronos INDIVIDUELS réellement
  /// conservés dans l'historique du cheval.
  ///
  /// ──────────────────────────────────────────────────────────────────────────
  ///  RÈGLES, TOUTES MESURÉES
  ///
  ///  1. DISTANCE STRICTEMENT IDENTIQUE. Aucune tolérance. Sur 359 chevaux
  ///     ayant couru ≥2 distances distinctes, `reductionKilometrique` varie de
  ///     −32,7 % à +37,3 % (médiane +1,73 %) : mélanger deux distances
  ///     fabriquerait un chrono jamais réalisé. La tolérance de 500 m testée
  ///     précédemment est ABANDONNÉE (§7).
  ///
  ///  2. CHRONO INDIVIDUEL SEULEMENT. `reductionKm` provient de l'entrée
  ///     `itsHim`, donc du cheval lui-même. `tempsDuPremier` n'est JAMAIS lu
  ///     ici : l'attribuer au cheval serait une donnée fabriquée (§7).
  ///
  ///  3. ANTÉRIORITÉ STRICTE. Une course passée dont la date n'est pas
  ///     strictement antérieure au départ de la course analysée est écartée.
  ///     `coursesCourues` ne contient que des courses déjà courues, mais on ne
  ///     fait pas reposer l'absence de fuite temporelle sur une convention.
  ///
  ///  4. ⚠️ CE N'EST PAS UN « RECORD OFFICIEL ». C'est la meilleure
  ///     performance CONNUE dans notre historique. Aucun libellé de l'app ne
  ///     doit prétendre le contraire.
  ///
  ///  5. ABSENCE = ABSENCE. Si aucune course passée n'a la même distance, la
  ///     chaîne vide est rendue et `_scoreRecord` garde sa neutralité de 50.0.
  ///     Aucune valeur n'est inventée, aucune distance n'est extrapolée.
  ///
  ///  6. AU MOINS 1 COURSE. Une seule mesure individuelle suffit à établir une
  ///     performance connue : c'est un FAIT, pas une estimation statistique.
  ///     Le seuil de fiabilité de 3 s'applique aux TAUX (jockey), pas aux faits.
  static String _recordDepuisHistorique(
    _HistoCheval? histo,
    int distanceCourse,
    DateTime departCourse,
  ) {
    if (histo == null || histo.courses.isEmpty) return '';
    if (distanceCourse <= 0) return '';

    int? meilleurRkMs;
    for (final c in histo.courses) {
      // 1. Distance strictement identique.
      if (c.distance != distanceCourse) continue;
      // 3. Antériorité stricte.
      if (!c.estAdmissibleAvant(departCourse)) continue;
      // 2. Chrono individuel réellement publié.
      final rk = c.reductionKm;
      if (rk == null || rk <= 0) continue;
      if (meilleurRkMs == null || rk < meilleurRkMs) meilleurRkMs = rk;
    }
    if (meilleurRkMs == null) return '';

    // Chrono de course = RK (ms/km) × kilomètres parcourus.
    final double km = distanceCourse / 1000.0;
    final double chronoMs = meilleurRkMs * km;
    final int totalDixiemes = (chronoMs / 100).round();
    final int minutes = totalDixiemes ~/ 600;
    final int secondes = (totalDixiemes % 600) ~/ 10;
    final int dixiemes = totalDixiemes % 10;

    final String sec = secondes.toString().padLeft(2, '0');
    if (dixiemes == 0) return "$minutes'$sec";
    return "$minutes'$sec\"$dixiemes";
  }

  /// ★ AUDIT 25/12/2026 — CONSTAT A17 : ADMISSIBILITÉ TEMPORELLE DE L'HISTORIQUE.
  ///
  /// DÉFAUT MESURÉ : cette fonction parcourait `histo.courses` SANS aucun
  /// contrôle de date. `_recordDepuisHistorique` filtrait (`isBefore`), elle
  /// non — et `coursesCourues` n'est PAS garanti ne contenir que des courses
  /// passées : la garantie reposait sur une CONVENTION de l'API, pas sur une
  /// vérification. Une performance datée APRÈS le départ de la course analysée
  /// entrait donc dans le taux de victoire du jockey.
  ///
  /// CORRECTIF : le même prédicat que le témoin déjà validé — antériorité
  /// STRICTE au départ (`c.dateLocale.isBefore(departCourse)`). Une course
  /// datée le jour du départ est donc exclue : elle n'est pas un antécédent
  /// établi au moment où le pronostic est produit.
  /// ⚠️ Aucune formule, aucun seuil (ni `_kMinCoursesJockey`) n'est touché.
  static String _statsJockeyDepuisHistorique(
    _HistoCheval? histo,
    String nomJockey,
    DateTime departCourse,
  ) {
    if (histo == null || histo.courses.isEmpty) return '';
    final jk = nomJockey.trim().toUpperCase();
    if (jk.isEmpty) return '';

    int nbCourses = 0;
    int nbVict = 0;
    int nbTop3 = 0;
    for (final c in histo.courses) {
      // ★ A17 : une observation postérieure (ou contemporaine) au départ de
      //   la course analysée n'est pas un antécédent : elle est exclue.
      if (!c.estAdmissibleAvant(departCourse)) continue;
      final j = c.nomJockey.trim().toUpperCase();
      if (j.isEmpty) continue;
      // Comparaison sur le nom COMPLET, sans fusion d'homonymes : deux
      // patronymes identiques restent une seule clé, ce qui est une limite
      // assumée (D-11) plutôt qu'une fusion devinée.
      if (j != jk) continue;
      nbCourses++;
      if (c.place == 1) nbVict++;
      if (c.place >= 1 && c.place <= 3) nbTop3++;
    }
    if (nbCourses < _kMinCoursesJockey) return '';

    final pctVic = (nbVict / nbCourses * 100.0).round();
    final pctPlc = (nbTop3 / nbCourses * 100.0).round();
    return '${nomJockey.trim()}|$pctVic|$pctPlc';
  }

  /// ★ AUDIT 25/12/2026 — CONSTAT A17 : la statistique de terrain est agrégée
  /// sur des courses ANTÉRIEURES à la course analysée, et sur elles seules.
  /// Défaut mesuré : aucun contrôle de date n'était appliqué ici ; une course
  /// datée après le départ entrait dans `statsTerrainCsv`.
  static String _statsTerrainDepuisHistorique(
    _HistoCheval? histo,
    DateTime departCourse,
  ) {
    if (histo == null || histo.courses.isEmpty) return '';

    final parTerrain = <String, List<int>>{}; // clé → [nbC, nbV, nbT3]
    for (final c in histo.courses) {
      // ★ A17 : antériorité stricte exigée.
      if (!c.estAdmissibleAvant(departCourse)) continue;
      if (c.etatTerrain.trim().isEmpty) continue;
      final norm = _normaliserTerrainPourStockage(c.etatTerrain);
      if (norm.isEmpty) continue;
      final acc = parTerrain.putIfAbsent(norm, () => <int>[0, 0, 0]);
      acc[0]++;
      if (c.place == 1) acc[1]++;
      if (c.place >= 1 && c.place <= 3) acc[2]++;
    }
    if (parTerrain.isEmpty) return '';

    final buf = StringBuffer();
    parTerrain.forEach((terrain, acc) {
      if (buf.isNotEmpty) buf.write(';');
      buf.write('$terrain|${acc[0]}|${acc[1]}|${acc[2]}');
    });
    return buf.toString();
  }

  /// Normalisation IDENTIQUE à `ZtPartant._normaliserTerrain`
  /// (`zt_models.dart`). Elle est dupliquée ici parce que le producteur ne
  /// peut pas importer la méthode privée du modèle ; toute divergence rendrait
  /// la comparaison d'égalité stricte de `scoreTerrain` inopérante.
  /// ⚠️ Toute modification doit être répercutée des DEUX côtés.
  /// Normalisation de l'ÉTAT de terrain, côté HISTORIQUE (courses passées).
  ///
  /// ★ CHANTIER ALIMENTATION — CORRECTION DE COHÉRENCE DE CONVERSION.
  ///
  /// ⚠️ DÉFAUT MESURÉ. Ce normaliseur et `_normaliserTerrainPmu` produisaient
  ///    des clés DIFFÉRENTES pour la même chaîne publiée, ce qui rendait la
  ///    comparaison d'égalité stricte de `scoreTerrain` impossible dans deux
  ///    cas sur les treize valeurs réellement observées :
  ///      • « Très lourd » : ici `lourd` (la branche « tres » teste 'tres', pas
  ///        'très'), côté PMU `tres_lourd` → deux clés pour un même état ;
  ///      • « PSF Standard » : ici `psf_standard`, côté PMU `bon` (branche
  ///        `standard`/`normal`), soit une CORRESPONDANCE ARBITRAIRE entre une
  ///        piste synthétique et un terrain naturel — ce que le §11 interdit.
  ///
  ///    Mesure du pipeline complet (3 normaliseurs, 13 valeurs réelles) :
  ///    **2 désaccords sur 13** avant correction.
  ///
  /// ⚠️ CE QUI EST CORRIGÉ, ET CE QUI NE L'EST PAS.
  ///    Corrigé : les deux côtés produisent désormais la MÊME clé pour la même
  ///    entrée (« très lourd » → `tres_lourd`, « PSF Standard » →
  ///    `psf_standard`). C'est une correction de CONVERSION, pas de barème.
  ///    NON corrigé, volontairement : aucune fusion entre la NATURE de piste
  ///    (`gazon`, `herbe`, `pouzzolane`, produite par `typePiste`) et l'ÉTAT du
  ///    terrain (`bon`, `souple`, `psf_standard`…). Ce sont deux notions
  ///    distinctes : les confondre serait exactement la correspondance
  ///    arbitraire que le §11 proscrit. La conséquence est assumée et déclarée
  ///    dans le rapport : quand seul `typePiste` est publié (pas de
  ///    `penetrometre`), `scoreTerrain` reste légitimement neutre.
  static String _normaliserTerrainPourStockage(String t) {
    final l = t.toLowerCase();
    if (l.contains('très lourd') || l.contains('tres lourd')) return 'tres_lourd';
    if (l.contains('lourd')) return 'lourd';
    if (l.contains('souple')) return 'souple';
    if (l.contains('bon')) return 'bon';
    if (l.contains('sable')) return 'sable';
    // Une piste synthétique est CONSERVÉE comme telle : elle n'est ni « bon »
    // ni « sable ». La clé doit rester alignée sur `_normaliserTerrainPmu`.
    if (l.contains('psf')) return l.replaceAll(' ', '_');
    if (l.contains('piste')) return 'sable';
    return l.replaceAll(' ', '_');
  }

  /// Clé de comparaison d'hippodrome : minuscules, sans accents, sans espaces
  /// superflus. « PORNICHET » et « Pornichet » désignent le même lieu.
  static String _cleHippodrome(String s) {
    const accents = {
      'à': 'a', 'â': 'a', 'ä': 'a', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
      'î': 'i', 'ï': 'i', 'ô': 'o', 'ö': 'o', 'ù': 'u', 'û': 'u', 'ü': 'u',
      'ç': 'c', 'œ': 'oe', 'æ': 'ae',
    };
    var t = s.toLowerCase().trim();
    accents.forEach((k, v) => t = t.replaceAll(k, v));
    t = t.replaceAll('-', ' ').replaceAll("'", ' ');
    return t.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  /// Décide si le libellé d'hippodrome d'une course PASSÉE désigne le MÊME
  /// hippodrome que celui de la course du jour.
  ///
  /// ⚠️ DÉFAUT MESURÉ ET CORRIGÉ — L'ÉGALITÉ STRICTE NE FONCTIONNE PAS.
  ///
  ///   Les deux sources PMU n'emploient pas la même convention de nommage :
  ///
  ///     • `/programme/{date}` → `hippodrome.libelleCourt`
  ///         « VINCENNES », « LE BOUSCAT », « BORELY », « SAINT GALMIER »
  ///     • `/performances-detaillees` → `coursesCourues[].hippodrome`
  ///         « PARIS-VINCENNES », « BORDEAUX-LE BOUSCAT »,
  ///         « MARSEILLE-BORELY », « LYON-PARILLY », « PARISLONGCHAMP »
  ///
  ///   MESURE sur le corpus de 309 courses / 10 journées (26-27/11/2026) :
  ///     • égalité stricte : 706 correspondances sur 16 579 courses passées
  ///       = **4,3 %** ; **57 %** des courses du corpus n'obtenaient AUCUNE
  ///       correspondance ⇒ `statsHippodromeCsv` restait vide ⇒ critère
  ///       `hippodrome` neutre (50.0) même quand l'historique existait.
  ///
  ///   RÈGLE RETENUE, ET MESURÉE AVANT D'ÊTRE ÉCRITE — inclusion d'ensembles
  ///   de JETONS (l'un des deux ensembles de mots contient l'autre) :
  ///     • couverture : **26 / 27** libellés d'hippodrome du corpus ;
  ///     • ambiguïtés (un libellé historique qui désignerait PLUSIEURS
  ///       hippodromes du jour) : **0** ;
  ///     • seul cas non couvert : « LA CÉPIÈRE », absent du corpus
  ///       d'historiques — donc non mesurable, laissé explicitement non résolu
  ///       (le critère reste neutre) plutôt que rapproché par approximation.
  ///
  ///   ⚠️ AUCUNE STATISTIQUE GÉOGRAPHIQUE N'EST INVENTÉE ICI (§6) : on ne
  ///      fusionne que deux libellés qui désignent le même lieu par inclusion
  ///      de jetons, sans table de correspondance écrite à la main.
  static bool _memeHippodrome(String libelleHistorique, String libelleJour) {
    final a = _cleHippodrome(libelleHistorique);
    final b = _cleHippodrome(libelleJour);
    if (a.isEmpty || b.isEmpty) return false;
    if (a == b) return true;
    final ja = a.split(' ').where((String w) => w.isNotEmpty).toSet();
    final jb = b.split(' ').where((String w) => w.isNotEmpty).toSet();
    if (ja.isEmpty || jb.isEmpty) return false;
    return ja.containsAll(jb) || jb.containsAll(ja);
  }

  /// Musique filtrée sur les courses passées à ±100 m de la distance du jour.
  ///
  /// FORMAT PRODUIT : `"distance:musique,distance:musique,..."` — exactement
  /// celui que `IaPronosticEngine._scoreDistanceSpecialite` sait lire
  /// (`entry.split(':')`, tolérance ±100 m) et que
  /// `ZtPartant.scoreFormeDistanceSpecifique` sait décoder comme une musique.
  ///
  /// ⚠️ CE FORMAT A ÉTÉ **MESURÉ**, PAS SUPPOSÉ. Une de mes affirmations
  ///    antérieures prétendait ce format « inanalysable ». C'était une
  ///    déduction de lecture, et elle était FAUSSE : mesuré par le test
  ///    `test/audit_dist_spec_format_test.dart` (F1), la musique préfixée
  ///    `"1700:0p9p4p4p0p6p7p"` donne EXACTEMENT le même score que la musique
  ///    nue (`43.26315789473684` dans les deux cas). Le préfixe est neutre.
  ///
  /// ⚠️ La musique d'une course passée est RECONSTRUITE à partir de la place
  ///    réelle, et non recopiée d'un champ texte : `coursesCourues` ne publie
  ///    pas la musique de chaque course, seulement la place. Le token produit
  ///    est `{place}{lettre de discipline}` — c'est la forme exacte d'une
  ///    musique PMU (`1a`, `3p`, `0m`…). Une place non classée produit `0`.
  /// ★ AUDIT 25/12/2026 — CONSTAT A17 : la musique filtrée par distance est
  /// construite sur des courses ANTÉRIEURES. Défaut mesuré : aucun contrôle de
  /// date — une performance postérieure au départ produisait un token de
  /// musique, c'est-à-dire une information future présentée comme un antécédent.
  static String _musiqueDistDepuisHistorique(
    _HistoCheval? histo,
    int distanceCourse,
    DateTime departCourse,
  ) {
    if (histo == null || histo.courses.isEmpty || distanceCourse <= 0) {
      return '';
    }
    final buf = StringBuffer();
    for (final c in histo.courses) {
      // ★ A17 : antériorité stricte exigée.
      if (!c.estAdmissibleAvant(departCourse)) continue;
      if (c.distance <= 0) continue;
      if ((c.distance - distanceCourse).abs() > 100) continue;
      final lettre = _lettreDisciplineMusique(c.discipline);
      if (lettre.isEmpty) continue;
      if (buf.isNotEmpty) buf.write(',');
      buf.write('${c.distance}:${c.place}$lettre');
    }
    return buf.toString();
  }

  /// Lettre de discipline au format musique PMU.
  /// `a` = attelé, `m` = monté, `p` = plat, `h` = haies, `s` = steeple,
  /// `c` = cross. Chaîne vide pour une discipline non identifiable : aucun
  /// token n'est alors produit, plutôt qu'un token faux.
  static String _lettreDisciplineMusique(String disciplinePmu) {
    final d = disciplinePmu.toUpperCase();
    if (d.contains('ATTELE')) return 'a';
    if (d.contains('MONTE')) return 'm';
    if (d.contains('PLAT')) return 'p';
    if (d.contains('HAIE')) return 'h';
    if (d.contains('STEEPLE')) return 's';
    if (d.contains('CROSS')) return 'c';
    return '';
  }

  /// Compteur de jours de repos depuis la dernière course EFFECTIVEMENT
  /// disputée avant la course analysée.
  ///
  /// ⚠️ EXIGENCES DU §5 RESPECTÉES :
  ///  • la date retenue est la PLUS RÉCENTE des courses passées publiées ;
  ///  • une inscription, un non-partant ou une course future ne peuvent pas y
  ///    figurer, car `coursesCourues` ne contient que des courses courues ;
  ///  • un cheval DÉBUTANT (aucune course passée) ne reçoit PAS zéro : la
  ///    méthode renvoie `null`, et l'appelant conserve alors 0 — valeur que
  ///    `ZtPartant.scoreRepos` traite comme « inconnu ⇒ neutre 50.0 »
  ///    (`if (joursRepos <= 0) return 50.0`). Aucun zéro arbitraire n'est
  ///    fabriqué pour représenter une donnée absente.
  static int? _joursReposDepuisHistorique(
    _HistoCheval? histo, {
    DateTime? dateReference,
  }) {
    // ★ AUDIT 25/12/2026 — CONSTAT A17 : la date retenue est la plus récente
    //   des courses ANTÉRIEURES au départ (voir `dateDerniereCourseAvant`).
    //   L'ancien `dateDerniereCourse` prenait le maximum SANS borne : une
    //   entrée postérieure au départ rendait `jours < 0`, donc `null`, et
    //   effaçait l'antécédent légitime.
    final ref = dateReference ?? DateTime.now();
    final d = histo?.dateDerniereCourseAvant(ref);
    if (d == null) return null;
    // ★ AUDIT 24/12/2026 — CONSTAT A16 : la référence est la DATE DE LA COURSE
    //   analysée (`dateReference`), et non `DateTime.now()`. Sans date de
    //   référence fournie on retombe — par défaut — sur « maintenant »,
    //   comportement historique conservé pour les appelants qui ne la portent
    //   pas. Différence SIGNÉE : une course passée datée APRÈS la référence
    //   donne `jours < 0` et est REFUSÉE (`null`), jamais convertie en repos
    //   positif par `.abs()`.
    final jours = ref.difference(d).inDays;
    if (jours < 0 || jours > 2000) return null;
    return jours;
  }

  static String _dateToStr(DateTime d) {
    return '${d.day.toString().padLeft(2, '0')}'
        '${d.month.toString().padLeft(2, '0')}'
        '${d.year}';
  }
}

// ══════════════════════════════════════════════════════════════════════
//  HISTORIQUES DÉTAILLÉS PMU — DÉCODAGE DE `performances-detaillees/pretty`
// ══════════════════════════════════════════════════════════════════════
//
//  ORIGINE DES DONNÉES — établie par mesure, pas par documentation.
//
//  Requête mesurée (HTTP 200, 46 675 octets pour R2C1 du 26/11/2026) :
//    GET /programme/{JJMMAAAA}/R{n}/C{n}/performances-detaillees/pretty
//        ?specialisation=INTERNET
//
//  Structure racine mesurée : `{'allure': 'GALOP'|'TROT', 'participants': [...]}`
//
//  Un élément de `participants` porte EXACTEMENT trois clés :
//    numPmu (int), nomCheval (String), coursesCourues (List)
//
//  Un élément de `coursesCourues` porte :
//    date            (int)  — timestamp en MILLISECONDES, minuit LOCAL encodé
//                             en UTC. Mesure : 1794610800000 → 2026-11-13T23:00Z
//                             avec `timezoneOffset` 3600000 ms ⇒ 14/11/2026
//                             00:00 heure locale. La date locale s'obtient par
//                             `DateTime.fromMillisecondsSinceEpoch(date + offset, isUtc: true)`.
//    timezoneOffset  (int)  — décalage en millisecondes
//    hippodrome      (String) — libellé COURT réel (« PORNICHET »). Mesuré 100 %
//                             de présence sur 9 courses / 4 disciplines.
//    nomPrix         (String)
//    discipline      (String) — 'PLAT' | 'STEEPLE_CHASE' | ... (majuscules)
//    allocation      (int)
//    distance        (int)  — en MÈTRES
//    nbParticipants  (int)
//    tempsDuPremier  (int)  — MILLISECONDES du vainqueur (106 660 ms sur 1 700 m)
//    etatTerrain     (String) — ÉTAT du terrain (« PSF Standard », « Bon »…).
//                             Couverture mesurée : 100 % en Plat/Obstacle/Cross,
//                             mais seulement 1 à 5 % en Trot. Le décodage ci-dessous
//                             ne fabrique donc RIEN en trot : il laisse vide.
//    participants    (List) — les partants de CETTE course passée, chacun avec :
//        numPmu, place {place, rawValue, statusArrivee}, nomCheval, nomJockey,
//        poidsJockey (kg, réel), corde (int), distanceAvecPrecedent,
//        itsHim (bool) ← identifie LE cheval étudié, reductionKilometrique (int),
//        distanceParcourue, oeillere
//
//  ⚠️ `reductionKilometrique` — DOCUMENTATION CORRIGÉE APRÈS MESURE.
//     Ce commentaire affirmait trois choses ; deux étaient FAUSSES et sont
//     rectifiées ici, chiffres à l'appui (fixtures réelles : 44 courses,
//     1 938 courses passées, 1 710 courses porteuses de la donnée).
//
//     ✅ VRAI : l'unité est la MILLISECONDE PAR KILOMÈTRE.
//        Preuve : pour le vainqueur, `RK × (distance / 1000)` redonne
//        `tempsDuPremier` à 2 % près sur 1 707 / 1 710 courses (99,8 %),
//        ratio médian 0,999935. Les 3 écarts sont une unique course de
//        4 600 m, dont le `tempsDuPremier` paraît mal publié.
//
//     ❌ FAUX : « du VAINQUEUR ». Le champ est porté par CHAQUE partant.
//        Il est même le plus souvent distinct d'un partant à l'autre :
//        sur 1 710 courses, les valeurs sont DISTINCTES dans 1 643 cas et
//        identiques dans 67 seulement.
//
//     ❌ FAUX : « IDENTIQUE pour tous les partants d'une même course : ce
//        n'est donc PAS une donnée individuelle. » C'est exactement
//        l'inverse. Chaque partant a la sienne : c'est une donnée
//        INDIVIDUELLE, et c'est bien ce que le décodeur conserve désormais
//        dans `_CoursePassee.reductionKm` (entrée `itsHim`).
//
//     ⚠️ CE QUE CE CHAMP N'EST PAS : un record. C'est un temps ramené au
//        kilomètre, obtenu dans une course donnée, à une distance donnée. Il
//        ne devient jamais « le record du cheval » par simple conversion.
//
//     ⚠️ RELATION MESURÉE AVEC LA DISTANCE — c'est ce qui interdit une
//        conversion naïve. Sur 359 chevaux ayant couru au moins deux
//        distances distinctes, le RK est plus ÉLEVÉ à la distance longue
//        dans 241 cas et plus bas dans 117 (médiane +1,73 %, moyenne
//        +2,18 %, étendue −32,7 % à +37,3 %). Projeter linéairement
//        `RK × (d_course / 1000)` déplacerait donc le chrono de 0 % à 27 %
//        selon la distance : ce n'est pas fait, voir `_chronoDeReference`.
//
//  ⚠️ `participants` d'une course passée est TRONQUÉ par le PMU : mesuré
//     6 entrées pour `nbParticipants = 12`. La liste n'est donc pas exhaustive,
//     MAIS elle contient toujours l'entrée marquée `itsHim = true` dès lors que
//     le cheval étudié a bien participé. C'est cette entrée, et elle seule, qui
//     est utilisée pour déterminer place / victoire / top 3 / chrono / jockey.
// ══════════════════════════════════════════════════════════════════════

/// Une course passée d'un cheval, réduite à ce qui est réellement exploitable
/// par les critères existants. Aucun champ dérivé n'est stocké.
class _CoursePassee {
  /// Date LOCALE de la course (heure locale, sans fuseau stocké).
  final DateTime dateLocale;

  /// Libellé court de l'hippodrome (« PORNICHET »). Chaîne vide si absent.
  final String hippodrome;

  /// Discipline PMU brute, en majuscules (« PLAT », « ATTELE », « MONTE »…).
  final String discipline;

  /// Distance en mètres. 0 si absente.
  final int distance;

  /// État du terrain tel que publié (« PSF Standard », « Bon »…).
  /// Chaîne VIDE si le PMU ne le publie pas (cas majoritaire en trot).
  final String etatTerrain;

  /// Place réelle du cheval étudié à cette course (0 si non classé / absent).
  final int place;

  /// ★ CHANTIER ALIMENTATION — RÉDUCTION KILOMÉTRIQUE INDIVIDUELLE DU CHEVAL.
  ///
  /// Unité VÉRIFIÉE : MILLISECONDES PAR KILOMÈTRE. Mesure sur les fixtures
  /// réelles (1 938 courses passées, 44 courses) : en reconstruisant le temps
  /// du vainqueur par `RK × (distance / 1000)`, on retrouve `tempsDuPremier`
  /// à 2 % près sur **1 707 / 1 710** vainqueurs (ratio médian 0,999935). Les
  /// 3 écarts sont une seule et même course de 4 600 m.
  ///
  /// ⚠️ CE CHAMP EST INDIVIDUEL, contrairement à ce qu'affirmait le
  ///    commentaire de ce fichier avant correction. Mesure : sur 1 710
  ///    courses porteuses de la donnée, les valeurs des partants sont
  ///    DISTINCTES dans 1 643 cas et identiques dans 67 seulement. Ce n'est
  ///    donc ni un temps par course, ni la seule valeur du vainqueur.
  ///
  /// ⚠️ C'est un TEMPS RAMENÉ AU KILOMÈTRE, pas un écart à un record. Il ne
  ///    doit jamais être présenté comme « le record du cheval ».
  ///
  /// `null` quand le PMU ne le publie pas : mesuré 1 413 / 1 938 entrées
  /// `itsHim` (72,9 %). Aucune valeur n'est inventée pour combler le reste.
  final int? reductionKm;

  /// ★ CHANTIER ALIMENTATION — JOCKEY/DÉRIVÉ RÉELLEMENT ASSOCIÉ À CE CHEVAL
  /// SUR CETTE COURSE PASSÉE.
  ///
  /// Source : `coursesCourues[].participants[nomJockey]`, présent sur
  /// **1 937 / 1 938** entrées `itsHim` (99,9 %). Cette association est DATÉE :
  /// elle ne prétend jamais que le jockey actuel a toujours monté ce cheval.
  ///
  /// Chaîne VIDE si le PMU ne publie pas l'information. Une absence n'est
  /// jamais convertie en valeur.
  final String nomJockey;

  /// ★★★ AUDIT 25/12/2026 — CONSTAT A17, TROISIÈME PASSE : LA DATE PORTÉE PAR
  ///     UNE `_CoursePassee` EST UNE DATE CIVILE NUE, TOUJOURS.
  ///
  /// ── CE QUI A ÉTÉ SUPPRIMÉ, ET POURQUOI ──────────────────────────────────
  /// Un champ `heureFiable` existait ici. Il pouvait valoir `true` soit parce
  /// que la composante horaire était ≠ minuit (déduction sur la valeur), soit
  /// parce qu'un champ `heureDepart`/`heure`/`startTime`/`postTime` était
  /// PRÉSENT dans le JSON (déduction sur la présence) — deux preuves qui n'en
  /// sont pas : un champ présent ne démontre ni sa validité, ni qu'il
  /// correspond à l'instant réellement décodé (le décodeur lit `date` +
  /// `timezoneOffset`).
  ///
  /// [MESURÉ] 1 938 / 1 938 dates historiques des fixtures réelles à
  /// 00:00:00 heure locale ; AUCUN champ horaire dans `coursesCourues[]`.
  /// ⇒ Le seul prédicat défendable est l'ANTÉRORITÉ STRICTE DU JOUR CIVIL.
  ///
  /// ── ADMISSIBILITÉ TEMPORELLE — CONTRAT DÉFINITIF EN QUATRE CAS ──────────
  ///   1. jour civil STRICTEMENT antérieur ........ ADMIS ;
  ///   2. jour civil postérieur ................... INADMISSIBLE ;
  ///   3. même jour (quelle que soit la composante horaire) ⇒ EXCLU, car
  ///      l'antériorité n'est pas démontrée par une date civile ;
  ///   4. performance de la course analysée ........ exclue par identité.
  ///
  /// ⚠️ La règle est portée par la DONNÉE (sa précision réelle), pas par
  ///    l'écran ni par un appelant. Tous les consommateurs partagent ce
  ///    même prédicat : aucune règle temporelle contradictoire n'est
  ///    dupliquée. Aucune heure n'est inventée, aucune date n'est modifiée.
  bool estAdmissibleAvant(DateTime departCourse) {
    // Seule la DATE CIVILE est connue : on compare les JOURS CIVILS,
    // strictement. Un même jour n'est pas une antériorité démontrée.
    final jourPerf =
        DateTime(dateLocale.year, dateLocale.month, dateLocale.day);
    final jourRef =
        DateTime(departCourse.year, departCourse.month, departCourse.day);
    return jourPerf.isBefore(jourRef);
  }

  _CoursePassee({
    required this.dateLocale,
    required this.hippodrome,
    required this.discipline,
    required this.distance,
    required this.etatTerrain,
    required this.place,
    this.reductionKm,
    this.nomJockey = '',
  });
}

/// Historique décodé d'UN cheval pour UNE course.
class _HistoCheval {
  final String nomCheval;
  final List<_CoursePassee> courses;

  _HistoCheval({required this.nomCheval, required this.courses});

  /// Dernière course EFFECTIVEMENT disputée avant la course analysée.
  ///
  /// ⚠️ Le PMU ne publie dans `coursesCourues` que des courses PASSÉES et
  ///    déjà courues : une inscription, un non-partant ou une course future
  ///    n'y figure pas. Il n'y a donc rien à filtrer d'autre que les entrées
  ///    dont la date est illisible. Le tri est décroissant sur la date.
  DateTime? get dateDerniereCourse {
    DateTime? d;
    for (final c in courses) {
      if (d == null || c.dateLocale.isAfter(d)) d = c.dateLocale;
    }
    return d;
  }

  /// ★ AUDIT 25/12/2026 — CONSTAT A17 : DERNIÈRE COURSE STRICTEMENT ANTÉRIEURE
  /// À [departCourse].
  ///
  /// POURQUOI CETTE VARIANTE EXISTE. `dateDerniereCourse` prend le MAXIMUM des
  /// dates SANS borne : si l'historique contient une entrée postérieure au
  /// départ analysé, ce maximum tombe après le départ, `_joursReposDepuisHistorique`
  /// calcule alors un nombre de jours NÉGATIF, et — par la garde A16
  /// (`jours < 0 ⇒ null`) — rend `null`. Le partant se retrouve alors sans
  /// jours de repos ALORS QU'UN ANTÉCÉDENT LÉGITIME EXISTE.
  ///
  /// ⇒ Le défaut n'est pas seulement la fuite : c'est aussi la PERTE de la
  ///   donnée admissible, causée par la donnée inadmissible. Borner la
  ///   recherche à l'antériorité stricte rend la réponse correcte dans les deux
  ///   sens : la course future n'entre jamais, et l'antécédent légitime n'est
  ///   jamais effacé par elle.
  ///
  /// ⚠️ Aucun calcul n'est inventé : si aucune course n'est antérieure, `null`
  ///    est rendu, et l'appelant conserve 0 (que `scoreRepos` traite en neutre
  ///    50.0) — comportement historique inchangé.
  DateTime? dateDerniereCourseAvant(DateTime departCourse) {
    DateTime? d;
    for (final c in courses) {
      if (!c.estAdmissibleAvant(departCourse)) continue;
      if (d == null || c.dateLocale.isAfter(d)) d = c.dateLocale;
    }
    return d;
  }
}

/// ★ CHANTIER 63 — OPÉRATION DE CHARGEMENT EN VOL, ÉTIQUETÉE PAR GÉNÉRATION.
///
/// Cette classe existe pour porter DEUX garanties que la table
/// `Map<String, Future<…>>` ne pouvait pas exprimer :
///
///   1. **Génération** — une demande entrante ne peut être mutualisée que sur
///      une opération engagée dans la MÊME génération de reset. Une opération
///      antérieure à un reset décrit un état aboli : la partager transmettrait
///      à l'appelant neuf un résultat appartenant à l'état que le reset a
///      précisément supprimé.
///
///   2. **Identité** — le retrait du registre ne s'applique que si l'entrée
///      présente est encore CELLE de l'opération qui se termine. Sans cela,
///      une opération ancienne terminée en dernier effacerait du registre
///      l'opération NEUVE de la même date, qui serait alors perdue pour tous
///      les appelants suivants (double requête, voire absence de publication).
///
/// Aucune formule, aucun seuil, aucun poids, aucun critère IA n'est concerné.
class _ChargementEnVol {
  _ChargementEnVol(this.generation) : completer = Completer<List<ZtReunion>>();

  /// Génération de reset au moment de l'ENGAGEMENT de l'opération.
  final int generation;

  /// Issue publiée aux appelants, qu'ils aient émis la requête ou l'aient
  /// partagée. Un échec est transmis TEL QUEL, jamais converti en succès.
  final Completer<List<ZtReunion>> completer;

  Future<List<ZtReunion>> get future => completer.future;
}
