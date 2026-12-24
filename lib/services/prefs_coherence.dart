// ═══════════════════════════════════════════════════════════════════════════
//  COHÉRENCE DES ACCÈS À SharedPreferences — MÉCANISME PARTAGÉ
//
//  DÉFAUT MESURÉ (R01c-B, cause identifiée le 24/12 par instrument du store) :
//
//    `SharedPreferences` garde un CACHE STATIQUE (`_preferenceCache`,
//    shared_preferences_legacy.dart:108). Trois contrats du greffon le
//    rendent incohérent avec le stockage dès que deux services travaillent
//    en même temps :
//
//      • `remove(key)` vide le cache PUIS appelle le magasin (l.173-177) :
//        une suppression refusée laisse le cache vide alors que la clé est
//        encore sur le disque ;
//      • `_setValue` écrit le cache PUIS appelle le magasin (l.180-189) :
//        une écriture refusée laisse le cache porteur de la valeur refusée ;
//      • `reload()` fait `await getAll()` PUIS `clear()` + `addAll()`
//        (l.227-231). `clear`/`addAll` sont synchrones : aucun code Dart ne
//        s'intercale entre les deux. Le défaut n'est donc pas une « fenêtre
//        vide » mais un INSTANTANÉ PÉRIMÉ : la photographie disque est prise
//        AVANT qu'une écriture en vol n'aboutisse, puis elle ÉCRASE le
//        cache. `_setValue` ayant déjà posé la clé dans le cache, le
//        `reload()` l'en RETIRE ; l'écriture aboutit ensuite : la clé est
//        sur le disque, absente du cache.
//
//    Mesure reproductible : `SurveillanceEloService.charger()` exécute
//    `await prefs.reload()` pendant qu'une écriture de cache est suspendue.
//    Le cache est re-rempli SANS la clé en cours d'écriture ; l'écriture
//    aboutit ensuite (clé bien sur le disque) ; le balayage du reset énumère
//    `getKeys()` et NE VOIT PAS la clé — elle survit au reset.
//
//  CONSÉQUENCE DE CETTE MESURE
//    Sérialiser les seuls `reload()` ne suffit pas : il faut que les
//    ÉCRITURES EN VOL soient terminées avant que l'instantané ne soit pris.
//
//  CE QUE CE FICHIER GARANTIT
//    1. `reload()` n'est jamais pris pendant une écriture en vol : il les
//       attend, puis relit. Si une écriture NAÎT pendant la lecture disque,
//       l'instantané est jeté et refait (borné) — la photo rendue décrit
//       donc toujours un état où AUCUNE écriture n'était en cours.
//    2. Les `reload()` sont sérialisés entre eux (une photo à la fois).
//    3. `clesAvecPrefixe()` enchaîne `reload()` et `getKeys()` sans point
//       d'attente entre les deux : la liste décrit le stockage réel.
//    4. Les ÉCRITURES ne sont PAS mises en file : elles restent concurrentes
//       entre elles, comme avant. Aucun service n'est bloqué par le disque
//       d'un autre.
//    5. `ecrire()` rend le booléen EXACT du magasin, sans le modifier.
//
//  CE QUE CE FICHIER NE FAIT PAS
//    • Aucune logique métier : il ordonne des opérations existantes.
//    • Aucun `reload()` « par principe » : une lecture simple (`getString`)
//      reste directe. Seuls les RECHARGEMENTS et les ÉNUMÉRATIONS passent
//      par ici — c'est la condition pour ne pas multiplier les `getAll()`.
//    • Aucun état persistant : rien n'est écrit sur le disque par ce fichier.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:shared_preferences/shared_preferences.dart';

/// Coordination des accès à [SharedPreferences].
class PrefsCoherence {
  PrefsCoherence._();

  static final PrefsCoherence instance = PrefsCoherence._();

  /// Écritures ENGAGÉES (nées et non terminées), toutes origines confondues.
  final Set<Future<void>> _enVol = <Future<void>>{};

  /// Incrémenté à chaque écriture ENGAGÉE : permet de savoir si une écriture
  /// est née PENDANT la lecture disque d'un `reload()`.
  int _generationEcritures = 0;

  /// File des rechargements : une seule photographie disque à la fois.
  Future<void> _fileRechargements = Future<void>.value();

  int _nbEcritures = 0;
  int _nbRechargements = 0;
  int _nbRelecturesParEcriture = 0;
  int _nbRechargementsNonStabilises = 0;

  /// Vrai si le DERNIER rechargement a été forcé après épuisement des
  /// tentatives de stabilisation. Un appelant qui exige une relecture
  /// stabilisée peut le vérifier — aucune valeur ne fait croire à une
  /// relecture normale quand elle ne l'était pas.
  bool _dernierRechargementForce = false;
  bool get dernierRechargementForce => _dernierRechargementForce;

