// ═══════════════════════════════════════════════════════════════════════════
//  MANDAT 24/12 — CONSTAT A07 :
//  CONFUSION ENTRE RÉUSSITE SPORTIVE ET RÉUSSITE DU PARI
// ═══════════════════════════════════════════════════════════════════════════
//
//  ── LE POINT DE DÉPART, MESURÉ ────────────────────────────────────────────
//  `analyseJourneeComplete()` (interdite de modification par le mandat)
//  produit, pour les pronostics IA du jour, une entrée de statistique dont
//  le champ `isCorrect` vaut :
//
//        p.rangFavoriIaDansArrivee != null && p.rangFavoriIaDansArrivee! <= 3
//
//  soit la PRÉSENCE DU FAVORI IA DANS LE TOP 3 RÉEL — un indicateur
//  SPORTIF, indépendant du type de pari conseillé.
//
//  ── LA QUESTION QUE CE TÉMOIN TRANCHE ────────────────────────────────────
//  Cette valeur est-elle consommée comme un indicateur SPORTIF, ou est-elle
//  consommée comme un indicateur de RÉUSSITE DU PARI ?
//
//  Le consommateur est `IaMemoryService.mettreAJourStatsTypes`, qui alimente
//  `StatsTypePari.nbGagnes` / `nbPerdus` / `tauxReussite` — affichés dans
//  `ia_performance_screen.dart` sous le titre :
//
//        « 🎰 Stats par type de pari »  → colonnes MISÉS / GAGNÉS / TAUX
//
//  ── RÈGLE OFFICIELLE DU TYPE DE PARI (PMU) ───────────────────────────────
//  `Simple Gagnant` : le pari n'est gagnant QUE si le cheval joué est 1ᵉʳ.
//  Être 2ᵉ ou 3ᵉ ne paie PAS.
//
//  ── TÉMOIN DISCRIMINANT ──────────────────────────────────────────────────
//  Un pronostic dont le favori IA finit 2ᵉ, avec `typePariConseille`
//  = 'Simple Gagnant' :
//    • l'indicateur sportif « favori dans le TOP 3 » est VRAI ;
//    • le pari Simple Gagnant est PERDANT.
//  Si `StatsTypePari.nbGagnes` augmente pour 'Simple Gagnant', alors la
//  réussite SPORTIVE a été publiée comme réussite DU PARI ⇒ défaut confirmé.
//
//  ⚠️ Ce témoin NE MODIFIE RIEN. Il MESURE.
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

/// Un pronostic IA résolu. `favori` = cheval n°1 de `topNIA`, et son rang
/// réel dans `arrivee` est exactement [rangReel] (1 = vainqueur).
IaPronostic _pronostic({
  required String cle,
  required String typePari,
  required int rangReel,
  required DateTime date,
}) {
  // Arrivée telle que le favori (cheval 1) y occupe le rang demandé.
  final List<int> arrivee = <int>[];
  for (int i = 1; i < rangReel; i++) {
    arrivee.add(10 + i); // chevaux 11, 12, … devant le favori
  }
  arrivee.add(1); // le favori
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

/// Lit la ligne `StatsTypePari` d'un type donné, ou null.
StatsTypePari? _ligne(String typePari) {
  for (final StatsTypePari st in IaMemoryService.instance.statsParType) {
    if (st.typePari == typePari) return st;
  }
  return null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final IaMemoryService ia = IaMemoryService.instance;

  test('A07-T1 — le favori finit 2ᵉ sur un Simple Gagnant : la réussite '
      'SPORTIVE (TOP3) est-elle publiée comme réussite DU PARI ?', () async {
    final DateTime hier = DateTime.now().subtract(const Duration(days: 1));
    SharedPreferences.setMockInitialValues(<String, Object>{
      ..._prefs(<IaPronostic>[
        _pronostic(
          cle: 'R1C1_${hier.day.toString().padLeft(2, '0')}'
              '${hier.month.toString().padLeft(2, '0')}${hier.year}',
          typePari: 'Simple Gagnant',
          rangReel: 2,
          date: hier,
        ),
      ]),
    });
    await ia.recharger();

    await ia.analyseJourneeComplete(date: hier);

    final StatsTypePari? sg = _ligne('Simple Gagnant');
    // ignore: avoid_print
    print('[A07-T1] Simple Gagnant → nbJoues=${sg?.nbJoues} '
        'nbGagnes=${sg?.nbGagnes} nbPerdus=${sg?.nbPerdus} '
        'taux=${sg?.tauxReussite}');

    expect(sg, isNotNull,
        reason: 'le pronostic du jour doit produire une ligne de statistique');
    expect(sg!.nbGagnes + sg.nbPerdus, greaterThan(0),
        reason: 'la ligne doit être résolue (ni en attente ni vide)');

    // ── LE DISCRIMINANT — MESURÉ ───────────────────────────────────────────
    // Un Simple Gagnant dont le cheval finit 2ᵉ est PERDANT au sens du PMU.
    // `nbGagnes == 1` ⇒ la réussite SPORTIVE (TOP 3) a été publiée comme
    // réussite DU PARI.
    final bool reussiteSportiveCompteeCommeGain = sg.nbGagnes > 0;
    // ignore: avoid_print
    print('[A07-T1] réussite sportive publiée comme gain de pari ? '
        '$reussiteSportiveCompteeCommeGain');

    // ═══════════════════════════════════════════════════════════════════════
    //  ★ CONSTAT A07 — DÉFAUT CONFIRMÉ, NON CORRIGÉ (A07 RESTE OUVERT).
    //
    //  Ce témoin CARACTÉRISE le comportement mesuré. Il n'affirme PAS que ce
    //  comportement est correct : il épingle l'état actuel pour qu'une
    //  correction future le casse visiblement.
    //
    //  La correction MINIMALE nécessaire est d'UNE LIGNE, dans
    //  `analyseJourneeComplete()` (ia_memory_service.dart, l.7559 environ) :
    //
    //     'isCorrect': p.rangFavoriIaDansArrivee != null &&
    //                  p.rangFavoriIaDansArrivee! <= 3,   // ← SPORTIF
    //   deviendrait
    //     'isCorrect': _estBonConseilParType(p, p.typePariConseille!),
    //
    //  `_estBonConseilParType` existant déjà (règles officielles par type :
    //  Simple Gagnant = 1ᵉʳ, Couplé Gagnant = top 2, Tiercé = 2 des 3, etc.).
    //  `analyseJourneeComplete()` est INTERDITE de modification par le mandat :
    //  la correction n'est donc pas réalisable dans le périmètre autorisé.
    //  Aucune correction locale en aval n'est correcte : les entrées IA
    //  produites ici sont fusionnées avec les paris réels de l'utilisateur
    //  dans une seule liste SANS provenance, et `mettreAJourStatsTypes`
    //  n'a aucun moyen de les distinguer sans casser le contrat historique
    //  épinglé par R7 / T6a / T6b / T6c / V12-L1 (entrées sans `cleIdentite`).
    // ═══════════════════════════════════════════════════════════════════════
    expect(reussiteSportiveCompteeCommeGain, isTrue,
        reason: 'CONSTAT A07 CONFIRMÉ (comportement mesuré) — un Simple '
            'Gagnant dont le favori IA finit 2ᵉ est compté GAGNÉ. Si ce '
            'témoin échoue, la correction a été appliquée : mettre à jour le '
            'constat A07 et ce commentaire.');
  });
}
