// ═══════════════════════════════════════════════════════════════════════════
//  É10 — OBLIGATION §E n° 13 / E10-NR-07
//
//  « EFFET D'UN APPRENTISSAGE SUR LES POIDS »
//
//  Énoncé du registre : « aucune contre-épreuve ne mesure l'effet d'un
//  apprentissage sur les poids » → `CONFORME PAR LECTURE DU CODE UNIQUEMENT`.
//  Obligation résiduelle : « mesurer les 19 poids avant et après un
//  apprentissage V6 réel et vérifier les contraintes déjà validées ».
//
//  ── CE QUE CE FICHIER MESURE, ET RIEN DE PLUS ─────────────────────────────
//
//   NR-07.a  L'EFFET EXISTE : sur un cycle V6 RÉEL (enregistrerResultat →
//            _apprendreV6), au moins un des 19 poids CHANGE. Mesuré entre les
//            deux lectures de `getPoids` qui encadrent le cycle.
//   NR-07.b  L'EFFET EST UNE FONCTION DE LA DONNÉE, pas du hasard : deux
//            montages IDENTIQUES rejoués depuis les mêmes poids initiaux
//            donnent des poids finaux IDENTIQUES au 1e-12.
//   NR-07.c  LES CONTRAINTES DÉJÀ VALIDÉES TIENNENT APRÈS APPRENTISSAGE :
//            C1 (Σ = 1), C2/C3 (les 19 bornes individuelles), C5 (aucune
//            valeur négative), C6 (aucun NaN/infini), C4 (part enrichie dans
//            [0,18 ; 0,40]), C7 (idempotence : re-projeter ne bouge plus).
//   NR-07.d  AUCUNE BORNE DE DÉPLACEMENT N'EST INVENTÉE : le déplacement
//            observé sur chaque critère est borné par SA PROPRE BORNE
//            (`bornesIndividuelles`, source unique de production), et un
//            critère saturé l'est EXACTEMENT sur la borne — pas sur un
//            plafond de déplacement qui n'existe nulle part dans le code.
//   NR-07.e  TÉMOIN DE NON-VACUITÉ : un corpus DIFFÉRENT produit des poids
//            finaux DIFFÉRENTS. Sans lui, un moteur qui n'écrirait jamais rien
//            passerait NR-07.b (déterminisme du vide) et NR-07.c (contraintes
//            d'une table inchangée). Le levier utilisé est l'INVERSION DE
//            PERTINENCE d'un seul critère, jamais un décalage uniforme.
//   NR-07.f  INVARIANCE MESURÉE : ajouter la même constante aux 19 notes de
//            chaque partant ne déplace quasi rien (écart mesuré ~1e-13). Ce
//            n'est pas un défaut — V6 est un logit conditionnel SANS intercept,
//            donc le softmax annule la constante ; seule la pénalisation
//            laisse une trace. Documenté ici parce que c'est précisément ce qui
//            rendait le premier montage de NR-07.e non concluant.
//
//  ── POURQUOI L'ATELIER EXISTANT, ET PAS UN MONTAGE NEUF ──────────────────
//
//  `test/support/atelier_apprentissage.dart` (746 lignes, réécrit le 15/12/2026
//  pour V6) fait exactement le travail d'entrée de ce fichier : il SÈME un état
//  téléphone et le relit par `recharger()` → `_load()` → `fromJson`, il EXÉCUTE
//  un cycle par la méthode de PRODUCTION `enregistrerResultat()`, et il LIT les
//  grandeurs publiées par V6 (`poidsAvant`, `poidsApres`, `theta`, `saturé`,
//  `effetProjection`). Il porte déjà la garde qui distingue « pas d'appris
//  légitime » de « défaut de raccordement » (`IssueCycle`). Le réécrire ici
//  créerait un SECOND moteur de harnais — exactement ce que la consigne
//  interdit.
//
//  ⚠️ L'atelier neutralise la cadence hebdomadaire par
//     `forcerCadenceV6PourTest()` (`@visibleForTesting`). C'est NOMMÉ dans son
//     en-tête et c'est sans effet en production : ce fichier ne prétend RIEN
//     sur la cadence, qui a son propre témoin ailleurs.
//
//  ⚠️ PROTECTIONS RESPECTÉES : aucun critère, aucune formule, aucun poids
//     initial, aucune borne, aucun seuil, aucune contrainte collective, aucune
//     formule S, aucun mécanisme financier n'est touché. Aucun code de
//     production n'est modifié. Aucun test existant n'est édité.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';

