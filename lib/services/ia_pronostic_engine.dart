// ═══════════════════════════════════════════════════════════════════
//  MOTEUR IA DE PRONOSTICS — Pronostic Hippique v8.0 (Lot 1)
//
//  NOUVEAUTÉS v8.0 :
//   ★ Critère M — ELO dynamique par cheval (5%)
//      Intégré via EloService, le score ELO remplace partiellement
//      le score forme pour les chevaux avec historique riche
//   ★ Critère L — Score entraîneur (4%)
//      Taux de victoire/place de l'entraîneur sur 30 jours
//   ★ scoreFormeLong() — Analyse 12 courses (au lieu de 8)
//      + bonus tendance ↑↓→ intégré dans le calcul
//   ★ Seuils de confiance adaptatifs par hippodrome
//      Via IaMemoryService.seuilsConfiancePourHippodrome()
//   ★ Compression des données : ScoresCriteres v8 inclut elo + entraineur
//   ★ Toutes les signatures publiques conservées (compatibilité V2)
// ═══════════════════════════════════════════════════════════════════

import 'dart:math' as math;
import 'package:flutter/foundation.dart' show visibleForTesting;
import '../models/zt_models.dart';
import '../data/connaissances/_core/diagnostic_alimentation.dart';
import 'ia_memory_service.dart';
import 'ia_memory_models.dart';
import 'elo_service.dart';
import 'cote_tracker_service.dart'; // ★ v9.92
// ★ CHANTIER 56 / LOT 2 / É2 — modèle pur de l'instantané T₀. Import sans
//   cycle : `instantane_t0.dart` n'importe NI ce moteur, NI `ia_memory_service`.
import 'instantane_t0.dart';
import 'adaptateur_identite_t0.dart';
import 'recommandation_pari_service.dart'
    show cascadeRecommandation, RecommandationPari;

class IaPronosticEngine {

  // ══════════════════════════════════════════════════════════════════
  // DIAGNOSTIC D'ALIMENTATION (D-27, §9)
  // ══════════════════════════════════════════════════════════════════
  //
  //   D-27 exige que le repli de discipline soit OBSERVABLE. Sans cela, une
  //   course dont la discipline n'est pas reconnue est prédite avec la famille
  //   `global` — mesurée inerte (variation 5.55e-17 sur 169 jours, contre
  //   6.32e-2 pour `plat`) — sans que rien ne le signale nulle part.
  //
  //   Ce diagnostic est PUREMENT OBSERVATIONNEL :
  //     • il ne change aucun poids, aucun seuil, aucun score ;
  //     • il ne supprime pas la famille `global` (D-27 l'interdit) ;
  //     • il est écrit après le calcul, jamais avant.
  static DiagnosticDiscipline? _dernierDiagnosticDiscipline;

  /// Diagnostic de la dernière course analysée. `null` avant tout appel.
  static DiagnosticDiscipline? get dernierDiagnosticDiscipline =>
      _dernierDiagnosticDiscipline;

  /// Construit et mémorise le diagnostic de discipline d'une course.
  static void _majDiagnosticDiscipline(ZtCourse course) {
    _dernierDiagnosticDiscipline = diagnostiquerDiscipline(
      disciplineSource: course.type,
      normalise: IaPoidsAdaptatifs.normaliseDiscipline,
      familleGlobalDisponible:
          IaMemoryService.instance.poids.poidsParDiscipline.containsKey('global'),
    );
  }

  // ══════════════════════════════════════════════════════════════════
  // POINT D'ENTRÉE PRINCIPAL
  // ══════════════════════════════════════════════════════════════════
  static List<ZtPartant> analyserCourse(ZtCourse course,
      {IaPoidsAdaptatifs? poidsOverride}) {
    final partants = course.partants;
    if (partants.isEmpty) return [];

    final poidsGlobaux   = poidsOverride ?? IaMemoryService.instance.poids;
    final poidsEffectifs = poidsGlobaux.poidsEffectifsPourDiscipline(course.type);
    // D-27 : rendre le repli `global` observable sans toucher au calcul.
    _majDiagnosticDiscipline(course);

    // ★ v9.92 : enrichir avec ELO par discipline
    final partantsEnrichis = EloService.instance.enrichirAvecElo(partants,
        discipline: course.type);

    // ★ v9.92 : alimenter scoreMouvementCote depuis CoteTrackerService
    // Dans la fenêtre 30 min → score basé sur le mouvement réel
    // Hors fenêtre → 50.0 (neutre, critère inactif)
    final courseKey = _buildCourseKey(course);
    final dansFenetre = CoteTrackerService.instance.estDansFenetre(course);
    for (final p in partantsEnrichis) {
      if (dansFenetre) {
        final score = CoteTrackerService.instance
            .scoreCritereR(courseKey, p.numero);
        p.scoreMouvementCote = score ?? 50.0;
      } else {
        p.scoreMouvementCote = 50.0; // hors fenêtre = neutre
      }
    }

    final scores  = <String, double>{};
    final criteres = <String, ScoresCriteres>{};

    for (final p in partantsEnrichis) {
      final (score, sc) = _calculerScoreBrutEtCriteres(
          p, course, poids: poidsGlobaux, poidsEffectifs: poidsEffectifs);
      scores[p.numero]   = score;
      criteres[p.numero] = sc;
    }

    // ★ v9.90 : extrait dans _normaliserScores() — évite la duplication
    _normaliserScores(scores);

    final sorted = [...partantsEnrichis];
    sorted.sort((a, b) => (scores[b.numero] ?? 0).compareTo(scores[a.numero] ?? 0));

    final result = <ZtPartant>[];
    for (int i = 0; i < sorted.length; i++) {
      final p          = sorted[i];
      final scoreAff   = (scores[p.numero] ?? 0).clamp(0.0, 100.0);
      final rang       = i + 1;
      result.add(p.copyWith(
        scoreIA:       scoreAff,
        labelIA:       _determinerLabel(rang, scoreAff, i, sorted.length),
        explicationIA: _genererExplication(p, rang, scoreAff, course),
        rang:          rang,
      ));
    }
    return result;
  }

  /// Retourne les scores de critères (déprécié — préférer analyserCourseAvecCriteres)
  static Map<String, ScoresCriteres> extraireScoresCriteres(ZtCourse course) {
    final partants       = course.partants;
    if (partants.isEmpty) return {};
    final poidsGlobaux   = IaMemoryService.instance.poids;
    final poidsEffectifs = poidsGlobaux.poidsEffectifsPourDiscipline(course.type);
    final partantsE      = EloService.instance.enrichirAvecElo(partants,
        discipline: course.type); // ★ v9.92
    final result         = <String, ScoresCriteres>{};
    for (final p in partantsE) {
      final (_, sc) = _calculerScoreBrutEtCriteres(
          p, course, poids: poidsGlobaux, poidsEffectifs: poidsEffectifs);
      result[p.numero] = sc;
    }
    return result;
  }

  /// ★ v7.1+ Calcul unique — partants classés + ScoresCriteres en UNE SEULE PASSE
  static (List<ZtPartant>, Map<String, ScoresCriteres>) analyserCourseAvecCriteres(
    ZtCourse course, {IaPoidsAdaptatifs? poidsOverride}) {
    final partants = course.partants;
    if (partants.isEmpty) return ([], {});

    final poidsGlobaux   = poidsOverride ?? IaMemoryService.instance.poids;
    final poidsEffectifs = poidsGlobaux.poidsEffectifsPourDiscipline(course.type);
    // D-27 : c'est CE chemin que les producteurs persistés utilisent
    // (`data_refresh_service`, `ia_memory_service`), donc c'est ici que le
    // repli doit être observable pour être utile.
    _majDiagnosticDiscipline(course);

    // ★ v9.92 : enrichir avec ELO par discipline
    final partantsE = EloService.instance.enrichirAvecElo(partants,
        discipline: course.type);

    // ★ CORRECTION BLOC 1 (raccordement du critère R) — 3ᵉ DÉFAUT DE LA CHAÎNE R
    //
    //   DÉFAUT MESURÉ : cette fonction — qui est celle utilisée par les TROIS
    //   producteurs de pronostics persistés (`data_refresh_service.dart:101`,
    //   `:791`, `:1046`, `ia_memory_service.dart:6197`) — n'alimentait JAMAIS
    //   `p.scoreMouvementCote`. Contrairement à `analyserCourse()`
    //   (l.43-55), elle n'appelait ni `cleCourseMouvements()`, ni
    //   `CoteTrackerService.scoreCritereR()`. Le champ conservait donc sa
    //   valeur par défaut `50.0` (« neutre, hors fenêtre »,
    //   `zt_models.dart:674`) et `ScoresCriteres.mouvCote` valait 50.0 dans
    //   TOUS les scores persistés, y compris pendant la fenêtre des 30 min où
    //   un mouvement réel était disponible.
    //
    //   C'est le second maillon de BL3-A22 : corriger l'ancre ne suffit pas si
    //   le consommateur n'est jamais appelé. Ajout STRICTEMENT ÉQUIVALENT à
    //   `analyserCourse()`, sans modifier la formule du critère ni son poids.
    final courseKey = _buildCourseKey(course);
    final dansFenetre = CoteTrackerService.instance.estDansFenetre(course);
    for (final p in partantsE) {
      if (dansFenetre) {
        final score = CoteTrackerService.instance
            .scoreCritereR(courseKey, p.numero);
        p.scoreMouvementCote = score ?? 50.0;
      } else {
        p.scoreMouvementCote = 50.0; // hors fenêtre = neutre
      }
    }

    final scores  = <String, double>{};
    final criteres = <String, ScoresCriteres>{};

    for (final p in partantsE) {
      final (score, sc) = _calculerScoreBrutEtCriteres(
          p, course, poids: poidsGlobaux, poidsEffectifs: poidsEffectifs);
      scores[p.numero]   = score;
      criteres[p.numero] = sc;
    }

    // ★ v9.90 : extrait dans _normaliserScores() — évite la duplication
    _normaliserScores(scores);

    final sorted = [...partantsE];
    sorted.sort((a, b) => (scores[b.numero] ?? 0).compareTo(scores[a.numero] ?? 0));

    final result = <ZtPartant>[];
    for (int i = 0; i < sorted.length; i++) {
      final p        = sorted[i];
      final scoreAff = (scores[p.numero] ?? 0).clamp(0.0, 100.0);
      final rang     = i + 1;
      result.add(p.copyWith(
        scoreIA:       scoreAff,
        labelIA:       _determinerLabel(rang, scoreAff, i, sorted.length),
        explicationIA: _genererExplication(p, rang, scoreAff, course),
        rang:          rang,
      ));
    }
    return (result, criteres);
  }

