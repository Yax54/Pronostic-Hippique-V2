// ═══════════════════════════════════════════════════════════════════════════
//  MANDAT RÉSIDUEL DU 24/12/2026 — CONSTAT A05
//  « Décodage permissif des statistiques de réussite »
//
//  Défaut mesuré dans le code de départ (a5897b6) :
//    lib/services/ia_memory_service.dart, `_decoderVentilationStats` :
//        isCorrect: (e['ok'] as num?)?.toInt() != 0,
//    Quand `ok` est ABSENT ou NUL, `null != 0` vaut `true` en Dart : une
//    entrée SANS résultat était relue comme une RÉUSSITE.
//
//  Contrat vérifié ici, PAR LE CHEMIN RÉEL (disque → `_load()` → ventilation) :
//    · ok == 1  ⇒ réussite ;
//    · ok == 0  ⇒ défaite ;
//    · ok absent / nul / non numérique / hors {0,1} ⇒ entrée IGNORÉE,
//      aucune réussite ni défaite fabriquée ;
//    · version de format (`v`) absente ou différente de 1 ⇒ format refusé.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/ia_memory_service.dart';

const String kVentilation = 'ia_stats_types_sources_v1';
const String kAgregat = 'ia_stats_types_v1';

/// Relit le disque : la RAM de session est perdue, `_load()` réinterprète la
/// ventilation exactement comme au démarrage de l'application.
Future<void> _relance(IaMemoryService svc) async {
  svc.resetPourTest();
  await svc.recharger();
}

/// Écrit une ventilation BRUTE sur le disque, puis relance le service.
Future<void> _chargerVentilationBrute(
    IaMemoryService svc, String brut) async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    kVentilation: brut,
  });
  SharedPreferences.resetStatic();
  svc.resetPourTest();
  await svc.recharger();
}

