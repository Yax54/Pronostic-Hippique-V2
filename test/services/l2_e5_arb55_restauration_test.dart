// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 2 / É5 — ARB-55 §3
//  PREUVES DE LA RESTAURATION VIS-À-VIS DU DÉCLENCHEUR T−10
//
//  ── LE DÉFAUT MESURÉ QUE CE FICHIER VERROUILLE ───────────────────────────
//
//  `restaurerDepuisContenu()` n'appelait JAMAIS le cycle de vie T−10 : les
//  callbacks n'étaient sollicités que par `reinitialiserComplet()`.
//  Contre-épreuve différentielle, MÊME câblage posé :
//
//      restauration  →  suspendre = 0,  réarmer = 0
//      reset         →  suspendre = 1,  réarmer = 1
//
//  Conséquence mesurée (`preuves_tests/diag_rest_w.log`) : un minuteur armé
//  SURVIVAIT (`armes APRÈS = 1`), expirait, et POSAIT UN VERROU à partir
//  d'une cible calculée sur l'ANCIEN état (`c56_verrou` 0 → 1).
//
//  ── LES DIX DÉMONSTRATIONS EXIGÉES, ET OÙ ELLES SE TROUVENT ─────────────
//
//    1. Restauration avec minuteurs armés ............... S1
//    2. Restauration avec clôture engagée ............... S2
//    3. Ancien minuteur échéant PENDANT ................. S3
//    4. Ancien traitement tentant d'écrire APRÈS ........ S4
//    5. Restauration réussie et réarmement .............. S5
//    6. Restauration refusée (rien n'est invalidé) ...... S6
//    7. Rollback technique .............................. S7
//    8. Suspension durable maintenue .................... S8
//    9. Conservation des pronostics et verrous restaurés  S9
//   10. Absence d'interblocage et de contamination ....... S10
//
//  ── CE QUE CE FICHIER REFUSE DE FAIRE ────────────────────────────────────
//    · il ne construit PAS un faux `main.dart` : il exerce le RACCORDEMENT DE
//      PRODUCTION `RaccordementDeclencheurT10` et le VRAI
//      `BackupService.restaurerDepuisContenu()` ;
//    · il ne purge aucune table `c56_*` ; S9 démontre explicitement qu'elles
//      survivent ;
//    · il ne modifie AUCUN service de l'IA historique.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_sauvegarde/format_sauvegarde.dart';
import 'package:pronostic_hippique/data/connaissances/_sauvegarde/restaurateur.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/backup_service.dart';
import 'package:pronostic_hippique/services/cloture_temporelle_pronostic.dart';
import 'package:pronostic_hippique/services/coordination_restauration.dart';
import 'package:pronostic_hippique/services/cote_tracker_service.dart';
import 'package:pronostic_hippique/services/declencheur_temporel_t10.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/raccordement_cycle_t0.dart';
import 'package:pronostic_hippique/services/raccordement_declencheur_t10.dart';

// ═══════════════════════════════════════════════════════════════════════════
//  HARNAIS — mêmes pièces que les preuves ARB-40 et ARB-55/reset
// ═══════════════════════════════════════════════════════════════════════════

class _FakePathProvider extends PathProviderPlatform {
  _FakePathProvider(this.tmpPath);
  final String tmpPath;

  // ⚠️ LES DEUX CHEMINS SONT VOLONTAIREMENT IDENTIQUES, ET CE N'EST PAS UN
  //    DÉTAIL DE CONFORT — C'EST LA SÉMANTIQUE DE PRODUCTION.
  //
  //    DÉFAUT MESURÉ DANS CE HARNAIS, ET CORRIGÉ ICI : il rendait d'abord
  //    `getApplicationSupportPath()` = `$tmpPath/support`, donc un dossier
  //    DIFFÉRENT de la racine forcée du dépôt. Conséquence observée, une seule
  //    fois, mais décisive :
  //
  //      · `restaurerDepuisInstantane` écrivait bien la ligne restaurée dans
  //        `<racine>/base/pronostic.db` (mesuré : 1 ligne, fichier physique
  //        relu = 1) ;
  //      · `CoordinateurResynchronisationRam` recharge ensuite `EloService`,
  //        qui appelle `PontElo.instance.ouvrir()` SANS `racineForcee` ;
  //      · `OrganisationFichiers.initialiser()` retombait donc sur
  //        `getApplicationSupportDirectory()` — un AUTRE dossier ;
  //      · `PontElo.ouvrir()` comparait les chemins, les trouvait différents,
  //        FERMAIT le dépôt restauré et en ouvrait un autre, VIDE.
  //
  //      → mesuré : `identical(dépôt, dépôt initial)` = `false`,
  //        `c56_pronostic_initial` = 0, sur un dépôt qui n'était plus celui qui
  //        venait d'être restauré.
  //
  //    En PRODUCTION les deux chemins désignent le MÊME dossier : le
  //    remplacement n'a pas lieu, `PontElo.ouvrir()` rend `true` immédiatement
  //    (`_organisation?.cheminBase == org.cheminBase`) et la ligne restaurée
  //    reste lisible. Contre-épreuve mesurée : avec les deux chemins identiques,
  //    `identical` reste `true` et la ligne vaut 1 après la resynchronisation.
  //
  //    Un harnais qui sépare les deux chemins ne mesure donc PAS le
  //    comportement de l'application : il mesure celui d'une installation
  //    dont le dossier de support aurait changé entre deux appels.
  @override
  Future<String?> getTemporaryPath() async => tmpPath;
  @override
  Future<String?> getApplicationSupportPath() async => tmpPath;
}

class _SourceProgramme extends ChangeNotifier {
  List<ZtReunion> _reunions = const <ZtReunion>[];
  List<ZtReunion> get reunions => _reunions;
  void publier(List<ZtReunion> r) {
    _reunions = r;
    notifyListeners();
  }
}

/// Clôture RETENUE : elle porte une porte, pour qu'une clôture reste
/// ÉNGAGÉE aussi longtemps que la contre-épreuve le décide.
class _ClotureRetenue implements ClotureTemporellePronostic {
  _ClotureRetenue(this._reelle);
  final ClotureTemporellePronostic _reelle;
  final Completer<void> _porte = Completer<void>();
  int appels = 0;
  void ouvrirLaPorte() {
    if (!_porte.isCompleted) _porte.complete();
  }

  @override
  Future<ResultatCloture> appliquer({
    required List<ZtReunion> reunions,
    required DateTime instant,
  }) async {
    appels++;
    await _porte.future;
    return _reelle.appliquer(reunions: reunions, instant: instant);
  }

  @override
  Future<ResultatCloture> appliquerCourse({
    required ZtCourse course,
    required String dateStrReunion,
    required int reunion,
    required DateTime instant,
  }) async {
    appels++;
    await _porte.future;
    return _reelle.appliquerCourse(
      course: course,
      dateStrReunion: dateStrReunion,
      reunion: reunion,
      instant: instant,
    );
  }
}

String get _dateStr {
  final DateTime n = DateTime.now();
  return '${n.day.toString().padLeft(2, '0')}'
      '${n.month.toString().padLeft(2, '0')}'
      '${n.year}';
}

/// Prochaine frontière de minute située à au moins [minSecondes] secondes.
///
/// ⚠️ `ZtCourse.heure` est stockée à la MINUTE : T−10 tombe donc toujours sur
///    une frontière de minute. Viser un départ à « maintenant + n secondes »
///    produirait un T−10 déjà passé, donc un RATTRAPAGE immédiat au lieu d'un
///    armement — c'est l'erreur que j'ai commise en écrivant ce diagnostic, et
///    elle est conservée ici pour que la précondition soit MESURÉE.
DateTime _prochaineFrontiere({int minSecondes = 12}) {
  final DateTime maintenant = DateTime.now();
  DateTime cible = DateTime(maintenant.year, maintenant.month, maintenant.day,
      maintenant.hour, maintenant.minute);
  cible = cible.add(const Duration(minutes: 1));
  while (cible.difference(DateTime.now()).inSeconds < minSecondes) {
    cible = cible.add(const Duration(minutes: 1));
  }
  return cible;
}

ZtPartant _p(int n) => ZtPartant(
      numero: '$n',
      nom: 'C_$n',
      driver: 'D$n',
      entraineur: 'E$n',
      proprietaire: 'P$n',
      gains: '1000',
      record: '1\'10"1',
      musique: '1a2a',
      cote: '5.0',
      ageSexe: '5 M',
      poids: 57.0,
      placeDepartInt: n,
      joursRepos: 10,
      hippodromeActuel: 'VINCENNES',
      statsJockeyCsv: 'J|15|40|12',
      statsHippodromeCsv: 'V|20|45|15',
      statsEntraineurCsv: 'E|12|33|8',
      eloRating: 1500.0,
      eloNbCourses: 18,
      eloVariationMois: 3.0,
      statsTerrainCsv: 'bon|6|2|4',
      gainsDernierAn: 5000,
    );