import 'support/atelier_apprentissage.dart';

// ───────────────────────── Vérification C1→C7 sur une table ─────────────────

/// Vérifie les contraintes DÉJÀ VALIDÉES sur une table de 19 poids.
///
/// `bornes` est lu dans `IaPoidsAdaptatifs.bornesIndividuelles()` — SOURCE
/// UNIQUE de production, jamais recopiée ici. Aucune valeur n'est introduite par
/// ce fichier : chaque clause renvoie à une clause nommée du contrat C1→C10 de
/// `test/audit/poids_projection_test.dart`.
List<String> _violations(Map<String, double> m) {
  final Map<String, List<double>> bornes =
      IaPoidsAdaptatifs.bornesIndividuelles();
  final List<String> v = <String>[];

  double somme = 0.0;
  for (final String k in kCles) {
    final double? x = m[k];
    if (x == null) {
      v.add('C1/clé: $k ABSENT');
      continue;
    }
    somme += x;
    if (x.isNaN) v.add('C6: $k = NaN');
    if (x.isInfinite) v.add('C6: $k = infini');
    if (x < 0) v.add('C5: $k = $x < 0');
    final List<double> b = bornes[k]!;
    if (x < b[0] - 1e-12) v.add('C2: $k = $x < plancher ${b[0]}');
    if (x > b[1] + 1e-12) v.add('C3: $k = $x > plafond ${b[1]}');
  }

  if ((somme - 1.0).abs() > 1e-9) v.add('C1: Σ = $somme ≠ 1');

  final double part = sommeCle(m, kEnrichis);
  if (part < IaPoidsAdaptatifs.kPartEnrichieMin - 1e-9 ||
      part > IaPoidsAdaptatifs.kPartEnrichieMax + 1e-9) {
    v.add('C4: part enrichie = $part hors '
        '[${IaPoidsAdaptatifs.kPartEnrichieMin} ; '
        '${IaPoidsAdaptatifs.kPartEnrichieMax}]');
  }
  return v;
}

/// Nombre de critères ayant bougé au-delà de la tolérance de lecture.
int _bouges(Map<String, double> a, Map<String, double> b, {double tolerance = 0.0}) {
  int n = 0;
  for (final String k in kCles) {
    if (((a[k] ?? 0.0) - (b[k] ?? 0.0)).abs() > tolerance) n++;
  }
  return n;
}

/// Déplacement maximal observé, et le critère qui le porte.
(double, String) _deplacementMax(Map<String, double> a, Map<String, double> b) {
  double maxi = 0.0;
  String pire = '';
  for (final String k in kCles) {
    final double d = ((a[k] ?? 0.0) - (b[k] ?? 0.0)).abs();
    if (d > maxi) {
      maxi = d;
      pire = k;
    }
  }
  return (maxi, pire);
}

