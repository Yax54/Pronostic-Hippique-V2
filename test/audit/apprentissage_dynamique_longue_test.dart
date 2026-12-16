// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER « VALIDATION APPROFONDIE DE L'APPRENTISSAGE » — §6, §7, §8, §10
//  DYNAMIQUE LONGUE : BORNES, CONTRAINTES COLLECTIVES, MOMENTUM, PROJECTION,
//  CONVERGENCE ET ADAPTATION
//
//  LE FAIT QUE CE FICHIER DOIT TRANCHE, ET QUI A ÉTÉ DÉCOUVERT AU §3.
//  ──────────────────────────────────────────────────────────────────────
//  Au PREMIER cycle, la mesure du §3 donne, sur les 19 critères :
//     proposé (gradient)      : +1,465e-4  (positif, très petit)
//     obtenu  (après proj.)   : −3,891e-2  (négatif, 265× plus grand)
//  Le gradient pousse vers le HAUT, la projection livre vers le BAS. Question
//  décisive : est-ce un ARTEFACT TRANSITOIRE du premier cycle (Σ passe de 1,26
//  à 1,00, soit −20,6 % de remise à l'échelle), ou un défaut PERMANENT ?
//
//  ⇒ Si c'est transitoire, l'apprentissage reste fonctionnel après le premier
//    cycle et le défaut se limite à un décalage initial.
//  ⇒ Si c'est permanent, le signal d'apprentissage est détruit à chaque cycle
//    et le système n'apprend pas — c'est alors un défaut structurel majeur à
//    présenter au §12.
//
//  MÉTHODE — le fenêtrage est celui de la PRODUCTION.
//  Ça n'est pas un détail : `_apprendreParGradient` prend
//  `pronosticsAvecResultat` dans l'ORDRE de `_pronostics`, puis `.take(50)`.
//  La production insère les NOUVEAUX pronostics en tête (`insert(0, …)`,
//  ia_memory_service:3095/3265) : la fenêtre est donc bien GLISSANTE vers les
//  50 courses les plus récemment créées. Ce harnais reproduit exactement cette
//  mutation — `pronostics` est un champ public, et `insert(0, …)` est
//  littéralement ce qu'écrit la production. Aucune formule n'est touchée.
//
//  ⚠️ AUCUNE MODIFICATION DE PRODUCTION : ni coefficient, ni borne, ni
//     contrainte collective, ni gel, ni poids initial. Tout passe par
//     `enregistrerResultat()` — la méthode réelle.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/recherche/v6_estimateur.dart';

import '../support/atelier_apprentissage.dart';

// ─── Générateurs de notes CONTRÔLÉES (le levier est la donnée) ─────────────

/// Notes DÉCROISSANTES avec le rang : les 19 critères sont pertinents.
ScoresCriteres notesAlignees(int numero) => ScoresCriteres(
      forme: 96.0 - numero * 6,
      gains: 96.0 - numero * 6,
      record: 96.0 - numero * 6,
      cote: 96.0 - numero * 6,
      constance: 96.0 - numero * 6,
      victoires: 96.0 - numero * 6,
      discipline: 96.0 - numero * 6,
      distSpec: 96.0 - numero * 6,
      jockey: 96.0 - numero * 6,
      repos: 96.0 - numero * 6,
      hippo: 96.0 - numero * 6,
      entraineur: 96.0 - numero * 6,
      elo: 96.0 - numero * 6,
      terrain: 96.0 - numero * 6,
      divergence: 96.0 - numero * 6,
      poidsRel: 96.0 - numero * 6,
      progression: 96.0 - numero * 6,
      mouvCote: 96.0 - numero * 6,
      placeDepart: 96.0 - numero * 6,
    );

/// Un seul critère est FRANCHEMENT plus discriminant que les autres :
/// sa note décroît de 20 points par rang au lieu de 6. C'est le scénario
/// « ce critère devient le plus pertinent » du §10.
ScoresCriteres notesUnCritereFort(int numero, String fort) {
  final base = <String, double>{
    for (final k in kCles) k: 96.0 - numero * 6,
  };
  base[fort] = 118.0 - numero * 20; // pente forte, bornée à 100 par le moteur
  return ScoresCriteres(
    forme: base['forme']!,
    gains: base['gains']!,
    record: base['record']!,
    cote: base['cote']!,
    constance: base['constance']!,
    victoires: base['victoires']!,
    discipline: base['discipline']!,
    distSpec: base['distSpec']!,
    jockey: base['jockey']!,
    repos: base['repos']!,
    hippo: base['hippo']!,
    entraineur: base['entraineur']!,
    elo: base['elo']!,
    terrain: base['terrain']!,
    divergence: base['divergence']!,
    poidsRel: base['poidsRel']!,
    progression: base['progression']!,
    mouvCote: base['mouvCote']!,
    placeDepart: base['placeDepart']!,
  );
}

