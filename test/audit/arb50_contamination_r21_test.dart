// ═══════════════════════════════════════════════════════════════════════════
//  ARB-50 — CONTRE-ÉPREUVE DÉTERMINISTE DE L'ISOLATION INTER-TESTS (R21).
//
//  ── CE QUE CE FICHIER PROUVE, ET COMMENT IL LE PROUVE ──────────────────────
//
//  Il ne dépend NI de la charge du processeur NI d'une temporisation : toutes
//  les suspensions sont RETENUES par une barrière explicite
//  (`DoubleEmissionNotifs.bloquer()` / `liberer()` / `attendreEnVol(n)`,
//  adossée à un `Completer<void>`). Chaque étape est mesurée avant d'être
//  franchie ; aucune attente n'est un pari sur un instant.
//
//  ── LE DÉFAUT HISTORIQUE, MESURÉ AVANT CORRECTION ──────────────────────────
//
//  Le `setUp` de `r21_section4_atomicite_dedup_test.dart` vidait
//  `_sentAlertIds` sans neutraliser les chaînes d'émission encore EN VOL du
//  test précédent, et `reinitialiserHistoriquePourTest()` N'INCRÉMENTE PAS
//  `_generationEtat`. La garde « continuation obsolète » d'ARB-45 §2/§3 ne
//  s'appliquait donc pas, et une continuation née dans le test N pouvait
//  atterrir APRÈS le vidage et y RÉINSÉRER son identifiant.
//
//  Reproduction obtenue sans aucune charge, en 3 étapes retenues par barrière
//  (mesure consignée dans `docs/REGISTRE_ARBITRAGES_CHANTIER56.md`, ARB-50) :
//
//      1. test N      : émission de `elo::ALPHA|…::R1C1`, chaîne RETENUE
//                       → `_sentAlertIds` = {}  (la consommation vit dans la
//                         continuation, qui attend le verdict natif)
//      2. test N+1    : son `setUp` vidait `_sentAlertIds`,
//                       `_generationEtat` INCHANGÉ
//      3. N atterrit  → `_sentAlertIds` = {ALPHA}
//         N+1 émet `elo::BETA|…::R1C2` et atterrit → {ALPHA, BETA}
//         assertion de N+1 : longueur 2  ⇒  `Expected: <1>  Actual: <2>`
//
//  Les deux identifiants sont DISTINCTS, d'origines (test A-1 / test A-2) et de
//  générations différentes. Ce n'est PAS un doublon du même identifiant : la
//  déduplication n'est pas en cause (CP-7 ci-dessous en est le témoin positif).
//
//  ── POURQUOI CE FICHIER EST VERT, ET POURQUOI C'EST QUAND MÊME UNE PREUVE ──
//
//  Le défaut est démontré « avant correction » par la mesure ci-dessus, prise
//  sur le code de PRODUCTION inchangé (aucune modification de `_generationEtat`
//  ni de `reinitialiserHistoriquePourTest()` n'a été nécessaire).
//
//  Ce fichier-ci prouve le second côté exigé par ARB-50 §5 : la DISPARITION
//  après correction. Il est écrit pour être DISCRIMINANT — c'est-à-dire pour
//  devenir ROUGE si la correction du harnais est retirée :
//
//    • retirer `await AlertService.instance.recharger()` du `setUp`
//      ⇒ l'identifiant étranger est réécrit ⇒ CP-4 et CP-6 échouent ;
//    • retirer la libération des barrières du `tearDown`
//      ⇒ la chaîne retenue survit ⇒ CP-5 échoue, et le test suivant se
//         bloquerait indéfiniment dans `attendreEmissionsEnVolPourTest()`.
//
//  Un fichier qui affirmerait « le défaut existe encore » devrait rester rouge
//  en permanence : il empoisonnerait les suites intégrales A/B/C et
//  finirait par être désactivé. La discrimination ci-dessus prouve la même
//  chose sans rendre la suite rouge.
//
//  ── PORTÉE ─────────────────────────────────────────────────────────────────
//  Ce fichier ne modifie AUCUNE assertion de r21_section4, ne touche aucun
//  mécanisme de production (R21, ARB-45, ARB-45b, B1-T12, déduplication,
//  notifications en attente, gains manuels et officiels) et n'appelle que les
//  points d'entrée `@visibleForTesting` officiels du service.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/alert_service.dart';

