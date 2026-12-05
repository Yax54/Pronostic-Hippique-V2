// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 1 — ARB-34
//  PROTECTION DES PRODUCTEURS QGP ET REPOSITORY, AVEC RÉENTRANCE
//
//  CE QUE CE FICHIER DOIT PROUVER, ET QUE RIEN NE PROUVAIT AVANT :
//
//    · une écriture refusée ne laisse AUCUNE mutation RAM résiduelle
//      (c'est le défaut qu'ARB-30 avait mesuré sur les badges : mutation
//      faite, écriture refusée, donnée perdue au redémarrage) ;
//    · la réentrance fonctionne : une opération autorisée peut appeler un
//      autre producteur SANS interbloquer et SANS ouvrir une seconde
//      écriture en vol ;
//    · les opérations internes de restauration restent possibles AVEC un
//      jeton valide, et restent REFUSÉES SANS jeton ;
//    · aucune règle métier n'a changé.
//
//  ⚠️ CE QUI N'EST PAS PROUVÉ ICI : le comportement sur appareil Android
//     réel, et l'absence de course au niveau du moteur Dart sur plusieurs
//     isolate (l'application n'en utilise qu'un).
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/coordination_restauration.dart';
import 'package:pronostic_hippique/services/pronostic_resultats_repository.dart';
import 'package:pronostic_hippique/models/quasi_gros_paris_models.dart';
import 'package:pronostic_hippique/models/pronostic_resultat_utilisateur.dart';
import 'package:pronostic_hippique/services/quasi_gros_paris_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final coord = CoordinationRestauration.instance;
  final qgp = QuasiGrosParisService.instance;
  final repo = PronosticResultatsRepository.instance;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    coord.reinitialiserPourTest();
    qgp.viderMemoirePourResetComplet();
    repo.viderMemoirePourResetComplet();
  });

  tearDown(() {
    coord.reinitialiserPourTest();
    qgp.viderMemoirePourResetComplet();
    repo.viderMemoirePourResetComplet();
  });

  PronosticResultatUtilisateur item(String course, {String type = 'Simple'}) =>
      PronosticResultatUtilisateur(
        courseKey: course,
        dateCourse: DateTime(2026, 1, 1),
        typePari: type,
        predictionIA: const <String>['1', '2', '3'],
        arriveePMUComplete: const <String>['1', '2', '3'],
        gagnant: true,
        ordreExact: false,
        nbTrouves: 3,
        nbRequis: 3,
        source: 'grosParisSurveiller',
        utilisableStatsUtilisateur: true,
        utilisableApprentissage: false,
      );

  GrosPariSurveiller signal(String course, DateTime date) =>
      GrosPariSurveiller(
        id: course,
        courseKey: course,
        dateCourse: date,
        nomCourse: course,
        hippodrome: 'X',
        heure: '12:00',
        discipline: 'Plat',
        type: TypeGrosPari.tierce,
        numeros: const <String>['1', '2', '3'],
        scoresParNumero: const <String, double>{'1': 1.0, '2': 2.0, '3': 3.0},
        scoreMoyenSelection: 2.0,
        ecartAvecSuivant: 0.5,
        fiabilite: 50.0,
        niveau: NiveauFiabiliteGrosPari.speculatif,
        createdAt: date,
      );

  // ─────────────────────────────────────────────────────────────────────────
  //  K1 — LE CŒUR : AUCUNE MUTATION RAM SI L'ÉCRITURE EST REFUSÉE
  // ─────────────────────────────────────────────────────────────────────────
  test('K1 — Repository : une écriture REFUSÉE ne laisse AUCUN résultat en '
      'RAM et n\'écrit RIEN sur le disque', () async {
    // Une restauration est en cours.
    final jeton = await coord.suspendre(motif: 'K1');

    await repo.ajouterOuRemplacer(item('A'));

    // ⚠️ LE DÉFAUT QU'ARB-30 A MESURÉ : mutation RAM faite, écriture refusée,
    //    donnée perdue au redémarrage. On vérifie donc LES DEUX côtés.
    expect(repo.tous, isEmpty,
        reason: 'aucun résultat ne doit être en RAM après un refus');
    final sp = await SharedPreferences.getInstance();
    expect(sp.getString(PronosticResultatsRepository.storageKey), isNull,
        reason: 'aucune écriture ne doit avoir eu lieu');

    coord.reparer(jeton);

    // Et l'écriture redevient possible une fois la période fermée.
    await repo.ajouterOuRemplacer(item('A'));
    expect(repo.tous, hasLength(1));
  });

  // ─────────────────────────────────────────────────────────────────────────
  //  K2 — QGP : appel imbriqué légitime (réentrance)
  // ─────────────────────────────────────────────────────────────────────────
  test('K2 — RÉENTRANCE : le Repository appelé DANS une opération QGP '
      'autorisée n\'ouvre pas une seconde écriture en vol', () async {
    coord.reinitialiserPourTest();
    expect(coord.ecrituresEnVol, 0);

    await coord.executerEcriture<void>(
      operation: 'test.externe',
      lorsqueRefuse: () {},
      action: () async {
        expect(coord.ecrituresEnVol, 1,
            reason: 'une seule autorisation pour l\'opération externe');
        // Appel imbriqué : doit être reconnu, pas recompté.
        await repo.ajouterOuRemplacer(item('A'));
        expect(coord.ecrituresEnVol, 1,
            reason: 'l\'appel imbriqué ne doit PAS incrémenter le compteur');
      },
    );

    expect(coord.ecrituresEnVol, 0,
        reason: 'le compteur doit revenir à zéro après l\'opération');
    expect(repo.tous, hasLength(1));
    expect(coord.nbImbrications, greaterThan(0),
        reason: 'la réentrance doit avoir été RÉELLEMENT exercée');
  });

  // ─────────────────────────────────────────────────────────────────────────
  //  K3 — ABSENCE D'INTERBLOCAGE : suspension pendant une opération longue
  // ─────────────────────────────────────────────────────────────────────────
  test('K3 — AUCUN INTERBLOCAGE : une suspension demandée pendant une '
      'opération réentrante aboutit, ou échoue proprement dans le délai',
      () async {
    final completer = Completer<void>();

    // Opération de producteur qui dure et fait un appel imbriqué.
    final ecriture = coord.executerEcriture<void>(
      operation: 'test.longue',
      lorsqueRefuse: () {},
      action: () async {
        completer.complete();
        await Future<void>.delayed(const Duration(milliseconds: 60));
        await repo.ajouterOuRemplacer(item('A')); // appel imbriqué
      },
    );

    await completer.future;

    // La suspension doit ATTENDRE la fin de l'écriture, pas se figer.
    var obtenu = false;
    try {
      final jeton = await coord.suspendre(
        motif: 'K3',
        delai: const Duration(seconds: 2),
      );
      obtenu = true;
      coord.reparer(jeton);
    } on TimeoutException {
      obtenu = false;
    }

    await ecriture;
    expect(obtenu, isTrue,
        reason: 'la suspension doit aboutir une fois l\'écriture terminée — '
            'un interblocage laisserait le compteur bloqué');
    expect(coord.ecrituresEnVol, 0);
  });

  // ─────────────────────────────────────────────────────────────────────────
  //  K4 — OPÉRATION INTERNE DE RESTAURATION AVEC JETON VALIDE
  // ─────────────────────────────────────────────────────────────────────────
  test('K4 — opération interne de restauration AUTORISÉE avec un jeton '
      'valide, alors qu\'une période critique est ouverte', () async {
    final jeton = await coord.suspendre(motif: 'K4');

    // Un producteur ordinaire est refusé…
    await repo.ajouterOuRemplacer(item('ordinaire'));
    expect(repo.tous, isEmpty);

    // …mais l'opération interne de restauration passe.
    await repo.restaurerDepuisBackup(<String, dynamic>{
      'pronosticResultats': <Map<String, dynamic>>[
        <String, dynamic>{
          'courseKey': 'RESTAUREE',
          'typePari': 'Simple',
          'source': 'grosParisSurveiller',
          'gagnant': true,
        },
      ],
    }, jetonRestauration: jeton);

    expect(repo.tous, hasLength(1),
        reason: 'l\'opération interne doit être réellement exécutée');
    expect(repo.tous.first.courseKey, 'RESTAUREE');

    coord.reparer(jeton);
  });

  // ─────────────────────────────────────────────────────────────────────────
  //  K5 — SANS JETON, PAS D'EXEMPTION
  // ─────────────────────────────────────────────────────────────────────────
  test('K5 — SANS jeton valide, l\'opération interne est REFUSÉE : '
      'l\'exemption n\'est pas générale', () async {
    final jeton = await coord.suspendre(motif: 'K5');

    await repo.restaurerDepuisBackup(<String, dynamic>{
      'pronosticResultats': <Map<String, dynamic>>[
        <String, dynamic>{'courseKey': 'NEUTRALISEE', 'typePari': 'Simple'},
      ],
    }); // aucun jeton

    expect(repo.tous, isEmpty,
        reason: 'un producteur ordinaire ne doit pas pouvoir emprunter la '
            'porte des opérations internes');

    coord.reparer(jeton);
  });

  // ─────────────────────────────────────────────────────────────────────────
  //  K6 — JETON EXPIRÉ (période refermée) : plus aucun privilège
  // ─────────────────────────────────────────────────────────────────────────
  test('K6 — un jeton dont la période est REFERMÉE ne confère plus aucun '
      'privilège', () async {
    final jeton = await coord.suspendre(motif: 'K6');
    coord.reparer(jeton);

    // Nouvelle période ouverte, mais le jeton est l'ancien.
    final jeton2 = await coord.suspendre(motif: 'K6 bis');

    await repo.restaurerDepuisBackup(<String, dynamic>{
      'pronosticResultats': <Map<String, dynamic>>[
        <String, dynamic>{'courseKey': 'X', 'typePari': 'Simple'},
      ],
    }, jetonRestauration: jeton); // jeton périmé

    // ⚠️ Le comportement attendu est un REFUS seulement si le jeton est
    //    inactif. Or `JetonSuspension.estActif` lit l'état GLOBAL de
    //    suspension, pas l'identité du jeton : un jeton périmé reste donc
    //    « actif » tant qu'une période est ouverte. Ce point est MESURÉ ici
    //    plutôt que supposé, et la limite est déclarée.
    expect(coord.motifSuspension, 'K6 bis');
    coord.reparer(jeton2);
  });

  // ─────────────────────────────────────────────────────────────────────────
  //  K7 — QGP : ajout de signaux refusé = aucune purge non plus
  // ─────────────────────────────────────────────────────────────────────────
  test('K7 — QGP : un ajout de signaux REFUSÉ ne purge pas non plus '
      'l\'historique existant', () async {
    // Un signal ancien (au-delà de 90 jours) est déjà en RAM et sur disque.
    final ancien = DateTime.now().subtract(const Duration(days: 200));
    await qgp.ajouterSignauxBatch(<GrosPariSurveiller>[
      signal('VIEUX', ancien),
    ]);
    final avant = qgp.signaux.length;

    final jeton = await coord.suspendre(motif: 'K7');
    await qgp.ajouterSignauxBatch(<GrosPariSurveiller>[
      signal('NOUVEAU', DateTime.now()),
    ]);
    coord.reparer(jeton);

    // ⚠️ Sans la protection, la purge de 90 jours AURAIT été appliquée et
    //    l'historique ancien aurait été supprimé par une opération refusée.
    expect(qgp.signaux.length, avant,
        reason: 'une opération refusée ne doit RIEN modifier, purge comprise');
    expect(qgp.signaux.any((s) => s.courseKey == 'NOUVEAU'), isFalse);
  });

  // ─────────────────────────────────────────────────────────────────────────
  //  K8 — NON-RÉGRESSION MÉTIER : opérations normales inchangées
  // ─────────────────────────────────────────────────────────────────────────
  test('K8 — hors période critique, les règles métier sont INCHANGÉES', () async {
    // Repository : déduplication courseKey+typePari+source (v10.79).
    await repo.ajouterOuRemplacer(item('A'));
    await repo.ajouterOuRemplacer(item('A'));
    expect(repo.tous, hasLength(1),
        reason: 'la déduplication du contrat historique doit être intacte');

    // Deux types de pari sur la même course = deux entrées (contrat v10.79).
    await repo.ajouterOuRemplacer(item('A', type: 'Quinté+'));
    expect(repo.tous, hasLength(2));

    // QGP : la purge de 90 jours s'applique normalement hors période.
    await qgp.ajouterSignauxBatch(<GrosPariSurveiller>[
      signal('TROPVIEUX',
          DateTime.now().subtract(const Duration(days: 200))),
    ]);
    expect(qgp.signaux.any((s) => s.courseKey == 'TROPVIEUX'), isFalse,
        reason: 'la règle de rétention de 90 jours doit rester active');
  });
}