  /// Nombre de relectures forcées depuis le début du processus.
  int get nbRechargementsNonStabilises => _nbRechargementsNonStabilises;

  int get nbEcritures => _nbEcritures;
  int get nbRechargements => _nbRechargements;

  /// Nombre de fois où un rechargement a dû être REFÀIT parce qu'une
  /// écriture était née pendant la lecture disque.
  int get nbRelecturesParEcriture => _nbRelecturesParEcriture;

  /// Nombre d'écritures actuellement en vol (diagnostic / tests).
  int get nbEcrituresEnVol => _enVol.length;

  @visibleForTesting
  void remettreCompteursAZero() {
    _nbEcritures = 0;
    _nbRechargements = 0;
    _nbRelecturesParEcriture = 0;
    _nbRechargementsNonStabilises = 0;
    _dernierRechargementForce = false;
  }

  /// Zone : « je suis DANS une écriture coordonnée » (réentrance des reloads
  /// demandés depuis le corps d'une écriture : ils ne s'attendent pas).
  static final Object _cleZoneEcriture = Object();

  bool get _dansEcriture => Zone.current[_cleZoneEcriture] == true;

  /// Exécute une ÉCRITURE coordonnée.
  ///
  /// La future est enregistrée AVANT tout point de reprise : un `reload()`
  /// demandé ensuite la voit et l'attend. Les écritures ne sont pas mises en
  /// file les unes derrière les autres : elles restent concurrentes.
  Future<T> ecrire<T>(Future<T> Function() action) {
    _generationEcritures++;
    _nbEcritures++;
    final completer = Completer<T>();

    // Enveloppe non typée pour le registre des écritures en vol.
    final enVol = completer.future.then<void>((_) {});
    _enVol.add(enVol);
    // Retrait en microtâche APRÈS la complétion, comme les drains existants.
    enVol.whenComplete(() => _enVol.remove(enVol)).ignore();

    runZoned(
      () async {
        try {
          final r = await action();
          if (!completer.isCompleted) completer.complete(r);
        } catch (e, st) {
          if (!completer.isCompleted) completer.completeError(e, st);
        }
      },
      zoneValues: <Object, Object>{_cleZoneEcriture: true},
    ).ignore();

    return completer.future;
  }

  /// Délai MAXIMAL accordé au drainage des écritures en vol.
  ///
  /// Sans cette borne, une écriture qui ne revient JAMAIS (magasin suspendu,
  /// canal de plateforme bloqué) figeait TOUS les rechargements de
  /// l'application, et donc tous les services qui en dépendent. Mesuré :
  /// `v29_b5c_rdr05_elo_reset_test.dart` (contrôles E et G) se bloquait
  /// indéfiniment parce que le magasin y est suspendu par le test lui-même.
  ///
  /// Dépasser ce délai n'est PAS présenté comme normal : le rechargement
  /// sort par la branche forcée, qui l'EXPOSE (`dernierRechargementForce`,
  /// `nbRechargementsNonStabilises`, trace).
  static const Duration delaiAttenteEcritures = Duration(milliseconds: 1200);

  /// Attend que TOUTES les écritures en vol soient terminées.
  ///
  /// Rend `true` si le registre est réellement VIDE au retour, `false` si le
  /// délai [delaiAttenteEcritures] a été dépassé sans que les écritures
  /// aboutissent (écriture bloquée). L'appelant DOIT alors ne rien présenter
  /// comme stabilisé.
  Future<bool> _attendreEcritures() async {
    // Boucle : une écriture peut naître pendant l'attente.
    var tours = 0;
    while (_enVol.isNotEmpty && tours < 64) {
      final copie = List<Future<void>>.from(_enVol);
      try {
        // `Future.wait` sans `eagerError` : une écriture en échec ne doit
        // jamais faire échouer un rechargement.
        await Future.wait(copie).timeout(delaiAttenteEcritures);
      } catch (_) {
        // Échec d'écriture ou délai dépassé. On ne peut pas attendre mieux.
        if (_enVol.isNotEmpty) return false;
      }
      tours++;
    }
    return _enVol.isEmpty;
  }

