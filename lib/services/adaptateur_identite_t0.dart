// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 — LOT 2 / ARB-46 — ADAPTATEUR D'IDENTITÉ T₀
// ═══════════════════════════════════════════════════════════════════════════
//
//  OBJET
//  ------
//  Produire l'identité canonique d'une course pour le SEUL mécanisme de
//  capture T₀. Cet adaptateur est un traducteur de contexte : `ZtCourse` et
//  `ZtReunion` portent la date au format `ddmmyyyy` et le numéro de réunion
//  dans `anchor`/`code`, alors que `cleCourseIdentite()` attend une date ISO
//  et deux entiers.
//
//  ⚠️ AUCUNE NOUVELLE CONVENTION D'IDENTIFICATION.
//     L'identité est calculée PAR `cleCourseIdentite()` (`identifiants.dart`
//     l.212-221), réutilisée telle quelle. Cet adaptateur ne reproduit NI son
//     algorithme, NI son format, NI son préfixe `ci_`. Il ne fait que lui
//     fournir des arguments VALIDÉS.
//
//  ⚠️ L'hippodrome NE PARTICIPE PAS à l'identité (§4, ARB-46) : il est un
//     attribut de la course. La clé technique `cleCourse` est elle aussi
//     obtenue par la fonction existante `cleCourse()`, SANS hippodrome.
//
//  ⚠️ AUCUNE INVENTION. Une date absente, mal formée ou non calendaire, un
//     numéro de réunion ou de course absent, non numérique ou non strictement
//     positif, une contradiction entre `ZtReunion` et `ZtCourse` : dans TOUS
//     ces cas, la résolution est REFUSÉE avec un motif explicite. Aucun
//     `DateTime.now()`, aucun `R1` par défaut, aucune date de repli.
//
//  ⚠️ CE REFUS N'EMPÊCHE RIEN. L'adaptateur est indépendant du moteur : une
//     capture non résolue ne perturbe ni `analyserCourse`, ni le pronostic
//     historique, ni le critère R.
// ═══════════════════════════════════════════════════════════════════════════

import '../../data/connaissances/_core/identifiants.dart' as ident;
import '../../models/zt_models.dart';

// ─── Motifs de refus (codes stables, destinés aux diagnostics et aux tests) ──

/// La date est absente des deux sources disponibles.
const String kRefusDateAbsente = 'date_absente';

/// La date ne respecte pas le format `ddmmyyyy` (8 chiffres).
const String kRefusDateFormatInvalide = 'date_format_invalide';

/// La date respecte le format mais n'existe pas au calendrier.
/// Exemples : `31112026` (31 novembre), `29022026` (2026 n'est pas bissextile).
const String kRefusDateNonCalendaire = 'date_non_calendaire';

/// Le numéro de réunion est absent (ancre illisible, code de réunion illisible).
const String kRefusReunionAbsente = 'reunion_absente';

/// Le numéro de course est absent.
const String kRefusCourseAbsente = 'course_absente';

/// Un numéro n'est pas strictement positif (0, négatif).
const String kRefusNumeroNonPositif = 'numero_non_positif';

/// L'ancre ne porte pas la forme `R{n}C{n}`.
const String kRefusAncreIllisible = 'ancre_illisible';

/// Le numéro de course porté par `anchor` ne correspond pas à `numCourse`.
const String kRefusAncreIncoherente = 'ancre_incoherente_avec_numcourse';

/// `ZtReunion` et `ZtCourse` ne décrivent pas la même course.
const String kRefusContradictionReunionCourse = 'contradiction_reunion_course';

/// Ni `ZtReunion` ni `ZtCourse` n'ont été fournis.
const String kRefusAucuneSource = 'aucune_source';

// ─── Résultat ──────────────────────────────────────────────────────────────

/// Identité canonique résolue d'une course.
///
/// ⚠️ Les deux clés sont FOURNIES PAR LES FONCTIONS EXISTANTES de
///    `identifiants.dart`. Aucune n'est recalculée ici.
class IdentiteCourseT0 {
  /// Date au format ISO `yyyy-MM-dd`, validée au calendrier.
  final String dateIso;

  /// Numéro de réunion, strictement positif.
  final int reunion;

  /// Numéro de course, strictement positif.
  final int course;

  /// Clé de RAPPROCHEMENT — `cleCourseIdentite()`, préfixe `ci_`.
  /// C'est elle qui porte l'unicité du contrat (§4 : `NOT NULL UNIQUE`).
  final String cleIdentite;

  /// Clé TECHNIQUE — `cleCourse()`, préfixe `co_`, SANS hippodrome.
  final String cleCourse;

  const IdentiteCourseT0({
    required this.dateIso,
    required this.reunion,
    required this.course,
    required this.cleIdentite,
    required this.cleCourse,
  });

  @override
  String toString() =>
      'IdentiteCourseT0($dateIso, R$reunion, C$course, $cleIdentite)';
}

/// Résolution d'identité : soit une identité, soit un refus motivé.
///
/// ⚠️ Aucun des deux champs n'est « partiel » : quand [identite] est `null`,
///    [motifRefus] et [diagnosticRefus] sont RENSEIGNÉS, et réciproquement.
class ResolutionIdentiteT0 {
  final IdentiteCourseT0? identite;

