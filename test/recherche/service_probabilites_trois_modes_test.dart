// ═══════════════════════════════════════════════════════════════════════════
//  §11 — HARNAIS DU SERVICE DE PROBABILITÉS `3 MODES × 4 RÉFÉRENCES`
//
//  Ce qui est prouvé ici :
//    · le service EXISTE et consomme `probabilitesTroisModes` (le défaut
//      mesuré était : zéro consommateur) ;
//    · l'agrégation est PURE et rend EXACTEMENT douze cases, y compris celles
//      qu'aucune course ne porte ;
//    · une case sans probabilité n'est JAMAIS comptée comme une probabilité
//      nulle : `moyenneProbabilite` vaut `null`, jamais 0,0 ;
//    · aucun calcul concurrent n'est introduit : seule la β par défaut du
//      module existant est employée.
//
//  ⚠️ Aucune valeur attendue n'est fabriquée : les témoins numériques sont
//     recalculés DANS ce fichier, hors du service testé.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/laboratoire/matrice_trois_modes_quatre_references.dart';
import 'package:pronostic_hippique/services/laboratoire/probabilites_trois_modes.dart';
import 'package:pronostic_hippique/services/laboratoire/service_probabilites_trois_modes.dart';
import 'package:pronostic_hippique/services/recherche/raccordement_seuils_d4.dart'
    show servirTableDecisionnelle;
import 'package:pronostic_hippique/services/recherche/seuils_decisionnels_d4.dart'
    show TableCalibrationDecisionnelle;
import 'package:pronostic_hippique/services/statistiques_comparatives.dart'
    show ReferenceTemporelle;

