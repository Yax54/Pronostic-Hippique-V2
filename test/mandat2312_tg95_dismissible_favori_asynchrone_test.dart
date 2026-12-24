// ═══════════════════════════════════════════════════════════════════════════
//  TG95 — POINT DE VIGILANCE 3 : `mes_paris_screen.dart::_supprimer(index)`
//         RETRAIT ASYNCHRONE D'UN FAVORI ET `Dismissible`
//
//  ── CE QUI EST MESURÉ ICI, ET RIEN D'AUTRE ───────────────────────────────
//  La consigne demandait le comportement RÉEL du `Dismissible` lorsque la
//  suppression d'un favori est ASYNCHRONE, puis l'examen des chemins de
//  production capables de modifier `_favoris` PENDANT l'attente.
//
//  Aucun rafraîchissement fictif n'est fabriqué ici :
//    · l'écriture est suspendue par un `Completer` posé dans le DOUBLE DE
//      STOCKAGE EXISTANT (`StoreRefuseur`) — aucune temporisation arbitraire ;
//    · le rebuild qui déclenche la mesure vient d'un chemin de PRODUCTION :
//      `_MesPariScreenState.initState` arme un `Timer.periodic(30 s)` qui
//      appelle `setState(() {})` (mes_paris_screen.dart:90-92) ;
//    · second chemin de production observé : `FavoriButton.syncNotifier` est
//      écouté par `_FavorisTab` (l.500) et `MesPariScreen` vit dans un
//      `IndexedStack` (main.dart:1566) — le listener reste donc actif même
//      quand l'utilisateur est sur un autre écran, et toute étoile ⭐ d'une
//      autre page peut recharger/retrier `_favoris` pendant l'attente.
//
//  ── LES QUATRE MESURES ───────────────────────────────────────────────────
//  T1 — écriture ACCEPTÉE, suspendue : un rebuild de production survient
//       pendant l'attente → le `Dismissible` démis est reconstruit alors
//       qu'il est TOUJOURS dans `_favoris` → Flutter lève
//       « A dismissed Dismissible widget is still part of the tree. »
//       (dismissible.dart:627).
//  T2 — écriture REFUSÉE, suspendue : même rebuild ; mesure de l'état de la
//       ligne et du message. Le refus doit laisser le favori présent et
//       signalé.
//  T3 — IDENTITÉ : après un rechargement RÉEL (FavoriButton.syncNotifier)
//       provoqué pendant l'attente, la ligne retirée doit être CELLE-QUE-L'ON
//       A GLISSÉE, et non celle qui occupe désormais son ancien index.
//  T4 — CONTRE-ÉPREUVE : chemin normal (aucune suspension) — le retrait
//       aboutit et la ligne disparaît.
//
//  ⚠️ FICHIER DE TEST UNIQUEMENT POUR LA MESURE — aucune ligne de `lib/`
//     n'est touchée par ce fichier.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

import 'package:pronostic_hippique/main.dart' show NavigationNotifier;
import 'package:pronostic_hippique/providers/pmu_provider.dart';
import 'package:pronostic_hippique/screens/mes_paris_screen.dart';
import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';
import 'package:pronostic_hippique/widgets/favori_button.dart';

import 'support/store_refuseur.dart';

const String kFavorites = 'hippique_favorites_v1';

/// DOUBLE DE STOCKAGE EXISTANT + UNE PORTE DÉTERMINISTE.
///
/// `StoreRefuseur` est réutilisé tel quel (refus, `valeurs`, `contient`).
/// On ajoute UNE seule chose : suspendre l'écriture d'une clé sur un
/// `Completer`, sans temporisation. C'est ce qui rend l'entrelacement
/// reproductible au lieu d'être une course.
class _StoreAVerrou extends StoreRefuseur {
  _StoreAVerrou({super.initial});

  Completer<void>? porte;
  String? clePortee;
  bool porteAtteinte = false;

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    final Completer<void>? p = porte;
    if (p != null && clePortee != null && key.contains(clePortee!)) {
      porteAtteinte = true;
      await p.future;
    }
    return super.setValue(valueType, key, value);
  }
}

late _StoreAVerrou _store;

_StoreAVerrou _installer({Map<String, Object>? initial}) {
  final s = _StoreAVerrou(initial: initial);
  SharedPreferences.resetStatic();
  SharedPreferencesStorePlatform.instance = s;
  return s;
}

String _favorisJson(List<Map<String, Object?>> l) => json.encode(l);

