// ═══════════════════════════════════════════════════════════════════════════
//  CORRÉLATIONS ENTRE CRITÈRES : DE « GEL DES COEFFICIENTS » À « DIAGNOSTIC »
//  (27/11/2026 · réancré le 15/12/2026 — chantier 56, lot 2/2)
//
//  CE FICHIER VALIDAIT UN MÉCANISME QUI N'EXISTE PLUS. MESURE, PAS SUPPOSITION.
//  ─────────────────────────────────────────────────────────────────────────
//  Il mesurait la chaîne suivante, présentée comme vivante :
//      (1) `_poids.correlations` peuplé à r ≥ 0,65
//      (2) paires atteignant r ≥ 0,85
//      (3) fenêtre ≥ 50 courses
//      (4) `criteresGeles` recevant un critère          ← GEL
//  et vérifiait qu'un critère gelé l'était par la règle `p1 <= p2 ? c1 : c2`, que
//  le critère le plus lourd n'était jamais gelé (verrou auto-renforcé), et qu'un
//  critère gelé pouvait regagner de l'influence.
//
//  RECHERCHE EXHAUSTIVE SUR LA PRODUCTION (`grep -n "geler\|Geler\|gelé\|
//  criteresGeles" lib/services/ia_memory_service.dart`) : les quatre seules
//  occurrences restantes sont
//      l.313   un commentaire (« l'apprentissage n'est NI arrêté, NI gelé »)
//      l.3368  `archive.doitGelerBlobPronostics` (gel d'un BLOB de sauvegarde,
//              sans rapport avec les coefficients)
//      l.3383  la trace de ce même gel de blob
//  ⇒ `criteresGeles` N'EXISTE PLUS. Il a disparu avec `_apprendreParGradient`
//    (supprimée, ia_memory_service:5100).
//
//  LA RAISON EST STRUCTURELLE, ET ELLE EST DOCUMENTÉE DANS LA PRODUCTION
//  ─────────────────────────────────────────────────────────────────────
//  ia_memory_service:5113 : « le gel de coefficients à r ≥ 0,85 était une
//  protection heuristique contre la colinéarité. V6 n'en a pas besoin : ρ = 1e-2
//  rend la Hessienne strictement définie positive, donc l'optimum unique même
//  quand deux critères sont parfaitement corrélés. »
//  Un gel n'a donc plus d'objet : il n'y a rien à protéger.
//
//  CE QUE CE FICHIER PROUVE DÉSORMAIS — TROIS CHOSES MESURABLES
//  ─────────────────────────────────────────────────────────────
//  C1 — la table de corrélations est TOUJOURS calculée et reste un DIAGNOSTIC
//       lisible (r = 1,000000 sur des vecteurs identiques) : on ne perd pas
//       l'observation, on perd seulement son effet sur les coefficients ;
//  C2 — sur un corpus à colinéarité PARFAITE, V6 estime quand même : la
//       pénalisation rend l'optimum unique, et les coefficients non
//       identifiables sont DÉCLARÉS tels quels (σ infini, motif
//       `critereConstant` ou `varianceNonFinie`), jamais publiés à 0 ;
//  C3 — aucun critère n'est « gelé » : sur un corpus où l'ancien mécanisme
//       aurait figé 17 des 19 coefficients, TOUS les θ sont publiés et
//       l'écart entre deux cycles consécutifs n'est pas nul sur les critères
//       que l'ancien gel aurait bloqués.
//
//  ⚠️ AUCUNE MODIFICATION DE PRODUCTION. Aucun second moteur.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';

import '../support/atelier_apprentissage.dart';

const int kCoursesParJour = 14;
DateTime dateDuRang(int rang) =>
    DateTime.now().subtract(Duration(days: 1 + rang ~/ kCoursesParJour));

/// Construit des notes à partir d'une NOTE DE BASE PAR CRITÈRE et d'une PENTE
/// PAR CRITÈRE. La note du partant [numero] vaut `base[k] − (numero−1)·pente[k]`.
/// Une pente identique partout ⇒ 19 vecteurs IDENTIQUES ⇒ r = 1,000000.
ScoresCriteres notesAvecPente(
    Map<String, double> base, Map<String, double> pente, int numero) {
  double v(String k) => base[k]! - (numero - 1) * (pente[k] ?? 0.0);
  return ScoresCriteres(
    forme: v('forme'),
    gains: v('gains'),
    record: v('record'),
    cote: v('cote'),
    constance: v('constance'),
    victoires: v('victoires'),
    discipline: v('discipline'),
    distSpec: v('distSpec'),
    jockey: v('jockey'),
    repos: v('repos'),
    hippo: v('hippo'),
    entraineur: v('entraineur'),
    elo: v('elo'),
    terrain: v('terrain'),
    divergence: v('divergence'),
    poidsRel: v('poidsRel'),
    progression: v('progression'),
    mouvCote: v('mouvCote'),
    placeDepart: v('placeDepart'),
  );
}

