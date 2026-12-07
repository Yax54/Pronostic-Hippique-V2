// ═══════════════════════════════════════════════════════════════════════════
//  LOT 2 / É2 — L2-2.3, L2-2.4, L2-2.5, L2-2.13 → L2-2.18
//  PREUVES DE PERSISTANCE TRANSACTIONNELLE T₀
//
//  ── CE QUE CE FICHIER DOIT DÉMONTRER ────────────────────────────────────
//
//    T1  L2-2.3   écriture des 4+1 tables en UNE SEULE transaction
//    T2  L2-2.13  aucune écriture partielle : échec ⇒ zéro ligne conservée
//    T3  L2-2.4   immuabilité : le premier instantané gagne, jamais remplacé
//    T4  L2-2.15  concurrence : deux captures simultanées ⇒ exactement une
//    T5  L2-2.4   idempotence : répétition reconnue, distincte d'une divergence
//    T6  L2-2.16  redémarrage : survit à fermeture/réouverture
//    T7  L2-2.17  intégrité : empreinte vérifiée à la relecture
//    T8  L2-2.18  refus d'un instantané corrompu (jamais utilisé)
//    T9  L2-2.5   NON-CONTAMINATION : aucun apprentissage, aucun poids, ELO
//    T10 unicité de `cle_identite` réellement appliquée par le moteur
//    T11 correspondance EXACTE des scores, paramètres et identités
//
//  ── PRINCIPE DE MESURE ─────────────────────────────────────────────────
//
//  Chaque preuve compare contre des ATTENDUS EXPLICITES construits ici, jamais
//  contre ce que la base rend après coup : comparer la base à elle-même serait
//  tautologique et ne démontrerait rien.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart'
    show ScoresCriteres;
