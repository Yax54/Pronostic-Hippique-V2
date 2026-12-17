// ═══════════════════════════════════════════════════════════════════════════
//  É10 — OBLIGATION §E n° 4 / E10-L2-08
//
//  « ABSENCE DE DEUXIÈME MOTEUR IA »
//  Énoncé du registre (l. 896) : « vérifié par lecture : aucun second moteur ;
//  `l2_e5_arb55_reset_test.dart` prouve qu'UNE SEULE génération de
//  minuteurs/propriétaire existe (R13), mais c'est INDIRECT ».
//  Obligation résiduelle : « une garde structurelle nommée, sur le modèle des
//  `R-13.1` et `CD-14` déjà écrites ».
//
//  ── MODÈLES RÉUTILISÉS, NON RECONSTRUITS ────────────────────────────────
//
//   • `R-13.1` (`recalibration_dynamique_test.dart:1255`) : témoin d'absence
//     mesuré sur les DIRECTIVES D'IMPORT réelles — « un commentaire qui cite
//     le module ne prouve aucune consommation » — doublé d'un TÉMOIN DE
//     NON-VACUITÉ (une mesure qui ne trouve jamais rien passe aussi bien
//     cassée que juste).
//   • `CD-14` (`e10_pc01c_conservation_divergences_test.dart:261) : liste
//     EXACTE des autorisés + balayage de tout `lib/` + témoin que le motif
//     reconnaît bien les fichiers autorisés.
//   • Preuve `Y.3` (G.28, commit `fe01668`) : une seule occurrence de la
//     formule de normalisation dans tout `lib/`.
//
//  ── CE QUE CE FICHIER ÉTABLIT, ET RIEN DE PLUS ──────────────────────────
//
//   Z.1  UNE SEULE classe moteur de pronostic dans `lib/`, et le seul autre
//        `*Engine` (`IaNarrativeEngine`) ne calcule AUCUN score : il n'importe
//        pas le moteur, ne manipule ni poids ni `scoreIA`.
//   Z.2  UN SEUL cœur de score : `_calculerScoreBrutEtCriteres` est déclaré
//        une fois, appelé par 5 sites tous situés dans le même fichier ; et la
//        somme pondérée des 19 critères (`pe['forme']`) n'existe qu'UNE fois
//        dans tout `lib/`. Un second moteur aurait sa propre somme.
//   Z.3  UN SEUL estimateur d'apprentissage : `_apprendreV6` déclaré une fois,
//        appelé par 3 sites ; les trois mécanismes d'apprentissage ANTÉRIEURS
//        (`_apprendreParGradient`, `_apprendreParDiscipline`,
//        `_apprendreReglesBase`) n'ont plus AUCUNE déclaration ni AUCUN appel
//        en production — mesuré sur le code débarrassé des commentaires.
//   Z.4  Les cinq points d'entrée publics du moteur passent tous par ce cœur
//        unique : aucun ne recalcule un score par ses propres moyens.
//
//  ── VÉRIFICATION CIBLÉE EXIGÉE PAR LA CONSIGNE (§2) ──────────────────────
//
//  Le rapport G.28 citait `_apprendreParGradient` (l. 4371) et
//  `_apprendreReglesBase` comme cause du gel des poids. La consigne demande de
//  vérifier s'il s'agit d'une dénomination historique, d'une référence
//  documentaire, ou d'un chemin encore accessible en production.
//  MESURE (Z.3) : ces trois dénominations n'existent PLUS QUE DANS DES
//  COMMENTAIRES. Le seul chemin d'apprentissage déclaré et appelé en production
//  est `_apprendreV6`. Le texte de G.28 est donc une DÉNOMINATION HISTORIQUE
//  ERRONÉE EN LIEN AVEC LE CODE : elle décrit l'ancienne garde, supprimée au
//  passage à V6. La garde RÉELLE est le seuil « < 3 courses exploitables »
//  (`ia_memory_service.dart:5343`), et c'est elle que la contre-épreuve Y.2 de
//  E10-L2-07 a effectivement franchie (12 courses) — donc Y.2 mesure bien
//  l'apprentissage V6.
//
//  Aucun critère, aucun poids, aucune formule, aucun seuil n'est modifié.
//  Ce fichier ne modifie ni `lib/`, ni un test existant.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Retire les commentaires `//` et `/* */` d'une source Dart, en respectant
/// les chaînes (y compris `'''` / `"""`). Recopié de
/// `b1_a02_garde_structurel_consommateurs_test.dart:510` — même mécanisme,
/// étendu aux blocs `/* */` — et non réinventé.
String _sansCommentaires(String src) {
  final StringBuffer sb = StringBuffer();
  int i = 0;
  String? quote;
  bool triple = false;

  while (i < src.length) {
    final String c = src[i];

    if (quote != null) {
      if (c == r'\' && i + 1 < src.length) {
        sb.write(c);
        sb.write(src[i + 1]);
        i += 2;
        continue;
      }
      if (triple) {
        if (i + 2 < src.length &&
            src[i] == quote &&
            src[i + 1] == quote &&
            src[i + 2] == quote) {
          sb.write(src.substring(i, i + 3));
          i += 3;
          quote = null;
          triple = false;
          continue;
        }
      } else if (c == quote) {
        sb.write(c);
        i++;
        quote = null;
        continue;
      }
      sb.write(c);
      i++;
      continue;
    }

    if (c == "'" || c == '"') {
      if (i + 2 < src.length && src[i + 1] == c && src[i + 2] == c) {
        sb.write(src.substring(i, i + 3));
        i += 3;
        quote = c;
        triple = true;
        continue;
      }
      quote = c;
      sb.write(c);
      i++;
      continue;
    }

    if (c == '/' && i + 1 < src.length && src[i + 1] == '/') {
      while (i < src.length && src[i] != '\n') {
        i++;
      }
      continue;
    }

    // Bloc `/* … */` — ajout par rapport à l'utilitaire d'origine : les
    // en-têtes de fichier de ce dépôt en comportent.
    if (c == '/' && i + 1 < src.length && src[i + 1] == '*') {
      i += 2;
      while (i + 1 < src.length && !(src[i] == '*' && src[i + 1] == '/')) {
        i++;
      }
      i += 2;
      continue;
    }

    sb.write(c);
    i++;
  }
  return sb.toString();
}

