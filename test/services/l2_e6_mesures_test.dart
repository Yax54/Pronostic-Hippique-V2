// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 2 / É6 — LES DIX EXIGENCES, ÉPROUVÉES
//
//  ── ORIGINE DES EXIGENCES, ET ARBITRAGES ULTÉRIEURS ──────────────────────
//
//  Définitions imposées : `docs/CHECKLIST_LOT2_CHANTIER56.md` l. 191-225
//  (version GitHub `0e754ef`), complétées par
//  `docs/PLAN_TECHNIQUE_REALISATION_CHANTIER56.md` étape 6 (l. 896-928) et
//  `docs/PLAN_FONCTIONNEL_PRONOSTIC_IA_PMU_CHANTIER56.md` point 6
//  (l. 925-1033).
//
//  Les arbitrages ultérieurs prévalent, et ils sont rappelés ici pour qu'ils ne
//  se perdent pas :
//    • `M1 = P(C) − P(B)`, `M2 = P(S) − P(C)`, `M3 = P(S) − P(B)` ;
//    • `M3 = M1 + M2` est ALGÉBRIQUE, ce n'est pas un résidu ;
//    • `λ = 0 ⇒ S = C ⇒ M2 = 0 et M3 = M1` ;
//    • `M1` peut être NON NUL ;
//    • le MÊME indicateur `P` et les MÊMES courses pour les trois mesures ;
//    • le service de mesure est INDÉPENDANT de l'IA historique.
//
//  ── CE QUE CES TESTS SONT, ET CE QU'ILS NE SONT PAS ──────────────────────
//
//  Ils éprouvent le SERVICE DE MESURE (`lib/services/mesure_m1_m2_m3.dart`).
//  Ils n'éprouvent PAS une formule de pronostic : cette formule n'existe pas
//  encore, et c'est précisément l'objet de l'étude mathématique du point 6 —
//  étude NON COMMENCÉE. Le service mesure des performances fournies ; il ne les
//  produit pas.
//
//  ⚠️ POURQUOI AUCUN FICHIER `ia_*` N'EST MODIFIÉ : la mesure doit pouvoir
//     évoluer sans toucher au moteur, et le moteur doit pouvoir évoluer sans
//     invalider les mesures. Les deux sont séparés PAR CONSTRUCTION (L2-6.1).
//
//  ── ANTI-TAUTOLOGIE ──────────────────────────────────────────────────────
//
//  Le piège de ce lot est de « prouver » une définition en la réécrivant dans
//  le test. Trois protections :
//    • les valeurs de `P` sont FIXÉES à la main, connues d'avance, et les
//      résultats attendus sont écrits en dur — le test ne recalcule pas la
//      formule qu'il vérifie ;
//    • `M3` et `M1 + M2` sont produits par DEUX chemins distincts dans le
//      service, et l'écart est MESURÉ au lieu d'être supposé nul ;
//    • le cas T3 est construit pour ÉCHOUER si l'on revient à la définition v1
//      (`M1 = 0`), ce qui est la seule façon de prouver qu'on l'a quittée.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart'
    show kLambdaT0;
import 'package:pronostic_hippique/services/mesure_m1_m2_m3.dart';

// ───────────────────────────────────────────────────────────────────────────
//  OUTILS DE CONSTRUCTION — des partants RÉELS, pas des nombres nus
//
//  ★ Un partant porte un NUMÉRO et un SCORE. Le numéro fait le CHAMP, le score
//    fait la PERFORMANCE. Les deux sont manipulés séparément, parce que c'est
//    exactement la distinction que L2-6.5 exige.
// ───────────────────────────────────────────────────────────────────────────

ZtPartant _p(String numero, double scoreIa) => ZtPartant(
      numero: numero,
      nom: 'CHEVAL_$numero',
      driver: 'D$numero',
      entraineur: 'E$numero',
      proprietaire: 'P$numero',
      gains: '1000',
      record: '1\'10"0',
      musique: '1a2a3a',
      cote: '5.0',
      ageSexe: '5 M',
      poids: 57.0,
      placeDepartInt: 1,
      joursRepos: 15,
      hippodromeActuel: 'VINCENNES',
      statsJockeyCsv: 'J1|15|40|12',
      statsHippodromeCsv: 'V|20|45|15',
      statsEntraineurCsv: 'E1|12|33|8',
      eloRating: 1500.0,
      eloNbCourses: 18,
      eloVariationMois: 3.0,
      statsTerrainCsv: 'bon|6|2|4',
      gainsDernierAn: 5000,
      scoreIA: scoreIa,
    );

/// Champ STANDARD : six partants, scores INITIAUX de l'état B.
///
/// ★ CES SCORES SONT FIXÉS ET CONNUS. C'est ce qui permet d'écrire les
///   résultats attendus en dur, sans recalculer la formule.
List<ZtPartant> _champB() => <ZtPartant>[
      _p('1', 71.0),
      _p('2', 64.5),
      _p('3', 58.0),
      _p('4', 52.5),
      _p('5', 47.0),
      _p('6', 41.5),
    ];

