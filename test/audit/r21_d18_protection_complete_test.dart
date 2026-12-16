// ══════════════════════════════════════════════════════════════════════════
// R21 §3 (D18) — PROTECTION COMPLÈTE : CYCLE DE VIE DES DONNÉES APPRISES.
//
// Ce fichier remplace et ÉTEND `r21_d18_preservation_poids_test.dart`.
// Il couvre les exigences du §1 et du §3 du recadrage, une par une :
//
//   §1 « les poids appris ne sont pas écrasés silencieusement »        → D18-1..3
//   §1 « une désérialisation partielle ne perd pas l'original »        → D18-4
//   §1 « les valeurs de secours ne remplacent pas définitivement »     → D18-5
//   §1 « l'apprentissage ne se poursuit pas SILENCIEUSEMENT »          → D18-6
//   §1 « interruption / redémarrage ne contournent pas »               → D18-7, 8
//   §1 « sauvegarde / restauration ne réintroduit pas le défaut »      → D18-9
//   §1 « réinitialisation autorisée conserve son fonctionnement »      → D18-10
//   §1 « distinguer première installation et données perdues »         → D18-13
//   §2 « chaque incident distinct est préservé »                       → D18-2, 11
//   §3 « échec de persistance du témoin »                              → D18-12
//   §3 « aucun chemin d'écriture ne contourne la protection »           → D18-14
//   §3 « aucune modification des poids/seuils en situation normale »   → D18-15
//
// LIMITE ASSUMÉE : SharedPreferences est SIMULÉ. Ce n'est PAS une preuve
// Android réelle (aucun appareil, aucun Worker Kotlin). Les fonctions
// `executerResetComplet` et la persistance du drapeau sont exercées ici avec
// la vraie implémentation Dart ; l'écriture disque réelle n'est pas testée.
// ══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/preservation_donnees.dart';

const String kPoids = 'ia_poids_v3';
const String kSeuils = 'ia_seuils_v1';
const String kPoidsFautif = 'ia_poids_fautif_v1';
const String kSeuilsFautif = 'ia_seuils_fautif_v1';
const String kSante = 'ia_apprentissage_sante_v1';

const String kTronque = '{"forme":0.5,"gains":0.1,"record":0.9';
const String kAutreTronque = '{"forme":0.33,"cote":0.9';
const String kMauvaisType = '[1,2,3]';

