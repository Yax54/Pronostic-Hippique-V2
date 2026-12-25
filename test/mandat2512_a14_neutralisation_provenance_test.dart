// ═══════════════════════════════════════════════════════════════════════════
//  AUDIT 25/12/2026 — CONSTAT A14, ARBITRAGE §3
//  EXPLOITATION EFFECTIVE DE LA PROVENANCE DU CRITÈRE R
//
//  ── LE DÉFAUT MESURÉ AVANT CORRECTION ───────────────────────────────────
//  La déclaration `temporellementInadmissible` ne suffisait PAS : la valeur
//  brute de 90,0 continuait d'influencer le calcul comme une observation
//  admissible. `_calculerScoreBrutEtCriteres` lisait `p.scoreMouvementCote`
//  sans regarder la provenance.
//
//  [MESURÉ — SONDE 5, 25/12/2026] `scoresBrutsV6` rendait
//      · 61,94212097024857 pour un critère R `temporellementInadmissible` à 90,0
//      · 61,94212097024857 pour un 90,0 `observee`  (IDENTIQUE)
//      · 61,733179255016736 pour le neutre 50,0    (DIFFÉRENT)
//  Un `temporellementInadmissible` pesait donc exactement comme une
//  observation admissible.
//
//  ── CE QUE CE FICHIER DÉMONTRE APRÈS CORRECTION ──────────────────────────
//  N1  `temporellementInadmissible` ⇒ la contribution au composite est ÉGALE
//      à celle du neutre 50,0 (écart nul, mesuré à 1e-12).
//  N2  une observation RÉELLEMENT ADMISSIBLE conserve son effet : le composite
//      d'un 90,0 `observee` DIFFÈRE de celui du neutre, et précisément de
//      `poidsEffectif(mouvCote) × 40`.
//  N3  la valeur BRUTE est conservée pour la traçabilité (`scoreMouvementCote`
//      reste 90,0 ; `ScoresCriteres.mouvCote` reste 90,0).
//  N4  `indetermine` / `absente` / `substitutNeutre` / `neutreCalculee` ne
//      sont PAS neutralisés (seul `temporellementInadmissible` l'est).
//  N5  les DEUX méthodes du moteur alimentent la provenance, et la chaîne
//      complète (provenance → valeur utilisée) est branchée aux deux endroits.
//  N6  les classements (scores normalisés) ne subissent aucun effet indu.
//  N7  gardes structurelles : barème, poids, composite, fenêtre INCHANGÉS.
//
//  ⚠️ Aucune modification du barème `MouvementCote.scoreIA`, du poids
//     `mouvCote`, de la formule composite, de la normalisation, ni des sept
//     seuils D4.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/cote_tracker_service.dart';
import 'package:pronostic_hippique/services/disponibilite_mouvement_r.dart';
import 'package:pronostic_hippique/services/elo_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/services/recherche/score_brut_v6.dart';

ZtPartant _p(int n) => ZtPartant(
      numero: '$n',
      nom: 'CHEVAL_$n',
      driver: 'D$n',
      entraineur: 'E$n',
      proprietaire: 'P$n',
      gains: '${1000 * n}',
      record: '1\'10"${n % 10}',
      musique: '1a2a3a${(n % 5) + 1}a',
      cote: '${3.0 + n}',
      ageSexe: '5 M',
      poids: 57.0 + n,
      placeDepartInt: n,
      joursRepos: 10 + n,
      hippodromeActuel: 'VINCENNES',
      statsJockeyCsv: 'J$n|15|40|12',
      statsHippodromeCsv: 'V|20|45|15',
      statsEntraineurCsv: 'E$n|12|33|8',
      eloRating: 1500.0 + n * 12.0,
      eloNbCourses: 18,
      eloVariationMois: 3.0,
      statsTerrainCsv: 'bon|6|2|4',
      gainsDernierAn: n * 5000,
    );

