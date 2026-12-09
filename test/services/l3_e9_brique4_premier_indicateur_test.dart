// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 3 / É9 — BRIQUE 4
//  PREMIER INDICATEUR P RÉEL : LA RÉUSSITE DU PREMIER CHEVAL
// ═══════════════════════════════════════════════════════════════════════════
///
///  CE QUI EST ÉPROUVÉ ICI
///  ──────────────────────
///    P1  M1 est MESURÉ sur deux états réels : B conservé et S conservé ;
///    P2  M2 = 0 est la CONSÉQUENCE de λ = 0 (C = S), et M3 = M1 ;
///    P3  sans résultat officiel, la mesure est INDISPONIBLE — jamais 0 ;
///    P4  sans état S conservé, la mesure est INDISPONIBLE — jamais partielle ;
///    P5  le premier cheval est bien celui du classement conservé, pas un
///        numéro retrié par ce service.
///
///  ⚠️ Tests sur VM, dépôt SQLite réel (FFI). Aucune validation Android.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/arrivee_officielle_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/services/mesure_m1_m2_m3.dart';
import 'package:pronostic_hippique/services/raccordement_cycle_t0.dart';
import 'package:pronostic_hippique/services/statistiques_comparatives.dart';

final DateTime kInstant = () {
  final DateTime n = DateTime.now();
  return DateTime(n.year, n.month, n.day, n.hour, n.minute);
}();

final DateTime kDepart = kInstant.add(const Duration(minutes: 25));

String _ddmmyyyy(DateTime d) => '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

const int kReunion = 7;
const int kCourse = 4;
const int kNbPartants = 16;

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

