// ═══════════════════════════════════════════════════════════════════════════
//  É10 — OBLIGATION §E n° 3 / E10-L2-07
//
//  « RÉUTILISATION DU MOTEUR HISTORIQUE »
//  Énoncé du registre (l. 903) : « aucune contre-épreuve n'établit que le
//  moteur d'actualisation appelle bien le MOTEUR HISTORIQUE plutôt qu'un
//  chemin parallèle ».
//  Obligation résiduelle : « une contre-épreuve d'identité de sortie entre le
//  moteur historique et le moteur d'actualisation sur la même entrée ».
//
//  ── LES DEUX MOTEURS, NOMMÉS ──────────────────────────────────────────────
//
//   • MOTEUR HISTORIQUE   : `IaPronosticEngine.analyserCourse(course)`
//     — c'est le chemin de production qui produit les scores affichés
//     (`scoreIA`, `rang`).
//   • MOTEUR D'ACTUALISATION : `IaPronosticEngine.controlerCourseT0(
//     course, instantane, mode: ModeControleT0.actualisation)`
//     — c'est ce que `PersistanceActualisationT0` appelle pour produire
//     l'état B (`persistance_actualisation_t0.dart:872`).
//
//  ── CE QUI EXISTE DÉJÀ, RÉUTILISÉ ─────────────────────────────────────────
//
//  `l2_e5_controle_test.dart` (T4, T5, T6, T7) mesure que le contrôle
//  n'utilise QUE les paramètres figés. `l2_e5_mouvcote_test.dart` mesure le
//  critère R. `e10_formule_s_equivalence_test.dart` mesure S ≟ C.
//  AUCUN de ces fichiers ne compare la SORTIE des deux moteurs sur la MÊME
//  entrée. C'est précisément le manque que ce fichier comble.
//
//  ── CE QUE CE FICHIER MESURE, ET RIEN DE PLUS ────────────────────────────
//
//   Y.1  IDENTITÉ : sur la MÊME course et les MÊMES paramètres, le score
//        normalisé et le rang rendus par les deux moteurs sont IDENTIQUES,
//        partant par partant, et le classement est le même.
//   Y.2  CONTRE-ÉPREUVE (anti-tautologie) : après un apprentissage RÉEL, les
//        deux moteurs DIVERGENT — mais le contrôle reste identique à
//        `analyserCourse` appelé avec les paramètres FIGÉS. L'identité de
//        Y.1 n'est donc pas « les deux appellent la même chose », c'est
//        « le contrôle appelle le moteur historique avec SES paramètres ».
//   Y.3  PARTAGE DES CŒURS (structurel) : les formules ne sont PAS
//        réimplémentées — une seule implémentation de la normalisation dans
//        tout `lib/`, une seule déclaration de `_calculerScoreBrutEtCriteres`
//        et de `_appliquerNormalisation`.
//   Y.4  Le différentiel est EXACTEMENT nul sur entrée identique, et
//        `S = B + (C − B)` redonne C à 1e-12 (λ = 0, β = 1).
//
//  Aucun critère, aucun poids, aucune formule, aucun seuil n'est modifié.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/elo_service.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/services/instantane_t0.dart';

/// Horloge FIGÉE de T₀ — jamais `DateTime.now()` (reproductibilité).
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

ZtCourse _course({int nbPartants = 9, int numCourse = 3}) => ZtCourse(
      numCourse: numCourse,
      anchor: 'R1C$numCourse',
      nom: 'PRIX_L2_07',
      heure: '14:15',
      distance: '2700',
      prix: '50000',
      type: 'Trot Attelé',
      piste: 'Sable',
      categorie: 'D',
      isQuinte: true,
      pronosticZt: const [1, 2, 3, 4, 5],
      partants: List.generate(nbPartants, (i) => _p(i + 1)),
      dateStr: '22112026',
    );

/// Capture T₀ produite par le MOTEUR sur [c] (une seule passe).
InstantaneT0 _instantaneDe(ZtCourse c) {
  final CaptureT0 cap = IaPronosticEngine.analyserCourseAvecBruts(c,
      instantT0: _t0);
  expect(cap.capturee, isTrue,
      reason: 'précondition : la course de référence est identifiable');
  return cap.instantane!;
}

