/// Abstraction du dépôt de connaissances, indépendante du support physique.
///
/// Consigne §5 : « Mettre en place les abstractions nécessaires pour tester la
/// logique métier indépendamment du support physique. Les tests en mémoire ou
/// sur Web ne doivent pas être présentés comme une validation du comportement
/// réel de SQLite sur Android. Prévoir également des tests utilisant une
/// véritable base SQLite. »
///
/// Cette interface est volontairement étroite : elle expose les opérations dont
/// la logique métier a besoin, pas les détails SQL. Deux implémentations
/// existent :
///
/// * [DepotSqlite] — vraie base SQLite via `sqflite` (Android) ou
///   `sqflite_common_ffi` (tests de bureau sur le **moteur SQLite réel**).
/// * [DepotMemoire] — dépôt en mémoire, réservé aux tests de logique pure.
///
/// Une mesure obtenue avec [DepotMemoire] ne prouve **rien** sur le
/// comportement de SQLite. Les tests d'intégrité (transactions, contraintes,
/// collisions d'index) doivent utiliser [DepotSqlite].
library;

import 'dart:convert';

import 'empreinte_contenu.dart';
import 'identifiants.dart';

/// Ligne d'un rating ELO telle que conservée par la migration.
///
/// `cle` est la clé d'origine **verbatim** (`NOM|DISCIPLINE`), ce qui garantit
/// une restitution identique bit à bit (§12).
class LigneElo {
  const LigneElo({
    required this.cle,
    required this.nomOrigine,
    required this.discipline,
    required this.rating,
    required this.nb,
    required this.var_,
    this.idCheval,
  });

  final String cle;
  final String nomOrigine;
  final String discipline;
  final double rating;
  final int nb;
  final double var_;
  final String? idCheval;

  Map<String, Object?> toJson() => <String, Object?>{
        'id': cle,
        'nom_origine': nomOrigine,
        'nom_normalise': normaliserNom(nomOrigine),
        'discipline': discipline,
        'rating': rating,
        'nb': nb,
        'var': var_,
        'id_cheval': idCheval,
      };

  @override
  String toString() => 'LigneElo($cle, rating=$rating, nb=$nb, var=$var_)';
}

/// Rapport avec son contenu d'origine intégral (donc `fnum2` inclus).
/// Une performance authentique, telle que le PMU l'a publiée.
///
/// §8 et §9 : c'est la connaissance de base qui alimente les critères. Elle est
/// stockée **telle quelle**, sans interprétation : la place reste `null` quand
/// le PMU ne l'a pas publiée, `reductionKm` reste `null` quand elle est absente.
/// Confondre « absent » et « zéro » serait une faute de connaissance, pas un
/// détail d'implémentation.
///
/// L'identité du cheval n'est **pas** prouvée par [nomChevalBrut] (§7) :
/// [idCheval] peut être `null`, et c'est justement le cas des lignes dont
/// l'identité n'est pas encore résolue — elles sont conservées (D-20), jamais
/// supprimées ni fusionnées sur un nom.
class PerformanceStockee {
  const PerformanceStockee({
    required this.id,
    required this.nomChevalBrut,
    required this.source,
    this.idCheval,
    this.discipline,
    this.datePerf,
    this.hippodrome,
    this.place,
    this.reductionKm,
    this.gains,
    this.distanceMetres,
    this.etatTerrain,
    this.musique,
    this.chargeBrute,
  });

  /// Clé déterministe : `idCheval|date|hippodrome|source` (ou nom brut si
  /// l'identité est inconnue). Un recalcul ne crée donc jamais de doublon.
  final String id;

  final String? idCheval;
  final String nomChevalBrut;
  final String? discipline;

  /// Date de la performance, en ISO-8601 (heure locale, sans fuseau).
  final String? datePerf;

  final String? hippodrome;

  /// Place réelle, `null` si le PMU ne l'a pas publiée. **Jamais 0 par
  /// défaut** : 0 signifierait « dernière place », ce qui est une information
  /// différente de « non classé / inconnu ».
  final int? place;

  final double? reductionKm;
  final double? gains;

  /// Distance de la course en mètres, `null` si non publiée. Nécessaire au
  /// critère de distance/specialité, qui compare à ±100 m.
  final int? distanceMetres;

  /// État du terrain publié (« Bon », « PSF Standard »…), `null` si absent.
  /// Distinct de la SURFACE de la piste : on ne confond pas les deux (§7).
  final String? etatTerrain;

  final String? musique;

  /// Provenance : `pmu_performances_detaillees`, `pmu_participants`, etc.
  /// Sans provenance, une donnée n'est pas vérifiable.
  final String source;

