// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 2 / É5 — L2-5.13 (état B)
//  PERSISTANCE DU PRONOSTIC IA + PMU ACTUALISÉ — `c56_actualisation`
//
//  ── LE DÉFAUT MESURÉ QUE CE FICHIER CORRIGE ──────────────────────────────
//
//  `[MESURÉ]` avant ce tour :
//
//      grep -rn "c56_actualisation" lib/services/
//        →  UNE seule occurrence, dans `cycle_t0.dart`, et c'est un
//           COMMENTAIRE qui dit « c56_actualisation n'est pas écrite ici ».
//
//  Autrement dit : l'état B — le pronostic IA + PMU, celui qui évolue jusqu'à
//  T−10 — n'était écrit PAR AUCUN code de production. Seul l'état A
//  (`c56_pronostic_initial`, immuable dès T₀) existait en base.
//
//  Conséquence, et c'est exactement ce que le §2 du cahier des charges
//  désigne : conserver A ne démontre RIEN du verrouillage de B. Un verrou
//  posé sur une ligne qui n'existe pas ne protège rien ; il donne seulement
//  l'illusion d'un dispositif complet.
//
//  ── DISTINCTION A / B, PORTÉE PAR LES TABLES ─────────────────────────────
//
//      A  `c56_pronostic_initial` + `c56_score_brut` + `c56_score_normalise`
//         + `c56_parametre_fige` : produit à T₀, JAMAIS réécrit. Le refus de
//         réécriture est porté par les contraintes (`UNIQUE (cle_identite)`,
//         `UNIQUE (empreinte)`), pas par la discipline de l'appelant.
//
//      B  `c56_actualisation` : produit entre T₀ et T−10, avec les MÊMES
//         paramètres figés que A et les données factuelles admissibles à
//         l'instant de référence. C'est CET état que le verrou T−10 protège.
//
//  ── CE QUE CE SERVICE FAIT, ET RIEN DE PLUS ──────────────────────────────
//
//    • il RELIT A (jamais ne le recalcule, jamais ne le réécrit) ;
//    • il recalcule B par le CŒUR UNIQUE du moteur :
//      `IaPronosticEngine.controlerCourseT0(mode: actualisation)`. Aucune
//      formule n'est reproduite, aucun barème n'est recopié ;
//    • il écrit B, lié par clé étrangère à `id_pronostic_initial` ;
//    • il RELIT B après écriture et le CONFRONTE à ce qu'il a produit.
//
//  ── LES CINQ HORODATAGES, ET LEUR RÔLE RESPECTIF ─────────────────────────
//
//  ⚠️ CES CINQ VALEURS SONT DISTINCTES. Les confondre produit soit un refus
//     injustifié, soit une antidatation. C'est la correction demandée au §1.
//
//    1. HEURE RÉELLE D'ACQUISITION de l'information (par partant) : c'est le
//       `dernierSnap` du mouvement de cote. C'est ELLE SEULE que l'ARB-51
//       confronte à la limite `heureDepart − 10 min`, avec ÉGALITÉ ADMISE.
//       Elle n'est jamais recalculée ici.
//
//    2. INSTANT DE RÉFÉRENCE DU CALCUL ([instantReference]) : le temps du
//       marché auquel on prétend produire l'état B. Il doit être
//       `≤ heureDepart − 10 min`, ÉGALITÉ ADMISE — c'est exactement le contrat
//       `acquisLe ≤ heureDepart − 10 minutes` (CHECKLIST l.113, §14.5 l.841-843).
//
//    3. HEURE RÉELLE D'EXÉCUTION : l'horloge au moment où ce code tourne.
//       Elle n'entre dans AUCUNE borne : un calcul lancé à 15 h 28 pour une
//       référence de 15 h 20 reste soumis à la référence 15 h 20, et les
//       preuves qu'il utilise sont bornées par l'ARB-51. C'est ce qui rend
//       impossible l'entrée d'une donnée postérieure à la limite.
//
//    4. HEURE RÉELLE DE PERSISTANCE (`cree_le`) : l'horloge au moment de
//       l'écriture. Distincte de 2 et de 3 : elle permet de mesurer l'écart
//       entre décision et persistance, et n'est jamais présentée comme
//       l'instant de référence.
//
//    5. INSTANT DE VERROUILLAGE (`c56_verrou.instant_verrouillage`) : l'heure
//       RÉELLE à laquelle le verrou a été posé. Jamais antidatée à T−10.
//
//  ── LES TROIS REFUS, ET POURQUOI ILS SONT NÉCESSAIRES ────────────────────
//
//    1. ANTIDATATION — un instant de référence antérieur à `instant_t0` de
//       A n'a aucun sens : ce serait calculer une actualisation AVANT le
//       pronostic initial qu'elle actualise.
//
//    2. APRÈS LA LIMITE — un instant de référence STRICTEMENT postérieur à
//       `heureDepart − 10 min` est refusé. À l'ÉGALITÉ, il est ADMIS :
//
//           acquisLe ≤ heureDepart − 10 minutes   (égalité admissible)
//
//       ★ DÉFAUT CORRIGÉ (mesuré sur ma version précédente) : je refusais
//         aussi l'égalité, en confondant la BORNE D'ADMISSIBILITÉ (égalité
//         admise) avec l'ÉTAT DE VERROU (`etatVerrouA`, qui bascule à
//         l'égalité). Ce sont deux choses différentes : à T−10 exactement, la
//         DERNIÈRE actualisation admissible doit pouvoir être enregistrée
//         PUIS le verrou posé — et non l'un privant l'autre.
//
//       ⇒ L'ordre correct à T−10 est : actualisation admissible enregistrée,
//         puis verrou posé sur un état B qui EXISTE. L'inverse (verrou
//         d'abord) refuserait la dernière information admissible.
//
//    3. VERROU DÉJÀ POSÉ — dès qu'une ligne de `c56_verrou` existe, l'écriture
//       est REFUSÉE, quel que soit l'instant de référence. Un pronostic
//       verrouillé ne se rouvre JAMAIS automatiquement.
//
//    Divergence — si une actualisation de MÊME instant de référence existe
//    déjà avec un contenu différent, rien n'est écrasé : le premier
//    l'emporte, et l'écart est signalé.
//
//  ── PROTECTION TRANSACTIONNELLE (§1 et §4) ───────────────────────────────
//
//  La vérification du verrou, celle de l'existence d'une actualisation
//  identique, l'INSERT et la RELECTURE de corroboration se font dans UNE SEULE
//  transaction. Sans cela, un verrou posé entre la vérification et l'INSERT
//  laisserait un état B écrit APRÈS le verrou — c'est-à-dire un état
//  verrouillé qui ne serait pas le dernier admissible.
//
//  ⚠️ PROTECTIONS ABSOLUES : fichier ADDITIF. Aucune formule, aucun poids
//     (Σ = 1,26), aucun seuil, aucun des 19 critères, ni la fenêtre de R
//     (30 min), ni β = 1, ni λ = 0, ni `kPurgeE1CActivee`, ni
//     `_maxPronostics`, ni `_maxPronosticsAge` n'est touché.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:crypto/crypto.dart' show sha256;

import '../data/connaissances/_adapters/depot_sqlite.dart';
import '../data/connaissances/_adapters/schema_v6_c56.dart'
    show kCleVersionDansContenu;
import '../models/zt_models.dart';
import 'ia_pronostic_engine.dart';
import 'instantane_t0.dart';
import 'lecture_externe_t0.dart' show kFenetreVerrouillageT10;
import 'persistance_t0.dart' show PersistanceT0;
import 'source_projections.dart';
import 'raccordement_t10.dart' show kAnneeSentinelleDepart;

/// Version de format du contenu d'ACTUALISATION.
///
/// ⚠️ DISTINCTE de `kVersionContenuV1` (`'t0-v1'`), et ce n'est pas un
///    détail : une ligne de `c56_actualisation` ne porte PAS un instantané
///    T₀. Prétendre le contraire ferait croire à un lecteur qu'il peut la
///    décoder avec le décodeur d'instantané. Le format est donc nommé.
const String kVersionContenuActualisation = 'act-v1';