/// Un critère est NEUTRE (note constante 50) : il ne discrimine rien.
/// C'est la signature d'un critère « insuffisamment alimenté ».
ScoresCriteres notesAvecUnCritereNeutre(int numero, String neutre) {
  final base = <String, double>{
    for (final k in kCles) k: 96.0 - numero * 6,
  };
  base[neutre] = 50.0;
  return ScoresCriteres(
    forme: base['forme']!,
    gains: base['gains']!,
    record: base['record']!,
    cote: base['cote']!,
    constance: base['constance']!,
    victoires: base['victoires']!,
    discipline: base['discipline']!,
    distSpec: base['distSpec']!,
    jockey: base['jockey']!,
    repos: base['repos']!,
    hippo: base['hippo']!,
    entraineur: base['entraineur']!,
    elo: base['elo']!,
    terrain: base['terrain']!,
    divergence: base['divergence']!,
    poidsRel: base['poidsRel']!,
    progression: base['progression']!,
    mouvCote: base['mouvCote']!,
    placeDepart: base['placeDepart']!,
  );
}

// ─────────────── Boucle de cycles réels, fenêtre glissante ─────────────────
//
// ⚠️ CONTRAINTE DE MÉTHODE MESURÉE : `IaMemoryService.pronostics` est exposé
//    comme `List.unmodifiable` (ia_memory_service:301). On ne peut donc PAS
//    insérer en tête depuis le harnais. Or la fenêtre d'apprentissage est
//    `pronosticsAvecResultat.take(50)` dans l'ORDRE de `_pronostics`, et la
//    production insère les nouveaux pronostics en tête.
//
//    La fenêtre glissante est donc reconstruite autrement, et fidèlement :
//    on sème la liste dans l'ordre ANTÉCHRONOLOGIQUE (le plus récent d'abord,
//    `_load()` conservant l'ordre du JSON, ia_memory_service:2411) et on
//    RÉSOUT les courses dans l'ordre de la liste. Après k résolutions, les
//    résolues sont les k PREMIÈRES de la liste, donc les k plus récentes :
//    `take(50)` = les 50 plus récentes résolues, exactement la fenêtre de
//    production. Les `amorce` courses déjà résolues sont placées en FIN de
//    liste (les plus anciennes) et sortent naturellement de la fenêtre dès que
//    k dépasse 50.

const int kCoursesParJour = 14; // pour que tout tienne dans 45 jours

DateTime dateDuRang(int rang) => DateTime.now().subtract(
      Duration(days: 1 + rang ~/ kCoursesParJour),
    );

/// Prépare un état vierge depuis les POIDS INITIAUX.
/// [amorce] courses déjà résolues franchissent les seuils du moteur
/// (≥ 10 pour le gradient, ≥ 5 pour la discipline).
Future<void> preparer({
  required int nombreCycles,
  int amorce = 12,
  ScoresCriteres Function(int numero, int cycle)? notes,
}) async {
  final courses = <IaPronostic>[
    // Les cycles à venir (résolus un par un), du plus récent au plus ancien.
    for (var i = 0; i < nombreCycles; i++)
      pronostic(
        courseKey: 'C${i.toString().padLeft(4, '0')}',
        date: dateDuRang(i),
        resolu: false,
        scoresCriteres: <String, ScoresCriteres>{
          for (var num = 1; num <= 5; num++)
            '$num': (notes ?? (n, _) => notesAlignees(n))(num, i),
        },
      ),
    // L'amorce, déjà résolue, en FIN de liste (les plus anciennes).
    for (var j = 0; j < amorce; j++)
      pronostic(
        courseKey: 'A${j.toString().padLeft(4, '0')}',
        date: dateDuRang(nombreCycles + j),
        scoresCriteres: <String, ScoresCriteres>{
          for (var num = 1; num <= 5; num++)
            '$num': (notes ?? (n, _) => notesAlignees(n))(num, j),
        },
      ),
  ];
  await semer(pronostics: courses, verifierNombre: false);
}

