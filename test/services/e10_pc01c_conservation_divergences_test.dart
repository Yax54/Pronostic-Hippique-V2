// É10 renforcée — PC-01, arbitrage utilisateur du 12/12/2026 :
// conservation SÉPARÉE des données officielles divergentes (CD-01 à CD-12).
//
// Une assertion par condition de l'arbitrage :
//   • la donnée officielle locale saine n'est ni écrasée ni modifiée ;
//   • la donnée divergente n'est jamais servie ;
//   • contenu d'origine, identité, provenance, empreinte et motif conservés ;
//   • pas de doublon ;
//   • persistance après redémarrage et après sauvegarde / restauration ;
//   • aucune réattribution, aucune résolution automatique.
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/arrivee_officielle_service.dart';
import 'package:pronostic_hippique/services/gain_calculator.dart'
    show RapportPmu;
import 'package:pronostic_hippique/services/resultat_officiel_repository.dart';
import 'package:pronostic_hippique/utils/membres_json.dart'
    show kProvenanceSauvegarde;

String gz(String texte) => base64Encode(gzip.encode(utf8.encode(texte)));
String empreinteDe(String t) => sha256.convert(utf8.encode(t)).toString();

String entreeL1(int r, int c, String arr) =>
    '{"numReunion":$r,"numCourse":$c,"date":"10122026","arriveeGroupes":$arr,'
    '"arriveeDefinitive":true,"rapports":[]}';