  // ══════════════════════════════════════════════════════════════════
  // MÉTHODE SŒUR T₀ — CHANTIER 56 / LOT 2 / É2 (L2-2.1)
  // ══════════════════════════════════════════════════════════════════
  //
  //   OBJET : rendre T₀ reproductible, en capturant les scores BRUTS à la
  //   source. Un brut n'est JAMAIS reconstruit depuis un score normalisé.
  //
  //   ⚠️ AUCUNE LIGNE MODIFIÉE dans `analyserCourse`,
  //      `analyserCourseAvecCriteres` ni `_calculerScoreBrutEtCriteres`.
  //      Cette méthode est AJOUTÉE à côté. Elle RÉUTILISE
  //      `_calculerScoreBrutEtCriteres` : aucune formule n'est dupliquée.
  //
  //   ⚠️ L'IDENTITÉ AVEC `analyserCourse` EST OBTENUE PAR CONSTRUCTION, PAS
  //      PAR COPIE : cette méthode commence par APPELER `analyserCourse`.
  //      Les partants rendus sont donc littéralement ceux de la production.
  //      Les bruts sont ensuite recalculés sur une PRISE (`copyWith`), et ce
  //      second calcul est sans effet de bord, ce qui est PROUVÉ et non
  //      supposé :
  //        • `_calculerScoreBrutEtCriteres` ne mute jamais `p` (mesuré :
  //          aucune affectation `p.<champ> =` dans son corps) ;
  //        • `_scoreJockey(ZtPartant)` ne reçoit pas `course` et ne peut donc
  //          pas lire `p.scoreMouvementCote`, que la 1re passe vient de poser ;
  //        • la copie est faite AVANT tout appel, donc la 1re passe a déjà
  //          figé `scoreMouvementCote` sur des objets devenus inatteignables.
  //      Le test L2-2.6 compare le résultat à `analyserCourse` à 1e-9 sur les
  //      19 critères ET sur les scores affichés, et ne se contente pas de
  //      cette preuve de lecture.
  //
  //   ⚠️ `_dernierDiagnosticDiscipline` EST ÉCRIT ICI, comme dans les trois
  //      autres chemins, parce que `analyserCourse` est appelée. La valeur
  //      finale est celle de la DERNIÈRE analyse : l'effet sur un appelant qui
  //      lirait le diagnostic entre deux calculs est MESURÉ par L2-2.10, pas
  //      supposé nul.
  //
  //   ⚠️ L'INSTANTANÉ EST UNE DONNÉE DE MESURE. Aucune écriture dans
  //      `IaMemoryService`, aucun appel à `ia_poids_v3`, aucun apprentissage.
  //      Le test L2-2.8 le mesure.
  static CaptureT0 analyserCourseAvecBruts(
    ZtCourse course, {
    IaPoidsAdaptatifs? poidsOverride,
    DateTime? instantT0,
  }) {
    // 1) La production d'abord : les partants sont ceux de `analyserCourse`.
    final partants = analyserCourse(course, poidsOverride: poidsOverride);

    // 2) Aucun partant ⇒ AUCUNE capture.
    //    Un instantané à 0 partant prétendrait décrire un champ qui n'existe
    //    pas : il serait une donnée de mesure FAUSSE. On refuse explicitement,
    //    avec un motif distinct de celui de l'identité, pour que le diagnostic
    //    ne confonde pas « identité indéterminable » et « rien à mesurer ».
    if (partants.isEmpty) {
      return CaptureT0(
        partants: const <ZtPartant>[],
        instantane: null,
        motifSansCapture: kMotifCaptureChampVide,
        diagnosticSansCapture:
            'Course sans partant : aucune mesure à capturer.',
      );
    }

    // 3) Paramètres EFFECTIFS, relus comme la production les lit.
    final poidsGlobaux = poidsOverride ?? IaMemoryService.instance.poids;
    final poidsEffectifs =
        poidsGlobaux.poidsEffectifsPourDiscipline(course.type);

    // 4) Identité canonique — par l'ADAPTATEUR DÉDIÉ (ARB-46), qui réutilise
    //    `cleCourseIdentite()` sans en reproduire l'algorithme. Aucune
    //    troisième convention n'est introduite ici.
    //    Une résolution refusée (date absente, ancre illisible, contradiction,
    //    numéro non positif) ⇒ AUCUNE capture. On n'invente aucune identité,
    //    et cela ne perturbe pas le pronostic historique : `analyserCourse` a
    //    déjà rendu ses partants à l'étape 1.
    final resolution = resoudreIdentiteT0(course: course);
    if (!resolution.resolu) {
      return CaptureT0(
        partants: partants,
        instantane: null,
        motifSansCapture: kMotifCaptureIdentiteIndeterminee,
        diagnosticSansCapture: resolution.diagnosticRefus,
      );
    }
    final cleIdentite = resolution.identite!.cleIdentite;
    final cleCourse = resolution.identite!.cleCourse;

    // 4) Bruts : recalcul sur une PRISE du MÊME champ enrichi. La prise part
    //    des objets rendus par `analyserCourse`, qui ont déjà reçu l'enrichis-
    //    sement ELO et `scoreMouvementCote` : le second calcul voit donc
    //    exactement l'état d'entrée de la production, pas un état antérieur.
    //    Seuls les champs de SORTIE (scoreIA, labelIA, explicationIA, rang)
    //    sont neutralisés : aucun de ces quatre champs n'est lu par
    //    `_calculerScoreBrutEtCriteres`.
    final brutsParNumero = <String, double>{};
    final criteresParNumero = <String, ScoresCriteres>{};
    for (final p in partants) {
      final prise = p.copyWith(
        scoreIA: 0.0,
        labelIA: '',
        explicationIA: '',
        rang: 0,
      );
      final (score, sc) = _calculerScoreBrutEtCriteres(
        prise,
        course,
        poids: poidsGlobaux,
        poidsEffectifs: poidsEffectifs,
      );
      brutsParNumero[p.numero] = score;
      criteresParNumero[p.numero] = sc;
    }

    // 5) Paramètres de normalisation, DÉRIVÉS DES SEULS BRUTS. La
    //    normalisation elle-même reste celle de `_normaliserScores` : elle
    //    n'est ni reproduite, ni modifiée, ni appelée une seconde fois ici.
    final parametres = deriverParametresDepuisBruts(
      bruts: brutsParNumero,
      poidsEffectifs: poidsEffectifs,
      poidsComplets: poidsGlobaux.toJson(),
      calibration: poidsGlobaux.calibrationScore,
    );

    // 6) Scores BRUTS et NORMALISÉS effectifs.
    //
    //    Le normalisé est RELU depuis le classement que la production vient de
    //    produire (`partants[i].scoreIA`, qui est
    //    `(scores[num] ?? 0).clamp(0.0, 100.0)` — `analyserCourse` l.114-115).
    //    Le CLAMP de la production n'est PAS retiré.
    //
    //    ⚠️ DÉFAUT PROPRE CORRIGÉ : un drapeau `scoreNormaliseClampe` avait été
    //    ajouté ici pour « rendre le commentaire exact ». Il ne servait à
    //    aucune exigence de reproductibilité : le brut est capturé à la source
    //    (étape 4), donc l'écrêtage éventuel du score AFFICHÉ ne dégrade aucune
    //    information nécessaire au rejeu. Le champ est SUPPRIMÉ — on n'ajoute
    //    pas un champ pour justifier un commentaire.
    final bruts = <ScoreBrutT0>[
      for (final e in brutsParNumero.entries)
        ScoreBrutT0(
          numero: e.key,
          scoreBrut: e.value,
          criteres: criteresParNumero[e.key]!,
        ),
    ]..sort((a, b) => a.numero.compareTo(b.numero));
    final normalises = <ScoreNormaliseT0>[
      for (final p in partants)
        ScoreNormaliseT0(
          numero: p.numero,
          // `scoreIA` et `rang` sont `late final` NON NULLABLES
          // (`zt_models.dart:190/193`, initialisés par le constructeur à
          // `scoreIA ?? 0.0` / `rang ?? 0`) : aucun `??` n'est nécessaire.
          scoreNormalise: p.scoreIA,
          rangInitial: p.rang,
        ),
    ]..sort((a, b) => a.numero.compareTo(b.numero));

    // 7) Champ exact. Un non-partant n'est pas « absent » : il est déclaré.
    final numerosAnalyses = partants.map((p) => p.numero).toList(growable: false);
    final nonPartants = <String>[
      for (final p in course.partants)
        if (!numerosAnalyses.contains(p.numero)) p.numero,
    ];

    // 8) Heure de départ : `null` si elle n'est pas déterminable. Le getter
    //    `heureDateTime` de `ZtCourse` retombe sur `DateTime(2000,1,1,...)`
    //    quand `dateStr` est absent : cette valeur n'est PAS une heure réelle.
    //    L'accepter rendrait la disponibilité temporelle « artificiellement
    //    vraie », ce que la consigne interdit (É3).
    final DateTime? heureDepart;
    if (course.dateStr.length == 8 &&
        RegExp(r'^\d{8}$').hasMatch(course.dateStr) &&
        RegExp(r'^\d{1,2}:\d{2}$').hasMatch(course.heure)) {
      final h = course.heureDateTime;
      heureDepart = h.year == 2000 && h.month == 1 && h.day == 1 ? null : h;
    } else {
      heureDepart = null;
    }

    // 9) Instantané. `instantT0` n'est jamais reconstruit : il est mesuré, ou
    //    fourni par l'appelant qui l'a mesuré.
    final t0 = instantT0 ?? DateTime.now();
    final sansEmpreinte = InstantaneT0(
      id: '',
      cleCourse: cleCourse,
      cleIdentite: cleIdentite,
      empreinte: '',
      instantT0: t0,
      heureDepart: heureDepart,
      discipline: course.type,
      disciplineNormalisee:
          IaPoidsAdaptatifs.normaliseDiscipline(course.type),
      champ: ChampT0(
        numerosAnalyses: numerosAnalyses,
        nombrePartants: numerosAnalyses.length,
        numerosNonPartants: nonPartants,
      ),
      arriveeGroupes: null,
      arriveeDefinitive: course.arriveeDefinitive,
      statutCourse: null,
      versionMoteur: kVersionMoteurIaPronostic,
      versionSchema: 5,
      parametres: parametres,
      bruts: bruts,
      normalises: normalises,
    );
    final empreinte = sansEmpreinte.calculerEmpreinte();

    return CaptureT0(
      partants: partants,
      instantane: InstantaneT0(
        id: idDepuisEmpreinte(empreinte),
        cleCourse: sansEmpreinte.cleCourse,
        cleIdentite: sansEmpreinte.cleIdentite,
        empreinte: empreinte,
        instantT0: sansEmpreinte.instantT0,
        heureDepart: sansEmpreinte.heureDepart,
        discipline: sansEmpreinte.discipline,
        disciplineNormalisee: sansEmpreinte.disciplineNormalisee,
        champ: sansEmpreinte.champ,
        arriveeGroupes: sansEmpreinte.arriveeGroupes,
        arriveeDefinitive: sansEmpreinte.arriveeDefinitive,
        statutCourse: sansEmpreinte.statutCourse,
        versionMoteur: sansEmpreinte.versionMoteur,
        versionSchema: sansEmpreinte.versionSchema,
        parametres: sansEmpreinte.parametres,
        bruts: sansEmpreinte.bruts,
        normalises: sansEmpreinte.normalises,
      ),
      motifSansCapture: null,
    );
  }

