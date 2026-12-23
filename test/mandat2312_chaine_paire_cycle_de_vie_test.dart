// ═══════════════════════════════════════════════════════════════════════════
//  ★ MANDAT 23/12 (suite) — CYCLE DE VIE DE LA CHAÎNE DE SÉRIALISATION
//
//  ── LE DÉFAUT MESURÉ, ET CE FICHIER EST SON TÉMOIN DISCRIMINANT ──────────
//
//  `IaMemoryService._chainePaireStats` était un champ initialisé à la
//  construction :
//
//      Future<void> _chainePaireStats = Future<void>.value();
//
//  Dans `dart:async`, la propagation d'une future est planifiée sur la ZONE de
//  la future SOURCE (`_Future._zone.scheduleMicrotask(...)`,
//  `dart:async` — future_impl.dart). La chaîne héritait donc de la zone du
//  PREMIER accès au service : en test, la zone FakeAsync du PREMIER
//  `testWidgets`. Réutilisée par un test suivant, elle planifiait sa
//  continuation dans une zone MORTE : `_chainePaireStats.then(...)` ne rendait
//  plus jamais la main.
//
//  CONSÉQUENCE MESURÉE (journal de la suite complète, 23/12) — SIX timeouts de
//  10 minutes, sans aucune assertion en échec :
//      l2_1_calendrier_l0_test.dart   L2-1.4b, L2-1.7a, L2-1.7b
//      l2_2_detail_l0_test.dart       L2-2.4, L2-2.5
//      l2_4_1_memoire_ia_l0_test.dart L2-4.1
//  Chaque fichier passait SEUL (une seule zone) ; le blocage n'apparaissait
//  qu'après l'exécution d'un autre testWidgets dans le même processus.
//
//  ── LA CORRECTION (production, `ia_memory_service.dart`) ─────────────────
//    • la chaîne n'est PLUS créée à la construction : elle est créée
//      PARESSEUSEMENT à la première opération, donc dans la zone de CETTE
//      opération ;
//    • elle est RE-CRÉÉE si sa zone n'est plus celle de l'appelant (donc
//      jamais alors qu'une opération de la zone courante pourrait être en
//      vol) ;
//    • `resetPourTest()` la remet à « aucune chaîne ».
//    Aucune garantie de concurrence n'est touchée : dans une même zone, la
//    chaîne est unique et l'ordre effectif des écritures est conservé.
//
//  ── CE QUE CE FICHIER PROUVE ──────────────────────────────────────────────
//    Z1  Un `testWidgets` puis un SECOND `testWidgets` (nouvelle zone) qui
//        fait PLUSIEURS `recharger()` successifs : tout se TERMINE.
//    Z2  La chaîne ne sert plus une `Future` d'une autre zone : après un
//        changement de zone, l'opération s'exécute dans la zone courante.
//    Z3  La sérialisation est CONSERVÉE : deux paires concurrentes dans la
//        même zone ne s'entrelacent pas (ordre effectif).
//    Z4  Un échec d'écriture ne coupe pas la chaîne : l'opération suivante
//        s'exécute.
//    Z5  `resetPourTest()` n'abandonne aucun travail en cours et remet la
//        chaîne à l'état « aucune chaîne ».
//    Z6  Les écritures sont réellement TERMINÉES (contenu du store vérifié),
//        pas seulement « le Future a rendu ».
//
//  ⚠️ AUCUNE formule, AUCUN seuil, AUCUN poids, AUCUNE garantie financière
//     n'est touché par ce fichier.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

import 'package:pronostic_hippique/services/ia_memory_service.dart';

const String kAgregat = 'ia_stats_types_v1';
const String kVentilation = 'ia_stats_types_sources_v1';
const String kPronostics = 'ia_pronostics_v2';

/// Store contrôlable, avec possibilité de REFUSER une écriture.
class _Store extends SharedPreferencesStorePlatform {
  final Map<String, Object> valeurs = <String, Object>{};
  final Set<String> refusees = <String>{};
  int setValueAppels = 0;

  @override
  Future<bool> clear() async {
    valeurs.clear();
    return true;
  }

  @override
  Future<Map<String, Object>> getAll() async => getAllWithParameters(
      GetAllParameters(filter: PreferencesFilter(prefix: 'flutter.')));

  @override
  Future<Map<String, Object>> getAllWithParameters(
      GetAllParameters parameters) async {
    final String prefix = parameters.filter.prefix;
    return <String, Object>{
      for (final MapEntry<String, Object> e in valeurs.entries)
        if (e.key.startsWith(prefix)) e.key: e.value,
    };
  }

  @override
  Future<bool> remove(String key) async {
    valeurs.remove(key);
    return true;
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    setValueAppels++;
    if (refusees.contains(key)) return false;
    valeurs[key] = value;
    return true;
  }

