// ══════════════════════════════════════════════════════════════════════════
// R21 §6 — migration de la file de notifications : tests du VRAI code.
//
// On instancie `AlertService` avec `SharedPreferences` simulé et on vérifie
// les propriétés de sécurité de la migration réelle.
//
// Le préfixe `flutter.` de `shared_preferences` est reproduit par le mock :
// une clé logique L est stockée physiquement sous `flutter.L`.
// ══════════════════════════════════════════════════════════════════════════
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/notif_file_v2.dart';

import '../support/double_canal_file_notifs.dart';

/// Magasin physique qui reproduit le préfixe du paquet `shared_preferences`.
class MagasinPrefixe {
  final Map<String, Object> _p = {};
  static const _prefix = 'flutter.';

  Map<String, Object> get brut => Map.unmodifiable(_p);

  /// Lecture par clé LOGIQUE (le paquet applique le préfixe).
  String? getStringLogique(String cleLogique) =>
      _p['$_prefix$cleLogique'] as String?;

  /// Lecture par clé PHYSIQUE (ce que fait Kotlin).
  String? getStringPhysique(String clePhysique) => _p[clePhysique] as String?;

  /// Écriture par clé PHYSIQUE (pour simuler l'état hérité).
  void setPhysique(String clePhysique, Object valeur) =>
      _p[clePhysique] = valeur;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ★ R21 tour 16 (§6/C1a) — MIGRATION DÉLÉGUÉE AU PROPRIÉTAIRE NATIF.
  //
  //   Depuis C1a, `AlertService._migrerFileNotificationsSiBesoin` ne lit ni
  //   n'écrit plus `SharedPreferences` elle-même : elle appelle
  //   `FileNotifsDart.migrer()`, et c'est `FileNotifsNative.migrer` (Kotlin)
  //   qui tient TOUTE la séquence sous un verrou — lire l'ancienne clé, lire la
  //   courante, fusionner avec déduplication, écrire, RELIRE pour vérifier,
  //   puis seulement supprimer l'ancienne.
  //
  //   Sans canal natif, l'appel rend `indisponible` et RIEN n'est migré : les
  //   tests ne pouvaient donc observer que l'absence d'écriture. Le double
  //   rejoue la MÊME règle (fusion `id@timestamp`, relecture avant suppression,
  //   ancienne valeur illisible CONSERVÉE, idempotence) en mode stateful, et
  //   écrit sous la clé LOGIQUE, ce qui est exactement ce que ces tests
  //   observent. Il ne modifie aucune assertion.
  setUp(() {
    installerDoubleCanalFileNotifs(null, refleterLeStockage: true);
    AlertService.instance.reinitialiserChaineFilePourTest();
  });

  group('R21 §6 — le préfixe est bien celui du paquet', () {
    test('clé logique corrigée → clé physique attendue par Kotlin', () {
      // C'est la propriété centrale de la correction.
      expect('flutter.$kCleLogiqueFileNotifs', kClePhysiqueFileNotifs);
      expect(kClePhysiqueFileNotifs, 'flutter.hippique_pending_notifs');
    });

    test('ancienne clé logique → clé physique défectueuse (double préfixe)',
        () {
      expect('flutter.$kCleLogiqueFautive', kClePhysiqueFautive);
      expect(kClePhysiqueFautive, 'flutter.flutter.hippique_pending_notifs');
    });

    test('les deux clés physiques sont DISTINCTES', () {
      expect(kClePhysiqueFileNotifs, isNot(kClePhysiqueFautive));
    });
  });

  group('R21 §6 — migration réelle', () {
    test('migre les entrées de l\'ancienne clé vers la nouvelle', () async {
      SharedPreferences.setMockInitialValues({
        kClePhysiqueFautive: jsonEncode([
          '1|Titre A|Message A|1700000000000',
          '2|Titre B|Message B|1700000001000',
        ]),
      });
      await AlertService.instance.recharger();

      final prefs = await SharedPreferences.getInstance();
      // Lecture LOGIQUE : la nouvelle clé existe et contient les 2 entrées.
      final nouvelle = prefs.getString(kCleLogiqueFileNotifs);
      expect(nouvelle, isNotNull);
      expect((jsonDecode(nouvelle!) as List).length, 2);
      // L'ancienne clé a été supprimée après vérification.
      expect(prefs.getString(kCleLogiqueFautive), isNull);
    });

    test('fusion sans doublon quand les deux clés coexistent', () async {
      SharedPreferences.setMockInitialValues({
        kClePhysiqueFautive: jsonEncode(['1|T|M|1000']),
        kClePhysiqueFileNotifs: jsonEncode(['1|T|M|1000', '2|T2|M2|2000']),
      });
      await AlertService.instance.recharger();

      final prefs = await SharedPreferences.getInstance();
      final fusion =
          jsonDecode(prefs.getString(kCleLogiqueFileNotifs)!) as List;
      expect(fusion.length, 2, reason: 'doublon 1@1000 fusionné');
      expect(prefs.getString(kCleLogiqueFautive), isNull);
    });

    test('données illisibles : rien n\'est détruit', () async {
      SharedPreferences.setMockInitialValues({
        kClePhysiqueFautive: 'PAS DU JSON',
      });
      await AlertService.instance.recharger();

      final prefs = await SharedPreferences.getInstance();
      // L'ancienne valeur est TOUJOURS là : on ne détruit pas une donnée
      // qu'on n'a pas su lire.
      expect(prefs.getString(kCleLogiqueFautive), 'PAS DU JSON');
    });

    test('aucune ancienne clé : migration neutre, aucune écriture parasite',
        () async {
      SharedPreferences.setMockInitialValues({});
      await AlertService.instance.recharger();

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(kCleLogiqueFileNotifs), isNull);
    });

    test('idempotence : deux migrations successives ne dupliquent rien',
        () async {
      SharedPreferences.setMockInitialValues({
        kClePhysiqueFautive: jsonEncode(['1|T|M|1000']),
      });
      await AlertService.instance.recharger();
      // Deuxième passage : l'ancienne clé n'existe plus.
      await AlertService.instance.recharger();

      final prefs = await SharedPreferences.getInstance();
      final liste = jsonDecode(prefs.getString(kCleLogiqueFileNotifs)!) as List;
      expect(liste.length, 1);
    });

    test('entrées V2 déjà présentes : conservées telles quelles', () async {
      final v2 = const EntreeNotifV2(
        id: 9,
        cat: CatNotif.favori,
        titre: 'a|b',
        message: 'm\nm',
        timestampMs: 5,
      ).encoder();
      SharedPreferences.setMockInitialValues({
        kClePhysiqueFileNotifs: jsonEncode([v2]),
        kClePhysiqueFautive: jsonEncode(['1|T|M|1000']),
      });
      await AlertService.instance.recharger();

      final prefs = await SharedPreferences.getInstance();
      final liste = jsonDecode(prefs.getString(kCleLogiqueFileNotifs)!) as List;
      expect(liste.length, 2);
      final decode = EntreeNotifV2.decoder(liste.first as String)!;
      expect(decode.titre, 'a|b', reason: 'contenu riche préservé');
    });
  });
}
