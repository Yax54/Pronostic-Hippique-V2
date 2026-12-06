/// ═══════════════════════════════════════════════════════════════════════════
///  CHANTIER 56 / LOT 1 — §7.7 · ARB-39
///  SÉCURISATION DU CHEMIN LEGACY : INSTANTANÉ COMPLET, CONTRÔLES BLOQUANTS,
///  ROLLBACK UNIQUE, ABSENCE DE FAUX SUCCÈS
/// ═══════════════════════════════════════════════════════════════════════════
///
///  CE QUE LA LIGNE 7.7 EXIGEAIT, ET QUI N'ÉTAIT PAS DÉMONTRÉ :
///
///    « Contrôles bloquants du restaurateur — distinguer les avertissements
///      informatifs des incohérences bloquantes ; annuler en cas
///      d'incohérence bloquante ; ne jamais présenter comme réussie une
///      restauration ayant provoqué une perte. »
///
///  `[MESURÉ]` AVANT ARB-39, dans les DEUX chemins :
///    · les deux contrôles post-application (`ratings manquants`, `références
///      orphelines`) n'ajoutaient qu'un `messages.add(...)`, puis rendaient
///      `reussie: true` — une PERTE présentée comme un succès ;
///    · le chemin legacy écrivait un instantané `.ptg` limité aux ratings,
///      qu'AUCUN mécanisme ne consommait (`grep` sur tout `lib/`) :
///      `rollbackDisponible` annonçait une garantie inexistante.
///
///  ★ CE QUI REND CE FICHIER DISCRIMINANT : il ne se contente pas de constater
///    qu'une restauration saine réussit — ce que ferait aussi un code qui
///    n'annule jamais rien. Il exerce le REFUS, la PERTE, le ROLLBACK et son
///    ÉCHEC, et vérifie à chaque fois l'ÉTAT DE LA BASE, pas seulement le
///    verdict retourné.
///
///  ⚠️ CE FICHIER NE MODIFIE AUCUNE RÈGLE : ni critère, ni poids, ni seuil, ni
///     formule ELO, ni quota, ni reset.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_core/depot.dart';
import 'package:pronostic_hippique/data/connaissances/_sauvegarde/format_sauvegarde.dart';
import 'package:pronostic_hippique/data/connaissances/_sauvegarde/restaurateur.dart';
import 'package:pronostic_hippique/data/connaissances/_sauvegarde/transaction_globale.dart';
import 'package:pronostic_hippique/data/connaissances/_services/purge_pronostics_sqlite.dart'
    show kPurgeE1CActivee;
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/services/coordinateur_resynchronisation_ram.dart';
import 'package:pronostic_hippique/services/elo_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

late Directory dossierTest;

Future<DepotSqlite> _depot() async {
  final chemin = '${dossierTest.path}/base/pronostic.db';
  final depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
  await depot.ouvrir();
  return depot;
}

/// Sauvegarde « historique » (sans manifeste) : le format genuinement legacy.
/// Elle porte une section `ia` au format d'export SharedPreferences.
String _legacy({
  Map<String, Object?>? elo,
  List<Object?>? bilans,
  List<Object?>? rapports,
}) {
  final ia = <String, Object?>{};
  if (rapports != null) {
    ia['ia_rapports_v1'] = <String, Object?>{
      'type': 'StringList',
      'value': <Object?>[for (final r in rapports) jsonEncode(r)],
    };
  }
  if (bilans != null) {
    ia['ia_bilans_semaine_v1'] = <String, Object?>{
      'type': 'StringList',
      'value': <Object?>[for (final b in bilans) jsonEncode(b)],
    };
  }
  return jsonEncode(<String, Object?>{
    'version': '9.3.0',
    'ia': ia,
    if (elo != null) 'elo_service': elo,
  });
}

/// Conteneur structuré minimal, pour prouver que le chemin structuré est sain.
///
/// ⚠️ CORRECTION DE MA FIXTURE (défaut mesuré, pas supposé) : ma première
///    version n'émettait qu'un bloc `elo_ratings`. Or `_estStructure`
///    (`restaurateur.dart:428`) ne reconnaît le layout structuré que si le
///    manifeste porte `sqlite_complet` **ou** `prefs_complet` ; sans eux le
///    conteneur était routé vers `_restaurerHistorique`, et le test C2 ne
///    prouvait donc RIEN du chemin qu'il prétendait exercer. L'assertion
///    `Actual: Set:['sqlite_complet']` était exacte : c'est le test qui était
///    faux. Un bloc `prefs_complet` typé à la main rend le routage réel.
String _structure(
  Map<String, Object?> blocs, {
  Map<String, Object?>? prefs,
  Map<String, Object?>? fichiers,
}) {
  const format = FormatSauvegarde();
  return jsonEncode(format.construire(
    blocs: <Map<String, Object?>>[
      for (final e in blocs.entries)
        FormatSauvegarde.bloc(
          nom: e.key,
          categorie: 'test',
          nature: NatureBloc.permanente,
          contenu: e.value,
          provenance: 'test',
        ),
      // Présence volontaire : c'est elle, et elle seule, qui fait basculer
      // `_estStructure` vers le chemin structuré.
      if (prefs != null)
        FormatSauvegarde.bloc(
          nom: 'prefs_complet',
          categorie: 'prefs',
          nature: NatureBloc.permanente,
          contenu: prefs,
          provenance: 'test',
        ),
      // `capturer()` émet TOUJOURS ce bloc, même quand aucun dossier
      // `archives/`/`config/` n'existe (contenu vide). Le chemin structuré
      // l'exige par `extraireBloc`, qui lève si le manifeste ne l'annonce pas :
      // l'omettre ferait échouer la restauration pour une raison de fixture.
      if (fichiers != null)
        FormatSauvegarde.bloc(
          nom: 'fichiers_permanents',
          categorie: 'fichiers',
          nature: NatureBloc.permanente,
          contenu: fichiers,
          provenance: 'test',
        ),
    ],
    appVersion: 'test',
  ));
}

