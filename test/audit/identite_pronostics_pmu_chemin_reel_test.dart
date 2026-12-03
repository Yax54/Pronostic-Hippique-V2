// ═══════════════════════════════════════════════════════════════════════════
//  CONTRÔLE D'IDENTITÉ DES PRONOSTICS EXTERNES PMU — PREUVE PAR LE CHEMIN RÉEL
//
//  OBJET : démontrer, sans reproduire la logique du contrôle, que
//          `PmuProvider._conserverPronostic` ACCEPTE le pronostic de la course
//          demandée et REFUSE celui d'une autre course ou d'une autre journée.
//
//  ── LE CHEMIN EXERCÉ EST LE CHEMIN DE PRODUCTION ──────────────────────────
//      PmuProvider.loadPronosticsExternes()      ← appelé par loadProgramme()
//        → PmuProvider.loadEquidiaPronostics()
//          → PmuApiService.fetchPronostics()      ← injecté : MockClient
//          → PmuProvider._conserverPronostic()    ← LE CONTRÔLE, inchangé
//            → DepotPronosticsExternes.conserver()
//              → table `pronostics` (SQLite)
//
//  Aucune règle de contrôle n'est recopiée ici. Le test ne fournit que des
//  RÉPONSES API et LIT ce qui a été réellement persisté. Si le contrôle change,
//  ce fichier change de résultat : il n'est pas tautologique.
//
//  ── LES DONNÉES SONT DATÉES PAR RAPPORT À L'HORLOGE RÉELLE ────────────────
//  ⚠️ DÉFAUT DE MESURE CORRIGÉ ICI, ET IL FAUT LE DIRE : ma première version
//     utilisait des départs figés au 28/11/2026 11:00 UTC. L'horloge du
//     sandbox étant au 29/11/2026, ces courses étaient déjà PARTIES, et le
//     filtre légitime `c.heureDepart.isBefore(maintenant)` les a écartées
//     AVANT tout appel réseau : zéro acquisition. Le test échouait donc sur
//     ma donnée, pas sur le produit. Les départs sont désormais calculés
//     dans le FUTUR de l'horloge réelle, et la date de réunion est dérivée de
//     la date que le provider va réellement demander.
//
//    • POSITIF : la course, la réunion et la date sont celles du programme
//      réellement chargé.
//    • NÉGATIFS : ce sont des DONNÉES DE TEST, explicitement marquées. Elles
//      ne prétendent pas être publiées par la source : elles décrivent une
//      réponse « d'une autre course » / « d'une autre journée ».
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/providers/pmu_provider.dart';
import 'package:pronostic_hippique/utils/fuseau_paris.dart' as fuseau;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Classement RÉELLEMENT publié par l'endpoint PMU pour R1C4 du 28/11/2026.
/// (Mesure reproduite dans `test/audit/chaine_pronostic_datahippique_test.dart`,
/// constante `kClassementDatahippique`.)
const List<int> kClassementAuthentique = <int>[
  7,
  10,
  12,
  9,
  1,
  15,
  4,
  5,
  3,
  8,
  6,
  11,
  13,
  16,
  2
];

/// Date que `PmuProvider` calcule dans son constructeur : `JJMMAAAA`, à partir
/// des champs LOCAUX de `DateTime.now()` (`_todayDateStr`, l.80). On la
/// reproduit pour construire une réponse cohérente, sans la supposer.
String _dateStrCommeLeProvider() {
  final DateTime now = DateTime.now();
  return '${now.day.toString().padLeft(2, '0')}'
      '${now.month.toString().padLeft(2, '0')}'
      '${now.year}';
}

/// Minuit du JOUR DE COURSE à Paris, en millisecondes — c'est EXACTEMENT la
/// sémantique de `dateReunion` publié par la source.
///
/// On n'invente pas de décalage : l'offset est obtenu par la fonction validée
/// `decalageParisDepuisUtc`, évaluée à MIDI du jour visé (très loin des 01:00
/// UTC de bascule, donc sans ambiguïté possible).
int _minuitParisMs(String ddmmyyyy, {int decalageJours = 0}) {
  final int jour = int.parse(ddmmyyyy.substring(0, 2));
  final int mois = int.parse(ddmmyyyy.substring(2, 4));
  final int annee = int.parse(ddmmyyyy.substring(4, 8));
  final DateTime midi = DateTime.utc(annee, mois, jour, 12);
  final Duration offset = fuseau.decalageParisDepuisUtc(midi);
  final DateTime minuit = DateTime.utc(annee, mois, jour).subtract(offset);
  return minuit.add(Duration(days: decalageJours)).millisecondsSinceEpoch;
}

