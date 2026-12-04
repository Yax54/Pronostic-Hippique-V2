// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 — É1-B : LE CHEMIN C RÉEL ET SA COUVERTURE HISTORIQUE
//
//  CE QUE CE FICHIER DÉMONTRE, ET RIEN DE PLUS.
//
//  Les fichiers précédents prouvaient `raccordementHistoriqueSurPreuves` — une
//  FONCTION — en l'appelant directement. Ils ne prouvaient donc rien sur
//  `_rapprocherHistoriqueE1B`, l'ORCHESTRATION qui décide QUEL lot examiner,
//  quand reprendre, et où en est la progression.
//
//  Or c'est précisément l'orchestration qui portait le défaut signalé : elle
//  examinait TOUJOURS [aujourd'hui-90j, aujourd'hui], rendant structurellement
//  inatteignable tout pronostic de plus de 90 jours.
//
//  Ce fichier-ci exécute la VRAIE méthode, par son point d'entrée de test, et
//  démontre :
//    • la couverture de proche en proche jusqu'à un pronostic de 200 jours ;
//    • l'absence de journée oubliée entre deux lots ;
//    • l'absence de blocage permanent, la reprise après erreur, la reprise
//      après interruption ;
//    • la fenêtre d'une heure, à l'exécution (et non par lecture de code) ;
//    • la persistance de la progression après redémarrage ;
//    • l'impossibilité pour une génération antérieure de réécrire après reset.
//
//  ⚠️ AUCUNE assertion n'est empruntée à un autre fichier, aucun fichier de
//     test n'en importe un autre dans ce dépôt.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_core/depot.dart';
import 'package:pronostic_hippique/services/chaine_financiere_officielle.dart';
import 'package:pronostic_hippique/services/gain_calculator.dart' show RapportPmu;
import 'package:pronostic_hippique/services/resultat_officiel_repository.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

// ───────────────────────────────────────────────────────────────────────────
//  JEU DE DONNÉES
// ───────────────────────────────────────────────────────────────────────────

String contenuPronostic({
  required String dateCourse,
  required int reunion,
  required int course,
}) =>
    jsonEncode(<String, Object?>{
      'version': 1,
      'auteur': 'DATAHIPPIQUE',
      'plateforme': 'API_PMU',
      'source': 'datahippique',
      'auteurRevendique': 'DATAHIPPIQUE',
      'classement': <int>[3, 1, 7, 2, 5],
      'publieLe': null,
      'acquisLe': '2026-11-28T09:00:00.000Z',
      'heureDepart': '2026-11-28T13:47:00.000Z',
      'preuveTemporelle': 'acquisition_avant_depart',
      'utilisableAvantCourse': true,
      'discipline': 'ATTELE',
      'hippodrome': 'VINCENNES',
      'reunion': reunion,
      'course': course,
      'dateCourse': dateCourse,
    });

RapportPmu rapportTest() => RapportPmu(
      typePari: 'E_TIERCE',
      combinaison: '3-1-7',
      dividende: 42.0,
      estOrdre: true,
      libelleOfficiel: 'e-Tiercé Ordre',
      codePariOfficiel: 'E_TIERCE',
      rangCombinaisonPayable: 1,
      miseBaseCentimes: 100,
    );


/// Écrit une preuve officielle DÉFINITIVE pour une course, dans le référentiel
/// réel de production. Aucun accès réseau, aucune simulation du dépôt.
Future<void> ecrirePreuveOfficielle({
  required String dateIso,
  required int reunion,
  required int course,
}) async {
  final identite = IdentiteCoursePmu.construire(
    date: DateTime.parse(dateIso),
    numReunion: reunion,
    numCourse: course,
  )!;
  await ResultatOfficielRepository.instance.enregistrer(
    entree: EntreeResultatOfficiel(
      identite: identite,
      arriveeGroupes: <List<int>>[
        <int>[3, 1, 7],
        <int>[2, 5],
      ],
      arriveeDefinitive: true,
      rapports: <RapportPmu>[rapportTest()],
      dateRecuperation: DateTime(2026, 6, 15, 12),
    ),
  );
}

/// `AAAA-MM-JJ` d'un décalage en jours par rapport à une base FOURNIE.
///
/// ★ DÉFAUT CORRIGÉ DANS MES PROPRES TESTS, ET LA LEÇON QU'IL PORTE.
///
///   La première version de ce fichier calculait les dates depuis
///   `DateTime.now()` RÉEL, alors que le chemin C était piloté par une horloge
///   injectée valant le 15/06/2026. Résultat mesuré : les lots étaient
///   examinés sur une AUTRE période que celle où les pronostics avaient été
///   écrits, et cinq tests échouaient en accusant le code de production d'un
///   défaut qui n'existait pas.
///
///   La base est donc désormais un PARAMÈTRE OBLIGATOIRE : un test ne peut plus
///   mélanger deux bases de temps par inadvertance.
String dateIsoDepuis(DateTime base, int joursDeRecul) {
  final j = DateTime(base.year, base.month, base.day)
      .subtract(Duration(days: joursDeRecul));
  return '${j.year.toString().padLeft(4, '0')}-'
      '${j.month.toString().padLeft(2, '0')}-'
      '${j.day.toString().padLeft(2, '0')}';
}

/// Lit `resultat_officiel` en SQL brut : la lecture ne peut pas mentir.
Future<String?> resultatEnBase(DepotSqlite depot, String empreinte) async {
  final lignes = await depot.requeteBrute(
    "SELECT resultat_officiel FROM pronostics WHERE empreinte = "
    "'${empreinte.replaceAll("'", "''")}'",
  );
  if (lignes.isEmpty) return null;
  final v = lignes.first['resultat_officiel'];
  return v is String ? v : null;
}

Future<String?> curseur(DepotSqlite depot) =>
    depot.lireMeta(ZoneTurfService.cleMetaCurseurE1BPourTest);

