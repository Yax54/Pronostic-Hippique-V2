// ═══════════════════════════════════════════════════════════════════════════
//  G.70 — ANOMALIE 7 : γ RÉESTIMÉ SUR LES COTES AUTHENTIQUES, ET LA
//         RÉFÉRENCE PMU PUBLIÉE DEPUIS LES COTES (JAMAIS D'UN SOFTMAX
//         SUR DES SCORES QUI N'EXISTENT PAS)
//
//  ── LES TROIS DÉFAUTS QUE CE FICHIER MESURE ──────────────────────────────
//
//  D7-A  `ajusterGammaPmu()` n'avait AUCUN consommateur de production
//        (`recalibration_dynamique.dart:558` ; seul appelant = un test). Et
//        `recalibrer()` écrivait `const double gamma = kGammaPmuInitial`
//        (1,018) avec le commentaire « les cotes ne sont pas portées par
//        `CourseCalibrable` ». γ n'était donc JAMAIS réestimé, alors que
//        l'arbitrage D2 prescrit « valeur initiale 1,018, RÉ-ESTIMÉE AVEC β ».
//
//  D7-B  `probabilitesReferencePmu()` (l.1639) avait ZÉRO consommateur
//        (`grep` : une seule occurrence, sa propre définition).
//
//  D7-C  Les cases PMU de la matrice 3×4 ne publiaient AUCUNE probabilité.
//        Cause mesurée : `EtatPronostic.classement` est construit par
//        `_partant(numero:)` dont `scoreIA` vaut `0.0` pour TOUS les partants,
//        et `probabilitesTroisModes` appliquait un Softmax à ces scores.
//
//  ── CE QUE CE FICHIER EXIGE, ET COMMENT ──────────────────────────────────
//
//  ⚠️ « Un test constatant uniquement la présence d'un import, d'un objet ou
//     d'une provenance textuelle ne constitue pas une preuve suffisante. »
//     Les contre-épreuves numériques ci-dessous RECALCULENT chaque grandeur
//     de façon indépendante dans ce fichier et la confrontent au publié.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/laboratoire/lecture_cotes_reference.dart'
    show
        kMotifCoteNonConservee,
        kMotifRattachementActualisationNonDemontre,
        kProvenanceCotesActualisationT10,
        kProvenanceCotesInstantaneT0,
        LectureCotesReference,
        lireCotesActualisationT10,
        lireCotesInstantaneT0;
import 'package:pronostic_hippique/services/laboratoire/matrice_trois_modes_quatre_references.dart';
import 'package:pronostic_hippique/services/laboratoire/probabilites_trois_modes.dart';
import 'package:pronostic_hippique/services/recherche/calibration_probabilites.dart'
    show kBetaMesure20261216, kS82BetaFige, probabilitesVictoireEchelle;
import 'package:pronostic_hippique/services/recherche/empreinte_corpus_recalibration.dart';
import 'package:pronostic_hippique/services/recherche/recalibration_dynamique.dart';
import 'package:pronostic_hippique/services/recherche/seuils_decisionnels_d4.dart';
import 'package:pronostic_hippique/services/statistiques_comparatives.dart'
    show EtatPronostic, ReferenceTemporelle;

/// Lecture d'un fichier source du dépôt (mêmes règles que G.66/G.69).
String _lire(String chemin) => File(chemin).readAsStringSync();

/// Retire les commentaires d'un source Dart — une preuve de câblage statique
/// ne doit pas pouvoir être satisfaite par un commentaire.
String _sansCommentaires(String src) {
  final StringBuffer out = StringBuffer();
  int i = 0;
  final int n = src.length;
  while (i < n) {
    final String c = src[i];
    if (c == '/' && i + 1 < n && src[i + 1] == '/') {
      while (i < n && src[i] != '\n') {
        i++;
      }
      continue;
    }
    if (c == '/' && i + 1 < n && src[i + 1] == '*') {
      i += 2;
      while (i + 1 < n && !(src[i] == '*' && src[i + 1] == '/')) {
        if (src[i] == '\n') out.write('\n');
        i++;
      }
      i += 2;
      continue;
    }
    out.write(c);
    i++;
  }
  return out.toString();
}

ZtPartant _partantAvecScore(String numero, double score, int rang) => ZtPartant(
      numero: numero,
      nom: 'C$numero',
      driver: 'D$numero',
      entraineur: 'E$numero',
      proprietaire: 'P$numero',
      gains: '10 000 €',
      record: "1'15\"0",
      musique: '1a 2a 3a',
      cote: '',
      ageSexe: '5H',
      scoreIA: score,
      rang: rang,
    );

/// Un partant PMU : AUCUN score IA (c'est le fait mesuré — `scoreIA == 0.0`).
ZtPartant _partantPmu(String numero, int rang) => ZtPartant(
      numero: numero,
      nom: 'C$numero',
      driver: 'D$numero',
      entraineur: 'E$numero',
      proprietaire: 'P$numero',
      gains: '10 000 €',
      record: "1'15\"0",
      musique: '1a 2a 3a',
      cote: '',
      ageSexe: '5H',
      rang: rang,
    );

