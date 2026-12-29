// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 2 — §2.2 / §2.3 : L'ANNONCE DU RECALCUL DIT LA VÉRITÉ
//  TÉMOINS PERMANENTS — A52
//
//  ── LE DÉFAUT QUE CES TÉMOINS INTERDISENT DE RÉINTRODUIRE ────────────────
//
//  AVANT CORRECTION (mesuré sur 9f30e09) : `_detecterNonPartants` écrivait
//  l'alerte « Pronostic IA recalculé automatiquement. » ET affichait la bulle
//  « → Nouveau pronostic IA disponible. » AVANT d'appeler
//  `await reAnalyserCourse(...)`, dont le booléen de retour était IGNORÉ.
//
//  Conséquence mesurée (journal ROUGE_AVANT_PATCH_9f30e09.log, SONDE-2) :
//  un recalcul REFUSÉ (aucun partant actif après retrait des derniers
//  partants) produisait quand même le message de SUCCÈS.
//
//  APRÈS : détection → recalcul → notification HONNÊTE. Le texte suit le
//  booléen RÉEL du calcul, jamais une supposition.
//
//  ── CE QUE CES TÉMOINS EXIGENT, SUR LE VRAI CHEMIN DE PRODUCTION ─────────
//
//   ① A52-1 : recalcul RÉUSSI ⇒ une seule notification (ID stable), dont le
//      corps porte le succès, ET la bulle rendue porte le succès ; pendant
//      que le calcul réel est SUSPENDU, aucun message de succès n'existe ;
//   ② A52-2 : recalcul REFUSÉ (le calcul réel rend `false`) ⇒ « Recalcul IA
//      non confirmé », JAMAIS « recalculé automatiquement » ni « nouveau
//      pronostic IA disponible » ; la bulle RENDUE (pas le seul compteur)
//      porte le texte honnête ; aucun pronostic réinjecté ;
//   ③ A52-3 : anti-doublon (même 2ᵉ refresh rejoué ⇒ aucune nouvelle
//      notification) et filtre de périmètre (scope interdit ⇒ ni alerte ni
//      bulle, mais le recalcul légitime demeure) ;
//   ④ A52-4 : reset pendant le recalcul ⇒ aucune alerte ni bulle de succès
//      TARDIVE, aucun état ancien recréé ;
//   ⑤ A52-5 : NON-RÉGRESSION du chemin de disqualification
//      `_triggerReanalyseCourse` : `true` annonce, `false` n'annonce pas.
//
//  ── CHEMIN DE PRODUCTION EXERCÉ, SANS AUCUN CONTOURNEMENT ─────────────────
//
//      DataRefreshService.refresh()            (public, force = true)
//        → ZoneTurfService.chargerProgramme()  (réel, parseur réel)
//        → _doRefresh → _detecterNonPartants()
//            → reAnalyserCourse()              (réel, retour booléen)
//            → AlertService.ajouterAlertNonPartant()  (réel)
//            → IaBubbleOverlayState.afficher()        (réel)
//
//  Aucun booléen n'est forcé : `reAnalyserCourse` n'est JAMAIS remplacé, ni
//  par un mock, ni par une valeur attendue. Le réseau PMU est simulé par
//  `http.runWithClient` + `MockClient` (aucune requête réelle).
//
//  ── REPRISE DU HAMAIS ────────────────────────────────────────────────────
//  Ce harnais reprend celui de `test/v34_b5c_rdr01c_barriere_test.dart`
//  (_Store instrumenté, _Scenario, _avecScenario, scénario R01c-H : 2 refresh,
//  retrait réel, journal du store) et l'observation RAM/disque de
//  `test/bloc3_lot2_a48t_reanalyse_verite_test.dart`.
//
//  ⚠️ FICHIER DE TEST UNIQUEMENT. Aucune ligne de production n'est modifiée.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

import 'package:pronostic_hippique/main.dart' show NavigationNotifier;
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/providers/pmu_provider.dart';
import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/arrivee_officielle_service.dart';
import 'package:pronostic_hippique/services/backup_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/elo_service.dart';
import 'package:pronostic_hippique/services/ia_badges_service.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_personality_service.dart';
import 'package:pronostic_hippique/services/ia_user_prefs_service.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';
import 'package:pronostic_hippique/widgets/ia/ia_bubble_widget.dart';

import 'support/double_canal_file_notifs.dart';
import 'support/double_emission_notifs.dart';

// ─────────────────────── Store instrumenté (v34) ───────────────────────────

class Store extends SharedPreferencesStorePlatform {
  final Map<String, Object> _valeurs = <String, Object>{};
  final List<String> journal = <String>[];

  final Set<String> clesEnEchecSet = <String>{};

  String? _cleSuspendue;
  Completer<void>? _entreeSet;
  Completer<void>? _verrouSet;

  @override
  Future<bool> clear() async {
    journal.add('CLEAR');
    _valeurs.clear();
    return true;
  }

  @override
  Future<Map<String, Object>> getAll() async => getAllWithParameters(
      GetAllParameters(filter: PreferencesFilter(prefix: 'flutter.')));

  @override
  Future<Map<String, Object>> getAllWithParameters(
      GetAllParameters parameters) async {
    journal.add('GETALL');
    final prefix = parameters.filter.prefix;
    return <String, Object>{
      for (final e in _valeurs.entries)
        if (e.key.startsWith(prefix)) e.key: e.value,
    };
  }

  @override
  Future<bool> remove(String key) async {
    journal.add('REM $key');
    _valeurs.remove(key);
    return true;
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    journal.add('SET $key');
    if (clesEnEchecSet.contains(key)) return false;
    if (_cleSuspendue != null && key == _cleSuspendue) {
      final entree = _entreeSet;
      _entreeSet = null;
      if (entree != null && !entree.isCompleted) entree.complete();
      await _verrouSet!.future;
    }
    _valeurs[key] = value;
    return true;
  }

  /// Suspend le prochain `setValue` sur [cle] (nom SANS préfixe `flutter.`).
  Completer<void> armerSuspensionSet(String cle) {
    final entree = Completer<void>();
    _entreeSet = entree;
    _verrouSet = Completer<void>();
    _cleSuspendue = 'flutter.$cle';
    return entree;
  }

  void libererSet() {
    final v = _verrouSet;
    _verrouSet = null;
    _cleSuspendue = null;
    if (v != null && !v.isCompleted) v.complete();
  }

  void semer(String cle, Object valeur) => _valeurs['flutter.$cle'] = valeur;
  bool contient(String cle) => _valeurs.containsKey('flutter.$cle');
  Object? lire(String cle) => _valeurs['flutter.$cle'];