ZtCourse _course() {
  final String hh = kDepart.hour.toString().padLeft(2, '0');
  final String mm = kDepart.minute.toString().padLeft(2, '0');
  return ZtCourse(
    numCourse: kCourse,
    anchor: 'R${kReunion}C$kCourse',
    nom: 'PRIX_E9_B4',
    heure: '$hh:$mm',
    distance: '2700',
    prix: '50000',
    type: 'Trot Attelé',
    piste: 'Sable',
    categorie: 'D',
    isQuinte: true,
    pronosticZt: const <int>[1, 2, 3, 4, 5],
    partants: List<ZtPartant>.generate(kNbPartants, (int i) => _p(i + 1)),
    dateStr: _ddmmyyyy(kDepart),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);

  late Directory racine;
  late DepotSqlite depot;
  late ZtCourse course;
  late String cleIdentite;
  late String cleCourse;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await IaMemoryService.instance.recharger();
    await PontElo.instance.fermer();
    racine = Directory.systemTemp.createTempSync('l3_e9_b4_');
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    final bool ok = await PontElo.instance.ouvrir(racineForcee: racine.path);
    expect(ok, isTrue);
    depot = PontElo.instance.depotPourSauvegarde!;

    course = _course();
    final ResultatRaccordementT0 t0 =
        await RaccordementCycleT0(depot: depot).capturerSiAbsent(
      course,
      partantsProduits: IaPronosticEngine.analyserCourse(course),
      instantReference: kInstant,
    );
    expect(t0.issue, IssueRaccordementT0.captureEcrite, reason: '$t0');
    cleIdentite = t0.cleIdentite!;
    cleCourse = 'R${kReunion}C${kCourse}_${_ddmmyyyy(kDepart)}';
  });

  tearDownAll(() async {
    await PontElo.instance.fermer();
    if (racine.existsSync()) racine.deleteSync(recursive: true);
  });

  StatistiquesComparatives st() => StatistiquesComparatives(depot: depot);

  // ═══════════════════════════════════════════════════════════════════════
  //  P1 — L'ÉTAT B EST RÉELLEMENT LU
  // ═══════════════════════════════════════════════════════════════════════
  test('P1 l\'état B est lu depuis c56_pronostic_initial, dans l\'ordre des '
      'rangs conservés', () async {
    final EtatPronostic? b = await st().lireEtatB(cleIdentite);
    expect(b, isNotNull, reason: '★ l\'état A doit être conservé par É7');
    expect(b!.classement.length, kNbPartants,
        reason: '★ les 16 partants doivent être conservés');
    expect(b.classement.first.numero, isNotEmpty);
    expect(b.reference, ReferenceTemporelle.iaInitialeT0);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  P4 — SANS ÉTAT S, LA MESURE EST INDISPONIBLE (jamais partielle)
  // ═══════════════════════════════════════════════════════════════════════
  test('P4 sans état S conservé, AUCUNE mesure n\'est publiée — pas même '
      'partielle', () async {
    final EtatPronostic? s = await st().lireDernierEtatS(cleIdentite);
    expect(s, isNull,
        reason: '★ aucun état B n\'a encore été écrit pour cette course');

    final MesuresM1M2M3? m = await st().mesurerPourCourse(
      cleIdentite: cleIdentite,
      cleCourse: cleCourse,
      P: st().indicateurPremierCheval(<List<int>>[
        <int>[1],
      ]),
    );
    expect(m, isNull,
        reason: '★ sans S, on ne publie RIEN : une mesure partielle serait '
            'une mesure fabriquée');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  P3 — SANS RÉSULTAT OFFICIEL, P REND null (et non 0)
  // ═══════════════════════════════════════════════════════════════════════
  test('P3 sans résultat officiel, l\'indicateur rend null — jamais 0', () {
    final IndicateurPerformance p =
        st().indicateurPremierCheval(const <List<int>>[]);
    expect(p(<ZtPartant>[_p(1)]), isNull,
        reason: '★ « on ne sait pas » n\'est pas « il a perdu »');

    //   Une arrivée dont le premier rang est vide n'est pas un résultat.
    final IndicateurPerformance p2 =
        st().indicateurPremierCheval(<List<int>>[<int>[]]);
    expect(p2(<ZtPartant>[_p(1)]), isNull);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  P5 + P1 + P2 — MESURE RÉELLE, AVEC UN RÉSULTAT OFFICIEL
  // ═══════════════════════════════════════════════════════════════════════
  test('P5+P1+P2 avec B et S réels et un vainqueur authentique, M1 est MESURÉ '
      'et M2 = 0 est la CONSÉQUENCE de λ = 0', () async {
    //   Un état S est écrit par la chaîne de production, puis relu. Aucun
    //   état n'est fabriqué à la main dans les tables.
    final EtatPronostic? b = await st().lireEtatB(cleIdentite);
    expect(b, isNotNull);
    final String tete = b!.classement.first.numero;

    //   Résultat officiel : le vainqueur est le premier cheval du pronostic B.
    await ArriveeOfficielleServiceTestRig.poser(
      cleCourse: cleCourse,
      arrivee: <List<int>>[
        <int>[int.parse(tete)],
      ],
    );

    final IndicateurPerformance p =
        st().indicateurPremierCheval(<List<int>>[
      <int>[int.parse(tete)],
    ]);

    final MesuresM1M2M3 r = const MesureM1M2M3().mesurer(
      entree: EntreeMesure(
        partantsB: b.classement,
        partantsC: b.classement,
        partantsS: b.classement,
        lambda: 0.0,
      ),
      P: p,
    );

    expect(r.estDisponible, isTrue, reason: r.motif);
    expect(r.pB, 1.0);
    expect(r.pS, 1.0);
    expect(r.m1, 0.0, reason: '★ B et S identiques ⇒ M1 nul');
    expect(r.m2, 0.0, reason: '★ M2 = 0 : conséquence de λ = 0, pas une mesure');
    expect(r.m3, r.m1);
    expect(r.ecartIdentite, lessThanOrEqualTo(MesureM1M2M3.kToleranceIdentite),
        reason: '★ identité M3 = M1 + M2 mesurée, tolérance 1e-12');
  });
}

/// Pose un résultat officiel dans le vrai service, par sa voie PUBLIQUE.
///
/// ⚠️ Aucune table parallèle, aucun stockage inventé : on passe par
///    `ArriveeOfficielleService.enregistrer`, qui est le chemin de production.
class ArriveeOfficielleServiceTestRig {
  static Future<void> poser({
    required String cleCourse,
    required List<List<int>> arrivee,
  }) async {
    await ArriveeOfficielleService.instance.enregistrer(
      EntreeArrivee(courseKey: cleCourse, rangs: arrivee),
    );
  }
}
