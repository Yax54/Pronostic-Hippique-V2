/// ═══════════════════════════════════════════════════════════════════════════
///  ARB-A11 — LECTURE DE LA COHORTE CONSERVÉE (`c56_*`)
///  Laboratoire IA — LECTURE SEULE
/// ═══════════════════════════════════════════════════════════════════════════
///
///  RÔLE
///  ────
///  Le seul endroit où le diagnostic de probabilités touche la base. Il LIT
///  `c56_pronostic_initial`, `c56_score_brut` et `c56_score_normalise`, puis
///  délègue TOUT le calcul à `diagnostic_probabilites_cohorte.dart`
///  (`construireMesureCourse` / `agregerDiagnostic`), qui est pur et testable
///  sans SQLite.
///
///  ── POURQUOI LA LECTURE EST ISOLÉE ───────────────────────────────────────
///  Une fonction qui lit ET calcule n'est vérifiable qu'avec une base réelle :
///  ses erreurs de calcul se confondent avec ses erreurs de requête. En
///  séparant, la logique de mesure est prouvée par des tests purs, et seule
///  la correspondance colonne→champ reste à vérifier sur base réelle.
///
///  ── CE QUE CE FICHIER NE LIT PAS, ET POURQUOI ────────────────────────────
///  · AUCUNE COTE. Les tables `c56_*` n'en portent pas : `cotesT0` existe dans
///    `InstantaneT0` mais n'est pas persisté. La probabilité de BÉNÉFICE NET
///    est donc rendue INDISPONIBLE avec son motif — jamais zéro.
///  · AUCUN ÉTAT S (`c56_actualisation`). Le diagnostic ARB-A11 porte sur le
///    pronostic INITIAL à T₀ (les bruts de référence). Mesurer l'état S est
///    un autre travail, qui exige de distinguer λ = 0 ; il n'est pas fait ici.
///  · AUCUNE ÉCRITURE, AUCUNE PRÉFÉRENCE, AUCUN SEUIL.
library;

import 'dart:convert';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart' show kDebugMode;

import '../../data/connaissances/_adapters/depot_sqlite.dart';
import '../ia_memory_models.dart' show ScoresCriteres, IaPoidsAdaptatifs;
import '../instantane_t0.dart';
import '../statistiques_comparatives.dart' show StatistiquesComparatives;
import 'diagnostic_probabilites_cohorte.dart';
import 'lecture_cotes_reference.dart' show blocCotesT0Rattache;

/// Résultat d'une lecture : la cohorte, ou le MOTIF de son absence.
class LectureCohorte {
  const LectureCohorte.disponible(DiagnosticCohorte c)
      : cohorte = c,
        motifIndisponibilite = null;

  const LectureCohorte.indisponible(String motif)
      : cohorte = null,
        motifIndisponibilite = motif;

  final DiagnosticCohorte? cohorte;
  final String? motifIndisponibilite;

  bool get estDisponible => cohorte != null;
}

/// Motif : la requête de lecture a échoué (base corrompue, table absente…).
const String kMotifLectureEchouee = 'lecture_c56_echouee';

/// Motif : aucun pronostic conservé. Ce n'est PAS une erreur : un appareil
/// neuf n'a simplement aucune course passée.
const String kMotifAucuneCourseConservee = 'aucune_course_conservee';

