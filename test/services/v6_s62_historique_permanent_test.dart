// ═══════════════════════════════════════════════════════════════════════════
//  §6.2 — SÉCURISATION DE L'APPRENTISSAGE CUMULATIF ET DU REPLI SUR 600 COURSES
//
//  Ce fichier éprouve les points nommément exigés par la consigne §6.2 :
//    • l'apprentissage cumule les observations historiques SANS LIMITE DE DURÉE ;
//    • la mémoire de travail reste bornée à 600 (limite conservée) ;
//    • l'archive n'est jamais comptée deux fois ;
//    • une archive ILLISIBLE sur une installation NOUVELLE n'est pas une perte ;
//    • une archive ILLISIBLE alors qu'un historique a EXISTÉ est une anomalie,
//      qui doit être TRACÉE et qui doit PRÉSERVER le dernier état valide ;
//    • l'état de la lecture d'archive est OBSERVABLE (plus de repli silencieux).
//
//  Aucune formule, aucun poids, aucun seuil n'est modifié par ce fichier.
// ═══════════════════════════════════════════════════════════════════════════
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/recherche/v6_estimateur.dart';

// ── store en mémoire (même patron que v6_production_test.dart) ─────────────
class _Store extends SharedPreferencesStorePlatform {
  final Map<String, Object> valeurs = <String, Object>{};

  @override
  Future<bool> clear() async {
    valeurs.clear();
    return true;
  }

  @override
  Future<Map<String, Object>> getAll() async => getAllWithParameters(
      GetAllParameters(filter: PreferencesFilter(prefix: 'flutter.')));

  @override
  Future<Map<String, Object>> getAllWithParameters(
      GetAllParameters parameters) async {
    final String prefix = parameters.filter.prefix;
    return <String, Object>{
      for (final MapEntry<String, Object> e in valeurs.entries)
        if (e.key.startsWith(prefix)) e.key: e.value,
    };
  }

  @override
  Future<bool> remove(String key) async {
    valeurs.remove(key);
    return true;
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    valeurs[key] = value;
    return true;
  }

  void semer(String cle, Object v) => valeurs['flutter.$cle'] = v;
  bool contient(String cle) => valeurs.containsKey('flutter.$cle');
  Object? lire(String cle) => valeurs['flutter.$cle'];
}

late _Store store; // ignore: library_private_types_in_public_api

