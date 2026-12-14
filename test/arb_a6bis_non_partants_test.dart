// ═══════════════════════════════════════════════════════════════════════════
//  ARB-A6 bis — LES QUATRE USAGES SONT DISTINGUÉS, ET LA CORRECTION EST ACTIVE
//
//  Deux exigences, testées séparément :
//    1. la typologie demandée par la consigne est explicite et non ambiguë ;
//    2. la correction est ACTIVE, et le comportement d'avant l'activation reste
//       rejouable EN PARAMÈTRE pour que la différence soit démontrable.
//
//  ⚠️ L'activation n'a été faite qu'APRÈS le raccordement effectif du champ
//     `statutFavoriOfficiel` : un test de raccordement structurel (A6bis-5)
//     vérifie que l'ordre a bien été respecté, sinon l'activation serait une
//     déclaration sans effet.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/non_partants_perimetre.dart';

/// Retire les commentaires `//` d'un source Dart, pour que les gardes
/// structurelles portent sur le CODE et non sur les commentaires explicatifs.
String _sansCommentaires(String src) => src
    .split('\n')
    .map((String l) {
      final int i = l.indexOf('//');
      return i >= 0 ? l.substring(0, i) : l;
    })
    .join('\n');

void main() {
  group('A6bis-1 — la correction est ACTIVÉE', () {
    test('kArbA6bisActif vaut true', () {
      expect(kArbA6bisActif, isTrue,
          reason: 'la correction est active APRÈS raccordement effectif : '
              'l\'information officielle est désormais réellement écrite');
    });

    test('activée : le non-partant ne compte plus comme observation', () {
      expect(
          compteDansDenominateurApprentissage(
              estNonPartant: true,
              usage: UsageObservation.statistiqueSportive),
          isFalse);
      expect(
          compteDansDenominateurApprentissage(
              estNonPartant: true, usage: UsageObservation.verdictPronostic),
          isFalse,
          reason: 'c\'est l\'usage qui gouverne le dénominateur de '
              'l\'apprentissage : un non-partant n\'y entre pas');
      expect(
          compteDansDenominateurApprentissage(
              estNonPartant: true, usage: UsageObservation.remboursement),
          isTrue,
          reason: 'un remboursement a bien eu lieu : c\'est une information');
      expect(
          compteDansDenominateurApprentissage(
              estNonPartant: true, usage: UsageObservation.resultatFinancier),
          isTrue);
    });

    test('le comportement d\'AVANT reste rejouable en paramètre', () {
      // Ce n'est pas une bascule de production : aucun appelant ne le passe.
      // C'est ce qui permet de démontrer l'écart sans réintroduire un chemin
      // concurrent dans le moteur.
      for (final UsageObservation u in UsageObservation.values) {
        expect(
            compteDansDenominateurApprentissage(
                estNonPartant: true, usage: u, actif: false),
            isTrue,
            reason: 'avant l\'activation, le non-partant comptait pour $u');
      }
    });

    test('un PARTANT reste une observation, quel que soit l\'usage', () {
      for (final UsageObservation u in UsageObservation.values) {
        expect(
            compteDansDenominateurApprentissage(
                estNonPartant: false, usage: u),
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

    test('la lecture du libellé est UNIQUE et ne devine rien', () {
      // Source unique partagée par le service et par l'écran.
      expect(estStatutNonPartant('NON_PARTANT'), isTrue);
      expect(estStatutNonPartant('nonpartant'), isTrue);
      expect(estStatutNonPartant(' RETRAIT '), isTrue);
      // Un cheval qui a couru reste un partant, même disqualifié.
      expect(estStatutNonPartant('DISQUALIFIE'), isFalse,
          reason: 'un disqualifié a couru : son pari n\'est pas remboursé du '
              'seul fait de la disqualification');
      expect(estStatutNonPartant('ARRETE'), isFalse);
      expect(estStatutNonPartant('PARTANT'), isFalse);
      // Information inconnue : rien n'est prouvé.
      expect(estStatutNonPartant(null), isFalse);
      expect(estStatutNonPartant(''), isFalse);
      expect(estStatutNonPartant('   '), isFalse);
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

  // ───────────────────────────────────────────────────────────────────────
  //  A6bis-5 — LE RACCORDEMENT EST RÉEL : L'INFORMATION EST ÉCRITE.
  //
  //  Activer une garde sans alimenter sa donnée d'entrée produirait une
  //  correction sans effet observable. Ces contrôles portent sur le CODE de
  //  production (commentaires retirés) et vérifient que :
  //    · le champ est ALIMENTÉ à l'enregistrement, et non seulement transporté ;
  //    · la lecture est faite POUR LE CHEVAL DU PRONOSTIC, dans les statuts de
  //      CETTE course ;
  //    · une information inconnue reste inconnue (aucun défaut inventé) ;
  //    · les quatre voies d'enregistrement transmettent l'effectif authentique.
  // ───────────────────────────────────────────────────────────────────────
  group('A6bis-5 — le raccordement est EFFECTIF', () {
    const String cheminService = 'lib/services/ia_memory_service.dart';

    test('le statut du favori est ÉCRIT à l\'enregistrement du résultat', () {
      final String code =
          _sansCommentaires(File(cheminService).readAsStringSync());
      expect(
          code.contains('statutFavoriOfficiel:') &&
              code.contains('statutOfficielDuCheval(courseKey, p.favoriIA)'),
          isTrue,
          reason: 'sans écriture, la garde activée ne verrait JAMAIS de '
              'non-partant : l\'activation serait une déclaration creuse');
    });

    test('la lecture cible le cheval du pronostic dans CETTE course', () {
      final String code =
          _sansCommentaires(File(cheminService).readAsStringSync());
      expect(code.contains('entreePourCourseKey(courseKey)'), isTrue,
          reason: 'les statuts doivent venir de l\'identité de la course, '
              'jamais d\'une table partagée');
      expect(code.contains('repo.estCharge'), isTrue,
          reason: 'un dépôt non chargé rend l\'information INCONNUE');
    });

    test('une information inconnue reste inconnue', () {
      final String code =
          _sansCommentaires(File(cheminService).readAsStringSync());
      // Aucun statut n'est INVENTÉ par défaut.
      expect(code.contains("'PARTANT'"), isFalse,
          reason: 'écrire « PARTANT » par défaut inventerait une information '
              'officielle : une absence de statut ne prouve rien');
      // Le champ garde sa valeur antérieure quand la source est muette.
      expect(code.contains('?? p.statutFavoriOfficiel'), isTrue,
          reason: 'information inconnue ⇒ on ne remplace pas par du vide');
    });

    test('les quatre voies transmettent l\'effectif authentique', () {
      final String svc =
          _sansCommentaires(File(cheminService).readAsStringSync());
      // Deux voies dans ia_memory_service.
      expect(RegExp(r'effectifInscritOfficiel\(').allMatches(svc).length >= 2,
          isTrue,
          reason: 'voies L0 et arrivée directe');
      final String dr = _sansCommentaires(
          File('lib/services/data_refresh_service.dart').readAsStringSync());
      expect(dr.contains('effectifInscritOfficiel'), isTrue,
          reason: 'data_refresh_service doit transmettre l\'effectif');
      final String al = _sansCommentaires(
          File('lib/services/alert_service.dart').readAsStringSync());
      expect(al.contains('effectifInscritOfficiel'), isTrue,
          reason: 'alert_service doit transmettre l\'effectif');
    });

    test('l\'effectif n\'est jamais déduit de la longueur de l\'arrivée', () {
      final String code =
          _sansCommentaires(File(cheminService).readAsStringSync());
      expect(code.contains('etat.arriveeReelle?.length'), isFalse);
      // L'effectif passe par une source officielle nommée.
      expect(code.contains('nbInscritsConnus'), isTrue,
          reason: 'l\'effectif est lu, pas calculé');
    });
  });
}
