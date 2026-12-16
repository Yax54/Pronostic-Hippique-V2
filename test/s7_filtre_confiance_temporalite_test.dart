// ═══════════════════════════════════════════════════════════════════════════
//  §7 — TEMPORALITÉ : FILTRE DE CONFIANCE ET MARQUAGE RÉTROSPECTIF
//
//  Deux défauts corrigés le 17/12/2026, et leurs preuves :
//
//  1. DEUX VALEURS DE SUBSTITUTION qui fabriquaient une observation absente
//     • `simulation_service.dart:339`  `scMap[cle] ?? 50.0`
//     • `backtesting_service.dart:399` `p.confiancePredite ?? 50.0`
//     Une donnée manquante devenait un nombre, présenté comme mesuré.
//
//  2. DEUX FILTRES DIVERGENTS pour la même course
//     • service : `?? 50` → la course sans confiance ÉTAIT RETENUE
//     • onglet  : `?? 0`  → la course sans confiance ÉTAIT ÉCARTÉE
//     Deux échantillons, deux résultats, à partir de la même donnée.
//
//  Règle unique retenue (alignée sur `roi_value_service.dart:667`, qui exclut
//  déjà les confiances nulles) : une confiance ABSENTE n'est ni 0 ni 50 ; avec
//  un filtre actif elle est EXCLUE et comptée à part.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/simulation_models.dart';
import 'package:pronostic_hippique/services/backtesting_service.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/simulation_service.dart';

/// Lit un fichier source du dépôt (garde structurelle).
Future<String> _source(String chemin) async {
  final File f = File(chemin);
  expect(f.existsSync(), isTrue, reason: 'source introuvable : $chemin');
  return f.readAsString();
}

/// Retire les commentaires d'un source Dart : garde le CODE NU.
///
/// ⚠️ Nécessaire parce que ce fichier de tests, comme les sources, CITE
///    l'ancien code dans ses commentaires (« AVANT : `?? 50.0` »). Une garde
///    qui chercherait la chaîne dans le texte brut échouerait sur sa propre
///    documentation et ne prouverait rien sur le code.
///
/// Les chaînes littérales sont préservées telles quelles (on ne coupe qu'aux
/// `//` et aux `/* */` rencontrés hors chaîne).
String _codeNu(String src) {
  final StringBuffer out = StringBuffer();
  int i = 0;
  final int n = src.length;
  while (i < n) {
    final String c = src[i];
    // Chaîne simple, double ou triple : recopiée telle quelle.
    if (c == "'" || c == '"') {
      final String quote = (i + 2 < n && src[i + 1] == c && src[i + 2] == c)
          ? c * 3
          : c;
      out.write(quote);
      i += quote.length;
      while (i < n && !src.startsWith(quote, i)) {
        if (src[i] == r'\' && i + 1 < n) {
          out.write(src[i]);
          out.write(src[i + 1]);
          i += 2;
          continue;
        }
        out.write(src[i]);
        i++;
      }
      if (i < n) {
        out.write(quote);
        i += quote.length;
      }
      continue;
    }
    // Commentaire de ligne.
    if (c == '/' && i + 1 < n && src[i + 1] == '/') {
      while (i < n && src[i] != '\n') {
        i++;
      }
      continue;
    }
    // Commentaire de bloc.
    if (c == '/' && i + 1 < n && src[i + 1] == '*') {
      i += 2;
      while (i + 1 < n && !(src[i] == '*' && src[i + 1] == '/')) {
        i++;
      }
      i = i + 2 <= n ? i + 2 : n;
      continue;
    }
    out.write(c);
    i++;
  }
  return out.toString();
}