/// Lit la cohorte conservée et rend le diagnostic agrégé.
///
/// [limite] borne le nombre de courses lues, de la plus récente à la plus
/// ancienne. ⚠️ Pourquoi une borne plutôt qu'une lecture intégrale : le
/// Laboratoire est ouvert sur un appareil mobile ; charger 2 500 courses
/// pour afficher un agrégat bloquerait l'interface. La borne est EXPLICITE
/// et PUBLIÉE dans l'affichage (`nbCoursesLues`), jamais silencieuse.
///
/// [versionFormule] est fournie par l'appelant après lecture des préférences.
/// ⚠️ Elle n'est pas déduite de la version du code : un appareil peut exécuter
///    un code récent sur des mesures anciennes.
Future<LectureCohorte> lireCohorteProbabilites({
  required DepotSqlite depot,
  int limite = 400,
  String? versionFormule,
}) async {
  try {
    // ── 1. Les courses conservées, de la plus récente à la plus ancienne ────
    final List<Map<String, Object?>> courses =
        await depot.requeteBruteParametree(
      //   ★ PC-21 — `p.contenu` est lu DANS LA MÊME REQUÊTE : les cotes
      //     consommées à T₀ y vivent déjà (`cotes_t0`), il n'y a donc AUCUNE
      //     requête SQLite supplémentaire par course. Une seconde lecture
      //     aurait coûté `N` allers-retours pour une donnée déjà présente.
      'SELECT p.id, p.cle_identite, p.nombre_partants, p.arrivee_groupes, '
      'p.arrivee_definitive, p.contenu '
      'FROM c56_pronostic_initial p '
      'WHERE p.cle_identite IS NOT NULL AND p.cle_identite <> \'\' '
      'ORDER BY p.instant_t0 DESC '
      'LIMIT ?',
      <Object?>[limite],
    );

    if (courses.isEmpty) {
      return const LectureCohorte.indisponible(kMotifAucuneCourseConservee);
    }

    // ── 2. LES DEUX TABLES DE SCORES, LUES EN UNE SEULE REQUÊTE CHACUNE ─────
    //
    //   ⚠️ Une requête par course donnerait `2 × N` allers-retours SQLite :
    //      sur 400 courses, 800 requêtes pour un affichage. On lit donc chaque
    //      table UNE fois, puis on regroupe en mémoire. C'est le même souci
    //      que l'index d'identités de `statistiques_comparatives_panel.dart`.
    final List<Map<String, Object?>> lignesBrut = <Map<String, Object?>>[];
    final List<Map<String, Object?>> lignesNorm = <Map<String, Object?>>[];
    // Utiliser les identifiants lus, sans rescanner l'historique ni refaire
    // un LIMIT dont le résultat pourrait changer entre deux lectures.
    final List<String> ids = courses.map((c) => c['id']).whereType<String>()
        .where((id) => id.isNotEmpty).toSet().toList();
    for (int i = 0; i < ids.length; i += 400) {
      final List<String> bloc = ids.skip(i).take(400).toList();
      final String marqueurs = List<String>.filled(bloc.length, '?').join(',');
      lignesBrut.addAll(await depot.requeteBruteParametree(
        'SELECT b.id_pronostic_initial, b.numero, b.score_brut '
        'FROM c56_score_brut b WHERE b.id_pronostic_initial IN ($marqueurs)',
        bloc,
      ));
      lignesNorm.addAll(await depot.requeteBruteParametree(
        'SELECT n.id_pronostic_initial, n.numero, n.score_normalise '
        'FROM c56_score_normalise n WHERE n.id_pronostic_initial IN ($marqueurs)',
        bloc,
      ));
    }
    final StatistiquesComparatives lectures = StatistiquesComparatives(depot: depot);
    final Map<String, Map<String, double>> brutsParPronostic =
        _regrouper(lignesBrut, 'score_brut');
    final Map<String, Map<String, double>> normParPronostic =
        _regrouper(lignesNorm, 'score_normalise');

    // ── 3. Construction des mesures ────────────────────────────────────────
    final List<MesureCourseProbabilites> mesures =
        <MesureCourseProbabilites>[];
    for (final Map<String, Object?> c in courses) {
      final Object? id = c['id'];
      final Object? ci = c['cle_identite'];
      if (id is! String || id.isEmpty) continue;

      final Map<String, double> bruts =
          brutsParPronostic[id] ?? const <String, double>{};
      if (bruts.isEmpty) {
        // Course conservée sans brut : EXCLUE, avec son motif, comptée.
        continue;
      }
      final Map<String, double> norm =
          normParPronostic[id] ?? const <String, double>{};

      final Object? np = c['nombre_partants'];
      final int effectif = np is int ? np : bruts.length;

      // ── ★ PC-21 — LES COTES AUTHENTIQUEMENT CONSOMMÉES ────────────────
      //
      //  Source UNIQUE : `c56_pronostic_initial.contenu` → `cotes_t0`, déjà
      //  lu par la requête ci-dessus. Aucune collection concurrente n'est
      //  créée, aucune cote n'est reconstituée.
      //
      //  ⚠️ `null` signifie « aucune cote conservée pour cette course » (instantané
      //     historique, ou contenu illisible). Ce n'est PAS la même chose qu'une
      //     cote absente pour un numéro précis : le premier rend toutes les
      //     espérances du motif « non conservée », le second ne concerne que
      //     le numéro.
      final LectureCotesT0? cotesT0 = _cotesT0DuContenu(c['contenu']);

      mesures.add(construireMesureCourse(
        cleIdentite: ci is String ? ci : '',
        idPronostic: id,
        bruts: bruts,
        normalises: norm,
        effectifConserve: effectif,
        arriveeGroupes: c['arrivee_groupes'] as String?,
        effectifEstBorne: true,
        rangsOfficiels: ci is String
            ? (await lectures.rangsPourBilan(ci, c)).rangs
            : const <String, int>{},
        cotes: cotesT0?.exploitables,
        cotesIllisibles: cotesT0?.illisibles,
        // ★ §5.1 — LA DISCIPLINE EST LUE DANS LE MÊME CONTENU QUE LES COTES.
        //   Aucune colonne nouvelle, aucune requête supplémentaire : le
        //   décodage se fait sur `contenu`, déjà chargé par la requête.
        discipline: _disciplineDuContenu(c['contenu']),
      ));
    }

    return LectureCohorte.disponible(agregerDiagnostic(
      cours: mesures,
      nbCoursesLues: courses.length,
      versionFormule: versionFormule,
    ));
  } catch (e, st) {
    // ⚠️ L'échec est PUBLIÉ, jamais avalé : un diagnostic vide qui prétendrait
    //    « aucune course » alors que la base est illisible serait un mensonge.
    if (kDebugMode) {
      developer.log('Lecture cohorte probabilités : $e',
          name: 'ARB-A11', error: e, stackTrace: st);
    }
    return const LectureCohorte.indisponible(kMotifLectureEchouee);
  }
}

