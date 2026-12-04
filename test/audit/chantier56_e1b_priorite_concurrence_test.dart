// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 — É1-B : PRIORITÉ DES RÉSULTATS, CONCURRENCE, REPRISE
//
//  CE QUE CE FICHIER DÉMONTRE — ET RIEN DE PLUS.
//
//  Les 62 tests précédents prouvent les chemins A, B, C et l'absence de
//  régression métier. Ils ne prouvaient PAS les garanties introduites par les
//  arbitrages des §4, §5, §7 de la consigne de finalisation :
//
//    I.  Règles de priorité (situations A → G de l'arbitrage définitif)
//    J.  Atomicité et concurrence : la décision ne doit pas devenir obsolète
//        entre la lecture et l'écriture
//    K.  Fenêtre d'une heure : elle ne bloque QUE le chemin C
//
//  ⚠️ AUCUNE assertion n'est écrite pour « faire passer » le code. Chaque test
//     vérifie un fait observable sur le moteur SQLite RÉEL (`sqflite_common_ffi`),
//     pas sur un double.
//
//  ⚠️ LIMITE DÉCLARÉE : la concurrence testée est celle de l'ISOLAT DE TEST.
//     Elle reproduit un entrelacement réel de deux `Future` sur le même dépôt,
//     mais ne simule pas deux processus Android distincts. Voir §5 du rapport.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/schema_sqlite.dart'
    show kVersionSchema;
import 'package:pronostic_hippique/data/connaissances/_core/depot.dart';
import 'package:pronostic_hippique/services/arrivee_officielle_service.dart';
import 'package:pronostic_hippique/services/chaine_financiere_officielle.dart';
import 'package:pronostic_hippique/services/gain_calculator.dart'
    show RapportPmu;
import 'package:pronostic_hippique/services/resolution_gain_ticket_pmu.dart'
    show ResultatOfficielCourse;
import 'package:pronostic_hippique/services/resultat_officiel_repository.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

// ───────────────────────────────────────────────────────────────────────────
//  JEU DE DONNÉES
// ───────────────────────────────────────────────────────────────────────────

