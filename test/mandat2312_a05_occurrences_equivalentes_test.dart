// ═══════════════════════════════════════════════════════════════════════════
//  MANDAT 23/12/2026 — CONSTAT A05 (SECONDE PASSE) : OCCURRENCES ÉQUIVALENTES
//
//  ── POURQUOI CE FICHIER EXISTE ────────────────────────────────────────────
//
//  Le contrôle indépendant du commit `d754740` a relevé que le décodage
//  permissif de `ia_memory_service.dart` (l.8169 et 8192–8195) appliquait
//  `toInt()` AVANT la validation : `1.8` devenait 1 (réussite FABRIQUÉE),
//  `0.7` devenait 0 (échec fabriqué). Cette seconde passe corrige ce point
//  ET les occurrences ÉQUIVALENTES trouvées par balayage systématique des
//  `toInt()` placés en comparaison.
//
//  Deux occurrences de production sont prouvées ici :
//
//   1. `lib/services/persistance_t0.dart` (l.764)
//        `if (rang is! num || rang.toInt() != attendu.rangInitial)`
//        Un rang DÉCIMAL stocké (3.7) était déclaré égal au rang attendu 3 :
//        l'instantané T₀ était déclaré COHÉRENT alors que sa colonne disait
//        autre chose que son contenu. After : la valeur numérique EXACTE est
//        comparée, l'écart est nommé ⇒ la relecture est REFUSÉE.
//
//   2. `lib/services/arrivee_officielle_service.dart` (l.1246)
//        `if (version is num && version.toInt() > kArriveePendingVersion)`
//        Une version DÉCIMALE future (1.9) devenait 1 ⇒ « pas supérieure » ⇒
//        la file d'attente était INTERPRÉTÉE alors qu'elle doit être conservée
//        intacte. After : comparaison exacte (comme la seconde échéance
//        l.1453), une version non finie ou supérieure est protégée.
//
//  Chaque témoin porte sa contre-épreuve : la valeur EXACTE valide (1 ou 1.0,
//  rang entier) continue de passer — sans quoi un contrôle « trop strict »
//  pourrait refuser tout, et les témoins ne prouveraient rien.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/services/arrivee_officielle_service.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart'
    show ScoresCriteres;
import 'package:pronostic_hippique/services/instantane_t0.dart';
import 'package:pronostic_hippique/services/persistance_t0.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/double_canal_file_notifs.dart';
import 'package:pronostic_hippique/services/alert_service.dart';

// ───────────────────────────────────────────────────────────────────────────
//  Instantané T₀ minimal, même construction que les contre-épreuves CE4
//  (`test/services/l2_e2_contre_epreuves_test.dart`) : on ne réinvente pas
//  le montage, on réutilise un montage déjà validé.
// ───────────────────────────────────────────────────────────────────────────
InstantaneT0 _construire({
  String id = 'pi_a05',
  String cleIdentite = 'ci_a05_1111',
  int nombrePartants = 3,
}) {
  final numeros = List<String>.generate(nombrePartants, (i) => '${i + 1}');
  final parametres = ParametresFigesT0(
    poidsEffectifs: <String, double>{'c1': 0.0623, 'c2': 0.0789, 'c3': 0.1104},
    poidsComplets: <String, dynamic>{'c1': 0.0623, 'c2': 0.0789, 'c3': 0.1104},
    calibration: 1.3741,
    minS: 11.111111,
    maxS: 98.7654321,
    rangeS: 87.6543210,
    ratioNorme: 0.4000000,
    normalisationEffectuee: 1,
    motifSortie: null,
  );
  final bruts = <ScoreBrutT0>[
    for (var i = 0; i < nombrePartants; i++)
      ScoreBrutT0(
        numero: numeros[i],
        scoreBrut: i == 0 ? 12.3456789012 : 40.0 + i * 7.31,
        criteres: ScoresCriteres(
          forme: 10.5 + i * 3.25,
          gains: 22.75 + i * 1.5,
          record: 33.125 + i * 0.5,
          cote: 44.0625 + i,
          constance: 55.375 + i * 2.0,
          victoires: 66.875 + i * 0.25,
          discipline: 77.5 + i * 1.75,
        ),
      ),
  ];
  final normalises = <ScoreNormaliseT0>[
    for (var i = 0; i < nombrePartants; i++)
      ScoreNormaliseT0(
        numero: numeros[i],
        scoreNormalise: 100.0 - i * 13.7,
        rangInitial: i + 1,
      ),
  ];
  final provisoire = InstantaneT0(
    id: id,
    cleCourse: 'co_a05_1111',
    cleIdentite: cleIdentite,
    empreinte: '',
    instantT0: DateTime.utc(2026, 3, 17, 9, 41, 7, 123),
    heureDepart: DateTime.utc(2026, 3, 17, 14, 45),
    discipline: 'Trot Attelé',
    disciplineNormalisee: 'trot_attele',
    champ: ChampT0(
      numerosAnalyses: numeros,
      nombrePartants: nombrePartants,
      numerosNonPartants: const <String>[],
    ),
    arriveeGroupes: null,
    arriveeDefinitive: null,
    statutCourse: 'programmee',
    versionMoteur: 'ia-pronostic-v9.93',
    versionSchema: 6,
    parametres: parametres,
    bruts: bruts,
    normalises: normalises,
  );
  return InstantaneT0(
    id: id,
    cleCourse: provisoire.cleCourse,
    cleIdentite: cleIdentite,
    empreinte: provisoire.calculerEmpreinte(),
    instantT0: provisoire.instantT0,
    heureDepart: provisoire.heureDepart,
    discipline: provisoire.discipline,
    disciplineNormalisee: provisoire.disciplineNormalisee,
    champ: provisoire.champ,
    arriveeGroupes: null,
    arriveeDefinitive: null,
    statutCourse: provisoire.statutCourse,
    versionMoteur: provisoire.versionMoteur,
    versionSchema: provisoire.versionSchema,
    parametres: parametres,
    bruts: bruts,
    normalises: normalises,
  );
}

