// ══════════════════════════════════════════════════════════════════════════
// R21 §7 — CHAÎNE RÉELLE DE LA SURVEILLANCE ELO, SUR LE CODE DE PRODUCTION.
//
// CE QUE CES TESTS EXÉCUTENT (et non simulent) :
//   • `EloService.mettreAJourApresArrivee()` — la VRAIE mise à jour ELO, avec
//     ses formules, ses contrôles, son journal, sa persistance ;
//   • `CoordinationSurveillanceElo.actualiserDepuisElo()` — l'appel réellement
//     branché dans `DataRefreshService._mettreAJourEloApresArrivee()` ;
//   • `CoordinationSurveillanceElo.detecterDansProgramme()` — l'appel réellement
//     branché dans `DataRefreshService._doRefresh()` ;
//   • `AlertService.signalerProgressionElo()` → `_addAlert` → `_save()` ;
//   • `SurveillanceEloService` (persistance `surveillance_elo_v1`) ;
//   • `BadgeEloProgression` — le widget réellement inséré dans les deux cartes
//     de partants de `course_detail_screen.dart`.
//
// CE QUE CES TESTS NE PROUVENT PAS (distinction §7/§8, à ne pas confondre) :
//   • aucune notification SYSTÈME Android n'est affichée : `_sendNativeNotification`
//     passe par un `MethodChannel` absent en test, et la file Kotlin n'est pas
//     consommée. Ce qui est prouvé ici est le CHEMIN jusqu'à la file persistée ;
//   • aucun `WorkManager`, aucun `BootReceiver`, aucun appareil réel ;
//   • le rendu graphique du badge est vérifié comme WIDGET (présence/absence,
//     textes affichés), pas comme capture d'écran Android.
// ══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/elo_service.dart';
import 'package:pronostic_hippique/services/surveillance_elo_criteres.dart';
import 'package:pronostic_hippique/services/surveillance_elo_coordination.dart';
import 'package:pronostic_hippique/services/surveillance_elo_service.dart';
import 'package:pronostic_hippique/widgets/elo/surveillance_elo_badge.dart';
import '../support/double_canal_file_notifs.dart';

// ─── Fabriques de données de test ───────────────────────────────────────────

/// Partant minimal mais RÉEL : c'est la classe de production `ZtPartant`.
ZtPartant partant({
  required String nom,
  String numero = '1',
  String idFournisseur = '',
  String statut = 'PARTANT',
}) =>
    ZtPartant(
      numero: numero,
      nom: nom,
      driver: 'D. Test',
      entraineur: 'E. Test',
      proprietaire: '',
      gains: '10000',
      record: '1\'12"0',
      musique: '1a 2a 3a 1a 1a',
      cote: '5.0',
      ageSexe: 'H5',
      statutPmu: statut,
      idFournisseur: idFournisseur,
    );

ZtCourse course({
  int numCourse = 1,
  String nom = 'Prix de Test',
  String type = 'Trot Attelé',
  String heure = '23:59',
  String dateStr = '31122099',
  List<ZtPartant>? partants,
}) =>
    ZtCourse(
      numCourse: numCourse,
      anchor: 'C$numCourse',
      nom: nom,
      heure: heure,
      distance: '2700',
      prix: '50000',
      type: type,
      piste: 'Grande piste',
      categorie: 'Course D',
      isQuinte: false,
      pronosticZt: const <int>[],
      partants: partants ?? <ZtPartant>[],
      dateStr: dateStr,
    );

ZtReunion reunion({
  String code = 'R1',
  String lieu = 'Vincennes',
  String discipline = 'Trot',
  String dateStr = '31122099',
  List<ZtCourse>? courses,
}) =>
    ZtReunion(
      code: code,
      lieu: lieu,
      discipline: discipline,
      dateStr: dateStr,
      courses: courses ?? <ZtCourse>[],
    );

