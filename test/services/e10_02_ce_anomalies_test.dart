// ignore_for_file: avoid_print
// ═══════════════════════════════════════════════════════════════════════════
//  E10-02 — CONTRE-ÉPREUVES DES ANOMALIES DÉCOUVERTES (NON CORRIGÉES)
//
//  Ce fichier N'EST PAS dans la suite permanente : ses assertions ÉCHOUENT sur
//  le code actuel (HEAD ffa3a5b). Il est conservé hors de `test/`, avec son
//  journal, pour servir de contre-épreuve « avant correction » le jour où une
//  correction sera autorisée.
//
//  Chaque assertion énonce le comportement SÛR attendu ; la valeur réellement
//  mesurée est imprimée sur une ligne `MES|`.
// ═══════════════════════════════════════════════════════════════════════════
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_core/depot.dart';
import 'package:pronostic_hippique/data/connaissances/_core/identifiants.dart'
    show cleCourseIdentite;
import 'package:pronostic_hippique/data/connaissances/_services/depot_pronostics_externes.dart';
import 'package:pronostic_hippique/data/connaissances/_services/purge_pronostics_sqlite.dart';
import 'package:pronostic_hippique/services/arrivee_officielle_service.dart';
import 'package:pronostic_hippique/services/chaine_financiere_officielle.dart';
import 'package:pronostic_hippique/services/gain_calculator.dart'
    show RapportPmu;
import 'package:pronostic_hippique/services/resultat_officiel_repository.dart';
import 'package:pronostic_hippique/services/statistiques_comparatives.dart';

void m(String s) => print('MES|$s');

