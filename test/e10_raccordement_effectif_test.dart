// ═══════════════════════════════════════════════════════════════════════════
//  É10 — RACCORDEMENT EFFECTIF DES CONSOMMATEURS (consigne §2)
//
//  « Raccordement effectif » ne veut pas dire « l'import est présent » : cela
//  veut dire que le composant d'affichage commun est ATTEINT depuis chacun des
//  emplacements réels de l'application.
//
//  Ce fichier mesure donc la CHAÎNE, maillon par maillon, et refuse les
//  déclarations creuses :
//
//    P.1 → P.4  les 8 emplacements recensés instancient bien un porteur
//               (`LigneDoubleCompacte` ou `BlocDoublePronostic`) ;
//    P.5        les DEUX porteurs rendent `LigneReussitePariIaDepuisCourse`
//               dans leur arbre de widgets (pas seulement dans un import) ;
//    P.6        le calendrier IA rend `LigneReussitePariIaDepuisCapture` ;
//    P.7 → P.9  les 3 consommateurs autonomes (Mes Paris, Paris Detail,
//               Best Bet) : chacun rend le composant.
//
//  ⚠️ Aucun fichier de production n'est modifié. Ce fichier est une GARDE :
//     il échoue si un raccordement est retiré.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Les 8 emplacements réels, avec le porteur qu'ils instancient.
/// Recensé par `grep -rn "LigneDoubleCompacte(\|BlocDoublePronostic(" lib/`.
const Map<String, String> kEmplacements = <String, String>{
  'lib/screens/best_bet_screen.dart': 'LigneDoubleCompacte',
  'lib/screens/conseils_screen.dart': 'LigneDoubleCompacte',
  'lib/screens/course_detail_screen.dart': 'BlocDoublePronostic',
  'lib/screens/programme_screen.dart': 'LigneDoubleCompacte',
  'lib/screens/races_screen.dart': 'LigneDoubleCompacte',
  'lib/screens/home_screen.dart': 'LigneDoubleCompacte',
  'lib/widgets/bet_bottom_sheet.dart': 'LigneDoubleCompacte',
  // Le 8ᵉ site distinct : `best_bet_screen.dart` porte DEUX instances.
};

