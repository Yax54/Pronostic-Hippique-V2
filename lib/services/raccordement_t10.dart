// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 2 / É5 — RACCORDEMENT 2 et RACCORDEMENT 4
//  QUALIFICATION TEMPORELLE DES DONNÉES EXTERNES  +  VERROU EFFECTIF T−10
//
//  ── LE CONSTAT MESURÉ QUI A RENDU CE FICHIER NÉCESSAIRE ──────────────────
//
//  `calculerDisponibiliteT10` (`lecture_externe_t0.dart:145`) n'avait AUCUN
//  appelant hors de son propre fichier `[MESURÉ]` :
//      grep -rn "calculerDisponibiliteT10" lib/ | grep -v lecture_externe_t0
//      → aucune ligne.
//  Et `c56_verrou` (schéma v6, l.281) n'était écrite par AUCUN code de
//  production `[MESURÉ]` :
//      grep -rn "c56_verrou" lib/ | grep -v schema_v
//      → aucune ligne.
//  ⇒ Les trois états `true`/`false`/`null` étaient produits, mais jamais
//    CONSOMMÉS par un mécanisme de qualification ; et le verrou T−10 était un
//    CONCEPT du moteur de contrôle, pas une décision APPLIQUÉE.
//
//  ── CE QUE CE FICHIER RACCORDE, ET DANS QUEL ORDRE ───────────────────────
//
//    RACCORDEMENT 2 — la qualification temporelle est branchée sur le chemin
//      RÉEL d'exploitation des données externes :
//        `DepotPronosticsExternes.pourCourse`  →  les classements conservés
//        `qualifierClassementExterne`          →  l'état + le verdict T−10
//        `calculerDisponibiliteT10`            →  `disponible`/`indisponible`
//                                                 /`indetermine` (3 états)
//      Les trois états sont CONSERVÉS jusqu'à l'appelant, y compris `null`
//      pour la colonne `disponible_avant_t10`. Aucun `?? false`, aucun
//      `?? true` : ce serait convertir une absence de preuve en conclusion.
//      L'égalité exacte à T−10 est ADMISE — elle vient de
//      `calculerDisponibiliteT10` (`marge >= kFenetreVerrouillageT10`), et
//      elle n'est PAS réécrite ici.
//
//    RACCORDEMENT 4 — le verrou est APPLIQUÉ et PERSISTÉ :
//      · à `instant >= heureDepart − 10 min`, le pronostic est DÉFINITIVEMENT
//        figé ; la ligne `c56_verrou` est écrite UNE FOIS (`UNIQUE
//        (id_pronostic_initial)`) ;
//      · les informations PMU reçues ENSUITE restent lisibles, conservées et
//        exploitables — elles ne modifient JAMAIS le pronostic verrouillé ;
//      · le verrou N'EMPÊCHE JAMAIS de parier : il ne touche aucun pari, ni
//        l'acquisition, ni les résultats officiels.
//
//  ── LES SIX APPELANTS HISTORIQUES ────────────────────────────────────────
//
//  Aucun n'est modifié. Ce fichier ne remplace aucun site d'appel : il LIT
//  ce que la production a déjà écrit, et ÉCRIT uniquement dans `c56_verrou`,
//  table qui n'avait aucun écrivain avant lui.
//
//  ⚠️ PROTECTIONS ABSOLUES : fichier ADDITIF. Aucune formule, aucun poids,
//     aucun seuil, aucun critère, aucun coefficient n'est touché. β = 1,
//     λ = 0, Σ = 1,26, `kPurgeE1CActivee = false`, `_maxPronostics = 600`,
//     `_maxPronosticsAge = 90`, 18 coefficients externes NON activés.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter/foundation.dart';

import '../data/connaissances/_adapters/depot_sqlite.dart';
import '../data/connaissances/_adapters/pont_elo.dart';
import '../data/connaissances/_services/depot_pronostics_externes.dart';
import 'instantane_t0.dart';
import 'lecture_externe_t0.dart';
import 'source_projections.dart';

/// État APPLIQUÉ du verrou pour une course, à un instant donné.
///
/// ★ TROIS VALEURS, JAMAIS DEUX. `indetermine` n'est PAS `nonVerrouille` :
///   il signifie « aucune heure de départ exploitable », et confondre les deux
///   reviendrait à déclarer verrouillé — ou libre — un pronostic dont on ne
///   sait rien.
enum EtatVerrouT10 {
  /// `instant < heureDepart − 10 min` : le pronostic peut encore évoluer.
  nonVerrouille,

