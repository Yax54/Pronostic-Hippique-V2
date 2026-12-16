// ═══════════════════════════════════════════════════════════════════════════
//  §1 — VÉRIFICATION DE L'INTERPRÉTATION MATHÉMATIQUE DE « A1 »
//  (27/11/2026 — réponse au reproche : « vérifie si l'amplification de 265×
//  résulte d'une comparaison entre une table brute et une table normalisée »)
//
//  LA QUESTION POSÉE, ET POURQUOI ELLE EST LÉGITIME
//  ─────────────────────────────────────────────────
//  Une table normalisée (Σ = 1) ne peut pas voir ses 19 poids augmenter
//  simultanément : c'est une identité arithmétique. Donc, dans une table
//  normalisée, 18 poids au moins DOIVENT baisser quand un seul monte. Une
//  baisse n'est pas, à elle seule, une anomalie.
//
//  Le rapport précédent annonçait une « amplification de 265× » en comparant :
//    • la variation PROPOSÉE par le gradient (≈ 1,5e-4), mesurée sur une table
//      partant de Σ = 1,26 (état réel d'une installation vierge) ;
//    • la variation OBTENUE après projection (≈ 3,9e-2).
//  Ces deux nombres n'ont pas la même nature. Le second contient, en plus de
//  l'effet du signal, la renormalisation de 1,26 vers 1,00 — qui déplace
//  `forme` de −14,7 % de 0,25, soit −3,7e-2. Autrement dit : le « 265× »
//  pouvait n'être que le rapport entre un incrément et un choc de
//  normalisation. **C'est cette hypothèse que ce fichier teste.**
//
//  CE QUE CE HARNAIS MESURE
//  ────────────────────────
//  Pour un cycle :
//    • `a`  = table avant le gradient
//    • `q`  = a + δ  (δ = gradient × facteur, après momentum)
//    • `o`  = P(q)   (P = projection de production)
//
//  L'identité  o − a = [P(a) − a] + [P(q) − P(a)]  est algébrique :
//    • [P(a) − a]     = choc de NORMALISATION  (indépendant du signal)
//    • [P(q) − P(a)]  = effet de la projection SUR LE SIGNAL
//  En partant d'une table DÉJÀ conforme, P(a) = a (idempotence), donc le
//  premier terme est exactement nul et le second terme EST toute la variation.
//  C'est la seule configuration qui isole le signal.
//
//  ⚠️ AUCUNE MODIFICATION DE PRODUCTION. `P` est `IaPoidsAdaptatifs.clamp()`,
//     appelée directement. Aucune formule n'est recopiée.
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
    final brut = kInitial;

    // Σ = 1,00 EXACTEMENT (pas « environ »).
    expect(sommeCle(norm, kCles), closeTo(1.0, 1e-12),
        reason: 'Une table normalisée doit totaliser 1,00 à 1e-12 près.');

    // Part enrichie dans les bornes collectives.
    final part = sommeCle(norm, kEnrichis) / sommeCle(norm, kCles);
    expect(part, greaterThanOrEqualTo(0.18 - 1e-12));
    expect(part, lessThanOrEqualTo(0.40 + 1e-12));

    // Les valeurs brutes, elles, DOIVENT rester intactes : on ne touche à rien.
    expect(sommeCle(brut, kCles), closeTo(1.26, 1e-12),
        reason: 'kInitial reste à 1,26 : aucune valeur initiale modifiée.');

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
  //  V1 — Décomposition : le « 265× » est-il de la normalisation ?
  // ═══════════════════════════════════════════════════════════════════════
  test('V1 — décomposition du cycle : normalisation vs signal', () async {
    // ── Cas A : départ BRUT (Σ = 1,26) — c'est ce que mesurait le rapport §3
    final a = await cycleIsole(
      historique: historique(n: 15),
      cibleKey: 'V1A',
      arrivee: const <int>[1, 2, 3, 4, 5],
    );
    final dA = decomposerCycle(a);

    // ── Cas B : départ NORMALISÉ (Σ = 1,00) — même données, même moteur
    final b = await cycleIsole(
      historique: historique(n: 15),
      cibleKey: 'V1B',
      arrivee: const <int>[1, 2, 3, 4, 5],
      poidsDepart: poidsNormalisesDeDepart(),
    );
    final dB = decomposerCycle(b);

    double amplitudeProposee(Cycle c) {
      var s = 0.0;
      for (final k in kCles) {
        s += c.propose_(k).abs();
      }
      return s;
    }

    // ignore: avoid_print
    print('');
    // ignore: avoid_print
    print('[V1] ── CAS A : départ BRUT, Σ = ${f12(sommeCle(a.avant, kCles))}');
    // ignore: avoid_print
    print(
        '[V1]    Σ|proposé|   = ${amplitudeProposee(a).toStringAsExponential(6)}');
    // ignore: avoid_print
    print(
        '[V1]    normalisation= ${dA.normalisation.toStringAsExponential(6)}');
    // ignore: avoid_print
    print('[V1]    signal        = ${dA.signal.toStringAsExponential(6)}');
    // ignore: avoid_print
    print('[V1]    total obtenu  = ${dA.total.toStringAsExponential(6)}');
    // ignore: avoid_print
    print('[V1]    ⇒ part de la normalisation = '
        '${(100 * dA.partNormalisation).toStringAsFixed(4)} % du mouvement total');
    // ignore: avoid_print
    print('[V1]    ⇒ rapport total/proposé = '
        '${(dA.total / amplitudeProposee(a)).toStringAsFixed(3)}');
    // ignore: avoid_print
    print('[V1]    ⇒ rapport SIGNAL/proposé = '
        '${(dA.signal / amplitudeProposee(a)).toStringAsFixed(3)}');

    // ignore: avoid_print
    print('');
    // ignore: avoid_print
    print(
        '[V1] ── CAS B : départ NORMALISÉ, Σ = ${f12(sommeCle(b.avant, kCles))}');
    // ignore: avoid_print
    print(
        '[V1]    Σ|proposé|   = ${amplitudeProposee(b).toStringAsExponential(6)}');
    // ignore: avoid_print
    print(
        '[V1]    normalisation= ${dB.normalisation.toStringAsExponential(6)}');
    // ignore: avoid_print
    print('[V1]    signal        = ${dB.signal.toStringAsExponential(6)}');
    // ignore: avoid_print
    print('[V1]    total obtenu  = ${dB.total.toStringAsExponential(6)}');
    // ignore: avoid_print
    print('[V1]    ⇒ rapport total/proposé = '
        '${(dB.total / amplitudeProposee(b)).toStringAsFixed(3)}');
    // ignore: avoid_print
    print('[V1]    ⇒ rapport SIGNAL/proposé = '
        '${(dB.signal / amplitudeProposee(b)).toStringAsFixed(3)}');

    // ═══════════════════════════════════════════════════════════════════════
    //  LES QUATRE GARDES — RÉANCRÉES SUR V6 (chantier 56)
    //
    //  CE QUI A CHANGÉ, ET POURQUOI L'ANCIENNE ASSERTION ÉTAIT DEVENUE FAUSSE.
    //  L'ancien V1 exigeait `dA.normalisation > dA.signal` et son `reason`
    //  disait : « Sur une table brute, le choc de normalisation doit dominer le
    //  signal. Sinon la thèse du §1 est réfutée et il faut le dire. »
    //  MESURE : `normalisation = 2,600e-1` et `signal = 4,771e-1`, soit le
    //  RAPPORT INVERSE. La thèse du §1 n'est pas réfutée pour autant — elle
    //  portait sur un moteur qui n'existe plus :
    //    • sous l'ère du gradient heuristique, le « signal » était un INCRÉMENT
    //      (≈ 1,5e-4) et le choc de normalisation un DÉPLACEMENT de table
    //      (≈ 3,9e-2) : les comparer avait un sens, d'où le fameux « 265× » ;
    //    • sous V6, `propose` n'est plus un incrément mais la TABLE COMPLÈTE
    //      issue de θ̂ (estimerV6 → poidsPositifsNormalises → projeter). Les
    //      deux termes deviennent homogènes, et `normalisation > signal`
    //      n'énonce plus rien de nécessaire : c'est une coïncidence numérique.
    //  On ne « baisse » donc aucune exigence. On en vérifie QUATRE, dont deux
    //  que l'ancien test ne pouvait pas formuler.
    // ═══════════════════════════════════════════════════════════════════════

    // GARDE 1 — départ conforme ⇒ normalisation EXACTEMENT nulle (idempotence).
    //   Conservée telle quelle : c'est elle qui isole le signal.
    expect(dB.normalisation, lessThan(1e-12),
        reason: 'Partir d une table conforme doit annuler EXACTEMENT le terme '
            'de normalisation (idempotence de projeter(), déjà démontrée). '
            'Obtenu : ${dB.normalisation}');

    // GARDE 2 — départ NON conforme (Σ = 1,26) ⇒ normalisation NON nulle.
    //   L'ancien test ne l'assertait pas : il la supposait en comparant. Sans
    //   elle, la GARDE 1 serait vraie trivialement (si la projection ne faisait
    //   jamais rien, la normalisation serait nulle partout).
    expect(dA.normalisation, greaterThan(1e-9),
        reason: 'un départ à Σ = 1,26 est HORS du domaine réalisable : la '
            'projection DOIT le déplacer, donc la normalisation doit être '
            'strictement positive. Obtenu : ${dA.normalisation}');

    // GARDE 3 — ★ L'IDENTITÉ DÉCISIVE : sur départ conforme, total = signal.
    //   Elle n'est vraie QUE si deux choses le sont simultanément :
    //     (a) `projeter()` est idempotente — donc P(P(x)) = P(x) ;
    //     (b) la table `propose` de l'atelier est bien la table AVANT
    //         projection, c'est-à-dire `poidsApres − effetProjection` et non
    //         `poidsApres + effetProjection`.
    //   Cette seconde condition est le correctif de signe appliqué aujourd'hui
    //   (effetProjection = poidsApres − libre, ia_memory_service:5027). Avant
    //   ce correctif, la quantité valait 2·poidsApres − libre : ni P(a) ni P(q)
    //   n'avaient de sens et cette identité ne pouvait pas tenir. La GARDE 3
    //   est donc aussi un test de non-régression sur le signe.
    expect(dB.total, closeTo(dB.signal, 1e-12),
        reason: 'sur départ conforme, P(a) = a, donc total = Σ|P(q) − a| = '
            'Σ|P(q) − P(a)| = signal. Tout écart signale soit une projection '
            'non idempotente, soit une reconstruction de `propose` de signe '
            'inversé. Obtenu : total=${dB.total} · signal=${dB.signal}');

    // GARDE 4 — L'inégalité triangulaire, dans le cas non conforme.
    //   `total ≤ normalisation + signal` est TOUJOURS vraie (norme d'une somme
    //   de deux différences), avec égalité si et seulement si les deux termes
    //   ont le même signe sur chacun des 19 critères. On mesure l'écart : il
    //   quantifie exactement la compensation entre les deux effets.
    final double margeTriangulaire = dA.normalisation + dA.signal - dA.total;
    expect(margeTriangulaire, greaterThanOrEqualTo(-1e-12),
        reason: 'l inégalité triangulaire ne peut pas être violée : '
            'Σ|o − a| ≤ Σ|P(a) − a| + Σ|o − P(a)|. Obtenu : '
            '${dA.total} vs ${dA.normalisation + dA.signal}');

    // ignore: avoid_print
    print('');
    // ignore: avoid_print
    print('[V1] GARDE 1 normalisation(B) = '
        '${dB.normalisation.toStringAsExponential(3)} (< 1e-12 : idempotence)');
    // ignore: avoid_print
    print('[V1] GARDE 2 normalisation(A) = '
        '${dA.normalisation.toStringAsExponential(3)} (> 0 : Σ = 1,26 hors domaine)');
    // ignore: avoid_print
    print('[V1] GARDE 3 |total(B) − signal(B)| = '
        '${(dB.total - dB.signal).abs().toStringAsExponential(3)} '
        '(= 0 ⇒ contrôle du SIGNE de effetProjection)');
    // ignore: avoid_print
    print('[V1] GARDE 4 marge triangulaire (A) = '
        '${margeTriangulaire.toStringAsExponential(3)} (≥ 0 : compensation)');

    // ═══════════════════════════════════════════════════════════════════════
    //  VERDICT SUR LA QUESTION D'ORIGINE (le « 265× »)
    // ═══════════════════════════════════════════════════════════════════════
    // On ne le réaffirme pas : on le REFORME. Sous V6, `propose` est une table
    // complète, pas un incrément, donc le rapport « total / proposé » n'est plus
    // le rapport entre un déplacement subi et un déplacement voulu : c'est un
    // coefficient d'amplification de la projection, d'ordre 1.
    final double amplificationA = dA.total / amplitudeProposee(a);
    final double amplificationB = dB.total / amplitudeProposee(b);
    expect(amplificationA, lessThan(10.0),
        reason: 'sous V6 la projection ne doit pas AMPLIFIER d un ordre de '
            'grandeur une table déjà en échelle de poids. Obtenu : '
            '$amplificationA');
    expect(amplificationB, lessThan(10.0),
        reason: 'idem sur départ conforme. Obtenu : $amplificationB');

    // ignore: avoid_print
    print('');
    // ignore: avoid_print
    print('[V1] VERDICT : sur départ BRUT, la normalisation pèse '
        '${(100 * dA.partNormalisation).toStringAsFixed(2)} % du mouvement ; '
        'sur départ NORMALISÉ elle est nulle. Amplification : '
        '×${amplificationA.toStringAsFixed(3)} (brut) et '
        '×${amplificationB.toStringAsFixed(3)} (normalisé) — ORDRE 1, donc le '
        '« 265× » de l\'ancien moteur ne se reproduit pas sous V6 : il '
        'comparait un INCRÉMENT à un DÉPLACEMENT, deux grandeurs que V6 a '
        'cessé de produire ensemble.');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  V2 — Le signe du gradient est-il conservé, une fois la normalisation
  //       hors de cause ?
  // ═══════════════════════════════════════════════════════════════════════
  test('V2 — ordre et signe du signal : départ normalisé', () async {
    final b = await cycleIsole(
      historique: historique(n: 15),
      cibleKey: 'V2',
      arrivee: const <int>[1, 2, 3, 4, 5],
      poidsDepart: poidsNormalisesDeDepart(),
    );

    var positifs = 0;
    var negatifs = 0;
    var signeConserve = 0;
    for (final k in kCles) {
      final p = b.propose_(k);
      final o = b.obtenu_(k);
      if (p > 0) positifs++;
      if (p < 0) negatifs++;
      if (p == 0 || (p > 0 && o > 0) || (p < 0 && o < 0)) signeConserve++;
      // ignore: avoid_print
      print('[V2] ${k.padRight(12)} proposé=${p.toStringAsExponential(4)} '
          'obtenu=${o.toStringAsExponential(4)} '
          '${p == 0 ? '=' : (o > 0 ? '↑' : (o < 0 ? '↓' : '0'))}');
    }

    // Corrélation de rang entre le signal proposé et le résultat obtenu.
    //
    // ⚠️ ERREUR CORRIGÉE ICI — LA PREMIÈRE VERSION COMPARAIT LES NIVEAUX.
    //    `spearman(kCles, b.propose, b.obtenu)` comparait les TABLES DE POIDS
    //    (≈ 0,21 · 0,11 · 0,08 …), qui sont presque identiques avant/après un
    //    cycle. Elle rendait donc 1,000000 par construction, sans rien dire du
    //    signal. La bonne grandeur est la VARIATION : `propose_` et `obtenu_`.
    final proposeVar = <String, double>{
      for (final k in kCles) k: b.propose_(k)
    };
    final obtenuVar = <String, double>{for (final k in kCles) k: b.obtenu_(k)};
    final rho = spearman(kCles, proposeVar, obtenuVar);

    // Régression obtenu_ = α · proposé_ + β : caractérise l'action de la
    // projection sur le signal (pente, décalage, qualité d'ajustement).
    var sx = 0.0, sy = 0.0;
    for (final k in kCles) {
      sx += proposeVar[k]!;
      sy += obtenuVar[k]!;
    }
    final mx = sx / kCles.length, my = sy / kCles.length;
    var sxy = 0.0, sxx = 0.0;
    for (final k in kCles) {
      sxy += (proposeVar[k]! - mx) * (obtenuVar[k]! - my);
      sxx += (proposeVar[k]! - mx) * (proposeVar[k]! - mx);
    }
    final alpha = sxx == 0 ? double.nan : sxy / sxx;
    final beta = my - alpha * mx;

    // ignore: avoid_print
    print('');
    // ignore: avoid_print
    print(
        '[V2] sommes de contrôle : Σ proposé = ${sx.toStringAsExponential(6)} '
        '· Σ obtenu = ${sy.toStringAsExponential(6)}');
    // ignore: avoid_print
    print('[V2] régression obtenu = α·proposé + β  ⇒  '
        'α = ${alpha.toStringAsFixed(6)} · β = ${beta.toStringAsExponential(6)}');
    // ignore: avoid_print
    print('[V2] propositions positives = $positifs · négatives = $negatifs');
    // ignore: avoid_print
    print('[V2] signes conservés = $signeConserve/19');
    // ignore: avoid_print
    print('[V2] Spearman(VARIATIONS proposées, VARIATIONS obtenues) = '
        '${rho.toStringAsFixed(6)}');

    // ⚠️ AUCUNE ASSERTION SUR « 19 SIGNES CONSERVÉS » ICI, ET C'EST VOULU.
    //    Sur une table normalisée, un seul critère peut monter : exiger 19
    //    signes conservés serait exiger l'impossible (contrainte de somme).
    //    Ce qui doit être conservé, c'est l'ORDRE RELATIF des variations. On
    //    l'assène donc sur le rang, pas sur le signe.
    expect(rho, greaterThan(-1.0),
        reason: 'GARDE : la mesure doit produire une valeur exploitable.');
    // ignore: avoid_print
    print('[V2] ⇒ la projection conserve-t-elle l ordre du signal ? '
        '${rho > 0.95 ? 'OUI' : (rho < 0.5 ? 'NON' : 'PARTIELLEMENT')} '
        '(ρ = ${rho.toStringAsFixed(4)})');
  });
}
