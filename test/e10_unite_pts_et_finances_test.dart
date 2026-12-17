// ═══════════════════════════════════════════════════════════════════════════
//  É10 — LES DEUX DERNIÈRES CONTRE-ÉPREUVES DU §5
//    §2.2  l'unité `pts` dans le RENDU de Best Bet (texte réellement affiché) ;
//    §2.3  la conservation de `reduce(MAX)`-supprimé et des TEXTES FINANCIERS
//          protégés dans Mes Paris.
//
//  ⚠️ Le correctif `pts` existe déjà (commit d835395) : ce fichier ne le
//     réécrit pas, il le VÉRIFIE. Aucun mécanisme financier n'est touché.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/services/presentation_probabilites_ia.dart'
    show formaterScorePoints, kUniteScoreIa, kUnitePourcentage;

/// Compte les occurrences d'un motif dans un source, commentaires retirés.
int _compteHorsCommentaires(String src, String motif) {
  final StringBuffer net = StringBuffer();
  for (final String ligne in src.split('\n')) {
    final int i = ligne.indexOf('//');
    net.writeln(i >= 0 ? ligne.substring(0, i) : ligne);
  }
  return motif.allMatches(net.toString()).length;
}

void main() {
  // ═════════════════════════════════════════════════════════════════════════
  group('T — §2.2 : le score de Best Bet est affiché AVEC son unité `pts`', () {
    test('T.1 `kUniteScoreIa` vaut bien `pts`, distinct de `%`', () {
      expect(kUniteScoreIa, 'pts');
      expect(kUnitePourcentage, '%');
      expect(kUniteScoreIa, isNot(kUnitePourcentage),
          reason: 'un score ne doit jamais pouvoir être lu comme un pourcentage');
    });

    test('T.2 `formaterScorePoints` refuse une valeur hors [0, 100]', () {
      // ★ L'invariant qui protège l'affichage : pas d'invention de valeur.
      expect(formaterScorePoints(0.0), isNotNull);
      expect(formaterScorePoints(100.0), isNotNull);
      expect(formaterScorePoints(-1.0), isNull,
          reason: 'hors bornes ⇒ refus, l\'écran affichera « — »');
      expect(formaterScorePoints(101.0), isNull);
      expect(formaterScorePoints(double.nan), isNull);
      expect(formaterScorePoints(double.infinity), isNull);
    });

    test('T.3 le RENDU de la métrique « Score » porte le suffixe `pts`', () {
      final String src =
          File('lib/screens/best_bet_screen.dart').readAsStringSync();

      // La ligne de métrique passe par le helper, jamais par le score nu.
      expect(_compteHorsCommentaires(src, "_metric('Score', _scorePoints(score)"),
          greaterThan(0),
          reason: 'la métrique Score doit passer par `_scorePoints`');

      // ★ L'ANCIEN AFFICHAGE NU EST ABSENT — c'était l'anomalie §9.
      expect(
          _compteHorsCommentaires(src, "_metric('Score', '\${score.round()}'"),
          0,
          reason: 'le score NU (arrondi sans unité) ne doit plus être affiché : '
              'il serait lu comme un pourcentage');

      // Le helper compose réellement `'$v $kUniteScoreIa'`.
      expect(src.contains(r"'$v $kUniteScoreIa'"), isTrue,
          reason: 'le suffixe d\'unité est ajouté par le helper');
      expect(src.contains("return v == null ? '—' :"), isTrue,
          reason: 'une valeur refusée affiche « — », jamais un nombre');
    });

    test('T.4 l\'unité vient de la SOURCE UNIQUE, pas d\'un littéral local', () {
      final String src =
          File('lib/screens/best_bet_screen.dart').readAsStringSync();
      expect(src.contains("import '../services/presentation_probabilites_ia.dart"),
          isTrue,
          reason: 'les unités sont importées de la source unique');
      expect(src.contains('kUniteScoreIa'), isTrue);
      // Aucun littéral 'pts' codé en dur dans l'écran.
      expect(_compteHorsCommentaires(src, "'pts'"), 0,
          reason: 'aucun duplicata du littéral : une seule source d\'unité');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  group('U — §2.3 : protections financières de Mes Paris', () {
    late String src;
    setUpAll(() {
      src = File('lib/screens/mes_paris_screen.dart').readAsStringSync();
    });

    test('U.1 aucun `reduce(MAX)` ne subsiste dans le code (hors commentaire)',
        () {
      // ★ B-4.5 a SUPPRIMÉ la sélection du plus gros dividende. Une
      //   réintroduction silencieuse réécrirait un gain faux.
      expect(_compteHorsCommentaires(src, 'reduce((a, b) => a.dividende'),
          0,
          reason: 'le reduce(MAX) sur le dividende ne doit JAMAIS revenir');
      expect(
          _compteHorsCommentaires(src, '.reduce((a, b) => a.dividende > b.dividende'),
          0,
          reason: 'aucune sélection de montant maximale ne doit être rétablie');
    });

    test('U.2 la résolution passe par le moteur B-3, pas par un firstWhere',
        () {
      expect(_compteHorsCommentaires(src, 'branchement_verdict_course'),
          greaterThan(0),
          reason: 'le verdict officiel vient de la couture B-4.5');
      // ⚠️ Le dépouillement des commentaires est NÉCESSAIRE : la doc de B-4.5
      //    nomme explicitement `enregistrerDividendePmu` et `_syncStatsTypesIA`
      //    pour dire qu'ils ne sont PLUS appelés. Un `src.contains` brut
      //    échouait donc sur un simple commentaire — c'est MON test qui était
      //    fautif, pas le code (même classe de faux positif que R-6.7).
      expect(_compteHorsCommentaires(src, 'enregistrerDividendePmu('), 0,
          reason: 'aucun dividende n\'est propagé depuis cet écran');
      expect(_compteHorsCommentaires(src, '_syncStatsTypesIA('), 0,
          reason: 'aucune resynchronisation de l\'apprentissage depuis ici');
    });

    test('U.3 les TEXTES FINANCIERS protégés sont intacts', () {
      // Les libellés financiers validés (B1-T12, Gagnant+Placé, VerdictGain).
      for (final String texte in <String>[
        'Gain gagné',
        'Mise',
        'Rapport',
      ]) {
        expect(src.contains(texte), isTrue,
            reason: 'le texte financier protégé « $texte » doit rester présent');
      }
    });

    test('U.4 « Gain gagné » n\'est jamais calculé par un maximum local', () {
      // Le libellé existe, mais aucune expression `reduce(MAX)` ne doit se
      // trouver dans son voisinage de calcul.
      final int pos = src.indexOf('Gain gagné');
      expect(pos, greaterThan(0));
      final String voisinage = src.substring(
          pos > 400 ? pos - 400 : 0, pos + 400 > src.length ? src.length : pos + 400);
      expect(_compteHorsCommentaires(voisinage, '.reduce('), 0,
          reason: 'aucun reduce local autour de « Gain gagné »');
    });
  });
}