import '../support/double_canal_file_notifs.dart';
import '../support/double_emission_notifs.dart';

/// Registre des doubles d'émission du fichier, pour que le `tearDown` puisse
/// LIBÉRER leurs barrières (cf. `tearDownCorrige`, point 1).
final List<DoubleEmissionNotifs> _canaux = <DoubleEmissionNotifs>[];

DoubleEmissionNotifs _canal({bool reponse = true}) {
  final DoubleEmissionNotifs c = DoubleEmissionNotifs(reponse: reponse);
  _canaux.add(c);
  return c;
}

/// `setUp` TEL QU'IL EST APRÈS CORRECTION — copie exacte de celui de
/// `r21_section4_atomicite_dedup_test.dart`.
///
/// ⚠️ Toute divergence entre cette copie et le harnais réel rendrait la
///    contre-épreuve non représentative. Les deux doivent rester alignés.
Future<void> setUpCorrige() async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  installerDoubleCanalFileNotifs(null, refleterLeStockage: true);
  AlertService.instance.reinitialiserChaineFilePourTest();
  // Neutralisation des continuations du test précédent par estampille
  // d'identité (chemin de PRODUCTION ARB-45 §2/§3 : `_generationEtat++`
  // AVANT `_load()`).
  await AlertService.instance.recharger();
  await AlertService.instance.reinitialiserHistoriquePourTest();
  await AlertService.instance.updateConfig(AlertConfig.defaut);
}

/// `tearDown` TEL QU'IL EST APRÈS CORRECTION — copie exacte.
///
/// 1. Libérer les barrières : une chaîne retenue par un test qui a échoué avant
///    son `liberer()` resterait sinon EN VOL pour toujours, et le test suivant
///    se bloquerait dans `attendreEmissionsEnVolPourTest()`. On LIBÈRE, on
///    n'attend pas (ARB-50 §3).
/// 2. Neutraliser par estampille : une continuation qui atterrirait après ce
///    point libère sa réservation et n'écrit RIEN.
Future<void> tearDownCorrige() async {
  for (final DoubleEmissionNotifs c in _canaux) {
    c.liberer();
  }
  _canaux.clear();
  await AlertService.instance.recharger();
}

/// Lecture groupée de l'état d'émission, en un seul instantané cohérent.
Map<String, int> _etats() => AlertService.instance.etatsEmissionPourDiag;

List<String> _consumes() =>
    AlertService.instance.identifiantsConsommesPourDiag;