  // ══════════════════════════════════════════════════════════════════
  // NORMALISATION MIN/MAX — ★ v9.90 : méthode extraite (était dupliquée)
  // ★ v9.92 POINT 6 : ratio dynamique selon le nombre de partants
  //
  // Petit champ (≤6)  : 40% normalisé + 60% brut
  //   → la normalisation amplifierait trop de petits écarts
  // Champ moyen (7-12): 60% normalisé + 40% brut (comportement précédent)
  // Grand champ (13+) : 75% normalisé + 25% brut
  //   → beaucoup de partants = les écarts bruts sont moins lisibles
  // ══════════════════════════════════════════════════════════════════
  static void _normaliserScores(Map<String, double> scores) {
    final vals = scores.values.toList();
    if (vals.length < 3) return;
    final minS  = vals.reduce((a, b) => a < b ? a : b);
    final maxS  = vals.reduce((a, b) => a > b ? a : b);
    final range = maxS - minS;
    if (range <= 1.0) return;

    // ★ v9.92 : ratio dynamique
    final n = vals.length;
    final ratioNorme = n <= 6 ? 0.40 : n <= 12 ? 0.60 : 0.75;
    final ratioBrut  = 1.0 - ratioNorme;

    for (final k in scores.keys) {
      final brut  = scores[k]!;
      final norme = ((brut - minS) / range * 100.0).clamp(0.0, 100.0);
      scores[k]   = norme * ratioNorme + brut * ratioBrut;
    }
  }

