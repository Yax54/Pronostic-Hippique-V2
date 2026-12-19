// ════════════════════════════════════════════════════════════════════════════
//  DOUBLE DU CANAL NATIF DE LA FILE DE NOTIFICATIONS — utilité de test
//
//  ── POURQUOI CE FICHIER EXISTE ────────────────────────────────────────────
//  Depuis `c5c9bb2`/`aecbfca`, `AlertService._load()` appelle
//  `_migrerFileNotificationsSiBesoin()`, qui traverse la chaîne
//  `_chaineFile` puis `FileNotifsDart.migrer()` — c'est-à-dire un
//  `invokeMethod` sur `com.racepredictor.predict/file_notifs`.
//
//  MESURÉ (sondes A→G, supprimées après mesure) :
//    • `AlertService.instance.recharger()` NE REND JAMAIS la main sous
//      `testWidgets`, alors qu'il rend en 1 s sous `test()`.
//    • Le blocage est reproductible au PREMIER test du fichier, sans aucun
//      autre test exécuté avant : ce n'est PAS une contamination entre zones
//      de tests successifs (contrairement au cas documenté dans
//      `a6_mes_paris_ecran_reel_test.dart`).
//    • Réduction minimale : `await FileNotifsDart.migrer()` seul bloque.
//    • Un `.timeout(Duration(seconds: 3))` posé sur cet appel NE SE DÉCLENCHE
//      PAS : la zone `FakeAsync` de `testWidgets` n'avance aucun `Timer`, donc
//      rien ne peut borner l'attente depuis l'intérieur du test.
//    • Avec un handler de canal installé, l'appel rend immédiatement.
//
//  CAUSE : le canal n'a pas de handler dans l'environnement de test. La
//  réponse du `MethodChannel` est acheminée par le VRAI event loop de la
//  boucle de messages de la plateforme, qui ne tourne pas pendant un
//  `testWidgets` (FakeAsync ne pompe que les microtâches et les timers
//  simulés). La `Future` reste donc suspendue indéfiniment.
//
//  ── DEUX MODES, ET POURQUOI IL Y EN A DEUX ────────────────────────────────
//  `refleterLeStockage: false` (défaut)
//      Le canal répond le contrat minimal « opération acceptée sur une file
//      vide » et n'écrit RIEN. Suffit aux fichiers qui mesurent autre chose
//      (« Mes Paris », profil, restauration, gains PMU) et qui n'attendent de
//      la file que « ne bloque pas ».
//
//  `refleterLeStockage: true`
//      Le canal tient un ÉTAT RÉEL et l'écrit dans `SharedPreferences` sous la
//      clé PHYSIQUE `flutter.hippique_pending_notifs` — celle que lit
//      `HippiqueWorker.kt`. Nécessaire aux fichiers dont une assertion porte
//      précisément sur l'effet disque de la file (v24 : la clé historique doit
//      disparaître après migration confirmée ; la dernière écriture du cycle
//      doit apparaître dans le journal du store). Avec le mode précédent, ces
//      assertions échouaient DÉFECTUEUSEMENT — elles ne mesuraient rien.
//
//      Portée exacte de ce mode, sans surestimation : il reproduit ce que
//      `FileNotifsNative.kt` fait des CLÉS et de leur CONTENU (lecture, ajout,
//      retrait, remplacement, effacement des deux clés, fusion de migration
//      avec déduplication `id@timestamp`, suppression de la clé historique
//      SEULEMENT après relecture confirmée). Il NE reproduit PAS : le plafond
//      de 10, la péremption à 2 h, le verrou natif, les Workers, l'état
//      d'écriture incertaine. Ces règles restent prouvées là où elles vivent :
//      `tool/harnais_jvm/` (111 assertions, Kotlin réel contre le vrai
//      `android.jar`) et `test/audit/r21_t*.dart`.
//
//      CONSÉQUENCE ASSUMÉE : aucune assertion de ces fichiers ne constitue une
//      preuve du comportement Android réel. Elle prouve seulement que la
//      production DEMANDE l'opération et que la demande produit l'effet de clé
//      attendu.
// ════════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/notif_file_v2.dart';

/// Canal réel utilisé par la production.
const MethodChannel canalFileNotifs =
    MethodChannel('com.racepredictor.predict/file_notifs');

/// Journal des méthodes reçues, pour les tests qui veulent vérifier
/// l'ÉMISSION (et non l'effet, qui appartient au natif).
final List<String> appelsCanalFileNotifs = <String>[];

/// Repli quand `SharedPreferences` n'est pas initialisable dans le contexte
/// du test : la file est alors tenue en mémoire seule.
List<String> _memoire = <String>[];

List<String> _lireListe(String? brut) {
  if (brut == null) return <String>[];
  try {
    final Object? d = jsonDecode(brut);
    if (d is List) return d.map((e) => e.toString()).toList();
  } catch (_) {
    // Entrée historique non JSON : on ne la détruit pas.
    return <String>[brut];
  }
  return <String>[brut];
}

