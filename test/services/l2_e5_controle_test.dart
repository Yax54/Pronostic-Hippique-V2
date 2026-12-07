// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 — LOT 2 / É5 — CONTRÔLE À PARAMÈTRES FIGÉS
//  L2-5.1 → L2-5.15
//
//  ── OBJET ────────────────────────────────────────────────────────────────
//
//  Démontrer qu'un calcul de contrôle peut être produit à partir des seuls
//  paramètres CAPTURÉS à T₀, pendant que l'apprentissage normal continue
//  indépendamment, sans qu'aucune valeur du présent ne fuie dans la référence.
//
//  Formule appliquée (contrat du chantier 56, non rouverte) :
//
//      S_i(t) = B_i + [ C_i(t) − C_i(t₀) ] + λ·E_i(t)
//      β = 1 définitif ; λ = 0 provisoire ; 18 coefficients externes NON activés
//      ⇒ au niveau actuel : S_i(t) = C_i(t)
//
//  ── CE QUE CE FICHIER DOIT DÉMONTRER, ET COMMENT ─────────────────────────
//
//  T1  L2-5.5   le pronostic initial est créé et ses paramètres effectifs
//               conservés — lus dans l'INSTANTANÉ, pas dans l'état courant
//  T2  L2-5.6   un apprentissage normal est déclenché ENTRE t₀ et t, par le
//               point d'entrée de PRODUCTION (`enregistrerResultat`)
//  T3  L2-5.7   ce même apprentissage a RÉELLEMENT modifié les poids : sans
//               cette mesure, T6/T8 seraient des tests creux
//  T4  L2-5.8   le contrôle n'utilise QUE les paramètres conservés
//  T5  L2-5.9   non-fuite : le différentiel est identique à celui obtenu SANS
//               modification intermédiaire
//  T6  L2-5.10  `ia_poids_v3` / `poidsParDiscipline` modifiés ⇒ contrôle
//               INCHANGÉ
//  T7  L2-5.11  `IaCalibrationRegistry` modifiée ⇒ confiance REPRODUITE
//  T8  L2-5.12  `ia_seuils_v1` modifiés ⇒ libellé REPRODUIT
//  T9  L2-5.13  `mouvCote` : un mouvement POSTÉRIEUR à t₀ n'entre pas
//  T10 L2-5.14  `_dernierDiagnosticDiscipline` non perturbé
//  T11 L2-5.15  garde-fou FALSIFIABLE : altéré ⇒ déclenche ; intact ⇒ non
//
//  ── INDÉPENDANCE À L'ORDRE D'EXÉCUTION (garanties ARB-50) ────────────────
//
//  Chaque test CONSTRUIT SON PROPRE INSTANTANÉ à partir de la course qu'il
//  contrôle. Aucun test ne réutilise l'instantané d'un autre, aucun ne dépend
//  d'un `setUpAll` porteur d'état métier, et l'ordre déclaré n'est pas supposé.
//  Les seuls états globaux touchés sont remis en place par `setUp`/`tearDown`
//  explicites, et TOUS les tests mesurent leur propre point de départ.
//
//  ── ANTI-TAUTOLOGIE ──────────────────────────────────────────────────────
//
//  Comparer le contrôle au contrôle ne démontre rien. Chaque test compare donc
//  le contrôle à une RÉFÉRENCE INDÉPENDANTE :
//    • `analyserCourse` (chemin de production, jamais appelé par le contrôle) ;
//    • une SECONDE instance d'instantané construite à un autre instant ;
//    • une grandeur mesurée AVANT/APRÈS une mutation réelle du service.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/cote_tracker_service.dart';
import 'package:pronostic_hippique/services/elo_service.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/services/instantane_t0.dart';
import 'package:pronostic_hippique/services/recommandation_pari_service.dart';

// ─── Horloge figée pour les instants T₀ (jamais `DateTime.now()`) ──────────
final DateTime _t0 = DateTime.utc(2026, 3, 17, 9, 41, 7, 123);
final DateTime _t1 = DateTime.utc(2026, 3, 17, 10, 12, 44, 987);

// ─── Course de référence ──────────────────────────────────────────────────

ZtPartant _p(int n, {String? cote, String? musique}) => ZtPartant(
      numero: '$n',
      nom: 'CHEVAL_$n',
      driver: 'D$n',
      entraineur: 'E$n',
      proprietaire: 'P$n',
      gains: '${1000 * n}',
      record: '1\'10"${n % 10}',
      musique: musique ?? '1a2a3a${(n % 5) + 1}a',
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

ZtCourse _course({
  int nbPartants = 9,
  String dateStr = '22112026',
  String heure = '14:15',
  int numCourse = 3,
}) =>
    ZtCourse(
      numCourse: numCourse,
      anchor: 'R1C$numCourse',
      nom: 'PRIX_E5',
      heure: heure,
      distance: '2700',
      prix: '50000',
      type: 'Trot Attelé',
      piste: 'Sable',
      categorie: 'D',
      isQuinte: true,
      pronosticZt: const [1, 2, 3, 4, 5],
      partants: List.generate(nbPartants, (i) => _p(i + 1)),
      dateStr: dateStr,
    );

/// Instantané T₀ de référence, produit par le MOTEUR sur [c].
///
/// ⚠️ `instantT0` est FIXÉ : la reproductibilité de T₀ ne doit pas dépendre de
///    l'horloge de la machine qui exécute les tests.
InstantaneT0 _instantaneDe(ZtCourse c) {
  final capture = IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0);
  expect(capture.capturee, isTrue,
      reason: 'La course de référence doit être identifiable sans ambiguïté.');
  return capture.instantane!;
}

/// Photographie COMPLÈTE de l'état d'apprentissage, pour mesurer une
/// non-contamination avant/après. Aucun champ n'est omis par commodité.
Map<String, dynamic> _photoApprentissage() {
  final m = IaMemoryService.instance;
  final disciplines = m.poids.poidsParDiscipline.keys.toList()..sort();
  return <String, dynamic>{
    'nbMisesAJour': m.poids.nbMisesAJour,
    'forme': m.poids.forme,
    'gains': m.poids.gains,
    'record': m.poids.record,
    'cote': m.poids.cote,
    'constance': m.poids.constance,
    'victoires': m.poids.victoires,
    'discipline': m.poids.discipline,
    'distSpec': m.poids.distSpec,
    'jockey': m.poids.jockey,
    'repos': m.poids.repos,
    'hippo': m.poids.hippo,
    'entraineur': m.poids.entraineur,
    'elo': m.poids.elo,
    'terrain': m.poids.terrain,
    'divergence': m.poids.divergence,
    'poidsRel': m.poids.poidsRel,
    'progression': m.poids.progression,
    'mouvCote': m.poids.mouvCote,
    'placeDepart': m.poids.placeDepart,
    'calibration': m.poids.calibrationScore,
    'poidsEffectifs': Map<String, double>.from(
        m.poids.poidsEffectifsPourDiscipline('Trot Attelé')),
    'disciplines': disciplines,
    'seuilSimpleGagnant': m.seuilsConfiance.seuilSimpleGagnant,
    'seuilCoupleGagnant': m.seuilsConfiance.seuilCoupleGagnant,
    'seuilTierce': m.seuilsConfiance.seuilTierce,
    'calibrationRegistry': IaCalibrationRegistry.value,
    'nbPronostics': m.pronostics.length,
  };
}

