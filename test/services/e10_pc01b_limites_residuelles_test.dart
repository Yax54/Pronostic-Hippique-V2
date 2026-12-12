// É10 renforcée — PC-01, contrôle résiduel (LR-01 à LR-15).
//
// Limites recherchées dans l'implémentation de PC-01 : littéraux numériques
// avant décodage, clés échappées, champs et clés répétés, clé et provenance
// d'origine des entrées contradictoires, absence de choix arbitraire, files
// d'attente, restauration et écriture échouée.
// ignore_for_file: depend_on_referenced_packages
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

import 'package:pronostic_hippique/services/arrivee_officielle_service.dart';
import 'package:pronostic_hippique/services/chaine_financiere_officielle.dart'
    show identiteDepuisContenu;
import 'package:pronostic_hippique/services/gain_calculator.dart'
    show RapportPmu;
import 'package:pronostic_hippique/services/resultat_officiel_repository.dart';
import 'package:pronostic_hippique/utils/entier_identite.dart';

String entreeL1(String identite, {String arr = '[[3],[1],[7]]'}) =>
    '{$identite,"arriveeGroupes":$arr,"arriveeDefinitive":true,"rapports":[]}';
String idL1(String r, String c, {String date = '10122026'}) =>
    '"numReunion":$r,"numCourse":$c,"date":"$date"';
String moisL1(String entrees) => '{"version":1,"entrees":{$entrees}}';
String gz(String texte) => base64Encode(gzip.encode(utf8.encode(texte)));
String degz(String b64) => utf8.decode(gzip.decode(base64Decode(b64)));
int occurrences(String dans, String motif) => motif.allMatches(dans).length;

/// Stockage dont l'écriture peut être refusée pour certaines clés.
class _StoreRefus extends InMemorySharedPreferencesStore {
  _StoreRefus() : super.empty();
  String? refuser;
  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (refuser != null && key.contains(refuser!)) return false;
    return super.setValue(valueType, key, value);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final repo = ResultatOfficielRepository.instance;
  final l0 = ArriveeOfficielleService.instance;
  final String cleL1 = ResultatOfficielRepository.cleStockageMois('2026-12');
  final String cleL0 = cleStockageMois('2026-12');
  IdentiteCoursePmu id(int r, int c) => IdentiteCoursePmu.construire(
      date: DateTime(2026, 12, 10), numReunion: r, numCourse: c)!;

  Future<void> chargerL1(Map<String, Object> prefs) async {
    SharedPreferences.setMockInitialValues(prefs);
    repo.oublierChargementPourTest();
    repo.derniereErreur = null;
    await repo.charger();
  }

  Future<void> chargerL0(Map<String, Object> prefs) async {
    SharedPreferences.setMockInitialValues(prefs);
    l0.viderMemoireSeulement();
    await l0.charger();
  }

  Future<Map<String, Object>> etatStockage() async {
    final p = await SharedPreferences.getInstance();
    return <String, Object>{for (final k in p.getKeys()) k: p.get(k)!};
  }

  Future<String> texteL1() async =>
      (await SharedPreferences.getInstance()).getString(cleL1)!;
  Future<String> texteL0() async =>
      degz((await SharedPreferences.getInstance()).getString(cleL0)!);

  Future<ResultatEcritureResultat> ecrireL1(int r, int c) => repo.enregistrer(
      entree: EntreeResultatOfficiel(
          identite: id(r, c),
          arriveeGroupes: const <List<int>>[<int>[7], <int>[8]],
          arriveeDefinitive: true,
          rapports: const <RapportPmu>[]));

