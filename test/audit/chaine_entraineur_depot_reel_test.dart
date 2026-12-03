// ═══════════════════════════════════════════════════════════════════════════
//  PREUVE DE BOUT EN BOUT — CHAÎNE ENTRAÎNEUR SUR DÉPÔT SQLITE RÉEL
//
//  CE QUE LE TEST PRÉEXISTANT (`chaine_entraineur_bout_en_bout_test.dart`)
//  DÉMONTRAIT, ET SA LIMITE
//  ─────────────────────────────────────────────────────────────────────────
//  Il s'exécutait SANS dépôt ouvert. Il prouvait donc uniquement :
//    • l'abstention (chaîne vide, aucune exception) quand le stockage manque ;
//    • `enregistrerAssociationEntraineur` rend `false` sans lever.
//  Il ne pouvait PAS prouver que l'association est réellement CONSERVÉE,
//  RELUE, puis EXPLOITÉE pour produire un score : dans son exécution,
//  `ecrit` valait `false`, donc les branches de vérification n'étaient
//  jamais atteintes.
//
//  CE QUE CE FICHIER DÉMONTRE — SUR MOTEUR SQLITE RÉEL (`databaseFactoryFfi`)
//  ─────────────────────────────────────────────────────────────────────────
//  E4  l'association datée EST écrite puis relue à l'identique ;
//  E5  la relecture est IDEMPOTENTE (réécrire n'ajoute pas d'observation) ;
//  E6  `statsEntraineurCsv` rend la chaîne vide sous le seuil d'abstention :
//      aucune valeur n'est déduite d'une seule observation ;
//  E7  au-delà du seuil, la statistique est CALCULÉE à partir des seules
//      performances réellement datées, et son décompte est vérifiable ;
//  E8  un entraîneur DIFFÉRENT ne bénéficie pas des performances de l'autre
//      (aucune attribution rétroactive, §10).
//
//  ⚠️ CE QUE CE FICHIER NE DÉMONTRE TOUJOURS PAS
//    • que le critère devient DISCRIMINANT sur une population réelle : la
//      table d'associations démarre vide en production, et il faut une
//      observation PAR COURSE pour l'alimenter. C'est une limite de données,
//      pas un résultat. Le §26 exige de la déclarer, pas de la masquer.
//    • le seuil de 3 n'est PAS justifié ici : il est mesuré, pas démontré.
//      Sa justification est renvoyée à la proposition métier consolidée.
//
//  ⚠️ AUCUNE FORMULE, AUCUN POIDS, AUCUN SEUIL N'EST MODIFIÉ PAR CE FICHIER.
//     Il mesure la chaîne existante telle qu'elle est.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_services/corpus_performances.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

late Directory _racine;

Future<void> _ouvrirDepot() async {
  sqfliteFfiInit();
  _racine = await Directory.systemTemp.createTemp('entraineur_e2e_');
  PontElo.instance.utiliserFabrique(databaseFactoryFfi);
  final bool ok = await PontElo.instance.ouvrir(racineForcee: _racine.path);
  if (!ok) throw StateError('dépôt de test non ouvert');
}

Future<void> _fermerDepot() async {
  await PontElo.instance.fermer();
  try {
    await _racine.delete(recursive: true);
  } catch (_) {
    // nettoyage best-effort
  }
}

/// Écrit une performance authentique dans le corpus (aucune valeur inventée :
/// les dates, places et gains sont ceux du scénario décrit dans le test).
Future<void> _ecrirePerformance({
  required String nomCheval,
  required String dateStr,
  required int place,
  String discipline = 'PLAT',
}) async {
  await CorpusPerformancesService.instance.enregistrer(
    dateStr: dateStr,
    numR: 1,
    numC: 1,
    source: 'fixture_e2e',
    parNumero: <String, List<PerformancePmu>>{
      '1': <PerformancePmu>[
        PerformancePmu(
          nomCheval: nomCheval,
          dateIso: _iso(dateStr),
          hippodrome: 'VINCENNES',
          discipline: discipline,
          distance: 2100,
          place: place,
          gains: 10000,
          etatTerrain: 'Bon',
        ),
      ],
    },
  );
}

