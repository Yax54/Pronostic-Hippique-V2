// ═══════════════════════════════════════════════════════════════════════════
//  É10 renforcée — PC-21 : CONSERVATION DES COTES AUTHENTIQUEMENT CONSOMMÉES
// ═══════════════════════════════════════════════════════════════════════════
//
//  Défaut : la cote n'était conservée nulle part comme donnée. À T₀ elle ne se
//  retrouvait que par inversion de la note (sous 20,8) ; à T−10, pas du tout.
//
//  CT-01  T₀ : le texte de la cote de chaque partant est conservé, exact ;
//  CT-02  l'empreinte ne change pas ; un instantané historique reste intègre
//         et se resérialise sans clé ajoutée ;
//  CT-03  concordance cote conservée / cote consommée, vérifiable ; une cote
//         altérée est détectée ; un historique n'a rien à vérifier ;
//  CT-04  actualisation : cotes consommées, instant et provenance conservés ;
//         les cotes de T₀ ne sont pas modifiées ;
//  CT-05  un changement de cote SANS effet sur le pronostic ne fabrique
//         aucune actualisation ; la preuve du contrôle garde la cote lue ;
//  CT-06  redémarrage : cotes relues identiques ;
//  CT-07  sauvegarde puis restauration : cotes relues identiques ;
//  CT-08  rejeu de T₀ toujours reproductible ; lecture tout ou rien ;
//  CT-09  aucune cote manquante n'est reconstituée.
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
import 'package:pronostic_hippique/services/instantane_t0.dart';
import 'package:pronostic_hippique/services/persistance_actualisation_t0.dart';
import 'package:pronostic_hippique/services/persistance_t0.dart';
import 'package:pronostic_hippique/services/raccordement_cycle_t0.dart';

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

