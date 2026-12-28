// ═══════════════════════════════════════════════════════════════════════════
//  date_utils.dart — Helpers date stables v10.76
//
//  Règle : toutes les comparaisons de dates dans l'app (IA Stats, Calendrier,
//  Mémoire IA, Précision par type) doivent passer par ces helpers.
//  Aucun écran ne doit comparer des dates localement sans ces fonctions.
// ═══════════════════════════════════════════════════════════════════════════

/// Retourne le début de journée (minuit) d'une date donnée.
DateTime debutJour(DateTime d) => DateTime(d.year, d.month, d.day);

/// ★ MANDAT 22/12 (correction 6) — JOUR CIVIL, PAS « 24 HEURES PLUS TÔT ».
///
/// DÉFAUT MESURÉ (reproduit en fuseau Europe/Paris) :
///   `instant.subtract(Duration(days: j))` retire exactement `24 h × j` à un
///   instant LOCAL. Aux deux changements d'heure, la veille civile n'est donc
///   PAS atteinte :
///     • 30/03/2026 à 00 h 30 → 28/03 à 23 h 30  (veille attendue : 29/03)
///     • 25/10/2026 à 23 h 30 → 25/10 à 00 h 30  (veille attendue : 24/10)
///   Le statut de fichier, les fichiers lus et la date transmise à
///   `analyseJourneeComplete()` portaient donc le MAUVAIS jour, deux fois par an.
///
/// CORRECTION — un seul calcul, celui déjà utilisé partout dans le projet
///   (`DateTime(d.year, d.month, d.day)` puis `day - j`) : le constructeur
///   [DateTime] normalise les débordements de mois et d'année, et rend donc une
///   date CIVILE exacte, indépendante du décalage horaire.
///
/// La valeur rendue est minuit LOCAL du jour civil visé, comme [debutJour].
/// [instant] est une référence (l'heure courante en production, une valeur
/// fixée en test) ; [decalageJours] est le nombre de jours civils à retirer
/// (0 = aujourd'hui, 1 = veille civile, 2 = avant-veille civile).
DateTime jourCivil(DateTime instant, int decalageJours) =>
    DateTime(instant.year, instant.month, instant.day - decalageJours);

/// Retourne la fin de journée (23:59:59.999) d'une date donnée.
DateTime finJour(DateTime d) =>
    DateTime(d.year, d.month, d.day, 23, 59, 59, 999);

/// Retourne la date de référence stable pour un pronostic ou une course.
/// Priorité : dateCourse > datePronostic > dateAnalyse > now.
/// Normalise au jour (sans heure) pour comparaisons stables.
DateTime dateFiltreStable({
  DateTime? dateCourse,
  DateTime? datePronostic,
  DateTime? dateAnalyse,
}) {
  final d = dateCourse ?? datePronostic ?? dateAnalyse ?? DateTime.now();
  return DateTime(d.year, d.month, d.day);
}

/// Vérifie si une date se trouve dans une période [debut, fin] incluse.
/// Utilise des comparaisons au jour près (sans heure) pour la stabilité.
bool dateDansPeriodeStable({
  required DateTime date,
  required DateTime debut,
  required DateTime fin,
}) {
  final d     = DateTime(date.year, date.month, date.day);
  final start = DateTime(debut.year, debut.month, debut.day);
  final end   = DateTime(fin.year, fin.month, fin.day, 23, 59, 59, 999);
  return !d.isBefore(start) && !d.isAfter(end);
}

/// Vérifie si une date correspond à aujourd'hui.
bool estAujourdhui(DateTime date) {
  final now = DateTime.now();
  return date.year == now.year &&
      date.month == now.month &&
      date.day == now.day;
}

/// Vérifie si une date se trouve dans les N derniers jours (depuis aujourd'hui).
///
/// ★ MANDAT 22/12 (correction 6) — la borne basse est désormais un JOUR CIVIL
/// (`jourCivil`, jour − (nbJours − 1)). L'ancien
/// `DateTime.now().subtract(Duration(days: nbJours - 1))` retirait 24 h × n à
/// un instant local et décalait donc la fenêtre d'un jour aux deux changements
/// d'heure. « N derniers jours » = aujourd'hui + les N−1 jours civils
/// précédents, ce que la correction rend exact en toute saison.
bool estDansLesNDerniersjours(DateTime date, int nbJours) {
  final maintenant = DateTime.now();
  final debut = jourCivil(maintenant, nbJours - 1);
  final fin   = finJour(maintenant);
  return dateDansPeriodeStable(date: date, debut: debut, fin: fin);
}