void main() {
  // ⚠️ AUCUN `WidgetsFlutterBinding.ensureInitialized()` ICI :
  //    `installerDoubleCanalFileNotifs` appelle déjà le binding de TEST
  //    (`TestWidgetsFlutterBinding.ensureInitialized()`, idempotent). Créer un
  //    binding concret AVANT ferait échouer l'assertion de `flutter_test`
  //    (`_debugInitializedType == null`). C'est la même raison pour laquelle
  //    `r21_section4` n'en a pas.

  tearDown(tearDownCorrige);

  // ══════════════════════════════════════════════════════════════════════════
  //  CP-4 — LES SIX ÉTAPES D'ARB-50 §2, SOUS BARRIÈRE, APRÈS CORRECTION.
  //
  //  Les étapes 1 à 3 sont IDENTIQUES à celles qui produisaient le défaut. Seul
  //  le harnais a changé. Ce qui est mesuré ici est donc bien « la même chose,
  //  après correction ».
  // ══════════════════════════════════════════════════════════════════════════
  test('CP-4 — les 6 étapes du scénario, après correction : la continuation '
      'du test N est NEUTRALISÉE et n\'écrit RIEN', () async {
    const String idN = 'elo::ALPHA|TROT_ATTELE::01012025::R1C1';

    // ── ÉTAPES 1-2 : test N, émission RETENUE en vol ─────────────────────
    await setUpCorrige();

    final DoubleEmissionNotifs canal = _canal();
    canal.installer();
    canal.bloquer();

    final Future<bool> emissionN = AlertService.instance
        .emettreAlertePourTest(id: idN, titre: 'N', message: 'n');
    expect(await emissionN, isTrue, reason: 'le test N a déclenché une émission');
    await canal.attendreEnVol(1);

    final int obsoletesAvant = _etats()['continuationsObsoletes']!;

    debugPrint('[CP-4] (1)(2) enVol=${canal.enVol} '
        'réservations=${_etats()['reservations']} consommés=${_consumes()}');

    expect(canal.enVol, 1, reason: 'la continuation du test N est EN VOL');
    expect(_consumes(), isEmpty,
        reason: 'PRÉCONDITION : rien n\'est consommé tant que le canal natif '
            'n\'a pas répondu — la consommation vit dans la continuation');

    // ── ÉTAPE 3 : test N+1, son setUp, exécuté PENDANT que N est en vol ───
    await setUpCorrige();

    debugPrint('[CP-4] (3) après setUp de N+1 : consommés=${_consumes()} '
        'réservations=${_etats()['reservations']} enVol=${canal.enVol}');

    expect(_consumes(), isEmpty,
        reason: 'le setUp de N+1 a bien vidé `_sentAlertIds`');
    expect(_etats()['reservations'], 1,
        reason: 'MESURÉ : la réservation de N est encore posée — elle '
            'n\'appartient pas au setId et `setUp` ne la vide pas (il ne le '
            'doit pas : ce serait escamoter le défaut, ARB-45 §5)');

    // ── ÉTAPES 4-5 : la continuation du test N REPREND ───────────────────
    canal.liberer();
    await emissionN;
    await AlertService.instance.attendreEmissionsEnVolPourTest();

    debugPrint('[CP-4] (5) après atterrissage de N : consommés=${_consumes()} '
        'réservations=${_etats()['reservations']} '
        'continuationsObsoletes=${_etats()['continuationsObsoletes']}');

    // ── ÉTAPE 6 : AUCUN identifiant étranger dans l'état du test N+1 ─────
    expect(_consumes(), isEmpty,
        reason: 'ISOLATION : l\'identifiant du test N ne doit PAS être '
            'réinséré après le vidage de N+1. Comparer avec la mesure AVANT '
            'correction, où l\'on obtenait [ALPHA] puis [ALPHA, BETA]');

    // ⚠️ CE CONTRÔLE EST LE CŒUR DE LA PREUVE, ET IL N'EST PAS UNE REDONDANCE.
    //    « Le tableau est vide » pourrait aussi bien signifier que la
    //    continuation n'a JAMAIS tourné (branche `reservations` encore à 1,
    //    par exemple). Le compteur de continuations obsolètes prouve le
    //    contraire : la continuation EST atterrie, elle a CONSTATÉ que l'état
    //    avait changé, et c'est CE constat qui l'a empêchée d'écrire.
    //    Si la correction est retirée (`recharger()` absent du `setUp`), ce
    //    delta vaut 0 ET `_consumes()` contient ALPHA : les deux assertions
    //    échouent ensemble. Aucun des deux contrôles ne passe par accident.
    expect(_etats()['continuationsObsoletes']! - obsoletesAvant, 1,
        reason: 'la garde « continuation obsolète » d\'ARB-45 §2/§3 a '
            'réellement fait le travail : elle a vu l\'estampille changer et '
            'a renoncé à écrire');
    expect(_etats()['reservations'], 0,
        reason: 'la continuation obsolète libère SA réservation (§3) : aucune '
            'réservation fantôme ne survit à l\'opération');
    expect(_etats()['emissionsEnVol'], 0,
        reason: 'plus aucune chaîne en vol : plus rien ne peut modifier l\'état');
  });

  // ══════════════════════════════════════════════════════════════════════════
  //  CP-5 — LE `tearDown` BRISE UNE CHAÎNE RETENUE PAR UN TEST QUI ÉCHOUE.
  //
  //  Sans cette libération, la chaîne resterait EN VOL POUR TOUJOURS : le test
  //  suivant attendrait indéfiniment dans `attendreEmissionsEnVolPourTest()`.
  //  Un échec isolé deviendrait une cascade de timeouts.
  //
  //  Autonome (aucune dépendance à l'ordre des tests) : il provoque lui-même le
  //  cas « le test a échoué avant son `liberer()` » en n'appelant jamais
  //  `canal.liberer()`, puis invoque le `tearDown` corrigé.
  // ══════════════════════════════════════════════════════════════════════════
  test('CP-5 — une chaîne laissée RETENUE par un test en échec est brisée par '
      'le tearDown : aucune survie, aucun blocage du test suivant', () async {
    const String idFantome = 'elo::FANTOME|TROT_ATTELE::01012025::R1C9';
    await setUpCorrige();

    final DoubleEmissionNotifs canal = _canal();
    canal.installer();
    canal.bloquer();

    final Future<bool> bloque =
        AlertService.instance.emettreAlertePourTest(
      id: idFantome,
      titre: 'F',
      message: 'f',
    );
    expect(await bloque, isTrue);
    await canal.attendreEnVol(1);

    expect(_etats()['emissionsEnVol'], greaterThanOrEqualTo(1),
        reason: 'PRÉCONDITION : la chaîne est effectivement en vol et retenue');
    // ⚠️ ON N'APPELLE VOLONTAIREMENT PAS `canal.liberer()` : c'est le cas d'un
    //    test qui échoue avant d'y arriver.

    // Le `tearDown` corrigé, appliqué ici explicitement pour être mesuré.
    await tearDownCorrige();

    // ⚠️ CETTE ATTENTE NE BLOQUE QUE PARCE QUE LE `tearDown` A LIBÉRÉ LA
    //    BARRIÈRE. C'est la mesure inverse de l'interdiction d'ARB-50 §3 :
    //    on ne « attend pas indéfiniment une continuation volontairement
    //    suspendue », on la LIBÈRE d'abord, puis on constate qu'elle achève.
    await AlertService.instance.attendreEmissionsEnVolPourTest();

    expect(_etats()['emissionsEnVol'], 0,
        reason: 'aucune chaîne ne survit au `tearDown` : le test suivant ne '
            'peut pas se bloquer sur elle');
    expect(_etats()['reservations'], 0,
        reason: 'la continuation neutralisée a libéré sa réservation');

    // ══════════════════════════════════════════════════════════════════════
    //  ⚠️ ASSERTION CORRIGÉE APRÈS MESURE — ET LA MESURE A PRIS LE PAS.
    //
    //  Ma première version assertait ici `_consumes() isEmpty`. Elle était
    //  FAUSSE, et l'échec a été instructif : l'identifiant est bien revenu dans
    //  `_sentAlertIds`, mais PAS par la continuation qu'on vient de neutraliser.
    //  Il revient par le mécanisme de PRODUCTION suivant, dans `_load()`
    //  (l.1118-1120) :
    //
    //      for (final AppAlert a in _alerts) {
    //        if (a.id.isNotEmpty && a.priseEnCharge) _sentAlertIds.add(a.id);
    //      }
    //
    //  C'est la réconciliation « historique ↔ déduplication » établie par
    //  R21 tour 16 / tour 18 : une alerte PRÉSENTE DANS L'HISTORIQUE et marquée
    //  prise en charge a, par construction, déjà été émise ; refuser de la
    //  considérer comme consommée autoriserait la réémission d'une notification
    //  que l'utilisateur a déjà vue. `tearDownCorrige` appelle `recharger()`,
    //  donc `_load()` reconstruit l'ensemble depuis l'historique : la
    //  consolidation est LÉGITIME et VOULUE.
    //
    //  Ce n'est pas une contamination : le défaut ARB-50 est une écriture dans
    //  un état qui ne devrait plus être le sien. Ici, l'état est cohérent avec
    //  son propre historique. Affirmer le contraire conduirait à « corriger »
    //  une production saine pour faire passer mon test — exactement ce
    //  qu'ARB-50 §4 interdit.
    //
    //  La conséquence pratique est nulle pour le harnais, et la raison est
    //  l'ORDRE du `setUp` : `recharger()` (réconciliation, ré-insère) PUIS
    //  `reinitialiserHistoriquePourTest()` (vide `_alerts` ET `_sentAlertIds`).
    //  Le vidage est donc POSTÉRIEUR à la réconciliation : le test suivant part
    //  bien d'un ensemble VIDE, ce que le `setUp` de vérification contrôle.
    // ══════════════════════════════════════════════════════════════════════
    expect(_consumes(), <String>[idFantome],
        reason: 'MESURÉ : l\'identifiant est consolidé par la réconciliation '
            '`_alerts` → `_sentAlertIds` de `_load()` (alerte présente dans '
            'l\'historique, `priseEnCharge` vrai par défaut) — et NON par la '
            'continuation neutralisée, dont l\'absence d\'écriture est prouvée '
            'ci-dessus par `emissionsEnVol == 0` et `reservations == 0`');

    // ⚠️ ET LE POINT QUI COMPTE VRAIMENT POUR L'ISOLATION : le `setUp`
    //    suivant, dans cet ordre, ramène l'état à vide. On le vérifie ici
    //    plutôt que de le supposer — c'est la chaîne complète tearDown → setUp.
    await setUpCorrige();
    expect(_consumes(), isEmpty,
        reason: 'ISOLATION : après le `tearDown` puis le `setUp` du test '
            'suivant, `_sentAlertIds` est VIDE. La consolidation de la '
            'réconciliation a été effacée par le vidage, qui lui est '
            'POSTÉRIEUR dans l\'ordre du `setUp`');
    expect(_etats()['reservations'], 0);

    await bloque; // déjà résolue : témoin de non-blocage
  });

  // ══════════════════════════════════════════════════════════════════════════
  //  CP-6 — PRESQUE-COLLISION : LA DÉDUPLICATION N'ASTRICT PAS UN SCÉNARIO
  //         FUTUR, ET ELLE N'EST PAS AFFAIBLIE PAR LA CORRECTION.
  //
  //  Le test N émet sur un identifiant, sa chaîne est retenue, le test N+1
  //  commence, N atterrit. Puis N+1 veut émettre sur le MÊME identifiant.
  //
  //    • AVANT correction : N avait consommé l'identifiant ⇒ N+1 reçoit
  //      `false` et sa notification LÉGITIME est PERDUE. C'est le second
  //      défaut, invisible dans la mesure de comptage.
  //    • APRÈS correction : la continuation de N a été neutralisée, elle n'a
  //      rien consommé, N+1 émet et aboutit.
  //
  //  Ce test est donc DISCRIMINANT sur `emissionN1 == true`, et il protège
  //  l'exigence « aucune perte d'une notification légitime ».
  // ══════════════════════════════════════════════════════════════════════════
  test('CP-6 — presque-collision : la continuation neutralisée du test N ne '
      'vole pas l\'identifiant que le test N+1 doit émettre', () async {
    const String idPartage = 'elo::ALPHA|TROT_ATTELE::01012025::R1C1';

    await setUpCorrige();
    final DoubleEmissionNotifs canal = _canal();
    canal.installer();
    canal.bloquer();

    final Future<bool> emissionN = AlertService.instance
        .emettreAlertePourTest(id: idPartage, titre: 'N', message: 'n');
    expect(await emissionN, isTrue);
    await canal.attendreEnVol(1);

    // Le test N+1 démarre pendant que la chaîne de N est retenue.
    await setUpCorrige();
    canal.liberer();
    await emissionN;
    await AlertService.instance.attendreEmissionsEnVolPourTest();

    expect(_consumes(), isEmpty,
        reason: 'la continuation de N n\'a rien consommé (neutralisée)');

    // Le test N+1 émet, lui, légitimement, sur le même identifiant.
    final bool emissionN1 = await AlertService.instance
        .emettreAlertePourTest(id: idPartage, titre: 'N1', message: 'n1');
    await AlertService.instance.attendreEmissionsEnVolPourTest();

    debugPrint('[CP-6] émission de N+1 = $emissionN1, '
        'consommés=${_consumes()}, réservations=${_etats()['reservations']}');

    expect(emissionN1, isTrue,
        reason: 'AVANT correction, cette assertion valait `false` : le test N '
            'avait consommé l\'identifiant, et la notification du test N+1 '
            'était PERDUE. Après correction, rien n\'a été volé.');
    expect(_consumes(), <String>[idPartage],
        reason: 'UN seul identifiant consommé, et c\'est celui de N+1');
    expect(_etats()['reservations'], 0,
        reason: 'aucune réservation fantôme');
  });

  // ══════════════════════════════════════════════════════════════════════════
  //  CP-7 — TÉMOIN POSITIF : LA DÉDUPLICATION RÉELLE EST INTACTE, ET AUCUNE
  //         NOTIFICATION LÉGITIME N'EST PERDUE.
  //
  //  Deux volets indissociables :
  //    (a) deux appels sur le MÊME identifiant ⇒ UNE seule consommation ;
  //    (b) une émission normale ⇒ réellement émise, réellement consommée,
  //        durablement (survit au redémarrage), alerte consultable.
  //  C'est l'invariant que la correction ne doit PAS toucher.
  // ══════════════════════════════════════════════════════════════════════════
  test('CP-7 — TÉMOIN : déduplication intacte et aucune perte d\'une '
      'notification légitime', () async {
    await setUpCorrige();
    final DoubleEmissionNotifs canal = _canal();
    canal.installer();

    // ── (a) déduplication du MÊME identifiant ────────────────────────────
    const String id = 'elo::GAMMA|TROT_ATTELE::01012025::R1C9';
    expect(
        await AlertService.instance
            .emettreAlertePourTest(id: id, titre: 't', message: 'm'),
        isTrue);
    await AlertService.instance.attendreEmissionsEnVolPourTest();
    expect(
        await AlertService.instance
            .emettreAlertePourTest(id: id, titre: 't', message: 'm'),
        isFalse,
        reason: 'la déduplication refuse le second appel sur le même '
            'identifiant — elle n\'est pas affaiblie');
    await AlertService.instance.attendreEmissionsEnVolPourTest();
    expect(AlertService.instance.nbSentIdsPourTest, 1);

    // ── (b) une notification légitime n'est ni perdue ni dupliquée ───────
    expect(canal.bilan.nbAppels, 1,
        reason: 'UNE seule demande d\'émission native : la seconde tentative '
            'a été refusée AVANT le canal');
    expect(canal.bilan.acceptees, 1);
    expect(AlertService.instance.alerts.length, 1,
        reason: 'une seule alerte logique dans l\'historique');
    expect(AlertService.instance.alerts.first.priseEnCharge, isTrue,
        reason: 'l\'alerte est marquée PRISE EN CHARGE : elle restera '
            'consolidée au rechargement, donc pas de réémission au redémarrage');

    // ── (c) durabilité : la consommation survit au redémarrage ───────────
    await AlertService.instance.recharger();
    expect(AlertService.instance.nbSentIdsPourTest, 1,
        reason: 'la consommation est DURABLE : sans cela, la notification '
            'serait réémise après chaque démarrage');
    expect(
        await AlertService.instance
            .emettreAlertePourTest(id: id, titre: 't', message: 'm'),
        isFalse,
        reason: 'aucun doublon après redémarrage');
  });
}
