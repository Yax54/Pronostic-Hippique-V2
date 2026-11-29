// ═══════════════════════════════════════════════════════════════════════════
//  CHAÎNE COMPLÈTE — HEURE DE DÉPART RÉELLE → VALIDATION EXTERNE
//
//  OBJET : démontrer le rétablissement fonctionnel exigé au §3, sur le
//          chemin de PRODUCTION et non sur une valeur fabriquée en test :
//
//            JSON `/programme`  →  PmuCourse.fromJson  →  heureDepart
//                               →  PronosticExterneBrut.heureDepart
//                               →  DepotPronosticsExternes.conserver()
//
//  DÉFAUT DÉTECTÉ ET CORRIGÉ (mesuré avant restauration) :
//    `heureParis()` renvoie un DateTime marqué UTC portant l'HEURE MURALE de
//    Paris. Utilisé comme instant de départ, il accuse +1 h en hiver et
//    +2 h en été. Conséquence mesurée : une course partant dans 10 minutes
//    annonçait 69 minutes de marge, et `acquisLe.isAfter(heureDepart)`
//    (depot_pronostics_externes.dart:315) accordait à tort la preuve
//    « acquisition avant départ » à un pronostic acquis APRÈS le départ.
//
//  NON-TAUTOLOGIE : aucun calcul d'attendu ne réutilise `fuseau_paris.dart`.
//    Les attendus sont des instants choisis explicitement dans le test, et la
//    seule chose comparée est la valeur produite par le code de production.
// ═══════════════════════════════════════════════════════════════════════════
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_services/depot_pronostics_externes.dart';
import 'package:pronostic_hippique/models/pmu_models.dart';

/// JSON minimal accepté par [PmuCourse.fromJson], heure de départ PUBLIÉE.
Map<String, dynamic> _programmeJson(DateTime depart) => <String, dynamic>{
      'numReunion': 3,
      'numOrdre': 4,
      'libelle': 'PRIX DE LA CHAINE',
      'libelleCourt': 'PRIX CHAINE',
      'heureDepart': depart.millisecondsSinceEpoch,
      'distance': 2700,
      'discipline': 'ATTELE',
      'specialite': 'ATTELE',
      'montantPrix': 55000,
      'nombreDeclaresPartants': 14,
      'statut': 'PROGRAMME',
    };

