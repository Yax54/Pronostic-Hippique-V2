// ═══════════════════════════════════════════════════════════════════════════
//  É3 — LECTURE EXTERNE ÉTENDUE : T−10 ET PARTIELS (L2-3.1 → L2-3.9)
//
//  ── CE QUE CE FICHIER EST ────────────────────────────────────────────────
//
//     Un service ADDITIF. Il n'altère AUCUN fichier de production existant :
//     `depot_pronostics_externes.dart` garde son `conserver()` inchangé, son
//     `kTolerancePublication = 2 min` inchangé, et son JSON persisté sans
//     clé nouvelle. Ce fichier se BRANCHE À CÔTÉ, il ne remplace rien.
//
//  ── CE QUE CE FICHIER N'EST PAS ──────────────────────────────────────────
//
//     ★ Il n'active AUCUNE influence mathématique sur les scores.
//       β = 1, λ = 0, les 18 coefficients externes restent NON ACTIVÉS.
//       Aucun score, aucun critère, aucun poids n'est lu ni écrit ici.
//     ★ Il n'ajoute AUCUNE requête réseau. Il travaille exclusivement sur
//       des valeurs déjà acquises (`acquisLe`, `heureDepart`, `classement`).
//     ★ Il ne touche NI à la contrainte SQLite
//       `UNIQUE(id_pronostic_initial, auteur, classement)`, NI à la table
//       `pronostics` d'É1-É2.
//
//  ── PRINCIPE CENTRAL (ARB-49) ────────────────────────────────────────────
//
//     ★ LE VERROUILLAGE À T−10 PORTE SUR LE PRONOSTIC IA + PMU.
//       Il ne porte JAMAIS sur l'ACQUISITION des données PMU.
//       Conséquence mécanique : ce fichier ne REFUSE aucune acquisition.
//       Il QUALIFIE une acquisition déjà faite. Une donnée reçue après T−10
//       est CONSERVÉE et EXPLOITABLE ; elle est seulement marquée comme non
//       disponible pour le pronostic verrouillé.
//
//  ── TROIS VALEURS, JAMAIS DEUX (exigence §4) ─────────────────────────────
//
//     `true` / `false` / `null`. Une heure de départ inconnue, une preuve
//     temporelle manquante ou une donnée contradictoire ne produisent JAMAIS
//     `true`. Le tri-état n'est pas un confort : c'est ce qui empêche une
//     absence d'information de se déguiser en information favorable.
//
//  Auteur : chantier 56, LOT 2, étape 3. Aucune modification de production.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:convert';

import '../data/connaissances/_adapters/depot_sqlite.dart';

/// Fenêtre de verrouillage du pronostic IA + PMU, avant le départ.
///
/// ★ Cette constante est la SEULE définition de T−10 dans ce fichier. Elle
///   n'est jamais dupliquée en clair dans une condition, de sorte qu'un test
///   puisse la citer et qu'aucune dérive numérique ne soit possible.
const Duration kFenetreVerrouillageT10 = Duration(minutes: 10);

/// Disponibilité d'une acquisition externe vis-à-vis de la fenêtre T−10.
///
/// ★ TROIS ÉTATS, ET RIEN D'AUTRE. Voir l'en-tête : une valeur par défaut
///   `true` serait un mensonge silencieux.
enum DisponibiliteT10 {
  /// `acquisLe <= heureDepart − 10 min`. **L'égalité est admise.**
  disponible,

  /// Le départ est connu et `acquisLe` est POSTÉRIEUR à `heureDepart − 10 min`.
  /// Cela couvre deux situations distinctes, toutes deux certaines :
  ///   · acquisition dans les 10 dernières minutes (trop tard pour le verrou) ;
  ///   · acquisition APRÈS le départ (fuite temporelle avérée).
  indisponible,

  /// Aucune conclusion n'est possible : heure de départ inconnue, instant
  /// d'acquisition inconnu, ou horodatage illisible. **Jamais `disponible`.**
  indetermine,
}