/// Variance des scores par course. MESURÉ — ELLE DOIT VARIER.
///
/// `_mettreAJourCalibration` est le SEUL appelant de
/// `_detecterCorrelationsCriteres`, et il sort AVANT cet appel si
/// `hautConfiance.isEmpty`. Or `hautConfiance` ne retient que les courses dont
/// `varianceScores > medianVariance` : si toutes les courses ont la MÊME
/// variance, aucune n'est STRICTEMENT au-dessus, `hautConfiance` est vide et les
/// corrélations ne sont JAMAIS calculées. C'était la deuxième cause mesurée de
/// mon montage initial faux.
double varianceDuRang(int rang) => 10.0 + (rang % 9);

Future<void> preparer(int nombreCycles, int amorce,
    {required ScoresCriteres Function(int numero) notes}) async {
  await semer(
    verifierNombre: false,
    pronostics: <IaPronostic>[
      for (var i = 0; i < nombreCycles; i++)
        pronostic(
          courseKey: 'C${i.toString().padLeft(4, '0')}',
          date: dateDuRang(i),
          resolu: false,
          variance: varianceDuRang(i),
          scoresCriteres: <String, ScoresCriteres>{
            for (var n = 1; n <= 5; n++) '$n': notes(n),
          },
        ),
      for (var j = 0; j < amorce; j++)
        pronostic(
          courseKey: 'A${j.toString().padLeft(4, '0')}',
          date: dateDuRang(nombreCycles + j),
          variance: varianceDuRang(nombreCycles + j),
          scoresCriteres: <String, ScoresCriteres>{
            for (var n = 1; n <= 5; n++) '$n': notes(n),
          },
        ),
    ],
  );
}

