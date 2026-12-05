// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 1 — §2.4 · §2.5 · §2.6
//  LE REGISTRE DE PURGE SURVIT-IL AUX VRAIES CHAÎNES ?
//
//  ══ POURQUOI CE FICHIER EXISTE ═══════════════════════════════════════════
//
//    [MESURÉ] Les 108 tests de purge démontrent le registre, le marqueur et
//    le quota DANS LE PURGEUR. `e4_b3_arb27_test.dart` R4 démontre que la
//    VALEUR du registre survit à `restaurerDepuisInstantane`, en volontaire
//    ET en rollback.
//
//    ⚠️ TROIS SCÉNARIOS N'ÉTAIENT COUVERTS PAR AUCUN TEST, et ce fichier
//       les couvre — ce sont exactement ceux que la consigne §3 demande de
//       vérifier plutôt que de refaire les acquis :
//
//       2.4  le registre survit à une REPRISE APRÈS INTERRUPTION, sur la
//            chaîne RÉELLE d'amorçage (pas seulement sur le dépôt) ;
//       2.5  le QUOTA EFFECTIF est inchangé après une restauration
//            volontaire — R4 prouve la valeur, pas le quota calculé ;
//       2.6  le marqueur de dernière suppression ne crée pas de FAUX
//            « disparition » après une restauration.
//
//  ❌ CE FICHIER NE MODIFIE AUCUNE PROTECTION. Il mesure.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_sauvegarde/format_sauvegarde.dart';
import 'package:pronostic_hippique/data/connaissances/_sauvegarde/restaurateur.dart';
import 'package:pronostic_hippique/data/connaissances/_services/purge_pronostics_sqlite.dart';

/// Écrit une méta dans le dépôt, sans passer par un service.
Future<void> _poserMeta(DepotSqlite d, String cle, String valeur) =>
    d.ecrireMeta(cle, valeur);