/// Résultat détaillé du calcul de disponibilité.
///
/// Le motif est conservé pour que l'appelant puisse distinguer « trop tard »
/// de « départ inconnu » sans avoir à réinterpréter un booléen.
class VerdictT10 {
  const VerdictT10({
    required this.disponibilite,
    this.margeMinutes,
    this.motif = '',
  });

  final DisponibiliteT10 disponibilite;

  /// `heureDepart − acquisLe`, en minutes entières, quand elle est calculable.
  ///
  /// ⚠️ `inMinutes` TRONQUE vers zéro. Une marge réelle de 9 min 30 s rend
  ///    `9`, et non `10` : la troncature va donc dans le sens SÛR (elle ne
  ///    peut pas faire passer pour éligible une acquisition qui ne l'est pas).
  ///    C'est pourquoi la DÉCISION s'appuie sur la `Duration` comparée à
  ///    [kFenetreVerrouillageT10], et non sur ce nombre — le nombre n'est
  ///    qu'un élément de diagnostic lisible.
  final int? margeMinutes;

  final String motif;

  /// `true` UNIQUEMENT pour [DisponibiliteT10.disponible]. Jamais par défaut.
  bool get estDisponible => disponibilite == DisponibiliteT10.disponible;

  /// `true` quand aucune conclusion n'est possible. Distinct de « non ».
  bool get estIndetermine => disponibilite == DisponibiliteT10.indetermine;

  /// `true` quand l'indisponibilité est CERTAINE (départ connu).
  bool get estIndisponible => disponibilite == DisponibiliteT10.indisponible;

  /// Valeur tri-état destinée à `c56_reference_externe.disponible_avant_t10`.
  ///
  /// Rend `1`, `0` ou `null`. **`null` n'est jamais converti en `0`** : la
  /// colonne est nullable précisément pour porter cette absence.
  int? get valeurColonne => switch (disponibilite) {
        DisponibiliteT10.disponible => 1,
        DisponibiliteT10.indisponible => 0,
        DisponibiliteT10.indetermine => null,
      };

  @override
  String toString() => 'VerdictT10(${disponibilite.name}'
      '${margeMinutes == null ? '' : ', marge=$margeMinutes min'}'
      '${motif.isEmpty ? '' : ', $motif'})';
}