String moisL1(String entrees) => '{"version":1,"entrees":{$entrees}}';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final repo = ResultatOfficielRepository.instance;
  final l0 = ArriveeOfficielleService.instance;
  final String cleL1 = ResultatOfficielRepository.cleStockageMois('2026-12');
  final String cleL0 = cleStockageMois('2026-12');
  IdentiteCoursePmu id(int r, int c) => IdentiteCoursePmu.construire(
      date: DateTime(2026, 12, 10), numReunion: r, numCourse: c)!;

  Future<Map<String, Object>> etat() async {
    final p = await SharedPreferences.getInstance();
    return <String, Object>{for (final k in p.getKeys()) k: p.get(k)!};
  }

  Future<void> demarrerL0(Map<String, Object> prefs) async {
    SharedPreferences.setMockInitialValues(prefs);
    l0.viderMemoireSeulement();
    await l0.charger();
  }

  Future<void> demarrerL1(Map<String, Object> prefs) async {
    SharedPreferences.setMockInitialValues(prefs);
    repo.oublierChargementPourTest();
    repo.derniereErreur = null;
    await repo.charger();
  }

  EntreeResultatOfficiel resL1(int r, int c, List<List<int>> arr) =>
      EntreeResultatOfficiel(
          identite: id(r, c),
          arriveeGroupes: arr,
          arriveeDefinitive: true,
          rapports: const <RapportPmu>[]);

  const String k = 'R2C2_10122026';
  const String r456 = '{"rangs":[[4],[5],[6]],"declares":8}';
  const String r987 = '{"rangs":[[9],[8],[7]],"declares":8}';
  const List<List<int>> a456 = <List<int>>[<int>[4], <int>[5], <int>[6]];
  const EntreeArrivee e987 = EntreeArrivee(
      courseKey: k, rangs: <List<int>>[<int>[9], <int>[8], <int>[7]]);

  group('L0 — arrivées', () {
    test('CD-01 — restauration : locale intacte, divergente gardée à part',
        () async {
      await demarrerL0(<String, Object>{
        cleL0: gz('{"v":1,"arrivees":{"$k":$r456}}'),
      });
      final String avant =
          (await SharedPreferences.getInstance()).getString(cleL0)!;
      final rr = await l0.restaurerDepuisBackup(<String, dynamic>{
        'shards': <String, dynamic>{
          cleL0: gz('{"v":1,"arrivees":{"$k":$r987}}'),
        },
      });
      expect(rr.conflits, <String>[k]);
      expect(rr.entreesAjoutees, 0);
      // Donnée locale saine : ni écrasée ni modifiée, seule servie.
      expect(l0.arrivee(k), a456);
      expect(l0.declares(k), 8);
      expect((await SharedPreferences.getInstance()).getString(cleL0), avant);
      // Version divergente : contenu, identité, provenance, empreinte, motif.
      final v = l0.versionsDivergentes.single;
      expect(v.texteBrut, r987, reason: 'contenu d\'origine, inchangé');
      expect(v.cleOrigine, k, reason: 'identité');
      expect(v.provenance, kProvenanceSauvegarde);
      expect(v.empreinte, empreinteDe(r987));
      expect(v.empreinteStockee, empreinteDe(r987));
      expect(v.integre, isTrue);
      expect(v.motif, contains('conflit non arbitré'));
      // Aucune réattribution : rien n'apparaît sous une autre course.
      expect(l0.nbEntrees, 1);
      expect(l0.nbEntreesRejeteesConservees, 0);
    });

    test('CD-02 — pas de doublon : même version présentée deux fois',
        () async {
      await demarrerL0(<String, Object>{
        cleL0: gz('{"v":1,"arrivees":{"$k":$r456}}'),
      });
      final sauvegarde = <String, dynamic>{
        'shards': <String, dynamic>{
          cleL0: gz('{"v":1,"arrivees":{"$k":$r987}}'),
        },
      };
      await l0.restaurerDepuisBackup(sauvegarde);
      await l0.restaurerDepuisBackup(sauvegarde);
      expect((await l0.enregistrer(e987)).conflits, <String>[k]);
      expect(l0.nbVersionsDivergentes, 1,
          reason: 'trois présentations de la même arrivée, une seule gardée');
      // Une AUTRE arrivée divergente est, elle, une seconde version.
      await l0.enregistrer(const EntreeArrivee(
          courseKey: k, rangs: <List<int>>[<int>[1], <int>[2], <int>[3]]));
      expect(l0.nbVersionsDivergentes, 2);
      expect(l0.arrivee(k), a456);
    });

    test('CD-03 — écriture : une arrivée conservée n\'est jamais remplacée',
        () async {
      // Avant correction (mesuré) : la seconde écriture prenait la place de
      // la première, sans trace.
      await demarrerL0(<String, Object>{});
      expect(
          (await l0.enregistrer(const EntreeArrivee(courseKey: k, rangs: a456)))
              .succes,
          isTrue);
      final String avant =
          (await SharedPreferences.getInstance()).getString(cleL0)!;
      final r = await l0.enregistrer(e987);
      expect(r.conflits, <String>[k], reason: 'le conflit est nommé');
      expect(r.nbEcrites, 0);
      expect(l0.arrivee(k), a456, reason: 'la première reste seule servie');
      expect((await SharedPreferences.getInstance()).getString(cleL0), avant);
      expect(l0.versionsDivergentes.single.provenance, 'récupération');
      // La même arrivée, représentée, n'est pas un conflit.
      final meme =
          await l0.enregistrer(const EntreeArrivee(courseKey: k, rangs: a456));
      expect(meme.conflits, isEmpty);
      expect(l0.nbVersionsDivergentes, 1);
    });

    test('CD-04 — un lot mêlé : la saine est écrite, la divergente écartée',
        () async {
      await demarrerL0(<String, Object>{
        cleL0: gz('{"v":1,"arrivees":{"$k":$r456}}'),
      });
      const nouvelle = EntreeArrivee(
          courseKey: 'R5C5_11122026',
          rangs: <List<int>>[<int>[1], <int>[2], <int>[3]]);
      final r = await l0.enregistrerGroupe(<EntreeArrivee>[e987, nouvelle]);
      expect(r.succes, isTrue);
      expect(r.nbEcrites, 1);
      expect(r.conflits, <String>[k]);
      expect(l0.arrivee('R5C5_11122026'), isNotNull);
      expect(l0.arrivee(k), a456);
    });

    test('CD-05 — redémarrage : conservée, toujours non servie', () async {
      await demarrerL0(<String, Object>{
        cleL0: gz('{"v":1,"arrivees":{"$k":$r456}}'),
      });
      await l0.enregistrer(e987);
      await demarrerL0(await etat());
      expect(l0.arrivee(k), a456);
      final v = l0.versionsDivergentes.single;
      expect(v.cleOrigine, k);
      expect(v.integre, isTrue);
      expect(jsonDecode(v.texteBrut)['rangs'], <List<int>>[
        <int>[9], <int>[8], <int>[7],
      ]);
    });

    test('CD-06 — sauvegarde puis restauration sur un autre appareil',
        () async {
      await demarrerL0(<String, Object>{
        cleL0: gz('{"v":1,"arrivees":{"$k":$r456}}'),
      });
      await l0.enregistrer(e987);
      final String texte = l0.versionsDivergentes.single.texteBrut;
      final sauvegarde = Map<String, dynamic>.from(
          jsonDecode(jsonEncode(await l0.exporterPourBackup())) as Map);
      await demarrerL0(<String, Object>{});
      await l0.restaurerDepuisBackup(sauvegarde);
      expect(l0.arrivee(k), a456, reason: 'l\'arrivée saine est restaurée');
      final v = l0.versionsDivergentes.single;
      expect(v.texteBrut, texte);
      expect(v.cleOrigine, k);
      expect(v.provenance, contains('récupération'));
      expect(v.provenance, contains(kProvenanceSauvegarde));
      // Restaurer une seconde fois n'ajoute rien.
      await l0.restaurerDepuisBackup(sauvegarde);
      expect(l0.nbVersionsDivergentes, 1);
      // Et après redémarrage du second appareil.
      await demarrerL0(await etat());
      expect(l0.nbVersionsDivergentes, 1);
      expect(l0.arrivee(k), a456);
    });

    test('CD-07 — file d\'attente divergente : conservée, puis hors file',
        () async {
      await demarrerL0(<String, Object>{
        cleL0: gz('{"v":1,"arrivees":{"$k":$r456}}'),
        kArriveePendingKey: gz('{"v":1,"arrivees":['
            '{"courseKey":"$k","rangs":[[9],[8],[7]]}]}'),
      });
      expect(l0.arrivee(k), a456);
      expect(l0.versionsDivergentes.single.provenance, 'file d\'attente');
      expect(l0.nbEnAttente, 0);
    });

    test('CD-13 — un contenu altéré sur le stockage est détecté', () async {
      await demarrerL0(<String, Object>{
        cleL0: gz('{"v":1,"arrivees":{"$k":$r456}}'),
      });
      await l0.enregistrer(e987);
      final Map<String, Object> stockage = await etat();
      final String conteneur = stockage[kArriveeDivergencesKey]! as String;
      // Le motif figure deux fois : dans la signature de déduplication, puis
      // dans le contenu conservé. C'est le CONTENU (dernière occurrence) qui
      // est altéré ici.
      final int i = conteneur.lastIndexOf('[[9],[8],[7]]');
      expect(i, greaterThan(conteneur.indexOf('"valeur":')),
          reason: 'témoin : l\'altération porte bien sur le contenu');
      stockage[kArriveeDivergencesKey] = conteneur.replaceRange(
          i, i + '[[9],[8],[7]]'.length, '[[9],[8],[1]]');
      await demarrerL0(stockage);
      expect(l0.versionsDivergentes.single.integre, isFalse,
          reason: 'l\'empreinte écrite ne correspond plus au contenu relu');
      expect(l0.arrivee(k), a456);
    });

    test('CD-08 — conteneur illisible : jamais réécrit, écriture signalée',
        () async {
      const String corrompu = '{{{ corrompu';
      await demarrerL0(<String, Object>{
        cleL0: gz('{"v":1,"arrivees":{"$k":$r456}}'),
        kArriveeDivergencesKey: corrompu,
      });
      final r = await l0.enregistrer(e987);
      expect(r.succes, isFalse, reason: 'aucun faux succès');
      expect(r.erreur, contains('NON conservée'));
      expect(l0.arrivee(k), a456);
      expect(
          (await SharedPreferences.getInstance())
              .getString(kArriveeDivergencesKey),
          corrompu);
    });
  });

  test('CD-14 — garde structurelle : aucun consommateur dans lib/', () {
    // La conservation séparée ne doit alimenter ni l'apprentissage, ni les
    // statistiques, ni les pronostics, ni les gains. Elle n'est donc
    // référencée que par les deux dépôts qui l'écrivent et par son utilitaire.
    final RegExp motif = RegExp('versionsDivergentes|nbVersionsDivergentes|'
        'ConservationDivergences|VersionDivergente|kArriveeDivergencesKey|'
        'kResultatOfficielDivergencesKey|_divergences\\b|'
        'arrivee_officielle_divergences|resultat_officiel_divergences');
    const autorises = <String>{
      'lib/services/arrivee_officielle_service.dart',
      'lib/services/resultat_officiel_repository.dart',
      'lib/utils/conservation_divergences.dart',
    };
    final hors = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final String chemin = f.path.replaceAll('\\', '/');
      if (autorises.contains(chemin)) continue;
      if (motif.hasMatch(f.readAsStringSync())) hors.add(chemin);
    }
    expect(hors, isEmpty,
        reason: 'ces fichiers lisent la conservation séparée : $hors');
    // Témoin : le motif reconnaît bien les trois fichiers autorisés.
    for (final String chemin in autorises) {
      expect(motif.hasMatch(File(chemin).readAsStringSync()), isTrue,
          reason: 'témoin : $chemin');
    }
  });

  group('L1 — résultats officiels', () {
    const List<List<int>> locale = <List<int>>[<int>[7], <int>[8]];
    const List<List<int>> autre = <List<int>>[<int>[9], <int>[8]];

    test('CD-09 — écriture en conflit : locale intacte, divergente à part',
        () async {
      await demarrerL1(<String, Object>{});
      expect(
          (await repo.enregistrer(entree: resL1(1, 1, locale))).estEcrit, isTrue);
      final String avant =
          (await SharedPreferences.getInstance()).getString(cleL1)!;
      final servie = repo.entreePourIdentite(id(1, 1))!;

      final r = await repo.enregistrer(entree: resL1(1, 1, autre));
      expect(r.statut, StatutEcritureResultat.conflitDefinitif);
      expect(r.motif, contains('conservée à part'));
      expect(identical(repo.entreePourIdentite(id(1, 1)), servie), isTrue,
          reason: 'la même entrée, non modifiée, reste servie');
      expect((await SharedPreferences.getInstance()).getString(cleL1), avant,
          reason: 'mois inchangé, octet pour octet');
      expect(repo.toutesLesEntrees.length, 1);
      expect(repo.nbEntreesIsolees, 0);
      expect(repo.derniereErreur, isNull,
          reason: 'la source servie est saine : elle n\'est pas douteuse');

      final v = repo.versionsDivergentes.single;
      expect(v.cleOrigine, 'R1C1_10122026');
      expect(v.provenance, 'récupération');
      expect(v.motif, contains('conflit non arbitré'));
      expect(v.empreinte, empreinteDe(v.texteBrut));
      expect(jsonDecode(v.texteBrut)['arriveeGroupes'], autre);

      // Même arrivée récupérée de nouveau, plus tard : pas de doublon.
      await repo.enregistrer(entree: resL1(1, 1, autre));
      expect(repo.nbVersionsDivergentes, 1);
    });

    test('CD-10 — restauration en conflit : texte de la sauvegarde gardé',
        () async {
      await demarrerL1(<String, Object>{});
      await repo.enregistrer(entree: resL1(1, 1, locale));
      final String avant =
          (await SharedPreferences.getInstance()).getString(cleL1)!;
      final String deLaSauvegarde = entreeL1(1, 1, '[[9],[8]]');
      final sauvegarde = <String, dynamic>{
        'shards': <String, dynamic>{
          cleL1: moisL1('"R1C1_10122026":$deLaSauvegarde'),
        },
      };
      final rr = await repo.restaurerDepuisBackup(sauvegarde);
      await repo.restaurerDepuisBackup(sauvegarde);
      expect(rr.conflits, <String>['R1C1_10122026']);
      expect(repo.entreePourIdentite(id(1, 1))!.arriveeGroupes, locale);
      expect((await SharedPreferences.getInstance()).getString(cleL1), avant);
      final v = repo.versionsDivergentes.single;
      expect(v.texteBrut, deLaSauvegarde);
      expect(v.provenance, kProvenanceSauvegarde);
      expect(v.empreinteStockee, empreinteDe(deLaSauvegarde));
    });

    test('CD-11 — redémarrage, puis sauvegarde et restauration', () async {
      await demarrerL1(<String, Object>{});
      await repo.enregistrer(entree: resL1(1, 1, locale));
      await repo.enregistrer(entree: resL1(1, 1, autre));
      final String texte = repo.versionsDivergentes.single.texteBrut;

      await demarrerL1(await etat());
      expect(repo.entreePourIdentite(id(1, 1))!.arriveeGroupes, locale);
      expect(repo.versionsDivergentes.single.texteBrut, texte);
      expect(repo.versionsDivergentes.single.integre, isTrue);

      final sauvegarde = Map<String, dynamic>.from(
          jsonDecode(jsonEncode(await repo.exporterPourBackup())) as Map);
      await demarrerL1(<String, Object>{});
      await repo.restaurerDepuisBackup(sauvegarde);
      await repo.restaurerDepuisBackup(sauvegarde);
      expect(repo.entreePourIdentite(id(1, 1))!.arriveeGroupes, locale);
      expect(repo.nbVersionsDivergentes, 1);
      expect(repo.versionsDivergentes.single.texteBrut, texte);
      expect(repo.versionsDivergentes.single.cleOrigine, 'R1C1_10122026');
    });

    test('CD-12 — la version divergente n\'est servie par aucun lecteur',
        () async {
      await demarrerL1(<String, Object>{});
      await repo.enregistrer(entree: resL1(1, 1, locale));
      await repo.enregistrer(entree: resL1(1, 1, autre));
      // Tous les lecteurs publics du dépôt.
      expect(repo.entreePourCourseKey('R1C1_10122026')!.arriveeGroupes, locale);
      expect(repo.entreePourIdentite(id(1, 1))!.arriveeGroupes, locale);
      expect(repo.toutesLesEntrees.map((e) => e.arriveeGroupes).toList(),
          <List<List<int>>>[locale]);
      expect(repo.nbEntrees, 1);
      expect(repo.moisConnus, <String>['2026-12']);
      // Le conteneur séparé n'est pas un mois : il n'est pas énuméré.
      expect(await repo.enumererClesSurStockage(), <String>[cleL1]);
      expect(ResultatOfficielRepository.moisDepuisCleStockage(
          kResultatOfficielDivergencesKey), isNull);
      expect(moisDepuisCleStockage(kArriveeDivergencesKey), isNull);
    });
  });
}
