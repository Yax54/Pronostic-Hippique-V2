// ═══════════════════════════════════════════════════════════════════════════
//  É10 — OBLIGATION §E n° 17 / E10-NR-15
//
//  « GARDE STRUCTURELLE UNIQUE DES MÉCANISMES HISTORIQUES PROTÉGÉS »
//
//  Énoncé du registre (l. 971) : « les protections sont NOMMÉES
//  (`kPurgeE1CActivee = false`, `_maxPronostics = 600`,
//  `_maxPronosticsAge = 90`, β = 1, λ = 0, Σ = 1,26) mais AUCUNE GARDE
//  STRUCTURELLE UNIQUE NE LES VÉRIFIE TOUTES ENSEMBLE »
//  → `CONFORME PAR LECTURE DU CODE UNIQUEMENT` / `OUVERTE`.
//
//  ── CE QUE CE FICHIER EST ────────────────────────────────────────────────
//
//  UNE garde, nommée P.1 → P.6, qui vérifie ENSEMBLE les six mécanismes
//  protégés du §9. Elle ne crée AUCUNE protection : elle CONSTATE celles qui
//  existent, sur leurs SYMBOLES RÉELS et leur COMPORTEMENT RÉEL.
//
//  ── β = 1 : AUCUNE CONSTANTE, ET C'EST DÉLIBÉRÉ ──────────────────────────
//
//  La protection β = 1 de la formule `S_i(t) = B_i + [C_i(t) − C_i(t₀)]
//  + λ·E_i(t)` n'est portée par AUCUN symbole : elle est IMPLICITE, portée par
//  l'application INTÉGRALE du différentiel `C_i(t) − C_i(t₀)` sans coefficient
//  d'amortissement. Un contrôle de symbole serait donc VIDE, et un contrôle de
//  commentaire mentionnant « β = 1 » ne prouverait rien.
//  C'est pourquoi P.5 mesure, sur le CALCUL RÉELLEMENT UTILISÉ EN PRODUCTION
//  (`IaPronosticEngine.controlerCourseT0`, appelé par
//  `persistance_actualisation_t0.dart:869`), qu'une variation NON NULLE de C
//  est reproduite INTÉGRALEMENT dans S : `S − B == C − B` à 1e-12.
//  C'est la preuve fonctionnelle **Y.4** de E10-L2-07 (`e10_l2_07_identite_moteur_test.dart:400`)
//  — Y.4 mesure le cas « différentiel nul » ; P.5 en est le COMPLÉMENT
//  indispensable : le cas « différentiel NON NUL », sans lequel « S = C »
//  pourrait n'être qu'une tautologie d'un différentiel toujours nul.
//
//  ⚠️ CE β N'EST PAS `kArbA11Beta` : ce dernier est le paramètre de calibration
//     PROBABILISTE (arbitrage A11, `ia_pronostic_engine.dart:730`), sans
//     rapport avec la formule S. Il n'est ni lu ni modifié ici.
//
//  ── AUCUN CODE DE PRODUCTION MODIFIÉ ────────────────────────────────────
//
//  Ce fichier ne crée aucune constante, ne modifie aucune formule, aucun
//  critère, aucun poids, aucun seuil. Il ne modifie aucun test existant.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/data/connaissances/_services/purge_pronostics_sqlite.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/chaine_financiere_officielle.dart';
import 'package:pronostic_hippique/services/elo_service.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/services/instantane_t0.dart';