/// Instant de départ RÉELLEMENT dans le futur de l'horloge courante.
/// Sans cela, `loadPronosticsExternes` écarte légitimement la course.
int _departFuturMs() =>
    DateTime.now().add(const Duration(hours: 3)).millisecondsSinceEpoch;

/// Programme PMU minimal conforme au contrat de `PmuApiService.fetchProgramme`.
///
/// Une seule réunion française (R1), deux courses (C1 et C4). Les deux courses
/// sont nécessaires : `loadPronosticsExternes` itère sur TOUTES les courses du
/// programme, donc les cas négatifs sont éprouvés sur les deux.
String _programmeJson({required int heureDepart}) =>
    jsonEncode(<String, Object?>{
      'programme': <String, Object?>{
        'reunions': <Object?>[
          <String, Object?>{
            'numOfficiel': 1,
            'hippodrome': <String, Object?>{
              'libelleCourt': 'VINCENNES',
              'code': 'VIN',
              'libelleLong': 'HIPPODROME DE VINCENNES',
            },
            'courses': <Object?>[
              for (final int numC in <int>[1, 4])
                <String, Object?>{
                  'numReunion': 1,
                  'numOrdre': numC,
                  'libelle': 'Prix de mesure C$numC',
                  'libelleCourt': 'Prix de mesure C$numC',
                  'heureDepart': heureDepart,
                  'distance': 2700,
                  'discipline': 'ATTELE',
                  'specialite': 'ATTELE',
                  'montantPrix': 50000,
                  'nombreDeclaresPartants': 16,
                  'statut': 'PROGRAMME',
                },
            ],
          },
        ],
      },
    });

/// Réponse de l'endpoint `/pronostics`, au format EXACT mesuré sur la source :
/// clés racine `dateReunion`, `numeroReunion`, `numeroCourse`, `source`,
/// `signature`, `selection`. Aucun horodatage de publication n'existe.
String _pronosticsJson({
  required int numR,
  required int numC,
  required int dateReunion,
  required List<int> classement,
}) =>
    jsonEncode(<String, Object?>{
      'dateReunion': dateReunion,
      'numeroReunion': numR,
      'numeroCourse': numC,
      'source': 'DATAHIPPIQUE',
      'signature': 'DATAHIPPIQUE',
      // ⚠️ NOM DE CLÉ EXACT DU CONTRAT : `num_partant` (avec souligné), tel que
      //    `EquidiaSelection.fromJson` le lit (pmu_models.dart:554). Une clé
      //    `numPartant` produirait silencieusement `numPartant = 0`, donc un
      //    classement VIDE, donc un refus pour « classement vide » — un faux
      //    négatif qui accuserait le produit à tort. Défaut de mesure corrigé.
      'selection': <Object?>[
        for (int i = 0; i < classement.length; i++)
          <String, Object?>{'rang': i + 1, 'num_partant': classement[i]},
      ],
    });