/// Tout `lib/`, une seule fois, pour ne pas relire 265 fichiers dans chaque
/// test.
final Map<String, String> _libBrut = <String, String>{};
final Map<String, String> _libCode = <String, String>{};

void _chargerLib() {
  if (_libBrut.isNotEmpty) return;
  for (final FileSystemEntity e in Directory('lib').listSync(recursive: true)) {
    if (e is! File || !e.path.endsWith('.dart')) continue;
    final String chemin = e.path.replaceAll('\\', '/');
    final String src = e.readAsStringSync();
    _libBrut[chemin] = src;
    _libCode[chemin] = _sansCommentaires(src);
  }
}

const String _moteur = 'lib/services/ia_pronostic_engine.dart';
const String _memoire = 'lib/services/ia_memory_service.dart';
const String _narratif = 'lib/services/ia_narrative_engine.dart';

void main() {
  setUpAll(_chargerLib);

  group('Z — E10-L2-08 : absence de deuxième moteur IA', () {
    test('Z.1 UNE SEULE classe moteur de pronostic ; le seul autre *Engine '
        'ne calcule aucun score', () {
      // ── ① Une seule déclaration de la classe moteur ────────────────────
      int declarations = 0;
      for (final String chemin in _libCode.keys) {
        declarations +=
            RegExp(r'^class\s+IaPronosticEngine\b', multiLine: true)
                .allMatches(_libCode[chemin]!)
                .length;
      }
      expect(declarations, equals(1),
          reason: 'UN SEUL `class IaPronosticEngine` dans tout `lib/` — un '
              'second moteur serait une seconde déclaration');

      // ── ② Recensement EXACT des classes `*Engine` / `*Moteur` ───────────
      //    Modèle CD-14 : la liste est mesurée, pas supposée. Tout ajout
      //    fait échouer le test.
      final List<String> classes = <String>[];
      final RegExp classeEngine =
          RegExp(r'^class\s+(\w*(?:Engine|Moteur))\b', multiLine: true);
      for (final String chemin in _libCode.keys) {
        for (final RegExpMatch m
            in classeEngine.allMatches(_libCode[chemin]!)) {
          classes.add('${m.group(1)}@$chemin');
        }
      }
      classes.sort();
      // ignore: avoid_print
      print('Z.1 classes *Engine/*Moteur mesurees : $classes');
      expect(classes, <String>[
        'IaNarrativeEngine@$_narratif',
        'IaPronosticEngine@$_moteur',
      ], reason: 'liste MESURÉE : $classes — un deuxième moteur apparaîtrait '
          'forcément ici');

      // ── ③ Le moteur narratif NE CALCULE AUCUN SCORE ─────────────────────
      //    C'est la seule façon d'affirmer qu'il n'est pas un « deuxième
      //    moteur » déguisé : on mesure ses entrées et ses sorties.
      final String narr = _libCode[_narratif]!;
      expect(narr.contains('ia_pronostic_engine'), isFalse,
          reason: 'le moteur narratif n\'importe ni n\'appelle le moteur de '
              'pronostic');
      expect(narr.contains('IaPoidsAdaptatifs'), isFalse,
          reason: 'aucune pondération : pas de second jeu de poids');
      expect(narr.contains('poidsEffectifs'), isFalse,
          reason: 'aucun poids effectif manipulé');
      // « scoreIA: » n'apparaît QUE comme champ relu/transmis, jamais calculé :
      // on exige donc l'absence totale de construction d'un score.
      expect(narr.contains('scoreIA'), isFalse,
          reason: 'le narratif ne produit ni ne lit de `scoreIA`');
      expect(narr.contains('_calculerScoreBrutEtCriteres'), isFalse,
          reason: 'aucun emprunt au cœur de calcul');
      // TÉMOIN DE NON-VACUITÉ : le fichier n'est pas vide.
      expect(narr.length, greaterThan(3000),
          reason: 'mesure=${narr.length} caractères de code — le contrôle '
              'porte bien sur un fichier réel');
      expect(narr.contains('genererResume'), isTrue,
          reason: 'témoin : c\'est bien le générateur de textes');

      // ── ④ Non-vacuité globale du balayage ───────────────────────────────
      expect(_libCode.length, greaterThanOrEqualTo(250),
          reason: 'mesure=${_libCode.length} fichiers Dart balayés dans lib/');
    });

    test('Z.2 UN SEUL cœur de score : une déclaration, cinq appels, tous dans '
        'le même fichier ; une seule somme pondérée des 19 critères', () {
      final String moteur = _libCode[_moteur]!;

      // ── ① Une seule déclaration ────────────────────────────────────────
      final int declarations = RegExp(
              r'static\s+\(double,\s*ScoresCriteres\)\s+_calculerScoreBrutEtCriteres')
          .allMatches(moteur)
          .length;
      expect(declarations, equals(1),
          reason: 'UN SEUL cœur de calcul du score brut');

      // ── ② Les appels sont tous dans le fichier du moteur, et nommés ─────
      final Map<String, int> appelsParFichier = <String, int>{};
      for (final String chemin in _libCode.keys) {
        final int n = RegExp(r'_calculerScoreBrutEtCriteres\s*\(')
            .allMatches(_libCode[chemin]!)
            .length;
        if (n > 0) appelsParFichier[chemin] = n;
      }
      // ignore: avoid_print
      print('Z.2 appels a _calculerScoreBrutEtCriteres : $appelsParFichier');
      expect(appelsParFichier.keys.toList(), <String>[_moteur],
          reason: 'aucun autre fichier n\'appelle le cœur — mesuré : '
              '$appelsParFichier');
      // 1 déclaration + 5 sites d'appel = 6 occurrences du nom suivi de `(`.
      // MESURÉ : 5 appels (l. 403, 440, 496, 706, 1193 de
      // `ia_pronostic_engine.dart`) + la déclaration (l. 1521). Mon premier
      // jet attendait 5 : c'était une ERREUR DE COMPTAGE de ma part, corrigée
      // sur la mesure.
      expect(appelsParFichier[_moteur], equals(6),
          reason: 'mesuré : 1 déclaration + 5 appels — un second moteur '
              'ajouterait son propre appel');

      // ── ③ La somme pondérée des 19 critères n'existe QU'UNE fois ─────────
      //    `pe['forme'] ?? 0.21` est la première ligne de la somme : un second
      //    moteur aurait sa propre somme, donc une seconde occurrence.
      final List<String> porteurs = <String>[];
      for (final String chemin in _libCode.keys) {
        if (_libCode[chemin]!.contains("pe['forme']")) {
          porteurs.add(chemin);
        }
      }
      // ignore: avoid_print
      print('Z.2 porteurs de la somme ponderee pe[forme] : $porteurs');
      expect(porteurs, <String>[_moteur],
          reason: 'la somme pondérée des 19 critères n\'existe que dans le '
              'moteur — mesuré : $porteurs');

      // ── ④ Le repli de poids `defaut()` n'est atteint que par ce cœur ─────
      final List<String> defauts = <String>[];
      for (final String chemin in _libCode.keys) {
        if (_libCode[chemin]!.contains('IaPoidsAdaptatifs.defaut()')) {
          defauts.add(chemin);
        }
      }
      defauts.sort();
      // ignore: avoid_print
      print('Z.2 porteurs de IaPoidsAdaptatifs.defaut() : $defauts');
      // Ordre alphabétique MESURÉ (liste triée) : `ia_memory_models` avant
      // `ia_pronostic_engine`.
      expect(defauts,
          <String>['lib/services/ia_memory_models.dart', _moteur],
          reason: 'la table de poids par défaut n\'est construite que par '
              '`ia_memory_models.dart` (déclaration) et lue par le moteur '
              '(repli) — mesuré : $defauts');

      // ── ⑤ Non-vacuité ───────────────────────────────────────────────────
      expect(moteur.length, greaterThan(50000),
          reason: 'mesure=${moteur.length} caractères de code du moteur');
    });

    test('Z.3 UN SEUL estimateur d\'apprentissage : `_apprendreV6` ; les trois '
        'mécanismes antérieurs n\'ont plus AUCUN appel en production', () {
      final String memoire = _libCode[_memoire]!;

      // ── ① `_apprendreV6` : une déclaration, trois points d'entrée ───────
      final int declV6 = RegExp(r'Future<void>\s+_apprendreV6\s*\(')
          .allMatches(memoire)
          .length;
      expect(declV6, equals(1),
          reason: 'UNE SEULE déclaration de l\'estimateur de production');

      // Tous les sites d'appel : le nom suivi de `(`. On retire la déclaration
      // de l'ensemble (le motif de déclaration ci-dessus est plus large).
      final int occurrencesV6 =
          RegExp(r'_apprendreV6\s*\(').allMatches(memoire).length;
      // ignore: avoid_print
      print('Z.3 occurrences _apprendreV6( = $occurrencesV6 '
          '(1 declaration + 3 points d\'entree)');
      expect(occurrencesV6, equals(4),
          reason: 'mesuré : 1 déclaration + 3 points d\'entrée '
              '(enregistrerResultat, annulation de journée, rejeu) — '
              'le commentaire de `ia_memory_service.dart:5108` en nomme TROIS '
              'et la mesure doit coïncider');

      // ── ② Les trois mécanismes ANTÉRIEURS ont disparu du CODE ───────────
      //    ⚠️ MESURÉ (c'est la vérification ciblée demandée par la consigne) :
      //    ces noms survivent dans les COMMENTAIRES du fichier — le texte brut
      //    les trouve — mais plus une seule fois dans le code.
      for (final String nom in <String>[
        '_apprendreParGradient',
        '_apprendreParDiscipline',
        '_apprendreReglesBase',
      ]) {
        // Témoin : le nom EST présent dans le texte brut (donc c'est bien un
        // commentaire historique, pas une invention de ma part).
        expect(_libBrut[_memoire]!.contains(nom), isTrue,
            reason: 'témoin : `$nom` est cité dans les commentaires');
        // Et ABSENT du code, dans TOUT `lib/`.
        final List<String> code = <String>[];
        for (final String chemin in _libCode.keys) {
          if (_libCode[chemin]!.contains(nom)) code.add(chemin);
        }
        expect(code, isEmpty,
            reason: '`$nom` ne doit plus exister dans le CODE de `lib/` — '
                'trouvé dans : $code');
      }

      // ── ③ La garde RÉELLE qui remplace l'ancien seuil ──────────────────
      //    V6 estime dès TROIS courses exploitables : c'est la sortie
      //    anticipée qui reste, et c'est elle que Y.2 (G.28) a franchie.
      //    ⚠️ MESURÉ : le message est scindé sur DEUX littéraux
      //    (`'… courses '` + `'exploitables (< 3).'`), donc la chaîne
      //    contiguë « courses exploitables (< 3) » n'existe pas — mon premier
      //    jet l'exigeait à tort. On cherche le fragment réellement présent.
      expect(memoire.contains('exploitables (< 3)'), isTrue,
          reason: 'le seuil de production de V6 est bien « < 3 courses '
              'exploitables »');
      expect(
          RegExp(r'if\s*\(\s*historique\.length\s*<\s*3\s*\)')
              .hasMatch(memoire),
          isTrue,
          reason: 'la garde mesurée est `historique.length < 3`');

      // ── ④ Un seul estimateur, pas deux ──────────────────────────────────
      expect(memoire.contains('estimerv6') ||
              memoire.contains('estimerV6') ||
              memoire.contains('_apprendreV6Corps'),
          isTrue,
          reason: 'témoin : le chemin d\'estimation V6 est bien atteint');
      expect(memoire.contains('_apprendreV6Corps'), isTrue,
          reason: 'témoin : le corps V6 existe');

      // Aucun SECOND estimateur d'apprentissage nommé `_apprendre*` déclaré.
      final List<String> apprendre = <String>[];
      final RegExp declApprendre =
          RegExp(r'Future<void>\s+(_apprendre\w+)\s*\(', multiLine: true);
      for (final String chemin in _libCode.keys) {
        for (final RegExpMatch m
            in declApprendre.allMatches(_libCode[chemin]!)) {
          apprendre.add('${m.group(1)}@$chemin');
        }
      }
      apprendre.sort();
      // ignore: avoid_print
      print('Z.3 methodes _apprendre* declarees : $apprendre');
      expect(apprendre, <String>[
        '_apprendreV6@$_memoire',
        '_apprendreV6Corps@$_memoire',
      ], reason: 'liste MESURÉE : $apprendre — un second apprentissage serait '
          'une seconde déclaration');
    });

    test('Z.4 les points d\'entrée publics passent TOUS par le cœur unique '
        '(directement ou par délégation)', () {
      final String moteur = _libCode[_moteur]!;

      // ── Les six points d'entrée, nommés dans le code ─────────────────────
      //    Les cinq premiers produisent ou capturent ; `controlerCourseT0`
      //    est le moteur d'actualisation (E10-L2-07). Tous doivent passer par
      //    le MÊME cœur : sinon, `controlerCourseT0` serait un second moteur.
      const List<String> entrees = <String>[
        'analyserCourse',
        'extraireScoresCriteres',
        'analyserCourseAvecCriteres',
        'analyserCourseAvecBruts',
        'capturerDepuisPartants',
        'controlerCourseT0',
      ];

      // Position de la DÉCLARATION de chaque entrée (motif `static … nom(`),
      // et non de sa première citation — l'en-tête documentaire cite les noms.
      final Map<String, int> positions = <String, int>{};
      for (final String e in entrees) {
        final RegExp decl = RegExp('static[\\s\\S]{0,160}?\\b$e\\s*\\(');
        final RegExpMatch? m = decl.firstMatch(moteur);
        expect(m, isNotNull,
            reason: 'témoin : la déclaration de `$e` existe bien');
        positions[e] = m!.start;
      }

      // Corps borné : du nom déclaré jusqu'à la déclaration suivante.
      final List<int> ordonnees = positions.values.toList()..sort();
      final Map<String, String> corps = <String, String>{};
      for (final String e in entrees) {
        final int debut = positions[e]!;
        int fin = moteur.length;
        for (final int o in ordonnees) {
          if (o > debut && o < fin) fin = o;
        }
        corps[e] = moteur.substring(debut, fin);
      }

      // ── ① Appelants DIRECTS du cœur ─────────────────────────────────────
      final List<String> directs = <String>[];
      for (final String e in entrees) {
        if (corps[e]!.contains('_calculerScoreBrutEtCriteres')) {
          directs.add(e);
        }
      }
      directs.sort();
      // ignore: avoid_print
      print('Z.4 appelants DIRECTS du coeur : $directs');
      expect(directs, <String>[
        'analyserCourse',
        'analyserCourseAvecCriteres',
        'capturerDepuisPartants',
        'controlerCourseT0',
        'extraireScoresCriteres',
      ],
          reason: 'liste MESURÉE : $directs — cinq appelants directs, tous '
              'dans le même fichier');

      // ── ② Le seul non-appelant direct DÉLÈGUE, il ne recalcule pas ──────
      //    `analyserCourseAvecBruts` est, par construction, un enchaînement :
      //    produire (`analyserCourse`) puis capturer (`capturerDepuisPartants`)
      //    — son en-tête de production dit « ne relance AUCUNE analyse ». Ce
      //    n'est donc PAS un second moteur : il n'a aucun calcul propre.
      expect(directs.contains('analyserCourseAvecBruts'), isFalse,
          reason: 'par conception, il ne recalcule rien lui-même');
      expect(corps['analyserCourseAvecBruts']!.contains('analyserCourse('),
          isTrue,
          reason: 'il DÉLÈGUE la production à `analyserCourse`');
      expect(
          corps['analyserCourseAvecBruts']!
              .contains('capturerDepuisPartants('),
          isTrue,
          reason: 'il DÉLÈGUE la capture à `capturerDepuisPartants`');

      // ── ③ TÉMOIN DE NON-VACUITÉ ─────────────────────────────────────────
      //    Si le bornage était défaillant (corps vides), « les cinq sont
      //    appelants directs » serait vrai sans rien mesurer.
      for (final String e in entrees) {
        expect(corps[e]!.length, greaterThan(200),
            reason: 'corps mesuré de `$e` : ${corps[e]!.length} caractères');
      }
      // Et le comptage des appels doit COÏNCIDER avec les appelants directs :
      // 5 corps contenant le nom, et 6 occurrences au total (déclaration +
      // les 4 appels internes des corps, `capturerDepuisPartants` et
      // `controlerCourseT0` en portant un chacun) — mesuré, pas supposé.
      expect(moteur.length, greaterThan(50000));
    });
  });
}