  /// Code stable du refus (voir `kRefus*`). `null` si résolu.
  final String? motifRefus;

  /// Diagnostic lisible, explicite. `null` si résolu.
  final String? diagnosticRefus;

  const ResolutionIdentiteT0._({
    required this.identite,
    required this.motifRefus,
    required this.diagnosticRefus,
  });

  factory ResolutionIdentiteT0.resolue(IdentiteCourseT0 identite) =>
      ResolutionIdentiteT0._(
        identite: identite,
        motifRefus: null,
        diagnosticRefus: null,
      );

  factory ResolutionIdentiteT0.refusee(String motif, String diagnostic) =>
      ResolutionIdentiteT0._(
        identite: null,
        motifRefus: motif,
        diagnosticRefus: diagnostic,
      );

  bool get resolu => identite != null;

  @override
  String toString() =>
      resolu ? identite.toString() : 'Refus($motifRefus : $diagnosticRefus)';
}

// ─── Validation de la date ─────────────────────────────────────────────────

/// Convertit STRICTEMENT `ddmmyyyy` en `yyyy-MM-dd`.
///
/// Rend `null` si la date est mal formée OU si elle n'existe pas réellement au
/// calendrier — années bissextiles incluses. Le contrôle calendaire n'est pas
/// une heuristique : `DateTime` normalise silencieusement (le 31 novembre
/// devient le 1er décembre, le 29 février d'une année non bissextile devient
/// le 1er mars). On compare donc l'aller-retour, ce qui DÉTECTE la
/// normalisation au lieu de la subir.
String? dateIsoDepuisDdmmyyyy(String? dateStr) {
  if (dateStr == null) return null;
  final d = dateStr.trim();
  if (d.length != 8) return null;
  if (!RegExp(r'^\d{8}$').hasMatch(d)) return null;

  final jour = int.parse(d.substring(0, 2));
  final mois = int.parse(d.substring(2, 4));
  final annee = int.parse(d.substring(4, 8));

  if (annee < 1) return null;
  if (mois < 1 || mois > 12) return null;
  if (jour < 1 || jour > 31) return null;

  // Contrôle calendaire réel : la normalisation de DateTime révèle le mensonge.
  final essai = DateTime(annee, mois, jour);
  if (essai.year != annee || essai.month != mois || essai.day != jour) {
    return null;
  }

  final mm = mois.toString().padLeft(2, '0');
  final jj = jour.toString().padLeft(2, '0');
  return '$annee-$mm-$jj';
}

/// Distingue les trois causes d'échec de date, pour un diagnostic honnête.
String _motifDate(String? dateStr) {
  if (dateStr == null || dateStr.trim().isEmpty) return kRefusDateAbsente;
  final d = dateStr.trim();
  if (d.length != 8 || !RegExp(r'^\d{8}$').hasMatch(d)) {
    return kRefusDateFormatInvalide;
  }
  return kRefusDateNonCalendaire;
}

// ─── Lecture des numéros ───────────────────────────────────────────────────

/// Extrait `(réunion, course)` d'une ancre de la forme `R{n}C{n}`.
///
/// Rend `null` si l'ancre ne porte pas cette forme. Le `trim` périphérique est
/// autorisé (la production le fait déjà) ; aucune autre tolérance n'est
/// ajoutée : pas de casse, pas de séparateur, pas de valeur par défaut.
({int reunion, int course})? numerosDepuisAnchor(String? anchor) {
  if (anchor == null) return null;
  final m = RegExp(r'^R(\d+)C(\d+)$').firstMatch(anchor.trim());
  if (m == null) return null;
  final r = int.tryParse(m.group(1)!);
  final c = int.tryParse(m.group(2)!);
  if (r == null || c == null) return null;
  return (reunion: r, course: c);
}

/// Extrait le numéro de réunion d'un code de réunion (`R3` → `3`).
/// Rend `null` si le code n'est pas de cette forme.
int? numeroDepuisCodeReunion(String? code) {
  if (code == null) return null;
  final m = RegExp(r'^R(\d+)$').firstMatch(code.trim());
  if (m == null) return null;
  return int.tryParse(m.group(1)!);
}

// ─── Résolution ────────────────────────────────────────────────────────────