/// Calcule la disponibilité d'une acquisition vis-à-vis de T−10.
///
/// ── LA CONDITION, ÉCRITE UNE SEULE FOIS ─────────────────────────────────
///
///     disponible  ⇔  heureDepart.difference(acquisLe) >= 10 min
///     équivalent à  acquisLe <= heureDepart − 10 min
///
///   La forme retenue est `difference(...) >= kFenetreVerrouillageT10`, qui
///   rend l'ÉGALITÉ vraie (marge exactement 10 min ⇒ disponible), conformément
///   à l'exigence « égalité à T−10 admissible ».
///
///   ⚠️ La v1 de ce calcul (formule inversée) annonçait éligible un pronostic
///      acquis APRÈS le départ. Le test T1 du fichier de tests du présent
///      service échouerait sur cette formule inversée : c'est sa raison d'être.
///
/// ── FUSEAUX HORAIRES ────────────────────────────────────────────────────
///
///   Les deux arguments doivent être des INSTANTS ABSOLUS. La comparaison
///   `difference` porte sur l'instant, jamais sur l'heure murale : elle est
///   donc correcte en heure d'hiver (+1) comme en heure d'été (+2), et
///   indépendante du fuseau de l'appareil. La conversion d'une heure murale
///   PMU vers un instant absolu relève de la chaîne `fuseau_paris.dart`
///   (corrigée et testée) : ce fichier ne réimplémente AUCUNE conversion.
VerdictT10 calculerDisponibiliteT10({
  required DateTime? acquisLe,
  required DateTime? heureDepart,
}) {
  // ── Cas 1 : l'instant d'acquisition est inconnu. ────────────────────────
  //    Aucune preuve ⇒ aucune conclusion. Surtout pas « disponible ».
  if (acquisLe == null) {
    return const VerdictT10(
      disponibilite: DisponibiliteT10.indetermine,
      motif: 'instant d\'acquisition inconnu',
    );
  }

  // ── Cas 2 : l'heure de départ est inconnue. ─────────────────────────────
  //    Exigence explicite : ne JAMAIS produire `true`. On ne remplace pas
  //    l'heure manquante par l'heure courante (ce serait antidataire ou
  //    postdataire selon le sens, et dans tous les cas inventer).
  if (heureDepart == null) {
    return const VerdictT10(
      disponibilite: DisponibiliteT10.indetermine,
      motif: 'heure de départ inconnue',
    );
  }

  final Duration marge = heureDepart.difference(acquisLe);

  // ── Cas 3 : acquisition postérieure au départ. ──────────────────────────
  //    Indisponibilité CERTAINE (fuite temporelle). On la distingue du
  //    « trop tard mais avant le départ » uniquement par le motif, le verdict
  //    restant `indisponible` dans les deux cas.
  if (marge.isNegative) {
    return VerdictT10(
      disponibilite: DisponibiliteT10.indisponible,
      margeMinutes: marge.inMinutes,
      motif: 'acquisition postérieure au départ '
          '(${-marge.inMinutes} min après)',
    );
  }

  // ── Cas 4 : la fenêtre est-elle respectée ? ─────────────────────────────
  //    `>=` et non `>` : l'égalité exacte T−10 est ADMISE.
  if (marge >= kFenetreVerrouillageT10) {
    return VerdictT10(
      disponibilite: DisponibiliteT10.disponible,
      margeMinutes: marge.inMinutes,
      motif: 'acquise ${marge.inMinutes} min avant le départ',
    );
  }

  // ── Cas 5 : départ connu, acquisition dans les 10 dernières minutes. ────
  return VerdictT10(
    disponibilite: DisponibiliteT10.indisponible,
    margeMinutes: marge.inMinutes,
    motif: 'acquise seulement ${marge.inMinutes} min avant le départ '
        '(< ${kFenetreVerrouillageT10.inMinutes} min)',
  );
}

// ═══════════════════════════════════════════════════════════════════════════
//  PARTIELS ET PROFONDEUR (L2-3.2)
// ═══════════════════════════════════════════════════════════════════════════

/// État d'un classement externe. CINQ valeurs distinctes (exigence §5).
///
/// ★ La distinction n'est pas cosmétique. « Partiel » et « indisponible »
///   appellent des traitements opposés : un classement partiel CONTIENT de
///   l'information exploitable (les rangs connus), une absence n'en contient
///   aucune. Les confondre reviendrait soit à perdre les rangs connus, soit
///   à inventer des rangs manquants.
enum EtatClassementExterne {
  /// Le classement couvre exactement tous les partants.
  complet,

  /// Le classement couvre une PARTIE des partants (`profondeur` < total).
  /// Les chevaux non cités n'ont **aucune** information — ni bonne ni
  /// mauvaise.
  partiel,

  /// Aucun classement n'a été publié. Absence normale, jamais bloquante.
  indisponible,

  /// Le classement est incohérent (doublon, numéro hors champ, plus de rangs
  /// que de partants, numéro non strictement positif) : il est REJETÉ en
  /// entier plutôt que corrigé.
  invalide,

  /// Le classement est bien formé, mais sa preuve temporelle est absente ou
  /// indéterminée : on ne peut pas dire s'il était disponible avant T−10.
  temporellementIndetermine,
}

/// Un classement externe qualifié.
///
/// ── RÈGLE ABSOLUE SUR LES ABSENTS (§5) ──────────────────────────────────
///
///   « Un cheval absent d'un classement partiel ne doit pas recevoir
///     artificiellement une information défavorable. »
///
///   C'est pourquoi [rangDe] rend `null` pour un cheval absent, et NON un
///   rang lointain, et pourquoi aucun getter de ce fichier ne fabrique de
///   valeur par défaut.
class ClassementExterneQualifie {
  ClassementExterneQualifie({
    required this.etat,
    required this.rangs,
    required this.nombrePartants,
    required this.verdictT10,
    this.motifInvalidite = '',
  });