// ═══════════════════════════════════════════════════════════════════════════
//  ★ NA-08 (12/12/2026) — TRACE DURABLE DES CONTRÔLES RÉELLEMENT EFFECTUÉS
// ═══════════════════════════════════════════════════════════════════════════
//
//  DÉFAUT : un contrôle qui ne constate aucune évolution n'écrit, à raison,
//  aucune ligne `c56_actualisation`. Mais il ne laissait AUCUNE trace : une
//  course « contrôlée, inchangée » était indiscernable d'une course « jamais
//  contrôlée », « contrôlée trop tard » ou « contrôle en échec ». Les
//  statistiques excluaient donc toutes ces courses, et la moyenne de M1 ne
//  portait que sur les courses qui avaient changé (biais de sélection).
//
//  CE QUI EST AJOUTÉ : UNE ligne par pronostic dans `journal_operations`
//  (table existante, jamais purgée, comprise dans la restauration SQLite),
//  mise à jour à chaque contrôle. Elle compte les issues et garde la preuve
//  du DERNIER contrôle sans évolution (instant, référence comparée, classement
//  produit). Ce n'est PAS une actualisation : aucun état B n'est fabriqué,
//  `c56_actualisation` n'est pas touchée.
//
//  ⚠️ `meta` n'a pas été retenue : la restauration la laisse intacte, la trace
//     n'aurait pas suivi la sauvegarde. Une table dédiée aurait imposé un
//     schéma v7.
//  ⚠️ UNE LIGNE PAR PRONOSTIC, réécrite : aucun historique ligne à ligne,
//     donc aucune croissance avec le nombre de contrôles.
//  ⚠️ Une trace illisible n'est JAMAIS réécrite ni interprétée.
//  ⚠️ L'échec d'écriture d'une trace n'empêche jamais le contrôle : la trace
//     manque, et une trace manquante vaut « non prouvé », jamais « inchangé ».

/// Valeur de `journal_operations.operation` pour ces traces.
const String kOperationTraceControleT0 = 'c56_controle_t0';

/// Version du contenu (`detail`) d'une trace.
const String kVersionTraceControleT0 = 'ctl-v1';

/// Statuts d'un contrôle. Chaînes stables : elles sont conservées.
const String kStatutControleEnCours = 'en_cours';
const String kStatutControleAvecEvolution = 'avec_evolution';
const String kStatutControleSansEvolution = 'sans_evolution';
const String kStatutControleDejaPresent = 'deja_present';
const String kStatutControleDivergence = 'divergence_conservee';
const String kStatutControleApresVerrou = 'apres_verrou';
const String kStatutControleAntidate = 'antidate';
const String kStatutControleDonneesInsuffisantes = 'donnees_insuffisantes';
const String kStatutControleEchecCalcul = 'echec_calcul';
const String kStatutControleEchecPersistance = 'echec_persistance';
const String kStatutControleReferenceIntrouvable = 'reference_introuvable';

/// Clé, DANS LE CONTENU JSON d'une trace, de l'instant d'un contrôle commencé
/// et non conclu. Ce n'est pas une clé de préférences : c'est un champ d'un
/// objet conservé dans `journal_operations.detail`.
const String kChampTraceEnCours = 'en_cours';

/// Référence comparée quand aucun état B n'existait : l'état initial A.
const String kReferenceControleEtatA = 'A';

/// Identifiant de la ligne de trace d'un pronostic.
String idTraceControle(String idPronosticInitial) =>
    'c56ctl_$idPronosticInitial';

/// Cause d'un `echecEcriture`, pour que la trace distingue un échec de
/// calcul, de données, de référence ou de persistance.
enum CauseEchecActualisation { reference, calcul, donnees, persistance }

/// Contenu d'une trace de contrôles, tel que conservé.
class TraceControleT0 {
  TraceControleT0._(this._j);
  final Map<String, Object?> _j;

  static TraceControleT0 vide(String idPi, String cleIdentite) =>
      TraceControleT0._(<String, Object?>{
        'version': kVersionTraceControleT0,
        'id_pronostic_initial': idPi,
        'cle_identite': cleIdentite,
        'nb_controles': 0,
        'par_statut': <String, Object?>{},
      });

  /// `null` si le contenu n'est pas une trace lisible de version connue.
  static TraceControleT0? lire(Object? brut) {
    if (brut is! String) return null;
    try {
      final Object? d = jsonDecode(brut);
      if (d is! Map) return null;
      if (d['version'] != kVersionTraceControleT0) return null;
      if (d['nb_controles'] is! int || d['par_statut'] is! Map) return null;
      return TraceControleT0._(d.cast<String, Object?>());
    } catch (_) {
      return null;
    }
  }

  int get nbControles => _j['nb_controles'] as int;
  String? get dernierStatut => _j['dernier_statut'] as String?;
  String? get dernierInstant => _j['dernier_instant'] as String?;
  String? get premierInstant => _j['premier_instant'] as String?;

  /// Instant d'un contrôle COMMENCÉ dont l'issue n'a pas été conservée :
  /// contrôle en cours, ou interrompu. `null` sinon.
  String? get enCoursDepuis => _j[kChampTraceEnCours] as String?;
  bool get interrompuOuEnCours => enCoursDepuis != null;

  int nb(String statut) {
    final Object? v = (_j['par_statut'] as Map)[statut];
    return v is int ? v : 0;
  }

  /// Preuve du DERNIER contrôle sans évolution, ou `null`.
  Map<String, Object?>? get dernierSansEvolution {
    final Object? v = _j['dernier_sans_evolution'];
    return v is Map ? v.cast<String, Object?>() : null;
  }

  Map<String, Object?> toJson() => _j;

  TraceControleT0 avecDebut(String? instantIso) =>
      TraceControleT0._(
          <String, Object?>{..._j, kChampTraceEnCours: instantIso});

  TraceControleT0 avecIssue(
    String statut,
    String? instantIso, {
    Map<String, Object?>? sansEvolution,
  }) {
    final Map<String, Object?> par = <String, Object?>{
      ...(_j['par_statut'] as Map).cast<String, Object?>(),
    };
    par[statut] = nb(statut) + 1;
    final Map<String, Object?> j = <String, Object?>{..._j}
      ..remove(kChampTraceEnCours);
    j['nb_controles'] = nbControles + 1;
    j['par_statut'] = par;
    j['premier_instant'] = premierInstant ?? instantIso;
    j['dernier_instant'] = instantIso;
    j['dernier_statut'] = statut;
    if (sansEvolution != null) j['dernier_sans_evolution'] = sansEvolution;
    return TraceControleT0._(j);
  }
}

/// Libellés des statuts de contrôle qui n'établissent aucun état.
const Map<String, String> kLibellesStatutControle = <String, String>{
  kStatutControleApresVerrou: 'contrôle postérieur au verrouillage',
  kStatutControleAntidate: 'contrôle antidaté refusé',
  kStatutControleDonneesInsuffisantes: 'données insuffisantes au contrôle',
  kStatutControleEchecCalcul: 'échec de calcul au contrôle',
  kStatutControleEchecPersistance: 'échec de persistance au contrôle',
  kStatutControleReferenceIntrouvable: 'référence initiale introuvable',
};

/// ★ NA-08 — ce que la trace des contrôles ÉTABLIT pour une course sans
/// actualisation conservée. Source UNIQUE, lue par tous les consommateurs
/// (statistiques, projection, conservation) : ils ne peuvent pas diverger.
class LecturePreuveSansEvolution {
  const LecturePreuveSansEvolution({
    this.instant,
    this.classement,
    this.motif,
    this.dernierStatut,
    this.interrompuDepuis,
  });

  /// Instant du contrôle sans évolution PROUVÉ, ou `null` s'il n'y en a pas.
  final String? instant;

  /// Classement produit par ce contrôle — identique à celui de l'état initial.
  final List<String>? classement;

  /// Pourquoi aucune preuve n'est établie. `null` si elle l'est, ou si aucun
  /// contrôle n'est tracé du tout.
  final String? motif;

  /// Statut du DERNIER contrôle conclu. Il peut être postérieur à la preuve
  /// (contrôle refusé après le verrou, contrôle en échec) : la preuve reste
  /// alors le dernier état authentiquement établi, et ce statut le dit.
  final String? dernierStatut;

  /// Instant d'un contrôle commencé dont l'issue n'a pas été conservée.
  final String? interrompuDepuis;

  bool get etablie => instant != null;
}

/// Porte l'information « la trace de cet appel a déjà été écrite, dans la
/// transaction » de l'intérieur de [PersistanceActualisationT0._enregistrer]
/// vers son appelant.
class _TemoinTrace {
  bool faite = false;
}

/// Issue d'une tentative de persistance de l'état B.
enum IssueActualisation {
  /// La ligne a été ÉCRITE par cet appel, puis RELUE et confrontée.
  ecrite,

  /// Une actualisation de même instant de référence existait déjà, de
  /// contenu IDENTIQUE. Rien n'a été écrit — ce n'est pas un échec.
  dejaPresente,

  /// Même instant de référence, contenu DIFFÉRENT : le premier est conservé,
  /// la seconde est refusée. Immuabilité de l'écrit déjà posé.
  divergenceConservee,