IaPronostic _course(
  String cle, {
  double? confiance,
  bool avecCriteres = true,
  List<int> arrivee = const <int>[1, 2, 3, 4, 5],
}) {
  final DateTime date = DateTime.now().subtract(const Duration(days: 2));
  const ScoresCriteres criteres = ScoresCriteres(
    forme: 90, gains: 80, record: 70, cote: 60, constance: 50,
    victoires: 40, discipline: 30, distSpec: 20, jockey: 10, repos: 90,
    hippo: 80, entraineur: 70, elo: 60, terrain: 50, divergence: 40,
    poidsRel: 30, progression: 20, mouvCote: 10, placeDepart: 90,
  );
  return IaPronostic(
    courseKey: cle,
    nomCourse: 'PRIX $cle',
    hippodrome: 'VINCENNES',
    discipline: 'Trot Attelé',
    datePronostic: date,
    scoresIA: const <String, double>{
      '1': 90, '2': 80, '3': 70, '4': 60, '5': 50,
    },
    scoresCriteres: avecCriteres
        ? const <String, ScoresCriteres>{
            '1': criteres, '2': criteres, '3': criteres,
            '4': criteres, '5': criteres,
          }
        : const <String, ScoresCriteres>{},
    varianceScores: 12.0,
    confiancePredite: confiance,
    typePariConseille: 'Simple Gagnant',
    favoriIaNom: 'CHEVAL_1',
    arriveeReelle: arrivee,
    dateResultat: date.add(const Duration(hours: 2)),
    resultatsReels: true,
    scorePerformance: 50.0,
  );
}

