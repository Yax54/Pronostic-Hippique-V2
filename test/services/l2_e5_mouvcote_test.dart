// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 — LOT 2 / É5 / §2 — `mouvCote` : PARAMÈTRE FIGÉ OU INFORMATION
//  ACTUALISABLE ?  (L2-5.13 + L2-5.4 + doctrine PMU §48.5)
//
//  ── LE TEXTE CONTRACTUEL, VERBATIM ───────────────────────────────────────
//
//  (1) CHECKLIST_LOT2_CHANTIER56.md, ligne 181 :
//
//      | **L2-5.13** | **T9 — `mouvCote` / fenêtre 30 min** : un mouvement
//      | **postérieur** à t₀ n'entre **pas** dans le contrôle | `C-PT:887` |
//
//      ⇒ Portée littérale : « un mouvement POSTÉRIEUR à t₀ n'entre pas ».
//        Aucune clause ne dit « le critère R est figé quelle que soit
//        l'actualisation », ni « aucun mouvement n'entre jamais ».
//
//  (2) CHECKLIST_LOT2_CHANTIER56.md, ligne 165 (L2-5.4, « triple distinction ») :
//
//      | **L2-5.4** | **Triple distinction** : rejeu de T₀ reproduit les
//      | valeurs initiales ; actualisation utilise les **données factuelles
//      | admissibles** avec paramètres **figés** | consigne §6 |
//
//      ⇒ « données factuelles admissibles » : en actualisation, les faits
//        ADMISSIBLES doivent entrer. Le gel ne porte que sur les PARAMÈTRES.
//
//  (3) REGISTRE_ARBITRAGES_CHANTIER56.md, §48.5 (doctrine PMU) :
//
//      « Le verrouillage à T−10 porte sur le pronostic IA + PMU — pas sur
//        l'acquisition des données PMU. »
//      « 3. Le pronostic IA + PMU évolue jusqu'à T−10, pari enregistré ou
//        non. »
//
//      ⇒ Le pronostic actualisé DOIT évoluer jusqu'à T−10 : un mouvement de
//        cote acquis à T−20 est une donnée admissible, et sa non-exploitation
//        serait une régression fonctionnelle, pas une protection.
//
//  (4) PLAN_FONCTIONNEL_PRONOSTIC_IA_PMU_CHANTIER56.md §6.1, mesuré :
//
//      « le pronostic du matin peut comporter un critère R neutre, alors que
//        celui de T−10 bénéficie d'un critère R actif. Une comparaison
//        directe mesurerait à la fois l'évolution naturelle des critères IA
//        et l'apport des informations PMU. »
//
//      ⇒ L'étude É6 (M1/M2/M3) présuppose qu'en ACTUALISATION le critère R
//        peut devenir actif. Si le contrôle le figeait, M2 serait
//        structurellement nul sur R et l'identité M3 = M1 + M2 serait
//        mesurée sur un critère artificiellement neutralisé.
//
//  ── L'ÉCART CONSTATÉ DANS `b659a7c` ─────────────────────────────────────
//
//  Le contrôle restaurait `scoreMouvementCote` depuis l'instantané dans LES
//  DEUX modes. Conséquence MESURÉE par ce fichier : en actualisation, un
//  mouvement acquis AVANT T−10 (donc pleinement admissible) était ignoré,
//  et le différentiel du critère R valait 0 par construction.
//
//  ── CE QUI EST CORRIGÉ, ET CE QUI NE L'EST PAS ──────────────────────────
//
//  CORRIGÉ : en mode `actualisation` uniquement, le critère R est alimenté
//  par le MÉCANISME DE PRODUCTION lui-même (`CoteTrackerService.estDansFenetre`
//  + `.scoreCritereR`), exactement comme `analyserCourse`. Aucune formule
//  n'est recopiée : ce sont les deux fonctions publiques existantes.
//
//  NON TOUCHÉ, et vérifié ici :
//    • la formule du critère R (`MouvementCote.scoreIA`) ;
//    • sa fenêtre de 30 min (`estDansFenetre`, `diff >= 0 && diff <= 30`) ;
//    • son poids `mouvCote` (0.06) ;
//    • le mode `rejeu`, qui reste INTÉGRALEMENT figé : aucun mouvement
//      postérieur à t₀ n'y entre, quel qu'il soit.
//
//  ── ANTI-TAUTOLOGIE ─────────────────────────────────────────────────────
//
//  Chaque affirmation est bornée par une CONTRE-ÉPREUVE qui doit produire
//  l'effet INVERSE : un mouvement acquis à T−20 doit être VU en actualisation
//  et PAS VU en rejeu ; une valeur figée non neutre doit rester NON NEUTRE en
//  rejeu même si le mécanisme vivant dit le contraire.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/cote_tracker_service.dart';
import 'package:pronostic_hippique/services/elo_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/services/lecture_externe_t0.dart';

