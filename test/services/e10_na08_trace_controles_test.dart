// ═══════════════════════════════════════════════════════════════════════════
//  É10 renforcée — NA-08 : TRACE DURABLE DES CONTRÔLES RÉELLEMENT EFFECTUÉS
// ═══════════════════════════════════════════════════════════════════════════
//
//  Défaut : un contrôle sans évolution ne laissait aucune trace. La course
//  était exclue des statistiques comme si elle n'avait jamais été contrôlée,
//  et la moyenne de M1 ne portait que sur les courses qui avaient changé.
//
//  TC-01  contrôle sans évolution : trace écrite, aucune actualisation créée ;
//  TC-02  l'état S est établi par la preuve, M1 = 0 mesuré (et non exclu) ;
//  TC-03  AUCUNE trace ⇒ aucun état S : l'absence n'est jamais une évolution
//         nulle (témoin du comportement antérieur) ;
//  TC-04  contrôle postérieur au verrouillage : tracé comme tel, pas d'état S ;
//  TC-05  contrôle avec évolution : l'actualisation fait foi, pas la preuve ;
//  TC-06  compteurs : chaque contrôle compté une fois, une seule ligne ;
//  TC-07  contrôle commencé et non conclu : connu comme interrompu ;
//  TC-08  preuve altérée (classement, instant, référence) : jamais servie ;
//  TC-09  trace illisible : jamais réécrite, jamais interprétée ;
//  TC-10  la preuve survit à la fermeture et à la réouverture de la base ;
//  TC-11  la preuve survit à une sauvegarde suivie d'une restauration ;
//  TC-12  un verrou posé AVANT l'instant de la preuve l'invalide.
// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_core/identifiants.dart'
    show cleCourseIdentite;
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/backup_service.dart';
import 'package:pronostic_hippique/services/coordination_restauration.dart';
import 'package:pronostic_hippique/services/cote_tracker_service.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/services/persistance_actualisation_t0.dart';
import 'package:pronostic_hippique/services/raccordement_cycle_t0.dart';
import 'package:pronostic_hippique/services/raccordement_t10.dart';
import 'package:pronostic_hippique/services/statistiques_comparatives.dart';

// Même idiome que `l2_e5_arb55_restauration_test.dart` : les chemins sont
// IDENTIQUES, comme en production, sinon la restauration rouvre un autre
// dossier que celui qui vient d'être restauré.
class _FauxChemins extends PathProviderPlatform {
  _FauxChemins(this.chemin);
  final String chemin;
  @override
  Future<String?> getApplicationDocumentsPath() async => chemin;
  @override
  Future<String?> getTemporaryPath() async => chemin;
  @override
  Future<String?> getApplicationSupportPath() async => chemin;
}

final DateTime kT0 = () {
  final DateTime n = DateTime.now();
  return DateTime(n.year, n.month, n.day, n.hour, n.minute);
}();
final DateTime kDepart = kT0.add(const Duration(minutes: 25));
const int kReunion = 4;
const int kCourse = 7;

