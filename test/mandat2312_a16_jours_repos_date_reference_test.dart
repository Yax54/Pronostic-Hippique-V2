// ═══════════════════════════════════════════════════════════════════════════
//  MANDAT RÉSIDUEL DU 24/12/2026 — CONSTAT A16
//  « Date de référence incorrecte pour les jours de repos »
//
//  Défaut mesuré dans le code de départ (a5897b6), zone_turf_service.dart :
//      joursRepos = DateTime.now().difference(parsed).inDays.abs();
//    (1) la référence était « maintenant » et non la DATE DE LA COURSE ;
//    (2) `.abs()` transformait une performance POSTÉRIEURE à la course en
//        durée de repos POSITIVE.
//
//  Ce fichier épingle les deux garanties :
//    · la différence est SIGNÉE et relative à la date de course ;
//    · une date postérieure à la course est REFUSÉE (aucun repos fabriqué) ;
//    · aucune `.abs()` ne subsiste sur un calcul de jours de repos.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const String _src = 'lib/services/zone_turf_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final String source = File(_src).readAsStringSync();

  /// Retire le texte des commentaires de ligne : une expression CITÉE dans un
  /// commentaire de chantier (« AVANT : ... ») n'est pas du code actif.
  String sansCommentaires(String src) => src
      .split('\n')
      .map((l) => l.contains('//') ? l.substring(0, l.indexOf('//')) : l)
      .join('\n');
  final String code = sansCommentaires(source);

  group('A16 — référence de date des jours de repos', () {
    test('A16-T1 — plus de `.inDays.abs()` sur le calcul de repos', () {
      // Aucune occurrence active (hors commentaires) de `.inDays.abs()`.
      final List<String> lignes = source.split('\n');
      int occurrencesActives = 0;
      for (final String l in lignes) {
        final String sansCommentaire = l.contains('//')
            ? l.substring(0, l.indexOf('//'))
            : l;
        if (sansCommentaire.contains('inDays.abs()')) occurrencesActives++;
      }
      expect(occurrencesActives, 0,
          reason: '★ `.abs()` transformait une date future en repos positif');
    });

    test('A16-T2 — la référence de repos est `heureDt`, plus `DateTime.now()` '
        'pour la priorité 2', () {
      // Le bloc « Priorité 2 : dateDernierePerformance » doit calculer la
      // différence depuis `heureDt`.
      final int i = code.indexOf('final dateDernPerf = pm[');
      expect(i, greaterThan(0));
      final String bloc = code.substring(i, i + 900);
      expect(bloc.contains('heureDt.difference(parsed).inDays'), isTrue,
          reason: '★ la différence doit être prise depuis la date de course');
      expect(bloc.contains('DateTime.now().difference(parsed)'), isFalse,
          reason: '★ `DateTime.now()` ne doit plus servir de référence ici');
      // Signée : un jours négatif doit être refusé (garde `jours >= 0`).
      expect(bloc.contains('if (jours >= 0) joursRepos = jours;'), isTrue,
          reason: '★ une date postérieure à la course doit être REFUSÉE');
    });

    test('A16-T3 — la priorité 3 (liste `performances`) utilise `heureDt` '
        'sans `.abs()`', () {
      final int i = code.indexOf('final perfsRaw = pm[');
      expect(i, greaterThan(0));
      final String bloc = code.substring(i, i + 2000);
      expect(bloc.contains('heureDt.difference(plusRecente).inDays'), isTrue,
          reason: '★ même correction que la priorité 2');
      expect(bloc.contains('DateTime.now().difference(plusRecente)'), isFalse);
    });

    test('A16-T4 — `_joursReposDepuisHistorique` accepte une date de '
        'référence', () {
      final int i = code.indexOf('static int? _joursReposDepuisHistorique(');
      expect(i, greaterThan(0));
      final String bloc = code.substring(i, i + 1400);
      expect(bloc.contains('DateTime? dateReference'), isTrue,
          reason: '★ la référence doit être paramétrable');
      expect(bloc.contains('final ref = dateReference ?? DateTime.now();'),
          isTrue,
          reason: '★ défaut historique conservé quand la référence est omise');
      expect(bloc.contains('.inDays.abs()'), isFalse);
      expect(bloc.contains('if (jours < 0 || jours > 2000) return null;'),
          isTrue,
          reason: '★ une date postérieure (jours < 0) est refusée');
    });

    test('A16-T5 — l\'appelant transmet `heureDt` comme référence', () {
      final String appel =
          '_joursReposDepuisHistorique(histo,\n                dateReference: heureDt)';
      expect(code.contains('dateReference: heureDt'), isTrue,
          reason: '★ la date de course est effectivement transmise : $appel');
    });
  });

  group('A16 — occurrence transversale : aucune autre `.abs()` de repos', () {
    test('A16-T6 — aucun autre fichier de `lib/` n\'utilise `inDays.abs()`',
        () {
      final List<String> fautifs = <String>[];
      for (final FileSystemEntity e in Directory('lib').listSync(recursive: true)) {
        if (e is! File) continue;
        if (!e.path.endsWith('.dart')) continue;
        final String contenu = e.readAsStringSync();
        for (final String l in contenu.split('\n')) {
          final String code =
              l.contains('//') ? l.substring(0, l.indexOf('//')) : l;
          if (code.contains('inDays.abs()')) fautifs.add(e.path);
        }
      }
      expect(fautifs, isEmpty,
          reason: '★ la famille de défaut A16 est unique au fichier corrigé');
    });
  });
}