  /// `instant >= heureDepart − 10 min` : le pronostic est figé. L'égalité
  /// EXACTE à T−10 verrouille — c'est le contrat PMU-7.
  verrouille,

  /// Heure de départ indéterminable (sentinelle année 2000) : aucune
  /// conclusion, donc AUCUN verrou posé sur une heure inventée.
  indetermine,
}

/// Résultat de la qualification d'une acquisition externe pour une course.
///
/// Chaque champ est soit RENSEIGNÉ, soit NUL. Aucune valeur n'est devinée.
class QualificationExterneCourse {
  const QualificationExterneCourse({
    required this.dateCourse,
    required this.reunion,
    required this.course,
    required this.verdictT10,
    required this.etat,
    required this.classements,
    required this.retenus,
    required this.ecartes,
    required this.motif,
    this.lectureEnEchec = false,
  });

  final String dateCourse;
  final int reunion;
  final int course;

  /// Verdict temporel de la course : `disponible`, `indisponible` ou
  /// `indetermine`, calculé par `calculerDisponibiliteT10`. `null` quand
  /// AUCUNE acquisition n'existe : il n'y a alors rien à qualifier, et
  /// fabriquer un verdict serait inventer une preuve.
  final VerdictT10? verdictT10;

  /// État qualifié du classement, quand il y en a un.
  final ClassementExterneQualifie? etat;

  /// Tous les classements relus, avec leur qualification (un par auteur
  /// distinct). Ordre stable : par auteur.
  final List<ClassementExterneQualifie> classements;

  /// Classements EXPLOITABLES avant T−10 : `etat` vaut `complet` ou
  /// `partiel` ET le verdict est `disponible`.
  final List<ClassementExterneQualifie> retenus;

  /// Classements reçus mais NON exploitables pour le verrou, avec la raison.
  /// Ils ne sont NI supprimés NI détruits — la donnée post-T−10 reste
  /// conservée et exploitable (PMU-4).
  final List<({ClassementExterneQualifie classement, String motif})> ecartes;

  /// Diagnostic lisible, jamais vide.
  final String motif;

  /// Vrai UNIQUEMENT quand la LECTURE des acquisitions a échoué (exception du
  /// dépôt), et non quand elle a réussi en rendant zéro ligne.
  ///
  /// ★ POURQUOI CE CHAMP EXISTE (ARB-53 §3 / contre-épreuve G) :
  ///   `classements.isEmpty` recouvre deux situations RADICALEMENT distinctes :
  ///     · aucune source n'a publié          → état NORMAL, définitif ;
  ///     · le dépôt n'a pas pu être lu       → INCIDENT TECHNIQUE, à réessayer.
  ///   Les confondre présenterait une panne de lecture comme une absence
  ///   d'information — c'est-à-dire comme une conclusion.
  final bool lectureEnEchec;

  /// Vrai si au moins un classement est exploitable avant T−10.
  bool get exploitable => retenus.isNotEmpty;

  /// Vrai si le verdict est EXPLICITEMENT `indisponible` (départ connu,
  /// acquisition trop tardive). Distinct de « indetermine ».
  bool get tropTardif => verdictT10?.estIndisponible ?? false;

  /// Vrai si aucune conclusion n'est possible.
  bool get indetermine => verdictT10?.estIndetermine ?? true;

  @override
  String toString() => 'QualificationExterneCourse(R${reunion}C$course, '
      '${verdictT10?.disponibilite.name ?? "aucune acquisition"}, '
      'retenus=${retenus.length}, écartés=${ecartes.length})';
}

/// Résultat de l'application du verrou.
class ResultatVerrouT10 {
  const ResultatVerrouT10({
    required this.etat,
    this.instantVerrouillage,
    this.cibleT10,
    this.ecrit = false,
    this.diagnostic = '',
  });

  final EtatVerrouT10 etat;

  /// Instant RÉEL auquel le verrou a été posé. `null` si non verrouillé.
  /// Il est CONSERVÉ en base : c'est la preuve temporelle du verrou, et elle
  /// est relue après redémarrage.
  final DateTime? instantVerrouillage;

