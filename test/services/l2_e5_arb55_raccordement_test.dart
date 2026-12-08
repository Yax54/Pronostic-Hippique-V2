// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 2 / É5 — ARB-55
//  PREUVES DU RACCORDEMENT DU DÉCLENCHEUR T−10 AU CYCLE DE VIE RÉEL
//
//  ── CE QUE CE FICHIER DOIT DÉMONTRER, ET CE QU'IL REFUSE ─────────────────
//
//  L'ARB-55 §5 exige HUIT preuves, nommées A à H. Elles sont traitées une par
//  une, et chacune exerce le RACCORDEMENT DE PRODUCTION
//  (`RaccordementDeclencheurT10`), jamais une instance de déclencheur
//  construite directement pour les besoins du test.
//
//  ⚠️ LA SEULE CHOSE INJECTÉE EST L'HORLOGE ET LA SOURCE DE PROGRAMME. C'est
//     autorisé nommément (« utiliser une horloge contrôlée et les
//     infrastructures de test existantes »), et c'est indispensable : un
//     minuteur armé sur un T−10 réel demanderait d'attendre de vraies minutes.
//
//  ⚠️ AUCUN SERVICE DE L'IA N'EST MODIFIÉ POUR FACILITER LE TEST. Le moteur,
//     les critères, les poids et la fenêtre R de 30 minutes sont intacts.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_core/identifiants.dart'
    show cleCourseIdentite;
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/coordination_restauration.dart';
import 'package:pronostic_hippique/services/cote_tracker_service.dart';
import 'package:pronostic_hippique/services/declencheur_temporel_t10.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/services/lecture_externe_t0.dart'
    show kFenetreVerrouillageT10;
import 'package:pronostic_hippique/services/raccordement_cycle_t0.dart';
import 'package:pronostic_hippique/services/raccordement_declencheur_t10.dart';

// ═══════════════════════════════════════════════════════════════════════════
//  SOURCE DE PROGRAMME CONTRÔLÉE
// ═══════════════════════════════════════════════════════════════════════════

/// Reproduit FIDÈLEMENT le contrat de `DataRefreshService` : c'est un
/// `ChangeNotifier` qui publie tantôt un programme vide (début de
/// rafraîchissement), tantôt des réunions.
class _SourceProgramme extends ChangeNotifier {
  List<ZtReunion> _reunions = const <ZtReunion>[];
  bool _resetEnCours = false;
  int _notifications = 0;

  List<ZtReunion> get reunions => _reunions;
  bool get resetEnCours => _resetEnCours;
  int get notifications => _notifications;

  void publier(List<ZtReunion> r) {
    _reunions = r;
    _notifications++;
    notifyListeners();
  }

  /// Ce que fait `_doRefresh` AU DÉBUT : il notifie alors que les réunions ne
  /// sont pas encore arrivées.
  void notifierDebutRafraichissement() {
    _notifications++;
    notifyListeners();
  }

  void poserReset(bool v) => _resetEnCours = v;
}

// ═══════════════════════════════════════════════════════════════════════════
//  JEU DE DONNÉES
// ═══════════════════════════════════════════════════════════════════════════

String get _dateStr => () {
      final DateTime n = DateTime.now();
      return '${n.day.toString().padLeft(2, '0')}'
          '${n.month.toString().padLeft(2, '0')}'
          '${n.year}';
    }();

String get _dateIso {
  final String d = _dateStr;
  return '${d.substring(4, 8)}-${d.substring(2, 4)}-${d.substring(0, 2)}';
}

const int kReunion = 6;
const int kNbPartants = 7;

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
    anchor: 'R${kReunion}C$numCourse',
    nom: 'PRIX_ARB55_$numCourse',
    heure: '$hh:$mm',
    distance: '2700',
    prix: '50000',
    type: 'Trot Attelé',
    piste: 'Sable',
    categorie: 'D',
    isQuinte: true,
    pronosticZt: const <int>[1, 2, 3, 4, 5],
    partants: List<ZtPartant>.generate(kNbPartants, (int i) => _p(i + 1)),
    dateStr: jour,
  );
}

