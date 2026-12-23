// ═══════════════════════════════════════════════════════════════════════════
//  ★ MANDAT 23/12 — CONTRE-ÉPREUVES « GAINS ÉTABLIS, AUCUNE COTE DE SECOURS »
//
//  Ce fichier mesure la lecture financière commune
//  (`lib/services/lecture_financiere_ticket.dart`) et la fusion des
//  statistiques par type (`IaMemoryService.mettreAJourStatsTypes`).
//
//  ── CE QU'IL PROUVE, ET RIEN DE PLUS ─────────────────────────────────────
//
//    G1  Une PERTE démontrée de 10 € donne 0 € brut et −10 € net — et reste
//        comptée comme perte.
//    G2  Un REMBOURSEMENT intégral de 10 € donne 0 € net, et reste un
//        remboursement distinct (jamais une perte, jamais un gain).
//    G3  Une COTE INCONNUE sur un pari gagnant rend INDÉTERMINÉ : aucune
//        cote de secours n'est inventée. C'est le repli `: 2.0` supprimé.
//    G4  ★ CONTRE-ÉPREUVE DÉTERMINANTE du mandat — deux tickets officiels de
//        10 € chacun, l'un à 14 € bruts, l'autre perdu :
//            −6 € nets pour 20 € de mises établies = −30 %.
//        Si seul le premier entrait dans le calcul, on lirait +40 %.
//    G5  Un TROISIÈME ticket de 10 € au retour inconnu : le ROI des montants
//        établis reste −30 %, la couverture est 2 sur 3 et 20 € sur 30 €.
//    G6  Trois tickets distincts de 10 € à 14 € bruts chacun → +12 € nets.
//    G7  Gagnant+Placé à 10 € par composante engage 20 €.
//    G8  Fusion par source : un producteur n'efface plus la contribution des
//        autres ; le même ticket lié compte UNE fois ; deux tickets distincts
//        comptent deux fois ; un conseil non joué n'engage rien.
//
//  Aucune formule PMU n'est réécrite ici : on lit `net`, `brut`, `mise`.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/gain_pmu_types.dart';
// `VarianteRapport` n'est pas réexportée par le socle (import `show` interne) :
// le test l'importe directement, sans toucher au contrat fermé de B-0.
import 'package:pronostic_hippique/services/gain_ticket_calculator.dart'
    show VarianteRapport;
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/lecture_financiere_ticket.dart';

// ─────────────────────────── Fixtures ──────────────────────────────────────

const double kMise = 10.0;

/// Rapport publié minimal, tel que l'API le transmet.
RapportPublie _rapport({double pourUnEuro = 1.4, String? libelle}) =>
    RapportPublie(
      codePmu: 'E_SIMPLE_GAGNANT',
      libelle: libelle ?? 'e-Simple Gagnant',
      variante: VarianteRapport.ordre,
      combinaison: '7',
      pourUnEuro: pourUnEuro,
    );

/// Ticket SUIVI au verdict OFFICIEL `attribue` : retour = 14 € sur 10 € misés.
TrackedCourse _suiviGagnant14({String key = 'R1C1_20112026_gagnant'}) =>
    TrackedCourse(
      numReunion: 1,
      numCourse: 1,
      nomCourse: 'PRIX G4',
      hippodrome: 'VINCENNES',
      heureDepart: DateTime(2026, 11, 20, 14, 0),
      numeroCheval: 7,
      nomCheval: 'CHEVAL_7',
      miseEngagee: kMise,
      typePari: 'Simple Gagnant',
      numerosJoues: const <int>[7],
      cote: 1.4,
      isGagne: true,
      storageKey: key,
      etatGain: EtatGain.attribue,
      rapportsAttribues: <RapportAttribue>[
        RapportAttribue.calculer(rapport: _rapport(), miseAppliquee: kMise),
      ],
    );

