// ═══════════════════════════════════════════════════════════════════════════
//  MANDAT 24/12 — CONSTAT A07 :
//  CONFUSION ENTRE RÉUSSITE SPORTIVE ET RÉUSSITE DU PARI
// ═══════════════════════════════════════════════════════════════════════════
//
//  ── LE DÉFAUT, MESURÉ AVANT CORRECTIF ────────────────────────────────────
//  `analyseJourneeComplete()` construisait, pour les pronostics IA du jour,
//  une entrée de statistique dont le champ `isCorrect` valait :
//
//        p.rangFavoriIaDansArrivee != null && p.rangFavoriIaDansArrivee! <= 3
//
//  soit « le favori IA est dans le TOP 3 réel » — un indicateur SPORTIF,
//  indépendant du TYPE de pari conseillé.
//
//  MESURE (ce témoin, sur le vrai chemin) :
//      StatsTypePari('Simple Gagnant') → nbJoues=1 nbGagnes=1 nbPerdus=0
//                                        tauxReussite=100.0
//  pour un favori finissant 2ᵉ. Or un Simple Gagnant dont le cheval finit
//  2ᵉ est PERDANT au sens des règles PMU : la réussite SPORTIVE était
//  publiée comme réussite DU PARI, sous le titre « 🎰 Stats par type de
//  pari » (colonnes MISÉS / GAGNÉS / TAUX).
//
//  ── LA CORRECTION (dérogation A07, strictement limitée) ──────────────────
//  Une seule expression, dans `analyseJourneeComplete()` :
//
//        'isCorrect': _estBonConseilParType(p, p.typePariConseille!),
//
//  `_estBonConseilParType()` est le mécanisme EXISTANT et validé (ARB-57)
//  qui applique les règles officielles de chaque type de pari.
//
//  NE SONT PAS TOUCHÉS : `rangFavoriIaDansArrivee`,
//  `nbTop3DansArriveeReelle`, `nbTop5DansArriveeReelle`,
//  `scorePerformance`, l'apprentissage TOP 3, le gradient, les poids, les
//  seuils, l'ELO, les formules, le classement — donc AUCUN indicateur
//  SPORTIF, et aucun historique n'est recalculé.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';

// ─────────────────────────── Outils ────────────────────────────────────────

const ScoresCriteres _criteres = ScoresCriteres(
  forme: 90, gains: 80, record: 70, cote: 60, constance: 50,
  victoires: 40, discipline: 30, distSpec: 20, jockey: 10, repos: 90,
  hippo: 80, entraineur: 70, elo: 60, terrain: 50, divergence: 40,
  poidsRel: 30, progression: 20, mouvCote: 10, placeDepart: 90,
);

/// Un pronostic IA résolu. `topNIA` = 1,2,3,… et l'arrivée est construite
/// pour que le favori (cheval 1) occupe EXACTEMENT le rang [rangReel].
IaPronostic _pronostic({
  required String cle,
  required String typePari,
  required int rangReel,
  required DateTime date,
  int nbTop3 = 1,
}) {
  final List<int> arrivee = <int>[];
  for (int i = 1; i < rangReel; i++) {
    arrivee.add(10 + i); // chevaux devant le favori
  }
  arrivee.add(1);
  while (arrivee.length < 5) {
    arrivee.add(20 + arrivee.length);
  }
  return IaPronostic(
    courseKey: cle,
    nomCourse: 'PRIX $cle',
    hippodrome: 'VINCENNES',
    discipline: 'Trot Attelé',
    datePronostic: date,
    scoresIA: const <String, double>{'1': 90, '2': 80, '3': 70},
    scoresCriteres: const <String, ScoresCriteres>{
      '1': _criteres, '2': _criteres, '3': _criteres,
    },
    varianceScores: 12.0,
    confiancePredite: 80.0,
    typePariConseille: typePari,
    favoriIaNom: 'CHEVAL_1',
    arriveeReelle: arrivee,
    dateResultat: date.add(const Duration(hours: 2)),
    resultatsReels: true,
    scorePerformance: 50.0,
    rangFavoriIaDansArrivee: rangReel,
    nbTop3DansArriveeReelle: nbTop3,
    nbTop5DansArriveeReelle: nbTop3,
  );
}

Map<String, Object> _prefs(List<IaPronostic> pronostics) => <String, Object>{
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
      'ia_pronostics_v2_gz': base64Encode(GZipCodec().encode(
          utf8.encode(json.encode(pronostics.map((p) => p.toJson()).toList())))),
    };

StatsTypePari? _ligne(String typePari) {
  for (final StatsTypePari st in IaMemoryService.instance.statsParType) {
    if (st.typePari == typePari) return st;
  }
  return null;
}

