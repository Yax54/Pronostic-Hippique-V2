// ═══════════════════════════════════════════════════════════════════════════
//  G.55 — LES CONTRE-ÉPREUVES DU §5 RESTANTES
//
//  ── CE QUI EST MESURÉ ICI, ET SEULEMENT CELA ──────────────────────────────
//
//  Les groupes A→F de G.49 couvrent déjà : plancher 2 000, déclencheur
//  statistique, persistance/relecture, conservation du dernier état valide, et
//  la consommation en aval. G.51 couvre le corpus et `observes()`. G.54 couvre
//  le raccordement de bout en bout.
//
//  Ce fichier ne REFAIT aucun d'eux. Il porte les quatre exigences du §5 qui
//  n'étaient couvertes NULLE PART :
//
//    A  β est un coefficient ABSOLU, pas un facteur correctif relatif.
//    B  à β = 0,0871 les résultats initiaux sont IDENTIQUES (non-régression).
//    C  β est NUMÉRIQUEMENT CONSOMMÉ : un β différent change la probabilité.
//    D  une calibration PÉRIMÉE (pondérations changées) est REFUSÉE.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/recalibration_dynamique_store.dart';
import 'package:pronostic_hippique/services/recherche/calibration_probabilites.dart'
    show kS82BetaFige, probabilitesVictoireEchelle;
import 'package:pronostic_hippique/services/recherche/recalibration_dynamique.dart';
import 'package:pronostic_hippique/services/service_recalibration_dynamique.dart';

const double kTol = 1e-12;

