// ═══════════════════════════════════════════════════════════════════════════
//  AUDIT 24/12/2026 — CONSTAT A14
//  TÉMOIN DISCRIMINANT : LA VALEUR NEUTRE 50 DU CRITÈRE R NE DOIT PLUS SE
//  CONFONDRE AVEC UNE OBSERVATION AUTHENTIQUE
//
//  ── LE DÉFAUT MESURÉ AVANT CORRECTION ───────────────────────────────────
//  `p.scoreMouvementCote = score ?? 50.0` (IApronosticEngine.analyserCourse et
//  analyserCourseAvecCriteres) coalesçait TROIS situations dans la même valeur
//  50,0 :
//    (a) observation RÉELLE et stable — barème `MouvementCote.scoreIA`,
//        `return 50.0; // Stable`, variation dans ]−10 %, +10 % [ ;
//    (b) valeur de REMPLACEMENT hors fenêtre d'activation de R (30 min) ;
//    (c) donnée ABSENTE — `scoreCritereR()` rend `null`.
//  `ZtPartant.labelMouvementCote` traitait 50,0 comme « hors fenêtre » : un
//  mouvement authentiquement mesuré et stable était donc présenté comme
//  ABSENT (a → c), et une absence recevait la même note de critère qu'une
//  mesure.
//
//  ── CE QUE CE FICHIER DÉMONTRE APRÈS CORRECTION ──────────────────────────
//  T1  stable réellement mesuré  ⇒ neutreCalculee, label 'stable' (OBSERVATION)
//  T2  aucune preuve dans la fenêtre ⇒ absente, label null
//  T3  hors fenêtre ⇒ substitutNeutre, label null
//  T4  preuve postérieure à T−10 ⇒ temporellementInadmissible
//  T5  preuve admissible (T−20, −60 %) ⇒ observee, score 90.0
//  T6  les DEUX sites d'alimentation déclarent l'origine
//  T7  la VALEUR numérique est inchangée (50,0 reste 50,0) et le poids du
//      critère R n'est pas touché
//  T8  l'origine survit au copyWith et le barème/la fenêtre sont intacts
//
//  ⚠️ Aucune modification du barème `MouvementCote.scoreIA`, du poids
//     `mouvCote`, de la formule composite, de `scoreCritereR`, de
//     `estDansFenetre` (30 min) ni des sept seuils D4.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/cote_tracker_service.dart';
import 'package:pronostic_hippique/services/disponibilite_mouvement_r.dart';
import 'package:pronostic_hippique/services/elo_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';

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

/// Course dont le départ est à [minutesAvantDepart] de MAINTENANT : c'est ce
/// qui décide si `estDansFenetre` (horloge réelle) est vrai. La prémisse est
/// vérifiée par assertion dans chaque témoin — un test dont la prémisse est
/// fausse doit échouer bruyamment, pas passer à vide.
ZtCourse _course({int minutesAvantDepart = 20, int nbPartants = 4}) {
  final depart = DateTime.now().add(Duration(minutes: minutesAvantDepart));
  final dateJour = '${depart.day.toString().padLeft(2, '0')}'
      '${depart.month.toString().padLeft(2, '0')}'
      '${depart.year}';
  final heure = '${depart.hour.toString().padLeft(2, '0')}:'
      '${depart.minute.toString().padLeft(2, '0')}';
  return ZtCourse(
    numCourse: 3,
    anchor: 'R1C3',
    nom: 'PRIX_A14',
    heure: heure,
    distance: '2700',
    prix: '50000',
    type: 'Trot Attelé',
    piste: 'Sable',
    categorie: 'D',
    isQuinte: true,
    pronosticZt: const [1, 2, 3, 4],
    partants: List.generate(nbPartants, (i) => _p(i + 1)),
    dateStr: dateJour,
  );
}

String _cle(ZtCourse c) => 'R1C${c.numCourse}_${c.dateStr}';