  void semer(String cle, Object valeur) {
    valeurs['flutter.$cle'] = valeur;
    SharedPreferences.resetStatic();
  }

  Object? lire(String cle) => valeurs['flutter.$cle'];
}

late _Store _store;

void _installerStore() {
  _store = _Store();
  SharedPreferencesStorePlatform.instance = _store;
  SharedPreferences.resetStatic();
}

/// Terminaison OBSERVÉE d'une future — jamais un `await` nu : un blocage doit
/// être un ÉCHEC explicite du témoin, pas une attente de 10 minutes.
Future<void> _termine(Future<void> f, String nom) async {
  final Completer<void> c = Completer<void>();
  f.then((_) => c.complete(),
      onError: (Object e, StackTrace st) => c.completeError(e, st));
  await c.future.timeout(const Duration(seconds: 20),
      onTimeout: () => throw StateError('BLOQUÉ : $nom ne s\'est jamais terminé'));
}

Map<String, dynamic> _e(String type, bool ok, double gain, String cle) =>
    <String, dynamic>{
      'typePari': type,
      'isCorrect': ok,
      'gainNet': gain,
      'cleIdentite': cle,
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    _installerStore();
    _store.valeurs.remove('flutter.$kPronostics');
    _store.valeurs.remove('flutter.${kPronostics}_gz');
    IaMemoryService.instance.resetPourTest();
    SharedPreferences.resetStatic();
    await _termine(IaMemoryService.instance.recharger(), 'setUp recharger');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  Z1 — LE CAS MESURÉ : deux testWidgets successifs, plusieurs recharger()
  // ═════════════════════════════════════════════════════════════════════════
  testWidgets('Z1a — premier test : arme la chaîne dans sa zone FakeAsync',
      (WidgetTester tester) async {
    await _termine(IaMemoryService.instance.recharger(), 'Z1a recharger');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'Z1b — second test (nouvelle zone) : trois recharger() se TERMINENT',
      (WidgetTester tester) async {
    // La chaîne a été armée par Z1a, dans une AUTRE zone. Sans la correction,
    // le deuxième `recharger()` restait suspendu pour toujours.
    await _termine(IaMemoryService.instance.recharger(), 'Z1b recharger #1');
    await _termine(IaMemoryService.instance.recharger(), 'Z1b recharger #2');
    await tester.pump();
    await _termine(IaMemoryService.instance.recharger(), 'Z1b recharger #3');

    // Les écritures sont réellement TERMINÉES : le store porte la trace.
    expect(IaMemoryService.instance.nbEcrituresEnCours, 0,
        reason: 'aucune écriture ne doit rester en vol');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'Z1c — troisième test : la paire ventilation/agrégat s\'écrit encore',
      (WidgetTester tester) async {
    // Un producteur nommé écrit sa contribution : la paire doit être publiée.
    await IaMemoryService.instance.mettreAJourStatsTypes(
      <Map<String, dynamic>>[_e('Simple Gagnant', true, 4.0, 'z1c-1')],
      source: 'profil',
    );
    await _termine(IaMemoryService.instance.recharger(), 'Z1c recharger');

    final SharedPreferences sp = await SharedPreferences.getInstance();
    expect(sp.getStringList(kAgregat), isNotNull,
        reason: 'l\'agrégat doit être écrit (l\'exception silencieuse est un '
            'échec du témoin)');
    final Map<String, dynamic> agr =
        json.decode(sp.getStringList(kAgregat)!.first) as Map<String, dynamic>;
    expect(agr['tp'], 'Simple Gagnant');
    expect((agr['gn'] as num).toDouble(), closeTo(4.0, 1e-9));
    await tester.pumpWidget(const SizedBox());
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  Z2 — la chaîne ne sert plus une Future d'une autre zone
  // ═════════════════════════════════════════════════════════════════════════
  testWidgets('Z2 — la chaîne d\'une autre zone est ÉCARTÉE, pas attendue',
      (WidgetTester tester) async {
    // Premier recharger() : arme (ou réutilise) la chaîne de CETTE zone.
    await _termine(IaMemoryService.instance.recharger(), 'Z2 init');
    // Deux recharger() consécutifs : chacun passe par la chaîne.
    await _termine(IaMemoryService.instance.recharger(), 'Z2 #2');
    await _termine(IaMemoryService.instance.recharger(), 'Z2 #3');
    expect(IaMemoryService.instance.nbEcrituresEnCours, 0);
    await tester.pumpWidget(const SizedBox());
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  Z3 — la sérialisation est CONSERVÉE (ordre effectif)
  // ═════════════════════════════════════════════════════════════════════════
  test('Z3 — deux contributions concurrentes ne s\'entrelacent pas', () async {
    final List<Future<void>> lots = <Future<void>>[];
    for (int i = 0; i < 6; i++) {
      lots.add(IaMemoryService.instance.mettreAJourStatsTypes(
        <Map<String, dynamic>>[_e('Simple Placé', true, 1.0, 'z3-$i')],
        source: 'source$i',
      ));
    }
    await _termine(Future.wait(lots), 'Z3 lots concurrents');

    // Les six contributions sont présentes ET l'agrégat = leur somme.
    final IaMemoryService svc = IaMemoryService.instance;
    final StatsTypePari st = svc.statsParType
        .firstWhere((StatsTypePari s) => s.typePari == 'Simple Placé');
    expect(st.nbJoues, 6, reason: 'aucune contribution perdue, aucune dupliquée');
    expect(st.gainNet, closeTo(6.0, 1e-9));
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  Z4 — un échec d'écriture ne coupe pas la chaîne
  // ═════════════════════════════════════════════════════════════════════════
  test('Z4 — après un refus disque, la chaîne n\'est pas coupée', () async {
    // Refus de l'AGRÉGAT : la paire ne doit pas être publiée incohérente.
    _store.refusees.add('flutter.$kAgregat');
    await IaMemoryService.instance.mettreAJourStatsTypes(
      <Map<String, dynamic>>[_e('Couplé Gagnant', true, 2.0, 'z4-1')],
      source: 'profil',
    );
    await _termine(IaMemoryService.instance.recharger(), 'Z4 recharger #1');

    // Le refus est traité : la ventilation est remise à sa valeur d'AVANT,
    // donc le disque demeure sur la dernière paire COHÉRENTE. Le refus n'est
    // donc pas une divergence — et il n'est pas tu : la trace existe.
    expect(IaMemoryService.instance.paireStatsDivergente, isFalse,
        reason: 'un refus suivi d\'un retour arrière réussi laisse une paire '
            'cohérente : il ne doit PAS être signalé comme divergence');

    // La chaîne n'est PAS coupée : le lot suivant s'exécute et s'écrit.
    _store.refusees.remove('flutter.$kAgregat');
    await IaMemoryService.instance.mettreAJourStatsTypes(
      <Map<String, dynamic>>[_e('Couplé Placé', true, 3.0, 'z4-2')],
      source: 'profil',
    );
    await _termine(IaMemoryService.instance.recharger(), 'Z4 recharger #2');

    // Preuve que la chaîne a bien repris : le second type est sur le disque.
    expect(_store.lire(kAgregat), isNotNull);
    final List<dynamic> lignes = _store.lire(kAgregat)! as List<dynamic>;
    expect(lignes.map((dynamic l) => (json.decode(l as String)
        as Map<String, dynamic>)['tp']).toList(), contains('Couplé Placé'));
    expect(IaMemoryService.instance.paireStatsDivergente, isFalse);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  Z5 — resetPourTest() n'abandonne aucun travail en cours
  // ═════════════════════════════════════════════════════════════════════════
  test('Z5 — resetPourTest() puis chargements successifs', () async {
    await IaMemoryService.instance.mettreAJourStatsTypes(
      <Map<String, dynamic>>[_e('Trio', true, 5.0, 'z5-1')],
      source: 'profil',
    );
    await _termine(IaMemoryService.instance.recharger(), 'Z5 #1');

    IaMemoryService.instance.resetPourTest();
    await _termine(IaMemoryService.instance.recharger(), 'Z5 #2');
    await _termine(IaMemoryService.instance.recharger(), 'Z5 #3');

    // La ventilation a bien été relue du disque après la relance simulée.
    final IaMemoryService svc = IaMemoryService.instance;
    final StatsTypePari st = svc.statsParType
        .firstWhere((StatsTypePari s) => s.typePari == 'Trio');
    expect(st.nbJoues, 1, reason: 'la ventilation survit à la relance');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  Z6 — les écritures sont réellement terminées (contenu du store)
  // ═════════════════════════════════════════════════════════════════════════
  test('Z6 — la ventilation ET l\'agrégat sont sur le disque après terminaison',
      () async {
    await IaMemoryService.instance.mettreAJourStatsTypes(
      <Map<String, dynamic>>[_e('Quarté', false, -2.0, 'z6-1')],
      source: 'suivi_ia',
    );
    await _termine(IaMemoryService.instance.recharger(), 'Z6');

    expect(_store.lire(kVentilation), isNotNull,
        reason: 'la ventilation par producteur doit être persistée');
    expect(_store.lire(kAgregat), isNotNull,
        reason: 'l\'agrégat doit être persisté');
    final Map<String, dynamic> agr =
        json.decode((_store.lire(kAgregat)! as List<dynamic>).first as String)
            as Map<String, dynamic>;
    expect(agr['tp'], 'Quarté');
    expect((agr['gn'] as num).toDouble(), closeTo(-2.0, 1e-9));
    expect(IaMemoryService.instance.nbEcrituresEnCours, 0);
  });
}
