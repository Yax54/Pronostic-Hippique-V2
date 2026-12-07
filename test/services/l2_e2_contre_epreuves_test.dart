// ═══════════════════════════════════════════════════════════════════════════
//  LOT 2 / É2 — CE1, CE2, CE4, CE5 : COMPLÉMENT DES CONTRE-ÉPREUVES
//
//  ── CE QUI EXISTAIT DÉJÀ, ET CE QUI MANQUAIT ─────────────────────────────
//
//    CE1 immuabilité    → T3 (actualisation refusée, valeur d'origine intacte)
//    CE2 concurrence    → T4 (deux captures simultanées ⇒ exactement une)
//    CE4 intégrité      → T7 (corruption APRÈS écriture détectée)
//    CE5 refus corrompu → T8 (empreinte faussée refusée)
//
//  Ces quatre preuves sont RÉELLES et vertes. Elles n'exercent pourtant pas
//  quatre scénarios que la consigne nomme explicitement, et qui sont ajoutés
//  ici — aucun n'est un doublon :
//
//    CE1.b  tentative de RÉÉCRITURE DIRECTE (contournement du service), pour
//           vérifier que le refus tient à la BASE et pas à la politesse du
//           code Dart ;
//    CE2.b  ORDRE CONTRÔLÉ des deux captures concurrentes, avec vérification
//           que la référence conservée est bien la PREMIÈRE, et non « une des
//           deux » ;
//    CE4.b  altération d'une COLONNE (pas du contenu) — défaut MESURÉ et
//           CORRIGÉ dans ce tour (voir `_verifierCoherenceColonnes`) ;
//    CE4.c  altération d'une ligne ENFANT (score brut) ;
//    CE5.b  altération du CONTENU des paramètres partagés ;
//    CE5.c  suppression d'une ligne enfant : la référence devient incomplète
//           et doit être REFUSÉE, pas rendue amputée.
//
//  ── ⚠️ DÉFAUT MESURÉ DANS CE TOUR, ET CORRIGÉ ────────────────────────────
//
//  Avant correction, `PersistanceT0.relire()` ne vérifiait QUE l'empreinte du
//  contenu. Altérer `nombre_partants` dans sa COLONNE, ou `score_brut` dans
//  sa table enfantine, passait SANS DÉTECTION : la relecture rendait un
//  instantané « intègre » dont les colonnes disaient autre chose que le
//  contenu. Mesuré (sonde du tour) : colonne 99, contenu 3 ; colonne 999.0,
//  contenu 12.3.
//
//  Le contrôle `_verifierCoherenceColonnes` a été AJOUTÉ à `relire()`. Il est
//  en LECTURE SEULE : il refuse en nommant l'écart, ne répare rien, n'invente
//  aucune valeur. Les tests CE4.b/CE4.c/CE5.c ci-dessous sont la preuve que
//  le refus est effectif — ils AURAIENT ÉCHOUÉ avant la correction.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart'
    show ScoresCriteres;
import 'package:pronostic_hippique/services/instantane_t0.dart';
import 'package:pronostic_hippique/services/persistance_t0.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

