/// ═══════════════════════════════════════════════════════════════════════════
///  §11 — SERVICE DE LECTURE DES PROBABILITÉS DES `3 MODES × 4 RÉFÉRENCES`
///  Laboratoire IA — LECTURE SEULE
/// ═══════════════════════════════════════════════════════════════════════════
///
///  ── LE DÉFAUT MESURÉ QUE CE FICHIER FERME  `[MESURÉ]`
///
///  `probabilites_trois_modes.dart` sait calculer les probabilités calibrées
///  des 12 cases, `agenceur_cohorte_pc19.dart` sait lire la cohorte — et
///  `grep` sur `lib/` rendait **zéro** consommateur de production pour
///  `probabilitesTroisModes`. Le §3 de la consigne G exige la « consommation
///  effective par les outils concernés ». Ce fichier est ce point de
///  consommation : il joint les deux modules existants, sans en réécrire un
///  seul calcul.
///
///  ── POURQUOI PAS DANS `CohorteTroisModes`  `[DÉCISION]`
///
///  `CourseMatrice` ne porte AUCUNE probabilité (mesuré : ses quatre champs
///  sont `cleIdentite`, `matrice`, `motifRapprochement`, `aIdentitePmu`).
///  Y ajouter les probabilités aurait modifié PC-19, expressément terminé et
///  à ne pas reconstruire. On lit donc à côté, avec le MÊME service de
///  références (`lireQuatreReferences`) et le MÊME constructeur de matrice.
///
///  ── CE QUE CE FICHIER N'EST PAS ──────────────────────────────────────────
///
///   · ce n'est PAS un moteur concurrent : la probabilité vient de
///     `probabilitesTroisModes`, appelée telle quelle, avec son β par défaut ;
///   · il n'écrit RIEN, n'apprend RIEN, ne décide d'AUCUN pari ;
///   · il n'invente aucune référence absente : `null` + motif, et une case
///     sans probabilité est COMPTÉE comme telle.
library;

import 'dart:developer' as developer;

import 'package:flutter/foundation.dart' show kDebugMode;

import '../../data/connaissances/_adapters/depot_sqlite.dart';
import '../recherche/raccordement_seuils_d4.dart'
    show TableServie, servirTableDecisionnelle;
// ★ ANOMALIE 1 (§3.3) — repli sur l'état décisionnel de production. Les deux
//   symboles sont ceux déjà employés par les autres producteurs : aucune
//   formule, aucune table, aucun magasin concurrent n'est créé ici.
import '../ia_memory_service.dart' show IaMemoryService;
import '../recherche/score_brut_v6.dart' show poidsV6Projetes;
import '../recalibration_dynamique_store.dart' show MagasinCalibration;
import '../recherche/seuils_decisionnels_d4.dart'
    show TableCalibrationDecisionnelle;
import '../statistiques_comparatives.dart'
    show EtatPronostic, StatistiquesComparatives, ReferenceTemporelle;
import 'matrice_trois_modes_quatre_references.dart';
import 'probabilites_trois_modes.dart';

/// Motif : la base de connaissances n'est pas ouverte.
const String kMotifProbaDepotIndisponible = 'depot_non_ouvert';

/// Motif : aucune course n'a pu être lue.
const String kMotifProbaAucuneCourse = 'aucune_course_lue';

/// Motif : la lecture a échoué.
const String kMotifProbaLectureEchouee = 'lecture_probabilites_echouee';

/// Les probabilités d'UNE course, avec son identité.
class ProbabilitesCourseTroisModes {
  const ProbabilitesCourseTroisModes({
    required this.cleIdentite,
    required this.probabilites,
  });

  final String cleIdentite;
  final ProbabilitesTroisModes probabilites;
}

/// ★ L'AGRÉGAT PUBLIÉ — une seule entrée par case (mode, référence).
///
/// ⚠️ `moyenneProbabilite` est `null` quand AUCUNE case n'est disponible :
///    « pas de mesure » n'est pas « probabilité nulle ». C'est la distinction
///    que le §11 doit préserver, comme PC-19 le fait pour les payés.
class AgregatCaseProbabilites {
  const AgregatCaseProbabilites({
    required this.mode,
    required this.reference,
    required this.nbDisponibles,
    required this.nbIndisponibles,
    required this.sommeProbabilite,
    required this.motifs,
  });

  final ModePronostic mode;
  final ReferenceTemporelle reference;
  final int nbDisponibles;
  final int nbIndisponibles;

  /// Somme des probabilités de victoire TOP 1 effectivement calculées.
  final double sommeProbabilite;

  /// Motifs d'absence, par libellé stable — jamais un total muet.
  final Map<String, int> motifs;

  /// Probabilité moyenne, ou `null` si aucune case n'est disponible.
  double? get moyenneProbabilite =>
      nbDisponibles == 0 ? null : sommeProbabilite / nbDisponibles;

  int get nbCases => nbDisponibles + nbIndisponibles;
}