  /// Charge utile d'origine, conservée pour ne rien perdre d'utile.
  final String? chargeBrute;

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'id_cheval': idCheval,
        'nom_cheval_brut': nomChevalBrut,
        'discipline': discipline,
        'date_perf': datePerf,
        'hippodrome': hippodrome,
        'place': place,
        'reduction_km': reductionKm,
        'gains': gains,
        'distance': distanceMetres,
        'etat_terrain': etatTerrain,
        'musique': musique,
        'source': source,
      };
}

class RapportStocke {
  const RapportStocke({
    required this.empreinte,
    required this.dateRapport,
    required this.contenu,
    required this.contenuNormalise,
    required this.tailleOrigine,
    required this.schemaVersion,
  });

  final String empreinte;
  final String dateRapport;

  /// Contenu d'origine, jamais altéré. `fnum2` y est présent s'il y était.
  final String contenu;

  /// Projection normalisée, réversible (marqueur `Absent`, rien de supprimé).
  final String contenuNormalise;

  final int tailleOrigine;
  final int schemaVersion;

  /// Vérifie que la normalisation est bien réversible pour ce rapport.
  bool get normalisationReversible {
    final denorm = denormaliserContenu(
      _decoder(contenuNormalise),
    );
    return serialiserCanonique(denorm) == serialiserCanonique(_decoder(contenu));
  }

  static Object? _decoder(String brut) {
    final objet = decoderJsonTolerant(brut);
    return objet;
  }
}

/// Une copie physique d'un rapport, avec sa provenance.
class CopieRapport {
  const CopieRapport({
    required this.empreinte,
    required this.source,
    required this.position,
    this.chemin,
  });

  final String empreinte;

  /// `collection`, `bilan_semaine`, `bilan_mois`, ...
  final String source;

  /// Position dans la structure d'origine ; `-1` si non applicable.
  final int position;

  final String? chemin;
}

/// Bilan hebdomadaire ou mensuel conservé comme agrégat historique.
///
/// Consigne §13 : un bilan référence les versions **exactes** des rapports
/// utilisés, jamais « la dernière version disponible ». D'où [references] qui
/// porte des empreintes, et non des dates.
class BilanStocke {
  const BilanStocke({
    required this.id,
    required this.type,
    required this.contenu,
    required this.empreinte,
    required this.schemaVersion,
    this.periodeDebut,
    this.periodeFin,
    this.annee,
    this.mois,
    this.semaine,
    this.references = const <ReferenceRapport>[],
  });

  /// `bilan_semaine` ou `bilan_mois`.
  final String type;

  final String id;
  final String contenu;
  final String empreinte;
  final int schemaVersion;
  final String? periodeDebut;
  final String? periodeFin;
  final int? annee;
  final int? mois;
  final int? semaine;

  /// Références vers les versions exactes de rapports consommées.
  final List<ReferenceRapport> references;
}

/// Référence d'un bilan vers une version exacte de rapport.
class ReferenceRapport {
  const ReferenceRapport({
    required this.role,
    required this.empreinte,
    required this.ordre,
  });

  /// `rj` (rapport journalier), `sem` (bilan de semaine imbriqué), ...
  final String role;

  /// Empreinte du **contenu** du rapport : identifie une version exacte.
  final String empreinte;

  /// Position, qui conserve l'ordre et la multiplicité.
  final int ordre;
}

/// Résultat de comparaison avant/après migration, sur les valeurs protégées.
class ControleMigration {
  ControleMigration({
    required this.eloAvant,
    required this.eloApres,
    required this.rapportsAvant,
    required this.rapportsApres,
    required this.ecartsElo,
    required this.ecartsRapports,
  });

  final int eloAvant;
  final int eloApres;
  final int rapportsAvant;
  final int rapportsApres;

  /// Détail des écarts constatés : vide ⇒ identité prouvée.
  final List<String> ecartsElo;
  final List<String> ecartsRapports;

  bool get eloIdentique => eloAvant == eloApres && ecartsElo.isEmpty;
  bool get rapportsIdentiques =>
      rapportsAvant == rapportsApres && ecartsRapports.isEmpty;
  bool get conforme => eloIdentique && rapportsIdentiques;

  Map<String, Object?> toJson() => <String, Object?>{
        'elo_avant': eloAvant,
        'elo_apres': eloApres,
        'elo_identique': eloIdentique,
        'ecarts_elo': ecartsElo,
        'rapports_avant': rapportsAvant,
        'rapports_apres': rapportsApres,
        'rapports_identiques': rapportsIdentiques,
        'ecarts_rapports': ecartsRapports,
        'conforme': conforme,
      };
}

