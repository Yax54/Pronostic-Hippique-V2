// ════════════════════════════════════════════════════════════════════════════
//  R21 tour 18 — DOUBLE INSTRUMENTÉ DU CANAL DES NOTIFICATIONS
//
//  ── POURQUOI CE SECOND DOUBLE EXISTE, ET CE QU'IL AJOUTE ───────────────────
//  `double_canal_file_notifs.dart` sert la FILE (`file_notifs`) : il reproduit
//  les clés physiques, la migration, la déduplication `id@timestamp`. Il ne dit
//  RIEN de l'ÉMISSION.
//
//  Or le §2 de la consigne exige de ne pas confondre cinq indicateurs :
//      1. nombre d'appels au canal natif,
//      2. nombre d'émissions acceptées,
//      3. nombre d'identifiants consommés,
//      4. nombre d'alertes enregistrées localement,
//      5. nombre de notifications actives.
//  Le remplacement Android (`notify(id)` écrase) ne prouve PAS l'absence de
//  répétition sonore ou vibratoire : il masque le symptôme, il ne l'annule pas.
//  Ce double COMPTE donc les appels au lieu de les absorber.
//
//  ── CONTRÔLE DES ISSUES (§4) ───────────────────────────────────────────────
//    • [reponse] : `true` (acceptée), `false` (refusée).
//    • [lever] : lève une exception à la place de répondre.
//    • [differe] : la réponse n'est rendue qu'après `liberer()`. C'est ce mode
//      qui permet de MAINTENIR la première émission EN COURS pendant qu'on
//      déclenche la seconde — donc de mesurer une vraie course, au lieu de
//      l'espérer.
//
//  ── CE QUE CE DOUBLE NE PROUVE PAS ─────────────────────────────────────────
//  Le comportement visuel, sonore ou vibratoire réel sur Android. Il prouve
//  seulement COMBIEN de demandes d'émission le code de production a formulées,
//  avec QUEL identifiant et POUR QUELLE alerte. La preuve matérielle reste un
//  protocole sur appareil physique.
// ════════════════════════════════════════════════════════════════════════════

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Canal d'émission utilisé par `AlertService._sendNativeNotification`.
const MethodChannel canalEmissionNotifs =
    MethodChannel('com.racepredictor.predict/permissions');

/// Une demande d'émission, telle que le code de production l'a formulée.
class AppelEmission {
  AppelEmission({
    required this.titre,
    required this.corps,
    required this.notifId,
    required this.courseKey,
  });

  final String titre;
  final String corps;

  /// Identifiant passé au canal (`'id'`), c'est-à-dire celui que
  /// `NotificationManager.notify` utiliserait : un MÊME `notifId` écrase la
  /// notification précédente sur Android.
  final int notifId;

  /// `alert.id` transmis comme `courseKey` (deep link).
  final String courseKey;

  @override
  String toString() =>
      'AppelEmission(notifId: $notifId, courseKey: $courseKey)';
}

/// Résultat d'une séquence d'émission, prêt à être confronté aux cinq
/// indicateurs du §2 (les deux derniers sont fournis par l'appelant).
class BilanEmission {
  BilanEmission({
    required this.appels,
    required this.acceptees,
    required this.refusees,
    required this.exceptions,
  });

  final List<AppelEmission> appels;
  final int acceptees;
  final int refusees;
  final int exceptions;

  int get nbAppels => appels.length;

  /// Nombre d'`notifId` DISTINCTS effectivement présentés au système. Deux
  /// appels de même `notifId` n'affichant qu'une notification, c'est cet
  /// indicateur — et non `nbAppels` — qui décrit l'effet visible immédiat.
  /// ⚠️ Il ne dit RIEN de l'absence de son/vibration répétés (§2).
  int get nbNotifIdsDistincts =>
      appels.map((AppelEmission a) => a.notifId).toSet().length;

  /// Identifiants logiques (`courseKey`) présentés au système.
  Set<String> get courseKeys =>
      appels.map((AppelEmission a) => a.courseKey).toSet();

  @override
  String toString() => 'BilanEmission(appels: $nbAppels, '
      'acceptees: $acceptees, refusees: $refusees, exceptions: $exceptions, '
      'notifIdsDistincts: $nbNotifIdsDistincts, courseKeys: $courseKeys)';
}

/// Double instrumenté du canal d'émission.
///
/// Il ne délègue RIEN, ne déduplique RIEN et ne fusionne RIEN : tout appel est
/// enregistré, ce qui est précisément la condition pour qu'un doublon soit
/// visible au lieu d'être absorbé.
class DoubleEmissionNotifs {
  DoubleEmissionNotifs({this.reponse = true, this.lever = false});

  /// Valeur rendue par le canal quand [lever] est faux.
  bool reponse;

  /// Si vrai, l'appel lève une exception au lieu de répondre.
  bool lever;

  /// Si non nul, chaque appel attend cette `Future` avant de répondre.
  Completer<void>? _barriere;

  final List<AppelEmission> _appels = <AppelEmission>[];
  int _acceptees = 0;
  int _refusees = 0;
  int _exceptions = 0;

  BilanEmission get bilan => BilanEmission(
        appels: List<AppelEmission>.unmodifiable(_appels),
        acceptees: _acceptees,
        refusees: _refusees,
        exceptions: _exceptions,
      );

  /// Nombre d'appels actuellement SUSPENDUS sur la barrière. Permet d'attendre
  /// que N émissions soient réellement « en vol » avant de déclencher la
  /// suivante : synchronisation déterministe, sans délai arbitraire.
  int get enVol => _enAttente;
  int _enAttente = 0;

  /// Installe une barrière : les appels suivants restent suspendus.
  void bloquer() {
    _barriere = Completer<void>();
    _enAttente = 0;
  }

  /// Libère les appels suspendus.
  void liberer() {
    final Completer<void>? b = _barriere;
    _barriere = null;
    _enAttente = 0;
    if (b != null && !b.isCompleted) b.complete();
  }

  /// Attend — de façon déterministe — que [n] émissions soient suspendues.
  Future<void> attendreEnVol(int n) async {
    for (int i = 0; i < 200; i++) {
      if (_enAttente >= n) return;
      await Future<void>.delayed(Duration.zero);
    }
    throw StateError(
      'attendreEnVol($n) : seulement $_enAttente appel(s) en vol après 200 '
      'tours de boucle. Les appels attendus n\'ont pas été formulés.',
    );
  }

  Future<Object?> traiter(MethodCall call) async {
    if (call.method != 'showNotification') return null;

    final Map<Object?, Object?> args =
        (call.arguments as Map<Object?, Object?>?) ?? <Object?, Object?>{};
    _appels.add(AppelEmission(
      titre: (args['title'] ?? '').toString(),
      corps: (args['body'] ?? '').toString(),
      notifId: (args['id'] as int?) ?? -1,
      courseKey: (args['courseKey'] ?? '').toString(),
    ));

    final Completer<void>? b = _barriere;
    if (b != null && !b.isCompleted) {
      _enAttente++;
      await b.future;
      _enAttente--;
    }

    if (lever) {
      _exceptions++;
      throw PlatformException(code: 'NOTIF_ERROR', message: 'double: échec');
    }
    if (reponse) {
      _acceptees++;
      return true;
    }
    _refusees++;
    return false;
  }

  /// Installe le double pour la durée du test.
  void installer() {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(canalEmissionNotifs, traiter);
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(canalEmissionNotifs, null);
    });
  }
}