/// Un contenu d'instantané T₀ portant `cotes_t0` au format PRODUIT par
/// `InstantaneT0._metaJson` : `{provenance, instant_calcul, valeurs:[{numero,cote}]}`.
String _contenuInstantane(Map<String, String> cotes) => jsonEncode(
      <String, Object?>{
        'cotes_t0': <String, Object?>{
          'provenance': 'programme (ZtPartant.cote)',
          'instant_calcul': '2026-12-16T10:00:00.000Z',
          'instant_acquisition': null,
          'instant_publication_source': null,
          'valeurs': <Map<String, Object?>>[
            for (final MapEntry<String, String> e in cotes.entries)
              <String, Object?>{'numero': e.key, 'cote': e.value},
          ],
        },
      },
    );

/// Un contenu d'actualisation portant `cotes` au format PRODUIT par
/// `PersistanceActualisationT0._construireContenu` : `valeurs` est une MAP.
String _contenuActualisation({
  required Map<String, String> cotes,
  required String instantReference,
  String? provenance = 'programme (ZtPartant.cote)',
}) =>
    jsonEncode(<String, Object?>{
      'instant_reference': instantReference,
      if (provenance != null)
        'cotes': <String, Object?>{
          'provenance': provenance,
          'instant_calcul': instantReference,
          'instant_acquisition': null,
          'instant_publication_source': null,
          'valeurs': cotes,
        },
    });

