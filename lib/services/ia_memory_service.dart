// ═══════════════════════════════════════════════════════════════════════════
//  IaMemoryService — Mémoire & Auto-apprentissage v4.0 (Lot 1 : ELO + Entraîneur)
//
//  Architecture de l'apprentissage :
//
//  ┌─────────────────────────────────────────────────────────────────────┐
//  │  Pour chaque course avec résultat réel :                            │
//  │                                                                     │
//  │  1. On sait quels chevaux ont BIEN été classés par l'IA             │
//  │  2. Pour chaque critère (Forme, Gains, Cote…) on calcule :          │
//  │     → Score moyen du critère pour les chevaux BIEN classés          │
//  │     → Score moyen du critère pour les chevaux MAL classés           │
//  │  3. Si un critère discrimine bien (bon > mauvais) → augmenter poids │
//  │  4. Si un critère ne discrimine pas (scores similaires) → réduire   │
//  │                                                                     │
//  │  Formule :  Δpoids = lr × (score_bon - score_mauvais) / 100         │
//  │                                                                     │
//  │  NOUVEAU v3 : Poids DISTINCTS par discipline                        │
//  │  → L'IA apprend que la Cote compte plus en Trot,                    │
//  │    que la Forme compte plus en Plat, etc.                           │
//  │                                                                     │
//  │  NOUVEAU v3 : Indice de Confiance Adaptative                        │
//  │  → L'IA signale quand elle est "certaine" vs "incertaine"           │
//  │    selon la variance de ses scores (champ resserré = incertitude)   │
//  │                                                                     │
//  │  C'est l'idée centrale du gradient descent adapté aux courses PMU.  │
//  └─────────────────────────────────────────────────────────────────────┘
//
//  En plus : journal complet des ajustements pour transparence totale.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:async'; // ★ v9.90 : Completer pour _load race condition
import 'dart:collection'; // ★ MANDAT 23/12 §4.1 : file FIFO de la paire stats
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'verdict_place_reglementaire.dart'; // ★ ARB-57 : verdict placé PMU
// ★ ARB-A6 bis — RACCORDEMENT EFFECTIF : le module des non-partants doit être
//   ATTEIGNABLE depuis le calcul des dénominateurs, sinon il reste décoratif.
import 'non_partants_perimetre.dart';
import 'inscrits_course.dart'; // ★ ARB-A6 bis : effectif inscrit officiel
import 'resultat_officiel_repository.dart'; // ★ ARB-A6 bis : statuts officiels
// flutter/material.dart not needed here (foundation.dart suffices)
import 'package:shared_preferences/shared_preferences.dart';
import '../models/zt_models.dart';
import '../utils/date_utils.dart'
    show
        dateDepuisCourseKey,
        estDateCourseCalendaireValide,
        jjmmaaaaDepuisDateStr; // ★ A-2/A-3 · BLOC 3 / LOT 2 — A05/A47

// import 'elo_service.dart'; // ★ v8.0 — utilisé par DataRefreshService, pas ici directement

// ─── Scores bruts par critère pour un cheval donné ───────────────────────────
// Sauvegardés au moment du pronostic pour l'apprentissage ultérieur


// ─── Modèles de données extraits dans ia_memory_models.dart ──────────────────
import 'ia_memory_models.dart';
// ★ §4 — V6 : estimateur de production (logit conditionnel pénalisé).
//   Remplace le gradient heuristique et l'apprentissage par discipline.
import 'recherche/v6_estimateur.dart'
    show ResultatV6, estimerV6, poidsPositifsNormalises;
// ★ §2 — `recreerPronosticsManquants` est un PRODUCTEUR de fiche T0 : il passe
//   par le chemin de décision d'INSTANT (`deciderPari`), pas par la lecture.
import 'recherche/decision_d4_course.dart' show deciderPari;
// ★ É10/§11 — CAPTURE DES PROBABILITÉS À T0.
//   Le module lit le contexte D4 de l'INSTANT (producteur unique) et rend une
//   forme sérialisable, refermée dans `IaPronostic.captureProbabilites`.
//   ⚠️ Il n'importe NI `recalibration_dynamique.dart` NI
//      `calibration_probabilites.dart` (garde R-13.1 intacte).
import 'recherche/capture_probabilites_t0.dart'
    show CaptureProbabilitesT0, capturerProbabilitesT0;
// ★ É10/§11 — la règle OFFICIELLE du nombre de numéros par type de pari.
//   Aucune valeur locale : c'est la même règle que la cascade et la lecture T0.
import 'recommandation_pari_service.dart' show regleNbNumerosPourTypePari;
// ★ É10/§11 — la TABLE de calibration transportée par le lot isolate, et son
//   unique reconstitution intégrale (`depuisJsonComplet`). Aucune table
//   partielle n'est jamais employée.
import 'recherche/seuils_decisionnels_d4.dart'
    show TableCalibrationDecisionnelle;
// ★ C1-a / E1 : archive permanente des pronostics évincés (ÉCRITURE SEULE).
//   Ce service n'est lu par AUCUNE fonction d'apprentissage.
import 'ia_archive_service.dart'
    show IaArchiveService, ArchiveReason, LectureArchiveAvecResultat;
// ★ A6 n° 2-b-1 : LECTURE NON INTRUSIVE de L0 depuis P3, à seule fin de
//   MESURER la disponibilité des arrivées officielles. `arrivee()` est une
//   lecture PURE (copie défensive, arrivee_officielle_service.dart:593-599) :
//   aucun octet écrit, aucune arrivée substituée. Ce service n'importe RIEN
//   de ce fichier (mesuré : ses seuls imports sont dart:async, dart:convert,
//   dart:io, flutter/foundation, shared_preferences et ../utils/date_utils) :
//   aucun cycle d'import n'est créé.
import 'arrivee_officielle_service.dart';
// ★ §6 — LE MAGASIN DE CALIBRATION, pour que la calibration réestimée soit
//   RÉELLEMENT servie aux 12 chemins de décision de production. Sans cet
//   import, `servirTableDecisionnelle` rendait toujours la table livrée.
import 'recalibration_dynamique_store.dart' show MagasinCalibration;
// ★ FINALISATION A6 : décision d'arrivée issue des rapports PMU, partagée par
//   P1 (`analyseJourneeComplete`) et P2 (`fetchArriveeDirecte`) de ce fichier,
//   ainsi que par P4 (`data_refresh_service`) et P5 (`alert_service`).
//   Ce helper est PUR : aucun réseau, aucun disque, aucun état.
import '../data/connaissances/_acquisition/acquisition_pmu.dart';
import 'arrivee_pmu_ordonnee.dart';
import 'arrivee_officielle_prioritaire.dart'; // ★ A6 : L0 prioritaire + décision partagée
import 'ia_pronostic_engine.dart';
import 'ia_audit_cache_service.dart'; // ★ v10.32 : invalidation cache audit
// ★ v10.75b : accès aux gros paris gagnants pour stats (lecture seule, jamais gradient)
import 'quasi_gros_paris_service.dart'
    show IaMemoryPronosticsAccessor, QuasiGrosParisService, GrosPariGagnant;
// ★ v10.77 : repository résultats utilisateur (stats uniquement, jamais gradient)
import 'pronostic_resultats_repository.dart'
    show PronosticResultatsRepository, IssueAjoutResultat; // ★ A38
// ★ v10.80 : suite IA classique — évaluateur unifié + modèle résultat utilisateur
import '../models/quasi_gros_paris_models.dart' show evaluerPariOrdreDesordre;
import '../models/pronostic_resultat_utilisateur.dart' show PronosticResultatUtilisateur;
// ★ BLOC 3 / LOT 6 — A38 : issue nommée des migrations de démarrage.
import '../models/resultat_migration_demarrage.dart';
// ★ R21 §3 (D18) : préservation des données illisibles, ajout seul, sans plafond.
import 'preservation_donnees.dart';
import 'diagnostic_v6.dart';

/// ★ BLOC 3 / LOT 6 — A38 : compte-rendu d'une alimentation du repository.
///
/// Deux nombres, jamais un seul : `nbAjoutes` est ce que le magasin a
/// RÉELLEMENT accepté, `nbRefuses` ce qu'il a refusé. Un `nbAjoutes > 0` avec
/// `nbRefuses > 0` n'autorise PAS à déclarer la migration terminée — le dépôt
/// reste incomplet, même si quelque chose a bien été écrit.
class AlimentationRepositoryResultat {
  const AlimentationRepositoryResultat({
    required this.nbAjoutes,
    required this.nbRefuses,
  });

  final int nbAjoutes;
  final int nbRefuses;

  @override
  String toString() =>
      'AlimentationRepositoryResultat(ajoutes=$nbAjoutes, refuses=$nbRefuses)';
}

/// ★ B5c-P1 : issue d'une écriture protégée.
///
/// Trois états distincts, volontairement :
///  • [ecrite]            — toutes les opérations disque ont abouti ;
///  • [refuseeParReset]   — refusée par la barrière, AUCUNE écriture tentée ;
///  • [refuseeParMagasin] — ★ TG73 : le MAGASIN a refusé (`setXxx` a rendu
///                          `false`, sans lever) — AUCUNE écriture persistée ;
///  • [echec]             — exception réelle pendant l'action disque.
///
/// Un simple `bool` confondrait « refusée » et « échouée », ce qui
/// transformerait une erreur réelle de sauvegarde en refus silencieux.
/// ET un booléen non consommé confondrait « refusée par le magasin » et
/// « écrite » : c'est exactement le défaut TG73.
enum ResultatEcriture { ecrite, refuseeParReset, refuseeParMagasin, echec }

/// ★ BLOC 3 / LOT 6 — A38 (D1) : ISSUE DE LA LECTURE DE L'HISTORIQUE DES
/// PRONOSTICS — celui que `migrerSuiteIAClassiqueSiBesoin()` consomme.
///
/// Un historique ILLISIBLE produisait la MÊME liste vide qu'un historique
/// réellement vide : la migration posait alors son drapeau (`vide`) et le
/// rattrapage des réussites était perdu pour toujours.
enum IssueLectureHistoriqueIA {
  /// Aucune clé d'historique (ni compressée, ni historique) : vraiment vide.
  vide,

  /// Historique décodé, toutes les entrées lisibles.
  valide,

  /// Historique décodé mais au moins une entrée est illisible : des données
  /// sont PERDUES à la lecture. La migration ne doit rien consommer.
  partielle,

  /// Historique non décodable (gzip/base64/JSON invalide) ET aucun fallback
  /// exploitable. Ce n'est PAS un historique vide.
  echec,
}

/// ★ TG73 — marqueur interne : le MAGASIN a refusé l'écriture (`setXxx` a rendu
/// `false`, sans lever). Distinct d'une exception réelle.
class _EcritureRefuseeParMagasin implements Exception {
  _EcritureRefuseeParMagasin(this.cle);
  final String cle;
  @override
  String toString() =>
      'écriture refusée par le magasin pour la clé « $cle »';
}

class IaMemoryService extends ChangeNotifier {
  /// Libellé lisible d'une acquisition, pour les messages destinés à l'utilisateur.
  ///
  /// ⚠️ Chaque cause a son libellé parce que l'action attendue diffère :
  ///    « pas encore publié » invite à attendre, « réseau » invite à vérifier
  ///    la connexion, « illisible » signale un incident de la source. Un
  ///    libellé unique rendrait ces situations indiscernables pour
  ///    l'utilisateur, ce que §2 interdit.
  static String _libelleAcquisition(ReponsePmu reponse) {
    switch (reponse.nature) {
      case NatureReponse.aucuneDonnee:
        return 'résultats PMU pas encore publiés';
      case NatureReponse.reseauIndisponible:
        return 'réseau indisponible';
      case NatureReponse.delaiDepasse:
        return 'délai dépassé';
      case NatureReponse.reponseInvalide:
        return 'réponse PMU illisible';
      case NatureReponse.erreurServeur:
        return 'erreur PMU (HTTP ${reponse.statutHttp ?? "?"})';
      case NatureReponse.nonConfigure:
        return 'acquisition mal configurée';
      case NatureReponse.succes:
        return 'OK';
    }
  }

  static final IaMemoryService _instance = IaMemoryService._();
  static IaMemoryService get instance => _instance;
  IaMemoryService._();

  static const _pronosticsKey   = 'ia_pronostics_v2';
  static const _poidsKey        = 'ia_poids_v3';
  /// ★ §4 — θ V6 persisté (19 coefficients + 19 écarts-types + horodatage).
  ///   Clé DISTINCTE de `_poidsKey` : les poids de production et les
  ///   coefficients du modèle sont deux objets différents, sur deux échelles
  ///   différentes. Les confondre rendrait toute reprise impossible à auditer.
  ///   Aucune migration depuis une installation antérieure : une installation
  ///   neuve n'a pas de θ, et le premier apprentissage le produira.
  static const _thetaV6Key      = 'ia_v6_theta_v1';
  /// ★ R21 §3 (D18) — clé de PRÉSERVATION du dernier blob de poids illisible.
  ///
  /// Reçoit une COPIE EXACTE du texte qui n'a pas pu être désérialisé, au
  /// moment du premier `_save()` qui l'écraserait. Elle n'est JAMAIS relue
  /// pour alimenter l'apprentissage : c'est une pièce de récupération, pas
  /// une source de vérité. Aucune formule ni aucun poids n'en dépend.
  static const _poidsFautifKey  = 'ia_poids_fautif_v1';
  /// ★ R21 §3 (D18) — clé de préservation des SEUILS illisibles.
  /// Distincte de celle des poids : un témoin de seuils ne doit pas se mêler
  /// aux témoins de poids, ils ne se récupèrent pas de la même façon.
  static const _seuilsFautifKey = 'ia_seuils_fautif_v1';
  /// ★ R21 §3 (D18) — clé d'ÉTAT D'INTÉGRITÉ des données d'apprentissage.
  ///
  /// Persiste le fait qu'un chargement a dû repartir de valeurs de secours
  /// parce que le disque était illisible ou partiellement corrompu. Sans cela,
  /// l'état fautif n'existait qu'en RAM : après un redémarrage, plus rien ne
  /// distinguait une table d'usine « apprise » d'une table d'usine de secours.
  ///
  /// N'INFLUENCE AUCUN CALCUL : ce n'est ni un poids, ni un seuil, ni un
  /// critère. C'est un drapeau de traçabilité, comme `_poidsDeserialisesAvecAnomalies`.
  static const _santeApprentissageKey = 'ia_apprentissage_sante_v1';
  /// ★ §6.2 (16/12/2026) — preuve QU'UN HISTORIQUE A DÉJÀ ÉTÉ ARCHIVÉ.
  ///
  /// Posé à `true` au premier archivage effectif (éviction, troncature ou
  /// restauration), jamais effacé. Sa seule fonction est de rendre DÉCIDABLE
  /// la distinction que la consigne §6.2 exige : « une application neuve
  /// disposant naturellement de moins de 600 courses » (marqueur absent) n'est
  /// PAS « une application ayant perdu l'accès à une partie de son
  /// historique » (marqueur présent + lecture impossible).
  ///
  /// Sans lui, une archive illisible sur une application neuve déclencherait
  /// un refus d'apprendre sans objet — mesuré : c'est exactement ce qui
  /// arrivait dans les tests, où `path_provider` n'est pas enregistré.
  ///
  /// ⚠️ N'INFLUENCE AUCUN CALCUL : ni poids, ni seuil, ni θ. C'est un fait de
  ///    traçabilité, comme `ia_apprentissage_sante_v1`.
  static const _marqueurArchiveV6Key = 'ia_v6_archive_alimentee_v1';
  /// ★ §6.3 (16/12/2026) — DATE DE LA DERNIÈRE RÉESTIMATION V6 **RÉUSSIE**.
  ///
  /// ── POURQUOI ─────────────────────────────────────────────────────────────
  /// `_apprendreV6` disposait de TROIS points d'entrée (`enregistrerResultat`,
  /// `analyseJourneeComplete`, `annulerJourneeAtypique`) et pouvait donc être
  /// appelée à chaque course, plusieurs fois par jour. La cadence validée par
  /// l'utilisateur (§5) est HEBDOMADAIRE : la réestimation ordinaire des
  /// pondérations V6 ne doit pas se produire plus d'une fois par semaine.
  ///
  /// Écrite UNIQUEMENT après une estimation menée à son terme (θ écrit,
  /// journal écrit, `_save()` réussi). Un échec ne l'écrit pas : après une
  /// interruption, la réestimation est donc simplement rejouée au démarrage
  /// suivant — c'est la « reprise après interruption ou redémarrage ».
  ///
  /// ⚠️ N'INFLUENCE AUCUN CALCUL. C'est une horloge de cadence, rien de plus.
  static const _derniereReestimationV6Key = 'ia_v6_derniere_reestimation_v1';

  /// Intervalle de la cadence hebdomadaire (7 jours).
  static const Duration kCadenceReestimationV6 = Duration(days: 7);
  /// ★ RECTIFICATION DU 14/12/2026 — MÉCANISMES DE MIGRATION SUPPRIMÉS.
  ///
  /// L'installation repart NEUVE : aucun historique personnel n'est importé.
  /// Deux clés persistées n'existaient que pour cette migration impossible et
  /// ont donc été retirées :
  ///
  ///   · `ia_activation_methodo_v1` — instant où l'appareil avait exécuté pour
  ///     la première fois du code ARB-57. Sa seule fonction était de REFUSER
  ///     la requalification d'observations antérieures à l'installation. Sans
  ///     historique importé, il n'existe aucune observation antérieure : la
  ///     borne protégeait un corpus qui ne sera jamais là, et retardait la
  ///     règle corrigée sur la seule installation qui existera.
  ///
  ///   · `ia_version_methodo_v1` — copie persistée de `kVersionFormuleCriteres`.
  ///     N'était lue par aucun calcul ; sa conservation n'était justifiée que
  ///     comme contrepartie de la borne ci-dessus.
  ///
  /// CE QUI RESTE, ET QUI SUFFIT : la constante `kVersionFormuleCriteres` est
  /// estampillée sur chaque pronostic produit (`versionFormule`) et lue par le
  /// Laboratoire. C'est cela, la traçabilité fonctionnelle exigée : elle dit
  /// quelle formule a produit CETTE observation, sans dépendre d'une date.
  static const _journalKey      = 'ia_journal_v2';
  static const _rapportsKey     = 'ia_rapports_v1';    // ★ Rapports journaliers
  static const _statsTypesKey   = 'ia_stats_types_v1'; // ★ Stats cumulatives par type de pari
  // ★ MANDAT 23/12 (suite) — VENTILATION PAR PRODUCTEUR, PERSISTÉE.
  //
  //   ── LE DÉFAUT MESURÉ QU'ELLE SUPPRIME ────────────────────────────────
  //   `_statsTypesParSource` (profil / suivi_ia / analyse_journee) vivait
  //   UNIQUEMENT en RAM ; `_save()` n'écrivait que l'AGRÉGAT
  //   `ia_stats_types_v1`. Conséquence MESURÉE (sonde du 23/12, puis témoin
  //   `mandat2312_ventilation_persistante_test`, V1) :
  //     [session 1]   Simple Gagnant : nj=2, gn=-6,0   (profil +4, suivi −10)
  //     [relance]     Simple Gagnant : nj=2, gn=-6,0   (agrégat relu)
  //     [profil seul] Simple Gagnant : nj=1, gn=+4,0   ← LA PERTE A DISPARU
  //   Après relance, la première source nommée écrasait l'agrégat relu du
  //   disque : −10 € s'évaporaient silencieusement des statistiques.
  //
  //   ── POURQUOI UNE CLÉ DÉDIÉE, ET NON UNE EXTENSION DU FORMAT ───────────
  //   Le format de `ia_stats_types_v1` est une LISTE de lignes agrégées
  //   (`tp/nj/ng/np/gn`). L'étendre aurait imposé un second format dans la
  //   même clé, donc un parseur à deux vitesses sur une donnée déjà lue par
  //   des consommateurs anciens (affichage, sauvegarde, restauration).
  //   Une clé DISTINCTE laisse `ia_stats_types_v1` STRICTEMENT inchangé —
  //   compatibilité totale des anciennes données ET des anciennes
  //   sauvegardes — et rend la ventilation additive : un ancien agrégat
  //   sans ventilation reste parfaitement lisible.
  //
  //   ── AUCUNE VENTILATION HISTORIQUE N'EST FABRIQUÉE ────────────────────
  //   Un ancien agrégat ne permet PAS de retrouver la part de chaque
  //   producteur. Quand la clé est absente, on ne crée AUCUNE ventilation :
  //   la reprise passe par la source « héritage » (voir `_reprendreHeritage`),
  //   qui porte l'agrégat TEL QUEL et se fait remplacer par le premier
  //   appel sans source — comportement historique intact.
  static const _statsTypesSourcesKey = 'ia_stats_types_sources_v1';
  static const _precisionIAKey  = 'ia_precision_v2';   // ★ Précision IA par type de pari (v2)
  static const _seuilsKey       = 'ia_seuils_v1';      // ★ Seuils de confiance adaptatifs
  static const _statsLabelsKey  = 'ia_stats_labels_v1'; // ★ v9.0 Stats par label IA
  // ★ v10.37 : CourseKeys des 5 paris premium du jour (Conseil IA + Meilleur Pari + 3 Best Bets)
  // Sauvegardés le jour J, utilisés lors de l'analyse du soir pour décider hasBestBet
  static const _premiumDuJourKey   = 'ia_premium_du_jour_v1';  // conservé (compat, lecture seule)
  // ★ v10.38 : historique multi-jours {"entries":{"YYYY-MM-DD":[{courseKey,typePari,numeros}]}}
  // Chaque jour J, home_screen et best_bet_screen ajoutent leurs 5 entrées premium.
  // Le calendrier consulte l'historique pour tout jour passé.
  //
  // ★ E5 : plus AUCUNE purge temporelle — l'historique est conservé indéfiniment.
  //   (avant E5 : « Purgé automatiquement après 90 jours »)
  static const _premiumHistoriqueKey = 'ia_premium_historique_v1';
  // ★ E5 : cette constante n'est PLUS une limite de rétention. Elle ne sert plus
  // qu'à borner la boucle de balayage arrière de calculerStreakPremium
  // (« éviter boucle infinie »). Valeur et usage inchangés par E5.
  static const _premiumHistoriqueMaxJours = 90;
  // ★ v10.62 : Clé figeage des 5 widgets premium du jour (distincte de l'historique calendrier)
  // Format : {"YYYY-MM-DD": {"conseilJour": {...}, "meilleurPari": {...}, ...}}
  // Ne remplace PAS ia_premium_historique_v1 ni ia_premium_du_jour_v1.
  static const premiumWidgetsSelectionKey = 'premium_widgets_selection_jour_v1';
  // ★ v10.62 : Set des 5 sourceWidgets autorisés pour le figeage
  static const Set<String> sourcesWidgetsPremiumFiges = {
    'conseilJour',
    'meilleurPari',
    'topEquilibre',
    'plusSur',
    'plusRentable',
  };
  static const _maxPronostics   = 600;
  // ★ Lot 4 : Compression + purge automatique
  static const _maxPronosticsAge = 90;    // purger les pronostics > 90 jours sans résultat
  // ★ v10.88 — D2/H8 : garde-fou contre la fabrication rétroactive.
  // Passer à true UNIQUEMENT sur décision explicite de l'utilisateur :
  // cela autoriserait la création de pronostics datés du passé avec les
  // poids et ELO actuels, en les présentant comme des prédictions d'origine.
  static const bool _autoriserRecerationPasse = false;
  static const _useCompression   = true;  // activer gzip sur les listes longues
  static const _compressionKey   = 'ia_pronostics_v2_gz'; // clé des données compressées
  static const _maxJournal      = 500;  // ★ v9.91 : monté de 300 → 500
  static const _maxRapports     = 365;  // ★ v9.91 : monté de 60 → 365 (1 an)
  // ★ v9.91 : clés pour la structure hiérarchique du journal
  static const _bilansSemaineKey = 'ia_bilans_semaine_v1';
  static const _bilansMoisKey    = 'ia_bilans_mois_v1';

  final List<IaPronostic>          _pronostics    = [];
  final List<JournalEntree>        _journal       = [];
  final List<RapportJournalier>    _rapports      = [];
  // ★ v9.91 : structure hiérarchique du journal
  final List<BilanSemaine>         _bilansSemaine = [];

  // ★ v10.37 v1 (compat, lecture seule)
  Set<String> _premiumCourseKeys = {};
  // ★ v10.38 : historique multi-jours — clé = 'YYYY-MM-DD', valeur = liste de pronostics premium
  // Chargé une fois au démarrage depuis SP, mis à jour à chaque appel enregistrerPronosticsPremiumDuJour
  Map<String, List<PremiumPronosticDuJour>> _premiumHistorique = {};
  BilanSemaine? _pendingBilanHebdo; // ★ v9.93 : bilan semaine en attente pour bulle
  final List<BilanMois>            _bilansMois    = [];
  final Map<String, StatsTypePari>    _statsTypes    = {}; // ★ clé = typePari

  /// ★ MANDAT 23/12 — STATISTIQUES PAR TYPE, VENTILÉES PAR PRODUCTEUR.
  ///
  /// ── LE DÉFAUT MESURÉ ────────────────────────────────────────────────────
  /// `mettreAJourStatsTypes()` faisait `_statsTypes.clear()` puis recalculait
  /// UNIQUEMENT depuis la liste reçue. Or TROIS producteurs nourrissent ces
  /// statistiques (le profil `PmuProvider._syncStatsTypesIA`, P6 et P7 dans
  /// `ia_performance_screen.dart`, plus la fusion interne d'`analyseJourneeComplete`).
  /// Le dernier appel EFFAÇAIT donc la contribution des autres : une passe
  /// « profil » effaçait les paris suivis, et réciproquement.
  ///
  /// ── LA CORRECTION, SANS AFFAIBLIR LE CONTRAT EXISTANT ───────────────────
  /// Chaque appel PEUT nommer son producteur (`source`). Sa contribution est
  /// alors mémorisée à part et `_statsTypes` est recalculé comme la SOMME de
  /// toutes les sources connues — aucune n'efface l'autre. Un appel SANS
  /// `source` conserve STRICTEMENT le comportement historique (clear global
  /// puis recalcul), ce que les tests existants épinglent (R7, T6a/T6b/T6c,
  /// V12/L1) : ils restent valides au caractère près.
  ///
  /// ⚠️ Clé de type : `typePari`. Un type absent de toutes les sources
  ///    disparaît — un état « en attente » (isCorrect null) ne crée donc
  ///    toujours AUCUNE ligne, comme avant.
  final Map<String, List<_EntreeStatType>> _statsTypesParSource = {};

  /// ★ MANDAT 23/12 — GARDE D'ORDRE PAR PRODUCTEUR (écriture périmée).
  ///
  ///   ── LE DÉFAUT MESURÉ ─────────────────────────────────────────────────
  ///   `mettreAJourStatsTypes` n'est pas sérialisée : elle commence par un
  ///   `await _load()`. Deux appels du MÊME producteur peuvent donc
  ///   s'entrelacer : l'appel A (données ANCIENNES) entre le premier, reste
  ///   suspendu, l'appel B (données PLUS RÉCENTES) s'exécute et s'applique,
  ///   puis A reprend et ÉCRASE B. Résultat mesuré : la contribution périmée
  ///   gagne sur la contribution valide.
  ///
  ///   ── POURQUOI LE TÉMOIN G5 NE SUFFISAIT PAS ───────────────────────────
  ///   G5 démontrait seulement l'ABSENCE DE CUMUL (le producteur remplace sa
  ///   part, il n'empile pas). Il ne démontrait PAS la protection demandée :
  ///   son assertion `isNot(closeTo(16.0))` tolérait que la valeur PÉRIMÉE
  ///   (4,0 €) finisse par écraser la valeur PLUS RÉCENTE (12,0 €).
  ///   « L'absence de cumul ne suffit pas à démontrer cette protection. »
  ///
  ///   ── LE MOYEN RETENU : UN NUMÉRO DE SÉQUENCE PAR PRODUCTEUR ───────────
  ///   Chaque appel reçoit son numéro SYNCHRONE, avant le premier `await`.
  ///   Au moment d'appliquer, un appel dont le numéro est INFÉRIEUR au
  ///   dernier numéro appliqué pour CE producteur est une écriture périmée :
  ///   elle est ignorée, la contribution plus récente reste en place.
  ///
  ///   ⚠️ ÉTAT EN RAM SEULEMENT : il repart à zéro à chaque démarrage, ce qui
  ///      est le comportement voulu — un appel en vol ne survit pas à un
  ///      redémarrage, il n'y a donc rien à protéger contre lui.
  int _compteurSequenceStats = 0;
  final Map<String, int> _derniereSequenceAppliquee = <String, int>{};

  /// ★ MANDAT 23/12 — GÉNÉRATION DE L'ÉTAT APPLIQUÉ (cohérence de la PAIRE de
  ///   clés `ia_stats_types_sources_v1` / `ia_stats_types_v1`).
  ///
  ///   ── LE DÉFAUT MESURÉ ─────────────────────────────────────────────────
  ///   Entre l'écriture de la ventilation et celle de l'agrégat il y a un
  ///   `await`. Un autre appel peut donc s'appliquer PENDANT cette fenêtre :
  ///   son propre `_save()` écrit la paire neuve, puis le premier reprend et
  ///   écrit SON agrégat périmé — les deux clés se contredisent alors
  ///   durablement, et la ventilation (autoritaire à la lecture) fait gagner
  ///   la contribution ANCIENNE.
  ///
  ///   ── LE REMÈDE ─────────────────────────────────────────────────────────
  ///   Chaque application incrémente ce compteur. Le bloc d'écriture prend la
  ///   génération ET les deux contenus au même instant ; si la génération a
  ///   changé avant l'écriture de l'agrégat, celui-ci n'est PAS écrit — la
  ///   paire reste celle, cohérente, du dernier appel appliqué.
  int _generationStatsAppliquee = 0;

  /// ★ MANDAT 23/12 — CHAÎNE DE SÉRIALISATION DE L'ÉCRITURE DE LA PAIRE
  ///   `ia_stats_types_sources_v1` + `ia_stats_types_v1`.
  ///
  ///   Sans elle, deux `_save()` concurrentes entrelacent leur deux `await`
  ///   d'écriture : une paire neuve peut être suivie de l'agrégat périmé de
  ///   l'autre. La chaîne donne un ORDRE EFFECTIF : chaque paire s'écrit
  ///   après la précédente, jamais au milieu.
  /// ★ MANDAT 23/12 (suite) — CYCLE DE VIE DE LA CHAÎNE, ET POURQUOI ELLE
  ///   N'EST PLUS FABRIQUÉE À LA CONSTRUCTION.
  ///
  ///   MESURÉ (sonde `_chainePaireStats = Future<void>.value()` réutilisée
  ///   d'une zone à l'autre) : dans `dart:async`, la propagation d'une future
  ///   est planifiée sur la zone de la future SOURCE —
  ///   `_Future._zone.scheduleMicrotask(...)` (`future_impl.dart`). Une
  ///   `Future.value()` armée dans la zone FakeAsync d'un test puis réutilisée
  ///   dans un autre test planifie donc sa continuation dans une zone MORTE :
  ///   la chaîne ne repart plus jamais, et tout `await` qui l'attend reste
  ///   suspendu indéfiniment.
  ///
  ///   La chaîne n'est donc plus un champ initialisé à la construction (elle
  ///   héritait de la zone du premier accès, c'est-à-dire, en test, de la zone
  ///   du PREMIER test). Elle est créée PARESSEUSEMENT, à la première
  ///   opération, donc dans la zone de CETTE opération, et elle est
  ///   RE-CRÉÉE si sa zone n'est plus celle de l'appelant.
  ///
  ///   ── CE QUE CELA NE CHANGE PAS ───────────────────────────────────────────
  ///   Aucune garantie de concurrence n'est touchée : tant qu'une chaîne est
  ///   vivante et de la même zone que l'appelant, c'est ELLE qui est utilisée,
  ///   donc l'ordre effectif des écritures est conservé (deux paires ne
  ///   s'entrelacent toujours pas). La re-création n'intervient QUE
  ///   lorsqu'aucune opération de la zone courante ne peut plus être en vol
  ///   dans cette chaîne : soit elle est absente, soit elle appartient à une
  ///   AUTRE zone. Dans ce dernier cas, l'ancienne chaîne n'est pas « vidée » :
  ///   son `Future` est simplement laissé derrière (il se termine ou non dans
  ///   sa propre zone) et n'est plus référencé par le service — rien n'est
  ///   abandonné silencieusement, rien n'est perdu.
  ///
  ///   En PRODUCTION il n'existe qu'UNE zone : le comportement est
  ///   strictement identique à l'existant (une seule chaîne, jamais recréée).
  /// ★★ MANDAT 23/12 (suite) — §4.1 : FIFO EXPLICITE, INDÉPENDANT DES ZONES.
  ///
  ///   ── LE DÉFAUT MESURÉ (témoin IZ1, `mandat2312_serialisation_interzones_test`)
  ///   La chaîne était un `Future` STOCKÉ, dont la propagation est planifiée
  ///   dans la zone de sa future SOURCE. La garde d'identité de zone corrigeait
  ///   le blocage (six timeouts du 23/12) en RECRÉANT la chaîne quand la zone
  ///   de l'appelant différait — mais deux ZONES VIVANTES obtenaient alors
  ///   DEUX chaînes INDÉPENDANTES. Reproduit par l'exécution : l'écriture A
  ///   (zone A), suspendue à son `await` d'écriture, reprenait après la
  ///   publication de B (zone B) et SA COMPENSATION (`ventilationAvant`)
  ///   EFFAÇAIT la contribution de B.
  ///
  ///   ── LE REMÈDE : UNE SEULE FILE D'ATTENTE, SANS `Future` STOCKÉ
  ///   La sérialisation ne repose PLUS sur la propagation d'un `Future` (donc
  ///   plus sur une zone) : une **file FIFO explicite** (`Queue`) porte les
  ///   actions en attente, et un simple drapeau `_paireStatsEnCours` assure
  ///   qu'un SEUL travail s'exécute à la fois, quelle que soit la zone d'où il
  ///   vient. Une seule opération peut être en vol, globalement : la
  ///   compensation d'une écriture ancienne ne peut plus se produire APRÈS une
  ///   publication plus récente, puisque la suivante ne démarre qu'une fois la
  ///   précédente terminée.
  ///
  ///   Aucune zone n'est consultée, aucune propagation de `Future` n'est
  ///   conservée entre appels : le mécanisme fonctionne identiquement en
  ///   production (une zone) et en test (zones multiples), SANS aucun
  ///   traitement spécifique à FakeAsync et sans contournement par `runAsync`.
  ///   La garde de génération et le retour arrière sur refus restent intacts.
  final Queue<_TachePaireStats> _filePaireStats = Queue<_TachePaireStats>();
  bool _paireStatsEnCours = false;
  /// Incrémenté par `resetPourTest()` (simulation de redémarrage) : un travail
  /// resté en vol d'une « session » précédente ne doit pas rouvrir la file de
  /// la session courante.
  int _generationFilePaireStats = 0;

  /// Exécute [action] dans la file de sérialisation de la paire.
  ///
  /// ⚠️ CONTRAT DE PROPAGATION CONSERVÉ : l'erreur de [action] remonte à
  ///    l'appelant (comme le faisait `chain.then((_) => action())`), et n'est
  ///    PAS absorbée ici. La file, elle, n'est jamais empoisonnée : la suite
  ///    est pompée quoi qu'il arrive.
  Future<void> _executerDansPaireStats(Future<void> Function() action) {
    final Completer<void> fini = Completer<void>();
    _filePaireStats.add(_TachePaireStats( action, fini));
    _pomperFilePaireStats();
    return fini.future;
  }

  /// Extrait et exécute UNE action de la file ; rien tant qu'une autre est en
  /// vol. Aucune future n'est STOCKÉE comme maillon de chaîne : la zone de
  /// l'appelant n'est donc jamais un facteur du mécanisme.
  void _pomperFilePaireStats() {
    if (_paireStatsEnCours) return;
    if (_filePaireStats.isEmpty) return;
    _paireStatsEnCours = true;
    final int generation = _generationFilePaireStats;
    final _TachePaireStats tache = _filePaireStats.removeFirst();
    Future<void>.sync(tache.action).then(
      (_) {
        if (!tache.fini.isCompleted) tache.fini.complete();
      },
      onError: (Object e, StackTrace st) {
        if (!tache.fini.isCompleted) tache.fini.completeError(e, st);
      },
    ).whenComplete(() {
      // Un « redémarrage » simulé a eu lieu pendant ce travail : ce travail
      // fantôme ne doit pas toucher le drapeau de la session courante.
      if (generation != _generationFilePaireStats) return;
      _paireStatsEnCours = false;
      _pomperFilePaireStats();
    });
  }

  /// Abandonne les travaux EN ATTENTE (jamais celui en vol) et rend la main à
  /// leurs appelants : aucun `Completer` n'est laissé sans réponse, ce qui
  /// reproduirait les blocages de 10 minutes déjà corrigés.
  void _abandonnerFilePaireStats() {
    while (_filePaireStats.isNotEmpty) {
      final _TachePaireStats tache = _filePaireStats.removeFirst();
      if (!tache.fini.isCompleted) tache.fini.complete();
    }
  }

  /// ★ Vrai si la dernière tentative a laissé la paire ventilation/agrégat
  ///   DIVERGENTE sur le disque (échec de la restauration). Diagnostic seul :
  ///   ne conditionne aucune décision de l'IA.
  bool _paireStatsDivergente = false;
  bool get paireStatsDivergente => _paireStatsDivergente;

  /// ★★ MANDAT 23/12 (suite) — §4.3 : LA VENTILATION PAR PRODUCTEUR EST-ELLE
  ///    LA SOURCE AUTORITAIRE DE CETTE SESSION (relue et exploitable) ?
  ///
  ///    Posé par `_load()` : `true` quand `_decoderVentilationStats` a rendu
  ///    `true` (au moins une source non vide), `false` sinon (ventilation
  ///    absente ou illisible ⇒ reprise de l'héritage depuis l'agrégat).
  ///
  ///    Rôle : lorsqu'un agrégat disque est identifié PÉRIMÉ, un consommateur
  ///    (`BackupService.obtenirInfos().nbStatsTypes`) doit servir la donnée
  ///    CALCULÉE depuis la ventilation valide plutôt qu'un nombre issu de la
  ///    valeur périmée — ou déclarer la donnée INDISPONIBLE faute de source
  ///    fiable. Jamais un faux zéro.
  ///
  ///    Diagnostic seul : ne conditionne aucune décision de l'IA.
  bool _statsDepuisVentilationValide = false;
  bool get statsDepuisVentilationValide => _statsDepuisVentilationValide;

  /// Producteur « historique » : la contribution déjà présente avant
  /// l'introduction de la ventilation par source. Il n'est jamais écrasé par
  /// une source nommée, seulement remplacé par un appel sans source (qui
  /// conserve son sens d'autrefois : « recalcul complet depuis cette liste »).
  static const String kSourceHeritage = '__heritage__';
  // ★ Précision IA par type de pari (clé = typePari, ex: 'Quinté+', 'Simple Gagnant'...)
  final Map<String, StatsPrecisionParType> _precisionParType = {};
  // ★ v9.0 : Stats par label IA (⚡ Coup préparé, 🥇 FAVORI IA, etc.)
  final Map<String, StatsParLabel> _statsLabels = {};
  // ★ Seuils de confiance adaptatifs (l'IA les ajuste elle-même après chaque analyse)
  SeuilsConfianceAdaptatifs _seuils = SeuilsConfianceAdaptatifs();
  IaPoidsAdaptatifs _poids = poidsInitiauxV6();
  // ★★ BL1-A23 (27/11/2026) — D-3 : trace des anomalies rencontrées lors de la
  //    restauration des poids. Vide si aucune. N'influence AUCUNE décision :
  //    elle sert uniquement à rendre une récupération partielle observable
  //    (jamais muette), conformément à l'exigence de traçabilité.
  List<String> _poidsDeserialisesAvecAnomalies = <String>[];

  /// ★ R21 §3 (D18) — texte EXACT du blob de poids qui n'a pas pu être
  /// désérialisé lors du dernier `_load()`.
  ///
  /// Rôle unique : être RECOPIÉ dans `ia_poids_fautif_v1` au moment du premier
  /// `_save()` qui écraserait `ia_poids_v3`. Sans cette copie, le seul témoin
  /// des poids réellement appris disparaîtrait définitivement, remplacé par
  /// la table par défaut.
  ///
  /// N'alimente AUCUN calcul : ce n'est pas une donnée d'apprentissage.
  String? _blobPoidsFautif;

  /// ★ R21 §3 (D18) — même mécanisme pour les SEUILS appris.
  /// Texte EXACT de `ia_seuils_v1` qui n'a pas pu être désérialisé.
  /// `SeuilsConfianceAdaptatifs` est ajusté après chaque analyse : c'est une
  /// donnée d'apprentissage, pas un réglage d'usine.
  String? _blobSeuilsFautif;

  /// Trace de la dernière restauration des seuils (diagnostic).
  List<String> _seuilsDeserialisesAvecAnomalies = <String>[];

  /// Diagnostic : indique si un blob de seuils illisible a été conservé.
  bool get seuilsFautifPreserve => _blobSeuilsFautif != null;

  // ══════════════════════════════════════════════════════════════════════════
  //  ★ R21 §3 (D18) — ÉTAT D'INTÉGRITÉ DE L'APPRENTISSAGE
  //
  //  DÉFAUT DÉMONTRÉ, ET C'EST LE CŒUR DE D18 :
  //
  //    Quand `ia_poids_v3` était illisible, `_poids` prenait la table d'usine.
  //    Les points de mutation des poids (`_poids.clamp()` l.4450 et l.4883,
  //    `_poids.normaliser()` l.6438) travaillent PAR RAPPORT AU CONTENU
  //    COURANT de `_poids` : ils ne lèvent aucune erreur, ils « apprennent »
  //    donc à partir de valeurs de secours. Puis `_save()` écrit le résultat
  //    sur `ia_poids_v3`, `nbMisesAJour` incrémenté, `calibrationScore` mis à
  //    jour : l'état obtenu est INDISCERNABLE, à la lecture suivante, d'une
  //    table réellement apprise. La perte devenait donc invisible, et elle
  //    était irréversible — c'est précisément le « silencieusement » que
  //    l'exigence interdit.
  //
  //  CE QUI EST FAIT ICI :
  //    1. l'état est PERSISTÉ, donc il survit au redémarrage (exigence
  //       « une interruption ou un redémarrage ne contourne pas les
  //       protections ») ;
  //    2. il est MIS À JOUR à chaque chargement réussi sans incident, donc il
  //       ne ment jamais dans le sens dangereux (il ne prétend pas sain ce qui
  //       ne l'est pas, ni l'inverse) ;
  //    3. il est VIDÉ par une réinitialisation explicitement autorisée, qui
  //       reste le seul moyen de repartir sur une base déclarée saine.
  //
  //  CE QUI N'EST PAS FAIT, VOLONTAIREMENT :
  //    • l'apprentissage n'est NI arrêté, NI gelé, NI redirigé. Ce serait une
  //      décision fonctionnelle non validée, et elle modifierait le
  //      comportement mathématique de l'IA (interdiction §14) ;
  //    • aucune valeur de secours n'est promue au rang de donnée apprise sans
  //      que ce fait soit enregistré ;
  //    • aucune récupération automatique.
  //
  //  → C'est une OBSERVABILITÉ, pas une règle métier. Les options de
  //    récupération qui restent à arbitrer sont présentées dans le rapport.
  // ══════════════════════════════════════════════════════════════════════════

  /// `true` si le dernier chargement a dû repartir de valeurs de secours
  /// (poids illisible, poids partiellement corrompu, ou seuils illisibles).
  bool _apprentissageSurDonneesDeSecours = false;

  /// Diagnostic exposable à l'utilisateur : l'apprentissage courant repose-t-il,
  /// au moins partiellement, sur des valeurs de secours ?
  bool get apprentissageSurDonneesDeSecours => _apprentissageSurDonneesDeSecours;

  /// Motifs ayant conduit à l'état de secours (vide si aucun).
  List<String> _motifsDonneesDeSecours = <String>[];
  List<String> get motifsDonneesDeSecours =>
      List<String>.unmodifiable(_motifsDonneesDeSecours);

  /// Reconstruit l'état d'intégrité à partir des traces du dernier chargement.
  ///
  /// Appelée UNIQUEMENT en fin de `_load()`. Ne lit ni n'écrit le disque, ne
  /// touche à aucune valeur : elle agrège trois traces déjà produites.
  ///
  /// Distinction EXIGÉE entre « première installation » et « données perdues » :
  ///   • première installation : aucune clé n'existe. Aucune anomalie n'est
  ///     produite (mesuré : cas D18-8 et D18-13). L'état reste donc SAIN — une
  ///     installation neuve n'est pas une corruption ;
  ///   • données absentes après apprentissage : `nbMisesAJour > 0` sur le blob,
  ///     ou clé présente mais illisible → anomalie tracée, état de SECOURS.
  ///
  /// ★ L'état PERSISTÉ est pris en compte : une dégradation constatée lors d'un
  ///   chargement ANTÉRIEUR reste donc visible après redémarrage, même si le
  ///   disque est redevenu lisible entre-temps (ce qui est justement le cas
  ///   après l'écrasement par `_save()`). C'est la seule façon de ne pas
  ///   présenter comme « appris » un état construit sur des valeurs de secours.
  ///   Il est ensuite réécrit par `_save()` avec la valeur courante : si un
  ///   chargement ultérieur est PROPRE et qu'aucune dégradation n'a été
  ///   observée depuis, le drapeau repasse à `false`. Aucune purge manuelle,
  ///   aucun délai : c'est le résultat de la dernière observation.
  void _recalculerEtatSecours({String? etatPersiste}) {
    final List<String> courants = <String>[
      ..._poidsDeserialisesAvecAnomalies,
      ..._seuilsDeserialisesAvecAnomalies,
    ];

    bool secoursPersiste = false;
    final List<String> motifsPersistes = <String>[];
    if (etatPersiste != null && etatPersiste.isNotEmpty) {
      try {
        final Object? d = json.decode(etatPersiste);
        if (d is Map) {
          secoursPersiste = d['secours'] == true;
          final Object? m = d['motifs'];
          if (m is List) {
            for (final Object? item in m) {
              if (item is String) motifsPersistes.add(item);
            }
          }
        }
      } catch (_) {
        // État persistant illisible : on ne peut rien en conclure. On ne
        // détruit rien et on ne fabrique pas de dégradation.
      }
    }

    if (courants.isNotEmpty) {
      // Une dégradation est CONSTATÉE maintenant : c'est l'information la plus
      // récente et la plus précise.
      _motifsDonneesDeSecours = courants;
      _apprentissageSurDonneesDeSecours = true;
    } else if (secoursPersiste) {
      // Aucune dégradation nouvelle, mais une dégradation ANTÉRIEURE subsiste :
      // les poids sur le disque peuvent encore être ceux d'une table de secours.
      _motifsDonneesDeSecours = motifsPersistes;
      _apprentissageSurDonneesDeSecours = true;
    } else {
      _motifsDonneesDeSecours = <String>[];
      _apprentissageSurDonneesDeSecours = false;
    }
  }

  /// Diagnostic : indique si un blob de poids illisible a été préservé.
  bool get poidsFautifPreserve => _blobPoidsFautif != null;

  /// Trace lisible de la dernière restauration des poids (diagnostic).
  List<String> get anomaliesRestaurationPoids =>
      List<String>.unmodifiable(_poidsDeserialisesAvecAnomalies);

  /// ★★ BL1-A24 (27/11/2026) — §3 : anomalies de PROJECTION observées pendant
  /// l'apprentissage (poids NaN / infinis / négatifs ramenés au plancher).
  /// Bornée à 200 entrées. Ne modifie aucune décision : elle rend seulement
  /// visible ce qui, sinon, serait un remplacement silencieux.
  final List<String> _anomaliesProjection = <String>[];

  /// Numéro de la dernière projection avec anomalie DÉJÀ relayée.
  ///
  /// ★ §3 — RESTAURÉ LE 16/12/2026. Ce champ avait été supprimé au motif qu'il
  ///   n'était « jamais lu » : c'était vrai APRÈS la suppression de
  ///   `_apprendreParGradient`, qui portait le relais. Mais la conséquence
  ///   n'était pas neutre : plus AUCUN chemin d'apprentissage ne relisait la
  ///   trace de `IaPoidsAdaptatifs`, donc une valeur invalide écartée par la
  ///   projection restait MUETTE côté service — exactement le défaut que §3
  ///   interdit. Le relais est rétabli sur le chemin V6 (unique estimateur),
  ///   ce qui rend le champ lu à nouveau. Aucun mécanisme d'apprentissage n'est
  ///   réintroduit : seule la TRACE l'est.
  int _dernierNumeroProjectionVu = 0;

  /// Anomalies de projection accumulées depuis le démarrage (diagnostic).
  List<String> get anomaliesProjection =>
      List<String>.unmodifiable(_anomaliesProjection);

  /// §3 — relais de la trace de projection vers le service.
  ///
  /// À appeler après toute projection issue de l'apprentissage. Ne fait rien
  /// tant qu'aucune anomalie nouvelle n'est apparue côté `IaPoidsAdaptatifs` ;
  /// sinon recopie les anomalies nommées, borne la liste à 200 entrées et
  /// l'écrit en debug. Ne modifie AUCUNE décision : c'est un diagnostic.
  void _relayerAnomaliesProjection() {
    if (IaPoidsAdaptatifs.dernierNumeroProjectionAvecAnomalie <=
        _dernierNumeroProjectionVu) {
      return;
    }
    _dernierNumeroProjectionVu =
        IaPoidsAdaptatifs.dernierNumeroProjectionAvecAnomalie;
    final List<String> anomalies =
        List<String>.from(IaPoidsAdaptatifs.dernieresAnomaliesProjection);
    if (anomalies.isEmpty) return;
    _anomaliesProjection.addAll(anomalies);
    if (_anomaliesProjection.length > 200) {
      _anomaliesProjection.removeRange(0, _anomaliesProjection.length - 200);
    }
    if (kDebugMode) {
      debugPrint('[IaMemory] ⚠️ APPRENTISSAGE — ${anomalies.length} valeur(s) '
          'de poids invalide(s) écartée(s) par la projection : '
          '${anomalies.join(' | ')}');
    }
  }
  bool _loaded = false;
  Completer<void>? _loadCompleter; // ★ v9.90 : évite le double chargement concurrent

  // ══════════════════════════════════════════════════════════════════════════
  //  ★ B5c-P1 : barrière d'écriture (même patron que AlertService, étape 5)
  //
  //  ⚠️ P1 : la barrière n'est PAS encore raccordée au reset. `_resetEnCours`
  //  reste `false` en production et `_generationCache` ne bouge pas : le
  //  comportement fonctionnel est donc STRICTEMENT identique à l'existant.
  //
  //  P3 raccordera `executerResetComplet()` sur ces trois champs.
  // ══════════════════════════════════════════════════════════════════════════
  bool _resetEnCours = false;
  int _generationCache = 0;

  /// ★ B5c-RDR-02 — Génération courante, LECTURE SEULE.
  ///
  /// Sert aux appelants qui déclenchent un calcul asynchrone long
  /// (`compute()`) et doivent pouvoir invalider leur lot si un reset complet
  /// est intervenu entre le calcul et l'enregistrement.
  ///
  /// Le compteur est incrémenté à l'ÉTAPE 1 d'`executerResetComplet()`, donc
  /// AVANT le drain et AVANT le vidage RAM : une valeur capturée avant un
  /// reset est donc toujours différente de la valeur d'après.
  ///
  /// Aucun effet de bord : ce getter ne calcule rien, n'écrit rien et ne
  /// touche à aucune règle IA.
  int get generationCache => _generationCache;

  final Set<Future<ResultatEcriture>> _ecrituresEnCours =
      <Future<ResultatEcriture>>{};

  /// ★ B5c-P4 — HOOK DE TEST, `null` EN PRODUCTION.
  ///
  /// Point de suspension OBSERVABLE entre la capture de génération et le
  /// contrôle 2 de [_ecrireProtege]. Sans lui, cette fenêtre ne contient
  /// AUCUN `await` (invariant P1) : elle est donc inobservable, et le
  /// deuxième contrôle (génération) ne peut pas être distingué du premier.
  ///
  /// Garanties :
  ///   • `null` par défaut, jamais affecté par le code métier ;
  ///   • `if (hook != null) await hook()` n'introduit AUCUN point de
  ///     suspension quand le hook est nul : le chemin nominal est
  ///     strictement identique à avant ;
  ///   • aucune clé, aucune règle IA, aucune formule n'est concernée.
  @visibleForTesting
  Future<void> Function()? hookApresGetInstancePourTest;

  // ═══════════════════════════════════════════════════════════════════════
  //  ★ A6 n° 2-b-2 — INJECTION DE LA SOURCE DE PROGRAMME HISTORIQUE.
  //
  //  POURQUOI UNE INJECTION ET NON UN IMPORT :
  //  `data_refresh_service.dart:24` importe déjà `ia_memory_service.dart`.
  //  Importer `DataRefreshService` ici créerait un CYCLE
  //  (ia_memory_service ↔ data_refresh_service). Ce cycle serait
  //  probablement inoffensif — aucun initialiseur top-level dans l'un ni
  //  l'autre, singletons `static final` donc paresseux — mais il n'est pas
  //  nécessaire : l'appelant réel de P3
  //  (`ia_performance_screen.dart:1789`) importe DÉJÀ `DataRefreshService`
  //  (`:21`). Ce fichier ne gagne donc AUCUN import, et le cycle n'est pas
  //  créé.
  //
  //  PORTÉE : `null` par défaut → P3 se comporte EXACTEMENT comme avant
  //  2-b-2 (aucun chargement historique, aucune requête supplémentaire).
  //  Le chemin nominal de l'application le renseigne une fois au démarrage.
  //
  //  CONTRAT : reçoit une date DÉJÀ normalisée à minuit, rend les réunions
  //  chargées pour cette date (liste vide en cas d'échec réseau — c'est le
  //  comportement de `chargerProgramme`, qui retourne `[]` et ne met RIEN
  //  en cache sur échec, donc un réessai reste possible).
  // ═══════════════════════════════════════════════════════════════════════
  Future<List<ZtReunion>> Function(DateTime date)? sourceProgrammeHistorique;

  /// Nombre d'écritures engagées et non terminées (diagnostic et drain).
  int get nbEcrituresEnCours => _ecrituresEnCours.length;

  /// Dernière exception réelle rencontrée par une écriture protégée.
  /// Reste `null` sur une écriture réussie ou refusée par le reset.
  Object? _derniereErreurEcriture;
  Object? get derniereErreurEcriture => _derniereErreurEcriture;

  /// Nombre d'écritures refusées par la barrière de reset (jamais des échecs).
  int _nbEcrituresRefuseesParReset = 0;
  int get nbEcrituresRefuseesParReset => _nbEcrituresRefuseesParReset;

  // ★ TG73 — refus du MAGASIN (setXxx rend `false` sans lever). Distinct de
  //   `nbEcrituresRefuseesParReset` : ici l'écriture a bien été TENTÉE et le
  //   magasin l'a refusée.
  int _nbRefuseesStockage = 0;
  int get nbRefuseesStockage => _nbRefuseesStockage;

  IaPoidsAdaptatifs       get poids     => _poids;
  List<IaPronostic>       get pronostics => List.unmodifiable(_pronostics);
  List<JournalEntree>     get journal    => List.unmodifiable(_journal.reversed);
  /// Rapports journaliers, du plus récent au plus ancien
  List<RapportJournalier> get rapports   =>
      List.unmodifiable(_rapports.reversed.toList());
  /// Dernier rapport disponible (null si aucune analyse effectuée)
  RapportJournalier?      get dernierRapport =>
      _rapports.isNotEmpty ? _rapports.last : null;
  /// ★ v9.91 : Bilans de semaine archivés (du plus récent au plus ancien)
  List<BilanSemaine>      get bilansSemaine =>
      List.unmodifiable(_bilansSemaine.reversed.toList());

  /// ★ v9.93 : Retourne le bilan semaine en attente d'affichage (bulle hebdo)
  /// et remet à null après lecture.
  BilanSemaine? consommerBilanHebdo() {
    final b = _pendingBilanHebdo;
    _pendingBilanHebdo = null;
    return b;
  }
  /// ★ v9.91 : Bilans de mois archivés (du plus récent au plus ancien)
  List<BilanMois>         get bilansMois =>
      List.unmodifiable(_bilansMois.reversed.toList());
  /// Stats cumulatives par type de pari (triées par ordre logique simple→complexe)
  List<StatsTypePari>     get statsParType {
    final list = _statsTypes.values.toList()
      ..sort((a, b) => a.ordreAffichage.compareTo(b.ordreAffichage));
    return list;
  }
  /// Précision IA par type de pari (données réelles)
  List<StatsPrecisionParType> get precisionParType {
    final list = _precisionParType.values
        .where((p) => p.typePari != 'Inconnu' && p.typePari.isNotEmpty) // ★ v9.84 : filtrer les types invalides
        .toList();
    list.sort((a, b) => a.ordreAffichage.compareTo(b.ordreAffichage));
    return list;
  }

  // ══════════════════════════════════════════════════════════════════════
  //  ★ v10.75b — Gros paris gagnants (lecture seule, JAMAIS gradient)
  // ══════════════════════════════════════════════════════════════════════

  /// Accès lecture seule aux gros paris gagnants (ordre/désordre).
  /// utilisableApprentissage = false TOUJOURS — jamais gradient.
  List<GrosPariGagnant> get grosParisGagnants =>
      QuasiGrosParisService.instance.grosParisGagnants;

  /// Gros paris gagnants du mois donné (pour le Calendrier).
  List<GrosPariGagnant> grosParisGagnantsDuMois(int annee, int mois) =>
      QuasiGrosParisService.instance.grosParisGagnantsPeriode(
          annee: annee, mois: mois);

  /// Gros paris gagnants d'aujourd'hui (pour les stats du jour).
  List<GrosPariGagnant> get grosParisGagnantsAujourdhui =>
      QuasiGrosParisService.instance.grosParisGagnantsAujourdhui();

  /// Résumé stats gros paris gagnants par type pour affichage.
  /// JAMAIS injecté dans le gradient descent.
  Map<String, Map<String, int>> get statsGrosParisGagnantsParType {
    final result = <String, Map<String, int>>{};
    for (final g in grosParisGagnants) {
      result[g.typePari] ??= {'nb': 0, 'ordre': 0, 'desordre': 0};
      result[g.typePari]!['nb'] = (result[g.typePari]!['nb'] ?? 0) + 1;
      if (g.ordreExact) {
        result[g.typePari]!['ordre'] = (result[g.typePari]!['ordre'] ?? 0) + 1;
      } else {
        result[g.typePari]!['desordre'] =
            (result[g.typePari]!['desordre'] ?? 0) + 1;
      }
    }
    return result;
  }

  // ══════════════════════════════════════════════════════════════════════
  //  ★ v10.77 — Précision fusionnée IA + Gros Paris (stats utilisateur)
  //  SOURCE STATS  = pronostics IA + PronosticResultatsRepository
  //  SOURCE GRADIENT = pronostics IA UNIQUEMENT (inchangé)
  //  → NE JAMAIS TOUCHER _mettreAJourPrecisionIA ni _apprendreParGradient
  // ══════════════════════════════════════════════════════════════════════

  /// Getter stats précision par type fusionné :
  ///   • pronostics IA (fenêtre 60j via _precisionParType) — source de vérité IA
  ///   • gros paris du PronosticResultatsRepository (utilisableStatsUtilisateur=true)
  ///
  /// JAMAIS injecté dans le gradient. Lecture seule pour l'affichage des stats.
  List<StatsPrecisionParType> get precisionParTypeAvecGrosParis {
    // Partir d'une COPIE des entrées IA (ne jamais muter _precisionParType)
    final merged = <String, StatsPrecisionParType>{};
    for (final entry in _precisionParType.entries) {
      if (entry.value.typePari.isEmpty || entry.value.typePari == 'Inconnu') continue;
      // Copie défensive : nouvelle instance avec les mêmes compteurs
      merged[entry.key] = StatsPrecisionParType(
        typePari:       entry.value.typePari,
        nbTotal:        entry.value.nbTotal,
        nbBons:         entry.value.nbBons,
        nbOrdre:        entry.value.nbOrdre,
        nbDesordre:     entry.value.nbDesordre,
        nbTotalAll:     entry.value.nbTotalAll,
        nbBonsAll:      entry.value.nbBonsAll,
        nbOrdreAll:     entry.value.nbOrdreAll,
        nbDesordreAll:  entry.value.nbDesordreAll,
        historique:     List.from(entry.value.historique),
        historiqueComplet: List.from(entry.value.historiqueComplet),
      );
    }

    // Injecter les résultats du repository (utilisableStatsUtilisateur=true)
    // Sécurité : assert que la source grosParisSurveiller ne contamine pas gradient
    final repoItems = PronosticResultatsRepository.instance.utilisablesStats;

    // ★ v10.79b : Déduplication par courseKey + typePari + source.
    // Une même course peut contribuer à Tiercé, Quarté+ ET Quinté+ séparément.
    // On ne garde plus "1 seul type par course" — chaque type a ses propres stats.
    final seenStatsKeys = <String>{};
    final itemsDedupes = repoItems.where((r) {
      final key = '${r.courseKey}|${r.typePari}|${r.source}';
      if (seenStatsKeys.contains(key)) return false;
      seenStatsKeys.add(key);
      return true;
    }).toList();

    for (final r in itemsDedupes) {
      // SÉCURITÉ : ne jamais injecter dans gradient (assertion dev)
      assert(!r.utilisableApprentissage || r.source != 'grosParisSurveiller',
          '[v10.77] VIOLATION : grosParisSurveiller ne doit jamais avoir utilisableApprentissage=true');

      final type = r.typePari;
      if (type.isEmpty || type == 'Inconnu') continue;

      // Créer l'entrée si elle n'existe pas encore pour ce type
      merged.putIfAbsent(type, () => StatsPrecisionParType(typePari: type));

      final entry = merged[type]!;
      final dateStr =
          '${r.dateCourse.year}-${r.dateCourse.month.toString().padLeft(2, '0')}-'
          '${r.dateCourse.day.toString().padLeft(2, '0')}';

      // Vérifier si cette date+cours est déjà dans historiqueComplet de ce type
      // (évite le doublon si un pronostic IA ET un gros pari concernent le même type)
      final dejaPresent = entry.historiqueComplet.any((e) {
        final d = e['d'] as String? ?? '';
        // Évite le doublon exact : même date + même résultat (gagnant ou pas)
        return d == dateStr && (e['source'] as String? ?? '') == r.source;
      });
      if (dejaPresent) continue;

      // Injecter dans historiqueComplet (pour filtre période dans SectionPrecisionIA)
      entry.historiqueComplet.add({
        'd':       dateStr,
        'nb':      1,
        'bon':     r.gagnant ? 1 : 0,
        'ord':     (r.gagnant && r.ordreExact) ? 1 : 0,
        'des':     (r.gagnant && !r.ordreExact) ? 1 : 0,
        'source':  r.source,  // tracabilité — ne pas retirer
      });

      // Injecter dans les compteurs permanents (nbTotalAll, nbBonsAll)
      entry.nbTotalAll += 1;
      if (r.gagnant) {
        entry.nbBonsAll += 1;
        if (r.ordreExact) {
          entry.nbOrdreAll += 1;
        } else {
          entry.nbDesordreAll += 1;
        }
      }

      // Injecter dans les compteurs fenêtre 60j si la course est dans les 60j
      final now60 = DateTime.now().subtract(const Duration(days: 60));
      if (r.dateCourse.isAfter(now60)) {
        entry.nbTotal += 1;
        if (r.gagnant) {
          entry.nbBons += 1;
          if (r.ordreExact) {
            entry.nbOrdre += 1;
          } else {
            entry.nbDesordre += 1;
          }
        }
      }
    }

    final list = merged.values
        .where((p) => p.typePari != 'Inconnu' && p.typePari.isNotEmpty)
        .toList();
    list.sort((a, b) => a.ordreAffichage.compareTo(b.ordreAffichage));
    return list;
  }

  /// ★ v10.77 : Données calendrier fusionnées IA + Gros Paris.
  ///
  /// Le palier OR est attribué dès qu'un gros pari gagnant noble (Tiercé/Quarté+/Quinté+)
  /// est trouvé dans PronosticResultatsRepository pour ce jour, MÊME si aucun
  /// pronostic IA classique ne le contient.
  ///
  /// La fusion n'est PAS injectée dans _pronostics ni dans le gradient.
  Map<int, DonneeJourCalendrier> donneesCalendrierJourAvecGrosParis(
      int annee, int mois) {
    // Partir de la base IA classique (lecture de _pronostics)
    final data = donneesCalendrierJour(annee, mois);

    // Enrichir avec les gros paris gagnants du repository
    const typesNoblesOr = {
      'Quinté+', 'Quinté+ Ordre', 'Quinté+ Désordre',
      'Quarté+', 'Quarté+ Ordre', 'Quarté+ Désordre',
      'Tiercé',  'Tiercé Ordre',  'Tiercé Désordre',
    };

    final repoItems = PronosticResultatsRepository.instance.utilisablesStats;

    for (final r in repoItems) {
      if (r.dateCourse.year != annee || r.dateCourse.month != mois) continue;
      if (!r.gagnant) continue;
      if (!typesNoblesOr.contains(r.typePari)) continue;

      final jour = r.dateCourse.day;
      final existing = data[jour];

      if (existing == null) {
        // Aucune donnée IA ce jour : créer une entrée minimale OR depuis gros paris.
        // ★ v10.81b : hasBestBet = false ici — un Gros Paris gagnant ≠ Best Bet/Premium.
        // hasBestBet = true hardcodé ici était une source d'étoiles fantômes sur des
        // jours sans aucun widget premium actif. Le palier OR vient du gros paris, pas
        // d'un premium. L'étoile ⭐ est calculée séparément dans donneesCalendrierJour().
        data[jour] = DonneeJourCalendrier(
          jour:       jour,
          nbCourses:  1,
          nbBons:     1,
          nbOrdre:    r.ordreExact ? 1 : 0,
          nbDesordre: r.ordreExact ? 0 : 1,
          palier:     PalierCalendrier.or,
          pronostics: const [],
          hasBestBet: false,          // ★ v10.81b : jamais true depuis un gros paris seul
        );
      } else if (existing.palier != PalierCalendrier.or) {
        // Upgrader le palier en OR car un gros pari noble est gagnant ce jour
        data[jour] = DonneeJourCalendrier(
          jour:       existing.jour,
          nbCourses:  existing.nbCourses + 1,
          nbBons:     existing.nbBons + 1,
          nbOrdre:    existing.nbOrdre + (r.ordreExact ? 1 : 0),
          nbDesordre: existing.nbDesordre + (r.ordreExact ? 0 : 1),
          palier:     PalierCalendrier.or,  // force OR
          pronostics: existing.pronostics,
          hasBestBet: existing.hasBestBet,
        );
      }
      // Si palier est déjà OR → rien à faire
    }

    return data;
  }

  // ══════════════════════════════════════════════════════════════════════
  //  ★ v10.80 — Suite IA classique : réussites dérivées (Tiercé/Quarté+/Quinté+)
  //  Alimente le repository avec les gagnants dérivés depuis la suite IA figée.
  //  RÈGLES ABSOLUES :
  //  - Ne touche pas analyseJourneeComplete(), gradient, poids, seuils
  //  - source = 'suiteIAClassique', utilisableApprentissage = false
  //  - Uniquement les gagnants (v1) — perdants ajoutés plus tard si besoin
  //  - topNIA figé au moment du pronostic — jamais recalculé
  //  - Déduplication courseKey + typePari + source
  // ══════════════════════════════════════════════════════════════════════

  static const String _migrationSuiteIAClassiqueKey =
      'ia_migration_suite_ia_classique_v1_done';

  /// ★ v10.80 : Alimente le repository avec les réussites dérivées depuis
  /// la suite IA classique (topNIA figé).
  /// Évalue Tiercé (3 chevaux), Quarté+ (4), Quinté+ (5) depuis topNIA.
  /// N'écrit QUE les gagnants (ordre ou désordre). Skip si topNIA incomplet.
  /// Appel idempotent : déduplication courseKey + typePari + suiteIAClassique.
  Future<AlimentationRepositoryResultat> alimenterRepositoryDepuisPronosticsClassiques(
      List<IaPronostic> pronostics) async {
    final repo    = PronosticResultatsRepository.instance;
    final dejaDans = repo.tous
        .where((r) => r.source == 'suiteIAClassique')
        .map((r) => '${r.courseKey}|${r.typePari}|suiteIAClassique')
        .toSet();

    const typesAEvaluer = ['Tiercé', 'Quarté+', 'Quinté+'];
    const nbRequis      = {'Tiercé': 3, 'Quarté+': 4, 'Quinté+': 5};

    int nbAjoutes = 0;
    // ★ A38 : une écriture NON acceptée n'est pas un ajout. L'appelant doit
    //   pouvoir refuser de déclarer la migration terminée.
    int nbRefuses = 0;

    for (final p in pronostics) {
      if (!p.resultatsReels) continue;
      final arrivee = p.arriveeReelle;
      if (arrivee == null || arrivee.isEmpty) continue;

      // topNIA figé — jamais recalculé
      final topIA = p.topNIA;
      if (topIA.isEmpty) continue;

      final arriveeStr = arrivee.map((n) => n.toString()).toList();

      for (final type in typesAEvaluer) {
        final nb = nbRequis[type]!;

        // Skip si topNIA insuffisant pour ce type
        if (topIA.length < nb) continue;

        // Déduplication — skip si déjà dans le repository
        final cleDedup = '${p.courseKey}|$type|suiteIAClassique';
        if (dejaDans.contains(cleDedup)) continue;

        final selection = topIA.take(nb).toList();

        // Évaluation via evaluerPariOrdreDesordre — RÈGLE : jamais dans gradient
        final eval = evaluerPariOrdreDesordre(
          typePari:           type,
          predictionIA:       selection,
          arriveePMUComplete: arriveeStr,
        );

        // V1 : uniquement les gagnants
        if (!eval.estGagnant) continue;

        final resultat = PronosticResultatUtilisateur.depuisPronosticClassique(
          courseKey:           p.courseKey,
          dateCourse:          p.datePronostic,
          typePari:            type,
          predictionIA:        selection,
          arriveePMUComplete:  arriveeStr,
          gagnant:             true,
          ordreExact:          eval.ordreExact,
          nbTrouves:           eval.nbTrouves,
          nbRequis:            nb,
          source:              'suiteIAClassique',
        );

        // ★ A38 : l'issue de l'écriture est CONSOMMÉE, plus jetée.
        //   `dejaDans` et `nbAjoutes` ne comptent que ce qui a été réellement
        //   accepté par le magasin : sinon un refus du repository était suivi
        //   d'un « ajouté » et du drapeau de migration.
        final IssueAjoutResultat issueAjout =
            await repo.ajouterOuRemplacerAvecIssue(resultat);
        if (issueAjout == IssueAjoutResultat.ajoutee) {
          dejaDans.add(cleDedup); // éviter le doublon dans cette même passe
          nbAjoutes++;
        } else {
          nbRefuses++;
          if (kDebugMode) {
            debugPrint('[v10.80 suiteIAClassique] écriture NON acceptée '
                '(${issueAjout.name}) pour $cleDedup');
          }
        }
      }
    }

    if (kDebugMode) {
      debugPrint('[v10.80 suiteIAClassique] $nbAjoutes réussites dérivées ajoutées'
          ' · $nbRefuses écriture(s) non acceptée(s)');
    }

    return AlimentationRepositoryResultat(
      nbAjoutes: nbAjoutes,
      nbRefuses: nbRefuses,
    );
  }

  /// ★ v10.80 : Migration one-shot — alimente le repository depuis tout l'historique.
  /// Protégée par flag 'ia_migration_suite_ia_classique_v1_done'.
  /// Idempotente — sans effet si déjà exécutée.
  ///
  /// ★ BLOC 3 / LOT 6 — A38 : LA MÉTHODE REND UN [ResultatMigrationDemarrage].
  ///
  /// ── CE QUI ÉTAIT FAUX ────────────────────────────────────────────────
  ///   1. `alimenterRepositoryDepuisPronosticsClassiques()` attendait un
  ///      `ajouterOuRemplacer()` rendant `void` : un refus du repository (reset,
  ///      magasin, coordination) était indiscernable d'un ajout, et la clé était
  ///      ajoutée à `dejaDans` + `nbAjoutes++` quand même.
  ///   2. L'issue de `_ecrireProtege` était jetée : un refus par reset ou par le
  ///      magasin n'empêchait pas la migration de se dire terminée.
  ///
  /// ── CE QUE LE CORRECTIF FAIT ────────────────────────────────────────
  ///   · l'issue de chaque écriture est CONSOMMÉE (ajouterOuRemplacerAvecIssue) ;
  ///   · l'issue de l'écriture du drapeau est CONSOMMÉE (`ResultatEcriture`) ;
  ///   · le drapeau n'est annoncé posé QUE si l'écriture a été acceptée, et
  ///     seulement si AUCUNE écriture de résultat n'a été refusée.
  /// ⚠️ AUCUNE RÈGLE N'EST TOUCHÉE : toujours les seuls GAGNANTS (v1), topNIA
  ///    figé, source `suiteIAClassique`, `utilisableApprentissage = false`.
  Future<ResultatMigrationDemarrage> migrerSuiteIAClassiqueSiBesoin() async {
    const nom = 'migrerSuiteIAClassiqueSiBesoin';
    final repriseHistorique = _loaded && !lectureHistoriqueUtilisable;
    await _load();
    final prefs = await SharedPreferences.getInstance();
    // ★ A38 (D2) — lecture DURABLE du drapeau : un refus antérieur a pu laisser
    //   `true` dans le CACHE du greffon alors que le disque n'a rien reçu.
    final migrationFaite = await _drapeauDejaPose(
        prefs, _migrationSuiteIAClassiqueKey, nom);
    if (migrationFaite == null) {
      return const ResultatMigrationDemarrage(
        nom: nom,
        etat: EtatMigrationDemarrage.echec,
        detail: 'drapeau non confirmé : relecture du magasin impossible',
      );
    }
    if (migrationFaite) {
      return const ResultatMigrationDemarrage(
        nom: nom,
        etat: EtatMigrationDemarrage.dejaTerminee,
      );
    }

    // Retenter uniquement l'historique en erreur, sans recharger les poids,
    // les statistiques ni les autres services. Ne pas franchir un reset.
    if (repriseHistorique && !lectureHistoriqueUtilisable &&
        _loaded && !_resetEnCours) {
      final revision = _revisionEtatV6;
      try {
        await prefs.reload();
        if (_resetEnCours || !_loaded || revision != _revisionEtatV6) {
          return const ResultatMigrationDemarrage(
            nom: nom,
            etat: EtatMigrationDemarrage.echec,
            detail: 'relecture interrompue par une modification concurrente',
          );
        }
        _lireHistoriquePronostics(prefs);
      } catch (e) {
        _issueLectureHistorique = IssueLectureHistoriqueIA.echec;
        _erreurLectureHistorique = e;
      }
    }

    // ★ A38 (D1) — GARDE DE SOURCE, AVANT l'alimentation du repository et AVANT
    //   le marqueur. Un historique ILLISIBLE n'est pas un historique vide :
    //   sans cette garde, la migration concluait « aucun pronostic résolu » et
    //   posait son drapeau — le rattrapage était perdu pour toujours.
    if (!lectureHistoriqueUtilisable) {
      if (kDebugMode) {
        debugPrint('[v10.80] Migration suite IA classique — historique '
            '${_issueLectureHistorique.name} '
            '(${_erreurLectureHistorique ?? "lecture incomplète"}) '
            '— drapeau NON posé');
      }
      return ResultatMigrationDemarrage(
        nom: nom,
        etat: EtatMigrationDemarrage.echec,
        detail: 'historique des pronostics '
            '${_issueLectureHistorique.name} : '
            '${_erreurLectureHistorique ?? "lecture incomplète"} '
            '— drapeau NON posé',
      );
    }

    // ★ A38 (D3) — contrôle de lecture du DÉPÔT CIBLE, avant toute alimentation
    //   (éviter une application partielle suivie d'un faux état terminé).
    final Object? depotInexploitable =
        await PronosticResultatsRepository.instance.causeDepotInexploitable();
    if (depotInexploitable != null) {
      if (kDebugMode) {
        debugPrint('[v10.80] Migration suite IA classique — dépôt des '
            'résultats inexploitable : $depotInexploitable '
            '— drapeau NON posé, blob original préservé');
      }
      return ResultatMigrationDemarrage(
        nom: nom,
        etat: EtatMigrationDemarrage.echec,
        detail: 'dépôt des résultats illisible : $depotInexploitable '
            '— drapeau NON posé, blob original préservé',
      );
    }

    if (kDebugMode) {
      debugPrint('[v10.80] Migration suite IA classique — démarrage…');
    }

    // Tous les pronostics résolus de l'historique
    final resolus = _pronostics.where((p) => p.resultatsReels).toList();
    final AlimentationRepositoryResultat alimentation;
    try {
      alimentation =
          await alimenterRepositoryDepuisPronosticsClassiques(resolus);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[v10.80] Migration suite IA classique — alimentation en '
            'échec : $e');
      }
      return ResultatMigrationDemarrage(
        nom: nom,
        etat: EtatMigrationDemarrage.echec,
        detail: 'alimentation en échec : $e — drapeau NON posé',
      );
    }

    // ★ A38 : au moins une écriture de résultat refusée ⇒ le dépôt est
    //   incomplet. Le drapeau NE DOIT PAS être posé : la migration sera
    //   rejouée (le rejeu est idempotent, aucune perte, aucun doublon).
    if (alimentation.nbRefuses > 0) {
      if (kDebugMode) {
        debugPrint('[v10.80] Migration suite IA classique — '
            '${alimentation.nbRefuses} écriture(s) refusée(s) : drapeau NON posé');
      }
      return ResultatMigrationDemarrage(
        nom: nom,
        etat: EtatMigrationDemarrage.refusee,
        ecrituresConfirmees: alimentation.nbAjoutes,
        relecture: resolus.length,
        detail: '${alimentation.nbRefuses} écriture(s) de résultat refusée(s) '
            '— drapeau NON posé, migration à rejouer',
      );
    }

    // ★ B5c-P2 : écriture directe protégée (une seule opération disque).
    //   Placée exactement là où était `setBool` : après l'alimentation du
    //   repository, avant le log de fin. Aucune sauvegarde ajoutée.
    // ★ B5c-C2 : propagation historique rétablie — avant P2, l'exception de
    //   `prefs.setBool` remontait. Un refus par reset ne lève jamais.
    final ResultatEcriture resultatDrapeau = await _ecrireProtege(
        (prefs) => _ecrireBoolOuLeve(prefs, _migrationSuiteIAClassiqueKey, true),
        propagerErreur: true);

    // ★ A38 : le drapeau est réellement posé seulement si l'écriture a été
    //   ACCEPTÉE. `refuseeParReset` et `refuseeParMagasin` ne sont pas des
    //   succès : la migration reste à refaire.
    if (resultatDrapeau != ResultatEcriture.ecrite) {
      // ★ A38 (D2) — le refus a laissé `true` dans le CACHE du greffon.
      //   On réaligne sur le magasin et on mémorise que cette clé n'est PAS
      //   confirmée : la prochaine tentative ne conclura pas `dejaTerminee`
      //   sur la seule lecture du cache.
      _drapeauxNonConfirmes.add(_migrationSuiteIAClassiqueKey);
      try {
        await prefs.reload();
        _drapeauxNonConfirmes.remove(_migrationSuiteIAClassiqueKey);
      } catch (e) {
        if (kDebugMode) {
          debugPrint('[v10.80] resynchronisation du cache impossible : $e');
        }
      }
      if (kDebugMode) {
        debugPrint('[v10.80] Migration suite IA classique — drapeau NON posé '
            '(${resultatDrapeau.name})');
      }
      return ResultatMigrationDemarrage(
        nom: nom,
        etat: EtatMigrationDemarrage.refusee,
        ecrituresConfirmees: alimentation.nbAjoutes,
        relecture: resolus.length,
        detail: 'drapeau de migration NON écrit (${resultatDrapeau.name}) '
            '— migration à rejouer',
      );
    }

    if (kDebugMode) {
      debugPrint('[v10.80] Migration suite IA classique — terminée.');
    }

    return ResultatMigrationDemarrage(
      nom: nom,
      etat: resolus.isEmpty
          ? EtatMigrationDemarrage.vide
          : EtatMigrationDemarrage.terminee,
      ecrituresConfirmees: alimentation.nbAjoutes,
      relecture: resolus.length,
      detail: resolus.isEmpty
          ? 'aucun pronostic résolu dans l\'historique'
          : null,
    );
  }

  // ══════════════════════════════════════════════════════════════════════
  //  ★ v10.77 — Diagnostic PronosticResultatsRepository (preuve d'injection)
  // ══════════════════════════════════════════════════════════════════════

  /// Retourne un rapport lisible (et loggable) prouvant l'injection des gros paris
  /// dans les stats utilisateur, sans toucher au gradient.
  ///
  /// Vérifié :
  ///  [1] nb résultats chargés depuis PronosticResultatsRepository
  ///  [2] nb injectés dans les stats utilisateur (utilisableStatsUtilisateur=true)
  ///  [3] nb visibles dans Tiercé pour la date donnée (par défaut 21/05/2026)
  ///  [4] assert : aucun utilisé pour apprentissage (utilisableApprentissage=false)
  Map<String, dynamic> diagnosticPronosticRepository({DateTime? dateVerif}) {
    final repo = PronosticResultatsRepository.instance;
    final tous = repo.tous;
    final utilisablesStats = repo.utilisablesStats;

    // [1] Total chargés
    final nbCharges = tous.length;

    // [2] Injectés dans stats utilisateur
    final nbStats = utilisablesStats.length;

    // [3] Tiercé pour la date de vérification
    //
    // ★ BLOC 3 / LOT 2 — A39 : LA SENTINELLE `DateTime(2026, 5, 21)` EST RETIRÉE.
    //
    //   AVANT : `final date = dateVerif ?? DateTime(2026, 5, 21);` — une date
    //   de diagnostic FIGÉE en production. Sans `dateVerif`, le rapport
    //   comptait les Tiercé d'un 21 mai 2026 arbitraire, sans rapport avec les
    //   données réellement présentes : le diagnostic pouvait annoncer 0 alors
    //   que le dépôt contenait des Tiercé d'une autre journée.
    //
    //   APRÈS : sans `dateVerif`, le rapport couvre TOUTES les journées
    //   présentes dans le dépôt — ce que la question « les gros paris sont-ils
    //   injectés ? » demande réellement. Avec `dateVerif`, le comportement
    //   historique est strictement conservé (filtre sur la journée demandée).
    //   AUCUNE date n'est inventée : `dateVerif == null` ne produit pas de
    //   date de remplacement, il retire le filtre.
    final DateTime? date = dateVerif;
    final tiercesDate = utilisablesStats
        .where((r) =>
            r.typePari.contains('Tierc') &&
            (date == null ||
                (r.dateCourse.year == date.year &&
                    r.dateCourse.month == date.month &&
                    r.dateCourse.day == date.day)))
        .toList();
    final nbTiercesDate = tiercesDate.length;
    final tiercesGagnantsDate = tiercesDate.where((r) => r.gagnant).length;

    // [4] Sécurité apprentissage — aucun grosParisSurveiller avec apprentissage=true
    final violationGradient = tous.where((r) =>
        r.source == 'grosParisSurveiller' && r.utilisableApprentissage).length;

    final rapport = {
      'nbCharges':              nbCharges,
      'nbInjectesStats':        nbStats,
      'nbTierceDate':           nbTiercesDate,
      'nbTiercesGagnantsDate':  tiercesGagnantsDate,
      'dateVerif':              date == null
          ? 'toutes journées'
          : '${date.day.toString().padLeft(2,'0')}/${date.month.toString().padLeft(2,'0')}/${date.year}',
      'violationGradient':      violationGradient,
      'ok':                     violationGradient == 0,
    };

    if (kDebugMode) {
      debugPrint('[v10.77 PREUVE] ════════════════════════════════');
      debugPrint('[v10.77 PREUVE] [1] chargés depuis repo   : $nbCharges');
      debugPrint('[v10.77 PREUVE] [2] injectés dans stats   : $nbStats');
      debugPrint('[v10.77 PREUVE] [3] Tiercé ${rapport['dateVerif']} : $nbTiercesDate (gagnants: $tiercesGagnantsDate)');
      debugPrint('[v10.77 PREUVE] [4] violations gradient   : $violationGradient (doit être 0)');
      debugPrint('[v10.77 PREUVE] ════════════════════════════════');
    }

    return rapport;
  }

  /// ★ v9.99 : Précision "Aujourd'hui" calculée directement depuis _pronostics
  /// (source de vérité temps réel) sans passer par historiqueComplet.
  /// historiqueComplet n'est mis à jour qu'après analyseJourneeComplete()
  /// → affichage 0/0 toute la journée avant l'analyse. Ce getter corrige ça :
  /// dès qu'un résultat est enregistré via enregistrerResultat(), il est
  /// immédiatement visible dans le filtre "Aujourd'hui".
  Map<String, Map<String, int>> get precisionAujourdhuiDepuisPronostics {
    final now = DateTime.now();
    final debutJour = DateTime(now.year, now.month, now.day);
    final finJour   = debutJour.add(const Duration(days: 1));

    // Collecter les pronostics résolus AUJOURD'HUI
    // ★ v10.36 : On n'accepte que les pronostics dont la date est strictement
    // dans la journée courante (00h00 → 23h59). Le fallback 48h a été supprimé
    // car il faisait apparaître les pronostics d'hier soir le matin suivant.
    // ★ v10.37 : Fenêtre élargie à -3 minutes (au lieu de -1) pour couvrir
    // les courses finissant entre 23h57 et minuit sans les rater.
    final pronosDuJour = _pronostics.where((p) =>
        p.resultatsReels &&
        p.datePronostic.isAfter(debutJour.subtract(const Duration(minutes: 3))) &&
        p.datePronostic.isBefore(finJour)).toList();

    // Si rien aujourd'hui → retourner vide (pas de fallback sur jours précédents)
    final source = pronosDuJour;

    // Agréger par type de pari
    final Map<String, int> nb      = {};
    final Map<String, int> bons    = {};
    final Map<String, int> ordre   = {};
    final Map<String, int> desord  = {};

    for (final p in source) {
      final type = p.typePariConseille ?? '';
      if (type.isEmpty || type == 'Inconnu' || type == 'À surveiller') continue;
      // ★ ARB-57 : une ABSTENTION réglementaire sort du dénominateur ET du
      //   numérateur. Elle n'est pas un échec : la compter comme tel
      //   sous-estimerait le taux de réussite publié par type.
      if (estAbstentionReglementaire(p, type)) continue;
      nb[type]     = (nb[type]     ?? 0) + 1;
      if (_estBonConseilParType(p, type)) {
        bons[type] = (bons[type]   ?? 0) + 1;
        final ord  = _estOrdreExact(p, type);
        if (ord == true)  ordre[type]  = (ordre[type]  ?? 0) + 1;
        if (ord == false) desord[type] = (desord[type] ?? 0) + 1;
      }
    }

    // Construire le résultat { typePari → {nb, bons, ordre, desordre} }
    final result = <String, Map<String, int>>{};
    for (final type in nb.keys) {
      result[type] = {
        'nb':      nb[type]     ?? 0,
        'bons':    bons[type]   ?? 0,
        'ordre':   ordre[type]  ?? 0,
        'desordre':desord[type] ?? 0,
      };
    }
    return result;
  }
  /// ★ E2 — Filtre d'éligibilité calendrier : SOURCE UNIQUE (condition 3).
  ///
  /// Règles STRICTEMENT inchangées, appliquées à l'identique aux deux sources
  /// (mémoire de travail et archive) :
  ///   • le pronostic doit porter un résultat réel (`resultatsReels`) ;
  ///   • sa `datePronostic` doit tomber dans le mois demandé ;
  ///   • son `typePariConseille` doit être valide (non vide, ni « Inconnu »,
  ///     ni « À surveiller »).
  ///
  /// Un pronostic NON RÉSOLU n'est donc jamais éligible : il ne peut jamais
  /// créer de journée (condition 3).
  ///
  /// Retourne la date du pronostic s'il est éligible, `null` sinon.
  DateTime? _dateCalendrierEligible(IaPronostic p, int annee, int mois) {
    if (!p.resultatsReels) return null;
    final d = p.datePronostic;
    if (d.year != annee || d.month != mois) return null;
    final type = p.typePariConseille ?? '';
    if (type.isEmpty || type == 'Inconnu' || type == 'À surveiller') return null;
    return d;
  }

  /// ★ E2 + A2 — Pronostics éligibles du mois : MÉMOIRE DE TRAVAIL
  /// **arbitrée avec** l'ARCHIVE.
  ///
  /// Objectif : rendre visibles dans le calendrier les journées dont les
  /// pronostics ont été évincés du blob de travail (plafond `_maxPronostics`
  /// ou purge à 90 jours) mais qui subsistent dans l'archive mensuelle.
  ///
  /// ★ A2 : la mémoire n'est plus prioritaire À L'AVEUGLE. Pour un même
  /// `courseKey`, la version retenue est celle qui est la PLUS AUTORITAIRE
  /// au sens de `IaArchiveService.comparerAutorite` — règle de lecture pure,
  /// identique à celle appliquée par `_premiumSourceGagnantLeJour`.
  /// Conséquence voulue : une fiche active NON RÉSOLUE ne masque plus une
  /// fiche archivée RÉSOLUE, et la journée correspondante redevient visible.
  ///
  /// Garanties conservées (conditions 1, 3, 7 de l'autorisation E2) :
  ///   • UNICITÉ PAR COURSE : une seule version par `courseKey`, quel que
  ///     soit le nombre d'entrées (mémoire, archive, doublons éventuels).
  ///     Aucun double comptage possible dans les agrégats du jour.
  ///   • AUCUN DOUBLON : l'apport d'archive est dédoublonné par `courseKey`
  ///     ET exclut toute course déjà traitée à l'étape mémoire.
  ///   • UNE SEULE VERSION PAR COURSE DANS L'ARCHIVE : l'apport d'archive
  ///     utilise `versionRetenue(courseKey)` (ordre d'autorité interne de
  ///     `IaArchiveService`, INCHANGÉ), jamais une version écartée.
  ///   • COHÉRENCE DES DATES : le filtre `_dateCalendrierEligible` est
  ///     appliqué à l'identique APRÈS sélection, sur la version retenue.
  ///   • LECTURE SEULE : l'archive n'est jamais écrite, jamais réintégrée, et
  ///     `_pronostics` n'est jamais modifié (condition 7).
  ///   • Si l'archive n'est pas encore chargée, `versionsDuMoisParDate`
  ///     retourne une liste vide : la fonction dégénère exactement en
  ///     l'ancien comportement (mémoire seule).
  List<IaPronostic> _pronosticsDuMoisFusionnes(int annee, int mois) {
    final List<IaPronostic> resultat = [];

    // ── 1. Mémoire de travail, version ARBITRÉE par autorité ──────────────
    // `_pronostics` est parcouru dans son ordre : la PREMIÈRE occurrence d'un
    // `courseKey` fixe la fiche active de référence, exactement comme
    // `getPronostic()` (firstWhere). Les occurrences suivantes — anormales —
    // sont ignorées, ce qui garantit l'unicité par course.
    final IaArchiveService archive = IaArchiveService.instance;
    final Set<String> clesTraitees = <String>{};
    for (final p in _pronostics) {
      if (!clesTraitees.add(p.courseKey)) continue;
      // A2 : la fiche la plus autoritaire entre actif et archive.
      // `_versionLaPlusAutoritaire` reçoit directement la fiche active :
      // aucune recherche linéaire supplémentaire (l'archive est indexée O(1)).
      final IaPronostic retenue =
          _versionLaPlusAutoritaire(p, archive.versionRetenue(p.courseKey)) ?? p;
      if (_dateCalendrierEligible(retenue, annee, mois) != null) {
        resultat.add(retenue);
      }
    }

    // ── 2. Archive : uniquement les courses ABSENTES de la mémoire ────────
    final String moisStr =
        '$annee-${mois.toString().padLeft(2, '0')}';
    final Set<String> dejaAjoutees = <String>{};

    for (final version in archive.versionsDuMoisParDate(moisStr)) {
      final String cle = version.courseKey;
      // Dédoublonnage de l'apport d'archive lui-même.
      if (!dejaAjoutees.add(cle)) continue;
      // Déjà arbitré à l'étape 1 : ne jamais produire deux entrées.
      if (clesTraitees.contains(cle)) continue;

      // Une seule version par course : celle retenue par l'autorité interne.
      final IaPronostic retenue = archive.versionRetenue(cle) ?? version;

      // Même filtre que la mémoire, re-vérifié APRÈS sélection.
      if (_dateCalendrierEligible(retenue, annee, mois) == null) continue;

      resultat.add(retenue);
    }

    return resultat;
  }

  /// ★ v10.25 : Données calendrier — agrège les pronostics résolus d'un mois donné
  /// par jour, et calcule le palier de couleur selon la logique typePariConseille.
  ///
  /// Paliers :
  ///  OR      : ≥ 1 pronostic correct sur Quinté+, Quarté+ ou Tiercé (ordre ou désordre)
  ///  VERT    : taux ≥ 30%
  ///  JAUNE   : taux 25–29%
  ///  ORANGE  : taux 20–24%
  ///  ROUGE   : taux < 20%
  ///  GRIS    : aucune course ce jour
  ///
  /// ★ E2 : la source n'est plus `_pronostics` seul mais
  /// [\_pronosticsDuMoisFusionnes] (mémoire prioritaire + complément d'archive
  /// en lecture seule). Les filtres, les pourcentages, les paliers, la règle
  /// OR et la règle ⭐ sont inchangés.
  ///
  /// Retourne `Map<jourDuMois, DonneeJourCalendrier>`.
  Map<int, DonneeJourCalendrier> donneesCalendrierJour(int annee, int mois) {
    final Map<int, _AgregJourCal> aggr = {};

    for (final p in _pronosticsDuMoisFusionnes(annee, mois)) {
      final d = _dateCalendrierEligible(p, annee, mois);
      if (d == null) continue;

      final type = p.typePariConseille ?? '';
      if (type.isEmpty || type == 'Inconnu' || type == 'À surveiller') continue;

      final ag = aggr.putIfAbsent(d.day, () => _AgregJourCal());
      // ★ ARB-57 : le pronostic reste VISIBLE dans `pronostics` (le calendrier
      //   doit pouvoir l'afficher), mais il n'entre ni dans `nbCourses` ni
      //   dans `nbBons` : une abstention n'est pas une course jugée.
      //   `taux = nbBons / nbCourses` ne la compte donc plus comme un échec.
      ag.pronostics.add(p);
      if (estAbstentionReglementaire(p, type)) continue;
      ag.nbCourses++;

      if (_estBonConseilParType(p, type)) {
        ag.nbBons++;
        final ord = _estOrdreExact(p, type);
        if (ord == true)  ag.nbOrdre++;
        if (ord == false) ag.nbDesordre++;
      }
    }

    // Convertir en DonneeJourCalendrier avec palier calculé
    final result = <int, DonneeJourCalendrier>{};
    for (final entry in aggr.entries) {
      final ag  = entry.value;
      final taux = ag.nbCourses > 0 ? ag.nbBons / ag.nbCourses : 0.0;

      // OR : ≥ 1 pronostic correct sur Quinté+, Quarté+ ou Tiercé (ordre ou désordre)
      const typesNoblesOr = {
        'Quinté+', 'Quinté+ Ordre', 'Quinté+ Désordre',
        'Quarté+', 'Quarté+ Ordre', 'Quarté+ Désordre',
        'Tiercé',  'Tiercé Ordre',  'Tiercé Désordre',
      };
      final bool aUnNobleReussi = ag.pronostics.any((p) {
        final t = p.typePariConseille ?? '';
        return typesNoblesOr.contains(t) && _estBonConseilParType(p, t);
      });

      // ★ v10.26 : Seuils calibrés sur les données réelles (271 analyses)
      //  OR     : ≥ 1 Tiercé/Quarté+/Quinté+ réussi (ordre ou désordre) — exploit rare
      //  VERT   : taux ≥ 30%
      //  JAUNE  : taux 25-29%
      //  ORANGE : taux 20-24%
      //  ROUGE  : taux < 20%
      //  GRIS   : aucune course ce jour
      final PalierCalendrier palier;
      if (ag.nbCourses == 0) {
        palier = PalierCalendrier.gris;
      } else if (aUnNobleReussi) {
        palier = PalierCalendrier.or;
      } else if (ag.nbBons == 0 || taux < 0.20) {
        palier = PalierCalendrier.rouge;
      } else if (taux >= 0.30) {
        palier = PalierCalendrier.vert;
      } else if (taux >= 0.25) {
        palier = PalierCalendrier.jaune;
      } else {
        // taux >= 0.20 et < 0.25
        palier = PalierCalendrier.orange;
      }
      // ★ v10.38 : hasBestBet — validation stricte via historique multi-jours
      // Règle : ⭐ = au moins 1 des 5 widgets premium de CE JOUR (pas d'un autre jour)
      //         a affiché un conseil (courseKey + typePari + numéros exacts) GAGNANT.
      // Fallback : si aucune entrée historique pour ce jour → false (jamais fausse étoile).
      final String dateJour = '$annee-${mois.toString().padLeft(2,'0')}-${entry.key.toString().padLeft(2,'0')}';
      final List<PremiumPronosticDuJour> premiumCeJour =
          _premiumHistorique[dateJour] ?? [];

      // ★ v10.81b : hasBestBet — source de vérité identique à l'affichage des cartes.
      //
      // RÈGLE ABSOLUE : ⭐ sur la case calendrier ↔ au moins une carte gagnante dans
      // le détail journée vient réellement d'un widget Best Bet / Premium gagnant.
      //
      // Source de vérité commune :
      //   _DetailJourSheet.build() →  bons = dd.pronostics.where((p) =>
      //       IaMemoryService.instance.estBonConseil(p, p.typePariConseille ?? ''))
      //   donneesCalendrierJour()  →  _estBonConseilParType(prono, tp)
      //   Les deux appellent exactement la même fonction (estBonConseil est un wrapper 1:1).
      //
      // AVANT v10.81b : ag.pronostics.any() itérait sur TOUS les pronostics, y compris
      // les perdants → étoile fantôme possible si un premium perdant coïncidait avec l'arrivée.
      //
      // AUCUN fallback heuristique. Si les données premium sont absentes → false.
      final bool hasBestBet;
      if (premiumCeJour.isEmpty || ag.nbCourses == 0) {
        // Pas de données premium enregistrées ce jour → ⭐ impossible.
        // ag.nbCourses == 0 = aucun pronostic avec typePariConseille valide
        // (ex : jour sans ouverture appli) → aucune étoile fantôme possible.
        hasBestBet = false;
      } else {
        hasBestBet = ag.pronostics.any((prono) {
          if (!prono.resultatsReels) return false;
          final tp = prono.typePariConseille ?? '';
          if (tp.isEmpty) return false;
          // Condition 1 — même filtre que _DetailJourSheet :
          //   seuls les pronostics réellement gagnants (estBonConseil) sont affichés.
          //   Un perdant ne peut jamais déclencher ⭐, même si un premium lui correspond.
          if (!_estBonConseilParType(prono, tp)) return false;
          // Condition 2 — ce pronostic gagnant correspond à un premium gagnant strict.
          //   Validation exacte : courseKey + typePari + numéros + arrivée réelle.
          return premiumCeJour.any((premium) =>
              _estPremiumExactGagnantStrict(premium: premium, prono: prono));
        });
      }

      result[entry.key] = DonneeJourCalendrier(
        jour:       entry.key,
        nbCourses:  ag.nbCourses,
        nbBons:     ag.nbBons,
        nbOrdre:    ag.nbOrdre,
        nbDesordre: ag.nbDesordre,
        palier:     palier,
        pronostics: List.unmodifiable(ag.pronostics),
        hasBestBet: hasBestBet,
      );
    }
    return result;
  }

  /// ★ v9.0 : Stats par label IA (triées par nb décroissant)
  List<StatsParLabel> get statsParLabel {
    final list = _statsLabels.values.toList()
      ..sort((a, b) => b.nbTotal.compareTo(a.nbTotal));
    return list;
  }
  /// Seuils de confiance adaptatifs courants
  SeuilsConfianceAdaptatifs get seuilsConfiance => _seuils;

  // ══════════════════════════════════════════════════════════════════════════
  //  ★ §6 — LE MAGASIN DE CALIBRATION, ACCESSIBLE SANS I/O À L'APPEL
  // ══════════════════════════════════════════════════════════════════════════
  //
  //  DÉFAUT MESURÉ
  //  ─────────────
  //  `servirTableDecisionnelle` accepte un `MagasinCalibration?` FACULTATIF.
  //  Aucun appelant de production ne le fournissait (`grep -rn "magasin:" lib/`
  //  → 0 site hors définitions) : la chaîne rendait donc TOUJOURS
  //  « aucun magasin : table livrée de Fable », et une calibration réestimée
  //  n'aurait jamais pu être servie.
  //
  //  POURQUOI ICI, ET POURQUOI SYNCHRONE
  //  ───────────────────────────────────
  //  · `IaMemoryService` est le SEUL service déjà chargé au démarrage et déjà
  //    lu par tous les chemins de décision (`seuilsConfiance` ci-dessus).
  //    Créer un second singleton de calibration aurait dupliqué l'état.
  //  · La restauration est SYNCHRONE : `MagasinCalibration.restaurer()` lit
  //    `SharedPreferences`, dont le cache est déjà peuplé par `_load()`.
  //    Aucun `await` n'est donc ajouté sur le chemin de décision.
  //  · `null` est rendu tant que la préparation n'a pas eu lieu : les
  //    appelants retombent alors sur le comportement d'avant (table livrée),
  //    ce qui est SÛR et n'invente rien.
  //
  //  ⚠️ Ce magasin ne sert QUE la table de calibration du laboratoire D4. Il
  //     ne touche ni les 19 poids, ni V6, ni le TOP3 Learning, ni un seuil.
  MagasinCalibration? _magasinCalibration;

  /// Prépare le magasin, une fois `SharedPreferences` disponible.
  ///
  /// ⚠️ Appelée au démarrage (`initialiser()` de ce service), jamais sur un
  ///    chemin de décision : l'écriture disque n'a pas sa place là.
  Future<void> preparerMagasinCalibration() async {
    if (_magasinCalibration != null) return;
    _magasinCalibration = await MagasinCalibration.ouvrir();
  }

  /// Le magasin de calibration effectif, ou `null` s'il n'est pas préparé.
  ///
  /// ⚠️ Rend `null` plutôt que d'ouvrir le magasin à la volée : ouvrir
  ///    supposerait un `await` déguisé, donc une I/O sur un chemin de décision.
  MagasinCalibration? magasinCalibrationEffectif() => _magasinCalibration;

  List<IaPronostic>       get pronosticsAvecResultat =>
      _pronostics.where((p) => p.resultatsReels).toList();

  /// ★ CORRECTION BLOC 1 (BL1-A10) — HISTORIQUE **COMPLET** POUR LES
  ///   STATISTIQUES ET LES ÉVALUATIONS, DISTINCT DE L'HISTORIQUE
  ///   D'APPRENTISSAGE.
  ///
  /// DÉFAUT MESURÉ
  /// ─────────────
  /// `_pronostics` est plafonné à `_maxPronostics = 600` (:130) et les entrées
  /// sans résultat sont purgées à `_maxPronosticsAge = 90` jours (:134). Les
  /// entrées évincées ne sont PAS perdues : `_evincerAuDelaDeLaLimite()`
  /// (:2578) et `_securiserExcedentAvantEcriture()` (:2593) les confient à
  /// `IaArchiveService`. Mais AUCUN consommateur statistique ne relisait
  /// l'archive : `pronosticsAvecResultat` ne parcourt que la fenêtre vive.
  /// Conséquence : dès la 601ᵉ course, les taux affichés (calendrier,
  /// ROI/Value, profil, statut d'apprentissage) portaient sur une tranche
  /// glissante et non sur l'historique réellement conservé.
  ///
  /// CE QUI EST DÉLIBÉRÉMENT **SÉPARÉ**
  /// ───────────────────────────────────
  /// Ce getter n'est lu par AUCUN mécanisme d'apprentissage. `_apprendreParGradient`
  /// (:3760), `_mettreAJourPrecisionIA` (:5770) et le calcul de calibration
  /// continuent de lire `pronosticsAvecResultat`, dont le périmètre est
  /// INCHANGÉ. Élargir ce dernier aurait allongé les fenêtres d'apprentissage
  /// en silence — c'est précisément ce que le mandat interdit (§7).
  ///
  /// RÈGLES DE FUSION — AUCUNE INVENTION
  /// ────────────────────────────────────
  /// • Une entrée de la fenêtre vive PRIME : elle est l'état courant, l'archive
  ///   peut en contenir une version antérieure.
  /// • Une entrée d'archive n'est retenue que si sa `courseKey` est absente de
  ///   la fenêtre vive (dédoublonnage strict, jamais de fusion de champs).
  /// • Seules les entrées AVEC résultat officiel sont retournées, exactement
  ///   comme le getter d'apprentissage : la question posée est identique.
  /// • Aucune date, aucun score, aucun poids n'est recalculé.
  List<IaPronostic> get historiqueCompletAvecResultat {
    final vives = _pronostics.where((p) => p.resultatsReels).toList();
    final vues = vives.map((p) => p.courseKey).toSet();
    final archive = IaArchiveService.instance.versionsRetenues
        .where((p) => p.resultatsReels && !vues.contains(p.courseKey));
    if (archive.isEmpty) return vives;
    return <IaPronostic>[...vives, ...archive];
  }

  /// ★ v9.87 : Précision IA par hippodrome avec flag de fiabilité (tous hippos).
  /// Retourne { 'NomHippo': {'taux': double, 'nb': int, 'fiable': bool} }
  Map<String, Map<String, dynamic>> get precisionParHippodromeAvecFiabilite {
    final Map<String, int> total   = {};
    final Map<String, int> gagnes  = {};
    for (final p in _pronostics.where((p) => p.resultatsReels)) {
      final h = p.hippodrome;
      if (h.isEmpty) continue;
      total[h]  = (total[h]  ?? 0) + 1;
      gagnes[h] = (gagnes[h] ?? 0) + (p.rangFavoriIaDansArrivee == 1 ? 1 : 0);
    }
    final result = <String, Map<String, dynamic>>{};
    for (final h in total.keys) {
      final nb     = total[h]!;
      final taux   = (gagnes[h] ?? 0) / nb;
      result[h] = {'taux': taux, 'nb': nb, 'fiable': nb >= 5};
    }
    return result;
  }

  // ★ v9.92 POINT 4 : Matrice précision hippodrome × discipline
  // Clé : "HIPPODROME|DISCIPLINE" → {'nb': int, 'gagnes': int, 'top3': int}
  Map<String, Map<String, dynamic>> get precisionHippodromeXDiscipline {
    final Map<String, int> total  = {};
    final Map<String, int> gagnes = {};
    final Map<String, int> top3   = {};
    for (final p in _pronostics.where((p) => p.resultatsReels)) {
      if (p.hippodrome.isEmpty || p.discipline.isEmpty) continue;
      final key = '${p.hippodrome}|${p.discipline}';
      total[key]  = (total[key]  ?? 0) + 1;
      gagnes[key] = (gagnes[key] ?? 0) + (p.rangFavoriIaDansArrivee == 1 ? 1 : 0);
      top3[key]   = (top3[key]   ?? 0) + (p.rangFavoriIaDansArrivee != null && p.rangFavoriIaDansArrivee! <= 3 ? 1 : 0);
    }
    final result = <String, Map<String, dynamic>>{};
    for (final key in total.keys) {
      final nb = total[key]!;
      if (nb < 3) continue; // minimum 3 courses pour apparaître
      result[key] = {
        'nb':     nb,
        'gagnes': gagnes[key] ?? 0,
        'top3':   top3[key]   ?? 0,
        'tauxGagnant': (gagnes[key] ?? 0) / nb,
        'tauxTop3':    (top3[key]   ?? 0) / nb,
        'fiable': nb >= 5,
      };
    }
    return result;
  }

  // ★ v9.93 POINT 5 : Série chaude par type de pari
  // Analyse les derniers pronostics résolus pour détecter une série
  // de succès consécutifs sur un type de pari spécifique.
  // Retourne {'serie': N, 'type': 'Simple Gagnant', 'chaud': true/false}
  // ★ v9.93 POINT 2 : Annuler la pondération d'une journée atypique
  // Appelé depuis le journal IA quand l'utilisateur estime que l'IA
  // a eu tort de qualifier cette journée d'atypique.
  // Remet le compteur mensuel à la valeur précédente et relance
  // le gradient sur les pronostics du jour concerné avec facteur 1.0.
  Future<void> annulerJourneeAtypique(DateTime date) async {
    await _load();
    final moisKey = '${date.year}-${date.month}';
    final current = _poids.nbJourneesAtypiquesParMois[moisKey] ?? 0;
    if (current > 0) {
      _poids.nbJourneesAtypiquesParMois[moisKey] = current - 1;
    }

    // Supprimer l'entrée du journal correspondant à cette journée atypique
    _journal.removeWhere((e) =>
        e.methode == 'journee_atypique' &&
        e.date.year == date.year &&
        e.date.month == date.month &&
        e.date.day == date.day);

    // Relancer le gradient avec facteur 1.0 sur les pronostics du jour
    final dateDebut = DateTime(date.year, date.month, date.day);
    final dateFin   = dateDebut.add(const Duration(days: 1));
    final pronosticsJour = _pronostics.where((p) =>
        p.resultatsReels &&
        p.datePronostic.isAfter(dateDebut.subtract(const Duration(hours: 1))) &&
        p.datePronostic.isBefore(dateFin)).toList();

    if (pronosticsJour.isNotEmpty) {
      // ★ §4 : V6 remplace le gradient et le par-discipline.
      await _apprendreV6(facteurAtypique: 1.0);
    }

    // Journaliser l'annulation
    _journal.add(JournalEntree(
      date:               DateTime.now(),
      nomCourse:          'Annulation — Journée ${date.day}/${date.month}/${date.year}',
      discipline:         'Toutes',
      nbCoursesAnalysees: pronosticsJour.length,
      diagnostic:         '✅ Journée atypique annulée manuellement. '
                          'Gradient recalculé avec facteur ×1.0 sur '
                          '${pronosticsJour.length} pronostics.',
      avant:              _poids.snapshotPoids(),
      apres:              _poids.snapshotPoids(),
      scorePerf:          0,
      methode:            'annulation_atypique',
    ));

    await _save();
    notifyListeners();
  }

  Map<String, dynamic>? serieChaudePourType(String typePari) {
    // ★ v10.42 fix : filtre élargi — on n'exige plus rangFavoriIaDansArrivee != null
    // car les types multi-chevaux (Couplé, Tiercé, Quarté+, Quinté+) sont validés
    // via topNIA + arriveeReelle dans _estBonConseilParType(), pas via rangFavori seul.
    final resolus = _pronostics
        .where((p) => p.resultatsReels && p.typePariConseille == typePari)
        .toList()
      ..sort((a, b) => b.datePronostic.compareTo(a.datePronostic));

    if (resolus.isEmpty) return null;

    // ★ v10.42 fix CRITIQUE : on remplace l'ancienne fonction locale isGagnant()
    // (qui ne regardait que le rang du 1er cheval IA — trop permissive pour
    // Couplé Placé, Couplé Gagnant, Tiercé, etc.) par _estBonConseilParType()
    // qui applique les règles métier strictes par type de pari :
    //   - Couplé Placé  : les 2 chevaux IA doivent être dans le top 3 réel
    //   - Couplé Gagnant: les 2 chevaux IA doivent être dans le top 2 réel
    //   - Tiercé        : au moins 2 des 3 chevaux IA dans le top 3 réel
    //   - Quarté+       : au moins 3 des 4 chevaux IA dans le top 4 réel
    //   - Quinté+       : au moins 4 des 5 chevaux IA dans le top 5 réel
    //   - Simple Gagnant: le cheval IA doit être 1er
    //   - Simple Placé  : le cheval IA doit être dans le top 3
    int serieCourante = 0;
    for (final p in resolus) {
      // ★ ARB-57 : une ABSTENTION réglementaire ne prolonge pas la série, mais
      //   ne l'interrompt pas non plus. Avant, elle tombait dans le `else` et
      //   cassait la série : une incertitude d'effectif était donc publiée
      //   comme une contre-performance.
      if (estAbstentionReglementaire(p, typePari)) continue;
      if (_estBonConseilParType(p, typePari)) {
        serieCourante++;
      } else {
        break; // série interrompue — on s'arrête
      }
    }

    if (serieCourante < 2) return null; // pas de série significative
    return {
      'serie': serieCourante,
      'type':  typePari,
      'chaud': serieCourante >= 3,
    };
  }

  static Future<void> init() async {
    await _instance._load();
    // ★ §6 — le magasin de calibration est préparé APRÈS `_load()`, donc
    //   `SharedPreferences` est déjà ouvert. Aucune I/O n'est ainsi ajoutée
    //   sur un chemin de décision : `magasinCalibrationEffectif()` est un
    //   simple accès mémoire.
    await _instance.preparerMagasinCalibration();
    // ★ v10.75b : s'enregistrer dans le shim pour que QuasiGrosParisService
    // puisse accéder aux arrivées PMU sans dépendance circulaire
    IaMemoryPronosticsAccessor.register(() => _instance._pronostics);
  }

  /// ★ Lot 4 : Purge automatique des pronostics trop anciens sans résultat.
  /// Appelé lors de chaque _save si trop de pronostics sans résultat s'accumulent.
  void _purgerVieuxPronostics() {
    final now    = DateTime.now();
    final limite = now.subtract(const Duration(days: _maxPronosticsAge));
    final avant  = _pronostics.length;

    _pronostics.removeWhere((p) {
      // Ne supprimer que les pronostics SANS résultat réel ET trop anciens
      // Les pronostics avec résultat (pour l'apprentissage) sont conservés plus longtemps
      if (p.resultatsReels) return false; // garder les résultats réels
      return p.datePronostic.isBefore(limite);
    });

    final apres = _pronostics.length;
    if (apres < avant) {
      debugPrint('[IaMemory] 🧹 Purge : ${avant - apres} pronostics supprimés '
          '(> $_maxPronosticsAge jours sans résultat)');
    }
  }

  // ★ BOUTON PURGE MANUEL ─────────────────────────────────────────────────
  /// Purge IMMÉDIATE de tous les pronostics sans résultat réel.
  /// Appelé par le bouton "Purger courses sans résultat" dans ia_performance_screen.
  ///
  // ─── Résultat de la relance PMU ──────────────────────────────────────────
  // Retourné par relancerRecuperationPMU() pour afficher le journal détaillé.

  // ─── Relance manuelle de la récupération des résultats PMU ───────────────
  /// Cherche tous les pronostics PASSÉS sans résultat (courses déjà terminées)
  /// et tente de récupérer leur résultat sur l'API PMU.
  /// Ne supprime rien — seule la purge supprime.
  /// Retourne un rapport détaillé : {recuperes, introuvables, erreurs, details}
  Future<Map<String, dynamic>> relancerRecuperationPMU({
    void Function(String msg)? onProgress,
  }) async {
    await _load();
    final now = DateTime.now();

    // Sélectionner uniquement les pronostics PASSÉS sans résultat
    // "passé" = heureDepart < maintenant - 30 min
    final aRelancer = _pronostics.where((p) {
      if (p.resultatsReels) return false; // déjà traité
      final diff = p.datePronostic.difference(now).inMinutes;
      return diff <= -30; // course terminée depuis au moins 30 min
    }).toList()
      ..sort((a, b) => b.datePronostic.compareTo(a.datePronostic)); // plus récentes en premier

    if (aRelancer.isEmpty) {
      return {
        'recuperes': 0,
        'introuvables': 0,
        'erreurs': 0,
        'total': 0,
        'details': <String>[],
        'message': 'Aucun pronostic passé sans résultat trouvé.',
        // ★ A6 n° 2-b-1 : les compteurs de MESURE L0 existent aussi sur cette
        //   sortie anticipée — un appelant qui lit les clés les trouve
        //   toujours, sans branche conditionnelle. Ici aucun parcours n'a eu
        //   lieu, donc aucune lecture L0 : les trois compteurs valent 0.
        'l0Present': 0,
        'l0Absent': 0,
        'incoherencesDate': 0,
        // ★ A6 n° 2-b-2 : mêmes clés sur la sortie anticipée, pour qu'aucun
        //   appelant n'ait à tester leur présence. Aucune course n'étant
        //   sélectionnée, aucun chargement historique n'a lieu.
        'historiqueTente':  false,
        'journeeChargee':   null,
        'coursesChargees':  0,
        'journeesRestantes': 0,
        'l0PresentAvant':   0,
        'l0PresentApres':   0,
        // ★ A6 n° 2-b-3 : clés de la règle « L0 source unique », présentes
        //   sur la sortie anticipée pour qu'aucun appelant n'ait à tester
        //   leur présence. Aucune course sélectionnée ⇒ aucun enregistrement.
        'enregistresDepuisL0': 0,
        'exAequoDifferes':     0,
      };
    }

    onProgress?.call('🔍 ${aRelancer.length} course(s) à relancer…');

    int recuperes   = 0;
    int introuvables = 0;
    int erreurs     = 0;
    final details   = <String>[];

    // ═══════════════════════════════════════════════════════════════════════
    //  ★ A6 n° 2-b-1 — COMPTEURS D'OBSERVATION DE L0 (MESURE SEULE).
    //
    //  OBJET : mesurer, parmi les courses que P3 sélectionne, combien
    //  possèdent déjà une arrivée officielle dans L0 et combien n'en ont pas.
    //  Ces trois compteurs ne pilotent AUCUNE décision :
    //    • ils ne filtrent pas `aRelancer` (établi avant, l.1134-1139) ;
    //    • ils ne modifient pas `arriveeOfficielle` (construit uniquement
    //      depuis les rapports PMU, dans la boucle ci-dessous) ;
    //    • ils ne modifient pas les arguments d'`enregistrerResultat()`
    //      (l.1376-1382) ;
    //    • ils n'écrivent rien : `arrivee()` rend une COPIE PROFONDE.
    //
    //  PORTÉE DE LA PREUVE — à ne pas surinterpréter : ces compteurs prouvent
    //  le FONCTIONNEMENT du comptage. Ils ne mesurent le taux de couverture
    //  RÉEL des utilisateurs qu'une fois exécutés sur des données réelles.
    //  Aucun taux n'est déduit ici d'un jeu simulé.
    // ═══════════════════════════════════════════════════════════════════════
    int l0Present       = 0; // courses avec arrivée officielle dans L0
    int l0Absent        = 0; // courses sans arrivée officielle dans L0
    int incoherencesDate = 0; // courseKey et datePronostic se contredisent

    // ═══════════════════════════════════════════════════════════════════════
    //  ★ A6 n° 2-b-3 — COMPTEURS DE LA RÈGLE « L0 SOURCE UNIQUE ».
    //
    //  Ces deux compteurs mesurent ce que la boucle de récupération DÉCIDE :
    //    • `enregistresDepuisL0` : nombre de résultats effectivement enregistrés,
    //      et il n'en existe plus qu'une seule origine possible — L0 ;
    //    • `exAequoDifferes` : nombre d'arrivées L0 RICHES EN EX ÆQUO qui ont
    //      été VOLONTAIREMENT différées parce qu'`IaPronostic.arriveeReelle`
    //      est une liste PLATE, incapable de représenter un groupe d'ex æquo
    //      sans le dégrader silencieusement.
    // ═══════════════════════════════════════════════════════════════════════
    int enregistresDepuisL0 = 0; // résultats enregistrés, tous issus de L0
    int exAequoDifferes     = 0; // arrivées L0 avec ex æquo → différées
    /// Détail des incohérences de date, borné pour ne pas noyer le journal.
    const maxIncoherencesDetaillees = 10;

    // ═══════════════════════════════════════════════════════════════════════
    //  ★ A6 n° 2-b-2 — CHARGEMENT HISTORIQUE CONTRÔLÉ (UNE SEULE DATE).
    //
    //  OBJET : alimenter L0 pour les journées passées, AFIN QUE LA MESURE
    //  2-b-1 puisse ensuite constater une couverture. Ce bloc ne modifie
    //  AUCUNE décision de récupération : la boucle ci-dessous, les appels
    //  aux rapports PMU, `arriveeOfficielle` et les arguments transmis à
    //  `enregistrerResultat()` sont inchangés.
    //
    //  ÉTAPE 1 — COUVERTURE AVANT CHARGEMENT.
    //  On regroupe les pronostics NON RÉSOLUS par JOUR CALENDAIRE de
    //  `datePronostic` (et non par la date de la clé : c'est `datePronostic`
    //  qui pilote les URL de P3, donc c'est la seule base cohérente pour
    //  décider quelle journée charger).
    //
    //  ÉTAPE 2 — SÉLECTION D'UNE SEULE DATE.
    //  ★ A6 n° 2-b-3 : une journée est candidate dès qu'AU MOINS UNE de ses
    //  courses non résolues n'a pas d'arrivée L0 (`couvertes < courses`).
    //  La règle antérieure (`couvertes == 0`, soit « aucune course couverte »)
    //  rendait une journée PARTIELLEMENT couverte définitivement inéligible :
    //  ses courses dépourvues de L0 ne pouvaient plus jamais être enregistrées
    //  dès lors que L0 est la seule source d'arrivée (2-b-3). Le chargement
    //  est de nouveau possible pour ces journées, et reste borné à UNE date
    //  par exécution.
    //  Parmi elles on retient la PLUS ANCIENNE : sans cela les vieilles
    //  journées resteraient indéfiniment dernières et ne seraient jamais
    //  chargées. Le rechargement est impossible dans une même exécution :
    //  une seule date est retenue, et un ensemble `Set` de journée garantit
    //  qu'aucun doublon de date ne peut être produit — la structure le rend
    //  impossible par construction, non par vérification.
    //
    //  ÉTAPE 3 — UN SEUL APPEL, POSSIBLEMENT ABSENT.
    //  `sourceProgrammeHistorique` vaut `null` sur tout chemin qui ne l'a pas
    //  renseigné : dans ce cas RIEN n'est chargé et le comportement est
    //  exactement celui d'avant 2-b-2. Il n'y a donc aucun blocage synchrone
    //  nouveau sur les chemins existants.
    //
    //  ÉTAPE 4 — COUVERTURE APRÈS CHARGEMENT.
    //  Recomptée sur les SEULES courses de la journée chargée, pour rendre le
    //  diagnostic lisible (avant → après). Aucune arrivée n'est extraite :
    //  L0 est lu, jamais réinjecté.
    //
    //  ÉCHEC RÉSEAU : `sourceProgrammeHistorique` rend une liste vide et
    //  `ZoneTurfService.chargerProgramme` ne met RIEN en cache lorsqu'il
    //  échoue (ses `return []` précèdent les affectations `_cache[date]`).
    //  La journée reste donc « non couverte » et sera re-sélectionnée à
    //  l'exécution suivante : aucun échec n'est définitif.
    //
    //  ⚠️ AUCUNE LIMITE D'ÂGE N'EST INTRODUITE ICI. Le mandat l'interdit ;
    //  la purge à 90 jours et le plafond de 600 restent les seuls filtres,
    //  inchangés.
    // ═══════════════════════════════════════════════════════════════════════
    final nonResolus = _pronostics.where((p) => !p.resultatsReels).toList();

    // Regroupement par journée. `Set` de clés = aucune date en double.
    final clesJournee = <String>{};
    final parJournee = <String, List<IaPronostic>>{};
    final dateDeJournee = <String, DateTime>{};
    final aujourdHui = DateTime(now.year, now.month, now.day);
    for (final p in nonResolus) {
      final j = p.datePronostic;
      final cleJournee = '${j.year.toString().padLeft(4, '0')}-'
          '${j.month.toString().padLeft(2, '0')}-'
          '${j.day.toString().padLeft(2, '0')}';
      clesJournee.add(cleJournee);
      dateDeJournee[cleJournee] = DateTime(j.year, j.month, j.day);
      parJournee.putIfAbsent(cleJournee, () => <IaPronostic>[]).add(p);
    }

    /// Compte les courses d'une journée déjà couvertes par L0.
    int couvertesDuJour(List<IaPronostic> courses) => courses
        .where((p) => ArriveeOfficielleService.instance.arrivee(p.courseKey) != null)
        .length;

    int l0PresentAvant = 0;
    for (final p in nonResolus) {
      if (ArriveeOfficielleService.instance.arrivee(p.courseKey) != null) {
        l0PresentAvant++;
      }
    }

    // Journées candidates : AU MOINS UNE course non résolue sans L0
    // (`couvertes < courses`), ET journée déjà commencée.
    //
    // La borne « déjà commencée » n'est PAS une limite d'âge (interdite par
    // le mandat) : c'est une condition de SENS. Une journée future n'a, par
    // définition, aucune arrivée officielle — elle serait donc éternellement
    // « sans L0 » et serait chargée pour rien, en coût réseau pur, dès que
    // toutes les journées passées seraient couvertes. On l'exclut.
    // Triées de la plus ancienne à la plus récente ; la première est retenue.
    final journeesSansL0 = clesJournee
        .where((k) =>
            !dateDeJournee[k]!.isAfter(aujourdHui) &&
            couvertesDuJour(parJournee[k]!) < parJournee[k]!.length)
        .toList()
      ..sort();

    final journeeACharger = journeesSansL0.isEmpty ? null : journeesSansL0.first;

    int l0PresentApres = l0PresentAvant;
    int coursesChargees = 0;
    bool chargementTente = false;
    String? journeeChargee;

    if (journeeACharger != null && sourceProgrammeHistorique != null) {
      chargementTente = true;
      journeeChargee = journeeACharger;
      final j = parJournee[journeeACharger]!.first.datePronostic;
      final dateMinuit = DateTime(j.year, j.month, j.day);

      onProgress?.call('📅 Chargement historique du $journeeACharger…');

      try {
        // UN SEUL appel pour TOUTE la journée : les courses de cette journée
        // sont servies par la même réponse. Aucun appel par course ici.
        final reunions = await sourceProgrammeHistorique!(dateMinuit);
        coursesChargees = reunions.fold<int>(
            0, (n, r) => n + r.courses.length);

        // L0 vient d'être alimenté par `_capturerArriveesOfficielles`
        // (zone_turf_service.dart:239-243). On recompte, en lecture seule,
        // sur les SEULES courses de la journée chargée.
        l0PresentApres = 0;
        for (final p in nonResolus) {
          if (ArriveeOfficielleService.instance.arrivee(p.courseKey) != null) {
            l0PresentApres++;
          }
        }

        final couvertesJour = couvertesDuJour(parJournee[journeeACharger]!);
        details.add('📅 Historique $journeeACharger : ${reunions.length} '
            'réunion(s), $coursesChargees course(s) chargée(s), '
            '$couvertesJour couverte(s) en L0 après chargement');
      } catch (e) {
        // Échec ABSORBÉ : la journée reste non couverte et sera retentée à
        // l'exécution suivante. Aucun marquage, aucun abandon.
        details.add('⚠️ Historique $journeeACharger : échec de chargement '
            '($e) — réessai possible à la prochaine exécution');
      }
    } else if (journeeACharger == null && nonResolus.isNotEmpty) {
      details.add('📅 Aucune journée sans L0 à charger '
          '(${clesJournee.length} journée(s) déjà couverte(s))');
    }

    for (int i = 0; i < aRelancer.length; i++) {
      final p = aRelancer[i];
      final courseKey = p.courseKey;
      // Date depuis datePronostic (date réelle de la course).
      // Déclarée ICI, une seule fois, pour être partagée par la mesure L0
      // (ci-dessous) et par la construction de `dateStr` (plus bas).
      // Aucune de ses deux utilisations ne la modifie.
      final d = p.datePronostic;

      // ═════════════════════════════════════════════════════════════════════
      //  ★ A6 n° 2-b-1 — MESURE L0 (LECTURE PURE) + CONTRÔLE DE COHÉRENCE.
      //
      //      (1) LECTURE L0 — `arrivee(courseKey)` (arrivee_officielle_service
      //      .dart:593-599) rend une COPIE PROFONDE des rangs enregistrés,
      //      ou `null`. Aucune écriture, aucun accès réseau, aucun accès
      //      disque : `main.dart:83-101` charge L0 en RAM avant `runApp()`,
      //      et `arrivee()` ne lit QUE la RAM.
      //
      //      Clé interrogée = la clé BRUTE `courseKey`, EXACTEMENT la forme
      //      sous laquelle L0 est alimenté : `ZoneTurfService` construit
      //      `'R${numOfficiel}C$numOrdre' '_$dateStr'`
      //      (zone_turf_service.dart:192) et c'est cette clé qui est passée à
      //      `ArriveeOfficielleService.depuisJsonCourse` (l.193-196). La clé
      //      suffixée `memKey` (l.1373) n'est JAMAIS écrite dans L0 :
      //      l'interroger mesurerait une absence systématique, donc une
      //      mesure fausse.
      //
      //      Ce résultat N'EST PAS utilisé comme arrivée : il ne remplace
      //      jamais `arriveeOfficielle` (construite plus bas à partir des
      //      rapports PMU) et n'entre pas dans `enregistrerResultat()`.
      //
      //  (2) COHÉRENCE — `dateDepuisCourseKey(courseKey)` rend 'AAAA-MM-JJ'
      //      (date_utils.dart:145-170) ou `null` si la clé ne porte pas de
      //      date calendaire valide. On le compare à la date de
      //      `datePronostic`.
      //
      //      ⚠️ SIGNALER, JAMAIS CORRIGER (exigence explicite du mandat) :
      //      cette branche ne touche NI `dateStr` (calculé depuis
      //      `datePronostic` et utilisé tel quel dans l'URL), NI
      //      `keyAUtiliser`, NI les arguments d'`enregistrerResultat()`.
      //      Une incohérence est COMPTÉE et JOURNALISÉE, rien d'autre.
      //
      //  (3) PLACEMENT — la mesure est faite AVANT le contrôle de forme de
      //      `courseKey` et avant `continue`. Toute course SÉLECTIONNÉE par P3
      //      est donc comptée, y compris celle dont la clé est illisible :
      //      c'est ce qui rend l'invariant
      //        l0Present + l0Absent == total
      //      exactement vrai, et donc testable sans exception.
      // ═════════════════════════════════════════════════════════════════════
      final arriveeL0 = ArriveeOfficielleService.instance.arrivee(courseKey);
      if (arriveeL0 != null) {
        l0Present++;
      } else {
        l0Absent++;
      }

      final isoCle = dateDepuisCourseKey(courseKey);
      final isoPronostic = '${d.year.toString().padLeft(4, '0')}-'
          '${d.month.toString().padLeft(2, '0')}-'
          '${d.day.toString().padLeft(2, '0')}';
      if (isoCle != isoPronostic) {
        incoherencesDate++;
        if (incoherencesDate <= maxIncoherencesDetaillees) {
          details.add('⚠️ $courseKey : datePronostic=$isoPronostic ≠ date de '
              'la clé=${isoCle ?? "illisible"} — signalé, NON corrigé');
        }
      }

      // Parser le courseKey : R{numR}C{numC}_{JJMMAAAA}
      final match = RegExp(r'^R(\d+)C(\d+)_').firstMatch(courseKey);
      if (match == null) {
        erreurs++;
        details.add('❌ $courseKey : clé non reconnue');
        continue;
      }

      final numR = match.group(1)!;
      final numC = match.group(2)!;

      final jour  = d.day.toString().padLeft(2, '0');
      final mois  = d.month.toString().padLeft(2, '0');
      final annee = d.year.toString();
      final dateStr = '$jour$mois$annee';

      final nomCourt = p.nomCourse.length > 20
          ? '${p.nomCourse.substring(0, 20)}…'
          : p.nomCourse;
      onProgress?.call(
          '⚙️ (${i + 1}/${aRelancer.length}) $nomCourt — $jour/$mois');

      try {
        // ── ★ ACQUISITION CANONIQUE (point de passage unique) ──────────
        //  ⚠️ DÉFAUT CORRIGÉ AU PASSAGE : un HTTP 200 au corps non-JSON
        //     levait une exception à `jsonDecode` que ce bloc ne distinguait
        //     pas d'une absence de résultats. La cause est désormais NOMMÉE.
        final reponsePmu = await AcquisitionPmu.get(
          'programme/$dateStr/R$numR/C$numC/rapports-definitifs',
          delai: const Duration(seconds: 15),
        );

        if (!reponsePmu.estSucces) {
          introuvables++;
          details.add('⏳ $nomCourt ($jour/$mois) : '
              '${_libelleAcquisition(reponsePmu)}');
          continue;
        }

        final charge = reponsePmu.charge;
        if (charge is! List) {
          introuvables++;
          details.add('⏳ $nomCourt ($jour/$mois) : charge non-listable');
          continue;
        }

        final List<dynamic> rapports = charge;

        // ★ A6 n° 2-b-3 — LES RAPPORTS PMU NE FOURNISSENT PLUS L'ARRIVÉE.
        //
        //  Ancien comportement : `arriveeOfficielle`, reconstruite depuis les
        //  rapports, était transmise telle quelle à `enregistrerResultat()`.
        //  Nouvelle règle : l'arrivée ne peut provenir QUE de L0. La liste
        //  reconstruite est donc renommée `arriveePMU` et RESTREINTE au seul
        //  usage qui reste licite : servir de TÉMOIN de publication (une course
        //  dont les rapports ne contiennent aucun cheval n'a pas encore de
        //  résultat). Elle ne franchit JAMAIS la frontière d'`enregistrerResultat`.
        //
        //  Les COTES, elles, continuent d'être extraites des rapports : c'est
        //  l'autre raison d'être de cet appel HTTP, et le mandat exige de le
        //  conserver intégralement.
        final List<int> arriveePMU = []; // témoin de publication, jamais enregistré
        // ★ v10.31 : cotes PMU Simple Gagnant par numéro
        final Map<String, double> cotesParNumero = {};

        for (final r in rapports) {
          final typePari = r['typePari'] as String? ?? '';
          final rList    = (r['rapports'] as List<dynamic>? ?? []);
          if (rList.isEmpty) continue;

          // Simple Gagnant → cheval N°1 + cotes de tous les participants
          if (typePari == 'E_SIMPLE_GAGNANT') {
            for (final rap in rList) {
              final m = rap as Map<String, dynamic>;
              final n = int.tryParse(m['combinaison']?.toString().trim() ?? '');
              if (n == null) continue;
              if (arriveePMU.isEmpty) arriveePMU.add(n);
              // Dividende → cote (dividendePourUnEuro en centimes)
              final rawDiv = m['dividendePourUnEuro'] ?? m['dividende'];
              if (rawDiv != null) {
                final cote = (rawDiv as num).toDouble() / 100.0;
                if (cote > 1.0) cotesParNumero[n.toString()] = cote;
              }
            }
          }

          // Tiercé / Quarté / Quinté ordre → extraire la combinaison complète
          final isOrdre = (typePari.contains('TIERCE') ||
                           typePari.contains('TIERCÉ') ||
                           typePari.contains('QUARTE') ||
                           typePari.contains('QUINTE')) &&
                          !typePari.contains('DESORDRE') &&
                          !typePari.contains('DÉSORDRE') &&
                          !typePari.contains('4SUR5') &&
                          !typePari.contains('4_SUR_5');
          if (isOrdre && rList.isNotEmpty) {
            final rap   = rList.first as Map<String, dynamic>;
            final combo = rap['combinaison']?.toString() ?? '';
            for (final part in combo.split('-')) {
              final n = int.tryParse(part.trim());
              if (n != null && !arriveePMU.contains(n)) {
                arriveePMU.add(n);
              }
            }
          }

          // Simple Placé → top 3
          if (typePari == 'E_SIMPLE_PLACE') {
            for (final item in rList) {
              final n = int.tryParse(
                  (item as Map)['combinaison']?.toString() ?? '');
              if (n != null && !arriveePMU.contains(n)) {
                arriveePMU.add(n);
              }
            }
          }
        }

        // Témoin de publication : aucun cheval dans les rapports ⇒ la course
        // n'a pas encore de résultat. Ce n'est PAS une arrivée : elle n'est
        // jamais enregistrée. La récupération est simplement abandonnée pour
        // cette course, sans marquage, donc réessayable.
        if (arriveePMU.isEmpty) {
          introuvables++;
          details.add('⏳ $nomCourt ($jour/$mois) : rapports PMU sans cheval — résultat non publié');
          continue;
        }

        // ═══════════════════════════════════════════════════════════════════
        //  ★ A6 n° 2-b-3 — ENREGISTREMENT DEPUIS L0, ET RIEN D'AUTRE.
        //
        //  L0 a été relu EN TÊTE de cette itération (`arriveeL0`, l.1420) et
        //  n'a pas bougé depuis : `arrivee()` rend une copie profonde et aucun
        //  code de cette boucle n'écrit dans L0. `arriveeL0` est donc l'état
        //  exact de la source officielle pour cette course.
        //
        //  Trois issues, et trois seulement :
        //    (1) L0 absent → DIFFÉRER. Aucun résultat, aucun apprentissage,
        //        aucun marquage : la course reste non résolue et sera
        //        re-sélectionnée à l'exécution suivante. On ne reconstruit
        //        JAMAIS une arrivée depuis les rapports PMU.
        //    (2) L0 avec ex æquo → DIFFÉRER et SIGNALER. `arriveeReelle` est
        //        `List<int>?` (ia_memory_models.dart:285) : un groupe `[7, 4]`
        //        n'y est représentable qu'aplati, ce qui ferait passer le
        //        second cheval du groupe du rang 1 au rang 2 — `rangFavoriIA`
        //        et `scorePerformance` seraient alors faux, et l'apprentissage
        //        serait nourri d'une vérité déformée. On préfère ne rien
        //        apprendre que d'apprendre faux.
        //    (3) L0 exploitable → APLATIR (aucun groupe de plus d'un cheval,
        //        donc aucune perte d'information) et enregistrer, avec les
        //        cotes du jour. `enregistrerResultat` n'écrase jamais un
        //        résultat existant, ce qui satisfait « ne jamais modifier un
        //        résultat déjà enregistré » sans ajouter de code.
        // ═══════════════════════════════════════════════════════════════════
        if (arriveeL0 == null) {
          // (1) L0 absent : rien n'est enregistré, rien n'est marqué.
          introuvables++;
          details.add('⏸️ $nomCourt ($jour/$mois) : arrivée officielle L0 '
              'absente — enregistrement reporté, réessai possible');
          continue;
        }

        if (arriveeL0.any((g) => g.length > 1)) {
          // (2) Ex æquo : la structure officielle n'est pas représentable.
          exAequoDifferes++;
          final groupes = arriveeL0
              .map((g) => '[${g.join(',')}]')
              .join(' ');
          details.insert(
              0,
              '⚠️ $nomCourt ($jour/$mois) : ex æquo dans l\'arrivée L0 '
              '($groupes) — enregistrement REFUSÉ pour ne pas aplatir '
              'silencieusement l\'ordre officiel ; L0 non modifié');
          // ★ ARB-57 — ON NOMME LA CAUSE, SANS RIEN RÉSOUDRE.
          //
          //  Le refus est CORRECT : aplatir un ex æquo inventerait un ordre
          //  officiel. Mais sans cette consignation, la course restait
          //  indistingable d'une course dont le résultat n'est pas encore
          //  publié — donc éternellement « en attente », sans explication.
          //
          //  Aucun verdict, aucun rang, aucun gain, aucun apprentissage :
          //  seule la CAUSE de l'attente est écrite.
          {
            final aj = d.day.toString().padLeft(2, '0');
            final am = d.month.toString().padLeft(2, '0');
            final memKeyEx = '${courseKey}_$aj$am${d.year}';
            final idxEx = _pronostics.indexWhere((x) => x.courseKey == courseKey);
            await consignerResultatNonExploite(
              courseKey: idxEx >= 0 ? courseKey : memKeyEx,
              motif: 'exAequo',
            );
          }
          continue;
        }

        // (3) L0 exploitable : aplatissement sans perte (tout groupe est
        //     de longueur 1, garanti par le test ci-dessus).
        final List<int> arriveeL0Plate =
            <int>[for (final groupe in arriveeL0) ...groupe];

        // ── ★ A6 — CONTRÔLE D'APPARTENANCE DES PARTANTS (P3) ──────────────
        //  Placé AVANT `enregistrerResultat`, donc en AMONT de tout mécanisme
        //  protégé : rien n'est modifié dans le gradient, les poids, les
        //  seuils, la calibration, l'ELO ni la signature d'enregistrerResultat.
        //
        //  Liste fiable : `p.scoresIA` porte un score par partant analysé
        //  (`scores[p.numero] = p.scoreIA` pour chaque `partantsClasses`,
        //  l.2811-2814), déjà utilisée comme dénombrement de partants l.3692.
        //  Elle n'est PAS déduite de la longueur de l'arrivée.
        //
        //  Liste absente ou vide → `numerosEtrangers` rend `null` → contrôle
        //  IMPOSSIBLE, donc AUCUN refus : l'absence de liste fiable n'est
        //  jamais une preuve d'incohérence. Aucune arrivée déjà enregistrée
        //  n'est touchée : on refuse seulement d'en écrire une nouvelle.
        final Set<int> partantsP3 = p.scoresIA.keys
            .map(int.tryParse)
            .whereType<int>()
            .toSet();
        final etrangersP3 =
            numerosEtrangers(<List<int>>[arriveeL0Plate], partantsP3);
        if (etrangersP3 != null && etrangersP3.isNotEmpty) {
          introuvables++;
          details.insert(
              0,
              '⚠️ $nomCourt ($jour/$mois) : numéros absents des partants '
              '(${etrangersP3.join(', ')}) — enregistrement REFUSÉ, '
              'L0 non modifié');
          continue;
        }

        // Enregistrer le résultat dans la mémoire IA
        final aj  = d.day.toString().padLeft(2, '0');
        final am  = d.month.toString().padLeft(2, '0');
        // Construire la memKey au même format qu'alert_service
        final memKey = '${courseKey}_$aj$am${d.year}';
        // Essayer d'abord avec le courseKey direct (format ia_memory)
        // puis avec la clé suffixée (format alert_service)
        final idxDirect = _pronostics.indexWhere((x) => x.courseKey == courseKey);
        final keyAUtiliser = idxDirect >= 0 ? courseKey : memKey;

        await enregistrerResultat(
          courseKey:          keyAUtiliser,
          arriveeReelle:      arriveeL0Plate,
          cotesPmuParNumero:  cotesParNumero.isNotEmpty ? cotesParNumero : null,
          // ★ ARB-57 / ARB-A6 bis — L'EFFECTIF AUTHENTIQUE EST ICI DISPONIBLE.
          //
          //  Rectification mesurée : le commentaire précédent affirmait que
          //  « la source L0 ne fournit que l'arrivée, pas les statuts » et
          //  laissait donc `null`. C'était faux : L0 conserve justement
          //  `declares` (`ArriveeOfficielleService.declares`, écrit depuis
          //  `nombreDeclaresPartants` du programme PMU). Laisser `null`
          //  rabaissait l'effectif réglementaire au rang de borne inférieure
          //  et faussait le nombre de places payées.
          nbParticipantsDeclares: effectifInscritOfficiel(keyAUtiliser),
        );

        recuperes++;
        enregistresDepuisL0++;
        details.add('✅ $nomCourt ($jour/$mois) : arrivée officielle L0 '
            '${arriveeL0Plate.take(5).map((n) => "N°$n").join(" - ")} '
            'enregistrée');

      } catch (e) {
        erreurs++;
        details.add('❌ $nomCourt ($jour/$mois) : erreur réseau ($e)');
      }
    }

    // Sauvegarder et notifier
    if (recuperes > 0) {
      await _save();
      notifyListeners();
    }

    // ★ A6 n° 2-b-2 : ligne de diagnostic du chargement historique, AVANT
    //   celle de la mesure 2-b-1, pour que le lecteur voie « ce qui a été
    //   chargé » puis « ce qui est couvert ». Ajout de lignes uniquement.
    details.insert(
        0,
        chargementTente
            ? '📅 Historique : $journeeChargee chargée · '
                '$coursesChargees course(s) · L0 avant=$l0PresentAvant '
                'après=$l0PresentApres'
            : '📅 Historique : aucun chargement '
                '(${journeeACharger == null ? "toutes les journées passées sont couvertes" : "source non disponible"}) '
                '· L0=$l0PresentAvant');

    // ★ A6 n° 2-b-3 : ligne de diagnostic de la règle « L0 source unique ».
    //   Insérée AVANT la ligne de mesure de 2-b-1 afin que celle-ci reste en
    //   TÊTE du journal (`details.first`), comme depuis 2-b-1 : aucune
    //   assertion existante n'est déplacée. Les trois nombres sont des
    //   COMPTES BRUTS.
    details.insert(
        0,
        '📚 Source des résultats : $enregistresDepuisL0 enregistré(s) depuis '
        'L0 · $exAequoDifferes ex æquo différé(s) · '
        '$introuvables différé(s) sans L0');

    // ★ A6 n° 2-b-1 : ligne de diagnostic L0 ajoutée au journal, en TÊTE pour
    //   rester visible; elle ne remplace ni n'altère aucune ligne existante.
    //   Aucun taux n'est affiché : seuls des COMPTES BRUTS sont présentés.
    details.insert(
        0,
        '📊 Mesure L0 : $l0Present avec arrivée officielle · '
        '$l0Absent sans arrivée officielle · '
        '$incoherencesDate incohérence(s) de date');

    String message;
    if (recuperes == aRelancer.length) {
      message = '✅ $recuperes résultat(s) récupéré(s) sur ${aRelancer.length}';
    } else if (recuperes > 0) {
      message = '✅ $recuperes récupéré(s) · ⏳ $introuvables en attente de la '
          'source officielle · ❌ $erreurs erreur(s)';
    } else if (introuvables > 0) {
      message = '⏳ Aucun résultat enregistré : $introuvables course(s) sans '
          'arrivée officielle L0 — réessai possible';
    } else {
      message = '❌ Aucun résultat récupéré ($erreurs erreur(s) réseau)';
    }

    // ★ A6 n° 2-b-1 : le message de synthèse porte un supplément L0. Le
    //   message existant est CONSERVÉ à l'identique en préfixe : aucun test
    //   ni écran ne le compare à une chaîne exacte (mesuré : seul un
    //   `debugPrint` de `rapport['message']` existe, v26:851).
    message = '$message · 📚 L0 : $l0Present présente(s), '
        '$l0Absent absente(s), $incoherencesDate incohérence(s) date';

    // ★ A6 n° 2-b-2 : supplément « historique » du message. Ajout en QUEUE du
    //   message déjà enrichi : le préfixe historique reste intact.
    if (chargementTente) {
      message = '$message · 📅 historique $journeeChargee : '
          '$l0PresentAvant → $l0PresentApres';
    }

    // ★ A6 n° 2-b-1 : dernière ligne de progression — diagnostic de MESURE.
    //   Émise APRÈS la boucle : elle ne remplace aucune progression
    //   intermédiaire, qui restent toutes émises comme avant.
    onProgress?.call('📚 Mesure L0 : $l0Present présente(s) · '
        '$l0Absent absente(s) · $incoherencesDate incohérence(s) de date');

    return {
      'recuperes':    recuperes,
      'introuvables': introuvables,
      'erreurs':      erreurs,
      'total':        aRelancer.length,
      'details':      details,
      'message':      message,
      // ★ A6 n° 2-b-1 : compteurs d'OBSERVATION. Ajout de clés uniquement —
      //   les six clés historiques restent présentes et de même type. Le seul
      //   consommateur (`ia_performance_screen.dart:1802-1807`) lit les clés
      //   une à une et ignore celles qu'il ne connaît pas.
      'l0Present':        l0Present,
      'l0Absent':         l0Absent,
      'incoherencesDate': incoherencesDate,
      // ★ A6 n° 2-b-2 : diagnostic du chargement historique.
      //   `journeeChargee` vaut `null` (donc clé JSON-safe) si aucun
      //   chargement n'a été tenté ; `l0Avant`/`l0Apres` permettent de
      //   constater l'effet réel du chargement.
      'historiqueTente':  chargementTente,
      'journeeChargee':   journeeChargee,
      'coursesChargees':  coursesChargees,
      'journeesRestantes': journeesSansL0.length,
      'l0PresentAvant':   l0PresentAvant,
      'l0PresentApres':   l0PresentApres,
      // ★ A6 n° 2-b-3 : preuves de la règle « L0 source unique ».
      //   `enregistresDepuisL0` égale toujours `recuperes` par construction :
      //   il n'existe plus aucun autre chemin d'enregistrement dans P3.
      //   `exAequoDifferes` compte les arrivées officielles refusées pour
      //   cause d'ex æquo, sans qu'aucune n'ait été enregistrée ni apprise.
      'enregistresDepuisL0': enregistresDepuisL0,
      'exAequoDifferes':     exAequoDifferes,
    };
  }

  /// Contrairement à _purgerVieuxPronostics() qui ne supprime qu'après 60 jours,
  /// cette méthode supprime TOUS les pronostics sans résultat quelle que soit
  /// leur ancienneté — utile pour nettoyer les courses étrangères accumulées.
  ///
  /// Retourne le nombre de pronostics supprimés.
  Future<int> purgerCoursesSansResultat() async {
    await _load();
    final avant = _pronostics.length;

    _pronostics.removeWhere((p) => !p.resultatsReels);

    final supprime = avant - _pronostics.length;
    if (supprime > 0) {
      await _save();
      debugPrint('[IaMemory] 🧹 Purge manuelle : $supprime pronostics sans résultat supprimés');
    }
    return supprime;
  }

  /// Retourne le nombre de pronostics sans résultat réel (pour affichage).
  int get nbPronosticsSansResultat =>
      _pronostics.where((p) => !p.resultatsReels).length;

  // ── Cache en mémoire des arrivées déjà récupérées (courseKey → List<int>) ──
  // Évite de rappeler l'API PMU à chaque rebuild (30s timer dans les écrans).
  final Map<String, List<int>> _arriveeCache = {};
  // Clés dont la récupération est EN COURS (évite les appels parallèles)
  final Set<String> _arriveeEnCours = {};

  /// Retourne l'arrivée connue pour une course (null = pas encore disponible).
  /// Cherche d'abord dans le cache RAM, puis dans les pronostics IA.
  List<int>? arriveeConnue(String courseKey) {
    if (_arriveeCache.containsKey(courseKey)) return _arriveeCache[courseKey];
    final p = _pronostics
        .where((p) => p.courseKey == courseKey && p.resultatsReels)
        .firstOrNull;
    if (p?.arriveeReelle != null && p!.arriveeReelle!.isNotEmpty) {
      _arriveeCache[courseKey] = p.arriveeReelle!;
      return p.arriveeReelle;
    }
    return null;
  }

  /// Récupère l'arrivée PMU directement pour n'importe quelle course terminée,
  /// même si aucun pronostic/pari n'a été enregistré pour elle.
  ///
  /// [courseKey]  : clé au format \"R{numR}C{numC}_{JJMMAAAA}\"
  /// [heureDepart]: heure réelle de la course (pour construire la date PMU)
  ///
  /// Retourne la liste des numéros dans l'ordre d'arrivée (vide si pas dispo).
  /// Le résultat est mis en cache RAM pour éviter les appels répétés.
  ///
  /// ★ FINALISATION A6 : une liste VIDE n'a plus qu'une seule signification
  /// fiable — « aucune arrivée exploitable pour l'instant ». Elle couvre trois
  /// cas distincts, tous récupérables : réponse HTTP non-200, appel déjà en
  /// cours, et surtout REFUS motivé par `analyserRapportsPmu` (aucun rapport
  /// ordonné, arrivée partielle, ou incohérence avec le Simple Gagnant).
  /// Un refus n'est JAMAIS mis en cache : le cycle suivant doit pouvoir réessayer.
  Future<List<int>> fetchArriveeDirecte({
    required String courseKey,
    required DateTime heureDepart,
  }) async {
    // Déjà en cache → retour immédiat
    if (_arriveeCache.containsKey(courseKey)) return _arriveeCache[courseKey]!;
    // Appel déjà en cours → ne pas doubler
    if (_arriveeEnCours.contains(courseKey)) return [];

    // Extraire numR et numC depuis courseKey (format R3C5_23042026)
    final match = RegExp(r'^R(\d+)C(\d+)_').firstMatch(courseKey);
    if (match == null) return [];
    final numR = match.group(1)!;
    final numC = match.group(2)!;

    // ★ BLOC 3 / LOT 2 — MANDAT CORRECTIF (§3, 4ᵉ passe) : LA DATE DE
    //   L'ACQUISITION EST L'IDENTITÉ, PAS LE JOUR CIVIL DU DÉPART.
    //   `heureDepart` porte l'INSTANT RÉEL : pour une course du programme du
    //   27/12 partant le 28/12 à 00h15, la requête partait sur `28122026` —
    //   une journée où cette course N'EXISTE PAS (mêmes numéros, autre course,
    //   ou rien). Le jour est donc lu dans la CLÉ, qui est l'identité officielle
    //   (`R3C5_27122026`) et calendairement validée par `jjmmaaaaDepuisDateStr`.
    //   Sans date exploitable dans la clé, aucune requête n'est émise : aucune
    //   date n'est inventée.
    final String? dateStr = jjmmaaaaDepuisDateStr(courseKey.split('_').length > 1
        ? courseKey.split('_')[1]
        : null);
    if (dateStr == null) {
      if (kDebugMode) {
        debugPrint('[IaMemory] arrivée $courseKey : identité non datée — '
            'aucune acquisition (aucune date n\'est inventée)');
      }
      return [];
    }
    // `heureDepart` demeure un paramètre de la SIGNATURE (APPELANTS et témoins
    // existants) : il n'entre plus dans la construction de l'URL. Aucun usage
    // légitime n'est supprimé — l'instant de départ reste disponible pour les
    // échéances temporelles, ailleurs.


    _arriveeEnCours.add(courseKey);
    try {
      // ── ★ ACQUISITION CANONIQUE (point de passage unique) ────────────────
      final reponsePmu = await AcquisitionPmu.get(
        'programme/$dateStr/R$numR/C$numC/rapports-definitifs',
        delai: const Duration(seconds: 15),
      );

      if (!reponsePmu.estSucces) {
        // Cause NOMMÉE : absence de publication, panne réseau, réponse
        // illisible et erreur serveur ne sont plus confondues. On réessaiera
        // au prochain cycle, comme avant, mais pour la bonne raison.
        if (kDebugMode) {
          debugPrint('[IaMemory] arrivée $courseKey : '
              '${reponsePmu.nature.name}');
        }
        _arriveeEnCours.remove(courseKey);
        return [];
      }
      // ═══════════════════════════════════════════════════════════════════
      //  ★ A6 — L0 PRIORITAIRE (P2). Décision unique, groupes préservés.
      //
      //  AVANT : ce chemin ne consultait QUE les rapports PMU, alors que L0
      //  (`ArriveeOfficielleService`) détient l'arrivée officielle complète,
      //  ex æquo compris. Une égalité officielle connue pouvait donc être
      //  écrasée par un ordre PMU aplati : c'est exactement ce que le mandat
      //  interdit (« ne jamais écraser une égalité officielle connue »).
      //
      //  APRÈS : `deciderArriveeOfficielle` consulte L0 d'abord (lecture
      //  pure, copie profonde) et ne retombe sur le repli PMU ordonné que si
      //  L0 est ABSENT. Trois issues :
      //    • L0 avec ex æquo → groupes RENDUS pour l'affichage, mais
      //      `peutEnregistrer` FAUX : aucun `enregistrerResultat`, donc
      //      aucun apprentissage et aucun ELO fondés sur un ordre inventé ;
      //    • L0 plate ou repli PMU → enregistrement autorisé ;
      //    • rien d'exploitable → aucun cache négatif, réessai possible.
      //
      //  Le cache RAM reçoit l'APLATISSEMENT SANS PERTE (`arriveePlate`) :
      //  il n'est alimenté que si `peutEnregistrer`, donc jamais depuis un
      //  ex æquo. La structure de `IaPronostic` n'est pas modifiée.
      // ═══════════════════════════════════════════════════════════════════
      //  CONTRÔLE D'APPARTENANCE : la liste fiable disponible ici est celle du
      //  pronostic analysé. `scoresIA` porte un score par partant
      //  (`ia_memory_service.dart:2811-2814`) et sert déjà de dénombrement de
      //  partants l.3692. `_load()` est idempotent (`if (_loaded) return;`)
      //  et déjà appelé plus bas : le devancer ne fait que rendre la liste
      //  disponible AVANT la décision, sans lecture supplémentaire du disque.
      //  Pronostic absent → liste `null` → contrôle IMPOSSIBLE, donc aucune
      //  arrivée refusée pour ce motif.
      await _load();
      final int idxPartants =
          _pronostics.indexWhere((p) => p.courseKey == courseKey);
      Set<int>? partants;
      if (idxPartants >= 0) {
        final numeros = _pronostics[idxPartants]
            .scoresIA
            .keys
            .map(int.tryParse)
            .whereType<int>()
            .toSet();
        partants = numeros.isEmpty ? null : numeros;
      }

      final DecisionArriveeOfficielle decision = deciderArriveeOfficielle(
        groupesL0: ArriveeOfficielleService.instance.arrivee(courseKey),
        rapportsPmu: reponsePmu.charge as List<dynamic>,
        partants: partants,
      );

      final List<int> arrivee = decision.arriveePlate;

      if (!decision.disponible) {
        // Ni L0 ni PMU exploitable : aucun cache négatif, aucun
        // enregistrement — la course reste récupérable au cycle suivant.
        if (kDebugMode) {
          debugPrint('[IaMemory] ⏸️ Arrivée directe $courseKey REFUSÉE : '
              '${decision.motif} — réessai possible au prochain cycle');
        }
        _arriveeEnCours.remove(courseKey);
        return <int>[];
      }

      if (decision.aDesExAequo) {
        // EX ÆQUO : la course est officiellement arrivée, mais l'ordre entre
        // chevaux ex æquo n'existe pas. On ne met RIEN en cache d'arrivée
        // plate et on n'enregistre RIEN : `arriveePlate` est vide. Les
        // groupes restent disponibles pour l'affichage via L0.
        if (kDebugMode) {
          debugPrint('[IaMemory] ⚠️ Arrivée directe $courseKey : '
              '${decision.motif}');
        }
        // ★ ARB-57 — MÊME RÈGLE QUE LA VOIE L0 : on NOMME la cause, on ne
        //   résout rien. Sans cette ligne, une course dont l'arrivée est un ex
        //   æquo restait confondue avec une course dont le résultat n'est pas
        //   encore publié. Aucun verdict, aucun rang, aucun gain, aucun
        //   apprentissage : seule l'attente est expliquée.
        await consignerResultatNonExploite(
          courseKey: courseKey,
          motif: 'exAequo',
        );
        notifyListeners();
        _arriveeEnCours.remove(courseKey);
        return <int>[];
      }

      if (arrivee.isNotEmpty) {
        // Mettre en cache RAM UNIQUEMENT une arrivée retenue.
        _arriveeCache[courseKey] = arrivee;
        if (kDebugMode) {
          debugPrint('[IaMemory] ✅ Arrivée directe $courseKey : '
              '${arrivee.take(5).map((n) => "N°$n").join(" - ")} '
              '(${decision.motif})');
        }
        // Si un pronostic IA existe pour cette course → mettre à jour aussi
        await _load();
        final idx = _pronostics.indexWhere((p) => p.courseKey == courseKey);
        if (idx >= 0 && !_pronostics[idx].resultatsReels) {
          await enregistrerResultat(
            courseKey: courseKey,
            arriveeReelle: arrivee,
            // ★ ARB-57 / ARB-A6 bis — même raccordement que la voie L0 :
            //   l'effectif réglementaire authentique est disponible (L0 ou
            //   dépôt officiel) et les statuts officiels sont lus à
            //   l'enregistrement. Rien n'est inventé : information inconnue
            //   ⇒ `null` ⇒ borne inférieure.
            nbParticipantsDeclares: effectifInscritOfficiel(courseKey),
          );
        }
        notifyListeners();
      }

      _arriveeEnCours.remove(courseKey);
      return arrivee;
    } catch (e) {
      if (kDebugMode) debugPrint('[IaMemory] fetchArriveeDirecte erreur $courseKey : $e');
      _arriveeEnCours.remove(courseKey);
      return [];
    }
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  ★ B5c-P3 — RESET COMPLET DE LA MÉMOIRE IA
  //
  //  Appelé EXCLUSIVEMENT par `BackupService.reinitialiserComplet()`, à
  //  l'INTÉRIEUR du callback d'`AlertService.executerResetComplet()` (barrière
  //  externe). Une seule boucle d'effacement, celle de `_toutesLesCles`, est
  //  passée ici en callback : elle s'exécute pendant que les DEUX barrières
  //  sont actives.
  //
  //  Sémantique : remise à l'état de premier démarrage. Les poids et seuils
  //  appris REVIENNENT AUX VALEURS D'USINE — c'est le sens de « réinitialiser
  //  la mémoire IA », et c'est déjà ce que faisait l'effacement de
  //  `ia_poids_v3` / `ia_seuils_v1` sur le disque. Aucune formule, aucune
  //  constante, aucun apprentissage n'est modifié : on ne calcule RIEN, on
  //  jette un état mémoire devenu obsolète.
  //
  //  Aucun `_save()`, aucun `_load()` terminal : ils recréeraient les clés
  //  qu'on vient d'effacer. Même raisonnement que
  //  `EloService.viderMemoirePourResetComplet()`.
  // ══════════════════════════════════════════════════════════════════════════
  Future<void> executerResetComplet(
      Future<void> Function() supprimerLesCles) async {
    // 1. Barrière SYNCHRONE — aucun `await` avant ces deux lignes, sinon une
    //    écriture pourrait naître dans la fenêtre.
    _resetEnCours = true;
    _generationCache++;
    try {
      // 2. Drain des écritures DÉJÀ engagées (P1/P2). Boucle et non
      //    `Future.wait` unique : `whenComplete` s'exécute en microtâche
      //    APRÈS la complétion, donc un `wait` simple peut rendre la main
      //    alors que le registre n'est pas encore vide.
      while (_ecrituresEnCours.isNotEmpty) {
        final enVol = List<Future<ResultatEcriture>>.from(_ecrituresEnCours);
        try {
          await Future.wait(enVol);
        } catch (_) {
          // Une écriture en échec ne doit jamais faire échouer le reset :
          // l'erreur est déjà mémorisée par `_executerEcriture`.
        }
      }

      // 3. Attente du chargement ÉVENTUELLEMENT en cours.
      //    On attend la future existante : on ne l'annule pas, on ne la met
      //    pas à `null` ici, et on ne crée aucun `Completer`. L'appelant qui
      //    attendait cette future sera servi. `_loadCompleter` est remis à
      //    `null` en fin d'étape (8), APRÈS que le corps en vol a fini de le
      //    rédiger.
      final enVolLoad = _loadCompleter;
      if (enVolLoad != null) {
        try {
          await enVolLoad.future;
        } catch (_) {
          // Chargement en échec : rien à récupérer, le disque va être effacé.
        }
      }

      // 3bis. B5c-C1-b — l'état de chargement n'est PLUS déclaré « à jour ».
      //    `_loaded = true` était posé AVANT l'effacement (ancienne étape 7),
      //    donc avant de savoir si l'effacement réussissait : il affirmait une
      //    cohérence RAM/disque que rien n'avait encore établie.
      //
      //    Le `false` est posé ICI et pas plus tôt, par construction :
      //    - après (2) le registre d'écritures est vide, donc plus aucune
      //      écriture `IaMemoryService` ne peut réécrire une clé effacée ;
      //    - après (3) le chargement en vol a fini de rédiger : `_load()` a
      //      déjà fait `complete()`/`completeError()` puis `_loadCompleter =
      //      null`, donc AUCUN Future orphelin ne reste derrière nous et
      //      aucun appelant suspendu n'est abandonné.
      //    Le poser avant (2) ou (3) aurait laissé un `_load()` démarrer
      //    pendant qu'une écriture ou un chargement était encore en vol.
      //
      //    Conséquence voulue : sur le chemin d'échec (8), l'état reste
      //    `_loaded == false`. Un `_load()` ultérieur relira donc le disque
      //    et rendra VISIBLES les données résiduelles réellement présentes —
      //    c'est la traduction en code de « un reset partiellement effectué
      //    n'est pas une transaction annulée ».
      _loaded = false;

      // 4. Vidage RAM — 13 champs identifiés à l'audit, plus les 2 caches
      //    d'arrivées. Les `final` sont des collections : on les vide sur
      //    place, jamais on ne les réassigne.
      _pronostics.clear();
      _journal.clear();
      _rapports.clear();
      _bilansSemaine.clear();
      _bilansMois.clear();
      _statsTypes.clear();
      // ★ MANDAT 23/12 — DÉFAUT MESURÉ (témoin G1) : le reset complet vidait
      //   l'AGRÉGAT `_statsTypes` mais PAS la ventilation par producteur
      //   `_statsTypesParSource`. La ventilation survivait donc au reset en
      //   RAM, et le PREMIER `_save()` de la nouvelle génération la réécrivait
      //   sur le disque — faisant RÉAPPARAÎTRE les statistiques effacées.
      //   C'est une résurrection de données : le reset n'en était pas un.
      //   Vider la ventilation ici ne touche AUCUNE formule : c'est le même
      //   effacement que celui de l'agrégat, sur le détail dont il est la
      //   somme. Aucune valeur n'est recalculée ni inventée.
      _statsTypesParSource.clear();
      // ★ MANDAT 23/12 — UNE SAUVEGARDE COMMENCÉE AVANT LE RESET NE DOIT PAS
      //   RESSUSCITER LES DONNÉES SUPPRIMÉES.
      //
      //   L'incrément invalide toute écriture de paire déjà capturée : sa
      //   génération ne sera plus la génération courante et elle sera
      //   abandonnée dans la section sérialisée. `_resetEnCours` (barrière) et
      //   `_generationCache` (drain) couvrent déjà la fenêtre du reset
      //   lui-même ; cet incrément couvre la fenêtre SUIVANTE, où la barrière
      //   est retombée mais où une écriture d'avant le reset n'a pas encore
      //   atteint son point d'écriture.
      _generationStatsAppliquee++;
      // Les numéros de séquence ne survivent pas au reset : la nouvelle
      // génération repart d'un ordre propre.
      _derniereSequenceAppliquee.clear();
      _paireStatsDivergente = false;
      _agregatReconciliationEchouee = false;
      // ★★ MANDAT 23/12 (suite) — §4.3 : plus aucune source autoritaire après
      //    un reset (la RAM a été vidée) ; la relecture suivante la repose.
      _statsDepuisVentilationValide = false;
      _precisionParType.clear();
      _statsLabels.clear();
      _premiumCourseKeys = <String>{};
      _premiumHistorique = <String, List<PremiumPronosticDuJour>>{};
      _pendingBilanHebdo = null;
      _arriveeCache.clear();
      _arriveeEnCours.clear();

      // 5. D1 option A — table EFFECTIVE d'usine, SANS recalcul.
      //    `IaPoidsAdaptatifs.effectif()` = `defaut()` (19 valeurs de référence
      //    brutes, Σ = 1,26) passée par la projection EXISTANTE
      //    (`clamp()` → `normaliser()` → `projeter()`), soit Σ = 1,00 et une
      //    part enrichie de 0,40. Aucune formule nouvelle, aucune valeur
      //    recopiée. Les seuils reprennent les constantes de classe
      //    (ia_memory_service.dart:5891).
      _revisionEtatV6++;
      _poids = poidsInitiauxV6();
      _thetaV6 = null;
      _ecartTypeV6 = null;
      _derniereReestimationV6 = null;
      _derniereEstimationV6 = null;
      _seuils = SeuilsConfianceAdaptatifs();

      // ★ R21 §3 (D18) — LE TÉMOIN EN ATTENTE EST ABANDONNÉ PAR LE RESET.
      //
      //   DÉFAUT : `_blobPoidsFautif` est un champ d'instance. Il survivait au
      //   reset complet. Le PREMIER `_save()` qui suivait — donc après une
      //   reprise d'apprentissage sur des données neuves — écrivait alors dans
      //   `ia_poids_fautif_v1` un blob corrompu ANTÉRIEUR au reset, en écrasant
      //   l'éventuel témoin déjà présent. Le diagnostic aurait donc désigné une
      //   corruption qui ne concernait plus rien de ce qui était sur le disque.
      //
      //   Ce champ n'est PAS une donnée d'apprentissage : il ne sert qu'à une
      //   copie de diagnostic, il n'est jamais relu par l'IA et n'entre dans
      //   aucun calcul. Le vider ne modifie donc AUCUN poids, AUCUN seuil,
      //   AUCUNE formule : c'est de l'hygiène de champ, pas une décision métier.
      _blobPoidsFautif = null;
      _blobSeuilsFautif = null;
      _seuilsDeserialisesAvecAnomalies = <String>[];
      // ★ R21 §3 (D18) — une réinitialisation EXPLICITEMENT AUTORISÉE est le
      //   seul moyen de repartir sur une base déclarée saine. L'état de secours
      //   est donc remis à zéro ici.
      //
      //   ⚠️ R21 tour 4 — COMMENTAIRE FAUTIF CORRIGÉ. Il affirmait ici que la
      //      clé persistée serait « réécrite par le `_save()` qui suit ». C'EST
      //      FAUX, et la vérification est dans le code : l'étape 8 ci-dessous
      //      efface le disque APRÈS ce vidage RAM, et le reset ne déclenche
      //      lui-même AUCUN `_save()`. La clé `ia_apprentissage_sante_v1`
      //      reste donc ABSENTE du disque après un reset complet — ce qui est
      //      exactement l'invariant exigé (et protégé par R03-B).
      //
      //      La clé a en outre été AJOUTÉE au périmètre d'effacement
      //      (`BackupService._keysIA`) : sans cela elle n'était jamais
      //      supprimée du tout, et le reset paraissait la « recréer ».
      //
      //      Elle sera recréée par la première sauvegarde LÉGITIME de la
      //      NOUVELLE génération — pas par une opération de l'ancienne.
      _apprentissageSurDonneesDeSecours = false;
      _motifsDonneesDeSecours = <String>[];

      // 6. R-32 — resynchronisation du registre statique. Sans elle, la
      //    confiance affichée resterait pondérée par l'ancienne calibration
      //    alors que `_poids.calibrationScore` vaut de nouveau 50.0.
      //    `update()` est une simple affectation avec `clamp` : aucun calcul.
      IaCalibrationRegistry.update(_poids.calibrationScore);

      // 7. (fusionné avec l'étape 8 — voir 3bis et 8.)

      // 8. Effacement disque — TOUJOURS sous les deux barrières.
      //
      //    B5c-C1-b — la réussite est CONDITIONNELLE. `supprimerLesCles()`
      //    peut échouer de deux façons :
      //      • exception (canal rompu) ;
      //      • un `remove()` a rendu `false` → `BackupService` (C1-a) lève
      //        alors une `StateError` listant les clés survivantes.
      //    `_loaded` ne repasse à `true` QUE si l'appel est allé au bout :
      //    c'est la seule écriture du fait « RAM et disque sont cohérents ».
      //
      //    B5c-C1-c — sur le chemin d'échec UNIQUEMENT, `prefs.reload()`
      //    resynchronise le cache avec le disque. Nécessité démontrée : le
      //    contrat de `remove()` (shared_preferences_legacy.dart:173-177) est
      //    `_preferenceCache.remove(key)` PUIS `_store.remove(prefixedKey)` ;
      //    une suppression refusée par le store laisse donc la clé sur le
      //    disque alors que le cache, lui, est déjà vide. Sans `reload()`, le
      //    cache MENT et `_load()` (qui ne fait que `getInstance()`, donc
      //    réutilise CE cache) ne verrait pas les données résiduelles.
      //
      //    Garanties du `reload()` :
      //      • il ne restaure PAS les clés supprimées avec succès — il ne
      //        rétablit que la cohérence avec le stockage réellement restant ;
      //      • il n'est JAMAIS exécuté sur le chemin nominal (aucun `reload()`
      //        supplémentaire : le cache y est déjà juste) ;
      //      • l'exception propagée est l'INITIALE, avec sa pile d'origine :
      //        un échec de `reload()` est seulement journalisé, il ne peut pas
      //        masquer l'erreur du reset ni le transformer en succès.
      try {
        await supprimerLesCles();
      } catch (e, st) {
        try {
          // Même instance que celle utilisée par `_load()` : `getInstance()`
          // rend le cache déjà construit, c'est précisément lui qu'il faut
          // resynchroniser.
          final prefs = await SharedPreferences.getInstance();
          await prefs.reload();
        } catch (eRechargement) {
          // État résiduel assumé : le cache reste tel qu'il était après les
          // suppressions — vide pour les clés que le store a refusées, alors
          // que ces clés existent encore sur le disque. Aucun autre levier ici.
          // `_loaded` reste `false`, donc le prochain `_load()` (nouveau
          // `getInstance()` au redémarrage) repartira du disque réel.
          if (kDebugMode) {
            debugPrint('[IaMemory] ⚠️ Reset en échec PUIS `reload()` en échec : '
                'cache SharedPreferences laissé incohérent ($eRechargement). '
                'Erreur du reset conservée : $e');
          }
        }
        Error.throwWithStackTrace(e, st);
      }

      // 9. Succès COMPLET de l'effacement : seul point où le service peut
      //    affirmer que sa RAM vide est cohérente avec un disque vide.
      _loaded = true;
      _loadCompleter = null; // plus aucun chargement en vol à ce stade
    } finally {
      // 10. Libération inconditionnelle. Sans ce `finally`, une exception
      //     laisserait le service muet jusqu'au redémarrage.
      _resetEnCours = false;
    }
    if (kDebugMode) {
      debugPrint('[IaMemory] 🧹 Reset complet effectué '
          '(génération $_generationCache, '
          '${_pronostics.length} pronostics, '
          'disque non réécrit)');
    }
    notifyListeners();
  }

  /// Force le rechargement complet depuis SharedPreferences.
  /// Utilisé après une restauration backup pour mettre à jour
  /// la RAM avec les données restaurées (poids IA, pronostics, journal…).
  Future<void> recharger() async {
    _revisionEtatV6++;
    // ★ LOT 22/12/2026 — ORDRE RÉTABLI, DÉFAUT MESURÉ.
    //
    //   `[MESURÉ]` Le patch V6 avait placé `await _finPublicationV6;` AVANT le
    //   vidage synchrone de la RAM. Conséquence mesurée sur la suite :
    //     · `a7_coherence_elo_test.dart` T-A7-8a — la garde « `recharger()` a
    //       vidé la RAM » mesurait encore un pronostic en mémoire, car la
    //       fonction rendait la main sur un `await` AVANT `_pronostics.clear()` ;
    //     · `v6_d2_concurrence_test.dart` V6/D2-H1 — `recreerPronosticsManquants()`
    //       s'attachait au chargement pendant cette fenêtre et ses créations
    //       étaient écrasées : `Actual: Set:[]` (les 2 pronostics annoncés à
    //       l'UI n'étaient pas en mémoire).
    //   L'attente reste NÉCESSAIRE (elle protège la publication V6 en vol
    //   d'une écriture concurrente), mais elle est déplacée APRÈS le vidage :
    //   le vidage est purement synchrone et n'écrit rien, il peut donc précéder
    //   l'attente sans affaiblir la protection. Aucune garde n'est retirée :
    //   `_revisionEtatV6++` reste la première instruction, et `_load()` n'est
    //   toujours atteint qu'une fois la publication précédente terminée.
    _loaded = false;
    _loadCompleter = null; // ★ v9.90 : forcer un nouveau cycle de chargement
    _pronostics.clear();
    _journal.clear();
    _rapports.clear();
    _bilansSemaine.clear(); // ★ v9.91
    _bilansMois.clear();    // ★ v9.91
    _statsTypes.clear();
    // ★★ MANDAT 23/12 (suite) — §4.3 : avant relecture, la source autoritaire
    //    n'est plus établie. `_load()` la reposera selon ce que le disque porte.
    _statsDepuisVentilationValide = false;
    _statsLabels.clear();    // ✅ Fix audit : doublon supprimé (était appelé 2× inutilement)
    _precisionParType.clear();
    _seuils = SeuilsConfianceAdaptatifs();
    // Table EFFECTIVE d'usine (Σ = 1,00) — cf. `IaPoidsAdaptatifs.effectif()`.
    // Si `_load()` trouve un blob `ia_poids_v3`, il ÉCRASE le champ via
    // `fromJson`, qui ne projette pas : les poids historiques sont restitués
    // tels quels. Ce repli ne sert donc QUE lorsqu'aucune table n'existe.
    _poids = poidsInitiauxV6();
    // ★ §4 — `_load()` relit θ V6 persisté juste après ; on remet d'abord à
    //   zéro pour qu'une restauration sans θ ne laisse pas traîner celui de la
    //   session précédente. Un θ absent est une information exacte.
    _thetaV6 = null;
    _ecartTypeV6 = null;
    _derniereEstimationV6 = null;
    // L'attente de la publication V6 en vol est faite ICI, une fois la RAM
    // vidée et avant le chargement : `_load()` ne démarre donc toujours pas
    // pendant qu'une publication V6 est en cours.
    await _finPublicationV6;
    await _load();
    notifyListeners();
  }

  /// ★★ MANDAT 23/12 (suite) — §4.1/G6-E : LE CACHE DU GREFFON `SharedPreferences`
  ///    MENT APRÈS UNE ÉCRITURE REFUSÉE. IL EST DONC RESYNCHRONISÉ AVANT TOUTE
  ///    DÉCISION DE COHÉRENCE PRISE SUR UNE RELECTURE.
  ///
  ///    DÉFAUT MESURÉ (témoin G6-E, instrumentation temporaire) :
  ///    `prefs.setString` / `setStringList` écrivent D'ABORD dans
  ///    `_preferenceCache` puis retournent le booléen du magasin
  ///    (`shared_preferences_legacy.dart`, `_setValue`). Un échec disque
  ///    (retour `false`) laisse donc le cache sur la valeur REFUSÉE. Dans la
  ///    paire ventilation/agrégat, le refus de l'agrégat suivi d'une
  ///    compensation réussie produisait :
  ///      · stockage réel : ventilation = valeur d'AVANT (cohérente), agrégat = ancien ;
  ///      · cache du greffon : ventilation = valeur refusée, agrégat = valeur refusée.
  ///    C'était le CACHE — et non le disque — qui faisait foi à la relecture
  ///    (`G6-E` : ventilation disque 55.0, agrégat disque 4.0, mais cache
  ///    ventilation 4.0 et agrégat 55.0 ⇒ l'agrégat périmé 4.0 « gagnait » et
  ///    une ramification de réparation réécrivait 4.0 en croyant réparer).
  ///
  ///    `reload()` relit `getAll()` du magasin et remplace intégralement le
  ///    cache. Aucune formule, aucune valeur, aucun seuil n'est touché : c'est
  ///    la même lecture du stockage, sans l'écart introduit par le cache.
  Future<void> _resynchroniserCachePrefs(SharedPreferences prefs) async {
    try {
      await prefs.reload();
      // Cache = stockage : plus rien à resynchroniser jusqu'au prochain refus.
      _refusEcritureObserve = false;
    } catch (e) {
      // Un magasin sans `getAll` exploitable ne doit pas empêcher le
      // chargement : l'échec est tracé, le comportement reste celui d'avant.
      if (kDebugMode) {
        debugPrint('[IaMemory] ⚠️ resynchronisation du cache prefs impossible : $e');
      }
    }
  }

  /// ★★ MANDAT 23/12 (suite) — §4.3/§4.1 : UN REFUS D'ÉCRITURE A-T-IL ÉTÉ
  ///    OBSERVÉ DANS CETTE SESSION ?
  ///
  ///    Le cache du greffon ne peut être désynchronisé que par un refus
  ///    (`_setValue` écrit le cache AVANT le magasin et ignore le booléen).
  ///    Sans aucun refus, le cache est, par construction, identique au stockage :
  ///    resynchroniser serait une lecture `getAll()` INUTILE à chaque
  ///    chargement (surcharge mesurée : un `getAll` de plus, qui faisait
  ///    échouer les témoins V26-3 et V26-9 qui comptent les accès disque).
  ///
  ///    On ne resynchronise donc QUE si un refus a été observé. Dans le cas
  ///    normal, le chargement reste strictement un seul `getAll(`, comme avant.
  bool _refusEcritureObserve = false;

  // ══════════════════════════════════════════════════════════════════════════
  //  ★ BLOC 3 / LOT 6 — A38 (D1) : ISSUE DE LA LECTURE DE L'HISTORIQUE
  //
  //  DÉFAUT MESURÉ (contrôle indépendant) : `_load()` lit `ia_pronostics_v2`
  //  (ou sa variante compressée) avec un `try/catch` qui laisse `_pronostics`
  //  VIDE. `migrerSuiteIAClassiqueSiBesoin()` concluait alors « aucun
  //  pronostic résolu », posait son drapeau (`vide`) et le rattrapage était
  //  perdu pour toujours. Un historique ILLISIBLE n'est PAS un historique vide.
  //
  //  L'issue est SPÉCIFIQUE à l'historique des pronostics — celui que la
  //  migration consomme réellement. Elle ne réinterprète AUCUN autre champ ;
  //  un fallback légitime (clé non compressée) reste utilisable tel quel.
  // ══════════════════════════════════════════════════════════════════════════
  IssueLectureHistoriqueIA _issueLectureHistorique = IssueLectureHistoriqueIA.vide;
  IssueLectureHistoriqueIA get issueLectureHistorique =>
      _issueLectureHistorique;

  Object? _erreurLectureHistorique;
  Object? get erreurLectureHistorique => _erreurLectureHistorique;

  /// Vrai seulement si l'historique des pronostics a été lu ENTIÈREMENT.
  bool get lectureHistoriqueUtilisable =>
      _issueLectureHistorique == IssueLectureHistoriqueIA.vide ||
      _issueLectureHistorique == IssueLectureHistoriqueIA.valide;

  /// ★ A38 (D2) — clés de drapeau REFUSÉES dont la persistance n'a pas pu être
  /// confirmée. Tant qu'une clé est ici, une nouvelle tentative ne peut pas
  /// conclure `dejaTerminee` sur la seule lecture du cache.
  final Set<String> _drapeauxNonConfirmes = <String>{};

  /// ★ A38 (D2) — lecture DURABLE d'un drapeau de migration.
  ///
  /// `SharedPreferences.setBool()` écrit son CACHE avant le magasin
  /// (`_setValue`) : sur retour `false`, le cache porte `true` et le disque
  /// n'a RIEN reçu. Un `getBool()` nu rendrait donc `dejaTerminee` à la
  /// tentative suivante, dans le même isolat — défaut de PRODUCTION.
  ///
  /// Ici, si un refus a été observé sur cette clé, le cache est d'abord
  /// réaligné sur le magasin par `reload()` (la resynchronisation qui existe
  /// déjà : `_resynchroniserCachePrefs`, TG79). Aucun `resetStatic()`,
  /// aucune clé recréée à `false`, aucun marqueur persisté effacé.
  Future<bool?> _drapeauDejaPose(
      SharedPreferences prefs, String cle, String operation) async {
    if (_drapeauxNonConfirmes.contains(cle)) {
      try {
        await prefs.reload();
        _drapeauxNonConfirmes.remove(cle);
      } catch (e) {
        if (kDebugMode) {
          debugPrint('[IaMemory] ⚠️ resynchronisation du cache impossible '
              'après refus de « $cle » ($operation) : $e');
        }
        return null; // persistance NON vérifiable : jamais de succès
      }
    }
    return prefs.getBool(cle) ?? false;
  }

  /// Lecture unique de l'historique : utilisée au chargement comme à la
  /// reprise après réparation. Aucune écriture ni modification des poids.
  void _lireHistoriquePronostics(SharedPreferences prefs) {
    _issueLectureHistorique = IssueLectureHistoriqueIA.vide;
    _erreurLectureHistorique = null;
    try {
      // ★ Lot 4 : Tenter de charger la version compressée en premier
      // ★ A38 (D1) : l'issue de CETTE lecture est désormais établie, sans
      //   réinterpréter aucun autre champ. Un fallback légitime et entièrement
      //   disponible reste utilisable ; une source illisible/incomplète n'est
      //   PAS une vraie liste vide.
      int pronosticsIllisibles = 0;
      final b64Gz = prefs.getString(_compressionKey);
      if (b64Gz != null && b64Gz.isNotEmpty) {
        try {
          final gzipped   = base64Decode(b64Gz);
          final bytes     = GZipCodec().decode(gzipped);
          final jsonStr   = utf8.decode(bytes);
          final List<dynamic> rawList = json.decode(jsonStr) as List<dynamic>;
          _pronostics.clear();
          for (final item in rawList) {
            try {
              _pronostics.add(IaPronostic.fromJson(item as Map<String, dynamic>));
            } catch (_) {
              pronosticsIllisibles++;
            }
          }
          debugPrint('[IaMemory] ✅ ${_pronostics.length} pronostics chargés (compressés)');
        } catch (e) {
          debugPrint('[IaMemory] ⚠️ Décompression échouée, fallback : $e');
          // Fallback vers ancienne clé non compressée
          final raw = prefs.getStringList(_pronosticsKey) ?? [];
          _pronostics.clear();
          for (final s in raw) {
            try {
              _pronostics.add(IaPronostic.fromJson(json.decode(s) as Map<String, dynamic>));
            } catch (_) {
              pronosticsIllisibles++;
            }
          }
          // Le fallback n'est utilisable que s'il porte réellement des données
          // ET qu'aucune entrée n'y est illisible.
          if (_pronostics.isEmpty) {
            _issueLectureHistorique = IssueLectureHistoriqueIA.echec;
            _erreurLectureHistorique = e;
          }
        }
      } else {
        // Ancienne clé non compressée (migration depuis version antérieure)
        final raw = prefs.getStringList(_pronosticsKey) ?? [];
        _pronostics.clear();
        for (final s in raw) {
          try {
            _pronostics.add(IaPronostic.fromJson(json.decode(s) as Map<String, dynamic>));
          } catch (_) {
            pronosticsIllisibles++;
          }
        }
      }

      // Issue finale de la lecture de l'historique (inchangée si le fallback a
      // déjà conclu à un échec).
      if (_issueLectureHistorique != IssueLectureHistoriqueIA.echec) {
        if (pronosticsIllisibles > 0) {
          _issueLectureHistorique = IssueLectureHistoriqueIA.partielle;
          _erreurLectureHistorique = StateError(
              '$pronosticsIllisibles entrée(s) illisible(s) de l\'historique '
              'des pronostics');
        } else {
          _issueLectureHistorique = _pronostics.isEmpty
              ? IssueLectureHistoriqueIA.vide
              : IssueLectureHistoriqueIA.valide;
          _erreurLectureHistorique = null;
        }
      }
    } catch (e) {
      // Un type de préférence erroné ou une lecture impossible n'est pas
      // une absence. Conserver la clé brute et refuser le marqueur.
      _issueLectureHistorique = IssueLectureHistoriqueIA.echec;
      _erreurLectureHistorique = e;
    }
  }

  Future<void> _load() async {
    // ★ B5c-P3 : pendant un reset complet, AUCUN chargement ne démarre.
    //   Le disque est en cours d'effacement : lire maintenant repeuplerait la
    //   RAM avec des données que le reset vient de jeter, ou pire, ferait
    //   écrire `ia_precision_migrated_v3` et `_save()` (l.1596 et l.4280)
    //   pendant la phase d'effacement.
    //
    //   Sortie PURE : aucun champ muté, aucun `Completer` créé, aucune
    //   suspension. `_loaded` et `_loadCompleter` sont pilotés exclusivement
    //   par `executerResetComplet()`, qui les fixe APRÈS le drainage et le
    //   vidage RAM — jamais ici.
    if (_resetEnCours) return;
    if (_loaded) return;
    if (_loadCompleter != null) return _loadCompleter!.future;
    // A38 — seule une lecture effective remplace son verdict. Un retour
    // anticipé (déjà chargé, reset ou chargement en cours) ne le modifie pas.
    _issueLectureHistorique = IssueLectureHistoriqueIA.echec;
    _erreurLectureHistorique = StateError('historique non encore lu');
    _loadCompleter = Completer<void>();
    try {
      final prefs = await SharedPreferences.getInstance();

      // ★ RECTIFICATION DU 14/12/2026 — plus aucune écriture d'activation
      //   méthodologique. Les clés `ia_activation_methodo_v1` et
      //   `ia_version_methodo_v1` ne sont plus ni lues ni écrites : elles
      //   n'existaient que pour borner une requalification d'historique, sans
      //   objet sur une installation neuve. Le premier `_load()` d'une
      //   installation neuve n'écrit donc plus AUCUNE clé de méthode.

      // ★★ D-3 (27/11/2026) — LA TRACE DES ANOMALIES DE RESTAURATION EST
      //   REMISE À ZÉRO À CHAQUE CHARGEMENT.
      //   MESURE AVANT : ce champ n'était affecté QUE dans les branches
      //   « anomalies non vides » et « catch ». Aucune branche ne le vidait.
      //   Conséquence mesurée : après un chargement corrompu (1 anomalie
      //   tracée), tout chargement PROPRE suivant — `recharger()` ou
      //   redémarrage — continuait d'exposer l'anomalie du chargement
      //   précédent via `anomaliesRestaurationPoids`. La traçabilité mentait
      //   donc dans le sens dangereux : elle signalait une récupération qui
      //   n'avait PAS eu lieu sur les données réellement lues.
      //   Mesure du défaut : harnais `poids_recuperation_load_test.dart`,
      //   D3-e passe exécuté SEUL (0 anomalie, écart max 0.000000000000) et
      //   échoue exécuté APRÈS D3-a/D3-b dans le même processus.
      //   La remise à zéro n'influence aucune décision : le champ est
      //   strictement diagnostique.
      _poidsDeserialisesAvecAnomalies = <String>[];
      // ★ R21 §3 (D18) — même remise à zéro pour la trace des seuils.
      _seuilsDeserialisesAvecAnomalies = <String>[];
      // ★ R21 §3 (D18) — les témoins en attente sont abandonnés au chargement :
      //   ce sont des textes lus lors d'un cycle précédent. Les conserver
      //   ferait écrire dans la clé de préservation un témoin qui ne correspond
      //   plus au contenu actuel du disque. Les témoins DÉJÀ persistés, eux,
      //   ne sont jamais touchés (ajout seul dans `_save()`).
      _blobPoidsFautif = null;
      _blobSeuilsFautif = null;

      // ★★ TG79 — RESYNCHRONISATION DU CACHE **AVANT TOUTE LECTURE**.
      //   Le bloc a été retiré de sa position d'origine (après les bilans) pour
      //   être placé ici, tout de suite après l'obtention de `prefs`.
      //   Un refus d'écriture laisse le cache du greffon porteur de la valeur
      //   refusée (le greffon écrit le cache AVANT le magasin) : sans cette
      //   resynchronisation préalable, les poids, pronostics, journal,
      //   rapports et bilans lus ci-dessous proviendraient du CACHE et non du
      //   STOCKAGE. Défaut mesuré : cf. sonde PORTEE-3.
      if (_refusEcritureObserve) {
        await _resynchroniserCachePrefs(prefs);
      }

      final poidsStr = prefs.getString(_poidsKey);
      // ★ §4 — lecture de θ V6 persisté. Fait AVANT toute estimation : sans
      //   cela, un redémarrage repartirait de l'a priori d'initialisation et
      //   l'apprentissage accumulé serait perdu à chaque lancement.
      final String? blobTheta = prefs.getString(_thetaV6Key);
      _thetaV6 = null;
      _ecartTypeV6 = null;
      _poids = poidsInitiauxV6();
      _decoderThetaV6(blobTheta);
      // ★ R21 §23 (D18) — la variable locale a été remplacée par le CHAMP
      //   `_blobPoidsFautif` (déclaré au niveau du service) : une locale
      //   serait perdue à la sortie de `_load()`, donc inutilisable par
      //   `_save()` qui est le point d'écrasement à protéger.
      //
      //   DÉFAUT DÉMONTRÉ : quand le blob de poids est illisible (ou d'un type
      //   inattendu), `_poids` conserve la table PAR DÉFAUT. Rien n'était
      //   réécrit pendant `_load()` — c'était exact, et déjà tracé. MAIS le
      //   `_save()` SUIVANT écrit `_poids.toJson()` sur `ia_poids_v3` sans
      //   condition : le blob corrompu — seule trace des poids réellement
      //   appris — était alors DÉFINITIVEMENT DÉTRUIT, remplacé par des
      //   valeurs d'usine. L'application perdait silencieusement l'intégralité
      //   de son apprentissage, sans possibilité de récupération.
      //
      //   Correction : le texte fautif est CONSERVÉ tel quel dans une clé
      //   dédiée AVANT que quoi que ce soit ne puisse l'écraser. Aucune
      //   formule, aucun poids, aucun seuil n'est modifié : on n'écrit qu'une
      //   COPIE de diagnostic, jamais une valeur d'apprentissage.
      _blobPoidsFautif = null;
      if (poidsStr != null) {
        // ★★ BL1-A23 (27/11/2026) — D-3 : UN BLOB DE POIDS ILLISIBLE NE DOIT
        //   PLUS FAIRE TOMBER TOUT LE CHARGEMENT.
        //   MESURE AVANT : cet appel était nu. `json.decode` sur un texte
        //   tronqué, ou un `TypeError` dans `fromJson`, remontait jusqu'au
        //   `catch` global de `_load()` — et TOUT ce qui suit dans ce bloc
        //   (pronostics compressés, seuils, archives, stats labels, ELO…)
        //   n'était jamais lu. Une seule valeur corrompue effaçait donc
        //   silencieusement des données valides.
        //   DÉSORMAIS : l'échec est CONFINÉ aux poids. Le service garde la table
        //   construite par défaut (`IaPoidsAdaptatifs()`), donc l'application
        //   démarre ; le motif est TRACÉ, et rien n'est réécrit sur disque ici
        //   (aucun `_save()` n'est déclenché, aucune valeur n'est fabriquée).
        //   ⚠️ Le blob fautif n'est PAS supprimé : il reste récupérable pour
        //      analyse. Aucun remplacement silencieux de la table entière.
        try {
          final decoded = json.decode(poidsStr);
          if (decoded is Map<String, dynamic>) {
            _poids = IaPoidsAdaptatifs.fromJson(decoded);
            final anomalies =
                IaPoidsAdaptatifs.dernieresAnomaliesDeserialisation;
            if (anomalies.isNotEmpty) {
              _poidsDeserialisesAvecAnomalies = List<String>.from(anomalies);
              // ★ R21 §3 (D18) — CAS « DONNÉES PARTIELLES ».
              //
              //   MESURE : le blob ci-dessus est du JSON VALIDE, donc il n'entre
              //   ni dans la branche « mauvais type » ni dans le `catch`. Or
              //   `fromJson` est TOLÉRANT (BL1-A23) : un champ corrompu est
              //   écarté SEUL, les 18 autres valeurs réellement apprises sont
              //   conservées. `_poids` reste donc ici porteur de données
              //   d'apprentissage AUTHENTIQUES.
              //
              //   DÉFAUT : ce blob n'était pas mémorisé. Le `_save()` suivant
              //   réécrivait `ia_poids_v3` à partir de `_poids` — donc en
              //   PERDANT le champ corrompu, seule trace exploitable pour
              //   reconstituer la valeur d'origine. La perte était partielle
              //   mais silencieuse et irréversible.
              //
              //   Correction : même préservation que pour les deux autres
              //   branches. On copie le TEXTE ORIGINAL, sans le réécrire ni le
              //   normaliser. Aucun poids, aucun seuil, aucune formule n'est
              //   modifié : `_poids` reste exactement ce que `fromJson` a rendu.
              _blobPoidsFautif = poidsStr;
              if (kDebugMode) {
                debugPrint('[IaMemory] ⚠️ Poids restaurés avec '
                    '${anomalies.length} anomalie(s) — les valeurs valides '
                    'ont été conservées :');
                for (final a in anomalies) {
                  debugPrint('[IaMemory]    • $a');
                }
              }
            }
          } else {
            _poidsDeserialisesAvecAnomalies = <String>[
              'blob de poids: type ${decoded.runtimeType} au lieu de Map '
                  '→ table par défaut conservée'
            ];
            // ★ R21 §3 (D18) — même préservation pour la branche « mauvais type ».
            _blobPoidsFautif = poidsStr;
            if (kDebugMode) {
              debugPrint('[IaMemory] ⚠️ ${_poidsDeserialisesAvecAnomalies.last}');
            }
          }
        } catch (e) {
          _poidsDeserialisesAvecAnomalies = <String>[
            'blob de poids illisible ($e) → table par défaut conservée, '
                'blob laissé intact sur disque'
          ];
          // ★ R21 §3 (D18) — on mémorise le texte EXACT qui n'a pas pu être lu.
          _blobPoidsFautif = poidsStr;
          if (kDebugMode) {
            debugPrint('[IaMemory] ⚠️ ${_poidsDeserialisesAvecAnomalies.last}');
          }
        }
      }

      _lireHistoriquePronostics(prefs);

      final jRaw = prefs.getStringList(_journalKey) ?? [];
      _journal.clear();
      for (final s in jRaw) {
        try {
          _journal.add(JournalEntree.fromJson(
              json.decode(s) as Map<String, dynamic>));
        } catch (_) {}
      }

      // ★ Chargement des rapports journaliers
      final rRaw = prefs.getStringList(_rapportsKey) ?? [];
      _rapports.clear();
      for (final s in rRaw) {
        try {
          _rapports.add(RapportJournalier.fromJson(
              json.decode(s) as Map<String, dynamic>));
        } catch (_) {}
      }

      // ★ v9.91 : Chargement des bilans semaine et mois
      final bsRaw = prefs.getStringList(_bilansSemaineKey) ?? [];
      _bilansSemaine.clear();
      for (final s in bsRaw) {
        try {
          _bilansSemaine.add(BilanSemaine.fromJson(
              json.decode(s) as Map<String, dynamic>));
        } catch (_) {}
      }
      final bmRaw = prefs.getStringList(_bilansMoisKey) ?? [];
      _bilansMois.clear();
      for (final s in bmRaw) {
        try {
          _bilansMois.add(BilanMois.fromJson(
              json.decode(s) as Map<String, dynamic>));
        } catch (_) {}
      }

      // ★ Chargement des stats par type de pari
      final stRaw = prefs.getStringList(_statsTypesKey) ?? [];
      _statsTypes.clear();
      // ★ MANDAT 23/12 — l'agrégat TEL QU'IL EST SUR LE DISQUE est conservé à
      //   part : c'est lui qui sera comparé à la reconstruction depuis la
      //   ventilation, pour ne réparer que lorsqu'il diverge réellement.
      final Map<String, StatsTypePari> agregatDisque = <String, StatsTypePari>{};
      for (final s in stRaw) {
        try {
          final st = StatsTypePari.fromJson(json.decode(s) as Map<String, dynamic>);
          _statsTypes[st.typePari] = st;
          agregatDisque[st.typePari] = st;
        } catch (_) {}
      }

      // ★ MANDAT 23/12 (suite) — CHARGEMENT DE LA VENTILATION PAR PRODUCTEUR.
      //
      //   ── ORDRE DE PRIORITÉ, ET POURQUOI ─────────────────────────────────
      //   1. Ventilation présente et exploitable → c'est elle qui est
      //      AUTORITAIRE (c'est le détail, l'agrégat n'en est que la somme) et
      //      `_statsTypes` est reconstruit depuis elle. Si un désaccord existait
      //      sur le disque entre les deux, il est donc corrigé à la lecture :
      //      l'agrégat affiché redevient la somme exacte des contributions.
      //   2. Ventilation absente ou illisible → AUCUNE ventilation n'est
      //      fabriquée. L'ancien agrégat est repris TEL QUEL sous la source
      //      `kSourceHeritage` (voir `_reprendreHeritageDepuisAgregat`) : rien
      //      n'est inventé, rien n'est perdu.
      final String? venBrut = prefs.getString(_statsTypesSourcesKey);
      bool ventilationRelue = false;
      if (venBrut != null) {
        ventilationRelue = _decoderVentilationStats(venBrut);
      }
      if (ventilationRelue) {
        // ★★ MANDAT 23/12 (suite) — §4.3 : la ventilation relue est EXPLOITABLE ;
        //    `_statsTypes` va être reconstruit depuis elle. C'est donc elle, et
        //    elle seule, la source autoritaire de cette session.
        _statsDepuisVentilationValide = true;
        _recalculerStatsTypesDepuisLesSources();
        // ★ MANDAT 23/12 — RÉCONCILIATION DE L'AGRÉGAT AU CHARGEMENT.
        //
        //   MESURÉ : la ventilation valide est autoritaire, `_statsTypes` est
        //   reconstruit depuis elle — mais l'AGRÉGAT restait tel quel sur le
        //   disque. Après une coupure entre les deux écritures, un
        //   consommateur qui lit `ia_stats_types_v1` (`BackupService.
        //   nbStatsTypes`) exploitait donc durablement l'état PÉRIMÉ pendant
        //   que l'écran affichait l'état juste.
        //
        //   La réparation est CONDITIONNELLE (comparaison champ à champ :
        //   aucune écriture si la paire est déjà cohérente), IDEMPOTENTE
        //   (elle écrit exactement ce que la ventilation redonne), passe par
        //   la CHAÎNE DE SÉRIALISATION de la paire et par la BARRIÈRE
        //   d'écriture (`_ecrireProtege` : ni pendant un reset, ni après un
        //   reset), et ne peut pas écraser un état plus récent (garde de
        //   génération).
        await _reconcilierAgregatDepuisLaVentilation(agregatDisque);
      } else {
        // ★★ MANDAT 23/12 (suite) — §4.3 : AUCUNE ventilation exploitable.
        //    Aucune n'est fabriquée (rien n'est inventé) : l'héritage vient de
        //    l'agrégat, sous la source qui ne prétend rien (`kSourceHeritage`).
        //    Il n'y a donc pas de source autoritaire de ventilation à servir.
        _statsDepuisVentilationValide = false;
        _statsTypesParSource.clear();
        _reprendreHeritageDepuisAgregat();
      }

      // ★ Chargement de la précision IA par type de pari
      final prStr = prefs.getString(_precisionIAKey);
      if (prStr != null) {
        try {
          final prMap = json.decode(prStr) as Map<String, dynamic>;
          _precisionParType.clear();
          for (final entry in prMap.entries) {
            try {
              _precisionParType[entry.key] =
                  StatsPrecisionParType.fromJson(entry.value as Map<String, dynamic>);
            } catch (_) {}
          }
        } catch (_) {}
      }
      // ★ v9.0 : Chargement des stats par label IA
      final labelsStr = prefs.getString(_statsLabelsKey);
      if (labelsStr != null) {
        try {
          final labelsMap = json.decode(labelsStr) as Map<String, dynamic>;
          _statsLabels.clear();
          for (final entry in labelsMap.entries) {
            try {
              _statsLabels[entry.key] =
                  StatsParLabel.fromJson(entry.value as Map<String, dynamic>);
            } catch (_) {}
          }
        } catch (_) {}
      }
      // ★ Chargement des seuils de confiance adaptatifs
      //
      // ★ R21 §3 (D18) — MÊME DÉFAUT QUE POUR LES POIDS, CORRIGÉ ICI AUSSI.
      //
      //   MESURE AVANT : `catch (_) {}` — TOTALEMENT MUET. Un `ia_seuils_v1`
      //   illisible ou d'un type inattendu laissait `_seuils` sur les valeurs
      //   d'usine, sans aucune trace, et le `_save()` SUIVANT réécrivait
      //   `ia_seuils_v1` avec ces valeurs d'usine. Les seuils adaptatifs
      //   réellement appris — donc une partie de l'apprentissage — étaient
      //   détruits silencieusement, exactement comme les poids.
      //
      //   Les seuils sont des données d'apprentissage au même titre que les
      //   poids : ils sont ajustés par `ajusterSeuil` après chaque analyse.
      //   Ils relèvent donc de la même protection.
      //
      //   On ne modifie AUCUNE valeur de seuil : on conserve une copie du texte
      //   fautif avant qu'il ne soit écrasé, et on trace l'anomalie.
      final seuilsStr = prefs.getString(_seuilsKey);
      if (seuilsStr != null) {
        try {
          _seuils = SeuilsConfianceAdaptatifs.fromJson(
              json.decode(seuilsStr) as Map<String, dynamic>);
        } catch (e) {
          _seuilsDeserialisesAvecAnomalies = <String>[
            'blob de seuils illisible ($e) → seuils par défaut conservés, '
                'blob laissé intact sur disque'
          ];
          _blobSeuilsFautif = seuilsStr;
          if (kDebugMode) {
            debugPrint('[IaMemory] ⚠️ ${_seuilsDeserialisesAvecAnomalies.last}');
          }
        }
      }

      // ★ v6.0 : synchroniser IaCalibrationRegistry au chargement
      IaCalibrationRegistry.update(_poids.calibrationScore);

      // ★ v9.95 : migration one-shot — recalcul de _precisionParType depuis
      // les pronostics bruts pour corriger le double-comptage historique.
      // Exécutée UNE SEULE FOIS grâce au flag 'ia_precision_migrated_v2'.
      // ★ v10.34 : Bumper le flag à v3 pour forcer un recalcul complet
    // après la correction des seuils Couplé Gagnant et Couplé Placé
    // (anciens faux positifs corrigés — nbDansTop >= 1 → >= 2)
    final flagMigration = prefs.getBool('ia_precision_migrated_v3') ?? false;
      if (!flagMigration && _pronostics.any((p) => p.resultatsReels)) {
        await _recalculerPrecisionParTypeDepuisPronostics();
        // ★ B5c-P2 : écriture directe protégée. L'ordonnancement est conservé
        //   (après le recalcul, avant le log) et les conditions d'exécution
        //   sont inchangées. Aucune sauvegarde ajoutée.
        // ★ B5c-C2 : propagation historique rétablie — avant P2, l'exception
        //   remontait et `_load()` tombait dans son `catch`, qui appelait
        //   `_loadCompleter?.completeError(e)`. Les appelants suspendus sur le
        //   chargement sont donc de nouveau avertis d'une panne réelle.
        await _ecrireProtege(
            (p) => _ecrireBoolOuLeve(p, 'ia_precision_migrated_v3', true),
            propagerErreur: true);
        if (kDebugMode) {
          debugPrint('[IaMemory] ✅ Flag ia_precision_migrated_v3 posé.');
        }
      }

      _loaded = true;
      // ★ §6.2 — le marqueur d'archive survit au redémarrage : il est relu ici
      //   pour que la garde « historique compromis » reste active après un
      //   arrêt/relance (sans cette relecture, une archive devenue illisible
      //   repasserait pour une installation neuve).
      _archiveDejaAlimentee = prefs.getBool(_marqueurArchiveV6Key) ?? false;
      // ★ §6.3 — la cadence survit au redémarrage : sans cette relecture, une
      //   application relancée croirait n'avoir jamais réestimé et relancerait
      //   une estimation à chaque démarrage.
      final String? drV6 = prefs.getString(_derniereReestimationV6Key);
      _derniereReestimationV6 =
          (drV6 == null || drV6.isEmpty) ? null : DateTime.tryParse(drV6);
      _reconcilierEtatV6(blobTheta);
      // ★ R21 §3 (D18) — CALCUL DE L'ÉTAT D'INTÉGRITÉ.
      //
      //   Fait après la lecture de TOUTES les clés concernées (poids l.~2428,
      //   seuils l.~2604) et avant `_loadCompleter!.complete()`, donc avant que
      //   l'appelant ne puisse déclencher un `_save()`.
      //
      //   Aucune décision n'est prise ici : on ne fait que constater et
      //   mémoriser si le chargement a dû recourir à des valeurs de secours,
      //   et pourquoi. L'état est ensuite PERSISTÉ par `_save()` afin de
      //   survivre au redémarrage.
      _recalculerEtatSecours(
          etatPersiste: prefs.getString(_santeApprentissageKey));

      // ★ v10.37 v1 compat + v10.38 historique multi-jours
      await _chargerPremiumDuJour();
      await _chargerPremiumHistorique();
      _loadCompleter!.complete();
      _loadCompleter = null;
    } catch (e) {
      if (kDebugMode) debugPrint('IaMemoryService._load error: $e');
      _loadCompleter?.completeError(e);
      _loadCompleter = null;
    }
  }

  // ═══════════════════════════════════════════════════════════════════════
  //  ★ v9.91 : BASCULE AUTOMATIQUE — hiérarchie Journal
  //
  //  Règle semaine : chaque lundi matin, les rapports de la semaine
  //  précédente (lun→dim) basculent dans un BilanSemaine archivé.
  //  Ils restent dans _rapports mais ne s'affichent plus dans la vue
  //  principale du journal (le journal les retrouve via bilansSemaine).
  //
  //  Règle mois : le 1er de chaque mois, les BilanSemaine du mois
  //  précédent basculent dans un BilanMois archivé.
  // ═══════════════════════════════════════════════════════════════════════
  void _basculerBilans() {
    final now    = DateTime.now();
    final today  = DateTime(now.year, now.month, now.day);

    // ── 1. Bascule semaine ────────────────────────────────────────────────
    // Calculer le lundi de la semaine en cours
    final lundiCourant = today.subtract(Duration(days: today.weekday - 1));

    // Rapports qui appartiennent à des semaines PASSÉES (avant lundi courant)
    // et qui ne sont pas encore dans un BilanSemaine
    final rapportsArchives = <String>{};
    for (final bs in _bilansSemaine) {
      rapportsArchives.addAll(bs.rapportsJson);
    }

    // Grouper les rapports passés par semaine
    final Map<DateTime, List<RapportJournalier>> parSemaine = {};
    for (final r in _rapports) {
      final rDay = DateTime(r.date.year, r.date.month, r.date.day);
      if (rDay.isBefore(lundiCourant)) {
        // Calculer le lundi de cette semaine
        final lundi = rDay.subtract(Duration(days: rDay.weekday - 1));
        parSemaine.putIfAbsent(lundi, () => []).add(r);
      }
    }

    // Créer les BilanSemaine manquants
    for (final entry in parSemaine.entries) {
      final lundi    = entry.key;
      final dimanche = lundi.add(const Duration(days: 6));
      // Vérifier si ce bilan existe déjà
      final existe = _bilansSemaine.any((bs) =>
          bs.lundi.year  == lundi.year &&
          bs.lundi.month == lundi.month &&
          bs.lundi.day   == lundi.day);
      if (existe) continue;

      final rjs = entry.value..sort((a, b) => a.date.compareTo(b.date));
      int tc = 0, tr = 0, tg = 0, tt3 = 0;
      double sm = 0;
      final Map<String, int> discNb = {}, discGn = {};
      for (final r in rjs) {
        tc += r.nbCoursesAnalysees;
        tr += r.nbAvecResultat;
        tg += r.favoriGagnant;
        tt3+= r.favoriTop3;
        sm += r.scoreMoyenJour;
        for (final d in r.parDiscipline) {
          discNb[d.discipline] = (discNb[d.discipline] ?? 0) + d.nbCourses;
          discGn[d.discipline] = (discGn[d.discipline] ?? 0) + d.favoriGagnant;
        }
      }
      String md = ''; double mt = -1;
      discNb.forEach((disc, nb) {
        if (nb >= 2) {
          final t = (discGn[disc] ?? 0) / nb * 100;
          if (t > mt) { mt = t; md = disc; }
        }
      });

      final newBilan = BilanSemaine(
        lundi:          lundi,
        dimanche:       dimanche,
        rapportsJson:   rjs.map((r) => json.encode(r.toJson())).toList(),
        totalCourses:   tc,
        totalResultats: tr,
        totalGagnant:   tg,
        totalTop3:      tt3,
        scoreMoyen:     rjs.isNotEmpty ? sm / rjs.length : 0,
        meilleureDisc:  md,
        meilleurTaux:   mt < 0 ? 0 : mt,
      );
      _bilansSemaine.add(newBilan);
      // ★ v9.93 : Mémoriser pour bulle hebdo au prochain démarrage
      _pendingBilanHebdo = newBilan;
    }

    // Trier par date
    _bilansSemaine.sort((a, b) => a.lundi.compareTo(b.lundi));

    // ── 2. Bascule mois ───────────────────────────────────────────────────
    // Le 1er du mois courant, les semaines du mois précédent → BilanMois
    final moisCourant  = DateTime(now.year, now.month);

    // BilanSemaine du mois précédent qui ne sont pas encore dans un BilanMois
    final semainesArchivees = <DateTime>{};
    for (final bm in _bilansMois) {
      for (final bs in bm.semaines) {
        semainesArchivees.add(bs.lundi);
      }
    }

    final Map<String, List<BilanSemaine>> parMois = {};
    for (final bs in _bilansSemaine) {
      // Appartient au mois précédent ou avant ?
      final moisSemaine = DateTime(bs.lundi.year, bs.lundi.month);
      if (!moisSemaine.isBefore(moisCourant)) continue;
      if (semainesArchivees.contains(bs.lundi)) continue;
      final key = '${bs.lundi.year}-${bs.lundi.month}';
      parMois.putIfAbsent(key, () => []).add(bs);
    }

    for (final entry in parMois.entries) {
      final parts = entry.key.split('-');
      final annee = int.parse(parts[0]);
      final mois  = int.parse(parts[1]);
      final existe = _bilansMois.any((bm) =>
          bm.annee == annee && bm.mois == mois);
      if (existe) continue;

      final semaines = entry.value..sort((a, b) => a.lundi.compareTo(b.lundi));
      int tc = 0, tr = 0, tg = 0, tt3 = 0;
      double sm = 0;
      final Map<String, int> discNb = {}, discGn = {};
      for (final bs in semaines) {
        tc += bs.totalCourses;
        tr += bs.totalResultats;
        tg += bs.totalGagnant;
        tt3+= bs.totalTop3;
        sm += bs.scoreMoyen;
        if (bs.meilleureDisc.isNotEmpty) {
          discNb[bs.meilleureDisc] = (discNb[bs.meilleureDisc] ?? 0) + bs.totalCourses;
          discGn[bs.meilleureDisc] = (discGn[bs.meilleureDisc] ?? 0) + bs.totalGagnant;
        }
      }
      String md = ''; double mt = -1;
      discNb.forEach((disc, nb) {
        if (nb >= 3) {
          final t = (discGn[disc] ?? 0) / nb * 100;
          if (t > mt) { mt = t; md = disc; }
        }
      });

      _bilansMois.add(BilanMois(
        annee:          annee,
        mois:           mois,
        semaines:       semaines,
        totalCourses:   tc,
        totalResultats: tr,
        totalGagnant:   tg,
        totalTop3:      tt3,
        scoreMoyen:     semaines.isNotEmpty ? sm / semaines.length : 0,
        meilleureDisc:  md,
        meilleurTaux:   mt < 0 ? 0 : mt,
      ));
    }

    _bilansMois.sort((a, b) {
      final ca = a.annee * 100 + a.mois;
      final cb = b.annee * 100 + b.mois;
      return ca.compareTo(cb);
    });
  }

  // ══════════════════════════════════════════════════════════════════════
  //  ★ C1-a / E1 — ÉVICTION SÉCURISÉE (archive permanente)
  //
  //  ORDRE IMPOSÉ, NON NÉGOCIABLE :
  //    1. la référence entre dans la file de conservation (SYNCHRONE) ;
  //    2. seulement ensuite, l'objet quitte la mémoire de travail.
  //  Il n'existe donc aucun instant où un pronostic serait hors des deux.
  //
  //  Si l'écriture durable de l'archive échoue, l'objet RESTE dans la file
  //  (sans limite, sans abandon) et le blob des pronostics est GELÉ par
  //  _save() : sa dernière copie sur disque n'est jamais réécrite sans lui.
  //
  //  ⚠️ Ne modifie NI _poids, NI _seuils, NI la population de calibration.
  // ══════════════════════════════════════════════════════════════════════

  /// Retire le pronostic le plus ancien en le sécurisant d'abord dans l'archive.
  /// Conserve exactement le comportement d'origine : un seul retrait, et
  /// seulement si la limite de 600 est dépassée.
  void _evincerAuDelaDeLaLimite({
    String motif = ArchiveReason.eviction,
  }) {
    if (_pronostics.length <= _maxPronostics) return;
    final evince = _pronostics.last;
    // 1. Sécurisation AVANT le retrait (appel synchrone, ne lève jamais).
    IaArchiveService.instance.enregistrerEviction(evince, motif: motif);
    // 2. Retrait — forme identique à l'origine.
    _pronostics.removeLast();
    // ★ §6.2 : un historique vient d'être archivé → marqueur (au premier fois).
    //   Volontairement APRÈS le retrait : le marqueur atteste d'une archive
    //   réellement alimentée, pas d'une intention.
    unawaited(_marquerArchiveAlimentee());
  }

  /// Archive l'excédent au-delà de 600 AVANT que _save() n'écrive le blob
  /// tronqué. Aucune modification de la troncature elle-même : on protège
  /// simplement la tranche qui allait être perdue à l'écriture.
  int _securiserExcedentAvantEcriture() {
    if (_pronostics.length <= _maxPronostics) return 0;
    final excedent =
        _pronostics.skip(_maxPronostics).toList(growable: false);
    for (final p in excedent) {
      IaArchiveService.instance
          .enregistrerEviction(p, motif: ArchiveReason.troncature);
    }
    // ★ §6.2 : idem — un excédent vient d'être confié à l'archive.
    if (excedent.isNotEmpty) unawaited(_marquerArchiveAlimentee());
    return excedent.length;
  }

  /// Enveloppe une écriture disque dans la barrière de reset.
  ///
  /// ★ B5c-P1 : même patron que `AlertService._ecrireProtege` (étape 5), à une
  /// différence près : l'issue est un [ResultatEcriture] à TROIS états, jamais
  /// un `bool`. Un booléen confondrait « refusée par le reset » et « échouée »,
  /// et transformerait une erreur réelle de sauvegarde en refus silencieux.
  ///
  /// ⚠️ P1 : `_resetEnCours` reste `false` et `_generationCache` ne bouge pas.
  /// Les deux contrôles passent donc toujours : comportement identique à
  /// l'existant. P3 raccordera le reset sur ces champs.
  ///
  /// ★ B5c-C2 : [propagerErreur] rétablit la propagation HISTORIQUE des
  /// exceptions réelles sur les sites qui la laissaient remonter avant P2.
  /// Le défaut reste `false`, donc `_save()` et tout appel non modifié
  /// conservent exactement le comportement de P1/P2.
  ///
  /// Distinction maintenue : un REFUS (contrôle 1 ou 2) n'est PAS une erreur,
  /// il retourne [ResultatEcriture.refuseeParReset] sans jamais lever, quel
  /// que soit [propagerErreur].
  Future<ResultatEcriture> _ecrireProtege(
      Future<void> Function(SharedPreferences prefs) action,
      {bool propagerErreur = false}) async {
    if (_resetEnCours) {
      _nbEcrituresRefuseesParReset++;
      return ResultatEcriture.refuseeParReset; // Contrôle 1
    }
    final generation = _generationCache;
    final prefs = await SharedPreferences.getInstance();
    // ★ B5c-P4 : point de suspension de TEST, nul en production. Permet de
    //   laisser le reset s'exécuter ENTIÈREMENT entre la capture de la
    //   génération et le contrôle 2, ce que le chemin nominal ne permet pas
    //   (il n'y a aucun `await` ici, par construction — invariant P1).
    //   Quand `hookApresGetInstancePourTest` est nul, le `await` n'existe pas.
    final hook = hookApresGetInstancePourTest;
    if (hook != null) {
      await hook();
    }
    if (_resetEnCours || generation != _generationCache) {
      _nbEcrituresRefuseesParReset++;
      return ResultatEcriture.refuseeParReset; // Contrôle 2
    }
    // ↓↓↓ AUCUN `await` de ce point jusqu'au `add` ↓↓↓
    final Future<ResultatEcriture> f =
        _executerEcriture(prefs, action, propager: propagerErreur);
    _ecrituresEnCours.add(f);
    f.whenComplete(() => _ecrituresEnCours.remove(f)).ignore();
    return f;
  }

  /// Corps de l'écriture, isolé pour que [_ecrireProtege] obtienne la future
  /// AVANT le premier `await`. `_executerEcriture` étant `async`, son corps
  /// s'exécute synchroniquement jusqu'à `await action(prefs)`.
  ///
  /// L'exception est capturée ici et mémorisée dans [_derniereErreurEcriture] :
  /// le drain peut attendre la future sans risque d'erreur asynchrone non
  /// gérée, et l'erreur reste observable pour le diagnostic et les tests.
  ///
  /// ★ B5c-C2 : si [propager] est vrai, l'exception est RELANCÉE après
  /// mémorisation, avec sa pile d'origine préservée (`Error.throwWithStackTrace`).
  /// La future de registre rejette alors, ce qui est sans danger : elle est
  /// consommée par le `whenComplete(...).ignore()` ci-dessus et, pendant un
  /// drain, par le `Future.wait` déjà entouré d'un `catch (_)`.
  Future<ResultatEcriture> _executerEcriture(SharedPreferences prefs,
      Future<void> Function(SharedPreferences prefs) action,
      {bool propager = false}) async {
    try {
      await action(prefs);
      return ResultatEcriture.ecrite;
    } catch (e, st) {
      _derniereErreurEcriture = e;
      if (kDebugMode) {
        debugPrint('IaMemoryService._ecrireProtege error: $e\n$st');
      }
      // ★ TG73 — un refus du MAGASIN n'est pas une exception imprévue : il est
      //   classé à part et n'est JAMAIS propagé, même quand `propager` est vrai.
      //   Sinon un simple refus d'écriture ferait lever jusque dans l'écran
      //   appelant (`home_screen.dart`, `best_bet_screen.dart`), alors que le
      //   contrat historique de `propagerErreur` ne couvre que les ERREURS
      //   réelles (B5c-C2). Le refus reste observable : compté
      //   (`nbRefuseesStockage`) et mémorisé (`derniereErreurEcriture`).
      if (e is _EcritureRefuseeParMagasin) {
        return ResultatEcriture.refuseeParMagasin;
      }
      if (propager) Error.throwWithStackTrace(e, st);
      return ResultatEcriture.echec;
    }
  }
  /// ★ TG73 — écriture dont le booléen de retour DOIT être consommé.
  ///
  ///   MÊME FAMILLE QUE TG69/TG70/TG71/TG72 : les lambdas passées à
  ///   [_ecrireProtege] rendaient `Future<void>` et jetaient le booléen de
  ///   `prefs.setXxx` (ex. `_sauvegarderPremiumHistorique`,
  ///   `return prefs.setString(...)` — le type `Future<bool>` est acceptable
  ///   là où `Future<void>` est attendu : la valeur est donc perdue).
  ///
  ///   Ce helper fait la même écriture, mais LÈVE si le magasin refuse.
  ///   L'exception est capturée par [_executerEcriture], qui la classe en
  ///   `echec` et la rend observable dans `_derniereErreurEcriture`. Un refus
  ///   devient donc VISIBLE au lieu d'être un succès silencieux.
  ///
  ///   ⚠️ Aucun changement de contrat métier : la valeur écrite et son format
  ///   sont identiques ; seul le compte-rendu de l'écriture change.
  Future<void> _ecrireOuLeve(SharedPreferences prefs, String cle, String valeur) async {
    final bool ok = await prefs.setString(cle, valeur);
    if (!ok) {
      _nbRefuseesStockage++;
      // ★ MANDAT 24/12 — CONSTAT A02 : un refus laisse le CACHE du greffon
      //   porteur de la valeur refusée (`_setValue` écrit le cache AVANT le
      //   magasin). Sans ce marqueur, la relecture suivante de la même clé
      //   (`prefs.getString`) lit le cache et croit l'écriture réussie : la
      //   préservation croyait le témoin déjà conservé (`ajoutee == false`),
      //   n'écrivait rien, puis remettait `_blobPoidsFautif = null` — le
      //   témoin disparaissait sans avoir jamais été persisté. Marquer le
      //   refus réactive la resynchronisation déjà prévue au chargement
      //   (`_resynchroniserCachePrefs`, TG79) : aucune nouvelle architecture.
      _refusEcritureObserve = true;
      _derniereErreurEcriture = _EcritureRefuseeParMagasin(cle);
      if (kDebugMode) {
        debugPrint('[IaMemory] ⚠️ écriture REFUSÉE par le magasin : « $cle » '
            '(refus n°$_nbRefuseesStockage)');
      }
      throw _EcritureRefuseeParMagasin(cle);
    }
  }

  /// ★ TG77 — variante `bool` de [_ecrireOuLeve] (même famille, même contrat).
  Future<void> _ecrireBoolOuLeve(
      SharedPreferences prefs, String cle, bool valeur) async {
    final bool ok = await prefs.setBool(cle, valeur);
    if (!ok) {
      _nbRefuseesStockage++;
      if (kDebugMode) {
        debugPrint('[IaMemory] ⚠️ écriture bool REFUSÉE par le magasin : « $cle » '
            '(refus n°$_nbRefuseesStockage)');
      }
      throw _EcritureRefuseeParMagasin(cle);
    }
  }

  /// ★ TG77 — variante `remove` de [_ecrireOuLeve] (même famille, même contrat).
  Future<void> _retirerOuLeve(SharedPreferences prefs, String cle) async {
    final bool ok = await prefs.remove(cle);
    if (!ok) {
      _nbRefuseesStockage++;
      if (kDebugMode) {
        debugPrint('[IaMemory] ⚠️ retrait REFUSÉ par le magasin : « $cle » '
            '(refus n°$_nbRefuseesStockage)');
      }
      throw _EcritureRefuseeParMagasin(cle);
    }
  }

  /// ★ TG76 — variantes NON BLOQUANTES pour `_save()`.
  ///
  ///   MÊME FAMILLE QUE TG73/TG75 (booléen jeté), mais la politique diffère :
  ///   dans `_save()`, un refus sur une clé ne doit PAS empêcher d'écrire les
  ///   suivantes. Le comportement actuel (toutes les écritures tentées) est
  ///   donc PRÉSERVÉ à l'identique ; seule la visibilité du refus est ajoutée
  ///   (compteur + trace + `_refusEcritureObserve` pour la resynchronisation).
  ///
  ///   Rend `true` si l'écriture a été acceptée par le magasin.
  Future<bool> _ecrireOuSignaler(
      SharedPreferences prefs, String cle, String valeur) async {
    final bool ok = await prefs.setString(cle, valeur);
    if (!ok) {
      _nbRefuseesStockage++;
      _refusEcritureObserve = true;
      _derniereErreurEcriture = _EcritureRefuseeParMagasin(cle);
      if (kDebugMode) {
        debugPrint('[IaMemory] ⚠️ écriture REFUSÉE par le magasin : « $cle » '
            '(refus n°$_nbRefuseesStockage)');
      }
    }
    return ok;
  }

  Future<bool> _ecrireListeOuSignaler(
      SharedPreferences prefs, String cle, List<String> valeur) async {
    final bool ok = await prefs.setStringList(cle, valeur);
    if (!ok) {
      _nbRefuseesStockage++;
      _refusEcritureObserve = true;
      _derniereErreurEcriture = _EcritureRefuseeParMagasin(cle);
      if (kDebugMode) {
        debugPrint('[IaMemory] ⚠️ écriture REFUSÉE par le magasin : « $cle » '
            '(refus n°$_nbRefuseesStockage)');
      }
    }
    return ok;
  }

  Future<bool> _retirerOuSignaler(SharedPreferences prefs, String cle) async {
    final bool ok = await prefs.remove(cle);
    if (!ok) {
      _nbRefuseesStockage++;
      _refusEcritureObserve = true;
      _derniereErreurEcriture = _EcritureRefuseeParMagasin(cle);
      if (kDebugMode) {
        debugPrint('[IaMemory] ⚠️ retrait REFUSÉ par le magasin : « $cle » '
            '(refus n°$_nbRefuseesStockage)');
      }
    }
    return ok;
  }

  Future<void> _save() async {
    try {
      // ★ Lot 4 : Purger les vieux pronostics avant sauvegarde
      _purgerVieuxPronostics();
      // ★ v9.91 : Bascule automatique des rapports dans la hiérarchie semaine/mois
      _basculerBilans();

      // ★ B5c-P1 : les 13 opérations disque forment UNE SEULE unité protégée.
      //   Les envelopper individuellement laisserait le reset s'intercaler
      //   entre la 4ᵉ et la 5ᵉ, et 9 clés seraient réécrites après effacement.
      //
      //   Ordre des opérations STRICTEMENT inchangé, y compris la place de
      //   `_securiserExcedentAvantEcriture()` (RAM + file d'archive) qui reste
      //   entre l'écriture des poids et celle du blob.
      final resultat = await _ecrireProtege((prefs) async {
        // ★ R21 §3 (D18) — PRÉSERVER LE BLOB FAUTIF AVANT DE L'ÉCRASER.
        //
        //   Placé AVANT l'écriture de `ia_poids_v3` : c'est le premier point
        //   d'écriture qui détruirait le témoin. La copie est faite une seule
        //   fois (le champ est ensuite vidé), et uniquement si le texte
        //   d'origine diffère de ce qui va être écrit — sinon il n'y a rien à
        //   préserver.
        //
        //   Aucune valeur d'apprentissage n'est inventée ni modifiée : c'est
        //   une COPIE de diagnostic, écrite sous une clé distincte
        //   (`ia_poids_fautif_v1`) qui n'est jamais relue par l'IA.
        final blobFautif = _blobPoidsFautif;
        if (blobFautif != null) {
          try {
            // ★ R21 §3 (D18) — CHAQUE INCIDENT DISTINCT EST PRÉSERVÉ.
            //
            //   LA POLITIQUE « PREMIER TÉMOIN CONSERVÉ » A ÉTÉ RETIRÉE.
            //   Elle n'avait pas été validée : elle décidait seule, en
            //   supprimant implicitement les témoins des incidents suivants,
            //   ALORS QUE L'IA CONTINUE D'APPRENDRE ENTRE DEUX INCIDENTS. Un
            //   second incident survenu après une période d'apprentissage
            //   contient donc des données plus récentes que le premier : les
            //   jeter serait une perte de données, pas une protection.
            //
            //   RÈGLE APPLIQUÉE MAINTENANT, et elle seule :
            //     • AJOUT SEUL — aucun témoin existant n'est jamais remplacé ;
            //     • déduplication par IDENTITÉ DE CONTENU (SHA-256 du texte
            //       original) — un texte déjà conservé à l'identique n'est pas
            //       ajouté deux fois, ce qui répond à « sans duplication
            //       inutile » sans introduire de règle de rétention ;
            //     • AUCUN plafond, AUCUNE durée, AUCUNE purge, AUCUN
            //       remplacement automatique, AUCUNE récupération automatique.
            //   Aucun poids, aucun seuil, aucune formule n'est concerné : cette
            //   clé n'est jamais relue par l'IA.
            // ★ MANDAT 24/12 — CONSTAT A02 : un refus ANTÉRIEUR a laissé le
            //   cache du greffon porteur de la valeur refusée. Relire ici
            //   `prefs.getString(_poidsFautifKey)` sans resynchroniser ferait
            //   croire le témoin déjà conservé (`ajoutee == false`), donc
            //   aucune écriture, puis `_blobPoidsFautif = null` — perte
            //   silencieuse. On relit donc le STOCKAGE (mécanisme existant
            //   `_resynchroniserCachePrefs`), uniquement si un refus a été
            //   observé : aucun `getAll` supplémentaire dans le cas nominal.
            if (_refusEcritureObserve) {
              await _resynchroniserCachePrefs(prefs);
            }
            final List<EntreePreservation> deja =
                decoderPreservation(prefs.getString(_poidsFautifKey), _poidsKey) ??
                    <EntreePreservation>[];
            final EntreePreservation entree = EntreePreservation.creer(
              texte: blobFautif,
              origine: _poidsKey,
              motif: _poidsDeserialisesAvecAnomalies.isNotEmpty
                  ? _poidsDeserialisesAvecAnomalies.join(' | ')
                  : 'blob de poids illisible',
            );
            final ResultatPreservation res = ajouterSansEcraser(deja, entree);
            if (res.ajoutee) {
              // ★ MANDAT 24/12 — CONSTAT A02 (occurrence résiduelle) :
              //   `prefs.setString` RENDAIT `false` SANS LEVER. Le booléen
              //   n'était pas vérifié : un refus du magasin faisait passer
              //   l'écriture pour réussie, puis `_blobPoidsFautif = null`
              //   effaçait le témoin de la RAM. Le témoin était donc PERDU
              //   — exactement « une compensation refusée laisse un état
              //   incohérent ». `_ecrireOuLeve` LÈVE sur refus ; le `catch`
              //   ci-dessous garde alors le témoin en mémoire pour le cycle
              //   suivant, comme le contrat l'exige.
              await _ecrireOuLeve(
                  prefs, _poidsFautifKey, encoderPreservation(res.entrees));
              if (kDebugMode) {
                debugPrint('[IaMemory] 🛟 témoin de poids préservé dans '
                    '`$_poidsFautifKey` avant écrasement '
                    '(${blobFautif.length} car., '
                    '${res.entrees.length} témoin(s) conservé(s))');
              }
            } else if (kDebugMode) {
              debugPrint('[IaMemory] 🛟 témoin de poids IDENTIQUE déjà '
                  'conservé — pas de duplication '
                  '(${blobFautif.length} car.)');
            }
            // Le témoin en mémoire est libéré : il a été traité. Si l'entrée
            // existait déjà à l'identique, il n'y a rien de plus à conserver.
            _blobPoidsFautif = null;
          } catch (e) {
            // La préservation ne doit pas empêcher la sauvegarde normale :
            // l'échec est tracé, le témoin reste en mémoire pour un nouvel
            // essai au prochain cycle — la donnée n'est donc pas perdue.
            debugPrint('[IaMemory] ⚠️ préservation du blob fautif échouée : $e');
          }
        }
        await _ecrireOuSignaler(prefs, _poidsKey, json.encode(_poids.toJson()));
        // ★ §4 — persistance de θ V6 (clé distincte, jamais mélangée aux poids)
        // θ, poids et cadence sont publiés ensemble par _publierEtatV6.
        // Ne pas reconstruire cette version lors d'une sauvegarde ordinaire.
        // ★ Lot 4 : Compression des pronostics si activée
        // ★ C1-a / E1 : protéger la tranche excédentaire AVANT l'écriture
        //   tronquée (elle serait sinon détruite sur le disque sans archive).
        _securiserExcedentAvantEcriture();
        final pronosticsAsSauvegarder = _pronostics.take(_maxPronostics).toList();
        // ★ C1-a / E1 : tentative d'écriture durable de la file d'archive AVANT
        //   de décider du gel du blob. Si la file se vide, le blob est réécrit
        //   normalement au cours de ce même cycle.
        final archive = IaArchiveService.instance;
        try {
          await archive.persisterEnAttente();
        } catch (_) {
          // Ne jamais faire échouer _save() à cause de l'archive.
        }
        // ★ C1-a / E1 : GEL DU BLOB — si des évictions ne sont pas encore
        //   durablement archivées, réécrire le blob détruirait leur dernière
        //   copie sur disque. On conserve donc la version précédente.
        //   Toutes les autres clés (poids, journal, rapports, seuils, stats…)
        //   sont écrites normalement : l'apprentissage n'est jamais affecté.
        if (!archive.doitGelerBlobPronostics) {
          if (_useCompression && pronosticsAsSauvegarder.length > 20) {
            // Encoder en JSON unique puis compresser en gzip
            final jsonStr  = json.encode(pronosticsAsSauvegarder.map((p) => p.toJson()).toList());
            final bytes    = utf8.encode(jsonStr);
            final gzipped  = GZipCodec().encode(bytes);
            final b64      = base64Encode(gzipped);
            await _ecrireOuSignaler(prefs, _compressionKey, b64);
            await _retirerOuSignaler(prefs, _pronosticsKey); // supprimer l'ancienne clé non compressée
          } else {
            await _ecrireListeOuSignaler(prefs, _pronosticsKey,
                pronosticsAsSauvegarder.map((p) => json.encode(p.toJson())).toList());
            await _retirerOuSignaler(prefs, _compressionKey);
          }
        } else if (kDebugMode) {
          debugPrint('[IaMemory] ⏸️ Blob pronostics gelé : '
              '${archive.nbEvictionsNonArchivees} éviction(s) non archivée(s) — '
              'dernière copie disque préservée.');
        }
        await _ecrireListeOuSignaler(prefs, _journalKey,
            _journal.take(_maxJournal).map((e) => json.encode(e.toJson())).toList());
        // ★ Sauvegarde des rapports journaliers
        await _ecrireListeOuSignaler(prefs, _rapportsKey,
            _rapports.take(_maxRapports).map((r) => json.encode(r.toJson())).toList());
        // ★ v9.91 : Sauvegarde des bilans semaine et mois
        await _ecrireListeOuSignaler(prefs, _bilansSemaineKey,
            _bilansSemaine.map((s) => json.encode(s.toJson())).toList());
        await _ecrireListeOuSignaler(prefs, _bilansMoisKey,
            _bilansMois.map((m) => json.encode(m.toJson())).toList());
        // ★ MANDAT 23/12 (suite) — VENTILATION PAR PRODUCTEUR, PERSISTÉE.
        //
        //   ORDRE : la ventilation est écrite AVANT l'agrégat, et l'écriture de
        //   l'agrégat est CONDITIONNÉE à sa réussite. Sans cela, un refus
        //   disque de la seule clé de ventilation laissait sur le disque une
        //   ANCIENNE ventilation face à un NOUVEL agrégat — état contradictoire
        //   où, à la relance, la ventilation (autoritaire) faisait foi et la
        //   mise à jour était silencieusement perdue (défaut mesuré : témoin
        //   G6, RAM à 89 € alors que le disque relu donnait 89 € d'agrégat
        //   contre −6 € de ventilation).
        //
        //   ★★ MANDAT 23/12 — PAIRE ATOMIQUE : CAPTURE COMMUNE + SÉRIALISATION.
        //
        //   ── CE QUE LA CAPTURE COMMUNE NE SUFFIT PAS À GARANTIR ───────────
        //   Figer ensemble la génération et les DEUX contenus ne règle que
        //   l'ordre d'APPEL : entre l'écriture de la ventilation et celle de
        //   l'agrégat il reste un `await`, donc un point de suspension. Une
        //   autre `_save()` peut s'y intercaler, écrire SA paire neuve, puis
        //   cette écriture-ci reprend et publie SON agrégat périmé — les deux
        //   clés se contredisent durablement. C'est un ENTRRELACEMENT RÉEL, déjà
        //   mesuré : la ventilation étant autoritaire à la lecture, la
        //   contribution ANCIENNE gagnait après redémarrage.
        //
        //   ── LES TROIS MOYENS, ET RIEN DE PLUS ────────────────────────────
        //   1) CAPTURE : la génération appliquée et les deux contenus encodés
        //      sont prélevés au MÊME instant, avant le premier `await`.
        //   2) SÉRIALISATION : l'écriture de la paire passe par
        //      `_executerDansPaireStats`, une chaîne de futures qui donne un
        //      ordre EFFECTIF aux écritures concurrentes (deux paires ne
        //      peuvent plus s'entrelacer).
        //   3) GÉNÉRATION : dans la section sérialisée, une écriture dont la
        //      génération n'est plus la génération courante est abandonnée —
        //      un état plus récent existe déjà, il sera écrit par SA propre
        //      sauvegarde. Aucune sauvegarde périmée n'écrase donc une plus
        //      récente, et le retour arrière (voir plus bas) n'écrase pas non
        //      plus un état plus récent.
        //
        //   Aucune ventilation n'est écrite si la carte est vide : un ancien
        //   état sans ventilation n'en fabrique pas.
        final int generationPaire = _generationStatsAppliquee;
        final bool aVentilation = _statsTypesParSource.isNotEmpty;
        final String? ventilationAecrire =
            aVentilation ? json.encode(_encoderVentilationStats()) : null;
        final List<String> agregatAecrire = _statsTypes.values
            .map((s) => json.encode(s.toJson()))
            .toList();

        await _executerDansPaireStats(() async {
          // ★ MANDAT 23/12 (suite) — §4.1 : LA VALEUR DE RETOUR ARRIÈRE EST
          //   LUE DANS LA SECTION SÉRIALISÉE, PAS AVANT.
          //
          //   DÉFAUT MESURÉ (témoin IZ3) : `ventilationAvant` était capturé
          //   AVANT `_executerDansPaireStats`. Deux écritures concurrentes
          //   (A puis B) lisaient donc TOUTES DEUX la même valeur d'avant, et
          //   la compensation de A réécrivait cette valeur — effaçant la
          //   contribution que B venait de publier. La sérialisation ne
          //   protégeait que les écritures, pas la lecture qui sert à annuler.
          //
          //   Le contrat est « disque = dernière paire cohérente » : la valeur
          //   de retour arrière doit donc être celle qui est sur le disque AU
          //   MOMENT DE CETTE ÉCRITURE, c'est-à-dire lue ici, quand plus rien
          //   d'autre ne s'exécute. Le cache du plugin gardant la nouvelle
          //   valeur même quand le disque la refuse, la lecture reste faite
          //   AVANT toute écriture de cette section.
          final String? ventilationAvant =
              aVentilation ? prefs.getString(_statsTypesSourcesKey) : null;
          // Garde A — un reset est en cours : rien ne doit être réécrit.
          if (_resetEnCours) return;
          // Garde B — un état plus récent a déjà été appliqué : cette
          //   sauvegarde est PÉRIMÉE, elle n'écrit rien (SA sauvegarde écrira
          //   l'état courant).
          if (generationPaire != _generationStatsAppliquee) {
            if (kDebugMode) {
              debugPrint('[IaMemory] ⏭️ paire stats PÉRIMÉE ignorée '
                  '(génération $generationPaire < $_generationStatsAppliquee)');
            }
            return;
          }
          bool ventilationEcrite = true;
          if (aVentilation) {
            ventilationEcrite = await prefs.setString(
                _statsTypesSourcesKey, ventilationAecrire!);
            if (!ventilationEcrite && kDebugMode) {
              debugPrint('[IaMemory] ⚠️ ventilation NON écrite — agrégat gelé '
                  'pour ne pas désynchroniser le disque');
            }
            // ★ Le cache du greffon porte désormais la valeur REFUSÉE : il
            //   faudra le resynchroniser avant toute relecture.
            if (!ventilationEcrite) _refusEcritureObserve = true;
          }
          if (!ventilationEcrite) return; // agrégat gelé (témoin G6)
          // ★ RE-CONTRÔLE APRÈS LE `await` DE LA VENTILATION.
          //
          //   C'EST ICI, ET NULLE PART AILLEURS, QUE SE PRODUISAIT
          //   L'ENTRELACEMENT MESURÉ : pendant l'attente de l'écriture de la
          //   ventilation, une contribution plus récente peut s'appliquer
          //   (elle incrémente la génération). Écrire alors l'agrégat CAPTURÉ
          //   publierait une paire ventilation-neuve / agrégat-périmé.
          //
          //   Remède : on annule l'écriture de la ventilation (retour à la
          //   valeur d'avant) et on ne touche pas à l'agrégat — le disque
          //   revient à la DERNIÈRE PAIRE COHÉRENTE. La sauvegarde de l'état
          //   plus récent, déjà en attente dans la chaîne, publiera la paire
          //   neuve complète.
          if (generationPaire != _generationStatsAppliquee) {
            // ★★ MANDAT 23/12 (suite) — §4.2 : LE RETOUR ARRIÈRE DE C2 DOIT
            //    ÊTRE VÉRIFIÉ COMME CELUI DE C1.
            //
            //    DÉFAUT MESURÉ (témoin S2, suspension déterministe à deux
            //    étages) : les deux `await` ci-dessous IGNORAIENT leur booléen.
            //    Un refus du retour arrière laissait sur le disque la
            //    ventilation NOUVELLE (55.0) face à un agrégat ANCIEN (4.0),
            //    sans que rien ne le signale : divergence DURABLE et
            //    SILENCIEUSE, alors que le jumeau C1 pose l'indicateur.
            //
            //    REMÈDE : identique à C1 — on capture le booléen et, s'il est
            //    faux, on pose `_paireStatsDivergente` (état COURANT, remis à
            //    zéro par une cohérence établie : publication réussie _save()
            //    ou réparation réussie). Le calcul en RAM n'est ni annulé ni
            //    modifié : même contrat que G6. Aucune formule touchée.
            if (kDebugMode) {
              debugPrint('[IaMemory] ⏭️ génération dépassée pendant '
                  'l\'écriture de la ventilation — agrégat NON écrit, '
                  'ventilation remise à l\'état précédent');
            }
            final bool remise = ventilationAvant == null
                ? await prefs.remove(_statsTypesSourcesKey)
                : await prefs
                    .setString(_statsTypesSourcesKey, ventilationAvant);
            if (!remise) {
              _refusEcritureObserve = true;
              _paireStatsDivergente = true;
              if (kDebugMode) {
                debugPrint('[IaMemory] ❌ RESTAURATION DE LA VENTILATION '
                    'ÉCHOUÉE (chemin C2) — paire ventilation/agrégat '
                    'divergente sur le disque (détectée, signalée)');
              }
            }
            return;
          }
          final bool agregatEcrit =
              await prefs.setStringList(_statsTypesKey, agregatAecrire);
          // ★ Refus de l'agrégat ⇒ le cache porte la valeur REFUSÉE.
          if (!agregatEcrit) _refusEcritureObserve = true;
          // ★ MANDAT 23/12 (suite) — CAS INVERSE DE G6 : LA VENTILATION RÉUSSIT,
          //   L'AGRÉGAT ÉCHOUE.
          //
          //   DÉFAUT MESURÉ : aucun des deux booléens n'était vérifié ici. Un
          //   refus de la seule clé d'agrégat laissait donc sur le disque une
          //   ventilation NOUVELLE face à un agrégat ANCIEN. Deux clés qui
          //   doivent être la même information divergeaient durablement, et un
          //   consommateur qui lit l'agrégat (`BackupService.nbStatsTypes`,
          //   `backup_service.dart` l.3298) affichait l'état PÉRIMÉ pendant
          //   que l'écran IA affichait le neuf.
          //
          //   REMÈDE, symétrique de celui de G6 : la ventilation est remise à
          //   sa valeur d'AVANT, ce qui ramène les deux clés à la dernière
          //   paire cohérente. La RAM, elle, conserve le calcul (le refus
          //   d'écriture n'annule pas un résultat) : même contrat que G6.
          //   Aucune formule, aucune valeur, aucune règle IA n'est touchée —
          //   on ne fait que refuser de laisser deux clés se contredire.
          if (!agregatEcrit) {
            // ★ GARDE DE GÉNÉRATION SUR LE RETOUR ARRIÈRE : si un état plus
            //   récent a été appliqué pendant cette écriture, revenir en
            //   arrière écraserait un état valide. Dans ce cas on ne restaure
            //   rien — la sauvegarde de l'état courant rétablira la paire.
            if (generationPaire != _generationStatsAppliquee) {
              if (kDebugMode) {
                debugPrint('[IaMemory] ℹ️ agrégat NON écrit sur un état déjà '
                    'dépassé — aucun retour arrière (état plus récent présent)');
              }
              return;
            }
            if (kDebugMode) {
              debugPrint('[IaMemory] ⚠️ agrégat NON écrit — ventilation '
                  'remise à sa valeur précédente (disque cohérent)');
            }
            final bool restauree = ventilationAvant == null
                ? await prefs.remove(_statsTypesSourcesKey)
                : await prefs
                    .setString(_statsTypesSourcesKey, ventilationAvant);
            // ★ UN ÉCHEC DE RESTAURATION NE DOIT PAS ÊTRE SILENCIEUX : la
            //   paire reste alors divergente sur le disque, ce qui est
            //   exactement l'état que ce bloc existe pour empêcher. On le
            //   trace et on le rend observable (aucune perte silencieuse).
            if (!restauree) {
              _refusEcritureObserve = true;
              _paireStatsDivergente = true;
              if (kDebugMode) {
                debugPrint('[IaMemory] ❌ RESTAURATION DE LA VENTILATION '
                    'ÉCHOUÉE — paire ventilation/agrégat divergente sur le '
                    'disque (détectée, signalée)');
              }
            }
          } else {
            // ★★ MANDAT 23/12 (suite) — G6-D : L'INDICATEUR REPRÉSENTE UNE
            //    DIVERGENCE ACTUELLE, PAS L'HISTORIQUE DES INCIDENTS.
            //
            //    DÉFAUT MESURÉ (témoin G6-D) : `_paireStatsDivergente` n'était
            //    remis à `false` QUE par un reset. Après une compensation
            //    échouée puis une publication RÉUSSIE (ventilation ET agrégat
            //    réécrits ensemble, paire disque démontrée cohérente), le
            //    drapeau restait levé : `BackupService.obtenirInfos`
            //    continuait d'annoncer « paire DIVERGENTE » à chaque ouverture
            //    de l'écran de sauvegarde, alors qu'aucune divergence
            //    n'existait plus.
            //
            //    ICI la cohérence est ÉTABLIE : la ventilation vient d'être
            //    écrite (ou était absente) ET l'agrégat vient d'être écrit,
            //    dans la même section sérialisée. Aucun journal historique n'est
            //    effacé : les traces des incidents antérieurs (debugPrint,
            //    `_agregatReconciliationEchouee`) restent intactes.
            _paireStatsDivergente = false;
            // ★★ MANDAT 23/12 (suite) — §4.3 : l'échec de réconciliation décrit
            //    un état COURANT. La paire vient d'être publiée en entier
            //    (ventilation + agrégat) : un échec antérieur est OBSOLÈTE et
            //    ne doit plus être annoncé comme actuel. Historique conservé.
            _agregatReconciliationEchouee = false;
          }
        });
        // ★ Sauvegarde de la précision IA par type de pari
        await _ecrireOuSignaler(prefs, _precisionIAKey, json.encode(
            _precisionParType.map((k, v) => MapEntry(k, v.toJson()))));
        // ★ Sauvegarde des seuils de confiance adaptatifs
        // ★ R21 §3 (D18) — PRÉSERVER LES SEUILS ILLISIBLES AVANT ÉCRASEMENT.
        //
        //   Symétrique du bloc des poids, placé AVANT l'écriture de
        //   `ia_seuils_v1` : c'est le premier point qui détruirait le témoin.
        //   Même règle, et elle seule : AJOUT SEUL, déduplication par identité
        //   de contenu. Aucun plafond, aucune purge, aucun remplacement.
        //
        //   Aucune valeur de seuil n'est modifiée : on n'écrit qu'une COPIE de
        //   diagnostic, sous une clé distincte, jamais relue par l'IA.
        final String? blobSeuilsFautif = _blobSeuilsFautif;
        if (blobSeuilsFautif != null) {
          try {
            // ★ MANDAT 24/12 — CONSTAT A02 : un refus ANTÉRIEUR a laissé le
            //   cache du greffon porteur de la valeur refusée. Relire ici
            //   `prefs.getString(_seuilsFautifKey)` sans resynchroniser ferait
            //   croire le témoin déjà conservé (`ajoutee == false`), donc
            //   aucune écriture, puis `_blobSeuilsFautif = null` — perte
            //   silencieuse. On relit donc le STOCKAGE (mécanisme existant
            //   `_resynchroniserCachePrefs`), uniquement si un refus a été
            //   observé : aucun `getAll` supplémentaire dans le cas nominal.
            if (_refusEcritureObserve) {
              await _resynchroniserCachePrefs(prefs);
            }
            final List<EntreePreservation> dejaS = decoderPreservation(
                    prefs.getString(_seuilsFautifKey), _seuilsKey) ??
                <EntreePreservation>[];
            final ResultatPreservation resS = ajouterSansEcraser(
              dejaS,
              EntreePreservation.creer(
                texte: blobSeuilsFautif,
                origine: _seuilsKey,
                motif: _seuilsDeserialisesAvecAnomalies.isNotEmpty
                    ? _seuilsDeserialisesAvecAnomalies.join(' | ')
                    : 'blob de seuils illisible',
              ),
            );
            if (resS.ajoutee) {
              // ★ MANDAT 24/12 — CONSTAT A02 (occurrence résiduelle) :
              //   même défaut que pour les poids — le booléen de
              //   `prefs.setString` était jeté, et `_blobSeuilsFautif = null`
              //   effaçait le témoin malgré le refus. `_ecrireOuLeve` lève :
              //   le témoin reste alors en mémoire.
              await _ecrireOuLeve(
                  prefs, _seuilsFautifKey, encoderPreservation(resS.entrees));
              if (kDebugMode) {
                debugPrint('[IaMemory] 🛟 témoin de seuils préservé dans '
                    '`$_seuilsFautifKey` avant écrasement '
                    '(${resS.entrees.length} témoin(s) conservé(s))');
              }
            }
            _blobSeuilsFautif = null;
          } catch (e) {
            // Échec de persistance : le témoin RESTE en mémoire, il sera
            // réessayé au prochain cycle. Rien n'est perdu.
            debugPrint('[IaMemory] ⚠️ préservation des seuils échouée : $e');
          }
        }
        await _ecrireOuSignaler(prefs, _seuilsKey, json.encode(_seuils.toJson()));

        // ★ R21 §3 (D18) — PERSISTER L'ÉTAT D'INTÉGRITÉ DE L'APPRENTISSAGE.
        //
        //   DÉFAUT COMBLÉ ICI : sans cette écriture, l'information « cet
        //   apprentissage repose sur des valeurs de secours » n'existait qu'en
        //   RAM. Après un redémarrage, `ia_poids_v3` ne contenait que des
        //   valeurs d'usine éventuellement modifiées par `clamp()`/`normaliser()`
        //   — donc indiscernables de vrais poids appris. La perte devenait
        //   invisible ET définitive.
        //
        //   On écrit UN DRAPEAU et ses motifs. Rien d'autre :
        //     • aucun poids, aucun seuil, aucune formule n'est modifié ;
        //     • le drapeau n'est LU par aucun calcul de l'IA ;
        //     • il sert uniquement à empêcher que l'état dégradé passe pour un
        //       état appris, y compris après redémarrage, sauvegarde ou
        //       restauration (les sauvegardes incluent les clés `ia_*`).
        //
        //   Aucune règle de récupération n'est appliquée automatiquement : les
        //   options restent à arbitrer. Ce champ rend seulement la situation
        //   observable et non contournable.
        await _ecrireOuSignaler(
          prefs,
          _santeApprentissageKey,
          json.encode(<String, dynamic>{
            'secours': _apprentissageSurDonneesDeSecours,
            'motifs': _motifsDonneesDeSecours,
            'nbMisesAJour': _poids.nbMisesAJour,
          }),
        );
        // ★ v9.0 : Sauvegarde des stats par label IA
        await _ecrireOuSignaler(prefs, _statsLabelsKey, json.encode(
            _statsLabels.map((k, v) => MapEntry(k, v.toJson()))));
      });

      // ★ B5c-P1 : une erreur réelle reste observable, exactement comme avant.
      //   Le message reprend la forme historique « IaMemoryService._save error: ».
      if (resultat == ResultatEcriture.echec && kDebugMode) {
        debugPrint('IaMemoryService._save error: $_derniereErreurEcriture');
      }
    } catch (e) {
      if (kDebugMode) debugPrint('IaMemoryService._save error: $e');
    }
  }

  // ── Enregistrement d'un pronostic avec scores par critère ──────────────────

  /// ★ A-3 — Résolution de la date RÉELLE de la course.
  ///
  /// DÉFAUT CORRIGÉ : `enregistrerPronostic()` écrivait
  /// `datePronostic: DateTime.now()`, c'est-à-dire la date du TÉLÉPHONE au
  /// moment de la validation du pari. Conséquences mesurées :
  ///   • un pari saisi la veille au soir était daté du lendemain ;
  ///   • le pronostic était archivé dans le shard du MAUVAIS mois
  ///     (`IaArchiveService._moisDe` dérive du `datePronostic`) ;
  ///   • une fois RÉSOLU, `_dateCalendrierEligible()` (l.706) le rangeait dans
  ///     le mois du téléphone et non dans celui de la course ;
  ///   • la fenêtre d'apprentissage 45/90 jours (`_apprendreReglesBase`)
  ///     sélectionnait une population fausse.
  ///
  /// CE QUE CETTE MÉTHODE FAIT : elle déduit la date de la COURSE, jamais du
  /// téléphone, à partir des deux seules sources de vérité disponibles :
  ///   1. `courseKey` — via `dateDepuisCourseKey()` (A-2, réutilisée telle
  ///      quelle : formats `ddMMyyyy` et ISO, suffixe toléré, validité
  ///      calendaire contrôlée par aller-retour) ;
  ///   2. `course.dateStr` — validé par `estDateCourseCalendaireValide()` (A-2).
  ///
  /// RÈGLE DE NON-INVENTION (impérative) : si les deux sources manquent, ou si
  /// elles se CONTREDISENT, la méthode retourne `null`. Aucune date de
  /// remplacement n'est jamais fabriquée — « ne rien écrire plutôt que de
  /// deviner ».
  ///
  /// L'HEURE RÉELLE est préservée dès que `dateStr` est valide (c'est lui qui
  /// alimente `heureDateTime`, zt_models.dart:815-833). Quand seule la
  /// `courseKey` porte la date, l'heure de départ n'est PAS connue de façon
  /// fiable : le pronostic est alors daté à minuit, ce qui place la journée
  /// correctement sans prétendre connaître une heure.
  ///
  /// ⚠️ Cette méthode ne modifie AUCUNE règle d'apprentissage : ni `_poids`,
  ///    ni `_seuils`, ni le gradient, ni le TOP 3, ni `analyseJourneeComplete`.
  ///    Elle ne change que la VALEUR d'un champ, pas les formules qui le lisent.
  static DateTime? _dateReelleDeLaCourse(String courseKey, ZtCourse course) {
    // ── Source 1 : la clé (autorité d'identité du pronostic) ────────────────
    final isoCle = dateDepuisCourseKey(courseKey); // 'YYYY-MM-DD' ou null

    // ── Source 2 : dateStr de la course (autorité de l'heure) ───────────────
    final ds = course.dateStr;
    final dsValide = estDateCourseCalendaireValide(ds);

    // Aucune des deux : on n'écrit rien plutôt que d'inventer.
    if (isoCle == null && !dsValide) return null;

    // Les deux présentes : elles doivent CONCORDER. Une contradiction est un
    // signal d'erreur amont, jamais une invitation à choisir arbitrairement.
    if (isoCle != null && dsValide) {
      final isoDs = '${ds.substring(4, 8)}-${ds.substring(2, 4)}-${ds.substring(0, 2)}';
      if (isoCle != isoDs) return null;
    }

    final iso = isoCle ??
        '${ds.substring(4, 8)}-${ds.substring(2, 4)}-${ds.substring(0, 2)}';
    final annee = int.parse(iso.substring(0, 4));
    final mois  = int.parse(iso.substring(5, 7));
    final jour  = int.parse(iso.substring(8, 10));

    // Heure réelle préservée uniquement si dateStr est la source retenue.
    if (dsValide) {
      final parts = course.heure.split(':');
      if (parts.length == 2) {
        final h = int.tryParse(parts[0]);
        final m = int.tryParse(parts[1]);
        if (h != null && h >= 0 && h <= 23 && m != null && m >= 0 && m <= 59) {
          return DateTime(annee, mois, jour, h, m);
        }
      }
    }

    // Date connue, heure inconnue : minuit — la journée est juste.
    return DateTime(annee, mois, jour);
  }

  Future<void> enregistrerPronostic({
    required String courseKey,
    required ZtCourse course,
    required List<ZtPartant> partantsClasses,
    Map<String, ScoresCriteres>? scoresCriteresMap,
    double? confiancePredite,
    String? typePariConseille,
  }) async {
    await _load();
    if (_pronostics.any((p) => p.courseKey == courseKey)) return;

    // ★ A-3 : la date vient de la COURSE, jamais du téléphone.
    //   Refus explicite si elle n'est pas déterminable sans invention.
    final dateReelle = _dateReelleDeLaCourse(courseKey, course);
    if (dateReelle == null) {
      if (kDebugMode) {
        debugPrint('[IaMemory][A-3] pronostic REFUSÉ — date de course '
            'indéterminable : $courseKey '
            '(dateStr="${course.dateStr}") — aucune date inventée');
      }
      return; // aucun calcul, aucune insertion, aucune écriture
    }

    final scores = <String, double>{};
    for (final p in partantsClasses) {
      scores[p.numero] = p.scoreIA;
    }

    // Calculer la variance des scores pour mesurer la clarté du champ
    double? variance;
    if (scores.length >= 3) {
      final values = scores.values.toList();
      final mean = values.reduce((a, b) => a + b) / values.length;
      final squaredDiffs = values.map((v) => (v - mean) * (v - mean));
      variance = squaredDiffs.reduce((a, b) => a + b) / values.length;
    }

    // Extraire le hippodrome depuis les partants si disponible
    final hippo = partantsClasses.isNotEmpty
        ? (partantsClasses.first.hippodromeActuel.isNotEmpty
            ? partantsClasses.first.hippodromeActuel
            : course.nom.split('—').last.trim())
        : '';

    // ★ v5 : Calculer tauxReussiteAuMoment (taux historique du type de pari au moment T)
    double? tauxR;
    if (typePariConseille != null && _precisionParType.containsKey(typePariConseille)) {
      tauxR = _precisionParType[typePariConseille]!.tauxReussite;
    }

    // ★ v5 : Calculer precisionIA synthèse des 3 indices
    double? precIA;
    if (confiancePredite != null) {
      final bestScore = scores.values.isEmpty ? 0.0 : scores.values.reduce((a, b) => a > b ? a : b);
      precIA = _poids.poidsIndices.calculerPrecision(
        scoreCriteres: bestScore,
        confianceIA:   confiancePredite,
        tauxReussite:  tauxR ?? 50.0, // 50% neutre si pas d'historique
      );
    }

    // ★ v9.6 : Récupérer le nom du cheval favori IA
    final favoriNum = scores.isEmpty ? null
        : scores.entries.reduce((a, b) => a.value > b.value ? a : b).key;
    final favoriPartant = favoriNum != null
        ? partantsClasses.where((p) => p.numero == favoriNum).firstOrNull
        : null;
    final favoriNom = favoriPartant?.nom;

    final pronostic = IaPronostic(
      courseKey: courseKey,
      nomCourse: course.nom.isNotEmpty ? course.nom : 'Course ${course.numCourse}',
      hippodrome: hippo,
      discipline: course.type,
      datePronostic: dateReelle,
      scoresIA: scores,
      scoresCriteres: scoresCriteresMap ?? {},
      varianceScores: variance,
      confiancePredite: confiancePredite,
      typePariConseille: typePariConseille,
      tauxReussiteAuMoment: tauxR,
      precisionIA: precIA,
      favoriIaNom: favoriNom,
      // ★ ARB-57 : l'effectif RÉGLEMENTAIRE est connu DÈS LA CRÉATION — le
      //   programme PMU est en main (`course` est un `ZtCourse`). Ne pas le
      //   consigner ici obligerait à retomber plus tard sur la borne
      //   inférieure, alors que la donnée exacte était disponible.
      nbInscrits: course.nombreDeclaresPartants,
      nbPartantsAnalyses: partantsClasses.isNotEmpty ? partantsClasses.length : null,
      versionFormule: kVersionFormuleCriteres,
      // ★ É10/§11 — LES PROBABILITÉS SONT CONSERVÉES DÈS LA CRÉATION DE LA
      //   FICHE, c'est-à-dire à l'INSTANT T0 de la décision.
      //
      //   • Aucun nouveau mécanisme de sauvegarde : la fiche est déjà écrite
      //     par `_save()`, la capture voyage avec elle.
      //   • Aucune nouvelle cadence : la capture n'a lieu QUE là où le
      //     pronostic est créé, comme aujourd'hui.
      //   • `null` si D4 ne participe pas (seuils inactifs) : il n'existe alors
      //     aucune probabilité à conserver, et on n'en fabrique pas.
      captureProbabilites: _capturerProbabilitesT0(
        course: course,
        typePari: typePariConseille,
        partantsClasses: partantsClasses,
      ),
    );

    _pronostics.insert(0, pronostic);
    // ★ C1-a / E1 : éviction sécurisée (archive AVANT retrait).
    _evincerAuDelaDeLaLimite();
    await _save();
    notifyListeners();
  }

  /// ★ É10/§11 — CAPTURE les probabilités publiées À L'INSTANT de la création
  /// de la fiche.
  ///
  /// ⚠️ Ce n'est PAS un calcul : la distribution, les probabilités par cheval
  ///    et la réussite complète viennent des modules déjà validés
  ///    (`probabilitesParCheval`, `reussiteCompleteDuPari`) alimentés par le
  ///    producteur unique `contexteD4PourCourse`. Ce helper ne fait que
  ///    choisir la SÉLECTION et transmettre.
  ///
  /// Rend `null` quand D4 ne participe pas : aucune probabilité n'existe alors,
  /// et l'on n'en fabrique pas.
  CaptureProbabilitesT0? _capturerProbabilitesT0({
    required ZtCourse course,
    required String? typePari,
    required List<ZtPartant> partantsClasses,
    List<double>? theta,
    TableCalibrationDecisionnelle? table,
  }) {
    //   Sans type de pari, il n'y a pas d'événement à mesurer : on ne capture
    //   pas une réussite « pour rien ».
    if (typePari == null || typePari.isEmpty) return null;

    //   La sélection effective est celle du CLASSEMENT IA réellement employé au
    //   moment de la création de la fiche — jamais un autre classement.
    final List<String> selection = <String>[
      for (final ZtPartant p in partantsClasses.take(
        regleNbNumerosPourTypePari(typePari),
      ))
        p.numero,
    ];

    return capturerProbabilitesT0(
      course: course,
      typePari: typePari,
      numerosSelection: selection,
      //   `theta` et `table` ne sont transmis QUE par le chemin du lot
      //   isolate, qui les a capturés avant `compute()` : ils décrivent
      //   l'état exact avec lequel le TYPE de ce pronostic a été décidé.
      //   `null` ⇒ la capture emploie l'état courant du service, comme la
      //   décision du fallback synchrone.
      theta: theta,
      table: table,
    );
  }

  // ── Enregistrement batch de pronostics (sans save intermédiaire) ─────────
  // Utilisé par DataRefreshService pour enregistrer tous les pronostics du
  // jour en une seule passe — un seul appel _save() à la fin.
  Future<void> enregistrerPronosticsBatch(
    List<Map<String, dynamic>> items, {
    int? generationAuDemarrage,
  }) async {
    await _load();

    // ══════════════════════════════════════════════════════════════════════
    //  ★ B5c-RDR-02 — REJET D'UN LOT CALCULÉ AVANT UN RESET COMPLET
    //
    //  `generationAuDemarrage` est capturée par l'appelant AVANT son calcul
    //  asynchrone (`compute()`). Si elle diffère de la génération courante,
    //  un reset complet a eu lieu entre-temps :
    //    • les scores du lot ont été établis avec des poids et des seuils qui
    //      ne sont plus ceux de la mémoire (l'isolate a reçu un payload
    //      d'avant le reset) ;
    //    • les pronostics correspondants viennent d'être effacés du disque.
    //  Enregistrer ce lot annulerait le reset.
    //
    //  Le rejet est TOTAL : aucune insertion RAM, aucun `_save()`, aucune
    //  éviction, aucune écriture d'archive. Rien n'est « rattrapé » : un lot
    //  périmé est jeté, comme le reset jette l'état qu'il visait.
    //
    //  Aucune règle IA n'est concernée : `enregistrerPronosticsBatch`
    //  n'apprend rien (ni `_apprendreParGradient`, ni
    //  `_mettreAJourCalibration`, ni `analyseJourneeComplete()`).
    //
    //  Le placement APRÈS `_load()` est volontaire : si `_load()` suspend et
    //  qu'un reset s'intercale pendant cette suspension, la comparaison a
    //  lieu à la reprise, sur la génération courante.
    //
    //  Rétro-compatibilité : les appelants qui ne fournissent pas le
    //  paramètre (`ia_performance_screen`, tests V4/V6/V7/V8/V9/V10/V11/V13/
    //  V15) conservent exactement le comportement d'origine — `null` ⇒
    //  aucun contrôle.
    //
    //  ⚠️ Le fallback de `DataRefreshService` ne fournit PAS ce paramètre, et
    //     c'est volontaire : il lit l'état IA et construit son lot sans aucun
    //     `await` intermédiaire (data_refresh_service.dart:766→814), donc son
    //     lot est toujours cohérent avec l'état courant. Lui passer la
    //     génération d'avant `compute()` ferait rejeter des pronostics
    //     pourtant calculés avec les bons poids.
    // ══════════════════════════════════════════════════════════════════════
    if (generationAuDemarrage != null &&
        generationAuDemarrage != _generationCache) {
      if (kDebugMode) {
        debugPrint('[IaMem] ⏭️ Lot de ${items.length} pronostic(s) écarté : '
            'calculé en génération $generationAuDemarrage, '
            'mémoire en génération $_generationCache (reset intervenu).');
      }
      return;
    }

    int nbAjoutes = 0;

    for (final item in items) {
      final courseKey        = item['courseKey'] as String;
      final course           = item['course'] as ZtCourse;
      final partantsClasses  = item['partantsClasses'] as List<ZtPartant>;
      final scoresCriteres   = item['scoresCriteres'] as Map<String, ScoresCriteres>;
      final confiance        = (item['confiance'] as num).toDouble();
      final typePariItem     = item['typePariConseille'] as String?;
      // ★ É10/§11 — LES PARAMÈTRES DE DÉCISION QUI ONT PRODUIT CE TYPE.
      //
      //  Le lot du chemin ISOLATE les transporte (θ V6 et table §8.4 capturés
      //  avant `compute()`), parce que le type a été décidé DANS l'isolate avec
      //  ces valeurs. La capture des probabilités doit employer les MÊMES :
      //  sans cela, la fiche porterait un type décidé avec un état θ/table et
      //  des probabilités produites par un autre — deux états d'un même instant.
      //
      //  Absents (fallback synchrone, appelants de test) ⇒ `null`, et la capture
      //  lit alors l'état COURANT du service. C'est exactement ce que fait le
      //  fallback, qui décide avec `deciderPari` sans θ ni table explicites.
      final Object? thetaItem     = item['thetaV6Json'];
      final Object? tableJsonItem = item['tableCalibrationJson'];
      final List<double>? thetaListeItem = thetaItem is List
          ? thetaItem.map((e) => (e as num).toDouble()).toList()
          : null;
      final TableCalibrationDecisionnelle? tableItem =
          tableJsonItem == null
              ? null
              : TableCalibrationDecisionnelle.depuisJsonComplet(tableJsonItem);

      // Anti-doublon
      if (_pronostics.any((p) => p.courseKey == courseKey)) continue;

      // ★ A3 (lot batch) — LA DATE VIENT DE LA COURSE, JAMAIS D'UNE SENTINELLE.
      //
      //  `enregistrerPronostic()` applique déjà A3 : `_dateReelleDeLaCourse()`
      //  → `null` ⇒ refus (aucun calcul, aucune insertion, aucune écriture).
      //  Le batch, lui, écrivait `course.heureDateTime`, qui vaut
      //  `DateTime(2000, 1, 1, h, m)` quand `dateStr` est absent
      //  (zt_models.dart:841). La purge à 90 jours de `_save()`
      //  (`_purgerVieuxPronostics()`, l.2681) détruisait alors la fiche DANS
      //  LE MÊME CYCLE, avant l'écriture : perte totale et silencieuse, même
      //  quand la `courseKey` portait une date exploitable.
      //
      //  On réutilise donc la FONCTION EXISTANTE `_dateReelleDeLaCourse()` —
      //  aucun second mécanisme de résolution n'est introduit. Le refus est
      //  LOCAL : seule la fiche concernée est écartée, les autres courses du
      //  même lot sont enregistrées normalement.
      //
      //  ⚠️ Aucune règle IA n'est touchée : ni `_poids`, ni `_seuils`, ni le
      //     gradient, ni le TOP 3, ni l'ELO.
      final dateReelle = _dateReelleDeLaCourse(courseKey, course);
      if (dateReelle == null) {
        if (kDebugMode) {
          debugPrint('[IaMemory][A-3] batch : pronostic REFUSÉ — date de '
              'course indéterminable : $courseKey '
              '(dateStr="${course.dateStr}") — aucune date inventée');
        }
        continue; // aucun calcul, aucune insertion, aucune écriture
      }

      // ★ A3 (heure) — LE JOUR VIENT DE LA SOURCE FIABLE, L'HEURE DE LA COURSE.
      //
      //  `course.heureDateTime` (zt_models.dart:827-846) est l'accesseur
      //  canonique du modèle : il lit `course.heure`, au format 'HH:mm'
      //  zéro-paddé produit par `zone_turf_service.dart:177-178`.
      //
      //  MESURÉ (hors production, test jetable supprimé depuis) :
      //    heure='14:15' dateStr=''         → 2000-01-01 14:15 → h=14 m=15
      //    heure='09:05' dateStr=''         → 2000-01-01 09:05 → h=9  m=5
      //    heure='14:15' dateStr='17112026' → 2026-11-17 14:15 → h=14 m=15
      //    heure=''      dateStr=''         → 2000-01-01 00:00 → h=0  m=0
      //    heure='?'     dateStr=''         → 2000-01-01 00:00 → h=0  m=0
      //  ⇒ La sentinelle 2000-01-01 n'affecte QUE la date, JAMAIS h / m.
      //
      //  On ne retient donc de `heureDateTime` que **h et m**, et le JOUR est
      //  pris EXCLUSIVEMENT sur `dateReelle` (clé ou `dateStr` concordants).
      //  Aucune sentinelle n'est écrite, aucune date de remplacement n'est
      //  inventée, et `_dateReelleDeLaCourse()` n'est pas modifiée.
      //
      //  Heure absente (`''`, `'?'`) ou illisible ⇒ `heureDateTime` vaut
      //  minuit : on retrouve `dateReelle` tel quel. Aucune heure inventée.
      final heureCourse = course.heureSurDateProgramme;
      final datePronostic = DateTime(
        dateReelle.year,
        dateReelle.month,
        dateReelle.day,
        heureCourse.hour,
        heureCourse.minute,
      );

      final scores = <String, double>{};
      for (final p in partantsClasses) {
        scores[p.numero] = p.scoreIA;
      }

      double? variance;
      if (scores.length >= 3) {
        final values = scores.values.toList();
        final mean = values.reduce((a, b) => a + b) / values.length;
        variance = values.map((v) => (v - mean) * (v - mean)).reduce((a, b) => a + b) / values.length;
      }

      final hippoB = partantsClasses.isNotEmpty
          ? (partantsClasses.first.hippodromeActuel.isNotEmpty
              ? partantsClasses.first.hippodromeActuel
              : '')
          : '';

      // ★ v5 : tauxReussiteAuMoment + precisionIA synthèse 3 indices
      double? tauxRB;
      if (typePariItem != null && _precisionParType.containsKey(typePariItem)) {
        tauxRB = _precisionParType[typePariItem]!.tauxReussite;
      }
      final bestScoreB = scores.values.isEmpty ? 0.0 : scores.values.reduce((a, b) => a > b ? a : b);
      final precIAB = _poids.poidsIndices.calculerPrecision(
        scoreCriteres: bestScoreB,
        confianceIA:   confiance,
        tauxReussite:  tauxRB ?? 50.0,
      );

      // ★ v9.6 : Nom du cheval favori IA
      final bFavoriNum = scores.isEmpty ? null
          : scores.entries.reduce((a, b) => a.value > b.value ? a : b).key;
      final bFavoriNom = bFavoriNum != null
          ? course.partants.where((p) => p.numero == bFavoriNum).firstOrNull?.nom
          : null;

      _pronostics.insert(0, IaPronostic(
        courseKey: courseKey,
        nomCourse: course.nom.isNotEmpty ? course.nom : 'Course ${course.numCourse}',
        hippodrome: hippoB,
        discipline: course.type,
        datePronostic: datePronostic, // ★ A3 : date de COURSE, jamais 2000-01-01
        scoresIA: scores,
        scoresCriteres: scoresCriteres,
        varianceScores: variance,
        confiancePredite: confiance,
        typePariConseille: typePariItem,
        tauxReussiteAuMoment: tauxRB,
        precisionIA: precIAB,
        favoriIaNom: bFavoriNom,
        // ★ ARB-57 : EFFECTIF RÉGLEMENTAIRE (nombre de DÉCLARÉS, non-partants
        //   inclus) lu au programme PMU. C'est lui qui détermine le nombre de
        //   places payées. La borne inférieure (`nbPartantsAnalyses`) n'est
        //   qu'un repli.
        nbInscrits: course.nombreDeclaresPartants,
        nbPartantsAnalyses: course.partants.isNotEmpty ? course.partants.length : null,
        // ★ ARB-A7 : marque de la version de formule ayant produit ces critères.
        versionFormule: kVersionFormuleCriteres,
        // ★ É10/§11 — LA CAPTURE EST PRISE À LA CRÉATION DE LA FICHE, AVEC LES
        //   PARAMÈTRES QUI ONT PRODUIT LE TYPE DE CE LOT.
        //   Chemin isolate ⇒ θ et table transportés (identiques à la décision).
        //   Chemin fallback ⇒ `null` ⇒ état courant du service, exactement ce
        //   que la décision du fallback a employé.
        captureProbabilites: _capturerProbabilitesT0(
          course: course,
          typePari: typePariItem,
          partantsClasses: partantsClasses,
          theta: thetaListeItem,
          table: tableItem,
        ),
      ));
      // ★ C1-a / E1 : éviction sécurisée (archive AVANT retrait).
      _evincerAuDelaDeLaLimite();
      nbAjoutes++;
    }

    if (nbAjoutes > 0) {
      await _save();       // un seul save pour toutes les courses
      notifyListeners();
    }
  }

  // ── Enregistrement du résultat réel ────────────────────────────────────────

  /// Invalide un pronostic existant (suite à DQ/retrait/blessure) et le
  /// remplace par un nouveau pronostic recalculé sans les chevaux hors course.
  ///
  /// Si le pronostic a déjà un résultat réel (`resultatsReels == true`),
  /// on NE recalcule PAS (la course est terminée, rien à faire).
  Future<void> invaliderEtRecalculer({
    required String courseKey,
    required ZtCourse course,
    required List<ZtPartant> partantsClasses,
    required Map<String, ScoresCriteres> scoresCriteres,
    required double confiance,
    String raisonInvalidation = '',
  }) async {
    // ★ B5c-RDR-04 — CAPTURE DE GÉNÉRATION AVANT LE PREMIER `await`.
    //
    // `_load()` peut suspendre (premier démarrage, ou après `recharger()`).
    // Pendant cette suspension, un reset complet peut s'exécuter ENTIÈREMENT :
    // il vide `_pronostics` (l.1553) et incrémente `_generationCache` (l.1493).
    // Sans capture préalable, la méthode ne saurait pas qu'un reset est
    // intervenu et écrirait un résultat calculé sur un état disparu.
    //
    // Aucune formule n'est concernée : on ne fait que noter une version.
    final generationAuDemarrage = _generationCache;
    await _load();

    final idx = _pronostics.indexWhere((p) => p.courseKey == courseKey);

    // Si le pronostic existe et a déjà un résultat → ne pas toucher
    if (idx >= 0 && _pronostics[idx].resultatsReels) {
      debugPrint('[IaMem] invaliderEtRecalculer: $courseKey a déjà un résultat réel — ignoré');
      return;
    }

    // Calculer les nouveaux scores
    final scores = <String, double>{};
    for (final p in partantsClasses) {
      scores[p.numero] = p.scoreIA;
    }

    double? variance;
    if (scores.length >= 3) {
      final values = scores.values.toList();
      final mean = values.reduce((a, b) => a + b) / values.length;
      variance = values.map((v) => (v - mean) * (v - mean))
                       .reduce((a, b) => a + b) / values.length;
    }

    final hippoI = partantsClasses.isNotEmpty
        ? (partantsClasses.first.hippodromeActuel.isNotEmpty
            ? partantsClasses.first.hippodromeActuel
            : (idx >= 0 ? _pronostics[idx].hippodrome : ''))
        : (idx >= 0 ? _pronostics[idx].hippodrome : '');

    // ★ v82 : récupérer le typePariConseille de l'ancien pronostic et le taux de réussite actuel
    final ancienTypePari = idx >= 0 ? _pronostics[idx].typePariConseille : null;
    double? tauxRInval;
    if (ancienTypePari != null && _precisionParType.containsKey(ancienTypePari)) {
      tauxRInval = _precisionParType[ancienTypePari]!.tauxReussite;
    }
    final bestScoreInval = scores.values.isEmpty ? 0.0 : scores.values.reduce((a, b) => a > b ? a : b);
    final precIAInval = _poids.poidsIndices.calculerPrecision(
      scoreCriteres: bestScoreInval,
      confianceIA:   confiance,
      tauxReussite:  tauxRInval ?? 50.0,
    );

    // ★ BLOC 3 / LOT 2 — §4 A47 — LA DATE DU PRONOSTIC N'EST JAMAIS UNE
    //   SENTINELLE.
    //
    //   DÉFAUT MESURÉ (contre-épreuve `bloc3_lot2_a47_date_pronostic_test`,
    //   A47-I1) : pour un pronostic ABSENT de la mémoire (`idx < 0`),
    //   `datePronostic` recevait `course.heureSurDateProgramme`, qui vaut
    //   `DateTime(2000,1,1,h,m)` quand `dateStr` est vide. [MESURÉ] avant
    //   correction : datePronostic = 2000-01-01 13:45 → `_purgerVieuxPronostics`
    //   le juge « > 90 jours sans résultat » et le SUPPRIME IMMÉDIATEMENT
    //   (`🧹 Purge : 1 pronostics supprimés`), avant même que la sauvegarde ne
    //   le rende visible. Une connaissance réelle était donc détruite par une
    //   date fabriquée.
    //
    //   CORRECTION : on réutilise le mécanisme EXISTANT de datation
    //   (`_dateReelleDeLaCourse`, A-3) — celui-là même qu'emploie
    //   `enregistrerPronostic` — et on applique la règle « ne rien écrire
    //   plutôt que d'inventer » : si la date n'est pas déterminable sans
    //   invention, le recalcul ne crée AUCUNE fiche. Aucune règle de purge ni
    //   de conservation n'est modifiée : `_maxPronosticsAge = 90` et
    //   `_maxPronostics = 600` restent intacts.
    //
    //   ORDRE DE RÉSOLUTION — `_dateReelleDeLaCourse()` (A-3) EST L'AUTORITÉ
    //   UNIQUE. Elle n'est PAS contournée, et aucune date n'est privilégiée
    //   arbitrairement quand deux sources se contredisent :
    //     1. `idx >= 0` : la date d'origine de la fiche est conservée telle
    //        quelle (un recalcul ne réécrit pas une date historique) ;
    //     2. `idx < 0` : `_dateReelleDeLaCourse(courseKey, course)` — la clé
    //        et le `dateStr` de la course doivent désigner LA MÊME COURSE.
    //        Une CONTRADICTION (ex. clé `..._01012026` et `dateStr` d'un autre
    //        jour) est un signal d'erreur amont : refus, jamais un choix
    //        arbitraire. Un départ légitime APRÈS MINUIT (`dateStr` du jour
    //        du programme, heure `00:xx`) n'est PAS une contradiction : le
    //        jour civil reste celui du programme, l'heure publiée est gardée
    //        (aujourd'hui `_dateReelleDeLaCourse` y retourne `DateTime(j,h,m)`) ;
    //     3. `null` (date impossible, ou contradiction) : aucune fiche créée.
    DateTime? datePronosticReel;
    if (idx >= 0) {
      // La date d'origine est conservée telle quelle.
      datePronosticReel = _pronostics[idx].datePronostic;
    } else {
      datePronosticReel = _dateReelleDeLaCourse(courseKey, course);
      if (datePronosticReel == null) {
        if (kDebugMode) {
          debugPrint('[IaMemory][A47] recalcul REFUSÉ — date de course '
              'indéterminable ou identité contradictoire : $courseKey '
              '(dateStr="${course.dateStr}") '
              '— aucune date inventée, aucune fiche créée');
        }
        return; // aucun calcul écrit, aucune insertion, aucune purge induite
      }
    }

    final nouveauPronostic = IaPronostic(
      courseKey: courseKey,
      nomCourse: course.nom.isNotEmpty ? course.nom : 'Course ${course.numCourse}',
      hippodrome: hippoI,
      discipline: course.type,
      datePronostic: datePronosticReel,
      scoresIA: scores,
      scoresCriteres: scoresCriteres,
      varianceScores: variance,
      confiancePredite: confiance,
      // ★ v82 : préserver les champs d'apprentissage (typePari inchangé, taux mis à jour)
      typePariConseille:    ancienTypePari,
      tauxReussiteAuMoment: tauxRInval,
      precisionIA:          precIAInval,
      // ★ fix : recalculer favoriIaNom depuis les nouveaux scores (invalider = recalcul complet)
      favoriIaNom: scores.isEmpty ? null
          : partantsClasses
              .where((p) => p.numero == scores.entries
                  .reduce((a, b) => a.value > b.value ? a : b).key)
              .firstOrNull?.nom,
      // ★ ARB-57 : ce recalcul RECONSTRUIT le pronostic. S'il n'y avait pas de
      //   pronostic antérieur, on lit l'effectif réglementaire au programme.
      //   S'il y en avait un, on PRÉSERVE celui déjà consigné — un recalcul de
      //   scores ne change pas le nombre de chevaux déclarés.
      nbInscrits: idx >= 0
          ? (_pronostics[idx].nbInscrits ?? course.nombreDeclaresPartants)
          : course.nombreDeclaresPartants,
      nbPartantsAnalyses: idx >= 0
          ? _pronostics[idx].nbPartantsAnalyses
          : (partantsClasses.isNotEmpty ? partantsClasses.length : null),
      // ★ ARB-A7 : ici les criteres sont REELLEMENT recalcules avec le code
      //   courant : la marque doit donc etre celle d'AUJOURD'HUI, pas l'ancienne.
      // La mesure antérieure à la course est immuable, y compris si absente.
      captureProbabilites: idx >= 0 ? _pronostics[idx].captureProbabilites : null,
      versionFormule: kVersionFormuleCriteres,
    );

    // ══════════════════════════════════════════════════════════════════════
    //  ★ B5c-RDR-04 — GARDE DE GÉNÉRATION SUR LA MUTATION RAM.
    //
    //  Même cause que R-DR-02 (`IaMemoryService`) et R-DR-05 (`EloService`) :
    //  un reset complet a pu s'exécuter pendant le calcul de cette méthode.
    //  Le disque est DÉJÀ protégé (`_save()` → `_ecrireProtege`, l.2082-2106 :
    //  contrôle 1, contrôle 2, registre + drain). Les mutations ci-dessous,
    //  elles, sont SYNCHRONES et ne l'étaient pas.
    //
    //  Sans cette garde, la mutation s'exécute APRÈS le vidage
    //  `_pronostics.clear()` du reset : le pronostic réapparaît en RAM alors
    //  que le disque est vide (mesuré V30-R04-C), puis le premier `_save()`
    //  légitime le persiste — la réinitialisation est DÉFINITIVEMENT ANNULÉE
    //  (mesuré V30-R04-D).
    //
    //  EMPLACEMENT — décidé en vérification préalable :
    //    • AVANT la mutation (`_pronostics[idx] = …` / `.insert(0, …)`) ;
    //    • AVANT `_evincerAuDelaDeLaLimite()` (l.2528), donc aucune éviction
    //      ni écriture `IaArchiveService` ne peut être déclenchée par un
    //      recalcul refusé (mesuré V30-R04-F) ;
    //    • APRÈS les calculs, qui sont PURS (aucun effet de bord sur
    //      `_pronostics`, `_poids`, `_seuils`) : les exécuter puis les jeter
    //      ne laisse aucune trace.
    //
    //  DEUX CONDITIONS, et non une seule :
    //    • `_resetEnCours`    → le reset n'a pas encore rendu la main ;
    //    • `generation != …`  → le reset est TERMINÉ mais le calcul est périmé.
    //  Chacune couvre un scénario distinct et mesuré (mutations M31/M32).
    //
    //  Aucun changement de signature : la méthode reste `Future<void>`.
    //  Le faux signalement de `DataRefreshService` (mesuré V30-R04-G) est
    //  DOCUMENTÉ et laissé intact — il relève d'un correctif séparé.
    // ══════════════════════════════════════════════════════════════════════
    if (_resetEnCours || generationAuDemarrage != _generationCache) {
      if (kDebugMode) {
        debugPrint('[IaMem] invaliderEtRecalculer: $courseKey — reset intervenu '
            '(génération $generationAuDemarrage→$_generationCache), '
            'mutation RAM annulée');
      }
      return;
    }

    if (idx >= 0) {
      _pronostics[idx] = nouveauPronostic;
      debugPrint('[IaMem] Pronostic mis à jour (invalidé+recalculé): $courseKey'
          '${raisonInvalidation.isNotEmpty ? " — $raisonInvalidation" : ""}');
    } else {
      _pronostics.insert(0, nouveauPronostic);
      // ★ C1-a / E1 : éviction sécurisée (archive AVANT retrait).
      _evincerAuDelaDeLaLimite();
      debugPrint('[IaMem] Nouveau pronostic créé (post-DQ): $courseKey');
    }

    await _save();
    notifyListeners();
  }

  /// ★ A7 — OPTION A : enregistre un résultat officiel.
  ///
  /// RETOUR : `true` UNIQUEMENT si cette course est passée de « non résolue »
  /// à « résolue » PAR CET APPEL, c'est-à-dire si la mutation
  /// `_pronostics[idx] = IaPronostic(...)` a effectivement eu lieu.
  ///
  /// `false` dans TOUS les autres cas :
  ///   • refus sur génération / reset (aucune écriture) ;
  ///   • traitement annulé par un reset survenu pendant `_load()` ;
  ///   • consignation en ARCHIVE SEULE (course évincée) : aucune réinjection,
  ///     donc aucun apprentissage, donc aucune mise à jour ELO ;
  ///   • résultat DÉJÀ connu (`p.resultatsReels == true`).
  ///
  /// ⚠️ PÉRIMÈTRE DE LA GARANTIE — le booléen signifie exactement
  ///    « résultat nouveau accepté par IaMemoryService ». Il ne garantit
  ///    AUCUNEMENT la persistance effective de l'ELO par l'appelant : l'ELO
  ///    est écrit par `EloService`, dont la sauvegarde peut échouer
  ///    silencieusement (limite R-d), et son appel reste non attendu côté
  ///    DataRefreshService (limite R-c).
  ///
  /// ⚠️ AUCUNE règle métier n'est modifiée par ce retour : ni les calculs,
  ///    ni les écritures, ni `_apprendreParGradient`, ni
  ///    `_apprendreParDiscipline`, ni `_mettreAJourCalibration`.
  ///    La signature `Future<void>` → `Future<bool>` reste compatible avec
  ///    les appelants qui ignorent la valeur (`await` sans affectation).
  Future<bool> enregistrerResultat({
    required String courseKey,
    required List<int> arriveeReelle,
    Map<String, double>? cotesPmuParNumero, // ★ v10.31
    int? generationAppelante,
    // ★ ARB-57 — EFFECTIF RÉGLEMENTAIRE (nombre de PARTICIPANTS DÉCLARÉS).
    //
    //  Ce n'est PAS le nombre de partants analysés : un non-partant est
    //  déclaré sans être partant, et il suffit d'un seul pour faire passer
    //  l'effectif de 7 à 8 — donc de 2 à 3 places payées.
    //
    //  Source authentique : `ResultatCourse.statutsPartants.length` ou
    //  `EntreeResultatOfficiel.statutsPartants.length` (mesuré : concordance
    //  exacte avec le `nParticipants` du programme PMU).
    //
    //  `null` ⇒ la borne inférieure (`nbPartantsAnalyses`) prend le relais,
    //  état explicitement dégradé. Optionnel : aucun appelant existant n'est
    //  contraint de le fournir.
    int? nbParticipantsDeclares,
    // ★ ARB-A6 bis — RACCORDEMENT EFFECTIF DU MODULE DES NON-PARTANTS.
    //
    //  Le module `non_partants_perimetre.dart` était développé, testé et
    //  appelé par PERSONNE (mesuré : zéro occurrence hors de son propre
    //  fichier). Il restait donc un module décoratif, exactement ce que la
    //  consigne interdit de laisser en l'état.
    //
    //  Ce paramètre transporte les STATUTS BRUTS officiels. `null` = source
    //  muette : on ne devine rien, le comportement reste celui d'avant.
    //
    //  ⚠️ Aucun non-partant n'est exclu ici : l'exclusion effective est
    //  gouvernée par `kArbA6bisActif`, qui reste `false`. Ce raccordement
    //  rend le module ATTEIGNABLE (donc auditable et activable), il ne change
    //  pas un seul dénominateur.
    Map<int, String>? statutsPartantsOfficiels,
  }) async {
    // ═══════════════════════════════════════════════════════════════════════
    //  ★ B5c-RDR-03 — GARDE DE GÉNÉRATION SUR L'ENREGISTREMENT DE RÉSULTAT.
    //
    //  DÉFAUT MESURÉ (avant correction) : `_recupererResultatsBatch` ATTEND
    //  `_fetchArriveeOfficielle(...)`, un appel RÉSEAU. Ce point de suspension
    //  n'est enregistré dans AUCUN registre de drainage : contrairement à
    //  `_save()`, il est invisible pour toutes les barrières. Un reset complet
    //  peut donc s'exécuter ENTIÈREMENT pendant l'attente réseau.
    //
    //  Sans cette garde, au retour du réseau la méthode :
    //    • écrit `_pronostics[idx]` → RAM repeuplée après le vidage du reset ;
    //    • appelle `_save()` → réécrit les clés effacées ;
    //    • appelle `_apprendreParGradient()` → MODIFIE `_poids` et `_seuils`
    //      à partir d'un état disparu : APPRENTISSAGE OBSOLÈTE NON AUTORISÉ.
    //
    //  La capture est faite ICI, en PREMIÈRE instruction et avant `_load()`
    //  (qui peut suspendre). Les DEUX contrôles sont nécessaires :
    //    • contrôle 1 : `_resetEnCours` — un reset est en cours, on n'écrit pas ;
    //    • contrôle 2 : génération différente — le reset est TERMINÉ mais le
    //      résultat est périmé.
    //
    //  `generationAppelante` permet à un appelant qui possède déjà SA propre
    //  capture (ex. `DataRefreshService`) de la transmettre, pour que l'appel
    //  soit refusé dès son ENGAGEMENT et pas seulement à l'arrivée du réseau.
    //
    //  ⚠️ AUCUNE règle métier n'est touchée : ni le calcul du score de
    //  performance, ni `_apprendreParGradient`, ni `_apprendreParDiscipline`,
    //  ni `_mettreAJourCalibration`. On conditionne l'appel, pas son contenu.
    //  Le paramètre est optionnel : tout appelant existant garde son
    //  comportement, la garde étant calculée sur la génération courante.
    // ═══════════════════════════════════════════════════════════════════════
    final generationAuDemarrage = generationAppelante ?? _generationCache;
    if (_resetEnCours || generationAuDemarrage != _generationCache) {
      if (kDebugMode) {
        debugPrint('[IaMem] ⏭️ enregistrerResultat $courseKey refusé : reset '
            '(génération $generationAuDemarrage→$_generationCache, '
            'resetEnCours=$_resetEnCours)');
      }
      return false; // ★ A7 : rien n'a été enregistré
    }
    await _load();

    final idx = _pronostics.indexWhere((p) => p.courseKey == courseKey);
    if (idx < 0) {
      // ★ A4-2 — la course a été évincée de la mémoire active (plafond 600).
      //   Le résultat officiel était jusqu'ici silencieusement perdu.
      //   Il est désormais consigné dans l'ARCHIVE SEULE.
      //   Aucune réinjection dans `_pronostics` : l'apprentissage n'est
      //   jamais déclenché depuis une donnée archivée.
      await _consignerResultatEnArchive(
        courseKey:         courseKey,
        arriveeReelle:     arriveeReelle,
        cotesPmuParNumero: cotesPmuParNumero,
        nbParticipantsDeclares: nbParticipantsDeclares,
      );
      // ★ A7 — OPTION A, ARBITRAGE §3 (validé) : une consignation
      //   ARCHIVE SEULE ne doit déclencher AUCUNE nouvelle mise à jour ELO.
      //   `false` conserve exactement le comportement actuel du chemin
      //   DataRefreshService, qui n'alimentait pas l'ELO depuis l'archive.
      return false;
    }

    final p = _pronostics[idx];
    if (p.resultatsReels) return false; // ★ A7 : résultat DÉJÀ connu

    // ═══════════════════════════════════════════════════════════════════════
    // ★ ARB-57 — RÉSULTAT INCOMPLET : ON N'APPREND PAS SUR UNE PREUVE PARTIELLE.
    //
    //  POURQUOI ICI, ET NULLE PART AILLEURS. Ce point est le SEUL endroit où un
    //  résultat exploitable devient un apprentissage : `_save()` puis
    //  `_apprendreParGradient` / `_apprendreParDiscipline` /
    //  `_mettreAJourCalibration` sont appelés plus bas, dans cette méthode.
    //  Garder ici, c'est garder TOUTES les voies à la fois (L0, arrivée
    //  directe, rafraîchissement, alertes) sans dupliquer la règle quatre fois.
    //
    //  CE QUI EST TESTÉ, ET RIEN DE PLUS. Deux situations, et deux seulement :
    //
    //    ① `estProvisoire` — le drapeau `arriveeDefinitive` vaut explicitement
    //       `false`. On SAIT quelque chose, et ce que l'on sait peut encore
    //       changer : un résultat officiellement provisoire ne peut pas fonder
    //       un apprentissage définitif. Motif `'arriveeProvisoire'`.
    //
    //    ② `porteDesRapports && !porteUneArrivee` — le dépôt officiel possède
    //       des rapports pour cette course mais AUCUNE arrivée exploitable.
    //       L'arrivée transmise par l'appelant n'est donc corroborée par aucune
    //       preuve conservée. Motif `'nonExploitable'`.
    //
    //  ⚠️ CE QUI N'EST DÉLIBÉRÉMENT PAS TESTÉ, ET POURQUOI.
    //
    //     • `!estExploitable` au sens général (donc l'ABSENCE de rapports) : le
    //       harnais officiel et le rejeu L0 enregistrent des arrivées sans
    //       publier de rapports, et l'apprentissage n'utilise aucun rapport
    //       (`enregistrerResultat` n'a aucun paramètre de la sorte). Bloquer
    //       sur cette absence annulerait des enregistrements LÉGITIMES — mesuré
    //       : 4 témoins ARB-A6 bis sont tombés au rouge sur cette version.
    //     • `estDefinitiveInconnue` seul (drapeau `null`) : c'est une ABSENCE
    //       D'INFORMATION, pas une preuve d'incomplétude. Le comportement
    //       historique — enregistrer — a été validé et ne doit pas changer sans
    //       décision explicite. On n'ajoute donc pas de refus non demandé.
    //
    //  ⚠️ AUCUNE INVERSION EN RÉUSSITE NI EN ÉCHEC. On n'écrit ni
    //     `resultatsReels`, ni rang, ni score, ni gain, ni `_save()`. On nomme
    //     la cause par `consignerResultatNonExploite` — exactement le mécanisme
    //     déjà utilisé pour les ex æquo — puis on rend `false` : « rien n'a été
    //     enregistré », ce que les appelants savent déjà interpréter.
    //
    //  ⚠️ SI LE DÉPÔT NE CONNAÎT PAS LA COURSE, RIEN N'EST BLOQUÉ. Une absence
    //     au dépôt n'est pas une preuve d'incomplétude : c'est une information
    //     qui manque, et elle ne doit pas inventer un refus. Le chemin existant
    //     est alors suivi à l'identique.
    // ═══════════════════════════════════════════════════════════════════════
    {
      final depot = ResultatOfficielRepository.instance;
      final EntreeResultatOfficiel? entree =
          depot.estCharge ? depot.entreePourCourseKey(courseKey) : null;
      if (entree != null) {
        final String? motifIncomplet = entree.estProvisoire
            ? 'arriveeProvisoire'
            : (entree.porteDesRapports && !entree.porteUneArrivee)
                ? 'nonExploitable'
                : null;
        if (motifIncomplet != null) {
          if (kDebugMode) {
            debugPrint('[IaMem] ⏸️ enregistrerResultat $courseKey REFUSÉ : '
                'résultat incomplet ($motifIncomplet) — aucun apprentissage');
          }
          await consignerResultatNonExploite(
            courseKey: courseKey,
            motif: motifIncomplet,
          );
          return false;
        }
      }
    }

    final topIA      = p.topNIA;
    final arriveeStr = arriveeReelle.map((n) => n.toString()).toList();

    final favori     = topIA.isNotEmpty ? topIA.first : null;
    final idxFavori  = favori != null ? arriveeStr.indexOf(favori) : -1;
    final rangFavori = idxFavori >= 0 ? idxFavori + 1 : null;

    final top3IA   = topIA.take(3).toSet();
    final top3Reel = arriveeStr.take(3).toSet();
    final nbTop3   = top3IA.intersection(top3Reel).length;

    final top5IA   = topIA.take(5).toSet();
    final top5Reel = arriveeStr.take(5).toSet();
    final nbTop5   = top5IA.intersection(top5Reel).length;

    // ★ v83 : pondération par taille du peloton
    // Un grand peloton (16+ partants) est plus difficile → bonus si IA réussit
    // Un petit peloton (≤5 partants) est plus facile → pas de bonus
    final nbPartants = arriveeStr.length.clamp(4, 20);
    final bonusPeloton = nbPartants >= 16 ? 1.15
        : nbPartants >= 12 ? 1.08
        : nbPartants >= 8  ? 1.03
        : 1.0; // peloton ≤7 : pas de bonus

    double scorePerfRaw = 0;
    if (rangFavori == 1) {
      scorePerfRaw += 40;
    } else if (rangFavori != null && rangFavori <= 3) {
      scorePerfRaw += 20;
    }
    else if (rangFavori != null && rangFavori <= 5) {
      scorePerfRaw += 10;
    }
    scorePerfRaw += nbTop3 * 15.0;
    scorePerfRaw += nbTop5 * 5.0;
    final scorePerf = (scorePerfRaw * bonusPeloton).clamp(0.0, 100.0);

    // ★ v82 : recalculer precisionIA avec les poids courants après résultat
    final bestScoreR = p.scoresIA.values.isEmpty ? 0.0 :
        p.scoresIA.values.reduce((a, b) => a > b ? a : b);
    final confR = p.confiancePredite ?? 65.0;
    final tauxMomentR = p.tauxReussiteAuMoment ?? 50.0;
    final precIAR = _poids.poidsIndices.calculerPrecision(
      scoreCriteres: bestScoreR,
      confianceIA:   confR,
      tauxReussite:  tauxMomentR,
    );

    // ★ v9.94 : générer le diagnostic par course au moment où le résultat est connu
    final diagCourse = _genererDiagnosticCourse(
      favoriNom:  p.favoriIaNom,
      rangFavori: rangFavori,
      nbTop3:     nbTop3,
      nbTop5:     nbTop5,
      scorePerf:  scorePerf,
      typePari:   p.typePariConseille,
    );

    // ── SECOND CONTRÔLE, juste avant la mutation RAM ────────────────────
    //  `_load()` ci-dessus peut avoir suspendu. On revérifie donc la
    //  génération AVANT `_pronostics[idx] = …`, exactement comme R-DR-04 le
    //  fait dans `invaliderEtRecalculer`. Ce point est placé APRÈS les calculs
    //  (purs : scorePerformance, precisionIA, diagnostic) et AVANT toute
    //  écriture, disque comprise.
    if (_resetEnCours || generationAuDemarrage != _generationCache) {
      if (kDebugMode) {
        debugPrint('[IaMem] ⏭️ enregistrerResultat $courseKey : reset survenu '
            'pendant `_load()` — résultat, sauvegarde et apprentissage annulés');
      }
      return false; // ★ A7 : traitement ANNULÉ, rien n'a été enregistré
    }

    _pronostics[idx] = IaPronostic(
      courseKey:              p.courseKey,
      nomCourse:              p.nomCourse,
      hippodrome:             p.hippodrome,
      discipline:             p.discipline,
      datePronostic:          p.datePronostic,
      scoresIA:               p.scoresIA,
      scoresCriteres:         p.scoresCriteres,
      varianceScores:         p.varianceScores,
      arriveeReelle:          arriveeReelle,
      dateResultat:           DateTime.now(),
      resultatsReels:         true,
      rangFavoriIaDansArrivee: rangFavori,
      nbTop3DansArriveeReelle: nbTop3,
      nbTop5DansArriveeReelle: nbTop5,
      scorePerformance:       scorePerf,
      confiancePredite:       p.confiancePredite,
      // ★ v80/v81 : préserver les champs d'apprentissage
      typePariConseille:      p.typePariConseille,
      tauxReussiteAuMoment:   p.tauxReussiteAuMoment,
      precisionIA:            precIAR,
      // ★ fix : préserver favoriIaNom (champ perdu avant ce fix)
      favoriIaNom:            p.favoriIaNom,
      // ★ v9.94 : diagnostic lisible par course
      diagnosticApprentissage: diagCourse,
      // ★ v10.31 : cotes PMU par numéro (merge avec existantes)
      coteFavoriPmu: cotesPmuParNumero != null && p.favoriIA != null
          ? (cotesPmuParNumero[p.favoriIA!] ?? p.coteFavoriPmu)
          : p.coteFavoriPmu,
      cotesPmuParNumero: cotesPmuParNumero ?? p.cotesPmuParNumero,
      // ★ ARB-57 : l'EFFECTIF RÉGLEMENTAIRE prime ; la borne inférieure n'est
      //   qu'un repli quand la source ne l'a pas fourni. On ne remplace pas
      //   une valeur authentique déjà conservée par une valeur plus grossière.
      nbInscrits: nbParticipantsDeclares ?? p.nbInscrits,
      nbPartantsAnalyses: p.nbPartantsAnalyses,
      // ★ ARB-A6 bis — ALIMENTATION EFFECTIVE DU STATUT OFFICIEL DU FAVORI.
      //
      //  DÉFAUT MESURÉ (avant ce raccordement) : `statutFavoriOfficiel` était
      //  DÉCLARÉ, PERSISTÉ (`sfo`), TRANSPORTÉ… et JAMAIS ÉCRIT. Aucune des
      //  quatre voies d'enregistrement ne le renseignait ; la garde
      //  `estNonPartantDuPronostic` ne pouvait donc jamais voir un non-partant,
      //  même activée. Le champ existait, son alimentation n'existait pas.
      //
      //  IDENTITÉ : on lit le statut du cheval désigné par `favoriIA`, et de
      //  LUI SEUL, dans les statuts officiels de CETTE course (`courseKey`).
      //  Aucun repli sur un autre cheval, aucune déduction depuis l'arrivée.
      //
      //  ⚠️ INFORMATION INCONNUE = INCONNUE. Un statut absent, une course
      //     inconnue du dépôt, un dépôt non chargé, un favori non identifié :
      //     tous rendent `statutOfficielDuCheval` → `null`, et le champ garde
      //     alors sa valeur antérieure (`?? p.statutFavoriOfficiel`). On
      //     n'écrit JAMAIS « PARTANT » par défaut : ce serait inventer une
      //     information officielle.
      statutFavoriOfficiel:
          statutOfficielDuCheval(courseKey, p.favoriIA) ?? p.statutFavoriOfficiel,
      // ★ ARB-57 — le motif éventuel d'une attente précédente est LEVÉ : la
      //   course vient d'être résolue, elle n'est plus « non exploitable ».
      //   Conserver un motif périmé ferait afficher une anomalie qui n'existe
      //   plus.
      motifResultatNonExploite: null,
      versionFormule: p.versionFormule,
    );

    await _save();
    // ★ §4 : V6 remplace le gradient global ET le par-discipline. Un seul
    //   mécanisme de production, pas deux : la coexistence est interdite.
    await _apprendreV6();
    await _mettreAJourCalibration();
    // ★ v9.95 : suppression de l'appel _mettreAJourPrecisionIA ici.
    // analyseJourneeComplete() est la source UNIQUE de mise à jour de
    // _precisionParType via _mettreAJourPrecisionIA (uniquement les
    // pronostics nouvellement résolus). Appeler ici causait un
    // double-comptage pour tous les types de paris (×2 dans historiqueComplet).
    notifyListeners();

    // ★ A7 — OPTION A : SEUL point de retour `true`. Il est atteint
    //   exclusivement après la mutation effective de `_pronostics[idx]`, la
    //   sauvegarde et les trois apprentissages. Aucune sortie anticipée ne
    //   peut passer par ici : les quatre autres retours sont plus haut et
    //   valent `false`.
    return true;
  }

  /// ★ A4-2 — Consigne un résultat officiel pour une course ABSENTE de la
  /// mémoire active (déjà évincée vers l'archive par le plafond 600).
  ///
  /// ⚠️ PÉRIMÈTRE STRICT :
  ///   • n'écrit JAMAIS dans `_pronostics` → aucune réinjection ;
  ///   • ne modifie NI `_poids`, NI `_seuils`, NI la calibration ;
  ///   • n'appelle NI `_apprendreParGradient`, NI `_apprendreParDiscipline`,
  ///     NI `_mettreAJourCalibration`, NI `_apprendreReglesBase`, NI `_save()` ;
  ///   • n'écrit QUE dans `IaArchiveService` ;
  ///   • ne modifie AUCUNE règle métier de réussite, Premium ou Gros Paris.
  ///
  /// Réutilise les méthodes EXISTANTES pour tout ce qui est factorisable :
  /// `_poids.poidsIndices.calculerPrecision` (comme `enregistrerResultat`)
  /// et `_genererDiagnosticCourse`. Le bloc de score de performance et la
  /// fusion des cotes sont recopiés à l'identique du chemin nominal : aucune
  /// factorisation n'est introduite, pour ne pas toucher à ce chemin.
  Future<void> _consignerResultatEnArchive({
    required String courseKey,
    required List<int> arriveeReelle,
    Map<String, double>? cotesPmuParNumero,
    int? nbParticipantsDeclares,
  }) async {
    final archive = IaArchiveService.instance;
    await archive.charger();

    final p = archive.versionRetenue(courseKey);
    // Rien à compléter : on n'invente ni la course, ni son pronostic.
    if (p == null) {
      if (kDebugMode) {
        debugPrint('[IaMem][A4-2] résultat IGNORÉ — $courseKey absente '
            'de la mémoire active ET de l\'archive (aucune invention)');
      }
      return;
    }
    // Déjà résolue : idempotence. Interdit toute rétrogradation.
    if (p.resultatsReels) return;

    final arriveeStr = arriveeReelle.map((n) => n.toString()).toList();
    final topIA      = p.topNIA;
    final favori     = topIA.isNotEmpty ? topIA.first : null;
    final idxFavori  = favori != null ? arriveeStr.indexOf(favori) : -1;
    final rangFavori = idxFavori >= 0 ? idxFavori + 1 : null;

    final top3IA   = topIA.take(3).toSet();
    final top3Reel = arriveeStr.take(3).toSet();
    final nbTop3   = top3IA.intersection(top3Reel).length;

    final top5IA   = topIA.take(5).toSet();
    final top5Reel = arriveeStr.take(5).toSet();
    final nbTop5   = top5IA.intersection(top5Reel).length;

    // ── Bloc recopié à l'identique du chemin nominal ──
    final nbPartants   = arriveeStr.length.clamp(4, 20);
    final bonusPeloton = nbPartants >= 16 ? 1.15
        : nbPartants >= 12 ? 1.08
        : nbPartants >= 8  ? 1.03
        : 1.0;

    double scorePerfRaw = 0;
    if (rangFavori == 1) {
      scorePerfRaw += 40;
    } else if (rangFavori != null && rangFavori <= 3) {
      scorePerfRaw += 20;
    } else if (rangFavori != null && rangFavori <= 5) {
      scorePerfRaw += 10;
    }
    scorePerfRaw += nbTop3 * 15.0;
    scorePerfRaw += nbTop5 * 5.0;
    final scorePerf = (scorePerfRaw * bonusPeloton).clamp(0.0, 100.0);

    // ── Réutilisation de la méthode existante ──
    //    Lecture SEULE de `_poids` : aucune mutation, aucun apprentissage.
    final bestScoreR  = p.scoresIA.values.isEmpty ? 0.0 :
        p.scoresIA.values.reduce((a, b) => a > b ? a : b);
    final confR       = p.confiancePredite ?? 65.0;
    final tauxMomentR = p.tauxReussiteAuMoment ?? 50.0;
    final precIAR = _poids.poidsIndices.calculerPrecision(
      scoreCriteres: bestScoreR,
      confianceIA:   confR,
      tauxReussite:  tauxMomentR,
    );

    // ── Réutilisation de la méthode existante ──
    final diagCourse = _genererDiagnosticCourse(
      favoriNom:  p.favoriIaNom,
      rangFavori: rangFavori,
      nbTop3:     nbTop3,
      nbTop5:     nbTop5,
      scorePerf:  scorePerf,
      typePari:   p.typePariConseille,
    );

    // ── Reconstruction ENTIÈRE, à l'identique du chemin nominal ──
    final IaPronostic complete = IaPronostic(
      courseKey:              p.courseKey,
      nomCourse:              p.nomCourse,
      hippodrome:             p.hippodrome,
      discipline:             p.discipline,
      datePronostic:          p.datePronostic,
      scoresIA:               p.scoresIA,
      scoresCriteres:         p.scoresCriteres,
      varianceScores:         p.varianceScores,
      arriveeReelle:          arriveeReelle,
      dateResultat:           DateTime.now(),
      resultatsReels:         true,
      rangFavoriIaDansArrivee: rangFavori,
      nbTop3DansArriveeReelle: nbTop3,
      nbTop5DansArriveeReelle: nbTop5,
      scorePerformance:       scorePerf,
      confiancePredite:       p.confiancePredite,
      typePariConseille:      p.typePariConseille,
      tauxReussiteAuMoment:   p.tauxReussiteAuMoment,
      precisionIA:            precIAR,
      favoriIaNom:            p.favoriIaNom,
      diagnosticApprentissage: diagCourse,
      coteFavoriPmu: cotesPmuParNumero != null && p.favoriIA != null
          ? (cotesPmuParNumero[p.favoriIA!] ?? p.coteFavoriPmu)
          : p.coteFavoriPmu,
      cotesPmuParNumero: cotesPmuParNumero ?? p.cotesPmuParNumero,
      // ★ ARB-57 : effectif réglementaire prioritaire, borne en repli.
      //   L'archive ne reçoit que ce que l'appelant a fourni : on ne
      //   reconstruit rien rétroactivement.
      nbInscrits: nbParticipantsDeclares ?? p.nbInscrits,
      nbPartantsAnalyses: p.nbPartantsAnalyses,
    );

    // ── Écriture ARCHIVE uniquement. L'archive dédoublonne par empreinte et
    //    n'accepte un remplacement que par autorité croissante : une version
    //    résolue ne peut donc pas être rétrogradée. ──
    archive.enregistrerEviction(complete, motif: ArchiveReason.eviction);
    await archive.persisterEnAttente();

    if (kDebugMode) {
      debugPrint('[IaMem][A4-2] résultat consigné dans l\'archive : '
          '$courseKey (rang=${IaArchiveService.rangDe(complete)}, '
          'nbVersions=${archive.nbVersions(courseKey)})');
    }
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  MOTEUR D'APPRENTISSAGE GLOBAL PAR GRADIENT
  //
  //  Principe : pour chaque critère, on mesure s'il discrimine correctement
  //  les chevaux bien classés des chevaux mal classés.
  //
  //  Score de discrimination d'un critère X :
  //    discrim(X) = moyenne_score_X(chevaux_top3_réel) 
  //               - moyenne_score_X(chevaux_hors_top3_réel)
  //
  //  Si discrim > 0 → le critère identifie bien les bons chevaux → augmenter
  //  Si discrim ≈ 0 → le critère ne distingue pas → maintenir/réduire
  //  Si discrim < 0 → le critère trompe l'IA → réduire fortement
  //
  //  Le delta appliqué est proportionnel à la discrimination mesurée.
  // ══════════════════════════════════════════════════════════════════════════

  // ══════════════════════════════════════════════════════════════════════════
  //  DIAGNOSTIC PAR COURSE (v9.94)
  //
  //  Génère un texte lisible décrivant la performance de l'IA sur une course
  //  donnée, stocké dans IaPronostic.diagnosticApprentissage.
  //
  //  Paramètres :
  //   • favoriNom    : nom du cheval favori IA
  //   • rangFavori   : rang réel du favori dans l'arrivée (null = absent)
  //   • nbTop3       : combien de chevaux top3 IA sont dans le top3 réel
  //   • nbTop5       : combien de chevaux top5 IA sont dans le top5 réel
  //   • scorePerf    : score de performance calculé (0–100)
  //   • typePari     : type de pari conseillé
  // ══════════════════════════════════════════════════════════════════════════
  String _genererDiagnosticCourse({
    required String? favoriNom,
    required int? rangFavori,
    required int nbTop3,
    required int nbTop5,
    required double scorePerf,
    required String? typePari,
  }) {
    final buf = StringBuffer();

    // Ligne 1 : résultat du favori IA
    if (favoriNom != null && favoriNom.isNotEmpty) {
      if (rangFavori == 1) {
        buf.writeln('✅ Favori IA $favoriNom → 1er ');
      } else if (rangFavori != null && rangFavori <= 3) {
        buf.writeln('🟡 Favori IA $favoriNom → $rangFavorième (placé)');
      } else if (rangFavori != null && rangFavori <= 5) {
        buf.writeln('🟠 Favori IA $favoriNom → $rangFavorième (hors podium)');
      } else {
        buf.writeln('❌ Favori IA $favoriNom → absent du top 5');
      }
    } else {
      buf.writeln('⚪ Favori IA indéterminé');
    }

    // Ligne 2 : précision du groupe top3 / top5
    buf.writeln('Top 3 IA dans arrivée : $nbTop3/3 — Top 5 : $nbTop5/5');

    // Ligne 3 : lecture du score global
    final labelScore = scorePerf >= 75 ? '🏆 Excellente' :
                       scorePerf >= 55 ? '👍 Bonne' :
                       scorePerf >= 35 ? '🟡 Moyenne' :
                       '❌ Faible';
    buf.writeln('Performance : $labelScore (${scorePerf.toStringAsFixed(0)}/100)');

    // Ligne 4 : type de pari et verdict
    if (typePari != null && typePari.isNotEmpty) {
      final gagne = rangFavori != null && rangFavori <= 3;
      final verdict = gagne ? 'potentiellement gagnant' : 'non gagnant';
      buf.write('Pari conseillé : $typePari → $verdict');
    }

    return buf.toString().trim();
  }

  // ★ v9.93 POINT 4 : Calcul du facteur journée atypique ──────────────────
  //
  // Retourne 1.0 (gradient normal) ou 0.3 (gradient réduit si journée aberrante).
  //
  // GARDE-FOUS stricts pour éviter le biais de rationalisation :
  //   • Seuil très élevé : > 85% d'échecs (favori IA non classé 1-3)
  //   • Minimum 8 courses analysées avec résultat
  //   • Maximum 2 journées atypiques par mois calendaire
  //   • Les résultats bruts ne sont JAMAIS modifiés
  //   • Log obligatoire dans le journal IA
  double _calculerFacteurJourneeAtypique(
      List<IaPronostic> pronosticsJour, DateTime now) {
    final resolus = pronosticsJour
        .where((p) => p.resultatsReels && p.rangFavoriIaDansArrivee != null)
        .toList();

    // Garde-fou 1 : minimum 8 courses résolues
    if (resolus.length < 8) return 1.0;

    // Calculer le taux d'échec (favori IA non dans le top 3)
    final nbEchecs = resolus.where((p) =>
        p.rangFavoriIaDansArrivee == null ||
        p.rangFavoriIaDansArrivee! > 3).length;
    final tauxEchec = nbEchecs / resolus.length;

    // Garde-fou 2 : seuil très élevé (85%)
    if (tauxEchec < 0.85) return 1.0;

    // Garde-fou 3 : max 2 journées atypiques par mois
    final moisKey = '${now.year}-${now.month}';
    final nbAtypiquesMonth = _poids.nbJourneesAtypiquesParMois[moisKey] ?? 0;
    if (nbAtypiquesMonth >= 2) {
      if (kDebugMode) {
        debugPrint(
          '[Atypique] Quota mois atteint ($nbAtypiquesMonth/2) — gradient normal');
      }
      return 1.0;
    }

    // Journée atypique confirmée — log + incrément compteur
    final pct = (tauxEchec * 100).toStringAsFixed(0);
    if (kDebugMode) {
      debugPrint(
        '[Atypique] ⚠️ Journée aberrante détectée : $pct% d\'échecs '
        'sur ${resolus.length} courses — gradient ×0.3');
    }

    // Compteur mensuel dédié (champ propre depuis la suppression de
    // `dernierGradient` : ce compteur n'a jamais été un gradient).
    _poids.nbJourneesAtypiquesParMois[moisKey] = nbAtypiquesMonth + 1;

    // Journaliser l'événement dans le journal IA
    _journal.add(JournalEntree(
      date:               now,
      nomCourse:          'Journée ${now.day}/${now.month}/${now.year}',
      discipline:         'Toutes',
      nbCoursesAnalysees: resolus.length,
      diagnostic:         '⚠️ Journée atypique détectée : $pct% d\'échecs '
                          'sur ${resolus.length} courses (seuil 85%). '
                          'Gradient réduit à ×0.3 — résultats conservés intacts.',
      avant:              _poids.snapshotPoids(),
      apres:              _poids.snapshotPoids(),
      scorePerf:          (1.0 - tauxEchec) * 100,
      methode:            'journee_atypique',
    ));

    return 0.3; // Gradient fortement réduit mais pas annulé
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  ★ §4 — APPRENTISSAGE V6 : LOGIT CONDITIONNEL PÉNALISÉ
  //
  //  REMPLACE `_apprendreParGradient` (gradient heuristique) et
  //  `_apprendreParDiscipline` (poids par discipline). Les deux méthodes
  //  anciennes restent dans le fichier, NON APPELÉES, pour que la lecture du
  //  code historique reste possible sans ambiguïté : ce qui précède n'est plus
  //  la production.
  //
  //  MODÈLE
  //    θ̂ = argmax Σ_ courses [θ·x_g − ln Σ_j exp(θ·x_j)] − ½(θ−θ₀)ᵀ(P₀+ρI)(θ−θ₀)
  //    x = notes/10 ; ρ = 1e-2 ; θ₀ = a priori d'initialisation (voir
  //    `kThetaInitialV6`), P₀ = 0 sur une installation neuve.
  //
  //  DOUBLE COMPTAGE INTERDIT (§3.4). La vraisemblance porte sur la fenêtre
  //  courante ; l'a priori porte θ₀ et P₀, qui ne contiennent AUCUNE
  //  observation du corpus. La fenêtre est de `_maxPronostics` courses (600),
  //  déjà protégée. Un état séquentiel de type Laplace serait l'autre option
  //  valide ; la mesure a tranché pour le cumulatif sur fenêtre (§3.4).
  //
  //  CE QUI EST PRÉSERVÉ, ET NE DOIT PAS ÊTRE TOUCHÉ ICI :
  //    • TOP3 learning — mécanisme distinct, non modifié ;
  //    • mise à jour ELO — service distinct, non modifié ;
  //    • historiques, calendrier IA, tickets Mes Paris — non modifiés ;
  //    • moteurs financiers officiels — non modifiés.
  // ══════════════════════════════════════════════════════════════════════════

  /// Ordre canonique des 19 critères pour V6. Il est l'IDENTITÉ du vecteur
  /// `x` : le changer invalide θ et P₀ persistés. `kClesOrdonnees` (modèles)
  /// porte le même ordre ; on le réutilise pour qu'il n'existe pas deux listes.
  static List<String> get criteresV6 =>
      List<String>.from(IaPoidsAdaptatifs.kClesOrdonnees);

  /// Résultat de la dernière estimation V6, pour la traçabilité (Laboratoire,
  /// Statistiques IA, Diagnostics). `null` tant qu'aucune estimation n'a eu
  /// lieu depuis le démarrage.
  ResultatV6? _derniereEstimationV6;
  ResultatV6? get derniereEstimationV6 => _derniereEstimationV6;

  /// ★ §6.2 — ÉTAT DE LA DERNIÈRE LECTURE D'ARCHIVE faite pour V6.
  ///
  /// `null` = aucune lecture d'archive n'a encore eu lieu dans cette session.
  /// Sinon, il porte l'état CONSTATÉ (`lisible` / `absent` / `inaccessible` /
  /// `corrompu`) et le compte des entrées illisibles.
  ///
  /// ── POURQUOI CE CHAMP EXISTE ────────────────────────────────────────────
  /// Le repli sur les 600 courses de la mémoire de travail n'est légitime que
  /// sur un état qui le justifie. Encore faut-il pouvoir le VÉRIFIER. Sans ce
  /// champ, « θ a été estimé sur 600 courses » ne dit pas s'il s'agit d'une
  /// application neuve (normal) ou d'une archive devenue illisible (panne).
  /// C'est cette confusion que la consigne §6.2 interdit nommément.
  ///
  /// ⚠️ N'INFLUENCE AUCUN CALCUL : c'est un état de diagnostic, en lecture.
  LectureArchiveAvecResultat? _derniereLectureArchiveV6;
  LectureArchiveAvecResultat? get derniereLectureArchiveV6 =>
      _derniereLectureArchiveV6;

  /// ★ §6.2 — un historique a-t-il DÉJÀ été archivé sur cette installation ?
  /// Voir `_marqueurArchiveV6Key`. `false` = application neuve : une archive
  /// illisible n'y est pas une perte, c'est une absence.
  bool _archiveDejaAlimentee = false;
  bool get archiveDejaAlimentee => _archiveDejaAlimentee;

  /// ★ §6.3 — une estimation V6 est-elle en cours ? Interdit les exécutions
  /// concurrentes (deux points d'entrée rapprochés, un même θ).
  bool _v6EnCours = false;

  /// ★ §6.3 — date de la dernière réestimation V6 RÉUSSIE, ou `null` si aucune
  /// n'a encore abouti. Base de la cadence hebdomadaire.
  DateTime? _derniereReestimationV6;
  DateTime? get derniereReestimationV6 => _derniereReestimationV6;

  /// ★ §6.3 — la cadence autorise-t-elle une réestimation maintenant ?
  /// Exposé en lecture pour le diagnostic et les tests. N'écrit rien.
  bool get reestimationV6Due =>
      _derniereReestimationV6 == null ||
      DateTime.now().difference(_derniereReestimationV6!) >=
          kCadenceReestimationV6;

  /// ★ §6.3 — ÉCRIT la date de dernière réestimation réussie (mémoire + disque).
  ///
  /// Appelée UNIQUEMENT après une estimation menée à son terme. Un échec ne
  /// l'écrit pas : la réestimation sera rejouée à la prochaine occasion.
  // La date de cadence est dans le même enregistrement que θ.
  // L'ancienne clé reste un miroir de compatibilité pour les sauvegardes.

  /// ★ §6.3 — force la cadence (tests UNIQUEMENT) : rend la réestimation due.
  @visibleForTesting
  void forcerCadenceV6PourTest() {
    _derniereReestimationV6 = null;
  }

  /// Pose le marqueur (idempotent, sans effet si déjà posé).
  Future<void> _marquerArchiveAlimentee() async {
    if (_archiveDejaAlimentee) return;
    _archiveDejaAlimentee = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      await _ecrireBoolOuLeve(prefs, _marqueurArchiveV6Key, true);
    } catch (e) {
      // Un échec d'écriture du marqueur ne doit rien bloquer : le pire cas est
      // de ne pas pouvoir distinguer une perte d'une absence au prochain
      // démarrage, jamais de fausser un calcul.
      if (kDebugMode) debugPrint('[V6] marqueur d\'archive non persisté : $e');
    }
  }

  /// Coefficients V6 persistés (19 valeurs, ordre [criteresV6]).
  /// `null` = installation neuve : le premier apprentissage les produira.
  // Un seul a priori pour le classement, le calcul décisionnel et le reset.
  // defaut() reste disponible pour la table historique (somme 1,26).
  static Map<String, double> projectionV6(List<double>? theta) {
    final cles = criteresV6;
    final valeurs = theta ?? [for (final k in cles) kThetaInitialV6[k]!];
    if (valeurs.length != cles.length || valeurs.any((v) => !v.isFinite)) {
      throw ArgumentError('Vecteur V6 invalide');
    }
    final w = poidsPositifsNormalises(valeurs);
    return IaPoidsAdaptatifs.projeter({
      for (int i = 0; i < cles.length; i++) cles[i]: w[i],
    });
  }

  static IaPoidsAdaptatifs poidsInitiauxV6() =>
      IaPoidsAdaptatifs.depuisEtatV6(projectionV6(null));

  // ═════════════════════════════════════════════════════════════════════════
  //  ★ LOT 22/12/2026 — RÉSOLUTION DE L'ÉTAT EFFECTIF À LA LECTURE
  //
  //  ARBITRAGE DÉFINITIF. Deux grandeurs doivent rester DISTINCTES :
  //
  //    · la table BRUTE HISTORIQUE `IaPoidsAdaptatifs.defaut()` (Σ = 1,26) —
  //      c'est une DONNÉE conservée, lisible, jamais altérée. Elle reste la
  //      référence des épreuves qui vérifient son contrat (E1, E3) et le
  //      témoin de compatibilité des sauvegardes anciennes ;
  //    · les PONDÉRATIONS EFFECTIVES servies au moteur — projection V6,
  //      Σ = 1,00 (ou poids réellement appris, s'il y en a).
  //
  //  `[MESURÉ]` — Un blob de poids VIERGE écrit au format brut (Σ = 1,26)
  //  était servi TEL QUEL comme pondération de calcul. Preuve chiffrée, sur
  //  une course à 10 partants, données identiques :
  //      blob brut Σ = 1,26  → classement [1, 10, 2, 3, 5, 4, 6, 7, 8, 9]
  //      installation neuve  → classement [1, 2, 3, 4, 5, 6, 10, 7, 8, 9]
  //  Le classement CHANGE : la grandeur servie n'était donc pas la même. La
  //  reconnaissance élargie dans `_reconcilierEtatV6` a dû être ANNULÉE, car
  //  elle faisait tomber E1 et E3 (le harnais sème volontairement la table
  //  brute et sa garde « Σ doit valoir 1,26 au chargement » est un contrôle
  //  anti-faux-négatif : migrer au chargement rendait invisible ce qu'il
  //  venait de semer).
  //
  //  La résolution se fait donc À LA LECTURE, et NON par une migration
  //  physique sur disque : `_poids` conserve exactement ce qui a été lu. Rien
  //  n'est réécrit, aucune clé n'est ajoutée, la table brute historique est
  //  intacte, et les poids réellement appris ne sont jamais touchés (la
  //  reconnaissance exige `nbMisesAJour == 0` ET l'égalité exacte à 1e-12 sur
  //  les 19 critères : une table apprise ou personnalisée ne peut pas
  //  correspondre).
  // ═════════════════════════════════════════════════════════════════════════

  /// Les 19 pondérations EFFECTIVES servies au moteur, pour une discipline.
  ///
  /// C'est l'ACCÈS PARTAGÉ UNIQUE : le moteur, la simulation, le diagnostic et
  /// les tests lisent tous celui-ci. Il n'existe donc pas deux réponses — une
  /// pour les tests et une pour la production.
  ///
  /// Résolution appliquée :
  ///   • un ancien état initial VIERGE formellement reconnu (Σ = 1,26 brut, ou
  ///     Σ = 1,00 déjà projeté, avec `nbMisesAJour == 0`) ⇒ `poidsInitiauxV6()`,
  ///     c'est-à-dire la projection V6 — EXACTEMENT ce qu'une installation
  ///     neuve sert aujourd'hui ;
  ///   • tout autre état — poids réellement appris, table personnalisée — est
  ///     servi SANS aucune altération.
  ///
  /// Aucune normalisation indistincte : la reconnaissance est EXACTE (1e-12)
  /// sur les 19 critères, et gardée par `nbMisesAJour == 0`. Aucune écriture.
  Map<String, double> poidsEffectifsServis(String discipline) =>
      poidsEffectifsServisPour(_poids, discipline);

  /// MÊME accès, pour une table fournie explicitement (`poidsOverride`).
  ///
  /// Le moteur accepte une table injectée (tests, outils de contrôle). Elle
  /// passe par la MÊME résolution : c'est ce qui garantit qu'il n'existe pas
  /// une réponse « de test » et une réponse « de production ».
  static Map<String, double> poidsEffectifsServisPour(
      IaPoidsAdaptatifs poids, [String discipline = '']) {
    final List<String> cles = criteresV6;
    final IaPoidsAdaptatifs source =
        estEtatInitialVierge(poids) ? poidsInitiauxV6() : poids;
    return <String, double>{
      for (final String k in cles) k: source.getPoids(k),
    };
  }

  /// Vrai si [poids] est un état initial VIERGE historiquement reconnu.
  ///
  /// Contrôle PUR : ne mute rien, n'écrit rien. Trois références, parce que
  /// trois écritures historiques coexistent dans les sauvegardes :
  ///   · `defaut()`    — table BRUTE (Σ = 1,26) ;
  ///   · `effectif()`  — table d'usine projetée (Σ = 1,00) ;
  ///   · `poidsInitiauxV6()` — projection V6, état neuf actuel (Σ = 1,00).
  ///
  /// Exige `nbMisesAJour == 0` ET l'égalité EXACTE (1e-12) sur les 19
  /// critères : un poids réellement appris, une table personnalisée ou un
  /// état ambigu ne peuvent pas correspondre, et sont donc servis tels quels.
  static bool estEtatInitialVierge(IaPoidsAdaptatifs poids) {
    if (poids.nbMisesAJour != 0) return false;
    final List<IaPoidsAdaptatifs> vierges = <IaPoidsAdaptatifs>[
      IaPoidsAdaptatifs.defaut(), // brute historique, Σ = 1,26
      IaPoidsAdaptatifs.effectif(), // usine projetée, Σ = 1,00
      poidsInitiauxV6(), // projection V6, état neuf actuel
    ];
    return vierges.any((IaPoidsAdaptatifs r) => criteresV6.every(
        (String k) => (poids.getPoids(k) - r.getPoids(k)).abs() <= 1e-12));
  }

  // Ce compteur invalide un calcul démarré avant un reset ou une restauration.
  int _revisionEtatV6 = 0;
  bool _resetPoidsEnCours = false;
  Future<void>? _finPublicationV6;
  List<double>? _thetaV6;
  List<double>? get thetaV6 => _thetaV6 == null ? null : List<double>.from(_thetaV6!);

  /// Écart-types V6 persistés (19 valeurs ; `null` pour un critère constant).
  List<double?>? _ecartTypeV6;
  List<double?>? get ecartTypeV6 =>
      _ecartTypeV6 == null ? null : List<double>.from(_ecartTypeV6!);

  /// A priori d'initialisation V6 — θ₀ de `derives_v6/03_v6_theta.json`,
  /// estimé sur le corpus X1 admissible avec les notes `constance` corrigées
  /// V-M3 (17 538 notes corrigées sur 56 381, écart moyen −12,3461 pt).
  ///
  /// ⚠️ Ces valeurs sont sur l'ÉCHELLE DES NOTES/10, pas sur celle des poids.
  /// La conversion vers les poids passe OBLIGATOIREMENT par
  /// `poidsPositifsNormalises` puis `IaPoidsAdaptatifs.projeter` : appliquer
  /// θ comme des poids donnerait une somme de 0,516 et 19 bornes violées.
  static const Map<String, double> kThetaInitialV6 = <String, double>{
    'forme': 0.004651, 'gains': 0.013618, 'record': 0.022173,
    'cote': 0.336812, 'constance': 0.022957, 'victoires': 0.040977,
    'discipline': -0.012816, 'distSpec': -0.003694, 'jockey': 0.008623,
    'repos': 0.034547, 'hippo': -0.011593,
    'entraineur': 0.0,   // constant à 50 sur 100 % : non estimable
    'elo': 0.226791, 'terrain': 0.009232, 'divergence': 0.131703,
    'poidsRel': -0.005533, 'progression': 0.224784,
    'mouvCote': 0.0,     // constant à 50 sur 100 % : non estimable
    'placeDepart': 0.170670,
  };

  /// Critères dont la note est constante sur les deux corpus mesurés
  /// (23 165 + 33 216 partants) : variance infinie, coefficient non estimable.
  /// Ils reçoivent leur plancher par projection, jamais une valeur inventée.
  static const List<String> kCriteresConstantesV6 = <String>[
    'entraineur',
    'mouvCote',
  ];

  /// Sérialise θ V6. Rend `null` s'il n'y a rien à écrire — on n'écrit jamais
  /// un θ nul pour « faire propre » : un blob absent est une information
  /// exacte (« aucune estimation »), un blob vide serait un mensonge.
  // L'enveloppe conserve les champs V1 lus par l'ancienne application.
  // Les 19 poids projetés sont confrontés à θ lors de la restauration.
  void _reconcilierEtatV6(String? texte) {
    final theta = _thetaV6;
    if (theta == null || texte == null) {
      if (texte != null && texte.isNotEmpty) {
        _derniereReestimationV6 = null;
        _derniereErreurEcriture = const FormatException('Vecteur V6 illisible');
      }
      // Ne pas confondre une table historique éditée avec le défaut d'usine.
      // Seul le défaut reconnu sans apprentissage est migré en mémoire.
      //
      // ★ LOT 22/12/2026 — LIMITE DE LA MIGRATION, MESURÉE ET VOLONTAIRE.
      //   La reconnaissance porte sur la SEULE `effectif()` (table d'usine
      //   projetée, Σ = 1,00). Un blob VIERGE écrit depuis `defaut()`
      //   (table brute, Σ = 1,26) n'est donc PAS migré ici, et c'est
      //   nécessaire : `[MESURÉ]` un élargissement de cette reconnaissance à
      //   `defaut()` a fait ÉCHOUER deux tests de non-régression —
      //   `apprentissage_gel_degel_test.dart` E1 et E3, dont la garde
      //   « au chargement, Σ doit valoir 1,26 telle qu'écrite (poids non
      //   projetés) » est un contrôle anti-faux-négatif du harnais. En
      //   migrant au chargement, on rendait invisible la table brute que le
      //   harnais venait justement de semer. La frontière sauvegardé/nouveau
      //   est du ressort du COORDONNATEUR de resynchronisation
      //   (`_verifierPoidsIa`, qui reconnaît les trois états vierges
      //   historiques), pas de `_load()`.
      //   La comparaison reste EXACTE (1e-12) sur les 19 critères et exige
      //   `nbMisesAJour == 0` : un poids réellement appris, une table
      //   personnalisée ou un état ambigu ne peuvent pas correspondre.
      if (_poids.nbMisesAJour == 0 && _blobPoidsFautif == null) {
        final usine = IaPoidsAdaptatifs.effectif();
        if (criteresV6.every((k) =>
            (_poids.getPoids(k) - usine.getPoids(k)).abs() <= 1e-12)) {
          _poids = IaPoidsAdaptatifs.depuisEtatV6(projectionV6(null), base: _poids);
        }
      }
      return;
    }
    try {
      final j = jsonDecode(texte) as Map<String, dynamic>;
      final poids = projectionV6(theta);
      int? compte;
      DateTime? date;
      if (j.containsKey('etatV6')) {
        final Map<String, dynamic> etat = j['etatV6'] as Map<String, dynamic>;
        final table = etat['poids'] as Map<String, dynamic>;
        compte = etat['compteur'] as int;
        date = DateTime.parse(etat['cadence'] as String);
        if (etat['schema'] != 1 || compte < 1 ||
            j['date'] != etat['cadence'] || table.length != poids.length ||
            !poids.entries.every((e) => table[e.key] is num &&
               ((table[e.key] as num).toDouble() - e.value).abs() <= 1e-12)) {
          throw const FormatException('État V6 incohérent');
        }
      }
      _poids = IaPoidsAdaptatifs.depuisEtatV6(poids, base: _poids, compteur: compte);
      if (date != null) _derniereReestimationV6 = date;
    } catch (e) {
      _thetaV6 = null;
      _ecartTypeV6 = null;
      _derniereReestimationV6 = null;
      _poids = IaPoidsAdaptatifs.depuisEtatV6(projectionV6(null), base: _poids);
      _derniereErreurEcriture = e;
      debugPrint('[V6] instantané refusé, repli sur la référence : $e');
    }
  }

  // Point de publication unique. La clé θ contient aussi les poids, le
  // compteur et la date. Les miroirs peuvent être reconstruits après coupure.
  Future<bool> _publierEtatV6(ResultatV6 estimation,
      Map<String, double> poids, DateTime quand, int revision) async {
    if (_resetEnCours || _resetPoidsEnCours || revision != _revisionEtatV6) {
      return false;
    }
    final String date = quand.toIso8601String();
    final String texte = jsonEncode({
      'version': 1, 'date': date, 'criteres': criteresV6,
      'theta': estimation.theta,
      'ecartType': [for (final v in estimation.ecartType) v.isFinite ? v : null],
      'penalisation': estimation.penalisation, 'echelle': 10.0,
      'etatV6': {'schema': 1, 'poids': poids,
        'compteur': _poids.nbMisesAJour + 1, 'cadence': date},
    });
    final fin = Completer<void>();
    _finPublicationV6 = fin.future;
    try {
      final issue = await _ecrireProtege((prefs) async {
        if (revision != _revisionEtatV6) throw StateError('Génération V6 expirée');
        final avant = prefs.getString(_thetaV6Key);
        try {
          final ok = await prefs.setString(_thetaV6Key, texte);
          await prefs.reload();
          if (!ok || prefs.getString(_thetaV6Key) != texte) {
            throw StateError('Instantané V6 non confirmé');
          }
        } catch (_) {
          // Un refus peut avoir modifié le cache local. N'écraser aucune
          // version que nous n'avons pas produite, notamment après restauration.
          await prefs.reload();
          if (revision == _revisionEtatV6 && prefs.getString(_thetaV6Key) == texte) {
            final retour = avant == null ? await prefs.remove(_thetaV6Key)
                : await prefs.setString(_thetaV6Key, avant);
            await prefs.reload();
            if (!retour || prefs.getString(_thetaV6Key) != avant) {
              throw StateError('Récupération du précédent V6 non confirmée');
            }
          }
          rethrow;
        }
        if (_resetEnCours || revision != _revisionEtatV6) {
          throw StateError('Réinitialisation pendant la publication V6');
        }
        // Un défaut du miroir ne change pas la validité de l'instantané.
        try {
          if (!await prefs.setString(_derniereReestimationV6Key, date)) {
            throw StateError('Date miroir V6 refusée');
          }
        } catch (e) {
          _derniereErreurEcriture = e;
          debugPrint('[V6] miroir de cadence à resynchroniser : $e');
        }
      });
      return issue == ResultatEcriture.ecrite && !_resetEnCours &&
          !_resetPoidsEnCours && revision == _revisionEtatV6;
    } finally {
      _finPublicationV6 = null;
      fin.complete();
    }
  }

  void _decoderThetaV6(String? blob) {
    if (blob == null || blob.isEmpty) return;
    try {
      final dynamic j = json.decode(blob);
      if (j is! Map<String, dynamic>) return;
      final List<String> criteres =
          (j['criteres'] as List<dynamic>? ?? const <dynamic>[])
              .map((dynamic e) => '$e')
              .toList();
      // L'ordre des critères est l'IDENTITÉ du vecteur : s'il a changé, θ est
      // inutilisable. On refuse plutôt que de permuter des coefficients.
      final List<String> attendus = criteresV6;
      if (criteres.length != attendus.length) return;
      for (int i = 0; i < attendus.length; i++) {
        if (criteres[i] != attendus[i]) return;
      }
      final List<dynamic> th = j['theta'] as List<dynamic>? ?? const <dynamic>[];
      if (th.length != attendus.length) return;
      final valeurs = <double>[for (final dynamic v in th) (v as num).toDouble()];
      if (valeurs.any((v) => !v.isFinite)) return;
      if (j.containsKey('etatV6') &&
          (j['version'] != 1 || j['echelle'] != 10 ||
           valeurs.every((v) => v <= 0))) {
        return;
      }
      _thetaV6 = valeurs;
      final List<dynamic> et =
          j['ecartType'] as List<dynamic>? ?? const <dynamic>[];
      if (et.length == attendus.length) {
        _ecartTypeV6 = <double?>[
          for (final dynamic v in et) v == null ? null : (v as num).toDouble(),
        ];
      }
    } catch (e) {
      debugPrint('[V6] θ persisté illisible ($e) — retour à l\'a priori.');
      _thetaV6 = null;
      _ecartTypeV6 = null;
    }
  }

  /// Limites de conservation, exposées EN LECTURE SEULE pour que les tests
  /// puissent vérifier le contrat sans dupliquer les constantes. Aucune
  /// écriture, aucun effet de bord.
  static int get maxPronosticsPourTest => _maxPronostics;
  static int get maxPronosticsAgePourTest => _maxPronosticsAge;

  /// Remet l'instance à zéro pour simuler un redémarrage (tests uniquement).
  /// N'écrit RIEN sur le disque : seul l'état RAM de la session est rendu
  /// indisponible, ce qui est exactement ce que fait un arrêt de l'application.
  void resetPourTest() {
    _loaded = false;
    _loadCompleter = null;
    _pronostics.clear();
    _journal.clear();
    _thetaV6 = null;
    _ecartTypeV6 = null;
    _derniereEstimationV6 = null;
    // ★ §6.3 : la date de réestimation et le marqueur d'archive sont des états
    //   de PERSISTANCE (relus au chargement). `resetPourTest` simule un
    //   redémarrage : on les remet donc à zéro ici, exactement comme ils le
    //   seraient dans une instance neuve qui n'a pas encore chargé.
    _derniereReestimationV6 = null;
    _archiveDejaAlimentee = false;
    _derniereLectureArchiveV6 = null;
    _v6EnCours = false;
    // ★ MANDAT 23/12 (suite) — UNE RELANCE PERD AUSSI LES STATISTIQUES EN RAM.
    //
    //   DÉFAUT MESURÉ : ces deux champs survivaient à `resetPourTest()`, qui
    //   est censé simuler un redémarrage. Conséquence mesurée : le témoin de
    //   persistance V1 du fichier `mandat2312_ventilation_persistante_test`
    //   PASSAIT alors que le défaut existait — parce que la ventilation par
    //   producteur (`_statsTypesParSource`) restait en RAM et ne venait
    //   jamais du disque. La simulation masquait précisément le défaut à
    //   prouver.
    //
    //   Aucune règle métier n'est touchée : on ne fait ici que rendre la
    //   simulation FIDÈLE. Ce que le vrai redémarrage perd, la simulation le
    //   perd aussi.
    _statsTypes.clear();
    _statsTypesParSource.clear();
    // ★ MANDAT 23/12 — COMME UN VRAI REDÉMARRAGE : les compteurs d'ordre de la
    //   paire ventilation/agrégat sont un état de PROCESSUS, pas de disque.
    //   Un redémarrage les perd ; la simulation doit les perdre aussi, sinon
    //   un numéro de séquence d'avant « survivrait » à la relance et
    //   bloquerait des écritures légitimes.
    _compteurSequenceStats = 0;
    _derniereSequenceAppliquee.clear();
    _generationStatsAppliquee = 0;
    _paireStatsDivergente = false;
    _agregatReconciliationEchouee = false;
    // ★★ MANDAT 23/12 (suite) — §4.3 : comme un vrai redémarrage, aucune source
    //    autoritaire n'est établie avant la prochaine relecture.
    _statsDepuisVentilationValide = false;
    // ★ MANDAT 23/12 (suite) — comme un vrai redémarrage : la file de
    //   sérialisation est un état de PROCESSUS. Les travaux EN ATTENTE sont
    //   abandonnés en libérant leurs appelants (sinon leurs `Completer`
    //   resteraient sans réponse — exactement le blocage de 10 minutes déjà
    //   corrigé), le travail EN VOL n'est pas touché, et la génération est
    //   incrémentée pour qu'il ne rouvre pas la file de la session suivante.
    _abandonnerFilePaireStats();
    _paireStatsEnCours = false;
    _generationFilePaireStats++;
  }

  /// Clé d'identité d'une observation V6. Deux pronostics de même course ET
  /// même date sont la MÊME observation : la clé sert à interdire tout
  /// double comptage entre la fenêtre mémoire et l'archive permanente.
  static String _cleObservationV6(IaPronostic p) =>
      '${p.courseKey}|${p.datePronostic.toIso8601String().substring(0, 10)}';

  /// Apprentissage V6. Remplace l'appel au gradient et au par-discipline.
  ///
  /// [facteurAtypique] : conservé pour compatibilité d'appel. V6 n'a pas besoin
  /// d'amortir un pas d'apprentissage — la pénalisation ρ et la concavité
  /// stricte garantissent un optimum unique, et une journée aberrante tire θ
  /// proportionnellement à son poids dans la vraisemblance. Le facteur n'est
  /// donc PLUS appliqué au calcul ; il est seulement journalisé quand il vaut
  /// autre chose que 1,0, pour que l'information ne soit pas perdue.
  Future<void> _apprendreV6({double facteurAtypique = 1.0}) async {
    // ═══════════════════════════════════════════════════════════════════════
    //  ★ §6.3 (16/12/2026) — PORTE DE CADENCE HEBDOMADAIRE.
    //
    //  ── LE DÉFAUT ─────────────────────────────────────────────────────────
    //  `_apprendreV6` a TROIS points d'entrée (enregistrerResultat,
    //  analyseJourneeComplete, annulerJourneeAtypique) et pouvait donc être
    //  appelée à chaque course — plusieurs fois par jour. La cadence validée
    //  (§5) est HEBDOMADAIRE. Une réestimation à chaque course n'est pas une
    //  cadence : c'est une absence de cadence.
    //
    //  ── LA GARDE, ET SON PÉRIMÈTRE EXACT ───────────────────────────────────
    //  La porte est placée ICI, en tête de méthode, donc elle couvre les TROIS
    //  points d'entrée à la fois. Elle ne porte QUE sur la réestimation
    //  ordinaire des pondérations : l'acquisition des résultats, la mise à jour
    //  des pronostics, les statistiques, l'ELO et les gains ne passent pas par
    //  cette méthode et ne sont JAMAIS retardés (exigence explicite §6.3).
    //
    //  ── CONCURRENCE ────────────────────────────────────────────────────────
    //  Un appel pendant qu'une estimation est en cours est IGNORÉ (`_v6EnCours`).
    //  Sans cela, deux points d'entrée rapprochés (une journée à plusieurs
    //  courses) lanceraient deux Newton concurrents sur le même `_thetaV6`.
    //
    //  ── REPRISE APRÈS INTERRUPTION ────────────────────────────────────────
    //  La date n'est écrite qu'APRÈS une estimation menée à son terme. Si
    //  l'application est tuée en pleine estimation, la date reste celle de la
    //  dernière réussite : la réestimation est simplement rejouée.
    // ═══════════════════════════════════════════════════════════════════════
    if (_v6EnCours) {
      if (kDebugMode) {
        debugPrint('[V6] ⏭️ réestimation ignorée : une estimation est déjà en cours.');
      }
      return;
    }
    final DateTime maintenant = DateTime.now();
    final DateTime? derniere = _derniereReestimationV6;
    if (derniere != null && maintenant.difference(derniere) < kCadenceReestimationV6) {
      if (kDebugMode) {
        final int reste = kCadenceReestimationV6.inHours -
            maintenant.difference(derniere).inHours;
        debugPrint('[V6] ⏭️ cadence hebdomadaire : dernière réestimation '
            '${derniere.toIso8601String()} — prochaine dans ~$reste h.');
      }
      return;
    }

    // Le verrou est posé AVANT toute suspension : deux points d'entrée
    // rapprochés ne peuvent pas lancer deux Newton concurrents sur le même θ.
    // `finally` garantit qu'il est TOUJOURS rendu, même sur exception.
    _v6EnCours = true;
    try {
      await _apprendreV6Corps(facteurAtypique: facteurAtypique);
    } finally {
      _v6EnCours = false;
    }
  }

  /// Corps de l'apprentissage V6 — appelé UNIQUEMENT par [_apprendreV6], sous
  /// le verrou `_v6EnCours` et après la porte de cadence. Ne pas appeler
  /// directement : la cadence et la non-concurrence seraient contournées.
  Future<void> _apprendreV6Corps({double facteurAtypique = 1.0}) async {
    if (_resetEnCours || _resetPoidsEnCours) return;
    final int revision = _revisionEtatV6;
    final List<IaPronostic> avecResultat =
        pronosticsAvecResultat.where((IaPronostic p) => p.scoresCriteres.isNotEmpty).toList();

    // Fenêtre de travail : `_maxPronostics` courses maximum (600), les plus
    // récentes. C'est la MÊME borne que la mémoire de travail protégée : V6 ne
    // l'élargit pas et ne la réduit pas.
    //
    // ★ §6.2 (16/12/2026) — DÉFAUT CORRIGÉ : plus de filtre d'ÂGE ici.
    //
    //   Le code appliquait `age <= _maxPronosticsAge` (90 j) à des pronostics
    //   RÉSOLUS. Or `_maxPronosticsAge` gouverne la purge des pronostics SANS
    //   RÉSULTAT (`_purgerVieuxPronostics` : `if (p.resultatsReels) return
    //   false;`) : un pronostic résolu n'est JAMAIS purgé par l'âge, il ne sort
    //   de la mémoire que par la borne de 600 (`_evincerAuDelaDeLaLimite`).
    //   Appliquer ici la borne de 90 j créait donc une SECONDE limite de durée,
    //   invisible et silencieuse, sur le corpus d'apprentissage.
    //
    //   La consigne §6.2 exige l'inverse, nommément : « Assurez-vous que
    //   l'apprentissage cumule effectivement toutes les observations
    //   historiques admissibles, SANS LIMITE DE DURÉE. »
    //
    //   Après correction, la fenêtre est exactement : les observations résolues
    //   de la mémoire de travail, triées par date décroissante, bornées à 600.
    //   La seule borne de durée qui subsiste est celle, légitime, de la
    //   mémoire de travail elle-même — et l'archive prend le relais au-delà.
    final DateTime maintenant = DateTime.now();
    final List<IaPronostic> recents = <IaPronostic>[...avecResultat]
      ..sort((IaPronostic a, IaPronostic b) => b.datePronostic.compareTo(a.datePronostic));
    final List<IaPronostic> fenetre =
        recents.length > _maxPronostics ? recents.sublist(0, _maxPronostics) : recents;

    // ★ §3.7 — HISTORIQUE PERMANENT POUR LA RÉESTIMATION CUMULATIVE.
    //
    //  Les 3 040 octets de θ/P₀ ne remplacent PAS les observations : une
    //  réestimation cumulative exige les notes ET les arrivées. La mémoire de
    //  travail est bornée à `_maxPronostics` (600) et les entrées sans
    //  résultat sont purgées à `_maxPronosticsAge` (90 j) — mais RIEN n'est
    //  perdu : chaque éviction/troncature est sécurisée dans l'archive
    //  (`IaArchiveService.enregistrerEviction`), qui conserve `scoresCriteres`
    //  et `arriveeReelle`. On relit donc cet historique pour que la
    //  vraisemblance ne porte pas seulement sur les 600 dernières courses.
    //
    //  GARDE-FOUS DU RACHAT :
    //   • une course déjà présente dans la fenêtre n'est JAMAIS réinjectée :
    //     la clé (`courseKey` + `datePronostic`) est mémorisée dans un Set, ce
    //     qui rend le double comptage structurellement impossible ;
    //   • l'archive n'est qu'une SOURCE D'OBSERVATIONS, jamais un a priori :
    //     P₀ reste nul, donc aucune observation n'entre deux fois ;
    //   • ★ §6.2 : un échec de lecture d'archive ne bloque pas l'apprentissage,
    //     MAIS IL N'EST PLUS SILENCIEUX — voir `_derniereLectureArchiveV6`.
    final List<IaPronostic> historique = <IaPronostic>[...fenetre];
    final Set<String> dejaVues = <String>{
      for (final IaPronostic p in fenetre) _cleObservationV6(p),
    };
    int archiveAjoutees = 0;
    String? archiveErreur;
    LectureArchiveAvecResultat? lectureArchive;

    // ★ §6.2 — ON LIT L'ÉTAT, PAS SEULEMENT LA LISTE.
    //
    //   Avant : `versionsArchiveesAvecResultat()` rendait une `List` nue, vide
    //   aussi bien pour une installation neuve que pour une archive illisible.
    //   L'apprentissage retombait alors sur les 600 courses de la mémoire de
    //   travail SANS QUE RIEN NE LE SIGNALE — dégradation mesurée à +0,014443
    //   de log-loss (IC [+0,010311 ; +0,018581]).
    //
    //   Maintenant : l'état constaté est conservé dans `_derniereLectureArchiveV6`
    //   (lisible par le diagnostic et l'écran Méthodologie) et le repli
    //   devient une DÉCISION EXPLICITE, prise ci-dessous.
    try {
      lectureArchive = await IaArchiveService.instance.lireArchiveesAvecResultat();
      for (final IaPronostic p in lectureArchive.pronostics) {
        if (p.scoresCriteres.isEmpty) continue;
        if ((p.arriveeReelle ?? const <int>[]).isEmpty) continue;
        final String cle = _cleObservationV6(p);
        if (dejaVues.contains(cle)) continue; // JAMAIS deux fois
        dejaVues.add(cle);
        historique.add(p);
        archiveAjoutees++;
      }
    } catch (e) {
      archiveErreur = '$e';
    }
    _derniereLectureArchiveV6 = lectureArchive;

    // ═══════════════════════════════════════════════════════════════════════
    //  ★ §6.2 — PRÉSERVER LE DERNIER ÉTAT VALIDE.
    //
    //  TROIS SITUATIONS, ET TROIS DÉCISIONS DIFFÉRENTES — c'est tout l'objet de
    //  la consigne : « Ne confondez pas une application neuve disposant
    //  naturellement de moins de 600 courses avec une application ayant perdu
    //  l'accès à une partie de son historique. »
    //
    //   1. INSTALLATION NEUVE (`absent`) — moins de courses, c'est NORMAL.
    //      Aucune anomalie. On apprend ce qu'on peut : c'est le chemin ordinaire
    //      d'une application qui démarre. Rien n'est tracé comme panne.
    //
    //   2. HISTORIQUE COMPROMIS (`inaccessible` / `corrompu`) — le dossier
    //      existe et on n'a pas pu (ou pas su) le lire. Le corpus que l'on
    //      croit « complet » ne l'est PAS. On refuse donc d'écrire un θ calculé
    //      sur un corpus tronqué : `_thetaV6` et les poids RESTENT au dernier
    //      état valide, et l'anomalie est tracée dans le journal V6.
    //      C'est « l'écrasement d'un état V6 valide par un apprentissage
    //      incomplet » que la consigne interdit.
    //
    //   3. LECTURE INCOMPLÈTE (`lisible` mais `entreesIllisibles > 0`) — la
    //      consultation a abouti, mais une partie du contenu n'a pas pu être
    //      décodée. On N'ARRÊTE PAS l'apprentissage (le corpus lu est valide),
    //      mais l'incomplétude est tracée : le diagnostic ne doit pas annoncer
    //      un corpus complet.
    //
    //  ⚠️ Limite assumée : ce refus d'apprendre ne concerne QUE la réestimation
    //     ordinaire des pondérations. L'acquisition des résultats, la mise à
    //     jour des statistiques et l'ELO ne passent pas par ici et ne sont
    //     jamais retardés par cette garde.
    // ═══════════════════════════════════════════════════════════════════════
    // ⚠️ LA GARDE N'EST PAS « archive illisible » — CE SERAIT TROP GROS.
    //
    //  MESURÉ (16/12/2026, `flutter test test/services/v6_production_test.dart`) :
    //  dans un environnement où `path_provider` n'est pas enregistré (tests
    //  unitaires, tout premier démarrage sur une plateforme non initialisée),
    //  `_dossierArchives()` lève et la consultation rend `inaccessible`. Une
    //  garde fondée sur le seul état aurait alors bloqué TOUT apprentissage,
    //  y compris sur une application qui n'a JAMAIS archivé quoi que ce soit —
    //  c'est-à-dire une application neuve.
    //
    //  Le critère juste est donc : « une archive a-t-elle déjà existé ? ».
    //  Elle est prouvée par un marqueur PERSISTANT posé au premier archivage
    //  effectif (`_marqueurArchiveV6Key`). Trois cas, et trois décisions :
    //
    //    · marqueur ABSENT  → rien n'a jamais été archivé. Qu'une archive soit
    //      `absent` OU `inaccessible` ne change rien : il n'y a rien à perdre.
    //      On apprend. Aucune anomalie.
    //    · marqueur PRÉSENT + lecture compromise → un historique EXISTAIT et on
    //      ne le lit plus. Le corpus serait tronqué sans le dire : on REFUSE la
    //      réestimation et on conserve le dernier état valide.
    //    · marqueur PRÉSENT + lecture aboutie → chemin normal.
    final bool historiqueCompromis =
        (lectureArchive?.historiqueCompromis ?? false) && _archiveDejaAlimentee;
    if (historiqueCompromis) {
      final String motif = 'archive ${lectureArchive!.etat.name}'
          '${lectureArchive.details == null ? '' : ' (${lectureArchive.details})'}';
      debugPrint('[V6] ⚠️ §6.2 — réestimation REFUSÉE : historique compromis '
          '— $motif. Dernier état V6 valide CONSERVÉ '
          '(${_thetaV6 == null ? 'aucun θ appris' : 'θ ${_thetaV6!.length} coeff.'}).');
      // Tracé dans le journal : la trace survit au redémarrage, contrairement
      // à un simple `debugPrint`.
      _journal.insert(
        0,
        JournalEntree(
          date: maintenant,
          nomCourse: 'Réestimation V6 refusée',
          discipline: '',
          nbCoursesAnalysees: fenetre.length,
          diagnostic: '⚠️ Apprentissage V6 NON exécuté — historique compromis : '
              '$motif. Le corpus lu (${fenetre.length} courses en mémoire, '
              '$archiveAjoutees de l\'archive) est INCOMPLET. '
              'Dernier état valide conservé : '
              '${_thetaV6 == null ? 'aucun θ appris (a priori)' : 'θ appris conservé'}.',
          avant: <String, double>{
            for (final String c in criteresV6) c: _poids.getPoids(c),
          },
          apres: <String, double>{
            for (final String c in criteresV6) c: _poids.getPoids(c),
          },
          scorePerf: fenetre.isEmpty
              ? 0.0
              : fenetre
                      .map((IaPronostic p) => p.scorePerformance ?? 0)
                      .fold<double>(0.0, (double a, double b) => a + b) /
                  fenetre.length,
          methode: 'v6_refus_historique',
        ),
      );
      if (_journal.length > _maxJournal) _journal.removeLast();
      await _save();
      return;
    }

    if (historique.length < 3) {
      // Signal insuffisant : aucune estimation. On ne fabrique pas de θ.
      if (kDebugMode) {
        debugPrint('[V6] Poids inchangés — ${historique.length} courses '
            'exploitables (< 3).'
            '${archiveErreur == null ? '' : ' Archive illisible : $archiveErreur'}');
      }
      return;
    }
    if (kDebugMode) {
      debugPrint('[V6] corpus = ${fenetre.length} en mémoire '
          '+ $archiveAjoutees de l\'archive = ${historique.length} courses'
          '${archiveErreur == null ? '' : ' (archive en échec : $archiveErreur)'}'
          '${lectureArchive == null ? '' : ' [archive: ${lectureArchive.etat.name}'
              '${lectureArchive.lectureIncomplete ? ', ${lectureArchive.entreesIllisibles} entrées illisibles' : ''}]'}');
    }

    // ── construction du corpus V6 ────────────────────────────────────────────
    final List<String> criteres = criteresV6;
    final List<List<List<double>>> notes = <List<List<double>>>[];
    final List<int> gagnants = <int>[];
    for (final IaPronostic p in historique) {
      final List<int> arrivee = p.arriveeReelle ?? const <int>[];
      if (arrivee.isEmpty) continue;
      final List<String> numeros = p.scoresCriteres.keys.toList()..sort();
      if (numeros.length < 2) continue;
      // le gagnant doit figurer parmi les partants analysés
      final int idxGagnant = numeros.indexOf(arrivee.first.toString());
      if (idxGagnant < 0) continue;
      final List<List<double>> course = <List<double>>[];
      for (final String num in numeros) {
        final ScoresCriteres sc = p.scoresCriteres[num]!;
        course.add(<double>[
          for (final String c in criteres) sc.valeurPourCritere(c),
        ]);
      }
      notes.add(course);
      gagnants.add(idxGagnant);
    }

    if (notes.length < 3) {
      if (kDebugMode) {
        debugPrint('[V6] Poids inchangés — ${notes.length} courses avec '
            'gagnant identifié (< 3). Aucun θ fabriqué.');
      }
      return;
    }

    // ── a priori : θ₀ initial, P₀ = 0 (aucune observation dans l'a priori) ──
    final List<double> theta0 = <double>[
      for (final String c in criteres) kThetaInitialV6[c] ?? 0.0,
    ];
    // Sur une installation déjà apprise, on repart du θ persisté : c'est un
    // point de départ, PAS un a priori informatif — P₀ reste nul, donc aucune
    // observation passée n'est comptée deux fois.
    final List<double> depart = _thetaV6 != null && _thetaV6!.length == criteres.length
        ? List<double>.from(_thetaV6!)
        : theta0;

    final Map<String, double> poidsAvant = <String, double>{
      for (final String c in criteres) c: _poids.getPoids(c),
    };

    final ResultatV6 res;
    try {
      res = estimerV6(notes, gagnants, theta0: depart, rho: 1e-2, echelle: 10.0);
    } catch (e) {
      // Une entrée incohérente ne doit JAMAIS laisser des poids à moitié mis à
      // jour. On ne touche à rien et on trace.
      debugPrint('[V6] ⚠️ Estimation refusée : $e — poids inchangés.');
      return;
    }

    // ── conversion θ → poids de production ──────────────────────────────────
    // 1) parties positives, somme 1 (échelle notes/10 → échelle poids)
    // 2) projection : bornes individuelles + budget base/enrichie
    if (!res.converge || res.theta.length != criteres.length ||
        res.theta.any((v) => !v.isFinite) || res.ecartType.length != criteres.length ||
        res.theta.every((v) => v <= 0.0)) {
      debugPrint('[V6] estimation sans convergence ou sans signal positif. '
          'État validé conservé, cadence inchangée.');
      return;
    }
    final List<double> positifs = poidsPositifsNormalises(res.theta);
    final Map<String, double> brut = <String, double>{
      for (int i = 0; i < criteres.length; i++) criteres[i]: positifs[i],
    };
    final Map<String, double> projetes = IaPoidsAdaptatifs.projeter(brut);
    // ★ §3 — RELAIS DE LA TRACE DE PROJECTION, rétabli sur le chemin V6.
    //   La projection ramène au plancher toute valeur NaN / infinie / négative
    //   (nécessaire pour que les scores restent calculables). Sans ce relais,
    //   ce remplacement serait SILENCIEUX côté service. Le relais ne modifie
    //   aucune décision : il recopie seulement les anomalies nommées.
    _relayerAnomaliesProjection();

    // Vérification de la somme AVANT écriture : une somme ≠ 1 signale un bug
    // de projection, pas une variation d'apprentissage.
    final double somme =
        projetes.values.fold<double>(0.0, (double a, double b) => a + b);
    if ((somme - 1.0).abs() > 1e-9) {
      debugPrint('[V6] ⚠️ Projection incohérente (Σ = $somme) — poids inchangés.');
      return;
    }

    if (!somme.isFinite || projetes.values.any((v) => !v.isFinite) ||
        !await _publierEtatV6(res, projetes, maintenant, revision) ||
        revision != _revisionEtatV6 || _resetEnCours) {
      debugPrint('[V6] publication annulée, état RAM et cadence conservés');
      return;
    }
    _derniereReestimationV6 = maintenant;
    _ecrirePoidsDepuisMap(projetes);
    _thetaV6 = List<double>.from(res.theta);
    _ecartTypeV6 = <double?>[
      for (final double e in res.ecartType) e.isFinite ? e : null,
    ];
    _derniereEstimationV6 = res;
    _poids.nbMisesAJour++;

    // ★ Raccourci d'AFFICHAGE uniquement (voir `dernierDiagnosticV6`) : le
    //   diagnostic scientifique persisté est celui du journal, construit plus
    //   bas. On le publie ici pour que l'onglet Méthodologie lise une valeur
    //   fraîche même avant rechargement du journal.


    // ── journalisation (traçabilité, jamais silencieuse) ─────────────────────
    final Map<String, double> poidsApres = <String, double>{
      for (final String c in criteres) c: _poids.getPoids(c),
    };
    // ── diagnostic STRUCTURÉ, un objet par critère ──────────────────────────
    //
    //   Ce que chaque objet porte, et d'où il vient :
    //     • theta        ← res.theta[i]           (estimateur, échelle note/10)
    //     • ecartType    ← res.ecartType[i]       (σ = sqrt(diag(I(θ̂)⁻¹)),
    //                                              information OBSERVÉE sans
    //                                              pénalisation ; ∞ si constante)
    //     • z            ← res.z[i]               (null — jamais 0 — si σ = ∞)
    //     • poidsAvant   ← poidsAvant[c]          (avant estimation, avant projection)
    //     • poidsApres   ← poidsApres[c]          (écrit, donc après projection)
    //     • effetProjection ← poidsApres − brut   (part imputable à la projection)
    //     • sature       ← comparaison aux bornes individuelles
    //     • motif        ← critereConstant / varianceNonFinie / aucun
    //
    //   Aucune valeur inventée : tout est lu dans `res` ou dans les maps
    //   ci-dessus. Les grandeurs non calculables sont DÉCLARÉES indéterminées.
    final Map<String, List<double>> bornes = IaPoidsAdaptatifs.bornesIndividuelles();
    final List<DiagnosticCritereV6> diagCriteres = <DiagnosticCritereV6>[];
    for (int i = 0; i < criteres.length; i++) {
      final String c = criteres[i];
      final double pa = poidsAvant[c] ?? 0.0;
      final double pb = poidsApres[c] ?? 0.0;
      final double libre = brut[c] ?? pb;
      final double sigma = res.ecartType[i];
      MotifIndetermination motif = MotifIndetermination.aucun;
      if (res.criteresConstantes.contains(i)) {
        motif = MotifIndetermination.critereConstant;
      } else if (!sigma.isFinite) {
        motif = MotifIndetermination.varianceNonFinie;
      }
      final List<double>? b = bornes[c];
      bool sature = false;
      if (b != null && b.length == 2) {
        // Tolérance 1e-12 : la projection écrit exactement la borne.
        sature = (pb - b[0]).abs() <= 1e-12 || (pb - b[1]).abs() <= 1e-12;
      }
      diagCriteres.add(DiagnosticCritereV6(
        critere: c,
        position: i,
        theta: res.theta[i],
        ecartType: sigma,
        z: res.z[i],
        poidsAvant: pa,
        poidsApres: pb,
        effetProjection: pb - libre,
        sature: sature,
        motif: motif,
      ));
    }
    _poids.dernierDiagnosticV6 = DiagnosticV6(
      criteres: diagCriteres,
      nbCourses: res.nbCourses,
      nbPartants: res.nbPartants,
      iterations: res.iterations,
      converge: res.converge,
      penalisation: res.penalisation,
      echelle: 10.0,
    );
    final DiagnosticV6 diagV6 = _poids.dernierDiagnosticV6!;

    final List<String> lignes = <String>[
      diagV6.resume,
      if (facteurAtypique != 1.0)
        'facteur journée atypique $facteurAtypique journalisé mais NON appliqué : '
            'V6 n\'amortit pas de pas (optimum unique, pénalisation ρ)',
    ];
    _journal.insert(0, JournalEntree(
      diagnosticV6: diagV6,
      date: maintenant,
      nomCourse: fenetre.first.nomCourse,
      discipline: '',
      nbCoursesAnalysees: res.nbCourses,
      diagnostic: lignes.join('\n'),
      avant: poidsAvant,
      apres: poidsApres,
      scorePerf: fenetre
              .map((IaPronostic p) => p.scorePerformance ?? 0)
              .fold<double>(0.0, (double a, double b) => a + b) /
          fenetre.length,
      methode: 'v6',
    ));
    if (_journal.length > _maxJournal) _journal.removeLast();

    await _save();
    // ★ §6.3 — LA CADENCE N'EST ARMÉE QU'ICI : après θ écrit, journal écrit et
    //   `_save()` réussi. Une interruption avant cette ligne laisse la date
    //   inchangée → la réestimation est rejouée. C'est la reprise.
    // Cadence déjà confirmée dans la version V6 publiée.
    if (kDebugMode) {
      debugPrint('[V6] #${_poids.nbMisesAJour} — ${res.nbCourses} courses, '
          'convergence ${res.converge}, Σθ = '
          '${res.theta.fold<double>(0.0, (double a, double b) => a + b).toStringAsFixed(4)}');
    }
  }

  /// Écrit les 19 poids depuis une map déjà projetée, sans re-projeter.
  void _ecrirePoidsDepuisMap(Map<String, double> m) {
    _poids.forme = m['forme']!;
    _poids.gains = m['gains']!;
    _poids.record = m['record']!;
    _poids.cote = m['cote']!;
    _poids.constance = m['constance']!;
    _poids.victoires = m['victoires']!;
    _poids.discipline = m['discipline']!;
    _poids.distSpec = m['distSpec']!;
    _poids.jockey = m['jockey']!;
    _poids.repos = m['repos']!;
    _poids.hippo = m['hippo']!;
    _poids.entraineur = m['entraineur']!;
    _poids.elo = m['elo']!;
    _poids.terrain = m['terrain']!;
    _poids.divergence = m['divergence']!;
    _poids.poidsRel = m['poidsRel']!;
    _poids.progression = m['progression']!;
    _poids.mouvCote = m['mouvCote']!;
    _poids.placeDepart = m['placeDepart']!;
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  ★ §4 — MÉCANISMES RETIRÉS : GRADIENT HEURISTIQUE ET PAR-DISCIPLINE
  //
  //  `_apprendreParGradient` et `_apprendreParDiscipline` ont été SUPPRIMÉS
  //  après validation de V6 (8/8 tests de production). Ils ne sont plus
  //  appelés : les trois points d'entrée passent par `_apprendreV6`.
  //
  //  CE QUI A DISPARU, ET POURQUOI :
  //    • le gradient heuristique `Δpoids = lr × (score_bon − score_mauvais)/100`
  //      n'est pas un estimateur : il ne maximise aucune vraisemblance, dépend
  //      d'une fenêtre de 50 courses (sous-échantillon arbitraire) et de trois
  //      facteurs d'amortissement empilés (récence, stabilisation, atypique)
  //      plus un momentum — quatre réglages sans justification statistique ;
  //    • les poids par discipline multipliaient le nombre de paramètres par le
  //      nombre de disciplines, sur des effectifs de quelques dizaines de
  //      courses : sur-apprentissage structurel ;
  //    • le gel de coefficients à r ≥ 0,85 était une protection heuristique
  //      contre la colinéarité. V6 n'en a pas besoin : ρ = 1e-2 rend la
  //      Hessienne strictement définie positive, donc l'optimum unique même
  //      quand deux critères sont parfaitement corrélés.
  //
  //  CONSERVÉ INTACT : `_detecterCorrelationsCriteres` (diagnostic lisible par
  //  le Laboratoire), `_apprendreReglesBase`, `_mettreAJourCalibration`,
  //  TOP3 learning, ELO, historiques, calendrier IA, tickets Mes Paris,
  //  moteurs financiers officiels.
  // ══════════════════════════════════════════════════════════════════════════

  // ══════════════════════════════════════════════════════════════════════════
  //  CALIBRATION DE CONFIANCE (v3 - NOUVEAU)
  //
  //  Mesure si les prédictions de confiance de l'IA sont fiables :
  //  → Quand l'IA dit "haute confiance" (forte variance des scores),
  //    est-ce que ses prédictions sont réellement meilleures ?
  // ══════════════════════════════════════════════════════════════════════════

  Future<void> _mettreAJourCalibration() async {
    final avecResultat = pronosticsAvecResultat;
    if (avecResultat.length < 5) return;

    final avecVariance = avecResultat
        .where((p) => p.varianceScores != null && p.scorePerformance != null)
        .toList();

    if (avecVariance.length < 5) return;

    final medianVariance = _median(avecVariance.map((p) => p.varianceScores!).toList());
    final hautConfiance  = avecVariance.where((p) => p.varianceScores! >  medianVariance).toList();
    final basseConfiance = avecVariance.where((p) => p.varianceScores! <= medianVariance).toList();

    if (hautConfiance.isEmpty || basseConfiance.isEmpty) return;

    final scoreMoyHaut = hautConfiance.map((p) => p.scorePerformance!).reduce((a, b) => a + b) / hautConfiance.length;
    final scoreMoyBas  = basseConfiance.map((p) => p.scorePerformance!).reduce((a, b) => a + b) / basseConfiance.length;

    final delta    = scoreMoyHaut - scoreMoyBas;
    final newCalib = (50.0 + delta).clamp(10.0, 90.0);
    _poids.calibrationScore = newCalib;
    IaCalibrationRegistry.update(newCalib);

    // ★ v9.92 POINT 8 : Détection de corrélation entre critères
    // Si deux critères corrèlent fortement (r > 0.7), ils mesurent la même chose.
    // On stocke les corrélations les plus élevées dans les poids pour les afficher
    // dans l'onglet IA Stats (avertissement visuel, pas de modification des poids).
    _detecterCorrelationsCriteres(avecResultat);

    await _save();
    if (kDebugMode) debugPrint('IA Calibration: score=$newCalib (Haut=$scoreMoyHaut, Bas=$scoreMoyBas)');
  }

  // ★ v9.92 POINT 8 : Calcule les corrélations de Pearson entre critères
  // Stocke dans _poids.correlations les paires dont r > 0.65
  void _detecterCorrelationsCriteres(List<IaPronostic> pronostics) {
    final avecScores = pronostics
        .where((p) => p.scoresCriteres.isNotEmpty)
        .take(80) // limiter le calcul
        .toList();
    if (avecScores.length < 20) return;

    const criteres = ['forme', 'gains', 'record', 'cote', 'constance',
        'victoires', 'discipline', 'distSpec', 'jockey', 'repos', 'hippo',
        'entraineur', 'elo', 'terrain', 'divergence', 'poidsRel', 'progression',
        'mouvCote', 'placeDepart']; // ★ v9.93 : 19 critères complets

    // Construire les vecteurs de scores par critère (aplatir tous les partants)
    final Map<String, List<double>> vecteurs = {for (final c in criteres) c: []};

    for (final p in avecScores) {
      p.scoresCriteres.forEach((_, sc) {
        for (final c in criteres) {
          vecteurs[c]!.add(sc.valeurPourCritere(c));
        }
      });
    }

    // Pearson entre chaque paire
    double pearson(List<double> x, List<double> y) {
      final n = math.min(x.length, y.length);
      if (n < 10) return 0.0;
      final mx = x.take(n).reduce((a, b) => a + b) / n;
      final my = y.take(n).reduce((a, b) => a + b) / n;
      double num = 0, dx = 0, dy = 0;
      for (int i = 0; i < n; i++) {
        final ex = x[i] - mx, ey = y[i] - my;
        num += ex * ey;
        dx  += ex * ex;
        dy  += ey * ey;
      }
      final denom = math.sqrt(dx * dy);
      return denom > 0 ? num / denom : 0.0;
    }

    final Map<String, double> correlationsHautes = {};
    for (int i = 0; i < criteres.length; i++) {
      for (int j = i + 1; j < criteres.length; j++) {
        final ci = criteres[i], cj = criteres[j];
        final r  = pearson(vecteurs[ci]!, vecteurs[cj]!).abs();
        if (r >= 0.65) {
          correlationsHautes['$ci|$cj'] = double.parse(r.toStringAsFixed(3));
        }
      }
    }

    // Stocker dans les poids pour affichage dans IA Stats
    _poids.correlations = correlationsHautes;
    if (kDebugMode && correlationsHautes.isNotEmpty) {
      debugPrint('[IA Corrélation] ${correlationsHautes.length} paires corrélées détectées : $correlationsHautes');
    }
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  SUPPRESSION DE `_apprendreReglesBase` (chantier V6, clôture BLOC 1)
  //
  //  POURQUOI ELLE ÉTAIT DEVENUE INACCESSIBLE — MESURÉ :
  //    • la garde d'appel était `avecScores.length < 3 || nbAvecResultat < 10`.
  //      V6 estime dès TROIS courses exploitables (`[V6] Poids inchangés — N
  //      courses exploitables (< 3)` est la seule sortie anticipée restante) ;
  //      au-delà de 3, `_apprendreV6` prend la main à la place du repli ;
  //    • `grep -rn "_apprendreReglesBase" lib/` après suppression de
  //      `_apprendreParGradient` ne renvoyait plus AUCUN site d'appel.
  //
  //  INDÉPENDANCE VIS-À-VIS DE TOP3 LEARNING — VÉRIFIÉE, PAS SUPPOSÉE :
  //    • `_apprendreReglesBase` n'écrivait que les 19 champs de `_poids`
  //      (forme, cote, jockey, constance, record, repos, gains, distSpec…),
  //      plus `_poids.nbMisesAJour++`, puis `_save()` ;
  //    • elle ne touchait NI `_poids.poidsIndices` (le TOP3 learning : Δ1 =
  //      « favori IA dans le top 3 réel », Δ2 = calibration de confiance,
  //      Δ3 = réussite par type — voir `_mettreAJourCalibration` étapes 1-3),
  //      NI `_seuils` (`_seuils.ajusterSeuil`), NI l'ELO, NI l'historique,
  //      NI le calendrier IA, NI les tickets Mes Paris ;
  //    • conséquence : la suppression ne peut pas retirer le TOP3 learning.
  //      Elle retire un repli heuristique à quatre branches (lr = 0.06) qui
  //      n'était ni un estimateur ni journalisé autrement qu'en `'regles'`.
  //
  //  CONSERVÉ INTACT ET TOUJOURS ACTIF : `_mettreAJourCalibration` (seuils +
  //  PoidsIndices = TOP3 learning), `_detecterCorrelationsCriteres`,
  //  `_interpreterRegles`, `_estBonConseilParType`, ELO, historiques,
  //  calendrier IA, tickets Mes Paris, moteurs financiers officiels.
  // ══════════════════════════════════════════════════════════════════════════


  // ── Statistiques pour l'affichage ──────────────────────────────────────────

  IaStats calculerStats() {
    final avecResultat = pronosticsAvecResultat;
    if (avecResultat.isEmpty) {
      return IaStats(
        totalCourses: _pronostics.length,
        coursesAvecResultat: 0,
        favoriGagnant: 0,
        favoriTop3: 0,
        favoriTop5: 0,
        nbTop3Correct2sur3: 0,
        nbTop5Correct4sur5: 0, // ★ v10.14 : seuil 4/5
        scoreMoyenPerformance: 0,
        parDiscipline: {},
        tauxParDiscipline: {},
        calibrationScore: _poids.calibrationScore,
      );
    }

    int fg = 0, ft3 = 0, ft5 = 0, t3c = 0, t5c = 0;
    double totalScore = 0;
    final parDisc = <String, int>{};
    final gainDisc = <String, int>{};

    for (final p in avecResultat) {
      final rang = p.rangFavoriIaDansArrivee;
      if (rang != null) {
        if (rang == 1) fg++;
        if (rang <= 3) ft3++;
        if (rang <= 5) ft5++;
      }
      if ((p.nbTop3DansArriveeReelle ?? 0) >= 2) t3c++;
      if ((p.nbTop5DansArriveeReelle ?? 0) >= 4) t5c++; // ★ v10.14 : seuil 4/5 (était 3/5)
      totalScore += p.scorePerformance ?? 0;

      final disc = p.discipline.isNotEmpty ? p.discipline : 'Inconnu';
      parDisc[disc] = (parDisc[disc] ?? 0) + 1;
      if (rang != null && rang <= 3) gainDisc[disc] = (gainDisc[disc] ?? 0) + 1;
    }

    final tauxDisc = <String, double>{};
    for (final disc in parDisc.keys) {
      tauxDisc[disc] = (gainDisc[disc] ?? 0) / (parDisc[disc] ?? 1) * 100;
    }

    return IaStats(
      totalCourses: _pronostics.length,
      coursesAvecResultat: avecResultat.length,
      favoriGagnant: fg,
      favoriTop3: ft3,
      favoriTop5: ft5,
      nbTop3Correct2sur3: t3c,
      nbTop5Correct4sur5: t5c, // ★ v10.14 : seuil 4/5
      scoreMoyenPerformance: totalScore / avecResultat.length,
      parDiscipline: parDisc,
      tauxParDiscipline: tauxDisc,
      calibrationScore: _poids.calibrationScore,
    );
  }

  /// Retourne les poids effectifs pour une discipline donnée
  ///
  /// ★ LOT 22/12/2026 — cet accès EXISTANT est désormais celui de la
  /// résolution des pondérations effectives : il rend exactement ce que le
  /// moteur emploie (voir `poidsEffectifsServis`). Il n'existe donc pas deux
  /// réponses, l'une pour les tests et l'autre pour la production.
  Map<String, double> poidsEffectifsPour(String discipline) =>
      poidsEffectifsServis(discipline);

  /// Retourne les disciplines pour lesquelles l'IA a appris des poids spécifiques
  List<String> get disciplinesApprises =>
      _poids.poidsParDiscipline.keys.toList();

  // ══════════════════════════════════════════════════════════════════════════
  //  ANALYSE JOURNÉE COMPLÈTE — approche directe
  //
  //  LOGIQUE SIMPLE ET FIABLE :
  //  1. Lire les pronostics IA déjà en mémoire (créés par DataRefreshService)
  //  2. Pour chaque pronostic du jour sans résultat → récupérer le résultat
  //     PMU avec EXACTEMENT le même code que alert_service._fetchResultatAuto
  //  3. Calculer le delta pronostic IA vs arrivée réelle
  //  4. Déclencher l'apprentissage par gradient
  //
  //  PAS DE RE-PARSAGE DU PROGRAMME PMU — les pronostics sont déjà là !
  // ══════════════════════════════════════════════════════════════════════════

  Future<AnalyseJourneeResultat> analyseJourneeComplete({
    DateTime? date,
    void Function(int etape, int total, String msg)? onProgress,
    List<Map<String, dynamic>>? predictionsUtilisateur,
  }) async {
    await _load();
    final now = date ?? DateTime.now();

    int etape = 0;
    int nbCoursesAnalysees = 0;
    int nbNouveauxResultats = 0;
    int nbPronosticsAjoutes = 0;
    int nbCoursesEchouees   = 0;
    int nbSansResultat      = 0;
    int nbCoursesFutures    = 0;
    final List<String> coursesAnalysees = [];
    final List<String> erreurs          = [];

    try {
      // ── ÉTAPE 1 : Sélectionner les pronostics à analyser ─────────────────
      onProgress?.call(++etape, 4, '🧠 Lecture des pronostics IA en mémoire…');

      // ★ Amélioration 1 v9.6 : Sélection par date explicite
      // Si 'date' est fourni → analyser CE jour précis
      // Sinon → stratégie intelligente : aujourd'hui, puis J-1, J-2... jusqu'à 7j
      final dateDebut = DateTime(now.year, now.month, now.day, 0, 0);
      final dateFin   = dateDebut.add(const Duration(days: 1));
      // Garde la fenêtre élargie pour rétrocompatibilité
      final dateDebutElargi = dateDebut.subtract(const Duration(hours: 48));

      // LOG étape 1 : état de la mémoire
      final totalPronostics = _pronostics.length;
      final avecResultat    = _pronostics.where((p) => p.resultatsReels).length;
      final sansResultat    = totalPronostics - avecResultat;
      onProgress?.call(etape, 4,
          '🧠 Mémoire : $totalPronostics pronostics '
          '($avecResultat avec résultat, $sansResultat sans)');
      await Future.delayed(const Duration(milliseconds: 300));

      // 1er essai : pronostics du JOUR par date (00h00–23h59, 1h tolérance)
      var pronosticsJour = _pronostics.where((p) =>
          p.datePronostic.isAfter(dateDebut.subtract(const Duration(hours: 1))) &&
          p.datePronostic.isBefore(dateFin)).toList();

      onProgress?.call(etape, 4,
          '📅 Aujourd\'hui (${dateDebut.day}/${dateDebut.month}) : '
          '${pronosticsJour.length} pronostics trouvés');
      await Future.delayed(const Duration(milliseconds: 300));

      // ★ 2e essai amélioré : chercher jour par jour sur 7 jours en arrière
      // (au lieu d'une fenêtre 48h aveugle qui mélange 2 jours)
      if (pronosticsJour.isEmpty) {
        for (int joursEnArriere = 1; joursEnArriere <= 7; joursEnArriere++) {
          final jourCible = dateDebut.subtract(Duration(days: joursEnArriere));
          final jourFin   = jourCible.add(const Duration(days: 1));
          final pronosticsJourJ = _pronostics.where((p) =>
              p.datePronostic.isAfter(jourCible.subtract(const Duration(hours: 1))) &&
              p.datePronostic.isBefore(jourFin)).toList();

          if (pronosticsJourJ.isNotEmpty) {
            pronosticsJour = pronosticsJourJ;
            final labelDate =
                '${jourCible.day.toString().padLeft(2, '0')}/'
                '${jourCible.month.toString().padLeft(2, '0')}';
            onProgress?.call(etape, 4,
                '📅 Analyse des courses du $labelDate '
                '(J-$joursEnArriere) : ${pronosticsJour.length} pronostics');
            await Future.delayed(const Duration(milliseconds: 300));
            break;
          }
        }

        // Fenêtre large 48h comme fallback si aucun jour entier trouvé
        if (pronosticsJour.isEmpty) {
          final hierParDate = _pronostics.where((p) =>
              p.datePronostic.isAfter(dateDebutElargi) &&
              p.datePronostic.isBefore(dateFin)).toList();
          if (hierParDate.isNotEmpty) {
            pronosticsJour = hierParDate;
            onProgress?.call(etape, 4,
                '📅 Fenêtre 48h : ${hierParDate.length} pronostics trouvés');
            await Future.delayed(const Duration(milliseconds: 300));
          }
        }

        if (pronosticsJour.isEmpty) {
          // 3e essai : tous les pronostics sans résultat (quelle que soit la date)
          final toutSansResultat =
              _pronostics.where((p) => !p.resultatsReels).toList();

          onProgress?.call(etape, 4,
              '⚠️ Fenêtre 48h vide — fallback : '
              '${toutSansResultat.length} pronostics sans résultat');
          await Future.delayed(const Duration(milliseconds: 300));

          if (toutSansResultat.isNotEmpty) {
            pronosticsJour = toutSansResultat;
          } else if (_pronostics.isEmpty) {
            // Cas normal : installation le soir ou première utilisation
            // → pas une erreur, juste pas encore de données
            final heure = now.hour;
            final messageContextuel = heure >= 18
                ? '📋 Aucun pronostic pour aujourd\'hui.\n\n'
                  '⏰ Vous avez installé l\'application ce soir — c\'est tout à fait normal ! '
                  'Les pronostics IA se créent automatiquement chaque matin quand vous ouvrez '
                  'l\'onglet Programme.\n\n'
                  '✅ Demain matin, ouvrez Programme → revenez ici pour lancer l\'analyse.'
                : '📋 Aucun pronostic IA en mémoire.\n\n'
                  'L\'IA crée automatiquement les pronostics quand l\'application '
                  'charge le programme du matin. Ouvrez l\'onglet Programme puis '
                  'revenez ici pour analyser.';
            return AnalyseJourneeResultat.vide(messageContextuel);
          } else {
            // Tous déjà traités → prendre les 34 plus récents pour recalcul
            pronosticsJour = _pronostics.toList()
              ..sort((a, b) => b.datePronostic.compareTo(a.datePronostic));
            pronosticsJour = pronosticsJour.take(34).toList();
            onProgress?.call(etape, 4,
                '♻️ Tous déjà traités — recalcul sur les '
                '${pronosticsJour.length} plus récents');
          }
        }
      }

      // Séparer : déjà un résultat vs en attente
      final dejaResultat = pronosticsJour.where((p) => p.resultatsReels).length;
      final aTraiter     = pronosticsJour.where((p) => !p.resultatsReels).toList();

      // Date de référence = date la plus récente parmi les pronostics sélectionnés
      // (tri décroissant → premier = le plus récent)
      final pronosticsTriesDesc = [...pronosticsJour]
          ..sort((a, b) => b.datePronostic.compareTo(a.datePronostic));
      final dateAnalyseReelle = pronosticsTriesDesc.isNotEmpty
          ? pronosticsTriesDesc.first.datePronostic
          : now;

      // LOG VISIBLE : afficher exactement ce qu'on a trouvé
      final dateRefLog = pronosticsTriesDesc.isNotEmpty
          ? '${dateAnalyseReelle.day.toString().padLeft(2, "0")}'
            '/${dateAnalyseReelle.month.toString().padLeft(2, "0")}'
          : '?';
      onProgress?.call(etape, 4,
          '📋 Trouvé ${pronosticsJour.length} pronostics (date: $dateRefLog) — '
          '${aTraiter.length} à analyser, $dejaResultat déjà traités');

      // ★ v9.95 : liste des pronostics résolus UNIQUEMENT dans cette passe
      // (évite le double-comptage avec les passesprécédentes dans historiqueComplet)
      final List<IaPronostic> nouveauxResolusParPasse = [];

      if (aTraiter.isEmpty) {
        // Tout est déjà traité → re-déclencher l'apprentissage + rapport
        onProgress?.call(++etape, 4,
            '✅ Les $dejaResultat résultats du $dateRefLog sont déjà enregistrés — '
            're-calcul des poids IA…');
        nbCoursesAnalysees = dejaResultat;

        // ★ fix : guard par typePari — historiqueComplet peut être absent pour ce jour
        // si enregistrerResultat() a marqué les pronostics résolus AVANT analyseJourneeComplete(),
        // ce qui laisse aTraiter vide → nouveauxResolusParPasse vide → _mettreAJourPrecisionIA()
        // jamais appelé → historiqueComplet figé (bug constaté : figé au 13/05 pour 15 jours).
        // Fix : pour chaque typePari, si ce jour est absent de son historiqueComplet,
        // réinjecter uniquement les pronostics de ce type. Guard anti-doublon par type.
        // Ne touche pas gradient, poids, seuils, apprentissage.
        final dateStrRef =
            '${dateAnalyseReelle.year}-'
            '${dateAnalyseReelle.month.toString().padLeft(2, '0')}-'
            '${dateAnalyseReelle.day.toString().padLeft(2, '0')}';

        // Grouper les pronostics résolus du jour par typePariConseille
        final Map<String, List<IaPronostic>> resolusParType = {};
        for (final p in pronosticsJour) {
          if (!p.resultatsReels) continue;
          final tp = p.typePariConseille ?? '';
          if (tp.isEmpty || tp == 'Inconnu' || tp == 'À surveiller') continue;
          resolusParType.putIfAbsent(tp, () => []).add(p);
        }

        // Pour chaque type : réinjecter si ce jour est absent de son historiqueComplet
        for (final typeEntry in resolusParType.entries) {
          final type       = typeEntry.key;
          final pronosType = typeEntry.value;
          final statType   = _precisionParType[type];
          final dejaPresent = statType != null &&
              statType.historiqueComplet.any((e) => e['d'] == dateStrRef);
          if (!dejaPresent) {
            debugPrint('[PRECISION_PATCH] Réinjection historiqueComplet : '
                'date=$dateStrRef | type=$type | nb=${pronosType.length}');
            // ★ A4-T3 — PROTECTION 2 : RÉINJECTION SANS APPRENTISSAGE.
            //
            // DÉFAUT MESURÉ (avant correction) : ce chemin s'exécute alors
            // qu'AUCUN nouveau résultat n'a été obtenu (`aTraiter` est vide).
            // Il appelait `_mettreAJourPrecisionIA` en mode apprentissage, qui
            // réécrivait quatre paramètres :
            //   • `_poids` intégralement normalisé (l.5755) — mesuré :
            //     forme 0.2711 → 0.21921832884097037 sur les 19 poids ;
            //   • `_seuils.ajusterSeuil` (l.5807) — mesuré : sg 83.5 → 82.45 ;
            //   • `_poids.poidsIndices` (l.5858) — mesuré : 0.4321 → 0.4301539 ;
            //   • `precisionIA` des courses résolues (l.5881).
            //
            // `apprendre: false` conserve TOUT le travail statistique de la
            // méthode (historiqueComplet, compteurs, stats par label, `_save()`)
            // et n'interdit que les mutations de paramètres d'apprentissage.
            await _mettreAJourPrecisionIA(pronosType, dateAnalyseReelle,
                apprendre: false);
          }
        }
        // Passer directement à l'apprentissage
      } else {

        // ── ÉTAPE 2 : Récupérer les résultats PMU pour chaque pronostic ───────
        onProgress?.call(++etape, 4,
            '🔍 Récupération de ${aTraiter.length} résultats PMU…');

        for (int i = 0; i < aTraiter.length; i++) {
          final p = aTraiter[i];
          final courseKey = p.courseKey;

          onProgress?.call(etape, 4,
              '⚙️ (${i + 1}/${aTraiter.length}) ${p.nomCourse} — $courseKey');

          try {
            // Parser le courseKey pour extraire numR et numC
            // Format : R{numR}C{numC}_{jour}{mois}{annee}
            // IMPORTANT : on utilise 'now' pour la dateStr (évite l'ambiguïté
            // du parsing jour/mois quand ils sont en 1 chiffre)
            final match = RegExp(r'^R(\d+)C(\d+)_')
                .firstMatch(courseKey);

            if (match == null) {
              nbCoursesEchouees++;
              erreurs.add('$courseKey : format de clé non reconnu');
              continue;
            }

            final numR = match.group(1)!;
            final numC = match.group(2)!;

            // ── Détection intelligente du statut de la course ─────────────
            // diffMin > 0  : course pas encore démarrée  → "Course à venir"
            // diffMin 0..-30 : course en cours (< 30 min)  → "Course en cours"
            // diffMin < -30 : course terminée              → analyser
            final heureCourse = p.datePronostic;

            // ★ v10.87 — A6-S : la référence temporelle du statut doit être
            // l'HORLOGE RÉELLE, pas `now`.
            //
            // `now` vaut `date ?? DateTime.now()` (l.2993). Quand l'appelant
            // demande une journée passée, `now` porte la DATE de cette journée
            // mais conserve l'HEURE de l'appui. Exemple mesuré : rattrapage de
            // J-2 lancé à 08h00 → now = J-2 à 08h00 ; une course de J-2 à 14h15
            // donne diffMin = +375 → classée « à venir » et SAUTÉE, alors
            // qu'elle a été courue il y a deux jours. Un rattrapage matinal
            // perdait 100 % de la journée (8 courses sur 8).
            //
            // Corrigé : seule la référence du calcul change. Les trois
            // conditions ci-dessous, y compris le délai de 30 minutes, sont
            // strictement inchangées. `now` reste utilisé partout ailleurs
            // dans la méthode (sélection du jour, rapport, quota atypique…).
            //
            // Aucun effet sur l'apprentissage : `_apprendreParGradient()`
            // utilise déjà DateTime.now() en interne (l.2219) et n'a jamais
            // lu ce `now`.
            final refTemporelle = DateTime.now();
            final diffMin = heureCourse.difference(refTemporelle).inMinutes;
            if (diffMin > 0) {
              // Course strictement future : départ pas encore arrivé
              nbCoursesFutures++;
              final hh = heureCourse.hour.toString().padLeft(2, '0');
              final mm = heureCourse.minute.toString().padLeft(2, '0');
              coursesAnalysees.add('${p.nomCourse} 🕐 [Course à venir — départ $hh:$mm]');
              continue;
            }
            if (diffMin > -30) {
              // Course démarrée il y a moins de 30 min : résultat pas encore dispo
              nbCoursesFutures++;
              final hh = heureCourse.hour.toString().padLeft(2, '0');
              final mm = heureCourse.minute.toString().padLeft(2, '0');
              coursesAnalysees.add('${p.nomCourse} 🔄 [Course en cours — départ $hh:$mm, résultat bientôt]');
              continue;
            }
            // diffMin <= -30 → course terminée depuis au moins 30 min : on analyse

            // dateStr construit depuis p.datePronostic (date réelle de la course)
            // → corrige le bug "lendemain matin" : si on analyse le 20/05 des courses
            //   du 19/05, l'URL PMU doit pointer sur le 19/05, pas le 20/05
            final courseDateRef = p.datePronostic;
            final jour    = courseDateRef.day.toString().padLeft(2, '0');
            final mois    = courseDateRef.month.toString().padLeft(2, '0');
            final annee   = courseDateRef.year.toString();
            final dateStr = '$jour$mois$annee'; // JJMMAAAA

            // ── Récupérer rapports-définitifs (même URL qu'alert_service) ──
            // ── ★ ACQUISITION CANONIQUE (point de passage unique) ────────
            final reponsePmu = await AcquisitionPmu.get(
              'programme/$dateStr/R$numR/C$numC/rapports-definitifs',
              delai: const Duration(seconds: 15),
            );

            if (!reponsePmu.estSucces) {
              nbSansResultat++;
              coursesAnalysees.add(
                  '${p.nomCourse} ⏳ [${reponsePmu.nature.name}]');
              nbCoursesAnalysees++;
              continue;
            }

            // ═══════════════════════════════════════════════════════════════
            //  ★ FINALISATION A6 (P1) — DÉCISION PARTAGÉE, PLUS DE RECONSTRUCTION
            //
            //  AVANT : `E_SIMPLE_GAGNANT` était inséré en tête puis les rapports
            //  `E_SIMPLE_PLACE` étaient AJOUTÉS dans l'ordre fourni par l'API.
            //  Cet ordre n'est pas celui de l'arrivée officielle : les rangs 2
            //  et 3 étaient donc INVENTÉS, et cette arrivée fausse nourrissait
            //  `rangFavoriIaDansArrivee`, `nbTop3`, `nbTop5` puis
            //  `scorePerformance` — donc l'apprentissage. Un seul cheval
            //  (`E_SIMPLE_GAGNANT` seul) était également accepté comme arrivée.
            //
            //  APRÈS : même règle que P2/P4/P5, source unique de décision. Seule
            //  une arrivée ORDONNÉE (Tiercé / Quarté / Quinté ORDRE, DÉSORDRE
            //  et 4sur5 exclus) d'au moins `kLongueurMinimaleArrivee` chevaux,
            //  cohérente avec le Simple Gagnant, est retenue. Un refus motive et
            //  n'écrit RIEN : `nbSansResultat` est incrémenté et la course reste
            //  récupérable au cycle suivant.
            //
            //  Les COTES PMU sont conservées telles quelles : elles ne dépendent
            //  pas de l'ordre d'arrivée, et les perdre priverait l'apprentissage
            //  d'une information officielle.
            // ═══════════════════════════════════════════════════════════════
            // ★ ACQUISITION CANONIQUE : la charge est déjà décodée ET
            //   qualifiée. Un corps illisible n'arrive jamais ici — il a été
            //   classé `reponseInvalide` en amont, et n'est donc pas présenté
            //   comme une absence de résultats.
            final List<dynamic> rapports = reponsePmu.charge as List<dynamic>;

            // ★ v10.31 : cotes PMU Simple Gagnant par numéro (INCHANGÉES).
            //   Les cotes ne dépendent pas de l'ordre d'arrivée : les perdre
            //   priverait l'apprentissage d'une information officielle. Elles
            //   sont donc lues AVANT la décision et conservées telles quelles,
            //   quel que soit le sort de l'arrivée.
            //   `analyserRapportsPmu` est PURE et ne lève jamais d'exception
            //   (arrivee_pmu_ordonnee.dart:140) : aucun risque ici.
            final Map<String, double> cotesJ =
                analyserRapportsPmu(rapports).cotes;

            // ★ FINALISATION A6 (P1) — MÊME DÉCISION QUE P2 / P3 / P4 / P5.
            //   L0 est PRIORITAIRE : si une arrivée officielle complète est
            //   stockée, c'est elle qui fait foi, et le repli PMU n'est même
            //   pas consulté. Le repli ne prétend jamais détecter une égalité
            //   inconnue : une combinaison PMU est plate par construction.
            //
            //   CONTRÔLE D'APPARTENANCE : `scoresIA` porte un score par
            //   partant analysé (`ia_memory_service.dart:2811-2814`,
            //   `scores[p.numero] = p.scoreIA` pour chaque `partantsClasses`).
            //   C'est la liste de partants FIABLE disponible dans P1, déjà
            //   mesurée comme telle l.3692 (`scoresIA.length` = nb partants).
            //   Elle n'est pas inventée depuis la longueur de l'arrivée. Si
            //   elle est vide, le contrôle est simplement IMPOSSIBLE et
            //   l'arrivée n'est pas refusée pour autant.
            final DecisionArriveeOfficielle decision = deciderArriveeOfficielle(
              groupesL0: ArriveeOfficielleService.instance.arrivee(courseKey),
              rapportsPmu: rapports,
              partants: p.scoresIA.keys
                  .map(int.tryParse)
                  .whereType<int>()
                  .toSet(),
            );

            if (!decision.disponible) {
              nbSansResultat++;
              coursesAnalysees.add(
                  '${p.nomCourse} ⏳ [${decision.motif}]');
              nbCoursesAnalysees++;
              continue;
            }

            if (decision.aDesExAequo) {
              // Ex æquo officiel : l'AFFICHAGE reste possible (L0 est intact
              // et lu par les écrans), mais RIEN n'est enregistré ici.
              // `IaPronostic.arriveeReelle` est `List<int>?`
              // (ia_memory_models.dart:285) : aplatir `[[7,12],[8],[6]]` en
              // `[7,12,8,6]` placerait 12 au rang 2 alors qu'il est premier ex
              // æquo, et `rangFavoriIaDansArrivee`, `nbTop3`, `nbTop5` puis
              // `scorePerformance` seraient faux. Aucun apprentissage, aucun
              // ELO ne doit naître d'un ordre inventé.
              nbSansResultat++;
              final groupesAffiches = decision.groupes
                  .map((g) => '[${g.join(',')}]')
                  .join(' ');
              coursesAnalysees.add('${p.nomCourse} ⚠️ [ex æquo L0 '
                  '$groupesAffiches — enregistrement différé, ordre '
                  'officiel préservé]');
              // ★ ARB-57 — même cause, même traitement qu'aux deux autres
              //   voies : on nomme, on ne résout rien.
              await consignerResultatNonExploite(
                courseKey: courseKey,
                motif: 'exAequo',
              );
              nbCoursesAnalysees++;
              continue;
            }

            final List<int> arrivee = decision.arriveePlate;

            // ── DELTA : comparer pronostic IA vs arrivée réelle ───────────
            final idx = _pronostics.indexWhere((pr) => pr.courseKey == courseKey);
            if (idx >= 0 && !_pronostics[idx].resultatsReels) {
              final topIA    = _pronostics[idx].topNIA;
              final arriveeS = arrivee.map((n) => n.toString()).toList();

              final favori  = topIA.isNotEmpty ? topIA.first : null;
              final idxFav  = favori != null ? arriveeS.indexOf(favori) : -1;
              final rangFav = idxFav >= 0 ? idxFav + 1 : null;

              final top3IA = topIA.take(3).toSet();
              final top3R  = arriveeS.take(3).toSet();
              final top5IA = topIA.take(5).toSet();
              final top5R  = arriveeS.take(5).toSet();
              final nbTop3 = top3IA.intersection(top3R).length;
              final nbTop5 = top5IA.intersection(top5R).length;

              double perf = 0;
              if (rangFav == 1) {
                perf += 40;
              } else if (rangFav != null && rangFav <= 3) {
                perf += 20;
              }
              else if (rangFav != null && rangFav <= 5) {
                perf += 10;
              }
              perf += nbTop3 * 15.0 + nbTop5 * 5.0;

              // ★ v82 : recalculer precisionIA synthèse 3 indices avec les poids courants
              final pOld = _pronostics[idx];
              final bestScoreJ = pOld.scoresIA.values.isEmpty ? 0.0 :
                  pOld.scoresIA.values.reduce((a, b) => a > b ? a : b);
              final confJ = pOld.confiancePredite ?? 65.0;
              final tauxMomentJ = pOld.tauxReussiteAuMoment ?? 50.0;
              final precIAJ = _poids.poidsIndices.calculerPrecision(
                scoreCriteres: bestScoreJ,
                confianceIA:   confJ,
                tauxReussite:  tauxMomentJ,
              );

              // ★ v9.94 : diagnostic lisible par course (était toujours null avant ce fix)
              final diagJ = _genererDiagnosticCourse(
                favoriNom:  pOld.favoriIaNom,
                rangFavori: rangFav,
                nbTop3:     nbTop3,
                nbTop5:     nbTop5,
                scorePerf:  perf.clamp(0, 100),
                typePari:   pOld.typePariConseille,
              );

              _pronostics[idx] = IaPronostic(
                courseKey:              pOld.courseKey,
                nomCourse:              pOld.nomCourse,
                hippodrome:             pOld.hippodrome,
                discipline:             pOld.discipline,
                datePronostic:          pOld.datePronostic,
                scoresIA:               pOld.scoresIA,
                scoresCriteres:         pOld.scoresCriteres,
                varianceScores:         pOld.varianceScores,
                arriveeReelle:          arrivee,
                dateResultat:           now,
                resultatsReels:         true,
                rangFavoriIaDansArrivee: rangFav,
                nbTop3DansArriveeReelle: nbTop3,
                nbTop5DansArriveeReelle: nbTop5,
                scorePerformance:       perf.clamp(0, 100),
                confiancePredite:       pOld.confiancePredite,
                // ★ v80/v81 : préserver les champs d'apprentissage par type
                typePariConseille:      pOld.typePariConseille,
                tauxReussiteAuMoment:   pOld.tauxReussiteAuMoment,
                precisionIA:            precIAJ,
                // ★ fix : préserver favoriIaNom (champ perdu avant ce fix)
                favoriIaNom:            pOld.favoriIaNom,
                // ★ v9.94 : diagnostic lisible par course
                diagnosticApprentissage: diagJ,
                // ★ v10.31 : cotes PMU par numéro (mise à jour depuis E_SIMPLE_GAGNANT)
                coteFavoriPmu: cotesJ.isNotEmpty && pOld.favoriIA != null
                    ? (cotesJ[pOld.favoriIA!] ?? pOld.coteFavoriPmu)
                    : pOld.coteFavoriPmu,
                cotesPmuParNumero: cotesJ.isNotEmpty ? cotesJ : pOld.cotesPmuParNumero,
                // ★ ARB-57 : préserver l'effectif RÉGLEMENTAIRE et la borne.
                //   ⚠️ DÉFAUT CORRIGÉ ICI : ce rejeu reconstruit `IaPronostic`
                //   champ par champ. `nbInscrits` était omis, donc PERDU à
                //   chaque rejeu, et le verdict placé retombait sur la borne
                //   inférieure (1,15 % de mauvais nombre de places) alors que
                //   l'effectif exact était connu. Aucun effectif n'est
                //   INVENTÉ ici : on recopie uniquement ce qui est déjà su.
                nbInscrits: pOld.nbInscrits,
                nbPartantsAnalyses: pOld.nbPartantsAnalyses,
                // ★ ARB-A7 : PRESERVER la version d'origine. Un rejeu ne
                //   recalcule pas les critères (ils sont recopiés tels quels) :
                //   les requalifier serait une fausse déclaration de version.
                versionFormule: pOld.versionFormule,
              );
              // ★ v9.95 : tracker CE pronostic comme nouvellement résolu dans cette passe
              nouveauxResolusParPasse.add(_pronostics[idx]);
              nbNouveauxResultats++;
            }

            nbCoursesAnalysees++;
            final rang1 = arrivee.isNotEmpty ? arrivee[0] : '?';
            coursesAnalysees.add('${p.nomCourse} ✓ [1er: N°$rang1]');

          } catch (e) {
            nbCoursesEchouees++;
            erreurs.add('${p.nomCourse} ($courseKey) : $e');
            if (kDebugMode) debugPrint('AnalyseJournée erreur $courseKey: $e');
          }
        }
        // Pronostics déjà traités → aussi comptés
        nbCoursesAnalysees += dejaResultat;
      }

      // ── ÉTAPE 3 : Sauvegarder + Apprentissage ────────────────────────────
      // ★ PROTECTION APPRENTISSAGE : ne déclencher le gradient QUE si de nouveaux
      // résultats ont été obtenus. Évite de perturber l'apprentissage dynamique
      // lors d'un appui "bouton rattrapage" sans données nouvelles.
      onProgress?.call(++etape, 4,
          nbNouveauxResultats > 0
              ? '💾 Sauvegarde… puis apprentissage IA ($nbNouveauxResultats nouveaux résultats)'
              : '💾 Sauvegarde de l\'état… (pas de nouveaux résultats → apprentissage non modifié)');
      await _save();

      if (nbNouveauxResultats > 0) {
        // ★ v10.32 : invalider le cache Audit IA (sans recalcul immédiat)
        await IaAuditCacheService().invalidate();

        // ★ v9.93 POINT 4 : Détection journée atypique avant le gradient
        // Garde-fous stricts pour éviter le sur-apprentissage :
        //   1. Seuil très élevé : > 85% d'échecs ET >= 8 courses
        //   2. Les résultats bruts sont TOUJOURS enregistrés — seul le gradient est réduit
        //   3. Max 2 journées atypiques par mois — au-delà, gradient normal
        //   4. Log obligatoire dans le journal IA
        final facteurGradient = _calculerFacteurJourneeAtypique(
            pronosticsJour, now);

        // ★ §4 : V6 remplace le gradient et le par-discipline. Le facteur
        //   atypique est journalisé mais non appliqué (optimum unique).
        await _apprendreV6(facteurAtypique: facteurGradient);
      } else {
        if (kDebugMode) {
          debugPrint('[AnalyseJournée] Apprentissage ignoré : 0 nouveaux résultats '
              '(nbFutures=$nbCoursesFutures, nbAttente=$nbSansResultat, '
              'déjàTraités=$dejaResultat)');
        }
      }

      // ═══════════════════════════════════════════════════════════════════════
      //  ★ A4-T3 — PROTECTION 1 : CALIBRATION SOUS CONDITION DE NOUVEAU RÉSULTAT.
      //
      //  DÉFAUT MESURÉ (avant correction) : cet appel était HORS du
      //  `if (nbNouveauxResultats > 0)` ci-dessus. À zéro nouveau résultat, il
      //  réécrivait pourtant deux paramètres d'apprentissage :
      //    • `_poids.calibrationScore` (l.4160) — une simple répétition
      //      d'analyse écrasait la valeur APPRISE par la valeur neutre 50.0
      //      (mesuré : 68.3125 → 50.0) ;
      //    • `_poids.correlations` (l.4227, via l.4167) — réécriture intégrale
      //      du dictionnaire de corrélations (mesuré : 171 paires réécrites
      //      dès 20 résultats, la garde l.4180 `avecScores.length < 20` étant
      //      franchie).
      //
      //  La condition ajoutée est EXACTEMENT celle qui garde déjà le gradient
      //  et l'apprentissage par discipline (l.4947). Aucune formule, aucun
      //  taux d'apprentissage, aucun seuil n'est modifié : on conditionne
      //  l'APPEL, jamais son contenu. Sur un nouveau résultat, le comportement
      //  est strictement identique à avant.
      // ═══════════════════════════════════════════════════════════════════════
      if (nbNouveauxResultats > 0) {
        await _mettreAJourCalibration();
      }

      // ★ Fix v9.6 : fusionner pronostics IA du jour + paris manuels
      // ★★ MANDAT 24/12 — CONSTAT A07 : RÉUSSITE SPORTIVE ≠ RÉUSSITE DU PARI.
      //
      //   DÉFAUT MESURÉ (témoin `mandat2312_a07_isCorrect_sportif_ou_pari_test`,
      //   sur ce chemin exact) : `isCorrect` valait
      //        p.rangFavoriIaDansArrivee != null && p.rangFavoriIaDansArrivee! <= 3
      //   soit « le favori IA est dans le TOP 3 réel » — un indicateur
      //   SPORTIF, indépendant du TYPE de pari conseillé. Un Simple Gagnant
      //   dont le cheval finit 2ᵉ était ainsi publié GAGNÉ (nbGagnes=1,
      //   taux 100 %) alors qu'il est PERDANT au sens des règles PMU.
      //
      //   CE QUI CHANGE, ET RIEN DE PLUS : la QUALIFICATION de la réussite
      //   pour les STATISTIQUES PAR TYPE DE PARI. `_estBonConseilParType()`
      //   —  mécanisme existant et validé (ARB-57), qui applique les règles
      //   officielles de chaque type (Simple Gagnant = 1ᵉʳ, Couplé Gagnant =
      //   top 2, Couplé Placé = top 3, Tiercé = 2 des 3, Quarté+ = 3 des 4,
      //   Quinté+ = 4 des 5, et le verdict de place réglementaire pour les
      //   paris placés) — remplace cette expression.
      //
      //   NE SONT PAS MODIFIÉS : `rangFavoriIaDansArrivee`,
      //   `nbTop3DansArriveeReelle`, `nbTop5DansArriveeReelle`,
      //   `scorePerformance`, l'apprentissage TOP 3, le gradient, les poids,
      //   les seuils, l'ELO, les formules, le classement des chevaux — donc
      //   AUCUN indicateur SPORTIF n'est touché, et l'apprentissage ne reçoit
      //   aucun de ces champs (`_statsTypes` n'est lu par aucun mécanisme
      //   d'apprentissage : 15 occurrences, toutes internes, 2 lecteurs
      //   d'affichage). Aucun historique n'est recalculé : la correction ne
      //   vaut que pour les contributions produites à partir de maintenant.
      final statsIa = pronosticsJour
          .where((p) => p.resultatsReels && p.typePariConseille != null &&
                        p.typePariConseille!.isNotEmpty)
          .map((p) => <String, dynamic>{
            'typePari':  p.typePariConseille,
            'isCorrect': _estBonConseilParType(p, p.typePariConseille!),
            'gainNet':   0.0,
          }).toList();
      final statsManuel = predictionsUtilisateur ?? [];
      final statsFusionnees = [...statsManuel, ...statsIa];
      if (statsFusionnees.isNotEmpty) {
        await mettreAJourStatsTypes(statsFusionnees);
      }

      // ★ v9.95 : Précision IA par type — SOURCE UNIQUE, SANS DOUBLE-COMPTAGE
      // On passe UNIQUEMENT les pronostics nouvellement résolus dans CETTE passe
      // (nouveauxResolusParPasse). L'ancien code utilisait sourceResolus = tous
      // les résolus du jour, ce qui recomptait les résultats déjà comptés lors
      // des passes précédentes (via enregistrerResultat ou une passe antérieure
      // d'analyseJourneeComplete), gonflant les compteurs ×2 ou plus dans
      // historiqueComplet pour tous les types de paris.
      // Si aucun nouveau résultat dans cette passe, on n'appelle pas
      // _mettreAJourPrecisionIA → pas de double-comptage.
      if (nouveauxResolusParPasse.isNotEmpty) {
        await _mettreAJourPrecisionIA(nouveauxResolusParPasse, now);
      }

      // ★ v9.6 : Sauvegarder la date de la dernière analyse pour le Worker Kotlin
      try {
        final prefsAnalyse = await SharedPreferences.getInstance();
        final dateStr =
            '${now.day.toString().padLeft(2, '0')}'
            '${now.month.toString().padLeft(2, '0')}'
            '${now.year}';
        await prefsAnalyse.setString('ia_derniere_analyse_v1', dateStr);
      } catch (_) {}

      // ── ÉTAPE 4 : Rapport journalier ──────────────────────────────────────
      onProgress?.call(++etape, 4, '📊 Calcul du rapport journalier…');
      final rapport = _calculerRapportJournalier(
          now, nbCoursesAnalysees, nbPronosticsAjoutes, nbCoursesEchouees);
      _ajouterRapport(rapport);
      await _save();
      // ★ R21 §7 — PERSISTANCE DU RAPPORT HEBDOMADAIRE.
      //
      //   DÉFAUT MESURÉ : `HippiqueWorker.envoyerRapportHebdomadaire()` lit
      //   `flutter.ia_rapport_hebdo_v1` pour construire le corps de la
      //   notification du lundi. Or AUCUN code Dart n'écrivait cette clé
      //   (`backup_service.dart:412` la documentait même comme « jamais
      //   écrite — clé orpheline »). Le Worker tombait donc systématiquement
      //   dans sa branche de repli et ne pouvait jamais produire le bilan
      //   chiffré prévu.
      //
      //   Aucun nouveau moteur statistique : on persiste EXACTEMENT la valeur
      //   rendue par `calculerRapportHebdo()`, qui existait déjà et n'était
      //   consommée que par l'écran Journal IA. Les noms de champs produits
      //   (`nbJours`, `tauxGagnant`, `totalCourses`, `meilleureDisc`,
      //   `semaine`) sont ceux que Kotlin lit — vérifié champ par champ.
      //
      //   Rien n'est inventé : si la semaine ne contient aucun rapport,
      //   `calculerRapportHebdo()` rend `null` et on n'écrit RIEN (le Worker
      //   conserve alors son message d'encouragement d'origine). Aucune
      //   valeur de remplissage n'est fabriquée.
      final hebdo = calculerRapportHebdo();
      if (hebdo != null) {
        final prefsHebdo = await SharedPreferences.getInstance();
        await prefsHebdo.setString('ia_rapport_hebdo_v1', jsonEncode(hebdo));
      }
      notifyListeners();

      // ★ v5.0 : poidsFinaux inclut les 10 critères adaptatifs
      // ★ v9.0 audit : complet sur 17 critères (terrain/divergence/poidsRel/progression manquaient)
      // ★ v9.95 audit : complet sur 19 critères (mouvCote R + placeDepart S manquaient)
      final poidsFinaux = {
        'forme':       _poids.forme,
        'gains':       _poids.gains,
        'record':      _poids.record,
        'cote':        _poids.cote,
        'constance':   _poids.constance,
        'victoires':   _poids.victoires,
        'discipline':  _poids.discipline,
        'distSpec':    _poids.distSpec,
        'jockey':      _poids.jockey,
        'repos':       _poids.repos,
        'hippo':       _poids.hippo,       // ★ v7.0
        'entraineur':  _poids.entraineur,  // ★ v8.0
        'elo':         _poids.elo,         // ★ v8.0
        'terrain':     _poids.terrain,     // ★ v9.0
        'divergence':  _poids.divergence,  // ★ v9.0
        'poidsRel':    _poids.poidsRel,    // ★ v9.0
        'progression': _poids.progression, // ★ v9.0
        'mouvCote':    _poids.mouvCote,    // ★ v9.92
        'placeDepart': _poids.placeDepart, // ★ v9.93
      };

      // Message résumé
      String? messageInfo;
      if (nbNouveauxResultats > 0) {
        messageInfo = '✅ $nbNouveauxResultats résultat(s) comparés'
            '${nbSansResultat > 0 ? ' · $nbSansResultat en attente PMU' : ''}'
            '${nbCoursesFutures > 0 ? ' · $nbCoursesFutures futures ignorées' : ''}';
      } else if (nbSansResultat > 0) {
        messageInfo = '⏳ $nbSansResultat course(s) passées — résultats PMU pas encore publiés. Réessayez après 20h.';
      } else if (nbCoursesFutures > 0 && nbCoursesAnalysees == 0) {
        messageInfo = 'ℹ️ Toutes les courses sont encore à venir ($nbCoursesFutures). Réessayez ce soir.';
      } else if (dejaResultat > 0 && nbNouveauxResultats == 0) {
        messageInfo = '✅ Les $dejaResultat résultats du $dateRefLog sont déjà enregistrés — IA à jour.';
      }

      return AnalyseJourneeResultat(
        succes: true,
        dateAnalysee: dateAnalyseReelle, // date réelle des courses, pas now
        nbCoursesAnalysees: nbCoursesAnalysees,
        nbNouveauxResultats: nbNouveauxResultats,
        nbPronosticsAjoutes: nbPronosticsAjoutes,
        nbCoursesEchouees: nbCoursesEchouees,
        nbCoursesFutures: nbCoursesFutures,
        nbSansResultat: nbSansResultat,
        coursesAnalysees: coursesAnalysees,
        erreurs: erreurs,
        poidsApres: poidsFinaux,
        nbMisesAJour: _poids.nbMisesAJour,
        rapport: rapport,
        messageErreur: messageInfo,
      );

    } catch (e) {
      if (kDebugMode) debugPrint('analyseJourneeComplete erreur: $e');
      return AnalyseJourneeResultat.erreur('Erreur inattendue : $e');
    }
  }

  // ── Calcul et persistance du rapport journalier ────────────────────────────

  RapportJournalier _calculerRapportJournalier(
      DateTime date, int nbCoursesAnalysees, int nbPronosticsAjoutes, int nbEchouees) {

    final dateDebut = DateTime(date.year, date.month, date.day);
    final dateFin   = dateDebut.add(const Duration(days: 1));

    final pronosticsJour = _pronostics.where((p) =>
        p.resultatsReels &&
        p.datePronostic.isAfter(dateDebut.subtract(const Duration(hours: 1))) &&
        p.datePronostic.isBefore(dateFin)).toList();

    final source = pronosticsJour.isNotEmpty
        ? pronosticsJour
        : _pronostics.where((p) => p.resultatsReels)
            .take(nbCoursesAnalysees > 0 ? nbCoursesAnalysees : 10).toList();

    int fg = 0, ft3 = 0, ft5 = 0, t3c = 0, t5c = 0;
    double totalScore = 0;
    int nbAvecResultat = 0;

    final Map<String, _DiscStats> discStats = {};
    // ★ v9.6 : Détail cours par course
    final List<CourseDetailRapport> coursesDetail = [];
    // ★ v9.6 : Stats par type de pari du jour
    final Map<String, _TypePariStats> typeStats = {};

    for (final p in source) {
      final rang  = p.rangFavoriIaDansArrivee;
      final score = p.scorePerformance ?? 0;
      totalScore += score;
      nbAvecResultat++;

      if (rang != null) {
        if (rang == 1) fg++;
        if (rang <= 3) ft3++;
        if (rang <= 5) ft5++;
      }
      if ((p.nbTop3DansArriveeReelle ?? 0) >= 2) t3c++;
      if ((p.nbTop5DansArriveeReelle ?? 0) >= 4) t5c++; // ★ v10.14 : seuil 4/5 (était 3/5)

      final disc = p.discipline.isNotEmpty ? p.discipline : 'Inconnu';
      discStats.putIfAbsent(disc, () => _DiscStats(disc));
      discStats[disc]!.add(rang, score);

      // ★ v9.6 : Construire le détail de cette course
      final topNIA = p.topNIA;
      final favori  = topNIA.isNotEmpty ? topNIA.first : null;
      final favori2 = topNIA.length >= 2 ? topNIA[1] : null; // ★ fix Couplé
      final scoreIaFavori = favori != null ? (p.scoresIA[favori] ?? 0.0) : 0.0;
      final noteC = rang == 1 ? '✅ Excellent'
          : rang != null && rang <= 3 ? '👍 Bon'
          : rang != null && rang <= 5 ? '➖ Moyen'
          : '⚠️ Faible';

      // Extraire l'heure depuis la clé (format R1C2_03052026)
      final heureC = p.datePronostic.hour > 0
          ? '${p.datePronostic.hour.toString().padLeft(2,'0')}:${p.datePronostic.minute.toString().padLeft(2,'0')}'
          : '';

      coursesDetail.add(CourseDetailRapport(
        courseKey:         p.courseKey,
        nomCourse:         p.nomCourse,
        hippodrome:        p.hippodrome,
        heure:             heureC,
        discipline:        p.discipline,
        typePariConseille: p.typePariConseille ?? '',
        favoriIaNumero:    favori,
        favoriIaNumero2:   favori2, // ★ fix Couplé : 2ème cheval IA
        favoriIaNom:       p.favoriIaNom, // ★ v9.6 nom du cheval favori
        scoreIA:           scoreIaFavori,
        arriveeReelle:     p.arriveeReelle ?? [],
        rangFavoriIa:      rang,
        nbTop3DansArrivee: p.nbTop3DansArriveeReelle ?? 0,
        nbTop5DansArrivee: p.nbTop5DansArriveeReelle ?? 0,
        scorePerformance:  score,
        noteCourseFlavour: noteC,
        // ★ ARB-57 : l'effectif RÉGLEMENTAIRE voyage avec le rapport pour que
        //   l'écran de performance applique le verdict placé correct.
        nbInscrits: p.nbInscrits,
        nbPartantsAnalyses: p.nbPartantsAnalyses,
        statutFavoriOfficiel: p.statutFavoriOfficiel,
      ));

      // ★ v9.6 : Alimenter les stats par type de pari
      final tp = p.typePariConseille ?? 'Inconnu';
      typeStats.putIfAbsent(tp, () => _TypePariStats(tp));
      typeStats[tp]!.add(rang, scoreIaFavori);
    }

    // Trier les courses par heure
    coursesDetail.sort((a, b) => a.heure.compareTo(b.heure));

    final scoreMoyen  = nbAvecResultat > 0 ? totalScore / nbAvecResultat : 0.0;
    final tauxGagnant = nbAvecResultat > 0 ? fg / nbAvecResultat * 100    : 0.0;

    final parDiscipline = discStats.values
        .map((ds) => StatsDisciplineJour(
              discipline:    ds.discipline,
              nbCourses:     ds.nb,
              favoriGagnant: ds.fg,
              favoriTop3:    ds.ft3,
              favoriTop5:    ds.ft5,
              scoreMoyen:    ds.nb > 0 ? ds.totalScore / ds.nb : 0,
            ))
        .toList();

    // ★ v9.6 : Convertir typeStats en StatsTypePariJour
    final parTypePari = typeStats.values
        .map((ts) => StatsTypePariJour(
              typePari:        ts.type,
              nbPronostiques:  ts.nb,
              nbFavoriTop3:    ts.ft3,
              nbFavoriGagnant: ts.fg,
              scoreMoyen:      ts.nb > 0 ? ts.totalScore / ts.nb : 0,
            ))
        .toList()
      ..sort((a, b) => a.typePari.compareTo(b.typePari));

    final note = RapportJournalier.calculerNote(tauxGagnant, scoreMoyen);

    return RapportJournalier(
      date:                date,
      nbCoursesAnalysees:  nbCoursesAnalysees,
      nbAvecResultat:      nbAvecResultat,
      nbPronosticsAjoutes: nbPronosticsAjoutes,
      favoriGagnant:       fg,
      favoriTop3:          ft3,
      favoriTop5:          ft5,
      top3Correct2sur3:    t3c,
      top5Correct4sur5:    t5c, // ★ v10.14 : seuil 4/5
      scoreMoyenJour:      scoreMoyen,
      parDiscipline:       parDiscipline,
      nbMisesAJourPoids:   _poids.nbMisesAJour,
      heureAnalyse:        DateTime.now(),
      coursesDetail:       coursesDetail,
      parTypePari:         parTypePari,
      // ★ v87 audit : inclure les 11 critères dans le rapport (hippo manquait)
      // ★ v9.0 audit : complet sur 17 critères (entraineur/elo/terrain/divergence/poidsRel/progression manquaient)
      // ★ v9.95 audit : complet sur 19 critères (mouvCote R + placeDepart S manquaient)
      poidsApres: {
        'forme':       _poids.forme,
        'gains':       _poids.gains,
        'record':      _poids.record,
        'cote':        _poids.cote,
        'constance':   _poids.constance,
        'victoires':   _poids.victoires,
        'discipline':  _poids.discipline,
        'distSpec':    _poids.distSpec,
        'jockey':      _poids.jockey,
        'repos':       _poids.repos,
        'hippo':       _poids.hippo,       // ★ v7.0
        'entraineur':  _poids.entraineur,  // ★ v8.0
        'elo':         _poids.elo,         // ★ v8.0
        'terrain':     _poids.terrain,     // ★ v9.0
        'divergence':  _poids.divergence,  // ★ v9.0
        'poidsRel':    _poids.poidsRel,    // ★ v9.0
        'progression': _poids.progression, // ★ v9.0
        'mouvCote':    _poids.mouvCote,    // ★ v9.92
        'placeDepart': _poids.placeDepart, // ★ v9.93
      },
      nbCoursesEchouees:   nbEchouees,
      noteJournee:         note,
    );
  }

  void _ajouterRapport(RapportJournalier rapport) {
    // Remplacer le rapport du même jour s'il existe déjà
    _rapports.removeWhere((r) =>
        r.date.year  == rapport.date.year &&
        r.date.month == rapport.date.month &&
        r.date.day   == rapport.date.day);
    _rapports.add(rapport);
    // Garder les _maxRapports jours les plus récents (on garde les derniers insérés)
    if (_rapports.length > _maxRapports) {
      _rapports.removeAt(0); // supprimer le plus ancien
    }
  }

  // ── Helpers : noms lisibles ────────────────────────────────────────────────

  // ══════════════════════════════════════════════════════════════════════════
  //  `_labelCritere` (version texte) SUPPRIMÉE — chantier V6.
  //
  //  Elle ne servait qu'à `_genererDiagnosticGlobal`, elle-même supprimée.
  //  La table de libellés EXISTE TOUJOURS, mais là où elle est utile :
  //  `JournalEntree._labelCritere` (ia_memory_models.dart) et les écrans.
  //  Dupliquer la table ici entretenait deux sources divergentes.
  // ══════════════════════════════════════════════════════════════════════════


  // ══════════════════════════════════════════════════════════════════════════
  //  `_nomLisibleDiscipline` SUPPRIMÉE (chantier V6, clôture BLOC 1).
  //
  //  Aucun appelant. Le libellé lisible des disciplines est rendu côté
  //  présentation (ex. lib/screens/ia_perf_secondary_widgets.dart, qui porte
  //  déjà « 🏇 Trot Attelé »), et la normalisation d'identifiant se fait dans
  //  `IaPoidsAdaptatifs.normaliseDiscipline()` / `lib/utils/discipline_utils.dart`.
  //  La conserver aurait maintenu une TROISIÈME table de libellés à
  //  synchroniser. Rien n'est perdu : les mêmes quatre disciplines restent
  //  couvertes par le reste du code.
  // ══════════════════════════════════════════════════════════════════════════


  static double _median(List<double> list) {
    if (list.isEmpty) return 0;
    final sorted = List<double>.from(list)..sort();
    final mid = sorted.length ~/ 2;
    return sorted.length.isOdd ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2;
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  `_interpreterRegles` SUPPRIMÉE — chantier V6.
  //
  //  Elle traduisait trois taux bruts (« favori gagne », « mauvais classement »,
  //  « top3 corrects ») en une phrase d'appréciation. Ses appelants étaient
  //  `_apprendreReglesBase` et `_genererDiagnosticGlobal`, tous deux supprimés.
  //
  //  ⚠️ CE N'EST PAS UNE PERTE DE DIAGNOSTIC : l'appréciation qu'elle rendait
  //  était produite par un heuristique à seuils fixes (0,35 / 0,25 / 0,4 / 0,5)
  //  sans fondement estimé. V6 publie à la place des grandeurs mesurées
  //  (θ, σ, z, convergence) dans `JournalEntree.diagnosticV6`, et les
  //  statistiques agrégées restent calculées par `calculerStats()` et
  //  `RapportJournalier`. Aucune décision du moteur ne la lisait.
  // ══════════════════════════════════════════════════════════════════════════


  // ══════════════════════════════════════════════════════════════════════════
  //  `_genererDiagnosticGlobal` SUPPRIMÉE (chantier V6, clôture BLOC 1).
  //
  //  Elle produisait le diagnostic TEXTE du pas de gradient : « Gradient sur N
  //  courses — Bons/Mauvais », puis une ligne par critère au format
  //  « <emoji> <label> : <v>% (<d>%) ». Ses deux consommateurs ont disparu :
  //    • `_apprendreParGradient` (supprimée avec le passage à V6) ;
  //    • les tests d'audit, qui découpaient ces lignes par EXPRESSION
  //      RÉGULIÈRE sur des libellés d'affichage — dépendance fragile.
  //
  //  REMPLACÉE PAR : `DiagnosticV6` / `DiagnosticCritereV6`
  //  (lib/services/diagnostic_v6.dart), publiés STRUCTURÉS dans
  //  `JournalEntree.diagnosticV6`. Les tests et les outils du BLOC 2 lisent
  //  désormais des champs typés : θ, σ, z, poids avant/après, variation,
  //  saturation, effet de projection, motif d'indétermination.
  //
  //  CONSERVÉ : `_interpreterRegles` (utilisée ailleurs) et `_labelCritere`.
  // ══════════════════════════════════════════════════════════════════════════


  // ── Stats par type de pari (alias pour la compatibilité) ──────────────────

  /// Recalcule les statistiques par type de pari.
  ///
  /// [source] — nom du PRODUCTEUR de cette contribution. Quand il est fourni,
  /// la contribution de ce producteur est remplacée par celle-ci, celle des
  /// AUTRES producteurs est conservée, et `_statsTypes` est la somme de
  /// toutes. Sans [source], le comportement historique est strictement
  /// conservé : `clear` global puis recalcul depuis [predictions] seule.
  Future<void> mettreAJourStatsTypes(
    List<Map<String, dynamic>> predictions, {
    String? source,
  }) async {
    // ★ MANDAT 23/12 — LE NUMÉRO DE SÉQUENCE EST PRIS ICI, AVANT TOUT `await`.
    //
    //   C'est la TOTALITÉ de la garde d'ordre : prélever le numéro avant
    //   `await _load()` garantit que l'ordre des numéros est celui de l'ORDRE
    //   D'APPEL de l'appelant — pas celui de la reprise après suspension.
    //   Sans cela, un appel ancien qui reprend après un appel récent
    //   écraserait la contribution valide (défaut mesuré, voir la
    //   déclaration de `_compteurSequenceStats`).
    final int maSequence = ++_compteurSequenceStats;

    // ★ MANDAT 23/12 — GÉNÉRATION DE CACHE : UNE ÉCRITURE ANTÉRIEURE À UN
    //   RESET NE RESSUSCITE PAS LES DONNÉES SUPPRIMÉES.
    //
    //   `executerResetComplet()` incrémente `_generationCache` : tout appel
    //   parti AVANT le reset et qui reprend APRÈS ne doit plus rien appliquer
    //   en RAM (sinon les statistiques effacées réapparaissent à l'écran, et
    //   la sauvegarde suivante les réécrit sur le disque). Le mécanisme
    //   existait déjà (`_ecrireProtege` s'en sert) : on le réutilise ici
    //   plutôt que d'en inventer un second.
    final int generationCacheAuDepart = _generationCache;

    await _load();

    if (_resetEnCours || generationCacheAuDepart != _generationCache) {
      if (kDebugMode) {
        debugPrint('[IaMemory] ⏭️ mise à jour des stats par type abandonnée : '
            'un reset est intervenu (génération $generationCacheAuDepart→'
            '$_generationCache)');
      }
      return;
    }

    // ── Construction de la contribution de CE producteur ────────────────────
    // Chaque entrée retenue garde son IDENTITÉ (`cleIdentite`), pour que le
    // même pari transmis par DEUX producteurs (profil + suivi lié) ne compte
    // qu'une fois. Sans identité (appels de test historiques), chaque entrée
    // est distincte — comportement d'origine.
    final List<_EntreeStatType> contribution = <_EntreeStatType>[];
    for (final pred in predictions) {
      final type      = pred['typePari'] as String? ?? 'Inconnu';
      final isCorrect = pred['isCorrect'] as bool?;   // null = en attente
      final gainNet   = (pred['gainNet'] as num?)?.toDouble() ?? 0.0;

      // On ne compte que les paris avec un résultat connu (pas les "en attente")
      if (isCorrect == null) continue;

      contribution.add(_EntreeStatType(
        typePari: type,
        isCorrect: isCorrect,
        gainNet: gainNet,
        cleIdentite: pred['cleIdentite'] as String?,
      ));
    }

    // ★ MANDAT 23/12 — GARDE D'ORDRE : UNE ÉCRITURE PÉRIMÉE N'ÉCRASE PAS UNE
    //   CONTRIBUTION PLUS RÉCENTE DU MÊME PRODUCTEUR.
    //
    //   Ici, et pas plus tôt : entre `await _load()` et ce point il n'y a
    //   AUCUN `await`, donc la vérification et l'application sont
    //   indissociables — aucun autre appel ne peut s'intercaler.
    //
    //   Ce qui est comparé est le numéro d'appel, prélevé AVANT tout `await` :
    //   si un appel plus récent (numéro supérieur) a déjà été appliqué pour ce
    //   producteur, celui-ci est périmé et n'écrit rien.
    final String cleProducteur = source ?? kSourceHeritage;
    final int? dernierApplique = _derniereSequenceAppliquee[cleProducteur];
    if (dernierApplique != null && maSequence < dernierApplique) {
      if (kDebugMode) {
        debugPrint('[IaMemory] ⏭️ contribution PÉRIMÉE ignorée pour « '
            '$cleProducteur » (séquence $maSequence < $dernierApplique) — '
            'la contribution plus récente reste en place');
      }
      return;
    }
    _derniereSequenceAppliquee[cleProducteur] = maSequence;
    // ★ L'état vient de changer : toute écriture partie AVANT ce point ne doit
    //   plus publier sa paire ventilation/agrégat (voir `_generationStatsAppliquee`).
    _generationStatsAppliquee++;

    // ── Cas SANS source : comportement HISTORIQUE, au caractère près ────────
    //
    //   Le contrat épinglé par R7 / T6a / T6b / T6c / V12-L1 est :
    //   « clear() puis recalcul depuis la liste complète reçue ». On le garde
    //   exactement. La ventilation par source est remise à cet état unique.
    if (source == null) {
      _statsTypesParSource
        ..clear()
        ..[kSourceHeritage] = contribution;
      _statsTypes.clear();
      _recalculerStatsTypesDepuisLesSources();
      await _save();
      notifyListeners();
      return;
    }

    // ── Cas AVEC source : remplacement de SA seule contribution ─────────────
    //
    //   ⚠️ La contribution « héritage » (celle d'un appel sans source
    //      antérieur) est CONSERVÉE : elle n'est pas réécrite par un
    //      producteur nommé. On n'efface donc rien.
    //
    //   ★ MANDAT 24/12 — CONSTAT A06 : DÉCAISSEMENT PAR IDENTITÉ, JAMAIS PAR
    //     TYPE.
    //
    //   DÉFAUT MESURÉ (témoin `mandat2312_a06_perte_contributions_test`, T1) :
    //   après la publication globale (sans source) d'`analyseJourneeComplete`,
    //   l'héritage porte la TOTALITÉ de `statsFusionnees` — la part `profil`,
    //   la part `suivi_ia` ET les statistiques IA du jour (ces dernières sans
    //   `cleIdentite`). L'ancien décaissement retirait de l'héritage TOUTES
    //   les entrées des types fournis par le producteur nommé : la part
    //   `suivi_ia` (−10 €) et la statistique IA du jour disparaissaient donc
    //   à la première publication `profil`.
    //
    //   RÈGLE MÉTIER : une publication ne supprime jamais la contribution
    //   valide d'un autre producteur, même sur le même type de pari, et
    //   l'absence de `cleIdentite` n'autorise aucun effacement.
    //
    //   Ce qui est retiré de l'héritage est donc EXACTEMENT ce que ce
    //   producteur republie : les entrées dont l'IDENTITÉ figure dans sa
    //   contribution (même ticket, même identité ⇒ une seule comptée).
    //   Une entrée d'identité différente, ou sans identité, est CONSERVÉE.
    final Set<String> identitesFournies = <String>{
      for (final _EntreeStatType e in contribution)
        if (e.cleIdentite != null) e.cleIdentite!,
    };
    final List<_EntreeStatType>? herite = _statsTypesParSource[kSourceHeritage];
    if (herite != null && identitesFournies.isNotEmpty) {
      final List<_EntreeStatType> restantes = herite
          .where((e) =>
              e.cleIdentite == null || !identitesFournies.contains(e.cleIdentite))
          .toList();
      if (restantes.isEmpty) {
        _statsTypesParSource.remove(kSourceHeritage);
      } else {
        _statsTypesParSource[kSourceHeritage] = restantes;
      }
    }
    _statsTypesParSource[source] = contribution;
    _statsTypes.clear();
    _recalculerStatsTypesDepuisLesSources();
    await _save();
    notifyListeners();
  }

  // ── Sérialisation de la ventilation par producteur ───────────────────────
  //
  //  Format écrit sous `ia_stats_types_sources_v1` :
  //
  //    {"v":1,"sources":{"<producteur>":[{"tp":"…","ok":1,"gn":-10.0,
  //                                       "ci":"identité"} , …], …}}
  //
  //  · `tp` = type de pari, `ok` = 1 si le pari est gagné (0 sinon),
  //    `gn` = gain net de CE ticket, `ci` = clé d'identité (absente si nulle).
  //  · Les producteurs sont écrits dans un ordre TRIÉ : le contenu sur le
  //    disque est donc déterministe, ce qui rend la migration idempotente
  //    vérifiable au caractère près (témoin V6).
  //  · AUCUNE ligne d'agrégat n'est écrite ici : la ventilation ne contient
  //    que des contributions de tickets. L'agrégat reste, lui, dans
  //    `ia_stats_types_v1`, au format historique INCHANGÉ.
  Map<String, dynamic> _encoderVentilationStats() {
    final List<String> noms = _statsTypesParSource.keys.toList()..sort();
    final Map<String, dynamic> sources = <String, dynamic>{};
    for (final String nom in noms) {
      sources[nom] = _statsTypesParSource[nom]!
          .map((e) => <String, dynamic>{
                'tp': e.typePari,
                'ok': e.isCorrect ? 1 : 0,
                'gn': e.gainNet,
                if (e.cleIdentite != null) 'ci': e.cleIdentite,
              })
          .toList();
    }
    return <String, dynamic>{'v': 1, 'sources': sources};
  }

  /// Décode la ventilation persistée et remplit `_statsTypesParSource`.
  ///
  /// Retourne `true` si au moins une source non vide a été relue — c'est ce
  /// booléen qui décide de l'état : ventilation présente (elle est
  /// l'information détaillée, donc autoritaire) ou absente (reprise de
  /// l'ancien agrégat, voir `_reprendreHeritageDepuisAgregat`).
  ///
  /// Une entrée illisible est ignorée SANS FABRICATION : on ne complète jamais
  /// par une valeur devinée.
  bool _decoderVentilationStats(String brut) {
    _statsTypesParSource.clear();
    bool auMoinsUneSource = false;
    try {
      final dynamic racine = json.decode(brut);
      if (racine is! Map<String, dynamic>) return false;
      // ★ AUDIT 24/12/2026 — CONSTAT A05, contrôle de VERSION du format.
      //   Le format écrit porte `'v': 1`. Une version DIFFÉRENTE est un format
      //   inconnu : on refuse de l'interpréter (retour false ⇒ l'appelant
      //   retombe sur l'agrégat hérité) plutôt que de deviner des champs.
      // ★★ CONTRÔLE INDÉPENDANT 25/12/2026 — CONSTAT A05, seconde passe.
      //    `version.toInt() != 1` acceptait `1.9` (toInt() → 1) : une version
      //    DÉCIMALE était validée comme si elle valait 1. On compare la
      //    valeur NUMÉRIQUE EXACTE avant toute conversion : seule 1 (ou 1.0)
      //    est ce format. Toute valeur fractionnaire, non finie ou d'un autre
      //    type est un format inconnu ⇒ refusé.
      final dynamic version = racine['v'];
      if (version is! num || !version.isFinite || version != 1) return false;
      final dynamic src = racine['sources'];
      if (src is! Map<String, dynamic>) return false;
      for (final MapEntry<String, dynamic> entree in src.entries) {
        final dynamic liste = entree.value;
        if (liste is! List) continue;
        final List<_EntreeStatType> contributions = <_EntreeStatType>[];
        for (final dynamic e in liste) {
          if (e is! Map<String, dynamic>) continue;
          final dynamic tp = e['tp'];
          if (tp is! String || tp.isEmpty) continue;
          final dynamic gn = e['gn'];
          if (gn is! num) continue;
          // ★ AUDIT 24/12/2026 — MANDAT RÉSIDUEL, CONSTAT A05.
          //   « (e['ok'] as num?)?.toInt() != 0 » rendait `true` quand `ok`
          //   était ABSENT ou NUL (null != 0 est vrai en Dart) : une entrée
          //   sans résultat était donc relue comme une RÉUSSITE.
          //   Ici, seule une valeur réellement égale à 1 est une réussite et
          //   seule une valeur réellement égale à 0 est une défaite ; toute
          //   autre valeur (absente, nulle, non numérique, hors 0/1) est
          //   IGNORÉE — on ne fabrique ni réussite ni défaite.
          // ★★ CONTRÔLE INDÉPENDANT 25/12/2026 — CONSTAT A05, seconde passe.
          //    `ok.toInt()` était appliqué AVANT la validation : `1.8` → 1
          //    (réussite FABRIQUÉE), `0.7` → 0 (échec fabriqué), `-0.5` → 0.
          //    La valeur numérique EXACTE est désormais confrontée à {0, 1}
          //    avant toute conversion : seules 0 et 1 (y compris leurs
          //    représentations `0.0` / `1.0`) sont des codes de résultat.
          //    Toute valeur fractionnaire, négative, non finie, absente, nulle
          //    ou non numérique est IGNORÉE — aucune réussite ni défaite
          //    n'est fabriquée.
          final dynamic ok = e['ok'];
          if (ok is! num || !ok.isFinite || (ok != 0 && ok != 1)) continue;
          final dynamic ci = e['ci'];
          contributions.add(_EntreeStatType(
            typePari: tp,
            isCorrect: ok == 1,
            gainNet: gn.toDouble(),
            cleIdentite: ci is String ? ci : null,
          ));
        }
        if (contributions.isNotEmpty) {
          _statsTypesParSource[entree.key] = contributions;
          auMoinsUneSource = true;
        }
      }
    } catch (_) {
      _statsTypesParSource.clear();
      return false;
    }
    return auMoinsUneSource;
  }

  /// Reprise d'un ANCIEN agrégat : la ventilation par producteur n'existe pas.
  ///
  /// ⚠️ AUCUNE ventilation historique n'est fabriquée. On ne saurait pas dire
  ///    quelle part revient à `profil`, à `suivi_ia` ou à l'analyse — l'inventer
  ///    serait une donnée fausse. L'agrégat est donc reporté TEL QUEL dans la
  ///    seule source qui ne prétend rien : `kSourceHeritage`
  ///    (« contribution antérieure, producteur inconnu »).
  ///
  /// La resynthèse est EXACTE : `ng` entrées gagnées, `np` entrées perdues,
  /// complétées à `nj`, et le gain net total porté par la première entrée.
  /// La somme redonne donc, au centime près, la ligne d'agrégat d'origine —
  /// ni perte, ni duplication.
  ///
  /// Durée de vie de cet héritage (voir `mettreAJourStatsTypes`) : il est
  /// conservé pour tout type qu'aucun producteur nommé ne mentionne, et il est
  /// remplacé, POUR CE TYPE seulement, dès qu'un producteur nommé fournit sa
  /// propre liste — ce qui empêche le double comptage sans jamais effacer un
  /// type tiers.
  void _reprendreHeritageDepuisAgregat() {
    if (_statsTypes.isEmpty) return;
    final List<_EntreeStatType> heritees = <_EntreeStatType>[];
    final List<String> types = _statsTypes.keys.toList()..sort();
    for (final String type in types) {
      final StatsTypePari s = _statsTypes[type]!;
      final int gagnes = s.nbGagnes < 0 ? 0 : s.nbGagnes;
      final int perdus = s.nbPerdus < 0 ? 0 : s.nbPerdus;
      final int jouesBrut = s.nbJoues < 0 ? 0 : s.nbJoues;
      // Le nombre d'entrées reconstituées couvre TOUJOURS gagnés + perdus :
      // un agrégat dont `nj` serait inférieur à `ng + np` (écrit par une
      // version ancienne) ne doit pas perdre de tickets à la reprise.
      final int sommeNgNp = gagnes + perdus;
      final int joues = sommeNgNp > jouesBrut ? sommeNgNp : jouesBrut;
      int reste = joues;
      int restantGagnes = gagnes;
      final int indexPremiere = heritees.length;
      while (reste > 0) {
        final bool ok = restantGagnes > 0;
        if (ok) restantGagnes--;
        heritees.add(_EntreeStatType(
          typePari: type,
          isCorrect: ok,
          gainNet: 0.0,
        ));
        reste--;
      }
      // Tout le gain net est porté par la PREMIÈRE entrée du type : la somme
      // des contributions reste exactement égale à l'agrégat lu.
      if (heritees.length > indexPremiere && s.gainNet != 0.0) {
        final _EntreeStatType premiere = heritees[indexPremiere];
        heritees[indexPremiere] = _EntreeStatType(
          typePari: type,
          isCorrect: premiere.isCorrect,
          gainNet: s.gainNet,
        );
      }
    }
    if (heritees.isNotEmpty) {
      _statsTypesParSource[kSourceHeritage] = heritees;
    }
  }

  /// Recalcule `_statsTypes` comme la SOMME des contributions, DÉDOUBLONNÉE
  /// par identité de ticket.
  ///
  /// Un même pari (même `cleIdentite`) transmis par le profil ET par le suivi
  /// lié n'est compté qu'UNE fois : c'est la règle « profil et suivi liés
  /// comptent une fois ». Deux tickets réellement distincts (clés distinctes)
  /// comptent deux fois. Une entrée SANS identité est toujours comptée : on
  /// ne peut pas prouver qu'elle est un doublon, et l'écarter fausserait le
  /// dénombrement des appels historiques.
  ///
  /// Aucun type n'est créé s'il n'apparaît dans aucune source : un état « en
  /// attente » ne produit toujours aucune ligne.
  void _recalculerStatsTypesDepuisLesSources() {
    _statsTypes.clear();
    final Set<String> identitesVues = <String>{};
    // Parcours dans un ordre DÉTERMINÉ (nom de source trié) : la première
    // occurrence d'une identité gagne, toujours la même quel que soit l'ordre
    // d'écriture des producteurs.
    final List<String> noms = _statsTypesParSource.keys.toList()..sort();
    for (final String nom in noms) {
      for (final _EntreeStatType e in _statsTypesParSource[nom]!) {
        final String? cle = e.cleIdentite;
        if (cle != null) {
          if (identitesVues.contains(cle)) continue; // déjà compté ailleurs
          identitesVues.add(cle);
        }
        final StatsTypePari? existant = _statsTypes[e.typePari];
        if (existant == null) {
          _statsTypes[e.typePari] = StatsTypePari(
            typePari: e.typePari,
            nbJoues:  1,
            nbGagnes: e.isCorrect ? 1 : 0,
            nbPerdus: e.isCorrect ? 0 : 1,
            gainNet:  e.gainNet,
          );
        } else {
          existant.nbJoues++;
          if (e.isCorrect) {
            existant.nbGagnes++;
          } else {
            existant.nbPerdus++;
          }
          existant.gainNet += e.gainNet;
        }
      }
    }
  }

  // ── ★ MANDAT 23/12 — RÉCONCILIATION DE L'AGRÉGAT AU CHARGEMENT ───────────
  //
  //  DÉFAUT MESURÉ (témoin consolidé, I4) : après une coupure entre les deux
  //  écritures de la paire, `_load()` relisait la ventilation (autoritaire) et
  //  reconstruisait `_statsTypes` depuis elle — mais la clé d'AGRÉGAT restait
  //  sur le disque à sa valeur ANCIENNE. La divergence était donc DURABLE
  //  jusqu'à la prochaine sauvegarde légitime, et un consommateur de l'agrégat
  //  (`BackupService.nbStatsTypes`, `backup_service.dart`) lisait l'état périmé
  //  pendant que l'écran affichait l'état juste.
  //
  //  REMÈDE, et rien de plus : comparer l'agrégat du disque à la reconstruction
  //  et ne le réécrire QUE s'il diverge réellement.
  //    · CONDITIONNELLE  — aucune écriture si la paire est déjà cohérente ;
  //    · IDEMPOTENTE     — la valeur écrite est exactement la reconstruction ;
  //    · SÉRIALISÉE      — passe par `_executerDansPaireStats`, donc jamais au
  //                        milieu d'une autre écriture de la paire ;
  //    · PROTÉGÉE        — passe par `_ecrireProtege` (barrière de reset) et
  //                        par la garde de génération (aucun état plus récent
  //                        n'est écrasé) ;
  //    · AUCUNE contribution de producteur n'est touchée : on n'écrit que
  //      l'agrégat, jamais `_statsTypesParSource` ni la clé de ventilation ;
  //    · JAMAIS depuis une ventilation invalide : cette méthode n'est appelée
  //      que dans la branche où `_decoderVentilationStats` a rendu `true`.

  /// Vrai si l'agrégat du disque est EXACTEMENT la reconstruction courante.
  ///
  /// Comparaison champ à champ (le texte JSON, lui, peut différer par sa
  /// ponctuation sans qu'aucune valeur ne change : on ne réécrit pas pour une
  /// virgule). Types manquants, types en trop, compteurs ou gain net
  /// différents ⇒ divergence.
  bool _paireVentilationAgregatCoherente(
      Map<String, StatsTypePari> agregatDisque) {
    if (agregatDisque.length != _statsTypes.length) return false;
    for (final MapEntry<String, StatsTypePari> e in _statsTypes.entries) {
      final StatsTypePari? d = agregatDisque[e.key];
      if (d == null) return false;
      if (d.nbJoues != e.value.nbJoues) return false;
      if (d.nbGagnes != e.value.nbGagnes) return false;
      if (d.nbPerdus != e.value.nbPerdus) return false;
      if ((d.gainNet - e.value.gainNet).abs() > 1e-9) return false;
    }
    return true;
  }

  /// ★ Vrai si la dernière réconciliation de l'agrégat a ÉCHOUÉ. Diagnostic :
  ///   aucune décision de l'IA n'en dépend.
  bool _agregatReconciliationEchouee = false;
  bool get agregatReconciliationEchouee => _agregatReconciliationEchouee;

  Future<void> _reconcilierAgregatDepuisLaVentilation(
      Map<String, StatsTypePari> agregatDisque) async {
    if (_resetEnCours) return;
    if (_paireVentilationAgregatCoherente(agregatDisque)) {
      // Paire déjà cohérente : AUCUNE écriture (exigence de non-nuisance).
      return;
    }
    final int generationAuDepart = _generationStatsAppliquee;
    final List<String> agregatRepare = _statsTypes.values
        .map((s) => json.encode(s.toJson()))
        .toList();
    if (kDebugMode) {
      debugPrint('[IaMemory] 🔧 agrégat divergent au chargement — réparation '
          'depuis la ventilation (${agregatRepare.length} type(s))');
    }
    await _ecrireProtege((p) async {
      await _executerDansPaireStats(() async {
        // Garde A — un reset est en cours : rien n'est réécrit.
        if (_resetEnCours) return;
        // Garde B — un état PLUS RÉCENT a été appliqué pendant la lecture :
        //   sa propre sauvegarde écrira la paire ; écrire ici l'écraserait.
        if (generationAuDepart != _generationStatsAppliquee) return;
        final bool ecrit = await p.setStringList(_statsTypesKey, agregatRepare);
        if (!ecrit) _refusEcritureObserve = true;
        if (ecrit) {
          // ★★ MANDAT 23/12 (suite) — G6-D : la réparation a RÉUSSI ; l'agrégat
          //    disque est désormais exactement la reconstruction depuis la
          //    ventilation valide — la cohérence est ÉTABLIE, l'indicateur de
          //    divergence (état COURANT) retombe.
          _paireStatsDivergente = false;
          // ★★ MANDAT 23/12 (suite) — §4.3 : `_agregatReconciliationEchouee`
          //    décrit lui aussi un état COURANT (le dernier échec de
          //    réconciliation). La réparation vient d'aboutir ET d'être
          //    vérifiée (le magasin a rendu `true`) : l'erreur est OBSOLÈTE.
          //    La confondre avec l'historique des incidents ferait annoncer à
          //    `BackupService` un échec qui n'existe plus. Les journaux, eux,
          //    ne sont PAS touchés (traces, debugPrint, compteurs).
          _agregatReconciliationEchouee = false;
        }
        if (!ecrit) {
          _agregatReconciliationEchouee = true;
          // La SOURCE VALIDE est conservée (la ventilation reste autoritaire
          // et n'est jamais touchée). L'agrégat périmé ne doit pas être
          // exploité comme s'il était valide : on tente de le RETIRER. Il ne
          // peut pas être regretté — la ventilation, elle, subsiste et
          // `_load()` la relit en priorité.
          final bool retire = await p.remove(_statsTypesKey);
          if (!retire) _refusEcritureObserve = true;
          if (!retire) {
            _paireStatsDivergente = true;
            if (kDebugMode) {
              debugPrint('[IaMemory] ❌ réparation de l\'agrégat IMPOSSIBLE '
                  'et retrait du périmé IMPOSSIBLE — paire divergente');
            }
          } else if (kDebugMode) {
            debugPrint('[IaMemory] ⚠️ réparation de l\'agrégat impossible — '
                'agrégat périmé RETIRÉ (ventilation conservée, autoritaire)');
          }
        }
      });
    });
  }

  // ── Précision IA par type de pari + seuils adaptatifs ────────────────────
  //
  //  Pour chaque course du jour :
  //   1. On récupère le typePariConseille stocké dans IaPronostic
  //   2. On regarde si le conseil était "bon" selon les règles métier
  //   3. On met à jour StatsPrecisionParType pour ce type
  //   4. On ajuste les seuils de confiance SeuilsConfianceAdaptatifs
  //      → si un type a un mauvais taux, son seuil monte (l'IA devient
  //        plus exigeante avant de conseiller ce type)
  //      → si un type a un bon taux, le seuil peut légèrement descendre
  //
  //  Les seuils adaptatifs sont ensuite lus par best_bet_screen.dart
  //  via IaMemoryService.instance.seuilsConfiance
  // ─────────────────────────────────────────────────────────────────────────────

  /// Wrapper public — utilisé par ia_performance_screen pour le dialogue Précision IA.
  /// Délègue à _estBonConseilParType sans modifier la logique d'apprentissage.
  bool estBonConseil(IaPronostic p, String typePari) =>
      _estBonConseilParType(p, typePari);

  // ★ v9.0 : Reconstruit le label IA d'un cheval depuis son rang et score
  // Miroir de IaPronosticEngine._determinerLabel
  static String _labelPourRangScore(int rang, double score, int total) {
    if (rang == 1 && score >= 70) return '🥇 FAVORI IA';
    if (rang == 1 && score >= 50) return '⭐ SÉLECTION IA';
    if (rang == 1)                return '🎯 CHOIX IA';
    if (rang == 2)                return '🥈 2ème choix';
    if (rang == 3)                return '🥉 3ème choix';
    if (rang <= 5)                return '✅ À surveiller';
    if (rang > total - 2)         return '⚠️ Outsider';
    return ''; // 'Dans le lot' → pas de stats (trop générique)
  }
  /// ── ARB-57 : verdict « placé » RÉGLEMENTAIRE ─────────────────────────────
  ///
  /// Le code historique jugeait un pari placé par `rang <= 3`, EN DUR. Le
  /// règlement PMU n'accorde que DEUX places dans un champ de 4 à 7 inscrits :
  /// un 3ᵉ sur six partants n'est PAS payé, et le code le comptait pourtant
  /// comme un succès. Le taux de réussite « placé » était donc surestimé, et
  /// l'apprentissage apprenait sur un verdict gonflé.
  ///
  /// Cette méthode route vers [verdictPlaceAvecBorneInferieure], qui rend :
  ///   · `paye` / `nonPaye` quand le verdict est certain ;
  ///   · `indetermine` quand les données manquent — et l'indéterminé n'est NI
  ///     une réussite NI un échec.
  ///
  /// ★ RECTIFICATION DU 14/12/2026 — L'INSTALLATION REPART NEUVE.
  ///
  /// La règle corrigée s'applique donc DÈS LE PREMIER PRONOSTIC. Aucune
  /// paire de bornes n'a plus d'objet :
  ///   · `kArb57DateRupture` (date fixe) : supprimée du module de verdict ;
  ///   · `_activationMethodologique` (instant d'installation persisté) : le
  ///     mécanisme est supprimé, il n'existait que pour refuser de requalifier
  ///     un historique personnel qui ne sera pas importé.
  ///
  /// CE QUI EST PRÉSERVÉ, ET POURQUOI :
  ///   · les TROIS états (`paye` / `nonPaye` / `indetermine`) et l'exclusion de
  ///     l'indéterminé des dénominateurs — c'est la correction ARB-57 elle-même ;
  ///   · le retour `null` quand le pronostic n'est PAS résolu, ou quand le rang
  ///     du favori est absent : sans observation, il n'y a rien à juger. Ce
  ///     `null` ne dit pas « pas de correction », il dit « pas d'observation ».
  VerdictPlaceReglementaire? _verdictPlaceReglementaire(IaPronostic p) {
    // Sans pronostic résolu, aucune observation : pas de verdict.
    if (!p.resultatsReels) return null;
    final rang = p.rangFavoriIaDansArrivee;
    if (rang == null) return null;
    // La date d'observation est celle du RÉSULTAT (dateResultat) : c'est
    // l'instant où le verdict est prononcé. À défaut, la date du pronostic.
    // Elle est transmise pour la traçabilité, et ne conditionne plus le verdict.
    final DateTime observation = p.dateResultat ?? p.datePronostic;

    return verdictPlaceAvecBorneInferieure(
      rang: rang,
      // ★ ARB-57 : l'EFFECTIF RÉGLEMENTAIRE d'abord (`nombreDeclaresPartants`
      //   lu au programme PMU). La borne inférieure ne sert que de repli
      //   quand il est absent — état dégradé, mesure d'erreur : 1,15 %.
      nbInscrits: p.nbInscrits,
      nbPartantsAnalyses: p.nbPartantsAnalyses ?? 0,
      dateObservation: observation,
    );
  }

  /// ★ ARB-57 — NOMME la cause d'un résultat officiel présent mais non exploité.
  ///
  /// DÉFAUT MESURÉ : un pronostic dont l'arrivée officielle est groupée
  /// (ex æquo) était refusé — correctement, car on n'aplatit pas un ordre
  /// officiel — mais restait ensuite INDISTINGUABLE d'un pronostic dont le
  /// résultat n'est pas encore publié. Conséquences : re-sélection à chaque
  /// cycle, et aucune explication possible à l'écran.
  ///
  /// ⚠️ Cette méthode NE RÉSOUT RIEN : elle n'écrit ni `resultatsReels`, ni
  ///    `arriveeReelle`, ni un rang, ni un gain. Elle consigne une cause, pour
  ///    que l'attente soit explicable et qu'une anomalie réelle (résultat
  ///    présent mais inutilisable) ne se confonde pas avec une attente normale.
  ///    Aucun apprentissage n'est déclenché : les mécanismes de gradient, de
  ///    poids, de seuils, de calibration et d'ELO ne sont pas atteints.
  Future<void> consignerResultatNonExploite({
    required String courseKey,
    required String motif,
  }) async {
    await _load();
    final int idx = _pronostics.indexWhere((p) => p.courseKey == courseKey);
    if (idx < 0) return;
    final p = _pronostics[idx];
    // Un résultat DÉJÀ résolu ne peut pas devenir « non exploité ».
    if (p.resultatsReels) return;
    if (p.motifResultatNonExploite == motif) return; // idempotent
    _pronostics[idx] = IaPronostic(
      courseKey: p.courseKey,
      nomCourse: p.nomCourse,
      hippodrome: p.hippodrome,
      discipline: p.discipline,
      datePronostic: p.datePronostic,
      scoresIA: p.scoresIA,
      scoresCriteres: p.scoresCriteres,
      varianceScores: p.varianceScores,
      arriveeReelle: p.arriveeReelle,
      dateResultat: p.dateResultat,
      resultatsReels: p.resultatsReels,
      rangFavoriIaDansArrivee: p.rangFavoriIaDansArrivee,
      nbTop3DansArriveeReelle: p.nbTop3DansArriveeReelle,
      nbTop5DansArriveeReelle: p.nbTop5DansArriveeReelle,
      scorePerformance: p.scorePerformance,
      confiancePredite: p.confiancePredite,
      typePariConseille: p.typePariConseille,
      tauxReussiteAuMoment: p.tauxReussiteAuMoment,
      precisionIA: p.precisionIA,
      favoriIaNom: p.favoriIaNom,
      diagnosticApprentissage: p.diagnosticApprentissage,
      coteFavoriPmu: p.coteFavoriPmu,
      cotesPmuParNumero: p.cotesPmuParNumero,
      nbInscrits: p.nbInscrits,
      nbPartantsAnalyses: p.nbPartantsAnalyses,
      versionFormule: p.versionFormule,
      statutFavoriOfficiel: p.statutFavoriOfficiel,
      motifResultatNonExploite: motif,
    );
    await _save();
  }

  /// ★ ARB-A6 bis — STATUT OFFICIEL D'UN CHEVAL, ou `null` si inconnu.
  ///
  /// Source UNIQUE, dans cet ordre :
  ///   1. `ResultatOfficielRepository` — statuts officiels conservés, rattachés
  ///      à l'IDENTITÉ de la course (`entreePourCourseKey`, qui refuse une clé
  ///      non conforme au lieu de la deviner) ;
  ///   2. `ArriveeOfficielleService` (L0) n'est PAS consulté : L0 porte les
  ///      rangs et l'effectif, pas les statuts individuels.
  ///
  /// ⚠️ Ce qui n'est PAS fait, volontairement :
  ///   · aucune valeur par défaut (« PARTANT ») — une absence de statut ne
  ///     prouve pas qu'un cheval a couru ;
  ///   · aucun repli sur un autre cheval du même lot ;
  ///   · aucune déduction depuis l'arrivée (un cheval absent de l'arrivée est
  ///     un PERDANT ordinaire, pas un non-partant : les confondre ferait
  ///     disparaître de vraies défaites de l'apprentissage).
  ///
  /// [numeroBrut] est le numéro du cheval tel que le pronostic le désigne
  /// (`favoriIA`, qui est une **String** : clé de `scoresIA`). La conversion en
  /// `int` est faite ici, à un seul endroit, et un numéro illisible rend
  /// l'information INCONNUE (`null`) plutôt qu'un statut deviné.
  String? statutOfficielDuCheval(String courseKey, String? numeroBrut) {
    final int? numero = int.tryParse((numeroBrut ?? '').trim());
    if (numero == null) return null;
    final repo = ResultatOfficielRepository.instance;
    if (!repo.estCharge) return null;
    final statuts = repo.entreePourCourseKey(courseKey)?.statutsPartants;
    if (statuts == null || statuts.isEmpty) return null;
    final brut = statuts[numero];
    if (brut == null) return null;
    final s = brut.trim();
    // Une chaîne vide est une absence d'information, pas un statut.
    return s.isEmpty ? null : s;
  }

  /// ★ ARB-A6 bis — EFFECTIF INSCRIT OFFICIEL, ou `null` si inconnu.
  ///
  /// Réutilise `nbInscritsConnus` (`inscrits_course.dart`), qui lit le
  /// `nombreDeclaresPartants` du programme PMU via L0 puis, en repli, le
  /// nombre de statuts officiels conservés. Aucun calcul, aucune invention.
  int? effectifInscritOfficiel(String courseKey) => nbInscritsConnus(courseKey);

  /// ★ ARB-A6 bis — ce pronostic porte-t-il un NON-PARTANT sur son favori ?
  ///
  /// RACCORDEMENT EFFECTIF du module `non_partants_perimetre.dart`, qui
  /// n'était appelé par aucun fichier de production.
  bool estNonPartantDuPronostic(IaPronostic p) {
    if (!kArbA6bisActif) return false;
    // Source unique de la lecture du libellé : `estStatutNonPartant`.
    return estStatutNonPartant(p.statutFavoriOfficiel);
  }

  /// ★ ARB-57 — le pronostic porte-t-il une ABSTENTION réglementaire ?
  /// Un verdict placé `indetermine` signifie : « l'effectif exact est inconnu
  /// et la borne inférieure ne permet pas de trancher ». Ce n'est NI une
  /// réussite NI un échec. Tant que l'appelant le comptait comme un échec, il
  /// entrait au DÉNOMINATEUR sans jamais entrer au numérateur : le taux de
  /// réussite était donc mécaniquement SOUS-ESTIMÉ, et cette sous-estimation
  /// nourrissait l'apprentissage (`_mettreAJourPrecisionIA`), la calibration,
  /// les paliers du calendrier et les séries chaudes.
  ///
  /// Le prédicat est PUBLIC (et non privé) pour être testable de l'extérieur,
  /// comme `positionsMusiquePourControle` l'est pour ARB-A7.
  ///
  /// ⚠️ N'est abstention QUE ce qui est explicitement indéterminé : un
  /// pronostic sans résultat, sans rang ou sans type de pari reste traité
  /// comme avant. On n'élargit pas le silence, on nomme un cas précis.
  bool estAbstentionReglementaire(IaPronostic p, String typePari) {
    // ★ ARB-A6 bis — UN FAVORI NON-PARTANT N'EST PAS UN ÉCHEC.
    //
    //  ⚠️ PÉRIMÈTRE EXACT, ET C'EST ICI QUE JE M'ÉTAIS TROMPÉ : l'abstention ne
    //     vaut que pour un pari portant UN SEUL cheval. Ma version précédente
    //     l'appliquait à tous les types ; elle effaçait donc du dénominateur un
    //     Quinté+ gagnant dont le favori était non-partant, alors que les quatre
    //     autres chevaux du ticket avaient couru et que le verdict existait.
    //     C'est exactement ce que la consigne interdit : « l'abstention liée au
    //     non-partant favori ne doit pas annuler artificiellement le verdict
    //     financier d'un ticket portant sur d'autres chevaux ».
    //
    //  Le prédicat `typePariPorteUnSeulCheval` est la table fermée des trois
    //  paris à un cheval ; tout autre type conserve son verdict propre.
    if (typePariPorteUnSeulCheval(typePari) &&
        estNonPartantDuPronostic(p) &&
        !nonPartantEstObservationValide(UsageObservation.verdictPronostic)) {
      return true;
    }

    if (typePari != 'Simple Placé' && typePari != 'Gagnant+Placé') return false;

    return _verdictPlaceReglementaire(p) ==
        VerdictPlaceReglementaire.indetermine;
  }

  /// Détermine si le conseil de l'IA était bon pour un type de pari donné.
  /// Basé sur les résultats réels PMU stockés dans IaPronostic.
  bool _estBonConseilParType(IaPronostic p, String typePari) {
    final rang  = p.rangFavoriIaDansArrivee;
    final top3  = p.nbTop3DansArriveeReelle ?? 0;
    final top5  = p.nbTop5DansArriveeReelle ?? 0;

    switch (typePari) {
      case 'Simple Gagnant':
        return rang == 1;

      case 'Gagnant+Placé':
        // Gagné si 1er (gagnant) OU dans les places RÉELLEMENT payées.
        // ★ ARB-57 : ne plus créditer un 3ᵉ sur six partants comme « placé ».
        if (rang == 1) return true;
        {
          final v = _verdictPlaceReglementaire(p);
          if (v != null) return verdictEstReussite(v);
        }
        return rang != null && rang <= 3; // règle historique (pré-rupture)

      case 'Simple Placé':
        // ★ ARB-57 : le cœur du défaut corrigé.
        {
          final v = _verdictPlaceReglementaire(p);
          if (v != null) return verdictEstReussite(v);
        }
        return rang != null && rang <= 3; // règle historique (pré-rupture)

      case 'Couplé Gagnant':
        // ★ v10.34 fix CRITIQUE : les 2 chevaux IA DOIVENT être dans le top 2 réel
        // ★ v10.37 fix : fallback strict — données insuffisantes = false
        {
          final arrivee = p.arriveeReelle;
          if (arrivee == null || arrivee.length < 2) return false; // données insuffisantes
          final topIA = p.topNIA.map((e) => int.tryParse(e)).whereType<int>().toList();
          if (topIA.length < 2) return false; // pas assez de sélections IA
          final top2Reel = arrivee.take(2).toSet();
          final nbDansTop2 = topIA.take(2).where((n) => top2Reel.contains(n)).length;
          return nbDansTop2 >= 2;
        }

      case 'Couplé Placé':
        // ★ v10.34 fix CRITIQUE : les 2 chevaux IA DOIVENT être dans le top 3 réel
        // ★ v10.37 fix : le fallback (arrivee.length < 3) était trop permissif —
        // si l'arrivée PMU ne contient que 2 chevaux, on retourne false car
        // on ne peut pas confirmer que les 2 chevaux IA sont bien dans le top 3.
        {
          final arrivee = p.arriveeReelle;
          if (arrivee == null || arrivee.length < 3) return false; // données insuffisantes
          final topIA = p.topNIA.map((e) => int.tryParse(e)).whereType<int>().toList();
          if (topIA.length < 2) return false; // pas assez de sélections IA
          final top3Reel = arrivee.take(3).toSet();
          final nbDansTop3 = topIA.take(2).where((n) => top3Reel.contains(n)).length;
          return nbDansTop3 >= 2;
        }

      case 'Tiercé':
        // ✅ VERT si au moins 2 des 3 chevaux IA sont dans le top 3 réel (ordre libre)
        // Exemple : IA donne N°3, N°7, N°11 → si N°3 et N°7 finissent dans les 3 premiers → OK
        return top3 >= 2;

      case 'Tiercé Ordre':
        // ✅ VERT uniquement si les 3 chevaux IA sont dans le top 3 ET dans l'ordre exact
        // Exemple : IA donne N°3 (1er), N°7 (2ème), N°11 (3ème) → ils doivent finir exactement dans cet ordre
        {
          final arrivee = p.arriveeReelle;
          if (arrivee == null || arrivee.length < 3) return top3 >= 2; // fallback si pas d'arrivée
          final topIA = p.topNIA.map((e) => int.tryParse(e)).whereType<int>().toList();
          if (topIA.length < 3) return top3 >= 2;
          // Ordre exact : cheval 1 IA = 1er réel, cheval 2 IA = 2ème réel, cheval 3 IA = 3ème réel
          return topIA[0] == arrivee[0] && topIA[1] == arrivee[1] && topIA[2] == arrivee[2];
        }

      case 'Quarté+':
        // ✅ VERT si au moins 3 des 4 chevaux IA sont dans le top 4 réel
        // Exemple : IA donne N°3, N°7, N°11, N°2 → si 3 d'entre eux finissent dans les 4 premiers → OK
        // CORRECTION v10.12 : on utilise nbTop3 (top4 = top3 + rang<=4)
        // top3 compte les chevaux IA dans les 3 premiers, on ajoute le rang pour le 4ème
        {
          final arrivee = p.arriveeReelle;
          if (arrivee == null || arrivee.length < 4) return top3 >= 2; // fallback
          final topIA = p.topNIA.map((e) => int.tryParse(e)).whereType<int>().toList();
          if (topIA.length < 4) return top3 >= 2;
          // Compter combien de chevaux IA sont dans le top 4 réel
          final top4Reel = arrivee.take(4).toSet();
          final nbDansTop4 = topIA.take(4).where((n) => top4Reel.contains(n)).length;
          return nbDansTop4 >= 3; // au moins 3 des 4 chevaux IA dans les 4 premiers réels
        }

      case 'Quinté+':
        // ✅ VERT si au moins 4 des 5 chevaux IA sont dans le top 5 réel
        // Exemple : IA donne N°3, N°7, N°11, N°2, N°9 → si 4 d'entre eux finissent dans les 5 premiers → OK
        // CORRECTION v10.12 : seuil 4/5 au lieu de 3/5 (3/5 était trop facile)
        {
          final arrivee = p.arriveeReelle;
          if (arrivee == null || arrivee.length < 5) return top5 >= 3; // fallback
          final topIA = p.topNIA.map((e) => int.tryParse(e)).whereType<int>().toList();
          if (topIA.length < 5) return top5 >= 3;
          // Compter combien de chevaux IA sont dans le top 5 réel
          final top5Reel = arrivee.take(5).toSet();
          final nbDansTop5 = topIA.take(5).where((n) => top5Reel.contains(n)).length;
          return nbDansTop5 >= 4; // au moins 4 des 5 chevaux IA dans les 5 premiers réels
        }

      default:
        // ★ ARB-57 : un type de pari inconnu n'est pas nécessairement un pari
        //   « placé ». On ne lui applique donc PAS la correction placé, qui
        //   n'a de sens que pour Simple Placé / Gagnant+Placé (traités plus
        //   haut). On conserve le critère sportif historique : présence du
        //   favori dans les 3 premiers — c'est une statistique de classement,
        //   pas un verdict de paiement.
        return rang != null && rang <= 3;
    }
  }

  /// Détermine si le bon conseil est en ORDRE EXACT ou en DÉSORDRE.
  /// Retourne true = ordre, false = désordre, null = pas applicable (Simple, Couplé, etc.)
  bool? _estOrdreExact(IaPronostic p, String typePari) {
    final arrivee = p.arriveeReelle;
    if (arrivee == null || arrivee.isEmpty) return null;
    final topIA = p.topNIA.map((e) => int.tryParse(e)).whereType<int>().toList();

    switch (typePari) {
      case 'Tiercé':
        if (topIA.length < 3 || arrivee.length < 3) return null;
        // Ordre exact : les 3 premiers IA = les 3 premiers réels dans le même ordre
        final ordreOk = topIA[0] == arrivee[0] && topIA[1] == arrivee[1] && topIA[2] == arrivee[2];
        if (ordreOk) return true;
        // Désordre : les 3 chevaux sont bons mais pas dans l'ordre
        final top3IA   = topIA.take(3).toSet();
        final top3Reel = arrivee.take(3).toSet();
        return top3IA.intersection(top3Reel).length >= 3 ? false : null;

      case 'Quarté+':
        if (topIA.length < 4 || arrivee.length < 4) return null;
        final ordreOk = topIA[0] == arrivee[0] && topIA[1] == arrivee[1] &&
                        topIA[2] == arrivee[2] && topIA[3] == arrivee[3];
        if (ordreOk) return true;
        // Désordre : au moins 3 des 4 premiers IA dans le top4 réel
        final top4IA   = topIA.take(4).toSet();
        final top4Reel = arrivee.take(4).toSet();
        return top4IA.intersection(top4Reel).length >= 3 ? false : null;

      case 'Quinté+':
        if (topIA.length < 5 || arrivee.length < 5) return null;
        final ordreOk = topIA[0] == arrivee[0] && topIA[1] == arrivee[1] &&
                        topIA[2] == arrivee[2] && topIA[3] == arrivee[3] && topIA[4] == arrivee[4];
        if (ordreOk) return true;
        // Désordre : au moins 3 des 5 premiers IA dans le top5 réel
        final top5IA   = topIA.take(5).toSet();
        final top5Reel = arrivee.take(5).toSet();
        return top5IA.intersection(top5Reel).length >= 3 ? false : null;

      default:
        return null; // Simple, Couplé → pas de notion ordre/désordre
    }
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  ★ v9.95 : RECALCUL COMPLET DE _precisionParType DEPUIS LES PRONOSTICS BRUTS
  //
  //  Appelée UNE SEULE FOIS au chargement (flag ia_precision_migrated_v2).
  //  Remet à zéro les compteurs gonflés par le double-comptage historique
  //  (analyseJourneeComplete + enregistrerResultat appelaient tous deux
  //  _mettreAJourPrecisionIA → ajouterJournee cumulait → ×2 ou plus).
  //
  //  Principe : on regroupe les IaPronostic résolus par date et par type de
  //  pari, puis on recalcule chaque entrée de historiqueComplet proprement,
  //  sans aucune accumulation. Les compteurs permanents (nbTotalAll, nbBonsAll)
  //  et la fenêtre 60j sont recalculés en conséquence.
  //
  //  NE TOUCHE PAS à : _apprendreParGradient, _apprendreParDiscipline,
  //  _statsLabels, _statsTypes, _seuils, _poids — apprentissage intact.
  // ══════════════════════════════════════════════════════════════════════════
  Future<void> _recalculerPrecisionParTypeDepuisPronostics() async {
    // Regrouper les pronostics résolus par date (YYYY-MM-DD) et par type
    final Map<String, Map<String, _AgregJour>> parDateType = {};
    // _AgregJour est une micro-structure locale : {nb, bon, ord, des}

    for (final p in _pronostics) {
      if (!p.resultatsReels) continue;
      final type = p.typePariConseille ?? 'Inconnu';
      if (type == 'Inconnu' || type == 'À surveiller' || type.isEmpty) continue;

      final d = p.datePronostic;
      final dateStr = '${d.year}-${d.month.toString().padLeft(2,'0')}-${d.day.toString().padLeft(2,'0')}';

      parDateType[dateStr] ??= {};
      parDateType[dateStr]![type] ??= _AgregJour();
      final agg = parDateType[dateStr]![type]!;
      // ★ ARB-57 — POINT LE PLUS CRITIQUE DE LA PROPAGATION.
      //   `_mettreAJourPrecisionIA` recalcule `_precisionParType`, qui alimente
      //   ensuite `tauxReussiteAuMoment`, `precisionIA` et donc l'APPRENTISSAGE.
      //   Compter une abstention ici l'enregistrait durablement comme un échec
      //   mesuré : la sous-estimation devenait une connaissance persistée.
      if (estAbstentionReglementaire(p, type)) continue;
      agg.nb++;
      if (_estBonConseilParType(p, type)) {
        agg.bon++;
        final estOrdre = _estOrdreExact(p, type);
        if (estOrdre == true)  agg.ord++;
        if (estOrdre == false) agg.des++;
      }
    }

    // Reconstruire _precisionParType depuis zéro
    _precisionParType.clear();

    for (final dateStr in parDateType.keys) {
      final parts = dateStr.split('-');
      final date  = DateTime(int.parse(parts[0]), int.parse(parts[1]), int.parse(parts[2]));
      final typesJour = parDateType[dateStr]!;

      for (final type in typesJour.keys) {
        final agg = typesJour[type]!;
        if (agg.nb == 0) continue;

        _precisionParType[type] ??= StatsPrecisionParType(typePari: type);
        _precisionParType[type]!.ajouterJournee(date, agg.nb, agg.bon,
            ordre: agg.ord, desordre: agg.des);
      }
    }

    // Sauvegarder le résultat recalculé
    await _save();
    if (kDebugMode) {
      debugPrint('[IaMemory] ✅ Migration v9.95 : _precisionParType recalculé '
          'depuis ${_pronostics.where((p) => p.resultatsReels).length} pronostics bruts. '
          'Types : ${_precisionParType.keys.join(', ')}');
    }
  }

  /// Met à jour la précision par type de pari et ajuste les seuils.
  /// Appelée par analyseJourneeComplete APRÈS le gradient standard.
  ///
  /// ★ A4-T3 — `apprendre` sépare les MUTATIONS DE PARAMÈTRES D'APPRENTISSAGE
  /// des OPÉRATIONS STATISTIQUES. Quand `apprendre` vaut `false` (réinjection
  /// historique à zéro nouveau résultat), la méthode continue d'alimenter
  /// `historiqueComplet`, les compteurs permanents, les stats par label et la
  /// sauvegarde, mais ne touche plus : aux 19 poids, à `poidsIndices`, aux
  /// seuils de confiance, ni au recalcul de `precisionIA` dépendant des poids.
  /// La valeur par défaut `true` préserve à l'identique le comportement des
  /// appels liés à un véritable nouveau résultat (l.5006).
  Future<void> _mettreAJourPrecisionIA(
      List<IaPronostic> pronosticsAvecResultats, DateTime date,
      {bool apprendre = true}) async {
    if (pronosticsAvecResultats.isEmpty) return;

    // ── Étape 1 : mettre à jour la précision par type de pari ──────────────
    int nbTotal = 0;
    final Map<String, int> nbParType      = {};
    final Map<String, int> bonParType     = {};
    final Map<String, int> ordreParType   = {}; // ← ORDRE EXACT
    final Map<String, int> desordreParType = {}; // ← DÉSORDRE (bons chevaux mauvais ordre)

    for (final p in pronosticsAvecResultats) {
      if (!p.resultatsReels) continue;
      nbTotal++;

      final type = p.typePariConseille ?? 'Inconnu';
      // ★ fix : ignorer "Inconnu" et "À surveiller" dans les stats de précision
      // (type non déterminé = donnée invalide, ne doit pas polluer les stats)
      if (type == 'Inconnu' || type == 'À surveiller' || type.isEmpty) continue;
      // ★ ARB-57 : abstention réglementaire ⇒ hors du dénominateur par type.
      //   Elle n'est ni réussite ni échec, et ce compteur alimente
      //   `_precisionParType` (donc `tauxReussiteAuMoment` et `precisionIA`).
      if (estAbstentionReglementaire(p, type)) continue;
      nbParType[type] = (nbParType[type] ?? 0) + 1;

      if (_estBonConseilParType(p, type)) {
        bonParType[type] = (bonParType[type] ?? 0) + 1;
        // Calculer ordre vs désordre pour les paris multi-chevaux
        final estOrdre = _estOrdreExact(p, type);
        if (estOrdre == true) {
          ordreParType[type] = (ordreParType[type] ?? 0) + 1;
        } else if (estOrdre == false) {
          desordreParType[type] = (desordreParType[type] ?? 0) + 1;
        }
      }
    }

    if (nbTotal == 0) return;

    // Enregistrer les stats du jour dans l'historique de chaque type
    for (final type in nbParType.keys) {
      final nb      = nbParType[type]      ?? 0;
      final bons    = bonParType[type]     ?? 0;
      final ordre   = ordreParType[type]   ?? 0;
      final desordre = desordreParType[type] ?? 0;
      if (!_precisionParType.containsKey(type)) {
        _precisionParType[type] = StatsPrecisionParType(typePari: type);
      }
      _precisionParType[type]!.ajouterJournee(date, nb, bons,
          ordre: ordre, desordre: desordre);
    }

    // ★ v9.0 : Calculer les stats par label IA ──────────────────────────────
    // Pour chaque pronostic avec résultat, on regarde les labels attribués
    // aux chevaux et si ces chevaux sont arrivés dans le top1/3/5
    final Map<String, int> labelNb   = {};
    final Map<String, int> labelTop1 = {};
    final Map<String, int> labelTop3 = {};
    final Map<String, int> labelTop5 = {};

    for (final p in pronosticsAvecResultats) {
      if (!p.resultatsReels || p.arriveeReelle == null) continue;
      final arrivee = p.arriveeReelle!.map((n) => n.toString()).toList();

      // Retrouver les labels depuis scoresCriteres + scoresIA
      // On utilise les scoresIA pour reconstruire le classement et les labels
      final sorted = p.scoresIA.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));

      for (int rang = 0; rang < sorted.length; rang++) {
        final numero = sorted[rang].key;
        final score  = sorted[rang].value;

        // Reconstruire le label comme le fait IaPronosticEngine._determinerLabel
        final label = _labelPourRangScore(rang + 1, score, sorted.length);
        if (label.isEmpty) continue;

        // Aussi vérifier les labels spéciaux v9 depuis scoresCriteres
        final sc = p.scoresCriteres[numero];
        final labelsChemin = <String>[label];
        if (sc != null) {
          if (sc.divergence >= 80) labelsChemin.add('⚡ Coup préparé possible');
          if (sc.terrain >= 75)    labelsChemin.add('🌿 Bon terrain');
          if (sc.progression >= 72) labelsChemin.add('📈 Progression');
        }

        final isTop1 = arrivee.isNotEmpty && arrivee[0] == numero;
        final isTop3 = arrivee.take(3).contains(numero);
        final isTop5 = arrivee.take(5).contains(numero);

        for (final lbl in labelsChemin) {
          labelNb[lbl]   = (labelNb[lbl]   ?? 0) + 1;
          if (isTop1) labelTop1[lbl] = (labelTop1[lbl] ?? 0) + 1;
          if (isTop3) labelTop3[lbl] = (labelTop3[lbl] ?? 0) + 1;
          if (isTop5) labelTop5[lbl] = (labelTop5[lbl] ?? 0) + 1;
        }
      }
    }

    // Enregistrer les stats label du jour
    for (final lbl in labelNb.keys) {
      final nb   = labelNb[lbl]   ?? 0;
      if (nb == 0) continue;
      if (!_statsLabels.containsKey(lbl)) {
        _statsLabels[lbl] = StatsParLabel(label: lbl);
      }
      _statsLabels[lbl]!.ajouterJournee(
        date,
        nb,
        labelTop1[lbl] ?? 0,
        labelTop3[lbl] ?? 0,
        labelTop5[lbl] ?? 0,
      );
    }

    // ══════════════════════════════════════════════════════════════════════
    //  ★ SUPPRIMÉ (E10-L2-09) — « AJUSTEMENT GRADIENT BASÉ SUR LES STATS LABELS »
    //
    //  CE QUI A ÉTÉ RETIRÉ, ET POURQUOI — DÉCISION UTILISATEUR VALIDÉE :
    //
    //    Le bloc supprimé écrivait DIRECTEMENT quatre des 19 pondérations
    //    (`divergence`, `terrain`, `progression`, `poidsRel`) à partir du taux
    //    de réussite top-3 des labels (`StatsParLabel.criterePourLabel` +
    //    `scorePerformanceLabel`), puis appelait `_poids.normaliser()`. C'était
    //    le dernier mécanisme d'apprentissage des 19 poids hors V6.
    //
    //    MESURES QUI ONT ÉTABLI LE DIAGNOSTIC (aucune n'est une supposition) :
    //      • il n'écrivait PAS `_poids.poidsIndices` : il n'appartenait donc
    //        PAS au TOP3 Learning (dont l'unique site d'écriture est
    //        `_poids.poidsIndices.mettreAJourDepuisDeltas`, plus bas) ;
    //      • il était ATTEINT EN PRODUCTION : `_mettreAJourPrecisionIA` a
    //        `apprendre = true` par défaut, et `analyseJourneeComplete`
    //        l'appelle sans `apprendre: false` ;
    //      • son propre commentaire le nommait « Ajustement gradient » : c'est
    //        un résidu de l'apprentissage par gradient, remplacé par V6.
    //
    //    DÉCISION VALIDÉE : « l'ajustement gradient basé sur les statistiques
    //    de labels ne relève pas du TOP3 Learning protégé ; il constitue un
    //    second mécanisme d'écriture des 19 poids, incompatible avec la
    //    décision de conserver V6 comme unique estimateur ».
    //
    //  CE QUI EST CONSERVÉ INTÉGRALEMENT, ET NE DOIT PAS ÊTRE TOUCHÉ ICI :
    //    • l'enregistrement des `_statsLabels` ci-dessus — INCONDITIONNEL,
    //      c'est une donnée statistique et non un paramètre d'apprentissage ;
    //    • l'étape 2 (seuils de confiance) et l'étape 3 (TOP3 Learning :
    //      `_poids.poidsIndices` via `mettreAJourDepuisDeltas`) ;
    //    • l'estimateur V6, ses formules, sa cadence hebdomadaire ;
    //    • `IaPoidsAdaptatifs.projeter` / `normaliser()` — utilisés par V6.
    //
    //  AUCUN POIDS N'EST RÉINITIALISÉ : la suppression n'écrit rien.
    // ══════════════════════════════════════════════════════════════════════

    // ── Étape 2 : ajuster les seuils de confiance selon la précision ────────
    //
    //  Logique d'adaptation :
    //  • Si taux de réussite < seuilCible → seuil monte (+0.5 à +1.5 pts)
    //    L'IA sera plus sélective avant de proposer ce type de pari
    //  • Si taux de réussite > seuilCible + marge → seuil descend (-0.3 pts)
    //    L'IA peut proposer ce type un peu plus facilement
    //  • Variation max par journée : ±2.0 pts pour rester stable
    //
    const double lr = 0.015; // taux d'apprentissage des seuils (doux)

    for (final type in nbParType.keys) {
      final stat = _precisionParType[type];
      if (stat == null || stat.nbTotal < 3) continue; // min 3 cours analysées

      final taux = stat.tauxReussite;

      // Seuil cible par type (quel taux on veut atteindre minimum)
      final double seuilCibleTaux;
      switch (type) {
        case 'Simple Gagnant':
          seuilCibleTaux = 30.0; // gagner 30% du temps = bon
          break;
        case 'Gagnant+Placé':
          seuilCibleTaux = 35.0;
          break;
        case 'Simple Placé':
          seuilCibleTaux = 50.0; // placé plus facile → 50%
          break;
        case 'Couplé Gagnant':
          seuilCibleTaux = 35.0;
          break;
        case 'Couplé Placé':
          seuilCibleTaux = 45.0;
          break;
        case 'Tiercé':
          seuilCibleTaux = 40.0;
          break;
        case 'Quarté+':
          seuilCibleTaux = 35.0;
          break;
        // ★ BL1-A15 — `case 'Quinté+'` RETIRÉ : il était MORT.
        //   MESURE (sonde instrumentée) : `seuilQuinte` reste 0.0 après
        //   50 appels à `ajusterSeuil('Quinté+', +2.0)` ET 50 appels à
        //   `ajusterSeuil('Quinté+', -2.0)`, alors que dans la MÊME boucle
        //   `seuilSimpleGagnant` sature à 92, `seuilQuarte` à 92 et
        //   `seuilTierce` à 55 — la boucle agit donc réellement, mais la
        //   branche Quinté+ de `ajusterSeuil` n'existe pas (`default: break`).
        //   Ce `case` calculait donc un `seuilCibleTaux` que seul un
        //   `debugPrint` consommait : aucune écriture, aucune décision.
        //   ⇒ Le retirer ne change AUCUN comportement. Le `default: 40.0`
        //     prend le relais pour ce libellé, et `delta` ne sert qu'au
        //     `debugPrint` (aucune écriture de seuil : voir `if (apprendre)`).
        //   ⚠️ CONSERVÉ : la VALEUR `seuilQuinte = 0.0`, sa persistance
        //      (`toJson`/`fromJson`, clé `qi`) et son affichage.
        default:
          seuilCibleTaux = 40.0;
      }

      final delta = (seuilCibleTaux - taux) * lr;
      // ★ A4-T3 — MUTATION DE PARAMÈTRES : sous `apprendre`. Le calcul de
      // `taux`, de `seuilCibleTaux` et de `delta` reste inchangé ; seule
      // l'écriture du seuil est conditionnée.
      if (apprendre) {
        _seuils.ajusterSeuil(type, delta);
      }

      if (kDebugMode) {
        debugPrint('[SeuilsIA] $type : taux=${taux.toStringAsFixed(1)}% '
            'cible=${seuilCibleTaux.toStringAsFixed(0)}% '
            'Δseuil=${delta >= 0 ? '+' : ''}${delta.toStringAsFixed(2)}');
      }
    }

    // ── Étape 3 : calcul des 3 deltas (indices) pour apprendre les PoidsIndices ──
    //
    //  Pour chaque course résolue ce jour, on mesure :
    //  • Δ1 (critères)  : le favori IA (score multicritères le plus élevé) était-il bon ?
    //                     "Bon" = dans le top 3 réel → indicateur large de la qualité du scoring
    //  • Δ2 (confiance) : la confiance prédite était-elle justifiée ?
    //                     "Justifiée" = confiancePredite ≥ 65 ET rang ≤ 3 (bien confiant + bien classé)
    //                                  OU confiancePredite < 65 ET rang > 3 (pas confiant + pas dans top)
    //                     (calibration : confiance cohérente avec le résultat)
    //  • Δ3 (réussite)  : le type de pari conseillé était-il bon ?
    //                     Utilise _estBonConseilParType()
    //
    //  delta = fraction de courses où l'indice était prédictif (0.0 à 1.0)
    //  Le PoidsIndices est mis à jour avec ces 3 fractions.

    // ★ A4-T3 — MUTATIONS DE PARAMÈTRES : sous `apprendre`. Ce bloc écrit
    // `_poids.poidsIndices` (l.5917) puis recalcule `precisionIA` de TOUTES les
    // courses résolues avec les nouveaux indices (l.5945). Les deux dépendent
    // des paramètres d'apprentissage et sont donc neutralisés ensemble quand
    // `apprendre == false`. Le calcul des trois deltas reste inchangé : il
    // n'écrit rien.
    if (apprendre && nbTotal >= 3) { // assez de données pour mettre à jour les poids
      int nbBonCriteres = 0;
      int nbBonConfiance = 0;
      int nbBonReussite = 0;
      // ★ ARB-57 : dénominateur propre à Δ3. Une abstention réglementaire n'est
      //   ni réussite ni échec ; la laisser dans `nbTotal` faisait baisser
      //   `deltaReussite` puis `_poids.poidsIndices` — donc l'apprentissage.
      //   Δ1 et Δ2 ne dépendent pas du type de pari : leur dénominateur reste
      //   `nbTotal`, inchangé.
      int nbEligiblesReussite = 0;

      for (final p in pronosticsAvecResultats) {
        if (!p.resultatsReels) continue;

        // Δ1 : critères (favori IA dans le top 3 ?)
        final rang = p.rangFavoriIaDansArrivee;
        if (rang != null && rang <= 3) nbBonCriteres++;

        // Δ2 : confiance (calibration correcte ?)
        final conf = p.confiancePredite ?? 65.0;
        final confJustifiee = (conf >= 65.0 && rang != null && rang <= 3) ||
                              (conf <  65.0 && (rang == null || rang > 3));
        if (confJustifiee) nbBonConfiance++;

        // Δ3 : réussite (conseil type pari correct ?)
        final type = p.typePariConseille ?? 'Inconnu';
        // ★ ARB-57 : abstention ⇒ hors du dénominateur de Δ3 uniquement.
        if (estAbstentionReglementaire(p, type)) continue;
        nbEligiblesReussite++;
        if (_estBonConseilParType(p, type)) nbBonReussite++;
      }

      final deltaCriteres  = nbBonCriteres  / nbTotal;
      final deltaConfiance = nbBonConfiance / nbTotal;
      // ★ ARB-57 — CORRECTION D'UN DÉFAUT QUE J'AVAIS INTRODUIT.
    //
    //  DÉFAUT MESURÉ : j'avais écrit un repli `nbBonReussite / nbTotal` quand
    //  aucune course n'était éligible à Δ3. Or `mettreAJourDepuisDeltas` fait
    //  `poidsReussite += lr * (delta - 0.33)` AVANT de normaliser
    //  (`ia_memory_models.dart:562`). Un repli à 0.0 n'est donc PAS neutre :
    //  il vaut −0,0033 de poids, c'est-à-dire exactement ce que produirait un
    //  échec total. Les abstentions étaient donc RÉINTRODUITES dans
    //  l'apprentissage, précisément par la ligne censée les en exclure.
    //
    //  La seule valeur neutre est la CIBLE elle-même : 0,33. Avec
    //  `delta = 0.33`, la mise à jour vaut `lr * (0.33 - 0.33) = 0` : aucun
    //  mouvement. On ne prétend ni réussite ni échec.
    //
    //  Repli utilisé uniquement si AUCUNE course n'est éligible. Cas limite :
    //  il faut alors 3 courses résolues toutes abstinentes pour l'atteindre.
      const double kCiblePoids = 0.33;
      final double deltaReussite = nbEligiblesReussite > 0
          ? nbBonReussite / nbEligiblesReussite
          : kCiblePoids;

      _poids.poidsIndices.mettreAJourDepuisDeltas(
        deltasCriteres:  deltaCriteres,
        deltasConfiance: deltaConfiance,
        deltasReussite:  deltaReussite,
      );

      if (kDebugMode) {
        debugPrint('[PoidsIndices] Δ1(critères)=${(deltaCriteres*100).toStringAsFixed(1)}% '
            'Δ2(confiance)=${(deltaConfiance*100).toStringAsFixed(1)}% '
            'Δ3(réussite)=${(deltaReussite*100).toStringAsFixed(1)}%');
        debugPrint('[PoidsIndices] Nouveaux poids → ${_poids.poidsIndices.resume}');
      }

      // ── Étape 4 : recalculer precisionIA pour toutes les courses résolues ──────
      // Après avoir mis à jour les poids, recalculer la précisionIA pour toutes
      // les courses résolues (utilise les nouveaux poids appris)
      for (int i = 0; i < _pronostics.length; i++) {
        final p = _pronostics[i];
        if (!p.resultatsReels) continue;
        final bestScore = p.scoresIA.values.isEmpty ? 0.0 :
            p.scoresIA.values.reduce((a, b) => a > b ? a : b);
        final conf = p.confiancePredite ?? 65.0;
        final tauxR = p.tauxReussiteAuMoment ?? 50.0;
        p.precisionIA = _poids.poidsIndices.calculerPrecision(
          scoreCriteres: bestScore,
          confianceIA:   conf,
          tauxReussite:  tauxR,
        );
      }
    }

    await _save();

    if (kDebugMode) {
      debugPrint('[PrécisionIA] Journée $nbTotal courses analysées par type : '
          '${nbParType.entries.map((e) => "${e.key}=${bonParType[e.key] ?? 0}/${e.value}").join(", ")}');
    }
  }

  /// Getter pour les poids des 3 indices (exposé aux écrans)
  PoidsIndices get poidsIndices => _poids.poidsIndices;

  /// Méthode publique pour lire les seuils adaptatifs (appelée par best_bet_screen)
  SeuilsConfianceAdaptatifs getSeuilsAdaptatifs() => _seuils;

  // ── Méthodes utilitaires publiques ─────────────────────────────────────────

  /// Nombre de pronostics en mémoire
  int get pronosticsCount => _pronostics.length;

  /// ★ v9.6 : Recréer les pronostics manquants
  ///
  /// - Course déjà en mémoire → ignorée (jamais modifiée)
  /// - Course manquante      → recalculée via IaPronosticEngine
  ///
  /// ★ v10.83 — D1 : un seul calcul produit scores et 19 critères.
  /// L'ancien raccourci qui se contentait de trier les scoreIA déjà
  /// présents laissait scoresCriteres = {} → pronostic inexploitable
  /// par l'apprentissage. Ce n'est pas une récupération des critères
  /// d'origine mais un RECALCUL : le classement peut donc changer.
  ///
  /// N'agit que sur la journée cible (`dateCible`, défaut : aujourd'hui).
  ///
  /// ★ v10.88 — D2/H8 : `dateCible` permet à l'écran de recréer la journée
  /// qu'il affiche, au lieu d'une journée figée sur l'horloge. Les journées
  /// passées sont REFUSÉES (garde-fou `_autoriserRecerationPasse`) pour
  /// éviter toute fabrication rétroactive de pronostic historique.
  Future<int> recreerPronosticsManquants(
    List<ZtReunion> reunions, {
    DateTime? dateCible,
  }) async {
    // ★ v10.86 — D2/H1 : se comporter comme les trois autres écrivains.
    //
    // `enregistrerPronostic()` (l.1700), `enregistrerPronosticsBatch()`
    // (l.1775) et `invaliderEtRecalculer()` (l.1875) commencent tous par
    // `await _load()`. Cette méthode ne le faisait pas.
    //
    // Or `recharger()` — appelé par la restauration de sauvegarde
    // (backup_service.dart:1111) — exécute :
    //     _loaded = false;  _pronostics.clear();  ... await _load();
    // Pendant cet `await`, `_pronostics` est VIDE et `_loaded` est false.
    //
    // Sans ce verrou, une recréation lancée dans cette fenêtre insérait ses
    // pronostics dans la liste vide, puis `_save()` réécrivait le disque à
    // partir de cette même liste : les créations étaient perdues et le
    // message « ✅ N pronostic(s) recréé(s) » était mensonger.
    //
    // `_load()` est idempotent et déjà protégé contre les appels concurrents
    // par `_loadCompleter` (l.1312) : sur le chemin normal il retourne
    // immédiatement. Aucune règle métier n'est modifiée ici.
    await _load();

    int nbCrees = 0;

    // ★ v10.88 — D2/H8 palier 1 : date cible explicite.
    //
    // Avant : `final now = DateTime.now(); final todayStr = ...` —
    // la méthode ne savait travailler que sur « aujourd'hui ».
    // L'écran IA Stats, lui, comptait les manquants sur `_dateAnalyse`.
    // Les deux dates pouvaient donc désigner deux journées différentes
    // (typiquement au passage de minuit) : l'écran annonçait N manquants
    // sur une journée et la recréation en créait sur une autre, si bien
    // que le compteur ne descendait jamais.
    //
    // `dateCible` est OPTIONNEL et vaut `DateTime.now()` par défaut :
    // l'appelant historique (ia_performance_screen.dart:297) qui ne passe
    // rien conserve exactement le comportement d'avant.
    final DateTime cible = dateCible ?? DateTime.now();
    final cibleStr = '${cible.day.toString().padLeft(2, '0')}'
        '${cible.month.toString().padLeft(2, '0')}${cible.year}';

    // ── GARDE-FOU — aucune fabrication rétroactive de pronostic ───────────
    //
    // Un pronostic recréé porte `datePronostic` = date de la COURSE (prouvé
    // en V7/H8-E), pas la date du calcul. Créer aujourd'hui un pronostic
    // daté d'hier, avec les poids et les ELO actuels, produirait exactement
    // le mensonge que l'utilisateur refuse : un « pronostic historique »
    // qui n'a jamais été affiché avant la course.
    //
    // `_autoriserRecerationPasse` est une constante privée à false.
    // Elle ne s'active qu'en un seul endroit, sur décision explicite.
    // Ce garde-fou ne bloque AUCUNE lecture : `analyseJourneeComplete()`
    // et `relancerRecuperationPMU()` continuent d'exploiter les pronostics
    // passés déjà présents en mémoire (mesuré en V8/R10).
    if (!_autoriserRecerationPasse) {
      final auj = DateTime.now();
      final jourCible = DateTime(cible.year, cible.month, cible.day);
      final jourAuj = DateTime(auj.year, auj.month, auj.day);
      if (jourCible.isBefore(jourAuj)) {
        if (kDebugMode) {
          debugPrint('[IA] Recréation refusée : $cibleStr est une date passée '
              '(aucune fabrication rétroactive de pronostic).');
        }
        return 0; // aucun calcul, aucune écriture, aucun _save()
      }
    }

    for (final reunion in reunions) {
      final code = reunion.code;
      final numRMatch = RegExp(r'R(\d+)').firstMatch(code);
      final numR = numRMatch != null
          ? int.tryParse(numRMatch.group(1) ?? '1') ?? 1 : 1;

      for (final course in reunion.courses) {
        if (course.partants.isEmpty) continue;

        final dep = course.heureSurDateProgramme;
        final dj = dep.day.toString().padLeft(2, '0');
        final dm = dep.month.toString().padLeft(2, '0');

        // ★ Uniquement la journée cible (défaut : aujourd'hui)
        if ('$dj$dm${dep.year}' != cibleStr) continue;

        final courseKey = 'R${numR}C${course.numCourse}_$dj$dm${dep.year}';

        // Déjà en mémoire → ignorer
        if (_pronostics.any((p) => p.courseKey == courseKey)) continue;

        // ★ v10.83 — D1 : UN SEUL calcul produit scores ET critères.
        //
        // L'ancien raccourci « Cas 1 » (scoreIA déjà > 0 sur ≥ 3 partants)
        // se contentait de trier les partants existants et laissait
        // scoresCriteres = {}. Le pronostic créé était alors inexploitable :
        // _apprendreParGradient() (l.2201), _apprendreParDiscipline() (l.2498)
        // et _detecterCorrelationsCriteres() (l.2711) filtrent tous sur
        // .where((p) => p.scoresCriteres.isNotEmpty).
        //
        // Ce n'est PAS une récupération des critères d'origine : c'est un
        // RECALCUL avec les poids et les ELO actuels. Le classement obtenu
        // peut donc différer de celui qui avait été affiché auparavant.
        //
        // analyserCourseAvecCriteres() n'est pas plus coûteux qu'analyserCourse() :
        // c'est exactement la même boucle de calcul, elle retourne simplement
        // la Map de critères en plus des partants classés.
        //
        // Lecture seule vis-à-vis de l'apprentissage : aucune mise à jour de
        // _poids, _seuils, ELO ou résultat n'est déclenchée ici.
        //
        // ══════════════════════════════════════════════════════════════════
        //  ★ A53-4 — MÊME FILTRE QUE LES DEUX AUTRES CHEMINS (paliers 1 et 3)
        //
        //  ── MESURÉ AVANT CORRECTION (témoin A53-4, preuve rouge conservée) ──
        //     La recréation transmettait `course` ENTIÈRE : un cheval
        //     `estHorsCourse` participait aux scores recréés
        //         scoresIA.keys = [1, 2, 3]  avec n°2 DISQUALIFIE
        //
        //  ── PÉRIMÈTRE TEMPOREL — LA CONSIGNE, À LA LETTRE ────────────────
        //     « ne jamais utiliser une disqualification connue APRÈS la course
        //     pour modifier rétroactivement une capture de pronostic
        //     historique ». Cette méthode ne recrée QUE la journée cible
        //     (`cibleStr`), et le garde-fou existant `_autoriserRecerationPasse`
        //     (constant `false`) REFUSE toute date ANTÉRIEURE à aujourd'hui
        //     AVANT d'entrer dans cette boucle. Le statut lu ici est donc, par
        //     construction, celui publié le jour même : aucune rétroaction
        //     n'est introduite par ce filtre. Les captures HISTORIQUES déjà
        //     en mémoire ne sont ni relues ni réécrites.
        //
        //  ⚠️ Aucun critère, aucun poids, aucun seuil, aucune formule touchés.
        //     « Aucun partant actif ⇒ aucun pronostic » : la course est écartée.
        //     `copyWith` conserve l'effectif réglementaire (zt_models, A53).
        // ══════════════════════════════════════════════════════════════════
        final List<ZtPartant> partantsActifs =
            course.partants.where((p) => !p.estHorsCourse).toList();
        if (partantsActifs.isEmpty) continue;
        final ZtCourse courseFiltre = course.copyWith(partants: partantsActifs);

        final (List<ZtPartant>, Map<String, ScoresCriteres>) result =
            IaPronosticEngine.analyserCourseAvecCriteres(
          courseFiltre, poidsOverride: _poids);
        final List<ZtPartant> partantsClasses = result.$1;
        final Map<String, ScoresCriteres> scoresCriteres = result.$2;
        if (partantsClasses.isEmpty) continue;

        final scores = <String, double>{};
        for (final p in partantsClasses) {
          scores[p.numero] = p.scoreIA;
        }

        // Type de pari conseillé
        final scoreConf = partantsClasses.first.scoreIA;
        final coteTop   = partantsClasses.first.coteDecimale;

        // ★ CORRECTION BLOC 1 (BL1-A02 / BL1-A03 / BL3-A26) — SOURCE UNIQUE
        //   Huitième et dernière copie de la cascade. Elle divergeait des
        //   autres (branches Quarté+/Quinté+ inconditionnelles, gestion de
        //   `score4` absente). Elle délègue désormais à la cascade unique, ce
        //   qui garantit qu'un pronostic CRÉÉ et un pronostic RECRÉÉ par
        //   `recreerPronosticsManquants` reçoivent le même type de pari.
        // ★ §2 — `recreerPronosticsManquants` est un PRODUCTEUR : il crée la
        //   fiche T0 qui manquait. Il n'y a donc rien à lire, et c'est le
        //   chemin de décision d'INSTANT qui s'applique, avec les scores qu'il
        //   vient de calculer (`scoreConf`, `coteTop`) — pas un recalcul du
        //   classement, qui pourrait diverger.
        final typePari = deciderPari(
          course: courseFiltre, // ★ A53-4 : périmètre réellement analysé
          seuils: _seuils,
          scoreConf: scoreConf,
          score2nd: partantsClasses.length >= 2
              ? partantsClasses[1].scoreIA
              : null,
          score3: partantsClasses.length >= 3
              ? partantsClasses[2].scoreIA
              : null,
          score4: partantsClasses.length >= 4
              ? partantsClasses[3].scoreIA
              : null,
          coteTop: coteTop,
        ).typePari;

        // Favori IA = partant avec meilleur scoreIA
        final favoriNum = scores.isEmpty ? null
            : scores.entries.reduce((a, b) => a.value > b.value ? a : b).key;
        final favoriNom = favoriNum != null
            ? courseFiltre.partants
                .where((p) => p.numero == favoriNum)
                .firstOrNull
                ?.nom
            : null;

        // Calculer la variance si les scores sont disponibles (Cas 3 recalcul)
        double? varianceRecree;
        if (scores.length >= 3) {
          final vals = scores.values.toList();
          final mean = vals.reduce((a, b) => a + b) / vals.length;
          varianceRecree = vals.map((v) => (v - mean) * (v - mean))
              .reduce((a, b) => a + b) / vals.length;
        }

        // Calculer tauxReussiteAuMoment et precisionIA au moment de la création
        double? tauxRAuMoment;
        if (_precisionParType.containsKey(typePari)) {
          tauxRAuMoment = _precisionParType[typePari]!.tauxReussite;
        }
        final bestScore = scores.values.isEmpty ? 0.0
            : scores.values.reduce((a, b) => a > b ? a : b);
        final precIA = _poids.poidsIndices.calculerPrecision(
          scoreCriteres: bestScore,
          confianceIA:   courseFiltre.confianceIA, // ★ A53-4
          tauxReussite:  tauxRAuMoment ?? 50.0,
        );

        _pronostics.insert(0, IaPronostic(
          courseKey:            courseKey,
          nomCourse:            course.nom.isNotEmpty ? course.nom
                                : 'Course ${course.numCourse}',
          hippodrome:           reunion.lieu,
          discipline:           course.type,
          datePronostic:        dep,
          scoresIA:             scores,
          scoresCriteres:       scoresCriteres,
          varianceScores:       varianceRecree,
          confiancePredite:     courseFiltre.confianceIA, // ★ A53-4
          typePariConseille:    typePari,
          tauxReussiteAuMoment: tauxRAuMoment,
          precisionIA:          precIA,
          favoriIaNom:          favoriNom,
          // ★ ARB-57 : recréation d'un pronostic depuis le programme en
          //   mémoire — l'effectif réglementaire est disponible ici aussi.
          nbInscrits:           course.nombreDeclaresPartants,
          nbPartantsAnalyses:   partantsClasses.isNotEmpty
              ? partantsClasses.length
              : null,
          versionFormule:       kVersionFormuleCriteres,
        ));
        nbCrees++;
      }
    }

    if (nbCrees > 0) {
      await _save();
      notifyListeners();
    }
    return nbCrees;
  }

  /// ★ INCHANGÉ (A2) — Fiche de la MÉMOIRE ACTIVE seule.
  ///
  /// Ne consulte JAMAIS l'archive : c'est le contrat historique, utilisé
  /// notamment par les gardes anti-recéation (`DataRefreshService`) et par
  /// l'écran IA Stats. A2 ne modifie pas cette méthode.
  IaPronostic? getPronostic(String courseKey) {
    try {
      return _pronostics.firstWhere((p) => p.courseKey == courseKey);
    } catch (_) {
      return null;
    }
  }

  /// ★ A2 — Arbitrage LECTURE SEULE entre une fiche ACTIVE et la fiche
  /// ARCHIVÉE retenue pour le même `courseKey`.
  ///
  /// RÈGLES (dans cet ordre, strictement) :
  ///   1. archive absente            → l'actif (comportement historique) ;
  ///   2. actif absent               → l'archive (l'appelant décide du repli) ;
  ///   3. actif RÉSOLU, archive NON  → l'actif ;
  ///   4. actif NON, archive RÉSOLUE → l'archive ;
  ///   5. DEUX fiches RÉSOLUES       → `IaArchiveService.comparerAutorite`
  ///                                    (RANG → COMPLÉTUDE → DATE → EMPREINTE,
  ///                                    fonction PROTÉGÉE, non modifiée) ;
  ///   6. deux fiches NON RÉSOLUES   → l'actif (aucun gain d'autorité : on ne
  ///                                    substitue pas une fiche à l'autre) ;
  ///   7. autorité STRICTEMENT égale → l'actif (priorité active conservée).
  ///
  /// GARDE DE COHÉRENCE DE JOUR (règle 0, AVANT toutes les autres) :
  ///   si les deux fiches ne portent pas le MÊME JOUR CIVIL (année, mois, jour)
  ///   dans leur `datePronostic`, l'actif est retenu sans arbitrage.
  ///
  /// ★ R-1 — la garde porte sur le JOUR, jamais sur l'INSTANT :
  ///   l'heure, la minute, la seconde et les microsecondes sont IGNORÉES. Deux
  ///   versions d'un même `courseKey` peuvent légitimement différer d'heure :
  ///   une fiche héritée d'avant A-3 portait `DateTime.now()`, une fiche
  ///   recréée sans `dateStr` porte minuit (sentinelle A-3-bis), et une
  ///   correction d'heure de départ par le PMU est possible. Comparer l'INSTANT
  ///   faisait alors rejeter une archive RÉSOLUE au profit d'une fiche active
  ///   NON RÉSOLUE : la correction A2 ne s'appliquait plus. Comparer le JOUR
  ///   supprime ce blocage sans rien perdre.
  ///
  ///   Ce que la garde protège encore : une `datePronostic` qui désignerait un
  ///   AUTRE JOUR que celui encodé par le `courseKey` (`R{n}C{n}_JJMMAAAA`).
  ///   C'est le signal d'une donnée corrompue ou étrangère, jamais un cas
  ///   nominal : on ne substitue pas, on conserve l'actif. Le mois et l'année
  ///   étant figés par le même `courseKey`, un arbitrage légitime ne peut
  ///   jamais faire sortir la course du mois affiché — la garde ne s'y oppose
  ///   donc pas. Aucune date n'est recalculée, comparée à l'horloge, ni inventée.
  ///   Aucun fuseau ni aucune conversion UTC n'intervient : `datePronostic` est
  ///   toujours un `DateTime` LOCAL (`DateTime(y,m,d,h,m)` ou `DateTime(y,m,d)`),
  ///   et `toIso8601String()` sans suffixe `Z` restitue les mêmes composantes.
  ///
  /// GARANTIES :
  ///   • aucune écriture, aucune mutation : `_pronostics`, `_poids`, `_seuils`
  ///     et l'archive sont intacts après appel ;
  ///   • aucune réinjection d'archive dans `_pronostics` ;
  ///   • aucun champ n'est recombiné : c'est TOUJOURS une version ENTIÈRE qui
  ///     est retournée, jamais une fusion de deux fiches ;
  ///   • aucun résultat n'est inventé : les deux candidates existent déjà ;
  ///   • O(1) : `versionRetenue` lit un index, aucune recherche linéaire.
  ///
  /// ⚠️ Ne modifie AUCUNE règle métier : ni `_estBonConseilParType`, ni
  ///    `_estPremiumExactGagnantStrict`, ni `Gagnant+Placé`, ni le gradient,
  ///    ni le TOP 3, ni la calibration, ni la purge 90 jours, ni le plafond
  ///    600. C'est exclusivement une règle de SÉLECTION DE LECTURE.
  static IaPronostic? _versionLaPlusAutoritaire(
    IaPronostic? actif,
    IaPronostic? archive,
  ) {
    if (archive == null) return actif;   // règle 1
    if (actif == null) return archive;   // règle 2

    // Règle 0 (R-1) — cohérence de JOUR : l'heure et la minute sont IGNORÉES.
    // Deux versions d'un même courseKey peuvent différer d'heure sans que
    // l'arbitrage soit illégitime ; seul un JOUR différent bloque la
    // substitution (donnée corrompue ou étrangère → on garde l'actif).
    final DateTime dActif   = actif.datePronostic;
    final DateTime dArchive = archive.datePronostic;
    if (dActif.year  != dArchive.year ||
        dActif.month != dArchive.month ||
        dActif.day   != dArchive.day) {
      return actif;
    }

    final bool actifResolu   = actif.resultatsReels;
    final bool archiveResolue = archive.resultatsReels;

    if (actifResolu && !archiveResolue) return actif;    // règle 3
    if (!actifResolu && archiveResolue) return archive;  // règle 4
    if (!actifResolu && !archiveResolue) return actif;   // règle 6

    // règle 5 / 7 : deux fiches résolues → autorité, égalité → actif.
    return IaArchiveService.comparerAutorite(archive, actif) > 0
        ? archive
        : actif;
  }

  Future<void> clearHistory() async {
    await _load();
    _pronostics.clear();
    _journal.clear();
    await _save();
    notifyListeners();
  }

  /// Remet les 19 poids IA (et la calibration qui en dérive) aux valeurs
  /// d'usine. **Ne touche ni aux seuils adaptatifs, ni à l'historique, ni au
  /// journal d'apprentissage.**
  ///
  /// ★ CORRECTION BLOC 1 (BL1-A05 — FACETTE « resetPoids ») — RESYNCHRONISATION
  ///   DU REGISTRE DE CALIBRATION.
  ///
  ///   DÉFAUT MESURÉ : `executerResetComplet()` resynchronise
  ///   `IaCalibrationRegistry` (étape 6, `IaCalibrationRegistry.update(
  ///   _poids.calibrationScore)`) mais `resetPoids()`, lui, ne le faisait PAS.
  ///   Or `_poids = IaPoidsAdaptatifs()` remet `calibrationScore` à 50.0
  ///   (ia_memory_models.dart:599) alors que le registre STATIQUE conservait
  ///   l'ancienne valeur apprise. Conséquence mesurable : `ZtCourse.
  ///   confianceIA` (zt_models.dart:968-970) continuait d'appliquer
  ///   `facteurCalib = registre / 50` — une confiance affichée de 84.7 restait
  ///   84.7 au lieu de revenir à 77.0 après un reset pourtant annoncé comme
  ///   « valeurs par défaut ».
  ///
  ///   `update()` est une AFFECTATION avec `clamp(10, 90)` : aucun calcul,
  ///   aucune formule, aucune constante modifiée. C'est un pur raccordement,
  ///   exactement la catégorie autorisée par le mandat (§3).
  ///
  ///   FACETTE DISTINCTE, NON CONFONDUE : BL1-A05 (resynchronisation de
  ///   calibration après reset) n'est PAS BL3-A05 (identités de courses sans
  ///   date). Les deux portent le même numéro d'ordre dans deux blocs
  ///   différents et ne décrivent pas le même défaut.
  Future<void> resetPoids() async {
    await _load();
    if (_resetEnCours || _resetPoidsEnCours) return;
    _resetPoidsEnCours = true;
    final revision = ++_revisionEtatV6;
    try {
      await _finPublicationV6;
      final usine = poidsInitiauxV6();
      final issue = await _ecrireProtege((prefs) async {
        final defaut = jsonEncode(usine.toJson());
        final cible = <String,String?>{
          _poidsKey: defaut, _derniereReestimationV6Key: null, _thetaV6Key: null,
        };
        final avant = {for (final k in cible.keys) k: prefs.getString(k)};
        final touches = <String>[];
        Future<bool> appliquer(String cle, String? valeur) async =>
            valeur == null ? prefs.remove(cle) : prefs.setString(cle, valeur);
        try {
          for (final k in cible.keys) {
            if (_resetEnCours || revision != _revisionEtatV6) {
              throw StateError('Reset V6 remplacé par une autre opération');
            }
            if (avant[k] == cible[k]) continue;
            touches.add(k);
            if (!await appliquer(k, cible[k])) {
              throw StateError('Reset V6 non confirmé pour $k');
            }
          }
          await prefs.reload();
          if (cible.keys.any((k) => prefs.getString(k) != cible[k])) {
            throw StateError('Relecture du reset V6 incohérente');
          }
        } catch (_) {
          await prefs.reload();
          for (final k in touches.reversed) {
            if (_resetEnCours || revision != _revisionEtatV6) rethrow;
            if (prefs.getString(k) == cible[k] && !await appliquer(k, avant[k])) {
              throw StateError('Rétablissement V6 non confirmé pour $k');
            }
          }
          await prefs.reload();
          if (touches.any((k) => prefs.getString(k) != avant[k])) {
            throw StateError('Rétablissement V6 incomplet après refus');
          }
          rethrow;
        }
      });
      if (revision != _revisionEtatV6 || _resetEnCours) return;
      if (issue != ResultatEcriture.ecrite) {
        throw StateError('Réinitialisation V6 incomplète');
      }
      _poids = usine;
      _thetaV6 = null;
      _ecartTypeV6 = null;
      _derniereEstimationV6 = null;
      _derniereReestimationV6 = null;
      IaCalibrationRegistry.update(_poids.calibrationScore);
      await _save();
      notifyListeners();
    } finally {
      _resetPoidsEnCours = false;
    }
  }

  // ★ v10.37 v1 : Conservé pour compatibilité (ne plus appeler directement)
  Future<void> enregistrerParisPremiumDuJour(List<String> courseKeys) async {
    final todayKey = _todayKey();
    _premiumCourseKeys.addAll(courseKeys.where((k) => k.isNotEmpty));
    // ★ B5c-P2 : écriture directe protégée. La mutation RAM ci-dessus reste
    //   hors protection (elle ne touche pas au disque) ; seule l'écriture
    //   est encadrée. Contenu de la clé et format STRICTEMENT inchangés.
    // ★ B5c-C2 : propagation historique rétablie — avant P2, l'exception de
    //   `prefs.setString` remontait à l'appelant.
    await _ecrireProtege(
        (prefs) => _ecrireOuLeve(
            prefs, _premiumDuJourKey, '$todayKey|${_premiumCourseKeys.join(',')}'),
        propagerErreur: true);
  }

  // ★ v10.38 : Enregistrer les pronostics premium dans l'historique multi-jours
  // Appelé depuis home_screen (Conseil IA + Meilleur Pari) et best_bet_screen (3 Best Bets).
  // Stocke courseKey + typePari + numéros pour le jour J.
  //
  // ★ E5 : CONSERVATION PERMANENTE. La purge temporelle à 90 jours qui figurait
  // ici a été retirée : les entrées premium déjà enregistrées sont désormais
  // conservées indéfiniment, quels que soient leur âge.
  //   • Aucune entrée existante n'est supprimée par cette fonction.
  //   • Aucune entrée déjà purgée par le passé n'est reconstituée ni inventée :
  //     seules les entrées encore présentes survivent.
  //   • Les règles d'attribution des étoiles (_estPremiumExactGagnantStrict),
  //     de la surbrillance or et de leur cumul (calculerStreakPremium) sont
  //     strictement inchangées.
  //   • _premiumHistoriqueMaxJours reste utilisé par calculerStreakPremium
  //     (borne de balayage arrière) — voir plus bas, non modifié.
  //   • La seule limite restante sur cet historique est la taille physique de
  //     SharedPreferences.
  //
  // ⚠️ PORTÉE : E5 protège les données premium ; il ne rend PAS visibles les
  //    étoiles antérieures à la fenêtre de _pronostics. L'affichage calendrier
  //    recalcule l'étoile depuis _pronostics (600 entrées max, purge à 90 jours
  //    des pronostics sans résultat) : cette partie relève de E2, non traitée ici.
  Future<void> enregistrerPronosticsPremiumDuJour(
      List<PremiumPronosticDuJour> nouveaux) async {
    // ═══════════════════════════════════════════════════════════════════════
    //  ★ A-2 — RANGEMENT SOUS LA DATE RÉELLE DE LA COURSE
    //
    //  DÉFAUT CORRIGÉ : `final today = _todayKey();` rangeait TOUTES les
    //  entrées sous la date du TÉLÉPHONE. Or le lecteur
    //  `donneesCalendrierJour()` lit sous la date du PRONOSTIC (l.856-861).
    //  En cas de divergence — lot chargé la veille au soir, cache local de
    //  8 h (DataRefreshService._cacheLocalDuree), fuseau décalé — l'entrée
    //  était bien écrite sur le disque mais jamais relue : `hasBestBet`
    //  restait `false` et l'étoile ⭐ était perdue DÉFINITIVEMENT et en
    //  silence. Aucun fallback ne la rattrapait (l.858).
    //
    //  CE QUI CHANGE : la date de rangement est extraite de `courseKey`
    //  elle-même (date réelle et calendairement valide de la course).
    //
    //  CE QUI NE CHANGE PAS — et ne doit jamais changer :
    //    • `p.courseKey` n'est JAMAIS modifié : identité complète conservée,
    //      suffixes compris (le suffixe est toléré, pas rejeté). C'est ce qui
    //      préserve la correspondance avec `_pronostics` et les résultats,
    //      `_estPremiumExactGagnantStrict` comparant les courseKey brutes
    //      (l.5470) ;
    //    • le filtre historique `courseKey.isNotEmpty` est conservé ;
    //    • le triplet de dédoublonnage (courseKey, sourceWidget, typePari)
    //      est conservé à l'identique ;
    //    • aucune purge, aucune migration, aucune réécriture de l'historique
    //      existant : les entrées déjà mal datées restent telles quelles ;
    //    • une seule sauvegarde disque, après regroupement ;
    //    • AUCUNE date de remplacement n'est inventée : une entrée dont la
    //      date n'est pas déterminable est REJETÉE et journalisée.
    // ═══════════════════════════════════════════════════════════════════════
    final valides = nouveaux.where((p) => p.courseKey.isNotEmpty).toList();
    if (valides.isEmpty) return;

    // Regrouper par date réelle de course. `dateDepuisCourseKey` retourne null
    // si — et seulement si — la clé ne porte pas de date calendaire valide.
    final parDate = <String, List<PremiumPronosticDuJour>>{};
    var nbRejetes = 0;
    for (final p in valides) {
      final dateCourse = dateDepuisCourseKey(p.courseKey);
      if (dateCourse == null) {
        nbRejetes++;
        if (kDebugMode) {
          debugPrint('[Premium][A-2] rejeté — date de course indéterminable : '
              '${p.courseKey} (source=${p.sourceWidget})');
        }
        continue;
      }
      (parDate[dateCourse] ??= <PremiumPronosticDuJour>[]).add(p);
    }
    if (nbRejetes > 0 && kDebugMode) {
      debugPrint('[Premium][A-2] $nbRejetes entrée(s) rejetée(s) sur '
          '${valides.length} : aucune date de remplacement appliquée');
    }
    if (parDate.isEmpty) return;

    // Une seule passe : appliquer le dédoublonnage existant, par date réelle.
    for (final entree in parDate.entries) {
      final liste = List<PremiumPronosticDuJour>.from(
        _premiumHistorique[entree.key] ?? [],
      );
      for (final p in entree.value) {
        // Remplacer si même courseKey + sourceWidget + typePari
        // (évite d'écraser les autres widgets premium de la même course)
        liste.removeWhere((ex) =>
            ex.courseKey    == p.courseKey    &&
            ex.sourceWidget == p.sourceWidget &&
            ex.typePari     == p.typePari);
        liste.add(p);
      }
      _premiumHistorique[entree.key] = liste;
    }

    // ★ E5 : purge temporelle à 90 jours SUPPRIMÉE (voir en-tête de la méthode).
    //   Les entrées des jours anciens ne sont plus effacées ici.
    //   _premiumHistoriqueMaxJours n'intervient plus QUE dans calculerStreakPremium.

    // Persister l'historique complet — UNE seule écriture, tous jours confondus.
    await _sauvegarderPremiumHistorique();
  }

  Future<void> _sauvegarderPremiumHistorique() async {
    // ★ B5c-P2 : écriture directe protégée. Le JSON est construit DANS
    //   l'action, donc au moment de l'écriture réelle : la sérialisation
    //   reste contemporaine de l'écriture, comme avant.
    // ★ B5c-C2 : propagation historique rétablie — avant P2, l'exception de
    //   `prefs.setString` remontait à `enregistrerPronosticsPremiumDuJour`.
    await _ecrireProtege((prefs) {
      final json = {
        'entries': _premiumHistorique.map((date, items) =>
            MapEntry(date, items.map((p) => p.toJson()).toList())),
      };
      return _ecrireOuLeve(prefs, _premiumHistoriqueKey, jsonEncode(json));
    }, propagerErreur: true);
  }

  String _todayKey() {
    final n = DateTime.now();
    return '${n.year}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';
  }

  /// Formate une date quelconque au format 'YYYY-MM-DD' (clé SharedPreferences).
  String _dateKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  // ★ v10.50 — Validation dédiée étoile calendrier premium
  // ══════════════════════════════════════════════════════════════════════════
  // RÈGLE ABSOLUE : jamais de fallback permissif.
  // Si l'arrivée réelle est insuffisante → false. Point.
  //
  // NE PAS MODIFIER : _estBonConseilParType() reste inchangée (apprentissage,
  // statistiques globales, gradient). Cette fonction est UNIQUEMENT pour l'étoile.
  //
  // ★ v10.50 : Refactor complet — switch exact → contains() robuste.
  //   Raison : les variantes 'Tiercé Désordre', 'Quarté+ Ordre', 'Quarté+ Désordre',
  //   'Quinté+ Ordre', 'Quinté+ Désordre' tombaient toutes en default:false avec
  //   le switch exact de v10.49.
  //
  // ⚠️ ATTENTION : "Désordre" contient "ordre" → tester isDesordre EN PREMIER.
  //
  // Signature : named params (premium + prono) — plus cohérente avec l'appelant.
  //
  // Règles strictes par type :
  //   Simple Gagnant  : numéro conseillé = 1er réel exact
  //   Simple Placé    : numéro conseillé dans les 3 premiers réels
  //   Couplé Gagnant  : les 2 numéros premium dans les 2 premiers réels (ordre libre)
  //   Couplé Placé    : les 2 numéros premium dans les 3 premiers réels
  //   Trio            : les 3 numéros premium dans les 3 premiers réels (ordre libre)
  //   Tiercé          : les 3 numéros premium dans les 3 premiers réels (ordre libre)
  //   Tiercé Ordre    : les 3 numéros premium, ordre exact
  //   Tiercé Désordre : les 3 numéros premium dans les 3 premiers réels (ordre libre)
  //   Quarté+ Ordre   : les 4 numéros premium, ordre exact
  //   Quarté+ Désordre: les 4 numéros premium dans les 4 premiers réels (ordre libre)
  //   Quarté+         : les 4 numéros premium dans les 4 premiers réels (ordre libre)
  //   Quinté+ Ordre   : les 5 numéros premium, ordre exact
  //   Quinté+ Désordre: les 5 numéros premium dans les 5 premiers réels (ordre libre)
  //   Quinté+         : les 5 numéros premium dans les 5 premiers réels (ordre libre)
  //   default         : false (jamais de tolérance sur type inconnu)
  // ══════════════════════════════════════════════════════════════════════════
  bool _estPremiumExactGagnantStrict({
    required PremiumPronosticDuJour premium,
    required IaPronostic prono,
  }) {
    if (premium.courseKey != prono.courseKey) return false;
    final type = premium.typePari.trim();
    final typeLower = type.toLowerCase();

    // premium.numeros est List<String> (ex: ['3','7','1']) → convertir en List<int>
    final nums = premium.numeros
        .map((s) => int.tryParse(s))
        .whereType<int>()
        .toList();
    if (nums.isEmpty) return false;

    // prono.arriveeReelle est List<int>? → gérer le null avant .toList()
    final rawArrivee = prono.arriveeReelle;
    if (rawArrivee == null || rawArrivee.isEmpty) return false;
    final arrivee = List<int>.from(rawArrivee);

    // Helpers locaux — opèrent tous sur List<int>
    bool sameSet(List<int> a, List<int> b) {
      if (a.length != b.length) return false;
      final aa = [...a]..sort();
      final bb = [...b]..sort();
      for (var i = 0; i < aa.length; i++) {
        if (aa[i] != bb[i]) return false;
      }
      return true;
    }

    bool sameOrder(List<int> a, List<int> b) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (a[i] != b[i]) return false;
      }
      return true;
    }

    // ⚠️ isDesordre DOIT être testé AVANT isOrdre :
    //    "Désordre" contient "ordre" → sans ce garde-fou, isOrdre serait true pour Désordre !
    final isDesordre = typeLower.contains('désordre') || typeLower.contains('desordre');
    final isOrdre = typeLower.contains('ordre') && !isDesordre;

    if (typeLower.contains('simple gagnant')) {
      return nums.isNotEmpty && arrivee.isNotEmpty && nums.first == arrivee.first;
    }
    if (typeLower.contains('simple placé') || typeLower.contains('simple place')) {
      return nums.isNotEmpty && arrivee.take(3).contains(nums.first);
    }
    if (typeLower.contains('couplé gagnant') || typeLower.contains('couple gagnant')) {
      if (nums.length < 2 || arrivee.length < 2) return false;
      return sameSet(nums.take(2).toList(), arrivee.take(2).toList());
    }
    if (typeLower.contains('couplé placé') || typeLower.contains('couple placé') ||
        typeLower.contains('couplé place') || typeLower.contains('couple place')) {
      if (nums.length < 2 || arrivee.length < 3) return false;
      final top3 = arrivee.take(3).toSet();
      return nums.take(2).every(top3.contains);
    }
    if (typeLower.contains('trio')) {
      if (nums.length < 3 || arrivee.length < 3) return false;
      return sameSet(nums.take(3).toList(), arrivee.take(3).toList());
    }
    if (typeLower.contains('tiercé') || typeLower.contains('tierce')) {
      if (nums.length < 3 || arrivee.length < 3) return false;
      final a = nums.take(3).toList();
      final b = arrivee.take(3).toList();
      return isOrdre ? sameOrder(a, b) : sameSet(a, b);
    }
    if (typeLower.contains('quarté') || typeLower.contains('quarte')) {
      if (nums.length < 4 || arrivee.length < 4) return false;
      final a = nums.take(4).toList();
      final b = arrivee.take(4).toList();
      return isOrdre ? sameOrder(a, b) : sameSet(a, b);
    }
    if (typeLower.contains('quinté') || typeLower.contains('quinte')) {
      if (nums.length < 5 || arrivee.length < 5) return false;
      final a = nums.take(5).toList();
      final b = arrivee.take(5).toList();
      return isOrdre ? sameOrder(a, b) : sameSet(a, b);
    }
    return false;
  }

  /// ★ v10.55 — Wrapper public pour premium_utils.dart (évite de dupliquer la logique).
  /// Délègue directement à _estPremiumExactGagnantStrict — ne modifie rien.
  bool estPremiumGagnantStrict({
    required PremiumPronosticDuJour premium,
    required IaPronostic prono,
  }) => _estPremiumExactGagnantStrict(premium: premium, prono: prono);

  /// ★ v10.55 — Getter public pour accéder aux premiums d'un jour spécifique.
  /// Utilisé par ia_calendrier_tab pour afficher le badge doré sur les cartes.
  /// Retourne une liste vide si aucun premium n'a été enregistré ce jour-là.
  List<PremiumPronosticDuJour> premiumsPourDate(int annee, int mois, int jour) {
    final dateKey = '${annee.toString().padLeft(4, '0')}-'
        '${mois.toString().padLeft(2, '0')}-'
        '${jour.toString().padLeft(2, '0')}';
    return List<PremiumPronosticDuJour>.unmodifiable(
      _premiumHistorique[dateKey] ?? const [],
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  //  ★ v10.57 — SÉRIES PREMIUM GAGNANTES
  //
  //  Règles strictes :
  //   • 1 seule victoire comptée par jour et par sourceWidget (dédoublonnage)
  //   • Jours calendaires consécutifs uniquement (gap = série brisée)
  //   • Validation via _estPremiumExactGagnantStrict() — jamais via score/couleur
  //   • Série affichée à partir de 2 jours gagnants consécutifs
  //   • Ne touche PAS : apprentissage IA, poids, reset, analyseJourneeComplete
  // ─────────────────────────────────────────────────────────────────────────

  /// Vérifie si un sourceWidget donné a eu AU MOINS UN pronostic premium
  /// gagnant strict ce jour-là. Dédoublonne : plusieurs entrées = 1 seul vote.
  ///
  /// ★ A1 — SOURCE DU PRONOSTIC : mémoire de travail ET archive.
  ///   Un pronostic gagnant évincé de la mémoire de travail (plafond 600) était
  ///   introuvable : la journée était sautée et la série retombait à 0. Le repli
  ///   sur l'archive permet de retrouver la fiche sans jamais la réinjecter ni
  ///   la modifier. L'archive doit être chargée (voir `main()` — R1) pour que
  ///   ce repli opère.
  ///
  /// ★ A2 — ARBITRAGE, et non plus simple repli d'ABSENCE :
  ///   l'ancien code était `getPronostic(...) ?? versionRetenue(...)`, donc une
  ///   fiche ACTIVE **non résolue** masquait une fiche ARCHIVÉE **résolue** :
  ///   la victoire était perdue et la série interrompue à tort. La sélection
  ///   passe désormais par [_versionLaPlusAutoritaire], qui applique les règles
  ///   documentées plus bas. Aucune règle de victoire n'est touchée :
  ///   `_estPremiumExactGagnantStrict` reçoit simplement une fiche PLUS
  ///   autoritaire, jamais une fiche recombinée ni inventée.
  bool _premiumSourceGagnantLeJour(String sourceWidget, String dateKey) {
    final premiumsDuJour = _premiumHistorique[dateKey] ?? [];
    // Garder uniquement les entrées pour ce widget (dédoublonnage par courseKey)
    final seen = <String>{};
    for (final p in premiumsDuJour) {
      if (p.sourceWidget != sourceWidget) continue;
      if (!seen.add(p.courseKey)) continue; // doublon même course → skip
      // A2 : actif ET archive sont lus, puis arbitrés par autorité.
      // `getPronostic` reste INCHANGÉ (il ne connaît que la mémoire active).
      final prono = _versionLaPlusAutoritaire(
        getPronostic(p.courseKey),
        IaArchiveService.instance.versionRetenue(p.courseKey),
      );
      if (prono == null) continue;
      if (_estPremiumExactGagnantStrict(premium: p, prono: prono)) return true;
    }
    return false;
  }

  /// Calcule la série de victoires consécutives pour un sourceWidget donné,
  /// en remontant jour par jour à partir de [dateReference] (inclus).
  ///
  /// Sécurités :
  ///   • Un seul vote par jour/widget (dédoublonnage courseKey)
  ///   • Gap d'un seul jour = série brisée immédiatement
  ///   • Limite à 90 jours (= _premiumHistoriqueMaxJours) pour éviter boucle infinie
  PremiumStreak calculerStreakPremium({
    required String sourceWidget,
    required DateTime dateReference,
  }) {
    int streak = 0;
    DateTime cursor = DateTime(
      dateReference.year,
      dateReference.month,
      dateReference.day,
    );

    for (int i = 0; i < _premiumHistoriqueMaxJours; i++) {
      final dateKey = '${cursor.year.toString().padLeft(4, '0')}-'
          '${cursor.month.toString().padLeft(2, '0')}-'
          '${cursor.day.toString().padLeft(2, '0')}';

      if (!_premiumSourceGagnantLeJour(sourceWidget, dateKey)) break;

      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }

    return PremiumStreak(
      sourceWidget: sourceWidget,
      jours: streak,
      dateFin: dateReference,
    );
  }

  /// Calcule les séries actives pour tous les 5 widgets premium,
  /// triées du plus grand streak au plus petit, filtrées à ≥ 2 jours.
  /// Utilisé par ia_calendrier_tab pour afficher le bandeau séries.
  List<PremiumStreak> calculerToutesStreaksPremium(DateTime dateReference) {
    const sources = [
      'conseilJour',
      'meilleurPari',
      'topEquilibre',
      'plusSur',
      'plusRentable',
    ];
    return sources
        .map((s) => calculerStreakPremium(
              sourceWidget: s,
              dateReference: dateReference,
            ))
        .where((s) => s.actif) // ≥ 2 jours
        .toList()
      ..sort((a, b) => b.jours.compareTo(a.jours)); // tri décroissant
  }

  // ★ v10.37 v1 : Charger les courseKeys v1 (compat, lecture seule)
  Future<void> _chargerPremiumDuJour() async {
    final prefs   = await SharedPreferences.getInstance();
    final stored  = prefs.getString(_premiumDuJourKey) ?? '';
    if (stored.isEmpty) return;
    final parts   = stored.split('|');
    if (parts.length < 2) return;
    final today   = _todayKey();
    if (parts[0] == today) {
      _premiumCourseKeys = Set<String>.from(
        parts[1].split(',').where((k) => k.isNotEmpty),
      );
    } else {
      _premiumCourseKeys = {};
    }
  }

  // ★ v10.38 : Charger l'historique multi-jours depuis SharedPreferences
  Future<void> _chargerPremiumHistorique() async {
    try {
      final prefs  = await SharedPreferences.getInstance();
      final stored = prefs.getString(_premiumHistoriqueKey) ?? '';
      if (stored.isEmpty) {
        _premiumHistorique = {};
        return;
      }
      final decoded  = jsonDecode(stored) as Map<String, dynamic>;
      final entries  = decoded['entries'] as Map<String, dynamic>? ?? {};
      _premiumHistorique = {};
      for (final kv in entries.entries) {
        final items = (kv.value as List<dynamic>? ?? [])
            .map((e) => PremiumPronosticDuJour.fromJson(
                e as Map<String, dynamic>))
            .toList();
        _premiumHistorique[kv.key] = items;
      }
    } catch (_) {
      _premiumHistorique = {}; // Erreur de parsing → historique vide, pas d'étoile
    }
  }

  // ★ v10.50 — Rechargement des données premium depuis SharedPreferences
  // Utilisé après purge manuelle (bouton "Réinitialiser étoiles premium")
  // pour vider immédiatement les caches mémoire et déclencher un rebuild UI.
  Future<void> rechargerDonneesPremium() async {
    // Vider les caches mémoire (les clés SP ont déjà été supprimées par l'appelant)
    _premiumCourseKeys = {};
    _premiumHistorique = {};
    // Recharger depuis SP (va lire les valeurs vides/absentes → reset effectif)
    await _chargerPremiumDuJour();
    await _chargerPremiumHistorique();
    // Notifier les listeners pour rafraîchir le calendrier et l'UI
    notifyListeners();
  }

  // ★ v10.51 — Reset étoile premium par date (outil admin/debug calendrier)
  // ══════════════════════════════════════════════════════════════════════════
  // Supprime UNIQUEMENT l'étoile premium d'une date précise dans l'historique.
  // Si la date est aujourd'hui → supprime aussi ia_premium_du_jour_v1.
  // NE TOUCHE PAS : mémoire IA, poids, apprentissage, pronostics, résultats.
  // ══════════════════════════════════════════════════════════════════════════
  Future<void> resetPremiumPourDate(DateTime date) async {
    // Construire la clé au même format que _todayKey() : "yyyy-MM-dd"
    final keyDate =
        '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

    // ★ B5c-P2 : les DEUX écritures de cette méthode (réécriture de
    //   l'historique puis suppression éventuelle du pronostic du jour) forment
    //   UNE SEULE unité protégée — un reset ne peut plus s'intercaler entre
    //   elles. Ordre strictement conservé, aucune sauvegarde ajoutée.
    //   Les lectures et le traitement JSON restent identiques.
    await _ecrireProtege((prefs) async {
      // 1. Supprimer l'entrée de l'historique premium pour cette date
      final raw = prefs.getString(_premiumHistoriqueKey);
      if (raw != null && raw.isNotEmpty) {
        try {
          final decoded = jsonDecode(raw) as Map<String, dynamic>;
          if (decoded.containsKey('entries')) {
            // Format encapsulé {entries: {date: [...]}}
            final entries = decoded['entries'] as Map<String, dynamic>? ?? {};
            entries.remove(keyDate);
            decoded['entries'] = entries;
            await _ecrireOuLeve(prefs, _premiumHistoriqueKey, jsonEncode(decoded));
          } else {
            // Format plat {date: [...]} (compat)
            decoded.remove(keyDate);
            await _ecrireOuLeve(prefs, _premiumHistoriqueKey, jsonEncode(decoded));
          }
        } catch (_) {
          // Parsing échoué → on laisse tel quel, pas de crash
        }
      }

      // 2. Si c'est aujourd'hui → supprimer aussi ia_premium_du_jour_v1
      final todayKey = _todayKey();
      if (keyDate == todayKey) {
        final bool retire = await prefs.remove(_premiumDuJourKey);
        if (!retire) {
          if (kDebugMode) {
            debugPrint('[IaMemory] ⚠️ retrait REFUSÉ par le magasin : '
                '$_premiumDuJourKey');
          }
          throw _EcritureRefuseeParMagasin(_premiumDuJourKey);
        }
        _premiumCourseKeys = {};
      }
    }, propagerErreur: true);

    // 3. Rechargement mémoire + rafraîchissement UI
    _premiumHistorique.remove(keyDate);
    await _chargerPremiumHistorique();
    notifyListeners();
  }

  // ★ v10.51 — Reset TOUTES les étoiles premium (outil admin/debug calendrier)
  // ══════════════════════════════════════════════════════════════════════════
  // Supprime l'intégralité de l'historique premium ET le pronostic du jour.
  // Identique au bouton "Réinitialiser étoiles premium" du profil, mais
  // accessible directement depuis le calendrier IA.
  // NE TOUCHE PAS : mémoire IA, poids, apprentissage, pronostics, résultats.
  //
  // ★ BL1-A07 — PERTE IRRÉVERSIBLE DE TRAÇABILITÉ, DOCUMENTÉE ET NON
  //   « CORRIGÉE » — LE COMPORTEMENT EST ANNONCÉ ET CONFIRMÉ.
  //
  //   MESURE : cette méthode (et `resetPremiumPourDate`) SUPPRIME des jours
  //   PASSÉS de l'historique premium. Or `enregistrerPronosticsPremiumDuJour`
  //   ne réécrit QUE le jour présent : les entrées supprimées ne peuvent donc
  //   JAMAIS être reconstituées. Les deux appels sont précédés d'un
  //   `AlertDialog` de confirmation (l.544/548 et 597/601) qui annonce
  //   l'irréversibilité.
  //
  //   CE QUI EST PERDU, MESURÉ : séries premium de l'écran Home
  //   (`home_screen:446-450`), palier OR et badges dorés, et la traçabilité
  //   du backtesting (`ia_tab_backtesting:1480`).
  //   CE QUI N'EST PAS TOUCHÉ, PROUVÉ : aucune mémoire IA, aucun poids,
  //   aucun apprentissage, aucun pronostic, aucun résultat. L'apprentissage
  //   N'EST PAS affecté.
  //
  //   POURQUOI AUCUNE CORRECTION N'EST APPLIQUÉE : ce n'est pas un défaut de
  //   raccordement mais une ACTION UTILISATEUR EXPLICITE, annoncée comme
  //   irréversible. La « corriger » reviendrait soit à interdire une fonction
  //   voulue, soit à reconstituer des étoiles passées — ce que la consigne
  //   interdit formellement (« ne pas reconstituer ni inventer »).
  //   STATUT : DIFFÉRENCE MÉTIER JUSTIFIÉE. Risque résiduel à connaître :
  //   après un reset, un backtesting lancé plus tard portera sur un
  //   historique premium plus court, sans que l'interface ne le signale.
  // ══════════════════════════════════════════════════════════════════════════
  Future<void> resetToutesEtoilesPremium() async {
    // ★ B5c-P2 : les DEUX suppressions forment UNE SEULE unité protégée —
    //   un reset ne peut plus s'intercaler entre elles. Ordre conservé
    //   (historique puis jour), aucune sauvegarde ajoutée, clés inchangées.
    // ★ B5c-C2 : propagation historique rétablie — avant P2, l'exception
    //   remontait avant le vidage des caches RAM et `notifyListeners()`.
    await _ecrireProtege((prefs) async {
      await _retirerOuLeve(prefs, _premiumHistoriqueKey);
      await _retirerOuLeve(prefs, _premiumDuJourKey);
    }, propagerErreur: true);
    // Vider les caches mémoire
    _premiumHistorique = {};
    _premiumCourseKeys = {};
    // Recharger (va lire les valeurs vides → état propre)
    await _chargerPremiumDuJour();
    await _chargerPremiumHistorique();
    notifyListeners();
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  v10.62 — FIGEAGE DES 5 WIDGETS PREMIUM DU JOUR
  //  Clé : premium_widgets_selection_jour_v1
  //  Format : {"YYYY-MM-DD": {"conseilJour": {...}, "meilleurPari": {...}, ...}}
  //  RÈGLE : date + sourceWidget = UNE SEULE sélection officielle (idempotent).
  //  Ne concerne PAS les pronostics généraux, le calendrier, ni l'analyse journée.
  // ══════════════════════════════════════════════════════════════════════════

  /// Retourne true si [sourceWidget] fait partie des 5 widgets premium autorisés.
  bool estSourceWidgetPremiumFigee(String sourceWidget) =>
      sourcesWidgetsPremiumFiges.contains(sourceWidget);

  /// Charge toutes les sélections figées pour [date] depuis SharedPreferences.
  /// Retourne une Map {sourceWidget → SelectionWidgetPremiumDuJour}.
  /// Les entrées dont le sourceWidget n'est pas dans [sourcesWidgetsPremiumFiges]
  /// sont ignorées silencieusement (sécurité anti-corruption).
  Future<Map<String, SelectionWidgetPremiumDuJour>>
      chargerSelectionsWidgetsPremiumDuJour(DateTime date) async {
    try {
      final prefs   = await SharedPreferences.getInstance();
      final raw     = prefs.getString(premiumWidgetsSelectionKey);
      final dateKey = _dateKey(date);

      if (raw == null || raw.isEmpty) return {};

      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return {};

      final entries = decoded[dateKey];
      if (entries is! Map<String, dynamic>) return {};

      final result = <String, SelectionWidgetPremiumDuJour>{};
      for (final entry in entries.entries) {
        if (!estSourceWidgetPremiumFigee(entry.key)) continue;
        try {
          final sel = SelectionWidgetPremiumDuJour.fromJson(
              Map<String, dynamic>.from(entry.value as Map));
          if (sel.estValide) result[entry.key] = sel;
        } catch (_) {}
      }
      return result;
    } catch (_) {
      return {};
    }
  }

  /// Sauvegarde [selection] dans SharedPreferences.
  /// IDEMPOTENT : si une sélection valide existe déjà pour cette date + sourceWidget,
  /// elle n'est PAS remplacée (règle de figeage).
  /// Préconditions vérifiées avant écriture :
  ///   • sourceWidget dans [sourcesWidgetsPremiumFiges]
  ///   • courseKey non vide
  ///   • typePari non vide
  ///   • numeros non vide
  Future<void> sauvegarderSelectionWidgetPremiumDuJour(
      SelectionWidgetPremiumDuJour selection) async {
    if (!estSourceWidgetPremiumFigee(selection.sourceWidget)) {
      if (kDebugMode) {
        debugPrint('[PremiumFigeage] ⛔ sourceWidget invalide : ${selection.sourceWidget}');
      }
      return;
    }
    if (!selection.estValide) {
      if (kDebugMode) {
        debugPrint('[PremiumFigeage] ⛔ Sélection invalide — '
            'courseKey=${selection.courseKey} typePari=${selection.typePari} '
            'numeros=${selection.numeros}');
      }
      return;
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final raw   = prefs.getString(premiumWidgetsSelectionKey);

      Map<String, dynamic> root = {};
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) root = Map<String, dynamic>.from(decoded);
      }

      final dateEntries = Map<String, dynamic>.from(
          root[selection.dateKey] as Map? ?? {});

      // ─ Règle critique : une date + un des 5 widgets = une seule sélection ─
      final existant = dateEntries[selection.sourceWidget];
      if (existant != null) {
        // Vérifier que l'existant est valide (non corrompu)
        try {
          final s = SelectionWidgetPremiumDuJour.fromJson(
              Map<String, dynamic>.from(existant as Map));
          if (s.estValide) {
            if (kDebugMode) {
              debugPrint('[PremiumFigeage] ✅ Déjà figé — ${selection.sourceWidget} '
                  '@ ${selection.dateKey} (courseKey=${s.courseKey})');
            }
            return; // déjà figé et valide → on ne touche pas
          }
          // existant corrompu → on remplace
          if (kDebugMode) {
            debugPrint('[PremiumFigeage] ⚠️ Entrée corrompue remplacée — '
                '${selection.sourceWidget} @ ${selection.dateKey}');
          }
        } catch (_) {
          // parse échoué → entrée corrompue, on remplace
        }
      }

      dateEntries[selection.sourceWidget] = selection.toJson();
      root[selection.dateKey] = dateEntries;

      // ★ B5c-P2 : écriture directe protégée. La sérialisation reste dans
      //   l'action, donc contemporaine de l'écriture réelle comme avant.
      //   Le `catch (e)` englobant de la méthode est conservé à l'identique.
      // ★ B5c-C2 : propagation historique rétablie. Le `catch (e)` englobant
      //   avale l'exception comme avant P2 et RÉÉMET le log « ❌ Erreur
      //   sauvegarde » qui avait disparu en P2.
      await _ecrireProtege(
          (prefs) => _ecrireOuLeve(
              prefs, premiumWidgetsSelectionKey, jsonEncode(root)),
          propagerErreur: true);
      if (kDebugMode) {
        debugPrint('[PremiumFigeage] 💾 Sauvegardé — ${selection.sourceWidget} '
            '@ ${selection.dateKey} | courseKey=${selection.courseKey} '
            '| typePari=${selection.typePari} | numeros=${selection.numeros}');
      }
    } catch (e) {
      if (kDebugMode) debugPrint('[PremiumFigeage] ❌ Erreur sauvegarde : $e');
    }
  }

  /// Pattern get-or-create pour un widget premium.
  ///
  /// Si une sélection valide existe déjà pour [date] + [sourceWidget] → la retourne.
  /// Si aucune sélection valide → appelle [calculerSelection], sauvegarde si valide,
  ///   et la retourne.
  /// Si [calculerSelection] retourne une sélection invalide → la retourne SANS
  ///   sauvegarder (autoriser un nouveau calcul plus tard dans la journée).
  ///
  /// Throw [ArgumentError] si [sourceWidget] n'est pas dans [sourcesWidgetsPremiumFiges].
  Future<SelectionWidgetPremiumDuJour> obtenirOuCreerSelectionWidgetPremiumDuJour({
    required DateTime date,
    required String sourceWidget,
    required SelectionWidgetPremiumDuJour Function() calculerSelection,
  }) async {
    if (!estSourceWidgetPremiumFigee(sourceWidget)) {
      throw ArgumentError(
          'obtenirOuCreerSelectionWidgetPremiumDuJour: '
          'sourceWidget "$sourceWidget" non autorisé. '
          'Utiliser uniquement les 5 widgets premium.');
    }

    // 1. Charger les sélections existantes pour ce jour
    final existantes = await chargerSelectionsWidgetsPremiumDuJour(date);
    final dejaSauvegardee = existantes[sourceWidget];
    if (dejaSauvegardee != null) {
      if (kDebugMode) {
        debugPrint('[PremiumFigeage] 🔒 Figé retourné — $sourceWidget '
            '@ ${_dateKey(date)} (courseKey=${dejaSauvegardee.courseKey})');
      }
      return dejaSauvegardee;
    }

    // 2. Calculer une nouvelle sélection
    final nouvelle = calculerSelection();

    // 3. Ne sauvegarder que si la sélection est valide
    if (!nouvelle.estValide) {
      if (kDebugMode) {
        debugPrint('[PremiumFigeage] ⏳ Sélection invalide — $sourceWidget '
            '@ ${_dateKey(date)} : pas de sauvegarde (recalcul autorisé)');
      }
      return nouvelle; // retourner sans figer
    }

    // 4. Sauvegarder (idempotent — double protection)
    await sauvegarderSelectionWidgetPremiumDuJour(nouvelle);
    return nouvelle;
  }

  // ══════════════════════════════════════════════════════════════════════════

  // ★ Lot 4 ── Statistiques de compression ─────────────────────────────────
  /// Retourne la taille estimée des données IA en mémoire (pour affichage profil)
  Future<Map<String, dynamic>> statsCompression() async {
    try {
      final prefs     = await SharedPreferences.getInstance();
      final b64Gz     = prefs.getString(_compressionKey) ?? '';
      final rawList   = prefs.getStringList(_pronosticsKey) ?? [];

      final sizeGz    = b64Gz.length;
      final sizeRaw   = rawList.fold(0, (s, e) => s + e.length);
      final ratio     = sizeRaw > 0 && sizeGz > 0
          ? (1 - sizeGz / sizeRaw) * 100 : 0.0;

      return {
        'nbPronostics':    _pronostics.length,
        'sizeGzBytes':     sizeGz,
        'sizeRawBytes':    sizeRaw,
        'ratioCompression': ratio.clamp(0.0, 99.0),
        'isCompressed':    b64Gz.isNotEmpty,
        'nbSansResultat':  _pronostics.where((p) => !p.resultatsReels).length,
        'nbAvecResultat':  _pronostics.where((p) =>  p.resultatsReels).length,
      };
    } catch (_) { return {}; }
  }
}

// ─── Classe interne : agrégat jour/type pour la migration v9.95 ───────────────
class _AgregJour {
  int nb = 0, bon = 0, ord = 0, des = 0;
}

// ─── Classe interne : stats par discipline pour le rapport journalier ─────────
class _TypePariStats {
  final String type;
  int nb = 0, fg = 0, ft3 = 0;
  double totalScore = 0;
  _TypePariStats(this.type);
  void add(int? rang, double score) {
    nb++;
    totalScore += score;
    if (rang != null) {
      if (rang == 1) fg++;
      if (rang <= 3) ft3++;
    }
  }
}

class _DiscStats {
  final String discipline;
  int nb = 0, fg = 0, ft3 = 0, ft5 = 0;
  double totalScore = 0;
  _DiscStats(this.discipline);
  void add(int? rang, double score) {
    nb++;
    totalScore += score;
    if (rang == null) return;
    if (rang == 1) fg++;
    if (rang <= 3) ft3++;
    if (rang <= 5) ft5++;
  }
}

// ─── Résultat de l'analyse journée ────────────────────────────────────────────
class AnalyseJourneeResultat {
  final bool succes;
  final DateTime? dateAnalysee;
  final int nbCoursesAnalysees;    // courses passées traitées (avec ou sans résultat)
  final int nbNouveauxResultats;   // courses avec résultat PMU comparé au pronostic IA
  final int nbPronosticsAjoutes;   // nouveaux pronostics IA créés par l'analyse
  final int nbCoursesEchouees;     // vraies erreurs réseau/parse
  final int nbCoursesFutures;      // courses ignorées car pas encore courues
  final int nbSansResultat;        // courses passées mais résultat PMU pas encore dispo
  final List<String> coursesAnalysees;
  final List<String> erreurs;
  final Map<String, double> poidsApres;
  final int nbMisesAJour;
  final String? messageErreur;
  final RapportJournalier? rapport;

  const AnalyseJourneeResultat({
    required this.succes,
    this.dateAnalysee,
    this.nbCoursesAnalysees = 0,
    this.nbNouveauxResultats = 0,
    this.nbPronosticsAjoutes = 0,
    this.nbCoursesEchouees = 0,
    this.nbCoursesFutures = 0,
    this.nbSansResultat = 0,
    this.coursesAnalysees = const [],
    this.erreurs = const [],
    this.poidsApres = const {},
    this.nbMisesAJour = 0,
    this.messageErreur,
    this.rapport,
  });

  factory AnalyseJourneeResultat.erreur(String msg) => AnalyseJourneeResultat(
    succes: false,
    messageErreur: msg,
  );

  /// Cas "pas encore de données" — pas une vraie erreur, juste vide (première utilisation / soir)
  factory AnalyseJourneeResultat.vide(String msg) => AnalyseJourneeResultat(
    succes: false,
    messageErreur: msg,
    nbCoursesFutures: -1, // sentinelle : -1 = cas "vide/info", pas une vraie erreur
  );

  /// Vrai si c'est un cas "vide/info" (pas une erreur réseau ou logique)
  bool get isVide => !succes && nbCoursesFutures == -1;
}

// ─── Stats cumulatives par type de pari (persistées, toujours à jour) ────────
//
//  Alimentées par chaque `validatePrediction` de l'utilisateur.
//  Stockées dans SharedPreferences (clé ia_stats_types_v1).
//  Représentent le taux de réussite réel de TOUS les paris de l'utilisateur
//  depuis le début, groupés par type.
//
//  Types gérés : Simple Gagnant, Placé, Gagnant+Placé, Couplé Gagnant,
//                Couplé Placé, Tiercé, Quarté+, Quinté+
// ─────────────────────────────────────────────────────────────────────────────

class StatsTypePari {
  final String typePari;
  int nbJoues;    // total de paris de ce type enregistrés par l'utilisateur
  int nbGagnes;   // paris marqués isCorrect = true
  int nbPerdus;   // paris marqués isCorrect = false
  double gainNet; // somme des gainNet de ce type

  StatsTypePari({
    required this.typePari,
    this.nbJoues  = 0,
    this.nbGagnes = 0,
    this.nbPerdus = 0,
    this.gainNet  = 0,
  });

  // Paris en attente (aucun résultat encore)
  int get nbEnAttente => nbJoues - nbGagnes - nbPerdus;

  // Taux de réussite sur les paris résolus seulement
  double get tauxReussite {
    final resolus = nbGagnes + nbPerdus;
    return resolus > 0 ? nbGagnes / resolus * 100 : 0;
  }

  // Emoji représentatif du type de pari
  String get emoji {
    switch (typePari) {
      case 'Simple Gagnant':   return '🥇';
      case 'Simple Placé':     return '🏅';
      case 'Placé':            return '🏅';
      case 'Gagnant+Placé':    return '🎯';
      case 'Couplé Gagnant':   return '🔗';
      case 'Couplé Placé':     return '🔗';
      case 'Couplé Ordre':     return '🔢';
      case 'Couplé Désordre':  return '🔄';
      case 'Tiercé':           return '🥉';
      case 'Tiercé Ordre':     return '🔢';
      case 'Tiercé Désordre':  return '🥉';
      case 'Quarté+':          return '4️⃣';
      case 'Quinté+':          return '5️⃣';
      default:                 return '🎰';
    }
  }

  // Ordre d'affichage logique (du plus simple au plus complexe)
  int get ordreAffichage {
    const ordre = [
      'Simple Gagnant', 'Simple Placé', 'Placé', 'Gagnant+Placé',
      'Couplé Gagnant', 'Couplé Placé', 'Couplé Ordre', 'Couplé Désordre',
      'Tiercé', 'Tiercé Ordre', 'Tiercé Désordre',
      'Quarté+', 'Quinté+',
    ];
    final idx = ordre.indexOf(typePari);
    return idx >= 0 ? idx : 99;
  }

  Map<String, dynamic> toJson() => {
    'tp': typePari,
    'nj': nbJoues,
    'ng': nbGagnes,
    'np': nbPerdus,
    'gn': gainNet,
  };

  factory StatsTypePari.fromJson(Map<String, dynamic> j) => StatsTypePari(
    typePari: j['tp'] as String? ?? '',
    nbJoues:  j['nj'] as int? ?? 0,
    nbGagnes: j['ng'] as int? ?? 0,
    nbPerdus: j['np'] as int? ?? 0,
    gainNet:  (j['gn'] as num?)?.toDouble() ?? 0,
  );
}

// ─── Précision IA réelle (basée sur les vrais résultats PMU) ──────────────────
//
//  LOGIQUE CORRECTE : l'IA produit un classement de chevaux par score (0-100).
//  On mesure 3 niveaux de précision RÉELS depuis les IaPronostic résolus :
//
//   • Niveau 1 "Gagnant"  → le favori IA (score le + haut) arrive 1er
//                           Indicateur pour : Simple Gagnant
//
//   • Niveau 2 "Placé"    → le favori IA arrive dans les 3 premiers
//                           Indicateur pour : Couplé, Tiercé, Gagnant+Placé
//
//   • Niveau 3 "Sélectif" → au moins 4 des 5 premiers IA sont dans le top 5 réel // ★ v10.15
//                           Indicateur pour : Quarté+, Quinté+
//
//  Ces 3 métriques sont cohérentes avec ce que l'IA fait vraiment.
//  Elles alimentent DIRECTEMENT l'ajustement des poids via le gradient :
//   → Si "Gagnant" est faible : booster le critère `cote` (cote révèle le gagnant)
//   → Si "Placé" est faible   : booster `forme` (forme prédit le top3)
//   → Si "Sélectif" est faible: booster `constance` (régularité prédit le top5)
//
//  Stocké dans SharedPreferences (clé ia_precision_v2).
//  Historique glissant 60 jours par niveau.
// ─────────────────────────────────────────────────────────────────────────────

// ─── Précision IA par type de pari (réelle, basée sur conseils IA vs PMU) ────
//
//  Pour chaque type de pari que l'IA conseille (Quinté+, Simple Gagnant, etc.)
//  on mesure combien de fois le conseil était bon selon les règles métier.
//
//  Alimentée automatiquement par analyseJourneeComplete via _mettreAJourPrecisionIA.
// ─────────────────────────────────────────────────────────────────────────────
class StatsPrecisionParType {
  final String typePari;

  // ── Fenêtre glissante 60j (pour l'affichage et l'apprentissage IA) ──────
  int nbTotal;    // nombre total de pronostics IA (60j glissants)
  int nbBons;     // bons conseils (60j)
  int nbOrdre;    // bons en ORDRE EXACT (60j) — Tiercé/Quarté+/Quinté+
  int nbDesordre; // bons en DÉSORDRE (60j)

  // ── Compteurs permanents depuis l'installation ──────────────────────────
  // Jamais effacés, même quand la fenêtre glissante tourne
  int nbTotalAll;    // total depuis l'installation
  int nbBonsAll;     // bons depuis l'installation
  int nbOrdreAll;    // ordre depuis l'installation
  int nbDesordreAll; // désordre depuis l'installation

  // ── Historique complet par jour (toutes dates, jamais tronqué) ──────────
  // {'d': 'YYYY-MM-DD', 'nb': N, 'bon': N, 'ord': N, 'des': N}
  final List<Map<String, dynamic>> historiqueComplet;

  // ── Fenêtre glissante 60j (vue filtrée de historiqueComplet) ─────────────
  final List<Map<String, dynamic>> historique;

  StatsPrecisionParType({
    required this.typePari,
    this.nbTotal       = 0,
    this.nbBons        = 0,
    this.nbOrdre       = 0,
    this.nbDesordre    = 0,
    this.nbTotalAll    = 0,
    this.nbBonsAll     = 0,
    this.nbOrdreAll    = 0,
    this.nbDesordreAll = 0,
    List<Map<String, dynamic>>? historique,
    List<Map<String, dynamic>>? historiqueComplet,
  })  : historique        = historique ?? [],
        historiqueComplet = historiqueComplet ?? [];

  /// Taux de réussite fenêtre 60j (pour l'IA)
  double get tauxReussite => nbTotal > 0 ? nbBons / nbTotal * 100 : 0;

  /// Taux de réussite global depuis l'installation
  double get tauxReussiteAll => nbTotalAll > 0 ? nbBonsAll / nbTotalAll * 100 : 0;

  /// Stats filtrées par période — retourne {nb, bons, ordre, desordre}
  Map<String, int> statsPourPeriode(DateTime debut, DateTime fin) {
    int nb = 0, bons = 0, ord = 0, des = 0;
    for (final e in historiqueComplet) {
      final ds = e['d'] as String? ?? '';
      if (ds.isEmpty) continue;
      final parts = ds.split('-');
      if (parts.length != 3) continue;
      final d = DateTime(int.parse(parts[0]), int.parse(parts[1]), int.parse(parts[2]));
      if (d.isBefore(debut) || d.isAfter(fin)) continue;
      nb   += e['nb']  as int? ?? 0;
      bons += e['bon'] as int? ?? 0;
      ord  += e['ord'] as int? ?? 0;
      des  += e['des'] as int? ?? 0;
    }
    return {'nb': nb, 'bons': bons, 'ordre': ord, 'desordre': des};
  }

  /// ★ LOT Z3-A — SOURCE UNIQUE de la précision d'UNE journée.
  ///
  /// DÉFAUT MESURÉ (`test/z3_reproduction_n5_n6_filtres_test.dart`, Z3-A) :
  /// sur la MÊME journée, deux filtres de `ia_performance_screen` donnaient
  /// deux totaux différents — mesuré `« Aujourd'hui »` = 2 / `« Période
  /// incluant aujourd'hui »` = 0 :
  ///   • `« Aujourd'hui »` lisait `precisionAujourdhuiDepuisPronostics`
  ///     (pronostics bruts, temps réel) ⇒ nb = 2 ;
  ///   • `« Période personnalisée »` délègue à `statsPourPeriode`, qui lit
  ///     `historiqueComplet` — alimenté UNIQUEMENT par
  ///     `analyseJourneeComplete()`, donc vide pour aujourd'hui avant
  ///     l'analyse du soir ⇒ nb = 0.
  ///
  /// CETTE MÉTHODE est désormais la seule lecture d'une journée : elle
  /// agrège **les deux** sources, sans en privilégier une.
  ///
  /// ⚠️ PÉRIMÈTRE VOLONTAIREMENT RESTREINT — elle ne remplace PAS
  ///    `statsPourPeriode`, qui reste INCHANGÉE :
  ///      – elle ne couvre qu'UNE date (celle de `aujourd'hui`), pas une plage ;
  ///      – elle n'ajoute rien pour une date passée : `historiqueComplet`
  ///        contient déjà ces journées, et la source temps réel ne rend que
  ///        le jour courant (`precisionAujourdhuiDepuisPronostics`). Pour une
  ///        date ≠ aujourd'hui, le résultat est donc EXACTEMENT
  ///        `statsPourPeriode(d, d)` — aucune double comptabilisation.
  ///
  /// Les règles d'éligibilité et de « bon conseil » ne sont pas réécrites :
  /// elles restent celles de `precisionAujourdhuiDepuisPronostics`
  /// (`resultatsReels`, `typePariConseille` valide, `_estBonConseilParType`).
  /// Aucun poids, seuil, ELO ni apprentissage n'est touché : c'est de la
  /// lecture seule.
  Map<String, int> statsJourUnique(DateTime jour, DateTime aujourdhui) {
    final DateTime d =
        DateTime(jour.year, jour.month, jour.day);
    final DateTime auj =
        DateTime(aujourdhui.year, aujourdhui.month, aujourdhui.day);

    // Source 1 — historique persisté (toutes dates).
    final Map<String, int> hist = statsPourPeriode(d, d);

    // Source 2 — temps réel, UNIQUEMENT si la date demandée est aujourd'hui
    // (le getter ne rend que le jour courant : l'appeler pour une autre date
    //  ajouterait les chiffres du jour à une date qui n'est pas la sienne).
    if (d != auj) return hist;

    final Map<String, int> live =
        IaMemoryService.instance.precisionAujourdhuiDepuisPronostics[typePari] ??
            <String, int>{'nb': 0, 'bons': 0, 'ordre': 0, 'desordre': 0};

    // Pour aujourd'hui, la source temps réel est la plus complète : elle voit
    // les pronostics résolus dans la journée, alors que `historiqueComplet`
    // n'est mis à jour qu'après `analyseJourneeComplete()`. On retient donc
    // le MAXIMUM par compteur — jamais une somme, qui compterait deux fois
    // les mêmes pronostics une fois l'analyse du soir effectuée.
    int maxDe(int a, int b) => a > b ? a : b;
    return <String, int>{
      'nb': maxDe(hist['nb'] ?? 0, live['nb'] ?? 0),
      'bons': maxDe(hist['bons'] ?? 0, live['bons'] ?? 0),
      'ordre': maxDe(hist['ordre'] ?? 0, live['ordre'] ?? 0),
      'desordre': maxDe(hist['desordre'] ?? 0, live['desordre'] ?? 0),
    };
  }

  /// Liste des mois disponibles dans l'historique complet
  List<String> get moisDisponibles {
    final mois = <String>{};
    for (final e in historiqueComplet) {
      final ds = e['d'] as String? ?? '';
      if (ds.length >= 7) mois.add(ds.substring(0, 7)); // 'YYYY-MM'
    }
    final list = mois.toList()..sort((a, b) => b.compareTo(a)); // plus récent en premier
    return list;
  }

  /// Liste des jours disponibles dans l'historique complet (format 'YYYY-MM-DD')
  /// Utilisé pour les boutons de filtre par jour dans l'UI
  List<String> get joursDisponibles {
    final jours = <String>{};
    for (final e in historiqueComplet) {
      final ds = e['d'] as String? ?? '';
      if (ds.length == 10) jours.add(ds); // 'YYYY-MM-DD'
    }
    final list = jours.toList()..sort((a, b) => b.compareTo(a)); // plus récent en premier
    return list;
  }

  /// Tendance sur les 7 derniers jours (depuis historiqueComplet)
  double? get tendance7j {
    final sorted = [...historiqueComplet]
      ..sort((a, b) => (b['d'] as String).compareTo(a['d'] as String));
    if (sorted.length < 4) return null;
    final recent = sorted.take(3).toList();
    final old    = sorted.skip(3).take(4).toList();
    double moyR = 0, moyO = 0;
    for (final e in recent) {
      final nb = e['nb'] as int? ?? 0;
      if (nb > 0) moyR += (e['bon'] as int? ?? 0) / nb * 100;
    }
    for (final e in old) {
      final nb = e['nb'] as int? ?? 0;
      if (nb > 0) moyO += (e['bon'] as int? ?? 0) / nb * 100;
    }
    moyR /= math.max(1, recent.length);
    moyO /= math.max(1, old.length);
    return moyR - moyO;
  }

  /// Ordre d'affichage logique (du plus simple au plus complexe)
  int get ordreAffichage {
    const ordre = [
      'Simple Gagnant', 'Simple Placé', 'Gagnant+Placé',
      'Couplé Gagnant', 'Couplé Placé',
      'Tiercé', 'Quarté+', 'Quinté+', 'À surveiller', 'Inconnu'
    ];
    final idx = ordre.indexOf(typePari);
    return idx >= 0 ? idx : 99;
  }

  /// Emoji représentatif du type de pari
  String get emoji {
    switch (typePari) {
      case 'Simple Gagnant':  return '🥇';
      case 'Simple Placé':    return '🏅';
      case 'Gagnant+Placé':   return '🎖️';
      case 'Couplé Gagnant':  return '🔗';
      case 'Couplé Placé':    return '🔀';
      case 'Tiercé':          return '🎯';
      case 'Quarté+':         return '🃏';
      case 'Quinté+':         return '⭐';
      case 'À surveiller':    return '👁️';
      default:                return '📊';
    }
  }

  /// Enregistre une journée d'analyse
  /// - historiqueComplet : jamais tronqué (mémoire permanente)
  /// - historique        : fenêtre 60j glissants (pour l'IA)
  void ajouterJournee(DateTime date, int nb, int bons, {int ordre = 0, int desordre = 0}) {
    if (nb == 0) return;
    final dateStr = '${date.year}-${date.month.toString().padLeft(2,'0')}-${date.day.toString().padLeft(2,'0')}';

    // ★ v9.90 : FUSION au lieu d'écrasement — les résultats PMU arrivent
    // course par course dans la journée. Si on écrase, les résultats de la
    // passe précédente disparaissent. On cumule donc avec l'existant du jour.
    final existant = historiqueComplet.firstWhere(
      (e) => e['d'] == dateStr,
      orElse: () => <String, dynamic>{},
    );
    final entry = {
      'd':   dateStr,
      'nb':  nb  + (existant['nb']  as int? ?? 0),
      'bon': bons + (existant['bon'] as int? ?? 0),
      'ord': ordre + (existant['ord'] as int? ?? 0),
      'des': desordre + (existant['des'] as int? ?? 0),
    };

    // ── 1. Historique complet (permanent, jamais supprimé) ─────────────────
    historiqueComplet.removeWhere((e) => e['d'] == dateStr);
    historiqueComplet.add(entry);
    historiqueComplet.sort((a, b) => (a['d'] as String).compareTo(b['d'] as String));

    // ── 2. Mise à jour compteurs permanents (cumulatif depuis installation) ─
    nbTotalAll    = 0; nbBonsAll    = 0;
    nbOrdreAll    = 0; nbDesordreAll = 0;
    for (final e in historiqueComplet) {
      nbTotalAll    += e['nb']  as int? ?? 0;
      nbBonsAll     += e['bon'] as int? ?? 0;
      nbOrdreAll    += e['ord'] as int? ?? 0;
      nbDesordreAll += e['des'] as int? ?? 0;
    }

    // ── 3. Fenêtre glissante 60j (pour apprentissage IA) ──────────────────
    historique.removeWhere((e) => e['d'] == dateStr);
    historique.add(entry);
    if (historique.length > 60) {
      historique.sort((a, b) => (a['d'] as String).compareTo(b['d'] as String));
      historique.removeRange(0, historique.length - 60);
    }
    // Recalculer fenêtre 60j
    nbTotal = 0; nbBons = 0; nbOrdre = 0; nbDesordre = 0;
    for (final e in historique) {
      nbTotal    += e['nb']  as int? ?? 0;
      nbBons     += e['bon'] as int? ?? 0;
      nbOrdre    += e['ord'] as int? ?? 0;
      nbDesordre += e['des'] as int? ?? 0;
    }
  }

  Map<String, dynamic> toJson() => {
    'tp':   typePari,
    'nb':   nbTotal,
    'bn':   nbBons,
    'ord':  nbOrdre,
    'des':  nbDesordre,
    'nba':  nbTotalAll,
    'bna':  nbBonsAll,
    'orda': nbOrdreAll,
    'desa': nbDesordreAll,
    'h':    historique,
    'hc':   historiqueComplet,
  };

  factory StatsPrecisionParType.fromJson(Map<String, dynamic> j) {
    final hist  = ((j['h']  as List<dynamic>?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final histC = ((j['hc'] as List<dynamic>?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map)).toList();
    // Rétrocompat : si historiqueComplet vide mais historique présent, on recopie
    final hcFinal = histC.isNotEmpty ? histC : [...hist];
    final s = StatsPrecisionParType(
      typePari:          j['tp']   as String? ?? 'Inconnu',
      nbTotal:           j['nb']   as int? ?? 0,
      nbBons:            j['bn']   as int? ?? 0,
      nbOrdre:           j['ord']  as int? ?? 0,
      nbDesordre:        j['des']  as int? ?? 0,
      nbTotalAll:        j['nba']  as int? ?? 0,
      nbBonsAll:         j['bna']  as int? ?? 0,
      nbOrdreAll:        j['orda'] as int? ?? 0,
      nbDesordreAll:     j['desa'] as int? ?? 0,
      historique:        hist,
      historiqueComplet: hcFinal,
    );
    // Rétrocompat : si compteurs All à 0 mais historique présent, recalculer
    if (s.nbTotalAll == 0 && hcFinal.isNotEmpty) {
      for (final e in hcFinal) {
        s.nbTotalAll    += e['nb']  as int? ?? 0;
        s.nbBonsAll     += e['bon'] as int? ?? 0;
        s.nbOrdreAll    += e['ord'] as int? ?? 0;
        s.nbDesordreAll += e['des'] as int? ?? 0;
      }
    }
    return s;
  }
}


// ─── Rapport journalier complet (persisté, glissant 60 jours) ─────────────────
//
//  Calculé à chaque "Analyse journée" depuis les IaPronostic du jour.
//  Stocké dans SharedPreferences (clé ia_rapports_v1), max 60 entrées.
//
//  Contient :
//   • Taux global de réussite du favori IA (gagnant / top3 / top5)
//   • Taux par discipline (Trot Attelé / Trot Monté / Plat / Obstacle)
//   • Score moyen de performance IA
//   • Nb courses analysées / avec résultat
//   • Nb mises à jour de poids (gradient)
//   • Note de qualité de la journée (A → F)
// ─────────────────────────────────────────────────────────────────────────────

class StatsDisciplineJour {
  final String discipline;
  final int nbCourses;
  final int favoriGagnant;
  final int favoriTop3;
  final int favoriTop5;
  final double scoreMoyen;

  const StatsDisciplineJour({
    required this.discipline,
    required this.nbCourses,
    required this.favoriGagnant,
    required this.favoriTop3,
    required this.favoriTop5,
    required this.scoreMoyen,
  });

  double get tauxGagnant => nbCourses > 0 ? favoriGagnant / nbCourses * 100 : 0;
  double get tauxTop3    => nbCourses > 0 ? favoriTop3    / nbCourses * 100 : 0;
  double get tauxTop5    => nbCourses > 0 ? favoriTop5    / nbCourses * 100 : 0;

  Map<String, dynamic> toJson() => {
    'disc': discipline,
    'nb': nbCourses,
    'fg': favoriGagnant,
    'ft3': favoriTop3,
    'ft5': favoriTop5,
    'sm': scoreMoyen,
  };

  factory StatsDisciplineJour.fromJson(Map<String, dynamic> j) => StatsDisciplineJour(
    discipline:    j['disc'] as String? ?? '',
    nbCourses:     j['nb']   as int? ?? 0,
    favoriGagnant: j['fg']   as int? ?? 0,
    favoriTop3:    j['ft3']  as int? ?? 0,
    favoriTop5:    j['ft5']  as int? ?? 0,
    scoreMoyen:    (j['sm']  as num?)?.toDouble() ?? 0,
  );
}

class RapportJournalier {
  final DateTime date;
  final int nbCoursesAnalysees;
  final int nbAvecResultat;
  final int nbPronosticsAjoutes;
  // ── Stats globales ──────────────────────────────────────────────────────────
  final int favoriGagnant;   // favori IA classé 1er
  final int favoriTop3;      // favori IA dans les 3 premiers
  final int favoriTop5;      // favori IA dans les 5 premiers
  final int top3Correct2sur3; // au moins 2 des 3 sélectionnés IA dans top3 réel
  final int top5Correct4sur5; // ★ v10.14 : au moins 4 des 5 sélectionnés IA dans top5 réel
  final double scoreMoyenJour;
  // ── Stats par discipline ────────────────────────────────────────────────────
  final List<StatsDisciplineJour> parDiscipline;
  // ── Infos apprentissage ─────────────────────────────────────────────────────
  final int nbMisesAJourPoids;
  final Map<String, double> poidsApres;
  // ── Éventuelles erreurs ──────────────────────────────────────────────────────
  final int nbCoursesEchouees;
  final String? noteJournee; // "Excellente", "Bonne", "Moyenne", "Faible"
  // ★ v9.6 : Détail par course + stats par type + heure analyse
  final DateTime? heureAnalyse;
  final List<CourseDetailRapport> coursesDetail;
  final List<StatsTypePariJour> parTypePari;

  const RapportJournalier({
    required this.date,
    required this.nbCoursesAnalysees,
    required this.nbAvecResultat,
    required this.nbPronosticsAjoutes,
    required this.favoriGagnant,
    required this.favoriTop3,
    required this.favoriTop5,
    required this.top3Correct2sur3,
    required this.top5Correct4sur5,
    required this.scoreMoyenJour,
    required this.parDiscipline,
    required this.nbMisesAJourPoids,
    required this.poidsApres,
    required this.nbCoursesEchouees,
    this.noteJournee,
    this.heureAnalyse,
    this.coursesDetail = const [],
    this.parTypePari   = const [],
  });

  // ── Taux calculés ────────────────────────────────────────────────────────────
  double get tauxGagnant     => nbAvecResultat > 0 ? favoriGagnant   / nbAvecResultat * 100 : 0;
  double get tauxTop3        => nbAvecResultat > 0 ? favoriTop3      / nbAvecResultat * 100 : 0;
  double get tauxTop5        => nbAvecResultat > 0 ? favoriTop5      / nbAvecResultat * 100 : 0;
  double get tauxTop3Correct => nbAvecResultat > 0 ? top3Correct2sur3 / nbAvecResultat * 100 : 0;
  double get tauxTop5Correct => nbAvecResultat > 0 ? top5Correct4sur5 / nbAvecResultat * 100 : 0;

  // ── Note de qualité automatique ──────────────────────────────────────────────
  static String calculerNote(double tauxGagnant, double scoreMoyen) {
    final score = tauxGagnant * 0.6 + scoreMoyen * 0.4;
    if (score >= 65) return 'Excellente ⭐';
    if (score >= 48) return 'Bonne 👍';
    if (score >= 32) return 'Moyenne ➖';
    return 'Faible ⚠️';
  }

  // ── Sérialisation ────────────────────────────────────────────────────────────
  Map<String, dynamic> toJson() => {
    'date': date.toIso8601String(),
    'nb': nbCoursesAnalysees,
    'nbR': nbAvecResultat,
    'nbP': nbPronosticsAjoutes,
    'fg': favoriGagnant,
    'ft3': favoriTop3,
    'ft5': favoriTop5,
    't3c': top3Correct2sur3,
    't5c': top5Correct4sur5,
    'sm': scoreMoyenJour,
    'disc': parDiscipline.map((d) => d.toJson()).toList(),
    'mpu': nbMisesAJourPoids,
    'poids': poidsApres,
    'nbE': nbCoursesEchouees,
    'note': noteJournee,
    'hre':  heureAnalyse?.toIso8601String(),
    'cdet': coursesDetail.map((c) => c.toJson()).toList(),
    'ptj':  parTypePari.map((s) => s.toJson()).toList(),
  };

  factory RapportJournalier.fromJson(Map<String, dynamic> j) => RapportJournalier(
    date:                 DateTime.parse(j['date'] as String),
    nbCoursesAnalysees:   j['nb']  as int? ?? 0,
    nbAvecResultat:       j['nbR'] as int? ?? 0,
    nbPronosticsAjoutes:  j['nbP'] as int? ?? 0,
    favoriGagnant:        j['fg']  as int? ?? 0,
    favoriTop3:           j['ft3'] as int? ?? 0,
    favoriTop5:           j['ft5'] as int? ?? 0,
    top3Correct2sur3:     j['t3c'] as int? ?? 0,
    top5Correct4sur5:     j['t5c'] as int? ?? 0,
    scoreMoyenJour:       (j['sm'] as num?)?.toDouble() ?? 0,
    parDiscipline:        ((j['disc'] as List<dynamic>?) ?? [])
        .map((e) => StatsDisciplineJour.fromJson(e as Map<String, dynamic>))
        .toList(),
    nbMisesAJourPoids:    j['mpu'] as int? ?? 0,
    poidsApres:           Map<String, double>.from(
        ((j['poids'] as Map<String, dynamic>?) ?? {})
            .map((k, v) => MapEntry(k, (v as num).toDouble()))),
    nbCoursesEchouees:    j['nbE'] as int? ?? 0,
    noteJournee:          j['note'] as String?,
    heureAnalyse:         j['hre'] != null
        ? DateTime.tryParse(j['hre'] as String) : null,
    coursesDetail:        ((j['cdet'] as List<dynamic>?) ?? [])
        .map((e) => CourseDetailRapport.fromJson(e as Map<String, dynamic>))
        .toList(),
    parTypePari:          ((j['ptj'] as List<dynamic>?) ?? [])
        .map((e) => StatsTypePariJour.fromJson(e as Map<String, dynamic>))
        .toList(),
  );

}

// ── Extension IaMemoryService : méthodes rapport hebdo ★ v9.87 ───────────────
extension IaMemoryServiceRapportHebdo on IaMemoryService {
  /// Calcule un bilan sur la semaine en cours depuis les rapports journaliers.
  /// Retourne null si aucun rapport disponible cette semaine.
  /// ★ Fix v9.94 : seuil abaissé à 1 rapport (était < 2 → bilan invisible
  ///   en début de semaine ou quand un seul jour a été analysé).
  Map<String, dynamic>? calculerRapportHebdo() {
    final maintenant = DateTime.now();
    final lundi = maintenant.subtract(Duration(days: maintenant.weekday - 1));
    final debutSemaine = DateTime(lundi.year, lundi.month, lundi.day);

    // ★ Fix v9.94 : exclure les rapports déjà archivés dans un BilanSemaine
    // pour éviter le doublon avec les semaines passées.
    final archivesLundis = bilansSemaine.map((bs) => bs.lundi).toSet();
    final rapportsSemaine = rapports.where((r) {
      if (r.date.isBefore(debutSemaine)) return false;
      final rLundi = DateTime(r.date.year, r.date.month, r.date.day)
          .subtract(Duration(days: r.date.weekday - 1));
      return !archivesLundis.contains(rLundi);
    }).toList();

    if (rapportsSemaine.isEmpty) return null;

    int totalCourses   = 0;
    int totalResultats = 0;
    int totalGagnant   = 0;
    int totalTop3      = 0;
    double totalScore  = 0;
    final Map<String, int>    discCount   = {};
    final Map<String, int>    discGagnant = {};
    String meilleureNote = '';
    double meilleureNotePoids = -1;

    for (final r in rapportsSemaine) {
      totalCourses   += r.nbCoursesAnalysees;
      totalResultats += r.nbAvecResultat;
      totalGagnant   += r.favoriGagnant;
      totalTop3      += r.favoriTop3;
      totalScore     += r.scoreMoyenJour;
      for (final d in r.parDiscipline) {
        discCount[d.discipline]   = (discCount[d.discipline]   ?? 0) + d.nbCourses;
        discGagnant[d.discipline] = (discGagnant[d.discipline] ?? 0) + d.favoriGagnant;
      }
      final poids = r.noteJournee?.contains('Excellente') == true ? 3
                  : r.noteJournee?.contains('Bonne')      == true ? 2
                  : r.noteJournee?.contains('Moyenne')    == true ? 1
                  : 0;
      if (poids > meilleureNotePoids) {
        meilleureNotePoids = poids.toDouble();
        meilleureNote = r.noteJournee ?? '';
      }
    }

    final tauxGagnant = totalResultats > 0
        ? (totalGagnant / totalResultats * 100) : 0.0;
    final tauxTop3    = totalResultats > 0
        ? (totalTop3    / totalResultats * 100) : 0.0;
    final scoreMoyen  = rapportsSemaine.isNotEmpty
        ? (totalScore / rapportsSemaine.length) : 0.0;

    String meilleureDisc = '';
    double meilleurTaux  = -1;
    discCount.forEach((disc, nb) {
      if (nb >= 3) {
        final t = (discGagnant[disc] ?? 0) / nb * 100;
        if (t > meilleurTaux) { meilleurTaux = t; meilleureDisc = disc; }
      }
    });

    Map<String, double> evolutionPoids = {};
    if (rapportsSemaine.length >= 2) {
      final premier = rapportsSemaine.first;
      final dernier = rapportsSemaine.last;
      for (final k in dernier.poidsApres.keys) {
        final avant  = premier.poidsApres[k] ?? 0.0;
        final apres  = dernier.poidsApres[k] ?? 0.0;
        evolutionPoids[k] = apres - avant;
      }
    }

    return {
      'semaine':         '${debutSemaine.day.toString().padLeft(2,'0')}/${debutSemaine.month.toString().padLeft(2,'0')}',
      'nbJours':         rapportsSemaine.length,
      'totalCourses':    totalCourses,
      'totalResultats':  totalResultats,
      'totalGagnant':    totalGagnant,
      'totalTop3':       totalTop3,
      'tauxGagnant':     tauxGagnant,
      'tauxTop3':        tauxTop3,
      'scoreMoyen':      scoreMoyen,
      'meilleureDisc':   meilleureDisc,
      'meilleurTaux':    meilleurTaux,
      'meilleureNote':   meilleureNote,
      'evolutionPoids':  evolutionPoids,
      'dateGenere':      maintenant.toIso8601String(),
    };
  }
}

// ═══════════════════════════════════════════════════════════════════════════
//  ★ v10.25 — Structures de données pour le Calendrier des performances
// ═══════════════════════════════════════════════════════════════════════════

/// Palier de couleur du calendrier — basé sur typePariConseille (pas "favori 1er")
enum PalierCalendrier {
  or,       // ≥ 1 Tiercé/Quarté+/Quinté+ réussi → dorée  🥇
  vert,     // taux ≥ 30%          → vert foncé
  jaune,    // taux 25-29%         → jaune/ambre
  orange,   // taux 20-24%         → orange
  rouge,    // taux < 20% ou 0 bon → rouge
  gris,     // aucune course       → gris neutre
}

/// Données agrégées pour une journée du calendrier
class DonneeJourCalendrier {
  final int                  jour;
  final int                  nbCourses;
  final int                  nbBons;
  final int                  nbOrdre;
  final int                  nbDesordre;
  final PalierCalendrier     palier;
  final List<IaPronostic>    pronostics; // pronostics gagnants du jour
  // ★ v10.36 : true si ≥ 1 pronostic "Best Bet" ce jour
  // (score ≥ 70, confiance ≥ 75%, ou type noble Tiercé/Quarté+/Quinté+ réussi)
  final bool                 hasBestBet;

  const DonneeJourCalendrier({
    required this.jour,
    required this.nbCourses,
    required this.nbBons,
    required this.nbOrdre,
    required this.nbDesordre,
    required this.palier,
    required this.pronostics,
    this.hasBestBet = false,
  });

  double get taux => nbCourses > 0 ? nbBons / nbCourses : 0.0;
}

/// Agrégateur interne (usage privé dans donneesCalendrierJour)
class _AgregJourCal {
  int                nbCourses  = 0;
  int                nbBons     = 0;
  int                nbOrdre    = 0;
  int                nbDesordre = 0;
  List<IaPronostic>  pronostics = [];
}

// ═══════════════════════════════════════════════════════════════════════════
//  ★ MANDAT 23/12 — ENTRÉE DE STATISTIQUE PAR TYPE, AVEC IDENTITÉ DE TICKET
//
//  Une entrée = UN pari retenu (isCorrect non nul) pour un type de pari donné.
//  `cleIdentite` est la clé STABLE qui désigne le ticket dans le stockage
//  (identifiant de prédiction, ou clé de suivi). Elle sert UNIQUEMENT à
//  empêcher qu'un même pari, transmis par deux producteurs (profil et suivi
//  lié), soit compté deux fois.
//
//  `null` = aucune identité connue ⇒ l'entrée est toujours comptée. On ne
//  peut pas prouver qu'elle est un doublon, et l'écarter fausserait le
//  dénombrement des appels historiques (contrat R7 / T6a / T6b / T6c).
// ═══════════════════════════════════════════════════════════════════════════
class _EntreeStatType {
  final String typePari;
  final bool isCorrect;
  final double gainNet;
  final String? cleIdentite;

  const _EntreeStatType({
    required this.typePari,
    required this.isCorrect,
    required this.gainNet,
    this.cleIdentite,
  });
}

/// ★ MANDAT 23/12 (suite) — §4.1 : une tâche de la file de sérialisation de la
/// paire ventilation/agrégat.
///
/// Porte l'action et le `Completer` rendu à son appelant. Le `Completer` est
/// complété par le pompage : en valeur si l'action aboutit, EN ERREUR si elle
/// lève — c'est le contrat de propagation d'origine (celui de
/// `chain.then((_) => action())`), qui n'est donc pas affaibli.
class _TachePaireStats {
  final Future<void> Function() action;
  final Completer<void> fini;

  _TachePaireStats(this.action, this.fini);
}