/// Contrat du dépôt de connaissances.
///
/// Toute opération d'écriture est **idempotente** ou explicitement versionnée :
/// une reprise après interruption ne doit produire ni doublon ni perte (§14).
abstract class DepotConnaissances {
  /// Ouvre le dépôt et applique le schéma si nécessaire.
  Future<void> ouvrir();

  /// Ferme le dépôt.
  Future<void> fermer();

  /// Version du schéma effectivement appliquée.
  Future<int> versionSchema();

  // -------------------------------------------------------------- chevaux
  Future<void> upsertCheval(IdentiteCheval identite, {String? nomAffichage});
  Future<void> ajouterAlias(String idCheval, String alias, String provenance);
  Future<List<Map<String, Object?>>> chevauxParNom(String nomNormalise);
  Future<int> compterChevaux();

  // ---------------------------------------------------------- entités nommées
  Future<String> upsertEntiteNommee({
    required String role,
    required String nom,
  });
  Future<int> compterEntites();

  // --------------------------------------------------------------- ELO
  Future<void> upsertElo(LigneElo ligne);
  Future<LigneElo?> lireElo(String cle);
  Future<List<LigneElo>> tousLesElo();
  Future<int> compterElo();
  /// Écrit un lot de ratings dans une seule instruction SQL.
  ///
  /// Exigence §19 : éviter les requêtes répétées et les réécritures inutiles.
  /// Une restauration de 9 001 ratings ne doit pas produire 9 001 allers-retours
  /// SQL. Le remplacement se fait sur la clé d'origine, sans fusion (D-24).
  Future<void> upsertEloEnLot(List<LigneElo> lignes);

  /// Lit un lot de ratings par leurs clés, en une seule requête.
  Future<Map<String, LigneElo>> lireEloEnLot(List<String> cles);

  Future<void> ecrireEtatElo(String cle, String valeur);

  // ---------------------------------------------------- performances (§8/§9)
  /// Enregistre une performance authentique. Idempotent : une même
  /// performance (même cheval, même date, même hippodrome, même source) ne
  /// crée pas de doublon.
  ///
  /// Retourne `true` si une ligne a réellement été créée.
  Future<bool> insererPerformance(PerformanceStockee performance);

  /// Écrit un lot de performances dans **une seule transaction**.
  ///
  /// §19 : évite N allers-retours pour N performances. Retourne le nombre de
  /// lignes réellement créées (`ConflictAlgorithm.ignore` sur les doublons).
  Future<int> insererPerformancesEnLot(List<PerformanceStockee> performances);

  /// Performances d'un cheval, de la plus récente à la plus ancienne.
  ///
  /// [limite] borne la lecture aux N dernières, ce qui est l'usage des critères
  /// (« les 5 dernières courses ») : lire 200 lignes pour n'en exploiter que 5
  /// serait un gaspillage mesurable sur un corpus de plusieurs dizaines de
  /// milliers de lignes.
  Future<List<PerformanceStockee>> performancesDuCheval(
    String idCheval, {
    int limite = 20,
  });

  /// Performances par nom de cheval brut, quand l'identité n'est pas résolue.
  ///
  /// §7 : le nom normalisé n'est **pas** une preuve d'identité. Cette méthode
  /// retourne donc des lignes susceptibles d'appartenir à plusieurs chevaux
  /// distincts ; c'est à l'appelant de ne pas les fusionner.
  Future<List<PerformanceStockee>> performancesParNom(
    String nomBrut, {
    int limite = 20,
  });

  Future<int> compterPerformances();

  // ------------------------------------------------------------------ courses
  //
  /// Enregistre (ou met à jour) une COURSE dans la table permanente `courses`.
  ///
  /// ★ DÉFAUT MESURÉ — la table `courses` existait dans le schéma v2 mais
  ///   n'avait AUCUN écrivain ni AUCUN lecteur dans l'interface du dépôt :
  ///   aucune course n'était donc jamais conservée. Conséquence en cascade :
  ///   `pronostics.cle_course` (colonne prévue, alimentée par les producteurs
  ///   de pronostics) ne pouvait désigner aucune ligne réelle, et le
  ///   rapprochement pronostic ↔ course ↔ résultat officiel était impossible.
  ///
  /// La clé primaire est le mécanisme VALIDÉ `Identifiants.cleCourse`, le même
  /// que celui utilisé par `pronostics.cle_course` : les deux tables partagent
  /// donc réellement le même espace de clés, sans réimplémentation locale.
  ///
  /// Idempotent : réenregistrer la même course met à jour ses champs variables
  /// (statut, arrivée, nombre de partants) sans créer de doublon.
  ///
  /// Rend `true` si une ligne a été créée, `false` si elle a été mise à jour.
  Future<bool> upsertCourse({
    required String id,
    required String dateCourse,
    required int reunion,
    required int course,
    required String source,
    String hippodrome = '',
    String? libelle,
    String? discipline,
    int? distance,
    String? categorie,
    String? etatTerrain,
    String? typePiste,
    int? nbParticipants,
    String? arrivee,
    String statut = 'connue',
    String? chargeBrute,
    String? empreinteSource,
  });