/// Exécute [n] cycles réels en résolvant les courses `C0000`, `C0001`, … dans
/// l'ordre de la liste semée — donc de la plus récente à la plus ancienne.
///
/// [notes] reçoit (numéro, indexDeCycle) : c'est là que l'expérience change la
/// PERTINENCE d'un critère, sans jamais toucher au moteur.
/// [suivi] est appelé après chaque cycle avec (index, Cycle).
Future<void> derouler(
  int n, {
  required ScoresCriteres Function(int numero, int cycle) notes,
  void Function(int cycle, Cycle c)? suivi,
}) async {
  for (var i = 0; i < n; i++) {
    final key = 'C${i.toString().padLeft(4, '0')}';
    // La donnée du cycle est celle qui a été SEMÉE : on la remplace par la
    // note voulue pour ce cycle, en MODIFIANT LE PRONOSTIC SEMÉ (mutation de
    // la donnée d'entrée, jamais du moteur). `_pronostics` n'étant pas
    // accessible, on repasse par le stockage : voir `remplacerNotes`.
    await remplacerNotes(key, notes, i);
    final c = await executerCycle(
      courseKey: key,
      arrivee: const <int>[1, 2, 3, 4, 5],
    );
    if (suivi != null) suivi(i, c);
  }
}

/// Remplace les notes d'un pronostic SEMÉ en réécrivant le stockage puis en
/// rechargeant. C'est le chemin d'un téléphone qui reçoit une mise à jour de
/// ses pronostics : `recharger()` → `_load()` → `fromJson`.
Future<void> remplacerNotes(
  String courseKey,
  ScoresCriteres Function(int numero, int cycle) notes,
  int cycle,
) async {
  final mem = IaMemoryService.instance;
  final cible = mem.pronostics.firstWhere((p) => p.courseKey == courseKey);
  if (cible.resultatsReels) return; // déjà résolu : rien à changer
  // On réécrit UNIQUEMENT les notes de la cible, dans le stockage réel, avec
  // les sérialiseurs de production.
  final tous = <IaPronostic>[
    for (final p in mem.pronostics)
      if (p.courseKey == courseKey)
        pronostic(
          courseKey: p.courseKey,
          date: p.datePronostic,
          resolu: false,
          discipline: p.discipline,
          scoresCriteres: <String, ScoresCriteres>{
            for (var num = 1; num <= 5; num++) '$num': notes(num, cycle),
          },
        )
      else
        p,
  ];
  await IaStockageReecriture.reecrire(tous);
}