/// Sortie du MOTEUR HISTORIQUE : `numero -> scoreIA`.
Map<String, double> _scoresHistoriques(
  ZtCourse c, {
  IaPoidsAdaptatifs? poidsOverride,
}) {
  final List<ZtPartant> partants =
      IaPronosticEngine.analyserCourse(c, poidsOverride: poidsOverride);
  return <String, double>{
    for (final ZtPartant p in partants) p.numero: p.scoreIA,
  };
}

/// Rangs du MOTEUR HISTORIQUE : `numero -> rang`.
Map<String, int> _rangsHistoriques(
  ZtCourse c, {
  IaPoidsAdaptatifs? poidsOverride,
}) {
  final List<ZtPartant> partants =
      IaPronosticEngine.analyserCourse(c, poidsOverride: poidsOverride);
  return <String, int>{
    for (final ZtPartant p in partants) p.numero: p.rang,
  };
}

/// Sortie du MOTEUR D'ACTUALISATION : `numero -> scoreNormalise`.
Map<String, double> _scoresActualisation(ResultatControleT0 r) =>
    <String, double>{
      for (final ScoreControleT0 s in r.scores) s.numero: s.scoreNormalise,
    };

Map<String, int> _rangsActualisation(ResultatControleT0 r) =>
    <String, int>{
      for (final ScoreControleT0 s in r.scores) s.numero: s.rang,
    };