/// La cohorte enrichie de ses probabilités calibrées.
class CohortesProbabilitesTroisModes {
  const CohortesProbabilitesTroisModes({
    required this.courses,
    required this.nbCoursesLues,
    required this.agregats,
    required this.table,
    required this.tableServie,
    required this.motifIndisponibilite,
    required this.exclusions,
  });

  const CohortesProbabilitesTroisModes.indisponible(
    String motif, {
    required this.table,
    required this.tableServie,
  })  : courses = const <ProbabilitesCourseTroisModes>[],
        nbCoursesLues = 0,
        agregats = const <AgregatCaseProbabilites>[],
        motifIndisponibilite = motif,
        exclusions = const <String, int>{};

  final List<ProbabilitesCourseTroisModes> courses;
  final int nbCoursesLues;
  final List<AgregatCaseProbabilites> agregats;

  /// La table de calibration qui a produit TOUTES ces probabilités. Elle
  /// voyage avec elles : sans provenance, une probabilité n'est pas lisible.
  final TableCalibrationDecisionnelle table;

  /// La trace de la restauration §8.4 (`servirTableDecisionnelle`).
  final TableServie tableServie;

  final String? motifIndisponibilite;
  final Map<String, int> exclusions;

  bool get estDisponible => motifIndisponibilite == null;

  AgregatCaseProbabilites? agregatDe(
      ModePronostic m, ReferenceTemporelle r) {
    for (final AgregatCaseProbabilites a in agregats) {
      if (a.mode == m && a.reference == r) return a;
    }
    return null;
  }
}

/// Lit la cohorte et calcule les probabilités calibrées des 12 cases.
///
/// [limite] borne le nombre de courses lues, de la plus récente à la plus
/// ancienne. La borne est PUBLIÉE (`nbCoursesLues`), jamais silencieuse.
///
/// [magasin] est facultatif : sans lui, le magasin EFFECTIF de production est
/// employé s'il est préparé ; à défaut, la table LIVRÉE de Fable est servie et
/// [TableServie.motif] le dit.
///
/// ★ ANOMALIE 1 (§3.3) — LE LABORATOIRE NE SERVAIT JAMAIS LA CALIBRATION
///   RÉESTIMÉE.
///
///   DÉFAUT MESURÉ : cet appel recevait `magasin` et `ponderationsCourantes`
///   facultatifs, fournis par AUCUN appelant de production (le panneau
///   `PanneauProbabilitesAutonome` appelait `lireProbabilitesTroisModes(depot:,
///   limite:)`). La table servie aux 12 cases était donc TOUJOURS celle de
///   Fable, alors qu'une calibration réestimée pouvait être en vigueur.
///
///   CE QUI CHANGE : le repli sur le magasin effectif et sur les pondérations
///   canoniques (`poidsV6Projetes`) est fait ICI, comme dans
///   `contexteD4PourCourse` et `deciderOuLire`. Un magasin ou des pondérations
///   fournis EXPLICITEMENT restent prioritaires : le test garde la main.
///   ⚠️ Magasin non préparé ⇒ `null` ⇒ comportement d'avant, à l'identique.
Future<CohortesProbabilitesTroisModes> lireProbabilitesTroisModes({
  required DepotSqlite depot,
  int limite = 200,
  MagasinCalibration? magasin,
  Map<String, double>? ponderationsCourantes,
}) async {
  // ★ ANOMALIE 1 — repli sur l'état de production, calé sur le MÊME θ que les
  //   pondérations : les deux lectures sont synchrones (aucune I/O).
  final MagasinCalibration? magasinEmploye =
      magasin ?? IaMemoryService.instance.magasinCalibrationEffectif();
  final TableServie servie = servirTableDecisionnelle(
    magasin: magasinEmploye,
    ponderationsCourantes:
        ponderationsCourantes ?? poidsV6Projetes(IaMemoryService.instance.thetaV6),
  );
  final TableCalibrationDecisionnelle table = servie.table;
  try {
    final List<Map<String, Object?>> lignes =
        await depot.requeteBruteParametree(
      //   ★★ G.70 — ANOMALIE 7 (D7-C) : `arrivee_groupes` est lu ici parce
      //   qu'il rend le mode ③ disponible, et que PC-19 n'admet les références
      //   PMU QUE dans ce mode. Sans lui, les cases PMU du tableau comparatif
      //   étaient TOUJOURS vides — mesuré par sonde : `pmuT0 top1 = null`.
      'SELECT p.cle_identite, p.arrivee_groupes FROM c56_pronostic_initial p '
      'WHERE p.cle_identite IS NOT NULL AND p.cle_identite <> \'\' '
      'ORDER BY p.instant_t0 DESC '
      'LIMIT ?',
      <Object?>[limite],
    );
    if (lignes.isEmpty) {
      return CohortesProbabilitesTroisModes.indisponible(
        kMotifProbaAucuneCourse,
        table: table,
        tableServie: servie,
      );
    }

    final StatistiquesComparatives st = StatistiquesComparatives(depot: depot);
    final List<ProbabilitesCourseTroisModes> courses =
        <ProbabilitesCourseTroisModes>[];
    final Map<String, int> exclusions = <String, int>{};

    for (final Map<String, Object?> l in lignes) {
      final Object? ci = l['cle_identite'];
      if (ci is! String || ci.isEmpty) {
        exclusions[kMotifReferenceAbsente] =
            (exclusions[kMotifReferenceAbsente] ?? 0) + 1;
        continue;
      }
      // ── Les quatre références, par le service EXISTANT ────────────────────
      final Map<ReferenceTemporelle, EtatPronostic?> quatre =
          await st.lireQuatreReferences(ci);
      // ── Les probabilités, par le module EXISTANT ─────────────────────────
      //   ★★ G.70 — l'arrivée conservée est TRANSMISE : c'est elle qui rend
      //   le mode ③ disponible, donc les références PMU. Le décodeur est celui
      //   de l'agenceur PC-19 (même format `"3,7,1"`, aucune seconde règle).
      final List<String> arriveePayee = _lireArriveeConservee(
        l['arrivee_groupes'] is String ? l['arrivee_groupes']! as String : null,
      );
      final ProbabilitesTroisModes p = probabilitesTroisModes(
        cleIdentite: ci,
        quatreReferences: quatre,
        table: table,
        arriveePayee: arriveePayee,
      );
      courses.add(ProbabilitesCourseTroisModes(
        cleIdentite: ci,
        probabilites: p,
      ));
    }

    if (courses.isEmpty) {
      return CohortesProbabilitesTroisModes(
        courses: const <ProbabilitesCourseTroisModes>[],
        nbCoursesLues: lignes.length,
        agregats: const <AgregatCaseProbabilites>[],
        table: table,
        tableServie: servie,
        motifIndisponibilite: kMotifProbaAucuneCourse,
        exclusions: exclusions,
      );
    }

    return CohortesProbabilitesTroisModes(
      courses: courses,
      nbCoursesLues: lignes.length,
      agregats: agregerProbabilitesTroisModes(courses),
      table: table,
      tableServie: servie,
      motifIndisponibilite: null,
      exclusions: exclusions,
    );
  } catch (e, st) {
    if (kDebugMode) {
      developer.log('Service probabilités 3 × 4 : $e',
          name: 'PROBA-3x4', error: e, stackTrace: st);
    }
    return CohortesProbabilitesTroisModes.indisponible(
      kMotifProbaLectureEchouee,
      table: table,
      tableServie: servie,
    );
  }
}