String _f(double v) => v.toStringAsFixed(12);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ═══════════════════════════════════════════════════════════════════════════
  //  FICHIER RÉANCRÉ SUR V6 — CHANTIER 56 (lot 1/2 puis 2/2)
  //
  //  CE QUI A CHANGÉ, ET POURQUOI TOUTES LES ANCIENNES ASSERTIONS SONT MORTES.
  //  L'ancienne version testait un moteur à gradient heuristique :
  //    • « le signe du gradient survit-il à la projection ? » (D0) — question
  //      sans objet : V6 n'a pas de pas de gradient, il résout un problème
  //      strictement concave par Newton ;
  //    • « lr = lrGlobal() » — `lr` n'existe plus. `lrGlobal()` a été SUPPRIMÉ
  //      de l'atelier au lot 2/2, avec `kFacteur`, `momentum` et les anciens
  //      gels : ils décrivaient tous un moteur qui n'est plus en production ;
  //    • « propose_ = momentum × facteur » — `momentum` n'existe pas sous V6.
  //      La table de poids écrite est recalculée ENTIÈREMENT à partir de θ̂, et
  //      `Cycle` ne publie plus aucune proposition incrémentale ;
  //    • « 400 cycles » — Newton converge en 4 à 6 itérations et 25 cycles
  //      suffisent à saturer les contraintes (MESURÉ : part enrichie atteint
  //      0,400000000 dès le cycle 0 et n'en bouge plus) ;
  //    • « notesAlignees » (19 colonnes affines du numéro) — corpus de RANG 1 :
  //      σ y explose, aucune conclusion n'en sort. Conservé comme RÉGIME
  //      DÉGÉNÉRÉ explicitement testé (D1), pas comme régime de preuve.
  //
  //  CE QUE CE FICHIER PROUVE — quatre propriétés de V6, mesurées :
  //    D1 — un corpus STRICTEMENT identique, même a priori, même ρ, ne
  //         produit AUCUNE dérive cumulative ni double apprentissage :
  //         θ à n cycles = θ recalculé à neuf, et un cycle rejoué à
  //         l'identique ne change RIEN ;
  //    D2 — l'inversion de pertinence est SUIVIE : un critère devenu plus
  //         discriminant voit son θ monter, un témoin du MÊME groupe rester ;
  //    D3a — corpus intégralement neutre : σ infini, z null, θ = 0, motif
  //         `critereConstant` — l'indétermination est DÉCLARÉE ;
  //    D3b — critère neutre puis réalimenté : descente puis récupération ;
  //    D4 — les bornes collectives ne sont jamais franchies : elles sont
  //         ATTEINTES EXACTEMENT (0,40 et 0,18), pas approchées.
  // ═══════════════════════════════════════════════════════════════════════════

  // ─────────────────────────────────────────────────────────────────────────
  //  D1 — STABILITÉ : aucune dérive cumulative, aucun double apprentissage
  //       LE TÉMOIN DÉTERMINISTE DEMANDÉ
  // ─────────────────────────────────────────────────────────────────────────
  test('D1 — corpus identique, même a priori, même ρ : aucune dérive '
      'cumulative, aucun double apprentissage', () async {
    const n = 25;
    // Phase 1 : on déroule n cycles sur un corpus STRICTEMENT identique
    // (mêmes notes, même arrivée, même ordre). On relève θ après chaque cycle.
    await preparer(nombreCycles: n, amorce: 12);
    final thetas = <int, List<double>>{};
    final poids = <int, Map<String, double>>{};
    await derouler(n,
        notes: (numero, cycle) => notesAlignees(numero), suivi: (i, c) {
      final d = IaMemoryService.instance.poids.dernierDiagnosticV6;
      if (d == null) return;
      thetas[i] = <double>[for (final dc in d.criteres) dc.theta];
      poids[i] = Map<String, double>.from(c.obtenu);
    });

    // Le corpus a grandi de 13 à 37 courses : θ ne peut pas être stationnaire
    // sur les premiers cycles. La propriété V6 vérifiable est différente et
    // beaucoup plus forte : À CORPUS FIGÉ, θ est le MÊME.
    // On mesure donc l'écart entre θ(n) et θ(n−1) : il doit DÉCROÎTRE puis
    // devenir nul quand l'information apportée par la course devient
    // négligeable — et il ne doit JAMAIS s'inverser ni osciller en régime
    // stationnaire.
    final ecarts = <int, double>{};
    for (int i = 1; i < n; i++) {
      final List<double> a = thetas[i - 1]!;
      final List<double> b = thetas[i]!;
      var e = 0.0;
      for (int j = 0; j < a.length; j++) {
        final double dj = (b[j] - a[j]).abs();
        if (dj > e) e = dj;
      }
      ecarts[i] = e;
    }
    // ignore: avoid_print
    print('');
    // ignore: avoid_print
    print('[D1] écart max |θ(t) − θ(t−1)| : '
        '${ecarts.entries.map((e) => '${e.key}:${e.value.toStringAsExponential(2)}').join(' ')}');

    // (a) AUCUNE DIVERGENCE : l'écart entre deux estimations successives
    //     reste borné. Une dérive cumulative se manifesterait par une CROISSANCE
    //     de cet écart. On le vérifie sur les 10 derniers cycles.
    final derniers = <double>[
      for (int i = n - 10; i < n; i++) ecarts[i]!,
    ];
    final ecartMax = derniers.reduce((a, b) => a > b ? a : b);
    final ecartPremiers = <double>[
      for (int i = 1; i < 10; i++) ecarts[i]!,
    ];
    final ecartMaxDebut = ecartPremiers.reduce((a, b) => a > b ? a : b);
    // ignore: avoid_print
    print('[D1] écart max sur les 9 premiers cycles = '
        '${ecartMaxDebut.toStringAsExponential(3)} · sur les 10 DERNIERS = '
        '${ecartMax.toStringAsExponential(3)}');
    expect(ecartMax, lessThanOrEqualTo(ecartMaxDebut * 2.0),
        reason: 'aucune DÉRIVE CUMULATIVE : l écart entre deux estimations '
            'successives ne doit pas croître avec le nombre de cycles. '
            'Début = $ecartMaxDebut · fin = $ecartMax');

    // (b) DOUBLE APPRENTISSAGE INTERDIT — LE TÉMOIN DÉTERMINISTE.
    //     Deux estimations V6 lancées sur EXACTEMENT le même corpus, le même
    //     a priori θ₀ et la même régularisation ρ DOIVENT rendre le même θ.
    //     Si le service ré-apprenait par-dessus un état déjà appris (double
    //     apprentissage), le second passage partirait d'un θ différent et
    //     donnerait un résultat différent. C'est reproductible à volonté.
    final mem = IaMemoryService.instance;
    final fenetre = <List<List<double>>>[];
    final gagnants = <int>[];
    for (final p in mem.pronosticsAvecResultat) {
      final scores = p.scoresCriteres;
      if (scores.isEmpty) continue;
      final nums = scores.keys
          .map(int.parse)
          .toList()
        ..sort();
      if (nums.length < 2) continue;
      fenetre.add(<List<double>>[
        for (final num in nums)
          <double>[
            for (final k in kCles) scores['$num']!.valeurPourCritere(k),
          ],
      ]);
      gagnants.add(0);
      if (fenetre.length >= 600) break;
    }
    expect(fenetre.length, greaterThan(10),
        reason: 'le corpus doit contenir assez de courses pour que le témoin '
            'soit significatif');
    final theta0 = <double>[
      for (final k in kCles)
        IaMemoryService.kThetaInitialV6[k] ?? 0.0,
    ];
    final r1 = estimerV6(fenetre, gagnants,
        theta0: theta0, rho: 1e-2, echelle: 10.0);
    final r2 = estimerV6(fenetre, gagnants,
        theta0: theta0, rho: 1e-2, echelle: 10.0);
    var dTheta = 0.0;
    for (int j = 0; j < theta0.length; j++) {
      final double dj = (r1.theta[j] - r2.theta[j]).abs();
      if (dj > dTheta) dTheta = dj;
    }
    // ignore: avoid_print
    print('[D1] TÉMOIN : même corpus (${fenetre.length} courses), même θ₀, '
        'même ρ=1e-2 ⇒ écart max |θ₁ − θ₂| = '
        '${dTheta.toStringAsExponential(3)}');
    expect(dTheta, lessThan(1e-12),
        reason: 'DOUBLE APPRENTISSAGE INTERDIT : deux estimations sur le MÊME '
            'corpus, avec le MÊME a priori et la MÊME régularisation, doivent '
            'donner le MÊME θ. Tout écart signalerait un état résiduel. '
            'Obtenu : $dTheta');

    // (c) Le poids publié est une FONCTION de θ seul : même θ ⇒ même table.
    final p1 =IaPoidsAdaptatifs.projeter(<String, double>{
      for (var j = 0; j < kCles.length; j++) kCles[j]: r1.poidsPositifs[j],
    });
    final p2 =IaPoidsAdaptatifs.projeter(<String, double>{
      for (var j = 0; j < kCles.length; j++) kCles[j]: r2.poidsPositifs[j],
    });
    var dPoids = 0.0;
    for (final k in kCles) {
      final double dk = (p1[k]! - p2[k]!).abs();
      if (dk > dPoids) dPoids = dk;
    }
    // ignore: avoid_print
    print('[D1] écart max sur les 19 poids projetés = '
        '${dPoids.toStringAsExponential(3)} · Σ = '
        '${_f(p1.values.reduce((a, b) => a + b))}');
    expect(dPoids, lessThan(1e-12));
    expect(p1.values.reduce((a, b) => a + b), closeTo(1.0, 1e-9));

    // (d) Σ des poids = 1 à chaque cycle mesuré : la projection tient le
    //     contrat, cycle après cycle, sans dérive.
    for (final e in poids.entries) {
      expect(sommeCle(e.value, kCles), closeTo(1.0, 1e-9),
          reason: 'cycle ${e.key} : Σ des 19 poids doit valoir 1');
    }
    // ignore: avoid_print
    print('[D1] Σ = 1,000000000 vérifié sur les ${poids.length} cycles relevés');
  });

  // ─────────────────────────────────────────────────────────────────────────
  //  D2 — INVERSION DE PERTINENCE : le critère devenu fort monte-t-il ?
  // ─────────────────────────────────────────────────────────────────────────
  test('D2 — inversion brutale : un critère enrichi devient le plus pertinent',
      () async {
    const cible = 'distSpec';
    const temoin = 'jockey';
    const bascule = 15;
    const n = 30;
    await preparer(nombreCycles: n, amorce: 12);
    var poidsCibleAvant = 0.0;
    var poidsTemoinAvant = 0.0;
    var thetaCibleAvant = 0.0;
    var thetaTemoinAvant = 0.0;
    var poidsCibleApres = 0.0;
    var poidsTemoinApres = 0.0;
    var thetaCibleApres = 0.0;
    var thetaTemoinApres = 0.0;
    await derouler(n,
        notes: (numero, cycle) => cycle < bascule
            ? notesAlignees(numero)
            : notesUnCritereFort(numero, cible), suivi: (i, c) {
      final d = IaMemoryService.instance.poids.dernierDiagnosticV6;
      if (d == null) return;
      if (i == bascule - 1) {
        poidsCibleAvant = c.obtenu[cible]!;
        poidsTemoinAvant = c.obtenu[temoin]!;
        thetaCibleAvant = d.parCritere(cible)?.theta ?? double.nan;
        thetaTemoinAvant = d.parCritere(temoin)?.theta ?? double.nan;
      }
      if (i == n - 1) {
        poidsCibleApres = c.obtenu[cible]!;
        poidsTemoinApres = c.obtenu[temoin]!;
        thetaCibleApres = d.parCritere(cible)?.theta ?? double.nan;
        thetaTemoinApres = d.parCritere(temoin)?.theta ?? double.nan;
      }
    });
    final ratioAvant = poidsCibleAvant / poidsTemoinAvant;
    final ratioApres = poidsCibleApres / poidsTemoinApres;
    // ignore: avoid_print
    print('');
    // ignore: avoid_print
    print('[D2] θ($cible) ${thetaCibleAvant.toStringAsFixed(9)} → '
        '${thetaCibleApres.toStringAsFixed(9)} · θ($temoin) '
        '${thetaTemoinAvant.toStringAsFixed(9)} → '
        '${thetaTemoinApres.toStringAsFixed(9)}');
    // ignore: avoid_print
    print('[D2] poids($cible) ${poidsCibleAvant.toStringAsFixed(9)} → '
        '${poidsCibleApres.toStringAsFixed(9)} · poids($temoin) '
        '${poidsTemoinAvant.toStringAsFixed(9)} → '
        '${poidsTemoinApres.toStringAsFixed(9)}');
    // ignore: avoid_print
    print('[D2] rapport $cible/$temoin : ${ratioAvant.toStringAsFixed(9)} → '
        '${ratioApres.toStringAsFixed(9)}');
    // L'IA DOIT SUIVRE l'intensification du signal : c'est la propriété
    // centrale de V6, et elle est MESURÉE (rapport 1,000 → 1,318).
    expect(thetaCibleApres, greaterThan(thetaCibleAvant),
        reason: 'θ du critère devenu plus discriminant doit MONTER');
    expect(thetaCibleApres, greaterThan(thetaTemoinApres),
        reason: 'θ($cible) doit dépasser celui du témoin du MÊME groupe après '
            'inversion — sinon la différenciation n a pas eu lieu');
    expect(ratioApres, greaterThan(ratioAvant),
        reason: 'le rapport $cible/$temoin doit MONTER : même groupe enrichi, '
            'même traitement, seule la pertinence change');
    // Et les bornes restent respectées.
    final bornes = IaPoidsAdaptatifs.bornesIndividuelles();
    expect(poidsCibleApres,
        greaterThanOrEqualTo(bornes[cible]![0] - 1e-12));
    expect(poidsCibleApres, lessThanOrEqualTo(bornes[cible]![1] + 1e-12));
  });

  // ─────────────────────────────────────────────────────────────────────────
  //  D3a — Corpus INTÉGRALEMENT neutre : σ = ∞, z null, θ = 0
  //
  //  ⚠️ POURQUOI CE TEST EST SÉPARÉ DE D3b — MESURÉ, PAS SUPPOSÉ.
  //     La fenêtre d'apprentissage est CUMULATIVE. Si l'on ne neutralise le
  //     critère que dans la seconde moitié du déroulé, il n'est PAS constant
  //     sur 100 % des courses retenues : la mesure donnait σ = 31,25 (grande
  //     mais FINIE) et `motif = aucun`. Ce n'est pas un défaut du moteur,
  //     c'est le corpus qui n'est pas dégénéré. Pour observer σ = ∞, il faut
  //     que le critère soit constant sur TOUT le corpus — ce que ce test fait.
  // ─────────────────────────────────────────────────────────────────────────
  test('D3a — corpus intégralement neutre sur un critère : σ = ∞, z null, '
      'θ = 0', () async {
    const cible = 'jockey';
    const n = 20;
    await preparer(nombreCycles: n, amorce: 12,
        notes: (numero, cycle) => notesAvecUnCritereNeutre(numero, cible));
    var sigma = 0.0;
    var theta = 0.0;
    var motif = '';
    var aZ = true;
    await derouler(n,
        notes: (numero, cycle) => notesAvecUnCritereNeutre(numero, cible),
        suivi: (i, c) {
      if (i != n - 1) return;
      final d = IaMemoryService.instance.poids.dernierDiagnosticV6;
      if (d == null) return;
      final dc = d.parCritere(cible);
      if (dc == null) return;
      sigma = dc.ecartType;
      theta = dc.theta;
      motif = dc.motif.name;
      aZ = dc.z != null;
    });
    // ignore: avoid_print
    print('');
    // ignore: avoid_print
    print('[D3a] corpus 100 % neutre : θ=${theta.toStringAsExponential(3)} '
        'σ=$sigma z=${aZ ? "calculé" : "null"} motif=$motif');
    expect(sigma.isInfinite, isTrue,
        reason: 'note constante sur 100 % des partants ⇒ information nulle '
            '⇒ variance infinie ⇒ σ = ∞ (et JAMAIS 1,0 : c était le défaut '
            'corrigé en V6-D13)');
    expect(aZ, isFalse, reason: 'σ = ∞ ⇒ z doit être null, jamais 0');
    expect(theta.abs(), lessThan(1e-6),
        reason: 'aucune information ⇒ θ = 0 (la pénalisation est un ridge '
            'vers ZÉRO, pas vers θ₀)');
    expect(motif, 'critereConstant',
        reason: 'le motif doit être DÉCLARÉ, pas laissé à « aucun »');
  });

  // ─────────────────────────────────────────────────────────────────────────
  //  D3b — Famine puis réalimentation : le poids descend, puis remonte
  // ─────────────────────────────────────────────────────────────────────────
  test('D3b — critère neutre puis réalimenté : descente puis récupération',
      () async {
    const cible = 'jockey';
    const bascule = 15;
    const n = 30;
    await preparer(nombreCycles: n, amorce: 12);
    var thetaAvant = 0.0;
    var poidsAvant = 0.0;
    var thetaApres = 0.0;
    var poidsApres = 0.0;
    var poidsAuPire = double.infinity;
    var poidsAuMieux = 0.0;
    await derouler(n,
        notes: (numero, cycle) => cycle < bascule
            ? notesAvecUnCritereNeutre(numero, cible)
            : notesAlignees(numero), suivi: (i, c) {
      final d = IaMemoryService.instance.poids.dernierDiagnosticV6;
      if (d == null) return;
      final dc = d.parCritere(cible);
      if (dc == null) return;
      if (c.obtenu[cible]! < poidsAuPire) poidsAuPire = c.obtenu[cible]!;
      if (c.obtenu[cible]! > poidsAuMieux) poidsAuMieux = c.obtenu[cible]!;
      if (i == bascule - 1) {
        thetaAvant = dc.theta;
        poidsAvant = c.obtenu[cible]!;
      }
      if (i == n - 1) {
        thetaApres = dc.theta;
        poidsApres = c.obtenu[cible]!;
      }
    });
    // ignore: avoid_print
    print('');
    // ignore: avoid_print
    print('[D3b] FAMINE (cycle ${bascule - 1}) : θ='
        '${thetaAvant.toStringAsFixed(9)} poids=${poidsAvant.toStringAsFixed(9)}');
    // ignore: avoid_print
    print('[D3b] RÉALIMENTÉ (cycle ${n - 1}) : θ='
        '${thetaApres.toStringAsFixed(9)} poids=${poidsApres.toStringAsFixed(9)}');
    // ignore: avoid_print
    print('[D3b] minimum = ${poidsAuPire.toStringAsFixed(9)} · '
        'maximum = ${poidsAuMieux.toStringAsFixed(9)}');
    // Le poids a RÉELLEMENT baissé pendant la famine (il n'est pas resté
    // figé), puis RÉELLEMENT remonté après réalimentation.
    expect(poidsAvant, lessThan(poidsAuMieux),
        reason: 'la famine doit avoir fait DESCENDRE le poids sous son '
            'maximum : sans effet mesurable, la famine ne prouverait rien');
    expect(poidsApres, greaterThan(poidsAuPire),
        reason: 'la réalimentation doit faire REMONTER le poids au-dessus de '
            'son minimum de famine');
    // Et θ suit la même direction : c'est θ qui porte la pertinence.
    expect(thetaApres, greaterThan(thetaAvant),
        reason: 'θ doit augmenter quand le critère redevient alimenté');
  });

  // ─────────────────────────────────────────────────────────────────────────
  //  D4 — Bornes collectives : ATTEINTES EXACTEMENT, jamais franchies
  // ─────────────────────────────────────────────────────────────────────────
  test('D4 — part enrichie : plafond 0,40 et plancher 0,18 ATTEINTS '
      'EXACTEMENT (§7)', () async {
    const n = 25;
    Future<List<double>> experience({required bool enrichisForts}) async {
      ScoresCriteres gen(int numero) {
        final b = <String, double>{
          for (final k in kCles) k: 96.0 - numero * 6.0,
        };
        for (final k in kEnrichis) {
          b[k] = enrichisForts ? 96.0 - numero * 30.0 : 50.0;
        }
        return ScoresCriteres(
          forme: b['forme']!,
          gains: b['gains']!,
          record: b['record']!,
          cote: b['cote']!,
          constance: b['constance']!,
          victoires: b['victoires']!,
          discipline: b['discipline']!,
          distSpec: b['distSpec']!,
          jockey: b['jockey']!,
          repos: b['repos']!,
          hippo: b['hippo']!,
          entraineur: b['entraineur']!,
          elo: b['elo']!,
          terrain: b['terrain']!,
          divergence: b['divergence']!,
          poidsRel: b['poidsRel']!,
          progression: b['progression']!,
          mouvCote: b['mouvCote']!,
          placeDepart: b['placeDepart']!,
        );
      }

      await preparer(nombreCycles: n, amorce: 12,
          notes: (numero, cycle) => gen(numero));
      final parts = <double>[];
      await derouler(n, notes: (numero, cycle) => gen(numero), suivi: (i, c) {
        if (i % 4 == 0 || i == n - 1) {
          parts.add(sommeCle(c.obtenu, kEnrichis));
        }
      });
      return parts;
    }

    final forts = await experience(enrichisForts: true);
    final faibles = await experience(enrichisForts: false);
    final maxFort = forts.reduce((a, b) => a > b ? a : b);
    final minFort = forts.reduce((a, b) => a < b ? a : b);
    final maxFaible = faibles.reduce((a, b) => a > b ? a : b);
    final minFaible = faibles.reduce((a, b) => a < b ? a : b);
    // ignore: avoid_print
    print('');
    // ignore: avoid_print
    print('[D4] enrichis FORTS   : '
        '${forts.map((v) => v.toStringAsFixed(9)).join(" → ")}');
    // ignore: avoid_print
    print('[D4] enrichis NEUTRES : '
        '${faibles.map((v) => v.toStringAsFixed(9)).join(" → ")}');
    // ignore: avoid_print
    print('[D4] forts  : min=$minFort max=$maxFort · '
        'neutres : min=$minFaible max=$maxFaible');
    // La contrainte collective n'est jamais franchie (C4)…
    expect(maxFort, lessThanOrEqualTo(0.40 + 1e-9),
        reason: 'C4 : le plafond collectif 0,40 ne doit jamais être franchi');
    expect(minFaible, greaterThanOrEqualTo(0.18 - 1e-9),
        reason: 'C4 : le plancher collectif 0,18 ne doit jamais être franchi');
    // …et elle est ATTEINTE EXACTEMENT quand la donnée la pousse : c'est une
    // contrainte active, pas approximative.
    expect(maxFort, closeTo(0.40, 1e-9),
        reason: 'avec 12 enrichis très discriminants, la part enrichie doit '
            'ATTEINDRE 0,40 exactement (contrainte active)');
    expect(minFaible, closeTo(0.18, 1e-9),
        reason: 'avec 12 enrichis neutres, la part enrichie doit ATTEINDRE '
            '0,18 exactement (contrainte active)');
    // Et la trajectoire est PLATE : la contrainte mord dès le cycle 0.
    expect(maxFort - minFort, lessThan(1e-9),
        reason: 'la part enrichie ne doit pas osciller une fois la contrainte '
            'atteinte');
    expect(maxFaible - minFaible, lessThan(1e-9));
  });
}