Future<String?> etatDurable(DepotSqlite depot) =>
    depot.lireMeta(ZoneTurfService.cleMetaEtatRapprochementE1BPourTest);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dossier;
  late DepotSqlite depot;

  /// Horloge contrôlée du seul chemin C.
  ///
  /// ⚠️ Elle n'existe QUE pour l'orchestration du rapprochement. Aucun autre
  ///    mécanisme temporel du programme n'est touché.
  late DateTime maintenant;

  /// Date relative à l'HORLOGE INJECTÉE — jamais à l'horloge réelle.
  String dateIso(int joursDeRecul) => dateIsoDepuis(maintenant, joursDeRecul);

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    ResultatOfficielRepository.instance.oublierChargementPourTest();
    await ResultatOfficielRepository.instance.charger();
    ZoneTurfService.viderCachePourResetComplet();

    dossier = await Directory.systemTemp.createTemp('c56_e1b_c_');
    depot = DepotSqlite(
      chemin: '${dossier.path}/pronostic.db',
      fabrique: databaseFactoryFfi,
    );
    await depot.ouvrir();

    maintenant = DateTime(2026, 6, 15, 12, 0);
    // ★ INJECTION : le dépôt de test, et l'horloge de test. Le code métier
    //   exécuté reste, lui, celui du programme.
    ZoneTurfService.configurerDependancesRapprochementE1B(
      fournisseurDepot: () async => depot,
      horloge: () => maintenant,
    );
  });

  tearDown(() async {
    // Rétablit le comportement de production : `PontElo` et `DateTime.now`.
    ZoneTurfService.configurerDependancesRapprochementE1B(
      fournisseurDepot: null,
      horloge: null,
    );
    await depot.fermer();
    if (await dossier.exists()) await dossier.delete(recursive: true);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  GROUPE P — LE FOND DU STOCK, LU DANS LA BASE
  // ═══════════════════════════════════════════════════════════════════════

  group('P. plusAncienneDatePronostic — lecture seule du fond réel', () {
    test('P1. base VIDE ⇒ null, et aucune exception', () async {
      expect(await depot.plusAncienneDatePronostic(), isNull,
          reason: 'MIN() sur zéro ligne rend NULL : ce n\'est pas une erreur');
    });

    test('P2. une seule ligne ⇒ sa date', () async {
      await depot.insererPronostic(
        empreinte: 'p-p2',
        contenu: contenuPronostic(
            dateCourse: '2025-03-04', reunion: 1, course: 1),
        dateCourse: '2025-03-04',
      );
      expect(await depot.plusAncienneDatePronostic(), '2025-03-04');
    });

    test('P3. plusieurs lignes ⇒ la PLUS ANCIENNE, et non la première '
        'insérée', () async {
      // Ordre d'insertion volontairement inverse de l'ordre chronologique :
      // une implémentation qui rendrait « la première ligne » serait démasquée.
      for (final d in <String>[
        '2026-01-10',
        '2024-07-22',
        '2025-11-30',
        '2023-02-01',
      ]) {
        await depot.insererPronostic(
          empreinte: 'p-p3-$d',
          contenu: contenuPronostic(dateCourse: d, reunion: 1, course: 1),
          dateCourse: d,
        );
      }
      expect(await depot.plusAncienneDatePronostic(), '2023-02-01',
          reason: '★ le fond réel est 2023-02-01, pas la première écriture');
    });

    test('P4. date ABSENTE (NULL) : ignorée, jamais inventée', () async {
      await depot.insererPronostic(
        empreinte: 'p-p4-sans-date',
        contenu: contenuPronostic(
            dateCourse: '2026-01-01', reunion: 1, course: 1),
        // `dateCourse` omis ⇒ colonne NULL.
      );
      await depot.insererPronostic(
        empreinte: 'p-p4-avec-date',
        contenu: contenuPronostic(
            dateCourse: '2025-05-05', reunion: 1, course: 2),
        dateCourse: '2025-05-05',
      );
      expect(await depot.plusAncienneDatePronostic(), '2025-05-05',
          reason: 'une ligne sans date n\'est pas une date');
    });

    test('P5. date INVALIDE (forme non AAAA-MM-JJ) : ignorée, jamais '
        'convertie', () async {
      // `2026-1-5` trierait APRÈS `2026-12-01` en lexicographique : la
      // retenir comme « plus ancienne » serait faux. Elle est donc écartée.
      await depot.insererPronostic(
        empreinte: 'p-p5-invalide',
        contenu: contenuPronostic(
            dateCourse: '2026-1-5', reunion: 1, course: 1),
        dateCourse: '2026-1-5',
      );
      await depot.insererPronostic(
        empreinte: 'p-p5-valide',
        contenu: contenuPronostic(
            dateCourse: '2026-12-01', reunion: 1, course: 2),
        dateCourse: '2026-12-01',
      );
      expect(await depot.plusAncienneDatePronostic(), '2026-12-01',
          reason: '★ une forme invalide ne doit pas devenir le fond du stock');
    });

    test('P5bis. ★ FORME CONFORME MAIS DATE IMPOSSIBLE (`2026-02-31`) : '
        'écartée — c\'est la distinction que P5 ne faisait pas', () async {
      // ★ CE QUE CE TEST AJOUTE, ET POURQUOI IL EST NÉCESSAIRE.
      //
      //   P5 prouve seulement qu'une forme NON conforme (`2026-1-5`) est
      //   écartée. Il ne dit RIEN du cas plus subtil d'une valeur qui respecte
      //   `AAAA-MM-JJ` À LA LETTRE — donc dont la comparaison lexicographique
      //   EST chronologique — mais qui ne désigne aucun jour existant.
      //
      //   Une telle valeur n'est pas un problème de tri, c'est un problème de
      //   BORNE : elle deviendrait le « fond du stock », et le curseur
      //   calculerait sa fenêtre de fin sur une date impossible.
      //
      //   ⚠️ MESURE QUI REND CE TEST DISCRIMINANT : `DateTime.tryParse` ne
      //      rejette pas `2026-02-31`, il la NORMALISE en `2026-03-03`. Un
      //      contrôle de nullité seul la laisserait donc passer.
      await depot.insererPronostic(
        empreinte: 'p-p5b-impossible',
        contenu: contenuPronostic(
            dateCourse: '2026-02-31', reunion: 1, course: 1),
        dateCourse: '2026-02-31',
      );
      await depot.insererPronostic(
        empreinte: 'p-p5b-reelle',
        contenu: contenuPronostic(
            dateCourse: '2026-06-15', reunion: 1, course: 2),
        dateCourse: '2026-06-15',
      );
      expect(await depot.plusAncienneDatePronostic(), '2026-06-15',
          reason: '★ une date IMPOSSIBLE mais bien formée ne doit pas devenir '
              'le fond du stock : 2026-02-31 est le minimum lexicographique, '
              'mais elle ne désigne aucun jour');

      // Contrôle de sensibilité : la même méthode, privée de la seule ligne
      // impossible, rend bien la date réelle — donc c'est bien `2026-02-31`
      // qui était le problème, et non la méthode qui refuse tout.
      await depot.requeteBrute(
          "DELETE FROM pronostics WHERE empreinte = 'p-p5b-impossible'");
      expect(await depot.plusAncienneDatePronostic(), '2026-06-15');
    });

    test('P5ter. les dates IMPOSSIBLES sous toutes leurs formes sont '
        'écartées, les réelles conservées', () async {
      // Plusieurs formes, pour ne pas dépendre d'un seul cas : jour trop
      // grand pour le mois, mois hors bornes, 29 février d'une année non
      // bissextile, et son témoin RÉEL (2024 est bissextile).
      const impossibles = <String>[
        '2026-02-30',
        '2026-04-31',
        '2026-13-01',
        '2026-00-10',
        '2026-02-29', // 2026 n'est pas bissextile
      ];
      var i = 0;
      for (final d in impossibles) {
        await depot.insererPronostic(
          empreinte: 'p-p5t-impossible-${i++}',
          contenu: contenuPronostic(dateCourse: d, reunion: 1, course: 1),
          dateCourse: d,
        );
      }
      await depot.insererPronostic(
        empreinte: 'p-p5t-bissextile',
        contenu: contenuPronostic(
            dateCourse: '2024-02-29', reunion: 1, course: 2),
        dateCourse: '2024-02-29',
      );
      // `2024-02-29` EST le minimum chronologique réel : c'est donc elle qui
      // doit sortir, et elle seule.
      expect(await depot.plusAncienneDatePronostic(), '2024-02-29',
          reason: '★ aucune des cinq dates impossibles ne doit sortir ; '
              'le 29 février 2024, lui, est réel');
    });

    test('P6. ERREUR DE LECTURE ⇒ exception qui REMONTE, jamais assimilée '
        'à une base vide', () async {
      await depot.fermer();
      await expectLater(
        depot.plusAncienneDatePronostic(),
        throwsA(isA<StateError>()),
        reason: '★ « lecture impossible » ≠ « aucune ligne ». Les confondre '
            'ferait croire au chemin C qu\'il a atteint le fond du stock, et '
            'arrêterait définitivement la couverture historique.',
      );
      // On rouvre pour que le tearDown dispose d'un dépôt valide.
      await depot.ouvrir();
    });

    test('P7. DÉPÔT INDISPONIBLE (non ouvert) : le chemin C ne fait rien et '
        'n\'écrit RIEN', () async {
      await depot.fermer();
      await ZoneTurfService.executerRapprochementHistoriqueE1BPourTest();
      // Le dépôt est fermé : on ne peut plus le lire. C'est la PREUVE que rien
      // n'a levé et que l'appel a été absorbé.
      await depot.ouvrir();
      expect(await etatDurable(depot), isNull,
          reason: 'aucun état ne doit être écrit quand le dépôt manque');
      expect(await curseur(depot), isNull,
          reason: 'le curseur ne doit pas exister sans dépôt');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  GROUPE Q — COUVERTURE PROGRESSIVE JUSQU'AU FOND RÉEL (§1 et §3)
  // ═══════════════════════════════════════════════════════════════════════

  group('Q. Couverture historique progressive par lots de 90 jours', () {
    test('Q1. ★ un pronostic de 200 JOURS est rattaché par le VRAI chemin C, '
        'après plusieurs lots — jamais atteignable avant la correction',
        () async {
      // ── MISE EN PLACE ─────────────────────────────────────────────────
      // Le pronostic ancien : 200 jours de recul.
      final dateAncienne = dateIso(200);
      await depot.insererPronostic(
        empreinte: 'p-q1-ancien',
        contenu: contenuPronostic(
            dateCourse: dateAncienne, reunion: 1, course: 1),
        dateCourse: dateAncienne,
      );
      // Preuve officielle pour cette course, déposée dans le référentiel.
      await ecrirePreuveOfficielle(
        dateIso: dateAncienne,
        reunion: 1,
        course: 1,
      );
      expect(await resultatEnBase(depot, 'p-q1-ancien'), isNull,
          reason: 'précondition : rien n\'est encore rattaché');

      // ── LOT 1 — le plus récent ────────────────────────────────────────
      await ZoneTurfService.executerRapprochementHistoriqueE1BPourTest();
      expect(await resultatEnBase(depot, 'p-q1-ancien'), isNull,
          reason: 'le premier lot ne couvre que les 90 jours récents');
      expect(await curseur(depot), '90',
          reason: '★ la progression doit être EFFECTIVE après un succès');

      // ── LOT 2 ─────────────────────────────────────────────────────────
      maintenant = maintenant.add(const Duration(hours: 2));
      await ZoneTurfService.executerRapprochementHistoriqueE1BPourTest();
      expect(await resultatEnBase(depot, 'p-q1-ancien'), isNull,
          reason: '180 jours ne suffisent pas encore pour un pronostic de 200');
      expect(await curseur(depot), '180');

      // ── LOT 3 — atteint enfin la profondeur 200 ────────────────────────
      maintenant = maintenant.add(const Duration(hours: 2));
      await ZoneTurfService.executerRapprochementHistoriqueE1BPourTest();

      expect(await resultatEnBase(depot, 'p-q1-ancien'), '3,1,7-2,5',
          reason: '★ LE CŒUR DU §1 : un pronostic de 200 jours, encore présent '
              'en base et associé à un résultat officiel démontré, DOIT être '
              'rattaché. Une fenêtre figée aux 90 derniers jours le rendait '
              'structurellement inatteignable.');

      // ── Le cycle a repris au présent : la couverture est CYCLIQUE ─────
      expect(await curseur(depot), '0',
          reason: 'le fond réel est atteint : le cycle repart du présent pour '
              'consommer les preuves arrivées depuis');
    });

    test('Q2. ★ aucune journée oubliée entre deux lots consécutifs', () async {
      // Un pronostic sur CHAQUE jour de bordure : si une journée tombait entre
      // deux fenêtres, sa ligne ne serait jamais examinée et resterait NULL.
      //
      // Les dates choisies encadrent exactement les bornes :
      //   lot 1 : [J-89 .. J]        lot 2 : [J-179 .. J-90]
      //   lot 3 : [J-269 .. J-180]
      final joursCles = <int>[0, 89, 90, 179, 180, 269];
      for (final j in joursCles) {
        final d = dateIso(j);
        await depot.insererPronostic(
          empreinte: 'p-q2-$j',
          contenu: contenuPronostic(dateCourse: d, reunion: 1, course: 1),
          dateCourse: d,
        );
        await ecrirePreuveOfficielle(
        dateIso: d,
        reunion: 1,
        course: 1,
      );
      }

      for (var lot = 0; lot < 4; lot++) {
        await ZoneTurfService.executerRapprochementHistoriqueE1BPourTest();
        maintenant = maintenant.add(const Duration(hours: 2));
      }

      final restants = <int>[];
      for (final j in joursCles) {
        if (await resultatEnBase(depot, 'p-q2-$j') == null) restants.add(j);
      }
      expect(restants, isEmpty,
          reason: '★ AUCUNE journée de bordure ne doit être sautée entre deux '
              'fenêtres. Jours non examinés : $restants');
    });

    test('Q3. ★ la profondeur atteinte n\'est PAS un plafond : un pronostic '
        'plus ancien importé plus tard allonge la couverture', () async {
      // Un premier pronostic à 100 jours : atteint au lot 2.
      final d100 = dateIso(100);
      await depot.insererPronostic(
        empreinte: 'p-q3-100',
        contenu: contenuPronostic(dateCourse: d100, reunion: 1, course: 1),
        dateCourse: d100,
      );
      await ecrirePreuveOfficielle(
        dateIso: d100,
        reunion: 1,
        course: 1,
      );

      // Deux passages : le fond (100 j) est atteint, le cycle repart à 0.
      await ZoneTurfService.executerRapprochementHistoriqueE1BPourTest();
      maintenant = maintenant.add(const Duration(hours: 2));
      await ZoneTurfService.executerRapprochementHistoriqueE1BPourTest();
      expect(await resultatEnBase(depot, 'p-q3-100'), isNotNull);

      // ★ IMPORTATION TARDIVE d'un pronostic bien plus ancien (350 jours).
      final d350 = dateIso(350);
      await depot.insererPronostic(
        empreinte: 'p-q3-350',
        contenu: contenuPronostic(dateCourse: d350, reunion: 1, course: 2),
        dateCourse: d350,
      );
      await ecrirePreuveOfficielle(
        dateIso: d350,
        reunion: 1,
        course: 2,
      );

      // Le fond est RELU à chaque passage : la couverture doit donc s'allonger
      // jusqu'à 350 jours, et non s'arrêter aux 100 jours déjà connus.
      for (var i = 0; i < 5; i++) {
        maintenant = maintenant.add(const Duration(hours: 2));
        await ZoneTurfService.executerRapprochementHistoriqueE1BPourTest();
      }

      expect(await resultatEnBase(depot, 'p-q3-350'), isNotNull,
          reason: '★ un pronostic importé après coup doit rester atteignable : '
              'le fond du stock est relu, jamais mémorisé une fois pour toutes');
    });

    test('Q4. absence de balayage intégral : UN lot examine au plus 90 jours',
        () async {
      // 200 pronostics répartis sur 200 jours consécutifs.
      for (var j = 0; j < 200; j++) {
        final d = dateIso(j);
        await depot.insererPronostic(
          empreinte: 'p-q4-$j',
          contenu: contenuPronostic(dateCourse: d, reunion: 1, course: 1),
          dateCourse: d,
        );
      }

      await ZoneTurfService.executerRapprochementHistoriqueE1BPourTest();
      // `dernierRapprochementExaminees` compte les COURSES distinctes vues dans
      // le lot, pas les jours. Un lot de 90 jours contient 90 cours distinctes.
      expect(ZoneTurfService.dernierRapprochementExaminees, 90,
          reason: '★ un passage coûte UN lot, jamais l\'intégralité du stock');
      expect(await curseur(depot), '90');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  GROUPE R — LA FENÊTRE D'UNE HEURE, À L'EXÉCUTION (§9)
  // ═══════════════════════════════════════════════════════════════════════

  group('R. Fenêtre d\'une heure — exécution réelle, plus seulement structurelle',
      () {
    /// Prépare un stock de profondeur CONNUE.
    ///
    /// ★ POURQUOI DEUX LIGNES, ET PAS UNE — DÉFAUT DE MON TEST, CORRIGÉ.
    ///
    ///   Avec une seule ligne à 10 jours, le lot suivant (`J-180 … J-91`)
    ///   commencerait DÉJÀ avant le fond réel (`J-10`) : il n'examinerait
    ///   aucune journée supplémentaire, et le curseur repartait donc
    ///   légitimement à `0`. Mes assertions attendaient `90` : elles
    ///   décrivaient une progression que la base ne justifiait pas.
    ///
    ///   Deux lignes rendent le cas non ambigu :
    ///     • une ligne à 5 jours  → elle est RATTACHÉE au premier lot, ce qui
    ///       prouve que le lot a réellement travaillé ;
    ///     • une ligne à 400 jours → elle fixe le FOND, donc la profondeur à
    ///       couvrir, et rend la progression du curseur nécessaire.
    Future<void> preparerUneCourse() async {
      for (final recul in <int>[5, 400]) {
        final d = dateIso(recul);
        await depot.insererPronostic(
          empreinte: 'p-r-$recul',
          contenu: contenuPronostic(dateCourse: d, reunion: 1, course: 1),
          dateCourse: d,
        );
        await ecrirePreuveOfficielle(
          dateIso: d,
          reunion: 1,
          course: 1,
        );
      }
    }

    test('R1. ★ un rapprochement RÉUSSI marque l\'état et pose l\'horodatage',
        () async {
      await preparerUneCourse();
      await ZoneTurfService.executerRapprochementHistoriqueE1BPourTest();

      expect(await etatDurable(depot), 'termine');
      expect(
        await depot.lireMeta(
            ZoneTurfService.cleMetaHorodatageRapprochementE1BPourTest),
        isNotNull,
        reason: 'sans horodatage, la fenêtre d\'une heure ne pourrait pas '
            'être calculée',
      );
    });

    test('R2. ★ un second déclenchement DANS l\'heure ne retraite RIEN',
        () async {
      await preparerUneCourse();
      await ZoneTurfService.executerRapprochementHistoriqueE1BPourTest();
      final curseurApres1 = await curseur(depot);

      // 30 minutes plus tard : à l'intérieur de la fenêtre.
      maintenant = maintenant.add(const Duration(minutes: 30));
      ZoneTurfService.dernierRapprochementMarquees = -1; // sentinelle
      await ZoneTurfService.executerRapprochementHistoriqueE1BPourTest();

      expect(await curseur(depot), curseurApres1,
          reason: '★ aucun lot supplémentaire ne doit être consommé');
      expect(ZoneTurfService.dernierRapprochementMarquees, -1,
          reason: '★ le compteur n\'a PAS été réécrit : le traitement '
              'historique n\'a pas eu lieu du tout');
    });

    test('R3. ★ après EXPIRATION de la fenêtre, le passage est de nouveau '
        'autorisé', () async {
      await preparerUneCourse();
      await ZoneTurfService.executerRapprochementHistoriqueE1BPourTest();
      expect(await curseur(depot), '90');

      // 61 minutes plus tard : hors fenêtre.
      maintenant = maintenant.add(const Duration(minutes: 61));
      await ZoneTurfService.executerRapprochementHistoriqueE1BPourTest();

      expect(await curseur(depot), '180',
          reason: '★ la fenêtre est BORNÉE : elle ne bloque jamais '
              'définitivement la progression');
    });

    test('R4. ★ la fenêtre ne s\'applique JAMAIS à un passage en erreur : un '
        'échec autorise une reprise immédiate', () async {
      await preparerUneCourse();
      await ZoneTurfService.executerRapprochementHistoriqueE1BPourTest();
      final curseurApresSucces = await curseur(depot);

      // ★ DÉFAUT DE MON TEST, CORRIGÉ APRÈS MESURE.
      //
      //   Fermer le dépôt ne peut PAS produire un état « interrompu » : quand
      //   `lireMeta` échoue, le `finally` échoue lui aussi en tentant d'écrire
      //   l'état, et rien n'est écrit du tout. L'état reste donc celui du
      //   succès précédent (`termine`) — ce qui est correct : un dépôt
      //   totalement indisponible laisse la base dans son dernier état connu.
      //
      //   Le cas réellement dangereux est celui où le LOT est examiné mais où
      //   la décision finale échoue. On le provoque par un décorateur qui
      //   rend un rapport en erreur : le lot a bien été lu, mais il n'est pas
      //   concluant.
      final enErreur = _DepotLotEnErreur(depot);
      ZoneTurfService.configurerDependancesRapprochementE1B(
        fournisseurDepot: () async => enErreur,
        horloge: () => maintenant,
      );
      maintenant = maintenant.add(const Duration(hours: 2));
      await ZoneTurfService.executerRapprochementHistoriqueE1BPourTest();

      expect(await etatDurable(depot), 'interrompu',
          reason: '★ un échec doit être DÉCLARÉ, jamais présenté comme réussi');
      expect(await curseur(depot), curseurApresSucces,
          reason: '★ le curseur ne doit PAS avancer sur un lot non concluant : '
              'les jours du lot n\'ont pas été examinés');
    });

    test('R5. ★ après un échec, la reprise se fait SANS attendre une heure',
        () async {
      await preparerUneCourse();
      // Échec sur un lot réellement examiné.
      ZoneTurfService.configurerDependancesRapprochementE1B(
        fournisseurDepot: () async => _DepotLotEnErreur(depot),
        horloge: () => maintenant,
      );
      await ZoneTurfService.executerRapprochementHistoriqueE1BPourTest();
      expect(await etatDurable(depot), 'interrompu');

      // MOINS d'une heure plus tard, la reprise doit avoir lieu : l'état
      // « interrompu » ne porte aucun horodatage de succès.
      ZoneTurfService.configurerDependancesRapprochementE1B(
        fournisseurDepot: () async => depot,
        horloge: () => maintenant,
      );
      maintenant = maintenant.add(const Duration(minutes: 1));
      await ZoneTurfService.executerRapprochementHistoriqueE1BPourTest();

      expect(await etatDurable(depot), 'termine',
          reason: '★ un échec ne doit pas repousser la reprise d\'une heure');
      expect(await curseur(depot), '90');
    });

    test('R6. ★ reprise après redémarrage : la progression survit au processus',
        () async {
      await preparerUneCourse();
      await ZoneTurfService.executerRapprochementHistoriqueE1BPourTest();
      expect(await curseur(depot), '90');

      // ── REDÉMARRAGE : tout l'état MÉMOIRE est perdu, la base survit ────
        await depot.fermer();
      depot = DepotSqlite(
        chemin: '${dossier.path}/pronostic.db',
        fabrique: databaseFactoryFfi,
      );
      await depot.ouvrir();
      ZoneTurfService.configurerDependancesRapprochementE1B(
        fournisseurDepot: () async => depot,
        horloge: () => maintenant,
      );

      expect(await curseur(depot), '90',
          reason: 'la progression est DURABLE, pas seulement en mémoire');

      // Hors fenêtre : le lot suivant doit être le 3e, pas le 1er.
      maintenant = maintenant.add(const Duration(hours: 2));
      await ZoneTurfService.executerRapprochementHistoriqueE1BPourTest();
      expect(await curseur(depot), '180',
          reason: '★ après redémarrage, la progression REPREND au lieu de '
              'recommencer : aucune tranche n\'est rejouée inutilement');
    });

    test('R7. ★ un état « enCours » laissé par une exécution interrompue est '
        'REPRENABLE sans attendre', () async {
      await preparerUneCourse();
      await depot.ecrireMeta(
          ZoneTurfService.cleMetaEtatRapprochementE1BPourTest, 'enCours');

      await ZoneTurfService.executerRapprochementHistoriqueE1BPourTest();

      expect(await etatDurable(depot), 'termine',
          reason: '★ « enCours » signifie « interrompu », jamais « bloqué »');
      expect(await curseur(depot), '90');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  GROUPE S — RESET, CONCURRENCE, ET GÉNÉRATION (§10)
  // ═══════════════════════════════════════════════════════════════════════

  group('S. Reset, concurrence et génération', () {
    test('S1. ★ un reset pendant le rapprochement interdit l\'écriture '
        '« termine »', () async {
      final d = dateIso(10);
      await depot.insererPronostic(
        empreinte: 'p-s1',
        contenu: contenuPronostic(dateCourse: d, reunion: 1, course: 1),
        dateCourse: d,
      );
      await ecrirePreuveOfficielle(
        dateIso: d,
        reunion: 1,
        course: 1,
      );

      // On lance le rapprochement et on provoque un reset PENDANT son
      // exécution, depuis une microtâche concurrente.
      final futur = ZoneTurfService.executerRapprochementHistoriqueE1BPourTest();
      await Future<void>.delayed(Duration.zero);
      ZoneTurfService.viderCachePourResetComplet();
      await futur;

      expect(await etatDurable(depot), isNot('termine'),
          reason: '★ un résultat produit par une génération abolie ne doit '
              'JAMAIS être présenté comme un succès');
    });

    test('S2. ★ deux exécutions simultanées : une seule travailler, aucun '
        'doublon d\'écriture', () async {
      // Deux lignes : la profonde, à 400 jours, fixe le FOND et rend la
      // progression du curseur nécessaire. Sans elle, le premier lot
      // atteindrait déjà le fond et le curseur repartirait à `0` — ce qui
      // rendrait l'assertion « 90 » indémontrable au lieu de fausse.
      for (final recul in <int>[10, 400]) {
        final d = dateIso(recul);
        await depot.insererPronostic(
          empreinte: 'p-s2-$recul',
          contenu: contenuPronostic(dateCourse: d, reunion: 1, course: 1),
          dateCourse: d,
        );
        await ecrirePreuveOfficielle(
          dateIso: d,
          reunion: 1,
          course: 1,
        );
      }

      await Future.wait(<Future<void>>[
        ZoneTurfService.executerRapprochementHistoriqueE1BPourTest(),
        ZoneTurfService.executerRapprochementHistoriqueE1BPourTest(),
        ZoneTurfService.executerRapprochementHistoriqueE1BPourTest(),
      ]);

      // Une seule exécution a réellement progressé : le curseur vaut 90, pas
      // 270. Un doublon l'aurait fait avancer de plusieurs lots.
      expect(await curseur(depot), '90',
          reason: '★ la garde de réentrance empêche deux avancements '
              'concurrents du même curseur');
      expect(await resultatEnBase(depot, 'p-s2-10'), '3,1,7-2,5');
      // Chaque lignE existe UNE seule fois : trois exécutions concurrentes ne
      // doivent pas produire de doublon.
      for (final recul in <int>[10, 400]) {
        final nb = await depot.requeteBrute(
          "SELECT COUNT(*) AS n FROM pronostics WHERE empreinte = 'p-s2-$recul'",
        );
        expect(nb.first['n'], 1,
            reason: 'aucune ligne dupliquée pour le recul $recul');
      }
    });

    test('S3. ★ une erreur de lecture du fond n\'avance PAS le curseur',
        () async {
      final d = dateIso(10);
      await depot.insererPronostic(
        empreinte: 'p-s3',
        contenu: contenuPronostic(dateCourse: d, reunion: 1, course: 1),
        dateCourse: d,
      );
      await ecrirePreuveOfficielle(
        dateIso: d,
        reunion: 1,
        course: 1,
      );

      // Un décorateur qui réussit les lectures du lot mais ÉCHOUE sur la
      // lecture du fond : c'est exactement le cas dangereux, car le lot a été
      // examiné. Sans précaution, le curseur avancerait sur une information
      // manquante.
      final defaillant = _DepotSansLectureDeFond(depot);
      ZoneTurfService.configurerDependancesRapprochementE1B(
        fournisseurDepot: () async => defaillant,
        horloge: () => maintenant,
      );

      await ZoneTurfService.executerRapprochementHistoriqueE1BPourTest();

      expect(await curseur(depot), isNull,
          reason: '★ avancer sans savoir où est le fond reviendrait à parier '
              'sur la profondeur du stock : on ne déplace rien');
      expect(await etatDurable(depot), 'interrompu',
          reason: 'l\'échec doit être déclaré, jamais présenté comme un succès');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  GROUPE W — LE FOND INDÉTERMINABLE : « LE DOUTE CONSERVE »
  //
  //  ★ DÉFAUT RÉEL REPRODUIT, PUIS CORRIGÉ — MESURÉ.
  //
  //    Une base dont AUCUNE date n'est exploitable (formes non conformes, ou
  //    dates impossibles au calendrier mais bien formées : `2026-02-31`,
  //    `2026-13-01`) rend `plusAncienneDatePronostic() == null`.
  //
  //    ⚠️ AVANT correction, la remise à `'0'` du curseur était conditionnée
  //       par `plusAncienne != null` : elle n'était donc JAMAIS atteinte, et
  //       le curseur dérivait sans borne. Mesure sur 3 lignes toutes
  //       impossibles, cinq passages espacés de 61 minutes :
  //           curseur = 90 → 180 → 270 → 360 → 450, état `termine` partout
  //       Chaque passage examinait une fenêtre de plus en plus ANCIENNE, donc
  //       de plus en plus vide : la couverture s'éloignait indéfiniment du
  //       présent sans jamais examiner les lignes du stock.
  //
  //    La correction est MINIMALE : quand le fond n'est pas déterminable, le
  //    lot suivant repart du PRÉSENT. C'est la seule fenêtre dont la
  //    pertinence soit démontrable, et cela n'affirme jamais que le stock est
  //    épuisé. Aucune date n'est inventée, aucune ligne n'est supprimée.
  // ═══════════════════════════════════════════════════════════════════════

  group('W. Base sans aucune date exploitable — le doute conserve', () {
    /// Écrit trois pronostics dont AUCUNE date n'est calendairement valide.
    /// Deux sont même bien formées (`AAAA-MM-JJ`), ce qui est le cas subtil :
    /// elles passent le contrôle de forme et échouent au calendrier.
    Future<void> ecrireStockSansDateExploitable() async {
      for (final d in <String>['2026-02-31', '2026-13-01', '2026-02-30']) {
        await depot.insererPronostic(
          empreinte: 'w-invalide-$d',
          contenu: contenuPronostic(dateCourse: d, reunion: 1, course: 1),
          dateCourse: d,
        );
      }
    }

    test('W1. le fond est INDÉTERMINABLE et aucune date n\'est inventée',
        () async {
      await ecrireStockSansDateExploitable();

      expect(await depot.plusAncienneDatePronostic(), isNull,
          reason: '★ aucune date exploitable ⇒ null. Le dépôt ne convertit '
              'jamais une date impossible en une date plausible : il rend '
              '« je ne sais pas », pas une valeur inventée');

      // Contrôle de sensibilité : le stock contient bien des lignes, donc
      // `null` signifie « indéterminable », jamais « base vide ».
      expect(await depot.compterPronostics(), 3,
          reason: '★ le stock n\'est PAS vide : null veut dire indéterminable');

      // Et les dates sont restées EXACTEMENT telles qu'écrites.
      final lignes = await depot.requeteBrute(
          'SELECT date_course FROM pronostics ORDER BY empreinte');
      // Ordre LEXICOGRAPHIQUE réel de la colonne TEXTE (mesuré) : `0` < `1`,
      // donc `2026-02-30` précède `2026-02-31`.
      expect(<Object?>[for (final r in lignes) r['date_course']],
          <Object?>['2026-02-30', '2026-02-31', '2026-13-01'],
          reason: '★ aucune normalisation : 2026-02-31 ne devient pas '
              '2026-03-03, 2026-13-01 ne devient pas 2027-01-01');
    });

    test('W2. ★ le curseur NE DÉRIVE PAS : il repart du présent à chaque lot, '
        'sans répétition ni boucle', () async {
      await ecrireStockSansDateExploitable();

      var t = DateTime(2026, 6, 15, 10);
      ZoneTurfService.configurerDependancesRapprochementE1B(
        fournisseurDepot: () async => depot,
        horloge: () => t,
      );
      addTearDown(() =>
          ZoneTurfService.configurerDependancesRapprochementE1B());

      // Cinq passages, chacun APRÈS la fenêtre d'une heure : ils sont donc
      // RÉELLEMENT exécutés (sinon le test ne prouverait rien).
      final curseurs = <String?>[];
      for (var i = 0; i < 5; i++) {
        await ZoneTurfService.executerRapprochementHistoriqueE1BPourTest();
        curseurs.add(await depot.lireMeta(
            ZoneTurfService.cleMetaCurseurE1BPourTest));
        t = t.add(const Duration(hours: 1, minutes: 1));
      }

      expect(curseurs, <String?>['0', '0', '0', '0', '0'],
          reason: '★ AVANT correction, cette liste valait '
              '[90, 180, 270, 360, 450] : le curseur s\'éloignait sans borne '
              'du présent, en examinant des fenêtres de plus en plus vides');
    });

    test('W3. ★ cinq passages examinent CINQ fois la MÊME fenêtre : '
        'aucune répétition incontrôlée, aucun travail cumulé', () async {
      await ecrireStockSansDateExploitable();

      var t = DateTime(2026, 6, 15, 10);
      ZoneTurfService.configurerDependancesRapprochementE1B(
        fournisseurDepot: () async => depot,
        horloge: () => t,
      );
      addTearDown(() =>
          ZoneTurfService.configurerDependancesRapprochementE1B());

      // Le lot examiné est TOUJOURS [J-89, J] : c'est la preuve que le
      // mécanisme est borné, et non une boucle qui élargit sa portée.
      final examinees = <int>[];
      for (var i = 0; i < 5; i++) {
        await ZoneTurfService.executerRapprochementHistoriqueE1BPourTest();
        examinees.add(ZoneTurfService.dernierRapprochementExaminees);
        t = t.add(const Duration(hours: 1, minutes: 1));
      }

      // Le stock étant hors de toute fenêtre récente (2026-02/13), chaque
      // passage examine le même nombre de courses : les trois lignes ne sont
      // atteintes par aucun des lots, et le lot ne s'élargit jamais.
      expect(examinees.toSet().length, 1,
          reason: '★ tous les passages examinent la MÊME fenêtre : '
              'le mécanisme est borné, il n\'élargit pas sa portée');
    });

    test('W4. ★ un lot réussi n\'est JAMAIS présenté comme un échec, et '
        'inversement : l\'état reste celui du travail réellement fait',
        () async {
      await ecrireStockSansDateExploitable();

      ZoneTurfService.configurerDependancesRapprochementE1B(
        fournisseurDepot: () async => depot,
        horloge: () => DateTime(2026, 6, 15, 10),
      );
      addTearDown(() =>
          ZoneTurfService.configurerDependancesRapprochementE1B());

      await ZoneTurfService.executerRapprochementHistoriqueE1BPourTest();

      // Le lot a réellement été traité (lecture du lot, décisions, écriture
      // d'état) : l'état `termine` est donc EXACT pour ce lot. Ce qui est
      // refusé, c'est de conclure que la COUVERTURE est achevée — et c'est
      // précisément pour cela que le curseur revient à `0` au lieu de
      // s'éloigner.
      expect(await etatDurable(depot), 'termine',
          reason: '★ l\'état décrit CE lot, qui a bien été traité');
      expect(await depot.lireMeta(
              ZoneTurfService.cleMetaEtatRapprochementE1BPourTest),
          'termine');
      expect(await curseur(depot), '0',
          reason: '★ mais la couverture n\'est PAS déclarée achevée : '
              'le curseur revient au présent');
      expect(await depot.lireMeta(
              ZoneTurfService.cleMetaHorodatageRapprochementE1BPourTest),
          isNotNull,
          reason: 'l\'horodatage du succès est bien posé');
    });

    test('W5. ★ AUCUNE SUPPRESSION : les lignes illisibles survivent '
        'intégralement, avec leur contenu', () async {
      await ecrireStockSansDateExploitable();
      final contenusAvant = await depot.requeteBrute(
          'SELECT empreinte, contenu, date_course FROM pronostics '
          'ORDER BY empreinte');

      ZoneTurfService.configurerDependancesRapprochementE1B(
        fournisseurDepot: () async => depot,
        horloge: () => DateTime(2026, 6, 15, 10),
      );
      addTearDown(() =>
          ZoneTurfService.configurerDependancesRapprochementE1B());

      for (var i = 0; i < 3; i++) {
        await ZoneTurfService.executerRapprochementHistoriqueE1BPourTest();
      }

      expect(await depot.compterPronostics(), 3,
          reason: '★ le principe « le doute conserve » : rien n\'est effacé '
              'sous prétexte que la date n\'est pas exploitable');
      final contenusApres = await depot.requeteBrute(
          'SELECT empreinte, contenu, date_course FROM pronostics '
          'ORDER BY empreinte');
      expect(contenusApres.length, contenusAvant.length);
      for (var i = 0; i < contenusAvant.length; i++) {
        expect(contenusApres[i]['empreinte'], contenusAvant[i]['empreinte']);
        expect(contenusApres[i]['contenu'], contenusAvant[i]['contenu'],
            reason: '★ le contenu L0 est intact');
        expect(contenusApres[i]['date_course'],
            contenusAvant[i]['date_course'],
            reason: '★ la date est intacte, même impossible');
      }
    });

    test('W6. ★ les chemins A et B ne sont pas bloqués : un résultat '
        'officiel arrive normalement après les passages du chemin C',
        () async {
      await ecrireStockSansDateExploitable();

      ZoneTurfService.configurerDependancesRapprochementE1B(
        fournisseurDepot: () async => depot,
        horloge: () => DateTime(2026, 6, 15, 10),
      );
      addTearDown(() =>
          ZoneTurfService.configurerDependancesRapprochementE1B());

      // Trois passages du chemin C sur un stock indéchiffrable.
      for (var i = 0; i < 3; i++) {
        await ZoneTurfService.executerRapprochementHistoriqueE1BPourTest();
      }

      // ★ CHEMIN B / A : on ajoute une ligne SAINE et un résultat officiel
      //   pour SA date. Ni le curseur à '0', ni l'état `termine`, ni les
      //   lignes illisibles ne doivent empêcher ce raccordement.
      await ecrirePreuveOfficielle(
          dateIso: '2026-06-15', reunion: 1, course: 3);
      await depot.insererPronostic(
        empreinte: 'w-saine',
        contenu:
            contenuPronostic(dateCourse: '2026-06-15', reunion: 1, course: 3),
        dateCourse: '2026-06-15',
      );

      // ★ MESURE QUI CORRIGE MON TEST : le 3e passage a laissé l'état
      //   `termine` horodaté à 10:00. Un 4e passage à la MÊME heure serait
      //   court-circuité par la fenêtre d'une heure (R2), et ne prouverait
      //   donc rien sur les chemins A/B. On avance l'horloge de 90 minutes :
      //   le passage est alors réellement exécuté.
      ZoneTurfService.configurerDependancesRapprochementE1B(
        fournisseurDepot: () async => depot,
        horloge: () => DateTime(2026, 6, 15, 11, 30),
      );
      await ZoneTurfService.executerRapprochementHistoriqueE1BPourTest();

      final ligne = await depot.requeteBrute(
          "SELECT resultat_officiel FROM pronostics WHERE empreinte = 'w-saine'");
      expect(ligne.first['resultat_officiel'], isNotNull,
          reason: '★ une ligne illisible n\'empoisonne pas le stock : '
              'la ligne saine est raccordée normalement');
      expect(await depot.compterPronostics(), 4,
          reason: '★ et aucune ligne n\'a été supprimée au passage');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  GROUPE T — LE FONCTIONNEMENT NORMAL RESTE INCHANGÉ (§4 et §8)
  // ═══════════════════════════════════════════════════════════════════════

  group('T. Les points d\'injection ne changent rien en production', () {
    test('T1. sans dépôt injecté, le chemin C retombe sur PontElo — et sans '
        'dépôt ouvert, il ne fait RIEN', () async {
      ZoneTurfService.configurerDependancesRapprochementE1B(
        fournisseurDepot: null,
        horloge: null,
      );

      // Aucun dépôt n'est ouvert dans ce test : le comportement attendu est
      // « rien du tout, aucune exception ».
      await expectLater(
        ZoneTurfService.executerRapprochementHistoriqueE1BPourTest(),
        completes,
        reason: '★ en production, l\'absence de dépôt n\'est pas une erreur',
      );
      // ⚠️ LECTURE HONNÊTE : sans dépôt injecté, le chemin C interroge
      //    `PontElo`. Le dépôt de CE test n'est donc pas celui qu'il aurait
      //    utilisé, et son état local reste vierge — c'est précisément la
      //    preuve que l'injection retirée ne fuit pas vers un autre dépôt.
      expect(await depot.lireMeta(
              ZoneTurfService.cleMetaEtatRapprochementE1BPourTest),
          isNull,
          reason: '★ sans dépendance injectée, AUCUNE écriture ne doit '
              'atteindre le dépôt du test : le comportement de production '
              'est bien rétabli');
    });

    test('T2. l\'horloge réelle est utilisée quand aucune n\'est injectée',
        () async {
      ZoneTurfService.configurerDependancesRapprochementE1B(
        fournisseurDepot: () async => depot,
        horloge: null,
      );

      final avant = DateTime.now().toUtc();
      await ZoneTurfService.executerRapprochementHistoriqueE1BPourTest();
      final texte = await depot.lireMeta(
          ZoneTurfService.cleMetaHorodatageRapprochementE1BPourTest);
      expect(texte, isNotNull);
      final pose = DateTime.parse(texte!);
      expect(pose.isBefore(avant.subtract(const Duration(seconds: 5))), isFalse,
          reason: '★ sans horloge injectée, c\'est bien `DateTime.now()` qui '
              'est utilisé — l\'injection ne fuit pas en production');
    });
  });
}

// ───────────────────────────────────────────────────────────────────────────
//  DÉCORATEUR DE TEST — un seul membre change.
// ───────────────────────────────────────────────────────────────────────────

/// Ne change QUE `plusAncienneDatePronostic`, qui échoue. Toutes les autres
/// opérations passent au dépôt réel : le lot est donc réellement examiné, ce
/// qui rend le cas dangereux (avancer sans connaître le fond).
class _DepotSansLectureDeFond implements DepotConnaissances {
  _DepotSansLectureDeFond(this._reel);
  final DepotConnaissances _reel;

  @override
  Future<String?> plusAncienneDatePronostic() async =>
      throw StateError('lecture du fond impossible (simulée)');

  @override
  Future<List<PronosticConserve>> chargerPronosticsAvecEmpreinte(
          String dateCourse) =>
      _reel.chargerPronosticsAvecEmpreinte(dateCourse);

  @override
  Future<bool> marquerResultatOfficiel({
    required String empreinte,
    required String resultatOfficiel,
  }) =>
      _reel.marquerResultatOfficiel(
        empreinte: empreinte,
        resultatOfficiel: resultatOfficiel,
      );

  @override
  Future<T> transaction<T>(Future<T> Function() action) =>
      _reel.transaction<T>(action);

  @override
  Future<void> enregistrerConflit({
    required String categorie,
    required String description,
    String? cleEntite,
    String? valeurLocale,
    String? valeurDistante,
  }) =>
      _reel.enregistrerConflit(
        categorie: categorie,
        description: description,
        cleEntite: cleEntite,
        valeurLocale: valeurLocale,
        valeurDistante: valeurDistante,
      );

  @override
  Future<String?> lireMeta(String cle) => _reel.lireMeta(cle);

  @override
  Future<void> ecrireMeta(String cle, String valeur) =>
      _reel.ecrireMeta(cle, valeur);

  @override
  noSuchMethod(Invocation i) => throw UnimplementedError(
      'décorateur : membre non délégué ${i.memberName}');
}

/// Décorateur qui fait ÉCHOUER la LECTURE D'UN JOUR du lot, sans toucher au
/// reste. Le lot est donc engagé, mais son examen ne peut pas aboutir : c'est
/// exactement le cas où le curseur ne doit PAS avancer.
class _DepotLotEnErreur implements DepotConnaissances {
  _DepotLotEnErreur(this._reel);
  final DepotConnaissances _reel;

  @override
  Future<List<PronosticConserve>> chargerPronosticsAvecEmpreinte(
          String dateCourse) async =>
      throw StateError('lecture du lot impossible (simulée)');

  @override
  Future<String?> plusAncienneDatePronostic() =>
      _reel.plusAncienneDatePronostic();

  @override
  Future<bool> marquerResultatOfficiel({
    required String empreinte,
    required String resultatOfficiel,
  }) =>
      _reel.marquerResultatOfficiel(
        empreinte: empreinte,
        resultatOfficiel: resultatOfficiel,
      );

  @override
  Future<T> transaction<T>(Future<T> Function() action) =>
      _reel.transaction<T>(action);

  @override
  Future<void> enregistrerConflit({
    required String categorie,
    required String description,
    String? cleEntite,
    String? valeurLocale,
    String? valeurDistante,
  }) =>
      _reel.enregistrerConflit(
        categorie: categorie,
        description: description,
        cleEntite: cleEntite,
        valeurLocale: valeurLocale,
        valeurDistante: valeurDistante,
      );

  @override
  Future<String?> lireMeta(String cle) => _reel.lireMeta(cle);

  @override
  Future<void> ecrireMeta(String cle, String valeur) =>
      _reel.ecrireMeta(cle, valeur);

  @override
  noSuchMethod(Invocation i) => throw UnimplementedError(
      'décorateur : membre non délégué ${i.memberName}');
}
