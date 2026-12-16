// ═══════════════════════════════════════════════════════════════════════════
//  §9 — HARNAIS DU RACCORDEMENT DE PRODUCTION (PONT)
//
//  Ce fichier mesure le PONT sur de VRAIES `ZtCourse`, et non sur des
//  distributions saisies à la main : c'est la seule façon de vérifier que le
//  raccordement fonctionne avec les données que la production lui donnera.
//
//  Ce qui est mesuré :
//    · la distribution de victoire est bien un Softmax des scores IA réels,
//      normalisé, et elle CHANGE quand un score change ;
//    · la sélection engagée est celle du CLASSEMENT IA, pas celle d'un tri par
//      cote — c'est ce qui rend le pari mesuré identique au pari conseillé ;
//    · les quatre grandeurs du §9 sont distinctes sur une course réelle ;
//    · aucun rapport n'est inventé : sans rapport publié, l'espérance est
//      inconnue (`null`), jamais zéro ;
//    · les types hors périmètre sont refusés avec un motif lisible.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/recherche/pont_probabilites_pari.dart';
import 'package:pronostic_hippique/services/recherche/probabilites_pari_ia.dart';
import 'package:pronostic_hippique/services/recherche/probabilites_paris_complexes.dart';

const double kTol = 1e-12;

/// Course de 8 partants, scores DÉCROISSANTS : le classement IA est donc
/// exactement l'ordre des numéros.
ZtCourse _course({bool isQuinte = false, bool isQuarte = false}) {
  final List<ZtPartant> partants = <ZtPartant>[
    for (int i = 1; i <= 8; i++)
      ZtPartant(
        numero: '$i',
        nom: 'CHEVAL_$i',
        driver: 'D$i',
        entraineur: 'E$i',
        proprietaire: 'P$i',
        gains: '10 000 €',
        record: "1'15\"0",
        musique: '1a 2a 3a',
        cote: '${2.0 + i}',
        ageSexe: '5H',
        scoreIA: 100.0 - i * 5.0,
        rang: i,
      ),
  ];
  return ZtCourse(
    numCourse: 1,
    anchor: 'R1C1',
    nom: 'PRIX DU PONT',
    heure: '15:00',
    distance: '2100',
    prix: '30 000 €',
    type: 'ATTELE',
    piste: 'GRANDE PISTE',
    categorie: 'CLASSE 2',
    isQuinte: isQuinte,
    isQuarte: isQuarte,
    pronosticZt: const <int>[],
    partants: partants,
    dateStr: '16122026',
  );
}