DateTime get dateRef {
  final DateTime n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

String get dateIso => '${dateRef.year.toString().padLeft(4, '0')}-'
    '${dateRef.month.toString().padLeft(2, '0')}-'
    '${dateRef.day.toString().padLeft(2, '0')}';

String get dateDdMMyyyy =>
    '${dateRef.day.toString().padLeft(2, '0')}'
    '${dateRef.month.toString().padLeft(2, '0')}'
    '${dateRef.year}';

ZtCourse courseTest(int n) => ZtCourse(
      numCourse: n,
      anchor: 'c$n',
      nom: 'Prix V6 $n',
      dateStr: dateDdMMyyyy,
      heure: '14:00',
      distance: '2700',
      prix: '50000',
      type: 'Attelé',
      piste: 'Grande piste',
      categorie: 'Course D',
      isQuinte: false,
      pronosticZt: const <int>[],
      partants: <ZtPartant>[],
    );

ZtPartant partant(int num) => ZtPartant(
      numero: '$num',
      nom: 'CHEVAL $num',
      driver: 'DRIVER $num',
      entraineur: 'ENTRAINEUR $num',
      proprietaire: 'PROPRIETAIRE $num',
      gains: '100000',
      record: '1\'12"3',
      musique: '1a2a3a4a5a',
      cote: '${5 + num}',
      ageSexe: '5H',
    );

ScoresCriteres scoresDe(int i) => ScoresCriteres(
      forme: 40.0 + i * 8.0,
      gains: 50.0 + i * 5.0,
      record: 45.0 + i * 7.0,
      cote: 30.0 + i * 10.0,
      constance: 40.0 + i * 6.0,
      victoires: 35.0 + i * 9.0,
      discipline: 50.0,
      distSpec: 40.0 + i * 4.0,
      jockey: 45.0 + i * 5.0,
      repos: 50.0,
      hippo: 50.0,
      entraineur: 50.0,
      elo: 40.0 + i * 6.0,
      terrain: 50.0,
      divergence: 45.0 + i * 3.0,
      poidsRel: 55.0,
      progression: 45.0 + i * 4.0,
      mouvCote: 50.0,
      placeDepart: 50.0 + i * 2.0,
    );

/// Enregistre une course résolue par la voie publique.
Future<bool> enregistrerCourseResolue(
  IaMemoryService mem, {
  required int index,
  List<int> arrivee = const <int>[1, 2, 3, 4, 5],
}) async {
  final String key = 'R${index}C1_$dateIso';
  await mem.enregistrerPronostic(
    courseKey: key,
    course: courseTest(index),
    partantsClasses: <ZtPartant>[for (int i = 1; i <= 5; i++) partant(i)],
    scoresCriteresMap: <String, ScoresCriteres>{
      for (int i = 1; i <= 5; i++) '$i': scoresDe(i),
    },
    confiancePredite: 70.0,
  );
  return mem.enregistrerResultat(courseKey: key, arriveeReelle: arrivee);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    store = _Store();
    SharedPreferencesStorePlatform.instance = store;
    SharedPreferences.resetStatic();
    IaMemoryService.instance.resetPourTest();
  });

  // ══════════════════════════════════════════════════════════════════════════
  //  S62-1 — PAS DE LIMITE DE DURÉE SUR LES OBSERVATIONS RÉSOLUES
  //
  //  DÉFAUT MESURÉ AVANT CORRECTION : `_apprendreV6` filtrait
  //  `age <= _maxPronosticsAge` (90 j) sur des pronostics RÉSOLUS, alors que
  //  cette borne ne gouverne que la purge des pronostics SANS RÉSULTAT
  //  (`_purgerVieuxPronostics` rend `false` dès que `resultatsReels` est vrai).
  //  Une observation résolue de plus de 90 jours était donc silencieusement
  //  écartée du corpus — contraire à « sans limite de durée ».
  // ══════════════════════════════════════════════════════════════════════════
  test('S62-1 — une observation résolue de plus de 90 jours reste dans le corpus',
      () async {
    // Une course ancienne (120 jours) semée directement dans le disque simulé,
    // avec scoresCriteres et arrivée : c'est une observation admissible.
    final DateTime ancienne = dateRef.subtract(const Duration(days: 120));
    final IaPronostic vieux = IaPronostic(
      courseKey: 'R99C1_${ancienne.year}-'
          '${ancienne.month.toString().padLeft(2, '0')}-'
          '${ancienne.day.toString().padLeft(2, '0')}',
      nomCourse: 'COURSE ANCIENNE',
      hippodrome: 'SAINT-CLOUD',
      discipline: 'Plat',
      datePronostic: ancienne,
      scoresIA: const <String, double>{'1': 90.0, '2': 60.0},
      scoresCriteres: <String, ScoresCriteres>{
        for (int i = 1; i <= 5; i++) '$i': scoresDe(i),
      },
      varianceScores: 1.0,
      arriveeReelle: const <int>[1, 2, 3, 4, 5],
      dateResultat: ancienne,
      resultatsReels: true,
      rangFavoriIaDansArrivee: 1,
      nbTop3DansArriveeReelle: 3,
      nbTop5DansArriveeReelle: 3,
      scorePerformance: 80.0,
      diagnosticApprentissage: '',
      confiancePredite: 70.0,
      typePariConseille: 'Gagnant+Placé',
      tauxReussiteAuMoment: null,
      precisionIA: null,
      favoriIaNom: 'CHEVAL 1',
      coteFavoriPmu: 9.0,
      cotesPmuParNumero: const <String, double>{'1': 9.0},
    );

    store.semer(
      'ia_pronostics_v2',
      <String>[json.encode(vieux.toJson())],
    );

    await IaMemoryService.init();
    final IaMemoryService mem = IaMemoryService.instance;

    // TÉMOIN : l'observation est bien chargée ET résolue ET complète.
    final List<IaPronostic> charges = mem.pronostics;
    expect(charges, hasLength(1), reason: 'TÉMOIN : 1 pronostic rechargé');
    expect(charges.first.resultatsReels, isTrue);
    expect(charges.first.scoresCriteres, isNotEmpty);
    expect(charges.first.arriveeReelle, isNotNull);

    // 120 jours > 90 : l'observation ne doit PAS être écartée pour son âge.
    final int ageJours = DateTime.now().difference(ancienne).inDays;
    expect(ageJours, greaterThan(IaMemoryService.maxPronosticsAgePourTest),
        reason: 'TÉMOIN : l\'observation a réellement dépassé la borne d\'âge');

    // On déclenche une estimation : le corpus doit compter cette observation.
    await enregistrerCourseResolue(mem, index: 1);
    await enregistrerCourseResolue(mem, index: 2);

    // 1 ancienne + 2 nouvelles = 3 courses exploitables : c'est le seuil
    // minimal d'estimation. Si l'ancienne était filtrée, il n'y en aurait que
    // 2 et AUCUNE estimation n'aurait eu lieu.
    expect(mem.derniereEstimationV6, isNotNull,
        reason: 'l\'observation de 120 jours doit compter dans le corpus : '
            'sans elle, il n\'y a que 2 courses et aucune estimation');
    expect(mem.derniereEstimationV6!.nbCourses, 3,
        reason: 'corpus attendu = 1 ancienne + 2 nouvelles');
  });

  // ══════════════════════════════════════════════════════════════════════════
  //  S62-2 — LA LIMITE DE MÉMOIRE DE TRAVAIL EST CONSERVÉE (600)
  // ══════════════════════════════════════════════════════════════════════════
  test('S62-2 — la mémoire de travail reste bornée à 600 et la purge d\'âge à 90 j',
      () async {
    await IaMemoryService.init();
    expect(IaMemoryService.maxPronosticsPourTest, 600,
        reason: 'limite de mémoire de travail protégée, inchangée');
    expect(IaMemoryService.maxPronosticsAgePourTest, 90,
        reason: 'borne de purge des pronostics SANS RÉSULTAT, inchangée');
  });

  // ══════════════════════════════════════════════════════════════════════════
  //  S62-3 — L'ÉTAT DE LA LECTURE D'ARCHIVE EST OBSERVABLE
  //
  //  AVANT CORRECTION : `versionsArchiveesAvecResultat()` rendait une `List`
  //  nue, vide aussi bien pour une installation neuve que pour une archive
  //  illisible. L'apprentissage ne pouvait donc pas distinguer les deux, et
  //  retombait sur 600 courses SANS LE DIRE — « repli silencieux ».
  // ══════════════════════════════════════════════════════════════════════════
  test('S62-3 — l\'état de la lecture d\'archive est rendu et conservé pour diagnostic',
      () async {
    await IaMemoryService.init();
    final IaMemoryService mem = IaMemoryService.instance;

    for (int i = 1; i <= 3; i++) {
      await enregistrerCourseResolue(mem, index: i);
    }

    // TÉMOIN : une estimation a eu lieu, donc une lecture d'archive aussi.
    expect(mem.derniereEstimationV6, isNotNull,
        reason: 'TÉMOIN : 3 courses produisent une estimation');

    // L'état constaté est publié — ce qui n'existait pas avant.
    expect(mem.derniereLectureArchiveV6, isNotNull,
        reason: 'l\'état de la lecture d\'archive doit être observable, '
            'sinon le repli reste silencieux');
    // Dans cet environnement (path_provider non enregistré), la consultation
    // ne peut pas aboutir : l'état doit alors le DIRE, et ne pas se taire.
    expect(mem.derniereLectureArchiveV6!.aboutie, isFalse,
        reason: 'TÉMOIN : ici l\'archive n\'est pas lisible, l\'objet doit '
            'porter cet état plutôt qu\'une liste vide muette');
    expect(mem.derniereLectureArchiveV6!.etat.name, isNot('lisible'));
  });

  // ══════════════════════════════════════════════════════════════════════════
  //  S62-4 — UNE ARCHIVE ILLISIBLE SUR UNE INSTALLATION NEUVE N'EST PAS UNE PERTE
  //
  //  C'est la distinction explicite de la consigne : « Ne confondez pas une
  //  application neuve disposant naturellement de moins de 600 courses avec une
  //  application ayant perdu l'accès à une partie de son historique. »
  //
  //  Mesuré : une garde fondée sur le SEUL état d'archive bloquait TOUT
  //  apprentissage dans un environnement sans `path_provider` — 4 tests V6 de
  //  production sont passés au rouge. La garde est donc fondée sur un marqueur
  //  persistant (« un historique a-t-il déjà été archivé ? »).
  // ══════════════════════════════════════════════════════════════════════════
  test('S62-4 — installation neuve : archive illisible n\'empêche pas l\'apprentissage',
      () async {
    await IaMemoryService.init();
    final IaMemoryService mem = IaMemoryService.instance;

    // TÉMOIN : le marqueur n'est pas posé — rien n'a jamais été archivé.
    expect(mem.archiveDejaAlimentee, isFalse,
        reason: 'TÉMOIN : installation neuve, aucun historique archivé');

    for (int i = 1; i <= 3; i++) {
      await enregistrerCourseResolue(mem, index: i);
    }

    // L'apprentissage DOIT avoir eu lieu malgré l'archive non lisible : il n'y
    // a aucun historique à perdre, donc aucun repli dégradant.
    expect(mem.derniereEstimationV6, isNotNull,
        reason: 'sur une installation neuve, une archive indisponible n\'est '
            'pas une perte : l\'apprentissage doit se faire');
    expect(mem.thetaV6, isNotNull, reason: 'θ doit être appris');
    expect(mem.journal.where((JournalEntree e) => e.methode == 'v6_refus_historique'),
        isEmpty,
        reason: 'aucun refus ne doit être journalisé sur une installation neuve');
  });

  // ══════════════════════════════════════════════════════════════════════════
  //  S62-5 — ARCHIVE ILLISIBLE ALORS QU'UN HISTORIQUE A EXISTÉ :
  //          REFUS TRACÉ ET DERNIER ÉTAT VALIDE CONSERVÉ
  // ══════════════════════════════════════════════════════════════════════════
  test('S62-5 — historique déjà archivé + archive illisible : refus tracé, θ conservé',
      () async {
    await IaMemoryService.init();
    final IaMemoryService mem = IaMemoryService.instance;
    for (int i = 1; i <= 4; i++) {
      await enregistrerCourseResolue(mem, index: i);
    }
    final ResultatV6? etatValide = mem.derniereEstimationV6;
    expect(etatValide, isNotNull, reason: 'TÉMOIN : un état V6 valide existe');
    final List<double> thetaValide = List<double>.from(mem.thetaV6!);

    // On simule une archive qui a EXISTÉ puis est devenue illisible : c'est
    // exactement le scénario du marqueur (posé au premier archivage) combiné à
    // une consultation impossible.
    store.semer('ia_v6_archive_alimentee_v1', true);
    mem.resetPourTest();
    // `SharedPreferences` garde son instance en cache : sans cette remise à
    // zéro, la relecture verrait encore la carte d'avant le semis.
    SharedPreferences.resetStatic();
    await IaMemoryService.init();
    expect(IaMemoryService.instance.archiveDejaAlimentee, isTrue,
        reason: 'TÉMOIN : le marqueur persistant est relu après redémarrage');

    // ★ §6.3 : la cadence hebdomadaire est désormais en amont. Pour éprouver
    //   le chemin « historique compromis », on rend explicitement la
    //   réestimation DUE (la cadence est testée pour elle-même ailleurs).
    IaMemoryService.instance.forcerCadenceV6PourTest();

    // Nouvelle course → tentative de réestimation, qui doit être REFUSÉE.
    await enregistrerCourseResolue(IaMemoryService.instance, index: 5);

    final int nbRefus = IaMemoryService.instance.journal
        .where((JournalEntree e) => e.methode == 'v6_refus_historique')
        .length;
    expect(nbRefus, greaterThanOrEqualTo(1),
        reason: 'un historique a existé et n\'est plus lisible : l\'anomalie '
            'doit être TRACÉE dans le journal, pas avalée');

    // Le dernier état valide est conservé : θ n'a pas été écrasé par un
    // apprentissage sur un corpus tronqué.
    final List<double>? thetaApres = IaMemoryService.instance.thetaV6;
    expect(thetaApres, isNotNull,
        reason: 'θ ne doit pas disparaître : le dernier état valide est conservé');
    for (int i = 0; i < thetaValide.length; i++) {
      expect(thetaApres![i], closeTo(thetaValide[i], 1e-12),
          reason: 'coefficient $i : un apprentissage sur corpus tronqué ne '
              'doit pas écraser un état V6 valide');
    }
  });
}