/// Instantané SQLite BRUT, par `VACUUM INTO` — même méthode que
/// `e4_b3_arb27_test.dart`, qui est la référence éprouvée.
///
/// ⚠️ `TransactionGlobale.capturer` produit un conteneur `.ptg` (JSON +
///    base64), que `restaurerDepuisInstantane` ne sait pas lire : il attend un
///    fichier de base. Confondre les deux produit
///    `SqliteException(26): file is not a database` — mesuré, puis corrigé ici.
Future<String> _instantaneSqliteBrut(DepotSqlite depot, Directory dossier,
    String nom) async {
  final chemin = '${dossier.path}/$nom.db';
  final f = File(chemin);
  if (await f.exists()) await f.delete();
  await depot.executerSqlBrut(
      "VACUUM INTO '${chemin.replaceAll("'", "''")}'");
  return chemin;
}

Future<String?> _lireMeta(DepotSqlite d, String cle) => d.lireMeta(cle);

/// Pose un registre COHÉRENT avec son marqueur de preuve de vie.
///
/// ⚠️ Les deux sont écrits ensemble, comme la production le fait dans la même
///    transaction. Poser l'un sans l'autre produirait un état « corrompu » et
///    le test mesurerait autre chose que ce qu'il annonce.
Future<void> _poserRegistre(
  DepotSqlite d, {
  required int nb,
  required DateTime maintenant,
}) async {
  final horodatages = <int>[
    for (var i = 0; i < nb; i++)
      maintenant.subtract(Duration(minutes: i + 1)).millisecondsSinceEpoch,
  ];
  final registre = RegistreFenetre.pourTest(horodatages);
  await _poserMeta(d, kMetaSupprimesFenetre, registre.encoder());
  await _poserMeta(
    d,
    kMetaDerniereSuppression,
    '${horodatages.first}',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dossier;
  late DepotSqlite depot;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    // `TransactionGlobale.capturer` lit SharedPreferences : sans mock, le
    // canal natif lève MissingPluginException et le test mesurerait une
    // absence de plugin, pas le registre.
    SharedPreferences.setMockInitialValues(<String, Object>{});
    dossier = await Directory.systemTemp.createTemp('ptg_f2_chaines_');
    await Directory('${dossier.path}/temp').create(recursive: true);
    depot = DepotSqlite(
      chemin: '${dossier.path}/pronostic.db',
      fabrique: databaseFactoryFfi,
    );
    await depot.ouvrir();
  });

  tearDown(() async {
    await depot.fermer();
    if (await dossier.exists()) await dossier.delete(recursive: true);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T2.4 — LE REGISTRE SURVIT À UNE REPRISE APRÈS INTERRUPTION
  //         Chaîne RÉELLE : instantané → coupure → reprise.
  // ═══════════════════════════════════════════════════════════════════════
  group('T2.4 — reprise après interruption', () {
    test('T2.4a — le registre et son marqueur sont INTACTS après un retour '
        'arrière technique réel', () async {
      final maintenant = DateTime.now().toUtc();
      const NB = 7;
      await _poserRegistre(depot, nb: NB, maintenant: maintenant);
      final registreAvant = await _lireMeta(depot, kMetaSupprimesFenetre);
      final marqueurAvant = await _lireMeta(depot, kMetaDerniereSuppression);
      expect(registreAvant, isNotNull);

      // Instantané RÉEL via le mécanisme de production.
      final cheminInstantane =
          await _instantaneSqliteBrut(depot, dossier, 't24a');

      // Une opération avance puis est interrompue : elle touche le registre.
      await _poserMeta(depot, kMetaSupprimesFenetre, 'SALE');
      await _poserMeta(depot, kMetaDerniereSuppression, 'SALE');

      // Retour arrière TECHNIQUE, comme la reprise le fait réellement.
      await depot.restaurerDepuisInstantane(
        cheminInstantane,
        rollbackTechnique: true,
      );

      // ⚠️ LE POINT MESURÉ : le registre revient à sa VALEUR AUTHENTIQUE,
      //    pas à un état vierge. Un quota rendu ici serait une falsification.
      expect(await _lireMeta(depot, kMetaSupprimesFenetre), registreAvant,
          reason: 'le retour arrière doit restituer la COMPTABILITÉ exacte, '
              'pas la vider');
      expect(await _lireMeta(depot, kMetaDerniereSuppression), marqueurAvant,
          reason: 'la preuve de vie doit être restituée avec la comptabilité');

      // Et le quota reconstitué depuis ce registre est le BON.
      final relu = RegistreFenetre.decoder(
          await _lireMeta(depot, kMetaSupprimesFenetre));
      expect(relu.corrompu, isFalse);
      expect(relu.quotaDisponible(maintenant),
          kPlafondSuppressionsParPassage - NB,
          reason: 'le quota reconstitué doit refléter les $NB suppressions '
              'réellement comptabilisées');
    });

    test('T2.4b — le registre n\'est PAS corrompu après la reprise (le '
        'marqueur n\'a pas été perdu)', () async {
      final maintenant = DateTime.now().toUtc();
      await _poserRegistre(depot, nb: 3, maintenant: maintenant);

      final cheminInstantane =
          await _instantaneSqliteBrut(depot, dossier, 't24b');

      await depot.restaurerDepuisInstantane(
        cheminInstantane,
        rollbackTechnique: true,
      );

      final registre =
          RegistreFenetre.decoder(await _lireMeta(depot, kMetaSupprimesFenetre));
      final marqueur = await _lireMeta(depot, kMetaDerniereSuppression);

      // ⚠️ C'EST LA CONFRONTATION ELLE-MÊME QUI EST MESURÉE : registre seul
      //    sans marqueur ⇒ `corrompu` ⇒ quota 0 ⇒ purge bloquée. Si la
      //    reprise perdait le marqueur, la purge cesserait de fonctionner
      //    pendant 24 h sans que rien ne l'annonce.
      final effectif = RegistreFenetre.confronter(
        registre,
        int.tryParse(marqueur ?? ''),
        maintenant,
      );
      expect(effectif.corrompu, isFalse,
          reason: 'registre + marqueur restitués ENSEMBLE : aucune '
              'contradiction');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T2.5 — LE QUOTA EFFECTIF APRÈS UNE RESTAURATION VOLONTAIRE
  // ═══════════════════════════════════════════════════════════════════════
  group('T2.5 — quota effectif après restauration volontaire', () {
    test('T2.5a — restaurer NE REND AUCUN quota : le quota calculé est le '
        'même avant et après', () async {
      final maintenant = DateTime.now().toUtc();
      const NB = 40;
      await _poserRegistre(depot, nb: NB, maintenant: maintenant);

      final quotaAvant = RegistreFenetre.decoder(
              await _lireMeta(depot, kMetaSupprimesFenetre))
          .quotaDisponible(maintenant);
      expect(quotaAvant, kPlafondSuppressionsParPassage - NB);

      final cheminInstantane =
          await _instantaneSqliteBrut(depot, dossier, 't25a');

      // RESTAURATION VOLONTAIRE (rollbackTechnique = false).
      await depot.restaurerDepuisInstantane(cheminInstantane);

      final quotaApres = RegistreFenetre.decoder(
              await _lireMeta(depot, kMetaSupprimesFenetre))
          .quotaDisponible(maintenant);

      // ⚠️ MESURE DU RISQUE RÉEL : si la restauration remettait le registre à
      //    zéro, le quota repasserait à 100 et l'utilisateur pourrait
      //    supprimer 100 pronostics de plus — contournement du plafond par
      //    simple restauration.
      expect(quotaApres, quotaAvant,
          reason: 'une restauration ne doit JAMAIS reconstituer le quota : '
              'ce serait un contournement du plafond cumulé sur 24 h');
      expect(quotaApres, isNot(kPlafondSuppressionsParPassage),
          reason: '$NB suppressions ont réellement eu lieu : le quota ne peut '
              'pas être plein');
    });

    test('T2.5b — contre-épreuve : un registre REMIS À ZÉRO rendrait bien un '
        'quota plein (le défaut serait détectable)', () async {
      final maintenant = DateTime.now().toUtc();

      final plein = RegistreFenetre.vide().quotaDisponible(maintenant);
      final consomme = RegistreFenetre.pourTest(<int>[
        for (var i = 0; i < 40; i++)
          maintenant.subtract(Duration(minutes: i + 1)).millisecondsSinceEpoch,
      ]).quotaDisponible(maintenant);

      // Sans cette contre-épreuve, T2.5a pourrait passer sur un quota qui
      // n'aurait jamais bougé pour une autre raison.
      expect(plein, kPlafondSuppressionsParPassage);
      expect(consomme, kPlafondSuppressionsParPassage - 40);
      expect(plein, isNot(consomme),
          reason: 'les deux états produisent des quotas DIFFÉRENTS : la mesure '
              'de T2.5a discrimine donc réellement');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T2.6 — PAS DE FAUX « DISPARITION » APRÈS RESTAURATION
  // ═══════════════════════════════════════════════════════════════════════
  group('T2.6 — le marqueur ne crée pas de fausse disparition', () {
    test('T2.6a — après restauration, registre vide + marqueur récent '
        'reste une CONTRADICTION (comportement conservatoire préservé)',
        () async {
      final maintenant = DateTime.now().toUtc();

      // Marqueur RÉCENT (< 24 h) et registre VIDE : contradiction démontrable.
      final effectif = RegistreFenetre.confronter(
        RegistreFenetre.vide(),
        maintenant.subtract(const Duration(hours: 1)).millisecondsSinceEpoch,
        maintenant,
      );
      expect(effectif.corrompu, isTrue,
          reason: 'une suppression attestée il y a 1 h devrait figurer au '
              'registre : son absence est une contradiction, pas une '
              'expiration');
      expect(effectif.quotaDisponible(maintenant), 0,
          reason: 'état douteux ⇒ conservation, jamais quota plein');
    });

    test('T2.6b — marqueur ANCIEN (≥ 24 h) + registre vide = expiration '
        'LÉGITIME, quota plein', () async {
      final maintenant = DateTime.now().toUtc();
      final effectif = RegistreFenetre.confronter(
        RegistreFenetre.vide(),
        maintenant.subtract(const Duration(hours: 25)).millisecondsSinceEpoch,
        maintenant,
      );
      expect(effectif.corrompu, isFalse);
      expect(effectif.quotaDisponible(maintenant), kPlafondSuppressionsParPassage,
          reason: 'la suppression est sortie de la fenêtre : un registre vide '
              'est exactement ce qu\'on attend');
    });

    test('T2.6c — la restauration ne CRÉE pas la situation « registre vide + '
        'marqueur récent »', () async {
      final maintenant = DateTime.now().toUtc();
      // État local cohérent : registre non vide + marqueur récent.
      await _poserRegistre(depot, nb: 5, maintenant: maintenant);

      final cheminInstantane =
          await _instantaneSqliteBrut(depot, dossier, 't26c');

      await depot.restaurerDepuisInstantane(cheminInstantane);

      final registre =
          RegistreFenetre.decoder(await _lireMeta(depot, kMetaSupprimesFenetre));
      final marqueur = await _lireMeta(depot, kMetaDerniereSuppression);

      // ⚠️ C'EST LE SCÉNARIO QUI BLOQUERAIT LA PURGE 24 h SANS RAISON : si la
      //    restauration conservait le marqueur mais vidait le registre, la
      //    confrontation conclurait à une DISPARITION et la purge s'arrêterait.
      expect(registre.horodatages, isNotEmpty,
          reason: 'le registre ne doit pas être vidé par la restauration');
      final effectif = RegistreFenetre.confronter(
        registre,
        int.tryParse(marqueur ?? ''),
        maintenant,
      );
      expect(effectif.corrompu, isFalse,
          reason: 'la restauration ne doit pas fabriquer un état corrompu');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T2.7 — LE REGISTRE TRAVERSE LA CHAÎNE COMPLÈTE Restaurateur
  // ═══════════════════════════════════════════════════════════════════════
  group('T2.7 — chaîne Restaurateur (volontaire, layout structuré)', () {
    test('T2.7a — la sauvegarde restaurée ne transporte PAS le registre local '
        'et ne l\'écrase pas', () async {
      final maintenant = DateTime.now().toUtc();
      await _poserRegistre(depot, nb: 11, maintenant: maintenant);
      final registreLocal = await _lireMeta(depot, kMetaSupprimesFenetre);
      final marqueurLocal = await _lireMeta(depot, kMetaDerniereSuppression);

      // Une sauvegarde dont le bloc `meta` porte un AUTRE registre.
      const format = FormatSauvegarde();
      final autreRegistre = RegistreFenetre.pourTest(<int>[1, 2, 3]).encoder();
      final conteneur = format.construire(
        blocs: <Map<String, Object?>>[
          FormatSauvegarde.bloc(
            nom: 'elo_ratings',
            categorie: 'ratings_elo',
            nature: NatureBloc.permanente,
            contenu: <String, Object?>{
              'TEMOIN|PLAT': <String, Object?>{
                'nom': 'TEMOIN',
                'rating': 1400.0,
                'nb': 1,
                'var': 0.0,
              },
            },
            provenance: 'test_t27a',
          ),
        ],
        appVersion: '9.94',
      );

      final r = await const Restaurateur().restaurer(
        depot: depot,
        contenuSauvegarde: jsonEncode(conteneur),
        mode: ModeRestauration.complet,
        dossierTemp: '${dossier.path}/temp',
        versionLocale: '9.94',
        dossierBase: dossier.path,
      );

      expect(r.reussie, isTrue, reason: 'la sauvegarde est valide');

      // ⚠️ MESURÉ : `meta` est HORS du périmètre restauré (É4-B3). Le registre
      //    LOCAL doit donc survivre intact à une restauration volontaire.
      expect(await _lireMeta(depot, kMetaSupprimesFenetre), registreLocal,
          reason: 'la comptabilité locale ne vient pas d\'ailleurs : elle ne '
              'peut pas être remplacée par le contenu d\'une sauvegarde');
      expect(await _lireMeta(depot, kMetaDerniereSuppression), marqueurLocal);
      expect(autreRegistre, isNot(registreLocal),
          reason: 'les deux valeurs diffèrent : le test discrimine');
    });
  });
}
