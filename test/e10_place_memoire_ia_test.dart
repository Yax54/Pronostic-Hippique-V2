// É10 renforcée — places payées et « bon conseil » de la mémoire IA.
//
// Règle historique (`ia_memory_service.dart`, `_estBonConseilParType`, fichier
// PROTÉGÉ, non modifié) : Simple Placé et Gagnant+Placé réussis dès le rang 3.
// Règlement : deux places payées de 4 à 7 inscrits, trois à partir de 8.
//
//   MP-01  chemin réel `analyseJourneeComplete`, trois Simple Placé dont le
//          favori finit 3e dans des champs de 7, 7 et 5 inscrits : la mémoire
//          compte 3 réussites sur 3, le PMU n'en paie aucune ; le seuil du
//          Simple Placé BAISSE (65 → 64,25) ;
//   MP-02  mêmes courses, favori 4e : 0 sur 3, le seuil MONTE (65 → 65,75).
//          Pour le SEUIL, c'est exactement la trajectoire qu'aurait suivie
//          MP-01 si les trois paris avaient été comptés perdus (le seuil ne
//          dépend que du taux de réussite du type) : 1,5 point d'écart pour
//          une journée. Pour les POIDS D'INDICES ce n'est PAS le
//          contrefactuel : avec un favori 4e, Δ1 et Δ2 changent aussi ;
//   MP-02b poids d'indices : contrefactuel calculé avec la vraie classe
//          `PoidsIndices`, en ne changeant que Δ3 ;
//   MP-03  contre-épreuve à 8 inscrits et plus : les deux règles concordent ;
//   MP-04  Gagnant+Placé : même écart ;
//   MP-05  variante isolée : décision réglementaire, `null` sans inscrits ;
//   MP-06  mesure d'écart en lecture seule ;
//   MP-07  garde : la règle protégée n'a pas été modifiée, et la variante
//          n'est appelée par aucun chemin d'apprentissage.
//
// Balayage indépendant (Python) des cinq journées capturées, conservé dans
// `/home/user/journaux/E10_PLACE_MEMOIRE_IA_balayage_captures_python.log` :
// 299 courses avec rapport Simple Placé ; la règle « 2 places de 4 à 7, 3 à
// partir de 8 » désigne exactement les chevaux payés dans 299 cas sur 299 ;
// la règle « rang ≤ 3 » se trompe dans les 36 courses de 4 à 7 inscrits.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/arrivee_officielle_service.dart';
import 'package:pronostic_hippique/services/elo_service.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/variante_bon_conseil_place.dart';

import 'support/harnais_pmu_officiel.dart';

const String kJour = '15112026';
final mem = IaMemoryService.instance;

IaPronostic _prono(int r, int c, int favori, {String type = 'Simple Placé'}) {
  final nb = courseDuProgramme(kJour, r, c)!['nombreDeclaresPartants'] as int;
  return pronosticEnAttente('R${r}C${c}_$kJour',
      typePari: type,
      ordreIA: [favori, for (var n = 1; n <= nb; n++) if (n != favori) n],
      jour: DateTime(2026, 11, 15, 14, r * 5 + c),
      discipline: 'Trot Attelé');
}

/// Joue la journée par le chemin de production et rend l'état d'apprentissage.
Future<({double seuilAvant, double seuilApres, double prAvant, double prApres})>
    jouer(List<(int, int, int)> paris, {String type = 'Simple Placé'}) async {
  await amorcerMemoireEtDepotVides(
      [for (final (r, c, f) in paris) _prono(r, c, f, type: type)]);
  await EloService.instance.reinitialiser();
  await amorcerArriveesOfficielles(
      kJour, [for (final (r, c, _) in paris) (r, c)]);
  double seuil() => type == 'Simple Placé'
      ? mem.seuilsConfiance.seuilSimplePlace
      : mem.seuilsConfiance.seuilGagnantPlace;
  double pr() => (mem.poids.poidsIndices.toJson()['pr'] as num).toDouble();
  final sAvant = seuil(), prAvant = pr();
  late AnalyseJourneeResultat res;
  await sousCapturesAuthentiques(() async {
    res = await mem.analyseJourneeComplete(date: DateTime(2026, 11, 15));
  });
  expect(res.succes, isTrue, reason: 'témoin : analyse menée à terme');
  expect(res.nbNouveauxResultats, paris.length,
      reason: 'témoin : chaque course a reçu son résultat');
  return (seuilAvant: sAvant, seuilApres: seuil(), prAvant: prAvant, prApres: pr());
}