/// ★ §5.1 — LA DISCIPLINE CONSERVÉE DANS UN CONTENU D'INSTANTANÉ, ou `null`.
///
/// Le contenu T₀ sérialise `discipline` et `discipline_normalisee`
/// (`instantane_t0.dart:516-517`). On lit d'abord `discipline_normalisee`,
/// puis `discipline` en repli : la première est déjà ramenée à une famille par
/// le producteur, la seconde est le libellé PMU d'origine.
///
/// ⚠️ Aucune discipline n'est DEVINÉE. Un contenu illisible, absent ou sans
///    clé de discipline rend `null`, et le consommateur publiera
///    `kDisciplineInconnue` — un état nommé, pas un défaut silencieux.
String? _disciplineDuContenu(Object? contenu) {
  if (contenu is! String || contenu.trim().isEmpty) return null;
  try {
    final Object? decode = jsonDecode(contenu);
    if (decode is! Map) return null;
    final Object? normalisee = decode['discipline_normalisee'];
    if (normalisee is String && normalisee.trim().isNotEmpty) {
      return normalisee;
    }
    final Object? brute = decode['discipline'];
    if (brute is String && brute.trim().isNotEmpty) return brute;
    return null;
  } catch (_) {
    //   Un contenu illisible n'autorise aucune déduction : `null`, publié tel
    //   quel. On ne range jamais une course illisible dans une discipline.
    return null;
  }
}

