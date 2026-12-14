/// ═══════════════════════════════════════════════════════════════════════════
///  PC-19 — AGENCEUR DE COHORTE : LE LECTEUR UNIQUE DES OUTILS
///  Laboratoire IA — LECTURE SEULE
/// ═══════════════════════════════════════════════════════════════════════════
///
///  RÔLE
///  ────
///  Un seul point de lecture pour les huit consommateurs recensés. Chacun
///  obtenait jusqu'ici ses chiffres de sa propre source ; ils reçoivent
///  désormais, via cet agenceur, une matrice `3 modes × 4 références`
///  IDENTIQUE et déjà construite.
///
///  ── POURQUOI UN AGENCEUR, ET NON HUIT LECTURES ───────────────────────────
///  Huit lectures indépendantes redonneraient huit conventions. C'est
///  exactement le défaut qu'une source unique supprime. Ici :
///    · la résolution des identités est faite UNE fois (`construireIndexIdentites`) ;
///    · les quatre références sont lues par le service EXISTANT
///      (`StatistiquesComparatives.lireQuatreReferences`), qui porte la règle
///      temporelle stricte déjà prouvée par 34 tests ;
///    · la matrice est construite par `construireMatriceTroisModes`, déjà
///      testé, qui REFUSE les incompatibilités de nature.
///  Ce fichier n'ajoute AUCUNE convention : il assemble.
///
///  ── CE QUE CE FICHIER NE FAIT PAS ────────────────────────────────────────
///   · il n'écrit RIEN ;
///   · il n'entre pas dans l'apprentissage ;
///   · il ne fabrique aucune référence absente : `null` + motif ;
///   · il ne remplace pas les consommateurs : il leur fournit une source.
library;

import 'dart:developer' as developer;

import 'package:flutter/foundation.dart' show kDebugMode;

import '../../data/connaissances/_adapters/depot_sqlite.dart';
import '../statistiques_comparatives.dart'
    show
        EtatPronostic,
        ReferenceTemporelle,
        ResolutionIdentitePmu,
        StatistiquesComparatives;
import 'matrice_trois_modes_quatre_references.dart';

/// Motif : la base de connaissances n'est pas ouverte sur cet appareil.
const String kMotifAgenceurDepotIndisponible = 'depot_non_ouvert';

/// Motif : la cohorte ne contient aucune course exploitable.
const String kMotifAgenceurCohorteVide = 'cohorte_vide';

/// Motif : la lecture a échoué.
const String kMotifAgenceurLectureEchouee = 'lecture_cohorte_echouee';

/// Une course de la cohorte, avec sa matrice et ses métadonnées de résolution.
class CourseMatrice {
  const CourseMatrice({
    required this.cleIdentite,
    required this.matrice,
    required this.motifRapprochement,
    required this.aIdentitePmu,
  });

  final String cleIdentite;
  final MatriceTroisModes matrice;

  /// Motif de rapprochement d'identité, tel que rendu par le service existant.
  final String motifRapprochement;

  /// `true` si une identité PMU a été résolue (donc si les références PMU
  /// peuvent exister). ⚠️ Ce n'est PAS une garantie qu'elles existent.
  final bool aIdentitePmu;
}

/// La cohorte complète, telle que la reçoivent les huit consommateurs.
class CohorteTroisModes {
  const CohorteTroisModes({
    required this.courses,
    required this.nbCoursesInventoriees,
    required this.exclusions,
    required this.motifIndisponibilite,
  });

  const CohorteTroisModes.indisponible(String motif)
      : courses = const <CourseMatrice>[],
        nbCoursesInventoriees = 0,
        exclusions = const <String, int>{},
        motifIndisponibilite = motif;

  final List<CourseMatrice> courses;
  final int nbCoursesInventoriees;

  /// Exclusions par MOTIF — jamais un total muet.
  final Map<String, int> exclusions;

  final String? motifIndisponibilite;

  bool get estDisponible => motifIndisponibilite == null;
  bool get estVide => courses.isEmpty;

  /// Compte les cases DISPONIBLES d'un mode sur une référence, tous cours
  /// confondus. C'est la mesure exploitable par les consommateurs.
  int compteCases(ModePronostic mode, ReferenceTemporelle ref) {
    int n = 0;
    for (final CourseMatrice c in courses) {
      final CaseMatrice? cs = c.matrice.caseDe(mode, ref);
      if (cs != null && cs.estDisponible) n++;
    }
    return n;
  }

  /// Moyenne de `payesDansTop3` pour un mode et une référence évaluables.
  ///
  /// Rend `null` s'il n'existe AUCUNE case évaluée : « aucune donnée » n'est
  /// pas « zéro payé ». C'est la distinction que PC-19 doit préserver.
  double? moyennePayesDansTop3(ModePronostic mode, ReferenceTemporelle ref) {
    int somme = 0;
    int n = 0;
    for (final CourseMatrice c in courses) {
      final CaseMatrice? cs = c.matrice.caseDe(mode, ref);
      final int? p = cs?.payesDansTop3;
      if (p == null) continue;
      somme += p;
      n++;
    }
    return n == 0 ? null : somme / n;
  }

