// ═══════════════════════════════════════════════════════════════════════════
//  ★ AUDIT EXHAUSTIF 23/12 — HARNAIS PARTAGÉ : STORE QUI REFUSE LES ÉCRITURES
//
//  ⚠️ FICHIER DE TEST UNIQUEMENT. Il ne modifie AUCUNE ligne de `lib/`.
//
//  POURQUOI CE FICHIER EXISTE
//  ───────────────────────────
//  La cause générale « booléen de `SharedPreferences.setXxx` jeté » est
//  démontrée (TG67, TG68, TG69). Les contre-épreuves des sites suivants
//  partagent le MÊME besoin : un magasin qui REFUSE certaine(s) clé(s) en
//  rendant `false` SANS lever — ce que `setMockInitialValues` ne sait pas
//  faire.
//
//  Ce harnais évite de réécrire un faux store par témoin (cf. consigne
//  « réutiliser les stores contrôlables, mutualiser les contre-épreuves »).
//
//  ⚠️ PIÈGE MESURÉ (G6-E) : `SharedPreferences` garde un CACHE STATIQUE. Pour
//     simuler un vrai redémarrage il faut, dans cet ordre :
//         service.viderMemoirePourResetComplet();  // (si le service en a un)
//         SharedPreferences.resetStatic();        // cache du greffon
//         await service.charger();                // relecture depuis le disque
//     Sans `resetStatic()`, la relecture lit le cache pollué par le refus.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

/// Magasin en mémoire dont on peut REFUSER l'écriture de clés choisies.
///
/// Refus = retour `false`, SANS exception : c'est exactement ce que fait le
/// magasin réel quand l'écriture n'est pas acceptée.
class StoreRefuseur extends SharedPreferencesStorePlatform {
  StoreRefuseur({Map<String, Object>? initial}) {
    if (initial != null) {
      for (final e in initial.entries) {
        valeurs[e.key.startsWith('flutter.') ? e.key : 'flutter.${e.key}'] =
            e.value;
      }
    }
  }

  final Map<String, Object> valeurs = <String, Object>{};
  final Set<String> refusees = <String>{};

  /// ★ BLOC 3 / LOT 3 — A13 : COMPTEUR D'ÉCRITURES ACCEPTÉES.
  ///
  ///   Nécessaire pour prouver qu'un « Annuler » n'écrit RIEN : comparer le
  ///   contenu ne suffirait pas (une écriture des mêmes valeurs laisserait le
  ///   disque identique). Ce compteur rend le nombre d'écritures réellement
  ///   ACCEPTÉES par le magasin ; une écriture refusée n'est pas comptée.
  int ecrituresAcceptees = 0;

  /// Refuse l'écriture (et la suppression) des clés nommées, SANS suffixe
  /// `flutter.`. Rend le magasin pour un usage concis.
  StoreRefuseur refuser(List<String> cles) {
    for (final c in cles) {
      refusees.add(c.startsWith('flutter.') ? c : 'flutter.$c');
    }
    return this;
  }

  /// Cesse de refuser les clés nommées.
  void accepter(List<String> cles) {
    for (final c in cles) {
      refusees.remove(c.startsWith('flutter.') ? c : 'flutter.$c');
    }
  }

  /// Vrai si la clé est réellement présente sur le magasin.
  bool contient(String cle) =>
      valeurs.containsKey(cle.startsWith('flutter.') ? cle : 'flutter.$cle');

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
      for (final e in valeurs.entries)
        if (e.key.startsWith(prefix)) e.key: e.value,
    };
  }

  @override
  Future<bool> remove(String key) async {
    if (refusees.contains(key)) return false;
    valeurs.remove(key);
    return true;
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (refusees.contains(key)) return false;
    valeurs[key] = value;
    ecrituresAcceptees++;
    return true;
  }
}

/// Installe le store comme magasin global du greffon (cache statique vidé).
StoreRefuseur installerStoreRefuseur({Map<String, Object>? initial}) {
  final s = StoreRefuseur(initial: initial);
  SharedPreferences.resetStatic();
  SharedPreferencesStorePlatform.instance = s;
  return s;
}

/// Simule un REDÉMARRAGE : le cache statique du greffon est vidé, de sorte que
/// la prochaine `SharedPreferences.getInstance()` relise le stockage réel.
void simulerRedemarrage() => SharedPreferences.resetStatic();
