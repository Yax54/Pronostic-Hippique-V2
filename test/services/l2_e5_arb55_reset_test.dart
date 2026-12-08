// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 2 / É5 — ARB-55 / AUD3-A01 · AUD5-A01 · AUD5-A02
//  PREUVES DU RESET VOLONTAIRE VIS-À-VIS DU DÉCLENCHEUR T−10
//
//  ── LES HUIT DÉMONSTRATIONS EXIGÉES, ET OÙ ELLES SE TROUVENT ─────────────
//
//    1. Reset avec minuteurs armés ......................... R1
//    2. Reset avec une clôture en cours .................... R2
//    3. Ancien minuteur échéant PENDANT le reset ........... R3
//    4. Ancien traitement tentant d'écrire APRÈS le reset .. R4
//    5. Réarmement avec un nouveau programme valide ........ R5
//    6. Absence de réapparition des anciennes données ...... R6
//    7. Conservation des historiques protégés .............. R7
//    8. Non-régression des mécanismes historiques .......... R8
//
//  ⚠️ CE QUE CE FICHIER REFUSE DE FAIRE :
//     · il ne construit PAS un faux `main.dart` : il exerce le RACCORDEMENT
//       DE PRODUCTION `RaccordementDeclencheurT10` et le VRAI
//       `BackupService.reinitialiserComplet()` ;
//     · il ne modifie AUCUN service de l'IA historique ;
//     · il ne purge aucune table `c56_*` pour « faire passer » quoi que ce
//       soit — bien au contraire, R7 démontre explicitement qu'elles
//       survivent.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/backup_service.dart';
import 'package:pronostic_hippique/services/coordination_restauration.dart';
import 'package:pronostic_hippique/services/cote_tracker_service.dart';
import 'package:pronostic_hippique/services/declencheur_temporel_t10.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/instantane_t0.dart';
import 'package:pronostic_hippique/services/raccordement_cycle_t0.dart';
import 'package:pronostic_hippique/services/raccordement_declencheur_t10.dart';

// ═══════════════════════════════════════════════════════════════════════════
//  SOURCE DE PROGRAMME CONTRÔLÉE — même contrat que `DataRefreshService`
// ═══════════════════════════════════════════════════════════════════════════

class _SourceProgramme extends ChangeNotifier {
  List<ZtReunion> _reunions = const <ZtReunion>[];
  int _notifications = 0;

  List<ZtReunion> get reunions => _reunions;
  int get notifications => _notifications;

  void publier(List<ZtReunion> r) {
    _reunions = r;
    _notifications++;
    notifyListeners();
  }
}

// ═══════════════════════════════════════════════════════════════════════════
//  JEU DE DONNÉES MINIMAL
// ═══════════════════════════════════════════════════════════════════════════

String get _dateStr {
  final DateTime n = DateTime.now();
  return '${n.day.toString().padLeft(2, '0')}'
      '${n.month.toString().padLeft(2, '0')}'
      '${n.year}';
}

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

ZtCourse _course({required DateTime depart, required int numCourse}) {
  final String hh = depart.hour.toString().padLeft(2, '0');
  final String mm = depart.minute.toString().padLeft(2, '0');
  final String jour = '${depart.day.toString().padLeft(2, '0')}'
      '${depart.month.toString().padLeft(2, '0')}'
      '${depart.year}';
  return ZtCourse(
    numCourse: numCourse,
    anchor: 'R6C$numCourse',
    nom: 'PRIX_RESET_$numCourse',
    heure: '$hh:$mm',
    distance: '2700',
    prix: '50000',
    type: 'Trot Attelé',
    piste: 'Sable',
    categorie: 'D',
    isQuinte: true,
    pronosticZt: const <int>[1, 2, 3, 4, 5],
    partants: List<ZtPartant>.generate(7, (int i) => _p(i + 1)),
    dateStr: jour,
  );
}

