// ═══════════════════════════════════════════════════════════════════════════
//  TG93 — R01c-B : LA RELECTURE EST-ELLE NÉCESSAIRE, ET PROTÈGE-T-ELLE LE
//  CACHE QUE LE BALAYAGE DU RESET UTILISE ?
// ═══════════════════════════════════════════════════════════════════════════
//
//  OBJET
//  ─────
//  `SurveillanceEloService.charger()` appelait `prefs.reload()` INCONDITIONNEL.
//  `reload()` = `getAll()` puis `clear()` + `addAll()` d'une PHOTOGRAPHIE
//  (shared_preferences_legacy.dart:227-232) : émis pendant qu'un reset efface,
//  il réinstalle dans le CACHE du greffon des clés déjà supprimées du disque.
//  `BackupService` balaie ensuite `prefs.getKeys()`, qui lit CE cache (l.111) :
//  la clé survit à un reset annoncé complet (R01c-B, v34…barriere_test l.506).
//
//  CE QUI EST MESURÉ ICI, SUR LES CHEMINS RÉELS UNIQUEMENT
//  ───────────────────────────────────────────────────────
//   • Aucun écrivain externe inventé : les refus viennent de
//     `SurveillanceEloService.reevaluer()` (setString refusé par le magasin),
//     seul point d'entrée d'écriture de la clé en production.
//   • T1 : hors refus, `charger()` n'émet PLUS AUCUNE relecture (c'est la
//     correction elle-même : le cache du greffon EST le disque).
//   • T2 : après un refus réel puis un succès, `charger()` relit le DISQUE.
//   • T3 : une relecture ÉCHOUÉE conserve le marqueur (aucun décompte) et la
//     lecture suivante — marqueur toujours armé — rend le contenu du disque.
//   • T4 : un refus survenu PENDANT la relecture n'est pas effacé par elle
//     (décompte de `couverts` seulement) : une relecture supplémentaire est
//     DUE, mesurée au journal du magasin.
//   • T5 : une relecture DÉJÀ ENGAGÉE (photo prise avant le reset) pendant un
//     reset complet : à la FIN des opérations concurrentes, le magasin ET le
//     cache du greffon (`getKeys()`) sont vides — c'est le point exigé par
//     l'arbitrage (« la garde protège le cache utilisé par le balayage »).
//   • T6 : refus de `remove` par la boucle `_toutesLesCles` du reset sur
//     `surveillance_elo_v1` : la clé survit sur le disque ; `charger()` ne
//     confond pas « effacée » et « effacement refusé ».
//
//  ⚠️ AUCUNE ligne de `lib/` n'est modifiée par ce fichier.
// ═══════════════════════════════════════════════════════════════════════════
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

import 'package:pronostic_hippique/services/backup_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/surveillance_elo_criteres.dart'
    show EtatEloCheval;
import 'package:pronostic_hippique/services/surveillance_elo_service.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';

/// Cheval ÉLIGIBLE (progression 75 > 60, 12 courses >= 5, rating 1620 > 1600).
const EtatEloCheval _eligible = EtatEloCheval(
  nom: 'CHEVAL TG93',
  discipline: 'TROT_ATTELE',
  rating: 1620.0,
  progressionMois: 75.0,
  nbCourses: 12,
);

/// Second cheval ÉLIGIBLE. Sert à provoquer une ÉCRITURE RÉELLE après un refus :
/// `reevaluer` avec exactement le même ensemble rend `inchange` et
/// `ecritureNecessaire == false`, donc n'écrit pas (prouvé par TG93-T2 ci-dessous).
const EtatEloCheval _eligible2 = EtatEloCheval(
  nom: 'CHEVAL TG93 BIS',
  discipline: 'TROT_ATTELE',
  rating: 1650.0,
  progressionMois: 78.0,
  nbCourses: 14,
);

