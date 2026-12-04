// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 — É1-B : CHEMINS B (capture L0) ET C (historique sur preuves)
//
//  CE QUE CE FICHIER DÉMONTRE, ET CE QU'IL NE DÉMONTRE PAS.
//
//  Le chemin A (gains tardifs) est prouvé par
//  `chantier56_e1b_chemin_production_test.dart`. Ce fichier-ci prouve les deux
//  chemins COMPLÉMENTAIRES, ceux qui couvrent les courses SANS TICKET :
//
//    B. `ZoneTurfService.chargerProgramme` → capture L0 → raccordement SQLite
//    C. `raccordementHistoriqueSurPreuves` → pronostics anciens, sans réseau
//
//  ⚠️ LE POINT CENTRAL DE C3 EST TESTÉ ICI : une arrivée présente dans L0
//     n'est PAS traitée comme définitive par sa seule présence. Sans preuve
//     explicite, le pronostic est CONSERVÉ mais `resultat_officiel` reste NULL.
//     C'est la distinction « absence de preuve » ≠ « absence de résultat ».
//
//  ⚠️ AUCUN accès réseau réel : le programme PMU est simulé par `MockClient`,
//     comme dans `l1_capture_officielle_test.dart` (dont on réutilise la
//     méthode de simulation, sans le modifier).
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_core/depot.dart';
import 'package:pronostic_hippique/services/arrivee_officielle_service.dart';
import 'package:pronostic_hippique/services/chaine_financiere_officielle.dart';
import 'package:pronostic_hippique/services/gain_calculator.dart'
    show RapportPmu;
import 'package:pronostic_hippique/services/resultat_officiel_repository.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

// ───────────────────────────────────────────────────────────────────────────
//  JEU DE DONNÉES
// ───────────────────────────────────────────────────────────────────────────

/// Contenu de pronostic, identique à celui du dépôt de production.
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

Future<String?> resultatEnBase(DepotSqlite depot, String empreinte) async {
  final lignes = await depot.requeteBrute(
    "SELECT resultat_officiel FROM pronostics WHERE empreinte = "
    "'${empreinte.replaceAll("'", "''")}'",
  );
  if (lignes.isEmpty) return null;
  final v = lignes.first['resultat_officiel'];
  return v is String ? v : null;
}

Future<String?> contenuEnBase(DepotSqlite depot, String empreinte) async {
  final lignes = await depot.requeteBrute(
    "SELECT contenu FROM pronostics WHERE empreinte = "
    "'${empreinte.replaceAll("'", "''")}'",
  );
  if (lignes.isEmpty) return null;
  final v = lignes.first['contenu'];
  return v is String ? v : null;
}

/// Date `ddMMyyyy` du jour : c'est celle que la production utilise.
String get dateDuJour {
  final n = DateTime.now();
  return '${n.day.toString().padLeft(2, '0')}'
      '${n.month.toString().padLeft(2, '0')}'
      '${n.year}';
}

/// Date `AAAA-MM-JJ` du jour : format de la colonne `date_course`.
String get dateIsoDuJour {
  final n = DateTime.now();
  return '${n.year.toString().padLeft(4, '0')}-'
      '${n.month.toString().padLeft(2, '0')}-'
      '${n.day.toString().padLeft(2, '0')}';
}

String courseKey(int numR, int numC) => 'R${numR}C$numC' '_$dateDuJour';

// ── Simulation réseau PMU — même forme que `l1_capture_officielle_test.dart`.

Map<String, dynamic> courseJson({
  required int numOrdre,
  String statut = 'ARRIVEE_DEFINITIVE_COMPLETE',
  List<List<int>>? ordre,
  bool inclureOrdre = true,
}) {
  final m = <String, dynamic>{
    'numOrdre': numOrdre,
    'libelle': 'PRIX TEST',
    'discipline': 'ATTELE',
    'distance': 2100,
    'montantPrix': 30000,
    'paris': <Map<String, dynamic>>[],
    'heureDepart': 0,
    'statut': statut,
  };
  if (inclureOrdre) m['ordreArrivee'] = ordre;
  return m;
}

String programmeJson(List<Map<String, dynamic>> courses) => jsonEncode({
      'programme': {
        'reunions': [
          {
            'numOfficiel': 1,
            'hippodrome': {
              'libelleLong': 'VINCENNES (FRANCE)',
              'libelleCourt': 'VINCENNES',
            },
            'courses': courses,
          }
        ]
      }
    });