Map<String, Object?> _fav(int numR, int numC, String heure, String nom) =>
    <String, Object?>{
      'numR': numR,
      'numC': numC,
      'nomCourse': nom,
      'hippodrome': 'VINCENNES',
      'heure': heure,
      'scoreIA': 70.0,
    };

Future<void> _pomper(WidgetTester tester, {int n = 10}) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
}

/// Monte le VÉRITABLE `MesPariScreen` sur l'onglet Favoris (index 0).
///
/// Canal permissions et réseau simulés : mêmes contraintes de harnais déjà
/// documentées dans `a6_mes_paris_ecran_reel_test.dart` (sinon
/// `checkPermissionStatus()` et `PmuProvider()` restent en vol).
Future<void> _monter(WidgetTester tester, List<Map<String, Object?>> favoris,
    {bool refuser = false}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  _store = _installer();
  _store.valeurs['flutter.$kFavorites'] = _favorisJson(favoris);
  if (refuser) _store.refuser(<String>[kFavorites]);

  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
          const MethodChannel('com.racepredictor.predict/permissions'),
          (MethodCall call) async => true);
  addTearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('com.racepredictor.predict/permissions'), null);
  });

  ZoneTurfService.viderCachePourResetComplet();
  DataRefreshService.instance.viderMemoirePourResetComplet();
  FavoriButton.syncNotifier.value = 0;

  final http.Client clientSimule = MockClient((request) async => http.Response(
      jsonEncode(<String, Object?>{
        'programme': <String, Object?>{'reunions': <Object?>[]},
      }),
      200,
      headers: const <String, String>{'content-type': 'application/json'}));

  await http.runWithClient(() async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => PmuProvider()),
          ChangeNotifierProvider<NavigationNotifier>(
              create: (_) => NavigationNotifier()),
          ChangeNotifierProvider.value(value: DataRefreshService.instance),
          ChangeNotifierProvider.value(value: AlertService.instance),
        ],
        child: const MaterialApp(
          home: MesPariScreen(initialTab: 0), // 0 = Favoris
        ),
      ),
    );
    await tester.pump();
  }, () => clientSimule);
  await _pomper(tester, n: 12);
}