  final EtatClassementExterne etat;

  /// Numéro de partant → rang (1 = tête de sélection).
  ///
  /// ⚠️ Ne contient QUE les partants réellement cités par la source. Aucune
  ///    entrée n'est ajoutée pour les absents.
  final Map<int, int> rangs;

  /// Nombre total de partants de la course, tel que connu de l'appelant.
  /// `null` si inconnu — auquel cas la profondeur ne peut pas être comparée
  /// et l'état ne peut pas être déclaré `complet` sans preuve.
  final int? nombrePartants;

  final VerdictT10 verdictT10;
  final String motifInvalidite;

  /// Profondeur réelle : nombre de chevaux effectivement classés.
  ///
  /// ★ C'est le seul sens de `profondeur` retenu ici : la LONGUEUR du
  ///   classement publié. Une profondeur n'est jamais déduite du nombre de
  ///   partants, qui est une donnée indépendante.
  int get profondeur => rangs.length;

  /// Le classement est-il partiel ?
  ///
  /// `true` seulement si le total est CONNU et que la profondeur est
  /// strictement inférieure. Un total inconnu ne rend pas « partiel » : il
  /// rend l'état indéterminable, ce qui est différent et ne doit pas être
  /// déguisé en partiel.
  bool get estPartiel =>
      nombrePartants != null && profondeur > 0 && profondeur < nombrePartants!;

  /// Rang d'un cheval, ou `null` s'il n'est pas cité.
  ///
  /// ★ AUCUNE valeur défavorable n'est fabriquée pour un absent. Un `null`
  ///   se propage et oblige l'appelant à traiter l'absence comme une absence.
  int? rangDe(int numero) => rangs[numero];

  /// `true` si le cheval est cité par la source.
  bool estCite(int numero) => rangs.containsKey(numero);

  Map<String, Object?> toMap() => <String, Object?>{
        'etat': etat.name,
        'rangs': rangs,
        'profondeur': profondeur,
        'nombre_partants': nombrePartants,
        'est_partiel': estPartiel,
        'disponibilite_t10': verdictT10.disponibilite.name,
        'marge_minutes': verdictT10.margeMinutes,
        if (motifInvalidite.isNotEmpty) 'motif_invalidite': motifInvalidite,
      };

  @override
  String toString() => 'ClassementExterneQualifie(${etat.name}, '
      'profondeur=$profondeur/${nombrePartants ?? "?"}, '
      '${verdictT10.disponibilite.name})';
}