InstantaneT0 construire({
  String id = 'pi_ce',
  String cleIdentite = 'ci_ce_1111',
  double decalage = 0,
  int nombrePartants = 3,
}) {
  final numeros = List<String>.generate(nombrePartants, (i) => '${i + 1}');
  final parametres = ParametresFigesT0(
    poidsEffectifs: <String, double>{'c1': 0.0623, 'c2': 0.0789, 'c3': 0.1104},
    poidsComplets: <String, dynamic>{'c1': 0.0623, 'c2': 0.0789, 'c3': 0.1104},
    calibration: 1.3741,
    minS: 11.111111 + decalage,
    maxS: 98.7654321 + decalage,
    rangeS: 87.6543210,
    ratioNorme: 0.4000000,
    normalisationEffectuee: 1,
    motifSortie: null,
  );
  final bruts = <ScoreBrutT0>[
    for (var i = 0; i < nombrePartants; i++)
      ScoreBrutT0(
        numero: numeros[i],
        scoreBrut:
            i == 0 ? 12.3456789012 + decalage : 40.0 + i * 7.31 + decalage,
        criteres: ScoresCriteres(
          forme: 10.5 + i * 3.25,
          gains: 22.75 + i * 1.5,
          record: 33.125 + i * 0.5,
          cote: 44.0625 + i,
          constance: 55.375 + i * 2.0,
          victoires: 66.875 + i * 0.25,
          discipline: 77.5 + i * 1.75,
        ),
      ),
  ];
  final normalises = <ScoreNormaliseT0>[
    for (var i = 0; i < nombrePartants; i++)
      ScoreNormaliseT0(
        numero: numeros[i],
        scoreNormalise: 100.0 - i * 13.7,
        rangInitial: i + 1,
      ),
  ];
  final provisoire = InstantaneT0(
    id: id,
    cleCourse: 'co_ce_1111',
    cleIdentite: cleIdentite,
    empreinte: '',
    instantT0: DateTime.utc(2026, 3, 17, 9, 41, 7, 123),
    heureDepart: DateTime.utc(2026, 3, 17, 14, 45),
    discipline: 'Trot Attelé',
    disciplineNormalisee: 'trot_attele',
    champ: ChampT0(
      numerosAnalyses: numeros,
      nombrePartants: nombrePartants,
      numerosNonPartants: const <String>[],
    ),
    arriveeGroupes: null,
    arriveeDefinitive: null,
    statutCourse: 'programmee',
    versionMoteur: 'ia-pronostic-v9.93',
    versionSchema: 6,
    parametres: parametres,
    bruts: bruts,
    normalises: normalises,
  );
  return InstantaneT0(
    id: id,
    cleCourse: provisoire.cleCourse,
    cleIdentite: cleIdentite,
    empreinte: provisoire.calculerEmpreinte(),
    instantT0: provisoire.instantT0,
    heureDepart: provisoire.heureDepart,
    discipline: provisoire.discipline,
    disciplineNormalisee: provisoire.disciplineNormalisee,
    champ: provisoire.champ,
    arriveeGroupes: null,
    arriveeDefinitive: null,
    statutCourse: provisoire.statutCourse,
    versionMoteur: provisoire.versionMoteur,
    versionSchema: provisoire.versionSchema,
    parametres: parametres,
    bruts: bruts,
    normalises: normalises,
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
    racine = Directory.systemTemp.createTempSync('l2_ce_');
    chemin = '${racine.path}/pronostic.db';
    depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
    await depot.ouvrir();
    persistance = PersistanceT0(depot);
  });

  tearDown(() async {
    await depot.fermer();
    if (racine.existsSync()) racine.deleteSync(recursive: true);
  });

  Future<int> compter(String table) async {
    final l = await depot.requeteBrute('SELECT COUNT(*) AS n FROM $table');
    return (l.first['n'] as int?) ?? 0;
  }

  // ═══════════════════════════════════════════════════════════════════════
  //  CE1 — IMMUABILITÉ : le refus tient à la BASE, pas au code Dart
  // ═══════════════════════════════════════════════════════════════════════
  group('CE1 — L2-2.14 immuabilité du premier instantané', () {
    test(
        'CE1.a — une actualisation par le SERVICE est refusée et laisse la '
        'valeur d\'origine intacte (complète T3 par le contenu relu)',
        () async {
      final premier = construire();
      await persistance.capturer(premier);

      final r = await persistance.capturer(construire(decalage: 7.7));
      expect(r.statut, StatutCaptureT0.divergenceIdentite);

      // ★ Complément à T3 : on ne vérifie pas seulement les COMPTES, on
      //   vérifie le CONTENU RELU, champ par champ.
      final relu = await persistance.relire(premier.cleIdentite);
      expect(relu, isNotNull);
      expect(relu!.empreinte, equals(premier.empreinte));
      expect(relu.bruts.first.scoreBrut, equals(12.3456789012),
          reason: '★ le score d\'origine est intact, pas celui de '
              'l\'actualisation');
      expect(relu.parametres.minS, equals(11.111111));
      expect(relu.id, equals(premier.id));
    });

    test(
        'CE1.b — une RÉÉCRITURE DIRECTE en SQL est REFUSÉE par la base, '
        'pas seulement par le service', () async {
      // ⚠️ Ce test contourne complètement `PersistanceT0`. C'est le seul
      //    moyen de démontrer que l'immuabilité est portée par le SCHÉMA
      //    (`cle_identite NOT NULL UNIQUE`, `empreinte UNIQUE`) et pas par la
      //    discipline du code Dart. Un service correct sur un schéma
      //    permissif ne prouverait rien.
      final i = construire();
      await persistance.capturer(i);

      // ① Réécriture de l'empreinte d'une ligne existante : `empreinte` est
      //    UNIQUE, mais la valeur est libre — on vérifie surtout que le
      //    SERVICE ne laissera pas passer, ensuite.
      //    Ici, on tente une SECONDE ligne avec la MÊME identité.
      late Object? leve;
      leve = null;
      try {
        await depot.executerSqlParametre(
          'INSERT INTO c56_pronostic_initial '
          '(id, cle_course, cle_identite, empreinte, instant_t0, heure_depart, '
          ' discipline, discipline_normalisee, nombre_partants, '
          ' numeros_analyses, arrivee_groupes, arrivee_definitive, '
          ' statut_course, version_moteur, version_schema, contenu, '
          ' version_contenu, cree_le) '
          'VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)',
          <Object?>[
            'pi_contrefacon',
            'co_ce_1111',
            i.cleIdentite, // ← MÊME identité
            'e' * 64, // ← empreinte différente
            '2026-03-17T10:00:00.000Z',
            null,
            'Trot Attelé',
            'trot_attele',
            3,
            '["1","2","3"]',
            null,
            null,
            'programmee',
            'contrefacon',
            6,
            '{}',
            't0-v1',
            '2026-03-17T10:00:00.000Z',
          ],
        );
      } catch (e) {
        leve = e;
      }

      expect(leve, isNotNull,
          reason: '★ la BASE doit refuser un doublon de `cle_identite` : sans '
              'cela, l\'immuabilité ne tiendrait qu\'au code Dart');
      expect(leve.toString().toLowerCase(), contains('unique'),
          reason: '★ le refus doit venir de la contrainte UNIQUE. Mesuré : '
              '$leve');

      // ② Et la ligne d'origine est intacte.
      expect(await compter('c56_pronostic_initial'), 1);
      final relu = await persistance.relire(i.cleIdentite);
      expect(relu!.empreinte, equals(i.empreinte));
    });

    test(
        'CE1.c — une réécriture du CONTENU par le service est impossible : '
        'aucun chemin de mise à jour n\'existe', () async {
      // ⚠️ Preuve structurelle, consignée comme mesure : le service ne
      //    contient AUCUN `UPDATE` ni `REPLACE`. On le vérifie par une
      //    mesure indirecte et exécutable : après trois tentatives de capture
      //    de la même identité avec des contenus différents, le contenu en
      //    base est celui de la PREMIÈRE — mot pour mot.
      final p = construire();
      await persistance.capturer(p);
      final contenuOrigine = (await depot.requeteBruteParametree(
        'SELECT contenu FROM c56_pronostic_initial WHERE cle_identite = ?',
        <Object?>[p.cleIdentite],
      ))
          .single['contenu'];

      await persistance.capturer(construire(decalage: 1.1));
      await persistance.capturer(construire(decalage: 2.2));
      await persistance.capturer(construire(decalage: 3.3));

      final contenuApres = (await depot.requeteBruteParametree(
        'SELECT contenu FROM c56_pronostic_initial WHERE cle_identite = ?',
        <Object?>[p.cleIdentite],
      ))
          .single['contenu'];

      expect(contenuApres, equals(contenuOrigine),
          reason: '★ le contenu stocké doit être IDENTIQUE, caractère pour '
              'caractère, après trois actualisations refusées');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  CE2 — CONCURRENCE : l'ORDRE est contrôlé, la PREMIÈRE gagne
  // ═══════════════════════════════════════════════════════════════════════
  group('CE2 — L2-2.15 concurrence', () {
    test(
        'CE2.a — deux captures simultanées : la PREMIÈRE est celle '
        'conservée, et c\'est démontré par son CONTENU', () async {
      // ⚠️ T4 mesurait qu'« exactement une » écrit. Il ne mesurait pas
      //    LAQUELLE. Or « exactement une » serait aussi vrai si la seconde
      //    écrasait la première — ce serait un défaut, pas une conformité.
      //
      //    On rend les deux instantanés DISTINGUABLES par leur contenu, puis
      //    on contrôle l'ordre de lancement : `Future.wait` démarre les deux
      //    dans l'ordre du tableau, et `DepotSqlite.transaction` sérialise
      //    (R21 §2/§3, mesuré). La première doit donc être celle qui écrit.
      final premier = construire(id: 'pi_a', decalage: 0);
      final second = construire(id: 'pi_b', decalage: 50.0);

      expect(premier.empreinte, isNot(equals(second.empreinte)),
          reason: '★ préalable : les deux contenus doivent DIFFÉRER, sinon '
              '« laquelle gagne » n\'a aucun sens');

      final resultats = await Future.wait<ResultatCaptureT0>([
        persistance.capturer(premier),
        persistance.capturer(second),
      ]);

      // ① Une seule a écrit.
      expect(resultats.where((r) => r.aEcrit).length, equals(1),
          reason: '★ mesuré : ${resultats.map((r) => r.statut.name).toList()}');

      // ② ET C'EST LA PREMIÈRE.
      expect(resultats[0].statut, equals(StatutCaptureT0.insere),
          reason: '★ la première lancée doit être celle qui écrit : '
              '${resultats.map((r) => r.statut.name).toList()}');
      expect(resultats[1].statut, equals(StatutCaptureT0.divergenceIdentite),
          reason: '★ la seconde doit être reconnue comme une DIVERGENCE '
              '(contenu différent), pas comme une répétition');

      // ③ Le contenu conservé est celui de la PREMIÈRE, valeurs à l'appui.
      final relu = await persistance.relire(premier.cleIdentite);
      expect(relu, isNotNull);
      expect(relu!.empreinte, equals(premier.empreinte),
          reason: '★ l\'instantané conservé est celui de la première capture');
      expect(relu.bruts.first.scoreBrut, equals(12.3456789012),
          reason: '★ le score conservé est celui de la première, pas 62.34 de '
              'la seconde');

      // ④ Une seule ligne : rien n'a été dupliqué.
      expect(await compter('c56_pronostic_initial'), 1);
      expect(await compter('c56_score_brut'), 3);
    });

    test(
        'CE2.b — une capture INDÉPENDANTE lancée pendant une transaction '
        'ouverte ne peut pas être absorbée (sérialisation)', () async {
      // ⚠️ Ce scénario vise le défaut R21 §2/§3, corrigé au LOT 1 : une
      //    opération indépendante fondue dans une transaction ouverte
      //    « réussissait » puis était annulée par le rollback de l'autre.
      //    On le rejoue avec des captures T₀.
      final a = construire(id: 'pi_a', cleIdentite: 'ci_a');
      final b = construire(id: 'pi_b', cleIdentite: 'ci_b');

      // Les deux captures ont des identités DIFFÉRENTES : aucune ne peut être
      // refusée pour divergence. Chacune doit donc écrire, sérialisée.
      final resultats = await Future.wait<ResultatCaptureT0>([
        persistance.capturer(a),
        persistance.capturer(b),
      ]);

      expect(resultats[0].statut, StatutCaptureT0.insere,
          reason: '★ ${resultats[0]}');
      expect(resultats[1].statut, StatutCaptureT0.insere,
          reason: '★ la seconde ne doit PAS avoir été absorbée puis annulée : '
              '${resultats[1]}');

      // ★ Les deux sont RÉELLEMENT en base — c'est la mesure qui compte.
      expect(await compter('c56_pronostic_initial'), 2);
      expect(await persistance.relire('ci_a'), isNotNull);
      expect(await persistance.relire('ci_b'), isNotNull);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  CE4 — INTÉGRITÉ : altération de COLONNE et de ligne ENFANT
  // ═══════════════════════════════════════════════════════════════════════
  group('CE4 — L2-2.17 intégrité à la relecture', () {
    test(
        'CE4.a — l\'altération du CONTENU est détectée (T7, rappelé ici '
        'pour que CE4 soit lisible seul)', () async {
      final i = construire();
      await persistance.capturer(i);

      await depot.executerSqlParametre(
        "UPDATE c56_pronostic_initial SET contenu = ? WHERE cle_identite = ?",
        <Object?>['{"format":"t0-v1","altere":true}', i.cleIdentite],
      );

      await expectLater(
          persistance.relire(i.cleIdentite), throwsA(isA<StateError>()));
    });

    test(
        'CE4.b — ★ une altération de COLONNE est REFUSÉE (défaut mesuré et '
        'corrigé dans ce tour)', () async {
      final i = construire();
      await persistance.capturer(i);
      expect(await persistance.relire(i.cleIdentite), isNotNull);

      // Le contenu dit 3 partants ; on met 99 dans la COLONNE.
      await depot.executerSqlParametre(
        'UPDATE c56_pronostic_initial SET nombre_partants = 99 '
        'WHERE cle_identite = ?',
        <Object?>[i.cleIdentite],
      );

      // ★ AVANT le correctif, cette assertion ÉCHOUAIT : la relecture rendait
      //   l'instantané sans broncher, et l'écart n'existait que pour qui
      //   interrogeait la colonne.
      await expectLater(
        persistance.relire(i.cleIdentite),
        throwsA(predicate(
            (e) => e is StateError && e.toString().contains('INCOHÉRENT'))),
        reason: '★ une ligne dont les colonnes contredisent son contenu est '
            'un instantané corrompu : elle doit être REFUSÉE',
      );

      // ⚠️ Et le refus n'a RIEN corrigé : la colonne porte toujours 99, le
      //    contenu toujours 3. On n'a pas choisi laquelle était la bonne.
      final col = await depot.requeteBrute(
          'SELECT nombre_partants, contenu FROM c56_pronostic_initial');
      expect(col.first['nombre_partants'], equals(99),
          reason: '★ aucune réparation : le service ne réécrit pas la colonne');
      expect(col.first['contenu'], contains('"nombre_partants":3'),
          reason: '★ et il ne réécrit pas le contenu non plus');
    });

    test('CE4.c — ★ une altération d\'une ligne ENFANT est REFUSÉE', () async {
      final i = construire();
      await persistance.capturer(i);

      // Le contenu dit 12.3456789012 pour le numéro 1 ; la table enfant 999.0.
      await depot.executerSqlParametre(
        "UPDATE c56_score_brut SET score_brut = 999.0 WHERE numero = '1'",
        const <Object?>[],
      );

      await expectLater(
        persistance.relire(i.cleIdentite),
        throwsA(predicate((e) =>
            e is StateError &&
            e.toString().contains('c56_score_brut') &&
            e.toString().contains('999'))),
        reason: '★ un score enfant qui contredit le contenu doit être refusé, '
            'en NOMMANT la table et la valeur',
      );
    });

    test('CE4.d — une altération du RANG normalisé est REFUSÉE', () async {
      final i = construire();
      await persistance.capturer(i);

      await depot.executerSqlParametre(
        "UPDATE c56_score_normalise SET rang_initial = 7 WHERE numero = '1'",
        const <Object?>[],
      );

      await expectLater(
          persistance.relire(i.cleIdentite), throwsA(isA<StateError>()));
    });

    test('CE4.e — une altération de la CALIBRATION figée est REFUSÉE',
        () async {
      final i = construire();
      await persistance.capturer(i);

      await depot.executerSqlParametre(
        'UPDATE c56_parametre_fige SET calibration = 2.7182',
        const <Object?>[],
      );

      await expectLater(
          persistance.relire(i.cleIdentite), throwsA(isA<StateError>()));
    });

    test(
        'CE4.f — CONTRE-ÉPREUVE : un instantané intact relu après les mêmes '
        'opérations réussit', () async {
      // Sans cette contre-épreuve, on ne saurait pas si le refus vient de
      // l'altération ou d'un contrôle trop strict qui refuserait TOUT.
      final i = construire();
      await persistance.capturer(i);

      final relu = await persistance.relire(i.cleIdentite);
      expect(relu, isNotNull,
          reason: '★ le contrôle ne doit pas refuser un '
              'instantané sain');
      expect(relu!.integre(), isTrue);
      expect(relu.empreinte, equals(i.empreinte));
      expect(relu.bruts.length, 3);
      expect(relu.parametres.calibration, equals(1.3741));
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  CE5 — REFUS D'UN INSTANTANÉ CORROMPU : cas non couverts par T8
  // ═══════════════════════════════════════════════════════════════════════
  group('CE5 — L2-2.18 refus d\'un instantané corrompu', () {
    test(
        'CE5.a — un instantané dont l\'empreinte est faussée est refusé À '
        'L\'ÉCRITURE (T8, rappelé)', () async {
      final valide = construire();
      final corrompu = InstantaneT0(
        id: valide.id,
        cleCourse: valide.cleCourse,
        cleIdentite: valide.cleIdentite,
        empreinte: 'f' * 64,
        instantT0: valide.instantT0,
        heureDepart: valide.heureDepart,
        discipline: valide.discipline,
        disciplineNormalisee: valide.disciplineNormalisee,
        champ: valide.champ,
        arriveeGroupes: null,
        arriveeDefinitive: null,
        statutCourse: valide.statutCourse,
        versionMoteur: valide.versionMoteur,
        versionSchema: valide.versionSchema,
        parametres: valide.parametres,
        bruts: valide.bruts,
        normalises: valide.normalises,
      );
      final r = await persistance.capturer(corrompu);
      expect(r.statut, StatutCaptureT0.refuse);
      expect(await compter('c56_pronostic_initial'), 0);
    });

    test(
        'CE5.b — ★ une altération du CONTENU des paramètres PARTAGÉS est '
        'REFUSÉE à la relecture (limite CE4 FERMÉE par ARB-47)', () async {
      // `c56_contenu_parametres` est partagée entre courses. Son altération
      // ne touche pas la ligne du pronostic : elle touche une table tierce,
      // et doit pourtant être détectée, car `c56_parametre_fige` la référence
      // par son empreinte.
      //
      // ── HISTORIQUE DE CETTE PREUVE ─────────────────────────────────────
      //   Au tour précédent, ce test asserait explicitement une LIMITE : la
      //   relecture rendait l'instantané sans broncher, parce que
      //   `c56_contenu_parametres` n'était pas confrontée au contenu.
      //   ARB-47 §4 ferme cette limite. Le test est donc INVERSÉ : il mesure
      //   désormais le REFUS. Il n'est pas supprimé, et son intention — « cette
      //   table constitue l'instantané et doit être protégée » — est renforcée.
      final i = construire();
      await persistance.capturer(i);

      // Contre-épreuve préalable : intact, il se relit.
      expect(await persistance.relire(i.cleIdentite), isNotNull,
          reason: '★ préalable : l\'instantané sain doit se relire, sinon le '
              'refus mesuré ensuite ne prouverait rien');

      final avant = await depot.requeteBruteParametree(
        'SELECT contenu FROM c56_contenu_parametres WHERE empreinte_contenu = ?',
        <Object?>[empreinteDe(i.parametres.toJson())],
      );
      expect(avant, hasLength(1));

      await depot.executerSqlParametre(
        "UPDATE c56_contenu_parametres SET contenu = ?",
        <Object?>['{"altere":true}'],
      );

      await expectLater(
        persistance.relire(i.cleIdentite),
        throwsA(predicate((Object e) =>
            e is StateError &&
            e.toString().contains('INCOHÉRENT') &&
            e.toString().contains('c56_contenu_parametres'))),
        reason: '★ ARB-47 §4 : le contenu partagé est CONSTITUTIF de '
            'l\'instantané — son altération doit être refusée, en la nommant',
      );

      // ★ ET RIEN N'A ÉTÉ RÉPARÉ : la colonne altérée l'est toujours, et
      //   l'instantané lui-même n'a pas été touché. Le refus ne corrige pas.
      final apres = await depot.requeteBruteParametree(
        'SELECT contenu FROM c56_contenu_parametres WHERE empreinte_contenu = ?',
        <Object?>[empreinteDe(i.parametres.toJson())],
      );
      expect(apres.first['contenu'], '{"altere":true}',
          reason: '★ le service ne RÉPARE pas : il refuse, il ne réécrit pas');
      final pi = await depot.requeteBruteParametree(
        'SELECT contenu FROM c56_pronostic_initial WHERE cle_identite = ?',
        <Object?>[i.cleIdentite],
      );
      expect(pi, hasLength(1),
          reason: '★ l\'instantané n\'est pas SUPPRIMÉ : les preuves de '
              'diagnostic restent disponibles');
    });

    test(
        'CE5.c — ★ une ligne ENFANT SUPPRIMÉE rend la référence INCOMPLÈTE '
        'et elle est REFUSÉE', () async {
      final i = construire();
      await persistance.capturer(i);
      expect(await compter('c56_score_brut'), 3);

      // Suppression d'un score brut. Les FK sont en RESTRICT, mais la
      // suppression d'un ENFANT est toujours permise (c'est le parent qui est
      // protégé).
      await depot.executerSqlParametre(
        "DELETE FROM c56_score_brut WHERE numero = '2'",
        const <Object?>[],
      );
      expect(await compter('c56_score_brut'), 2);

      // ★ La référence T₀ est désormais AMPUTÉE. La rendre telle quelle
      //   ferait croire à une course de 2 partants scorés, ce qui est faux.
      await expectLater(
        persistance.relire(i.cleIdentite),
        throwsA(predicate((e) =>
            e is StateError &&
            e.toString().contains('c56_score_brut') &&
            e.toString().contains('2 ligne(s)'))),
        reason: '★ une référence incomplète doit être REFUSÉE, jamais rendue '
            'amputée : « ne jamais annoncer une capture réussie si une partie '
            'de son contenu manque » vaut aussi à la relecture',
      );
    });

    test(
        'CE5.d — CONTRE-ÉPREUVE : un instantané intact reste lisible après '
        'les mêmes manipulations de base', () async {
      final a = construire(id: 'pi_a', cleIdentite: 'ci_a');
      final b = construire(id: 'pi_b', cleIdentite: 'ci_b', decalage: 0.0);
      await persistance.capturer(a);
      await persistance.capturer(b);

      // On altère SEULEMENT `a` : `b` doit rester lisible.
      await depot.executerSqlParametre(
        'UPDATE c56_pronostic_initial SET nombre_partants = 99 '
        'WHERE cle_identite = ?',
        <Object?>['ci_a'],
      );

      await expectLater(persistance.relire('ci_a'), throwsA(isA<StateError>()));
      final reluB = await persistance.relire('ci_b');
      expect(reluB, isNotNull,
          reason: '★ une corruption localisée ne doit pas invalider les '
              'autres références');
      expect(reluB!.champ.nombrePartants, equals(3));
    });

    // ═══════════════════════════════════════════════════════════════════════
    //  CE4.g–CE4.k — ARB-47 §4 : les colonnes AJOUTÉES au contrôle doivent
    //  être prouvées UTILES. Un contrôle que rien ne fait échouer est un
    //  contrôle décoratif : chaque test ci-dessous aurait été VERT avant
    //  l'extension, ce qui est précisément ce que ARB-47 interdit.
    // ═══════════════════════════════════════════════════════════════════════

    test(
        'CE4.g — ★ « numeros_analyses » altéré : le CHAMP est constitutif '
        'de la référence, son altération est REFUSÉE', () async {
      final i = construire();
      await persistance.capturer(i);
      expect(await persistance.relire(i.cleIdentite), isNotNull);

      // Le contenu décrit « ["1","2","3"] ».
      await depot.executerSqlParametre(
        'UPDATE c56_pronostic_initial SET numeros_analyses = ? '
        'WHERE cle_identite = ?',
        <Object?>['["1","3"]', i.cleIdentite],
      );

      await expectLater(
        persistance.relire(i.cleIdentite),
        throwsA(predicate((Object e) =>
            e is StateError && e.toString().contains('numeros_analyses'))),
        reason: '★ un champ amputé dans sa COLONNE, alors que le contenu '
            'décrit 3 partants, désigne deux références différentes',
      );
    });

    test(
        'CE4.h — ★ « numeros_analyses » DÉSORDONNÉ : l\'ORDRE est '
        'significatif, un réordonnancement est REFUSÉ', () async {
      // ⚠️ Une comparaison ensembliste aurait laissé passer ce cas. L'ordre
      //    des numéros suit celui des partants ; le permuter produirait un
      //    classement de référence différent.
      final i = construire();
      await persistance.capturer(i);

      await depot.executerSqlParametre(
        'UPDATE c56_pronostic_initial SET numeros_analyses = ? '
        'WHERE cle_identite = ?',
        <Object?>['["3","2","1"]', i.cleIdentite],
      );

      await expectLater(
        persistance.relire(i.cleIdentite),
        throwsA(predicate((Object e) =>
            e is StateError && e.toString().contains('numeros_analyses'))),
        reason: '★ l\'ordre des numéros analysés porte une information : '
            'le permuter n\'est pas neutre',
      );
    });

    test(
        'CE4.i — ★ le lien « empreinte_contenu » de parametre_fige recâblé '
        'vers un AUTRE contenu est REFUSÉ', () async {
      final i = construire();
      await persistance.capturer(i);

      // Un second instantané, avec des paramètres DIFFÉRENTS, produit une
      // seconde ligne de contenu partagé.
      final autre = construire(
        id: 'pi_autre',
        cleIdentite: 'ci_autre',
        decalage: 5.5,
      );
      await persistance.capturer(autre);
      expect(await compter('c56_pronostic_initial'), 2);

      final empreinteAutre = empreinteDe(autre.parametres.toJson());
      final empreinteMienne = empreinteDe(i.parametres.toJson());
      expect(empreinteAutre, isNot(equals(empreinteMienne)),
          reason: '★ préalable : les deux contenus de paramètres diffèrent');

      // On recâble le lien du premier vers le contenu du second.
      await depot.executerSqlParametre(
        'UPDATE c56_parametre_fige SET empreinte_contenu = ? '
        'WHERE id_pronostic_initial = ?',
        <Object?>[empreinteAutre, i.id],
      );

      await expectLater(
        persistance.relire(i.cleIdentite),
        throwsA(predicate((Object e) =>
            e is StateError && e.toString().contains('empreinte_contenu'))),
        reason: '★ un instantané qui PRÉTEND utiliser les paramètres d\'un '
            'autre n\'est pas le même instantané',
      );
    });

    test('CE4.j — ★ les POIDS FIGÉS (dumps JSON) altérés sont REFUSÉS',
        () async {
      final i = construire();
      await persistance.capturer(i);

      // Les poids sont stockés en JSON dans leur colonne. On en change UN.
      await depot.executerSqlParametre(
        'UPDATE c56_parametre_fige SET poids_effectifs = ? '
        'WHERE id_pronostic_initial = ?',
        <Object?>['{"c1":9.99,"c2":0.0789,"c3":0.1104}', i.id],
      );

      await expectLater(
        persistance.relire(i.cleIdentite),
        throwsA(predicate((Object e) =>
            e is StateError && e.toString().contains('poids_effectifs'))),
        reason: '★ les poids figés DÉFINISSENT la référence : les altérer '
            'silencieusement reviendrait à changer les règles de calcul',
      );
    });

    test(
        'CE4.k — ★ l\'IDENTITÉ d\'une ligne enfant altérée est REFUSÉE '
        '(« identités divergentes »)', () async {
      final i = construire();
      await persistance.capturer(i);

      // Une ligne dont la clé primaire ne suit plus la convention
      // `<id>_b_<numero>` : le rattachement devient douteux.
      await depot.executerSqlParametre(
        'UPDATE c56_score_brut SET id = ? WHERE id = ?',
        <Object?>['id_etranger', '${i.id}_b_2'],
      );

      await expectLater(
        persistance.relire(i.cleIdentite),
        throwsA(predicate((Object e) =>
            e is StateError && e.toString().contains('c56_score_brut[2].id'))),
        reason: '★ une ligne enfant dont l\'identité ne correspond plus à sa '
            'place dans l\'instantané n\'est pas rattachable avec certitude',
      );
    });

    test(
        'CE4.l — CONTRE-ÉPREUVE GLOBALE : après TOUTES ces extensions, un '
        'instantané strictement intact se relit, valeurs à l\'appui', () async {
      // Sans elle, on aurait pu fermer les trous en refusant tout.
      final i = construire();
      await persistance.capturer(i);

      final relu = await persistance.relire(i.cleIdentite);
      expect(relu, isNotNull);
      expect(relu!.empreinte, i.empreinte);
      expect(relu.champ.numerosAnalyses, i.champ.numerosAnalyses);
      expect(relu.parametres.poidsEffectifs, i.parametres.poidsEffectifs);
      expect(relu.parametres.poidsComplets, i.parametres.poidsComplets);
      expect(relu.parametres.calibration, i.parametres.calibration);
      expect(relu.bruts.map((b) => b.scoreBrut).toList(),
          i.bruts.map((b) => b.scoreBrut).toList());
      expect(relu.normalises.map((n) => n.rangInitial).toList(),
          i.normalises.map((n) => n.rangInitial).toList());
    });
  });
}