  /// `heureDepart − 10 min` au moment du verrou. Conservé pour que la
  /// décision reste vérifiable après un report d'horaire.
  final DateTime? cibleT10;

  /// Vrai UNIQUEMENT si cet appel a réellement écrit la ligne `c56_verrou`.
  final bool ecrit;

  final String diagnostic;

  bool get verrouille => etat == EtatVerrouT10.verrouille;

  @override
  String toString() => 'ResultatVerrouT10(${etat.name}'
      '${instantVerrouillage == null ? '' : ', posé le '
          '${instantVerrouillage!.toUtc().toIso8601String()}'}'
      '${diagnostic.isEmpty ? '' : ', $diagnostic'})';
}

/// Compte rendu de la persistance d'une qualification.
///
/// ★ `ecartesNonEcrits` existe pour rendre VISIBLE le fait que les données
///   écartées ne sont pas persistées comme exploitables. Un compte rendu qui
///   ne porterait que `ecrites` laisserait croire que tout a été conservé de
///   la même façon.
class ResultatQualificationPersistee {
  const ResultatQualificationPersistee({
    required this.ecrites,
    required this.ecartesNonEcrits,
    required this.issues,
    required this.diagnostic,
  });

  /// Références qualifiées réellement ÉCRITES (`IssueReferenceExterne.ecrite`).
  final int ecrites;

  /// Classements écartés — CONSERVÉS BRUTS, jamais persistés ici.
  final int ecartesNonEcrits;

  /// Issue de CHAQUE tentative, dans l'ordre des `retenus`.
  final List<IssueReferenceExterne> issues;

  final String diagnostic;

  @override
  String toString() => 'ResultatQualificationPersistee($ecrites écrite(s), '
      '$ecartesNonEcrits écartée(s) non persistée(s), '
      '${issues.length} issue(s))';
}

/// Raccordements 2 et 4 : qualification temporelle + verrou T−10 effectif.
///
/// Injecter un [depot] rend le service testable sur une base temporaire ; en
/// production, `pont_elo` fournit le dépôt — donc EXACTEMENT celui que la
/// sauvegarde, la restauration et ELO utilisent. Aucun second magasin.
class RaccordementT10 {
  RaccordementT10({DepotSqlite? depot, DepotPronosticsExternes? externes})
      : _depotForce = depot,
        _externesForce = externes;

  final DepotSqlite? _depotForce;
  final DepotPronosticsExternes? _externesForce;

  DepotSqlite? get depot => _depotForce ?? PontElo.instance.depotPourSauvegarde;

  DepotPronosticsExternes get externes =>
      _externesForce ?? DepotPronosticsExternes.instance;

  static RaccordementT10 production() => RaccordementT10();

  // ══════════════════════════════════════════════════════════════════════
  //  RACCORDEMENT 2 — QUALIFICATION TEMPORELLE
  // ══════════════════════════════════════════════════════════════════════

