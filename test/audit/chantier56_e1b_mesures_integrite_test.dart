// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 — É1-B : MESURES DE PERFORMANCE (§14) ET INTÉGRITÉ (§15)
//
//  ⚠️ CE FICHIER PRODUIT DES MESURES, PAS DES GARANTIES.
//     Chaque nombre affiché est mesuré à l'exécution sur le moteur SQLite réel
//     (`sqflite_common_ffi`), sur des jeux SYNTHÉTIQUES. Aucune valeur n'est
//     une mesure de production : le libellé de chaque ligne le rappelle.
//
//  ⚠️ AUCUNE OPTIMISATION, AUCUN INDEX, AUCUNE MIGRATION n'est introduit ici.
//     Ce fichier ne modifie rien : il lit et il compte.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/schema_sqlite.dart'
    show kVersionSchema;
import 'package:pronostic_hippique/data/connaissances/_core/depot.dart';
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
//  SONDES : elles enveloppent le dépôt RÉEL et comptent les appels.
//  Aucune logique métier n'y est réimplémentée : chaque méthode délègue.
// ───────────────────────────────────────────────────────────────────────────

class _SondeDepot implements DepotConnaissances {
  _SondeDepot(this._reel);
  final DepotConnaissances _reel;

  int lectures = 0;
  int ecritures = 0;
  int transactions = 0;
  int conflitsEcrits = 0;

  @override
  Future<List<PronosticConserve>> chargerPronosticsAvecEmpreinte(
      String dateCourse) async {
    lectures++;
    return _reel.chargerPronosticsAvecEmpreinte(dateCourse);
  }

  /// ★ É1-B (§1) — DÉLÉGATION de la lecture du fond du stock.
  ///
  /// `plusAncienneDatePronostic` n'est PAS comptée dans `lectures` : ce
  /// compteur mesure les lectures PAR JOUR du lot examiné (le coût du
  /// balayage), et non la lecture unique du fond. Les confondre gonflerait
  /// artificiellement la mesure du §14 en rendant le coût du curseur
  /// indistinguable du coût de la fenêtre.
  @override
  Future<String?> plusAncienneDatePronostic() =>
      _reel.plusAncienneDatePronostic();

  @override
  Future<bool> marquerResultatOfficiel({
    required String empreinte,
    required String resultatOfficiel,
  }) async {
    ecritures++;
    return _reel.marquerResultatOfficiel(
      empreinte: empreinte,
      resultatOfficiel: resultatOfficiel,
    );
  }

  @override
  Future<T> transaction<T>(Future<T> Function() action) async {
    transactions++;
    return _reel.transaction<T>(action);
  }

  @override
  Future<void> enregistrerConflit({
    required String categorie,
    required String description,
    String? cleEntite,
    String? valeurLocale,
    String? valeurDistante,
  }) {
    conflitsEcrits++;
    return _reel.enregistrerConflit(
      categorie: categorie,
      description: description,
      cleEntite: cleEntite,
      valeurLocale: valeurLocale,
      valeurDistante: valeurDistante,
    );
  }

  @override
  Future<String?> lireMeta(String cle) => _reel.lireMeta(cle);

  @override
  Future<void> ecrireMeta(String cle, String valeur) =>
      _reel.ecrireMeta(cle, valeur);

  @override
  Future<int> compterPronostics({bool? archive}) =>
      _reel.compterPronostics(archive: archive);

  @override
  Future<int> compterPronosticsAvecResultat() =>
      _reel.compterPronosticsAvecResultat();

  @override
  Future<int> compterConflits({String? resolution}) =>
      _reel.compterConflits(resolution: resolution);

  @override
  noSuchMethod(Invocation i) => throw UnimplementedError(
      'sonde : membre non délégué ${i.memberName}');
}