// ═══════════════════════════════════════════════════════════════════════════
//  ★ A-2 — Extraction de la date RÉELLE d'une courseKey
//
//  POURQUOI : `IaMemoryService.enregistrerPronosticsPremiumDuJour()` rangeait
//  chaque entrée premium sous `_todayKey()` (date du TÉLÉPHONE) alors que le
//  lecteur `donneesCalendrierJour()` (ia_memory_service.dart:856) lit sous la
//  date du PRONOSTIC. Quand les deux divergent, l'entrée existe sur le disque
//  mais n'est jamais lue → perte silencieuse et définitive de l'étoile ⭐.
//
//  CE QUE FONT CES FONCTIONS : elles extraient la date portée par la clé
//  elle-même, et REFUSENT tout ce qui n'est pas une date calendaire réelle.
//  Aucune date de remplacement n'est jamais fabriquée (§ « ne jamais inventer
//  une étoile ») : en cas de doute, on retourne `null`.
//
//  CE QU'ELLES NE FONT PAS :
//    • elles ne modifient AUCUNE clé : l'identité complète (`courseKey`, y
//      compris ses suffixes) est préservée telle quelle par l'appelant, ce qui
//      maintient la correspondance exacte avec `_pronostics` et les résultats
//      (`_estPremiumExactGagnantStrict` compare `premium.courseKey` à
//      `prono.courseKey`, ia_memory_service.dart:5470) ;
//    • elles n'imposent aucun plancher/plafond d'ANNÉE : ce serait une règle
//      inventée. Seule la validité CALENDAIRE est contrôlée ;
//    • un suffixe (`_ia`, `_<millisecondes>` — voir alert_service.dart:713) est
//      TOLÉRÉ et non rejeté : une clé légitime ne doit pas être écartée parce
//      qu'elle porte un suffixe.
// ═══════════════════════════════════════════════════════════════════════════

/// `R{numR}C{numC}_{JJMMAAAA}[_suffixe]` — format produit par `buildCourseKey()`
/// (arrivee_reelle_widget.dart:24) et par `TrackedCourse.key` (alert_service.dart:2936).
final RegExp _reCourseKeyDdMmYyyy =
    RegExp(r'^R(\d+)C(\d+)_(\d{2})(\d{2})(\d{4})(?:_.*)?$');

/// `R{numR}C{numC}_{AAAA-MM-JJ}[_suffixe]` — format ISO déjà présent dans les
/// données et les tests (v26/v27 utilisent `R1C1_2026-01-05`).
final RegExp _reCourseKeyIso =
    RegExp(r'^R(\d+)C(\d+)_(\d{4})-(\d{2})-(\d{2})(?:_.*)?$');

/// Valide une date de course au format `djmmaaaa` (ex. `23042026`).
///
/// Refuse tout ce qui n'est pas une date RÉELLE du calendrier grégorien.
/// Aucune tolérance : `31022026`, `29022025`, `32012026`, `''`, `abcdefgh`
/// sont tous rejetés.
///
/// ⚠️ Le constructeur Dart est `DateTime(année, mois, jour)` — l'ordre des
///    arguments est impératif. Une inversion mois/jour ferait passer `23042026`
///    pour le 23ᵉ mois (normalisé silencieusement) et le contrôle par
///    aller-retour est justement là pour l'attraper.
bool estDateCourseCalendaireValide(String dateCoursedjmmaaaa) {
  final s = dateCoursedjmmaaaa;
  if (s.length != 8) return false;
  if (!RegExp(r'^\d{8}$').hasMatch(s)) return false;

  final jour  = int.parse(s.substring(0, 2));
  final mois  = int.parse(s.substring(2, 4));
  final annee = int.parse(s.substring(4, 8));

  // Bornes explicites — redondantes avec le contrôle par aller-retour, mais
  // conservées pour l'auditabilité (une valeur hors bornes est normalisée en
  // silence par DateTime : `DateTime(2026, 32, 1)` → 2027-08-01).
  if (mois < 1 || mois > 12) return false;
  if (jour < 1 || jour > 31) return false;

  // Contrôle par ALLER-RETOUR : la seule façon fiable de rejeter 31/02,
  // 29/02 d'une année non bissextile, etc.
  final reconstruite = DateTime(annee, mois, jour);
  return reconstruite.year == annee &&
      reconstruite.month == mois &&
      reconstruite.day == jour;
}