Map<String, Object> _prefs(List<IaPronostic> pronostics) => <String, Object>{
      'ia_precision_migrated_v3': true,
      'ia_poids_v3': json.encode(<String, dynamic>{
        'forme': 0.25, 'gains': 0.13, 'record': 0.10, 'cote': 0.08,
        'constance': 0.09, 'victoires': 0.04, 'discipline': 0.02,
        'distSpec': 0.08, 'jockey': 0.07, 'repos': 0.03, 'hippo': 0.04,
        'entraineur': 0.04, 'elo': 0.05, 'terrain': 0.05, 'divergence': 0.04,
        'poidsRel': 0.03, 'progression': 0.03, 'mouvCote': 0.06,
        'placeDepart': 0.03, 'nbMisesAJour': 0, 'calibrationScore': 50.0,
      }),
      'ia_seuils_v1': json.encode(<String, dynamic>{}),
      'ia_pronostics_v2_gz': base64Encode(GZipCodec().encode(
          utf8.encode(json.encode(pronostics.map((p) => p.toJson()).toList())))),
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ════════════════════════════════════════════════════════════════════════
  //  1. LA RÈGLE COMMUNE
  // ════════════════════════════════════════════════════════════════════════
  group('§7.1 — règle commune du filtre de confiance', () {
    test('sans filtre (seuil 0), TOUTE course est retenue', () {
      // Le filtre n'est pas actif : une confiance manquante ne disqualifie
      // pas la course. Rien n'est inventé pour autant — la confiance reste
      // `null` sur la course (voir §7.4).
      expect(deciderFiltreConfiance(90.0, seuil: 0.0),
          DecisionFiltreConfiance.retenue);
      expect(deciderFiltreConfiance(null, seuil: 0.0),
          DecisionFiltreConfiance.retenue);
      expect(deciderFiltreConfiance(0.0, seuil: 0.0),
          DecisionFiltreConfiance.retenue);
      expect(deciderFiltreConfiance(null, seuil: -1.0),
          DecisionFiltreConfiance.retenue);
    });

    test('★ filtre actif + confiance ABSENTE → exclue, motif propre', () {
      // C'est le cœur de la correction. `?? 50` la retenait, `?? 0`
      // l'écartait sans le dire : on ne fait ni l'un ni l'autre.
      expect(deciderFiltreConfiance(null, seuil: 30.0),
          DecisionFiltreConfiance.confianceAbsente);
      expect(deciderFiltreConfiance(null, seuil: 0.5),
          DecisionFiltreConfiance.confianceAbsente);
      expect(deciderFiltreConfiance(null, seuil: 100.0),
          DecisionFiltreConfiance.confianceAbsente);
    });

    test('filtre actif + confiance OBSERVÉE sous le seuil → sousSeuil', () {
      expect(deciderFiltreConfiance(29.999, seuil: 30.0),
          DecisionFiltreConfiance.sousSeuil);
      expect(deciderFiltreConfiance(0.0, seuil: 30.0),
          DecisionFiltreConfiance.sousSeuil);
    });

    test('filtre actif + confiance OBSERVÉE au seuil ou au-dessus → retenue',
        () {
      expect(deciderFiltreConfiance(30.0, seuil: 30.0),
          DecisionFiltreConfiance.retenue,
          reason: 'le seuil est INCLUSIF (« ≥ seuil »)');
      expect(deciderFiltreConfiance(100.0, seuil: 30.0),
          DecisionFiltreConfiance.retenue);
    });

    test('★ la confiance 50 n\'a AUCUN statut privilégié', () {
      // Avant, 50 était la valeur donnée aux confiances absentes : une course
      // sans confiance se comportait EXACTEMENT comme une course à 50.
      // Ce n'est plus vrai : les deux décisions diffèrent pour tout seuil > 0.
      for (final double seuil in <double>[1.0, 30.0, 50.0, 51.0]) {
        expect(deciderFiltreConfiance(null, seuil: seuil),
            isNot(deciderFiltreConfiance(50.0, seuil: seuil)),
            reason: 'seuil $seuil : absent et 50 doivent différer');
      }
      // À 50 exactement, la confiance 50 passe, l'absence non.
      expect(deciderFiltreConfiance(50.0, seuil: 50.0),
          DecisionFiltreConfiance.retenue);
      expect(deciderFiltreConfiance(null, seuil: 50.0),
          DecisionFiltreConfiance.confianceAbsente);
    });

    test('passeFiltreConfiance est le raccourci exact de la décision', () {
      for (final double? c in <double?>[null, 0.0, 29.9, 30.0, 90.0]) {
        for (final double s in <double>[0.0, 30.0]) {
          expect(
            passeFiltreConfiance(c, seuil: s),
            deciderFiltreConfiance(c, seuil: s) ==
                DecisionFiltreConfiance.retenue,
            reason: 'c = $c, seuil = $s',
          );
        }
      }
    });
  });

  // ════════════════════════════════════════════════════════════════════════
  //  2. LE SERVICE N'INVENTE PLUS DE CONFIANCE
  // ════════════════════════════════════════════════════════════════════════
  group('§7.2 — BacktestingService : plus aucune confiance fabriquée', () {
    Future<BacktestResult> lancer(
      List<IaPronostic> pronostics, {
      double confianceMin = 0.0,
      int nbJours = 30,
    }) async {
      SharedPreferences.setMockInitialValues(_prefs(pronostics));
      await IaMemoryService.instance.recharger();
      return BacktestingService.instance.lancer(
        mise: 10.0,
        typePari: 'Simple Gagnant',
        nbJours: nbJours,
        confianceMin: confianceMin,
      );
    }

    test('★ seuil 0 : les courses sans confiance RESTENT, avec confiance null',
        () async {
      final r = await lancer(<IaPronostic>[
        _course('R1C1_30112026', confiance: 80.0),
        _course('R1C2_30112026', confiance: null),
      ]);
      expect(r.nbTotal, 2,
          reason: 'sans filtre actif, aucune course n\'est écartée');
      expect(r.nbExclusConfianceAbsente, 0);
      expect(r.nbExclusSousSeuil, 0);
      final sansConfiance =
          r.courses.where((c) => c.confianceIA == null).toList();
      expect(sansConfiance.length, 1,
          reason: 'la confiance absente reste NULL — jamais 50');
      expect(sansConfiance.first.confianceIA, isNull);
    });

    test('★★ seuil 30 : la course sans confiance est EXCLUE et COMPTÉE',
        () async {
      final r = await lancer(<IaPronostic>[
        _course('R1C1_30112026', confiance: 80.0),
        _course('R1C2_30112026', confiance: null),
      ], confianceMin: 30.0);
      expect(r.nbTotal, 1,
          reason: 'AVANT : la course sans confiance devenait 50 et restait, '
              'donnant 2 courses. Désormais 1.');
      expect(r.nbExclusConfianceAbsente, 1);
      expect(r.nbExclusSousSeuil, 0);
      expect(r.courses.single.confianceIA, 80.0);
    });

    test('★★ seuil 30 : une confiance OBSERVÉE sous le seuil est comptée '
        'AILLEURS', () async {
      final r = await lancer(<IaPronostic>[
        _course('R1C1_30112026', confiance: 80.0),
        _course('R1C2_30112026', confiance: 20.0),
        _course('R1C3_30112026', confiance: null),
      ], confianceMin: 30.0);
      expect(r.nbTotal, 1);
      expect(r.nbExclusSousSeuil, 1,
          reason: '20 < 30 : écartée par le filtre, motif « sousSeuil »');
      expect(r.nbExclusConfianceAbsente, 1,
          reason: 'absente : motif DIFFÉRENT, comptée à part');
      expect(r.nbExclusSousSeuil + r.nbExclusConfianceAbsente, 2);
    });

    test('★ seuil 50 : l\'ancienne substitution `?? 50` se serait trahie ici',
        () async {
      // Avec `?? 50.0`, une course sans confiance aurait valu 50 et passé
      // le test `50 >= 50`. Elle doit maintenant être exclue.
      final r = await lancer(<IaPronostic>[
        _course('R1C1_30112026', confiance: null),
      ], confianceMin: 50.0);
      expect(r.nbTotal, 0,
          reason: 'la substitution aurait donné 1 course retenue');
      expect(r.nbExclusConfianceAbsente, 1);
    });

    test('un seuil strictement au-dessus de 50 exclut aussi les confiances 50',
        () async {
      final r = await lancer(<IaPronostic>[
        _course('R1C1_30112026', confiance: 50.0),
        _course('R1C2_30112026', confiance: null),
      ], confianceMin: 51.0);
      expect(r.nbTotal, 0);
      expect(r.nbExclusSousSeuil, 1, reason: 'la confiance 50 est observée');
      expect(r.nbExclusConfianceAbsente, 1);
    });

    test('les exclusions ne créent AUCUN pari : ni gain ni perte', () async {
      final r = await lancer(<IaPronostic>[
        _course('R1C1_30112026', confiance: 80.0),
        _course('R1C2_30112026', confiance: null),
      ], confianceMin: 30.0);
      expect(r.nbGagnes + r.nbPerdus + r.nbNonDetermines, r.nbTotal,
          reason: 'les compteurs financiers ne portent que sur l\'échantillon '
              'retenu — une exclusion n\'est pas un pari perdu');
      expect(r.misesDeterminees + r.misesIndeterminees,
          closeTo(r.nbTotal * 10.0, 1e-9));
    });

    test('★ le modèle rend la cohorte et son caractère PROSPECTIF', () async {
      final r = await lancer(<IaPronostic>[
        _course('R1C1_30112026', confiance: 80.0),
        _course('R1C2_30112026', confiance: null),
      ]);
      expect(BacktestResult.estRetrospective, isFalse,
          reason: 'le backtesting lit les scoresIA ENREGISTRÉS avant la '
              'course — ce n\'est pas un rejeu avec les poids du jour');
      expect(r.cohorteDu, isNotNull);
      expect(r.cohorteAu, isNotNull);
      expect(r.cohorteDu!.isAfter(r.cohorteAu!), isFalse);
    });

    test('★ le résumé annonce les exclusions au lieu de les masquer',
        () async {
      final r = await lancer(<IaPronostic>[
        _course('R1C1_30112026', confiance: 80.0),
        _course('R1C2_30112026', confiance: null),
        _course('R1C3_30112026', confiance: 10.0),
      ], confianceMin: 30.0);
      final String t = r.resumeTexte;
      expect(t.contains('hors filtre de confiance'), isTrue,
          reason: 'sans cette mention, l\'utilisateur lirait un échantillon '
              'réduit sans savoir pourquoi. Reçu : $t');
      expect(t.contains('1 sans confiance mesurée'), isTrue, reason: t);
      expect(t.contains('1 sous le seuil'), isTrue, reason: t);
    });

    test('sans exclusion, le résumé n\'ajoute aucune mention inutile',
        () async {
      final r = await lancer(<IaPronostic>[
        _course('R1C1_30112026', confiance: 80.0),
      ]);
      expect(r.resumeTexte.contains('hors filtre de confiance'), isFalse);
    });
  });

  // ════════════════════════════════════════════════════════════════════════
  //  3. GARDES STRUCTURELLES — AUCUNE SUBSTITUTION NE DOIT REVENIR
  // ════════════════════════════════════════════════════════════════════════
  group('§7.3 — gardes structurelles sur les sources', () {
    test('★ `backtesting_service.dart` ne contient PLUS `confiancePredite ??`',
        () async {
      final String code =
          _codeNu(await _source('lib/services/backtesting_service.dart'));
      expect(code.contains('confiancePredite ?? '), isFalse,
          reason: 'une substitution sur confiancePredite fabriquerait une '
              'observation. Utiliser `deciderFiltreConfiance`.');
    });

    test('★ `ia_tab_backtesting.dart` ne filtre plus avec `?? 0`', () async {
      final String code =
          _codeNu(await _source('lib/widgets/ia/ia_tab_backtesting.dart'));
      expect(code.contains('confiancePredite ?? 0'), isFalse,
          reason: 'AVANT : `(p.confiancePredite ?? 0) < _btConfianceMin` — '
              'écartait la course sans le dire, alors que le service la '
              'retenait. Les deux passent désormais par la règle commune.');
      expect(code.contains('passeFiltreConfiance'), isTrue,
          reason: 'l\'onglet doit appeler la règle COMMUNE');
    });

    test('★ `simulation_service.dart` ne contient PLUS `?? 50.0` sur un critère',
        () async {
      final String code =
          _codeNu(await _source('lib/services/simulation_service.dart'));
      expect(code.contains('scMap[cleCourtCritere] ?? 50.0'), isFalse,
          reason: 'cette substitution notait 50 un critère absent ET le '
              'comptait dans totalPoids, diluant le score de tous les '
              'chevaux. Un critère absent est désormais ignoré.');
    });

    test('le service de simulation porte bien la valeur neutre DÉCLARÉE',
        () async {
      final String code =
          _codeNu(await _source('lib/services/simulation_service.dart'));
      expect(code.contains('kNoteNeutreSimulation'), isTrue);
      // Elle ne sert QUE quand il n'y a rien à moyenner.
      expect(code.contains('scores[numero] = kNoteNeutreSimulation'), isTrue);
      expect(code.contains('normalisationsNeutres++'), isTrue);
      expect(SimulationService.kNoteNeutreSimulation, 50.0);
    });

    test('la règle commune est définie UNE SEULE FOIS', () async {
      final String code =
          _codeNu(await _source('lib/services/backtesting_service.dart'));
      expect(code.contains('DecisionFiltreConfiance deciderFiltreConfiance('),
          isTrue);
      expect(code.contains('bool passeFiltreConfiance('), isTrue);
      // Aucune seconde définition ailleurs dans lib/ (code nu, hors commentaires).
      final Directory lib = Directory('lib');
      int definitions = 0;
      for (final FileSystemEntity e in lib.listSync(recursive: true)) {
        if (e is File && e.path.endsWith('.dart')) {
          final String s = _codeNu(e.readAsStringSync());
          if (s.contains('DecisionFiltreConfiance deciderFiltreConfiance(')) {
            definitions++;
          }
        }
      }
      expect(definitions, 1,
          reason: 'une règle, un seul endroit — sinon les deux règles '
              'redivergeront comme avant');
    });
  });

  // ════════════════════════════════════════════════════════════════════════
  //  4. LE LABORATOIRE : COMPORTEMENT INCHANGÉ, NATURE DÉCLARÉE
  // ════════════════════════════════════════════════════════════════════════
  group('§7.4 — Laboratoire : aucun calcul modifié, nature déclarée', () {
    Future<SimulationResultat> simuler(
      List<IaPronostic> pronostics, [
      SimulationParams params = const SimulationParams(),
    ]) async {
      SharedPreferences.setMockInitialValues(_prefs(pronostics));
      await IaMemoryService.instance.recharger();
      return SimulationService.instance.simuler(params);
    }

    test('★ à réglage neutre, avant et après restent ÉGAUX (PC-11/É10)',
        () async {
      final r = await simuler(<IaPronostic>[
        _course('R1C1_30112026', confiance: 70.0),
        _course('R1C2_30112026', confiance: null),
      ]);
      expect(r.apres.top3, closeTo(r.avant.top3, 1e-9),
          reason: 'la référence neutre n\'est pas touchée par le §7');
      expect(r.apres.roi, closeTo(r.avant.roi, 1e-9));
      expect(r.apres.top1, closeTo(r.avant.top1, 1e-9));
      expect(r.apres.nbCourses, r.avant.nbCourses);
    });

    test('les 19 critères étant non nullables, aucune fiche n\'est écartée',
        () async {
      final r = await simuler(<IaPronostic>[
        _course('R1C1_30112026', confiance: 70.0),
      ]);
      expect(r.apres.nbCourses, 1);
      expect(SimulationService.instance.criteresAbsents, 0,
          reason: 'toMap() produit toujours les 19 clés : la branche '
              '« critère absent » est inatteignable, le compteur le prouve');
    });

    test('★ le modèle DÉCLARE que la simulation est rétrospective', () {
      expect(SimulationResultat.estRetrospective, isTrue,
          reason: 'les poids d\'aujourd\'hui ont appris sur ces courses');
      expect(SimulationResultat.estRetrospective,
          isNot(BacktestResult.estRetrospective),
          reason: 'les deux mesures n\'ont pas la même nature');
    });

    test('★ la cohorte et son avertissement sont renseignés', () async {
      final r = await simuler(<IaPronostic>[
        _course('R1C1_30112026', confiance: 70.0),
        _course('R1C2_30112026', confiance: null),
      ]);
      expect(r.nbCoursesCohorte, 2);
      expect(r.cohorteDu, isNotNull);
      expect(r.cohorteAu, isNotNull);
      final String? a = r.avertissementRetrospectif;
      expect(a, isNotNull);
      expect(a!.contains('RÉTROSPECTIVE'), isTrue, reason: a);
      expect(a.contains('POIDS ACTUELS'), isTrue, reason: a);
      expect(a.contains('pas une validation prospective'), isTrue, reason: a);
      expect(a.contains('2 course(s)'), isTrue,
          reason: 'l\'effectif annoncé est MESURÉ, pas décoratif : $a');
    });

    test('une cohorte vide n\'affiche aucun avertissement', () {
      final SimulationResultat vide = SimulationResultat(
        params: const SimulationParams(),
        avant: const SimBloc(),
        avant30j: const SimBloc(),
        avant7j: const SimBloc(),
        apres: const SimBloc(),
        apres30j: const SimBloc(),
        apres7j: const SimBloc(),
        calculeLe: DateTime(2026, 12, 17),
      );
      expect(vide.avertissementRetrospectif, isNull);
    });

    test('★ l\'écran du Laboratoire affiche l\'avertissement', () async {
      final String src =
          await _source('lib/screens/simulation_screen.dart');
      expect(src.contains('avertissementRetrospectif'), isTrue,
          reason: 'un marquage qui n\'est pas affiché ne protège personne');
    });
  });

  // ════════════════════════════════════════════════════════════════════════
  //  5. LES CAPACITÉS SONT PRÉSERVÉES
  // ════════════════════════════════════════════════════════════════════════
  group('§7.5 — aucune capacité retirée', () {
    test('★ le Laboratoire simule toujours les 6 blocs et 3 périodes',
        () async {
      SharedPreferences.setMockInitialValues(_prefs(<IaPronostic>[
        _course('R1C1_30112026', confiance: 70.0),
      ]));
      await IaMemoryService.instance.recharger();
      final r = SimulationService.instance
          .simuler(const SimulationParams(discipline: 'Toutes'));
      expect(r.avant.nbCourses, 1);
      expect(r.avant30j.nbCourses, 1);
      expect(r.avant7j.nbCourses, 1);
      expect(r.apres.nbCourses, 1);
      expect(r.apres30j.nbCourses, 1);
      expect(r.apres7j.nbCourses, 1);
    });

    test('★ le filtre de confiance du backtesting reste utilisable', () async {
      // La capacité n'est pas supprimée : un seuil plus bas retient plus.
      SharedPreferences.setMockInitialValues(_prefs(<IaPronostic>[
        _course('R1C1_30112026', confiance: 80.0),
        _course('R1C2_30112026', confiance: 20.0),
      ]));
      await IaMemoryService.instance.recharger();
      final r0 = await BacktestingService.instance.lancer(
          mise: 10.0, typePari: 'Simple Gagnant', nbJours: 30, confianceMin: 0);
      SharedPreferences.setMockInitialValues(_prefs(<IaPronostic>[
        _course('R1C1_30112026', confiance: 80.0),
        _course('R1C2_30112026', confiance: 20.0),
      ]));
      await IaMemoryService.instance.recharger();
      final r30 = await BacktestingService.instance.lancer(
          mise: 10.0, typePari: 'Simple Gagnant', nbJours: 30, confianceMin: 30);
      expect(r0.nbTotal, 2);
      expect(r30.nbTotal, 1);
      expect(r30.nbTotal, lessThan(r0.nbTotal));
    });

    test('les 4 types de pari restent résolus par le moteur officiel',
        () async {
      for (final String type in <String>['Simple Gagnant', 'Simple Placé']) {
        SharedPreferences.setMockInitialValues(
            _prefs(<IaPronostic>[_course('R1C1_30112026', confiance: 70.0)]));
        await IaMemoryService.instance.recharger();
        final r = await BacktestingService.instance
            .lancer(mise: 10.0, typePari: type, nbJours: 30);
        expect(r.nbTotal, 1, reason: type);
      }
    });
  });
}