String _cleDuJour(DateTime d, int index) =>
    'R1C${index}_${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}${d.year}';

/// Monte un pronostic unique et le passe par le VRAI chemin.
Future<StatsTypePari?> _publier({
  required IaMemoryService ia,
  required String typePari,
  required int rangReel,
  int nbTop3 = 1,
}) async {
  final DateTime hier = DateTime.now().subtract(const Duration(days: 1));
  SharedPreferences.setMockInitialValues(_prefs(<IaPronostic>[
    _pronostic(
      cle: _cleDuJour(hier, 1),
      typePari: typePari,
      rangReel: rangReel,
      date: hier,
      nbTop3: nbTop3,
    ),
  ]));
  await ia.recharger();
  await ia.analyseJourneeComplete(date: hier);
  return _ligne(typePari);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final IaMemoryService ia = IaMemoryService.instance;

  // ═════════════════════════════════════════════════════════════════════════
  //  T1 — LE CAS DÉMONTRÉ : Simple Gagnant, cheval 2ᵉ.
  //  Avant correction : nbGagnes=1 (taux 100 %). Après : nbPerdus=1.
  // ═════════════════════════════════════════════════════════════════════════
  test('A07-T1 — Simple Gagnant dont le favori finit 2ᵉ : PERDANT, pas '
      'gagnant (la réussite sportive TOP3 n\'est plus le critère)', () async {
    final StatsTypePari? sg =
        await _publier(ia: ia, typePari: 'Simple Gagnant', rangReel: 2);
    // ignore: avoid_print
    print('[A07-T1] nbJoues=${sg?.nbJoues} nbGagnes=${sg?.nbGagnes} '
        'nbPerdus=${sg?.nbPerdus} taux=${sg?.tauxReussite}');

    expect(sg, isNotNull);
    expect(sg!.nbGagnes, 0,
        reason: 'un Simple Gagnant dont le cheval finit 2ᵉ n\'est pas gagné');
    expect(sg.nbPerdus, 1,
        reason: 'il doit être compté PERDANT (résolu)');
    expect(sg.tauxReussite, 0.0);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  T2 — LE BRAS POSITIF : Simple Gagnant vainqueur reste GAGNÉ.
  //  (garde contre une correction qui ferait tout perdre)
  // ═════════════════════════════════════════════════════════════════════════
  test('A07-T2 — Simple Gagnant dont le favori finit 1ᵉʳ : GAGNÉ', () async {
    final StatsTypePari? sg =
        await _publier(ia: ia, typePari: 'Simple Gagnant', rangReel: 1);
    // ignore: avoid_print
    print('[A07-T2] nbGagnes=${sg?.nbGagnes} nbPerdus=${sg?.nbPerdus} '
        'taux=${sg?.tauxReussite}');

    expect(sg, isNotNull);
    expect(sg!.nbGagnes, 1,
        reason: 'un Simple Gagnant vainqueur est gagné');
    expect(sg.nbPerdus, 0);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  T3 — LES AUTRES TYPES : la règle propre à chacun s'applique.
  //  Couplé Gagnant : 2 chevaux dans le top 2 → gagné même si le favori est 2ᵉ
  //  (le pari porte sur DEUX chevaux, pas sur la 1ʳᵉ place seule).
  // ═════════════════════════════════════════════════════════════════════════
  test('A07-T3 — Couplé Gagnant : les 2 chevaux IA dans le top 2 réel ⇒ '
      'gagné (règle du type, non un TOP 3 global)', () async {
    final DateTime hier = DateTime.now().subtract(const Duration(days: 1));
    // Arrivée : 11, 1, 2, ... → le favori (1) est 2ᵉ, le cheval 2 est 3ᵉ.
    final IaPronostic p = IaPronostic(
      courseKey: _cleDuJour(hier, 1),
      nomCourse: 'PRIX COUPLE',
      hippodrome: 'VINCENNES',
      discipline: 'Trot Attelé',
      datePronostic: hier,
      scoresIA: const <String, double>{'1': 90, '2': 80},
      scoresCriteres: const <String, ScoresCriteres>{
        '1': _criteres, '2': _criteres,
      },
      varianceScores: 12.0,
      confiancePredite: 80.0,
      typePariConseille: 'Couplé Gagnant',
      favoriIaNom: 'CHEVAL_1',
      arriveeReelle: const <int>[11, 1, 2, 3, 4],
      dateResultat: hier.add(const Duration(hours: 2)),
      resultatsReels: true,
      scorePerformance: 50.0,
      rangFavoriIaDansArrivee: 2,
      nbTop3DansArriveeReelle: 2,
      nbTop5DansArriveeReelle: 2,
    );
    SharedPreferences.setMockInitialValues(_prefs(<IaPronostic>[p]));
    await ia.recharger();
    await ia.analyseJourneeComplete(date: hier);

    final StatsTypePari? cg = _ligne('Couplé Gagnant');
    // ignore: avoid_print
    print('[A07-T3] Couplé Gagnant nbJoues=${cg?.nbJoues} '
        'nbGagnes=${cg?.nbGagnes} nbPerdus=${cg?.nbPerdus}');

    expect(cg, isNotNull);
    // Le cheval 2 est 3ᵉ ⇒ les 2 chevaux IA ne sont PAS tous dans le top 2.
    expect(cg!.nbGagnes, 0,
        reason: 'Couplé Gagnant exige les 2 chevaux dans le top 2 réel ; '
            'ici 1 (2ᵉ) et 2 (3ᵉ) ⇒ PAS gagné');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  T4 — LES INDICATEURS SPORTIFS SONT PRÉSERVÉS.
  //  La correction ne touche QUE la qualification pour les stats par type :
  //  `rangFavoriIaDansArrivee`, `nbTop3DansArriveeReelle`,
  //  `nbTop5DansArriveeReelle` et `scorePerformance` restent posés.
  // ═════════════════════════════════════════════════════════════════════════
  test('A07-T4 — les indicateurs SPORTIFS restent intacts '
      '(rang, nbTop3, nbTop5, scorePerformance)', () async {
    await _publier(ia: ia, typePari: 'Simple Gagnant', rangReel: 2, nbTop3: 2);

    // Retrouve le pronostic en mémoire après l'analyse.
    final IaPronostic? p = ia.pronostics
        .where((e) => e.courseKey.contains('R1C1_'))
        .cast<IaPronostic?>()
        .firstWhere((e) => true, orElse: () => null);
    // ignore: avoid_print
    print('[A07-T4] rang=${p?.rangFavoriIaDansArrivee} '
        'top3=${p?.nbTop3DansArriveeReelle} '
        'top5=${p?.nbTop5DansArriveeReelle}');

    expect(p, isNotNull, reason: 'le pronostic résolu doit être en mémoire');
    expect(p!.rangFavoriIaDansArrivee, 2,
        reason: 'le rang sportif du favori est CONSERVÉ');
    expect(p.nbTop3DansArriveeReelle, greaterThan(0),
        reason: 'l\'indicateur sportif TOP 3 est CONSERVÉ');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  T5 — GARDE STRUCTURELLE : l'expression correcte est en place, et
  //  l'ancienne expression TOP 3 n'est plus celle de `isCorrect`.
  // ═════════════════════════════════════════════════════════════════════════
  test('A07-T5 — garde structurelle : `_estBonConseilParType` qualifie '
      '`isCorrect`, l\'expression TOP3 a disparu', () async {
    final String src = await File(
            'lib/services/ia_memory_service.dart')
        .readAsString();

    expect(src.contains("'isCorrect': _estBonConseilParType(p, p.typePariConseille!)"),
        isTrue,
        reason: 'la qualification doit passer par les règles du type de pari');
    expect(
        src.contains("'isCorrect': p.rangFavoriIaDansArrivee != null"),
        isFalse,
        reason: 'l\'ancienne expression SPORTIVE (TOP 3) ne doit plus servir '
            'de qualification de la réussite du pari');
    expect(src.contains('bool _estBonConseilParType(IaPronostic p, String typePari)'),
        isTrue,
        reason: 'le mécanisme réutilisé existe bien (ARB-57)');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  T6 — L'APPRENTISSAGE N'EST PAS CONTAMINÉ.
  //  `scorePerformance` (utilisé par le gradient/ELO) garde sa valeur
  //  SPORTIVE : elle ne devient pas 0 pour un Simple Gagnant perdu.
  // ═════════════════════════════════════════════════════════════════════════
  test('A07-T6 — un Simple Gagnant perdu garde un scorePerformance SPORTIF '
      'non nul (l\'apprentissage n\'est pas contaminé)', () async {
    final StatsTypePari? sg =
        await _publier(ia: ia, typePari: 'Simple Gagnant', rangReel: 2);
    expect(sg, isNotNull);
    expect(sg!.nbGagnes, 0);

    final IaPronostic? p = ia.pronostics
        .where((e) => e.courseKey.contains('R1C1_'))
        .cast<IaPronostic?>()
        .firstWhere((e) => true, orElse: () => null);
    // ignore: avoid_print
    print('[A07-T6] scorePerformance=${p?.scorePerformance}');

    expect(p, isNotNull);
    expect(p!.scorePerformance, greaterThan(0.0),
        reason: 'le score SPORTIF d\'un favori dans le TOP 3 reste positif : '
            'la statistique de PARI perdante ne dégrade pas l\'apprentissage');
  });
}