  group('littéraux et champs d\'identité, avant décodage', () {
    test('LR-01 — une clé échappée n\'échappe pas au contrôle de précision',
        () async {
      // « r\u0065union » se décode en « reunion ».
      expect(jsonDecode(r'{"r\u0065union":7.0000000000000001}')['reunion'], 7.0);
      expect(identitePrecisionPerdue(r'{"r\u0065union":7.0000000000000001}'),
          isTrue);
      expect(
          identiteDepuisContenu(
              '{"dateCourse":"2026-12-10","reunion":7,"course":14}'),
          isNotNull,
          reason: 'témoin : la forme saine est reconnue');
      expect(
          identiteDepuisContenu(r'{"dateCourse":"2026-12-10",'
              r'"r\u0065union":7.0000000000000001,"course":14}'),
          isNull);
      await chargerL1(<String, Object>{
        cleL1: moisL1('"R7C2_10122026":${entreeL1(r'"num\u0052eunion":'
            r'7.0000000000000001,"numCourse":2,"date":"10122026"')}'),
      });
      expect(repo.entreePourIdentite(id(7, 2)), isNull);
      expect(repo.nbEntreesIsolees, 1);
    });

    test('LR-02 — un champ d\'identité répété rend l\'identité ambiguë',
        () async {
      expect(
          identiteDepuisContenu('{"dateCourse":"2026-12-10","reunion":7,'
              '"reunion":1,"course":1}'),
          isNull,
          reason: 'deux réunions portées : aucune n\'est choisie');
      await chargerL1(<String, Object>{
        cleL1: moisL1('"R1C1_10122026":'
            '${entreeL1('"numReunion":7,${idL1('1', '1')}')}'),
      });
      expect(repo.entreePourIdentite(id(1, 1)), isNull);
      expect(repo.entreePourIdentite(id(7, 1)), isNull);
      expect(repo.nbEntreesIsolees, 1);
    });
  });

  group('littéraux d\'arrivée, avant décodage', () {
    test('LR-16 — un numéro d\'arrivée altéré n\'est pas arrondi en silence',
        () async {
      expect(jsonDecode('[3.0000000000000001]')[0], 3.0,
          reason: 'le décodeur arrondit avant toute validation');
      await chargerL1(<String, Object>{
        cleL1: moisL1('"R1C1_10122026":${entreeL1(idL1('1', '1'), arr: '[[3.0000000000000001],[1],[7]]')}'),
      });
      expect(repo.entreePourIdentite(id(1, 1)), isNull);
      expect(repo.nbEntreesIsolees, 1);
      await chargerL0(<String, Object>{
        cleL0: gz('{"v":1,"arrivees":{"R2C2_10122026":'
            '{"rangs":[[3.0000000000000001],[1],[7]],"declares":8}}}'),
      });
      expect(l0.arrivee('R2C2_10122026'), isNull);
      expect(l0.nbEntreesRejeteesConservees, 1);
    });
  });

  group('L1 — entrées contradictoires', () {
    final String a = entreeL1(idL1('1', '1'));
    final String b = entreeL1(idL1('1', '1'), arr: '[[9],[8],[7]]');

    test('LR-03 — clé répétée, contenus différents : aucune n\'est choisie',
        () async {
      await chargerL1(<String, Object>{
        cleL1: moisL1('"R1C1_10122026":$a,"R1C1_10122026":$b'),
      });
      expect(repo.entreePourIdentite(id(1, 1)), isNull,
          reason: 'servir la dernière serait un choix arbitraire');
      expect(repo.nbEntreesIsolees, 2);
      expect((await ecrireL1(6, 6)).estEcrit, isTrue);
      final String stocke = await texteL1();
      expect(stocke.contains(a), isTrue);
      expect(stocke.contains(b), isTrue);
      await chargerL1(<String, Object>{cleL1: stocke});
      expect(repo.entreePourIdentite(id(1, 1)), isNull);
      expect(repo.nbEntreesIsolees, 2);
      expect(repo.entreePourIdentite(id(6, 6)), isNotNull);
    });

    test('LR-03b — clé répétée, contenus identiques : servie, rien de perdu',
        () async {
      await chargerL1(<String, Object>{
        cleL1: moisL1('"R1C1_10122026":$a,"R1C1_10122026":$a'),
      });
      expect(repo.entreePourIdentite(id(1, 1)), isNotNull);
      expect((await ecrireL1(6, 6)).estEcrit, isTrue);
      expect(occurrences(await texteL1(), a), 2);
    });

    test('LR-04 — racine : « entrees » répété ou membre inconnu ⇒ mois protégé',
        () async {
      for (final String texte in <String>[
        '{"version":1,"entrees":{"R2C2_10122026":${entreeL1(idL1('2', '2'))}},'
            '"entrees":{"R3C3_10122026":${entreeL1(idL1('3', '3'))}}}',
        '{"version":1,"entrees":{"R2C2_10122026":${entreeL1(idL1('2', '2'))}},'
            '"annexe":{"k":1}}',
      ]) {
        await chargerL1(<String, Object>{cleL1: texte});
        await ecrireL1(6, 6);
        expect(await texteL1(), texte,
            reason: 'aucune réécriture ne doit effacer ce qui n\'est pas '
                'compris à la racine');
      }
    });

    test('LR-05 — restauration : clé et provenance d\'origine conservées',
        () async {
      await chargerL1(<String, Object>{});
      expect((await ecrireL1(1, 1)).estEcrit, isTrue);
      final String contradictoire = entreeL1(idL1('7', '14'));
      await repo.restaurerDepuisBackup(<String, dynamic>{
        'shards': <String, dynamic>{
          cleL1: moisL1('"R1C1_10122026":$contradictoire'),
        },
      });
      final String stocke = await texteL1();
      expect(stocke.contains(contradictoire), isTrue);
      expect(stocke.contains('"cleOrigine":"R1C1_10122026"'), isTrue,
          reason: 'la clé sous laquelle l\'entrée était rangée');
      expect(stocke.contains('"provenance":"sauvegarde"'), isTrue);
    });

    test('LR-06 — restauration : entrée valide contredisant la locale',
        () async {
      // Arbitrage du 12/12/2026 : le conflit est nommé, la locale reste
      // seule servie, son mois n'est pas écrit ; la version de la sauvegarde
      // est conservée À PART.
      await chargerL1(<String, Object>{});
      expect((await ecrireL1(1, 1)).estEcrit, isTrue);
      final String avant = await texteL1();
      final rr = await repo.restaurerDepuisBackup(<String, dynamic>{
        'shards': <String, dynamic>{cleL1: moisL1('"R1C1_10122026":$a')},
      });
      expect(rr.conflits, <String>['R1C1_10122026']);
      expect(rr.entreesAjoutees, 0);
      expect(repo.entreePourIdentite(id(1, 1))!.arriveeGroupes,
          <List<int>>[<int>[7], <int>[8]],
          reason: 'la locale reste servie');
      expect(await texteL1(), avant, reason: 'stockage métier inchangé');
      expect(repo.nbEntreesIsolees, 0);
      expect(repo.versionsDivergentes.single.texteBrut, a,
          reason: 'la version de la sauvegarde n\'est pas perdue');
    });
  });

  group('L1 — version divergente reçue à l\'écriture', () {
    test('LR-17 — conflit : signalé, non tranché, mois inchangé', () async {
      await chargerL1(<String, Object>{});
      expect((await ecrireL1(1, 1)).estEcrit, isTrue);
      final String avant = await texteL1();
      final r = await repo.enregistrer(
          entree: EntreeResultatOfficiel(
              identite: id(1, 1),
              arriveeGroupes: const <List<int>>[<int>[9], <int>[8]],
              arriveeDefinitive: true,
              rapports: const <RapportPmu>[]));
      expect(r.statut, StatutEcritureResultat.conflitDefinitif);
      expect(r.motif, contains('[[9], [8]]'));
      expect(repo.entreePourIdentite(id(1, 1))!.arriveeGroupes,
          <List<int>>[<int>[7], <int>[8]]);
      expect(await texteL1(), avant);
      expect(repo.versionsDivergentes.single.texteBrut,
          contains('"arriveeGroupes":[[9],[8]]'));
    });
  });

  group('L1 — écriture échouée et file d\'attente', () {
    test('LR-07 — mois protégé : l\'entrée refusée n\'est pas perdue',
        () async {
      final String futur =
          '{"version":2,"entrees":{"R2C2_10122026":${entreeL1(idL1('2', '2'))}}}';
      await chargerL1(<String, Object>{cleL1: futur});
      expect((await ecrireL1(5, 5)).statut,
          StatutEcritureResultat.echecEcriture);
      expect(await texteL1(), futur);
      expect(repo.entreePourIdentite(id(5, 5)), isNotNull,
          reason: 'conservée pendant l\'exécution');
      await chargerL1(await etatStockage());
      expect(repo.entreePourIdentite(id(5, 5)), isNotNull,
          reason: 'conservée après redémarrage');
      expect(await texteL1(), futur);
    });

    test('LR-08 — sauvegarde puis restauration : la file suit', () async {
      final String futur =
          '{"version":2,"entrees":{"R2C2_10122026":${entreeL1(idL1('2', '2'))}}}';
      await chargerL1(<String, Object>{cleL1: futur});
      await ecrireL1(5, 5);
      final Map<String, dynamic> sauvegarde = Map<String, dynamic>.from(
          jsonDecode(jsonEncode(await repo.exporterPourBackup())) as Map);
      (sauvegarde['shards'] as Map).clear(); // autre appareil, mois lisible
      await chargerL1(<String, Object>{});
      await repo.restaurerDepuisBackup(sauvegarde);
      expect(repo.entreePourIdentite(id(5, 5)), isNotNull);
      await chargerL1(await etatStockage());
      expect(repo.entreePourIdentite(id(5, 5)), isNotNull);
    });

    test('LR-15 — le stockage refuse le mois : file durable, puis rejeu',
        () async {
      final store = _StoreRefus()..refuser = 'resultat_officiel_pmu_v1_';
      SharedPreferences.resetStatic();
      SharedPreferencesStorePlatform.instance = store;
      repo.oublierChargementPourTest();
      await repo.charger();
      expect((await ecrireL1(5, 5)).statut,
          StatutEcritureResultat.echecEcriture);
      // Redémarrage, stockage rétabli.
      store.refuser = null;
      SharedPreferences.resetStatic();
      repo.oublierChargementPourTest();
      await repo.charger();
      expect(repo.entreePourIdentite(id(5, 5)), isNotNull);
      final p = await SharedPreferences.getInstance();
      expect(p.getString(cleL1)?.contains('R5C5_10122026'), isTrue,
          reason: 'rejouée dans son mois');
      expect(p.getKeys().contains(kResultatOfficielPendingKey), isFalse,
          reason: 'file vidée une fois l\'écriture confirmée');
    });
  });

  group('L1 — rejeu de la file', () {
    test('LR-20 — entrée en file contredisant le mois : conservée à part',
        () async {
      final String autre = entreeL1(idL1('1', '1'), arr: '[[9],[8],[7]]');
      await chargerL1(<String, Object>{
        cleL1: moisL1('"R1C1_10122026":${entreeL1(idL1('1', '1'))}'),
        kResultatOfficielPendingKey: '{"R1C1_10122026":$autre}',
      });
      expect(repo.entreePourIdentite(id(1, 1))!.arriveeGroupes,
          <List<int>>[<int>[3], <int>[1], <int>[7]],
          reason: 'le mois reste servi : aucun arbitrage');
      final v = repo.versionsDivergentes.single;
      expect(v.texteBrut, autre, reason: 'texte d\'origine de la file');
      expect(v.provenance, 'file d\'attente');
      final p = await SharedPreferences.getInstance();
      expect(p.getKeys().contains(kResultatOfficielPendingKey), isFalse,
          reason: 'conservée à part, elle quitte la file : pas de doublon, '
              'pas de rejeu sans fin');
      // Redémarrage : toujours une seule version, toujours non servie.
      await chargerL1(await etatStockage());
      expect(repo.nbVersionsDivergentes, 1);
      expect(repo.entreePourIdentite(id(1, 1))!.arriveeGroupes,
          <List<int>>[<int>[3], <int>[1], <int>[7]]);
    });

    test('LR-21 — une écriture réussie retire l\'entrée de la file',
        () async {
      final store = _StoreRefus()..refuser = 'resultat_officiel_pmu_v1_';
      SharedPreferences.resetStatic();
      SharedPreferencesStorePlatform.instance = store;
      repo.oublierChargementPourTest();
      await repo.charger();
      await ecrireL1(5, 5);
      final p = await SharedPreferences.getInstance();
      expect(p.getKeys().contains(kResultatOfficielPendingKey), isTrue,
          reason: 'témoin : l\'échec a mis l\'entrée en file');
      store.refuser = null;
      // Même processus : la récupération suivante rapporte un rapport de plus.
      final r = await repo.enregistrer(
          entree: EntreeResultatOfficiel(
              identite: id(5, 5),
              arriveeGroupes: const <List<int>>[<int>[7], <int>[8]],
              arriveeDefinitive: true,
              rapports: const <RapportPmu>[]));
      expect(r.statut, isNot(StatutEcritureResultat.echecEcriture));
      // Relecture du stockage lui-même, pas du cache de SharedPreferences.
      SharedPreferences.resetStatic();
      final relu = await SharedPreferences.getInstance();
      expect(relu.getString(cleL1)?.contains('R5C5_10122026'), isTrue,
          reason: 'l\'entrée est réellement écrite dans son mois');
      expect(relu.getKeys().contains(kResultatOfficielPendingKey), isFalse,
          reason: 'plus rien à rejouer');
    });
  });

  group('L1 — file durable : ni rejeu multiple, ni doublon, ni faux succès',
      () {
    test('LR-22 — rejeu unique et idempotent', () async {
      final store = _StoreRefus()..refuser = 'resultat_officiel_pmu_v1_';
      SharedPreferences.resetStatic();
      SharedPreferencesStorePlatform.instance = store;
      repo.oublierChargementPourTest();
      await repo.charger();
      // Deux échecs pour la MÊME course : une seule entrée en file.
      await ecrireL1(5, 5);
      await ecrireL1(5, 5);
      expect(repo.nbEnAttente, 1);
      SharedPreferences.resetStatic();
      expect(
          occurrences(
              (await SharedPreferences.getInstance())
                  .getString(kResultatOfficielPendingKey)!,
              '"R5C5_10122026"'),
          1,
          reason: 'pas de doublon dans la file');

      // Redémarrage, stockage rétabli : un rejeu, une écriture.
      store.refuser = null;
      SharedPreferences.resetStatic();
      repo.oublierChargementPourTest();
      await repo.charger();
      await repo.charger(); // second appel : sans effet
      SharedPreferences.resetStatic();
      var p = await SharedPreferences.getInstance();
      expect(occurrences(p.getString(cleL1)!, '"R5C5_10122026"'), 1,
          reason: 'écrite une fois dans son mois');
      expect(p.getKeys().contains(kResultatOfficielPendingKey), isFalse);
      expect(repo.nbEnAttente, 0);
      final String apresRejeu = p.getString(cleL1)!;

      // Redémarrage suivant : rien à rejouer, rien de réécrit.
      repo.oublierChargementPourTest();
      await repo.charger();
      SharedPreferences.resetStatic();
      p = await SharedPreferences.getInstance();
      expect(p.getString(cleL1), apresRejeu);
      expect(repo.toutesLesEntrees.length, 1);
      expect(repo.nbVersionsDivergentes, 0);
    });

    test('LR-23 — mois ET file refusés : échec déclaré, pas de faux succès',
        () async {
      final store = _StoreRefus()..refuser = 'resultat_officiel_';
      SharedPreferences.resetStatic();
      SharedPreferencesStorePlatform.instance = store;
      repo.oublierChargementPourTest();
      await repo.charger();
      final r = await ecrireL1(5, 5);
      expect(r.statut, StatutEcritureResultat.echecEcriture);
      expect(r.estEcrit, isFalse);
      expect(r.motif, contains('en mémoire seulement'),
          reason: 'le motif dit que la file n\'a PAS été écrite');
      expect(repo.dernierEcritureConfirmee, isFalse);
      SharedPreferences.resetStatic();
      final p = await SharedPreferences.getInstance();
      expect(p.getKeys().where((c) => c.startsWith('resultat_officiel_')),
          isEmpty,
          reason: 'témoin : rien n\'a réellement été écrit');
    });
  });

  group('L0 — files d\'attente et entrées contradictoires', () {
    const nouvelle = EntreeArrivee(
        courseKey: 'R5C5_11122026',
        rangs: <List<int>>[<int>[1], <int>[2], <int>[3]],
        declares: 9);
    const String r456 = '{"rangs":[[4],[5],[6]],"declares":8}';
    const String r987 = '{"rangs":[[9],[8],[7]],"declares":8}';

    test('LR-09 — file d\'un format plus récent : jamais écrasée', () async {
      final String file = gz('{"v":99,"arrivees":[{"futur":true}]}');
      await chargerL0(<String, Object>{kArriveePendingKey: file});
      expect((await l0.enregistrerGroupe(<EntreeArrivee>[nouvelle])).succes,
          isTrue);
      expect(l0.arrivee('R5C5_11122026'), isNotNull);
      expect(
          (await SharedPreferences.getInstance()).getString(kArriveePendingKey),
          file);
    });

    test('LR-10 — file dont un élément n\'est pas compris : conservé',
        () async {
      final String file = gz('{"v":1,"arrivees":['
          '{"courseKey":"R2C2_10122026","rangs":"illisible"},'
          '{"courseKey":"R6C6_10122026","rangs":[[1],[2],[3]]}]}');
      await chargerL0(<String, Object>{kArriveePendingKey: file});
      expect(l0.arrivee('R6C6_10122026'), isNotNull);
      await l0.enregistrerGroupe(<EntreeArrivee>[nouvelle]);
      final String? apres =
          (await SharedPreferences.getInstance()).getString(kArriveePendingKey);
      expect(apres, isNotNull, reason: 'la file n\'est pas supprimée');
      expect(degz(apres!).contains('"rangs":"illisible"'), isTrue);
    });

    test('LR-11 — clé répétée, contenus différents : aucune n\'est choisie',
        () async {
      await chargerL0(<String, Object>{
        cleL0: gz('{"v":1,"arrivees":{"R2C2_10122026":$r456,'
            '"R2C2_10122026":$r987}}'),
      });
      expect(l0.arrivee('R2C2_10122026'), isNull);
      expect(l0.nbEntreesRejeteesConservees, 2);
      await l0.enregistrerGroupe(<EntreeArrivee>[nouvelle]);
      final String texte = await texteL0();
      expect(texte.contains(r456), isTrue);
      expect(texte.contains(r987), isTrue);
    });

    test('LR-19 — champ répété dans une arrivée : aucune n\'est choisie',
        () async {
      const String double_ =
          '{"rangs":[[4],[5],[6]],"rangs":[[9],[8],[7]],"declares":8}';
      await chargerL0(<String, Object>{
        cleL0: gz('{"v":1,"arrivees":{"R2C2_10122026":$double_}}'),
      });
      expect(l0.arrivee('R2C2_10122026'), isNull);
      await l0.enregistrerGroupe(<EntreeArrivee>[nouvelle]);
      expect((await texteL0()).contains(double_), isTrue);
    });

    test('LR-18 — file non comprise : exportée et reprise telle quelle',
        () async {
      // L0
      const String item = '{"courseKey":"R2C2_10122026","rangs":"illisible"}';
      await chargerL0(<String, Object>{
        kArriveePendingKey: gz('{"v":1,"arrivees":[$item]}'),
      });
      final Map<String, dynamic> s0 = Map<String, dynamic>.from(
          jsonDecode(jsonEncode(await l0.exporterPourBackup())) as Map);
      await chargerL0(<String, Object>{});
      await l0.restaurerDepuisBackup(s0);
      final String? f0 =
          (await SharedPreferences.getInstance()).getString(kArriveePendingKey);
      expect(f0, isNotNull, reason: 'L0 : la file suit la sauvegarde');
      expect(degz(f0!).contains(item), isTrue);
      // L1 : clé de file ≠ identité portée ⇒ membre non compris.
      final String membre = entreeL1(idL1('7', '14'));
      await chargerL1(<String, Object>{
        kResultatOfficielPendingKey: '{"R2C2_10122026":$membre}',
      });
      expect(repo.entreePourIdentite(id(7, 14)), isNull);
      final Map<String, dynamic> s1 = Map<String, dynamic>.from(
          jsonDecode(jsonEncode(await repo.exporterPourBackup())) as Map);
      await chargerL1(<String, Object>{});
      await repo.restaurerDepuisBackup(s1);
      final String? f1 = (await SharedPreferences.getInstance())
          .getString(kResultatOfficielPendingKey);
      expect(f1, isNotNull, reason: 'L1 : la file suit la sauvegarde');
      expect(f1!.contains(membre), isTrue);
    });

    test('LR-12 — racine : « arrivees » répété ou membre inconnu ⇒ protégé',
        () async {
      for (final String texte in <String>[
        '{"v":1,"arrivees":{"R2C2_10122026":$r456},'
            '"arrivees":{"R3C3_10122026":$r987}}',
        '{"v":1,"arrivees":{"R2C2_10122026":$r456},"annexe":{"k":1}}',
      ]) {
        final String b64 = gz(texte);
        await chargerL0(<String, Object>{cleL0: b64});
        await l0.enregistrerGroupe(<EntreeArrivee>[nouvelle]);
        expect((await SharedPreferences.getInstance()).getString(cleL0), b64);
        expect(l0.arrivee('R5C5_11122026'), isNotNull,
            reason: 'la nouvelle entrée reste en file, non perdue');
      }
    });

    test('LR-13 — restauration : arrivée contredisant la locale', () async {
      await chargerL0(<String, Object>{
        cleL0: gz('{"v":1,"arrivees":{"R2C2_10122026":$r456}}'),
      });
      final String? avant =
          (await SharedPreferences.getInstance()).getString(cleL0);
      final rr = await l0.restaurerDepuisBackup(<String, dynamic>{
        'shards': <String, dynamic>{
          cleL0: gz('{"v":1,"arrivees":{"R2C2_10122026":$r987}}'),
        },
      });
      expect(rr.conflits, <String>['R2C2_10122026']);
      expect(l0.arrivee('R2C2_10122026'),
          <List<int>>[<int>[4], <int>[5], <int>[6]]);
      expect((await SharedPreferences.getInstance()).getString(cleL0), avant,
          reason: 'stockage métier inchangé, octet pour octet');
      expect(l0.versionsDivergentes.single.texteBrut, r987,
          reason: 'la version de la sauvegarde est conservée à part');
    });

    test('LR-14 — restauration : entrée illisible, clé et provenance gardées',
        () async {
      await chargerL0(<String, Object>{
        cleL0: gz('{"v":1,"arrivees":{"R2C2_10122026":$r456}}'),
      });
      await l0.restaurerDepuisBackup(<String, dynamic>{
        'shards': <String, dynamic>{
          cleL0: gz('{"v":1,"arrivees":{"R3C3_10122026":{"rangs":"illisible"}}}'),
        },
      });
      final String texte = await texteL0();
      expect(texte.contains('{"rangs":"illisible"}'), isTrue);
      expect(texte.contains('"cleOrigine":"R3C3_10122026"'), isTrue);
      expect(texte.contains('"provenance":"sauvegarde"'), isTrue);
      expect(l0.arrivee('R2C2_10122026'), isNotNull);
    });
  });
}