/// Ticket SUIVI au verdict OFFICIEL `perdu`.
TrackedCourse _suiviPerdu({String key = 'R1C2_20112026_perdu'}) =>
    TrackedCourse(
      numReunion: 1,
      numCourse: 2,
      nomCourse: 'PRIX G4 PERDU',
      hippodrome: 'VINCENNES',
      heureDepart: DateTime(2026, 11, 20, 14, 30),
      numeroCheval: 9,
      nomCheval: 'CHEVAL_9',
      miseEngagee: kMise,
      typePari: 'Simple Gagnant',
      numerosJoues: const <int>[9],
      cote: 15.0,
      isGagne: false,
      storageKey: key,
      etatGain: EtatGain.perdu,
    );

/// Ticket SUIVI dont le retour est INCONNU : gagné, cote 0, aucun verdict.
TrackedCourse _suiviInconnu({String key = 'R1C3_20112026_inconnu'}) =>
    TrackedCourse(
      numReunion: 1,
      numCourse: 3,
      nomCourse: 'PRIX G5 INCONNU',
      hippodrome: 'VINCENNES',
      heureDepart: DateTime(2026, 11, 20, 15, 0),
      numeroCheval: 4,
      nomCheval: 'CHEVAL_4',
      miseEngagee: kMise,
      typePari: 'Simple Gagnant',
      numerosJoues: const <int>[4],
      cote: 0.0, // ★ cote INCONNUE : aucun repli ne doit être inventé
      isGagne: true,
      storageKey: key,
    );

/// Ticket SUIVI remboursé par l'opérateur.
TrackedCourse _suiviRembourse({String key = 'R1C4_20112026_rembourse'}) =>
    TrackedCourse(
      numReunion: 1,
      numCourse: 4,
      nomCourse: 'PRIX G2 REMBOURSÉ',
      hippodrome: 'VINCENNES',
      heureDepart: DateTime(2026, 11, 20, 15, 30),
      numeroCheval: 5,
      nomCheval: 'CHEVAL_5',
      miseEngagee: kMise,
      typePari: 'Simple Gagnant',
      numerosJoues: const <int>[5],
      cote: 12.0,
      isGagne: false,
      storageKey: key,
      etatGain: EtatGain.rembourse,
      remboursementPmu: kMise,
    );

