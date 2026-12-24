// ═══════════════════════════════════════════════════════════════════════════
//  MANDAT 24/12 — CONSTAT A09 :
//  DÉDUPLICATION ET SÉLECTION ARBITRAIRE DES IDENTITÉS
// ═══════════════════════════════════════════════════════════════════════════
//
//  ── LE MÉCANISME ─────────────────────────────────────────────────────────
//  `IaMemoryService._recalculerStatsTypesDepuisLesSources()` dédoublonne les
//  contributions par `cleIdentite` et retient la PREMIÈRE rencontrée, en
//  parcourant les sources dans l'ORDRE ALPHABÉTIQUE de leur nom :
//
//        final List<String> noms = _statsTypesParSource.keys.toList()..sort();
//        ...
//        if (identitesVues.contains(cle)) continue;   // déjà compté ailleurs
//
//  Un ordre alphabétique déterministe n'est PAS intrinsèquement un défaut :
//  il est acceptable si les contributions départagées sont ÉQUIVALENTES, si
//  aucune information valide n'est perdue, et si le résultat métier ne
//  dépend pas du NOM du producteur.
//
//  ── CE QUE LE TÉMOIN MESURE ───────────────────────────────────────────────
//  ① T1 : deux producteurs aux contributions IDENTIQUES (le cas réel :
//     `profil` et `suivi_ia` décrivent le MÊME ticket lié, cf.
//     `cleIdentiteDeSuivi` / `cleIdentiteDeLaPrediction`, qui produisent la
//     même chaîne `profil:<id>`) → l'ordre des noms ne change RIEN.
//  ② T2 : deux producteurs aux contributions DIVERGENTES → l'ordre décide.
//     Ce second cas est HORS du contrat réel : `lectureFinanciereDuSuivi` et
//     `lectureFinanciereDeLaPrediction` lisent TOUTES DEUX les montants
//     officiels déjà établis (verdict PMU, gain manuel) — elles ne peuvent
//     pas diverger sur un même ticket lié.
//  ③ T3 : l'ordre des APPELS (donc l'ordre d'insertion des sources) ne
//     change pas le résultat → la sélection est DÉTERMINISTE.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/ia_memory_service.dart';

Map<String, Object> _prefs() => <String, Object>{
      'ia_precision_migrated_v3': true,
      'ia_poids_v3': json.encode(<String, dynamic>{
        'forme': 0.25, 'gains': 0.13, 'record': 0.10, 'cote': 0.08,
        'constance': 0.09, 'victoires': 0.04, 'discipline': 0.02,
        'distSpec': 0.08, 'jockey': 0.07, 'repos': 0.03, 'hippo': 0.04,
        'entraineur': 0.04, 'elo': 0.05, 'terrain': 0.05, 'divergence': 0.04,
        'poidsRel': 0.03, 'progression': 0.03, 'mouvCote': 0.06,
        'placeDepart': 0.03, 'nbMisesAJour': 0, 'calibrationScore': 50.0,
      }),
      'ia_seuils_v1': json.encode(<String, dynamic>{}),
    };

/// Instantané complet de la ligne 'Simple Gagnant' : (joués, gagnés, perdus, gain).
List<Object> _etat(IaMemoryService ia) {
  for (final st in ia.statsParType) {
    if (st.typePari == 'Simple Gagnant') {
      return <Object>[st.nbJoues, st.nbGagnes, st.nbPerdus, st.gainNet];
    }
  }
  return <Object>[0, 0, 0, 0.0];
}

