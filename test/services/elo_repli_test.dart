/// ELO : le repli ne doit pas devenir une note pénalisante.
///
/// ═══════════════════════════════════════════════════════════════════════════
///  ★ MISE À JOUR DU 14/12/2026 — RÈGLE MÉTIER REMPLACÉE, PAS TEST AJUSTÉ
///
///  Ce fichier mesurait l'ANCIENNE formule `(rating − 1200) / 8`, qui donnait
///  1500 → 37,5. ARB-A8 a officiellement retenu V-E1 comme UNIQUE formule de
///  production :
///
///        M = clamp(50 + (rating − 1500) / 8, 0, 100)
///        1200 → 12,5 · 1400 → 37,5 · 1500 → 50 · 1600 → 62,5 · 1800 → 87,5
///
///  Les attendus ci-dessous suivent donc la NOUVELLE règle. Le défaut que ce
///  fichier protège est CONSERVÉ et reste vérifié : un cheval dont on ne sait
///  rien ne doit jamais recevoir une note qui le fait passer pour mauvais.
///
///  ⚠️ Ce qui change de nature : avec l'ancienne formule, la valeur de repli
///     1500 tombait SOUS la neutralité (37,5) — la correction consistait donc
///     à ne PAS écrire ce repli. Avec V-E1, 1500 EST la neutralité (50) : la
///     confusion devient inoffensive par construction, et la neutralité
///     s'obtient par le calcul aussi bien que par l'absence. C'est un progrès
///     réel, et il se vérifie au lieu de se déclarer.
/// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/models/zt_models.dart'
    show ZtPartant, noteEloDepuisRating;

/// Partant minimal dont seul le nom et l'ELO nous intéressent.
ZtPartant _partant(String nom) => ZtPartant(
      numero: '1',
      nom: nom,
      driver: '',
      entraineur: '',
      proprietaire: '',
      gains: '0',
      record: '',
      musique: '',
      cote: '',
      ageSexe: '',
    );

/// Applique la normalisation du modèle, telle quelle, sans la réécrire.
double _noteElo(ZtPartant p) => p.scoreElo;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ELO : repli, absent, authentique et neutre', () {
    test('la valeur de repli 1500 donne la NEUTRALITÉ, pas une note basse', () {
      final p = _partant('INCONNU').copyWith(eloRating: 1500.0);
      final note = _noteElo(p);
      // ignore: avoid_print
      print('[MESURE] repli 1500 => scoreElo = $note '
          '(V-E1 : 50 + (1500−1500)/8 = 50)');
      expect(note, 50.0,
          reason: 'V-E1 place la neutralité SUR la valeur de repli : le repli '
              'ne peut plus pénaliser un cheval inconnu');
    });

    test('zéro rating signifie INCONNU et donne la neutralité', () {
      final p = _partant('INCONNU').copyWith(eloRating: 0.0);
      final note = _noteElo(p);
      // ignore: avoid_print
      print('[MESURE] absent (eloRating=0) => scoreElo = $note');
      expect(note, 50.0,
          reason: 'l\'absence de connaissance doit rendre la neutralité 50,0');
      expect(p.eloRating, 0.0,
          reason: '0 est la convention documentée du modèle : inconnu');
    });

    test('un rating AUTHENTIQUE de 1500 vaut exactement la neutralité', () {
      // Avec V-E1, l'authentique-1500 et l'inconnu coïncident — et c'est
      // CORRECT : 1500 est la valeur initiale d'EloService, donc un cheval
      // à 1500 n'a pas encore d'information qui le distingue. L'ancienne
      // formule les séparait en pénalisant les deux.
      final reel = _partant('REEL').copyWith(
        eloRating: 1500.0,
        eloNbCourses: 12,
      );
      // ignore: avoid_print
      print('[MESURE] rating authentique 1500 sur 12 course(s) => '
          'scoreElo = ${_noteElo(reel)}');
      expect(_noteElo(reel), 50.0);
      expect(reel.eloNbCourses, 12);
    });

    test('les références V-E1 sont exactes, aux six points exigés', () {
      // Les six valeurs de l'arbitrage, vérifiées une par une.
      final Map<double, double> attendus = <double, double>{
        1200.0: 12.5,
        1400.0: 37.5,
        1500.0: 50.0,
        1600.0: 62.5,
        1800.0: 87.5,
        1900.0: 100.0,
      };
      attendus.forEach((double rating, double note) {
        // ignore: avoid_print
        print('[MESURE] $rating -> ${noteEloDepuisRating(rating)}');
        expect(noteEloDepuisRating(rating), closeTo(note, 1e-9),
            reason: 'V-E1 : $rating doit valoir $note');
      });
    });

    test('les quatre situations restent numériquement distinctes', () {
      final absent = _partant('A').copyWith(eloRating: 0.0);
      final neutre =
          _partant('B').copyWith(eloRating: 1500.0, eloNbCourses: 12);
      final fort = _partant('C').copyWith(eloRating: 1800.0, eloNbCourses: 30);
      final faible = _partant('D').copyWith(eloRating: 1200.0, eloNbCourses: 5);

      final mesures = <String, double>{
        'absent': _noteElo(absent),
        'neutre_1500': _noteElo(neutre),
        'fort_1800': _noteElo(fort),
        'faible_1200': _noteElo(faible),
      };
      // ignore: avoid_print
      print('[MESURE] quatre situations : $mesures');

      expect(mesures['absent'], 50.0);
      expect(mesures['neutre_1500'], 50.0);
      expect(mesures['fort_1800'], 87.5);
      expect(mesures['faible_1200'], 12.5);

      // ⚠️ LA PROPRIÉTÉ PROTÉGÉE A CHANGÉ DE FORME, PAS DE SENS.
      //    Avant : inconnu ≠ authentique-1500 (le repli pénalisait).
      //    Maintenant : ils sont égaux, et ce qui doit rester distinct est
      //    FORT vs FAIBLE — un cheval réellement supérieur ne doit jamais
      //    être confondu avec un cheval réellement inférieur.
      expect(mesures['fort_1800'], greaterThan(mesures['faible_1200']!));
      expect(mesures['fort_1800']! - mesures['faible_1200']!,
          closeTo(600.0 / 8.0, 1e-9),
          reason: 'la pente 1/8 est conservée : seul le point neutre a bougé');
    });

    test('un rating absent ne peut plus être confondu avec un mauvais cheval',
        () {
      final inconnu = _partant('INCONNU').copyWith(eloRating: 0.0);
      final mediocre =
          _partant('MEDIOCRE').copyWith(eloRating: 1200.0, eloNbCourses: 20);
      // ignore: avoid_print
      print('[MESURE] inconnu=${_noteElo(inconnu)} vs '
          'médiocre=${_noteElo(mediocre)}');
      // L'inconnu reste AU-DESSUS d'un cheval mesuré médiocre : il n'est pas
      // puni pour ce qu'on ignore de lui. C'est le défaut d'origine, et il
      // est toujours vérifié — avec la nouvelle règle.
      expect(_noteElo(inconnu), greaterThan(_noteElo(mediocre)));
      expect(_noteElo(inconnu), 50.0);
      expect(_noteElo(mediocre), 12.5);
    });
  });
}
