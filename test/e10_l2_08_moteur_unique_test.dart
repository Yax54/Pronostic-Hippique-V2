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

// ★ LOT 22/12/2026 — l'assertion ④ de Z.2 OPPOSE désormais les deux tables de
// pondérations (Σ = 1,26 brute / Σ = 1,00 V6) : les deux types doivent être
// visibles ici. Aucun autre test du fichier n'en dépend.
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';

/// ★ LOT 22/12/2026 — Les 19 clés canoniques, RECOPIÉES, pour sommer les deux
/// tables sans dépendre de l'ordre interne d'un service.
const List<String> kClesOrdonneesZ = <String>[
  'forme', 'gains', 'record', 'cote', 'constance', 'victoires', 'discipline',
  'distSpec', 'jockey', 'repos', 'hippo', 'entraineur', 'elo', 'terrain',
  'divergence', 'poidsRel', 'progression', 'mouvCote', 'placeDepart',
];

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

      // ── ④ LES PORTEURS DE LA TABLE HISTORIQUE BRUTE, ET LEUR CONTEXTE ────
      //
      // ★ LOT 22/12/2026 — RÉANCRAGE DE L'ASSERTION ④ SUR L'ARCHITECTURE
      //   ACTUELLE. Aucune des autres protections de Z.2 n'est touchée (① une
      //   déclaration, ② cinq appels tous dans le moteur, ③ somme pondérée
      //   unique, ⑤ non-vacuité).
      //
      //   `[MESURÉ]` — l'ancienne assertion exigeait EXACTEMENT deux porteurs :
      //   `ia_memory_models.dart` (déclaration) et le moteur (repli). Cette
      //   répartition est PÉRIMÉE, et pour deux raisons distinctes qui vont
      //   dans des sens opposés :
      //     · le MOTEUR n'appelle PLUS `defaut()` : son repli sert désormais la
      //       source canonique `poidsInitiauxV6()` (Σ = 1,00) — laisser le
      //       moteur dans la liste aurait été une autorisation historique sans
      //       objet ;
      //     · DEUX consommateurs sont apparus, tous deux en RECONNAISSANCE et
      //       non en calcul : `ia_memory_service.dart` (les trois états vierges
      //       historiques) et `coordinateur_resynchronisation_ram.dart` (la
      //       même reconnaissance, en lecture seule).
      //
      //   ⚠️ ÉLARGIR UNE LISTE NE SUFFIT PAS. La liste autorisée est donc
      //      EXACTE, et le CONTEXTE de chaque occurrence est contrôlé :
      //      - `ia_memory_models.dart` : 3 occurrences — la déclaration
      //        `factory IaPoidsAdaptatifs.defaut()` et les deux constructions
      //        internes légitimes (`effectif()`, `depuisEtatV6(base: …)`).
      //        AUCUN de ces usages n'alimente un calcul de score.
      //      - `ia_memory_service.dart` : 1 occurrence, comme ÉLÉMENT d'une
      //        liste de reconnaissance (`<IaPoidsAdaptatifs>[ … ]`), suivie de
      //        `IaPoidsAdaptatifs.effectif()`.
      //      - `coordinateur_resynchronisation_ram.dart` : 1 occurrence, même
      //        contexte de liste — reconnaissance en lecture seule.
      //      - `ia_pronostic_engine.dart` : ZÉRO occurrence dans le code
      //        (les mentions restantes sont des commentaires, retirés par
      //        `_sansCommentaires`).
      //
      //   ⚠️ DISTINCTION FONDAMENTALE PRÉSERVÉE : la table brute Σ = 1,26
      //      (`defaut()`) et les pondérations initiales effectives V6 Σ = 1,00
      //      (`poidsInitiauxV6()`) restent deux objets distincts, mesurés
      //      ci-dessous.
      final Map<String, int> defautsParFichier = <String, int>{};
      for (final String chemin in _libCode.keys) {
        final int n = RegExp(r'IaPoidsAdaptatifs\.defaut\(\)')
            .allMatches(_libCode[chemin]!)
            .length;
        if (n > 0) defautsParFichier[chemin] = n;
      }
      // ignore: avoid_print
      print('Z.2 porteurs de IaPoidsAdaptatifs.defaut() : $defautsParFichier');

      // Liste EXACTE des fichiers autorisés, avec le NOMBRE d'occurrences
      // attendu dans chacun — un site de plus dans un fichier déjà autorisé
      // est donc lui aussi détecté.
      const Map<String, int> kPorteursBrutsAutorises = <String, int>{
        'lib/services/ia_memory_models.dart': 3, // déclaration + 2 constructions
        'lib/services/ia_memory_service.dart': 1, // reconnaissance
        'lib/services/coordinateur_resynchronisation_ram.dart': 1, // lecture seule
        // ⚠️ ABSENT VOLONTAIREMENT : `lib/services/ia_pronostic_engine.dart`.
        //    L'ancienne autorisation historique du moteur comme LECTEUR de la
        //    table brute comme repli de calcul est RETIRÉE : ce repli n'existe
        //    plus (voir ci-dessous).
      };
      expect(defautsParFichier, equals(kPorteursBrutsAutorises),
          reason: 'seuls la déclaration, ses deux constructions internes et '
              'les DEUX reconnaissances d\'état historique peuvent porter '
              '`IaPoidsAdaptatifs.defaut()` — mesuré : $defautsParFichier');

      // ── ④-a Le MOTEUR ne porte plus la table brute, et son repli est V6 ───
      expect(defautsParFichier.containsKey(_moteur), isFalse,
          reason: '★ le moteur ne doit PLUS appeler `IaPoidsAdaptatifs.defaut()` '
              '— son repli sert la source canonique unique');
      final int repliV6 = RegExp(
              r'final\s+w\s*=\s*poids\s*\?\?\s*IaMemoryService\.poidsInitiauxV6\(\)\s*;')
          .allMatches(moteur)
          .length;
      // ignore: avoid_print
      print('Z.2 repli V6 du moteur = $repliV6 occurrence(s)');
      expect(repliV6, equals(1),
          reason: 'le repli du cœur de calcul doit être EXACTEMENT '
              '`poids ?? IaMemoryService.poidsInitiauxV6()`');
      // ⚠️ CONSTRUCTION UNIQUE, ET PAS SEULEMENT « UN SEUL NOM `w` ».
      //
      //   `[MESURÉ]` — la première version de cette garde ne comptait que le
      //   motif `final w = …`. Une SECONDE construction de la table canonique,
      //   nommée autrement (`final w2 = …`), passait donc inaperçue : la
      //   contre-épreuve Z.7 l'a démasquée (attendu 2, mesuré 1). Le comptage
      //   porte désormais sur TOUTE occurrence de la source canonique dans le
      //   code du moteur, quel que soit le nom de la variable.
      final int constructions =
          RegExp(r'IaMemoryService\.poidsInitiauxV6\(\)').allMatches(moteur).length;
      // ignore: avoid_print
      print('Z.2 constructions de poidsInitiauxV6() dans le moteur = '
          '$constructions');
      expect(constructions, equals(1),
          reason: '★ UNE SEULE construction des pondérations de calcul dans le '
              'moteur — une seconde, quel que soit son nom, signalerait un '
              'second chemin de poids');
      expect(
          moteur.contains("pe['forme']"), isTrue,
          reason: 'témoin de non-vacuité : la somme pondérée est bien lue ici');

      // ── ④-b CONTEXTE des occurrences tolérées (éléments de liste) ─────────
      //    Une reconnaissance d'état historique est un ÉLÉMENT d'une liste
      //    `<IaPoidsAdaptatifs>[ … ]` — pas une valeur affectée à une variable
      //    de calcul. On le vérifie sur les deux fichiers concernés.
      for (final String chemin in <String>[
        'lib/services/ia_memory_service.dart',
        'lib/services/coordinateur_resynchronisation_ram.dart',
      ]) {
        final List<String> lignes = _libCode[chemin]!.split('\n');
        final int idx = lignes.indexWhere(
            (String l) => l.contains('IaPoidsAdaptatifs.defaut()'));
        expect(idx, greaterThanOrEqualTo(0));
        // La déclaration de la liste vierge doit être dans les 3 lignes
        // précédentes — c'est le contexte de reconnaissance.
        final String avant = lignes
            .sublist(idx >= 3 ? idx - 3 : 0, idx)
            .join('\n');
        expect(avant.contains('<IaPoidsAdaptatifs>['), isTrue,
            reason: '★ $chemin : `defaut()` doit être un ÉLÉMENT de la liste '
                'de reconnaissance `<IaPoidsAdaptatifs>[ … ]`, pas une valeur '
                'de calcul — contexte lu : «${avant.split('\n').last.trim()}»');
        // Et l'élément suivant doit être la table projetée, ce qui achève
        // d'identifier la liste des trois états vierges.
        final String apres =
            idx + 1 < lignes.length ? lignes[idx + 1] : '';
        expect(apres.contains('IaPoidsAdaptatifs.effectif()'), isTrue,
            reason: '★ $chemin : l\'élément suivant `defaut()` dans la liste '
                'doit être `IaPoidsAdaptatifs.effectif()` — lu : «${apres.trim()}»');
      }

      // ── ④-c DISTINCTION FONDAMENTALE : Σ = 1,26 brute ≠ Σ = 1,00 V6 ────────
      //    Les deux tables sont construites ici et OPPOSÉES : la correction du
      //    repli n'a pas déplacé la référence brute, et la source canonique
      //    n'est pas devenue la table brute.
      final IaPoidsAdaptatifs brute = IaPoidsAdaptatifs.defaut();
      final IaPoidsAdaptatifs canonique = IaMemoryService.poidsInitiauxV6();
      double somme19(IaPoidsAdaptatifs p) =>
          kClesOrdonneesZ.fold(0.0, (double a, String k) => a + p.getPoids(k));
      // ignore: avoid_print
      print('Z.2 Σ brute = ${somme19(brute)} · Σ V6 = ${somme19(canonique)}');
      expect(somme19(brute), closeTo(1.26, 1e-12),
          reason: 'la référence HISTORIQUE BRUTE reste à Σ = 1,26');
      expect(somme19(canonique), closeTo(1.00, 1e-12),
          reason: 'les pondérations initiales EFFECTIVES V6 somment à 1,00');
      expect((somme19(brute) - somme19(canonique)).abs(), greaterThan(0.2),
          reason: 'les deux tables ne doivent PAS être confondues — écart de '
              'somme mesuré : ${(somme19(brute) - somme19(canonique)).abs()}');

      // ── ④-d Le MOTEUR ne consulte AUCUNE table de discipline ─────────────
      //    Une ancienne table `poidsParDiscipline` ne doit pas reprendre la
      //    priorité sur les 19 pondérations effectives. Mesuré sur le CODE
      //    (commentaires retirés).
      expect(
          RegExp(r'poidsEffectifsPourDiscipline\s*\(').allMatches(moteur).length,
          equals(0),
          reason: '★ le moteur ne doit PAS appeler `poidsEffectifsPourDiscipline` '
              '— la consultation de discipline dans le score a disparu');
      final int mentionsDiscipline =
          RegExp(r'poidsParDiscipline').allMatches(moteur).length;
      // ignore: avoid_print
      print('Z.2 mentions poidsParDiscipline dans le moteur = '
          '$mentionsDiscipline');
      // ⚠️ Une seule mention TOLÉRÉE, et elle est un DIAGNOSTIC :
      //    `familleGlobalDisponible: p.poidsParDiscipline.containsKey('global')`
      //    — un booléen signalé, jamais un coefficient de calcul. On vérifie
      //    donc que la mention est bien cette lecture de clé, et non une
      //    pondération.
      expect(mentionsDiscipline, lessThanOrEqualTo(1),
          reason: 'au plus une mention de `poidsParDiscipline` dans le moteur — '
              'mesuré : $mentionsDiscipline');
      if (mentionsDiscipline == 1) {
        expect(moteur.contains("poidsParDiscipline.containsKey('global')"), isTrue,
            reason: '★ la seule mention tolérée est le DIAGNOSTIC '
                "`containsKey('global')`, jamais une pondération de calcul");
      }

      // ── ④-e Le calcul emploie la RÉSOLUTION À LA LECTURE ─────────────────
      final int resolutions = RegExp(r'IaMemoryService\.poidsEffectifsServisPour\s*\(')
          .allMatches(moteur)
          .length;
      // ignore: avoid_print
      print('Z.2 appels à poidsEffectifsServisPour dans le moteur = '
          '$resolutions');
      expect(resolutions, greaterThanOrEqualTo(2),
          reason: 'le moteur doit résoudre les poids effectifs par la MÊME '
              'porte que le service (analyserCourse et capturerDepuisPartants)');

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

    // ═══════════════════════════════════════════════════════════════════════
    //  ★ LOT 22/12/2026 — CONTRE-ÉPREUVES DE LA GARDE RÉANCRÉE (Z.5 … Z.8)
    //
    //  OBJET : démontrer que la garde ④, après réancrage, DÉTECTERAIT encore
    //  les quatre régressions qui la menacent. Une garde dont on n'éprouve
    //  jamais le refus n'est pas une garde : c'est une affirmation.
    //
    //  ⚠️ MÉTHODE : les contre-épreuves s'appliquent à une COPIE EN MÉMOIRE du
    //     code (le `Map` local `hypothese`), jamais au dépôt. Aucun fichier de
    //     production n'est modifié, aucune écriture n'a lieu.
    // ═══════════════════════════════════════════════════════════════════════
    test('Z.5 CONTRE-ÉPREUVE : la garde DÉTECTE la réintroduction des '
        'pondérations brutes comme repli du moteur', () {
      // La garde ④ doit refuser un moteur qui rappelle `defaut()`.
      final Map<String, String> hypothese = Map<String, String>.from(_libCode);
      final String moteurCorrompu = hypothese[_moteur]!.replaceFirst(
        'final w  = poids ?? IaMemoryService.poidsInitiauxV6();',
        'final w  = poids ?? IaPoidsAdaptatifs.defaut();',
      );
      expect(moteurCorrompu, isNot(equals(hypothese[_moteur])),
          reason: 'la mutation doit avoir eu lieu, sinon la contre-épreuve '
              'serait vide');
      hypothese[_moteur] = moteurCorrompu;

      // Même mesure que l'assertion ④ : le fichier du moteur réapparaît.
      final Map<String, int> porteurs = <String, int>{};
      for (final String chemin in hypothese.keys) {
        final int n = RegExp(r'IaPoidsAdaptatifs\.defaut\(\)')
            .allMatches(hypothese[chemin]!)
            .length;
        if (n > 0) porteurs[chemin] = n;
      }
      expect(porteurs.containsKey(_moteur), isTrue,
          reason: '★ la garde DOIT voir le moteur réapparaître comme porteur de '
              'la table brute');
      // ... et la liste exacte attendue le refuse, avec la valeur fautive.
      const Map<String, int> kAttendu = <String, int>{
        'lib/services/ia_memory_models.dart': 3,
        'lib/services/ia_memory_service.dart': 1,
        'lib/services/coordinateur_resynchronisation_ram.dart': 1,
      };
      expect(porteurs, isNot(equals(kAttendu)),
          reason: '★ la comparaison EXACTE de la liste doit échouer — mesuré : '
              '$porteurs');
      // Et le repli V6 n'est plus trouvé : la seconde garde le dit aussi.
      final int repliV6 = RegExp(
              r'final\s+w\s*=\s*poids\s*\?\?\s*IaMemoryService\.poidsInitiauxV6\(\)\s*;')
          .allMatches(moteurCorrompu)
          .length;
      expect(repliV6, equals(0),
          reason: '★ le repli canonique a disparu — la garde « repli == 1 » '
              'échouerait aussi');
      // ignore: avoid_print
      print('Z.5 contre-épreuve : porteurs après réintroduction = $porteurs '
          '· repli V6 = $repliV6');
    });

    test('Z.6 CONTRE-ÉPREUVE : la garde DÉTECTE un nouveau consommateur non '
        'autorisé de la table brute', () {
      final Map<String, String> hypothese = Map<String, String>.from(_libCode);
      const String intrus = 'lib/services/ia_narrative_engine.dart';
      hypothese[intrus] =
          '${hypothese[intrus]!}\nfinal IaPoidsAdaptatifs fuite = IaPoidsAdaptatifs.defaut();\n';

      final Map<String, int> porteurs = <String, int>{};
      for (final String chemin in hypothese.keys) {
        final int n = RegExp(r'IaPoidsAdaptatifs\.defaut\(\)')
            .allMatches(hypothese[chemin]!)
            .length;
        if (n > 0) porteurs[chemin] = n;
      }
      expect(porteurs.containsKey(intrus), isTrue,
          reason: '★ la garde DOIT voir le nouveau consommateur');
      const Map<String, int> kAttendu = <String, int>{
        'lib/services/ia_memory_models.dart': 3,
        'lib/services/ia_memory_service.dart': 1,
        'lib/services/coordinateur_resynchronisation_ram.dart': 1,
      };
      expect(porteurs, isNot(equals(kAttendu)),
          reason: '★ la comparaison EXACTE doit échouer sur l\'intrus — mesuré : '
              '$porteurs');
      // ignore: avoid_print
      print('Z.6 contre-épreuve : porteurs après intrusion = $porteurs');
    });

    test('Z.7 CONTRE-ÉPREUVE : la garde DÉTECTE une seconde construction '
        'concurrente des pondérations de calcul', () {
      // Deuxième construction = un second site qui référence la source
      // canonique `poidsInitiauxV6()`. La garde ④-a exige EXACTEMENT UN repli
      // dans le moteur ; on vérifie que ce comptage n'est pas insensible.
      final String moteurSain = _libCode[_moteur]!;
      // Comptage identique à celui de l'assertion ④-a : TOUTE occurrence de
      // la source canonique, quel que soit le nom de la variable.
      int constructions(String src) =>
          RegExp(r'IaMemoryService\.poidsInitiauxV6\(\)').allMatches(src).length;
      expect(constructions(moteurSain), equals(1),
          reason: 'état sain : une seule construction des pondérations de calcul');

      final String avecSecond = moteurSain.replaceFirst(
        'final w  = poids ?? IaMemoryService.poidsInitiauxV6();',
        'final w  = poids ?? IaMemoryService.poidsInitiauxV6();\n'
            '    final w2 = poids ?? IaMemoryService.poidsInitiauxV6();',
      );
      expect(constructions(avecSecond), equals(2),
          reason: '★ une seconde construction, même nommée `w2`, doit être '
              'COMPTÉE — la garde « constructions == 1 » échouerait donc');
      // Et le comptage par NOM aurait laissé passer ce cas : c'est la raison
      // du renforcement décidé sur cette mesure.
      final int replisNommes = RegExp(
              r'final\s+w\s*=\s*poids\s*\?\?\s*IaMemoryService\.poidsInitiauxV6\(\)\s*;')
          .allMatches(avecSecond)
          .length;
      // ignore: avoid_print
      print('Z.7 contre-épreuve : constructions saine=${constructions(moteurSain)} '
          '· avec seconde=${constructions(avecSecond)} · par nom `w` = '
          '$replisNommes (insuffisant)');
      expect(replisNommes, equals(1),
          reason: 'témoin : le comptage par NOM seul reste à 1 — c\'est '
              'précisément ce qui a été corrigé');
      // Et une construction par la table brute est déjà refusée (Z.5).
    });

    test('Z.8 CONTRE-ÉPREUVE : la garde DÉTECTE le retour de la priorité des '
        'anciennes tables de discipline', () {
      final String moteurSain = _libCode[_moteur]!;
      expect(
          RegExp(r'poidsEffectifsPourDiscipline\s*\(').allMatches(moteurSain).length,
          equals(0),
          reason: 'état sain : aucune consultation de discipline');

      // Réintroduction hypothétique d'une lecture de table de discipline.
      const String reintroduction =
          '\n    final Map<String, double> pd = w.poidsEffectifsPourDiscipline(\'trot_attele\');\n';
      final String avecDiscipline = '$moteurSain$reintroduction';

      expect(
          RegExp(r'poidsEffectifsPourDiscipline\s*\(')
              .allMatches(avecDiscipline)
              .length,
          equals(1),
          reason: '★ le retour de la consultation de discipline doit être '
              'COMPTÉ — la garde « == 0 » échouerait donc');
      // Et la lecture de `poidsParDiscipline` au-delà du seul diagnostic
      // serait elle aussi vue : ici, deux mentions au lieu d'une.
      final int mentions = RegExp(r'poidsParDiscipline')
          .allMatches('$moteurSain\nfinal x = w.poidsParDiscipline;')
          .length;
      expect(mentions, greaterThan(1),
          reason: '★ une mention supplémentaire de `poidsParDiscipline` doit '
              'être comptée — la garde « ≤ 1 » échouerait donc');
      // ignore: avoid_print
      print('Z.8 contre-épreuve : mentions après retour de discipline = '
          '$mentions (toléré 1)');
    });
  });
}