/// Un corpus d'historique résolu, avec des notes pilotées.
///
/// C'est de la DONNÉE D'ENTRÉE (notes 0-100, dates, arrivées) : aucun moteur.
///
/// [decalageUniforme] ajoute la MÊME constante aux 19 notes de chaque partant.
///   ⚠️ MESURÉ : ce décalage ne change quasi rien aux poids appris (écart
///   observé 3,84e-13 sur `cote`). C'est ATTENDU et non un défaut : V6 est un
///   logit conditionnel SANS intercept, donc
///   logit(j) = θ·x_j et ajouter une constante à tous les x_j ajoute la même
///   constante à tous les logits, ce que le softmax annule. Seule la
///   pénalisation ½ρ‖θ‖² laisse une trace infinitésimale. C'est la raison pour
///   laquelle le témoin de non-vacuité NR-07.e N'UTILISE PAS ce levier : il
///   utiliserait une invariance du modèle, pas une différence de donnée.
///
/// [sensForme] inverse la PENTE du seul critère `forme` (+1 = décroissante en
///   numéro, donc associée au fait de gagner ; −1 = croissante). La pertinence
///   d'un critère change, les autres restent : c'est une VRAIE différence de
///   donnée, non absorbée par une invariance. Levier de NR-07.e.
List<IaPronostic> _corpus({
  int n = 15,
  double decalageUniforme = 0.0,
  double sensForme = 1.0,
}) =>
    historique(
      n: n,
      joursAvant: 40,
      notes: (int numero, int courseIndex) => ScoresCriteres(
        forme: 92.0 - numero * 4 * sensForme + decalageUniforme,
        gains: 82.0 - numero * 3 + decalageUniforme,
        record: 72.0 - numero * 2 + decalageUniforme,
        cote: 86.0 - numero * 5 + decalageUniforme,
        constance: 76.0 - numero + decalageUniforme,
        victoires: 66.0 + numero + decalageUniforme,
        discipline: 61.0 + numero * 2 + decalageUniforme,
        distSpec: 89.0 - numero * 6 + decalageUniforme,
        jockey: 73.0 - numero + decalageUniforme,
        repos: 56.0 + numero + decalageUniforme,
        hippo: 69.0 - numero * 2 + decalageUniforme,
        entraineur: 63.0 + numero + decalageUniforme,
        elo: 79.0 - numero * 3 + decalageUniforme,
        terrain: 71.0 + numero + decalageUniforme,
        divergence: 51.0 + numero * 4 + decalageUniforme,
        poidsRel: 67.0 - numero + decalageUniforme,
        progression: 75.0 + numero * 2 + decalageUniforme,
        mouvCote: 59.0 + numero * 3 + decalageUniforme,
        placeDepart: 65.0 - numero * 2 + decalageUniforme,
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    IaMemoryService.instance.resetPourTest();
  });

  tearDown(() {
    IaMemoryService.instance.resetPourTest();
  });

  group('E10-NR-07 — effet d\'un apprentissage V6 sur les 19 poids', () {
    // ─────────────────────────────────────────────────────────────────────
    //  NR-07.a — L'EFFET EXISTE.
    // ─────────────────────────────────────────────────────────────────────
    test('NR-07.a un cycle V6 réel DÉPLACE les poids (effet mesuré)', () async {
      final Cycle c = await cycleIsole(
        historique: _corpus(),
        cibleKey: 'NR07C1_01012000',
        arrivee: const <int>[1, 2, 3, 4, 5],
      );

      // Garde de non-vacuité du MONTAGE : `cycleIsole` l'exige déjà, on la
      // repose ici pour que le sens de ce témoin soit lisible seul.
      expect(c.issue, IssueCycle.appris,
          reason: 'le cycle DOIT avoir estimé : sans estimation, « les poids '
              'ont bougé » ne mesurerait rien');
      expect(c.aAppris, isTrue,
          reason: '`enregistrerResultat` doit rapporter l\'écriture ET '
              '`nbMisesAJour` doit avoir progressé');
      expect(c.nbMisesAJour, greaterThan(0));

      final int bouges = _bouges(c.avant, c.obtenu, tolerance: 1e-12);
      final (double dMax, String pire) = _deplacementMax(c.avant, c.obtenu);

      expect(bouges, greaterThan(0),
          reason: 'CONTRE-ÉPREUVE : au moins un des 19 poids doit CHANGER '
              'après une estimation V6 réelle (mesuré : $bouges critères '
              'déplacés, max $dMax sur `$pire`)');
      expect(dMax, greaterThan(1e-9),
          reason: 'le déplacement maximal ($dMax sur `$pire`) doit être '
              'nettement au-dessus du bruit de lecture 1e-12');

      // Aucun critère ne peut être laissé à l'écart : la table écrite est une
      // table COMPLÈTE recalculée (V6 n'écrit pas un incrément sur un seul
      // critère). On le vérifie : les 19 clés sont présentes après le cycle.
      expect(c.obtenu.length, equals(19),
          reason: 'la table écrite porte les 19 critères, pas un sous-ensemble');
      expect(c.obtenu.keys.toSet(), equals(kCles.toSet()));
    });

    // ─────────────────────────────────────────────────────────────────────
    //  NR-07.b — L'EFFET EST DÉTERMINISTE : c'est une fonction de la donnée.
    // ─────────────────────────────────────────────────────────────────────
    test('NR-07.b deux montages IDENTIQUES donnent des poids IDENTIQUES '
        '(l\'effet est une fonction de la donnée, pas du hasard)', () async {
      Future<Map<String, double>> unCycle() async {
        IaMemoryService.instance.resetPourTest();
        final Cycle c = await cycleIsole(
          historique: _corpus(),
          cibleKey: 'NR07C2_01012000',
          arrivee: const <int>[1, 2, 3, 4, 5],
        );
        expect(c.issue, IssueCycle.appris);
        return c.obtenu;
      }

      final Map<String, double> a = await unCycle();
      final Map<String, double> b = await unCycle();

      final (double dMax, String pire) = _deplacementMax(a, b);
      expect(dMax, lessThanOrEqualTo(1e-12),
          reason: 'deux exécutions réelles identiques depuis les mêmes poids '
              'initiaux doivent rendre les mêmes poids finaux (écart mesuré : '
              '$dMax sur `$pire`)');

      // Témoin : la comparaison porte bien sur 19 valeurs non triviales.
      expect(a.length, equals(19));
      expect(sommeSur(a.values), closeTo(1.0, 1e-9),
          reason: 'la table comparée est bien la table APRÈS apprentissage '
              '(Σ = 1), pas la table brute de départ (Σ = 1,26)');
    });

    // ─────────────────────────────────────────────────────────────────────
    //  NR-07.c — LES CONTRAINTES DÉJÀ VALIDÉES TIENNENT APRÈS APPRENTISSAGE.
    // ─────────────────────────────────────────────────────────────────────
    test('NR-07.c après apprentissage : C1→C7 tiennent sur les 19 poids',
        () async {
      // Témoin de l'état AVANT : la table de départ est la table BRUTE
      // (Σ = 1,26), donc le contrôle C1 échouerait avant apprentissage. Sans
      // cette mesure, « C1 tient après » ne prouverait pas que la projection
      // a eu lieu pendant le cycle.
      final Map<String, double> initiaux = poidsInitiaux();
      final List<String> avantViolations = _violations(initiaux);
      expect(avantViolations, isNotEmpty,
          reason: 'TÉMOIN : la table brute de départ (Σ = 1,26) doit violer '
              'au moins C1 — sinon ce contrôle serait vide de sens');

      final Cycle c = await cycleIsole(
        historique: _corpus(),
        cibleKey: 'NR07C3_01012000',
        arrivee: const <int>[1, 2, 3, 4, 5],
      );
      expect(c.issue, IssueCycle.appris);

      final Map<String, double> apres = c.obtenu;

      // ── C1, C2, C3, C4, C5, C6 ──────────────────────────────────────────
      final List<String> violations = _violations(apres);
      expect(violations, isEmpty,
          reason: 'après apprentissage V6, aucune clause C1→C6 ne doit être '
              'violée. Violations mesurées : $violations');

      // ── C7 : idempotence de la projection (1e-12) ────────────────────────
      final Map<String, double> reprojete =
          IaPoidsAdaptatifs.projeter(Map<String, double>.from(apres));
      final (double dIdem, String pireIdem) = _deplacementMax(apres, reprojete);
      expect(dIdem, lessThanOrEqualTo(1e-12),
          reason: 'C7 : la table écrite par V6 est un POINT FIXE de la '
              'projection (écart mesuré : $dIdem sur `$pireIdem`)');

      // ── Témoin : la table BRUTE de référence garde Σ = 1,26 ──────────────
      // Aucun apprentissage ne doit ramener la table brute de référence à 1.
      final IaPoidsAdaptatifs defaut = IaPoidsAdaptatifs.defaut();
      final double sommeDefaut = kCles
          .map((String k) => defaut.getPoids(k))
          .fold<double>(0.0, (double a, double b) => a + b);
      expect(sommeDefaut, closeTo(1.26, 1e-9),
          reason: 'protection : la somme des 19 poids BRUTS reste 1,26');

      // ── Témoin : Σ = 1 exactement sur la table apprise ───────────────────
      expect(sommeSur(apres.values), closeTo(1.0, 1e-9));
    });

    // ─────────────────────────────────────────────────────────────────────
    //  NR-07.d — AUCUNE BORNE DE DÉPLACEMENT N'EST INVENTÉE.
    // ─────────────────────────────────────────────────────────────────────
    test('NR-07.d le déplacement est borné par la SEULE borne individuelle '
        'existante — aucune borne arbitraire', () async {
      final Map<String, List<double>> bornes =
          IaPoidsAdaptatifs.bornesIndividuelles();

      final Cycle c = await cycleIsole(
        historique: _corpus(),
        cibleKey: 'NR07C4_01012000',
        arrivee: const <int>[1, 2, 3, 4, 5],
      );
      expect(c.issue, IssueCycle.appris);

      // ① Chaque déplacement est majoré par la LARGEUR de la borne du critère.
      //    C'est une CONSÉQUENCE des bornes existantes, pas une borne nouvelle :
      //    |après − avant| ≤ (plafond − plancher) découle de
      //    avant ∈ [plancher, plafond] et après ∈ [plancher, plafond].
      for (final String k in kCles) {
        final double lo = bornes[k]![0];
        final double hi = bornes[k]![1];
        final double d = ((c.obtenu[k] ?? 0.0) - (c.avant[k] ?? 0.0)).abs();
        expect(d, lessThanOrEqualTo((hi - lo) + 1e-12),
            reason: 'le déplacement de `$k` ($d) ne peut excéder la largeur de '
                'sa propre borne [$lo ; $hi] — aucune borne de déplacement '
                'n\'est introduite par ce témoin');
      }

      // ② Un critère déclaré SATURÉ par V6 l'est EXACTEMENT sur la borne.
      //    S'il existait une borne de déplacement cachée, le poids s'arrêterait
      //    avant la borne, et ce contrôle échouerait.
      final List<String> satures = c.satures;
      for (final String k in satures) {
        final double lo = bornes[k]![0];
        final double hi = bornes[k]![1];
        final double v = c.obtenu[k]!;
        final bool surPlancher = (v - lo).abs() <= 1e-12;
        final bool surPlafond = (v - hi).abs() <= 1e-12;
        expect(surPlancher || surPlafond, isTrue,
            reason: 'le critère `$k` est publié SATURÉ par V6 : sa valeur '
                '$v doit être EXACTEMENT sur une borne [$lo ; $hi]');
      }

      // ③ Témoin de lecture : la liste des saturés et celle des critères
      //    effectivement sur une borne coïncident (aucun décalage entre le
      //    diagnostic publié et la table écrite).
      final List<String> surBorne = <String>[
        for (final String k in kCles)
          if ((c.obtenu[k]! - bornes[k]![0]).abs() <= 1e-12 ||
              (c.obtenu[k]! - bornes[k]![1]).abs() <= 1e-12)
            k,
      ];
      expect(satures.toSet(), equals(surBorne.toSet()),
          reason: 'V6 publie `sature` : la liste publiée ($satures) doit être '
              'celle des critères réellement sur une borne ($surBorne)');
    });

    // ─────────────────────────────────────────────────────────────────────
    //  NR-07.e — TÉMOIN DE NON-VACUITÉ : un corpus différent ⇒ poids différents.
    // ─────────────────────────────────────────────────────────────────────
    test('NR-07.e TEMOIN : un corpus DIFFÉRENT produit des poids DIFFÉRENTS',
        () async {
      Future<Map<String, double>> unCycle(double sensForme) async {
        IaMemoryService.instance.resetPourTest();
        final Cycle c = await cycleIsole(
          historique: _corpus(sensForme: sensForme),
          cibleKey: 'NR07C5_01012000',
          arrivee: const <int>[1, 2, 3, 4, 5],
        );
        expect(c.issue, IssueCycle.appris);
        return c.obtenu;
      }

      // Le levier est la PERTINENCE d'un critère : `sensForme = 1` rend la
      // `forme` décroissante en numéro (associée au fait de gagner), `−1` la
      // rend croissante (associée au fait de perdre). Les 18 autres critères
      // sont identiques. C'est une différence de DONNÉE, non une invariance.
      final Map<String, double> a = await unCycle(1.0);
      final Map<String, double> b = await unCycle(-1.0);

      final (double dMax, String pire) = _deplacementMax(a, b);
      expect(dMax, greaterThan(1e-9),
          reason: 'CONTRE-ÉPREUVE : changer la PERTINENCE d\'un critère doit '
              'changer les poids appris (écart mesuré : $dMax sur `$pire`). '
              'Sans ce témoin, un moteur qui n\'écrirait rien passerait NR-07.b '
              'et NR-07.c sur une table inchangée');

      // Le critère dont la pertinence a été inversée doit être celui qui bouge
      // le plus : la réponse est LOCALISÉE, pas un déplacement diffus.
      expect(pire, equals('forme'),
          reason: 'le critère dont la pertinence a été inversée (`forme`) doit '
              'être le plus déplacé — mesuré : `$pire` à $dMax');

      // Les deux tables restent conformes : la différence n'est pas une
      // sortie de domaine.
      expect(_violations(a), isEmpty);
      expect(_violations(b), isEmpty);
    });

    // ─────────────────────────────────────────────────────────────────────
    //  NR-07.f — INVARIANCE MESURÉE, ET NON DÉFAUT : le logit conditionnel
    //            n'a pas d'intercept.
    // ─────────────────────────────────────────────────────────────────────
    test('NR-07.f une constante ajoutée à TOUTES les notes ne change quasi rien '
        '(logit conditionnel sans intercept)', () async {
      Future<Map<String, double>> unCycle(double decalage) async {
        IaMemoryService.instance.resetPourTest();
        final Cycle c = await cycleIsole(
          historique: _corpus(decalageUniforme: decalage),
          cibleKey: 'NR07C6_01012000',
          arrivee: const <int>[1, 2, 3, 4, 5],
        );
        expect(c.issue, IssueCycle.appris);
        return c.obtenu;
      }

      final Map<String, double> a = await unCycle(0.0);
      final Map<String, double> b = await unCycle(70.0);

      final (double dMax, String pire) = _deplacementMax(a, b);

      // Le résultat MESURÉ : l'écart est de l'ordre de 1e-13, pas nul (la
      // pénalisation ½ρ‖θ‖² n'est pas invariante, elle) et certainement pas
      // de l'ordre du déplacement observé en NR-07.e.
      expect(dMax, lessThan(1e-6),
          reason: 'MESURÉ : un décalage uniforme de +70 points sur les 19 notes '
              'ne déplace les poids que de $dMax (sur `$pire`). C\'est attendu '
              'mathématiquement : les logits reçoivent la même constante, que '
              'le softmax annule');

      // Témoin : ce n'est pas un « zéro » de complaisance — la table n'est pas
      // identique bit à bit, la pénalisation laisse une trace.
      expect(dMax, greaterThan(0.0),
          reason: 'la pénalisation ½ρ‖θ‖² n\'est pas invariante : l\'écart ne '
              'doit pas être nul exactement');

      // Et l'apprentissage a bien eu lieu des deux côtés.
      expect(sommeSur(a.values), closeTo(1.0, 1e-9));
      expect(sommeSur(b.values), closeTo(1.0, 1e-9));
    });
  });
}