/// Troisième cheval ÉLIGIBLE (refus pendant une relecture — TG93-T4).
const EtatEloCheval _eligible3 = EtatEloCheval(
  nom: 'CHEVAL TG93 TER',
  discipline: 'TROT_ATTELE',
  rating: 1680.0,
  progressionMois: 81.0,
  nbCourses: 16,
);

const String _kCle = SurveillanceEloService.kCleLogique;
const String _kCache = 'cache_reunions_24122026';

const String _kJsonValide = '{"v":1,"chevaux":[{"cle":"ANCIEN|TROT_ATTELE",'
    '"nom":"ANCIEN","disc":"TROT_ATTELE","rating":1700.0,"var":80.0,'
    '"nb":10,"idf":"","entree":"2026-12-20T10:00:00.000",'
    '"maj":"2026-12-20T10:00:00.000"}]}';

// ── Magasin contrôlable : refus ciblés + suspension de lecture ─────────────
//
//  `getAllWithParameters` prend sa PHOTOGRAPHIE au moment où l'appel arrive
//  PUIS se suspend : c'est exactement ce que fait le magasin réel, dont la
//  réponse est calculée avant que le `await` du greffon ne se résolve. La
//  relecture qui reprend après le reset réinstalle donc une photo PÉRIMÉE.
class _StoreSonde extends SharedPreferencesStorePlatform {
  final Map<String, Object> valeurs = <String, Object>{};
  final List<String> journal = <String>[];

  /// Clés (SANS préfixe) dont `setValue` et `remove` rendent `false`.
  final Set<String> refusees = <String>{};

  /// Si vrai, `getAllWithParameters` lève.
  bool jeterSurGetAll = false;

  /// Si vrai, `remove` lève (distinct du refus `false`).
  bool jeterSurRemove = false;

  Completer<void>? _entreeGetAll;
  Completer<void>? _verrouGetAll;

  /// Suspension de `getAllWithParameters` ARMÉE PAR UN REPÈRE EXTERNE : elle
  /// s'active sur un NUMÉRO de lecture (`surAxeGetAll`) et non sur « la
  /// prochaine ». Permet de cibler, par exemple, la 2e relecture de la boucle
  /// de stabilisation sans toucher au code de production.
  int? _suspendreAuxGetAll;
  int _compteurGetAll = 0;
  Completer<void>? _entreeSuspendue;
  Completer<void>? _verrouSuspendu;

  /// Mode « retenir CHAQUE lecture » : chaque `getAllWithParameters` complète
  /// [entreeLecture] puis attend [libererLecture]. Permet de cibler les
  /// relectures successives d'une boucle sans connaître leur nombre à l'avance.
  bool retenirChaqueLecture = false;
  Completer<void>? entreeLecture;
  Completer<void>? _verrouLecture;

  void activerRetenueDeChaqueLecture() {
    retenirChaqueLecture = true;
    entreeLecture = Completer<void>();
    _verrouLecture = Completer<void>();
  }

  void libererLecture() {
    final v = _verrouLecture;
    _verrouLecture = Completer<void>();
    entreeLecture = Completer<void>();
    if (v != null && !v.isCompleted) v.complete();
  }

  void desactiverRetenue() {
    retenirChaqueLecture = false;
    libererLecture();
  }

  /// Suspend la lecture de numéro [n] (1 = première lecture du témoin).
  Completer<void> armerSuspensionGetAllAu(int n) {
    _suspendreAuxGetAll = n;
    _compteurGetAll = 0;
    final entree = Completer<void>();
    _entreeSuspendue = entree;
    _verrouSuspendu = Completer<void>();
    return entree;
  }

  void libererSuspensionGetAllAu() {
    final v = _verrouSuspendu;
    _verrouSuspendu = null;
    _suspendreAuxGetAll = null;
    if (v != null && !v.isCompleted) v.complete();
  }

  @override
  Future<bool> clear() async {
    journal.add('CLEAR');
    valeurs.clear();
    return true;
  }

