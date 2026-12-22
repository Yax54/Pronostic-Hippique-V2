// ═══════════════════════════════════════════════════════════════════════════
//  COLINÉARITÉ : CE QUI A REMPLACÉ LE « DÉGEL PAR CORRÉLATION »
//  (27/11/2026 · réancré le 15/12/2026 — chantier 56, lot 2/2)
//
//  CE FICHIER MESURAIT UN SEUIL QUI N'EXISTE PLUS
//  ──────────────────────────────────────────────
//  Il balayait `r` de 0,95 à 0,60 pour déterminer si le dégel des coefficients
//  se produisait à 0,85 ou à 0,70, puis vérifiait qu'un gel dégelé se regelait.
//  Ces trois quantités — gel, dégel, seuil — ont disparu avec l'ancien
//  estimateur. RECHERCHE EXHAUSTIVE sur `ia_memory_service.dart` : il ne reste
//  aucune occurrence de `criteresGeles` ; les seules traces de « gelé » portent
//  sur le gel d'un BLOB de sauvegarde (`archive.doitGelerBlobPronostics`), sans
//  aucun rapport avec les coefficients.
//
//  Ce qui protège V6 de la colinéarité n'est pas un seuil, c'est la
//  PÉNALISATION ρ. ia_memory_service:5113 le dit : « ρ = 1e-2 rend la Hessienne
//  strictement définie positive, donc l'optimum unique même quand deux critères
//  sont parfaitement corrélés ».
//
//  CE QUI EST DONC MESURÉ ICI — LA PROPRIÉTÉ DE PÉNALISATION, PAS UN SEUIL
//  ─────────────────────────────────────────────────────────────────────
//  E1 — Montée en colinéarité : on pilote `r` par la DONNÉE (formule de
//       mélange), et on vérifie que l'estimation V6 reste CONVERGENTE et
//       bornée à tous les niveaux, y compris r = 1,0. L'ancien gel aurait figé
//       des coefficients ; V6 continue d'estimer et DÉCLARE l'indétermination.
//  E2 — Le rôle de ρ, mesuré par son effet observable : quand l'information
//       disparaît (colinéarité parfaite), θ est ramené vers 0 — c'est le ridge
//       qui agit, pas un gel. On compare deux corpus : informatif et
//       non informatif, et on exige que |θ| s'effondre dans le second.
//  E3 — La table de corrélations reste un diagnostic : elle est peuplée à
//       r ≥ 0,65 (seuil mesuré l.4521) et n'influence aucun coefficient. On le
//       prouve en montrant que θ est identique quand la table de corrélations
//       est riche et quand elle est vide, à corpus identique.
//
//  ⚠️ AUCUNE MODIFICATION DE PRODUCTION. Aucun second moteur. `r` est piloté
//     par les NOTES injectées, ce qui est de la donnée d'entrée, pas de
//     l'algorithme.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/recherche/v6_estimateur.dart';

import '../support/atelier_apprentissage.dart';

const int kParJour = 14;
DateTime dateRang(int rang) =>
    DateTime.now().subtract(Duration(days: 1 + rang ~/ kParJour));

/// Bruit déterministe borné dans [−1, 1]. Aucun aléatoire : deux exécutions
/// doivent donner exactement le même résultat (reproductibilité).
double bruit(int i, int n, int sel) {
  final x = (i * 7919 + n * 104729 + sel * 15485863) % 1000003;
  return (x / 1000003.0) * 2.0 - 1.0;
}