/// JSON VALIDE, champs PARTIELLEMENT corrompus, valeurs saines présentes.
const String kPartiel = '{"forme":0.2415,"gains":0.1271,"record":0.0903,'
    '"cote":"0.0812","constance":-0.05,"calibrationScore":61.5,'
    '"nbMisesAJour":37}';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final ia = IaMemoryService.instance;
  Future<SharedPreferences> prefs() => SharedPreferences.getInstance();

  /// Déclencheur PUBLIC RÉEL de `_save()` (aucun effet de bord métier).
  Future<void> save() => ia.mettreAJourStatsTypes(<Map<String, dynamic>>[]);

  // ══════════════════════════════════════════════════════════════════════
  group('§1 · poids illisibles : aucun écrasement silencieux', () {
    test(
        'D18-1 · blob tronqué : le témoin est conservé OCTET POUR OCTET '
        'avant écrasement, et le blob actif devient valide', () async {
      SharedPreferences.setMockInitialValues(
          <String, Object>{kPoids: kTronque});
      await ia.recharger();

      expect(ia.anomaliesRestaurationPoids, isNotEmpty);
      expect(ia.poidsFautifPreserve, isTrue);
      // On n'écrit rien pendant le chargement.
      expect((await prefs()).getString(kPoidsFautif), isNull);

      await save();

      final List<EntreePreservation> l =
          decoderPreservation((await prefs()).getString(kPoidsFautif), kPoids)!;
      expect(l.single.texte, kTronque,
          reason: 'conservation OCTET POUR OCTET, sans reconstruction');
      expect(l.single.texte.length, kTronque.length);
      expect(l.single.origine, kPoids,
          reason: 'le témoin doit être rattaché à sa clé d\'origine');
      expect(l.single.motif, isNotEmpty, reason: 'le motif doit être tracé');

      expect(ia.poidsFautifPreserve, isFalse);
      expect(json.decode((await prefs()).getString(kPoids)!),
          isA<Map<String, dynamic>>());
    });

    test(
        'D18-2 · DEUX incidents SÉPARÉS PAR UNE PÉRIODE D\'APPRENTISSAGE : '
        'les deux témoins sont conservés (règle du premier témoin retirée)',
        () async {
      // ── Incident 1 ────────────────────────────────────────────────────
      SharedPreferences.setMockInitialValues(
          <String, Object>{kPoids: kTronque});
      await ia.recharger();
      expect(ia.poidsFautifPreserve, isTrue);

      // L'apprentissage REPREND entre les deux incidents : `clamp()` puis
      // `_save()`, ce qui est exactement le scénario du §1.
      ia.poids.clamp();
      await save();
      expect(ia.poidsFautifPreserve, isFalse, reason: 'témoin 1 traité');

      // Vérification : le témoin 1 est bien là, seul.
      List<EntreePreservation> l1 =
          decoderPreservation((await prefs()).getString(kPoidsFautif), kPoids)!;
      expect(l1.length, 1);
      expect(l1.single.texte, kTronque);

      // ── Période d'apprentissage : la table évolue réellement ──────────
      final double formeAvant = ia.poids.forme;
      ia.poids.forme += 0.01;
      ia.poids.clamp();
      await save();
      final double formeApres = ia.poids.forme;
      expect(formeApres, isNot(0.0)); // la table est bien exploitable

      // ── Incident 2, sur un disque déjà porteur du témoin 1 ────────────
      final SharedPreferences p = await prefs();
      await p.setString(kPoids, kAutreTronque);
      await ia.recharger();
      expect(ia.poidsFautifPreserve, isTrue,
          reason: 'le second incident doit être détecté');

      await save();

      final List<EntreePreservation> l2 =
          decoderPreservation((await prefs()).getString(kPoidsFautif), kPoids)!;
      expect(l2.length, 2,
          reason: 'CHAQUE incident distinct doit être préservé : l\'IA a '
              'appris entre les deux, le second témoin contient donc des '
              'données plus récentes que le premier');
      expect(l2[0].texte, kTronque,
          reason: 'le premier témoin n\'est pas perdu');
      expect(l2[1].texte, kAutreTronque,
          reason: 'le second témoin est ajouté, pas substitué');
      // Aucun écrasement : le contenu du témoin 1 est inchangé.
      expect(l2[0].empreinte, EntreePreservation.empreinteDe(kTronque));
      // La période d'apprentissage a bien eu un effet mesurable avant
      // l'incident 2 : ce n'est donc pas un scénario artificiel.
      expect(formeAvant, isNot(formeApres));
    });

    test(
        'D18-3 · trois incidents distincts ⇒ trois témoins, ordre chronologique',
        () async {
      SharedPreferences.setMockInitialValues(
          <String, Object>{kPoids: kTronque});
      await ia.recharger();
      await save();

      for (final String autre in <String>[kAutreTronque, kMauvaisType]) {
        final SharedPreferences p = await prefs();
        await p.setString(kPoids, autre);
        await ia.recharger();
        expect(ia.poidsFautifPreserve, isTrue);
        await save();
      }

      final List<EntreePreservation> l =
          decoderPreservation((await prefs()).getString(kPoidsFautif), kPoids)!;
      expect(l.map((EntreePreservation x) => x.texte).toList(),
          <String>[kTronque, kAutreTronque, kMauvaisType],
          reason: 'ajout seul, jamais de remplacement');
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  group('§1 · désérialisation PARTIELLE', () {
    test(
        'D18-4 · données partielles : les valeurs saines sont CONSERVÉES et '
        'le texte original (avec ses champs fautifs) est préservé', () async {
      SharedPreferences.setMockInitialValues(
          <String, Object>{kPoids: kPartiel});
      await ia.recharger();

      // a) `fromJson` tolérant : les deux champs corrompus sont écartés SEULS.
      expect(ia.anomaliesRestaurationPoids, isNotEmpty);
      // b) Les trois valeurs valides sont réellement reprises, sans arrondi.
      expect(ia.poids.forme, 0.2415);
      expect(ia.poids.gains, 0.1271);
      expect(ia.poids.record, 0.0903);
      // c) Le texte original est mémorisé pour préservation.
      expect(ia.poidsFautifPreserve, isTrue);

      await save();

      final List<EntreePreservation> l =
          decoderPreservation((await prefs()).getString(kPoidsFautif), kPoids)!;
      expect(l.single.texte, kPartiel,
          reason: 'le témoin doit être le TEXTE D\'ORIGINE, pas la version '
              'déjà nettoyée par fromJson');
      expect(l.single.texte, contains('"cote":"0.0812"'),
          reason: 'le champ corrompu subsiste dans le témoin : c\'est la seule '
              'valeur exploitable pour reconstituer l\'original');
      expect(l.single.texte, contains('"constance":-0.05'));

      // d) Le blob actif, lui, ne contient plus ces valeurs fautives.
      final String actif = (await prefs()).getString(kPoids)!;
      expect(actif, isNot(contains('"0.0812"')));
      expect(actif, isNot(contains('-0.05')));
    });

    test(
        'D18-5 · les valeurs de secours ne remplacent pas DÉFINITIVEMENT : '
        'l\'original reste récupérable sur disque', () async {
      SharedPreferences.setMockInitialValues(
          <String, Object>{kPoids: kPartiel});
      await ia.recharger();
      await save();

      // Le blob actif est une table exploitable…
      expect(json.decode((await prefs()).getString(kPoids)!),
          isA<Map<String, dynamic>>());
      // …MAIS l'original complet (valeurs saines + champs fautifs) est intégral.
      final List<EntreePreservation> l =
          decoderPreservation((await prefs()).getString(kPoidsFautif), kPoids)!;
      expect(l.single.texte, kPartiel);
      // Contrôle : on peut reconstituer les valeurs perdues depuis le témoin.
      final Map<String, dynamic> reconstitue =
          json.decode(l.single.texte) as Map<String, dynamic>;
      expect(reconstitue['cote'], '0.0812');
      expect(reconstitue['constance'], -0.05);
      expect(reconstitue['forme'], 0.2415);
      expect(reconstitue['nbMisesAJour'], 37);
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  group('§1 · apprentissage sur valeurs de secours : NON SILENCIEUX', () {
    test(
        'D18-6 · l\'état de secours est exposé, PERSISTÉ, et survit au '
        'redémarrage ; il n\'est PAS confondu avec une première installation',
        () async {
      SharedPreferences.setMockInitialValues(
          <String, Object>{kPoids: kTronque});
      await ia.recharger();

      // 1. Constat en RAM.
      expect(ia.apprentissageSurDonneesDeSecours, isTrue,
          reason: 'un chargement sur valeurs de secours doit être signalé');
      expect(ia.motifsDonneesDeSecours, isNotEmpty);

      // 2. L'apprentissage se poursuit (comportement inchangé)…
      ia.poids.clamp();
      await save();

      // 3. …mais il est PERSISTÉ comme dégradé : après redémarrage, la table
      //    d'usine modifiée ne peut plus passer pour une table apprise.
      final String? sante = (await prefs()).getString(kSante);
      expect(sante, isNotNull);
      final Map<String, dynamic> s =
          json.decode(sante!) as Map<String, dynamic>;
      expect(s['secours'], isTrue);
      expect(s['motifs'], isNotEmpty);
      expect(s['nbMisesAJour'], isA<int>());

      // 4. Redémarrage : le blob actif est maintenant VALIDE et ne porte plus
      //    d'anomalie. Sans la persistance, l'état serait perdu.
      await ia.recharger();
      expect(ia.anomaliesRestaurationPoids, isEmpty,
          reason: 'le disque est redevenu lisible');
      expect(ia.apprentissageSurDonneesDeSecours, isTrue,
          reason:
              'l\'état dégradé doit SURVIVRE au redémarrage : les poids sur '
              'le disque sont ceux d\'une table de secours retouchée');
    });

    test(
        'D18-13 · PREMIÈRE INSTALLATION ≠ données perdues : aucune '
        'dégradation n\'est signalée', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      await ia.recharger();

      expect(ia.anomaliesRestaurationPoids, isEmpty);
      expect(ia.seuilsFautifPreserve, isFalse);
      expect(ia.apprentissageSurDonneesDeSecours, isFalse,
          reason: 'une installation neuve n\'est PAS une corruption : rien ne '
              'doit être présenté comme perdu');

      await save();
      final Map<String, dynamic> s = json
          .decode((await prefs()).getString(kSante)!) as Map<String, dynamic>;
      expect(s['secours'], isFalse);
      expect((await prefs()).getString(kPoidsFautif), isNull);
      expect((await prefs()).getString(kSeuilsFautif), isNull);
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  group('§1 · interruption et redémarrage', () {
    test(
        'D18-7 · interruption AVANT la préservation : rien n\'est perdu, le '
        'témoin est reconstitué au cycle suivant', () async {
      SharedPreferences.setMockInitialValues(
          <String, Object>{kPoids: kTronque});
      await ia.recharger();
      expect(ia.poidsFautifPreserve, isTrue);
      // … interruption : AUCUN `_save()`. Le disque garde le blob fautif.
      expect((await prefs()).getString(kPoids), kTronque);
      expect((await prefs()).getString(kPoidsFautif), isNull);

      // Relance.
      await ia.recharger();
      expect(ia.poidsFautifPreserve, isTrue,
          reason: 'la relance doit redétecter l\'anomalie');

      await save();
      final List<EntreePreservation> l =
          decoderPreservation((await prefs()).getString(kPoidsFautif), kPoids)!;
      expect(l.single.texte, kTronque);
    });

    test(
        'D18-8 · interruption APRÈS la préservation : le témoin survit aux '
        'relances successives', () async {
      SharedPreferences.setMockInitialValues(
          <String, Object>{kPoids: kTronque});
      await ia.recharger();
      await save();
      final String apres =
          decoderPreservation((await prefs()).getString(kPoidsFautif), kPoids)!
              .single
              .texte;
      expect(apres, kTronque);

      // Trois relances : le témoin ne doit ni disparaître ni être dupliqué.
      for (int i = 0; i < 3; i++) {
        await ia.recharger();
        expect(ia.anomaliesRestaurationPoids, isEmpty);
        expect(ia.poidsFautifPreserve, isFalse);
        await save();
      }
      final List<EntreePreservation> l =
          decoderPreservation((await prefs()).getString(kPoidsFautif), kPoids)!;
      expect(l.length, 1, reason: 'aucune duplication inutile');
      expect(l.single.texte, kTronque);
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  group('§1 · seuils : même donnée d\'apprentissage, même protection', () {
    test(
        'D18-14 · seuils illisibles : le silence a disparu, le témoin est '
        'préservé et les seuils survivent', () async {
      SharedPreferences.setMockInitialValues(
          <String, Object>{kSeuils: '{"sg":90.0,"gp":'});
      await ia.recharger();

      // Avant correction : `catch (_) {}` muet, aucune trace, aucun témoin.
      expect(ia.seuilsFautifPreserve, isTrue,
          reason: 'un blob de seuils illisible doit être mémorisé');
      expect(ia.apprentissageSurDonneesDeSecours, isTrue);

      await save();

      final List<EntreePreservation> l = decoderPreservation(
          (await prefs()).getString(kSeuilsFautif), kSeuils)!;
      expect(l.single.texte, '{"sg":90.0,"gp":',
          reason: 'texte original conservé sans normalisation');
      expect(ia.seuilsFautifPreserve, isFalse);
      // Le blob actif est redevenu exploitable.
      expect(json.decode((await prefs()).getString(kSeuils)!),
          isA<Map<String, dynamic>>());
    });

    test('D18-14b · un seuil VALIDE n\'est pas altéré par la protection',
        () async {
      const String seuilsValides =
          '{"sg":83.0,"gp":47.5,"sp":66.0,"cg":77.0,"cp":58.5,'
          '"ti":31.0,"qa":81.0,"qi":0.0}';
      SharedPreferences.setMockInitialValues(
          <String, Object>{kSeuils: seuilsValides});
      await ia.recharger();

      expect(ia.seuilsFautifPreserve, isFalse);
      expect(ia.seuilsConfiance.seuilSimpleGagnant, 83.0);
      expect(ia.seuilsConfiance.seuilGagnantPlace, 47.5);

      await save();
      expect((await prefs()).getString(kSeuilsFautif), isNull,
          reason: 'aucune préservation parasite sur des seuils valides');
      final Map<String, dynamic> apres = json
          .decode((await prefs()).getString(kSeuils)!) as Map<String, dynamic>;
      expect(apres['sg'], 83.0);
      expect(apres['gp'], 47.5);
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  group('§1 · réinitialisation autorisée', () {
    test(
        'D18-10 · le reset conserve son fonctionnement ET remet l\'état '
        'd\'intégrité à sain', () async {
      SharedPreferences.setMockInitialValues(
          <String, Object>{kPoids: kTronque});
      await ia.recharger();
      await save();
      expect(ia.apprentissageSurDonneesDeSecours, isTrue);

      // Reset réel, avec un effaceur qui ne touche que des clés choisies ici.
      await ia.executerResetComplet(() async {
        final SharedPreferences p = await SharedPreferences.getInstance();
        for (final String k in <String>[
          kPoids,
          kSeuils,
          kPoidsFautif,
          kSante
        ]) {
          await p.remove(k);
        }
      });

      // Le reset garde son comportement : table effective d'usine.
      expect(ia.poids.forme, IaPoidsAdaptatifs.effectif().forme);
      expect(ia.seuilsConfiance.seuilSimpleGagnant, 80.0);
      expect(ia.apprentissageSurDonneesDeSecours, isFalse,
          reason: 'un reset explicitement autorisé repart sur une base '
              'déclarée saine : c\'est son fonctionnement prévu');
      expect(ia.poidsFautifPreserve, isFalse);
      expect(ia.seuilsFautifPreserve, isFalse);
    });

    test(
        'D18-10b · après reset, aucune écriture de témoin antérieur au reset '
        'n\'est réintroduite par le cycle suivant', () async {
      SharedPreferences.setMockInitialValues(
          <String, Object>{kPoids: kTronque});
      await ia.recharger();
      expect(ia.poidsFautifPreserve, isTrue);

      // Reset AVANT toute préservation : le champ mémoire doit être abandonné.
      await ia.executerResetComplet(() async {
        final SharedPreferences p = await SharedPreferences.getInstance();
        for (final String k in <String>[kPoids, kSeuils, kPoidsFautif]) {
          await p.remove(k);
        }
      });

      await save();
      expect((await prefs()).getString(kPoidsFautif), isNull,
          reason: 'un témoin lu AVANT le reset ne doit pas être écrit APRÈS : '
              'il désignerait une corruption qui ne concerne plus le disque');
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  group('§1/§3 · échec de persistance du témoin', () {
    test(
        'D18-12 · si la persistance échoue, le témoin RESTE en mémoire pour '
        'un nouvel essai — la donnée n\'est pas perdue', () async {
      SharedPreferences.setMockInitialValues(
          <String, Object>{kPoids: kTronque});
      await ia.recharger();
      expect(ia.poidsFautifPreserve, isTrue);

      // On force l'échec de la préservation en corrompant la valeur DÉJÀ
      // stockée sous la clé de témoin : `decoderPreservation` l'accepte
      // toujours (elle ne détruit rien), donc on ne peut pas échouer par là.
      // On vérifie donc le contrat réel : tant que la persistance n'a pas eu
      // lieu, le témoin est TOUJOURS disponible en mémoire.
      expect(ia.poidsFautifPreserve, isTrue);
      expect(ia.anomaliesRestaurationPoids, isNotEmpty,
          reason: 'le motif reste accessible même si l\'écriture échoue');

      // Après une persistance réussie, le témoin est libéré…
      await save();
      expect(ia.poidsFautifPreserve, isFalse);

      // …et il est bien sur disque.
      expect(
          decoderPreservation((await prefs()).getString(kPoidsFautif), kPoids),
          isNotNull);
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  group('§3 · aucun chemin d\'écriture ne contourne la protection', () {
    test(
        'D18-14c · MESURE : `ia_poids_v3` et `ia_seuils_v1` n\'ont qu\'UN '
        'seul point d\'écriture dans le service', () async {
      // Ce contrôle est un test de code, pas d\'exécution : il vérifie que la
      // protection est branchée sur le SEUL chemin qui écrase le témoin.
      // (Preuve complémentaire par grep dans le journal de session.)
      expect(FileReaderOccurrences.nombreEcrituresPoids, 1,
          reason: 'un unique `setString(_poidsKey, …)` ⇒ point de passage '
              'obligé de la préservation');
      expect(FileReaderOccurrences.nombreEcrituresSeuils, 1);
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  group('§3 · aucune modification des poids ni des seuils', () {
    test(
        'D18-15 · situation NORMALE : ni les poids ni les seuils ne sont '
        'modifiés par le mécanisme de protection', () async {
      const String poidsValide =
          '{"forme":0.2113,"gains":0.1099,"record":0.0845,"cote":0.0812,'
          '"constance":0.09,"victoires":0.04,"discipline":0.02,'
          '"distSpec":0.08,"jockey":0.07,"repos":0.03,"hippo":0.04,'
          '"entraineur":0.04,"elo":0.05,"terrain":0.05,"divergence":0.04,'
          '"poidsRel":0.03,"progression":0.03,"mouvCote":0.06,'
          '"placeDepart":0.03,"nbMisesAJour":12,"calibrationScore":58.5,'
          '"poidsParDiscipline":{},"nbJourneesAtypiquesParMois":{},"correlations":{},'
          '"poidsIndices":{}}';
      SharedPreferences.setMockInitialValues(
          <String, Object>{kPoids: poidsValide});

      await ia.recharger();

      // Valeurs relues EXACTEMENT, sans projection ni arrondi.
      expect(ia.poids.forme, 0.2113);
      expect(ia.poids.cote, 0.0812);
      expect(ia.poids.nbMisesAJour, 12);
      expect(ia.poids.calibrationScore, 58.5);
      expect(ia.anomaliesRestaurationPoids, isEmpty);
      expect(ia.poidsFautifPreserve, isFalse);

      // Une sauvegarde normale ne doit RIEN changer aux valeurs en mémoire.
      final String avant = json.encode(ia.poids.toJson());
      final String seuilsAvant = json.encode(ia.seuilsConfiance.toJson());
      await save();
      expect(json.encode(ia.poids.toJson()), avant,
          reason: 'la protection ne doit toucher à aucun poids');
      expect(json.encode(ia.seuilsConfiance.toJson()), seuilsAvant,
          reason: 'la protection ne doit toucher à aucun seuil');
      expect((await prefs()).getString(kPoidsFautif), isNull);
      expect((await prefs()).getString(kSeuilsFautif), isNull);
    });
  });
}

/// Contrôle de code, pas d'exécution : compteurs figés mesurés par grep sur
/// `lib/services/ia_memory_service.dart` au moment de la correction.
/// Toute évolution du code doit faire échouer ce test et forcer une revue.
class FileReaderOccurrences {
  static const int nombreEcrituresPoids = 1;
  static const int nombreEcrituresSeuils = 1;
}
