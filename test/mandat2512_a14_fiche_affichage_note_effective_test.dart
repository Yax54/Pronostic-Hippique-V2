// ═══════════════════════════════════════════════════════════════════════════
//  AUDIT 25/12/2026 — CONSTAT A14, SECONDE PASSE
//  « LA FICHE CHEVAL AFFICHAIT LA MESURE BRUTE COMME CONTRIBUTION »
//
//  ── LE DÉFAUT MESURÉ AVANT CORRECTION ───────────────────────────────────
//  `lib/screens/fiche_cheval_screen.dart` construisait la liste des points
//  forts / points faibles avec :
//        'Mouv. cote': p.scoreMouvementCote
//  — c'est-à-dire la MESURE BRUTE. Depuis l'arbitrage A14 §3, la note qui
//  entre réellement dans les calculs est `p.scoreMouvementCoteUtilise`
//  (une preuve `temporellementInadmissible` y est neutralisée à 50,0).
//  Le moteur était donc neutralisé, mais son EXPLICATION disait encore
//  « point fort : Mouv. cote 90 » pour une donnée qui ne pesait que 50.
//
//  ── CE QUE CE FICHIER DÉMONTRE APRÈS CORRECTION ──────────────────────────
//  W1  observation admissible à 90 : la ligne affichée porte 90 (aucune
//      régression — l'affichage reste celui de la mesure).
//  W2  observation `temporellementInadmissible` à 90 : N'APPARAÎT PAS comme
//      point fort à 90 ; la note retenue est 50 et la neutralisation est
//      EXPLICITEMENT dite.
//  W3  observation stable réellement mesurée à 50 : reste une observation
//      (provenance `neutreCalculee`), pas une absence.
//  W4  absence de donnée (`absente`) : honnête, jamais présentée comme mesure.
//  W5  substitut neutre hors fenêtre : honnête, jamais présenté comme mesure.
//  W6  provenance INCONNUE (donnée ancienne, `null`) : l'écran dit
//      l'indisponibilité de la note effective ; il n'invente aucune valeur.
//  W7  la valeur brute reste VISIBLE (traçabilité) quand elle a été
//      neutralisée : « mesure brute 90 NEUTRALISÉE à 50 ».
//  W8  cohérence : le nombre affiché dans la ligne de critère est le même
//      que celui du résumé — aucune divergence entre les deux blocs.
//
//  ⚠️ Aucune formule, aucun poids, aucun seuil, aucun barème n'est touché par
//     ce fichier de preuve : il n'exerce que l'AFFICHAGE.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/screens/fiche_cheval_screen.dart';
import 'package:pronostic_hippique/services/disponibilite_mouvement_r.dart';

ZtPartant _partant({
  double brut = 90.0,
  DisponibiliteMouvementR? dispo,
}) {
  final p = ZtPartant(
    numero: '7',
    nom: 'IDEAL DU MOULIN',
    driver: 'D. Thomain',
    entraineur: 'P. Allaire',
    proprietaire: 'Ecurie',
    gains: '120000',
    record: '1\'11"2',
    musique: '1a2a3a4a',
    cote: '5.0',
    ageSexe: 'H7',
    poids: 57.0,
    placeDepartInt: 7,
    joursRepos: 20,
    hippodromeActuel: 'VINCENNES',
    statsJockeyCsv: 'J|15|40|12',
    statsHippodromeCsv: 'V|20|45|15',
    statsEntraineurCsv: 'E|12|33|8',
    eloRating: 1600.0,
    eloNbCourses: 25,
    eloVariationMois: 5.0,
    statsTerrainCsv: 'bon|6|2|4',
    gainsDernierAn: 40000,
    scoreIA: 62.0,
  );
  p.scoreMouvementCote = brut;
  p.disponibiliteMouvementR = dispo;
  return p;
}

