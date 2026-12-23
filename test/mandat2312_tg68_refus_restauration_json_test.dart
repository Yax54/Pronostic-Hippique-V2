// ═══════════════════════════════════════════════════════════════════════════
//  ★ MANDAT 23/12 — TG68 : LE BOOLÉEN JETÉ DANS `BackupService._restaurerGroupe`
//
//  QUESTION TRANCHÉE PAR L'EXÉCUTION
//  ─────────────────────────────────
//  `_restaurerGroupe()` exécute `await prefs.setXxx(...)` sans jamais consulter
//  le booléen rendu, puis incrémente `nbRestaurees++` INCONDITIONNELLEMENT.
//  Le verdict global du chemin JSON est `succes: echecOperationsInternes == null`
//  (backup_service.dart:3147) et `echecOperationsInternes` n'alimente cette
//  famille-là que par QuasiGros / PronosticResultats — JAMAIS par les groupes
//  `_restaurerGroupe`.
//
//  Si le magasin REFUSE une écriture sans lever (retour `false`), la
//  restauration annonce-t-elle quand même `succes: true` et compte-t-elle la
//  clé comme restaurée alors qu'elle n'a PAS été écrite ?
//
//  MONTAGE
//  ────────
//  Store en mémoire qui refuse (retour `false`, sans exception) l'écriture de
//  clés choisies. Contenu JSON « v9.0 » minimal, avec un groupe `profil`
//  portant une clé String refusée par le magasin.
//
//  ⚠️ AUCUNE formule, aucun seuil, aucun poids, aucune règle IA n'est touché.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

import 'package:pronostic_hippique/services/backup_service.dart';

/// Store en mémoire qui REFUSE (retour `false`, sans lever) certaines clés.
class _StoreRefuse extends SharedPreferencesStorePlatform {
  final Map<String, Object> valeurs = <String, Object>{};
  final Set<String> refusees = <String>{};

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
    return true;
  }
}

/// Clé refusée par le magasin (préfixe `flutter.` ajouté par le plugin).
const String kCleRefusee = 'tg68_cle_profil';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _StoreRefuse store;

  setUp(() {
    store = _StoreRefuse();
    SharedPreferencesStorePlatform.instance = store;
    SharedPreferences.resetStatic();
    BackupService.reinitialiserNomsPourTest();
  });

  test('TG68 — restauration JSON dont une écriture de groupe est REFUSÉE '
      '(retour false, sans exception) : ne doit ni compter la clé comme '
      'restaurée ni annoncer succes:true si elle n\'est pas écrite',
      () async {
    // Contenu « v9.0 » minimal, un seul groupe utile : `profil`.
    final Map<String, dynamic> contenu = <String, dynamic>{
      'appName': 'Pronostic Hippique',
      'version': '9.0',
      'dateBackup': DateTime(2026, 12, 23).toIso8601String(),
      'ia': <String, dynamic>{},
      'configIA': <String, dynamic>{},
      'paris': <String, dynamic>{},
      'alertes': <String, dynamic>{},
      'profil': <String, dynamic>{
        kCleRefusee: <String, dynamic>{'type': 'String', 'value': 'VALEUR_NEUVE'},
      },
      'widget': <String, dynamic>{},
    };

    // Le magasin refuse cette clé (retour `false`, AUCUNE exception).
    store.refusees.add('flutter.$kCleRefusee');

    final ImportResult res = await BackupService.instance
        .restaurerDepuisContenuPourTest(json.encode(contenu));

    // ignore: avoid_print
    print('[TG68] succes=${res.succes} | erreur=${res.erreur} | '
        'nbClesRestaurees=${res.nbClesRestaurees} | nbProfil=${res.nbProfil} | '
        'valeur disque=${store.valeurs['flutter.$kCleRefusee']}');

    final bool cleEcrite = store.valeurs['flutter.$kCleRefusee'] == 'VALEUR_NEUVE';
    expect(cleEcrite, isFalse,
        reason: 'le magasin a refusé : la clé n\'est PAS écrite');

    // ★ LES ASSERTIONS QUI MESURENT LE DÉFAUT :
    //   la clé n'a pas été écrite, elle ne doit donc PAS être comptée dans
    //   `nbProfil` ni dans `nbClesRestaurees`.
    expect(res.nbProfil, isNot(1),
        reason: '★ TG68 : une clé REFUSÉE ne peut pas être comptée comme '
            'restaurée (nbRestaurees++ inconditionnel)');

    // ★ Le verdict global ne doit PAS annoncer un succès.
    expect(res.succes, isFalse,
        reason: '★ TG68 : une écriture refusée interdit le faux succès');
    expect(res.erreur, isNotNull,
        reason: '★ TG68 : le motif du refus doit être nommé');
    expect(res.erreur, contains(kCleRefusee),
        reason: '★ TG68 : le motif doit citer la clé refusée');
  });
}