  /// Relit une course par sa clé validée. `null` si elle n'est pas connue.
  Future<Map<String, Object?>?> chargerCourseParCle(String id);

  /// Relit les courses d'une DATE (`AAAA-MM-JJ`), triées par réunion puis
  /// numéro de course. Rend une liste vide si rien n'est connu — jamais `null`.
  Future<List<Map<String, Object?>>> chargerCoursesParDate(String dateCourse);

  Future<int> compterCourses();

  /// Enregistre une OBSERVATION permanente (composition d'une course, etc.).
  ///
  /// La table `observations` est déclarée permanente : aucune purge
  /// automatique, sauvegarde et restauration incluses. C'est ce qui permet de
  /// ne pas dépendre d'un fichier de cache pour consulter une connaissance.
  ///
  /// Idempotent sur l'empreinte du contenu : réenregistrer la même observation
  /// n'ajoute ni doublon ni nouvelle ligne.
  Future<bool> enregistrerObservation({
    required String type,
    String? idCourse,
    String? idCheval,
    required String contenu,
    required String source,
  });

  /// Contenu de la dernière observation connue pour ([type], [idCourse]).
  /// `null` si elle n'a jamais été enregistrée.
  Future<String?> chargerObservation({
    required String type,
    String? idCourse,
  });

  /// Toutes les observations d'un [type] rattachées à un **cheval identifié**.
  ///
  /// ★ CORRECTION — LECTURE PAR IDENTITÉ DE CHEVAL
  ///
  /// DÉFAUT MESURÉ. `chargerObservation` n'accepte qu'un `idCourse`. Les
  /// associations entraîneur étaient écrites sous la clé
  /// `'<AAAA-MM-JJ>|R{n}|C{n}|<CHEVAL>'`, alors que le lecteur par cheval —
  /// qui ne connaît que la DATE d'une performance passée, jamais la réunion
  /// ni la course — cherchait `'<AAAA-MM-JJ>|<CHEVAL>'`. Les deux clés ne
  /// pouvaient JAMAIS coïncider : la statistique entraîneur restait vide en
  /// production quel que soit le volume d'observations accumulées.
  ///
  /// La correction n'invente aucun mécanisme : la colonne `id_cheval` existe
  /// au schéma depuis l'origine (table `observations`) et elle est déjà
  /// alimentée par `enregistrerObservation`. Il manquait seulement le chemin
  /// de LECTURE correspondant. Aucune clé historique n'est réécrite : les
  /// observations déjà enregistrées sous l'ancienne forme restent lisibles
  /// par `chargerObservation(idCourse:)`.
  ///
  /// Rend une liste vide si rien n'existe — jamais `null`, pour que
  /// l'absence et l'échec ne soient pas confondus par l'appelant.
  Future<List<String>> chargerObservationsParCheval({
    required String type,
    required String idCheval,
  });

  /// Toutes les observations d'un [type], quel que soit leur rattachement.
  ///
  /// ★ POURQUOI (D-11). Certaines observations portent leur identité DANS leur
  ///   contenu (par exemple `idFournisseur`) plutôt que dans une colonne. Sans
  ///   ce lecteur, une identité fournisseur conservée resterait inatteignable.
  ///
  /// Rend une liste vide si rien n'existe — jamais `null`.
  Future<List<String>> chargerObservationsParType(String type);

  // ------------------------------------------------------------ rapports
  Future<bool> insererRapport(RapportStocke rapport);
  Future<void> ajouterCopieRapport(CopieRapport copie);
  Future<List<RapportStocke>> tousLesRapports();
  Future<int> compterRapports();
  Future<int> compterCopiesRapport();
  Future<List<CopieRapport>> copiesDuRapport(String empreinte);

  // ---------------------------------------------------------------- bilans
  /// Enregistre un bilan. Idempotent sur son empreinte de contenu.
  Future<bool> insererBilan(BilanStocke bilan);

