// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 1 — ARB-29 §3 : LE COORDINATEUR RESYNCHRONISE
//
//  ⚠️ CE QUI EST PROUVÉ ICI : que le coordinateur, appliqué aux services
//     RÉELLEMENT concernés, remet la mémoire en accord avec le stockage, et
//     qu'il REND UN ÉCHEC quand un service n'a pas pu être resynchronisé.
//
//  ⚠️ CE QUI N'EST PAS PROUVÉ ICI : le câblage dans `backup_service.dart`
//     (fichier de test distinct), ni le rollback technique.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/coordinateur_resynchronisation_ram.dart';
import 'package:pronostic_hippique/services/ia_badges_service.dart';
import 'package:pronostic_hippique/services/ia_personality_service.dart';
import 'package:pronostic_hippique/services/ia_user_prefs_service.dart';

Future<void> _ecrireBadges(Map<String, String> etat) async {
  final sp = await SharedPreferences.getInstance();
  await sp.setString('ia_badges_v1', jsonEncode(etat));
}

Future<void> _ecrirePrefs(String typeFavori, int freq) async {
  final sp = await SharedPreferences.getInstance();
  await sp.setString(
    'ia_user_prefs_v1',
    jsonEncode(<String, dynamic>{
      'parType': <String, int>{typeFavori: freq},
      'hippodrome': <String, int>{},
      'mises': <double>[],
      'discipline': <String, int>{},
      'heure': <String, int>{},
    }),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final coord = CoordinateurResynchronisationRam.instance;
  final badges = IaBadgesService.instance;
  final prefsSvc = IaUserPrefsService.instance;

  setUp(() async {
    // État A : un badge, une préférence, un prénom.
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await _ecrireBadges(<String, String>{
      'analyse_10': '2024-01-01T10:00:00.000',
    });
    await _ecrirePrefs('Quinté+', 12);
    final sp = await SharedPreferences.getInstance();
    await sp.setString('ia_prenom', 'Aria');
    await sp.setString('ia_date_installation', '2024-01-01T00:00:00.000');

    // Chargement initial : c'est l'état A en RAM.
    await IaBadgesService.init();
    await IaUserPrefsService.init();
    await IaPersonalityService.init();
  });

  tearDown(() {
    badges.viderMemoirePourResetComplet();
    prefsSvc.viderMemoirePourResetComplet();
  });

  test('C1 — le coordinateur remplace RÉELLEMENT les trois mémoires', () async {
    // État A vérifié AVANT de toucher au stockage.
    expect(badges.nbDebloques, 1);
    expect(prefsSvc.prefs.typeFavori, 'Quinté+');
    expect(IaPersonalityService.instance.prenom, 'Aria');

    // Restauration de l'état B sur le stockage.
    await _ecrireBadges(<String, String>{
      'serie_3': '2025-06-01T09:00:00.000',
      'serie_5': '2025-06-02T09:00:00.000',
    });
    await _ecrirePrefs('Simple Gagnant', 7);
    final sp = await SharedPreferences.getInstance();
    await sp.setString('ia_prenom', 'Mistral');

    final bilan = await coord.resynchroniser(motif: 'C1');

    // Données RÉELLEMENT portées par les services, pas « méthode appelée ».
    final ids = badges.tousLesBadges
        .where((b) => b.estDebloque)
        .map((b) => b.id)
        .toList()
      ..sort();
    expect(ids, <String>['serie_3', 'serie_5'],
        reason: 'analyse_10 ne doit pas survivre : sinon fusion');
    expect(prefsSvc.prefs.typeFavori, 'Simple Gagnant');
    expect(IaPersonalityService.instance.prenom, 'Mistral');

    expect(bilan.reussi, isTrue, reason: 'bilan: $bilan');
  });

  test('C2 — les anciennes données disparaissent quand les clés sont ABSENTES',
      () async {
    final sp = await SharedPreferences.getInstance();
    await sp.remove('ia_badges_v1');
    await sp.remove('ia_user_prefs_v1');
    await sp.remove('ia_prenom');

    final bilan = await coord.resynchroniser(motif: 'C2');

    // C'est le cas le plus discriminant : sans la composition, les trois
    // services auraient conservé l'état A.
    expect(badges.nbDebloques, 0);
    expect(prefsSvc.prefs.typeFavori, '');
    expect(IaPersonalityService.instance.prenom, 'Aria',
        reason: 'défaut du contrat historique');
    expect(bilan.reussi, isTrue, reason: 'bilan: $bilan');
  });

  test('C3 — une donnée restaurée CORROMPUE rend le bilan en ÉCHEC', () async {
    // ⚠️ C'est le cœur de ARB-28 §6. `IaBadgesService.init()` avale
    // l'exception : sans la vérification de cohérence du coordinateur, ce cas
    // serait rapporté comme un succès avec une mémoire vide.
    final sp = await SharedPreferences.getInstance();
    await sp.setString('ia_badges_v1', '{pas du json');

    final bilan = await coord.resynchroniser(motif: 'C3');

    expect(bilan.reussi, isFalse,
        reason: 'une mémoire vide sur une clé illisible n\'est pas un succès');
    expect(bilan.echecs, isNotEmpty);
    expect(
      bilan.resultats.any((r) =>
          r.service == 'vérification-cohérence' && !r.reussi),
      isTrue,
      reason: 'la vérification doit nommer le problème, bilan: $bilan',
    );
  });

  test('C4 — resynchronisation RÉPÉTÉE : idempotente et convergente', () async {
    await _ecrireBadges(<String, String>{'serie_3': '2025-06-01T09:00:00.000'});
    await _ecrirePrefs('Placé', 4);

    final b1 = await coord.resynchroniser(motif: 'C4-1');
    final b2 = await coord.resynchroniser(motif: 'C4-2');
    final b3 = await coord.resynchroniser(motif: 'C4-3');

    expect(b1.reussi, isTrue, reason: '$b1');
    expect(b2.reussi, isTrue, reason: '$b2');
    expect(b3.reussi, isTrue, reason: '$b3');
    expect(badges.nbDebloques, 1);
    expect(prefsSvc.prefs.typeFavori, 'Placé');

    // Le stockage ne doit pas avoir été réécrit par la resynchronisation.
    final sp = await SharedPreferences.getInstance();
    expect(jsonDecode(sp.getString('ia_badges_v1')!) as Map<String, dynamic>,
        <String, dynamic>{'serie_3': '2025-06-01T09:00:00.000'});
  });

  test('C5 — la resynchronisation n\'écrit AUCUNE donnée persistante', () async {
    final sp = await SharedPreferences.getInstance();
    final avant = <String, String?>{
      'ia_badges_v1': sp.getString('ia_badges_v1'),
      'ia_user_prefs_v1': sp.getString('ia_user_prefs_v1'),
      'ia_prenom': sp.getString('ia_prenom'),
    };

    await coord.resynchroniser(motif: 'C5');

    final apres = <String, String?>{
      'ia_badges_v1': sp.getString('ia_badges_v1'),
      'ia_user_prefs_v1': sp.getString('ia_user_prefs_v1'),
      'ia_prenom': sp.getString('ia_prenom'),
    };
    expect(apres, avant);
  });

  test('C6 — deux resynchronisations concurrentes ne s\'entrelacent pas',
      () async {
    await _ecrireBadges(<String, String>{'serie_3': '2025-06-01T09:00:00.000'});

    final bilans = await Future.wait(<Future<BilanResynchronisation>>[
      coord.resynchroniser(motif: 'C6-a'),
      coord.resynchroniser(motif: 'C6-b'),
      coord.resynchroniser(motif: 'C6-c'),
    ]);

    for (final b in bilans) {
      expect(b.reussi, isTrue, reason: '$b');
    }
    expect(badges.nbDebloques, 1,
        reason: 'trois passages concurrents ne doivent pas accumuler');
  });

  test('C7 — le drapeau d\'état revient à false après la resynchronisation',
      () async {
    expect(coord.resynchronisationEnCours, isFalse);
    await coord.resynchroniser(motif: 'C7');
    expect(coord.resynchronisationEnCours, isFalse,
        reason: 'un drapeau resté armé bloquerait toutes les opérations '
            'suivantes');
  });

  test('C8 — le bilan nomme CHAQUE service visité', () async {
    final bilan = await coord.resynchroniser(motif: 'C8');
    final noms = bilan.resultats.map((r) => r.service).toList();

    // Ces six services ont été VÉRIFIÉS un par un (cf. en-tête du
    // coordinateur) : leur présence ici n'est pas décorative.
    expect(noms, containsAll(<String>[
      'IaMemoryService',
      'EloService',
      'AlertService',
      'IaBadgesService',
      'IaUserPrefsService',
      'IaPersonalityService',
    ]));
  });
}