  /// Qualifie les acquisitions externes RÉELLEMENT conservées pour une course.
  ///
  /// Ce n'est PAS un test de fonction isolée : la source est le dépôt de
  /// production (`pourCourse` → table `pronostics`), alimentée par
  /// `PmuProvider._conserverPronostic`. La qualification passe ensuite par
  /// `qualifierClassementExterne`, qui appelle `calculerDisponibiliteT10`.
  ///
  /// [heureDepartCourante] est l'heure de départ APPLICABLE MAINTENANT. Elle
  /// est fournie par l'appelant parce qu'un report de course doit changer
  /// l'éligibilité : la vérité est celle du calcul, pas celle d'une colonne
  /// figée à l'écriture.
  Future<QualificationExterneCourse> qualifierCourse({
    required String dateCourse,
    required int reunion,
    required int course,
    required int? nombrePartants,
    required DateTime? heureDepartCourante,
  }) async {
    final List<Map<String, Object?>> lignes;
    try {
      lignes = await externes.pourCourse(
        dateCourse: dateCourse,
        reunion: reunion,
        course: course,
      );
    } catch (e) {
      return QualificationExterneCourse(
        dateCourse: dateCourse,
        reunion: reunion,
        course: course,
        verdictT10: null,
        etat: null,
        classements: const <ClassementExterneQualifie>[],
        retenus: const <ClassementExterneQualifie>[],
        ecartes: const <({ClassementExterneQualifie classement, String motif})>[],
        motif: 'lecture impossible : $e. Aucune conclusion n\'est tirée, et '
            'aucun verdict n\'est fabriqué.',
        lectureEnEchec: true,
      );
    }

    if (lignes.isEmpty) {
      return QualificationExterneCourse(
        dateCourse: dateCourse,
        reunion: reunion,
        course: course,
        verdictT10: null,
        etat: null,
        classements: const <ClassementExterneQualifie>[],
        retenus: const <ClassementExterneQualifie>[],
        ecartes: const <({ClassementExterneQualifie classement, String motif})>[],
        motif: 'aucune acquisition externe conservée pour cette course. '
            'L\'absence est un état normal et ne bloque aucun calcul.',
      );
    }

    // ── Une qualification PAR AUTEUR distinct ────────────────────────────
    //
    //   ⚠️ Aucune fusion entre auteurs : deux avis distincts ne doivent pas
    //      être moyennés ni agrégés. `retenus` en contient plusieurs, et
    //      c'est à l'appelant de décider — ce fichier ne décide pas.
    final List<ClassementExterneQualifie> classements =
        <ClassementExterneQualifie>[];
    final List<ClassementExterneQualifie> retenus = <ClassementExterneQualifie>[];
    final List<({ClassementExterneQualifie classement, String motif})> ecartes =
        <({ClassementExterneQualifie classement, String motif})>[];
    VerdictT10? premierVerdict;

    for (final Map<String, Object?> l in lignes) {
      final List<int> classement = _classementDepuis(l);
      if (classement.isEmpty) {
        continue; // ligne sans classement lisible : ignorée, jamais inventée
      }
      // L'heure d'acquisition est CONSERVÉE, jamais remplacée par now().
      final DateTime? acquis = _dateDepuis(l['acquisLe']);
      // Heure applicable : celle de l'appelant (la plus récente connue),
      // sinon celle conservée avec la ligne.
      final DateTime? depart =
          heureDepartCourante ?? _dateDepuis(l['heureDepart']);

      final ClassementExterneQualifie q = qualifierClassementExterne(
        classement: classement,
        nombrePartants: nombrePartants,
        acquisLe: acquis,
        heureDepart: depart,
      );
      classements.add(q);
      premierVerdict ??= q.verdictT10;

      if (q.verdictT10.estDisponible) {
        retenus.add(q);
      } else {
        ecartes.add((
          classement: q,
          motif: q.verdictT10.estIndetermine
              ? 'preuve temporelle INDÉTERMINÉE (${q.verdictT10.motif}) : la '
                  'donnée est conservée, mais elle ne peut pas servir de base '
                  'au verrou'
              : 'acquisition NON disponible avant T−10 '
                  '(${q.verdictT10.motif}) : la donnée est conservée et reste '
                  'exploitable pour analyse, mais elle ne modifie pas le '
                  'pronostic verrouillé',
        ));
      }
    }

    final String motif;
    if (classements.isEmpty) {
      motif = 'classements conservés illisibles ou vides : aucune '
          'qualification produite, aucune valeur fabriquée.';
    } else if (retenus.isNotEmpty) {
      motif = '${retenus.length} classement(s) exploitable(s) avant T−10, '
          '${ecartes.length} écarté(s) et CONSERVÉ(s).';
    } else {
      motif = '${classements.length} classement(s) reçu(s), AUCUN exploitable '
          'avant T−10 (${ecartes.length} conservé(s) pour analyse).';
    }

    return QualificationExterneCourse(
      dateCourse: dateCourse,
      reunion: reunion,
      course: course,
      verdictT10: premierVerdict,
      etat: classements.isEmpty ? null : classements.first,
      classements: classements,
      retenus: retenus,
      ecartes: ecartes,
      motif: motif,
    );
  }

  // ══════════════════════════════════════════════════════════════════════
  //  RACCORDEMENT 2 bis — LA QUALIFICATION EST PERSISTÉE (c56_reference_externe)
  // ══════════════════════════════════════════════════════════════════════

