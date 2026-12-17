/// ═══════════════════════════════════════════════════════════════════════════
///  E10-L3-11 — CONTRE-ÉPREUVE DE L'ADAPTATION D'AFFICHAGE DE L'IA INTERACTIVE
///
///  Prescription démontrée ici (§4 du dossier Fable, ligne « IA interactive ») :
///
///    « Afficher `p` et `P_B` en pourcentage, jamais le score comme une
///      probabilité ; employer le vocabulaire du tableau de D3. »
///
///  ── CE QUE CES TESTS DOIVENT PROUVER, ET PAS SEULEMENT VÉRIFIER ───────────
///
///  Un test qui se contente de constater qu'une chaîne contient « % » passerait
///  aussi bien sur un code faux. Chaque groupe ci-dessous mesure donc une
///  propriété qui ÉCHOUE si mécanisme est cassé :
///
///    A. `p` est un POURCENTAGE : 0,237 → « 23,7 % », et NON « 0,237 ».
///    B. Le SCORE n'est JAMAIS un pourcentage : unité « pts », et un score
///       valant 88 ne produit jamais « 88 % ».
///    C. `P_B` est LUE dans le champ du PARI, pas dans celui du Gagnant :
///       cinq types, cinq probabilités distinctes, aucune substitution.
///    D. Une distribution INDISPONIBLE produit un MOTIF nommé, jamais un 0 %.
///    E. Une décision lue à T0 SANS distribution ne produit AUCUNE probabilité
///       et le DIT — aucune reconstruction avec les paramètres actuels.
///    F. Le vocabulaire D3 est employé LITTÉRALEMENT.
///    G. Garde structurelle : aucun recalage concurrent dans le module
///       (R-13.1), et aucun accès à l'horloge.
/// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/services/presentation_probabilites_ia.dart';
import 'package:pronostic_hippique/services/recherche/raccordement_seuils_d4.dart'
    show
        ProbabilitesDecisionnelles,
        MotifIndisponibiliteDecision;
import 'package:pronostic_hippique/services/recherche/seuils_decisionnels_d4.dart'
    show TableCalibrationDecisionnelle;

/// Table de calibration NEUTRE pour les tests de présentation : elle n'est
/// jamais appliquée par le module (qui ne calcule aucune probabilité), mais le
/// constructeur de [ProbabilitesDecisionnelles] l'exige.
TableCalibrationDecisionnelle tableDeTest() =>
    TableCalibrationDecisionnelle.livree();

/// Construit une distribution de l'instant avec des probabilités DISTINCTES
/// par type, afin qu'une substitution de champ soit détectable.
ProbabilitesDecisionnelles distributionDistincte() =>
    ProbabilitesDecisionnelles(
      probabiliteSimpleGagnant: 0.237,
      probabiliteSimplePlace: 0.612,
      probabiliteCoupleGagnant: 0.081,
      probabiliteCouplePlace: 0.354,
      probabiliteTierce: 0.019,
      table: tableDeTest(),
      numeroGagnant: '3',
      numeroPlace: '3',
      coupleGagnant: const <String>['3', '7'],
      couplePlace: const <String>['3', '7'],
      tierce: const <String>['3', '7', '1'],
      coteGagnant: 4.2,
    );