ZtCourse _course([Map<int, String> cotes = const <int, String>{}]) =>
    ZtCourse(
      numCourse: kCourse,
      anchor: 'R${kReunion}C$kCourse',
      nom: 'PRIX_PC21',
      heure: '${kDepart.hour.toString().padLeft(2, '0')}:'
          '${kDepart.minute.toString().padLeft(2, '0')}',
      distance: '2700',
      prix: '50000',
      type: 'Trot Attelé',
      piste: 'Sable',
      categorie: 'D',
      isQuinte: true,
      pronosticZt: const <int>[1, 2, 3, 4, 5],
      partants: List<ZtPartant>.generate(
          8,
          (int i) => _p(i + 1, cote: cotes[i + 1])),
      dateStr: _jour(kDepart),
    );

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
    racine = Directory.systemTemp.createTempSync('e10_pc21_');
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

  Future<String?> detailBrut(String idPi) async {
    final l = await depot().requeteBruteParametree(
      'SELECT detail FROM journal_operations WHERE id = ?',
      <Object?>[idTraceControle(idPi)],
    );
    return l.isEmpty ? null : l.first['detail'] as String?;
  }

  Future<ResultatActualisation> controler(ZtCourse c, Duration apresT0) =>
      PersistanceActualisationT0(depot())
          .enregistrer(cleIdentite: cle, course: c, instantReference: kT0.add(apresT0));

  Future<Map<String, Object?>> contenuDerniereActualisation() async {
    final l = await depot().requeteBruteParametree(
      'SELECT a.contenu FROM c56_actualisation a '
      'JOIN c56_pronostic_initial p ON p.id = a.id_pronostic_initial '
      'WHERE p.cle_identite = ? ORDER BY a.instant_actualisation DESC LIMIT 1',
      <Object?>[cle],
    );
    return (jsonDecode(l.first['contenu'] as String) as Map)
        .cast<String, Object?>();
  }

  Map<String, String> cotesDe(InstantaneT0 a) =>
      <String, String>{for (final c in a.cotesT0!) c.numero: c.texte};

  // Cotes de T₀ : décimale à virgule, cote absente, cote très élevée.
  const Map<int, String> kCotesT0 = <int, String>{
    2: '7,5',
    3: '',
    8: '150',
  };

  test('CT-01 — T₀ : le texte de chaque cote est conservé, exact', () async {
    final c = _course(kCotesT0);
    await capturerA(c);
    final a = (await PersistanceT0(depot()).relire(cle))!;
    expect(a.cotesT0, isNotNull);
    final cotes = cotesDe(a);
    expect(cotes.length, 8);
    for (final p in c.partants) {
      expect(cotes[p.numero], p.cote, reason: 'n° ${p.numero}');
    }
    expect(cotes['2'], '7,5', reason: 'ni converti ni normalisé');
    expect(cotes['3'], '', reason: 'cote absente : chaîne vide, non inventée');
    expect(cotes['8'], '150');
    final Map<String, dynamic> j = a.toJson();
    expect((j['cotes_t0'] as Map)['provenance'], kProvenanceCoteProgramme);
    // Trois instants distincts : celui du calcul est connu ; ceux de
    // l'acquisition et de la publication ne sont pas portés par le partant
    // et ne sont pas inventés.
    final Map<dynamic, dynamic> meta = j['cotes_t0'] as Map;
    expect(meta['instant_calcul'], a.instantT0.toUtc().toIso8601String());
    expect(meta.containsKey('instant_acquisition'), isTrue);
    expect(meta['instant_acquisition'], isNull);
    expect(meta['instant_publication_source'], isNull);
    expect(meta.containsKey('instant'), isFalse,
        reason: 'aucun champ « instant » ambigu');
    expect(a.metadonneesIntegres, isTrue,
        reason: 'le scellement survit à l\'écriture et à la relecture SQLite');
  });

  test('CT-02 — empreinte inchangée ; historique intègre', () async {
    final c = _course(kCotesT0);
    await capturerA(c);
    final a = (await PersistanceT0(depot()).relire(cle))!;
    final Map<String, dynamic> j =
        jsonDecode(jsonEncode(a.toJson())) as Map<String, dynamic>;
    j.remove('cotes_t0');
    j.remove('elo_t0');
    final ancien = InstantaneT0.fromJson(j);
    expect(ancien.cotesT0, isNull);
    expect(ancien.calculerEmpreinte(), a.calculerEmpreinte(),
        reason: 'les cotes sont hors empreinte');
    expect(ancien.empreinte, a.empreinte);
    expect(ancien.integre(), isTrue);
    final String texte = jsonEncode(ancien.toJson());
    expect(texte.contains('cotes_t0'), isFalse);
    expect(texte.contains('elo_t0'), isFalse);
    expect(texte, jsonEncode(j),
        reason: 'un instantané historique se resérialise à l\'identique');
  });

  test('CT-03 — concordance vérifiable ; altération détectée', () async {
    final c = _course(kCotesT0);
    await capturerA(c);
    final a = (await PersistanceT0(depot()).relire(cle))!;
    expect(IaPronosticEngine.cotesT0Coherentes(a), isTrue);

    Map<String, dynamic> copie() =>
        jsonDecode(jsonEncode(a.toJson())) as Map<String, dynamic>;
    List<dynamic> valeurs(Map<String, dynamic> j) =>
        (j['cotes_t0'] as Map)['valeurs'] as List<dynamic>;

    final j1 = copie();
    (valeurs(j1).first as Map)['cote'] = '2.1';
    final altere = InstantaneT0.fromJson(j1);
    expect(altere.integre(), isTrue, reason: 'hors empreinte');
    expect(IaPronosticEngine.cotesT0Coherentes(altere), isFalse,
        reason: 'la note figée dans l\'empreinte dément la cote altérée');

    final j2 = copie();
    valeurs(j2).removeLast();
    expect(IaPronosticEngine.cotesT0Coherentes(InstantaneT0.fromJson(j2)),
        isFalse);

    // ★ Même NOTE, cotes DIFFÉRENTES (150 → 200, note plancher dans les
    //   deux cas) : la concordance des notes ne voit rien, le scellement si.
    final j4 = copie();
    final Map<dynamic, dynamic> c8 = valeurs(j4)
        .firstWhere((e) => (e as Map)['numero'] == '8') as Map;
    expect(c8['cote'], '150');
    c8['cote'] = '200';
    final memeNote = InstantaneT0.fromJson(j4);
    expect(memeNote.integre(), isTrue);
    expect(memeNote.metadonneesIntegres, isFalse);
    expect(IaPronosticEngine.cotesT0Coherentes(memeNote), isFalse);

    final j3 = copie()..remove('cotes_t0');
    expect(IaPronosticEngine.cotesT0Coherentes(InstantaneT0.fromJson(j3)),
        isNull, reason: 'historique : rien à vérifier, rien d\'affirmé');
  });

  test('CT-04 — actualisation : cotes consommées, instant, provenance',
      () async {
    await capturerA(_course(kCotesT0));
    // Le marché a bougé : trois cotes ont changé depuis T₀.
    const Map<int, String> kCotesT = <int, String>{
      1: '2.2',
      2: '11',
      3: '',
      7: '3.1',
      8: '150',
    };
    final cT = _course(kCotesT);
    final r = await controler(cT, const Duration(minutes: 6));
    expect(r.issue, IssueActualisation.ecrite, reason: '$r');
    expect(r.controle!.cotesConsommees, <String, String>{
      for (final p in cT.partants) p.numero: p.cote,
    });

    final contenu = await contenuDerniereActualisation();
    final Map<String, Object?> cotes =
        (contenu['cotes'] as Map).cast<String, Object?>();
    expect(cotes['provenance'], kProvenanceCoteProgramme);
    expect(cotes['instant_calcul'],
        kT0.add(const Duration(minutes: 6)).toUtc().toIso8601String());
    expect(cotes['instant_acquisition'], isNull);
    expect(cotes['instant_publication_source'], isNull);
    expect(cotes['valeurs'], <String, Object?>{
      for (final p in cT.partants) p.numero: p.cote,
    });
    print('CT-04 cotes T0 -> t (n° 1, 2, 7) : '
        '${_course(kCotesT0).partants[0].cote}->${cT.partants[0].cote}, '
        '7,5->11, ${_course(kCotesT0).partants[6].cote}->3.1');

    // Les cotes de T₀ ne sont pas modifiées par l'actualisation.
    final a = (await PersistanceT0(depot()).relire(cle))!;
    expect(cotesDe(a)['2'], '7,5');
    expect(IaPronosticEngine.cotesT0Coherentes(a), isTrue);
  });

  test('CT-05 — cote changée SANS effet : aucune actualisation fabriquée',
      () async {
    final idPi = await capturerA(_course(kCotesT0));
    // 150 → 200 : la note du critère cote est au plancher dans les deux cas.
    final cT = _course(<int, String>{2: '7,5', 3: '', 8: '200'});
    final r = await controler(cT, const Duration(minutes: 6));
    print('CT-05 issue = ${r.issue.name}');
    expect(r.issue, IssueActualisation.sansEvolution, reason: '$r');
    final l = await depot().requeteBruteParametree(
        'SELECT COUNT(*) AS n FROM c56_actualisation', const <Object?>[]);
    expect((l.first['n'] as num).toInt(), 0);
    // La preuve du contrôle garde la cote réellement lue (200, et non 150).
    final Map<String, dynamic> trace =
        jsonDecode((await detailBrut(idPi))!) as Map<String, dynamic>;
    final Map<String, dynamic> preuve =
        trace['dernier_sans_evolution'] as Map<String, dynamic>;
    expect((preuve['cotes'] as Map)['8'], '200');
    expect((preuve['cotes'] as Map)['2'], '7,5');
  });

  test('CT-06 — redémarrage : cotes relues identiques', () async {
    final c = _course(kCotesT0);
    await capturerA(c);
    await controler(_course(<int, String>{1: '2.2', 2: '11', 3: ''}),
        const Duration(minutes: 6));
    final avantA = cotesDe((await PersistanceT0(depot()).relire(cle))!);
    final avantB = (await contenuDerniereActualisation())['cotes'];
    await PontElo.instance.fermer();
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    expect(await PontElo.instance.ouvrir(racineForcee: racine.path), isTrue);
    expect(cotesDe((await PersistanceT0(depot()).relire(cle))!), avantA);
    expect((await contenuDerniereActualisation())['cotes'], avantB);
  });

  test('CT-07 — sauvegarde puis restauration : cotes relues identiques',
      () async {
    await capturerA(_course(kCotesT0));
    await controler(_course(<int, String>{1: '2.2', 2: '11', 3: ''}),
        const Duration(minutes: 6));
    final avantA = cotesDe((await PersistanceT0(depot()).relire(cle))!);
    final avantB = (await contenuDerniereActualisation())['cotes'];

    final ExportResult export =
        await BackupService.instance.exporterDonneesStructurees();
    expect(export.succes, isTrue, reason: export.erreur ?? '');
    final ImportResult res = await BackupService.instance
        .restaurerDepuisContenu(File(export.filePath!).readAsStringSync());
    expect(res.succes, isTrue, reason: res.erreur ?? '');

    final a = (await PersistanceT0(depot()).relire(cle))!;
    expect(cotesDe(a), avantA);
    expect(IaPronosticEngine.cotesT0Coherentes(a), isTrue);
    expect((await contenuDerniereActualisation())['cotes'], avantB);
  });

  test('CT-08 — rejeu reproductible ; lecture tout ou rien', () async {
    final c = _course(kCotesT0);
    await capturerA(c);
    final a = (await PersistanceT0(depot()).relire(cle))!;
    final rejeu = IaPronosticEngine.controlerCourseT0(c, a,
        mode: ModeControleT0.rejeu);
    expect(rejeu.ecartRejeuBruts, lessThanOrEqualTo(kToleranceRejeuT0));
    expect(rejeu.ecartRejeuCriteres, lessThanOrEqualTo(kToleranceRejeuT0));

    Map<String, dynamic> copie() =>
        jsonDecode(jsonEncode(a.toJson())) as Map<String, dynamic>;
    final j1 = copie();
    (((j1['cotes_t0'] as Map)['valeurs'] as List).first as Map)['cote'] = 4.5;
    expect(InstantaneT0.fromJson(j1).cotesT0, isNull,
        reason: 'une cote qui n\'est pas un texte rend l\'ensemble illisible');
    final j2 = copie();
    final List<dynamic> v = (j2['cotes_t0'] as Map)['valeurs'] as List<dynamic>;
    v.add(v.first);
    expect(InstantaneT0.fromJson(j2).cotesT0, isNull, reason: 'numéro répété');
  });

  test('CT-09 — aucune cote manquante n\'est reconstituée', () async {
    final c = _course(kCotesT0);
    await capturerA(c);
    final a = (await PersistanceT0(depot()).relire(cle))!;
    // Le n° 3 n'avait pas de cote : sa note vaut 50, comme une cote de 4,99.
    final note3 = a.bruts.firstWhere((b) => b.numero == '3').criteres.cote;
    expect(note3, 50.0);
    expect(cotesDe(a)['3'], '',
        reason: 'la cote conservée dit « absente » ; elle n\'est pas déduite '
            'de la note');
  });
}