String _jour(DateTime d) => '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}${d.year}';
String _iso(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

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

ZtCourse _course() => ZtCourse(
      numCourse: kCourse,
      anchor: 'R${kReunion}C$kCourse',
      nom: 'PRIX_NA08',
      heure: '${kDepart.hour.toString().padLeft(2, '0')}:'
          '${kDepart.minute.toString().padLeft(2, '0')}',
      distance: '2700',
      prix: '50000',
      type: 'Trot Attelé',
      piste: 'Sable',
      categorie: 'D',
      isQuinte: true,
      pronosticZt: const <int>[1, 2, 3, 4, 5],
      partants: List<ZtPartant>.generate(8, (int i) => _p(i + 1)),
      dateStr: _jour(kDepart),
    );

void _mouvement(List<String> numeros, double variationPct) {
  final DateTime dernier = kDepart.subtract(const Duration(minutes: 20));
  CoteTrackerService.instance.chargerMouvementsDepuisMapIsolate(
    <String, dynamic>{
      'R${kReunion}C${kCourse}_${_jour(kDepart)}': <Map<String, dynamic>>[
        for (final String num in numeros)
          <String, dynamic>{
            'numero': num,
            'nom': 'CHEVAL_$num',
            'coteDebut': 10.0,
            'coteCourante': 10.0 * (1 + variationPct / 100.0),
            'variationPct': variationPct,
            'premierSnap': dernier
                .subtract(const Duration(minutes: 5))
                .millisecondsSinceEpoch,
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
  late String cle;

  setUpAll(sqfliteFfiInit);

  DepotSqlite depot() => PontElo.instance.depotPourSauvegarde!;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackupService.reinitialiserNomsPourTest();
    CoordinationRestauration.instance.reinitialiserPourTest();
    await IaMemoryService.instance.recharger();
    await PontElo.instance.fermer();
    racine = Directory.systemTemp.createTempSync('e10_na08_');
    PathProviderPlatform.instance = _FauxChemins(racine.path);
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    expect(await PontElo.instance.ouvrir(racineForcee: racine.path), isTrue);
    cle = cleCourseIdentite(
        dateCourse: _iso(kDepart), reunion: kReunion, course: kCourse);
    CoteTrackerService.instance.arreter();
    await CoteTrackerService.instance.viderCachePourResetComplet();
  });

  tearDown(() async {
    CoordinationRestauration.instance.reinitialiserPourTest();
    CoteTrackerService.instance.arreter();
    await CoteTrackerService.instance.viderCachePourResetComplet();
    await PontElo.instance.fermer();
    if (racine.existsSync()) racine.deleteSync(recursive: true);
  });

  Future<String> capturerA(ZtCourse c) async {
    final ResultatRaccordementT0 t0 =
        await RaccordementCycleT0(depot: depot()).capturerSiAbsent(
      c,
      partantsProduits: IaPronosticEngine.analyserCourse(c),
      instantReference: kT0,
    );
    expect(t0.issue, IssueRaccordementT0.captureEcrite, reason: '$t0');
    final l = await depot().requeteBruteParametree(
      'SELECT id FROM c56_pronostic_initial WHERE cle_identite = ?',
      <Object?>[cle],
    );
    return l.first['id'] as String;
  }

  Future<int> compter(String table, [String where = '1=1']) async {
    final l = await depot().requeteBruteParametree(
        'SELECT COUNT(*) AS n FROM $table WHERE $where', const <Object?>[]);
    return (l.first['n'] as num).toInt();
  }

  Future<String?> detailBrut(String idPi) async {
    final l = await depot().requeteBruteParametree(
      'SELECT detail FROM journal_operations WHERE id = ?',
      <Object?>[idTraceControle(idPi)],
    );
    return l.isEmpty ? null : l.first['detail'] as String?;
  }

  Future<void> ecrireDetail(String idPi, String detail) =>
      depot().executerSqlParametre(
        'UPDATE journal_operations SET detail = ? WHERE id = ?',
        <Object?>[detail, idTraceControle(idPi)],
      );

  Future<ResultatActualisation> controler(ZtCourse c, Duration apresT0) =>
      PersistanceActualisationT0(depot())
          .enregistrer(cleIdentite: cle, course: c, instantReference: kT0.add(apresT0));

  StatistiquesComparatives stats() =>
      StatistiquesComparatives(depot: depot());

  test('TC-01 — contrôle sans évolution : trace écrite, aucune actualisation',
      () async {
    final c = _course();
    final idPi = await capturerA(c);
    final r = await controler(c, const Duration(minutes: 5));
    expect(r.issue, IssueActualisation.sansEvolution, reason: '$r');
    expect(await compter('c56_actualisation'), 0,
        reason: 'aucune actualisation n\'est fabriquée');
    expect(await compter('journal_operations',
        "operation = '$kOperationTraceControleT0'"), 1);

    final t = await PersistanceActualisationT0(depot()).relireTrace(cle);
    expect(t, isNotNull);
    expect(t!.nbControles, 1);
    expect(t.nb(kStatutControleSansEvolution), 1);
    expect(t.dernierStatut, kStatutControleSansEvolution);
    expect(t.interrompuOuEnCours, isFalse);
    final preuve = t.dernierSansEvolution!;
    expect(preuve['reference'], kReferenceControleEtatA);
    expect(preuve['instant_reference'],
        kT0.add(const Duration(minutes: 5)).toUtc().toIso8601String());
    expect(preuve['classement'], r.controle!.classement);
    expect(preuve['nombre_partants'], 8);
    expect(preuve['elo_fige'], isTrue);
    expect(t.toJson()['id_pronostic_initial'], idPi);
    expect(t.toJson()['cle_identite'], cle);
  });

  test('TC-02 — l\'état S est établi par la preuve : M1 = 0, non exclu',
      () async {
    final c = _course();
    await capturerA(c);
    await controler(c, const Duration(minutes: 5));
    final st = stats();
    final b = await st.lireEtatB(cle);
    final s = await st.lireDernierEtatS(cle);
    expect(b, isNotNull);
    expect(s, isNotNull, reason: 'la course ne doit plus être exclue');
    expect(s!.classement.map((p) => p.numero).toList(),
        b!.classement.map((p) => p.numero).toList());
    expect(s.reference, ReferenceTemporelle.iaPmuT10);
    expect(st.preuveSansEvolution(cle),
        kT0.add(const Duration(minutes: 5)).toUtc().toIso8601String());
    expect(st.motifControleSansEtatS(cle), isNull);

    final tete = int.parse(b.classement.first.numero);
    final m = await st.mesurerPourCourse(
      cleIdentite: cle,
      cleCourse: 'x',
      P: st.indicateurPremierCheval(<List<int>>[
        <int>[tete],
        <int>[99],
        <int>[98],
      ]),
    );
    expect(m, isNotNull);
    print('TC-02 pB=${m!.pB} pS=${m.pS} m1=${m.m1}');
    expect(m.pB, 1.0);
    expect(m.pS, 1.0);
    expect(m.m1, 0.0, reason: 'écart nul MESURÉ, et non course exclue');
  });

  test('TC-03 — TÉMOIN : sans trace, aucun état S (absence ≠ évolution nulle)',
      () async {
    final c = _course();
    await capturerA(c);
    final st = stats();
    expect(await st.lireDernierEtatS(cle), isNull);
    expect(st.preuveSansEvolution(cle), isNull);
    expect(st.motifControleSansEtatS(cle), isNull,
        reason: 'aucun contrôle tracé : rien n\'est affirmé');
    expect(
        await st.mesurerPourCourse(
            cleIdentite: cle,
            cleCourse: 'x',
            P: st.indicateurPremierCheval(const <List<int>>[
              <int>[1]
            ])),
        isNull);
  });

  test('TC-04 — contrôle postérieur au verrouillage : tracé, pas d\'état S',
      () async {
    final c = _course();
    await capturerA(c);
    final r = await controler(c, const Duration(minutes: 16)); // T−9
    expect(r.issue, IssueActualisation.apresVerrou);
    final t = await PersistanceActualisationT0(depot()).relireTrace(cle);
    expect(t!.nb(kStatutControleApresVerrou), 1);
    expect(t.dernierSansEvolution, isNull);
    final st = stats();
    expect(await st.lireDernierEtatS(cle), isNull);
    expect(st.motifControleSansEtatS(cle),
        'contrôle postérieur au verrouillage');
  });

  test('TC-05 — contrôle avec évolution : l\'actualisation fait foi', () async {
    final c = _course();
    await capturerA(c);
    _mouvement(<String>['7', '8'], -30.0);
    final r = await controler(c, const Duration(minutes: 6));
    expect(r.issue, IssueActualisation.ecrite, reason: '$r');
    final t = await PersistanceActualisationT0(depot()).relireTrace(cle);
    expect(t!.nb(kStatutControleAvecEvolution), 1);
    expect(t.dernierSansEvolution, isNull);
    final st = stats();
    final s = await st.lireDernierEtatS(cle);
    expect(s, isNotNull);
    expect(st.preuveSansEvolution(cle), isNull,
        reason: 'l\'état S vient de l\'actualisation, pas d\'une preuve');
    expect(s!.classement.map((p) => p.numero).toList(), r.controle!.classement);
  });

  test('TC-06 — compteurs exacts, une seule ligne par pronostic', () async {
    final c = _course();
    await capturerA(c);
    await controler(c, const Duration(minutes: 2));
    await controler(c, const Duration(minutes: 3));
    await controler(c, const Duration(minutes: 3)); // même instant, rejoué
    _mouvement(<String>['7', '8'], -30.0);
    await controler(c, const Duration(minutes: 6));
    await controler(c, const Duration(minutes: 7)); // inchangé depuis B
    await controler(c, const Duration(minutes: 20)); // après T−10
    final t = await PersistanceActualisationT0(depot()).relireTrace(cle);
    print('TC-06 trace = ${jsonEncode(t!.toJson()['par_statut'])}');
    expect(t.nbControles, 6);
    expect(t.nb(kStatutControleSansEvolution), 4);
    expect(t.nb(kStatutControleAvecEvolution), 1);
    expect(t.nb(kStatutControleApresVerrou), 1);
    expect(await compter('journal_operations',
        "operation = '$kOperationTraceControleT0'"), 1);
    expect(await compter('c56_actualisation'), 1);
    // La dernière preuve sans évolution se réfère à l'actualisation écrite,
    // pas à A : elle n'établit pas un état S à elle seule.
    expect(t.dernierSansEvolution!['reference'], isNot(kReferenceControleEtatA));
  });

  test('TC-07 — contrôle commencé, issue non conservée : interrompu',
      () async {
    final c = _course();
    final idPi = await capturerA(c);
    final ok = await PersistanceActualisationT0(depot()).marquerDebutControle(
      idPronosticInitial: idPi,
      cleIdentite: cle,
      instantReference: kT0.add(const Duration(minutes: 4)),
    );
    expect(ok, isTrue);
    final t = await PersistanceActualisationT0(depot()).relireTrace(cle);
    expect(t!.interrompuOuEnCours, isTrue);
    expect(t.nbControles, 0, reason: 'un début n\'est pas un contrôle conclu');
    final st = stats();
    expect(await st.lireDernierEtatS(cle), isNull);
    expect(st.motifControleSansEtatS(cle),
        'contrôle commencé, issue non conservée (interrompu)');
    // Un contrôle conclu ensuite efface le marqueur.
    await controler(c, const Duration(minutes: 5));
    final apres = await PersistanceActualisationT0(depot()).relireTrace(cle);
    expect(apres!.interrompuOuEnCours, isFalse);
    expect(apres.nbControles, 1);
  });

  test('TC-08 — preuve altérée : jamais servie', () async {
    final c = _course();
    final idPi = await capturerA(c);
    await controler(c, const Duration(minutes: 5));
    final String sain = (await detailBrut(idPi))!;

    Future<void> alterer(void Function(Map<String, dynamic> preuve) f,
        String motifAttendu) async {
      final Map<String, dynamic> j = jsonDecode(sain) as Map<String, dynamic>;
      f(j['dernier_sans_evolution'] as Map<String, dynamic>);
      await ecrireDetail(idPi, jsonEncode(j));
      final st = stats();
      expect(await st.lireDernierEtatS(cle), isNull, reason: motifAttendu);
      expect(st.motifControleSansEtatS(cle), motifAttendu);
      expect(st.preuveSansEvolution(cle), isNull);
    }

    await alterer((p) {
      final List<dynamic> cl = List<dynamic>.from(p['classement'] as List);
      final dynamic x = cl[0];
      cl[0] = cl[1];
      cl[1] = x;
      p['classement'] = cl;
    }, 'preuve du contrôle incohérente avec l\'état initial');
    await alterer((p) => (p['classement'] as List).removeLast(),
        'preuve du contrôle incohérente avec l\'état initial');
    await alterer((p) => p['instant_reference'] = 'hier',
        'contrôle sans évolution à un instant illisible');
    await alterer((p) => p['reference'] = 'act_inexistante',
        'contrôle sans évolution par rapport à une actualisation absente');

    // Témoin : la preuve saine, remise en place, est de nouveau servie.
    await ecrireDetail(idPi, sain);
    expect(await stats().lireDernierEtatS(cle), isNotNull);
  });

  test('TC-09 — trace illisible : ni réécrite, ni interprétée', () async {
    final c = _course();
    final idPi = await capturerA(c);
    await controler(c, const Duration(minutes: 5));
    const String illisible = '{"version":"ctl-v1","nb_controles":';
    await ecrireDetail(idPi, illisible);
    final st = stats();
    expect(await st.lireDernierEtatS(cle), isNull);
    expect(st.motifControleSansEtatS(cle), 'trace des contrôles illisible');
    // Un nouveau contrôle ne l'écrase pas, et il aboutit quand même.
    final r = await controler(c, const Duration(minutes: 6));
    expect(r.issue, IssueActualisation.sansEvolution);
    expect(await detailBrut(idPi), illisible);
    // Version inconnue : traitée de même.
    await ecrireDetail(idPi,
        '{"version":"ctl-v9","nb_controles":1,"par_statut":{}}');
    expect(await PersistanceActualisationT0(depot()).relireTrace(cle), isNull);
  });

  test('TC-10 — la preuve survit à la fermeture et à la réouverture', () async {
    final c = _course();
    await capturerA(c);
    await controler(c, const Duration(minutes: 5));
    await PontElo.instance.fermer();
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    expect(await PontElo.instance.ouvrir(racineForcee: racine.path), isTrue);
    final st = stats();
    expect(await st.lireDernierEtatS(cle), isNotNull);
    expect(st.preuveSansEvolution(cle), isNotNull);
    final t = await PersistanceActualisationT0(depot()).relireTrace(cle);
    expect(t!.nb(kStatutControleSansEvolution), 1);
  });

  test('TC-11 — la preuve survit à une sauvegarde puis une restauration',
      () async {
    final c = _course();
    final idPi = await capturerA(c);
    await controler(c, const Duration(minutes: 5));
    final String avant = (await detailBrut(idPi))!;

    final ExportResult export =
        await BackupService.instance.exporterDonneesStructurees();
    expect(export.succes, isTrue, reason: export.erreur ?? '');
    final String contenu = File(export.filePath!).readAsStringSync();

    // Après la sauvegarde, la trace locale évolue (un contrôle tardif).
    await controler(c, const Duration(minutes: 20));
    expect(await detailBrut(idPi), isNot(avant));

    final ImportResult res =
        await BackupService.instance.restaurerDepuisContenu(contenu);
    expect(res.succes, isTrue, reason: res.erreur ?? '');

    expect(await detailBrut(idPi), avant,
        reason: 'la trace restaurée est celle de la sauvegarde, à l\'octet');
    final st = stats();
    expect(await st.lireDernierEtatS(cle), isNotNull);
    expect(st.preuveSansEvolution(cle), isNotNull);
  });

  test('TC-12 — un verrou antérieur à l\'instant de la preuve l\'invalide',
      () async {
    final c = _course();
    final idPi = await capturerA(c);
    await controler(c, const Duration(minutes: 5));
    // Verrou réel, posé à T−10 : la preuve (T₀+5 min = T−20) reste valide.
    final v = await RaccordementT10(depot: depot()).appliquerVerrou(
      cleIdentite: cle,
      heureDepart: kDepart,
      instant: kDepart.subtract(const Duration(minutes: 10)),
    );
    expect(v.ecrit, isTrue, reason: v.diagnostic);
    expect(await stats().lireDernierEtatS(cle), isNotNull);

    // Preuve dont l'instant est postérieur à la cible T−10 : refusée.
    final Map<String, dynamic> j =
        jsonDecode((await detailBrut(idPi))!) as Map<String, dynamic>;
    (j['dernier_sans_evolution'] as Map<String, dynamic>)['instant_reference'] =
        kDepart.subtract(const Duration(minutes: 9)).toUtc().toIso8601String();
    await ecrireDetail(idPi, jsonEncode(j));
    final st = stats();
    expect(await st.lireDernierEtatS(cle), isNull);
    expect(st.motifControleSansEtatS(cle),
        'contrôle sans évolution postérieur au verrouillage');
  });
}