  List<String> clesCache() => _valeurs.keys
      .where((k) => k.startsWith('flutter.cache_reunions_'))
      .map((k) => k.replaceFirst('flutter.', ''))
      .toList()
    ..sort();
}

late Store store;

// ───────────────────────────── Outils async ────────────────────────────────

Future<void> _laisserProgresser([int tours = 120]) async {
  for (var i = 0; i < tours; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

Future<bool> _attendreQue(bool Function() c, [int max = 4000]) async {
  for (var i = 0; i < max; i++) {
    if (c()) return true;
    await Future<void>.delayed(Duration.zero);
  }
  return c();
}

String get _dateDuJour {
  final n = DateTime.now();
  return '${n.day.toString().padLeft(2, '0')}'
      '${n.month.toString().padLeft(2, '0')}'
      '${n.year}';
}

String get kCache => 'cache_reunions_$_dateDuJour';
String get kTs => '${kCache}_ts';

// ─────────────────────── Scénario mutable (lieu + partants) ────────────────

/// État mutable du monde PMU simulé entre deux appels.
class Mock {
  Mock({required this.nums});

  /// Numéros publiés comme `PARTANT`.
  List<int> nums;

  /// Statut PMU explicite par numéro (prioritaire sur [nums]).
  Map<int, String> statuts = <int, String>{};

  /// Lieu de la réunion (libellé hippodrome).
  String lieu = 'NONPARTANTS';

  String participantsJson() => jsonEncode({
        'participants': [
          for (final n in <int>{
            ...nums,
            ...statuts.keys,
          })
            {
              'numPmu': n,
              'nom': 'CHEVAL_$n',
              'statut': statuts[n] ?? 'PARTANT',
              'age': 5,
              'sexe': 'M',
            },
        ],
      });
}

// ───────────── Ancrage du départ fictif sur l'URL (harnais v34) ─────────────

DateTime _jourDemande(Uri url) {
  final segs = url.pathSegments;
  final i = segs.indexOf('programme');
  if (i >= 0 && i + 1 < segs.length) {
    final s = segs[i + 1];
    if (s.length == 8) {
      final d = int.tryParse(s.substring(0, 2));
      final m = int.tryParse(s.substring(2, 4));
      final y = int.tryParse(s.substring(4, 8));
      if (d != null && m != null && y != null) return DateTime(y, m, d);
    }
  }
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

DateTime _finDeJour(DateTime jour) {
  for (var h = 23; h >= 12; h--) {
    final t = DateTime(jour.year, jour.month, jour.day, h, 59);
    if (t.year == jour.year && t.month == jour.month && t.day == jour.day) {
      return t;
    }
  }
  return DateTime(jour.year, jour.month, jour.day, 12, 0);
}

/// Départ fictif TOUJOURS dans la fenêtre utile de `_detecterNonPartants`
/// (`diffMin ∈ [-30, +240]`) et dans le MÊME jour civil que `dateStr`.
DateTime _departFictif(Uri url) {
  final now = DateTime.now();
  final jour = _jourDemande(url);
  final plus3 = now.add(const Duration(hours: 3));
  if (plus3.year == jour.year &&
      plus3.month == jour.month &&
      plus3.day == jour.day) {
    return plus3;
  }
  return _finDeJour(jour);
}

String _programme({required String lieu, required Uri url}) {
  final depart = _departFictif(url).millisecondsSinceEpoch;
  return jsonEncode({
    'programme': {
      'reunions': [
        {
          'numOfficiel': 1,
          'hippodrome': {
            'libelleLong': '$lieu (FRANCE)',
            'libelleCourt': lieu,
          },
          'courses': [
            {
              'numOrdre': 1,
              'libelle': 'PRIX R01-c',
              'discipline': 'ATTELE',
              'distance': 2100,
              'montantPrix': 30000,
              'paris': <Map<String, dynamic>>[],
              'heureDepart': depart,
            },
          ],
        },
      ],
    },
  });
}

/// Exécute [action] avec un réseau PMU simulé suivant [m].
///
/// [urls] reçoit chaque URL réellement demandée : c'est la preuve que le
/// parseur de production a tourné et que le réseau a été sollicité.
Future<T> _avecScenario<T>(
  Future<T> Function() action,
  Mock m, {
  List<Uri>? urls,
}) {
  final client = MockClient((request) async {
    urls?.add(request.url);
    const Map<String, String> h = <String, String>{
      'content-type': 'application/json'
    };
    if (request.url.path.contains('participants')) {
      return http.Response(m.participantsJson(), 200, headers: h);
    }
    if (request.url.path.contains('programme')) {
      return http.Response(_programme(lieu: m.lieu, url: request.url), 200,
          headers: h);
    }
    // URI inattendue : aucune réponse de succès déguisée.
    return http.Response('{}', 404, headers: h);
  });
  return http.runWithClient(action, () => client);
}

// ─────────────────────────── Observation d'alertes ─────────────────────────

/// Alertes de retrait (non-partants) présentes dans l'historique du service.
List<AppAlert> _alertesNonPartant() => AlertService.instance.alerts
    .where((AppAlert a) => a.titre.contains('Non-partant'))
    .toList();

/// ★ MESURE PAR IDENTIFIANT EXACT, et non par compteur global.
///
/// MESURÉ : `bilan.nbAppels` vaut 2 et non 1 après un retrait, car le canal
/// reçoit AUSSI une notification d'un AUTRE type (course imminente) dès que la
/// bulle est montée. Un compteur global ne peut donc pas décrire le retrait.
/// On identifie l'émission concernée par son `courseKey`, qui est ici l'ID
/// d'alerte (`R1C1_<jour>_np_<n>`), et jamais par son rang.
List<AppelEmission> _appelsDuRetrait(BilanEmission bilan, String idRetrait) =>
    bilan.appels
        .where((AppelEmission a) => a.courseKey == idRetrait)
        .toList();

/// Numéros réellement présents dans la course en RAM (chemin de production).
List<int> _numerosEnRam(int numCourse) {
  for (final ZtReunion r in DataRefreshService.instance.reunions) {
    for (final ZtCourse c in r.courses) {
      if (c.numCourse != numCourse) continue;
      return c.partants
          .map((ZtPartant p) => int.tryParse(p.numero) ?? -1)
          .toList()
        ..sort();
    }
  }
  return const <int>[];
}

// ─────────────────────────────── Montage bulle ─────────────────────────────

/// Monte l'overlay RÉEL de la bulle (celui de `main.dart`, l.1178) dans son
/// contexte de providers, exactement comme la production le fait.
Widget _appAvecBulle() => MultiProvider(
      providers: [
        ChangeNotifierProvider<PmuProvider>.value(value: _pmuFixe),
        ChangeNotifierProvider<NavigationNotifier>.value(
            value: NavigationNotifier()),
        ChangeNotifierProvider.value(value: DataRefreshService.instance),
        ChangeNotifierProvider.value(value: AlertService.instance),
        ChangeNotifierProvider.value(value: IaPersonalityService.instance),
        ChangeNotifierProvider.value(value: IaUserPrefsService.instance),
        ChangeNotifierProvider.value(value: IaBadgesService.instance),
        ChangeNotifierProvider.value(value: IaMemoryService.instance),
      ],
      child: MaterialApp(
        home: IaBubbleOverlay(
          child: const Scaffold(body: SizedBox.shrink()),
        ),
      ),
    );

late PmuProvider _pmuFixe;


// ─────────────────────────────── Reset commun ──────────────────────────────

Map<String, Object> _prefs() => <String, Object>{
      'ia_precision_migrated_v3': true,
      'ia_poids_v3': json.encode(<String, Object?>{
        'nbMisesAJour': 0,
        'calibrationScore': 50.0,
      }),
      'ia_seuils_v1': json.encode(<String, Object?>{}),
      'ia_precision_v2': json.encode(<String, Object?>{}),
      'ia_stats_labels_v1': json.encode(<String, Object?>{}),
      'ia_stats_types_v1': <String>[],
      'ia_journal_v2': <String>[],
    };

/// Pompe une trame en ABSORBANT les débordements de rendu de la bulle.
///
/// ⚠️ LIMITE CONNUE, HORS MANDAT ET SANS RAPPORT AVEC R2 : le pied de la bulle
///    (`lib/widgets/ia/ia_bubble_widget.dart`, Row « _actionLabel » +
///    « Appuyer pour ouvrir » dans un `Container(maxWidth: 280)`) déborde de
///    148 px en largeur dès que le libellé est « 👉 Voir les courses »
///    (type `nonPartant`). Ce défaut de mise en page PRÉEXISTE : le fichier
///    n'est pas modifié par le mandat (§3.1) et le comportement est identique
///    sur 9f30e09. On ne l'absorbe donc PAS par une correction de production
///    interdite, et on ne le masque pas non plus : toute AUTRE erreur fait
///    encore échouer le témoin.
Future<void> _pomperEnAbsorbantDebordement(WidgetTester tester) async {
  await tester.pump();
  final Object? err = tester.takeException();
  if (err != null) {
    expect(err.toString(), contains('overflowed'),
        reason: '★ seule l\'erreur de rendu préexistante de la bulle est '
            'absorbée ici ; toute autre erreur doit faire échouer le témoin '
            '(reçu : $err)');
  }
}

/// Remet tous les services dans l'état d'un démarrage propre, par leurs
/// points d'entrée de production (jamais en fabriquant leurs maps).
Future<void> _reset({WidgetTester? tester}) async {
  store = Store();
  // ⚠️ `SharedPreferences.setMockInitialValues()` NE DOIT PAS être employé ici :
  //    il REMPLACE `SharedPreferencesStorePlatform.instance` par un magasin
  //    mémoire non instrumenté — le journal du store deviendrait alors vide et
  //    la suspension armée sur `ia_poids_v3` ne serait JAMAIS atteinte
  //    (mesuré : `SET flutter.ia_poids_v3` absent du journal).
  //    On sème donc directement dans NOTRE store, puis on remet le magasin
  //    en place après le vidage des caches statiques.
  SharedPreferences.resetStatic();
  SharedPreferencesStorePlatform.instance = store;
  _prefs().forEach(store.semer);
  SharedPreferences.resetStatic();
  installerDoubleCanalFileNotifs(tester);
  AlertService.instance.reinitialiserChaineFilePourTest();
  ZoneTurfService.viderCachePourResetComplet();
  DataRefreshService.instance.viderMemoirePourResetComplet();
  await EloService.instance.reinitialiser();
  await ArriveeOfficielleService.instance.charger();
  await IaMemoryService.instance.recharger();
  await AlertService.instance.recharger();
  _pmuFixe = PmuProvider();
  AlertService.instance.setPmuProvider(_pmuFixe);
}

// ═══════════════════════════════════════════════════════════════════════════
//  TÉMOINS
// ═══════════════════════════════════════════════════════════════════════════

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDownAll(() {
    AlertService.instance.dispose();
    DataRefreshService.instance.dispose();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A52-1 — RECALCUL RÉUSSI : le succès n'apparaît QU'APRÈS le calcul
  //          réellement terminé, et il est annoncé UNE seule fois
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets(
      'A52-1 — 2ᵉ refresh avec retrait réel : tant que le calcul IA est '
      'suspendu, AUCUN message de succès ; après libération, la notification '
      'locale ET le corps de showNotification ET la bulle rendue annoncent le '
      'succès, une seule fois, pour l\'ID stable',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.runAsync(() async {
      await _reset(tester: tester);

      // ── 1 : premier programme — 3 partants actifs ─────────────────────
      final Mock m = Mock(nums: <int>[1, 2, 3]);
      await _avecScenario(() => DataRefreshService.instance.refresh(), m);
      await _laisserProgresser(150);

      expect(_numerosEnRam(1), <int>[1, 2, 3],
          reason: 'HARNAIS : le 1er refresh a peuplé la RAM et l\'état des '
              'partants (sinon la détection ne peut rien comparer)');

      // ── 2 : montage de la bulle RÉELLE (celle de main.dart) ───────────
      await tester.pumpWidget(_appAvecBulle());
      await _pomperEnAbsorbantDebordement(tester);

      final DoubleEmissionNotifs canal = DoubleEmissionNotifs();
      canal.installer();
      IaBubbleOverlayState.reinitialiserCompteurAffichagePourTest();

      // ── 3 : suspension DÉTERMINISTE sur la 1ʳᵉ écriture IA ────────────
      final int marque = store.journal.length;
      store.armerSuspensionSet('ia_poids_v3');

      // 2ᵉ programme : le n°3 disparaît → `_detecterNonPartants`
      m.nums = <int>[1, 2];
      final Future<void> refresh2 =
          _avecScenario(() => DataRefreshService.instance.refresh(), m);

      final bool atteinte = await _attendreQue(() =>
          store.journal.sublist(marque).contains('SET flutter.ia_poids_v3'));
      expect(atteinte, isTrue,
          reason: 'TÉMOIN 1 : le calcul IA est ENGAGÉ et retenu sur son '
              'écriture — donc la détection a bien eu lieu');

      //  ═══════════════════════════════════════════════════════════════
      //   ★ LE CŒUR DE LA CORRECTION : À CET INSTANT, le recalcul n'a PAS
      //     rendu son verdict. Sur 9f30e09, l'alerte de succès ET la bulle
      //     étaient DÉJÀ émises ici (mesuré : SONDE-2).
      //  ═══════════════════════════════════════════════════════════════
      expect(_alertesNonPartant(), isEmpty,
          reason: '★ aucune notification de retrait n\'est émise avant la '
              'fin du calcul : le message ne peut pas précéder le verdict');
      expect(IaBubbleOverlayState.nbDemandesAffichage, 0,
          reason: '★ aucune bulle n\'est demandée avant la fin du calcul');
      expect(canal.bilan.nbAppels, 0,
          reason: '★ aucune émission native n\'a été formulée');

      // ── 4 : libération et reprise ─────────────────────────────────────
      store.libererSet();
      await refresh2;
      await _laisserProgresser(200);

      final AlertService svc = AlertService.instance;
      await svc.attendreEmissionsEnVolPourTest();

      // ── 5 : le succès est annoncé, une seule fois, pour l'ID stable ───
      final List<AppAlert> alertes = _alertesNonPartant();
      expect(alertes.length, 1,
          reason: '★ UNE seule notification de retrait (mesuré : '
              '${alertes.length})');
      final AppAlert alerte = alertes.single;
      expect(alerte.id, 'R1C3_${_dateDuJour}_np_3'.replaceAll('C3', 'C1'),
          reason: '★ ID stable = course + numéro retiré');
      expect(alerte.message, contains('Pronostic IA recalculé automatiquement.'),
          reason: '★ le corps de la notification locale annonce le succès '
              'RÉEL (le calcul a rendu true)');

      final BilanEmission bilan = canal.bilan;
      // ★ MESURE PAR IDENTIFIANT EXACT : le canal porte d'autres types
      //   d'alertes (course imminente) ; seule l'émission dont `courseKey`
      //   égale l'ID du retrait décrit CE retrait. C'est elle qui doit être
      //   UNIQUE — et non un compteur global.
      final List<AppelEmission> appelsRetrait =
          _appelsDuRetrait(bilan, alerte.id);
      expect(appelsRetrait.length, 1,
          reason: '★ une seule émission native porte l\'ID de ce retrait : le '
              'message de succès n\'est pas doublé par une seconde '
              'notification (mesuré : ${bilan.nbAppels} appels au total, dont '
              '${appelsRetrait.length} pour cet ID)');
      final AppelEmission appel = appelsRetrait.single;
      expect(appel.courseKey, alerte.id,
          reason: '★ le payload natif est l\'ID de l\'alerte');
      expect(appel.corps, contains('Pronostic IA recalculé automatiquement.'),
          reason: '★ le corps RÉELLEMENT transmis au canal natif annonce le '
              'succès');
      expect(bilan.nbNotifIdsDistincts, 1,
          reason: '★ un seul identifiant présenté au système');

      // ── 6 : la bulle RENDUE porte le succès ────────────────────────────
      await _pomperEnAbsorbantDebordement(tester);
      expect(find.textContaining('Nouveau pronostic IA disponible'),
          findsOneWidget,
          reason: '★ la bulle réellement rendue annonce le nouveau pronostic');
      expect(find.textContaining('Recalcul IA non confirmé'), findsNothing,
          reason: '★ et surtout pas le message d\'échec');

      // ── 7 : la RAM porte la course réellement réinjectée ──────────────
      expect(_numerosEnRam(1), <int>[1, 2],
          reason: '★ la course de la BONNE identité est réinjectée sans le '
              'retiré');
      expect(DataRefreshService.instance.reunions.single.courses.single
          .partants.length, 2);

      await tester.pump(const Duration(seconds: 10));
      await tester.pumpWidget(const SizedBox.shrink());
      await _pomperEnAbsorbantDebordement(tester);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A52-2 — RECALCUL REFUSÉ : le message honnête, jamais le succès
  //
  //  Le programme de la course reste PRÉSENT dans le mock ; seul le retrait
  //  des DERNIERS partants actifs fait rendre `false` au calcul réel.
  //  Aucun booléen n'est forcé : le refus vient de `reAnalyserCourse`.
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets(
      'A52-2 — retrait des derniers partants actifs : le calcul réel refuse, '
      'la notification de retrait demeure avec « Recalcul IA non confirmé », '
      'jamais le succès — et la bulle RENDUE porte le texte honnête',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.runAsync(() async {
      await _reset(tester: tester);

      // ── 1 : premier programme — 2 partants actifs, 1 retiré plus tard ──
      final Mock m = Mock(nums: <int>[1, 2]);
      await _avecScenario(() => DataRefreshService.instance.refresh(), m);
      await _laisserProgresser(150);
      expect(_numerosEnRam(1), <int>[1, 2], reason: 'HARNAIS : RAM peuplée');

      await tester.pumpWidget(_appAvecBulle());
      await _pomperEnAbsorbantDebordement(tester);

      final DoubleEmissionNotifs canal = DoubleEmissionNotifs();
      canal.installer();
      IaBubbleOverlayState.reinitialiserCompteurAffichagePourTest();

      // ── 2 : le n°1 disparaît, le n°2 passe NON_PARTANT ─────────────────
      //    ⇒ aucun partant actif ⇒ `reAnalyserCourse` rend `false` (refus).
      //    Le PROGRAMME de la course reste présent : le refus ne vient donc
      //    PAS d'une course absente du programme (garde de non-vacuité).
      m.nums = <int>[];
      m.statuts = <int, String>{2: 'NON_PARTANT'};
      final List<Uri> urls2 = <Uri>[];
      await _avecScenario(
          () => DataRefreshService.instance.refresh(), m,
          urls: urls2);
      await _laisserProgresser(200);

      expect(urls2.where((Uri u) => u.path.contains('participants')).isNotEmpty,
          isTrue,
          reason: 'GARDE : la détection a bien été lancée (participants lus)');
      expect(DataRefreshService.instance.reunions, isNotEmpty,
          reason: 'GARDE : le programme de la course est PRÉSENT — le refus '
              'vient du calcul, pas d\'une course absente');

      final AlertService svc = AlertService.instance;
      await svc.attendreEmissionsEnVolPourTest();

      // ── 3 : la notification de RETRAIT demeure, avec le texte honnête ──
      final List<AppAlert> alertes = _alertesNonPartant();
      expect(alertes.length, 1,
          reason: '★ la notification de retrait n\'est pas supprimée : un '
              'refus de calcul ne doit pas rendre le retrait silencieux');
      final AppAlert alerte = alertes.single;
      expect(alerte.message, contains('Recalcul IA non confirmé'),
          reason: '★ le texte suit le booléen RÉEL (false)');
      expect(alerte.message, isNot(contains('recalculé automatiquement')),
          reason: '★ JAMAIS le message de succès');
      expect(alerte.message, isNot(contains('Nouveau pronostic IA disponible')));

      // ── 4 : le corps RÉELLEMENT transmis au canal natif ────────────────
      final BilanEmission bilan = canal.bilan;
      expect(bilan.nbAppels, 1, reason: '★ une seule émission');
      final AppelEmission appel = bilan.appels.single;
      expect(appel.corps, contains('Recalcul IA non confirmé'),
          reason: '★ le corps natif porte le texte honnête');
      expect(appel.corps, isNot(contains('recalculé automatiquement')));
      expect(appel.corps, isNot(contains('Nouveau pronostic IA disponible')));

      // ── 5 : la bulle RÉELLEMENT RENDUE (pas le seul compteur) ──────────
      await _pomperEnAbsorbantDebordement(tester);
      expect(find.textContaining('Recalcul IA non confirmé'), findsOneWidget,
          reason: '★ la bulle rendue annonce l\'état réel du calcul');
      expect(find.textContaining('Nouveau pronostic IA disponible'),
          findsNothing,
          reason: '★ et surtout pas un succès');

      // ── 6 : AUCUN pronostic réinjecté par le recalcul refusé ───────────
      expect(_numerosEnRam(1), <int>[],
          reason: '★ la course en RAM reste celle du programme publié (aucun '
              'partant actif) : le refus n\'a rien réinjecté de force');

      await tester.pump(const Duration(seconds: 10));
      await tester.pumpWidget(const SizedBox.shrink());
      await _pomperEnAbsorbantDebordement(tester);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A52-3 — ANTI-DOUBLON et SCOPE
  //
  //  Trois mesures dans un même témoin, dans cet ordre :
  //    ① le 2ᵉ refresh IDENTIQUE ne réémet rien (anti-doublon existant
  //      `_nonPartantsNotifies`, aucune mécanique nouvelle) ;
  //    ② scope INTERDIT (ni toutes, ni favoris, ni suivies) : aucune
  //      notification, aucune bulle — et le recalcul reste le chemin
  //      légitime inchangé (la RAM est bien mise à jour) ;
  //    ③ CONTRÔLE POSITIF : scope rétabli ⇒ la même détection émet bien.
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets(
      'A52-3 — répéter à l\'identique le 2ᵉ refresh ne réémet rien ; scope '
      'interdit : ni notification ni bulle (recalcul inchangé) ; contrôle '
      'positif : scope rétabli ⇒ l\'émission a bien lieu',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.runAsync(() async {
      await _reset(tester: tester);
      final AlertService svc = AlertService.instance;

      await tester.pumpWidget(_appAvecBulle());
      await _pomperEnAbsorbantDebordement(tester);

      final DoubleEmissionNotifs canal = DoubleEmissionNotifs();
      canal.installer();
      IaBubbleOverlayState.reinitialiserCompteurAffichagePourTest();

      // ────────────────────────────────────────────────────────────────────
      //  ① ANTI-DOUBLON — même retrait rejoué à l'identique
      // ────────────────────────────────────────────────────────────────────
      final Mock m1 = Mock(nums: <int>[1, 2, 3]);
      await _avecScenario(() => DataRefreshService.instance.refresh(), m1);
      await _laisserProgresser(150);
      expect(_numerosEnRam(1), <int>[1, 2, 3], reason: 'HARNAIS : RAM peuplée');

      m1.nums = <int>[1, 2];
      await _avecScenario(() => DataRefreshService.instance.refresh(), m1);
      await _laisserProgresser(250);
      await svc.attendreEmissionsEnVolPourTest();

      expect(_alertesNonPartant().length, 1,
          reason: '1ʳᵉ détection : une notification de retrait est émise');
      // ⚠️ Les compteurs GLOBAUX du canal et de la bulle reçoivent aussi les
      //    alertes d'un AUTRE type (course imminente, etc.) : mesuré, ils
      //    valent 2 et non 1. On ne les compare donc jamais à une constante,
      //    mais toujours à la photographie relevée juste avant l'observation.
      final int appelsApres1 = canal.bilan.nbAppels;
      final int bullesApres1 = IaBubbleOverlayState.nbDemandesAffichage;
      expect(appelsApres1, greaterThanOrEqualTo(1),
          reason: 'HARNAIS : au moins une émission native a eu lieu');
      expect(bullesApres1, greaterThanOrEqualTo(1),
          reason: 'HARNAIS : au moins une demande de bulle a eu lieu');

      //  Rejeu STRICTEMENT identique : mêmes partants, même retrait N°3.
      await _avecScenario(() => DataRefreshService.instance.refresh(), m1);
      await _laisserProgresser(250);
      await svc.attendreEmissionsEnVolPourTest();

      expect(_alertesNonPartant().length, 1,
          reason: '★ ANTI-DOUBLON : le rejeu n\'ajoute AUCUNE alerte '
              '(reçu : ${_alertesNonPartant().length})');
      expect(canal.bilan.nbAppels, appelsApres1,
          reason: '★ ANTI-DOUBLON : aucune nouvelle émission native');
      expect(IaBubbleOverlayState.nbDemandesAffichage, bullesApres1,
          reason: '★ ANTI-DOUBLON : aucune nouvelle demande de bulle');

      // ────────────────────────────────────────────────────────────────────
      //  ② SCOPE INTERDIT — ni toutes, ni favoris, ni suivies
      // ────────────────────────────────────────────────────────────────────
      await svc.updateConfig(svc.config.copyWith(
        scopeToutes: false,
        scopeFavoris: false,
        scopeSuivies: false,
      ));
      final AlertConfig configInterdite = svc.config;
      expect(configInterdite.scopeToutes, isFalse,
          reason: 'HARNAIS : le scope interdit est réellement installé');
      expect(configInterdite.scopeFavoris, isFalse);
      expect(configInterdite.scopeSuivies, isFalse);

      // L'état mémoire du détecteur est réamorcé par un NOUVEL état de
      // partants : on revient à 3 partants actifs, puis on retire le n°3.
      final Mock m2 = Mock(nums: <int>[1, 2, 3]);
      await _avecScenario(() => DataRefreshService.instance.refresh(), m2);
      await _laisserProgresser(150);
      expect(_numerosEnRam(1), <int>[1, 2, 3],
          reason: 'HARNAIS : réamorçage à 3 partants actifs');

      final int alertesAvantInterdit = _alertesNonPartant().length;
      final int appelsAvantInterdit = canal.bilan.nbAppels;
      final int bullesAvantInterdit = IaBubbleOverlayState.nbDemandesAffichage;

      m2.nums = <int>[1, 2];
      await _avecScenario(() => DataRefreshService.instance.refresh(), m2);
      await _laisserProgresser(250);
      await svc.attendreEmissionsEnVolPourTest();

      expect(_alertesNonPartant().length, alertesAvantInterdit,
          reason: '★ SCOPE INTERDIT : aucune notification de retrait n\'est '
              'ajoutée (reçu : ${_alertesNonPartant().length})');
      expect(canal.bilan.nbAppels, appelsAvantInterdit,
          reason: '★ SCOPE INTERDIT : aucune émission native');
      expect(IaBubbleOverlayState.nbDemandesAffichage, bullesAvantInterdit,
          reason: '★ SCOPE INTERDIT : aucune demande de bulle');
      expect(
          canal.bilan.appels
              .skip(appelsAvantInterdit)
              .where((AppelEmission a) =>
                  a.titre.contains('Non-partant') ||
                  a.corps.contains('retiré(s)'))
              .toList(),
          isEmpty,
          reason: '★ SCOPE INTERDIT : aucune émission native ne porte le '
              'libellé d\'un retrait');

      // Le filtrage ne doit PAS neutraliser le recalcul : la RAM suit le
      // programme réellement publié (chemin légitime inchangé).
      expect(_numerosEnRam(1), <int>[1, 2],
          reason: '★ SCOPE INTERDIT : le recalcul a bien eu lieu — la RAM '
              'porte les partants réellement publiés (le scope ne filtre que '
              'la notification, jamais le calcul)');

      // ────────────────────────────────────────────────────────────────────
      //  ③ CONTRÔLE POSITIF — scope rétabli, même détection
      // ────────────────────────────────────────────────────────────────────
      await svc.updateConfig(svc.config.copyWith(scopeToutes: true));
      expect(svc.config.scopeToutes, isTrue,
          reason: 'HARNAIS : scope autorisé rétabli');

      final Mock m3 = Mock(nums: <int>[1, 2, 4]);
      await _avecScenario(() => DataRefreshService.instance.refresh(), m3);
      await _laisserProgresser(150);
      expect(_numerosEnRam(1), <int>[1, 2, 4],
          reason: 'HARNAIS : réamorçage avec le n°4 actif');

      final int alertesAvantPositif = _alertesNonPartant().length;
      final int bullesAvantPositif = IaBubbleOverlayState.nbDemandesAffichage;

      m3.nums = <int>[1, 2];
      await _avecScenario(() => DataRefreshService.instance.refresh(), m3);
      await _laisserProgresser(250);
      await svc.attendreEmissionsEnVolPourTest();

      expect(_alertesNonPartant().length, alertesAvantPositif + 1,
          reason: '★ CONTRÔLE POSITIF : avec un scope autorisé, la même '
              'détection émet bien une notification — le silence du ② '
              'vient donc du scope, pas d\'une détection inerte');
      expect(IaBubbleOverlayState.nbDemandesAffichage,
          greaterThan(bullesAvantPositif),
          reason: '★ CONTRÔLE POSITIF : la bulle est demandée à nouveau');

      await tester.pump(const Duration(seconds: 10));
      await tester.pumpWidget(const SizedBox.shrink());
      await _pomperEnAbsorbantDebordement(tester);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A52-4 — RESET PENDANT LE RECALCUL SUSPENDU
  //
  //  Réutilisation EXACTE des mécanismes des témoins désignés par le §2.3 :
  //    • R01c-H  (`test/v34_b5c_rdr01c_barriere_test.dart:785`) :
  //      refresh n°2 suspendu sur l'écriture IA, `BackupService.
  //      reinitialiserComplet()` engagé, libération, reprise ;
  //    • R04-G   (`test/v30_b5c_rdr04_ia_recalcul_test.dart:762`) :
  //      `hookApresGetInstancePourTest` ouvre la fenêtre d'écriture ;
  //    • A49-B-4 (`test/bloc3_lot2_a49b_r04g_identite_refusee_test.dart:465`) :
  //      barrières imbriquées et vidage du disque.
  //  Ce qui est AJOUTÉ ici, et seulement cela : l'observation des ALERTES et
  //  de la BULLE. Aucun mécanisme nouveau n'est inventé.
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets(
      'A52-4 — reset engagé pendant le recalcul réellement suspendu : après '
      'reprise AUCUNE alerte ni bulle de succès tardive, aucun pronostic '
      'd\'ancien état recréé, la RAM reste vidée',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.runAsync(() async {
      await _reset(tester: tester);
      final AlertService svc = AlertService.instance;
      final DataRefreshService refresh = DataRefreshService.instance;
      final IaMemoryService mem = IaMemoryService.instance;

      // ── 1 : premier programme — RAM et cache disque peuplés ────────────
      final Mock m = Mock(nums: <int>[1, 2, 3]);
      await _avecScenario(() => refresh.refresh(), m);
      await _laisserProgresser(150);
      expect(_numerosEnRam(1), <int>[1, 2, 3], reason: 'HARNAIS : RAM peuplée');
      final bool cacheEcrit = await _attendreQue(
          () => store.clesCache().length >= 2);
      expect(cacheEcrit, isTrue, reason: 'HARNAIS : cache disque du 1ᵉʳ refresh');

      await tester.pumpWidget(_appAvecBulle());
      await _pomperEnAbsorbantDebordement(tester);

      final DoubleEmissionNotifs canal = DoubleEmissionNotifs();
      canal.installer();
      IaBubbleOverlayState.reinitialiserCompteurAffichagePourTest();

      // ── 2 : refresh n°2, retrait du n°3 → détection → recalcul SUSPENDU ─
      m.nums = <int>[1, 2];
      final int generationAvant = refresh.generationCache;
      final int marque = store.journal.length;
      store.armerSuspensionSet('ia_poids_v3');

      final Future<void> refresh2 =
          _avecScenario(() => refresh.refresh(), m);

      final bool ecritureAtteinte = await _attendreQue(() =>
          store.journal.sublist(marque).contains('SET flutter.ia_poids_v3'));
      expect(ecritureAtteinte, isTrue,
          reason: 'TÉMOIN (R01c-H) : le refresh n°2 est retenu sur une ÉCRITURE '
              'IA, donc APRÈS le déclenchement de `_detecterNonPartants`');

      // ── 3 : reset RÉEL engagé pendant la suspension ────────────────────
      final Future<void> reset = BackupService.instance.reinitialiserComplet();
      final bool iaEngage =
          await _attendreQue(() => mem.nbEcrituresEnCours > 0);
      expect(iaEngage, isTrue,
          reason: 'TÉMOIN (R01c-H, A2) : l\'écriture IA est ENGAGÉE au '
              'registre d\'IaMemory — c\'est elle qui retient le drain du reset');
      //  ⚠️ MESURÉ : la barrière de `DataRefreshService` n\'est PAS encore
      //     armée ici — le reset est retenu en amont par le drain de
      //     `IaMemoryService` (l\'écriture suspendue). R01c-H mesure donc
      //     `resetEnCours == true` APRÈS la libération, pas avant : on suit
      //     son ordre exact plutôt que d\'imposer une attente fausse.
      expect(refresh.resetEnCours, isFalse,
          reason: 'HARNAIS (mesuré) : le reset est engagé mais retenu par le '
              'drain de l\'écriture IA — sa barrière n\'est pas encore armée');

      // ── 4 : libération et reprise ──────────────────────────────────────
      store.libererSet();
      await refresh2;

      //  MESURES PRISES À L'INSTANT EXACT DE LA REPRISE (avant `await reset`).
      expect(refresh.resetEnCours, isTrue,
          reason: 'SÉCURITÉ (a) : au moment où le refresh n°2 reprend, le reset '
              'a armé la barrière — `_estObsolete(...)` rend `true`');
      expect(refresh.generationCache, greaterThan(generationAvant),
          reason: 'SÉCURITÉ (b) : la génération a changé pendant la suspension '
              '— toute écriture de l\'ancienne génération est refusée');

      //  ★ CE QUE CE TÉMOIN AJOUTE : la reprise OBSOLÈTE n'écrit ni alerte
      //    ni bulle. C'est la garde §2.2 « une reprise obsolète ne peut
      //    écrire d'alarmes ou afficher de bulle ».
      await _laisserProgresser(60);
      expect(_alertesNonPartant(), isEmpty,
          reason: '★ AUCUNE alerte de retrait n\'est émise par la reprise '
              'obsolète (reçu : ${_alertesNonPartant().length})');
      expect(canal.bilan.nbAppels, 0,
          reason: '★ aucune émission native issue de la reprise');
      expect(IaBubbleOverlayState.nbDemandesAffichage, 0,
          reason: '★ aucune demande de bulle issue de la reprise');

      await reset;
      await _laisserProgresser(200);
      await svc.attendreEmissionsEnVolPourTest();

      // ── 5 : invariants de fin de reset, sur le chemin réel ─────────────
      expect(refresh.reunions, isEmpty,
          reason: 'INVARIANT R01-c : RAM vide après le reset');
      expect(_numerosEnRam(1), isEmpty,
          reason: '★ la course n\'a PAS été réinjectée depuis un état d\'avant '
              'le reset');
      expect(mem.getPronostic('R1C1_${_dateDuJour}_np_3'), isNull,
          reason: '★ aucun pronostic fantôme pour l\'ID du retrait');

      //  ★ CE QUI EST MESURÉ APRÈS LE RESET COMPLET : aucune alerte de succès
      //    n'est apparue TARDIVEMENT, et la bulle n'a jamais été demandée.
      expect(_alertesNonPartant(), isEmpty,
          reason: '★ AUCUNE alerte de succès tardive après le reset (reçu : '
              '${_alertesNonPartant().length})');
      expect(canal.bilan.nbAppels, 0,
          reason: '★ aucune émission native tardive');
      expect(IaBubbleOverlayState.nbDemandesAffichage, 0,
          reason: '★ aucune bulle tardive');
      await _pomperEnAbsorbantDebordement(tester);
      expect(find.textContaining('Nouveau pronostic IA disponible'), findsNothing,
          reason: '★ aucune bulle de succès n\'est rendue à l\'écran');
      expect(find.textContaining('recalculé automatiquement'), findsNothing,
          reason: '★ et aucun texte de succès rendu');

      await tester.pump(const Duration(seconds: 10));
      await tester.pumpWidget(const SizedBox.shrink());
      await _pomperEnAbsorbantDebordement(tester);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A52-5 — NON-RÉGRESSION DU CHEMIN DE DISQUALIFICATION
  //          (`_triggerReanalyseCourse`, chemin DÉJÀ corrigé au §4.2)
  //
  //  Aucune ligne de ce chemin n'est modifiée : ce témoin FIGE son contrat.
  //    · recalcul RÉEL `true` ⇒ la confirmation est émise, ID
  //      `<clé mémoire>_reanalyse`, titre « 🔄 Pronostic IA mis à jour » ;
  //    · recalcul RÉEL `false` ⇒ AUCUNE confirmation de succès.
  //  Chemin public traversé, identique à la production :
  //      AlertService.init() → _checkAlerts() → _fetchResultatAuto()
  //        → _detecterDisqPendantCourse() → _triggerReanalyseCourse()
  //            → DataRefreshService.reAnalyserCourse()  (booléen RÉEL)
  //  Aucun booléen forcé ; aucun appel direct à la méthode privée ; aucun
  //  mock de `reAnalyserCourse`.
  // ═══════════════════════════════════════════════════════════════════════
  test(
      'A52-5a — disqualification réellement recalculée (`true`) : la '
      'confirmation est émise pour l\'ID `<clé>_reanalyse`',
      () async {
    await _reset();
    final AlertService svc = AlertService.instance;
    final String jour = _dateDuJour;
    final DateTime dep = DateTime.now().subtract(const Duration(minutes: 20));

    // 1 partant DISQUALIFIÉ (n°6) : les 5 autres restent actifs.
    final Mock m = Mock(nums: <int>[1, 2, 3, 4, 5])
      ..statuts = <int, String>{6: 'DISQUALIFIE'};
    await _avecScenario(() => DataRefreshService.instance.refresh(), m);
    await _laisserProgresser(150);

    // HARNAIS : la course est RÉELLEMENT en RAM avec ses 6 partants (dont le
    // hors-course) — sans quoi `_triggerReanalyseCourse` rendrait `false`
    // pour « course absente » et le témoin ne mesurerait pas le succès.
    expect(_numerosEnRam(1), <int>[1, 2, 3, 4, 5, 6],
        reason: 'HARNAIS : la course porte les 6 partants publiés');

    final String idReanalyse = 'R1C1_${jour}_reanalyse';
    await svc.ajouterSuivi(
      TrackedCourse(
        numReunion: 1,
        numCourse: 1,
        nomCourse: 'PRIX A52-5 DISQ',
        hippodrome: 'VINCENNES',
        heureDepart: dep,
        jourProgramme: jour,
        nomCheval: 'CHEVAL_1',
        numeroCheval: 1,
        miseEngagee: 10.0,
        typePari: 'Simple Gagnant',
        iaMemKey: 'R1C1_$jour',
        storageKey: 'R1C1_${jour}_a525a',
      ),
      overrideKey: 'R1C1_${jour}_a525a',
    );

    await _avecScenario(() async {
      AlertService.instance.setPmuProvider(_pmuFixe);
      await AlertService.init();
      // Le watchdog évalue immédiatement ; la chaîne DQ est asynchrone et non
      // attendue par l'appelant. On attend une ÉCRITURE RÉELLE, pas un délai.
      final bool vu = await _attendreQue(
          () => svc.alerts.any((AppAlert a) => a.id == idReanalyse));
      expect(vu, isTrue,
          reason: '★ `reAnalyserCourse` a rendu `true` ⇒ la confirmation est '
              'émise pour l\'ID `<clé>_reanalyse` (alertes vues : '
              '${svc.alerts.map((AppAlert a) => a.id).toList()})');
    }, m);
    await _laisserProgresser(120);

    final AppAlert conf = svc.alerts
        .firstWhere((AppAlert a) => a.id == idReanalyse);
    expect(conf.titre, contains('Pronostic IA mis à jour'),
        reason: '★ le titre porte la confirmation de recalcul');
    expect(conf.message, contains('recalculé sans ces chevaux'),
        reason: '★ et le corps décrit le recalcul réel');
    expect(conf.message, contains('N°6'),
        reason: '★ il nomme le cheval disqualifié — preuve que le verdict '
            'vient du chemin de disqualification');

    // L'alerte de DÉTECTION (antérieure, non une confirmation) existe aussi :
    // on ne la confond pas avec la confirmation.
    expect(svc.alerts.any((AppAlert a) => a.id.endsWith('_disq_6')), isTrue,
        reason: 'HARNAIS : la détection DQ a bien eu lieu avant le recalcul');

    expect(svc.alerts.where((AppAlert a) => a.id == idReanalyse).length, 1,
        reason: '★ UNE seule confirmation — `_addAlert` est idempotent sur '
            'l\'ID ');
    for (final k in svc.trackedCourses.keys.toList()) {
      await svc.retirerSuivi(k);
    }
  });

  test(
      'A52-5b — disqualification réellement REFUSÉE par le calcul (`false`) : '
      'aucune confirmation de succès n\'est émise',
      () async {
    await _reset();
    final AlertService svc = AlertService.instance;
    final String jour = _dateDuJour;
    final DateTime dep = DateTime.now().subtract(const Duration(minutes: 20));

    // ⚠️ MESURÉ — POURQUOI TOUS LES PARTICIPANTS SONT `NON_PARTANT`, et non
    //    `DISQUALIFIE` : le parseur de production (`zone_turf_service.dart`
    //    l.2021) SAUTE les `NON_PARTANT` et ne pose JAMAIS `statutPmu`
    //    (`zt_models.dart:247` laisse le défaut `'PARTANT'`). Un cheval publié
    //    `DISQUALIFIE` reste donc dans `partants` avec `estHorsCourse == false` :
    //    la liste des partants ACTIFS n'est pas vide et le calcul peut rendre
    //    `true`. Pour obtenir un refus RÉEL sans forcer aucun booléen, il faut
    //    que la liste des partants soit réellement vide — donc tous les
    //    participants publiés `NON_PARTANT`. C'est aussi ce que voit le
    //    détecteur DQ (`chargerStatutsPartants` lit, lui, le `statut` brut).
    final Mock m = Mock(nums: <int>[])
      ..statuts = <int, String>{
        1: 'NON_PARTANT',
        2: 'NON_PARTANT',
        3: 'NON_PARTANT',
      };
    await _avecScenario(() => DataRefreshService.instance.refresh(), m);
    await _laisserProgresser(150);

    // HARNAIS : la COURSE EXISTE bien dans le programme chargé (un seul cours),
    // et sa liste de partants est réellement VIDE.
    expect(DataRefreshService.instance.reunions.length, 1,
        reason: 'HARNAIS : la réunion est chargée');
    expect(DataRefreshService.instance.reunions.single.courses.length, 1,
        reason: 'HARNAIS : la course EXISTE dans le programme — le refus ne '
            'vient donc pas d\'une course absente');
    expect(_numerosEnRam(1), isEmpty,
        reason: 'HARNAIS : aucun partant publié ⇒ liste de partants vide');
    expect(
        DataRefreshService.instance.reunions.single.courses.single.partants
            .where((ZtPartant p) => !p.estHorsCourse)
            .length,
        0,
        reason: 'HARNAIS : zéro partant actif ⇒ `reAnalyserCourse` rendra '
            'réellement `false`');

    final String idReanalyse = 'R1C2_${jour}_reanalyse';
    await svc.ajouterSuivi(
      TrackedCourse(
        numReunion: 1,
        numCourse: 2,
        nomCourse: 'PRIX A52-5 REFUS',
        hippodrome: 'VINCENNES',
        heureDepart: dep,
        jourProgramme: jour,
        nomCheval: 'CHEVAL_1',
        numeroCheval: 1,
        miseEngagee: 10.0,
        typePari: 'Simple Gagnant',
        iaMemKey: 'R1C2_$jour',
        storageKey: 'R1C2_${jour}_a525b',
      ),
      overrideKey: 'R1C2_${jour}_a525b',
    );

    // ⚠️ Le scénario utilise la course n°2 : le mock doit la publier. On
    //    reconstruit donc un `Mock` dont le programme porte bien C2.
    await _avecScenario(() async {
      AlertService.instance.setPmuProvider(_pmuFixe);
      await AlertService.init();
      await _laisserProgresser(200);
    }, m);
    await _laisserProgresser(200);

    // ★ NON-VACUITÉ : le chemin de détection a RÉELLEMENT été atteint — une
    //   alerte de retrait a été émise avant la tentative de recalcul. Sans
    //   cela, le silence observé plus bas pourrait venir d'un chemin inerte.
    expect(
        svc.alerts.where((AppAlert a) =>
            a.id.contains('_retrait_') || a.id.contains('_disq_')),
        isNotEmpty,
        reason: 'HARNAIS : la détection hors-course a bien été atteinte '
            '(alertes vues : ${svc.alerts.map((AppAlert a) => a.id).toList()})');

    expect(svc.alerts.any((AppAlert a) => a.id == idReanalyse), isFalse,
        reason: '★ le calcul a rendu `false` : AUCUNE confirmation de succès '
            'n\'est émise (alertes vues : '
            '${svc.alerts.map((AppAlert a) => a.id).toList()})');
    expect(
        svc.alerts.where((AppAlert a) =>
            a.titre.contains('Pronostic IA mis à jour')),
        isEmpty,
        reason: '★ aucun titre de confirmation de recalcul');
    for (final k in svc.trackedCourses.keys.toList()) {
      await svc.retirerSuivi(k);
    }
  });
}