  /// Conserve la QUALIFICATION d'une course dans `c56_reference_externe`.
  ///
  /// ── POURQUOI CE N'EST PAS UNE SECONDE LECTURE ───────────────────────────
  ///
  /// `DepotPronosticsExternes.conserver` écrit la donnée BRUTE reçue de la
  /// source. `DepotReferencesExternes.conserver` écrit la QUALIFICATION de
  /// cette donnée — c'est-à-dire le verdict `disponible` / `indisponible` /
  /// `indetermine` CALCULÉ par `calculerDisponibiliteT10`, rattaché au
  /// pronostic initial (`id_pronostic_initial`).
  ///
  /// Sans cette écriture, la qualification resterait calculée à la volée et
  /// rien ne prouverait qu'elle a été prononcée AVANT le verrou. Avec elle,
  /// la preuve est datée et relisible : la table porte `acquis_le` (jamais
  /// écrasé) et le verdict appliqué.
  ///
  /// ⚠️ SEULES LES DONNÉES `retenus` SONT PERSISTÉES COMME EXPLOITABLES.
  ///    Une donnée de `ecartes` est CONSERVÉE BRUTE (elle existe déjà dans la
  ///    table `pronostics`) mais elle n'est JAMAIS écrite ici comme
  ///    exploitable : c'est la garantie mécanique qu'elle ne peut pas être
  ///    relue plus tard comme une référence admissible.
  Future<ResultatQualificationPersistee> persisterQualification({
    required QualificationExterneCourse qualification,
    required String idPronosticInitial,
    required DateTime? heureDepartCourante,
  }) async {
    final DepotSqlite? d = depot;
    if (d == null) {
      return ResultatQualificationPersistee(
        ecrites: 0,
        ecartesNonEcrits: qualification.ecartes.length,
        issues: const <IssueReferenceExterne>[],
        diagnostic: 'dépôt structuré non ouvert : aucune qualification n\'est '
            'persistée. Rien n\'est annoncé comme écrit.',
      );
    }
    if (qualification.retenus.isEmpty) {
      return ResultatQualificationPersistee(
        ecrites: 0,
        ecartesNonEcrits: qualification.ecartes.length,
        issues: const <IssueReferenceExterne>[],
        diagnostic: 'aucun classement RETENU : ${qualification.ecartes.length} '
            'écarté(s) conservé(s) brut(s), AUCUN persisté comme exploitable. '
            'Aucune écriture.',
      );
    }

    final depotRefs = DepotReferencesExternes(d);
    final List<IssueReferenceExterne> issues = <IssueReferenceExterne>[];
    var ecrites = 0;

    // ── `acquis_le` : la preuve temporelle vient de la DONNÉE CONSERVÉE ──
    //
    //   ⚠️ Elle n'est PAS relue depuis `VerdictT10` (qui ne la porte pas :
    //      il ne conserve que la disponibilité et la marge). Elle est relue
    //      sur la ligne source, dans `DepotPronosticsExternes`, où
    //      `acquLe` a été écrit par `PmuProvider._conserverPronostic` au
    //      moment RÉEL de l'acquisition. Aucune valeur n'est reconstruite.
    final List<Map<String, Object?>> lignesSource;
    try {
      lignesSource = await externes.pourCourse(
        dateCourse: qualification.dateCourse,
        reunion: qualification.reunion,
        course: qualification.course,
      );
    } catch (e) {
      return ResultatQualificationPersistee(
        ecrites: 0,
        ecartesNonEcrits: qualification.ecartes.length,
        issues: const <IssueReferenceExterne>[],
        diagnostic: 'relecture des acquisitions impossible : $e. Aucune '
            'qualification n\'est persistée, et aucune date n\'est inventée.',
      );
    }

    for (final ClassementExterneQualifie q in qualification.retenus) {
      // ── Reconstruction du classement PUBLIÉ, dans l'ordre des rangs ────
      //   `rangs` est une Map numero→rang : l'ordre publié se retrouve en
      //   triant par rang. Aucun rang n'est inventé, aucune entrée ajoutée.
      final List<int> classement = (q.rangs.entries.toList()
            ..sort((a, b) => a.value.compareTo(b.value)))
          .map((e) => e.key)
          .toList(growable: false);
      if (classement.isEmpty) continue;

      // ── Ligne source correspondant à CE classement, et son `acquisLe` ──
      final String cleCible = classement.join(',');
      Map<String, Object?>? source;
      for (final Map<String, Object?> l in lignesSource) {
        if (_classementDepuis(l).join(',') == cleCible) {
          source = l;
          break;
        }
      }
      if (source == null) continue; // aucune ligne : rien n'est inventé
      final DateTime? acquis = _dateDepuis(source['acquisLe']);
      if (acquis == null) continue; // sans preuve d'acquisition : rien

      // ── L'auteur revendiqué est celui de la LIGNE, jamais un littéral ──
      final String auteur = '${source['auteurRevendique'] ?? ''}'.trim();
      if (auteur.isEmpty) continue;

      try {
        final r = await depotRefs.conserver(
          idPronosticInitial: idPronosticInitial,
          auteur: auteur,
          classement: classement,
          acquisLe: acquis,
          libelleSource: '${source['plateformeAcquisition'] ?? 'API_PMU'}',
          empreinteOrigine: '${source['empreinte'] ?? ''}',
          heureDepart: heureDepartCourante,
          nombrePartants: q.nombrePartants,
        );
        issues.add(r.issue);
        if (r.issue == IssueReferenceExterne.ecrite) ecrites++;
      } catch (e) {
        if (kDebugMode) {
          debugPrint('[RaccordementT10] qualification non conservée : $e');
        }
        // Aucun échec silencieux : l'anomalie est nommée dans le diagnostic.
        issues.add(IssueReferenceExterne.refusee);
      }
    }

    return ResultatQualificationPersistee(
      ecrites: ecrites,
      ecartesNonEcrits: qualification.ecartes.length,
      issues: issues,
      diagnostic: '$ecrites référence(s) qualifiée(s) écrite(s) sur '
          '${qualification.retenus.length} retenue(s) ; '
          '${qualification.ecartes.length} écartée(s) NON persistée(s) comme '
          'exploitable(s).',
    );
  }