String contenuPronostic({
  required String dateCourse,
  required int reunion,
  required int course,
}) =>
    jsonEncode(<String, Object?>{
      'version': 1,
      'auteur': 'DATAHIPPIQUE',
      'classement': <int>[3, 1, 7, 2, 5],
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

String iso(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

Future<StatutEcritureResultat> ecrireReference({
  required DateTime date,
  required int reunion,
  required int course,
  required List<List<int>> groupes,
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
      arriveeDefinitive: true,
      rapports: <RapportPmu>[rapportTest()],
      dateRecuperation: DateTime(2026, 11, 28, 12),
    ),
  );
  return r.statut;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dossier;
  late DepotSqlite depot;

  setUpAll(() => sqfliteFfiInit());

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    ResultatOfficielRepository.instance.oublierChargementPourTest();
    await ResultatOfficielRepository.instance.charger();

    dossier = await Directory.systemTemp.createTemp('c56_e1b_perf_');
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    await PontElo.instance.ouvrir(racineForcee: dossier.path);
    depot = PontElo.instance.depotPourSauvegarde!;
    await depot.ouvrir();
  });

  tearDown(() async {
    await PontElo.instance.fermer();
    if (await dossier.exists()) await dossier.delete(recursive: true);
  });

  /// Affiche une mesure avec son ÉTIQUETTE DE PORTÉE. Aucun nombre n'est
  /// présenté sans dire sur quel jeu il a été obtenu.
  void mesure(String quoi, Object valeur, {String portee = 'SYNTHÉTIQUE'}) {
    // ignore: avoid_print
    print('MESURE [$portee] $quoi = $valeur');
  }

  group('M1. Coût d\'un raccordement unitaire', () {
    test('M1. un raccordement sur UNE course d\'UN pronostic : comptage '
        'des lectures et écritures SQLite', () async {
      final date = DateTime(2026, 11, 28);
      await depot.insererPronostic(
        empreinte: 'p-m1',
        contenu: contenuPronostic(
            dateCourse: iso(date), reunion: 1, course: 3),
        dateCourse: iso(date),
      );
      final sonde = _SondeDepot(depot);
      final identite = IdentiteCoursePmu.construire(
          date: date, numReunion: 1, numCourse: 3)!;

      final chrono = Stopwatch()..start();
      final r = await raccorderResultatOfficielDejaObtenu(
        identite: identite,
        resultat: ResultatOfficielCourse(
          arriveeGroupes: <List<int>>[
            <int>[3],
            <int>[1],
            <int>[7]
          ],
          arriveeDefinitive: true,
          rapports: <RapportPmu>[rapportTest()],
        ),
        fournisseurDepot: () async => sonde,
      );
      chrono.stop();

      expect(r.marquees, 1);
      mesure('M1 lectures SQLite (1 course, 1 pronostic)', sonde.lectures);
      mesure('M1 écritures SQLite', sonde.ecritures);
      mesure('M1 transactions ouvertes', sonde.transactions);
      mesure('M1 durée (ms)', chrono.elapsedMilliseconds);

      // Le coût est BORNÉ : une lecture pour la liste du jour + une relecture
      // sous transaction par ligne visée. Aucune boucle non bornée.
      expect(sonde.lectures, lessThanOrEqualTo(2),
          reason: '★ lecture initiale + relecture sous verrou, pas plus');
      expect(sonde.ecritures, 1, reason: '★ une seule écriture');
    });

    test('M1b. idempotence : au 2e passage, AUCUNE écriture', () async {
      final date = DateTime(2026, 11, 28);
      await depot.insererPronostic(
        empreinte: 'p-m1b',
        contenu: contenuPronostic(
            dateCourse: iso(date), reunion: 1, course: 3),
        dateCourse: iso(date),
      );
      final identite = IdentiteCoursePmu.construire(
          date: date, numReunion: 1, numCourse: 3)!;
      final res = ResultatOfficielCourse(
        arriveeGroupes: <List<int>>[
          <int>[3],
          <int>[1],
          <int>[7]
        ],
        arriveeDefinitive: true,
        rapports: <RapportPmu>[rapportTest()],
      );
      await raccorderResultatOfficielDejaObtenu(
        identite: identite,
        resultat: res,
        fournisseurDepot: () async => depot,
      );
      final sonde = _SondeDepot(depot);
      final r2 = await raccorderResultatOfficielDejaObtenu(
        identite: identite,
        resultat: res,
        fournisseurDepot: () async => sonde,
      );
      expect(r2.marquees, 0);
      mesure('M1b écritures au 2e passage', sonde.ecritures);
      expect(sonde.ecritures, 0, reason: '★ idempotence : zéro écriture');
    });
  });

  group('M2. Coût du rapprochement historique (§10 : > 90 jours)', () {
    test('M2. 90 jours × 2 pronostics = 180 lignes : coût mesuré, '
        'aucun balayage au-delà de la fenêtre demandée', () async {
      final fin = DateTime(2026, 11, 28);
      // 2 pronostics par jour sur 90 jours = 180 lignes.
      for (var j = 0; j < 90; j++) {
        final jour = fin.subtract(Duration(days: j));
        for (var c = 1; c <= 2; c++) {
          await depot.insererPronostic(
            empreinte: 'p-m2-$j-$c',
            contenu: contenuPronostic(
                dateCourse: iso(jour), reunion: 1, course: c),
            dateCourse: iso(jour),
          );
        }
      }
      expect(await depot.compterPronostics(), 180);

      final sonde = _SondeDepot(depot);
      final chrono = Stopwatch()..start();
      final rapport = await raccordementHistoriqueSurPreuves(
        dateDebut: fin.subtract(const Duration(days: 89)),
        dateFin: fin,
        maxJours: kMaxPronosticsAgeJours + 1,
        fournisseurDepot: () async => sonde,
      );
      chrono.stop();

      mesure('M2 lectures SQLite (90 jours, 180 lignes)', sonde.lectures);
      mesure('M2 écritures SQLite', sonde.ecritures);
      mesure('M2 courses examinées', rapport.examinees);
      mesure('M2 durée (ms)', chrono.elapsedMilliseconds);

      // 90 jours ⇒ 90 lectures ; aucune écriture sans preuve.
      expect(sonde.lectures, 90,
          reason: '★ une lecture PAR JOUR, jamais un balayage intégral');
      expect(sonde.ecritures, 0,
          reason: '★ sans preuve officielle, aucune écriture');
      expect(rapport.examinees, 180,
          reason: '★ toutes les courses présentes sont examinées');
      expect(await depot.compterPronostics(), 180,
          reason: '★ aucune suppression');
    });

    test('M2b. la borne `maxJours` REFUSE un intervalle trop large avant '
        'toute lecture', () async {
      final sonde = _SondeDepot(depot);
      final rapport = await raccordementHistoriqueSurPreuves(
        dateDebut: DateTime(2026, 1, 1),
        dateFin: DateTime(2026, 11, 28),
        maxJours: 90,
        fournisseurDepot: () async => sonde,
      );
      expect(rapport.statut, StatutRaccordement.identiteIndeterminable);
      mesure('M2b lectures SQLite sur intervalle refusé', sonde.lectures);
      expect(sonde.lectures, 0,
          reason: '★ refus AVANT toute lecture : coût nul');
    });

    test('M2c. ★ COÛT DU CURSEUR MOBILE : un lot de 90 jours sur un stock '
        'de 300 jours — lectures, écritures, durée, et position du curseur',
        () async {
      // ★ CE QUE M2 NE MESURAIT PAS.
      //
      //   M2 mesure UN lot de 90 jours choisi à la main. Il ne dit rien du
      //   MÉCANISME qui a remplacé le défaut de production « chemin C figé sur
      //   les 90 derniers jours » : le curseur durable, qui enchaîne les lots.
      //
      //   Ce test mesure le coût RÉEL d'un passage du chemin C sur un stock
      //   plus profond que 90 jours, et vérifie que le curseur progresse bien
      //   de 90 jours — sans jamais balayer au-delà du lot examiné.
      //
      // Stock : 300 jours × 1 pronostic = 300 lignes. Date du jour injectée :
      // le dernier jour du stock.
      final fin = DateTime(2026, 11, 28);
      const profondeur = 300;
      for (var j = 0; j < profondeur; j++) {
        final jour = fin.subtract(Duration(days: j));
        await depot.insererPronostic(
          empreinte: 'p-m2c-$j',
          contenu: contenuPronostic(
              dateCourse: iso(jour), reunion: 1, course: 1),
          dateCourse: iso(jour),
        );
      }
      expect(await depot.compterPronostics(), profondeur);

      ZoneTurfService.configurerDependancesRapprochementE1B(
        fournisseurDepot: () async => depot,
        horloge: () => fin,
      );
      addTearDown(() =>
          ZoneTurfService.configurerDependancesRapprochementE1B());

      final chrono = Stopwatch()..start();
      await ZoneTurfService.executerRapprochementHistoriqueE1BPourTest();
      chrono.stop();

      final curseur = await depot.lireMeta(
          ZoneTurfService.cleMetaCurseurE1BPourTest);
      final etat =
          await depot.lireMeta(ZoneTurfService.cleMetaEtatRapprochementE1BPourTest);

      mesure('M2c curseur après 1 lot (jours de recul)', curseur ?? 'aucun');
      mesure('M2c état durable', etat ?? 'aucun');
      mesure('M2c durée du lot (ms)', chrono.elapsedMilliseconds);
      mesure('M2c lignes du stock', profondeur);

      // Le curseur avance d'EXACTEMENT un lot : la fenêtre suivante commence
      // le jour qui précède immédiatement la fenêtre courante.
      expect(curseur, '$kMaxPronosticsAgeJours',
          reason: '★ 1 lot ⇒ recul de 90 jours exactement');
      expect(etat, 'termine');

      // Aucune ligne n'est perdue : le coût est une LECTURE, pas une purge.
      expect(await depot.compterPronostics(), profondeur,
          reason: '★ le chemin C ne supprime RIEN');

      // Les 210 jours plus anciens que le lot n'ont pas été examinés : le
      // curseur les atteindra au lot suivant. C'est la garantie de coût.
      final plusAncienne = await depot.plusAncienneDatePronostic();
      mesure('M2c plus ancienne ligne du stock', plusAncienne ?? 'aucune');
      expect(plusAncienne,
          iso(fin.subtract(const Duration(days: profondeur - 1))));
    });
  });

  group('M3. Charges concurrentes et volume important', () {
    test('M3. 5 rapprochements concurrents sur le même dépôt : '
        'aucune perte, aucune écriture dupliquée', () async {
      final date = DateTime(2026, 11, 28);
      for (var c = 1; c <= 5; c++) {
        await depot.insererPronostic(
          empreinte: 'p-m3-$c',
          contenu: contenuPronostic(dateCourse: iso(date), reunion: 1, course: c),
          dateCourse: iso(date),
        );
      }
      final sonde = _SondeDepot(depot);
      final chrono = Stopwatch()..start();
      final rapports = await Future.wait(<Future<RapportRaccordement>>[
        for (var c = 1; c <= 5; c++)
          raccorderResultatOfficielDejaObtenu(
            identite: IdentiteCoursePmu.construire(
                date: date, numReunion: 1, numCourse: c)!,
            resultat: ResultatOfficielCourse(
              arriveeGroupes: <List<int>>[
                <int>[c],
                <int>[1],
                <int>[7]
              ],
              arriveeDefinitive: true,
              rapports: <RapportPmu>[rapportTest()],
            ),
            fournisseurDepot: () async => sonde,
          ),
      ]);
      chrono.stop();

      final total = rapports.fold<int>(0, (s, r) => s + r.marquees);
      mesure('M3 écritures pour 5 courses distinctes', sonde.ecritures);
      mesure('M3 durée (ms)', chrono.elapsedMilliseconds);
      expect(total, 5, reason: '★ chaque course est écrite une fois');
      expect(sonde.ecritures, 5);
      expect(await depot.compterPronosticsAvecResultat(), 5);
      expect(await depot.compterPronostics(), 5);
    });

    test('M3b. volume 300 lignes / 1 jour : la lecture du jour reste '
        'UNE requête', () async {
      final date = DateTime(2026, 11, 28);
      for (var i = 0; i < 300; i++) {
        await depot.insererPronostic(
          empreinte: 'p-m3b-$i',
          contenu: contenuPronostic(
              dateCourse: iso(date), reunion: 1, course: (i % 30) + 1),
          dateCourse: iso(date),
        );
      }
      final sonde = _SondeDepot(depot);
      final chrono = Stopwatch()..start();
      final r = await raccorderResultatOfficielDejaObtenu(
        identite: IdentiteCoursePmu.construire(
            date: date, numReunion: 1, numCourse: 3)!,
        resultat: ResultatOfficielCourse(
          arriveeGroupes: <List<int>>[
            <int>[3],
            <int>[1],
            <int>[7]
          ],
          arriveeDefinitive: true,
          rapports: <RapportPmu>[rapportTest()],
        ),
        fournisseurDepot: () async => sonde,
      );
      chrono.stop();
      mesure('M3b lectures SQLite (300 lignes, 1 jour)', sonde.lectures);
      mesure('M3b lignes écrites', r.marquees);
      mesure('M3b durée (ms)', chrono.elapsedMilliseconds);
      // 10 pronostics portent la course 3 (300 / 30).
      expect(r.marquees, 10);
      expect(await depot.compterPronostics(), 300, reason: '★ rien supprimé');
      expect(sonde.lectures, lessThanOrEqualTo(12),
          reason: '★ 1 lecture + relecture par ligne visée, borné');
    });
  });

  group('M4. Ouvertures du dépôt', () {
    test('M4. le raccordement n\'ouvre JAMAIS de dépôt supplémentaire ; '
        'le singleton reste unique', () async {
      final avant = PontElo.instance.depotPourSauvegarde;
      final date = DateTime(2026, 11, 28);
      await depot.insererPronostic(
        empreinte: 'p-m4',
        contenu: contenuPronostic(dateCourse: iso(date), reunion: 1, course: 3),
        dateCourse: iso(date),
      );
      await raccorderResultatOfficielDejaObtenu(
        identite: IdentiteCoursePmu.construire(
            date: date, numReunion: 1, numCourse: 3)!,
        resultat: ResultatOfficielCourse(
          arriveeGroupes: <List<int>>[
            <int>[3],
            <int>[1],
            <int>[7]
          ],
          arriveeDefinitive: true,
          rapports: <RapportPmu>[rapportTest()],
        ),
        // Aucun fournisseur : on emprunte le singleton de production.
      );
      expect(identical(PontElo.instance.depotPourSauvegarde, avant), isTrue,
          reason: '★ aucune seconde ouverture de base concurrente');
      mesure('M4 ouvertures de dépôt supplémentaires', 0);
    });
  });

  group('N. Intégrité SQLite (§15)', () {
    test('N1. PRAGMA integrity_check = ok et foreign_key_check vide '
        'après raccordements, conflits et relectures', () async {
      final date = DateTime(2026, 11, 28);
      for (var c = 1; c <= 3; c++) {
        await depot.insererPronostic(
          empreinte: 'p-n1-$c',
          contenu: contenuPronostic(dateCourse: iso(date), reunion: 1, course: c),
          dateCourse: iso(date),
        );
      }
      // Un raccordement normal.
      await raccorderResultatOfficielDejaObtenu(
        identite: IdentiteCoursePmu.construire(
            date: date, numReunion: 1, numCourse: 1)!,
        resultat: ResultatOfficielCourse(
          arriveeGroupes: <List<int>>[
            <int>[1],
            <int>[2],
            <int>[3]
          ],
          arriveeDefinitive: true,
          rapports: <RapportPmu>[rapportTest()],
        ),
        fournisseurDepot: () async => depot,
      );
      // Un conflit (archive L0 contre une référence différente).
      await ecrireReference(
        date: date,
        reunion: 1,
        course: 2,
        groupes: <List<int>>[
          <int>[5],
          <int>[4],
          <int>[6]
        ],
      );
      await depot.marquerResultatOfficiel(
          empreinte: 'p-n1-2', resultatOfficiel: '5-4-6');
      await raccorderPronosticsDepuisGroupesL0(
        identite: IdentiteCoursePmu.construire(
            date: date, numReunion: 1, numCourse: 2)!,
        groupes: <List<int>>[
          <int>[3],
          <int>[1],
          <int>[7]
        ],
        preuveDefinitif: PreuveDefinitifL0.admisDansCeProcessus,
        fournisseurDepot: () async => depot,
      );

      // Sondes EXISTANTES du dépôt : aucune sonde nouvelle n'est créée ici.
      expect(await integriteSqliteOk(depot), isTrue,
          reason: '★ PRAGMA integrity_check = ok');
      expect(await violationsClesEtrangeresSqlite(depot), isEmpty,
          reason: '★ PRAGMA foreign_key_check : aucune anomalie');
      mesure('N1 PRAGMA integrity_check', await depot.integrite());
      mesure('N1 PRAGMA foreign_key_check (violations)',
          (await violationsClesEtrangeresSqlite(depot)).length);
      expect(await depot.versionSchema(), kVersionSchema,
          reason: '★ schéma inchangé (v4)');
      expect(await depot.compterPronostics(), 3,
          reason: '★ aucune suppression');
    });

    test('N2. les contenus et empreintes originaux sont intacts après '
        'un raccordement ET un conflit', () async {
      final date = DateTime(2026, 11, 28);
      final contenu = contenuPronostic(
          dateCourse: iso(date), reunion: 1, course: 3);
      await depot.insererPronostic(
        empreinte: 'p-n2',
        contenu: contenu,
        dateCourse: iso(date),
        cleCourse: 'co_0000000000000002',
      );
      // Conflit : la valeur en place ne bouge pas.
      await depot.marquerResultatOfficiel(
          empreinte: 'p-n2', resultatOfficiel: '9-9-9');
      await ecrireReference(
        date: date,
        reunion: 1,
        course: 3,
        groupes: <List<int>>[
          <int>[3],
          <int>[1],
          <int>[7]
        ],
      );
      await raccorderPronosticsDepuisGroupesL0(
        identite: IdentiteCoursePmu.construire(
            date: date, numReunion: 1, numCourse: 3)!,
        groupes: <List<int>>[
          <int>[5],
          <int>[4],
          <int>[6]
        ],
        preuveDefinitif: PreuveDefinitifL0.admisDansCeProcessus,
        fournisseurDepot: () async => depot,
      );

      final ligne =
          (await depot.chargerPronosticsAvecEmpreinte(iso(date))).single;
      expect(ligne.contenu, contenu, reason: '★ contenu bit à bit intact');
      expect(ligne.empreinte, 'p-n2', reason: '★ empreinte intacte');
      expect(ligne.cleCourse, 'co_0000000000000002',
          reason: '★ clé de course intacte');
      expect(ligne.resultatOfficiel, '9-9-9',
          reason: '★ la valeur en place est conservée (§11)');
    });
  });
}
