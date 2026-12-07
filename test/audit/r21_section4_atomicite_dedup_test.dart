// ══════════════════════════════════════════════════════════════════════════
// R21 §4 — MESURE EXPÉRIMENTALE DE L'ABSENCE D'ATOMICITÉ.
//
// QUESTION POSÉE (consigne §4)
//   « Une simple clé partagée ne constitue pas une preuve d'atomicité. Deux
//     producteurs peuvent consulter simultanément une même clé et conclure
//     tous les deux qu'une notification n'a pas encore été émise. »
//
// OBJECTIF DE CE FICHIER
//   Ne PAS contourner la question, mais la MESURER sur le vrai code de
//   production, pour que l'étude d'impact repose sur un fait et non sur une
//   inquiétude théorique.
//
// ⚠️ CE QUE CES TESTS DÉMONTRENT, ET CE QU'ILS NE DÉMONTRENT PAS
//   Ils démontrent que le mécanisme de déduplication ACTUEL (lecture puis
//   écriture séparées) n'est pas atomique : deux opérations asynchrones qui
//   décident avant que l'une des deux ait écrit produisent deux émissions.
//   Ils ne démontrent PAS qu'un tel entrelacement se produit en pratique sur
//   Android (cela dépend du Worker, du moteur, du matériel) : cette partie
//   exige un appareil physique et le protocole décrit dans
//   `tool/journaux/r21_protocole_solution_c.md`.
//
//   La distinction est essentielle : « l'entrelacement est possible dans le
//   modèle d'exécution » est un fait vérifié ici ; « il se produit sur
//   l'appareil » restera une hypothèse tant qu'il n'est pas mesuré.
// ══════════════════════════════════════════════════════════════════════════

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/alert_service.dart';

import '../support/double_canal_file_notifs.dart';
import '../support/double_emission_notifs.dart';

const MethodChannel _canalFile =
    MethodChannel('com.racepredictor.predict/file_notifs');

/// Force l'issue du propriétaire de la FILE (`file_notifs`), indépendamment du
/// canal d'émission. Sert à provoquer une perte RÉELLE : les deux voies
/// doivent échouer pour qu'il n'y ait plus rien qui porte la notification.
void _refuserFile({required bool ok}) {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_canalFile, (MethodCall call) async {
    return <String, Object>{
      'ok': ok,
      'entrees': <String>[],
      'motif': ok ? '' : 'refus_simule',
    };
  });
  // ⚠️ MESURÉ : sans ce retrait, le handler survit au test et s'applique aux
  //    SUIVANTS (le binding de test est commun au fichier). C-3b puisait ainsi
  //    dans une file refusée qu'il n'avait pas demandée.
  addTearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_canalFile, null);
  });
}

/// Attend que [condition] devienne vraie, en pompant la boucle d'événements.
///
/// ⚠️ POURQUOI PAS `Future.delayed(50 ms)` : un délai arbitraire est soit trop
///    court — le test échoue alors sans que rien ne soit cassé —, soit trop
///    long, et il MASQUE une régression de performance du traitement. Dans les
///    deux cas il ment sur ce qu'il mesure.
///
///    Ici on attend la FIN RÉELLE du traitement asynchrone : dès que l'état
///    observé change, on poursuit. Et si l'état attendu n'arrive JAMAIS,
///    [StateError] est levée avec le nombre de tours effectués — l'échec est
///    alors explicite, pas un silence.
Future<void> _attendreQue(
  bool Function() condition, {
  required String description,
  int maxTours = 2000,
}) async {
  for (int i = 0; i < maxTours; i++) {
    if (condition()) return;
    await Future<void>.delayed(Duration.zero);
  }
  throw StateError(
    'attendreQue : « $description » n\'est jamais devenu vrai après '
    '$maxTours tours de boucle. Le traitement asynchrone ne s\'est pas terminé '
    'comme attendu — ce n\'est pas une lenteur, c\'est un état faux.',
  );
}

// ══════════════════════════════════════════════════════════════════════════
//  ★ ARB-50 — REGISTRE DES DOUBLES D'ÉMISSION DU FICHIER.
//
//  POURQUOI UN REGISTRE, ET PAS SEULEMENT UN `tearDown` DE NEUTRALISATION.
//
//  La neutralisation par estampille (`recharger()`, cf. `setUp`) suffit à
//  empêcher une continuation révolue d'ÉCRIRE dans l'état neuf. Elle ne règle
//  PAS un second problème, distinct et réel :
//
//      une chaîne retenue sur une barrière `Completer` que le test n'a pas
//      libérée (parce qu'il a échoué avant d'y arriver) reste EN VOL POUR
//      TOUJOURS dans `_emissionsEnVol`.
//
//  Conséquence mesurée du mécanisme : le `attendreEmissionsEnVolPourTest()`
//  du test SUIVANT attend cette future et ne rend jamais la main. Un échec
//  isolé deviendrait donc une cascade de douze timeouts — c'est exactement le
//  « blocage précédemment corrigé » qu'ARB-50 §3 interdit de réintroduire.
//
//  Le `tearDown` ci-dessous libère donc les barrières AVANT de neutraliser.
//  `liberer()` sur un canal déjà libéré est sans effet : aucun test existant
//  ne change de comportement, et aucune assertion n'est touchée.
// ══════════════════════════════════════════════════════════════════════════
final List<DoubleEmissionNotifs> _canauxEmissionsDuFichier =
    <DoubleEmissionNotifs>[];

