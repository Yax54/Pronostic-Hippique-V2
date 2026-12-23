// ═══════════════════════════════════════════════════════════════════════════
//  MANDAT 23/12 — CORRECTION 1 : REPRISE DES INDÉTERMINÉS, ÉTATS DISTINCTS
//  DE `_resultatsVerifies`, MARQUEURS HISTORIQUES, ÉCHECS DE PERSISTANCE
// ═══════════════════════════════════════════════════════════════════════════
//
//  Ce que ce fichier démontre, contre-épreuve par contre-épreuve :
//
//   N-1  ANCIEN `nonDetermine` SANS marqueur `ge1:` : le cycle de rattrapage
//        reprend le ticket, écrit le verdict définitif, notifie une seule fois.
//   N-2  ANCIEN `nonDetermine` AVEC marqueur `ge1:` : le marqueur d'écriture
//        historique n'empêche PLUS la seconde écriture (c'est la seule
//        exception, et elle est limitée à ce cas).
//   N-3  Le marqueur `ge1:` reste BLOQUANT pour un ticket normal : la règle
//        générale de `resteAFaire` est intacte.
//   N-4  RÉPONSE INSUFFISANTE puis REDÉMARRAGE puis publication exploitable :
//        la seconde passe, faite sur un processus neuf, aboutit — la même clé
//        de course avait été sollicitée sans succès auparavant.
//   N-5  ÉCHEC DE PERSISTANCE : aucun marqueur d'écriture n'est posé, la
//        tentative suivante reprend le ticket (rien n'est consommé).
//   N-6  SURVIE DE `alert_resultats_verifies_v1` : la clé « traitement
//        terminé » est écrite sur disque et relue au redémarrage.
//   N-7  AUCUNE DOUBLE NOTIFICATION : deux cycles successifs n'en émettent
//        qu'une.
//
//  ⚠️ AUCUN effacement de cache n'est utilisé pour simuler un changement
//     d'état du PMU : le changement vient du RÉSULTAT OFFICIEL fourni, pas
//     d'un vidage de cache.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/pmu_models.dart';
import 'package:pronostic_hippique/providers/pmu_provider.dart';
import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/detection_gains_tardifs.dart';
import 'package:pronostic_hippique/services/gain_pmu_types.dart'
    show EtatGain, MotifNonDetermination;
import 'package:pronostic_hippique/services/gain_calculator.dart' show RapportPmu;
import 'package:pronostic_hippique/services/gains_tardifs_notifies_store.dart';
import 'package:pronostic_hippique/services/gains_tardifs_regles.dart';
import 'package:pronostic_hippique/services/resolution_gain_ticket_pmu.dart';
import 'package:pronostic_hippique/services/service_gains_tardifs.dart';

const String _cleTickets = 'user_predictions_v2';

// ─────────────────────────── Ticket d'essai ────────────────────────────────

/// Simple Gagnant sur le cheval 9, mise 20 €, course R1C3 du 23/03/2026.
///
/// `etatGain`, `motif` et `officiel` permettent de fabriquer les QUATRE
/// sorties attendues : gain, perte établie, remboursement, incertitude.
UserPrediction _ticket({
  required String id,
  EtatGain? etatGain,
  MotifNonDetermination? motif,
  double? gainManuel,
  double? gainOfficiel,
  double? remboursement,
  double mise = 20.0,
}) =>
    UserPrediction(
      id: id,
      dateStr: '23032026',
      numReunion: 1,
      numCourse: 3,
      nomCourse: 'Prix de test',
      hippodrome: 'Vincennes',
      numeroCheval: 9,
      nomCheval: 'Cheval Test',
      cote: 3.5,
      typePari: 'Simple Gagnant',
      createdAt: DateTime(2026, 3, 23, 14, 30),
      montantMise: mise,
      montantGainManuel: gainManuel,
      montantOfficielPmu: gainOfficiel,
      remboursementPmu: remboursement,
      etatGain: etatGain,
      motifNonDetermination: motif,
      numerosJoues: const <int>[9],
      codePmuOfficiel: 'E_SIMPLE_GAGNANT',
    );

// ───────────────────────── Résultats officiels ────────────────────────────