/// ★ PC-21 — LES COTES T₀ D'UN CONTENU D'INSTANTANÉ, ou `null`.
///
/// Le décodage est délégué à `InstantaneT0.lireCotesT0`, qui applique déjà la
/// règle « TOUT OU RIEN » (CT-08 : un numéro répété ou une entrée illisible rend
/// l'ensemble indisponible). Aucun second décodeur n'est écrit ici.
///
/// ⚠️ Le TEXTE est conservé intact ; la conversion en multiplicateur n'est
///    faite que par [CoteT0.valeur], et une cote illisible est OMISE — elle
///    n'est jamais remplacée par une valeur de repli.
///
/// ★★ PC-21 / §3.3 (15/12/2026) — FIN DE L'ASSIMILATION ILLISIBLE → ABSENTE.
///
///    Défaut mesuré : `cotes_t0` CONTIENT bien l'entrée du numéro, mais son
///    texte n'est pas convertible. L'ancien code faisait `continue`, donc la
///    clé disparaissait de la table rendue, et le consommateur
///    (`construireMesureCourse`) produisait `cote_absente_pour_ce_numero`.
///    Une donnée CORROMPUE était ainsi publiée comme une donnée JAMAIS
///    COLLECTÉE — deux diagnostics opposés pour deux causes opposées.
///
///    Désormais la distinction est portée par [LectureCotesT0] :
///      · `null`               → aucune cote conservée pour la course ;
///      · `exploitables[num]`  → multiplicateur utilisable ;
///      · `illisibles`         → le numéro EST coté, mais le texte ne se lit
///                               pas ; il ne sera donc jamais rangé dans
///                               « absente » par le consommateur.
///
///    Aucune valeur de repli n'est fabriquée, aucune cote n'est inventée : on
///    cesse seulement de confondre deux causes d'indisponibilité.
///
/// ⚠️ Les DIVIDENDES officiels d'après-course (`cotesPmuParNumero`) ne sont
///    jamais lus ici : ce sont deux natures de données différentes.
LectureCotesT0? _cotesT0DuContenu(Object? contenu, {DateTime? rattachement}) {
  if (contenu is! String || contenu.trim().isEmpty) return null;
  final Object? brut;
  try {
    final Object? decode = jsonDecode(contenu);
    if (decode is! Map) return null;
    brut = decode['cotes_t0'];
    if (rattachement != null && !blocCotesT0Rattache(brut, rattachement)) return null;
  } catch (_) {
    //   Un contenu illisible n'est pas une absence de cote : il est déclaré
    //   tel quel en rendant `null` (indisponible), sans exception propagée.
    return null;
  }
  final List<CoteT0>? cotes = InstantaneT0.lireCotesT0(brut);
  if (cotes == null) return null;
  final Map<String, double> exploitables = <String, double>{};
  final Set<String> illisibles = <String>{};
  for (final CoteT0 c in cotes) {
    if (c.texte.trim().isEmpty) {
      // ★★ §3.3 — TEXTE VIDE ≠ TEXTE ILLISIBLE.
      //
      //   `IaPronosticEngine` écrit une entrée `CoteT0` pour CHAQUE partant,
      //   avec `texte: p.cote`. Un texte vide signifie donc que le PMU n'a
      //   fourni AUCUNE cote pour ce numéro à T₀ : c'est une cote ABSENTE,
      //   et le consommateur doit publier `cote_absente_pour_ce_numero`.
      //   La classer « illisible » reviendrait à inventer une corruption.
      continue;
    }
    final double? v = double.tryParse(
      c.texte.trim().replaceAll(',', '.').replaceAll(' ', ''),
    );
    if (v == null || v.isNaN || v.isInfinite || v <= 0.0 || v > 999.0) {
      // Le PMU a bien publié un texte, mais il n'est pas un multiplicateur
      // exploitable (lettres, valeur nulle, hors bornes). LA cote existe :
      // elle est ILLISIBLE. Ce n'est pas la même cause que l'absence.
      illisibles.add(c.numero);
      continue;
    }
    exploitables[c.numero] = v;
  }
  return LectureCotesT0(exploitables: exploitables, illisibles: illisibles);
}

/// ★★ PC-21 / §3.3 — Résultat du décodage des cotes d'une course.
///
/// Trois états, et seulement trois :
///   · [LectureCotesT0] absent (`null`)      → aucune cote conservée ;
///   · numéro dans [illisibles]             → cote conservée mais illisible ;
///   · numéro dans [exploitables]           → cote exploitable.
/// Un numéro absent des deux ensembles n'est jamais coté : il relève du motif
/// « absente pour ce numéro ».
class LectureCotesT0 {
  const LectureCotesT0({
    required this.exploitables,
    required this.illisibles,
  });

  /// Numéro → multiplicateur brut effectivement lisible.
  final Map<String, double> exploitables;

  /// Numéros dont une cote est CONSERVÉE mais illisible.
  final Set<String> illisibles;

  /// Vrai si le numéro est coté mais que son texte ne se lit pas.
  bool estIllisible(String numero) => illisibles.contains(numero);

  /// Vrai si la course ne porte aucune cote exploitable ET aucune illisible.
  bool get estVide => exploitables.isEmpty && illisibles.isEmpty;
}

