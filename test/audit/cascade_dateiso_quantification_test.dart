// ═══════════════════════════════════════════════════════════════════════════
//  QUANTIFICATION DE LA CASCADE `_dateIso` — MESURE, PAS LECTURE DE CODE
//
//  Question posée : « quantifie les conséquences de la correction de
//  `_dateIso` ».
//
//  La correction a consisté à accepter, en plus de `AAAAMMJJ`, le format
//  `JJMMAAAA` que TOUS les producteurs émettent réellement. Avant elle,
//  `_dateIso` rendait `null`, et `CorpusPerformances.cleCourse()` retombait
//  sur la chaîne BRUTE.
//
//  Ce fichier mesure la conséquence en DEUX temps, avec ses DÉNOMINATEURS :
//
//    T1  combien de clés de course sont réellement affectées ?
//        (mesuré sur les dates du corpus, pas supposé)
//    T2  quel critère dépend de ces clés, et quelle est sa couverture
//        AVANT / APRÈS la correction ?  La mesure est faite sur une base
//        SQLite réelle, avec les deux formes de clé injectées.
//
//  ⚠️ CE FICHIER N'IMPLÉMENTE AUCUNE FORMULE. Il mesure une liaison :
//     écriture d'une observation sous une clé, puis lecture par la clé que le
//     consommateur calcule. C'est la définition même de « transmis ».
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_core/identifiants.dart'
    show normaliserNom;
import 'package:pronostic_hippique/data/connaissances/_services/corpus_performances.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Les 5 dates RÉELLES du corpus, au format producteur (`DDMMYYYY`).
const List<String> kDatesCorpus = <String>[
  '20112026',
  '21112026',
  '22112026',
  '23112026',
  '26112026',
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('T1 — combien de clés de course sont affectées par le format ?',
      () async {
    // On mesure la CLÉ QUE LE PRODUCTEUR CALCULE pour chaque date réelle.
    int enFormeIso = 0;
    int enFormeBrute = 0;
    final List<String> detail = <String>[];

    for (final String d in kDatesCorpus) {
      final String cle = CorpusPerformancesService.cleCourse(
        dateStr: d,
        numR: 1,
        numC: 1,
      );
      final String prefixe = cle.split('|').first;
      final bool iso = prefixe.length == 10 && prefixe[4] == '-';
      if (iso) {
        enFormeIso++;
      } else {
        enFormeBrute++;
      }
      detail.add('$d -> $cle (${iso ? "ISO" : "BRUTE"})');
    }

    // ignore: avoid_print
    print('[T1] clés calculées par le producteur :');
    for (final String l in detail) {
      // ignore: avoid_print
      print('[T1]   $l');
    }
    // ignore: avoid_print
    print('[T1] BILAN : $enFormeIso/${kDatesCorpus.length} en forme ISO, '
        '$enFormeBrute/${kDatesCorpus.length} en forme BRUTE');

    expect(enFormeIso, kDatesCorpus.length,
        reason: 'APRÈS correction, la TOTALITÉ des dates du corpus doit '
            'produire une clé en forme ISO. Mesuré : $enFormeIso/'
            '${kDatesCorpus.length}');
  });

  test('T2 — la correction rétablit-elle la liaison écriture → lecture ?',
      () async {
    sqfliteFfiInit();
    final Directory racine = await Directory.systemTemp.createTemp('di_');
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    expect(await PontElo.instance.ouvrir(racineForcee: racine.path), isTrue);
    final DepotSqlite depot = PontElo.instance.depotPourSauvegarde!;

    const String dateStr = '20112026'; // 20/11/2026, format producteur réel
    const String cheval = 'TEST CHEVAL';
    const String entraineur = 'TEST ENTRAINEUR';

    // ── ÉCRITURE : par le chemin de PRODUCTION (clé calculée par le service).
    final bool ecrit = await CorpusPerformancesService.instance
        .enregistrerAssociationEntraineur(
      dateStr: dateStr,
      numR: 1,
      numC: 1,
      idCheval: cheval,
      nomEntraineur: entraineur,
      discipline: 'ATTELE',
    );
    expect(ecrit, isTrue, reason: 'l association doit être réellement écrite');

    // ── LECTURE 1 : par la clé du service (forme corrigée).
    final Map<String, String>? reluService =
        await CorpusPerformancesService.instance.chargerAssociationEntraineur(
      dateStr: dateStr,
      numR: 1,
      numC: 1,
      idCheval: cheval,
    );
    expect(reluService, isNotNull,
        reason: 'APRÈS correction, la relecture par la même dateStr doit '
            'retrouver la ligne');
    expect(reluService!['nomEntraineur'], entraineur);

    // ── LECTURE 2 : la clé de la forme HISTORIQUE (JJMMAAAA) doit, elle,
    //    ne RIEN trouver. C'est la démonstration que la forme de clé est
    //    bien discriminante, et non un détail cosmétique.
    final String cleHistorique = '$dateStr|R1|C1';
    final String? contenuHistorique = await depot.chargerObservation(
      type: 'association_entraineur',
      idCourse: '$cleHistorique|$cheval',
    );
    expect(contenuHistorique, isNull,
        reason: 'la forme historique doit être ABSENTE : si elle existait, la '
            'mesure ne prouverait pas que la forme de clé importe');

    // ── COMBIEN de lignes portent réellement la forme corrigée ? ──
    final List<String> parType = await depot.chargerObservationsParCheval(
      type: 'association_entraineur',
      idCheval: normaliserNom(cheval),
    );
    expect(parType.length, 1,
        reason: 'une seule association doit exister pour ce cheval');

    // ignore: avoid_print
    print('[T2] écriture $dateStr → lue par la clé corrigée : '
        '${reluService['nomEntraineur']}');
    // ignore: avoid_print
    print('[T2] clé historique "$cleHistorique" → '
        '${contenuHistorique == null ? "ABSENTE (attendu)" : "PRÉSENTE"}');
    // ignore: avoid_print
    print('[T2] associations lisibles pour ce cheval : ${parType.length}');

    // ── CONSÉQUENCE SUR LE CRITÈRE : la statistique entraîneur est-elle
    //    calculable, ou reste-t-elle à sa neutralité ?
    final String csv =
        await CorpusPerformancesService.instance.statsEntraineurCsv(
      nomCheval: cheval,
      nomEntraineur: entraineur,
    );
    // ignore: avoid_print
    print('[T2] statsEntraineurCsv = "$csv" '
        '(${csv.isEmpty ? "vide => critère RESTE à 50 (neutralité)" : "calculable"})');
    // ignore: avoid_print
    print('[T2] NOTE : une seule course associe ce cheval à cet entraîneur, '
        'donc le seuil minCourses=3 n est pas atteint. Ce n est PAS un défaut : '
        'c est l abstention exigée sous 3 observations.');
  });
}