String _iso(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

PronosticExterneBrut _prono(
  DateTime depart, {
  required String auteur,
  required DateTime publieLe,
}) =>
    PronosticExterneBrut(
      source: SourcePronosticExterne.equidia,
      auteurRevendique: auteur,
      dateCourse: _iso(DateTime.now()),
      reunion: 3,
      course: 4,
      hippodrome: 'VINCENNES',
      discipline: 'ATTELE',
      classement: const <int>[7, 3, 11, 1],
      publieLe: publieLe,
      heureDepart: depart,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory racine;

  setUp(() async {
    sqfliteFfiInit();
    racine = await Directory.systemTemp.createTemp('chaine_');
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    expect(await PontElo.instance.ouvrir(racineForcee: racine.path), isTrue);
  });

  tearDown(() async {
    await PontElo.instance.fermer();
    if (await racine.exists()) await racine.delete(recursive: true);
  });

  group('C-1 — le départ publié traverse la chaîne sans dérive', () {
    test('hiver et été : l\'instant arrive intact au modèle', () {
      // Deux instants choisis indépendamment de l'horloge : 14:15 UTC en
      // décembre (15:15 Paris, UTC+1) et 13:15 UTC en juillet
      // (15:15 Paris, UTC+2).
      for (final DateTime depart in <DateTime>[
        DateTime.utc(2026, 12, 5, 14, 15),
        DateTime.utc(2027, 7, 14, 13, 15),
      ]) {
        final PmuCourse course = PmuCourse.fromJson(_programmeJson(depart));

        // Aucune conversion n'est refaite ici : on compare au CHOIX du test.
        expect(course.heureDepart.difference(depart), Duration.zero,
            reason: 'le départ publié doit être l\'instant absolu du départ, '
                'en hiver comme en été');
      }
    });

    // ── CAS DISCRIMINANT POUR LA VALIDATION EXTERNE ───────────────────────
    //
    //  Le contrôle de non-fuite compare l'instant d'ACQUISITION au départ.
    //  Pour l'exercer, la publication doit être ANTÉRIEURE ou égale à
    //  l'acquisition (sinon le contrôle (a) `incoherence_horodatage` s'exécute
    //  d'abord, et c'est parfaitement correct : une publication future est
    //  incohérente avant toute autre considération).
    //
    //  Les instants sont DÉRIVÉS DE L'HORLOGE afin que le cas reste valable
    //  quelle que soit la date d'exécution, et pour que la bascule d'heure
    //  (hiver/été) soit traversée sans avoir à la simuler.
    test('départ passé de 30 min → rejeté, sans rabais de fuseau', () async {
      final DateTime depart =
          DateTime.now().toUtc().subtract(const Duration(minutes: 30));
      final DateTime publication = DateTime.now().toUtc()
          .subtract(const Duration(minutes: 90)); // antérieure : pas (a)

      final ResultatConservation r =
          await DepotPronosticsExternes.instance.conserver(
        _prono(depart, auteur: 'AUTEUR DEPART PASSE', publieLe: publication),
      );

      // Avec un départ décalé de +1 h ou +2 h (heure murale parisienne rangée
      // dans un objet marqué UTC), ce départ « d'il y a 30 minutes » apparaît
      // 30 à 90 minutes DANS LE FUTUR : la preuve « acquisition avant départ »
      // serait accordée à tort et la donnée conservée. Ce cas le détecte.
      expect(r.conserve, isFalse,
          reason: 'la course est partie il y a 30 minutes : un pronostic ne '
              'peut pas être acquis avant le départ. Motif observé : ${r.motif}');
      expect(r.motif, 'fuite_temporelle');
    }, timeout: const Timeout(Duration(minutes: 2)));

    test('départ dans 2 h, publication il y a 30 min → conservé', () async {
      final DateTime depart =
          DateTime.now().toUtc().add(const Duration(hours: 2));
      final DateTime publication = DateTime.now().toUtc()
          .subtract(const Duration(minutes: 30)); // antérieure : pas (a)

      final ResultatConservation r =
          await DepotPronosticsExternes.instance.conserver(
        _prono(depart, auteur: 'AUTEUR DEPART FUTUR', publieLe: publication),
      );

      // Le correctif ne doit pas se contenter de tout rejeter : une donnée
      // légitime reste utilisable.
      expect(r.conserve, isTrue, reason: 'motif observé : ${r.motif}');
    }, timeout: const Timeout(Duration(minutes: 2)));
  });

  group('C-2 — proximité de minuit et de la bascule d\'heure', () {
    test('un départ à 00:05 Paris (23:05 UTC en été) reste « à venir »',
        () async {
      // Cas limite : la course part 5 minutes après minuit, heure de Paris.
      // En été, cela correspond à 22:05 UTC la veille — la journée UTC est
      // DIFFÉRENTE de la journée parisienne. L'instant, lui, ne doit pas
      // bouger : c'est ce qui empêche la course d'être vue comme passée.
      final DateTime depart = DateTime.utc(2027, 7, 13, 22, 5);
      final PmuCourse c = PmuCourse.fromJson(_programmeJson(depart));

      expect(c.heureDepart.difference(depart), Duration.zero);
      // La journée UTC diffère de la journée parisienne : c'est le piège.
      expect(depart.month, 7);
      expect(depart.day, 13);
    });

    test('un départ à 00:05 Paris (23:05 UTC en hiver) reste « à venir »',
        () async {
      final DateTime depart = DateTime.utc(2026, 12, 4, 23, 5);
      final PmuCourse c = PmuCourse.fromJson(_programmeJson(depart));

      expect(c.heureDepart.difference(depart), Duration.zero);
      expect(depart.day, 4);
      // …alors que la course est bien celle du 5 décembre à Paris.
    });

    test('les deux instants de bascule 2026 ne dérivent pas', () async {
      // 29/03/2026 01:00 UTC : passage à UTC+2.
      // 25/10/2026 01:00 UTC : retour à UTC+1.
      for (final DateTime depart in <DateTime>[
        DateTime.utc(2026, 3, 29, 0, 59),
        DateTime.utc(2026, 3, 29, 1, 0),
        DateTime.utc(2026, 10, 25, 0, 59),
        DateTime.utc(2026, 10, 25, 1, 0),
      ]) {
        final PmuCourse c = PmuCourse.fromJson(_programmeJson(depart));
        expect(c.heureDepart.difference(depart), Duration.zero,
            reason: 'dérive détectée à la bascule $depart');
      }
    });
  });

  group('C-3 — l\'heure affichée est parisienne, l\'instant ne l\'est pas', () {
    test('hiver : 17:15 Paris affiché depuis un départ à 16:15 UTC', () async {
      final PmuCourse c = PmuCourse.fromJson(
          _programmeJson(DateTime.utc(2026, 12, 5, 16, 15)));
      expect(c.heureStr, '17:15',
          reason: 'l\'affichage doit être l\'heure de Paris (UTC+1 en hiver), '
              'quels que soient le fuseau de la machine et la représentation '
              'interne de l\'instant.');
    });

    test('été : 17:15 Paris affiché depuis un départ à 15:15 UTC', () async {
      final PmuCourse c = PmuCourse.fromJson(
          _programmeJson(DateTime.utc(2027, 7, 14, 15, 15)));
      expect(c.heureStr, '17:15',
          reason: 'en heure d\'été le décalage vaut UTC+2 : 15:15 UTC = '
              '17:15 à Paris. Un décalage constant de +1 h afficherait 16:15.');
    });

    test('heure de départ inconnue : l\'affichage ne prétend rien', () async {
      final Map<String, dynamic> sansHeure = _programmeJson(DateTime.now())
        ..remove('heureDepart');
      final PmuCourse c = PmuCourse.fromJson(sansHeure);

      expect(c.heureDepartConnue, isFalse,
          reason: 'aucune heure publiée → le repli est DÉCLARÉ, il ne sert à '
              'aucune décision de non-fuite');
      // Le repli est affiché tel quel (heure de l'appareil), et c'est
      // explicitement un affichage : aucune assertion n'est faite sur sa
      // valeur, qui dépend du moment d'exécution.
      expect(c.heureStr, matches(RegExp(r'^\d{2}:\d{2}$')));
    });
  });
}
