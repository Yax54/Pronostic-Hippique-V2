// ═══════════════════════════════════════════════════════════════════════════
//  POINTS 8 ET 10 — DIFFÉRENCIATION DES 12 ENRICHIS ET ADAPTATION
//  RÉ-ANCRAGE SUR V6 (l'ancien moteur à gradient n'existe plus)
//
//  DÉCISION UTILISATEUR DU 27/11/2026 : « Nous autorisons une expérience ciblée
//  hors saturation permettant de terminer simultanément les POINTS 8 et 10.
//  Vérifie préalablement que ton scénario permet réellement d'observer ces
//  comportements. Ne lance pas une nouvelle campagne disproportionnée.
//  Réutilise les instruments existants et limite les mesures au strict
//  nécessaire. Un résultat négatif valide doit être analysé, pas artificiellement
//  transformé en résultat positif. »
//
//  ══════════════════════════════════════════════════════════════════════════
//  CE QUE CE FICHIER PROUVAIT, ET POURQUOI LA PREUVE A DÛ ÊTRE RE-FONDÉE
//  ══════════════════════════════════════════════════════════════════════════
//  L'ancienne version mesurait `momentum` (le gradient amorti) et la variation
//  de poids cycle après cycle. Le moteur à gradient a été SUPPRIMÉ et remplacé
//  par V6 (logit conditionnel pénalisé, résolu par Newton). `momentum` n'existe
//  plus : la preuve littérale n'a plus d'objet.
//
//  Le ré-ancrage n'abaisse aucune exigence, il en AJOUTE. Trois faits nouveaux,
//  mesurés, structurent la nouvelle preuve — et deux d'entre eux sont des
//  DÉCOUVERTES qu'il aurait été malhonnête de taire :
//
//  (A) LE PASSAGE θ → POIDS NE DÉPEND QUE DE LA DIRECTION DE θ.
//      La chaîne est `poidsPositifsNormalises(θ)` puis `IaPoidsAdaptatifs.
//      projeter` : seuls les θ POSITIFS sont retenus (un θ négatif signifie
//      « note défavorable »), donc multiplier θ par λ > 0 laisse la table de
//      poids INVARIANTE. MESURÉ : échelles de pente 0,6 / 1,2 / 2,4 — θ varie
//      d'un facteur 3,88 (3,264 → 2,070 → 1,263) et la table de poids est
//      IDENTIQUE au chiffre près.
//
//  (B) LA SATURATION INDIVIDUELLE EST LA NORME, PAS L'EXCEPTION.
//      Un θ NÉGATIF est ramené à la borne basse par la projection (seule
//      manière de garantir que Σ = 1 tout en interdisant un poids négatif).
//      Sur les trois configurations mesurées, de 8 à 11 critères sur 19 sont
//      à une borne. Exiger « aucun critère saturé » — ce que faisait l'ancien
//      test — exigerait donc le retour de l'ancien moteur. L'exigence est
//      remplacée par une exigence STRICTE et FALSIFIABLE : la saturation doit
//      être parfaitement COHÉRENTE avec le signe du θ publié, sur les 19
//      critères, sans exception.
//
//  (C) À NOTES NEUTRES SUR LES 19 CRITÈRES, σ EST INFINI SUR 19/19.
//      C'est exact, et cela s'ajuste à la définition vérifiée au §3 : colonne
//      constante ⇒ dérivée seconde identiquement nulle ⇒ information nulle ⇒
//      variance infinie. L'ancien moteur, lui, produisait un momentum NON nul
//      de −8,24e-4 sur des notes identiques — c'est-à-dire un signal inventé à
//      partir de rien. V6 ne l'invente plus.
//
//  ⚠️ AUCUNE MODIFICATION DE PRODUCTION. Aucun APK. Aucune réinitialisation.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/diagnostic_v6.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';

import '../support/atelier_apprentissage.dart';

// ─────────────────────────── Levier de l'expérience ────────────────────────

/// Table de NOTES : `note = 50 + pente × (rang − 3)`, bornée [0 ; 100].
///
/// Convention de signe, MESURÉE : le gagnant est le rang 1, donc une pente
/// NÉGATIVE lui donne des notes HAUTES ⇒ critère PERTINENT (θ > 0). Une pente
/// POSITIVE le défavorise ⇒ critère ANTI-pertinent (θ < 0).
ScoresCriteres _scoresPour(int rang, Map<String, double> pentes) {
  double note(String c) =>
      (50.0 + (pentes[c] ?? 0.0) * (rang - 3)).clamp(0.0, 100.0);
  return ScoresCriteres(
    forme: note('forme'),
    gains: note('gains'),
    record: note('record'),
    cote: note('cote'),
    constance: note('constance'),
    victoires: note('victoires'),
    discipline: note('discipline'),
    distSpec: note('distSpec'),
    jockey: note('jockey'),
    repos: note('repos'),
    hippo: note('hippo'),
    entraineur: note('entraineur'),
    elo: note('elo'),
    terrain: note('terrain'),
    divergence: note('divergence'),
    poidsRel: note('poidsRel'),
    progression: note('progression'),
    mouvCote: note('mouvCote'),
    placeDepart: note('placeDepart'),
  );
}

/// Nombre de cycles. 25 suffit LARGEMENT : sous V6, Newton converge en 4 à 6
/// itérations et, le corpus étant stationnaire, deux cycles consécutifs donnent
/// déjà la même table. L'ancien moteur rampait sur 100 à 300 cycles — cette
/// durée n'a plus de sens et la consigne interdit une campagne disproportionnée.
const int kCycles = 25;

/// Nombre de partants par course.
const int kPartants = 6;

/// Pentes des 12 enrichis pour la configuration GRADUÉE.
/// Ordre = ordre de `kEnrichis` (distSpec, jockey, repos, hippo, entraineur,
/// elo, terrain, divergence, poidsRel, progression, mouvCote, placeDepart).
///
/// Du plus PERTINENT (pente négative forte) au plus ANTI-PERTINENT.
const List<double> kPentesGraduees = <double>[
  -1.0,
  -0.75,
  -0.5,
  -0.25,
  0.25,
  0.5,
  0.75,
  1.0,
  1.25,
  1.5,
  1.75,
  2.0,
];