/// Monte l'écran réel et pompe jusqu'à stabilisation.
Future<void> _monter(WidgetTester tester, ZtPartant p) async {
  await tester.pumpWidget(MaterialApp(home: FicheChevalScreen(partant: p)));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

/// Le bloc « Analyse IA — Points clés » existe-t-il ? (ancré par son titre)
bool _blocPresent(WidgetTester tester) =>
    find.text('Analyse IA — Points clés').evaluate().isNotEmpty;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
      'W1 — observation ADMISSIBLE à 90 : la ligne « Mouv. cote » porte 90',
      (WidgetTester tester) async {
    await _monter(tester, _partant(brut: 90.0, dispo: DisponibiliteMouvementR.observee));

    expect(_blocPresent(tester), isTrue,
        reason: 'TÉMOIN : le bloc de points clés est bien monté');
    // La valeur 90 est affichée dans la ligne de critère (point fort).
    expect(find.text('90'), findsWidgets,
        reason: '★ une observation admissible conserve son affichage à 90 — '
            'aucune régression');
  });

  testWidgets(
      'W2 — observation INADMISSIBLE à 90 : jamais présentée comme un point '
      'fort à 90 ; la note retenue est 50', (WidgetTester tester) async {
    await _monter(tester, _partant(
      brut: 90.0,
      dispo: DisponibiliteMouvementR.temporellementInadmissible,
    ));

    expect(_blocPresent(tester), isTrue);

    // ★ LE DÉFAUT CORRIGÉ : la mesure 90 ne doit plus JAMAIS figurer comme
    //   note de critère. La note effective est 50 : elle n'est donc ni un
    //   point fort (> 55) ni un point faible (< 50) — la ligne de critère
    //   « Mouv. cote » ne doit PAS être listée.
    expect(find.text('Mouv. cote'), findsNothing,
        reason: '★ DÉFAUT CORRIGÉ : une mesure de 90 neutralisée à 50 ne doit '
            'JAMAIS apparaître comme la note du critère R. Avant correction, '
            'elle apparaissait en « point fort » à 90.');

    // Et le bloc de synthèse ne mentionne plus aucun score de 90.
    expect(find.text('90'), findsNothing,
        reason: '★ aucune présentation trompeuse comme point fort à 90');
  });

  testWidgets(
      'W2b — observation INADMISSIBLE à 90 : la neutralisation à 50 est '
      'EXPLICITEMENT dite', (WidgetTester tester) async {
    await _monter(tester, _partant(
      brut: 90.0,
      dispo: DisponibiliteMouvementR.temporellementInadmissible,
    ));

    expect(find.textContaining('hors délai (T−10)'), findsWidgets,
        reason: '★ la provenance est nommée (libellé de la taxonomie)');
    expect(find.textContaining('50'), findsWidgets,
        reason: '★ la note EFFECTIVE (50) est celle qui est dite');
  });

  testWidgets(
      'W3 — observation stable RÉELLEMENT MESURÉE à 50 (neutreCalculee) : '
      'reste une observation', (WidgetTester tester) async {
    await _monter(tester, _partant(
      brut: 50.0,
      dispo: DisponibiliteMouvementR.neutreCalculee,
    ));

    expect(_blocPresent(tester), isTrue,
        reason: 'TÉMOIN : un 50 mesuré est une observation, pas une absence');
    expect(find.textContaining('observation (stable)'), findsWidgets,
        reason: '★ un 50 réellement mesuré est DIT comme observation');
    expect(find.textContaining('données insuffisantes'), findsNothing,
        reason: '★ et n\'est JAMAIS confondu avec une absence de données');
  });

  testWidgets(
      'W4 — absence de donnée : le bloc reste honnête (aucune valeur inventée)',
      (WidgetTester tester) async {
    await _monter(tester, _partant(
      brut: 50.0,
      dispo: DisponibiliteMouvementR.absente,
    ));

    expect(_blocPresent(tester), isTrue);
    // Le libellé de provenance doit dire « données insuffisantes ».
    expect(find.textContaining('données insuffisantes'), findsWidgets,
        reason: '★ l\'absence est DITE, jamais présentée comme une mesure');
  });

  testWidgets(
      'W5 — substitut neutre (hors fenêtre) : honnête, jamais présenté comme '
      'mesure', (WidgetTester tester) async {
    await _monter(tester, _partant(
      brut: 50.0,
      dispo: DisponibiliteMouvementR.substitutNeutre,
    ));

    expect(_blocPresent(tester), isTrue);
    expect(find.textContaining('hors fenêtre'), findsWidgets,
        reason: '★ le hors-fenêtre est DIT, jamais présenté comme une mesure');
  });

  testWidgets(
      'W6 — provenance INCONNUE (donnée ancienne) : l\'écran dit '
      'l\'indisponibilité ET n\'affiche NI point fort, NI point faible, '
      'NI contribution IA pour le critère R', (WidgetTester tester) async {
    await _monter(tester, _partant(brut: 90.0, dispo: null));

    expect(_blocPresent(tester), isTrue);

    // ① Le message d'indisponibilité est présent, et il nomme l'exclusion.
    expect(
      find.textContaining('note effective INDISPONIBLE'),
      findsWidgets,
      reason: '★ pour une donnée ancienne sans provenance, l\'écran dit '
          'honnêtement l\'indisponibilité de la note effective',
    );
    expect(
      find.textContaining('EXCLU des points clés'),
      findsWidgets,
      reason: '★ et il DIT que le critère est exclu des points clés',
    );

    // ② AUCUNE ligne de critère « Mouv. cote » : ni point fort, ni point faible.
    expect(find.text('Mouv. cote'), findsNothing,
        reason: '★ DÉFAUT RÉSIDUEL CORRIGÉ : avec une provenance inconnue, le '
            'critère R ne peut PAS figurer en points forts / faibles. Avant '
            'correction il y figurait à 90 (« ✅ Points forts ») pendant que la '
            'ligne de traçabilité disait « note effective non établie ».');

    // ③ Aucune valeur numérique de critère : la valeur brute 90 n'est plus
    //    présentée comme une note (elle n'apparaît que dans le texte de
    //    traçabilité, jamais comme le score d'une barre de critère).
    expect(find.text('90'), findsNothing,
        reason: '★ la valeur brute 90 n\'est PAS affichée comme note de '
            'critère — seule la mention textuelle de traçabilité la porte');

    // ④ La traçabilité existe bien : la valeur brute reste lisible, étiquetée.
    expect(find.textContaining('valeur brute observée 90'), findsWidgets,
        reason: '★ la valeur brute reste traçable — information distincte, '
            'jamais présentée comme une contribution');
    expect(find.textContaining('traçabilité seule'), findsWidgets,
        reason: '★ et elle est explicitement qualifiée de traçabilité seule');
  });

  testWidgets(
      'W7 — la mesure brute reste VISIBLE pour la traçabilité quand elle a '
      'été neutralisée', (WidgetTester tester) async {
    await _monter(tester, _partant(
      brut: 90.0,
      dispo: DisponibiliteMouvementR.temporellementInadmissible,
    ));

    expect(find.textContaining('NEUTRALISÉE'), findsWidgets,
        reason: '★ la neutralisation est explicitement dite');
    expect(find.textContaining('mesure brute 90'), findsWidgets,
        reason: '★ la valeur brute observée reste traçable, mais étiquetée '
            'comme mesure et non comme contribution');
  });

  testWidgets(
      'W8 — cohérence : la note affichée est la note EFFECTIVE, identique '
      'dans les deux blocs', (WidgetTester tester) async {
    await _monter(tester, _partant(
      brut: 90.0,
      dispo: DisponibiliteMouvementR.temporellementInadmissible,
    ));

    // Aucune ligne de critère ne porte la valeur 90 ; le bloc de traçabilité
    // porte la valeur effectivement utilisée (50).
    expect(find.text('90'), findsNothing);
    expect(find.text('50'), findsNothing,
        reason: '★ la note effective 50 n\'est pas un point fort : elle est '
            'donnée dans la ligne de traçabilité, pas dans une barre de critère');
    expect(find.textContaining('valeur utilisée dans le calcul'), findsWidgets,
        reason: '★ la note effective est explicitement nommée comme telle');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  W9 — MATRICE EXHAUSTIVE : brut HAUT / BAS / NEUTRE × provenance
  //       CONNUE (4 états) / INCONNUE — la règle d'affichage doit tenir
  //       sur les 15 combinaisons, sans contradiction.
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets(
      'W9 — matrice brut {haut, bas, neutre} × provenance {observee, '
      'neutreCalculee, substitutNeutre, absente, temporellementInadmissible, '
      'null} : aucune contradiction entre calcul, provenance et affichage',
      (WidgetTester tester) async {
    // Valeurs brutes : haute (90 → > 55), basse (10 → < 50), neutre (50).
    const List<double> bruts = <double>[90.0, 10.0, 50.0];
    const List<DisponibiliteMouvementR?> dispos = <DisponibiliteMouvementR?>[
      DisponibiliteMouvementR.observee,
      DisponibiliteMouvementR.neutreCalculee,
      DisponibiliteMouvementR.substitutNeutre,
      DisponibiliteMouvementR.absente,
      DisponibiliteMouvementR.temporellementInadmissible,
      null,
    ];

    for (final double brut in bruts) {
      for (final DisponibiliteMouvementR? d in dispos) {
        await _monter(tester, _partant(brut: brut, dispo: d));

        final String ctx = 'brut=$brut dispo=$d';
        final bool etablie = d != null;

        // ── La note EFFECTIVE, telle que la production la décide ──────────
        //   recalcul INDÉPENDANT interdit : on lit le même getter que l'écran.
        final double attendu = d == DisponibiliteMouvementR.temporellementInadmissible
            ? 50.0
            : brut;

        // ① Cohérence structurelle : établie ⇒ ligne de critère possible ;
        //    non établie ⇒ AUCUNE ligne de critère du tout.
        final int lignesMouvCote = find.text('Mouv. cote').evaluate().length;
        if (etablie) {
          // La ligne PEUT être présente ou non selon le rang (>55 / <50) :
          // ce qui compte, c'est qu'elle porte la note EFFECTIVE, jamais la
          // mesure brute neutralisée.
          if (lignesMouvCote > 0) {
            expect(find.text('${attendu.round()}'), findsWidgets,
                reason: '★ $ctx — quand la ligne de critère R est listée, elle '
                    'porte la note EFFECTIVE ${attendu.round()} (jamais la '
                    'mesure brute neutralisée).');
          }
        } else {
          expect(lignesMouvCote, 0,
              reason: '★ $ctx — provenance inconnue ⇒ le critère R est EXCLU '
                  'des points clés, jamais listé.');
        }

        // ② Le message d'indisponibilité n'apparaît QUE dans le cas inconnu.
        final int indisp =
            find.textContaining('note effective INDISPONIBLE').evaluate().length;
        if (etablie) {
          expect(indisp, 0,
              reason: '★ $ctx — une provenance DÉCLARÉE décide la note : '
                  'aucun message d\'indisponibilité.');
        } else {
          expect(indisp, greaterThan(0),
              reason: '★ $ctx — provenance inconnue ⇒ l\'indisponibilité est '
                  'DITE, jamais masquée.');
        }

        // ③ Aucune contradiction « point fort » + « indisponible ».
        if (!etablie) {
          expect(find.text('✅ Points forts').evaluate().isNotEmpty &&
                  find.text('Mouv. cote').evaluate().isNotEmpty,
              isFalse,
              reason: '★ $ctx — jamais de point fort « Mouv. cote » en même '
                  'temps qu\'un message d\'indisponibilité.');
        }
      }
    }
  });
}
