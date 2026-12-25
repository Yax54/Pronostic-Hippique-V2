// ═══════════════════════════════════════════════════════════════════════════
//  ArriveeOfficielleService — LOT L0 : stockage des arrivées officielles PMU
//
//  OBJET : conserver, de façon durable et indéfinie, l'ARRIVÉE COMPLÈTE que
//  l'API PMU publie au niveau de la COURSE (champ `ordreArrivee` de
//  `/programme/{DDMMYYYY}`), et non la reconstruction tronquée que l'on
//  obtient en recollant les rapports de paiement (`rapports-definitifs`).
//
//  CE SERVICE EST UN STOCKAGE PASSIF. Il n'écrit que dans ses propres clés.
//  Il ne lit, ne modifie et ne réécrit AUCUNE des données d'apprentissage :
//    • ni `_poids`, ni `_seuils`, ni les 19 critères ;
//    • ni `arriveeReelle` des pronostics ;
//    • ni le gradient, ni l'apprentissage par discipline, ni le TOP3 ;
//    • ni l'ELO, ni les statistiques, ni `analyseJourneeComplete()`.
//  Aucune fonction d'apprentissage ne l'appelle, et il n'appelle aucune d'elles.
//  Il ne notifie personne (pas de ChangeNotifier) : rien ne peut réagir à une
//  écriture et déclencher un recalcul.
//
//  ─── FORMAT DE STOCKAGE ───────────────────────────────────────────────────
//  Une clé SharedPreferences PAR MOIS :
//      arrivee_officielle_complete_v1_YYYY-MM
//  Contenu : base64( gzip( json ) ) — même codec que `ia_pronostics_v2_gz`
//  et que les shards de `IaArchiveService`, pour ne pas introduire un
//  troisième format dans l'application.
//
//      {"v":1,"arrivees":{"R1C2_16012025":{"rangs":[[10],[7],[2]],"declares":10}}}
//
//  ─── POURQUOI MENSUEL ET NON UNE CLÉ UNIQUE ───────────────────────────────
//  Mesuré (année 2025 complète, API PMU réelle) :
//    • volume identique à 2,2 % près (154 Ko vs 158 Ko en base64+gzip) ;
//    • coût CPU d'écriture : 67 973 µs (clé unique) contre 6 694 µs (mois),
//      soit x10,2 — et il CROÎT sans borne avec la clé unique alors qu'il
//      reste CONSTANT (~16 Ko) avec les clés mensuelles ;
//    • backend réel = SharedPreferences XML legacy, qui réécrit TOUT le
//      fichier à chaque écriture (SharedPreferencesPlugin.kt:313).
//  Le découpage n'est donc pas un choix de volume mais de granularité
//  d'écriture.
//
//  ─── EX ÆQUO ──────────────────────────────────────────────────────────────
//  `ordreArrivee` est NATIVEMENT un `List<List<int>>` : un groupe de plusieurs
//  numéros signifie « ex æquo à ce rang ». Le format est conservé TEL QUEL.
//  Ce service n'aplatit jamais les groupes, ne déduplique jamais les numéros
//  et ne réordonne jamais les rangs. Il n'utilise PAS le chemin
//  `ZoneTurfService.chargerResultatsCourseComplet()` dont la ligne
//  `rangParNumero[rangInt] = num` (zone_turf_service.dart:901) écrase un des
//  deux chevaux en cas d'ex æquo.
//
//  ─── RIEN N'EST INVENTÉ ───────────────────────────────────────────────────
//  Seul le statut `ARRIVEE_DEFINITIVE_COMPLETE` est accepté. Une arrivée
//  absente, vide, mal formée ou non définitive est REFUSÉE (retour `null` /
//  résultat en échec) : aucune reconstitution, aucun complément deviné, aucune
//  date fabriquée. Si la date de la course ne peut pas être lue dans la
//  `courseKey`, l'entrée est refusée plutôt que rangée sous une date inventée.
//
//  ─── RÉTENTION ────────────────────────────────────────────────────────────
//  AUCUNE purge temporelle. Même décision que `ia_premium_historique_v1`
//  (ia_memory_service.dart:97-98 : « plus AUCUNE purge temporelle —
//  l'historique est conservé indéfiniment »).
//
//  ─── FILE D'ATTENTE DURABLE (correctif 2) ─────────────────────────────────
//  Les entrées dont l'écriture n'a pas été confirmée sont conservées dans une
//  clé dédiée :
//      arrivee_officielle_pending_v1
//  Cette clé ne commence PAS par `kArriveeStoragePrefix` : la découverte
//  DYNAMIQUE des shards mensuels (`enumererClesSurStockage`) ne la voit donc
//  jamais, et elle ne peut pas être confondue avec un mois.
//
//  ORDRE D'ÉCRITURE IMPOSÉ (une écriture n'est jamais annoncée avant d'être
//  dans la file) :
//      1. file d'attente  → écrite en premier ;
//      2. shard mensuel   → écrit ensuite ;
//      3. file d'attente  → nettoyée en dernier.
//  Un arrêt brutal entre deux étapes laisse une file contenant une entrée
//  déjà écrite : le rejeu est IDEMPOTENT (même `courseKey` → même valeur), donc
//  cette situation est bénigne — jamais l'inverse.
//
//  ─── LIMITE ASSUMÉE : `apply()` ET LE CACHE OPTIMISTE ─────────────────────
//  Le backend réel est SharedPreferences XML legacy
//  (`SharedPreferencesPlugin.kt`, `edit().putString(...).apply()`). `apply()`
//  est ASYNCHRONE : le `true` rendu à Dart signifie « canal accepté », PAS
//  « écrit sur disque ». Un arrêt brutal dans cette fenêtre peut perdre la
//  dernière écriture. AUCUN mécanisme du magasin legacy ne ferme cette
//  fenêtre ; le prétendre serait faux.
//
//  Corollaire : `prefs.getString()` relit le CACHE DART optimiste, pas le
//  fichier. La relecture de contrôle de `_ecrireMois` est donc un garde de
//  COHÉRENCE (elle détecte un store qui altère la valeur), JAMAIS une preuve
//  de durabilité. Elle est présentée comme telle et ne doit pas être invoquée
//  comme garantie anti-crash.
//
//  Vérifié par mesure (sondes S1/S3/S4, hors projet) :
//    • store qui rend `true` sans écrire → `succes=true` alors que le disque
//      est vide : seule la réconciliation par `getKeys()` le verrait ;
//    • store qui altère la valeur → détecté par la relecture ;
//    • `setString` rendant `false` → intercepté par le garde `!ok` AVANT la
//      relecture, et le cache est pollué (la valeur fantôme reste lisible
//      jusqu'au redémarrage, sans jamais atteindre le disque).
//
//  ─── RÉINITIALISATION COMPLÈTE ────────────────────────────────────────────
//  Ce stockage est CONSERVÉ lors d'une réinitialisation, comme l'archive
//  `ia_archive_v1_*` (backup_service.dart:1655 : « archive historique
//  préservée »). Ses clés ne sont donc PAS ajoutées à `_toutesLesCles`.
//  `effacerTout()` existe pour un effacement EXPLICITE futur, mais n'est
//  appelé par aucun chemin de réinitialisation en L0.
//  Corollaire exigé : après une réinitialisation, ce service ne réinjecte
//  RIEN dans la mémoire active — ses données ne sont lues que par les écrans
//  qui demanderont explicitement une arrivée (L2).
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:async';
import 'dart:convert';
import 'dart:io'; // GZipCodec

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/date_utils.dart' show dateDepuisCourseKey;
import '../utils/conservation_divergences.dart';
import '../utils/entier_identite.dart';
import '../utils/membres_json.dart';
import 'resultat_officiel_publie.dart' show publierResultatOfficielPersiste;

// ─── Constantes de persistance ──────────────────────────────────────────────

/// Préfixe des clés mensuelles : `arrivee_officielle_complete_v1_YYYY-MM`.
///
/// ⚠️ Constante de PERSISTANCE : ne jamais la faire varier sans migration.
/// C'est aussi le préfixe utilisé pour la découverte DYNAMIQUE des clés au
/// moment des sauvegardes et des restaurations (aucune liste figée).
const String kArriveeStoragePrefix = 'arrivee_officielle_complete_v1_';

/// Le SEUL statut accepté par ce stockage.
const String kStatutArriveeDefinitiveComplete = 'ARRIVEE_DEFINITIVE_COMPLETE';

/// Version du format interne des shards. Un shard d'une version supérieure
/// est conservé intact mais non interprété (voir `_decoderShard`).
const int kArriveeFormatVersion = 1;

/// Clé de la FILE D'ATTENTE durable (correctif 2).
///
/// ⚠️ Cette clé ne commence VOLONTAIREMENT pas par [kArriveeStoragePrefix] :
/// elle ne doit jamais être vue par la découverte dynamique des shards
/// mensuels, ni passer pour un mois. Elle est exportée et restaurée
/// EXPLICITEMENT (voir `exporterPourBackup` / `restaurerDepuisBackup`).
///
/// ⚠️ Constante de PERSISTANCE : ne jamais la faire varier sans migration.
const String kArriveePendingKey = 'arrivee_officielle_pending_v1';

/// Conservation SÉPARÉE des arrivées divergentes (arbitrage du 12/12/2026).
///
/// Cette clé ne commence pas par [kArriveeStoragePrefix] : ce n'est pas un
/// mois d'arrivées, elle n'est lue par aucun calcul et n'est jamais servie.
const String kArriveeDivergencesKey = 'arrivee_officielle_divergences_v1';

/// Version du format de la file d'attente.
const int kArriveePendingVersion = 1;

/// Une entrée d'arrivée, déjà validée.
@immutable
class EntreeArrivee {
  /// Identité de la course, telle que l'application la manipule
  /// (`R{n}C{n}_DDMMYYYY`). Aucune normalisation : l'identité est conservée
  /// à l'octet près pour rester alignée sur `_pronostics`.
  final String courseKey;

  /// Rangs officiels, **groupes d'ex æquo conservés**.
  /// `[[10],[7],[2]]` = 10 puis 7 puis 2.
  /// `[[4,7],[2]]` = 4 et 7 ex æquo au 1er rang, puis 2.
  final List<List<int>> rangs;