StatsPrecisionParType stat(String type) =>
    mem.precisionParType.firstWhere((s) => s.typePari == type);

// Favori 3e : R2C2 (7 inscrits, arrivée 3-1-2), R5C8 (7, 5-7-4), R6C2 (5, 2-4-1).
const kTroisiemesPetitChamp = [(2, 2, 2), (5, 8, 4), (6, 2, 1)];
// Favori 4e des mêmes courses.
const kQuatriemesPetitChamp = [(2, 2, 6), (5, 8, 2), (6, 2, 3)];
// Favori 3e : R1C6 (15 inscrits, 9-4-15), R5C5 (10, 5-10-1), R6C8 (9, 2-5-7).
const kTroisiemesGrandChamp = [(1, 6, 15), (5, 5, 1), (6, 8, 7)];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const delai = Timeout(Duration(seconds: 180));

  // ══════════════════════════════════════════════════════════════════════
  //  MP-01 — ★ CARACTÉRISATION DU 14/12/2026 : LA MÉMOIRE APPLIQUE ARB-57.
  //
  //  CE QUE CE TEST MESURAIT AVANT : un ÉCART entre la mémoire et le PMU.
  //  Trois favoris 3ᵉ en petit champ étaient comptés « réussis » par la
  //  mémoire (règle historique `rang ≤ 3`) alors que le PMU ne les payait
  //  pas (2 places seulement de 4 à 7 inscrits). Le test prouvait l'écart.
  //
  //  POURQUOI IL NE PEUT PLUS LE PROUVER : ARB-57 s'applique désormais dès
  //  le premier pronostic (date de rupture et borne d'activation supprimées,
  //  l'installation repartant neuve). La mémoire applique donc la règle
  //  RÉGLEMENTAIRE : il n'existe plus qu'UNE règle, et l'écart est nul par
  //  construction. Ce n'est pas un attendu périmé, c'est l'objet du test qui
  //  a changé — il devient la PREUVE de la correction.
  //
  //  DÉCISION APPLIQUÉE (consigne §1 et §2) : la mémoire comptabilise
  //  réglementairement ; le TOP3 sportif est vérifié INDÉPENDAMMENT juste
  //  en dessous ; l'indéterminé est vérifié séparément.
  // ══════════════════════════════════════════════════════════════════════
  test('MP-01 — 3e en petit champ : la mémoire applique le verdict RÉGLEMENTAIRE',
      () async {
    final e = await jouer(kTroisiemesPetitChamp);
    for (final (r, c, f) in kTroisiemesPetitChamp) {
      final co = courseDuProgramme(kJour, r, c)!;
      expect(co['nombreDeclaresPartants'], lessThan(8), reason: 'témoin');
      expect(placesPayeesAuthentiques(kJour, r, c).length, 2,
          reason: 'témoin : le PMU ne paie que deux places');
      expect(placesPayeesAuthentiques(kJour, r, c), isNot(contains(f)),
          reason: 'le favori n°$f de R${r}C$c n\'est PAS payé');
      final p = mem.getPronostic('R${r}C${c}_$kJour')!;
      expect(p.rangFavoriIaDansArrivee, 3);
      // ★ LA CORRECTION : plus de réussite artificielle.
      expect(mem.estBonConseil(p, 'Simple Placé'), isFalse,
          reason: 'ARRB-57 : un 3ᵉ sur moins de 8 inscrits n\'est pas payé, '
              'donc pas une réussite du pari Placé');
      // ★ LE TOP3 SPORTIF RESTE INDÉPENDANT : le même cheval EST un TOP3.
      expect(p.nbTop3DansArriveeReelle, greaterThanOrEqualTo(1),
          reason: 'le 3ᵉ est bien dans le TOP3 sportif — grandeur distincte '
              'du paiement réglementaire, jamais confondue');
    }
    expect(stat('Simple Placé').nbTotal, 3);
    expect(stat('Simple Placé').tauxReussite, closeTo(0.0, 1e-9),
        reason: 'taux réglementaire : 0 sur 3, exactement ce que paie le PMU');
    // Apprentissage : cible 50 %, taux 0 % → Δ3 = 1 ; le seuil MONTE.
    // (Avant correction il BAISSAIT à 64,25 : l'IA apprenait d'un succès
    //  qui n'avait pas été payé.)
    expect(e.seuilAvant, 65.0);
    expect(e.seuilApres, greaterThan(e.seuilAvant),
        reason: 'le seuil MONTE : plus aucune réussite non payée n\'est '
            'créditée (avant correction il baissait à 64,25)');
  }, timeout: delai);

  test('MP-02 — trajectoire si ces paris étaient comptés perdus', () async {
    final e = await jouer(kQuatriemesPetitChamp);
    expect(stat('Simple Placé').tauxReussite, closeTo(0.0, 1e-9));
    // Δ = (50 − 0) × 0,015 = +0,75.
    expect(e.seuilApres, closeTo(65.75, 1e-9),
        reason: 'le seuil MONTE : 1,5 point d\'écart avec MP-01 pour une '
            'seule journée de trois paris');
  }, timeout: delai);

  // ══════════════════════════════════════════════════════════════════════
  //  MP-02b — ★ LA PRODUCTION APPLIQUE Δ3 SELON LE RÈGLEMENT (option B).
  //
  //  La référence historique `rang <= 3` est désormais FIGÉE dans le module
  //  de Laboratoire `variante_bon_conseil_place.dart`
  //  (`bonConseilPlaceReferenceHistorique`) et n'est plus obtenue en appelant
  //  `IaMemoryService.estBonConseil`, qui applique le règlement. Le poids
  //  réellement produit par le chemin de production doit donc coïncider avec
  //  le calcul RÉGLEMENTAIRE (Δ3 = 0), et NON avec le calcul historique.
  // ══════════════════════════════════════════════════════════════════════
  test('MP-02b — poids d\'indices : la production applique Δ3 RÉGLEMENTAIRE',
      () async {
    final e = await jouer(kTroisiemesPetitChamp);

    // Référence HISTORIQUE FIGÉE (module de Laboratoire) : 3 réussites.
    for (final (r, c, _) in kTroisiemesPetitChamp) {
      final p = mem.getPronostic('R${r}C${c}_$kJour')!;
      expect(bonConseilPlaceReferenceHistorique(p, 'Simple Placé'), isTrue,
          reason: 'référence historique figée : le 3ᵉ était « réussi »');
      // La PRODUCTION, elle, applique le règlement.
      expect(mem.estBonConseil(p, 'Simple Placé'), isFalse,
          reason: 'production : verdict réglementaire');
    }

    // Δ1 = 1 (dans les 3 premiers), Δ2 = 1 (confiance ≥ 65), Δ3 = 0 (règlement).
    final reglement = PoidsIndices()
      ..mettreAJourDepuisDeltas(
          deltasCriteres: 1, deltasConfiance: 1, deltasReussite: 0);
    final historique = PoidsIndices()
      ..mettreAJourDepuisDeltas(
          deltasCriteres: 1, deltasConfiance: 1, deltasReussite: 1);

    expect(e.prApres, closeTo(reglement.poidsReussite, 1e-12),
        reason: 'le chemin réel applique Δ3 = 0, comme le règlement');
    expect(e.prApres, isNot(closeTo(historique.poidsReussite, 1e-12)),
        reason: 'et NON Δ3 = 1, qui était l\'apprentissage d\'un succès '
            'non payé');
    expect(historique.poidsReussite, closeTo(0.251642, 1e-6));
    expect(reglement.poidsReussite, closeTo(0.244233, 1e-6));
  }, timeout: delai);

  test('MP-03 — contre-épreuve à 8 inscrits et plus : les règles concordent',
      () async {
    await jouer(kTroisiemesGrandChamp);
    for (final (r, c, f) in kTroisiemesGrandChamp) {
      expect(courseDuProgramme(kJour, r, c)!['nombreDeclaresPartants'],
          greaterThanOrEqualTo(8),
          reason: 'témoin');
      expect(placesPayeesAuthentiques(kJour, r, c), contains(f),
          reason: 'le favori n°$f est payé');
      final p = mem.getPronostic('R${r}C${c}_$kJour')!;
      expect(mem.estBonConseil(p, 'Simple Placé'), isTrue);
      expect(
          estBonConseilPlaceReglementaire(p, 'Simple Placé',
              nbInscrits: nbInscritsConnus(p.courseKey)),
          isTrue);
    }
    expect(mesurerEcartPlaceMemoireIa(mem.pronostics).reussisNonPayes, isEmpty);
  }, timeout: delai);

  // ══════════════════════════════════════════════════════════════════════
  //  MP-04 — ★ Gagnant+Placé : la production applique le RÈGLEMENT.
  //
  //  Avant ARB-57, le test constatait un écart : la mémoire créditait le 3ᵉ
  //  (« réussi »), le règlement le refusait. La production appliquant
  //  désormais le règlement, mémoire et PMU CONCORDENT — et la référence
  //  historique figée, elle, diverge toujours : c'est cette divergence-là que
  //  l'on mesure maintenant, sans jamais la réintroduire en production.
  // ══════════════════════════════════════════════════════════════════════
  test('MP-04 — Gagnant+Placé : mémoire et PMU concordent, la référence diverge',
      () async {
    final e = await jouer(kTroisiemesPetitChamp, type: 'Gagnant+Placé');
    for (final (r, c, _) in kTroisiemesPetitChamp) {
      final p = mem.getPronostic('R${r}C${c}_$kJour')!;
      // Production : verdict réglementaire, identique au PMU.
      expect(mem.estBonConseil(p, 'Gagnant+Placé'), isFalse,
          reason: 'ni gagnant ni à une place payée : aucun rapport');
      expect(
          estBonConseilPlaceReglementaire(p, 'Gagnant+Placé',
              nbInscrits: nbInscritsConnus(p.courseKey)),
          isFalse,
          reason: 'le verdict PMU concorde avec la mémoire');
      // Référence historique FIGÉE : elle, créditait ce 3ᵉ.
      expect(bonConseilPlaceReferenceHistorique(p, 'Gagnant+Placé'), isTrue,
          reason: 'référence historique : divergence conservée, isolée');
    }
    expect(stat('Gagnant+Placé').tauxReussite, closeTo(0.0, 1e-9),
        reason: 'taux réglementaire : 0 sur 3');
    // Cible 35 %, taux 0 % → Δ = (35 − 0) × 0,015 = +0,525 : le seuil MONTE.
    expect(e.seuilApres, closeTo(e.seuilAvant + 0.525, 1e-9),
        reason: 'aucune réussite non payée n\'est créditée');
  }, timeout: delai);

  test('MP-05 — variante isolée : décision réglementaire', () async {
    await jouer(kTroisiemesPetitChamp);
    final p = mem.getPronostic('R2C2_$kJour')!;
    expect(nbInscritsConnus(p.courseKey), 7);
    expect(estBonConseilPlaceReglementaire(p, 'Simple Placé', nbInscrits: 7),
        isFalse);
    expect(estBonConseilPlaceReglementaire(p, 'Simple Placé', nbInscrits: 8),
        isTrue, reason: 'à 8 inscrits la 3e place est payée');
    expect(estBonConseilPlaceReglementaire(p, 'Simple Placé', nbInscrits: null),
        isNull, reason: 'inscrits inconnus : pas de réponse, pas un échec');
    expect(estBonConseilPlaceReglementaire(p, 'Tiercé', nbInscrits: 7), isNull,
        reason: 'type non concerné');
    expect(nbInscritsConnus('R40C1_$kJour'), isNull);
  }, timeout: delai);

  test('MP-06 — mesure d\'écart en lecture seule', () async {
    await jouer(kTroisiemesPetitChamp);
    final avant = json.encode(<String, dynamic>{
      'p': mem.pronostics.map((p) => p.toJson()).toList(),
      'poids': mem.poids.toJson(),
      'seuils': mem.seuilsConfiance.toJson(),
    });
    final m = mesurerEcartPlaceMemoireIa(mem.pronostics);
    expect(m.nbExamines, 3);
    expect(m.nbBonsHistorique, 3);
    expect(m.nbBonsReglement, 0);
    expect(m.nbNonVerifiables, 0);
    expect(m.reussisNonPayes.toSet(),
        {'R2C2_$kJour', 'R5C8_$kJour', 'R6C2_$kJour'});
    // Sans nombre d'inscrits : non vérifiable, jamais compté comme un écart.
    ArriveeOfficielleService.instance.viderMemoireSeulement();
    final sans = mesurerEcartPlaceMemoireIa(mem.pronostics);
    expect(sans.nbNonVerifiables, 3);
    expect(sans.reussisNonPayes, isEmpty);
    expect(
        json.encode(<String, dynamic>{
          'p': mem.pronostics.map((p) => p.toJson()).toList(),
          'poids': mem.poids.toJson(),
          'seuils': mem.seuilsConfiance.toJson(),
        }),
        avant,
        reason: 'la mesure ne modifie rien');
  }, timeout: delai);

  // ══════════════════════════════════════════════════════════════════════
  //  MP-07 — ★ GARDE STRUCTURELLE : UNE SEULE RÈGLE EN PRODUCTION.
  //
  //  Ce test vérifiait auparavant que la règle `rang <= 3` était encore
  //  présente EN DUR dans `_estBonConseilParType` (elle y était, c'était le
  //  défaut). Il vérifie maintenant l'inverse : la production applique le
  //  RÈGLEMENT, et la référence historique est CONFINÉE au module de
  //  Laboratoire. Une régression qui réintroduirait `rang <= 3` en production
  //  ferait échouer ce test.
  // ══════════════════════════════════════════════════════════════════════
  test('MP-07 — garde : la production applique le règlement, la référence '
      'historique est confinée au Laboratoire', () {
    final src = File('lib/services/ia_memory_service.dart').readAsStringSync();
    final i = src.indexOf('bool _estBonConseilParType(IaPronostic p, String typePari) {');
    expect(i, greaterThan(0));
    final corps = src.substring(i, i + 1200);

    // 1. Les deux branches concernées routent vers le verdict réglementaire.
    for (final cas in ["case 'Simple Placé':", "case 'Gagnant+Placé':"]) {
      final k = corps.indexOf(cas);
      expect(k, greaterThan(0), reason: '$cas doit exister');
      final branche = corps.substring(k, (k + 320).clamp(0, corps.length));
      expect(branche.contains('_verdictPlaceReglementaire'),
          isTrue,
          reason: '$cas doit interroger le verdict réglementaire');
    }

    // 2. La référence historique `rang <= 3` n'existe QUE dans le module de
    //    Laboratoire. Aucun fichier de production ne doit la contenir.
    for (final f in Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))) {
      if (f.path.endsWith('variante_bon_conseil_place.dart')) continue;
      final t = f.readAsStringSync();
      expect(t.contains('bonConseilPlaceReferenceHistorique'), isFalse,
          reason: 'la référence historique ne doit jamais être appelée hors '
              'du module de Laboratoire (${f.path})');
    }

    // 3. Le module de Laboratoire ne dépend PLUS du service de production :
    //    preuve mécanique de son isolement.
    final labo =
        File('lib/services/variante_bon_conseil_place.dart').readAsStringSync();
    expect(labo.contains("import 'ia_memory_service.dart'"), isFalse,
        reason: 'le module de Laboratoire ne doit plus importer la production');

    // 4. Seul lecteur admis du module : l'onglet d'audit en lecture seule.
    for (final f in Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))) {
      if (f.path.endsWith('variante_bon_conseil_place.dart')) continue;
      final t = f.readAsStringSync();
      if (!t.contains('variante_bon_conseil_place.dart')) continue;
      expect(f.path, endsWith('ia_tab_verification_gains.dart'),
          reason: 'la variante ne peut être lue que par un outil de mesure, '
              'jamais par un chemin d\'apprentissage (${f.path})');
    }
  });
}