StatsTypePari? _stat(IaMemoryService svc, String type) {
  for (final StatsTypePari s in svc.statsParType) {
    if (s.typePari == type) return s;
  }
  return null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final IaMemoryService svc = IaMemoryService.instance;

  group('A05 — décodage de la ventilation : aucune réussite fabriquée', () {
    test('A05-T1 — `ok` ABSENT : l\'entrée est IGNORÉE (ni réussite ni '
        'défaite)', () async {
      // Une source, un type, une entrée SANS champ `ok`.
      const String brut = '{"v":1,"sources":{"profil":['
          '{"tp":"Simple Gagné","gn":-10.0}]}}';
      await _chargerVentilationBrute(svc, brut);

      final StatsTypePari? st = _stat(svc, 'Simple Gagné');
      expect(st, isNull,
          reason: '★ sans `ok`, l\'entrée ne doit être ni gagnée ni perdue ; '
              'AVANT correction, `null != 0` la comptait comme GAGNÉE');
    });

    test('A05-T2 — `ok` NUL : l\'entrée est IGNORÉE', () async {
      const String brut = '{"v":1,"sources":{"profil":['
          '{"tp":"Simple Placé","ok":null,"gn":-10.0}]}}';
      await _chargerVentilationBrute(svc, brut);

      expect(_stat(svc, 'Simple Placé'), isNull,
          reason: '★ `ok: null` ne doit pas devenir une réussite');
    });

    test('A05-T3 — `ok` NON NUMÉRIQUE (chaîne) : l\'entrée est IGNORÉE',
        () async {
      const String brut = '{"v":1,"sources":{"profil":['
          '{"tp":"Simple Gagné","ok":"oui","gn":-10.0}]}}';
      await _chargerVentilationBrute(svc, brut);

      expect(_stat(svc, 'Simple Gagné'), isNull,
          reason: '★ une valeur non numérique ne fabrique pas de résultat');
    });

    test('A05-T4 — `ok` HORS {0,1} (ex. 2) : l\'entrée est IGNORÉE',
        () async {
      const String brut = '{"v":1,"sources":{"profil":['
          '{"tp":"Simple Gagné","ok":2,"gn":-10.0}]}}';
      await _chargerVentilationBrute(svc, brut);

      expect(_stat(svc, 'Simple Gagné'), isNull,
          reason: '★ une valeur hors {0,1} n\'est pas un code de résultat');
    });
  });

  group('A05 — les valeurs VALIDES restent correctement interprétées', () {
    test('A05-T5 — `ok` = 1 est une réussite, `ok` = 0 est une défaite',
        () async {
      const String brut = '{"v":1,"sources":{"profil":['
          '{"tp":"Simple Gagné","ok":1,"gn":42.0},'
          '{"tp":"Simple Gagné","ok":0,"gn":-10.0}]}}';
      await _chargerVentilationBrute(svc, brut);

      final StatsTypePari? st = _stat(svc, 'Simple Gagné');
      expect(st, isNotNull, reason: '★ les entrées valides doivent revenir');
      expect(st!.nbJoues, 2);
      expect(st.nbGagnes, 1, reason: '★ une seule réussite (ok:1)');
      expect(st.nbPerdus, 1, reason: '★ une seule défaite (ok:0)');
      expect(st.gainNet, closeTo(32.0, 1e-9));
    });

    test('A05-T6 — un mélange valide + invalide ne fabrique rien de plus',
        () async {
      const String brut = '{"v":1,"sources":{"profil":['
          '{"tp":"Simple Gagné","ok":1,"gn":42.0},'
          '{"tp":"Simple Gagné","gn":-100.0}]}}';
      await _chargerVentilationBrute(svc, brut);

      final StatsTypePari? st = _stat(svc, 'Simple Gagné');
      expect(st, isNotNull);
      expect(st!.nbJoues, 1,
          reason: '★ l\'entrée sans `ok` ne doit PAS gonfler les joués');
      expect(st.nbGagnes, 1);
      expect(st.gainNet, closeTo(42.0, 1e-9),
          reason: '★ le −100 € de l\'entrée invalide ne doit pas entrer');
    });
  });

  group('A05 — contrôle de VERSION du format', () {
    test('A05-T7 — version `v` absente : format refusé', () async {
      const String brut = '{"sources":{"profil":['
          '{"tp":"Simple Gagné","ok":1,"gn":42.0}]}}';
      await _chargerVentilationBrute(svc, brut);

      expect(_stat(svc, 'Simple Gagné'), isNull,
          reason: '★ sans `v`, le format est inconnu ⇒ refusé');
    });

    test('A05-T8 — version `v` différente de 1 : format refusé', () async {
      const String brut = '{"v":2,"sources":{"profil":['
          '{"tp":"Simple Gagné","ok":1,"gn":42.0}]}}';
      await _chargerVentilationBrute(svc, brut);

      expect(_stat(svc, 'Simple Gagné'), isNull,
          reason: '★ `v:2` est un format inconnu de ce décodeur');
    });
  });

  group('A05 — le chemin public ne fabrique pas de résultat', () {
    test('A05-T9 — une prédiction sans `isCorrect` ne compte nulle part',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      SharedPreferences.resetStatic();
      svc.resetPourTest();
      await svc.recharger();

      await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
        <String, dynamic>{'typePari': 'Simple Gagné', 'gainNet': -10.0},
      ], source: 'a05_test_sans_resultat');

      expect(_stat(svc, 'Simple Gagné'), isNull,
          reason: '★ `isCorrect` absent = pari en attente ⇒ non compté');
      expect(kAgregat, isNotEmpty);
    });

    test('A05-T10 — les réussites et défaites explicites comptent juste',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      SharedPreferences.resetStatic();
      svc.resetPourTest();
      await svc.recharger();

      await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
        <String, dynamic>{
          'typePari': 'Simple Gagné',
          'isCorrect': true,
          'gainNet': 42.0,
          'cleIdentite': 'a05-t10-1',
        },
        <String, dynamic>{
          'typePari': 'Simple Gagné',
          'isCorrect': false,
          'gainNet': -10.0,
          'cleIdentite': 'a05-t10-2',
        },
      ], source: 'a05_test_explicite');

      final StatsTypePari? st = _stat(svc, 'Simple Gagné');
      expect(st, isNotNull);
      expect(st!.nbJoues, 2);
      expect(st.nbGagnes, 1);
      expect(st.nbPerdus, 1);
    });
  });
}