  /// Nombre de partants DÉCLARÉS par le PMU (`nombreDeclaresPartants`).
  ///
  /// ⚠️ MÉTADONNÉE INFORMATIVE UNIQUEMENT. Elle est conservée parce qu'elle est
  /// factuelle, disponible sans coût réseau, et qu'un audit a établi qu'elle
  /// n'est PAS égale au nombre de groupes de `ordreArrivee` (les groupes
  /// excluent les disqualifiés). Elle n'est lue par AUCUNE fonction : en
  /// particulier, elle ne doit jamais alimenter le calcul de `nbPartants`
  /// de l'apprentissage (ia_memory_service.dart:2772) dans le cadre de L0.
  final int? declares;

  const EntreeArrivee({
    required this.courseKey,
    required this.rangs,
    this.declares,
  });

  /// Mois de rangement (YYYY-MM), déduit de la `courseKey`. `null` si la clé
  /// ne porte pas une date calendaire valide — dans ce cas l'entrée est
  /// refusée par le service : on n'invente pas de date.
  String? get mois => moisDepuisCourseKey(courseKey);

  /// Sérialisation COMPLÈTE, `courseKey` incluse (correctif 2).
  ///
  /// L'ancienne version omettait `courseKey` : une entrée exportée n'était pas
  /// réimportable. Le champ est désormais présent. Les shards mensuels n'en
  /// ont pas besoin (la clé y est la clé de la map `arrivees`), mais
  /// l'inclure est sans effet sur eux : `_decoderShard` ignore ce champ et
  /// utilise la clé de map.
  ///
  /// COMPATIBILITÉ ASCENDANTE : un ancien export sans `courseKey` reste lisible
  /// par `_entreeDepuisJson`, qui accepte alors une clé fournie par l'appelant
  /// (voir `exporterPourBackup` / `restaurerDepuisBackup`).
  Map<String, dynamic> toJson() => {
        'courseKey': courseKey,
        'rangs': rangs,
        if (declares != null) 'declares': declares,
      };

  /// Sérialisation pour un SHARD MENSUEL : `courseKey` est OMISE.
  ///
  /// Pourquoi ne pas réutiliser [toJson] : dans un shard, la `courseKey` est
  /// déjà la clé de la map `arrivees`. L'y répéter alourdirait chaque entrée
  /// d'environ 13 octets (mesuré : clé `R1C8_01012025` = 13 caractères), soit
  /// ~13 Ko par mois plein (1 008 courses) — et surtout cela CHANGERAIT les
  /// octets des shards déjà écrits, alors que la compatibilité avec les
  /// données L0 existantes est exigée. Le format des shards reste donc
  /// strictement inchangé.
  Map<String, dynamic> _toJsonShard() => {
        'rangs': rangs,
        if (declares != null) 'declares': declares,
      };

  @override
  String toString() => 'EntreeArrivee($courseKey, ${rangs.length} rang(s), '
      'declares=$declares)';

}

/// Résultat d'une écriture (simple ou groupée).
@immutable
class ResultatEcriture {
  final bool succes;
  final int nbEcrites;

  /// Entrées conservées en mémoire faute d'écriture confirmée. Jamais perdues :
  /// elles sont rejouées au prochain `persisterEnAttente()`.
  final int nbEnAttente;
  final List<String> moisEcrits;
  final List<String> moisEchoues;
  final String? erreur;

  /// Courses pour lesquelles une arrivée DIFFÉRENTE était déjà conservée.
  /// L'arrivée conservée n'a pas été remplacée ; la version reçue est gardée
  /// à part, jamais servie. Aucun arbitrage n'est fait.
  final List<String> conflits;

  const ResultatEcriture({
    required this.succes,
    this.nbEcrites = 0,
    this.nbEnAttente = 0,
    this.moisEcrits = const [],
    this.moisEchoues = const [],
    this.erreur,
    this.conflits = const [],
  });

  @override
  String toString() => 'ResultatEcriture(succes=$succes, ecrites=$nbEcrites, '
      'enAttente=$nbEnAttente, moisEcrits=${moisEcrits.length}, '
      'moisEchoues=${moisEchoues.length}'
      '${conflits.isEmpty ? '' : ', conflits=${conflits.length}'}'
      '${erreur == null ? '' : ', erreur=$erreur'})';
}

/// Rapport de réconciliation au chargement.
@immutable
class VerificationArrivees {
  final int clesPresentes;
  final int clesLues;
  final List<String> clesIllisibles;
  final int nbEntrees;

  /// Entrées INDIVIDUELLEMENT rejetées à l'intérieur d'un shard par ailleurs
  /// DÉCODABLE.
  ///
  /// ── POURQUOI CE CHAMP EXISTE (chantier 56 / É1-C, correctif F-1) ──────
  ///
  ///   `_decoderShard` rejette une entrée dans quatre cas (clé non textuelle,
  ///   valeur non map, `rangs` non exploitable, mois incohérent). Ces rejets
  ///   étaient SILENCIEUX : le shard restait décodable, donc il était compté
  ///   dans `clesLues` et n'apparaissait PAS dans `clesIllisibles`. Résultat :
  ///   une entrée d'arrivée officielle pouvait disparaître au rechargement
  ///   sans qu'aucun indicateur ne le signale.
  ///
  ///   ⚠️ CONSÉQUENCE MESURÉE (test U2) : un pronostic protégé en mémoire par
  ///      une entrée L0 présente mais à rangs vides devenait SUPPRIMABLE après
  ///      un redémarrage, parce que l'entrée avait disparu et que plus rien ne
  ///      témoignait de son existence.
  ///
  ///   Ce compteur rend le rejet VISIBLE. Il ne change AUCUN comportement de
  ///   lecture : les entrées rejetées restent rejetées, le shard reste intact
  ///   sur le disque, et aucun format n'est modifié.
  final int entreesRejetees;

  /// Motifs de rejet, dans l'ordre de rencontre. Sert au diagnostic ; n'entre
  /// PAS dans `parfaite` autrement que par `entreesRejetees`.
  final List<String> motifsRejet;

  const VerificationArrivees({
    required this.clesPresentes,
    required this.clesLues,
    required this.clesIllisibles,
    required this.nbEntrees,
    this.entreesRejetees = 0,
    this.motifsRejet = const <String>[],
  });

  /// ══ DÉFINITION VOLONTAIREMENT PLUS STRICTE QU'AVANT ═════════════════════
  ///
  ///   Avant : `clesIllisibles.isEmpty`. Un shard décodable contenant une
  ///   entrée jetée était déclaré « parfait ».
  ///
  ///   Après : un rejet d'entrée rend la vérification IMPARFAITE. C'est le sens
  ///   exigé — « une vérification absente, périmée ou non réalisée ne doit pas
  ///   être assimilée à une vérification réussie ».
  ///
  ///   ⚠️ AUCUN consommateur existant ne dépendait de l'ancienne définition
  ///      (mesuré : `VerificationArrivees` n'est lu nulle part hors de ce
  ///      fichier ; le type homonyme `VerificationArchive` de
  ///      `ia_archive_service.dart` est DISTINCT et n'est pas touché).
  bool get parfaite => clesIllisibles.isEmpty && entreesRejetees == 0;

  @override
  String toString() => 'VerificationArrivees(presentes=$clesPresentes, '
      'lues=$clesLues, illisibles=${clesIllisibles.length}, '
      'entrees=$nbEntrees, '
      '${entreesRejetees > 0 ? "REJETEES=$entreesRejetees " : ""}'
      '${motifsRejet.isEmpty ? "" : "motifs=$motifsRejet "}'
      'parfaite=$parfaite)';
}

/// Résultat d'une restauration depuis une sauvegarde.
@immutable
class ResultatRestaurationArrivees {
  final bool succes;
  final int shardsLus;
  final int shardsIllisibles;
  final int entreesAjoutees;

  /// Courses déjà présentes localement avec une arrivée **IDENTIQUE**.
  /// Ce sont de vrais doublons : rien à faire, rien à signaler.
  final int entreesDejaPresentes;

  /// Courses déjà présentes localement avec une arrivée **DIFFÉRENTE**
  /// (correctif 1). Les `courseKey` sont listés explicitement.
  ///
  /// ⚠️ AUCUNE résolution automatique : l'arrivée LOCALE est conservée, celle
  /// de la sauvegarde n'est ni écrite, ni fusionnée, ni supprimée. Le conflit
  /// est SIGNALÉ, pas tranché. Une arrivée officielle est un fait : la
  /// remplacer silencieusement serait réécrire l'histoire, et la remplacer
  /// automatiquement par la sauvegarde serait tout aussi arbitraire.
  final List<String> conflits;

  final int moisNonEcrits;
  final String? erreur;

  const ResultatRestaurationArrivees({
    required this.succes,
    this.shardsLus = 0,
    this.shardsIllisibles = 0,
    this.entreesAjoutees = 0,
    this.entreesDejaPresentes = 0,
    this.conflits = const [],
    this.moisNonEcrits = 0,
    this.erreur,
  });

  factory ResultatRestaurationArrivees.echec(String erreur) =>
      ResultatRestaurationArrivees(succes: false, erreur: erreur);

  /// `true` si au moins une divergence a été détectée.
  bool get aDesConflits => conflits.isNotEmpty;

  @override
  String toString() => 'ResultatRestaurationArrivees(succes=$succes, '
      'shardsLus=$shardsLus, illisibles=$shardsIllisibles, '
      'ajoutees=$entreesAjoutees, doublons=$entreesDejaPresentes, '
      'conflits=${conflits.length}, moisNonEcrits=$moisNonEcrits'
      '${erreur == null ? '' : ', erreur=$erreur'})';
}

// ─── Helpers de date (publics, testables) ───────────────────────────────────

/// Extrait le mois `YYYY-MM` d'une `courseKey`. `null` si non déterminable.
///
/// S'appuie sur `dateDepuisCourseKey`, qui refuse toute date calendaire
/// invalide. Aucune date de remplacement n'est jamais fabriquée.
String? moisDepuisCourseKey(String courseKey) {
  final iso = dateDepuisCourseKey(courseKey);
  if (iso == null || iso.length < 7) return null;
  return iso.substring(0, 7);
}

/// Clé de stockage mensuelle : `arrivee_officielle_complete_v1_YYYY-MM`.
String cleStockageMois(String mois) => '$kArriveeStoragePrefix$mois';

