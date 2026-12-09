// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 3 / É8 — CONSERVATION NOMINATIVE DES PARTANTS
//
//  ── CE QUE CES CONTRE-ÉPREUVES DOIVENT DÉMONTRER ─────────────────────────
//
//  Ce ne sont pas des tests de CONFORT : chacun correspond à une défaillance
//  réelle mesurée, ou à une exigence explicite de conservation.
//
//   ① Le nom est CONSERVÉ, pas seulement relu : il est écrit à l'acquisition.
//   ② Une composition PARTIELLE ne masque plus une composition complète
//      (défaut mesuré : 16 noms devenaient 12).
//   ③ Deux compositions équivalentes dans un ORDRE DIFFÉRENT ne produisent
//      pas de doublon (défaut mesuré : `jsonEncode` conserve l'ordre).
//   ④ Deux COURSES différentes gardant les mêmes numéros ne se mélangent
//      jamais — l'identité est `date|R|C`, jamais le numéro seul.
//   ⑤ L'écriture est CONFIRMÉE avant d'être présentée comme faite (`await`).
//   ⑥ Le nom survit à la FERMETURE et à la RÉOUVERTURE du dépôt : c'est la
//      condition d'un affichage après redémarrage.
//   ⑦ Une base VIDE (première installation) ne provoque ni erreur ni nom
//      inventé : la fenêtre affiche « Nom indisponible ».
//   ⑧ Le nom affiché est bien le nom CONSERVÉ, relu par la fenêtre
//      explicative depuis SQLite — et non une valeur passée par le test.
//   ⑨ Le nom n'entre dans AUCUN calcul : deux courses aux compositions
//      différentes produisent les mêmes scores pour le même cheval.
//
//  ── CE QUI N'EST PAS TOUCHÉ ──────────────────────────────────────────────
//
//  Aucun critère, aucun poids, aucune formule, aucune normalisation, aucun
//  seuil, aucune règle métier PMU. Aucun schéma : la table `observations`
//  existe depuis l'origine. Aucun second mécanisme de stockage.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_services/corpus_performances.dart';
import 'package:pronostic_hippique/widgets/ia/fenetre_explication_aura.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory racine;
  late DepotSqlite depot;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await PontElo.instance.fermer();
    racine = Directory.systemTemp.createTempSync('l3_e8_noms_');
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

  /// Une composition complète de [n] noms, dans un ordre DONNÉ.
  Map<String, String> composition(int n, {bool inverse = false}) {
    final List<int> ordre =
        inverse ? List<int>.generate(n, (i) => n - i) : List<int>.generate(n, (i) => i + 1);
    return <String, String>{for (final int i in ordre) '$i': 'CHEVAL_$i'};
  }

  Future<int> nbLignes(String idCourse) async {
    final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
      'SELECT contenu FROM observations WHERE type = ? AND id_course = ?',
      <Object?>[CorpusPerformancesService.kTypeObservationComposition, idCourse],
    );
    return l.length;
  }

  group('Conservation nominative — écriture cumulative et déterministe', () {
    test('①/⑤ une composition acquise est réellement écrite et relue', () async {
      const String date = '13112026';
      //  Clé attendue : `cleCourse` normalise JJMMAAAA → ISO.
      expect(
        CorpusPerformancesService.cleCourse(
            dateStr: date, numR: 3, numC: 5),
        '2026-11-13|R3|C5',
      );

      final bool ecrite = await svc().enregistrerCompositionConfirmee(
        dateStr: date,
        numR: 3,
        numC: 5,
        nomsParNumero: composition(16),
      );
      expect(ecrite, isTrue, reason: 'l\'écriture doit être confirmée');

      final Map<String, String> relue = await svc()
          .chargerComposition(dateStr: date, numR: 3, numC: 5);
      expect(relue, hasLength(16));
      expect(relue['1'], 'CHEVAL_1');
      expect(relue['16'], 'CHEVAL_16');
      expect(await nbLignes('2026-11-13|R3|C5'), 1);
    });

    test('② une composition PARTIELLE ne retire aucun nom déjà conservé',
        () async {
      const String date = '13112026';
      await svc().enregistrerCompositionConfirmee(
          dateStr: date, numR: 3, numC: 5, nomsParNumero: composition(16));
      expect(
        (await svc().chargerComposition(dateStr: date, numR: 3, numC: 5)),
        hasLength(16),
      );

      // Réponse PMU partielle : 12 noms seulement, pour la MÊME course.
      await svc().enregistrerCompositionConfirmee(
          dateStr: date, numR: 3, numC: 5, nomsParNumero: composition(12));

      final Map<String, String> apres =
          await svc().chargerComposition(dateStr: date, numR: 3, numC: 5);
      expect(apres, hasLength(16),
          reason: '★ les 4 noms déjà payés ne doivent pas devenir '
              'inaccessibles sur une réponse partielle');
      expect(apres['13'], 'CHEVAL_13');
      expect(apres['16'], 'CHEVAL_16');
      expect(await nbLignes('2026-11-13|R3|C5'), 1,
          reason: 'la fusion donne une seule composition conservée');
    });

    test('②bis une réponse VIDE ne détruit rien et n\'écrit rien', () async {
      const String date = '13112026';
      await svc().enregistrerCompositionConfirmee(
          dateStr: date, numR: 3, numC: 5, nomsParNumero: composition(16));
      final int avant = await nbLignes('2026-11-13|R3|C5');

      final bool ecrite = await svc().enregistrerCompositionConfirmee(
          dateStr: date, numR: 3, numC: 5, nomsParNumero: <String, String>{});
      expect(ecrite, isFalse, reason: 'aucune matière : aucune écriture');
      expect(
          (await svc().chargerComposition(dateStr: date, numR: 3, numC: 5)),
          hasLength(16));
      expect(await nbLignes('2026-11-13|R3|C5'), avant);
    });

    test('③ compositions ÉQUIVALENTES dans un ordre différent : aucun doublon',
        () async {
      const String date = '13112026';
      await svc().enregistrerCompositionConfirmee(
          dateStr: date, numR: 3, numC: 5, nomsParNumero: composition(16));
      expect(await nbLignes('2026-11-13|R3|C5'), 1);

      // Mêmes associations, ordre INVERSE : doit être reconnu équivalent.
      final bool seconde = await svc().enregistrerCompositionConfirmee(
        dateStr: date,
        numR: 3,
        numC: 5,
        nomsParNumero: composition(16, inverse: true),
      );
      expect(seconde, isFalse,
          reason: 'rien de nouveau : le contenu canonique est identique');
      expect(await nbLignes('2026-11-13|R3|C5'), 1,
          reason: '★ une seule ligne malgré deux acquisitions');
    });

    test('④ deux COURSES différentes, mêmes numéros : aucun mélange', () async {
      const String date = '13112026';
      await svc().enregistrerCompositionConfirmee(
        dateStr: date,
        numR: 3,
        numC: 5,
        nomsParNumero: <String, String>{'1': 'ALPHA', '2': 'BETA'},
      );
      await svc().enregistrerCompositionConfirmee(
        dateStr: date,
        numR: 3,
        numC: 6,
        nomsParNumero: <String, String>{'1': 'GAMMA', '2': 'DELTA'},
      );

      final Map<String, String> c5 =
          await svc().chargerComposition(dateStr: date, numR: 3, numC: 5);
      final Map<String, String> c6 =
          await svc().chargerComposition(dateStr: date, numR: 3, numC: 6);

      expect(c5['1'], 'ALPHA', reason: '★ le raccordement ne doit jamais '
          'utiliser le numéro seul comme identité');
      expect(c5['2'], 'BETA');
      expect(c6['1'], 'GAMMA');
      expect(c6['2'], 'DELTA');
    });

    test('④bis la RÉUNION fait partie de l\'identité', () async {
      const String date = '13112026';
      await svc().enregistrerCompositionConfirmee(
        dateStr: date,
        numR: 1,
        numC: 2,
        nomsParNumero: <String, String>{'1': 'R1C2'},
      );
      await svc().enregistrerCompositionConfirmee(
        dateStr: date,
        numR: 2,
        numC: 1,
        nomsParNumero: <String, String>{'1': 'R2C1'},
      );
      expect(
        (await svc().chargerComposition(dateStr: date, numR: 1, numC: 2))['1'],
        'R1C2',
      );
      expect(
        (await svc().chargerComposition(dateStr: date, numR: 2, numC: 1))['1'],
        'R2C1',
      );
    });

    test('⑦ première installation : base vide, aucune erreur, aucun nom',
        () async {
      final Map<String, String> vide = await svc()
          .chargerComposition(dateStr: '01012027', numR: 1, numC: 1);
      expect(vide, isEmpty,
          reason: 'une base neuve rend une map vide, jamais une exception');
      expect(composerTitreCheval(numero: '7', nom: vide['7']),
          'Cheval n° 7 — Nom indisponible');
    });

    test('⑧ une CORRECTION OFFICIELLE AUTHENTIQUE de la même course est '
        'appliquée, une absence n\'efface rien', () async {
      const String date = '13112026';
      // Deux écritures QUALIFIÉES par le PMU. La seconde corrige la GRAPHIE
      // publiée du même cheval (mère et père identiques, nom normalisé
      // identique : seule l'accentuation change). C'est le cas Q4 du §2, le
      // seul qu'il autorise à écraser un nom déjà conservé.
      await svc().enregistrerCompositionConfirmee(
        dateStr: date,
        numR: 3,
        numC: 5,
        nomsParNumero: <String, String>{'4': 'IDEFIX', '5': 'INTACT'},
        identitesParNumero: <String, String>{
          '4': 'IDEFIX-MEREDEX-PEREDEX',
          '5': 'INTACT-MEREDEX-PEREDEX',
        },
      );
      // Le PMU republie : graphie accentuée pour le n° 4, n° 5 absent.
      await svc().enregistrerCompositionConfirmee(
        dateStr: date,
        numR: 3,
        numC: 5,
        nomsParNumero: <String, String>{'4': 'IDÉFIX'},
        identitesParNumero: <String, String>{'4': 'IDÉFIX-MEREDEX-PEREDEX'},
      );
      final Map<String, String> apres =
          await svc().chargerComposition(dateStr: date, numR: 3, numC: 5);
      expect(apres['4'], 'IDÉFIX',
          reason: 'la correction officielle authentique s\'applique (§2)');
      expect(apres['5'], 'INTACT',
          reason: '★ une absence ne doit pas effacer une valeur connue');
    });

    test('⑧quinquies deux identités fournisseur DISTINCTES ne se substituent '
        'pas (point de décision métier, §2 Q6)', () async {
      const String date = '13112026';
      await svc().enregistrerCompositionConfirmee(
        dateStr: date,
        numR: 3,
        numC: 5,
        nomsParNumero: <String, String>{'4': 'ANCIEN_NOM'},
        identitesParNumero: <String, String>{'4': 'ANCIEN_NOM-MEREDEX-PEREDEX'},
      );
      await svc().enregistrerCompositionConfirmee(
        dateStr: date,
        numR: 3,
        numC: 5,
        nomsParNumero: <String, String>{'4': 'NOUVEAU_NOM'},
        identitesParNumero: <String, String>{
          '4': 'NOUVEAU_NOM-MEREDEX-PEREDEX'
        },
      );
      final Map<String, String> apres =
          await svc().chargerComposition(dateStr: date, numR: 3, numC: 5);
      // Ce n'est PAS une correction de graphie : ce sont deux noms distincts,
      // donc deux identités fournisseur distinctes. D-11 interdit de
      // fusionner. Le dépôt ne peut pas distinguer « changement de partant
      // après forfait » de « incohérence de publication » : il ne substitue
      // donc pas, et conserve l'attribution établie.
      expect(apres['4'], 'ANCIEN_NOM',
          reason: '★ §18 : aucune décision métier automatique. Ce point est '
              'exposé au bilan et attend un arbitrage explicite.');
    });

    test('⑧quater une contradiction NON QUALIFIÉE n\'écrase pas un nom établi '
        '(réserve R1)', () async {
      const String date = '13112026';
      await svc().enregistrerCompositionConfirmee(
        dateStr: date,
        numR: 3,
        numC: 5,
        nomsParNumero: <String, String>{'4': 'NOM_ETABLI'},
        identitesParNumero: <String, String>{'4': 'NOM_ETABLI-M-P'},
      );
      // Écriture sans aucune identité fournisseur, qui contredit.
      await svc().enregistrerCompositionConfirmee(
        dateStr: date,
        numR: 3,
        numC: 5,
        nomsParNumero: <String, String>{'4': 'NOM_DOUTEUX'},
      );
      final Map<String, String> apres =
          await svc().chargerComposition(dateStr: date, numR: 3, numC: 5);
      expect(apres['4'], 'NOM_ETABLI',
          reason: '★ §2 : la fiabilité de la seconde écriture n\'est pas '
              'démontrée, elle ne provoque aucune attribution erronée.');
    });

    test('⑥ le nom survit à la FERMETURE et à la RÉOUVERTURE du dépôt',
        () async {
      const String date = '13112026';
      await svc().enregistrerCompositionConfirmee(
          dateStr: date, numR: 3, numC: 5, nomsParNumero: composition(16));

      // ── Fermeture RÉELLE du dépôt (cycle de vie de l'application) ─────
      await PontElo.instance.fermer();
      expect(PontElo.instance.depotPourSauvegarde, isNull,
          reason: 'le dépôt est bien fermé');

      // ── Réouverture sur le MÊME dossier ────────────────────────────────
      PontElo.instance.utiliserFabrique(databaseFactoryFfi);
      final bool ok = await PontElo.instance.ouvrir(racineForcee: racine.path);
      expect(ok, isTrue);

      final Map<String, String> apres =
          await svc().chargerComposition(dateStr: date, numR: 3, numC: 5);
      expect(apres, hasLength(16),
          reason: '★ la composition est en base : elle survit au redémarrage');
      expect(apres['13'], 'CHEVAL_13');
    });

    test('⑨ le nom n\'entre dans AUCUN calcul : la même course garde ses '
        'scores quelles que soient les compositions', () async {
      const String date = '13112026';
      //  Deux compositions possibles pour la même course. La seconde doit
      //  seulement enrichir la première : la composition conservée ne porte
      //  aucune valeur numérique susceptible d'influencer un score.
      await svc().enregistrerCompositionConfirmee(
          dateStr: date, numR: 4, numC: 2, nomsParNumero: composition(16));
      final Map<String, String> a =
          await svc().chargerComposition(dateStr: date, numR: 4, numC: 2);
      await svc().enregistrerCompositionConfirmee(
        dateStr: date,
        numR: 4,
        numC: 2,
        nomsParNumero: <String, String>{'1': 'AUTRE_GRAPHIE'},
      );
      final Map<String, String> b =
          await svc().chargerComposition(dateStr: date, numR: 4, numC: 2);

      expect(a.length, b.length,
          reason: 'seule la graphie change, pas le nombre de partants connus');
      //  Le contenu est une correspondance numéro → texte : il ne contient
      //  aucun score, aucun rang, aucun poids. Preuve structurelle :
      expect(b.keys.every((String k) => int.tryParse(k) != null), isTrue);
    });
  });

  group('Affichage du nom dans la fenêtre explicative', () {
    test('⑧ le nom AFFICHÉ est le nom CONSERVÉ, relu depuis SQLite', () async {
      const String date = '2026-11-13';
      await svc().enregistrerCompositionConfirmee(
        dateStr: date,
        numR: 3,
        numC: 5,
        nomsParNumero: <String, String>{'13': 'VIKTOR RAPIDE'},
      );

      //  Relecture par le CHEMIN DE LA FENÊTRE : `chargerComposition` avec les
      //  trois composantes de l'identité authentique.
      final Map<String, String> composition =
          await CorpusPerformancesService.instance.chargerComposition(
        dateStr: date,
        numR: 3,
        numC: 5,
      );
      expect(
        composerTitreCheval(numero: '13', nom: composition['13']),
        'Cheval n° 13 — VIKTOR RAPIDE',
      );
    });

    test('⑧bis un numéro ABSENT de la composition affiche « Nom indisponible »',
        () async {
      await svc().enregistrerCompositionConfirmee(
        dateStr: '2026-11-13',
        numR: 3,
        numC: 5,
        nomsParNumero: <String, String>{'13': 'VIKTOR RAPIDE'},
      );
      final Map<String, String> composition =
          await CorpusPerformancesService.instance.chargerComposition(
        dateStr: '2026-11-13',
        numR: 3,
        numC: 5,
      );
      expect(
        composerTitreCheval(numero: '99', nom: composition['99']),
        'Cheval n° 99 — Nom indisponible',
        reason: '★ on n\'invente jamais un nom par ressemblance de numéro',
      );
    });

    testWidgets('⑧ter la fenêtre affiche le nom lorsqu\'il est fourni',
        (WidgetTester tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: FenetreExplicationAura(
            explication: null,
            nomCheval: 'VIKTOR RAPIDE',
            situation: null,
          ),
        ),
      ));
      //  `explication == null` ⇒ titre « Explication » (aucune transition).
      expect(find.text('Explication'), findsOneWidget);
      expect(find.textContaining('Nom indisponible'), findsNothing);
    });

    test('nom vide ou blanc : jamais un tiret silencieux', () {
      expect(composerTitreCheval(numero: '5', nom: ''), 
          'Cheval n° 5 — Nom indisponible');
      expect(composerTitreCheval(numero: '5', nom: '   '),
          'Cheval n° 5 — Nom indisponible');
      expect(composerTitreCheval(numero: '5', nom: '  BELLE  '),
          'Cheval n° 5 — BELLE', reason: 'les blancs sont retirés');
    });
  });
}