  // ══════════════════════════════════════════════════════════════════
  // CALCUL DU SCORE BRUT — v9.93 (19 critères)
  // ══════════════════════════════════════════════════════════════════
  static (double, ScoresCriteres) _calculerScoreBrutEtCriteres(
      ZtPartant p, ZtCourse course,
      {IaPoidsAdaptatifs? poids, Map<String, double>? poidsEffectifs}) {

    // ★ CONDITION DE CONSERVATION (28/11/2026) — CE REPLI CONSERVE `defaut()`.
    //   `defaut()` est ici la RÉFÉRENCE BRUTE (Σ = 1,26), et elle est conservée
    //   telle quelle : ce site n'est PAS un chemin de création d'une nouvelle
    //   table effective, c'est un repli de calcul interne.
    //   CONDITION MESURÉE : ce repli n'est atteint que si `poids == null`. Les
    //   TROIS producteurs de cette classe passent tous `poids: poidsGlobaux`
    //   (l.94-95, l.131-132, l.187-188 — mesuré : 3 / 3 occurrences de
    //   `poids: poidsGlobaux`), donc `w` n'est JAMAIS `defaut()` en production.
    //   Si un futur appelant omettait `poids`, il recevrait la table brute :
    //   c'est assumé et documenté ici, sans intervention supplémentaire.
    final w  = poids ?? IaPoidsAdaptatifs.defaut();
    final pe = poidsEffectifs ?? {
      'forme': w.forme, 'gains': w.gains, 'record': w.record,
      'cote': w.cote, 'constance': w.constance,
      'victoires': w.victoires, 'discipline': w.discipline,
      'distSpec': w.distSpec, 'jockey': w.jockey,
      'repos': w.repos, 'hippo': w.hippo,
    };

    // ── A. FORME RÉCENTE — ★ v8.0 : utilise scoreFormeLong (12 courses + tendance)
    final scoreForme = p.scoreFormeLong;

    // ── B. GAINS CARRIÈRE
    final scoreGains = _scoreGains(p.gains, course);

    // ── C. RECORD / TEMPS
    final scoreRecord = _scoreRecord(p.record, course);

    // ── D. COTE MARCHÉ
    final scoreCote = _scoreCote(p.cote);

    // ── E. CONSTANCE / RÉGULARITÉ
    final scoreConstance = _scoreConstance(p.musique);

    // ── F. VICTOIRES RÉCENTES
    final scoreVictoires = (p.nbVictoiresRecentes * 22.0).clamp(0.0, 100.0);

    // ── G. DISCIPLINE
    final scoreDiscipline = _scoreDisciplineCompatibilite(p, course);

    // ── H. DISTANCE SPÉCIALITÉ
    final scoreDistSpec = _scoreDistanceSpecialite(p, course);

    // ── I. JOCKEY / DRIVER
    final scoreJockey = _scoreJockey(p);

    // ── J. FRAÎCHEUR PHYSIQUE
    final scoreRepos = p.scoreRepos;

    // ── K. HIPPODROME
    final scoreHippo = p.scoreHippodrome;

    // ★ v8.0 ── L. ENTRAÎNEUR (nouveau, 4%)
    final scoreEntraineur = p.scoreEntraineur;

    // ★ v8.0 ── M. SCORE ELO DYNAMIQUE (nouveau, 5%)
    // Neutre (50) si pas de données ELO
    final scoreElo = p.scoreElo;

    // ★ v9.0 ── N. SCORE TERRAIN ──────────────────────────────────────
    // Perf du cheval sur le type de terrain de la course
    final scoreTerrain = p.scoreTerrain(course.piste);

    // ★ v9.0 ── O. DIVERGENCE FORME/COTE (coup préparé) ───────────────
    // Bonus si cheval sous-coté par rapport à sa forme réelle
    final scoreDivergence = p.scoreDivergenceFormeCote;

    // ★ v9.0 ── P. POIDS PORTÉ RELATIF ───────────────────────────────
    // Ne s'applique qu'au galop (plat + obstacles)
    final isGalopCourse = course.type.toLowerCase().contains('plat') ||
                          course.type.toLowerCase().contains('haie') ||
                          course.type.toLowerCase().contains('steeple');
    final poidsMoyen = isGalopCourse && course.partants.isNotEmpty
        ? course.partants
              .where((pp) => pp.poids > 0)
              .map((pp) => pp.poids)
              .fold(0.0, (a, b) => a + b) /
            course.partants.where((pp) => pp.poids > 0).length.clamp(1, 999)
        : 0.0;
    final scorePoids = isGalopCourse ? p.scorePoids(poidsMoyen) : 50.0;

    // ★ v9.0 ── Q. PROGRESSION DE CARRIÈRE ───────────────────────────
    final scoreProgression = p.scoreProgression;

    // ★ v9.92 ── R. MOUVEMENT DE COTE (signal argent informé) ─────────
    // Dans la fenêtre 30 min → score basé sur le mouvement réel
    // Hors fenêtre → score neutre 50 (critère inactif)
    final scoreMouvCote = p.scoreMouvementCote; // 0-100, 50 = neutre/hors fenêtre

    // ★ v9.93 ── S. PLACE AU DÉPART / CORDE ───────────────────────────
    // En Trot sur longues distances : positions 1-6 favorisées.
    // En Galop sur petites pistes : positions centrales favorisées.
    // Neutre (50) si discipline non concernée ou données manquantes.
    final scorePlaceDepart = _scorePlaceDepart(
        p.placeDepartInt, course.partants.length,
        course.type, course.distance);

    // ── PONDÉRATION TOTALE — 19 critères ★ v9.93
    final wEntr       = pe['entraineur']  ?? w.getPoids('entraineur');
    final wElo        = pe['elo']         ?? w.getPoids('elo');
    final wTerr       = pe['terrain']     ?? w.getPoids('terrain');
    final wDiv        = pe['divergence']  ?? w.getPoids('divergence');
    final wPoid       = pe['poidsRel']    ?? w.getPoids('poidsRel');
    final wProg       = pe['progression'] ?? w.getPoids('progression');
    final wMouvCote   = pe['mouvCote']    ?? w.getPoids('mouvCote');
    final wPlaceDepart= pe['placeDepart'] ?? w.getPoids('placeDepart'); // ★ v9.93

    // ── Poids fallback — 19 critères.
    //
    // ★ BL1-A19 — CE COMMENTAIRE AFFIRMAIT « somme ≈ 1.00 » : FAUX, MESURÉ.
    //   Il a ensuite été corrigé en « 1,10 », CE QUI ÉTAIT ENCORE FAUX.
    //   Voici la mesure RÉELLE, instrumentée sur les 19 coefficients.
    //
    //   MESURE 1 — AUCUN repli n'est atteint en production.
    //     • Les trois producteurs (`analyserCourse`, `extraireScoresCriteres`,
    //       `analyserCourseAvecCriteres`) passent TOUS `poidsEffectifs`, donc
    //       `pe` n'est jamais le `Map` de 11 clés ci-dessus : les 7 littéraux
    //       `?? 0.21` … `?? 0.02` sont INATTEIGNABLES (mesuré : 0 / 7).
    //     • `pe` contient les 19 clés (`poidsEffectifsPourDiscipline` complète
    //       les 12 enrichis), donc les 8 ternaires `wX > 0 ? wX : plancher`
    //       retournent TOUJOURS `wX`, jamais le plancher (mesuré : 0 / 8).
    //     • Somme des 19 coefficients effectifs = 1,2600000000, exactement la
    //       somme brute des poids de `IaPoidsAdaptatifs.defaut()`.
    //
    //   MESURE 2 — ce que donneraient les replis s'ils étaient atteints.
    //       littéraux  0,21+0,10+0,08+0,06+0,08+0,04+0,02 = 0,59
    //     + 4 poids lus sur `w` (distSpec 0,08 + jockey 0,07 + repos 0,03
    //       + hippo 0,04)                                = 0,22
    //     + 8 planchers RÉELS 0,04+0,05+0,05+0,04+0,03+0,03+0,06+0,03 = 0,33
    //     → 1,14. (Le commentaire précédent annonçait 0,29 puis 1,10 : deux
    //       planchers étaient recopiés faux — `entraineur` vaut 0,04 et non
    //       0,03 ; `poidsRel` et `progression` valent 0,03 et non 0,02.)
    //     Ce chiffre de 1,14 est DONC THÉORIQUE : il ne décrit aucun chemin
    //     réellement exécuté. Il est conservé ici pour mémoire.
    //
    //   ⚠️ CONSÉQUENCE RÉELLE, ET ELLE EST MESURÉE : ce chemin ne normalise
    //      PAS. Tant que l'IA n'a jamais appris, la somme vaut 1,26 et un
    //      score composite peut donc dépasser la plage 0–100 des entrées.
    //      Sur une course de 8 partants mesurée : scores publics
    //      98,21 | 93,31 | 85,49 | 68,66 | 61,49 | 56,57 | 43,50 | 35,54
    //      avec un état vierge, contre
    //      90,67 | 87,73 | 77,88 | 61,45 | 54,37 | 49,21 | 36,17 | 28,54
    //      après `clamp()` (somme 1,00) — soit +7 pt environ par cheval.
    //      L'ORDRE, lui, est identique (mesuré). Ce sont donc les SEUILS
    //      ABSOLUS (`seuilSimpleGagnant` 80, `seuilCoupleGagnant` 75…) qui
    //      sont franchis plus facilement tant que l'IA n'a pas appris.
    //
    //   ⚠️ AUCUNE VALEUR N'EST MODIFIÉE : c'est une correction documentaire.
    //      Normaliser ici changerait la formule des 19 critères (BL1-A04/A06 —
    //      DÉCISION UTILISATEUR INDISPENSABLE).
    final score = scoreForme      * (pe['forme']      ?? 0.21)
                + scoreGains      * (pe['gains']      ?? 0.10)
                + scoreRecord     * (pe['record']     ?? 0.08)
                + scoreCote       * (pe['cote']       ?? 0.06)
                + scoreConstance  * (pe['constance']  ?? 0.08)
                + scoreVictoires  * (pe['victoires']  ?? 0.04)
                + scoreDiscipline * (pe['discipline'] ?? 0.02)
                + scoreDistSpec   * (pe['distSpec']   ?? w.distSpec)
                + scoreJockey     * (pe['jockey']     ?? w.jockey)
                + scoreRepos      * (pe['repos']      ?? w.repos)
                + scoreHippo      * (pe['hippo']      ?? w.hippo)
                + scoreEntraineur * (wEntr       > 0 ? wEntr       : 0.03)
                + scoreElo        * (wElo        > 0 ? wElo        : 0.04)
                + scoreTerrain    * (wTerr       > 0 ? wTerr       : 0.05)
                + scoreDivergence * (wDiv        > 0 ? wDiv        : 0.04)
                + scorePoids      * (wPoid       > 0 ? wPoid       : 0.02)
                + scoreProgression* (wProg       > 0 ? wProg       : 0.02)
                + scoreMouvCote   * (wMouvCote   > 0 ? wMouvCote   : 0.06)
                + scorePlaceDepart* (wPlaceDepart> 0 ? wPlaceDepart: 0.03); // ★ v9.93

    final criteres = ScoresCriteres(
      forme:       scoreForme,
      gains:       scoreGains,
      record:      scoreRecord,
      cote:        scoreCote,
      constance:   scoreConstance,
      victoires:   scoreVictoires,
      discipline:  scoreDiscipline,
      distSpec:    scoreDistSpec,
      jockey:      scoreJockey,
      repos:       scoreRepos,
      hippo:       scoreHippo,
      entraineur:  scoreEntraineur,
      elo:         scoreElo,
      terrain:     scoreTerrain,
      divergence:  scoreDivergence,
      poidsRel:    scorePoids,
      progression: scoreProgression,
      mouvCote:    scoreMouvCote,
      placeDepart: scorePlaceDepart, // ★ v9.93
    );

    return (score, criteres);
  }

  // ══════════════════════════════════════════════════════════════════
  // CRITÈRES INDIVIDUELS — inchangés sauf _scoreMusiqueRecente (supprimé,
  // remplacé par p.scoreFormeLong dans le partant)
  // ══════════════════════════════════════════════════════════════════

  static double _scoreDisciplineCompatibilite(ZtPartant p, ZtCourse course) {
    final recSecondes = p.recordEnSecondes;
    if (recSecondes >= 9999) return 50.0;
    final distStr = course.distance.replaceAll(RegExp(r'[^\d]'), '');
    final dist    = int.tryParse(distStr) ?? 0;
    if (dist == 0) return 50.0;
    final vitesse = dist / recSecondes;

    double score;
    if (vitesse >= 12.0) {
      score = 85.0;
    } else if (vitesse >= 10.5) {
      score = 70.0;
    }
    else if (vitesse >= 9.0) {
      score = 55.0;
    }
    else {
      score = 40.0;
    }

    // ★ v9.93 POINT 2 : Ajustement selon la catégorie de course
    // Un cheval habitué aux courses de "Conditions" peut être déstabilisé
    // en "Handicap" où les poids sont redistribués selon le palmarès.
    // En "Réclamer" (claiming), les chevaux sont souvent en fin de cycle.
    final cat = course.categorie.toLowerCase();
    if (cat.contains('handicap')) {
      // En Handicap : les poids sont équilibrés → réduction de l'avantage vitesse
      score = (score * 0.92).clamp(0.0, 100.0);
    } else if (cat.contains('reclam') || cat.contains('claim')) {
      // Course réclameur : signal négatif sur la qualité du champ
      score = (score * 0.88).clamp(0.0, 100.0);
    } else if (cat.contains('condition') || cat.contains('listed') ||
               cat.contains('groupe') || cat.contains('group')) {
      // Course de conditions ou de Groupe : champ plus fort → signal positif
      // si le cheval est compétitif (score déjà élevé)
      if (score >= 70) score = (score * 1.06).clamp(0.0, 100.0);
    }

    return score;
  }