String participantsJson() => jsonEncode({
      'participants': [
        for (final n in <int>[1, 2, 3, 4, 5, 6, 7, 8, 9, 10])
          {
            'numPmu': n,
            'nom': 'CHEVAL_$n',
            'statut': 'PARTANT',
            'age': 5,
            'sexe': 'M',
          }
      ]
    });

/// Exécute [action] avec un réseau PMU simulé rendant [courses] en R1.
/// Compte les requêtes effectuées dans [appels], pour prouver leur nombre.
Future<T> avecReseau<T>(
  Future<T> Function() action,
  List<Map<String, dynamic>> courses, {
  required List<Uri> appels,
}) {
  final client = MockClient((request) async {
    appels.add(request.url);
    if (request.url.path.contains('participants')) {
      return http.Response(participantsJson(), 200,
          headers: {'content-type': 'application/json'});
    }
    return http.Response(programmeJson(courses), 200,
        headers: {'content-type': 'application/json'});
  });
  return http.runWithClient(action, () => client);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dossier;
  late DepotSqlite depot;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    ResultatOfficielRepository.instance.oublierChargementPourTest();
    await ResultatOfficielRepository.instance.charger();
    ArriveeOfficielleService.instance.viderMemoireSeulement();
    ZoneTurfService.viderCachePourResetComplet();

    dossier = await Directory.systemTemp.createTemp('c56_e1b_bc_');
    // ★ ON BRANCHE LE VRAI `PontElo` — exactement comme la production le fait
    //   au démarrage (`main.dart:113` → `EloService.init()` → `ouvrir()`).
    //   C'est ce qui rend le test du chemin B BOUT EN BOUT : le raccordement
    //   appelé depuis `ZoneTurfService` lit le dépôt PAR LE MÊME SINGLETON que
    //   la production, et non par une injection de commodité.
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    await PontElo.instance.ouvrir(racineForcee: dossier.path);
    depot = PontElo.instance.depotPourSauvegarde!;
    await depot.ouvrir();
  });

  tearDown(() async {
    await PontElo.instance.fermer();
    if (await dossier.exists()) await dossier.delete(recursive: true);
  });

  Future<DepotConnaissances?> fournisseur() async => depot;

  // ═══════════════════════════════════════════════════════════════════════
  //  GROUPE F — CHEMIN B : COURSE SANS TICKET, COUVERTE PAR LA CAPTURE L0
  // ═══════════════════════════════════════════════════════════════════════

  group('F. Chemin B — capture L0 puis raccordement', () {
    test('F1. une course SANS TICKET est capturée en L0 et son pronostic '
        'est rattaché, avec exactement UNE requête de programme', () async {
      // Un pronostic existe pour R1C1, et AUCUN ticket n'est joué.
      await depot.insererPronostic(
        empreinte: 'p-f1',
        contenu: contenuPronostic(
            dateCourse: dateIsoDuJour, reunion: 1, course: 1),
        dateCourse: dateIsoDuJour,
      );
      expect(await resultatEnBase(depot, 'p-f1'), isNull,
          reason: 'précondition : rien de rattaché');

      final appels = <Uri>[];
      await avecReseau(
        () => ZoneTurfService.chargerProgramme(),
        [
          courseJson(
            numOrdre: 1,
            ordre: [
              [10],
              [7],
              [2]
            ],
          )
        ],
        appels: appels,
      );

      // ① La capture L0 a bien eu lieu.
      expect(ArriveeOfficielleService.instance.arrivee(courseKey(1, 1)),
          isNotNull,
          reason: '★ la capture L0 doit avoir enregistré l\'arrivée');

      // ② Le pronostic est rattaché — alors qu'AUCUN ticket n'existe.
      expect(await resultatEnBase(depot, 'p-f1'), '10-7-2',
          reason: '★ une course sans ticket doit être couverte par le chemin B');

      // ③ Le raccordement n\'ajoute AUCUNE requête.
      //
      //    Mesure honnête : `chargerProgramme` interroge le programme, puis
      //    `/participants` pour CHAQUE course (10 partants ici). Le nombre de
      //    requêtes de programme n\'est donc pas 1 « par construction » : on
      //    vérifie ce qui compte — qu\'une seule requête vise le PROGRAMME
      //    (pas une par course), et qu\'aucune requête ne vise un résultat
      //    d\'arrivée. Ce sont ces deux faits qui prouvent l\'absence de
      //    récupération redondante par le raccordement.
      // ⚠️ PIÈGE MESURÉ, ET MESURÉ PRÉCISÉMENT : les URL du chargement sont
      //      /rest/client/7/programme/04122026
      //      /rest/client/7/programme/04122026/R1/C1/participants
      //      /rest/client/7/programme/04122026/R1/C1/performances-detaillees/pretty
      //    Les TROIS contiennent « programme ». Compter par sous-chaîne est
      //    donc faux. L'endpoint du programme est celui qui se TERMINE par la
      //    date : c'est la seule forme non ambiguë.
      final reProgramme = RegExp(r'/programme/\d{8}$');
      final programmes =
          appels.where((u) => reProgramme.hasMatch(u.path)).toList();
      final participants =
          appels.where((u) => u.path.contains('participants')).toList();
      expect(programmes.length, 1,
          reason: '★ UNE requête de programme, partagée par toutes les courses');
      expect(participants.length, 1,
          reason: 'une requête de partants pour l\'unique course');
      // Aucune requête vers un endpoint de RÉSULTATS ou de RAPPORTS : c\'est
      // exactement ce que le raccordement aurait ajouté s\'il retéléchargeait.
      expect(
          appels.where((u) =>
              u.path.contains('rapports') || u.path.contains('resultats')),
          isEmpty,
          reason: '★ AUCUNE récupération de résultat : le raccordement ne '
              'télécharge rien');

      // ④ Le contenu original est intact.
      final contenu = await contenuEnBase(depot, 'p-f1');
      expect(contenu, isNotNull);
      expect(contenu!.contains('"reunion":1'), isTrue);
      expect(contenu!.contains('"course":1'), isTrue);
    });

    test('F2. deux courses du même programme sont raccordées séparément, '
        'sans contamination', () async {
      await depot.insererPronostic(
        empreinte: 'p-f2-a',
        contenu: contenuPronostic(
            dateCourse: dateIsoDuJour, reunion: 1, course: 1),
        dateCourse: dateIsoDuJour,
      );
      await depot.insererPronostic(
        empreinte: 'p-f2-b',
        contenu: contenuPronostic(
            dateCourse: dateIsoDuJour, reunion: 1, course: 2),
        dateCourse: dateIsoDuJour,
      );

      final appels = <Uri>[];
      await avecReseau(
        () => ZoneTurfService.chargerProgramme(),
        [
          courseJson(numOrdre: 1, ordre: [
            [10],
            [7]
          ]),
          courseJson(numOrdre: 2, ordre: [
            [4],
            [9]
          ]),
        ],
        appels: appels,
      );

      expect(await resultatEnBase(depot, 'p-f2-a'), '10-7');
      expect(await resultatEnBase(depot, 'p-f2-b'), '4-9',
          reason: '★ chaque course reçoit SON arrivée, pas celle du voisin');
    });

    test('F3. une arrivée PROVISOIRE n\'est pas capturée, donc rien n\'est '
        'rattaché', () async {
      await depot.insererPronostic(
        empreinte: 'p-f3',
        contenu: contenuPronostic(
            dateCourse: dateIsoDuJour, reunion: 1, course: 1),
        dateCourse: dateIsoDuJour,
      );

      final appels = <Uri>[];
      await avecReseau(
        () => ZoneTurfService.chargerProgramme(),
        [
          courseJson(
            numOrdre: 1,
            statut: 'ARRIVEE_DEFINITIVE',
            ordre: [
              [10],
              [7]
            ],
          )
        ],
        appels: appels,
      );

      expect(ArriveeOfficielleService.instance.arrivee(courseKey(1, 1)),
          isNull,
          reason: 'une arrivée provisoire ne franchit pas l\'admission L0');
      expect(await resultatEnBase(depot, 'p-f3'), isNull,
          reason: '★ pas de capture ⇒ pas de raccordement');
    });

    test('F4. le contenu original reste BIT À BIT inchangé après chemin B',
        () async {
      final contenu =
          contenuPronostic(dateCourse: dateIsoDuJour, reunion: 1, course: 1);
      await depot.insererPronostic(
        empreinte: 'p-f4',
        contenu: contenu,
        dateCourse: dateIsoDuJour,
      );

      final appels = <Uri>[];
      await avecReseau(
        () => ZoneTurfService.chargerProgramme(),
        [
          courseJson(numOrdre: 1, ordre: [
            [5],
            [3]
          ])
        ],
        appels: appels,
      );

      expect(await contenuEnBase(depot, 'p-f4'), contenu,
          reason: '★ le contenu original ne doit pas être réécrit');
    });

    test('F5. sans pronostic conservé, la capture L0 fonctionne quand même '
        'et n\'écrit rien en SQLite', () async {
      final appels = <Uri>[];
      await avecReseau(
        () => ZoneTurfService.chargerProgramme(),
        [
          courseJson(numOrdre: 1, ordre: [
            [1],
            [2]
          ])
        ],
        appels: appels,
      );

      expect(ArriveeOfficielleService.instance.arrivee(courseKey(1, 1)),
          isNotNull);
      final n = await depot.compterPronostics();
      expect(n, 0, reason: 'aucun pronostic ne doit être créé par le raccordement');
    });

    test('F6. dépôt SQLite indisponible : la capture L0 réussit et le '
        'programme n\'est pas affecté', () async {
      // On ferme le dépôt PontElo : le raccordement échouera, la capture non.
      await PontElo.instance.fermer();

      final appels = <Uri>[];
      // Ne doit PAS lever : l'erreur SQLite est absorbée.
      await avecReseau(
        () => ZoneTurfService.chargerProgramme(),
        [
          courseJson(numOrdre: 1, ordre: [
            [8],
            [6]
          ])
        ],
        appels: appels,
      );

      expect(ArriveeOfficielleService.instance.arrivee(courseKey(1, 1)),
          isNotNull,
          reason: '★ la capture L0 ne doit pas être annulée par une erreur SQLite');
    });

    test('F7. deux chargements successifs ne produisent pas de double '
        'écriture (idempotence du chemin B)', () async {
      await depot.insererPronostic(
        empreinte: 'p-f7',
        contenu: contenuPronostic(
            dateCourse: dateIsoDuJour, reunion: 1, course: 1),
        dateCourse: dateIsoDuJour,
      );

      final programme = [
        courseJson(numOrdre: 1, ordre: [
          [10],
          [7]
        ])
      ];

      await avecReseau(() => ZoneTurfService.chargerProgramme(forceRefresh: true),
          programme, appels: <Uri>[]);
      final apres1 = await resultatEnBase(depot, 'p-f7');
      expect(apres1, '10-7');

      await avecReseau(() => ZoneTurfService.chargerProgramme(forceRefresh: true),
          programme, appels: <Uri>[]);
      final apres2 = await resultatEnBase(depot, 'p-f7');
      expect(apres2, apres1,
          reason: '★ un second passage ne change pas la valeur établie');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  GROUPE G — CHEMIN C : HISTORIQUE SUR PREUVES, ET C3
  // ═══════════════════════════════════════════════════════════════════════

  group('G. Chemin C — historique sur preuves (C3)', () {
    test('G1. une preuve par le dépôt officiel rattache un pronostic de plus '
        'de 90 jours, sans réseau', () async {
      // Pronostic de 200 jours : au-delà de la fenêtre de CONSERVATION, mais
      // parfaitement examinable. La borne de 90 jours n\'est pas une limite
      // de recherche.
      final vieux = DateTime.now().subtract(const Duration(days: 200));
      final dateVieux = '${vieux.year.toString().padLeft(4, '0')}-'
          '${vieux.month.toString().padLeft(2, '0')}-'
          '${vieux.day.toString().padLeft(2, '0')}';

      await depot.insererPronostic(
        empreinte: 'p-g1',
        contenu:
            contenuPronostic(dateCourse: dateVieux, reunion: 3, course: 4),
        dateCourse: dateVieux,
      );

      final identite = IdentiteCoursePmu.construire(
        date: DateTime(vieux.year, vieux.month, vieux.day),
        numReunion: 3,
        numCourse: 4,
      )!;

      // La PREUVE : le dépôt officiel porte la même arrivée, définitive.
      await ResultatOfficielRepository.instance.enregistrer(
        entree: EntreeResultatOfficiel(
          identite: identite,
          arriveeGroupes: [
            [6],
            [2],
            [9]
          ],
          arriveeDefinitive: true,
          rapports: [rapportTest()],
        ),
      );

      final rapport = await raccordementHistoriqueSurPreuves(
        dateDebut: DateTime(vieux.year, vieux.month, vieux.day),
        dateFin: DateTime(vieux.year, vieux.month, vieux.day),
        fournisseurDepot: fournisseur,
      );

      expect(rapport.marquees, 1);
      expect(await resultatEnBase(depot, 'p-g1'), '6-2-9',
          reason: '★ plus de 90 jours n\'empêche pas le rattachement');
    });

    test('G2. ⚠️ C3 : une arrivée L0 présente mais NON prouvée ne renseigne '
        'AUCUN résultat et ne supprime RIEN', () async {
      final vieux = DateTime.now().subtract(const Duration(days: 120));
      final dateVieux = '${vieux.year.toString().padLeft(4, '0')}-'
          '${vieux.month.toString().padLeft(2, '0')}-'
          '${vieux.day.toString().padLeft(2, '0')}';

      await depot.insererPronostic(
        empreinte: 'p-g2',
        contenu:
            contenuPronostic(dateCourse: dateVieux, reunion: 5, course: 7),
        dateCourse: dateVieux,
      );
      final avant = await contenuEnBase(depot, 'p-g2');

      // Des groupes existent dans L0, MAIS aucune preuve n\'est fournie.
      final rapport = await raccordementHistoriqueSurPreuves(
        dateDebut: DateTime(vieux.year, vieux.month, vieux.day),
        dateFin: DateTime(vieux.year, vieux.month, vieux.day),
        arriveesL0: {
          IdentiteCoursePmu.construire(
            date: DateTime(vieux.year, vieux.month, vieux.day),
            numReunion: 5,
            numCourse: 7,
          )!
              .courseKey: [
            [1],
            [2],
            [3]
          ],
        },
        // preuveL0 volontairement OMISE.
        fournisseurDepot: fournisseur,
      );

      expect(rapport.marquees, 0,
          reason: '★ SANS PREUVE, on ne rattache pas');
      expect(await resultatEnBase(depot, 'p-g2'), isNull,
          reason: '★ « absence de preuve » ne devient JAMAIS un résultat');
      expect(await contenuEnBase(depot, 'p-g2'), avant,
          reason: '★ la ligne est intacte : elle n\'est pas supprimable');
      expect(await depot.compterPronostics(), 1,
          reason: '★ AUCUNE suppression');
    });

    test('G3. avec preuve L0 explicite, les groupes sont rattachés sans '
        'reconstruction d\'ex æquo', () async {
      final vieux = DateTime.now().subtract(const Duration(days: 100));
      final dateVieux = '${vieux.year.toString().padLeft(4, '0')}-'
          '${vieux.month.toString().padLeft(2, '0')}-'
          '${vieux.day.toString().padLeft(2, '0')}';

      await depot.insererPronostic(
        empreinte: 'p-g3',
        contenu:
            contenuPronostic(dateCourse: dateVieux, reunion: 2, course: 6),
        dateCourse: dateVieux,
      );

      final id = IdentiteCoursePmu.construire(
        date: DateTime(vieux.year, vieux.month, vieux.day),
        numReunion: 2,
        numCourse: 6,
      )!;

      await raccordementHistoriqueSurPreuves(
        dateDebut: DateTime(vieux.year, vieux.month, vieux.day),
        dateFin: DateTime(vieux.year, vieux.month, vieux.day),
        preuveL0: PreuveDefinitifL0.admisDansCeProcessus,
        arriveesL0: {
          id.courseKey: [
            [4, 7],
            [2]
          ],
        },
        fournisseurDepot: fournisseur,
      );

      expect(await resultatEnBase(depot, 'p-g3'), '4,7-2',
          reason: '★ les ex æquo sont conservés tels quels, jamais déduits');
    });

    test('G4. aucun réseau n\'est utilisé par le rapprochement historique : '
        'la signature ne l\'autorise même pas', () async {
      // Preuve de compilation : `raccordementHistoriqueSurPreuves` n\'a AUCUN
      // paramètre réseau. Ce test documente l\'intention ; il compile ou il
      // ne compile pas.
      final rapport = await raccordementHistoriqueSurPreuves(
        dateDebut: DateTime(2026, 1, 1),
        dateFin: DateTime(2026, 1, 2),
        fournisseurDepot: fournisseur,
      );
      expect(rapport.examinees, 0);
    });

    test('G5. un intervalle inversé est refusé sans rien traiter', () async {
      final rapport = await raccordementHistoriqueSurPreuves(
        dateDebut: DateTime(2026, 5, 10),
        dateFin: DateTime(2026, 5, 1),
        fournisseurDepot: fournisseur,
      );
      expect(rapport.statut, StatutRaccordement.identiteIndeterminable);
    });

    test('G6. la borne de coût protège d\'un balayage trop large, et elle '
        'N\'EST PAS la durée de conservation', () async {
      final rapport = await raccordementHistoriqueSurPreuves(
        dateDebut: DateTime(2025, 1, 1),
        dateFin: DateTime(2026, 12, 31),
        maxJours: 90,
        fournisseurDepot: fournisseur,
      );
      expect(rapport.statut, StatutRaccordement.identiteIndeterminable);
      expect(rapport.explication, contains('borne'));
    });

    test('G7. dépôt indisponible : rien n\'est traité, aucune exception',
        () async {
      // « Indisponible » = le fournisseur ne rend AUCUN dépôt. Un dépôt
      // *fermé* est un autre cas (erreur d'E/S), qui doit aussi être absorbé :
      // les deux sont distingués ici, et seul le premier est `depotIndisponible`.
      final rapport = await raccordementHistoriqueSurPreuves(
        dateDebut: DateTime(2026, 1, 1),
        dateFin: DateTime(2026, 1, 2),
        fournisseurDepot: () async => null,
      );
      expect(rapport.statut, StatutRaccordement.depotIndisponible);
      expect(rapport.marquees, 0);
      expect(rapport.examinees, 0);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  GROUPE H — RECEVABILITÉ POUR LA CONSERVATION (§5-B)
  // ═══════════════════════════════════════════════════════════════════════

  group('H. Prédicat de recevabilité pour la conservation', () {
    EntreeResultatOfficiel entree({
      List<List<int>>? groupes,
      bool? definitive,
      List<RapportPmu>? rapports,
    }) =>
        EntreeResultatOfficiel(
          identite: IdentiteCoursePmu.construire(
            date: DateTime(2026, 11, 28),
            numReunion: 1,
            numCourse: 1,
          )!,
          arriveeGroupes: groupes,
          arriveeDefinitive: definitive,
          rapports: rapports ?? <RapportPmu>[],
        );

    test('H1. une arrivée définitive SANS rapport financier est RECEVABLE '
        'pour la conservation', () async {
      final e = entree(
        groupes: [
          [3],
          [1]
        ],
        definitive: true,
        rapports: const <RapportPmu>[],
      );

      expect(entreeRecevablePourConservation(e), isTrue,
          reason: '★ l\'absence de rapport ne doit PAS empêcher la conservation');
    });

    test('H2. mais elle reste NON exploitable financièrement — `estExploitable` '
        'est inchangé', () async {
      final e = entree(
        groupes: [
          [3],
          [1]
        ],
        definitive: true,
        rapports: const <RapportPmu>[],
      );

      expect(e.estExploitable, isFalse,
          reason: '★ la règle financière n\'est PAS modifiée');
      expect(entreeRecevablePourConservation(e), isTrue,
          reason: '★ les deux notions sont DISTINCTES');
    });

    test('H3. provisoire, inconnu et sans arrivée sont tous refusés', () async {
      expect(
          entreeRecevablePourConservation(entree(
              groupes: [
                [3]
              ],
              definitive: false)),
          isFalse,
          reason: 'provisoire explicite');
      expect(
          entreeRecevablePourConservation(entree(
              groupes: [
                [3]
              ],
              definitive: null)),
          isFalse,
          reason: '★ INCONNU n\'est pas définitif');
      expect(
          entreeRecevablePourConservation(entree(
              groupes: null,
              definitive: true)),
          isFalse,
          reason: 'aucune arrivée');
      expect(entreeRecevablePourConservation(null), isFalse);
    });

    test('H4. le piège `estProvisoire` est évité : null n\'est pas provisoire, '
        'mais n\'est pas définitif non plus', () async {
      final e = entree(
        groupes: [
          [3]
        ],
        definitive: null,
      );
      // Le piège documenté : `estProvisoire` vaut false pour null.
      expect(e.estProvisoire, isFalse);
      // Le prédicat, lui, teste la VALEUR : null n\'est pas `true`.
      expect(entreeRecevablePourConservation(e), isFalse);
    });
  });
}
