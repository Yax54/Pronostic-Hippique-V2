// ARB-45 — CONTRE-ÉPREUVES DÉTERMINISTES : continuations asynchrones d'AlertService.
//
// ══ POURQUOI CE FICHIER EXISTE ══════════════════════════════════════════════
//
//   MESURÉ (diagnostic instrumenté, 3/3 reproductible) : le test A-1 de
//   `r21_section4_atomicite_dedup_test.dart` rend la main avec
//   `_sentAlertIds` VIDE alors que son émission a été ACCEPTÉE (`true`).
//   La consommation durable de l'identifiant est donc encore EN VOL.
//
//       DIAG A-1 -> resultats=[true, false] nbSentIds=0
//       DIAG A-1 -> identifiants consommés : []
//       DIAG A-2 apres attente -> nbSentIds=2
//       DIAG A-2 contenu=[elo::ALPHA|...::R1C1, elo::BETA|...::R1C2]
//
//   L'identifiant ALPHA (celui de A-1) atterrit PENDANT l'attente de A-2 et
//   s'ajoute à son comptage. « 2 » est donc la mesure de DEUX opérations
//   distinctes, dont l'une appartient à un état révolu.
//
// ══ CE QUE CE FICHIER ÉTABLIT, ET AVEC QUELLE MÉTHODE ═══════════════════════
//
//   Aucune temporisation de contournement, aucune dépendance à la charge CPU.
//   L'ordre des événements est contrôlé EXPLICITEMENT par des `Completer` qui
//   RETIENNENT la réponse native de `showNotification` : tant qu'une porte n'est
//   pas complétée, l'émission correspondante est EN VOL de façon certaine.
//
//   Chaque émission obtient SA PROPRE porte (index). Un frein à porte unique
//   ferait répondre les émissions suivantes avec le verdict de la première :
//   ce serait une erreur de harnais, pas une mesure.
//
//   La distinction que ce fichier doit rendre impossible à confondre :
//     • DÉFAUT DE PRODUCTION — une opération engagée modifie l'état APRÈS un
//       reset / une restauration, ou une réservation fantôme bloque une alerte
//       légitime.
//     • DÉFAUT DE HARNAIS — un test se termine alors que son opération est en
//       vol, et l'état du test suivant en est contaminé.
//
// ══ DEUX MÉCANISMES PRÉEXISTANTS QUI NE SONT PAS L'OBJET DE CES TESTS ═══════
//
//   Ils ont été lus avant d'écrire les assertions, parce que les confondre avec
//   le défaut d'ARB-45 aurait produit un faux positif :
//
//   1. `_load()` (l.1035) RÉCONCILIE l'historique : toute alerte de `_alerts`
//      portant `priseEnCharge == true` voit son identifiant ajouté à
//      `_sentAlertIds`. Toute mesure de « identifiant consommé » après un
//      `recharger()` peut donc être le fait de cette réconciliation, et non
//      d'une continuation. C'est pourquoi E-2 place explicitement l'alerte en
//      `priseEnCharge = false` : son émission est encore en vol, donc elle n'a
//      pas été délivrée, et cette valeur est la VÉRITÉ de l'état à cet instant.
//
//   2. « Traitée » (`traitee == true`) signifie : ÉMISE **ou** PERSISTÉE dans
//      la file native (`FileNotifsDart`), cette dernière étant traitée par le
//      Worker. Un refus du CANAL d'émission n'est donc pas un refus de
//      traitement : tant que la file accepte l'entrée, l'identifiant EST
//      consommé — comportement voulu, documenté l.1879-1881 et l.1889-1899.
//      Pour exercer le chemin « non traitée » (refus, échec, exception), il
//      faut donc que la FILE refuse aussi : c'est ce que fait [_refuserLaFile].
//      `FileNotifsDart._appeler` ne lève jamais — toute exception y devient
//      `ok: false` —, donc le seul moyen d'obtenir un refus réel est de faire
//      répondre `ok: false` au canal de file.
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/alert_service.dart';

import '../support/double_canal_file_notifs.dart';

/// Canal natif des notifications (production : `MainActivity.kt`).
const MethodChannel _canalPermissions =
    MethodChannel('com.racepredictor.predict/permissions');