/// Numéro de réunion / course déduit de l'URL réellement appelée.
/// Ne suppose aucun ordre d'appel : c'est la requête qui fait foi.
({int numR, int numC}) _identifiantsDemandes(Uri url) {
  final List<String> seg = url.pathSegments;
  final int iR = seg.indexWhere((String s) => s.startsWith('R'));
  final int iC = seg.indexWhere((String s) => s.startsWith('C'));
  return (
    numR: iR >= 0 ? (int.tryParse(seg[iR].substring(1)) ?? 0) : 0,
    numC: iC >= 0 ? (int.tryParse(seg[iC].substring(1)) ?? 0) : 0,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory racine;
  int compteurScenario = 0;

  setUpAll(() async {
    sqfliteFfiInit();
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    racine = await Directory.systemTemp.createTemp('identite_pmu_');
  });

  /// Ouvre un dépôt SQLite NEUF (table `pronostics` vide) et exécute le
  /// pipeline réel d'acquisition externe sur un client HTTP simulé.
  Future<void> executerAcquisition({
    required String Function(Uri url) reponsePronostics,
  }) async {
    await PontElo.instance.fermer();
    final Directory dossier =
        await Directory('${racine.path}/scenario_${compteurScenario++}')
            .create(recursive: true);
    final bool ouvert =
        await PontElo.instance.ouvrir(racineForcee: dossier.path);
    expect(ouvert, isTrue,
        reason: 'le dépôt doit s\'ouvrir sur une racine neuve');

    final DepotSqlite depot = PontElo.instance.depotPourSauvegarde!;
    expect(await depot.compterPronostics(), 0,
        reason: 'TÉMOIN : aucune ligne de pronostic ne doit préexister');

    SharedPreferences.setMockInitialValues(<String, Object>{});

    final int depart = _departFuturMs();
    final http.Client client = MockClient((http.Request request) async {
      final String chemin = request.url.path;
      if (chemin.contains('/participants')) {
        return http.Response(
          jsonEncode(<String, Object?>{'participants': <Object?>[]}),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      }
      if (chemin.contains('/pronostics')) {
        return http.Response(reponsePronostics(request.url), 200,
            headers: const <String, String>{
              'content-type': 'application/json'
            });
      }
      return http.Response(_programmeJson(heureDepart: depart), 200,
          headers: const <String, String>{'content-type': 'application/json'});
    });

    await http.runWithClient(() async {
      // Le constructeur déclenche `loadProgramme()`, qui enchaîne
      // `loadAllFrenchParticipants()` puis `loadPronosticsExternes()`.
      PmuProvider();
      await Future<void>.delayed(const Duration(milliseconds: 700));
    }, () => client);
  }

  group('I — contrôle d\'identité date + réunion + course (chemin réel)', () {
    test('I-1 bonne date, bonne réunion, bonne course → ACCEPTATION', () async {
      final String dateStr = _dateStrCommeLeProvider();
      final int minuitParis = _minuitParisMs(dateStr);
      // ignore: avoid_print
      print('[I-1] dateStr demandée = $dateStr | dateReunion = $minuitParis');

      await executerAcquisition(
        reponsePronostics: (Uri url) {
          final ({int numR, int numC}) id = _identifiantsDemandes(url);
          return _pronosticsJson(
            numR: id.numR,
            numC: id.numC,
            dateReunion: minuitParis,
            classement: kClassementAuthentique,
          );
        },
      );

      final DepotSqlite depot = PontElo.instance.depotPourSauvegarde!;
      final int nb = await depot.compterPronostics();
      // ignore: avoid_print
      print('[I-1] lignes persistées = $nb');

      expect(nb, 2,
          reason: 'I-1 : les DEUX courses du programme (C1 et C4) reçoivent '
              'une réponse conforme à leur identité : les deux doivent être '
              'CONSERVÉES, aucune refusée');

      // Aucune ligne ne porte une autre identité que celle demandée.
      final String dateIso = '${dateStr.substring(4, 8)}-'
          '${dateStr.substring(2, 4)}-${dateStr.substring(0, 2)}';
      final List<String> contenus =
          await depot.chargerPronosticsParDate(dateIso);
      final Set<int> courses = <int>{};
      for (final String c in contenus) {
        final Map<String, dynamic> m = jsonDecode(c) as Map<String, dynamic>;
        expect(m['dateCourse'], dateIso,
            reason: 'I-1 : toute ligne conservée porte la date demandée');
        expect(m['reunion'], 1,
            reason: 'I-1 : toute ligne conservée porte la réunion demandée');
        expect(m['classement'], kClassementAuthentique,
            reason: 'I-1 : le classement authentique est conservé tel quel');
        courses.add((m['course'] as num).toInt());
      }
      // ignore: avoid_print
      print('[I-1] courses conservées = $courses');
      expect(courses, <int>{1, 4},
          reason: 'I-1 : exactement les courses demandées, aucune autre');
    });

    test('I-2 mauvaise DATE (J+1), même réunion, même course → REFUS',
        () async {
      final String dateStr = _dateStrCommeLeProvider();
      // ⚠️ DONNÉE DE TEST : dateReunion décalée d'un jour.
      final int minuitLendemain = _minuitParisMs(dateStr, decalageJours: 1);
      // ignore: avoid_print
      print('[I-2] dateStr demandée = $dateStr | dateReunion ANNONCÉE = J+1');

      await executerAcquisition(
        reponsePronostics: (Uri url) {
          final ({int numR, int numC}) id = _identifiantsDemandes(url);
          return _pronosticsJson(
            numR: id.numR,
            numC: id.numC,
            dateReunion: minuitLendemain,
            classement: kClassementAuthentique,
          );
        },
      );

      final DepotSqlite depot = PontElo.instance.depotPourSauvegarde!;
      final int nb = await depot.compterPronostics();
      // ignore: avoid_print
      print('[I-2] lignes persistées = $nb  (attendu 0)');

      expect(nb, 0,
          reason: 'I-2 : une réponse dont dateReunion ne correspond pas à la '
              'date demandée doit être REFUSÉE — RIEN ne doit être écrit, '
              'ni sous la bonne date, ni sous la mauvaise');
    });

    test('I-3 bonne date, MAUVAISE réunion → REFUS', () async {
      final String dateStr = _dateStrCommeLeProvider();
      final int minuitParis = _minuitParisMs(dateStr);

      await executerAcquisition(
        reponsePronostics: (Uri url) {
          final ({int numR, int numC}) id = _identifiantsDemandes(url);
          return _pronosticsJson(
            // ⚠️ DONNÉE DE TEST : réunion 2 annoncée, réunion 1 demandée.
            numR: 2,
            numC: id.numC,
            dateReunion: minuitParis,
            classement: kClassementAuthentique,
          );
        },
      );

      final DepotSqlite depot = PontElo.instance.depotPourSauvegarde!;
      final int nb = await depot.compterPronostics();
      // ignore: avoid_print
      print('[I-3] lignes persistées = $nb  (attendu 0)');

      expect(nb, 0,
          reason: 'I-3 : une réponse portant une autre réunion doit être '
              'REFUSÉE — la date seule ne suffit pas à identifier une course');
    });

    test('I-4 bonne date, bonne réunion, MAUVAISE course → REFUS', () async {
      final String dateStr = _dateStrCommeLeProvider();
      final int minuitParis = _minuitParisMs(dateStr);

      await executerAcquisition(
        reponsePronostics: (Uri url) {
          final ({int numR, int numC}) id = _identifiantsDemandes(url);
          return _pronosticsJson(
            numR: id.numR,
            // ⚠️ DONNÉE DE TEST : la course annoncée est toujours la 9,
            // alors que les courses demandées sont la 1 et la 4.
            numC: 9,
            dateReunion: minuitParis,
            classement: kClassementAuthentique,
          );
        },
      );

      final DepotSqlite depot = PontElo.instance.depotPourSauvegarde!;
      final int nb = await depot.compterPronostics();
      // ignore: avoid_print
      print('[I-4] lignes persistées = $nb  (attendu 0)');

      expect(nb, 0,
          reason: 'I-4 : une réponse portant une autre course doit être '
              'REFUSÉE — elle ne doit être rattachée à AUCUNE course');
    });

    test('I-5 un pronostic refusé n\'est jamais associé à une autre course',
        () async {
      final String dateStr = _dateStrCommeLeProvider();
      final int minuitParis = _minuitParisMs(dateStr);

      // Scénario mixte : la réponse n'est CORRECTE que pour C4. Elle doit être
      // conservée pour C4 et refusée pour C1 — sans jamais glisser d'identité.
      await executerAcquisition(
        reponsePronostics: (Uri url) {
          // La réponse annonce TOUJOURS R1C4, quel que soit l'appelant : c'est
          // tout l'intérêt du scénario. Les identifiants demandés ne sont donc
          // délibérément pas lus ici.
          return _pronosticsJson(
            numR: 1,
            numC: 4,
            dateReunion: minuitParis,
            classement: kClassementAuthentique,
          );
        },
      );

      final DepotSqlite depot = PontElo.instance.depotPourSauvegarde!;
      final int nb = await depot.compterPronostics();
      // ignore: avoid_print
      print('[I-5] lignes persistées = $nb  (attendu 1 : C4 seulement)');

      expect(nb, 1,
          reason: 'I-5 : sur deux courses interrogées, une seule réponse est '
              'conforme — elle doit produire UNE ligne, pas deux');

      final String dateIso = '${dateStr.substring(4, 8)}-'
          '${dateStr.substring(2, 4)}-${dateStr.substring(0, 2)}';
      final List<String> contenus =
          await depot.chargerPronosticsParDate(dateIso);
      for (final String c in contenus) {
        final Map<String, dynamic> m = jsonDecode(c) as Map<String, dynamic>;
        expect(m['course'], 4,
            reason: 'I-5 : la seule course qui peut porter ce pronostic est '
                'C4, celle que la réponse annonce réellement');
        expect(m['reunion'], 1);
        expect(m['dateCourse'], dateIso);
      }
    });
  });
}