/// `true` si `cle` est une clé mensuelle de ce stockage, et retourne le mois.
/// Renvoie `null` si le suffixe n'a pas la forme stricte `YYYY-MM`.
String? moisDepuisCleStockage(String cle) {
  if (!cle.startsWith(kArriveeStoragePrefix)) return null;
  final mois = cle.substring(kArriveeStoragePrefix.length);
  if (mois.length != 7 || mois[4] != '-') return null;
  final annee = mois.substring(0, 4);
  final m = mois.substring(5, 7);
  if (int.tryParse(annee) == null || int.tryParse(m) == null) return null;
  final mi = int.parse(m);
  if (mi < 1 || mi > 12) return null;
  return mois;
}

/// Contrôle du statut PMU. Seul `ARRIVEE_DEFINITIVE_COMPLETE` est accepté.
///
/// `isArriveeDefinitive` et `arriveeDefinitive` sont vérifiés S'ILS SONT
/// PRÉSENTS : un drapeau explicitement `false` fait refuser l'arrivée, même si
/// le statut porte le bon libellé. Absents, ils ne bloquent pas : c'est le
/// statut qui fait foi (comportement observé sur l'API réelle, où les deux
/// drapeaux valent `true` sur cet état).
bool estArriveeDefinitiveComplete({
  required String? statut,
  bool? isArriveeDefinitive,
  bool? arriveeDefinitive,
}) {
  if (statut != kStatutArriveeDefinitiveComplete) return false;
  if (isArriveeDefinitive == false) return false;
  if (arriveeDefinitive == false) return false;
  return true;
}

// ─── Service ────────────────────────────────────────────────────────────────

class ArriveeOfficielleService {
  static final ArriveeOfficielleService _instance =
      ArriveeOfficielleService._();
  static ArriveeOfficielleService get instance => _instance;
  ArriveeOfficielleService._();

  /// Shards décodés en mémoire : mois (YYYY-MM) → (courseKey → entrée).
  final Map<String, Map<String, EntreeArrivee>> _shards = {};

  /// Entrées dont l'écriture n'a PAS été confirmée. Aucune limite, aucun
  /// abandon : elles sont rejouées tant qu'elles ne sont pas écrites.
  ///
  /// Miroir EN MÉMOIRE de la clé [kArriveePendingKey]. Toute mutation passe par
  /// `_persisterFile()`, qui écrit d'abord sur le stockage : la file survit donc
  /// à un redémarrage (correctif 2).
  final Map<String, EntreeArrivee> _enAttente = {};

  // ★ É10 renforcée / PC-01 (NA-05, E10-13) — préservation.
  //
  //   `_rejetees`     : entrées présentes sur le stockage mais non servies
  //                     (rangs inexploitables, mois incohérent…). Leur texte
  //                     d'origine est conservé et réécrit tel quel.
  //   `_moisProteges` : mois dont le contenu entier est illisible (format
  //                     plus récent, corruption). Aucune écriture ne les
  //                     remplace ; les entrées nouvelles restent en file.
  final Map<String, Map<String, String>> _rejetees = {};
  final Map<String, String> _moisProteges = {};

  // ★ PC-01 (contrôle résiduel LR-09, LR-10, LR-18) — file d'attente.
  //   `_fileIncomprise` : éléments de la file non compris, recopiés tels
  //                       quels à chaque réécriture.
  //   `_fileIllisible`  : la file entière est illisible ; elle n'est jamais
  //                       réécrite ni supprimée. Les mois sont alors écrits
  //                       sans passer par la file.
  final List<String> _fileIncomprise = <String>[];
  bool _fileIllisible = false;

  /// Éléments de la file conservés sans être compris.
  int get nbElementsFileNonCompris => _fileIncomprise.length;

  /// `true` si la file présente sur le stockage n'a pas pu être lue.
  bool get fileAttenteIllisible => _fileIllisible;

  static const String _kNoteFileIllisible =
      'file d\'attente illisible, conservée intacte (non réécrite)';

  // ★ PC-01, arbitrage du 12/12/2026 — versions divergentes.
  //   Une arrivée différente de celle déjà conservée (restauration, nouvelle
  //   récupération, file d'attente) n'est ni servie ni perdue : elle est
  //   gardée ici, à part. Aucun lecteur d'arrivée ne consulte ce conteneur.
  final ConservationDivergences _divergences =
      ConservationDivergences(kArriveeDivergencesKey);

  /// Versions divergentes conservées. Diagnostic uniquement.
  List<VersionDivergente> get versionsDivergentes => _divergences.versions;
  int get nbVersionsDivergentes => _divergences.nb;

  Future<IssueConservation> _conserverDivergence(
    EntreeArrivee e, {
    required String provenance,
    required String motif,
    String? texteBrut,
  }) =>
      _divergences.conserver(
        cleOrigine: e.courseKey,
        provenance: provenance,
        motif: motif,
        texteBrut: texteBrut ?? jsonEncode(e._toJsonShard()),
        signature: 'rangs:${jsonEncode(e.rangs)}',
      );

  /// Nombre d'entrées conservées sur le stockage sans être servies.
  int get nbEntreesRejeteesConservees =>
      _rejetees.values.fold(0, (s, m) => s + m.length);

  /// Mois illisibles, protégés contre tout écrasement.
  Map<String, String> get moisProteges =>
      Map<String, String>.unmodifiable(_moisProteges);

  /// État public, en lecture seule, pour l'audit et les écrans de diagnostic.
  String? derniereErreur;
  bool dernierEcritureConfirmee = true;

  /// Chaîne d'écriture sérialisée : deux écritures ne peuvent pas s'entrelacer
  /// et produire un shard partiel.
  Future<void> _chaineEcriture = Future<void>.value();

  bool _charge = false;
  Future<void>? _chargementEnCours;

  /// Le rejeu de la file n'est tenté qu'UNE fois par processus (correctif L1).
  /// Évite qu'un appel répété de `charger()` rejoue la file en boucle.
  bool _rejeuFileEffectue = false;

  // ── Lecture d'état ────────────────────────────────────────────────────────

  bool get estCharge => _charge;

  int get nbEntrees =>
      _shards.values.fold(0, (s, m) => s + m.length);

  /// Entrées en attente d'écriture confirmée (0 = tout est écrit).
  ///
  /// Persistées dans [kArriveePendingKey] : elles survivent à un redémarrage
  /// (correctif 2). Cette valeur est le miroir mémoire de cette clé.
  int get nbEnAttente => _enAttente.length;

  /// Clés des entrées en attente, triées. Utile au diagnostic et aux tests.
  List<String> get clesEnAttente => _enAttente.keys.toList()..sort();

  /// Réconcilie la file d'attente avec les clés RÉELLEMENT présentes sur le
  /// stockage.
  ///
  /// C'est le SEUL contrôle indépendant du cache Dart : `getKeys()` interroge
  /// le magasin natif, tandis que `getString()` relit le cache optimiste. Cette
  /// méthode ne prouve pas la durabilité d'une écriture (voir la limite
  /// `apply()` documentée en tête de fichier) : elle compte les clés de shard
  /// présentes et signale un éventuel décalage.
  Future<VerificationArrivees> reconcilierAvecLeStockage() async {
    final prefs = await SharedPreferences.getInstance();
    final cles = await enumererClesSurStockage();
    var lues = 0;
    final illisibles = <String>[];
    final rejets = <String>[];
    for (final cle in cles) {
      final mois = moisDepuisCleStockage(cle);
      if (mois == null) {
        illisibles.add(cle);
        continue;
      }
      final bruts = <String, String>{};
      final shard = _decoderShard(prefs.getString(cle), mois,
          rejets: rejets, brutsRejetes: bruts);
      if (shard == null) {
        illisibles.add(cle);
        // ★ PC-01 (NA-05) : illisible ne veut pas dire vide.
        _moisProteges[mois] = 'contenu indécodable ou de format plus récent';
      } else {
        _shards[mois] = shard;
        _moisProteges.remove(mois);
        if (bruts.isEmpty) {
          _rejetees.remove(mois);
        } else {
          _rejetees[mois] = bruts;
        }
        lues++;
      }
    }
    final v = VerificationArrivees(
      clesPresentes: cles.length,
      clesLues: lues,
      clesIllisibles: illisibles,
      nbEntrees: nbEntrees,
      entreesRejetees: rejets.length,
      motifsRejet: List<String>.unmodifiable(rejets),
    );
    derniereVerification = v;
    return v;
  }

  /// Mois connus en mémoire, triés.
  List<String> get moisConnus => _shards.keys.toList()..sort();

  /// ★ G.58 — LES CLÉS DE COURSE D'UN MOIS CHARGÉ, EN LECTURE SEULE.
  ///
  /// ── POURQUOI CET ACCESSUS ET PAS UNE LECTURE DU STOCKAGE ─────────────────
  /// Le rattrapage de démarrage (module `rattrapage_declenchement_recalibration
  /// .dart`) doit relire les résultats officiels DÉJÀ PERSISTÉS pour les
  /// signaler au gestionnaire : sans cela, un résultat confirmé avant
  /// l'installation de l'écouteur — ou une interruption survenue entre
  /// l'écriture et la notification — ne déclencherait jamais rien.
  ///
  /// Or le format de stockage d'un shard (`arrivees` → `rangs`) appartient à CE
  /// service. Faire décoder ce format par le rattrapage créerait une SECONDE
  /// connaissance du même format : deux lectures concurrentes du même disque,
  /// donc deux vérités possibles. L'énumération est donc publiée ICI, là où le
  /// format est connu.
  ///
  /// ⚠️ LECTURE SEULE, et stricte : elle ne rend QUE des clés dont le service
  ///    tient l'arrivée pour établie (présentes dans un shard chargé). La FILE
  ///    D'ATTENTE n'est PAS énumérée : une entrée en file n'est pas un résultat
  ///    confirmé (voir `kArriveePendingKey`) — la faire déclencher serait
  ///    exactement le déclenchement prématuré à éviter.
  /// ⚠️ Elle ne modifie rien, n'écrit rien, ne déclenche aucun chargement :
  ///    un mois non chargé rend une liste vide, jamais une lecture implicite.
  List<String> clesDuMois(String mois) {
    final Map<String, EntreeArrivee>? shard = _shards[mois];
    if (shard == null) return const <String>[];
    return shard.keys.toList()..sort();
  }

  // ── Chargement ────────────────────────────────────────────────────────────

  /// Charge tous les shards mensuels. Idempotent, absorbe ses erreurs.
  /// Ne lève jamais : une panne de stockage ne doit pas bloquer l'application.
  Future<void> charger() {
    if (_charge) return Future<void>.value();
    final enCours = _chargementEnCours;
    if (enCours != null) return enCours;
    final future = _chargerInterne();
    _chargementEnCours = future;
    return future;
  }