/// Clés effacées par un reset complet (sous-ensemble utile à ces tests).
const List<String> _clesEffacees = <String>[
  'alert_history_v1',
  'alert_sent_ids_v1',
  'tracked_courses_v1',
  'alert_config_v2',
  'alert_resultats_verifies_v1',
];

/// Retient les réponses natives de `showNotification`.
///
/// Contrat : chaque appel reçoit SA porte. Tant qu'une porte n'est pas
/// complétée, l'émission correspondante est réellement en vol.
class _FreinEmission {
  final List<Completer<Object?>> _portes = <Completer<Object?>>[];
  final List<MethodCall> _recus = <MethodCall>[];

  /// Nombre d'appels réellement parvenus au canal.
  int get appels => _recus.length;

  /// Méthodes reçues, dans l'ordre.
  List<String> get methodes => _recus.map((MethodCall c) => c.method).toList();

  Future<Object?> _attendre(MethodCall call) {
    _recus.add(call);
    final Completer<Object?> porte = Completer<Object?>();
    _portes.add(porte);
    return porte.future;
  }

  /// Installe le handler sur le canal des permissions.
  void installer() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_canalPermissions, _attendre);
    addTearDown(() {
      // Aucune opération ne doit rester en vol après le test : on libère
      // toutes les portes encore ouvertes, en SUCCÈS, puis on retire le
      // handler. Ce n'est pas un contournement d'assertion — toutes les
      // assertions sont déjà évaluées à ce stade.
      for (final Completer<Object?> p in _portes) {
        if (!p.isCompleted) p.complete(true);
      }
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_canalPermissions, null);
    });
  }

  /// Laisse l'émission [index] aboutir en SUCCÈS (le natif répond « émise »).
  void liberer(int index) {
    final Completer<Object?> p = _portes[index];
    if (!p.isCompleted) p.complete(true);
  }

  /// Laisse l'émission [index] aboutir en ÉCHEC (le natif répond « non émise »).
  void refuser(int index) {
    final Completer<Object?> p = _portes[index];
    if (!p.isCompleted) p.complete(false);
  }

  /// Laisse l'émission [index] aboutir en EXCEPTION.
  void echouer(int index) {
    final Completer<Object?> p = _portes[index];
    if (!p.isCompleted) p.completeError(Exception('refus natif'));
  }
}

/// Force la FILE native à REFUSER toute écriture.
///
/// Nécessaire pour atteindre réellement le chemin « non traitée » : un refus du
/// seul canal d'émission laisse `entreeEnfilee != null`, donc `traitee == true`.
/// Remplace le handler posé par [installerDoubleCanalFileNotifs] pour la durée
/// du test courant uniquement.
void _refuserLaFile() {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(canalFileNotifs, (MethodCall call) async {
    return <String, Object?>{
      'ok': false,
      'entrees': <String>[],
      'motif': 'refus simulé (contre-épreuve ARB-45)',
    };
  });
}

const String _idAlpha = 'elo::ALPHA|TROT_ATTELE::01012025::R1C1';
const String _idBeta = 'elo::BETA|TROT_ATTELE::01012025::R1C2';
const String _idGamma = 'elo::GAMMA|TROT_ATTELE::01012025::R1C3';

/// Avance la boucle d'événements jusqu'à ce que [condition] soit vraie.
///
/// Sort dès que l'événement observé est arrivé ; échoue s'il n'arrive pas dans
/// la borne. Ce n'est pas une attente de durée : la durée n'est pas la mesure.
Future<void> _jusqua(bool Function() condition, String description) async {
  for (int i = 0; i < 400; i++) {
    if (condition()) return;
    await Future<void>.delayed(Duration.zero);
  }
  fail('événement jamais observé : $description');
}

/// Exécute un reset complet RÉEL, avec un effacement réel des clés.
Future<void> _reset() {
  return AlertService.instance.executerResetComplet(() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    for (final String cle in _clesEffacees) {
      await prefs.remove(cle);
    }
  });
}

