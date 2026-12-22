// ═══════════════════════════════════════════════════════════════════════════
//  §6.3 — CADENCE HEBDOMADAIRE DE LA RÉESTIMATION V6
//
//  Exigences nommément énumérées par la consigne §6.3 :
//    1. persistance de la dernière exécution réussie ;
//    2. reprise après interruption ou redémarrage ;
//    3. absence d'exécutions concurrentes ;
//    4. absence de double apprentissage ;
//    5. prise en compte des résultats officiels tardifs ;
//    6. gestion correcte des corrections et annulations ;
//    7. conservation du dernier état valide en cas d'échec.
//  Et la contre-exigence : NE PAS retarder l'acquisition des résultats, la
//  mise à jour des pronostics ni les statistiques.
//
//  Aucune formule n'est touchée : ce fichier ne fait que constater la cadence.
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

// ignore: library_private_types_in_public_api
late _Store store;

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

// ═══════════════════════════════════════════════════════════════════════════
//  ★ MONTAGE FAVORABLE (lot 22/12/2026) — MÊME CONSTRUCTION QUE
//    `audit_trot_monte_apprentissage_test.dart`.
//
//  `[MESURÉ]` — `scoresDe(i)` croît AVEC `i` : plus le numéro est grand,
//  meilleure est la note. Avec `arriveeReelle = [1,2,3,4,5]`, le gagnant est
//  donc le MOINS bien noté des cinq, sur les critères qui varient. Le corpus
//  est ANTI-PRÉDICTIF : θ converge vers une valeur NÉGATIVE (mesuré Σθ =
//  −8,2717 à 3 courses, −9,1547 à 6 courses), aucune composante positive, et
//  la garde V6 refuse légitimement de publier.
//
//  Ce corpus est CONSERVÉ — il reste la référence des tests dont l'objectif
//  EST ce refus. Mais S63-3, S63-5 et S63-6 doivent démontrer la CADENCE :
//  qu'une réestimation ÉCHUE 2ᵉ cycle laisse le corpus inchangé ne prouve rien
//  du double comptage, puisque `nbCourses` appartiendrait à l'état VALIDÉ
//  conservé. Il leur faut donc un cycle qui RÉUSSISSE.
//
//  `scoresDeFavorable(i)` lit le même `scoresDe` par index décroissant : le
//  gagnant `1` devient le MIEUX noté. Aucune formule n'est touchée, aucune
//  borne déplacée, aucune note inventée — les valeurs sont les mêmes, seule
//  leur attribution aux partants change.
// ═══════════════════════════════════════════════════════════════════════════
ScoresCriteres scoresDeFavorable(int i) => scoresDe(6 - i);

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

Future<void> enregistrerPronosticSeul(
  IaMemoryService mem, {
  required int index,
  bool signalFavorable = false,
}) async {
  await mem.enregistrerPronostic(
    courseKey: 'R${index}C1_$dateIso',
    course: courseTest(index),
    partantsClasses: <ZtPartant>[for (int i = 1; i <= 5; i++) partant(i)],
    scoresCriteresMap: <String, ScoresCriteres>{
      for (int i = 1; i <= 5; i++)
        '$i': signalFavorable ? scoresDeFavorable(i) : scoresDe(i),
    },
    confiancePredite: 70.0,
  );
}