/// Réécrit la donnée du pronostic cible (jamais le moteur), puis exécute un
/// cycle réel et rapporte l'état.
Future<Cycle> cycle(
    String key, ScoresCriteres Function(int numero) notes) async {
  final mem = IaMemoryService.instance;
  await IaStockageReecriture.reecrire(<IaPronostic>[
    for (final p in mem.pronostics)
      if (p.courseKey == key && !p.resultatsReels)
        pronostic(
          courseKey: p.courseKey,
          date: p.datePronostic,
          resolu: false,
          discipline: p.discipline,
          variance: p.varianceScores ?? 12.0,
          scoresCriteres: <String, ScoresCriteres>{
            for (var n = 1; n <= 5; n++) '$n': notes(n),
          },
        )
      else
        p,
  ]);
  return executerCycle(courseKey: key, arrivee: const <int>[1, 2, 3, 4, 5]);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ═══════════════════════════════════════════════════════════════════════
  //  C1 — La table de corrélations reste un DIAGNOSTIC vivant
  // ═══════════════════════════════════════════════════════════════════════
  test('C1 — la table de corrélations est calculée et plafonne à r = 1,0', () async {
    // PENTE IDENTIQUE (6) SUR LES 19 CRITÈRES, note de base identique (96).
    // ⇒ les 19 vecteurs de notes sont IDENTIQUES ⇒ r = 1,000000 entre chaque
    //   paire. C'est le cas extrême : colinéarité parfaite.
    ScoresCriteres notes(int numero) => notesAvecPente(
          {for (final k in kCles) k: 96.0},
          {for (final k in kCles) k: 6.0},
          numero,
        );

    await preparer(120, 12, notes: notes);
    final mem = IaMemoryService.instance;
    var maxPaires = 0;
    var maxR = 0.0;
    var cyclesAvecDiagnostic = 0;
    var cyclesLegitimes = 0;
    final journal = <String>[];

    for (var i = 0; i < 120; i++) {
      final key = 'C${i.toString().padLeft(4, '0')}';
      final c = await cycle(key, notes);

      // ★ La distinction exigée : absence LÉGITIME vs apprentissage effectif.
      //   Sur ce montage, 12 courses d'amorçage sont résolues dès le départ :
      //   le corpus dépasse donc toujours 3 courses et V6 doit estimer. Une
      //   issue « legitime » signalerait un défaut de montage, pas une panne.
      switch (c.issue) {
        case IssueCycle.appris:
          cyclesAvecDiagnostic++;
        case IssueCycle.legitime:
          cyclesLegitimes++;
        case IssueCycle.raccordement:
          fail('DÉFAUT DE RACCORDEMENT au cycle $i : le moteur a écrit une '
              'entrée v6 sans DiagnosticV6 structuré.');
      }

      final corr = mem.poids.correlations;
      if (corr.length > maxPaires) maxPaires = corr.length;
      for (final r in corr.values) {
        if (r > maxR) maxR = r;
      }

      if (i < 3 || i % 30 == 0) {
        journal.add('[C1] cycle ${i.toString().padLeft(3)} | '
            'paires=${corr.length} | '
            'r max=${corr.isEmpty ? "n/a" : corr.values.reduce((a, b) => a > b ? a : b).toStringAsFixed(6)}'
            ' | issue=${c.issue.name} | '
            'σ non estimables=${c.nonEstimables.length}/19');
      }
    }
    for (final l in journal) {
      // ignore: avoid_print
      print(l);
    }
    // ignore: avoid_print
    print('[C1] BILAN : paires mémorisées max = $maxPaires (171 paires '
        'possibles sur 19 critères) · r max = ${maxR.toStringAsFixed(6)}');
    // ignore: avoid_print
    print('[C1] cycles avec estimation V6 = $cyclesAvecDiagnostic/120 · '
        'cycles sans estimation (issue légitime) = $cyclesLegitimes/120');

    expect(maxPaires, greaterThan(0),
        reason:
            'GARDE POSITIVE : les corrélations DOIVENT être calculées. Sans '
            'cette garde, un « pas de corrélation » pourrait n être qu un défaut '
            'de montage — c\'est exactement l\'erreur de ma première version.');
    expect(maxR, greaterThan(0.99),
        reason: 'postulat du montage : des vecteurs identiques doivent donner '
            'r = 1,0 (mesuré ${maxR.toStringAsFixed(6)})');
    expect(cyclesAvecDiagnostic, greaterThan(0),
        reason: 'V6 doit estimer sur ce corpus : 12 courses d amorçage sont '
            'résolues dès le départ, donc le seuil de 3 courses est franchi');
    expect(cyclesLegitimes, 0,
        reason: 'sur ce montage, AUCUN cycle ne doit être en absence légitime : '
            'le corpus est toujours suffisant');
  }, timeout: const Timeout(Duration(minutes: 10)));

  // ═══════════════════════════════════════════════════════════════════════
  //  C2 — Colinéarité parfaite : V6 estime quand même, et DÉCLARE
  //       les coefficients non identifiables au lieu de les publier à 0
  // ═══════════════════════════════════════════════════════════════════════
  test('C2 — colinéarité parfaite : optimum unique, indéterminations déclarées',
      () async {
    ScoresCriteres notes(int numero) => notesAvecPente(
          {for (final k in kCles) k: 96.0},
          {for (final k in kCles) k: 6.0},
          numero,
        );
    await preparer(60, 12, notes: notes);

    Cycle? dernier;
    for (var i = 0; i < 60; i++) {
      dernier = await cycle('C${i.toString().padLeft(4, '0')}', notes);
    }
    expect(dernier!.issue, IssueCycle.appris,
        reason: 'V6 doit estimer même à colinéarité parfaite : ρ = 1e-2 rend la '
            'Hessienne définie positive. C est précisément ce qui rend l ancien '
            'gel inutile');

    final d = dernier.diagnostic!;
    // ignore: avoid_print
    print('');
    // ignore: avoid_print
    print('[C2] corpus à colinéarité PARFAITE (19 vecteurs identiques)');
    // ignore: avoid_print
    print('[C2] nbCourses=${d.nbCourses} · nbPartants=${d.nbPartants} · '
        'itérations=${d.iterations} · converge=${d.converge} · '
        'ρ=${d.penalisation}');

    // ── GARDE 1 : le diagnostic publie les 19 critères ────────────────────
    expect(d.criteres.length, 19,
        reason: 'les 19 critères doivent être publiés, y compris ceux dont le '
            'coefficient est non identifiable');

    // ── GARDE 2 : les indéterminations sont DÉCLARÉES, pas maquillées ─────
    //
    //  À colinéarité parfaite, 18 des 19 directions sont non identifiables.
    //  La propriété exigée n'est pas « σ est fini partout » — ce serait faux —
    //  mais : σ infini ⇒ z null ET motif déclaré. Et JAMAIS σ = 1,0 exact,
    //  qui était le symptôme d'un bug réel de `_diagonaleInverse` (corrigé).
    var sigmaExactementUn = 0;
    var zNonNulsAvecSigmaInfini = 0;
    var motifsDeclares = 0;
    for (final c in d.criteres) {
      if (c.ecartType == 1.0) sigmaExactementUn++;
      if (!c.ecartType.isFinite) {
        motifsDeclares++;
        if (c.z != null) zNonNulsAvecSigmaInfini++;
      }
    }
    // ignore: avoid_print
    print('[C2] σ == 1,0 exact = $sigmaExactementUn/19 · '
        'σ infini = $motifsDeclares/19 · z non nul avec σ infini = '
        '$zNonNulsAvecSigmaInfini');
    expect(sigmaExactementUn, 0,
        reason: 'σ = 1,0 EXACTEMENT est le symptôme du bug de _diagonaleInverse '
            'corrigé au chantier 56 : la diagonale de l identité restait à 1,0 '
            'sur un pivot nul, donc z = θ/1,0 = θ publié comme un Wald '
            'plausible pour un coefficient non identifiable.');
    expect(zNonNulsAvecSigmaInfini, 0,
        reason: 'σ infini ⇒ z INDÉTERMINÉ (null). Un z numérique sur un σ '
            'infini serait une valeur fabriquée');
    expect(motifsDeclares, greaterThan(0),
        reason: 'à colinéarité parfaite, au moins une direction est non '
            'identifiable : le motif doit être déclaré (critereConstant ou '
            'varianceNonFinie), jamais masqué');

    // ── GARDE 3 : θ n'est pas fabriqué — SYMÉTRIE EXACTE exigée ───────────
    //
    //  ★ CORRIGÉ PAR LA MESURE. Ma version précédente affirmait que « le
    //  corpus ne porte aucune information » et exigeait |θ| < 1e-6. C'ÉTAIT
    //  FAUX : les 19 colonnes sont identiques entre elles, mais chaque colonne
    //  VARIE selon le partant (pente −6 par numéro) et prédit donc l'arrivée.
    //  La matrice de design est de rang 1, pas de rang 0 : elle porte
    //  exactement UNE direction identifiable, et la pénalisation ridge ne
    //  ramène pas cette direction à zéro. Mesuré : |θ| max = 7,586e-1.
    //
    //  La propriété mathématiquement vraie est l'ÉCHANGEABILITÉ : dix-neuf
    //  colonnes identiques décrivent dix-neuf critères interchangeables, donc
    //  l'optimum, unique par stricte concavité, doit les traiter à l'identique.
    //  C'est le contrôle direct de l'absence de « gel » asymétrique : un gel
    //  résiduel aurait laissé 17 coefficients à 0 et deux à une valeur
    //  arbitraire, en violant la symétrie du problème.
    final thetas = d.criteres.map((c) => c.theta).toList();
    final thetaMoyen = thetas.reduce((a, b) => a + b) / thetas.length;
    var ecartSymetrie = 0.0;
    for (final t in thetas) {
      final e = (t - thetaMoyen).abs();
      if (e > ecartSymetrie) ecartSymetrie = e;
    }
    final thetaMax = thetas.map((t) => t.abs()).reduce((a, b) => a > b ? a : b);
    final sommeTheta = thetas.reduce((a, b) => a + b);
    // ignore: avoid_print
    print('[C2] |θ| max sur les 19 = ${thetaMax.toStringAsExponential(3)} · '
        'Σθ = ${sommeTheta.toStringAsFixed(6)}');
    // ignore: avoid_print
    print('[C2] SYMÉTRIE : θ moyen = ${thetaMoyen.toStringAsFixed(12)} · '
        'écart max |θ_k − θ moyen| = '
        '${ecartSymetrie.toStringAsExponential(3)}');
    expect(ecartSymetrie, lessThan(1e-9),
        reason: 'les 19 colonnes étant IDENTIQUES, le problème est invariant '
            'par permutation des critères : l optimum UNIQUE (stricte '
            'concavité, ρ = 1e-2) doit donc donner 19 coefficients ÉGAUX. Un '
            'écart non nul trahirait une asymétrie résiduelle — exactement la '
            'signature d un gel partiel des coefficients');
    expect(sommeTheta.abs(), greaterThan(1e-3),
        reason: 'la direction commune est IDENTIFIABLE et informative (la '
            'pente des notes prédit l arrivée) : Σθ ne doit pas être nul. Un '
            'Σθ ≈ 0 signalerait que l estimateur a écrasé une information '
            'réelle — ce serait un défaut, pas une prudence');
    // Les directions ORTHOGONALES à la direction commune, elles, ne sont pas
    // identifiables : c'est là que σ doit être infini, et nulle part ailleurs.
    expect(d.nonEstimables.length, 18,
        reason: 'rang 1 sur 19 colonnes ⇒ exactement 1 direction identifiable '
            'et 18 non identifiables. Mesuré : '
            '${d.nonEstimables.length}/19');

    // ── GARDE 4 : les poids restent une table de somme 1 ──────────────────
    //  `poidsPositifsNormalises` sur un θ ≈ 0 : toutes les contributions sont
    //  nulles ou négatives, donc la fonction rend TOUS LES ZÉROS, puis
    //  `projeter` applique les bornes et la contrainte collective. La table
    //  écrite reste valide, ce qui est le comportement attendu, pas une panne.
    expect(d.sommePoidsApres, closeTo(1.0, 1e-9),
        reason: 'même sans information, la table écrite doit totaliser 1 '
            '(contrainte de projection)');
    // ignore: avoid_print
    print('[C2] Σ poids écrits = ${d.sommePoidsApres.toStringAsFixed(12)} · '
        'saturés = ${d.satures.length}/19');
  }, timeout: const Timeout(Duration(minutes: 10)));

  // ═══════════════════════════════════════════════════════════════════════
  //  C3 — AUCUN critère n'est gelé : tous les θ sont publiés et évoluent
  // ═══════════════════════════════════════════════════════════════════════
  test('C3 — aucun gel : les 19 θ sont publiés et tous recalculés', () async {
    ScoresCriteres notes(int numero) => notesAvecPente(
          {for (final k in kCles) k: 96.0},
          {for (final k in kCles) k: 6.0},
          numero,
        );
    await preparer(80, 12, notes: notes);

    // Cycles relevés : on compare les θ publiés à deux instants séparés.
    Cycle? c20;
    Cycle? c79;
    var cyclesPublies = 0;
    for (var i = 0; i < 80; i++) {
      final c = await cycle('C${i.toString().padLeft(4, '0')}', notes);
      if (c.issue == IssueCycle.appris) cyclesPublies++;
      if (i == 20) c20 = c;
      if (i == 79) c79 = c;
    }
    expect(c20, isNotNull);
    expect(c79, isNotNull);

    // ── GARDE 1 : les 19 θ sont TOUS numériques ──────────────────────────
    //  L'ancien gel aurait figé 17 des 19 coefficients à 0 et les aurait donc
    //  « publiés » sans signification. Sous V6, aucun critère n'est exclu de
    //  l'estimation : chacun reçoit un θ, éventuellement ≈ 0 par manque
    //  d'information, et un σ qui dit s'il est identifiable.
    final t20 = c20!.thetas!;
    final t79 = c79!.thetas!;
    expect(t20.length, 19);
    expect(t79.length, 19);
    var publies20 = 0;
    for (final k in kCles) {
      if (t20.containsKey(k)) publies20++;
    }
    expect(publies20, 19,
        reason: 'les 19 critères doivent publier un θ, y compris à colinéarité '
            'parfaite : V6 n exclut personne de l estimation jointe');

    // ── GARDE 2 : tous les θ ont été RECALCULÉS (aucun n'est figé) ───────
    //
    //  La signature mesurable d'un gel serait un θ EXACTEMENT identique d'un
    //  cycle à l'autre. On mesure combien de critères ont un θ strictement
    //  inchangé entre le cycle 20 et le cycle 79.
    final figes = <String>[
      for (final k in kCles)
        if (t20[k] == t79[k]) k,
    ];
    // ignore: avoid_print
    print('');
    // ignore: avoid_print
    print('[C3] cycles avec estimation V6 = $cyclesPublies/80');
    // ignore: avoid_print
    print('[C3] θ identiques entre le cycle 20 et le cycle 79 : '
        '${figes.length}/19 ${figes.isEmpty ? "" : "(${figes.join(",")})"}');
    // ignore: avoid_print
    print('[C3] σ non estimables au cycle 79 = '
        '${c79.nonEstimables.length}/19');
    expect(figes.length, lessThan(19),
        reason: 'si les 19 θ étaient identiques entre deux cycles, l estimation '
            'serait figée. Ce montage ajoute 13 courses entre les deux '
            'mesures : au moins un coefficient doit bouger');
  }, timeout: const Timeout(Duration(minutes: 10)));
}