/// Qualifie un classement externe brut.
///
/// Le classement est fourni dans l'ordre publié (1 = tête). Aucune valeur
/// n'est complétée, aucun rang n'est inventé, aucun tri n'est imposé : l'ordre
/// publié EST le classement.
///
/// ── ORDRE DE PRIORITÉ DES VERDICTS ──────────────────────────────────────
///
///   1. **Invalide** d'abord : un classement mal formé ne peut pas être
///      qualifié temporellement de façon utile — sa forme est le problème.
///   2. **Temporellement indéterminé** ensuite : forme correcte, preuve
///      temporelle absente.
///   3. **Indisponible** : aucune source.
///   4. **Complet** / **partiel** : forme et temps exploitables.
ClassementExterneQualifie qualifierClassementExterne({
  required List<int>? classement,
  required int? nombrePartants,
  required DateTime? acquisLe,
  required DateTime? heureDepart,
}) {
  final VerdictT10 verdict = calculerDisponibiliteT10(
    acquisLe: acquisLe,
    heureDepart: heureDepart,
  );

  // ── 1. Absence pure : ce n'est pas une erreur. ──────────────────────────
  if (classement == null || classement.isEmpty) {
    return ClassementExterneQualifie(
      etat: EtatClassementExterne.indisponible,
      rangs: const <int, int>{},
      nombrePartants: nombrePartants,
      verdictT10: verdict,
    );
  }

  // ── 2. Contrôles de forme. Un seul échec ⇒ REJET EN ENTIER. ─────────────
  String motif = '';

  final Set<int> vus = <int>{};
  for (final n in classement) {
    if (n <= 0) {
      motif = 'numéro non strictement positif ($n)';
      break;
    }
    if (nombrePartants != null && n > nombrePartants) {
      motif = 'numéro $n hors champ ($nombrePartants partants)';
      break;
    }
    if (!vus.add(n)) {
      motif = 'numéro $n présent deux fois';
      break;
    }
  }
  if (motif.isEmpty &&
      nombrePartants != null &&
      classement.length > nombrePartants) {
    motif = '${classement.length} rangs pour $nombrePartants partants';
  }

  if (motif.isNotEmpty) {
    return ClassementExterneQualifie(
      etat: EtatClassementExterne.invalide,
      rangs: const <int, int>{},
      nombrePartants: nombrePartants,
      verdictT10: verdict,
      motifInvalidite: motif,
    );
  }

  // ── 3. Forme valide : construction des rangs RÉELLEMENT cités. ──────────
  final Map<int, int> rangs = <int, int>{};
  for (var i = 0; i < classement.length; i++) {
    rangs[classement[i]] = i + 1;
  }

  // ── 4. Preuve temporelle absente ⇒ indéterminé, pas « partiel ». ────────
  if (verdict.estIndetermine) {
    return ClassementExterneQualifie(
      etat: EtatClassementExterne.temporellementIndetermine,
      rangs: rangs,
      nombrePartants: nombrePartants,
      verdictT10: verdict,
    );
  }

  // ── 5. Complet ou partiel, selon la comparaison de la profondeur. ───────
  //    Un total INCONNU empêche de déclarer « complet » : on ne peut que
  //    constater la profondeur. L'état retenu est alors `partiel` au sens
  //    « non démontré complet » ? NON — ce serait une affirmation. On
  //    conserve `complet` uniquement sur preuve ; sinon `partiel` exige un
  //    total connu. Sans total connu, l'état reste `partiel` NON AFFIRMABLE.
  final bool totalConnu = nombrePartants != null;
  final bool complet = totalConnu && rangs.length == nombrePartants;

  return ClassementExterneQualifie(
    etat:
        complet ? EtatClassementExterne.complet : EtatClassementExterne.partiel,
    rangs: rangs,
    nombrePartants: nombrePartants,
    verdictT10: verdict,
  );
}

// ═══════════════════════════════════════════════════════════════════════════
//  PERSISTANCE — `c56_reference_externe` (L2-3.3, ARB-17)
// ═══════════════════════════════════════════════════════════════════════════

/// Issue d'une tentative de conservation d'une référence externe.
enum IssueReferenceExterne {
  /// La ligne a été écrite. Première acquisition de ce triplet.
  ecrite,

  /// Le triplet `(id_pronostic_initial, auteur, classement)` existait déjà et
  /// la nouvelle acquisition n'apporte RIEN : aucun écrasement, aucune
  /// écriture. `acquis_le` de la ligne d'origine est INTACT.
  doublonTechnique,

  /// Le triplet existait déjà, mais la nouvelle acquisition apporte une
  /// information temporelle UTILE (typiquement : un report de course qui
  /// change l'heure de départ applicable). La ligne d'origine est CONSERVÉE
  /// telle quelle — `acquis_le` n'est jamais écrasé — et l'appelant est
  /// informé pour que la RELECTURE recalcule l'éligibilité.
  nouvelleAcquisitionUtile,

  /// Refus : le triplet n'est pas exploitable (identifiant de pronostic
  /// absent, auteur vide, classement vide).
  refusee,

  /// Le dépôt est indisponible. Aucune conclusion, rien n'est écrit.
  depotIndisponible,
}

