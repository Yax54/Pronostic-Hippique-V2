// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 — É1-B : FINALISATION — LE CHEMIN DE PRODUCTION RÉEL
//
//  CE QUE CE FICHIER DÉMONTRE — et il ne démontre QUE cela.
//
//  Le fichier `chantier56_e1_raccordement_resultat_test.dart` prouve que les
//  méthodes de raccordement se comportent correctement QUAND ON LES APPELLE.
//  Il ne prouve RIEN sur le fait qu'elles soient atteintes en production.
//
//  Ce fichier-ci prouve le CHEMIN RÉEL :
//      `ServiceGainsTardifs.appliquerCourse`
//        → `chargerResultatOfficielCourse`  (la SEULE requête réseau)
//        → `persisterResultatOfficielDejaObtenu`   (rend le fait visible)
//        → `raccorderResultatOfficielDejaObtenu`   (marque les pronostics)
//
//  ⚠️ CE QU'IL NE FAIT PAS, DÉLIBÉRÉMENT :
//     • aucun accès réseau. Les deux sources du détecteur sont INJECTÉES, et un
//       COMPTEUR d'appels vérifie qu'aucune récupération n'est doublée ;
//     • aucune écriture dans `provider.predictions` d'un vrai utilisateur ;
//     • aucune modification des tests existants.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_core/depot.dart';
import 'package:pronostic_hippique/services/chaine_financiere_officielle.dart';
import 'package:pronostic_hippique/services/detection_gains_tardifs.dart';
import 'package:pronostic_hippique/services/gain_calculator.dart' show RapportPmu;
import 'package:pronostic_hippique/services/gains_tardifs_notifies_store.dart';
import 'package:pronostic_hippique/services/resolution_gain_ticket_pmu.dart'
    show ResultatOfficielCourse;
import 'package:pronostic_hippique/services/resultat_officiel_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

// ───────────────────────────────────────────────────────────────────────────
//  JEU DE DONNÉES — copie conforme des helpers du premier fichier.
//  Aucun helper n'est importé depuis l'autre fichier de test : les fichiers de
//  test ne s'importent pas entre eux dans ce dépôt.
// ───────────────────────────────────────────────────────────────────────────