  Future<void> _chargerInterne() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await _divergences.charger();
      final cles = await enumererClesSurStockage();
      var lues = 0;
      final illisibles = <String>[];
      // ★ CORRECTIF F-1 : les rejets D'ENTRÉE sont désormais comptés, pas
      //   seulement les shards entièrement illisibles.
      final rejets = <String>[];

      for (final cle in cles) {
        final mois = moisDepuisCleStockage(cle);
        if (mois == null) {
          illisibles.add(cle);
          continue;
        }
        final bruts = <String, String>{};
        final shard = _decoderShard(prefs.getString(cle), mois,
            rejets: rejets, brutsRejetes: bruts);
        if (shard == null) {
          illisibles.add(cle);
          // ★ PC-01 (NA-05) : illisible ne veut pas dire vide.
          _moisProteges[mois] = 'contenu indécodable ou de format plus récent';
        } else {
          _shards[mois] = shard;
          _moisProteges.remove(mois);
          if (bruts.isEmpty) {
            _rejetees.remove(mois);
          } else {
            _rejetees[mois] = bruts;
          }
          lues++;
        }
      }

      derniereVerification = VerificationArrivees(
        clesPresentes: cles.length,
        clesLues: lues,
        clesIllisibles: illisibles,
        nbEntrees: nbEntrees,
        entreesRejetees: rejets.length,
        motifsRejet: List<String>.unmodifiable(rejets),
      );

      if (kDebugMode && rejets.isNotEmpty) {
        debugPrint('[ArriveeOfficielle] ⚠️ ${rejets.length} entrée(s) '
            'REJETÉE(S) au décodage — la vérification est IMPARFAITE : '
            '${rejets.join(' | ')}');
      }

      if (kDebugMode && illisibles.isNotEmpty) {
        debugPrint('[ArriveeOfficielle] ⚠️ ${illisibles.length} shard(s) '
            'illisible(s), conservés intacts : ${illisibles.join(', ')}');
      }

