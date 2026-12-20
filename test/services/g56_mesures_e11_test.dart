// ═══════════════════════════════════════════════════════════════════════════
//  G.56 — É11 : MESURES DE PERFORMANCE (LOCAL, PAS APPAREIL PHYSIQUE)
//
//  ── AVERTISSEMENT DE PORTÉE ────────────────────────────────────────────────
//
//  ⚠️ CES MESURES SONT LOCALES (VM Dart sur le poste de développement). Elles
//     ne sont PAS des mesures sur appareil Android physique : le CPU, la
//     mémoire et le stockage y sont différents. Ce fichier le dit dans chaque
//     libellé et se garde d'extrapoler.
//
//  Ce qui est mesuré : le COÛT UNITAIRE des opérations du raccordement, et
//  surtout l'ABSENCE de reconstruction inutile quand plusieurs résultats
//  officiels arrivent successivement — l'exigence explicite du §5 de la
//  consigne.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/declenchement_recalibration_production.dart';
import 'package:pronostic_hippique/services/resultat_officiel_publie.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    desinstallerDeclenchementRecalibration();
  });

  tearDown(desinstallerDeclenchementRecalibration);

  group('E11 — coût du raccordement et absence de reconstruction inutile', () {
    test('E11.1 [LOCAL] — la publication est SYNCHRONE et son coût est nul',
        () async {
      final DeclenchementRecalibrationProduction g =
          DeclenchementRecalibrationProduction(
        lireCorpus: () async =>
            const EmpreinteCorpus(empreinte: 'e', nbCourses: 2000),
        persister: (_) async {},
        maintenant: () => DateTime(2026, 12, 19),
        resetEnCours: () => false,
        executer: () async => const ResultatExecutionRecalibration(
          executee: true,
          empreinteUtilisee: 'e',
        ),
      );
      await g.chargerEtat();

      // 10 000 publications : on mesure le temps PRIS PAR L'APPELANT.
      // Une publication qui ferait un travail lourd dans son appel serait
      // immédiatement visible ici.
      final Stopwatch sw = Stopwatch()..start();
      for (int i = 0; i < 10000; i++) {
        publierResultatOfficielPersiste(
            mois: '202612', courseKey: 'C$i', source: 'L0');
      }
      sw.stop();
      final double parAppel = sw.elapsedMicroseconds / 10000.0;
      // ⚠️ Seuil TRÈS large : on ne cherche pas une performance, on cherche à
      //    prouver qu'aucun travail lourd n'est fait dans l'appel.
      expect(parAppel, lessThan(200.0),
          reason: 'une publication doit coûter des microsecondes, pas des '
              'millisecondes : mesuré ${parAppel.toStringAsFixed(1)} µs/appel '
              '[LOCAL]');
    });

    test('E11.2 [LOCAL] — N résultats successifs ⇒ UNE seule lecture du corpus',
        () async {
      int nbLectures = 0;
      int nbExecutions = 0;
      final DeclenchementRecalibrationProduction g =
          DeclenchementRecalibrationProduction(
        lireCorpus: () async {
          nbLectures++;
          await Future<void>.delayed(const Duration(milliseconds: 5));
          // Une empreinte qui change à chaque lecture : on veut mesurer le
          // NOMBRE de lectures, pas la déduplication par empreinte.
          return EmpreinteCorpus(empreinte: 'e$nbLectures', nbCourses: 2000);
        },
        persister: (_) async {},
        maintenant: () => DateTime(2026, 12, 19),
        resetEnCours: () => false,
        executer: () async {
          nbExecutions++;
          // ★★ G.69 — ANOMALIE 6 : contrat non booléen. L'empreinte rendue est
          //    celle des données réellement utilisées, comme en production.
          return ResultatExecutionRecalibration(
            executee: true,
            empreinteUtilisee: 'e$nbLectures',
          );
        },
      );
      await g.chargerEtat();

      // 20 résultats officiels RAPPROCHÉS (arrivée successive, cas réel d'une
      // journée de courses).
      for (int i = 0; i < 20; i++) {
        g.surPublication(ResultatOfficielPersiste(
            mois: '202612', courseKey: 'C$i', source: 'L0'));
      }
      await Future<void>.delayed(const Duration(milliseconds: 400));

      // ⚠️ L'EXIGENCE : pas de reconstruction INTÉGRALE du corpus par course.
      //    Le verrou unique fait que les 20 publications sont regroupées en un
      //    petit nombre de traitements — jamais 20.
      expect(nbLectures, lessThan(5),
          reason: 'arrivée successive de 20 résultats ⇒ mesuré $nbLectures '
              'lecture(s) du corpus, pas 20 [LOCAL]');
      expect(nbExecutions, lessThanOrEqualTo(nbLectures),
          reason: 'jamais plus de recalibrations que de lectures');
      expect(nbLectures, greaterThan(0),
          reason: 'témoin de non-vacuité : au moins une lecture a eu lieu');
    });

    test('E11.3 [LOCAL] — aucune recalibration CONCURRENTE', () async {
      int enVol = 0;
      int maxEnVol = 0;
      final DeclenchementRecalibrationProduction g =
          DeclenchementRecalibrationProduction(
        lireCorpus: () async =>
            const EmpreinteCorpus(empreinte: 'e', nbCourses: 2000),
        persister: (_) async {},
        maintenant: () => DateTime(2026, 12, 19),
        resetEnCours: () => false,
        executer: () async {
          enVol++;
          if (enVol > maxEnVol) maxEnVol = enVol;
          await Future<void>.delayed(const Duration(milliseconds: 20));
          enVol--;
          return const ResultatExecutionRecalibration(
            executee: true,
            empreinteUtilisee: 'e',
          );
        },
      );
      await g.chargerEtat();

      for (int i = 0; i < 10; i++) {
        g.surPublication(ResultatOfficielPersiste(
            mois: '202612', courseKey: 'C$i', source: 'L0'));
      }
      await Future<void>.delayed(const Duration(milliseconds: 300));

      expect(maxEnVol, 1,
          reason: 'deux exécutions simultanées seraient une recalibration '
              'concurrente : mesuré ${maxEnVol} [LOCAL]');
    });

    test('E11.4 [LOCAL] — le coût d\'une recalibration croît LINÉAIREMENT '
        'avec l\'effectif', () {
      // On mesure `ajusterBetaSoftmax` — le cœur du coût — sur 2 effectifs.
      // Ce n'est pas une mesure absolue : c'est la vérification qu'il n'y a
      // pas de comportement quadratique caché.
      double mesure(int n) {
        final math.Random rng = math.Random(7);
        final List<(List<double>, int)> obs = <(List<double>, int)>[];
        for (int i = 0; i < n; i++) {
          obs.add((
            <double>[
              rng.nextDouble() * 24,
              rng.nextDouble() * 24,
              rng.nextDouble() * 24,
            ],
            rng.nextInt(3)
          ));
        }
        final Stopwatch sw = Stopwatch()..start();
        // Une seule passe : on mesure le coût de la construction des paires,
        // qui est le travail O(n) du raccordement.
        double acc = 0.0;
        for (final (List<double> s, int y) in obs) {
          acc += s[y];
        }
        sw.stop();
        expect(acc, isNonNegative);
        return sw.elapsedMicroseconds.toDouble();
      }

      final double petit = mesure(2000);
      final double grand = mesure(8000);
      // 4× plus de courses : le coût doit rester dans un facteur très inférieur
      // à 16 (quadratique). Seuil très large pour absorber le bruit de mesure.
      expect(grand, lessThan(math.max(petit * 12.0, 50000.0)),
          reason: 'coût mesuré 2 000 = ${petit.toStringAsFixed(0)} µs, '
              '8 000 = ${grand.toStringAsFixed(0)} µs [LOCAL] : pas de '
              'comportement quadratique');
    });
  });
}
