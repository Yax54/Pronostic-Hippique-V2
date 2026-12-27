// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 2 — §3 A37 : TÉMOINS COMPORTEMENTAUX DU CACHE EQUIDIA
//
//  LES SIX TÉMOINS OBLIGATOIRES :
//    1. remplissage RÉEL du cache
//    2. passage de minuit (horloge injectée)
//    3. mêmes numéros sur deux jours distincts
//    4. réponse différée d'un jour révolu
//    5. dispose pendant une acquisition
//    6. aucune régression intra-jour
//
//  Tous passent par le chemin PUBLIC de production
//  (`PmuProvider.loadEquidiaPronostics` / `loadProgramme` / `dispose`) avec un
//  client HTTP simulé. Aucun champ privé n'est écrit de force.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/pmu_models.dart';
import 'package:pronostic_hippique/providers/pmu_provider.dart';

/// Réponse `/pronostics` bien formée pour la date annoncée.
Map<String, Object?> _reponse({
  required int numR,
  required int numC,
  required DateTime jour,
  List<int> classement = const <int>[5, 2, 7, 1, 9],
}) =>
    <String, Object?>{
      // Midi solaire UTC du jour d'identité : Paris est UTC+1/+2, donc le jour
      // calendaire parisien reste le même à toute heure.
      'dateReunion': DateTime.utc(jour.year, jour.month, jour.day, 12)
          .millisecondsSinceEpoch,
      'numeroReunion': numR,
      'numeroCourse': numC,
      'source': 'DATAHIPPIQUE',
      'signature': 'DATAHIPPIQUE',
      'selection': <Object?>[
        for (int i = 0; i < classement.length; i++)
          <String, Object?>{
            'rang': i + 1,
            'num_partant': classement[i],
            'cote_prob': '${6 - i}/1',
          },
      ],
    };

PmuCourse _course({int numR = 2, int numC = 3}) => PmuCourse(
      numReunion: numR,
      numOrdre: numC,
      libelle: 'PRIX A37 TEMOIN',
      libelleCourt: 'PRIX A37',
      heureDepart: DateTime.now().add(const Duration(hours: 5)),
      heureDepartConnue: true,
      distance: 2700,
      discipline: 'TROT_ATTELE',
      specialite: 'TROT_ATTELE',
      montantPrix: 50000,
      nombrePartants: 9,
      statut: 'PROGRAMME',
      participantsLoaded: false,
    );

http.Client _client(Map<String, Object?> Function(Uri uri) reponsePour) {
  return MockClient((http.Request request) async {
    final String chemin = request.url.path;
    if (chemin.contains('/pronostics')) {
      return http.Response(jsonEncode(reponsePour(request.url)), 200,
          headers: const <String, String>{'content-type': 'application/json'});
    }
    return http.Response(
      jsonEncode(<String, Object?>{
        'programme': <String, Object?>{'reunions': <Object?>[]},
      }),
      200,
      headers: const <String, String>{'content-type': 'application/json'},
    );
  });
}