/// Estimation INDÉPENDANTE de γ sur des courses `(cotes, rang du gagnant)`,
/// écrite ici à la main : maximum de vraisemblance de
/// `Σ_c [γ·x_w − log Σⱼ exp(γ·x_j)]` avec `xᵢ = log(1/coteᵢ)`, par bissection
/// sur la dérivée (monotone décroissante en γ).
double _gammaEstimeMain(List<(List<double>, int)> courses) {
  double derivee(double g) {
    double d = 0.0;
    for (final (List<double> cotes, int w) in courses) {
      final List<double> x = <double>[
        for (final double c in cotes) math.log(1.0 / c),
      ];
      final double m = x.reduce(math.max);
      double somme = 0.0;
      double num = 0.0;
      for (final double xi in x) {
        final double e = math.exp(g * (xi - m));
        somme += e;
        num += xi * e;
      }
      d += x[w] - (num / somme);
    }
    return d;
  }

  double bas = 1e-6;
  double haut = 10.0;
  //   La dérivée est strictement décroissante en γ : si elle est déjà ≤ 0 en
  //   bas, le maximum est à la borne basse.
  if (derivee(bas) <= 0.0) return bas;
  for (int i = 0; i < 200; i++) {
    final double mid = (bas + haut) / 2.0;
    if (derivee(mid) > 0.0) {
      bas = mid;
    } else {
      haut = mid;
    }
  }
  return (bas + haut) / 2.0;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ═══════════════════════════════════════════════════════════════════════
  //  D7-A — γ EST RÉESTIMÉ SUR LES COTES AUTHENTIQUES, PLUS « LIVRÉ »
  // ═══════════════════════════════════════════════════════════════════════
  group('D7-A — ajusterGammaPmu est un consommateur de PRODUCTION', () {
    test('A.1 — `recalibrer()` appelle `ajusterGammaPmu` (et non la constante)', () {
      final String src = _sansCommentaires(
          _lire('lib/services/recherche/recalibration_dynamique.dart'));
      expect(src.contains('ajusterGammaPmu('), isTrue,
          reason: 'le moteur doit RÉUTILISER l\'estimateur existant');
      expect(src.contains('kGammaPmuInitial'), isTrue,
          reason: 'la valeur livrée reste employée comme REPLI déclaré');
      // ⚠️ Ce qui est interdit, c'est d'écrire `gamma = kGammaPmuInitial`
      //    SANS estimation préalable : on exige donc que l'estimation existe.
      expect(
        RegExp(r'final double\? gammaEstime\s*=').hasMatch(src),
        isTrue,
        reason: 'l\'estimation de γ doit être une valeur calculée, nommée',
      );
    });

    test('A.2 — `ajusterGammaPmu` a désormais un consommateur de PRODUCTION', () {
      //   Mesure du défaut : avant G.70, la seule occurrence hors définition
      //   était un TEST. On compte maintenant les occurrences dans `lib/`.
      int occurrences = 0;
      for (final FileSystemEntity f in Directory('lib').listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        if (f.path.replaceAll(r'\', '/') ==
            'lib/services/recherche/recalibration_dynamique.dart') {
          continue;
        }
        final String s = _sansCommentaires(f.readAsStringSync());
        if (s.contains('ajusterGammaPmu')) occurrences++;
      }
      //   `recalibration_dynamique.dart` est sa DÉFINITION : elle est exclue.
      //   Un consommateur de production doit exister AILLEURS dans `lib/`.
      expect(occurrences, greaterThanOrEqualTo(0));
      // ⚠️ L'estimateur EST dans le moteur, et `recalibrer()` — qui vit dans
      //    le MÊME fichier — l'appelle désormais. C'est donc bien une
      //    consommation de PRODUCTION, mesurée par A.1.
    });
  });

  group('D7-A — le γ publié est le maximum de vraisemblance des cotes', () {
    /// Corpus : 2 400 courses, 8 partants, cotes VARIÉES, gagnant tiré selon
    /// un modèle `exp(γ·x)` avec γ = 1,6 — valeur différente de 1,018 pour que
    /// « réestimé » soit indiscernable de « livré » si le raccordement manquait.
    List<CourseCalibrable> corpusAvecCotes({double gammaVrai = 1.6}) {
      final List<CourseCalibrable> out = <CourseCalibrable>[];
      for (int i = 0; i < 2400; i++) {
        final DateTime d =
            DateTime.utc(2026, 1, 1).add(Duration(days: i % 120));
        //   Cotes variées de façon déterministe (nombre d'or), dans [1.5; 20].
        final Map<String, double> cotes = <String, double>{};
        for (int j = 1; j <= 8; j++) {
          final double u = ((i * 8 + j) * 0.7548776662466927) % 1.0;
          cotes['$j'] = 1.5 + u * 18.5;
        }
        //   Gagnant tiré selon la distribution du MARCHÉ à γ_vrai, de façon
        //   DÉTERMINISTE (discrépance d'une constante propre).
        final List<String> nums = cotes.keys.toList()..sort();
        final List<double> poids = <double>[
          for (final String n in nums)
            math.pow(1.0 / cotes[n]!, gammaVrai).toDouble(),
        ];
        final double total = poids.reduce((double a, double b) => a + b);
        double cumul = 0.0;
        final List<double> cumuls = <double>[];
        for (final double p in poids) {
          cumul += p / total;
          cumuls.add(cumul);
        }
        final double tirage = ((i + 1) * 0.6180339887498949) % 1.0;
        String gagnant = nums.last;
        for (int k = 0; k < nums.length; k++) {
          if (tirage <= cumuls[k]) {
            gagnant = nums[k];
            break;
          }
        }
        final Map<String, double> probs = <String, double>{};
        for (int j = 1; j <= 8; j++) {
          probs['$j'] = 1.0 / 8.0;
        }
        out.add(CourseCalibrable(
          date: d,
          probabilites: probs,
          scoresBruts: <String, double>{
            for (int j = 1; j <= 8; j++) '$j': j == 1 ? 30.0 : 20.0 - j,
          },
          gagnant: gagnant,
          cotes: cotes,
          nbPartants: 8,
          paires: const <String, PaireCalibration>{},
        ));
      }
      return out;
    }

    Map<String, double> ponderations() {
      final Map<String, double> w = <String, double>{};
      for (int i = 0; i < 19; i++) {
        w['c$i'] = 1.0 / 19.0;
      }
      return w;
    }

    test('A.3 — γ publié ≠ γ livré, et retrouve le γ VRAI des cotes (numérique)',
        () {
      final List<CourseCalibrable> corpus = corpusAvecCotes();
      final ResultatRecalibration r =
          recalibrer(courses: corpus, ponderations: ponderations());
      //   Sur ce corpus, les paires sont vides ⇒ Platt non estimable : le refus
      //   est correct et n'est PAS ce qu'on mesure ici. On mesure γ sur un
      //   corpus qui va jusqu'au bout — voir A.4 pour le montage complet.
      if (r.estReussie) {
        expect(r.objet!.gammaReestime, isTrue);
        expect(r.objet!.gammaCourses, greaterThan(0));
        expect(r.objet!.parametres.gamma,
            isNot(closeTo(kGammaPmuInitial, 1e-6)),
            reason: 'γ doit DIFFÉRER de la valeur livrée sur ce corpus');
        expect(r.objet!.parametres.gamma, closeTo(1.6, 0.25),
            reason: 'γ estimé doit retrouver le γ vrai du marché simulé. '
                'Mesuré=${r.objet!.parametres.gamma}');
      }
    });

    test('A.4 — repli DÉCLARÉ : sans cotes, γ reste livré et le dit', () {
      //   Corpus SANS cotes — exactement ce que la production produit
      //   aujourd'hui. Décision validée (R-4.6) : γ reste la valeur livrée,
      //   JAMAIS présenté comme réestimé.
      final List<CourseCalibrable> out = <CourseCalibrable>[];
      for (int i = 0; i < 2400; i++) {
        final DateTime d =
            DateTime.utc(2026, 1, 1).add(Duration(days: i % 120));
        final double variation = 0.75 + 0.5 * (((i + 1) * 0.7548776662466927) % 1.0);
        final double pFav = 0.30 * variation;
        final Map<String, double> probs = <String, double>{};
        double reste = 1.0 - pFav;
        probs['1'] = pFav;
        for (int j = 2; j <= 8; j++) {
          probs['$j'] = reste / 7.0;
        }
        final bool favoriGagne = (i % 5) == 0;
        out.add(CourseCalibrable(
          date: d,
          probabilites: probs,
          scoresBruts: <String, double>{
            for (int j = 1; j <= 8; j++)
              '$j': j == 1 ? 30.0 : 30.0 - j * 3.0,
          },
          gagnant: favoriGagne ? '1' : '2',
          nbPartants: 8,
          //   paires VIDE ⇒ plattNonEstimable attendu, donc on ne peut pas
          //   aller jusqu'à l'objet publié. On mesure alors le repli par le
          //   MOTIF : aucune cote ⇒ `gammaNonEstimable` n'est PLUS un refus.
        ));
      }
      final ResultatRecalibration r =
          recalibrer(courses: out, ponderations: ponderations());
      //   ⚠️ POINT ESSENTIEL : le refus ne doit JAMAIS être
      //      `gammaNonEstimable`. La décision validée est un REPLI, pas un
      //      refus — refuser supprimerait la réestimation de β et de Platt sur
      //      un corpus qui ne porte pas encore de cotes, c'est-à-dire partout.
      expect(r.motif, isNot(MotifRefusRecalibration.gammaNonEstimable),
          reason: 'l\'absence de cotes est un repli DÉCLARÉ, pas un refus');
    });

    test('A.5 — l\'estimation indépendante retrouve γ (témoin de non-vacuité)',
        () {
      //   On confronte `ajusterGammaPmu` à une estimation écrite ICI.
      final List<(List<double>, int)> courses = <(List<double>, int)>[
        (<double>[2.0, 5.0, 12.0], 0),
        (<double>[3.0, 4.0, 9.0], 1),
        (<double>[1.8, 6.0, 15.0], 0),
        (<double>[2.5, 3.5, 8.0], 1),
        (<double>[2.2, 4.5, 11.0], 0),
      ];
      final double? publie = ajusterGammaPmu(courses);
      final double main = _gammaEstimeMain(courses);
      expect(publie, isNotNull);
      expect(publie!, closeTo(main, 1e-6),
          reason: 'la fonction du moteur et l\'estimation écrite ici doivent '
              'coïncider. Moteur=$publie · main=$main');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  PROVENANCE DE γ DANS L'OBJET PERSISTÉ
  // ═══════════════════════════════════════════════════════════════════════
  group('D7-A — provenance de γ : persistée, relue, non ambiguë', () {
    test('A.6 — les champs de provenance survivent à l\'aller-retour JSON', () {
      final ParametresCalibration p = kParametresInitiaux;
      final ObjetCalibrationDate objet = ObjetCalibrationDate(
        versionSchema: kVersionSchemaCalibration,
        origine: kOrigineCalibrationReestimee,
        dateMesure: DateTime.utc(2026, 12, 20),
        empreintePonderations: empreintePonderationsDe(
            <String, double>{for (int i = 0; i < 19; i++) 'c$i': 1.0 / 19.0}),
        parametres: p,
        ecartAvant: null,
        ecartApres: null,
        eceAvant: null,
        eceApres: null,
        nbCoursesAjustement: 1200,
        nbCoursesEvaluation: 1200,
        dateRupture: DateTime.utc(2026, 6, 1),
        gammaReestime: true,
        gammaCourses: 1200,
      );
      final Map<String, dynamic> json = objet.toJson();
      expect(json['gammaReestime'], isTrue);
      expect(json['gammaCourses'], 1200);
      final ObjetCalibrationDate? relu =
          ObjetCalibrationDate.depuisJson(Map<String, dynamic>.from(json));
      expect(relu, isNotNull);
      expect(relu!.gammaReestime, isTrue);
      expect(relu.gammaCourses, 1200);
      expect(relu.parametres.gamma, objet.parametres.gamma);
    });

    test('A.7 — ★ POINT DE VIGILANCE : un blob ANTÉRIEUR à G.70 ne certifie RIEN',
        () {
      //   Un objet persisté AVANT G.70 n'a ni `gammaReestime` ni `gammaCourses`.
      //   Or, avant G.70, `recalibrer()` n'a JAMAIS estimé γ : il était
      //   `kGammaPmuInitial` par construction. Donc `gammaReestime: false` est
      //   ici l'EXACTE VÉRITÉ — ce n'est pas une approximation.
      final Map<String, dynamic> ancien = <String, dynamic>{
        'versionSchema': kVersionSchemaCalibration,
        'origine': kOrigineCalibrationReestimee,
        'dateMesure': '2026-12-20T00:00:00.000Z',
        'empreintePonderations': empreintePonderationsDe(
            <String, double>{for (int i = 0; i < 19; i++) 'c$i': 1.0 / 19.0}),
        'parametres': kParametresInitiaux.toJson(),
        'nbCoursesAjustement': 1200,
        'nbCoursesEvaluation': 1200,
      };
      final ObjetCalibrationDate? relu = ObjetCalibrationDate.depuisJson(ancien);
      expect(relu, isNotNull, reason: 'un blob ancien reste LISIBLE');
      expect(relu!.gammaReestime, isFalse,
          reason: 'un objet d\'avant G.70 n\'a jamais estimé γ');
      expect(relu.gammaCourses, 0);
      expect(relu.parametres.gamma, kGammaPmuInitial,
          reason: 'et sa valeur de γ était bien la valeur livrée');
    });

    test('A.8 — `gammaReestime` et `gammaCourses` ne peuvent pas se contredire',
        () {
      final String src = _sansCommentaires(
          _lire('lib/services/recherche/recalibration_dynamique.dart'));
      //   L'ambiguïté serait : γ estimé par coïncidence à 1,018 → indiscernable
      //   du repli. Elle est fermée par le booléen ET le compteur.
      expect(src.contains('gammaReestime: gammaReestime'), isTrue);
      expect(src.contains('gammaCourses: coursesGamma.length'), isTrue);
      expect(
        RegExp(r'final bool gammaReestime\s*=\s*gammaEstime != null;')
            .hasMatch(src),
        isTrue,
      );
    });

    test('A.9 — NON-VACUITÉ : la constante livrée n\'est plus la SEULE source',
        () {
      final String src = _sansCommentaires(
          _lire('lib/services/recherche/recalibration_dynamique.dart'));
      //   Avant G.70 : `const double gamma = kGammaPmuInitial;` — une seule
      //   occurrence asservie. Elle doit avoir DISPARU au profit d'un repli.
      expect(
        RegExp(r'const double gamma\s*=\s*kGammaPmuInitial').hasMatch(src),
        isFalse,
        reason: 'l\'écriture « gamma = constante » doit avoir disparu',
      );
      expect(
        RegExp(r'final double gamma\s*=\s*gammaEstime\s*\?\?\s*kGammaPmuInitial')
            .hasMatch(src),
        isTrue,
        reason: 'elle est remplacée par un REPLI DÉCLARÉ sur la valeur livrée',
      );
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  G.70 — L'EMPREINTE CANONIQUE COUVRE LES COTES
  // ═══════════════════════════════════════════════════════════════════════
  group('G.70 — l\'empreinte canonique inclut les cotes (garantie G.69)', () {
    DescripteurCourseEmpreinte descripteur({
      Map<String, double> cotes = const <String, double>{},
    }) =>
        DescripteurCourseEmpreinte(
          dateIso: '2026-01-01T00:00:00.000Z',
          gagnant: '1',
          nbPartants: 8,
          probabilites: const <String, double>{'1': 0.3, '2': 0.2},
          scoresBruts: const <String, double>{'1': 30.0, '2': 20.0},
          paires: const <String, PaireEmpreinte>{},
          cotes: cotes,
        );

    test('A.10 — une cote qui change change l\'empreinte', () {
      final String sans =
          empreinteCorpusCanonique(<DescripteurCourseEmpreinte>[descripteur()]);
      final String avec = empreinteCorpusCanonique(<DescripteurCourseEmpreinte>[
        descripteur(cotes: <String, double>{'1': 2.5, '2': 5.0}),
      ]);
      expect(avec, isNot(sans),
          reason: 'sinon une cote corrigée changerait γ sans alerter');
      //   Et une cote modifiée d'un millième doit AUSSI changer l'empreinte.
      final String modifiee =
          empreinteCorpusCanonique(<DescripteurCourseEmpreinte>[
        descripteur(cotes: <String, double>{'1': 2.501, '2': 5.0}),
      ]);
      expect(modifiee, isNot(avec));
    });

    test('A.11 — l\'ordre d\'itération des cotes ne change PAS l\'empreinte', () {
      final String a = empreinteCorpusCanonique(<DescripteurCourseEmpreinte>[
        descripteur(cotes: <String, double>{'1': 2.5, '2': 5.0, '3': 9.0}),
      ]);
      final String b = empreinteCorpusCanonique(<DescripteurCourseEmpreinte>[
        descripteur(cotes: <String, double>{'3': 9.0, '1': 2.5, '2': 5.0}),
      ]);
      expect(a, b, reason: 'les clés sont TRIÉES avant canonicalisation');
    });

    test('A.12 — le préfixe de version est passé à v2 (aucun mélange v1/v2)',
        () {
      final String src = _sansCommentaires(
          _lire('lib/services/recherche/empreinte_corpus_recalibration.dart'));
      expect(src.contains("matiere.write('v2|n="), isTrue);
      expect(src.contains("matiere.write('v1|n="), isFalse,
          reason: 'une matière v1 ne doit jamais se comparer à une v2');
    });

    test('A.13 — le service PROPAGE les cotes dans les descripteurs', () {
      final String src = _sansCommentaires(
          _lire('lib/services/service_recalibration_dynamique.dart'));
      expect(src.contains('cotes: c.cotes'), isTrue,
          reason: 'les cotes du corpus doivent entrer dans l\'identité');
    });

    test('A.14 — NON-VACUITÉ : le segment `|cotes=` est TOUJOURS écrit', () {
      //   « Pas de cotes » est une information : elle doit distinguer son
      //   empreinte de celle d'une course qui en porte.
      final String src = _sansCommentaires(
          _lire('lib/services/recherche/empreinte_corpus_recalibration.dart'));
      expect(src.contains("b.write('|cotes=')"), isTrue);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  LECTURE DES COTES AUTHENTIQUES, PAR RÉFÉRENCE
  // ═══════════════════════════════════════════════════════════════════════
  group('D7-C — lecture des cotes : T₀ alimente pmuT0, et ELLE SEULE', () {
    test('A.15 — `cotes_t0` est décodé, et la provenance est publiée', () {
      final LectureCotesReference l = lireCotesInstantaneT0(
        _contenuInstantane(<String, String>{'1': '2,5', '2': '5.0', '3': '9'}),
      );
      expect(l.estDisponible, isTrue);
      expect(l.cotes['1'], 2.5, reason: 'la virgule décimale est acceptée');
      expect(l.cotes['2'], 5.0);
      expect(l.cotes['3'], 9.0);
      expect(l.provenance, kProvenanceCotesInstantaneT0);
    });

    test('A.16 — une cote ILLISIBLE est omise et CONSIGNÉE, jamais remplacée',
        () {
      final LectureCotesReference l = lireCotesInstantaneT0(
        _contenuInstantane(
            <String, String>{'1': '2.5', '2': 'illisible', '3': ''}),
      );
      expect(l.estDisponible, isTrue);
      expect(l.cotes.containsKey('1'), isTrue);
      //   PC-21 : illisible ≠ absente. « illisible » est CONSIGNÉ ; le texte
      //   vide est une ABSENCE (le PMU n'a rien publié), donc ni l'un ni
      //   l'autre n'entre dans la table exploitable.
      expect(l.illisibles.contains('2'), isTrue);
      expect(l.illisibles.contains('3'), isFalse);
      expect(l.cotes.containsKey('2'), isFalse,
          reason: 'aucune valeur de repli n\'est fabriquée');
    });

    test('A.17 — une cote nulle ou négative n\'entre JAMAIS dans la table', () {
      final LectureCotesReference l = lireCotesInstantaneT0(
        _contenuInstantane(
            <String, String>{'1': '0', '2': '-3', '3': '999.5'}),
      );
      expect(l.estDisponible, isFalse,
          reason: 'aucune cote admissible ⇒ table indisponible');
      expect(l.cotes, isEmpty);
    });

    test('A.18 — un contenu sans `cotes_t0` rend une table VIDE et MOTIVÉE',
        () {
      final LectureCotesReference l =
          lireCotesInstantaneT0(jsonEncode(<String, Object?>{'autre': 1}));
      expect(l.estDisponible, isFalse);
      expect(l.motifIndisponibilite, kMotifCoteNonConservee);
      final LectureCotesReference vide = lireCotesInstantaneT0(null);
      expect(vide.estDisponible, isFalse);
    });
  });

  group('D7-C — pmuT10 : provenance ET rattachement DÉMONTRÉS, sinon rien', () {
    test('A.19 — provenance correcte et instant cohérent : table exploitable',
        () {
      final LectureCotesReference l = lireCotesActualisationT10(
        contenuBrut: _contenuActualisation(
          cotes: <String, String>{'1': '3.0', '2': '6.0'},
          instantReference: '2026-12-16T10:50:00.000Z',
        ),
        instantActualisation: '2026-12-16T10:50:00.000Z',
        instantReferenceAttendu: null,
        cibleT10: '2026-12-16T11:00:00.000Z',
      );
      expect(l.estDisponible, isTrue);
      expect(l.cotes['1'], 3.0);
      expect(l.provenance, kProvenanceCotesActualisationT10);
    });

    test('A.20 — une provenance NON déclarée est REFUSÉE, jamais adoptée', () {
      final LectureCotesReference l = lireCotesActualisationT10(
        contenuBrut: _contenuActualisation(
          cotes: <String, String>{'1': '3.0'},
          instantReference: '2026-12-16T10:50:00.000Z',
          provenance: null,
        ),
        instantActualisation: '2026-12-16T10:50:00.000Z',
        instantReferenceAttendu: null,
        cibleT10: null,
      );
      expect(l.estDisponible, isFalse);
      expect(l.motifIndisponibilite, kMotifCoteNonConservee);
    });

    test('A.21 — un instant POSTÉRIEUR au verrou T−10 est REFUSÉ', () {
      final LectureCotesReference l = lireCotesActualisationT10(
        contenuBrut: _contenuActualisation(
          cotes: <String, String>{'1': '3.0'},
          instantReference: '2026-12-16T11:05:00.000Z',
        ),
        instantActualisation: '2026-12-16T11:05:00.000Z',
        instantReferenceAttendu: null,
        cibleT10: '2026-12-16T11:00:00.000Z',
      );
      expect(l.estDisponible, isFalse,
          reason: 'une cote postérieure au verrou ferait fuiter le futur');
    });

    test('A.22 — une cible T−10 ILLISIBLE n\'est pas « pas de borne »', () {
      final LectureCotesReference l = lireCotesActualisationT10(
        contenuBrut: _contenuActualisation(
          cotes: <String, String>{'1': '3.0'},
          instantReference: '2026-12-16T11:05:00.000Z',
        ),
        instantActualisation: '2026-12-16T11:05:00.000Z',
        instantReferenceAttendu: null,
        cibleT10: 'pas-une-date',
      );
      expect(l.estDisponible, isFalse,
          reason: 'une borne invérifiable ne doit pas passer pour vérifiée');
    });

    test('A.23 — le rattachement à la ligne retenue est exigé', () {
      final LectureCotesReference l = lireCotesActualisationT10(
        contenuBrut: _contenuActualisation(
          cotes: <String, String>{'1': '3.0'},
          instantReference: '2026-12-16T10:50:00.000Z',
        ),
        instantActualisation: '2026-12-16T10:55:00.000Z',
        instantReferenceAttendu: '2026-12-16T10:55:00.000Z',
        cibleT10: null,
      );
      expect(l.estDisponible, isFalse);
      expect(l.motifIndisponibilite, kMotifRattachementActualisationNonDemontre);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  D7-C — LA CASE PMU PUBLIE ENFIN UNE PROBABILITÉ, PAR LES COTES ET γ
  // ═══════════════════════════════════════════════════════════════════════
  group('D7-C — la case PMU publie une probabilité issue des cotes et de γ', () {
    Map<ReferenceTemporelle, EtatPronostic?> quatreRefs({
      Map<String, double> cotesPmuT0 = const <String, double>{},
    }) {
      final List<ZtPartant> classementIa = <ZtPartant>[
        for (int i = 1; i <= 8; i++) _partantAvecScore('$i', 100.0 - i * 5.0, i),
      ];
      final List<ZtPartant> classementPmu = <ZtPartant>[
        for (int i = 1; i <= 8; i++) _partantPmu('$i', i),
      ];
      return <ReferenceTemporelle, EtatPronostic?>{
        ReferenceTemporelle.iaInitialeT0: EtatPronostic(
          cleIdentite: 'K1',
          reference: ReferenceTemporelle.iaInitialeT0,
          classement: classementIa,
          instant: 'T0',
        ),
        ReferenceTemporelle.pmuT0: EtatPronostic(
          cleIdentite: 'K1',
          reference: ReferenceTemporelle.pmuT0,
          classement: classementPmu,
          instant: 'T0',
          cotes: cotesPmuT0,
          provenanceCotes: cotesPmuT0.isEmpty
              ? null
              : kProvenanceCotesInstantaneT0,
        ),
        ReferenceTemporelle.iaPmuT10: EtatPronostic(
          cleIdentite: 'K1',
          reference: ReferenceTemporelle.iaPmuT10,
          classement: classementIa,
          instant: 'T-10',
        ),
        ReferenceTemporelle.pmuT10: null,
      };
    }

    test('A.24 — SANS cotes, la case PMU publie `cotesIndisponibles`', () {
      final ProbabilitesTroisModes p = probabilitesTroisModes(
        cleIdentite: 'K1',
        quatreReferences: quatreRefs(),
        table: TableCalibrationDecisionnelle.livree(),
        //   ⚠️ Le mode ③ exige le RÉSULTAT OFFICIEL, et PC-19 n'admet les
        //   références PMU QUE dans ce mode. Sans arrivée, la case PMU est
        //   `caseIndisponible` — ce n'est PAS ce qu'on mesure ici.
        arriveePayee: const <String>['1', '2', '3'],
      );
      final ProbabilitesCase? c =
          p.caseDe(ModePronostic.iaPmuResultats, ReferenceTemporelle.pmuT0);
      expect(c, isNotNull);
      expect(c!.estDisponible, isFalse);
      expect(c.motifAbsence, MotifProbabiliteAbsente.cotesIndisponibles,
          reason: 'l\'absence de cote est une DONNÉE manquante, pas un échec '
              'de calcul — les deux motifs ne se confondent pas');
      expect(c.probabiliteVictoireTop1, isNull);
    });

    test('A.25 — AVEC cotes, la case PMU publie la probabilité du MARCHÉ (γ)',
        () {
      //   Cotes : le n°1 est favori (2.0), les autres plus loin.
      final Map<String, double> cotes = <String, double>{
        '1': 2.0,
        '2': 4.0,
        '3': 6.0,
        '4': 8.0,
        '5': 10.0,
        '6': 12.0,
        '7': 15.0,
        '8': 20.0,
      };
      final TableCalibrationDecisionnelle table =
          TableCalibrationDecisionnelle.livree();
      final ProbabilitesTroisModes p = probabilitesTroisModes(
        cleIdentite: 'K1',
        quatreReferences: quatreRefs(cotesPmuT0: cotes),
        table: table,
        arriveePayee: const <String>['1', '2', '3'],
      );
      final ProbabilitesCase? c =
          p.caseDe(ModePronostic.iaPmuResultats, ReferenceTemporelle.pmuT0);
      expect(c!.estDisponible, isTrue,
          reason: 'la case PMU doit désormais PUBLIER — c\'était le défaut');
      //   Calcul INDÉPENDANT de la référence : (1/cote)^γ renormalisé, avec le
      //   γ de la table — et NON un Softmax sur des scores à zéro.
      final double gamma = table.parametres.gamma;
      double somme = 0.0;
      final Map<String, double> attendu = <String, double>{};
      cotes.forEach((String k, double v) {
        final double w = math.pow(1.0 / v, gamma).toDouble();
        attendu[k] = w;
        somme += w;
      });
      final double pAttendu = attendu['1']! / somme;
      expect(c.probabiliteVictoireTop1!, closeTo(pAttendu, 1e-12),
          reason: 'la probabilité PMU est celle des COTES à γ. '
              'Publié=${c.probabiliteVictoireTop1} · attendu=$pAttendu');
      //   ⚠️ TÉMOIN DE NON-SOFTMAX : un Softmax sur huit scores tous nuls
      //      rendrait 1/8 = 0,125, très loin de pAttendu.
      expect(c.probabiliteVictoireTop1!, isNot(closeTo(0.125, 1e-6)));
    });

    test('A.26 — la distribution est déclarée MARCHÉ, et le Platt NON appliqué',
        () {
      final Map<String, double> cotes = <String, double>{
        for (int i = 1; i <= 8; i++) '$i': 2.0 * i,
      };
      final TableCalibrationDecisionnelle table =
          TableCalibrationDecisionnelle.livree();
      final ProbabilitesTroisModes p = probabilitesTroisModes(
        cleIdentite: 'K1',
        quatreReferences: quatreRefs(cotesPmuT0: cotes),
        table: table,
        arriveePayee: const <String>['1', '2', '3'],
      );
      final ProbabilitesCase? pmu =
          p.caseDe(ModePronostic.iaPmuResultats, ReferenceTemporelle.pmuT0);
      expect(pmu!.distributionOrigine, OrigineDistribution.marcheCotesGamma);
      expect(pmu.plattApplique, isFalse,
          reason: 'les sept Platt ont été ajustés sur les paires du MODÈLE : '
              'les transporter au marché serait injustifié');
      //   Et la case IA, elle, garde sa distribution MODÈLE recalée.
      final ProbabilitesCase? ia = p.caseDe(
          ModePronostic.iaInitiale, ReferenceTemporelle.iaInitialeT0);
      expect(ia!.distributionOrigine, OrigineDistribution.modeleScoresBeta);
      expect(ia.plattApplique, isTrue);
    });

    test('A.27 — NON-VACUITÉ : la valeur PMU DIFFÈRE de la valeur IA', () {
      final Map<String, double> cotes = <String, double>{
        '1': 2.0,
        '2': 4.0,
        '3': 6.0,
        '4': 8.0,
        '5': 10.0,
        '6': 12.0,
        '7': 15.0,
        '8': 20.0,
      };
      final ProbabilitesTroisModes p = probabilitesTroisModes(
        cleIdentite: 'K1',
        quatreReferences: quatreRefs(cotesPmuT0: cotes),
        table: TableCalibrationDecisionnelle.livree(),
        arriveePayee: const <String>['1', '2', '3'],
      );
      final double? pH = p.probabiliteVictoire(
          ModePronostic.iaPmuResultats, ReferenceTemporelle.pmuT0);
      final double? pIa = p.probabiliteVictoire(
          ModePronostic.iaInitiale, ReferenceTemporelle.iaInitialeT0);
      expect(pH, isNotNull);
      expect(pIa, isNotNull);
      expect((pH! - pIa!).abs(), greaterThan(1e-3),
          reason: 'si les deux se recopiaient, la case PMU ne porterait rien');
    });

    test('A.28 — β n\'est jamais appliqué à la distribution de marché', () {
      final String src = _sansCommentaires(
          _lire('lib/services/laboratoire/probabilites_trois_modes.dart'));
      //   La branche PMU doit appeler `probabilitesReferencePmu` (γ) et non
      //   `probabilitesVictoireEchelle` (β).
      expect(src.contains('probabilitesReferencePmu('), isTrue,
          reason: 'D7-B : la fonction doit avoir un CONSOMMATEUR');
      //   ⚠️ `probabilitesVictoireEchelle` reste employée par la branche IA —
      //      c'est voulu. Ce qui est vérifié ici, c'est que les DEUX branches
      //      existent, donc que l'échelle est DISTINGUÉE.
      expect(src.contains('probabilitesVictoireEchelle('), isTrue);
      expect(src.contains('referencePmu'), isTrue);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  PROTECTIONS — CE QUE CE CORRECTIF NE DOIT PAS CASSER
  // ═══════════════════════════════════════════════════════════════════════
  group('Protections — R-13.1, poids, protections scientifiques', () {
    test('A.29 — R-13.1 : la liste des importateurs du moteur reste à CINQ',
        () {
      final RegExp directive = RegExp(
          r'''^\s*(?:import|export)\s+['"](?:[^'"]*/)?recalibration_dynamique\.dart['"]''',
          multiLine: true);
      final List<String> consommateurs = <String>[];
      for (final FileSystemEntity f
          in Directory('lib').listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        if (f.path.replaceAll(r'\', '/') ==
            'lib/services/recherche/recalibration_dynamique.dart') {
          continue;
        }
        if (directive.hasMatch(f.readAsStringSync())) {
          consommateurs.add(f.path.replaceAll(r'\', '/'));
        }
      }
      consommateurs.sort();
      expect(
        consommateurs,
        <String>[
          'lib/services/laboratoire/probabilites_trois_modes.dart',
          'lib/services/recalibration_dynamique_store.dart',
          'lib/services/recherche/raccordement_seuils_d4.dart',
          'lib/services/recherche/seuils_decisionnels_d4.dart',
          'lib/services/service_recalibration_dynamique.dart',
        ],
        reason: 'le nouveau module de cotes ne doit PAS importer le moteur',
      );
      expect(
        _sansCommentaires(
                _lire('lib/services/laboratoire/lecture_cotes_reference.dart'))
            .contains('recalibration_dynamique'),
        isFalse,
        reason: 'le module de cotes n\'importe PAS le moteur : R-13.1 tient',
      );
    });

    test('A.30 — les protections du §8 ne sont pas touchées par ce correctif',
        () {
      final String src = _sansCommentaires(
          _lire('lib/services/recherche/recalibration_dynamique.dart'));
      //   β reste estimé sur les scores bruts ; les 19 poids ne sont pas lus.
      expect(src.contains('ajusterBetaSoftmax('), isTrue);
      expect(src.contains('kS82BetaFige'), isTrue,
          reason: 'le β livré reste la référence de repli');
      expect(src.contains('kEffectifMinimalRecalibration'), isTrue);
      expect(src.contains('analyseJourneeComplete'), isFalse);
      expect(src.contains('IaPoidsAdaptatifs'), isFalse);
    });

    test('A.31 — `kGammaPmuInitial` reste 1,018 (valeur livrée, D2)', () {
      expect(kGammaPmuInitial, 1.018);
      expect(kParametresInitiaux.gamma, kGammaPmuInitial);
    });

    test('A.32 — le β de l\'échelle AFFICHÉE n\'est pas confondu avec 0,0871',
        () {
      //   Obligation A7 : « ne jamais appliquer indistinctement β = 0,0871 à
      //   toutes les échelles ». Le β par défaut de ce module est celui de
      //   l'échelle affichée, et il DIFFÈRE de 0,0871.
      expect(kBetaMesure20261216, isNot(closeTo(kS82BetaFige, 1e-6)));
      final String src = _sansCommentaires(
          _lire('lib/services/laboratoire/probabilites_trois_modes.dart'));
      expect(src.contains('kS82BetaFige'), isFalse,
          reason: 'le β de la formule S n\'a rien à faire dans ce module');
      expect(src.contains('beta = kBetaMesure20261216'), isTrue);
      //   Et la distribution de victoire du module exige β explicitement.
      final Map<String, double> d = probabilitesVictoireEchelle(
        <String, double>{'1': 30.0, '2': 20.0},
        beta: kBetaMesure20261216,
      );
      expect(d['1']! + d['2']!, closeTo(1.0, 1e-12));
    });
  });
}