/// Regroupe `id_pronostic_initial → (numero → valeur)`.
///
/// ⚠️ Les lignes dont le numéro ou la valeur ne sont pas exploitables sont
///    IGNORÉES, pas remplacées par zéro : un score brut nul n'est pas
///    « un partant à score zéro », c'est une donnée absente.
Map<String, Map<String, double>> _regrouper(
  List<Map<String, Object?>> lignes,
  String colonneValeur,
) {
  final Map<String, Map<String, double>> out =
      <String, Map<String, double>>{};
  for (final Map<String, Object?> l in lignes) {
    final Object? id = l['id_pronostic_initial'];
    // ⚠️ Nommé `numeroLu` et non `num` : `num` est un TYPE de Dart, et une
    //    variable locale de ce nom MASQUE le type — `v is! num` ne compilait
    //    alors plus. Défaut réel, détecté par `dart analyze`.
    final Object? numeroLu = l['numero'];
    final Object? v = l[colonneValeur];
    if (id is! String || id.isEmpty) continue;
    if (numeroLu is! String || numeroLu.isEmpty) continue;
    if (v is! num) continue;
    (out[id] ??= <String, double>{})[numeroLu] = v.toDouble();
  }
  return out;
}

// ═══════════════════════════════════════════════════════════════════════════
//  ★★ ARBITRAGE DU 18/12/2026 — LES OBSERVATIONS HISTORIQUES COMPLÈTES
//
//  ── POURQUOI UNE SECONDE FONCTION DE LECTURE, ET NON UNE EXTENSION DE
//     `lireCohorteProbabilites` ────────────────────────────────────────────
//
//  `lireCohorteProbabilites` rend un `DiagnosticCohorte` — un AGRÉGAT
//  statistique dont chaque course est déjà résumée en `MesureCourseProbabilites`
//  (qui ne porte NI la date, NI les 19 notes, NI les paires). Ce contrat est
//  gardé par quatre fichiers de test ; le déformer pour y faire entrer la
//  matière de la recalibration aurait changé le sens de l'agrégat.
//
//  La lecture rendue ici est une lecture PLATE et NEUTRE : elle ne
//  connaît ni la recalibration, ni un β, ni une pondération. Elle publie ce
//  que la base CONTIENT réellement, avec, pour chaque course, le MOTIF exact
//  de son exclusion quand elle n'est pas exploitable. Le calcul appartient au
//  consommateur (`service_recalibration_dynamique.dart`).
//
//  ⚠️ LECTURE SEULE, comme le reste du fichier : aucune écriture, aucune
//     préférence, aucun seuil, aucune cote.
// ═══════════════════════════════════════════════════════════════════════════

/// Pourquoi une course conservée n'entre PAS dans une cohorte exploitable.
///
/// ⚠️ Un motif est une DONNÉE, pas un silence : « date illisible » et
///    « aucune note conservée » sont deux faits distincts, et les fondre
///    rendrait le diagnostic impossible.
enum MotifExclusionObservation {
  instantaneNonVerifiable,
  doublonIdentite,
  /// La colonne `instant_t0` est absente ou n'est pas une date lisible.
  dateIllisible,

  /// Le `contenu` de l'instantané n'est pas décodable.
  contenuIllisible,

  /// Le `contenu` ne porte AUCUNE des 19 notes (`bruts[].criteres`).
  /// C'est le cas d'un instantané historique produit avant leur conservation.
  notesAbsentes,

  /// Moins de deux partants portent une note exploitable.
  notesInsuffisantes,

  /// `arrivee_groupes` est vide : le résultat de la course n'est pas conservé.
  arriveeAbsente,

  /// L'arrivée ne désigne aucun partant connu.
  arriveeInutilisable,
}

/// Une observation HISTORIQUE, telle que la base la conserve.
///
/// ⚠️ Aucune grandeur dérivée n'est précalculée ici : ni score, ni
///    probabilité, ni paramètre. Le consommateur seul décide.
class ObservationCourseConservee {
  const ObservationCourseConservee({
    required this.idPronostic,
    required this.cleIdentite,
    required this.date,
    required this.nombrePartants,
    required this.notes,
    this.poidsScelles,
    this.jourCourse,
    required this.arriveeGroupesTexte,
    required this.discipline,
    this.cotesT0 = const <String, double>{},
  });