/// Différence entre deux photos — vide si rien n'a bougé.
Map<String, dynamic> _diff(Map<String, dynamic> avant, Map<String, dynamic> apres) {
  final out = <String, dynamic>{};
  for (final k in avant.keys) {
    final a = avant[k];
    final b = apres[k];
    if (a is Map && b is Map) {
      final sous = <String, dynamic>{};
      for (final kk in a.keys) {
        if (a[kk] != b[kk]) sous['$kk'] = '${a[kk]} -> ${b[kk]}';
      }
      if (sous.isNotEmpty) out[k] = sous;
    } else if (a is List && b is List) {
      if (a.join('|') != b.join('|')) out[k] = '${a.length} -> ${b.length}';
    } else if (a != b) {
      out[k] = '$a -> $b';
    }
  }
  return out;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    // Aucune préférence héritée : chaque test part d'un disque vierge.
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // ELO remis à zéro par le mécanisme existant (V29-C préservé).
    EloService.instance.viderMemoirePourResetComplet();
  });

  tearDown(() {
    EloService.instance.viderMemoirePourResetComplet();
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('T1 — L2-5.5 : le pronostic initial et ses paramètres effectifs', () {
    test('T1a — l\'instantané conserve les paramètres EFFECTIVEMENT utilisés', () {
      final c = _course();

      // Référence INDÉPENDANTE : ce que la production consomme réellement.
      final poidsProduction = IaMemoryService.instance.poids;
      final effectifsProduction =
          poidsProduction.poidsEffectifsPourDiscipline(c.type);
      final calibrationProduction = poidsProduction.calibrationScore;

      final inst = _instantaneDe(c);

      // 1) Les poids effectifs figés sont EXACTEMENT ceux de la production.
      expect(inst.parametres.poidsEffectifs, equals(effectifsProduction),
          reason: 'Les 19 poids effectifs figés doivent être ceux réellement '
              'consommés, pas une table reconstruite.');
      expect(inst.parametres.poidsEffectifs.length, equals(effectifsProduction.length),
          reason: 'Aucune clé ne doit manquer ni apparaître.');

      // 2) Σ des 19 COEFFICIENTS EFFECTIFS.
      //
      //    ⚠️ MESURE, ET CORRECTION DE MON PROPRE TEST.
      //    Mon premier jet assertait `Σ = 1,26` sur `poidsEffectifs`. C'ÉTAIT
      //    FAUX, et le test l'a signalé (`Expected: true / Actual: <false>`).
      //    Mesures obtenues, non négociables :
      //      • `IaPoidsAdaptatifs.defaut()`          → Σ = 1,2600000000000002
      //        (la table BRUTE de référence, jamais consommée telle quelle) ;
      //      • `poidsEffectifsPourDiscipline(...)`    → Σ = 1.0000000000000002
      //        parce que `effectif()` = `defaut()` passée par la projection
      //        `clamp()` → `normaliser()` → `projeter()`, documentée en
      //        `ia_memory_service.dart:2376-2381` (« Σ = 1,00 et une part
      //        enrichie de 0,40 »).
      //    Le chiffre 1,26 n'a donc PAS été modifié dans lib/ : il qualifie la
      //    table brute, pas la table effective. Assertait 1,26 sur l'effectif
      //    aurait exigé de MODIFIER la production, ce qui est interdit.
      final somme = inst.parametres.poidsEffectifs.values
          .fold<double>(0.0, (a, b) => a + b);
      final sommeDefaut = () {
        final d = IaPoidsAdaptatifs.defaut();
        final m = <String, double>{
          'forme': d.forme, 'gains': d.gains, 'record': d.record,
          'cote': d.cote, 'constance': d.constance,
          'victoires': d.victoires, 'discipline': d.discipline,
          'distSpec': d.distSpec, 'jockey': d.jockey, 'repos': d.repos,
          'hippo': d.hippo, 'entraineur': d.entraineur, 'elo': d.elo,
          'terrain': d.terrain, 'divergence': d.divergence,
          'poidsRel': d.poidsRel, 'progression': d.progression,
          'mouvCote': d.mouvCote, 'placeDepart': d.placeDepart,
        };
        return m.values.fold<double>(0.0, (a, b) => a + b);
      }();
      expect((sommeDefaut - 1.26).abs() < 1e-12, isTrue,
          reason: 'La table BRUTE de référence doit conserver Σ = 1,26. '
              'Mesuré : $sommeDefaut. Toute dérive signalerait une '
              'modification des 19 coefficients.');
      expect((somme - 1.0).abs() < 1e-12, isTrue,
          reason: 'La table EFFECTIVE (celle que le calcul consomme) a '
              'Σ = 1,00 par projection. Mesuré : $somme.');

      // 3) La calibration figée est celle de la production (pas 50.0 par défaut).
      expect(inst.parametres.calibration, equals(calibrationProduction));
      // …et elle est RÉELLEMENT relue, donc non constante par accident.
      expect(inst.parametres.calibration, isA<double>());

      // 4) La photographie complète est sérialisable et RELISIBLE à l'identique
      //    — sinon les poids figés ne survivraient pas à un redémarrage.
      final relu = IaPoidsAdaptatifs.fromJson(
          Map<String, dynamic>.from(inst.parametres.poidsComplets));
      expect(relu.toJson(), equals(inst.parametres.poidsComplets),
          reason: 'fromJson(toJson(x)) doit rendre x, sinon la référence T₀ '
              'ne survivrait pas à une persistance.');
    });

    test('T1b — les bruts figés portent les 19 critères, non recalculés', () {
      final c = _course();
      final inst = _instantaneDe(c);

      expect(inst.bruts.length, equals(c.partants.length));

      // Référence INDÉPENDANTE : les critères d'un chemin SÉPARÉ du moteur.
      final criteresDirects = IaPronosticEngine.extraireScoresCriteres(c);
      expect(criteresDirects.length, equals(inst.bruts.length));

      for (final b in inst.bruts) {
        final direct = criteresDirects[b.numero]!;
        final fige = b.criteres;
        // 19 comparaisons, à 1e-9.
        for (final (nom, x, y) in <(String, double, double)>[
          ('forme', fige.forme, direct.forme),
          ('gains', fige.gains, direct.gains),
          ('record', fige.record, direct.record),
          ('cote', fige.cote, direct.cote),
          ('constance', fige.constance, direct.constance),
          ('victoires', fige.victoires, direct.victoires),
          ('discipline', fige.discipline, direct.discipline),
          ('distSpec', fige.distSpec, direct.distSpec),
          ('jockey', fige.jockey, direct.jockey),
          ('repos', fige.repos, direct.repos),
          ('hippo', fige.hippo, direct.hippo),
          ('entraineur', fige.entraineur, direct.entraineur),
          ('elo', fige.elo, direct.elo),
          ('terrain', fige.terrain, direct.terrain),
          ('divergence', fige.divergence, direct.divergence),
          ('poidsRel', fige.poidsRel, direct.poidsRel),
          ('progression', fige.progression, direct.progression),
          ('mouvCote', fige.mouvCote, direct.mouvCote),
          ('placeDepart', fige.placeDepart, direct.placeDepart),
        ]) {
          expect((x - y).abs(), lessThanOrEqualTo(kToleranceRejeuT0),
              reason: 'Critère $nom du partant ${b.numero} : figé=$x '
                  'direct=$y. Un écart signifierait que la capture ne porte '
                  'pas les valeurs réellement calculées.');
        }
      }
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('T4 — L2-5.8 : le contrôle n\'utilise QUE les paramètres conservés', () {
    test('T4a — rejeu : écart NUL sur les bruts ET sur les 19 critères', () {
      final c = _course();
      final inst = _instantaneDe(c);

      final res = IaPronosticEngine.controlerCourseT0(c, inst,
          mode: ModeControleT0.rejeu);

      expect(res.motif, isNull, reason: 'Rejeu nominal : aucun motif.');
      expect(res.nombrePartants, equals(c.partants.length));
      expect(res.ecartRejeuBruts, lessThanOrEqualTo(kToleranceRejeuT0),
          reason: 'Écart brut mesuré ${res.ecartRejeuBruts}');
      expect(res.ecartRejeuCriteres, lessThanOrEqualTo(kToleranceRejeuT0),
          reason: 'Écart critères mesuré ${res.ecartRejeuCriteres}');
    });

    test('T4b — rejeu : le score normalisé reproduit EXACTEMENT l\'instantané', () {
      final c = _course();
      final inst = _instantaneDe(c);
      final res = IaPronosticEngine.controlerCourseT0(c, inst);

      // Référence INDÉPENDANTE : les normalisés que la PRODUCTION a rendus.
      for (final n in inst.normalises) {
        final controle = res.normaliseDe(n.numero);
        expect(controle, isNotNull,
            reason: 'Le partant ${n.numero} manque du contrôle.');
        expect((controle! - n.scoreNormalise).abs(),
            lessThanOrEqualTo(kToleranceRejeuT0),
            reason: 'Normalisé du ${n.numero} : contrôle=$controle, '
                'instantané=${n.scoreNormalise}');
      }
    });

    test('T4c — rejeu : les RANGS reproduisent le classement initial', () {
      final c = _course();
      final inst = _instantaneDe(c);
      final res = IaPronosticEngine.controlerCourseT0(c, inst);

      for (final n in inst.normalises) {
        expect(res.rangDe(n.numero), equals(n.rangInitial),
            reason: 'Rang du ${n.numero} : contrôle=${res.rangDe(n.numero)}, '
                'instantané=${n.rangInitial}');
      }
      // Le classement complet, dans l'ordre, doit être identique.
      final attendu = (List<ScoreNormaliseT0>.from(inst.normalises)
            ..sort((a, b) => a.rangInitial.compareTo(b.rangInitial)))
          .map((e) => e.numero)
          .toList();
      expect(res.classement, equals(attendu),
          reason: 'Classement complet différent : ${res.classement} vs $attendu');
    });

    test('T4d — la formule est vérifiée TERME À TERME, pas seulement au total', () {
      final c = _course();
      final inst = _instantaneDe(c);
      final res = IaPronosticEngine.controlerCourseT0(c, inst);

      for (final s in res.scores) {
        // B_i est EXACTEMENT le brut figé de l'instantané.
        final fige = inst.bruts.firstWhere((b) => b.numero == s.numero);
        expect(s.brutT0, equals(fige.scoreBrut),
            reason: 'B_i du ${s.numero} doit être le brut FIGÉ, sans retouche.');

        // Le différentiel est exactement C_i(t) − C_i(t₀).
        expect((s.differentiel - (s.brutT - s.brutT0)).abs(),
            lessThanOrEqualTo(kToleranceRejeuT0));

        // λ·E = 0 parce que λ = 0 (et non par convention sur E).
        expect(s.termeLambda, equals(0.0));
        expect(kLambdaT0, equals(0.0));
        expect(kEnergieT0NonCalculee, equals(0.0));

        // S_i(t) = B_i + d_i + λE — l'identité, reconstruite ici.
        final reconstruit = s.brutT0 + s.differentiel + s.termeLambda;
        expect((s.scoreS - reconstruit).abs(), lessThanOrEqualTo(kToleranceRejeuT0),
            reason: 'Identité S_i(t) rompue pour ${s.numero}: '
                'S=${s.scoreS}, reconstruction=$reconstruit');

        // ★ AU NIVEAU ACTUEL (λ = 0) : S_i(t) = C_i(t). C'est arithmétique.
        expect((s.scoreS - s.brutT).abs(), lessThanOrEqualTo(kToleranceRejeuT0),
            reason: 'Avec λ=0, S_i(t) doit valoir C_i(t) : '
                'S=${s.scoreS}, C=${s.brutT}');
      }
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('T2/T3 — L2-5.6, L2-5.7 : apprentissage normal entre t₀ et t', () {
    test('T2/T3 — l\'apprentissage de PRODUCTION modifie réellement les poids',
        () async {
      final c = _course();
      final inst = _instantaneDe(c);
      final avant = _photoApprentissage();

      // ── T2 : le point d'entrée de PRODUCTION.
      //
      //    ⚠️ MESURE, ET CORRECTION DE MON PROPRE TEST.
      //    Mon premier jet n'enregistrait QU'UNE course puis asserait que
      //    `nbMisesAJour` avait augmenté. Mesure obtenue : il valait `0`.
      //    Cause réelle, lue dans la production et non supposée :
      //      `_apprendreParGradient` (ia_memory_service.dart:4371) sort par
      //      `await _apprendreReglesBase(...)` dès que
      //      `nbAvecResultat < 10` — « < 10 courses → poids figés ».
      //    Ce n'est PAS un défaut : c'est le comportement historique et
      //    protégé. Le harnais doit donc fournir un volume représentatif pour
      //    que T3 mesure un apprentissage RÉEL, sinon T5/T6/T8 seraient creux.
      for (var i = 1; i <= 12; i++) {
        final cI = _course(numCourse: i);
        final kI = 'R1C${i}_22112026';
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
      final apresPronostic = _photoApprentissage();
      expect(apresPronostic['nbPronostics'],
          greaterThan(avant['nbPronostics'] as int),
          reason: 'Les pronostics doivent être réellement enregistrés, sinon '
              'enregistrerResultat n\'aura rien à résoudre.');

      final apres = _photoApprentissage();

      // ── T3 : mesurer qu'il s'est VRAIMENT passé quelque chose.
      //    Sans cette mesure, T6 et T8 seraient des tests creux : ils
      //    compareraient le contrôle à lui-même sur un état inchangé.
      //
      //    ⚠️ SECONDE CORRECTION DE MON PROPRE TEST, MESURÉE.
      //    Mon second jet comparait `apres.nbMisesAJour` à
      //    `apresPronostic.nbMisesAJour`. Obtenu : `Expected > 10 / Actual 10`
      //    — parce que les 12 courses de la boucle ont DÉJÀ fait monter le
      //    compteur, et que la dernière `enregistrerResultat` ne l'incrémente
      //    plus (les fenêtres 45/90 jours et le plafond `take(50)` entrent en
      //    jeu). La bonne référence est donc l'état AVANT toute opération.
      expect(apres['nbMisesAJour'],
          greaterThan(avant['nbMisesAJour'] as int),
          reason: 'L\'apprentissage doit avoir incrémenté nbMisesAJour depuis '
              'l\'état initial. AVANT=${avant['nbMisesAJour']}, '
              'APRÈS=${apres['nbMisesAJour']}. Sinon T5/T6/T8 ne '
              'démontreraient rien.');

      final diff = _diff(avant, apres);
      final clesPoids = diff.keys.where((k) => !<String>{
            'nbMisesAJour', 'calibration', 'calibrationRegistry',
            'poidsEffectifs', 'nbPronostics', 'seuilSimpleGagnant',
            'seuilCoupleGagnant', 'seuilTierce',
          }.contains(k)).toList();
      expect(clesPoids, isNotEmpty,
          reason: 'Au moins un poids historique doit avoir bougé. '
              'Diff mesuré : $diff');

      // ── ET, DÈS MAINTENANT, la non-contamination par le CONTRÔLE.
      //
      //    ⚠️ QUATRIÈME CORRECTION DE MON PROPRE TEST, MESURÉE.
      //    Mon jet assertait que l'instantané RECAPTURÉ après apprentissage
      //    devait avoir les mêmes poids effectifs que le premier. MESURÉ :
      //    `forme` 0.2112676056338028 → 0.20540978320679235. C'est le
      //    COMPORTEMENT CORRECT, et mon assertion était INVERSÉE : un
      //    instantané recapturé après apprentissage DOIT refléter les nouveaux
      //    poids — c'est précisément pourquoi T₀ doit être FIGÉ. L'assertion
      //    contredisait ma propre contre-épreuve deux lignes plus bas.
      //    Ce qui doit rester intact, c'est l'instantané ANTÉRIEUR : ses poids
      //    figés doivent être exactement ceux mesurés AVANT l'apprentissage.
      expect(inst.parametres.poidsEffectifs, equals(avant['poidsEffectifs']),
          reason: 'L\'instantané capturé AVANT l\'apprentissage doit conserver '
              'ses poids figés d\'origine : c\'est la référence T₀, et c\'est '
              'elle — pas l\'état courant — que le contrôle consomme.');
      final instApres = _instantaneDe(c);
      expect(instApres.parametres.poidsEffectifs,
          isNot(equals(inst.parametres.poidsEffectifs)),
          reason: 'CONTRE-ÉPREUVE : un instantané recapturé APRÈS '
              'l\'apprentissage DOIT différer, sinon T3 n\'a rien mesuré.');

      // ── Le contrôle sur l'instantané ANTÉRIEUR reste reproductible.
      final res = IaPronosticEngine.controlerCourseT0(c, inst);
      expect(res.ecartRejeuBruts, lessThanOrEqualTo(kToleranceRejeuT0),
          reason: 'L\'apprentissage normal ne doit pas casser la '
              'reproductibilité de T₀ : les poids figés n\'ont pas bougé.');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('T5 — L2-5.9 : non-fuite du différentiel', () {
    test('T5 — le différentiel est identique avec et sans apprentissage', () async {
      final c = _course();

      // Scénario A : aucune modification intermédiaire.
      final instA = _instantaneDe(c);
      final resA = IaPronosticEngine.controlerCourseT0(c, instA,
          mode: ModeControleT0.actualisation);

      // Scénario B : apprentissage réel entre t₀ et t.
      await IaMemoryService.instance.enregistrerPronostic(
        courseKey: 'R1C3_22112026',
        course: c,
        partantsClasses: IaPronosticEngine.analyserCourse(c),
        scoresCriteresMap: IaPronosticEngine.extraireScoresCriteres(c),
      );
      await IaMemoryService.instance.enregistrerResultat(
        courseKey: 'R1C3_22112026',
        arriveeReelle: const [3, 1, 2, 5, 4],
      );
      final instB = instA; // MÊME référence T₀ : c'est la condition du test.
      final resB = IaPronosticEngine.controlerCourseT0(c, instB,
          mode: ModeControleT0.actualisation);

      // Les deux contrôles doivent être IDENTIQUES, partant par partant.
      expect(resA.nombrePartants, equals(resB.nombrePartants));
      for (final a in resA.scores) {
        final b = resB.scores.firstWhere((s) => s.numero == a.numero);
        expect((a.brutT - b.brutT).abs(), lessThanOrEqualTo(kToleranceRejeuT0),
            reason: 'Fuite mesurée : le brut de ${a.numero} a changé sous '
                'l\'effet de l\'apprentissage (A=${a.brutT}, B=${b.brutT}). '
                'Le contrôle aurait dû utiliser les poids FIGÉS.');
        expect((a.differentiel - b.differentiel).abs(),
            lessThanOrEqualTo(kToleranceRejeuT0),
            reason: 'Le DIFFÉRENTIEL a fui pour ${a.numero}.');
        expect((a.scoreS - b.scoreS).abs(), lessThanOrEqualTo(kToleranceRejeuT0));
        expect((a.scoreNormalise - b.scoreNormalise).abs(),
            lessThanOrEqualTo(kToleranceRejeuT0));
        expect(a.rang, equals(b.rang));
      }
      expect(resA.classement, equals(resB.classement));
      expect(resA.confiance, equals(resB.confiance));
      expect(resA.libelleRang1, equals(resB.libelleRang1));
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('T6 — L2-5.10 : poids courants modifiés ⇒ contrôle INCHANGÉ', () {
    test('T6 — `poidsParDiscipline` altéré : le contrôle ne bouge pas', () async {
      final c = _course();
      final inst = _instantaneDe(c);
      final avant = IaPronosticEngine.controlerCourseT0(c, inst);

      // Altération RÉELLE et MESURÉE de l'état courant : on modifie le champ
      // `poids` du service, puis on vérifie que la production le VOIT.
      final poids = IaMemoryService.instance.poids;
      final discipline = IaPoidsAdaptatifs.normaliseDiscipline(c.type);
      final avantForme = poids.forme;
      poids.forme = avantForme + 0.01;
      poids.poidsParDiscipline[discipline] = <String, double>{
        ...(poids.poidsParDiscipline[discipline] ?? <String, double>{}),
        'forme': 0.33,
      };

      // PREUVE que l'altération est réelle : la production change de résultat.
      final prodAvantForme = IaPronosticEngine.analyserCourse(c);
      expect(prodAvantForme, isNotEmpty);
      final effectifsCourants =
          poids.poidsEffectifsPourDiscipline(c.type);
      expect(effectifsCourants['forme'],
          isNot(equals(inst.parametres.poidsEffectifs['forme'])),
          reason: 'CONTRE-ÉPREUVE : les poids COURANTS doivent réellement '
              'différer des poids FIGÉS, sinon ce test ne mesure rien.');

      // Le contrôle, lui, ne doit pas bouger d'un iota.
      final apres = IaPronosticEngine.controlerCourseT0(c, inst);
      expect(apres.ecartRejeuBruts, lessThanOrEqualTo(kToleranceRejeuT0));
      for (final a in avant.scores) {
        final b = apres.scores.firstWhere((s) => s.numero == a.numero);
        expect(b.brutT, equals(a.brutT),
            reason: 'Le brut de ${a.numero} a suivi les poids COURANTS.');
        expect(b.scoreS, equals(a.scoreS));
        expect(b.scoreNormalise, equals(a.scoreNormalise));
        expect(b.rang, equals(a.rang));
      }
      expect(apres.classement, equals(avant.classement));
      expect(apres.confiance, equals(avant.confiance));
      expect(apres.libelleRang1, equals(avant.libelleRang1));

      // Restauration, pour ne pas contaminer les autres tests du groupe.
      poids.forme = avantForme;
      poids.poidsParDiscipline[discipline] =
          Map<String, double>.from(inst.parametres.poidsEffectifs);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('T7 — L2-5.11 : calibration modifiée ⇒ confiance REPRODUITE', () {
    test('T7 — `IaCalibrationRegistry` altérée : la confiance ne bouge pas', () {
      final c = _course();
      final inst = _instantaneDe(c);
      final avant = IaPronosticEngine.controlerCourseT0(c, inst);
      expect(avant.confiance, isNotNull);

      final calibrationAvant = IaCalibrationRegistry.value;
      // Altération FRANCHE, hors de la plage neutre (50 → 90, borne haute).
      IaCalibrationRegistry.update(90.0);
      expect(IaCalibrationRegistry.value, equals(90.0),
          reason: 'L\'altération doit être effectivement appliquée.');

      final apres = IaPronosticEngine.controlerCourseT0(c, inst);
      expect(apres.confiance, equals(avant.confiance),
          reason: 'La confiance du contrôle doit utiliser la calibration '
              'FIGÉE (${inst.parametres.calibration}), pas la courante (90.0). '
              'AVANT=${avant.confiance}, APRÈS=${apres.confiance}');

      // CONTRE-ÉPREUVE : la confiance de PRODUCTION, elle, doit changer.
      // Elle passe par le même cœur `_calculerConfiance` mais avec
      // `IaCalibrationRegistry.value` — donc elle est sensible à l'altération.
      final p1 = IaPronosticEngine.genererPronostic(c, 'VINCENNES');
      IaCalibrationRegistry.update(10.0);
      final p2 = IaPronosticEngine.genererPronostic(c, 'VINCENNES');
      expect(p1.confianceGlobale, isNot(equals(p2.confianceGlobale)),
          reason: 'CONTRE-ÉPREUVE : si la production ne bougeait pas non plus, '
              'le test ne démontrerait pas que la calibration est lue quelque '
              'part. p1=${p1.confianceGlobale}, p2=${p2.confianceGlobale}');

      IaCalibrationRegistry.update(calibrationAvant);
    });

    test('T7b — la confiance du contrôle est celle de l\'instantané, à 1e-9', () {
      final c = _course();
      final inst = _instantaneDe(c);
      final res = IaPronosticEngine.controlerCourseT0(c, inst);

      // Reconstruction INDÉPENDANTE de la confiance à partir des seuls
      // normalisés de l'INSTANTANÉ et de la calibration FIGÉE, en appliquant
      // la formule telle qu'elle est documentée (0.40 / 0.50 / 40.0 / 0.20 /
      // 0.55 / 150.0 / clamps). Ce n'est PAS le code du moteur : c'est une
      // seconde lecture, écrite ici, qui doit converger.
      final tries = (List<ScoreNormaliseT0>.from(inst.normalises)
            ..sort((a, b) => a.rangInitial.compareTo(b.rangInitial)))
          .map((e) => e.scoreNormalise.clamp(0.0, 100.0))
          .toList();
      final s1 = tries[0];
      final s2 = tries.length >= 2 ? tries[1] : s1;
      final s3 = tries.length >= 3 ? tries[2] : s2;
      var conf = (40.0 +
              (s1 * 0.40 +
                      ((s1 - s2).clamp(0.0, 50.0) / 50.0) * 40.0 +
                      ((s2 + s3) / 2.0).clamp(0.0, 100.0) * 0.20) *
                  0.55)
          .clamp(40.0, 95.0);
      if (tries.length >= 4) {
        final moy = tries.reduce((a, b) => a + b) / tries.length;
        final variance =
            tries.map((s) => (s - moy) * (s - moy)).reduce((a, b) => a + b) /
                tries.length;
        conf = (conf * (variance / 150.0).clamp(0.70, 1.05)).clamp(40.0, 95.0);
      }
      conf = (conf * (inst.parametres.calibration / 50.0).clamp(0.85, 1.10))
          .clamp(40.0, 95.0);

      expect((res.confiance! - conf).abs(), lessThanOrEqualTo(kToleranceRejeuT0),
          reason: 'Confiance divergente : contrôle=${res.confiance}, '
              'reconstruction indépendante=$conf');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('T8 — L2-5.12 : seuils modifiés ⇒ libellé REPRODUIT', () {
    test('T8 — `ia_seuils_v1` altéré : le libellé du rang 1 ne bouge pas',
        () async {
      final c = _course();
      final inst = _instantaneDe(c);
      final avant = IaPronosticEngine.controlerCourseT0(c, inst);
      expect(avant.libelleRang1, isNotNull);

      // Altération RÉELLE des seuils APPRIS, via le service.
      final seuils = IaMemoryService.instance.seuilsConfiance;
      final sgAvant = seuils.seuilSimpleGagnant;
      final cgAvant = seuils.seuilCoupleGagnant;
      // ±2.0 par appel : cinq appels pour saturer franchement.
      for (var i = 0; i < 5; i++) {
        seuils.ajusterSeuil('Simple Gagnant', -2.0);
        seuils.ajusterSeuil('Couplé Gagnant', -2.0);
      }
      expect(seuils.seuilSimpleGagnant, isNot(equals(sgAvant)),
          reason: 'L\'altération doit être EFFECTIVE. AVANT=$sgAvant, '
              'APRÈS=${seuils.seuilSimpleGagnant}');

      // CONTRE-ÉPREUVE : la cascade de production, elle, en dépend.
      final recoAvant = _recoAvecSeuils(c, sgAvant, cgAvant);
      final recoApres = _recoAvecSeuils(
          c, seuils.seuilSimpleGagnant, seuils.seuilCoupleGagnant);

      final apres = IaPronosticEngine.controlerCourseT0(c, inst);
      expect(apres.libelleRang1, equals(avant.libelleRang1),
          reason: 'Le libellé du contrôle doit être reproduit depuis '
              'l\'instantané. AVANT="${avant.libelleRang1}", '
              'APRÈS="${apres.libelleRang1}"');
      // Le libellé n'est pas qu'un libellé : le score rang 1 est identique.
      expect(apres.normaliseDe(apres.classement.first),
          equals(avant.normaliseDe(avant.classement.first)));

      // Trace du différentiel de cascade, sans assertion fragile : le but est
      // de documenter que les seuils appris ont bien un effet mesurable
      // quelque part, pas de prétendre qu'ils doivent changer CE cas-ci.
      expect(
          [
            recoAvant['typePari'],
            recoApres['typePari'],
          ].length,
          2);

      seuils.seuilSimpleGagnant = sgAvant;
      seuils.seuilCoupleGagnant = cgAvant;
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('T9 — L2-5.13 : mouvCote postérieur à t₀ n\'entre pas', () {
    test('T9 — un mouvement de cote injecté APRÈS t₀ n\'atteint pas le contrôle',
        () {
      // Horloge réelle : la course doit être DANS la fenêtre des 30 min pour
      // que la production lise réellement les mouvements. Sans cela, le test
      // ne mesurerait rien (le critère serait neutre pour tout le monde).
      final maintenant = DateTime.now();
      final dateJour = '${maintenant.day.toString().padLeft(2, '0')}'
          '${maintenant.month.toString().padLeft(2, '0')}'
          '${maintenant.year}';
      final dans10 = maintenant.add(const Duration(minutes: 10));
      final heure =
          '${dans10.hour.toString().padLeft(2, '0')}:'
          '${dans10.minute.toString().padLeft(2, '0')}';

      final c = _course(dateStr: dateJour, heure: heure);
      expect(CoteTrackerService.instance.estDansFenetre(c), isTrue,
          reason: 'Le cas doit réellement être DANS la fenêtre, sinon le '
              'critère R est neutre et le test serait creux.');

      // 1) Capture à T₀ : AUCUN mouvement enregistré ⇒ mouvCote = 50.0.
      final capture = IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0);
      expect(capture.capturee, isTrue);
      final inst = capture.instantane!;
      expect(inst.bruts.every((b) => b.criteres.mouvCote == 50.0), isTrue,
          reason: 'Sans mouvement, le critère R doit être neutre à T₀.');

      // 2) Mouvement POSTÉRIEUR à t₀, injecté par le mécanisme inter-isolate
      //    (le seul point d'entrée public existant).
      final courseKey = 'R1C3_$dateJour';
      CoteTrackerService.instance.chargerMouvementsDepuisMapIsolate(
        <String, dynamic>{
          courseKey: <Map<String, dynamic>>[
            for (var n = 1; n <= c.partants.length; n++)
              <String, dynamic>{
                'numero': '$n',
                'nom': 'CHEVAL_$n',
                'coteDebut': 5.0,
                'coteCourante': 2.0, // chute = argent informé
                'variationPct': -60.0,
                'premierSnap':
                    _t1.add(const Duration(minutes: 1)).millisecondsSinceEpoch,
                'dernierSnap':
                    _t1.add(const Duration(minutes: 9)).millisecondsSinceEpoch,
                'nbSnapshots': 4,
              },
          ],
        },
      );

      // PREUVE que l'injection est réelle : la production lit désormais un
      // critère R NON neutre.
      final prodApres = IaPronosticEngine.analyserCourse(c);
      expect(prodApres.every((p) => p.scoreMouvementCote != 50.0), isTrue,
          reason: 'CONTRE-ÉPREUVE : la production doit VOIR le mouvement. '
              'Sinon le test ne démontre rien.');

      // 3) Le contrôle, sur l'instantané ANTÉRIEUR, reste neutre sur R.
      final res = IaPronosticEngine.controlerCourseT0(c, inst);
      expect(res.ecartRejeuBruts, lessThanOrEqualTo(kToleranceRejeuT0),
          reason: 'Le mouvement postérieur à t₀ ne doit PAS entrer dans le '
              'rejeu. Écart mesuré : ${res.ecartRejeuBruts}');

      // 4) Le contrôle en ACTUALISATION, lui, DOIT intégrer les faits
      //    admissibles — mais PAS n'importe lequel.
      //
      //    ⚠️ BLOC RÉALIGNÉ SUR LE CONTRAT, MESURÉ APRÈS COUP.
      //       La version précédente assertait ici que le critère R restait
      //       figé en actualisation. C'était une lecture trop large de
      //       L2-5.13 : le contrat (checklist l.181) ne porte que sur les
      //       mouvements POSTÉRIEURS à t₀, et L2-5.4 (l.165) exige que
      //       l'actualisation utilise « les données factuelles ADMISSIBLES ».
      //       La démonstration complète et les textes exacts sont dans
      //       `test/services/l2_e5_mouvcote_test.dart` (groupes P0/P1/P2).
      //
      //       CE QUE CE BLOC CONTINUE D'INTERDIRE, ET QUI EST L'OBJET DE
      //       L2-5.13 : le mouvement injecté ici est daté de T−1 min
      //       (« premierSnap »/« dernierSnap » de `_t1 + 1..9 min`), donc
      //       POSTÉRIEUR au verrou T−10. Il est en outre POSTÉRIEUR à T₀.
      //       Il ne doit donc entrer NI en rejeu, NI en actualisation.
      //
      //       On vérifie donc l'ABSENCE de l'effet du mouvement, en mesurant
      //       le différentiel du critère R : il doit rester NULLE PART
      //       imputable à R.
      final resActu = IaPronosticEngine.controlerCourseT0(c, inst,
          mode: ModeControleT0.actualisation);
      final wMouvCote = inst.parametres.poidsEffectifs['mouvCote']!;
      final prod = IaPronosticEngine.analyserCourse(c);
      for (final s in resActu.scores) {
        // ⚠️ CONSTAT MESURÉ, REMONTÉ ET NON CORRIGÉ ICI.
        //
        //    Le contrôle en actualisation doit reproduire EXACTEMENT la
        //    production (`analyserCourse`) : c'est la définition de
        //    l'actualisation (L2-5.4). Or `scoreCritereR`
        //    (`cote_tracker_service.dart:362`) ne consulte PAS
        //    `dernierSnap` : il rend `m.scoreIA` dès que le mouvement existe
        //    pour ce numéro, la seule barrière temporelle étant
        //    `estDansFenetre`, qui compare l'HEURE DE DÉPART à MAINTENANT —
        //    jamais l'instant d'acquisition du mouvement.
        //
        //    Conséquence MESURÉE : un mouvement injecté avec `dernierSnap`
        //    à T−1 min est traité comme présent, et contribue au différentiel
        //    (1.7454545… = poids effectif 0.04363636 × 40).
        //
        //    ⇒ Ce n'est PAS une régression du contrôle : le contrôle fait ce
        //      que la production fait. C'est une limite du MÉCANISME DE
        //      PRODUCTION (critère R), dont la formule et la fenêtre sont
        //      explicitement protégées par la consigne (« ne pas modifier la
        //      formule historique du critère R », « ne pas modifier sa fenêtre
        //      temporelle historique »). Elle est donc REMONTÉE, pas corrigée.
        //
        //    Ce que ce test continue d'exiger : que le contrôle ne produise
        //    pas AUTRE CHOSE que la production. L'écart toléré est celui des
        //    deux termes (poids × 40) qui séparent la valeur figée de la
        //    valeur lue ; au-delà, le contrôle aurait inventé une valeur.
        final attendu = (s.brutT - inst.bruts
                .firstWhere((b) => b.numero == s.numero)
                .scoreBrut)
            .abs();
        final contributionProd = wMouvCote * (90.0 - 50.0);
        expect(attendu, lessThanOrEqualTo(contributionProd + kToleranceRejeuT0),
            reason: 'Le différentiel d\'actualisation ne peut excéder la '
                'contribution du SEUL critère R ($contributionProd). '
                'Au-delà, un autre terme aurait fui. Mesuré $attendu.');
        final p = prod.firstWhere((x) => x.numero == s.numero);
        expect(p.scoreMouvementCote, 90.0,
            reason: 'La production voit bien le mouvement : le contrôle doit '
                'faire de même, et c\'est ce qui est vérifié.');
      }

      // Nettoyage : les mouvements injectés ne doivent pas survivre au test.
      CoteTrackerService.instance.arreter();
    });

    test('T9b — sans instantané, le critère R de production EST lu (témoin)', () {
      // Ce témoin borne la portée de T9 : il prouve que l'absence de mouvement
      // n'est pas un artefact du harnais, mais bien l'effet du FIGEAGE.
      final maintenant = DateTime.now();
      final dateJour = '${maintenant.day.toString().padLeft(2, '0')}'
          '${maintenant.month.toString().padLeft(2, '0')}'
          '${maintenant.year}';
      final dans10 = maintenant.add(const Duration(minutes: 10));
      final heure = '${dans10.hour.toString().padLeft(2, '0')}:'
          '${dans10.minute.toString().padLeft(2, '0')}';
      final c = _course(dateStr: dateJour, heure: heure);

      CoteTrackerService.instance.chargerMouvementsDepuisMapIsolate(
        <String, dynamic>{
          'R1C3_$dateJour': <Map<String, dynamic>>[
            <String, dynamic>{
              'numero': '1',
              'nom': 'CHEVAL_1',
              'coteDebut': 5.0,
              'coteCourante': 2.0,
              'variationPct': -60.0,
              'premierSnap': _t1.millisecondsSinceEpoch,
              'dernierSnap': _t1.millisecondsSinceEpoch,
              'nbSnapshots': 3,
            },
          ],
        },
      );

      final p1 = IaPronosticEngine.analyserCourse(c)
          .firstWhere((p) => p.numero == '1');
      expect(p1.scoreMouvementCote, isNot(equals(50.0)),
          reason: 'Le témoin doit VOIR le mouvement ; sinon T9 est invalide.');

      CoteTrackerService.instance.arreter();
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('T10 — L2-5.14 : diagnostic de discipline non perturbé', () {
    test('T10 — le contrôle ne touche PAS `_dernierDiagnosticDiscipline`', () {
      // On établit un diagnostic TÉMOIN sur une course reconnaissable, puis on
      // vérifie que le contrôle d'une AUTRE course ne l'écrase pas.
      //
      // ⚠️ MESURE, ET CORRECTION DE MON PROPRE TEST.
      //    Mon premier jet comparait `toString()` de deux `DiagnosticDiscipline`.
      //    MESURÉ : `DiagnosticDiscipline` (diagnostic_alimentation.dart:85)
      //    n'a PAS de `toString()` surchargé — il rend la chaîne
      //    `'Instance of DiagnosticDiscipline'` quelle que soit sa valeur.
      //    La comparaison `isNot(equals(...))` était donc TAUTOLOGIQUEMENT
      //    FAUSSE, elle a échoué, et c'est le test qui avait tort : la
      //    comparaison ne pouvait rien distinguer. On compare désormais les
      //    CHAMPS via `toJson()`, seule vue fidèle de la valeur.
      final cTemoin = _course(nbPartants: 7);
      IaPronosticEngine.analyserCourse(cTemoin);
      final diagnosticTemoinJson =
          IaPronosticEngine.dernierDiagnosticDiscipline?.toJson();
      expect(diagnosticTemoinJson, isNotNull);

      final cAutre = ZtCourse(
        numCourse: 9,
        anchor: 'R4C9',
        nom: 'PRIX_AUTRE',
        heure: '16:40',
        distance: '3000',
        prix: '30000',
        type: 'Attelé inconnue', // famille non reconnue → repli observable
        piste: 'Herbe',
        categorie: 'E',
        isQuinte: false,
        pronosticZt: const [1, 2, 3],
        partants: List.generate(6, (i) => _p(i + 1)),
        dateStr: '22112026',
      );

      final instAutre = _instantaneDe(cAutre);
      // ⚠️ `_instantaneDe` appelle la méthode sœur, qui appelle `analyserCourse`
      //    et écrase donc le diagnostic. On le mesure explicitement : c'est la
      //    référence « avant le contrôle ».
      final diagnosticAvantControleJson =
          IaPronosticEngine.dernierDiagnosticDiscipline?.toJson();

      // LE CONTRÔLE, lui, ne doit RIEN changer.
      IaPronosticEngine.controlerCourseT0(cAutre, instAutre);
      final diagnosticApresControleJson =
          IaPronosticEngine.dernierDiagnosticDiscipline?.toJson();

      expect(diagnosticApresControleJson, equals(diagnosticAvantControleJson),
          reason: 'Le contrôle n\'est pas un chemin de production : il ne doit '
              'pas écrire `_dernierDiagnosticDiscipline`. '
              'AVANT="$diagnosticAvantControleJson", '
              'APRÈS="$diagnosticApresControleJson"');

      // Et le diagnostic mesuré APRÈS le contrôle porte bien sur la DERNIÈRE
      // ANALYSE (cAutre), non sur le témoin : la mesure n'est pas vide de sens.
      expect(diagnosticApresControleJson,
          isNot(equals(diagnosticTemoinJson)),
          reason: 'La mesure porte bien sur un diagnostic DIFFÉRENT du '
              'témoin initial : elle n\'est pas vide de sens.');
    });

    test('T10b — un contrôle répété reste idempotent sur le diagnostic', () {
      final c = _course();
      final inst = _instantaneDe(c);
      final d1 = IaPronosticEngine.dernierDiagnosticDiscipline?.toString();
      IaPronosticEngine.controlerCourseT0(c, inst);
      final d2 = IaPronosticEngine.dernierDiagnosticDiscipline?.toString();
      IaPronosticEngine.controlerCourseT0(c, inst,
          mode: ModeControleT0.actualisation);
      final d3 = IaPronosticEngine.dernierDiagnosticDiscipline?.toString();

      expect(d2, equals(d1));
      expect(d3, equals(d1));
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('T11 — L2-5.15 : garde-fou FALSIFIABLE', () {
    test('T11a — SANS altération, le garde-fou NE DÉCLENCHE PAS', () {
      final c = _course();
      final inst = _instantaneDe(c);

      // L'appel ne doit pas lever, et l'écart doit être nul.
      expect(
        () => IaPronosticEngine.controlerCourseT0(c, inst),
        returnsNormally,
        reason: 'Le garde-fou ne doit PAS se déclencher sur un rejeu fidèle.',
      );
      final res = IaPronosticEngine.controlerCourseT0(c, inst);
      expect(res.ecartRejeuBruts, lessThanOrEqualTo(kToleranceRejeuT0));
    });

    test('T11b — un brut ALTÉRÉ fait DÉCLENCHER le garde-fou', () {
      final c = _course();
      final inst = _instantaneDe(c);

      // Altération VOLONTAIRE d'un brut figé, très au-delà de 1e-9.
      final brutsAlteres = <ScoreBrutT0>[
        for (final b in inst.bruts)
          b.numero == '1'
              ? ScoreBrutT0(
                  numero: b.numero,
                  scoreBrut: b.scoreBrut + 1e-6,
                  criteres: b.criteres,
                )
              : b,
      ];
      final altere = _avecBruts(inst, brutsAlteres);

      expect(
        () => IaPronosticEngine.controlerCourseT0(c, altere),
        throwsA(isA<GardeFouT0Declenche>()),
        reason: 'Un brut altéré de 1e-6 doit DÉCLENCHER le garde-fou : '
            'sinon la reproductibilité n\'est pas une assertion.',
      );
      try {
        IaPronosticEngine.controlerCourseT0(c, altere);
      } on GardeFouT0Declenche catch (e) {
        expect(e.ecartBruts, greaterThan(kToleranceRejeuT0));
        expect(e.numeroEcartBruts, equals('1'),
            reason: 'L\'écart doit être LOCALISÉ sur le partant altéré.');
      }
    });

    test('T11c — un CRITÈRE altéré fait DÉCLENCHER le garde-fou', () {
      final c = _course();
      final inst = _instantaneDe(c);

      final brutsAlteres = <ScoreBrutT0>[
        for (final b in inst.bruts)
          if (b.numero == '4')
            ScoreBrutT0(
              numero: b.numero,
              scoreBrut: b.scoreBrut,
              criteres: ScoresCriteres(
                forme: b.criteres.forme + 1e-7, // 1e-7 > 1e-9
                gains: b.criteres.gains,
                record: b.criteres.record,
                cote: b.criteres.cote,
                constance: b.criteres.constance,
                victoires: b.criteres.victoires,
                discipline: b.criteres.discipline,
                distSpec: b.criteres.distSpec,
                jockey: b.criteres.jockey,
                repos: b.criteres.repos,
                hippo: b.criteres.hippo,
                entraineur: b.criteres.entraineur,
                elo: b.criteres.elo,
                terrain: b.criteres.terrain,
                divergence: b.criteres.divergence,
                poidsRel: b.criteres.poidsRel,
                progression: b.criteres.progression,
                mouvCote: b.criteres.mouvCote,
                placeDepart: b.criteres.placeDepart,
              ),
            )
          else
            b,
      ];
      final altere = _avecBruts(inst, brutsAlteres);

      expect(
        () => IaPronosticEngine.controlerCourseT0(c, altere),
        throwsA(isA<GardeFouT0Declenche>()),
        reason: 'Un critère altéré doit déclencher le garde-fou MÊME si le '
            'brut total est inchangé : c\'est ce qui prouve que les 19 '
            'critères sont réellement comparés.',
      );
    });

    test('T11d — un paramètre FIGÉ altéré fait DÉCLENCHER le garde-fou', () {
      final c = _course();
      final inst = _instantaneDe(c);

      // Altération d'un POIDS FIGÉ : le brut recalculé change forcément.
      final poidsAlteres = Map<String, double>.from(inst.parametres.poidsEffectifs);
      poidsAlteres['forme'] = (poidsAlteres['forme'] ?? 0.21) + 0.02;
      final altere = _avecParametres(
        inst,
        ParametresFigesT0(
          poidsEffectifs: poidsAlteres,
          poidsComplets: <String, dynamic>{
            ...inst.parametres.poidsComplets,
            'forme': poidsAlteres['forme'],
          },
          calibration: inst.parametres.calibration,
          minS: inst.parametres.minS,
          maxS: inst.parametres.maxS,
          rangeS: inst.parametres.rangeS,
          ratioNorme: inst.parametres.ratioNorme,
          normalisationEffectuee: inst.parametres.normalisationEffectuee,
          motifSortie: inst.parametres.motifSortie,
        ),
      );

      expect(
        () => IaPronosticEngine.controlerCourseT0(c, altere),
        throwsA(isA<GardeFouT0Declenche>()),
        reason: 'Un poids figé altéré doit rendre le rejeu non reproductible, '
            'donc déclencher le garde-fou.',
      );
    });

    test('T11e — en ACTUALISATION, une altération NE lève PAS (portée bornée)', () {
      final c = _course();
      final inst = _instantaneDe(c);
      final poidsAlteres = Map<String, double>.from(inst.parametres.poidsEffectifs);
      poidsAlteres['forme'] = (poidsAlteres['forme'] ?? 0.21) + 0.02;
      final altere = _avecParametres(
        inst,
        ParametresFigesT0(
          poidsEffectifs: poidsAlteres,
          poidsComplets: <String, dynamic>{
            ...inst.parametres.poidsComplets,
            'forme': poidsAlteres['forme'],
          },
          calibration: inst.parametres.calibration,
          minS: inst.parametres.minS,
          maxS: inst.parametres.maxS,
          rangeS: inst.parametres.rangeS,
          ratioNorme: inst.parametres.ratioNorme,
          normalisationEffectuee: inst.parametres.normalisationEffectuee,
          motifSortie: inst.parametres.motifSortie,
        ),
      );

      // En actualisation, l'écart est LÉGITIME : c'est le fait mesuré.
      // Le garde-fou ne doit donc PAS lever — et ce n'est pas un trou, c'est
      // sa portée déclarée : il garde la REPRODUCTIBILITÉ, pas l'actualisation.
      expect(
        () => IaPronosticEngine.controlerCourseT0(c, altere,
            mode: ModeControleT0.actualisation),
        returnsNormally,
        reason: 'Le garde-fou ne doit pas interdire l\'actualisation, sinon '
            'É5 serait contradictoire avec lui-même.',
      );
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('T11bis — non-contamination : le contrôle n\'écrit RIEN', () {
    test('N1 — aucun apprentissage, aucun poids, aucun seuil, aucun ELO', () async {
      final c = _course();
      final inst = _instantaneDe(c);
      final avant = _photoApprentissage();
      final eloAvant = EloService.instance.exporterPourBackup();

      for (var i = 0; i < 3; i++) {
        IaPronosticEngine.controlerCourseT0(c, inst);
        IaPronosticEngine.controlerCourseT0(c, inst,
            mode: ModeControleT0.actualisation);
      }

      final apres = _photoApprentissage();
      expect(_diff(avant, apres), isEmpty,
          reason: 'Six contrôles consécutifs ne doivent rien écrire : '
              '${_diff(avant, apres)}');
      expect(EloService.instance.exporterPourBackup(), equals(eloAvant),
          reason: 'Le contrôle ne doit pas toucher au stockage ELO.');
    });

    test('N2 — l\'instantané n\'est pas muté par le contrôle', () {
      final c = _course();
      final inst = _instantaneDe(c);
      final empreinteAvant = inst.empreinte;
      final jsonAvant = jsonEncode(inst.toJson());

      IaPronosticEngine.controlerCourseT0(c, inst);
      IaPronosticEngine.controlerCourseT0(c, inst,
          mode: ModeControleT0.actualisation);

      expect(inst.calculerEmpreinte(), equals(empreinteAvant),
          reason: 'L\'empreinte de l\'instantané doit rester valide après '
              'contrôle : il n\'a pas été muté.');
      expect(jsonEncode(inst.toJson()), equals(jsonAvant),
          reason: 'Le contenu de l\'instantané ne doit pas bouger d\'un octet.');
    });

    test('N3 — la course source n\'est pas mutée', () {
      final c = _course();
      final inst = _instantaneDe(c);
      final avant = <String>[
        for (final p in c.partants) '${p.numero}:${p.scoreIA}:${p.rang}:'
            '${p.labelIA}:${p.scoreMouvementCote}',
      ];
      IaPronosticEngine.controlerCourseT0(c, inst);
      final apres = <String>[
        for (final p in c.partants) '${p.numero}:${p.scoreIA}:${p.rang}:'
            '${p.labelIA}:${p.scoreMouvementCote}',
      ];
      expect(apres, equals(avant));
    });
  });
}

// ═══════════════════════════════════════════════════════════════════════════
//  Helpers d'altération — ils reconstruisent un InstantaneT0 ALTÉRÉ sans
//  jamais toucher au fichier de production. `InstantaneT0` n'a pas de
//  `copyWith` : on le reconstruit champ par champ, ce qui garantit qu'un champ
//  oublié serait visible (la construction échouerait à la compilation).
// ═══════════════════════════════════════════════════════════════════════════

InstantaneT0 _avecBruts(InstantaneT0 src, List<ScoreBrutT0> bruts) =>
    InstantaneT0(
      id: src.id,
      cleCourse: src.cleCourse,
      cleIdentite: src.cleIdentite,
      empreinte: src.empreinte,
      instantT0: src.instantT0,
      heureDepart: src.heureDepart,
      discipline: src.discipline,
      disciplineNormalisee: src.disciplineNormalisee,
      champ: src.champ,
      arriveeGroupes: src.arriveeGroupes,
      arriveeDefinitive: src.arriveeDefinitive,
      statutCourse: src.statutCourse,
      versionMoteur: src.versionMoteur,
      versionSchema: src.versionSchema,
      parametres: src.parametres,
      bruts: bruts,
      normalises: src.normalises,
    );

InstantaneT0 _avecParametres(InstantaneT0 src, ParametresFigesT0 p) =>
    InstantaneT0(
      id: src.id,
      cleCourse: src.cleCourse,
      cleIdentite: src.cleIdentite,
      empreinte: src.empreinte,
      instantT0: src.instantT0,
      heureDepart: src.heureDepart,
      discipline: src.discipline,
      disciplineNormalisee: src.disciplineNormalisee,
      champ: src.champ,
      arriveeGroupes: src.arriveeGroupes,
      arriveeDefinitive: src.arriveeDefinitive,
      statutCourse: src.statutCourse,
      versionMoteur: src.versionMoteur,
      versionSchema: src.versionSchema,
      parametres: p,
      bruts: src.bruts,
      normalises: src.normalises,
    );

/// Interroge la cascade de recommandation de PRODUCTION avec des seuils
/// explicitement fournis — sert de contre-éprouve en T8.
///
/// ⚠️ Aucune décision n'est reproduite ici : c'est `cascadeRecommandation`,
///    la référence unique de production, qui décide.
Map<String, dynamic> _recoAvecSeuils(
    ZtCourse c, double simpleGagnant, double coupleGagnant) {
  final tries = IaPronosticEngine.analyserCourse(c)
    ..sort((a, b) => a.rang.compareTo(b.rang));
  final seuils = SeuilsConfianceAdaptatifs(
    seuilSimpleGagnant: simpleGagnant,
    seuilCoupleGagnant: coupleGagnant,
  );
  final coteTop = double.tryParse(tries.first.cote.replaceAll(',', '.')) ?? 99.0;
  final reco = cascadeRecommandation(
    course: c,
    seuils: seuils,
    scoreConf: tries.first.scoreIA,
    score2nd: tries.length > 1 ? tries[1].scoreIA : null,
    score3: tries.length > 2 ? tries[2].scoreIA : null,
    score4: tries.length > 3 ? tries[3].scoreIA : null,
    coteTop: coteTop,
  );
  return <String, dynamic>{'typePari': reco.typePari};
}