void main() {
  group('PONT-1 — distribution de victoire depuis les scores IA', () {
    test('PONT-1.1 — la distribution somme à 1 et couvre tous les partants',
        () {
      final ZtCourse c = _course();
      final Map<String, double> p = distributionVictoireDepuisScores(c);
      expect(p.length, 8);
      double somme = 0.0;
      p.forEach((String _, double v) => somme += v);
      expect(somme, closeTo(1.0, 1e-12));
      // Le meilleur score doit être le plus probable : le Softmax est
      // strictement monotone en score.
      expect(p['1'], greaterThan(p['8']!));
    });

    test('PONT-1.2 — un score modifié CHANGE la distribution (témoin)', () {
      // Sans ce témoin, un pont qui ignorerait les scores passerait aussi.
      final ZtCourse c1 = _course();
      final Map<String, double> p1 = distributionVictoireDepuisScores(c1);
      final List<ZtPartant> modifies = <ZtPartant>[
        for (int i = 1; i <= 8; i++)
          ZtPartant(
            numero: '$i',
            nom: 'CHEVAL_$i',
            driver: 'D$i',
            entraineur: 'E$i',
            proprietaire: 'P$i',
            gains: '10 000 €',
            record: "1'15\"0",
            musique: '1a 2a 3a',
            cote: '${2.0 + i}',
            ageSexe: '5H',
            // Le 8ᵉ passe DEVANT : le classement est inversé.
            scoreIA: i == 8 ? 200.0 : 100.0 - i * 5.0,
            rang: i == 8 ? 0 : i,
          ),
      ];
      final ZtCourse c2 = ZtCourse(
        numCourse: 1,
        anchor: 'R1C1',
        nom: 'PRIX DU PONT',
        heure: '15:00',
        distance: '2100',
        prix: '30 000 €',
        type: 'ATTELE',
        piste: 'GRANDE PISTE',
        categorie: 'CLASSE 2',
        isQuinte: false,
        pronosticZt: const <int>[],
        partants: modifies,
        dateStr: '16122026',
      );
      final Map<String, double> p2 = distributionVictoireDepuisScores(c2);
      expect(p2['8'], greaterThan(p1['8']!),
          reason: 'le score porté à 200 doit augmenter sa probabilité');
      expect(p2['1'], lessThan(p1['1']!));
    });

    test('PONT-1.3 — course sans partant : distribution VIDE, jamais uniforme',
        () {
      final ZtCourse vide = ZtCourse(
        numCourse: 1,
        anchor: 'R1C9',
        nom: 'VIDE',
        heure: '15:00',
        distance: '2100',
        prix: '0',
        type: 'ATTELE',
        piste: '',
        categorie: '',
        isQuinte: false,
        pronosticZt: const <int>[],
        partants: const <ZtPartant>[],
        dateStr: '16122026',
      );
      expect(distributionVictoireDepuisScores(vide), isEmpty);
      expect(selectionIA(vide, 3), isEmpty);
    });
  });

  group('PONT-2 — la sélection engagée est celle du CLASSEMENT IA', () {
    test('PONT-2.1 — les n premiers du rang IA, pas les n plus petites cotes',
        () {
      // ⚠️ TÉMOIN DISCRIMINANT : les cotes sont CROISSANTES avec le numéro
      //    (2, 3, 4…), donc le plus petit numéro est aussi le favori du
      //    marché. On construit un cas où les deux classements DIVERGENT : le
      //    numéro 8 a le meilleur score IA mais la cote la plus longue.
      final List<ZtPartant> partants = <ZtPartant>[
        for (int i = 1; i <= 8; i++)
          ZtPartant(
            numero: '$i',
            nom: 'C$i',
            driver: 'D$i',
            entraineur: 'E$i',
            proprietaire: 'P$i',
            gains: '0',
            record: '',
            musique: '',
            cote: '${2.0 + i}', // cote la plus longue pour le 8
            ageSexe: '5H',
            scoreIA: i == 8 ? 200.0 : 50.0 - i,
            rang: i == 8 ? 0 : i,
          ),
      ];
      final ZtCourse c = ZtCourse(
        numCourse: 1,
        anchor: 'R1C2',
        nom: 'DIVERGENCE',
        heure: '15:00',
        distance: '2100',
        prix: '0',
        type: 'ATTELE',
        piste: '',
        categorie: '',
        isQuinte: false,
        pronosticZt: const <int>[],
        partants: partants,
        dateStr: '16122026',
      );
      final List<String> sel = selectionIA(c, 2);
      expect(sel.first, '8',
          reason: 'la sélection suit le RANG IA, pas la cote');
      // Le pronostic PMU, lui, prend les cotes les plus courtes : il doit
      // contenir le 1 et PAS le 8. C'est la preuve que les deux notions sont
      // distinctes et que le pont n'a pas confondu les deux.
      expect(c.pronosticPMU.contains(1), isTrue);
      expect(c.pronosticPMU.contains(8), isFalse);
    });
  });

  group('PONT-3 — les quatre grandeurs du §9 sur une course RÉELLE', () {
    test('PONT-3.1 — Tiercé : ① ≠ ② = ③, et ④ inconnue sans rapport', () {
      final ProbabilitesPariIa r = probabilitesDuPariConseille(
        course: _course(),
        typePari: 'Tiercé',
      );
      expect(r.exploitable, isTrue, reason: r.motifInexploitabilite ?? '');
      // La sélection est celle du classement IA : 1, 2, 3.
      expect(r.numeros, <String>['1', '2', '3']);
      // ① ≥ ② puisque la convention de l'app est plus permissive.
      expect(r.probabiliteReussitePronostic,
          greaterThanOrEqualTo(r.probabiliteReussitePari));
      // ③ = ② : le désordre payé contient l'ordre, et le référentiel
      //      n'énumère aucun bonus Tiercé.
      expect(r.probabiliteGainOfficiel,
          closeTo(r.probabiliteReussitePari, 1e-14));
      // ④ inconnue : aucun rapport fourni.
      expect(r.esperanceRendement, isNull);
      expect(r.coteConnue, isFalse);
    });

    test('PONT-3.2 — Quarté+ : ③ > ② grâce au Bonus de l\'opérateur', () {
      final ProbabilitesPariIa r = probabilitesDuPariConseille(
        course: _course(isQuarte: true),
        typePari: 'Quarté+',
      );
      expect(r.exploitable, isTrue);
      expect(r.numeros, <String>['1', '2', '3', '4']);
      expect(r.probabiliteGainOfficiel,
          greaterThan(r.probabiliteReussitePari),
          reason: 'le Bonus élargit la catégorie payante');
    });

    test('PONT-3.3 — ④ calculée quand rapport ET mise sont fournis', () {
      final ProbabilitesPariIa r = probabilitesDuPariConseille(
        course: _course(isQuinte: true),
        typePari: 'Quinté+',
        rapportOfficiel: 1200.0,
        miseUnitaire: 2.0,
      );
      expect(r.exploitable, isTrue);
      expect(r.esperanceRendement, isNotNull);
      // ④ = ③ · rapport / mise — relation vérifiée, pas recopiée.
      expect(
        r.esperanceRendement,
        closeTo(r.probabiliteGainOfficiel * 1200.0 / 2.0, 1e-9),
      );
      expect(r.rapportUtilise, closeTo(1200.0, kTol));
      expect(r.nbCombinaisons, 1);
      expect(r.coutTotal, closeTo(2.0, kTol));
    });

    test('PONT-3.4 — Simple Gagnant : les trois premières grandeurs coïncident',
        () {
      final ProbabilitesPariIa r = probabilitesDuPariConseille(
        course: _course(),
        typePari: 'Simple Gagnant',
      );
      expect(r.probabiliteReussitePronostic,
          closeTo(r.probabiliteReussitePari, kTol));
      expect(r.probabiliteReussitePari,
          closeTo(r.probabiliteGainOfficiel, kTol));
    });

    test('PONT-3.5 — toutes les probabilités restent dans [0 ; 1]', () {
      for (final String t in <String>[
        'Simple Gagnant', 'Simple Placé', 'Gagnant+Placé', 'Couplé Gagnant',
        'Couplé Placé', 'Tiercé', 'Tiercé Ordre', 'Quarté+', 'Quinté+',
      ]) {
        final ProbabilitesPariIa r = probabilitesDuPariConseille(
            course: _course(isQuinte: true, isQuarte: true), typePari: t);
        expect(r.exploitable, isTrue, reason: '$t : ${r.motifInexploitabilite}');
        expect(r.probabiliteReussitePronostic, inInclusiveRange(0.0, 1.0),
            reason: t);
        expect(r.probabiliteReussitePari, inInclusiveRange(0.0, 1.0),
            reason: t);
        expect(r.probabiliteGainOfficiel, inInclusiveRange(0.0, 1.0),
            reason: t);
      }
    });
  });

  group('PONT-4 — refus explicites et périmètre', () {
    test('PONT-4.1 — type hors périmètre : motif lisible, aucun calcul', () {
      final ProbabilitesPariIa r = probabilitesDuPariConseille(
        course: _course(),
        typePari: 'À surveiller',
      );
      expect(r.exploitable, isFalse);
      expect(r.motifInexploitabilite, isNotNull);
      expect(r.esperanceRendement, isNull);
    });

    test('PONT-4.2 — sélection incomplète : refus nommé, jamais 0 cheval joué',
        () {
      // Course de 2 partants seulement, Quinté+ demandé : impossible.
      final List<ZtPartant> deux = <ZtPartant>[
        for (int i = 1; i <= 2; i++)
          ZtPartant(
            numero: '$i', nom: 'C$i', driver: '', entraineur: '',
            proprietaire: '', gains: '', record: '', musique: '', cote: '',
            ageSexe: '', scoreIA: 50.0, rang: i,
          ),
      ];
      final ZtCourse c = ZtCourse(
        numCourse: 1, anchor: 'R1C3', nom: 'DEUX', heure: '15:00',
        distance: '2100', prix: '0', type: 'ATTELE', piste: '', categorie: '',
        isQuinte: true, pronosticZt: const <int>[], partants: deux,
        dateStr: '16122026',
      );
      final ProbabilitesPariIa r = probabilitesDuPariConseille(
          course: c, typePari: 'Quinté+');
      expect(r.exploitable, isFalse);
      expect(r.motifInexploitabilite, contains('incomplète'));
    });

    test('PONT-4.3 — la cote Gagnant n\'est JAMAIS un rapport de pari complexe',
        () {
      // ⚠️ GARDE MÉTIER : aucun appel du pont ne consulte `cote` pour en
      //    fabriquer un rapport. On le vérifie sur le SOURCE, puisque c'est
      //    une propriété du code et non d'une exécution.
      final String src = File('lib/services/recherche/pont_probabilites_pari.dart')
          .readAsStringSync();
      expect(src.contains('coteDecimale'), isFalse,
          reason: 'le pont ne doit pas lire de cote : il reçoit un rapport '
              'OFFICIEL ou rien');
      expect(src.contains('.cote'), isFalse);
      // Témoin de non-vacuité.
      expect(src.length, greaterThan(4000));
      expect(src.contains('probabilitesPourPari('), isTrue);
    });

    test('PONT-4.4 — le pont ne réintroduit aucun mécanisme supprimé', () {
      final String src = File('lib/services/recherche/pont_probabilites_pari.dart')
          .readAsStringSync();
      for (final String interdit in <String>[
        '_apprendreParGradient',
        '_apprendreParDiscipline',
        'poidsParDiscipline',
        'DateTime.now()',
        'SharedPreferences',
      ]) {
        expect(src.contains(interdit), isFalse, reason: interdit);
      }
    });
  });

  group('PONT-5 — cohérence avec les primitives N1 à N6', () {
    test('PONT-5.1 — la valeur du pont égale la primitive appliquée à la main',
        () {
      // Témoin de NON-DOUBLON : le pont ne réimplémente pas la formule, il
      // appelle la primitive. On recalcule donc la valeur attendue à partir
      // de la distribution que le pont a lui-même produite, et l'on vérifie
      // l'égalité EXACTE.
      final ZtCourse c = _course();
      final Map<String, double> p = distributionVictoireDepuisScores(c);
      final List<String> cles = p.keys.toList()..sort();
      final List<double> liste = <double>[for (final String k in cles) p[k]!];
      final List<int> idx = <int>[0, 1, 2]; // numéros 1, 2, 3

      final ProbabilitesPariIa r = probabilitesDuPariConseille(
          course: c, typePari: 'Tiercé');

      // ② doit être EXACTEMENT `probabiliteDesordre` sur les mêmes entrées.
      expect(r.probabiliteReussitePari,
          closeTo(probabiliteDesordre(liste, idx), 1e-15));
      // ① doit être EXACTEMENT `probabilitePartielle(m = 2, k = 3)`.
      expect(
        r.probabiliteReussitePronostic,
        closeTo(
          probabilitePartielle(liste, idx, nbPremieres: 3, minimumRequis: 2),
          1e-15,
        ),
      );
    });

    test('PONT-5.2 — les places payées suivent l\'effectif réel de la course',
        () {
      // 8 partants ⇒ 3 places. La valeur du pont doit donc être celle d'un
      // événement à 3 places, et STRICTEMENT supérieure à celle d'un
      // événement à 2 places (plus de places ⇒ plus de chances).
      final ZtCourse c = _course();
      final Map<String, double> p = distributionVictoireDepuisScores(c);
      final List<String> cles = p.keys.toList()..sort();
      final List<double> liste = <double>[for (final String k in cles) p[k]!];

      final ProbabilitesPariIa r = probabilitesDuPariConseille(
          course: c, typePari: 'Simple Placé');
      final double aTroisPlaces = probabilitePartielle(liste, <int>[0],
          nbPremieres: 3, minimumRequis: 1);
      final double aDeuxPlaces = probabilitePartielle(liste, <int>[0],
          nbPremieres: 2, minimumRequis: 1);
      expect(r.probabiliteReussitePari, closeTo(aTroisPlaces, 1e-15));
      expect(aTroisPlaces, greaterThan(aDeuxPlaces));
    });
  });
}