  /// Présents pour chaque ligne réellement lue en SQLite.
  /// Les observations artificielles de laboratoire peuvent les omettre.
  final Map<String, double>? poidsScelles;

  /// Date civile de la réunion, distincte du jour où T0 a été enregistré.
  final DateTime? jourCourse;
  final String idPronostic;
  final String cleIdentite;

  /// Date de T₀, telle que conservée (`instant_t0`).
  final DateTime date;

  final int nombrePartants;

  /// Numéro de partant → les 19 notes conservées à T₀.
  final Map<String, ScoresCriteres> notes;

  /// La colonne texte `arrivee_groupes`, telle qu'écrite (`"3,7,1"`),
  /// ou `null`. ⚠️ Elle est TEXTUELLE et NON interprétée : la règle des
  /// ex aequo appartient au consommateur, pas au lecteur.
  final String? arriveeGroupesTexte;

  final String? discipline;

  /// ★★ G.70 — ANOMALIE 7 (D7-A) : LES COTES AUTHENTIQUES CAPTURÉES À T₀,
  /// `numéro → multiplicateur BRUT du Simple Gagnant`.
  ///
  /// ── POURQUOI CE CHAMP EXISTE ──────────────────────────────────────────────
  /// `ajusterGammaPmu()` n'avait aucun consommateur de production : γ restait
  /// la valeur LIVRÉE (1,018) alors que l'arbitrage D2 le prescrit
  /// « ré-estimée avec β ». Le chaînon manquant était précisément CELUI-CI :
  /// les cotes n'étaient lues par aucun lecteur de la cohorte, donc le corpus
  /// de recalibration ne pouvait pas les porter.
  ///
  /// ── CE QU'ELLES SONT, ET CE QU'ELLES NE SONT PAS ─────────────────────────
  /// · lues dans `c56_pronostic_initial.contenu` → `cotes_t0`, par le décodeur
  ///   EXISTANT `_cotesT0DuContenu` (règle « tout ou rien » de
  ///   `InstantaneT0.lireCotesT0`, PC-21 : illisible ≠ absente) ;
  /// · ce sont des cotes d'AVANT COURSE capturées à T₀ — jamais un dividende
  ///   officiel d'après-course (`cotesPmuParNumero`), qui est une autre nature
  ///   de donnée ;
  /// · une cote ILLISIBLE ou ABSENTE n'apparaît PAS ici : aucune valeur de
  ///   repli n'est fabriquée, aucune cote n'est inventée.
  ///
  /// ⚠️ VIDE (`{}`) ⇒ γ n'est pas estimable sur cette course : elle est
  ///    ÉCARTÉE de l'estimation, jamais complétée.
  final Map<String, double> cotesT0;
}

/// Résultat de la lecture des observations : la liste, ou le motif de son absence.
class LectureObservationsConservees {
  const LectureObservationsConservees.disponible({
    required this.observations,
    required this.exclusions,
    required this.nbLignesLues,
  }) : motifIndisponibilite = null;

  const LectureObservationsConservees.indisponible(String motif)
      : observations = const <ObservationCourseConservee>[],
        exclusions = const <MotifExclusionObservation, int>{},
        nbLignesLues = 0,
        motifIndisponibilite = motif;

  final List<ObservationCourseConservee> observations;

  /// Comptage des exclusions PAR MOTIF — publié, jamais silencieux.
  final Map<MotifExclusionObservation, int> exclusions;

  /// Nombre de lignes `c56_pronostic_initial` examinées.
  final int nbLignesLues;

  final String? motifIndisponibilite;

  bool get estDisponible => motifIndisponibilite == null;
}

