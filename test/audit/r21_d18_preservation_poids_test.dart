// ══════════════════════════════════════════════════════════════════════════
// R21 §3 (D18) — PROTECTION DES POIDS CONTRE L'ÉCRASEMENT APRÈS CORRUPTION.
//
// DÉFAUTS DÉMONTRÉS (mesurés sur le code AVANT correction) :
//
//   (1) « ILLISIBLE ». `IaMemoryService._load()` lit `ia_poids_v3`. Si le blob
//       n'est pas du JSON exploitable, `_poids` conserve la table PAR DÉFAUT.
//       Rien n'était réécrit pendant `_load()` — c'était exact. MAIS le
//       `_save()` SUIVANT écrivait `_poids.toJson()` sur `ia_poids_v3` sans
//       condition : le blob corrompu, seul témoin des poids réellement appris,
//       était DÉFINITIVEMENT détruit et remplacé par des valeurs d'usine.
//
//   (2) « PARTIEL ». Si le blob est du JSON VALIDE mais contient des champs
//       corrompus, `fromJson` est TOLÉRANT (BL1-A23) : le champ fautif est
//       écarté SEUL, les 18 autres valeurs apprises sont conservées. Ce cas
//       n'entrait dans AUCUNE branche de préservation : le `_save()` suivant
//       perdait le champ corrompu, seule trace exploitable pour le
//       reconstituer. Perte partielle, silencieuse, irréversible.
//
//   (3) « SECOND INCIDENT ». `ia_poids_fautif_v1` n'a aucun autre écrivain.
//       Sans contrôle, un second incident écrasait le témoin du premier —
//       c'est-à-dire la preuve la plus ancienne, donc la plus précieuse.
//
// CORRECTION VÉRIFIÉE ICI :
//   le texte fautif est recopié TEL QUEL dans `ia_poids_fautif_v1` AVANT que
//   `ia_poids_v3` ne soit écrasé, et un témoin déjà présent n'est jamais
//   remplacé. La copie n'est jamais relue par l'IA.
//
// CE QUE CE FICHIER PROUVE :
//   ✔ VRAI code de production (`IaMemoryService`), SharedPreferences simulé.
//   ✔ Conservation OCTET POUR OCTET du blob fautif.
//   ✔ Aucune modification des poids ni d'un seuil.
//   ✘ Ce n'est PAS une preuve Android : aucun appareil, aucun Worker.
//
// PÉRIMÈTRE : aucune formule, aucun poids, aucun seuil n'est touché. Le test
// ne fait qu'observer la persistance.
//
// ÉTATS COUVERTS (exigés par le recadrage §3) :
//   première installation · données valides · données absentes ·
//   données partielles · données corrompues · second incident ·
//   restauration puis interruption (préservation idempotente).
// ══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/preservation_donnees.dart';

const String _clePoids = 'ia_poids_v3';
const String _cleSeuils = 'ia_seuils_v1';
const String _cleFautif = 'ia_poids_fautif_v1';

/// Blob tronqué : du JSON qui commence correctement mais s'arrête net.
const String _blobTronque = '{"forme":0.5,"gains":0.1,"record":0.9';

/// Blob d'un type inattendu : un tableau au lieu d'un objet.
const String _blobMauvaisType = '[1,2,3]';

/// Blob d'un type inattendu : une chaîne JSON au lieu d'un objet.
const String _blobChaine = '"poids"';

