// ═══════════════════════════════════════════════════════════════════════════
//  ★ MANDAT 23/12 — §4.1 SÉRIALISATION INTERZONES : TÉMOIN EXÉCUTABLE PERMANENT
//
//  OBJET DE CE FICHIER
//  ──────────────────
//  La chaîne `_chainePaireStats` est protégée par une garde d'IDENTITÉ DE ZONE
//  (`_zoneChainePaireStats`). Cette garde existe parce que la propagation d'une
//  `Future` est planifiée dans la zone de la future SOURCE : réutiliser une
//  chaîne armée dans une zone morte bloque définitivement (six timeouts
//  mesurés le 23/12, témoin `mandat2312_chaine_paire_cycle_de_vie_test.dart`).
//
//  QUESTION OUVERTE QUE CE FICHIER TRANCHE PAR L'EXÉCUTION
//  ──────────────────────────────────────────────────────
//  Quand la garde de zone RECRÉE la chaîne, deux chaînes indépendantes peuvent
//  coexister. Deux écritures concurrentes issues de DEUX ZONES VIVANTES ne
//  sont alors PLUS sérialisées. Ce fichier mesure ce que cela produit
//  réellement sur la paire ventilation / agrégat (`ia_stats_types_sources_v1`
//  et `ia_stats_types_v1`), sans supposer quoi que ce soit.
//
//  MOYENS D'OBSERVATION — AUCUNE TEMPORISATION ALÉATOIRE
//  ─────────────────────────────────────────────────────
//  Un store contrôlable (`_Store`) porte des PORTES DÉTERMINISTES : la première
//  écriture d'une clé demandée est mise en attente sur un `Completer` que le
//  test libère explicitement. L'entrelacement est donc PROVOQUÉ et REJOUABLE,
//  jamais obtenu par un `sleep`.
//
//  ⚠️ AUCUNE FORMULE, AUCUN SEUIL, AUCUN POIDS, AUCUNE GARANTIE FINANCIÈRE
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

import 'package:pronostic_hippique/services/coordination_restauration.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';

const String kAgregat    = 'ia_stats_types_v1';
const String kVentilation = 'ia_stats_types_sources_v1';
const String kPronostics = 'ia_pronostics_v2';

/// Porte déterministe : la PREMIÈRE écriture de la clé est mise en attente
/// jusqu'à ce que le test complète [sortie]. L'entrée est signalée par
/// [entree], ce qui rend l'entrelacement reproductible sans temporisation.
class _Porte {
  final Completer<void> entree = Completer<void>();
  final Completer<void> sortie = Completer<void>();
  bool prise = false;
}

/// Store contrôlable, avec refus d'écriture ET portes déterministes.
class _Store extends SharedPreferencesStorePlatform {
  final Map<String, Object> valeurs = <String, Object>{};
  final Set<String> refusees = <String>{};
  final Map<String, _Porte> portes = <String, _Porte>{};

  /// Nombre d'appels d'écriture reçus pour la clé de VENTILATION. C'est la
  /// mesure EXACTE de la sérialisation : si deux écritures entrent dans la
  /// section critique en même temps, le compteur atteint 2 alors que la
  /// première porte est encore fermée — ce que le défaut produisait.
  int appelsVentilation = 0;

  /// Contenus successivement écrits dans la clé de VENTILATION (ordre réel).
  final List<String> journalVentilation = <String>[];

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
    final _Porte? p = portes[key];
    if (p != null && !p.prise) {
      p.prise = true;
      if (!p.entree.isCompleted) p.entree.complete();
      await p.sortie.future;
    }
    valeurs.remove(key);
    return true;
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (key == 'flutter.$kVentilation') {
      appelsVentilation++;
      journalVentilation.add(value as String);
    }
    final _Porte? p = portes[key];
    if (p != null && !p.prise) {
      p.prise = true;
      if (!p.entree.isCompleted) p.entree.complete();
      await p.sortie.future;
    }
    if (refusees.contains(key)) return false;
    valeurs[key] = value;
    return true;
  }

  Object? lire(String cle) => valeurs['flutter.$cle'];
}

late _Store _store;

void _installerStore() {
  _store = _Store();
  SharedPreferencesStorePlatform.instance = _store;
  SharedPreferences.resetStatic();
}

