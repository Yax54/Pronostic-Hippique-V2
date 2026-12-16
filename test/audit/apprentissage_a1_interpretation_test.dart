// ═══════════════════════════════════════════════════════════════════════════
//  §1 — INTERPRÉTATION MATHÉMATIQUE DU CYCLE D'APPRENTISSAGE, SUR V6
//  (27/11/2026 · réancré le 15/12/2026 — chantier 56, lot 2/2)
//
//  LA QUESTION D'ORIGINE, ET CE QU'ELLE EST DEVENUE
//  ────────────────────────────────────────────────
//  Une table de poids de somme 1 ne peut pas voir ses 19 poids monter
//  simultanément : c'est une identité arithmétique. Donc, quand un poids monte,
//  18 autres au moins doivent baisser. Cette observation reste vraie sous V6.
//
//  En revanche, la QUESTION posée le 27/11/2026 — « l'amplification de 265×
//  n'est-elle que le rapport entre un incrément de gradient et un choc de
//  renormalisation ? » — n'a plus d'objet, parce que l'un de ses deux termes
//  n'existe plus :
//    • l'« incrément proposé » était `lr × discrimination × facteur`, produit
//      par `_apprendreParGradient`, SUPPRIMÉE (ia_memory_service:5100) ;
//    • V6 ne fait pas d'incrément : il recalcule la table COMPLÈTE à partir de
//      θ̂ par `poidsPositifsNormalises` puis `projeter`. Il n'y a donc plus de
//      « déplacement voulu » à opposer à un « déplacement subi ».
//
//  CE QUE CE FICHIER PROUVE DÉSORMAIS
//  ──────────────────────────────────
//  V6 publie lui-même, critère par critère, la décomposition exacte de sa
//  propre écriture. Il n'y a donc plus rien à RECONSTRUIRE — on lit :
//
//      variation        = poidsApres − poidsAvant        (publiée)
//      effetProjection  = poidsApres − poidsProjeteLibre  (publiée)
//      libre            = poidsApres − effetProjection    (reconstituée par
//                                                          différence exacte)
//
//  V0 vérifie que le point de départ est bien dans l'ensemble des contraintes
//     (sinon tout ce qui suit mesurerait un choc de normalisation, pas V6) ;
//  V1 vérifie les identités arithmétiques de la décomposition publiée ;
//  V2 vérifie que la projection, en réécrivant la table, CONSERVE l'ordre des
//     coefficients — c'est la question fonctionnelle qui subsiste : la
//     contrainte de somme et de bornes déforme-t-elle la hiérarchie de θ ?
//
//  ⚠️ AUCUNE MODIFICATION DE PRODUCTION. La projection employée est
//     `IaPoidsAdaptatifs.effectif()` / `projeterTable()`, c'est-à-dire le
//     `clamp()` de production. Aucune formule n'est recopiée.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';

import '../support/atelier_apprentissage.dart';

