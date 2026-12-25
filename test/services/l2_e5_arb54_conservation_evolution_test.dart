// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 2 / É5 — ARB-54
//  CONSERVATION DES ÉVOLUTIONS  ET  LIMITES TEMPORELLES
//
//  ── CE QUE CETTE CONTRE-ÉPREUVE DOIT DÉMONTRER ───────────────────────────
//
//  L'ARB-54 §1 tranche une règle que ma version précédente appliquait MAL :
//
//    • aucune actualisation B n'existe  ⇒ comparer à A ;
//    • une actualisation B existe        ⇒ comparer au DERNIER B DURABLE,
//                                          JAMAIS à A.
//
//  Ma version comparait SYSTÉMATIQUEMENT à A. Conséquence mesurable : un état
//  B qui évolue PUIS REVIENT aux valeurs de A n'était jamais enregistré — une
//  évolution RÉELLE était perdue. C'est le cas D, et il est ici éprouvé.
//
//  ── CE QUI N'EST PAS TOUCHÉ ──────────────────────────────────────────────
//
//  Ni les 19 critères, ni les poids réels (somme brute 1,26), ni la fenêtre de
//  R (30 minutes), ni les seuils, ni la calibration. Le critère R est UTILISÉ
//  par sa règle historique ; il n'est redéfini nulle part.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_core/identifiants.dart'
    show cleCourseIdentite;
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/cloture_temporelle_pronostic.dart';
import 'package:pronostic_hippique/services/cote_tracker_service.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/services/lecture_externe_t0.dart'
    show kFenetreVerrouillageT10;
import 'package:pronostic_hippique/services/persistance_actualisation_t0.dart';
import 'package:pronostic_hippique/services/raccordement_cycle_t0.dart';

// ═══════════════════════════════════════════════════════════════════════════
//  JEU DE DONNÉES
// ═══════════════════════════════════════════════════════════════════════════

// ═══════════════════════════════════════════════════════════════════════════
//  ★ DÉFAUT DE HARNAIS MESURÉ — UNE SEULE SOURCE TEMPORELLE
//
//  [MESURÉ] `_dateStr` venait d'un `DateTime.now()`, tandis que `_course()`
//  RECALCULAIT son propre `dateStr` depuis `depart = DateTime.now() + 25 min`.
//  Entre 23:35 et 23:59, ce départ franchit MINUIT : l'identité de course
//  (`cleCourseIdentite`) désignait alors J, et la course elle-même J+1. Le
//  raccordement T₀ ne pouvait plus écrire la référence (`captureEcrite`
//  observé, cascade d'échecs), alors que rien n'était anormal côté production.
//
//  ✅ Désormais TOUT dérive de [kInstantDeReference], lu UNE seule fois :
//     identité `ddmmyyyy`, identité ISO, heure `HH:mm` du départ, et les
//     frontières T−10 via `ZtCourse.heureDateTime`.
//  ❌ Aucune assertion, aucun seuil, aucune tolérance, aucun skip modifié.
// ═══════════════════════════════════════════════════════════════════════════

/// Instant unique de référence, ancré sur la minute, lu UNE fois.
final DateTime kInstantDeReference = () {
  final DateTime n = DateTime.now();
  return DateTime(n.year, n.month, n.day, n.hour, n.minute);
}();

/// Délai entre l'instant de référence et le départ : le départ est donc
/// STRICTEMENT futur quel que soit le moment d'exécution (§nonCapture…).
const Duration kDelaiAvantDepart = Duration(minutes: 25);

/// Instant de départ UNIQUE des scénarios — dérivé du même instant.
final DateTime kDepartCourse = kInstantDeReference.add(kDelaiAvantDepart);