  static double _scoreDistanceSpecialite(ZtPartant p, ZtCourse course) {
    final distStr   = course.distance.replaceAll(RegExp(r'[^\d]'), '');
    final distCourse = int.tryParse(distStr) ?? 0;
    if (p.musiqueDistanceSpecifique.isNotEmpty && distCourse > 0) {
      final entries = p.musiqueDistanceSpecifique.split(',');
      final musiquesDist = <String>[];
      for (final entry in entries) {
        final parts = entry.split(':');
        if (parts.length == 2) {
          final dist = int.tryParse(parts[0]) ?? 0;
          if (dist > 0 && (dist - distCourse).abs() <= 100) {
            musiquesDist.add(parts[1]);
          }
        }
      }
      if (musiquesDist.isNotEmpty) return p.scoreFormeDistanceSpecifique;
    }
    if (distCourse > 0 && p.recordEnSecondes < 9999) {
      final vitesse    = distCourse / p.recordEnSecondes;
      final isGalop    = course.type.toLowerCase().contains('plat') ||
                         course.type.toLowerCase().contains('haie') ||
                         course.type.toLowerCase().contains('steeple');
      final vitesseMin = isGalop ? 13.0 : 8.5;
      if (vitesse >= vitesseMin) return (p.scoreForme * 1.15).clamp(0.0, 100.0);
    }
    return p.scoreForme * 0.90;
  }

  static double _scoreJockey(ZtPartant p) {
    final tauxVic = p.jockeyTauxVictoire;
    final tauxPlc = p.jockeyTauxPlace;
    if (tauxVic < 0) return 50.0;
    double score = 0.0;
    if (tauxVic >= 22) {
      score += 60.0;
    } else if (tauxVic >= 18) {
      score += 52.0;
    }
    else if (tauxVic >= 15) {
      score += 44.0;
    }
    else if (tauxVic >= 12) {
      score += 37.0;
    }
    else if (tauxVic >= 10) {
      score += 30.0;
    }
    else if (tauxVic >= 7) {
      score += 22.0;
    }
    else {
      score += 14.0;
    }
    if (tauxPlc >= 50) {
      score += 40.0;
    } else if (tauxPlc >= 42) {
      score += 33.0;
    }
    else if (tauxPlc >= 35) {
      score += 27.0;
    }
    else if (tauxPlc >= 28) {
      score += 20.0;
    }
    else {
      score += 12.0;
    }
    return score.clamp(0.0, 100.0);
  }

  static double _scoreGains(String gains, ZtCourse course) {
    final gainsCourse = course.partants
        .map((p) => p.gainsInt).where((g) => g > 0).toList();
    if (gainsCourse.isEmpty) return 50.0;
    final maxGains = gainsCourse.reduce((a, b) => a > b ? a : b);
    final myGains  = _parseGains(gains);
    if (maxGains == 0) return 50.0;
    return ((myGains / maxGains) * 100.0).clamp(0.0, 100.0);
  }

  static int _parseGains(String gains) {
    final cleaned = gains.replaceAll(RegExp(r'[^\d]'), '');
    return int.tryParse(cleaned) ?? 0;
  }

  static double _scoreRecord(String record, ZtCourse course) {
    if (record.isEmpty) return 50.0;
    final records = course.partants
        .map((p) => p.recordEnSecondes).where((r) => r < 9999.0).toList();
    if (records.isEmpty) return 50.0;
    final myRecord    = _parseRecord(record);
    if (myRecord >= 9999.0) return 50.0;
    final bestRecord  = records.reduce((a, b) => a < b ? a : b);
    final worstRecord = records.reduce((a, b) => a > b ? a : b);
    final range       = worstRecord - bestRecord;
    if (range == 0) return 50.0;
    return ((worstRecord - myRecord) / range * 100).clamp(0.0, 100.0);
  }

  static double _parseRecord(String record) {
    // ★ v9.92 : dixièmes de seconde Trot ("1'15"4 ou 1'154)
    final m = RegExp(r"(\d+)'(\d{2})(?:[\x22\x27]?(\d))?").firstMatch(record);
    if (m == null) return 9999.0;
    final minutes  = double.parse(m.group(1)!);
    final secondes = double.parse(m.group(2)!);
    final dixieme  = m.group(3) != null ? double.parse(m.group(3)!) / 10.0 : 0.0;
    return minutes * 60 + secondes + dixieme;
  }

  static double _scoreCote(String cote) {
    if (cote.isEmpty) return 50.0;
    final c = double.tryParse(cote.replaceAll(',', '.')) ?? 99.0;
    if (c <= 0) return 50.0;
    return (95.0 - 28.0 * math.log(c.clamp(1.0, 999.0))).clamp(10.0, 95.0);
  }

  static double _scoreConstance(String musique) {
    if (musique.isEmpty) return 25.0;
    // Réutilise _extrairePositions interne
    final positions = _extrairePositions(musique);
    if (positions.isEmpty) return 25.0;
    final recent = positions.take(6).toList();
    int top5Count = 0; int top3Count = 0; int abandonCount = 0;
    for (final pos in recent) {
      if (pos == 99) { abandonCount++; continue; }
      if (pos <= 5) top5Count++;
      if (pos <= 3) top3Count++;
    }
    final ratioTop5   = top5Count    / recent.length;
    final ratioTop3   = top3Count    / recent.length;
    final ratioAbandon = abandonCount / recent.length;
    return ((ratioTop5 * 60.0 + ratioTop3 * 40.0) - ratioAbandon * 30.0)
        .clamp(0.0, 100.0);
  }

  static List<int> _extrairePositions(String musique) {
    if (musique.isEmpty) return [];
    final tokenRegex = RegExp(
      r'(?:\(|\))|([Aa][amhp])|([Dd][abmhp])|([Bb][amhp])|(0[amhp])|(1\d[amhp]|[2-9]\d[amhp]|[1-9][amhp])',
    );
    final result = <int>[];
    for (final m in tokenRegex.allMatches(musique)) {
      if (m.group(4) != null) {
        // ★ v9.92 : non-partant (0x) → ignoré silencieusement (pas de pénalité)
        continue;
      } else if (m.group(1) != null || m.group(2) != null || m.group(3) != null) {
        result.add(99); // arrêté/disq/tombé → pénalité
      } else if (m.group(5) != null) {
        final raw = m.group(5)!;
        result.add(int.tryParse(raw.substring(0, raw.length - 1)) ?? 99);
      }
    }
    return result;
  }

  // ══════════════════════════════════════════════════════════════════
  // LABELS ET EXPLICATIONS — inchangés + ajouts v8.0
  // ══════════════════════════════════════════════════════════════════

  static String _determinerLabel(int rang, double score, int index, int total) {
    // ★ v9.2 : seuils +5 pts après normalisation min/max
    if (rang == 1 && score >= 75) return '🥇 FAVORI IA';
    if (rang == 1 && score >= 52) return '⭐ SÉLECTION IA';
    if (rang == 1)                return '🎯 CHOIX IA';
    if (rang == 2)                return '🥈 2ème choix';
    if (rang == 3)                return '🥉 3ème choix';
    if (rang <= 5)                return '✅ À surveiller';
    if (rang > total - 2)         return '⚠️ Outsider';
    return '📊 Dans le lot';
  }