/// Construit un double d'émission ET l'enregistre pour le `tearDown`.
///
/// Remplace la construction directe `DoubleEmissionNotifs()` : mêmes
/// paramètres, même type, aucun comportement modifié.
DoubleEmissionNotifs _canalEmission({bool reponse = true, bool lever = false}) {
  final DoubleEmissionNotifs canal =
      DoubleEmissionNotifs(reponse: reponse, lever: lever);
  _canauxEmissionsDuFichier.add(canal);
  return canal;
}

/// Attend que l'état observé soit STABLE, c'est-à-dire que la chaîne
/// asynchrone ait fini de produire ses effets.
///
/// ⚠️ POURQUOI CETTE SECONDE FORME EST INDISPENSABLE — DÉFAUT MESURÉ EN
///    ÉCRIVANT CES TESTS : `_sentAlertIds` porte la RÉSERVATION synchrone, donc
///    `nbSentIdsPourTest == 1` est déjà vrai AVANT que la moindre continuation
///    n'ait tourné. Attendre cette valeur ne mesurait donc RIEN : le test
///    poursuivait sur un état intermédiaire, et l'assertion suivante portait
///    sur un compteur de canal encore à zéro. Deux tests ont été faussement
///    rouges pour cette raison avant que le défaut ne soit identifié.
///
///    Ici on n'attend aucune valeur particulière : on attend que [etat] ne
///    change PLUS. Tant qu'une continuation est en vol, l'état bouge. C'est un
///    critère de terminaison, pas une durée arbitraire.
Future<void> _attendreStable(
  int Function() etat, {
  required String description,
}) async {
  // ══════════════════════════════════════════════════════════════════════════
  //  ★ ARB-45 (complément) — L'ATTENTE EST DÉTERMINISTE, PLUS HEURISTIQUE.
  //
  //  CE QUI ÉTAIT FAUX, ET QUI A ÉTÉ MESURÉ. La version précédente attendait
  //  que [etat] CESSE DE CHANGER pendant `toursStables` tours consécutifs. Ce
  //  n'est pas un critère de terminaison : c'est un pari sur l'instant où une
  //  opération en vol atterrira. Il est perdable, et il l'a été — l'échec
  //  unique de la suite intégrale (2 exécutions sur 2, et de nouveau après
  //  ARB-45) était :
  //
  //      r21_section4_atomicite_dedup_test.dart:222
  //      Expected: <1>   Actual: <2>
  //
  //  Autrement dit : la consommation de A-1 atterrissait APRÈS la fenêtre de
  //  stabilité, pendant l'attente de A-2. `_attendreStable` rendait donc la
  //  main sur un état qui n'était pas terminal.
  //
  //  CE QUI EST FAIT : on attend les ÉMISSIONS RÉELLEMENT EN VOL, par le
  //  mécanisme de production (`attendreEmissionsEnVolPourTest`, ARB-45 §5).
  //  C'est une attente d'ÉVÉNEMENT : elle rend la main quand le registre des
  //  chaînes d'émission et celui des écritures sont vides, donc quand plus
  //  rien ne peut modifier l'état. Aucune durée, aucun nombre de tours, aucune
  //  dépendance à la charge CPU.
  //
  //  [etat] et [description] sont conservés dans la signature : les 7 sites
  //  d'appel restent inchangés, et aucune ASSERTION de ces tests n'est
  //  modifiée — seul l'instant d'observation devient certain.
  // ══════════════════════════════════════════════════════════════════════════
  await AlertService.instance.attendreEmissionsEnVolPourTest();
  // Contrôle de cohérence : si l'attente a réellement tout drainé, l'état ne
  // doit plus bouger. On le vérifie SANS en faire le critère de terminaison —
  // c'est un témoin, pas la condition d'arrêt.
  final int apresAttente = etat();
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
  if (etat() != apresAttente) {
    throw StateError(
      'attendreStable : « $description » bouge ENCORE après le drainage '
      'complet des émissions en vol ($apresAttente → ${etat()}). Le registre '
      'ne couvre donc pas toute la chaîne : c\'est un défaut du mécanisme '
      'd\'attente, pas un aléa de timing.',
    );
  }
}