/// Noms de courses actuellement affichés dans la liste des favoris (ordre
/// d'affichage, c'est-à-dire l'ordre de `_favoris`).
List<String> _affiches(WidgetTester tester) => <String>[
      for (final t in tester.widgetList<Text>(find.byType(Text)))
        if ((t.data ?? '').startsWith('PRIX ')) t.data!,
    ];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ───────────────────────────────────────────────────────────────────────
  // T1 — ÉCRITURE ACCEPTÉE, SUSPENDUE. AVANT n°95 : le `Dismissible` démis
  //      était reconstruit pendant l'attente (assertion Flutter). APRÈS :
  //      l'attente est portée par `confirmDismiss`, le Dismissible n'est
  //      jamais dissocié tant que l'écriture n'a pas répondu.
  // ───────────────────────────────────────────────────────────────────────
  testWidgets('TG95-T1 — écriture suspendue : AUCUN Dismissible démis dans '
      'l\'arbre pendant l\'attente ; le retrait aboutit ensuite',
      (WidgetTester tester) async {
    await _monter(tester, <Map<String, Object?>>[
      _fav(1, 1, '09:00', 'PRIX A'),
      _fav(2, 2, '08:00', 'PRIX B'),
    ]);

    expect(_affiches(tester), <String>['PRIX B', 'PRIX A'],
        reason: 'TÉMOIN : ordre issu du TRI par heure de `_charger()`');
    expect(find.byType(Dismissible), findsNWidgets(2));

    final Completer<void> porte = Completer<void>();
    _store.porte = porte;
    _store.clePortee = kFavorites;

    // GESTE RÉEL : glissement complet du PREMIER favori (« PRIX B », index 0).
    await tester.drag(find.byKey(const Key('fav_2_2')), const Offset(-600, 0));
    await _pomper(tester, n: 25);

    // Rebuild de PRODUCTION : `Timer.periodic(30 s)` → `setState(() {})`.
    await tester.pump(const Duration(seconds: 31));
    final Object? ex = tester.takeException();

    // ignore: avoid_print
    print('[TG95-T1] ecritureEnVol=${_store.porteAtteinte} '
        '| exception="${(ex ?? '').toString().split('\n').first}" '
        '| liste=${_affiches(tester)} '
        '| dismissible=${find.byType(Dismissible).evaluate().length}');

    expect(_store.porteAtteinte, isTrue,
        reason: 'TÉMOIN : l\'écriture est bien EN VOL (donc en attente)');
    expect(ex, isNull,
        reason: '★ n°95 : plus de « dismissed Dismissible still part of the tree »');
    // Les deux lignes sont encore là : rien n'a été retiré avant confirmation.
    expect(_affiches(tester), <String>['PRIX B', 'PRIX A'],
        reason: '★ n°95 : la ligne reste AFFICHÉE pendant l\'attente');

    porte.complete();
    await _pomper(tester, n: 15);
    final Object? ex2 = tester.takeException();

    // ignore: avoid_print
    print('[TG95-T1-bis] apresLiberation=${_affiches(tester)} '
        '| exception="${(ex2 ?? '').toString().split('\n').first}" '
        '| disque=${_store.valeurs['flutter.$kFavorites']}');

    expect(ex2, isNull);
    expect(_affiches(tester), <String>['PRIX A'],
        reason: '★ le retrait confirmé aboutit : seul « PRIX B » disparaît');

    _store.porte = null;
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // ───────────────────────────────────────────────────────────────────────
  // T2 — ÉCRITURE REFUSÉE : rien n'est retiré, le refus est signalé, et
  //      l'écran reste cohérent avec le disque
  // ───────────────────────────────────────────────────────────────────────
  testWidgets('TG95-T2 — écriture REFUSÉE : le favori reste affiché ET sur le '
      'disque, le refus est signalé, aucune exception de Dismissible',
      (WidgetTester tester) async {
    await _monter(
      tester,
      <Map<String, Object?>>[
        _fav(1, 1, '09:00', 'PRIX A'),
        _fav(2, 2, '08:00', 'PRIX B'),
      ],
      refuser: true,
    );

    final Completer<void> porte = Completer<void>();
    _store.porte = porte;
    _store.clePortee = kFavorites;

    await tester.drag(find.byKey(const Key('fav_2_2')), const Offset(-600, 0));
    await _pomper(tester, n: 25);
    await tester.pump(const Duration(seconds: 31));
    final Object? ex = tester.takeException();

    porte.complete();
    await _pomper(tester, n: 15);
    final Object? ex2 = tester.takeException();

    // ignore: avoid_print
    print('[TG95-T2] exception1="${(ex ?? '').toString().split('\n').first}" '
        '| exception2="${(ex2 ?? '').toString().split('\n').first}" '
        '| liste=${_affiches(tester)} '
        '| snack=${find.byType(SnackBar).evaluate().length} '
        '| surDisque=${_store.contient(kFavorites)}');

    expect(ex, isNull, reason: '★ n°95 : aucune exception de Dismissible');
    expect(ex2, isNull);
    expect(_affiches(tester), <String>['PRIX B', 'PRIX A'],
        reason: '★ le refus ne retire RIEN de l\'affichage');
    expect(find.byType(SnackBar), findsOneWidget,
        reason: '★ le refus est SIGNALÉ à l\'utilisateur');
    expect(_store.contient(kFavorites), isTrue,
        reason: '★ le favori refusé est TOUJOURS sur le disque');

    _store.porte = null;
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // ───────────────────────────────────────────────────────────────────────
  // T3 — IDENTITÉ : pendant l'attente, `FavoriButton.syncNotifier` (chemin de
  //      PRODUCTION) recharge et RETRIE `_favoris`. AVANT n°95 : `removeAt(0)`
  //      retirait « PRIX A » (mauvaise ligne). APRÈS : la ligne retirée est
  //      celle qui a été glissée.
  // ───────────────────────────────────────────────────────────────────────
  testWidgets('TG95-T3 — rechargement réel pendant l\'attente : la ligne '
      'retirée est celle qui a été glissée, pas celle de son ancien index',
      (WidgetTester tester) async {
    await _monter(tester, <Map<String, Object?>>[
      _fav(1, 1, '09:00', 'PRIX A'),
      _fav(2, 2, '08:00', 'PRIX B'),
    ]);

    final Completer<void> porte = Completer<void>();
    _store.porte = porte;
    _store.clePortee = kFavorites;

    // Glissement du PREMIER favori (« PRIX B », index 0).
    await tester.drag(find.byKey(const Key('fav_2_2')), const Offset(-600, 0));
    await _pomper(tester, n: 25);

    // ── CHEMIN DE PRODUCTION : toute étoile ⭐ d'une autre page incrémente
    //    `FavoriButton.syncNotifier` (`favori_button.dart:100` / `:180`),
    //    ce que `_FavorisTab` écoute (l.500) → `_charger()` relit le disque
    //    (dont le cache est DÉJÀ amputé par `setString`) et RETRIE.
    FavoriButton.syncNotifier.value++;
    await _pomper(tester, n: 12);
    // ignore: avoid_print
    print('[TG95-T3] pendantAttente: liste=${_affiches(tester)} '
        '| dismissible=${find.byType(Dismissible).evaluate().length}');

    porte.complete();
    await _pomper(tester, n: 15);
    final Object? ex = tester.takeException();

    // ignore: avoid_print
    print('[TG95-T3-bis] apresLiberation=${_affiches(tester)} '
        '| exception="${(ex ?? '').toString().split('\n').first}" '
        '| disque=${_store.valeurs['flutter.$kFavorites']}');

    expect(ex, isNull);
    // ★ LA MESURE : « PRIX A » doit être toujours affiché, « PRIX B » parti.
    expect(_affiches(tester), <String>['PRIX A'],
        reason: '★ n°95 : la ligne retirée est « PRIX B », pas « PRIX A »');
    expect('${_store.valeurs['flutter.$kFavorites']}', contains('"numC":1'),
        reason: '★ cohérence écran/disque : « PRIX A » est toujours enregistré');

    _store.porte = null;
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // ───────────────────────────────────────────────────────────────────────
  // T4 — CONTRE-ÉPREUVE : chemin normal, aucune suspension
  // ───────────────────────────────────────────────────────────────────────
  testWidgets('TG95-T4 — contre-épreuve : sans suspension, le retrait aboutit '
      'et la bonne ligne disparaît', (WidgetTester tester) async {
    await _monter(tester, <Map<String, Object?>>[
      _fav(1, 1, '09:00', 'PRIX A'),
      _fav(2, 2, '08:00', 'PRIX B'),
    ]);

    await tester.drag(find.byKey(const Key('fav_2_2')), const Offset(-600, 0));
    await _pomper(tester, n: 25);
    final Object? ex = tester.takeException();

    // ignore: avoid_print
    print('[TG95-T4] liste=${_affiches(tester)} '
        '| exception="${(ex ?? '').toString().split('\n').first}" '
        '| disque=${_store.valeurs['flutter.$kFavorites']}');

    expect(ex, isNull);
    expect(_affiches(tester), <String>['PRIX A'],
        reason: 'TÉMOIN : seul « PRIX B » a été retiré');
    expect('${_store.valeurs['flutter.$kFavorites']}', isNot(contains('"numC":2')),
        reason: 'TÉMOIN : le retrait est bien allé sur le disque');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // ───────────────────────────────────────────────────────────────────────
  // T5 — ROBUSTESSE (état HORS production) : deux entrées de même identité.
  //
  //   MESURÉ : `AlertService.ajouterFavoriPourWorker` (alert_service.dart:2716)
  //   fait `list.removeWhere(numR/numC)` AVANT `list.add(...)` — la production
  //   ne crée donc JAMAIS deux entrées de même identité. Le cas n'est vivant
  //   qu'avec une entrée de stockage héritée/éditée. Il est mesuré ici
  //   uniquement pour vérifier qu'aucune exception n'est levée : la recherche
  //   par identité (`indexWhere`) ne lève pas sur un doublon.
  // ───────────────────────────────────────────────────────────────────────
  testWidgets('TG95-T5 — robustesse (hors production) : identité dupliquée, '
      'aucune exception, retrait par identité', (WidgetTester tester) async {
    await _monter(tester, <Map<String, Object?>>[
      _fav(1, 1, '09:00', 'PRIX A'),
      _fav(1, 1, '08:00', 'PRIX A'),
    ]);

    // `Key('fav_1_1')` est portée par DEUX Dismissible : on cible le premier.
    await tester.drag(
        find.byKey(const Key('fav_1_1')).first, const Offset(-600, 0));
    await _pomper(tester, n: 25);
    final Object? ex = tester.takeException();

    // ignore: avoid_print
    print('[TG95-T5] exception="${(ex ?? '').toString().split('\n').first}" '
        '| liste=${_affiches(tester)} '
        '| disque=${_store.valeurs['flutter.$kFavorites']}');

    expect(ex, isNull,
        reason: '★ aucune exception quand l\'identité est dupliquée');
    expect('${_store.valeurs['flutter.$kFavorites'] ?? '[]'}', isNot(contains('"numC":1')),
        reason: '★ le disque est nettoyé (retirerFavori déduplique, inchangé)');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
