// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 — É1-B : RACCORDEMENT DU RÉSULTAT OFFICIEL AU PRONOSTIC
//  CONSERVÉ (table SQLite `pronostics`)
//
//  CE QUE CE FICHIER DÉMONTRE — les 25 cas exigés par la consigne É1 §10.
//
//  ⚠️ CE FICHIER NE TESTE AUCUNE FORMULE ET NE MODIFIE AUCUN MÉCANISME
//     PROTÉGÉ. Il n'écrit que dans une base SQLite temporaire créée pour
//     lui, sur le VRAI moteur (`sqflite_common_ffi`).
//
//  ⚠️ IL N'EXISTE AUCUN EXÉCUTEUR DE PURGE SQLITE. Les cas 1, 2, 5 et 22
//     vérifient donc la CONDITION que toute purge future devra respecter —
//     `resultat_officiel` renseigné ou non — et non l'effet d'une purge qui
//     n'existe pas encore. Ce point est mesuré, pas supposé.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/schema_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_core/depot.dart';
import 'package:pronostic_hippique/services/chaine_financiere_officielle.dart';
import 'package:pronostic_hippique/services/gain_calculator.dart' show RapportPmu;
import 'package:pronostic_hippique/services/resultat_officiel_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

// ───────────────────────────────────────────────────────────────────────────
//  JEU DE DONNÉES — un `contenu` au format RÉEL de `DepotPronosticsExternes`
// ───────────────────────────────────────────────────────────────────────────