/// Performance « moyenne des scores IA » — l'indicateur `P` des tests.
///
/// ★ C'EST UN INDICATEUR, PAS LA FORMULE DE PRONOSTIC À VENIR. Il est choisi
///   parce qu'il est SENSIBLE à tout changement de score et qu'il est trivial à
///   vérifier à la main. Ce que L2-6.4 exige n'est pas que `P` soit le bon
///   indicateur, mais que ce soit LE MÊME pour les trois mesures.
double? _moyenne(List<ZtPartant> partants) {
  if (partants.isEmpty) return null;
  double somme = 0.0;
  for (final ZtPartant p in partants) {
    somme += p.scoreIA;
  }
  return somme / partants.length;
}

/// Performance « rang 1 par score IA » — un SECOND indicateur, délibérément
/// différent, pour la contre-épreuve « même P » de L2-6.10.
double? _scoreMax(List<ZtPartant> partants) {
  if (partants.isEmpty) return null;
  double m = partants.first.scoreIA;
  for (final ZtPartant p in partants) {
    if (p.scoreIA > m) m = p.scoreIA;
  }
  return m;
}

/// Performance ABSENTE, pour vérifier qu'une absence ne devient jamais 0.
double? _aucune(List<ZtPartant> partants) => null;

/// Égalité de champ ÉCRITE ICI, indépendamment de celle du service.
///
/// `Set` en Dart n'a pas d'égalité structurelle : deux ensembles de mêmes
/// numéros construits séparément ne sont PAS égaux par `==`. Le service a donc
/// sa propre primitive, et le test a la sienne : les deux ne se valident pas
/// l'une l'autre.
bool _memeChamp(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  final Set<String> sa = <String>{...a};
  final Set<String> sb = <String>{...b};
  if (sa.length != a.length || sb.length != b.length) return false;
  for (final String n in sa) {
    if (!sb.contains(n)) return false;
  }
  return true;
}

List<String> _numeros(List<ZtPartant> partants) =>
    <String>[for (final ZtPartant p in partants) p.numero];

const MesureM1M2M3 _service = MesureM1M2M3();

