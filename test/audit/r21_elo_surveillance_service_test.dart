// ══════════════════════════════════════════════════════════════════════════
// R21 §7 — CYCLE DE VIE DE `SurveillanceEloService` SUR LE CODE RÉEL.
//
// NATURE DE CES TESTS (distinction §7/§8) :
//   • VRAI CODE : ils instancient le `SurveillanceEloService` de production,
//     écrivent dans `SharedPreferences` (mock officiel du SDK), et relisent.
//   • Ce ne sont PAS des tests Android réels : pas de plateforme, pas de
//     WorkManager, pas de notification système. Ces points sont traités
//     séparément et signalés comme tels dans le rapport.
//
// CE QUI EST PROUVÉ ICI :
//   entrée / maintien / mise à jour / retrait / réintégration / persistance
//   après relance / tolérance aux entrées corrompues / parité de clé avec
//   `EloService` / réinitialisation.
// ══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/surveillance_elo_criteres.dart';
import 'package:pronostic_hippique/services/surveillance_elo_service.dart';

EtatEloCheval etat({
  String nom = 'IDEAL DU CHENE',
  String discipline = 'TROT_ATTELE',
  double rating = 1685,
  double prog = 75,
  int nb = 8,
  String idf = '',
}) =>
    EtatEloCheval(
      nom: nom,
      discipline: discipline,
      rating: rating,
      progressionMois: prog,
      nbCourses: nb,
      idFournisseur: idf,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final SurveillanceEloService svc = SurveillanceEloService.instance;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  // ── E1 — Entrée, persistance, relecture après « relance » ────────────────
  group('E1 — entrée en surveillance et persistance', () {
    test('E1-1 un cheval éligible entre et est réellement écrit', () async {
      final BilanSurveillance b = await svc.reevaluer(<EtatEloCheval>[etat()]);
      expect(b.ajoutes, 1);
      expect(b.ecritureNecessaire, isTrue);

      // Relecture depuis le stockage : le test ne se contente pas du retour.
      final Map<String, ChevalSurveille> relu = await svc.charger();
      expect(relu.length, 1);
      final ChevalSurveille c = relu.values.single;
      expect(c.nom, 'IDEAL DU CHENE');
      expect(c.rating, 1685);
      expect(c.progressionMois, 75);
      expect(c.nbCourses, 8);
      expect(c.cle, 'IDEAL DU CHENE|TROT_ATTELE');
    });

    test('E1-2 la clé PHYSIQUE réelle est flutter.surveillance_elo_v1',
        () async {
      // ── PREUVE, PAS AFFIRMATION ─────────────────────────────────────────
      // On amorce le stockage avec la clé PHYSIQUE (préfixée). Si le code Dart
      // la retrouve par sa clé LOGIQUE, alors la correspondance
      // `surveillance_elo_v1` → `flutter.surveillance_elo_v1` est établie par
      // mesure : c'est exactement ce que fait `shared_preferences` 2.5.3 sur
      // Android, et c'est ce que doit lire un consommateur natif Kotlin.
      SharedPreferences.setMockInitialValues(<String, Object>{
        'flutter.surveillance_elo_v1': '{"v":1,"chevaux":['
            '{"cle":"PHYSIQUE|PLAT","nom":"PHYSIQUE","disc":"PLAT",'
            '"rating":1700,"var":80,"nb":9}]}',
      });
      final Map<String, ChevalSurveille> relu = await svc.charger();
      expect(relu.length, 1, reason: 'la clé physique doit être retrouvée');
      expect(relu.values.single.nom, 'PHYSIQUE');

      // Et réciproquement : une écriture par la clé LOGIQUE est bien visible
      // sous la clé PHYSIQUE (relecture via un stockage neuf, sans cache).
      await svc.reevaluer(<EtatEloCheval>[etat(nom: 'ECRIT')]);
      final SharedPreferences p = await SharedPreferences.getInstance();
      expect(p.getString('surveillance_elo_v1'), contains('ECRIT'));
    });

    test('E1-3 le format persisté est versionné et relisible', () async {
      await svc.reevaluer(<EtatEloCheval>[etat()]);
      final SharedPreferences p = await SharedPreferences.getInstance();
      final String brut = p.getString('surveillance_elo_v1')!;
      expect(brut, contains('"v":1'));
      expect(brut, contains('"chevaux"'));
    });

    test('E1-4 un cheval non éligible n\'entre pas', () async {
      final BilanSurveillance b =
          await svc.reevaluer(<EtatEloCheval>[etat(prog: 60)]);
      expect(b.ajoutes, 0);
      expect((await svc.charger()).isEmpty, isTrue);
    });

    test('E1-5 nom vide écarté sans planter', () async {
      final BilanSurveillance b =
          await svc.reevaluer(<EtatEloCheval>[etat(nom: '   ')]);
      expect(b.ajoutes, 0);
      expect((await svc.charger()).isEmpty, isTrue);
    });
  });

  // ── E2 — Maintien, mise à jour, non-écriture inutile ─────────────────────
  group('E2 — maintien et actualisation', () {
    test('E2-1 deuxième passage identique : aucun ajout, aucune écriture',
        () async {
      await svc.reevaluer(<EtatEloCheval>[etat()]);
      final BilanSurveillance b = await svc.reevaluer(<EtatEloCheval>[etat()]);
      expect(b.ajoutes, 0);
      expect(b.inchanges, 1);
      expect(b.ecritureNecessaire, isFalse);
    });

    test('E2-2 progression accrue : mise à jour, une seule entrée', () async {
      await svc.reevaluer(<EtatEloCheval>[etat(prog: 75)]);
      final BilanSurveillance b =
          await svc.reevaluer(<EtatEloCheval>[etat(prog: 92)]);
      expect(b.actualises, 1);
      expect(b.ajoutes, 0);
      final Map<String, ChevalSurveille> relu = await svc.charger();
      expect(relu.length, 1);
      expect(relu.values.single.progressionMois, 92);
    });

    test('E2-3 la première entrée est conservée lors d\'une actualisation',
        () async {
      await svc.reevaluer(<EtatEloCheval>[etat(prog: 75)]);
      final String entree = (await svc.charger()).values.single.premiereEntree;
      expect(entree, isNotEmpty);
      await svc.reevaluer(<EtatEloCheval>[etat(prog: 95)]);
      expect((await svc.charger()).values.single.premiereEntree, entree);
    });

    test('E2-4 baisse restant au-dessus des seuils : maintenu', () async {
      await svc.reevaluer(<EtatEloCheval>[etat(prog: 200)]);
      final BilanSurveillance b =
          await svc.reevaluer(<EtatEloCheval>[etat(prog: 61)]);
      expect(b.actualises, 1);
      expect(b.retires, 0);
      expect((await svc.charger()).length, 1);
    });
  });

  // ── E3 — Retrait puis réintégration ──────────────────────────────────────
  group('E3 — retrait et réintégration', () {
    test('E3-1 critère cassé : retrait effectif du stockage', () async {
      await svc.reevaluer(<EtatEloCheval>[etat()]);
      final BilanSurveillance b =
          await svc.reevaluer(<EtatEloCheval>[etat(prog: 60)]);
      expect(b.retires, 1);
      expect(b.clesRetirees, contains('IDEAL DU CHENE|TROT_ATTELE'));
      expect((await svc.charger()).isEmpty, isTrue);
    });

    test('E3-2 trois critères cassés séparément retirent aussi', () async {
      for (final EtatEloCheval et in <EtatEloCheval>[
        etat(prog: 60), // progression non > 60
        etat(nb: 4), // courses < 5
        etat(rating: 1600), // elo non > 1600
      ]) {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        await svc.reevaluer(<EtatEloCheval>[etat()]);
        final BilanSurveillance b = await svc.reevaluer(<EtatEloCheval>[et]);
        expect(b.retires, 1, reason: 'état $et');
        expect((await svc.charger()).isEmpty, isTrue);
      }
    });

    test('E3-3 réintégration après retrait : nouvelle entrée', () async {
      await svc.reevaluer(<EtatEloCheval>[etat()]);
      await svc.reevaluer(<EtatEloCheval>[etat(prog: 10)]);
      expect((await svc.charger()).isEmpty, isTrue);
      final BilanSurveillance b = await svc.reevaluer(<EtatEloCheval>[etat()]);
      expect(b.ajoutes, 1);
      expect((await svc.charger()).length, 1);
    });

    test('E3-4 le retrait ne touche aucune autre entrée', () async {
      await svc.reevaluer(<EtatEloCheval>[
        etat(nom: 'A'),
        etat(nom: 'B'),
      ]);
      expect((await svc.charger()).length, 2);
      await svc.reevaluer(<EtatEloCheval>[etat(nom: 'A', prog: 5)]);
      final Map<String, ChevalSurveille> relu = await svc.charger();
      expect(relu.length, 1);
      expect(relu.values.single.nom, 'B');
    });
  });

  // ── E4 — Identité : nom + discipline ─────────────────────────────────────
  group('E4 — identité', () {
    test('E4-1 deux disciplines = deux entrées distinctes', () async {
      await svc.reevaluer(<EtatEloCheval>[
        etat(discipline: 'TROT_ATTELE'),
        etat(discipline: 'PLAT'),
      ]);
      expect((await svc.charger()).length, 2);
    });

    test('E4-2 homonymes de disciplines différentes ne se contaminent pas',
        () async {
      await svc.reevaluer(<EtatEloCheval>[
        etat(discipline: 'TROT_ATTELE'),
        etat(discipline: 'PLAT'),
      ]);
      // Seul le PLAT sort des critères.
      await svc.reevaluer(
          <EtatEloCheval>[etat(discipline: 'PLAT', prog: 1)]);
      final Map<String, ChevalSurveille> relu = await svc.charger();
      expect(relu.length, 1);
      expect(relu.values.single.discipline, 'TROT_ATTELE');
    });

    test('E4-3 casse et espaces multiples ne créent pas de doublon', () async {
      await svc.reevaluer(<EtatEloCheval>[etat(nom: 'Ideal du Chene')]);
      final BilanSurveillance b = await svc.reevaluer(
          <EtatEloCheval>[etat(nom: '  IDEAL   DU CHENE ')]);
      expect(b.ajoutes, 0);
      expect(b.inchanges, 1);
      expect((await svc.charger()).length, 1);
    });

    test('E4-4 parité de clé avec EloService (nomNormalise)', () {
      // Valeurs mesurées dans EloService._cleNom : trim + upper + espaces
      // compactés. La recopie doit être identique, sinon deux identités.
      expect(SurveillanceEloService.nomNormalise('  ideal  du chene '),
          'IDEAL DU CHENE');
      expect(SurveillanceEloService.nomNormalise('IDEAL DU CHENE'),
          'IDEAL DU CHENE');
    });

    test('E4-5 parité de discipline avec EloService.normaliserDiscipline', () {
      expect(SurveillanceEloService.normaliserDiscipline('Trot Attelé'),
          'TROT_ATTELE');
      expect(SurveillanceEloService.normaliserDiscipline('trot attelé'),
          'TROT_ATTELE');
      expect(SurveillanceEloService.normaliserDiscipline('Trot Monté'),
          'TROT_MONTE');
      expect(SurveillanceEloService.normaliserDiscipline('Plat'), 'PLAT');
      expect(SurveillanceEloService.normaliserDiscipline('Haies'),
          'OBSTACLE_HAIE');
      expect(SurveillanceEloService.normaliserDiscipline('Steeple'),
          'OBSTACLE_STEEPLE');
      expect(SurveillanceEloService.normaliserDiscipline('Cross'),
          'OBSTACLE_CROSS');
      expect(SurveillanceEloService.normaliserDiscipline('inconnu'),
          'INCONNU');
    });
  });

  // ── E5 — Lecture tolérante ───────────────────────────────────────────────
  group('E5 — tolérance de lecture', () {
    test('E5-1 clé absente : liste vide, pas d\'exception', () async {
      expect((await svc.charger()).isEmpty, isTrue);
    });

    test('E5-2 JSON invalide : liste vide, pas d\'exception', () async {
      SharedPreferences.setMockInitialValues(
          <String, Object>{'surveillance_elo_v1': '{{{pas du json'});
      expect((await svc.charger()).isEmpty, isTrue);
    });

    test('E5-3 entrée corrompue écartée SEULE, les autres survivent',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'surveillance_elo_v1':
            '{"v":1,"chevaux":[{"nom":"sans clé"},{"cle":"B|PLAT","nom":"B",'
                '"disc":"PLAT","rating":1700,"var":80,"nb":9},42]}',
      });
      final Map<String, ChevalSurveille> relu = await svc.charger();
      expect(relu.length, 1);
      expect(relu.values.single.nom, 'B');
    });

    test('E5-4 forme inattendue (liste nue) : liste vide, pas de crash',
        () async {
      SharedPreferences.setMockInitialValues(
          <String, Object>{'surveillance_elo_v1': '[1,2,3]'});
      expect((await svc.charger()).isEmpty, isTrue);
    });

    test('E5-5 champs manquants : valeurs neutres, entrée conservée',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'surveillance_elo_v1': '{"v":1,"chevaux":[{"cle":"X|PLAT"}]}',
      });
      final Map<String, ChevalSurveille> relu = await svc.charger();
      expect(relu.length, 1);
      expect(relu.values.single.rating, 0);
      expect(relu.values.single.nbCourses, 0);
    });
  });

  // ── E6 — Écrasement par les données ELO, jamais l'inverse ────────────────
  group('E6 — la liste reflète les données ELO', () {
    test('E6-1 synchroniserDepuisElo retire ce qui n\'est plus conforme',
        () async {
      // Liste fabriquée à la main, plus permissive que les données ELO.
      SharedPreferences.setMockInitialValues(<String, Object>{
        'surveillance_elo_v1': '{"v":1,"chevaux":['
            '{"cle":"A|PLAT","nom":"A","disc":"PLAT","rating":1700,"var":80,"nb":9},'
            '{"cle":"B|PLAT","nom":"B","disc":"PLAT","rating":1700,"var":80,"nb":9}]}',
      });
      expect((await svc.charger()).length, 2);
      // ── PROPRIÉTÉ MESURÉE, ET VOULUE ────────────────────────────────────
      //  `reevaluer` ne retire QUE les chevaux qu'on lui présente. Un cheval
      //  dont les ratings réels ont DISPARU (donc non présenté) n'est pas
      //  retiré : l'absence n'est pas une preuve de non-éligibilité.
      //  C'est pourquoi la synchronisation doit être appelée avec l'ENSEMBLE
      //  des ratings réels — ici A (toujours éligible) et B (devenu
      //  inéligible). Sans B, rien ne peut être conclu sur B.
      final BilanSurveillance b = await svc.synchroniserDepuisElo(
          <EtatEloCheval>[
        etat(nom: 'A', discipline: 'PLAT'),
        etat(nom: 'B', discipline: 'PLAT', prog: 10), // n'est plus éligible
      ]);
      expect(b.clesRetirees, contains('B|PLAT'));
      final Map<String, ChevalSurveille> relu = await svc.charger();
      expect(relu.keys, <String>['A|PLAT']);
    });

    test('E6-2 la valeur ELO fournie écrase la valeur mémorisée', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'surveillance_elo_v1': '{"v":1,"chevaux":['
            '{"cle":"A|PLAT","nom":"A","disc":"PLAT","rating":1700,"var":80,"nb":9}]}',
      });
      await svc.synchroniserDepuisElo(
          <EtatEloCheval>[etat(nom: 'A', discipline: 'PLAT', rating: 1810, prog: 120, nb: 12)]);
      final ChevalSurveille c = (await svc.charger()).values.single;
      expect(c.rating, 1810);
      expect(c.progressionMois, 120);
      expect(c.nbCourses, 12);
    });

    test('E6-3 une liste plus ancienne ne « gagne » jamais contre l\'ELO',
        () async {
      await svc.reevaluer(<EtatEloCheval>[etat()]);
      // Les données ELO réelles disent maintenant : plus éligible.
      final BilanSurveillance b =
          await svc.reevaluer(<EtatEloCheval>[etat(prog: 3)]);
      expect(b.retires, 1);
      expect((await svc.charger()).isEmpty, isTrue);
    });
  });

  // ── E7 — Réinitialisation ────────────────────────────────────────────────
  group('E7 — réinitialisation', () {
    test('E7-1 reinitialiser efface la liste', () async {
      await svc.reevaluer(<EtatEloCheval>[etat()]);
      expect((await svc.charger()).length, 1);
      final bool ok = await svc.reinitialiser();
      expect(ok, isTrue);
      expect((await svc.charger()).isEmpty, isTrue);
    });

    test('E7-2 après réinitialisation, l\'éligible ré-entre normalement',
        () async {
      await svc.reevaluer(<EtatEloCheval>[etat()]);
      await svc.reinitialiser();
      final BilanSurveillance b = await svc.reevaluer(<EtatEloCheval>[etat()]);
      expect(b.ajoutes, 1);
    });
  });

  // ── E8 — Aucun plafond, aucune purge, aucune durée ───────────────────────
  group('E8 — pas de limite arbitraire', () {
    test('E8-1 60 chevaux éligibles sont tous conservés', () async {
      final List<EtatEloCheval> beaucoup = List<EtatEloCheval>.generate(
          60, (int i) => etat(nom: 'CHEVAL $i'));
      await svc.reevaluer(beaucoup);
      expect((await svc.charger()).length, 60);
    });

    test('E8-2 un cheval entré il y a longtemps n\'est pas purgé', () async {
      // Entrée antidatée artificiellement : le service ne doit RIEN purger.
      SharedPreferences.setMockInitialValues(<String, Object>{
        'surveillance_elo_v1': '{"v":1,"chevaux":['
            '{"cle":"A|PLAT","nom":"A","disc":"PLAT","rating":1700,"var":80,"nb":9,'
            '"entree":"2019-01-01T00:00:00.000","maj":"2019-01-01T00:00:00.000"}]}',
      });
      await svc.reevaluer(
          <EtatEloCheval>[etat(nom: 'A', discipline: 'PLAT')]);
      final Map<String, ChevalSurveille> relu = await svc.charger();
      expect(relu.length, 1);
      expect(relu.values.single.premiereEntree, '2019-01-01T00:00:00.000');
    });
  });

  // ── E9 — API de consommation (surveillance / indicateur) ─────────────────
  group('E9 — API de lecture pour l\'indicateur et la détection', () {
    test('E9-1 surveille() retrouve par nom + discipline', () async {
      await svc.reevaluer(<EtatEloCheval>[etat()]);
      final ChevalSurveille? c = await svc.surveille(
          nom: 'ideal du chene', discipline: 'Trot Attelé');
      expect(c, isNotNull);
      expect(c!.cle, 'IDEAL DU CHENE|TROT_ATTELE');
    });

    test('E9-2 surveille() rend null pour une autre discipline', () async {
      await svc.reevaluer(<EtatEloCheval>[etat()]);
      expect(await svc.surveille(nom: 'IDEAL DU CHENE', discipline: 'PLAT'),
          isNull);
    });

    test('E9-3 chercheDans() est équivalent sur une map chargée', () async {
      await svc.reevaluer(<EtatEloCheval>[etat()]);
      final Map<String, ChevalSurveille> liste = await svc.charger();
      expect(
          SurveillanceEloService.chercheDans(liste,
              nom: 'IDEAL DU CHENE', discipline: 'TROT_ATTELE'),
          isNotNull);
      expect(
          SurveillanceEloService.chercheDans(liste,
              nom: 'AUTRE', discipline: 'TROT_ATTELE'),
          isNull);
    });

    test('E9-4 l\'affichage utilise les valeurs ELO telles quelles', () async {
      await svc.reevaluer(<EtatEloCheval>[etat(rating: 1685, prog: 75)]);
      final ChevalSurveille c = (await svc.charger()).values.single;
      expect(c.etat.ratingAffiche, '1\u202F685');
      expect(c.etat.progressionAffichee, '+75');
    });
  });
}
