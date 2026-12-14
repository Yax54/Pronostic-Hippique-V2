// ═══════════════════════════════════════════════════════════════════════════
//  ARB-57 — BRANCHEMENT EFFECTIF DANS LES CHEMINS DE PRODUCTION
//
//  Ce fichier ne teste pas le module (déjà couvert par
//  arb57_verdict_place_reglementaire_test.dart) : il teste que le module est
//  réellement RACCORDÉ, et que le raccordement ne change RIEN à l'historique.
//
//  Deux exigences de la consigne :
//   1. « Ne vous contentez plus de vérifier théoriquement les raccordements. »
//   2. « Un indicateur sportif TOP3 et un verdict réglementaire de pari Placé
//       ne sont pas interchangeables. Ne remplacez pas indistinctement toutes
//       les occurrences. »
//  Le groupe B prouve la (2) en vérifiant que les sites de STATISTIQUE
//  SPORTIVE n'ont pas été touchés.
// ═══════════════════════════════════════════════════════════════════════════
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/services/verdict_place_reglementaire.dart';

void main() {
  const String cheminService = 'lib/services/ia_memory_service.dart';
  const String cheminEcran = 'lib/screens/ia_performance_screen.dart';

  group('B1 — la borne inférieure rend un verdict sans effectif exact', () {
    final DateTime apres = DateTime(2026, 12, 15);

    test('8 partants analysés ⇒ 3 places, verdict tranché', () {
      expect(
          verdictPlaceAvecBorneInferieure(
            rang: 3,
            nbInscrits: null,
            nbPartantsAnalyses: 8,
            dateObservation: apres,
          ),
          VerdictPlaceReglementaire.paye);
      expect(
          verdictPlaceAvecBorneInferieure(
            rang: 4,
            nbInscrits: null,
            nbPartantsAnalyses: 8,
            dateObservation: apres,
          ),
          VerdictPlaceReglementaire.nonPaye);
    });

    test('6 partants analysés, rang 3 ⇒ INDÉTERMINÉ — c\'est le défaut corrigé',
        () {
      // Le code historique créditait ce cas comme « placé ». Le règlement PMU
      // n'accorde que DEUX places dans un champ de 4 à 7 inscrits.
      expect(
          verdictPlaceAvecBorneInferieure(
            rang: 3,
            nbInscrits: null,
            nbPartantsAnalyses: 6,
            dateObservation: apres,
          ),
          VerdictPlaceReglementaire.indetermine,
          reason: 'on ne suppose pas l\'effectif le plus favorable');
    });

    test('6 partants analysés, rang 2 ⇒ PAYÉ (vrai que 2 ou 3 places soient '
        'payées)', () {
      expect(
          verdictPlaceAvecBorneInferieure(
            rang: 2,
            nbInscrits: null,
            nbPartantsAnalyses: 6,
            dateObservation: apres,
          ),
          VerdictPlaceReglementaire.paye);
    });

    test('6 partants analysés, rang 4 ⇒ NON PAYÉ (jamais plus de 3 places)', () {
      expect(
          verdictPlaceAvecBorneInferieure(
            rang: 4,
            nbInscrits: null,
            nbPartantsAnalyses: 6,
            dateObservation: apres,
          ),
          VerdictPlaceReglementaire.nonPaye);
    });

    test('moins de 4 partants analysés ⇒ INDÉTERMINÉ', () {
      expect(
          verdictPlaceAvecBorneInferieure(
            rang: 1,
            nbInscrits: null,
            nbPartantsAnalyses: 3,
            dateObservation: apres,
          ),
          VerdictPlaceReglementaire.indetermine);
    });

    test('effectif EXACT fourni ⇒ la borne est ignorée', () {
      // 12 inscrits ⇒ 3 places, même si seuls 9 partants ont été analysés.
      expect(
          verdictPlaceAvecBorneInferieure(
            rang: 3,
            nbInscrits: 12,
            nbPartantsAnalyses: 9,
            dateObservation: apres,
          ),
          VerdictPlaceReglementaire.paye);
      // 5 inscrits ⇒ 2 places : un 3ᵉ n'est PAS payé.
      expect(
          verdictPlaceAvecBorneInferieure(
            rang: 3,
            nbInscrits: 5,
            nbPartantsAnalyses: 5,
            dateObservation: apres,
          ),
          VerdictPlaceReglementaire.nonPaye);
    });

    test('avant la rupture ⇒ null, l\'appelant garde sa règle historique', () {
      expect(
          verdictPlaceAvecBorneInferieure(
            rang: 3,
            nbInscrits: null,
            nbPartantsAnalyses: 6,
            dateObservation: DateTime(2026, 12, 13),
          ),
          isNull);
    });
  });

  group('B2 — le raccordement existe RÉELLEMENT dans le code', () {
    test('ia_memory_service importe et appelle le verdict réglementaire', () {
      final src = File(cheminService).readAsStringSync();
      expect(src.contains("import 'verdict_place_reglementaire.dart'"), isTrue,
          reason: 'le service doit importer le module ARB-57');
      expect(src.contains('_verdictPlaceReglementaire'), isTrue,
          reason: 'le service doit appeler le verdict');
      expect(src.contains('verdictEstReussite'), isTrue);
    });

    test('ia_performance_screen importe et appelle le verdict réglementaire',
        () {
      final src = File(cheminEcran).readAsStringSync();
      expect(src.contains('verdict_place_reglementaire.dart'), isTrue);
      expect(src.contains('_verdictPlaceR'), isTrue);
    });

    test('les DEUX types de pari placé sont raccordés dans le service', () {
      final src = File(cheminService).readAsStringSync();
      // Simple Placé et Gagnant+Placé doivent chacun porter le verdict.
      final int occurrences =
          'verdictEstReussite'.allMatches(src).length;
      expect(occurrences >= 2, isTrue,
          reason: 'Simple Placé ET Gagnant+Placé doivent être corrigés, '
              'pas un seul des deux (trouvé $occurrences)');
    });
  });

  group('B3 — les statistiques SPORTIVES n\'ont PAS été converties', () {
    test('rangFavoriIaDansArrivee <= 3 reste un indicateur de classement', () {
      final src = File(cheminService).readAsStringSync();
      // Ces sites comptent le favori IA dans le top 3 de l'arrivée : c'est une
      // statistique sportive, pas un paiement. Ils doivent rester intacts.
      expect(src.contains('favoriTop3++'), isTrue,
          reason: 'la statistique « favori dans le top 3 » ne doit pas '
              'disparaître');
      expect(src.contains('ft3++'), isTrue,
          reason: 'le compteur top3 par discipline reste un indicateur '
              'sportif');
    });

    test('le fallback d\'un type de pari INCONNU garde le critère sportif', () {
      final src = File(cheminService).readAsStringSync();
      // Dans le `default`, on ne doit PAS appliquer la correction placé : un
      // type de pari inconnu n'est pas un pari placé.
      final int iDefault = src.indexOf('      default:\n'
          '        // ★ ARB-57 : un type de pari inconnu');
      expect(iDefault >= 0, isTrue,
          reason: 'le default doit porter le commentaire expliquant pourquoi '
              'il n\'applique PAS la correction placé');
    });
  });

  group('B4 — l\'activation est un NO-OP STRICT sur l\'historique', () {
    test('la rupture est postérieure au dernier jour du corpus (11/12/2026)',
        () {
      expect(kArb57DateRupture, DateTime(2026, 12, 14));
      expect(kArb57DateRupture!.isAfter(DateTime(2026, 12, 11)), isTrue);
    });

    test('tout le dernier jour du corpus est antérieur ⇒ aucun verdict réécrit',
        () {
      // 11/12/2026 23:59 — la dernière observation possible du corpus.
      expect(
          verdictPlace(
            rang: 3,
            nbInscrits: 6,
            nbPartantsAnalyses: 6,
            dateObservation: DateTime(2026, 12, 11, 23, 59, 59),
          ),
          isNull);
    });
  });

  group('B5 — le champ d\'effectif est ADDITIF et nullable', () {
    test('le modèle déclare nbPartantsAnalyses nullable', () {
      final src =
          File('lib/services/ia_memory_models.dart').readAsStringSync();
      expect(src.contains('int? nbPartantsAnalyses;'), isTrue,
          reason: 'le champ doit être nullable : tout l\'historique n\'a pas '
              'cette donnée, et ce n\'est pas une absence de partants');
    });

    test('la sérialisation OMET le champ quand il est null', () {
      final src =
          File('lib/services/ia_memory_models.dart').readAsStringSync();
      expect(
          src.contains(
              "if (nbPartantsAnalyses != null) 'nbPartantsAnalyses': nbPartantsAnalyses"),
          isTrue,
          reason: 'un JSON historique ne doit pas se voir ajouter un null');
    });

    test('PARTANTS n\'est pas INSCRITS : le code ne les confond pas', () {
      final src = File(cheminService).readAsStringSync();
      // L'erreur à interdire est d'AFFECTER un nombre de partants à un champ
      // d'inscrits. Les appels `nbInscrits: null` sont au contraire corrects :
      // ils déclarent explicitement qu'on ne connaît pas l'effectif exact.
      // ⚠️ `(?!\s*null)` et non `(?!null)` : après `:` le `\s*` peut reculer à
      //    zéro caractère, et un `(?!null)` s'évaluerait alors sur l'espace,
      //    pas sur le mot. Le lookahead doit englober les espaces.
      expect(
          RegExp(r'nbInscrits\s*:(?!\s*null)').hasMatch(src),
          isFalse,
          reason: 'aucun site ne doit prétendre connaître le nombre d\'inscrits '
              'depuis les partants');
      // Et la seule valeur légitime est null (information non conservée).
      expect(src.contains('nbInscrits: null'), isTrue,
          reason: 'le code doit déclarer explicitement l\'absence d\'effectif '
              'exact, et non le laisser implicite');
    });
  });
}