void main() {
  late _FreinEmission frein;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    installerDoubleCanalFileNotifs(null, refleterLeStockage: true);
    AlertService.instance.reinitialiserChaineFilePourTest();
    await AlertService.instance.reinitialiserHistoriquePourTest();
    await AlertService.instance.updateConfig(AlertConfig.defaut);
    frein = _FreinEmission()..installer();
  });

  Future<bool> emettre(String id) =>
      AlertService.instance.emettreAlertePourTest(
          id: id, titre: 't', message: 'm');

  // ══════════════════════════════════════════════════════════════════════════
  // GROUPE A — Le défaut de HARNAIS : contamination entre deux tests.
  // Exigences : A (continuation en vol), B (réinitialisation pendant), C (pas
  // de contamination de A-2 après correction).
  // ══════════════════════════════════════════════════════════════════════════
  group('A — contamination du harnais par une continuation en vol', () {
    test('A-1 l\'opération reste EN VOL quand le corps du test se termine',
        () async {
      // ── A : la continuation est réellement en vol à la fin du corps ──────
      final bool emis = await emettre(_idAlpha);
      expect(emis, isTrue, reason: 'l\'alerte est réservée puis confiée');
      await _jusqua(() => frein.appels == 1, 'appel showNotification');
      expect(frein.methodes, <String>['showNotification']);

      // Rien n'est encore consommé : c'est le contrat R21 (la consommation
      // n'a lieu qu'après le verdict), donc pas un défaut.
      expect(AlertService.instance.nbSentIdsPourTest, 0);
      expect(AlertService.instance.nbReservationsPourDiag, 1,
          reason: 'la réservation est la SEULE trace de l\'opération en vol');

      // ── B : on ne libère PAS ici. La porte reste ouverte au-delà du corps
      //        du test : la tentative de réinitialisation du test suivant se
      //        produira pendant que cette continuation est encore en vol.
      addTearDown(() async {
        // ISOLATION DU HARNAIS (§1 : « l'attente de leur achèvement effectif »).
        // Sans ces deux lignes, la continuation de A-1 atterrirait pendant
        // l'attente de A-2 et son identifiant s'ajouterait au comptage de A-2.
        frein.liberer(0);
        await AlertService.instance.attendreEmissionsEnVolPourTest();
      });
    });

    test('A-2 après correction, la continuation de A-1 ne contamine pas A-2',
        () async {
      // Le `setUp` a vidé l'historique ; le tearDown de A-1 a attendu la fin
      // RÉELLE de son opération. L'état d'entrée doit donc être propre.
      expect(AlertService.instance.nbSentIdsPourTest, 0,
          reason: 'AVANT CORRECTION : ce test mesurait 2 identifiants — celui '
              'de A-2 et celui de A-1, atterri pendant l\'attente');
      expect(AlertService.instance.nbReservationsPourDiag, 0,
          reason: 'aucune réservation de l\'ancien test ne survit à l\'attente');

      final bool premier = await emettre(_idBeta);
      await _jusqua(() => frein.appels == 1, 'appel showNotification de A-2');
      frein.liberer(0);
      await AlertService.instance.attendreEmissionsEnVolPourTest();

      final int apres = AlertService.instance.nbSentIdsPourTest;
      final List<String> contenu =
          AlertService.instance.identifiantsConsommesPourDiag;

      expect(premier, isTrue);
      expect(apres, 1,
          reason: 'un seul identifiant compté. Contenu mesuré : '
              '${contenu.join(", ")}');
      expect(contenu, <String>[_idBeta],
          reason: 'le contenu doit être EXACTEMENT l\'identifiant de ce test, '
              'et rien d\'autre : ni identifiant étranger, ni consommation '
              'prématurée du second appel');
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  // GROUPE B — Libération des réservations sur les trois issues.
  // Exigences : F (succès / refus / échec), H (pas de consommation prématurée),
  // G (alerte ultérieure non bloquée).
  // ══════════════════════════════════════════════════════════════════════════
  group('B — libération des réservations sur les trois issues', () {
    test('B-1 SUCCÈS : la réservation devient une consommation durable',
        () async {
      final bool emis = await emettre(_idGamma);
      expect(emis, isTrue);
      await _jusqua(() => frein.appels == 1, 'appel showNotification');
      expect(AlertService.instance.nbReservationsPourDiag, 1);

      frein.liberer(0);
      await AlertService.instance.attendreEmissionsEnVolPourTest();

      expect(AlertService.instance.nbReservationsPourDiag, 0,
          reason: 'la réservation est libérée après le verdict positif');
      expect(AlertService.instance.identifiantsConsommesPourDiag,
          <String>[_idGamma],
          reason: 'l\'identifiant est consommé — et seulement APRÈS le verdict');

      // Contrôle du volet PERSISTANT (H : la consommation doit être durable).
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList('alert_sent_ids_v1'),
          contains(_idGamma),
          reason: 'une consommation qui ne survivrait pas au redémarrage serait '
              'un doublon au prochain lancement');
    });

    test('B-2 REFUS (canal ET file) : réservation libérée, identifiant NON '
        'consommé', () async {
      // La file refuse AUSSI : sans cela `traitee` resterait vrai et
      // l'identifiant serait consommé — comportement voulu, pas le cas testé.
      _refuserLaFile();
      final bool emis = await emettre(_idGamma);
      expect(emis, isTrue);
      await _jusqua(() => frein.appels == 1, 'appel showNotification');

      frein.refuser(0);
      await AlertService.instance.attendreEmissionsEnVolPourTest();

      // Contrat R21 : « non traitée » ⇒ l'identifiant redevient éligible.
      expect(AlertService.instance.nbReservationsPourDiag, 0,
          reason: 'aucune réservation fantôme après un refus');
      expect(AlertService.instance.identifiantsConsommesPourDiag, isEmpty,
          reason: 'aucune consommation prématurée : le verdict était négatif');

      // Contrôle du volet PERSISTANT : aucune consommation fantôme sur disque,
      // sinon `_load()` la relirait au redémarrage et l'alerte serait perdue.
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final List<String> disque =
          prefs.getStringList('alert_sent_ids_v1') ?? const <String>[];
      expect(disque, isNot(contains(_idGamma)),
          reason: 'une consommation fantôme persistée rendrait la notification '
              'définitivement non réémissible. Disque : $disque');
    });

    test('B-3 EXCEPTION NATIVE : réservation libérée, identifiant NON consommé',
        () async {
      _refuserLaFile();
      final bool emis = await emettre(_idGamma);
      expect(emis, isTrue);
      await _jusqua(() => frein.appels == 1, 'appel showNotification');

      frein.echouer(0);
      await AlertService.instance.attendreEmissionsEnVolPourTest();

      expect(AlertService.instance.nbReservationsPourDiag, 0,
          reason: 'une exception ne doit pas laisser de réservation');
      expect(AlertService.instance.identifiantsConsommesPourDiag, isEmpty,
          reason: 'une exception ne consomme pas l\'identifiant');
    });

    test('B-4 après un refus, une nouvelle tentative est ACCEPTÉE (G)',
        () async {
      _refuserLaFile();
      await emettre(_idGamma);
      await _jusqua(() => frein.appels == 1, 'premier appel');
      frein.refuser(0);
      await AlertService.instance.attendreEmissionsEnVolPourTest();
      expect(AlertService.instance.identifiantsConsommesPourDiag, isEmpty);

      // La file accepte de nouveau : le second essai doit aboutir.
      installerDoubleCanalFileNotifs(null, refleterLeStockage: true);
      final bool seconde = await emettre(_idGamma);
      expect(seconde, isTrue,
          reason: 'le refus a rendu l\'identifiant éligible, donc la seconde '
              'tentative doit être acceptée');
      await _jusqua(() => frein.appels == 2, 'second appel showNotification');

      frein.liberer(1);
      await AlertService.instance.attendreEmissionsEnVolPourTest();
      expect(AlertService.instance.identifiantsConsommesPourDiag,
          <String>[_idGamma],
          reason: 'une seule consommation, malgré deux tentatives');
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  // GROUPE C — RESET RÉEL pendant une émission en vol. Exigence D.
  // Ici le chemin est de PRODUCTION : c'est ce qui distingue le défaut de
  // harnais du défaut de production.
  // ══════════════════════════════════════════════════════════════════════════
  group('C — reset complet pendant une émission en vol', () {
    test('C-1 la continuation de l\'ancien état ne consomme RIEN après reset',
        () async {
      final bool emis = await emettre(_idGamma);
      expect(emis, isTrue);
      await _jusqua(() => frein.appels == 1, 'appel showNotification');
      expect(AlertService.instance.nbReservationsPourDiag, 1,
          reason: 'l\'opération est bien en vol au moment du reset');

      await _reset();

      // L'opération est libérée APRÈS le reset : c'est exactement le cas de
      // la continuation tardive que le §2 interdit de laisser écrire.
      frein.liberer(0);
      await AlertService.instance.attendreEmissionsEnVolPourTest();

      expect(AlertService.instance.nbReservationsPourDiag, 0,
          reason: 'après un reset RÉUSSI et l\'atterrissage de toutes les '
              'continuations, aucune réservation fantôme ne subsiste (§3)');
      expect(AlertService.instance.identifiantsConsommesPourDiag, isEmpty,
          reason: 'AVANT CORRECTION : cet identifiant était consommé dans le '
              'NOUVEL état, alors qu\'il appartenait à l\'état révolu');
    });

    test('C-2 la même alerte est de nouveau émissible après le reset (G)',
        () async {
      await emettre(_idGamma);
      await _jusqua(() => frein.appels == 1, 'premier appel');
      await _reset();
      frein.liberer(0);
      await AlertService.instance.attendreEmissionsEnVolPourTest();

      // Émission neuve, avec SA porte, dans l'état neuf.
      final bool emis = await emettre(_idGamma);
      expect(emis, isTrue,
          reason: 'AVANT CORRECTION : refusée en doublon alors que l\'état qui '
              'la portait a été effacé — la déduplication survivait au reset');
      await _jusqua(() => frein.appels == 2, 'second appel');
      frein.liberer(1);
      await AlertService.instance.attendreEmissionsEnVolPourTest();

      expect(AlertService.instance.identifiantsConsommesPourDiag,
          <String>[_idGamma],
          reason: 'la tentative postérieure au reset aboutit normalement — '
              'témoin positif : la mesure du C-1 n\'est pas tautologique');
    });

    test('C-3 la continuation tardive n\'écrit rien sur le DISQUE non plus',
        () async {
      await emettre(_idGamma);
      await _jusqua(() => frein.appels == 1, 'appel showNotification');
      await _reset();
      frein.liberer(0);
      await AlertService.instance.attendreEmissionsEnVolPourTest();

      // Exigence §2 : ni « état RAM » NI « état persistant ».
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final List<String> disque =
          prefs.getStringList('alert_sent_ids_v1') ?? const <String>[];
      expect(disque, isNot(contains(_idGamma)),
          reason: 'le reset a effacé la clé et la continuation neutralisée ne '
              'doit pas la recréer. Disque mesuré : $disque');
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  // GROUPE D — ABSENCE D'INTERBLOCAGE (exigence I).
  // ══════════════════════════════════════════════════════════════════════════
  group('D — aucune attente circulaire entre opération engagée et reset', () {
    test('D-1 le reset s\'achève ALORS QU\'une émission reste retenue',
        () async {
      await emettre(_idGamma);
      await _jusqua(() => frein.appels == 1, 'appel showNotification');

      // Le frein N'EST PAS libéré. Si le reset attendait l'émission, cette
      // ligne ne rendrait jamais la main. Le seul fait d'atteindre l'assertion
      // suivante EST la mesure de l'absence d'interblocage.
      await _reset();

      expect(AlertService.instance.nbReservationsPourDiag, 1,
          reason: 'la réservation est CONSERVÉE tant que l\'émission est en '
              'vol : la vider ici serait le « vidage aveugle » interdit (§3), '
              'et rouvrirait un doublon si l\'alerte était réémise');

      // Nettoyage, puis constat de la remise à zéro à l'atterrissage.
      frein.liberer(0);
      await AlertService.instance.attendreEmissionsEnVolPourTest();
      expect(AlertService.instance.nbReservationsPourDiag, 0);
      expect(AlertService.instance.identifiantsConsommesPourDiag, isEmpty,
          reason: 'l\'opération née avant le reset n\'a rien consommé non plus');
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  // GROUPE E — La méthode d'attente (§5) et la restauration (§2/§3, exigence E).
  // ══════════════════════════════════════════════════════════════════════════
  group('E — attente réelle et restauration', () {
    test('E-1 l\'attente ne rend pas la main et ne fabrique aucun succès',
        () async {
      await emettre(_idGamma);
      await _jusqua(() => frein.appels == 1, 'appel showNotification');

      bool terminee = false;
      final Future<void> attente = AlertService.instance
          .attendreEmissionsEnVolPourTest()
          .then((_) => terminee = true);

      // Elle est bien suspendue : preuve qu'elle attend les opérations
      // RÉELLES et non une durée arbitraire.
      await Future<void>.delayed(Duration.zero);
      expect(terminee, isFalse,
          reason: 'elle ne doit pas rendre la main tant que l\'émission est '
              'en vol');

      // Et elle n'a rien fabriqué.
      expect(AlertService.instance.nbSentIdsPourTest, 0,
          reason: 'aucun succès simulé : sans verdict, aucune consommation');
      expect(AlertService.instance.nbReservationsPourDiag, 1,
          reason: 'aucune collection vidée artificiellement');

      frein.liberer(0);
      await attente;
      expect(terminee, isTrue);
      expect(AlertService.instance.identifiantsConsommesPourDiag,
          <String>[_idGamma],
          reason: 'une fois l\'émission aboutie, l\'attente observe la vraie '
              'consommation');
    });

    test('E-2 une RESTAURATION pendant une émission en vol n\'est pas polluée',
        () async {
      await emettre(_idGamma);
      await _jusqua(() => frein.appels == 1, 'appel showNotification');

      // PRÉCONDITION EXACTE, ET NON UN ARTIFICE : l'alerte est encore EN VOL,
      // donc elle n'a pas été délivrée. Elle est donc persistée en
      // `priseEnCharge = false` — valeur rendue par l'API de test du service,
      // qui laisse par ailleurs le message et l'identifiant inchangés.
      //
      // Deux raisons, toutes deux mesurées :
      //   • c'est la VÉRITÉ de l'état (rien n'a été émis) ;
      //   • cela neutralise la réconciliation de `_load()` (l.1035), qui sinon
      //     consommerait l'identifiant de son propre chef et rendrait la mesure
      //     ininterprétable.
      // Une mutation directe de `alerts.first.priseEnCharge` NE convient pas :
      // `_load()` relit le disque et réapplique `j['priseEnCharge'] ?? true`
      // (l.250), donc la mutation en RAM est perdue — constaté en exécution.
      final AppAlert alerte =
          AlertService.instance.alerts.firstWhere((AppAlert a) => !a.isRead,
              orElse: () => AlertService.instance.alerts.first);
      await AlertService.instance.marquerCommeNonPriseEnChargePourTest(
          alerte.id);

      // Restauration : `recharger()` remplace l'état de référence.
      await AlertService.instance.recharger();
      final List<String> apresRestauration =
          AlertService.instance.identifiantsConsommesPourDiag;
      expect(apresRestauration, isEmpty,
          reason: 'point de départ : l\'état restauré ne contient aucun '
              'identifiant consommé');

      // La continuation de l'état antérieur atterrit MAINTENANT.
      frein.liberer(0);
      await AlertService.instance.attendreEmissionsEnVolPourTest();

      expect(AlertService.instance.identifiantsConsommesPourDiag,
          apresRestauration,
          reason: 'AVANT CORRECTION : l\'identifiant de l\'état antérieur '
              's\'ajoutait à l\'état restauré. §2 : une opération commencée '
              'avant une restauration ne doit pas modifier tardivement le '
              'nouvel état');
      expect(AlertService.instance.nbReservationsPourDiag, 0,
          reason: 'la réservation en vol est libérée à l\'atterrissage');

      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final List<String> disque =
          prefs.getStringList('alert_sent_ids_v1') ?? const <String>[];
      expect(disque, isNot(contains(_idGamma)),
          reason: 'contrôle du volet PERSISTANT (§2). Disque : $disque');
    });

    test('E-3 TÉMOIN POSITIF : après restauration, une émission NEUVE est bien '
        'consommée', () async {
      // Sans ce témoin, « identifiants consommés vide » pourrait n'être que
      // l'effet d'un appareil de mesure incapable de voir une consommation —
      // c'est exactement la mesure tautologique que ce chantier a déjà payée.
      await emettre(_idGamma);
      await _jusqua(() => frein.appels == 1, 'appel showNotification');
      final AppAlert alerte =
          AlertService.instance.alerts.firstWhere((AppAlert a) => !a.isRead,
              orElse: () => AlertService.instance.alerts.first);
      await AlertService.instance.marquerCommeNonPriseEnChargePourTest(
          alerte.id);
      await AlertService.instance.recharger();
      frein.liberer(0);
      await AlertService.instance.attendreEmissionsEnVolPourTest();
      expect(AlertService.instance.identifiantsConsommesPourDiag, isEmpty,
          reason: 'rappel du résultat de E-2 : rien de l\'ancien état');

      // Émission neuve, dans l'état restauré : elle DOIT être vue.
      final bool emis = await emettre(_idBeta);
      expect(emis, isTrue);
      await _jusqua(() => frein.appels == 2, 'second appel');
      frein.liberer(1);
      await AlertService.instance.attendreEmissionsEnVolPourTest();

      expect(AlertService.instance.identifiantsConsommesPourDiag,
          <String>[_idBeta],
          reason: 'l\'appareil de mesure sait voir une consommation réelle : '
              'le vide de E-2 est donc une information, pas une cécité');
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  // GROUPE F — FERMETURE DE LA FENÊTRE INVISIBLE DE `_ecrireProtege`.
  //
  //   Avant correction, `_ecrireProtege` était `async` et appelait
  //   `await SharedPreferences.getInstance()` AVANT d'inscrire sa future dans
  //   `_ecrituresEnCours` : une écriture ENGAGÉE pouvait donc être absente du
  //   registre, et le drain du reset (comme tout observateur) conclure à tort
  //   « plus rien en vol ».
  //
  //   La mesure F-1 est SYNCHRONE : elle ne laisse aucune microtâche
  //   s'exécuter entre le déclenchement et la lecture du registre. C'est la
  //   seule façon de prouver que l'enregistrement précède la première
  //   suspension, et non qu'il finit par arriver.
  // ══════════════════════════════════════════════════════════════════════════
  group('F — l\'écriture est enregistrée AVANT sa première suspension', () {
    test('F-1 sans le moindre await, le registre compte déjà l\'écriture',
        () async {
      expect(AlertService.instance.nbEcrituresEnCours, 0);

      // Aucun `await` entre ces deux lignes — c'est le cœur de la mesure.
      final Future<bool> ecriture =
          AlertService.instance.declencherEcriturePourTest();
      final int enVolImmediat = AlertService.instance.nbEcrituresEnCours;

      expect(enVolImmediat, 1,
          reason: 'AVANT CORRECTION : cette valeur valait 0. L\'écriture était '
              'pourtant ENGAGÉE (sa future existait déjà), mais invisible du '
              'registre pendant le `await getInstance()` — c\'est la fenêtre '
              'que le §2 du complément demande de fermer');

      // Témoin positif : la future aboutit réellement et le registre se vide.
      final bool confirmee = await ecriture;
      expect(confirmee, isTrue,
          reason: 'le stockage confirme l\'écriture (support de test)');
      expect(AlertService.instance.nbEcrituresEnCours, 0,
          reason: 'l\'écriture est retirée du registre à son issue');
    });

    test('F-2 un reset pendant la fenêtre ne bloque pas et n\'écrit pas après '
        'coup', () async {
      // L'écriture est déclenchée puis un reset démarre AVANT de l'attendre.
      final Future<bool> ecriture =
          AlertService.instance.declencherEcriturePourTest();
      expect(AlertService.instance.nbEcrituresEnCours, 1,
          reason: 'elle est visible dès sa naissance (fenêtre fermée)');
      expect(AlertService.instance.nbEcrituresEnAttentePourDiag, 1,
          reason: 'et elle est correctement classée « engagée, pas encore '
              'exécutante » — c\'est cette distinction qui évite que le drain '
              'attende une écriture qui ne peut pas progresser');
      expect(AlertService.instance.nbEcrituresExecutantesPourDiag, 0);

      // MESURE ANTI-INTERBLOCAGE : si le drain attendait cette écriture, il
      // attendrait une future suspendue dans `getInstance()` et ce `await` ne
      // rendrait jamais la main. Le seul fait d'atteindre la ligne suivante
      // est la mesure. (Constaté AVANT la séparation des deux registres :
      // V25-M3 échouait exactement là, 2/2.)
      await _reset();

      final bool resultat = await ecriture;

      // Deux issues admissibles, toutes deux correctes : refusée avant
      // écriture (contrôle 2), ou exécutée puis effacée derrière. Ce qui est
      // interdit, c'est une écriture qui aboutirait APRÈS le reset.
      expect(AlertService.instance.nbEcrituresEnCours, 0);
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList('alert_sent_ids_v1'), isNull,
          reason: 'la clé est restée absente : aucune écriture tardive n\'a été '
              'commise après l\'effacement (résultat de l\'écriture : '
              '$resultat)');
    });

    test('F-3 les cinq issues sont distinguées, pas confondues', () async {
      // Les compteurs sont CUMULATIFS sur le singleton (aucun `setUp` ne les
      // remet à zéro, et en ajouter un serait une commodité de harnais de plus).
      // On mesure donc des DELTAS, ce qui est aussi plus robuste : la mesure ne
      // dépend plus du nombre de tests exécutés avant.
      Map<String, int> base = AlertService.instance.etatsEmissionPourDiag;

      // 1) ÉMISSION ACCEPTÉE, pas encore consommée.
      await emettre(_idGamma);
      await _jusqua(() => frein.appels == 1, 'appel showNotification');
      Map<String, int> etats = AlertService.instance.etatsEmissionPourDiag;
      expect(etats['emissionsAcceptees']! - base['emissionsAcceptees']!, 1,
          reason: 'une émission a bien été acceptée');
      expect(etats['emissionsEnVol']! - base['emissionsEnVol']!, 1,
          reason: 'elle est encore en vol : la réponse native est retenue');
      expect(etats['consommationsConfirmees']! - base['consommationsConfirmees']!,
          0,
          reason: 'acceptée ≠ consommée : rien n\'a encore été écrit sur disque');

      // 2) CONSOMMATION DURABLE CONFIRMÉE.
      frein.liberer(0);
      await AlertService.instance.attendreEmissionsEnVolPourTest();
      etats = AlertService.instance.etatsEmissionPourDiag;
      expect(etats['emissionsEnVol'], base['emissionsEnVol'],
          reason: 'plus aucune émission en vol (retour à la valeur de départ)');
      expect(etats['ecrituresEnCours'], 0,
          reason: 'la chaîne ne se termine qu\'une fois l\'écriture achevée');
      expect(etats['consommationsConfirmees']! - base['consommationsConfirmees']!,
          1,
          reason: 'le stockage a CONFIRMÉ l\'écriture — c\'est la seule preuve '
              'de consommation durable admise par le §4');
      expect(etats['ecrituresEchouees'], base['ecrituresEchouees'],
          reason: 'aucune écriture en échec dans ce scénario');

      // 3) CONTINUATION OBSOLÈTE : comptée à part, et sans écriture.
      base = AlertService.instance.etatsEmissionPourDiag;
      await emettre(_idBeta);
      await _jusqua(() => frein.appels == 2, 'second appel');
      await _reset();
      frein.liberer(1);
      await AlertService.instance.attendreEmissionsEnVolPourTest();
      etats = AlertService.instance.etatsEmissionPourDiag;
      expect(
          etats['continuationsObsoletes']! - base['continuationsObsoletes']!, 1,
          reason: 'la continuation tardive est comptée comme obsolète, '
              'distinctement d\'un succès et d\'un échec');
      expect(AlertService.instance.identifiantsConsommesPourDiag, isEmpty,
          reason: 'une continuation obsolète n\'écrit rien');
    });
  });
}