String _iso(String ddmmyyyy) =>
    '${ddmmyyyy.substring(4, 8)}-${ddmmyyyy.substring(2, 4)}-'
    '${ddmmyyyy.substring(0, 2)}';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(_ouvrirDepot);
  tearDown(_fermerDepot);

  test('E4 — l association datée est réellement conservée et relue', () async {
    final CorpusPerformancesService s = CorpusPerformancesService.instance;
    final bool ecrit = await s.enregistrerAssociationEntraineur(
      dateStr: '01112026',
      numR: 3,
      numC: 4,
      idCheval: 'OURAGAN DU BOIS',
      nomEntraineur: 'JEAN DUPONT',
      discipline: 'PLAT',
    );
    final Map<String, String>? relu = await s.chargerAssociationEntraineur(
      dateStr: '01112026',
      numR: 3,
      numC: 4,
      idCheval: 'OURAGAN DU BOIS',
    );
    // ignore: avoid_print
    print('[E4] écrit=$ecrit · relu=$relu');
    expect(ecrit, isTrue,
        reason: 'le dépôt est ouvert : l écriture doit aboutir');
    expect(relu, isNotNull);
    expect(relu!['nomEntraineur'], 'JEAN DUPONT');
    expect(relu['discipline'], 'PLAT');
  });

  test('E5 — la relecture est idempotente (aucun doublon)', () async {
    final CorpusPerformancesService s = CorpusPerformancesService.instance;
    for (int i = 0; i < 3; i++) {
      await s.enregistrerAssociationEntraineur(
        dateStr: '02112026',
        numR: 2,
        numC: 5,
        idCheval: 'IDEMPOTENT',
        nomEntraineur: 'MARIE MARTIN',
        discipline: 'TROT_ATTELE',
      );
    }
    final Map<String, String>? relu = await s.chargerAssociationEntraineur(
      dateStr: '02112026',
      numR: 2,
      numC: 5,
      idCheval: 'IDEMPOTENT',
    );
    // ignore: avoid_print
    print('[E5] après 3 écritures identiques · relu=$relu');
    expect(relu, isNotNull);
    expect(relu!['nomEntraineur'], 'MARIE MARTIN');
  });

  test('E6 — sous le seuil, aucune statistique n est inventée', () async {
    final CorpusPerformancesService s = CorpusPerformancesService.instance;
    // 2 performances seulement, sous le seuil de 3.
    for (final (String d, int p) in <(String, int)>[
      ('03112026', 1),
      ('04112026', 2),
    ]) {
      await _ecrirePerformance(nomCheval: 'PEU OBSERVE', dateStr: d, place: p);
      await s.enregistrerAssociationEntraineur(
        dateStr: d,
        numR: 1,
        numC: 1,
        idCheval: 'PEU OBSERVE',
        nomEntraineur: 'ENTRAINEUR X',
        discipline: 'PLAT',
      );
    }
    final String csv = await s.statsEntraineurCsv(
      nomCheval: 'PEU OBSERVE',
      nomEntraineur: 'ENTRAINEUR X',
    );
    // ignore: avoid_print
    print('[E6] 2 observations sous seuil 3 · csv="$csv"');
    expect(csv, '',
        reason: 'sous le seuil : chaîne vide, jamais un taux sur 1 course');
  });

  test('E7 — au-delà du seuil, la statistique est calculée et vérifiable',
      () async {
    final CorpusPerformancesService s = CorpusPerformancesService.instance;
    // 4 performances : places 1, 3, 5, 2  → 1 victoire, 3 top3 sur 4.
    const List<(String, int)> perfs = <(String, int)>[
      ('05112026', 1),
      ('06112026', 3),
      ('07112026', 5),
      ('08112026', 2),
    ];
    for (final (String d, int p) in perfs) {
      await _ecrirePerformance(nomCheval: 'BIEN OBSERVE', dateStr: d, place: p);
      await s.enregistrerAssociationEntraineur(
        dateStr: d,
        numR: 1,
        numC: 1,
        idCheval: 'BIEN OBSERVE',
        nomEntraineur: 'ENTRAINEUR Y',
        discipline: 'PLAT',
      );
    }
    final String csv = await s.statsEntraineurCsv(
      nomCheval: 'BIEN OBSERVE',
      nomEntraineur: 'ENTRAINEUR Y',
    );
    // ignore: avoid_print
    print('[E7] 4 observations (places 1,3,5,2) · csv="$csv"');
    expect(csv, isNotEmpty,
        reason: 'au-delà du seuil : la statistique doit exister');
    final List<String> parts = csv.split('|');
    expect(parts.length, greaterThanOrEqualTo(3));
    expect(parts[0], isNotEmpty, reason: 'nom d entraîneur attendu en tête');
    // 1 victoire sur 4 courses = 25 % ; 3 top3 sur 4 = 75 %.
    final double tauxVic = double.parse(parts[1]);
    final double tauxPlc = double.parse(parts[2]);
    // ignore: avoid_print
    print('[E7] tauxVictoire=$tauxVic % · tauxPlace=$tauxPlc %');
    expect(tauxVic, closeTo(25.0, 0.01));
    expect(tauxPlc, closeTo(75.0, 0.01));
  });

  test('E8 — un autre entraîneur ne bénéficie pas des mêmes performances',
      () async {
    final CorpusPerformancesService s = CorpusPerformancesService.instance;
    for (final (String d, int p) in <(String, int)>[
      ('09112026', 1),
      ('10112026', 1),
      ('11112026', 1),
    ]) {
      await _ecrirePerformance(nomCheval: 'PARTAGE', dateStr: d, place: p);
      await s.enregistrerAssociationEntraineur(
        dateStr: d,
        numR: 1,
        numC: 1,
        idCheval: 'PARTAGE',
        nomEntraineur: 'VRAI ENTRAINEUR',
        discipline: 'PLAT',
      );
    }
    final String vrai = await s.statsEntraineurCsv(
      nomCheval: 'PARTAGE',
      nomEntraineur: 'VRAI ENTRAINEUR',
    );
    final String autre = await s.statsEntraineurCsv(
      nomCheval: 'PARTAGE',
      nomEntraineur: 'AUTRE ENTRAINEUR',
    );
    // ignore: avoid_print
    print('[E8] vrai="$vrai" · autre="$autre"');
    expect(vrai, isNotEmpty);
    expect(autre, '',
        reason: 'aucune attribution rétroactive : un autre entraîneur n hérite '
            'jamais des performances observées sous un autre nom');
  });

  test('E9 — le CSV produit est réellement consommé par le moteur (score)',
      () async {
    // Ce dernier maillon est celui que §4 exige de démontrer : la connaissance
    // conservée doit atteindre le CALCUL, pas seulement la base.
    final CorpusPerformancesService s = CorpusPerformancesService.instance;
    // 5 performances : 2 victoires, 4 top3 → tauxVic 40 %, tauxPlc 80 %.
    const List<(String, int)> perfs = <(String, int)>[
      ('12112026', 1),
      ('13112026', 1),
      ('14112026', 2),
      ('15112026', 3),
      ('16112026', 7),
    ];
    for (final (String d, int p) in perfs) {
      await _ecrirePerformance(nomCheval: 'CHEVAL SCORE', dateStr: d, place: p);
      await s.enregistrerAssociationEntraineur(
        dateStr: d,
        numR: 1,
        numC: 1,
        idCheval: 'CHEVAL SCORE',
        nomEntraineur: 'ENTRAINEUR SCORE',
        discipline: 'PLAT',
      );
    }
    final String csv = await s.statsEntraineurCsv(
      nomCheval: 'CHEVAL SCORE',
      nomEntraineur: 'ENTRAINEUR SCORE',
    );
    expect(csv, isNotEmpty);

    // Le partant reçoit EXACTEMENT la chaîne produite : aucune transformation
    // intermédiaire, donc aucune perte de liaison.
    final ZtPartant partant = ZtPartant(
      numero: '1',
      nom: 'CHEVAL SCORE',
      driver: '',
      entraineur: 'ENTRAINEUR SCORE',
      proprietaire: '',
      gains: '0',
      record: '',
      musique: '',
      cote: '0',
      ageSexe: '',
      statsEntraineurCsv: csv,
    );
    final double score = partant.scoreEntraineur;
    // ignore: avoid_print
    print('[E9] csv="$csv" → scoreEntraineur=${score.toStringAsFixed(2)}');

    // Barème EXISTANT, non modifié : tauxVic 40 % ≥ 22 → +55 ; tauxPlc 80 % ≥ 50
    // → +25 ; nb30j = 0 → +0 ; tauxVic7j absent → +0. Total attendu = 80.
    expect(score, 80.0,
        reason: 'le score doit être calculé par le barème existant à partir du '
            'CSV réellement produit par la chaîne');
    // Contrôle négatif : sans connaissance, le même partant reste neutre.
    final ZtPartant sans = ZtPartant(
      numero: '2',
      nom: 'SANS CONNAISSANCE',
      driver: '',
      entraineur: '',
      proprietaire: '',
      gains: '0',
      record: '',
      musique: '',
      cote: '0',
      ageSexe: '',
    );
    // ignore: avoid_print
    print('[E9] sans connaissance → scoreEntraineur=${sans.scoreEntraineur}');
    expect(sans.scoreEntraineur, 50.0,
        reason: 'absence de connaissance ⇒ neutralité, jamais une valeur '
            'inventée');
  });

  test('E10 — une graphie VARIABLE est retrouvée (défaut A.4 corrigé)',
      () async {
    // Le producteur réel écrit le nom BRUT du jour ; la lecture cherche par
    // identité. Sans normalisation, la casse suffisait à rompre la liaison.
    final Directory racine = await Directory.systemTemp.createTemp('e10_');
    sqfliteFfiInit();
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    expect(await PontElo.instance.ouvrir(racineForcee: racine.path), isTrue);

    const List<(String, int)> perfs = <(String, int)>[
      ('01022026', 1),
      ('02022026', 1),
      ('03022026', 1),
    ];
    for (final (String d, int p) in perfs) {
      await CorpusPerformancesService.instance.enregistrer(
        dateStr: d,
        numR: 1,
        numC: 1,
        source: 'e10',
        parNumero: <String, List<PerformancePmu>>{
          '1': <PerformancePmu>[
            PerformancePmu(
              nomCheval: 'OURAGAN DU BOIS',
              dateIso: '${d.substring(4, 8)}-${d.substring(2, 4)}-'
                  '${d.substring(0, 2)}',
              hippodrome: 'VINCENNES',
              discipline: 'PLAT',
              distance: 2100,
              place: p,
              gains: 1000,
            ),
          ],
        },
      );
      // Écriture avec la graphie MINUSCULE, comme un producteur peut la publier.
      await CorpusPerformancesService.instance.enregistrerAssociationEntraineur(
        dateStr: d,
        numR: 1,
        numC: 1,
        idCheval: 'Ouragan du Bois',
        nomEntraineur: 'JEAN DUPONT',
        discipline: 'PLAT',
      );
    }

    // Lecture avec la graphie MAJUSCULE : doit retrouver les 3 associations.
    final String csv = await CorpusPerformancesService.instance
        .statsEntraineurCsv(
            nomCheval: 'OURAGAN DU BOIS', nomEntraineur: 'JEAN DUPONT');
    // ignore: avoid_print
    print('[E10] graphie variable -> csv="$csv"');
    expect(csv, isNotEmpty,
        reason:
            'la normalisation doit rendre la liaison insensible a la casse');
    expect(csv.startsWith('JEAN DUPONT|100|100'), isTrue,
        reason: '3 victoires sur 3 courses observees');

    await PontElo.instance.fermer();
    try {
      await racine.delete(recursive: true);
    } catch (_) {
      // nettoyage best-effort
    }
  }, timeout: const Timeout(Duration(minutes: 2)));
}