/// Terminaison OBSERVÉE — un blocage doit être un ÉCHEC explicite du témoin,
/// jamais une attente silencieuse.
Future<T> _termine<T>(Future<T> f, String nom) {
  final Completer<T> c = Completer<T>();
  f.then((T v) => c.complete(v),
      onError: (Object e, StackTrace st) => c.completeError(e, st));
  return c.future.timeout(const Duration(seconds: 20),
      onTimeout: () => throw StateError('BLOQUÉ : $nom ne s\'est jamais terminé'));
}

/// Exécute [f] DANS une zone DONNÉE (vivante) et rend une future observable.
Future<T> _dansZone<T>(Zone zone, Future<T> Function() f) {
  final Completer<T> c = Completer<T>();
  zone.run(() {
    f().then((T v) => c.complete(v),
        onError: (Object e, StackTrace st) => c.completeError(e, st));
  });
  return c.future;
}

Map<String, dynamic> _e(String type, bool ok, double gain, String cle) =>
    <String, dynamic>{
      'typePari': type,
      'isCorrect': ok,
      'gainNet': gain,
      'cleIdentite': cle,
    };

/// Sources réellement présentes sur le disque dans la VENTILATION.
Map<String, dynamic> _ventilationDisque() {
  final Object? brut = _store.lire(kVentilation);
  if (brut == null) return <String, dynamic>{};
  final Map<String, dynamic> j =
      json.decode(brut as String) as Map<String, dynamic>;
  return (j['sources'] as Map<String, dynamic>?) ?? <String, dynamic>{};
}

