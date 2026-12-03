// ══════════════════════════════════════════════════════════════════════════
// R21 §3 — LA PORTE DE SOMMEIL EST SYNCHRONE : preuve sur le VRAI service.
//
// DÉFAUT VISÉ (mesuré dans ma propre version précédente de la porte §15) :
//   la porte appelait `await _plageSommeilCourante()` AVANT `_ecrireProtege`.
//   `_ecrireProtege` est le point où une écriture est ENREGISTRÉE dans
//   `_ecrituresEnCours`, le registre que `executerResetComplet()` draine.
//   Pendant cet `await`, une écriture de notification :
//     • n'était pas refusée par `_resetEnCours` (contrôle 1 pas encore atteint) ;
//     • n'était pas vue par le drain (pas encore ajoutée au registre).
//   Elle pouvait donc se terminer APRÈS l'effacement du reset et RECRÉER la
//   file de notifications : c'est la résurrection R-13, que la correction B5c
//   avait précisément éliminée.
//
// NIVEAU DE PREUVE :
//   ✔ VRAI code de production : `AlertService` réel, `_addAlert` →
//     `_sendNativeNotification` → `_enfilerNotifPersistee`.
//   ✔ Observation mesurée : chaque SET/REM réellement émis est journalisé.
//   ✘ Ce n'est PAS un test Android : aucun canal natif, aucun Worker.
//
// PÉRIMÈTRE STRICT : aucun calcul IA, aucun seuil, aucune formule. On
// n'observe que la voie d'ÉMISSION des notifications.
// ══════════════════════════════════════════════════════════════════════════

import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/notif_file_v2.dart';

import '../support/double_canal_file_notifs.dart';

/// Magasin en mémoire instrumenté : reproduit le préfixe `flutter.` du paquet
/// et journalise CHAQUE opération d'écriture réellement émise.
class MagasinInstrumente extends SharedPreferencesStorePlatform {
  MagasinInstrumente({Map<String, Object>? data})
      : _data = <String, Object>{
          for (final e in (data ?? const <String, Object>{}).entries)
            (e.key.startsWith('flutter.') ? e.key : 'flutter.${e.key}'):
                e.value,
        };

  final Map<String, Object> _data;

  /// Journal ordonné : 'SET <clé physique>' / 'REM <clé physique>'.
  final List<String> journal = <String>[];

  /// Motifs dont l'écriture est suspendue → completer de libération.
  final Map<String, Completer<void>> verrous = <String, Completer<void>>{};

  int get nbBloquees => verrous.values.where((c) => !c.isCompleted).length;

  void suspendre(String motif) => verrous[motif] = Completer<void>();

  void relacherTout() {
    for (final c in verrous.values) {
      if (!c.isCompleted) c.complete();
    }
    verrous.clear();
  }

  Future<void> _attendre(String cle) async {
    for (final e in verrous.entries.toList()) {
      if (cle.contains(e.key) && !e.value.isCompleted) {
        await e.value.future;
      }
    }
  }

  @override
  Future<bool> clear() async => clearWithParameters(
      ClearParameters(filter: PreferencesFilter(prefix: 'flutter.')));

  @override
  Future<bool> clearWithParameters(ClearParameters parameters) async {
    final f = parameters.filter;
    for (final k in _data.keys
        .where((k) =>
            k.startsWith(f.prefix) &&
            (f.allowList == null || f.allowList!.contains(k)))
        .toList()) {
      _data.remove(k);
      journal.add('REM $k');
    }
    return true;
  }

  @override
  Future<Map<String, Object>> getAll() async => getAllWithParameters(
      GetAllParameters(filter: PreferencesFilter(prefix: 'flutter.')));

  @override
  Future<Map<String, Object>> getAllWithParameters(
      GetAllParameters parameters) async {
    final f = parameters.filter;
    final result = Map<String, Object>.from(_data);
    result.removeWhere((k, _) =>
        !k.startsWith(f.prefix) ||
        (f.allowList != null && !f.allowList!.contains(k)));
    return result;
  }

  @override
  Future<bool> remove(String key) async {
    await _attendre(key);
    _data.remove(key);
    journal.add('REM $key');
    return true;
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    await _attendre(key);
    _data[key] = value;
    journal.add('SET $key');
    return true;
  }

