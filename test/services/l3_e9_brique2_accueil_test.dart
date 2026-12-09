// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 3 / É9 — BRIQUE 2 : RACCORDEMENT DES CONSOMMATEURS
//  Consommateur n° 1 — ACCUEIL (`home_screen.dart`, Conseil IA du Jour)
// ═══════════════════════════════════════════════════════════════════════════
///
///  CE QUI EST ÉPROUVÉ ICI
///  ──────────────────────
///  Le composant réellement monté par l'Accueil — [LigneDoubleCompacte] — est
///  exercé sur un DÉPÔT SQLITE RÉEL, avec un état T₀ capturé par la CHAÎNE DE
///  PRODUCTION (`RaccordementCycleT0`). Aucune projection n'est fabriquée à la
///  main pour les états disponibles : ce qui s'affiche vient du dépôt.
///
///    C1  les DEUX pronostics sont affichés (IA initiale ET IA + PMU) ;
///    C2  chaque ligne respecte la règle de sélection de l'écran (TOP3) ;
///    C3  les NOMS AUTHENTIQUES de la course sont affichés, jamais inventés ;
///    C4  les auras ne concernent QUE la ligne IA + PMU (§17) ;
///    C5  le verrouillage T−10 est ANNONCÉ par l'affichage compact ;
///    C6  une course sans état T₀ n'affiche AUCUN faux pronostic ;
///    C7  ★ un changement de course n'affiche JAMAIS la projection de la
///        course précédente — la réponse tardive est abandonnée ;
///    C8  ★ deux consommateurs de la MÊME course ne produisent qu'UNE lecture.
///
///  ⚠️ Ce sont des tests de WIDGETS sur VM. Aucun appareil Android n'a été
///     utilisé : rien ici n'est une validation Android réelle.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_core/identifiants.dart'
    show cleCourseIdentite;
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/services/projection_pronostics_pmu.dart'
    show Aura;
import 'package:pronostic_hippique/services/raccordement_cycle_t0.dart';
import 'package:pronostic_hippique/services/source_projections.dart';
import 'package:pronostic_hippique/widgets/ia/aura_cheval.dart';
import 'package:pronostic_hippique/widgets/ia/ligne_double_compacte.dart';

// ═══════════════════════════════════════════════════════════════════════════
//  JEU DE DONNÉES — une seule source temporelle (mécanisme d'É8 réutilisé)
// ═══════════════════════════════════════════════════════════════════════════

final DateTime kInstantDeReference = () {
  final DateTime n = DateTime.now();
  return DateTime(n.year, n.month, n.day, n.hour, n.minute);
}();

final DateTime kDepartCourse =
    kInstantDeReference.add(const Duration(minutes: 25));