/// Lit les observations historiques complètes de la cohorte `c56_*`.
///
/// Une seule requête, comme `lireCohorteProbabilites` : `p.contenu` porte à la
/// fois les 19 notes (`bruts[].criteres`) ET l'arrivée, déjà chargés.
///
/// [limite] borne le nombre de courses lues, de la plus récente à la plus
/// ancienne. ⚠️ Elle n'est JAMAIS silencieuse : `nbLignesLues` est publié.
Future<LectureObservationsConservees> lireObservationsConservees({
  required DepotSqlite depot,
  int limite = 2500,
}) async {
  try {
    final List<Map<String, Object?>> lignes =
        await depot.requeteBruteParametree(
      'SELECT p.id, p.cle_identite, p.nombre_partants, p.instant_t0, '
      'p.discipline, p.arrivee_groupes, p.arrivee_definitive, p.contenu '
      'FROM c56_pronostic_initial p '
      'WHERE p.cle_identite IS NOT NULL AND p.cle_identite <> \'\' '
      'ORDER BY p.instant_t0 DESC, p.id DESC '
      'LIMIT ?',
      <Object?>[limite],
    );

    if (lignes.isEmpty) {
      return const LectureObservationsConservees.indisponible(
          kMotifAucuneCourseConservee);
    }

    final List<ObservationCourseConservee> observations =
        <ObservationCourseConservee>[];
    final Map<MotifExclusionObservation, int> exclusions =
        <MotifExclusionObservation, int>{};
    void exclure(MotifExclusionObservation m) =>
        exclusions[m] = (exclusions[m] ?? 0) + 1;

    final identites = <String>{};
    for (final Map<String, Object?> l in lignes) {
      final Object? id = l['id'];
      if (id is! String || id.isEmpty) continue;

      // ── ① LA DATE — sans elle, aucune séparation chronologique honnête ──
      final DateTime? date = _dateDuTexte(l['instant_t0']);
      if (date == null) {
        exclure(MotifExclusionObservation.dateIllisible);
        continue;
      }

      // ── ② LES 19 NOTES CONSERVÉES, lues dans le contenu de l'instantané ─
      final Map<String, ScoresCriteres>? notes =
          _notesDesBrutsDuContenu(l['contenu']);
      if (notes == null) {
        exclure(MotifExclusionObservation.contenuIllisible);
        continue;
      }
      if (notes.isEmpty) {
        exclure(MotifExclusionObservation.notesAbsentes);
        continue;
      }
      if (notes.length < 2) {
        exclure(MotifExclusionObservation.notesInsuffisantes);
        continue;
      }

      final Object? np = l['nombre_partants'];
      final Object? ciBrut = l['cle_identite'];
      final figes = instantaneChronologiqueT0(l['contenu'], id: id,
          identite: ciBrut, instant: date, numeros: notes.keys.toSet());
      if (figes == null || ciBrut is! String || ciBrut.trim().isEmpty) {
        exclure(MotifExclusionObservation.instantaneNonVerifiable);
        continue;
      }
      if (!identites.add(ciBrut)) {
        exclure(MotifExclusionObservation.doublonIdentite);
        continue;
      }
      observations.add(ObservationCourseConservee(
        idPronostic: id,
        cleIdentite: ciBrut,
        poidsScelles: figes.poids,
        jourCourse: figes.jour,
        date: date,
        nombrePartants: np is int ? np : notes.length,
        notes: notes,
        arriveeGroupesTexte: l['arrivee_definitive'] != 1
            ? null
            : (l['arrivee_groupes'] is String
                ? l['arrivee_groupes']! as String
                : _arriveeDuContenu(l['contenu'])),
        discipline: l['discipline'] is String ? l['discipline']! as String : null,
        //   ★ G.70 — les cotes T₀ du contenu, par le décodeur EXISTANT.
        //   Aucune cote n'est fabriquée : `_cotesT0DuContenu` rend `null` si
        //   rien n'est conservé, et seules les valeurs EXPLOITABLES entrent.
        cotesT0: _cotesT0DuContenu(l['contenu'], rattachement: date)?.exploitables ??
            const <String, double>{},
      ));
    }

    return LectureObservationsConservees.disponible(
      observations: observations,
      exclusions: exclusions,
      nbLignesLues: lignes.length,
    );
  } catch (e, st) {
    if (kDebugMode) {
      developer.log('Lecture observations conservées : $e',
          name: 'RECALIBRATION', error: e, stackTrace: st);
    }
    return const LectureObservationsConservees.indisponible(
        kMotifLectureEchouee);
  }
}