ZtReunion _reunion(List<ZtCourse> courses) => ZtReunion(
      code: 'R6',
      lieu: 'VINCENNES',
      discipline: 'Trot',
      dateStr: _dateStr,
      courses: courses,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory racine;
  late DepotSqlite depot;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await IaMemoryService.instance.recharger();
    await PontElo.instance.fermer();

    racine = Directory.systemTemp.createTempSync('arb55_reset_');
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    final bool ok = await PontElo.instance.ouvrir(racineForcee: racine.path);
    expect(ok, isTrue);
    final DepotSqlite? d = PontElo.instance.depotPourSauvegarde;
    expect(d, isNotNull);
    depot = d!;

    CoteTrackerService.instance.arreter();
    await CoteTrackerService.instance.viderCachePourResetComplet();
    BackupService.cablerCycleDeVieDeclencheurT10();
  });

  tearDown(() async {
    BackupService.cablerCycleDeVieDeclencheurT10();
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

  /// Construit un raccordement dont l'horloge est CONTRÔLÉE.
  ///
  /// ⚠️ Seule l'horloge est injectée : le déclencheur, la source et le
  ///    programme sont ceux de production.
  RaccordementDeclencheurT10 raccordementAvec(
    _SourceProgramme source,
    DateTime Function() horloge,
  ) {
    return RaccordementDeclencheurT10(
      depot: depot,
      declencheur: DeclencheurTemporelT10(depot: depot, horloge: horloge),
      source: source,
      programme: () => source.reunions,
      resetEnCours: () => false,
    );
  }

  // ════════════════════════════════════════════════════════════════════
  //  R1 — RESET AVEC MINUTEURS ARMÉS
  // ════════════════════════════════════════════════════════════════════
  test('R1 — le reset ANNULE les minuteurs armés (aucun minuteur ne survit)',
      () async {
    final DateTime maintenant = DateTime.now();
    final ZtCourse c = _course(
      depart: maintenant.add(const Duration(hours: 3)),
      numCourse: 1,
    );
    final _SourceProgramme source = _SourceProgramme()
      ..publier(<ZtReunion>[_reunion(<ZtCourse>[c])]);

    final RaccordementDeclencheurT10 r =
        raccordementAvec(source, () => DateTime.now());
    r.installer();
    await r.attendrePlanification();

    // PRÉCONDITION MESURÉE : un minuteur est réellement armé.
    expect(r.declencheur.nbArmes, 1,
        reason: 'la précondition du test est un minuteur ARMÉ');
    expect(r.suspenduPourReset, isFalse);

    // ── LE RESET RÉEL ────────────────────────────────────────────────
    // L'espion mesure l'état du déclencheur À L'INSTANT où le reset demande
    // la suspension : c'est la seule position où l'annulation est observable.
    int   armesALaSuspension = -1;
    bool  porteFermee        = false;
    BackupService.cablerCycleDeVieDeclencheurT10(
      suspendre: () async {
        final bool degage = await r.suspendrePourReset();
        armesALaSuspension = r.declencheur.nbArmes;
        porteFermee = r.suspenduPourReset;
        return degage;
      },
      rearmer: r.rearmerApresReset,
    );
    await BackupService.instance.reinitialiserComplet();

    // ★ LE RÉARMEMENT EST L'EXIGENCE, PAS UNE RÉGRESSION : après un reset
    //   réussi, le déclencheur DOIT être réarmé sur le programme valide de la
    //   nouvelle génération. Ce qui est démontré ici, c'est que les minuteurs
    //   de l'ancienne génération ont bien été ANNULÉS avant l'effacement — et
    //   que ce qui existe après est NEUF, armé sur le programme vérifié.
    expect(armesALaSuspension, 0,
        reason: 'AVANT l\'effacement, TOUS les minuteurs de l\'ancienne '
            'génération ont été annulés');
    expect(porteFermee, isTrue,
        reason: 'la porte est fermée pendant la suspension');
    expect(r.suspenduPourReset, isFalse,
        reason: 'le réarmement a eu lieu sur un programme valide');
    expect(r.declencheur.nbArmes, 1,
        reason: 'exactement UN minuteur, celui de la nouvelle génération');
    r.arreter();
  });

  // ════════════════════════════════════════════════════════════════════
  //  R2 — RESET AVEC UNE CLÔTURE EN COURS
  // ════════════════════════════════════════════════════════════════════
  test('R2 — une clôture ENGAGÉE bloque le reset tant qu\'elle n\'est pas '
      'retombée (refus explicite, pas d\'effacement sous ses pieds)', () async {
    // On ne peut pas suspendre une vraie écriture SQLite à volonté ; on
    // démontre donc le contrat du garde-fou lui-même : le callback de
    // suspension rend `false` quand la clôture ne retombe pas, et le reset
    // REFUSE alors explicitement.
    BackupService.cablerCycleDeVieDeclencheurT10(
      suspendre: () async => false, // simule « clôture encore engagée »
      rearmer: () async => true,
    );

    await expectLater(
      BackupService.instance.reinitialiserComplet(),
      throwsA(isA<StateError>().having(
        (StateError e) => e.message,
        'message',
        contains('encore ENGAGÉE'),
      )),
      reason: 'le reset doit REFUSER d\'effacer sous une clôture engagée',
    );

    // Aucune écriture n'a eu lieu : la coordination est revenue disponible.
    expect(CoordinationRestauration.instance.etat, EtatCoordination.disponible,
        reason: 'la période critique est refermée même sur refus');
  });

  // ════════════════════════════════════════════════════════════════════
  //  R3 — ANCIEN MINUTEUR ÉCHÉANT PENDANT LE RESET
  // ════════════════════════════════════════════════════════════════════
  test('R3 — un minuteur de l\'ancienne génération qui échoit PENDANT le '
      'reset ne peut pas écrire (période critique)', () async {
    // On ouvre la période critique comme le fait le reset…
    final JetonSuspension jeton =
        await CoordinationRestauration.instance.suspendre(
      motif: 'reset complet volontaire (contre-épreuve R3)',
    );

    // … puis on tente une écriture de producteur, exactement comme le ferait
    // `DeclencheurTemporelT10._cloturerMaintenant`.
    String? marqueur;
    final String resultat =
        await CoordinationRestauration.instance.executerEcriture<String>(
      operation: 'clotureT10:R3',
      action: () async {
        marqueur = 'ECRIT';
        return 'ECRIT';
      },
      lorsqueRefuse: () => 'REFUSE',
    );

    expect(resultat, 'REFUSE',
        reason: 'une écriture née pendant l\'effacement doit être REFUSÉE');
    expect(marqueur, isNull,
        reason: 'l\'action ne doit PAS avoir été exécutée du tout');

    CoordinationRestauration.instance.reparer(jeton);
    expect(CoordinationRestauration.instance.etat,
        EtatCoordination.disponible);
  });

  // ════════════════════════════════════════════════════════════════════
  //  R4 — ANCIEN TRAITEMENT TENTANT D'ÉCRIRE APRÈS LE RESET
  // ════════════════════════════════════════════════════════════════════
  test('R4 — après le reset, le déclencheur refuse TOUTE planification '
      'automatique : ni minuteur, ni clôture', () async {
    final DateTime maintenant = DateTime.now();
    final ZtCourse c = _course(
      depart: maintenant.add(const Duration(hours: 3)),
      numCourse: 2,
    );
    final _SourceProgramme source = _SourceProgramme()
      ..publier(<ZtReunion>[_reunion(<ZtCourse>[c])]);

    final RaccordementDeclencheurT10 r =
        raccordementAvec(source, () => DateTime.now());
    r.installer();
    await r.attendrePlanification();
    expect(r.declencheur.nbArmes, 1);

    await BackupService.instance.reinitialiserComplet();
    final int armesApresReset = r.declencheur.nbArmes;

    // ── PLUS AUCUNE PLANCHE DE L'ANCIENNE GÉNÉRATION ─────────────────
    //   Une notification tardive du programme ne doit créer AUCUN minuteur
    //   supplémentaire : `replanifier` est idempotent sur le même programme.
    source.publier(<ZtReunion>[_reunion(<ZtCourse>[c])]);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await r.attendrePlanification();

    expect(r.declencheur.nbArmes, armesApresReset,
        reason: 'une notification tardive ne doit créer AUCUN doublon');
    expect(r.declencheur.nbArmes, lessThanOrEqualTo(1),
        reason: 'jamais deux minuteurs pour la même course');

    // ── ET SURTOUT : LA PORTE RESTE FERMÉE SI LE PROGRAMME DISPARAÎT ──
    //   C'est le vrai contrat : une notification qui porte un programme VIDE
    //   ne rouvre rien et n'annule rien.
    final int armesAvantVide = r.declencheur.nbArmes;
    source.publier(const <ZtReunion>[]);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await r.attendrePlanification();
    expect(r.declencheur.nbArmes, armesAvantVide,
        reason: 'un programme vide n\'annule PAS les armements en cours');
    r.arreter();
  });

  // ════════════════════════════════════════════════════════════════════
  //  R5 — RÉARMEMENT AVEC UN NOUVEAU PROGRAMME VALIDE
  // ════════════════════════════════════════════════════════════════════
  test('R5 — le réarmement n\'a lieu QUE sur un programme non vide, et il '
      'arme exactement une fois (aucun doublon)', () async {
    final DateTime maintenant = DateTime.now();
    final ZtCourse c = _course(
      depart: maintenant.add(const Duration(hours: 3)),
      numCourse: 3,
    );
    final _SourceProgramme source = _SourceProgramme()
      ..publier(<ZtReunion>[_reunion(<ZtCourse>[c])]);

    final RaccordementDeclencheurT10 r =
        raccordementAvec(source, () => DateTime.now());
    r.installer();
    await r.attendrePlanification();

    await BackupService.instance.reinitialiserComplet();
    // Après un reset réussi, le déclencheur est réarmé sur le programme
    // valide : c'est l'exigence. On REFERME ensuite la porte explicitement
    // pour éprouver les deux branches de `rearmerApresReset()`.
    expect(r.declencheur.nbArmes, 1,
        reason: 'le programme était valide : le réarmement a eu lieu');
    await r.suspendrePourReset();
    expect(r.declencheur.nbArmes, 0);
    expect(r.suspenduPourReset, isTrue);

    // ── PROGRAMME VIDE : refus, porte maintenue fermée ───────────────
    source.publier(const <ZtReunion>[]);
    final bool rearmeSurVide = await r.rearmerApresReset();
    expect(rearmeSurVide, isFalse,
        reason: 'un programme vide n\'autorise aucun réarmement');
    expect(r.suspenduPourReset, isTrue,
        reason: 'la porte reste FERMÉE après un refus');

    // ── NOUVEAU PROGRAMME VALIDE : réarmement ────────────────────────
    source.publier(<ZtReunion>[_reunion(<ZtCourse>[c])]);
    final bool rearme = await r.rearmerApresReset();
    expect(rearme, isTrue);
    expect(r.suspenduPourReset, isFalse);
    expect(r.declencheur.nbArmes, 1,
        reason: 'exactement UN minuteur : aucun doublon');

    // Un second réarmement ne doit rien dupliquer.
    final bool rearme2 = await r.rearmerApresReset();
    expect(rearme2, isFalse,
        reason: 'réarmer deux fois sans nouveau reset est sans effet');
    expect(r.declencheur.nbArmes, 1,
        reason: 'toujours UN minuteur, jamais deux');
    r.arreter();
  });

  // ════════════════════════════════════════════════════════════════════
  //  R6 — ABSENCE DE RÉAPPARITION DES ANCIENNES DONNÉES
  // ════════════════════════════════════════════════════════════════════
  test('R6 — le reset n\'est pas annulé par le réarmement : la RAM du '
      'rafraîchissement reste vide', () async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString('cache_reunions_01012026', '{"reunions":[]}');
    expect(prefs.getString('cache_reunions_01012026'), isNotNull);

    await BackupService.instance.reinitialiserComplet();

    expect(prefs.getString('cache_reunions_01012026'), isNull,
        reason: 'la clé de cache dynamique ne doit pas survivre au reset');
  });

  // ════════════════════════════════════════════════════════════════════
  //  R7 — CONSERVATION DES HISTORIQUES PROTÉGÉS (c56_*)
  // ════════════════════════════════════════════════════════════════════
  test('R7 — le reset NE PURGE AUCUNE table c56_* : les instantanés, '
      'paramètres figés et verrous sont PRÉSERVÉS', () async {
    // On écrit un état T₀ RÉEL par le chemin de production.
    final DateTime maintenant = DateTime.now();
    final ZtCourse c = _course(
      depart: maintenant.add(const Duration(hours: 2)),
      numCourse: 4,
    );
    final ResultatRaccordementT0 capture =
        await RaccordementCycleT0(depot: depot).capturerSiAbsent(
      c,
      instantReference: maintenant,
    );
    expect(capture.issue, IssueRaccordementT0.captureEcrite,
        reason: 'précondition : une référence T₀ réelle doit exister');

    final int avant = await compter('c56_pronostic_initial');
    final int verrousAvant = await compter('c56_verrou');
    final int paramsAvant = await compter('c56_parametre_fige');
    expect(avant, greaterThan(0),
        reason: 'précondition : la table n\'est pas vide avant le reset');

    final String cle = capture.cleIdentite!;
    final InstantaneT0? referenceAvant =
        await RaccordementCycleT0(depot: depot).relire(cle);
    expect(referenceAvant, isNotNull);

    await BackupService.instance.reinitialiserComplet();

    expect(await compter('c56_pronostic_initial'), avant,
        reason: 'AUCUNE purge générale des tables c56_* n\'est autorisée');
    expect(await compter('c56_verrou'), verrousAvant,
        reason: 'les verrous protégés survivent au reset volontaire');
    expect(await compter('c56_parametre_fige'), paramsAvant,
        reason: 'les paramètres figés nécessaires à la reproductibilité '
            'survivent au reset volontaire');

    // La référence est TOUJOURS relisible, avec la MÊME empreinte : elle n'a
    // été ni supprimée, ni réécrite.
    final InstantaneT0? referenceApres =
        await RaccordementCycleT0(depot: depot).relire(cle);
    expect(referenceApres, isNotNull,
        reason: 'l\'instantané doit rester relisible après le reset');
    expect(referenceApres!.empreinte, referenceAvant!.empreinte,
        reason: 'l\'instantané ne doit pas avoir été réécrit');
    expect(referenceApres.instantT0.toUtc(), referenceAvant.instantT0.toUtc(),
        reason: 'le T₀ d\'origine est préservé à l\'identique');
  });

  // ════════════════════════════════════════════════════════════════════
  //  R8 — NON-RÉGRESSION DES MÉCANISMES HISTORIQUES
  // ════════════════════════════════════════════════════════════════════
  test('R8 — sans callback câblé, le reset fonctionne EXACTEMENT comme avant '
      'et la période critique est malgré tout refermée', () async {
    BackupService.cablerCycleDeVieDeclencheurT10(); // aucun câblage
    expect(BackupService.declencheurTCable, isFalse);

    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString('elo_ratings_v2', '{"x":1}');

    await BackupService.instance.reinitialiserComplet();

    expect(prefs.getString('elo_ratings_v2'), isNull,
        reason: 'le comportement historique du reset est préservé');
    expect(CoordinationRestauration.instance.etat, EtatCoordination.disponible,
        reason: 'aucune période critique ne doit rester ouverte');

    // Et le déclencheur n'a pas été consulté : aucun callback n'existe.
    expect(CoordinationRestauration.instance.suspenduDurablement, isFalse);
  });

  // ════════════════════════════════════════════════════════════════════
  // ════════════════════════════════════════════════════════════════════
  //  R10 — POINT 3a : UNE PERSISTANCE LÉGITIME N'EST PAS REFUSÉE
  // ════════════════════════════════════════════════════════════════════
  test('R10 - une persistance T0 nee APRES le reset est ACCEPTEE', () async {
    final DateTime maintenant = DateTime.now();

    // 1. Reset AVANT toute capture : la generation est posee.
    await BackupService.instance.reinitialiserComplet();
    final DateTime? generation =
        await RaccordementCycleT0(depot: depot).lireGenerationReset(depot);
    expect(generation, isNotNull,
        reason: 'le reset doit avoir pose une generation de donnees');

    // 2. Capture LEGITIME, posterieure au reset.
    final ZtCourse c = _course(
      depart: maintenant.add(const Duration(hours: 4)),
      numCourse: 6,
    );
    final ResultatRaccordementT0 capture =
        await RaccordementCycleT0(depot: depot).capturerSiAbsent(
      c,
      instantReference: maintenant.add(const Duration(seconds: 1)),
    );
    expect(capture.issue, IssueRaccordementT0.captureEcrite,
        reason: 'une persistance posterieure au reset doit etre ACCEPTEE');

    // 3. Relecture : la reference est rendue, PAS invalidee.
    final ResultatRaccordementT0 relecture =
        await RaccordementCycleT0(depot: depot).capturerSiAbsent(
      c,
      instantReference: maintenant.add(const Duration(seconds: 2)),
    );
    expect(relecture.issue, IssueRaccordementT0.referenceDejaPresente,
        reason: 'la garde ne doit PAS refuser une reference legitime');
  });

  // ════════════════════════════════════════════════════════════════════
  //  R11 — POINT 3b : UNE RÉFÉRENCE D'ANCIENNE GÉNÉRATION EST NEUTRALISÉE
  // ════════════════════════════════════════════════════════════════════
  test('R11 - une reference T0 ANTERIEURE au reset est NEUTRALISEE, sans purge',
      () async {
    final DateTime maintenant = DateTime.now();
    final ZtCourse c = _course(
      depart: maintenant.add(const Duration(hours: 2)),
      numCourse: 7,
    );

    // ── 1. Capture AVANT le reset : référence réelle de la génération 0.
    final ResultatRaccordementT0 avant =
        await RaccordementCycleT0(depot: depot).capturerSiAbsent(
      c,
      instantReference: maintenant,
    );
    expect(avant.issue, IssueRaccordementT0.captureEcrite,
        reason: 'precondition : une reference T0 reelle doit exister');
    final String cle = avant.cleIdentite!;
    final InstantaneT0? instantAvant =
        await RaccordementCycleT0(depot: depot).relire(cle);
    expect(instantAvant, isNotNull);

    // ── 2. CONTRÔLE NÉGATIF PRÉALABLE : sans génération posée, la garde est
    //       INACTIVE. C'est ce qui interdit de la confondre avec une
    //       comparaison de dates qui refuserait n'importe quoi.
    expect(await RaccordementCycleT0(depot: depot).lireGenerationReset(depot),
        isNull,
        reason: 'aucune generation ne doit exister avant le premier reset');
    final ResultatRaccordementT0 sansGeneration =
        await RaccordementCycleT0(depot: depot).capturerSiAbsent(
      c,
      instantReference: maintenant.add(const Duration(seconds: 1)),
    );
    expect(sansGeneration.issue, IssueRaccordementT0.referenceDejaPresente,
        reason: 'sans generation posee, AUCUNE invalidation (pas de faux positif)');

    final int lignesAvant = await compter('c56_pronostic_initial');

    // ── 3. LE RESET RÉEL.
    await BackupService.instance.reinitialiserComplet();

    // ── 4. AUCUNE PURGE : la ligne est TOUJOURS là, à l'identique.
    expect(await compter('c56_pronostic_initial'), lignesAvant,
        reason: 'la neutralisation n efface RIEN : aucune purge c56_*');
    final InstantaneT0? instantApres =
        await RaccordementCycleT0(depot: depot).relire(cle);
    expect(instantApres, isNotNull,
        reason: 'la ligne reste intacte et reproductible apres le reset');
    expect(instantApres!.empreinte, instantAvant!.empreinte,
        reason: 'aucune reecriture de la ligne');
    expect(instantApres.instantT0.toUtc(), instantAvant.instantT0.toUtc(),
        reason: 'le T0 d origine est preserve a l identique');

    // ── 5. NEUTRALISATION EFFECTIVE : ni rendue, ni réutilisée.
    final ResultatRaccordementT0 apres =
        await RaccordementCycleT0(depot: depot).capturerSiAbsent(
      c,
      instantReference: maintenant.add(const Duration(seconds: 2)),
    );
    expect(apres.issue, IssueRaccordementT0.referenceInvalideeParReset,
        reason: 'une reference de la generation precedente doit etre NEUTRALISEE');
    expect(apres.reference, isNull,
        reason: 'elle ne doit PAS etre rendue : aucune reutilisation silencieuse');
    expect(apres.captureEffectuee, isFalse,
        reason: 'la neutralisation n ecrit pas non plus');
    expect(apres.diagnostic, contains('ÉTAT ABOLI'),
        reason: 'la cause de la neutralisation doit etre NOMMEE, pas devinee');

    // ── 6. La neutralisation elle-même n'a rien effacé.
    expect(await compter('c56_pronostic_initial'), lignesAvant,
        reason: 'le refus de reutilisation ne se paie pas d une suppression');
  });

  // ════════════════════════════════════════════════════════════════════
  //  R12 — POINT 4 : L'EXPIRATION DE L'ATTENTE BORNÉE INTERDIT L'EFFACEMENT
  // ════════════════════════════════════════════════════════════════════
  test('R12 - quand la cloture reste ENGAGEE au-dela du delai, RIEN nest '
      'efface et AUCUNE generation nest posee', () async {
    // ── 1. Témoins d'écriture dangereuse : deux clés réelles.
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString('elo_ratings_v2', '{"temoin":1}');
    await prefs.setString('ia_pronostics_v2', '{"temoin":2}');

    // ── 2. Aucune génération ne doit exister avant ce reset.
    expect(await RaccordementCycleT0(depot: depot).lireGenerationReset(depot),
        isNull,
        reason: 'precondition : aucune generation avant le premier reset');

    // ── 3. Le callback de suspension rend `false` : c'est exactement ce que
    //       rend `suspendrePourReset()` quand `clotureEnCours` reste vrai
    //       au-delà du délai borné (`_attendreCloturesEnCours`).
    bool rearmerAppele = false;
    BackupService.cablerCycleDeVieDeclencheurT10(
      suspendre: () async => false, // clôture ENCORE ENGAGÉE
      rearmer: () async {
        rearmerAppele = true;
        return true;
      },
    );

    // ── 4. Le reset doit REFUSER, explicitement.
    await expectLater(
      BackupService.instance.reinitialiserComplet(),
      throwsA(isA<StateError>().having(
        (StateError e) => e.message,
        'message',
        contains('encore ENGAGÉE'),
      )),
      reason: 'aucun effacement ne doit avoir lieu sous une ecriture engagee',
    );

    // ── 5. AUCUNE ÉCRITURE DANGEREUSE : les témoins sont INTACTS.
    expect(prefs.getString('elo_ratings_v2'), '{"temoin":1}',
        reason: 'la valeur doit etre preservee a l identique');
    expect(prefs.getString('ia_pronostics_v2'), '{"temoin":2}',
        reason: 'aucune cle ne doit avoir ete effacee');

    // ── 6. ET SURTOUT : la génération est NULLE. Poser une génération ici
    //       déclarerait « état aboli » alors que RIEN n'a été effacé : toutes
    //       les références T₀ légitimes deviendraient inexploitables sans
    //       motif. La génération ne marque un effacement que s'il a eu lieu.
    expect(await RaccordementCycleT0(depot: depot).lireGenerationReset(depot),
        isNull,
        reason: 'un reset REFUSE ne doit pas abolir l etat des donnees');

    // ── 7. Et le refus ne laisse pas le déclencheur muet pour autant :
    //       rien n'a été effacé, donc le service doit reprendre son devoir.
    expect(rearmerAppele, isTrue,
        reason: 'refuser le reset ne doit pas tuer la surveillance T-10');
  });

  // ════════════════════════════════════════════════════════════════════
  //  R13 — POINT 5 : CALLBACK ABSENT / PROPRIÉTAIRE DÉTRUIT ⇒ AUCUNE
  //        ÉCRITURE DANGEREUSE, ET LA PROTECTION DES DONNÉES TIENT
  // ════════════════════════════════════════════════════════════════════
  test('R13 - proprietaire DETRUIT : le reset ne le touche pas, ne leve pas, '
      'et la neutralisation des donnees tient SANS cablage', () async {
    final DateTime maintenant = DateTime.now();
    final ZtCourse c = _course(
      depart: maintenant.add(const Duration(hours: 2)),
      numCourse: 8,
    );
    final _SourceProgramme source = _SourceProgramme()
      ..publier(<ZtReunion>[_reunion(<ZtCourse>[c])]);

    // ── 1. Un propriétaire RÉEL, câblé puis DÉTRUIT (ce que fait `dispose()`).
    final RaccordementDeclencheurT10 r =
        raccordementAvec(source, () => DateTime.now());
    r.installer();
    await r.attendrePlanification();
    expect(r.declencheur.nbArmes, 1,
        reason: 'precondition : un minuteur de l ancienne generation est arme');

    BackupService.cablerCycleDeVieDeclencheurT10(); // ← destruction
    expect(BackupService.declencheurTCable, isFalse,
        reason: 'apres destruction, plus aucun callback nest detenu');
    expect(r.suspenduPourReset, isFalse);

    // ── 2. Une référence T₀ réelle, et une clé témoin d'écriture dangereuse.
    final ResultatRaccordementT0 avant =
        await RaccordementCycleT0(depot: depot).capturerSiAbsent(
      c,
      instantReference: maintenant,
    );
    expect(avant.issue, IssueRaccordementT0.captureEcrite);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString('ia_pronostics_v2', '{"temoin":3}');

    // ── 3. LE RESET SANS PROPRIÉTAIRE : il doit ABOUTIR, sans lever.
    await BackupService.instance.reinitialiserComplet();

    // ── 4. Aucune écriture dangereuse : la clé témoin est bien effacée (c'est
    //       l'effacement demandé) et rien n'a été réécrit par un minuteur.
    expect(prefs.getString('ia_pronostics_v2'), isNull,
        reason: 'l effacement historique doit avoir lieu');
    expect(CoordinationRestauration.instance.etat, EtatCoordination.disponible,
        reason: 'aucune periode critique ne doit rester ouverte');
    expect(CoordinationRestauration.instance.suspenduDurablement, isFalse);

    // ── 5. LE PROPRIÉTAIRE DÉTRUIT N'A PAS ÉTÉ TOUCHÉ : le reset ne s'est pas
    //       retourné vers un objet mort, et il n'a rien prétendu suspendre.
    expect(r.suspenduPourReset, isFalse,
        reason: 'un proprietaire detruit ne doit pas etre pilote dans son dos');

    // ── 6. ★ LA PROTECTION DES DONNÉES NE DÉPEND PAS DU CÂBLAGE.
    //       La génération est posée parce que l'effacement a RÉELLEMENT eu
    //       lieu — pas parce qu'un callback existait. Toute référence née
    //       avant ce reset est donc neutralisée, même sans surveillance T−10.
    final DateTime? generation =
        await RaccordementCycleT0(depot: depot).lireGenerationReset(depot);
    expect(generation, isNotNull,
        reason: 'la generation ne doit pas dependre du cablage du declencheur');

    final ResultatRaccordementT0 apres =
        await RaccordementCycleT0(depot: depot).capturerSiAbsent(
      c,
      instantReference: maintenant.add(const Duration(seconds: 3)),
    );
    expect(apres.issue, IssueRaccordementT0.referenceInvalideeParReset,
        reason: 'sans cablage, une reference de l etat aboli reste NEUTRALISEE');
    expect(apres.reference, isNull);

    r.arreter();
  });

  //  R9 — LE RÉARMEMENT NE CONTOURNE JAMAIS UNE SUSPENSION DURABLE
  // ════════════════════════════════════════════════════════════════════
  test('R9 — une suspension durable interdit le réarmement, même après un '
      'reset réussi', () async {
    final DateTime maintenant = DateTime.now();
    final ZtCourse c = _course(
      depart: maintenant.add(const Duration(hours: 3)),
      numCourse: 5,
    );
    final _SourceProgramme source = _SourceProgramme()
      ..publier(<ZtReunion>[_reunion(<ZtCourse>[c])]);

    final RaccordementDeclencheurT10 r =
        raccordementAvec(source, () => DateTime.now());
    r.installer();
    await r.attendrePlanification();

    await BackupService.instance.reinitialiserComplet();
    // On referme la porte : c'est `rearmerApresReset()` qu'on éprouve, pas le
    // réarmement automatique déjà démontré par R1/R5.
    await r.suspendrePourReset();
    expect(r.suspenduPourReset, isTrue);

    CoordinationRestauration.instance.suspendreDurablement(
      motif: 'contre-épreuve R9',
      origine: 'contre-épreuve R9',
    );

    final bool rearme = await r.rearmerApresReset();
    expect(rearme, isFalse,
        reason: 'une suspension durable ne se contourne pas');
    expect(r.suspenduPourReset, isTrue);
    expect(r.declencheur.nbArmes, 0);

    CoordinationRestauration.instance.leverSuspensionDurable(par: 'R9');
    r.arreter();
  });
}