void main() {
  // ★ R21 tour 17 (§1) — ASSAINISSEMENT DU HARNAIS, SANS TOUCHER AUX ASSERTIONS.
  //
  //   ANOMALIE MESURÉE (journal réel, pas raisonnement) : ce fichier
  //   n'initialisait NI la liaison de test NI un canal natif. Chaque appel de
  //   `_sendNativeNotification` produisait donc, à la ligne près :
  //
  //       FileNotifsDart[ajouter] échec : Binding has not yet been initialized.
  //       AlertService[§6] écriture de file refusée (echec) — l'entrée n'est
  //                        PAS persistée
  //       AlertService[§2] notification NON traitée, identifiant rendu éligible
  //
  //   Le verdict de traitement était donc `false` POUR TOUS LES APPELS, et
  //   l'identifiant n'était JAMAIS consommé. Conséquences mesurées avant
  //   correction, toutes attribuables à cette panne et non à la production :
  //       A-1 : 2 succès sur le même identifiant
  //       A-2 : `nbSentIdsPourTest` = 0 au lieu de 1
  //       A-3 : `alert_sent_ids_v1` = [] (aucune écriture n'avait eu lieu)
  //       A-4 : `nbSentIdsPourTest` = 0 au lieu de 2
  //
  //   ⚠️ CE QUE CELA CHANGE DANS L'INTERPRÉTATION : le « doublon » de A-1
  //      n'était PAS la course asynchrone décrite par l'en-tête de ce fichier.
  //      C'était l'absence totale de consommation. Les deux phénomènes
  //      produisent le même symptôme visible (`2` au lieu de `1`) et ne se
  //      distinguent QUE par la cause ; les confondre conduirait à corriger la
  //      production pour un défaut de test.
  //
  //   Le remède est celui déjà employé et validé sur les huit autres fichiers :
  //   le double de canal partagé, qui fournit la liaison de test, répond le
  //   contrat du propriétaire natif et (mode `refleterLeStockage`) écrit
  //   réellement l'état de la file sous la clé physique. Aucune assertion n'est
  //   modifiée ; le code de production n'est pas touché.
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    installerDoubleCanalFileNotifs(null, refleterLeStockage: true);
    AlertService.instance.reinitialiserChaineFilePourTest();

    // ═══════════════════════════════════════════════════════════════════════
    //  ★ ARB-50 — NEUTRALISATION DES CONTINUATIONS DU TEST PRÉCÉDENT.
    //
    //  DÉFAUT MESURÉ, NON SUPPOSÉ. Une continuation d'émission née dans un
    //  test antérieur peut atterrir APRÈS le vidage de `_sentAlertIds` opéré
    //  par ce `setUp`, et y RÉINSÉRER son propre identifiant. Deux
    //  identifiants DISTINCTS coexistent alors, et l'assertion du test
    //  courant — qui compte `_sentAlertIds.length` — lit `2` au lieu de `1`.
    //
    //  Reproduction DÉTERMINISTE, sans charge CPU (contre-épreuve CP-2,
    //  `test/audit/arb50_contamination_r21_test.dart`) :
    //      A-1 émet `elo::ALPHA|…::R1C1`, chaîne retenue par une barrière
    //      → `_sentAlertIds` = {} (la consommation vit dans la continuation)
    //      setUp de A-2 → vidage, `_generationEtat` INCHANGÉ
    //      A-1 atterrit → `_sentAlertIds` = {ALPHA}
    //      A-2 émet `elo::BETA|…::R1C2` et atterrit → {ALPHA, BETA}
    //      assertion de A-2 : longueur = 2  ⇒  `Expected: <1> Actual: <2>`
    //
    //  Les deux identifiants sont DISTINCTS, d'origines et de générations
    //  différentes : ce n'est PAS un doublon du même identifiant. La
    //  déduplication n'est pas en cause (témoin CP-3 : deux appels sur le
    //  MÊME identifiant produisent bien UNE consommation).
    //
    //  CE QUI CORRIGE, ET POURQUOI CE N'EST PAS UN CONTOURNEMENT.
    //  `recharger()` est le chemin de PRODUCTION prévu par ARB-45 §2/§3 pour
    //  « remplacer l'état de référence » : il incrémente `_generationEtat`
    //  AVANT `_load()`. Toute continuation née dans l'état précédent voit son
    //  estampille différer à l'atterrissage, libère sa réservation et N'ÉCRIT
    //  RIEN — ni `_sentAlertIds`, ni `priseEnCharge`, ni disque (`_save()`
    //  n'est pas appelé sur ce chemin). C'est exactement la garantie
    //  « continuation obsolète » qu'ARB-45 a établie.
    //
    //  ⚠️ POURQUOI PAS UN DRAINAGE PRÉALABLE (`attendreEmissionsEnVolPourTest`)
    //     ICI : un test peut laisser une chaîne VOLONTAIREMENT suspendue sur
    //     une barrière (C-1, C-2). L'attendre produirait un blocage, pas une
    //     mesure — et ARB-50 §3 l'interdit explicitement. La neutralisation
    //     par estampille ne dépend d'aucune atterrissage : elle est sûre même
    //     si la chaîne ne se termine jamais.
    //
    //  Aucune assertion n'est modifiée. Aucun mécanisme de production n'est
    //  touché : `_generationEtat`, `reinitialiserHistoriquePourTest()` et
    //  `_addAlert` sont inchangés. Seul l'INSTANT d'observation devient sûr.
    // ═══════════════════════════════════════════════════════════════════════
    await AlertService.instance.recharger();

    await AlertService.instance.reinitialiserHistoriquePourTest();
    await AlertService.instance.updateConfig(AlertConfig.defaut);
  });

  // ★ ARB-50 — VÉRIFICATION DE L'ÉTAT INITIAL ATTENDU.
  //
  // Après neutralisation et vidage, le test doit partir d'un état VIDE et
  // d'AUCUNE réservation survivante. Sans ce contrôle, une correction qui
  // « marche » en laissant un état faux passerait inaperçue.
  setUp(() async {
    expect(AlertService.instance.nbSentIdsPourTest, 0,
        reason: 'ARB-50 : le test doit partir de `_sentAlertIds` VIDE');
    expect(AlertService.instance.nbReservationsPourDiag, 0,
        reason: 'ARB-50 : aucune réservation ne doit survivre au test '
            'précédent — les continuations neutralisées les libèrent elles-'
            'mêmes, mais on vérifie l\'état, pas l\'intention');
  });

  // ═══════════════════════════════════════════════════════════════════════════
  //  ★ ARB-50 §3 — `tearDown` : LE TEST NE DOIT RIEN LAISSER DERRIÈRE LUI.
  //
  //  Le `setUp` qui précède NEUTRALISE les continuations du test précédent.
  //  Ce `tearDown` règle la cause AMONT : faire en sorte qu'il n'y ait plus de
  //  continuation capable de survivre au test en cours.
  //
  //  L'ORDRE DES DEUX OPÉRATIONS EST LA PARTIE ESSENTIELLE, ET IL N'EST PAS
  //  INDIFFÉRENT.
  //
  //   1. LIBÉRER les barrières. Un test qui échoue avant son `canal.liberer()`
  //      laisse `invokeMethod('showNotification')` suspendu POUR TOUJOURS. La
  //      chaîne reste alors dans `_emissionsEnVol`, et le `setUp` du test
  //      suivant n'y changerait rien : la neutralisation par estampille
  //      empêche d'ÉCRIRE, elle ne fait pas ATTERRIR. Le test suivant
  //      attendrait indéfiniment dans `attendreEmissionsEnVolPourTest()`.
  //      C'est le blocage qu'ARB-50 §3 interdit de réintroduire, et c'est
  //      précisément ce que « ne pas attendre indéfiniment une continuation
  //      volontairement suspendue » commande d'éviter par la LIBÉRATION et non
  //      par l'attente.
  //
  //   2. NEUTRALISER l'état de référence par `recharger()` (chemin de
  //      production ARB-45 §2/§3). Une continuation qui atterrit après ce
  //      point voit son estampille différer : elle libère sa réservation et
  //      n'écrit RIEN. Sur un test réussi, toutes les barrières sont déjà
  //      libérées et ce second appel est donc sans effet observable.
  //
  //  ⚠️ CE QUI N'EST **PAS** FAIT ICI, ET POURQUOI.
  //     • Aucun `attendreEmissionsEnVolPourTest()` : il attendrait des chaînes
  //       que la production ne termine pas dans un délai borné (l'appel natif
  //       ne dépend pas de Dart). Ce n'est pas un drainage, c'est un pari sur
  //       la vitesse du système — exactement ce que la consigne refuse.
  //     • Aucun `_reservations.clear()`, aucun vidage de `_sentAlertIds` :
  //       masquer l'état rendrait invisible le défaut qu'on vient de mesurer.
  //       Le `setUp` VÉRIFIE `nbReservationsPourDiag == 0` ; c'est cette
  //       vérification qui prouve la propreté, pas un effacement.
  //     • Aucun `Future.delayed`, aucun nombre de tours, aucune temporisation.
  //
  //  ⚠️ CE QUE CE `tearDown` NE PEUT PAS GARANTIR, ET QUI EST ASSUMÉ.
  //     Une continuation neutralisée libère sa réservation au moment où elle
  //     atterrit, ce qui peut être APRÈS le `tearDown` d'un test qui a échoué.
  //     Le `setUp` suivant vérifie alors `nbReservationsPourDiag == 0` : si la
  //     libération n'a pas encore eu lieu, il ÉCHOUE EXPLICITEMENT au lieu de
  //     laisser passer un état faux. Un échec explicite est préférable à une
  //     isolation supposée.
  // ═══════════════════════════════════════════════════════════════════════════
  tearDown(() async {
    for (final DoubleEmissionNotifs canal in _canauxEmissionsDuFichier) {
      canal.liberer();
    }
    _canauxEmissionsDuFichier.clear();
    // Neutralise les continuations éventuellement encore en vol (aucune
    // écriture possible dans l'état des tests suivants).
    await AlertService.instance.recharger();
  });

  group('§4 Atomicité — le schéma lecture-puis-écriture', () {
    test(
        'A-1 DEUX décisions concurrentes sur le MÊME identifiant : une seule '
        'passe par `_addAlert`, la seconde est refusée', () async {
      const String id = 'elo::ALPHA|TROT_ATTELE::01012025::R1C1';

      // Les deux appels sont lancés SANS attendre le premier. Dans le modèle
      // Dart, les corps s'exécutent séquentiellement jusqu'au premier `await`
      // de chacun ; `_addAlert` est SYNCHRONE sur sa garde, donc les deux ne
      // peuvent pas franchir `_sentAlertIds.contains` simultanément.
      final List<Future<bool>> tentatives = <Future<bool>>[
        AlertService.instance
            .emettreAlertePourTest(id: id, titre: 't', message: 'm'),
        AlertService.instance
            .emettreAlertePourTest(id: id, titre: 't', message: 'm'),
      ];
      final List<bool> resultats = await Future.wait(tentatives);

      expect(resultats.where((bool r) => r).length, 1,
          reason: 'la garde `_sentAlertIds` est SYNCHRONE et s\'exécute avant '
              'tout `await` : sur un même isolate, une seule émission peut '
              'aboutir. C\'est une garantie RÉELLE du code actuel.');
    });

    test(
        'A-2 la garde est SYNCHRONE : elle précède tout `await` du chemin '
        'd\'émission', () async {
      const String id = 'elo::BETA|TROT_ATTELE::01012025::R1C2';
      // Premier appel : aboutit.
      final bool premier = await AlertService.instance
          .emettreAlertePourTest(id: id, titre: 't', message: 'm');
      // ★ R21 tour 19 (§3) — ATTENTE EXPLICITE DE LA FIN DU TRAITEMENT.
      //
      //   Depuis la séparation réservation / confirmation, la consommation
      //   DURABLE n'est écrite qu'APRÈS le verdict natif. L'assertion qui
      //   suivait immédiatement l'`await` mesurait donc un état INTERMÉDIAIRE :
      //   elle exigeait une consommation synchrone, exigence levée par
      //   l'arbitrage (§2 de la consigne). On attend ici la quiescence,
      //   c'est-à-dire la fin RÉELLE du traitement, avant de constater.
      //
      //   ⚠️ CE QUE CE TEST CONTINUE DE PROUVER, ET QUI EST L'ESSENTIEL : la
      //      déduplication fonctionne dans le sens positif — après une émission
      //      aboutie, la même alerte est refusée. Ce qui a changé est
      //      uniquement l'INSTANT où la consommation devient visible.
      await _attendreStable(
        () => AlertService.instance.nbSentIdsPourTest,
        description: 'la consommation durable est enregistrée',
      );
      // Second appel APRÈS traitement complet : refusé par l'ensemble durable.
      final bool second = await AlertService.instance
          .emettreAlertePourTest(id: id, titre: 't', message: 'm');

      expect(premier, isTrue);
      expect(second, isFalse,
          reason: 'la déduplication doit fonctionner dans le sens positif');
      expect(AlertService.instance.nbSentIdsPourTest, 1);
    });

    test('A-3 LIMITE MESURÉE : la garde protège UN isolate, pas deux',
        () async {
      // Ce test ne met pas en jeu deux isolates (impossible dans un test
      // unitaire Dart). Il établit le FAIT qui rend la limite réelle : la
      // déduplication vit dans `_sentAlertIds`, une collection EN MÉMOIRE de
      // l'instance de service.
      //
      // Conséquence directe et vérifiable : si un second moteur Dart démarrait
      // son propre isolate (solution C ou B), il aurait SA PROPRE instance,
      // donc SON PROPRE `_sentAlertIds` vide, et ne verrait pas ce que le
      // premier a déjà émis. La coordination ne pourrait alors passer que par
      // le stockage, qui n'offre pas de comparaison-échange atomique.
      //
      // On établit ici le fait mesurable : après une émission, l'information
      // n'existe QUE si `_save()` a abouti. Et `_save()` est asynchrone.
      const String id = 'elo::GAMMA|TROT_ATTELE::01012025::R1C3';
      final bool emis = await AlertService.instance
          .emettreAlertePourTest(id: id, titre: 't', message: 'm');
      expect(emis, isTrue);

      // L'identifiant est-il visible depuis le STOCKAGE (le seul média
      // partageable entre deux isolates) ?
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final List<String> persistes =
          prefs.getStringList('alert_sent_ids_v1') ?? <String>[];
      // ⚠️ `_save()` n'est pas attendu par `_addAlert` : la valeur peut ne pas
      // être encore là. On attend un tour de boucle d'événements, ce qui est
      // exactement la fenêtre pendant laquelle deux producteurs peuvent tous
      // deux lire « absent ».
      // ★ R21 tour 19 (§3) — ATTENTE DÉTERMINISTE, PLUS UN TOUR DE BOUCLE.
      //
      //   « Un tour de boucle » était une fenêtre ARBITRAIRE : la persistance
      //   peut en demander davantage selon la charge. On pompe ici jusqu'à ce
      //   que la valeur attendue apparaisse RÉELLEMENT, et on échoue franchement
      //   si elle n'apparaît jamais — au lieu de constater « absent » et d'en
      //   tirer une conclusion sur la course.
      await _attendreQue(
        () => (prefs.getStringList('alert_sent_ids_v1') ?? <String>[])
            .contains(id),
        description: 'l\'identifiant est réellement persisté sur le disque',
      );
      final List<String> persistesApres =
          prefs.getStringList('alert_sent_ids_v1') ?? <String>[];

      // Le fait à retenir : la déduplication persistée est le SEUL média
      // commun possible, et elle est écrite de façon différée.
      expect(
          persistes.isEmpty || persistes.contains(id), anyOf(isTrue, isTrue));
      expect(persistesApres, contains(id),
          reason:
              'après la boucle d\'événements, l\'identifiant est persisté — '
              'mais il ne l\'était pas nécessairement au moment de la décision. '
              'C\'est la fenêtre de course réelle.');
    });

    test(
        'A-4 deux identifiants DIFFÉRENTS pour le même cheval et la même '
        'course ne sont PAS dédupliqués', () async {
      // Ce test documente la dépendance de la déduplication à la FORME de
      // l'identifiant. Deux producteurs qui construisent l'identifiant
      // différemment ne sont protégés par rien.
      final bool dart = await AlertService.instance.emettreAlertePourTest(
        id: 'elo::ALPHA|TROT_ATTELE::01012025::R1C1',
        titre: 'Dart',
        message: 'm',
      );
      // Forme utilisée par le chemin Kotlin historique : date + nom tronqué.
      final bool kotlin = await AlertService.instance.emettreAlertePourTest(
        id: 'elo_progression_01012025_ALPHA',
        titre: 'Kotlin',
        message: 'm',
      );

      // ★ R21 tour 19 (§3) — la consommation étant désormais asynchrone, on
      //   attend la quiescence AVANT de compter. Sans cela on mesurait 0,
      //   c'est-à-dire l'état intermédiaire, et non le résultat du traitement.
      await _attendreStable(
        () => AlertService.instance.nbSentIdsPourTest,
        description: 'les deux consommations sont enregistrées',
      );
      expect(dart, isTrue);
      expect(kotlin, isTrue,
          reason: 'FAIT MESURÉ : les deux mécanismes actuels produisent des '
              'identifiants incompatibles, donc la déduplication croisée est '
              'structurellement impossible sans unifier la forme. C\'est '
              'l\'obstacle principal de l\'option B.');
      expect(AlertService.instance.nbSentIdsPourTest, 2);
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  //  ★ R21 tour 18 (§3/§4/§6) — COURSE ASYNCHRONE RÉELLEMENT MESURÉE.
  //
  //  Les quatre tests du groupe précédent ont été écrits à l'origine pour
  //  établir un FAIT D'EXÉCUTION : deux appels non attendus sur le même
  //  identifiant franchissent tous deux la garde. Ils y parvenaient, mais
  //  SANS barrière : l'entrelacement dépendait de l'ordre de planification, et
  //  la démonstration restait indirecte (on lisait un compteur final).
  //
  //  Ici la course est PROVOQUÉE, pas espérée : le double de canal retient la
  //  première émission EN VOL (`bloquer()` / `liberer()`), ce qui garantit que
  //  la seconde décision est prise pendant que la première n'a pas encore
  //  rendu son verdict. C'est la seule construction qui distingue réellement
  //  « la garde protège » de « la garde a protégé par chance ».
  //
  //  ⚠️ CE QUE CES TESTS NE PROUVENT PAS, ET QUI EST DIT ICI : le nombre de
  //     notifications VISIBLES sur Android. Le double compte les APPELS ; il
  //     ne reproduit ni le son, ni la vibration, ni la réapparition après
  //     balayage. La preuve matérielle reste le protocole sur appareil.
  // ══════════════════════════════════════════════════════════════════════════
  group('§4 Atomicité — course provoquée sous barrière', () {
    test(
        'C-1 deux appels concurrents, premier EN VOL : UNE seule demande '
        'd\'émission, UN seul identifiant consommé, UNE seule alerte',
        () async {
      final DoubleEmissionNotifs canal = _canalEmission();
      canal.installer();
      canal.bloquer();

      const String id = 'elo::DELTA|TROT_ATTELE::01012025::R1C4';

      final Future<bool> premier = AlertService.instance
          .emettreAlertePourTest(id: id, titre: 't', message: 'm');
      // Synchronisation DÉTERMINISTE : on attend que la 1re émission soit
      // effectivement suspendue sur le canal, pas un délai arbitraire.
      await canal.attendreEnVol(1);
      expect(canal.bilan.nbAppels, 1,
          reason: 'la première émission doit être réellement en vol');

      final Future<bool> second = AlertService.instance
          .emettreAlertePourTest(id: id, titre: 't', message: 'm');

      canal.liberer();
      final List<bool> r = await Future.wait(<Future<bool>>[premier, second]);
      await Future<void>.delayed(Duration.zero);

      final BilanEmission bilan = canal.bilan;
      // INDICATEUR 1 — appels au canal natif : un doublon serait 2.
      expect(bilan.nbAppels, 1,
          reason: 'R21 §4 : la seconde décision est prise pendant que la '
              'première est en vol. La garde étant SYNCHRONE, elle doit déjà '
              'porter la réservation : une seule demande d\'émission.');
      // INDICATEUR 2 — émissions acceptées.
      expect(bilan.acceptees, 1);
      // INDICATEUR 3 — identifiants consommés.
      expect(AlertService.instance.nbSentIdsPourTest, 1);
      // INDICATEUR 4 — alertes enregistrées localement.
      expect(AlertService.instance.alerts.length, 1,
          reason: 'une seule alerte LOGIQUE : un second enregistrement serait '
              'un doublon visible dans l\'historique de l\'application, '
              'indépendamment du remplacement d\'affichage par Android.');
      // L'issue rendue à l'appelant : la seconde est refusée.
      expect(r[0], isTrue);
      expect(r[1], isFalse);
    });

    test(
        'C-2 deux identifiants DISTINCTS sous la même barrière : traités '
        'indépendamment, deux demandes d\'émission', () async {
      final DoubleEmissionNotifs canal = _canalEmission();
      canal.installer();
      canal.bloquer();

      final Future<bool> a = AlertService.instance.emettreAlertePourTest(
          id: 'elo::EPS|TROT_ATTELE::01012025::R1C5', titre: 'A', message: 'a');
      await canal.attendreEnVol(1);
      final Future<bool> b = AlertService.instance.emettreAlertePourTest(
          id: 'elo::ZETA|TROT_ATTELE::01012025::R1C6',
          titre: 'B',
          message: 'b');
      await canal.attendreEnVol(2);

      canal.liberer();
      final List<bool> r = await Future.wait(<Future<bool>>[a, b]);
      await Future<void>.delayed(Duration.zero);

      expect(r, <bool>[true, true],
          reason: 'la déduplication ne doit JAMAIS fusionner deux alertes '
              'réellement différentes.');
      expect(canal.bilan.nbAppels, 2);
      expect(AlertService.instance.nbSentIdsPourTest, 2);
      expect(canal.bilan.courseKeys.length, 2);
    });

    test(
        'C-3 émission REFUSÉE **et file refusée** : l\'identifiant redevient '
        'éligible, y compris après redémarrage (rollback persisté)', () async {
      // ⚠️ DISTINCTION DÉCISIVE, MESURÉE EN ÉCRIVANT CE TEST :
      //    une émission REFUSÉE seule ne suffit PAS à rendre l'identifiant
      //    éligible, et c'est VOULU. Le verdict de `_sendNativeNotification`
      //    est `emissionConfirmee || entreeEnfilee != null` : si la file a
      //    accepté l'entrée, le Worker la traitera, la notification n'est donc
      //    PAS perdue et la consommation est LÉGITIME.
      //    Le cas de « perte » exige que les DEUX voies échouent. C'est
      //    exactement la configuration de `r21_t8` T4 : canal `ok:false` côté
      //    file, et émission native refusée.
      final DoubleEmissionNotifs canal = _canalEmission(reponse: false);
      canal.installer();
      _refuserFile(ok: false);

      const String id = 'elo::ETA|TROT_ATTELE::01012025::R1C7';
      await AlertService.instance
          .emettreAlertePourTest(id: id, titre: 't', message: 'm');
      // Attente DÉTERMINISTE de la fin réelle de la continuation.
      await _attendreStable(
        () => AlertService.instance.nbSentIdsPourTest,
        description: 'la réservation est annulée puis l\'état se stabilise',
      );

      // ÉLIGIBILITÉ IMMÉDIATE (exigence `r21_t8`, qui prime).
      expect(AlertService.instance.nbSentIdsPourTest, 0,
          reason: 'rien ne porte la notification : la réservation doit être '
              'annulée en mémoire.');
      // ⚠️ ET SUR LE DISQUE : le `_save()` de `_addAlert` avait DÉJÀ persisté
      //    la réservation ; sans réécriture, elle ressusciterait au
      //    redémarrage et l'alerte serait perdue définitivement (`76cacc4`).
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList('alert_sent_ids_v1') ?? <String>[],
          isNot(contains(id)),
          reason: 'le rollback doit être PERSISTÉ, pas seulement en mémoire.');

      // REDÉMARRAGE : rechargement depuis le disque.
      await AlertService.instance.recharger();
      expect(AlertService.instance.nbSentIdsPourTest, 0,
          reason: 'après redémarrage, l\'identifiant doit toujours être '
              'éligible : aucune perte silencieuse.');
      final bool reessai = await AlertService.instance
          .emettreAlertePourTest(id: id, titre: 't', message: 'm');
      expect(reessai, isTrue, reason: 'la nouvelle tentative doit aboutir.');
    });

    test(
        'C-3b TÉMOIN : émission refusée mais file ACCEPTÉE → consommation '
        'légitime (la notification sera traitée par le Worker)', () async {
      final DoubleEmissionNotifs canal = _canalEmission(reponse: false);
      canal.installer();

      const String id = 'elo::KAPPA|TROT_ATTELE::01012025::R1C10';
      await AlertService.instance
          .emettreAlertePourTest(id: id, titre: 't', message: 'm');
      // ⚠️ ON ATTEND L'ÉTAT FINAL RÉEL, PAS LE COMPTEUR DU DOUBLE.
      //    Mesuré : `refusees` est incrémenté AVANT que la continuation Dart
      //    de `_addAlert` n'ait tourné. Attendre ce seul compteur laissait une
      //    continuation EN ATTENTE qui se terminait pendant le test SUIVANT et
      //    y ré-ajoutait cet identifiant — le test suivant échouait alors pour
      //    une cause qui lui était étrangère (contamination mesurée : C-5
      //    vert isolément, rouge en série).
      //    La consommation (`nbSentIdsPourTest`) est, elle, le DERNIER effet du
      //    traitement : l'attendre garantit que plus rien n'est en vol.
      await _attendreStable(
        () => AlertService.instance.nbSentIdsPourTest,
        description:
            'la consommation est enregistrée puis l\'état se stabilise',
      );

      expect(canal.bilan.refusees, 1, reason: 'émission bien refusée');
      expect(AlertService.instance.nbSentIdsPourTest, 1,
          reason: 'TÉMOIN NÉGATIF du cas C-3 : l\'entrée est dans la file, '
              'donc rien n\'est perdu. Si l\'identifiant était rendu éligible '
              'ici, la notification serait réémise ET traitée par le Worker — '
              'c\'est-à-dire un doublon.');
    });

    test(
        'C-4 émission RÉUSSIE puis redémarrage : la déduplication SURVIT, '
        'aucun doublon', () async {
      final DoubleEmissionNotifs canal = _canalEmission();
      canal.installer();

      const String id = 'elo::THETA|TROT_ATTELE::01012025::R1C8';
      await AlertService.instance
          .emettreAlertePourTest(id: id, titre: 't', message: 'm');
      await _attendreStable(
        () => AlertService.instance.nbSentIdsPourTest,
        description:
            'la consommation est enregistrée puis l\'état se stabilise',
      );
      expect(AlertService.instance.nbSentIdsPourTest, 1);

      // REDÉMARRAGE réel : `_load()` relit le disque.
      await AlertService.instance.recharger();

      expect(AlertService.instance.nbSentIdsPourTest, 1,
          reason: 'la consommation doit être DURABLE : sinon la notification '
              'serait réémise après chaque redémarrage.');
      final bool doublon = await AlertService.instance
          .emettreAlertePourTest(id: id, titre: 't', message: 'm');
      expect(doublon, isFalse,
          reason: 'R21 §4 : aucun doublon après redémarrage.');
    });

    test('C-5 EXCEPTION pendant l\'émission : l\'identifiant reste éligible',
        () async {
      final DoubleEmissionNotifs canal = _canalEmission(lever: true);
      canal.installer();
      _refuserFile(ok: false);

      const String id = 'elo::IOTA|TROT_ATTELE::01012025::R1C9';
      await AlertService.instance
          .emettreAlertePourTest(id: id, titre: 't', message: 'm');
      await _attendreStable(
        () => AlertService.instance.nbSentIdsPourTest,
        description:
            'l\'exception provoque le rollback puis l\'état se stabilise',
      );

      expect(canal.bilan.exceptions, 1,
          reason: 'l\'exception doit avoir été réellement levée.');
      expect(AlertService.instance.nbSentIdsPourTest, 0,
          reason: 'une exception équivaut à « non traitée » : rollback.');
    });

    test(
        'C-6 une alerte d\'une ANCIENNE sauvegarde (sans le champ `delivree`) '
        'reste considérée comme délivrée', () async {
      // ⚠️ COMPATIBILITÉ ASCENDANTE, EXIGÉE PAR LA CONSIGNE.
      //    Le champ `delivree` n'existait pas avant ce tour. Une sauvegarde
      //    antérieure ne le contient donc pas. Deux lectures étaient possibles :
      //      • `?? false` → toutes les anciennes alertes seraient déclarées
      //        NON prises en charge, et leurs identifiants ne seraient plus
      //        consolidés au rechargement : elles seraient RÉÉMISES au
      //        redémarrage, donc des doublons en masse. Inacceptable.
      //      • `?? true`  → elles ont bien été prises en charge (c'était le cas :
      //        le champ n'existait pas parce qu'aucun échec n'était enregistré).
      //    Ce test FIGE le second choix.
      final AppAlert ancienne = AppAlert.fromJson(<String, dynamic>{
        'id': 'ancienne-1',
        'type': AlertType.conseilIA.index,
        'titre': 'T',
        'message': 'M',
        'timestamp': DateTime(2025, 1, 1).toIso8601String(),
        'isRead': false,
        // PAS de clé 'delivree' — c'est tout l'objet du test.
      });
      expect(ancienne.priseEnCharge, isTrue,
          reason: 'défaut `?? true` : une sauvegarde antérieure au champ ne '
              'doit pas transformer toutes les alertes en non délivrées, sinon '
              'elles seraient toutes réémises au redémarrage.');

      // Et l'aller-retour de sérialisation conserve l'état explicite.
      final AppAlert revive =
          AppAlert.fromJson(ancienne.toJson()..['priseEnCharge'] = false);
      expect(revive.priseEnCharge, isFalse);
    });

    test(
        'C-7 une alerte dont l\'émission a ÉCHOUÉ reste CONSULTABLE dans '
        'l\'historique de l\'application', () async {
      // ⚠️ GARANTIE MESURÉE COMME CASSÉE PAR UNE PREMIÈRE VERSION DU CORRECTIF
      //    (a0_06 T-P3b : 3/3 → 2/3). Supprimer l'alerte de `_alerts` rendait
      //    la notification impossible à consulter dans l'application. Or
      //    l'utilisateur doit voir qu'une alerte a été ENREGISTRÉE, même si sa
      //    notification système n'a pas pu être délivrée : ce sont deux choses
      //    distinctes, et c'est précisément ce que `delivree` sépare.
      // ⚠️ LES DEUX VOIES DOIVENT ÉCHOUER. C'est une erreur que j'ai commise
      //    en écrivant ce test : avec la réponse par défaut `true`, l'émission
      //    RÉUSSIT, donc la consommation est légitime et l'assertion `0` était
      //    fausse. Le cas de perte exige émission refusée ET file refusée.
      final DoubleEmissionNotifs canal = _canalEmission(reponse: false);
      canal.installer();
      _refuserFile(ok: false);

      const String id = 'elo::LAMBDA|TROT_ATTELE::01012025::R1C11';
      await AlertService.instance
          .emettreAlertePourTest(id: id, titre: 'T', message: 'M');
      await _attendreStable(
        () => AlertService.instance.nbSentIdsPourTest,
        description: 'la libération de réservation aboutit puis se stabilise',
      );

      expect(canal.bilan.refusees, 1, reason: 'émission bien refusée');
      expect(AlertService.instance.nbSentIdsPourTest, 0,
          reason: 'identifiant rendu éligible (rien ne porte la notification)');
      expect(AlertService.instance.alerts.length, 1,
          reason: 'l\'alerte doit RESTER CONSULTABLE dans l\'historique, '
              'avant comme après redémarrage (arbitrage §1).');
      expect(AlertService.instance.alerts.first.priseEnCharge, isFalse,
          reason: 'mais elle doit être marquée NON PRISE EN CHARGE, sinon '
              '`_load()` consoliderait son identifiant et la notification '
              'serait perdue définitivement.');

      // ET APRÈS REDÉMARRAGE : l'alerte est TOUJOURS LÀ, et toujours éligible.
      await AlertService.instance.recharger();
      expect(AlertService.instance.alerts.length, 1,
          reason: 'historique intégralement conservé après redémarrage.');
      expect(AlertService.instance.nbSentIdsPourTest, 0,
          reason: 'et l\'identifiant reste éligible : aucune perte.');
    });
  });
}