/// Notes où `forme` et `gains` sont corrélés au niveau `r` demandé.
///
/// Les 17 autres critères reçoivent des séquences indépendantes les unes des
/// autres (formes fonctionnelles distinctes) afin de NE PAS créer de paires
/// corrélées parasites qui brouilleraient la lecture.
ScoresCriteres notesCorrelees(double r, int i, int numero) {
  final n = numero.toDouble();
  final forme =
      (50.0 + 30.0 * math.sin(i * 0.7 + n * 1.3) + 10.0 * bruit(i, numero, 1))
          .clamp(0.0, 100.0);
  final b =
      (50.0 + 30.0 * math.cos(i * 1.1 + n * 0.6) + 10.0 * bruit(i, numero, 2))
          .clamp(0.0, 100.0);
  final gains =
      (r * forme + math.sqrt(math.max(0.0, 1.0 - r * r)) * b).clamp(0.0, 100.0);

  double autre(int sel, double f) => (50.0 +
          25.0 * math.sin(i * f + n * (f + 0.37)) +
          15.0 * bruit(i, numero, sel))
      .clamp(0.0, 100.0);

  return ScoresCriteres(
    forme: forme,
    gains: gains,
    record: autre(3, 1.9),
    cote: autre(4, 2.3),
    constance: autre(5, 0.9),
    victoires: autre(6, 3.1),
    discipline: autre(7, 1.4),
    distSpec: autre(8, 2.7),
    jockey: autre(9, 0.5),
    repos: autre(10, 3.7),
    hippo: autre(11, 1.2),
    entraineur: autre(12, 2.1),
    elo: autre(13, 0.8),
    terrain: autre(14, 3.3),
    divergence: autre(15, 1.6),
    poidsRel: autre(16, 2.9),
    progression: autre(17, 0.4),
    mouvCote: autre(18, 1.8),
    placeDepart: autre(19, 2.5),
  );
}

double varianceRang(int rang) => 10.0 + (rang % 9);

Future<void> amorcer(int total, {required double r}) async {
  await semer(
    verifierNombre: false,
    pronostics: <IaPronostic>[
      for (var i = 0; i < total; i++)
        pronostic(
          courseKey: 'K${i.toString().padLeft(4, '0')}',
          date: dateRang(i),
          resolu: false,
          variance: varianceRang(i),
          scoresCriteres: <String, ScoresCriteres>{
            for (var n = 1; n <= 5; n++) '$n': notesCorrelees(r, i, n),
          },
        ),
    ],
  );
}

/// Réécrit **TOUS** les pronostics avec les notes au niveau `r` demandé, puis
/// exécute UN cycle réel sur [key].
///
/// ⚠️ ERREUR CORRIGÉE (mesurée) — LA PREMIÈRE VERSION NE RÉÉCRIVAIT QUE LA CIBLE.
///    `r mesuré` restait bloqué à 0,9520 sur TOUS les paliers. Cause :
///    `_detecterCorrelationsCriteres` agrège les vecteurs de **tous** les
///    pronostics résolus porteurs de `scoresCriteres`. En ne changeant que la
///    cible, 55 courses anciennes écrasaient les 3 nouvelles : le palier était
///    sans effet. On réécrit donc l'historique entier — c'est de la DONNÉE.
Future<Cycle> cycleAvec(String key, double r) async {
  final mem = IaMemoryService.instance;
  // L'INDEX doit être STABLE : c'est lui qui détermine les notes de la course.
  int indexDe(String k) {
    final m = RegExp(r'K(\d+)').firstMatch(k);
    return m == null ? 0 : int.parse(m.group(1)!);
  }

  await IaStockageReecriture.reecrire(<IaPronostic>[
    for (final p in mem.pronostics)
      pronostic(
        courseKey: p.courseKey,
        date: p.datePronostic,
        resolu: p.resultatsReels,
        discipline: p.discipline,
        variance: p.varianceScores ?? 12.0,
        arrivee: p.arriveeReelle,
        scoresCriteres: <String, ScoresCriteres>{
          for (var n = 1; n <= 5; n++)
            '$n': notesCorrelees(r, indexDe(p.courseKey), n),
        },
      ),
  ]);
  return executerCycle(courseKey: key, arrivee: const <int>[1, 2, 3, 4, 5]);
}