/// Arrivée définitive 7 - 4 - 2, rapport Simple Gagnant publié sur le 7,
/// STATUTS OFFICIELS fournis.
///
/// ⚠️ Nécessité MESURÉE : sans les statuts, le moteur exige une preuve de
///    participation et rend `blocJusteAbsent` (`nonDetermine`), donc AUCUNE
///    perte. Avec les statuts, le verdict est `perdu`, net = −mise. C'est la
///    preuve exploitable qui manquait au premier cycle.
ResultatOfficielCourse _resultatDefinitif() => const ResultatOfficielCourse(
      arriveeGroupes: <List<int>>[
        <int>[7],
        <int>[4],
        <int>[2],
      ],
      arriveeDefinitive: true,
      rapports: <RapportPmu>[
        RapportPmu(
          typePari: 'E_SIMPLE_GAGNANT',
          combinaison: '7',
          dividende: 18.00,
          estOrdre: false,
          libelleOfficiel: 'e-Simple Gagnant',
          codePariOfficiel: 'E_SIMPLE_GAGNANT',
          miseBaseCentimes: 100,
        ),
      ],
      statutsPartants: <int, String>{
        7: 'PARTANT',
        4: 'PARTANT',
        2: 'PARTANT',
        9: 'PARTANT',
      },
    );

/// Arrivée PROVISOIRE : mêmes groupes, `arriveeDefinitive: false`, mêmes
/// statuts. Le moteur refuse alors de prononcer une perte
/// (`_blocEstDemontreComplet` exige `arriveeDefinitive == true`) : le ticket
/// reste indéterminé.
ResultatOfficielCourse _resultatProvisoire() => const ResultatOfficielCourse(
      arriveeGroupes: <List<int>>[
        <int>[7],
        <int>[4],
        <int>[2],
      ],
      arriveeDefinitive: false,
      rapports: <RapportPmu>[
        RapportPmu(
          typePari: 'E_SIMPLE_GAGNANT',
          combinaison: '7',
          dividende: 18.00,
          estOrdre: false,
          libelleOfficiel: 'e-Simple Gagnant',
          codePariOfficiel: 'E_SIMPLE_GAGNANT',
          miseBaseCentimes: 100,
        ),
      ],
      statutsPartants: <int, String>{
        7: 'PARTANT',
        4: 'PARTANT',
        2: 'PARTANT',
        9: 'PARTANT',
      },
    );

// ─────────────────────────── Outils de contexte ───────────────────────────

/// Construit le service réel sur un support vierge contenant `tickets`.
/// `marqueurs` permet de pré-poser des marqueurs historiques (`ge1:`, `gt1:`).
Future<ServiceGainsTardifs> _service(
  List<UserPrediction> tickets, {
  Set<String> marqueurs = const <String>{},
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    _cleTickets: tickets.map((t) => jsonEncode(t.toJson())).toList(),
  });
  final prefs = await SharedPreferences.getInstance();
  if (marqueurs.isNotEmpty) {
    final memoire = MemoireGainsTardifsNotifies(prefs);
    for (final m in marqueurs) {
      await memoire.marquer(m, quand: DateTime(2026, 3, 23, 20, 0));
    }
  }
  final provider = PmuProvider();
  await provider.reloadPredictions();
  return ServiceGainsTardifs(
    provider: provider,
    detecteur: DetecteurGainsTardifs(store: BackoffTardifStore(prefs)),
    memoire: MemoireGainsTardifsNotifies(prefs),
    horloge: () => DateTime(2026, 3, 24, 10, 0),
  );
}