/// Résultat d'une conservation, jamais silencieux.
class ResultatReferenceExterne {
  const ResultatReferenceExterne({
    required this.issue,
    this.id,
    this.acquisLeConserve,
    this.detail = '',
  });

  final IssueReferenceExterne issue;
  final String? id;

  /// Instant d'acquisition RÉELLEMENT conservé en base après l'opération.
  ///
  /// ★ Pour [IssueReferenceExterne.doublonTechnique] et
  ///   [IssueReferenceExterne.nouvelleAcquisitionUtile], c'est celui de la
  ///   ligne d'ORIGINE, pas celui de la nouvelle acquisition. C'est la
  ///   garantie observable qu'aucun `acquis_le` n'a été écrasé.
  final DateTime? acquisLeConserve;

  final String detail;

  @override
  String toString() => 'ResultatReferenceExterne(${issue.name}'
      '${id == null ? '' : ', id=$id'}'
      '${detail.isEmpty ? '' : ', $detail'})';
}

/// Construit l'identifiant déterministe d'une référence externe.
///
/// Le triplet est encodé, jamais haché : l'identifiant reste lisible et
/// vérifiable par une requête SQL directe, ce qui permet à une contre-épreuve
/// de le confronter sans rejouer la fonction.
String identifiantReferenceExterne({
  required String idPronosticInitial,
  required String auteur,
  required String classementCle,
}) {
  final String base = <String>[
    idPronosticInitial,
    auteur.trim().toUpperCase(),
    classementCle,
  ].join('|');
  // Encodage réversible : on veut pouvoir DÉBOGUER l'identifiant.
  return 're_${base64Url.encode(utf8.encode(base)).replaceAll('=', '')}';
}

/// Clé canonique d'un classement, utilisée dans le triplet UNIQUE.
///
/// ⚠️ L'ORDRE est significatif : `[3,1,2]` et `[1,2,3]` sont deux classements
///    DIFFÉRENTS. Les trier produirait une collision entre deux avis opposés
///    — exactement le défaut à ne pas commettre.
String cleClassement(List<int> classement) => classement.join(',');

// ═══════════════════════════════════════════════════════════════════════════
//  DEPOT DES REFERENCES EXTERNES — c56_reference_externe (ARB-17)
// ═══════════════════════════════════════════════════════════════════════════

/// Conserve et relit les références externes dans `c56_reference_externe`.
///
/// ── CONTRAINTE SQLITE — NON MODIFIÉE ────────────────────────────────────
///
///   `UNIQUE (id_pronostic_initial, auteur, classement)` — **sans**
///   `acquis_le`, exactement telle que le schéma la déclare. Cette classe ne
///   modifie NI la contrainte NI la structure : elle s'y CONFORME.
///
///   Conséquence directe, et c'est le cœur d'ARB-17 : deux acquisitions du
///   MÊME triplet `(pronostic, auteur, classement)` ne peuvent pas produire
///   deux lignes. Il faut donc décider explicitement quoi faire de la
///   seconde — et la seule réponse interdite est l'écrasement silencieux de
///   `acquis_le`.
///
/// ── TROIS ISSUES, JAMAIS UNE ÉCRASEMENT ─────────────────────────────────
///
///   · `ecrite`                     — première acquisition du triplet.
///   · `doublonTechnique`           — même triplet, RIEN de nouveau.
///                                    Aucune écriture. La preuve temporelle
///                                    d'origine reste INTACTE.
///   · `nouvelleAcquisitionUtile`   — même triplet, mais l'heure de départ
///                                    applicable a CHANGÉ (report). On ne
///                                    réécrit pas : on le signale, pour que
///                                    la relecture recalcule l'éligibilité
///                                    contre le nouvel horaire.
///
///   ★ Pourquoi ne pas réécrire dans le troisième cas : `acquis_le` est la
///     PREUVE. L'écraser remplacerait un fait par un autre fait, et l'on
///     perdrait la possibilité de savoir que la donnée existait déjà avant.
///     La ligne d'origine porte déjà le classement — qui est identique par
///     construction. Seule l'ÉLIGIBILITÉ doit être recalculée, et elle l'est
///     à la lecture, à partir de `acquis_le` (conservé) et de l'heure de
///     départ COURANTE. Aucune donnée n'est donc perdue.
class DepotReferencesExternes {
  final DepotSqlite depot;