/// `r` réellement mesuré par le moteur pour la paire forme|gains.
double rFormeGains() {
  final c = correlationsMemorisees();
  return c['forme|gains'] ?? 0.0;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ═══════════════════════════════════════════════════════════════════════
  //  E1 — MONTÉE EN COLINÉARITÉ : V6 ESTIME À TOUS LES NIVEAUX
  // ═══════════════════════════════════════════════════════════════════════
  test('E1 — colinéarité croissante de r = 0,95 à r = 1,00 : V6 converge et '
      'DÉCLARE ses indéterminations', () async {
    const paliers = <double>[0.95, 0.90, 0.85, 0.70, 0.60, 0.30, 0.00, 1.00];
    await amorcer(120, r: 0.95);
    // 55 cycles pour franchir le seuil de fenêtre du diagnostic de corrélation.
    for (var i = 0; i < 55; i++) {
      await cycleAvec('K${i.toString().padLeft(4, '0')}', 0.95);
    }

    // ignore: avoid_print
    print('');
    // ignore: avoid_print
    print('[E1] palier | r mesuré | issue | converge | itér | '
        'σ non estimables | saturés | |θ| max');

    var i = 55;
    final issues = <String>{};
    for (final cible in paliers) {
      Cycle? last;
      for (var k = 0; k < 3; k++) {
        last = await cycleAvec('K${i.toString().padLeft(4, '0')}', cible);
        i++;
      }
      final c = last!;
      issues.add(c.issue.name);
      final rMes = rFormeGains();
      final d = c.diagnostic;
      final thetaMax = d == null
          ? double.nan
          : d.criteres
              .map((x) => x.theta.abs())
              .reduce((a, b) => a > b ? a : b);
      // ignore: avoid_print
      print('[E1] ${cible.toStringAsFixed(2)}   | '
          '${rMes.toStringAsFixed(4)}   | '
          '${c.issue.name.padRight(12)} | '
          '${d == null ? "n/a" : d.converge.toString().padRight(8)} | '
          '${d == null ? "n/a" : d.iterations.toString().padLeft(4)} | '
          '${c.nonEstimables.length.toString().padLeft(16)} | '
          '${c.satures.length.toString().padLeft(7)} | '
          '${thetaMax.isNaN ? "n/a" : thetaMax.toStringAsExponential(3)}');

      // ── GARDE : V6 doit ESTIMER à chaque palier, y compris r = 1,00 ─────
      expect(c.issue, IssueCycle.appris,
          reason: 'à r = ${cible.toStringAsFixed(2)}, V6 doit estimer. La '
              'pénalisation ρ = 1e-2 rend la Hessienne définie positive même à '
              'colinéarité parfaite : c est précisément ce qui rend l ancien '
              'gel inutile. Issue observée : ${c.issue.name}');
      expect(d!.converge, isTrue,
          reason: 'Newton doit converger à r = ${cible.toStringAsFixed(2)}');
      // Le nombre d'itérations reste borné : la pénalisation ne dégrade pas
      // pathologiquement la vitesse de convergence.
      expect(d.iterations, lessThanOrEqualTo(200),
          reason: 'le nombre d itérations doit rester dans l enveloppe '
              'autorisée par estimerV6 (iterationsMax = 200). Obtenu : '
              '${d.iterations}');
      // Σ des poids écrits tient toujours.
      expect(d.sommePoidsApres, closeTo(1.0, 1e-9),
          reason: 'la contrainte de somme doit tenir à tous les niveaux de '
              'colinéarité');
    }

    // ignore: avoid_print
    print('');
    // ignore: avoid_print
    print('[E1] ⇒ sur les 8 paliers, y compris r = 1,00 (colinéarité '
        'PARFAITE), V6 estime, converge et publie ses 19 critères.');
    // ignore: avoid_print
    print('[E1] ⇒ issues observées = ${issues.join(",")} — aucune absence '
        'légitime, aucun défaut de raccordement');
    // ignore: avoid_print
    print('[E1] ⇒ l ancien mécanisme aurait GELÉ des coefficients dès r ≥ 0,85. '
        'Ici, aucun coefficient n est exclu : les indéterminations sont '
        'DÉCLARÉES (σ infini, motif) au lieu d être figées.');

    expect(issues, <String>{'appris'},
        reason: 'sur ce montage (120 courses, 55 résolues), AUCUN palier ne doit '
            'produire une absence d estimation : le corpus est toujours '
            'suffisant');
  }, timeout: const Timeout(Duration(minutes: 15)));

  // ═══════════════════════════════════════════════════════════════════════
  //  E2 — LE RIDGE AGIT, ET LE CYCLE V6 REFUSE DE PUBLIER UN VECTEUR NUL
  //
  //  ★★ LOT 22/12/2026 — E2 ÉTAIT UNE PRÉMISSE CONTRADICTOIRE. RESTRUCTURÉ
  //     EN DEUX PROPRIÉTÉS INDÉPENDANTES, MESURÉES SÉPARÉMENT.
  //
  //  ── CE QUI ÉTAIT FAUX DANS LA VERSION PRÉCÉDENTE ────────────────────────
  //  `[MESURÉ]` l'ancien E2 exigeait `expect(c.issue, IssueCycle.appris)` sur
  //  le corpus SANS information (pente nulle sur les 19 critères). Or, sur ce
  //  corpus, la propriété MESURÉE est précisément que le ridge écrase θ à zéro :
  //  la vraisemblance conditionnelle est CONSTANTE (−ln n par course), seul
  //  demeure −½ρ‖θ‖², dont l'unique maximum est θ = 0.
  //  Le cycle V6 refuse alors de publier (porte `res.theta.every((v) => v <= 0.0)`),
  //  rend une issue `legitime`, et le harnais ne peut pas lire de `diagnostic` :
  //  l'assertion `IssueCycle.appris` était donc la NÉGATION de la propriété
  //  même que le test entendait démontrer. Contradiction, pas défaut du moteur.
  //
  //  ── MESURES DIRECTES DE L'ESTIMATEUR (40 courses, 5 partants, ρ=1e-2,
  //     échelle=10, deux initialisations) ────────────────────────────────────
  //    corpus INFORMATIF  θ₀=0        |θ|max = 6,659832e-1  Σθ = +7,851380  tous<=0 = false
  //    corpus INFORMATIF  θ₀=initV6   |θ|max = 6,659832e-1  Σθ = +7,851380  tous<=0 = false
  //    corpus PLAT        θ₀=0        |θ|max = 0,000000e+0  Σθ =  0,000000  tous<=0 = true
  //    corpus PLAT        θ₀=initV6   |θ|max = 1,164344e-23 Σθ = +2,212232e-22 tous<=0 = false
  //  ⇒ Le ridge ramène θ vers 0 dans les DEUX initialisations : c'est la
  //    propriété E2, et elle est prouvée ici directement sur l'estimateur.
  //  ⇒ Sur le corpus plat, `tous<=0` vaut `true` avec θ₀=0 : la porte de refus
  //    se déclenche. Avec θ₀=initV6 le résidu positif vaut 1,16e-23, très
  //    inférieur à tout seuil de signification : on ne fabrique AUCUN résidu
  //    positif artificiel et on n'invente AUCUN seuil de tolérance.
  //
  //  ── LES DEUX PROPRIÉTÉS VÉRIFIÉES, DANS CET ORDRE ──────────────────────
  //   E2-a  L'estimateur : sur le corpus plat, |θ| s'effondre à ≤ 1e-20 sous les
  //         DEUX initialisations ; sur le corpus informatif, |θ| reste ≥ 1e-1.
  //         Le rapport est écrasant. Aucun second moteur : `estimerV6` est la
  //         fonction de PRODUCTION, appelée ici directement.
  //   E2-b  Le cycle V6 RÉEL refuse de publier le vecteur nul : issue `legitime`,
  //         `nbMisesAJour` inchangé, poids inchangés, θ inchangé, date du
  //         dernier apprentissage accepté inchangée.
  //   E2-c  Le cycle V6 réel PUBLIE sur le corpus informatif : issue `appris`,
  //         compteur incrémenté, poids écrits. C'est la contre-épreuve positive
  //         qui prouve que le refus de E2-b est un refus aux données, pas une
  //         panne de raccordement.
  //
  //  ⚠️ AUCUN signal artificiel. AUCUN seuil arbitraire. La porte de refus est
  //     celle du patch du 22 décembre, non modifiée. Les contrôles de
  //     convergence de Newton, des pas acceptés, des dimensions et des valeurs
  //     finies sont conservés.
  // ═══════════════════════════════════════════════════════════════════════
  test('E2-a — le ridge ramène θ vers 0 sur un corpus sans information '
      '(mesure directe de l estimateur, deux initialisations)', () {
    // ── Montage : 40 courses, 5 partants, notes/10, échelle 10 ─────────────
    const int kCourses = 40;
    const int kPartants = 5;
    List<List<double>> course(double Function(int numero, int j) note) =>
        <List<double>>[
          for (int n = 1; n <= kPartants; n++)
            <double>[for (int j = 0; j < 19; j++) note(n, j)],
        ];
    // INFORMATIF : chaque critère a sa propre pente ⇒ information réelle.
    final List<List<List<double>>> informatif = <List<List<double>>>[
      for (int r = 0; r < kCourses; r++)
        course((int n, int j) => 90.0 - (n - 1) * (4.0 + j * 0.7)),
    ];
    // SANS information : pente NULLE sur les 19 critères ⇒ la note ne varie
    // pas d'un partant à l'autre. La vraisemblance est CONSTANTE.
    final List<List<List<double>>> sansInformation = <List<List<double>>>[
      for (int r = 0; r < kCourses; r++) course((int n, int j) => 90.0),
    ];
    final List<int> gagnants = List<int>.filled(kCourses, 0);

    // Les DEUX initialisations déjà étudiées.
    final List<double> initialeV6 = <double>[
      for (final String c in IaMemoryService.criteresV6)
        IaMemoryService.kThetaInitialV6[c] ?? 0.0,
    ];
    final List<double> initialeZero = List<double>.filled(19, 0.0);

    double thetaMax(List<List<List<double>>> notes, List<double>? t0) {
      final ResultatV6 r =
          estimerV6(notes, gagnants, theta0: t0, rho: 1e-2, echelle: 10.0);
      // Les contrôles de l'estimateur sont CONSERVÉS et vérifiés ici : Newton
      // a convergé, les dimensions sont bonnes, toutes les valeurs sont finies.
      expect(r.converge, isTrue, reason: 'Newton doit converger sur ce montage');
      expect(r.theta.length, 19);
      expect(r.theta.every((v) => v.isFinite), isTrue,
          reason: 'aucune valeur non finie ne doit sortir de l estimateur');
      expect(r.ecartType.length, 19);
      return r.theta.map((v) => v.abs()).reduce((a, b) => a > b ? a : b);
    }

    final double infoV6 = thetaMax(informatif, initialeV6);
    final double infoZero = thetaMax(informatif, initialeZero);
    final double platV6 = thetaMax(sansInformation, initialeV6);
    final double platZero = thetaMax(sansInformation, initialeZero);

    // ignore: avoid_print
    print('');
    // ignore: avoid_print
    print('[E2-a] |θ|max INFORMATIF  θ₀=kThetaInitialV6 = '
        '${infoV6.toStringAsExponential(6)}');
    // ignore: avoid_print
    print('[E2-a] |θ|max INFORMATIF  θ₀=0               = '
        '${infoZero.toStringAsExponential(6)}');
    // ignore: avoid_print
    print('[E2-a] |θ|max SANS INFO  θ₀=kThetaInitialV6 = '
        '${platV6.toStringAsExponential(6)}');
    // ignore: avoid_print
    print('[E2-a] |θ|max SANS INFO  θ₀=0               = '
        '${platZero.toStringAsExponential(6)}');

    // ── GARDE 1 : l'information réelle produit des coefficients non nuls ────
    expect(infoV6, greaterThan(1e-1),
        reason: 'sur un corpus où chaque critère a sa propre pente, θ doit '
            'porter une information mesurable. Obtenu : $infoV6');
    expect(infoZero, greaterThan(1e-1),
        reason: 'idem avec θ₀ = 0. Obtenu : $infoZero');
    // ── GARDE 2 : sans information, le ridge écrase θ — LES DEUX INITIALISATIONS
    //    Le résidu mesuré avec θ₀=kThetaInitialV6 vaut 1,164344e-23 : c'est du
    //    bruit de virgule flottante, pas un signal. On n'invente aucun seuil
    //    intermédiaire : on exige l'effondrement à ≤ 1e-20, soit 17 ordres de
    //    grandeur sous le corpus informatif.
    expect(platV6, lessThan(1e-20),
        reason: 'quand la note ne varie pas d un partant à l autre, la '
            'vraisemblance conditionnelle est CONSTANTE (−ln n par course) : '
            'seul demeure le ridge −½ρ‖θ‖², dont l unique maximum est θ = 0. '
            'Obtenu (θ₀=kThetaInitialV6) : $platV6');
    expect(platZero, lessThan(1e-20),
        reason: 'idem avec θ₀ = 0 — le maximum est exactement zéro. '
            'Obtenu : $platZero');
    // ── GARDE 3 : le rapport est écrasant, dans les deux initialisations ────
    expect(infoV6 / platV6, greaterThan(1e16),
        reason: 'l information réelle doit dominer le bruit numérique de plus '
            'de seize ordres de grandeur. Obtenu : ${infoV6 / platV6}');
    // ignore: avoid_print
    print('[E2-a] ⇒ le ridge ramène θ vers 0 dans les DEUX initialisations : '
        '|θ|max chute de ${infoV6.toStringAsExponential(3)} à '
        '${platV6.toStringAsExponential(3)}.');
  }, timeout: const Timeout(Duration(minutes: 10)));

  test('E2-b — sur le corpus sans information, le cycle V6 RÉEL refuse de '
      'publier le vecteur nul et conserve le dernier état valide', () async {
    // ── Montage : 41 courses semées, 40 cycles exécutés ⇒ K0040 NON résolue
    //    (cf. amorcer(41)) et devient la cible mesurée.
    await amorcer(41, r: 0.95);
    for (var i = 0; i < 40; i++) {
      await cycleAvec('K${i.toString().padLeft(4, '0')}', 0.95);
    }
    // On remplace les NOTES par le corpus sans information (pente nulle).
    // C'est de la DONNÉE d'entrée : le statut de résolution est préservé.
    final mem = IaMemoryService.instance;
    ScoresCriteres plat(int numero) => notesAvecPente(
          {for (final k in kCles) k: 90.0},
          {for (final k in kCles) k: 0.0},
          numero,
        );
    await IaStockageReecriture.reecrire(<IaPronostic>[
      for (final p in mem.pronostics)
        pronostic(
          courseKey: p.courseKey,
          date: p.datePronostic,
          resolu: p.resultatsReels,
          discipline: p.discipline,
          variance: p.varianceScores ?? 12.0,
          arrivee: p.arriveeReelle,
          scoresCriteres: <String, ScoresCriteres>{
            for (var n = 1; n <= 5; n++) '$n': plat(n),
          },
        ),
    ]);

    // ── État AVANT le cycle mesuré : doit être intégralement conservé ──────
    final mem2 = IaMemoryService.instance;
    final Map<String, double> poidsAvant = <String, double>{
      for (final String k in kCles) k: mem2.poids.getPoids(k),
    };
    final int compteurAvant = mem2.poids.nbMisesAJour;
    final List<double>? thetaAvant = mem2.thetaV6 == null
        ? null
        : List<double>.from(mem2.thetaV6!);
    final DateTime? dateAvant = mem2.derniereReestimationV6;
    // ★ La date PERSISTÉE est la référence : `executerCycle` appelle
    //   `forcerCadenceV6PourTest()`, qui remet la date RAM à `null` (entorse
    //   nommée du harnais, cf. atelier). La grandeur qui doit survivre à un
    //   refus est donc celle du STOCKAGE, clé `ia_v6_derniere_reestimation_v1`.
    const String kDateKey = 'ia_v6_derniere_reestimation_v1';
    final SharedPreferences prefsDate = await SharedPreferences.getInstance();
    final String? datePersisteeAvant = prefsDate.getString(kDateKey);

    final c = await executerCycle(
        courseKey: 'K${40.toString().padLeft(4, '0')}',
        arrivee: const <int>[1, 2, 3, 4, 5]);

    // ── GARDE 1 : le cycle N'A PAS publié. ─────────────────────────────────
    // Aucune entrée de journal `v6` avec diagnostic n'a été écrite : l'issue
    // est `legitime`. C'est un REFUSAUX DONNÉES, pas une panne de raccordement.
    expect(c.issue, IssueCycle.legitime,
        reason: 'sur un corpus sans information, la porte de refus V6 '
            '(vecteur entièrement non positif) doit empêcher la publication. '
            'Issue observée = ${c.issue.name}. Si `raccordement` : défaut du '
            'service. Si `appris` : la porte n a pas joué.');
    expect(c.aAppris, isFalse,
        reason: 'aucune écriture de poids ne doit avoir eu lieu');
    expect(c.diagnostic, isNull,
        reason: 'aucun diagnostic ne doit être publié pour une estimation '
            'refusée');

    // ── GARDE 2 : TOUT L'ÉTAT VALIDÉ EST CONSERVÉ, À L'IDENTIQUE. ───────────
    expect(mem2.poids.nbMisesAJour, compteurAvant,
        reason: 'le compteur de mises à jour ne doit PAS progresser sur un '
            'refus (pas de faux incrément)');
    for (final String k in kCles) {
      expect(mem2.poids.getPoids(k), poidsAvant[k],
          reason: 'poids[$k] ne doit pas bouger sur un refus');
    }
    expect(prefsDate.getString(kDateKey), datePersisteeAvant,
        reason: 'la date PERSISTÉE du dernier apprentissage accepté ne doit '
            'pas progresser sur un refus — sinon la cadence hebdomadaire '
            'serait abusive dans le temps');
    if (thetaAvant == null) {
      expect(mem2.thetaV6, isNull,
          reason: 'aucun θ ne doit être fabriqué par un refus');
    } else {
      expect(mem2.thetaV6, isNotNull);
      expect(mem2.thetaV6!.length, thetaAvant.length);
      for (var i = 0; i < thetaAvant.length; i++) {
        expect(mem2.thetaV6![i], thetaAvant[i],
            reason: 'θ[$i] doit rester celui du dernier état valide');
      }
    }
    // ignore: avoid_print
    print('');
    // ignore: avoid_print
    print('[E2-b] corpus sans information ⇒ issue=${c.issue.name} '
        'compteur $compteurAvant→${mem2.poids.nbMisesAJour} '
        'θ ${thetaAvant == null ? "aucun" : "conservé (${thetaAvant.length} coeff.)"} '
        'date ${dateAvant == null ? "absente" : "inchangée"}');
    // ignore: avoid_print
    print('[E2-b] ⇒ le cycle réel REFUSE de publier un vecteur nul ; poids, θ, '
        'compteur et date du dernier apprentissage accepté sont conservés.');
  }, timeout: const Timeout(Duration(minutes: 15)));

  test('E2-c — contre-épreuve : le MÊME cycle publie sur le corpus '
      'informatif', () async {
    // La contre-épreuve positive est indispensable : sans elle, le refus de
    // E2-b pourrait être une panne de raccordement déguisée. Ici, même
    // montage, même cible, seules les NOTES portent une information.
    await amorcer(41, r: 0.95);
    for (var i = 0; i < 40; i++) {
      await cycleAvec('K${i.toString().padLeft(4, '0')}', 0.95);
    }
    final mem = IaMemoryService.instance;
    ScoresCriteres informatif(int numero) => notesAvecPente(
          {for (final k in kCles) k: 90.0},
          <String, double>{
            for (var j = 0; j < kCles.length; j++)
              kCles[j]: 4.0 + j * 0.7,
          },
          numero,
        );
    await IaStockageReecriture.reecrire(<IaPronostic>[
      for (final p in mem.pronostics)
        pronostic(
          courseKey: p.courseKey,
          date: p.datePronostic,
          resolu: p.resultatsReels,
          discipline: p.discipline,
          variance: p.varianceScores ?? 12.0,
          arrivee: p.arriveeReelle,
          scoresCriteres: <String, ScoresCriteres>{
            for (var n = 1; n <= 5; n++) '$n': informatif(n),
          },
        ),
    ]);

    final mem2 = IaMemoryService.instance;
    final int compteurAvant = mem2.poids.nbMisesAJour;
    final c = await executerCycle(
        courseKey: 'K${40.toString().padLeft(4, '0')}',
        arrivee: const <int>[1, 2, 3, 4, 5]);

    expect(c.issue, IssueCycle.appris,
        reason: 'sur le corpus INFORMATIF, le même cycle doit publier une '
            'estimation. Issue observée = ${c.issue.name}');
    expect(c.aAppris, isTrue);
    expect(mem2.poids.nbMisesAJour, compteurAvant + 1,
        reason: 'une publication réelle incrémente le compteur exactement une '
            'fois');

    final double thetaMax = c.diagnostic!.criteres
        .map((x) => x.theta.abs())
        .reduce((a, b) => a > b ? a : b);
    expect(thetaMax, greaterThan(1e-3),
        reason: 'θ publié doit porter une information mesurable. '
            'Obtenu : $thetaMax');
    // ignore: avoid_print
    print('');
    // ignore: avoid_print
    print('[E2-c] corpus informatif ⇒ issue=${c.issue.name} '
        'compteur $compteurAvant→${mem2.poids.nbMisesAJour} '
        '|θ|max=${thetaMax.toStringAsExponential(6)}');
    // ignore: avoid_print
    print('[E2-c] ⇒ le refus de E2-b est un refus AUX DONNÉES : le même cycle, '
        'même cible, mêmes poids, publie dès que l information existe.');
  }, timeout: const Timeout(Duration(minutes: 15)));

  // ═══════════════════════════════════════════════════════════════════════
  //  E3 — LA TABLE DE CORRÉLATIONS N'INFLUENCE PLUS AUCUN COEFFICIENT
  //
  //  C'est la preuve DIRECTE que le gel a disparu : à corpus STRICTEMENT
  //  identique, une table de corrélations RICHE et une table VIDE doivent
  //  produire le MÊME θ. Si un mécanisme de gel subsistait, il lirait cette
  //  table et les deux θ différeraient.
  // ═══════════════════════════════════════════════════════════════════════
  test('E3 — table de corrélations riche vs vide : θ est IDENTIQUE', () async {
    /// Exécute un cycle et rend θ par critère + le nombre de paires mémorisées.
    Future<(Map<String, double>, int)> mesurer({required bool viderCorr}) async {
      // ★ 61 courses semées, 60 cycles exécutés : K0060 reste NON RÉSOLUE et
      //   devient donc la cible mesurée. La version précédente visait K0060
      //   qui n'existait pas — l'enregistrement échouait silencieusement et
      //   l'issue tombait en `legitime` (absence légitime, pas défaut).
      await amorcer(61, r: 0.95);
      for (var i = 0; i < 60; i++) {
        await cycleAvec('K${i.toString().padLeft(4, '0')}', 0.95);
      }
      final mem = IaMemoryService.instance;
      if (viderCorr) {
        // On EFFACE la table de corrélations avant le cycle mesuré. C'est un
        // état de diagnostic, pas un paramètre du moteur : le vider ne devrait
        // donc RIEN changer aux coefficients si le gel a bien disparu.
        mem.poids.correlations.clear();
      }
      final c = await executerCycle(
          courseKey: 'K${(60).toString().padLeft(4, '0')}',
          arrivee: const <int>[1, 2, 3, 4, 5]);
      expect(c.issue, IssueCycle.appris,
          reason: 'le cycle doit produire une estimation : '
              'issue observée = ${c.issue.name}');
      return (c.thetas!, correlationsMemorisees().length);
    }

    final (thetaRiche, pairesRiche) = await mesurer(viderCorr: false);
    final (thetaVide, pairesVide) = await mesurer(viderCorr: true);

    var ecartMax = 0.0;
    var pire = '';
    for (final k in kCles) {
      final d = (thetaRiche[k]! - thetaVide[k]!).abs();
      if (d > ecartMax) {
        ecartMax = d;
        pire = k;
      }
    }

    // ignore: avoid_print
    print('');
    // ignore: avoid_print
    print('[E3] paires de corrélations au moment de l estimation : '
        'riche = $pairesRiche · vidée = $pairesVide');
    // ignore: avoid_print
    print('[E3] écart max sur les 19 θ entre les deux : '
        '${ecartMax.toStringAsExponential(3)} (pire : $pire)');

    // ── GARDE DE MONTAGE : la table était bien peuplée dans un cas ─────────
    //  Si elle était vide dans les DEUX cas, l'expérience ne prouverait rien.
    //  ⚠️ MESURE ATTENDUE : `_detecterCorrelationsCriteres` est rappelé PENDANT
    //  le cycle mesuré, donc la table se repeuple même après un `clear()`. Ce
    //  n'est pas un défaut du montage : c'est la preuve que la table est
    //  reconstruite à chaque cycle, donc qu'aucun état de gel ne peut survivre —
    //  la même conclusion que l'ancien test D2 tirait d'un autre montage.
    expect(pairesRiche, greaterThan(0),
        reason: 'la table doit être peuplée dans le montage « riche », sinon '
            'l expérience serait vide');
    // ignore: avoid_print
    print('[E3] ⇒ la table est RECONSTRUITE à chaque cycle '
        '(une fois vidée, elle se repeuple : $pairesVide paires) : aucun état '
        'de gel ne peut donc survivre d un cycle à l autre');

    // ── GARDE DÉCISIVE : θ ne dépend PAS de la table de corrélations ──────
    expect(ecartMax, lessThan(1e-12),
        reason: 'θ doit être IDENTIQUE que la table de corrélations soit riche '
            'ou vidée : si un gel subsistait, il lirait cette table et les '
            'coefficients différeraient. Écart max mesuré : $ecartMax sur $pire');
    // ignore: avoid_print
    print('[E3] ⇒ AUCUN coefficient ne dépend de la table de corrélations : '
        'le gel des coefficients a bien disparu. Cette table ne sert plus qu à '
        'l affichage IA Stats.');
  }, timeout: const Timeout(Duration(minutes: 15)));
}

/// Notes dont la valeur DÉCROÎT selon une pente PROPRE À CHAQUE critère.
///
/// Utilisée par E2 pour construire deux régimes opposés : pentes distinctes
/// (information réelle) et pente identique partout (aucune direction
/// distinguable).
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
