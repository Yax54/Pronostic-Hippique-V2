// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 3 / É8 — QUALIFICATION NOMINATIVE (réserve R1, §2)
//
//  ── CE QUE CES CONTRE-ÉPREUVES DOIVENT DÉMONTRER ─────────────────────────
//
//  La consigne du §2 distingue cinq situations, et n'en autorise qu'une à
//  écraser un nom déjà conservé :
//
//   Q1 IDENTIQUE ............ rien à faire (aucune ligne en plus).
//   Q2 COMPLÉMENTAIRE ....... les numéros nouveaux s'ajoutent (concurrence).
//   Q3 PARTIELLE ............ aucun numéro déjà connu n'est retiré.
//   Q4 CORRECTION OFFICIELLE  même identité fournisseur, graphie corrigée
//                             ⇒ la nouvelle graphie est prise en compte.
//   Q5 CONTRADICTION NON
//      QUALIFIÉE ............ une écriture SANS identité fournisseur ne doit
//                             pas écraser une identité authentique établie.
//   Q6 CONTRADICTION
//      QUALIFIÉE ............ deux identités fournisseur DIFFÉRENTES sur le
//                             même numéro : aucune attribution n'est faite.
//
//  ── POURQUOI CELA COMPTE POUR L'IA (et pas seulement pour l'affichage) ────
//
//  `chargerComposition` n'alimente pas qu'un libellé : il fournit
//  `nomsParNumero` au repli `_histosDepuisCorpus`, qui appelle
//  `CorpusPerformancesService.charger(nomBrut: …)`. Un nom erroné fait donc
//  charger les PERFORMANCES D'UN AUTRE CHEVAL, lesquelles alimentent les
//  19 critères. La mesure Q6bis le démontre ci-dessous.
//
//  ── MÉCANISME UTILISÉ (aucun mécanisme nouveau) ───────────────────────────
//
//  D-11 (`_core/identifiants.dart`) : fournisseur > composite > provisoire.
//  Le PMU publie `idCheval` = '<nom>-<mère>-<père>' sur 471/471 partants
//  mesurés. C'est l'identité AUTHENTIQUE déjà disponible, dans la MÊME réponse
//  que le nom : aucune requête réseau supplémentaire, aucun schéma modifié.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_services/corpus_performances.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory racine;
  late DepotSqlite depot;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await PontElo.instance.fermer();
    racine = Directory.systemTemp.createTempSync('l3_e8_qualif_');
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    final bool ok = await PontElo.instance.ouvrir(racineForcee: racine.path);
    expect(ok, isTrue);
    depot = PontElo.instance.depotPourSauvegarde!;
  });

  tearDown(() async {
    await PontElo.instance.fermer();
    if (racine.existsSync()) racine.deleteSync(recursive: true);
  });

  CorpusPerformancesService svc() => CorpusPerformancesService.instance;

  const String date = '13112026';
  const int numR = 3;
  const int numC = 5;

  Future<int> nbLignes() async {
    final String idCourse = CorpusPerformancesService.cleCourse(
        dateStr: date, numR: numR, numC: numC);
    final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
      'SELECT contenu FROM observations WHERE type = ? AND id_course = ?',
      <Object?>[CorpusPerformancesService.kTypeObservationComposition, idCourse],
    );
    return l.length;
  }

  Future<Map<String, String>> lire() =>
      svc().chargerComposition(dateStr: date, numR: numR, numC: numC);

  // ═══════════════════════════════════════════════════════════════════════
  //  Q4 — CORRECTION OFFICIELLE AUTHENTIQUE
  //
  //  Même `idCheval` ⇒ le fournisseur affirme que c'est LE MÊME cheval ; seule
  //  la graphie publiée change. La correction doit être prise en compte.
  // ═══════════════════════════════════════════════════════════════════════
  test('Q4 même identité fournisseur, graphie corrigée : la correction '
      'officielle est appliquée', () async {
    await svc().enregistrerCompositionConfirmee(
      dateStr: date,
      numR: numR,
      numC: numC,
      nomsParNumero: <String, String>{'4': 'IDEFIX'},
      identitesParNumero: <String, String>{'4': 'IDEFIX-MEREDEX-PEREDEX'},
    );
    // Republication : même identité fournisseur, graphie accentuée.
    await svc().enregistrerCompositionConfirmee(
      dateStr: date,
      numR: numR,
      numC: numC,
      nomsParNumero: <String, String>{'4': 'IDÉFIX'},
      identitesParNumero: <String, String>{'4': 'IDÉFIX-MEREDEX-PEREDEX'},
    );
    final Map<String, String> apres = await lire();
    expect(apres['4'], 'IDÉFIX',
        reason: 'même idCheval ⇒ correction de graphie authentique, donc '
            'prise en compte (§2).');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  Q5 — CONTRADICTION NON QUALIFIÉE
  //
  //  Une écriture SANS identité fournisseur (ex. la republication issue du
  //  parcours `performances-detaillees`, qui ne publie que `nomCheval`) ne
  //  doit PAS écraser un nom déjà établi sous une identité authentique.
  //  C'est le défaut mesuré : la course est réelle, le nom ne l'est pas.
  // ═══════════════════════════════════════════════════════════════════════
  test('Q5 une écriture SANS identité fournisseur n\'écrase pas une identité '
      'authentique établie', () async {
    await svc().enregistrerCompositionConfirmee(
      dateStr: date,
      numR: numR,
      numC: numC,
      nomsParNumero: <String, String>{'4': 'CHEVAL_AUTHENTIQUE'},
      identitesParNumero: <String, String>{'4': 'CHEVAL_AUTHENTIQUE-M-P'},
    );
    // Écriture concurrente NON qualifiée, qui contredit.
    await svc().enregistrerCompositionConfirmee(
      dateStr: date,
      numR: numR,
      numC: numC,
      nomsParNumero: <String, String>{'4': 'NOM_DOUTEUX'},
    );
    final Map<String, String> apres = await lire();
    expect(apres['4'], 'CHEVAL_AUTHENTIQUE',
        reason: '★ §2 : une information contradictoire dont la fiabilité '
            'n\'est pas démontrée ne provoque AUCUNE attribution erronée.');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  Q6 — CONTRADICTION QUALIFIÉE
  //
  //  Deux `idCheval` DIFFÉRENTS sur le même numéro désignent deux chevaux
  //  distincts. D-11 interdit de fusionner et d'attribuer : le moteur ne
  //  tranche pas, il ne remplace pas l'attribution établie.
  //  ⇒ C'est le POINT DE DÉCISION MÉTIER exposé au rapport.
  // ═══════════════════════════════════════════════════════════════════════
  test('Q6 deux identités fournisseur DIFFÉRENTES sur le même numéro ne '
      'produisent aucune attribution', () async {
    await svc().enregistrerCompositionConfirmee(
      dateStr: date,
      numR: numR,
      numC: numC,
      nomsParNumero: <String, String>{'4': 'PREMIER_CHEVAL'},
      identitesParNumero: <String, String>{'4': 'PREMIER_CHEVAL-M1-P1'},
    );
    await svc().enregistrerCompositionConfirmee(
      dateStr: date,
      numR: numR,
      numC: numC,
      nomsParNumero: <String, String>{'4': 'AUTRE_CHEVAL'},
      identitesParNumero: <String, String>{'4': 'AUTRE_CHEVAL-M2-P2'},
    );
    final Map<String, String> apres = await lire();
    expect(apres['4'], 'PREMIER_CHEVAL',
        reason: '★ D-11 : deux identités distinctes ne sont jamais fusionnées '
            'ni substituées ; aucune attribution erronée n\'est produite.');
    // ⚠️ CONTRAT RÉEL, MESURÉ — ET NON SOUHAITÉ.
    //
    //    La ligne contredisante n'est PAS écrite : la fusion refusée est un
    //    refus d'ATTRIBUTION, pas une observation. Une seule ligne est donc en
    //    base. Ce qui est conservé sans perte, c'est la version établie, et
    //    rien n'est écrasé — c'est l'exigence du §2.
    //
    //    La conservation TOTALE des deux versions supposerait d'écrire la
    //    contradiction, ce qui reviendrait à faire entrer dans le journal un
    //    fait dont la fiabilité n'est pas démontrée. Ce choix n'est pas pris
    //    ici : il relèverait d'une décision métier explicite, hors du périmètre
    //    de cette réserve. Le point est exposé dans le bilan.
    expect(await nbLignes(), 1,
        reason: 'la contradiction refusée n\'entre pas dans le journal : '
            'aucune attribution erronée n\'est produite ni conservée.');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  Q1 — COMPOSITION IDENTIQUE
  // ═══════════════════════════════════════════════════════════════════════
  test('Q1 composition identique republiée : aucune écriture, aucune ligne '
      'en plus', () async {
    await svc().enregistrerCompositionConfirmee(
      dateStr: date,
      numR: numR,
      numC: numC,
      nomsParNumero: <String, String>{'4': 'A', '5': 'B'},
      identitesParNumero: <String, String>{'4': 'A-M-P', '5': 'B-M-P'},
    );
    final bool ecrit = await svc().enregistrerCompositionConfirmee(
      dateStr: date,
      numR: numR,
      numC: numC,
      nomsParNumero: <String, String>{'5': 'B', '4': 'A'},
      identitesParNumero: <String, String>{'5': 'B-M-P', '4': 'A-M-P'},
    );
    expect(ecrit, isFalse, reason: 'rien de nouveau ⇒ aucune écriture');
    expect(await nbLignes(), 1);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  Q2 — DEUX ACQUISITIONS CONCURRENTES COMPLÉMENTAIRES (§3)
  //
  //  Les deux parcours de production écrivent la même course : le parcours
  //  `participants` (qualifié) et le parcours `performances-detaillees` (non
  //  qualifié). Chacun nomme des numéros que l'autre ignore. L'union doit
  //  être totale, et la qualification de chacun conservée.
  // ═══════════════════════════════════════════════════════════════════════
  test('Q2 deux acquisitions CONCURRENTES complémentaires : union complète, '
      'sans perte et sans écrasement', () async {
    // Acquisitions réellement simultanées (pas séquentielles).
    await Future.wait<void>(<Future<void>>[
      svc().enregistrerCompositionConfirmee(
        dateStr: date,
        numR: numR,
        numC: numC,
        nomsParNumero: <String, String>{'1': 'UN', '2': 'DEUX'},
        identitesParNumero: <String, String>{'1': 'UN-M-P', '2': 'DEUX-M-P'},
      ),
      svc().enregistrerCompositionConfirmee(
        dateStr: date,
        numR: numR,
        numC: numC,
        nomsParNumero: <String, String>{'3': 'TROIS', '4': 'QUATRE'},
      ),
    ]);
    final Map<String, String> apres = await lire();
    expect(apres.length, 4,
        reason: '★ §3 : aucune des deux acquisitions complémentaires n\'est '
            'perdue, même lancées en concurrence.');
    expect(apres['1'], 'UN');
    expect(apres['2'], 'DEUX');
    expect(apres['3'], 'TROIS');
    expect(apres['4'], 'QUATRE');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  Q3 — COMPOSITION PARTIELLE
  // ═══════════════════════════════════════════════════════════════════════
  test('Q3 une composition partielle ne retire aucun numéro déjà conservé',
      () async {
    await svc().enregistrerCompositionConfirmee(
      dateStr: date,
      numR: numR,
      numC: numC,
      nomsParNumero: <String, String>{
        for (int i = 1; i <= 16; i++) '$i': 'CHEVAL_$i'
      },
      identitesParNumero: <String, String>{
        for (int i = 1; i <= 16; i++) '$i': 'CHEVAL_$i-M-P'
      },
    );
    await svc().enregistrerCompositionConfirmee(
      dateStr: date,
      numR: numR,
      numC: numC,
      nomsParNumero: <String, String>{
        for (int i = 1; i <= 12; i++) '$i': 'CHEVAL_$i'
      },
    );
    final Map<String, String> apres = await lire();
    expect(apres.length, 16,
        reason: '★ §2 : une réponse partielle ne peut pas retirer un nom.');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  Q7 — COMPATIBILITÉ DES BASES DÉJÀ INSTALLÉES (aucune migration)
  //
  //  Le contenu historique est `{"4":"NOM"}` (valeur chaîne). Il doit rester
  //  lisible tel quel, sans réécriture ni perte, et rester écrasable par une
  //  écriture qualifiée (amélioration), puisque rien de qualifié n'y figure.
  // ═══════════════════════════════════════════════════════════════════════
  test('Q7 une ligne LEGACY (contenu chaîne) reste lisible et se laisse '
      'qualifier', () async {
    final String idCourse = CorpusPerformancesService.cleCourse(
        dateStr: date, numR: numR, numC: numC);
    await depot.enregistrerObservation(
      type: CorpusPerformancesService.kTypeObservationComposition,
      idCourse: idCourse,
      contenu: jsonEncode(<String, String>{'4': 'LEGACY_4', '5': 'LEGACY_5'}),
      source: 'version_anterieure',
    );
    expect(await lire(), <String, String>{'4': 'LEGACY_4', '5': 'LEGACY_5'},
        reason: 'aucune migration : le format historique est lu tel quel.');
    // Une acquisition qualifiée peut désormais établir l'identité.
    await svc().enregistrerCompositionConfirmee(
      dateStr: date,
      numR: numR,
      numC: numC,
      nomsParNumero: <String, String>{'4': 'NOUVEAU_QUALIFIE'},
      identitesParNumero: <String, String>{'4': 'NOUVEAU_QUALIFIE-M-P'},
    );
    final Map<String, String> apres = await lire();
    expect(apres['4'], 'NOUVEAU_QUALIFIE',
        reason: 'rien de qualifié n\'existait ⇒ la qualification apporte une '
            'information, elle ne contredit rien.');
    expect(apres['5'], 'LEGACY_5',
        reason: 'le numéro non concerné n\'est pas touché.');
  });

  test('Q7bis une écriture qualifiée puis une legacy ne régressent pas vers '
      'l\'absence de qualification', () async {
    await svc().enregistrerCompositionConfirmee(
      dateStr: date,
      numR: numR,
      numC: numC,
      nomsParNumero: <String, String>{'4': 'CHEVAL'},
      identitesParNumero: <String, String>{'4': 'CHEVAL-M-P'},
    );
    final String idCourse = CorpusPerformancesService.cleCourse(
        dateStr: date, numR: numR, numC: numC);
    await depot.enregistrerObservation(
      type: CorpusPerformancesService.kTypeObservationComposition,
      idCourse: idCourse,
      contenu: jsonEncode(<String, String>{'9': 'LEGACY_9'}),
      source: 'version_anterieure',
    );
    final Map<String, String> apres = await lire();
    expect(apres['4'], 'CHEVAL');
    expect(apres['9'], 'LEGACY_9');
    // La qualification du n° 4 doit survivre à la lecture d'une ligne legacy.
    final Map<String, String> refs = await svc()
        .chargerIdentitesFournisseur(dateStr: date, numR: numR, numC: numC);
    expect(refs['4'], 'CHEVAL-M-P',
        reason: '★ la qualification, une fois établie, n\'est pas perdue par '
            'la simple coexistence d\'une ligne non qualifiée.');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  Q6bis — LA CONSÉQUENCE SUR L'IA (défaut réel, mesuré)
  //
  //  Ce que `chargerComposition` rend n'est pas décoratif : c'est ce que
  //  `_histosDepuisCorpus` interroge par NOM. Un nom erroné attribue donc à
  //  un cheval les performances d'un autre.
  // ═══════════════════════════════════════════════════════════════════════
  test('Q6bis la composition rendue alimente bien la recherche par NOM du '
      'corpus (donc les 19 critères)', () async {
    // Deux chevaux réels, deux historiques distincts.
    await svc().enregistrer(
      dateStr: '01012026',
      numR: 1,
      numC: 1,
      parNumero: <String, List<PerformancePmu>>{
        '1': <PerformancePmu>[
          PerformancePmu(
            nomCheval: 'VRAI_CHEVAL',
            dateIso: '2026-01-01',
            hippodrome: 'VINCENNES',
            discipline: 'TROT',
            place: 1,
          ),
        ],
        '2': <PerformancePmu>[
          PerformancePmu(
            nomCheval: 'CHEVAL_ETRANGER',
            dateIso: '2026-01-01',
            hippodrome: 'VINCENNES',
            discipline: 'TROT',
            place: 9,
          ),
        ],
      },
      source: 'test',
    );
    await svc().enregistrerCompositionConfirmee(
      dateStr: date,
      numR: numR,
      numC: numC,
      nomsParNumero: <String, String>{'4': 'VRAI_CHEVAL'},
      identitesParNumero: <String, String>{'4': 'VRAI_CHEVAL-M-P'},
    );
    // Contradiction non qualifiée prétendant que le n° 4 s'appelle autrement.
    await svc().enregistrerCompositionConfirmee(
      dateStr: date,
      numR: numR,
      numC: numC,
      nomsParNumero: <String, String>{'4': 'CHEVAL_ETRANGER'},
    );

    // Ce que fera `_histosDepuisCorpus`, exactement.
    final Map<String, String> composition = await lire();
    final List<PerformanceLocale> perfs =
        await svc().charger(nomBrut: composition['4']!);
    expect(perfs.single.place, 1,
        reason: '★ §2/§18 : un nom contradictoire non qualifié ne doit pas '
            'faire lire les performances d\'un AUTRE cheval — sinon les '
            '19 critères seraient alimentés par une identité erronée.');
  });
}