/// Store en mémoire minimal (même politique que `test/l0_correctifs_test.dart`,
/// sans panne : les témoins ici ne mesurent pas le stockage).
class _Store extends SharedPreferencesStorePlatform {
  final Map<String, Object> _valeurs = <String, Object>{};

  @override
  Future<bool> clear() async {
    _valeurs.clear();
    return true;
  }

  @override
  Future<Map<String, Object>> getAll() async => getAllWithParameters(
      GetAllParameters(filter: PreferencesFilter(prefix: 'flutter.')));

  @override
  Future<Map<String, Object>> getAllWithParameters(
      GetAllParameters parameters) async {
    final prefix = parameters.filter.prefix;
    return <String, Object>{
      for (final e in _valeurs.entries)
        if (e.key.startsWith(prefix)) e.key: e.value,
    };
  }

  @override
  Future<bool> remove(String key) async {
    _valeurs.remove(key);
    return true;
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    _valeurs[key] = value;
    return true;
  }

  void semer(String cle, Object valeur) => _valeurs['flutter.$cle'] = valeur;
  Object? brut(String cle) => _valeurs['flutter.$cle'];
}

late _Store _store;

/// File d'attente encodée comme le service l'écrit — mais avec une VERSION
/// paramétrable, pour confronter une version décimale à la protection.
String _fileEncodee(Object? version, List<Map<String, dynamic>> entrees) {
  final payload = <String, dynamic>{'v': version, 'arrivees': entrees};
  return base64Encode(gzip.encode(utf8.encode(jsonEncode(payload))));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ═══════════════════════════════════════════════════════════════════════
  //  OCCURRENCE 1 — persistance_t0.dart : le rang décimal du T₀
  // ═══════════════════════════════════════════════════════════════════════
  group('A05-occ-persistance — rang_initial stoché décimal', () {
    late Directory racine;
    late DepotSqlite depot;
    late PersistanceT0 persistance;

    setUpAll(sqfliteFfiInit);

    setUp(() async {
      racine = Directory.systemTemp.createTempSync('a05_pers_');
      depot = DepotSqlite(
        chemin: '${racine.path}/pronostic.db',
        fabrique: databaseFactoryFfi,
      );
      await depot.ouvrir();
      persistance = PersistanceT0(depot);
    });

    tearDown(() async {
      await depot.fermer();
      if (racine.existsSync()) racine.deleteSync(recursive: true);
    });

    test(
        'A05-occ-P1 — rang_initial stocké à 3.7 alors que le contenu dit 3 : '
        'REFUSÉ (avant : toInt() → 3, l\'instantané était déclaré cohérent)',
        () async {
      final i = _construire();
      await persistance.capturer(i);

      // Le rang attendu du numéro '3' est 3. On écrit 3.7 : avant correction,
      // `3.7.toInt()` valait 3 === rang attendu ⇒ aucun écart signalé.
      await depot.executerSqlParametre(
        "UPDATE c56_score_normalise SET rang_initial = 3.7 WHERE numero = '3'",
        const <Object?>[],
      );

      await expectLater(
        persistance.relire(i.cleIdentite),
        throwsA(predicate((e) =>
            e is StateError &&
            e.toString().contains('c56_score_normalise') &&
            e.toString().contains('3.7'))),
        reason: '★ un rang DÉCIMAL ne représente pas le rang entier attendu : '
            'la relecture doit REFUSER en nommant la table et la valeur. '
            'Avant correction, `3.7.toInt()` valait 3 = rang attendu ⇒ '
            'aucun écart signalé, instantané déclaré intègre.',
      );
    });

    test('A05-occ-P2 — CONTRE-ÉPREUVE : rang_initial entier exact ⇒ relu OK',
        () async {
      final i = _construire();
      await persistance.capturer(i);

      final relu = await persistance.relire(i.cleIdentite);
      expect(relu, isNotNull,
          reason: '★ le contrôle ne doit pas refuser un instantané sain');
      expect(relu!.integre(), isTrue);
      expect(relu.normalises.first.rangInitial, equals(1));
    });

    test(
        'A05-occ-P3 — CONTRE-ÉPREUVE : rang_initial 1.0 (représentation '
        'numérique EXACTE de 1) reste accepté', () async {
      // SQLite peut rendre un entier sous forme réelle selon le typage
      // dynamique. 1.0 est numériquement égal à 1 : ce doit rester valide.
      final i = _construire();
      await persistance.capturer(i);

      await depot.executerSqlParametre(
        "UPDATE c56_score_normalise SET rang_initial = 3.0 WHERE numero = '3'",
        const <Object?>[],
      );

      final relu = await persistance.relire(i.cleIdentite);
      expect(relu, isNotNull,
          reason: '★ 3.0 == 3 : aucune invention permis, mais aucune '
              'fabrication d\'écart non plus');
      expect(relu!.normalises[2].rangInitial, equals(3));
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  OCCURRENCE 2 — arrivee_officielle_service.dart : la version de file
  // ═══════════════════════════════════════════════════════════════════════
  group('A05-occ-arrivee — version décimale de la file d\'attente', () {
    setUp(() {
      _store = _Store();
      SharedPreferencesStorePlatform.instance = _store;
      SharedPreferences.resetStatic();
      installerDoubleCanalFileNotifs(null);
      AlertService.instance.reinitialiserChaineFilePourTest();
      ArriveeOfficielleService.instance.viderMemoireSeulement();
    });

    test(
        'A05-occ-F1 — file v:1.9 (version DÉCIMALE future) : CONSERVÉE '
        'INTACTE, aucun contenue interprété', () async {
      final svc = ArriveeOfficielleService.instance;
      final brut = _fileEncodee(1.9, [
        {
          'courseKey': 'R1C1_16012025',
          'rangs': [
            [1],
            [2]
          ]
        }
      ]);
      _store.semer(kArriveePendingKey, brut);

      await svc.charger();

      expect(svc.nbEnAttente, 0,
          reason: '★ une version de format décimale n\'est PAS ce format : '
              'l\'entrée ne doit pas être interprétée. Avant correction, '
              '`1.9.toInt()` valait 1 ⇒ « pas supérieure » ⇒ entrée reprise '
              'et servie (fuite) ⇒ nbEnAttente valait 1.');
      expect(svc.arrivee('R1C1_16012025'), isNull,
          reason: '★ rien n\'est deviné : la file n\'est pas interprétée');
      expect(_store.brut(kArriveePendingKey), brut,
          reason: '★ TÉMOIN : la clé n\'est ni écrasée ni supprimée');
    });

    test('A05-occ-F2 — CONTRE-ÉPREUVE : file v:1 (version exacte) ⇒ reprise',
        () async {
      final svc = ArriveeOfficielleService.instance;
      final brut = _fileEncodee(1, [
        {
          'courseKey': 'R1C1_16012025',
          'rangs': [
            [1],
            [2]
          ]
        }
      ]);
      _store.semer(kArriveePendingKey, brut);

      await svc.charger();

      expect(svc.arrivee('R1C1_16012025'), equals(<List<int>>[
        [1],
        [2]
      ]),
          reason: '★ la version exacte 1 reste lisible — aucun durcissement '
              'n\'a cassé la compatibilité des files existantes');
    });

    test(
        'A05-occ-F3 — CONTRE-ÉPREUVE : file v:1.0 (représentation numérique '
        'exacte de 1) ⇒ reprise compatible', () async {
      final svc = ArriveeOfficielleService.instance;
      final brut = _fileEncodee(1.0, [
        {
          'courseKey': 'R1C1_16012025',
          'rangs': [
            [3],
            [4]
          ]
        }
      ]);
      _store.semer(kArriveePendingKey, brut);

      await svc.charger();

      expect(svc.arrivee('R1C1_16012025'), equals(<List<int>>[
        [3],
        [4]
      ]),
          reason: '★ 1.0 == 1 numériquement : compatible avec les fichiers '
              'existants, aucune régression');
    });

    test('A05-occ-F4 — file v:2 (version future entière) : protégée', () async {
      final svc = ArriveeOfficielleService.instance;
      final brut = _fileEncodee(2, [
        {
          'courseKey': 'R1C1_16012025',
          'rangs': [
            [1],
            [2]
          ]
        }
      ]);
      _store.semer(kArriveePendingKey, brut);

      await svc.charger();

      expect(svc.nbEnAttente, 0,
          reason: '★ la protection qui marchait avant doit continuer de '
              'marcher (non-régression)');
      expect(_store.brut(kArriveePendingKey), brut,
          reason: '★ TÉMOIN : la clé est conservée intacte');
    });
  });
}