/// Ticket SUIVI Gagnant+Placé : 10 € par composante ⇒ 20 € engagés.
TrackedCourse _suiviGP({String key = 'R1C5_20112026_gp'}) =>
    TrackedCourse(
      numReunion: 1,
      numCourse: 5,
      nomCourse: 'PRIX G7 G+P',
      hippodrome: 'VINCENNES',
      heureDepart: DateTime(2026, 11, 20, 16, 0),
      numeroCheval: 7,
      nomCheval: 'CHEVAL_7',
      miseEngagee: kMise,
      miseGagnant: kMise,
      misePlace: kMise,
      typePari: 'Gagnant+Placé',
      numerosJoues: const <int>[7],
      cote: 18.0,
      isGagne: false,
      storageKey: key,
      etatGain: EtatGain.perdu,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  G1 — UNE PERTE DÉMONTRÉE RESTE UNE PERTE
  // ═══════════════════════════════════════════════════════════════════════
  test('G1 — perte démontrée de 10 € : 0 € brut, −10 € net, comptée', () {
    final l = lectureFinanciereDuSuivi(_suiviPerdu());
    // ignore: avoid_print
    print('[G1] $l');
    expect(l.estDetermine, isTrue, reason: 'la perte est ÉTABLIE');
    expect(l.estPerte, isTrue);
    expect(l.brut, closeTo(0.0, 1e-9), reason: 'aucun gain sur un perdant');
    expect(l.net, closeTo(-kMise, 1e-9), reason: '−10 € nets');
    expect(l.contributionNeuve, closeTo(-kMise, 1e-9),
        reason: '★ la perte entre bien dans les sommes — elle n\'est pas '
            'filtrée comme un « net nul »');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  G2 — UN REMBOURSEMENT N'EST NI UNE PERTE NI UN GAIN
  // ═══════════════════════════════════════════════════════════════════════
  test('G2 — remboursement intégral de 10 € : net 0 €, remboursement distinct',
      () {
    final l = lectureFinanciereDuSuivi(_suiviRembourse());
    // ignore: avoid_print
    print('[G2] $l');
    expect(l.estDetermine, isTrue);
    expect(l.estRembourse, isTrue);
    expect(l.estPerte, isFalse, reason: 'un remboursement n\'est PAS une perte');
    expect(l.brut, closeTo(0.0, 1e-9), reason: 'aucun gain');
    expect(l.remboursement, closeTo(kMise, 1e-9),
        reason: 'le remboursement est un champ SÉPARÉ');
    expect(l.net, closeTo(0.0, 1e-9), reason: 'mise rendue ⇒ 0 € net');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  G3 — AUCUNE COTE DE SECOURS
  // ═══════════════════════════════════════════════════════════════════════
  test('G3 — cote inconnue sur un pari gagnant : INDÉTERMINÉ, aucun 2,00 €',
      () {
    final l = lectureFinanciereDuSuivi(_suiviInconnu());
    // ignore: avoid_print
    print('[G3] $l');
    expect(l.estDetermine, isFalse,
        reason: 'sans cote réelle, rien n\'est démontrable');
    expect(l.brut, isNull, reason: 'aucune cote de secours inventée');
    expect(l.net, isNull);
    expect(l.contributionNeuve, isNull,
        reason: 'contribution nulle — et surtout PAS (10 × 2,00 − 10) = 10 €');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  G4 — ★ CONTRE-ÉPREUVE DÉTERMINANTE : −30 %, ET NON +40 %
  // ═══════════════════════════════════════════════════════════════════════
  test('G4 — deux tickets officiels de 10 € (14 € bruts / perdu) : −6 € nets '
      'pour 20 € misés = −30 %', () {
    final tickets = <TrackedCourse>[_suiviGagnant14(), _suiviPerdu()];

    double mises = 0.0;
    double net = 0.0;
    for (final t in tickets) {
      final l = lectureFinanciereDuSuivi(t);
      if (!l.estDetermine) continue;
      mises += l.mise ?? 0.0;
      net += l.net ?? 0.0;
    }
    final roi = mises > 0 ? net / mises * 100.0 : null;

    // ignore: avoid_print
    print('[G4] mises établies = $mises € · net = $net € · ROI = $roi %');

    expect(mises, closeTo(20.0, 1e-9), reason: '★ 20 € de mises établies');
    expect(net, closeTo(-6.0, 1e-9),
        reason: '★ (14 − 10) + (0 − 10) = 4 − 10 = −6 € nets');
    expect(roi, closeTo(-30.0, 1e-9),
        reason: '★ −6 / 20 = −30 %. Si SEUL le premier ticket entrait dans le '
            'calcul, on lirait 4 / 10 = +40 % — c\'est le résultat FAUTIF que '
            'ce test interdit.');
    expect(roi, isNot(closeTo(40.0, 1e-9)));
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  G5 — TROISIÈME TICKET AU RETOUR INCONNU : ROI INCHANGÉ, COUVERTURE 2/3
  // ═══════════════════════════════════════════════════════════════════════
  test('G5 — un ticket de 10 € au retour inconnu : ROI reste −30 %, '
      'couverture 2 sur 3 et 20 € sur 30 €', () {
    final tickets = <TrackedCourse>[
      _suiviGagnant14(),
      _suiviPerdu(),
      _suiviInconnu(),
    ];

    double misesEtablies = 0.0;
    double misesTotales = 0.0;
    double net = 0.0;
    int etablis = 0;
    for (final t in tickets) {
      final l = lectureFinanciereDuSuivi(t);
      misesTotales += l.mise ?? (t.miseEngagee ?? 0.0);
      if (!l.estDetermine) continue;
      etablis++;
      misesEtablies += l.mise ?? 0.0;
      net += l.net ?? 0.0;
    }
    final roi = misesEtablies > 0 ? net / misesEtablies * 100.0 : null;

    // ignore: avoid_print
    print('[G5] couverture = $etablis/${tickets.length} · '
        'mises établies $misesEtablies / $misesTotales € · net $net € · '
        'ROI $roi %');

    expect(etablis, 2, reason: '★ couverture 2 sur 3');
    expect(misesEtablies, closeTo(20.0, 1e-9), reason: '★ 20 € établis');
    expect(misesTotales, closeTo(30.0, 1e-9), reason: '★ 30 € au total');
    expect(roi, closeTo(-30.0, 1e-9),
        reason: '★ le ROI des montants ÉTABLIS ne bouge pas');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  G6 — TROIS TICKETS DISTINCTS À 14 € BRUTS : +12 € NETS
  // ═══════════════════════════════════════════════════════════════════════
  test('G6 — trois tickets distincts de 10 € à 14 € bruts : +12 € nets', () {
    final tickets = <TrackedCourse>[
      _suiviGagnant14(key: 'R1C1_20112026_a'),
      _suiviGagnant14(key: 'R2C1_20112026_b'),
      _suiviGagnant14(key: 'R3C1_20112026_c'),
    ];
    double net = 0.0;
    double mises = 0.0;
    for (final t in tickets) {
      final l = lectureFinanciereDuSuivi(t);
      expect(l.estDetermine, isTrue);
      net += l.net ?? 0.0;
      mises += l.mise ?? 0.0;
    }
    // ignore: avoid_print
    print('[G6] 3 × (14 − 10) = $net € · mises $mises €');
    expect(net, closeTo(12.0, 1e-9), reason: '★ +12 € nets');
    expect(mises, closeTo(30.0, 1e-9));
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  G7 — GAGNANT+PLACÉ : 10 € PAR COMPOSANTE ENGAJE 20 €
  // ═══════════════════════════════════════════════════════════════════════
  test('G7 — G+P à 10 € par composante engage 20 €', () {
    final tc = _suiviGP();
    expect(tc.miseTotaleEngagee, closeTo(20.0, 1e-9),
        reason: '★ 10 € Gagnant + 10 € Placé = 20 € engagés');
    final l = lectureFinanciereDuSuivi(tc);
    // ignore: avoid_print
    print('[G7] $l');
    expect(l.estPerte, isTrue, reason: 'verdict officiel `perdu`');
    expect(l.net, closeTo(-20.0, 1e-9),
        reason: '★ la perte porte sur les 20 € réellement engagés');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  G8 — FUSION PAR SOURCE : AUCUN EFFACEMENT PARTIEL
  // ═══════════════════════════════════════════════════════════════════════
  test('G8 — un producteur n\'efface plus la contribution des autres', () async {
    final svc = IaMemoryService.instance;

    // Profil : un Quinté+ gagnant, 100 € nets.
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      <String, dynamic>{
        'typePari': 'Quinté+',
        'isCorrect': true,
        'gainNet': 100.0,
        'cleIdentite': 'profil:p1',
      },
    ], source: 'profil');

    // Suivi : un Simple Gagnant gagnant, 12 € nets.
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      <String, dynamic>{
        'typePari': 'Simple Gagnant',
        'isCorrect': true,
        'gainNet': 12.0,
        'cleIdentite': 'suivi:s1',
      },
    ], source: 'suivi_ia');

    final types = svc.statsParType.map((s) => s.typePari).toSet();
    // ignore: avoid_print
    print('[G8] types après les deux producteurs : $types');
    expect(types.contains('Quinté+'), isTrue,
        reason: '★ le second producteur n\'efface PAS le premier');
    expect(types.contains('Simple Gagnant'), isTrue);

    final q = svc.statsParType.firstWhere((s) => s.typePari == 'Quinté+');
    final sg = svc.statsParType
        .firstWhere((s) => s.typePari == 'Simple Gagnant');
    expect(q.gainNet, closeTo(100.0, 1e-9));
    expect(sg.gainNet, closeTo(12.0, 1e-9));
  });

  test('G8b — le MÊME ticket lié, transmis par deux producteurs, compte UNE '
      'fois ; deux tickets distincts comptent deux fois', () async {
    final svc = IaMemoryService.instance;

    // Le même ticket : le profil le porte sous `profil:lie-1`, le suivi
    // porte `idTicketLie = 'lie-1'` ⇒ MÊME clé d'identité.
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      <String, dynamic>{
        'typePari': 'Simple Gagnant',
        'isCorrect': true,
        'gainNet': 10.0,
        'cleIdentite': 'profil:lie-1',
      },
    ], source: 'profil');
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      <String, dynamic>{
        'typePari': 'Simple Gagnant',
        'isCorrect': true,
        'gainNet': 10.0,
        'cleIdentite': 'profil:lie-1',
      },
    ], source: 'suivi_ia');

    var sg = svc.statsParType
        .firstWhere((s) => s.typePari == 'Simple Gagnant');
    // ignore: avoid_print
    print('[G8b] même ticket lié : nbJoues=${sg.nbJoues} '
        'gainNet=${sg.gainNet}');
    expect(sg.nbJoues, 1,
        reason: '★ profil et suivi liés comptent UNE fois');
    expect(sg.gainNet, closeTo(10.0, 1e-9));

    // Deux tickets RÉELLEMENT distincts ⇒ deux clés distinctes ⇒ deux fois.
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      <String, dynamic>{
        'typePari': 'Simple Gagnant',
        'isCorrect': true,
        'gainNet': 10.0,
        'cleIdentite': 'profil:lie-1',
      },
      <String, dynamic>{
        'typePari': 'Simple Gagnant',
        'isCorrect': true,
        'gainNet': 10.0,
        'cleIdentite': 'profil:lie-2',
      },
    ], source: 'profil');

    sg = svc.statsParType.firstWhere((s) => s.typePari == 'Simple Gagnant');
    // ignore: avoid_print
    print('[G8b] deux tickets distincts : nbJoues=${sg.nbJoues} '
        'gainNet=${sg.gainNet}');
    expect(sg.nbJoues, 2,
        reason: '★ deux vrais tickets identiques comptent DEUX fois');
    expect(sg.gainNet, closeTo(20.0, 1e-9));
  });

  test('G8c — un conseil de l\'IA non joué n\'engage rien', () async {
    final svc = IaMemoryService.instance;

    // L'état courant est celui laissé par G8b (le service est un SINGLETON) :
    // on mesure donc une DIFFÉRENCE, pas un ensemble vide.
    final avant = <String, int>{};
    final avantGain = <String, double>{};
    for (final s in svc.statsParType) {
      avant[s.typePari] = s.nbJoues;
      avantGain[s.typePari] = s.gainNet;
    }

    // ① Un conseil non joué n'a pas de ticket : il n'est transmis par aucun
    //    producteur. Une contribution VIDE n'ajoute aucune ligne.
    await svc.mettreAJourStatsTypes(
      const <Map<String, dynamic>>[], source: 'analyse_journee');

    // ② Un pari encore EN ATTENTE (isCorrect == null) n'est ni un zéro ni une
    //    mise engagée : il est écarté, pas compté à 0 €.
    await svc.mettreAJourStatsTypes(<Map<String, dynamic>>[
      <String, dynamic>{
        'typePari': 'Tiercé',
        'isCorrect': null, // ★ attente — pas une preuve de zéro
        'gainNet': 0.0,
        'cleIdentite': 'profil:attente-1',
      },
    ], source: 'analyse_journee');

    final apres = <String, int>{};
    final apresGain = <String, double>{};
    for (final s in svc.statsParType) {
      apres[s.typePari] = s.nbJoues;
      apresGain[s.typePari] = s.gainNet;
    }
    // ignore: avoid_print
    print('[G8c] avant=$avant après=$apres');

    expect(apres, avant,
        reason: '★ contribution vide et pari en attente n\'ajoutent AUCUNE '
            'ligne et ne comptent aucune mise');
    expect(apresGain, avantGain,
        reason: '★ aucun gain n\'est fabriqué pour un conseil non joué');
    expect(apres.containsKey('Tiercé'), isFalse,
        reason: '★ l\'attente ne crée pas de statistique de zéro');
    expect(svc.statsParType.where((s) => s.nbEnAttente > 0), isEmpty,
        reason: '★ une attente n\'est pas une ligne comptée');
  });
}
