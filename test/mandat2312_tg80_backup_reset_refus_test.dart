// ═══════════════════════════════════════════════════════════════════════════
//  ★ AUDIT 24/12 — TG80 : refus d'écriture dans `BackupService`
//
//  SITES COUVERTS (classification du 24/12, logs/classification_77_*)
//    n°19  backup_service :: _restaurerPronostics L1560   (purge du format
//          écarté : `remove(autre)` dont le booléen était jeté)
//    n°22  backup_service :: reinitialiserIA()    L3652  (boucle remove)
//    n°23  backup_service :: reinitialiserParis() L4356  (boucle remove)
//    n°24  backup_service :: reinitialiserAlertes() L4370 (boucle remove)
//
//  DÉFAUT MESURÉ AVANT CORRECTION
//  ──────────────────────────────
//  `SharedPreferences.remove()` rend un `bool` : `false` = le magasin a
//  REFUSÉ, sans lever. Les quatre sites ignoraient ce booléen. Conséquences :
//    · n°19 — la clé du format NON retenu survivait au disque ; au chargement
//      suivant les deux formats coexistent et le format écarté (potentiellement
//      périmé) redevient candidat : donnée périmée exploitable ;
//    · n°22/23/24 — reset PARTIEL SILENCIEUX : des clés IA / paris / alertes
//      survivaient pendant que le reset s'annonçait réussi.
//
//  CONTRAT EXISTANT RÉUTILISÉ (aucun mécanisme nouveau)
//  ────────────────────────────────────────────────────
//  `reinitialiserComplet()` consultait DÉJÀ le booléen de chaque `remove` et
//  levait une `StateError` nommant les clés survivantes. Les trois resets
//  sélectifs appliquent désormais le MÊME contrat via `_retirerClesOuSignaler`,
//  et le refus de purge pronostics alimente l'accumulateur EXISTANT
//  `echecOperationsInternes` (paramètre `refus` de `_restaurerPronostics`).
//
//  ⚠️ AUCUNE clé, aucun ordre d'écriture, aucun poids, aucune formule touchée.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/backup_service.dart';

import 'support/store_refuseur.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late StoreRefuseur store;

  setUp(() {
    store = installerStoreRefuseur();
    BackupService.reinitialiserNomsPourTest();
  });

  test('TG80-a — reinitialiserIA() avec un retrait REFUSÉ : la clé survit ET '
      'le refus est signalé (jamais un reset partiel muet)', () async {
    store.valeurs['flutter.ia_poids_v3'] = '{"poids":1}';
    store.valeurs['flutter.ia_journal_v2'] = '[]';
    store.refuser(<String>['ia_poids_v3']);

    Object? leve;
    try {
      await BackupService.instance.reinitialiserIA();
    } catch (e) {
      leve = e;
    }

    final bool poidsSurvit = store.contient('ia_poids_v3');
    final bool journalEfface = !store.contient('ia_journal_v2');

    // ignore: avoid_print
    print('[TG80-a] poidsSurvit=$poidsSurvit | journalEfface=$journalEfface | '
        'exception=${leve != null} | cles=${BackupService.instance.dernieresClesRefusees}');

    // 1. Le magasin a refusé : la clé est toujours là.
    expect(poidsSurvit, isTrue,
        reason: '★ TG80 : un retrait refusé laisse la clé sur le disque');
    // 2. La boucle ne s'arrête PAS au premier refus : les autres clés sont
    //    bien effacées (diagnostic complet, aucune écriture supprimée).
    expect(journalEfface, isTrue,
        reason: 'la boucle parcourt TOUTES les clés même après un refus');
    // 3. Le refus est SIGNALÉ (jamais un succès muet).
    expect(leve, isA<StateError>(),
        reason: '★ TG80 : un reset partiel doit être signalé, jamais annoncé réussi');
    expect(leve.toString(), contains('ia_poids_v3'),
        reason: '★ TG80 : le motif nomme la clé survivante');
    expect(BackupService.instance.dernieresClesRefusees, contains('ia_poids_v3'));
  });

  test('TG80-b — reinitialiserParis() : retrait refusé signalé', () async {
    store.valeurs['flutter.user_predictions_v2'] = '[]';
    store.refuser(<String>['user_predictions_v2']);

    Object? leve;
    try {
      await BackupService.instance.reinitialiserParis();
    } catch (e) {
      leve = e;
    }

    // ignore: avoid_print
    print('[TG80-b] pariSurvit=${store.contient('user_predictions_v2')} | '
        'exception=${leve != null}');

    expect(store.contient('user_predictions_v2'), isTrue);
    expect(leve, isA<StateError>());
  });

  test('TG80-c — reinitialiserAlertes() : retrait refusé signalé', () async {
    store.valeurs['flutter.alert_config_v2'] = '{}';
    store.valeurs['flutter.hippique_favorites_v1'] = '[]';
    store.refuser(<String>['alert_config_v2']);

    Object? leve;
    try {
      await BackupService.instance.reinitialiserAlertes();
    } catch (e) {
      leve = e;
    }

    // ignore: avoid_print
    print('[TG80-c] configSurvit=${store.contient('alert_config_v2')} | '
        'favorisEffaces=${!store.contient('hippique_favorites_v1')} | '
        'exception=${leve != null}');

    expect(store.contient('alert_config_v2'), isTrue);
    expect(store.contient('hippique_favorites_v1'), isFalse,
        reason: 'les autres clés du groupe sont bien retirées');
    expect(leve, isA<StateError>());
  });

  test('TG80-d — restauration : la purge REFUSÉE du format écarté est '
      'signalée (les deux formats ne peuvent pas coexister en silence)',
      () async {
    // Contenu minimal portant UNIQUEMENT le format gzip → le format JSON
    // (« autre ») doit être purgé. On refuse ce retrait.
    final Map<String, dynamic> contenu = <String, dynamic>{
      'appName': 'Pronostic Hippique',
      'version': '9.0',
      'dateBackup': DateTime(2026, 12, 24).toIso8601String(),
      'ia': <String, dynamic>{
        'ia_pronostics_v2_gz': <String, dynamic>{
          'type': 'String',
          'value': 'H4sIAAAAAAAAA6tWKkktLlGyUqoGAFQ9Z5kCAAAA',
        },
      },
      'configIA': <String, dynamic>{},
      'paris': <String, dynamic>{},
      'alertes': <String, dynamic>{},
      'profil': <String, dynamic>{},
      'widget': <String, dynamic>{},
    };

    store.refuser(<String>['ia_pronostics_v2']);

    final ImportResult res = await BackupService.instance
        .restaurerDepuisContenuPourTest(json.encode(contenu));

    // ignore: avoid_print
    print('[TG80-d] succes=${res.succes} | erreur=${res.erreur}');

    // Le refus de purge ne peut pas rester silencieux : le verdict porte le motif.
    expect(res.succes, isFalse,
        reason: '★ TG80 : une purge refusée doit interdire le faux succès');
    expect(res.erreur, contains('ia_pronostics_v2'),
        reason: '★ TG80 : le motif nomme la clé non purgée');
  });
}