// ─────────────────────────── Lecture de sources ──────────────────────────────
//
//  Même mécanisme que `test/e10_l2_08_moteur_unique_test.dart` (lui-même repris
//  de `b1_a02_garde_structurel_consommateurs_test.dart:510`) : un contrôle
//  `contains` sur un fichier brut se piège lui-même sur les commentaires, qui
//  CITENT les symboles gardés. On lit donc le CODE débarrassé des commentaires.
String _sansCommentaires(String src) {
  final StringBuffer sb = StringBuffer();
  int i = 0;
  String? quote;
  bool triple = false;

  while (i < src.length) {
    final String c = src[i];

    if (quote != null) {
      if (c == r'\' && i + 1 < src.length) {
        sb.write(c);
        sb.write(src[i + 1]);
        i += 2;
        continue;
      }
      if (c == quote) {
        if (triple) {
          if (i + 2 < src.length &&
              src[i + 1] == quote &&
              src[i + 2] == quote) {
            sb.write(c * 3);
            i += 3;
            quote = null;
            triple = false;
            continue;
          }
        } else {
          sb.write(c);
          i++;
          quote = null;
          continue;
        }
      }
      sb.write(c);
      i++;
      continue;
    }

    // Hors chaîne : `//` ligne, `/* */` bloc.
    if (c == '/' && i + 1 < src.length && src[i + 1] == '/') {
      while (i < src.length && src[i] != '\n') {
        i++;
      }
      continue;
    }
    if (c == '/' && i + 1 < src.length && src[i + 1] == '*') {
      i += 2;
      while (i + 1 < src.length && !(src[i] == '*' && src[i + 1] == '/')) {
        i++;
      }
      i += 2;
      continue;
    }

    if (c == "'" || c == '"') {
      if (i + 2 < src.length && src[i + 1] == c && src[i + 2] == c) {
        quote = c;
        triple = true;
        sb.write(c * 3);
        i += 3;
        continue;
      }
      quote = c;
      sb.write(c);
      i++;
      continue;
    }

    sb.write(c);
    i++;
  }
  return sb.toString();
}

/// Nombre d'occurrences d'un motif littéral dans une source.
int _compter(String src, String motif) => motif.allMatches(src).length;

// ─────────────────────────── Fixtures du moteur ──────────────────────────────
//
//  Reprises À L'IDENTIQUE de `test/e10_l2_07_identite_moteur_test.dart` : ce
//  sont des DONNÉES d'entrée (un partant, une course), pas un second moteur.
final DateTime _t0 = DateTime.utc(2026, 3, 17, 9, 41, 7, 123);

ZtPartant _p(int n, {String? cote}) => ZtPartant(
      numero: '$n',
      nom: 'CHEVAL_$n',
      driver: 'D$n',
      entraineur: 'E$n',
      proprietaire: 'P$n',
      gains: '${1000 * n}',
      record: '1\'10"${n % 10}',
      musique: '1a2a3a${(n % 5) + 1}a',
      cote: cote ?? '${3.0 + n}',
      ageSexe: '5 M',
      poids: 57.0 + n,
      placeDepartInt: n,
      joursRepos: 10 + n,
      hippodromeActuel: 'VINCENNES',
      statsJockeyCsv: 'J$n|15|40|12',
      statsHippodromeCsv: 'V|20|45|15',
      statsEntraineurCsv: 'E$n|12|33|8',
      eloRating: 1500.0 + n * 12.0,
      eloNbCourses: 18,
      eloVariationMois: 3.0,
      statsTerrainCsv: 'bon|6|2|4',
      gainsDernierAn: n * 5000,
    );

ZtCourse _course() => ZtCourse(
      numCourse: 3,
      anchor: 'R1C3',
      nom: 'PRIX_NR15',
      heure: '14:15',
      distance: '2700',
      prix: '50000',
      type: 'Trot Attelé',
      piste: 'Sable',
      categorie: 'D',
      isQuinte: true,
      pronosticZt: const [1, 2, 3, 4, 5],
      partants: List.generate(9, (i) => _p(i + 1)),
      dateStr: '22112026',
    );

