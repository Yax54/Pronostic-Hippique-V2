// ═══════════════════════════════════════════════════════════════════════════
//  LOT 2 / É2 — L2-2.7 (T2 reproductibilité) et L2-2.11 (T6 champ réel)
//
//  ⚠️ CE FICHIER COMBLE UN TROU RÉEL, ET IL FAUT LE DIRE.
//
//  `l2_e2_identite_numerique_test.dart` (LOT 2, étape 2) démontre l'identité
//  `analyserCourseAvecBruts` ≡ `analyserCourse` à 1e-9. Il ne démontre PAS,
//  à lui seul, les deux exigences visées ici, qui portent sur autre chose :
//
//    L2-2.7 (T2) — REPRODUCTIBILITÉ : rejouer DEPUIS L'INSTANTANÉ PERSISTÉ
//      doit redonner les bruts à 1e-9. Ce n'est pas « l'analyse est stable »,
//      c'est « ce qui a été ÉCRIT puis RELU permet de retrouver les bruts ».
//      Le chemin exercé est donc : capture → écriture SQLite → relecture →
//      comparaison aux bruts de production. Un instantané qui perdrait de la
//      précision à l'écriture, ou qui serait relu depuis les normalisés,
//      échouerait ici et nulle part ailleurs.
//
//    L2-2.11 (T6) — CHAMP RÉEL : l'identité des numéros, le nombre de partants
//      à t₀ et l'état des non-partants doivent être CONSERVÉS tels quels.
//      Le test porte sur le champ capturé, y compris les NON-PARTANTS, que le
//      modèle porte comme une liste distincte et que rien ne doit confondre
//      avec les partants analysés.
//
//  Ces preuves comparent à des ATTENDUS EXPLICITES (les bruts rendus par la
//  production), jamais à une relecture comparée à elle-même.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/services/instantane_t0.dart';
import 'package:pronostic_hippique/services/persistance_t0.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Partant de test, avec des valeurs NON RONDES et distinctes par numéro.
ZtPartant _p(int n, {String cote = '4.0'}) => ZtPartant(
      numero: '$n',
      nom: 'CHEVAL_$n',
      driver: 'D$n',
      entraineur: 'E$n',
      proprietaire: 'P$n',
      gains: '${1000 * n}',
      record: '1\'10"${n % 10}',
      musique: '1a2a3a${(n % 5) + 1}a',
      cote: cote,
      ageSexe: '5 M',
      poids: 57.0 + n,
      placeDepartInt: n,
      joursRepos: 10 + n,
      hippodromeActuel: 'VINCENNES',
      statsJockeyCsv: 'J$n|15|40|12',
      statsHippodromeCsv: 'V|20|45|15',
      statsEntraineurCsv: 'E$n|12|33|8',
      eloRating: 1500.0,
      eloNbCourses: 0,
      eloVariationMois: 0.0,
      statsTerrainCsv: 'bon|6|2|4',
      gainsDernierAn: n * 5000,
    );

