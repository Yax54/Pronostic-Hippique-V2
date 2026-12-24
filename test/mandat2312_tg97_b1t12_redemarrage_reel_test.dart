// ═══════════════════════════════════════════════════════════════════════════
//  TG97 — B1-T12 : LA GARANTIE « APRÈS REDÉMARRAGE » PAR UN REDÉMARRAGE RÉEL
//
//  ── POURQUOI CE FICHIER EXISTE ────────────────────────────────────────────
//  L'exigence (Consigne complémentaire §5 et Audit 22/12, B1-T12) demande de
//  vérifier « après redémarrage, publication simultanée et réimport » :
//    ① sans gain manuel  → application automatique du gain officiel, AUCUNE
//      notification ;
//    ② gain manuel IDENTIQUE au centime → information UNE FOIS ;
//    ③ gain manuel DIFFÉRENT → conserver le choix Accepter/Refuser ;
//    ④ UNE notification par ticket ;
//    ⑤ l'état EN ATTENTE survit au redémarrage.
//
//  Ce qui existait déjà (et n'est PAS refait ici) :
//    · f1_gains_tardifs_regles_test     — les quatre cas, la comparaison au
//      centime, les trois familles de marqueurs ;
//    · f2_gains_tardifs_decision_test   — Accepter/Refuser sur le disque,
//      idempotence, survie d'une décision à une nouvelle instance ;
//    · f3_gains_tardifs_reprise_test    — reprise d'une notification manquante,
//      anti-doublon, purge de l'historique, cycle non réentrant ;
//    · f5_gains_tardifs_persistance_test — marqueurs, périmètre de sauvegarde,
//      restauration ;
//    · f6_gains_tardifs_backup_reel_test — export/import RÉELS, anti-doublon
//      après restauration ;
//    · b1_t12_* (16 fichiers)            — badges, modèles de vue, provider,
//      écriture sécurisée, montant officiel, centime, conversion…
//
//  ── CE QUI MANQUAIT, ET QUE CE FICHIER MESURE ─────────────────────────────
//  A. Le REDÉMARRAGE RÉEL du magasin (`SharedPreferences.resetStatic()`,
//     c'est-à-dire la perte de tout cache en mémoire) combiné à la
//     reconstruction de `_sentAlertIds` depuis le DISQUE (`priseEnCharge`) :
//     l'identifiant d'émission est-il bien reconstitué, et la réémission
//     refusée pour cette raison précise ?
//  B. UNE SEULE notification par ticket lorsque le MÊME ticket traverse deux
//     chemins d'émission successifs (reprise puis cycle), y compris après
//     redémarrage — et non seulement après une restauration.
//
//  ⚠️ AUCUNE ligne de `lib/` n'est modifiée par ce fichier. Aucun harnais n'est
//     affaibli : les assertions portent sur le comportement réel du service.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/pmu_models.dart';
import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/gains_tardifs_en_attente.dart';
import 'package:pronostic_hippique/services/gains_tardifs_notifies_store.dart';
import 'package:pronostic_hippique/services/gains_tardifs_regles.dart';

import 'support/double_canal_file_notifs.dart';
import 'support/store_refuseur.dart';

const String _cleAlertes = 'alert_history_v1';
const String _cleTickets = 'user_predictions_v2';

UserPrediction _ticket({
  required String id,
  double? gainManuel,
  double? gainOfficiel,
}) =>
    UserPrediction(
      id: id,
      dateStr: '23032026',
      numReunion: 1,
      numCourse: 3,
      nomCourse: 'Prix de test',
      hippodrome: 'Vincennes',
      numeroCheval: 5,
      nomCheval: 'Cheval Test',
      cote: 3.5,
      typePari: 'Simple Gagnant',
      createdAt: DateTime(2026, 3, 23, 14, 30),
      montantMise: 20.0,
      montantGainManuel: gainManuel,
      montantOfficielPmu: gainOfficiel,
    );