  @override
  Future<Map<String, Object>> getAll() async => getAllWithParameters(
      GetAllParameters(filter: PreferencesFilter(prefix: 'flutter.')));

  @override
  Future<Map<String, Object>> getAllWithParameters(
      GetAllParameters parameters) async {
    journal.add('GETALL');
    if (jeterSurGetAll) {
      throw StateError('magasin illisible (TG93)');
    }
    // PHOTOGRAPHIE prise ICI, avant toute suspension.
    final String prefix = parameters.filter.prefix;
    final Map<String, Object> photo = <String, Object>{
      for (final e in valeurs.entries)
        if (e.key.startsWith(prefix)) e.key: e.value,
    };
    if (retenirChaqueLecture) {
      final e = entreeLecture;
      final v = _verrouLecture;
      if (e != null && !e.isCompleted) e.complete();
      if (v != null) await v.future;
    }
    // Suspension PAR NUMÉRO (voir `armerSuspensionGetAllAu`).
    _compteurGetAll++;
    if (_suspendreAuxGetAll != null && _compteurGetAll == _suspendreAuxGetAll) {
      _suspendreAuxGetAll = null;
      final e = _entreeSuspendue;
      final v = _verrouSuspendu;
      if (e != null && !e.isCompleted) e.complete();
      if (v != null) await v.future;
    }
    final entree = _entreeGetAll;
    if (entree != null) {
      _entreeGetAll = null;
      final verrou = _verrouGetAll;
      if (!entree.isCompleted) entree.complete();
      if (verrou != null) await verrou.future;
    }
    return photo;
  }

  @override
  Future<bool> remove(String key) async {
    journal.add('REM $key');
    if (jeterSurRemove) {
      throw StateError('suppression impossible (TG93)');
    }
    if (refusees.contains(key.replaceFirst('flutter.', ''))) return false;
    valeurs.remove(key);
    return true;
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    journal.add('SET $key');
    if (refusees.contains(key.replaceFirst('flutter.', ''))) return false;
    valeurs[key] = value;
    return true;
  }

  /// Suspend la PROCHAINE lecture préfs. Rend le completer d'entrée.
  Completer<void> armerSuspensionGetAll() {
    final entree = Completer<void>();
    _entreeGetAll = entree;
    _verrouGetAll = Completer<void>();
    return entree;
  }

  void libererGetAll() {
    final v = _verrouGetAll;
    _verrouGetAll = null;
    _entreeGetAll = null;
    if (v != null && !v.isCompleted) v.complete();
  }

  void semer(String cle, Object valeur) => valeurs['flutter.$cle'] = valeur;
  bool contient(String cle) => valeurs.containsKey('flutter.$cle');
  Object? lire(String cle) => valeurs['flutter.$cle'];

  List<String> clesCache() => valeurs.keys
      .where((k) => k.startsWith('flutter.cache_reunions_'))
      .map((k) => k.replaceFirst('flutter.', ''))
      .toList()
    ..sort();

  int get nbGetAll => journal.where((l) => l == 'GETALL').length;
}

// ignore: library_private_types_in_public_api
late _StoreSonde store;

