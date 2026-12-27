// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 2 — §3 A37 : CONTRE-ÉPREUVE « ANCIENNE COURSE APRÈS MINUIT »
//
//  DEMANDE EXPLICITE DE LA CONSIGNE :
//    « une demande concernant une ancienne course, engagée après minuit, ne
//      doit pas interroger les données de la nouvelle journée. La protection
//      de génération contre les réponses tardives ne suffit pas à démontrer
//      ce cas. »
//
//  CE QUI EST MESURÉ ICI : l'URL RÉELLEMENT DEMANDÉE au réseau, sur le chemin
//  public de production (`PmuProvider.loadEquidiaPronostics` /
//  `PmuProvider.loadParticipants`), quand la journée a déjà basculé.
//
//  Le client HTTP simulé enregistre CHAQUE URL ; aucun octet ne sort.
//  Ce fichier est une MESURE : il échoue si la requête part sur la mauvaise
//  journée. Il n'assouplit aucune assertion et ne touche à aucun seuil.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/pmu_models.dart';
import 'package:pronostic_hippique/providers/pmu_provider.dart';

/// Programme PMU du 27/12/2026 : réunion 2, course 3 (R2C3).
String _programmeJsonDu27() => jsonEncode(<String, Object?>{
      'programme': <String, Object?>{
        'reunions': <Object?>[
          <String, Object?>{
            'numOfficiel': 2,
            'statut': 'PROGRAMME',
            'hippodrome': <String, Object?>{
              'libelleCourt': 'VINCENNES',
              'code': 'VIN',
              'libelleLong': 'HIPPODROME DE VINCENNES',
            },
            'courses': <Object?>[
              <String, Object?>{
                'numReunion': 2,
                'numOrdre': 3,
                'libelle': 'PRIX A37 ANCIENNE COURSE',
                'libelleCourt': 'PRIX A37',
                'heureDepart':
                    DateTime(2026, 12, 27, 15, 0).millisecondsSinceEpoch,
                'distance': 2700,
                'discipline': 'ATTELE',
                'specialite': 'ATTELE',
                'montantPrix': 50000,
                'nombreDeclaresPartants': 9,
                'statut': 'PROGRAMME',
                'paris': <Object?>[],
              },
            ],
          },
        ],
      },
    });

/// Réponse `/pronostics` dont l'identité annoncée est celle du 27/12/2026.
Map<String, Object?> _reponseDu27({int numR = 2, int numC = 3}) =>
    <String, Object?>{
      // Midi solaire UTC du 27 : le jour parisien reste le 27.
      'dateReunion':
          DateTime.utc(2026, 12, 27, 12).millisecondsSinceEpoch,
      'numeroReunion': numR,
      'numeroCourse': numC,
      'source': 'DATAHIPPIQUE',
      'signature': 'DATAHIPPIQUE',
      'selection': <Object?>[
        <String, Object?>{'rang': 1, 'num_partant': 5, 'cote_prob': '6/1'},
        <String, Object?>{'rang': 2, 'num_partant': 2, 'cote_prob': '5/1'},
      ],
    };

/// Client qui enregistre toutes les URL demandées.
http.Client _clientEnregistreur(List<Uri> requetes, {String? corpsProno}) {
  return MockClient((http.Request request) async {
    requetes.add(request.url);
    final String chemin = request.url.path;
    if (chemin.contains('/pronostics')) {
      return http.Response(
        jsonEncode(corpsProno == null
            ? _reponseDu27()
            : jsonDecode(corpsProno) as Object),
        200,
        headers: const <String, String>{'content-type': 'application/json'},
      );
    }
    if (chemin.contains('/participants')) {
      return http.Response(
        jsonEncode(<String, Object?>{'participants': <Object?>[]}),
        200,
        headers: const <String, String>{'content-type': 'application/json'},
      );
    }
    return http.Response(
      _programmeJsonDu27(),
      200,
      headers: const <String, String>{'content-type': 'application/json'},
    );
  });
}