/// Extrait la date RÉELLE portée par une `courseKey`.
///
/// Retourne la date au format `YYYY-MM-DD` — exactement le format de clé du
/// lecteur (`donneesCalendrierJour`, ia_memory_service.dart:856) et de
/// `premiumsPourDate()` (ia_memory_service.dart:5561).
///
/// Retourne `null` si la clé ne porte pas de date calendairement valide.
/// **Aucune date de remplacement n'est jamais produite.**
///
/// Formats acceptés (les deux réellement présents dans les données) :
///   • `R1C5_23042026`            → `2026-04-23`
///   • `R99C1005_23042026_ia`     → `2026-04-23`  (suffixe toléré)
///   • `R4C7_23042026_1745000…`   → `2026-04-23`  (suffixe toléré)
///   • `R1C1_2026-01-05`          → `2026-01-05`  (ISO)
///
/// Rejetés : `R1C3_` (dateStr vide), `R1C3`, `KEY_PERSONNALISEE`,
/// `R1C1_31022026`, `R1C1_29022025`, `R1C1_32012026`.
///
/// La clé n'est JAMAIS réécrite : seule sa date est lue.
String? dateDepuisCourseKey(String courseKey) {
  final cle = courseKey.trim();
  if (cle.isEmpty) return null;

  // Format principal : djmmaaaa
  final m = _reCourseKeyDdMmYyyy.firstMatch(cle);
  if (m != null) {
    final dd = m.group(3)!;
    final mm = m.group(4)!;
    final aaaa = m.group(5)!;
    if (!estDateCourseCalendaireValide('$dd$mm$aaaa')) return null;
    return '$aaaa-$mm-$dd';
  }

  // Format ISO : aaaa-mm-jj (déjà présent dans les données v26/v27)
  final mIso = _reCourseKeyIso.firstMatch(cle);
  if (mIso != null) {
    final aaaa = mIso.group(3)!;
    final mm = mIso.group(4)!;
    final dd = mIso.group(5)!;
    if (!estDateCourseCalendaireValide('$dd$mm$aaaa')) return null;
    return '$aaaa-$mm-$dd';
  }

  return null;
}

// ═══════════════════════════════════════════════════════════════════════════
//  ★ BLOC 3 / LOT 2 — A45 : CONVERSION DE DATE CENTRALISÉE
//
//  Trois formats de date coexistent dans l'application : `JJMMAAAA` (clés de
//  course et `PmuReunion.dateStr`), `AAAA-MM-JJ` (ISO, `UserPrediction.dateStr`
//  écrit par `bet_bottom_sheet`) et `DateTime`. Chaque écran refaisait sa
//  propre conversion — ou l'oubliait, d'où les corrélations sans date (A05/A29).
//
//  Les fonctions ci-dessous sont les SEULES conversions autorisées. Elles sont
//  PURES (aucun import, aucune dépendance), donc sans cycle possible.
//
//  RÈGLE ABSOLUE : aucune date n'est jamais inventée. Une entrée vide,
//  malformée ou calendairement impossible rend `null`.
// ═══════════════════════════════════════════════════════════════════════════