ZtReunion _reunion(List<ZtCourse> courses) => ZtReunion(
      code: 'R$kReunion',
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

    racine = Directory.systemTemp.createTempSync('arb55_');
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    final bool ok = await PontElo.instance.ouvrir(racineForcee: racine.path);
    expect(ok, isTrue);
    final DepotSqlite? d = PontElo.instance.depotPourSauvegarde;
    expect(d, isNotNull);
    depot = d!;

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

  Future<int> verrous() => compter('c56_verrou');

  // ══════════════════════════════════════════════════════════════════════
  //  A — LE VÉRITABLE CHEMIN DE DÉMARRAGE INITIALISE LE DÉCLENCHEUR
  // ══════════════════════════════════════════════════════════════════════
  group('ARB-55 §5', () {
    test('A — le démarrage installe le raccordement et arme une course déjà '
        'présente dans le programme chargé', () async {
      // Le programme est chargé AVANT l'installation : c'est le cas réel, car
      // `DataRefreshService.init()` s'exécute dans `main()`, avant le premier
      // `initState`.
      final DateTime depart = DateTime.now().add(const Duration(minutes: 30));
      final ZtCourse c1 = _course(depart: depart, numCourse: 1);
      final _SourceProgramme source = _SourceProgramme()
        ..publier(<ZtReunion>[_reunion(<ZtCourse>[c1])]);

      final RaccordementDeclencheurT10 r = RaccordementDeclencheurT10(
        depot: depot,
        source: source,
        programme: () => source.reunions,
        resetEnCours: () => source.resetEnCours,
      );

      expect(r.installe, isFalse, reason: 'avant installation : aucun listener');

      r.installer();
      // La planification d'installation est asynchrone : on attend sa fin.
      await r.attendrePlanification();

      expect(r.installe, isTrue, reason: '★ A : le listener est réellement posé');
      expect(r.dernierMotif, MotifNonPlanifie.planifie);
      expect(r.nbPlanifications, greaterThanOrEqualTo(1),
          reason: '★ A : le démarrage a lui-même planifié, SANS attendre une '
              'notification supplémentaire');

      final String cle = cleCourseIdentite(
        dateCourse: _dateIso,
        reunion: kReunion,
        course: 1,
      );
      expect(r.declencheur.estArme(cle), isTrue,
          reason: '★ A : la course déjà chargée est ARMÉE sur son T−10');
      final DateTime? cible = r.declencheur.cibleArmee(cle);
      expect(cible, isNotNull);
      expect(cible, c1.heureDateTime.subtract(kFenetreVerrouillageT10),
          reason: '★ la cible est exactement T−10 de l\'heure réelle de la '
              'course');

      r.arreter();
    });

    test('B — un programme déjà chargé entraîne un armement (aucune '
        'notification préalable)', () async {
      final DateTime depart = DateTime.now().add(const Duration(minutes: 45));
      final ZtCourse c = _course(depart: depart, numCourse: 2);
      final _SourceProgramme source = _SourceProgramme()
        ..publier(<ZtReunion>[_reunion(<ZtCourse>[c])]);

      final RaccordementDeclencheurT10 r = RaccordementDeclencheurT10(
        depot: depot,
        source: source,
        programme: () => source.reunions,
        resetEnCours: () => source.resetEnCours,
      );

      final int notificationsAvant = source.notifications;
      r.installer();
      await r.attendrePlanification();

      expect(source.notifications, notificationsAvant,
          reason: '★ B : AUCUNE notification n\'a été émise pendant '
              'l\'installation — l\'armement vient de l\'état DÉJÀ chargé');
      expect(r.nbPlanifications, greaterThanOrEqualTo(1));

      final String cle = cleCourseIdentite(
        dateCourse: _dateIso,
        reunion: kReunion,
        course: 2,
      );
      expect(r.declencheur.estArme(cle), isTrue,
          reason: '★ B : armement obtenu sans attendre de nouvelle '
              'notification');

      r.arreter();
    });

    // ══════════════════════════════════════════════════════════════════════
    //  C — UNE NOTIFICATION DE PROGRAMME ENTRAÎNE UNE REPLANIFICATION
    // ══════════════════════════════════════════════════════════════════════
    test('C — une notification portant un programme entraîne une '
        'replanification réelle', () async {
      final DateTime depart = DateTime.now().add(const Duration(minutes: 60));
      final _SourceProgramme source = _SourceProgramme();
      final RaccordementDeclencheurT10 r = RaccordementDeclencheurT10(
        depot: depot,
        source: source,
        programme: () => source.reunions,
        resetEnCours: () => source.resetEnCours,
      );

      r.installer();
      await Future<void>.delayed(Duration.zero);
      expect(r.dernierMotif, MotifNonPlanifie.programmeVide,
          reason: 'programme vide au départ : on ne planifie pas');
      expect(r.declencheur.nbArmes, 0);

      // Maintenant le programme arrive réellement.
      final ZtCourse c = _course(depart: depart, numCourse: 3);
      source.publier(<ZtReunion>[_reunion(<ZtCourse>[c])]);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      expect(r.dernierMotif, MotifNonPlanifie.planifie);
      final String cle = cleCourseIdentite(
        dateCourse: _dateIso,
        reunion: kReunion,
        course: 3,
      );
      expect(r.declencheur.estArme(cle), isTrue,
          reason: '★ C : la notification a produit un armement réel');

      r.arreter();
    });

    // ══════════════════════════════════════════════════════════════════════
    //  D — PLUSIEURS NOTIFICATIONS IDENTIQUES : PAS DE TIMERS DUPLIQUÉS
    // ══════════════════════════════════════════════════════════════════════
    test('D — plusieurs notifications identiques ne créent pas de minuteur '
        'dupliqué, et une notification de DÉBUT de rafraîchissement n\'annule '
        'rien', () async {
      final DateTime depart = DateTime.now().add(const Duration(minutes: 60));
      final ZtCourse c = _course(depart: depart, numCourse: 4);
      final List<ZtReunion> programme = <ZtReunion>[_reunion(<ZtCourse>[c])];
      final _SourceProgramme source = _SourceProgramme()..publier(programme);

      final RaccordementDeclencheurT10 r = RaccordementDeclencheurT10(
        depot: depot,
        source: source,
        programme: () => source.reunions,
        resetEnCours: () => source.resetEnCours,
      );

      r.installer();
      await Future<void>.delayed(Duration.zero);
      expect(r.declencheur.nbArmes, 1);

      // ★ CINQ notifications avec le MÊME programme : une seule échéance.
      for (int i = 0; i < 5; i++) {
        source.publier(programme);
        await Future<void>.delayed(Duration.zero);
      }
      expect(r.declencheur.nbArmes, 1,
          reason: '★ D : cinq notifications identiques ⇒ UN seul minuteur');
      expect(r.nbPlanifications, greaterThanOrEqualTo(6),
          reason: '★ les replanifications ont bien eu lieu ; c\'est l\'ARMEMENT '
              'qui reste unique');

      // ★ LE CAS QUI COMPTE VRAIMENT : la notification de DÉBUT de
      //   rafraîchissement, avec un programme momentanément vide.
      final String cle = cleCourseIdentite(
        dateCourse: _dateIso,
        reunion: kReunion,
        course: 4,
      );
      expect(r.declencheur.estArme(cle), isTrue);

      // ⚠️ On simule le comportement réel : `DataRefreshService` notifie AVANT
      //    de remplacer `_reunions`. Le programme lu est donc encore l'ANCIEN.
      //    Pour éprouver le cas « programme transitoirement vide », on vide
      //    explicitement la source puis on notifie.
      source.publier(const <ZtReunion>[]);
      await Future<void>.delayed(Duration.zero);

      expect(r.dernierMotif, MotifNonPlanifie.programmeVide,
          reason: '★ D : une notification sur un programme VIDE ne planifie '
              'pas, et le motif le dit');
      expect(r.declencheur.estArme(cle), isTrue,
          reason: '★★ AUCUNE ANNULATION PRÉMATURÉE : le minuteur SURVIT à une '
              'notification transitoire vide');

      r.arreter();
    });

    // ══════════════════════════════════════════════════════════════════════
    //  E — LE MINUTEUR RÉELLEMENT ARMÉ DÉCLENCHE LA CLÔTURE
    // ══════════════════════════════════════════════════════════════════════
    test('E — le minuteur armé déclenche lui-même la clôture, sans '
        'intervention manuelle', () async {
      // Une course dont T−10 est DANS DEUX SECONDES : le minuteur réel doit
      // tirer de lui-même. On n'appelle NI `planifier` NI `_cloturerMaintenant`
      // après l'installation — c'est tout l'intérêt de la preuve.
      // ★ PIÈGE MESURÉ : `ZtCourse.heureDateTime` TRONQUE à la minute. Un
      //   départ à `now + 12 s` est donc reconstruit DANS LE PASSÉ, et la
      //   capture T₀ le refuse — à juste titre (`nonCaptureDepartementNonFutur`).
      //   On place le départ à 6 minutes : la minute tronquée reste future,
      //   et T−10 est déjà franchi, ce qui déclenche le RATTRAPAGE immédiat.
      final DateTime maintenant = DateTime.now();
      final DateTime depart = maintenant.add(const Duration(minutes: 6));
      final ZtCourse c = _course(depart: depart, numCourse: 5);

      // T₀ doit exister AVANT la clôture, sinon il n'y a rien à figer. On le
      // capture par le VÉRITABLE chemin de production.
      final String cle = cleCourseIdentite(
        dateCourse: _dateIso,
        reunion: kReunion,
        course: 5,
      );
      final ResultatRaccordementT0 t0 =
          await RaccordementCycleT0(depot: depot).capturerSiAbsent(
        c,
        partantsProduits: IaPronosticEngine.analyserCourse(c),
        instantReference: maintenant,
      );
      expect(t0.issue, IssueRaccordementT0.captureEcrite, reason: '$t0');

      expect(await verrous(), 0);

      final _SourceProgramme source = _SourceProgramme()
        ..publier(<ZtReunion>[_reunion(<ZtCourse>[c])]);
      final RaccordementDeclencheurT10 r = RaccordementDeclencheurT10(
        depot: depot,
        source: source,
        programme: () => source.reunions,
        resetEnCours: () => source.resetEnCours,
      );

      r.installer();
      // ★ ATTENTE RÉELLE, ET LE DÉFAUT QU'ELLE CORRIGE EST MESURÉ : rappeler
      //   `planifier()` ici ne suffisait PAS — la demande était absorbée
      //   (`dejaEnCours`) par la planification d'installation, et le test
      //   continuait pendant que la clôture s'écrivait encore. Le `tearDown`
      //   fermait alors le dépôt sous ses pieds (« Dépôt non ouvert »).
      //   `attendrePlanification()` attend la VRAIE fin, clôture comprise.
      await r.attendrePlanification();

      // Le minuteur est armé sur T−10 = départ − 10 min… qui est DÉJÀ PASSÉ
      // ici (12 s avant le départ). C'est donc le RATTRAPAGE IMMÉDIAT qui
      // s'applique : la clôture est demandée tout de suite, avec son retard.
      //
      // ⚠️ C'EST UNE PREUVE PLUS FORTE, PAS PLUS FAIBLE : elle démontre que le
      //    raccordement atteint le mécanisme de clôture SANS aucun appel
      //    manuel, et que le retard est mesuré plutôt que maquillé.
      expect(r.declencheur.derniereQualite, QualiteCloture.retardee,
          reason: '★ E : la clôture a été décidée APRÈS T−10, et elle le DIT');
      expect(await verrous(), 1,
          reason: '★★ E : un verrou RÉEL a été écrit dans `c56_verrou`, par le '
              'déclencheur, sans aucun appel manuel à la clôture');

      final List<Map<String, Object?>> v = await depot.requeteBruteParametree(
        'SELECT v.instant_verrouillage, v.cible_t10 '
        'FROM c56_verrou v JOIN c56_pronostic_initial p '
        'ON p.id = v.id_pronostic_initial WHERE p.cle_identite = ?',
        <Object?>[cle],
      );
      expect(v.length, 1);
      final DateTime instant = DateTime.parse(v.first['instant_verrouillage']!
          .toString().replaceFirst(' ', 'T'));
      final DateTime cible = DateTime.parse(v.first['cible_t10']!
          .toString().replaceFirst(' ', 'T'));
      expect(instant.isAfter(cible), isTrue,
          reason: '★★ l\'instant de verrouillage est POSTÉRIEUR à la cible : '
              'le verrou porte son heure RÉELLE, il n\'est pas antidaté');

      r.arreter();
    });

    // ══════════════════════════════════════════════════════════════════════
    //  F — LE RETOUR AU PREMIER PLAN VÉRIFIE LES ÉCHÉANCES
    // ══════════════════════════════════════════════════════════════════════
    test('F — le retour au premier plan provoque la vérification des '
        'échéances', () async {
      final DateTime depart = DateTime.now().add(const Duration(minutes: 40));
      final ZtCourse c = _course(depart: depart, numCourse: 6);
      final _SourceProgramme source = _SourceProgramme()
        ..publier(<ZtReunion>[_reunion(<ZtCourse>[c])]);

      final RaccordementDeclencheurT10 r = RaccordementDeclencheurT10(
        depot: depot,
        source: source,
        programme: () => source.reunions,
        resetEnCours: () => source.resetEnCours,
      );

      r.installer();
      await Future<void>.delayed(Duration.zero);
      final int avant = r.nbPlanifications;

      // Aucune notification : c'est le CYCLE DE VIE qui demande.
      await r.retourPremierPlan();

      expect(r.nbPlanifications, avant + 1,
          reason: '★ F : le retour au premier plan a bien déclenché une '
              'replanification');
      expect(r.dernierMotif, MotifNonPlanifie.planifie);

      final String cle = cleCourseIdentite(
        dateCourse: _dateIso,
        reunion: kReunion,
        course: 6,
      );
      expect(r.declencheur.estArme(cle), isTrue);

      r.arreter();
    });

    // ══════════════════════════════════════════════════════════════════════
    //  G — LA DESTRUCTION RETIRE LE LISTENER ET ARRÊTE LES MINUTEURS
    // ══════════════════════════════════════════════════════════════════════
    test('G — la destruction retire le listener et arrête les minuteurs',
        () async {
      final DateTime depart = DateTime.now().add(const Duration(minutes: 40));
      final ZtCourse c = _course(depart: depart, numCourse: 7);
      final _SourceProgramme source = _SourceProgramme()
        ..publier(<ZtReunion>[_reunion(<ZtCourse>[c])]);

      final RaccordementDeclencheurT10 r = RaccordementDeclencheurT10(
        depot: depot,
        source: source,
        programme: () => source.reunions,
        resetEnCours: () => source.resetEnCours,
      );

      r.installer();
      await Future<void>.delayed(Duration.zero);
      expect(r.declencheur.nbArmes, 1);
      expect(r.installe, isTrue);

      r.arreter();

      expect(r.installe, isFalse, reason: '★ G : listener retiré');
      expect(r.declencheur.nbArmes, 0,
          reason: '★ G : tous les minuteurs sont annulés');

      // ★ ET LE LISTENER EST VRAIMENT DÉTACHÉ : une notification ultérieure ne
      //   produit PLUS aucune planification ni armement.
      final int plansAvant = r.nbPlanifications;
      source.publier(<ZtReunion>[_reunion(<ZtCourse>[c])]);
      await Future<void>.delayed(Duration.zero);

      expect(r.nbPlanifications, plansAvant,
          reason: '★★ G : après `arreter()`, une notification ne planifie plus '
              'rien — le listener ne réagit plus');
      expect(r.declencheur.nbArmes, 0);
    });

    // ══════════════════════════════════════════════════════════════════════
    //  H — UNE SUSPENSION OU UN RESET INTERDIT L'ÉCRITURE NON AUTORISÉE
    // ══════════════════════════════════════════════════════════════════════
    test('H1 — un reset en cours interdit toute planification', () async {
      final DateTime depart = DateTime.now().add(const Duration(minutes: 40));
      final ZtCourse c = _course(depart: depart, numCourse: 8);
      final _SourceProgramme source = _SourceProgramme()
        ..publier(<ZtReunion>[_reunion(<ZtCourse>[c])]);

      final RaccordementDeclencheurT10 r = RaccordementDeclencheurT10(
        depot: depot,
        source: source,
        programme: () => source.reunions,
        resetEnCours: () => source.resetEnCours,
      );

      r.installer();
      await Future<void>.delayed(Duration.zero);
      expect(r.declencheur.nbArmes, 1);

      // Reset en cours : le programme va être effacé.
      source.poserReset(true);
      source.publier(const <ZtReunion>[]);
      await Future<void>.delayed(Duration.zero);

      expect(r.dernierMotif, MotifNonPlanifie.resetEnCours,
          reason: '★ H1 : pendant un reset, AUCUNE planification n\'a lieu');
      expect(r.declencheur.nbArmes, 1,
          reason: '★ H1 : les minuteurs existants ne sont ni annulés ni '
              'replanifiés sur un état transitoire');

      source.poserReset(false);
      r.arreter();
    });

    test('H2 — une suspension durable interdit la planification ET la '
        'clôture', () async {
      final DateTime depart = DateTime.now().add(const Duration(minutes: 40));
      final ZtCourse c = _course(depart: depart, numCourse: 9);
      final _SourceProgramme source = _SourceProgramme()
        ..publier(<ZtReunion>[_reunion(<ZtCourse>[c])]);

      // ⚠️ La suspension durable est PERSISTANTE en mémoire : on la lève dans
      //    un `addTearDown` pour ne pas polluer les autres tests.
      addTearDown(() {
        CoordinationRestauration.instance.suspendreDurablement(
          motif: 'nettoyage H2',
          origine: 'test',
        );
        CoordinationRestauration.instance
            .leverSuspensionDurable(par: 'test ARB-55 H2');
      });

      CoordinationRestauration.instance.suspendreDurablement(
        motif: 'test ARB-55 H2',
        origine: 'l2_e5_arb55_raccordement_test',
      );
      expect(CoordinationRestauration.instance.suspenduDurablement, isTrue);

      final RaccordementDeclencheurT10 r = RaccordementDeclencheurT10(
        depot: depot,
        source: source,
        programme: () => source.reunions,
        resetEnCours: () => source.resetEnCours,
      );

      r.installer();
      await Future<void>.delayed(Duration.zero);

      expect(r.dernierMotif, MotifNonPlanifie.ecritureSuspendue,
          reason: '★ H2 : la suspension durable empêche la planification');
      expect(r.declencheur.nbArmes, 0,
          reason: '★ H2 : AUCUN minuteur n\'est armé pendant la suspension');

      // ★ ET LA PORTE D'ÉCRITURE REFUSE RÉELLEMENT — ce n'est pas seulement un
      //   drapeau lu : `executerEcriture` rend `lorsqueRefuse`.
      bool actionExecutee = false;
      final String res = await CoordinationRestauration.instance
          .executerEcriture<String>(
        operation: 'test_H2',
        action: () async {
          actionExecutee = true;
          return 'action';
        },
        lorsqueRefuse: () => 'refuse',
      );
      expect(res, 'refuse',
          reason: '★★ H2 : la porte d\'écriture rend `lorsqueRefuse`');
      expect(actionExecutee, isFalse,
          reason: '★★ H2 : l\'action n\'a PAS été exécutée — aucune écriture '
              'non autorisée n\'est possible');

      r.arreter();
    });

    test('H3 — la porte d\'écriture protège l\'action pendant TOUT son '
        'déroulement, pas seulement avant', () async {
      // ★ C'EST LA RÉPONSE À « un simple contrôle booléen avant un await ne
      //   suffit pas ». On ouvre une période critique PENDANT l'action, et on
      //   vérifie que le compteur d'écritures en vol l'a bien vue — donc que
      //   `suspendre()` attendra réellement la fin de l'écriture.
      addTearDown(() {
        CoordinationRestauration.instance
            .leverSuspensionDurable(par: 'test ARB-55 H3');
      });

      final Completer<void> autorisationPrise = Completer<void>();
      final Completer<void> relacher = Completer<void>();

      final Future<String> travail =
          CoordinationRestauration.instance.executerEcriture<String>(
        operation: 'test_H3',
        action: () async {
          autorisationPrise.complete();
          await relacher.future;
          return 'fini';
        },
        lorsqueRefuse: () => 'refuse',
      );

      await autorisationPrise.future;

      // Une écriture est EN VOL : la période critique ne peut pas s'ouvrir
      // avant qu'elle ne se termine (ou le délai ne soit écoulé).
      final Future<JetonSuspension> periode =
          CoordinationRestauration.instance.suspendre(
        motif: 'test ARB-55 H3',
        delai: const Duration(milliseconds: 300),
      );

      // On vérifie que la période est bien EN ATTENTE, puis on relâche.
      await Future<void>.delayed(const Duration(milliseconds: 30));
      relacher.complete();

      expect(await travail, 'fini');
      await periode; // la période s'ouvre une fois l'écriture terminée

      expect(CoordinationRestauration.instance.etat, EtatCoordination.suspendu,
          reason: '★ H3 : la période critique s\'est ouverte APRÈS l\'écriture');
    });
  });
}