/// Types ET gains réellement présents sur le disque dans l'AGRÉGAT.
Map<String, double> _agregatDisque() {
  final Object? brut = _store.lire(kAgregat);
  if (brut == null) return <String, double>{};
  final Map<String, double> out = <String, double>{};
  for (final dynamic l in brut as List<dynamic>) {
    final Map<String, dynamic> j =
        json.decode(l as String) as Map<String, dynamic>;
    out[j['tp'] as String] = (j['gn'] as num).toDouble();
  }
  return out;
}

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
  //  IZ1 — DEUX ZONES VIVANTES, ÉCRITURES CONCURRENTES
  //        La publication la plus récente ne doit pas être écrasée par la
  //        compensation d'une écriture plus ancienne restée en vol.
  // ═════════════════════════════════════════════════════════════════════════
  test(
      'IZ1 — deux zones vivantes : la compensation d\'une écriture ancienne '
      'n\'efface pas la publication plus récente', () async {
    // ── Amorce : une paire cohérente existe déjà sur le disque ────────────
    await _termine(
      IaMemoryService.instance.mettreAJourStatsTypes(
        <Map<String, dynamic>>[_e('Simple Gagnant', true, 1.0, 'amorce-1')],
        source: 'amorce',
      ),
      'IZ1 amorce',
    );
    expect(_ventilationDisque().containsKey('amorce'), isTrue,
        reason: 'la ventilation initiale doit être persistée');

    // ── Porte déterministe sur la clé de VENTILATION ──────────────────────
    final _Porte porte = _Porte();
    _store.portes['flutter.$kVentilation'] = porte;

    final Zone zoneA = Zone.current.fork(zoneValues: <Object, Object>{'z': 'A'});
    final Zone zoneB = Zone.current.fork(zoneValues: <Object, Object>{'z': 'B'});
    expect(identical(zoneA, zoneB), isFalse);

    // ── Écriture A : entre dans la chaîne, puis se suspend à l'écriture ───
    final Future<void> a = _dansZone(
      zoneA,
      () => IaMemoryService.instance.mettreAJourStatsTypes(
        <Map<String, dynamic>>[_e('Simple Placé', true, 2.0, 'a-1')],
        source: 'sourceA',
      ),
    );
    await porte.entree.future.timeout(const Duration(seconds: 20),
        onTimeout: () => throw StateError('A n\'est jamais entré dans l\'écriture'));

    // ── Écriture B : zone DIFFÉRENTE, pendant que A est en vol ────────────
    //
    //   ⚠️ ICI SE TROUVE LA DIFFÉRENCE ENTRE LES DEUX MONDES :
    //     · AVANT LE CORRECTIF (chaîne par zone) : B disposait de SA propre
    //       chaîne et se terminait PENDANT que A était suspendue — puis la
    //       compensation de A effaçait la contribution de B (défaut mesuré,
    //       `logs/iz1_avant_correctif.txt`).
    //     · APRÈS LE CORRECTIF (file FIFO globale) : B est réellement mise en
    //       attente derrière A. Elle ne PEUT pas se terminer avant que A ait
    //       rendu la main.
    final Future<void> b = _dansZone(
      zoneB,
      () => IaMemoryService.instance.mettreAJourStatsTypes(
        <Map<String, dynamic>>[_e('Simple Placé', true, 3.0, 'b-1')],
        source: 'sourceB',
      ),
    );
    bool bTerminee = false;
    unawaited(b.then((_) => bTerminee = true));
    // Laisse passer plusieurs tours de microtâches : B ne doit PAS progresser.
    for (int i = 0; i < 20; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(bTerminee, isFalse,
        reason: 'la sérialisation INTERZONES doit être réelle : B ne peut pas '
            'publier pendant que A est encore en vol');

    // ── Libération de A : elle rend la main, puis B s'exécute à son tour ──
    porte.sortie.complete();
    await _termine(a, 'IZ1 écriture A');
    await _termine(b, 'IZ1 écriture B');

    // ── VÉRIFICATION : la ventilation disque porte les DEUX contributions ──
    final Map<String, dynamic> ven = _ventilationDisque();
    expect(ven.containsKey('sourceB'), isTrue,
        reason: 'la contribution de B (publication la plus récente) ne doit '
            'pas être effacée par la compensation de A');
    expect(ven.containsKey('sourceA'), isTrue,
        reason: 'la contribution de A doit être présente ou abandonnée '
            'proprement — jamais produire une paire incohérente');
    expect(ven.containsKey('amorce'), isTrue);

    // ── Cohérence paire ↔ agrégat sur le disque ───────────────────────────
    final Map<String, double> agr = _agregatDisque();
    expect(agr['Simple Placé'], closeTo(5.0, 1e-9),
        reason: 'Simple Placé = A (2.0) + B (3.0)');
    expect(agr['Simple Gagnant'], closeTo(1.0, 1e-9));

    // ── Redémarrage simulé : la RAM relue = la ventilation du disque ──────
    IaMemoryService.instance.resetPourTest();
    SharedPreferences.resetStatic();
    await _termine(IaMemoryService.instance.recharger(), 'IZ1 relecture');

    final StatsTypePari st = IaMemoryService.instance.statsParType
        .firstWhere((StatsTypePari s) => s.typePari == 'Simple Placé');
    expect(st.nbJoues, 2,
        reason: 'après redémarrage, la contribution de B ne doit pas avoir '
            'disparu');
    expect(st.gainNet, closeTo(5.0, 1e-9));
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  IZ2 — ORDRE D'EXÉCUTION VOLONTAIREMENT INVERSÉ
  //        B (zone B) est mise en file AVANT A (zone A) : l'ordre effectif est
  //        la file, jamais la zone ni la future stockée. On vérifie que les
  //        deux travaillent l'une après l'autre, sans entrelacement, et que
  //        la séquence observée est bien FIFO.
  // ═════════════════════════════════════════════════════════════════════════
  test('IZ2 — ordre inversé : deux zones vivantes restent enfilees (FIFO)',
      () async {
    final Zone zoneA = Zone.current.fork(zoneValues: <Object, Object>{'z': 'A'});
    final Zone zoneB = Zone.current.fork(zoneValues: <Object, Object>{'z': 'B'});

    final _Porte porte = _Porte();
    _store.portes['flutter.$kVentilation'] = porte;

    // B part la PREMIÈRE (zone B) ; A part la SECONDE (zone A).
    final Future<void> b = _dansZone(
      zoneB,
      () => IaMemoryService.instance.mettreAJourStatsTypes(
        <Map<String, dynamic>>[_e('Tiercé', true, 4.0, 'iz2-b')],
        source: 'sourceB',
      ),
    );
    await porte.entree.future.timeout(const Duration(seconds: 20),
        onTimeout: () => throw StateError('B n\'est jamais entré dans l\'écriture'));

    // ── MESURE EXACTE DE L'ACCÈS CONCURRENT ────────────────────────────────
    //
    //   ⚠️ Un marqueur posé autour de `mettreAJourStatsTypes` ne mesure PAS la
    //   section critique : il est posé avant l'entrée en file. La seule mesure
    //   valable est le nombre d'ÉCRITURES de la clé de ventilation reçues par
    //   le store. B est bloquée à la porte (1re écriture prise) : si A entrait
    //   aussi dans la section, le compteur atteindrait 2 — exactement ce que
    //   produisait le défaut avant correction.
    final int appelsAvantA = _store.appelsVentilation;
    final Future<void> a = _dansZone(
      zoneA,
      () => IaMemoryService.instance.mettreAJourStatsTypes(
        <Map<String, dynamic>>[_e('Tiercé', true, 6.0, 'iz2-a')],
        source: 'sourceA',
      ),
    );

    // Laisse passer de nombreux tours : A ne doit PAS atteindre le store.
    for (int i = 0; i < 20; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(_store.appelsVentilation, appelsAvantA,
        reason: 'la sérialisation INTERZONES doit être effective : aucune '
            'écriture de A ne peut atteindre le store pendant que B est en vol');

    porte.sortie.complete();
    await _termine(b, 'IZ2 B');
    await _termine(a, 'IZ2 A');

    // Les deux écritures ont eu lieu, l'une APRÈS l'autre.
    //
    //   ⚠️ COMPTE EXACT : `appelsAvantA` est prélevé APRÈS que B a atteint le
    //   store (sa première écriture est donc DÉJÀ comptée). Il ne reste qu'UNE
    //   écriture à venir — celle de A. Le total attendu est donc
    //   `appelsAvantA + 1`, pas `+ 2` (ce qui compterait deux fois celle de B).
    expect(_store.appelsVentilation, appelsAvantA + 1,
        reason: 'les deux paires sont écrites, jamais entrelacées');
    expect(_store.journalVentilation.length, _store.appelsVentilation,
        reason: 'le journal est la trace exacte des écritures');
    // Aucune écriture n'a été perdue : la dernière contient les deux sources.
    final Map<String, dynamic> venFinal = _ventilationDisque();
    expect(venFinal.containsKey('sourceA'), isTrue);
    expect(venFinal.containsKey('sourceB'), isTrue);

    // Cohérence de la paire sur le disque : Tiercé = 4.0 + 6.0 = 10.0.
    final Map<String, double> agr = _agregatDisque();
    expect(agr['Tiercé'], closeTo(10.0, 1e-9),
        reason: 'les deux contributions doivent être publiées, aucune perdue');
    final Map<String, dynamic> ven = _ventilationDisque();
    expect(ven.containsKey('sourceA') && ven.containsKey('sourceB'), isTrue);

    // Redémarrage : la RAM relue = le disque.
    IaMemoryService.instance.resetPourTest();
    SharedPreferences.resetStatic();
    await _termine(IaMemoryService.instance.recharger(), 'IZ2 relecture');
    final StatsTypePari st = IaMemoryService.instance.statsParType
        .firstWhere((StatsTypePari s) => s.typePari == 'Tiercé');
    expect(st.nbJoues, 2);
    expect(st.gainNet, closeTo(10.0, 1e-9));
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  IZ3 — ÉCHEC D'ÉCRITURE, COMPENSATION ET REPRISE, ENTRE DEUX ZONES
  //        L'agrégat est refusé pour l'écriture A (zone A). La compensation
  //        (retour à `ventilationAvant`) ne doit pas écraser la publication
  //        de B (zone B), et la file doit reprendre ensuite.
  // ═════════════════════════════════════════════════════════════════════════
  test('IZ3 — refus disque, compensation, reprise : aucune publication plus '
      'récente n\'est écrasée', () async {
    await _termine(
      IaMemoryService.instance.mettreAJourStatsTypes(
        <Map<String, dynamic>>[_e('Simple Gagnant', true, 1.0, 'iz3-amorce')],
        source: 'amorce',
      ),
      'IZ3 amorce',
    );

    final Zone zoneA = Zone.current.fork(zoneValues: <Object, Object>{'z': 'A'});
    final Zone zoneB = Zone.current.fork(zoneValues: <Object, Object>{'z': 'B'});

    // L'AGRÉGAT est refusé pendant l'écriture de A.
    _store.refusees.add('flutter.$kAgregat');

    final _Porte porte = _Porte();
    _store.portes['flutter.$kVentilation'] = porte;

    final Future<void> a = _dansZone(
      zoneA,
      () => IaMemoryService.instance.mettreAJourStatsTypes(
        <Map<String, dynamic>>[_e('Simple Gagnant', false, -2.0, 'iz3-a')],
        source: 'sourceA',
      ),
    );
    await porte.entree.future.timeout(const Duration(seconds: 20),
        onTimeout: () => throw StateError('A n\'est jamais entré'));

    final Future<void> b = _dansZone(
      zoneB,
      () => IaMemoryService.instance.mettreAJourStatsTypes(
        <Map<String, dynamic>>[_e('Simple Gagnant', true, 3.0, 'iz3-b')],
        source: 'sourceB',
      ),
    );

    porte.sortie.complete();
    await _termine(a, 'IZ3 A');
    await _termine(b, 'IZ3 B');

    // B a été refusée elle aussi (l'agrégat est toujours refusé) : le disque
    // doit rester sur la DERNIÈRE PAIRE COHÉRENTE, sans résurrection ni
    // contribution fantôme.
    _store.refusees.remove('flutter.$kAgregat');

    final Map<String, dynamic> ven = _ventilationDisque();
    final Map<String, double> agr = _agregatDisque();

    // L'agrégat n'a pas été écrit pour A (refus) : il doit correspondre à la
    // ventilation, c.-à-d. que la compensation a remis la ventilation d'avant.
    expect(ven.containsKey('sourceA'), isFalse,
        reason: 'un refus de l\'agrégat doit ramener la ventilation à sa '
            'valeur précédente (aucune contribution fantôme)');
    expect(agr['Simple Gagnant'], closeTo(1.0, 1e-9),
        reason: 'l\'agrégat disque doit rester celui de la paire cohérente');

    // ── Contrôle de l'état RAM avant la reprise (contrat G6) ───────────────
    //
    //   Calcul manuel, contrat G6 : un refus de persistance n'annule pas le
    //   calcul. La RAM porte donc les TROIS contributions :
    //     amorce (1.0) + sourceA (−2.0) + sourceB (3.0) = 2.0
    final StatsTypePari ramAvant = IaMemoryService.instance.statsParType
        .firstWhere((StatsTypePari s) => s.typePari == 'Simple Gagnant');
    expect(ramAvant.nbJoues, 3,
        reason: 'G6 : la RAM conserve les calculs dont la persistance a été '
            'refusée (amorce + sourceA + sourceB)');
    expect(ramAvant.gainNet, closeTo(2.0, 1e-9),
        reason: '1.0 + (−2.0) + 3.0 = 2.0 en RAM');

    // ── Reprise : la file n'est pas cassée, l'écriture suivante passe ──────
    //
    //   ⚠️ JUSTIFICATION DE LA CORRECTION D'ATTENTE (5.0 → 9.0) :
    //   une publication RÉUSSIE écrit l'ÉTAT RAM COMPLET, pas seulement la
    //   nouvelle contribution (c'est le contrat existant : `_save()` écrit la
    //   ventilation entière). L'état RAM au moment de la reprise est
    //   amorce + sourceA + sourceB + reprise = 1.0 − 2.0 + 3.0 + 5.0 = 7.0.
    //   L'attente précédente (5.0) oubliait l'amorce et les deux contributions
    //   dont la persistance avait été refusée.
    _store.portes.remove('flutter.$kVentilation');
    await _termine(
      IaMemoryService.instance.mettreAJourStatsTypes(
        <Map<String, dynamic>>[_e('Simple Gagnant', true, 5.0, 'iz3-reprise')],
        source: 'reprise',
      ),
      'IZ3 reprise',
    );
    final Map<String, double> agr2 = _agregatDisque();
    expect(agr2['Simple Gagnant'], closeTo(7.0, 1e-9),
        reason: 'après la reprise, la publication reproduit l\'état RAM complet '
            ': 1.0 (amorce) − 2.0 (sourceA) + 3.0 (sourceB) + 5.0 (reprise)');
    expect(IaMemoryService.instance.paireStatsDivergente, isFalse);

    // ── Redémarrage : la RAM relue doit égaler le disque ───────────────────
    IaMemoryService.instance.resetPourTest();
    SharedPreferences.resetStatic();
    await _termine(IaMemoryService.instance.recharger(), 'IZ3 relecture');
    final StatsTypePari apresRedemarrage = IaMemoryService.instance.statsParType
        .firstWhere((StatsTypePari s) => s.typePari == 'Simple Gagnant');
    expect(apresRedemarrage.nbJoues, 4,
        reason: 'la ventilation persistée porte les quatre contributions');
    expect(apresRedemarrage.gainNet, closeTo(7.0, 1e-9));
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  IZ4 — CONTRE-ÉPREUVE PAR LE VÉRITABLE CHEMIN DE RESTAURATION
  //        Une période critique RÉELLE est ouverte (`suspendre()`), puis une
  //        écriture de paire est demandée DEPUIS le périmètre de restauration
  //        (zone forkeé par `ouvrirPerimetreDeRestauration`), concurremment à
  //        une écriture ordinaire. C'est le chemin de production : la file
  //        globale doit sérialiser les deux, quelle que soit la zone.
  // ═════════════════════════════════════════════════════════════════════════
  test('IZ4 — periode critique reelle : la paire reste serialisee entre la '
      'zone de restauration et une zone ordinaire', () async {
    final jeton = await CoordinationRestauration.instance
        .suspendre(motif: 'IZ4 contre-epreuve');

    await _termine(
      IaMemoryService.instance.mettreAJourStatsTypes(
        <Map<String, dynamic>>[_e('Couplé Gagnant', true, 1.0, 'iz4-amorce')],
        source: 'amorce',
      ),
      'IZ4 amorce',
    );

    final _Porte porte = _Porte();
    _store.portes['flutter.$kVentilation'] = porte;

    // Écriture 1 : DANS le périmètre de restauration (zone forkeé).
    final Future<void> dansPerimetre =
        CoordinationRestauration.instance.ouvrirPerimetreDeRestauration<void>(
      jeton: jeton,
      action: () => IaMemoryService.instance.mettreAJourStatsTypes(
        <Map<String, dynamic>>[_e('Couplé Gagnant', true, 2.0, 'iz4-restauration')],
        source: 'sourceRestauration',
      ),
    );
    await porte.entree.future.timeout(const Duration(seconds: 20),
        onTimeout: () =>
            throw StateError('la zone de restauration n\'est jamais entrée'));

    // Écriture 2 : zone ORDINAIRE, pendant que la première est en vol.
    final Future<void> ordinaire = _termine(
      IaMemoryService.instance.mettreAJourStatsTypes(
        <Map<String, dynamic>>[_e('Couplé Gagnant', true, 7.0, 'iz4-ordinaire')],
        source: 'sourceOrdinaire',
      ),
      'IZ4 ordinaire',
    );

    porte.sortie.complete();
    await _termine(dansPerimetre, 'IZ4 restauration');
    await ordinaire;

    CoordinationRestauration.instance.reparer(jeton);

    // ── COHORTE ATTENDUE : l'amorce appartient-elle à l'état valide ? ──────
    //
    //   DÉMONSTRATION AVANT CORRECTION D'ATTENTE (9.0 → 10.0) :
    //     · l'amorce écrite en tête de ce test est un producteur NOMMÉ
    //       `amorce`, réussie (aucune porte ni refus n'était posé à ce
    //       moment), donc PERSISTÉE ;
    //     · elle porte la clé d'identité `iz4-amorce`, DISTINCTE des deux
    //       autres (`iz4-restauration`, `iz4-ordinaire`) : la déduplication
    //       de `_recalculerStatsTypesDepuisLesSources` ne retire rien ;
    //     · elle n'est jamais remplacée : seules les sources
    //       `sourceRestauration` puis `sourceOrdinaire` sont réécrites, et
    //       l'héritage ciblé ne concerne que les types fournis par un
    //       producteur NOMMÉ (ici le type est fourni par trois producteurs
    //       nommés, l'amorce n'est pas dans `kSourceHeritage`) ;
    //     · elle est donc dans la DERNIÈRE PAIRE VALIDE et n'a pas été
    //       légitimement supprimée.
    //   L'agrégat doit donc payer : 1.0 (amorce) + 2.0 (restauration) +
    //   7.0 (ordinaire) = 10.0. L'attente précédente (9.0) omettait l'amorce.
    final Map<String, dynamic> ven = _ventilationDisque();
    expect(ven.containsKey('amorce'), isTrue,
        reason: 'l\'amorce appartient à la dernière paire valide : elle n\'a '
            'été ni remplacée ni supprimée');
    expect(ven.containsKey('sourceRestauration'), isTrue);
    expect(ven.containsKey('sourceOrdinaire'), isTrue);

    final Map<String, double> agr = _agregatDisque();
    expect(agr['Couplé Gagnant'], closeTo(10.0, 1e-9),
        reason: '1.0 (amorce, légitime) + 2.0 (restauration) + 7.0 (ordinaire) '
            '= 10.0 : la sérialisation tient entre la zone de restauration et '
            'la zone ordinaire, et l\'amorce n\'est pas perdue');
  });
}