/// Convertit une date écrite en `AAAA-MM-JJ` OU en `JJMMAAAA` vers `JJMMAAAA`.
///
/// Rend `null` si la chaîne ne porte pas une date calendaire VALIDE.
/// `[MESURÉ]` les deux formats sont réellement présents dans les données :
/// `UserPrediction.dateStr` est écrit en ISO par `bet_bottom_sheet`,
/// `TrackedCourse.key` en `JJMMAAAA`, et d'anciens enregistrements portent
/// encore `JJMMAAAA` dans `dateStr`.
String? jjmmaaaaDepuisDateStr(String? dateStr) {
  final d = (dateStr ?? '').trim();
  if (d.isEmpty) return null;

  // ISO — aaaa-mm-jj
  final iso = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(d);
  if (iso != null) {
    final jjmmaaaa = '${iso.group(3)}${iso.group(2)}${iso.group(1)}';
    return estDateCourseCalendaireValide(jjmmaaaa) ? jjmmaaaa : null;
  }

  // JJMMAAAA
  if (RegExp(r'^\d{8}$').hasMatch(d)) {
    return estDateCourseCalendaireValide(d) ? d : null;
  }

  return null;
}

/// Construit la clé de course DATÉE d'un pari : `R{numR}C{numC}_JJMMAAAA`.
///
/// La comparaison d'identité est volontairement STRICTE : même jour civil
/// uniquement, aucune tolérance d'un jour.
///
/// Rend `null` si la date du pari est inconnue ou invalide — jamais de clé
/// « au hasard ». Les clés PERSISTÉES ne sont pas modifiées : cette fonction
/// sert uniquement aux COMPARAISONS en mémoire.
String? cleCourseDatee(int numReunion, int numCourse, String? dateStr) {
  final jjmmaaaa = jjmmaaaaDepuisDateStr(dateStr);
  if (jjmmaaaa == null) return null;
  return 'R${numReunion}C${numCourse}_$jjmmaaaa';
}

/// Identité d'une course : (numéro de réunion, numéro de course, jour civil).
///
/// Sert à ne jamais confondre deux courses différentes portant les mêmes
/// numéros — le défaut F1 du BLOC 3 (clé `R{n}C{n}` sans date, qui rapprochait
/// la course d'aujourd'hui et celle du 23 avril).
class IdentiteCourse {
  final int numReunion;
  final int numCourse;

  /// `JJMMAAAA` validé calendairement, ou `null` si la date est inconnue.
  final String? jour;

  const IdentiteCourse({
    required this.numReunion,
    required this.numCourse,
    required this.jour,
  });

  /// Égalité d'identité DÉMONTRÉE.
  ///
  /// Rend `true` seulement si les numéros correspondent ET si les DEUX jours
  /// sont connus et égaux. Quand un jour est inconnu, on ne peut rien prouver :
  /// la méthode rend `false`. Pour un rapprochement tolérant à l'ignorance,
  /// utiliser [identitesCompatibles].
  bool memeQue(IdentiteCourse autre) =>
      numReunion == autre.numReunion &&
      numCourse == autre.numCourse &&
      jour != null &&
      autre.jour != null &&
      jour == autre.jour;

  @override
  String toString() => 'R${numReunion}C${numCourse}_${jour ?? '?'}';
}

/// Deux identités désignent-elles la MÊME course ?
///
/// RÈGLE — c'est exactement le défaut F1 du BLOC 3 : deux courses portant les
/// mêmes numéros `R1C5` mais de JOURS différents étaient rapprochées.
///   • les numéros doivent correspondre ;
///   • si les DEUX jours sont connus, ils doivent être ÉGAUX ;
///   • si l'un des deux jours est inconnu, on ne peut rien PROUVER : la
///     réponse est `true`, afin de préserver le comportement historique et de
///     ne jamais écarter une donnée légitime par ignorance.
bool identitesCompatibles(IdentiteCourse a, IdentiteCourse b) {
  if (a.numReunion != b.numReunion || a.numCourse != b.numCourse) return false;
  if (a.jour == null || b.jour == null) return true;
  return a.jour == b.jour;
}