/// Blob VALIDE syntaxiquement mais PARTIELLEMENT corrompu (cas 2) :
///   • `forme`, `gains`, `record` : valeurs réellement apprises, valides ;
///   • `cote`  : TEXTE  → écarté par `fromJson`, tracé ;
///   • `constance` : NÉGATIF → écarté par `fromJson`, tracé ;
///   • `victoires` : `Double.infinity` n'est pas représentable en JSON,
///     on utilise donc une valeur non finie sous forme de très grand
///     exposant, qui reste un `num` fini : le cas « non fini » n'est pas
///     testable via JSON, on ne le simule pas.
/// Les 15 autres clés sont ABSENTES → repli documenté, non tracé.
const String _blobPartiel = '{"forme":0.2415,"gains":0.1271,"record":0.0903,'
    '"cote":"0.0812","constance":-0.05,"calibrationScore":61.5,'
    '"nbMisesAJour":37}';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final ia = IaMemoryService.instance;

  Future<SharedPreferences> prefs() => SharedPreferences.getInstance();

  /// Déclencheur PUBLIC RÉEL de `_save()`, sans effet de bord métier :
  /// `mettreAJourStatsTypes([])` recalcule des stats vides puis `await _save()`.
  /// C'est le déclencheur déjà utilisé par `d18_recharger_poids_mesure_test.dart`.
  Future<void> declencherSave() =>
      ia.mettreAJourStatsTypes(<Map<String, dynamic>>[]);

  /// ★ R21 tour 20 — LECTURE DU JOURNAL, PAR LE DÉCODEUR DE PRODUCTION.
  ///
  /// La clé `ia_poids_fautif_v1` ne contient PAS une chaîne brute : la
  /// production y écrit un JOURNAL ADDITIF (`encoderPreservation`), une entrée
  /// par incident distinct. Chaque entrée porte le texte ORIGINAL dans son
  /// champ `texte`, à l'identique.
  ///
  /// Les assertions d'origine comparaient la valeur stockée à la chaîne
  /// attendue : elles décrivaient donc la FORME DE STOCKAGE, jamais la
  /// garantie. La garantie (« octet pour octet ») est que le texte soit
  /// restitué exactement — c'est ce qui est vérifié ci-dessous, via le même
  /// décodeur que la production.
  Future<List<EntreePreservation>> journalPreservation() async {
    final String? brut = (await prefs()).getString(_cleFautif);
    if (brut == null) return <EntreePreservation>[];
    final List<EntreePreservation>? entrees =
        decoderPreservation(brut, _clePoids);
    expect(entrees, isNotNull,
        reason: 'le journal de préservation doit être décodable par la '
            'production elle-même');
    return entrees!;
  }

  /// Remise à zéro de l'état mémoire du singleton avant chaque cas, sans
  /// toucher au disque simulé, par le mécanisme public de rechargement.
  Future<void> reinitialiserMemoire() => ia.recharger();

  group('R21 §3 (D18) — préservation du blob de poids illisible', () {
    test(
        'D18-1 · JSON tronqué : le texte fautif est conservé OCTET POUR '
        'OCTET avant d\'être écrasé', () async {
      SharedPreferences.setMockInitialValues({_clePoids: _blobTronque});
      await reinitialiserMemoire();

      // 1. Le défaut est bien celui décrit : le blob n'a pas pu être lu.
      expect(ia.anomaliesRestaurationPoids, isNotEmpty,
          reason: 'un blob tronqué doit être signalé');
      expect(ia.poidsFautifPreserve, isTrue,
          reason: 'le texte fautif doit être mémorisé pour préservation');

      // 2. Avant tout _save, la clé de préservation ne contient rien : on
      //    n'écrit pas pendant _load (comportement d'origine conservé).
      expect((await prefs()).getString(_cleFautif), isNull);

      // 3. Un _save() survient (cycle d'apprentissage, changement d'état…).
      await declencherSave();

      // 4. Le blob fautif a été PRÉSERVÉ, à l'identique.
      final List<EntreePreservation> journal = await journalPreservation();
      expect(journal, hasLength(1),
          reason: 'le témoin des poids appris ne doit jamais être détruit');
      expect(journal.single.texte, _blobTronque,
          reason: 'la préservation doit être OCTET POUR OCTET, sans '
              'reconstruction ni normalisation');
      expect(journal.single.texte.length, _blobTronque.length);
      // Le texte restitué est bien l'ORIGINAL, pas une réécriture.
      expect(journal.single.empreinte,
          EntreePreservation.empreinteDe(_blobTronque),
          reason: 'l\'empreinte du texte conservé doit être celle de '
              'l\'original, octet pour octet');

      // 5. Et il n'est PLUS en mémoire : la préservation n'a lieu qu'une fois.
      expect(ia.poidsFautifPreserve, isFalse);
    });

    test('D18-2 · blob d\'un type inattendu (tableau) : même préservation',
        () async {
      SharedPreferences.setMockInitialValues({_clePoids: _blobMauvaisType});
      await reinitialiserMemoire();

      expect(ia.anomaliesRestaurationPoids, isNotEmpty);
      expect(ia.poidsFautifPreserve, isTrue);

      await declencherSave();

      expect((await journalPreservation()).single.texte, _blobMauvaisType,
          reason: 'la branche « mauvais type » doit aussi préserver');
    });

    test('D18-3 · blob d\'un type inattendu (chaîne JSON) : préservé aussi',
        () async {
      SharedPreferences.setMockInitialValues({_clePoids: _blobChaine});
      await reinitialiserMemoire();

      expect(ia.poidsFautifPreserve, isTrue);
      await declencherSave();
      expect((await journalPreservation()).single.texte, _blobChaine);
    });

    test(
        'D18-4 · DONNÉES PARTIELLES : blob valide à champs corrompus — '
        'le texte original est préservé et les valeurs saines conservées',
        () async {
      SharedPreferences.setMockInitialValues({_clePoids: _blobPartiel});
      await reinitialiserMemoire();

      // a) `fromJson` est tolérant : les champs corrompus sont ÉCARTÉS SEULS.
      expect(ia.anomaliesRestaurationPoids, isNotEmpty,
          reason: 'les deux champs fautifs (cote texte, constance négative) '
              'doivent être tracés');

      // b) Les TROIS valeurs valides sont réellement reprises, sans arrondi.
      expect(ia.poids.forme, 0.2415,
          reason: 'une valeur valide doit survivre à un champ corrompu');
      expect(ia.poids.gains, 0.1271);
      expect(ia.poids.record, 0.0903);

      // c) Et le blob ORIGINAL est mémorisé pour préservation.
      expect(ia.poidsFautifPreserve, isTrue,
          reason: 'un blob partiellement corrompu doit être préservé : il '
              'contient encore des valeurs apprises exploitables');

      await declencherSave();

      // d) Le témoin est le TEXTE ORIGINAL, pas la réécriture de `_poids`.
      final String conserve = (await journalPreservation()).single.texte;
      expect(conserve, _blobPartiel,
          reason: 'la préservation doit conserver le témoin d\'origine, avec '
              'ses champs fautifs, et non la version déjà nettoyée');

      // e) Preuve positive que le témoin est bien l'ORIGINAL : il contient
      //    encore les DEUX valeurs corrompues, telles quelles. Un témoin
      //    reconstruit depuis `_poids` les aurait remplacées par les replis
      //    (0.08 et 0.09) et ne contiendrait plus ni texte ni négatif.
      expect(conserve, contains('"cote":"0.0812"'),
          reason: 'le champ corrompu doit subsister dans le témoin : c\'est '
              'la seule valeur exploitable pour reconstituer l\'original');
      expect(conserve, contains('"constance":-0.05'));

      // f) Et `ia_poids_v3` a bien été réécrit, lui, SANS ces valeurs.
      final poidsCourants = (await prefs()).getString(_clePoids)!;
      expect(poidsCourants, isNot(contains('"0.0812"')),
          reason: 'le blob actif ne doit plus contenir le texte fautif');
      expect(poidsCourants, isNot(contains('-0.05')),
          reason: 'le blob actif ne doit plus contenir la valeur négative');
    });

    test(
        'D18-5 · SECOND INCIDENT : le témoin déjà conservé n\'est jamais '
        'écrasé par un incident plus récent', () async {
      // 1er incident.
      SharedPreferences.setMockInitialValues({_clePoids: _blobTronque});
      await reinitialiserMemoire();
      await declencherSave();
      expect((await journalPreservation()).single.texte, _blobTronque);

      // 2e incident, sur un disque qui contient déjà le témoin du 1er.
      final p = await prefs();
      await p.setString(_clePoids, _blobMauvaisType);
      await ia.recharger(); // relit le nouveau blob corrompu
      expect(ia.poidsFautifPreserve, isTrue);

      await declencherSave();

      // ⚠️ R21 tour 20 — CE QUI EST CONSERVÉ ICI EST LE FAIT QUE LE TITRE
      //    ÉNONCE : l'entrée déjà conservée n'est JAMAIS écrasée.
      //    La production applique en plus un AJOUT pour chaque incident
      //    distinct (règle « premier témoin conservé » retirée : elle jetait
      //    des données postérieures à un apprentissage). Vérifier ici que le
      //    second témoin REMPLACE le premier serait faux ; vérifier qu'il ne
      //    le remplace PAS est exactement la garantie.
      final List<EntreePreservation> apres = await journalPreservation();
      expect(apres, isNotEmpty);
      expect(apres[0].texte, _blobTronque,
          reason: 'le PREMIER témoin — le plus ancien, donc le plus difficile '
              'à reconstituer — doit rester intact, en position 0');
      expect(apres[0].texte, isNot(_blobMauvaisType),
          reason: 'un incident plus récent ne doit jamais SUBSTITUER le '
              'témoin existant');
      // Et l'incident plus récent n'est pas perdu pour autant : ajout seul.
      expect(apres.map((EntreePreservation e) => e.texte),
          contains(_blobMauvaisType),
          reason: 'aucune donnée n\'est jetée : le second incident est AJOUTÉ');
    });

    test(
        'D18-6 · un seul écrasement : une seconde sauvegarde ne réécrit pas '
        'le témoin avec les valeurs d\'usine', () async {
      SharedPreferences.setMockInitialValues({_clePoids: _blobTronque});
      await reinitialiserMemoire();

      await declencherSave();
      expect((await journalPreservation()).single.texte, _blobTronque);

      // Deuxième sauvegarde : le témoin ne doit PAS être remplacé par le
      // contenu d'usine qui vient d'être écrit sur ia_poids_v3.
      await declencherSave();
      final List<EntreePreservation> journal = await journalPreservation();
      expect(journal, hasLength(1),
          reason: 'une seconde sauvegarde ne doit produire AUCUNE entrée '
              'supplémentaire : rien de neuf à préserver');
      expect(journal.single.texte, _blobTronque,
          reason: 'le témoin doit rester le blob d\'ORIGINE, pas la table '
              'par défaut écrite entre-temps');

      // Et ia_poids_v3 contient bien, lui, un JSON valide (table par défaut).
      final poidsCourants = json.decode((await prefs()).getString(_clePoids)!);
      expect(poidsCourants, isA<Map<String, dynamic>>(),
          reason: 'la sauvegarde normale doit produire un blob valide');
    });

    test('D18-7 · blob VALIDE : aucune préservation parasite n\'est créée',
        () async {
      // Un blob valide écrit par le service lui-même.
      SharedPreferences.setMockInitialValues({});
      await reinitialiserMemoire();
      await declencherSave();

      final valide = (await prefs()).getString(_clePoids);
      expect(valide, isNotNull);
      expect(json.decode(valide!), isA<Map<String, dynamic>>());

      expect(ia.anomaliesRestaurationPoids, isEmpty,
          reason: 'un blob valide ne doit produire aucune anomalie');
      expect(ia.poidsFautifPreserve, isFalse);
      expect((await prefs()).getString(_cleFautif), isNull,
          reason: 'aucune clé de préservation ne doit apparaître sans '
              'corruption préalable');
    });

    test(
        'D18-8 · DONNÉES ABSENTES (première installation) : aucune anomalie, '
        'aucune préservation', () async {
      SharedPreferences.setMockInitialValues({});
      await reinitialiserMemoire();

      expect(ia.anomaliesRestaurationPoids, isEmpty);
      expect(ia.poidsFautifPreserve, isFalse);

      await declencherSave();
      expect((await prefs()).getString(_cleFautif), isNull);
      expect((await prefs()).getString(_clePoids), isNotNull,
          reason: 'la sauvegarde doit créer le blob de poids normalement');
    });

    test(
        'D18-9 · RESTAURATION puis INTERRUPTION : la préservation est '
        'idempotente et ne dépend d\'aucun état volatil', () async {
      // Simule une sauvegarde interrompue : le blob fautif est en mémoire,
      // mais le `_save()` n'a jamais eu lieu — l'application est relancée.
      SharedPreferences.setMockInitialValues({_clePoids: _blobTronque});
      await reinitialiserMemoire();
      expect(ia.poidsFautifPreserve, isTrue);
      // … interruption ici : aucune sauvegarde. Le disque est donc encore
      // intact, avec le blob fautif à sa place.
      expect((await prefs()).getString(_clePoids), _blobTronque);
      expect((await prefs()).getString(_cleFautif), isNull);

      // Relance : le service relit le même blob corrompu.
      await reinitialiserMemoire();
      expect(ia.poidsFautifPreserve, isTrue,
          reason: 'la relance doit redétecter l\'anomalie, pas la perdre');

      await declencherSave();
      expect((await journalPreservation()).single.texte, _blobTronque);
      expect((await journalPreservation()), hasLength(1),
          reason: 'idempotence : la relance ne duplique pas le témoin');

      // Une nouvelle relance APRÈS préservation ne détruit pas le témoin :
      // `ia_poids_v3` est désormais valide, donc aucune nouvelle anomalie.
      await reinitialiserMemoire();
      expect(ia.anomaliesRestaurationPoids, isEmpty);
      expect(ia.poidsFautifPreserve, isFalse);
      expect((await journalPreservation()).single.texte, _blobTronque,
          reason: 'le témoin préservé doit survivre aux relances');
    });

    test('D18-10 · la préservation ne modifie NI les poids NI les seuils',
        () async {
      SharedPreferences.setMockInitialValues({_clePoids: _blobTronque});
      await reinitialiserMemoire();

      // Les poids effectifs sont ceux par défaut (le blob était illisible) :
      // la correction ne change RIEN à ce comportement, elle ne fait que
      // conserver une copie.
      final iaPoidsAvant = json.encode(ia.poids.toJson());
      final seuilsAvant = json.encode(ia.seuilsConfiance.toJson());

      await declencherSave();

      expect(json.encode(ia.poids.toJson()), iaPoidsAvant,
          reason: 'aucun poids ne doit être modifié par la préservation');
      expect(json.encode(ia.seuilsConfiance.toJson()), seuilsAvant,
          reason: 'aucun seuil ne doit être modifié par la préservation');

      // Contrôle indépendant : les seuils persistés sont ceux d'usine, non
      // altérés par l'opération de préservation.
      final seuilsPersistes =
          json.decode((await prefs()).getString(_cleSeuils)!)
              as Map<String, dynamic>;
      expect(seuilsPersistes, SeuilsConfianceAdaptatifs().toJson(),
          reason: 'la persistance des seuils doit rester strictement celle '
              'd\'une table par défaut');
    });
  });
}