/// ★★ G.70 — L'ARRIVÉE CONSERVÉE, DÉCODÉE TELLE QU'ELLE EST ÉCRITE.
///
/// Format vérifié à la source : `arrivee_groupes` est une chaîne du type
/// `"3,7,1"` — ce n'est PAS du JSON (`lecture_externe_t0.dart:497`).
///
/// ⚠️ La règle de décodage est celle de l'agenceur PC-19 (`_lireArrivee`),
///    reprise à l'identique : un jeton non entier ou non strictement positif
///    est IGNORÉ, jamais converti ni complété. Aucun numéro n'est ajouté.
///
/// ⚠️ Une arrivée vide ou illisible rend une liste VIDE : le mode ③ reste
///    alors indisponible avec `resultat_officiel_requis`, et AUCUNE arrivée
///    n'est fabriquée.
List<String> _lireArriveeConservee(String? arrivee) {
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

/// ★ AGRÉGATION PURE — testable sans SQLite, donc sans base réelle.
///
/// Elle produit EXACTEMENT douze agrégats, un par case, y compris les cases
/// dont aucune course ne porte la probabilité. Une case silencieusement omise
/// se lirait comme « case qui n'existe pas », ce qui serait une autre
/// affirmation.
List<AgregatCaseProbabilites> agregerProbabilitesTroisModes(
  List<ProbabilitesCourseTroisModes> courses,
) {
  final List<AgregatCaseProbabilites> out = <AgregatCaseProbabilites>[];
  for (final ModePronostic mode in ModePronostic.values) {
    for (final ReferenceTemporelle ref in ReferenceTemporelle.values) {
      int dispo = 0;
      int indispo = 0;
      double somme = 0.0;
      final Map<String, int> motifs = <String, int>{};
      for (final ProbabilitesCourseTroisModes c in courses) {
        final ProbabilitesCase? k = c.probabilites.caseDe(mode, ref);
        if (k == null) {
          indispo++;
          motifs['case_absente'] = (motifs['case_absente'] ?? 0) + 1;
          continue;
        }
        final double? p = k.probabiliteVictoireTop1;
        if (p == null || !p.isFinite) {
          indispo++;
          final String m = k.motifAbsence?.name ?? 'probabilite_absente';
          motifs[m] = (motifs[m] ?? 0) + 1;
          continue;
        }
        dispo++;
        somme += p;
      }
      out.add(AgregatCaseProbabilites(
        mode: mode,
        reference: ref,
        nbDisponibles: dispo,
        nbIndisponibles: indispo,
        sommeProbabilite: somme,
        motifs: motifs,
      ));
    }
  }
  return out;
}