double _ecartMax(Map<String, double> a, Map<String, double> b) {
  expect(a.keys.toSet(), equals(b.keys.toSet()),
      reason: 'les deux moteurs doivent porter sur le MÊME champ de partants');
  double max = 0.0;
  for (final String n in a.keys) {
    final double d = (a[n]! - b[n]!).abs();
    if (d > max) max = d;
  }
  return max;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    EloService.instance.viderMemoirePourResetComplet();
    // Aucun mouvement de cote : le critère R vaut la valeur neutre 50.0 des
    // DEUX côtés (production hors fenêtre, contrôle `indetermine`), ce qui
    // rend la comparaison indépendante de l'horloge de la machine.
    await IaMemoryService.init();
  });

  tearDown(() {
    EloService.instance.viderMemoirePourResetComplet();
  });

  // ═════════════════════════════════════════════════════════════════════════
  group('Y — E10-L2-07 : identité de sortie historique ↔ actualisation', () {
    test('Y.1 la MÊME entrée donne la MÊME sortie des deux moteurs', () {
      final ZtCourse c = _course();
      final InstantaneT0 inst = _instantaneDe(c);

      final Map<String, double> histo = _scoresHistoriques(c);
      final Map<String, int> rangsHisto = _rangsHistoriques(c);

      final ResultatControleT0 ctrl = IaPronosticEngine.controlerCourseT0(
        c,
        inst,
        mode: ModeControleT0.actualisation,
      );
      final Map<String, double> act = _scoresActualisation(ctrl);
      final Map<String, int> rangsAct = _rangsActualisation(ctrl);

      // Témoin : le champ comparé est bien celui attendu, et non un champ vide.
      expect(histo.length, 9, reason: 'témoin : 9 partants analysés');
      expect(ctrl.nombrePartants, 9,
          reason: 'témoin : 9 partants contrôlés');
      expect(ctrl.motif, isNull,
          reason: 'témoin : le contrôle a bien normalisé (aucun motif de '
              'sortie)');

      // ── IDENTITÉ ────────────────────────────────────────────────────────
      // Tolérance : 1e-12, celle de l'identité M1/M2/M3 déjà en vigueur
      // (`MesureM1M2M3.kToleranceIdentite`) — bien plus stricte que la
      // tolérance de rejeu 1e-9. L'arithmétique des deux moteurs est la même
      // (mêmes fonctions), l'écart doit être de l'ordre du bit.
      final double ecart = _ecartMax(histo, act);
      // ignore: avoid_print
      print('Y.1 ecart max |scoreIA - scoreNormalise| = $ecart');

      for (final String n in histo.keys) {
        expect((histo[n]! - act[n]!).abs(), lessThanOrEqualTo(1e-12),
            reason: 'IDENTITÉ : le moteur d\'actualisation doit rendre, pour '
                'le partant $n, le score du moteur historique '
                '(historique=${histo[n]}, actualisation=${act[n]})');
        expect(rangsAct[n], equals(rangsHisto[n]),
            reason: 'IDENTITÉ : le rang du partant $n doit être le même');
      }

      // Le classement complet, du rang 1 au dernier.
      final List<String> classementHisto =
          (histo.keys.toList()..sort((a, b) {
            final int c0 = histo[b]!.compareTo(histo[a]!);
            if (c0 != 0) return c0;
            return int.parse(a).compareTo(int.parse(b));
          }));
      expect(ctrl.classement, equals(classementHisto),
          reason: 'IDENTITÉ : le classement rendu par les deux moteurs doit '
              'être identique');
    });

    test('Y.2 CONTRE-ÉPREUVE : après un apprentissage réel, identité avec les '
        'paramètres FIGÉS, divergence avec les paramètres courants', () async {
      final ZtCourse c = _course();
      final InstantaneT0 inst = _instantaneDe(c);
      final IaPoidsAdaptatifs figes =
          IaPoidsAdaptatifs.fromJson(
              Map<String, dynamic>.from(inst.parametres.poidsComplets));

      final ResultatControleT0 ctrl = IaPronosticEngine.controlerCourseT0(
        c,
        inst,
        mode: ModeControleT0.actualisation,
      );

      // ── ① Avant apprentissage : identité (rappel de Y.1) ────────────────
      final Map<String, double> histoFigesAvant =
          _scoresHistoriques(c, poidsOverride: figes);
      expect(
          _ecartMax(histoFigesAvant, _scoresActualisation(ctrl)),
          lessThanOrEqualTo(1e-12),
          reason: 'précondition de Y.2 : identité AVANT apprentissage');

      // ── ② Apprentissage RÉEL par les points d'entrée de PRODUCTION ────────
      //
      //    ⚠️ MESURE QUI A CORRIGÉ MON PROPRE TEST (ne pas refaire).
      //    Mon premier jet n'enregistrait qu'UNE course puis constatait que
      //    les poids avaient bougé. MESURÉ : `nbMisesAJour = 0`, aucune
      //    divergence. Cause réelle, lue dans la production :
      //      `_apprendreParGradient` (ia_memory_service.dart:4371) sort par
      //      `await _apprendreReglesBase(...)` dès que `nbAvecResultat < 10`
      //      — « < 10 courses → poids figés ».
      //    C'est le comportement historique et protégé, pas un défaut : le
      //    harnais doit fournir un VOLUME REPRÉSENTATIF (≥ 10 courses avec
      //    résultat) pour que l'apprentissage soit effectif. Montage identique
      //    à celui déjà validé dans `l2_e5_controle_test.dart` T2/T3.
      final int nbMisesAJourAvant = IaMemoryService.instance.poids.nbMisesAJour;
      final int nbPronosticsAvant =
          IaMemoryService.instance.pronostics.length;

      for (var i = 1; i <= 12; i++) {
        final ZtCourse cI = _course(numCourse: i);
        final String kI = 'R1C${i}_22112026';
        await IaMemoryService.instance.enregistrerPronostic(
          courseKey: kI,
          course: cI,
          partantsClasses: IaPronosticEngine.analyserCourse(cI),
          scoresCriteresMap: IaPronosticEngine.extraireScoresCriteres(cI),
          confiancePredite: 62.0,
          typePariConseille: 'Simple Gagnant',
        );
        await IaMemoryService.instance.enregistrerResultat(
          courseKey: kI,
          arriveeReelle: const [1, 2, 3, 4, 5],
        );
      }

      // Témoin ① : les pronostics ont bien été enregistrés (sinon
      // `enregistrerResultat` n'a rien à résoudre et l'apprentissage n'a lieu).
      expect(IaMemoryService.instance.pronostics.length,
          greaterThan(nbPronosticsAvant),
          reason: 'TÉMOIN : les 12 pronostics doivent être réellement '
              'enregistrés');

      // Témoin ② : l'apprentissage a RÉELLEMENT bougé les poids. Sans cette
      // mesure, la divergence ci-dessous ne prouverait rien.
      expect(IaMemoryService.instance.poids.nbMisesAJour,
          greaterThan(nbMisesAJourAvant),
          reason: 'TÉMOIN : `nbMisesAJour` doit avoir augmenté depuis l\'état '
              'initial (AVANT=$nbMisesAJourAvant, '
              'APRÈS=${IaMemoryService.instance.poids.nbMisesAJour}). Sinon la '
              'divergence ci-dessous serait inerte.');

      final Map<String, double> courantsApres =
          _scoresHistoriques(c); // paramètres COURANTS, post-apprentissage
      final Map<String, double> figesApres =
          _scoresHistoriques(c, poidsOverride: figes);

      // Témoin ③ : le gel est un gel — avec les paramètres FIGÉS, la sortie ne
      // bouge pas d'un bit.
      expect(_ecartMax(histoFigesAvant, figesApres), lessThanOrEqualTo(1e-12),
          reason: 'TÉMOIN : avec les paramètres FIGÉS, la sortie ne bouge pas '
              '(sinon le gel n\'est pas un gel)');

      // Témoin ④ : la sortie AVEC les paramètres courants, elle, a bougé.
      expect(_ecartMax(courantsApres, figesApres), greaterThan(1e-9),
          reason: 'TÉMOIN : les paramètres courants et figés doivent produire '
              'des scores différents après apprentissage, sinon la '
              'contre-épreuve ne mesure rien');

      // ── ③ CONTRE-ÉPREUVE (obligatoire, non conditionnelle) ───────────────
      // Les poids courants ont réellement changé ⇒ `analyserCourse` SANS
      // override DOIT diverger du contrôle. Si le contrôle appelait le chemin
      // courant, l'« identité » de Y.1 ne serait qu'une tautologie.
      final double divergence =
          _ecartMax(courantsApres, _scoresActualisation(ctrl));
      // ignore: avoid_print
      print('Y.2 divergence apres apprentissage = $divergence '
          '(nbMisesAJour: $nbMisesAJourAvant -> '
          '${IaMemoryService.instance.poids.nbMisesAJour})');
      expect(divergence, greaterThan(1e-9),
          reason: 'CONTRE-ÉPREUVE : le contrôle NE DOIT PAS suivre les '
              'paramètres courants. Écart mesuré = $divergence');

      // Et malgré cette divergence, l'identité avec les paramètres FIGÉS tient
      // toujours : c'est elle qui prouve que le contrôle appelle le moteur
      // historique AVEC SES PROPRES PARAMÈTRES, et non un chemin parallèle.
      expect(_ecartMax(figesApres, _scoresActualisation(ctrl)),
          lessThanOrEqualTo(1e-12),
          reason: 'après apprentissage, le contrôle reste identique à '
              '`analyserCourse(poidsOverride: FIGÉS)`');
    });

    test('Y.3 PARTAGE DES CŒURS : une seule implémentation, dans tout lib/', () {
      final File f =
          File('lib/services/ia_pronostic_engine.dart');
      expect(f.existsSync(), isTrue,
          reason: 'le moteur est dans lib/services/ia_pronostic_engine.dart');
      final String src = f.readAsStringSync();

      // ── Une seule déclaration de la fonction de score ───────────────────
      expect(
          RegExp(r'static\s+\(double,\s*ScoresCriteres\)\s+_calculerScoreBrutEtCriteres')
              .allMatches(src)
              .length,
          equals(1),
          reason: 'UN SEUL `_calculerScoreBrutEtCriteres` : c\'est LUI que les '
              'deux moteurs appellent');

      // ── Une seule déclaration du cœur de normalisation ───────────────────
      expect(
          RegExp(r'static\s+bool\s+_appliquerNormalisation').allMatches(src).length,
          equals(1),
          reason: 'UN SEUL `_appliquerNormalisation` (cœur unique)');

      // ── Le contrôle appelle bien ces deux cœurs ──────────────────────────
      final int debutCtrl = src.indexOf('static ResultatControleT0 controlerCourseT0');
      expect(debutCtrl, greaterThan(0),
          reason: 'la méthode `controlerCourseT0` existe');
      final String corpsCtrl =
          src.substring(debutCtrl, src.indexOf('static void _normaliserScores'));
      expect(corpsCtrl.contains('_calculerScoreBrutEtCriteres'), isTrue,
          reason: 'le moteur d\'actualisation appelle la MÊME fonction de score '
              'que le moteur historique');
      expect(corpsCtrl.contains('_appliquerNormalisation'), isTrue,
          reason: 'le moteur d\'actualisation applique la MÊME normalisation');

      // ── Aucune formule de normalisation recopiée ailleurs dans lib/ ──────
      // La ligne qui porte la formule doit exister exactement UNE fois dans
      // tout `lib/`. Si un chemin parallèle avait recopié la formule, il y en
      // aurait deux.
      int occurrences = 0;
      final Directory lib = Directory('lib');
      for (final FileSystemEntity e in lib.listSync(recursive: true)) {
        if (e is! File || !e.path.endsWith('.dart')) continue;
        final String s = e.readAsStringSync();
        occurrences +=
            RegExp(r'norme\s*\*\s*ratioNorme\s*\+\s*brut\s*\*\s*ratioBrut')
                .allMatches(s)
                .length;
      }
      // ignore: avoid_print
      print('Y.3 occurrences de la formule de normalisation dans lib/ : '
          '$occurrences');
      expect(occurrences, equals(1),
          reason: 'la formule de normalisation ne doit exister qu\'UNE fois '
              'dans lib/ — un chemin parallèle l\'aurait recopiée');
    });

    test('Y.4 sur entrée identique, différentiel nul et S = B + (C−B) = C', () {
      final ZtCourse c = _course();
      final InstantaneT0 inst = _instantaneDe(c);
      final ResultatControleT0 ctrl = IaPronosticEngine.controlerCourseT0(
        c,
        inst,
        mode: ModeControleT0.actualisation,
      );

      expect(ctrl.scores, isNotEmpty);
      for (final ScoreControleT0 s in ctrl.scores) {
        expect(s.differentiel, equals(0.0),
            reason: 'entrée identique ⇒ C_i(t) = B_i ⇒ différentiel NUL pour '
                'le partant ${s.numero}');
        expect(s.termeLambda, equals(0.0),
            reason: 'λ = 0 : terme Λ nul (protection non rouverte)');
        expect((s.scoreS - s.brutT).abs(), lessThanOrEqualTo(1e-12),
            reason: 'S = C à 1e-12 (β = 1, λ = 0)');
      }

      // Témoin : le différentiel nul N'EST PAS trivial si on change les faits.
      // On le mesure pour que « 0,0 » ait un sens.
      final ZtCourse autre = ZtCourse(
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
          for (var i = 1; i <= 9; i++)
            _p(i, cote: '${2.5 + i * 1.37}'),
        ],
        dateStr: c.dateStr,
      );
      final ResultatControleT0 ctrlAutre = IaPronosticEngine.controlerCourseT0(
        autre,
        inst,
        mode: ModeControleT0.actualisation,
      );
      double dMax = 0.0;
      for (final ScoreControleT0 s in ctrlAutre.scores) {
        if (s.differentiel.abs() > dMax) dMax = s.differentiel.abs();
      }
      // ignore: avoid_print
      print('Y.4 differentiel max quand les cotes changent = $dMax');
      expect(dMax, greaterThan(1e-6),
          reason: 'TÉMOIN : le différentiel n\'est pas nul par construction — '
              'il devient non nul dès que les faits changent');
    });
  });
}