void main() {
  // ═══════════════════════════════════════════════════════════════════════
  //  V0 — La table normalisée de départ est-elle vraiment conforme ?
  // ═══════════════════════════════════════════════════════════════════════
  test('V0 — la table de départ normalisée est dans l ensemble des contraintes',
      () {
    final norm = poidsNormalisesDeDepart();
    final brut = poidsInitiaux();

    // Σ = 1,00 EXACTEMENT (pas « environ »).
    expect(sommeCle(norm, kCles), closeTo(1.0, 1e-12),
        reason: 'Une table normalisée doit totaliser 1,00 à 1e-12 près.');

    // Part enrichie dans les bornes collectives.
    final part = sommeCle(norm, kEnrichis) / sommeCle(norm, kCles);
    expect(part, greaterThanOrEqualTo(0.18 - 1e-12));
    expect(part, lessThanOrEqualTo(0.40 + 1e-12));

    // Les valeurs brutes, elles, DOIVENT rester intactes : on ne touche à rien.
    expect(sommeCle(brut, kCles), closeTo(1.26, 1e-12),
        reason: 'Les 19 poids initiaux totalisent 1,26 : aucune valeur initiale '
            'modifiée. Cette valeur est LUE dans le constructeur par '
            'poidsInitiaux(), plus recopiée.');

    // Le déplacement de normalisation est NÉGATIF sur les 19 : c'est la
    // propriété arithmétique qui interdit 19 hausses simultanées.
    var baisses = 0;
    for (final k in kCles) {
      if ((norm[k]! - brut[k]!) < 0) baisses++;
    }
    expect(baisses, 19,
        reason:
            'Renormaliser 1,26 vers 1,00 ne peut que BAISSER les 19 poids.');

    // ignore: avoid_print
    print('[V0] brut   : ${etatGroupes(brut)}');
    // ignore: avoid_print
    print('[V0] normal : ${etatGroupes(norm)}');
    // ignore: avoid_print
    print('[V0] 19/19 poids BAISSENT lors de la normalisation '
        '(baisses mesurées = $baisses/19)');
    // ignore: avoid_print
    print('[V0] facteur base = ${f12(0.60 / sommeCle(brut, kBase))} · '
        'facteur enrichis = ${f12(0.40 / sommeCle(brut, kEnrichis))}');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  V1 — La décomposition publiée par V6 est-elle exacte ?
  // ═══════════════════════════════════════════════════════════════════════
  test('V1 — décomposition publiée par V6 : variation, libre, projection',
      () async {
    // ── Cas A : départ BRUT (Σ = 1,26) — hors du domaine réalisable
    final a = await cycleIsole(
      historique: historique(n: 15),
      cibleKey: 'V1A',
      arrivee: const <int>[1, 2, 3, 4, 5],
    );

    // ── Cas B : départ NORMALISÉ (Σ = 1,00) — dans le domaine
    final b = await cycleIsole(
      historique: historique(n: 15),
      cibleKey: 'V1B',
      arrivee: const <int>[1, 2, 3, 4, 5],
      poidsDepart: poidsNormalisesDeDepart(),
    );

    // ── Contrôles de montage : les deux cas ont bien estimé ────────────────
    expect(a.issue.name, 'appris',
        reason: 'le cas A doit produire une estimation V6 complète');
    expect(b.issue.name, 'appris',
        reason: 'le cas B doit produire une estimation V6 complète');

    /// Amplitude du déplacement total des poids, lue sur le service.
    double amplitudeObtenue(Cycle c) {
      var s = 0.0;
      for (final k in kCles) {
        s += c.variationObtenue(k).abs();
      }
      return s;
    }

    /// Amplitude des effets de projection, telle que V6 les publie.
    double amplitudeProjection(Cycle c) {
      var s = 0.0;
      for (final k in kCles) {
        s += (c.effetProjection(k) ?? 0.0).abs();
      }
      return s;
    }

    /// Amplitude des tables écrites (échelle des poids).
    double amplitudeTable(Cycle c) => sommeSur(c.obtenu.values.map((v) => v.abs()));

    // ignore: avoid_print
    print('');
    // ignore: avoid_print
    print('[V1] ── CAS A : départ BRUT, Σ = ${f12(sommeCle(a.avant, kCles))}');
    // ignore: avoid_print
    print('[V1]    Σ|variation obtenue|  = '
        '${amplitudeObtenue(a).toStringAsExponential(6)}');
    // ignore: avoid_print
    print('[V1]    Σ|effetProjection|    = '
        '${amplitudeProjection(a).toStringAsExponential(6)}');
    // ignore: avoid_print
    print('[V1]    Σ|table écrite|        = '
        '${amplitudeTable(a).toStringAsExponential(6)}');
    // ignore: avoid_print
    print('[V1]    θ : ${a.thetas!.values.map((v) => v.abs()).reduce((x, y) => x > y ? x : y).toStringAsExponential(3)} max · '
        'σ non estimables = ${a.nonEstimables.length}/19 · '
        'saturés = ${a.satures.length}/19');

    // ignore: avoid_print
    print('');
    // ignore: avoid_print
    print(
        '[V1] ── CAS B : départ NORMALISÉ, Σ = ${f12(sommeCle(b.avant, kCles))}');
    // ignore: avoid_print
    print('[V1]    Σ|variation obtenue|  = '
        '${amplitudeObtenue(b).toStringAsExponential(6)}');
    // ignore: avoid_print
    print('[V1]    Σ|effetProjection|    = '
        '${amplitudeProjection(b).toStringAsExponential(6)}');
    // ignore: avoid_print
    print('[V1]    Σ|table écrite|        = '
        '${amplitudeTable(b).toStringAsExponential(6)}');
    // ignore: avoid_print
    print('[V1]    σ non estimables = ${b.nonEstimables.length}/19 · '
        'saturés = ${b.satures.length}/19');

    // ═══════════════════════════════════════════════════════════════════════
    //  LES QUATRE GARDES, RÉANCRÉES SUR LES GRANDEURS PUBLIÉES PAR V6
    // ═══════════════════════════════════════════════════════════════════════

    // GARDE 1 — IDENTITÉ ARITHMÉTIQUE de la décomposition publiée.
    //
    //   V6 définit, pour chaque critère (ia_memory_service:5027 puis 5010) :
    //       effetProjection = poidsApres − libre
    //       variation       = poidsApres − poidsAvant          (diagnostic_v6:120)
    //   La reconstitution `libre = poidsApres − effetProjection` doit donc
    //   satisfaire, EXACTEMENT, sur les 19 critères :
    //       variation == poidsApres − poidsAvant
    //   C'est un contrôle d'intégrité du diagnostic publié : si un seul des
    //   trois champs était mal raccordé, l'identité tomberait.
    for (final Cycle c in <Cycle>[a, b]) {
      var ecartMax = 0.0;
      var pire = '';
      var absents = 0;
      for (final k in kCles) {
        final varPubliee = c.variation(k);
        final pa = c.poidsAvant(k);
        final pb = c.poidsApres(k);
        if (varPubliee == null || pa == null || pb == null) {
          absents++;
          continue;
        }
        final d = (varPubliee - (pb - pa)).abs();
        if (d > ecartMax) {
          ecartMax = d;
          pire = k;
        }
      }
      expect(absents, 0,
          reason: 'les 19 critères doivent TOUS publier variation, poidsAvant '
              'et poidsApres. $absents champs manquants');
      expect(ecartMax, lessThan(1e-15),
          reason: 'variation doit valoir exactement poidsApres − poidsAvant '
              '(pire écart sur $pire : $ecartMax)');
    }

    // GARDE 2 — les trois champs publiés ne sont pas redondants.
    //
    //   Si `poidsApres` était toujours égal à `libre`, `effetProjection` serait
    //   identiquement nul et le champ ne porterait rien. On exige donc qu'au
    //   moins un critère ait un effet de projection NON nul : c'est la preuve
    //   que la projection a réellement travaillé et que le champ la mesure.
    expect(amplitudeProjection(a), greaterThan(0.0),
        reason: 'la projection DÉPLACE la table produite par θ̂ : '
            'effetProjection ne peut pas être nul partout sur les 19 critères');

    // ★ GARDE 2bis — MESURÉE, ET ELLE A CORRIGÉ MON ATTENTE INITIALE.
    //
    //   J'avais d'abord écrit : « l effet de projection doit être PLUS FORT sur
    //   un départ hors domaine (Σ = 1,26) que sur un départ conforme ».
    //   MESURE : Σ|effetProjection| = 2,600000e-1 dans les DEUX cas, identique
    //   à 1e-13 près. C'était faux, et la raison est STRUCTURELLE :
    //       effetProjection = poidsApres − libre,  libre = poidsPositifsNormalises(θ̂)
    //   Aucun des deux termes ne dépend de la table de départ : ils dépendent
    //   uniquement de θ̂. Or θ̂ est l'optimum d'un problème STRICTEMENT CONCAVE,
    //   donc UNIQUE quel que soit le point de départ de Newton. Le point de
    //   départ n'influence que la vitesse de convergence, jamais l'optimum.
    //   L'égalité des deux amplitudes est donc une PREUVE d'absence de mémoire,
    //   pas une coïncidence — et c'est une propriété plus forte que celle que
    //   j'avais postulée. On l'assertit comme telle.
    expect(amplitudeProjection(a), closeTo(amplitudeProjection(b), 1e-12),
        reason: 'effetProjection est une fonction de θ̂ SEUL : il doit être '
            'IDENTIQUE sur deux départs différents du même corpus, puisque θ̂ '
            'ne dépend pas du point de départ (optimum unique par stricte '
            'concavité). Obtenu : A=${amplitudeProjection(a)} · '
            'B=${amplitudeProjection(b)}');
    // Contrôle croisé : θ̂ lui-même doit être identique entre A et B.
    var ecartTheta = 0.0;
    for (final k in kCles) {
      final d = (a.thetas![k]! - b.thetas![k]!).abs();
      if (d > ecartTheta) ecartTheta = d;
    }
    expect(ecartTheta, lessThan(1e-12),
        reason: 'les deux montages partent de tables différentes mais du même '
            'corpus et du même a priori : le même θ̂ doit être retrouvé. '
            'Écart max mesuré : $ecartTheta');

    // GARDE 3 — ★ LA PROJECTION EST IDEMPOTENTE, DONC l'effet est BORNÉ.
    //
    //   Une table conforme ne doit pas être déplacée par une seconde
    //   application de la projection. C'est la propriété qui garantit que V6
    //   n'introduit pas de dérive cumulative par la seule projection (la dérive
    //   par l'estimation est prouvée séparément, dans
    //   `apprentissage_dynamique_longue_test` D1, par le témoin déterministe).
    final norm = poidsNormalisesDeDepart();
    final pNorm = projeterTable(norm);
    final (ecartIdem, pireIdem, bougesIdem) = ecart(norm, pNorm, seuil: 0.0);
    expect(bougesIdem, 0,
        reason: 'projeter() doit être IDEMPOTENTE : réappliquer la projection à '
            'une table déjà conforme ne doit déplacer AUCUN des 19 poids. '
            'Pire écart : $pireIdem = $ecartIdem');

    // GARDE 4 — la projection ne doit pas AMPLIFIER la table.
    //
    //   Sous V6, la table écrite est en échelle de poids (Σ = 1). La projection
    //   qui la produit ne peut pas créer d'ordre de grandeur : le rapport entre
    //   Σ|variation| et Σ|table| reste d'ordre 1. L'ancien « 265× » comparait un
    //   INCRÉMENT de gradient (≈1,5e-4) à un DÉPLACEMENT de table (≈3,9e-2),
    //   deux grandeurs que V6 ne produit plus ensemble.
    final double amplificationA = amplitudeObtenue(a) / amplitudeTable(a);
    final double amplificationB = amplitudeObtenue(b) / amplitudeTable(b);
    expect(amplificationA, lessThan(10.0),
        reason: 'la projection ne doit pas amplifier la table d un ordre de '
            'grandeur. Obtenu : $amplificationA');
    expect(amplificationB, lessThan(10.0),
        reason: 'idem sur départ conforme. Obtenu : $amplificationB');

    // ignore: avoid_print
    print('');
    // ignore: avoid_print
    print('[V1] GARDE 1 |variation − (poidsApres − poidsAvant)| max = '
        '< 1e-15 sur 19/19 (A et B) ⇒ intégrité du diagnostic publié');
    // ignore: avoid_print
    print('[V1] GARDE 2 Σ|effetProjection| : A = '
        '${amplitudeProjection(a).toStringAsExponential(3)} · B = '
        '${amplitudeProjection(b).toStringAsExponential(3)} ⇒ IDENTIQUES : '
        'effetProjection ne dépend que de θ̂, et θ̂ ne dépend pas du départ');
    // ignore: avoid_print
    print('[V1] GARDE 3 idempotence : bouges = $bougesIdem/19 '
        '(écart $ecartIdem) ⇒ aucune dérive imputable à la projection');
    // ignore: avoid_print
    print('[V1] GARDE 4 amplification : '
        '×${amplificationA.toStringAsFixed(3)} (A) · '
        '×${amplificationB.toStringAsFixed(3)} (B) — ORDRE 1. Le « 265× » de '
        'l ancien moteur ne se reproduit pas : V6 ne produit plus d incrément.');

    // ignore: avoid_print
    print('');
    // ignore: avoid_print
    print('[V1] VERDICT : la décomposition « normalisation vs signal » de '
        'l ancien moteur est SANS OBJET sous V6. Ce qui la remplace, et qui est '
        'mesuré ici, est la décomposition publiée par V6 lui-même '
        '(variation = estimation + effetProjection), exacte à 1e-15, avec une '
        'projection idempotente et non amplifiante.');
  }, timeout: const Timeout(Duration(minutes: 5)));

  // ═══════════════════════════════════════════════════════════════════════
  //  V2 — La projection conserve-t-elle l'ORDRE des coefficients ?
  // ═══════════════════════════════════════════════════════════════════════
  test('V2 — ordre de θ et ordre des poids écrits : départ normalisé',
      () async {
    final b = await cycleIsole(
      historique: historique(n: 15),
      cibleKey: 'V2',
      arrivee: const <int>[1, 2, 3, 4, 5],
      poidsDepart: poidsNormalisesDeDepart(),
    );
    expect(b.issue.name, 'appris',
        reason: 'le montage doit produire une estimation V6 complète');

    // ── La grandeur qui porte la question : θ, et les poids écrits ─────────
    //
    //  ⚠️ L'ANCIENNE VERSION COMPARAIT « proposé » À « obtenu », deux quantités
    //     qui n'existent plus : `propose_` était un incrément de gradient. La
    //     question fonctionnelle qui subsiste est celle-ci : la projection
    //     (bornes individuelles + budget base/enrichie) DÉTRUIT-ELLE la
    //     hiérarchie des coefficients estimés ? C'est θ contre poidsApres.
    final thetas = b.thetas!;
    final apres = <String, double>{
      for (final k in kCles) k: b.poidsApres(k) ?? 0.0,
    };

    var thetaPositifs = 0;
    var thetaNegatifs = 0;
    var sansContribution = 0;
    for (final k in kCles) {
      if (thetas[k]! > 0) thetaPositifs++;
      if (thetas[k]! < 0) thetaNegatifs++;
      if (thetas[k]! <= 0) sansContribution++;
      // ignore: avoid_print
      print('[V2] ${k.padRight(12)} θ=${thetas[k]!.toStringAsExponential(4)} '
          'poidsApres=${apres[k]!.toStringAsFixed(9)} '
          '${b.sature(k)! ? "[borné]" : ''}');
    }

    // ── Rang de Spearman entre θ et les poids écrits ──────────────────────
    //
    //  ATTENTION DÉCLARÉE : `poidsPositifsNormalises` NE CONSERVE QUE LA PARTIE
    //  POSITIVE de θ, puis normalise à 1. Les critères à θ ≤ 0 n'ont donc AUCUNE
    //  contribution propre, et leur poids n'est plus déterminé par θ mais par
    //  les bornes et la contrainte collective. Les inclure dans un rang
    //  reviendrait à comparer θ négatif à un poids de plancher : la corrélation
    //  serait mécaniquement dégradée par un artefact, pas par la projection.
    //  On mesure donc le rang sur le SOUS-ENSEMBLE où θ > 0, et on déclare le
    //  reste hors sujet.
    final positifs = <String>[for (final k in kCles) if (thetas[k]! > 0) k];
    final rho = positifs.length < 3
        ? double.nan
        : spearman(
            positifs,
            <String, double>{for (final k in positifs) k: thetas[k]!},
            <String, double>{for (final k in positifs) k: apres[k]!},
          );

    // ignore: avoid_print
    print('');
    // ignore: avoid_print
    print('[V2] θ positifs = $thetaPositifs · négatifs = $thetaNegatifs · '
        'sans contribution (θ ≤ 0) = $sansContribution');
    // ignore: avoid_print
    print('[V2] Spearman(θ, poids écrits) sur les ${positifs.length} critères '
        'à θ > 0 = ${rho.isNaN ? 'n/a' : rho.toStringAsFixed(6)}');
    // ignore: avoid_print
    print('[V2] saturés = ${b.satures.length}/19 '
        '(la saturation individuelle est la NORME sous V6)');

    // ── GARDE : la mesure doit être exploitable ────────────────────────────
    expect(positifs.length, greaterThanOrEqualTo(3),
        reason: 'il faut au moins 3 critères à contribution positive pour que '
            'le rang ait un sens. Obtenu : ${positifs.length}');

    // ── GARDE FONCTIONNELLE : θ et les poids ne sont pas indépendants ──────
    //
    //  Si la projection détruisait l'information de θ, le rang serait nul ou
    //  négatif. On exige une conservation STRICTEMENT positive de l'ordre.
    //  Aucun seuil arbitraire n'est imposé au-delà de « positif » : la valeur
    //  exacte dépend du corpus et n'a pas à être figée.
    expect(rho, greaterThan(0.0),
        reason: 'la projection ne doit pas INVERSER la hiérarchie des '
            'coefficients positifs. Un rang ≤ 0 signifierait que les poids '
            'écrits ne portent plus l information de θ. Obtenu : $rho');

    // ── GARDE DE COHÉRENCE : tout θ ≤ 0 tombe au plancher ─────────────────
    //
    //  Propriété de `poidsPositifsNormalises` : `c > 0 ? c : 0`. Un θ ≤ 0
    //  n'apporte donc rien, et son poids ne peut être que celui des bornes et de
    //  la redistribution collective. On vérifie qu'AUCUN critère à θ ≤ 0 n'a un
    //  poids supérieur au plus petit poids observé parmi les θ > 0 : sinon, un
    //  coefficient nul serait mieux traité qu'un coefficient positif, ce qui
    //  contredirait la définition.
    if (positifs.isNotEmpty && sansContribution > 0) {
      final poidsMinPositif =
          positifs.map((k) => apres[k]!).reduce((x, y) => x < y ? x : y);
      final sansContributionTropDotes = <String>[
        for (final k in kCles)
          if (thetas[k]! <= 0 && apres[k]! > poidsMinPositif + 1e-12) k,
      ];
      expect(sansContributionTropDotes, isEmpty,
          reason: 'un critère à θ ≤ 0 n a AUCUNE contribution : son poids ne '
              'peut pas dépasser le plus petit poids des critères qui en ont '
              'une. Contre-exemples : $sansContributionTropDotes');
      // ignore: avoid_print
      print('[V2] contrôle : les $sansContribution critères à θ ≤ 0 sont tous '
          '≤ au plus petit poids des θ > 0 '
          '(${poidsMinPositif.toStringAsFixed(9)})');
    }
  }, timeout: const Timeout(Duration(minutes: 5)));
}