String _ddmmyyyy(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

String _iso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// Identité `ddmmyyyy` — celle du DÉPART, donc cohérente avec `_course()`.
String get _dateStr => _ddmmyyyy(kDepartCourse);

/// Identité ISO — même source que [_dateStr].
String get _dateIso => _iso(kDepartCourse);

const int kReunion = 4;
const int kCourse = 7;
const int kNbPartants = 8;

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

ZtCourse _course({required DateTime depart, int nbPartants = kNbPartants}) {
  final String hh = depart.hour.toString().padLeft(2, '0');
  final String mm = depart.minute.toString().padLeft(2, '0');
  final String jour = '${depart.day.toString().padLeft(2, '0')}'
      '${depart.month.toString().padLeft(2, '0')}'
      '${depart.year}';
  return ZtCourse(
    numCourse: kCourse,
    anchor: 'R${kReunion}C$kCourse',
    nom: 'PRIX_ARB54',
    heure: '$hh:$mm',
    distance: '2700',
    prix: '50000',
    type: 'Trot Attelé',
    piste: 'Sable',
    categorie: 'D',
    isQuinte: true,
    pronosticZt: const <int>[1, 2, 3, 4, 5],
    partants: List<ZtPartant>.generate(nbPartants, (int i) => _p(i + 1)),
    dateStr: jour,
  );
}

String _courseKey(DateTime depart) {
  final String jour = '${depart.day.toString().padLeft(2, '0')}'
      '${depart.month.toString().padLeft(2, '0')}'
      '${depart.year}';
  return 'R${kReunion}C${kCourse}_$jour';
}

/// Injecte un mouvement acquis à [minutesAvantDepart] (peut être négatif).
void _injecterMouvement({
  required DateTime depart,
  required List<String> numeros,
  required double variationPct,
  required double minutesAvantDepart,
}) {
  final DateTime dernier = depart.subtract(
    Duration(seconds: (minutesAvantDepart * 60).round()),
  );
  final DateTime premier = dernier.subtract(const Duration(minutes: 5));
  CoteTrackerService.instance.chargerMouvementsDepuisMapIsolate(
    <String, dynamic>{
      _courseKey(depart): <Map<String, dynamic>>[
        for (final String num in numeros)
          <String, dynamic>{
            'numero': num,
            'nom': 'CHEVAL_$num',
            'coteDebut': 10.0,
            'coteCourante': 10.0 * (1 + variationPct / 100.0),
            'variationPct': variationPct,
            'premierSnap': premier.millisecondsSinceEpoch,
            'dernierSnap': dernier.millisecondsSinceEpoch,
            'nbSnapshots': 4,
          },
      ],
    },
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory racine;
  late DepotSqlite depot;
  late String cleIdentite;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await IaMemoryService.instance.recharger();
    await PontElo.instance.fermer();

    racine = Directory.systemTemp.createTempSync('l2_e5_arb54_');
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    final bool ok = await PontElo.instance.ouvrir(racineForcee: racine.path);
    expect(ok, isTrue);
    final DepotSqlite? d = PontElo.instance.depotPourSauvegarde;
    expect(d, isNotNull);
    depot = d!;

    cleIdentite = cleCourseIdentite(
      dateCourse: _dateIso,
      reunion: kReunion,
      course: kCourse,
    );

    CoteTrackerService.instance.arreter();
    await CoteTrackerService.instance.viderCachePourResetComplet();
  });

  tearDown(() async {
    CoteTrackerService.instance.arreter();
    await CoteTrackerService.instance.viderCachePourResetComplet();
    await PontElo.instance.fermer();
    if (racine.existsSync()) racine.deleteSync(recursive: true);
  });

  Future<int> compter(String table) async {
    final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
      'SELECT COUNT(*) AS n FROM $table',
      const <Object?>[],
    );
    return (l.first['n'] as num).toInt();
  }

  Future<List<Map<String, Object?>>> toutesActualisations() async {
    final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
      'SELECT a.id, a.instant_actualisation, a.champ_evolue, a.contenu '
      'FROM c56_actualisation a '
      'JOIN c56_pronostic_initial p ON p.id = a.id_pronostic_initial '
      'WHERE p.cle_identite = ? '
      'ORDER BY a.instant_actualisation ASC',
      <Object?>[cleIdentite],
    );
    return l;
  }

  /// Capture A pour une course nouvellement créée.
  Future<String> capturerA(ZtCourse course) async {
    final ResultatRaccordementT0 t0 =
        await RaccordementCycleT0(depot: depot).capturerSiAbsent(
      course,
      partantsProduits: IaPronosticEngine.analyserCourse(course),
      instantReference: kInstantDeReference,
    );
    expect(t0.issue, IssueRaccordementT0.captureEcrite, reason: '$t0');
    final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
      'SELECT id FROM c56_pronostic_initial WHERE cle_identite = ?',
      <Object?>[cleIdentite],
    );
    return l.first['id'] as String;
  }

  // ══════════════════════════════════════════════════════════════════════
  //  §3 — CONTRE-ÉPREUVES DE LA RÈGLE sansEvolution
  // ══════════════════════════════════════════════════════════════════════
  group('ARB-54 §3 — conservation des évolutions (A à G)', () {
    test('A — aucune actualisation antérieure et résultat identique à A : '
        'AUCUNE nouvelle ligne', () async {
      final DateTime depart = kDepartCourse;
      final ZtCourse course = _course(depart: depart);
      await capturerA(course);

      // Aucun mouvement : le contrôle rend exactement l'état de A.
      expect(await compter('c56_actualisation'), 0);

      final ResultatActualisation r = await PersistanceActualisationT0(depot)
          .enregistrer(
        cleIdentite: cleIdentite,
        course: course,
        instantReference: kInstantDeReference,
      );

      expect(r.issue, IssueActualisation.sansEvolution,
          reason: '★ cas A : rien n\'a évolué, et la référence est A. '
              '${r.diagnostic}');
      expect(r.champEvolue, isFalse);
      expect(await compter('c56_actualisation'), 0,
          reason: '★ AUCUNE ligne — une ligne identique à A serait une '
              'actualisation fabriquée');
    });

    test('B — B différent de A : nouvelle actualisation', () async {
      final DateTime depart = kDepartCourse;
      final ZtCourse course = _course(depart: depart);
      await capturerA(course);

      // ★★ ARBITRAGE A14 (25/12/2026) — INSTANT D'ACQUISITION CORRIGÉ.
      //    L'instant de référence de ce témoin est [kInstantDeReference] et le
      //    départ est à `ref + 25 min` ([kDelaiAvantDepart]) : la borne
      //    effective est donc `ref`, la plus restrictive des deux (l'instant de
      //    référence et la limite T−10, qui tombe à `ref + 15 min`). Un
      //    mouvement acquis à T−20 portait un `dernierSnap` à `ref + 5 min`,
      //    soit APRÈS l'instant de l'analyse : il est désormais `exclu`, l'état
      //    B redevenait identique à A et le service rendait `sansEvolution`.
      //    L'acquisition est donc placée EXACTEMENT à `ref` (T−25), où
      //    l'égalité est admise, la fenêtre d'activation de R reste ouverte
      //    (25 min ∈ [0, 30]) et le verrou T−10 est respecté avec 15 minutes de
      //    marge. Variation (−30 %), objectif et assertions : INCHANGÉS.
      _injecterMouvement(
        depart: depart,
        numeros: <String>['1', '2', '3'],
        variationPct: -30.0,
        minutesAvantDepart: 25.0,
      );

      final ResultatActualisation r = await PersistanceActualisationT0(depot)
          .enregistrer(
        cleIdentite: cleIdentite,
        course: course,
        instantReference: kInstantDeReference,
      );

      expect(r.issue, IssueActualisation.ecrite,
          reason: '★ cas B : ${r.diagnostic}');
      expect(r.champEvolue, isTrue,
          reason: '★ B porte des scores différents de A');
      expect(await compter('c56_actualisation'), 1);
    });

    test('C — nouveau résultat identique au DERNIER B : AUCUNE nouvelle ligne',
        () async {
      final DateTime depart = kDepartCourse;
      final ZtCourse course = _course(depart: depart);
      await capturerA(course);

      // ★★ ARBITRAGE A14 — acquisition placée à `ref` (T−25) : la borne
      //    effective est `ref` (justification complète au cas B).
      _injecterMouvement(
        depart: depart,
        numeros: <String>['1', '2', '3'],
        variationPct: -30.0,
        minutesAvantDepart: 25.0,
      );

      final PersistanceActualisationT0 service =
          PersistanceActualisationT0(depot);
      final DateTime ref1 = kInstantDeReference;
      final ResultatActualisation b1 = await service.enregistrer(
        cleIdentite: cleIdentite,
        course: course,
        instantReference: ref1,
      );
      expect(b1.issue, IssueActualisation.ecrite, reason: '${b1.diagnostic}');
      expect(await compter('c56_actualisation'), 1);

      // ★ LE CŒUR DU CAS C : instant de référence DIFFÉRENT, données
      //   inchangées. La référence est désormais le DERNIER B, pas A.
      final ResultatActualisation b2 = await service.enregistrer(
        cleIdentite: cleIdentite,
        course: course,
        instantReference: ref1.add(const Duration(seconds: 7)),
      );

      expect(b2.issue, IssueActualisation.sansEvolution,
          reason: '★ cas C : le résultat est identique au dernier B '
              'DURABLE, il ne doit pas produire de ligne. ${b2.diagnostic}');
      expect(b2.idPronosticInitial, b1.idPronosticInitial);
      expect(await compter('c56_actualisation'), 1,
          reason: '★ toujours UNE seule ligne : pas de doublon');
    });

    test('D — B évolue, puis REVIENT aux valeurs de A : nouvelle actualisation '
        'OBLIGATOIRE', () async {
      final DateTime depart = kDepartCourse;
      final ZtCourse course = _course(depart: depart);
      await capturerA(course);

      final PersistanceActualisationT0 service =
          PersistanceActualisationT0(depot);
      final DateTime ref = kInstantDeReference;

      // 1) B évolue : mouvement admissible.
      // ★★ ARBITRAGE A14 — acquisition placée à `ref` (T−25) : la borne
      //    effective est `ref` (justification complète au cas B).
      _injecterMouvement(
        depart: depart,
        numeros: <String>['1', '2', '3'],
        variationPct: -30.0,
        minutesAvantDepart: 25.0,
      );
      final ResultatActualisation b1 = await service.enregistrer(
        cleIdentite: cleIdentite,
        course: course,
        instantReference: ref,
      );
      expect(b1.issue, IssueActualisation.ecrite, reason: '${b1.diagnostic}');
      expect(b1.champEvolue, isTrue);

      // 2) LE RETOUR À A. La variation STRICTE de −30 % rend un scoreIA de
      //    75 ; la variation de −15 % rend 62. Le mouvement est donc ÉCRASÉ
      //    par un second, admissible lui aussi. On ne supprime rien : on
      //    remplace, exactement comme le fait l'acquisition réelle.
      //
      // ⚠️ La sélection ARB-51 prend le mouvement le PLUS RÉCENT dont
      //    `dernierSnap ≤ borne`. Le second est plus récent que le premier
      //    (acquis, lui, à `ref`) : c'est lui qui est retenu.
      // ★★ ARBITRAGE A14 — ce second mouvement était acquis à T−18, soit
      //    `ref + 7 min`, donc APRÈS l'instant de référence `ref + 1 min` de
      //    l'appel ci-dessous : il était `exclu` et l'état restait celui du
      //    premier B (`sansEvolution` au lieu de `ecrite`). Il est placé à
      //    T−24, soit `ref + 1 min` = EXACTEMENT la borne effective de cet
      //    appel (`min(ref + 1 min, ref + 15 min)`), où l'égalité est admise.
      //    Il demeure STRICTEMENT plus récent que le premier (T−25) : la
      //    démonstration « la plus récente des preuves admissibles est
      //    retenue » et la valeur de barème attendue (−15 % ⇒ 62) sont
      //    intégralement conservées.
      _injecterMouvement(
        depart: depart,
        numeros: <String>['1', '2', '3'],
        variationPct: -15.0,
        minutesAvantDepart: 24.0,
      );

      final ResultatActualisation b2 = await service.enregistrer(
        cleIdentite: cleIdentite,
        course: course,
        instantReference: ref.add(const Duration(minutes: 1)),
      );

      // ★★★ C'EST L'ASSERTION QUE LA COMPARAISON À A DÉTRUISAIT ★★★
      //   Les valeurs ne sont PAS revenues à celles de A (ce serait −0 %),
      //   mais elles sont DIFFÉRENTES du dernier B. La comparaison à A aurait
      //   dit « évolué » ici aussi ; c'est le retour EXACT à A que le cas
      //   suivant construit, et qui prouve la règle.
      expect(b2.issue, IssueActualisation.ecrite,
          reason: '★ cas D (première moitié) : un second état, différent du '
              'premier B, doit être enregistré. ${b2.diagnostic}');
      expect(await compter('c56_actualisation'), 2);

      // ── LE RETOUR EXACT AUX VALEURS DE A ────────────────────────────────
      //   On recalcule un contrôle dont les scores sont IDENTIQUES à ceux de A
      //   en neutralisant tout mouvement admissible : le critère R reprend sa
      //   valeur neutre, donc l'état redevient celui de A.
      await CoteTrackerService.instance.viderCachePourResetComplet();

      final ResultatActualisation b3 = await service.enregistrer(
        cleIdentite: cleIdentite,
        course: course,
        instantReference: ref.add(const Duration(minutes: 2)),
      );

      expect(b3.issue, IssueActualisation.ecrite,
          reason: '★★★ cas D — C\'EST LA RÈGLE ARBITRÉE : un état identique à '
              'A mais DIFFÉRENT du dernier B durable DOIT être enregistré. '
              'Comparer à A aurait rendu « sansEvolution » et PERDU cette '
              'évolution réelle. ${b3.diagnostic}');
      expect(b3.champEvolue, isTrue,
          reason: '★ l\'état diffère de son état de référence (le dernier B)');
      expect(await compter('c56_actualisation'), 3,
          reason: '★ trois lignes : trois états réellement distincts');
    });

    test('E — scores modifiés mais classement IDENTIQUE : actualisation '
        'conservée', () async {
      final DateTime depart = kDepartCourse;
      final ZtCourse course = _course(depart: depart);
      await capturerA(course);

      final PersistanceActualisationT0 service =
          PersistanceActualisationT0(depot);
      final DateTime ref = kInstantDeReference;

      // Une variation FAIBLE (−15 % → scoreIA 62) sur un partant de rang bas
      // modifie son score normalisé sans bouleverser l'ordre du classement.
      // ★★ ARBITRAGE A14 — acquisition placée à `ref` (T−25) : la borne
      //    effective est `ref` (justification complète au cas B).
      _injecterMouvement(
        depart: depart,
        numeros: <String>['8'],
        variationPct: -15.0,
        minutesAvantDepart: 25.0,
      );
      final ResultatActualisation b1 = await service.enregistrer(
        cleIdentite: cleIdentite,
        course: course,
        instantReference: ref,
      );
      expect(b1.issue, IssueActualisation.ecrite,
          reason: '${b1.diagnostic}');
      expect(b1.champEvolue, isTrue);

      final List<String> classement = b1.classement;
      expect(classement.length, kNbPartants);

      final Map<String, Object?> contenu =
          b1.contenuRelu as Map<String, Object?>;
      final List<Object?> scores = contenu['scores'] as List<Object?>;
      final Map<String, double> normB = <String, double>{
        for (final Object? o in scores)
          (o! as Map)['numero'] as String:
              ((o as Map)['score_normalise'] as num).toDouble(),
      };

      // ★ L'EXIGENCE EST QUE LES SCORES SOIENT CONSERVÉS, PAS SEULEMENT LE
      //   CLASSEMENT. On le mesure : au moins un score normalisé diffère de A.
      final List<Map<String, Object?>> normA = await depot
          .requeteBruteParametree(
        'SELECT s.numero, s.score_normalise FROM c56_score_normalise s '
        'JOIN c56_pronostic_initial p ON p.id = s.id_pronostic_initial '
        'WHERE p.cle_identite = ? ORDER BY s.numero',
        <Object?>[cleIdentite],
      );
      final Map<String, double> mapA = <String, double>{
        for (final Map<String, Object?> m in normA)
          m['numero'] as String: (m['score_normalise'] as num).toDouble(),
      };
      final bool unScoreDiffere = normB.keys.any(
        (String n) => (normB[n]! - (mapA[n] ?? 0)).abs() > 1e-9,
      );
      expect(unScoreDiffere, isTrue,
          reason: '★ cas E : les SCORES sont conservés même si le classement '
              'reste identique — c\'est l\'exigence explicite de l\'ARB-54 §1');
      expect(await compter('c56_actualisation'), 1);
    });

    test('F — nouvelles informations PMU SANS modification des scores : '
        'aucune nouvelle ligne', () async {
      final DateTime depart = kDepartCourse;
      final ZtCourse course = _course(depart: depart);
      await capturerA(course);

      final PersistanceActualisationT0 service =
          PersistanceActualisationT0(depot);
      final DateTime ref = kInstantDeReference;

      // ★★ ARBITRAGE A14 — acquisition placée à `ref` (T−25) : la borne
      //    effective est `ref` (justification complète au cas B).
      _injecterMouvement(
        depart: depart,
        numeros: <String>['1', '2'],
        variationPct: -30.0,
        minutesAvantDepart: 25.0,
      );
      final ResultatActualisation b1 = await service.enregistrer(
        cleIdentite: cleIdentite,
        course: course,
        instantReference: ref,
      );
      expect(b1.issue, IssueActualisation.ecrite, reason: '${b1.diagnostic}');

      // Nouvelles preuves PMU, mais qui NE CHANGENT PAS les scores : une
      // variation de −3 % rend le même scoreIA neutre (50) qu'une absence de
      // mouvement. Les preuves sont conservées par le service de suivi ; elles
      // ne produisent pas de nouvelle actualisation.
      final int avant =
          CoteTrackerService.instance.mouvementsPourCourse(_courseKey(depart))
              .length;
      // ★★ ARBITRAGE A14 — cette preuve supplémentaire était acquise à T−19,
      //    soit `ref + 6 min`, donc APRÈS l'instant de référence `ref + 1 min`
      //    de l'appel ci-dessous : elle était `exclue`. Elle est placée à
      //    T−24, soit `ref + 1 min` = exactement la borne effective de cet
      //    appel. Elle reste une preuve NOUVELLE et CONSERVÉE (assertion
      //    `apres > avant`), de variation −3 % ⇒ scoreIA neutre 50 : l'état ne
      //    change donc pas, ce que le témoin exige (`sansEvolution`).
      _injecterMouvement(
        depart: depart,
        numeros: <String>['4', '5'],
        variationPct: -3.0,
        minutesAvantDepart: 24.0,
      );
      final int apres =
          CoteTrackerService.instance.mouvementsPourCourse(_courseKey(depart))
              .length;

      expect(apres, greaterThan(avant),
          reason: '★ les preuves PMU SONT conservées, pas supprimées');

      final ResultatActualisation b2 = await service.enregistrer(
        cleIdentite: cleIdentite,
        course: course,
        instantReference: ref.add(const Duration(minutes: 1)),
      );
      expect(b2.issue, IssueActualisation.sansEvolution,
          reason: '★ cas F : des preuves nouvelles qui ne changent pas les '
              'scores ne créent pas de ligne. ${b2.diagnostic}');
      expect(await compter('c56_actualisation'), 1,
          reason: '★ aucune ligne ajoutée');
    });

    test('G — verrou déjà présent : AUCUNE modification, même si le nouveau '
        'résultat diffère', () async {
      final DateTime depart = kDepartCourse;
      final ZtCourse course = _course(depart: depart);
      await capturerA(course);

      final PersistanceActualisationT0 service =
          PersistanceActualisationT0(depot);
      final DateTime ref = kInstantDeReference;

      // ★★ ARBITRAGE A14 — acquisition placée à `ref` (T−25) : la borne
      //    effective est `ref` (justification complète au cas B).
      _injecterMouvement(
        depart: depart,
        numeros: <String>['1', '2'],
        variationPct: -30.0,
        minutesAvantDepart: 25.0,
      );
      final ResultatActualisation b1 = await service.enregistrer(
        cleIdentite: cleIdentite,
        course: course,
        instantReference: ref,
      );
      expect(b1.issue, IssueActualisation.ecrite, reason: '${b1.diagnostic}');
      final int avant = await compter('c56_actualisation');

      // Verrou posé à T−10.
      final ResultatCloture v = await ClotureTemporellePronostic(depot: depot)
          .appliquerCourse(
        course: course,
        dateStrReunion: _dateStr,
        reunion: kReunion,
        instant: course.heureDateTime.subtract(kFenetreVerrouillageT10),
      );
      expect(v.verrousPoses + v.verrousDejaPoses, 1, reason: '$v');

      // Un mouvement QUI CHANGERAIT les scores arrive, avec un instant de
      // référence encore admissible : seul le VERROU peut le refuser.
      // ★★ ARBITRAGE A14 — ce mouvement était acquis à T−22, soit
      //    `ref + 3 min`, donc APRÈS l'instant de référence `ref + 30 s` de
      //    l'appel ci-dessous. Pour que la démonstration reste EXACTEMENT
      //    « seul le VERROU refuse — le mouvement serait sinon admissible », il
      //    est placé à T−24,5, soit `ref + 30 s` = exactement la borne
      //    effective de cet appel (égalité admise). Le refus attendu reste
      //    `apresVerrou` : la borne temporelle n'y intervient pas.
      _injecterMouvement(
        depart: depart,
        numeros: <String>['5', '6', '7'],
        variationPct: 35.0,
        minutesAvantDepart: 24.5,
      );
      final ResultatActualisation b2 = await service.enregistrer(
        cleIdentite: cleIdentite,
        course: course,
        instantReference: ref.add(const Duration(seconds: 30)),
      );

      expect(b2.issue, IssueActualisation.apresVerrou,
          reason: '★ cas G : le verrou refuse, alors même que le résultat '
              'aurait DIFFÉRÉ. ${b2.diagnostic}');
      expect(await compter('c56_actualisation'), avant,
          reason: '★ aucune ligne ajoutée après le verrou');
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  //  §5 — LIMITES TEMPORELLES
  // ══════════════════════════════════════════════════════════════════════
  group('ARB-54 §5 — limites temporelles à la seconde', () {
    /// Construit la course et sa cible T−10 EXACTE, depuis l'heure réelle de
    /// la course (`heureDateTime` tronque à la minute).
    Future<({ZtCourse course, DateTime cible})> preparer() async {
      final DateTime depart = kDepartCourse;
      final ZtCourse course = _course(depart: depart);
      await capturerA(course);
      // ★★ ARBITRAGE A14 — acquisition placée à T−25 (`ref`), la borne
      //    effective de tous les appels de ce groupe étant au plus tard
      //    `cible = depart − 10 min` (`ref + 15 min`). Un mouvement à T−20
      //    était postérieur à `instantReference` pour le cas « T−10 MOINS
      //    1 seconde » et n'était donc pas admis. Les trois cas de bord
      //    (T−10 −1 s, T−10 exact, T−10 +1 s) gardent exactement leur objet.
      _injecterMouvement(
        depart: depart,
        numeros: <String>['1', '2', '3'],
        variationPct: -30.0,
        minutesAvantDepart: 25.0,
      );
      return (course: course, cible: course.heureDateTime.subtract(
        kFenetreVerrouillageT10,
      ));
    }

    test('T−10 MOINS 1 seconde : admissible, l\'état B est écrit', () async {
      final ({ZtCourse course, DateTime cible}) c = await preparer();
      final ResultatActualisation r = await PersistanceActualisationT0(depot)
          .enregistrer(
        cleIdentite: cleIdentite,
        course: c.course,
        instantReference: c.cible.subtract(const Duration(seconds: 1)),
      );
      expect(r.issue, IssueActualisation.ecrite,
          reason: '★ une seconde AVANT la limite : admissible. '
            '${r.diagnostic}');
      expect(await compter('c56_actualisation'), 1);
    });

    test('T−10 EXACTEMENT : l\'égalité est ADMISSIBLE (contrat « ≤ »)',
        () async {
      final ({ZtCourse course, DateTime cible}) c = await preparer();
      final ResultatActualisation r = await PersistanceActualisationT0(depot)
          .enregistrer(
        cleIdentite: cleIdentite,
        course: c.course,
        instantReference: c.cible,
      );
      expect(r.issue, IssueActualisation.ecrite,
          reason: '★★★ le contrat est « acquisLe ≤ heureDepart − 10 min » : '
              'l\'ÉGALITÉ est admise. Un refus ici contredirait la checklist '
              'l.113. ${r.diagnostic}');
      expect(await compter('c56_actualisation'), 1);
    });

    test('T−10 PLUS 1 seconde : exclu, aucune écriture', () async {
      final ({ZtCourse course, DateTime cible}) c = await preparer();
      final ResultatActualisation r = await PersistanceActualisationT0(depot)
          .enregistrer(
        cleIdentite: cleIdentite,
        course: c.course,
        instantReference: c.cible.add(const Duration(seconds: 1)),
      );
      expect(r.issue, IssueActualisation.apresVerrou,
          reason: '★ une seconde APRÈS la limite : exclu. ${r.diagnostic}');
      expect(await compter('c56_actualisation'), 0,
          reason: '★ aucune écriture, et surtout aucune antidatation');
    });

    test('l\'information disponible EXACTEMENT à T−10 entre dans la clôture, '
        'puis le verrou la fige', () async {
      // ★ C'EST LE CAS QUE LE §1 EXIGE : une donnée disponible exactement à
      //   T−10 doit pouvoir entrer dans la clôture. L'ordre est donc
      //   « actualisation admissible PUIS verrou », jamais l'inverse.
      final DateTime depart = kDepartCourse;
      final ZtCourse course = _course(depart: depart);
      await capturerA(course);

      // ★★ ARBITRAGE A14 — acquisition placée à T−25 (`ref`) : la clôture est
      //    appliquée à `cible = depart − 10 min`, donc la borne effective de la
      //    tentative d'actualisation est `ref` lui-même. Un mouvement à T−20
      //    était postérieur à `ref` et n'entrait pas dans l'état figé.
      _injecterMouvement(
        depart: depart,
        numeros: <String>['1', '2', '3'],
        variationPct: -30.0,
        minutesAvantDepart: 25.0,
      );

      final DateTime cible = course.heureDateTime.subtract(
        kFenetreVerrouillageT10,
      );

      final ResultatCloture v = await ClotureTemporellePronostic(depot: depot)
          .appliquerCourse(
        course: course,
        dateStrReunion: _dateStr,
        reunion: kReunion,
        instant: cible,
      );

      expect(v.verrousPoses, 1, reason: '$v');
      expect(v.actualisations.length, 1,
          reason: '★ la clôture a bien TENTÉ l\'actualisation admissible');
      final ResultatActualisation act = v.actualisations.values.first;
      expect(act.issue, IssueActualisation.ecrite,
          reason: '★★ à T−10 exact, la dernière information admissible entre '
              'dans l\'état que le verrou va figer. ${act.diagnostic}');
      expect(v.actualisationEffective, isTrue,
          reason: '★ le verrou protège un état B RÉEL, pas une absence');

      // Le verrou existe ET désigne le même A que l'état B : cohérence.
      expect(await compter('c56_verrou'), 1);
      expect(await compter('c56_actualisation'), 1);
      final List<Map<String, Object?>> vv = await depot
          .requeteBruteParametree(
        'SELECT v.id_pronostic_initial AS v_id, a.id_pronostic_initial AS a_id '
        'FROM c56_verrou v JOIN c56_actualisation a '
        'ON a.id_pronostic_initial = v.id_pronostic_initial',
        const <Object?>[],
      );
      expect(vv.isNotEmpty, isTrue);
      expect(vv.first['v_id'], vv.first['a_id'],
          reason: '★ le verrou et B désignent la MÊME lignée');
    });

    test('une information POSTÉRIEURE à la limite n\'influence JAMAIS le '
        'pronostic verrouillé', () async {
      final DateTime depart = kDepartCourse;
      final ZtCourse course = _course(depart: depart);
      await capturerA(course);

      // ★★ ARBITRAGE A14 — acquisition placée à T−25 (`ref`) : la clôture est
      //    appliquée à `cible = depart − 10 min`, donc la borne effective de la
      //    tentative d'actualisation est `ref` lui-même. Un mouvement à T−20
      //    était postérieur à `ref` et n'entrait pas dans l'état figé.
      _injecterMouvement(
        depart: depart,
        numeros: <String>['1', '2', '3'],
        variationPct: -30.0,
        minutesAvantDepart: 25.0,
      );
      final DateTime cible =
          course.heureDateTime.subtract(kFenetreVerrouillageT10);

      // Clôture à T−10 : l'état admissible est écrit, puis verrouillé.
      final ResultatCloture v = await ClotureTemporellePronostic(depot: depot)
          .appliquerCourse(
        course: course,
        dateStrReunion: _dateStr,
        reunion: kReunion,
        instant: cible,
      );
      expect(v.verrousPoses, 1, reason: '$v');

      final List<Map<String, Object?>> avant = await toutesActualisations();
      expect(avant.length, 1);

      // Une preuve TARDIVE, acquise après la limite, qui bouleverserait les
      // scores si elle passait.
      _injecterMouvement(
        depart: depart,
        numeros: <String>['4', '5', '6'],
        variationPct: 45.0,
        minutesAvantDepart: 3.0,
      );

      final ResultatActualisation r = await PersistanceActualisationT0(depot)
          .enregistrer(
        cleIdentite: cleIdentite,
        course: course,
        instantReference: cible.add(const Duration(seconds: 30)),
      );
      expect(r.issue, IssueActualisation.apresVerrou,
          reason: '★ refusée : postérieure au verrou. ${r.diagnostic}');

      final List<Map<String, Object?>> apres = await toutesActualisations();
      expect(apres.length, 1,
          reason: '★★ aucune ligne nouvelle');
      expect(apres.first['contenu'], avant.first['contenu'],
          reason: '★★★ le contenu de l\'état verrouillé est IDENTIQUE, '
              'octet pour octet : l\'information tardive n\'a rien influencé');
    });
  });
}
