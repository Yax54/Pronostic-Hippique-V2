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
import 'package:pronostic_hippique/services/non_partants_perimetre.dart';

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

    test('effectif insuffisant ⇒ INDÉTERMINÉ, jamais un échec', () {
      // ★ Rectification du 14/12/2026 : il n'y a plus de « avant la rupture ».
      //   Le cas qui reste — et qui compte — est celui où l'effectif manque :
      //   rang 3 avec 6 partants analysés (< 8) ne permet pas de savoir si
      //   2 ou 3 places sont payées. Le verdict est INDÉTERMINÉ : ni réussite,
      //   ni échec, et exclu des dénominateurs d'apprentissage.
      expect(
          verdictPlaceAvecBorneInferieure(
            rang: 3,
            nbInscrits: null,
            nbPartantsAnalyses: 6,
            dateObservation: DateTime(2026, 12, 13),
          ),
          VerdictPlaceReglementaire.indetermine);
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
      //
      // ★ RÉ-ANCRAGE V6 (16/12/2026) — CE QUI A CHANGÉ, ET RIEN D'AUTRE.
      //   Ce test exigeait la chaîne `favoriTop3++`. Elle n'existait que dans
      //   `_apprendreReglesBase`, l'heuristique de repli SUPPRIMÉE au chantier
      //   V6 (clôture BLOC 1 : V6 est l'unique estimateur). L'exiger revenait
      //   à réclamer la réintroduction d'un mécanisme retiré sur décision
      //   validée. L'OBJECTIF du test — « les sites de statistique sportive
      //   n'ont pas été convertis en verdict réglementaire » — n'est pas
      //   changé : il est désormais mesuré là où la statistique VIVANTE se
      //   trouve, sur les QUATRE compteurs `ft3` du service.
      //
      //   1) le compteur existe toujours (contrôle inchangé) ;
      expect(src.contains('ft3++'), isTrue,
          reason: 'le compteur top3 par discipline reste un indicateur '
              'sportif');
      expect('ft3++'.allMatches(src).length >= 4, isTrue,
          reason: 'les 4 sites de comptage top3 (IaStats, stats par type de '
              'pari, _TypePariStats, _DiscStats) doivent subsister — trouvé '
              '${'ft3++'.allMatches(src).length}');
      //   2) NOUVEAU VERROU, PLUS EXIGEANT QUE L'ANCIEN : chaque site qui
      //      incrémente `ft3` sur `rang <= 3` est bien un compteur SPORTIF et
      //      non un paiement — `verdictEstReussite` ne doit apparaître nulle
      //      part dans son voisinage (le verdict placé ne vit qu'aux DEUX
      //      sites de type de pari, mesurés en B2).
      final List<String> lignes = src.split('\n');
      final RegExp regleRang3 = RegExp(r'rang\s*(!= null &&\s*)?<=\s*3');
      int sitesSportifsContamines = 0;
      int sitesSportifsVerifies = 0;
      for (int i = 0; i < lignes.length; i++) {
        final String l = lignes[i];
        if (!l.contains('ft3++')) continue;
        sitesSportifsVerifies++;
        final int debut = i - 6 < 0 ? 0 : i - 6;
        final int fin = i + 6 >= lignes.length ? lignes.length - 1 : i + 6;
        for (int j = debut; j <= fin; j++) {
          if (lignes[j].contains('verdictEstReussite') ||
              lignes[j].contains('_verdictPlaceReglementaire')) {
            sitesSportifsContamines++;
            break;
          }
        }
      }
      expect(sitesSportifsVerifies, greaterThanOrEqualTo(4),
          reason: 'CONTRÔLE DE SENSIBILITÉ : la boucle doit rencontrer les '
              'quatre compteurs, sinon elle ne prouve rien');
      expect(sitesSportifsContamines, 0,
          reason: 'ARB-57 : un compteur top3 sportif ne doit JAMAIS être '
              'converti en verdict de paiement placé — le raccordement '
              'réglementaire est circonscrit aux types de pari');
      //   3) et le critère lui-même reste un critère de CLASSEMENT : il porte
      //      bien sur `rang <= 3` (donc `rangFavoriIaDansArrivee`), jamais
      //      sur un gain. On exige au moins un site qui teste encore `rang <= 3`.
      expect(lignes.any((String l) => regleRang3.hasMatch(l)), isTrue,
          reason: 'le critère « favori dans les 3 premiers » doit rester un '
              'test de RANG (rang <= 3), pas un test de gain');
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

  group('B4 — la correction s\'applique dès le PREMIER pronostic', () {
    test('aucune date de rupture ne subsiste dans le module de verdict', () {
      // ★ Rectification du 14/12/2026 : `kArb57DateRupture` est SUPPRIMÉE.
      //   L'installation repart neuve : aucun historique n'est à préserver, et
      //   une date de bascule n'aurait d'autre effet que de RETARDER la règle
      //   corrigée. On ne la remplace pas par une autre date.
      final src = _sansCommentaires(
        File('lib/services/verdict_place_reglementaire.dart').readAsStringSync(),
      );
      expect(src.contains('kArb57DateRupture'), isFalse,
          reason: 'plus aucune date de rupture dans le module');
      expect(src.contains('dateRupture'), isFalse,
          reason: 'plus aucun paramètre de bascule simulable');
    });

    test('un 3ᵉ sur 6 inscrits est NON PAYÉ, quel que soit le jour', () {
      // 11/12/2026 23:59 — une date ancienne n'exempte plus du verdict.
      expect(
          verdictPlace(
            rang: 3,
            nbInscrits: 6,
            nbPartantsAnalyses: 6,
            dateObservation: DateTime(2026, 12, 11, 23, 59, 59),
          ),
          VerdictPlaceReglementaire.nonPaye);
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
      // ⚠️ FORMULATION CORRIGÉE (2ᵉ fois).
      //
      // La version précédente interdisait TOUTE affectation non nulle
      // (`nbInscrits\s*:(?!\s*null)`). Elle est devenue fausse dès que le
      // véritables effectif réglementaire a été trouvé : `nbInscrits` EST
      // désormais légitimement renseigné, depuis `nombreDeclaresPartants` du
      // programme PMU. C'est justement ce que la consigne demandait.
      //
      // L'interdiction réelle, elle, n'a pas changé et ne changera pas :
      // `nbInscrits` ne doit JAMAIS être dérivé du nombre de partants
      // analysés, qui est une borne INFÉRIEURE (un non-partant est déclaré
      // sans être partant, et un seul suffit à faire passer 7 → 8 déclarés,
      // donc 2 → 3 places payées).
      expect(
          RegExp(r'nbInscrits\s*:\s*[^,;\n]*\bpartants\b').hasMatch(src),
          isFalse,
          reason: 'nbInscrits doit venir de nombreDeclaresPartants, jamais du '
              'nombre de partants analysés (borne inférieure)');
      expect(
          RegExp(r'nbInscrits\s*:\s*[^,;\n]*\.length\b').hasMatch(src),
          isFalse,
          reason: 'nbInscrits ne doit pas être déduit d\'une longueur de '
              'collection de partants');
      // Le repli doit exister, et porter un nom qui dit ce qu'il est.
      expect(src.contains('nbPartantsAnalyses:'), isTrue,
          reason: 'la borne inférieure doit rester disponible comme repli');
    });

    test('le site de rejeu (5680-5740) propage l\'effectif réglementaire', () {
      final src = File(cheminService).readAsStringSync();
      // Le rejeu reconstruit `IaPronostic` champ par champ : tout champ omis
      // est PERDU. `nbInscrits` doit donc y figurer explicitement, sinon un
      // pronostic rejoué retombe sur la borne inférieure — voire sur `null`,
      // ce qui rendrait le verdict placé indéterminé pour une course dont
      // l'effectif était pourtant connu.
      final int iRejeu = src.indexOf('nbPartantsAnalyses: pOld.nbPartantsAnalyses,');
      expect(iRejeu >= 0, isTrue, reason: 'le site de rejeu doit exister');
      // La fenêtre est prise AVANT : `nbInscrits` est inséré juste au-dessus
      // de la ligne de la borne inférieure, dans le même littéral d'objet.
      final int debut = (iRejeu - 400).clamp(0, src.length);
      final String fenetre = src.substring(debut, iRejeu);
      expect(fenetre.contains('nbInscrits: pOld.nbInscrits'), isTrue,
          reason: 'le rejeu doit propager nbInscrits, sinon l\'effectif '
              'réglementaire est perdu à chaque rejeu');
    });

    test('TOUT littéral IaPronostic du service propage un effectif', () {
      final src = File(cheminService).readAsStringSync();

      // DÉFAUT RÉEL corrigé ici : la première intégration n'avait traité que
      // les sites atteints lors de l'enregistrement d'un résultat. Trois sites
      // de CRÉATION (création unitaire, recalcul, recréation depuis le
      // programme) construisaient encore un `IaPronostic` SANS effectif : les
      // pronostics issus de ces chemins retombaient sur la borne inférieure
      // ou sur `null` pour TOUJOURS, l'effectif exact étant disponible mais
      // jamais consigné.
      //
      // Le contrôle est STRUCTUREL et non nominatif : on découpe le source sur
      // chaque `IaPronostic(` et on exige que le littéral suivant contienne
      // une affectation d'effectif avant sa fermeture `);`.
      final RegExp marqueur = RegExp(r'IaPronostic\(');
      int nbSites = 0;
      final List<String> manquants = <String>[];
      for (final Match m in marqueur.allMatches(src)) {
        final int debut = m.start;
        // Écarter la DÉFINITION du constructeur et les commentaires.
        final int finLigne = src.indexOf('\n', debut);
        final String finDeLigneSrc =
            finLigne < 0 ? src.substring(debut) : src.substring(debut, finLigne);
        if (!finDeLigneSrc.trimRight().endsWith('(')) continue; // définition
        if (finDeLigneSrc.trimLeft().startsWith('//')) continue;

        final int fin = src.indexOf(');', debut);
        if (fin < 0) continue;
        final String corps = src.substring(debut, fin);
        // Un corps sans `courseKey: ` n'est pas un littéral de construction.
        if (!corps.contains('courseKey:')) continue;
        // La définition du constructeur paramétré n'a pas de `courseKey:`.
        nbSites++;
        if (!corps.contains('nbInscrits:') &&
            !corps.contains('nbInscrits :')) {
          manquants.add('$debut: ${corps.split('\n').first.trim()}');
        }
      }

      expect(nbSites >= 7, isTrue,
          reason: 'le contrôle doit couvrir les sites de construction '
              '($nbSites trouvés)');
      expect(manquants, isEmpty,
          reason: 'ces littéraux IaPronostic ne consignent AUCUN effectif : '
              '${manquants.join(' | ')}');
    });
  });

  group('B6 — la transition est bornée par l\'activation RÉELLE, pas par la '
      'constante compilée', () {
    test('les clés de transition ont été SUPPRIMÉES (plus aucune migration)', () {
      // ★ Rectification du 14/12/2026 — LES MÉCANISMES DE MIGRATION ONT ÉTÉ
      //   RETIRÉS. `ia_activation_methodo_v1` et `ia_version_methodo_v1`
      //   n'existaient que pour borner une requalification d'historique : sans
      //   historique importé, ils n'ont plus d'objet et ne sont plus ni lus ni
      //   écrits. Ce test vérifie leur ABSENCE, pour qu'une régression ne les
      //   réintroduise pas silencieusement.
      //   ⚠️ Contrôle sur le CODE, pas sur les commentaires : les noms sont
      //      cités dans le commentaire de rectification du service.
      final src = File(cheminService).readAsStringSync();
      final code = _sansCommentaires(src);
      expect(code.contains('ia_activation_methodo_v1'), isFalse,
          reason: 'la clé d\'activation méthodologique est supprimée');
      expect(code.contains('ia_version_methodo_v1'), isFalse,
          reason: 'la clé de version méthodologique est supprimée');
    });

    test('aucune borne d\'activation ne subsiste dans le service', () {
      // ★ Contrôle sur le CODE : le commentaire de rectification du service
      //   cite nommément les symboles retirés, il ne doit pas faire échouer la
      //   garde. On inspecte donc le service PRIVÉ de ses commentaires `//`.
      final code = _sansCommentaires(File(cheminService).readAsStringSync());
      expect(code.contains('observationAnterieureaActivation'), isFalse,
          reason: 'plus aucune borne temporelle sur la requalification');
      expect(code.contains('_activationMethodologique'), isFalse,
          reason: 'plus aucun champ d\'activation en RAM');
      expect(code.contains('_versionMethodologique'), isFalse,
          reason: 'plus aucune version méthodologique en RAM');
      // La FONCTIONNALITÉ de versionnement reste : elle est estampillée sur
      // chaque pronostic et lue par le Laboratoire.
      expect(code.contains('kVersionFormuleCriteres'), isTrue,
          reason: 'la traçabilité fonctionnelle de version est conservée');
    });

    test('le repli de Δ3 est la CIBLE (0,33), jamais zéro', () {
      final src = File(cheminService).readAsStringSync();
      // DÉFAUT MESURÉ corrigé : `nbBonReussite / nbTotal` valait 0 quand aucune
      // course n'était éligible, et `poidsReussite += lr * (0 - 0.33)` fait
      // alors exactement ce que produirait un échec total. Les abstentions
      // étaient donc réintroduites par la ligne censée les exclure.
      //
      // ⚠️ Le contrôle doit porter sur le CODE, pas sur les commentaires : la
      //   ligne fautive est citée dans le commentaire de correction
      //   (`// DÉFAUT MESURÉ : j'avais écrit un repli ...`) et un simple
      //   `contains` se piégerait lui-même.
      final List<String> lignesCode = src
          .split('\n')
          .where((l) => !l.trimLeft().startsWith('//'))
          .toList();
      final String code = lignesCode.join('\n');
      expect(code.contains('nbBonReussite / nbTotal'), isFalse,
          reason: 'le repli à zéro n\'est PAS neutre : il vaut -0,0033 de poids');
      expect(code.contains('const double kCiblePoids = 0.33;'), isTrue,
          reason: 'le repli neutre doit être la cible elle-même');
      expect(code.contains('? nbBonReussite / nbEligiblesReussite'),
          isTrue,
          reason: 'quand des courses SONT éligibles, le dénominateur est le '
              'nombre d\'éligibles, pas le total');
    });
  });

  group('B7 — ARB-A6 bis est RÉELLEMENT raccordé (plus un module décoratif)',
      () {
    const String cheminA6bis = 'lib/services/non_partants_perimetre.dart';

    test('le module a au moins UN consommateur de production', () {
      // DÉFAUT MESURÉ avant cette intervention : `non_partants_perimetre.dart`
      // n'était importé par AUCUN fichier de `lib/` hors de lui-même. Un module
      // développé, testé, jamais appelé ne corrige rien.
      final src = File(cheminService).readAsStringSync();
      expect(src.contains("import 'non_partants_perimetre.dart'"), isTrue,
          reason: 'le service doit importer le module');
      expect(src.contains('nonPartantEstObservationValide'), isTrue,
          reason: 'le service doit APPELER la garde, pas seulement l\'importer');
      expect(src.contains('UsageObservation.verdictPronostic'), isTrue,
          reason: 'l\'usage doit être nommé explicitement');
    });

    test('l\'écran de performance consomme aussi la garde', () {
      final src = File(cheminEcran).readAsStringSync();
      expect(src.contains('non_partants_perimetre.dart'), isTrue);
      expect(src.contains('_estNonPartantR'), isTrue,
          reason: 'l\'écran doit appliquer la garde non-partant');
    });

    test('la correction est ACTIVE et c\'est ce qui rend le raccordement utile',
        () {
      final src = _sansCommentaires(File(cheminA6bis).readAsStringSync());
      expect(src.contains('const bool kArbA6bisActif = true;'), isTrue,
          reason: 'la correction est active DEPUIS que le statut officiel est '
              'réellement écrit : avant le raccordement, l\'activer n\'aurait '
              'rien produit');
      // La constante reste le point de vérité unique consulté par la garde.
      final svc = _sansCommentaires(File(cheminService).readAsStringSync());
      final int i = svc.indexOf('bool estNonPartantDuPronostic');
      expect(i > 0, isTrue);
      final String corps = svc.substring(i, i + 300);
      expect(corps.contains('if (!kArbA6bisActif) return false;'), isTrue,
          reason: 'la garde consulte toujours la constante : elle n\'est pas '
              'court-circuitée par une valeur en dur');
      expect(corps.contains('estStatutNonPartant'), isTrue,
          reason: 'la lecture du libellé passe par la source unique');
    });

    test('un non-partant n\'est jamais un échec prédictif', () {
      // ⚠️ MON PREMIER JET ÉTAIT FAUX : j'avais écrit que la fonction devait
      //   rendre `false` pour un PARTANT aussi. Le comportement correct est
      //   `estEchecPredictif(estNonPartant: false) == true` : un partant PEUT
      //   porter un échec prédictif, seul le non-partant en est exclu. La
      //   fonction compare, elle ne neutralise pas : `false == estNonPartant`.
      //   Attendu déjà figé par `arb_a6bis_non_partants_test.dart` A6bis-2.
      expect(estEchecPredictif(estNonPartant: true), isFalse,
          reason: 'un non-partant n\'a pas couru : ce n\'est pas un échec');
      expect(estEchecPredictif(estNonPartant: false), isTrue,
          reason: 'un partant reste exposé à l\'échec prédictif');
    });

    test('le statut officiel est transporté jusqu\'au rapport d\'écran', () {
      final modele =
          File('lib/services/ia_memory_models.dart').readAsStringSync();
      expect(modele.contains('String? statutFavoriOfficiel;'), isTrue);
      final svc = File(cheminService).readAsStringSync();
      expect(svc.contains('statutFavoriOfficiel: p.statutFavoriOfficiel'),
          isTrue,
          reason: 'sans transport, l\'écran ne pourrait pas évaluer la garde');
    });
  });
}

/// Retire les commentaires `//` d'un source Dart, pour que les gardes
/// structurelles portent sur le CODE et non sur les commentaires explicatifs.
String _sansCommentaires(String src) => src
    .split('\n')
    .map((l) {
      final i = l.indexOf('//');
      return i >= 0 ? l.substring(0, i) : l;
    })
    .join('\n');