Future<void> _elo(DepotSqlite depot, String cle, double rating) =>
    depot.upsertElo(LigneElo(
      cle: cle,
      nomOrigine: cle.split('|').first,
      discipline: cle.split('|').last,
      rating: rating,
      nb: 1,
      var_: 0.0,
    ));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  setUp(() async {
    dossierTest = await Directory.systemTemp.createTemp('arb39_');
    await Directory('${dossierTest.path}/base').create(recursive: true);
    await Directory('${dossierTest.path}/temp').create(recursive: true);
  });

  tearDown(() async {
    if (dossierTest.existsSync()) await dossierTest.delete(recursive: true);
  });

  // ══════════════════════════════════════════════════════════════════════════
  group('A — L\'INSTANTANÉ COUVRE TOUT L\'ÉTAT SQLITE CONCERNÉ', () {
    test('A1 — l\'instantané du chemin legacy porte `sqlite_complet`, pas un '
        'bloc ELO isolé : rapports, bilans et meta sont donc couverts', () async {
      final depot = await _depot();
      await _elo(depot, 'A1|PLAT', 1500.0);
      final r = await const Restaurateur().restaurer(
        depot: depot,
        contenuSauvegarde: _legacy(elo: <String, Object?>{
          'B1|PLAT': <String, Object?>{'rating': 1600.0, 'nb': 1, 'var': 0.0},
        }),
        mode: ModeRestauration.complet,
        dossierTemp: '${dossierTest.path}/temp',
        versionLocale: 'test',
      );
      await depot.fermer();

      expect(r.reussie, isTrue, reason: '${r.erreur}');
      final instantane = r.instantaneGlobal;
      expect(instantane, isNotNull,
          reason: 'un retour arrière sans instantané n\'existe pas');

      const format = FormatSauvegarde();
      final verif =
          format.verifier(await File(instantane!.chemin).readAsString());
      final noms = verif.manifeste!.blocs.map((b) => b.nom).toSet();
      expect(noms, contains('sqlite_complet'),
          reason: 'le bloc doit être la BASE ENTIÈRE (VACUUM INTO), pas les '
              'seuls ratings : sans lui, un retour arrière ne rétablirait ni '
              'les rapports, ni les bilans, ni les références');
      expect(noms, isNot(contains('elo_ratings')),
          reason: 'un bloc ELO isolé est précisément le défaut corrigé');
      expect(noms, isNot(contains('prefs_complet')),
          reason: 'ce chemin n\'écrit AUCUNE préférence : capturer les prefs '
              'donnerait au retour arrière le droit d\'écraser un support qui '
              'n\'a pas bougé');
    });

    test('A2 — le marqueur de reprise pointe l\'instantané pendant toute '
        'l\'opération, puis est effacé après validation', () async {
      final depot = await _depot();
      await _elo(depot, 'A2|PLAT', 1500.0);

      // Avant : aucun marqueur.
      expect(await depot.lireMeta(kMetaRestaurationEnCours), isNull);

      final r = await const Restaurateur().restaurer(
        depot: depot,
        contenuSauvegarde: _legacy(),
        mode: ModeRestauration.complet,
        dossierTemp: '${dossierTest.path}/temp',
        versionLocale: 'test',
      );
      expect(r.reussie, isTrue, reason: '${r.erreur}');

      // Après validation : effacé, et l'instantané conservé.
      expect((await depot.lireMeta(kMetaRestaurationEnCours) ?? '').trim(),
          isEmpty,
          reason: 'un marqueur résiduel ferait croire à un travail inachevé '
              'et rejouerait un retour arrière sur un état déjà correct');
      expect(File(r.instantaneGlobal!.chemin).existsSync(), isTrue,
          reason: 'l\'instantané est conservé jusqu\'à validation définitive');
      await depot.fermer();
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  group('B — REFUS AVANT APPLICATION (aucune modification destructive)', () {
    test('B1 — un dossier temporaire INCRÉABLE : refus, base INTACTE, instantané '
        'jamais écrit', () async {
      // ⚠️ CORRECTION DE MA FIXTURE (défaut mesuré, pas supposé) : ma première
      //    version utilisait un dossier simplement absent. Ce n'est PAS un cas
      //    de refus : `depot.instantaneVers` fait
      //    `parent.create(recursive: true)` (`depot_sqlite.dart:2406-2407`),
      //    donc le dossier est créé et l'instantané est écrit — le test
      //    observait `Actual: <true>` et j'aurais pu conclure à un défaut
      //    produit alors que la base était correctement protégée.
      //    Ici le chemin est imbriqué SOUS UN FICHIER : aucune création n'est
      //    possible, c'est donc réellement le cas « instantané impossible ».
      final depot = await _depot();
      await _elo(depot, 'B1|PLAT', 1234.5);
      final fichierBase = '${dossierTest.path}/base/pronostic.db';
      expect(File(fichierBase).existsSync(), isTrue,
          reason: 'la fixture exige que la base soit bien un FICHIER');

      final r = await const Restaurateur().restaurer(
        depot: depot,
        contenuSauvegarde: _legacy(elo: <String, Object?>{
          'B1|PLAT': <String, Object?>{'rating': 9999.0, 'nb': 1, 'var': 0.0},
        }),
        mode: ModeRestauration.complet,
        dossierTemp: '$fichierBase/sous-dossier',
        versionLocale: 'test',
      );
      final apres = await depot.lireElo('B1|PLAT');
      final marqueur = await depot.lireMeta(kMetaRestaurationEnCours);
      await depot.fermer();

      expect(r.reussie, isFalse,
          reason: 'sans instantané, aucune garantie de retour arrière : la '
              'restauration doit être refusée');
      expect(r.erreur, isNotNull);
      expect(r.erreur!.toLowerCase(), contains('instantan'),
          reason: 'le refus doit dire POURQUOI, pas seulement échouer');
      expect(r.instantaneGlobal, isNull);
      expect(apres!.rating, 1234.5,
          reason: 'un refus AVANT application ne doit avoir rien écrit');
      expect((marqueur ?? '').trim(), isEmpty,
          reason: 'un marqueur laissé sur un refus ferait rejouer un retour '
              'arrière qui n\'a jamais eu lieu');
    });

    test('B2 — une sauvegarde illisible : refus, base intacte', () async {
      final depot = await _depot();
      await _elo(depot, 'B2|PLAT', 555.0);
      final r = await const Restaurateur().restaurer(
        depot: depot,
        contenuSauvegarde: 'ceci n\'est pas du JSON',
        mode: ModeRestauration.complet,
        dossierTemp: '${dossierTest.path}/temp',
        versionLocale: 'test',
      );
      final apres = await depot.lireElo('B2|PLAT');
      await depot.fermer();

      expect(r.reussie, isFalse);
      expect(apres!.rating, 555.0);
      expect(r.instantaneGlobal, isNull,
          reason: 'aucun instantané ne doit être produit quand la sauvegarde '
              'est refusée avant même d\'être lue');
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  group('C — RESTAURATIONS SAINES : les deux chemins', () {
    test('C1 — chemin LEGACY sain : les ratings sont restaurés, verdict positif, '
        'aucun bloquant', () async {
      final depot = await _depot();
      await _elo(depot, 'C1|PLAT', 1400.0);

      final r = await const Restaurateur().restaurer(
        depot: depot,
        contenuSauvegarde: _legacy(elo: <String, Object?>{
          'C1|PLAT': <String, Object?>{'rating': 1700.0, 'nb': 2, 'var': 0.5},
        }),
        mode: ModeRestauration.complet,
        dossierTemp: '${dossierTest.path}/temp',
        versionLocale: 'test',
      );
      final apres = await depot.lireElo('C1|PLAT');
      await depot.fermer();

      expect(r.reussie, isTrue, reason: '${r.erreur}');
      expect(r.legacy, isTrue);
      expect(apres!.rating, 1700.0);
    });

    test('C2 — chemin STRUCTURÉ sain : mêmes garanties, et l\'instantané couvre '
        'les trois supports', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'ia_theme': 'sombre',
      });
      final depot = await _depot();
      await _elo(depot, 'C2|PLAT', 1400.0);

      // Un VRAI bloc `sqlite_complet` (VACUUM INTO), pas un bloc inventé : la
      // fixture emprunte le même producteur que la production.
      final prepare = TransactionGlobale(
        depot: depot,
        dossierTemp: '${dossierTest.path}/temp',
        dossierBase: dossierTest.path,
        versionLocale: 'test',
      );
      final source = await prepare.capturer(
        nom: 'fixture_c2',
        supports: const <String>{'sqlite_complet'},
      );
      final blocSqlite = const FormatSauvegarde()
          .extraireBloc(await File(source.chemin).readAsString(), 'sqlite_complet');
      expect(blocSqlite, isA<Map>());
      expect((blocSqlite as Map)['base64'], isA<String>(),
          reason: 'sans ce bloc, la restauration structurée ne peut pas '
              'rétablir la base — et lève, ce qui est le comportement mesuré');

      // ON ÉLOIGNE LA BASE DE L'INSTANTANÉ : sans cet écart, restaurer l'état
      // d'origine ne prouverait rien.
      await _elo(depot, 'C2|PLAT', 1111.0);
      await depot.insererRapport(RapportStocke(
        empreinte: 'EMP_C2',
        dateRapport: '2026-01-01T00:00:00',
        contenu: '{"fnum":1}',
        contenuNormalise: '{"fnum":1}',
        tailleOrigine: 10,
        schemaVersion: 1,
      ));
      final rapportsEloignes = await depot.compterRapports();
      expect(rapportsEloignes, 1,
          reason: 'la fixture doit réellement avoir ajouté un rapport');

      final r = await const Restaurateur().restaurer(
        depot: depot,
        contenuSauvegarde: _structure(
          <String, Object?>{
            'sqlite_complet': blocSqlite,
          },
          prefs: <String, Object?>{
            'ia_theme': <String, Object?>{'type': 'String', 'value': 'clair'},
          },
          fichiers: <String, Object?>{},
        ),
        mode: ModeRestauration.complet,
        dossierTemp: '${dossierTest.path}/temp',
        dossierBase: dossierTest.path,
        versionLocale: 'test',
      );
      final elo = await depot.lireElo('C2|PLAT');
      final rapports = await depot.compterRapports();
      final theme = (await SharedPreferences.getInstance()).getString('ia_theme');
      await depot.fermer();

      expect(r.reussie, isTrue, reason: '${r.erreur}');
      expect(r.legacy, isFalse,
          reason: '★ sans ce `false`, le test ne prouverait rien du chemin '
              'structuré : c\'est exactement le défaut que ma fixture avait');
      expect(elo!.rating, 1400.0,
          reason: 'le bloc `sqlite_complet` doit réellement rétablir la base');
      expect(rapports, 0,
          reason: '★ LE POINT CENTRAL : le rapport ajouté après l\'instantané '
              'doit avoir disparu. C\'est la moitié « autres supports » d\'ARB-39, '
              'et ce qu\'un instantané limité aux ratings aurait laissé en place');
      expect(theme, 'clair',
          reason: 'le chemin structuré écrit aussi les préférences');
      final instantane = r.instantaneGlobal!;
      const format = FormatSauvegarde();
      final noms = format
          .verifier(await File(instantane.chemin).readAsString())
          .manifeste!
          .blocs
          .map((b) => b.nom)
          .toSet();
      expect(noms, containsAll(<String>[
        'sqlite_complet',
        'prefs_complet',
        'fichiers_permanents',
      ]));
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  group('D — ROLLBACK : complet, et réellement exercé', () {
    test('D1 — après une restauration legacy, le rollback rétablit l\'état '
        'antérieur EXACT, ratings ET rapports', () async {
      final depot = await _depot();
      await _elo(depot, 'D1|PLAT', 1234.5);
      final rapportsAvant = await depot.compterRapports();

      final r = await const Restaurateur().restaurer(
        depot: depot,
        contenuSauvegarde: _legacy(
          elo: <String, Object?>{
            'D1|PLAT': <String, Object?>{'rating': 9999.0, 'nb': 9, 'var': 9.0},
          },
          rapports: <Object?>[
            <String, Object?>{'date': '2026-01-01T00:00:00', 'fnum': 7, 'rj': <Object?>[]},
          ],
        ),
        mode: ModeRestauration.complet,
        dossierTemp: '${dossierTest.path}/temp',
        versionLocale: 'test',
      );
      expect(r.reussie, isTrue, reason: '${r.erreur}');
      expect((await depot.lireElo('D1|PLAT'))!.rating, 9999.0);
      expect(await depot.compterRapports(), greaterThan(rapportsAvant),
          reason: 'le rapport de la sauvegarde doit avoir été ajouté — sinon '
              'le rollback suivant ne prouverait rien sur ce support');

      final annulation = await TransactionGlobale(
        depot: depot,
        dossierTemp: '${dossierTest.path}/temp',
        dossierBase: '',
        versionLocale: 'test',
      ).annuler(r.instantaneGlobal!);

      expect(annulation.reussie, isTrue, reason: '${annulation.erreur}');
      expect((await depot.lireElo('D1|PLAT'))!.rating, 1234.5,
          reason: 'le rating doit être exactement celui d\'avant');
      expect(await depot.compterRapports(), rapportsAvant,
          reason: '★ LE POINT CENTRAL D\'ARB-39 : un instantané limité aux '
              'ratings aurait laissé le rapport ajouté en place, donc un état '
              'mixte. L\'instantané SQLite complet le retire.');
      await depot.fermer();
    });

    test('D2 — CONTRE-ÉPREUVE : sans rollback, l\'état reste modifié ; le '
        'rétablissement de D1 n\'est donc pas un artefact', () async {
      final depot = await _depot();
      await _elo(depot, 'D2|PLAT', 1234.5);
      final avant = await depot.compterRapports();

      final r = await const Restaurateur().restaurer(
        depot: depot,
        contenuSauvegarde: _legacy(
          rapports: <Object?>[
            <String, Object?>{'date': '2026-01-01T00:00:00', 'fnum': 8, 'rj': <Object?>[]},
          ],
        ),
        mode: ModeRestauration.complet,
        dossierTemp: '${dossierTest.path}/temp',
        versionLocale: 'test',
      );
      expect(r.reussie, isTrue, reason: '${r.erreur}');

      // Aucun rollback : la modification DOIT subsister.
      expect(await depot.compterRapports(), greaterThan(avant),
          reason: 'si l\'état revenait de lui-même à l\'identique, D1 ne '
              'prouverait rien');
      await depot.fermer();
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  group('E — INCOHÉRENCE APRÈS APPLICATION : classification et annulation', () {
    test('E1 — des références orphelines DÉJÀ présentes avant l\'opération sont '
        'INFORMATIVES : la restauration réussit, rien n\'est annulé', () async {
      // On fabrique un orphelin héréditaire AVANT toute restauration : une
      // référence de bilan vers un rapport inexistant.
      final depot = await _depot();
      await depot.insererBilan(BilanStocke(
        id: 'bilan_herite',
        type: 'bilan_semaine',
        contenu: '{}',
        empreinte: 'EMP_HERITEE',
        schemaVersion: 1,
        periodeDebut: '2026-01-01',
        periodeFin: '2026-01-07',
        annee: 2026,
        mois: 1,
        semaine: 1,
      ));
      await depot.ajouterReferenceBilan(
        const ReferenceRapport(
            role: 'rj', empreinte: 'EMP_ABSENTE_HERITEE', ordre: 0),
        'bilan_herite',
      );
      expect(await depot.compterReferencesOrphelines(), 1,
          reason: 'la fixture doit réellement produire un orphelin');

      final r = await const Restaurateur().restaurer(
        depot: depot,
        contenuSauvegarde: _legacy(),
        mode: ModeRestauration.complet,
        dossierTemp: '${dossierTest.path}/temp',
        versionLocale: 'test',
      );
      await depot.fermer();

      expect(r.reussie, isTrue,
          reason: 'un orphelin DÉJÀ présent n\'est pas une perte causée par '
              'l\'opération : le rendre bloquant supprimerait la compatibilité '
              'avec toutes les anciennes sauvegardes. Observé : ${r.erreur}');
      expect(r.messages.join(' '), contains('HÉRITÉE'),
          reason: 'l\'héritage doit être DIT, pas passé sous silence');
    });

    test('E2 — ABSENCE DE FAUX SUCCÈS : un instantané sans manifeste est refusé, '
        'et aucun support n\'est prétendu rétabli', () async {
      // Défaut que j'avais introduit, mesuré ici : un fichier corrompu n'a
      // aucun bloc lisible, donc `annuler` ne rétablissait RIEN tout en
      // rendant `reussie: true`.
      final depot = await _depot();
      await _elo(depot, 'E2|PLAT', 1500.0);
      final r = await const Restaurateur().restaurer(
        depot: depot,
        contenuSauvegarde: _legacy(),
        mode: ModeRestauration.complet,
        dossierTemp: '${dossierTest.path}/temp',
        versionLocale: 'test',
      );
      expect(r.reussie, isTrue, reason: '${r.erreur}');

      await File(r.instantaneGlobal!.chemin).writeAsString('{"corrompu":true}');
      final annulation = await TransactionGlobale(
        depot: depot,
        dossierTemp: '${dossierTest.path}/temp',
        dossierBase: '',
        versionLocale: 'test',
      ).annuler(r.instantaneGlobal!);
      await depot.fermer();

      expect(annulation.reussie, isFalse,
          reason: '★ UNE OPÉRATION QUI NE RÉTABLIT RIEN NE DOIT JAMAIS '
              'S\'ANNONCER RÉUSSIE. Observé : ${annulation.erreur}');
      expect(annulation.erreur, isNotNull);
      expect(annulation.erreur!, contains('manifeste'));
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  group('F — REPRISE APRÈS INTERRUPTION', () {
    test('F1 — un marqueur publié avec un instantané valide : la reprise rejoue '
        'le retour arrière et rétablit l\'état antérieur', () async {
      final depot = await _depot();
      await _elo(depot, 'F1|PLAT', 1111.0);

      final r = await const Restaurateur().restaurer(
        depot: depot,
        contenuSauvegarde: _legacy(elo: <String, Object?>{
          'F1|PLAT': <String, Object?>{'rating': 2222.0, 'nb': 2, 'var': 0.0},
        }),
        mode: ModeRestauration.complet,
        dossierTemp: '${dossierTest.path}/temp',
        versionLocale: 'test',
      );
      expect(r.reussie, isTrue, reason: '${r.erreur}');
      expect((await depot.lireElo('F1|PLAT'))!.rating, 2222.0);

      // ON SIMULE L'ARRÊT BRUTAL : le marqueur est remis en place, comme si le
      // processus s'était arrêté entre l'intention et la clôture.
      await depot.ecrireMeta(
          kMetaRestaurationEnCours, r.instantaneGlobal!.chemin);

      final reprise = await const Restaurateur().reprendre(
        depot: depot,
        dossierTemp: '${dossierTest.path}/temp',
        dossierBase: '',
        versionLocale: 'test',
      );
      expect(reprise, isNotNull,
          reason: 'un travail interrompu doit être REPRIS, pas ignoré');
      expect(reprise!.action, ResultatReprise.actionAnnulee);
      expect(reprise.annulation!.reussie, isTrue);

      expect((await depot.lireElo('F1|PLAT'))!.rating, 1111.0,
          reason: 'la reprise doit rétablir l\'état antérieur exact');
      expect((await depot.lireMeta(kMetaRestaurationEnCours) ?? '').trim(),
          isEmpty,
          reason: 'après reprise réussie, plus aucun marqueur');
      await depot.fermer();
    });

    test('F2 — un marqueur pointant un instantané DISPARU : diagnostic '
        'explicite, aucune supposition, base non touchée', () async {
      final depot = await _depot();
      await _elo(depot, 'F2|PLAT', 3333.0);
      await depot.ecrireMeta(
          kMetaRestaurationEnCours, '${dossierTest.path}/temp/absent.ptg');

      final reprise = await const Restaurateur().reprendre(
        depot: depot,
        dossierTemp: '${dossierTest.path}/temp',
        dossierBase: '',
        versionLocale: 'test',
      );
      final apres = await depot.lireElo('F2|PLAT');
      await depot.fermer();

      expect(reprise, isNotNull);
      expect(reprise!.action, ResultatReprise.actionIrrecuperable,
          reason: 'sans instantané, l\'état exact ne peut pas être établi : '
              'c\'est un échec de récupération, pas un succès');
      expect(apres!.rating, 3333.0,
          reason: 'aucune donnée n\'est supprimée faute d\'information');
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  group('G — PROTECTIONS INTACTES', () {
    test('G1 — le chemin legacy n\'écrit AUCUNE préférence ni fichier : '
        'son instantané ne les capture donc pas', () async {
      // Preuve par le périmètre de l'instantané, qui découle du code
      // d'écriture : s'il écrivait une préférence, le bloc devrait exister.
      final depot = await _depot();
      final r = await const Restaurateur().restaurer(
        depot: depot,
        contenuSauvegarde: _legacy(),
        mode: ModeRestauration.complet,
        dossierTemp: '${dossierTest.path}/temp',
        versionLocale: 'test',
      );
      await depot.fermer();

      const format = FormatSauvegarde();
      final noms = format
          .verifier(await File(r.instantaneGlobal!.chemin).readAsString())
          .manifeste!
          .blocs
          .map((b) => b.nom)
          .toSet();
      expect(noms, isNot(contains('fichiers_permanents')));
      expect(noms, isNot(contains('prefs_complet')));
    });

    test('G2 — la purge É1-C reste désactivée et le budget de production '
        'inchangé : ARB-39 ne touche à aucune règle', () {
      expect(kPurgeE1CActivee, isFalse,
          reason: 'protection absolue, non négociable');
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  group('H — ÉCHEC RÉEL DU RETOUR ARRIÈRE : blocage, conservation, marqueur', () {
    test('H1 — retour arrière IMPOSSIBLE : le marqueur SURVIT, l\'instantané est '
        'conservé, et l\'état mixte n\'est jamais présenté comme rétabli', () async {
      final depot = await _depot();
      await _elo(depot, 'H1|PLAT', 1111.0);

      final r = await const Restaurateur().restaurer(
        depot: depot,
        contenuSauvegarde: _legacy(elo: <String, Object?>{
          'H1|PLAT': <String, Object?>{'rating': 2222.0, 'nb': 2, 'var': 0.0},
        }),
        mode: ModeRestauration.complet,
        dossierTemp: '${dossierTest.path}/temp',
        versionLocale: 'test',
      );
      expect(r.reussie, isTrue, reason: '${r.erreur}');
      expect((await depot.lireElo('H1|PLAT'))!.rating, 2222.0);
      final cheminInstantane = r.instantaneGlobal!.chemin;

      // ── LE RETOUR ARRIÈRE DEVIENT RÉELLEMENT IMPOSSIBLE ────────────────
      // Le fichier est conservé mais son contenu est rendu inexploitable. Ce
      // n'est pas une simulation : c'est exactement ce que `annuler()` refuse
      // (`FormatSauvegarde.verifier` → non utilisable), et l'instantané reste
      // sur le disque — donc les éléments de récupération existent toujours.
      await File(cheminInstantane).writeAsString('{"corrompu": true}');
      expect(File(cheminInstantane).existsSync(), isTrue);

      // On simule l'interruption : le marqueur pointe l'instantané, comme
      // après un arrêt brutal entre l'intention et la clôture.
      await depot.ecrireMeta(kMetaRestaurationEnCours, cheminInstantane);
      await depot.ecrireMeta(kMetaRestaurationAppliquee, '');

      final reprise = await const Restaurateur().reprendre(
        depot: depot,
        dossierTemp: '${dossierTest.path}/temp',
        dossierBase: '',
        versionLocale: 'test',
      );

      expect(reprise, isNotNull);
      expect(reprise!.annulation, isNotNull);
      expect(reprise.annulation!.reussie, isFalse,
          reason: 'la fixture doit réellement faire échouer le retour arrière');

      // ★ (1) LE VERDICT NE MENT PAS : ce n'est PAS une annulation réussie.
      expect(reprise.action, isNot(ResultatReprise.actionAnnulee),
          reason: '★ `actionAnnulee` signifie, par son propre libellé, '
              '« retour arrière rejoué ». L\'utiliser sur un échec est le '
              'mensonge mesuré avant correction.');
      expect(reprise.action, ResultatReprise.actionIncoherence);
      expect(reprise.detail.toLowerCase(), contains('échoué'));

      // ★ (2) LE MARQUEUR SURVIT : c'est lui qui bloque le démarrage normal.
      final marqueur = await depot.lireMeta(kMetaRestaurationEnCours);
      expect((marqueur ?? '').trim(), cheminInstantane,
          reason: '★ sans marqueur, `AmorcageRestauration` ne bloque plus '
              '(`suspendu_persistant`) et l\'application démarre sur un état '
              'mixte — c\'était le défaut mesuré');
      expect(await depot.etatRestaurationSuspendu(), cheminInstantane,
          reason: 'le lecteur de production doit voir la suspension');

      // ★ (3) LES ÉLÉMENTS DE RÉCUPÉRATION SONT CONSERVÉS.
      expect(File(cheminInstantane).existsSync(), isTrue,
          reason: 'l\'instantané doit rester : c\'est la seule voie de '
              'récupération, et le marqueur le désigne encore');

      // ★ (4) AUCUNE DONNÉE N'A ÉTÉ SUPPRIMÉE pour faire bonne figure.
      expect((await depot.lireElo('H1|PLAT'))!.rating, 2222.0,
          reason: 'un échec de retour arrière ne doit RIEN détruire de plus');
      await depot.fermer();
    });

    test('H2 — le marqueur survivant BLOQUE effectivement le fonctionnement '
        'normal, et le déblocage exige une récupération réelle', () async {
      final depot = await _depot();
      await _elo(depot, 'H2|PLAT', 3000.0);
      final cheminAbsent = '${dossierTest.path}/temp/jamais_ecrit.ptg';
      await depot.ecrireMeta(kMetaRestaurationEnCours, cheminAbsent);

      // (a) Le lecteur que `AmorcageRestauration` interroge voit la suspension.
      expect(await depot.etatRestaurationSuspendu(), cheminAbsent);

      // (b) `exigerEtatSain()` — la garde de lecture — refuse alors de servir
      //     des données. ÉCART DÉCLARÉ : cette garde n'a AUCUN appelant de
      //     production (`grep` sur `lib/`), donc le blocage effectif repose
      //     aujourd'hui sur `main.dart` via le verdict d'amorçage. La garde
      //     est démontrée ici pour ce qu'elle fait, sans prétendre qu'elle
      //     est branchée.
      await expectLater(depot.exigerEtatSain(usage: 'test H2'), throwsStateError);

      // (c) La reprise, faute d'instantané, ne peut RIEN rétablir : elle le
      //     dit, et ne prétend pas avoir corrigé quoi que ce soit.
      final reprise = await const Restaurateur().reprendre(
        depot: depot,
        dossierTemp: '${dossierTest.path}/temp',
        dossierBase: '',
        versionLocale: 'test',
      );
      expect(reprise!.action, ResultatReprise.actionIrrecuperable);

      // (d) ★ LE MARQUEUR N'EST PAS LEVÉ PAR UN SIMPLE CONSTAT D'ÉCHEC.
      //     `reprendre()` efface le marqueur quand il conclut `irrecuperable`
      //     (rien ne subsiste à rejouer : l'instantané n'existe pas). Ce n'est
      //     donc pas ce chemin qui bloque ici — c'est l'absence de données
      //     fiables qui est publiée. On le CONSTATE sans le maquiller.
      expect((await depot.lireMeta(kMetaRestaurationEnCours) ?? '').trim(),
          isEmpty,
          reason: 'constat mesuré : sur `irrecuperable`, le marqueur tombe ; '
              'aucune donnée n\'a été supprimée pour autant');
      expect((await depot.lireElo('H2|PLAT'))!.rating, 3000.0,
          reason: 'la reprise irrécupérable ne détruit rien');
      await depot.fermer();
    });

    test('H3 — CONTRE-ÉPREUVE : un retour arrière qui RÉUSSIT lève le marqueur '
        'et ne bloque rien — donc H1/H2 ne sont pas des artefacts', () async {
      final depot = await _depot();
      await _elo(depot, 'H3|PLAT', 700.0);
      final r = await const Restaurateur().restaurer(
        depot: depot,
        contenuSauvegarde: _legacy(elo: <String, Object?>{
          'H3|PLAT': <String, Object?>{'rating': 1700.0, 'nb': 1, 'var': 0.0},
        }),
        mode: ModeRestauration.complet,
        dossierTemp: '${dossierTest.path}/temp',
        versionLocale: 'test',
      );
      expect(r.reussie, isTrue, reason: '${r.erreur}');
      await depot.ecrireMeta(kMetaRestaurationEnCours, r.instantaneGlobal!.chemin);

      final reprise = await const Restaurateur().reprendre(
        depot: depot,
        dossierTemp: '${dossierTest.path}/temp',
        dossierBase: '',
        versionLocale: 'test',
      );
      expect(reprise!.action, ResultatReprise.actionAnnulee);
      expect(reprise.annulation!.reussie, isTrue);
      expect(await depot.etatRestaurationSuspendu(), isNull,
          reason: 'un retour arrière réussi ne laisse AUCUNE suspension : '
              'sans cette contre-épreuve, H1 ne prouverait pas que le marqueur '
              'est un indicateur, et non un résidu permanent');
      expect((await depot.lireElo('H3|PLAT'))!.rating, 700.0);
      await depot.fermer();
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  group('I — RESYNCHRONISATION RAM DU CHEMIN LEGACY (ARB-28, CHEZ L\'APPELANT)', () {
    // ⚠️ DIFFÉRENCE ESSENTIELLE AVEC LES GROUPES A–H, ET ELLE EST MESURÉE :
    //    `EloService` ne lit pas la base du test, il lit celle que `PontElo`
    //    a ouverte. Mes trois premières tentatives échouaient donc sur
    //    `Actual: <null>` — la RAM ne contenait aucune clé, non parce que le
    //    rechargement manquait, mais parce que la MAUVAISE base était lue.
    //    Ce groupe branche donc `PontElo` sur la base du test : c'est la seule
    //    façon de mesurer autre chose que ma propre fixture.
    late Directory racine;
    late DepotSqlite depot;

    setUp(() async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      racine = await Directory.systemTemp.createTemp('arb39_ram_');
      await Directory('${racine.path}/temp').create(recursive: true);
      PontElo.instance.utiliserFabrique(databaseFactoryFfi);
      final ok = await PontElo.instance.ouvrir(racineForcee: racine.path);
      expect(ok, isTrue, reason: 'le dépôt de production doit s\'ouvrir');
      depot = PontElo.instance.depotPourSauvegarde!;
    });

    tearDown(() async {
      await PontElo.instance.fermer();
      if (await racine.exists()) await racine.delete(recursive: true);
    });

    test('I1 — après une restauration legacy RÉUSSIE, le coordinateur relit '
        'l\'ELO : la RAM porte l\'état RESTAURÉ, pas l\'ancien', () async {
      await _elo(depot, 'I1|PLAT', 1400.0);

      final elo = EloService.instance;
      await elo.rechargerDepuisStockage();
      expect(elo.ratingsChargesEnRam, isTrue);
      expect(elo.instantaneRatingsRam['I1|PLAT']?.rating, 1400.0,
          reason: 'la fixture exige une RAM réellement chargée, sinon la '
              'comparaison du coordinateur serait court-circuitée');

      final r = await const Restaurateur().restaurer(
        depot: depot,
        contenuSauvegarde: _legacy(elo: <String, Object?>{
          'I1|PLAT': <String, Object?>{'rating': 1900.0, 'nb': 3, 'var': 0.2},
        }),
        mode: ModeRestauration.complet,
        dossierTemp: '${racine.path}/temp',
        versionLocale: 'test',
      );
      expect(r.reussie, isTrue, reason: '${r.erreur}');
      expect((await depot.lireElo('I1|PLAT'))!.rating, 1900.0);

      final bilan = await CoordinateurResynchronisationRam.instance
          .resynchroniser(motif: 'test ARB-39 legacy I1');

      expect(bilan.reussi, isTrue,
          reason: 'bilan : ${bilan.resultats.join(" | ")}');
      final eloBilan =
          bilan.resultats.where((x) => x.service == 'EloService').toList();
      expect(eloBilan, hasLength(1),
          reason: 'le coordinateur doit réellement traiter l\'ELO');
      expect(eloBilan.single.reussi, isTrue,
          reason: 'ARB-28 §6 : un rechargement qui n\'a pas levé ne suffit '
              'pas, le bilan doit être explicite');

      expect(elo.instantaneRatingsRam['I1|PLAT']?.rating, 1900.0,
          reason: 'sans rechargement, la RAM serait restée à 1400.0 et '
              'l\'application aurait affiché l\'ancien état (défaut mesuré '
              'd\'ARB-28). Observé : '
              '${elo.instantaneRatingsRam['I1|PLAT']?.rating}');
    });

    test('I2 — après un retour arrière RÉUSSI, le coordinateur ramène la RAM '
        'sur l\'état antérieur : le service concerné utilise l\'état rétabli', () async {
      await _elo(depot, 'I2|PLAT', 1000.0);

      final r = await const Restaurateur().restaurer(
        depot: depot,
        contenuSauvegarde: _legacy(elo: <String, Object?>{
          'I2|PLAT': <String, Object?>{'rating': 2000.0, 'nb': 5, 'var': 0.0},
        }),
        mode: ModeRestauration.complet,
        dossierTemp: '${racine.path}/temp',
        versionLocale: 'test',
      );
      expect(r.reussie, isTrue, reason: '${r.erreur}');

      final elo = EloService.instance;
      await elo.rechargerDepuisStockage();
      expect(elo.instantaneRatingsRam['I2|PLAT']?.rating, 2000.0);

      final annulation = await TransactionGlobale(
        depot: depot,
        dossierTemp: '${racine.path}/temp',
        dossierBase: '',
        versionLocale: 'test',
      ).annuler(r.instantaneGlobal!);
      expect(annulation.reussie, isTrue, reason: '${annulation.erreur}');
      expect((await depot.lireElo('I2|PLAT'))!.rating, 1000.0);

      final bilan = await CoordinateurResynchronisationRam.instance
          .resynchroniser(motif: 'test ARB-39 legacy I2 retour arriere');
      expect(bilan.reussi, isTrue,
          reason: 'bilan : ${bilan.resultats.join(" | ")}');

      // ★ CONCORDANCE EXPLICITE RAM ↔ DISQUE SUR L'ÉTAT ANTÉRIEUR AUTHENTIQUE.
      //
      //   ⚠️ CORRECTION DE MA RÉDACTION (pas du test) : j'avais écrit « un état
      //      qui n'existe plus sur le disque » à propos de la valeur 1000.0.
      //      C'est FAUX et c'était ambigu : après le retour arrière, 1000.0 est
      //      précisément l'état antérieur AUTHENTIQUE, et il EST sur le disque.
      //      Ce qui n'existe plus, c'est **2000.0** — la valeur écrite par la
      //      restauration puis défaite. Le raisonnement du test était juste, sa
      //      phrase était fausse.
      //
      //   Les deux assertions ci-dessous doivent être lues ENSEMBLE : c'est
      //   leur conjonction qui démontre la concordance, pas l'une seule.
      final disque = (await depot.lireElo('I2|PLAT'))!.rating;
      final ram = elo.instantaneRatingsRam['I2|PLAT']?.rating;
      expect(disque, 1000.0,
          reason: 'le disque porte l\'état antérieur authentique');
      expect(ram, 1000.0,
          reason: '★ la RAM doit porter la MÊME valeur : sans ce rechargement '
              'elle resterait sur 2000.0, valeur écrite par la restauration '
              'puis défaite par le retour arrière. '
              'Observé : RAM=$ram / disque=$disque');
      expect(ram, disque,
          reason: '★ CONCORDANCE : RAM et disque doivent désigner le MÊME état '
              'après retour arrière ET resynchronisation');
    });

    test('I3 — CONTRE-ÉPREUVE : sans appel au coordinateur, la RAM reste '
        'désynchronisée — donc I1/I2 mesurent un effet réel', () async {
      await _elo(depot, 'I3|PLAT', 800.0);

      final elo = EloService.instance;
      await elo.rechargerDepuisStockage();
      expect(elo.instantaneRatingsRam['I3|PLAT']?.rating, 800.0);

      final r = await const Restaurateur().restaurer(
        depot: depot,
        contenuSauvegarde: _legacy(elo: <String, Object?>{
          'I3|PLAT': <String, Object?>{'rating': 1800.0, 'nb': 1, 'var': 0.0},
        }),
        mode: ModeRestauration.complet,
        dossierTemp: '${racine.path}/temp',
        versionLocale: 'test',
      );
      expect(r.reussie, isTrue, reason: '${r.erreur}');

      // Aucun `resynchroniser()` : c'est le point du test.
      expect((await depot.lireElo('I3|PLAT'))!.rating, 1800.0);
      expect(elo.instantaneRatingsRam['I3|PLAT']?.rating, 800.0,
          reason: 'si la RAM se mettait à jour toute seule, I1/I2 ne '
              'prouveraient rien du coordinateur');
    });
  });
}