/// Course dont les FAITS ont changé : seules les COTES diffèrent de [_course].
ZtCourse _courseFaitsChanges() {
  final ZtCourse c = _course();
  return ZtCourse(
    numCourse: c.numCourse,
    anchor: c.anchor,
    nom: c.nom,
    heure: c.heure,
    distance: c.distance,
    prix: c.prix,
    type: c.type,
    piste: c.piste,
    categorie: c.categorie,
    isQuinte: c.isQuinte,
    pronosticZt: c.pronosticZt,
    partants: <ZtPartant>[
      for (var i = 1; i <= 9; i++) _p(i, cote: '${2.5 + i * 1.37}'),
    ],
    dateStr: c.dateStr,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    EloService.instance.viderMemoirePourResetComplet();
    await IaMemoryService.init();
  });

  tearDown(() {
    EloService.instance.viderMemoirePourResetComplet();
  });

  // ═════════════════════════════════════════════════════════════════════════
  group('E10-NR-15 — garde UNIQUE des mécanismes historiques protégés (§9)', () {
    // ─────────────────────────────────────────────────────────────────────
    //  P.1 — kPurgeE1CActivee = false, ET c'est bien le verrou.
    // ─────────────────────────────────────────────────────────────────────
    test('P.1 kPurgeE1CActivee vaut false et garde le SEUL site de purge',
        () {
      // (a) La valeur, sur le symbole RÉEL (constante importée).
      expect(kPurgeE1CActivee, isFalse,
          reason: 'protection §9 : l\'interrupteur d\'activation de la purge '
              'E1-C reste à false (aucune suppression réelle de données)');

      // (b) Le symbole existe bien en CODE (et non seulement en commentaire) :
      //     sans témoin de non-vacuité, un `contains` sur un commentaire
      //     passerait aussi bien.
      final String brut =
          File('lib/data/connaissances/_services/purge_pronostics_sqlite.dart')
              .readAsStringSync();
      final String code = _sansCommentaires(brut);
      expect(code.contains('const bool kPurgeE1CActivee = false;'), isTrue,
          reason: 'la déclaration doit être du CODE, pas une prose');
      //  TÉMOIN DE NON-VACUITÉ du dépouillement : le nom apparaît bien dans la
      //  PROSE du fichier, mais _sansCommentaires l'en retire.
      expect(brut.contains('kPurgeE1CActivee'), isTrue,
          reason: 'TÉMOIN : le fichier brut nomme bien le symbole');

      // (c) Le verrou est CONSOMMÉ en production : le seul site d'exécution de
      //     la purge est sous `if (kPurgeE1CActivee)`.
      final String mainSrc =
          _sansCommentaires(File('lib/main.dart').readAsStringSync());
      expect(_compter(mainSrc, 'executerPassage('), equals(1),
          reason: 'il existe UN SEUL site de passage de la purge en production');
      expect(mainSrc.contains('if (kPurgeE1CActivee)'), isTrue,
          reason: 'ce site est gardé par l\'interrupteur');
      expect(mainSrc.contains('ModePurge.execution'), isTrue,
          reason: 'le mode visé serait `execution` (la suppression réelle)');

      // (d) Le mode EXECUTION n'est atteint par AUCUN autre appel : le balayage
      //     de `lib/` ne trouve qu'un `executerPassage(` non commenté.
      int sitesProduction = 0;
      for (final FileSystemEntity e
          in Directory('lib').listSync(recursive: true)) {
        if (e is! File || !e.path.endsWith('.dart')) continue;
        final String src = _sansCommentaires(e.readAsStringSync());
        sitesProduction += _compter(src, 'executerPassage(');
      }
      //  La DÉCLARATION elle-même compte pour une occurrence.
      expect(sitesProduction, equals(2),
          reason: 'exactement 2 occurrences dans lib/ : la déclaration de '
              '`executerPassage` et son UNIQUE appel gardé (mesuré : '
              '$sitesProduction)');
    });

    // ─────────────────────────────────────────────────────────────────────
    //  P.2 — _maxPronostics = 600 et _maxPronosticsAge = 90.
    // ─────────────────────────────────────────────────────────────────────
    test('P.2 les bornes de fenêtre valent 600 et 90, et 90 est la source D8',
        () {
      // (a) Valeurs, sur les accesseurs PUBLICS du service.
      expect(IaMemoryService.maxPronosticsPourTest, equals(600),
          reason: 'protection §9 : plafond de la fenêtre de travail = 600');
      expect(IaMemoryService.maxPronosticsAgePourTest, equals(90),
          reason: 'protection §9 : âge de purge des sans-résultat = 90 jours');

      // (b) La borne 90 n'est PAS redéfinie : elle vient de la règle D8.
      expect(kMaxPronosticsAgeJours, equals(90),
          reason: 'la règle D8 porte 90 jours');
      expect(kAgeMinimumJoursPurge, equals(kMaxPronosticsAgeJours),
          reason: 'la purge IMPORTE la règle D8 au lieu de la recopier — une '
              'seconde valeur écrite en dur pourrait diverger');

      // (c) Le code se SERT de la borne (elle n'est pas décorative) : la purge
      //     mémoire des sans-résultat compare bien à `_maxPronosticsAge`.
      final String code = _sansCommentaires(
          File('lib/services/ia_memory_service.dart').readAsStringSync());
      expect(code.contains('static const _maxPronostics   = 600;'), isTrue,
          reason: 'la déclaration du plafond est du CODE');
      expect(code.contains('static const _maxPronosticsAge = 90;'), isTrue,
          reason: 'la déclaration de l\'âge est du CODE');
      expect(
          RegExp(r'Duration\(days:\s*_maxPronosticsAge\)')
              .hasMatch(code),
          isTrue,
          reason: 'la borne d\'âge est réellement utilisée dans une Duration : '
              'elle n\'est pas un simple champ');
      expect(RegExp(r'_maxPronostics\b(?!\w)').hasMatch(code), isTrue,
          reason: 'le plafond est référencé par le code');
    });

    // ─────────────────────────────────────────────────────────────────────
    //  P.3 — Σ des 19 poids BRUTS = 1,26 ; Σ des 19 poids PROJETÉS = 1,00.
    // ─────────────────────────────────────────────────────────────────────
    test('P.3 Σ des 19 poids bruts = 1,26 et Σ des poids projetés = 1,00', () {
      //  Preuve déjà acquise, citée et NON refaite :
      //  `test/e10_somme_poids_bruts_1_26_test.dart` (commit 87b0fb9, 14 verts).
      //  Elle est ici RÉFÉRENCÉE et re-mesurée sur la classe, en une assertion.
      final Map<String, double> defauts = IaPoidsAdaptatifs.defauts;
      expect(defauts.length, equals(19),
          reason: 'la table d\'usine porte EXACTEMENT les 19 critères');
      final double sommeBrute =
          defauts.values.fold<double>(0.0, (double a, double b) => a + b);
      // ignore: avoid_print
      print('[NR-15/P.3] Σ poids BRUTS (19) = $sommeBrute');
      expect(sommeBrute, closeTo(1.26, 1e-12),
          reason: 'protection §9 : la somme des 19 poids BRUTS reste 1,26 — '
              'elle n\'est jamais ramenée à 1,00 en place');

      //  Le projeté, lui, somme à 1,00 : les deux ne se confondent pas.
      //  ⚠️ C'est `effectif()` (clamp/projection appliqué) et NON `defaut()`,
      //     qui rend la table BRUTE (1,26) — la distinction est le cœur de la
      //     protection : une seule des deux tables est écrite dans les poids.
      final IaPoidsAdaptatifs projete = IaPoidsAdaptatifs.effectif();
      final double sommeProjetee = IaPoidsAdaptatifs.kClesOrdonnees
          .map((String c) => projete.getPoids(c))
          .fold<double>(0.0, (double a, double b) => a + b);
      // ignore: avoid_print
      print('[NR-15/P.3] Σ poids EFFECTIFS (19) = $sommeProjetee');
      expect(sommeProjetee, closeTo(1.0, 1e-12),
          reason: 'la table EFFECTIVE somme à 1,00 — distincte de la table brute');

      //  Témoin de non-vacuité : les deux sommes ne sont pas interchangeables.
      expect((sommeBrute - sommeProjetee).abs(), greaterThan(0.2),
          reason: 'TÉMOIN : 1,26 et 1,00 sont deux valeurs distinctes — les '
              'deux assertions ne peuvent pas se confondre');
    });

    // ─────────────────────────────────────────────────────────────────────
    //  P.4 — λ = 0 : la constante existe ET le terme est nul par construction.
    // ─────────────────────────────────────────────────────────────────────
    test('P.4 λ = 0 : kLambdaT0 nul, E non calculé, terme Λ nul partout', () {
      expect(kLambdaT0, equals(0.0),
          reason: 'protection §9 : λ = 0 (provisoire, non négociable)');
      expect(kEnergieT0NonCalculee, equals(0.0),
          reason: 'E_i(t) n\'est pas calculé : sa constante vaut 0,0, ce qui '
              'déclare l\'absence de calcul');

      //  Le terme Λ est nul INDÉPENDAMMENT du différentiel : on le mesure sur
      //  une course dont les faits CHANGENT (différentiel non nul, cf. P.5).
      final ZtCourse c = _course();
      final InstantaneT0 inst = IaPronosticEngine.analyserCourseAvecBruts(c,
              instantT0: _t0)
          .instantane!;
      final ResultatControleT0 ctrl = IaPronosticEngine.controlerCourseT0(
        _courseFaitsChanges(),
        inst,
        mode: ModeControleT0.actualisation,
      );
      expect(ctrl.scores, isNotEmpty);
      double dMax = 0.0;
      for (final ScoreControleT0 s in ctrl.scores) {
        expect(s.termeLambda, equals(0.0),
            reason: 'le terme Λ du partant ${s.numero} est NUL (λ = 0)');
        if (s.differentiel.abs() > dMax) dMax = s.differentiel.abs();
      }
      // ignore: avoid_print
      print('[NR-15/P.4] différentiel max (faits changés) = $dMax, '
          'termeLambda nul pour ${ctrl.scores.length} partants');
      expect(dMax, greaterThan(1e-6),
          reason: 'TÉMOIN : le différentiel n\'est PAS nul ici — donc « Λ = 0 » '
              'ne peut pas être la simple conséquence d\'un différentiel nul');
    });

    // ─────────────────────────────────────────────────────────────────────
    //  P.5 — β = 1 : le différentiel est appliqué INTÉGRALEMENT.
    //
    //  Complément indispensable de Y.4 (E10-L2-07), qui mesure le cas où le
    //  différentiel est NUL. Ici il est NON NUL : c'est la seule façon de
    //  démontrer qu'aucun coefficient d'amortissement n'est appliqué.
    // ─────────────────────────────────────────────────────────────────────
    test('P.5 β = 1 : variation NON NULLE de C reproduite intégralement dans S',
        () {
      //  Production réelle : `controlerCourseT0` est appelé par
      //  `persistance_actualisation_t0.dart:869` pour produire l'état B.
      expect(
          _sansCommentaires(
                  File('lib/services/persistance_actualisation_t0.dart')
                      .readAsStringSync())
              .contains('IaPronosticEngine.controlerCourseT0('),
          isTrue,
          reason: 'le calcul mesuré est bien CELUI DE PRODUCTION');

      final ZtCourse c = _course();
      final InstantaneT0 inst =
          IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0)
              .instantane!;
      final ResultatControleT0 ctrl = IaPronosticEngine.controlerCourseT0(
        _courseFaitsChanges(),
        inst,
        mode: ModeControleT0.actualisation,
      );
      expect(ctrl.scores, isNotEmpty);

      int nbVarie = 0;
      double dMax = 0.0;
      for (final ScoreControleT0 s in ctrl.scores) {
        //  Identité de la formule S = B + (C − B) + λ·E, λ·E = 0.
        expect((s.scoreS - (s.brutT0 + s.differentiel)).abs(),
            lessThanOrEqualTo(1e-12),
            reason: 'S doit valoir B + (C − B) : le partant ${s.numero}');
        //  ⚠️ L'ASSERTION DÉCISIVE : S ÉGALE C, sans amortissement.
        //     Si un coefficient β ≠ 1 existait, S − B vaudrait β·(C − B)
        //     et NON (C − B) : l'écart serait de l'ordre de |C − B| · |1 − β|.
        expect((s.scoreS - s.brutT).abs(), lessThanOrEqualTo(1e-12),
            reason: 'β = 1 : la variation de C est reproduite INTÉGRALEMENT '
                'dans S pour le partant ${s.numero} (S=${s.scoreS}, '
                'C=${s.brutT}) — aucun amortissement');
        if (s.differentiel.abs() > 1e-9) nbVarie++;
        if (s.differentiel.abs() > dMax) dMax = s.differentiel.abs();
      }
      // ignore: avoid_print
      print('[NR-15/P.5] partants à différentiel non nul = $nbVarie '
          '· différentiel max = $dMax');

      //  TÉMOIN DE NON-VACUITÉ, SANS LEQUEL « S = C » NE PROUVERAIT RIEN :
      //  il faut qu'au moins un partant (mesuré : 9 sur 9) ait bougé.
      expect(nbVarie, greaterThan(0),
          reason: 'TÉMOIN : au moins un partant a un différentiel NON NUL — '
              'sans quoi « S = C » serait la tautologie d\'un différentiel '
              'toujours nul (c\'est Y.4, cas dégénéré)');
      expect(dMax, greaterThan(1e-6),
          reason: 'TÉMOIN : l\'amplitude du mouvement est mesurable ($dMax)');
    });

    // ─────────────────────────────────────────────────────────────────────
    //  P.6 — les 18 coefficients externes restent NON ACTIVÉS.
    // ─────────────────────────────────────────────────────────────────────
    test('P.6 aucun coefficient externe n\'entre dans S (Λ nul sur 9/9)', () {
      final ZtCourse c = _course();
      final InstantaneT0 inst =
          IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0)
              .instantane!;

      //  Les DEUX modes du contrôle, sur les faits changés.
      for (final ModeControleT0 mode in <ModeControleT0>[
        ModeControleT0.rejeu,
        ModeControleT0.actualisation,
      ]) {
        final ResultatControleT0 ctrl = IaPronosticEngine.controlerCourseT0(
          mode == ModeControleT0.rejeu ? c : _courseFaitsChanges(),
          inst,
          mode: mode,
        );
        expect(ctrl.scores, isNotEmpty);
        for (final ScoreControleT0 s in ctrl.scores) {
          expect(s.termeLambda, equals(0.0),
              reason: 'mode $mode : Λ = 0 pour ${s.numero} ⇒ aucune '
                  'contribution externe à S');
        }
      }

      //  Et la structure le confirme : le terme Λ est le PRODUIT des deux
      //  constantes nulles, il n'existe aucun autre chemin pour E_i(t).
      final String code = _sansCommentaires(
          File('lib/services/ia_pronostic_engine.dart').readAsStringSync());
      expect(
          code.contains('kLambdaT0 * kEnergieT0NonCalculee'), isTrue,
          reason: 'le terme Λ est le produit λ · E, et rien d\'autre');
      expect(_compter(code, 'termeLambda ='), lessThanOrEqualTo(1),
          reason: 'un seul calcul du terme Λ dans tout le moteur');
    });
  });
}
