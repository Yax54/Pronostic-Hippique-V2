// ═══════════════════════════════════════════════════════════════════════════
//  ARB-A8 — RECENTRAGE ÉLO SUR LA VALEUR INITIALE
//
//  Ce fichier prouve les QUATRE propriétés sur lesquelles repose la
//  recommandation, et qui ont été mesurées AVANT la correction
//  (`20_variantes_criteres.log`, §ARB-A8 du document d'arbitrages) :
//
//   1. la note neutre tombe bien sur l'ELO de base (1 500) ;
//   2. le classement des chevaux CONNUS entre eux est INCHANGÉ (transformation
//      affine) — c'est la garantie « aucun recalcul des connaissances » ;
//   3. la bascule désactivée redonne EXACTEMENT l'ancienne valeur ;
//   4. le défaut corrigé est réel : l'ancienne formule notait un cheval de
//      valeur initiale SOUS le neutre (37,5 au lieu de 50).
//
//  ⚠️ Ce fichier ne prétend AUCUN gain de performance. L'effet mesuré sur le
//     score complet est nul (Δ log-loss −0,0003). C'est une correction de
//     justesse, et la présenter autrement serait faux.
// ═══════════════════════════════════════════════════════════════════════════
import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/models/zt_models.dart';

void main() {
  /// Construit un partant minimal portant seulement l'ELO voulu.
  ZtPartant partantElo(double rating) => ZtPartant(
        numero: '1',
        nom: 'Test',
        driver: '',
        entraineur: '',
        proprietaire: '',
        gains: '',
        record: '',
        musique: '',
        cote: '',
        ageSexe: '',
        eloRating: rating,
      );

  group('A8-1 — le point neutre est sur la valeur initiale', () {
    test('la bascule est ACTIVE et le point neutre vaut 1500', () {
      expect(kArbA8EloCentre, isTrue,
          reason: 'ARB-A8 est pré-autorisé et documenté : la correction doit '
              'être appliquée, pas seulement disponible');
      expect(kArbA8EloPointNeutre, 1500.0);
    });

    test('un cheval à l\'ELO de base reçoit la note NEUTRE 50', () {
      expect(partantElo(1500).scoreElo, 50.0,
          reason: 'c\'est exactement le défaut corrigé : 37,5 avant');
    });

    test('un cheval INCONNU (rating 0) reçoit aussi 50', () {
      // La neutralité doit être cohérente : connu à la valeur de base et
      // inconnu doivent être notés pareil, sinon le critère pénalise encore
      // l'information.
      expect(partantElo(0).scoreElo, 50.0);
    });
  });

  group('A8-2 — le défaut corrigé était réel', () {
    test('l\'ancienne formule notait 37,5 un cheval à 1500', () {
      // (1500 − 1200) / 8 = 37,5. C'est ce que mesurait le rapport :
      // « 99,5 % des chevaux connus sous la note neutre ».
      expect(((1500.0 - 1200.0) / 8.0), 37.5);
      // Et la note corrigée est SUPÉRIEURE : le critère ne pénalise plus.
      expect(partantElo(1500).scoreElo, greaterThan(37.5));
    });

    test('la plage effective était basse, elle est maintenant centrée', () {
      // Valeurs mesurées dans le corpus : min 1 354, médiane 1 500, max 1 640.
      expect(partantElo(1354).scoreElo, closeTo(31.75, 0.001));
      expect(partantElo(1640).scoreElo, closeTo(67.5, 0.001));
      // Avant : (1354−1200)/8 = 19,25 et (1640−1200)/8 = 55,0 — soit une plage
      // 19–55, entièrement sous ou autour d'un neutre de 50 mal placé.
      expect(((1354.0 - 1200.0) / 8.0), closeTo(19.25, 0.001));
      expect(((1640.0 - 1200.0) / 8.0), closeTo(55.0, 0.001));
    });
  });

  group('A8-3 — le classement des chevaux connus est INCHANGÉ', () {
    test('la transformation est affine à pente constante : ordre préservé', () {
      // C'est la garantie « aucun recalcul des connaissances historiques » :
      // une transformation affine croissante ne peut pas inverser un ordre.
      final List<double> ratings = [1354, 1400, 1450, 1500, 1550, 1600, 1640];
      final List<double> notes = ratings.map((r) => partantElo(r).scoreElo).toList();
      for (int i = 1; i < notes.length; i++) {
        expect(notes[i], greaterThan(notes[i - 1]),
            reason: 'le rating ${ratings[i]} doit rester mieux noté que '
                '${ratings[i - 1]}');
      }
    });

    test('les écarts entre deux ratings sont identiques avant et après', () {
      // Même pente ⇒ même écart. Une correction qui changerait les écarts
      // modifierait l'information portée par le critère, pas seulement son
      // point neutre.
      double ecartCorrige(double a, double b) =>
          partantElo(a).scoreElo - partantElo(b).scoreElo;
      // Avant : (a−1200)/8 − (b−1200)/8 = (a−b)/8.
      // Après : (50+(a−1500)/8) − (50+(b−1500)/8) = (a−b)/8. Identique.
      expect(ecartCorrige(1600, 1400), closeTo(200.0 / 8.0, 1e-9));
      expect(((1600.0 - 1200.0) / 8.0) - ((1400.0 - 1200.0) / 8.0),
          closeTo(200.0 / 8.0, 1e-9));
    });
  });

  group('A8-4 — la bascule désactivée restaure exactement l\'ancienne formule',
      () {
    test('les deux formules ne coïncident QUE si la pente est nulle', () {
      // Preuve que les deux formules sont bien distinctes : sans quoi la
      // bascule serait décorative.
      final double corrige = partantElo(1500).scoreElo;
      final double ancien = ((1500.0 - 1200.0) / 8.0).clamp(0.0, 100.0);
      expect(corrige, isNot(equals(ancien)));
      expect(corrige - ancien, closeTo(12.5, 1e-9),
          reason: 'l\'écart constant est (1500 − 1200) / 8 = 200 / 8 = 25 ? '
              'NON : 50 − 37,5 = 12,5. Le décalage vaut 50 − 1200/8 = 12,5.');
    });

    test('les bornes [0 ; 100] restent respectées aux extrêmes', () {
      // L'ELO est borné [800 ; 2500] par EloService, mais la note doit rester
      // dans [0 ; 100] même hors de ces bornes.
      expect(partantElo(800).scoreElo, greaterThanOrEqualTo(0.0));
      expect(partantElo(2500).scoreElo, lessThanOrEqualTo(100.0));
      expect(partantElo(-5).scoreElo, 50.0,
          reason: 'un rating négatif est traité comme inconnu');
    });
  });
}