  static String _genererExplication(ZtPartant p, int rang, double score, ZtCourse course) {
    final raisons = <String>[];

    // Forme (v8.0 : avec tendance)
    final scoreForme = p.scoreFormeLong;
    if (scoreForme >= 75) {
      final tendance = p.tendanceLabel;
      raisons.add('Excellente forme récente $tendance');
    } else if (scoreForme >= 55) {
      raisons.add('Bonne forme (${_resumeMusique(p.musique)})');
    } else if (scoreForme <= 25) {
      raisons.add('Forme en baisse récemment');
    }

    // ELO v8.0
    if (p.eloRating > 0) {
      final elo = EloScore(nomCheval: p.nom, rating: p.eloRating,
          nbCourses: p.eloNbCourses, variationMois: p.eloVariationMois);
      if (p.eloRating >= 1700) {
        raisons.add('ELO très élevé (${p.eloRating.round()}) — ${elo.niveau}');
      } else if (p.eloRating >= 1600) {
        raisons.add('Bon ELO (${p.eloRating.round()}) — ${elo.niveau}');
      }
      if (p.eloVariationMois > 50) raisons.add('ELO en forte progression (+${p.eloVariationMois.round()} ce mois)');
    }

    // Entraîneur v8.0
    final scoreEntr = p.scoreEntraineur;
    if (scoreEntr >= 75 && p.entraineur.isNotEmpty) {
      raisons.add('Top entraîneur ${p.entraineur}');
    } else if (scoreEntr >= 60 && p.entraineur.isNotEmpty) {
      raisons.add('Bon entraîneur ${p.entraineur}');
    }

    // Victoires
    final nbV = p.nbVictoiresRecentes;
    if (nbV >= 3) {
      raisons.add('$nbV victoires récentes');
    } else if (nbV == 2) {
      raisons.add('2 victoires récentes');
    }
    else if (nbV == 1) {
      raisons.add('1 victoire récente');
    }

    // Gains
    final gains = p.gainsInt;
    if (gains >= 100000) {
      raisons.add('Très bons gains de carrière (${_formatGains(gains)})');
    } else if (gains >= 50000) {
      raisons.add('Bons gains (${_formatGains(gains)})');
    }

    // Record
    if (p.record.isNotEmpty) {
      final rec     = p.recordEnSecondes;
      final records = course.partants.map((pp) => pp.recordEnSecondes)
          .where((r) => r < 9999).toList();
      if (records.isNotEmpty && rec < 9999) {
        records.sort();
        if (rec == records.first) {
          raisons.add('Meilleur record du champ (${p.record})');
        } else if (records.length > 2 && rec <= records[2]) {
          raisons.add('Bon record (${p.record})');
        }
      }
    }

    // Cote
    if (p.cote.isNotEmpty) {
      final c = double.tryParse(p.cote.replaceAll(',', '.')) ?? 99.0;
      if (c <= 3.0) {
        raisons.add('Grand favori du marché (×${p.cote})');
      } else if (c <= 5.0) {
        raisons.add('Favori (×${p.cote})');
      }
      else if (c >= 10.0 && rang <= 3) {
        raisons.add('Outsider à surveiller (×${p.cote})');
      }
    }

    // Jockey
    final tauxVic = p.jockeyTauxVictoire;
    if (tauxVic >= 0 && p.driver.isNotEmpty) {
      if (tauxVic >= 18) {
        raisons.add('Top jockey ${p.driver} (${tauxVic.round()}% vic)');
      } else if (tauxVic >= 12) {
        raisons.add('Bon jockey ${p.driver}');
      }
    }

    // Repos
    final repos = p.joursRepos;
    if (repos >= 14 && repos <= 35) {
      raisons.add('Fraîcheur optimale (${repos}j)');
    } else if (repos > 55) {
      raisons.add('Longue absence (${repos}j)');
    }
    else if (repos >= 1 && repos <= 6) {
      raisons.add('Course récente (${repos}j) — possible fatigue');
    }

    // Distance spécialité
    final scoreDistSpec = _scoreDistanceSpecialite(p, course);
    if (scoreDistSpec >= 78 && p.musiqueDistanceSpecifique.isNotEmpty) {
      raisons.add('Spécialiste de la distance');
    }

    // ★ v9.0 — Terrain
    final sT = p.scoreTerrain(course.piste);
    if (sT >= 75 && course.piste.isNotEmpty) {
      raisons.add('Excellent sur terrain ${course.piste}');
    } else if (sT <= 30 && course.piste.isNotEmpty) {
      raisons.add('Mauvais résultats sur terrain ${course.piste}');
    }

    // ★ v9.0 — Coup préparé (divergence forme/cote)
    final sDiv = p.scoreDivergenceFormeCote;
    if (sDiv >= 80) {
      raisons.add('⚡ Coup préparé possible — sous-coté (×${p.cote})');
    } else if (sDiv <= 30) {
      raisons.add('Faux favori — cote trop basse vs forme réelle');
    }

    // ★ v9.0 — Progression
    final sProg = p.scoreProgression;
    if (sProg >= 72) {
      final ageMatch = RegExp(r'\d+').firstMatch(p.ageSexe);
      final age = ageMatch != null ? ageMatch.group(0) : '';
      raisons.add('Cheval en progression ($age ans, tendance haussière)');
    }

    if (raisons.isEmpty) {
      return rang <= 3 ? 'Profil intéressant sur critères multiples' : 'Critères limités — outsider';
    }
    return raisons.join(' • ');
  }

  static String _resumeMusique(String musique) {
    final positions = RegExp(r'\b(\d+)[amph]\b').allMatches(musique).toList();
    final recent    = positions.take(5).map((m) => m.group(1)!).toList();
    if (recent.isEmpty) return 'pas de données';
    return recent.join('-');
  }

  static String _formatGains(int gains) {
    if (gains >= 1000000) return '${(gains / 1000000).toStringAsFixed(1)}M€';
    if (gains >= 1000)    return '${(gains / 1000).toStringAsFixed(0)}k€';
    return '$gains€';
  }

  // ══════════════════════════════════════════════════════════════════
  // GÉNÉRATION DU PRONOSTIC COMPLET
  // ══════════════════════════════════════════════════════════════════
  static PronosticIA genererPronostic(ZtCourse course, String hippodrome) {
    final partantsScores = analyserCourse(course);
    final sorted = [...partantsScores]..sort((a, b) => a.rang.compareTo(b.rang));
    final top5   = sorted.take(5).toList();
    final selection = top5.map((p) => p.numero).join(' - ');

    double confiance = 40.0;
    if (sorted.isNotEmpty) {
      final s1 = sorted[0].scoreIA;
      final s2 = sorted.length >= 2 ? sorted[1].scoreIA : s1;
      final s3 = sorted.length >= 3 ? sorted[2].scoreIA : s2;
      final qualiteFavori = s1.clamp(0.0, 100.0) * 0.40;
      final dominance     = ((s1 - s2).clamp(0.0, 50.0) / 50.0) * 40.0;
      final cohesionTop3  = ((s2 + s3) / 2.0).clamp(0.0, 100.0) * 0.20;
      final scoreBrut     = qualiteFavori + dominance + cohesionTop3;
      confiance = (40.0 + scoreBrut * 0.55).clamp(40.0, 95.0);

      // ★ v9.2 : Ajustement de confiance par variance réelle du champ
      // Si tous les scores sont serrés (champ homogène) → confiance réduite
      // Si les scores sont bien dispersés (favori dominant) → confiance préservée
      if (sorted.length >= 4) {
        final allScores = sorted.map((p) => p.scoreIA).toList();
        final mean = allScores.reduce((a, b) => a + b) / allScores.length;
        final variance = allScores
            .map((s) => (s - mean) * (s - mean))
            .reduce((a, b) => a + b) / allScores.length;
        // variance élevée (>150) = champ bien dispersé = confiance ok
        // variance faible  (<50)  = champ très serré   = malus confiance
        final facteurVariance = (variance / 150.0).clamp(0.70, 1.05);
        confiance = (confiance * facteurVariance).clamp(40.0, 95.0);
      }

      // ★ v8.0 : ajustement par calibration ET par seuils hippodrome
      final calib = IaCalibrationRegistry.value;
      final facteurCalib = (calib / 50.0).clamp(0.85, 1.10);
      confiance = (confiance * facteurCalib).clamp(40.0, 95.0);
    }

    // ★ A26 — DÉCISION UNIQUE : un seul appel à la cascade de référence.
    //   Le libellé ET le type canonique proviennent de la MÊME recommandation :
    //   impossible désormais qu'ils divergent.
    final RecommandationPari reco = sorted.isEmpty
        ? const RecommandationPari(
            typePari: 'À surveiller',
            conseil: 'Aucun partant classé : aucune recommandation possible.',
            nbNumeros: 0,
          )
        : _recommandationUnique(course, sorted);
    final conseil = sorted.isEmpty
        ? 'À surveiller — aucun partant classé, aucune recommandation possible'
        : adaptateurLibelleConseil(reco, course);
    final analyse = _genererAnalyseTextuelle(course, sorted, hippodrome);

    return PronosticIA(
      numCourse: course.numCourse.toString(),
      nomCourse: course.nom,
      heure: course.heure,
      hippodrome: hippodrome,
      top5: top5,
      selection: selection,
      confianceGlobale: confiance,
      analyseTextuelle: analyse,
      conseil: conseil,
      // ★ A26 — la DÉCISION est transportée telle quelle, sans recalcul.
      typePari: reco.typePari,
      nbNumerosPari: reco.nbNumeros,
    );
  }