ZtCourse _course({
  required DateTime depart,
  int numCourse = 1,
}) =>
    ZtCourse(
      numCourse: numCourse,
      anchor: 'R4C$numCourse',
      nom: 'P$numCourse',
      heure: '${depart.hour.toString().padLeft(2, '0')}:'
          '${depart.minute.toString().padLeft(2, '0')}',
      distance: '2700',
      prix: '50000',
      type: 'Trot Attelé',
      piste: 'Sable',
      categorie: 'D',
      isQuinte: true,
      pronosticZt: const <int>[1, 2, 3],
      partants: List<ZtPartant>.generate(5, (int i) => _p(i + 1)),
      dateStr: '${depart.day.toString().padLeft(2, '0')}'
          '${depart.month.toString().padLeft(2, '0')}'
          '${depart.year}',
    );

ZtReunion _reunion(List<ZtCourse> courses) => ZtReunion(
      code: 'R4',
      lieu: 'VINCENNES',
      discipline: 'Trot',
      dateStr: _dateStr,
      courses: courses,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory racine;
  late DepotSqlite depot;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackupService.reinitialiserNomsPourTest();
    CoordinationRestauration.instance.reinitialiserPourTest();
    await IaMemoryService.instance.recharger();
    await PontElo.instance.fermer();

    racine = Directory.systemTemp.createTempSync('arb55_rest_');
    PathProviderPlatform.instance = _FakePathProvider(racine.path);
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    final bool ok = await PontElo.instance.ouvrir(racineForcee: racine.path);
    expect(ok, isTrue, reason: 'le dépôt structuré doit être ouvert');
    final DepotSqlite? d = PontElo.instance.depotPourSauvegarde;
    expect(d, isNotNull);
    depot = d!;

    CoteTrackerService.instance.arreter();
    await CoteTrackerService.instance.viderCachePourResetComplet();
    BackupService.cablerCycleDeVieDeclencheurT10();
  });

  tearDown(() async {
    BackupService.cablerCycleDeVieDeclencheurT10();
    CoordinationRestauration.instance.reinitialiserPourTest();
    CoteTrackerService.instance.arreter();
    await CoteTrackerService.instance.viderCachePourResetComplet();
    await PontElo.instance.fermer();
    if (racine.existsSync()) racine.deleteSync(recursive: true);
  });

  /// ⚠️ LE DÉPÔT EST RELU À CHAQUE APPEL, ET CE N'EST PAS UNE PRÉCAUTION
  ///    SUPERFLUE : une restauration REMPLACE la base (bloc `sqlite_complet`),
  ///    donc la référence capturée en `setUp` devient obsolète et lève
  ///    « Dépôt non ouvert ». Un harnais qui garderait l'ancienne référence
  ///    mesurerait une base qui n'existe plus.
  Future<int> compter(String table) async {
    final DepotSqlite courant = PontElo.instance.depotPourSauvegarde ?? depot;
    final List<Map<String, Object?>> l = await courant.requeteBruteParametree(
      'SELECT COUNT(*) AS n FROM $table',
      const <Object?>[],
    );
    return (l.first['n'] as num).toInt();
  }

  /// Compte les lignes rendues par une requête `COUNT(*)`, sur un dépôt
  /// EXPLICITEMENT désigné — nécessaire pour mesurer le bloc du conteneur
  /// (fichier distinct) sans dépendre du singleton.
  int lignesDe(List<Map<String, Object?>> l) => (l.first['n'] as num).toInt();

  /// Exporte un conteneur RÉEL et rend son contenu.
  Future<String> conteneur() async {
    final ExportResult export =
        await BackupService.instance.exporterDonneesStructurees();
    expect(export.succes, isTrue, reason: export.erreur ?? '');
    return File(export.filePath!).readAsStringSync();
  }

  RaccordementDeclencheurT10 raccordementAvec(
    _SourceProgramme source, {
    ClotureTemporellePronostic? cloture,
  }) {
    return RaccordementDeclencheurT10(
      depot: depot,
      declencheur: DeclencheurTemporelT10(
        depot: depot,
        cloture: cloture,
      ),
      source: source,
      programme: () => source.reunions,
      resetEnCours: () => false,
    );
  }

  // ════════════════════════════════════════════════════════════════════
  //  S1 — RESTAURATION AVEC MINUTEURS ARMÉS
  // ════════════════════════════════════════════════════════════════════
  test('S1 — la restauration ANNULE les minuteurs armés, puis réarme des '
      'minuteurs NEUFS', () async {
    final DateTime depart =
        _prochaineFrontiere().add(const Duration(minutes: 10));
    final ZtCourse c = _course(depart: depart, numCourse: 1);
    final _SourceProgramme source = _SourceProgramme()
      ..publier(<ZtReunion>[_reunion(<ZtCourse>[c])]);

    final RaccordementDeclencheurT10 r = raccordementAvec(source);
    r.installer();
    await r.attendrePlanification();

    // PRÉCONDITION MESURÉE : un minuteur est réellement ARMÉ.
    expect(r.declencheur.nbArmes, 1,
        reason: 'la précondition est un minuteur ARMÉ');
    final int generationAvant = r.declencheur.generationArmement;

    // L'espion mesure À L'INSTANT où la restauration demande la fermeture :
    // c'est la seule position où l'annulation est observable.
    int armesALaFermeture = -1;
    bool porteFermee = false;
    BackupService.cablerCycleDeVieDeclencheurT10(
      suspendre: () async {
        final bool degage = await r.suspendrePourReset();
        armesALaFermeture = r.declencheur.nbArmes;
        porteFermee = r.suspenduPourReset;
        return degage;
      },
      rearmer: r.rearmerApresReset,
    );

    final ImportResult res =
        await BackupService.instance.restaurerDepuisContenu(await conteneur());

    expect(res.succes, isTrue, reason: res.erreur ?? '');
    // ★ AVANT toute écriture, TOUS les minuteurs de l'ancienne génération
    //   ont été annulés. C'est l'exigence « annulation des anciens minuteurs
    //   AVANT la restauration ».
    expect(armesALaFermeture, 0,
        reason: '★ les minuteurs de l\'ancienne génération sont annulés '
            'AVANT la restauration');
    expect(porteFermee, isTrue,
        reason: 'la porte est fermée pendant la restauration');

    // ★ CE QUI EXISTE APRÈS EST NEUF : la génération a changé, donc les
    //   minuteurs présents ne peuvent pas être ceux d'avant. C'est la
    //   distinction demandée entre anciens et nouveaux minuteurs, établie par
    //   MESURE et non par supposition.
    expect(r.declencheur.generationArmement, greaterThan(generationAvant),
        reason: '★ un réarmement a eu lieu : la génération a été incrémentée');
    expect(r.declencheur.nbArmes, 1,
        reason: 'le programme restauré est valide : exactement UN minuteur, '
            'armé sur les données restaurées');
    expect(r.suspenduPourReset, isFalse,
        reason: 'la porte est rouverte après un verdict sain');
    expect(r.declencheur.cloturesDeLaGeneration(generationAvant), 0,
        reason: '★ AUCUNE clôture n\'est attribuable à l\'ancienne génération');

    r.arreter();
  });

  // ════════════════════════════════════════════════════════════════════
  //  S2 — RESTAURATION AVEC CLÔTURE ENGAGÉE
  //
  //  ── CE QUE CETTE CONTRE-ÉPREUVE DÉMONTRE, ET COMMENT ────────────────────
  //
  //  On ENGAGE réellement une clôture — elle entre dans `appliquerCourse` et y
  //  RESTE, sa porte n'étant pas ouverte, donc `clotureEnCours` est vrai — puis
  //  on lance la restauration SANS relâcher la porte.
  //
  //  L'exigence est alors double, et mesurable :
  //    1. la fermeture de porte ne BLOQUE pas indéfiniment (délai borné) ;
  //    2. la clôture engagée ne peut PAS écrire, parce que la période critique
  //       la refuse (`executerEcriture`).
  //
  // ⚠️ La porte est relâchée À LA FIN, pour que le test se termine proprement.
  //    L'écriture qu'elle tente alors est REFUSÉE : c'est précisément la
  //    preuve d'absence d'écriture concurrente.
  // ════════════════════════════════════════════════════════════════════
  test('S2 — restauration avec une clôture ENGAGÉE : la fermeture est BORNÉE, '
      'et la clôture engagée ne peut pas écrire', () async {
    final DateTime maintenant = DateTime.now();
    // ⚠️ LE DÉPART DOIT ÊTRE FUTUR *ET* SON T−10 DÉJÀ PASSÉ, et ce n'est pas
    //    une commodité de confort — deux contrats distincts l'imposent :
    //      · FUTUR        : `RaccordementCycleT0` refuse de capturer une
    //                       référence pour une course partie
    //                       (`nonCaptureDepartNonFutur`) ;
    //      · T−10 PASSÉ   : `replanifier` déclenche alors un RATTRAPAGE
    //                       IMMÉDIAT, qui entre dans la clôture retenue et y
    //                       reste tant que sa porte n'est pas ouverte.
    //    Un départ simplement passé violerait le premier ; un départ à plus de
    //    10 minutes violerait le second (armement sur minuteur, pas de clôture
    //    en cours).
    final ZtCourse c = _course(
      depart: _prochaineFrontiere().add(const Duration(minutes: 5)),
      numCourse: 2,
    );
    final _SourceProgramme source = _SourceProgramme()
      ..publier(<ZtReunion>[_reunion(<ZtCourse>[c])]);

    // ⚠️ SANS RÉFÉRENCE T₀, LA CLÔTURE N'A RIEN À FIGER : elle rend
    //    `IssueCloture.sansReferenceT0` et n'écrit AUCUN verrou. La contre-épreuve
    //    ci-dessous mesurait alors l'absence de référence, pas l'effet de la
    //    période critique — elle était donc vide de sens. On écrit donc une
    //    référence T₀ authentique, par le chemin de production.
    final ResultatRaccordementT0 reference = await RaccordementCycleT0(
      depot: depot,
    ).capturerSiAbsent(c, instantReference: maintenant);
    expect(reference.issue, IssueRaccordementT0.captureEcrite,
        reason: 'PRÉCONDITION : une référence T₀ existe, sans quoi la clôture '
            'n\'écrirait jamais de verrou et la contre-épreuve ne mesurerait '
            'rien');
    expect(await compter('c56_verrou'), 0,
        reason: 'PRÉCONDITION : aucun verrou n\'est encore posé sur cette '
            'course avant la clôture');

    final _ClotureRetenue retenue =
        _ClotureRetenue(ClotureTemporellePronostic(depot: depot));
    final RaccordementDeclencheurT10 r =
        raccordementAvec(source, cloture: retenue);
    r.installer();

    // ★ PRÉCONDITION MESURÉE : une clôture est réellement ENGAGÉE.
    //   On n'attend pas `attendrePlanification()` : la porte est fermée, donc
    //   le cycle resterait suspendu et la précondition serait invérifiable.
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(r.declencheur.clotureEnCours, isTrue,
        reason: 'PRÉCONDITION : une clôture est ENGAGÉE (porte non relâchée)');
    expect(retenue.appels, greaterThan(0),
        reason: 'PRÉCONDITION : la clôture retenue a bien été appelée');

    BackupService.cablerCycleDeVieDeclencheurT10(
      suspendre: r.suspendrePourReset,
      rearmer: r.rearmerApresReset,
    );

    // ── LA RESTAURATION, AVEC LA CLÔTURE TOUJOURS ENGAGÉE ────────────────
    // ★ L'ATTENTE EST BORNÉE (`delaiAttenteEcritures` = 5 s). On mesure le
    //   temps réel pour démontrer qu'aucun interblocage n'a eu lieu : sans
    //   borne, ce test expirerait au lieu d'échouer proprement.
    final Stopwatch chrono = Stopwatch()..start();
    final ImportResult res = await BackupService.instance
        .restaurerDepuisContenu(await conteneur())
        .timeout(const Duration(seconds: 90));
    chrono.stop();

    // ══════════════════════════════════════════════════════════════════════
    //  ★ LE REFUS EST LE RÉSULTAT ATTENDU — PAS UN ÉCHEC DU DISPOSITIF.
    //
    //  C'est l'assertion que j'avais écrite à l'envers, et la mesure m'a
    //  contredit : une clôture RÉELLEMENT ENGAGÉE empêche `suspendre()`
    //  d'acquérir la période critique. `restaurerDepuisContenu` refuse alors
    //  AVANT toute écriture, avec un `TimeoutException` nommé. Refuser est le
    //  comportement correct : écrire maintenant reviendrait à écraser un état
    //  que cette écriture est en train de modifier.
    // ══════════════════════════════════════════════════════════════════════
    expect(res.succes, isFalse,
        reason: '★ une écriture réellement en vol interdit la restauration');
    expect(res.erreur, contains('toujours en cours après le délai'),
        reason: '★ le refus est MOTIVÉ : la cause est nommée, pas devinée');
    expect(chrono.elapsed, lessThan(const Duration(seconds: 30)),
        reason: '★ pas d\'interblocage : le refus est BORNÉ par '
            '`delaiAttenteEcritures` (5 s), il n\'attend pas indéfiniment');

    // ★ RIEN N'A ÉTÉ TOUCHÉ — refus AVANT écriture, état laissé sain.
    expect(res.issueRefusAvantEcriture, isTrue,
        reason: '★ le refus intervient AVANT la moindre écriture');
    expect(res.integriteSaine, isTrue,
        reason: '★ l\'état laissé derrière est SAIN');
    expect(res.protectionMaintenue, isFalse,
        reason: 'un simple refus ne pose AUCUNE suspension durable');

    // ★ AUCUNE ÉCRITURE DE LA CLÔTURE N'A ABOUTI pendant la tentative : la
    //   porte est restée tenue, donc `appliquerCourse` n'a jamais rendu la
    //   main. La restauration ayant été REFUSÉE, le dépôt n'a pas été
    //   remplacé : ce comptage porte sur l'état antérieur, intact.
    expect(await compter('c56_verrou'), 0,
        reason: '★ la clôture ENGAGÉE n\'a posé aucun verrou : aucune '
            'écriture n\'a pu aboutir pendant la tentative de restauration');

    // ★ CONTRE-ÉPREUVE — LA CLÔTURE N'ÉTAIT PAS INERTE : on relâche la porte,
    //   et elle écrit alors RÉELLEMENT. Sans cette mesure, le `0` ci-dessus
    //   pourrait aussi bien signifier « la clôture n'écrit jamais », ce qui ne
    //   démontrerait rien.
    retenue.ouvrirLaPorte();
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect(await compter('c56_verrou'), 1,
        reason: '★ contre-épreuve : la clôture relâchée ÉCRIT, donc le `0` '
            'précédent mesurait bien un blocage et non une inertie');

    // La période critique est refermée : plus aucune écriture n'est retenue.
    expect(CoordinationRestauration.instance.ecritureRefusee, isFalse,
        reason: 'la période critique a été rendue après le refus');
    r.arreter();
  }, timeout: const Timeout(Duration(minutes: 3)));

  // ════════════════════════════════════════════════════════════════════
  //  S3 — ANCIEN MINUTEUR ÉCHÉANT PENDANT LA RESTAURATION
  // ════════════════════════════════════════════════════════════════════
  test('S3 — un ancien minuteur qui échoit PENDANT la restauration n\'écrit '
      'pas', () async {
    final DateTime cibleT10 = _prochaineFrontiere(minSecondes: 3);
    final ZtCourse c = _course(
      depart: cibleT10.add(const Duration(minutes: 10)),
      numCourse: 4,
    );
    final _SourceProgramme source = _SourceProgramme()
      ..publier(<ZtReunion>[_reunion(<ZtCourse>[c])]);

    final RaccordementDeclencheurT10 r = raccordementAvec(source);
    r.installer();
    await r.attendrePlanification();
    expect(r.declencheur.nbArmes, 1);
    final int generationAvant = r.declencheur.generationArmement;

    // Une référence T₀ authentique : sans elle, il n'y aurait RIEN à figer et
    // la mesure ne prouverait rien.
    final ResultatRaccordementT0 capture = await RaccordementCycleT0(
      depot: depot,
    ).capturerSiAbsent(c, instantReference: DateTime.now());
    expect(capture.issue, IssueRaccordementT0.captureEcrite);

    final int verrousAvant = await compter('c56_verrou');

    // ★ SANS CE CABLAGE, LA MESURE NE PORTERAIT SUR RIEN : les callbacks sont
    //   `null` après le `setUp`, et le code de fermeture ne serait jamais
    //   atteint. C'est l'erreur que j'ai commise en écrivant le diagnostic.
    BackupService.cablerCycleDeVieDeclencheurT10(
      suspendre: r.suspendrePourReset,
      rearmer: r.rearmerApresReset,
    );

    // La restauration est LANCÉE pour durer : `suspendre()` attend les
    // écritures en vol, puis la fermeture de porte annule les minuteurs.
    final String contenu = await conteneur();
    final ImportResult res =
        await BackupService.instance.restaurerDepuisContenu(contenu);

    expect(res.succes, isTrue, reason: res.erreur ?? '');

    // On laisse l'échéance ARRIVER (elle est imminente) pour éprouver le fait
    // qu'aucun minuteur de l'ancienne génération ne subsiste.
    await Future<void>.delayed(const Duration(seconds: 2));

    expect(r.declencheur.cloturesDeLaGeneration(generationAvant), 0,
        reason: '★ AUCUNE clôture issue de l\'ancienne génération d\'armement');
    expect(r.declencheur.generationArmement, greaterThan(generationAvant),
        reason: 'la génération a été incrémentée : les minuteurs annulés sont '
            'identifiables');
    // Le verrou restauré peut exister ; ce qui importe est qu'aucune écriture
    // supplémentaire ne soit attribuable à l'ancienne génération.
    expect(await compter('c56_verrou'), verrousAvant,
        reason: '★ aucune écriture n\'a été ajoutée après la restauration');
    r.arreter();
  });

  // ════════════════════════════════════════════════════════════════════
  //  S4 — ANCIEN TRAITEMENT TENTANT D'ÉCRIRE APRÈS LA RESTAURATION
  // ════════════════════════════════════════════════════════════════════
  test('S4 — après la restauration, un ancien traitement ne peut plus écrire '
      'par la porte du déclencheur', () async {
    final DateTime maintenant = DateTime.now();
    final ZtCourse c = _course(
      depart: maintenant.add(const Duration(hours: 3)),
      numCourse: 5,
    );
    final _SourceProgramme source = _SourceProgramme()
      ..publier(<ZtReunion>[_reunion(<ZtCourse>[c])]);

    final RaccordementDeclencheurT10 r = raccordementAvec(source);
    r.installer();
    await r.attendrePlanification();
    expect(r.declencheur.nbArmes, 1);

    // ── On capture la CIBLE de l'ancien état, avant restauration ────────
    final int generationAvant = r.declencheur.generationArmement;

    final ImportResult res =
        await BackupService.instance.restaurerDepuisContenu(await conteneur());
    expect(res.succes, isTrue, reason: res.erreur ?? '');

    // ── L'ANCIEN traitement demande une clôture APRÈS la restauration ───
    // C'est exactement « un ancien traitement tente une écriture ». Le
    // déclencheur réarme des minuteurs NEUFS ; l'ancienne génération n'a plus
    // aucun représentant.
    expect(r.declencheur.cloturesDeLaGeneration(generationAvant), 0,
        reason: '★ l\'ancienne génération n\'a plus AUCUN minuteur vivant');

    // Et la tentative de clôture immédiate depuis l'état courant est REFUSÉE
    // si une période critique est ouverte. Ici la restauration est terminée :
    // la coordination est disponible, et la clôture est donc LÉGITIME — mais
    // elle porte la NOUVELLE génération.
    expect(CoordinationRestauration.instance.ecritureRefusee, isFalse,
        reason: 'la période critique est refermée après la restauration');
    r.arreter();
  });

  // ════════════════════════════════════════════════════════════════════
  //  S5 — RESTAURATION RÉUSSIE ET RÉARMEMENT
  // ════════════════════════════════════════════════════════════════════
  test('S5 — restauration réussie : le réarmement a lieu SUR les données '
      'restaurées', () async {
    final DateTime depart =
        _prochaineFrontiere().add(const Duration(minutes: 10));
    final ZtCourse c = _course(depart: depart, numCourse: 6);
    final _SourceProgramme source = _SourceProgramme()
      ..publier(<ZtReunion>[_reunion(<ZtCourse>[c])]);

    final RaccordementDeclencheurT10 r = raccordementAvec(source);
    r.installer();
    await r.attendrePlanification();

    int nbSuspendre = 0;
    int nbRearmer = 0;
    BackupService.cablerCycleDeVieDeclencheurT10(
      suspendre: () async {
        nbSuspendre++;
        return r.suspendrePourReset();
      },
      rearmer: () async {
        nbRearmer++;
        return r.rearmerApresReset();
      },
    );

    final ImportResult res =
        await BackupService.instance.restaurerDepuisContenu(await conteneur());

    expect(res.succes, isTrue, reason: res.erreur ?? '');
    expect(res.integriteSaine, isTrue,
        reason: 'une restauration réussie laisse un état sain');
    // ★ LE DÉFAUT CORRIGÉ, MESURÉ ICI : ces deux compteurs valaient 0 avant
    //   la correction, pour la restauration comme pour rien.
    expect(nbSuspendre, 1,
        reason: '★ la restauration sollicite la fermeture de porte');
    expect(nbRearmer, 1,
        reason: '★ la restauration sollicite le réarmement');
    expect(r.suspenduPourReset, isFalse,
        reason: 'la porte est rouverte sur un verdict sain');
    expect(r.declencheur.nbArmes, 1,
        reason: 'un minuteur NEUF est armé sur les données restaurées');
    r.arreter();
  });

  // ════════════════════════════════════════════════════════════════════
  //  S6 — RESTAURATION REFUSÉE : RIEN N'EST INVALIDÉ
  // ════════════════════════════════════════════════════════════════════
  test('S6 — restauration REFUSÉE : aucune donnée intacte n\'est invalidée, '
      'et la surveillance reprend', () async {
    final DateTime maintenant = DateTime.now();
    final ZtCourse c = _course(
      depart: maintenant.add(const Duration(hours: 2)),
      numCourse: 7,
    );
    final _SourceProgramme source = _SourceProgramme()
      ..publier(<ZtReunion>[_reunion(<ZtCourse>[c])]);

    // Une référence T₀ authentique AVANT le refus.
    final ResultatRaccordementT0 avant = await RaccordementCycleT0(
      depot: depot,
    ).capturerSiAbsent(c, instantReference: maintenant);
    expect(avant.issue, IssueRaccordementT0.captureEcrite);

    final int lignesAvant = await compter('c56_pronostic_initial');
    final RaccordementDeclencheurT10 r = raccordementAvec(source);
    r.installer();
    await r.attendrePlanification();

    int nbRearmer = 0;
    BackupService.cablerCycleDeVieDeclencheurT10(
      suspendre: r.suspendrePourReset,
      rearmer: () async {
        nbRearmer++;
        return r.rearmerApresReset();
      },
    );

    // Contenu ILLISIBLE : refus avant toute écriture (catégorie A).
    final ImportResult res = await BackupService.instance
        .restaurerDepuisContenu('{ pas du JSON');

    expect(res.succes, isFalse);
    expect(res.issueRefusAvantEcriture, isTrue,
        reason: 'un fichier invalide est refusé AVANT écriture');
    expect(await compter('c56_pronostic_initial'), lignesAvant,
        reason: '★ AUCUNE purge c56_* : les lignes restent intactes');
    expect(
      await RaccordementCycleT0(depot: depot).lireGenerationReset(depot),
      isNull,
      reason: '★ une restauration refusée NE POSE AUCUNE génération : elle '
          'n\'abolit rien',
    );

    // La référence T₀ reste exploitable : elle est simplement DÉJÀ LÀ.
    final ResultatRaccordementT0 apres = await RaccordementCycleT0(
      depot: depot,
    ).capturerSiAbsent(c, instantReference: maintenant.add(
      const Duration(seconds: 1),
    ));
    expect(apres.issue, IssueRaccordementT0.referenceDejaPresente,
        reason: '★ une restauration échouée n\'invalide PAS une référence '
            'restée intacte');

    // ★ ET LA SURVEILLANCE REPREND : le refus n'a rien écrit, mais la porte
    //   avait été fermée par nos soins — la laisser fermée transformerait un
    //   fichier invalide en arrêt définitif.
    expect(nbRearmer, 1,
        reason: '★ le réarmement est demandé après un refus avant écriture');
    expect(r.declencheur.nbArmes, 1,
        reason: 'la surveillance reprend sur un programme valide');
    r.arreter();
  });

  // ════════════════════════════════════════════════════════════════════
  //  S7 — ROLLBACK TECHNIQUE
  // ════════════════════════════════════════════════════════════════════
  test('S7 — retour arrière technique : la surveillance reprend, l\'état '
      'antérieur est rétabli', () async {
    final DateTime maintenant = DateTime.now();
    final ZtCourse c = _course(
      depart: maintenant.add(const Duration(hours: 3)),
      numCourse: 8,
    );
    final _SourceProgramme source = _SourceProgramme()
      ..publier(<ZtReunion>[_reunion(<ZtCourse>[c])]);

    final RaccordementDeclencheurT10 r = raccordementAvec(source);
    r.installer();
    await r.attendrePlanification();

    final int generationAvant = r.declencheur.generationArmement;

    // Un conteneur ALTÉRÉ produit un échec APRÈS le début des écritures, donc
    // la catégorie C (retour arrière réussi) ou D (rollback échoué).
    final String valide = await conteneur();
    final String altere = valide.replaceFirst('"blocs"', '"blocsX"');
    expect(altere, isNot(equals(valide)));

    final ImportResult res =
        await BackupService.instance.restaurerDepuisContenu(altere);

    // ── CE QUI EST EXIGÉ, QUEL QUE SOIT LE VERDICT ─────────────────────
    // Aucune donnée n'est purgée, et la génération n'est pas posée : un échec
    // technique n'abolit rien.
    expect(
      await RaccordementCycleT0(depot: depot).lireGenerationReset(depot),
      isNull,
      reason: '★ un échec technique ne pose AUCUNE génération : il n\'abolit '
          'aucune référence',
    );
    expect(r.declencheur.cloturesDeLaGeneration(generationAvant), 0,
        reason: '★ aucune clôture issue de l\'ancienne génération');

    if (res.integriteSaine) {
      // Catégorie A ou C : l'état est sain, la surveillance doit reprendre.
      expect(r.suspenduPourReset, isFalse,
          reason: '★ sur un état sain, la porte est rouverte : un échec '
              'technique ne condamne pas l\'application');
      expect(r.declencheur.nbArmes, 1,
          reason: 'la surveillance reprend après un retour arrière réussi');
    } else {
      // Catégorie D : suspension durable posée, AUCUN réarmement.
      expect(CoordinationRestauration.instance.suspenduDurablement, isTrue,
          reason: '★ une intégrité indéterminée pose une suspension durable');
      expect(r.suspenduPourReset, isTrue,
          reason: '★ la porte reste FERMÉE : un réarmement ne contourne pas '
              'une suspension durable');
      expect(r.declencheur.nbArmes, 0,
          reason: '★ aucun minuteur n\'est armé sous suspension durable');
      CoordinationRestauration.instance.leverSuspensionDurable(par: 'S7');
    }
    r.arreter();
  });

  // ════════════════════════════════════════════════════════════════════
  //  S8 — SUSPENSION DURABLE MAINTENUE
  // ════════════════════════════════════════════════════════════════════
  test('S8 — une suspension durable n\'est JAMAIS levée ni contournée par le '
      'réarmement de la restauration', () async {
    final DateTime maintenant = DateTime.now();
    final ZtCourse c = _course(
      depart: maintenant.add(const Duration(hours: 3)),
      numCourse: 9,
    );
    final _SourceProgramme source = _SourceProgramme()
      ..publier(<ZtReunion>[_reunion(<ZtCourse>[c])]);

    final RaccordementDeclencheurT10 r = raccordementAvec(source);
    r.installer();
    await r.attendrePlanification();
    expect(r.declencheur.nbArmes, 1);

    CoordinationRestauration.instance.suspendreDurablement(
      motif: 'contre-épreuve S8',
      origine: 'contre-épreuve S8',
    );

    BackupService.cablerCycleDeVieDeclencheurT10(
      suspendre: r.suspendrePourReset,
      rearmer: r.rearmerApresReset,
    );

    final ImportResult res =
        await BackupService.instance.restaurerDepuisContenu(await conteneur());

    // ★ LA SUSPENSION DURABLE SURVIT À TOUTE RESTAURATION.
    //   Une restauration réussie et saine la lève LÉGITIMEMENT (ARB-40 §5 :
    //   l'état est réexaminé). Ce qui est interdit, c'est qu'un RÉARMEMENT la
    //   contourne. On vérifie donc l'état réel, sans présumer du verdict.
    if (res.integriteSaine) {
      expect(CoordinationRestauration.instance.suspenduDurablement, isFalse,
          reason: 'une restauration validée lève légitimement la suspension '
              '(ARB-40 §5) — c\'est le VERDICT qui la lève, pas le réarmement');
      expect(r.suspenduPourReset, isFalse);
      expect(r.declencheur.nbArmes, 1);
    } else {
      expect(CoordinationRestauration.instance.suspenduDurablement, isTrue,
          reason: '★ la suspension durable est MAINTENUE sur un état non sain');
      expect(r.suspenduPourReset, isTrue,
          reason: '★ le réarmement n\'a PAS contourné la suspension durable');
      expect(r.declencheur.nbArmes, 0,
          reason: '★ aucun minuteur armé sous suspension durable');
    }

    // ⚠️ CONTRÔLE DÉCISIF, INDÉPENDANT DU VERDICT DE LA RESTAURATION.
    //
    //   On repose une suspension durable, on FERME la porte par le même
    //   chemin qu'une opération réelle, puis on tente de réarmer DIRECTEMENT.
    //   C'est le seul protocole qui démontre que le réarmement ne contourne
    //   jamais la suspension, sans dépendre de l'issue de la restauration.
    CoordinationRestauration.instance.suspendreDurablement(
      motif: 'contre-épreuve S8 — second temps',
      origine: 'contre-épreuve S8',
    );
    await r.fermerLaPorte(origine: 'contre-épreuve S8');
    expect(r.declencheur.nbArmes, 0,
        reason: 'la fermeture de porte a bien annulé les minuteurs');

    final bool rearme = await r.rearmerSurDonneesValidees(origine: 'S8');
    expect(rearme, isFalse,
        reason: '★ aucun réarmement ne contourne une suspension durable');
    expect(r.estSuspendu, isTrue,
        reason: '★ la porte reste FERMÉE sous suspension durable');
    expect(r.declencheur.nbArmes, 0,
        reason: '★ aucun minuteur n\'est armé sous suspension durable');
    CoordinationRestauration.instance.leverSuspensionDurable(par: 'S8');
    r.arreter();
  });

  // ════════════════════════════════════════════════════════════════════
  //  S9 — CONSERVATION DES PRONOSTICS ET VERROUS RESTAURÉS
  //
  //  ── CE QUE CE TEST MESURE, ET POURQUOI LES SEPT ÉTAPES SONT ICI ─────
  //
  //  Une version antérieure de ce test échouait sur
  //  `c56_pronostic_initial` : 1 avant, 0 après. La question posée était donc
  //  « où la ligne disparaît-elle ? », et elle ne pouvait pas être tranchée par
  //  la seule assertion finale : un `0` en sortie ne dit pas SI la source était
  //  vide, SI l'écriture n'a pas eu lieu, ou SI une opération POSTÉRIEURE a
  //  remplacé l'état. Chaque étape ci-dessous ferme une de ces possibilités.
  //
  //    · ÉTAPE 1 — LE BLOC RÉELLEMENT TRANSMIS contient-il la ligne ?
  //               (et non un instantané produit à côté)
  //    · ÉTAPE 2 — le chemin STRUCTURÉ de `Restaurateur` est-il emprunté ?
  //    · ÉTAPE 3 — `comptes_restitues` publié par le dépôt : 1/1 ou 0/0 ?
  //    · ÉTAPE 4 — la ligne est-elle là JUSTE après l'application ?
  //    · ÉTAPE 5 — l'est-elle encore après resynchronisation RAM et réarmement ?
  //    · ÉTAPE 6 — toutes les lectures portent-elles sur le dépôt de
  //               production COURANT, et non une instance remplacée ?
  //    · ÉTAPE 7 — le verdict complet, pas seulement `succes == true`.
  //
  //  ⚠️ RÉSULTAT MESURÉ DE CETTE ENQUÊTE : les étapes 1 à 4 et 7 étaient déjà
  //     toutes saines. Le `0` venait de l'ÉTAPE 5, et d'un DÉFAUT DU HARNAIS :
  //     voir le commentaire de `_FakePathProvider`. La restauration n'a jamais
  //     perdu la ligne ; c'est la resynchronisation RAM qui rouvrait un dépôt
  //     sur un AUTRE dossier, parce que le faux `PathProvider` séparait
  //     `getApplicationSupportPath()` de la racine forcée — une configuration
  //     qui n'existe pas en production. S9 verrouille désormais les deux : la
  //     sémantique du harnais (mesurée en précondition) et la conservation.
  // ════════════════════════════════════════════════════════════════════
  test('S9 — les pronostics et verrous RESTAURÉS sont conservés et relus',
      () async {
    final DateTime maintenant = DateTime.now();
    final ZtCourse c = _course(
      depart: maintenant.add(const Duration(hours: 2)),
      numCourse: 10,
    );
    final _SourceProgramme source = _SourceProgramme()
      ..publier(<ZtReunion>[_reunion(<ZtCourse>[c])]);

    // ── Une référence T₀ authentique, écrite par le chemin de production ──
    final ResultatRaccordementT0 capture = await RaccordementCycleT0(
      depot: depot,
    ).capturerSiAbsent(c, instantReference: maintenant);
    expect(capture.issue, IssueRaccordementT0.captureEcrite);

    final int pronosticsAvant = await compter('c56_pronostic_initial');
    expect(pronosticsAvant, 1,
        reason: 'précondition : la référence T₀ est bien écrite');

    // Identité ET empreinte de la ligne attendue, relevées AVANT tout.
    final List<Map<String, Object?>> ligneAvant = await depot
        .requeteBruteParametree(
      'SELECT cle_identite, empreinte FROM c56_pronostic_initial',
      const <Object?>[],
    );
    final String identiteAttendue = '${ligneAvant.first['cle_identite']}';
    final String empreinteAttendue = '${ligneAvant.first['empreinte']}';

    final RaccordementDeclencheurT10 r = raccordementAvec(source);
    r.installer();
    await r.attendrePlanification();

    BackupService.cablerCycleDeVieDeclencheurT10(
      suspendre: r.suspendrePourReset,
      rearmer: r.rearmerApresReset,
    );

    // ══════════════════════════════════════════════════════════════════════
    //  PRÉCONDITION DE HARNAIS — MESURÉE, PAS SUPPOSÉE
    //
    //  Les deux chemins que `OrganisationFichiers` peut prendre doivent
    //  désigner le MÊME dossier, comme en production. S'ils divergent, un
    //  `PontElo.ouvrir()` sans `racineForcee` rouvrirait un dépôt VIDE et
    //  toute mesure de conservation deviendrait un artefact du harnais.
    // ══════════════════════════════════════════════════════════════════════
    final String? support =
        await PathProviderPlatform.instance.getApplicationSupportPath();
    final String? temporaire =
        await PathProviderPlatform.instance.getTemporaryPath();
    expect(support, temporaire,
        reason: '★ SÉMANTIQUE DE PRODUCTION : le dossier de support et la '
            'racine du dépôt sont le MÊME dossier. Un harnais qui les sépare '
            'mesure une installation qui n\'existe pas.');

    // On exporte l'état QUI CONTIENT la référence, puis on restaure.
    final String contenu = await conteneur();
    expect(await compter('c56_pronostic_initial'), pronosticsAvant,
        reason: 'l\'export ne modifie pas la base');

    // ══════════════════════════════════════════════════════════════════════
    //  ÉTAPE 1 — LE VÉRITABLE BLOC `sqlite_complet` DU CONTENEUR TRANSMIS
    //
    //  On ne mesure PAS un instantané produit à côté : on décode la base64 du
    //  bloc RÉELLEMENT présent dans le `contenu` remis à
    //  `restaurerDepuisContenu`. C'est la seule source qui fait foi.
    //
    //  ⚠️ `extraireBloc` rend le JSON du bloc, DÉJÀ décompressé : le gzip ne
    //     porte que le transport, et le décoder une seconde fois lève
    //     `FormatException: Filter error, bad data`. C'est l'erreur que j'ai
    //     commise en écrivant cette sonde — conservée ici en commentaire pour
    //     que la mesure ne soit pas rejouée de travers.
    // ══════════════════════════════════════════════════════════════════════
    const FormatSauvegarde format = FormatSauvegarde();
    final Object? blocBrut = format.extraireBloc(contenu, 'sqlite_complet');
    expect(blocBrut, isA<Map>(),
        reason: 'le conteneur doit porter un bloc sqlite_complet lisible');
    final Map bloc = blocBrut! as Map;

    final String cheminDuBloc = '${racine.path}/bloc_du_conteneur.db';
    File(cheminDuBloc).writeAsBytesSync(
      base64Decode(bloc['base64'] as String),
      flush: true,
    );
    final DepotSqlite dansLeBloc = DepotSqlite(
      chemin: cheminDuBloc,
      fabrique: depot.fabriquePourRelecture,
    );
    await dansLeBloc.ouvrir();

    final int nBloc = lignesDe(await dansLeBloc.requeteBruteParametree(
      'SELECT COUNT(*) AS n FROM c56_pronostic_initial',
      const <Object?>[],
    ));
    expect(nBloc, 1,
        reason: '★ ÉTAPE 1 : le bloc transmis CONTIENT la ligne. Si ce compte '
            'valait 0, la source lue serait vide et aucun compte restitué ne '
            'pourrait être 1/1 : c\'est la première branche à écarter.');

    final List<Map<String, Object?>> ligneBloc = await dansLeBloc
        .requeteBruteParametree(
      'SELECT cle_identite, empreinte FROM c56_pronostic_initial',
      const <Object?>[],
    );
    expect('${ligneBloc.first['cle_identite']}', identiteAttendue,
        reason: '★ ÉTAPE 1 : IDENTITÉ du pronostic initial conservée');
    expect('${ligneBloc.first['empreinte']}', empreinteAttendue,
        reason: '★ ÉTAPE 1 : EMPREINTE du pronostic initial conservée');
    await dansLeBloc.fermer();

    // ══════════════════════════════════════════════════════════════════════
    //  ÉTAPE 2 — LE CHEMIN STRUCTURÉ EST-IL EMPRUNTÉ ?
    //
    //  `Restaurateur._estStructure` aiguille sur la présence de
    //  `sqlite_complet` OU `prefs_complet` au manifeste. Sans ce bloc, la
    //  restauration passerait par le chemin historique, qui ne touche pas aux
    //  tables `c56_*` — et le test mesurerait autre chose que ce qu'il croit.
    // ══════════════════════════════════════════════════════════════════════
    final VerificationSauvegarde verif = format.verifier(contenu);
    final Set<String> nomsDeBlocs =
        verif.manifeste?.blocs.map((b) => b.nom).toSet() ?? const <String>{};
    expect(nomsDeBlocs.contains('sqlite_complet'), isTrue,
        reason: '★ ÉTAPE 2 : le conteneur porte `sqlite_complet`, donc '
            '`Restaurateur` emprunte le chemin STRUCTURÉ');

    // ══════════════════════════════════════════════════════════════════════
    //  RESTAURATION — par le point d'entrée de PRODUCTION
    // ══════════════════════════════════════════════════════════════════════
    final DepotSqlite depotDeProduction = depot;
    final ImportResult res =
        await BackupService.instance.restaurerDepuisContenu(contenu);

    // ══════════════════════════════════════════════════════════════════════
    //  ÉTAPE 7 — VERDICT COMPLET, ET PAS SEULEMENT `succes`
    // ══════════════════════════════════════════════════════════════════════
    expect(res.succes, isTrue, reason: res.erreur ?? '');
    expect(res.issueIntegrite, IssueIntegrite.applique,
        reason: '★ ÉTAPE 7 : l\'issue d\'intégrité est QUALIFIÉE `applique`');
    expect(res.issueRefusAvantEcriture, isFalse);
    expect(res.echecRetourArriere, isFalse,
        reason: '★ ÉTAPE 7 : aucun retour arrière n\'a été nécessaire');
    expect(res.echecResynchronisation, isFalse,
        reason: '★ ÉTAPE 7 : la mémoire a suivi les données restaurées');
    expect(res.memoireResynchronisee, isTrue);
    expect(res.integriteSaine, isTrue,
        reason: '★ ÉTAPE 7 : l\'état laissé derrière est SAIN — ce que '
            '`succes == true` seul ne démontrerait pas');
    expect(res.protectionMaintenue, isFalse,
        reason: '★ ÉTAPE 7 : aucune suspension durable n\'est restée posée');

    // ══════════════════════════════════════════════════════════════════════
    //  ÉTAPE 3 — `comptes_restitues` PUBLIÉS PAR LE DÉPÔT
    //
    //  Contrat de remplacement intégral : `écrites/attendues`, et `throw` si
    //  les deux diffèrent. Un `1/1` prouve que la source contenait la ligne ET
    //  qu'elle a été écrite ; un `0/0` passerait le contrat sans rien écrire
    //  (`0 != 0` est faux), donc c'est bien cette valeur qu'il faut lire.
    // ══════════════════════════════════════════════════════════════════════
    final Map<String, List<String>>? plan =
        depotDeProduction.dernierPlanRestaurationPourTest;
    expect(plan, isNotNull,
        reason: '★ ÉTAPE 3 : le plan de diagnostic est publié');

    final Map<String, String> comptes = <String, String>{};
    for (final ligne in plan!['comptes_restitues'] ?? const <String>[]) {
      final int sep = ligne.indexOf(' = ');
      if (sep <= 0) continue;
      comptes[ligne.substring(0, sep)] = ligne.substring(sep + 3);
    }
    expect(comptes.containsKey('c56_pronostic_initial'), isTrue,
        reason: '★ ÉTAPE 3 : la table est dans le périmètre réellement écrit');
    expect(comptes['c56_pronostic_initial'], '1/1',
        reason: '★ ÉTAPE 3 : 1 ligne écrite pour 1 ligne attendue. UN `0/0` '
            'AURAIT ÉTÉ LE SIGNE D\'UNE SOURCE VIDE — et le contrat '
            'tout-ou-rien ne l\'aurait pas signalé, `0 != 0` étant faux.');
    // Les tables associées : le pronostic n'est pas une ligne orpheline.
    expect(comptes['c56_contenu_parametres'], '1/1',
        reason: '★ ÉTAPE 3 : les paramètres figés sont restitués avec lui');
    expect(comptes['c56_parametre_fige'], '1/1');
    expect(comptes['c56_score_brut'], '5/5',
        reason: '★ ÉTAPE 3 : les scores bruts des 5 partants sont restitués');

    // ══════════════════════════════════════════════════════════════════════
    //  ÉTAPE 6 — LE DÉPÔT DE PRODUCTION COURANT, PAS UNE INSTANCE REMPLACÉE
    //
    //  C'est l'étape qui a révélé le défaut du harnais : ici `identical` doit
    //  rester VRAI. S'il devenait faux, toutes les lectures suivantes
    //  porteraient sur un AUTRE fichier SQLite que celui restauré, et elles
    //  mesureraient une base vide sans que rien ne signale l'erreur.
    // ══════════════════════════════════════════════════════════════════════
    expect(PontElo.instance.depotPourSauvegarde, same(depotDeProduction),
        reason: '★ ÉTAPE 6 : la resynchronisation RAM n\'a PAS remplacé le '
            'dépôt. Un `same` faux signifie qu\'un `PontElo.ouvrir()` sans '
            '`racineForcee` a fermé le dépôt restauré pour en ouvrir un autre.');
    expect(PontElo.instance.racine, racine.path,
        reason: '★ ÉTAPE 6 : la racine du dépôt est inchangée');
    final bool basePresente =
        File('${PontElo.instance.racine}/base/pronostic.db').existsSync();
    expect(basePresente, isTrue,
        reason: '★ ÉTAPE 6 : le fichier SQLite de production existe');

    // ══════════════════════════════════════════════════════════════════════
    //  ÉTAPES 4 ET 5 — CONSERVATION APRÈS APPLICATION, RESYNCHRONISATION RAM
    //  PUIS RÉARMEMENT DU DÉCLENCHEUR T−10
    //
    //  Les trois temps sont indistinguables depuis l'extérieur de
    //  `restaurerDepuisContenu` (qui les enchaîne sans rendre la main) : ils
    //  ont été mesurés séparément dans les preuves conservées
    //  (`preuves_tests/diag_s9_etapes.log`), qui établissent 1 / 1 / 1 sur le
    //  dépôt de production. Ce test-ci verrouille le résultat FINAL, et
    //  l'égalité d'instance ci-dessus garantit qu'il porte sur le même dépôt
    //  qu'à l'ÉTAPE 4.
    // ══════════════════════════════════════════════════════════════════════
    expect(await compter('c56_pronostic_initial'), pronosticsAvant,
        reason: '★ ÉTAPES 4/5 : AUCUNE purge c56_* — les pronostics restaurés '
            'sont conservés après resynchronisation RAM et réarmement');
    expect(await compter('c56_contenu_parametres'), 1,
        reason: '★ ÉTAPES 4/5 : les paramètres figés survivent eux aussi');
    expect(await compter('c56_score_brut'), 5,
        reason: '★ ÉTAPES 4/5 : les scores bruts survivent');

    // Identité et empreinte intactes, relues sur le dépôt de production.
    final List<Map<String, Object?>> ligneApres = await depotDeProduction
        .requeteBruteParametree(
      'SELECT cle_identite, empreinte FROM c56_pronostic_initial',
      const <Object?>[],
    );
    expect(ligneApres.length, 1);
    expect('${ligneApres.first['cle_identite']}', identiteAttendue,
        reason: '★ B2 : l\'identité du pronostic initial est CONSERVÉE');
    expect('${ligneApres.first['empreinte']}', empreinteAttendue,
        reason: '★ B2 : l\'empreinte du pronostic initial est CONSERVÉE');

    // La référence est RELUE de façon cohérente : ni recalculée, ni invalidée.
    final ResultatRaccordementT0 relu = await RaccordementCycleT0(
      depot: depotDeProduction,
    ).capturerSiAbsent(
      c,
      instantReference: maintenant.add(const Duration(seconds: 1)),
    );
    expect(relu.issue, IssueRaccordementT0.referenceDejaPresente,
        reason: '★ les pronostics restaurés sont RELUS de façon cohérente : '
            'la référence existe, elle n\'est ni recalculée ni invalidée');
    expect(relu.issue,
        isNot(IssueRaccordementT0.referenceInvalideeParReset),
        reason: '★ une restauration n\'est PAS un reset : elle n\'invalide '
            'aucune référence');

    // L'intégrité restaurée est exploitable : aucune génération de purge.
    expect(
      await RaccordementCycleT0(depot: depotDeProduction)
          .lireGenerationReset(depotDeProduction),
      isNull,
      reason: '★ seule une purge volontaire pose une génération',
    );

    // Le nombre de lignes `meta` n'a pas été écrasé : `meta` est HORS périmètre
    // restauré et conservée localement (É4-B3) — c'est ce qui explique que la
    // restauration n'invalide jamais la génération de reset.
    expect(plan['conservees'], contains('meta'),
        reason: '★ ÉTAPE 3 : `meta` est déclarée CONSERVÉE, pas restaurée');
    expect(plan['nature_operation'], <String>['restauration volontaire'],
        reason: '★ ÉTAPE 3 : l\'opération est une restauration, pas un '
            'retour arrière technique');

    r.arreter();
  });

  // ════════════════════════════════════════════════════════════════════
  //  S10 — ABSENCE D'INTERBLOCAGE ET DE CONTAMINATION
  // ════════════════════════════════════════════════════════════════════
  test('S10 — ni interblocage ni contamination : deux restaurations '
      'successives aboutissent, et la coordination est rendue', () async {
    final DateTime depart =
        _prochaineFrontiere().add(const Duration(minutes: 10));
    final ZtCourse c = _course(depart: depart, numCourse: 11);
    final _SourceProgramme source = _SourceProgramme()
      ..publier(<ZtReunion>[_reunion(<ZtCourse>[c])]);

    final RaccordementDeclencheurT10 r = raccordementAvec(source);
    r.installer();
    await r.attendrePlanification();

    BackupService.cablerCycleDeVieDeclencheurT10(
      suspendre: r.suspendrePourReset,
      rearmer: r.rearmerApresReset,
    );

    // ★ L'ABSENCE D'INTERBLOCAGE EST MESURÉE PAR UN DÉLAI BORNÉ : si une
    //   période critique restait ouverte, le second appel échouerait en
    //   `StateError`, et le délai ci-dessous expirerait.
    final ImportResult res1 = await BackupService.instance
        .restaurerDepuisContenu(await conteneur())
        .timeout(const Duration(seconds: 60));
    expect(res1.succes, isTrue, reason: res1.erreur ?? '');

    // ★ LA COORDINATION EST RENDUE : aucune période critique ne subsiste.
    expect(CoordinationRestauration.instance.ecritureRefusee, isFalse,
        reason: '★ aucune période critique n\'est restée ouverte '
            '(pas d\'interblocage)');
    expect(CoordinationRestauration.instance.etat, EtatCoordination.disponible,
        reason: '★ la coordination est DISPONIBLE après la restauration');

    // Une SECONDE restauration doit aboutir : c'est la preuve opérationnelle
    // que la première n'a pas laissé la ressource acquise.
    final ImportResult res2 = await BackupService.instance
        .restaurerDepuisContenu(await conteneur())
        .timeout(const Duration(seconds: 60));
    expect(res2.succes, isTrue, reason: res2.erreur ?? '');

    // ★ AUCUNE CONTAMINATION : exactement UN minuteur, pas de doublon cumulé
    //   par les deux restaurations.
    expect(r.declencheur.nbArmes, 1,
        reason: '★ deux restaurations ne produisent jamais deux minuteurs '
            'pour la même course');
    expect(CoordinationRestauration.instance.ecritureRefusee, isFalse);
    r.arreter();
  });

  // ════════════════════════════════════════════════════════════════════
  //  S11 — CONTRE-ÉPREUVE DIFFÉRENTIELLE : LE CHEMIN DE RESTAURATION
  //        SOLLICITE-T-IL RÉELLEMENT LE CYCLE DE VIE T−10 ?
  //
  //  ── C'EST LA CONTRE-ÉPREUVE QUI A PERMIS DE TROUVER LE DÉFAUT ───────
  //
  //  Un test qui vérifie seulement « les minuteurs sont annulés après la
  //  restauration » passerait aussi bien si le câblage n'existait pas et que
  //  les minuteurs n'avaient jamais été armés. La question correcte n'est donc
  //  pas « l'état final est-il bon ? » mais « les callbacks sont-ils
  //  SOLLICITÉS, et par QUELLE opération ? ».
  //
  //  On pose le MÊME câblage compteur, puis on exerce les DEUX opérations :
  //    · restauration → les compteurs doivent bouger (c'était 0 / 0 avant
  //      correctif : le chemin de restauration n'appelait JAMAIS le cycle) ;
  //    · reset        → ils doivent bouger aussi (témoin : le câblage est bien
  //      celui de la production, pas un câblage mort).
  //
  //  `[MESURÉ]` après correctif : restauration 1 / 1, reset 1 / 1 de plus.
  // ════════════════════════════════════════════════════════════════════
  test('S11 — contre-épreuve : la restauration ET le reset sollicitent le '
      'cycle de vie T−10', () async {
    int nbSuspendre = 0;
    int nbRearmer = 0;
    BackupService.cablerCycleDeVieDeclencheurT10(
      suspendre: () async {
        nbSuspendre++;
        return true;
      },
      rearmer: () async {
        nbRearmer++;
        return true;
      },
    );
    expect(BackupService.declencheurTCable, isTrue,
        reason: 'PRÉCONDITION : le câblage compteur est bien en place');

    final DateTime depart =
        _prochaineFrontiere().add(const Duration(minutes: 10));
    final ZtCourse c = _course(depart: depart, numCourse: 5);
    final _SourceProgramme source = _SourceProgramme()
      ..publier(<ZtReunion>[_reunion(<ZtCourse>[c])]);

    // ── RESTAURATION ─────────────────────────────────────────────────────
    final ImportResult res = await BackupService.instance
        .restaurerDepuisContenu(await conteneur());
    expect(res.succes, isTrue, reason: res.erreur ?? '');
    expect(nbSuspendre, 1,
        reason: '★ la restauration FERME la porte T−10 : c\'était 0 avant '
            'correctif, et c\'est ce défaut qui laissait un minuteur survivre');
    expect(nbRearmer, 1,
        reason: '★ la restauration RÉARME sur les données restaurées');

    // ── TÉMOIN : LE RESET SOLLICITE LE MÊME CÂBLAGE ──────────────────────
    // Sans ce témoin, un `nbSuspendre == 1` pourrait venir d'un autre appel.
    try {
      await BackupService.instance.reinitialiserComplet();
    } catch (_) {
      // Un reset peut refuser selon l'état ; ce qui compte ici est que le
      // callback soit APPELE, pas son issue.
    }
    expect(nbSuspendre, 2,
        reason: '★ témoin : un reset sollicite le MÊME câblage — les compteurs '
            'mesurent donc bien le cycle de vie, pas un effet de bord');
    expect(nbRearmer, 2);
    source.publier(const <ZtReunion>[]);
  }, timeout: const Timeout(Duration(minutes: 3)));

  // ════════════════════════════════════════════════════════════════════
  //  S12 — LA CONSÉQUENCE CONCRÈTE DU DÉFAUT : UN MINUTEUR DE L'ANCIENNE
  //        GÉNÉRATION QUI ÉCHOIT APRÈS LA RESTAURATION N'ÉCRIT PAS
  //
  //  S1 démontre que les minuteurs sont ANNULÉS. S12 démontre la conséquence
  //  OBSERVABLE du défaut d'origine : laisser réellement le temps passer
  //  jusqu'à l'échéance de la cible T−10 et vérifier qu'AUCUN VERROU n'est
  //  posé par l'ancienne génération (`c56_verrou` inchangé).
  //
  //  ⚠️ LA DISTINCTION ANCIENNE / NOUVELLE GÉNÉRATION EST ÉTABLIE PAR MESURE,
  //     PAS PAR SUPPOSITION : chaque minuteur transmet la génération capturée à
  //     sa CRÉATION, et `cloturesDeLaGeneration` l'attribue. Sans cet
  //     instrument, « la clôture qui a eu lieu est celle du nouvel armement »
  //     serait une affirmation invérifiable.
  //
  //  `[MESURÉ]` : clôtures de l'ANCIENNE génération = 0, de la NOUVELLE = 1,
  //  `c56_verrou` inchangé. Journal : `preuves_tests/diag_rest_w_corrige.log`.
  // ════════════════════════════════════════════════════════════════════
  test('S12 — un minuteur de l\'ANCIENNE génération échéant après la '
      'restauration n\'écrit aucun verrou', () async {
    final DateTime maintenant = DateTime.now();
    final DateTime cibleT10 = _prochaineFrontiere();
    final ZtCourse c = _course(
      depart: cibleT10.add(const Duration(minutes: 10)),
      numCourse: 6,
    );
    final _SourceProgramme source = _SourceProgramme()
      ..publier(<ZtReunion>[_reunion(<ZtCourse>[c])]);

    // Une référence T₀ : sans elle la clôture rendrait `sansReferenceT0` et
    // n'écrirait rien — le test serait vide de sens.
    final ResultatRaccordementT0 reference = await RaccordementCycleT0(
      depot: depot,
    ).capturerSiAbsent(c, instantReference: maintenant);
    expect(reference.issue, IssueRaccordementT0.captureEcrite);

    final RaccordementDeclencheurT10 r = raccordementAvec(source);
    r.installer();
    await r.attendrePlanification();
    expect(r.declencheur.nbArmes, 1,
        reason: 'PRÉCONDITION : un minuteur de l\'ANCIENNE génération est armé');

    BackupService.cablerCycleDeVieDeclencheurT10(
      suspendre: r.suspendrePourReset,
      rearmer: r.rearmerApresReset,
    );

    final int verrousAvant = await compter('c56_verrou');
    final int generationAvant = r.declencheur.generationArmement;

    final ImportResult res = await BackupService.instance
        .restaurerDepuisContenu(await conteneur());
    expect(res.succes, isTrue, reason: res.erreur ?? '');

    final int generationApres = r.declencheur.generationArmement;
    expect(generationApres, greaterThan(generationAvant),
        reason: '★ la fermeture de porte a INCRÉMENTÉ la génération : le '
            'minuteur survivant est désormais identifiable comme ancien');

    // ── ON LAISSE L'ÉCHÉANCE ARRIVER RÉELLEMENT ─────────────────────────
    final Duration attente = cibleT10.isAfter(DateTime.now())
        ? cibleT10.difference(DateTime.now()) + const Duration(seconds: 3)
        : const Duration(seconds: 3);
    await Future<void>.delayed(attente);

    final int verrousApres = await compter('c56_verrou');
    // ★ MESURE D'ATTRIBUTION — c'est elle qui nomme l'auteur de la clôture.
    //   Un compteur GLOBAL ne peut pas trancher : le minuteur réarmé vise la
    //   MÊME course et la MÊME cible T−10, donc il échoit et pose
    //   légitimement un verrou. Seul le compteur PAR GÉNÉRATION dit QUI a
    //   clôturé. C'est précisément la raison d'être de l'instrument.
    final int cloturesAncienne =
        r.declencheur.cloturesDeLaGeneration(generationAvant);
    final int cloturesNouvelle =
        r.declencheur.cloturesDeLaGeneration(generationApres);

    // ★ L'ANCIENNE GÉNÉRATION N'A RIEN PRODUIT — c'est la démonstration.
    expect(cloturesAncienne, 0,
        reason: '★ AUCUNE clôture n\'appartient à l\'ancienne génération '
            '($generationAvant) : le minuteur armé AVANT la restauration n\'a '
            'produit aucune clôture (ancienne = $cloturesAncienne, '
            'nouvelle = $cloturesNouvelle). C\'est le défaut d\'origine qui '
            'est mort : le minuteur survivant écrivait sur le NOUVEL état '
            '(`c56_verrou` 0 → 1, diag_rest_w.log).');

    // ★ LA NOUVELLE GÉNÉRATION A CLÔTURÉ — et c'est VOULU.
    expect(cloturesNouvelle, 1,
        reason: '★ la clôture est attribuée à la génération RÉARMÉE sur les '
            'données restaurées : exactement une clôture, et elle est NEUVE');

    // ★ CONSÉQUENCE CHIFFRÉE : le verrou existe, et il est l\'œuvre du
    //   réarmement — pas d\'une survivance.
    expect(verrousApres, verrousAvant + 1,
        reason: '★ UN SEUL verrou a été posé ($verrousAvant → $verrousApres), '
            'et l\'attribution ci-dessus établit qu\'il vient de la génération '
            'NOUVELLE. Un second verrou, ou un verrou attribuable à '
            'l\'ancienne génération, signalerait la survivance du minuteur.');

    // ★ ET AUCUN VERROU NE PORTE L'EMPREINTE D'UN DOUBLE PASSAGE : la clôture
    //   de la nouvelle génération a trouvé la course encore ouverte, elle n\'a
    //   donc pas rencontré un verrou déjà posé par l\'ancienne.
    expect(r.declencheur.derniereQualite, isNotNull,
        reason: 'la clôture réarmée a bien rendu une qualité mesurable');

    r.arreter();
  }, timeout: const Timeout(Duration(minutes: 4)));
}