  /// Référence un rapport par sa **version exacte** (empreinte de contenu).
  Future<void> ajouterReferenceBilan(ReferenceRapport reference, String idBilan);

  Future<List<BilanStocke>> tousLesBilans({String? type});

  Future<int> compterBilans({String? type});

  /// Vérifie qu'aucune référence de bilan ne pointe vers un rapport absent.
  /// Une référence orpheline signalerait une restauration partielle.
  Future<int> compterReferencesOrphelines();

  // -------------------------------------------------------------- pronostics
  Future<bool> insererPronostic({
    required String empreinte,
    required String contenu,
    String? dateCourse,
    String? cleCourse,
    String? resultatOfficiel,
    bool archive,
  });
  Future<int> compterPronostics({bool? archive});
  Future<int> compterPronosticsAvecResultat();

  /// Relit les pronostics conservés pour une DATE de course.
  ///
  /// ★ DÉFAUT COMBLÉ — La table `pronostics` n'avait AUCUN lecteur : elle
  ///   pouvait être écrite sans que rien ne puisse jamais la relire, ce qui
  ///   rendait la conservation inutile. Ce lecteur rend la connaissance
  ///   réellement exploitable, sans filtrer sur la clé de course (les
  ///   contenus conservés portent déjà date/réunion/course, ce qui permet un
  ///   appariement explicite côté appelant).
  ///
  /// Rend une liste vide si rien n'existe — jamais `null`.
  Future<List<String>> chargerPronosticsParDate(String dateCourse);

  /// Relit les pronostics d'une date AVEC leur empreinte réelle.
  ///
  /// ★ CHANTIER 56 / É1-B — POURQUOI CE LECTEUR EXISTE.
  ///
  ///   `chargerPronosticsParDate` ne projette que `contenu` : l'empreinte de la
  ///   ligne n'est donc PAS disponible pour un appelant qui voudrait désigner
  ///   exactement cette ligne. La recalculer à partir du `contenu` relu serait
  ///   une faute : une resérialisation, même « fidèle », peut différer d'un
  ///   octet de l'original, et produirait alors une empreinte qui ne désigne
  ///   aucune ligne — ou, pire, une autre. Cette méthode lit donc la colonne
  ///   `empreinte` TELLE QU'ELLE EST STOCKÉE, sans rien recalculer.
  ///
  /// [dateCourse] filtre sur `date_course` (format `AAAA-MM-JJ`, la convention
  /// écrite par `DepotPronosticsExternes`). Une date vide rend une liste vide.
  ///
  /// Rend une liste vide si rien n'existe — jamais `null`.
  Future<List<PronosticConserve>> chargerPronosticsAvecEmpreinte(
      String dateCourse);

  /// Rend la PLUS ANCIENNE `date_course` réellement présente, ou `null`.
  ///
  /// ★ CHANTIER 56 / É1-B — POURQUOI CE LECTEUR EXISTE.
  ///
  ///   Le rapprochement historique du chemin C examine les pronostics par
  ///   LOTS bornés (90 jours de coût par passage). Pour progresser d'un lot
  ///   au suivant SANS jamais s'arrêter à une profondeur arbitraire, il doit
  ///   savoir quand il a atteint le fond réel du stock. Sans cette
  ///   information, le curseur devrait s'arrêter à une date choisie d'avance
  ///   — c'est-à-dire exactement la « limite définitive » que la consigne
  ///   interdit.
  ///
  /// ⚠️ LECTURE SEULE, ET RIEN D'AUTRE. Cette méthode ne supprime rien, ne
  ///    réécrit rien, ne crée ni table ni index, et n'ouvre aucune
  ///    transaction d'écriture.
  ///
  /// GARANTIES SUR LA COMPARAISON CHRONOLOGIQUE
  ///   `date_course` est écrite en `AAAA-MM-JJ` à largeur FIXE (conversion
  ///   explicite depuis `ddMMyyyy` dans `pmu_provider.dart`, et
  ///   `substring(0, 10)` dans `DepotPronosticsExternes`). Sur ce format, la
  ///   comparaison lexicographique EST la comparaison chronologique. Pour ne
  ///   pas dépendre de cette seule convention, l'implémentation ne retient que
  ///   les valeurs réellement conformes à `AAAA-MM-JJ` : une valeur d'une
  ///   autre forme est IGNORÉE dans le calcul du minimum, jamais convertie ni
  ///   devinée.
  ///
  /// DISTINCTION ABSOLUE — « aucune ligne » ≠ « lecture impossible »
  ///   • base vide, ou aucune date exploitable → `null` ;
  /// • erreur de lecture (base fermée, exception SQLite) → l'exception
  ///   REMONTE. Elle n'est jamais transformée en « base vide » : confondre
  ///   les deux ferait croire au chemin C qu'il a atteint le fond du stock
  ///   alors qu'il n'a rien pu lire, et arrêterait définitivement la
  ///   couverture historique.
  Future<String?> plusAncienneDatePronostic();