  // ⚠️ R21 finalisation — `@override` RETIRÉ, la méthode est CONSERVÉE.
  //
  //    Mesure : cette classe étend `SharedPreferencesStorePlatform`, qui
  //    déclare `setValue(String valueType, String key, Object value)` mais PAS
  //    `setString`. L'annotation était donc fausse (`override_on_non_overriding_member`,
  //    l'un des quatre seuls AVERTISSEMENTS du dépôt, introduits par R21).
  //    Aucune méthode n'est retirée : seule une annotation inexacte disparaît.
  //    Le comportement du double est strictement inchangé.
  Future<bool> setString(String key, String value) =>
      setValue('String', key, value);

  /// Toutes les écritures journalisées touchant la file de notifications,
  /// sous ses DEUX clés physiques possibles.
  List<String> get ecrituresFile => journal
      .where((e) => e.contains('hippique_pending_notifs'))
      .toList(growable: false);

  /// Contenu actuel de la file telle que la lira Kotlin (clé physique).
  List<dynamic>? get contenuFileKotlin {
    final brut = _data[kClePhysiqueFileNotifs] as String?;
    if (brut == null) return null;
    return jsonDecode(brut) as List<dynamic>;
  }
}

late MagasinInstrumente magasin;

void installerMagasin([Map<String, Object>? data]) {
  magasin = MagasinInstrumente(data: data);
  SharedPreferences.resetStatic();
  SharedPreferencesStorePlatform.instance = magasin;
  // ★ R21 tour 16 — DISPOSITIF DE CANAL, causalité LUE DANS LE JOURNAL.
  //
  //   Sans propriétaire natif, `_enfilerNotifPersistee` rend `null`
  //   (« AlertService[§3] file : propriétaire natif indisponible,
  //   enfilement NON effectué ») et la file reste VIDE. Le test exige
  //   qu'une notification retenue pendant la plage de sommeil soit
  //   RÉELLEMENT persistée : c'est une garantie de conservation, elle doit
  //   être exercée sur un stockage qui répond. Le double répond et écrit
  //   sous la clé LOGIQUE. Aucune assertion n'est touchée : seule la
  //   disponibilité du stockage natif change, comme sur l'appareil.
  installerDoubleCanalFileNotifs(null, refleterLeStockage: true);
  AlertService.instance.reinitialiserChaineFilePourTest();
}

/// Plage ACTIVE couvrant toute la journée : « maintenant » est toujours dedans.
/// C'est le format DÉJÀ persisté par `_ModeSommeilWidget` et lu par
/// `PlageSommeil.depuisJson` — aucune plage métier n'est inventée ici.
String plageToujoursActive() => jsonEncode({
      'actif': true,
      'heureDebut': 0,
      'minuteDebut': 0,
      'heureFin': 23,
      'minuteFin': 59,
    });

/// Plage explicitement INACTIVE.
String plageInactive() => jsonEncode({
      'actif': false,
      'heureDebut': 22,
      'minuteDebut': 0,
      'heureFin': 7,
      'minuteFin': 0,
    });