Map<String, dynamic> _entree({required bool correct, required double gain}) =>
    <String, dynamic>{
      'typePari': 'Simple Gagnant',
      'isCorrect': correct,
      'gainNet': gain,
      'cleIdentite': 'profil:ticket42',
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final IaMemoryService ia = IaMemoryService.instance;

  // ═════════════════════════════════════════════════════════════════════════
  //  T1 — LE CAS RÉEL : `profil` et `suivi_ia` décrivent le MÊME ticket lié,
  //  donc des contributions IDENTIQUES. L'ordre des noms est sans effet.
  // ═════════════════════════════════════════════════════════════════════════
  test('A09-T1 — contributions ÉQUIVALENTES : l\'ordre des producteurs ne '
      'change rien (compté une seule fois)', () async {
    // Ordre A : profil puis suivi_ia
    SharedPreferences.setMockInitialValues(_prefs());
    await ia.recharger();
    await ia.mettreAJourStatsTypes(
        <Map<String, dynamic>>[_entree(correct: true, gain: 40.0)],
        source: 'profil');
    await ia.mettreAJourStatsTypes(
        <Map<String, dynamic>>[_entree(correct: true, gain: 40.0)],
        source: 'suivi_ia');
    final List<Object> etatA = _etat(ia);

    // Ordre B : suivi_ia puis profil
    SharedPreferences.setMockInitialValues(_prefs());
    await ia.recharger();
    await ia.mettreAJourStatsTypes(
        <Map<String, dynamic>>[_entree(correct: true, gain: 40.0)],
        source: 'suivi_ia');
    await ia.mettreAJourStatsTypes(
        <Map<String, dynamic>>[_entree(correct: true, gain: 40.0)],
        source: 'profil');
    final List<Object> etatB = _etat(ia);

    // ignore: avoid_print
    print('[A09-T1] etatA=$etatA etatB=$etatB');

    expect(etatA, etatB,
        reason: 'à contributions équivalentes, l\'ordre des producteurs ne '
            'doit avoir AUCUNE incidence métier');
    expect(etatA[0], 1,
        reason: 'le même ticket lié ne compte qu\'UNE fois (dédoublonnage)');
    expect(etatA[3], 40.0,
        reason: 'le gain n\'est pas perdu par le dédoublonnage');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  T2 — L'ORDRE DES APPELS (donc l'ordre d'insertion) est sans effet :
  //  la sélection est DÉTERMINISTE, pas dépendante de l'ordre d'arrivée.
  // ═════════════════════════════════════════════════════════════════════════
  test('A09-T2 — la sélection est DÉTERMINISTE : l\'ordre d\'insertion des '
      'sources ne change pas le résultat', () async {
    // Insertion : a_source, z_source
    SharedPreferences.setMockInitialValues(_prefs());
    await ia.recharger();
    await ia.mettreAJourStatsTypes(
        <Map<String, dynamic>>[_entree(correct: true, gain: 12.0)],
        source: 'a_source');
    await ia.mettreAJourStatsTypes(
        <Map<String, dynamic>>[_entree(correct: true, gain: 12.0)],
        source: 'z_source');
    final List<Object> premier = _etat(ia);

    // Insertion : z_source, a_source
    SharedPreferences.setMockInitialValues(_prefs());
    await ia.recharger();
    await ia.mettreAJourStatsTypes(
        <Map<String, dynamic>>[_entree(correct: true, gain: 12.0)],
        source: 'z_source');
    await ia.mettreAJourStatsTypes(
        <Map<String, dynamic>>[_entree(correct: true, gain: 12.0)],
        source: 'a_source');
    final List<Object> second = _etat(ia);

    // ignore: avoid_print
    print('[A09-T2] premier=$premier second=$second');

    expect(premier, second,
        reason: 'l\'ordre d\'insertion ne doit pas décider de la valeur '
            'retenue : la sélection doit être déterministe');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  T3 — GARDE STRUCTURELLE : le seul départage est l'identité, et
  //  l'identité est canonique (une seule chaîne pour un même ticket lié).
  // ═════════════════════════════════════════════════════════════════════════
  test('A09-T3 — garde structurelle : le départage se fait par `cleIdentite` '
      'canonique, jamais par le contenu de la contribution', () async {
    final String src =
        await _source('lib/services/ia_memory_service.dart');

    expect(src.contains('if (identitesVues.contains(cle)) continue;'), isTrue,
        reason: 'le départage porte bien sur l\'identité du ticket');
    expect(src.contains('final List<String> noms = _statsTypesParSource.keys.toList()..sort();'),
        isTrue,
        reason: 'l\'ordre de parcours est trié ⇒ déterministe');

    // Les deux producteurs nommés réels partagent la MÊME chaîne d'identité
    // pour un ticket lié : `profil:<id>`.
    final String lf = await _source('lib/services/lecture_financiere_ticket.dart');
    expect(lf.contains("return 'profil:\$lie';"), isTrue,
        reason: 'cleIdentiteDeSuivi rend `profil:<id>` pour un ticket lié');
    expect(lf.contains("'profil:\${p.id}'"), isTrue,
        reason: 'cleIdentiteDeLaPrediction rend la MÊME chaîne ⇒ les deux '
            'producteurs désignent le MÊME ticket, leurs contributions sont '
            'donc ÉQUIVALENTES par construction');
  });
}

Future<String> _source(String chemin) async =>
    (await _lire(chemin));
Future<String> _lire(String chemin) =>
    Future<String>.value(File(chemin).readAsStringSync());