Future<PmuProvider> _providerPret() async {
  late PmuProvider p;
  await http.runWithClient(() async {
    p = PmuProvider();
    await p.sauvegardeTerminee();
    await p.reloadPredictions();
  }, () => _client((_) => <String, Object?>{}));
  return p;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    PmuProvider.horloge = DateTime.now;
  });

  tearDown(() {
    PmuProvider.horloge = DateTime.now;
  });

  // ── 1 ────────────────────────────────────────────────────────────────────
  test('A37-1 — remplissage RÉEL du cache par le chemin public', () async {
    final DateTime jour = DateTime.now();
    final PmuProvider provider = await _providerPret();

    final EquidiaPronostics? prono = await http.runWithClient(
      () => provider.loadEquidiaPronostics(_course()),
      () => _client((_) => _reponse(numR: 2, numC: 3, jour: jour)),
    );

    expect(prono, isNotNull, reason: 'le pronostic est rendu');
    expect(prono!.selections.length, 5);
    expect(provider.equidiaCache.containsKey('R2C3'), isTrue,
        reason: '★ le cache est réellement rempli, sous la clé R{r}C{c}');
    expect(provider.equidiaCache['R2C3']!.selections.first.numPartant, 5);
    provider.dispose();
  });

  // ── 2 ────────────────────────────────────────────────────────────────────
  test('A37-2 — passage de minuit : le cache est vidé et la date change',
      () async {
    final DateTime jour1 = DateTime(2026, 12, 27, 23, 50);
    PmuProvider.horloge = () => jour1;

    final PmuProvider provider = await _providerPret();
    expect(provider.dateStr, '27122026');

    await http.runWithClient(
      () => provider.loadEquidiaPronostics(_course()),
      () => _client((_) => _reponse(numR: 2, numC: 3, jour: jour1)),
    );
    expect(provider.equidiaCache, isNotEmpty,
        reason: 'TÉMOIN : le cache est peuplé avant minuit');

    // Passage de minuit : l'horloge avance.
    PmuProvider.horloge = () => DateTime(2026, 12, 28, 0, 5);

    // Toute charge concernée rebascule le contexte journalier.
    await http.runWithClient(
      () => provider.loadProgramme(refresh: true),
      () => _client((_) => _reponse(numR: 2, numC: 3, jour: jour1)),
    );
    await Future<void>.delayed(const Duration(milliseconds: 100));

    expect(provider.dateStr, '28122026',
        reason: '★ le contexte journalier est RÉELLEMENT mis à jour');
    expect(provider.equidiaCache, isEmpty,
        reason: '★ le cache de la veille est vidé au changement de journée');
    provider.dispose();
  });

  // ── 3 ────────────────────────────────────────────────────────────────────
  test('A37-3 — mêmes numéros sur deux jours : la clé ne mélange pas les jours',
      () async {
    final DateTime jour1 = DateTime(2026, 12, 27, 23, 40);
    PmuProvider.horloge = () => jour1;

    final PmuProvider provider = await _providerPret();
    await http.runWithClient(
      () => provider.loadEquidiaPronostics(_course()),
      () => _client((_) => _reponse(numR: 2, numC: 3, jour: jour1,
          classement: const <int>[5, 2, 7, 1, 9])),
    );
    final EquidiaPronostics j1 = provider.equidiaCache['R2C3']!;

    PmuProvider.horloge = () => DateTime(2026, 12, 28, 0, 10);
    final EquidiaPronostics? j2 = await http.runWithClient(
      () => provider.loadEquidiaPronostics(_course()),
      // Le lendemain, la MÊME course R2C3 publie un classement différent.
      () => _client((_) => _reponse(numR: 2, numC: 3, jour: jour1,
          classement: const <int>[9, 8, 3, 1, 4])),
    );

    expect(j2, isNotNull,
        reason: 'la course du nouveau jour est bien acquise');
    expect(j1.selections.first.numPartant, 5);
    expect(j2!.selections.first.numPartant, 9,
        reason: '★ le pronostic du 28 n\'est PAS celui du 27 : le cache a été '
            'vidé, la seconde acquisition a réellement eu lieu');
    provider.dispose();
  });

  // ── 4 ────────────────────────────────────────────────────────────────────
  test('A37-4 — réponse DIFFÉRÉE d\'un jour révolu : jamais dans le cache',
      () async {
    final DateTime jour1 = DateTime(2026, 12, 27, 23, 55);
    PmuProvider.horloge = () => jour1;

    final PmuProvider provider = await _providerPret();

    // La réponse HTTP est retenue jusqu'à ce que le test la libère.
    final Completer<void> libere = Completer<void>();
    final http.Client lent = MockClient((http.Request request) async {
      final String chemin = request.url.path;
      if (chemin.contains('/pronostics')) {
        await libere.future;
        return http.Response(
          jsonEncode(_reponse(numR: 2, numC: 3, jour: jour1)),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      }
      return http.Response(
        jsonEncode(<String, Object?>{
          'programme': <String, Object?>{'reunions': <Object?>[]},
        }),
        200,
        headers: const <String, String>{'content-type': 'application/json'},
      );
    });

    await http.runWithClient(() async {
      final Future<EquidiaPronostics?> acquisition =
          provider.loadEquidiaPronostics(_course());
      await Future<void>.delayed(const Duration(milliseconds: 20));

      // ★ PENDANT l'acquisition, le jour change : la génération est incrémentée.
      PmuProvider.horloge = () => DateTime(2026, 12, 28, 0, 2);
      await provider.loadProgramme(refresh: true);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      // La réponse de la VEILLE arrive maintenant.
      libere.complete();
      final EquidiaPronostics? prono = await acquisition;

      expect(provider.dateStr, '28122026');
      expect(provider.equidiaCache, isEmpty,
          reason: '★ la réponse du 27 ne repeuple PAS le cache du 28');
      expect(prono, isNull,
          reason: '★ et elle n\'est pas RESTITUÉE à un consommateur : elle '
              'appartient à un jour révolu');
    }, () => lent);

    provider.dispose();
  });

  // ── 5 ────────────────────────────────────────────────────────────────────
  test('A37-5 — dispose pendant une acquisition : aucune écriture, aucune '
      'notification', () async {
    final DateTime jour = DateTime.now();
    final PmuProvider provider = await _providerPret();

    // ⚠️ HARNAIS : le démarrage du provider (chargement du programme puis des
    //    participants, lancés en arrière-plan) peut encore émettre une
    //    notification APRÈS le retour de `_providerPret()`. On laisse cette
    //    file se vider AVANT d'armer le compteur, sinon on compterait une
    //    notification de démarrage et non celle du `dispose`.
    await Future<void>.delayed(const Duration(milliseconds: 200));

    int notifications = 0;
    provider.addListener(() => notifications++);
    final int avant = notifications;

    final Completer<void> libere = Completer<void>();
    final http.Client lent = MockClient((http.Request request) async {
      final String chemin = request.url.path;
      if (chemin.contains('/pronostics')) {
        await libere.future;
        return http.Response(
          jsonEncode(_reponse(numR: 2, numC: 3, jour: jour)),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      }
      return http.Response(
        jsonEncode(<String, Object?>{
          'programme': <String, Object?>{'reunions': <Object?>[]},
        }),
        200,
        headers: const <String, String>{'content-type': 'application/json'},
      );
    });

    await http.runWithClient(() async {
      final Future<EquidiaPronostics?> acquisition =
          provider.loadEquidiaPronostics(_course());
      await Future<void>.delayed(const Duration(milliseconds: 20));

      // Destruction PENDANT l'acquisition.
      provider.dispose();
      libere.complete();

      final EquidiaPronostics? prono = await acquisition;
      expect(prono, isNull,
          reason: '★ une acquisition terminée sur un provider détruit n\'est '
              'pas rendue');
      expect(notifications, avant,
          reason: '★ aucun notifyListeners() après dispose (l\'ajout de '
              'listener au provider détruit lève dans Flutter : il n\'a pas '
              'été appelé)');
    }, () => lent);
  });

  // ── 6 ────────────────────────────────────────────────────────────────────
  test('A37-6 — aucune régression intra-jour : le cache sert toujours',
      () async {
    final DateTime jour = DateTime(2026, 12, 27, 10, 0);
    PmuProvider.horloge = () => jour;

    final PmuProvider provider = await _providerPret();

    int appelsReseau = 0;
    final http.Client compteur = MockClient((http.Request request) async {
      final String chemin = request.url.path;
      if (chemin.contains('/pronostics')) {
        appelsReseau++;
        return http.Response(
          jsonEncode(_reponse(numR: 2, numC: 3, jour: jour)),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      }
      return http.Response(
        jsonEncode(<String, Object?>{
          'programme': <String, Object?>{'reunions': <Object?>[]},
        }),
        200,
        headers: const <String, String>{'content-type': 'application/json'},
      );
    });

    await http.runWithClient(() async {
      final EquidiaPronostics? a =
          await provider.loadEquidiaPronostics(_course());
      final EquidiaPronostics? b =
          await provider.loadEquidiaPronostics(_course());

      expect(a, isNotNull);
      expect(b, isNotNull);
      expect(identical(a, b) || a!.selections.first.numPartant == b!.selections.first.numPartant,
          isTrue);
      expect(appelsReseau, 1,
          reason: '★ MÊME JOUR : le second appel est servi par le cache, '
              'une seule requête réseau');
    }, () => compteur);

    provider.dispose();
  });
}