  /// Classe un classement CONSERVÉ en `List<int>`, dans l'ordre publié.
  ///
  /// ⚠️ Aucun tri, aucune complétion, aucun rang inventé : l'ordre publié EST
  ///    le classement. Un numéro non strictement positif est écarté, comme
  ///    `qualifierClassementExterne` le fait lui-même.
  static List<int> _classementDepuis(Map<String, Object?> ligne) {
    final Object? brut = ligne['classement'];
    final List<int> out = <int>[];
    if (brut is List) {
      for (final e in brut) {
        final int? n = e is num ? e.toInt() : int.tryParse('$e');
        if (n != null && n > 0) out.add(n);
      }
    } else if (brut is String) {
      for (final p in brut.split(',')) {
        final int? n = int.tryParse(p.trim());
        if (n != null && n > 0) out.add(n);
      }
    }
    return out;
  }

  static DateTime? _dateDepuis(Object? v) {
    if (v is DateTime) return v;
    if (v == null) return null;
    return DateTime.tryParse('$v');
  }

  // ══════════════════════════════════════════════════════════════════════
  //  RACCORDEMENT 4 — VERROU EFFECTIF T−10
  // ══════════════════════════════════════════════════════════════════════

  /// Décide l'état du verrou à [instant], SANS rien écrire.
  ///
  /// Fonction PURE de décision : elle n'écrit pas, elle n'appelle aucun
  /// service. C'est ce qui rend la règle vérifiable indépendamment de la
  /// persistance.
  EtatVerrouT10 etatVerrouA({
    required DateTime? heureDepart,
    required DateTime instant,
  }) {
    if (heureDepart == null) return EtatVerrouT10.indetermine;
    if (heureDepart.year == kAnneeSentinelleDepart) {
      return EtatVerrouT10.indetermine;
    }
    final DateTime cible = heureDepart.subtract(kFenetreVerrouillageT10);
    // ÉGALITÉ ADMISE : `!instant.isBefore(cible)` est vrai à T−10 exactement.
    return instant.isBefore(cible)
        ? EtatVerrouT10.nonVerrouille
        : EtatVerrouT10.verrouille;
  }

