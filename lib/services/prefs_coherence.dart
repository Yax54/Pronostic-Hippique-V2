// ═══════════════════════════════════════════════════════════════════════════
//  COHÉRENCE DES ACCÈS À SharedPreferences — MÉCANISME PARTAGÉ
//
//  DÉFAUT MESURÉ (R01c-B, mesuré le 24/12/2026, cause identifiée le 24/12) :
//
//    `SharedPreferences` garde un CACHE STATIQUE (`_preferenceCache`,
//    shared_preferences_legacy.dart:108). Trois contrats du greffon le
//    rendent incohérent avec le stockage dès que deux services travaillent
//    en même temps :
//
//      • `remove(key)` vide le cache PUIS appelle le magasin
//        (l.173-177) : une suppression refusée laisse le cache vide alors
//        que la clé est encore sur le disque ;
//      • `_setValue` écrit le cache PUIS appelle le magasin (l.180-189) :
//        une écriture refusée laisse le cache porteur de la valeur refusée ;
//      • `reload()` fait `await getAll()` PUIS `clear()` + `addAll()`
//        (l.227-231). `clear`/`addAll` sont synchrones : entre les deux,
//        aucun code Dart ne s'intercale. Le défaut n'est donc PAS une
//        « fenêtre vide » — c'est un INSTANTANÉ PÉRIMÉ : la photographie
//        disque est prise AVANT qu'une écriture en vol n'aboutisse, puis
//        elle ÉCRASE le cache. `_setValue` ayant déjà posé la clé dans le
//        cache (l.180-189), le `reload()` l'en RETIRE ; l'écriture aboutit
//        ensuite : la clé est sur le disque, absente du cache.
//
//    Mesure reproductible : `SurveillanceEloService.charger()` exécute
//    `await prefs.reload()` pendant qu'une écriture de cache est suspendue.
//    Le cache est re-rempli SANS la clé en cours d'écriture ; l'écriture
//    aboutit ensuite (clé bien sur le disque) ; le balayage du reset énumère
//    `getKeys()` et NE VOIT PAS la clé — elle survit au reset.
//
//    CONSÉQUENCE DE CETTE MESURE : sérialiser les seuls `reload()` ne
//    suffit pas. Il faut que l'écriture en vol soit TERMINÉE avant que
//    l'instantané ne soit pris — donc que les ÉCRITURES entrent dans la
//    même file que les rechargements. C'est le rôle de `ecrire()`.
//
//  CE QUE CE FICHIER GARANTIT
//
//    1. SÉRIALISATION : lectures-rechargements, écritures, suppressions et
//       énumérations passent par UNE file unique. Une énumération ne peut
//       plus s'exécuter pendant le `clear()` d'un `reload()`, ni entre le
//       cache et le magasin d'une écriture.
//    2. ATOMICITÉ DE L'ÉNUMÉRATION : `clesAvecPrefixe()` fait
//       `reload()` + `getKeys()` DANS LA MÊME SECTION, sans point d'attente
//       entre les deux : la liste rendue décrit le stockage réel, jamais un
//       cache en cours de reconstruction.
//    3. DRAIN DES ÉCRITURES ENGAGÉES : une écriture passée par `ecrire()`
//       est attendue par le `reload()` suivant. Un rechargement ne peut donc
//       pas photographier un état antérieur à une écriture déjà acceptée.
//    4. REFUS VISIBLES : `ecrire()` rend le booléen du magasin sans le
//       modifier ; les appelants continuent d'en faire ce qu'ils doivent.
//
//  CE QUE CE FICHIER NE FAIT PAS — et pourquoi
//
//    • Il ne remplace AUCUNE logique métier : il ne fait qu'ordonner des
//      opérations déjà existantes sur le même objet `SharedPreferences`.
//    • Il n'ajoute pas de `reload()` « par principe » : une lecture simple
//      (`getString`) hors section reste directe, comme avant. Seules les
//      ÉNUMÉRATIONS et les RECHARGEMENTS passent par ici, parce qu'eux
//      seuls voient un cache partiellement reconstruit. C'est la condition
//      pour ne pas multiplier les `getAll()` disque.
//    • Il ne crée aucun état persistant : rien n'est écrit sur le disque
//      par ce fichier.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:shared_preferences/shared_preferences.dart';

/// File unique d'accès coordonnés à [SharedPreferences].
///
/// Une seule instance (`instance`) par processus. Toutes les sections sont
/// exécutées l'une après l'autre, dans l'ordre d'arrivée.
class PrefsCoherence {
  PrefsCoherence._();

  static final PrefsCoherence instance = PrefsCoherence._();