  /// ★ L'état produit est IDENTIQUE, hors preuves temporelles, au DERNIER
  /// état durable déjà enregistré pour cette course — à un instant de
  /// référence DIFFÉRENT.
  ///
  /// Rien n'est écrit, et c'est volontaire : écrire une seconde ligne
  /// strictement équivalente serait une **fabrication d'actualisation**. Le
  /// dernier état authentiquement disponible est conservé tel quel, et c'est
  /// LUI que la clôture figera.
  ///
  /// ⚠️ Distinct de [dejaPresente] : là, c'est le MÊME instant qui est
  ///    rejoué ; ici, c'est un instant différent qui ne constate aucune
  ///    évolution. Confondre les deux ferait croire à un rejeu idempotent
  ///    là où il y a une tentative d'actualisation sans effet.
  sansEvolution,

  /// Aucune référence T₀ : il n'y a rien à actualiser, et aucune référence
  /// n'est inventée.
  sansReferenceT0,

  /// Heure de départ inexploitable (sentinelle) : aucune borne T−10 ne peut
  /// être calculée, donc aucune actualisation ne peut être déclarée
  /// admissible.
  departIndetermine,

  /// T−10 atteint ou franchi, ou verrou déjà posé : REFUS. C'est le refus
  /// qui protège le pronostic verrouillé.
  apresVerrou,

  /// Instant de référence antérieur à `instant_t0` : REFUS.
  antidatee,

  /// L'écriture était due mais n'a pas abouti. Rien n'est annoncé comme écrit.
  echecEcriture,
}

/// Compte rendu d'une tentative d'actualisation, pour UNE course.
class ResultatActualisation {
  const ResultatActualisation({
    required this.issue,
    required this.cleIdentite,
    this.idActualisation,
    this.idPronosticInitial,
    this.instantReference,
    this.instantT0,
    this.cibleT10,
    this.controle,
    this.contenuRelu,
    this.champEvolue = false,
    this.diagnostic,
    this.causeEchec,
  });

  final IssueActualisation issue;

  /// Identité canonique de la course (« date + réunion + course »).
  final String cleIdentite;

  /// Clé primaire de la ligne de `c56_actualisation` effectivement écrite ou
  /// relue. `null` si aucune ligne n'existe à l'issue de l'appel.
  final String? idActualisation;

  /// Clé étrangère : c'est ELLE qui rattache B à son A. Sans elle, l'état
  /// actualisé serait un orphelin, et le verrou ne le protégerait pas.
  final String? idPronosticInitial;

  /// Instant de RÉFÉRENCE du calcul (ARB-52, instant n° 2).
  final DateTime? instantReference;

  /// Instant de production de A (ARB-52, instant n° 1), lu sur l'instantané.
  final DateTime? instantT0;

  /// `heureDepart − 10 min` : la borne du verrou.
  final DateTime? cibleT10;

  /// Contrôle RÉELLEMENT produit par le moteur, en mode actualisation.
  final ResultatControleT0? controle;

  /// Contenu tel que RELU depuis la base après écriture. Sa présence est la
  /// seule preuve que la ligne existe réellement.
  final Map<String, Object?>? contenuRelu;

  /// Vrai si l'état B diffère de l'état A — scores normalisés ou classement.
  final bool champEvolue;

  /// Diagnostic lisible. Jamais vide sur un refus.
  final String? diagnostic;

  /// ★ NA-08 — cause d'un [IssueActualisation.echecEcriture], `null` sinon.
  final CauseEchecActualisation? causeEchec;

  bool get aEcrit => issue == IssueActualisation.ecrite;

  /// Vrai si l'état B existe en base à l'issue de cet appel, qu'il vienne de
  /// cet appel ou d'un précédent.
  /// ★ `sansEvolution` en fait partie : le dernier état durable EXISTE, il
  ///   n'a simplement pas été réécrit. Le verrou protégera donc bien un état
  ///   B réel — l'exclure laisserait croire que le verrou ne protège rien.
  bool get etatBPresent =>
      issue == IssueActualisation.ecrite ||
      issue == IssueActualisation.dejaPresente ||
      issue == IssueActualisation.sansEvolution;

  /// Vrai si la base contient un état B pour cette course à l'issue de cet
  /// appel, que cet appel l'ait écrit, rejoué ou constaté inchangé.
  bool get aucunNouvelEtat => issue == IssueActualisation.sansEvolution;

  bool get refuse => issue == IssueActualisation.apresVerrou ||
      issue == IssueActualisation.antidatee;

  bool get defautTechnique => issue == IssueActualisation.echecEcriture;

  /// Classement de l'état B tel qu'il a été calculé, du rang 1 au dernier.
  List<String> get classement =>
      controle?.classement ?? const <String>[];

  double? normaliseDe(String numero) => controle?.normaliseDe(numero);
  int? rangDe(String numero) => controle?.rangDe(numero);

  @override
  String toString() => 'ResultatActualisation(${issue.name}, '
      'cle=$cleIdentite, id=${idActualisation ?? "—"}, '
      'evolue=$champEvolue, n=${controle?.nombrePartants ?? 0})';
}

/// Persiste l'état B — le pronostic IA + PMU actualisé, jusqu'à T−10.
class PersistanceActualisationT0 {
  PersistanceActualisationT0(this.depot) : _persistance = PersistanceT0(depot);

  final DepotSqlite depot;
  final PersistanceT0 _persistance;

  /// Relit A et produit/écrit B pour l'instant de référence fourni.
  ///
  /// [instantReference] est l'instant de RÉFÉRENCE du calcul (le temps du
  /// marché), distinct de l'instant de persistance `cree_le` (ARB-52). Il est
  /// FOURNI par l'appelant pour que la contre-épreuve puisse se placer avant
  /// T−10 sans attendre ; l'appelant de production, lui, ne fournit que
  /// l'horloge.
  ///
  /// ⚠️ Fournir un instant de référence ne permet PAS d'antidater un contenu :
  ///    l'admissibilité du critère R est jugée sur `dernierSnap` des preuves
  ///    contre la borne T−10 ABSOLUE, jamais contre `instantReference`
  ///    (`selectionnerMouvementAdmissibleR`). Un mouvement postérieur à T−10
  ///    reste exclu quel que soit l'instant fourni.
  Future<ResultatActualisation> enregistrer({
    required String cleIdentite,
    required ZtCourse course,
    required DateTime instantReference,
  }) async {
    // ★ NA-08 — le contrôle est TRACÉ : début, puis issue.
    final _TemoinTrace temoin = _TemoinTrace();
    final String? idPi =
        cleIdentite.isEmpty ? null : await _lireIdPronosticInitial(cleIdentite);
    if (idPi != null) {
      await marquerDebutControle(
        idPronosticInitial: idPi,
        cleIdentite: cleIdentite,
        instantReference: instantReference,
      );
    }
    final ResultatActualisation r = await _enregistrer(
      cleIdentite: cleIdentite,
      course: course,
      instantReference: instantReference,
      temoin: temoin,
    );
    if (!temoin.faite) await _tracerResultat(r);
    return r;
  }

  /// Marque le DÉBUT d'un contrôle. Si le processus s'arrête avant que
  /// l'issue soit conservée, la trace garde cet instant : le contrôle est
  /// alors connu comme commencé et non conclu, et non comme jamais tenté.
  Future<bool> marquerDebutControle({
    required String idPronosticInitial,
    required String cleIdentite,
    required DateTime instantReference,
  }) =>
      _tracer(
        idPi: idPronosticInitial,
        cleIdentite: cleIdentite,
        statut: kStatutControleEnCours,
        instantReference: instantReference,
        debut: true,
      );

