// Tests des variantes mathématiques ISOLÉES (non branchées).
// Les valeurs attendues viennent d'un calcul indépendant en Python/numpy :
// `outils/recherche_math/60_references_variantes_dart.py` et son journal
// `outils/recherche_math/resultats/60_references_variantes_dart.log`.

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/services/recherche/variantes_mathematiques.dart';

void main() {
  group('VM — probabilité de victoire', () {
    final Map<String, double> s = <String, double>{
      '1': 62.0, '2': 55.5, '3': 48.0, '4': 71.25, '5': 40.0,
    };
    test('VM-01 valeurs de référence, somme 1', () {
      final Map<String, double> p = probabilitesVictoire(s, beta: 0.0620);
      expect(p['1'], closeTo(0.242824216356, 1e-10));
      expect(p['2'], closeTo(0.162282361799, 1e-10));
      expect(p['3'], closeTo(0.101935248399, 1e-10));
      expect(p['4'], closeTo(0.430883517297, 1e-10));
      expect(p['5'], closeTo(0.062074656148, 1e-10));
      expect(p.values.reduce((double a, double b) => a + b), closeTo(1.0, 1e-12));
    });
    test('VM-02 classement inchangé, invariance par translation', () {
      final Map<String, double> p = probabilitesVictoire(s);
      final List<String> parScore = s.keys.toList()
        ..sort((String a, String b) => s[b]!.compareTo(s[a]!));
      final List<String> parProba = p.keys.toList()
        ..sort((String a, String b) => p[b]!.compareTo(p[a]!));
      expect(parProba, parScore);
      final Map<String, double> q = probabilitesVictoire(
          <String, double>{for (final String k in s.keys) k: s[k]! + 17.0});
      for (final String k in s.keys) {
        expect(q[k], closeTo(p[k]!, 1e-12));
      }
    });
    test('VM-03 à scores égaux, la probabilité baisse quand le champ grandit', () {
      double p1(int n) => probabilitesVictoire(<String, double>{
            for (int i = 0; i < n; i++) '$i': 60.0,
          })['0']!;
      expect(p1(6), closeTo(1 / 6, 1e-12));
      expect(p1(14), closeTo(1 / 14, 1e-12));
      expect(probabilitesVictoire(<String, double>{}), isEmpty);
    });
  });

  group('VM — probabilité de paiement (Harville)', () {
    const List<double> p = <double>[0.40, 0.25, 0.15, 0.12, 0.08];
    test('VM-04 deux places', () {
      final List<double> q = probabilitesPaiementPlace(p, 2);
      const List<double> ref = <double>[
        0.693249631869, 0.516614353251, 0.333498023715, 0.271611253197,
        0.185026737968,
      ];
      for (int i = 0; i < 5; i++) {
        expect(q[i], closeTo(ref[i], 1e-10));
      }
      expect(q.reduce((double a, double b) => a + b), closeTo(2.0, 1e-10));
    });
    test('VM-05 trois places', () {
      final List<double> q = probabilitesPaiementPlace(p, 3);
      const List<double> ref = <double>[
        0.879528688183, 0.753570491256, 0.562012754712, 0.472019167355,
        0.332868898493,
      ];
      for (int i = 0; i < 5; i++) {
        expect(q[i], closeTo(ref[i], 1e-10));
      }
      expect(q.reduce((double a, double b) => a + b), closeTo(3.0, 1e-10));
    });
    test('VM-06 une place = probabilité de victoire ; deux partants, deux places = 1', () {
      expect(probabilitesPaiementPlace(p, 1), p);
      final List<double> q = probabilitesPaiementPlace(<double>[0.7, 0.3], 2);
      expect(q[0], closeTo(1.0, 1e-12));
      expect(q[1], closeTo(1.0, 1e-12));
    });
  });

  group('VM — musique, variante V-M3', () {
    test('VM-07 suffixes d\'obstacle lus', () {
      expect(positionsMusiqueVariante('1s2c3h'), <int>[1, 2, 3]);
    });
    test('VM-08 « 0 » = au-delà de la 9e place, compté 10', () {
      expect(positionsMusiqueVariante('0a3a0p'), <int>[10, 3, 10]);
    });
    test('VM-09 incidents, parenthèses d\'année', () {
      expect(positionsMusiqueVariante('Ts1hAaDm'), <int>[99, 1, 99, 99]);
      expect(positionsMusiqueVariante('1a(25)2a12a'), <int>[1, 2, 12]);
      expect(positionsMusiqueVariante(''), isEmpty);
    });
    test('VM-10 musique de trot sans « 0 » : lecture inchangée', () {
      expect(positionsMusiqueVariante('6a6a4a4m1a6a6a(25)3a'),
          <int>[6, 6, 4, 4, 1, 6, 6, 3]);
    });
  });

  group('VM — ELO centré', () {
    test('VM-11 neutre à 1500, inconnu à 50, pente et bornes', () {
      expect(noteEloCentree(1500), 50.0);
      expect(noteEloCentree(0), 50.0);
      expect(noteEloCentree(1580), 60.0);
      expect(noteEloCentree(1420), 40.0);
      expect(noteEloCentree(2500), 100.0);
      expect(noteEloCentree(800), 0.0);
    });
  });

  group('VM — verdict Placé à effectif incertain', () {
    test('VM-12 inscrits connus : 2 places de 4 à 7, 3 à partir de 8', () {
      expect(verdictPlaceAvecEffectifInconnu(rang: 3, nbInscrits: 7, nbPartantsAnalyses: 7), isFalse);
      expect(verdictPlaceAvecEffectifInconnu(rang: 2, nbInscrits: 7, nbPartantsAnalyses: 7), isTrue);
      expect(verdictPlaceAvecEffectifInconnu(rang: 3, nbInscrits: 8, nbPartantsAnalyses: 7), isTrue);
      expect(verdictPlaceAvecEffectifInconnu(rang: 4, nbInscrits: 12, nbPartantsAnalyses: 12), isFalse);
      expect(verdictPlaceAvecEffectifInconnu(rang: 1, nbInscrits: 3, nbPartantsAnalyses: 3), isNull);
    });
    test('VM-13 inscrits inconnus : verdict seulement à 8 partants analysés et plus', () {
      expect(verdictPlaceAvecEffectifInconnu(rang: 3, nbInscrits: null, nbPartantsAnalyses: 8), isTrue);
      expect(verdictPlaceAvecEffectifInconnu(rang: 3, nbInscrits: null, nbPartantsAnalyses: 7), isNull);
      expect(verdictPlaceAvecEffectifInconnu(rang: 1, nbInscrits: null, nbPartantsAnalyses: 5), isNull);
    });
    test('VM-14 absent de l\'arrivée : perdant', () {
      expect(verdictPlaceAvecEffectifInconnu(rang: null, nbInscrits: 10, nbPartantsAnalyses: 10), isFalse);
      expect(verdictPlaceAvecEffectifInconnu(rang: 0, nbInscrits: null, nbPartantsAnalyses: 9), isFalse);
    });
  });

  group('VM — estimateur par vraisemblance (V6) et effectif minimal', () {
    final List<List<List<double>>> x = <List<List<double>>>[
      <List<double>>[<double>[7, 2, 5], <double>[3, 6, 5], <double>[5, 5, 1], <double>[2, 1, 9]],
      <List<double>>[<double>[4, 4, 4], <double>[8, 1, 2], <double>[6, 7, 3]],
      <List<double>>[<double>[1, 9, 2], <double>[5, 5, 5], <double>[9, 2, 6], <double>[3, 3, 3]],
      <List<double>>[<double>[6, 6, 1], <double>[2, 8, 7], <double>[7, 3, 3]],
      <List<double>>[<double>[5, 2, 8], <double>[4, 9, 1], <double>[8, 5, 5], <double>[1, 1, 1]],
      <List<double>>[<double>[3, 7, 4], <double>[6, 2, 6], <double>[2, 5, 9]],
    ];
    const List<int> g = <int>[0, 1, 2, 0, 2, 1];
    test('VM-15 coefficients de référence', () {
      final List<double> th = estimerCoefficientsParVraisemblance(x, g);
      expect(th[0], closeTo(7.050632412169, 1e-6));
      expect(th[1], closeTo(2.008337393408, 1e-6));
      expect(th[2], closeTo(-1.397660671893, 1e-6));
      final List<double> w = poidsPositifsNormalises(th);
      expect(w[0], closeTo(0.778303997418, 1e-7));
      expect(w[1], closeTo(0.221696002582, 1e-7));
      expect(w[2], 0.0);
    });
    test('VM-16 indépendant de l\'ordre des courses', () {
      final List<double> a = estimerCoefficientsParVraisemblance(x, g);
      final List<double> b = estimerCoefficientsParVraisemblance(
          x.reversed.toList(), g.reversed.toList());
      for (int i = 0; i < 3; i++) {
        expect(b[i], closeTo(a[i], 1e-8));
      }
    });
    test('VM-17 effectif minimal', () {
      expect(effectifMinimalComparaison(partDiscordante: 0.10, delta: 0.02),
          closeTo(1962.5, 1e-9));
    });
  });

  // ─────────────────────────────────────────────────────────────────────
  //  VM-18 — GARDE DE BRANCHEMENT
  //
  //  ⚠️ MISE À JOUR DU 14/12/2026, APRÈS ARBITRAGE — PAS UN AFFAIBLISSEMENT.
  //
  //  L'assertion d'origine était « aucun fichier de production ne nomme ce
  //  module ». Elle est devenue FAUSSE par décision : ARB-A11 a été autorisé
  //  en LECTURE SEULE le 14/12/2026, et
  //  `lib/services/diagnostic_probabilites_ia.dart` consomme désormais
  //  `probabilitesVictoire`. C'est exactement le branchement qu'un arbitrage
  //  devait autoriser.
  //
  //  La garde est donc resserrée, et non supprimée : le SEUL consommateur
  //  autorisé est nommé, tout autre est refusé, et ce consommateur est
  //  lui-même contrôlé (il ne doit pas être importé par un service de
  //  décision — cf. `arb_a11_diagnostic_probabilites_test.dart` A11-1).
  // ─────────────────────────────────────────────────────────────────────
  test('VM-18 les variantes n\'ont que des consommateurs NOMMÉS et autorisés',
      () {
    // ★ EXTENSION DU 15/12/2026 — AUTORISÉE EXPLICITEMENT, ET CIRCONSCRITE.
    //
    //  La garde n'est NI supprimée NI neutralisée : elle passe d'UN nom à une
    //  LISTE FERMÉE de noms, et tout consommateur hors liste reste refusé.
    //
    //  Ce qui est ajouté, et pourquoi c'est le SEUL ajout possible :
    //  `effectifMinimalComparaison` (V6) n'avait AUCUN consommateur de
    //  production. Le Laboratoire ne pouvait donc pas dire combien de courses
    //  lui seraient nécessaires pour qu'un écart observé soit démontrable.
    //  Le panneau expérimental est le composant qui comble cette lacune, et il
    //  vit sous `lib/widgets/ia/` : un écran de laboratoire, jamais un service
    //  de décision.
    //
    //  ⚠️ CE QUI RESTE INTERDIT, ET LE RESTE EST LE PLUS IMPORTANT : aucun
    //     service de production, aucun moteur d'apprentissage, aucun écran de
    //     conseil ne peut consommer ce module. Le test échoue si un fichier
    //     hors liste l'importe, quel qu'il soit.
    const List<String> consommateursAutorises = <String>[
      // ARB-A11 (14/12/2026) — LECTURE SEULE des probabilités.
      'lib/services/diagnostic_probabilites_ia.dart',
      // PC-11 (15/12/2026) — panneau expérimental du Laboratoire, qui exploite
      // `effectifMinimalComparaison`. Aucun effet sur la production.
      'lib/widgets/ia/panneau_v6_experimental.dart',
      // ★ 24/12/2026 — AUTORISATION EXPLICITE de l'utilisateur : « Le
      // raccordement des variantes mathématiques déjà prévues au Laboratoire
      // IA est confirmé », en distinguant l'implémentation / disponibilité
      // expérimentale + l'évaluation comparative (AUTORISÉES) de l'activation
      // en production (INTERDITE sans arbitrage). Ce panneau rend disponibles
      // et met en regard `probabilitesVictoire` (ARB-A11),
      // `probabilitesPaiementPlace`, `positionsMusiqueVariante` (ARB-A7) et
      // `noteEloCentree` (ARB-A8) — sans écrire aucun poids, aucun seuil.
      'lib/widgets/ia/panneau_variantes_experimentales.dart',
    ];
    // ★ MESURE RESSERRÉE (16/12/2026) — ON MESURE L'IMPORT, PAS LA MENTION.
    //
    //  La version précédente déclarait « consommateur » tout fichier dont le
    //  TEXTE contenait `variantes_mathematiques.dart` — y compris une simple
    //  CITATION dans un commentaire. Deux fichiers ont ainsi été comptés à
    //  tort : `calibration_probabilites.dart` (l.138) et
    //  `probabilites_paris_complexes.dart` (l.16) ne font que NOMMER le module
    //  dans leur prose pour dire qu'ils ne l'appellent pas — et le premier
    //  l'affirme explicitement (« restent inchangées et toujours non appelées
    //  par la production »).
    //
    //  Les déclarer consommateurs aurait été l'inverse d'un verrou : cela
    //  aurait AUTORISÉ un branchement qui n'existe pas. On ne les ajoute donc
    //  PAS à la liste ; on corrige la MESURE.
    //
    //  La nouvelle mesure est PLUS EXIGEANTE que l'ancienne sur deux plans :
    //   (1) elle ne retient que les directives `import`/`export` RÉELLES
    //       (ligne commençant par `import ` ou `export `, ce qui exclut par
    //       construction tout commentaire `//` ou `///`) ;
    //   (2) elle conserve la liste FERMÉE : tout nouvel importateur échoue.
    final RegExp directiveImport = RegExp(
        r'''^\s*(?:import|export)\s+['"][^'"]*variantes_mathematiques\.dart['"]''');
    final List<String> appelants = <String>[];
    final List<String> mentionsNonImport = <String>[];
    for (final FileSystemEntity f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      if (f.path.endsWith('recherche/variantes_mathematiques.dart')) continue;
      final String src = f.readAsStringSync();
      if (!src.contains('variantes_mathematiques.dart')) continue;
      final bool importe = src
          .split('\n')
          .any((String l) => directiveImport.hasMatch(l));
      if (importe) {
        appelants.add(f.path);
      } else {
        mentionsNonImport.add(f.path);
      }
    }
    debugPrint('[VM-18] importateurs réels : $appelants');
    debugPrint('[VM-18] simples mentions (commentaires, aucun import) : '
        '$mentionsNonImport');
    expect(appelants.toSet(), consommateursAutorises.toSet(),
        reason: 'LISTE FERMÉE : seuls les composants de LECTURE SEULE nommés '
            'ci-dessus peuvent IMPORTER les variantes. Tout ajout exige un '
            'arbitrage. Importateurs constatés : $appelants');
    // CONTRÔLE DE SENSIBILITÉ : la mesure par import doit encore trouver les
    // deux consommateurs autorisés — sinon le motif de détection serait faux
    // et le verrou ne verrouillerait plus rien.
    expect(appelants.length, consommateursAutorises.length,
        reason: 'la détection par directive doit trouver EXACTEMENT les '
            'consommateurs autorisés');
  });

  test('VM-19 le consommateur autorisé ne touche aucun mécanisme protégé', () {
    final String brut =
        File('lib/services/diagnostic_probabilites_ia.dart').readAsStringSync();
    // ⚠️ On contrôle le CODE, pas la prose : le module CITE ces noms dans ses
    //    commentaires pour dire qu'il ne les atteint pas. Retirer les
    //    commentaires évite de confondre « mentionné » et « utilisé ».
    final String code = brut
        .split('\n')
        .where((String l) {
          final String t = l.trimLeft();
          return !t.startsWith('//') && !t.startsWith('///') && !t.startsWith('*');
        })
        .join('\n');
    for (final String interdit in <String>[
      'seuilSimpleGagnant',
      'seuilTierce',
      'cascadeRecommandation',
      'DateTime.now',
      'SharedPreferences',
      'Hive',
      'IaMemoryService',
      'setState',
      'Future<',
      'await ',
      'void main',
    ]) {
      expect(code.contains(interdit), isFalse,
          reason: 'le module de diagnostic est en LECTURE SEULE : '
              '« $interdit » ne doit pas apparaître dans son CODE '
              '(les commentaires qui le citent sont exclus du contrôle)');
    }
    // Et il ne doit RIEN écrire : aucun `=` sur une propriété mutable, aucun
    // appel réseau. Le module est purement fonctionnel.
    expect(code.contains('http.'), isFalse);
    expect(code.contains('File('), isFalse);
  });
}