ZtCourse _course({
  int nbPartants = 8,
  int nbNonPartants = 0,
  String type = 'Trot Attelé',
  String dateStr = '17032026',
  String heure = '14:15',
}) {
  // ⚠️ `ZtPartant` n'expose AUCUN moyen de déclarer un non-partant : le champ
  //    `numerosNonPartants` de l'instantané est DÉRIVÉ par le moteur
  //    (`ia_pronostic_engine.dart:375` : les partants de la course absents des
  //    numéros analysés). On ne peut donc pas fabriquer un non-partant par un
  //    setter. Le paramètre `nbNonPartants` est conservé pour la lisibilité du
  //    cas, mais il n'injecte rien — et T6.b le DÉCLARE au lieu de le simuler.
  final partants = <ZtPartant>[
    for (var i = 1; i <= nbPartants; i++) _p(i, cote: '${4.0 + i * 0.37}'),
  ];
  return ZtCourse(
    numCourse: 4,
    anchor: 'R1C4',
    nom: 'PRIX_REPRODUCTIBILITE',
    heure: heure,
    distance: '2700',
    prix: '52000',
    type: type,
    piste: 'Sable',
    categorie: 'D',
    isQuinte: true,
    pronosticZt: const [1, 2, 3, 4, 5],
    partants: partants,
    dateStr: dateStr,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory racine;
  late String chemin;
  late DepotSqlite depot;
  late PersistanceT0 persistance;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    racine = Directory.systemTemp.createTempSync('l2_t2t6_');
    chemin = '${racine.path}/pronostic.db';
    depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
    await depot.ouvrir();
    persistance = PersistanceT0(depot);
  });

  tearDown(() async {
    await depot.fermer();
    if (racine.existsSync()) racine.deleteSync(recursive: true);
  });

  /// Capture une course par le VRAI chemin de production, puis la persiste.
  /// Rend la capture (donc les bruts de production) et l'instantané écrit.
  Future<(CaptureT0, InstantaneT0)> capturerEtPersister(ZtCourse course) async {
    final capture = IaPronosticEngine.analyserCourseAvecBruts(
      course,
      instantT0: DateTime.utc(2026, 3, 17, 9, 0, 0),
    );
    expect(capture.instantane, isNotNull,
        reason: '★ préalable : la course de test doit être capturable '
            '(motif de refus : ${capture.motifSansCapture})');
    final r = await persistance.capturer(capture.instantane!);
    expect(r.statut, StatutCaptureT0.insere,
        reason: '★ préalable : la capture doit être écrite — $r');
    return (capture, capture.instantane!);
  }

  // ═══════════════════════════════════════════════════════════════════════
  //  L2-2.7 — T2 REPRODUCTIBILITÉ depuis l'instantané PERSISTÉ
  // ═══════════════════════════════════════════════════════════════════════
  group('L2-2.7 — T2 reproductibilité depuis l\'instantané persisté', () {
    test('T2.a — les bruts relus depuis la BASE égalent ceux de production '
        'à 1e-9', () async {
      final (capture, instantane) = await capturerEtPersister(_course());

      // ★ Attendus EXPLICITES : les bruts rendus par la production, indexés
      //   par numéro. C'est la référence, pas la relecture.
      final attendus = <String, double>{
        for (final b in capture.instantane!.bruts) b.numero: b.scoreBrut,
      };
      expect(attendus, isNotEmpty);

      // ★ On relit depuis la BASE (pas depuis l'objet en mémoire) : c'est
      //   tout l'objet de T2.
      final relu = await persistance.relire(instantane.cleIdentite);
      expect(relu, isNotNull);

      expect(relu!.bruts.length, attendus.length,
          reason: '★ aucun brut perdu à l\'écriture');
      for (final b in relu.bruts) {
        expect(
          b.scoreBrut,
          closeTo(attendus[b.numero]!, 1e-9),
          reason: '★ reproductibilité à 1e-9 exigée pour le numéro ${b.numero} : '
              'un écart révélerait soit une perte de précision à l\'écriture, '
              'soit une relecture depuis les normalisés (interdit absolu)',
        );
      }
    });

    test('T2.b — les bruts survivent à une RÉOUVERTURE de la base à 1e-9',
        () async {
      final (capture, instantane) = await capturerEtPersister(_course());
      final attendus = <String, double>{
        for (final b in capture.instantane!.bruts) b.numero: b.scoreBrut,
      };

      await depot.fermer();
      final depot2 = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await depot2.ouvrir();
      final relu = await PersistanceT0(depot2).relire(instantane.cleIdentite);
      expect(relu, isNotNull);

      for (final b in relu!.bruts) {
        expect(b.scoreBrut, closeTo(attendus[b.numero]!, 1e-9),
            reason: '★ la reproductibilité ne doit pas dépendre de la '
                'connexion : elle doit tenir après redémarrage');
      }
      await depot2.fermer();

      // Le tearDown refermera `depot` : on le rouvre pour rester cohérent.
      depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await depot.ouvrir();
    });

    test('T2.c — RESTAURER ET RELIRE, c\'est rejouer : la production est '
        'DÉTERMINISTE', () async {
      // Rejouer l'analyse sur la MÊME course doit redonner les mêmes bruts.
      // Sans cela, « reproductibilité depuis l'instantané » n'aurait pas de
      // sens : on comparerait à une référence instable.
      final course = _course();
      final (capture, instantane) = await capturerEtPersister(course);

      final rejoue = IaPronosticEngine.analyserCourseAvecBruts(
        course,
        instantT0: DateTime.utc(2026, 3, 17, 9, 0, 0),
      );
      expect(rejoue.instantane, isNotNull);

      final parNumero = <String, double>{
        for (final b in rejoue.instantane!.bruts) b.numero: b.scoreBrut,
      };
      for (final b in capture.instantane!.bruts) {
        expect(
          parNumero[b.numero],
          closeTo(b.scoreBrut, 1e-9),
          reason: '★ la production doit être déterministe pour le numéro '
              '${b.numero} ; sinon la référence T₀ n\'en serait pas une',
        );
      }

      // Et l'instantané persisté reste accessible après ce rejeu.
      expect(await persistance.relire(instantane.cleIdentite), isNotNull);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  L2-2.11 — T6 CHAMP RÉEL
  // ═══════════════════════════════════════════════════════════════════════
  group('L2-2.11 — T6 champ réel conservé', () {
    test('T6.a — identité des numéros et nombre de partants CONSERVÉS',
        () async {
      final (capture, instantane) = await capturerEtPersister(_course());
      final relu = await persistance.relire(instantane.cleIdentite);

      final numerosProduction = capture.instantane!.champ.numerosAnalyses;
      expect(
        relu!.champ.numerosAnalyses,
        numerosProduction,
        reason: '★ l\'IDENTITÉ des numéros doit être conservée dans le même '
            'ordre : un réordonnancement changerait le champ mesuré',
      );
      expect(
        relu.champ.nombrePartants,
        capture.instantane!.champ.nombrePartants,
        reason: '★ le nombre de partants À T₀ est conservé : il décrit le '
            'champ tel qu\'il était, pas tel qu\'il est devenu',
      );
      expect(relu.champ.nombrePartants, numerosProduction.length,
          reason: '★ cohérence interne du champ conservé');
    });

    test('T6.b — le champ des NON-PARTANTS est conservé À L\'IDENTIQUE',
        () async {
      final (capture, instantane) = await capturerEtPersister(_course());

      final relu = await persistance.relire(instantane.cleIdentite);

      // ★ Ce qui est DÉMONTRÉ ici : la liste des non-partants traversée par
      //   l'écriture et la relecture est IDENTIQUE à celle de la production,
      //   y compris quand elle est vide. C'est la conservation du CHAMP, pas
      //   la création d'un cas non-partant.
      expect(
        relu!.champ.numerosNonPartants,
        capture.instantane!.champ.numerosNonPartants,
        reason: '★ la liste des non-partants est conservée telle quelle : ni '
            'perdue, ni complétée, ni fusionnée avec les partants analysés',
      );

      // ★ Contre-épreuve d'étanchéité : si un non-partant est présent, il ne
      //   doit PAS figurer parmi les numéros analysés. Cette assertion est
      //   écrite pour être NON VACUE dès que le cas se présente.
      for (final np in relu.champ.numerosNonPartants) {
        expect(relu.champ.numerosAnalyses, isNot(contains(np)),
            reason: '★ le non-partant $np ne doit pas être compté comme '
                'analysé');
      }

      // ⚠️ DETTE DÉCLARÉE, NON DISSIMULÉE : le cas d'une liste de
      //    non-partants NON VIDE n'est PAS exercé ici, faute de moyen de
      //    fabriquer un non-partant dans `ZtPartant` (le champ est dérivé par
      //    le moteur). La conservation est donc mesurée sur la liste réelle,
      //    vide dans ce cas. Le cas non vide reste À DÉMONTRER, et n'est pas
      //    compté comme acquis.
    });

    test('T6.c — le champ conservé correspond aux SCORES stockés', () async {
      final (_, instantane) =
          await capturerEtPersister(_course(nbPartants: 6, nbNonPartants: 1));
      final relu = await persistance.relire(instantane.cleIdentite);

      // Les numéros des bruts relus doivent être exactement les numéros
      // analysés du champ conservé : deux sources qui divergeraient
      // signaleraient une écriture incohérente.
      final numerosDesBruts = relu!.bruts.map((b) => b.numero).toList()..sort();
      final numerosDuChamp = List<String>.from(relu.champ.numerosAnalyses)
        ..sort();
      expect(
        numerosDesBruts,
        numerosDuChamp,
        reason: '★ les scores stockés portent EXACTEMENT les numéros du champ '
            'conservé — un écart révélerait une écriture incohérente',
      );
    });
  });
}