Future<bool> enregistrerCourseResolue(
  IaMemoryService mem, {
  required int index,
  List<int> arrivee = const <int>[1, 2, 3, 4, 5],
  bool signalFavorable = false,
}) async {
  await enregistrerPronosticSeul(mem,
      index: index, signalFavorable: signalFavorable);
  return mem.enregistrerResultat(
      courseKey: 'R${index}C1_$dateIso', arriveeReelle: arrivee);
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
  //  S63-1 — LA CADENCE EST HEBDOMADAIRE : une seule réestimation par semaine
  //
  //  DÉFAUT MESURÉ AVANT CORRECTION : `_apprendreV6` a trois points d'entrée
  //  et pouvait être appelée à chaque course. 8 courses consécutives
  //  produisaient 8 estimations distinctes (`nbMisesAJour` 1→8).
  // ══════════════════════════════════════════════════════════════════════════
  test('S63-1 — 8 courses dans la même semaine ne produisent QU\'UNE réestimation',
      () async {
    await IaMemoryService.init();
    final IaMemoryService mem = IaMemoryService.instance;

    for (int i = 1; i <= 8; i++) {
      await enregistrerCourseResolue(mem, index: i);
    }

    final int nbEstimations = mem.journal
        .where((JournalEntree e) => e.methode == 'v6')
        .length;

    // ignore: avoid_print
    print('─── MESURE S63-1 (cadence hebdomadaire) ────────────────────');
    // ignore: avoid_print
    print('  8 courses résolues en une semaine → $nbEstimations réestimation(s)');
    // ignore: avoid_print
    print('  attendu : 1 (la cadence est hebdomadaire, pas par course)');
    // ignore: avoid_print
    print('─────────────────────────────────────────────────────────────');

    expect(nbEstimations, 1,
        reason: 'la réestimation ordinaire des pondérations V6 est '
            'hebdomadaire : 8 courses de la même semaine ne doivent produire '
            'qu\'une seule estimation');
    // TÉMOIN : une estimation a bien eu lieu (sinon le test serait vacant).
    expect(mem.derniereEstimationV6, isNotNull,
        reason: 'TÉMOIN : une estimation doit avoir eu lieu');
    expect(mem.thetaV6, isNotNull, reason: 'TÉMOIN : θ doit être appris');
  });

  // ══════════════════════════════════════════════════════════════════════════
  //  S63-2 — PERSISTANCE DE LA DERNIÈRE EXÉCUTION RÉUSSIE
  // ══════════════════════════════════════════════════════════════════════════
  test('S63-2 — la date de réestimation est persistée et relue après redémarrage',
      () async {
    await IaMemoryService.init();
    final IaMemoryService mem = IaMemoryService.instance;

    // TÉMOIN : avant toute estimation, aucune date n'est posée.
    expect(mem.derniereReestimationV6, isNull,
        reason: 'TÉMOIN : aucune réestimation n\'a encore eu lieu');
    expect(mem.reestimationV6Due, isTrue,
        reason: 'TÉMOIN : la première réestimation est toujours due');

    for (int i = 1; i <= 4; i++) {
      await enregistrerCourseResolue(mem, index: i);
    }

    final DateTime? posee = mem.derniereReestimationV6;
    expect(posee, isNotNull, reason: 'la date doit être posée après réussite');
    expect(store.contient('ia_v6_derniere_reestimation_v1'), isTrue,
        reason: 'la date doit être ÉCRITE sur le disque, pas seulement en RAM');

    // La cadence est maintenant fermée.
    expect(mem.reestimationV6Due, isFalse,
        reason: 'immédiatement après une réestimation, la cadence est fermée');

    // Redémarrage : la date doit être relue, sinon la cadence serait perdue.
    mem.resetPourTest();
    SharedPreferences.resetStatic();
    await IaMemoryService.init();
    final IaMemoryService mem2 = IaMemoryService.instance;
    expect(mem2.derniereReestimationV6, isNotNull,
        reason: 'la date doit survivre au redémarrage');
    expect(
        mem2.derniereReestimationV6!.toIso8601String(), posee!.toIso8601String(),
        reason: 'la date relue doit être identique à celle écrite');
    expect(mem2.reestimationV6Due, isFalse,
        reason: 'après redémarrage, la cadence reste fermée');
  });

  // ══════════════════════════════════════════════════════════════════════════
  //  S63-3 — REPRISE APRÈS INTERRUPTION : une cadence ÉCHUE est rejouée
  // ══════════════════════════════════════════════════════════════════════════
  test('S63-3 — une cadence échue (date ancienne) autorise à nouveau la réestimation',
      () async {
    await IaMemoryService.init();
    final IaMemoryService mem = IaMemoryService.instance;

    // ★ LOT 22/12/2026 — montage FAVORABLE exigé par l'OBJECTIF de S63-3 :
    //   il faut qu'une NOUVELLE estimation RÉUSSISSE pour observer la date
    //   avancée. Avec le corpus anti-prédictif, la garde V6 refuse de publier
    //   (« estimation sans convergence ou sans signal positif. État validé
    //   conservé ») et la date reste celle de l'état validé : le test
    //   mesurerait le refus, pas la réouverture de la cadence.
    for (int i = 1; i <= 4; i++) {
      await enregistrerCourseResolue(mem, index: i, signalFavorable: true);
    }
    final int apres1 = mem.journal
        .where((JournalEntree e) => e.methode == 'v6')
        .length;
    expect(apres1, 1, reason: 'TÉMOIN : une première estimation');

    // On simule une date de dernière réussite VIEILLE de 30 jours : c'est
    // exactement l'état d'une application restée fermée plus d'une semaine.
    final DateTime vieille = DateTime.now().subtract(const Duration(days: 30));
    store.semer(
        'ia_v6_derniere_reestimation_v1', vieille.toIso8601String());
    // Un miroir isolé ne doit pas contredire la version publiée.
    mem.resetPourTest();
    SharedPreferences.resetStatic();
    await IaMemoryService.init();
    expect(IaMemoryService.instance.reestimationV6Due, isFalse);
    // Vieillir aussi la date dans la version faisant autorité.
    final v6 = jsonDecode(store.lire('ia_v6_theta_v1')! as String)
        as Map<String, dynamic>;
    v6['date'] = vieille.toIso8601String();
    (v6['etatV6'] as Map<String, dynamic>)['cadence'] = v6['date'];
    store.semer('ia_v6_theta_v1', jsonEncode(v6));
    mem.resetPourTest();
    SharedPreferences.resetStatic();
    await IaMemoryService.init();

    final IaMemoryService mem2 = IaMemoryService.instance;
    expect(mem2.reestimationV6Due, isTrue,
        reason: 'une date vieille de 30 jours rend la réestimation due');

    // Une nouvelle course déclenche la réestimation.
    await enregistrerCourseResolue(mem2, index: 5, signalFavorable: true);
    expect(mem2.derniereReestimationV6!.isAfter(vieille), isTrue,
        reason: 'la date doit avoir été avancée par la nouvelle réussite');
    expect(mem2.reestimationV6Due, isFalse,
        reason: 'et la cadence est refermée pour 7 jours');
  });

  // ══════════════════════════════════════════════════════════════════════════
  //  S63-4 — L'ACQUISITION DES RÉSULTATS N'EST JAMAIS RETARDÉE PAR LA CADENCE
  //
  //  Exigence explicite : « Ne retardez pas l'acquisition des résultats,
  //  l'actualisation des pronostics ou les statistiques pour respecter cette
  //  cadence : seule la réestimation ordinaire des pondérations V6 est
  //  concernée. »
  // ══════════════════════════════════════════════════════════════════════════
  test('S63-4 — la cadence fermée ne retarde ni les résultats, ni les pronostics, ni les stats',
      () async {
    await IaMemoryService.init();
    final IaMemoryService mem = IaMemoryService.instance;

    // 4 courses → première estimation, cadence fermée.
    for (int i = 1; i <= 4; i++) {
      await enregistrerCourseResolue(mem, index: i);
    }
    expect(mem.reestimationV6Due, isFalse, reason: 'TÉMOIN : cadence fermée');
    final int nbEstimationsAvant = mem.journal
        .where((JournalEntree e) => e.methode == 'v6')
        .length;

    // Un nouveau pronostic doit être créé normalement…
    await enregistrerPronosticSeul(mem, index: 99);
    expect(mem.pronostics.any((IaPronostic p) => p.courseKey == 'R99C1_$dateIso'),
        isTrue,
        reason: 'l\'actualisation des pronostics ne doit PAS être retardée');

    // … et son résultat accepté normalement.
    final bool ok = await mem.enregistrerResultat(
        courseKey: 'R99C1_$dateIso', arriveeReelle: const <int>[1, 2, 3, 4, 5]);
    expect(ok, isTrue,
        reason: 'l\'acquisition des résultats ne doit PAS être retardée');
    final IaPronostic p99 = mem.pronostics
        .firstWhere((IaPronostic p) => p.courseKey == 'R99C1_$dateIso');
    expect(p99.resultatsReels, isTrue,
        reason: 'le résultat doit être enregistré malgré la cadence fermée');

    // Les statistiques doivent rester disponibles.
    final IaStats stats = mem.calculerStats();
    expect(stats.totalCourses, greaterThan(0),
        reason: 'les statistiques ne doivent PAS être retardées');

    // Et pourtant, AUCUNE nouvelle réestimation n'a eu lieu.
    final int nbEstimationsApres = mem.journal
        .where((JournalEntree e) => e.methode == 'v6')
        .length;
    expect(nbEstimationsApres, nbEstimationsAvant,
        reason: 'seule la réestimation V6 est bridée : rien d\'autre ne bouge');
  });

  // ══════════════════════════════════════════════════════════════════════════
  //  S63-5 — ABSENCE DE DOUBLE APPRENTISSAGE SOUS CADENCE FORCÉE
  //
  //  TÉMOIN DE NON-VACUITÉ : la cadence pourrait masquer un double comptage.
  //  On la neutralise explicitement pour vérifier que le corpus ne grossit pas
  //  quand aucune nouvelle observation n'arrive.
  // ══════════════════════════════════════════════════════════════════════════
  test('S63-5 — cadence forcée : un 2e cycle sans nouvelle course ne double rien',
      () async {
    await IaMemoryService.init();
    final IaMemoryService mem = IaMemoryService.instance;

    // ★ LOT 22/12/2026 — montage FAVORABLE exigé par l'OBJECTIF de S63-5 :
    //   le 2ᵉ cycle doit être une estimation RÉELLEMENT PUBLIÉE, sinon
    //   `derniereEstimationV6` resterait celle de l'état validé et la valeur
    //   attendue (5) serait inatteignable pour une raison étrangère au
    //   double comptage. Le corpus anti-prédictif reste la contre-épreuve
    //   du refus V6 (cf. S63-8).
    for (int i = 1; i <= 4; i++) {
      await enregistrerCourseResolue(mem, index: i, signalFavorable: true);
    }
    // ★ MESURÉ : la cadence s'arme dès la 3ᵉ course (seuil minimal d'estimation).
    //   La 4ᵉ course n'a donc PAS déclenché de réestimation, et le corpus de la
    //   seule estimation existante vaut 3 — c'est la cadence, pas un défaut.
    final ResultatV6 r1 = mem.derniereEstimationV6!;
    expect(r1.nbCourses, 3,
        reason: 'TÉMOIN : l\'estimation a eu lieu à la 3ᵉ course, puis la '
            'cadence a été armée — la 4ᵉ n\'a rien redéclenché');
    expect(mem.journal.where((JournalEntree e) => e.methode == 'v6').length, 1,
        reason: 'TÉMOIN : une seule estimation');

    // Cadence neutralisée : le 2ᵉ cycle s'exécute réellement, sur les 4 courses
    // résolues (toutes distinctes). S'il y avait double comptage, le corpus
    // serait > 4.
    mem.forcerCadenceV6PourTest();
    await enregistrerCourseResolue(mem, index: 5, signalFavorable: true);

    final ResultatV6? r2 = mem.derniereEstimationV6;
    expect(r2, isNotNull);
    expect(r2!.nbCourses, 5,
        reason: '5 observations résolues DISTINCTES ⇒ corpus de 5 : un corpus '
            'supérieur signalerait un double comptage (fenêtre + archive)');
  });

  // ══════════════════════════════════════════════════════════════════════════
  //  S63-6 — RÉSULTATS OFFICIELS TARDIFS
  //
  //  Un résultat qui arrive APRÈS la fenêtre de la semaine doit être pris en
  //  compte à la réestimation suivante (celle de la semaine écoulée porte sur
  //  tout l'historique, pas sur une fenêtre glissante).
  // ══════════════════════════════════════════════════════════════════════════
  test('S63-6 — un résultat officiel tardif entre dans le corpus à la réestimation due',
      () async {
    await IaMemoryService.init();
    final IaMemoryService mem = IaMemoryService.instance;

    // ★ LOT 22/12/2026 — montage FAVORABLE exigé par l'OBJECTIF de S63-6 :
    //   la 2ᵉ estimation doit être PUBLIÉE pour que le corpus grossisse. Un
    //   cycle refusé par la garde V6 laisserait `nbCourses` à 3 et le test
    //   conclurait à tort que le résultat tardif est écarté.
    // Pronostic créé SANS résultat.
    await enregistrerPronosticSeul(mem, index: 42, signalFavorable: true);
    for (int i = 1; i <= 3; i++) {
      await enregistrerCourseResolue(mem, index: i, signalFavorable: true);
    }
    final int corpus1 = mem.derniereEstimationV6!.nbCourses;
    expect(corpus1, 3,
        reason: 'TÉMOIN : la course 42 n\'a pas encore de résultat, '
            'le corpus de la 1ʳᵉ estimation vaut donc 3');

    // Le résultat officiel arrive TARDIVEMENT.
    final bool ok = await mem.enregistrerResultat(
        courseKey: 'R42C1_$dateIso', arriveeReelle: const <int>[1, 2, 3, 4, 5]);
    expect(ok, isTrue, reason: 'TÉMOIN : le résultat tardif est accepté');

    // La cadence est ouverte (elle s'était armée à la 3ᵉ course) : on la
    // neutralise pour que la réestimation due ait réellement lieu.
    mem.forcerCadenceV6PourTest();
    await enregistrerCourseResolue(mem, index: 43, signalFavorable: true);

    expect(mem.derniereEstimationV6!.nbCourses, greaterThan(corpus1),
        reason: 'un résultat officiel tardif doit entrer dans le corpus à la '
            'réestimation suivante : c\'est une observation admissible');
  });

  // ══════════════════════════════════════════════════════════════════════════
  //  S63-7 — CORRECTIONS ET ANNULATIONS (annulerJourneeAtypique)
  //
  //  Le 3e point d'entrée (`annulerJourneeAtypique`) est soumis à la même
  //  porte : une annulation ne peut pas contourner la cadence pour forcer une
  //  réestimation supplémentaire.
  // ══════════════════════════════════════════════════════════════════════════
  test('S63-7 — une annulation de journée ne contourne pas la cadence',
      () async {
    await IaMemoryService.init();
    final IaMemoryService mem = IaMemoryService.instance;
    for (int i = 1; i <= 4; i++) {
      await enregistrerCourseResolue(mem, index: i);
    }
    final int avant = mem.journal
        .where((JournalEntree e) => e.methode == 'v6')
        .length;
    expect(avant, 1, reason: 'TÉMOIN : une estimation');

    // 3e point d'entrée, cadence fermée.
    await mem.annulerJourneeAtypique(dateRef);

    final int apres = mem.journal
        .where((JournalEntree e) => e.methode == 'v6')
        .length;
    expect(apres, avant,
        reason: 'annulerJourneeAtypique passe par _apprendreV6 : la porte de '
            'cadence doit donc le couvrir aussi, sinon elle serait contournable');
  });

  // ══════════════════════════════════════════════════════════════════════════
  //  S63-8 — CONSERVATION DU DERNIER ÉTAT VALIDE
  // ══════════════════════════════════════════════════════════════════════════
  test('S63-8 — le dernier état valide survit à une demande de réestimation bloquée',
      () async {
    await IaMemoryService.init();
    final IaMemoryService mem = IaMemoryService.instance;
    for (int i = 1; i <= 5; i++) {
      await enregistrerCourseResolue(mem, index: i);
    }
    final List<double> thetaAvant = List<double>.from(mem.thetaV6!);
    final int misesAvant = mem.poids.nbMisesAJour;

    // Plusieurs demandes pendant la période de cadence : rien ne doit bouger.
    for (int i = 6; i <= 10; i++) {
      await enregistrerCourseResolue(mem, index: i);
    }

    expect(mem.poids.nbMisesAJour, misesAvant,
        reason: 'le compteur de mises à jour ne doit pas avancer hors cadence');
    for (int i = 0; i < thetaAvant.length; i++) {
      expect(mem.thetaV6![i], closeTo(thetaAvant[i], 1e-12),
          reason: 'coefficient $i : θ doit rester le dernier état valide');
    }
    // TÉMOIN : les résultats, eux, ont bien été enregistrés.
    final int nbResolus =
        mem.pronostics.where((IaPronostic p) => p.resultatsReels).length;
    expect(nbResolus, 10,
        reason: 'TÉMOIN : les 10 résultats sont enregistrés — seule la '
            'réestimation est bridée');
  });

  // ══════════════════════════════════════════════════════════════════════════
  //  S63-9 — TROIS POINTS D'ENTRÉE : LA PORTE LES COUVRE TOUS
  // ══════════════════════════════════════════════════════════════════════════
  test('S63-9 — les trois points d\'entrée sont couverts par la même porte',
      () async {
    await IaMemoryService.init();
    final IaMemoryService mem = IaMemoryService.instance;

    // Point d'entrée 1 : enregistrerResultat
    for (int i = 1; i <= 4; i++) {
      await enregistrerCourseResolue(mem, index: i);
    }
    final int apres1 = mem.journal
        .where((JournalEntree e) => e.methode == 'v6')
        .length;

    // Point d'entrée 2 : analyseJourneeComplete
    await mem.analyseJourneeComplete();
    // Point d'entrée 3 : annulerJourneeAtypique
    await mem.annulerJourneeAtypique(dateRef);

    final int apres3 = mem.journal
        .where((JournalEntree e) => e.methode == 'v6')
        .length;

    // ignore: avoid_print
    print('─── MESURE S63-9 (trois points d\'entrée) ──────────────────');
    // ignore: avoid_print
    print('  après le point d\'entrée 1 : $apres1 estimation(s)');
    // ignore: avoid_print
    print('  après les points d\'entrée 2 et 3 : $apres3 estimation(s)');
    // ignore: avoid_print
    print('  attendu : identique (la porte de cadence couvre les trois)');
    // ignore: avoid_print
    print('─────────────────────────────────────────────────────────────');

    expect(apres1, 1, reason: 'TÉMOIN : le premier point d\'entrée a estimé');
    expect(apres3, apres1,
        reason: 'les points d\'entrée 2 et 3 doivent être soumis à la même '
            'porte : sinon la cadence hebdomadaire serait contournable');
  });
}
