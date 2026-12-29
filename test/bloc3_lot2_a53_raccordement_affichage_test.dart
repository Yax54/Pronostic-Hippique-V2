// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 2 — A53 (ARBITRAGE) : CLASSEMENT IA ACTIF
//
//  ── DÉFAUT MESURÉ (contrôle indépendant, commit 48ccdb4) ────────────────
//  Le filtrage A53 ne couvrait que les chemins PERSISTÉS (mémoire IA). Les
//  chemins qui PRODUISENT le pronostic AFFICHÉ transmettaient encore la course
//  ENTIÈRE au moteur :
//      zone_turf_service.dart:2962   analyserCourse(courseTmp)
//      zone_turf_service.dart:3448   analyserCourse(course)
//      ia_pronostic_engine.dart:2393 genererPronostic → analyserCourse
//      ia_pronostic_engine.dart:539  extraireScoresCriteres
//      zt_models.dart:2132           partantsParRangIA triait TOUS les chevaux
//  Un cheval DISQUALIFIE recevait donc un rang IA, un score exploitable, et
//  ENTRYAIT DANS LA NORMALISATION min/max des autres chevaux
//  (`_normaliserScores` prend le min et le max de tous les chevaux reçus).
//
//  ── ARBITRAGE ────────────────────────────────────────────────────────────
//  Filtrage EN AMONT, sur une copie de travail, moteur GELÉ.
//  DEUX LISTES : `partants` (officielle, complète) et `partantsActifsIA`
//  (classement actif, hors course exclus). Aucune suppression officielle.
//
//  ⚠️ AUCUNE FORMULE, AUCUN POIDS, AUCUN SEUIL, AUCUN DES 19 CRITÈRES n'est
//     touché : seul le périmètre des partants TRANSMIS au moteur change.
// ═══════════════════════════════════════════════════════════════════════════
import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/services/instantane_t0.dart';
import 'package:pronostic_hippique/services/recherche/score_brut_v6.dart';
import 'package:pronostic_hippique/services/recommandation_pari_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// Partant synthétique. `cote` distincte pour que les scores ne soient pas
  /// tous égaux (sans quoi `_normaliserScores` sortirait par `range <= 1.0`).
  ZtPartant partant(String n, String statut, {String? cote, String? musique}) =>
      ZtPartant(
        numero: n,
        nom: 'CHEVAL_$n',
        driver: 'D$n',
        entraineur: 'E$n',
        proprietaire: 'P$n',
        gains: '10000',
        record: '1\'15"0',
        musique: musique ?? '1a 2a 3a',
        cote: cote ?? '5.0',
        ageSexe: '5H',
        statutPmu: statut,
      );

  ZtCourse course(List<ZtPartant> partants, {int? declares}) => ZtCourse(
        numCourse: 1,
        // ★ HARNAIS — ancre au format `R<n>C<n>` exigé par l'adaptateur
        //   d'identité T₀ (`numerosDepuisAnchor`). Avec « 11 », toute capture
        //   était refusée sur `ancre_illisible` — mesuré, pas supposé.
        anchor: 'R1C1',
        nom: 'PRIX A53 AFFICHAGE',
        heure: '14:30',
        distance: '2850m',
        prix: '30000',
        type: 'Trot Attelé',
        piste: 'bon',
        categorie: 'Course D',
        isQuinte: false,
        pronosticZt: const <int>[1],
        dateStr: '01012027',
        nombreDeclaresPartants: declares,
        partants: partants,
      );

  // ═════════════════════════════════════════════════════════════════════════
  //  SCÉNARIO 8a — DEUX LISTES SÉPARÉES
  // ═════════════════════════════════════════════════════════════════════════
  test('A53-A1 — liste officielle COMPLÈTE, classement IA ACTIF sans le DQ',
      () {
    final ZtCourse c = course(<ZtPartant>[
      partant('1', 'PARTANT', cote: '3.0'),
      partant('2', 'DISQUALIFIE', cote: '9.0'),
      partant('3', 'PARTANT', cote: '12.0'),
    ], declares: 3);

    // Liste OFFICIELLE : rien n'est supprimé, le statut reste lisible.
    expect(c.partants.map((p) => p.numero).toList(), <String>['1', '2', '3'],
        reason: 'la liste officielle conserve TOUS les chevaux publiés');
    expect(c.partants[1].statutPmu, 'DISQUALIFIE',
        reason: 'le statut officiel est conservé — « DQ — Disqualifié » '
            'reste affichable');

    // Classement ACTIF : le disqualifié n'y figure pas.
    expect(c.partantsActifsIA.map((p) => p.numero).toList(), <String>['1', '3'],
        reason: 'le classement IA actif exclut le cheval hors course');
    expect(c.partantsActifsIA.any((p) => p.numero == '2'), isFalse);

    // L'effectif réglementaire survit à la copie de travail.
    expect(c.courseAnalyseIA.nombreDeclaresPartants, 3,
        reason: 'ARB-57 : la copie de travail conserve l\'effectif officiel');
    expect(c.courseAnalyseIA.partants.length, 2);
    // La course d'origine n'est PAS modifiée par la copie de travail.
    expect(c.partants.length, 3,
        reason: 'aucune suppression dans la course d\'origine');

    // ignore: avoid_print
    print('MESURE-A53-A1 officiels=${c.partants.length} '
        'actifs=${c.partantsActifsIA.length}');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  SCÉNARIO 4 — MESURE CENTRALE : le DQ n'influence PLUS les scores
  //  des chevaux actifs (il n'entre pas dans la normalisation min/max).
  // ═════════════════════════════════════════════════════════════════════════
  test('A53-A2 — modifier le CHEVAL DISQUALIFIÉ ne change AUCUN score actif',
      () {
    final List<ZtPartant> actifs = <ZtPartant>[
      partant('1', 'PARTANT', cote: '3.0'),
      partant('3', 'PARTANT', cote: '12.0'),
      partant('4', 'PARTANT', cote: '7.0'),
    ];

    // Référence : les trois actifs seuls (aucun cheval hors course).
    final ZtCourse reference = course(actifs, declares: 4);
    final List<ZtPartant> refClasses =
        IaPronosticEngine.analyserCourse(reference.courseAnalyseIA);
    final Map<String, double> refScores = <String, double>{
      for (final p in refClasses) p.numero: p.scoreIA,
    };
    final Map<String, int> refRangs = <String, int>{
      for (final p in refClasses) p.numero: p.rang,
    };

    // Même course, PLUS un cheval disqualifié aux caractéristiques
    // EXTRÊMES (cote et musique très éloignées) : s'il entrait dans la
    // normalisation, le min/max — donc les scores — changeraient.
    final ZtCourse avecDqExtreme = course(<ZtPartant>[
      partant('1', 'PARTANT', cote: '3.0'),
      partant('2', 'DISQUALIFIE', cote: '99.0', musique: '9a 9a 9a 9a 9a'),
      partant('3', 'PARTANT', cote: '12.0'),
      partant('4', 'PARTANT', cote: '7.0'),
    ], declares: 4);
    final List<ZtPartant> avecClasses =
        IaPronosticEngine.analyserCourse(avecDqExtreme.courseAnalyseIA);
    final Map<String, double> avecScores = <String, double>{
      for (final p in avecClasses) p.numero: p.scoreIA,
    };
    final Map<String, int> avecRangs = <String, int>{
      for (final p in avecClasses) p.numero: p.rang,
    };

    // Le disqualifié n'est pas dans le résultat.
    expect(avecScores.containsKey('2'), isFalse,
        reason: 'aucun score IA exploitable pour un cheval hors course');
    expect(avecRangs.containsKey('2'), isFalse,
        reason: 'aucun rang IA attribué au cheval exclu');

    // Les scores des actifs sont IDENTIQUES au chiffre près.
    expect(avecScores, refScores,
        reason: 'PREUVE ROUGE AVANT L\'ARBITRAGE : le DQ entrait dans la '
            'normalisation min/max de _normaliserScores et déplaçait les '
            'scores des autres chevaux');
    expect(avecRangs, refRangs,
        reason: 'le classement des actifs est inchangé');

    // Et la liste officielle, elle, contient toujours les quatre chevaux.
    expect(avecDqExtreme.partants.length, 4);
    expect(avecDqExtreme.partants.map((p) => p.numero).toList(),
        <String>['1', '2', '3', '4']);

    // ignore: avoid_print
    print('MESURE-A53-A2 actifs=${avecScores.length} '
        'scoresIdentiques=${avecScores.toString() == refScores.toString()}');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  SCÉNARIO 1 — TOUS ACTIFS : résultat strictement identique
  // ═════════════════════════════════════════════════════════════════════════
  test('A53-A3 — tous les chevaux actifs : courseAnalyseIA rend la MÊME course',
      () {
    final ZtCourse tousActifs = course(<ZtPartant>[
      partant('1', 'PARTANT', cote: '3.0'),
      partant('2', 'PARTANT', cote: '9.0'),
      partant('3', 'PARTANT', cote: '12.0'),
    ], declares: 3);

    expect(tousActifs.partantsActifsIA.length, 3);
    // Aucun cheval exclu ⇒ la copie de travail est la course elle-même.
    expect(identical(tousActifs.courseAnalyseIA, tousActifs), isTrue,
        reason: 'aucune copie inutile quand aucun cheval n\'est hors course');

    final List<ZtPartant> classes =
        IaPronosticEngine.analyserCourse(tousActifs.courseAnalyseIA);
    expect(classes.map((p) => p.numero).toSet(),
        <String>{'1', '2', '3'});
    expect(classes.length, 3);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  SCÉNARIO 5 — LE CLASSEMENT partantsParRangIA NE CONTIENT PLUS DE DQ
  //  et n'ATTRIBUE aucun rang au cheval exclu (pas de relégation en fin).
  // ═════════════════════════════════════════════════════════════════════════
  test('A53-A4 — partantsParRangIA exclut le DQ (ni rang, ni dernière place)',
      () {
    final ZtCourse avecDq = course(<ZtPartant>[
      partant('1', 'PARTANT', cote: '3.0'),
      partant('2', 'DISQUALIFIE', cote: '2.0'),
      partant('3', 'PARTANT', cote: '12.0'),
    ], declares: 3);

    final List<ZtPartant> classes =
        IaPronosticEngine.analyserCourse(avecDq.courseAnalyseIA);
    final ZtCourse enrichie =
        avecDq.copyWith(partants: ZtCourse.fusionnerOfficielsEtClassement(
      officiels: avecDq.partants,
      actifsClasses: classes,
    ));

    // Liste officielle : 3 chevaux, le DQ conserve son statut.
    expect(enrichie.partants.length, 3,
        reason: 'la liste officielle reste complète après analyse');
    expect(
        enrichie.partants
            .firstWhere((p) => p.numero == '2')
            .statutPmu,
        'DISQUALIFIE');

    // Classement IA : 2 chevaux seulement, aucun n'est le n°2.
    final List<ZtPartant> classement = enrichie.partantsParRangIA;
    expect(classement.length, 2,
        reason: 'PREUVE ROUGE AVANT L\'ARBITRAGE : partantsParRangIA triait '
            'les TROIS chevaux et attribuait un rang au disqualifié');
    expect(classement.map((p) => p.numero).toList(), <String>['1', '3'],
        reason: 'le DQ n\'est pas relégué en dernière position : il est ABSENT '
            'du classement actif');
    expect(classement.map((p) => p.rang).toList(), <int>[1, 2],
        reason: 'les rangs du classement actif sont 1 et 2');

    // ignore: avoid_print
    print('MESURE-A53-A4 classementActif='
        '${classement.map((p) => p.numero).toList()} '
        'rangs=${classement.map((p) => p.rang).toList()}');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  SCÉNARIO 9 — TOUS LES CHEVAUX HORS COURSE : aucune exception,
  //  abstention explicite (états existants réutilisés).
  // ═════════════════════════════════════════════════════════════════════════
  test('A53-A5 — tous hors course : classement vide, abstention, aucune exception',
      () {
    final ZtCourse tousHorsCourse = course(<ZtPartant>[
      partant('1', 'DISQUALIFIE'),
      partant('2', 'NON_PARTANT'),
    ], declares: 2);

    expect(tousHorsCourse.partantsActifsIA, isEmpty,
        reason: 'aucun cheval actif');
    expect(tousHorsCourse.partantsParRangIA, isEmpty,
        reason: 'le classement IA actif est vide');
    expect(tousHorsCourse.partants.length, 2,
        reason: 'la liste officielle reste complète');

    // Le moteur ne reçoit aucun partant ⇒ il rend une liste vide, sans lever.
    final List<ZtPartant> classes =
        IaPronosticEngine.analyserCourse(tousHorsCourse.courseAnalyseIA);
    expect(classes, isEmpty);

    // La cascade de recommandation DOIT s'abstenir, sans `.first` sur liste vide.
    final RecommandationPari reco = cascadeRecommandation(
      course: tousHorsCourse,
      seuils: SeuilsConfianceAdaptatifs(),
      scoreConf: 80.0,
      score2nd: 70.0,
      score3: 60.0,
      score4: 50.0,
      coteTop: 4.0,
    );
    expect(reco.typePari, 'À surveiller',
        reason: 'PREUVE ROUGE AVANT L\'ARBITRAGE : la garde portait sur '
            'course.partants (non vide) et les branches .first levaient');
    expect(reco.nbNumeros, 0);

    // ignore: avoid_print
    print('MESURE-A53-A5 actifs=0 classement=0 reco=${reco.typePari}');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  SCÉNARIO 6 — RECOMMANDATION : aucun DQ dans les numéros conseillés
  // ═════════════════════════════════════════════════════════════════════════
  test('A53-A6 — la recommandation ne propose jamais un cheval disqualifié', () {
    final ZtCourse avecDq = course(<ZtPartant>[
      partant('1', 'PARTANT', cote: '3.0'),
      partant('2', 'DISQUALIFIE', cote: '1.5'),
      partant('3', 'PARTANT', cote: '12.0'),
      partant('4', 'PARTANT', cote: '7.0'),
    ], declares: 4);

    final List<ZtPartant> classes =
        IaPronosticEngine.analyserCourse(avecDq.courseAnalyseIA);
    final ZtCourse enrichie =
        avecDq.copyWith(partants: ZtCourse.fusionnerOfficielsEtClassement(
      officiels: avecDq.partants,
      actifsClasses: classes,
    ));

    final RecommandationPari reco = cascadeRecommandation(
      course: enrichie,
      seuils: SeuilsConfianceAdaptatifs(),
      scoreConf: 85.0,
      score2nd: 60.0,
      score3: 55.0,
      score4: 50.0,
      coteTop: 3.0,
    );

    // Le n°2 (cote la plus courte !) ne doit apparaître nulle part.
    expect(reco.conseil.contains('N°2 '), isFalse,
        reason: 'PREUVE ROUGE AVANT L\'ARBITRAGE : le classement complet '
            'plaçait le n°2 (cote 1.5) en tête et la cascade le proposait');
    expect(
      enrichie.partantsParRangIA.map((p) => p.numero).toList().contains('2'),
      isFalse,
    );

    // ignore: avoid_print
    print('MESURE-A53-A6 reco=${reco.typePari} conseil=${reco.conseil}');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  SCÉNARIO 2 — cheval disqualifié AVANT le premier calcul
  //  SCÉNARIO 7 — première mémorisation depuis un pari (critères extraits)
  // ═════════════════════════════════════════════════════════════════════════
  test('A53-A7 — extraireScoresCriteres sur la copie filtrée : aucun critère du DQ',
      () {
    final ZtCourse avecDq = course(<ZtPartant>[
      partant('1', 'PARTANT', cote: '3.0'),
      partant('2', 'DISQUALIFIE', cote: '9.0'),
      partant('3', 'PARTANT', cote: '12.0'),
    ], declares: 3);

    // Ce que fait désormais `bet_bottom_sheet` à la première mémorisation.
    final Map<String, dynamic> criteres = IaPronosticEngine
        .extraireScoresCriteres(avecDq.courseAnalyseIA)
        .cast<String, dynamic>();
    expect(criteres.keys.toList()..sort(), <String>['1', '3'],
        reason: 'PREUVE ROUGE AVANT L\'ARBITRAGE : extraireScoresCriteres '
            'lisait course.partants ENTIER et calculait le n°2');

    // Contre-épreuve : la liste officielle, elle, porte toujours les 3.
    expect(avecDq.partants.length, 3);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  SCÉNARIO 3 / 10 — HISTORIQUE ET EFFECTIFS RÉGLEMENTAIRES CONSERVÉS
  // ═════════════════════════════════════════════════════════════════════════
  test('A53-A8 — l\'effectif réglementaire traverse la copie de travail', () {
    final ZtCourse huit = course(<ZtPartant>[
      partant('1', 'PARTANT'),
      partant('2', 'PARTANT'),
      partant('3', 'PARTANT'),
      partant('4', 'DISQUALIFIE'),
      partant('5', 'PARTANT'),
      partant('6', 'PARTANT'),
      partant('7', 'PARTANT'),
      partant('8', 'PARTANT'),
    ], declares: 8);

    expect(huit.nombreDeclaresPartants, 8);
    expect(huit.courseAnalyseIA.nombreDeclaresPartants, 8,
        reason: 'ARB-57 : l\'effectif OFFICIEL ne dépend pas du périmètre analysé');
    expect(huit.courseAnalyseIA.partants.length, 7);
    expect(huit.partantsActifsIA.length, 7);

    // Aller-retour JSON de la copie de travail : l'effectif survit (A53-9).
    expect(
      ZtCourse.fromJson(huit.courseAnalyseIA.toJson())
          .nombreDeclaresPartants,
      8,
    );

    // ignore: avoid_print
    print('MESURE-A53-A8 declaresOfficiels=8 analyses=7');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  SCÉNARIO 8b — NON-RÉGRESSION de `score_brut_v6` : tous les chevaux
  //  actifs ⇒ résultat strictement identique (il filtrait déjà son champ).
  // ═════════════════════════════════════════════════════════════════════════
  test('A53-A9 — score_brut_v6 : tous actifs identique, DQ hors des notes',
      () {
    final ZtCourse tousActifs = course(<ZtPartant>[
      partant('1', 'PARTANT', cote: '3.0'),
      partant('2', 'PARTANT', cote: '9.0'),
      partant('3', 'PARTANT', cote: '12.0'),
    ], declares: 3);

    final bruts = scoresBrutsV6(tousActifs);
    expect(bruts.estDisponible, isTrue);
    expect(bruts.scores.keys.toSet(), <String>{'1', '2', '3'},
        reason: 'tous actifs : les trois chevaux sont notés, comme avant');
    expect(bruts.echelleCoherente, isTrue,
        reason: 'la somme des poids projetés reste celle de la configuration');

    // Référence : la course est intégralement active, donc `partantsActifsIA`
    // == `partants` : la copie de travail est la course elle-même.
    expect(identical(tousActifs.courseAnalyseIA, tousActifs), isTrue);

    // Avec un DQ : les notes ne contiennent AUCUNE entrée pour lui.
    final ZtCourse avecDq = course(<ZtPartant>[
      partant('1', 'PARTANT', cote: '3.0'),
      partant('2', 'DISQUALIFIE', cote: '9.0'),
      partant('3', 'PARTANT', cote: '12.0'),
    ], declares: 3);
    final brutsDq = scoresBrutsV6(avecDq);
    expect(brutsDq.scores.keys.toSet(), <String>{'1', '3'},
        reason: 'PREUVE ROUGE AVANT L\'ARBITRAGE : extraireScoresCriteres était '
            'appelé sur la course ENTIÈRE et notait le disqualifié');
    expect(brutsDq.scores.containsKey('2'), isFalse);

    // ignore: avoid_print
    print('MESURE-A53-A9 tousActifs=${bruts.scores.keys.toList()} '
        'avecDq=${brutsDq.scores.keys.toList()}');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  SCÉNARIO 6b — CAPTURE T₀ : le champ capturé est CELUI RÉELLEMENT ANALYSÉ
  //  (`capturerDepuisPartants` recalcule les bruts sur `course.partants` :
  //   il doit recevoir la même copie filtrée que le moteur).
  // ═════════════════════════════════════════════════════════════════════════
  test('A53-A10 — capture T0 : champ, bruts et classement concordants', () {
    final ZtCourse avecDq = course(<ZtPartant>[
      partant('1', 'PARTANT', cote: '3.0'),
      partant('2', 'DISQUALIFIE', cote: '9.0'),
      partant('3', 'PARTANT', cote: '12.0'),
    ], declares: 3);

    final ZtCourse copie = avecDq.courseAnalyseIA;
    final List<ZtPartant> partantsProduits =
        IaPronosticEngine.analyserCourse(copie);
    expect(partantsProduits.map((p) => p.numero).toList(), <String>['1', '3']);

    // Le champ transmis à la capture est EXACTEMENT celui analysé.
    expect(copie.partants.map((p) => p.numero).toList(), <String>['1', '3'],
        reason: 'la capture reçoit la même copie filtrée que le moteur');

    final CaptureT0 capture = IaPronosticEngine.capturerDepuisPartants(
      copie,
      partantsProduits,
      instantT0: DateTime(2026, 12, 29, 12, 0),
    );

    // Concordance exacte : chevaux analysés == chevaux capturés.
    expect(capture.partants.map((p) => p.numero).toList(), <String>['1', '3'],
        reason: 'aucun cheval hors course dans le champ capturé');
    expect(capture.instantane, isNotNull,
        reason: 'identité résoluble et champ non vide ⇒ capture produite');

    final InstantaneT0 ins = capture.instantane!;
    // Le champ exact de l'instantané est la même liste de numéros.
    expect(ins.champ.numerosAnalyses.toSet(), <String>{'1', '3'},
        reason: 'PREUVE ROUGE AVANT L\'ARBITRAGE : le champ capturé contenait '
            'le n°2 car la course ENTIÈRE était transmise');
    expect(ins.champ.numerosAnalyses.contains('2'), isFalse);

    // Les scores normalisés capturés sont ceux du classement produit.
    final Map<String, double> normalises = <String, double>{
      for (final ScoreNormaliseT0 s in ins.normalises)
        s.numero: s.scoreNormalise,
    };
    expect(normalises.keys.toSet(), <String>{'1', '3'});
    for (final ZtPartant p in partantsProduits) {
      expect(normalises[p.numero], p.scoreIA,
          reason: 'le score capturé est exactement le score affiché');
    }

    // Aucun score brut pour le disqualifié.
    expect(ins.bruts.map((ScoreBrutT0 b) => b.numero).contains('2'), isFalse,
        reason: 'aucun brut capturé pour un cheval hors course');

    // ignore: avoid_print
    print('MESURE-A53-A10 champCapture=${ins.champ.numerosAnalyses} '
        'normalises=${normalises.keys.toList()}');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  SCÉNARIO 4b — ACTUALISATION après disqualification, SANS réintroduction
  //  (le pronostic déjà produit puis recalculé ne retrouve pas le DQ).
  // ═════════════════════════════════════════════════════════════════════════
  test('A53-A11 — actualisation : le DQ apparu après le 1er calcul reste exclu',
      () {
    // État 1 : les trois chevaux sont partants.
    final ZtCourse avant = course(<ZtPartant>[
      partant('1', 'PARTANT', cote: '3.0'),
      partant('2', 'PARTANT', cote: '9.0'),
      partant('3', 'PARTANT', cote: '12.0'),
    ], declares: 3);
    final List<ZtPartant> classes1 =
        IaPronosticEngine.analyserCourse(avant.courseAnalyseIA);
    expect(classes1.length, 3,
        reason: 'au 1er calcul, les trois chevaux sont actifs');

    // État 2 : le n°2 devient officiellement DISQUALIFIE (mêmes données).
    final ZtCourse apres = course(<ZtPartant>[
      partant('1', 'PARTANT', cote: '3.0'),
      partant('2', 'DISQUALIFIE', cote: '9.0'),
      partant('3', 'PARTANT', cote: '12.0'),
    ], declares: 3);
    final List<ZtPartant> classes2 =
        IaPronosticEngine.analyserCourse(apres.courseAnalyseIA);

    expect(classes2.map((p) => p.numero).toList(), <String>['1', '3'],
        reason: 'PREUVE ROUGE AVANT L\'ARBITRAGE : le recalcul réintroduisait '
            'le n°2 dès lors que la course entière était transmise');
    expect(classes2.any((p) => p.numero == '2'), isFalse);
    // Les rangs sont renumérotés sans trou.
    expect(classes2.map((p) => p.rang).toList(), <int>[1, 2]);

    // La liste officielle, elle, conserve le n°2 avec son statut.
    final ZtCourse enrichie =
        apres.copyWith(partants: ZtCourse.fusionnerOfficielsEtClassement(
      officiels: apres.partants,
      actifsClasses: classes2,
    ));
    expect(enrichie.partants.length, 3);
    expect(enrichie.partants.any((p) => p.numero == '2' && p.estHorsCourse),
        isTrue);
    expect(enrichie.partantsParRangIA.map((p) => p.numero).toList(),
        <String>['1', '3']);

    // ignore: avoid_print
    print('MESURE-A53-A11 avant=3 apres=${classes2.length} '
        'officiels=${enrichie.partants.length}');
  });
}
