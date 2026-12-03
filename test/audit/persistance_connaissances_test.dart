// ═══════════════════════════════════════════════════════════════════════════
//  PREUVE DE PERSISTANCE — FERMETURE, RÉOUVERTURE, SAUVEGARDE, RESTAURATION
//
//  Exigence §4 : « Vérifie également la persistance après fermeture,
//  redémarrage, sauvegarde et restauration. »
//
//  Ce que ce fichier démontre, sur moteur SQLite RÉEL :
//    P1 la connaissance survit à la FERMETURE puis RÉOUVERTURE du dépôt
//       (équivalent d'un redémarrage : la RAM est perdue, le disque reste) ;
//    P2 la connaissance survit à une SAUVEGARDE puis RESTAURATION dans un
//       dépôt NEUF, avec la même statistique recalculée ;
//    P3 aucune duplication : restaurer deux fois ne crée pas de doublon
//       (l'empreinte de contenu protège l'idempotence) ;
//    P4 la colonne `id_cheval` est bien transportée par la sauvegarde —
//       c'est elle qui porte la liaison vers le cheval.
//
//  ⚠️ AUCUNE FORMULE, AUCUN POIDS, AUCUN SEUIL N'EST MODIFIÉ.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_services/corpus_performances.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<void> _semer() async {
  const String cheval = 'PERSISTANT';
  const String entraineur = 'ENTRAINEUR P';
  const List<(String, int)> perfs = <(String, int)>[
    ('01122026', 1),
    ('02122026', 3),
    ('03122026', 5),
    ('04122026', 2),
  ];
  for (final (String d, int p) in perfs) {
    await CorpusPerformancesService.instance.enregistrer(
      dateStr: d,
      numR: 1,
      numC: 1,
      source: 'persistance',
      parNumero: <String, List<PerformancePmu>>{
        '1': <PerformancePmu>[
          PerformancePmu(
            nomCheval: cheval,
            dateIso: '${d.substring(4, 8)}-${d.substring(2, 4)}-'
                '${d.substring(0, 2)}',
            hippodrome: 'VINCENNES',
            discipline: 'PLAT',
            distance: 2100,
            place: p,
            gains: 10000,
          ),
        ],
      },
    );
    await CorpusPerformancesService.instance.enregistrerAssociationEntraineur(
      dateStr: d,
      numR: 1,
      numC: 1,
      idCheval: cheval,
      nomEntraineur: entraineur,
      discipline: 'PLAT',
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('P1..P4 — persistance complète de la connaissance', () async {
    sqfliteFfiInit();
    final Directory racineA =
        await Directory.systemTemp.createTemp('persist_A_');
    final Directory racineB =
        await Directory.systemTemp.createTemp('persist_B_');

    // ── 1. Semailles dans le dépôt A ────────────────────────────────────
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    expect(await PontElo.instance.ouvrir(racineForcee: racineA.path), isTrue);
    await _semer();
    final String csvAvant = await CorpusPerformancesService.instance
        .statsEntraineurCsv(
            nomCheval: 'PERSISTANT', nomEntraineur: 'ENTRAINEUR P');
    final DepotSqlite depotA0 = PontElo.instance.depotPourSauvegarde!;
    final int perfsAvant = await depotA0.compterPerformances();
    // ignore: avoid_print
    print('[P1] avant fermeture : perf=$perfsAvant · csv="$csvAvant"');
    expect(csvAvant, isNotEmpty);

    // ── 2. FERMETURE (RAM perdue) puis RÉOUVERTURE du même dépôt ────────
    await PontElo.instance.fermer();
    expect(await PontElo.instance.ouvrir(racineForcee: racineA.path), isTrue);
    final int perfsApres = await CorpusPerformancesService.instance.compter();
    final String csvApres = await CorpusPerformancesService.instance
        .statsEntraineurCsv(
            nomCheval: 'PERSISTANT', nomEntraineur: 'ENTRAINEUR P');
    // ignore: avoid_print
    print('[P1] après réouverture : perf=$perfsApres · csv="$csvApres"');
    expect(perfsApres, perfsAvant,
        reason: 'aucune perte ni duplication après fermeture');
    expect(csvApres, csvAvant,
        reason: 'la statistique doit être identique après redémarrage');

    // ── 3. Colonne id_cheval réellement porteuse de la liaison ──────────
    final DepotSqlite depotA = PontElo.instance.depotPourSauvegarde!;
    final List<String> obs = await depotA.chargerObservationsParCheval(
      type: 'association_entraineur',
      idCheval: 'PERSISTANT',
    );
    // ignore: avoid_print
    print('[P4] observations retrouvées par id_cheval = ${obs.length}');
    expect(obs.length, 4,
        reason: 'les 4 associations datées doivent être rattachées au cheval');

    // ── 4. SAUVEGARDE (instantané) puis RESTAURATION dans un dépôt NEUF ─
    final String cheminInstantane = '${racineA.path}/instantane.db';
    final Map<String, int> inventaire =
        await depotA.instantaneVers(cheminInstantane);
    // ignore: avoid_print
    print('[P2] instantané écrit : ${File(cheminInstantane).existsSync()} · '
        'tables=${inventaire.length} · observations=${inventaire['observations']} '
        '· performances=${inventaire['performances']}');

    await PontElo.instance.fermer();
    expect(await PontElo.instance.ouvrir(racineForcee: racineB.path), isTrue);
    final DepotSqlite depotB = PontElo.instance.depotPourSauvegarde!;
    final int perfsNeufAvant = await depotB.compterPerformances();
    await depotB.restaurerDepuisInstantane(cheminInstantane);
    final int perfsNeufApres = await depotB.compterPerformances();
    // ignore: avoid_print
    print('[P2] dépôt neuf : avant restauration=$perfsNeufAvant · '
        'après=$perfsNeufApres');
    expect(perfsNeufAvant, 0);
    expect(perfsNeufApres, perfsAvant);

    final String csvRestaure = await CorpusPerformancesService.instance
        .statsEntraineurCsv(
            nomCheval: 'PERSISTANT', nomEntraineur: 'ENTRAINEUR P');
    // ignore: avoid_print
    print('[P2] après restauration : csv="$csvRestaure"');
    expect(csvRestaure, csvAvant,
        reason:
            'la connaissance restaurée doit reproduire la même statistique');

    // ── 5. Idempotence : restaurer DEUX fois ne duplique rien ───────────
    await depotB.restaurerDepuisInstantane(cheminInstantane);
    final int perfsApresDouble = await depotB.compterPerformances();
    // ignore: avoid_print
    print('[P3] après double restauration : perf=$perfsApresDouble');
    expect(perfsApresDouble, perfsAvant,
        reason: 'restaurer deux fois ne doit créer aucun doublon');

    await PontElo.instance.fermer();
    for (final Directory d in <Directory>[racineA, racineB]) {
      try {
        await d.delete(recursive: true);
      } catch (_) {
        // nettoyage best-effort
      }
    }
  }, timeout: const Timeout(Duration(minutes: 5)));
}