  /// Applique le verrou T−10 pour un pronostic identifié par [cleIdentite].
  ///
  /// Comportement, et il est volontairement MINIMALISTE :
  ///
  ///   1. le pronostic T₀ de référence est RELU (`c56_pronostic_initial`) ;
  ///      sans référence, il n'y a rien à verrouiller — et on ne verrouille
  ///      pas un pronostic qui n'existe pas ;
  ///   2. l'état est décidé par [etatVerrouA] à l'instant fourni ;
  ///   3. si verrouillé et qu'aucune ligne n'existe, la ligne `c56_verrou`
  ///      est écrite UNE FOIS. `UNIQUE (id_pronostic_initial)` fait foi :
  ///      une seconde tentative rend `ecrit == false`, jamais un doublon ;
  ///   4. si déjà verrouillée, l'instant d'ORIGINE est relu et CONSERVÉ —
  ///      il n'est jamais réécrit.
  ///
  /// ⚠️ CE QUE CETTE MÉTHODE NE FAIT JAMAIS :
  ///    · elle ne touche AUCUN pari (aucune écriture hors `c56_verrou`) ;
  ///    · elle n'interrompt AUCUNE acquisition PMU ;
  ///    · elle ne supprime AUCUNE donnée postérieure ;
  ///    · elle ne recalcule AUCUN score, aucun poids, aucun seuil ;
  ///    · elle n'empêche pas de parier : le verrou porte sur le PRONOSTIC.
  Future<ResultatVerrouT10> appliquerVerrou({
    required String cleIdentite,
    required DateTime? heureDepart,
    required DateTime instant,
  }) async {
    final EtatVerrouT10 etat =
        etatVerrouA(heureDepart: heureDepart, instant: instant);
    final DateTime? cible =
        heureDepart?.subtract(kFenetreVerrouillageT10);

    if (etat != EtatVerrouT10.verrouille) {
      return ResultatVerrouT10(
        etat: etat,
        cibleT10: cible,
        diagnostic: etat == EtatVerrouT10.indetermine
            ? 'heure de départ INDÉTERMINABLE : aucun verrou n\'est posé sur '
                'une heure inventée.'
            : 'instant « ${instant.toUtc().toIso8601String()} » antérieur à '
                'T−10 « ${cible!.toUtc().toIso8601String()} » : le pronostic '
                'peut encore évoluer.',
      );
    }

    final DepotSqlite? d = depot;
    if (d == null) {
      return ResultatVerrouT10(
        etat: etat,
        cibleT10: cible,
        diagnostic: 'dépôt structuré non ouvert : la DÉCISION est '
            '« verrouillé », mais elle n\'a pas pu être persistée. Rien n\'est '
            'annoncé comme écrit.',
      );
    }

    try {
      // ── 1. Le pronostic de référence existe-t-il ? ────────────────────
      final reference = await _lireReferenceBrute(d, cleIdentite);
      if (reference == null) {
        return ResultatVerrouT10(
          etat: etat,
          cibleT10: cible,
          diagnostic: 'aucune référence T₀ pour « $cleIdentite » : il n\'y a '
              'pas de pronostic à verrouiller. Aucune ligne n\'est créée, '
              'aucune référence n\'est inventée.',
        );
      }

      // ── 2. Ligne existante ? On la relit, on ne la réécrit pas. ──────
      final List<Map<String, Object?>> existant =
          await d.requeteBruteParametree(
        'SELECT instant_verrouillage, cible_t10, etat FROM c56_verrou '
        'WHERE id_pronostic_initial = ?',
        <Object?>[reference],
      );
      if (existant.isNotEmpty) {
        final DateTime? pose =
            _dateDepuis(existant.first['instant_verrouillage']);
        return ResultatVerrouT10(
          etat: etat,
          instantVerrouillage: pose,
          cibleT10: _dateDepuis(existant.first['cible_t10']) ?? cible,
          ecrit: false,
          diagnostic: 'verrou DÉJÀ POSÉ le '
              '« ${pose?.toUtc().toIso8601String() ?? "—"} » : son instant '
              'd\'origine est conservé, jamais réécrit. Les informations PMU '
              'reçues depuis restent conservées et n\'ont pas modifié le '
              'pronostic.',
        );
      }

      // ── 3. Écriture UNIQUE de la ligne de verrou ──────────────────────
      final String id = 'vr_${reference.substring(0, 24)}';
      final String iso = instant.toUtc().toIso8601String();
      await d.executerSqlParametre(
        'INSERT INTO c56_verrou '
        '(id, id_pronostic_initial, cible_t10, instant_verrouillage, '
        ' etat, cree_le) VALUES (?, ?, ?, ?, ?, ?)',
        <Object?>[
          id,
          reference,
          cible!.toUtc().toIso8601String(),
          iso,
          'verrouille',
          DateTime.now().toUtc().toIso8601String(),
        ],
      );

      SourceProjections.instance.invalider(cleIdentite);
      return ResultatVerrouT10(
        etat: EtatVerrouT10.verrouille,
        instantVerrouillage: instant.toUtc(),
        cibleT10: cible,
        ecrit: true,
        diagnostic: 'verrou T−10 POSÉ à « $iso » (cible '
            '« ${cible.toUtc().toIso8601String()} ») : le pronostic est figé. '
            'L\'acquisition PMU et la possibilité de parier sont INCHANGÉES.',
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[RaccordementT10] verrou impossible pour $cleIdentite : $e');
      }
      return ResultatVerrouT10(
        etat: etat,
        cibleT10: cible,
        diagnostic: 'écriture du verrou impossible : $e. Aucun verrou n\'est '
            'annoncé comme posé.',
      );
    }
  }