  /// Marque UN pronostic comme disposant d'un résultat officiel.
  ///
  /// [empreinte] désigne la ligne : c'est la valeur de la colonne `empreinte`,
  /// lue par [chargerPronosticsAvecEmpreinte] — jamais une empreinte
  /// recalculée côté appelant.
  ///
  /// ★ GARANTIES (exigences §5.4 et §2 de la consigne É1) :
  ///   • seule la colonne `resultat_officiel` est écrite, avec `maj_le` ;
  ///   • `contenu`, `empreinte`, `cle_course`, `date_course` et `cree_le` ne
  ///     sont JAMAIS touchés — l'original n'est ni remplacé ni réécrit ;
  ///   • l'opération est IDEMPOTENTE : marquer deux fois la même ligne avec la
  ///     même valeur ne produit aucune écriture supplémentaire ;
  ///   • une valeur `null` ou vide est REFUSÉE : « pas de résultat » n'est pas
  ///     un résultat à écrire (on ne désarme jamais la conservation par
  ///     accident).
  ///
  /// Rend `true` si la ligne portait déjà exactement cette valeur ou vient de
  /// l'acquérir ; `false` si la ligne est absente ou l'entrée invalide.
  Future<bool> marquerResultatOfficiel({
    required String empreinte,
    required String resultatOfficiel,
  });

  // ---------------------------------------------------------------- conflits
  Future<void> enregistrerConflit({
    required String categorie,
    required String description,
    String? cleEntite,
    String? valeurLocale,
    String? valeurDistante,
  });
  Future<int> compterConflits({String? resolution});

  // ---------------------------------------------------------------- journal
  Future<void> journaliser({
    required String operation,
    required String etape,
    required String statut,
    String? detail,
  });
  Future<List<Map<String, Object?>>> journalDeLOperation(String operation);

  // -------------------------------------------------------------- méta
  Future<void> ecrireMeta(String cle, String valeur);
  Future<String?> lireMeta(String cle);

  /// Exécute une unité de travail atomique. Si [action] lève, tout est annulé.
  Future<T> transaction<T>(Future<T> Function() action);

  // ══════════════════════════════════════════════════════════════════════════
  //  ★ CHANTIER 56 / É1-C — TROIS PRIMITIVES DE PURGE
  //
  //  POURQUOI TROIS ET PAS UNE : la purge doit pouvoir (a) LISTER des
  //  candidats sans rien écrire, (b) RELIRE une ligne précise juste avant de la
  //  supprimer, (c) SUPPRIMER une ligne désignée par son empreinte. Mélanger
  //  ces trois opérations dans une seule méthode rendrait impossible le mode
  //  simulation en lecture seule, qui est exigé.
  //
  //  ⚠️ CES TROIS MÉTHODES N'EXISTAIENT PAS. Aucune primitive de suppression de
  //     pronostic n'existait dans l'interface du dépôt : `_executeur.delete`
  //     n'était utilisé que pour `elo_ratings`, dans une méthode de test.
  // ══════════════════════════════════════════════════════════════════════════

  /// Liste les pronostics CANDIDATS dont la `date_course` est ANTÉRIEURE à
  /// [avantDate] (format `AAAA-MM-JJ`, comparaison lexicographique = chronologique
  /// sur ce format à largeur fixe).
  ///
  /// ── LECTURE SEULE ABSOLUE ────────────────────────────────────────────────
  ///   Aucune écriture, aucune transaction d'écriture, aucune suppression. Le
  ///   mode simulation s'appuie uniquement sur cette méthode.
  ///
  /// ── PROGRESSION DÉTERMINISTE (exigence « ne pas bloquer les candidats
  ///    suivants ») ─────────────────────────────────────────────────────────
  ///   [apresDate] et [apresEmpreinte] constituent un **curseur d'avancement**.
  ///   La sélection est strictement postérieure au couple
  ///   `(apresDate, apresEmpreinte)`, ordonné par `date_course ASC, empreinte ASC`.
  ///   Conséquence : une page entière de candidats NON admissibles n'empêche
  ///   jamais d'atteindre les suivants, et le parcours ne boucle pas — chaque
  ///   appel reprend strictement après le dernier élément examiné.
  ///
  ///   `null` pour les deux ⇒ premier passage, on repart du début.
  ///
  /// [limite] borne le nombre de lignes rendues. Une valeur ≤ 0 rend une liste
  /// vide.
  ///
  /// Rend une liste vide s'il n'y a rien — jamais `null`. Une erreur SQLite
  /// REMONTE : elle n'est jamais transformée en « plus rien à purger ».
  Future<List<PronosticCandidat>> lireCandidatsPurge({
    required String avantDate,
    String? apresDate,
    String? apresEmpreinte,
    required int limite,
  });

