// ═══════════════════════════════════════════════════════════════════════════
//  MANDAT 24/12 — CONSTAT A04 : MONTANTS FINANCIERS INCONNUS ASSIMILÉS À ZÉRO
// ═══════════════════════════════════════════════════════════════════════════
//
//  ── DÉFAUT MESURÉ AVANT CORRECTIF ────────────────────────────────────────
//  Sonde sur le vrai chemin (`BacktestingService.lancer`) avec une cohorte de
//  3 paris TOUS indéterminés (le PMU n'a pas répondu) :
//
//      nbTotal=3 nbDetermines=0 nbNonDetermines=3 misesDeterminees=0.0
//      taux=0.0  roi=0.0
//      resume="0 gagnés / 3 paris — ROI : +0% — Gain net : +0 € — …"
//
//  L'OBJET SE CONTREDISAIT : `libelleTauxAvecIncertitude` répondait, dans le
//  même résultat, « aucun pari déterminé : aucun taux » — pendant que
//  `tauxReussite` valait 0.0 et que le bandeau affichait « ROI : +0% »,
//  « Pour 100 € misés tu récupères 100 € » et « 1 pari sur ? ».
//
//  ── DÉFAUT DE COHÉRENCE IDENTIQUE SUR LA COHORTE VIDE ────────────────────
//      nbTotal=0 nbDetermines=0 taux=0.0 roi=0.0
//      resume="0 gagnés / 0 paris — ROI : +0% — Gain net : +0 €"
//
//  ── LA RÈGLE APPLIQUÉE ────────────────────────────────────────────────────
//  SEPT états distincts, jamais fondus :
//    ① aucun pari                → aucun dénominateur  ⇒ `null` (N/D)
//    ② tous indéterminés         → aucun dénominateur  ⇒ `null` (N/D)
//    ③ couverture partielle      → montants ÉTABLIS sur les seuls déterminés,
//                                  les indéterminés ANNONCÉS à part
//    ④ tous les paris perdants   → taux 0 % et ROI −100 % : zéros MESURÉS
//    ⑤ ROI réellement nul        → 0 % (remboursement intégral, ou gains=mises)
//    ⑥ paris remboursés          → 4ᵉ compteur, jamais « gagné » ni « perdu »
//    ⑦ gains et pertes déterminés → chiffres publiés tels quels
//
//  ⚠️ AUCUNE FORMULE, AUCUN SEUIL, AUCUNE RÈGLE PMU N'EST MODIFIÉ.
//     Le quotient est le même ; seule son IMPOSSIBILITÉ cesse de fabriquer
//     un zéro. `analyseJourneeComplete()` n'est pas touchée.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/backtesting_service.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';

// ─────────────────────────── Outils ────────────────────────────────────────

/// Construit un `BacktestResult` minimal, SANS base ni service.
///
/// Les champs financiers sont fournis EXPLICITEMENT : le harnais ne simule
/// aucun pari. Il ne teste que la PUBLICATION des grandeurs.
BacktestResult _resultat({
  required int nbGagnes,
  required int nbPerdus,
  int nbRembourses = 0,
  int nbNonDetermines = 0,
  double gainNet = 0.0,
  double miseParPari = 10.0,
}) {
  final int nbDetermines = nbGagnes + nbPerdus + nbRembourses;
  final int nbTotal = nbDetermines + nbNonDetermines;
  final double misesDet = miseParPari * nbDetermines;
  return BacktestResult(
    courses: const <BacktestCourse>[],
    miseTotal: misesDet,
    gainsTotal: 0,
    gainNet: gainNet,
    nbGagnes: nbGagnes,
    nbPerdus: nbPerdus,
    nbRembourses: nbRembourses,
    nbTotal: nbTotal,
    // Le calcul est EXACTEMENT celui du service, reproduit ici pour les seuls
    // besoins du harnais : pas de dénominateur ⇒ `null`.
    tauxReussite: nbDetermines > 0 ? nbGagnes / nbDetermines * 100 : null,
    roi: misesDet > 0 ? (gainNet / misesDet) * 100 : null,
    gainNetCumule: gainNet,
    meilleureSerieGagnante: 0,
    pireSeriesPerdantes: 0,
    courbeGains: const <double>[],
    parDiscipline: const <String, StatDiscipline>{},
    parHippodrome: const <String, StatDiscipline>{},
    nbDetermines: nbDetermines,
    nbNonDetermines: nbNonDetermines,
    misesDeterminees: misesDet,
    misesIndeterminees: miseParPari * nbNonDetermines,
    couvertureOfficielle: nbTotal > 0 ? nbDetermines / nbTotal * 100 : 0.0,
    couvertureInsuffisante: nbTotal > 0 && (nbDetermines / nbTotal * 100) < 50.0,
  );
}