/// Provider construit le 27/12 à 23:50, programme du 27 réellement chargé.
Future<PmuProvider> _providerDu27(List<Uri> requetes) async {
  late PmuProvider p;
  await http.runWithClient(() async {
    p = PmuProvider();
    await p.sauvegardeTerminee();
    await p.reloadPredictions();
    // Laisse le chargement de programme du constructeur aboutir.
    await Future<void>.delayed(const Duration(milliseconds: 300));
  }, () => _clientEnregistreur(requetes));
  return p;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  tearDown(() {
    PmuProvider.horloge = DateTime.now;
  });

  // ── A37-7 ────────────────────────────────────────────────────────────────
  test('A37-7 — CONTRE-ÉPREUVE : le pronostic d\'une course du 27 demandé '
      'après minuit n\'interroge pas le 28', () async {
    PmuProvider.horloge = () => DateTime(2026, 12, 27, 23, 50);
    final List<Uri> requetes = <Uri>[];
    final PmuProvider provider = await _providerDu27(requetes);

    expect(provider.dateStr, '27122026');
    expect(provider.reunions, isNotEmpty,
        reason: 'le programme du 27 est réellement chargé');
    expect(provider.reunions.first.dateStr, '27122026',
        reason: 'la réunion porte bien la date du 27');

    final PmuCourse course = provider.reunions.first.courses.first;
    final PmuReunion reunion = provider.reunions.first;

    // ── PASSAGE DE MINUIT ────────────────────────────────────────────────
    PmuProvider.horloge = () => DateTime(2026, 12, 28, 0, 5);
    requetes.clear();

    // Demande ENGAGÉE APRÈS MINUIT, portant sur la course du 27.
    await http.runWithClient(
      () => provider.loadEquidiaPronostics(course, reunion: reunion),
      () => _clientEnregistreur(requetes),
    );

    final List<String> urls =
        requetes.map((Uri u) => u.toString()).toList(growable: false);
    // ignore: avoid_print
    print('[MESURE A37-7] URLs demandées après minuit : $urls');

    expect(urls, isNotEmpty,
        reason: '★ une requête a bien été émise (sinon la mesure est vide)');
    final bool interrogeLe28 = urls.any((String u) => u.contains('/28122026/'));
    expect(interrogeLe28, isFalse,
        reason: '★ une course du 27 ne doit JAMAIS être demandée sur la '
            'journée du 28 — URL réellement émise : $urls');
    expect(urls.any((String u) => u.contains('/27122026/')), isTrue,
        reason: '★ et elle doit l\'être sur SA journée, le 27');

    // Le cache du jour ne doit pas recevoir la donnée d\'un autre jour.
    expect(provider.equidiaCache.containsKey('R2C3'), isFalse,
        reason: '★ la donnée du 27 ne contamine pas le cache « du jour » '
            'dont la clé ne porte pas de date');

    provider.dispose();
  });

  // ── A37-8 ────────────────────────────────────────────────────────────────
  test('A37-8 — CONTRE-ÉPREUVE : les participants d\'une course du 27 '
      'demandés après minuit n\'interrogent pas le 28', () async {
    PmuProvider.horloge = () => DateTime(2026, 12, 27, 23, 50);
    final List<Uri> requetes = <Uri>[];
    final PmuProvider provider = await _providerDu27(requetes);

    final PmuCourse course = provider.reunions.first.courses.first;
    course.participantsLoaded = false;
    course.participants = const [];

    PmuProvider.horloge = () => DateTime(2026, 12, 28, 0, 5);
    requetes.clear();

    await http.runWithClient(
      () => provider.loadParticipants(course, forceReload: true),
      () => _clientEnregistreur(requetes),
    );

    final List<String> urls =
        requetes.map((Uri u) => u.toString()).toList(growable: false);
    // ignore: avoid_print
    print('[MESURE A37-8] URLs demandées après minuit : $urls');

    expect(urls, isNotEmpty,
        reason: '★ une requête a bien été émise (sinon la mesure est vide)');
    expect(urls.any((String u) => u.contains('/28122026/')), isFalse,
        reason: '★ les participants d\'une course du 27 ne doivent pas venir '
            'de la journée du 28 — URL réellement émise : $urls');
    expect(urls.any((String u) => u.contains('/27122026/')), isTrue,
        reason: '★ et ils doivent venir de SA journée, le 27');

    provider.dispose();
  });

  // ── A37-9 ────────────────────────────────────────────────────────────────
  test('A37-9 — TÉMOIN DE NON-RÉGRESSION : hors minuit, la requête reste '
      'celle de la journée courante', () async {
    PmuProvider.horloge = () => DateTime(2026, 12, 27, 23, 50);
    final List<Uri> requetes = <Uri>[];
    final PmuProvider provider = await _providerDu27(requetes);

    final PmuCourse course = provider.reunions.first.courses.first;
    // Le pipeline de démarrage peut avoir déjà rempli le cache du jour ; on le
    // libère pour que la mesure porte bien sur une requête RÉELLEMENT émise.
    provider.viderCacheEquidia();
    requetes.clear();

    await http.runWithClient(
      () => provider.loadEquidiaPronostics(course),
      () => _clientEnregistreur(requetes),
    );

    final List<String> urls =
        requetes.map((Uri u) => u.toString()).toList(growable: false);
    // ignore: avoid_print
    print('[MESURE A37-9] URLs demandées avant minuit : $urls');

    expect(urls.any((String u) => u.contains('/27122026/')), isTrue,
        reason: '★ dans la journée, l\'identité de la course EST celle du jour');
    expect(provider.equidiaCache.containsKey('R2C3'), isTrue,
        reason: '★ et le cache du jour est bien alimenté');

    provider.dispose();
  });
}