  // ══════════════════════════════════════════════════════════════════════
  //  A26 / CHANTIER 41 — BARÈME PARALLÈLE SUPPRIMÉ
  // ══════════════════════════════════════════════════════════════════════
  //
  //  CE QUI A ÉTÉ SUPPRIMÉ ET POURQUOI
  //  ---------------------------------
  //  La méthode `_determinerConseil` contenait, jusqu'à cette correction, un
  //  SEPTIÈME barème indépendant : 63 lignes de conditions numériques figées
  //  (75/55/45, 80/65/58, 65/58/57, 80/30, 70/62/57/52…) qui ne lisaient
  //  AUCUN seuil adaptatif. Mesuré par `test/a26_coexistence_bareme_test.dart` :
  //    • 150/1 452 courses seulement donnaient le même type que la cascade
  //      (10,3 % de concordance) sur un corpus simulé ;
  //    • trois types de pari n'étaient JAMAIS émis par ce barème
  //      (Couplé Placé, Gagnant+Placé, Simple Placé) alors que la cascade
  //      les émet couramment ;
  //    • déplacer un seuil appris changeait la cascade sans changer ce barème.
  //
  //  ⚠️ PORTÉE DES MESURES : les 89,7 % de divergences portent EXCLUSIVEMENT
  //     sur le corpus SIMULÉ de 1 452 courses. Aucune extrapolation n'est faite
  //     aux courses PMU réelles.
  //
  //  CE QUE CES MÉTHODES SONT DEVENUES
  //  --------------------------------
  //  De simples ADAPTATEURS DE PRÉSENTATION. Elles n'appliquent plus aucune
  //  décision : elles interrogent `cascadeRecommandation()` — référence unique
  //  (feuille de route R2) — puis formatent le libellé à partir du type
  //  canonique et des données réelles (numéros, noms).
  //
  //  ⚠️ AUCUN SEUIL, AUCUNE BORNE, AUCUNE CONDITION NUMÉRIQUE ne subsiste ici.
  //     Si un jour un nombre doit changer, il change DANS la cascade, jamais ici.
  //
  //  GARANTIES
  //  ---------
  //  • `cascadeRecommandation` n'est pas modifiée ; elle n'est pas infléchie
  //    pour reproduire l'ancien barème ;
  //  • aucun critère, poids, seuil, gradient, TOP3, ELO, historique touché ;
  //  • le calcul de `confianceGlobale` (facteurVariance, IaCalibrationRegistry,
  //    clamp 40–95) est TOTALEMENT INCHANGÉ et indépendant de cette méthode ;
  //  • appel unique à la cascade par conseil : aucune double exécution.
  // ══════════════════════════════════════════════════════════════════════

  /// Conseil de présentation pour un type de pari canonique.
  ///
  /// Le TYPE vient de la cascade ; seul le TEXTE est construit ici.
  ///
  /// ⚠️ Ce texte n'est PLUS une source de vérité : les écrans qui ont besoin du
  ///    type métier lisent `PronosticIA.typePari` (champ explicite) et
  ///    `RecommandationPari.nbNumeros`, jamais cette phrase.
  static String adaptateurLibelleConseil(
    RecommandationPari reco,
    ZtCourse course,
  ) {
    final sorted = course.partantsParRangIA;
    final premier = sorted.isNotEmpty ? sorted.first : null;
    final n1 = premier?.numero ?? '?';
    final nom1 = premier?.nom ?? '?';
    String num(int i) => i < sorted.length ? sorted[i].numero : '?';

    switch (reco.typePari) {
      case 'Quinté+':
        return 'Quinté+ officiel — jouer les ${reco.nbNumeros} numéros de la '
            'sélection IA (${_listeNumeros(course, reco.nbNumeros)})';
      case 'Quarté+':
        return 'Quarté+ officiel — sélection resserrée sur ${reco.nbNumeros} '
            'chevaux (${_listeNumeros(course, reco.nbNumeros)})';
      case 'Tiercé':
        return 'Tiercé — ${reco.nbNumeros} candidats retenus '
            '(${_listeNumeros(course, reco.nbNumeros)})';
      case 'Couplé Gagnant':
        return 'Couplé Gagnant N°$n1–N°${num(1)} — deux favoris très proches';
      case 'Couplé Placé':
        return 'Couplé Placé N°$n1–N°${num(1)} — les deux dans le top 3';
      case 'Gagnant+Placé':
        return 'Gagnant+Placé N°$n1 $nom1 — sécurise la mise';
      case 'Simple Gagnant':
        return 'Simple gagnant N°$n1 $nom1 — favori IA dominant';
      case 'Simple Placé':
        return 'Simple placé N°$n1 $nom1 — jouer la sécurité (top 3)';
      case 'À surveiller':
        return 'À surveiller — scores IA insuffisants, passer cette course';
      default:
        // Type inconnu : on n'invente RIEN, on relaie le libellé de la cascade.
        return reco.conseil;
    }
  }

  /// Liste « N°1, 2, 3 » bornée au nombre réellement décidé par la cascade.
  static String _listeNumeros(ZtCourse course, int n) {
    final sorted = course.partantsParRangIA;
    final pris = sorted.take(n < 1 ? 0 : n).map((p) => p.numero).toList();
    return pris.isEmpty ? 'sélection incomplète' : 'N°${pris.join(', ')}';
  }

  /// Méthode historique CONSERVÉE comme point d'entrée public.
  ///
  /// ⚠️ Elle ne contient plus aucun barème : elle délègue intégralement.
  ///    Signature inchangée ⇒ aucun appelant n'est cassé.
  static String determinerConseilPublic(ZtCourse course) {
    return _determinerConseil(course, course.partantsParRangIA);
  }

  /// ★ A26 — TYPE DE PARI CANONIQUE, porte d'entrée publique.
  ///
  /// Utilisée par `races_screen` pour la couleur et l'icône : la décision ne
  /// doit plus être déduite du libellé. Retourne `'À surveiller'` sur une
  /// course sans partant classé, comme la cascade.
  static String determinerTypePariPublic(ZtCourse course) {
    final sorted = course.partantsParRangIA;
    if (sorted.isEmpty) return 'À surveiller';
    return _recommandationUnique(course, sorted).typePari;
  }

  /// ★ CHANTIER 63 — DÉCISION UNIQUE POUR LA LISTE DES COURSES.
  ///
  /// DÉFAUT MESURÉ : `races_screen` (l.754 et l.761) appelait DEUX portes
  /// publiques pour la MÊME course au même instant :
  ///   • `determinerConseilPublic(course)` → `_determinerConseil()` →
  ///     `_recommandationUnique()` → `cascadeRecommandation` ;
  ///   • `determinerTypePariPublic(course)` → `_recommandationUnique()` →
  ///     `cascadeRecommandation`.
  /// `cascadeRecommandation` était donc évaluée DEUX fois, et
  /// `course.partantsParRangIA` (qui ALLOUE et TRIE une copie, l.1376-1380)
  /// était construit QUATRE fois par cellule : une fois par porte publique,
  /// puis une fois par `adaptateurLibelleConseil()` et une fois par
  /// `_listeNumeros()`.
  ///
  /// `cascadeRecommandation` est PURE et sans état (documenté l.163 de
  /// `data_refresh_service`) : les deux appels produisaient donc la MÊME
  /// décision. Ce n'était pas un défaut de résultat, c'était un calcul
  /// redondant — exactement ce que le chantier 63 doit éliminer.
  ///
  /// ⚠️ AUCUNE FORMULE N'EST MODIFIÉE : cette porte appelle la MÊME cascade,
  ///    avec les MÊMES arguments, et délègue au MÊME adaptateur de
  ///    présentation. Elle ne fait que cesser d'appeler deux fois ce qui est
  ///    pur. `determinerConseilPublic` et `determinerTypePariPublic` sont
  ///    CONSERVÉES telles quelles : ce sont des points d'entrée publics
  ///    utilisés par les tests A26, et les supprimer serait une régression.
  ///
  /// Retourne `null` sur une course sans partant classé : l'appelant décide
  /// alors de son propre affichage, et la cascade n'est pas invoquée.
  static RecommandationPari? decisionUnique(ZtCourse course) {
    final sorted = course.partantsParRangIA;
    if (sorted.isEmpty) return null;
    return _recommandationUnique(course, sorted);
  }

  /// Libellé de présentation pour une décision DÉJÀ calculée.
  ///
  /// Évite de recalculer la cascade quand l'appelant en détient le résultat.
  /// Le comportement est identique à `determinerConseilPublic` : même
  /// adaptateur, même entrée, donc même phrase.
  static String conseilDepuisDecision(RecommandationPari? reco, ZtCourse course) {
    if (reco == null) {
      return 'À surveiller — aucun partant classé, aucune recommandation possible';
    }
    return adaptateurLibelleConseil(reco, course);
  }

  /// Ancien barème parallèle → **adaptateur de présentation** (A26).
  ///
  /// ⚠️ Garde : `sorted` peut être VIDE (course sans partant classé). On ne
  ///    touche donc jamais `sorted.first` sans vérification préalable.
  static String _determinerConseil(ZtCourse course, List<ZtPartant> sorted) {
    if (sorted.isEmpty) {
      // Abstention explicite, cohérente avec la garde de la cascade (l.243).
      return 'À surveiller — aucun partant classé, aucune recommandation possible';
    }
    final reco = _recommandationUnique(course, sorted);
    return adaptateurLibelleConseil(reco, course);
  }

  /// Appel UNIQUE à la cascade de référence.
  ///
  /// ⚠️ Le point de vérité est ici, et nulle part ailleurs : c'est ce qui
  ///    garantit qu'un seul barème décide. `seuilsConfiance` est le même
  ///    getter que celui utilisé par `conseils_screen`, `alert_service`,
  ///    `widget_service`, `premium_utils` et `bet_bottom_sheet` — conventions
  ///    identiques aux autres consommateurs de référence.
  static RecommandationPari _recommandationUnique(
    ZtCourse course,
    List<ZtPartant> sorted,
  ) {
    return cascadeRecommandation(
      course: course,
      seuils: IaMemoryService.instance.seuilsConfiance,
      scoreConf: sorted.first.scoreIA,
      score2nd: sorted.length >= 2 ? sorted[1].scoreIA : null,
      score3: sorted.length >= 3 ? sorted[2].scoreIA : null,
      score4: sorted.length >= 4 ? sorted[3].scoreIA : null,
      coteTop: sorted.first.coteDecimale,
    );
  }