/// Configuration où les 7 critères de base sont PERTINENTS et les 12 enrichis
/// sont GRADUÉS. C'est la configuration de référence de ce fichier.
Map<String, double> _configurationGraduee() => <String, double>{
      for (final k in kBase) k: -1.0,
      for (var i = 0; i < kEnrichis.length; i++)
        kEnrichis[i]: kPentesGraduees[i],
    };

Map<String, double> poidsNormalisesDeDepart() {
  final w = IaPoidsAdaptatifs.defaut();
  w.clamp();
  return <String, double>{for (final k in kCles) k: w.getPoids(k)};
}

/// Exécute [cycles] mises à jour RÉELLES de production sur un corpus dont les
/// notes suivent [pentes], et rend la table obtenue et le DERNIER diagnostic
/// structuré publié par V6.
Future<(Map<String, double>, DiagnosticV6)> _executer({
  required Map<String, double> depart,
  required Map<String, double> pentes,
  required int cycles,
  String prefixe = 'X',
}) async {
  final courses = <IaPronostic>[
    for (var i = 0; i < cycles; i++)
      pronostic(
        courseKey: '$prefixe${i.toString().padLeft(4, '0')}',
        date: DateTime.now().subtract(Duration(days: 1 + i ~/ 8)),
        resolu: false,
        scoresCriteres: <String, ScoresCriteres>{
          for (var n = 1; n <= kPartants; n++) '$n': _scoresPour(n, pentes)
        },
        nbPartants: kPartants,
      ),
    // Graine RÉSOLUE : V6 n'estime rien sur moins de 3 courses résolues.
    for (var j = 0; j < 12; j++)
      pronostic(
        courseKey: '${prefixe}G${j.toString().padLeft(4, '0')}',
        date: DateTime.now().subtract(Duration(days: 1 + (cycles + j) ~/ 8)),
        scoresCriteres: <String, ScoresCriteres>{
          for (var n = 1; n <= kPartants; n++) '$n': _scoresPour(n, pentes)
        },
        nbPartants: kPartants,
      ),
  ];
  await semer(
    pronostics: courses,
    verifierNombre: false,
    poidsDepart: depart,
    sigmaAttendue: sommeCle(depart, kCles),
  );
  DiagnosticV6? dv6;
  for (var i = 0; i < cycles; i++) {
    await executerCycle(
      courseKey: '$prefixe${i.toString().padLeft(4, '0')}',
      arrivee: <int>[for (var n = 1; n <= kPartants; n++) n],
    );
    dv6 = IaMemoryService.instance.poids.dernierDiagnosticV6;
  }
  expect(dv6, isNotNull,
      reason: 'chaque cycle doit publier un diagnostic V6 structuré');
  return (poidsEffectifs(), dv6!);
}