/// Les 3 consommateurs autonomes.
const Map<String, String> kAutonomes = <String, String>{
  'lib/screens/mes_paris_screen.dart': 'LigneReussitePariIaDepuisCourse',
  'lib/screens/paris_detail_screen.dart': 'LigneReussitePariIaDepuisCourse',
  'lib/widgets/ia/ia_calendrier_tab.dart': 'LigneReussitePariIaDepuisCapture',
};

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
  group('P — LES 8 EMPLACEMENTS INSTANCIENT UN PORTEUR', () {
    test('P.1 il y a exactement HUIT instanciations de porteur dans lib/', () {
      final List<String> trouves = <String>[];
      for (final File e in Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((File f) => f.path.endsWith('.dart'))) {
        final String src = e.readAsStringSync();
        final int n = _compteHorsCommentaires(
            src, 'LigneDoubleCompacte(') +
            _compteHorsCommentaires(src, 'BlocDoublePronostic(');
        // Les fichiers de DÉFINITION contiennent le constructeur, pas un usage.
        final String p = e.path.replaceAll('\\', '/');
        if (p.endsWith('widgets/ia/ligne_double_compacte.dart') ||
            p.endsWith('widgets/ia/bloc_double_pronostic.dart')) {
          continue;
        }
        if (n > 0) {
          for (int i = 0; i < n; i++) {
            trouves.add('$p#$i');
          }
        }
      }
      expect(trouves.length, 8,
          reason: 'les 8 emplacements recensés doivent être les seuls '
              'instanciateurs. Trouvés : $trouves');
    });

    test('P.2 chacun des 7 fichiers recensés porte au moins une instance', () {
      for (final MapEntry<String, String> e in kEmplacements.entries) {
        final File f = File(e.key);
        expect(f.existsSync(), isTrue, reason: 'fichier introuvable : ${e.key}');
        final int n = _compteHorsCommentaires(
            f.readAsStringSync(), '${e.value}(');
        expect(n, greaterThan(0),
            reason: '${e.key} doit instancier ${e.value}');
      }
    });

    test('P.3 best_bet_screen porte BIEN DEUX instances (8ᵉ emplacement)',
        () {
      final File f = File('lib/screens/best_bet_screen.dart');
      final int n =
          _compteHorsCommentaires(f.readAsStringSync(), 'LigneDoubleCompacte(');
      expect(n, 2,
          reason: 'best_bet_screen porte deux instances (l.2700 et l.3067) : '
              'c\'est le 8ᵉ emplacement distinct');
    });

    test('P.4 aucun emplacement n\'instancie un composant CONCURRENT', () {
      // ★ §3 : « Ne pas créer de composant concurrent ». Un emplacement ne
      //   doit pas rendre sa propre ligne de réussite : il passe par le
      //   composant commun.
      for (final String chemin in <String>[
        ...kEmplacements.keys,
        ...kAutonomes.keys,
      ]) {
        final String src = File(chemin).readAsStringSync();
        expect(_compteHorsCommentaires(src, 'reussiteCompleteDuPari('), 0,
            reason: '$chemin ne doit PAS recalculer la réussite : '
                'le composant commun s\'en charge');
        expect(
            _compteHorsCommentaires(src, 'probabilitesParCheval('), 0,
            reason: '$chemin ne doit PAS recalculer les probabilités par cheval');
      }
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  group('Q — LES PORTEURS RENDENT EFFECTIVEMENT LE COMPOSANT COMMUN', () {
    test('Q.1 LigneDoubleCompacte rend LigneReussitePariIaDepuisCourse', () {
      final String src =
          File('lib/widgets/ia/ligne_double_compacte.dart').readAsStringSync();
      expect(_compteHorsCommentaires(src, 'LigneReussitePariIaDepuisCourse('),
          greaterThan(0),
          reason: 'le porteur doit RENDRE le composant, pas seulement '
              'l\'importer');
      expect(src.contains("import 'ligne_reussite_pari_ia.dart'"), isTrue,
          reason: 'l\'import du composant commun est nécessaire');
    });

    test('Q.2 BlocDoublePronostic passe le composant par `sousLigneInitiale`',
        () {
      final String src =
          File('lib/widgets/ia/bloc_double_pronostic.dart').readAsStringSync();
      expect(_compteHorsCommentaires(src, 'LigneReussitePariIaDepuisCourse('),
          greaterThan(0));
      expect(_compteHorsCommentaires(src, 'sousLigneInitiale:'), greaterThan(0),
          reason: 'le bloc transmet le composant par le slot additif');
    });

    test('Q.3 DoublePronosticView DÉCLARE le slot `sousLigneInitiale`', () {
      final String src =
          File('lib/widgets/ia/double_pronostic_view.dart').readAsStringSync();
      expect(src.contains('sousLigneInitiale'), isTrue,
          reason: 'le slot additif doit exister dans la vue');
    });

    test('Q.4 la ligne est rendue SOUS la ligne 1, jamais sous la ligne 2', () {
      final String src =
          File('lib/widgets/ia/ligne_double_compacte.dart').readAsStringSync();
      final int posReussite = src.indexOf('LigneReussitePariIaDepuisCourse(');
      //   ⚠️ On repère la ligne 2 par son INTITULÉ : `_LigneCompacte(` apparaît
      //   d'abord comme déclaration de classe plus haut dans le fichier, ce qui
      //   faussait la mesure (c'était un défaut de MON test, pas du code).
      final int posLigne2 = src.indexOf("intitule: 'IA+PMU'");
      expect(posReussite, greaterThan(0));
      expect(posLigne2, greaterThan(0));
      expect(posReussite, lessThan(posLigne2),
          reason: '§9 : la ligne de réussite est placée AVANT la ligne IA+PMU, '
              'donc une seule fois pour tout le ticket');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  group('R — LES 3 CONSOMMATEURS AUTONOMES RENDENT LE COMPOSANT', () {
    test('R.1 Mes Paris rend le composant, avec la sélection du TICKET', () {
      final String src =
          File('lib/screens/mes_paris_screen.dart').readAsStringSync();
      expect(_compteHorsCommentaires(src, 'LigneReussitePariIaDepuisCourse('),
          greaterThan(0));
      expect(src.contains('numerosSelection'), isTrue,
          reason: 'la sélection du ticket doit être transmise');
      expect(src.contains('numerosJoues'), isTrue,
          reason: 'la sélection vient des numéros RÉELLEMENT joués');
    });

    test('R.2 Paris Detail rend le composant, avec la sélection du TICKET', () {
      final String src =
          File('lib/screens/paris_detail_screen.dart').readAsStringSync();
      expect(_compteHorsCommentaires(src, 'LigneReussitePariIaDepuisCourse('),
          greaterThan(0));
      expect(src.contains('tc.numerosJoues'), isTrue,
          reason: 'la sélection transmise est celle du ticket');
    });

    test('R.3 le calendrier IA rend la variante « fiche persistée »', () {
      final String src =
          File('lib/widgets/ia/ia_calendrier_tab.dart').readAsStringSync();
      expect(_compteHorsCommentaires(src, 'LigneReussitePariIaDepuisCapture('),
          greaterThan(0),
          reason: 'le calendrier consomme des `IaPronostic` persistés : il '
              'emploie la variante qui lit `captureProbabilites`');
      expect(src.contains('p.captureProbabilites'), isTrue,
          reason: 'la capture est transmise depuis la fiche persistée');
    });

    test('R.4 le calendrier IA ne recrée pas un composant concurrent', () {
      final String src =
          File('lib/widgets/ia/ia_calendrier_tab.dart').readAsStringSync();
      expect(_compteHorsCommentaires(src, 'PanneauProbabilitesIa('), 0,
          reason: 'il doit passer par l\'enveloppe commune, pas instancier '
              'le panneau directement');
      expect(src.contains("import 'ligne_reussite_pari_ia.dart'"), isTrue);
    });
  });
}