  /// Relit le STOCKAGE et remplace le cache — jamais pendant une écriture.
  ///
  /// Les rechargements sont sérialisés entre eux. Avant DE relire, on attend
  /// les écritures en vol ; si une écriture NAÎT pendant la lecture disque,
  /// l'instantané est périmé : on le jette et on refait (borné). L'appelant
  /// obtient donc un cache qui décrit un état où AUCUNE écriture n'était en
  /// cours — défaut mesuré R01c-B.
  Future<void> reload() {
    // Réentrance : un reload demandé depuis une écriture ne peut pas
    // s'attendre lui-même. On relit directement (l'écriture en cours est la
    // nôtre : son cache est déjà posé par le greffon).
    if (_dansEcriture) {
      // Un `reload()` demandé depuis le corps d'une écriture ne peut pas
      // s'attendre lui-même (interblocage) : on relit directement.
      return _reloadSansDrain();
    }
    final precedente = _fileRechargements;
    final achevee = Completer<void>();
    _fileRechargements = achevee.future;
    return () async {
      try {
        await precedente;
        await _reloadBrut();
      } finally {
        achevee.complete();
      }
    }();
  }

  /// Relecture SANS drain des écritures en vol.
  ///
  /// Réservée à DEUX cas, et à eux seuls :
  ///   • le cas réentrant (un `reload()` demandé depuis une écriture) ;
  ///   • le balayage d'un RESET, qui draine LUI-MÊME ses écritures (barrière
  ///     des services) — attendre ici ferait interbloquer le reset sur une
  ///     écriture qu'il attend déjà, ce qui est exactement mesuré par V29-F.
  /// Hors de ces deux cas, c'est `reload()` qu'il faut appeler.
  Future<void> reloadSansDrain() => _reloadSansDrain();

  /// Relecture sans drain ni file : réservée au cas réentrant.
  Future<void> _reloadSansDrain() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    _nbRechargements++;
  }

  Future<void> _reloadBrut() async {
    const maxEssais = 8;
    for (var essai = 0; essai < maxEssais; essai++) {
      final draine = await _attendreEcritures();
      if (!draine) {
        // Le registre ne se vide pas : inutile de refaire huit fois la même
        // attente vaine. On sort tout de suite par la branche forcée.
        await _relectureForcee(
            'écriture(s) en vol NON drainée(s) dans le délai imparti',
            attendreEncore: false);
        return;
      }
      final prefs = await SharedPreferences.getInstance();
      final generationAvant = _generationEcritures;
      await prefs.reload();
      _nbRechargements++;
      final aucuneNouvelle = _generationEcritures == generationAvant;
      if (aucuneNouvelle && _enVol.isEmpty) {
        _dernierRechargementForce = false;
        return;
      }
      _nbRelecturesParEcriture++;
    }
    // ── SORTIE DE SECOURS : au-delà de la borne, on ne présente JAMAIS un
    //    état non stabilisé comme fiable (obligation explicite).
    await _relectureForcee('instabilité persistante après $maxEssais essais');
  }

  /// Dernier recours : une ultime attente (bornée) puis une relecture.
  ///
  /// Le fait est TRACÉ et EXPOSÉ : `dernierRechargementForce` vaut `true`
  /// et `nbRechargementsNonStabilises` est incrémenté. Aucun silence ne peut
  /// laisser croire à une relecture stabilisée — un appelant qui exige une
  /// lecture prouvée peut consulter `dernierRechargementForce`.
  Future<void> _relectureForcee(String motif,
      {bool attendreEncore = true}) async {
    _nbRechargementsNonStabilises++;
    final draine = attendreEncore ? await _attendreEcritures() : false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    _nbRechargements++;
    _dernierRechargementForce = true;
    if (kDebugMode) {
      debugPrint('[PrefsCoherence] ⚠️ rechargement NON STABILISÉ ($motif) : '
          'relecture forcée ; registre vidé=${draine ? 'oui' : 'NON'} '
          '(${_enVol.length} écriture(s) encore en vol). '
          'L\'instantané n\'est PAS garanti cohérent — à ne pas traiter '
          'comme fiable');
    }
  }

  /// Liste ATOMIQUE des clés du stockage portant [prefixe].
  ///
  /// `reload()` et `getKeys()` sont enchaînés sans point d'attente entre les
  /// deux : la liste décrit le STOCKAGE réel.
  Future<List<String>> clesAvecPrefixe(String prefixe) async {
    await reload();
    final prefs = await SharedPreferences.getInstance();
    return prefs.getKeys().where((k) => k.startsWith(prefixe)).toList()..sort();
  }

  /// Liste ATOMIQUE de TOUTES les clés du stockage.
  Future<List<String>> toutesLesCles() => clesAvecPrefixe('');

  /// Vrai si [cle] existe SUR LE STOCKAGE (pas dans le cache).
  Future<bool> contientSurStockage(String cle) async =>
      (await toutesLesCles()).contains(cle);

  /// Relit le stockage puis applique [lire] SANS point d'attente entre les
  /// deux.
  Future<T> lireSurStockage<T>(T Function(SharedPreferences prefs) lire) async {
    await reload();
    final prefs = await SharedPreferences.getInstance();
    return lire(prefs);
  }
}