void _injecter(
  ZtCourse c, {
  required double variationPct,
  required int minutesAvantDepart,
  int nbPartants = 4,
}) {
  final depart = c.heureDateTime;
  final dernier = depart.subtract(Duration(minutes: minutesAvantDepart));
  final premier = dernier.subtract(const Duration(minutes: 5));
  CoteTrackerService.instance.chargerMouvementsDepuisMapIsolate(
    <String, dynamic>{
      _cle(c): <Map<String, dynamic>>[
        for (var n = 1; n <= nbPartants; n++)
          <String, dynamic>{
            'numero': '$n',
            'nom': 'CHEVAL_$n',
            'coteDebut': 5.0,
            'coteCourante': 5.0 * (1 + variationPct / 100.0),
            'variationPct': variationPct,
            'premierSnap': premier.millisecondsSinceEpoch,
            'dernierSnap': dernier.millisecondsSinceEpoch,
            'nbSnapshots': 4,
          },
      ],
    },
  );
}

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

  // ── T1 ────────────────────────────────────────────────────────────────
  test('T1 — mouvement RÉELLEMENT STABLE : déclaré OBSERVATION, jamais absent',
      () {
    final c = _course();
    expect(CoteTrackerService.instance.estDansFenetre(c), isTrue,
        reason: 'Prémisse : la fenêtre des 30 min doit être ouverte.');

    // Variation +3 % : dans le palier « Stable » du barème ⇒ scoreIA = 50,0.
    _injecter(c, variationPct: 3.0, minutesAvantDepart: 20);

    final partants = IaPronosticEngine.analyserCourse(c);
    expect(partants, isNotEmpty);

    for (final p in partants) {
      expect(p.scoreMouvementCote, 50.0,
          reason: 'Le barème rend 50,0 pour un palier stable (inchangé).');
      expect(p.disponibiliteMouvementR,
          DisponibiliteMouvementR.neutreCalculee,
          reason: 'AVANT correction, cette observation était indiscernable '
              'd\'une absence de donnée.');
      expect(p.labelMouvementCote, 'stable',
          reason: 'AVANT correction, ce libellé était null (« hors '
              'fenêtre ») : un mouvement mesuré était présenté comme ABSENT.');
      expect(estObservationMouvementR(p.disponibiliteMouvementR), isTrue);
    }
  });

  // ── T2 ────────────────────────────────────────────────────────────────
  test('T2 — aucune preuve dans la fenêtre : déclaré ABSENT, jamais « stable »',
      () {
    final c = _course();
    expect(CoteTrackerService.instance.estDansFenetre(c), isTrue);

    final partants = IaPronosticEngine.analyserCourse(c);
    for (final p in partants) {
      expect(p.scoreMouvementCote, 50.0,
          reason: 'La valeur neutre de remplacement reste 50,0.');
      expect(p.disponibiliteMouvementR, DisponibiliteMouvementR.absente,
          reason: 'Aucune preuve ⇒ absente. On ne fabrique aucune provenance.');
      expect(p.labelMouvementCote, isNull,
          reason: 'Une absence ne doit pas être présentée comme une mesure.');
      expect(estObservationMouvementR(p.disponibiliteMouvementR), isFalse);
    }
  });

  // ── T3 ────────────────────────────────────────────────────────────────
  test('T3 — hors fenêtre des 30 min : la neutralité est un SUBSTITUT', () {
    final c = _course(minutesAvantDepart: 60);
    expect(CoteTrackerService.instance.estDansFenetre(c), isFalse,
        reason: 'Prémisse : 60 min avant le départ ⇒ hors fenêtre.');

    // Une preuve existe, mais elle ne doit pas être présentée comme mesurée :
    // hors fenêtre, la neutralité 50,0 est une DÉCISION, pas une mesure.
    _injecter(c, variationPct: -60.0, minutesAvantDepart: 45);

    final partants = IaPronosticEngine.analyserCourse(c);
    for (final p in partants) {
      expect(p.scoreMouvementCote, 50.0,
          reason: 'Comportement historique inchangé : hors fenêtre ⇒ 50,0.');
      expect(p.disponibiliteMouvementR,
          DisponibiliteMouvementR.substitutNeutre);
      expect(p.labelMouvementCote, isNull);
      expect(estObservationMouvementR(p.disponibiliteMouvementR), isFalse,
          reason: 'Une valeur de remplacement ne doit jamais passer pour une '
              'observation réelle.');
    }
  });

  // ── T4 ────────────────────────────────────────────────────────────────
  test('T4 — preuve POSTÉRIEURE à T−10 : déclarée temporellement INADMISSIBLE',
      () {
    final c = _course(minutesAvantDepart: 20);
    expect(CoteTrackerService.instance.estDansFenetre(c), isTrue);

    // Acquise à T−4 : dans la fenêtre des 30 min, mais APRÈS le verrou T−10.
    _injecter(c, variationPct: -60.0, minutesAvantDepart: 4);

    final partants = IaPronosticEngine.analyserCourse(c);
    for (final p in partants) {
      // ⚠️ La VALEUR reste celle du comportement historique (90,0) : aucune
      //    fenêtre temporelle validée n'est modifiée ici.
      expect(p.scoreMouvementCote, 90.0,
          reason: 'Comportement historique de production : la preuve tardive '
              'est conservée (PMU-4), elle n\'est pas effacée.');
      expect(p.disponibiliteMouvementR,
          DisponibiliteMouvementR.temporellementInadmissible,
          reason: 'ARB-51 §3 : « ne jamais présenter la donnée comme '
              'admissible ».');
      expect(estObservationMouvementR(p.disponibiliteMouvementR), isFalse,
          reason: 'Une donnée hors délai ne satisfait pas une condition '
              'exigeant une observation admissible.');
    }
  });

  // ── T5 ────────────────────────────────────────────────────────────────
  test('T5 — preuve ADMISSIBLE (T−20, −60 %) : déclarée OBSERVATION', () {
    final c = _course(minutesAvantDepart: 20);
    _injecter(c, variationPct: -60.0, minutesAvantDepart: 20);

    final partants = IaPronosticEngine.analyserCourse(c);
    for (final p in partants) {
      expect(p.scoreMouvementCote, 90.0, reason: 'Barème inchangé.');
      expect(p.disponibiliteMouvementR, DisponibiliteMouvementR.observee);
      expect(p.labelMouvementCote, 'effondrement');
      expect(estObservationMouvementR(p.disponibiliteMouvementR), isTrue);
    }
  });

  // ── T6 ────────────────────────────────────────────────────────────────
  test('T6 — les DEUX sites d\'alimentation déclarent l\'origine', () {
    final c = _course();
    _injecter(c, variationPct: 2.0, minutesAvantDepart: 20);

    final parAnalyserCourse = IaPronosticEngine.analyserCourse(c);
    final (parAvecCriteres, _) =
        IaPronosticEngine.analyserCourseAvecCriteres(c);

    for (final liste in <List<ZtPartant>>[parAnalyserCourse, parAvecCriteres]) {
      expect(liste, isNotEmpty);
      for (final p in liste) {
        expect(p.disponibiliteMouvementR, isNotNull,
            reason: 'analyserCourse ET analyserCourseAvecCriteres (chemin des '
                'trois producteurs persistés) doivent déclarer l\'origine.');
        expect(p.disponibiliteMouvementR,
            DisponibiliteMouvementR.neutreCalculee);
      }
    }
  });

  // ── T7 ────────────────────────────────────────────────────────────────
  test('T7 — gardes structurelles : valeur, barème et fenêtre intacts', () {
    final moteur = File('lib/services/ia_pronostic_engine.dart')
        .readAsStringSync();
    // Les deux sites déclarent l'origine…
    expect('_origineMouvementR('.allMatches(moteur).length,
        greaterThanOrEqualTo(3),
        reason: 'helper + deux sites d\'alimentation');
    expect(moteur.contains('p.scoreMouvementCote = scoreBrut ?? 50.0;'),
        isTrue,
        reason: 'la VALEUR reste exactement `score ?? 50.0`');
    // …et la neutralisation à 50 reste celle de la politique existante.
    expect(moteur.contains('p.scoreMouvementCote = 50.0; // hors fenêtre = neutre'),
        isTrue);

    // Le barème du critère R n'est PAS modifié.
    final cote = File('lib/services/cote_tracker_service.dart')
        .readAsStringSync();
    expect(cote.contains('if (variationPct <= -40) return 90.0;'), isTrue);
    expect(cote.contains('if (variationPct >=  10) return 38.0;'), isTrue);
    expect(cote.contains('return 50.0;  // Stable'), isTrue,
        reason: 'le palier neutre du barème doit rester 50.0');
    // La fenêtre de 30 min n'est PAS modifiée.
    expect(cote.contains('return diff >= 0 && diff <= 30;'), isTrue);

    // Le modèle porte le champ, le libellé le consulte, copyWith le transporte.
    final zt = File('lib/models/zt_models.dart').readAsStringSync();
    expect(zt.contains('DisponibiliteMouvementR? disponibiliteMouvementR;'),
        isTrue);
    expect(zt.contains('disponibiliteMouvementR ?? this.disponibiliteMouvementR'),
        isTrue);
    expect(
        zt.contains(
            'disponibiliteMouvementR == DisponibiliteMouvementR.neutreCalculee'),
        isTrue,
        reason: 'le libellé doit distinguer l\'observation stable de l\'absence');
  });

  // ── T8 ────────────────────────────────────────────────────────────────
  test('T8 — l\'origine survit au copyWith (comme la valeur, Z2-D)', () {
    final p = _p(1);
    p.scoreMouvementCote = 50.0;
    p.disponibiliteMouvementR = DisponibiliteMouvementR.neutreCalculee;

    final copie = p.copyWith(scoreIA: 88.0);
    expect(copie.scoreMouvementCote, 50.0);
    expect(copie.disponibiliteMouvementR,
        DisponibiliteMouvementR.neutreCalculee,
        reason: 'Sans transport dans copyWith, analyserCourse* restituerait '
            'la valeur mais perdrait son origine.');
    expect(copie.labelMouvementCote, 'stable');

    // Un partant dont l'origine n'est pas déclarée garde le comportement
    // historique : 50,0 ⇒ null.
    final nu = _p(2);
    nu.scoreMouvementCote = 50.0;
    expect(nu.disponibiliteMouvementR, isNull);
    expect(nu.labelMouvementCote, isNull);

    // Libellés de disponibilité : cinq états distincts, jamais confondus.
    expect(
        <String>{
          for (final d in DisponibiliteMouvementR.values)
            libelleDisponibiliteMouvementR(d),
        }.length,
        5);
  });
}