/// Amène le cheval à un état ELO ÉLIGIBLE **par le vrai calcul ELO**.
///
/// On rejoue plusieurs arrivées gagnantes : c'est `EloService` qui produit le
/// rating, le compteur et la progression. Aucune valeur n'est écrite à la main
/// dans `elo_ratings_v2`.
Future<void> faireProgresserParVraiesArrivees(
  String nomCheval, {
  int victoires = 6,
}) async {
  final List<ZtPartant> peloton = <ZtPartant>[
    partant(nom: nomCheval, numero: '1'),
    partant(nom: 'ADVERSAIRE A', numero: '2'),
    partant(nom: 'ADVERSAIRE B', numero: '3'),
  ];
  for (int i = 0; i < victoires; i++) {
    await EloService.instance.mettreAJourApresArrivee(
      arrivee: <int>[1, 2, 3],
      partants: peloton,
      discipline: 'Trot Attelé',
      // Identité de course DISTINCTE à chaque fois : la même course ne peut
      // pas être appliquée deux fois (garde d'idempotence du registre).
      //
      // ⚠️ FORMAT MESURÉ, ET NON INVENTÉ : `IdentiteCourseElo.tenter()`
      //    exige `R{numR}C{numC}_{JJMMAAAA}` (ou la variante ISO). Une clé
      //    comme `R1C1_1000` est REFUSÉE (`identiteNonExploitable`), et
      //    AUCUN rating n'est alors muté. Ma première version de ce test
      //    utilisait ce format invalide : elle mesurait donc un refus, pas
      //    une progression. Le format ci-dessous est celui de production.
      courseKey: 'R1C1_01012025_$i',
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ══════════════════════════════════════════════════════════════════════
  //  ISOLATION — CAUSE RÉELLE DE 6 DES 8 ÉCHECS, MESURÉE
  //
  //  ANOMALIE DE CONSTRUCTION DU TEST (pas du code de production) :
  //  `AlertService` et `EloService` sont des SINGLETONS. Leur état
  //  (`_sentAlertIds`, `_alerts`, `_ratings`) survit d'un test à l'autre.
  //  Mon `setUp` initial se contentait de `setMockInitialValues` et de
  //  `rechargerDepuisStockage()` : les deux NE VIDENT PAS ces ensembles
  //  (mesuré : `_charger()` n'appelle jamais `_ratings.clear()`, et
  //  `_load()` fait `addAll` sur `_sentAlertIds` sans le vider).
  //
  //  Conséquence mesurée : un identifiant émis au test N était encore présent
  //  au test N+1 ⇒ `_addAlert` court-circuitait ⇒ `alert_history_v1` et
  //  `alert_sent_ids_v1` restaient ABSENTS du stockage ⇒ 6 échecs.
  //
  //  Correctif : on vide l'état des deux singletons au même titre que le
  //  stockage. Ce n'est pas un ajustement d'assertion — c'est ce que ferait
  //  un vrai redémarrage de processus.
  // ══════════════════════════════════════════════════════════════════════
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // État AlertService remis à zéro, puis relu depuis le stockage vide.
    await AlertService.instance.reinitialiserHistoriquePourTest();
    // ⚠️ LA CONFIGURATION FAIT PARTIE DE L'ÉTAT DU SINGLETON.
    //    Mesure : C6-4 laisse `activerProgressionElo = false` EN MÉMOIRE, et
    //    `reinitialiserHistoriquePourTest()` ne touche que `_alerts` et
    //    `_sentAlertIds`. Les deux tests suivants (C7-2, C7-3) étaient donc
    //    muets par CONFIGURATION RÉSIDUELLE, pas par défaut de production.
    //    On restaure explicitement la configuration par défaut.
    await AlertService.instance.updateConfig(AlertConfig.defaut);
    // ⚠️ R21 tour 20 — LA VOIE « FILE » DOIT EXISTER POUR DE VRAI.
    //
    //    MESURÉ : sans ce double, `_sendNativeNotification` journalisait
    //      AlertService[§3] file : propriétaire natif indisponible,
    //                                  enfilement NON effectué (aucune écriture de repli)
    //    c'est-à-dire que les DEUX voies de remise étaient absentes : le canal
    //    d'émission n'a pas de handler en test, et la file n'avait pas de
    //    propriétaire natif. Le verdict valait donc `false`, l'identifiant
    //    n'était pas consommé, et C7-2 / C7-3 ne pouvaient RIEN constater.
    //
    //    Le contrat est explicite : l'enfilement passe par le propriétaire
    //    natif UNIQUE (`FileNotifsNative`), aucune écriture de repli n'est
    //    faite depuis Dart — c'est voulu, pour ne pas recréer la clé à double
    //    préfixe. En test, ce propriétaire est donc REMPLACÉ par le double de
    //    file, qui écrit la clé logique réelle et la relit.
    //
    //    Ce que cela prouve, et rien de plus : le chemin Dart jusqu'à l'appel
    //    du propriétaire natif, avec ce propriétaire simulé. Aucune ligne de
    //    Kotlin n'est exécutée (voir l'en-tête du fichier).
    installerDoubleCanalFileNotifs(null, refleterLeStockage: true);
    AlertService.instance.reinitialiserChaineFilePourTest();
    // État ELO remis à zéro — la méthode de réinitialisation de production
    // (elle vide `_ratings` ET persiste un état vide).
    await EloService.instance.executerResetComplet(() async {});
    await EloService.instance.rechargerDepuisStockage();
    await SurveillanceEloService.instance.reinitialiser();
    await CoordinationSurveillanceElo.instance.rafraichirCache();
  });

  // ══════════════════════════════════════════════════════════════════════
  //  C1 — MISE À JOUR ELO → ENTRÉE EN SURVEILLANCE → PERSISTANCE
  // ══════════════════════════════════════════════════════════════════════
  group('C1 — mise à jour ELO réelle puis entrée en surveillance', () {
    test('C1-1 le vrai calcul ELO rend le cheval éligible', () async {
      await faireProgresserParVraiesArrivees('IDEAL DU CHENE');

      final EloScore s = EloService.instance.getScore(
        'IDEAL DU CHENE',
        discipline: 'Trot Attelé',
      );
      // Les valeurs sont celles PRODUITES par les formules existantes.
      expect(s.rating, greaterThan(1600), reason: 'rating réel = ${s.rating}');
      expect(s.nbCourses, greaterThanOrEqualTo(5),
          reason: 'nbCourses réel = ${s.nbCourses}');
      expect(s.variationMois, greaterThan(60),
          reason: 'variation réelle = ${s.variationMois}');
    });

    test('C1-2 actualiserDepuisElo fait entrer le cheval et le persiste',
        () async {
      await faireProgresserParVraiesArrivees('IDEAL DU CHENE');
      final RepercussionSurveillanceElo r =
          await CoordinationSurveillanceElo.instance.actualiserDepuisElo();
      expect(r.bilan.ajoutes, greaterThanOrEqualTo(1));
      expect(r.ecritureNecessaire, isTrue);

      // Relecture DEPUIS LE STOCKAGE : ce n'est pas le retour qui est testé.
      final Map<String, ChevalSurveille> relu =
          await SurveillanceEloService.instance.charger();
      expect(relu.keys.any((k) => k.startsWith('IDEAL DU CHENE|')), isTrue);
    });

    test('C1-3 la clé persistée est bien NOM|DISCIPLINE', () async {
      await faireProgresserParVraiesArrivees('IDEAL DU CHENE');
      await CoordinationSurveillanceElo.instance.actualiserDepuisElo();
      final Map<String, ChevalSurveille> relu =
          await SurveillanceEloService.instance.charger();
      final ChevalSurveille c =
          relu.values.firstWhere((e) => e.nom == 'IDEAL DU CHENE');
      expect(c.cle, 'IDEAL DU CHENE|TROT_ATTELE');
      expect(c.discipline, 'TROT_ATTELE');
    });

    test('C1-4 un cheval qui ne satisfait pas les critères n\'entre pas',
        () async {
      // Deux arrivées seulement : moins de 5 courses.
      await faireProgresserParVraiesArrivees('JEUNE POULAIN', victoires: 2);
      final RepercussionSurveillanceElo r =
          await CoordinationSurveillanceElo.instance.actualiserDepuisElo();
      expect(r.bilan.ajoutes, 0);
      final Map<String, ChevalSurveille> relu =
          await SurveillanceEloService.instance.charger();
      expect(relu.values.any((e) => e.nom == 'JEUNE POULAIN'), isFalse);
    });

    test('C1-5 sans rating chargé, la liste n\'est PAS écrasée', () async {
      // On fabrique une liste non vide, puis on force EloService à vide.
      SharedPreferences.setMockInitialValues(<String, Object>{
        'surveillance_elo_v1': '{"v":1,"chevaux":['
            '{"cle":"TEMOIN|PLAT","nom":"TEMOIN","disc":"PLAT",'
            '"rating":1700,"var":90,"nb":9}]}',
      });
      await SurveillanceEloService.instance.reinitialiser();
      // On remet la liste en place (reinitialiser l'a effacée).
      SharedPreferences.setMockInitialValues(<String, Object>{
        'surveillance_elo_v1': '{"v":1,"chevaux":['
            '{"cle":"TEMOIN|PLAT","nom":"TEMOIN","disc":"PLAT",'
            '"rating":1700,"var":90,"nb":9}]}',
      });
      await CoordinationSurveillanceElo.instance.rafraichirCache();
      expect(CoordinationSurveillanceElo.instance.nbCache, 1);

      // `_ratings` est vide dans ce test : l'actualisation doit être un no-op.
      if (EloService.instance.nbChevauxSuivis == 0) {
        final RepercussionSurveillanceElo r =
            await CoordinationSurveillanceElo.instance.actualiserDepuisElo();
        expect(r.bilan.ecritureNecessaire, isFalse);
        expect((await SurveillanceEloService.instance.charger()).length, 1,
            reason: 'une absence de ratings ne doit jamais vider la liste');
      }
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  //  C2 — PROGRAMME → IDENTIFICATION → NOTIFICATION → DÉDUPLICATION
  // ══════════════════════════════════════════════════════════════════════
  group('C2 — détection dans le programme et émission', () {
    test('C2-1 cheval surveillé présent : 1 correspondance, 1 notification',
        () async {
      await faireProgresserParVraiesArrivees('IDEAL DU CHENE');
      await CoordinationSurveillanceElo.instance.actualiserDepuisElo();

      final List<ZtReunion> prog = <ZtReunion>[
        reunion(courses: <ZtCourse>[
          course(partants: <ZtPartant>[
            partant(nom: 'IDEAL DU CHENE', numero: '1'),
            partant(nom: 'INCONNU', numero: '2'),
          ]),
        ]),
      ];

      final RepercussionSurveillanceElo r = await CoordinationSurveillanceElo
          .instance
          .detecterDansProgramme(prog);
      expect(r.correspondancesTrouvees, 1);
      expect(r.notificationsEmises, 1);
    });

    test('C2-2 second passage : aucune seconde notification (déduplication)',
        () async {
      await faireProgresserParVraiesArrivees('IDEAL DU CHENE');
      await CoordinationSurveillanceElo.instance.actualiserDepuisElo();
      final List<ZtReunion> prog = <ZtReunion>[
        reunion(courses: <ZtCourse>[
          course(partants: <ZtPartant>[
            partant(nom: 'IDEAL DU CHENE', numero: '1'),
          ]),
        ]),
      ];

      final RepercussionSurveillanceElo r1 = await CoordinationSurveillanceElo
          .instance
          .detecterDansProgramme(prog);
      expect(r1.notificationsEmises, 1);

      // ⚠️ MÊME PROCESSUS, donc `_sentAlertIds` est en mémoire : la
      //    déduplication est ici une déduplication d'identifiant.
      final RepercussionSurveillanceElo r2 = await CoordinationSurveillanceElo
          .instance
          .detecterDansProgramme(prog);
      expect(r2.correspondancesTrouvees, 1, reason: 'la course est connue');
      expect(r2.notificationsEmises, 0, reason: 'mais déjà notifiée');
    });

    test('C2-3 deux courses différentes = deux notifications', () async {
      await faireProgresserParVraiesArrivees('IDEAL DU CHENE');
      await CoordinationSurveillanceElo.instance.actualiserDepuisElo();
      final List<ZtReunion> prog = <ZtReunion>[
        reunion(code: 'R1', courses: <ZtCourse>[
          course(numCourse: 1, partants: <ZtPartant>[
            partant(nom: 'IDEAL DU CHENE', numero: '1'),
          ]),
          course(numCourse: 2, partants: <ZtPartant>[
            partant(nom: 'IDEAL DU CHENE', numero: '3'),
          ]),
        ]),
      ];
      final RepercussionSurveillanceElo r = await CoordinationSurveillanceElo
          .instance
          .detecterDansProgramme(prog);
      expect(r.correspondancesTrouvees, 2);
      expect(r.notificationsEmises, 2,
          reason: 'une notification ELO par cheval ET par course');
    });

    test('C2-4 non-partant jamais signalé', () async {
      await faireProgresserParVraiesArrivees('IDEAL DU CHENE');
      await CoordinationSurveillanceElo.instance.actualiserDepuisElo();
      final List<ZtReunion> prog = <ZtReunion>[
        reunion(courses: <ZtCourse>[
          course(partants: <ZtPartant>[
            partant(nom: 'IDEAL DU CHENE', statut: 'NON_PARTANT'),
          ]),
        ]),
      ];
      final RepercussionSurveillanceElo r = await CoordinationSurveillanceElo
          .instance
          .detecterDansProgramme(prog);
      expect(r.nonPartantsIgnores, 1);
      expect(r.correspondancesTrouvees, 0);
      expect(r.notificationsEmises, 0);
    });

    test('C2-5 cheval non surveillé : aucune correspondance', () async {
      final List<ZtReunion> prog = <ZtReunion>[
        reunion(courses: <ZtCourse>[
          course(partants: <ZtPartant>[partant(nom: 'TOTAL INCONNU')]),
        ]),
      ];
      final RepercussionSurveillanceElo r = await CoordinationSurveillanceElo
          .instance
          .detecterDansProgramme(prog);
      expect(r.correspondancesTrouvees, 0);
      expect(r.notificationsEmises, 0);
    });

    test('C2-6 liste vide : aucun travail inutile', () async {
      final List<ZtReunion> prog = <ZtReunion>[
        reunion(courses: <ZtCourse>[
          course(partants: <ZtPartant>[partant(nom: 'PEU IMPORTE')]),
        ]),
      ];
      final RepercussionSurveillanceElo r = await CoordinationSurveillanceElo
          .instance
          .detecterDansProgramme(prog);
      expect(r.correspondancesTrouvees, 0);
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  //  C3 — IDENTITÉ : discipline, homonymes, identifiant fournisseur
  // ══════════════════════════════════════════════════════════════════════
  group('C3 — identités et disciplines', () {
    test('C3-1 discipline différente : pas de correspondance', () async {
      // Le cheval est surveillé en TROT ; la course est du PLAT.
      await SurveillanceEloService.instance.reevaluer(<EtatEloCheval>[
        const EtatEloCheval(
          nom: 'IDEAL DU CHENE',
          discipline: 'TROT_ATTELE',
          rating: 1685,
          progressionMois: 75,
          nbCourses: 8,
        ),
      ]);
      await CoordinationSurveillanceElo.instance.rafraichirCache();

      final List<ZtReunion> prog = <ZtReunion>[
        reunion(courses: <ZtCourse>[
          course(type: 'Plat', partants: <ZtPartant>[
            partant(nom: 'IDEAL DU CHENE'),
          ]),
        ]),
      ];
      final RepercussionSurveillanceElo r = await CoordinationSurveillanceElo
          .instance
          .detecterDansProgramme(prog);
      expect(r.correspondancesTrouvees, 0,
          reason: 'la clé ELO contient la discipline');
    });

    test('C3-2 identifiants fournisseur divergents : refus explicite',
        () async {
      await SurveillanceEloService.instance.reevaluer(<EtatEloCheval>[
        const EtatEloCheval(
          nom: 'IDEAL DU CHENE',
          discipline: 'TROT_ATTELE',
          rating: 1685,
          progressionMois: 75,
          nbCourses: 8,
          idFournisseur: 'AA111',
        ),
      ]);
      await CoordinationSurveillanceElo.instance.rafraichirCache();

      final List<ZtReunion> prog = <ZtReunion>[
        reunion(courses: <ZtCourse>[
          course(partants: <ZtPartant>[
            // Même nom, MAIS identifiant fournisseur différent ⇒ autre cheval.
            partant(nom: 'IDEAL DU CHENE', idFournisseur: 'ZZ999'),
          ]),
        ]),
      ];
      final RepercussionSurveillanceElo r = await CoordinationSurveillanceElo
          .instance
          .detecterDansProgramme(prog);
      expect(r.refusesIdentiteDivergente, 1);
      expect(r.notificationsEmises, 0);
    });

    test('C3-3 identifiant fournisseur identique : correspondance acceptée',
        () async {
      await SurveillanceEloService.instance.reevaluer(<EtatEloCheval>[
        const EtatEloCheval(
          nom: 'IDEAL DU CHENE',
          discipline: 'TROT_ATTELE',
          rating: 1685,
          progressionMois: 75,
          nbCourses: 8,
          idFournisseur: 'AA111',
        ),
      ]);
      await CoordinationSurveillanceElo.instance.rafraichirCache();
      final List<ZtReunion> prog = <ZtReunion>[
        reunion(courses: <ZtCourse>[
          course(partants: <ZtPartant>[
            partant(nom: 'IDEAL DU CHENE', idFournisseur: 'AA111'),
          ]),
        ]),
      ];
      final RepercussionSurveillanceElo r = await CoordinationSurveillanceElo
          .instance
          .detecterDansProgramme(prog);
      expect(r.correspondancesTrouvees, 1);
      expect(r.refusesIdentiteDivergente, 0);
    });

    test(
        'C3-4 homonymes de disciplines différentes : deux surveillances '
        'distinctes, chacune notifiée dans sa discipline', () async {
      await SurveillanceEloService.instance.reevaluer(<EtatEloCheval>[
        const EtatEloCheval(
          nom: 'MEME NOM',
          discipline: 'TROT_ATTELE',
          rating: 1700,
          progressionMois: 80,
          nbCourses: 9,
        ),
        const EtatEloCheval(
          nom: 'MEME NOM',
          discipline: 'PLAT',
          rating: 1750,
          progressionMois: 95,
          nbCourses: 12,
        ),
      ]);
      await CoordinationSurveillanceElo.instance.rafraichirCache();

      final RepercussionSurveillanceElo r =
          await CoordinationSurveillanceElo.instance.detecterDansProgramme(
        <ZtReunion>[
          reunion(courses: <ZtCourse>[
            course(numCourse: 1, type: 'Trot Attelé', partants: <ZtPartant>[
              partant(nom: 'MEME NOM'),
            ]),
            course(numCourse: 2, type: 'Plat', partants: <ZtPartant>[
              partant(nom: 'MEME NOM'),
            ]),
          ]),
        ],
      );
      expect(r.correspondancesTrouvees, 2);
      expect(r.notificationsEmises, 2);
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  //  C4 — COURSES PASSÉES / DATE INCOMPLÈTE
  // ══════════════════════════════════════════════════════════════════════
  group('C4 — courses passées', () {
    test('C4-1 course d\'hier : ignorée, aucune notification', () async {
      await SurveillanceEloService.instance.reevaluer(<EtatEloCheval>[
        const EtatEloCheval(
          nom: 'IDEAL DU CHENE',
          discipline: 'TROT_ATTELE',
          rating: 1685,
          progressionMois: 75,
          nbCourses: 8,
        ),
      ]);
      await CoordinationSurveillanceElo.instance.rafraichirCache();

      final List<ZtReunion> prog = <ZtReunion>[
        reunion(dateStr: '01012020', courses: <ZtCourse>[
          course(dateStr: '01012020', heure: '14:00', partants: <ZtPartant>[
            partant(nom: 'IDEAL DU CHENE'),
          ]),
        ]),
      ];
      final RepercussionSurveillanceElo r = await CoordinationSurveillanceElo
          .instance
          .detecterDansProgramme(prog);
      expect(r.coursesPasseesIgnorees, 1);
      expect(r.notificationsEmises, 0);
    });

    test('C4-2 dateStr incomplète : aucune conclusion de péremption', () async {
      await SurveillanceEloService.instance.reevaluer(<EtatEloCheval>[
        const EtatEloCheval(
          nom: 'IDEAL DU CHENE',
          discipline: 'TROT_ATTELE',
          rating: 1685,
          progressionMois: 75,
          nbCourses: 8,
        ),
      ]);
      await CoordinationSurveillanceElo.instance.rafraichirCache();

      final List<ZtReunion> prog = <ZtReunion>[
        reunion(dateStr: '', courses: <ZtCourse>[
          course(dateStr: '', heure: '14:00', partants: <ZtPartant>[
            partant(nom: 'IDEAL DU CHENE'),
          ]),
        ]),
      ];
      final RepercussionSurveillanceElo r = await CoordinationSurveillanceElo
          .instance
          .detecterDansProgramme(prog);
      // Sans date complète, `heureDateTime` rend un repère lointain : on ne
      // doit PAS en déduire que la course est passée.
      expect(r.coursesPasseesIgnorees, 0);
      expect(r.correspondancesTrouvees, 1);
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  //  C5 — RETRAIT PUIS RÉINTÉGRATION, INDICATEUR VISUEL
  // ══════════════════════════════════════════════════════════════════════
  group('C5 — retrait / réintégration / indicateur', () {
    testWidgets(
        'C5-1 indicateur présent, puis absent après retrait, '
        'puis de nouveau présent après réintégration', (WidgetTester t) async {
      Future<void> pomper() async {
        await t.pumpWidget(MaterialApp(
          home: Scaffold(
            body: BadgeEloProgression(
              nomCheval: 'IDEAL DU CHENE',
              discipline: 'Trot Attelé',
            ),
          ),
        ));
      }

      // 1) Surveillé → indicateur visible avec les VRAIES valeurs.
      await SurveillanceEloService.instance.reevaluer(<EtatEloCheval>[
        const EtatEloCheval(
          nom: 'IDEAL DU CHENE',
          discipline: 'TROT_ATTELE',
          rating: 1685,
          progressionMois: 75,
          nbCourses: 8,
        ),
      ]);
      await CoordinationSurveillanceElo.instance.rafraichirCache();
      await pomper();
      expect(find.text('ELO en progression'), findsOneWidget);
      expect(find.textContaining('1\u202F685'), findsOneWidget);
      expect(find.textContaining('+75'), findsOneWidget);

      // 2) Retrait (critère cassé) → indicateur DISPARU.
      await SurveillanceEloService.instance.reevaluer(<EtatEloCheval>[
        const EtatEloCheval(
          nom: 'IDEAL DU CHENE',
          discipline: 'TROT_ATTELE',
          rating: 1685,
          progressionMois: 10, // < 60
          nbCourses: 8,
        ),
      ]);
      await CoordinationSurveillanceElo.instance.rafraichirCache();
      await pomper();
      expect(find.text('ELO en progression'), findsNothing);

      // 3) Réintégration → indicateur de RETOUR.
      await SurveillanceEloService.instance.reevaluer(<EtatEloCheval>[
        const EtatEloCheval(
          nom: 'IDEAL DU CHENE',
          discipline: 'TROT_ATTELE',
          rating: 1720,
          progressionMois: 88,
          nbCourses: 10,
        ),
      ]);
      await CoordinationSurveillanceElo.instance.rafraichirCache();
      await pomper();
      expect(find.text('ELO en progression'), findsOneWidget);
      expect(find.textContaining('1\u202F720'), findsOneWidget);
    });

    testWidgets('C5-2 cheval non surveillé : le widget ne rend RIEN',
        (WidgetTester t) async {
      await CoordinationSurveillanceElo.instance.rafraichirCache();
      await t.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: BadgeEloProgression(
            nomCheval: 'PERSONNE',
            discipline: 'Trot Attelé',
          ),
        ),
      ));
      expect(find.text('ELO en progression'), findsNothing);
    });

    testWidgets('C5-3 discipline différente : aucun indicateur',
        (WidgetTester t) async {
      await SurveillanceEloService.instance.reevaluer(<EtatEloCheval>[
        const EtatEloCheval(
          nom: 'IDEAL DU CHENE',
          discipline: 'TROT_ATTELE',
          rating: 1685,
          progressionMois: 75,
          nbCourses: 8,
        ),
      ]);
      await CoordinationSurveillanceElo.instance.rafraichirCache();
      await t.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: BadgeEloProgression(
            nomCheval: 'IDEAL DU CHENE',
            discipline: 'Plat',
          ),
        ),
      ));
      expect(find.text('ELO en progression'), findsNothing);
    });

    testWidgets(
        'C5-5 ★ RÉACTIVITÉ : l\'indicateur apparaît SANS reconstruire '
        'l\'écran ni rouvrir la course (§5)', (WidgetTester t) async {
      // On monte le badge avec la liste VIDE, une seule fois.
      await SurveillanceEloService.instance.reinitialiser();
      await CoordinationSurveillanceElo.instance.rafraichirCache();
      await t.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: BadgeEloProgression(
            nomCheval: 'IDEAL DU CHENE',
            discipline: 'Trot Attelé',
          ),
        ),
      ));
      expect(find.text('ELO en progression'), findsNothing);

      // Le cheval entre en surveillance AILLEURS dans l'application.
      await SurveillanceEloService.instance.reevaluer(<EtatEloCheval>[
        const EtatEloCheval(
          nom: 'IDEAL DU CHENE',
          discipline: 'TROT_ATTELE',
          rating: 1685,
          progressionMois: 75,
          nbCourses: 8,
        ),
      ]);
      await CoordinationSurveillanceElo.instance.rafraichirCache();

      // ⚠️ AUCUN `pumpWidget` : on ne remonte pas l'arbre. Un simple `pump`
      //    laisse le `ListenableBuilder` se reconstruire sur notification.
      await t.pump();
      expect(find.text('ELO en progression'), findsOneWidget,
          reason: 'l\'indicateur doit apparaître sans réouverture de l\'écran');

      // Et il disparaît de la même façon après retrait.
      await SurveillanceEloService.instance.reevaluer(<EtatEloCheval>[
        const EtatEloCheval(
          nom: 'IDEAL DU CHENE',
          discipline: 'TROT_ATTELE',
          rating: 1685,
          progressionMois: 10,
          nbCourses: 8,
        ),
      ]);
      await CoordinationSurveillanceElo.instance.rafraichirCache();
      await t.pump();
      expect(find.text('ELO en progression'), findsNothing,
          reason: 'l\'indicateur doit disparaître sans réouverture');
    });

    test('C5-6 le cache ne notifie QUE sur un changement réel', () async {
      await SurveillanceEloService.instance.reevaluer(<EtatEloCheval>[
        const EtatEloCheval(
          nom: 'IDEAL DU CHENE',
          discipline: 'TROT_ATTELE',
          rating: 1685,
          progressionMois: 75,
          nbCourses: 8,
        ),
      ]);
      int notifications = 0;
      void compter() => notifications++;
      CoordinationSurveillanceElo.instance.addListener(compter);
      await CoordinationSurveillanceElo.instance.rafraichirCache();
      final int apresPremier = notifications;
      // Deuxième rechargement SANS changement de contenu.
      await CoordinationSurveillanceElo.instance.rafraichirCache();
      CoordinationSurveillanceElo.instance.removeListener(compter);
      expect(apresPremier, 1, reason: 'premier chargement = 1 notification');
      expect(notifications, 1,
          reason: 'un rechargement identique ne doit PAS notifier');
    });

    testWidgets('C5-4 cache jamais chargé : aucun indicateur inventé',
        (WidgetTester t) async {
      // Nouvelle instance impossible (singleton) : on simule l'état
      // « jamais chargé » en réinitialisant la liste puis en n'appelant PAS
      // `rafraichirCache` — le cache précédent est remplacé par une map vide
      // uniquement via rafraichirCache, donc on vérifie ici le cas réel :
      // liste vide ⇒ aucun indicateur.
      await SurveillanceEloService.instance.reinitialiser();
      await CoordinationSurveillanceElo.instance.rafraichirCache();
      await t.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: BadgeEloProgression(
            nomCheval: 'IDEAL DU CHENE',
            discipline: 'Trot Attelé',
          ),
        ),
      ));
      expect(find.text('ELO en progression'), findsNothing);
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  //  C6 — NOTIFICATION : contenu, réglage, périmètre, persistance
  // ══════════════════════════════════════════════════════════════════════
  group('C6 — émission par AlertService', () {
    ChevalSurveille chevalTemoin() => const ChevalSurveille(
          cle: 'IDEAL DU CHENE|TROT_ATTELE',
          nom: 'IDEAL DU CHENE',
          discipline: 'TROT_ATTELE',
          rating: 1685,
          progressionMois: 75,
          nbCourses: 8,
          idFournisseur: '',
          premiereEntree: '2025-01-01T00:00:00.000',
          derniereActualisation: '2025-01-01T00:00:00.000',
        );

    test('C6-1 alerte réellement enregistrée dans l\'historique persisté',
        () async {
      final bool ok = AlertService.instance.signalerProgressionElo(
        cheval: chevalTemoin(),
        nomCourse: 'Prix de Test',
        hippodrome: 'Vincennes',
        dateStr: '31122099',
        numReunion: 1,
        numCourse: 3,
      );
      expect(ok, isTrue);
      // Laisser l'écriture se terminer (elle n'est pas attendue par la porte).
      await Future<void>.delayed(const Duration(milliseconds: 50));

      // ⚠️ TYPE DE STOCKAGE MESURÉ : `_save()` écrit `alert_history_v1` avec
      //    `setStringList` (une entrée JSON par alerte), PAS avec `setString`.
      //    Ma version précédente utilisait `getString` et levait
      //    « type 'List<String>' is not a subtype of type 'String?' ».
      //    C'était une erreur de TEST, pas du code de production.
      final SharedPreferences p = await SharedPreferences.getInstance();
      final List<String>? hist = p.getStringList('alert_history_v1');
      expect(hist, isNotNull, reason: 'historique persisté');
      expect(hist!.length, 1);
      final String ligne = hist.first;
      expect(ligne, contains('IDEAL DU CHENE'));
      expect(ligne, contains('1\u202F685'));
      expect(ligne, contains('+75'));
      expect(ligne, contains('Vincennes'));
    });

    test(
        'C6-2 identifiant de déduplication = cheval + discipline + date + '
        'course', () async {
      AlertService.instance.signalerProgressionElo(
        cheval: chevalTemoin(),
        nomCourse: 'Prix de Test',
        hippodrome: 'Vincennes',
        dateStr: '31122099',
        numReunion: 1,
        numCourse: 3,
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final SharedPreferences p = await SharedPreferences.getInstance();
      // `setStringList` → `getStringList` (mesuré, voir C6-1).
      final List<String> hist = p.getStringList('alert_history_v1')!;
      expect(hist.length, 1, reason: 'une seule alerte ELO émise');
      final Map<String, dynamic> premiere =
          jsonDecode(hist.first) as Map<String, dynamic>;
      expect(premiere['id'], 'elo::IDEAL DU CHENE|TROT_ATTELE::31122099::R1C3');
      expect(premiere['type'], AlertType.progressionElo.index);
    });

    test('C6-3 même cheval, même course, même date : une seule alerte',
        () async {
      for (int i = 0; i < 3; i++) {
        AlertService.instance.signalerProgressionElo(
          cheval: chevalTemoin(),
          nomCourse: 'Prix de Test',
          hippodrome: 'Vincennes',
          dateStr: '31122099',
          numReunion: 1,
          numCourse: 3,
        );
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final SharedPreferences p = await SharedPreferences.getInstance();
      final List<String> liste =
          p.getStringList('alert_history_v1') ?? <String>[];
      expect(liste.length, 1);
    });

    test('C6-4 réglage désactivé : aucune alerte', () async {
      await AlertService.instance.updateConfig(
        AlertService.instance.config.copyWith(activerProgressionElo: false),
      );
      final bool ok = AlertService.instance.signalerProgressionElo(
        cheval: chevalTemoin(),
        nomCourse: 'Prix de Test',
        hippodrome: 'Vincennes',
        dateStr: '31122099',
        numReunion: 1,
        numCourse: 4,
      );
      expect(ok, isFalse);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final SharedPreferences p = await SharedPreferences.getInstance();
      // `setStringList` → `getStringList` (mesuré en C6-1).
      final List<String> hist =
          p.getStringList('alert_history_v1') ?? <String>[];
      expect(hist.any((e) => e.contains('progressionElo')), isFalse);
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  //  C8 — DÉCISIONS UTILISATEUR (§3) : INDÉPENDANCE ET DÉCOUPLAGE
  // ══════════════════════════════════════════════════════════════════════
  group('C8 — indépendance vis-à-vis des favoris et du réglage', () {
    ChevalSurveille c() => const ChevalSurveille(
          cle: 'IDEAL DU CHENE|TROT_ATTELE',
          nom: 'IDEAL DU CHENE',
          discipline: 'TROT_ATTELE',
          rating: 1685,
          progressionMois: 75,
          nbCourses: 8,
          idFournisseur: '',
          premiereEntree: '2025-01-01T00:00:00.000',
          derniereActualisation: '2025-01-01T00:00:00.000',
        );

    test(
        'C8-1 périmètre « favoris seulement » : la notification ELO part '
        'quand même (décision §3)', () async {
      // Configuration EXACTE qui, avant correction, rendait la famille
      // silencieuse : aucune course « toutes », uniquement les favoris, et la
      // course testée n'est PAS un favori.
      await AlertService.instance.updateConfig(
        AlertConfig.defaut.copyWith(
          scopeToutes: false,
          scopeFavoris: true,
          scopeSuivies: false,
        ),
      );
      final bool ok = AlertService.instance.signalerProgressionElo(
        cheval: c(),
        nomCourse: 'Prix de Test',
        hippodrome: 'Vincennes',
        dateStr: '31122099',
        numReunion: 7,
        numCourse: 7,
      );
      expect(ok, isTrue,
          reason: 'un filtre de périmètre ne doit pas contredire la décision');
    });

    test(
        'C8-2 périmètre « suivies seulement » : la notification ELO part '
        'quand même (décision §3)', () async {
      await AlertService.instance.updateConfig(
        AlertConfig.defaut.copyWith(
          scopeToutes: false,
          scopeFavoris: false,
          scopeSuivies: true,
        ),
      );
      final bool ok = AlertService.instance.signalerProgressionElo(
        cheval: c(),
        nomCourse: 'Prix de Test',
        hippodrome: 'Vincennes',
        dateStr: '31122099',
        numReunion: 8,
        numCourse: 8,
      );
      expect(ok, isTrue);
    });

    test(
        'C8-3 notifications ELO DÉSACTIVÉES : la surveillance et '
        'l\'indicateur continuent de fonctionner', () async {
      // Cheval réellement éligible, placé en surveillance.
      await SurveillanceEloService.instance.reevaluer(<EtatEloCheval>[
        const EtatEloCheval(
          nom: 'IDEAL DU CHENE',
          discipline: 'TROT_ATTELE',
          rating: 1685,
          progressionMois: 75,
          nbCourses: 8,
        ),
      ]);
      await CoordinationSurveillanceElo.instance.rafraichirCache();
      expect(
          CoordinationSurveillanceElo.instance
              .indicateurPour(nom: 'IDEAL DU CHENE', discipline: 'Trot Attelé'),
          isNotNull,
          reason: 'l\'indicateur existe AVANT désactivation');

      // Notification désactivée.
      await AlertService.instance.updateConfig(
        AlertConfig.defaut.copyWith(activerProgressionElo: false),
      );

      // Le cheval est toujours surveillé.
      expect(
          CoordinationSurveillanceElo.instance
              .indicateurPour(nom: 'IDEAL DU CHENE', discipline: 'Trot Attelé'),
          isNotNull,
          reason: 'la désactivation des notifications ne doit pas retirer '
              'le cheval de la surveillance');

      // Et la liste persistée est intacte.
      expect((await SurveillanceEloService.instance.charger()).length, 1);

      // La détection le trouve toujours, mais n'émet pas.
      final RepercussionSurveillanceElo r =
          await CoordinationSurveillanceElo.instance.detecterDansProgramme(
        <ZtReunion>[
          reunion(courses: <ZtCourse>[
            course(partants: <ZtPartant>[
              partant(nom: 'IDEAL DU CHENE'),
            ]),
          ]),
        ],
      );
      expect(r.correspondancesTrouvees, 1,
          reason: 'la détection est indépendante de la notification');
      expect(r.notificationsEmises, 0,
          reason: 'mais le réglage interdit l\'émission');
    });

    test(
        'C8-4 identité de course inexploitable : pas de notification '
        '(condition d\'intégrité, pas de périmètre)', () async {
      final bool ok = AlertService.instance.signalerProgressionElo(
        cheval: c(),
        nomCourse: 'Prix de Test',
        hippodrome: 'Vincennes',
        dateStr: '31122099',
        numReunion: 0,
        numCourse: 0,
      );
      expect(ok, isFalse,
          reason: 'sans numR/numC, « une notification par cheval et par '
              'course » ne serait plus garanti');
    });

    test('C8-5 le retour de signalerProgressionElo est FIDÈLE sur un doublon',
        () async {
      final bool premier = AlertService.instance.signalerProgressionElo(
        cheval: c(),
        nomCourse: 'Prix de Test',
        hippodrome: 'Vincennes',
        dateStr: '31122099',
        numReunion: 2,
        numCourse: 9,
      );
      expect(premier, isTrue);
      final bool second = AlertService.instance.signalerProgressionElo(
        cheval: c(),
        nomCourse: 'Prix de Test',
        hippodrome: 'Vincennes',
        dateStr: '31122099',
        numReunion: 2,
        numCourse: 9,
      );
      // ⚠️ C'est l'anomalie de production corrigée : avant, le second appel
      //    rendait `true` alors qu'aucune alerte n'était enregistrée.
      expect(second, isFalse, reason: 'doublon réellement écarté');
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  //  C7 — REDÉMARRAGE : la déduplication et la surveillance persistent
  // ══════════════════════════════════════════════════════════════════════
  group('C7 — redémarrage et restauration', () {
    test('C7-1 après « redémarrage », la liste est rechargée à l\'identique',
        () async {
      await SurveillanceEloService.instance.reevaluer(<EtatEloCheval>[
        const EtatEloCheval(
          nom: 'IDEAL DU CHENE',
          discipline: 'TROT_ATTELE',
          rating: 1685,
          progressionMois: 75,
          nbCourses: 8,
        ),
      ]);
      // « Redémarrage » = cache perdu puis rechargé depuis le stockage.
      await CoordinationSurveillanceElo.instance.rafraichirCache();
      expect(CoordinationSurveillanceElo.instance.nbCache, 1);
      expect(
          CoordinationSurveillanceElo.instance
              .indicateurPour(nom: 'IDEAL DU CHENE', discipline: 'Trot Attelé'),
          isNotNull);
    });

    test('C7-2 la déduplication est persistée (alert_sent_ids_v1)', () async {
      AlertService.instance.signalerProgressionElo(
        cheval: const ChevalSurveille(
          cle: 'IDEAL DU CHENE|TROT_ATTELE',
          nom: 'IDEAL DU CHENE',
          discipline: 'TROT_ATTELE',
          rating: 1685,
          progressionMois: 75,
          nbCourses: 8,
          idFournisseur: '',
          premiereEntree: '2025-01-01T00:00:00.000',
          derniereActualisation: '2025-01-01T00:00:00.000',
        ),
        nomCourse: 'Prix de Test',
        hippodrome: 'Vincennes',
        dateStr: '31122099',
        numReunion: 1,
        numCourse: 5,
      );
      await Future<void>.delayed(const Duration(milliseconds: 80));
      final SharedPreferences p = await SharedPreferences.getInstance();
      // `setStringList` → `getStringList` (mesuré en C6-1).
      final List<String> ids =
          p.getStringList('alert_sent_ids_v1') ?? <String>[];
      expect(ids, isNotEmpty, reason: 'les identifiants émis sont persistés');
      expect(ids, contains('elo::IDEAL DU CHENE|TROT_ATTELE::31122099::R1C5'));
    });

    test('C7-3 la notification atterrit dans la file lue par Kotlin', () async {
      AlertService.instance.signalerProgressionElo(
        cheval: const ChevalSurveille(
          cle: 'IDEAL DU CHENE|TROT_ATTELE',
          nom: 'IDEAL DU CHENE',
          discipline: 'TROT_ATTELE',
          rating: 1685,
          progressionMois: 75,
          nbCourses: 8,
          idFournisseur: '',
          premiereEntree: '2025-01-01T00:00:00.000',
          derniereActualisation: '2025-01-01T00:00:00.000',
        ),
        nomCourse: 'Prix de Test',
        hippodrome: 'Vincennes',
        dateStr: '31122099',
        numReunion: 1,
        numCourse: 6,
      );
      // La file est écrite par `_sendNativeNotification`, non attendue par la
      // porte : on laisse le temps à l'écriture protégée de se terminer.
      await Future<void>.delayed(const Duration(milliseconds: 120));
      final SharedPreferences p = await SharedPreferences.getInstance();
      // ⚠️ FORME MESURÉE : `_enfilerNotifPersistee` écrit la file avec
      //    `setString` d'une LISTE de chaînes JSON-encodées. Les guillemets
      //    internes sont donc ÉCHAPPÉS ('\"cat\":\"elo\"'), et une recherche
      //    de `"cat":"elo"` littéral échoue. On décode au lieu de comparer
      //    du texte échappé.
      final String? file = p.getString('hippique_pending_notifs');
      expect(file, isNotNull, reason: 'file persistée alimentée');
      final List<dynamic> entrees = jsonDecode(file!) as List<dynamic>;
      expect(entrees, isNotEmpty);
      final Map<String, dynamic> e0 =
          jsonDecode(entrees.first as String) as Map<String, dynamic>;
      // Routage : « elo » ⇒ CatNotif.elo ⇒ canal CHANNEL_ELO côté Kotlin.
      expect(e0['cat'], 'elo');
      expect((e0['t'] as String), contains('ELO en progression'));
      expect((e0['m'] as String), contains('1\u202F685'));
      expect((e0['m'] as String), contains('+75 points/mois'));
    });
  });
}