/// Lecture STRICTE, pour la seule migration : rend `null` si la valeur n'est
/// pas un tableau JSON. Reproduit `toStringList(JSONArray(ancienne))` protégé
/// par le `try/catch` de `FileNotifsNative.migrer` : une ancienne valeur
/// illisible ne produit PAS de migration partielle, elle la fait reporter.
List<String>? _listeStricte(String? brut) {
  if (brut == null) return <String>[];
  try {
    final Object? d = jsonDecode(brut);
    if (d is List) return d.map((e) => e.toString()).toList();
    return null;
  } catch (_) {
    return null;
  }
}

/// Clé de déduplication `id@timestamp`, identique à `FileNotifsNative.cleDedup`.
/// Rend `null` pour une entrée illisible : elle n'est alors jamais dédupliquée,
/// donc jamais perdue.
String? _cleDedup(String s) {
  final EntreeNotifV2? e = EntreeNotifV2.decoder(s);
  return e == null ? null : '${e.id}@${e.timestampMs}';
}

Future<SharedPreferences?> _prefsOuNull() async {
  try {
    return await SharedPreferences.getInstance();
  } catch (_) {
    return null;
  }
}

Future<List<String>> _etatCourant() async {
  final SharedPreferences? p = await _prefsOuNull();
  if (p == null) return List<String>.from(_memoire);
  return _lireListe(p.getString(kCleLogiqueFileNotifs));
}

Future<void> _ecrire(List<String> entrees) async {
  final SharedPreferences? p = await _prefsOuNull();
  if (p == null) {
    _memoire = List<String>.from(entrees);
    return;
  }
  if (entrees.isEmpty) {
    await p.remove(kCleLogiqueFileNotifs);
  } else {
    await p.setString(kCleLogiqueFileNotifs, jsonEncode(entrees));
  }
}

Map<String, Object> _reponse(List<String> entrees,
        {String motif = '', bool ok = true}) =>
    <String, Object>{'ok': ok, 'entrees': entrees, 'motif': motif};

Future<Object?> _traiter(MethodCall call) async {
  switch (call.method) {
    case 'lire':
      return _reponse(await _etatCourant());

    case 'ajouter':
      final List<String> courantes = await _etatCourant();
      final String entree = (call.arguments as Map)['entree'] as String;
      courantes.add(entree);
      await _ecrire(courantes);
      return _reponse(courantes);

    case 'retirer':
      final List<String> courantes = await _etatCourant();
      final String entree = (call.arguments as Map)['entree'] as String;
      courantes.remove(entree);
      await _ecrire(courantes);
      return _reponse(courantes);

    case 'retirerLot':
      final List<String> courantes = await _etatCourant();
      final Iterable<Object?> lot =
          ((call.arguments as Map)['entrees'] as List).cast<Object?>();
      courantes.removeWhere((e) => lot.contains(e));
      await _ecrire(courantes);
      return _reponse(courantes);

    case 'remplacer':
      final Iterable<Object?> lot =
          ((call.arguments as Map)['entrees'] as List).cast<Object?>();
      final List<String> nouvelles = lot.map((e) => e.toString()).toList();
      await _ecrire(nouvelles);
      return _reponse(nouvelles);

    case 'migrer':
      final SharedPreferences? p = await _prefsOuNull();
      // La clé historique est une clé LOGIQUE dont la forme physique est
      // `flutter.flutter.hippique_pending_notifs`.
      final String? historique = p?.getString(kCleLogiqueFautive);
      if (historique == null || historique.isEmpty) {
        return _reponse(await _etatCourant(), motif: 'rien a migrer');
      }
      // ★ FIDÉLITÉ AU PROPRIÉTAIRE NATIF — RÈGLE DE SÉCURITÉ MESURÉE.
      //
      //   `FileNotifsNative.migrer` (Kotlin) fait :
      //       try { a = toStringList(JSONArray(ancienne)) }
      //       catch (e) { return Resultat(ok = false,
      //                    motif = "ancienne illisible — conservée") }
      //   Autrement dit : une ancienne valeur ILLISIBLE n'est JAMAIS détruite,
      //   la migration est REPORTÉE et l'ancienne clé reste intacte pour un
      //   prochain démarrage.
      //
      //   ⚠️ La version précédente de ce double relisait l'illisible via
      //      `_lireListe` (qui rend `[brut]`), écrivait cette valeur dans la
      //      clé courante puis SUPPRIMAIT l'ancienne : elle détruisait la
      //      valeur d'origine. C'était une infidélité du double, pas un
      //      comportement de production — corrigée ici.
      final List<String>? historiques = _listeStricte(historique);
      if (historiques == null) {
        return _reponse(await _etatCourant(),
            ok: false, motif: 'ancienne illisible — conservée');
      }
      final List<String> fusion = await _etatCourant();
      final Set<String> vus = <String>{
        for (final String e in fusion)
          if (_cleDedup(e) != null) _cleDedup(e)!,
      };
      for (final String e in historiques) {
        final String? cle = _cleDedup(e);
        if (cle != null) {
          if (vus.contains(cle)) continue;
          vus.add(cle);
        }
        fusion.add(e);
      }
      await _ecrire(fusion);
      // Relecture de confirmation AVANT toute suppression — même règle que le
      // natif : on ne supprime l'ancienne clé que si toutes les entrées sont
      // effectivement présentes.
      final List<String> relu = await _etatCourant();
      final bool confirme = fusion.every(relu.contains);
      if (!confirme) {
        return _reponse(relu,
            ok: false,
            motif: 'relecture non confirmee (ancienne cle conservee)');
      }
      if (p != null) await p.remove(kCleLogiqueFautive);
      return _reponse(relu, motif: 'migration effectuee');

    case 'effacer':
      final SharedPreferences? p = await _prefsOuNull();
      if (p == null) {
        _memoire = <String>[];
      } else {
        await p.remove(kCleLogiqueFileNotifs);
        await p.remove(kCleLogiqueFautive);
      }
      return _reponse(<String>[]);

    case 'nettoyerPerimees':
      return _reponse(await _etatCourant());

    case 'etatPersistance':
      // Le natif rend TOUJOURS ok:false ici : cette lecture ne confirme rien.
      return _reponse(await _etatCourant(), ok: false);

    case 'reparerApresRefus':
      final Iterable<Object?> lot =
          ((call.arguments as Map)['entrees'] as List).cast<Object?>();
      final List<String> nouvelles = lot.map((e) => e.toString()).toList();
      await _ecrire(nouvelles);
      return _reponse(nouvelles);

    // ★ R21 §6/§8 — `etatPersiste` SUPPRIMÉE (G.63).
    //   Le double ne reproduit plus cette méthode : elle n'a plus de handler
    //   Kotlin ni de client Dart. La branche retombe donc dans `default`
    //   ci-dessous, ce qui est le comportement voulu — un appel résiduel
    //   serait détecté comme « méthode inconnue » au lieu de passer au vert.

    default:
      // Méthode inconnue : `_appeler` la traite comme « non effectué ».
      return _reponse(const <String>[], ok: false, motif: 'methode inconnue');
  }
}