/// Construit un `contenu` de pronostic conservé, forme exacte du producteur.
String contenuPronostic({
  required String dateCourse,
  required int reunion,
  required int course,
  String auteur = 'DATAHIPPIQUE',
  List<int> classement = const <int>[3, 1, 7, 2, 5],
}) {
  return jsonEncode(<String, Object?>{
    'version': 1,
    'auteur': auteur,
    'plateforme': 'API_PMU',
    'source': 'datahippique',
    'auteurRevendique': auteur,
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

/// Un rapport minimal mais VALIDE, suffisant pour `porteDesRapports`.
RapportPmu rapportTest({String combinaison = '3-1-7'}) => RapportPmu(
      typePari: 'E_TIERCE',
      combinaison: combinaison,
      dividende: 42.0,
      estOrdre: true,
      libelleOfficiel: 'e-Tiercé Ordre',
      codePariOfficiel: 'E_TIERCE',
      rangCombinaisonPayable: 1,
      miseBaseCentimes: 100,
    );

/// Écrit une entrée officielle dans le repository partagé, puis la relit.
///
/// `arriveeDefinitive` est passé EXPLICITEMENT (`true` / `false` / `null`) :
/// c'est le drapeau dont dépend toute la décision de rattachement.
Future<void> ecrireResultat({
  required DateTime date,
  required int reunion,
  required int course,
  required List<List<int>>? groupes,
  required bool? arriveeDefinitive,
  bool avecRapport = true,
}) async {
  final identite = IdentiteCoursePmu.construire(
    date: date,
    numReunion: reunion,
    numCourse: course,
  )!;
  await ResultatOfficielRepository.instance.enregistrer(
    entree: EntreeResultatOfficiel(
      identite: identite,
      arriveeGroupes: groupes,
      arriveeDefinitive: arriveeDefinitive,
      rapports: avecRapport ? <RapportPmu>[rapportTest()] : const <RapportPmu>[],
      dateRecuperation: DateTime(2026, 11, 28, 12),
    ),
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
    // Le repository de résultats vit dans SharedPreferences : on repart d'un
    // stockage VIDE à chaque cas, sans quoi un cas contaminerait le suivant.
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // ★ ISOLATION — le repository est un SINGLETON : son cache mémoire et son
    //   drapeau `_charge` survivent d'un test à l'autre. Sans cette remise à
    //   zéro, un résultat écrit par un cas resterait visible du suivant, et le
    //   défaut mesuré serait celui du TEST, pas du code. Cette méthode existe
    //   déjà ("tests uniquement") : elle n'est ni créée ni modifiée ici.
    ResultatOfficielRepository.instance.oublierChargementPourTest();
    await ResultatOfficielRepository.instance.charger();

    dossier = await Directory.systemTemp.createTemp('c56_e1_');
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
  //  CAS 1 & 2 — LA CONDITION DE CONSERVATION
  // ═══════════════════════════════════════════════════════════════════════

  group('1-2. Condition de conservation', () {
    test('1. un pronostic AVEC résultat officiel n\'est pas dans la '
        'population purgeable', () async {
      // La purge SQLite n'existe pas (§ mesuré). Ce qui est vérifiable, et ce
      // dont toute purge future dépend, est la DISTINCTION des populations.
      await depot.insererPronostic(
        empreinte: 'p-avec',
        contenu: contenuPronostic(
            dateCourse: '2026-11-28', reunion: 1, course: 3),
        dateCourse: '2026-11-28',
      );
      await depot.insererPronostic(
        empreinte: 'p-sans',
        contenu: contenuPronostic(
            dateCourse: '2026-11-28', reunion: 1, course: 4),
        dateCourse: '2026-11-28',
      );

      expect(await depot.compterPronosticsAvecResultat(), 0,
          reason: 'aucun résultat rattaché au départ');

      final ok = await depot.marquerResultatOfficiel(
          empreinte: 'p-avec', resultatOfficiel: '3-1-7');
      expect(ok, isTrue);
      expect(await depot.compterPronosticsAvecResultat(), 1,
          reason: 'une seule ligne porte un résultat');
      expect(await depot.compterPronostics(), 2,
          reason: 'aucune ligne n\'a été supprimée par le marquage');
    });

    test('2. un pronostic SANS résultat reste distinct et non marqué',
        () async {
      await depot.insererPronostic(
        empreinte: 'p-sans',
        contenu: contenuPronostic(
            dateCourse: '2026-11-28', reunion: 1, course: 4),
        dateCourse: '2026-11-28',
      );
      final lignes =
          await depot.chargerPronosticsAvecEmpreinte('2026-11-28');
      expect(lignes, hasLength(1));
      expect(lignes.single.aUnResultatRattache, isFalse);
      expect(await depot.compterPronosticsAvecResultat(), 0);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  CAS 3 & 4 — INTÉGRITÉ DU CONTENU ET NON-RÉGRESSION DU DÉPÔT
  // ═══════════════════════════════════════════════════════════════════════

  group('3-4. Intégrité et non-régression', () {
    test('3. le contenu est BIT À BIT identique avant et après marquage',
        () async {
      final contenu = contenuPronostic(
          dateCourse: '2026-11-28', reunion: 1, course: 3);
      await depot.insererPronostic(
        empreinte: 'p-integrite',
        contenu: contenu,
        dateCourse: '2026-11-28',
        cleCourse: 'co_abcdef0123456789',
      );

      final avant = (await depot.chargerPronosticsAvecEmpreinte('2026-11-28'))
          .single;

      await depot.marquerResultatOfficiel(
          empreinte: 'p-integrite', resultatOfficiel: '3-1-7');

      final apres = (await depot.chargerPronosticsAvecEmpreinte('2026-11-28'))
          .single;

      expect(apres.contenu, avant.contenu,
          reason: 'le contenu source ne doit pas être réécrit');
      expect(apres.empreinte, avant.empreinte,
          reason: 'l\'empreinte originale ne doit pas changer');
      expect(apres.cleCourse, avant.cleCourse,
          reason: 'la clé de course ne doit pas changer');
      expect(apres.dateCourse, avant.dateCourse);
      expect(apres.creeLe, avant.creeLe,
          reason: 'l\'horodatage initial ne doit pas changer');
      expect(apres.aUnResultatRattache, isTrue,
          reason: 'seul `resultat_officiel` a changé');
    });

    test('4. les invariants du schéma restent vrais', () async {
      expect(await depot.versionSchema(), kVersionSchema,
          reason: 'aucune migration n\'a eu lieu pendant É1');
      final inv = await depot.inventaire();
      for (final table in <String>[
        ...kTablesPermanentes,
        ...kTablesAPurgeExplicite,
      ]) {
        expect(inv.containsKey(table), isTrue, reason: 'table absente : $table');
      }
      // ══ ★ ASSERTION RETIRÉE APRÈS É4-C, ET LA RAISON EST NOMMÉE ══════════
      //
      //    Elle exigeait qu'AUCUNE table `c56_*` n'existe, au motif que
      //    « É4 n'a pas eu lieu ». C'était vrai quand ce test a été écrit.
      //    **Depuis É4-C, c'est FAUX PAR CONSTRUCTION** : `kVersionSchema` vaut
      //    5 et une base créée par le code porte par nature les 8 tables
      //    `c56_*`. L'assertion ne mesurait donc plus un invariant d'É1 ; elle
      //    mesurait un ÉTAT HISTORIQUE du socle.
      //
      //    ⚠️ CE QUI EST CONSERVÉ — et c'est ce qu'É1 doit vraiment garantir :
      //       la table `pronostics` et SON CONTENU sont intacts, aucune ligne
      //       n'est supprimée. C'est mesuré par les autres assertions de cette
      //       classe (aucune suppression) et c'est re-mesuré ci-dessous, au
      //       niveau du CONTENU et non de l'existence d'une table.
      //
      //    ⚠️ CE QUE JE N'AI PAS FAIT : remplacer `isEmpty` par une autre
      //       assertion d'existence de tables. Ce serait déplacer la mesure,
      //       pas la conserver.
      //    ★ REMPLACEMENT PAR UNE MESURE PLUS FORTE, ET RÉELLE. Ce qui doit
      //      être vrai d'É1 en v5 n'est pas « les tables c56 n'existent pas »
      //      mais « É1 n'ÉCRIT RIEN dedans ». Les 8 tables existent donc
      //      (état normal d'une base v5), et toutes doivent compter ZÉRO
      //      ligne après le raccordement d'un résultat.
      for (final table in inv.keys.where((k) => k.startsWith('c56_'))) {
        expect(inv[table], 0,
            reason: 'É1 ne doit écrire AUCUNE ligne dans `$table` : ce sont '
                'les tables dÉ4-C, pas celles de la purge des pronostics');
      }
      // ★ CONTRE-ÉPREUVE de la mesure ci-dessus, et elle a été CORRIGÉE.
      //
      //    Première version : `expect(inv['pronostics'], greaterThan(0))`.
      //    MESURÉ : `Expected: a value greater than <0> / Actual: <0>`. Ce
      //    test n'insère AUCUN pronostic (les insertions sont faites par
      //    d'autres cas), donc ce témoin était faux — c'était mon erreur, pas
      //    un défaut du code.
      //
      //    Le bon témoin est `meta` : elle est peuplée à la CRÉATION de la
      //    base (`version_schema`, `cree_le`), donc toujours non vide ici. Un
      //    compte non nul sur `meta` prouve que `inventaire()` rend de vraies
      //    mesures, et qu'un zéro sur `c56_*` est une INFORMATION et non
      //    l'artefact d'un inventaire qui ne compterait rien.
      expect(inv['meta'], greaterThan(0),
          reason: 'témoin : `meta` est peuplée à la création, donc un zéro sur '
              '`c56_*` est bien une mesure et non un inventaire inopérant');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  CAS 5 — AUCUNE SUPPRESSION
  // ═══════════════════════════════════════════════════════════════════════

  group('5. Aucune suppression', () {
    test('5. aucun chemin de raccordement ne supprime une ligne', () async {
      for (var i = 1; i <= 5; i++) {
        await depot.insererPronostic(
          empreinte: 'p-$i',
          contenu: contenuPronostic(
              dateCourse: '2026-11-28', reunion: 1, course: i),
          dateCourse: '2026-11-28',
        );
      }
      final avant = await depot.compterPronostics();
      expect(avant, 5);

      final rapport = await raccorderResultatOfficielCourse(
        identite: IdentiteCoursePmu.construire(
            date: DateTime(2026, 11, 28), numReunion: 1, numCourse: 3)!,
        fournisseurDepot: fournisseur,
      );
      expect(rapport.statut, StatutRaccordement.resultatNonEtabli);

      expect(await depot.compterPronostics(), avant,
          reason: 'le nombre de lignes est inchangé : rien n\'est supprimé');
      final integrite = await integriteSqliteOk(depot);
      expect(integrite, isTrue);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  CAS 6 & 17 — PROVISOIRE ET DÉFINITIF INCONNU
  // ═══════════════════════════════════════════════════════════════════════

  group('6-17. Résultat non établi', () {
    test('6. un résultat PROVISOIRE ne rattache RIEN', () async {
      await depot.insererPronostic(
        empreinte: 'p-prov',
        contenu: contenuPronostic(
            dateCourse: '2026-11-28', reunion: 1, course: 3),
        dateCourse: '2026-11-28',
      );
      await ecrireResultat(
        date: DateTime(2026, 11, 28),
        reunion: 1,
        course: 3,
        groupes: <List<int>>[
          <int>[3],
          <int>[1],
          <int>[7]
        ],
        arriveeDefinitive: false, // PROVISOIRE
      );

      final rapport = await raccorderResultatOfficielCourse(
        identite: IdentiteCoursePmu.construire(
            date: DateTime(2026, 11, 28), numReunion: 1, numCourse: 3)!,
        fournisseurDepot: fournisseur,
      );

      expect(rapport.statut, StatutRaccordement.resultatNonEtabli);
      expect(rapport.marquees, 0);
      expect(await depot.compterPronosticsAvecResultat(), 0,
          reason: 'une arrivée provisoire n\'est pas un fait établi');
    });

    test('17. un caractère DÉFINITIF INCONNU ne rattache RIEN', () async {
      await depot.insererPronostic(
        empreinte: 'p-inconnu',
        contenu: contenuPronostic(
            dateCourse: '2026-11-28', reunion: 1, course: 3),
        dateCourse: '2026-11-28',
      );
      await ecrireResultat(
        date: DateTime(2026, 11, 28),
        reunion: 1,
        course: 3,
        groupes: <List<int>>[
          <int>[3],
          <int>[1],
          <int>[7]
        ],
        arriveeDefinitive: null, // INCONNU — ni définitif ni provisoire
      );

      final entree = ResultatOfficielRepository.instance.entreePourIdentite(
        IdentiteCoursePmu.construire(
            date: DateTime(2026, 11, 28), numReunion: 1, numCourse: 3)!,
      );
      // ⚠️ Le piège est ici, et il est vérifié explicitement :
      expect(entree!.estProvisoire, isFalse,
          reason: 'estProvisoire vaut (drapeau == false) : null donne false');
      expect(entree.estDefinitiveInconnue, isTrue,
          reason: 'mais le caractère définitif est INCONNU');
      expect(resultatOfficielEtabli(entree), isNull,
          reason: 'la décision porte sur la VALEUR du drapeau, pas sur '
              'la négation de estProvisoire');

      final rapport = await raccorderResultatOfficielCourse(
        identite: IdentiteCoursePmu.construire(
            date: DateTime(2026, 11, 28), numReunion: 1, numCourse: 3)!,
        fournisseurDepot: fournisseur,
      );
      expect(rapport.statut, StatutRaccordement.resultatNonEtabli);
      expect(await depot.compterPronosticsAvecResultat(), 0);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  CAS 7, 15, 16, 20, 21 — RÉSULTATS TARDIFS, HISTORIQUE, REPRISE
  // ═══════════════════════════════════════════════════════════════════════

  group('7-15-16-20-21. Résultats tardifs et reprise', () {
    test('7. un résultat DÉFINITIF reçu APRÈS le pronostic est rattaché',
        () async {
      await depot.insererPronostic(
        empreinte: 'p-tardif',
        contenu: contenuPronostic(
            dateCourse: '2026-11-28', reunion: 1, course: 3),
        dateCourse: '2026-11-28',
      );
      // ① Aucun résultat encore disponible.
      var rapport = await raccorderResultatOfficielCourse(
        identite: IdentiteCoursePmu.construire(
            date: DateTime(2026, 11, 28), numReunion: 1, numCourse: 3)!,
        fournisseurDepot: fournisseur,
      );
      expect(rapport.statut, StatutRaccordement.resultatNonEtabli);

      // ② Le résultat devient disponible, définitif.
      await ecrireResultat(
        date: DateTime(2026, 11, 28),
        reunion: 1,
        course: 3,
        groupes: <List<int>>[
          <int>[3],
          <int>[1],
          <int>[7]
        ],
        arriveeDefinitive: true,
      );
      rapport = await raccorderResultatOfficielCourse(
        identite: IdentiteCoursePmu.construire(
            date: DateTime(2026, 11, 28), numReunion: 1, numCourse: 3)!,
        fournisseurDepot: fournisseur,
      );
      expect(rapport.statut, StatutRaccordement.rattache);
      expect(rapport.marquees, 1);
      expect(await depot.compterPronosticsAvecResultat(), 1);
    });

    test('15. un résultat DÉJÀ disponible avant le raccordement est rattaché',
        () async {
      await ecrireResultat(
        date: DateTime(2026, 11, 28),
        reunion: 1,
        course: 3,
        groupes: <List<int>>[
          <int>[3],
          <int>[1],
          <int>[7]
        ],
        arriveeDefinitive: true,
      );
      await depot.insererPronostic(
        empreinte: 'p-deja',
        contenu: contenuPronostic(
            dateCourse: '2026-11-28', reunion: 1, course: 3),
        dateCourse: '2026-11-28',
      );
      final rapport = await raccorderResultatOfficielCourse(
        identite: IdentiteCoursePmu.construire(
            date: DateTime(2026, 11, 28), numReunion: 1, numCourse: 3)!,
        fournisseurDepot: fournisseur,
      );
      expect(rapport.statut, StatutRaccordement.rattache);
    });

    test('16. un pronostic HISTORIQUE déjà en base est rattaché', () async {
      // Ligne écrite « au passé » : c'est le cas des pronostics qui existaient
      // avant l'introduction du raccordement.
      await depot.insererPronostic(
        empreinte: 'p-historique',
        contenu: contenuPronostic(
            dateCourse: '2026-06-15', reunion: 2, course: 5),
        dateCourse: '2026-06-15',
      );
      await ecrireResultat(
        date: DateTime(2026, 6, 15),
        reunion: 2,
        course: 5,
        groupes: <List<int>>[
          <int>[4],
          <int>[9],
          <int>[2]
        ],
        arriveeDefinitive: true,
      );
      final rapport = await raccorderResultatOfficielCourse(
        identite: IdentiteCoursePmu.construire(
            date: DateTime(2026, 6, 15), numReunion: 2, numCourse: 5)!,
        fournisseurDepot: fournisseur,
      );
      expect(rapport.statut, StatutRaccordement.rattache);
      final lignes =
          await depot.chargerPronosticsAvecEmpreinte('2026-06-15');
      expect(lignes.single.resultatOfficiel, '4-9-2');
    });

    test('20. un ÉCHEC suivi d\'une nouvelle tentative aboutit', () async {
      await depot.insererPronostic(
        empreinte: 'p-echec',
        contenu: contenuPronostic(
            dateCourse: '2026-11-28', reunion: 1, course: 3),
        dateCourse: '2026-11-28',
      );
      // ★ ORDRE VOLONTAIRE DU CODE : le résultat est établi AVANT de solliciter
      //   le dépôt — inutile d'ouvrir une base pour constater qu'il n'y a rien
      //   à écrire. L'indisponibilité du dépôt est donc éprouvée ci-dessous,
      //   une fois le résultat établi.

      // ① Résultat établi, MAIS dépôt indisponible : échec propre, rien d'écrit.
      await ecrireResultat(
        date: DateTime(2026, 11, 28),
        reunion: 1,
        course: 3,
        groupes: <List<int>>[
          <int>[3],
          <int>[1],
          <int>[7]
        ],
        arriveeDefinitive: true,
      );
      final echec = await raccorderResultatOfficielCourse(
        identite: IdentiteCoursePmu.construire(
            date: DateTime(2026, 11, 28), numReunion: 1, numCourse: 3)!,
        fournisseurDepot: () async => null,
      );
      expect(echec.statut, StatutRaccordement.depotIndisponible);
      expect(await depot.compterPronosticsAvecResultat(), 0,
          reason: 'un échec n\'écrit rien');

      // ② Reprise : le dépôt est de nouveau disponible.
      await ecrireResultat(
        date: DateTime(2026, 11, 28),
        reunion: 1,
        course: 3,
        groupes: <List<int>>[
          <int>[3],
          <int>[1],
          <int>[7]
        ],
        arriveeDefinitive: true,
      );
      final reprise = await raccorderResultatOfficielCourse(
        identite: IdentiteCoursePmu.construire(
            date: DateTime(2026, 11, 28), numReunion: 1, numCourse: 3)!,
        fournisseurDepot: fournisseur,
      );
      expect(reprise.statut, StatutRaccordement.rattache);
    });

    test('21. un redémarrage (nouvelle instance de dépôt) n\'empêche pas '
        'le rattachement ultérieur', () async {
      await depot.insererPronostic(
        empreinte: 'p-redemarrage',
        contenu: contenuPronostic(
            dateCourse: '2026-11-28', reunion: 1, course: 3),
        dateCourse: '2026-11-28',
      );
      await depot.fermer();

      // Simulation d'un redémarrage : on rouvre la MÊME base.
      depot = DepotSqlite(
        chemin: '${dossier.path}/pronostic.db',
        fabrique: databaseFactoryFfi,
      );
      await depot.ouvrir();

      await ecrireResultat(
        date: DateTime(2026, 11, 28),
        reunion: 1,
        course: 3,
        groupes: <List<int>>[
          <int>[3],
          <int>[1],
          <int>[7]
        ],
        arriveeDefinitive: true,
      );
      final rapport = await raccorderResultatOfficielCourse(
        identite: IdentiteCoursePmu.construire(
            date: DateTime(2026, 11, 28), numReunion: 1, numCourse: 3)!,
        fournisseurDepot: fournisseur,
      );
      expect(rapport.statut, StatutRaccordement.rattache,
          reason: 'la ligne a survécu à la fermeture du dépôt');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  CAS 8 — IDEMPOTENCE
  // ═══════════════════════════════════════════════════════════════════════

  group('8. Idempotence', () {
    test('8. deux rattachements successifs ne produisent qu\'une écriture',
        () async {
      await depot.insererPronostic(
        empreinte: 'p-idem',
        contenu: contenuPronostic(
            dateCourse: '2026-11-28', reunion: 1, course: 3),
        dateCourse: '2026-11-28',
      );
      await ecrireResultat(
        date: DateTime(2026, 11, 28),
        reunion: 1,
        course: 3,
        groupes: <List<int>>[
          <int>[3],
          <int>[1],
          <int>[7]
        ],
        arriveeDefinitive: true,
      );

      final premier = await raccorderResultatOfficielCourse(
        identite: IdentiteCoursePmu.construire(
            date: DateTime(2026, 11, 28), numReunion: 1, numCourse: 3)!,
        fournisseurDepot: fournisseur,
      );
      expect(premier.statut, StatutRaccordement.rattache);
      expect(premier.marquees, 1);

      final second = await raccorderResultatOfficielCourse(
        identite: IdentiteCoursePmu.construire(
            date: DateTime(2026, 11, 28), numReunion: 1, numCourse: 3)!,
        fournisseurDepot: fournisseur,
      );
      expect(second.statut, StatutRaccordement.dejaRattache);
      expect(second.marquees, 0, reason: 'aucune écriture au second passage');
      expect(second.dejaMarquees, 1);

      // L'écriture directe est elle aussi idempotente.
      final direct1 = await depot.marquerResultatOfficiel(
          empreinte: 'p-idem', resultatOfficiel: '3-1-7');
      final direct2 = await depot.marquerResultatOfficiel(
          empreinte: 'p-idem', resultatOfficiel: '3-1-7');
      expect(direct1, isTrue);
      expect(direct2, isTrue);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  CAS 9 & 10 — INTÉGRITÉ SQLITE
  // ═══════════════════════════════════════════════════════════════════════

  group('9-10. Contrôles SQLite', () {
    test('9. PRAGMA integrity_check rend ok après marquage', () async {
      await depot.insererPronostic(
        empreinte: 'p-int',
        contenu: contenuPronostic(
            dateCourse: '2026-11-28', reunion: 1, course: 3),
        dateCourse: '2026-11-28',
      );
      await depot.marquerResultatOfficiel(
          empreinte: 'p-int', resultatOfficiel: '3-1-7');
      expect(await integriteSqliteOk(depot), isTrue);
    });

    test('10. PRAGMA foreign_key_check ne signale aucune anomalie', () async {
      await depot.insererPronostic(
        empreinte: 'p-fk',
        contenu: contenuPronostic(
            dateCourse: '2026-11-28', reunion: 1, course: 3),
        dateCourse: '2026-11-28',
      );
      await depot.marquerResultatOfficiel(
          empreinte: 'p-fk', resultatOfficiel: '3-1-7');
      expect(await violationsClesEtrangeresSqlite(depot), isEmpty);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  CAS 11, 12, 13 — PÉRIMÈTRE EXACT DU RAPPROCHEMENT
  // ═══════════════════════════════════════════════════════════════════════

  group('11-12-13. Périmètre exact', () {
    test('11. plusieurs courses d\'une même journée gardent des résultats '
        'DIFFÉRENTS', () async {
      for (var c = 1; c <= 3; c++) {
        await depot.insererPronostic(
          empreinte: 'p-jour-$c',
          contenu: contenuPronostic(
              dateCourse: '2026-11-28', reunion: 1, course: c),
          dateCourse: '2026-11-28',
        );
      }
      // Trois arrivées DIFFÉRENTES le même jour.
      await ecrireResultat(
        date: DateTime(2026, 11, 28),
        reunion: 1,
        course: 1,
        groupes: <List<int>>[
          <int>[1],
          <int>[2],
          <int>[3]
        ],
        arriveeDefinitive: true,
      );
      await ecrireResultat(
        date: DateTime(2026, 11, 28),
        reunion: 1,
        course: 2,
        groupes: <List<int>>[
          <int>[9],
          <int>[8],
          <int>[7]
        ],
        arriveeDefinitive: true,
      );
      await ecrireResultat(
        date: DateTime(2026, 11, 28),
        reunion: 1,
        course: 3,
        groupes: <List<int>>[
          <int>[5],
          <int>[4],
          <int>[6]
        ],
        arriveeDefinitive: true,
      );

      final rapports = await raccorderResultatsOfficielsDuJour(
        date: DateTime(2026, 11, 28),
        numReunion: 1,
        numerosCourse: <int>[1, 2, 3],
        fournisseurDepot: fournisseur,
      );
      expect(rapports, hasLength(3));
      expect(rapports.every((r) => r.statut == StatutRaccordement.rattache),
          isTrue);

      final lignes =
          await depot.chargerPronosticsAvecEmpreinte('2026-11-28');
      final Map<String, String?> parCourse = <String, String?>{};
      for (final l in lignes) {
        final id = identiteDepuisContenu(l.contenu)!;
        parCourse[id.courseKey] = l.resultatOfficiel;
      }
      expect(parCourse['R1C1_28112026'], '1-2-3');
      expect(parCourse['R1C2_28112026'], '9-8-7');
      expect(parCourse['R1C3_28112026'], '5-4-6');
    });

    test('12. plusieurs pronostics d\'UNE MÊME course reçoivent tous le '
        'même résultat', () async {
      await depot.insererPronostic(
        empreinte: 'p-a',
        contenu: contenuPronostic(
            dateCourse: '2026-11-28',
            reunion: 1,
            course: 3,
            auteur: 'DATAHIPPIQUE'),
        dateCourse: '2026-11-28',
      );
      await depot.insererPronostic(
        empreinte: 'p-b',
        contenu: contenuPronostic(
            dateCourse: '2026-11-28',
            reunion: 1,
            course: 3,
            auteur: 'EQUIDIA'),
        dateCourse: '2026-11-28',
      );
      await ecrireResultat(
        date: DateTime(2026, 11, 28),
        reunion: 1,
        course: 3,
        groupes: <List<int>>[
          <int>[3],
          <int>[1],
          <int>[7]
        ],
        arriveeDefinitive: true,
      );
      final rapport = await raccorderResultatOfficielCourse(
        identite: IdentiteCoursePmu.construire(
            date: DateTime(2026, 11, 28), numReunion: 1, numCourse: 3)!,
        fournisseurDepot: fournisseur,
      );
      expect(rapport.marquees, 2,
          reason: 'les deux pronostics de la course sont marqués');
      expect(await depot.compterPronosticsAvecResultat(), 2);
    });

    test('13. deux courses DIFFÉRENTES avec des contenus IDENTIQUES hors '
        'identité ne se contaminent pas', () async {
      // Même auteur, même classement, SEULES les composantes d'identité
      // diffèrent : c'est le cas qui révèle un rapprochement approximatif.
      await depot.insererPronostic(
        empreinte: 'p-c1',
        contenu: contenuPronostic(
            dateCourse: '2026-11-28', reunion: 1, course: 1),
        dateCourse: '2026-11-28',
      );
      await depot.insererPronostic(
        empreinte: 'p-c2',
        contenu: contenuPronostic(
            dateCourse: '2026-11-28', reunion: 1, course: 2),
        dateCourse: '2026-11-28',
      );
      // Un résultat pour la course 1 SEULEMENT.
      await ecrireResultat(
        date: DateTime(2026, 11, 28),
        reunion: 1,
        course: 1,
        groupes: <List<int>>[
          <int>[3],
          <int>[1],
          <int>[7]
        ],
        arriveeDefinitive: true,
      );
      final rapport = await raccorderResultatOfficielCourse(
        identite: IdentiteCoursePmu.construire(
            date: DateTime(2026, 11, 28), numReunion: 1, numCourse: 1)!,
        fournisseurDepot: fournisseur,
      );
      expect(rapport.marquees, 1);
      expect(rapport.horsCourse, 1,
          reason: 'la course 2 a été VUE et ÉCARTÉE, pas ignorée');

      final lignes =
          await depot.chargerPronosticsAvecEmpreinte('2026-11-28');
      final c2 = lignes.firstWhere((l) => l.empreinte == 'p-c2');
      expect(c2.aUnResultatRattache, isFalse,
          reason: 'le résultat de la course 1 ne fuit PAS sur la course 2');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  CAS 14 — EMPREINTE ORIGINALE
  // ═══════════════════════════════════════════════════════════════════════

  group('14. Empreinte originale', () {
    test('14. l\'empreinte utilisée pour marquer est celle STOCKÉE, jamais '
        'une empreinte recalculée', () async {
      const empreinteReelle = 'EMPREINTE-STOCKEE-abc123';
      await depot.insererPronostic(
        empreinte: empreinteReelle,
        contenu: contenuPronostic(
            dateCourse: '2026-11-28', reunion: 1, course: 3),
        dateCourse: '2026-11-28',
      );

      final lignes =
          await depot.chargerPronosticsAvecEmpreinte('2026-11-28');
      expect(lignes.single.empreinte, empreinteReelle,
          reason: 'la colonne `empreinte` est lue telle quelle');

      // Un marquage sur une empreinte INVENTÉE ne touche rien.
      final fantome = await depot.marquerResultatOfficiel(
          empreinte: 'empreinte-recalculee-qui-nexiste-pas',
          resultatOfficiel: '3-1-7');
      expect(fantome, isFalse,
          reason: 'une empreinte non stockée ne désigne aucune ligne');
      expect(await depot.compterPronosticsAvecResultat(), 0,
          reason: 'aucune ligne n\'a été touchée par erreur');

      // Le marquage sur l'empreinte STOCKÉE réussit.
      final reel = await depot.marquerResultatOfficiel(
          empreinte: empreinteReelle, resultatOfficiel: '3-1-7');
      expect(reel, isTrue);
      expect(await depot.compterPronosticsAvecResultat(), 1);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  CAS 18, 19 — CONTENUS DÉGRADÉS ET IDENTITÉS AMBIGUËS
  // ═══════════════════════════════════════════════════════════════════════

  group('18-19. Contenus dégradés', () {
    test('18. un contenu absent, incomplet ou malformé ne provoque AUCUNE '
        'écriture', () async {
      final cas = <String, String>{
        'vide': '',
        'non-json': 'ceci n\'est pas du json',
        'json-scalaire': '42',
        'sans-dateCourse': jsonEncode(<String, Object?>{
          'reunion': 1,
          'course': 3,
        }),
        'date-invalide': jsonEncode(<String, Object?>{
          'dateCourse': '2026-02-31',
          'reunion': 1,
          'course': 3,
        }),
        'sans-course': jsonEncode(<String, Object?>{
          'dateCourse': '2026-11-28',
          'reunion': 1,
        }),
      };

      var i = 0;
      for (final entree in cas.entries) {
        await depot.insererPronostic(
          empreinte: 'p-degrade-${i++}',
          contenu: entree.value,
          dateCourse: '2026-11-28',
        );
      }

      await ecrireResultat(
        date: DateTime(2026, 11, 28),
        reunion: 1,
        course: 3,
        groupes: <List<int>>[
          <int>[3],
          <int>[1],
          <int>[7]
        ],
        arriveeDefinitive: true,
      );

      final rapport = await raccorderResultatOfficielCourse(
        identite: IdentiteCoursePmu.construire(
            date: DateTime(2026, 11, 28), numReunion: 1, numCourse: 3)!,
        fournisseurDepot: fournisseur,
      );
      expect(rapport.marquees, 0,
          reason: 'un contenu illisible ne donne jamais une identité');
      expect(rapport.identitesIndeterminables, cas.length);
      expect(await depot.compterPronosticsAvecResultat(), 0);

      // Aucun contenu n'a été réécrit pour « réparer » quoi que ce soit.
      final lignes =
          await depot.chargerPronosticsAvecEmpreinte('2026-11-28');
      expect(
          lignes
              .firstWhere((l) => l.empreinte == 'p-degrade-0')
              .contenu,
          cas['vide'],
          reason: 'un contenu vide reste vide : il n\'est pas reconstruit');
    });

    test('19. une identité AMBIGUË ou non concordante n\'est jamais '
        'rapprochée par ressemblance', () async {
      // Même date, même réunion, MÊME contenu, mais une AUTRE course.
      await ecrireResultat(
        date: DateTime(2026, 11, 28),
        reunion: 1,
        course: 7,
        groupes: <List<int>>[
          <int>[3],
          <int>[1],
          <int>[7]
        ],
        arriveeDefinitive: true,
      );
      await depot.insererPronostic(
        empreinte: 'p-autre',
        contenu: contenuPronostic(
            dateCourse: '2026-11-28', reunion: 1, course: 8),
        dateCourse: '2026-11-28',
      );

      final rapport = await raccorderResultatOfficielCourse(
        identite: IdentiteCoursePmu.construire(
            date: DateTime(2026, 11, 28), numReunion: 1, numCourse: 7)!,
        fournisseurDepot: fournisseur,
      );
      expect(rapport.marquees, 0);
      expect(rapport.horsCourse, 1);
      expect(await depot.compterPronosticsAvecResultat(), 0,
          reason: 'la course 8 ne reçoit pas le résultat de la course 7');

      // Une identité invalide ne traite rien du tout.
      final invalide = await raccorderResultatOfficielCourse(
        identite: IdentiteCoursePmu(
            numReunion: 0, numCourse: 0, date: DateTime(1800, 1, 1)),
        fournisseurDepot: fournisseur,
      );
      expect(invalide.statut, StatutRaccordement.identiteIndeterminable);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  CAS 22, 23 — INTERACTION AVEC LA PURGE ET BORNES
  // ═══════════════════════════════════════════════════════════════════════

  group('22-23. Purge et bornes de conservation', () {
    test('22. le marquage est indépendant de l\'âge de la ligne : une ligne '
        'ancienne marquée bascule dans la population conservée', () async {
      // Ligne « vieille » de plus de 90 jours, non marquée.
      await depot.insererPronostic(
        empreinte: 'p-vieille',
        contenu: contenuPronostic(
            dateCourse: '2025-01-10', reunion: 1, course: 2),
        dateCourse: '2025-01-10',
      );
      expect(await depot.compterPronosticsAvecResultat(), 0);
      expect(await depot.compterPronostics(), 1,
          reason: 'aucune purge n\'existe : la ligne est toujours là');

      await ecrireResultat(
        date: DateTime(2025, 1, 10),
        reunion: 1,
        course: 2,
        groupes: <List<int>>[
          <int>[1],
          <int>[2],
          <int>[3]
        ],
        arriveeDefinitive: true,
      );
      final rapport = await raccordementHistorique(
        dateDebut: DateTime(2025, 1, 10),
        dateFin: DateTime(2025, 1, 10),
        fournisseurDepot: fournisseur,
      );
      expect(rapport.marquees, 1,
          reason: 'une ligne ancienne est rattachable : la conservation est '
              'une propriété du contenu, pas de l\'âge');
      expect(await depot.compterPronostics(), 1,
          reason: 'toujours aucune suppression');
    });

    test('23. la borne d\'ancienneté n\'est PAS modifiée par É1', () async {
      // La borne vit dans la mémoire IA ; É1 ne la touche pas. On vérifie ici
      // ce qui est vérifiable côté SQLite : aucun filtre d\'âge n\'est appliqué
      // par le raccordement, et aucune constante de durée n\'existe dans le
      // dépôt SQLite.
      expect(kMaxPronosticsAgeJours, 90,
          reason: 'la constante documentée reste 90 jours');
      expect(await depot.compterPronostics(), 0);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  CAS 24 — ARRIVÉE CORRIGÉE
  // ═══════════════════════════════════════════════════════════════════════

  group('24. Arrivée officielle corrigée', () {
    test('24. une arrivée corrigée met à jour la colonne selon le mécanisme '
        'EXISTANT, sans second mécanisme', () async {
      await depot.insererPronostic(
        empreinte: 'p-corrige',
        contenu: contenuPronostic(
            dateCourse: '2026-11-28', reunion: 1, course: 3),
        dateCourse: '2026-11-28',
      );
      await ecrireResultat(
        date: DateTime(2026, 11, 28),
        reunion: 1,
        course: 3,
        groupes: <List<int>>[
          <int>[3],
          <int>[1],
          <int>[7]
        ],
        arriveeDefinitive: true,
      );
      var rapport = await raccorderResultatOfficielCourse(
        identite: IdentiteCoursePmu.construire(
            date: DateTime(2026, 11, 28), numReunion: 1, numCourse: 3)!,
        fournisseurDepot: fournisseur,
      );
      expect(rapport.statut, StatutRaccordement.rattache);

      // L'opérateur CORRIGE l'arrivée : le repository applique SA politique.
      await ecrireResultat(
        date: DateTime(2026, 11, 28),
        reunion: 1,
        course: 3,
        groupes: <List<int>>[
          <int>[7],
          <int>[3],
          <int>[1]
        ],
        arriveeDefinitive: true,
      );
      rapport = await raccorderResultatOfficielCourse(
        identite: IdentiteCoursePmu.construire(
            date: DateTime(2026, 11, 28), numReunion: 1, numCourse: 3)!,
        fournisseurDepot: fournisseur,
      );
      // Le repository conserve l'arrivée locale en cas de CONFLIT (politique
      // documentée `:720-730`). Le raccordement ne tranche pas : il rapporte.
      final lignes =
          await depot.chargerPronosticsAvecEmpreinte('2026-11-28');
      expect(lignes.single.resultatOfficiel, isNotNull);
      expect(rapport.statut,
          anyOf(StatutRaccordement.dejaRattache, StatutRaccordement.rattache));
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  CAS 25 — ABSENCE D'EFFET SECONDAIRE SUR L'IA
  // ═══════════════════════════════════════════════════════════════════════

  group('25. Absence d\'effet secondaire', () {
    test('25. le raccordement ne touche AUCUN mécanisme IA', () async {
      // Le raccordement n'importe ni n'appelle le moteur IA. Ce qui est
      // vérifiable ici : aucune constante protégée n'est modifiée, et le
      // raccordement ne produit AUCUNE écriture hors `pronostics`.
      final avant = await depot.inventaire();

      await depot.insererPronostic(
        empreinte: 'p-ia',
        contenu: contenuPronostic(
            dateCourse: '2026-11-28', reunion: 1, course: 3),
        dateCourse: '2026-11-28',
      );
      await ecrireResultat(
        date: DateTime(2026, 11, 28),
        reunion: 1,
        course: 3,
        groupes: <List<int>>[
          <int>[3],
          <int>[1],
          <int>[7]
        ],
        arriveeDefinitive: true,
      );
      await raccorderResultatOfficielCourse(
        identite: IdentiteCoursePmu.construire(
            date: DateTime(2026, 11, 28), numReunion: 1, numCourse: 3)!,
        fournisseurDepot: fournisseur,
      );

      final apres = await depot.inventaire();
      // Aucune table IA n'a été créée ni alimentée par ce chemin.
      for (final table in <String>[
        'elo_ratings',
        'observations',
        'courses',
      ]) {
        expect(apres[table], avant[table],
            reason: 'la table $table ne doit pas être touchée par É1');
      }
      expect(await depot.compterPronosticsAvecResultat(), 1);
    });
  });
}

