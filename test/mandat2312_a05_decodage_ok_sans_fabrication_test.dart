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

  // ══════════════════════════════════════════════════════════════════════════
  //  ★★ CONTRÔLE INDÉPENDANT 25/12/2026 — CONSTAT A05, SECONDE PASSE.
  //
  //  DÉFAUT MESURÉ sur le code `d754740` (avant cette correction) :
  //    · `ok: 1.8`  ⇒ toInt() = 1 ⇒ RÉUSSITE FABRIQUÉE (nbGagnes = 1) ;
  //    · `ok: 0.7`  ⇒ toInt() = 0 ⇒ ÉCHEC FABRIQUÉ ;
  //    · `v: 1.9`   ⇒ toInt() = 1 ⇒ format ACCEPTÉ alors qu'il est inconnu.
  //  La conversion `toInt()` intervenait AVANT la validation.
  //
  //  Contrat vérifié ici : la valeur NUMÉRIQUE EXACTE est confrontée à {0,1}
  //  (et à 1 pour `v`) AVANT toute conversion. Seuls 0 / 1 (y compris `0.0`
  //  et `1.0`, numériquement égaux) sont des codes valides.
  // ══════════════════════════════════════════════════════════════════════════

  group('A05 (2e passe) — `ok` FRACTIONNAIRE ne fabrique rien', () {
    // Chaque valeur est placée dans SON PROPRE type de pari afin qu'aucune
    // entrée invalide ne puisse être noyée dans un agrégat d'un autre type.
    Future<void> verifier(String typePari, String okLitteral) async {
      final String brut = '{"v":1,"sources":{"profil":[{"tp":"$typePari",'
          '"ok":$okLitteral,"gn":42.0}]}}';
      await _chargerVentilationBrute(svc, brut);
      expect(_stat(svc, typePari), isNull,
          reason: '★ `ok: $okLitteral` (fractionnaire) ne doit produire NI '
              'réussite NI défaite — AVANT correction, toInt() fabriquait un '
              'résultat');
    }

    test('A05-T11 — `ok: 1.8` : aucune réussite fabriquée', () async {
      await verifier('SG-1.8', '1.8');
    });

    test('A05-T12 — `ok: 0.7` : aucun échec fabriqué', () async {
      await verifier('SP-0.7', '0.7');
    });

    test('A05-T13 — `ok: 1.99` : aucune réussite fabriquée', () async {
      await verifier('SG-1.99', '1.99');
    });

    test('A05-T14 — `ok: 0.1`, `0.99`, `1.1` : aucun code de résultat',
        () async {
      await verifier('SG-0.1', '0.1');
      await verifier('SP-0.99', '0.99');
      await verifier('SC-1.1', '1.1');
    });

    test('A05-T15 — `ok` NÉGATIF (`-0.1`, `-0.5`, `-1`) : aucun code',
        () async {
      await verifier('SG--0.1', '-0.1');
      await verifier('SP--0.5', '-0.5');
      await verifier('SC--1', '-1');
    });

    test('A05-T16 — `ok` SUPÉRIEUR à 1 (`3`, `1.0001`) : aucun code',
        () async {
      await verifier('SG-3', '3');
      await verifier('SP-1.0001', '1.0001');
    });

    test('A05-T17 — `ok` en CHAÎNE `"0"` / `"1"` : aucun code (numérique '
        'seul)', () async {
      await verifier('SG-str0', '"0"');
      await verifier('SP-str1', '"1"');
    });

    test('A05-T18 — `ok` booléen (`true`/`false`) : aucun code', () async {
      await verifier('SG-true', 'true');
      await verifier('SP-false', 'false');
    });
  });

  group('A05 (2e passe) — les valeurs NUMÉRIQUEMENT ÉGALES à 0 ou 1 restent '
      'valides', () {
    test('A05-T19 — `0.0` est une défaite, `1.0` est une réussite',
        () async {
      const String brut = '{"v":1,"sources":{"profil":['
          '{"tp":"Simple Gagné","ok":1.0,"gn":42.0},'
          '{"tp":"Simple Gagné","ok":0.0,"gn":-10.0}]}}';
      await _chargerVentilationBrute(svc, brut);

      final StatsTypePari? st = _stat(svc, 'Simple Gagné');
      expect(st, isNotNull,
          reason: '★ 1.0 et 0.0 sont numériquement égaux à 1 et 0 : le contrat '
              'les accepte (compatibilité des données déjà écrites)');
      expect(st!.nbJoues, 2);
      expect(st.nbGagnes, 1);
      expect(st.nbPerdus, 1);
      expect(st.gainNet, closeTo(32.0, 1e-9));
    });

    test('A05-T20 — mélange valide + invalide : seules les valides comptent',
        () async {
      const String brut = '{"v":1,"sources":{"profil":['
          '{"tp":"Simple Gagné","ok":1,"gn":42.0},'
          '{"tp":"Simple Gagné","ok":1.8,"gn":500.0},'
          '{"tp":"Simple Gagné","ok":0.7,"gn":-500.0},'
          '{"tp":"Simple Gagné","ok":0,"gn":-10.0}]}}';
      await _chargerVentilationBrute(svc, brut);

      final StatsTypePari? st = _stat(svc, 'Simple Gagné');
      expect(st, isNotNull);
      expect(st!.nbJoues, 2,
          reason: '★ exactement 2 entrées valides (ok:1 et ok:0)');
      expect(st.nbGagnes, 1, reason: '★ `1.8` ne fabrique pas de réussite');
      expect(st.nbPerdus, 1, reason: '★ `0.7` ne fabrique pas de défaite');
      expect(st.gainNet, closeTo(32.0, 1e-9),
          reason: '★ les ±500 € des entrées invalides n\'entrent PAS dans le '
              'gain net');
    });
  });

  group('A05 (2e passe) — contrôle de VERSION EXACT', () {
    test('A05-T21 — version `v: 1.9` : format REFUSÉ (avant : accepté)',
        () async {
      const String brut = '{"v":1.9,"sources":{"profil":['
          '{"tp":"Simple Gagné","ok":1,"gn":42.0}]}}';
      await _chargerVentilationBrute(svc, brut);

      expect(_stat(svc, 'Simple Gagné'), isNull,
          reason: '★ `v: 1.9` n\'est PAS le format 1 — avant correction, '
              '`version.toInt()` valait 1 et le format était accepté');
    });

    test('A05-T22 — versions fractionnaires `0.9`, `1.5`, `2.1` : refusées',
        () async {
      for (final String v in <String>['0.9', '1.5', '2.1']) {
        final String brut = '{"v":$v,"sources":{"profil":['
            '{"tp":"SG-v$v","ok":1,"gn":42.0}]}}';
        await _chargerVentilationBrute(svc, brut);
        expect(_stat(svc, 'SG-v$v'), isNull,
            reason: '★ version `$v` : format inconnu ⇒ refusé');
      }
    });

    test('A05-T23 — version `1.0` : format ACCEPTÉ (compatibilité)',
        () async {
      const String brut = '{"v":1.0,"sources":{"profil":['
          '{"tp":"Simple Gagné","ok":1,"gn":42.0}]}}';
      await _chargerVentilationBrute(svc, brut);

      final StatsTypePari? st = _stat(svc, 'Simple Gagné');
      expect(st, isNotNull,
          reason: '★ `1.0` est numériquement égal à 1 : même format');
      expect(st!.nbGagnes, 1);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A05 (2e passe) — NON-RÉGRESSION APRÈS RELANCE COMPLÈTE DU SERVICE
  // ═══════════════════════════════════════════════════════════════════════
  //  Les témoins précédents relisent le disque une fois. Ce groupe relance
  //  `_relance()` (reset RAM + `_load()`) PLUSIEURS fois sur le même disque :
  //  un décodage strict ne doit pas être « rattrapé » au second chargement,
  //  et la ventilation valide doit survivre à chaque cycle sans perte.
  group('A05 (2e passe) — stabilité à la relance', () {
    test('A05-T24 — après 3 relances, la ventilation valide est inchangée '
        'et les entrées invalides restent ignorées', () async {
      const String brut = '{"v":1,"sources":{"profil":['
          '{"tp":"Simple Gagné","ok":1,"gn":42.0},'
          '{"tp":"Simple Gagné","ok":1.8,"gn":500.0},'
          '{"tp":"Simple Gagné","ok":0,"gn":-10.0}]}}';
      await _chargerVentilationBrute(svc, brut);

      for (int cycle = 1; cycle <= 3; cycle++) {
        await _relance(svc);
        final StatsTypePari? st = _stat(svc, 'Simple Gagné');
        expect(st, isNotNull, reason: '★ cycle $cycle : la ventilation valide '
            'subsiste après relance');
        expect(st!.nbJoues, 2,
            reason: '★ cycle $cycle : toujours 2 entrées valides');
        expect(st.nbGagnes, 1, reason: '★ cycle $cycle : 1 réussite');
        expect(st.nbPerdus, 1, reason: '★ cycle $cycle : 1 défaite');
        expect(st.gainNet, closeTo(32.0, 1e-9),
            reason: '★ cycle $cycle : le gain net ignore toujours les entrées '
                'invalides');
      }
    });
  });
}
