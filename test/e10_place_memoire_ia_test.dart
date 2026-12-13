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

  test('MP-01 — 3e en petit champ : réussi pour la mémoire, non payé par le PMU',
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
      expect(mem.estBonConseil(p, 'Simple Placé'), isTrue,
          reason: 'ÉCART : compté comme un bon conseil');
    }
    expect(stat('Simple Placé').nbTotal, 3);
    expect(stat('Simple Placé').tauxReussite, closeTo(100.0, 1e-9),
        reason: 'taux affiché : 100 % ; payés par le PMU : 0 sur 3');
    // Apprentissage : cible 50 %, taux 100 % → Δ = (50 − 100) × 0,015 = −0,75.
    expect(e.seuilAvant, 65.0);
    expect(e.seuilApres, closeTo(64.25, 1e-9),
        reason: 'le seuil BAISSE : l\'IA conseillera ce pari plus facilement');
    expect(e.prApres, greaterThan(e.prAvant),
        reason: 'le poids de l\'indice « réussite » augmente');
  }, timeout: delai);

  test('MP-02 — trajectoire si ces paris étaient comptés perdus', () async {
    final e = await jouer(kQuatriemesPetitChamp);
    expect(stat('Simple Placé').tauxReussite, closeTo(0.0, 1e-9));
    // Δ = (50 − 0) × 0,015 = +0,75.
    expect(e.seuilApres, closeTo(65.75, 1e-9),
        reason: 'le seuil MONTE : 1,5 point d\'écart avec MP-01 pour une '
            'seule journée de trois paris');
  }, timeout: delai);

  test('MP-02b — poids d\'indices : seul Δ3 change entre les deux règles',
      () async {
    final e = await jouer(kTroisiemesPetitChamp);
    // MP-01 : favori 3e, confiance 70 → Δ1 = 1 (dans les 3 premiers),
    // Δ2 = 1 (confiance ≥ 65 et rang ≤ 3), Δ3 = 1 (règle historique).
    final historique = PoidsIndices()
      ..mettreAJourDepuisDeltas(
          deltasCriteres: 1, deltasConfiance: 1, deltasReussite: 1);
    expect(e.prApres, closeTo(historique.poidsReussite, 1e-12),
        reason: 'témoin : le chemin réel a bien appliqué Δ3 = 1');
    // Règlement : aucune des trois places n'est payée → Δ3 = 0, Δ1 et Δ2
    // inchangés (ils ne dépendent pas du type de pari).
    final reglement = PoidsIndices()
      ..mettreAJourDepuisDeltas(
          deltasCriteres: 1, deltasConfiance: 1, deltasReussite: 0);
    expect(historique.poidsReussite, closeTo(0.251642, 1e-6));
    expect(reglement.poidsReussite, closeTo(0.244233, 1e-6));
    expect(reglement.poidsReussite, lessThan(0.25),
        reason: 'sous la règle historique le poids de l\'indice « réussite » '
            'MONTE ; selon le règlement il BAISSERAIT');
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

  test('MP-04 — Gagnant+Placé : même écart', () async {
    final e = await jouer(kTroisiemesPetitChamp, type: 'Gagnant+Placé');
    for (final (r, c, _) in kTroisiemesPetitChamp) {
      final p = mem.getPronostic('R${r}C${c}_$kJour')!;
      expect(mem.estBonConseil(p, 'Gagnant+Placé'), isTrue);
      expect(
          estBonConseilPlaceReglementaire(p, 'Gagnant+Placé',
              nbInscrits: nbInscritsConnus(p.courseKey)),
          isFalse,
          reason: 'ni gagnant ni à une place payée : aucun rapport');
    }
    expect(stat('Gagnant+Placé').tauxReussite, closeTo(100.0, 1e-9));
    // Cible 35 %, taux 100 % → Δ = (35 − 100) × 0,015 = −0,975.
    expect(e.seuilApres, closeTo(e.seuilAvant - 0.975, 1e-9));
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

  test('MP-07 — garde : règle protégée intacte, variante non branchée', () {
    final src = File('lib/services/ia_memory_service.dart').readAsStringSync();
    final i = src.indexOf('bool _estBonConseilParType(IaPronostic p, String typePari) {');
    expect(i, greaterThan(0));
    final corps = src.substring(i, i + 700);
    expect(
        corps.contains("case 'Gagnant+Placé':\n"
            "        // Gagné si 1er (gagnant) OU dans le top 3 (placé)\n"
            "        return rang != null && rang <= 3;\n"),
        isTrue);
    expect(
        corps.contains("case 'Simple Placé':\n"
            "        return rang != null && rang <= 3;\n"),
        isTrue);
    for (final f in Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))) {
      if (f.path.endsWith('variante_bon_conseil_place.dart')) continue;
      final t = f.readAsStringSync();
      if (!t.contains('variante_bon_conseil_place.dart')) continue;
      // Seul lecteur admis : l'onglet d'audit en lecture seule.
      expect(f.path, endsWith('ia_tab_verification_gains.dart'),
          reason: 'la variante ne peut être lue que par un outil de mesure, '
              'jamais par un chemin d\'apprentissage (${f.path})');
    }
  });
}