Future<void> _laisserProgresser([int tours = 80]) async {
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

/// Clés du CACHE du greffon (lecture du cache, comme le balayage du reset).
Future<List<String>> _clesDuCache() async {
  final prefs = await SharedPreferences.getInstance();
  return prefs
      .getKeys()
      .where((k) => k.startsWith('cache_reunions_'))
      .toList()
    ..sort();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    store = _StoreSonde();
    SharedPreferencesStorePlatform.instance = store;
    SharedPreferences.resetStatic();
    SurveillanceEloService.instance.viderListeNonPersistee();
    ZoneTurfService.viderCachePourResetComplet();
    DataRefreshService.instance.viderMemoirePourResetComplet();
    // Hygiène : consomme un éventuel marqueur laissé par un témoin précédent
    // (le singleton vit tout le processus, comme dans l'application).
    await SurveillanceEloService.instance.charger();
  });

  tearDown(() {
    store.libererGetAll();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T1 — HORS REFUS, AUCUNE RELECTURE N'EST ÉMISE
  // ═══════════════════════════════════════════════════════════════════════
  test('TG93-T1 — hors refus, charger() n\'émet AUCUNE relecture du stockage',
      () async {
    store.semer(_kCle, _kJsonValide);
    SharedPreferences.resetStatic();
    await SharedPreferences.getInstance(); // charge le cache initial

    final int avant = store.nbGetAll;
    final Map<String, ChevalSurveille> relu =
        await SurveillanceEloService.instance.charger();

    // ignore: avoid_print
    print('[TG93-T1] getAll avant=$avant apres=${store.nbGetAll} '
        'relu=${relu.length}');

    expect(relu.length, 1, reason: 'TÉMOIN : la liste du disque est bien lue');
    expect(store.nbGetAll, avant,
        reason: 'CORRECTION R01c-B : hors refus, le cache du greffon EST le '
            'disque — aucune relecture n\'est due. Avant la correction, '
            '`charger()` appelait `prefs.reload()` à CHAQUE lecture, y compris '
            'pendant le balayage du reset (défaut v34 l.506)');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T2 — APRÈS UN REFUS RÉEL, LA RELECTURE A BIEN LIEU
  // ═══════════════════════════════════════════════════════════════════════
  test('TG93-T2 — refus réel (setString) puis succès : charger() relit le '
      'DISQUE', () async {
    final SurveillanceEloService svc = SurveillanceEloService.instance;
    store.refusees.add(_kCle);

    final BilanSurveillance b1 = await svc.reevaluer(<EtatEloCheval>[_eligible]);
    expect(b1.ecritureNecessaire, isTrue, reason: 'TÉMOIN : écriture atteinte');
    expect(svc.nbRefuseesStockage, 1, reason: 'TÉMOIN : refus réel du magasin');
    expect(store.contient(_kCle), isFalse,
        reason: 'FAIT : rien n\'a été écrit sur le disque');

    // TÉMOIN de la sémantique : le MÊME ensemble est « inchangé » ⇒ aucune
    // écriture n'est tentée ⇒ l'overlay survit. C'est ce qui impose d'ajouter
    // un cheval pour obtenir une écriture réellement confirmée.
    store.refusees.remove(_kCle);
    final BilanSurveillance bInchange =
        await svc.reevaluer(<EtatEloCheval>[_eligible]);
    expect(bInchange.ecritureNecessaire, isFalse,
        reason: 'TÉMOIN : ensemble identique ⇒ inchange ⇒ pas d\'écriture');
    expect(svc.listeNonPersistee, isTrue,
        reason: 'TÉMOIN : l\'overlay n\'est levé que par une écriture CONFIRMÉE');

    // Un second cheval éligible force une écriture : acceptée, l'overlay tombe.
    await svc.reevaluer(<EtatEloCheval>[_eligible, _eligible2]);
    expect(svc.listeNonPersistee, isFalse,
        reason: 'FAIT : l\'écriture confirmée a vidé l\'état non persisté');

    final int avant = store.nbGetAll;
    final Map<String, ChevalSurveille> relu = await svc.charger();

    // ignore: avoid_print
    print('[TG93-T2] getAll +${store.nbGetAll - avant} relu=${relu.length}');

    expect(store.nbGetAll, avant + 1,
        reason: 'CORRECTION R01c-B : le marqueur de refus arme la relecture — '
            'elle a bien lieu, une fois');
    expect(relu.length, 2, reason: 'TÉMOIN : la liste écrite est relue');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T3 — RELECTURE ÉCHOUÉE : LE MARQUEUR EST CONSERVÉ
  // ═══════════════════════════════════════════════════════════════════════
  test('TG93-T3 — relecture en échec : marqueur CONSERVÉ, lecture suivante '
      'relit le disque', () async {
    final SurveillanceEloService svc = SurveillanceEloService.instance;
    store.semer(_kCle, _kJsonValide);
    SharedPreferences.resetStatic();
    await SharedPreferences.getInstance();

    // Refus réel, puis succès (2e cheval ⇒ écriture) → marqueur armé, overlay vidé.
    store.refusees.add(_kCle);
    await svc.reevaluer(<EtatEloCheval>[_eligible]);
    store.refusees.remove(_kCle);
    await svc.reevaluer(<EtatEloCheval>[_eligible, _eligible2]);
    expect(svc.listeNonPersistee, isFalse,
        reason: 'TÉMOIN : overlay levé par l\'écriture confirmée');

    // La relecture échoue.
    store.jeterSurGetAll = true;
    final int avant = store.nbGetAll;
    final Map<String, ChevalSurveille> echec = await svc.charger();
    // ignore: avoid_print
    print('[TG93-T3] sur échec : getAll +${store.nbGetAll - avant} '
        'rendu=${echec.length}');
    expect(store.nbGetAll, avant + 1,
        reason: 'TÉMOIN : la relecture a bien été tentée');
    expect(echec, isEmpty,
        reason: 'une liste dont on ne peut rien garantir n\'est pas publiée');

    // Le magasin redevient lisible : le marqueur doit TOUJOURS être armé.
    store.jeterSurGetAll = false;
    final int avant2 = store.nbGetAll;
    final Map<String, ChevalSurveille> relu = await svc.charger();
    // ignore: avoid_print
    print('[TG93-T3] apres echec : getAll +${store.nbGetAll - avant2} '
        'relu=${relu.length}');
    expect(store.nbGetAll, avant2 + 1,
        reason: 'CORRECTION : l\'échec de relecture ne décompte RIEN — le '
            'marqueur reste armé, donc la lecture suivante relit le disque');
    expect(relu.length, 3,
        reason: 'TÉMOIN : la liste du disque est enfin lue '
            '(ANCIEN semé + 2 chevaux écrits)');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T4 — UN REFUS SURVENU PENDANT LA RELECTURE N'EST PAS EFFACÉ PAR ELLE
  // ═══════════════════════════════════════════════════════════════════════
  test('TG93-T4 — refus pendant la relecture : le marqueur survit (compteur)',
      () async {
    final SurveillanceEloService svc = SurveillanceEloService.instance;
    store.semer(_kCle, _kJsonValide);
    SharedPreferences.resetStatic();
    await SharedPreferences.getInstance();

    store.refusees.add(_kCle);
    await svc.reevaluer(<EtatEloCheval>[_eligible]);
    store.refusees.remove(_kCle);
    await svc.reevaluer(<EtatEloCheval>[_eligible, _eligible2]);
    expect(svc.listeNonPersistee, isFalse,
        reason: 'TÉMOIN : overlay levé, marqueur de refus encore ARMÉ');

    final Completer<void> entree = store.armerSuspensionGetAll();
    final Future<Map<String, ChevalSurveille>> f = svc.charger();
    final bool engagee = await _attendreQue(() => entree.isCompleted);
    expect(engagee, isTrue,
        reason: 'GARDE DE PRÉCONDITION : la relecture est bien ENGAGÉE');

    // PENDANT la relecture : un refus réel, produit par le seul chemin
    // d'écriture de production (3e cheval éligible ⇒ écriture tentée).
    store.refusees.add(_kCle);
    final int refusAvant = svc.nbRefuseesStockage;
    final BilanSurveillance b =
        await svc.reevaluer(<EtatEloCheval>[_eligible, _eligible2, _eligible3]);
    expect(b.ecritureNecessaire, isTrue, reason: 'TÉMOIN : refus réel atteint');
    expect(svc.nbRefuseesStockage, refusAvant + 1,
        reason: 'TÉMOIN : un refus de plus est enregistré par le magasin');

    final int avant = store.nbGetAll;
    store.libererGetAll();
    await f;
    // ignore: avoid_print
    print('[TG93-T4] 1re relecture terminee, getAll=$avant');

    // Le refus survenu pendant la relecture a posé l'overlay (`_listeNonPersistee`) :
    // `charger()` rendrait l'état DEMANDÉ sans relire. On l'abandonne par l'API
    // RÉELLE prévue pour cela (reset, restauration), puis on mesure.
    expect(svc.listeNonPersistee, isTrue,
        reason: 'FAIT : le refus a posé l\'état demandé en RAM');
    svc.viderListeNonPersistee();
    store.refusees.remove(_kCle);
    final int avant2 = store.nbGetAll;
    await svc.charger();
    // ignore: avoid_print
    print('[TG93-T4] 2e lecture : getAll +${store.nbGetAll - avant2}');
    expect(store.nbGetAll, avant2 + 1,
        reason: 'CORRECTION : le compteur n\'est décrémenté que des refus '
            'RÉELLEMENT couverts. Un booléen remis à zéro aurait effacé ce '
            'refus-ci, laissant le cache pollué sans relecture armée');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T5 — RELECTURE DÉJÀ ENGAGÉE PENDANT UN RESET COMPLET
  // ═══════════════════════════════════════════════════════════════════════
  test('TG93-T5 — relecture engagée pendant le reset : magasin ET CACHE du '
      'greffon vides à la fin', () async {
    final SurveillanceEloService svc = SurveillanceEloService.instance;
    store.semer(_kCle, _kJsonValide);
    store.semer(_kCache, '[{"code":"R1"}]');
    SharedPreferences.resetStatic();
    await SharedPreferences.getInstance();

    // Marqueur armé par un refus RÉEL, puis écriture confirmée (overlay vidé).
    store.refusees.add(_kCle);
    await svc.reevaluer(<EtatEloCheval>[_eligible]);
    store.refusees.remove(_kCle);
    await svc.reevaluer(<EtatEloCheval>[_eligible, _eligible2]);
    expect(svc.listeNonPersistee, isFalse,
        reason: 'TÉMOIN : overlay levé, marqueur de refus encore ARMÉ');
    expect(store.contient(_kCache), isTrue, reason: 'FAIT : clé de cache semée');

    // La relecture s'engage : sa PHOTOGRAPHIE est prise AVANT le reset.
    final Completer<void> entree = store.armerSuspensionGetAll();
    final Future<Map<String, ChevalSurveille>> f = svc.charger();
    final bool engagee = await _attendreQue(() => entree.isCompleted);
    expect(engagee, isTrue,
        reason: 'GARDE DE PRÉCONDITION : la relecture est ENGAGÉE (photo prise)');

    // Reset complet PENDANT cette relecture.
    await BackupService.instance.reinitialiserComplet();
    await _laisserProgresser();

    // ignore: avoid_print
    print('[TG93-T5] pendant reset suspendu : '
        'store=${store.clesCache()} cache=${await _clesDuCache()}');
    expect(store.clesCache(), isEmpty,
        reason: 'CORRECTION R01c-B : le balayage a supprimé la clé SUR LE DISQUE');

    // La relecture périmée reprend MAINTENANT : son `addAll()` réinstalle la
    // photo d'avant le reset dans le CACHE du greffon.
    store.libererGetAll();
    await f;
    await _laisserProgresser(200);

    final List<String> cacheFinal = await _clesDuCache();
    // ignore: avoid_print
    print('[TG93-T5] FIN : store=${store.clesCache()} cache=$cacheFinal');

    expect(store.clesCache(), isEmpty,
        reason: 'le disque reste vide — aucune écriture ne ressuscite la clé');
    expect(cacheFinal, isEmpty,
        reason: 'EXIGENCE DE L\'ARBITRAGE : la garde doit protéger le CACHE que '
            'le balayage utilise (`prefs.getKeys()` lit le cache). La photo '
            'périmée a été réinstallée par le `reload()` déjà engagé ; la '
            'garde par génération la JETTE et REJOUE la relecture sur le '
            'stockage stabilisé, qui vide le cache');
    await svc.charger();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T6 — REFUS DE `remove` PAR LA BOUCLE `_toutesLesCles` DU RESET
  // ═══════════════════════════════════════════════════════════════════════
  test('TG93-T6 — remove refusé sur surveillance_elo_v1 au reset : la clé '
      'survit sur le disque et reste LUE', () async {
    final SurveillanceEloService svc = SurveillanceEloService.instance;
    store.semer(_kCle, _kJsonValide);
    store.semer(_kCache, '[{"code":"R1"}]');
    SharedPreferences.resetStatic();
    await SharedPreferences.getInstance();

    store.refusees.add(_kCle); // refus de suppression sur cette clé

    Object? erreur;
    try {
      await BackupService.instance.reinitialiserComplet();
    } catch (e) {
      erreur = e;
    }
    await _laisserProgresser(200);

    // ignore: avoid_print
    print('[TG93-T6] erreur=${erreur?.runtimeType} '
        'store=${store.contient(_kCle)} '
        'cache=${(await _clesDuCache())}');

    expect(erreur, isNotNull,
        reason: 'le reset ne s\'annonce JAMAIS complet si une clé survit');
    expect(store.contient(_kCle), isTrue,
        reason: 'FAIT : la clé survit sur le DISQUE (suppression refusée)');

    // `remove()` a vidé le CACHE avant le magasin (l.172-176) : la clé n'y est
    // plus alors que le disque la porte encore. `charger()` ne doit PAS
    // confondre « effacée » et « effacement refusé ».
    final Map<String, ChevalSurveille> relu = await svc.charger();
    // ignore: avoid_print
    print('[TG93-T6] relu=${relu.keys.toList()}');

    expect(relu.length, 1,
        reason: 'la lecture reflète le DISQUE : la surveillance n\'est pas '
            'silencieusement déclarée vide alors que la clé existe toujours');
    await svc.charger();
  });
  // ═══════════════════════════════════════════════════════════════════════
  //  T7 — GARANTIE 1 : UNE EXCEPTION DE RELECTURE AU RESET N'EST PAS AVALÉE
  //                 → LE RESET NE S'ANNONCE JAMAIS COMPLET À TORT
  // ═══════════════════════════════════════════════════════════════════════
  test('TG93-T7 — relecture du stockage en EXCEPTION au reset : le reset '
      'échoue, il ne s\'annonce pas complet', () async {
    store.semer(_kCle, _kJsonValide);
    store.semer(_kCache, '[{"code":"R1"}]');
    SharedPreferences.resetStatic();
    await SharedPreferences.getInstance();

    // L'exception est levée par la relecture UNIQUE que la correction a placée
    // en tête du callback d'effacement. C'est le seul chemin qui lit le stockage
    // à cet endroit : aucune autre lecture n'a lieu avant lui (les quatre
    // barrières sont fermées et leurs écritures drainées).
    store.jeterSurGetAll = true;

    Object? erreur;
    try {
      await BackupService.instance.reinitialiserComplet();
    } catch (e) {
      erreur = e;
    }
    await _laisserProgresser(200);
    store.jeterSurGetAll = false;

    // ignore: avoid_print
    print('[TG93-T7] erreur=${erreur.runtimeType} :: ${erreur.toString().split('\n').first}');

    expect(erreur, isA<StateError>(),
        reason: 'GARANTIE 1 : l\'exception de relecture entre dans l\'accumulateur '
            '`echecs` du MÊME callback, donc dans le StateError de fin. Sans '
            'cette propagation, le reset s\'annoncerait « complet » alors que '
            'la lecture du stockage réel a échoué — donc sans aucune garantie '
            'que toutes les clés ont été vues');
    expect(erreur.toString(), contains('INCOMPLET'),
        reason: 'GARANTIE 1 : le message est bien celui du reset incomplet');
    expect(erreur.toString(), contains('relecture_stockage'),
        reason: 'GARANTIE 1 : le motif dit QUELLE étape a échoué');
  });
  // ═══════════════════════════════════════════════════════════════════════
  //  T8 — GARANTIE 2 : ÉPUISEMENT DES QUATRE TENTATIVES DE STABILISATION
  //                   → AUCUN BLOCAGE, AUCUNE CARTE PRÉSENTÉE COMME FIABLE
  // ═══════════════════════════════════════════════════════════════════════
  test('TG93-T8 — génération instable aux 4 essais : sortie effective, '
      'carte VIDE, marqueur conservé', () async {
    final SurveillanceEloService svc = SurveillanceEloService.instance;
    store.semer(_kCle, _kJsonValide);
    SharedPreferences.resetStatic();
    await SharedPreferences.getInstance();

    // Marqueur ARMÉ par un refus RÉEL, puis écriture confirmée (overlay levé) :
    // c'est l'état exact dans lequel la boucle de stabilisation est atteinte.
    store.refusees.add(_kCle);
    await svc.reevaluer(<EtatEloCheval>[_eligible]);
    store.refusees.remove(_kCle);
    await svc.reevaluer(<EtatEloCheval>[_eligible, _eligible2]);
    expect(svc.listeNonPersistee, isFalse,
        reason: 'TÉMOIN : overlay levé, marqueur de refus encore ARMÉ');
    expect(svc.relectureRequise, isTrue,
        reason: 'TÉMOIN : une relecture est DUE');

    // La génération de la barrière de reset est AVANCÉE pendant CHACUNE des
    // quatre relectures (sans toucher au magasin : `executerResetComplet` sur un
    // corps vide incrémente la génération et ne lit aucun stockage). C'est
    // exactement « le stockage n'est pas stabilisé » du point de vue de la garde.
    final int base = store.nbGetAll;
    // CHAQUE lecture est retenue : on peut alors avancer la génération AVANT
    // que la boucle ne contrôle le résultat de la relecture (ce contrôle est
    // une microtâche qui s'exécute dès que l'`await reload()` est résolu).
    store.activerRetenueDeChaqueLecture();
    final Future<Map<String, ChevalSurveille>> f = svc.charger();

    for (int essai = 1; essai <= 4; essai++) {
      final Completer<void>? e = store.entreeLecture;
      final bool atteinte = await _attendreQue(() => e?.isCompleted ?? false);
      expect(atteinte, isTrue,
          reason: 'TÉMOIN : la relecture $essai a bien été atteinte');
      await DataRefreshService.instance.executerResetComplet(() async {});
      store.libererLecture();
      await _laisserProgresser();
    }
    store.desactiverRetenue();

    // ── La future DOIT se résoudre : aucun blocage, aucune attente circulaire.
    final Map<String, ChevalSurveille> rendu =
        await f.timeout(const Duration(seconds: 5),
            onTimeout: () => fail('GARANTIE 2 — BLOCAGE : `charger()` ne rend '
                'pas la main après les tentatives de stabilisation'));

    // ignore: avoid_print
    print('[TG93-T8] relectures=${store.nbGetAll - base} '
        'rendu=${rendu.length} relectureRequise=${svc.relectureRequise}');

    expect(store.nbGetAll - base, 4,
        reason: 'GARANTIE 2 : la boucle est BORNÉE — exactement 4 relectures, '
            'aucune boucle incontrôlée');
    expect(rendu, isEmpty,
        reason: 'GARANTIE 2 : après épuisement, AUCUNE carte n\'est publiée — '
            'surtout pas celle du cache (qui porte encore la clé périmée). '
            'Rendre la liste du cache la présenterait comme fiable à tort');
    expect(svc.relectureRequise, isTrue,
        reason: 'GARANTIE 2 : le marqueur est CONSERVÉ (aucun décompte sur un '
            'échec de stabilisation) — la relecture reste due');
  });
}