String _iso(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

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

ZtCourse _course({
  required DateTime depart,
  required int numCourse,
  required String nom,
}) {
  final String hh = depart.hour.toString().padLeft(2, '0');
  final String mm = depart.minute.toString().padLeft(2, '0');
  return ZtCourse(
    numCourse: numCourse,
    anchor: 'R${kReunion}C$numCourse',
    nom: nom,
    heure: '$hh:$mm',
    distance: '2700',
    prix: '50000',
    type: 'Trot Attelé',
    piste: 'Sable',
    categorie: 'D',
    isQuinte: true,
    pronosticZt: const <int>[1, 2, 3, 4, 5],
    partants: List<ZtPartant>.generate(kNbPartants, (int i) => _p(i + 1)),
    dateStr: _ddmmyyyy(depart),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);

  late Directory racine;
  late DepotSqlite depot;

  /// Monte le composant compact dans un contexte Material minimal.
  /// La réunion authentique qui porte la course : la source résout l'identité
  /// à partir de la date de la RÉUNION et de l'ancre de la course.
  ZtReunion reunionDe(ZtCourse course) => ZtReunion(
        code: 'R$kReunion',
        lieu: 'VINCENNES',
        discipline: 'Trot',
        dateStr: course.dateStr,
        courses: <ZtCourse>[course],
      );

  /// ★ ATTENTE RÉELLE D'UNE OPÉRATION ASYNCHRONE DANS UN TEST DE WIDGET.
  ///
  /// ⚠️ Le corps d'un `testWidgets` s'exécute sous `FakeAsync` : le temps y est
  ///    SIMULÉ et une I/O SQLite réelle n'aboutit JAMAIS. `pumpAndSettle` ne
  ///    peut donc pas attendre la fin d'une lecture SQLite — il se stabilise
  ///    avant, ou tourne jusqu'à expiration.
  ///
  ///    La solution retenue ici est celle qui a déjà servi pour les harnais
  ///    précédents : rendre la main à l'event loop RÉEL avec `runAsync`, puis
  ///    reconstruire l'arbre. On n'attend jamais « un délai fixe » : on attend
  ///    le PRÉDICAT fourni, avec une borne.
  ///
  ///    ⚠️ La production n'est pas modifiée pour satisfaire `FakeAsync` : c'est
  ///       le harnais qui s'adapte au fonctionnement réel.
  Future<void> attendreJusqua(
    WidgetTester tester,
    bool Function() predicat, {
    String quoi = 'la fin de la lecture',
  }) async {
    for (int i = 0; i < 60; i++) {
      if (predicat()) return;
      await tester.runAsync(() => Future<void>.delayed(
            const Duration(milliseconds: 20),
          ));
      await tester.pump();
    }
    if (!predicat()) {
      fail('Délai dépassé en attendant $quoi.');
    }
  }

  Future<void> monter(
    WidgetTester tester,
    ZtCourse course, {
    int nombreAffiche = 3,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: LigneDoubleCompacte(
              course: course,
              reunion: reunionDe(course),
              nombreAffiche: nombreAffiche,
            ),
          ),
        ),
      ),
    );
    //   Le chargement est TERMINÉ quand l'état n'est plus « chargement ».
    //   Sur une course disponible, on attend les pastilles ; sur une course
    //   vide, on attend le message explicatif. Le prédicat couvre les deux.
    await attendreJusqua(
      tester,
      () =>
          find.byType(PastilleNumeroAura).evaluate().isNotEmpty ||
          find.byType(CircularProgressIndicator).evaluate().isEmpty &&
              find.textContaining('référence').evaluate().isNotEmpty ||
          find.textContaining('première capture').evaluate().isNotEmpty ||
          find.textContaining('ALTÉRÉE').evaluate().isNotEmpty,
      quoi: 'la fin du chargement de la projection',
    );
    await tester.pump();
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await IaMemoryService.instance.recharger();
    SourceProjections.instance.invaliderTout();
    SourceProjections.instance.lecturesReelles = 0;
    SourceProjections.instance.servicesDepuisCache = 0;
    SourceProjections.instance.servicePourTest = null;
    await PontElo.instance.fermer();

    racine = Directory.systemTemp.createTempSync('l3_e9_b2_');
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    final bool ok = await PontElo.instance.ouvrir(racineForcee: racine.path);
    expect(ok, isTrue);
    depot = PontElo.instance.depotPourSauvegarde!;

    // ── ÉTAT T₀ de la course n° 4, par la CHAÎNE DE PRODUCTION ────────────
    final ZtCourse c4 = _course(
      depart: kDepartCourse,
      numCourse: kCourse,
      nom: 'PRIX_E9_B2',
    );
    final ResultatRaccordementT0 t0 =
        await RaccordementCycleT0(depot: depot).capturerSiAbsent(
      c4,
      partantsProduits: IaPronosticEngine.analyserCourse(c4),
      instantReference: kInstantDeReference,
    );
    expect(t0.issue, IssueRaccordementT0.captureEcrite, reason: '$t0');
  });

  tearDown(() async {
    SourceProjections.instance.invaliderTout();
    SourceProjections.instance.servicePourTest = null;
    await PontElo.instance.fermer();
    if (racine.existsSync()) racine.deleteSync(recursive: true);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  C1 / C2 — LES DEUX LIGNES, ET LA RÈGLE DE SÉLECTION DE L'ÉCRAN
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets(
      'C1+C2 l\'Accueil affiche les DEUX pronostics, et chaque ligne '
      'respecte la règle TOP3 de cet écran', (WidgetTester tester) async {
    final ZtCourse c = _course(
      depart: kDepartCourse,
      numCourse: kCourse,
      nom: 'PRIX_E9_B2',
    );

    await monter(tester, c, nombreAffiche: 3);

    // ★ Les DEUX pronostics sont nommés distinctement.
    expect(find.text('IA'), findsOneWidget,
        reason: '★ la ligne 1 (IA initiale) doit être affichée');
    expect(find.text('IA+PMU'), findsOneWidget,
        reason: '★ la ligne 2 (IA + PMU) doit être affichée');

    // ★ Chaque ligne porte EXACTEMENT 3 pastilles : c'est la règle de
    //   l'Accueil, et elle n'est pas remplacée par un défaut.
    expect(find.byType(PastilleNumeroAura), findsNWidgets(6),
        reason: '★ 3 pastilles pour la ligne 1 + 3 pour la ligne 2');
  });

  testWidgets(
      'C2bis la règle de sélection suit l\'appelant : TOP5 demande 5 '
      'pastilles par ligne, jamais 3', (WidgetTester tester) async {
    final ZtCourse c = _course(
      depart: kDepartCourse,
      numCourse: kCourse,
      nom: 'PRIX_E9_B2',
    );

    await monter(tester, c, nombreAffiche: 5);

    expect(find.byType(PastilleNumeroAura), findsNWidgets(10),
        reason: '★ 5 + 5 : le composant applique la règle reçue, il n\'en '
            'impose aucune');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  C3 — LES NOMS AUTHENTIQUES
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets(
      'C3 les noms affichés sont ceux de la COURSE, jamais des noms '
      'fabriqués', (WidgetTester tester) async {
    final ZtCourse c = _course(
      depart: kDepartCourse,
      numCourse: kCourse,
      nom: 'PRIX_E9_B2',
    );

    await monter(tester, c, nombreAffiche: 3);

    //   Les noms réellement affichés doivent tous appartenir à la course.
    final Set<String> nomsCourse =
        c.partants.map((ZtPartant p) => p.nom).toSet();
    final Iterable<Text> textes = tester.widgetList<Text>(find.byType(Text));
    final List<String> affiches = textes
        .map((Text t) => t.data ?? '')
        .where((String s) => s.startsWith('CHEVAL_'))
        .toList(growable: false);

    expect(affiches, isNotEmpty,
        reason: '★ au moins un nom authentique doit apparaître');
    for (final String n in affiches) {
      expect(nomsCourse, contains(n),
          reason: '★ « $n » provient de la course, aucun nom inventé');
    }
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  C4 — LES AURAS NE CONCERNENT QUE LA LIGNE IA + PMU (§17)
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets(
      'C4 la ligne IA initiale ne porte AUCUNE aura, la ligne IA + PMU '
      'est seule à en porter', (WidgetTester tester) async {
    final ZtCourse c = _course(
      depart: kDepartCourse,
      numCourse: kCourse,
      nom: 'PRIX_E9_B2',
    );

    await monter(tester, c, nombreAffiche: 3);

    final List<PastilleNumeroAura> pastilles = tester
        .widgetList<PastilleNumeroAura>(find.byType(PastilleNumeroAura))
        .toList(growable: false);
    expect(pastilles, hasLength(6));

    //   Les 3 premières appartiennent à la ligne 1 : aucune aura.
    for (final PastilleNumeroAura p in pastilles.take(3)) {
      expect(p.aura, Aura.aucune,
          reason: '★ §17 : le pronostic IA initial ne porte pas d\'aura');
    }
    //   Les 3 suivantes appartiennent à la ligne 2. Sur un état T₀ sans
    //   actualisation PMU, elles n'en portent pas non plus — c'est un
    //   RÉSULTAT NORMAL (§2.5), et l'affichage ne doit pas l'inventer.
    for (final PastilleNumeroAura p in pastilles.skip(3)) {
      expect(p.aura, Aura.aucune,
          reason: '★ sans état B, aucune aura n\'est fabriquée');
    }
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  C5 — LE VERROU T−10 EST ANNONCÉ
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets(
      'C5 après T−10, l\'affichage compact ANNONCE le verrouillage au lieu '
      'de laisser croire que le pronostic peut encore évoluer',
      (WidgetTester tester) async {
    final ZtCourse c = _course(
      depart: kDepartCourse,
      numCourse: kCourse,
      nom: 'PRIX_E9_B2',
    );

    //   ⚠️ TOUTE I/O SQLITE RÉELLE DOIT PASSER PAR `tester.runAsync`.
    //
    //   Le corps d'un `testWidgets` s'exécute sous `FakeAsync` : le temps y est
    //   simulé et une opération d'entrée/sortie réelle n'aboutit JAMAIS. Sans
    //   `runAsync`, ce test se bloquait indéfiniment — défaut de harnais, pas
    //   défaut de production. `runAsync` rend la main à l'event loop réel.
    await tester.runAsync(() async {
      // Pose du verrou dans la table de PRODUCTION, au format exact du seul
      // INSERT existant (`raccordement_t10.dart`).
      final String cleIdentite = cleCourseIdentite(
        dateCourse: _iso(kDepartCourse),
        reunion: kReunion,
        course: kCourse,
      );
      final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
        'SELECT id FROM c56_pronostic_initial WHERE cle_identite = ?',
        <Object?>[cleIdentite],
      );
      expect(l, hasLength(1));
      final String idPi = l.first['id'] as String;
      final String iso = kInstantDeReference
          .subtract(const Duration(minutes: 10))
          .toUtc()
          .toIso8601String();
      await depot.executerSqlParametre(
        'INSERT INTO c56_verrou '
        '(id, id_pronostic_initial, cible_t10, instant_verrouillage, etat, '
        ' cree_le) VALUES (?, ?, ?, ?, ?, ?)',
        <Object?>[
          'vr_c5_$idPi',
          idPi,
          iso,
          iso,
          'verrouille',
          kInstantDeReference.toUtc().toIso8601String(),
        ],
      );
    });
    SourceProjections.instance.invaliderTout();

    await monter(tester, c, nombreAffiche: 3);

    expect(find.textContaining('verrouillé à T−10'), findsOneWidget,
        reason: '★ §9 : le verrou est ANNONCÉ dans l\'affichage compact');
    expect(find.textContaining('susceptible d\'évoluer'), findsNothing,
        reason: '★ un pronostic verrouillé ne peut pas être présenté comme '
            'encore modifiable');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  C6 — AUCUN FAUX PRONOSTIC SANS ÉTAT T₀
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets(
      'C6 une course sans état T₀ n\'affiche AUCUNE pastille : aucun '
      'classement n\'est fabriqué', (WidgetTester tester) async {
    //   Course d'un AUTRE jour : aucune capture T₀ n'existe pour elle.
    final DateTime autreJour = kDepartCourse.add(const Duration(days: 5));
    final ZtCourse sansT0 = _course(
      depart: autreJour,
      numCourse: 9,
      nom: 'PRIX_SANS_T0',
    );

    await monter(tester, sansT0, nombreAffiche: 3);

    expect(find.byType(PastilleNumeroAura), findsNothing,
        reason: '★ §3 : sans état, AUCUN pronostic n\'est inventé');

    //   ★ CONTRAT DE PRODUCTION RESPECTÉ : le dépôt EST disponible, la
    //     projection est DISPONIBLE mais VIDE. Ce n'est donc PAS
    //     `depotIndisponible` — l'ancienne assertion l'exigeait à tort.
    //     L'écran doit en revanche EXPLIQUER l'absence, et ne jamais la
    //     masquer.
    expect(find.textContaining('première capture'), findsOneWidget,
        reason: '★ l\'état est EXPLIQUÉ, pas masqué');
    expect(find.textContaining('aucune référence'), findsNothing,
        reason: '★ le dépôt N\'EST PAS indisponible : ne pas le prétendre');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  C7 ★ AUCUNE DONNÉE D'UNE AUTRE COURSE APRÈS UN CHANGEMENT
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets(
      'C7 changer de course n\'affiche JAMAIS la projection de la course '
      'précédente : la réponse tardive est abandonnée',
      (WidgetTester tester) async {
    final ZtCourse c4 = _course(
      depart: kDepartCourse,
      numCourse: kCourse,
      nom: 'PRIX_E9_B2',
    );
    final DateTime autreJour = kDepartCourse.add(const Duration(days: 5));
    final ZtCourse c9 = _course(
      depart: autreJour,
      numCourse: 9,
      nom: 'PRIX_SANS_T0',
    );

    //   Montage sur la course 4, SANS laisser la lecture aboutir.
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LigneDoubleCompacte(
              course: c4, reunion: reunionDe(c4), nombreAffiche: 3),
        ),
      ),
    );
    await tester.pump(); // un seul frame : la lecture est encore en vol

    //   Bascule immédiate sur la course 9 (sans état T₀) : les deux
    //   lectures sont alors simultanément en vol.
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LigneDoubleCompacte(
              course: c9, reunion: reunionDe(c9), nombreAffiche: 3),
        ),
      ),
    );
    //   Même attente RÉELLE que dans `monter` : la lecture SQLite de la
    //   course 9 doit avoir abouti avant de juger l'affichage.
    await attendreJusqua(
      tester,
      () => find.textContaining('première capture').evaluate().isNotEmpty,
      quoi: 'la fin du chargement de la course 9',
    );

    // ★ L'affichage doit correspondre à la DERNIÈRE course demandée.
    expect(find.byType(PastilleNumeroAura), findsNothing,
        reason: '★ la course 9 n\'a aucun état T₀ : si des pastilles '
            'apparaissent, c\'est la projection de la course 4 qui a '
            'écrasé l\'état courant');
    expect(find.textContaining('première capture'), findsOneWidget,
        reason: '★ l\'affichage correspond bien à la DERNIÈRE course demandée');
    expect(find.textContaining('verrouillé à T−10'), findsNothing,
        reason:
            '★ le verrou de la course 4 ne doit pas survivre au changement');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  C8 ★ DEUX CONSOMMATEURS DE LA MÊME COURSE : UNE SEULE LECTURE
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets(
      'C8 deux composants montés pour la MÊME course ne provoquent qu\'UNE '
      'lecture réelle : le classement est partagé',
      (WidgetTester tester) async {
    final ZtCourse c = _course(
      depart: kDepartCourse,
      numCourse: kCourse,
      nom: 'PRIX_E9_B2',
    );
    final ZtReunion r = reunionDe(c);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: <Widget>[
                //   Deux consommateurs distincts, MÊME course, règles
                //   différentes : c'est le cas réel Accueil + Programme.
                LigneDoubleCompacte(course: c, reunion: r, nombreAffiche: 3),
                LigneDoubleCompacte(course: c, reunion: r, nombreAffiche: 5),
              ],
            ),
          ),
        ),
      ),
    );
    //   Attente RÉELLE : les deux lectures doivent avoir abouti (elles sont
    //   mutualisées, donc une seule lecture réelle alimente les deux).
    await attendreJusqua(
      tester,
      () => find.byType(PastilleNumeroAura).evaluate().length == 16,
      quoi: "l'affichage des deux consommateurs",
    );

    expect(SourceProjections.instance.lecturesReelles, 1,
        reason: '★ §3 : le classement complet est PARTAGÉ entre les deux '
            'consommateurs — une seule lecture SQLite');
    expect(SourceProjections.instance.tailleCache, 1,
        reason: '★ une seule entrée pour une seule course');

    //   Et chacun conserve SA règle : 3 + 3 puis 5 + 5.
    expect(find.byType(PastilleNumeroAura), findsNWidgets(16),
        reason: '★ (3+3) + (5+5) : chaque consommateur garde sa règle');
  });
}