String iso(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String isoIlYa(int jours) =>
    iso(DateTime.now().toUtc().subtract(Duration(days: jours)));

String ci(IdentiteCoursePmu i) => cleCourseIdentite(
    dateCourse: iso(i.date), reunion: i.numReunion, course: i.numCourse);

IdentiteCoursePmu idv(int r, int c, DateTime d) =>
    IdentiteCoursePmu.construire(date: d, numReunion: r, numCourse: c)!;

RapportPmu tierce(String combi) => RapportPmu(
      typePari: 'E_TIERCE',
      combinaison: combi,
      dividende: 42.0,
      estOrdre: true,
      libelleOfficiel: 'e-Tiercé Ordre',
      codePariOfficiel: 'E_TIERCE',
      rangCombinaisonPayable: 1,
      miseBaseCentimes: 100,
    );

String contenu(Object r, Object c, String dateIso) =>
    '{"version":1,"auteurRevendique":"CE","classement":[3,1,7],'
    '"reunion":$r,"course":$c,"dateCourse":"$dateIso"}';

Map<String, dynamic> sauvegarde(String mois, Map<String, Object?> entrees) =>
    <String, dynamic>{
      'shards': <String, dynamic>{
        ResultatOfficielRepository.cleStockageMois(mois):
            jsonEncode(<String, Object?>{'version': 1, 'entrees': entrees}),
      },
    };

Map<String, Object?> entreeJson(
        Object r, Object c, String ddmmyyyy, List<List<int>> arr, String combi) =>
    <String, Object?>{
      'numReunion': r,
      'numCourse': c,
      'date': ddmmyyyy,
      'arriveeGroupes': arr,
      'arriveeDefinitive': true,
      'rapports': <Object?>[tierce(combi).toJson()],
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory racine;
  late DepotSqlite depot;
  final purge = PurgePronosticsSqlite.instance;
  final repo = ResultatOfficielRepository.instance;
  final DateTime j10 = DateTime(2026, 12, 10);
  const List<List<int>> arrR7C14 = <List<int>>[<int>[3], <int>[1], <int>[7]];

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await repo.viderPourTest();
    repo.derniereErreur = null;
    await repo.charger();
    ArriveeOfficielleService.instance.viderMemoireSeulement();
    ArriveeOfficielleService.instance.derniereErreur = null;
    await ArriveeOfficielleService.instance.charger();
    await PontElo.instance.fermer();
    racine = Directory.systemTemp.createTempSync('e10_02_ce_');
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    expect(await PontElo.instance.ouvrir(racineForcee: racine.path), isTrue);
    depot = PontElo.instance.depotPourSauvegarde!;
    purge.injecterDependancesPourTest(depot: depot, s2: null, l0: null);
  });

  tearDown(() async {
    purge.reinitialiserInjectionsPourTest();
    await PontElo.instance.fermer();
    if (racine.existsSync()) racine.deleteSync(recursive: true);
  });

  Future<DepotConnaissances?> fournisseur() async => depot;

  // ═════════════════════════════════════════════════════════════════════════
  //  AN-1 — L1 : la clé de stockage et l'identité portée par l'entrée
  //         désignent DEUX courses valides différentes
  // ═════════════════════════════════════════════════════════════════════════

  Future<void> restaurerIncoherent() async {
    final rr = await repo.restaurerDepuisBackup(sauvegarde(
        '2026-12', <String, Object?>{
      'R1C1_10122026': entreeJson(7, 14, '10122026', arrR7C14, '3-1-7'),
    }));
    m('AN-1 restauration : $rr');
  }

  test('AN-1.a — une entrée L1 n\'est jamais servie sous une identité qu\'elle '
      'ne porte pas', () async {
    await restaurerIncoherent();
    final r1c1 = idv(1, 1, j10);
    final e = repo.entreePourIdentite(r1c1);
    m('AN-1.a entreePourIdentite(R1C1).identite=${e?.identite.courseKey} '
        'arrivee=${e?.arriveeGroupes}');
    expect(e == null || e.identite == r1c1, isTrue,
        reason: '★ DÉFAUT : l\'entrée rendue pour R1C1 porte l\'identité '
            '${e?.identite.courseKey}');
  });

  test('AN-1.b — l\'arrivée officielle de R7C14 n\'est pas attribuée à R1C1',
      () async {
    await restaurerIncoherent();
    final st = StatistiquesComparatives(depot: depot);
    final a = st.arriveeOfficiellePourIdentite(idv(1, 1, j10));
    m('AN-1.b arriveeOfficiellePourIdentite(R1C1)=$a');
    expect(a, isNull,
        reason: '★ DÉFAUT : R1C1 reçoit $a, qui est l\'arrivée de R7C14');
  });

  test('AN-1.c — le raccordement n\'écrit pas le résultat de R7C14 sur le '
      'pronostic de R1C1', () async {
    await restaurerIncoherent();
    await depot.insererPronostic(
        empreinte: 'p-R1C1', contenu: contenu(1, 1, iso(j10)), dateCourse: iso(j10));
    await depot.insererPronostic(
        empreinte: 'p-R7C14', contenu: contenu(7, 14, iso(j10)), dateCourse: iso(j10));
    final rap1 = await raccorderResultatOfficielCourse(
        identite: idv(1, 1, j10), fournisseurDepot: fournisseur);
    final rap7 = await raccorderResultatOfficielCourse(
        identite: idv(7, 14, j10), fournisseurDepot: fournisseur);
    final lignes = await depot.chargerPronosticsAvecEmpreinte(iso(j10));
    final Map<String, String?> ro = <String, String?>{
      for (final l in lignes) l.empreinte: l.resultatOfficiel,
    };
    m('AN-1.c raccord(R1C1)=${rap1.statut.name}/${rap1.marquees} '
        'raccord(R7C14)=${rap7.statut.name}/${rap7.marquees} lignes=$ro');
    expect(ro['p-R1C1'], isNull,
        reason: '★ DÉFAUT : `pronostics.resultat_officiel` du pronostic R1C1 '
            'vaut ${ro['p-R1C1']} — résultat d\'une AUTRE course, écrit en base');
  });

  test('AN-1.d — même incohérence par CHARGEMENT du stockage local', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      ResultatOfficielRepository.cleStockageMois('2026-12'):
          jsonEncode(<String, Object?>{
        'version': 1,
        'entrees': <String, Object?>{
          'R1C1_10122026': entreeJson(7, 14, '10122026', arrR7C14, '3-1-7'),
        },
      }),
    });
    repo.oublierChargementPourTest();
    await repo.charger();
    final st = StatistiquesComparatives(depot: depot);
    final a = st.arriveeOfficiellePourIdentite(idv(1, 1, j10));
    m('AN-1.d derniereErreur=${repo.derniereErreur} '
        'arriveeOfficiellePourIdentite(R1C1)=$a');
    expect(a, isNull, reason: '★ DÉFAUT : même attribution après chargement');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  AN-2 — L1 : `fromJson` convertit numReunion / numCourse par `.toInt()`
  // ═════════════════════════════════════════════════════════════════════════

  test('AN-2 — une réunion 7.5 ou 1e20 lue en L1 ne fabrique aucune identité',
      () async {
    await repo.restaurerDepuisBackup(sauvegarde('2026-12', <String, Object?>{
      'R9C9_10122026': entreeJson(7.5, 14, '10122026', arrR7C14, '3-1-7'),
      'R7C15_10122026':
          entreeJson(1e20, 15, '10122026', <List<int>>[<int>[5]], '5-4-6'),
    }));
    final cles = repo.toutesLesEntrees.map((e) => e.identite.courseKey).toList();
    m('AN-2 identités conservées=$cles');
    expect(cles, isNot(contains('R7C14_10122026')),
        reason: '★ DÉFAUT : 7.5 est tronqué en 7 et fabrique R7C14');
    expect(cles.any((k) => k.startsWith('R9223372036854775807C')), isFalse,
        reason: '★ DÉFAUT : 1e20 est saturé à 9223372036854775807');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  AN-3 — L1 : entrée rangée dans le shard d'un AUTRE mois
  // ═════════════════════════════════════════════════════════════════════════

  test('AN-3 — toute entrée listée est relisible par sa propre identité',
      () async {
    await repo.restaurerDepuisBackup(sauvegarde('2026-11', <String, Object?>{
      'R7C14_10122026': entreeJson(7, 14, '10122026', arrR7C14, '3-1-7'),
    }));
    final st = StatistiquesComparatives(depot: depot);
    final res = await st.resoudreIdentitePmu(ci(idv(7, 14, j10)));
    final a = st.arriveeOfficiellePourIdentite(idv(7, 14, j10));
    m('AN-3 listees=${repo.toutesLesEntrees.map((e) => e.identite.courseKey).toList()} '
        'index.motif=${res.motif.name} arrivee=$a');
    for (final e in repo.toutesLesEntrees) {
      expect(identical(repo.entreePourIdentite(e.identite), e), isTrue,
          reason: '★ DÉFAUT : ${e.identite.courseKey} est listée (donc '
              'indexée « resolueParEntree ») mais illisible par identité');
    }
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  AN-4 — `DepotPronosticsExternes.pourCourse` filtre par `.toInt()`
  // ═════════════════════════════════════════════════════════════════════════

  test('AN-4 — un contenu de réunion 7.5 n\'est pas servi pour la réunion 7',
      () async {
    await depot.insererPronostic(
        empreinte: 'p-7.5', contenu: contenu(7.5, 14, iso(j10)), dateCourse: iso(j10));
    final l = await DepotPronosticsExternes.instance
        .pourCourse(dateCourse: iso(j10), reunion: 7, course: 14);
    m('AN-4 pourCourse(R7C14) rend ${l.length} ligne(s) : '
        '${l.map((x) => x['reunion']).toList()}');
    expect(l, isEmpty,
        reason: '★ DÉFAUT : la ligne de réunion 7.5 est servie comme R7C14');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  AN-5 — PURGE : colonne `date_course` ≠ `dateCourse` du contenu
  // ═════════════════════════════════════════════════════════════════════════

  test('AN-5 — la preuve d\'annulation d\'une AUTRE course ne supprime pas un '
      'pronostic', () async {
    final String d1 = isoIlYa(100); // colonne
    final String d2 = isoIlYa(99); //  contenu : une autre journée
    // Seule la course (d1, R1, C1) est annulée. (d2, R1, C1) n'a aucun statut.
    await depot.upsertCourse(
        id: 'co_${d1}_R1C1', dateCourse: d1, reunion: 1, course: 1,
        source: 'CE', hippodrome: 'TESTVILLE', statut: 'COURSE_ANNULEE');

    // TÉMOIN : ligne cohérente sur d2 ⇒ aucune preuve ⇒ conservée.
    await depot.insererPronostic(
        empreinte: 'p-coherent', contenu: contenu(1, 1, d2), dateCourse: d2,
        cleCourse: 'co_coherent');
    final temoin = await purge.executerPassage(
        mode: ModePurge.execution, respecterIntervalle: false);
    m('AN-5 témoin cohérent : supprimes=${temoin.supprimes} motifs=${temoin.parMotif}');
    expect(temoin.supprimes, 0, reason: 'témoin : rien ne prouve l\'annulation');

    // CAS : même contenu (d2, R1, C1), mais colonne d1.
    await depot.insererPronostic(
        empreinte: 'p-contradictoire', contenu: contenu(1, 1, d2).replaceFirst(
            '"CE"', '"CE2"'), dateCourse: d1, cleCourse: 'co_contradictoire');
    final r = await purge.executerPassage(
        mode: ModePurge.execution, respecterIntervalle: false);
    final restantes = <String>[
      for (final String d in <String>[d1, d2])
        for (final l in await depot.chargerPronosticsAvecEmpreinte(d)) l.empreinte,
    ];
    m('AN-5 cas contradictoire : supprimes=${r.supprimes} motifs=${r.parMotif} '
        'restantes=$restantes');
    expect(restantes, contains('p-contradictoire'),
        reason: '★ DÉFAUT : le pronostic dont le contenu désigne (d2,R1,C1) '
            'est supprimé sur la foi de l\'annulation de (d1,R1,C1)');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  AN-6 — L1 : un shard mensuel ILLISIBLE est écrasé par l'écriture suivante
  // ═════════════════════════════════════════════════════════════════════════

  test('AN-6 — une entrée illisible ne fait pas perdre les AUTRES résultats '
      'officiels du même mois', () async {
    final String cle = ResultatOfficielRepository.cleStockageMois('2026-12');
    String entree(String numReunion, int c) =>
        '{"numReunion":$numReunion,"numCourse":$c,"date":"10122026",'
        '"arriveeGroupes":[[1],[2]],"arriveeDefinitive":true,"rapports":[]}';
    //   R2C2 est SAINE. R3C3 porte `numReunion: 1e400` (JSON valide ⇒ Infinity).
    final String avant = '{"version":1,"entrees":{'
        '"R2C2_10122026":${entree('2', 2)},'
        '"R3C3_10122026":${entree('1e400', 3)}}}';
    SharedPreferences.setMockInitialValues(<String, Object>{cle: avant});
    repo.oublierChargementPourTest();
    repo.derniereErreur = null;
    await repo.charger();
    m('AN-6 après chargement : derniereErreur=${repo.derniereErreur} '
        'entrees=${repo.toutesLesEntrees.map((e) => e.identite.courseKey).toList()}');

    final w = await repo.enregistrer(
        entree: EntreeResultatOfficiel(
            identite: idv(5, 5, j10),
            arriveeGroupes: const <List<int>>[<int>[7], <int>[8]],
            arriveeDefinitive: true,
            rapports: const <RapportPmu>[]));
    final prefs = await SharedPreferences.getInstance();
    final String apres = prefs.getString(cle) ?? '';
    m('AN-6 écriture R5C5=${w.statut.name} ; stockage ${avant.length} o → '
        '${apres.length} o ; R2C2 stockée=${apres.contains('R2C2_10122026')} '
        'R5C5 stockée=${apres.contains('R5C5_10122026')}');
    expect(apres.contains('R2C2_10122026'), isTrue,
        reason: '★ DÉFAUT : le résultat officiel SAIN de R2C2 a disparu du '
            'stockage après l\'écriture d\'une autre course du même mois');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  AN-6 — L1 : UNE entrée illisible rend tout le shard mensuel « indécodable »,
  //         et la prochaine écriture du mois ÉCRASE le stockage
  // ═════════════════════════════════════════════════════════════════════════

  test('AN-6 — une entrée illisible ne fait pas perdre les résultats officiels '
      'voisins à la prochaine écriture du même mois', () async {
    final String cle = ResultatOfficielRepository.cleStockageMois('2026-12');
    String valide(int r, int c) => jsonEncode(<String, Object?>{
          'numReunion': r,
          'numCourse': c,
          'date': '10122026',
          'arriveeGroupes': <List<int>>[<int>[1], <int>[2]],
          'arriveeDefinitive': true,
          'rapports': <Object?>[],
        });
    final String avant = '{"version":1,"entrees":{'
        '"R2C2_10122026":${valide(2, 2)},'
        '"R3C3_10122026":${valide(3, 3).replaceFirst('"numReunion":3', '"numReunion":1e400')}}}';
    SharedPreferences.setMockInitialValues(<String, Object>{cle: avant});
    repo.oublierChargementPourTest();
    repo.derniereErreur = null;
    await repo.charger();
    m('AN-6 après chargement : derniereErreur=${repo.derniereErreur} '
        'entrees=${repo.toutesLesEntrees.map((e) => e.identite.courseKey).toList()}');

    final w = await repo.enregistrer(
        entree: EntreeResultatOfficiel(
            identite: idv(5, 5, j10),
            arriveeGroupes: const <List<int>>[<int>[7], <int>[8]],
            arriveeDefinitive: true,
            rapports: const <RapportPmu>[]));
    final prefs = await SharedPreferences.getInstance();
    final String apres = prefs.getString(cle) ?? '';
    m('AN-6 écriture R5C5=${w.statut.name} | stockage avant=${avant.length} o '
        'après=${apres.length} o | R2C2 stockée=${apres.contains('R2C2_10122026')} '
        'R3C3 stockée=${apres.contains('R3C3_10122026')}');
    expect(apres.contains('R2C2_10122026'), isTrue,
        reason: '★ DÉFAUT : le résultat officiel VALIDE de R2C2 a disparu du '
            'stockage après l\'écriture de R5C5');
  });
}