  const DepotReferencesExternes(this.depot);

  /// Conserve une référence externe.
  ///
  /// [acquisLe] est l'instant d'ACQUISITION réel (notre horloge). Il n'est
  /// jamais remplacé par `DateTime.now()` ici : l'appelant le fournit, ce qui
  /// rend la fonction testable sans manipuler l'horloge du système et
  /// interdit toute antidatation accidentelle par un défaut implicite.
  Future<ResultatReferenceExterne> conserver({
    required String idPronosticInitial,
    required String auteur,
    required List<int> classement,
    required DateTime acquisLe,
    required String libelleSource,
    required String empreinteOrigine,
    DateTime? heureDepart,
    int? nombrePartants,
    String motifEcart = '',
  }) async {
    // ── Refus d'entrée : rien n'est complété. ──────────────────────────────
    if (idPronosticInitial.trim().isEmpty ||
        auteur.trim().isEmpty ||
        classement.isEmpty) {
      return const ResultatReferenceExterne(
        issue: IssueReferenceExterne.refusee,
        detail: 'identifiant, auteur ou classement manquant',
      );
    }

    final String cle = cleClassement(classement);
    final String id = identifiantReferenceExterne(
      idPronosticInitial: idPronosticInitial,
      auteur: auteur,
      classementCle: cle,
    );

    final VerdictT10 verdict = calculerDisponibiliteT10(
      acquisLe: acquisLe,
      heureDepart: heureDepart,
    );

    try {
      // ── Ligne existante ? Le triplet, pas l'identifiant seul. ────────────
      //    On interroge sur le TRIPLET pour que la lecture reste correcte
      //    même si l'identifiant avait été calculé autrement par une version
      //    antérieure.
      final List<Map<String, Object?>> existantes =
          await depot.requeteBruteParametree(
        'SELECT id, acquis_le, heure_depart FROM c56_reference_externe '
        'WHERE id_pronostic_initial = ? AND auteur = ? AND classement = ?',
        <Object?>[
          idPronosticInitial,
          auteur.trim().toUpperCase(),
          cle,
        ],
      );

      if (existantes.isNotEmpty) {
        final Map<String, Object?> ligne = existantes.first;
        final DateTime? acquisConserve =
            DateTime.tryParse('${ligne['acquis_le'] ?? ''}')?.toUtc();
        final String heureConservee = '${ligne['heure_depart'] ?? ''}';
        final String heureNouvelle =
            heureDepart?.toUtc().toIso8601String() ?? '';

        // ── Même triplet ET même heure de départ ⇒ doublon technique. ─────
        if (heureConservee == heureNouvelle) {
          return ResultatReferenceExterne(
            issue: IssueReferenceExterne.doublonTechnique,
            id: '${ligne['id'] ?? id}',
            acquisLeConserve: acquisConserve,
            detail: 'triplet déjà conservé, aucune écriture',
          );
        }

        // ── Même triplet MAIS heure différente ⇒ report de course. ────────
        //    Aucune écriture : l'éligibilité est recalculée à la lecture.
        return ResultatReferenceExterne(
          issue: IssueReferenceExterne.nouvelleAcquisitionUtile,
          id: '${ligne['id'] ?? id}',
          acquisLeConserve: acquisConserve,
          detail: 'heure de départ modifiée : éligibilité à recalculer '
              '(« $heureConservee » → « $heureNouvelle »)',
        );
      }

      // ── Première acquisition du triplet : on écrit. ─────────────────────
      await depot.executerSqlParametre(
        'INSERT INTO c56_reference_externe '
        '(id, id_pronostic_initial, auteur, classement, acquis_le, '
        ' heure_depart, preuve_temporelle, disponible_avant_t10, '
        ' marge_minutes, libelle_source, retenu, motif_ecart, '
        ' empreinte_origine, cree_le) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        <Object?>[
          id,
          idPronosticInitial,
          auteur.trim().toUpperCase(),
          cle,
          acquisLe.toUtc().toIso8601String(),
          heureDepart?.toUtc().toIso8601String(),
          // Preuve temporelle : nommée d'après le verdict, jamais inventée.
          switch (verdict.disponibilite) {
            DisponibiliteT10.disponible => 'acquisition_avant_t10',
            DisponibiliteT10.indisponible => 'acquisition_apres_t10',
            DisponibiliteT10.indetermine => 'temporellement_indetermine',
          },
          // ★ `null` reste `null` : la colonne est nullable pour cela.
          verdict.valeurColonne,
          verdict.margeMinutes,
          libelleSource.trim(),
          // `retenu` : une référence est conservée, donc retenue. Une
          // référence NON retenue relève d'une décision d'É5, non d'É3.
          1,
          motifEcart.isEmpty ? null : motifEcart,
          empreinteOrigine,
          DateTime.now().toUtc().toIso8601String(),
        ],
      );

      return ResultatReferenceExterne(
        issue: IssueReferenceExterne.ecrite,
        id: id,
        acquisLeConserve: acquisLe.toUtc(),
        detail: verdict.toString(),
      );
    } catch (e) {
      // ── Aucun échec silencieux. ─────────────────────────────────────────
      return ResultatReferenceExterne(
        issue: IssueReferenceExterne.depotIndisponible,
        detail: 'écriture impossible : $e',
      );
    }
  }

  /// Relit les références d'un pronostic initial.
  ///
  /// ★ L'éligibilité T−10 est RECALCULÉE ici, à partir de `acquis_le`
  ///   CONSERVÉ et de l'heure de départ COURANTE passée par l'appelant. C'est
  ///   ce qui rend un report de course correct : un `disponible_avant_t10`
  ///   figé à l'écriture peut devenir faux, et la vérité est celle du calcul,
  ///   pas celle de la colonne.
  Future<List<Map<String, Object?>>> relire({
    required String idPronosticInitial,
    DateTime? heureDepartCourante,
  }) async {
    try {
      final List<Map<String, Object?>> lignes =
          await depot.requeteBruteParametree(
        'SELECT id, auteur, classement, acquis_le, heure_depart, '
        '       preuve_temporelle, disponible_avant_t10, marge_minutes, '
        '       libelle_source, retenu, empreinte_origine '
        'FROM c56_reference_externe WHERE id_pronostic_initial = ? '
        'ORDER BY auteur, classement',
        <Object?>[idPronosticInitial],
      );

      final List<Map<String, Object?>> out = <Map<String, Object?>>[];
      for (final l in lignes) {
        final DateTime? acquis = DateTime.tryParse('${l['acquis_le'] ?? ''}');
        // Heure applicable : celle fournie par l'appelant (la PLUS récente
        // connue), sinon celle conservée avec la ligne.
        final DateTime? depart = heureDepartCourante ??
            DateTime.tryParse('${l['heure_depart'] ?? ''}');

        final VerdictT10 recalcule = calculerDisponibiliteT10(
          acquisLe: acquis,
          heureDepart: depart,
        );

        out.add(<String, Object?>{
          ...l,
          // Valeur FIGÉE à l'écriture (conservée pour l'audit).
          'disponible_avant_t10_fige': l['disponible_avant_t10'],
          // Valeur RECALCULÉE (celle qui fait foi pour le verrou).
          'disponible_avant_t10': recalcule.valeurColonne,
          'disponibilite_recalculee': recalcule.disponibilite.name,
          'marge_minutes_recalculee': recalcule.margeMinutes,
        });
      }
      return out;
    } catch (_) {
      return const <Map<String, Object?>>[];
    }
  }
}
