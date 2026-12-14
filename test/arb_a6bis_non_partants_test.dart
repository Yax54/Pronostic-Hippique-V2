// ═══════════════════════════════════════════════════════════════════════════
//  ARB-A6 bis — LES QUATRE USAGES SONT DISTINGUÉS, ET RIEN N'EST MODIFIÉ
//
//  Deux exigences, testées séparément :
//    1. la bascule désactivée conserve EXACTEMENT le comportement historique ;
//    2. la typologie demandée par la consigne est explicite et non ambiguë.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/non_partants_perimetre.dart';

void main() {
  group('A6bis-1 — la bascule est DÉSACTIVÉE et ne modifie rien', () {
    test('kArbA6bisActif vaut false', () {
      expect(kArbA6bisActif, isFalse,
          reason: 'l\'intégration est PROSPECTIVE : les effectifs historiques '
              'ne sont pas touchés');
    });

    test('bascule désactivée : le non-partant COMPTE encore, comme avant', () {
      // C'est le comportement historique, y compris son défaut. Une bascule
      // éteinte qui changerait les dénominateurs serait un mensonge.
      for (final UsageObservation u in UsageObservation.values) {
        expect(
            compteDansDenominateurApprentissage(estNonPartant: true, usage: u),
            isTrue,
            reason: 'désactivé ⇒ comportement historique conservé pour $u');
      }
    });

    test('bascule ACTIVÉE par paramètre : les usages se séparent', () {
      // On peut tester l'activation sans changer la constante globale.
      expect(
          compteDansDenominateurApprentissage(
              estNonPartant: true,
              usage: UsageObservation.statistiqueSportive,
              actif: true),
          isFalse);
      expect(
          compteDansDenominateurApprentissage(
              estNonPartant: true,
              usage: UsageObservation.verdictPronostic,
              actif: true),
          isFalse);
      expect(
          compteDansDenominateurApprentissage(
              estNonPartant: true,
              usage: UsageObservation.remboursement,
              actif: true),
          isTrue,
          reason: 'un remboursement a bien eu lieu : c\'est une information');
      expect(
          compteDansDenominateurApprentissage(
              estNonPartant: true,
              usage: UsageObservation.resultatFinancier,
              actif: true),
          isTrue);
    });

    test('un PARTANT reste une observation, quel que soit l\'usage', () {
      for (final UsageObservation u in UsageObservation.values) {
        expect(
            compteDansDenominateurApprentissage(
                estNonPartant: false, usage: u, actif: true),
            isTrue);
      }
    });
  });

  group('A6bis-2 — un non-partant n\'est JAMAIS un échec prédictif', () {
    test('estEchecPredictif rend false pour un non-partant', () {
      expect(estEchecPredictif(estNonPartant: true), isFalse,
          reason: 'la consigne l\'interdit explicitement : un favori '
              'non-partant ne devient pas un échec de l\'IA');
    });

    test('estEchecPredictif rend true pour un partant', () {
      expect(estEchecPredictif(estNonPartant: false), isTrue);
    });
  });

  group('A6bis-3 — le remboursement est neutre, pas une perte', () {
    test('effet financier nul quelle que soit la mise', () {
      expect(effetFinancierNonPartant(mise: 1.0), 0.0);
      expect(effetFinancierNonPartant(mise: 100.0), 0.0);
      expect(effetFinancierNonPartant(mise: 0.0), 0.0);
      // ⚠️ Rendre −mise compterait une perte qui n'a pas eu lieu.
      expect(effetFinancierNonPartant(mise: 5.0), isNot(-5.0));
    });
  });

  group('A6bis-4 — la typologie des quatre usages est complète', () {
    test('chaque usage a un libellé non vide et distinct', () {
      final Set<String> libelles = <String>{};
      for (final UsageObservation u in UsageObservation.values) {
        final String l = libelleUsage(u);
        expect(l.isNotEmpty, isTrue);
        libelles.add(l);
      }
      expect(libelles.length, UsageObservation.values.length,
          reason: 'deux usages ne doivent pas porter le même libellé : '
              'c\'est précisément la confusion que la consigne interdit');
    });

    test('exactement deux usages acceptent le non-partant', () {
      int acceptes = 0;
      for (final UsageObservation u in UsageObservation.values) {
        if (nonPartantEstObservationValide(u)) acceptes++;
      }
      expect(acceptes, 2,
          reason: 'remboursement et résultat financier — ni les statistiques '
              'sportives, ni les verdicts de pronostic');
    });
  });
}