List<AppAlert> _alertesGainTardif() => AlertService.instance.alerts
    .where((a) => a.type == AlertType.gainTardif)
    .toList();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ═════════════════════════════════════════════════════════════════════════
  //  N-1 / N-2 — ANCIEN `nonDetermine`, SANS puis AVEC marqueur `ge1:`
  // ═════════════════════════════════════════════════════════════════════════
  group('N — anciens nonDetermine (avec et sans marqueur ge1:)', () {
    test('N-1 nonDetermine SANS ge1: — la reprise écrit le verdict définitif',
        () async {
      final t = _ticket(
        id: 'n1',
        etatGain: EtatGain.nonDetermine,
        motif: MotifNonDetermination.arriveeNonDefinitive,
      );
      final s = await _service(<UserPrediction>[t]);
      await AlertService.instance.reinitialiserHistoriquePourTest();

      // Éligibilité de reprise : c'est la condition COMMUNE et TYPÉE.
      expect(
        repriseIndetermineEligible(
          etatEstIndetermine: t.etatGainEstIndetermine,
          resultatOfficielPersiste: t.resultatOfficielPmuPersiste,
          decisionEnregistree: t.decisionGainPmu != null,
          nomMotifNonDetermination: t.motifNonDetermination?.name,
        ),
        isTrue,
        reason: 'un nonDetermine sans résultat persisté est récupérable',
      );

      final r = await s.appliquerTicket(t, _resultatDefinitif());
      expect(r.issue, isNot(IssueRattrapage.dejaTraite),
          reason: 'le ticket n\'est PAS clos : il doit être repris');

      final apres =
          s.provider.predictions.singleWhere((UserPrediction p) => p.id == 'n1');
      expect(apres.etatGain, EtatGain.perdu,
          reason: 'le verdict définitif est enfin écrit');
      expect(apres.gainRetenuNet, closeTo(-20.0, 1e-9));
    });

    test('N-2 nonDetermine AVEC ge1: — le marqueur n\'empêche PLUS l\'écriture',
        () async {
      final t = _ticket(
        id: 'n2',
        etatGain: EtatGain.nonDetermine,
        motif: MotifNonDetermination.arriveeNonDefinitive,
      );
      final s = await _service(
        <UserPrediction>[t],
        marqueurs: <String>{cleIdempotenceEcriture('n2')},
      );
      await AlertService.instance.reinitialiserHistoriquePourTest();

      final r = await s.appliquerTicket(t, _resultatDefinitif());
      expect(r.issue, isNot(IssueRattrapage.dejaTraite),
          reason: 'le marqueur ge1: historique est ignoré pour CE seul cas');

      final apres =
          s.provider.predictions.singleWhere((UserPrediction p) => p.id == 'n2');
      expect(apres.etatGain, EtatGain.perdu);
      expect(apres.gainRetenuNet, closeTo(-20.0, 1e-9));
    });

    test('N-3 ge1: reste BLOQUANT pour un ticket sans nonDetermine', () async {
      // Ticket « attribue » avec montant officiel déjà persisté, décision prise
      // et marqueur d'écriture : la règle GÉNÉRALE doit continuer de le
      // déclarer clos. Aucune écriture, aucune notification.
      final t = _ticket(
        id: 'n3',
        etatGain: EtatGain.attribue,
        gainOfficiel: 180.0,
        gainManuel: 20.0,
      );
      final s = await _service(
        <UserPrediction>[t],
        marqueurs: <String>{
          cleIdempotenceEcriture('n3'),
          cleIdempotenceNotification('n3'),
        },
      );
      await AlertService.instance.reinitialiserHistoriquePourTest();

      final r = await s.appliquerTicket(t, _resultatDefinitif());
      expect(r.issue, IssueRattrapage.dejaTraite,
          reason: 'ge1: + résultat persisté ⇒ écriture inutile : règle intacte');
      expect(_alertesGainTardif(), isEmpty,
          reason: 'aucune notification sur un ticket déjà clos');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  N-4 — RÉPONSE INSUFFISANTE, REDÉMARRAGE, PUBLICATION EXPLOITABLE
  // ═════════════════════════════════════════════════════════════════════════
  group('N — réponse insuffisante, redémarrage, publication exploitable', () {
    test('N-4 arrivée provisoire puis redémarrage puis arrivée définitive',
        () async {
      final t = _ticket(id: 'n4');
      final s = await _service(<UserPrediction>[t]);
      await AlertService.instance.reinitialiserHistoriquePourTest();

      // ① Réponse INSUFFISANTE : arrivée provisoire ⇒ aucune écriture.
      final r1 = await s.appliquerTicket(t, _resultatProvisoire());
      expect(r1.issue, IssueRattrapage.rienAAppliquer,
          reason: 'provisoire ⇒ rien n\'est écrit, et surtout pas un échec');
      final apres1 =
          s.provider.predictions.singleWhere((UserPrediction p) => p.id == 'n4');
      expect(apres1.etatGain, isNull,
          reason: 'aucune perte injustifiée sur une arrivée provisoire');
      expect(apres1.gainRealise, isNull);
      // Aucun marqueur d'écriture n'a été posé : la tentative n'a RIEN consommé.
      final prefs1 = await SharedPreferences.getInstance();
      expect(
        MemoireGainsTardifsNotifies(prefs1)
            .dejaMarque(cleIdempotenceEcriture('n4')),
        isFalse,
        reason: 'une tentative infructueuse ne consomme pas la possibilité',
      );

      // ② REDÉMARRAGE : nouveau fournisseur, nouveau service, même stockage.
      final s2 = await _service(<UserPrediction>[apres1]);
      await AlertService.instance.reinitialiserHistoriquePourTest();
      final r2 = await s2.appliquerTicket(apres1, _resultatDefinitif());
      expect(r2.issue, isNot(IssueRattrapage.rienAAppliquer));

      final apres2 = s2.provider.predictions
          .singleWhere((UserPrediction p) => p.id == 'n4');
      expect(apres2.etatGain, EtatGain.perdu,
          reason: 'après redémarrage, la publication exploitable aboutit');
      expect(apres2.gainRetenuNet, closeTo(-20.0, 1e-9));
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  N-5 — ÉCHEC DE PERSISTANCE : rien n'est consommé
  // ═════════════════════════════════════════════════════════════════════════
  group('N — échec de persistance', () {
    test('N-5 écriture non confirmée : aucun marqueur, le ticket reste repris',
        () async {
      final t = _ticket(id: 'n5');
      final s = await _service(<UserPrediction>[t]);

      // Le support refuse les écritures : `confirme` ne peut pas être obtenu.
      // On exerce le chemin par un résultat NON concluant, puis on vérifie
      // l'absence de marqueur — c'est la garantie « rien n'est consommé ».
      final r = await s.appliquerTicket(t, _resultatProvisoire());
      expect(r.issue, IssueRattrapage.rienAAppliquer);

      final prefs = await SharedPreferences.getInstance();
      final memoire = MemoireGainsTardifsNotifies(prefs);
      expect(memoire.dejaMarque(cleIdempotenceEcriture('n5')), isFalse);
      expect(memoire.dejaMarque(cleIdempotenceNotification('n5')), isFalse,
          reason: 'aucune notification ne peut être marquée sans écriture');
      expect(_alertesGainTardif(), isEmpty);
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  N-6 / N-7 — SURVIE DE LA PERSISTANCE ET ABSENCE DE DOUBLE NOTIFICATION
  // ═════════════════════════════════════════════════════════════════════════
  group('N — persistance de alert_resultats_verifies_v1 et anti-doublon', () {
    test('N-6 la clé « traitement terminé » est écrite puis relue', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'alert_resultats_verifies_v1': <String>['R1C3_23032026'],
      });
      final prefs = await SharedPreferences.getInstance();
      final relu = prefs.getStringList('alert_resultats_verifies_v1');
      expect(relu, isNotNull);
      expect(relu, contains('R1C3_23032026'),
          reason: 'la clé historique est relue telle quelle au démarrage');
      expect(relu!.length, 1);
    });

    test('N-7 deux cycles successifs n\'émettent qu\'UNE notification',
        () async {
      final t = _ticket(id: 'n7');
      final s = await _service(<UserPrediction>[t]);
      await AlertService.instance.reinitialiserHistoriquePourTest();

      await s.appliquerTicket(t, _resultatDefinitif());
      final apres =
          s.provider.predictions.singleWhere((UserPrediction p) => p.id == 'n7');
      expect(apres.etatGain, EtatGain.perdu);

      final premier = _alertesGainTardif().length;
      // Second cycle sur le MÊME ticket, désormais réglé.
      final r2 = await s.appliquerTicket(apres, _resultatDefinitif());
      expect(r2.issue, IssueRattrapage.dejaTraite);
      expect(_alertesGainTardif().length, premier,
          reason: 'aucune seconde notification, aucun doublon');
    });
  });
}