/// Deux sources de données pour les gardes structurelles.
Future<String> _source(String chemin) async {
  final File f = File(chemin);
  expect(f.existsSync(), isTrue, reason: 'source introuvable : $chemin');
  return f.readAsString();
}

// ───────────────────────── Vrai chemin de production ───────────────────────

IaPronostic _course(String cle) {
  final DateTime date = DateTime.now().subtract(const Duration(days: 2));
  const ScoresCriteres criteres = ScoresCriteres(
    forme: 90, gains: 80, record: 70, cote: 60, constance: 50,
    victoires: 40, discipline: 30, distSpec: 20, jockey: 10, repos: 90,
    hippo: 80, entraineur: 70, elo: 60, terrain: 50, divergence: 40,
    poidsRel: 30, progression: 20, mouvCote: 10, placeDepart: 90,
  );
  return IaPronostic(
    courseKey: cle,
    nomCourse: 'PRIX $cle',
    hippodrome: 'VINCENNES',
    discipline: 'Trot Attelé',
    datePronostic: date,
    scoresIA: const <String, double>{'1': 90, '2': 80, '3': 70, '4': 60, '5': 50},
    scoresCriteres: const <String, ScoresCriteres>{
      '1': criteres, '2': criteres, '3': criteres, '4': criteres, '5': criteres,
    },
    varianceScores: 12.0,
    confiancePredite: 80.0,
    typePariConseille: 'Simple Gagnant',
    favoriIaNom: 'CHEVAL_1',
    arriveeReelle: const <int>[1, 2, 3, 4, 5],
    dateResultat: date.add(const Duration(hours: 2)),
    resultatsReels: true,
    scorePerformance: 50.0,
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ═════════════════════════════════════════════════════════════════════════
  //  T1 — AUCUN PARI : ni taux, ni ROI, ni gain net
  // ═════════════════════════════════════════════════════════════════════════

  test('T1 — aucun pari : taux/ROI/gain net INDÉTERMINÉS, jamais 0', () {
    final BacktestResult r = _resultat(nbGagnes: 0, nbPerdus: 0);

    expect(r.nbTotal, 0);
    expect(r.nbDetermines, 0);
    expect(r.misesDeterminees, 0.0);

    expect(r.tauxReussite, isNull,
        reason: 'aucun dénominateur : un taux n\'existe pas');
    expect(r.roi, isNull, reason: 'aucune mise déterminée : pas de ROI');
    expect(r.gainNetAffiche, isNull,
        reason: 'aucun montant déterminé : pas de gain net affichable');

    final String t = r.resumeTexte;
    expect(t, contains('ROI : N/D'), reason: t);
    expect(t, contains('Gain net : N/D'), reason: t);
    expect(t.contains('+0%'), isFalse, reason: 'aucun zéro inventé : $t');
    expect(t.contains('+0 €'), isFalse, reason: t);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  T2 — TOUS LES PARIS INDÉTERMINÉS : le cas mesuré sur le vrai chemin
  // ═════════════════════════════════════════════════════════════════════════

  test('T2 — tous indéterminés : aucun montant affirmé, cohérence restaurée',
      () {
    final BacktestResult r = _resultat(
      nbGagnes: 0,
      nbPerdus: 0,
      nbNonDetermines: 3,
    );

    expect(r.nbTotal, 3);
    expect(r.nbDetermines, 0);
    expect(r.nbNonDetermines, 3);
    expect(r.misesDeterminees, 0.0);

    expect(r.tauxReussite, isNull);
    expect(r.roi, isNull);
    expect(r.gainNetAffiche, isNull);

    // ★ LA CONTRADICTION MESURÉE EST LEVÉE : les deux affirmations de l'objet
    //   disent désormais la même chose.
    expect(r.libelleTauxAvecIncertitude, contains('aucun pari déterminé'));
    final String resume = r.resumeTexte;
    expect(resume, contains('ROI : N/D'));
    expect(resume, contains('Gain net : N/D'));
    expect(resume.contains('+0%'), isFalse, reason: resume);
    expect(resume.contains('+0 €'), isFalse, reason: resume);
    // Les indéterminés restent ANNONCÉS, avec leur mise : rien n'est caché.
    expect(resume, contains('3 pari(s) NON DÉTERMINÉ(S)'), reason: resume);
    expect(resume, contains('30 € non comptés'), reason: resume);
    expect(r.couvertureInsuffisante, isTrue);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  T3 — COUVERTURE PARTIELLE : le sous-total est DIT partiel
  // ═════════════════════════════════════════════════════════════════════════

  test('T3 — couverture partielle : montants établis sur les déterminés seuls',
      () {
    // 1 gagné + 1 perdu (déterminés) + 8 indéterminés → couverture 20 %.
    final BacktestResult r = _resultat(
      nbGagnes: 1,
      nbPerdus: 1,
      nbNonDetermines: 8,
      gainNet: -4.0,
    );

    expect(r.nbDetermines, 2);
    expect(r.nbNonDetermines, 8);
    expect(r.couvertureOfficielle, closeTo(20.0, 1e-12));

    // Le taux et le ROI EXISTENT — ils reposent sur les seuls déterminés.
    expect(r.tauxReussite, closeTo(50.0, 1e-12));
    expect(r.roi, closeTo(-20.0, 1e-12));
    expect(r.gainNetAffiche, closeTo(-4.0, 1e-12));

    // ★ Le sous-total n'est jamais présenté comme un bilan complet.
    final String resume = r.resumeTexte;
    expect(resume, contains('Couverture officielle : 20 %'), reason: resume);
    expect(resume, contains('8 pari(s) NON DÉTERMINÉ(S)'), reason: resume);
    expect(resume, contains('80 € non comptés'), reason: resume);
    expect(resume, contains('Couverture insuffisante'), reason: resume);
    // La base du ROI est ANNONCÉE : 20 € (2 paris déterminés × 10 €).
    expect(r.misesDeterminees, closeTo(20.0, 1e-12));
    expect(r.misesIndeterminees, closeTo(80.0, 1e-12));
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  T4 — TOUS LES PARIS PERDANTS : 0 % et −100 % sont des zéros MESURÉS
  // ═════════════════════════════════════════════════════════════════════════

  test('T4 — tous perdants : 0 % et −100 % restent publiés (zéros mesurés)', () {
    final BacktestResult r = _resultat(
      nbGagnes: 0,
      nbPerdus: 4,
      gainNet: -40.0,
    );

    expect(r.nbDetermines, 4);
    expect(r.tauxReussite, closeTo(0.0, 1e-12),
        reason: '0 gagné sur 4 déterminés EST un zéro mesuré');
    expect(r.roi, closeTo(-100.0, 1e-12));
    expect(r.gainNetAffiche, closeTo(-40.0, 1e-12));
    expect(r.tauxReussite, isNotNull,
        reason: 'ne pas confondre « 0 % mesuré » et « indéterminé »');
    expect(r.resumeTexte, contains('ROI : -100%'), reason: r.resumeTexte);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  T5 — ROI RÉELLEMENT NUL : gains = mises
  // ═════════════════════════════════════════════════════════════════════════

  test('T5 — ROI réellement nul : 0 % publié, distinct du ROI indéterminé', () {
    // 20 € de mises déterminées, gain net 0 → ROI exactement 0 %.
    final BacktestResult r = _resultat(
      nbGagnes: 1,
      nbPerdus: 1,
      gainNet: 0.0,
    );

    expect(r.roi, isNotNull);
    expect(r.roi, closeTo(0.0, 1e-12));
    expect(r.gainNetAffiche, 0.0,
        reason: 'un gain net de 0 € démontré se publie comme 0 €');
    expect(r.resumeTexte, contains('ROI : +0%'), reason: r.resumeTexte);
    expect(r.resumeTexte, contains('Gain net : +0 €'), reason: r.resumeTexte);

    // Et il se distingue bien de l'indéterminé (T2) :
    final BacktestResult indetermine =
        _resultat(nbGagnes: 0, nbPerdus: 0, nbNonDetermines: 3);
    expect(indetermine.roi, isNull);
    expect(r.roi, isNot(isNull));
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  T6 — PARIS REMBOURSÉS : 4ᵉ compteur, jamais gagné ni perdu
  // ═════════════════════════════════════════════════════════════════════════

  test('T6 — remboursés : déterminés, jamais gagnants, ROI nul est MESURÉ', () {
    // 3 remboursés : mise rendue → gain net 0 €, déterminés = 3.
    final BacktestResult r = _resultat(
      nbGagnes: 0,
      nbPerdus: 0,
      nbRembourses: 3,
      gainNet: 0.0,
    );

    expect(r.nbRembourses, 3);
    expect(r.nbDetermines, 3,
        reason: 'un remboursement est un sort ÉTABLI');
    expect(r.nbPerdus, 0, reason: 'un remboursement n\'est pas une perte');
    expect(r.tauxReussite, closeTo(0.0, 1e-12),
        reason: '3 remboursés : 0 gagné sur 3 déterminés — zéro mesuré');
    expect(r.roi, closeTo(0.0, 1e-12),
        reason: 'mise rendue : ROI exactement nul, et il est DÉMONTRÉ');
    expect(r.couvertureOfficielle, closeTo(100.0, 1e-12));
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  T7 — GAINS ET PERTES DÉTERMINÉS : chiffres publiés tels quels
  // ═════════════════════════════════════════════════════════════════════════

  test('T7 — gains et pertes déterminés : ROI positif publié sans retouche', () {
    // 2 gagnés + 3 perdus → 40 % de réussite ; 50 € misés, +25 € nets.
    final BacktestResult r = _resultat(
      nbGagnes: 2,
      nbPerdus: 3,
      gainNet: 25.0,
    );

    expect(r.nbDetermines, 5);
    expect(r.tauxReussite, closeTo(40.0, 1e-12));
    expect(r.roi, closeTo(50.0, 1e-12));
    expect(r.gainNetAffiche, closeTo(25.0, 1e-12));
    expect(r.estRentable, isTrue);
    expect(r.resumeTexte, contains('ROI : +50%'), reason: r.resumeTexte);
    expect(r.resumeTexte, contains('Gain net : +25 €'), reason: r.resumeTexte);
    // Aucun indéterminé : rien à annoncer à part.
    expect(r.resumeTexte.contains('NON DÉTERMINÉ'), isFalse);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  T8 — VRAI CHEMIN : `lancer()` sur une cohorte vide
  // ═════════════════════════════════════════════════════════════════════════

  test('T8 — vrai chemin : cohorte vide ⇒ N/D, jamais « +0% »', () async {
    SharedPreferences.setMockInitialValues(_prefs(<IaPronostic>[]));
    await IaMemoryService.instance.recharger();

    final BacktestResult r =
        await BacktestingService.instance.lancer(mise: 10.0);

    expect(r.nbTotal, 0);
    expect(r.tauxReussite, isNull);
    expect(r.roi, isNull);
    expect(r.gainNetAffiche, isNull);
    expect(r.resumeTexte, contains('ROI : N/D'), reason: r.resumeTexte);
    expect(r.resumeTexte.contains('+0%'), isFalse, reason: r.resumeTexte);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  T9 — VRAI CHEMIN : cohorte entièrement indéterminée (mesure du défaut)
  // ═════════════════════════════════════════════════════════════════════════

  test('T9 — vrai chemin : 3 paris indéterminés ⇒ N/D (défaut mesuré)', () async {
    SharedPreferences.setMockInitialValues(_prefs(<IaPronostic>[
      _course('R1C1_30112026'),
      _course('R1C2_30112026'),
      _course('R1C3_30112026'),
    ]));
    await IaMemoryService.instance.recharger();

    final BacktestResult r = await BacktestingService.instance
        .lancer(mise: 10.0, nbJours: 30);

    expect(r.nbTotal, 3);
    // Le réseau n'est pas joignable en test : tous les paris sont indéterminés.
    expect(r.nbDetermines, 0);
    expect(r.nbNonDetermines, 3);
    expect(r.misesDeterminees, 0.0);

    expect(r.tauxReussite, isNull,
        reason: 'AVANT correctif : 0.0 — le défaut mesuré');
    expect(r.roi, isNull, reason: 'AVANT correctif : 0.0');
    expect(r.gainNetAffiche, isNull);

    final String resume = r.resumeTexte;
    expect(resume.contains('+0%'), isFalse, reason: resume);
    expect(resume.contains('+0 €'), isFalse, reason: resume);
    expect(resume, contains('ROI : N/D'), reason: resume);
    expect(resume, contains('Gain net : N/D'), reason: resume);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  T10 — GARDES STRUCTURELLES : aucune projection « 100 € ⇒ 100 € »
  // ═════════════════════════════════════════════════════════════════════════

  test('T10 — la projection « 100 € ⇒ X € » est gardée par le ROI', () async {
    final String ui =
        await _source('lib/widgets/ia/ia_tab_backtesting.dart');
    expect(ui.contains("? 'aucune mise déterminée :\\naucun ROI'"), isTrue,
        reason: 'une couverture nulle ne doit pas produire de projection');
    expect(ui.contains("r.roi == null"), isTrue);
    expect(ui.contains("r.gainNetAffiche == null"), isTrue);
    expect(ui.contains("r.tauxReussite == null"), isTrue);
    // La mention de couverture partielle est présente.
    expect(ui.contains('Montants établis sur'), isTrue,
        reason: 'un sous-total connu ne doit pas passer pour un bilan complet');
  });

  test('T11 — les consommateurs n\'affichent plus de zéro sur un indéterminé',
      () async {
    final String ui =
        await _source('lib/widgets/ia/ia_tab_backtesting.dart');
    final String profil =
        await _source('lib/widgets/profile/profile_progression_tab.dart');

    // Le tri des ROI place les indéterminés APRÈS les mesurés.
    expect(ui.contains('if (ra == null) return 1;'), isTrue,
        reason: 'un ROI indéterminé ne vaut pas 0 dans un classement');
    // Aucun accès direct non gardé aux trois grandeurs.
    expect(ui.contains("'\${r.roi >= 0"), isFalse,
        reason: 'accès non gardé résiduel');
    expect(profil.contains("'\${r.roi >= 0"), isFalse);
    expect(profil.contains("'\${r.tauxReussite.round()}%'"), isFalse);
  });

  test('T12 — le service ne fabrique plus de zéro sans dénominateur', () async {
    final String src = await _source('lib/services/backtesting_service.dart');
    expect(src.contains('nbDetermines > 0 ? nbGagnes / nbDetermines * 100 : null'),
        isTrue);
    expect(
        src.contains('misesDeterminees > 0 ? (gainNet / misesDeterminees) * 100 : null'),
        isTrue);
    // Le harnais de cohorte vide ne publie plus 0.
    expect(src.contains('tauxReussite: 0,') && src.contains('roi: 0,'), isFalse,
        reason: 'la cohorte vide ne doit plus produire 0');
  });
}