  /// Relit UNE ligne par son `empreinte` EXACTE, ou `null` si elle est absente.
  ///
  /// Utilisée **à l'intérieur** de la transaction de suppression, pour vérifier
  /// que les conditions tiennent encore au moment d'écrire. C'est la réponse au
  /// risque de rendre une décision obsolète entre sa prise et son application.
  Future<PronosticCandidat?> pronosticParEmpreinte(String empreinte);

  /// Supprime UNE ligne désignée par son `empreinte` EXACTE.
  ///
  /// Rend `true` si une ligne a effectivement été supprimée, `false` sinon
  /// (absente, empreinte vide). Ne lève pas sur une ligne absente : l'absence
  /// est un résultat légitime, pas une erreur.
  ///
  /// ⚠️ CETTE MÉTHODE NE VÉRIFIE AUCUNE CONDITION DE CONSERVATION. Elle est
  ///    volontairement « bête » : la vérification appartient à l'appelant, qui
  ///    doit la refaire **sous la même transaction**. La mettre ici donnerait
  ///    l'illusion d'une sécurité que le dépôt ne peut pas fournir (il ne
  ///    connaît ni S2 ni L0).
  Future<bool> supprimerPronosticParEmpreinte(String empreinte);
}

/// Décode un JSON de façon tolérante : renvoie la valeur décodée, ou la chaîne
/// brute si le contenu n'est pas du JSON valide. Une donnée illisible n'est
/// jamais remplacée par du vide : elle est conservée telle quelle (§13).
Object? decoderJsonTolerant(String brut) {
  try {
    return jsonDecode(brut);
  } on FormatException {
    return brut;
  }
}

/// Un pronostic conservé, relu avec son IDENTITÉ DE LIGNE.
///
/// ★ CHANTIER 56 / É1-B — La distinction est le cœur du raccordement :
///   • [empreinte] désigne la LIGNE (colonne `empreinte`, clé primaire) ;
///   • [contenu]   décrit la COURSE (date, réunion, numéro, auteur…).
///
///   Ces deux informations vivent dans deux espaces différents : l'empreinte
///   est un condensé du contenu émis à l'écriture, le contenu porte les
///   composantes d'identité. Aucune ne se déduit de l'autre sans perte — d'où
///   une classe qui les transporte ensemble, plutôt qu'un `Map` non typé dont
///   les clés seraient devinées par chaque appelant.
///
/// Cette classe est en LECTURE SEULE : elle décrit ce qui est stocké, elle ne
/// réécrit rien. Une empreinte absente ou vide rend la ligne non désignable et
/// l'appelant doit l'ignorer — jamais la reconstruire par approximation.
class PronosticConserve {
  /// Valeur de la colonne `empreinte` : identité de la LIGNE.
  final String empreinte;

  /// Valeur de la colonne `contenu` : la connaissance elle-même.
  final String contenu;

  /// Valeur de la colonne `date_course` (`AAAA-MM-JJ`), si elle est renseignée.
  final String? dateCourse;

  /// Valeur de la colonne `cle_course`, si elle est renseignée.
  final String? cleCourse;

  /// Valeur de la colonne `resultat_officiel`, `null` si non rattaché.
  final String? resultatOfficiel;

  /// Valeur de la colonne `cree_le`, si elle est renseignée.
  final String? creeLe;

  const PronosticConserve({
    required this.empreinte,
    required this.contenu,
    this.dateCourse,
    this.cleCourse,
    this.resultatOfficiel,
    this.creeLe,
  });

  /// `true` si cette ligne peut être désignée sans ambiguïté par son empreinte.
  bool get estDesignable => empreinte.trim().isNotEmpty;

  /// `true` si un résultat officiel est DÉJÀ rattaché à cette ligne.
  ///
  /// ⚠️ La réciproque est fausse et ne doit jamais être supposée : `false` ne
  ///    prouve PAS l'absence de résultat officiel. Il peut exister et n'avoir
  ///    pas encore été rattaché (voir la consigne É1 §5).
  bool get aUnResultatRattache {
    final r = resultatOfficiel;
    return r != null && r.trim().isNotEmpty;
  }