/// Résout l'identité canonique d'une course pour la capture T₀.
///
/// DEUX CONTEXTES SONT ACCEPTÉS.
///
///   1. [reunion] fourni : son contexte authentique fait foi —
///      `dateStr` pour la date, `code` pour la réunion, `course.numCourse`
///      pour la course. Si [course] est AUSSI fourni, sa cohérence est
///      VÉRIFIÉE ; une contradiction est un refus, jamais un arbitrage
///      silencieux en faveur de l'une des deux sources.
///
///   2. [course] seul : `dateStr` doit fournir une date authentique et valide,
///      et `anchor` doit identifier sans ambiguïté la réunion ET la course,
///      le numéro de course porté par l'ancre devant correspondre à
///      `numCourse`.
ResolutionIdentiteT0 resoudreIdentiteT0({
  ZtCourse? course,
  ZtReunion? reunion,
}) {
  if (course == null && reunion == null) {
    return ResolutionIdentiteT0.refusee(
      kRefusAucuneSource,
      'Aucune source : ni ZtReunion ni ZtCourse fournis.',
    );
  }

  // ── Source de la date ────────────────────────────────────────────────────
  final String? dateStrSource =
      reunion?.dateStr ?? course?.dateStr; // reunion prioritaire
  final String? dateIso = dateIsoDepuisDdmmyyyy(dateStrSource);
  if (dateIso == null) {
    return ResolutionIdentiteT0.refusee(
      _motifDate(dateStrSource),
      'Date « ${dateStrSource ?? 'null'} » inexploitable : '
          'aucune identité ne peut être construite sans date authentique.',
    );
  }

  // ── Source du numéro de course ───────────────────────────────────────────
  //    `ZtReunion` n'a pas de numéro de course : il vient de `ZtCourse`.
  final int? numCourse = course?.numCourse;
  if (numCourse == null) {
    return ResolutionIdentiteT0.refusee(
      kRefusCourseAbsente,
      'Numéro de course absent : ZtCourse.numCourse n\'est pas fourni.',
    );
  }
  if (numCourse <= 0) {
    return ResolutionIdentiteT0.refusee(
      kRefusNumeroNonPositif,
      'Numéro de course non strictement positif : $numCourse.',
    );
  }

  // ── Source du numéro de réunion ──────────────────────────────────────────
  int? numReunion;
  if (reunion != null) {
    numReunion = numeroDepuisCodeReunion(reunion.code);
  } else {
    final n = numerosDepuisAnchor(course?.anchor);
    if (n == null) {
      return ResolutionIdentiteT0.refusee(
        course?.anchor == null || course!.anchor.trim().isEmpty
            ? kRefusReunionAbsente
            : kRefusAncreIllisible,
        'Ancre « ${course?.anchor ?? 'null'} » : numéro de réunion '
            'indéterminable. Aucun numéro n\'est inventé.',
      );
    }
    numReunion = n.reunion;
    // Le numéro de course de l'ancre doit concorder avec `numCourse`.
    if (n.course != numCourse) {
      return ResolutionIdentiteT0.refusee(
        kRefusAncreIncoherente,
        'Contradiction : anchor « ${course?.anchor} » porte la course '
            '${n.course}, mais numCourse vaut $numCourse.',
      );
    }
  }

  if (numReunion == null) {
    return ResolutionIdentiteT0.refusee(
      kRefusReunionAbsente,
      'Code de réunion « ${reunion?.code ?? 'null'} » inexploitable.',
    );
  }
  if (numReunion <= 0) {
    return ResolutionIdentiteT0.refusee(
      kRefusNumeroNonPositif,
      'Numéro de réunion non strictement positif : $numReunion.',
    );
  }

  // ── Cohérence entre les deux sources, quand les deux sont présentes ──────
  if (reunion != null && course != null) {
    // 1) Dates : les deux doivent décrire le même jour.
    final dateCourse = dateIsoDepuisDdmmyyyy(course.dateStr);
    if (course.dateStr.trim().isNotEmpty && dateCourse != dateIso) {
      return ResolutionIdentiteT0.refusee(
        kRefusContradictionReunionCourse,
        'Contradiction de date : ZtReunion « ${reunion.dateStr} » ($dateIso) '
            'contre ZtCourse « ${course.dateStr} » ($dateCourse).',
      );
    }
    // 2) Ancre : si elle est renseignée, elle doit concorder.
    if (course.anchor.trim().isNotEmpty) {
      final n = numerosDepuisAnchor(course.anchor);
      if (n == null) {
        return ResolutionIdentiteT0.refusee(
          kRefusAncreIllisible,
          'Ancre « ${course.anchor} » illisible alors que ZtReunion est fourni : '
              'la cohérence ne peut pas être vérifiée.',
        );
      }
      if (n.reunion != numReunion || n.course != numCourse) {
        return ResolutionIdentiteT0.refusee(
          kRefusContradictionReunionCourse,
          'Contradiction : ancre « ${course.anchor} » (R${n.reunion}C${n.course}) '
              'contre ZtReunion R$numReunion et numCourse $numCourse.',
        );
      }
    }
  }

  // ── Calcul par les FONCTIONS EXISTANTES ─────────────────────────────────
  //    Aucune reproduction d'algorithme, aucun préfixe recopié.
  final cleIdentite = ident.cleCourseIdentite(
    dateCourse: dateIso,
    reunion: numReunion,
    course: numCourse,
  );
  final cleCourse = ident.cleCourse(
    dateCourse: dateIso,
    reunion: numReunion,
    course: numCourse,
    // hippodrome volontairement OMIS : attribut, pas identité (§4).
  );

  return ResolutionIdentiteT0.resolue(IdentiteCourseT0(
    dateIso: dateIso,
    reunion: numReunion,
    course: numCourse,
    cleIdentite: cleIdentite,
    cleCourse: cleCourse,
  ));
}