  /// Relit la trace des contrôles d'une course. `null` si aucune trace
  /// n'existe ou si elle est illisible.
  Future<TraceControleT0?> relireTrace(String cleIdentite) async {
    final String? idPi = await _lireIdPronosticInitial(cleIdentite);
    if (idPi == null) return null;
    final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
      'SELECT detail FROM journal_operations WHERE id = ?',
      <Object?>[idTraceControle(idPi)],
    );
    if (l.isEmpty) return null;
    return TraceControleT0.lire(l.first['detail']);
  }

  /// ★ NA-08 — la preuve d'un contrôle SANS ÉVOLUTION établit-elle l'état
  /// IA + PMU de cette course ?
  ///
  /// À n'appeler que lorsqu'AUCUNE actualisation n'est conservée. La preuve
  /// n'est établie que si TOUT ce qui suit l'est par des données conservées :
  ///   · une trace lisible porte un contrôle sans évolution ;
  ///   · ce contrôle a comparé à l'état initial A ;
  ///   · son instant est lisible et, si un verrou existe, antérieur ou égal à
  ///     la cible T−10 ;
  ///   · le classement qu'il a produit est EXACTEMENT celui de l'état initial.
  /// Une absence de trace n'est JAMAIS lue comme une évolution nulle.
  ///
  /// ★ LA PREUVE SURVIT AUX CONTRÔLES ULTÉRIEURS QUI N'ÉTABLISSENT RIEN.
  ///   Un contrôle refusé après le verrou, interrompu ou en échec incrémente
  ///   les compteurs mais ne remplace pas `dernier_sans_evolution` : le
  ///   dernier état authentiquement établi reste celui de la preuve, comme le
  ///   dernier état B durable reste celui que le verrou fige.
  Future<LecturePreuveSansEvolution> lirePreuveSansEvolution(
      String cleIdentite) async {
    final List<Map<String, Object?>> lignes =
        await depot.requeteBruteParametree(
      'SELECT p.id AS id_pi, j.detail, '
      '(SELECT v.cible_t10 FROM c56_verrou v '
      ' WHERE v.id_pronostic_initial = p.id LIMIT 1) AS cible_t10 '
      'FROM c56_pronostic_initial p '
      "JOIN journal_operations j ON j.id = 'c56ctl_' || p.id "
      'WHERE p.cle_identite = ?',
      <Object?>[cleIdentite],
    );
    if (lignes.isEmpty) return const LecturePreuveSansEvolution();
    final TraceControleT0? trace =
        TraceControleT0.lire(lignes.first['detail']);
    if (trace == null) {
      return const LecturePreuveSansEvolution(
          motif: 'trace des contrôles illisible');
    }
    LecturePreuveSansEvolution refus(String motif) =>
        LecturePreuveSansEvolution(
          motif: motif,
          dernierStatut: trace.dernierStatut,
          interrompuDepuis: trace.enCoursDepuis,
        );

    final Map<String, Object?>? preuve = trace.dernierSansEvolution;
    if (preuve == null) {
      if (trace.interrompuOuEnCours) {
        return refus('contrôle commencé, issue non conservée (interrompu)');
      }
      return refus(kLibellesStatutControle[trace.dernierStatut] ??
          'contrôle tracé sans état exploitable');
    }
    if (preuve['reference'] != kReferenceControleEtatA) {
      return refus(
          'contrôle sans évolution par rapport à une actualisation absente');
    }
    final String instantBrut = (preuve['instant_reference'] as String?) ?? '';
    final DateTime? instant = DateTime.tryParse(instantBrut);
    if (instant == null) {
      return refus('contrôle sans évolution à un instant illisible');
    }
    final String? cibleBrute = lignes.first['cible_t10'] as String?;
    if (cibleBrute != null) {
      final DateTime? cible = DateTime.tryParse(cibleBrute);
      if (cible == null || instant.isAfter(cible)) {
        return refus('contrôle sans évolution postérieur au verrouillage');
      }
    }
    final List<Map<String, Object?>> rangs =
        await depot.requeteBruteParametree(
      'SELECT numero FROM c56_score_normalise '
      'WHERE id_pronostic_initial = ? ORDER BY rang_initial ASC',
      <Object?>[lignes.first['id_pi']],
    );
    final List<String> classementA = <String>[
      for (final Map<String, Object?> l in rangs)
        if (l['numero'] is String && (l['numero'] as String).isNotEmpty)
          l['numero'] as String,
    ];
    final Object? classementBrut = preuve['classement'];
    bool identique = classementBrut is List &&
        classementA.isNotEmpty &&
        classementBrut.length == classementA.length;
    if (identique) {
      for (int i = 0; i < classementA.length; i++) {
        if (classementBrut[i] != classementA[i]) {
          identique = false;
          break;
        }
      }
    }
    if (!identique) {
      return refus('preuve du contrôle incohérente avec l\'état initial');
    }
    return LecturePreuveSansEvolution(
      instant: instantBrut,
      classement: List<String>.unmodifiable(classementA),
      dernierStatut: trace.dernierStatut,
      interrompuDepuis: trace.enCoursDepuis,
    );
  }

  static String? _statutDe(ResultatActualisation r) {
    switch (r.issue) {
      case IssueActualisation.ecrite:
        return kStatutControleAvecEvolution;
      case IssueActualisation.dejaPresente:
        return kStatutControleDejaPresent;
      case IssueActualisation.divergenceConservee:
        return kStatutControleDivergence;
      case IssueActualisation.sansEvolution:
        return kStatutControleSansEvolution;
      case IssueActualisation.sansReferenceT0:
        return null; // aucun pronostic auquel rattacher une trace
      case IssueActualisation.departIndetermine:
        return kStatutControleDonneesInsuffisantes;
      case IssueActualisation.apresVerrou:
        return kStatutControleApresVerrou;
      case IssueActualisation.antidatee:
        return kStatutControleAntidate;
      case IssueActualisation.echecEcriture:
        switch (r.causeEchec) {
          case CauseEchecActualisation.reference:
            return kStatutControleReferenceIntrouvable;
          case CauseEchecActualisation.calcul:
            return kStatutControleEchecCalcul;
          case CauseEchecActualisation.donnees:
            return kStatutControleDonneesInsuffisantes;
          case CauseEchecActualisation.persistance:
          case null:
            return kStatutControleEchecPersistance;
        }
    }
  }

  /// Preuve conservée d'un contrôle sans évolution. Tout vient du contrôle
  /// réellement effectué : rien n'est déduit ni complété.
  static Map<String, Object?>? _preuveSansEvolution(ResultatActualisation r) {
    if (r.issue != IssueActualisation.sansEvolution) return null;
    final ResultatControleT0? c = r.controle;
    if (c == null || r.instantReference == null) return null;
    return <String, Object?>{
      'instant_reference': r.instantReference!.toUtc().toIso8601String(),
      'reference': r.idActualisation ?? kReferenceControleEtatA,
      'cible_t10': r.cibleT10?.toUtc().toIso8601String(),
      'nombre_partants': c.nombrePartants,
      'classement': c.classement,
      'elo_fige': c.eloFige,
      // ★ PC-21 : un contrôle sans évolution a lui aussi consommé des
      //   cotes ; elles sont gardées avec sa preuve.
      if (c.cotesConsommees != null) 'cotes': c.cotesConsommees,
      // Nombre de partants pour lesquels un mouvement de cote ADMISSIBLE a
      // été lu par ce contrôle. Zéro signifie que le contrôle n'a disposé
      // d'aucune donnée de marché exploitable : « rien n'a bougé » n'est alors
      // pas « des données PMU ont été analysées ».
      'mouvements_admissibles': (c.mouvCoteAdmissibilite ?? const {})
          .values
          .where((m) => m.estAdmissible)
          .length,
    };
  }

  Future<bool> _tracerResultat(ResultatActualisation r) async {
    final String? idPi = r.idPronosticInitial;
    final String? statut = _statutDe(r);
    if (idPi == null || statut == null) return false;
    return _tracer(
      idPi: idPi,
      cleIdentite: r.cleIdentite,
      statut: statut,
      instantReference: r.instantReference,
      sansEvolution: _preuveSansEvolution(r),
    );
  }

  /// Écrit la trace. Rend `false` si elle n'a pas pu l'être : trace existante
  /// illisible (jamais réécrite) ou échec SQL. Ne lève jamais.
  Future<bool> _tracer({
    required String idPi,
    required String cleIdentite,
    required String statut,
    required DateTime? instantReference,
    Map<String, Object?>? sansEvolution,
    bool debut = false,
  }) async {
    try {
      final String id = idTraceControle(idPi);
      final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
        'SELECT detail FROM journal_operations WHERE id = ?',
        <Object?>[id],
      );
      final TraceControleT0? existante = l.isEmpty
          ? TraceControleT0.vide(idPi, cleIdentite)
          : TraceControleT0.lire(l.first['detail']);
      if (existante == null) return false;
      final String? iso = instantReference?.toUtc().toIso8601String();
      final TraceControleT0 nouvelle = debut
          ? existante.avecDebut(iso)
          : existante.avecIssue(statut, iso, sansEvolution: sansEvolution);
      await depot.executerSqlParametre(
        'INSERT OR REPLACE INTO journal_operations '
        '(id, operation, etape, statut, detail, horodatage) '
        'VALUES (?, ?, ?, ?, ?, ?)',
        <Object?>[
          id,
          kOperationTraceControleT0,
          idPi,
          debut ? kStatutControleEnCours : statut,
          jsonEncode(nouvelle.toJson()),
          DateTime.now().toUtc().toIso8601String(),
        ],
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<ResultatActualisation> _enregistrer({
    required _TemoinTrace temoin,
    required String cleIdentite,
    required ZtCourse course,
    required DateTime instantReference,
  }) async {
    // ── 0. L'identité canonique ? Sans elle, rien n'est désignable.
    if (cleIdentite.isEmpty) {
      return const ResultatActualisation(
        issue: IssueActualisation.sansReferenceT0,
        cleIdentite: '',
        diagnostic: 'identité canonique vide : aucune course ne peut être '
            'désignée, aucune ligne n\'est écrite.',
      );
    }

    // ── 1. A existe-t-il ? On le RELIT, on ne le recalcule pas.
    final String? idPi = await _lireIdPronosticInitial(cleIdentite);
    if (idPi == null) {
      return ResultatActualisation(
        issue: IssueActualisation.sansReferenceT0,
        cleIdentite: cleIdentite,
        instantReference: instantReference,
        diagnostic: 'aucune référence T₀ pour « $cleIdentite » : il n\'y a '
            'rien à actualiser. Aucune ligne n\'est créée, aucune référence '
            'n\'est inventée.',
      );
    }

    // ── 2. Borne T−10. Départ inexploitable ⇒ aucune borne, donc aucun refus
    //    calculable : on le DIT, on n'invente pas une heure.
    final DateTime? depart = _departFiable(course);
    if (depart == null) {
      return ResultatActualisation(
        issue: IssueActualisation.departIndetermine,
        cleIdentite: cleIdentite,
        idPronosticInitial: idPi,
        instantReference: instantReference,
        diagnostic: 'heure de départ inexploitable (sentinelle '
            '$kAnneeSentinelleDepart) : aucune borne T−10 calculable, donc '
            'aucune actualisation ne peut être déclarée admissible.',
      );
    }
    final DateTime cible = depart.subtract(kFenetreVerrouillageT10);

    // ── 3. BORNE D'ADMISSIBILITÉ — ÉGALITÉ À T−10 ADMISE ─────────────────
    //
    //   Contrat mesuré (CHECKLIST_LOT2_CHANTIER56.md l.113, §14.5 l.841-843) :
    //       acquisLe ≤ heureDepart − 10 minutes
    //   « L'égalité à T−10 est admise. »
    //
    //   ⚠️ NE PAS CONFONDRE avec `etatVerrouA`, qui bascule à l'égalité : la
    //      BORNE D'ADMISSIBILITÉ admet l'égalité, l'ÉTAT DE VERROU la
    //      franchit. À T−10 exactement, la dernière actualisation admissible
    //      doit pouvoir être écrite, PUIS le verrou posé sur un état B qui
    //      existe réellement.
    if (instantReference.isAfter(cible)) {
      return ResultatActualisation(
        issue: IssueActualisation.apresVerrou,
        cleIdentite: cleIdentite,
        idPronosticInitial: idPi,
        instantReference: instantReference,
        cibleT10: cible,
        diagnostic: 'REFUS : instant de référence '
            '« ${instantReference.toUtc().toIso8601String()} » STRICTEMENT '
            'postérieur à la limite T−10 '
            '« ${cible.toUtc().toIso8601String()} ». Le contrat '
            '« acquisLe ≤ heureDepart − 10 min » admet l\'ÉGALITÉ, pas le '
            'dépassement. Aucun contenu n\'est fabriqué rétroactivement.',
      );
    }

    // ── 4. Relecture INTÉGRALE de A (scores bruts, normalisés, paramètres).
    //
    //   ⚠️ La VÉRIFICATION DU VERROU n'est plus faite ici : elle est faite
    //      DANS LA TRANSACTION d'écriture (étape 11). La faire ici laisserait
    //      une fenêtre où un verrou se poserait entre la vérification et
    //      l'INSERT, produisant un état B écrit APRÈS le verrou.
    final InstantaneT0? a = await _persistance.relire(cleIdentite);
    if (a == null) {
      // A existait en identité mais n'est pas relisible : anomalie, pas succès.
      return ResultatActualisation(
        issue: IssueActualisation.echecEcriture,
        cleIdentite: cleIdentite,
        idPronosticInitial: idPi,
        instantReference: instantReference,
        cibleT10: cible,
        causeEchec: CauseEchecActualisation.reference,
        diagnostic: 'la référence T₀ « $idPi » est déclarée par '
            '`c56_pronostic_initial` mais INTROUVABLE à la relecture. '
            'Aucune actualisation n\'est produite sur une base incohérente.',
      );
    }

    // ── 6. REFUS SI ANTIDATÉ : on n'actualise pas avant le pronostic initial.
    if (instantReference.isBefore(a.instantT0)) {
      return ResultatActualisation(
        issue: IssueActualisation.antidatee,
        cleIdentite: cleIdentite,
        idPronosticInitial: idPi,
        instantReference: instantReference,
        instantT0: a.instantT0,
        cibleT10: cible,
        diagnostic: 'REFUS : instant de référence '
            '« ${instantReference.toUtc().toIso8601String()} » ANTÉRIEUR à '
            'T₀ « ${a.instantT0.toUtc().toIso8601String()} ». Une '
            'actualisation ne précède pas le pronostic qu\'elle actualise.',
      );
    }

    // ── 7. CALCUL DE B PAR LE CŒUR UNIQUE. Mode `actualisation` : paramètres
    //    figés de A, normalisation recalculée, critère R jugé par ARB-51 sur
    //    les preuves temporelles.
    final ResultatControleT0 controle;
    try {
      controle = IaPronosticEngine.controlerCourseT0(
        course,
        a,
        mode: ModeControleT0.actualisation,
        instantReference: instantReference,
      );
    } catch (e) {
      return ResultatActualisation(
        issue: IssueActualisation.echecEcriture,
        cleIdentite: cleIdentite,
        idPronosticInitial: idPi,
        instantReference: instantReference,
        instantT0: a.instantT0,
        cibleT10: cible,
        causeEchec: CauseEchecActualisation.calcul,
        diagnostic: 'le moteur a refusé de produire l\'actualisation : $e',
      );
    }

    if (controle.scores.isEmpty) {
      return ResultatActualisation(
        issue: IssueActualisation.echecEcriture,
        cleIdentite: cleIdentite,
        idPronosticInitial: idPi,
        instantReference: instantReference,
        instantT0: a.instantT0,
        cibleT10: cible,
        controle: controle,
        causeEchec: CauseEchecActualisation.donnees,
        diagnostic: 'contrôle sans aucun score (motif : '
            '« ${controle.motif ?? "non précisé"} ») : rien n\'est écrit. '
            'Un état B vide ne protégerait aucun classement.',
      );
    }

    // ── 8. L'ÉTAT DE RÉFÉRENCE, PUIS LA COMPARAISON (§1 de l'ARB-54).
    //
    //   ★ LA RÈGLE ARBITRÉE, ET ELLE EST DIFFÉRENTE DE CELLE QUE J'APPLIQUAIS :
    //       • aucune actualisation B n'existe  ⇒ on compare à A ;
    //       • une actualisation B existe        ⇒ on compare au DERNIER B
    //                                              DURABLE, jamais à A.
    //
    //   ⚠️ CE QUE LA COMPARAISON SYSTÉMATIQUE À A DÉTRUISAIT : un état B qui
    //      évolue PUIS REVIENT aux valeurs de A. Comparé à A, ce retour est
    //      « identique » et l'on n'écrit rien — une évolution RÉELLE était
    //      perdue. C'est exactement le cas D que l'ARB-54 rend obligatoire.
    final Map<String, Object?>? dernierB = await _relireDernierContenu(idPi);
    final bool evolue = _aEvolue(
      nouveau: _signatureDuControle(controle),
      reference: dernierB == null
          ? _signatureDeA(a)
          : _signatureDuContenu(dernierB),
      origine: dernierB == null ? 'A' : 'dernier B durable',
    );

    // ── 9. Contenu sérialisé, preuves temporelles comprises.
    final String instantIso = instantReference.toUtc().toIso8601String();
    final String idActualisation = _idActualisation(idPi, instantIso);
    final Map<String, Object?> contenu = _construireContenu(
      cleIdentite: cleIdentite,
      idPi: idPi,
      a: a,
      controle: controle,
      instantReference: instantReference,
      cibleT10: cible,
      evolue: evolue,
    );
    final String contenuJson = jsonEncode(contenu);

    // ═════════════════════════════════════════════════════════════════════
    //  10-11. VÉRIFICATION ET ÉCRITURE, DANS UNE SEULE TRANSACTION
    // ═════════════════════════════════════════════════════════════════════
    //
    //   ★ POURQUOI TOUT EST TRANSACTIONNEL (§1 et §4) :
    //     Trois opérations doivent être atomiques vis-à-vis d'un verrou
    //     concurrent :
    //        (a) la vérification « aucun verrou n'existe » ;
    //        (b) la vérification « aucune actualisation identique n'existe » ;
    //        (c) l'INSERT de l'état B.
    //     Séparées, il existe une fenêtre où le verrou se pose après (a) et
    //     avant (c) : l'état B serait alors écrit APRÈS le verrou, et le
    //     verrou désignerait un état qui n'était pas le dernier admissible.
    //
    //   ⚠️ `DepotSqlite.transaction` est le mécanisme EXISTANT : il sérialise
    //      déjà les unités de travail (R21 §2/§3). Aucun verrou SQL nouveau
    //      n'est introduit, aucune table n'est ajoutée.
    //
    //   ⚠️ L'instant de persistance est pris AVANT la transaction : c'est
    //      l'heure réelle à laquelle la décision d'écrire est prise, et elle
    //      n'est jamais confondue avec l'instant de référence.
    final String horodatagePersistance =
        DateTime.now().toUtc().toIso8601String();

    final ResultatActualisation dansTransaction = await depot.transaction(
      () async {
        // (a) Un verrou a-t-il été posé pendant que nous calculions ?
        //     C'est ici, et pas avant, qu'il faut le demander : la réponse
        //     doit être vraie AU MOMENT de l'INSERT.
        if (await _verrouExiste(idPi)) {
          return ResultatActualisation(
            issue: IssueActualisation.apresVerrou,
            cleIdentite: cleIdentite,
            idPronosticInitial: idPi,
            instantReference: instantReference,
            instantT0: a.instantT0,
            cibleT10: cible,
            controle: controle,
            diagnostic: 'REFUS (dans la transaction) : un verrou T−10 existe '
                'pour « $idPi ». Il a pu être posé pendant le calcul. Son '
                'instant d\'origine est conservé ; l\'actualisation ne le '
                'réécrit pas, et l\'état B n\'est pas écrit après coup.',
          );
        }

        // (b) Une actualisation de MÊME instant de référence existe-t-elle
        //     déjà ? On la relit, on ne l'écrase pas.
        final List<Map<String, Object?>> existantes =
            await depot.requeteBruteParametree(
          'SELECT id, contenu FROM c56_actualisation '
          'WHERE id_pronostic_initial = ? AND instant_actualisation = ?',
          <Object?>[idPi, instantIso],
        );
        if (existantes.isNotEmpty) {
          final Object? contenuExistant = existantes.first['contenu'];
          final Map<String, Object?>? relu = _decoder(contenuExistant);
          // ★ L'IDENTITÉ DE REJEU SE JUGE SUR LA SIGNATURE D'ÉTAT, PAS SUR LE
          //   TEXTE DU CONTENU.
          //
          //   ⚠️ DÉFAUT MESURÉ DANS LA VERSION PRÉCÉDENTE : `champ_evolue` est
          //      une propriété RELATIONNELLE (B comparé à sa référence du
          //      moment). Le même état, recalculé au même instant, porte donc
          //      un drapeau différent selon ce que la base contenait avant.
          //      Comparer le JSON brut rendait « divergenceConservee » pour un
          //      état strictement identique — un faux refus.
          //
          //   La signature ne retient que les éléments CONSTITUTIFS du
          //   pronostic : deux états identiques sont identiques, quel que soit
          //   le chemin qui y a conduit.
          final bool identique = relu != null &&
              jsonEncode(_signatureDuContenu(relu)) ==
                  jsonEncode(_signatureDuControle(controle));
          return ResultatActualisation(
            issue: identique
                ? IssueActualisation.dejaPresente
                : IssueActualisation.divergenceConservee,
            cleIdentite: cleIdentite,
            idActualisation: existantes.first['id'] as String?,
            idPronosticInitial: idPi,
            instantReference: instantReference,
            instantT0: a.instantT0,
            cibleT10: cible,
            controle: controle,
            contenuRelu: _decoder(contenuExistant),
            champEvolue: evolue,
            diagnostic: identique
                ? 'actualisation de même instant de référence DÉJÀ présente '
                    'et identique : rien n\'a été réécrit.'
                : 'actualisation de même instant de référence DÉJÀ présente '
                    'mais de contenu DIFFÉRENT : la première est CONSERVÉE, '
                    'la seconde est refusée. Aucun écrasement.',
          );
        }

        // (b-préalable) L'ÉTAT PRODUIT DIFFÈRE-T-IL DE SON ÉTAT DE RÉFÉRENCE ?
        //
        //   La référence est A s'il n'existe aucun état B, et le DERNIER B
        //   DURABLE sinon (§1 de l'ARB-54). Le calcul de `evolue` a déjà
        //   appliqué cette règle ; ici on ne fait que la respecter.
        //
        //   ⚠️ Ce test vient APRÈS la vérification du verrou, jamais avant :
        //      un appel tardif doit répondre « verrou » et non « rien à
        //      faire ». Sinon, un refus de protection passerait pour une
        //      absence d'évolution.
        if (!evolue) {
          final ResultatActualisation rSans = ResultatActualisation(
            issue: IssueActualisation.sansEvolution,
            cleIdentite: cleIdentite,
            idActualisation: dernierB == null
                ? null
                : (await _idDuDernierContenu(idPi)),
            idPronosticInitial: idPi,
            instantReference: instantReference,
            instantT0: a.instantT0,
            cibleT10: cible,
            controle: controle,
            contenuRelu: dernierB,
            champEvolue: false,
            diagnostic: 'AUCUNE ÉVOLUTION par rapport à '
                '${dernierB == null ? "A (aucun état B n'existe)" : "au DERNIER B durable"}. '
                'Scores normalisés, champ de partants et classement identiques. '
                'Aucune ligne n\'est créée : une seconde ligne équivalente '
                'serait une actualisation FABRIQUÉE. L\'état de référence est '
                'conservé tel quel, et c\'est lui que le verrou fige.',
          );
          // ★ NA-08 — la preuve est écrite DANS la transaction qui vient de
          //   vérifier qu'aucun verrou n'existe : une trace « sans évolution »
          //   ne peut donc pas avoir été écrite après le verrou.
          temoin.faite = await _tracerResultat(rSans);
          return rSans;
        }

        // (c) ÉCRITURE. Un seul INSERT : la ligne est autonome et sa clé
        //     étrangère garantit le rattachement à A.
        await depot.executerSqlParametre(
          'INSERT INTO c56_actualisation '
          '(id, id_pronostic_initial, instant_actualisation, '
          'nombre_partants_actualise, numeros_actualises, champ_evolue, '
          'contenu, version_contenu, cree_le) '
          'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
          <Object?>[
            idActualisation,
            idPi,
            instantIso,
            controle.nombrePartants,
            jsonEncode(_numerosTries(controle)),
            evolue ? 1 : 0,
            contenuJson,
            kVersionContenuActualisation,
            horodatagePersistance,
          ],
        );

        final ResultatActualisation rEcrite = ResultatActualisation(
          issue: IssueActualisation.ecrite,
          cleIdentite: cleIdentite,
          idActualisation: idActualisation,
          idPronosticInitial: idPi,
          instantReference: instantReference,
          instantT0: a.instantT0,
          cibleT10: cible,
          controle: controle,
          champEvolue: evolue,
        );
        // ★ NA-08 — la trace est écrite DANS la transaction de l'INSERT :
        //   l'actualisation et sa trace sont validées ou annulées ensemble.
        temoin.faite = await _tracerResultat(rEcrite);
        return rEcrite;
      },
    ).catchError((Object e) {
      // L'exception annule la transaction : aucune ligne ne survit. On le DIT.
      return ResultatActualisation(
        issue: IssueActualisation.echecEcriture,
        cleIdentite: cleIdentite,
        idPronosticInitial: idPi,
        instantReference: instantReference,
        instantT0: a.instantT0,
        cibleT10: cible,
        controle: controle,
        causeEchec: CauseEchecActualisation.persistance,
        diagnostic: 'transaction d\'écriture ANNULÉE : $e. Aucune ligne de '
            '`c56_actualisation` n\'est créée, et la transaction est '
            'intégralement défaite.',
      );
    });

    // Les issues autres que `ecrite` sont rendues TELLES QUELLES : rien
    // n'est annoncé comme écrit, et aucune relecture n'est prétendue.
    if (dansTransaction.issue != IssueActualisation.ecrite) {
      return dansTransaction;
    }

    // ── 12. RELECTURE ET CONFRONTATION. Sans elle, on ne saurait pas que la
    //     ligne existe : l'INSERT réussi n'est pas une preuve de persistance.
    final List<Map<String, Object?>> relues =
        await depot.requeteBruteParametree(
      'SELECT id, contenu, version_contenu, champ_evolue, '
      'nombre_partants_actualise, instant_actualisation, id_pronostic_initial '
      'FROM c56_actualisation WHERE id = ?',
      <Object?>[idActualisation],
    );
    if (relues.isEmpty) {
      return ResultatActualisation(
        issue: IssueActualisation.echecEcriture,
        cleIdentite: cleIdentite,
        idPronosticInitial: idPi,
        instantReference: instantReference,
        instantT0: a.instantT0,
        cibleT10: cible,
        controle: controle,
        causeEchec: CauseEchecActualisation.persistance,
        diagnostic: 'écriture annoncée mais ligne INTROUVABLE à la relecture '
            'pour « $idActualisation ». La réussite n\'est pas corroborée par '
            'la base : on ne la présente pas comme acquise.',
      );
    }
    final Map<String, Object?> ligne = relues.first;
    if (ligne['contenu'] != contenuJson) {
      return ResultatActualisation(
        issue: IssueActualisation.divergenceConservee,
        cleIdentite: cleIdentite,
        idPronosticInitial: idPi,
        instantReference: instantReference,
        instantT0: a.instantT0,
        cibleT10: cible,
        controle: controle,
        contenuRelu: _decoder(ligne['contenu']),
        champEvolue: evolue,
        diagnostic: 'la ligne relue ne porte PAS le contenu produit : la base '
            'a conservé autre chose. L\'écriture de cet appel n\'est pas '
            'celle qui prévaut.',
      );
    }

    SourceProjections.instance.invalider(cleIdentite);
    return ResultatActualisation(
      issue: IssueActualisation.ecrite,
      cleIdentite: cleIdentite,
      idActualisation: idActualisation,
      idPronosticInitial: idPi,
      instantReference: instantReference,
      instantT0: a.instantT0,
      cibleT10: cible,
      controle: controle,
      contenuRelu: _decoder(ligne['contenu']),
      champEvolue: evolue,
      diagnostic: 'état B écrit et RELU : ${controle.nombrePartants} partant(s), '
          'champ_evolue=${evolue ? 1 : 0}, '
          'classement=${_numerosTries(controle).join("-")}.',
    );
  }

  /// Relit la dernière actualisation enregistrée pour une course, sans rien
  /// calculer ni écrire. C'est la lecture d'APRÈS REDÉMARRAGE.
  Future<Map<String, Object?>?> relireDerniere(String cleIdentite) async {
    final String? idPi = await _lireIdPronosticInitial(cleIdentite);
    if (idPi == null) return null;
    final List<Map<String, Object?>> lignes =
        await depot.requeteBruteParametree(
      'SELECT id, instant_actualisation, nombre_partants_actualise, '
      'numeros_actualises, champ_evolue, contenu, version_contenu, cree_le '
      'FROM c56_actualisation WHERE id_pronostic_initial = ? '
      'ORDER BY instant_actualisation DESC LIMIT 1',
      <Object?>[idPi],
    );
    if (lignes.isEmpty) return null;
    final Map<String, Object?> l = lignes.first;
    // ⚠️ `contenu` est DECODÉ : rendre la chaîne brute ferait croire à un
    //    lecteur qu'il peut la traiter comme une map.
    return <String, Object?>{
      ...l,
      'contenu': _decoder(l['contenu']),
      'id_pronostic_initial': idPi,
    };
  }

  /// Nombre d'actualisations enregistrées pour une course (diagnostic).
  Future<int> compter(String cleIdentite) async {
    final String? idPi = await _lireIdPronosticInitial(cleIdentite);
    if (idPi == null) return 0;
    final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
      'SELECT COUNT(*) AS n FROM c56_actualisation '
      'WHERE id_pronostic_initial = ?',
      <Object?>[idPi],
    );
    return (l.first['n'] as int?) ?? 0;
  }

  // ══════════════════════════════════════════════════════════════════════
  //  INTERNES
  // ══════════════════════════════════════════════════════════════════════

  Future<String?> _lireIdPronosticInitial(String cleIdentite) async {
    final List<Map<String, Object?>> lignes =
        await depot.requeteBruteParametree(
      'SELECT id FROM c56_pronostic_initial WHERE cle_identite = ?',
      <Object?>[cleIdentite],
    );
    if (lignes.isEmpty) return null;
    final Object? id = lignes.first['id'];
    return id is String && id.isNotEmpty ? id : null;
  }

  static Map<String, Object?> _signatureDuControle(ResultatControleT0 c) {
    final List<String> numeros = <String>[
      for (final s in c.scores) s.numero,
    ]..sort();
    final List<List<Object?>> scores = <List<Object?>>[
      for (final String n in numeros)
        <Object?>[
          n,
          _arrondi(c.scores.firstWhere((s) => s.numero == n).scoreNormalise),
        ],
    ];
    return <String, Object?>{
      'numeros': numeros,
      'nombre_partants': c.nombrePartants,
      'scores': scores,
      'classement': c.classement,
      'confiance': c.confiance == null ? null : _arrondi(c.confiance!),
      'libelle_rang1': c.libelleRang1,
    };
  }

  /// Même signature, vue depuis A (l'instantané T₀).
  static Map<String, Object?> _signatureDeA(InstantaneT0 a) {
    final List<ScoreNormaliseT0> norm =
        List<ScoreNormaliseT0>.from(a.normalises);
    final List<String> numeros = <String>[
      for (final n in norm) n.numero,
    ]..sort();
    final List<List<Object?>> scores = <List<Object?>>[
      for (final String n in numeros)
        <Object?>[
          n,
          _arrondi(norm.firstWhere((x) => x.numero == n).scoreNormalise),
        ],
    ];
    final List<String> classement = (List<ScoreNormaliseT0>.from(norm)
          ..sort((x, y) => x.rangInitial.compareTo(y.rangInitial)))
        .map((n) => n.numero)
        .toList(growable: false);
    // Le libellé du rang 1 et la confiance ne sont PAS stockés dans A sous
    // cette forme : ils sont DÉRIVÉS par le moteur à partir des scores.
    //
    // ⚠️ DÉFAUT MESURÉ : les inclure à `null` les rendait « différents » de
    //    leur valeur calculée côté B, et TOUTE tentative était déclarée
    //    « évoluée » — y compris quand rien n'avait bougé. Une lacune de
    //    format n'est pas une évolution. Les clés sont donc ABSENTES, et
    //    `_aEvolue` les traite comme non comparables des deux côtés.
    //
    //    Ce n'est pas une perte de pouvoir discriminant : les deux sont des
    //    fonctions déterministes des scores et du champ, qui EUX sont
    //    comparés.
    return <String, Object?>{
      'numeros': numeros,
      'nombre_partants': a.champ.nombrePartants,
      'scores': scores,
      'classement': classement,
    };
  }

  /// Même signature, vue depuis un CONTENU d'actualisation relu.
  ///
  /// ⚠️ Certaines composantes peuvent manquer d'un contenu ancien ou écrit
  ///    par une version antérieure. Elles sont alors marquées comme non
  ///    comparables, et la comparaison les IGNORE des DEUX côtés — sinon une
  ///    absence serait lue comme une différence, et l'on écrirait une
  ///    actualisation pour une simple lacune de format.
  static Map<String, Object?> _signatureDuContenu(
    Map<String, Object?> contenu,
  ) {
    final Object? scoresBruts = contenu['scores'];
    if (scoresBruts is! List || scoresBruts.isEmpty) {
      return const <String, Object?>{'_illisible': true};
    }
    final Map<String, double> parNumero = <String, double>{};
    for (final Object? o in scoresBruts) {
      if (o is! Map) continue;
      final Object? n = o['numero'];
      final Object? s = o['score_normalise'];
      if (n is! String || s is! num) continue;
      parNumero[n] = s.toDouble();
    }
    if (parNumero.isEmpty) return const <String, Object?>{'_illisible': true};
    final List<String> numeros = parNumero.keys.toList()..sort();
    final List<List<Object?>> scores = <List<Object?>>[
      for (final String n in numeros) <Object?>[n, _arrondi(parNumero[n]!)],
    ];
    return <String, Object?>{
      'numeros': numeros,
      'nombre_partants':
          (contenu['nombre_partants'] as num?)?.toInt() ?? numeros.length,
      'scores': scores,
      'classement': (contenu['classement'] as List?)?.cast<String>() ??
          const <String>[],
      'confiance':
          (contenu['confiance'] as num?) == null ? null : _arrondi(
              (contenu['confiance'] as num).toDouble()),
      'libelle_rang1': contenu['libelle_rang1'],
    };
  }

  /// Les deux signatures diffèrent-elles sur une composante COMPARABLE ?
  static bool _aEvolue({
    required Map<String, Object?> nouveau,
    required Map<String, Object?> reference,
    required String origine,
  }) {
    // Une référence illisible n'autorise AUCUNE conclusion d'équivalence : on
    // déclare alors l'évolution, parce que perdre une évolution réelle est
    // plus grave que d'écrire une ligne de trop.
    if (reference.containsKey('_illisible') || nouveau.containsKey('_illisible')) {
      return true;
    }
    for (final String cle in const <String>[
      'numeros',
      'nombre_partants',
      'scores',
      'classement',
      'confiance',
      'libelle_rang1',
    ]) {
      // ★ COMPOSANTE ABSENTE D'UN CÔTÉ ⇒ NON COMPARABLE, DONC IGNORÉE.
      //
      //   Ce n'est PAS une différence : c'est une lacune de format. A ne
      //   stocke ni `confiance` ni `libelle_rang1` ; un contenu d'actualisation
      //   les porte. Les traiter comme différentes déclarait « évolué » à
      //   chaque tentative, y compris sans le moindre mouvement de cote —
      //   défaut mesuré sur le cas A de l'ARB-54.
      //
      //   ⚠️ Ne pas confondre avec une VALEUR NULLE, qui est une valeur
      //      légitime et doit être comparée comme telle.
      if (!nouveau.containsKey(cle) || !reference.containsKey(cle)) continue;
      final Object? x = nouveau[cle];
      final Object? y = reference[cle];
      if (jsonEncode(x) != jsonEncode(y)) return true;
    }
    return false;
  }

  /// Arrondi de comparaison : neutralise le bruit de représentation des
  /// flottants sans masquer une évolution réelle (10 décimales ≫ 1e-9).
  static double _arrondi(double v) => (v * 1e10).roundToDouble() / 1e10;

  static List<String> _numerosTries(ResultatControleT0 c) =>
      c.classement;

  Future<bool> _verrouExiste(String idPi) async {
    final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
      'SELECT id FROM c56_verrou WHERE id_pronostic_initial = ?',
      <Object?>[idPi],
    );
    return l.isNotEmpty;
  }

  /// Relit le contenu de la DERNIÈRE actualisation durable, décodé.
  /// `null` si aucune n'existe : c'est alors A qui sert de référence.
  Future<Map<String, Object?>?> _relireDernierContenu(String idPi) async {
    final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
      'SELECT contenu FROM c56_actualisation '
      'WHERE id_pronostic_initial = ? '
      'ORDER BY instant_actualisation DESC LIMIT 1',
      <Object?>[idPi],
    );
    if (l.isEmpty) return null;
    return _decoder(l.first['contenu']);
  }

  /// Identifiant de la dernière actualisation durable. Sert UNIQUEMENT à ce
  /// que le compte rendu de `sansEvolution` désigne la ligne réellement
  /// conservée — jamais un identifiant fabriqué.
  Future<String?> _idDuDernierContenu(String idPi) async {
    final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
      'SELECT id FROM c56_actualisation '
      'WHERE id_pronostic_initial = ? '
      'ORDER BY instant_actualisation DESC LIMIT 1',
      <Object?>[idPi],
    );
    return l.isEmpty ? null : l.first['id'] as String?;
  }

  static Map<String, Object?> _construireContenu({
    required String cleIdentite,
    required String idPi,
    required InstantaneT0 a,
    required ResultatControleT0 controle,
    required DateTime instantReference,
    required DateTime cibleT10,
    required bool evolue,
  }) {
    final List<Map<String, Object?>> scores = <Map<String, Object?>>[
      for (final s in controle.scores)
        <String, Object?>{
          'numero': s.numero,
          'brut_t0': s.brutT0,
          'brut_t': s.brutT,
          'differentiel': s.differentiel,
          'terme_lambda': s.termeLambda,
          'score_s': s.scoreS,
          'score_normalise': s.scoreNormalise,
          'rang': s.rang,
        },
    ];
    final Map<String, Object?> admissibilite = <String, Object?>{
      for (final e in (controle.mouvCoteAdmissibilite ?? const {}).entries)
        e.key: <String, Object?>{
          'verdict': e.value.admissibilite.name,
          'score': e.value.score,
          'dernier_snap': e.value.dernierSnap?.toUtc().toIso8601String(),
          'variation_pct': e.value.variationPct,
          'motif': e.value.motif,
        },
    };
    return <String, Object?>{
      kCleVersionDansContenu: kVersionContenuActualisation,
      'cle_identite': cleIdentite,
      'id_pronostic_initial': idPi,
      'mode': ModeControleT0.actualisation.name,
      // ── PREUVES TEMPORELLES, TOUTES LES TROIS DISTINCTES (ARB-52)
      'instant_t0': a.instantT0.toUtc().toIso8601String(),
      'instant_reference': instantReference.toUtc().toIso8601String(),
      'cible_t10': cibleT10.toUtc().toIso8601String(),
      // ── PARAMÈTRES : ceux de A, à l'identique. Recopiés pour être
      //    VÉRIFIABLES sans jointure.
      'lambda': kLambdaT0,
      'calibration_figee': a.parametres.calibration,
      'normalisation_effectuee': a.parametres.normalisationEffectuee,
      'ratio_norme_initial': a.parametres.ratioNorme,
      'poids_effectifs': a.parametres.poidsEffectifs,
      // ── CONTENU ACTUALISÉ
      'nombre_partants': controle.nombrePartants,
      'champ_evolue': evolue,
      'classement': controle.classement,
      'scores': scores,
      'admissibilite_r': admissibilite,
      'confiance': controle.confiance,
      'libelle_rang1': controle.libelleRang1,
      'empreinte_a': a.empreinte,
      // ★ FS-04 : l'état B dit lui-même avec quel ELO il a été calculé.
      //   Hors signature d'évolution (`_signatureDuContenu` ne lit pas ces
      //   clés) : la provenance de l'ELO n'est pas une évolution du pronostic.
      'elo_fige': controle.eloFige,
      // ★ FS-04 (suite) : idem pour les statistiques entraîneur.
      'entraineur_fige': controle.entraineurFige,
      if (controle.motifEntraineurNonFige != null)
        'motif_entraineur_non_fige': controle.motifEntraineurNonFige,
      if (controle.entraineursChanges.isNotEmpty)
        'entraineurs_changes': controle.entraineursChanges,
      // ★ PC-21 : les cotes que CE calcul a consommées, avec l'instant où
      //   il les a consommées et leur provenance. Hors signature d'évolution :
      //   `_signatureDuContenu` ne lit pas cette clé.
      if (controle.cotesConsommees != null)
        'cotes': <String, Object?>{
          'provenance': kProvenanceCoteProgramme,
          // Trois instants distincts (voir `InstantaneT0._metaJson`) : seul
          // celui du calcul est connu ; les deux autres ne sont pas inventés.
          'instant_calcul': instantReference.toUtc().toIso8601String(),
          'instant_acquisition': null,
          'instant_publication_source': null,
          'valeurs': controle.cotesConsommees,
        },
      if (controle.motifEloNonFige != null)
        'motif_elo_non_fige': controle.motifEloNonFige,
    };
  }

  static Map<String, Object?>? _decoder(Object? brut) {
    if (brut is! String) return null;
    try {
      final Object? d = jsonDecode(brut);
      if (d is Map) return d.cast<String, Object?>();
      return null;
    } catch (_) {
      // Un contenu illisible n'est pas un contenu vide : on rend `null` et
      // l'appelant verra l'absence plutôt qu'une map fabriquée.
      return null;
    }
  }

  /// Identifiant déterministe de la ligne d'actualisation.
  ///
  /// ⚠️ Déterministe et non aléatoire : deux tentatives pour le MÊME couple
  ///    (pronostic, instant de référence) désignent la MÊME ligne. C'est ce
  ///    qui rend l'idempotence vérifiable.
  static String _idActualisation(String idPi, String instantIso) {
    final String h = sha256
        .convert(utf8.encode('$idPi|$instantIso'))
        .toString();
    return 'ac_${h.substring(0, 24)}';
  }

  /// Heure de départ UTILISABLE, ou `null`.
  ///
  /// MÊME règle que `ClotureTemporellePronostic` et `RaccordementT10` : la
  /// sentinelle `2000` de `ZtCourse.heureDateTime` n'est pas une heure.
  static DateTime? _departFiable(ZtCourse course) {
    final DateTime h = course.heureDateTime;
    if (h.year == kAnneeSentinelleDepart) return null;
    return h;
  }
}