/// Identité d'une course construite depuis un INSTANT (jour civil local).
///
/// ★ BLOC 3 / LOT 2 — A05 (suite) : les écrans reconstruisaient à la main
///   `jjmmaaaaDepuisDateStr('${d.day}${d.month}${d.year}')` avant de comparer.
///   Ce point unique évite la divergence entre les sites et garantit que le
///   jour rendu est TOUJOURS validé calendairement (`null` sinon — jamais une
///   date inventée).
///
/// Le jour retenu est celui de l'instant fourni : pour une course qui part
/// APRÈS MINUIT, c'est le jour du DÉPART, exactement la même source que
/// `TrackedCourse.key` et que `UserPrediction.dateStr` (tous deux dérivés de
/// `ZtCourse.heureDateTime`). Comparer deux identités issues de cette source
/// ne mélange donc jamais jour du programme et jour du départ.
IdentiteCourse identiteDepuisInstant(
  int numReunion,
  int numCourse,
  DateTime instant,
) =>
    IdentiteCourse(
      numReunion: numReunion,
      numCourse: numCourse,
      jour: jjmmaaaaDepuisDateStr(
          '${instant.day.toString().padLeft(2, '0')}'
          '${instant.month.toString().padLeft(2, '0')}'
          '${instant.year}'),
    );

/// Identité d'un pari construite depuis son `dateStr` (ISO ou `JJMMAAAA`).
///
/// `jour == null` si la date est absente, malformée ou calendairement
/// impossible. Dans ce cas, l'identité NE PEUT RIEN PROUVER : `memeQue`
/// rend `false` et aucune écriture de résultat n'est possible.
IdentiteCourse identiteDepuisDateStr(
  int numReunion,
  int numCourse,
  String? dateStr,
) =>
    IdentiteCourse(
      numReunion: numReunion,
      numCourse: numCourse,
      jour: jjmmaaaaDepuisDateStr(dateStr),
    );

/// Extrait l'identité (numéros + jour civil) d'une clé de course.
///
/// Accepte `R1C5_23042026`, `R1C5_23042026_1745000000`, `R1C1_2026-01-05`.
/// Rend `null` si la clé ne porte pas de numéros RR/CC exploitables — auquel
/// cas l'appelant doit CONSERVER son comportement historique plutôt que
/// d'écarter une donnée légitime.
IdentiteCourse? identiteDepuisCourseKey(String courseKey) {
  final m = RegExp(r'^R(\d+)C(\d+)(?:_(.*))?$').firstMatch(courseKey.trim());
  if (m == null) return null;
  final r = int.tryParse(m.group(1)!);
  final c = int.tryParse(m.group(2)!);
  if (r == null || c == null) return null;
  // `dateDepuisCourseKey` gère déjà les suffixes et les deux formats ; il rend
  // `AAAA-MM-JJ`, reconverti ici en `JJMMAAAA` pour la comparaison.
  final iso = dateDepuisCourseKey(courseKey);
  return IdentiteCourse(
    numReunion: r,
    numCourse: c,
    jour: iso == null ? null : jjmmaaaaDepuisDateStr(iso),
  );
}

// ═══════════════════════════════════════════════════════════════════════════
//  ★ BLOC 3 / LOT 2 — A48 : CONCORDANCE DE L'IDENTITÉ DE LA MÉMOIRE IA
//
//  DÉFAUT MESURÉ (mandat A48) : la clé historique `iaMemKey` d'un ticket était
//  utilisée COMME IDENTITÉ de la mémoire IA, sans contrôle, avant toute
//  lecture (`alert_service.dart` sites 4 et 5, `mes_paris_screen`,
//  `paris_detail_screen`) et avant l'écriture du résultat officiel
//  (`alert_service.dart` site d'enregistrement). Une clé portant le jour civil
//  du DÉPART (J+1) — ou un numéro de réunion / de course contradictoire —
//  devenait donc une preuve d'identité, et le résultat d'une course pouvait
//  être écrit sous l'identité d'une AUTRE course.
//
//  AUTORITÉ D'IDENTITÉ (mandat §2) : jour officiel du PROGRAMME + numéro de
//  réunion + numéro de course. `iaMemKey` n'est qu'une clé STOCKÉE : elle ne
//  devient exploitable que si elle CONCORDE avec cette autorité.
//
//  RÈGLES, ET RIEN DE PLUS :
//    • une clé historique CONCORDANTE est conservée TELLE QUELLE (ses suffixes
//      légitimes — `_ia`, horodatage — sont préservés : aucune réécriture) ;
//    • une clé historique CONTRADICTOIRE n'est JAMAIS exploitée comme preuve
//      d'identité ; elle est écartée ;
//    • si l'identité officielle est DÉMONTRÉE, la clé canonique
//      `R{nR}C{nC}_JJMMAAAA` est alors utilisée (rattachement au bon
//      pronostic) ;
//    • si l'identité officielle n'est PAS démontrée (jour absent / invalide),
//      AUCUNE clé n'est rendue : l'état indéterminé est conservé, aucune
//      écriture erronée n'est possible.
//
//  Aucune donnée historique n'est réécrite, supprimée ni migrée : cette
//  fonction ne fait que DÉCIDER d'une clé pour un usage en lecture ou en
//  écriture, à l'instant où elle est appelée.
// ═══════════════════════════════════════════════════════════════════════════