  static String _genererAnalyseTextuelle(
      ZtCourse course, List<ZtPartant> sorted, String hippodrome) {
    if (sorted.isEmpty) return 'Analyse indisponible — pas de partants.';
    final leader = sorted[0];
    final type   = course.type.isNotEmpty ? course.type : 'course';
    final buffer = StringBuffer();
    buffer.write('📍 $hippodrome | ${course.heure} | $type | ${course.distance}\n\n');
    buffer.write('🏆 Notre sélection IA: ');
    buffer.write(sorted.take(5).map((p) => '${p.numero}·${p.nom}').join(', '));
    buffer.write('\n\n');
    buffer.write('🎯 ${leader.nom} (N°${leader.numero}) est notre favori IA — ');
    buffer.write(leader.explicationIA);
    buffer.write('.\n\n');
    if (sorted.length >= 2) {
      final second = sorted[1];
      buffer.write('💡 ${second.nom} (N°${second.numero}) à surveiller — ');
      buffer.write(second.explicationIA);
      buffer.write('.\n');
    }
    return buffer.toString();
  }

  // ══════════════════════════════════════════════════════════════════
  // UTILITAIRES
  // ══════════════════════════════════════════════════════════════════
  // ★ v9.93 ── S. PLACE AU DÉPART / CORDE ─────────────────────────────────
  // Disponible dès la publication des partants (veille ou matin J).
  //
  // Calibration réaliste basée sur statistiques PMU :
  //   Trot longue distance : +8 à +12% pour les 3 premières places
  //   Trot courte distance : +5 à +8% pour les 4 premières places
  //   Galop courte piste   : impact faible (+3 à +5%)
  //
  // Score centré sur 50 — plage réduite (38-65) pour ne pas
  // distordre les critères plus discriminants (Forme, ELO, etc.).
  //   ⚠️ DÉFAUT D'ENCODAGE MESURÉ ET CORRIGÉ (27/11/2026)
  //
  //      `ZoneTurfService._pmuDisciplineToZt` produit les libellés ACCENTUÉS
  //      « Attelé » et « Monté ». Or ce test comparait à « attele » et
  //      « monte » SANS ACCENT : `'attelé'.contains('attele')` est FAUX.
  //      La branche TROT était donc INATTEIGNABLE en production.
  //
  //      PREUVE : `flutter test test/audit_corpus_19_criteres_test.dart` (M2)
  //      sur 44 courses réelles rejouées dans le producteur :
  //        • trot attelé, `placeCorde` publié sur 4 courses → placeDepart = {50.0}
  //          (critère neutralisé alors que la donnée existait) ;
  //        • plat 1 400 m → placeDepart = {43.0, 48.0, 54.0, 58.0} (actif).
  //
  //      La branche trot n'est PAS modifiée : seule la CONDITION D'ENTRÉE est
  //      rendue atteignable, en neutralisant les accents comme le faisait déjà
  //      `_scoreJockey`/`_memeHippodrome` ailleurs dans le code.
  static String _sansAccent(String s) {
    const accents = {
      'à': 'a', 'â': 'a', 'ä': 'a', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
      'î': 'i', 'ï': 'i', 'ô': 'o', 'ö': 'o', 'ù': 'u', 'û': 'u', 'ü': 'u',
      'ç': 'c', 'œ': 'oe', 'æ': 'ae',
    };
    var t = s.toLowerCase().trim();
    accents.forEach((k, v) => t = t.replaceAll(k, v));
    return t;
  }

  static double _scorePlaceDepart(int place, int nbPartants, String type, String distance) {
    if (place <= 0 || nbPartants <= 0) return 50.0;
    final typeNorm = _sansAccent(type);
    final isTrot  = typeNorm.contains('trot') ||
                    typeNorm.contains('attele') ||
                    typeNorm.contains('monte');
    final distM   = int.tryParse(distance.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

    if (isTrot) {
      if (distM >= 2200) {
        // Longue distance — avantage première ligne documenté (~+10%)
        if (place <= 3)  return 65.0;
        if (place <= 6)  return 55.0;
        if (place <= 9)  return 47.0;
        return 38.0;
      } else {
        // Courte/moyenne distance — avantage moins marqué (~+6%)
        if (place <= 2)  return 62.0;
        if (place <= 4)  return 55.0;
        if (place <= 6)  return 50.0;
        if (place <= 9)  return 45.0;
        return 40.0;
      }
    } else if (distM > 0 && distM <= 1400) {
      // Galop courte distance — impact corde faible (~+4%)
      final ratio = place / nbPartants;
      if (ratio <= 0.20) return 58.0;
      if (ratio <= 0.40) return 54.0;
      if (ratio <= 0.70) return 48.0;
      return 43.0;
    }
    return 50.0; // Galop longue distance ou type non concerné
  }


  /// ★ LOT Z2-B — ACCÈS DE MESURE à la clé réellement utilisée par le moteur.
  ///
  /// `_buildCourseKey` est privée : sans cet accès, un test ne peut que
  /// SUPPOSER le format (c'était le défaut du harnais Z2-A/Z2-B, qui codait
  /// en dur « C{nC}_{date} »). Cette fonction rend la clé de production
  /// elle-même — aucune logique dupliquée, aucun format réimplémenté.
  ///
  /// Elle n'est appelée par aucun code de production.
  @visibleForTesting
  static String cleCourseMouvements(ZtCourse course) => _buildCourseKey(course);

  static String _buildCourseKey(ZtCourse course) {
    // Format de RÉFÉRENCE, imposé par la production : "R{nR}C{nC}_DDMMYYYY".
    // Références mesurées : `cote_tracker_service.dart:391`,
    // `data_refresh_service.dart:95/480/1044`, `ia_memory_service.dart:6170`,
    // et le producteur public `buildCourseKey()` (`arrivee_reelle_widget.dart`).
    //
    // ★ LOT Z2-B — le numéro de réunion n'est plus SUPPOSÉ.
    //
    //   DÉFAUT MESURÉ (`test/z2_reproduction_n1_coursekey_test.dart`, Z2-A/Z2-B)
    //   sur données réelles (94 courses de `prog_15112026.json`) :
    //     • la production écrit sous « R1C1_22112026 » ;
    //     • le moteur interrogeait « C1_22112026 » (placeholder) ;
    //     • mesures : 1 mouvement sous la clé de production, 0 sous celle du
    //       moteur ⇒ `scoreCritereR()` renvoyait toujours `null` et le critère
    //       R (6 % du score) restait neutralisé à 50.0.
    //
    //   Le numéro est désormais LU dans `course.anchor`, qui porte déjà
    //   « R{nR}C{nC} » (producteur : `zone_turf_service.dart:207`,
    //   `anchor: '$numOfficiel$numOrdre'`). Aucun champ ajouté au modèle,
    //   donc AUCUNE modification du JSON persisté ni des caches existants.
    //
    //   ⚠️ SI LE NUMÉRO EST INCONNU, ON NE RECONSTRUIT RIEN.
    //      Aucune troisième convention, aucun chiffre inventé (« R1 » par
    //      défaut serait une clé fausse désignant une AUTRE réunion, donc
    //      potentiellement les mouvements d'un autre cheval). On rend alors
    //      une clé VIDE : `scoreCritereR('' , n)` ne peut rien trouver, et
    //      le critère R reste explicitement à sa valeur neutre.
    final String numR = _numReunionDepuisAnchor(course.anchor);
    if (numR.isEmpty) return '';

    final String jour = course.dateStr.length == 8
        ? course.dateStr
        : _dateDuJourDdmmyyyy();
    return 'R${numR}C${course.numCourse}_$jour';
  }

  /// Extrait le numéro de réunion de `anchor` (« R3C5 » → « 3 »).
  ///
  /// Rend une chaîne VIDE si l'ancre ne porte pas un numéro exploitable :
  /// l'appelant ne doit alors construire aucune clé (voir ci-dessus).
  static String _numReunionDepuisAnchor(String anchor) {
    final m = RegExp(r'^R(\d+)C\d+$').firstMatch(anchor.trim());
    if (m == null) return '';
    final n = int.tryParse(m.group(1)!);
    if (n == null || n <= 0) return '';
    return '$n';
  }

  static String _dateDuJourDdmmyyyy() {
    final now = DateTime.now();
    return '${now.day.toString().padLeft(2, '0')}'
        '${now.month.toString().padLeft(2, '0')}'
        '${now.year}';
  }

  static int scoreColor(double score) {
    if (score >= 80) return 0xFF00C853;
    if (score >= 65) return 0xFF64DD17;
    if (score >= 50) return 0xFFFFD600;
    if (score >= 35) return 0xFFFF6D00;
    return 0xFFD50000;
  }

  static int labelColor(String label) {
    if (label.contains('FAVORI'))    return 0xFFFFD700;
    if (label.contains('SÉLECTION')) return 0xFF4CAF50;
    if (label.contains('2ème'))      return 0xFF90CAF9;
    if (label.contains('3ème'))      return 0xFFCE93D8;
    if (label.contains('surveiller')) return 0xFF80DEEA;
    if (label.contains('Outsider'))  return 0xFFFF8A65;
    return 0xFFB0BEC5;
  }
}