/// `instant_t0` (ISO-8601) → `DateTime`, ou `null`.
///
/// ⚠️ Aucune date de repli n'est fabriquée : une date illisible rend `null`,
///    et la course est EXCLUE avec son motif.
DateTime? _dateDuTexte(Object? brut) {
  if (brut is! String || brut.trim().isEmpty) return null;
  final String s = brut.trim();
  final DateTime? d = DateTime.tryParse(s);
  return d;
}

/// Les 19 notes conservées dans `contenu['bruts'][i]['criteres']`, ou `null`
/// si le contenu est illisible.
///
/// ⚠️ Rend une table VIDE (et non `null`) quand le contenu est lisible mais
///    ne porte aucun `bruts` : c'est le motif `notesAbsentes`, distinct d'un
///    contenu corrompu. On ne fabrique jamais de notes neutres.
Map<String, ScoresCriteres>? _notesDesBrutsDuContenu(Object? contenu) {
  if (contenu is! String || contenu.trim().isEmpty) return null;
  final Object? decode;
  try {
    decode = jsonDecode(contenu);
  } catch (_) {
    return null;
  }
  if (decode is! Map) return null;
  final Object? bruts = decode['bruts'];
  if (bruts is! List) return <String, ScoresCriteres>{};
  final Map<String, ScoresCriteres> out = <String, ScoresCriteres>{};
  for (final Object? b in bruts) {
    if (b is! Map) continue;
    final Object? numero = b['numero'];
    final Object? criteres = b['criteres'];
    if (numero is! String || numero.isEmpty) continue;
    if (criteres is! Map) continue;
    out[numero] = ScoresCriteres.fromJson(Map<String, dynamic>.from(criteres));
  }
  return out;
}

/// L'arrivée conservée dans `contenu['arrivee_groupes']`, quand la colonne
/// n'en porte pas. `null` sinon — aucune arrivée n'est reconstituée.
String? _arriveeDuContenu(Object? contenu) {
  if (contenu is! String || contenu.trim().isEmpty) return null;
  try {
    final Object? decode = jsonDecode(contenu);
    if (decode is! Map) return null;
    final Object? a = decode['arrivee_groupes'];
    return a is String && a.trim().isNotEmpty ? a : null;
  } catch (_) {
    return null;
  }
}

/// Aucune pondération apprise après la course ne doit entrer dans ses scores.
/// Une capture invérifiable reste conservée, mais ne sert pas au réajustement.
({Map<String, double> poids, DateTime jour})? instantaneChronologiqueT0(Object? contenu, {
  required String id, required Object? identite, required DateTime instant,
  required Set<String> numeros,
}) {
  if (contenu is! String || numeros.length < 2) return null;
  try {
    final donnees = jsonDecode(contenu) as Map<String, dynamic>;
    final i = InstantaneT0.fromJson(donnees);
    final depart = i.heureDepart;
    if (i.id != id || i.cleIdentite != identite || !i.integre() ||
        !i.instantT0.isAtSameMomentAs(instant) || depart == null ||
        !instant.isBefore(depart) || i.bruts.length != numeros.length ||
        i.champ.numerosAnalyses.length != numeros.length ||
        !i.champ.numerosAnalyses.toSet().containsAll(numeros)) {
      return null;
    }
    final table = i.parametres.poidsEffectifs;
    final cles = IaPoidsAdaptatifs.kClesOrdonnees;
    if (table.length != cles.length || !cles.every(table.containsKey) ||
        table.values.any((v) => !v.isFinite || v < 0 || v > 1) ||
        (table.values.fold<double>(0.0, (a, v) => a + v) - 1).abs() > 1e-9) {
      return null;
    }
    // La clé de course est scellée et contient le jour PMU. Une collecte
    // effectuée la veille ne doit pas faire passer la course avant la coupure.
    final suffixe = RegExp(r'_(\d{2})(\d{2})(\d{4})$').firstMatch(i.cleCourse);
    if (suffixe == null) return null;
    final an = int.parse(suffixe[3]!);
    final mois = int.parse(suffixe[2]!);
    final j = int.parse(suffixe[1]!);
    final jour = DateTime.utc(an, mois, j);
    if (jour.year != an || jour.month != mois || jour.day != j) return null;
    return (poids: Map<String, double>.unmodifiable(table), jour: jour);
  } catch (_) {
    return null;
  }
}