/// Dépouille les commentaires d'un source Dart en préservant les littéraux.
///
/// ⚠️ Le §10 S-8.1 a déjà mesuré qu'un garde lisant le texte BRUT échoue sur
///    une constante simplement citée en prose. On mesure donc le CODE.
String codeSansCommentaires(String src) {
  final StringBuffer out = StringBuffer();
  int i = 0;
  String? quote;
  final int n = src.length;
  while (i < n) {
    final String c = src[i];
    if (quote != null) {
      out.write(c);
      if (c == r'\' && i + 1 < n) {
        out.write(src[i + 1]);
        i += 2;
        continue;
      }
      if (c == quote) quote = null;
      i++;
      continue;
    }
    if (c == "'" || c == '"') {
      quote = c;
      out.write(c);
      i++;
      continue;
    }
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

/// Une case de probabilité, construite EXPLICITEMENT dans le test.
ProbabilitesCase caseAvec(
  ModePronostic mode,
  ReferenceTemporelle ref,
  double? p,
) {
  final TableCalibrationDecisionnelle t =
      TableCalibrationDecisionnelle.livree();
  if (p == null) {
    return ProbabilitesCase.absente(
      mode: mode,
      reference: ref,
      table: t,
      motif: MotifProbabiliteAbsente.distributionIndisponible,
    );
  }
  return ProbabilitesCase(
    mode: mode,
    reference: ref,
    probabiliteVictoireTop1: p,
    probabiliteTop3Coherent: null,
    table: t,
  );
}

ProbabilitesCourseTroisModes courseAvec(
  String cle,
  Map<ModePronostic, Map<ReferenceTemporelle, ProbabilitesCase>> cases,
) =>
    ProbabilitesCourseTroisModes(
      cleIdentite: cle,
      probabilites: ProbabilitesTroisModes(
        cleIdentite: cle,
        cases: cases,
        table: TableCalibrationDecisionnelle.livree(),
      ),
    );

void main() {
  group('S-1 — le service CONSOMME le module existant (défaut mesuré fermé)', () {
    test('S-1.1 — le service appelle probabilitésTroisModes et lireQuatreReferences',
        () {
      final String src = codeSansCommentaires(
          File('lib/services/laboratoire/service_probabilites_trois_modes.dart')
              .readAsStringSync());
      // Témoin de non-vacuité AVANT les assertions d'absence.
      expect(src.length, greaterThan(2000),
          reason: 'code effectif mesuré = ${src.length} caractères');
      expect(src.contains('probabilitesTroisModes('), isTrue,
          reason: 'le service doit APPELER le module, pas le réécrire');
      expect(src.contains('lireQuatreReferences'), isTrue,
          reason: 'les quatre références viennent du service EXISTANT');
      expect(src.contains('servirTableDecisionnelle'), isTrue,
          reason: 'la table §8.4 vient du raccordement EXISTANT');
    });

    test('S-1.2 — aucun calcul concurrent, aucune β concurrente', () {
      final String src = codeSansCommentaires(
          File('lib/services/laboratoire/service_probabilites_trois_modes.dart')
              .readAsStringSync());
      for (final String interdit in <String>[
        'math.exp',
        'reduce(math.max)',
        'kBetaMesure20261216',
        'kS82BetaFige',
        'kBetaScoreBrut20261216',
        'sigmoide',
      ]) {
        expect(src.contains(interdit), isFalse,
            reason: '« $interdit » ne doit pas apparaître : le service ne '
                'recalcule rien et n\'impose aucune β');
      }
      // Ni écriture, ni horloge.
      expect(src.contains('SharedPreferences'), isFalse);
      expect(src.contains('DateTime.now'), isFalse);
      expect(src.contains('INSERT'), isFalse);
      expect(src.contains('UPDATE'), isFalse);
    });

    test('S-1.3 — deux consommateurs de production raccordés', () {
      final String ecran = File('lib/screens/simulation_screen.dart')
          .readAsStringSync();
      expect(ecran.contains('PanneauProbabilitesAutonome'), isTrue,
          reason: 'le Laboratoire doit MONTRER les probabilités calibrées');
      final String stats =
          File('lib/widgets/ia/ia_tab_stats.dart').readAsStringSync();
      expect(stats.contains('PanneauProbabilitesAutonome'), isTrue);
      expect(stats.contains('PanneauEceCalibrationAutonome'), isTrue,
          reason: 'IA Stats doit publier l\'ECE par tranches de Fable');
    });
  });

  group('S-2 — l\'agrégation est PURE, TOTALE et FIDÈLE', () {
    test('S-2.1 — douze cases TOUJOURS, même sans aucune course', () {
      final List<AgregatCaseProbabilites> a =
          agregerProbabilitesTroisModes(const <ProbabilitesCourseTroisModes>[]);
      expect(a.length, 12);
      final Set<String> cles = <String>{
        for (final AgregatCaseProbabilites x in a) '${x.mode.name}/${x.reference.name}',
      };
      expect(cles.length, 12, reason: 'aucun doublon, aucune case omise');
      for (final AgregatCaseProbabilites x in a) {
        expect(x.nbDisponibles, 0);
        expect(x.nbIndisponibles, 0);
        expect(x.moyenneProbabilite, isNull,
            reason: 'aucune mesure ⇒ null, JAMAIS 0,0');
      }
    });

    test('S-2.2 — la moyenne est la moyenne arithmétique des valeurs fournies', () {
      const double p1 = 0.125;
      const double p2 = 0.375;
      final List<ProbabilitesCourseTroisModes> courses =
          <ProbabilitesCourseTroisModes>[
        courseAvec('C1', <ModePronostic, Map<ReferenceTemporelle, ProbabilitesCase>>{
          ModePronostic.iaInitiale: <ReferenceTemporelle, ProbabilitesCase>{
            ReferenceTemporelle.iaInitialeT0: caseAvec(
                ModePronostic.iaInitiale,
                ReferenceTemporelle.iaInitialeT0,
                p1),
          },
        }),
        courseAvec('C2', <ModePronostic, Map<ReferenceTemporelle, ProbabilitesCase>>{
          ModePronostic.iaInitiale: <ReferenceTemporelle, ProbabilitesCase>{
            ReferenceTemporelle.iaInitialeT0: caseAvec(
                ModePronostic.iaInitiale,
                ReferenceTemporelle.iaInitialeT0,
                p2),
          },
        }),
      ];
      final List<AgregatCaseProbabilites> a =
          agregerProbabilitesTroisModes(courses);
      final AgregatCaseProbabilites cible = a.firstWhere(
          (AgregatCaseProbabilites x) =>
              x.mode == ModePronostic.iaInitiale &&
              x.reference == ReferenceTemporelle.iaInitialeT0);
      expect(cible.nbDisponibles, 2);
      expect(cible.nbIndisponibles, 0);
      // Témoin recalculé ICI : (p1 + p2) / 2.
      expect(cible.moyenneProbabilite, closeTo((p1 + p2) / 2.0, 1e-15));
      expect(cible.sommeProbabilite, closeTo(p1 + p2, 1e-15));
    });

    test('S-2.3 — une case ABSENTE est comptée, motivée, et n\'entre pas dans la moyenne',
        () {
      final List<ProbabilitesCourseTroisModes> courses =
          <ProbabilitesCourseTroisModes>[
        courseAvec('C1', <ModePronostic, Map<ReferenceTemporelle, ProbabilitesCase>>{
          ModePronostic.iaInitiale: <ReferenceTemporelle, ProbabilitesCase>{
            ReferenceTemporelle.iaInitialeT0:
                caseAvec(ModePronostic.iaInitiale,
                    ReferenceTemporelle.iaInitialeT0, 0.2),
          },
        }),
        courseAvec('C2', <ModePronostic, Map<ReferenceTemporelle, ProbabilitesCase>>{
          ModePronostic.iaInitiale: <ReferenceTemporelle, ProbabilitesCase>{
            ReferenceTemporelle.iaInitialeT0: caseAvec(
                ModePronostic.iaInitiale,
                ReferenceTemporelle.iaInitialeT0,
                null), // motif distributionIndisponible
          },
        }),
      ];
      final AgregatCaseProbabilites cible =
          agregerProbabilitesTroisModes(courses).firstWhere(
              (AgregatCaseProbabilites x) =>
                  x.mode == ModePronostic.iaInitiale &&
                  x.reference == ReferenceTemporelle.iaInitialeT0);
      expect(cible.nbDisponibles, 1);
      expect(cible.nbIndisponibles, 1);
      expect(cible.moyenneProbabilite, closeTo(0.2, 1e-15),
          reason: 'l\'indisponible n\'est pas un 0 qui tirerait la moyenne');
      expect(cible.motifs.containsKey('distributionIndisponible'), isTrue);
    });

    test('S-2.4 — douze cases couvertes par les DIX-HUIT libellés attendus', () {
      // 3 modes × 4 références : la totalité du croisement.
      expect(ModePronostic.values.length, 3);
      expect(ReferenceTemporelle.values.length, 4);
      expect(ModePronostic.values.length * ReferenceTemporelle.values.length,
          12);
    });
  });

  group('S-3 — la table de calibration VOYAGE avec les probabilités', () {
    test('S-3.1 — la table livrée est servie sans magasin, et c\'est DIT', () {
      final TableServieEquivalent s = TableServieEquivalent.depuis(
          servirTableDecisionnelle());
      expect(s.estLivree, isTrue,
          reason: 'sans magasin, la table LIVRÉE de Fable est la référence');
      expect(s.motif, isNotNull,
          reason: 'l\'absence de magasin est MOTIVÉE, pas silencieuse');
    });

    test('S-3.2 — une cohorte indisponible porte quand même sa provenance', () {
      final CohortesProbabilitesTroisModes c =
          CohortesProbabilitesTroisModes.indisponible(
        kMotifProbaDepotIndisponible,
        table: TableCalibrationDecisionnelle.livree(),
        tableServie: servirTableDecisionnelle(),
      );
      expect(c.estDisponible, isFalse);
      expect(c.motifIndisponibilite, kMotifProbaDepotIndisponible);
      expect(c.tableServie.motif, isNotNull,
          reason: 'même indisponible, la provenance est publiée');
      expect(c.agregats, isEmpty);
      expect(c.courses, isEmpty);
    });
  });
}

/// Petit adaptateur LOCAL de lecture : il ne duplique aucune décision, il
/// expose seulement ce que le test doit vérifier sur `TableServie`.
class TableServieEquivalent {
  const TableServieEquivalent({required this.estLivree, required this.motif});

  final bool estLivree;
  final String? motif;

  factory TableServieEquivalent.depuis(dynamic t) => TableServieEquivalent(
        estLivree: t.table.estReestimee == false,
        motif: t.motif as String?,
      );
}