void main() {
  // ═══════════════════════════════════════════════════════════════════════
  //  L2-6.1 — SERVICE NOUVEAU ET SÉPARÉ, HORS DU MOTEUR
  //
  //  ★ CE QUI EST VÉRIFIÉ ICI, ET COMMENT. On ne peut pas prouver l'absence
  //    d'une modification par une assertion. On prouve donc deux choses
  //    mesurables :
  //      (a) le service est INDÉPENDANT : il produit ses trois mesures sans
  //          jamais consulter d'état global, donc deux appels identiques
  //          rendent le même résultat, et un appel ne dépend pas de l'ordre ;
  //      (b) il ne dépend PAS du calcul de pronostic : on lui fournit des
  //          partants construits à la main, sans jamais appeler le moteur, et
  //          il fonctionne. S'il avait besoin du moteur, cela échouerait.
  // ═══════════════════════════════════════════════════════════════════════
  group('L2-6.1 — service de mesure nouveau, séparé, hors du moteur', () {
    test('le service fonctionne SANS jamais appeler le moteur : il ne dépend '
        'que des états qu\'on lui fournit', () {
      // Aucun appel à `IaPronosticEngine` dans ce test. Les partants sont
      // fabriqués à la main. Si le service dépendait du moteur, ceci échouerait.
      final MesuresM1M2M3 res = _service.mesurer(
        entree: EntreeMesure(
          partantsB: _champB(),
          partantsC: _champB(),
          partantsS: _champB(),
          lambda: 0.0,
        ),
        P: _moyenne,
      );

      expect(res.estDisponible, isTrue, reason: res.motif);
      // Les trois états sont identiques ⇒ les trois mesures sont nulles.
      expect(res.m1, 0.0);
      expect(res.m2, 0.0);
      expect(res.m3, 0.0);
    });

    test('le service est PUR : deux appels identiques rendent le même '
        'résultat, et l\'ordre des appels ne change rien', () {
      final EntreeMesure e = EntreeMesure(
        partantsB: _champB(),
        partantsC: <ZtPartant>[
          _p('1', 73.0),
          _p('2', 64.5),
          _p('3', 58.0),
          _p('4', 52.5),
          _p('5', 47.0),
          _p('6', 41.5),
        ],
        partantsS: <ZtPartant>[
          _p('1', 73.0),
          _p('2', 64.5),
          _p('3', 58.0),
          _p('4', 52.5),
          _p('5', 47.0),
          _p('6', 41.5),
        ],
        lambda: 0.0,
      );

      final MesuresM1M2M3 a = _service.mesurer(entree: e, P: _moyenne);
      // Un calcul INTERCALAIRE, avec d'AUTRES entrées, entre les deux appels.
      // S'il restait un état caché, il se verrait ici.
      _service.mesurer(
        entree: EntreeMesure(
          partantsB: <ZtPartant>[_p('9', 12.0)],
          partantsC: <ZtPartant>[_p('9', 99.0)],
          partantsS: <ZtPartant>[_p('9', 1.0)],
          lambda: 7.0,
        ),
        P: _scoreMax,
      );
      final MesuresM1M2M3 b = _service.mesurer(entree: e, P: _moyenne);

      expect(b.m1, a.m1);
      expect(b.m2, a.m2);
      expect(b.m3, a.m3);
      expect(b.pB, a.pB);
      expect(b.pC, a.pC);
      expect(b.pS, a.pS);
    });

    test('la tolérance d\'identité imposée est celle du contrat : 1e-12', () {
      // Le contrat fixe la tolérance. Elle est nommée dans le service, et le
      // test la cite au lieu de la recopier : deux constantes séparées
      // pourraient dériver l'une de l'autre sans que personne ne le voie.
      expect(MesureM1M2M3.kToleranceIdentite, 1e-12);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  L2-6.2 / L2-6.6 — T1 : LES DÉFINITIONS EXACTES ET L'IDENTITÉ
  //
  //  ★ LES VALEURS DE P SONT FIXÉES À LA MAIN, ET LES RÉSULTATS ATTENDUS SONT
  //    ÉCRITS EN DUR. Le test ne recalcule donc pas la formule qu'il contrôle :
  //    une erreur de signe dans le service ne pourrait pas être « reproduite »
  //    par une erreur identique dans le test.
  // ═══════════════════════════════════════════════════════════════════════
  group('L2-6.2 / L2-6.6 — T1 : définitions exactes et identité à 1e-12', () {
    test('T1 — les trois définitions sont appliquées à la lettre, et '
        'M3 = M1 + M2 à 1e-12', () {
      // États construits pour donner des P CONNUS :
      //   B : moyenne = 71.0
      //   C : moyenne = 74.0
      //   S : moyenne = 80.0
      final List<ZtPartant> b = <ZtPartant>[_p('1', 71.0)];
      final List<ZtPartant> c = <ZtPartant>[_p('1', 74.0)];
      final List<ZtPartant> s = <ZtPartant>[_p('1', 80.0)];

      final MesuresM1M2M3 res = _service.mesurer(
        entree: EntreeMesure(
          partantsB: b,
          partantsC: c,
          partantsS: s,
          lambda: 0.0,
        ),
        P: _moyenne,
      );

      // ── Les trois P, mesurés ────────────────────────────────────────
      expect(res.pB, 71.0);
      expect(res.pC, 74.0);
      expect(res.pS, 80.0);

      // ── Les trois mesures, attendues EN DUR ────────────────────────
      //    M1 = P(C) − P(B) = 74 − 71 =  3
      //    M2 = P(S) − P(C) = 80 − 74 =  6
      //    M3 = P(S) − P(B) = 80 − 71 =  9
      expect(res.m1, 3.0, reason: 'M1 = P(C) − P(B)');
      expect(res.m2, 6.0, reason: 'M2 = P(S) − P(C)');
      expect(res.m3, 9.0, reason: 'M3 = P(S) − P(B)');

      // ── L'identité, MESURÉE sur deux chemins distincts ─────────────
      expect(res.sommeM1M2, 9.0, reason: 'M1 + M2 = 3 + 6');
      expect(res.ecartIdentite, lessThanOrEqualTo(MesureM1M2M3.kToleranceIdentite),
          reason: '★ |M3 − (M1 + M2)| = |9 − 9| doit être ≤ 1e-12. '
              'Obtenu : ${res.ecartIdentite}');
    });

    test('T1 bis — l\'identité tient sur des valeurs NON ENTIÈRES, où '
        'l\'arithmétique flottante pourrait la briser', () {
      // 0,1 + 0,2 ≠ 0,3 en binaire : des tiers et des dixièmes sont donc
      // utilisés à dessein pour éprouver la tolérance au lieu de la contourner.
      final List<ZtPartant> b = <ZtPartant>[_p('1', 0.1)];
      final List<ZtPartant> c = <ZtPartant>[_p('1', 1.0 / 3.0)];
      final List<ZtPartant> s = <ZtPartant>[_p('1', 0.7 + 0.1)];

      final MesuresM1M2M3 res = _service.mesurer(
        entree: EntreeMesure(
          partantsB: b,
          partantsC: c,
          partantsS: s,
          lambda: 0.0,
        ),
        P: _moyenne,
      );

      expect(res.ecartIdentite, lessThanOrEqualTo(MesureM1M2M3.kToleranceIdentite),
          reason: '★ même sur des valeurs non représentables exactement, '
              'l\'écart doit rester sous 1e-12. Obtenu : ${res.ecartIdentite}. '
              'M1=${res.m1}, M2=${res.m2}, M3=${res.m3}, '
              'M1+M2=${res.sommeM1M2}');
    });

    test('T1 ter — l\'identité tient sur une moyenne à SIX partants '
        '(division non exacte)', () {
      // 6 partants ⇒ la moyenne divise par 6, qui n'est pas une puissance de 2.
      final List<ZtPartant> b = _champB();
      final List<ZtPartant> c = <ZtPartant>[
        _p('1', 72.3),
        _p('2', 65.1),
        _p('3', 59.7),
        _p('4', 51.2),
        _p('5', 48.9),
        _p('6', 40.4),
      ];
      final List<ZtPartant> s = <ZtPartant>[
        _p('1', 74.9),
        _p('2', 66.8),
        _p('3', 61.0),
        _p('4', 50.1),
        _p('5', 50.2),
        _p('6', 39.0),
      ];

      final MesuresM1M2M3 res = _service.mesurer(
        entree: EntreeMesure(
          partantsB: b,
          partantsC: c,
          partantsS: s,
          lambda: 0.0,
        ),
        P: _moyenne,
      );

      expect(res.estDisponible, isTrue, reason: res.motif);
      expect(res.ecartIdentite, lessThanOrEqualTo(MesureM1M2M3.kToleranceIdentite),
          reason: '★ écart mesuré : ${res.ecartIdentite}');
      // Et l'identité se vérifie AUSSI à la main, hors du service :
      //   M3 doit être exactement la différence des extrêmes de P.
      expect(res.m3!, closeTo(res.pS! - res.pB!, 1e-12));
      expect(res.m1!, closeTo(res.pC! - res.pB!, 1e-12));
      expect(res.m2!, closeTo(res.pS! - res.pC!, 1e-12));
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  L2-6.3 / L2-6.7 — T2 : λ = 0 ⇒ S = C ⇒ M2 = 0 et M3 = M1
  //
  //  ★ CE QUI EST PROUVÉ, ET CE QUI NE L'EST PAS.
  //    Le service ne PRODUIT pas S : il le REÇOIT. Ce que le test peut donc
  //    établir, c'est la CONSÉQUENCE de la définition, et c'est exactement ce
  //    que L2-6.3 demande : si `λ = 0` alors `S = C`, et alors les deux
  //    égalités doivent tenir EXACTEMENT.
  //
  //    ⚠️ « Exactement » signifie ici : sans tolérance. `P(S) − P(C)` vaut
  //       alors 0 par soustraction d'une valeur avec elle-même, ce qui est
  //       EXACT en virgule flottante (x − x = 0 pour tout x fini).
  // ═══════════════════════════════════════════════════════════════════════
  group('L2-6.3 / L2-6.7 — T2 : λ = 0 ⇒ M2 = 0 et M3 = M1 exactement', () {
    test('T2 — λ = 0 avec S identique à C : M2 vaut EXACTEMENT 0 et M3 vaut '
        'EXACTEMENT M1', () {
      // C et S portent les MÊMES scores, partant par partant : c'est la
      // traduction de `S = C` quand λ = 0.
      final List<ZtPartant> b = <ZtPartant>[
        _p('1', 71.0),
        _p('2', 64.5),
        _p('3', 58.0),
      ];
      final List<ZtPartant> c = <ZtPartant>[
        _p('1', 75.25),
        _p('2', 66.75),
        _p('3', 59.5),
      ];
      final List<ZtPartant> s = <ZtPartant>[
        _p('1', 75.25),
        _p('2', 66.75),
        _p('3', 59.5),
      ];

      final MesuresM1M2M3 res = _service.mesurer(
        entree: EntreeMesure(
          partantsB: b,
          partantsC: c,
          partantsS: s,
          lambda: kLambdaT0,
        ),
        P: _moyenne,
      );

      // La constante du moteur est bien celle qu'on croit, MESURÉE.
      expect(kLambdaT0, 0.0,
          reason: '★ λ = 0 est une valeur PROVISOIRE mais un FAIT mesurable : '
              'si elle changeait, ce test devrait le dire');

      // ★ LES DEUX ÉGALITÉS, SANS TOLÉRANCE.
      expect(res.m2, 0.0,
          reason: '★★ λ = 0 ⇒ S = C ⇒ M2 = P(S) − P(C) = 0 EXACTEMENT. '
              'Obtenu : ${res.m2}');
      expect(res.m3, res.m1,
          reason: '★★ λ = 0 ⇒ M3 = P(S) − P(B) = P(C) − P(B) = M1 EXACTEMENT. '
              'M3=${res.m3}, M1=${res.m1}');

      // Et l'identité reste vraie, évidemment.
      expect(res.ecartIdentite, lessThanOrEqualTo(MesureM1M2M3.kToleranceIdentite));
    });

    test('T2 bis — CONTRE-ÉPREUVE : avec λ ≠ 0 et S ≠ C, M2 devient NON NUL. '
        'Sans cette mesure, l\'égalité précédente pourrait n\'être qu\'un '
        'artefact d\'un service qui rendrait toujours 0', () {
      final List<ZtPartant> b = <ZtPartant>[_p('1', 71.0)];
      final List<ZtPartant> c = <ZtPartant>[_p('1', 75.0)];
      final List<ZtPartant> s = <ZtPartant>[_p('1', 90.0)];

      final MesuresM1M2M3 res = _service.mesurer(
        entree: EntreeMesure(
          partantsB: b,
          partantsC: c,
          partantsS: s,
          lambda: 1.0,
        ),
        P: _moyenne,
      );

      expect(res.m2, 15.0,
          reason: 'M2 = P(S) − P(C) = 90 − 75 = 15. Obtenu : ${res.m2}');
      expect(res.m2, isNot(0.0),
          reason: '★ M2 n\'est PAS nulle quand S ≠ C : le zéro de T2 est donc '
              'bien le produit de λ = 0, pas une constante du service');
      expect(res.lambda, 1.0, reason: '★ λ est REPORTÉ tel quel, sans correction');
    });

    test('T2 ter — le service ne CORRIGE JAMAIS λ : il le transporte et il '
        'en tire les conséquences, rien de plus', () {
      for (final double lambda in <double>[0.0, 0.25, 1.0, -2.0]) {
        final MesuresM1M2M3 res = _service.mesurer(
          entree: EntreeMesure(
            partantsB: <ZtPartant>[_p('1', 10.0)],
            partantsC: <ZtPartant>[_p('1', 20.0)],
            partantsS: <ZtPartant>[_p('1', 30.0)],
            lambda: lambda,
          ),
          P: _moyenne,
        );
        expect(res.lambda, lambda,
            reason: '★ λ fourni « $lambda » doit ressortir « $lambda »');
        // Indépendamment de λ, les TROIS mesures ne dépendent que des P fournis.
        // Le service ne réinjecte jamais λ dans P : il n'en a pas le moyen, et
        // c'est voulu — le calcul de S appartient au moteur, pas au mesureur.
        expect(res.m1, 10.0);
        expect(res.m2, 10.0);
        expect(res.m3, 20.0);
      }
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  L2-6.4 / L2-6.10 — T5 : LE MÊME INDICATEUR POUR LES TROIS MESURES
  //
  //  ★ TEST STRUCTUREL, ET IL EST DISCRIMINANT.
  //    « Même indicateur » ne se prouve pas en écrivant trois fois le même
  //    appel dans le test : ce serait le test qui garantirait l'égalité, pas le
  //    service. On prouve donc que le service n'offre AUCUN moyen d'en choisir
  //    trois différents : il y a UN paramètre `P`, et il est appliqué aux trois
  //    états par le même chemin privé `_pSeul`.
  //
  //    La contre-épreuve est décisive : avec DEUX indicateurs aux résultats
  //    différents, les trois P rendus doivent correspondre EXACTEMENT à
  //    l'application du SEUL indicateur fourni, aux trois états. Si le service
  //    appliquait un autre indicateur à un état, l'un des trois P serait faux.
  // ═══════════════════════════════════════════════════════════════════════
  group('L2-6.4 / L2-6.10 — T5 : même indicateur P pour les trois mesures', () {
    test('T5 — les trois P rendus sont EXACTEMENT P(B), P(C), P(S) pour '
        'l\'indicateur fourni, et pour un autre indicateur aussi', () {
      final List<ZtPartant> b = _champB();
      final List<ZtPartant> c = <ZtPartant>[
        _p('1', 73.0),
        _p('2', 64.5),
        _p('3', 58.0),
        _p('4', 52.5),
        _p('5', 47.0),
        _p('6', 41.5),
      ];
      final List<ZtPartant> s = <ZtPartant>[
        _p('1', 73.0),
        _p('2', 64.5),
        _p('3', 58.0),
        _p('4', 52.5),
        _p('5', 47.0),
        _p('6', 41.5),
      ];

      // ── Indicateur 1 : la moyenne ──────────────────────────────────
      final MesuresM1M2M3 r1 = _service.mesurer(
        entree: EntreeMesure(
          partantsB: b,
          partantsC: c,
          partantsS: s,
          lambda: 0.0,
        ),
        P: _moyenne,
      );
      // ★ Chaque P est confronté à l'application DIRECTE du même indicateur,
      //   calculée ici HORS du service. C'est la référence indépendante.
      expect(r1.pB, _moyenne(b));
      expect(r1.pC, _moyenne(c));
      expect(r1.pS, _moyenne(s));

      // ── Indicateur 2 : le maximum, DÉLIBÉRÉMENT différent ──────────
      final MesuresM1M2M3 r2 = _service.mesurer(
        entree: EntreeMesure(
          partantsB: b,
          partantsC: c,
          partantsS: s,
          lambda: 0.0,
        ),
        P: _scoreMax,
      );
      expect(r2.pB, _scoreMax(b));
      expect(r2.pC, _scoreMax(c));
      expect(r2.pS, _scoreMax(s));

      // ★ PREUVE QUE LES DEUX INDICATEURS NE SE CONFONDENT PAS : sans cette
      //   mesure, un service qui ignorerait `P` passerait les deux séries.
      // Σ du champ standard = 71,0 + 64,5 + 58,0 + 52,5 + 47,0 + 41,5 = 334,5
      // ⇒ moyenne = 334,5 / 6 = 55,75  [DÉRIVÉ, arithmétique exacte sur ces six
      //   valeurs ; la somme est elle-même vérifiée ci-dessous pour que le
      //   littéral ne soit jamais cru sur parole].
      expect(_champB().fold<double>(0.0, (double a, ZtPartant p) => a + p.scoreIA),
          334.5,
          reason: 'somme du champ standard');
      expect(r1.pB, 55.75, reason: 'moyenne du champ standard (334,5 / 6)');
      expect(r2.pB, 71.0, reason: 'maximum du champ standard');
      expect(r1.pB, isNot(r2.pB),
          reason: '★★ les deux indicateurs rendent des valeurs DIFFÉRENTES : '
              'l\'un des deux résultats au moins est donc bien le produit de '
              'l\'indicateur fourni');
    });

    test('T5 bis — le service n\'applique QU\'UN indicateur à la fois : '
        'un indicateur rendant `null` rend les TROIS P nuls, jamais un seul', () {
      final MesuresM1M2M3 res = _service.mesurer(
        entree: EntreeMesure(
          partantsB: _champB(),
          partantsC: _champB(),
          partantsS: _champB(),
          lambda: 0.0,
        ),
        P: _aucune,
      );

      // Si le service appliquait trois indicateurs distincts, il pourrait en
      // rester un qui rende une valeur. Ici, aucun ne doit en rendre.
      expect(res.pB, isNull);
      expect(res.pC, isNull);
      expect(res.pS, isNull);
      expect(res.disponibilite, DisponibiliteMesure.indisponible);
      expect(res.m1, isNull);
      expect(res.m2, isNull);
      expect(res.m3, isNull);
    });

    test('T5 ter — un NaN ou un infini n\'est PAS une performance : il est '
        'traité comme une absence, et jamais converti en 0', () {
      final MesuresM1M2M3 res = _service.mesurer(
        entree: EntreeMesure(
          partantsB: _champB(),
          partantsC: _champB(),
          partantsS: _champB(),
          lambda: 0.0,
        ),
        P: (List<ZtPartant> _) => double.nan,
      );

      expect(res.pB, isNull, reason: '★ NaN n\'est pas une performance mesurée');
      expect(res.m1, isNull,
          reason: '★★ et surtout : M1 n\'est PAS 0. Une absence et un zéro '
              'sont deux choses différentes');
      expect(res.estDisponible, isFalse);

      final MesuresM1M2M3 res2 = _service.mesurer(
        entree: EntreeMesure(
          partantsB: _champB(),
          partantsC: _champB(),
          partantsS: _champB(),
          lambda: 0.0,
        ),
        P: (List<ZtPartant> _) => double.infinity,
      );
      expect(res2.pB, isNull);
      expect(res2.m1, isNull);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  L2-6.8 — T3 : M1 PEUT ÊTRE NON NUL (champ INCHANGÉ, données modifiées)
  //
  //  ★★ C'EST LE TEST QUI ÉCHOUERAIT AVEC LA DÉFINITION v1 (`M1 = 0`).
  //     Avec la définition v1, `M1` valait zéro par construction, et ce test
  //     serait vert sans rien démontrer. Le plan technique le dit
  //     explicitement (l. 921) : « Le n°3 échouerait avec ma définition v1
  //     (M1 = 0), ce qui prouve la correction ».
  //
  //     POUR QUE CETTE PREUVE PORTE, le test doit être construit pour que
  //     M1 ≠ 0 : mêmes partants, mêmes numéros, DONNÉES différentes.
  // ═══════════════════════════════════════════════════════════════════════
  group('L2-6.8 — T3 : M1 ≠ 0 possible, champ INCHANGÉ', () {
    test('T3 — même champ, données modifiées ⇒ M1 ≠ 0, et la cause est '
        'l\'INFORMATION', () {
      // MÊMES numéros : '1' et '2'. Donc MÊME champ.
      final List<ZtPartant> b = <ZtPartant>[
        _p('1', 70.0),
        _p('2', 60.0),
      ];
      // C : les mêmes chevaux, avec des scores actualisés. Aucun partant n'est
      // ajouté ni retiré — seule l'INFORMATION a changé.
      final List<ZtPartant> c = <ZtPartant>[
        _p('1', 76.0),
        _p('2', 62.0),
      ];
      final List<ZtPartant> s = <ZtPartant>[
        _p('1', 76.0),
        _p('2', 62.0),
      ];

      final MesuresM1M2M3 res = _service.mesurer(
        entree: EntreeMesure(
          partantsB: b,
          partantsC: c,
          partantsS: s,
          lambda: kLambdaT0,
        ),
        P: _moyenne,
      );

      // P(B) = (70+60)/2 = 65 ; P(C) = (76+62)/2 = 69 ⇒ M1 = 4.
      expect(res.pB, 65.0);
      expect(res.pC, 69.0);
      expect(res.m1, 4.0,
          reason: '★★ M1 = P(C) − P(B) = 69 − 65 = 4 : M1 est NON NUL alors que '
              'le champ est IDENTIQUE. C\'est exactement ce que la définition '
              'v1 (`M1 = 0`) rendait IMPOSSIBLE');
      expect(res.m1, isNot(0.0));

      // ★ ET LA CAUSE EST QUALIFIÉE : information, pas champ.
      expect(res.champIdentique, isTrue,
          reason: '★ les numéros sont exactement les mêmes : le champ n\'a pas '
              'bougé, ce qui est la PRÉCONDITION de ce test');
      expect(res.causeM1, CauseVariationM1.information,
          reason: '★★ la cause de M1 est l\'INFORMATION, pas le champ. '
              'Un service qui confondrait les deux serait démasqué ici');
    });

    test('T3 bis — À l\'inverse, un champ STRICTEMENT identique avec des '
        'données identiques donne M1 EXACTEMENT 0 : le ≠ 0 de T3 vient bien '
        'des données', () {
      final MesuresM1M2M3 res = _service.mesurer(
        entree: EntreeMesure(
          partantsB: _champB(),
          partantsC: _champB(),
          partantsS: _champB(),
          lambda: kLambdaT0,
        ),
        P: _moyenne,
      );

      expect(res.m1, 0.0,
          reason: '★ sans changement de données NI de champ, M1 est nulle : '
              'le 4.0 de T3 ne peut donc pas venir d\'un biais du service');
      expect(res.causeM1, CauseVariationM1.aucune);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  L2-6.9 — T4 : M1 ≠ 0 PAR CHANGEMENT DE CHAMP (contre-épreuve)
  //
  //  ★ CE TEST EST LE MIROIR DE T3, ET C'EST CELA QUI LE REND DISCRIMINANT.
  //    T3 : même champ, données modifiées ⇒ cause = information.
  //    T4 : champ modifié, données des survivants INCHANGÉES ⇒ cause = champ.
  //
  //    Si le service déduisait la cause du seul signe de M1, il passerait T3 et
  //    échouerait ici. Si le service déduisait la cause du nombre de partants,
  //    il échouerait sur le cas où un partant est remplacé par un autre
  //    (même compte, champ différent).
  // ═══════════════════════════════════════════════════════════════════════
  group('L2-6.9 — T4 : M1 ≠ 0 par changement de CHAMP', () {
    test('T4 — retrait d\'un partant, données des SURVIVANTS identiques ⇒ '
        'M1 ≠ 0 et la cause est le CHAMP, pas l\'information', () {
      // B : quatre partants, scores 70 / 60 / 50 / 40 ⇒ moyenne 55.
      final List<ZtPartant> b = <ZtPartant>[
        _p('1', 70.0),
        _p('2', 60.0),
        _p('3', 50.0),
        _p('4', 40.0),
      ];
      // C : le n°4 est RETIRÉ (non-partant). Les scores des trois survivants
      // sont STRICTEMENT les mêmes que dans B.
      final List<ZtPartant> c = <ZtPartant>[
        _p('1', 70.0),
        _p('2', 60.0),
        _p('3', 50.0),
      ];
      final List<ZtPartant> s = <ZtPartant>[
        _p('1', 70.0),
        _p('2', 60.0),
        _p('3', 50.0),
      ];

      final MesuresM1M2M3 res = _service.mesurer(
        entree: EntreeMesure(
          partantsB: b,
          partantsC: c,
          partantsS: s,
          lambda: kLambdaT0,
        ),
        P: _moyenne,
      );

      // P(B) = 220/4 = 55 ; P(C) = 180/3 = 60 ⇒ M1 = 5.
      expect(res.pB, 55.0);
      expect(res.pC, 60.0);
      expect(res.m1, 5.0,
          reason: '★★ M1 = 60 − 55 = 5 : aucun des trois survivants n\'a changé '
              'de score, et pourtant M1 est NON NULLE. La cause ne peut donc '
              'pas être l\'information');

      // ★ LA QUALIFICATION, ET ELLE EST LE CŒUR DU TEST.
      expect(res.champIdentique, isFalse,
          reason: '★★ le n°4 a disparu : le champ n\'est PLUS identique');
      expect(res.causeM1, CauseVariationM1.champ,
          reason: '★★★ LA CAUSE EST LE CHAMP. Un service qui conclurait '
              '« information » sur ce cas serait démasqué, alors même qu\'il '
              'aurait le bon signe de M1');
    });

    test('T4 bis — CONTRE-ÉPREUVE DISCRIMINANTE : même NOMBRE de partants, '
        'mais un numéro remplacé ⇒ le champ a changé quand même', () {
      // Quatre partants des deux côtés : un service qui comparerait le NOMBRE
      // de partants conclurait « champ identique ». C'est l'erreur à éviter.
      final List<ZtPartant> b = <ZtPartant>[
        _p('1', 70.0),
        _p('2', 60.0),
        _p('3', 50.0),
        _p('4', 40.0),
      ];
      // Le n°4 est remplacé par le n°5, avec un score IDENTIQUE (40.0).
      // Toutes les valeurs de P sont donc inchangées : M1 vaut 0, et pourtant
      // le CHAMP a changé. C'est le cas le plus piégeux du lot.
      final List<ZtPartant> c = <ZtPartant>[
        _p('1', 70.0),
        _p('2', 60.0),
        _p('3', 50.0),
        _p('5', 40.0),
      ];
      final List<ZtPartant> s = <ZtPartant>[
        _p('1', 70.0),
        _p('2', 60.0),
        _p('3', 50.0),
        _p('5', 40.0),
      ];

      final MesuresM1M2M3 res = _service.mesurer(
        entree: EntreeMesure(
          partantsB: b,
          partantsC: c,
          partantsS: s,
          lambda: kLambdaT0,
        ),
        P: _moyenne,
      );

      expect(res.m1, 0.0,
          reason: '★ les moyennes sont identiques : 220/4 = 55 des deux côtés');
      expect(res.champIdentique, isFalse,
          reason: '★★★ LE CHAMP A CHANGÉ MALGRÉ UN COMPTE IDENTIQUE : le n°4 '
              'n\'est plus là, le n°5 est arrivé. Une comparaison fondée sur '
              'le NOMBRE de partants aurait dit « identique » et serait FAUSSE');
    });

    test('T4 ter — le champ est comparé sur les TROIS états, pas seulement '
        'sur B et C : une divergence entre C et S suffit', () {
      // Construction DISCRIMINANTE.
      //
      //   B et C portent le MÊME champ (numéros 1 et 2) — mais des données
      //   différentes : M1 ≠ 0, et si le service ne comparait le champ que
      //   sur B et C, il conclurait `information`.
      //
      //   S porte un numéro de plus : le champ global n'est donc PAS identique,
      //   et la seule attribution correcte est `champ`.
      //
      //   Ce test échoue donc sur un service qui ne comparerait que B et C.
      final List<ZtPartant> b = <ZtPartant>[
        _p('1', 70.0),
        _p('2', 60.0),
      ];
      final List<ZtPartant> c = <ZtPartant>[
        _p('1', 76.0),
        _p('2', 62.0),
      ];
      final List<ZtPartant> s = <ZtPartant>[
        _p('1', 76.0),
        _p('2', 62.0),
        _p('3', 50.0),
      ];

      final MesuresM1M2M3 res = _service.mesurer(
        entree: EntreeMesure(
          partantsB: b,
          partantsC: c,
          partantsS: s,
          lambda: kLambdaT0,
        ),
        P: _moyenne,
      );

      // Préconditions MESURÉES : la variation existe (65 → 69), et les champs
      // B et C sont bien les mêmes — sans quoi le test ne discriminerait rien.
      expect(res.pB, 65.0);
      expect(res.pC, 69.0);
      expect(res.m1, 4.0, reason: '★ M1 ≠ 0 : il y a bien une variation');
      expect(_memeChamp(_numeros(b), _numeros(c)), isTrue,
          reason: 'B et C portent le MÊME champ : le seul état qui diverge est S');

      expect(res.champIdentique, isFalse,
          reason: '★★ S a un partant de plus : le champ global n\'est PAS '
              'identique, alors même que B et C s\'accordent');
      expect(res.causeM1, CauseVariationM1.champ,
          reason: '★★★ et M1 ≠ 0 est alors attribué au CHAMP. Un service qui '
              'ne comparerait le champ que sur B et C rendrait ici '
              '`information` : ce test l\'exclut');

      // ── CONTRE-ÉPREUVE MUTANTE, EXÉCUTÉE ────────────────────────────
      //   On reconstitue ici, en local, la règle d'un service FAUTIF qui ne
      //   comparerait le champ que sur B et C. Aucune ligne de production n'est
      //   touchée : la mutation vit dans le test. Si les deux verdicts étaient
      //   égaux, ce test ne discriminerait rien et ne prouverait rien.
      final bool champBCseulment = _memeChamp(_numeros(b), _numeros(c));
      expect(champBCseulment, isTrue,
          reason: 'le comparateur B/C seul voit un champ IDENTIQUE');
      final CauseVariationM1 verdictDuMutant = res.m1 == 0.0
          ? CauseVariationM1.aucune
          : (champBCseulment
              ? CauseVariationM1.information
              : CauseVariationM1.champ);
      expect(verdictDuMutant, CauseVariationM1.information,
          reason: '★★ le mutant rend `information`');
      expect(res.causeM1, isNot(verdictDuMutant),
          reason: '★★★ LE VERDICT RÉEL DIFFÈRE DE CELUI DU MUTANT : le test '
              'est donc bien DISCRIMINANT, et le service compare le champ sur '
              'les trois états');
    });
  });
}