/// Issue de la vérification de concordance d'une clé mémoire IA.
enum StatutCleMemoireIa {
  /// La clé historique `iaMemKey` concorde avec l'identité officielle : elle
  /// est retenue TELLE QUELLE (suffixes légitimes préservés).
  historiqueConcordante,

  /// La clé historique est CONTRADICTOIRE (autre jour, autre réunion ou autre
  /// course). Elle est écartée ; la clé canonique est rendue si l'identité
  /// officielle est démontrée.
  historiqueContradictoire,

  /// Aucune clé historique exploitable : la clé canonique est rendue quand
  /// l'identité officielle est démontrée.
  canonique,

  /// L'identité officielle n'est pas démontrée (jour du programme absent ou
  /// calendairement invalide) : AUCUNE clé — état indéterminé conservé.
  indeterminee,
}

/// Décision d'identité de la mémoire IA pour une course donnée.
///
/// [cle] est la SEULE clé que l'appelant a le droit d'utiliser — pour lire
/// comme pour écrire. `null` signifie « aucune identité démontrée » : ni
/// lecture, ni écriture.
class CleMemoireIa {
  /// Clé à utiliser, ou `null` si aucune identité n'est démontrée.
  final String? cle;

  /// Clé historique écartée, conservée pour le diagnostic seulement. Elle n'a
  /// AUCUN statut de preuve d'identité.
  final String? cleHistoriqueEcartee;

  final StatutCleMemoireIa statut;

  const CleMemoireIa._({
    required this.cle,
    required this.cleHistoriqueEcartee,
    required this.statut,
  });

  @override
  String toString() =>
      'CleMemoireIa(${statut.name}, cle=$cle'
      '${cleHistoriqueEcartee == null ? '' : ', ecartee=$cleHistoriqueEcartee'})';
}