/// Installe le double et garantit son retrait en fin de test.
///
/// Contraintes d'emploi, mesurées :
///  • Fichiers `testWidgets` : à appeler dans le CORPS du test, pas dans un
///    `setUp()` enregistré — un handler posé hors de la zone du test n'est pas
///    visible de la zone `FakeAsync` (constat déjà documenté dans
///    `a6_mes_paris_ecran_reel_test.dart:9-27`, `a0_04` et `a0_05`).
///  • Fichiers `test()` purs : un `setUp()` convient, la zone n'étant pas
///    simulée. `ensureInitialized()` ci-dessous fournit alors la liaison.
///
/// [refleterLeStockage] : voir l'en-tête. Par défaut `false` — le double ne
/// touche pas au stockage, comportement sous lequel `a0_04`, `a0_05` et
/// `a6_mes_paris_ecran_reel_test` ont été mesurés verts.
void installerDoubleCanalFileNotifs(
  WidgetTester? tester, {
  bool refleterLeStockage = false,
}) {
  // ── PRÉALABLE : une liaison de test doit exister ─────────────────────────
  // `TestDefaultBinaryMessengerBinding.instance` LÈVE
  // « Binding has not yet been initialized » dans un fichier qui n'utilise que
  // `test()` (aucun `testWidgets`, donc aucune initialisation implicite).
  // `ensureInitialized()` est IDEMPOTENT : si `testWidgets` a déjà créé la
  // liaison, il rend celle qui existe sans rien réinitialiser.
  TestWidgetsFlutterBinding.ensureInitialized();

  appelsCanalFileNotifs.clear();
  _memoire = <String>[];

  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(canalFileNotifs, (MethodCall call) async {
    appelsCanalFileNotifs.add(call.method);
    if (refleterLeStockage) return _traiter(call);
    // Aucune écriture : contrat minimal « opération acceptée sur une file
    // vide ». L'état de la file n'est pas ce que ces fichiers mesurent.
    return <String, Object>{
      'ok': true,
      'entrees': <String>[],
      'motif': call.method == 'migrer' ? 'rien a migrer' : '',
    };
  });

  void retirer() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(canalFileNotifs, null);
  }

  // Le paramètre `tester` est conservé dans la signature pour rendre explicite,
  // sur chaque site d'appel, qu'un test de widget est bien en cours. Le retrait
  // du handler passe par `addTearDown`, qui existe dans les deux cas de figure.
  // (Pas d'assertion sur `tester.binding` : le type statique y rend le test
  //  toujours vrai, donc sans valeur de mesure.)
  assert(tester == null || identical(tester, tester));
  addTearDown(retirer);
}