  /// Chaîne d'exécution : la section suivante ne démarre qu'après la
  /// résolution (succès OU échec) de la précédente.
  Future<void> _file = Future<void>.value();

  int _nbSections = 0;
  int _nbRechargements = 0;
  int _nbEcritures = 0;

  /// Compteurs de diagnostic (témoins de couverture des tests).
  int get nbSections => _nbSections;
  int get nbRechargements => _nbRechargements;
  int get nbEcritures => _nbEcritures;

  /// Remet les compteurs à zéro. N'affecte aucune opération en vol.
  @visibleForTesting
  void remettreCompteursAZero() {
    _nbSections = 0;
    _nbRechargements = 0;
    _nbEcritures = 0;
  }

  /// Marqueur de zone : « ce code s'exécute DÉJÀ dans une section ».
  ///
  /// Sans lui, une section qui en appellerait une autre (par exemple
  /// `ecrire()` appelant `section()` en interne) attendrait sa propre fin :
  /// interblocage. Le marqueur rend la coordination RÉENTRANTE : une
  /// imbrication s'exécute directement, puisqu'elle est déjà exclusive.
  static final Object _cleZone = Object();

  /// Vrai si le code courant tourne déjà dans une section coordonnée.
  bool get estDansSection => Zone.current[_cleZone] == true;

  /// Exécute [action] en EXCLUSIVITÉ sur les prefs.
  ///
  /// Aucune autre section ne s'intercale : ni écriture, ni suppression, ni
  /// rechargement, ni énumération. [action] reçoit l'instance courante.
  ///
  /// Une exception de [action] est propagée à son appelant SANS casser la
  /// file : la section suivante s'exécute normalement.
  Future<T> section<T>(
      Future<T> Function(SharedPreferences prefs) action) async {
    // Réentrance : déjà exclusif, donc exécution directe.
    if (estDansSection) {
      final prefs = await SharedPreferences.getInstance();
      return action(prefs);
    }

    final precedente = _file;
    final achevee = Completer<void>();
    // La file attend la fin de CE travail (pas de son résultat).
    _file = achevee.future;

    try {
      await precedente;
      _nbSections++;
      final prefs = await SharedPreferences.getInstance();
      return await runZoned(
        () => action(prefs),
        zoneValues: <Object, Object>{_cleZone: true},
      );
    } finally {
      achevee.complete();
    }
  }

  /// Relit le STOCKAGE et remplace le cache — opération atomique.
  ///
  /// C'est le seul moyen fiable de voir l'état réel : le cache peut être
  /// amputé (reload concurrent) ou mensonger (écriture refusée).
  Future<void> reload() => section<void>((prefs) async {
        await prefs.reload();
        _nbRechargements++;
      });

  /// Écrit (ou supprime) sous coordination.
  ///
  /// Rend le booléen EXACT du magasin : `false` = refus, la clé n'est pas
  /// durable. Le cache du greffon a déjà été modifié par le greffon lui-même
  /// (contrat du paquet) — c'est à l'appelant de décider s'il doit
  /// resynchroniser (`reload()`).
  Future<bool> ecrire(Future<bool> Function(SharedPreferences prefs) action) =>
      section<bool>((prefs) async {
        _nbEcritures++;
        return action(prefs);
      });

  /// Liste ATOMIQUE des clés du stockage portant [prefixe].
  ///
  /// `reload()` et `getKeys()` sont dans la même section, sans point
  /// d'attente entre les deux. Le résultat décrit donc le STOCKAGE réel, et
  /// jamais un cache en cours de reconstruction par un rechargement
  /// concurrent — défaut mesuré R01c-B.
  Future<List<String>> clesAvecPrefixe(String prefixe) =>
      section<List<String>>((prefs) async {
        await prefs.reload();
        _nbRechargements++;
        final cles = prefs.getKeys().where((k) => k.startsWith(prefixe)).toList()
          ..sort();
        return cles;
      });

  /// Liste ATOMIQUE de TOUTES les clés du stockage.
  Future<List<String>> toutesLesCles() => clesAvecPrefixe('');

  /// Vrai si [cle] existe SUR LE STOCKAGE (pas dans le cache).
  Future<bool> contientSurStockage(String cle) async =>
      (await toutesLesCles()).contains(cle);

  /// Relit le stockage puis applique [lire] DANS la même section.
  ///
  /// Sert aux lectures qui doivent être décidées sur la base du disque
  /// (arbitrage « la clé est-elle encore là ? »), pas à chaque lecture
  /// ordinaire.
  Future<T> lireSurStockage<T>(T Function(SharedPreferences prefs) lire) =>
      section<T>((prefs) async {
        await prefs.reload();
        _nbRechargements++;
        return lire(prefs);
      });
}