/// Vérifie la concordance de [iaMemKey] avec l'identité OFFICIELLE de la
/// course, et rend la clé mémoire IA réellement utilisable.
///
/// [jourProgramme] est le jour officiel du programme (`JJMMAAAA`, ou ISO) ;
/// [numReunion] et [numCourse] viennent du ticket, jamais de la clé.
///
/// `iaMemKey` n'est RETENUE que si elle porte la même réunion, la même course
/// ET le même jour que l'identité officielle. Un suffixe (`_ia`, horodatage)
/// est toléré : une clé spécifique légitime est conservée TELLE QUELLE.
///
/// RÈGLE UNIQUE, IDENTIQUE EN LECTURE ET EN ÉCRITURE (A48) : la concordance
/// DÉMONTRÉE du jour du programme, de la réunion ET de la course est exigée.
/// [ecriture] n'atténue jamais cette exigence.
///
///   • Jour du programme inconnu ou calendairement invalide ⇒ aucune clé n'est
///     rendue (`cle == null`, statut `indeterminee`) : l'état indéterminé est
///     conservé, la clé historique est écartée sans être supprimée.
///   • Aucune exception, aucun repli, aucune asymétrie lecture/écriture : une
///     clé historique dont seuls les numéros concordent n'est PAS retenue.
///   • Aucune donnée historique n'est réécrite, migrée ni supprimée : la
///     fonction ne fait que DÉCIDER d'une clé pour l'appel en cours.
CleMemoireIa verifierCleMemoireIa({
  required String? iaMemKey,
  required int numReunion,
  required int numCourse,
  required String? jourProgramme,
  required bool ecriture,
}) {
  final String? jourOfficiel = jjmmaaaaDepuisDateStr(jourProgramme);
  final String? historique =
      (iaMemKey == null || iaMemKey.trim().isEmpty) ? null : iaMemKey.trim();

  // ── 1. La clé historique peut-elle être retenue ? ─────────────────────────
  //  Réunion et course doivent TOUJOURS correspondre : une clé qui désigne une
  //  autre course est contradictoire, quel que soit le jour.
  //  Le JOUR doit correspondre quand il est connu des deux côtés ; un jour
  //  inconnu d'un côté ne prouve rien et n'autorise aucune supposition.
  if (historique != null) {
    final IdentiteCourse? id = identiteDepuisCourseKey(historique);
    final bool numerosConcordent = id != null &&
        id.numReunion == numReunion &&
        id.numCourse == numCourse;
    // Jour démontré des deux côtés et identique ⇒ concordance totale.
    // Aucune exception : le jour doit être DÉMONTRÉ, en lecture comme en
    // écriture. Un jour inconnu d'un côté ne prouve rien et n'autorise
    // aucune supposition.
    final bool jourConcorde =
        jourOfficiel != null && id != null && id.jour == jourOfficiel;

    if (numerosConcordent && jourConcorde) {
      return CleMemoireIa._(
        cle: historique,
        cleHistoriqueEcartee: null,
        statut: StatutCleMemoireIa.historiqueConcordante,
      );
    }
  }

  // ── 2. Identité officielle non démontrée ⇒ aucune clé (écriture) ─────────
  if (jourOfficiel == null) {
    return CleMemoireIa._(
      cle: null,
      cleHistoriqueEcartee: historique,
      statut: StatutCleMemoireIa.indeterminee,
    );
  }

  // ── 3. Clé canonique, construite depuis la SEULE identité officielle ─────
  return CleMemoireIa._(
    cle: 'R${numReunion}C${numCourse}_$jourOfficiel',
    cleHistoriqueEcartee: historique,
    statut: historique != null
        ? StatutCleMemoireIa.historiqueContradictoire
        : StatutCleMemoireIa.canonique,
  );
}

// ═══════════════════════════════════════════════════════════════════════════
//  A48-R — RAPPROCHEMENT TICKET ↔ COURSE DU PROGRAMME CHARGÉ
//
//  ★ MÊME AUTORITÉ QUE `verifierCleMemoireIa` : LES TROIS CRITÈRES.
//  Réunion + course + JOUR DU PROGRAMME, tous DÉMONTRÉS et identiques.
//
//  Un rapprochement qui ne compare que les numéros (réunion, course) sans le
//  jour du programme constitue la SECONDE ÉCART de l'audit A48 : deux courses
//  de mêmes numéros sur deux journées différentes étaient rapprochées l'une
//  de l'autre. Ce n'est PAS une optimisation, c'est un défaut.
//
//  Aucun repli n'est possible : une identité non démontrée d'un côté ou de
//  l'autre ⇒ `false`. L'appelant conserve alors l'état indéterminé (il
//  n'affiche rien) et AUCUNE donnée historique n'est supprimée ni migrée.
// ═══════════════════════════════════════════════════════════════════════════

/// `codeReunion` est de la forme `R1`, `R12`… ; [jourProgrammeCourse] et
/// [jourProgrammeTicket] acceptent `JJMMAAAA` ou ISO, et sont normalisés par
/// [jjmmaaaaDepuisDateStr] (calendairement validés : une date inexistante
/// comme `31022026` rend `null`, donc AUCUN rapprochement).
bool identiteCourseDemontree({
  required int numReunionTicket,
  required int numCourseTicket,
  required String? jourProgrammeTicket,
  required String? codeReunionCourse,
  required int numCourseCourse,
  required String? jourProgrammeCourse,
}) {
  if (numCourseTicket != numCourseCourse) return false;
  if (codeReunionCourse == null) return false;
  if (codeReunionCourse != 'R$numReunionTicket') return false;
  final String? jourTicket = jjmmaaaaDepuisDateStr(jourProgrammeTicket);
  final String? jourCourse = jjmmaaaaDepuisDateStr(jourProgrammeCourse);
  if (jourTicket == null || jourCourse == null) return false;
  return jourTicket == jourCourse;
}