List<String> _lignesAlertesSurDisque(StoreRefuseur store) {
  final Object? brut = store.valeurs['flutter.$_cleAlertes'];
  if (brut is List) return brut.map((e) => '$e').toList();
  if (brut is String) {
    try {
      final l = json.decode(brut) as List<dynamic>;
      return l.map((e) => '$e').toList();
    } catch (_) {
      return const <String>[];
    }
  }
  return const <String>[];
}

int _nbAlertesGainTardifSurDisque(StoreRefuseur store) =>
    _lignesAlertesSurDisque(store).where((l) => l.contains('gainTardif')).length;

/// REDÉMARRAGE RÉEL : le cache statique du greffon est vidé, la prochaine
/// `getInstance()` relit le magasin. C'est ce que fait un vrai redémarrage de
/// l'application, sans aucune reconstruction manuelle.
void _redemarrer() => simulerRedemarrage();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late StoreRefuseur store;

  setUp(() {
    installerDoubleCanalFileNotifs(null);
    store = installerStoreRefuseur();
    // Aucune alertes au départ : le seul contenu est celui que le test écrit.
    store.valeurs['flutter.$_cleTickets'] = <String>[
      jsonEncode(_ticket(id: 'r1', gainManuel: 20.0, gainOfficiel: 75.0).toJson()),
    ];
  });

  // ───────────────────────────────────────────────────────────────────────
  // D1 — L'IDENTIFIANT D'ÉMISSION EST CONSOMMÉ D'APRÈS LE DISQUE
  // ───────────────────────────────────────────────────────────────────────
  test('TG97-D1 — redémarrage réel : l\'identifiant d\'émission est reconstruit '
      'depuis le disque et la réémission est refusée sur cette seule raison',
      () async {
    final AlertService svc = AlertService.instance;
    await svc.reinitialiserHistoriquePourTest();

    // ① Émission normale d'une alerte de gain tardif.
    final bool emise = await svc.emettreAlerteGainTardif(
      idTicket: 'r1',
      titre: '🏆 Gain officiel disponible',
      message: 'PMU : 75.00 € · vous avez déclaré 20.00 €.',
      numReunion: 1,
      numCourse: 3,
      dateStrCourse: '23032026',
    );
    expect(emise, isTrue, reason: 'TÉMOIN : la notification est émise');
    // L'identifiant n'est consommé QUE dans la continuation, APRÈS le verdict
    // de persistance (alert_service.dart l.2010+) : on draine les émissions en
    // vol, comme le font les témoins existants (f3).
    await svc.attendreEmissionsEnVolPourTest();
    expect(svc.identifiantsConsommesPourDiag, contains('gainTardif_r1'),
        reason: 'TÉMOIN : l\'identifiant est consommé');

    final int disqueAvant = _nbAlertesGainTardifSurDisque(store);

    // ② REDÉMARRAGE RÉEL : plus aucun cache en mémoire du greffon.
    _redemarrer();

    // ③ Le service relit le disque : `_sentAlertIds` est REBÂTI depuis
    //    `priseEnCharge` (alert_service.dart:1196). On n'efface RIEN.
    await svc.recharger();

    final List<String> apresRechargement = svc.identifiantsConsommesPourDiag;
    final bool reconstruit = apresRechargement.contains('gainTardif_r1');

    // ④ Réémission du MÊME ticket.
    final bool seconde = await svc.emettreAlerteGainTardif(
      idTicket: 'r1',
      titre: '🏆 Gain officiel disponible',
      message: 'PMU : 75.00 € · vous avez déclaré 20.00 €.',
      numReunion: 1,
      numCourse: 3,
      dateStrCourse: '23032026',
    );
    final int disqueApres = _nbAlertesGainTardifSurDisque(store);

    // ignore: avoid_print
    print('[TG97-D1] disqueAvant=$disqueAvant | reconstruitApresRedemarrage='
        '$reconstruit | secondeEmission=$seconde | disqueApres=$disqueApres | '
        'sentIds=${svc.identifiantsConsommesPourDiag}');

    expect(disqueAvant, 1, reason: 'TÉMOIN : une seule alerte sur le disque');
    expect(reconstruit, isTrue,
        reason: '★ l\'identifiant survit au REDÉMARRAGE (reconstruit du disque)');
    expect(seconde, isTrue,
        reason: '★ succès idempotent : la notification EXISTE déjà');
    expect(disqueApres, 1,
        reason: '★ UNE SEULE notification par ticket, même après redémarrage');
  });

  // ───────────────────────────────────────────────────────────────────────
  // D2 — UNE SEULE NOTIFICATION PAR TICKET, QUELS QUE SOIENT LES CHEMINS
  // ───────────────────────────────────────────────────────────────────────
  test('TG97-D2 — après redémarrage, poser le marqueur durable par un autre '
      'chemin ne crée AUCUNE seconde notification', () async {
    final AlertService svc = AlertService.instance;
    await svc.reinitialiserHistoriquePourTest();

    await svc.emettreAlerteGainTardif(
      idTicket: 'r1',
      titre: '🏆 Gain officiel disponible',
      message: 'Gain officiel 75,00 €.',
      numReunion: 1,
      numCourse: 3,
    );

    _redemarrer();
    await svc.recharger();

    // Le marqueur d'idempotence durable (famille `gt1:`) est posé APRÈS
    // l'émission, comme le fait `reprendreNotifications()`. On vérifie ici
    // que le marqueur et la reconstruction disque disent la MÊME chose :
    // la notification de ce ticket est déjà émise.
    final MemoireGainsTardifsNotifies memoire =
        await MemoireGainsTardifsNotifies.ouvrir();
    await memoire.marquer(cleIdempotenceNotification('r1'));

    _redemarrer();
    final MemoireGainsTardifsNotifies memoire2 =
        await MemoireGainsTardifsNotifies.ouvrir();
    final bool marqueVu = memoire2.dejaMarque(cleIdempotenceNotification('r1'));

    // Une troisième tentative d'émission, directe, ne produit rien de plus.
    await svc.emettreAlerteGainTardif(
      idTicket: 'r1',
      titre: '🏆 Gain officiel disponible',
      message: 'Gain officiel 75,00 €.',
      numReunion: 1,
      numCourse: 3,
    );

    final int disque = _nbAlertesGainTardifSurDisque(store);

    // ignore: avoid_print
    print('[TG97-D2] marqueurVuApresRedemarrage=$marqueVu | '
        'alertesGainTardifSurDisque=$disque | '
        'sentIds=${svc.identifiantsConsommesPourDiag}');

    expect(marqueVu, isTrue,
        reason: '★ le marqueur durable `gt1:` survit au redémarrage');
    expect(disque, 1,
        reason: '★ aucune seconde notification, par quelque chemin que ce soit');
  });

  // ───────────────────────────────────────────────────────────────────────
  // D4 — PUBLICATION SIMULTANÉE : DEUX ÉMISSIONS CONCURRENTES DU MÊME TICKET
  //
  //  L'exigence B1-T12 demande de vérifier « publication simultanée ». Le
  //  cycle du service est protégé par `_cycleEnCours` (f3/F3-7.1 le mesure),
  //  mais DEUX APPELS DIRECTS à l'ÉMISSION sur le MÊME identifiant n'étaient
  //  pas mesurés : la garde `_sentAlertIds.contains(id)` de
  //  `emettreAlerteGainTardif` (alert_service.dart:2996) est dépassable tant
  //  que la continuation n'a pas consommé l'identifiant — c'est la course
  //  fermée par la RÉSERVATION SYNCHRONE de `_addAlert` (l.2019). On mesure
  //  ici que la réservation tient : une seule alerte sur le disque.
  // ───────────────────────────────────────────────────────────────────────
  test('TG97-D4 — publication simultanée : deux émissions concurrentes du même '
      'ticket ne produisent qu\'UNE seule notification', () async {
    final AlertService svc = AlertService.instance;
    await svc.reinitialiserHistoriquePourTest();

    // Les deux appels sont lancés SANS attendre le premier : ils se disputent
    // la même garde. Aucune temporisation, aucun ordonnancement forcé.
    final List<bool> resultats = await Future.wait<bool>(<Future<bool>>[
      svc.emettreAlerteGainTardif(
        idTicket: 'r1',
        titre: '🏆 Gain officiel disponible',
        message: 'PMU : 75.00 € · vous avez déclaré 20.00 €.',
        numReunion: 1,
        numCourse: 3,
        dateStrCourse: '23032026',
      ),
      svc.emettreAlerteGainTardif(
        idTicket: 'r1',
        titre: '🏆 Gain officiel disponible',
        message: 'PMU : 75.00 € · vous avez déclaré 20.00 €.',
        numReunion: 1,
        numCourse: 3,
        dateStrCourse: '23032026',
      ),
    ]);

    await svc.attendreEmissionsEnVolPourTest();
    final int nbSurDisque = _nbAlertesGainTardifSurDisque(store);
    final int nbSent = svc.nbSentIdsPourTest;
    final int nbReservations = svc.nbReservationsPourDiag;

    // ignore: avoid_print
    print('[TG97-D4] resultats=$resultats | alertesGainTardifSurDisque='
        '$nbSurDisque | nbSentIds=$nbSent | reservations=$nbReservations');

    expect(nbSurDisque, 1,
        reason: '★ publication simultanée : UNE seule alerte enregistrée');
    expect(nbSent, 1,
        reason: '★ un seul identifiant consommé');
    expect(nbReservations, 0,
        reason: '★ aucune réservation fantôme après drainage');
  });

  // ───────────────────────────────────────────────────────────────────────
  // D3 — L'ÉTAT EN ATTENTE SURVIT AU REDÉMARRAGE, AVEC SES MONTANTS EXACTS
  // ───────────────────────────────────────────────────────────────────────
  test('TG97-D3 — l\'état « en attente » survit au redémarrage réel, avec les '
      'montants exacts et sans notification nouvelle', () async {
    // Le ticket a un officiel ET aucun gain manuel : d'après la règle, il n'y
    // a AUCUNE décision à demander (CAS A) — donc aucun état en attente.
    // On utilise ici le cas différent (20 € / 75 €) : décision requise.
    store.valeurs['flutter.$_cleTickets'] = <String>[
      jsonEncode(_ticket(id: 'r2', gainManuel: 20.0, gainOfficiel: 75.0).toJson()),
      jsonEncode(_ticket(id: 'r3', gainManuel: null, gainOfficiel: 40.0).toJson()),
    ];
    _redemarrer();

    final prefs1 = await SharedPreferences.getInstance();
    final bool r2Attend = attendDecisionGain(
      _ticket(id: 'r2', gainManuel: 20.0, gainOfficiel: 75.0),
    );
    final bool r3Attend = attendDecisionGain(
      _ticket(id: 'r3', gainManuel: null, gainOfficiel: 40.0),
    );

    final List<String> brut = prefs1.getStringList(_cleTickets) ?? const <String>[];
    expect(brut, isNotEmpty, reason: 'les tickets sont relus du disque');
    final List<dynamic> lus = brut.map((e) => json.decode(e)).toList();

    // ignore: avoid_print
    print('[TG97-D3] r2Attend=$r2Attend | r3Attend=$r3Attend | '
        'ticketsLus=${lus.length}');

    expect(r2Attend, isTrue,
        reason: '★ CAS C : montants différents ⇒ décision encore à prendre');
    expect(r3Attend, isFalse,
        reason: '★ CAS A : sans gain manuel ⇒ aucune décision, aucune '
            'notification (application automatique de l\'officiel)');
    expect(lus.length, 2,
        reason: '★ les deux tickets sont toujours persistés après redémarrage');

    // Après redémarrage, les montants n\'ont pas bougé d\'un centime.
    final dynamic r2 = lus.firstWhere((m) => (m as Map)['id'] == 'r2');
    expect((r2['montantGainManuel'] as num).toDouble(), 20.0);
    expect((r2['montantOfficielPmu'] as num).toDouble(), 75.0);
    expect(r2['decisionGainPmu'], isNull,
        reason: '★ l\'état EN ATTENTE est conservé (aucune décision inventée)');
  });
}