  @override
  String toString() =>
      'PronosticConserve(empreinte=$empreinte, dateCourse=$dateCourse, '
      'resultatRattache=$aUnResultatRattache)';
}

// ═══════════════════════════════════════════════════════════════════════════
//  ★ CHANTIER 56 / É1-C — CANDIDAT DE PURGE
// ═══════════════════════════════════════════════════════════════════════════

/// Un pronostic **candidat** à l'examen de purge, relu avec tout ce qui est
/// nécessaire pour décider — et **rien de plus**.
///
/// ── POURQUOI CETTE CLASSE EXISTE ──────────────────────────────────────────
///
///   [PronosticConserve] transporte ce qui suffisait au RACCORDEMENT (É1-B) :
///   empreinte, contenu, date, clé, résultat. La purge a besoin de deux
///   informations supplémentaires, et d'une seule garantie :
///
///     • `archive` — une ligne marquée archive n'est jamais candidate ;
///     • `creeLe` / `dateCourse` — pour établir l'ancienneté sans reconstruire.
///
///   La garantie : cette classe est **en lecture seule**. Aucune décision n'est
///   prise ici, aucun état n'est écrit. Le tri des candidats est fait par
///   l'appelant, à partir de critères qui lui appartiennent.
///
/// ── CE QUE CETTE CLASSE NE PORTE PAS, VOLONTAIREMENT ──────────────────────
///
///   Elle ne porte **pas** la preuve d'admissibilité. C'est une décision qui
///   appartient au service de purge, qui doit consulter quatre sources. Une
///   classe de données du dépôt ne peut pas connaître S2 (SharedPreferences)
///   ni L0 (archives), qui vivent hors de SQLite.
class PronosticCandidat {
  /// Valeur de la colonne `empreinte` : identité de la LIGNE.
  final String empreinte;

  /// Valeur de la colonne `date_course` (`AAAA-MM-JJ`), ou `null`.
  final String? dateCourse;

  /// Valeur de la colonne `cle_course`, ou `null`.
  ///
  /// ⚠️ `[MESURÉ]` `cle_course` n'est **pas** de la forme `R1C1_ddmmyyyy` : c'est
  ///    un condensé `co_<16 hex>` (`identifiants.dart:177`), calculé sur
  ///    `date|R|C|hippodrome` (l'hippodrome étant mis en majuscules). Elle n'est
  ///    donc **pas** décodable, et ne doit JAMAIS servir à reconstruire une
  ///    identité. Le rapprochement passe par le `contenu`.
  final String? cleCourse;

  /// Valeur de la colonne `contenu`, la connaissance elle-même.
  ///
  /// Nécessaire à l'identité : c'est le seul endroit où vivent `dateCourse`,
  /// `reunion` et `course`. Relu tel quel, jamais resérialisé.
  final String contenu;

  /// Valeur de la colonne `resultat_officiel`, ou `null`.
  final String? resultatOfficiel;

  /// Valeur brute de la colonne `archive` : `0` = non archivé.
  final int archive;

  /// Valeur de la colonne `cree_le`.
  final String? creeLe;

  const PronosticCandidat({
    required this.empreinte,
    this.dateCourse,
    this.cleCourse,
    this.contenu = '',
    this.resultatOfficiel,
    this.archive = 0,
    this.creeLe,
  });

  /// `true` si cette ligne peut être désignée sans ambiguïté par son empreinte.
  bool get estDesignable => empreinte.trim().isNotEmpty;

  /// `true` si la ligne est marquée ARCHIVE.
  ///
  /// Une ligne archivée n'est **jamais** candidate à la suppression : le champ
  /// `archive` est un marquage produit par l'application, et le sens qui lui
  /// est donné ici est celui du schéma (`INTEGER NOT NULL DEFAULT 0`).
  bool get estArchivee => archive != 0;

  /// `true` si un résultat officiel non vide est rattaché.
  ///
  /// ⚠️ La réciproque reste fausse : `false` ne prouve pas l'absence.
  bool get aUnResultatRattache {
    final r = resultatOfficiel;
    return r != null && r.trim().isNotEmpty;
  }

  @override
  String toString() => 'PronosticCandidat(empreinte=$empreinte, '
      'dateCourse=$dateCourse, cleCourse=$cleCourse, archive=$archive, '
      'resultatRattache=$aUnResultatRattache)';
}