  /// Relit l'état du verrou d'une course — c'est ce qui PROUVE la
  /// conservation après redémarrage.
  ///
  /// Rend `null` si aucun verrou n'existe (ou dépôt indisponible). Une ligne
  /// présente est rendue telle que stockée : aucun recalcul d'instant.
  Future<ResultatVerrouT10?> relireVerrou({
    required String cleIdentite,
    required DateTime? heureDepart,
  }) async {
    final DepotSqlite? d = depot;
    if (d == null) return null;
    try {
      final String? reference = await _lireReferenceBrute(d, cleIdentite);
      if (reference == null) return null;
      final List<Map<String, Object?>> lignes = await d.requeteBruteParametree(
        'SELECT instant_verrouillage, cible_t10, etat FROM c56_verrou '
        'WHERE id_pronostic_initial = ?',
        <Object?>[reference],
      );
      if (lignes.isEmpty) return null;
      final Map<String, Object?> l = lignes.first;
      return ResultatVerrouT10(
        etat: '${l['etat'] ?? ''}' == 'verrouille'
            ? EtatVerrouT10.verrouille
            : EtatVerrouT10.nonVerrouille,
        instantVerrouillage: _dateDepuis(l['instant_verrouillage']),
        cibleT10: _dateDepuis(l['cible_t10']) ??
            heureDepart?.subtract(kFenetreVerrouillageT10),
        ecrit: false,
        diagnostic: 'verrou relu depuis la base après redémarrage.',
      );
    } catch (e) {
      // Une référence stockée mais illisible n'est pas une absence.
      throw StateError(
          'verrou illisible pour « $cleIdentite » : $e. '
          'Ce n\'est PAS une absence de verrou.');
    }
  }

  /// Rend l'`id` de la ligne `c56_pronostic_initial` correspondant à la clé
  /// d'identité, ou `null` si elle n'existe pas.
  static Future<String?> _lireReferenceBrute(
      DepotSqlite d, String cleIdentite) async {
    final List<Map<String, Object?>> lignes = await d.requeteBruteParametree(
      'SELECT id FROM c56_pronostic_initial WHERE cle_identite = ?',
      <Object?>[cleIdentite],
    );
    if (lignes.isEmpty) return null;
    final Object? id = lignes.first['id'];
    return id is String && id.isNotEmpty ? id : null;
  }
}

/// Année sentinelle de `ZtCourse.heureDateTime` : `DateTime(2000,1,1,h,m)` est
/// produite quand `dateStr` n'est pas exploitable. Ce n'est PAS une heure.
///
/// ★ La valeur est celle du contrat déjà en vigueur
///   (`admissibilite_temporelle_r.dart`, `kAnneeSentinelleHeureDepart`). Elle
///   est REDÉCLARÉE ici pour que ce fichier n'importe pas le moteur de
///   contrôle : un raccordement ne doit pas dépendre de l'objet qu'il
///   raccorde. L'identité des deux valeurs est vérifiée par le test du
///   raccordement.
const int kAnneeSentinelleDepart = 2000;

/// Réexport utilitaire : l'instantané T₀ d'une course, quand il existe.
typedef ReferenceT0 = InstantaneT0;