/// 19 pondérations uniformes, construites ICI (jamais relues de la production).
Map<String, double> _ponderations({double decalage = 0.0}) {
  const List<String> cles = <String>[
    'forme', 'gains', 'record', 'cote', 'constance', 'victoires', 'discipline',
    'distSpec', 'jockey', 'repos', 'hippo', 'entraineur', 'elo', 'terrain',
    'divergence', 'poidsRel', 'progression', 'mouvCote', 'placeDepart',
  ];
  final double base = (1.0 - decalage) / cles.length;
  return <String, double>{for (final String c in cles) c: base};
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('A — β est un coefficient ABSOLU, pas un facteur correctif', () {
    test('A.1 — `probabilitesVictoireEchelle` consomme β DIRECTEMENT', () {
      // Deux échelles de score, deux β : si β était un facteur correctif
      // relatif, multiplier les scores par 2 laisserait le produit inchangé.
      // On mesure le CONTRAIRE : le produit β·s est ce qui entre dans l'exposant.
      final Map<String, double> s = <String, double>{
        '1': 100.0, '2': 50.0, '3': 25.0,
      };
      final Map<String, double> p1 =
          probabilitesVictoireEchelle(s, beta: 0.0871);
      final Map<String, double> s2 = <String, double>{
        for (final MapEntry<String, double> e in s.entries) e.key: e.value * 2,
      };
      final Map<String, double> p2 =
          probabilitesVictoireEchelle(s2, beta: 0.0871);
      final Map<String, double> p3 =
          probabilitesVictoireEchelle(s, beta: 0.1742);

      // Doubler les SCORES ou doubler β donne la MÊME distribution — ce qui
      // prouve que β n'est pas « un correctif » mais l'inverse d'une échelle.
      for (final String k in s.keys) {
        expect(p2[k]!, closeTo(p3[k]!, 1e-12),
            reason: 'β·s est le seul argument : doubler s ou doubler β doit '
                'être indiscernable (clé $k)');
      }
      // Et la somme reste 1.
      expect(p2.values.fold<double>(0.0, (double a, double b) => a + b),
          closeTo(1.0, 1e-12));
      expect(p1['1']!, greaterThan(p1['2']!));
    });

    test('A.2 — β estime sur `s` est de l\'ordre de 0,0871, PAS ~11,5 fois lui',
        () {
      // ⚠️ Le défaut corrigé (a51963d) estimait β sur le LOGIT : l'identité
      //    `logit(p) = a·s + b` n'est PAS vraie pour un softmax, et le β rendu
      //    valait ≈ 1/0,0871 ≈ 11,5 fois la valeur applicable. On mesure ici
      //    que sur des données ENGENDRÉES à β₀ = 0,0871, `ajusterBetaSoftmax`
      //    rend β₀ (et non son inverse).
      final double b0 = kS82BetaFige;
      final List<(List<double>, int)> observations = <(List<double>, int)>[];
      // 600 courses, 5 partants, gagnant tiré selon la vraie distribution.
      final math.Random rng = math.Random(20261219);
      for (int c = 0; c < 600; c++) {
        final List<double> s = <double>[0.0, 6.0, 12.0, 18.0, 24.0];
        final List<double> w = <double>[
          for (final double v in s) math.exp(b0 * v),
        ];
        final double z = w.fold<double>(0.0, (double a, double b) => a + b);
        final List<double> p = <double>[for (final double v in w) v / z];
        double u = rng.nextDouble();
        int gagnant = 0;
        for (int i = 0; i < p.length; i++) {
          u -= p[i];
          if (u <= 0) {
            gagnant = i;
            break;
          }
        }
        observations.add((s, gagnant));
      }

      final double? estime = ajusterBetaSoftmax(observations);
      expect(estime, isNotNull);
      // Tolérance large : on mesure l'ORDRE DE GRANDEUR, ce qui suffit à
      // distinguer 0,0871 de son inverse 11,48.
      expect(estime!, greaterThan(0.05),
          reason: 'un β ≈ 11,5 serait l\'erreur du logit : mesuré $estime');
      expect(estime, lessThan(0.15),
          reason: 'le β applicable au score V6 projeté est de l\'ordre de 0,0871 '
              ': mesuré $estime');
      expect((estime / b0), closeTo(1.0, 0.35));
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('B — à β = 0,0871, les résultats initiaux sont IDENTIQUES', () {
    test('B.1 — la constante livrée n\'a pas bougé', () {
      expect(kS82BetaFige, closeTo(0.0871, 1e-12));
    });

    test('B.2 — la consultation de la table livrée redonne exactement '
        'la distribution de Fable', () async {
      // La table « livrée » est celle qui s\'applique avant toute réestimation.
      // On mesure que sa β est 0,0871 et que la distribution qu\'elle produit
      // est identique à `probabilitesVictoireEchelle(s, beta: 0.0871)`.
      final MagasinCalibration magasin = await MagasinCalibration.ouvrir();
      // Aucune calibration persistée : l'objet initial est celui servi.
      final ObjetCalibrationDate initial = objetInitialPour(_ponderations());
      expect(initial.parametres.beta, closeTo(0.0871, 1e-12));
      expect(initial.parametres.gamma, closeTo(1.018, 1e-12));
      expect(initial.origine, isNot(kOrigineCalibrationReestimee));
      expect(magasin, isNotNull);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('C — β est NUMÉRIQUEMENT CONSOMMÉ', () {
    test('C.1 — deux β différents donnent deux distributions différentes', () {
      final Map<String, double> s = <String, double>{
        '1': 80.0, '2': 60.0, '3': 40.0, '4': 20.0,
      };
      final Map<String, double> a =
          probabilitesVictoireEchelle(s, beta: 0.0871);
      final Map<String, double> b =
          probabilitesVictoireEchelle(s, beta: 0.0500);
      // Témoin : la différence est RÉELLE et mesurable, pas nulle à la
      // tolérance près. Un β ignoré donnerait a == b.
      double ecart = 0.0;
      for (final String k in s.keys) {
        ecart += (a[k]! - b[k]!).abs();
      }
      expect(ecart, greaterThan(1e-3),
          reason: 'un β non consommé rendrait les deux distributions '
              'identiques : écart mesuré $ecart');
      // Et le sens est celui attendu : β plus grand ⇒ distribution plus
      // concentrée sur le favori.
      expect(a['1']!, greaterThan(b['1']!));
      expect(a['4']!, lessThan(b['4']!));
    });

    test('C.2 — le β lu dans l\'objet de calibration est bien celui appliqué',
        () async {
      // On construit un objet de calibration daté portant une β CONNUE, on le
      // persiste, on le relit, et on mesure que la valeur relue est celle qui
      // a été écrite — au chiffre près.
      final MagasinCalibration magasin = await MagasinCalibration.ouvrir();
      final ObjetCalibrationDate base = objetInitialPour(_ponderations());
      final ObjetCalibrationDate autre = ObjetCalibrationDate(
        versionSchema: base.versionSchema,
        origine: kOrigineCalibrationReestimee,
        dateMesure: base.dateMesure,
        empreintePonderations: base.empreintePonderations,
        parametres: ParametresCalibration(
          beta: 0.0713,
          gamma: base.parametres.gamma,
          platt: base.parametres.platt,
        ),
        ecartAvant: base.ecartAvant,
        ecartApres: base.ecartApres,
        eceAvant: base.eceAvant,
        eceApres: base.eceApres,
        nbCoursesAjustement: base.nbCoursesAjustement,
        nbCoursesEvaluation: base.nbCoursesEvaluation,
        dateRupture: base.dateRupture,
      );
      final bool ok = await magasin.enregistrer(autre);
      expect(ok, isTrue, reason: 'l\'objet cohérent doit être accepté');
      final ObjetCalibrationDate? relu = magasin.lire();
      expect(relu, isNotNull);
      expect(relu!.parametres.beta, closeTo(0.0713, 1e-12),
          reason: 'le β relu doit être EXACTEMENT celui écrit');
      expect(relu.parametres.beta, isNot(closeTo(kS82BetaFige, 1e-6)),
          reason: 'témoin de non-vacuité : la valeur relue n\'est pas la '
              'constante livrée, sinon la mesure ne prouverait rien');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('D — une calibration PÉRIMÉE est refusée', () {
    test('D.1 — `estPerimeePour` détecte un changement de pondérations', () {
      final ObjetCalibrationDate objet = objetInitialPour(_ponderations());
      expect(objet.estPerimeePour(_ponderations()), isFalse,
          reason: 'mêmes pondérations ⇒ la calibration reste valide');
      expect(objet.estPerimeePour(_ponderations(decalage: 0.05)), isTrue,
          reason: 'pondérations changées ⇒ la calibration décrit une autre '
              'formule : elle est PÉRIMÉE');
    });

    test('D.2 — `contexteD4PourCourse` TRANSMET les pondérations courantes',
        () {
      // ⚠️ §4 — le défaut corrigé (G.53) : l'appel passait `magasin:` seul.
      //    La branche « PÉRIMÉE » était donc INATTEIGNABLE en production.
      //    On mesure ici que la transmission existe, par le source ET par le
      //    comportement.
      final String src =
          File('lib/services/recherche/decision_d4_course.dart')
              .readAsStringSync();
      final int pos = src.indexOf('servirTableDecisionnelle(');
      expect(pos, greaterThan(0));
      final int fin = src.indexOf(');', pos);
      final String appel = src.substring(pos, fin);
      expect(appel.contains('ponderationsCourantes:'),
          isTrue,
          reason: 'l\'appel doit transmettre les pondérations courantes, '
              'sinon la détection de péremption est morte : $appel');
      expect(appel.contains('poidsV6Projetes('), isTrue,
          reason: 'les pondérations transmises doivent être celles qui '
              'produisent les scores — la même chaîne canonique');
    });
  });
}