import 'package:pronostic_hippique/services/instantane_t0.dart';
import 'package:pronostic_hippique/services/persistance_t0.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Construit un instantané T₀ COHÉRENT (empreinte calculée depuis le contenu).
///
/// Les valeurs sont choisies NON RONDES et DISTINCTES : une recopie qui
/// décalerait une colonne produirait une incohérence visible, pas un silence.
InstantaneT0 construire({
  String id = 'pi_t1',
  String cleIdentite = 'ci_aaaa1111bbbb2222',
  String cleCourse = 'co_aaaa1111bbbb2222',
  double decalage = 0,
  String discipline = 'Trot Attelé',
  int nombrePartants = 3,
  int normalisationEffectuee = 1,
  double calibration = 1.3741,
}) {
  final numeros = List<String>.generate(nombrePartants, (i) => '${i + 1}');
  final instant = DateTime.utc(2026, 3, 17, 9, 41, 7, 123);

  final brut0 = 12.3456789012 + decalage;
  final parametres = ParametresFigesT0(
    poidsEffectifs: <String, double>{'c1': 0.0623, 'c2': 0.0789, 'c3': 0.1104},
    poidsComplets: <String, dynamic>{'c1': 0.0623, 'c2': 0.0789, 'c3': 0.1104},
    calibration: calibration,
    minS: 11.111111 + decalage,
    maxS: 98.7654321 + decalage,
    rangeS: 87.6543210,
    ratioNorme: 3.14159265,
    normalisationEffectuee: normalisationEffectuee,
    motifSortie: normalisationEffectuee == 1 ? null : 'range <= 1.0',
  );

  final bruts = <ScoreBrutT0>[
    for (var i = 0; i < nombrePartants; i++)
      ScoreBrutT0(
        numero: numeros[i],
        scoreBrut: i == 0 ? brut0 : 40.0 + i * 7.31 + decalage,
        // ★ Les 7 critères REQUIS sont renseignés avec des valeurs NON RONDES
        //   et distinctes par numéro : un décalage de colonne serait visible.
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
        scoreNormalise: (100.0 - i * 13.7),
        rangInitial: i + 1,
      ),
  ];

  // L'empreinte est CALCULÉE, jamais inventée : `integre()` doit être vrai
  // pour que la capture soit acceptée, et c'est ce qui rend T8 non trivial.
  final provisoire = InstantaneT0(
    id: id,
    cleCourse: cleCourse,
    cleIdentite: cleIdentite,
    empreinte: '',
    instantT0: instant,
    heureDepart: DateTime.utc(2026, 3, 17, 14, 45),
    discipline: discipline,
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
    cleCourse: cleCourse,
    cleIdentite: cleIdentite,
    empreinte: provisoire.calculerEmpreinte(),
    instantT0: instant,
    heureDepart: provisoire.heureDepart,
    discipline: discipline,
    disciplineNormalisee: 'provisoire'.isEmpty
        ? 'trot_attele'
        : 'trot_attele',
    champ: provisoire.champ,
    arriveeGroupes: null,
    arriveeDefinitive: null,
    statutCourse: 'programmee',
    versionMoteur: 'ia-pronostic-v9.93',
    versionSchema: 6,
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
    racine = Directory.systemTemp.createTempSync('l2_t0_');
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
  //  T1 — L2-2.3 : les 4+1 tables écrites, en UNE transaction
  // ═══════════════════════════════════════════════════════════════════════
  test('T1 — une capture écrit les 4+1 tables, et le dit', () async {
    final instantane = construire();
    expect(instantane.integre(), isTrue,
        reason: '★ préalable : la fixture doit être cohérente, sinon T1 '
            'mesurerait un refus et non une écriture');

    final r = await persistance.capturer(instantane);

    expect(r.statut, StatutCaptureT0.insere, reason: '★ $r');
    expect(r.aEcrit, isTrue);

    // ★ Attendus EXPLICITES, pas des relectures comparées à elles-mêmes.
    expect(await compter('c56_pronostic_initial'), 1);
    expect(await compter('c56_parametre_fige'), 1);
    expect(await compter('c56_score_brut'), 3,
        reason: '★ 3 partants ⇒ 3 scores bruts');
    expect(await compter('c56_score_normalise'), 3,
        reason: '★ 3 partants ⇒ 3 scores normalisés');
    expect(await compter('c56_contenu_parametres'), 1);

    // Le nombre de lignes ANNONCÉ doit correspondre au nombre réellement écrit.
    expect(
      r.lignesEcrites,
      1 + 1 + 1 + 3 + 3,
      reason: '★ le compte annoncé doit être le compte réel : annoncer une '
          'capture partielle comme complète est précisément ce qui est interdit',
    );
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T11 — correspondance EXACTE des scores, paramètres et identités
  // ═══════════════════════════════════════════════════════════════════════
  test('T11 — les valeurs stockées sont EXACTEMENT celles de l\'instantané',
      () async {
    final instantane = construire();
    await persistance.capturer(instantane);
    final relu = await persistance.relire(instantane.cleIdentite);

    expect(relu, isNotNull, reason: '★ la relecture doit rendre l\'instantané');

    // Identité et course : conservation à l'identique.
    expect(relu!.id, instantane.id);
    expect(relu.cleCourse, instantane.cleCourse);
    expect(relu.cleIdentite, instantane.cleIdentite);
    expect(relu.empreinte, instantane.empreinte);
    expect(relu.discipline, instantane.discipline);
    expect(relu.disciplineNormalisee, instantane.disciplineNormalisee);
    expect(relu.versionMoteur, instantane.versionMoteur);
    expect(relu.instantT0.toUtc(), instantane.instantT0.toUtc());

    // Paramètres : valeurs NON RONDES, comparées exactement.
    expect(relu.parametres.calibration, 1.3741);
    expect(relu.parametres.ratioNorme, 3.14159265);
    expect(relu.parametres.minS, 11.111111);
    expect(relu.parametres.maxS, 98.7654321);
    expect(relu.parametres.rangeS, 87.6543210);
    expect(relu.parametres.normalisationEffectuee, 1);

    // Scores bruts : le PREMIER score est la valeur sensible. Elle est
    // comparée EXACTEMENT, pas avec une tolérance : une perte de précision
    // à l'écriture serait un défaut silencieux.
    expect(relu.bruts.first.scoreBrut, 12.3456789012);

    // Scores normalisés : rangs et valeurs.
    expect(relu.normalises.length, 3);
    expect(relu.normalises.first.rangInitial, 1);
    expect(relu.normalises.first.scoreNormalise, 100.0);

    // ★ Contrôle par les TABLES, pas seulement par le modèle : le modèle
    //   pourrait relire son propre JSON sans que les tables soient justes.
    final brut = await depot.requeteBrute(
      "SELECT score_brut FROM c56_score_brut WHERE numero = '1'",
    );
    expect(brut.first['score_brut'], 12.3456789012);

    final pf = await depot.requeteBrute(
      'SELECT calibration, normalisation_effectuee FROM c56_parametre_fige',
    );
    expect(pf.first['calibration'], 1.3741);
    expect(pf.first['normalisation_effectuee'], 1);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T3 — L2-2.4 : immuabilité — le premier instantané gagne
  // ═══════════════════════════════════════════════════════════════════════
  test('T3 — une actualisation ultérieure NE remplace PAS le premier instantané',
      () async {
    final premier = construire(decalage: 0);
    final r1 = await persistance.capturer(premier);
    expect(r1.statut, StatutCaptureT0.insere);

    // Même identité, contenu DIFFÉRENT (scores décalés) : c'est une
    // actualisation ultérieure, exactement ce que T₀ doit repousser.
    final actualisation = construire(decalage: 5.5);
    final r2 = await persistance.capturer(actualisation);

    expect(
      r2.statut,
      StatutCaptureT0.divergenceIdentite,
      reason: '★ une actualisation de même identité et de contenu différent '
          'doit être DÉTECTÉE comme divergence, pas acceptée : $r2',
    );
    expect(r2.aEcrit, isFalse, reason: '★ rien ne doit avoir été écrit');
    expect(r2.empreinteExistante, premier.empreinte);
    expect(r2.diagnostic, isNotNull);
    expect(r2.diagnostic, contains('PREMIER instantané'), reason: '★ ${r2.diagnostic}');

    // ★ La valeur d'origine est INTACTE, vérifiée par la table.
    final reste = await depot.requeteBrute(
      'SELECT id, empreinte, contenu FROM c56_pronostic_initial',
    );
    expect(reste, hasLength(1), reason: '★ aucune ligne ajoutée');
    expect(reste.first['id'], premier.id,
        reason: '★ le premier instantané est TOUJOURS celui en base');
    expect(reste.first['empreinte'], premier.empreinte);

    final brut = await depot.requeteBrute(
      "SELECT score_brut FROM c56_score_brut WHERE numero = '1'",
    );
    expect(brut.first['score_brut'], 12.3456789012,
        reason: '★ le score d\'origine n\'a pas été réécrit par l\'actualisation');

    expect(await compter('c56_score_brut'), 3,
        reason: '★ aucun score de l\'actualisation n\'a été ajouté');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T5 — L2-2.4 : idempotence — répétition ≠ divergence
  // ═══════════════════════════════════════════════════════════════════════
  test('T5 — une RÉPÉTITION à l\'identique est reconnue idempotente', () async {
    final instantane = construire();
    final r1 = await persistance.capturer(instantane);
    final r2 = await persistance.capturer(instantane);

    expect(r1.statut, StatutCaptureT0.insere);
    expect(
      r2.statut,
      StatutCaptureT0.dejaPresent,
      reason: '★ même identité ET même contenu ⇒ RÉPÉTITION, pas divergence. '
          'Le statut doit distinguer les deux : $r2',
    );
    expect(r2.aEcrit, isFalse);
    expect(r2.empreinteExistante, instantane.empreinte);

    // ★ Aucun doublon : la répétition n'a rien ajouté.
    expect(await compter('c56_pronostic_initial'), 1);
    expect(await compter('c56_score_brut'), 3);
    expect(await compter('c56_parametre_fige'), 1);

    // ★ Et la répétition n'a pas écrasé : contenu toujours identique.
    final relu = await persistance.relire(instantane.cleIdentite);
    expect(relu!.empreinte, instantane.empreinte);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T10 — unicité de `cle_identite` réellement appliquée par le MOTEUR
  // ═══════════════════════════════════════════════════════════════════════
  test('T10 — le MOTEUR refuse un doublon d\'identité inséré DIRECTEMENT',
      () async {
    await persistance.capturer(construire());

    // ⚠️ Écriture qui CONTOURNE le service : c'est le seul moyen de vérifier
    //    que l'unicité est portée par le SCHÉMA et pas seulement par le code
    //    Dart. Un service correct sur un schéma permissif ne prouverait rien.
    await expectLater(
      depot.executerSqlParametre(
        'INSERT INTO c56_pronostic_initial '
        '(id, cle_course, cle_identite, empreinte, instant_t0, discipline, '
        ' discipline_normalisee, nombre_partants, numeros_analyses, '
        ' version_moteur, version_schema, contenu, version_contenu, cree_le) '
        'VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?)',
        <Object?>[
          'pi_autre',
          'co_autre',
          'ci_aaaa1111bbbb2222', // ← identité DÉJÀ prise
          'empreinte_autre',
          '2026-03-17T09:41:07.123Z',
          'Trot Attelé',
          'trot_attele',
          3,
          '["1","2","3"]',
          'ia-pronostic-v9.93',
          6,
          '{}',
          't0-v1',
          '2026-03-17T09:41:07.123Z',
        ],
      ),
      throwsA(isA<Object>()),
      reason: '★ le schéma v6 doit REFUSER le doublon de cle_identite. Si '
          'cette insertion passe, la contrainte UNIQUE est décorative.',
    );

    // ★ Contre-épreuve : une identité DISTINCTE passe. Sans elle, un refus
    //   inconditionnel ferait passer ce test sans rien démontrer.
    final autre = construire(
      id: 'pi_autre_ok',
      cleIdentite: 'ci_cccc3333dddd4444',
      cleCourse: 'co_cccc3333dddd4444',
      decalage: 11.0,
    );
    final r = await persistance.capturer(autre);
    expect(r.statut, StatutCaptureT0.insere,
        reason: '★ une identité distincte doit être ACCEPTÉE : $r');
    expect(await compter('c56_pronostic_initial'), 2);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T2 — L2-2.13 : aucune écriture partielle
  // ═══════════════════════════════════════════════════════════════════════
  test('T2 — un échec EN COURS d\'écriture ne laisse AUCUNE ligne', () async {
    // ── Montage du piège, FK VALIDE ────────────────────────────────────────
    //
    //   ⚠️ Première tentative de montage, REJETÉE par le moteur et conservée
    //      ici comme leçon : insérer `c56_score_brut` avec un
    //      `id_pronostic_initial` inexistant viole la FK (code 787). Le piège
    //      ne pouvait donc pas être posé ainsi. On part d'une capture RÉELLE,
    //      puis on pose le piège sous cette identité valide.
    final temoin = construire(id: 'pi_temoin', cleIdentite: 'ci_temoin');
    await persistance.capturer(temoin);

    final basePi = await compter('c56_pronostic_initial');
    final basePf = await compter('c56_parametre_fige');
    final baseNorm = await compter('c56_score_normalise');
    final baseBrut = await compter('c56_score_brut');
    final baseContenu = await compter('c56_contenu_parametres');
    expect(basePi, 1, reason: '★ témoin présent avant le piège');

    // Le piège : un score brut dont l'id sera réutilisé par la capture qui
    // va échouer. FK satisfaite (id_pronostic_initial = pi_temoin, qui existe).
    await depot.executerSqlParametre(
      'INSERT INTO c56_score_brut '
      '(id, id_pronostic_initial, numero, score_brut, cree_le) '
      'VALUES (?,?,?,?,?)',
      <Object?>['pi_echec_b_1', 'pi_temoin', '99', 1.0, '2026-01-01'],
    );
    expect(await compter('c56_score_brut'), baseBrut + 1);

    // La capture qui échoue : son premier score brut s'appelle
    // « pi_echec_b_1 », déjà pris ⇒ collision de clé primaire APRÈS que
    // contenu_parametres, pronostic_initial et parametre_fige ont été écrits.
    final piege = construire(id: 'pi_echec', cleIdentite: 'ci_echec');
    late Object? leve;
    leve = null;
    try {
      await persistance.capturer(piege);
    } catch (e) {
      leve = e;
    }

    expect(leve, isNotNull,
        reason: '★ l\'écriture doit ÉCHOUER, pas réussir silencieusement');

    // ★ MESURE CENTRALE : rien de la capture n'a survécu.
    expect(
      await compter('c56_pronostic_initial'),
      basePi,
      reason: '★ le pronostic « pi_echec » doit avoir été ANNULÉ : le compte '
          'reste celui du témoin',
    );
    expect(
      await compter('c56_parametre_fige'),
      basePf,
      reason: '★ les paramètres figés de la capture doivent avoir été ANNULÉS',
    );
    expect(
      await compter('c56_score_normalise'),
      baseNorm,
      reason: '★ aucun score normalisé de la capture ne doit subsister',
    );
    expect(
      await compter('c56_score_brut'),
      baseBrut + 1,
      reason: '★ seul le PIÈGE subsiste ; les scores de la capture ont été '
          'annulés',
    );
    expect(
      await compter('c56_contenu_parametres'),
      baseContenu,
      reason: '★ AUCUN contenu de paramètres de la capture : c\'est la '
          'PREMIÈRE écriture de la transaction, donc la preuve que '
          'l\'annulation remonte bien jusqu\'au début de l\'unité de travail',
    );

    // ★ Et l'annulation n'a rien cassé : le témoin est toujours lisible.
    final relu = await persistance.relire(temoin.cleIdentite);
    expect(relu, isNotNull, reason: '★ le témoin reste intact après rollback');
    expect(relu!.bruts.first.scoreBrut, 12.3456789012);

    final integrite = await depot.requeteBrute('PRAGMA integrity_check');
    expect(integrite.first.values.first, 'ok');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T6 — L2-2.16 : survit à la fermeture / réouverture
  // ═══════════════════════════════════════════════════════════════════════
  test('T6 — l\'instantané SURVIT à la fermeture et à la réouverture',
      () async {
    final instantane = construire();
    await persistance.capturer(instantane);
    await depot.fermer();

    // Réouverture : NOUVELLE instance de dépôt, comme au redémarrage de l'app.
    final depot2 = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
    await depot2.ouvrir();
    final persistance2 = PersistanceT0(depot2);

    final relu = await persistance2.relire(instantane.cleIdentite);
    expect(relu, isNotNull,
        reason: '★ un instantané qui ne survit pas à la réouverture n\'est '
            'pas une persistance');
    expect(relu!.empreinte, instantane.empreinte);
    expect(relu.bruts.first.scoreBrut, 12.3456789012);

    // ★ Et il reste le PREMIER : une actualisation après redémarrage est
    //   toujours repoussée.
    final apres = await persistance2.capturer(construire(decalage: 9.9));
    expect(apres.statut, StatutCaptureT0.divergenceIdentite,
        reason: '★ après redémarrage, l\'immuabilité tient toujours');

    await depot2.fermer();
    // Le tearDown refermera `depot` : on le rouvre pour qu'il soit cohérent.
    depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
    await depot.ouvrir();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T8 — L2-2.18 : un instantané CORROMPU est refusé
  // ═══════════════════════════════════════════════════════════════════════
  test('T8 — un instantané dont l\'empreinte est FAUSSÉE est REFUSÉ', () async {
    // On fabrique un instantané cohérent puis on lui substitue une empreinte
    // arbitraire : c'est exactement une altération.
    final valide = construire();
    final corrompu = InstantaneT0(
      id: valide.id,
      cleCourse: valide.cleCourse,
      cleIdentite: valide.cleIdentite,
      empreinte: 'f' * 64, // ← ne correspond pas au contenu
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
    expect(corrompu.integre(), isFalse, reason: '★ préalable : altéré');

    final r = await persistance.capturer(corrompu);
    expect(r.statut, StatutCaptureT0.refuse, reason: '★ $r');
    expect(r.aEcrit, isFalse);
    expect(r.diagnostic, contains('CORROMPU'));

    // ★ Aucune ligne : un instantané corrompu ne doit JAMAIS servir de
    //   référence, donc jamais être stocké.
    expect(await compter('c56_pronostic_initial'), 0);
    expect(await compter('c56_score_brut'), 0);

    // ★ Contre-épreuve : le MÊME instantané, non altéré, est accepté.
    final ok = await persistance.capturer(valide);
    expect(ok.statut, StatutCaptureT0.insere,
        reason: '★ le refus doit tenir à l\'altération, pas au contenu');
  });

  test('T8b — un instantané SANS score est refusé (capture incomplète)',
      () async {
    final vide = construire(nombrePartants: 0);
    final r = await persistance.capturer(vide);
    expect(r.statut, StatutCaptureT0.refuse);
    expect(r.diagnostic, contains('INCOMPLET'));
    expect(await compter('c56_pronostic_initial'), 0);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T7 — L2-2.17 : intégrité vérifiée à la RELECTURE
  // ═══════════════════════════════════════════════════════════════════════
  test('T7 — une corruption APRÈS écriture est détectée à la relecture',
      () async {
    final instantane = construire();
    await persistance.capturer(instantane);

    // Relecture saine : passe.
    expect(await persistance.relire(instantane.cleIdentite), isNotNull);

    // Corruption du CONTENU en base, sans toucher la colonne d'empreinte.
    // C'est exactement un disque qui rend des octets différents, ou une
    // édition manuelle.
    await depot.executerSqlParametre(
      "UPDATE c56_pronostic_initial SET contenu = ? WHERE cle_identite = ?",
      <Object?>['{"format":"t0-v1","altere":true}', instantane.cleIdentite],
    );

    await expectLater(
      persistance.relire(instantane.cleIdentite),
      throwsA(isA<Object>()),
      reason: '★ un contenu corrompu ne doit PAS être rendu comme valide : '
          'le service doit refuser, pas renvoyer null en silence',
    );
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T4 — L2-2.15 : deux captures SIMULTANÉES ⇒ exactement une
  // ═══════════════════════════════════════════════════════════════════════
  test('T4 — deux captures simultanées produisent EXACTEMENT une ligne',
      () async {
    final a = construire();
    final b = construire(); // identique : deux tentatives de la même capture

    final resultats = await Future.wait<ResultatCaptureT0>(<Future<ResultatCaptureT0>>[
      persistance.capturer(a),
      persistance.capturer(b),
    ]);

    final ecrites =
        resultats.where((r) => r.statut == StatutCaptureT0.insere).length;
    final deja = resultats
        .where((r) => r.statut == StatutCaptureT0.dejaPresent)
        .length;

    expect(
      ecrites,
      1,
      reason: '★ exactement UNE capture doit avoir écrit. Résultats : '
          '${resultats.map((r) => r.statut.name).toList()}',
    );
    expect(deja, 1,
        reason: '★ l\'autre doit être reconnue comme répétition idempotente, '
            'jamais comme une seconde écriture');

    // ★ Mesure en base, pas seulement dans les résultats retournés.
    expect(await compter('c56_pronostic_initial'), 1);
    expect(await compter('c56_score_brut'), 3);
    expect(await compter('c56_parametre_fige'), 1);
    expect(await compter('c56_contenu_parametres'), 1);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T9 — L2-2.5 : NON-CONTAMINATION de l'IA
  // ═══════════════════════════════════════════════════════════════════════
  test('T9 — la persistance T₀ n\'entraîne, ne recalcule et ne modifie RIEN',
      () async {
    // ── État AVANT : on photographie les tables d'apprentissage et ELO.
    final tablesApprentissage = <String>[
      'elo_ratings',
      'performances',
      'chevaux',
      'courses',
      'pronostics',
      'bilans',
      'rapports',
    ];
    final avant = <String, int>{};
    for (final t in tablesApprentissage) {
      final existe = await depot.requeteBruteParametree(
        "SELECT COUNT(*) AS n FROM sqlite_master WHERE type='table' AND name = ?",
        <Object?>[t],
      );
      if ((existe.first['n'] as int?) == 1) avant[t] = await compter(t);
    }

    // Une capture réelle.
    await persistance.capturer(construire());
    // Et une capture refusée, qui ne doit pas non plus contaminer.
    await persistance.capturer(
        construire(decalage: 3.3));

    // ── État APRÈS : aucune table d'apprentissage n'a bougé.
    for (final t in avant.keys) {
      expect(
        await compter(t),
        avant[t],
        reason: '★ L2-2.5 : la table d\'apprentissage/historique « $t » a '
            'changé ($avant[t] → ${await compter(t)}). La persistance T₀ '
            'est une DONNÉE DE MESURE : elle ne doit provoquer aucun '
            'apprentissage, aucun recalcul de poids, aucune mise à jour ELO.',
      );
    }

    // ★ Les paramètres capturés sont IMMUABLES : la valeur écrite est celle
    //   de l'instantané, pas une valeur recalculée par le moteur.
    final pf = await depot.requeteBrute(
      'SELECT calibration, poids_effectifs, normalisation_effectuee '
      'FROM c56_parametre_fige',
    );
    expect(pf.first['calibration'], 1.3741,
        reason: '★ la calibration stockée est celle CAPTURÉE, au bit près — '
            'elle n\'a pas été recalculée');
    expect(pf.first['normalisation_effectuee'], 1);

    // ★ Aucune clé d'apprentissage n'a été créée par la capture.
    final cles = await depot.requeteBrute(
      "SELECT cle FROM meta WHERE cle LIKE '%poids%' "
      "OR cle LIKE '%apprentissage%' OR cle LIKE '%calibration%'",
    );
    expect(
      cles,
      isEmpty,
      reason: '★ aucune métadonnée d\'apprentissage ne doit être écrite par '
          'la persistance T₀ (mesuré : ${cles.map((r) => r['cle']).toList()})',
    );
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T9b — L2-2.8 : non-contamination au niveau des PRÉFÉRENCES IA
  // ═══════════════════════════════════════════════════════════════════════
  //
  //  ⚠️ T9 mesure les TABLES. `ia_poids_v3`, `nbMisesAJour` et la calibration
  //     ne vivent PAS en SQLite : ce sont des clés SharedPreferences
  //     (`backup_service.dart:406`). Une capture qui les modifierait ne
  //     changerait AUCUNE table, et T9 ne le verrait pas. Ce test comble
  //     exactement ce trou, et c'est la formulation littérale de L2-2.8.
  test('T9b — ni ia_poids_v3, ni nbMisesAJour, ni la calibration ne bougent',
      () async {
    // État IA de référence, avec des valeurs NON RONDES et reconnaissables.
    const poidsInitial =
        '{"forme":0.0813,"gains":0.0729,"record":0.1104,"nbMisesAJour":347}';
    const calibrationInitiale = '1.3741';
    SharedPreferences.setMockInitialValues(<String, Object>{
      'ia_poids_v3': poidsInitial,
      'calibrationScore': calibrationInitiale,
      'ia_nb_apprentissages': 347,
      'ia_seuil_precision': '0.6180339',
    });

    final prefsAvant = await SharedPreferences.getInstance();
    final empreinteAvant = <String, Object?>{
      for (final k in prefsAvant.getKeys()) k: prefsAvant.get(k),
    };
    expect(empreinteAvant['ia_poids_v3'], poidsInitial,
        reason: '★ préalable : la préférence doit exister AVANT la capture, '
            'sinon « inchangée » serait vrai par vacance');
    expect(empreinteAvant, isNotEmpty);

    // Trois captures : une acceptée, une répétition, une divergence refusée.
    await persistance.capturer(construire());
    await persistance.capturer(construire());
    await persistance.capturer(construire(decalage: 4.4));

    // ★ Aucune clé n'a été ajoutée, retirée, ni modifiée.
    final prefsApres = await SharedPreferences.getInstance();
    final empreinteApres = <String, Object?>{
      for (final k in prefsApres.getKeys()) k: prefsApres.get(k),
    };

    expect(
      empreinteApres.keys.toSet(),
      empreinteAvant.keys.toSet(),
      reason: '★ aucune clé de préférence ne doit apparaître ni disparaître',
    );
    for (final k in empreinteAvant.keys) {
      expect(
        empreinteApres[k],
        empreinteAvant[k],
        reason: '★ la préférence IA « $k » a été MODIFIÉE par la persistance '
            'T₀ : c\'est exactement la contamination que L2-2.5 interdit. '
            'Un instantané est une donnée de mesure, jamais une entrée '
            'd\'apprentissage.',
      );
    }
  });
}