void main() {
  group('A — `p` est un POURCENTAGE, pas une fraction', () {
    test('A.1 — 0,237 devient « 23,7 % » et JAMAIS « 0,237 »', () {
      final PresentationProbabilites pres = presenterProbabilites(
        probabilites: distributionDistincte(),
        typePari: 'Simple Gagnant',
        scorePoints: 88.0,
      );
      expect(pres.probabiliteVictoire, isNotNull,
          reason: 'la probabilité de victoire doit être produite');
      expect(pres.probabiliteVictoire!.valeur, '23,7',
          reason: 'la valeur est le POURCENTAGE, pas la fraction brute');
      expect(pres.probabiliteVictoire!.unite, '%');
      expect(pres.probabiliteVictoire!.texte, '23,7 %');
      // LE TÉMOIN QUI ÉCHOUE SI LE MÉCANISME EST CASSÉ : une recopie de la
      // fraction brute produirait « 0,237 » ou « 0 % ».
      expect(pres.probabiliteVictoire!.texte, isNot(contains('0,237')));
      expect(pres.probabiliteVictoire!.brut, closeTo(0.237, 1e-12),
          reason: 'la valeur d\'origine reste consultable');
    });

    test('A.2 — les bornes 0 et 1 sont rendues sans invention', () {
      expect(formaterPourcentage(0.0), '0,0');
      expect(formaterPourcentage(1.0), '100,0');
      expect(formaterPourcentage(0.5), '50,0');
    });

    test('A.3 — hors [0,1] ou non fini : `null`, JAMAIS « 0 % »', () {
      // Un « 0 % » se lirait « événement impossible » ; ce n'est pas une
      // absence de donnée. Chaque cas doit rendre `null`.
      expect(formaterPourcentage(null), isNull, reason: 'absence');
      expect(formaterPourcentage(-0.001), isNull, reason: 'négatif');
      expect(formaterPourcentage(1.001), isNull, reason: 'supérieur à 1');
      expect(formaterPourcentage(double.nan), isNull, reason: 'NaN');
      expect(formaterPourcentage(double.infinity), isNull, reason: 'infini');
    });
  });

  group('B — le SCORE n\'est jamais une probabilité', () {
    test('B.1 — un score de 88 est rendu « 88 pts », jamais « 88 % »', () {
      final PresentationProbabilites pres = presenterProbabilites(
        probabilites: distributionDistincte(),
        typePari: 'Simple Gagnant',
        scorePoints: 88.0,
      );
      expect(pres.score, isNotNull);
      expect(pres.score!.valeur, '88');
      expect(pres.score!.unite, 'pts',
          reason: 'D3 : le score est en POINTS (0-100), pas en %');
      expect(pres.score!.texte, '88 pts');
      expect(pres.score!.texte, isNot(contains('%')),
          reason: 'LA confusion qu\'interdit le §4');
    });

    test('B.2 — un score de 100 reste « 100 pts », et non « 100 % »', () {
      // Témoin de collision : 100 est la SEULE valeur où point et pourcentage
      // coïncident numériquement. C'est donc là qu'une confusion d'unité
      // serait la plus difficile à voir — et elle est mesurée ici.
      final PresentationProbabilites pres = presenterSansDistributionConservee(
        scorePoints: 100.0,
      );
      expect(pres.score!.texte, '100 pts');
      expect(pres.score!.unite, kUniteScoreIa);
      expect(pres.score!.unite, isNot(kUnitePourcentage));
    });

    test('B.3 — un score hors [0,100] est refusé, pas affiché', () {
      expect(formaterScorePoints(null), isNull);
      expect(formaterScorePoints(-1.0), isNull);
      expect(formaterScorePoints(100.5), isNull);
      expect(formaterScorePoints(double.nan), isNull);
      // Un score de 100,0 est légitime.
      expect(formaterScorePoints(100.0), '100');
      expect(formaterScorePoints(0.0), '0');
    });
  });

  group('C — `P_B` est LUE dans le champ du PARI, sans substitution', () {
    test('C.1 — cinq types, cinq probabilités DISTINCTES', () {
      final ProbabilitesDecisionnelles d = distributionDistincte();
      final Map<String, String?> mesures = <String, String?>{
        for (final String t in <String>[
          'Simple Gagnant',
          'Simple Placé',
          'Couplé Gagnant',
          'Couplé Placé',
          'Tiercé',
        ])
          t: presenterProbabilites(probabilites: d, typePari: t)
              .probabilitePaiement
              ?.texte,
      };
      expect(mesures['Simple Gagnant'], '23,7 %');
      expect(mesures['Simple Placé'], '61,2 %');
      expect(mesures['Couplé Gagnant'], '8,1 %');
      expect(mesures['Couplé Placé'], '35,4 %');
      expect(mesures['Tiercé'], '1,9 %');

      // TÉMOIN D'ABSENCE DE SUBSTITUTION : les cinq valeurs sont deux à deux
      // distinctes. Si un seul type lisait le champ d'un autre, deux entrées
      // deviendraient égales et ce contrôle échouerait.
      final Set<String> uniques = mesures.values.whereType<String>().toSet();
      expect(uniques.length, 5,
          reason: 'une substitution de champ produirait un doublon : $mesures');
    });

    test('C.2 — Quarté+ et Quinté+ ne fabriquent AUCUNE probabilité', () {
      // Hors périmètre D4 : on n\'emprunte pas la probabilité du Gagnant.
      for (final String t in <String>['Quarté+', 'Quinté+']) {
        final PresentationProbabilites pres = presenterProbabilites(
          probabilites: distributionDistincte(),
          typePari: t,
        );
        expect(pres.probabilitePaiement, isNull,
            reason: '$t est hors périmètre D4 : aucune P_B ne doit être publiée');
        expect(pres.motifIndisponibilite, isNotNull,
            reason: 'une absence doit être MOTIVÉE, jamais muette');
      }
    });

    test('C.3 — un type inconnu ne produit rien, et le dit', () {
      final PresentationProbabilites pres = presenterProbabilites(
        probabilites: distributionDistincte(),
        typePari: 'Pari inventé',
      );
      expect(pres.probabilitePaiement, isNull);
      expect(pres.probabiliteVictoire, isNull);
      expect(pres.motifIndisponibilite, isNotNull);
    });
  });

  group('D — une distribution INDISPONIBLE produit un MOTIF, jamais un 0 %', () {
    test('D.1 — les cinq motifs gardent chacun leur libellé', () {
      final Map<MotifIndisponibiliteDecision, String> attendus =
          <MotifIndisponibiliteDecision, String>{
        MotifIndisponibiliteDecision.champVide: 'aucun partant',
        MotifIndisponibiliteDecision.effectifInsuffisant: 'moins de 5 partants',
        MotifIndisponibiliteDecision.coteInconnue: 'cote indisponible',
        MotifIndisponibiliteDecision.horsPerimetreD4: 'hors du périmètre',
        MotifIndisponibiliteDecision.distributionIndisponible:
            'distribution de probabilités indisponible',
      };
      attendus.forEach((MotifIndisponibiliteDecision m, String extrait) {
        final String libelle = libelleMotifIndisponibilite(m);
        expect(libelle, contains(extrait),
            reason: 'motif ${m.name} mal libellé : « $libelle »');
      });
      // TÉMOIN D'ABSENCE DE FUSION : les cinq libellés sont distincts.
      final Set<String> tous = attendus.keys
          .map(libelleMotifIndisponibilite)
          .toSet();
      expect(tous.length, 5,
          reason: 'deux motifs fusionnés rendraient une abstention '
              'indiscernable d\'une autre cause');
    });

    test('D.2 — indisponible ⇒ p et P_B nulles, motif nommé, score conservé',
        () {
      final ProbabilitesDecisionnelles ind = ProbabilitesDecisionnelles
          .indisponible(
        table: tableDeTest(),
        motif: MotifIndisponibiliteDecision.effectifInsuffisant,
      );
      final PresentationProbabilites pres = presenterProbabilites(
        probabilites: ind,
        typePari: 'Couplé Gagnant',
        scorePoints: 71.0,
      );
      expect(pres.probabiliteVictoire, isNull);
      expect(pres.probabilitePaiement, isNull);
      expect(pres.motifIndisponibilite, contains('moins de 5 partants'));
      // Le score, lui, reste affichable : c'est une note, pas une probabilité.
      expect(pres.score?.texte, '71 pts');
      expect(pres.estComplete, isFalse);
      expect(pres.vocabulaireComplet, isFalse);
    });
  });

  group('E — décision lue à T0 : AUCUNE reconstruction', () {
    test('E.1 — sans distribution conservée, aucune probabilité n\'est publiée',
        () {
      final PresentationProbabilites pres = presenterSansDistributionConservee(
        scorePoints: 88.0,
      );
      expect(pres.probabiliteVictoire, isNull,
          reason: 'aucune p ne doit être fabriquée avec les paramètres actuels');
      expect(pres.probabilitePaiement, isNull,
          reason: 'aucune P_B ne doit être fabriquée avec les paramètres actuels');
      expect(pres.motifIndisponibilite, isNotNull);
      expect(pres.motifIndisponibilite, contains('T0'));
      expect(pres.motifIndisponibilite, contains('reconstruites'));
      expect(pres.vocabulaireComplet, isFalse);
      // Le score reste affichable : note conservée, unité POINTS.
      expect(pres.score?.texte, '88 pts');
    });

    test('E.2 — le module n\'expose AUCUN chemin de reconstruction', () {
      // TÉMOIN STRUCTUREL : les deux seules fabriques de présentation sont
      // mesurées. S'il en apparaissait une troisième, capable de produire une
      // probabilité à partir d'autre chose qu'une distribution de l'instant,
      // ce contrôle le signalerait par un décompte inattendu.
      final String src = File(
              'lib/services/presentation_probabilites_ia.dart')
          .readAsStringSync();
      int occurrences(RegExp motif) => motif.allMatches(src).length;
      expect(occurrences(RegExp(r'PresentationProbabilites\s+presenter')), 2,
          reason: 'exactement deux fabriques : instant, et sans distribution');
    });
  });

  group('F — le vocabulaire D3 est employé LITTÉRALEMENT', () {
    test('F.1 — les libellés sont ceux du tableau D3', () {
      expect(kLibelleScoreIa, 'Score IA');
      expect(kLibelleProbabiliteVictoire, 'Probabilité de victoire');
      expect(kLibelleProbabilitePlacement, 'Probabilité de placement');
      expect(kLibelleProbabilitePaiement,
          'Probabilité de paiement (pari)');
      expect(kLibelleEsperanceRendementNet, contains('non validé'));
    });

    test('F.2 — le libellé affiché est EXACTEMENT celui de la constante', () {
      final PresentationProbabilites pres = presenterProbabilites(
        probabilites: distributionDistincte(),
        typePari: 'Simple Gagnant',
        scorePoints: 88.0,
      );
      expect(pres.probabiliteVictoire!.libelle, kLibelleProbabiliteVictoire);
      expect(pres.probabilitePaiement!.libelle, kLibelleProbabilitePaiement);
      expect(pres.score!.libelle, kLibelleScoreIa);
    });

    test('F.4 — sans score fourni, le score est ABSENT et non un zéro', () {
      // Témoin complémentaire : l'absence d'une note ne doit jamais être
      // rendue « 0 pt », qui se lirait « dernière chance nulle ».
      final PresentationProbabilites pres = presenterProbabilites(
        probabilites: distributionDistincte(),
        typePari: 'Simple Gagnant',
      );
      expect(pres.score, isNull,
          reason: 'aucun score fourni ⇒ aucune note inventée');
      // Les probabilités, elles, restent disponibles.
      expect(pres.probabiliteVictoire?.texte, '23,7 %');
    });

    test('F.3 — les unités sont déclarées une seule fois, et distinctes', () {
      expect(kUniteScoreIa, 'pts');
      expect(kUnitePourcentage, '%');
      expect(kUniteScoreIa, isNot(kUnitePourcentage));
    });
  });

  group('G — gardes structurelles (R-13.1 et absence d\'horloge)', () {
    test('G.1 — le module n\'importe AUCUN module de recalage', () {
      final List<String> lignes = File(
              'lib/services/presentation_probabilites_ia.dart')
          .readAsStringSync()
          .split('\n');
      final RegExp directive =
          RegExp(r'''^\s*(?:import|export)\s+['"]([^'"]+)['"]''');
      final List<String> importes = <String>[];
      for (final String l in lignes) {
        final RegExpMatch? m = directive.firstMatch(l);
        if (m != null) importes.add(m.group(1)!);
      }
      // Un SEUL import : le type de la distribution et son motif. Rien de
      // mathématique, rien de calibré.
      expect(importes, <String>['recherche/raccordement_seuils_d4.dart'],
          reason: 'imports mesurés : $importes');
      for (final String interdit in <String>[
        'recalibration_dynamique.dart',
        'calibration_probabilites.dart',
        'probabilites_pari_ia.dart',
        'pont_probabilites_pari.dart',
      ]) {
        expect(importes.any((String i) => i.contains(interdit)), isFalse,
            reason: 'R-13.1 : aucun recalage concurrent — $interdit importé');
      }
    });

    test('G.2 — le module ne consulte AUCUNE horloge et n\'écrit RIEN', () {
      final String src = _sansCommentaires(
          File('lib/services/presentation_probabilites_ia.dart')
              .readAsStringSync());
      for (final String interdit in <String>[
        'DateTime.now(',
        'Stopwatch(',
        'Random(',
        'SharedPreferences',
        'setValue(',
        'await ',
      ]) {
        expect(src.contains(interdit), isFalse,
            reason: 'le module doit rester PUR : « $interdit » trouvé');
      }
      // TÉMOIN DE NON-VACUITÉ : le source mesuré n\'est pas vide.
      expect(src.length, greaterThan(1000));
    });

    test('G.3 — aucun recalcul de Platt, aucune sigmoïde dans le module', () {
      final String src = _sansCommentaires(
          File('lib/services/presentation_probabilites_ia.dart')
              .readAsStringSync());
      for (final String interdit in <String>[
        'Platt',
        'sigmoide',
        'logit',
        'exp(',
        'log(',
      ]) {
        expect(src.contains(interdit), isFalse,
            reason: 'calcul de recalage détecté dans un module d\'affichage : '
                '« $interdit »');
      }
    });
  });
}

/// Dépouille les commentaires d'un source Dart, en préservant les littéraux de
/// chaîne. Même technique que les gardes existantes du dépôt : un `//` dans une
/// chaîne n'est pas un commentaire, et une mention en commentaire ne prouve
/// aucune consommation.
String _sansCommentaires(String src) {
  final StringBuffer out = StringBuffer();
  int i = 0;
  while (i < src.length) {
    if (src.startsWith('//', i)) {
      while (i < src.length && src[i] != '\n') {
        i++;
      }
    } else if (src.startsWith('/*', i)) {
      i += 2;
      while (i < src.length && !src.startsWith('*/', i)) {
        i++;
      }
      i += 2;
    } else if (src[i] == "'" || src[i] == '"') {
      final String quote = src[i];
      out.write(src[i]);
      i++;
      while (i < src.length && src[i] != quote) {
        if (src[i] == r'\' && i + 1 < src.length) {
          out.write(src[i]);
          i++;
        }
        out.write(src[i]);
        i++;
      }
      if (i < src.length) {
        out.write(src[i]);
        i++;
      }
    } else {
      out.write(src[i]);
      i++;
    }
  }
  return out.toString();
}