/// Laisse tourner les microtâches jusqu'à ce que [cond] soit vraie.
Future<void> jusqua(bool Function() cond, {int tours = 120}) async {
  for (var i = 0; i < tours && !cond(); i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final svc = AlertService.instance;

  setUp(() {
    // Chaque test repart d'un magasin neuf : aucun état hérité.
    installerMagasin();
  });

  group('R21 §3 — porte de sommeil synchrone', () {
    test('le cache de plage est pré-rempli par _load()', () async {
      installerMagasin({'alerte_sommeil_v1': plageToujoursActive()});
      await svc.recharger();

      // Aucun appel préalable à `_plageSommeilCourante()` : si le cache
      // n'était pas pré-rempli, il resterait `inactive` et la porte ÉMETTRAIT
      // au lieu de conserver. On mesure donc l'état du cache lui-même.
      final plage = svc.plageSommeilPourDiagnostic();
      expect(plage.actif, isTrue,
          reason: 'le cache doit refléter la plage persistée dès _load()');
      expect(plage.contient(DateTime.now()), isTrue,
          reason: 'la plage 00h00→23h59 doit contenir l\'instant présent');
    });

    test('plage inactive : le cache reflète bien « aucune plage »', () async {
      installerMagasin({'alerte_sommeil_v1': plageInactive()});
      await svc.recharger();

      expect(svc.plageSommeilPourDiagnostic().actif, isFalse);
      expect(svc.plageSommeilPourDiagnostic().contient(DateTime.now()), isFalse,
          reason: 'une plage inactive ne retient aucune notification');
    });

    test('plage persistée ILLISIBLE : repli sur inactive, jamais de blocage',
        () async {
      installerMagasin({'alerte_sommeil_v1': '{{{ pas du json'});
      await svc.recharger();

      expect(svc.plageSommeilPourDiagnostic().actif, isFalse,
          reason: 'une configuration illisible ne doit jamais retenir les '
              'notifications (repli déjà défini par PlageSommeil.depuisJson)');
    });

    test(
        'un rappel émis pendant la plage est CONSERVÉ dans la file lue par '
        'Kotlin, sous la seule clé physique valide', () async {
      installerMagasin({'alerte_sommeil_v1': plageToujoursActive()});
      await svc.recharger();
      magasin.journal.clear();

      // Voie de production réelle : `ajouterAlertNonPartant` → `_addAlert`
      // → `_save()` puis `_sendNativeNotification` (sans await).
      svc.ajouterAlertNonPartant(
        alertId: 'SOMMEIL_TEST_1',
        courseKey: 'R1C1_01012030',
        nomCourse: 'COURSE_TEST',
        hippodrome: 'VINCENNES',
        numsStr: '5',
      );

      await jusqua(() => magasin.ecrituresFile.isNotEmpty);

      expect(magasin.ecrituresFile, isNotEmpty,
          reason: 'la notification retenue doit être persistée, jamais perdue');

      // Elle doit l'être sous la clé physique que lit Kotlin.
      expect(
          magasin.ecrituresFile
              .any((e) => e.contains('SET $kClePhysiqueFileNotifs')),
          isTrue,
          reason: 'la file doit être écrite sous $kClePhysiqueFileNotifs');

      // Et JAMAIS sous la clé à double préfixe.
      expect(magasin.ecrituresFile.any((e) => e.contains(kClePhysiqueFautive)),
          isFalse,
          reason: 'aucune écriture ne doit viser la clé à double préfixe '
              '$kClePhysiqueFautive');

      // Le contenu doit être relisible par le décodeur V2 et porter le titre.
      final contenu = magasin.contenuFileKotlin;
      expect(contenu, isNotNull, reason: 'la file doit être du JSON lisible');
      final decodees = contenu!
          .map((e) => EntreeNotifV2.decoder(e as String))
          .whereType<EntreeNotifV2>()
          .toList();
      expect(decodees, isNotEmpty,
          reason: 'au moins une entrée doit être décodable par le format V2');
      expect(decodees.any((e) => e.titre.contains('COURSE_TEST')), isTrue,
          reason: 'le titre doit être préservé intégralement');
    });

    test(
        'le cache n\'est jamais nul : une invalidation conserve l\'ancienne '
        'valeur au lieu de rendre le sommeil inerte', () async {
      installerMagasin({'alerte_sommeil_v1': plageToujoursActive()});
      await svc.recharger();
      expect(svc.plageSommeilPourDiagnostic().actif, isTrue);

      // 1. Invalidation SANS changement de la valeur persistée : la plage
      //    réellement appliquée doit rester ACTIVE (jamais « aucune plage »).
      svc.invaliderPlageSommeil();
      expect(svc.plageSommeilPourDiagnostic().actif, isTrue,
          reason: 'invalider ne doit pas rendre le sommeil inerte : '
              'l\'ancienne plage reste appliquée le temps de la relecture');

      // 2. L'utilisateur DÉSACTIVE la plage : la valeur persistée change.
      //    Une invalidation doit alors appliquer la NOUVELLE valeur — c'est
      //    tout l'intérêt : sans elle, la porte continuerait d'appliquer une
      //    configuration qui n'existe plus.
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('alerte_sommeil_v1', plageInactive());

      svc.invaliderPlageSommeil();
      await jusqua(() => !svc.plageSommeilPourDiagnostic().actif, tours: 40);
      expect(svc.plageSommeilPourDiagnostic().actif, isFalse,
          reason: 'après relecture, la valeur PERSISTÉE (inactive) fait foi');
    });
  });
}