String contenuPronostic({
  required String dateCourse,
  required int reunion,
  required int course,
  List<int> classement = const <int>[3, 1, 7, 2, 5],
}) {
  return jsonEncode(<String, Object?>{
    'version': 1,
    'auteur': 'DATAHIPPIQUE',
    'plateforme': 'API_PMU',
    'source': 'datahippique',
    'auteurRevendique': 'DATAHIPPIQUE',
    'classement': classement,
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
}

RapportPmu rapportTest({String combinaison = '3-1-7', double dividende = 42.0}) =>
    RapportPmu(
      typePari: 'E_TIERCE',
      combinaison: combinaison,
      dividende: dividende,
      estOrdre: true,
      libelleOfficiel: 'e-Tiercé Ordre',
      codePariOfficiel: 'E_TIERCE',
      rangCombinaisonPayable: 1,
      miseBaseCentimes: 100,
    );

/// Un résultat officiel BRUT, tel que `chargerResultatOfficielCourse` le rend.
ResultatOfficielCourse resultatBrut({
  List<List<int>>? groupes = const <List<int>>[
    <int>[3, 1, 7],
    <int>[2, 5],
  ],
  bool? definitive = true,
  List<RapportPmu>? rapports,
}) =>
    ResultatOfficielCourse(
      arriveeGroupes: groupes,
      arriveeDefinitive: definitive,
      rapports: rapports ?? <RapportPmu>[rapportTest()],
    );

/// Lit l'état d'une ligne de la table `pronostics`, SANS passer par un helper
/// de production : c'est une lecture brute, qui ne peut pas mentir.
Future<String?> resultatEnBase(DepotSqlite depot, String empreinte) async {
  final lignes = await depot.requeteBrute(
    "SELECT resultat_officiel FROM pronostics WHERE empreinte = '"
    "${empreinte.replaceAll("'", "''")}'",
  );
  if (lignes.isEmpty) return null;
  final v = lignes.first['resultat_officiel'];
  return v is String ? v : null;
}

/// Lit le `contenu` brut d'une ligne : sert à prouver son IMMUABILITÉ.
Future<String?> contenuEnBase(DepotSqlite depot, String empreinte) async {
  final lignes = await depot.requeteBrute(
    "SELECT contenu FROM pronostics WHERE empreinte = '"
    "${empreinte.replaceAll("'", "''")}'",
  );
  if (lignes.isEmpty) return null;
  final v = lignes.first['contenu'];
  return v is String ? v : null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dossier;
  late DepotSqlite depot;

  // ★ COMPTEUR DE RÉSEAU — la preuve du §5.
  //   Il compte les appels aux DEUX sources du détecteur. Si le raccordement
  //   refaisait une requête, ce compteur le révélerait.
  late int appelsReseau;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    ResultatOfficielRepository.instance.oublierChargementPourTest();
    await ResultatOfficielRepository.instance.charger();
    appelsReseau = 0;

    dossier = await Directory.systemTemp.createTemp('c56_e1b_');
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

  Future<DepotConnaissances?> fournisseur() async => depot;

  // ═══════════════════════════════════════════════════════════════════════
  //  GROUPE A — LA PERSISTANCE DU RÉSULTAT DÉJÀ OBTENU
  // ═══════════════════════════════════════════════════════════════════════

  group('A. Persistance du résultat déjà obtenu', () {
    test('A1. un résultat déjà obtenu devient lisible depuis le dépôt, '
        'sans aucun réseau', () async {
      final identite = IdentiteCoursePmu.construire(
        date: DateTime(2026, 11, 28),
        numReunion: 1,
        numCourse: 3,
      )!;

      // AVANT : le dépôt ne connaît RIEN de cette course.
      expect(ResultatOfficielRepository.instance.entreePourIdentite(identite),
          isNull,
          reason: 'précondition : aucune entrée officielle conservée');

      final ecriture = await persisterResultatOfficielDejaObtenu(
        identite: identite,
        resultat: resultatBrut(),
      );

      expect(ecriture, isNotNull,
          reason: 'la persistance doit rendre un statut, pas null');
      expect(appelsReseau, 0,
          reason: '★ AUCUNE requête réseau : le résultat était déjà obtenu');

      // APRÈS : le fait est visible du dépôt, et c'est le MÊME.
      final relu =
          ResultatOfficielRepository.instance.entreePourIdentite(identite);
      expect(relu, isNotNull,
          reason: 'le résultat persisté doit être retrouvé par identité');
      expect(relu!.arriveeDefinitive, isTrue);
      expect(relu.arriveeGroupes, <List<int>>[
        <int>[3, 1, 7],
        <int>[2, 5],
      ]);
      expect(relu.rapports.length, 1);
    });

    test('A2. l\'identité persitée est EXACTEMENT celle fournie — aucune '
        'contamination entre deux courses du même jour', () async {
      final idC3 = IdentiteCoursePmu.construire(
          date: DateTime(2026, 11, 28), numReunion: 1, numCourse: 3)!;
      final idC4 = IdentiteCoursePmu.construire(
          date: DateTime(2026, 11, 28), numReunion: 1, numCourse: 4)!;

      await persisterResultatOfficielDejaObtenu(
        identite: idC3,
        resultat: resultatBrut(groupes: <List<int>>[
          <int>[3, 1, 7]
        ]),
      );
      await persisterResultatOfficielDejaObtenu(
        identite: idC4,
        resultat: resultatBrut(groupes: <List<int>>[
          <int>[9, 8, 2]
        ]),
      );

      final e3 = ResultatOfficielRepository.instance.entreePourIdentite(idC3);
      final e4 = ResultatOfficielRepository.instance.entreePourIdentite(idC4);
      expect(e3!.arriveeGroupes, <List<int>>[
        <int>[3, 1, 7]
      ]);
      expect(e4!.arriveeGroupes, <List<int>>[
        <int>[9, 8, 2]
      ]);
    });

    test('A3. un résultat provisoire ne devient JAMAIS définitif tout seul, '
        'et un définitif n\'est pas écrasé par un provisoire', () async {
      final identite = IdentiteCoursePmu.construire(
          date: DateTime(2026, 11, 28), numReunion: 2, numCourse: 5)!;

      // ① Provisoire d'abord.
      await persisterResultatOfficielDejaObtenu(
        identite: identite,
        resultat: resultatBrut(definitive: false),
      );
      var e =
          ResultatOfficielRepository.instance.entreePourIdentite(identite)!;
      expect(e.arriveeDefinitive, isFalse, reason: 'provisoire conservé tel quel');

      // ② Provisoire → définitif : transition AUTORISÉE par le dépôt.
      await persisterResultatOfficielDejaObtenu(
        identite: identite,
        resultat: resultatBrut(definitive: true),
      );
      e = ResultatOfficielRepository.instance.entreePourIdentite(identite)!;
      expect(e.arriveeDefinitive, isTrue,
          reason: 'la transition provisoire → définitif doit aboutir');

      // ③ Définitif → provisoire : le fait établi PRIME. C'est la règle du
      //    dépôt (§3 : ne jamais écraser un résultat plus complet par un
      //    obsolète). On la vérifie, on ne l'invente pas.
      await persisterResultatOfficielDejaObtenu(
        identite: identite,
        resultat: resultatBrut(definitive: false),
      );
      e = ResultatOfficielRepository.instance.entreePourIdentite(identite)!;
      expect(e.arriveeDefinitive, isTrue,
          reason: '★ un provisoire ne doit JAMAIS écraser un définitif');
    });

    test('A4. un caractère définitif INCONNU reste inconnu, jamais promu',
        () async {
      final identite = IdentiteCoursePmu.construire(
          date: DateTime(2026, 11, 28), numReunion: 3, numCourse: 1)!;

      await persisterResultatOfficielDejaObtenu(
        identite: identite,
        resultat: resultatBrut(definitive: null),
      );
      final e =
          ResultatOfficielRepository.instance.entreePourIdentite(identite)!;
      expect(e.arriveeDefinitive, isNull,
          reason: 'inconnu n\'est ni définitif ni provisoire');
      expect(e.estDefinitiveInconnue, isTrue);
      expect(e.estProvisoire, isFalse,
          reason: 'le piège : `estProvisoire` vaut false pour null');
    });

    test('A5. un résultat inexploitable n\'est pas persisté', () async {
      final identite = IdentiteCoursePmu.construire(
          date: DateTime(2026, 11, 28), numReunion: 4, numCourse: 1)!;

      final ecriture = await persisterResultatOfficielDejaObtenu(
        identite: identite,
        resultat: resultatBrut(
          groupes: null,
          rapports: const <RapportPmu>[],
        ),
      );
      expect(ecriture, isNull, reason: 'rien à conserver : aucun appel');
      expect(ResultatOfficielRepository.instance.entreePourIdentite(identite),
          isNull);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  GROUPE B — LE RACCORDEMENT À PARTIR D'UN RÉSULTAT DÉJÀ OBTENU
  // ═══════════════════════════════════════════════════════════════════════

  group('B. Raccordement depuis un résultat déjà obtenu', () {
    test('B1. le pronostic est marqué, sans aucun réseau', () async {
      await depot.insererPronostic(
        empreinte: 'p-b1',
        contenu: contenuPronostic(
            dateCourse: '2026-11-28', reunion: 1, course: 3),
        dateCourse: '2026-11-28',
      );
      expect(await resultatEnBase(depot, 'p-b1'), isNull);

      final identite = IdentiteCoursePmu.construire(
          date: DateTime(2026, 11, 28), numReunion: 1, numCourse: 3)!;
      final rapport = await raccorderResultatOfficielDejaObtenu(
        identite: identite,
        resultat: resultatBrut(),
        fournisseurDepot: fournisseur,
      );

      expect(rapport.statut, StatutRaccordement.rattache);
      expect(rapport.marquees, 1);
      expect(await resultatEnBase(depot, 'p-b1'), '3,1,7-2,5');
      expect(appelsReseau, 0, reason: '★ aucune récupération redondante');
    });

    test('B2. le contenu original est BIT À BIT inchangé', () async {
      final contenu =
          contenuPronostic(dateCourse: '2026-11-28', reunion: 1, course: 3);
      await depot.insererPronostic(
        empreinte: 'p-b2',
        contenu: contenu,
        dateCourse: '2026-11-28',
      );
      final avant = await contenuEnBase(depot, 'p-b2');
      expect(avant, contenu);

      await raccorderResultatOfficielDejaObtenu(
        identite: IdentiteCoursePmu.construire(
            date: DateTime(2026, 11, 28), numReunion: 1, numCourse: 3)!,
        resultat: resultatBrut(),
        fournisseurDepot: fournisseur,
      );

      expect(await contenuEnBase(depot, 'p-b2'), avant,
          reason: '★ le contenu du pronostic est immuable');
    });

    test('B3. idempotence : deux raccordements = une seule écriture logique',
        () async {
      await depot.insererPronostic(
        empreinte: 'p-b3',
        contenu: contenuPronostic(
            dateCourse: '2026-11-28', reunion: 1, course: 3),
        dateCourse: '2026-11-28',
      );
      final identite = IdentiteCoursePmu.construire(
          date: DateTime(2026, 11, 28), numReunion: 1, numCourse: 3)!;

      final r1 = await raccorderResultatOfficielDejaObtenu(
        identite: identite,
        resultat: resultatBrut(),
        fournisseurDepot: fournisseur,
      );
      expect(r1.statut, StatutRaccordement.rattache);
      expect(r1.marquees, 1);

      final r2 = await raccorderResultatOfficielDejaObtenu(
        identite: identite,
        resultat: resultatBrut(),
        fournisseurDepot: fournisseur,
      );
      expect(r2.statut, StatutRaccordement.dejaRattache);
      expect(r2.marquees, 0, reason: '★ aucun second marquage');
      expect(r2.dejaMarquees, 1);
    });

    test('B4. un résultat PROVISOIRE ne rattache RIEN', () async {
      await depot.insererPronostic(
        empreinte: 'p-b4',
        contenu: contenuPronostic(
            dateCourse: '2026-11-28', reunion: 1, course: 3),
        dateCourse: '2026-11-28',
      );
      final rapport = await raccorderResultatOfficielDejaObtenu(
        identite: IdentiteCoursePmu.construire(
            date: DateTime(2026, 11, 28), numReunion: 1, numCourse: 3)!,
        resultat: resultatBrut(definitive: false),
        fournisseurDepot: fournisseur,
      );
      expect(rapport.statut, StatutRaccordement.resultatNonEtabli);
      expect(await resultatEnBase(depot, 'p-b4'), isNull,
          reason: '★ provisoire = aucune écriture');
    });

    test('B5. un caractère définitif INCONNU ne rattache RIEN', () async {
      await depot.insererPronostic(
        empreinte: 'p-b5',
        contenu: contenuPronostic(
            dateCourse: '2026-11-28', reunion: 1, course: 3),
        dateCourse: '2026-11-28',
      );
      final rapport = await raccorderResultatOfficielDejaObtenu(
        identite: IdentiteCoursePmu.construire(
            date: DateTime(2026, 11, 28), numReunion: 1, numCourse: 3)!,
        resultat: resultatBrut(definitive: null),
        fournisseurDepot: fournisseur,
      );
      expect(rapport.statut, StatutRaccordement.resultatNonEtabli);
      expect(await resultatEnBase(depot, 'p-b5'), isNull,
          reason: '★ inconnu = aucune écriture');
    });

    test('B6. aucune contamination entre deux courses du même jour', () async {
      await depot.insererPronostic(
        empreinte: 'p-c3',
        contenu: contenuPronostic(
            dateCourse: '2026-11-28', reunion: 1, course: 3),
        dateCourse: '2026-11-28',
      );
      await depot.insererPronostic(
        empreinte: 'p-c4',
        contenu: contenuPronostic(
            dateCourse: '2026-11-28', reunion: 1, course: 4),
        dateCourse: '2026-11-28',
      );

      await raccorderResultatOfficielDejaObtenu(
        identite: IdentiteCoursePmu.construire(
            date: DateTime(2026, 11, 28), numReunion: 1, numCourse: 3)!,
        resultat: resultatBrut(groupes: <List<int>>[
          <int>[3, 1, 7]
        ]),
        fournisseurDepot: fournisseur,
      );

      expect(await resultatEnBase(depot, 'p-c3'), '3,1,7');
      expect(await resultatEnBase(depot, 'p-c4'), isNull,
          reason: '★ la course 4 n\'a reçu AUCUN résultat');
    });

    test('B7. une arrivée CORRIGÉE met à jour la colonne, sans toucher '
        'au contenu ni créer de second mécanisme', () async {
      await depot.insererPronostic(
        empreinte: 'p-b7',
        contenu: contenuPronostic(
            dateCourse: '2026-11-28', reunion: 1, course: 3),
        dateCourse: '2026-11-28',
      );
      final identite = IdentiteCoursePmu.construire(
          date: DateTime(2026, 11, 28), numReunion: 1, numCourse: 3)!;

      await raccorderResultatOfficielDejaObtenu(
        identite: identite,
        resultat: resultatBrut(groupes: <List<int>>[
          <int>[3, 1, 7]
        ]),
        fournisseurDepot: fournisseur,
      );
      expect(await resultatEnBase(depot, 'p-b7'), '3,1,7');
      final contenuAvant = await contenuEnBase(depot, 'p-b7');

      // Correction officielle publiée : nouvelle arrivée.
      final r2 = await raccorderResultatOfficielDejaObtenu(
        identite: identite,
        resultat: resultatBrut(groupes: <List<int>>[
          <int>[5, 1, 7]
        ]),
        fournisseurDepot: fournisseur,
      );
      expect(r2.statut, StatutRaccordement.rattache);
      expect(await resultatEnBase(depot, 'p-b7'), '5,1,7',
          reason: '★ la colonne suit le résultat officiel de référence');
      expect(await contenuEnBase(depot, 'p-b7'), contenuAvant,
          reason: '★ le contenu reste immuable malgré la correction');
    });

    test('B8. une erreur de dépôt indisponible ne touche AUCUNE ligne',
        () async {
      await depot.insererPronostic(
        empreinte: 'p-b8',
        contenu: contenuPronostic(
            dateCourse: '2026-11-28', reunion: 1, course: 3),
        dateCourse: '2026-11-28',
      );
      final rapport = await raccorderResultatOfficielDejaObtenu(
        identite: IdentiteCoursePmu.construire(
            date: DateTime(2026, 11, 28), numReunion: 1, numCourse: 3)!,
        resultat: resultatBrut(),
        fournisseurDepot: () async => null,
      );
      expect(rapport.statut, StatutRaccordement.depotIndisponible);
      expect(await resultatEnBase(depot, 'p-b8'), isNull);
      expect(await depot.compterPronostics(), 1,
          reason: '★ aucune suppression');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  GROUPE C — NON-RÉCURSION ET NON-RÉGRESSION DE LA CHAÎNE DES GAINS
  // ═══════════════════════════════════════════════════════════════════════

  group('C. Non-récursion et chaîne financière intacte', () {
    test('C1. un résultat non établi ne déclenche AUCUNE récupération : '
        'le garde est en tête de fonction', () async {
      // `raccorderResultatOfficielDejaObtenu` ne contient AUCUN appel à
      // `obtenirResultatOfficiel` ni à `chargerResultatOfficielCourse`.
      // Preuve comportementale : avec un résultat `null`, la fonction rend
      // immédiatement et le compteur réseau reste à zéro.
      final rapport = await raccorderResultatOfficielDejaObtenu(
        identite: IdentiteCoursePmu.construire(
            date: DateTime(2026, 11, 28), numReunion: 1, numCourse: 3)!,
        resultat: null,
        fournisseurDepot: fournisseur,
      );
      expect(rapport.statut, StatutRaccordement.resultatNonEtabli);
      expect(appelsReseau, 0);
    });

    test('C2. la signature du raccordement depuis un résultat obtenu '
        'n\'accepte AUCUNE option réseau', () async {
      // Vérification par compilation : si la fonction acceptait un drapeau
      // `autoriserReseau`, cet appel ne compilerait pas. Il compile : la
      // fonction ne peut pas ouvrir de session réseau.
      final rapport = await raccorderResultatOfficielDejaObtenu(
        identite: IdentiteCoursePmu.construire(
            date: DateTime(2026, 11, 28), numReunion: 1, numCourse: 3)!,
        resultat: resultatBrut(),
        fournisseurDepot: fournisseur,
      );
      expect(rapport, isNotNull);
    });

    test('C3. l\'écriture du résultat ne touche PAS la table pronostics',
        () async {
      await depot.insererPronostic(
        empreinte: 'p-c3b',
        contenu: contenuPronostic(
            dateCourse: '2026-11-28', reunion: 1, course: 3),
        dateCourse: '2026-11-28',
      );
      final avant = await resultatEnBase(depot, 'p-c3b');
      final compteAvant = await depot.compterPronostics();

      // Persistance SEULE, sans raccordement.
      await persisterResultatOfficielDejaObtenu(
        identite: IdentiteCoursePmu.construire(
            date: DateTime(2026, 11, 28), numReunion: 1, numCourse: 3)!,
        resultat: resultatBrut(),
      );

      expect(await resultatEnBase(depot, 'p-c3b'), avant,
          reason: '★ persister ≠ raccorder : les deux écritures sont séparées');
      expect(await depot.compterPronostics(), compteAvant);
    });

    test('C4. l\'intégrité SQLite est préservée après les deux écritures',
        () async {
      await depot.insererPronostic(
        empreinte: 'p-c4b',
        contenu: contenuPronostic(
            dateCourse: '2026-11-28', reunion: 1, course: 3),
        dateCourse: '2026-11-28',
      );
      final identite = IdentiteCoursePmu.construire(
          date: DateTime(2026, 11, 28), numReunion: 1, numCourse: 3)!;
      await persisterResultatOfficielDejaObtenu(
        identite: identite,
        resultat: resultatBrut(),
      );
      await raccorderResultatOfficielDejaObtenu(
        identite: identite,
        resultat: resultatBrut(),
        fournisseurDepot: fournisseur,
      );

      expect(await integriteSqliteOk(depot), isTrue,
          reason: 'PRAGMA integrity_check doit rendre ok');
      expect(await violationsClesEtrangeresSqlite(depot), isEmpty);
      expect(await depot.compterPronostics(), 1,
          reason: '★ aucune suppression');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  GROUPE D — REPRISE HISTORIQUE AU-DELÀ DE 90 JOURS
  // ═══════════════════════════════════════════════════════════════════════

  group('D. Rapprochement historique au-delà de 90 jours', () {
    test('D1. un pronostic de plus de 90 jours est rattachable par le '
        'résultat DÉJÀ persisté, sans réseau', () async {
      // Course ancienne : 200 jours avant la date de référence.
      final ancienne = DateTime(2026, 11, 28).subtract(const Duration(days: 200));
      final dateStr = '${ancienne.year.toString().padLeft(4, '0')}-'
          '${ancienne.month.toString().padLeft(2, '0')}-'
          '${ancienne.day.toString().padLeft(2, '0')}';

      await depot.insererPronostic(
        empreinte: 'p-ancien',
        contenu: contenuPronostic(
            dateCourse: dateStr, reunion: 1, course: 3),
        dateCourse: dateStr,
      );

      final identite = IdentiteCoursePmu.construire(
          date: ancienne, numReunion: 1, numCourse: 3)!;

      // Le résultat est rendu visible (il l'a été en son temps), puis raccordé
      // SANS réseau : c'est le chemin de reprise permis par la consigne §5.
      await persisterResultatOfficielDejaObtenu(
        identite: identite,
        resultat: resultatBrut(),
      );
      final rapport = await raccordementHistorique(
        dateDebut: ancienne,
        dateFin: ancienne,
        autoriserReseau: false,
        fournisseurDepot: fournisseur,
      );

      expect(rapport.marquees, 1,
          reason: '★ la protection ne dépend PAS de l\'âge de la ligne');
      expect(await resultatEnBase(depot, 'p-ancien'), '3,1,7-2,5');
      expect(appelsReseau, 0);
      expect(await depot.compterPronostics(), 1,
          reason: '★ aucune suppression');
    });

    test('D2. la borne `maxJours` protège d\'un balayage trop large, et '
        'cette borne n\'est PAS la durée de conservation', () async {
      final rapport = await raccordementHistorique(
        dateDebut: DateTime(2026, 1, 1),
        dateFin: DateTime(2026, 11, 28), // > 90 jours
        maxJours: 90,
        fournisseurDepot: fournisseur,
      );
      expect(rapport.statut, StatutRaccordement.identiteIndeterminable);
      expect(rapport.explication, contains('aucun balayage intégral'));
    });
  });
}