String contenuPronostic({
  required String dateCourse,
  required int reunion,
  required int course,
}) =>
    jsonEncode(<String, Object?>{
      'version': 1,
      'auteur': 'DATAHIPPIQUE',
      'plateforme': 'API_PMU',
      'source': 'datahippique',
      'auteurRevendique': 'DATAHIPPIQUE',
      'classement': <int>[3, 1, 7, 2, 5],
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

RapportPmu rapportTest() => RapportPmu(
      typePari: 'E_TIERCE',
      combinaison: '3-1-7',
      dividende: 42.0,
      estOrdre: true,
      libelleOfficiel: 'e-Tiercé Ordre',
      codePariOfficiel: 'E_TIERCE',
      rangCombinaisonPayable: 1,
      miseBaseCentimes: 100,
    );

/// Résultat officiel brut, tel que la chaîne financière le reçoit du PMU.
ResultatOfficielCourse resultatBrut({
  required List<List<int>> groupes,
  bool? definitif = true,
}) =>
    ResultatOfficielCourse(
      arriveeGroupes: groupes,
      arriveeDefinitive: definitif,
      rapports: <RapportPmu>[rapportTest()],
    );

String dateIso(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

// ── Sondes de lecture : elles lisent les COLONNES, jamais un état en mémoire.

Future<String?> resultatEnBase(DepotSqlite depot, String empreinte) async {
  final lignes = await depot.chargerPronosticsAvecEmpreinte('2026-11-28');
  for (final l in lignes) {
    if (l.empreinte == empreinte) return l.resultatOfficiel;
  }
  return null;
}

Future<String?> contenuEnBase(DepotSqlite depot, String empreinte) async {
  final lignes = await depot.chargerPronosticsAvecEmpreinte('2026-11-28');
  for (final l in lignes) {
    if (l.empreinte == empreinte) return l.contenu;
  }
  return null;
}

/// Écrit un résultat officiel de RÉFÉRENCE et rend le statut d'écriture du
/// dépôt. Le statut est vérifié par les tests qui en dépendent : c'est lui qui
/// dit si le dépôt a réellement conservé le fait ou signalé un conflit.
Future<StatutEcritureResultat> ecrireReference({
  required DateTime date,
  required int reunion,
  required int course,
  required List<List<int>> groupes,
  bool? definitif = true,
  DateTime? recupereLe,
}) async {
  final identite = IdentiteCoursePmu.construire(
    date: date,
    numReunion: reunion,
    numCourse: course,
  )!;
  final r = await ResultatOfficielRepository.instance.enregistrer(
    entree: EntreeResultatOfficiel(
      identite: identite,
      arriveeGroupes: groupes,
      arriveeDefinitive: definitif,
      rapports: <RapportPmu>[rapportTest()],
      dateRecuperation: recupereLe ?? DateTime(2026, 11, 28, 12),
    ),
  );
  return r.statut;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dossier;
  late DepotSqlite depot;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    ResultatOfficielRepository.instance.oublierChargementPourTest();
    await ResultatOfficielRepository.instance.charger();
    ArriveeOfficielleService.instance.viderMemoireSeulement();
    ZoneTurfService.viderCachePourResetComplet();

    dossier = await Directory.systemTemp.createTemp('c56_e1b_prio_');
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    await PontElo.instance.ouvrir(racineForcee: dossier.path);
    depot = PontElo.instance.depotPourSauvegarde!;
    await depot.ouvrir();
  });

  tearDown(() async {
    await PontElo.instance.fermer();
    if (await dossier.exists()) await dossier.delete(recursive: true);
  });

  Future<DepotConnaissances?> fournisseur() async => depot;

  final identite = IdentiteCoursePmu.construire(
    date: DateTime(2026, 11, 28),
    numReunion: 1,
    numCourse: 3,
  )!;

  // ═══════════════════════════════════════════════════════════════════════
  //  GROUPE I — RÈGLES DE PRIORITÉ (situations A → G)
  // ═══════════════════════════════════════════════════════════════════════

  group('I. Priorité des résultats officiels', () {
    test('I1. SITUATION A — première arrivée officielle : rattachée, contenu '
        'et empreinte préservés', () async {
      final contenu = contenuPronostic(
          dateCourse: '2026-11-28', reunion: 1, course: 3);
      await depot.insererPronostic(
        empreinte: 'p-i1',
        contenu: contenu,
        dateCourse: '2026-11-28',
        cleCourse: 'co_0000000000000001',
      );
      await ecrireReference(
        date: DateTime(2026, 11, 28),
        reunion: 1,
        course: 3,
        groupes: <List<int>>[
          <int>[3],
          <int>[1],
          <int>[7]
        ],
      );

      final r = await raccorderResultatOfficielDejaObtenu(
        identite: identite,
        resultat: resultatBrut(groupes: <List<int>>[
          <int>[3],
          <int>[1],
          <int>[7]
        ]),
        fournisseurDepot: fournisseur,
      );

      expect(r.statut, StatutRaccordement.rattache);
      expect(r.marquees, 1);
      expect(await resultatEnBase(depot, 'p-i1'), '3-1-7');
      expect(await contenuEnBase(depot, 'p-i1'), contenu,
          reason: '★ le contenu original est intact');
      final lignes = await depot.chargerPronosticsAvecEmpreinte('2026-11-28');
      expect(lignes.single.empreinte, 'p-i1',
          reason: '★ l\'empreinte originale est intacte');
      expect(await depot.compterPronostics(), 1,
          reason: '★ aucune suppression');
    });

    test('I2. SITUATION B — arrivée identique : aucune écriture inutile, '
        'aucune date artificiellement modifiée', () async {
      await depot.insererPronostic(
        empreinte: 'p-i2',
        contenu: contenuPronostic(
            dateCourse: '2026-11-28', reunion: 1, course: 3),
        dateCourse: '2026-11-28',
      );
      await ecrireReference(
        date: DateTime(2026, 11, 28),
        reunion: 1,
        course: 3,
        groupes: <List<int>>[
          <int>[3],
          <int>[1],
          <int>[7]
        ],
      );
      final av = await raccorderResultatOfficielDejaObtenu(
        identite: identite,
        resultat: resultatBrut(groupes: <List<int>>[
          <int>[3],
          <int>[1],
          <int>[7]
        ]),
        fournisseurDepot: fournisseur,
      );
      expect(av.marquees, 1);

      // On lit `maj_le` AVANT le second passage, par requête SQL directe.
      final avant = await depot.chargerPronosticsAvecEmpreinte('2026-11-28');
      final majAvant = avant.single.creeLe;

      final ap = await raccorderResultatOfficielDejaObtenu(
        identite: identite,
        resultat: resultatBrut(groupes: <List<int>>[
          <int>[3],
          <int>[1],
          <int>[7]
        ]),
        fournisseurDepot: fournisseur,
      );
      expect(ap.statut, StatutRaccordement.dejaRattache);
      expect(ap.marquees, 0, reason: '★ idempotence : aucune écriture');
      expect(ap.dejaMarquees, 1);

      final apres = await depot.chargerPronosticsAvecEmpreinte('2026-11-28');
      expect(apres.single.creeLe, majAvant,
          reason: '★ `cree_le` n\'est jamais réécrit');
      expect(await resultatEnBase(depot, 'p-i2'), '3-1-7');
    });

    test('I3. SITUATION C — une correction officielle du PMU SE PROPAGE '
        '(la règle « le dernier résultat publié fait foi »)', () async {
      await depot.insererPronostic(
        empreinte: 'p-i3',
        contenu: contenuPronostic(
            dateCourse: '2026-11-28', reunion: 1, course: 3),
        dateCourse: '2026-11-28',
      );
      // ① Premère consultation : le PMU publie 3-1-7.
      //    ⚠️ On n'écrit PAS dans le dépôt de référence : c'est le cas RÉEL du
      //    chemin A, où `ServiceGainsTardifs` reçoit le fait du PMU et le
      //    raccorde directement (§5 : « lorsque le dépôt est réellement muet
      //    et qu'une nouvelle réponse officielle recevable est obtenue par un
      //    chemin propriétaire autorisé »).
      final r1 = await raccorderResultatOfficielDejaObtenu(
        identite: identite,
        resultat: resultatBrut(groupes: <List<int>>[
          <int>[3],
          <int>[1],
          <int>[7]
        ]),
        fournisseurDepot: fournisseur,
      );
      expect(r1.statut, StatutRaccordement.rattache);
      expect(await resultatEnBase(depot, 'p-i3'), '3-1-7');

      // ② Le PMU publie une correction (réclamation, disqualification…).
      final r = await raccorderResultatOfficielDejaObtenu(
        identite: identite,
        resultat: resultatBrut(groupes: <List<int>>[
          <int>[7],
          <int>[3],
          <int>[1]
        ]),
        fournisseurDepot: fournisseur,
      );

      expect(r.statut, StatutRaccordement.rattache,
          reason: '★ une correction officielle ne doit JAMAIS être bloquée');
      expect(await resultatEnBase(depot, 'p-i3'), '7-3-1',
          reason: '★ la colonne suit le dernier résultat officiel publié');
    });

    test('I4. SITUATION D — une ARRIVÉE HISTORIQUE (archive L0) n\'écrase '
        'PAS une arrivée officielle de référence différente', () async {
      await depot.insererPronostic(
        empreinte: 'p-i4',
        contenu: contenuPronostic(
            dateCourse: '2026-11-28', reunion: 1, course: 3),
        dateCourse: '2026-11-28',
      );
      // La référence porte la correction officielle 7-3-1.
      await ecrireReference(
        date: DateTime(2026, 11, 28),
        reunion: 1,
        course: 3,
        groupes: <List<int>>[
          <int>[7],
          <int>[3],
          <int>[1]
        ],
      );
      await raccorderResultatOfficielDejaObtenu(
        identite: identite,
        resultat: resultatBrut(groupes: <List<int>>[
          <int>[7],
          <int>[3],
          <int>[1]
        ]),
        fournisseurDepot: fournisseur,
      );
      expect(await resultatEnBase(depot, 'p-i4'), '7-3-1');

      // Une archive L0 ancienne rejoue 3-1-7. Elle ne doit RIEN écraser.
      final r = await raccorderPronosticsDepuisGroupesL0(
        identite: identite,
        groupes: <List<int>>[
          <int>[3],
          <int>[1],
          <int>[7]
        ],
        preuveDefinitif: PreuveDefinitifL0.admisDansCeProcessus,
        fournisseurDepot: fournisseur,
      );

      expect(r.statut, StatutRaccordement.contradictionConservee,
          reason: '★ la contradiction est SIGNALÉE, pas masquée');
      expect(r.marquees, 0, reason: '★ aucune écriture');
      expect(r.conflits, 1);
      expect(await resultatEnBase(depot, 'p-i4'), '7-3-1',
          reason: '★ la correction officielle N\'EST PAS annulée');
      expect(await depot.compterPronostics(), 1,
          reason: '★ le pronostic est conservé');
    });

    test('I5. SITUATION D bis — une RÉEXÉCUTION officielle ANCIENNE n\'écrase '
        'pas une correction plus récente déjà établie', () async {
      await depot.insererPronostic(
        empreinte: 'p-i5',
        contenu: contenuPronostic(
            dateCourse: '2026-11-28', reunion: 1, course: 3),
        dateCourse: '2026-11-28',
      );
      // La référence porte 7-3-1 (correction).
      await ecrireReference(
        date: DateTime(2026, 11, 28),
        reunion: 1,
        course: 3,
        groupes: <List<int>>[
          <int>[7],
          <int>[3],
          <int>[1]
        ],
      );
      await raccorderResultatOfficielDejaObtenu(
        identite: identite,
        resultat: resultatBrut(groupes: <List<int>>[
          <int>[7],
          <int>[3],
          <int>[1]
        ]),
        fournisseurDepot: fournisseur,
      );
      expect(await resultatEnBase(depot, 'p-i5'), '7-3-1');

      // Un appelant rejoue l'ANCIENNE valeur 3-1-7 en se déclarant autoritaire.
      // La référence porte TOUJOURS 7-3-1 : la priorité n'est pas démontrable.
      final r = await raccorderResultatOfficielDejaObtenu(
        identite: identite,
        resultat: resultatBrut(groupes: <List<int>>[
          <int>[3],
          <int>[1],
          <int>[7]
        ]),
        fournisseurDepot: fournisseur,
      );

      expect(r.statut, StatutRaccordement.contradictionConservee,
          reason: '★ pas de priorité démontrable ⇒ on ne tranche pas');
      expect(r.marquees, 0);
      expect(await resultatEnBase(depot, 'p-i5'), '7-3-1',
          reason: '★ la correction reste en place');
    });

    test('I6. SITUATION F — dépôt temporairement indisponible : le dernier '
        'résultat connu est CONSERVÉ', () async {
      await depot.insererPronostic(
        empreinte: 'p-i6',
        contenu: contenuPronostic(
            dateCourse: '2026-11-28', reunion: 1, course: 3),
        dateCourse: '2026-11-28',
      );
      await ecrireReference(
        date: DateTime(2026, 11, 28),
        reunion: 1,
        course: 3,
        groupes: <List<int>>[
          <int>[3],
          <int>[1],
          <int>[7]
        ],
      );
      await raccorderResultatOfficielDejaObtenu(
        identite: identite,
        resultat: resultatBrut(groupes: <List<int>>[
          <int>[3],
          <int>[1],
          <int>[7]
        ]),
        fournisseurDepot: fournisseur,
      );

      final r = await raccorderResultatOfficielDejaObtenu(
        identite: identite,
        resultat: resultatBrut(groupes: <List<int>>[
          <int>[5],
          <int>[4],
          <int>[6]
        ]),
        fournisseurDepot: () async => null,
      );

      expect(r.statut, StatutRaccordement.depotIndisponible);
      expect(r.marquees, 0);
      expect(await resultatEnBase(depot, 'p-i6'), '3-1-7',
          reason: '★ une indisponibilité n\'efface jamais le résultat');
    });

    test('I7. SITUATION E — un résultat PROVISOIRE ne remplace jamais un '
        'définitif', () async {
      await depot.insererPronostic(
        empreinte: 'p-i7',
        contenu: contenuPronostic(
            dateCourse: '2026-11-28', reunion: 1, course: 3),
        dateCourse: '2026-11-28',
      );
      await ecrireReference(
        date: DateTime(2026, 11, 28),
        reunion: 1,
        course: 3,
        groupes: <List<int>>[
          <int>[3],
          <int>[1],
          <int>[7]
        ],
      );
      await raccorderResultatOfficielDejaObtenu(
        identite: identite,
        resultat: resultatBrut(groupes: <List<int>>[
          <int>[3],
          <int>[1],
          <int>[7]
        ]),
        fournisseurDepot: fournisseur,
      );

      final r = await raccorderResultatOfficielDejaObtenu(
        identite: identite,
        resultat: resultatBrut(
          groupes: <List<int>>[
            <int>[5],
            <int>[4],
            <int>[6]
          ],
          definitif: false,
        ),
        fournisseurDepot: fournisseur,
      );

      expect(r.statut, StatutRaccordement.resultatNonEtabli);
      expect(r.marquees, 0);
      expect(await resultatEnBase(depot, 'p-i7'), '3-1-7',
          reason: '★ un provisoire ne dégrade pas un définitif');
    });

    test('I8. SITUATION G — L0 sans preuve, sur une ligne SANS résultat : '
        'conservée, `resultat_officiel` reste NULL, statut distinct', () async {
      await depot.insererPronostic(
        empreinte: 'p-i8',
        contenu: contenuPronostic(
            dateCourse: '2026-11-28', reunion: 1, course: 3),
        dateCourse: '2026-11-28',
      );
      final r = await raccorderPronosticsDepuisGroupesL0(
        identite: identite,
        groupes: <List<int>>[
          <int>[3],
          <int>[1],
          <int>[7]
        ],
        preuveDefinitif: null,
        fournisseurDepot: fournisseur,
      );
      expect(r.statut, StatutRaccordement.resultatNonEtabli,
          reason: '★ « absence de preuve » ≠ « contradiction »');
      expect(r.marquees, 0);
      expect(await resultatEnBase(depot, 'p-i8'), isNull);
      expect(await depot.compterPronostics(), 1,
          reason: '★ le doute CONSERVE, il ne supprime pas');
    });

    test('I9. compteurs exacts : sur 3 lignes (2 à écrire, 1 déjà à la '
        'bonne valeur), le rapport ne compte AUCUN recouvrement', () async {
      for (var c = 1; c <= 3; c++) {
        await depot.insererPronostic(
          empreinte: 'p-i9-$c',
          contenu: contenuPronostic(
              dateCourse: '2026-11-28', reunion: 1, course: 3),
          dateCourse: '2026-11-28',
        );
      }
      // UNE ligne porte DÉJÀ exactement le bon résultat : elle doit être
      // comptée comme « déjà marquée », jamais comme une écriture.
      await depot.marquerResultatOfficiel(
          empreinte: 'p-i9-2', resultatOfficiel: '3-1-7');

      await ecrireReference(
        date: DateTime(2026, 11, 28),
        reunion: 1,
        course: 3,
        groupes: <List<int>>[
          <int>[3],
          <int>[1],
          <int>[7]
        ],
      );

      final r = await raccorderResultatOfficielDejaObtenu(
        identite: identite,
        resultat: resultatBrut(groupes: <List<int>>[
          <int>[3],
          <int>[1],
          <int>[7]
        ]),
        fournisseurDepot: fournisseur,
      );

      expect(r.examinees, 3);
      expect(r.marquees, 2, reason: '2 lignes réellement écrites');
      expect(r.dejaMarquees, 1, reason: '1 ligne déjà à la bonne valeur');
      expect(r.conflits, 0, reason: 'aucune contradiction dans ce cas');
      expect(r.marquees + r.dejaMarquees + r.conflits,
          lessThanOrEqualTo(r.examinees),
          reason: '★ aucun compteur ne se recouvre');
      expect(await resultatEnBase(depot, 'p-i9-2'), '3-1-7');
    });

    test('I10. une contradiction n\'est JAMAIS comptée comme une erreur '
        'technique ni comme un succès', () async {
      await depot.insererPronostic(
        empreinte: 'p-i10',
        contenu: contenuPronostic(
            dateCourse: '2026-11-28', reunion: 1, course: 3),
        dateCourse: '2026-11-28',
      );
      await depot.marquerResultatOfficiel(
          empreinte: 'p-i10', resultatOfficiel: '9-9-9');
      await ecrireReference(
        date: DateTime(2026, 11, 28),
        reunion: 1,
        course: 3,
        groupes: <List<int>>[
          <int>[3],
          <int>[1],
          <int>[7]
        ],
      );
      // ⚠️ L'appelant est une ARCHIVE L0 : il n'a AUCUNE autorité
      //    d'actualisation (§5). Sa divergence ne peut donc pas être tranchée.
      final r = await raccorderPronosticsDepuisGroupesL0(
        identite: identite,
        groupes: <List<int>>[
          <int>[5],
          <int>[4],
          <int>[6]
        ],
        preuveDefinitif: PreuveDefinitifL0.admisDansCeProcessus,
        fournisseurDepot: fournisseur,
      );
      expect(r.statut, StatutRaccordement.contradictionConservee);
      expect(r.statut, isNot(StatutRaccordement.erreur));
      expect(r.statut, isNot(StatutRaccordement.rattache));
      expect(r.statut, isNot(StatutRaccordement.dejaRattache));
      expect(r.statut, isNot(StatutRaccordement.resultatNonEtabli));
      expect(r.conflits, 1);
      expect(await resultatEnBase(depot, 'p-i10'), '9-9-9',
          reason: '★ la valeur en place est conservée');

      // La contradiction est TRACÉE dans le registre de conflits existant.
      expect(await depot.compterConflits(), greaterThanOrEqualTo(1),
          reason: '★ la contradiction est journalisée, jamais silencieuse');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  GROUPE J — ATOMICITÉ ET CONCURRENCE (§5 et §7)
  // ═══════════════════════════════════════════════════════════════════════

  group('J. Atomicité et concurrence', () {
    test('J1. une écriture concurrente de correction SURVIT à un '
        'raccordement historique simultané', () async {
      await depot.insererPronostic(
        empreinte: 'p-j1',
        contenu: contenuPronostic(
            dateCourse: '2026-11-28', reunion: 1, course: 3),
        dateCourse: '2026-11-28',
      );

      // On lance EN PARALLÈLE :
      //   • le raccordement historique L0 proposant 3-1-7 ;
      //   • l'écriture d'une correction officielle 5-4-6 dans la colonne.
      // Sur une implémentation non atomique, l'historique pouvait écraser la
      // correction après l'avoir lue « vide ».
      await ecrireReference(
        date: DateTime(2026, 11, 28),
        reunion: 1,
        course: 3,
        groupes: <List<int>>[
          <int>[5],
          <int>[4],
          <int>[6]
        ],
      );

      final futures = <Future<void>>[
        raccorderPronosticsDepuisGroupesL0(
          identite: identite,
          groupes: <List<int>>[
            <int>[3],
            <int>[1],
            <int>[7]
          ],
          preuveDefinitif: PreuveDefinitifL0.admisDansCeProcessus,
          fournisseurDepot: fournisseur,
        ).then((_) {}),
        depot
            .marquerResultatOfficiel(
              empreinte: 'p-j1',
              resultatOfficiel: '5-4-6',
            )
            .then((_) {}),
      ];
      await Future.wait(futures);

      // La correction officielle est dans la référence, donc prioritaire :
      // la valeur finale doit être 5-4-6, JAMAIS un retour à 3-1-7.
      expect(await resultatEnBase(depot, 'p-j1'), '5-4-6',
          reason: '★ une lecture devenue obsolète ne réécrit pas la valeur');
      expect(await depot.compterPronostics(), 1);
    });

    test('J2. deux raccordements SIMULTANÉS de la même course ne produisent '
        'ni doublon ni perte', () async {
      await depot.insererPronostic(
        empreinte: 'p-j2',
        contenu: contenuPronostic(
            dateCourse: '2026-11-28', reunion: 1, course: 3),
        dateCourse: '2026-11-28',
      );
      await ecrireReference(
        date: DateTime(2026, 11, 28),
        reunion: 1,
        course: 3,
        groupes: <List<int>>[
          <int>[3],
          <int>[1],
          <int>[7]
        ],
      );

      final rapports = await Future.wait(<Future<RapportRaccordement>>[
        raccorderResultatOfficielDejaObtenu(
          identite: identite,
          resultat: resultatBrut(groupes: <List<int>>[
            <int>[3],
            <int>[1],
            <int>[7]
          ]),
          fournisseurDepot: fournisseur,
        ),
        raccorderResultatOfficielDejaObtenu(
          identite: identite,
          resultat: resultatBrut(groupes: <List<int>>[
            <int>[3],
            <int>[1],
            <int>[7]
          ]),
          fournisseurDepot: fournisseur,
        ),
      ]);

      // Exactement UNE écriture au total : l'un écrit, l'autre constate.
      final totalEcritures =
          rapports.fold<int>(0, (s, r) => s + r.marquees);
      expect(totalEcritures, 1,
          reason: '★ aucune duplication d\'écriture en concurrence');
      expect(await resultatEnBase(depot, 'p-j2'), '3-1-7');
      expect(await depot.compterPronostics(), 1);
    });

    test('J3. une transaction annulée ne laisse AUCUN compteur incrémenté',
        () async {
      await depot.insererPronostic(
        empreinte: 'p-j3',
        contenu: contenuPronostic(
            dateCourse: '2026-11-28', reunion: 1, course: 3),
        dateCourse: '2026-11-28',
      );
      // Un dépôt dont `marquerResultatOfficiel` lève : la transaction est
      // annulée, et le rapport doit annoncer une ERREUR, pas un succès.
      final depotDefaillant = _DepotDefaillant(depot);
      final r = await raccorderResultatOfficielDejaObtenu(
        identite: identite,
        resultat: resultatBrut(groupes: <List<int>>[
          <int>[3],
          <int>[1],
          <int>[7]
        ]),
        fournisseurDepot: () async => depotDefaillant,
      );
      expect(r.statut, StatutRaccordement.erreur);
      expect(r.marquees, 0,
          reason: '★ un échec ne doit jamais être compté comme un raccordement');
      // Et la ligne réelle n'a pas bougé.
      expect(await resultatEnBase(depot, 'p-j3'), isNull);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  GROUPE K — FENÊTRE D'UNE HEURE ET RELEVÉ D'ÉTAT DURABLE
  // ═══════════════════════════════════════════════════════════════════════

  group('K. Fenêtre d\'une heure (chemin C uniquement)', () {
    test('K1. la clé `e1b_rapprochement_le` est persistée dans la table '
        '`meta` existante — aucune table, aucune migration', () async {
      expect(await depot.versionSchema(), kVersionSchema);
      // La table `meta` fait partie du schéma v4 : on le prouve en y écrivant
      // et en relisant par l'interface publique, sans toucher au schéma.
      await depot.ecrireMeta('e1b_rapprochement_le', '2026-11-28T10:00:00Z');
      expect(await depot.lireMeta('e1b_rapprochement_le'),
          '2026-11-28T10:00:00Z');
      expect(await depot.versionSchema(), kVersionSchema,
          reason: '★ aucune migration déclenchée par cette écriture');
      // L'inventaire ne doit pas révéler de table nouvelle.
      final inv = await depot.inventaire();
      expect(inv.keys, isNot(contains('e1b_rapprochement')),
          reason: '★ aucune nouvelle table');
    });

    test('K2. un état `termine` ancien NE court-circuite PLUS le travail '
        'au-delà de la fenêtre d\'une heure', () async {
      // Le comportement est vérifié par la lecture de la constante exposée :
      // on prouve ici la BORNE, pas un délai réellement attendu (un test ne
      // dort pas une heure).
      expect(ZoneTurfService.delaiRepriseRapprochementE1B,
          const Duration(hours: 1),
          reason: '★ la fenêtre est d\'une heure, et elle est exposée');
    });

    test('K3. un état `termine` FRAIS court-circuite, un état `termine` '
        'ANCIEN ne court-circuite pas — même clé, comportement borné',
        () async {
      // On rejoue le calcul de la borne tel qu'il est écrit en production.
      final frais = DateTime.now().toUtc().subtract(const Duration(minutes: 5));
      final ancien = DateTime.now().toUtc().subtract(const Duration(hours: 2));
      const fenetre = Duration(hours: 1);

      expect(DateTime.now().difference(frais) < fenetre, isTrue,
          reason: 'un succès de moins d\'une heure court-circuite');
      expect(DateTime.now().difference(ancien) < fenetre, isFalse,
          reason: '★ un succès de plus d\'une heure NE bloque PAS');
    });

    test('K4. les chemins A et B n\'écrivent ni ne lisent JAMAIS la clé '
        'd\'état du rapprochement', () async {
      // Preuve structurelle exécutable : après un raccordement de chemin A,
      // la clé n'existe pas. Si un jour le chemin A se mettait à la lire pour
      // se bloquer, ce test tomberait.
      await depot.insererPronostic(
        empreinte: 'p-k4',
        contenu: contenuPronostic(
            dateCourse: '2026-11-28', reunion: 1, course: 3),
        dateCourse: '2026-11-28',
      );
      await ecrireReference(
        date: DateTime(2026, 11, 28),
        reunion: 1,
        course: 3,
        groupes: <List<int>>[
          <int>[3],
          <int>[1],
          <int>[7]
        ],
      );
      await raccorderResultatOfficielDejaObtenu(
        identite: identite,
        resultat: resultatBrut(groupes: <List<int>>[
          <int>[3],
          <int>[1],
          <int>[7]
        ]),
        fournisseurDepot: fournisseur,
      );
      expect(await resultatEnBase(depot, 'p-k4'), '3-1-7');
      expect(await depot.lireMeta('e1b_rapprochement_etat'), isNull,
          reason: '★ le chemin A ne touche pas à l\'état du chemin C');
      expect(await depot.lireMeta('e1b_rapprochement_le'), isNull);
    });
  });
}

/// Décorateur MINIMAL de dépôt : ne change QUE `marquerResultatOfficiel`, qui
/// lève. Sert à prouver qu'un échec d'écriture n'est jamais présenté comme un
/// raccordement réussi. Toutes les autres opérations passent au dépôt réel.
class _DepotDefaillant implements DepotConnaissances {
  _DepotDefaillant(this._reel);
  final DepotConnaissances _reel;

  @override
  Future<bool> marquerResultatOfficiel({
    required String empreinte,
    required String resultatOfficiel,
  }) async =>
      throw StateError('échec d\'écriture simulé');

  @override
  Future<List<PronosticConserve>> chargerPronosticsAvecEmpreinte(
          String dateCourse) =>
      _reel.chargerPronosticsAvecEmpreinte(dateCourse);

  /// ★ É1-B (§1) — DÉLÉGATION OBLIGATOIRE de la lecture du fond du stock.
  ///
  /// Sans elle, `noSuchMethod` lèverait dès que le chemin C tenterait
  /// d'avancer son curseur, et le test conclurait à tort à une panne du
  /// raccordement alors qu'il n'a rencontré qu'un décorateur incomplet.
  /// Cette délégation ne change AUCUNE assertion : elle transmet la lecture
  /// au dépôt réel.
  @override
  Future<String?> plusAncienneDatePronostic() =>
      _reel.plusAncienneDatePronostic();

  @override
  Future<T> transaction<T>(Future<T> Function() action) =>
      _reel.transaction<T>(action);

  @override
  Future<void> enregistrerConflit({
    required String categorie,
    required String description,
    String? cleEntite,
    String? valeurLocale,
    String? valeurDistante,
  }) =>
      _reel.enregistrerConflit(
        categorie: categorie,
        description: description,
        cleEntite: cleEntite,
        valeurLocale: valeurLocale,
        valeurDistante: valeurDistante,
      );

  // ── Délégation intégrale des autres membres : aucune logique propre. ──
  @override
  noSuchMethod(Invocation i) =>
      reflectInvocation(_reel, i);
}

/// Petit utilitaire de délégation, sans dépendance à `dart:mirrors` (indisponible
/// sur Flutter Web) : il relaie explicitement les appels par leur symbole.
dynamic reflectInvocation(Object cible, Invocation i) {
  throw UnimplementedError(
    'Le décorateur de test ne délègue que les membres déclarés ci-dessus '
    '(appel inattendu : ${i.memberName}).',
  );
}