final DateTime _t0 = DateTime.utc(2026, 3, 17, 9, 41, 7, 123);

ZtPartant _p(int n) => ZtPartant(
      numero: '$n',
      nom: 'CHEVAL_$n',
      driver: 'D$n',
      entraineur: 'E$n',
      proprietaire: 'P$n',
      gains: '${1000 * n}',
      record: '1\'10"${n % 10}',
      musique: '1a2a3a${(n % 5) + 1}a',
      cote: '${3.0 + n}',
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

/// Course dont le départ est à [minutesAvantDepart] de MAINTENANT : c'est ce
/// qui décide si `estDansFenetre` (horloge réelle) est vrai.
///
/// ⚠️ On ne peut pas figer cette horloge sans modifier `CoteTrackerService`,
///    ce que la consigne interdit. On choisit donc un décalage qui rend la
///    fenêtre des 30 min OUVERTE, et cette ouverture est VÉRIFIÉE par
///    assertion dans chaque test — un test dont la prémisse est fausse doit
///    échouer bruyamment, pas passer à vide.
ZtCourse _courseDansFenetre({int minutesAvantDepart = 20, int nbPartants = 9}) {
  final maintenant = DateTime.now();
  final depart = maintenant.add(Duration(minutes: minutesAvantDepart));
  final dateJour = '${depart.day.toString().padLeft(2, '0')}'
      '${depart.month.toString().padLeft(2, '0')}'
      '${depart.year}';
  final heure = '${depart.hour.toString().padLeft(2, '0')}:'
      '${depart.minute.toString().padLeft(2, '0')}';
  return ZtCourse(
    numCourse: 3,
    anchor: 'R1C3',
    nom: 'PRIX_S2',
    heure: heure,
    distance: '2700',
    prix: '50000',
    type: 'Trot Attelé',
    piste: 'Sable',
    categorie: 'D',
    isQuinte: true,
    pronosticZt: const [1, 2, 3, 4, 5],
    partants: List.generate(nbPartants, (i) => _p(i + 1)),
    dateStr: dateJour,
  );
}

/// Clé de course de PRODUCTION : `R{nR}C{nC}_DDMMYYYY`, construite par
/// `_buildCourseKey` à partir de `anchor` (« R1C3 » ⇒ nR = 1) et de `numCourse`.
/// ⚠️ Ne PAS réinventer le format : il est lu ici tel que la production
///    l'impose, et la correspondance est VÉRIFIÉE par P0.5.
String _cleCourse(ZtCourse c) => 'R1C${c.numCourse}_${c.dateStr}';

/// Injecte un mouvement par le SEUL point d'entrée public existant.
///
/// [minutesAvantDepart] place le DERNIER snapshot à cet instant-là : c'est
/// ce qui permet de distinguer « acquis à T−20 » (admissible) de
/// « acquis à T−2 » (postérieur au verrou T−10).
void _injecterMouvements(
  ZtCourse c, {
  required double variationPct,
  required int minutesAvantDepart,
  required int nbPartants,
}) {
  final depart = c.heureDateTime;
  final dernier = depart.subtract(Duration(minutes: minutesAvantDepart));
  final premier = dernier.subtract(const Duration(minutes: 5));
  CoteTrackerService.instance.chargerMouvementsDepuisMapIsolate(
    <String, dynamic>{
      _cleCourse(c): <Map<String, dynamic>>[
        for (var n = 1; n <= nbPartants; n++)
          <String, dynamic>{
            'numero': '$n',
            'nom': 'CHEVAL_$n',
            'coteDebut': 5.0,
            'coteCourante': 5.0 * (1 + variationPct / 100.0),
            'variationPct': variationPct,
            'premierSnap': premier.millisecondsSinceEpoch,
            'dernierSnap': dernier.millisecondsSinceEpoch,
            'nbSnapshots': 4,
          },
      ],
    },
  );
}

/// Purge l'état du suivi de cote entre deux tests.
///
/// ⚠️ `arreter()` ne suffit PAS : il n'arrête que le timer, sans vider
///    `_mouvements`. Or `chargerMouvementsDepuisMapIsolate` AJOUTE à la liste
///    existante (`cible.addAll`) au lieu de la remplacer : sans purge, un test
///    hérite des mouvements du précédent et l'ordre d'exécution change le
///    résultat. La purge passe donc par le mécanisme DÉJÀ PRÉVU pour cela
///    (`viderCachePourResetComplet`, B5b), qui vide aussi `_historique` et
///    `_alertesEnvoyees` et invalide les opérations en vol (ARB-50).
///
/// Défaut mesuré : P1.1 et P1.2 échouaient selon la position dans la suite,
/// alors qu'ils passaient isolément.
Future<void> _purgerMouvements() async {
  CoteTrackerService.instance.arreter();
  await CoteTrackerService.instance.viderCachePourResetComplet();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    EloService.instance.viderMemoirePourResetComplet();
    await _purgerMouvements();
  });

  tearDown(() async {
    await _purgerMouvements();
  });

  // ═══════════════════════════════════════════════════════════════════════
  // P0 — PRÉMISSES : sans elles, tout le reste est creux
  // ═══════════════════════════════════════════════════════════════════════
  group('P0 — prémisses mesurées', () {
    test('P0.1 — la course de test est DANS la fenêtre des 30 min', () {
      final c = _courseDansFenetre(minutesAvantDepart: 20);
      expect(CoteTrackerService.instance.estDansFenetre(c), isTrue,
          reason: 'Sans fenêtre ouverte, le critère R serait neutre pour tout '
              'le monde et tous les tests ci-dessous seraient creux.');
    });

    test('P0.2 — 20 min avant le départ est ADMISSIBLE au sens de T−10', () {
      final c = _courseDansFenetre(minutesAvantDepart: 20);
      final acquis = c.heureDateTime.subtract(const Duration(minutes: 20));
      final verdict = calculerDisponibiliteT10(
        acquisLe: acquis,
        heureDepart: c.heureDateTime,
      );
      expect(verdict.disponibilite, DisponibiliteT10.disponible,
          reason: 'Acquis à T−20 ⇒ admissible. C\'est la donnée que '
              'l\'actualisation DOIT exploiter.');
    });

    test('P0.3 — 2 min avant le départ est INDISPONIBLE au sens de T−10', () {
      final c = _courseDansFenetre(minutesAvantDepart: 20);
      final acquis = c.heureDateTime.subtract(const Duration(minutes: 2));
      final verdict = calculerDisponibiliteT10(
        acquisLe: acquis,
        heureDepart: c.heureDateTime,
      );
      expect(verdict.disponibilite, DisponibiliteT10.indisponible,
          reason: 'Acquis à T−2 ⇒ postérieur au verrou.');
    });

    test('P0.4 — ÉGALITÉ EXACTE T−10 : admissible', () {
      final c = _courseDansFenetre(minutesAvantDepart: 20);
      final acquis = c.heureDateTime.subtract(kFenetreVerrouillageT10);
      final verdict = calculerDisponibiliteT10(
        acquisLe: acquis,
        heureDepart: c.heureDateTime,
      );
      expect(verdict.disponibilite, DisponibiliteT10.disponible,
          reason: 'Le contrat PMU-7 impose l\'égalité T−10 comme ADMISE.');
      expect(verdict.margeMinutes, 10);
    });

    test('P0.5 — la clé utilisée par le harnais est celle de la production', () {
      final c = _courseDansFenetre();
      _injecterMouvements(c,
          variationPct: -60.0, minutesAvantDepart: 20, nbPartants: 9);
      // Si la clé du harnais était fausse, `scoreCritereR` rendrait `null` et
      // le critère resterait neutre : on l'exige NON neutre avant tout test.
      final prod = IaPronosticEngine.analyserCourse(c);
      expect(prod.every((p) => p.scoreMouvementCote == 90.0), isTrue,
          reason: 'La clé du harnais doit coïncider avec celle que '
              '_buildCourseKey produit, sinon tous les tests de ce fichier '
              'seraient creux.');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  // P1 — REJEU : le gel intégral, inchangé
  // ═══════════════════════════════════════════════════════════════════════
  group('P1 — rejeu : aucun mouvement postérieur à t₀ n\'entre', () {
    test('P1.1 — instantané neutre + mouvement acquis à T−20 ⇒ rejeu NEUTRE',
        () {
      final c = _courseDansFenetre();
      // T₀ : aucun mouvement n'existe encore.
      final capture =
          IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0);
      expect(capture.capturee, isTrue);
      final inst = capture.instantane!;
      expect(inst.bruts.every((b) => b.criteres.mouvCote == 50.0), isTrue,
          reason: 'Le critère R doit être neutre à T₀, sinon la prémisse du '
              'test est fausse.');

      // Mouvement admissible acquis à T−20, injecté APRÈS T₀.
      _injecterMouvements(c,
          variationPct: -60.0, minutesAvantDepart: 20, nbPartants: 9);

      // Contre-épreuve : la production le VOIT.
      final prod = IaPronosticEngine.analyserCourse(c);
      expect(prod.every((p) => p.scoreMouvementCote != 50.0), isTrue,
          reason: 'CONTRE-ÉPREUVE : la production doit voir le mouvement, '
              'sinon le test ne mesure rien.');

      // Le REJEU doit rester strictement figé.
      final res = IaPronosticEngine.controlerCourseT0(c, inst);
      expect(res.ecartRejeuBruts, lessThanOrEqualTo(kToleranceRejeuT0),
          reason: 'Un mouvement ACQUIS APRÈS t₀, fût-il admissible au sens de '
              'T−10, est POSTÉRIEUR à t₀ : il n\'entre pas dans le rejeu. '
              'Écart mesuré : ${res.ecartRejeuBruts}');
      for (final b in inst.bruts) {
        final s = res.scores.firstWhere((x) => x.numero == b.numero);
        expect(s.brutT, b.scoreBrut,
            reason: 'Rejeu n°${b.numero} : brutT doit être identique au brut '
                'figé.');
        expect(s.differentiel, 0.0);
      }
    });

    test('P1.2 — instantané NON neutre : le rejeu reproduit la valeur FIGÉE',
        () {
      final c = _courseDansFenetre();
      // Mouvement présent AVANT T₀ ⇒ il fait partie de la preuve temporelle.
      _injecterMouvements(c,
          variationPct: -60.0, minutesAvantDepart: 25, nbPartants: 9);
      final capture =
          IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0);
      final inst = capture.instantane!;
      expect(inst.bruts.every((b) => b.criteres.mouvCote == 90.0), isTrue,
          reason: 'Variation −60 % ⇒ scoreIA du critère R = 90.0 (barème '
              'historique, non modifié).');

      // Les mouvements vivants CHANGENT après T₀ (variation inverse).
      _purgerMouvements();
      _injecterMouvements(c,
          variationPct: 60.0, minutesAvantDepart: 18, nbPartants: 9);
      final cours = IaPronosticEngine.analyserCourse(c);
      expect(cours.every((p) => p.scoreMouvementCote == 15.0), isTrue,
          reason: 'Variation +60 % ⇒ scoreIA = 15.0.');

      // Le rejeu ne doit PAS suivre : il reproduit 90.0.
      final res = IaPronosticEngine.controlerCourseT0(c, inst);
      expect(res.ecartRejeuBruts, lessThanOrEqualTo(kToleranceRejeuT0),
          reason: 'Écart mesuré : ${res.ecartRejeuBruts}');
      expect(res.ecartRejeuCriteres, lessThanOrEqualTo(kToleranceRejeuT0),
          reason: 'Le critère R figé ne doit pas être remplacé par le vivant.');
    });

    test('P1.3 — un mouvement POSTÉRIEUR au verrou T−10 n\'entre pas non plus',
        () {
      final c = _courseDansFenetre();
      final capture =
          IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0);
      final inst = capture.instantane!;

      // Acquis à T−2 : hors contrat T−10.
      _injecterMouvements(c,
          variationPct: -60.0, minutesAvantDepart: 2, nbPartants: 9);

      final res = IaPronosticEngine.controlerCourseT0(c, inst);
      expect(res.ecartRejeuBruts, lessThanOrEqualTo(kToleranceRejeuT0),
          reason: 'Écart mesuré : ${res.ecartRejeuBruts}');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  // P2 — ACTUALISATION : les faits ADMISSIBLES entrent
  // ═══════════════════════════════════════════════════════════════════════
  group('P2 — actualisation : les mouvements admissibles sont EXPLOITÉS', () {
    test('P2.1 — mouvement acquis à T−20 ⇒ l\'actualisation le VOIT', () {
      final c = _courseDansFenetre();
      final capture =
          IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0);
      final inst = capture.instantane!;
      expect(inst.bruts.every((b) => b.criteres.mouvCote == 50.0), isTrue);

      _injecterMouvements(c,
          variationPct: -60.0, minutesAvantDepart: 20, nbPartants: 9);

      // Référence INDÉPENDANTE : ce que la production calcule à l'instant t.
      // C'est la définition même de l'actualisation (L2-5.4) : les faits de
      // la course à t, les paramètres de T₀.
      final prod = IaPronosticEngine.analyserCourse(c);

      final res = IaPronosticEngine.controlerCourseT0(c, inst,
          mode: ModeControleT0.actualisation);

      // Le critère R de production, par partant : doit être 90.0 et non 50.0.
      for (final p in prod) {
        expect(p.scoreMouvementCote, 90.0,
            reason: 'Prémisse : la production voit −60 %.');
      }

      // Le contrôle doit donc produire un brut DIFFÉRENT de celui de T₀ :
      // le critère R a bougé de 50 → 90, et son poids est 0.06.
      var auMoinsUnDifferentielNonNul = false;
      for (final s in res.scores) {
        final fige = inst.bruts.firstWhere((b) => b.numero == s.numero);
        expect(s.brutT, isNot(equals(fige.scoreBrut)),
            reason: 'N°${s.numero} : l\'actualisation ne doit pas reproduire '
                'le brut de T₀ quand un fait admissible a changé. '
                'brutT=${s.brutT}, brutT0=${fige.scoreBrut}');
        auMoinsUnDifferentielNonNul = true;
        expect(s.differentiel.abs(), greaterThan(0.0),
            reason: 'N°${s.numero} : différentiel nul ⇒ le critère R est '
                'resté figé, ce qui contredit L2-5.4 (« données factuelles '
                'admissibles ») et le §48.5 (« le pronostic évolue jusqu\'à '
                'T−10 »).');
        // Le différentiel doit être EXACTEMENT le poids EFFECTIF du critère R
        // × son écart de score, et rien d'autre.
        //
        // ⚠️ ERREUR D'ATTENDU CORRIGÉE ICI, ET NON DANS LE CODE.
        //    Un premier jet attendait `0.06 × 40 = 2.4`. C'est FAUX : 0.06 est
        //    le poids de la TABLE BRUTE (`ia_memory_models.dart:611`), qui
        //    n'est jamais consommée telle quelle. Le calcul utilise
        //    `pe['mouvCote']` (`ia_pronostic_engine.dart:1180`), c'est-à-dire
        //    le poids EFFECTIF de la discipline, après
        //    `clamp → normaliser → projeter`. MESURÉ : 2.4 attendu ⇒
        //    1.7454545… obtenu, soit un poids effectif de
        //    1.7454545454545354 / 40 = 0.04363636… ≠ 0.06.
        //    C'est précisément la distinction « table brute historique (1,26) »
        //    / « poids effectifs normalisés (1,0) » que la consigne impose de
        //    ne pas confondre. L'attendu se DÉRIVE donc du poids figé, il n'est
        //    plus écrit en dur.
        final wMouvCote = inst.parametres.poidsEffectifs['mouvCote']!;
        expect(wMouvCote, isNot(equals(0.06)),
            reason: 'Le poids effectif ne doit PAS être le poids brut 0.06 : '
                'sinon la dérivation ci-dessous ne prouverait rien.');
        expect(s.differentiel, closeTo(wMouvCote * (90.0 - 50.0), 1e-9),
            reason: 'N°${s.numero} : le différentiel mesuré doit être '
                'exactement poids effectif R × écart de score '
                '($wMouvCote × 40), et rien d\'autre. '
                'Mesuré ${s.differentiel}.');
      }
      expect(auMoinsUnDifferentielNonNul, isTrue);
    });
  });
}