  /// Nombre de cases ÉVALUÉES pour un mode et une référence.
  int compteEvaluees(ModePronostic mode, ReferenceTemporelle ref) {
    int n = 0;
    for (final CourseMatrice c in courses) {
      final CaseMatrice? cs = c.matrice.caseDe(mode, ref);
      if (cs != null && cs.estEvaluee) n++;
    }
    return n;
  }
}

/// Lit la cohorte et construit les matrices.
///
/// [limite] borne le nombre de courses, de la plus récente à la plus ancienne.
/// La borne est PUBLIÉE (`nbCoursesInventoriees`), jamais silencieuse.
Future<CohorteTroisModes> lireCohorteTroisModes({
  required DepotSqlite depot,
  int limite = 200,
}) async {
  try {
    final StatistiquesComparatives st = StatistiquesComparatives(depot: depot);

    // ── 1. Inventaire — une seule requête ──────────────────────────────────
    final List<Map<String, Object?>> lignes =
        await depot.requeteBruteParametree(
      'SELECT p.cle_identite, p.nombre_partants, p.arrivee_groupes '
      'FROM c56_pronostic_initial p '
      'WHERE p.cle_identite IS NOT NULL AND p.cle_identite <> \'\' '
      'ORDER BY p.instant_t0 DESC '
      'LIMIT ?',
      <Object?>[limite],
    );
    if (lignes.isEmpty) {
      return const CohorteTroisModes.indisponible(kMotifAgenceurCohorteVide);
    }

    // ── 2. Index d'identités — construit UNE fois ──────────────────────────
    final Map<String, ResolutionIdentitePmu> index =
        await st.construireIndexIdentites();

    final List<CourseMatrice> courses = <CourseMatrice>[];
    final Map<String, int> exclusions = <String, int>{};

    for (final Map<String, Object?> l in lignes) {
      final Object? ci = l['cle_identite'];
      if (ci is! String || ci.isEmpty) {
        exclusions[kMotifReferenceAbsente] =
            (exclusions[kMotifReferenceAbsente] ?? 0) + 1;
        continue;
      }

      final ResolutionIdentitePmu? r = index[ci];
      final bool aIdentitePmu = r?.resolution.identite != null;
      final String motif = r == null
          ? 'introuvable'
          : r.resolution.motif.name;

      // ── 3. Les QUATRE références, par le service EXISTANT ────────────────
      final Map<ReferenceTemporelle, EtatPronostic?> quatre =
          await st.lireQuatreReferences(ci);

      // ── 4. L'arrivée conservée, seule source du résultat officiel ────────
      final List<String> arriveePayee =
          _lireArrivee(l['arrivee_groupes'] as String?);

      final Object? np = l['nombre_partants'];
      final int? nbInscrits = np is int ? np : null;

      courses.add(CourseMatrice(
        cleIdentite: ci,
        aIdentitePmu: aIdentitePmu,
        motifRapprochement: motif,
        matrice: construireMatriceTroisModes(
          cleIdentite: ci,
          quatreReferences: quatre,
          arriveePayee: arriveePayee,
          nbInscrits: nbInscrits,
          // ⚠️ `nombre_partants` est l'effectif du CHAMP ANALYSÉ, pas le
          //    nombre d'inscrits réglementaire. On ne s'en sert que comme
          //    BORNE INFÉRIEURE, jamais comme effectif exact.
          nbPlacesPayees: _placesBornees(nbInscrits),
        ),
      ));
    }

    if (courses.isEmpty) {
      return CohorteTroisModes(
        courses: const <CourseMatrice>[],
        nbCoursesInventoriees: lignes.length,
        exclusions: exclusions,
        motifIndisponibilite: kMotifAgenceurCohorteVide,
      );
    }

    return CohorteTroisModes(
      courses: courses,
      nbCoursesInventoriees: lignes.length,
      exclusions: exclusions,
      motifIndisponibilite: null,
    );
  } catch (e, st) {
    if (kDebugMode) {
      developer.log('Agenceur PC-19 : $e',
          name: 'PC-19', error: e, stackTrace: st);
    }
    return const CohorteTroisModes.indisponible(kMotifAgenceurLectureEchouee);
  }
}

/// Places payées à partir d'une borne INFÉRIEURE d'effectif.
///
/// ⚠️ Règle PMU : 2 places de 4 à 7 inscrits, 3 dès 8, aucun pari sous 4.
///    Avec une simple borne, on ne peut CONCLURE que si la borne garantit
///    déjà le maximum (≥ 8 ⇒ 3 places). Entre 4 et 7, la borne suffit aussi
///    pour 2 places. Sous 4, le doute interdit de conclure : `null`.
int? _placesBornees(int? borne) {
  if (borne == null) return null;
  if (borne >= 8) return 3;
  if (borne >= 4) return 2;
  return null;
}

/// Décode l'arrivée conservée. Format réel `"3,7,1"`, jamais du JSON.
List<String> _lireArrivee(String? arrivee) {
  if (arrivee == null) return const <String>[];
  final String s = arrivee.trim();
  if (s.isEmpty) return const <String>[];
  final List<String> out = <String>[];
  for (final String jeton in s.split(',')) {
    final String t = jeton.trim();
    if (t.isEmpty) continue;
    final int? n = int.tryParse(t);
    if (n == null || n <= 0) continue;
    out.add(t);
  }
  return out;
}