ZtCourse _course(List<ZtPartant> partants) => ZtCourse(
      numCourse: 3,
      anchor: 'R1C3',
      nom: 'PRIX_A14_PROV',
      heure: '14:15',
      distance: '2700',
      prix: '50000',
      type: 'Trot Attelé',
      piste: 'Sable',
      categorie: 'D',
      isQuinte: true,
      pronosticZt: const <int>[1, 2, 3, 4],
      partants: partants,
      dateStr: '22112026',
    );

/// Construit un champ identique à `base`, où SEUL le critère R change de
/// valeur brute et de provenance.
List<ZtPartant> _champ(
  List<ZtPartant> base, {
  required double brut,
  required DisponibiliteMouvementR? provenance,
}) =>
    <ZtPartant>[
      for (final p in base)
        p.copyWith(scoreMouvementCote: brut)
          ..disponibiliteMouvementR = provenance,
    ];

Future<void> _purger() async {
  CoteTrackerService.instance.arreter();
  await CoteTrackerService.instance.viderCachePourResetComplet();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    EloService.instance.viderMemoirePourResetComplet();
    await _purger();
  });

  tearDown(() async {
    await _purger();
  });

  // ── N1 ────────────────────────────────────────────────────────────────
  test('N1 — un critère R `temporellementInadmissible` ne pèse PAS plus qu\'un '
      'neutre dans le score composite', () {
    final base = <ZtPartant>[for (var n = 1; n <= 4; n++) _p(n)];

    final champNeutre = _champ(base,
        brut: 50.0, provenance: DisponibiliteMouvementR.absente);
    final champInadmissible = _champ(base,
        brut: 90.0, provenance: DisponibiliteMouvementR.temporellementInadmissible);

    final sNeutre = scoresBrutsV6(_course(champNeutre)).scores;
    final sInadm = scoresBrutsV6(_course(champInadmissible)).scores;

    for (final n in <String>['1', '2', '3', '4']) {
      expect(sInadm[n], closeTo(sNeutre[n]!, 1e-12),
          reason: '★ N°$n : la CONTRIBUTION de la donnée inadmissible doit ' 'être celle du neutre 50,0. AVANT correction, un 90,0 ' '`temporellementInadmissible` pesait EXACTEMENT comme un 90,0 ' '`observee` (mesuré : 61,94212097024857 contre ' '61,733179255016736 pour le neutre). ' 'neutre=${sNeutre[n]} inadmissible=${sInadm[n]}');
    }
  });

  // ── N2 ────────────────────────────────────────────────────────────────
  test('N2 — une observation RÉELLEMENT ADMISSIBLE conserve son effet, et son '
      'ampleur exacte', () {
    final base = <ZtPartant>[for (var n = 1; n <= 4; n++) _p(n)];
    final champNeutre = _champ(base,
        brut: 50.0, provenance: DisponibiliteMouvementR.absente);
    final champAdmissible = _champ(base,
        brut: 90.0, provenance: DisponibiliteMouvementR.observee);

    final v6Neutre = scoresBrutsV6(_course(champNeutre));
    final v6Adm = scoresBrutsV6(_course(champAdmissible));

    final double wEff = v6Adm.poidsProjetes['mouvCote']!;
    expect(wEff, isNot(equals(0.06)),
        reason: 'PRÉMISSE : le poids du critère R est le poids PROJETÉ V6, ' 'jamais la table brute 0,06 — sans quoi la dérivation ci-dessous ' 'ne prouverait rien.');

    for (final n in <String>['1', '2', '3', '4']) {
      final double ecart = v6Adm.scores[n]! - v6Neutre.scores[n]!;
      expect(ecart, isNot(closeTo(0.0, 1e-12)),
          reason: '★ N°$n : une observation admissible DOIT peser. Un écart ' 'nul signifierait que la neutralisation a débordé sur les ' 'observations légitimes.');
      expect(ecart, closeTo(wEff * (90.0 - 50.0), 1e-9),
          reason: '★ N°$n : l\'écart doit être EXACTEMENT poids effectif R × ' 'écart de score ($wEff × 40), et rien d\'autre. ' 'Mesuré $ecart.');
    }
  });

  // ── N3 ────────────────────────────────────────────────────────────────
  test('N3 — la valeur BRUTE est conservée pour la traçabilité ; c\'est la '
      'CONTRIBUTION qui est neutralisée', () {
    final base = <ZtPartant>[for (var n = 1; n <= 4; n++) _p(n)];
    final champInadmissible = _champ(base,
        brut: 90.0, provenance: DisponibiliteMouvementR.temporellementInadmissible);

    for (final p in champInadmissible) {
      // La mesure reste : on n'efface pas une observation, on refuse de
      // l'utiliser dans une analyse pour laquelle elle est inadmissible.
      expect(p.scoreMouvementCote, 90.0,
          reason: 'la valeur BRUTE observée est conservée');
      expect(p.disponibiliteMouvementR,
          DisponibiliteMouvementR.temporellementInadmissible,
          reason: 'la PROVENANCE est conservée');
      expect(p.scoreMouvementCoteUtilise, 50.0,
          reason: '★ la VALEUR EFFECTIVEMENT UTILISÉE est la neutre 50,0');
    }

    // ── LA NOTE QUI ENTRE DANS LES CALCULS PORTE LA VALEUR UTILISÉE ───────
    //
    //   Défaut RÉSIDUEL démontré par N1/N6 : neutraliser la seule contribution
    //   du composite ne suffisait pas, car la chaîne D4 (`scoresBrutsV6`) relit
    //   les 19 notes (`Σ w·note`) et NON le composite. La note doit donc porter
    //   la valeur effectivement utilisée. La MESURE brute reste sur le partant
    //   (`scoreMouvementCote`) avec sa provenance — les deux canaux de
    //   traçabilité — ce que les assertions ci-dessus viennent de vérifier.
    final criteres = IaPronosticEngine.extraireScoresCriteres(
        _course(champInadmissible));
    for (final n in <String>['1', '2', '3', '4']) {
      expect(criteres[n]!.mouvCote, 50.0,
          reason: '★ N°$n : la NOTE entrant dans les calculs est la valeur '
              'EFFECTIVEMENT UTILISÉE (neutre 50,0), sinon la chaîne D4 '
              'repèserait la donnée inadmissible. La mesure brute reste sur '
              'le partant (assertions ci-dessus).');
    }

    // ...et la même note, pour une observation ADMISSIBLE, vaut bien 90,0 :
    // la neutralisation ne déborde pas.
    final champAdmissible = _champ(base,
        brut: 90.0, provenance: DisponibiliteMouvementR.observee);
    final criteresAdm = IaPronosticEngine.extraireScoresCriteres(
        _course(champAdmissible));
    for (final n in <String>['1', '2', '3', '4']) {
      expect(criteresAdm[n]!.mouvCote, 90.0,
          reason: '★ N°$n : CONTRE-ÉPREUVE — une observation admissible garde '
              'sa note intacte (90,0).');
    }
  });

  // ── N4 ────────────────────────────────────────────────────────────────
  test('N4 — seul `temporellementInadmissible` est neutralisé ; les quatre '
      'autres provenances gardent leur valeur', () {
    final base = <ZtPartant>[for (var n = 1; n <= 4; n++) _p(n)];
    final parProvenance = <DisponibiliteMouvementR, double>{
      DisponibiliteMouvementR.observee: 90.0,
      DisponibiliteMouvementR.neutreCalculee: 50.0,
      DisponibiliteMouvementR.substitutNeutre: 80.0,
      DisponibiliteMouvementR.absente: 80.0,
    };

    parProvenance.forEach((DisponibiliteMouvementR prov, double brut) {
      final champ = _champ(base, brut: brut, provenance: prov);
      expect(champ.first.scoreMouvementCoteUtilise, brut,
          reason: '★ `$prov` ne doit PAS être neutralisée : elle porte sa ' 'propre valeur ($brut). Seule `temporellementInadmissible` ' 'l\'est.');
    });

    // ...et celle qui l'est, l'est.
    final inadm = _champ(base,
        brut: 90.0, provenance: DisponibiliteMouvementR.temporellementInadmissible);
    expect(inadm.first.scoreMouvementCoteUtilise, 50.0);

    // Provenance non déclarée : comportement historique, aucune neutralisation
    // inventée.
    final nonDeclare = _champ(base, brut: 90.0, provenance: null);
    expect(nonDeclare.first.scoreMouvementCoteUtilise, 90.0,
        reason: 'sans provenance déclarée, on ne présume RIEN : la valeur est ' 'utilisée telle quelle (comportement historique).');
  });

  // ── N5 ────────────────────────────────────────────────────────────────
  test('N5 — la neutralisation est branchée dans la chaîne réelle des DEUX '
      'méthodes du moteur', () async {
    // Course dans la fenêtre des 30 min (horloge réelle), pour que
    // `estDansFenetre` soit vrai et que `_origineMouvementR` puisse déclarer.
    final maintenant = DateTime.now();
    final depart = maintenant.add(const Duration(minutes: 20));
    final dateJour = '${depart.day.toString().padLeft(2, '0')}'
        '${depart.month.toString().padLeft(2, '0')}'
        '${depart.year}';
    final heure = '${depart.hour.toString().padLeft(2, '0')}:'
        '${depart.minute.toString().padLeft(2, '0')}';
    final course = ZtCourse(
      numCourse: 3,
      anchor: 'R1C3',
      nom: 'PRIX_A14_CHAINE',
      heure: heure,
      distance: '2700',
      prix: '50000',
      type: 'Trot Attelé',
      piste: 'Sable',
      categorie: 'D',
      isQuinte: true,
      pronosticZt: const <int>[1, 2, 3, 4],
      partants: <ZtPartant>[for (var n = 1; n <= 4; n++) _p(n)],
      dateStr: dateJour,
    );
    expect(CoteTrackerService.instance.estDansFenetre(course), isTrue,
        reason: 'PRÉMISSE : sans fenêtre ouverte, la chaîne ne déclarerait ' 'rien et le témoin serait creux.');

    // Preuve acquise à T−4 : dans la fenêtre de 30 min, mais APRÈS le verrou
    // T−10 ⇒ `temporellementInadmissible`.
    final dernier = course.heureDateTime.subtract(const Duration(minutes: 4));
    CoteTrackerService.instance.chargerMouvementsDepuisMapIsolate(
      <String, dynamic>{
        'R1C3_$dateJour': <Map<String, dynamic>>[
          for (var n = 1; n <= 4; n++)
            <String, dynamic>{
              'numero': '$n',
              'nom': 'CHEVAL_$n',
              'coteDebut': 5.0,
              'coteCourante': 2.0,
              'variationPct': -60.0,
              'premierSnap': dernier
                  .subtract(const Duration(minutes: 5))
                  .millisecondsSinceEpoch,
              'dernierSnap': dernier.millisecondsSinceEpoch,
              'nbSnapshots': 4,
            },
        ],
      },
    );

    final parAnalyserCourse = IaPronosticEngine.analyserCourse(course);
    final (parAvecCriteres, _) =
        IaPronosticEngine.analyserCourseAvecCriteres(course);

    for (final liste in <List<ZtPartant>>[parAnalyserCourse, parAvecCriteres]) {
      expect(liste, isNotEmpty);
      for (final p in liste) {
        expect(p.disponibiliteMouvementR,
            DisponibiliteMouvementR.temporellementInadmissible,
            reason: 'PRÉMISSE : la preuve à T−4 doit être déclarée ' 'temporellementInadmissible par la chaîne de production.');
        expect(p.scoreMouvementCote, 90.0,
            reason: 'la valeur BRUTE reste celle du barème (PMU-4 : la preuve '
                'tardive est conservée, pas effacée)');
        expect(p.scoreMouvementCoteUtilise, 50.0,
            reason: '★ la valeur EFFECTIVEMENT UTILISÉE est neutralisée, dans ' 'les DEUX méthodes du moteur.');
      }
    }
  });

  // ── N6 ────────────────────────────────────────────────────────────────
  test('N6 — aucun effet indu sur les SCORES NORMALISÉS ni sur le CLASSEMENT',
      () {
    final base = <ZtPartant>[for (var n = 1; n <= 4; n++) _p(n)];
    final champNeutre = _champ(base,
        brut: 50.0, provenance: DisponibiliteMouvementR.absente);
    final champInadmissible = _champ(base,
        brut: 90.0, provenance: DisponibiliteMouvementR.temporellementInadmissible);
    final champAdmissible = _champ(base,
        brut: 90.0, provenance: DisponibiliteMouvementR.observee);

    // Deux champs où SEUL le critère R diffère : neutre vs inadmissible.
    // Tous les scores bruts V6 doivent être IDENTIQUES, donc les classements
    // aussi — c'est la définition de « aucun effet indu ».
    final v6Neutre = scoresBrutsV6(_course(champNeutre)).scores;
    final v6Inadm = scoresBrutsV6(_course(champInadmissible)).scores;
    final v6Adm = scoresBrutsV6(_course(champAdmissible)).scores;

    for (final n in <String>['1', '2', '3', '4']) {
      expect(v6Inadm[n], closeTo(v6Neutre[n]!, 1e-12),
          reason: '★ N°$n : neutralité attendue (aucun effet indu)');
    }

    // CONTRE-ÉPREUVE : la même mesure avec une donnée ADMISSIBLE montre que la
    // chaîne n'est pas muette — sinon « aucun écart » pourrait signifier
    // « le critère R n\'est jamais lu ».
    final bool auMoinsUnEcart = <String>['1', '2', '3', '4']
        .any((String n) => (v6Adm[n]! - v6Neutre[n]!).abs() > 1e-9);
    expect(auMoinsUnEcart, isTrue,
        reason: '★ CONTRE-ÉPREUVE indispensable : avec une observation ' 'ADMISSIBLE, un écart DOIT apparaître. Sans lui, l\'écart nul ' 'ci-dessus ne démontrerait rien.');

    // Le classement (ordre des scores) est identique entre neutre et
    // inadmissible, et diffère entre neutre et admissible.
    List<String> ordre(Map<String, double> s) =>
        (s.keys.toList()..sort((a, b) => s[b]!.compareTo(s[a]!)));
    expect(ordre(v6Inadm), ordre(v6Neutre),
        reason: '★ l\'ordre du classement est INCHANGÉ par une donnée ' 'inadmissible');
  });

  // ── N7 ────────────────────────────────────────────────────────────────
  test('N7 — gardes structurelles : barème, poids, composite, fenêtre intacts',
      () {
    final zt = File('lib/models/zt_models.dart').readAsStringSync();
    expect(
        zt.contains('double get scoreMouvementCoteUtilise =>'), isTrue,
        reason: 'la valeur EFFECTIVEMENT UTILISÉE est un getter dédié');
    expect(
        zt.contains(
            'DisponibiliteMouvementR.temporellementInadmissible'),
        isTrue);
    expect(zt.contains('? 50.0'), isTrue,
        reason: 'la neutralisation rend la valeur neutre du contrat historique');

    final moteur =
        File('lib/services/ia_pronostic_engine.dart').readAsStringSync();
    expect(moteur.contains('final scoreMouvCoteUtilise = p.scoreMouvementCoteUtilise;'),
        isTrue,
        reason: 'le moteur lit la valeur EFFECTIVEMENT utilisée');
    expect(moteur.contains('+ scoreMouvCoteUtilise * (wMouvCote'),
        isTrue,
        reason: '★ la contribution au composite lit la valeur utilisée, pas la '
            'valeur brute');
    expect(moteur.contains('final scoreMouvCote = p.scoreMouvementCote;'),
        isTrue,
        reason: 'la valeur BRUTE reste lue et publiée (traçabilité)');

    // Le barème et la fenêtre ne sont PAS modifiés.
    final cote = File('lib/services/cote_tracker_service.dart').readAsStringSync();
    expect(cote.contains('if (variationPct <= -40) return 90.0;'), isTrue);
    expect(cote.contains('if (variationPct >=  10) return 38.0;'), isTrue);
    expect(cote.contains('return 50.0;  // Stable'), isTrue);
    expect(cote.contains('return diff >= 0 && diff <= 30;'), isTrue);
  });
}