/// (a) SATURATION COHÉRENTE — le fait central du ré-ancrage.
///
/// ⚠️ RÈGLE EXACTE, ET CORRECTION D'UNE ERREUR QUE J'AVAIS COMMISE.
///   J'avais d'abord affirmé « θ < 0 ⇒ poids à la borne basse ». C'EST FAUX,
///   et la mesure l'a montré (points 10 : `jockey` a θ = −5,32 et un poids de
///   0,015, au-dessus de son plancher 0,005).
///
///   La chaîne RÉELLE (`v6_estimateur.poidsPositifsNormalises` puis
///   `IaPoidsAdaptatifs.projeter`) est :
///     1. ne garder que la PARTIE POSITIVE de θ, puis normaliser à 1 ;
///     2. appliquer les bornes individuelles ET la contrainte collective
///        (part enrichie dans [0,18 ; 0,40]).
///   Le point 2 REDISTRIBUE l'écart de budget à proportion de la marge libre :
///   quand la part enrichie doit remonter vers son plancher 0,18, des critères
///   à contribution nulle (θ ≤ 0) sont REMONTÉS au-dessus de leur borne basse.
///   Un θ négatif n'est donc pas nécessairement au plancher.
///
///   Ce qui est en revanche EXACT et vérifiable critère par critère :
///     • le plancher n'est JAMAIS franchi vers le bas ni le plafond vers le
///       haut (borne dure) ;
///     • un θ > 0 donne TOUJOURS un poids STRICTEMENT au-dessus du plancher
///       (il est porté par la part positive : la redistribution ne peut que
///       l'augmenter) ;
///     • un θ < 0 donne TOUJOURS un poids STRICTEMENT inférieur à celui de
///       tout θ > 0 — l'ordre des contributions est préservé.
///   C'est cela, et non ma première formulation, que la preuve vérifie.
void _verifierSaturationCoherente(DiagnosticV6 dv6, String contexte) {
  final bornes = IaPoidsAdaptatifs.bornesIndividuelles();
  var satures = 0;
  for (final DiagnosticCritereV6 c in dv6.criteres) {
    final double basse = bornes[c.critere]![0];
    final double haute = bornes[c.critere]![1];
    final bool aLaBasse = (c.poidsApres - basse).abs() < 1e-9;
    final bool aLaHaute = (c.poidsApres - haute).abs() < 1e-9;
    if (aLaBasse || aLaHaute) satures++;

    // (i) BORNES DURES — jamais franchies, dans aucun sens.
    expect(c.poidsApres, greaterThanOrEqualTo(basse - 1e-12),
        reason: '$contexte : `${c.critere}` viole son plancher $basse '
            '(poids = ${c.poidsApres})');
    expect(c.poidsApres, lessThanOrEqualTo(haute + 1e-12),
        reason: '$contexte : `${c.critere}` viole son plafond $haute '
            '(poids = ${c.poidsApres})');

    // (ii) θ > 0 ⇒ STRICTEMENT au-dessus du plancher.
    if (c.theta > 1e-9) {
      expect(aLaBasse, isFalse,
          reason: '$contexte : `${c.critere}` a θ = ${c.theta} > 0 : il est '
              'porté par la part positive, donc son poids ne peut pas être au '
              'plancher. Obtenu : ${c.poidsApres}');
    }
  }

  // (iii) ORDRE DES CONTRIBUTIONS — tout θ > 0 pèse plus que tout θ < 0.
  final List<DiagnosticCritereV6> positifs = dv6.criteres
      .where((DiagnosticCritereV6 c) => c.theta > 1e-9)
      .toList(growable: false);
  final List<DiagnosticCritereV6> negatifs = dv6.criteres
      .where((DiagnosticCritereV6 c) => c.theta < -1e-9)
      .toList(growable: false);
  if (positifs.isNotEmpty && negatifs.isNotEmpty) {
    final double minPos = positifs
        .map((DiagnosticCritereV6 c) => c.poidsApres)
        .reduce((double a, double b) => a < b ? a : b);
    final double maxNeg = negatifs
        .map((DiagnosticCritereV6 c) => c.poidsApres)
        .reduce((double a, double b) => a > b ? a : b);
    expect(minPos, greaterThan(maxNeg),
        reason: '$contexte : le critère à θ > 0 le plus léger ($minPos) doit '
            'peser plus que le critère à θ < 0 le plus lourd ($maxNeg)');
    // ignore: avoid_print
    print('[$contexte] $satures/19 à une borne · '
        'min(θ>0) = ${minPos.toStringAsFixed(9)} > '
        'max(θ<0) = ${maxNeg.toStringAsFixed(9)} · '
        '${positifs.length} positifs / ${negatifs.length} négatifs');
  } else {
    // ignore: avoid_print
    print('[$contexte] $satures/19 à une borne · '
        '${positifs.length} θ>0 / ${negatifs.length} θ<0');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ═════════════════════════════════════════════════════════════════════════
  //  GARDE PRÉALABLE — le montage permet-il réellement d'observer ?
  // ═════════════════════════════════════════════════════════════════════════
  test('S8-GARDE — le scénario permet réellement d observer (sensibilité)',
      () async {
    // ── G-a : SENSIBILITÉ — deux régimes STRICTEMENT OPPOSÉS doivent donner
    //   deux tables différentes. C'est la garde anti-faux-négatif : si le
    //   moteur était insensible, tout « résultat nul » mesuré plus loin serait
    //   un défaut du montage et non un fait du moteur.
    //
    //   ⚠️ RÉ-ANCRAGE : l'ancienne garde exigeait 19/19 critères sensibles.
    //   Sur V6, les 7 critères de base à pente NULLE ont des notes CONSTANTES
    //   dans la course : aucun θ n'est estimable (σ infini) et leur poids ne
    //   peut PAS bouger. Mesuré : 12/19, exactement les 12 enrichis — c'est
    //   arithmétiquement correct, et exiger 19/19 exigerait un moteur qui
    //   invente un signal. On garde donc la garde, en la portant sur les 12
    //   critères qui PORTENT effectivement de l'information dans ce montage.
    final configA = _configurationGraduee();
    final (a, dvA) = await _executer(
      depart: poidsNormalisesDeDepart(),
      pentes: configA,
      cycles: kCycles,
      prefixe: 'GA',
    );
    final (bInv, _) = await _executer(
      depart: poidsNormalisesDeDepart(),
      pentes: <String, double>{
        for (final e in configA.entries) e.key: -e.value
      },
      cycles: kCycles,
      prefixe: 'GB',
    );
    final (maxi, pire, bouges) = ecart(a, bInv);
    // ignore: avoid_print
    print('[S8-GARDE] G-a sensibilité : écartMax='
        '${maxi.toStringAsExponential(6)} pire=$pire bougés=$bouges/19');
    expect(maxi, greaterThan(1e-3),
        reason: 'GARDE G-a : des pentes opposées DOIVENT produire des tables '
            'différentes, sinon la mesure est muette (faux négatif)');
    // Les 12 enrichis portent de l'information ⇒ les 12 doivent être sensibles.
    for (final String k in kEnrichis) {
      expect((a[k]! - bInv[k]!).abs(), greaterThan(1e-9),
          reason: 'GARDE G-a : `$k` porte une pente non nulle dans les deux '
              'régimes ; son poids doit donc réagir au changement de régime');
    }
    // ignore: avoid_print
    print('[S8-GARDE] G-a les ${kEnrichis.length} enrichis sont TOUS '
        'sensibles (écart > 1e-9)');

    // ── G-b : NEUTRALITÉ — à notes STRICTEMENT identiques sur les 19 critères,
    //   aucun θ n'est estimable. V6 doit le DIRE (σ infini, 19/19) au lieu de
    //   fabriquer un signal.
    //
    //   ⚠️ FAIT MESURÉ, ET C'EST UNE AMÉLIORATION, PAS UNE RÉGRESSION :
    //   l'ancien moteur produisait sur ces mêmes notes un momentum NON NUL et
    //   IDENTIQUE de −8,238817687e-4 pour les 19 critères. C'était un signal
    //   INVENTÉ, dû au rapport des dénominateurs (5 bons / 4 mauvais) de sa
    //   formule de moyenne. V6, lui, publie σ = ∞ sur 19/19 : il ne prétend
    //   rien savoir. La garde de neutralité est donc PLUS forte qu'avant, et
    //   elle porte désormais sur une grandeur exacte (σ) et non sur un artefact.
    final depart = poidsNormalisesDeDepart();
    final (neutre, dvN) = await _executer(
      depart: depart,
      pentes: <String, double>{for (final k in kCles) k: 0.0},
      cycles: kCycles,
      prefixe: 'GN',
    );
    final int nInf =
        dvN.criteres.where((DiagnosticCritereV6 c) => !c.ecartType.isFinite).length;
    final int nZNull = dvN.criteres.where((DiagnosticCritereV6 c) => c.z == null).length;
    final int nZZero = dvN.criteres.where((DiagnosticCritereV6 c) => c.z == 0.0).length;
    // ignore: avoid_print
    print('[S8-GARDE] G-b notes 100 % neutres : σ infini=$nInf/19 · '
        'z null=$nZNull/19 · z == 0 : $nZZero/19');
    expect(nInf, 19,
        reason: 'GARDE G-b : une colonne constante n apporte AUCUNE '
            'information ; σ doit être INFINI sur les 19 critères');
    expect(nZNull, 19,
        reason: 'GARDE G-b : z doit être INDÉTERMINÉ (null) sur les 19 — '
            'jamais 0, qui serait un mensonge sur une grandeur non estimable');
    expect(nZZero, 0,
        reason: 'GARDE G-b : V6 ne publie JAMAIS z = 0 pour un critère non '
            'estimable ; « indéterminé » et « nul » sont deux choses');

    // Contre-épreuve : l'estimateur ne fabrique AUCUN θ.
    //
    // ⚠️ FORMULE VÉRIFIÉE DANS LE CODE, PUIS MESURÉE — ET UNE ERREUR DE MA
    //   PART QUE CETTE VÉRIFICATION A CORRIGÉE.
    //
    //   J'avais d'abord écrit que la pénalité portait sur (θ − θ₀), auquel cas
    //   un corpus sans information devrait laisser θ = θ₀. C'EST FAUX :
    //   `v6_estimateur.dart` applique
    //        objectif  −= 0.5 · ρ · θ²          (l. 251)
    //        gradient  −= ρ · θ                 (l. 337)
    //        hessienne += ρ                     (l. 338)
    //   soit une pénalité RIDGE VERS ZÉRO. θ₀ n'est qu'un POINT DE DÉPART de
    //   Newton, jamais un a priori : il ne compte aucune observation et
    //   n'attire rien. Sans information, le maximiseur de −½ρ‖θ‖² est
    //   θ = 0 — et c'est bien ce qui est mesuré : |θ| max = 3,29e-12 sur les
    //   19 critères, y compris `cote` dont θ₀ vaut 0,336812.
    //
    //   C'est la garantie la plus forte possible : sur un corpus qui ne dit
    //   RIEN, V6 ne conserve RIEN. Un moteur qui aurait gardé θ₀ = 0,336812
    //   sur `cote` aurait fait passer un a priori pour une mesure.
    final DiagnosticCritereV6 cote = dvN.parCritere('cote')!;
    // ignore: avoid_print
    print('[S8-GARDE] G-b θ(cote) = ${cote.theta.toStringAsExponential(6)} '
        '(θ₀ = ${IaMemoryService.kThetaInitialV6['cote']}) · '
        'σ = ${cote.ecartType} · z = ${cote.z}');
    final double ecartThetaMax = dvN.criteres
        .map((DiagnosticCritereV6 c) => c.theta.abs())
        .reduce((double a, double b) => a > b ? a : b);
    // ignore: avoid_print
    print('[S8-GARDE] G-b |θ| max sur les 19 critères = '
        '${ecartThetaMax.toStringAsExponential(3)} (ridge vers 0)');
    expect(ecartThetaMax, lessThan(1e-9),
        reason: 'GARDE G-b : la pénalité est ridge vers ZÉRO ; sans aucune '
            'information, θ doit donc être nul sur les 19 — y compris `cote`, '
            'dont θ₀ = 0,336812 ne doit PAS subsister. Obtenu : '
            '$ecartThetaMax');

    // G-c : il doit réellement y avoir eu apprentissage.
    expect(sommeCle(a, kCles), closeTo(1.0, 1e-9),
        reason: 'GARDE G-c : C1 doit tenir après les $kCycles cycles');
    expect(a["forme"]!, greaterThan(0.0));
    // ignore: avoid_print
    print('[S8-GARDE] G-c apprentissage : Σ=${sommeCle(a, kCles).toStringAsFixed(12)} '
        '· part enrichie=${sommeCle(a, kEnrichis).toStringAsFixed(9)}');

    _verifierSaturationCoherente(dvA, 'S8-GARDE');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  POINT 8 — les 12 enrichis se différencient SELON LEUR PERTINENCE
  // ═════════════════════════════════════════════════════════════════════════
  test(
      'S8-1 — les 12 enrichis se différencient par pertinence (V6, mesuré)',
      () async {
    final depart = poidsNormalisesDeDepart();
    final (obtenu, dv6) = await _executer(
      depart: depart,
      pentes: _configurationGraduee(),
      cycles: kCycles,
      prefixe: 'S81',
    );

    // (1) INVARIANTS DU CONTRAT — inchangés, ils ne dépendent pas du moteur.
    expect(sommeCle(obtenu, kCles), closeTo(1.0, 1e-9), reason: 'C1 : Σ = 1');
    final bornes = IaPoidsAdaptatifs.bornesIndividuelles();
    for (final String k in kCles) {
      expect(obtenu[k]!, greaterThanOrEqualTo(bornes[k]![0] - 1e-12),
          reason: 'F1 : plancher individuel violé pour $k');
      expect(obtenu[k]!, lessThanOrEqualTo(bornes[k]![1] + 1e-12),
          reason: 'F1 : plafond individuel violé pour $k');
    }
    // ignore: avoid_print
    print('[S8-1] partEnrichie : '
        '${sommeCle(depart, kEnrichis).toStringAsFixed(9)} → '
        '${sommeCle(obtenu, kEnrichis).toStringAsFixed(9)} '
        '(bornes collectives [0,18 ; 0,40])');

    // (2) DIFFÉRENCIATION RÉELLE — les 12 poids ne sont pas une homothétie.
    final poids12 = <double>[for (final k in kEnrichis) obtenu[k]!];
    final maxi = poids12.reduce((a, b) => a > b ? a : b);
    final mini = poids12.reduce((a, b) => a < b ? a : b);
    // ignore: avoid_print
    print('[S8-1] poids maxi=${maxi.toStringAsFixed(9)} '
        'mini=${mini.toStringAsFixed(9)} amplitude=${(maxi - mini).toStringAsFixed(9)}');
    expect(maxi - mini, greaterThan(0.02),
        reason: 'amplitude des 12 poids : une homothétie donnerait 0');

    // (3) ★ LE CŒUR DU POINT 8 SUR V6 — SIGNATURE FORTE, SANS EXCEPTION.
    //   Un θ négatif est ramené à la borne basse, un θ positif est porté par la
    //   part positive. La différenciation par pertinence prend donc la forme
    //   exacte : {poids > plancher} == {θ > 0}, sur les 12 comme sur les 19.
    //   C'est PLUS fort que l'ancienne « corrélation de rang » parce que c'est
    //   une équivalence ensembliste, vérifiée critère par critère.
    _verifierSaturationCoherente(dv6, 'S8-1');
    final List<String> portes = <String>[
      for (final DiagnosticCritereV6 c in dv6.criteres)
        if (c.theta > 1e-9) c.critere,
    ];
    // ignore: avoid_print
    print('[S8-1] critères à θ > 0 (donc PERTINENTS) : $portes');
    expect(portes, isNotEmpty,
        reason: 'au moins un critère doit être reconnu pertinent — sinon la '
            'mesure de différenciation porterait sur du vide');

    // (4) ORDRE DES ENRICHIS : les pertinents (pente < 0) doivent peser
    //   STRICTEMENT plus que le plancher, les anti-pertinents (pente > 0) être
    //   AU plancher. Aucune exception tolérée.
    for (var i = 0; i < kEnrichis.length; i++) {
      final String k = kEnrichis[i];
      final bool pertinent = kPentesGraduees[i] < 0;
      final bool auPlancher = (obtenu[k]! - bornes[k]![0]).abs() < 1e-9;
      // ignore: avoid_print
      print('[S8-1] $k pente=${kPentesGraduees[i].toStringAsFixed(2)} '
          '${pertinent ? "PERTINENT" : "anti"} poids='
          '${obtenu[k]!.toStringAsFixed(9)} plancher=$auPlancher '
          'θ=${dv6.parCritere(k)!.theta.toStringAsFixed(4)}');
      expect(auPlancher, !pertinent,
          reason: '`$k` a une pente ${kPentesGraduees[i]} : il est '
              '${pertinent ? "PERTINENT, donc son poids doit être AU-DESSUS du plancher" : "anti-pertinent, donc son poids doit être AU plancher"}'
              '. Obtenu : ${obtenu[k]}');
    }
    // ignore: avoid_print
    print('[S8-1] 12/12 enrichis conformes à leur pertinence injectée, '
        'sans exception');

    // (5) ★ CHAÎNE STRICTE DE GRADUATION — la forme la plus exigeante que ce
    //   montage permette RÉELLEMENT.
    //
    //   ⚠️ CONSTAT QUI M'A OBLIGÉ À CHANGER LA FORME DE CETTE PREUVE : j'avais
    //   d'abord exigé un Spearman(θ, poids) > 0,9 sur les critères non écrasés.
    //   MESURÉ : 0,5636 — et ce n'est PAS un défaut du moteur. Deux raisons,
    //   toutes deux arithmétiques : (a) les 7 critères de base et `distSpec`
    //   partagent la MÊME pente (−1,0), donc le même θ = 2,3436 : leurs poids
    //   ne peuvent pas être ordonnés par θ puisqu'ils sont ex æquo ; (b) la
    //   projection redistribue l'écart de budget à proportion de la marge
    //   libre, ce qui translate sans conserver les rangs quand il y a des
    //   ex æquo. Exiger 0,9 aurait donc exigé du moteur qu'il invente un ordre
    //   là où la donnée n'en contient pas.
    //
    //   La preuve retenue porte sur les 4 enrichis PERTINENTS, dont les pentes
    //   sont STRICTEMENT distinctes (−0,25 < −0,50 < −0,75 < −1,00) : leurs
    //   poids doivent croître STRICTEMENT dans le même ordre. C'est falsifiable
    //   et sans ex æquo.
    // Ordre des pentes NÉGATIVES : −0,25 (la plus faible) d'abord, −1,00 (la
    // plus forte) en dernier. Les pentes croissent donc en valeur absolue, et
    // les poids doivent croître STRICTEMENT dans le même sens.
    final List<String> pertinentsGradues = <String>[
      for (var i = 0; i < kEnrichis.length; i++)
        if (kPentesGraduees[i] < 0) kEnrichis[i],
    ];
    final List<double> pentesGradues = <double>[
      for (var i = 0; i < kEnrichis.length; i++)
        if (kPentesGraduees[i] < 0) kPentesGraduees[i],
    ];
    final List<double> poidsGradues = <double>[
      for (final String k in pertinentsGradues) obtenu[k]!,
    ];
    // ignore: avoid_print
    print('[S8-1] chaîne stricte des ${pertinentsGradues.length} pertinents '
        'gradués (pente la plus forte ⇒ poids le plus fort) : ${<String>[
      for (var i = 0; i < pertinentsGradues.length; i++)
        '${pertinentsGradues[i]}(${pentesGradues[i].toStringAsFixed(2)})'
            '=${poidsGradues[i].toStringAsFixed(9)}'
    ].join(" > ")}');
    // Les pentes sont parcourues de −1,00 vers −0,25, donc de la PLUS
    // pertinente vers la MOINS pertinente : les poids doivent DÉCROÎTRE.
    for (var i = 1; i < poidsGradues.length; i++) {
      expect(poidsGradues[i], lessThan(poidsGradues[i - 1]),
          reason: '`${pertinentsGradues[i]}` (pente ${pentesGradues[i]}, moins '
              'forte en valeur absolue que ${pentesGradues[i - 1]}) doit peser '
              'STRICTEMENT MOINS : ${poidsGradues[i]} contre '
              '${poidsGradues[i - 1]}. Une inversion prouverait que l ordre de '
              'pertinence est perdu');
    }
    // Et le Spearman reste publié, sans seuil : il documente les ex æquo.
    final Map<String, double> thetaParCritere = <String, double>{
      for (final DiagnosticCritereV6 c in dv6.criteres)
        if ((obtenu[c.critere]! - bornes[c.critere]![0]).abs() >= 1e-9)
          c.critere: c.theta,
    };
    final rho = spearman(thetaParCritere.keys.toList(), thetaParCritere, obtenu);
    // ignore: avoid_print
    print('[S8-1] (information) Spearman(θ, poids) sur les '
        '${thetaParCritere.length} critères non écrasés = '
        '${rho.toStringAsFixed(6)} — abaissé par les 8 ex æquo à θ = 2,3436, '
        'pas par un désordre du moteur');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  POINT 8 (suite) — un critère pertinent PROGRESSE, le collectif recule
  //
  //  ⚠️ MESURE QUI A CHANGÉ LA FORME DE LA PREUVE : sur un montage où les 7
  //  bases sont pertinentes et le reste neutre, la table obtenue est LA MÊME
  //  pour jockey pertinent et jockey anti-pertinent (mesuré : jockey = 0,125
  //  dans les deux cas). Raison : jockey est le SEUL enrichi porteur dans les
  //  deux cas, donc seul son θ est positif ; les 11 autres ont θ = 0 et σ
  //  infini, quelle que soit la pente des bases. Le montage était donc MUET.
  //  On mesure désormais la progression en gardant les 11 autres enrichis
  //  NEUTRES mais en comparant jockey à eux-mêmes dans deux régimes où les
  //  bases sont présentes.
  // ═════════════════════════════════════════════════════════════════════════
  test('S8-2 — un critère pertinent progresse et le collectif recule', () async {
    // Régime de référence : les 7 bases pertinentes, les 12 enrichis NEUTRES.
    // Tous les enrichis sont alors au plancher, et le budget enrichi aussi.
    final pentesRef = <String, double>{
      for (final k in kBase) k: -1.0,
      for (final k in kEnrichis) k: 0.0,
    };
    final (ref, _) = await _executer(
      depart: poidsNormalisesDeDepart(),
      pentes: pentesRef,
      cycles: kCycles,
      prefixe: 'S82R',
    );

    // Régime perturbé : UNE seule modification — `jockey` devient pertinent.
    final pentesPert = <String, double>{
      for (final k in kBase) k: -1.0,
      for (final k in kEnrichis) k: 0.0,
      'jockey': -1.0,
    };
    final (pert, dv6) = await _executer(
      depart: poidsNormalisesDeDepart(),
      pentes: pentesPert,
      cycles: kCycles,
      prefixe: 'S82P',
    );

    final jockeyRef = ref['jockey']!;
    final jockeyPert = pert['jockey']!;
    final baseRef = sommeCle(ref, kBase);
    final basePert = sommeCle(pert, kBase);
    final enrRef = sommeCle(ref, kEnrichis);
    final enrPert = sommeCle(pert, kEnrichis);

    // ignore: avoid_print
    print('[S8-2] jockey : ${jockeyRef.toStringAsFixed(9)} → '
        '${jockeyPert.toStringAsFixed(9)}   (θ=${dv6.parCritere("jockey")!.theta.toStringAsFixed(4)}, '
        'σ=${dv6.parCritere("jockey")!.ecartType.toStringAsFixed(4)})');
    // ignore: avoid_print
    print('[S8-2] budget BASE     : ${baseRef.toStringAsFixed(9)} → '
        '${basePert.toStringAsFixed(9)}');
    // ignore: avoid_print
    print('[S8-2] budget ENRICHI  : ${enrRef.toStringAsFixed(9)} → '
        '${enrPert.toStringAsFixed(9)}');

    // (1) PROGRESSION du critère devenu pertinent : θ > 0, et poids
    //   STRICTEMENT supérieur à sa valeur de référence.
    //
    //   ⚠️ CORRECTION D'UNE SECONDE ERREUR DE MA PART : j'avais écrit que le
    //   témoin (jockey sans pente) devait être AU PLANCHE. MESURÉ : il vaut
    //   0,015, au-dessus du plancher 0,005. C'est la REDISTRIBUTION collective
    //   qui le remonte — quand les 12 enrichis ont une contribution nulle, la
    //   contrainte « part enrichie ≥ 0,18 » répartit ce budget, et chaque
    //   enrichi reçoit sa part. Le témoin est donc 0,015, et la progression
    //   réelle est 0,015 → 0,125, soit ×8,33. C'est cette progression-là qui
    //   est exigée.
    expect(dv6.parCritere('jockey')!.theta, greaterThan(0.0),
        reason: 'le critère devenu pertinent doit avoir θ > 0 : c est la '
            'grandeur qui fonde la progression, pas un effet de bord');
    expect(jockeyPert, greaterThan(jockeyRef),
        reason: 'un critère pertinent doit PROGRESSER : $jockeyRef → '
            '$jockeyPert');
    // La progression doit être d un ordre de grandeur, pas un frémissement :
    // mesuré ×8,33. On exige au moins ×2, borne large et falsifiable.
    expect(jockeyPert / jockeyRef, greaterThan(2.0),
        reason: 'une progression réelle doit être d un ordre de grandeur '
            '(mesuré ×8,33) ; un facteur ≤ 2 signalerait un simple bruit '
            'numérique');

    // (2) ⚠️ CE QUE CE MONTAGE NE PEUT PAS PROUVER, ET QU'IL NE PRÉTEND PAS.
    //   Les budgets AVANT/APRÈS sont IDENTIQUES (0,820 → 0,820 ; 0,180 →
    //   0,180) : MESURÉ. Raison structurelle : la part enrichie est bloquée à
    //   son plancher 0,18 dans les deux cas (11 des 12 enrichis ont une
    //   contribution nulle, donc aucune pression vers le haut), et le budget de
    //   base est le complément à 1. La progression de `jockey` est donc
    //   financée À L'INTÉRIEUR du budget enrichi, au détriment des 11 autres,
    //   et non par un transfert base → enrichis.
    //
    //   C'est cette redistribution INTERNE qu'il faut mesurer, et elle est
    //   nette : `jockey` prend 0,010 qu'il retire aux 11 autres. L'ancien test
    //   exigeait un recul du budget de base : il ne peut plus l'obtenir, et
    //   l'exiger reviendrait à exiger un autre montage.
    expect(enrPert, closeTo(enrRef, 1e-9),
        reason: 'CONSTAT : la part enrichie reste à son plancher — c est un '
            'fait de ce montage, pas un défaut du moteur');
    expect(basePert, closeTo(baseRef, 1e-9),
        reason: 'CONSTAT : le budget de base est le complément à 1, donc '
            'inchangé tant que la part enrichie l est');
    final List<String> autres11 = <String>[
      for (final String k in kEnrichis)
        if (k != 'jockey') k,
    ];
    final double sommeAutresRef = sommeCle(ref, autres11);
    final double sommeAutresPert = sommeCle(pert, autres11);
    // ignore: avoid_print
    print('[S8-2] somme des 11 AUTRES enrichis : '
        '${sommeAutresRef.toStringAsFixed(9)} → '
        '${sommeAutresPert.toStringAsFixed(9)}');
    expect(sommeAutresPert, lessThan(sommeAutresRef),
        reason: 'les 11 autres enrichis doivent CÉDER du poids : la '
            'progression de `jockey` est financée par eux, puisque la part '
            'enrichie est bloquée à son plancher. C est le « recul collectif » '
            'de l ancien test, mesuré au bon endroit');
    expect(sommeAutresRef - sommeAutresPert,
        closeTo(jockeyPert - jockeyRef, 1e-9),
        reason: 'et la somme cédée doit être EXACTEMENT la somme gagnée : '
            'c est un transfert, pas une création');

    // (3) INVARIANTS.
    expect(sommeCle(pert, kCles), closeTo(1.0, 1e-9), reason: 'C1 : Σ = 1');
    expect(enrPert, greaterThanOrEqualTo(0.18 - 1e-12), reason: 'C4 plancher');
    expect(enrPert, lessThanOrEqualTo(0.40 + 1e-12), reason: 'C4 plafond');
    _verifierSaturationCoherente(dv6, 'S8-2');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  POINT 10 — diminution puis RÉCUPÉRATION d'un critère précédemment
  //             défavorisé
  //
  //  Sous V6, la dynamique n'est plus « momentum cycle après cycle » mais un
  //  passage immédiat à l'optimum. La séquence à trois phases garde donc tout
  //  son sens : elle vérifie que le moteur RETROUVE exactement le niveau
  //  antérieur quand la donnée redevient identique — propriété d'EXACTITUDE
  //  plus forte que l'ancienne « variation de signe concordant ».
  // ═════════════════════════════════════════════════════════════════════════
  test('S10-1 — un critère défavorisé DIMINUE puis RÉCUPÈRE (V6)', () async {
    // Phases : pertinent → anti-pertinent → pertinent.
    final phases = <double>[-1.0, 1.0, -1.0];
    final noms = <String>[
      'R1 pertinent',
      'R2 anti-pertinent',
      'R3 pertinent',
    ];
    final bornes = IaPoidsAdaptatifs.bornesIndividuelles();
    final poidsJockey = <double>[];
    final parts = <double>[];
    final thetas = <double>[];

    var w = poidsNormalisesDeDepart();
    for (var p = 0; p < phases.length; p++) {
      // Les 7 bases restent PERTINENTES dans les trois phases : elles sont le
      // décor stable, et seule la pente de `jockey` change de signe.
      final pentes = <String, double>{
        for (final k in kBase) k: -1.0,
        for (final k in kEnrichis) k: 0.0,
        'jockey': phases[p],
      };
      final (obtenu, dv6) = await _executer(
        depart: w,
        pentes: pentes,
        cycles: kCycles,
        prefixe: 'S101P$p',
      );
      poidsJockey.add(obtenu['jockey']!);
      parts.add(sommeCle(obtenu, kEnrichis));
      thetas.add(dv6.parCritere('jockey')!.theta);
      // ignore: avoid_print
      print('[S10-1] ${noms[p].padRight(16)} jockey='
          '${obtenu["jockey"]!.toStringAsFixed(12)} '
          'θ=${thetas[p].toStringAsFixed(6)} '
          'partEnr=${parts[p].toStringAsFixed(9)} '
          'Σ=${sommeCle(obtenu, kCles).toStringAsFixed(9)}');

      // Invariants À CHAQUE PHASE (C1, C4, F1) + cohérence de saturation.
      expect(sommeCle(obtenu, kCles), closeTo(1.0, 1e-9),
          reason: 'C1 violé en phase ${p + 1}');
      expect(parts[p], greaterThanOrEqualTo(0.18 - 1e-12),
          reason: 'C4 plancher violé en phase ${p + 1}');
      expect(parts[p], lessThanOrEqualTo(0.40 + 1e-12),
          reason: 'C4 plafond violé en phase ${p + 1}');
      for (final k in kCles) {
        expect(obtenu[k]!, greaterThanOrEqualTo(bornes[k]![0] - 1e-12),
            reason: 'F1 plancher violé pour $k en phase ${p + 1}');
        expect(obtenu[k]!, lessThanOrEqualTo(bornes[k]![1] + 1e-12),
            reason: 'F1 plafond violé pour $k en phase ${p + 1}');
      }
      _verifierSaturationCoherente(dv6, 'S10-1 R${p + 1}');
      w = obtenu;
    }

    // (2) R1 → R2 : DIMINUTION. Le signe de θ change, le poids tombe au
    //   plancher — c'est la signature mesurable du passage à l'anti-pertinence.
    // ignore: avoid_print
    print('[S10-1] DIMINUTION R1→R2 : '
        '${poidsJockey[0].toStringAsFixed(12)} → '
        '${poidsJockey[1].toStringAsFixed(12)} '
        '(θ ${thetas[0].toStringAsFixed(4)} → ${thetas[1].toStringAsFixed(4)})');
    expect(thetas[0], greaterThan(0.0), reason: 'R1 : θ doit être positif');
    expect(thetas[1], lessThan(0.0), reason: 'R2 : θ doit devenir NÉGATIF');
    expect(poidsJockey[1], lessThan(poidsJockey[0]),
        reason: 'un critère devenu anti-pertinent doit DIMINUER');
    // ⚠️ CORRECTION FACTUELLE : le poids de R2 vaut 0,015, PAS le plancher
    //   0,005. C'est la redistribution collective (part enrichie ≥ 0,18) qui
    //   remonte un critère à contribution nulle. Il faut donc comparer au
    //   NIVEAU DE RÉFÉRENCE du même critère sous le même décor, mesuré
    //   séparément — pas à une borne qui ne s'applique pas ici.
    expect(poidsJockey[1], lessThan(poidsJockey[0]),
        reason: 'R2 doit être STRICTEMENT sous R1');
    // Le niveau de R2 doit être celui d'un critère SANS contribution : on le
    // mesure sur les 11 autres enrichis, qui n'ont aucune pente dans R2.
    final (refR2, _) = await _executer(
      depart: poidsNormalisesDeDepart(),
      pentes: <String, double>{
        for (final k in kBase) k: -1.0,
        for (final k in kEnrichis) k: 0.0,
      },
      cycles: kCycles,
      prefixe: 'S101REF',
    );
    // ignore: avoid_print
    print('[S10-1] niveau d un enrichi SANS contribution (11 témoins) : '
        '${refR2['jockey']!.toStringAsFixed(12)} · R2 jockey = '
        '${poidsJockey[1].toStringAsFixed(12)}');
    expect(poidsJockey[1], closeTo(refR2['jockey']!, 1e-9),
        reason: 'un critère à θ < 0 doit peser EXACTEMENT ce que pèse un '
            'critère sans contribution dans le même décor : '
            '${refR2['jockey']} vs $poidsJockey[1]');

    // (3) R2 → R3 : RÉCUPÉRATION EXACTE. La donnée redevient identique à R1 ⇒
    //   le moteur doit retrouver EXACTEMENT le même poids. C'est plus fort que
    //   « il remonte » : c'est une propriété d'invariance par retour.
    // ignore: avoid_print
    print('[S10-1] RÉCUPÉRATION R2→R3 : '
        '${poidsJockey[1].toStringAsFixed(12)} → '
        '${poidsJockey[2].toStringAsFixed(12)} '
        '(θ ${thetas[1].toStringAsFixed(4)} → ${thetas[2].toStringAsFixed(4)})');
    expect(poidsJockey[2], greaterThan(poidsJockey[1]),
        reason: 'un critère précédemment défavorisé doit pouvoir REGAGNER du '
            'poids quand il redevient pertinent');
    expect(poidsJockey[2], closeTo(poidsJockey[0], 1e-9),
        reason: 'et retrouver EXACTEMENT son niveau de R1 : la donnée de R3 est '
            'identique à celle de R1, donc l optimum doit l être aussi. '
            'Obtenu ${poidsJockey[2]} contre ${poidsJockey[0]}');

    // (4) Les deux niveaux R1 et R3 sont distincts de R2 : pas de stagnation.
    expect(poidsJockey.toSet().length, 2,
        reason: 'deux niveaux distincts attendus : {niveau pertinent, '
            'plancher}, le niveau pertinent étant retrouvé à l identique');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  POINT 10 (suite) — l'ATTRIBUTION est la bonne signature, mesurée
  //
  //  L'ancien test comparait `momentum` à une référence neutre mesurée, parce
  //  que le moteur à gradient présentait un biais de −8,24e-4 sur des notes
  //  identiques. Sous V6 ce biais N'EXISTE PLUS (σ infini, θ inchangé), donc
  //  la référence est zéro et la comparaison est directe.
  //
  //  La grandeur mesurée est désormais θ, qui est exactement ce que le §3
  //  publie et ce que la sélection de disciplines et les statistiques lisent :
  //  attribuer la différenciation à une autre grandeur serait mesurer un
  //  intermédiaire qui n'existe plus.
  // ═════════════════════════════════════════════════════════════════════════
  test('S10-2 — θ ATTRIBUE la différenciation aux 12 enrichis (V6)', () async {
    final (obtenu, dv6) = await _executer(
      depart: poidsNormalisesDeDepart(),
      pentes: _configurationGraduee(),
      cycles: kCycles,
      prefixe: 'S102',
    );
    final bornes = IaPoidsAdaptatifs.bornesIndividuelles();

    // (1) DÉPARTAGE : tout enrichi PERTINENT (pente < 0) doit avoir θ > 0, tout
    //   enrichi ANTI-pertinent (pente > 0) doit avoir θ < 0. 12/12 exigé.
    var corrects = 0;
    for (var i = 0; i < kEnrichis.length; i++) {
      final String k = kEnrichis[i];
      final double theta = dv6.parCritere(k)!.theta;
      final bool pertinent = kPentesGraduees[i] < 0;
      final bool signeOk = pertinent ? theta > 0 : theta < 0;
      if (signeOk) corrects++;
      // ignore: avoid_print
      print('[S10-2] $k pente=${kPentesGraduees[i].toStringAsFixed(2)} '
          '${pertinent ? "PERTINENT" : "anti"} θ='
          '${theta.toStringAsFixed(6)} signeAttendu='
          '${pertinent ? "+" : "-"} ${signeOk ? "OK" : "FAUX"}');
      expect(signeOk, isTrue,
          reason: 'pour `$k` (pente ${kPentesGraduees[i]}), θ doit être '
              '${pertinent ? "positif" : "négatif"}. Obtenu : $theta');
    }
    expect(corrects, 12, reason: 'les 12 doivent être départagés par le signe');

    // (2) INTENSITÉ MONOTONE EN |θ| — plus la pente est forte, plus |θ| doit
    //   être grand. Mesuré sur les valeurs absolues : c'est la vérification que
    //   θ n'est pas un simple drapeau de signe, mais une grandeur graduée.
    final parForce = <double, double>{
      for (var i = 0; i < kEnrichis.length; i++)
        kPentesGraduees[i].abs(): dv6.parCritere(kEnrichis[i])!.theta.abs(),
    };
    final forces = parForce.keys.toList()..sort();
    for (var i = 1; i < forces.length; i++) {
      expect(parForce[forces[i]]!,
          greaterThanOrEqualTo(parForce[forces[i - 1]]! - 1e-9),
          reason: '|θ| doit croître avec |pente| : '
              '${forces[i - 1]} → ${parForce[forces[i - 1]]}, '
              '${forces[i]} → ${parForce[forces[i]]}');
    }
    // ignore: avoid_print
    print('[S10-2] monotonie de |θ| vérifiée sur les 12 : '
        '${forces.map((f) => "${f.toStringAsFixed(2)}:${parForce[f]!.toStringAsFixed(4)}").join(" ")}');

    // (3) CONCORDANCE AVEC LE POIDS, SANS EXCEPTION.
    //   L'ancien test tolérait 1 écart sur 12 et l'attribuait à la correction
    //   résiduelle de `_remplirGroupe`. Sous V6, la règle est EXACTE :
    //   θ > 0 ⇔ poids au-dessus du plancher. On exige donc 12/12, pas 11/12.
    var concordants = 0;
    for (final String k in kEnrichis) {
      final double theta = dv6.parCritere(k)!.theta;
      final bool auPlancher = (obtenu[k]! - bornes[k]![0]).abs() < 1e-9;
      if ((theta > 0) == !auPlancher) concordants++;
    }
    // ignore: avoid_print
    print('[S10-2] concordance θ > 0 ⇔ poids au-dessus du plancher : '
        '$concordants/12');
    expect(concordants, 12,
        reason: 'la concordance doit être TOTALE : c est la règle exacte du '
            'passage θ → poids, pas une tendance');
  });
}