      // ── FILE D'ATTENTE DURABLE (correctif 2) ───────────────────────────────
      // Rechargée APRÈS les shards : une entrée déjà présente dans un shard
      // confirmé ne doit pas revenir dans la file (elle y aurait été laissée
      // par un arrêt brutal entre l'étape 2 et l'étape 3 de l'ordre d'écriture).
      // Ce filtrage rend le rejeu IDEMPOTENT.
      final fileBrute = prefs.getString(kArriveePendingKey);
      if (fileBrute != null && fileBrute.isNotEmpty) {
        final incompris = <String>[];
        final decodees = _decoderFile(fileBrute, incompris: incompris);
        if (decodees == null) {
          // File illisible : elle est CONSERVÉE INTACTE sur le disque, jamais
          // écrasée ni supprimée. On ne devine pas son contenu.
          _fileIllisible = true;
          derniereErreur = 'file d\'attente illisible, conservée intacte';
          if (kDebugMode) {
            debugPrint('[ArriveeOfficielle] ⚠️ File d\'attente illisible, '
                'conservée intacte sur le disque ($kArriveePendingKey)');
          }
        } else {
          _fileIncomprise
            ..clear()
            ..addAll(incompris);
          if (incompris.isNotEmpty) {
            derniereErreur = 'file d\'attente : ${incompris.length} '
                'élément(s) non compris, conservés';
          }
          var reprises = 0;
          for (final e in decodees.values) {
            final mois = e.mois;
            if (mois == null) continue;
            // Déjà écrite dans un shard confirmé → rien à rejouer. Si la
            // version en file en diffère, elle est conservée à part au lieu
            // d'être abandonnée.
            final dansLeMois = _shards[mois]?[e.courseKey];
            if (dansLeMois != null) {
              if (!memeArrivee(dansLeMois.rangs, e.rangs)) {
                final issue = await _conserverDivergence(e,
                    provenance: 'file d\'attente',
                    motif: 'arrivée en file différente de l\'arrivée '
                        'conservée (conflit non arbitré)');
                // Conservation impossible : l'entrée reste en file plutôt
                // que d'être perdue. Elle n'est pas servie (le mois prime).
                if (issue == IssueConservation.echec) {
                  _enAttente[e.courseKey] = e;
                }
              }
              continue;
            }
            _enAttente[e.courseKey] = e;
            reprises++;
          }
          if (kDebugMode && reprises > 0) {
            debugPrint('[ArriveeOfficielle] ♻️ $reprises entrée(s) en attente '
                'reprise(s) après redémarrage');
          }
        }
      }
    } catch (e) {
      // Aucun shard n'est détruit : l'état en mémoire reste ce qu'il était.
      derniereErreur = 'charger() : $e';
      if (kDebugMode) {
        debugPrint('[ArriveeOfficielle] charger() échec absorbé : $e');
      }
    } finally {
      _charge = true;
      _chargementEnCours = null;
    }

    // ── REJEU IDEMPOTENT DE LA FILE (L1) ────────────────────────────────────
    // UN SEUL point d'initialisation : ce `finally` de chargement. Aucun autre
    // chemin n'appelle `persisterEnAttente()` automatiquement.
    //
    // Hors du `try` principal, dans son propre `catch` : un échec du rejeu ne
    // doit jamais faire passer `charger()` pour en échec, ni empêcher
    // l'application de démarrer.
    //
    // `_rejeuFileEffectue` garantit une tentative PAR PROCESSUS : une file qui
    // échoue reste en place et n'est pas rejouée en boucle à chaque appel.
    if (!_rejeuFileEffectue && _enAttente.isNotEmpty) {
      _rejeuFileEffectue = true;
      try {
        final rejeu = await persisterEnAttente();
        if (kDebugMode && rejeu.nbEcrites > 0) {
          debugPrint('[ArriveeOfficielle] ♻️ Rejeu : ${rejeu.nbEcrites} entrée(s) '
              'écrite(s) dans leur shard mensuel');
        }
      } catch (e) {
        derniereErreur = 'rejeu file : $e';
        if (kDebugMode) {
          debugPrint('[ArriveeOfficielle] Rejeu file échec absorbé : $e');
        }
      }
    }
  }

  VerificationArrivees? derniereVerification;

  /// Énumère le stockage : découverte DYNAMIQUE des clés mensuelles.
  /// Indépendant de l'état de chargement — sert aux sauvegardes, aux
  /// restaurations et à un éventuel effacement explicite.
  Future<List<String>> enumererClesSurStockage() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs
        .getKeys()
        .where((k) => k.startsWith(kArriveeStoragePrefix))
        .toList()
      ..sort();
  }

  // ── Lecture d'une arrivée ─────────────────────────────────────────────────

  /// Retourne l'arrivée complète d'une course, ou `null` si elle n'est pas
  /// stockée. Retourne une COPIE PROFONDE : aucun appelant ne peut altérer
  /// l'état interne, ni par mutation de groupe, ni par ajout de rang.
  List<List<int>>? arrivee(String courseKey) {
    final mois = moisDepuisCourseKey(courseKey);
    if (mois == null) return null;
    final e = _shards[mois]?[courseKey] ?? _enAttente[courseKey];
    if (e == null) return null;
    return _copie(e.rangs);
  }

  /// Nombre de partants DÉCLARÉS, tel que stocké. Métadonnée informative.
  int? declares(String courseKey) {
    final mois = moisDepuisCourseKey(courseKey);
    if (mois == null) return null;
    return (_shards[mois]?[courseKey] ?? _enAttente[courseKey])?.declares;
  }

  /// `true` si une arrivée est stockée pour cette course.
  bool contient(String courseKey) => arrivee(courseKey) != null;

  static List<List<int>> _copie(List<List<int>> src) =>
      src.map((g) => List<int>.unmodifiable(g)).toList(growable: false);

  // ── Lecture DIRECTE du JSON PMU ───────────────────────────────────────────

  /// Construit une entrée depuis l'objet COURSE de `/programme/{DDMMYYYY}`.
  ///
  /// C'est le chemin de lecture DIRECTE exigé : `ordreArrivee` est lu tel quel,
  /// en `List<List<int>>`. Aucun passage par `rangParNumero`, aucune
  /// reconstruction par addition de groupes, aucun aplatissement.
  ///
  /// Retourne `null` — et n'invente rien — si :
  ///   • le statut n'est pas `ARRIVEE_DEFINITIVE_COMPLETE` ;
  ///   • `ordreArrivee` est absent, vide, ou n'est pas une liste de listes ;
  ///   • un rang contient un numéro qui n'est pas un entier > 0 ;
  ///   • un rang est vide ;
  ///   • la date de la course n'est pas lisible dans `courseKey`.
  static EntreeArrivee? depuisJsonCourse(
    Map<String, dynamic> course, {
    required String courseKey,
  }) {
    if (!estArriveeDefinitiveComplete(
      statut: course['statut'] as String?,
      isArriveeDefinitive: course['isArriveeDefinitive'] as bool?,
      arriveeDefinitive: course['arriveeDefinitive'] as bool?,
    )) {
      return null;
    }

    final rangs = lireOrdreArrivee(course['ordreArrivee']);
    if (rangs == null) return null;

    if (moisDepuisCourseKey(courseKey) == null) return null;

    final declaresBrut = course['nombreDeclaresPartants'];
    final declares = declaresBrut is int && declaresBrut > 0
        ? declaresBrut
        : (declaresBrut is num && declaresBrut > 0
            ? declaresBrut.toInt()
            : null);

    return EntreeArrivee(
      courseKey: courseKey,
      rangs: rangs,
      declares: declares,
    );
  }

  /// Convertit un `ordreArrivee` brut en `List<List<int>>`, en CONSERVANT les
  /// groupes d'ex æquo. Retourne `null` si la structure n'est pas exploitable.
  ///
  /// Aucune tolérance silencieuse : un seul groupe invalide fait refuser
  /// l'arrivée entière. Mieux vaut ne rien stocker que stocker une arrivée
  /// partielle qui serait ensuite présentée comme complète.
  static List<List<int>>? lireOrdreArrivee(Object? brut) {
    if (brut is! List || brut.isEmpty) return null;
    final out = <List<int>>[];
    for (final g in brut) {
      if (g is! List || g.isEmpty) return null;
      final groupe = <int>[];
      for (final n in g) {
        if (n is int && n > 0) {
          groupe.add(n);
        } else if (n is double) {
          // Entier exact uniquement ; un non-fini ne lève plus d'exception
          // (elle rendait le mois entier illisible).
          final int? v = entierIdentiteStrict(n);
          if (v == null || v <= 0) return null;
          groupe.add(v);
        } else {
          return null;
        }
      }
      out.add(List<int>.unmodifiable(groupe));
    }
    return List<List<int>>.unmodifiable(out);
  }

  // ── Écriture ──────────────────────────────────────────────────────────────

  /// Écriture GROUPÉE : une seule écriture par mois concerné.
  ///
  /// C'est la garantie de coût : 62 courses d'une même journée en décembre
  /// coûtent UNE écriture de ~16 Ko, pas 62 écritures de 16 Ko.
  ///
  /// ORDRE D'ÉCRITURE (correctif 2) — imposé par `_executerAvecFile` :
  ///   1. les entrées sont d'abord AJOUTÉES à la file durable et celle-ci est
  ///      écrite sur le stockage ;
  ///   2. les shards mensuels sont écrits ;
  ///   3. les entrées confirmées sont RETIRÉES de la file, qui est réécrite.
  /// Un arrêt brutal entre 1 et 3 laisse une file non vide : la donnée est
  /// reprise au démarrage, et le rejeu est idempotent.
  ///
  /// Fiabilité : si l'écriture d'un mois échoue (exception OU retour `false`),
  /// les entrées de ce mois restent dans la file — rien n'est perdu, rien
  /// n'est déclaré écrit à tort. `resultat.succes` vaut `false` et
  /// `moisEchoues` nomme le mois.
  Future<ResultatEcriture> enregistrerGroupe(
    List<EntreeArrivee> entrees,
  ) async {
    if (entrees.isEmpty) {
      return const ResultatEcriture(succes: true);
    }

    final parMois = <String, Map<String, EntreeArrivee>>{};
    for (final e in entrees) {
      final mois = e.mois;
      if (mois == null) {
        // Refus explicite : aucune date n'est inventée. On ne perd pas
        // l'information silencieusement pour autant : l'appelant est prévenu.
        return ResultatEcriture(
          succes: false,
          nbEnAttente: _enAttente.length,
          erreur: 'courseKey sans date calendaire exploitable : ${e.courseKey}',
        );
      }
      parMois.putIfAbsent(mois, () => {})[e.courseKey] = e;
    }

    return _serialiser(() async {
      final moisEcrits = <String>[];
      final moisEchoues = <String>[];
      final erreurs = <String>[];
      var ecrites = 0;

      // ★ Arbitrage du 12/12/2026 — UNE ARRIVÉE CONSERVÉE N'EST JAMAIS
      //   REMPLACÉE PAR UNE AUTRE. Mesuré avant correction : une seconde
      //   écriture divergente prenait la place de la première, sans trace.
      //   Désormais l'arrivée conservée reste seule servie, la version reçue
      //   est gardée à part, et le conflit est nommé. Rien n'est tranché.
      final conflits = <String>[];
      var fileAllegee = false;
      for (final mois in parMois.keys.toList()) {
        final groupe = parMois[mois]!;
        for (final k in groupe.keys.toList()) {
          final existante = _shards[mois]?[k] ?? _enAttente[k];
          if (existante == null ||
              memeArrivee(existante.rangs, groupe[k]!.rangs)) {
            continue;
          }
          final refusee = groupe.remove(k)!;
          conflits.add(k);
          final issue = await _conserverDivergence(refusee,
              provenance: 'récupération',
              motif: 'arrivée différente de l\'arrivée conservée '
                  '(conflit non arbitré)');
          if (issue == IssueConservation.echec) {
            erreurs.add('$k : version divergente NON conservée');
          } else if (identical(_enAttente[k], refusee)) {
            // Venue de la file et désormais conservée à part : elle quitte
            // la file (ni doublon, ni rejeu sans fin).
            _enAttente.remove(k);
            fileAllegee = true;
          }
        }
        if (groupe.isEmpty) parMois.remove(mois);
      }
      if (parMois.isEmpty) {
        if (fileAllegee) await _persisterFile(_enAttente, erreurs);
        return ResultatEcriture(
          succes: erreurs.isEmpty,
          nbEnAttente: _enAttente.length,
          conflits: conflits,
          erreur: erreurs.isEmpty ? null : erreurs.join(' | '),
        );
      }

      // ── ÉTAPE 1 : file d'attente AVANT toute écriture de shard ─────────────
      // Si cette étape échoue, on n'écrit AUCUN shard : mieux vaut ne rien
      // écrire que d'écrire sans file de secours. Les entrées restent en
      // mémoire et l'appelant est prévenu.
      final aMettreEnFile = <String, EntreeArrivee>{
        ..._enAttente,
        for (final m in parMois.keys) ...parMois[m]!,
      };
      final fileOk = await _persisterFile(aMettreEnFile, erreurs);
      _enAttente
        ..clear()
        ..addAll(aMettreEnFile);

      if (!fileOk) {
        // Aucun shard écrit. Rien n'est PERDU dans ce processus : les entrées
        // sont dans `_enAttente` et visibles. Mais la file n'est pas durable.
        dernierEcritureConfirmee = false;
        derniereErreur = erreurs.isEmpty ? null : erreurs.join(' | ');
        return ResultatEcriture(
          succes: false,
          nbEcrites: 0,
          nbEnAttente: _enAttente.length,
          moisEcrits: const [],
          moisEchoues: parMois.keys.toList(),
          conflits: conflits,
          erreur: 'file d\'attente non écrite — aucun shard écrit : '
              '${erreurs.join(' | ')}',
        );
      }

      // ── ÉTAPE 2 : shards mensuels ─────────────────────────────────────────
      for (final mois in parMois.keys) {
        final aEcrire = <String, EntreeArrivee>{
          for (final e in _enAttente.values)
            if (e.mois == mois) e.courseKey: e,
        };

        final ok = await _ecrireMois(mois, aEcrire, erreurs);
        if (ok) {
          moisEcrits.add(mois);
          ecrites += parMois[mois]!.length;
          for (final k in aEcrire.keys) {
            _enAttente.remove(k);
          }
        } else {
          moisEchoues.add(mois);
          // Les entrées RESTENT dans la file : rien n'est perdu.
        }
      }

      // ── ÉTAPE 3 : nettoyage de la file, EN DERNIER ────────────────────────
      // Une entrée ne quitte la file qu'une fois son shard confirmé. Si ce
      // nettoyage échoue, la file reste « trop pleine » : le rejeu étant
      // idempotent, c'est sans conséquence — jamais l'inverse.
      final fileFinaleOk = await _persisterFile(_enAttente, erreurs);
      if (!fileFinaleOk && moisEchoues.isEmpty) {
        // Tout est écrit, seule la trace de file est en retard. On le dit
        // sans transformer cela en échec d'écriture des arrivées.
        erreurs.add('file d\'attente non nettoyée (données déjà écrites)');
      }

      dernierEcritureConfirmee = moisEchoues.isEmpty;
      derniereErreur = erreurs.isEmpty ? null : erreurs.join(' | ');

      // ═══════════════════════════════════════════════════════════════════════
      //  ★ G.52 — PUBLICATION DU FAIT ÉTABLI : « résultat officiel PERSISTÉ »
      //
      //  ── POURQUOI ICI, ET NULLE PART AILLEURS ──────────────────────────────
      //
      //  L'étape 2 vient de confirmer, mois par mois, que le shard a été ÉCRIT
      //  (`moisEcrits.add(mois)` a été exécuté, `ecrites` a été incrémenté). Un
      //  mois qui a échoué reste dans `moisEchoues` et n'est PAS publié : on ne
      //  publie jamais « en attente », « en mémoire » ou « prévu » — seulement
      //  ce que le disque a confirmé.
      //
      //  ── CE QUE CETTE PUBLICATION NE FAIT PAS ─────────────────────────────
      //
      //    · elle ne décide RIEN : elle annonce un fait à qui écoute ;
      //    · elle n'importe AUCUN module mathématique et n'exécute AUCUN calcul ;
      //    · elle ne rend pas le résultat dépendant de l'abonné : la fonction
      //      appelée ne lève jamais et ne rend aucune Future. Le `ResultatEcriture`
      //      rendu ci-dessous est EXACTEMENT celui d'avant ce raccordement.
      //
      //  ⚠️ Elle n'est exécutée qu'APRÈS la confirmation (étape 2) et AVANT le
      //     retour. Une entrée restée dans la file (mois en échec) n'est jamais
      //     publiée ici.
      // ═══════════════════════════════════════════════════════════════════════
      for (final String mois in moisEcrits) {
        final Map<String, EntreeArrivee>? publiables = parMois[mois];
        if (publiables == null) continue;
        for (final String cle in publiables.keys) {
          publierResultatOfficielPersiste(
            mois: mois,
            courseKey: cle,
            source: 'L0',
          );
        }
      }

      return ResultatEcriture(
        succes: moisEchoues.isEmpty,
        nbEcrites: ecrites,
        nbEnAttente: _enAttente.length,
        moisEcrits: moisEcrits,
        moisEchoues: moisEchoues,
        conflits: conflits,
        erreur: erreurs.isEmpty ? null : erreurs.join(' | '),
      );
    });
  }

  /// Écriture d'une entrée unique. Délègue au chemin groupé : un seul code
  /// d'écriture existe, donc un seul comportement à prouver.
  Future<ResultatEcriture> enregistrer(EntreeArrivee entree) =>
      enregistrerGroupe([entree]);

  /// Rejoue les entrées en attente. À appeler après un échec de stockage.
  Future<ResultatEcriture> persisterEnAttente() async {
    if (_enAttente.isEmpty) {
      return const ResultatEcriture(succes: true);
    }
    final aRejouer = _enAttente.values.toList(growable: false);
    return enregistrerGroupe(aRejouer);
  }

  /// Écrit la FILE D'ATTENTE sur le stockage. Retourne `true` si le stockage a
  /// confirmé l'écriture.
  ///
  /// ⚠️ MÊME LIMITE QUE POUR LES SHARDS : `setString` peut rendre `true` avant
  /// le flush disque (`apply()`). Ce `true` signifie « canal accepté », pas
  /// « durable sur le fichier ». La relecture qui suit est un garde de
  /// COHÉRENCE (elle attrape un store qui altère la valeur), jamais une
  /// preuve de durabilité.
  Future<bool> _persisterFile(
    Map<String, EntreeArrivee> contenu,
    List<String> erreurs,
  ) async {
    // ★ PC-01 (LR-09) : une file illisible n'est ni réécrite ni supprimée.
    if (_fileIllisible) {
      if (!erreurs.contains(_kNoteFileIllisible)) {
        erreurs.add(_kNoteFileIllisible);
      }
      return true;
    }
    final prefs = await SharedPreferences.getInstance();
    final String? b64 = _encoderFile(contenu);
    if (b64 == null) {
      erreurs.add('file d\'attente : encodage impossible');
      return false;
    }

    try {
      // File vide → on SUPPRIME la clé plutôt que d'écrire « vide » : aucune
      // clé résiduelle ne peut être confondue avec une file en attente.
      // ★ PC-01 (LR-10) : elle n'est vide que si elle ne porte plus AUCUN
      //   élément, compris ou non.
      if (contenu.isEmpty && _fileIncomprise.isEmpty) {
        if (prefs.getKeys().contains(kArriveePendingKey)) {
          final ok = await prefs.remove(kArriveePendingKey);
          if (!ok) {
            erreurs.add('file d\'attente : remove a retourné false');
            return false;
          }
        }
        return true;
      }

      final ok = await prefs.setString(kArriveePendingKey, b64);
      if (!ok) {
        erreurs.add('file d\'attente : setString a retourné false');
        return false; // ← garde le plus fort : intercepte AVANT la relecture
      }
      final relu = prefs.getString(kArriveePendingKey);
      if (relu == null || relu.isEmpty) {
        erreurs.add('file d\'attente : écriture non relisible');
        return false;
      }
      if (relu != b64) {
        erreurs.add('file d\'attente : contenu relu différent de l\'écrit');
        return false;
      }
      if (_fileIncomprise.isNotEmpty) {
        final note = 'file d\'attente : ${_fileIncomprise.length} '
            'élément(s) non compris, conservés';
        if (!erreurs.contains(note)) erreurs.add(note);
      }
      return true;
    } catch (e) {
      erreurs.add('file d\'attente : $e');
      return false;
    }
  }

  /// Sérialise la file d'attente (base64+gzip, comme les shards).
  ///
  /// Texte identique à `jsonEncode({'v': …, 'arrivees': […]})` quand la file
  /// ne porte aucun élément non compris ; sinon leurs textes d'origine suivent.
  String? _encoderFile(Map<String, EntreeArrivee> contenu) {
    try {
      final cles = contenu.keys.toList()..sort();
      final sb = StringBuffer('{"v":$kArriveePendingVersion,"arrivees":[');
      var premier = true;
      for (final k in cles) {
        if (!premier) sb.write(',');
        premier = false;
        sb.write(jsonEncode(contenu[k]!.toJson()));
      }
      for (final t in _fileIncomprise) {
        if (!premier) sb.write(',');
        premier = false;
        sb.write(t);
      }
      sb.write(']}');
      return base64Encode(gzip.encode(utf8.encode(sb.toString())));
    } catch (e) {
      derniereErreur = 'encodage file : $e';
      return null;
    }
  }

  /// Défaut visible sur le TEXTE d'une arrivée, avant décodage : un champ
  /// porté deux fois (le décodeur ne garderait que le dernier) ou un numéro
  /// d'arrivée altéré (`3.0000000000000001` est arrondi à 3 en silence).
  static String? _defautTexteArrivee(String texte) {
    final champs = membresObjetJson(texte);
    if (champs == null) return null;
    final vus = <String>{};
    for (final c in champs) {
      if (!vus.add(c.cle)) {
        return 'champ « ${c.cle} » porté plusieurs fois';
      }
      if (c.cle == 'rangs' && nombreAltereDansTexte(c.texte)) {
        return 'rangs : numéro altéré avant décodage';
      }
    }
    return null;
  }

  /// Décode la file d'attente. `null` si illisible.
  ///
  /// COMPATIBILITÉ : accepte la forme LISTE (`{'v':1,'arrivees':[ {...} ]}`) —
  /// celle écrite par cette version, seule à porter `courseKey`.
  ///
  /// ★ PC-01 (LR-10) : un élément non compris n'est pas rejouable, mais son
  ///   texte est rendu dans [incompris] pour être réécrit tel quel. Deux
  ///   éléments de même course et de contenus différents sont tous deux non
  ///   compris : aucun n'est choisi.
  Map<String, EntreeArrivee>? _decoderFile(String b64,
      {List<String>? incompris}) {
    if (b64.isEmpty) return null;
    try {
      final jsonStr = utf8.decode(gzip.decode(base64Decode(b64)));
      final j = json.decode(jsonStr);
      if (j is! Map) return null;

      final version = j['v'];
      // ★★ CONTRÔLE INDÉPENDANT 25/12/2026 — CONSTAT A05, occurrence équivalente.
      //    `version.toInt() > kArriveePendingVersion` laissait passer une
      //    version DÉCIMALE future (1.9 → 1, donc « pas supérieure ») : le
      //    file n'était pas protégé comme il doit l'être. Comparaison EXACTE
      //    (comme la seconde échéance, l.1453) ; une valeur non finie est
      //    traitée comme non interprétable donc protégée.
      if (version is num &&
          (!version.isFinite || version > kArriveePendingVersion)) {
        return null; // version future : conservée intacte, non interprétée
      }

      if (j['arrivees'] is! List) return null;
      if (!racineJsonConforme(jsonStr,
          attendues: const <String>{'v', 'arrivees'},
          obligatoires: const <String>{'arrivees'})) {
        return null; // racine non comprise en entier : file conservée intacte
      }
      final textes = elementsTableauJson(jsonStr, sousCle: 'arrivees');
      if (textes == null) return null;

      final out = <String, EntreeArrivee>{};
      final texteDe = <String, String>{};
      final ambigues = <String>{};
      for (final texte in textes) {
        EntreeArrivee? e;
        Object? item;
        try {
          item = json.decode(texte);
        } catch (_) {
          item = null;
        }
        if (item is Map && _defautTexteArrivee(texte) == null) {
          final courseKey = item['courseKey'];
          if (courseKey is String && moisDepuisCourseKey(courseKey) != null) {
            final rangs = lireOrdreArrivee(item['rangs']);
            if (rangs != null) {
              final d = item['declares'];
              e = EntreeArrivee(
                courseKey: courseKey,
                rangs: rangs,
                declares: d is num && d > 0 ? d.toInt() : null,
              );
            }
          }
        }
        if (e == null) {
          incompris?.add(texte);
          continue;
        }
        final String k = e.courseKey;
        if (ambigues.contains(k)) {
          incompris?.add(texte);
        } else if (!out.containsKey(k)) {
          out[k] = e;
          texteDe[k] = texte;
        } else if (texteDe[k] != texte) {
          // Même course, contenus différents : aucun n'est choisi.
          incompris?.add(texteDe[k]!);
          incompris?.add(texte);
          out.remove(k);
          ambigues.add(k);
        }
      }
      return out;
    } catch (e) {
      derniereErreur = 'décodage file : $e';
      return null;
    }
  }

  /// Écrit un shard mensuel complet. Retourne `true` UNIQUEMENT si le stockage
  /// a confirmé l'écriture.
  Future<bool> _ecrireMois(
    String mois,
    Map<String, EntreeArrivee> entrees,
    List<String> erreurs,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final cle = cleStockageMois(mois);

    // ★ PC-01 (NA-05) : un mois illisible n'est PAS un mois vide. On refuse
    //   de le remplacer ; l'appelant garde ses entrées en file d'attente.
    final String? protege = _moisProteges[mois];
    if (protege != null) {
      erreurs.add('$mois : mois protégé ($protege), écriture refusée');
      return false;
    }

    // Fusion avec le shard existant : on n'écrase jamais les autres courses
    // du même mois.
    final fusion = <String, EntreeArrivee>{
      ...?_shards[mois],
      ...entrees,
    };

    // Une entrée rejetée occupe la clé d'une entrée légitime : elle est
    // conservée sous un nom dérivé, texte intact.
    final rejetees = <String, String>{...?_rejetees[mois]};
    for (final k in entrees.keys) {
      final brut = rejetees.remove(k);
      if (brut == null) continue;
      rejetees[_cleIsoleeLibre(k, rejetees.containsKey)] = enveloppeIsolee(
          cleOrigine: k,
          provenance: kProvenanceStockageLocal,
          motif: 'entrée non servie, clé reprise par une entrée valide',
          texteBrut: brut);
    }

    final String? b64 = _encoderShard(fusion, rejetees);
    if (b64 == null) {
      erreurs.add('$mois : encodage impossible');
      return false;
    }

    try {
      final ok = await prefs.setString(cle, b64);
      if (!ok) {
        erreurs.add('$mois : setString a retourné false');
        return false;
      }
      // Relecture de contrôle : la confirmation n'est acquise que si le
      // contenu relu est celui qui a été écrit.
      final relu = prefs.getString(cle);
      if (relu == null || relu.isEmpty) {
        erreurs.add('$mois : écriture non relisible');
        return false;
      }
      if (relu != b64) {
        erreurs.add('$mois : contenu relu différent de l\'écrit');
        return false; // le shard n'est PAS adopté en mémoire
      }

      _shards[mois] = fusion;
      if (rejetees.isEmpty) {
        _rejetees.remove(mois);
      } else {
        _rejetees[mois] = rejetees;
      }
      return true;
    } catch (e) {
      erreurs.add('$mois : $e');
      return false;
    }
  }

  static String _cleIsoleeLibre(String cleOrigine, bool Function(String) prise) {
    var libre = '#isolee:$cleOrigine';
    var n = 1;
    while (prise(libre)) {
      libre = '#isolee${++n}:$cleOrigine';
    }
    return libre;
  }

  /// Sérialise un shard en base64(gzip(json)). `null` en cas d'échec.
  String? _encoderShard(
    Map<String, EntreeArrivee> entrees, [
    Map<String, String> rejetees = const <String, String>{},
  ]) {
    try {
      // Texte identique à `jsonEncode({'v': …, 'arrivees': {…}})` quand il
      // n'y a aucune entrée rejetée ; sinon leurs textes d'origine suivent.
      final cles = entrees.keys.toList()..sort();
      final sb = StringBuffer('{"v":$kArriveeFormatVersion,"arrivees":{');
      var premier = true;
      for (final k in cles) {
        if (!premier) sb.write(',');
        premier = false;
        sb
          ..write(jsonEncode(k))
          ..write(':')
          ..write(jsonEncode(entrees[k]!._toJsonShard()));
      }
      for (final r in rejetees.entries) {
        if (!premier) sb.write(',');
        premier = false;
        sb
          ..write(jsonEncode(r.key))
          ..write(':')
          ..write(r.value);
      }
      sb.write('}}');
      final bytes = utf8.encode(sb.toString());
      return base64Encode(gzip.encode(bytes));
    } catch (e) {
      derniereErreur = 'encodage : $e';
      return null;
    }
  }

  /// Décode un shard. `null` si illisible ou de version inconnue — le shard
  /// reste alors INTACT sur le disque, il n'est ni écrasé ni supprimé.
  ///
  /// [rejets] — accumulateur OPTIONNEL des entrées individuellement rejetées
  ///   (correctif F-1). Chaque `continue` y dépose un motif AVANT de sauter
  ///   l'entrée. Le comportement de lecture est IDENTIQUE à l'ancien : les
  ///   quatre causes de rejet rejettent toujours, et le shard reste intact.
  ///   Seule la VISIBILITÉ change.
  Map<String, EntreeArrivee>? _decoderShard(
    String? b64,
    String mois, {
    List<String>? rejets,
    Map<String, String>? brutsRejetes,
    Map<String, String>? textesServis,
    String provenance = kProvenanceStockageLocal,
  }) {
    if (b64 == null || b64.isEmpty) return null;
    try {
      final jsonStr = utf8.decode(gzip.decode(base64Decode(b64)));
      final j = json.decode(jsonStr);
      if (j is! Map) return null;

      // Format plus récent que celui que cette version sait lire : le mois
      // n'est pas interprété. Il est PROTÉGÉ par l'appelant (PC-01).
      final version = j['v'];
      if (version is num && version > kArriveeFormatVersion) {
        return null;
      }

      if (j['arrivees'] is! Map) return null;
      // ★ PC-01 (LR-12) : une racine qui porte autre chose que `v` et
      //   `arrivees`, ou `arrivees` deux fois, n'est pas comprise en entier.
      //   La réécrire en effacerait une partie : le mois est protégé.
      if (!racineJsonConforme(jsonStr,
          attendues: const <String>{'v', 'arrivees'},
          obligatoires: const <String>{'arrivees'})) {
        return null;
      }
      final membres = membresObjetJson(jsonStr, sousCle: 'arrivees');
      if (membres == null) return null;

      final parCle = <String, List<String>>{};
      for (final m in membres) {
        parCle.putIfAbsent(m.cle, () => <String>[]).add(m.texte);
      }

      // ★ PC-01 : le TEXTE d'une entrée non servie est gardé pour être
      //   réécrit tel quel. Elle garde sa clé d'origine tant que celle-ci est
      //   libre ; sinon elle est rangée sous une clé dérivée, dans une
      //   enveloppe qui conserve sa clé d'origine et sa provenance.
      void garder(String cle, String texte, String motif,
          {bool deplacer = false}) {
        if (brutsRejetes == null) return;
        if (!deplacer && !brutsRejetes.containsKey(cle)) {
          brutsRejetes[cle] = texte;
          return;
        }
        final String libre = _cleIsoleeLibre(cle,
            (k) => brutsRejetes.containsKey(k) || parCle.containsKey(k));
        brutsRejetes[libre] = enveloppeIsolee(
            cleOrigine: cle,
            provenance: provenance,
            motif: motif,
            texteBrut: texte);
      }

      final out = <String, EntreeArrivee>{};

      /// Rend le motif du rejet, ou `null` si l'entrée est servie.
      String? servir(String courseKey, String texte) {
        Object? v;
        try {
          v = json.decode(texte);
        } catch (_) {
          v = null;
        }
        if (v is! Map) return 'valeur non map';
        final String? defaut = _defautTexteArrivee(texte);
        if (defaut != null) return defaut;
        final rangs = lireOrdreArrivee(v['rangs']);
        if (rangs == null) return 'rangs inexploitables';
        if (moisDepuisCourseKey(courseKey) != mois) return 'mois incohérent';
        final d = v['declares'];
        out[courseKey] = EntreeArrivee(
          courseKey: courseKey,
          rangs: rangs,
          declares: d is num && d > 0 ? d.toInt() : null,
        );
        textesServis?[courseKey] = texte;
        return null;
      }

      for (final e in parCle.entries) {
        final String courseKey = e.key;
        final List<String> occ = e.value;
        if (occ.length == 1) {
          final String texte = occ.single;
          if (courseKey.startsWith('#')) {
            // Entrée déjà isolée lors d'une écriture antérieure.
            rejets?.add('$mois : entrée isolée conservée $courseKey');
            brutsRejetes?[courseKey] = texte;
            continue;
          }
          final String? motif = servir(courseKey, texte);
          if (motif != null) {
            rejets?.add('$mois : $motif pour $courseKey');
            garder(courseKey, texte, motif); // non servie, CONSERVÉE
          }
          continue;
        }
        // Clé répétée. Le décodeur standard ne garderait que la dernière
        // occurrence : ce serait choisir à la place de la donnée.
        final bool identiques = !courseKey.startsWith('#') &&
            occ.every((t) => t == occ.first);
        if (identiques) {
          final String? motif = servir(courseKey, occ.last);
          if (motif != null) {
            rejets?.add('$mois : $motif pour $courseKey');
            garder(courseKey, occ.last, motif);
          }
          for (var i = 0; i < occ.length - 1; i++) {
            rejets?.add('$mois : clé répétée $courseKey (contenu identique)');
            garder(courseKey, occ[i], 'clé répétée, contenu identique',
                deplacer: true);
          }
        } else {
          for (final t in occ) {
            rejets?.add('$mois : clé répétée $courseKey, contenus '
                'différents — aucune occurrence choisie');
            garder(
                courseKey,
                t,
                'clé répétée, contenus différents : aucune occurrence '
                'n\'est choisie',
                deplacer: true);
          }
        }
      }
      return out;
    } catch (e) {
      derniereErreur = 'décodage $mois : $e';
      return null;
    }
  }

  /// Sérialise les écritures en une chaîne : jamais deux écritures simultanées.
  Future<T> _serialiser<T>(Future<T> Function() action) {
    final resultat = _chaineEcriture.then((_) => action());
    _chaineEcriture = resultat.then<void>((_) {}, onError: (_) {});
    return resultat;
  }

  // ── Sauvegarde / restauration ─────────────────────────────────────────────

  /// Exporte tous les shards ET la file d'attente pour la sauvegarde.
  ///
  /// Découverte DYNAMIQUE des clés (`enumererClesSurStockage`) : un mois écrit
  /// par une version future de l'application est exporté tel quel, sans que
  /// ce service ait besoin de le comprendre.
  ///
  /// CORRECTIF 2 : la file d'attente est exportée depuis le STOCKAGE
  /// (`kArriveePendingKey`), pas seulement depuis la mémoire — une file laissée
  /// par une session précédente serait sinon absente de la sauvegarde. Chaque
  /// entrée porte désormais `courseKey`, ce qui la rend RÉIMPORTABLE ; un
  /// export antérieur au correctif 2 n'en portait pas et reste accepté en
  /// lecture (voir `restaurerDepuisBackup`).
  Future<Map<String, dynamic>> exporterPourBackup() async {
    final prefs = await SharedPreferences.getInstance();
    final cles = await enumererClesSurStockage();
    final shards = <String, String>{};
    for (final cle in cles) {
      final v = prefs.getString(cle);
      if (v != null && v.isNotEmpty) shards[cle] = v;
    }

    // File d'attente : union de la mémoire et du disque. Le disque fait foi
    // pour une ancienne session ; la mémoire pour une écriture en cours.
    final file = <String, EntreeArrivee>{..._enAttente};
    // ★ PC-01 (LR-18) : ce que la file porte sans être compris suit la
    //   sauvegarde, texte intact.
    final nonCompris = <String>[..._fileIncomprise];
    String? fileIllisible;
    final fileBrute = prefs.getString(kArriveePendingKey);
    if (fileBrute != null && fileBrute.isNotEmpty) {
      final incompris = <String>[];
      final duDisque = _decoderFile(fileBrute, incompris: incompris);
      if (duDisque != null) {
        for (final e in duDisque.values) {
          file.putIfAbsent(e.courseKey, () => e);
        }
        for (final t in incompris) {
          if (!nonCompris.contains(t)) nonCompris.add(t);
        }
      } else {
        fileIllisible = fileBrute;
      }
    }

    return {
      'version': kArriveeFormatVersion,
      'nbClefs': shards.length,
      'shards': shards,
      'enAttente': file.values.map((e) => e.toJson()).toList(),
      if (nonCompris.isNotEmpty) 'enAttenteNonComprise': nonCompris,
      if (fileIllisible != null) 'fileIllisible': fileIllisible,
      if (_divergences.nb > 0) 'divergences': _divergences.exporter(),
    };
  }

  /// Compare deux arrivées, groupes d'ex æquo compris.
  ///
  /// Deux arrivées sont identiques si elles ont le même nombre de groupes, et
  /// si chaque groupe contient les mêmes numéros **dans le même ordre**. Un
  /// ex æquo `[4,7]` et `[7,4]` sont donc considérés DIFFÉRENTS : l'ordre
  /// publié par le PMU est un fait, on ne le normalise pas.
  static bool memeArrivee(List<List<int>> a, List<List<int>> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].length != b[i].length) return false;
      for (var j = 0; j < a[i].length; j++) {
        if (a[i][j] != b[i][j]) return false;
      }
    }
    return true;
  }

  /// Restaure depuis une sauvegarde.
  ///
  /// Règle « local préservé » : une arrivée déjà présente localement n'est
  /// jamais remplacée. On n'ajoute que les courses absentes. Une arrivée est
  /// un fait officiel : en cas de divergence, on ne réécrit pas l'histoire.
  ///
  /// CORRECTIF 1 — les deux situations autrefois confondues sont désormais
  /// DISTINGUÉES :
  ///   • arrivée locale identique → `entreesDejaPresentes` (vrai doublon) ;
  ///   • arrivée locale divergente → `conflits` (liste des `courseKey`).
  /// Un conflit est SIGNALÉ, jamais résolu : l'arrivée locale est conservée
  /// telle quelle, celle de la sauvegarde n'est ni écrite, ni fusionnée, ni
  /// supprimée. Voir [ResultatRestaurationArrivees.aDesConflits].
  ///
  /// Les entrées en attente sont comparées AUSSI : une course présente dans la
  /// file mais pas encore écrite est traitée comme présente localement (elle
  /// l'est, en mémoire durable).
  ///
  /// Un shard indécodable côté sauvegarde est COMPTÉ et IGNORÉ — jamais
  /// substitué, jamais inventé.
  Future<ResultatRestaurationArrivees> restaurerDepuisBackup(
    Map<String, dynamic> backup,
  ) async {
    try {
      await charger();
      final brut = backup['shards'];
      if (brut is! Map) {
        return ResultatRestaurationArrivees.echec('clé "shards" absente ou mal typée');
      }

      var lus = 0;
      var illisibles = 0;
      var ajoutees = 0;
      var dejaPresentes = 0;
      final conflits = <String>[];
      var moisNonEcrits = 0;

      for (final e in brut.entries) {
        final cle = e.key;
        final valeur = e.value;
        if (cle is! String || valeur is! String) {
          illisibles++;
          continue;
        }
        final mois = moisDepuisCleStockage(cle);
        if (mois == null) {
          illisibles++;
          continue;
        }
        final brutsSauvegarde = <String, String>{};
        final textesSauvegarde = <String, String>{};
        final shardSauvegarde = _decoderShard(valeur, mois,
            brutsRejetes: brutsSauvegarde,
            textesServis: textesSauvegarde,
            provenance: kProvenanceSauvegarde);
        if (shardSauvegarde == null) {
          illisibles++;
          // Un mois illisible de la SAUVEGARDE est ignoré, pas inventé : il
          // reste dans le fichier de sauvegarde, et l'écrire ici bloquerait
          // ensuite toute écriture légitime de ce mois (test L0-7c).
          continue;
        }
        lus++;

        // ★ PC-01 : ce que la sauvegarde porte et qui n'est pas servi est
        //   conservé dans le mois, texte intact, avec sa clé d'origine et sa
        //   provenance, sans toucher aux entrées saines.
        final aIsoler = <({String cleOrigine, String texte})>[];
        for (final r in brutsSauvegarde.entries) {
          if (_rejetees[mois]?.containsValue(r.value) ?? false) continue;
          final env = r.key.startsWith('#') ? lireEnveloppeIsolee(r.value) : null;
          if (env != null) {
            aIsoler.add((
              cleOrigine: env.cleOrigine,
              texte: enveloppeIsolee(
                  cleOrigine: env.cleOrigine,
                  provenance: env.provenance.contains(kProvenanceSauvegarde)
                      ? env.provenance
                      : '${env.provenance}, via $kProvenanceSauvegarde',
                  motif: env.motif,
                  texteBrut: env.texteBrut),
            ));
          } else {
            aIsoler.add((
              cleOrigine: r.key,
              texte: enveloppeIsolee(
                  cleOrigine: r.key,
                  provenance: kProvenanceSauvegarde,
                  motif: 'entrée non servie de la sauvegarde',
                  texteBrut: r.value),
            ));
          }
        }

        final local = _shards[mois] ?? <String, EntreeArrivee>{};
        final aAjouter = <EntreeArrivee>[];
        for (final entree in shardSauvegarde.values) {
          final locale = local[entree.courseKey] ??
              _enAttente[entree.courseKey];

          if (locale == null) {
            aAjouter.add(entree);
          } else if (memeArrivee(locale.rangs, entree.rangs)) {
            // Vrai doublon : identique. Rien à faire, rien à signaler.
            dejaPresentes++;
          } else {
            // CONFLIT : divergence réelle. On CONSERVE le local et on SIGNALE.
            // Le mois n'est ni écrit, ni fusionné, ni amputé (C1-3). La
            // version de la sauvegarde est gardée À PART, jamais servie
            // (arbitrage du 12/12/2026).
            conflits.add(entree.courseKey);
            dejaPresentes++;
            final issue = await _conserverDivergence(entree,
                provenance: kProvenanceSauvegarde,
                motif: 'arrivée de la sauvegarde différente de l\'arrivée '
                    'locale (conflit non arbitré)',
                texteBrut: textesSauvegarde[entree.courseKey]);
            if (issue == IssueConservation.echec) moisNonEcrits++;
          }
        }

        if (aIsoler.isNotEmpty && !_moisProteges.containsKey(mois)) {
          final ok = await _serialiser(() async {
            final zone = _rejetees.putIfAbsent(mois, () => <String, String>{});
            var ajout = false;
            for (final r in aIsoler) {
              if (zone.containsValue(r.texte)) continue;
              zone[_cleIsoleeLibre(
                  r.cleOrigine,
                  (k) =>
                      zone.containsKey(k) ||
                      (_shards[mois]?.containsKey(k) ?? false))] = r.texte;
              ajout = true;
            }
            if (!ajout) return true;
            return _ecrireMois(
                mois, const <String, EntreeArrivee>{}, <String>[]);
          });
          if (!ok) moisNonEcrits++;
        }

        if (aAjouter.isEmpty) continue;

        final res = await enregistrerGroupe(aAjouter);
        if (res.succes) {
          ajoutees += aAjouter.length;
        } else {
          moisNonEcrits++;
          // Les entrées sont dans la file durable : rejouables.
        }
      }

      // ── File d'attente de la sauvegarde (correctif 2) ─────────────────────
      // Restaurée ADDITIVEMENT, avec la même règle : une entrée locale prime.
      final fileSauvegarde = backup['enAttente'];
      if (fileSauvegarde is List && fileSauvegarde.isNotEmpty) {
        final aMettreEnFile = <EntreeArrivee>[];
        for (final item in fileSauvegarde) {
          if (item is! Map) continue;
          final courseKey = item['courseKey'];
          // COMPATIBILITÉ : un export antérieur au correctif 2 ne porte pas
          // `courseKey`. Ces entrées ne sont pas réimportables et sont
          // IGNORÉES (jamais devinées) — sans invalider les autres.
          if (courseKey is! String) continue;
          final mois = moisDepuisCourseKey(courseKey);
          if (mois == null) continue;
          final rangs = lireOrdreArrivee(item['rangs']);
          if (rangs == null) continue;
          if (_shards[mois]?.containsKey(courseKey) ?? false) continue;
          if (_enAttente.containsKey(courseKey)) continue;
          final d = item['declares'];
          aMettreEnFile.add(EntreeArrivee(
            courseKey: courseKey,
            rangs: rangs,
            declares: d is num && d > 0 ? d.toInt() : null,
          ));
        }
        if (aMettreEnFile.isNotEmpty) {
          final res = await enregistrerGroupe(aMettreEnFile);
          if (res.succes) {
            ajoutees += aMettreEnFile.length;
          } else {
            moisNonEcrits++;
          }
        }
      }

      // Versions divergentes déjà conservées dans la sauvegarde : reprises
      // telles quelles, sans doublon, toujours non servies.
      await _divergences.restaurer(backup['divergences']);

      // ★ PC-01 (LR-18) : éléments de file non compris, repris tels quels.
      final nonComprise = backup['enAttenteNonComprise'];
      if (nonComprise is List && nonComprise.isNotEmpty) {
        final ok = await _serialiser(() async {
          var ajout = false;
          for (final t in nonComprise) {
            if (t is! String || t.isEmpty || _fileIncomprise.contains(t)) {
              continue;
            }
            try {
              json.decode(t);
            } catch (_) {
              continue; // pas un texte JSON : l'écrire corromprait la file
            }
            _fileIncomprise.add(t);
            ajout = true;
          }
          if (!ajout) return true;
          return _persisterFile(_enAttente, <String>[]);
        });
        if (!ok) moisNonEcrits++;
      }

      return ResultatRestaurationArrivees(
        succes: moisNonEcrits == 0,
        shardsLus: lus,
        shardsIllisibles: illisibles,
        entreesAjoutees: ajoutees,
        entreesDejaPresentes: dejaPresentes,
        conflits: List<String>.unmodifiable(conflits),
        moisNonEcrits: moisNonEcrits,
        erreur: moisNonEcrits == 0
            ? null
            : '$moisNonEcrits mois non confirmé(s), entrées conservées en attente',
      );
    } catch (e) {
      return ResultatRestaurationArrivees.echec('restauration : $e');
    }
  }

  // ── Effacement explicite (NON branché sur la réinitialisation en L0) ─────

  /// Efface DÉFINITIVEMENT toutes les arrivées (stockage + mémoire).
  ///
  /// ⚠️ Volontairement NON appelée par `BackupService.reinitialiserComplet()` :
  /// décision validée, ce stockage est conservé lors d'une réinitialisation,
  /// comme l'archive `ia_archive_v1_*`. Cette méthode existe pour un effacement
  /// EXPLICITE futur ; elle ne réinjecte rien dans la mémoire active.
  Future<int> effacerTout() async {
    final prefs = await SharedPreferences.getInstance();
    final cles = await enumererClesSurStockage();
    var effacees = 0;
    for (final cle in cles) {
      try {
        if (await prefs.remove(cle)) effacees++;
      } catch (e) {
        derniereErreur = 'effacerTout($cle) : $e';
      }
    }
    // La file d'attente fait partie de CE stockage : un effacement explicite
    // l'efface aussi, sinon des entrées orphelines seraient rejouées après.
    if (prefs.getKeys().contains(kArriveePendingKey)) {
      try {
        if (await prefs.remove(kArriveePendingKey)) effacees++;
      } catch (e) {
        derniereErreur = 'effacerTout($kArriveePendingKey) : $e';
      }
    }
    _shards.clear();
    _enAttente.clear();
    _rejetees.clear();
    _moisProteges.clear();
    _fileIncomprise.clear();
    _fileIllisible = false;
    await _divergences.effacer();
    _charge = true;
    return effacees;
  }

  /// Vide la mémoire sans toucher au disque. Utilisé par les tests et par un
  /// éventuel rechargement forcé. Ne réinjecte rien nulle part.
  @visibleForTesting
  void viderMemoireSeulement() {
    _shards.clear();
    _enAttente.clear();
    _rejetees.clear();
    _moisProteges.clear();
    _fileIncomprise.clear();
    _fileIllisible = false;
    _divergences.oublierMemoire();
    _charge = false;
    _chargementEnCours = null;
    _rejeuFileEffectue = false;
    derniereVerification = null;
    derniereErreur = null;
    dernierEcritureConfirmee = true;
  }
}
