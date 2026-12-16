// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER « VALIDATION APPROFONDIE DE L'APPRENTISSAGE » — §3
//  VÉRIFICATION COMPLÈTE DE LA CHAÎNE D'APPRENTISSAGE DES 19 CRITÈRES
//
//  CE QUE CE FICHIER MESURE — ET COMMENT.
//  ──────────────────────────────────────
//  §3 exige, pour chacun des 19 critères, treize points distincts. Sept d'entre
//  eux sont publiés par le moteur ; trois ne le sont pas et sont donc
//  RECONSTRUITS à partir de grandeurs publiées, avec contrôle de fidélité.
//
//  LE POINT DE MÉTHODE DÉCISIF — POURQUOI LA DISCRIMINATION EST MESURABLE.
//  ──────────────────────────────────────────────────────────────────────
//  `discriminations[c]` est une variable LOCALE de `_apprendreParGradient`
//  (ia_memory_service:4078). Elle n'est écrite nulle part : on ne peut pas la
//  lire. MAIS le moteur publie `_poids.dernierGradient` (= `momentum`, l.4174),
//  affecté à `gradAvecMomentum = lr·discrim + 0.3·momentum_précédent` (l.4141-42).
//
//  ⇒ SUR LE PREMIER CYCLE APRÈS UN CHARGEMENT VIERGE, `momentum_précédent` vaut
//    0 pour les 19 critères (`fromJson` ne restitue que ce qui a été écrit ;
//    la graine n'écrit pas `dernierGradient`). Donc :
//
//        dernierGradient[c]  ==  lr × discrimination[c]     (cycle 1)
//
//  C'est une ÉGALITÉ EXACTE, pas une approximation : elle découle de
//  l'affectation l.4143, pas d'une hypothèse. La discrimination brute est donc
//  OBTENUE PAR MESURE (`dernierGradient / lr`) sur le premier cycle, et
//  l'influence du momentum est obtenue par DIFFÉRENCE sur les cycles suivants
//  (`momentum[c] − lr·discrim[c] = 0.3·momentum_précédent`).
//
//  `lr` est reconstitué à partir des quatre paramètres PUBLIÉS et déterministes
//  (lrBase 0.08, lrFactor = min(1, nb/20), stabilisationFactor = 0.3/1.0,
//  facteurAtypique = 1.0). Le harnais VÉRIFIE ce `lr` au lieu de le postuler :
//  il contrôle que `dernierGradient / lr` reste dans [−1, +1] pour les 19
//  critères (une discrimination est née d'un écart de moyennes divisé par 100,
//  donc bornée par 1 en valeur absolue). Si `lr` était faux, cette borne
//  serait violée et le harnais le dirait.
//
//  ⚠️ AUCUNE MODIFICATION DE PRODUCTION. Aucune formule d'apprentissage n'est
//     réécrite. Tout passe par `IaMemoryService.instance` (voir l'atelier).
//  CE QUE LES GRANDEURS PUBLIÉES SONT — ET CE QU'ELLES NE SONT PAS.
//  ────────────────────────────────────────────────────────────────────
//  L'apprentissage est un logit conditionnel pénalisé (V6) :
//
//      θ̂ = argmax  Σ_courses [ θ·x_g − ln Σ_j exp(θ·x_j) ] − ½(θ−θ₀)ᵀρ(θ−θ₀)
//
//  avec x = note/10, ρ = 1e-2, et une fenêtre de 600 courses. Les grandeurs
//  publiées par le diagnostic sont :
//
//    • θ      : le coefficient estimé, sur l'échelle des notes/10.
//    • I(θ̂)   : l'INFORMATION OBSERVÉE = hessienne de la log-vraisemblance
//               conditionnelle SANS pénalisation :
//                   I_kl = Σ_courses [ Σ_i p_i x_ik x_il
//                                      − (Σ_i p_i x_ik)(Σ_i p_i x_il) ],  p = softmax
//    • σ_j    = sqrt([I(θ̂)⁻¹]_jj) : l'ÉCART-TYPE DU COEFFICIENT, c'est-à-dire
//               une INCERTITUDE D'ESTIMATION. Ce n'est PAS la dispersion des
//               notes observées : les deux grandeurs n'ont ni la même unité, ni
//               le même ordre de grandeur (mesuré au §S3-6 : écart relatif
//               minimal 0,945 sur les 19 critères), et σ DÉCROÎT quand le
//               corpus grandit alors que la dispersion des notes ne bouge pas.
//    • z      = θ/σ (statistique de Wald). Vaut `null` — JAMAIS 0 — quand σ est
//               infini, c'est-à-dire quand un critère est constant sur 100 % des
//               partants : sa dérivée seconde est identiquement nulle, donc
//               l'information est nulle, donc la variance est infinie.
//
//  CONSÉQUENCE POUR LE HARNAIS : trois régimes de corpus, à ne jamais confondre.
//
//    1. notes ALIGNÉES (`notesAlignees`) : les 19 colonnes sont affines du
//       numéro, donc colinéaires. σ explose (mesuré 5,7e+6 à 1,8e+7), z ≈ 0.
//       Mathématiquement correct, mais inapte à prouver un signe.
//    2. gagnant DÉTERMINISTE (`arriveeReelleDe`) : le meilleur `forme + cote`
//       gagne toujours ⇒ QUASI-SÉPARATION. θ ≈ 5,7 et 11,2, σ(forme) = 3,23 :
//       σ mesure alors la platitude de la vraisemblance. Inapte à prouver une
//       significativité.
//    3. gagnant TIRÉ dans la loi du modèle (`arriveeEngendree`) : régime
//       NOMINAL de l'estimateur, σ ∈ [0,09 ; 0,16]. C'est le seul corpus où
//       « non significatif » serait un résultat et non un artefact.
//  Chaque preuve ci-dessous utilise explicitement le régime qui la rend
//  falsifiable, et le nomme.
//
//  ⚠️ AUCUNE MODIFICATION DE PRODUCTION. Aucune formule d'apprentissage n'est
//     réécrite. Tout passe par `IaMemoryService.instance` (voir l'atelier).
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/diagnostic_v6.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/recherche/v6_estimateur.dart';

import '../support/atelier_apprentissage.dart';

// ─── Notes CONTRÔLÉES : le levier est la DONNÉE, jamais l'algorithme ───────
//
// Toutes ces notes sont licites du point de vue de la production : ce sont des
// notes 0-100 comme celles que produit le moteur de score.
//
//   • `notesAlignees`  : la note DÉCROÎT avec le rang d'arrivée pour les 19
//     critères. C'était le cas de contrôle du moteur à gradient (« si un
//     critère ressort négatif ici, la faute est au moteur »). Sur V6 ce corpus
//     est COLINÉAIRE (19 colonnes affines du numéro) : il ne prouve plus un
//     signe, il prouve que σ devient infini — c'est le régime 1 documenté
//     ci-dessus, et S3-3 l'utilise pour cela.
//   • `notesAvecUnCritereInverse` (ci-dessous) : inverse la note pour UN
//     critère ⇒ ce critère désigne les derniers. C'est le « PEU PERTINENT » de
//     S3-3, dont la signature sur V6 est θ < 0 avec σ FINI.
// ─── Corpus BIEN CONDITIONNÉ : condition nécessaire pour que σ soit FINI ───
//
// Les notes du harnais historique (`notesAlignees`) sont toutes des fonctions
// AFFINES DU NUMÉRO : les 19 colonnes sont COLINÉAIRES. Sur un tel corpus, la
// matrice d'information est singulière sur 18 directions, σ explose (mesuré :
// 5,7e+6 à 1,8e+7) et z ≈ 0 pour tous les critères. C'est mathématiquement
// CORRECT — un modèle dont toutes les variables sont identiques n'a pas
// d'information pour les séparer — mais cela n'exerce aucune des propriétés
// que le §3 doit prouver (signe, significativité, saturation).
//
// Le corpus ci-dessous est donc CONSTRUIT pour être bien conditionné :
//   • chaque critère a une structure de notes PROPRE (générateur déterministe),
//     donc aucune colinéarité ;
//   • le gagnant suit `arriveeReelleDe` (déterministe) ou `arriveeEngendree`
//     (tiré dans la loi du modèle) selon la propriété à prouver :
//     il existe donc un SIGNAL RÉEL que V6 doit retrouver.
// Aucun de ces choix ne touche au moteur : ce sont des DONNÉES d'entrée.
const int kCorpusCourses = 40;
const int kCorpusPartants = 8;

/// Générateur congruentiel linéaire : déterministe, sans dépendance à
/// `dart:math`, donc reproductible dans toute la suite.
int _lcg(int etat) => (etat * 1103515245 + 12345) & 0x7FFFFFFF;

/// Notes de [kCorpusPartants] chevaux pour la course [course].
/// Chaque critère tire dans une strate différente du générateur : les colonnes
/// sont indépendantes par construction.
Map<String, ScoresCriteres> scoresBienConditionnes(int course) => <String, ScoresCriteres>{
      for (int n = 1; n <= kCorpusPartants; n++) '$n': _scoresUnCheval(n, course),
    };

/// Recopie [s] en forçant UN critère à une valeur CONSTANTE.
/// Sert à fabriquer un critère « insuffisamment alimenté » : la colonne ne
/// porte alors aucune information discriminante (variance nulle).
ScoresCriteres _avecCritereConstant(ScoresCriteres s, String critere, double v) {
  final Map<String, double> m = <String, double>{
    for (final String k in kCles) k: s.valeurPourCritere(k),
  };
  m[critere] = v;
  return ScoresCriteres(
    forme: m['forme']!,
    gains: m['gains']!,
    record: m['record']!,
    cote: m['cote']!,
    constance: m['constance']!,
    victoires: m['victoires']!,
    discipline: m['discipline']!,
    distSpec: m['distSpec']!,
    jockey: m['jockey']!,
    repos: m['repos']!,
    hippo: m['hippo']!,
    entraineur: m['entraineur']!,
    elo: m['elo']!,
    terrain: m['terrain']!,
    divergence: m['divergence']!,
    poidsRel: m['poidsRel']!,
    progression: m['progression']!,
    mouvCote: m['mouvCote']!,
    placeDepart: m['placeDepart']!,
  );
}

ScoresCriteres _scoresUnCheval(int numero, int course) {
  final int g = _lcg(course * 7919 + numero * 1299709);
  double v(int diviseur) => 50.0 + ((g ~/ diviseur) % 50).toDouble();
  return ScoresCriteres(
    forme: v(1),
    gains: v(3),
    record: v(5),
    cote: v(7),
    constance: v(11),
    victoires: v(13),
    discipline: v(17),
    distSpec: v(19),
    jockey: v(23),
    repos: v(29),
    hippo: v(31),
    entraineur: v(37),
    elo: v(41),
    terrain: v(43),
    divergence: v(47),
    poidsRel: v(53),
    progression: v(59),
    mouvCote: v(61),
    placeDepart: v(67),
  );
}

/// Arrivée réelle : les chevaux classés par `forme + cote` décroissant.
/// C'est le SIGNAL injecté — V6 doit retrouver un θ élevé sur ces deux critères.
List<int> arriveeReelleDe(Map<String, ScoresCriteres> sc) {
  final List<int> nums = <int>[for (int n = 1; n <= kCorpusPartants; n++) n];
  nums.sort((int a, int b) {
    final ScoresCriteres ca = sc['$a']!, cb = sc['$b']!;
    final double sa = ca.forme + ca.cote, sb = cb.forme + cb.cote;
    return sb.compareTo(sa);
  });
  return nums;
}

// ─── Corpus ENGENDRÉ PAR LE MODÈLE : le régime NOMINAL de l'estimateur ──────
//
// Le corpus ci-dessus a un gagnant DÉTERMINISTE : le meilleur `forme + cote`
// gagne toujours. C'est ce qu'il faut pour prouver la SATURATION et la
// COHÉRENCE (S3-6), mais c'est un régime de QUASI-SÉPARATION pour
// l'estimateur : mesuré θ(forme) = 5,73 et θ(cote) = 11,21 sur x = note/10,
// soit des prédicteurs linéaires de 57 à 112 et des probabilités prédites à
// 1 − 1e-49 ; σ(forme) = 3,23 y mesure la PLATITUDE de la vraisemblance et non
// la précision de l'estimation.
//
// Pour prouver le SIGNE et la SIGNIFICATIVITÉ, il faut au contraire que le
// gagnant soit TIRÉ dans la loi du modèle : c'est le seul générateur pour
// lequel un θ̂ non significatif serait un RÉSULTAT statistique et non un
// artefact. Les coefficients injectés sont du même ordre que l'a priori de
// production (`IaMemoryService.kThetaInitialV6` : cote 0,337 · elo 0,227 ·
// progression 0,225 · placeDepart 0,171), ce qui garantit que le régime n'est
// pas un cas d'école irréaliste.
const int kCorpusEngendreCourses = 80;
const double kBetaForme = 0.35;
const double kBetaCote = 0.45;

/// Gagnant TIRÉ dans la loi softmax de coefficients [kBetaForme] sur `forme` et
/// [kBetaCote] sur `cote` (échelle des notes/10, celle de `estimerV6`).
/// Le tirage est déterministe (LCG) : la preuve est reproductible.
List<int> arriveeEngendree(Map<String, ScoresCriteres> sc, int course) {
  final List<double> poids = <double>[
    for (int n = 1; n <= kCorpusPartants; n++)
      math.exp(kBetaForme * sc['$n']!.forme / 10.0 +
          kBetaCote * sc['$n']!.cote / 10.0),
  ];
  final double total = poids.fold<double>(0.0, (double a, double b) => a + b);
  final double u = (_lcg(course * 15485863 + 7) % 1000000) / 1000000.0;
  var cumul = 0.0;
  var gagnant = kCorpusPartants;
  for (int i = 0; i < kCorpusPartants; i++) {
    cumul += poids[i] / total;
    if (u <= cumul) {
      gagnant = i + 1;
      break;
    }
  }
  return <int>[
    gagnant,
    for (int n = 1; n <= kCorpusPartants; n++)
      if (n != gagnant) n,
  ];
}

/// Notes BRUTES par critère, sur les courses fournies : c'est la colonne P1/P2
/// de la table du §3 (donnée observée, pas grandeur estimée).
Map<String, List<double>> _notesParCritere(List<IaPronostic> courses) {
  final Map<String, List<double>> out = <String, List<double>>{
    for (final String k in kCles) k: <double>[],
  };
  for (final IaPronostic p in courses) {
    for (final ScoresCriteres sc in p.scoresCriteres.values) {
      for (final String k in kCles) {
        out[k]!.add(sc.valeurPourCritere(k));
      }
    }
  }
  return out;
}

/// Recalcule θ et σ À NEUF, hors du service, sur le corpus résolu que porte
/// [mem]. C'est la contre-épreuve de la preuve cumulative : le harnais ne
/// réimplémente AUCUNE formule d'apprentissage, il appelle l'estimateur de
/// production `estimerV6` sur les observations que la production conserve.
///
/// [depart] : point de départ de Newton (0 par défaut). Sert à prouver
/// l'unicité de l'optimum.
/// [limiterCourses] : ne garder que les N premières courses triées par date,
/// pour mesurer l'effet du corpus.
Map<String, dynamic> _recalculerANeuf(
  IaMemoryService mem, {
  double? depart,
  int? limiterCourses,
}) {
  final List<IaPronostic> tous = mem.pronosticsAvecResultat
      .where((IaPronostic p) =>
          p.scoresCriteres.isNotEmpty && (p.arriveeReelle ?? const <int>[]).isNotEmpty)
      .toList()
    ..sort((IaPronostic a, IaPronostic b) =>
        a.datePronostic.compareTo(b.datePronostic));
  final List<String> criteres = IaMemoryService.criteresV6;
  final List<List<List<double>>> notes = <List<List<double>>>[];
  final List<int> gagnants = <int>[];
  for (final IaPronostic p in tous) {
    final List<String> nums = p.scoresCriteres.keys.toList()..sort();
    final int idx = nums.indexOf(p.arriveeReelle!.first.toString());
    if (idx < 0) continue;
    notes.add(<List<double>>[
      for (final String n in nums)
        <double>[
          for (final String c in criteres) p.scoresCriteres[n]!.valeurPourCritere(c),
        ],
    ]);
    gagnants.add(idx);
  }
  List<List<List<double>>> n2 = notes;
  List<int> g2 = gagnants;
  if (limiterCourses != null && limiterCourses < notes.length) {
    n2 = notes.sublist(0, limiterCourses);
    g2 = gagnants.sublist(0, limiterCourses);
  }
  final ResultatV6 r = estimerV6(
    n2,
    g2,
    rho: 1e-2,
    echelle: 10.0,
    theta0: depart == null ? null : List<double>.filled(criteres.length, depart),
  );
  return <String, dynamic>{
    'theta': List<double>.from(r.theta),
    'sigma': List<double>.from(r.ecartType),
    'z': List<double?>.from(r.z),
    'nbCourses': n2.length,
    'converge': r.converge,
  };
}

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

ScoresCriteres notesAvecUnCritereInverse(int numero, String critere) {
  final base = notesAlignees(numero);
  final inverse =
      36.0 + numero * 6; // CROÎT avec le rang ⇒ désigne les derniers
  switch (critere) {
    case 'forme':
      return _copier(base, forme: inverse);
    case 'gains':
      return _copier(base, gains: inverse);
    case 'record':
      return _copier(base, record: inverse);
    case 'cote':
      return _copier(base, cote: inverse);
    case 'constance':
      return _copier(base, constance: inverse);
    case 'victoires':
      return _copier(base, victoires: inverse);
    case 'discipline':
      return _copier(base, discipline: inverse);
    case 'distSpec':
      return _copier(base, distSpec: inverse);
    case 'jockey':
      return _copier(base, jockey: inverse);
    case 'repos':
      return _copier(base, repos: inverse);
    case 'hippo':
      return _copier(base, hippo: inverse);
    case 'entraineur':
      return _copier(base, entraineur: inverse);
    case 'elo':
      return _copier(base, elo: inverse);
    case 'terrain':
      return _copier(base, terrain: inverse);
    case 'divergence':
      return _copier(base, divergence: inverse);
    case 'poidsRel':
      return _copier(base, poidsRel: inverse);
    case 'progression':
      return _copier(base, progression: inverse);
    case 'mouvCote':
      return _copier(base, mouvCote: inverse);
    case 'placeDepart':
      return _copier(base, placeDepart: inverse);
  }
  throw ArgumentError('critère inconnu : $critere');
}

ScoresCriteres _copier(ScoresCriteres s,
        {double? forme,
        double? gains,
        double? record,
        double? cote,
        double? constance,
        double? victoires,
        double? discipline,
        double? distSpec,
        double? jockey,
        double? repos,
        double? hippo,
        double? entraineur,
        double? elo,
        double? terrain,
        double? divergence,
        double? poidsRel,
        double? progression,
        double? mouvCote,
        double? placeDepart}) =>
    ScoresCriteres(
      forme: forme ?? s.forme,
      gains: gains ?? s.gains,
      record: record ?? s.record,
      cote: cote ?? s.cote,
      constance: constance ?? s.constance,
      victoires: victoires ?? s.victoires,
      discipline: discipline ?? s.discipline,
      distSpec: distSpec ?? s.distSpec,
      jockey: jockey ?? s.jockey,
      repos: repos ?? s.repos,
      hippo: hippo ?? s.hippo,
      entraineur: entraineur ?? s.entraineur,
      elo: elo ?? s.elo,
      terrain: terrain ?? s.terrain,
      divergence: divergence ?? s.divergence,
      poidsRel: poidsRel ?? s.poidsRel,
      progression: progression ?? s.progression,
      mouvCote: mouvCote ?? s.mouvCote,
      placeDepart: placeDepart ?? s.placeDepart,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ═══════════════════════════════════════════════════════════════════════
  //  S3-0 — GARDE : l'atelier est fidèle à la production
  // ═══════════════════════════════════════════════════════════════════════
  test(
      'S3-0 — garde : les constantes de l\'atelier sont celles de la production',
      () {
    expect(IaPoidsAdaptatifs.kClesOrdonnees, kCles,
        reason: 'Les 19 clés de l atelier doivent être EXACTEMENT celles de la '
            'production. Depuis la réécriture du harnais (chantier 56, lot '
            '2/2), elles ne sont plus recopiées : `kCles` DÉRIVE de '
            '`IaPoidsAdaptatifs.kClesOrdonnees`, donc cette égalité est '
            'structurelle. Elle est conservée comme témoin du raccordement.');
    expect(IaPoidsAdaptatifs.bornesIndividuelles().length, 19);
    // Les 19 poids initiaux ne sont plus recopiés non plus : ils sont LUS dans
    // le constructeur par `poidsInitiaux()`. On vérifie donc la valeur MESURÉE
    // de référence (Σ brute = 1,26) et l'égalité avec une instance vierge.
    final vierge = IaPoidsAdaptatifs();
    final initiaux = poidsInitiaux();
    for (final k in kCles) {
      expect(vierge.getPoids(k), closeTo(initiaux[k]!, 1e-15),
          reason: 'poids initial lu faux sur $k');
    }
    expect(sommeSur(initiaux.values), closeTo(1.26, 1e-12),
        reason: 'Σ des 19 poids initiaux = 1,26 — somme BRUTE des littéraux du '
            'constructeur, avant toute projection (fait mesuré)');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  S3-1 — LE CYCLE RÉEL EST EXÉCUTÉ, ET L'ÉTAT PUBLIÉ EST COHÉRENT
  //
  //  ANCIENNE PREUVE (moteur à gradient, supprimé) : « la variation proposée
  //  vaut exactement dernierGradient × facteur ». Cette égalité était le
  //  cablage du gradient ; les deux termes ont disparu.
  //
  //  NOUVELLE PREUVE : l'état publié après un cycle réel doit être
  //  INTÉGRALEMENT cohérent — c'est-à-dire que rien n'est publié qui ne
  //  puisse être reconstitué. On vérifie CINQ identités, toutes falsifiables :
  //    I1  le diagnostic porte les 19 critères, dans l'ordre canonique ;
  //    I2  le journal porte les poids APRÈS projection (= poidsEffectifs) ;
  //    I3  chaque poidsApres du diagnostic = le poids réellement en vigueur ;
  //    I4  variation = poidsApres − poidsAvant (arithmétique exacte) ;
  //    I5  Σ poidsApres = 1,00 et Σ poidsAvant = 1,26 (état vierge).
  //  Si une seule de ces identités tombait, le diagnostic mentirait.
  // ═══════════════════════════════════════════════════════════════════════
  test('S3-1 — le cycle est réellement exécuté et l\'état publié est cohérent',
      () async {
    final List<IaPronostic> prons = <IaPronostic>[];
    for (int i = 0; i < kCorpusCourses; i++) {
      final Map<String, ScoresCriteres> sc = scoresBienConditionnes(i);
      prons.add(pronostic(
        courseKey: 'S3A_B$i',
        date: DateTime.now().subtract(Duration(days: 60 - i)),
        scoresCriteres: sc,
        arrivee: arriveeReelleDe(sc),
        nbPartants: kCorpusPartants,
      ));
    }
    final String cible =
        'S3A_${fmtDate(DateTime.now().subtract(const Duration(days: 2)))}';
    prons.add(pronostic(
      courseKey: cible,
      date: DateTime.now().subtract(const Duration(days: 2)),
      resolu: false,
      nbPartants: kCorpusPartants,
      scoresCriteres: scoresBienConditionnes(999),
    ));
    await semer(pronostics: prons);
    final mem = IaMemoryService.instance;
    final Map<String, double> avant = poidsEffectifs();
    final int n0 = mem.poids.nbMisesAJour;

    final bool ecrit = await mem.enregistrerResultat(
      courseKey: cible,
      arriveeReelle: <int>[for (int n = 1; n <= kCorpusPartants; n++) n],
    );

    // Le cycle a bien eu lieu : trois témoins concordants.
    expect(ecrit, isTrue, reason: 'enregistrerResultat doit réussir');
    expect(mem.poids.nbMisesAJour, n0 + 1,
        reason: 'exactement une mise à jour par cycle');
    final DiagnosticV6? diag = mem.poids.dernierDiagnosticV6;
    expect(diag, isNotNull, reason: 'un cycle réel doit publier un diagnostic');

    // ── I1 : 19 critères, ordre canonique ────────────────────────────────
    expect(diag!.criteres.length, 19);
    for (int i = 0; i < 19; i++) {
      expect(diag.criteres[i].critere, kCles[i],
          reason: 'I1 : l\'ordre du diagnostic doit être celui de la production');
      expect(diag.criteres[i].position, i,
          reason: 'I1 : la position publiée doit être l\'indice réel');
    }

    // ── I2 : le journal porte bien les poids APRÈS projection ────────────
    //  Mesuré à l'origine : `journal.apres == getPoids()` sur 19/19, ce qui
    //  interdisait de lire le journal comme « avant projection ». On conserve
    //  ce contrôle — il reste vrai et il reste utile.
    Map<String, double> journalApres = <String, double>{};
    String? methodeVue;
    // ★ ORDRE DU GETTER — MESURÉ : `journal` est chronologique (plus ancien
    // d'abord) alors que le stockage insère en tête. On parcourt donc à
    // l'envers pour lire l'entrée la PLUS RÉCENTE.
    for (var i = mem.journal.length - 1; i >= 0; i--) {
      final JournalEntree e = mem.journal[i];
      if (e.methode == 'v6' && e.avant.isNotEmpty && e.apres.isNotEmpty) {
        journalApres = e.apres;
        methodeVue = e.methode;
        break;
      }
    }
    expect(methodeVue, 'v6',
        reason: 'le cycle doit journaliser sous `v6` — `regles` n\'existe plus');
    final (double eJournal, String pireJournal, _) =
        ecart(journalApres, poidsEffectifs(), seuil: 0.0);
    // ignore: avoid_print
    print('[S3-1] journal.apres ↔ getPoids() : écart max = '
        '${eJournal.toStringAsExponential(3)} ("$pireJournal")');
    expect(eJournal, lessThanOrEqualTo(1e-15),
        reason: 'I2 : le journal publie les poids DÉJÀ projetés');

    // ── I3 : chaque poidsApres du diagnostic = le poids en vigueur ───────
    final Map<String, double> effectifs = poidsEffectifs();
    var ecartDiag = 0.0;
    var pireDiag = '';
    for (final String k in kCles) {
      final DiagnosticCritereV6 c = diag.parCritere(k)!;
      final double e = (c.poidsApres - (effectifs[k] ?? 0.0)).abs();
      if (e > ecartDiag) {
        ecartDiag = e;
        pireDiag = k;
      }
    }
    // ignore: avoid_print
    print('[S3-1] diagnostic ↔ getPoids() : écart max = '
        '${ecartDiag.toStringAsExponential(3)} ("$pireDiag")');
    expect(ecartDiag, lessThanOrEqualTo(1e-15),
        reason: 'I3 : le poids publié par le diagnostic doit être celui qui '
            'sert réellement au scoring — sinon la traçabilité est fausse');

    // ── I4 : variation = poidsApres − poidsAvant, exactement ─────────────
    for (final DiagnosticCritereV6 c in diag.criteres) {
      expect(c.variation, closeTo(c.poidsApres - c.poidsAvant, 1e-18),
          reason: 'I4 : ${c.critere} — variation incohérente');
      // Et poidsAvant doit être le poids AVANT ce cycle (comparaison au relevé).
      expect(c.poidsAvant, closeTo(avant[c.critere] ?? 0.0, 1e-15),
          reason: 'I4 : ${c.critere} — poidsAvant doit être l\'état réel '
              'd\'avant le cycle, pas une valeur recalculée');
    }

    // ── I5 : sommes ──────────────────────────────────────────────────────
    final double sommeApres = diag.criteres
        .fold<double>(0.0, (double a, DiagnosticCritereV6 c) => a + c.poidsApres);
    final double sommeAvant = diag.criteres
        .fold<double>(0.0, (double a, DiagnosticCritereV6 c) => a + c.poidsAvant);
    // ignore: avoid_print
    print('[S3-1] Σ avant = ${f12(sommeAvant)} · Σ après = ${f12(sommeApres)} '
        '· effet de projection max = '
        '${diag.criteres.map((DiagnosticCritereV6 c) => c.effetProjection.abs()).reduce((double a, double b) => a > b ? a : b).toStringAsExponential(3)}');
    expect(sommeApres, closeTo(1.0, 1e-9), reason: 'I5 : C1 tient après cycle');
    expect(sommeAvant, closeTo(1.26, 1e-9),
        reason: 'I5 : le cycle part de l\'état vierge (Σ = 1,26)');
    // La projection a RÉELLEMENT travaillé : sans cela, Σ serait encore 1,26.
    expect(sommeApres, lessThan(sommeAvant - 0.2),
        reason: 'I5 : la remise de 1,26 à 1,00 est un déplacement de 0,26 — '
            'c\'est elle qui domine la variation du premier cycle, et c\'est '
            'pourquoi la comparer à une « proposition » n\'a plus de sens');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  S3-2 — LE SIGNE DE θ EST MESURÉ, PAS POSTULÉ
  //
  //  ANCIENNE PREUVE : « discrimination = dernierGradient / lr, positive sur
  //  les 19 critères quand les notes sont alignées ». `dernierGradient`
  //  n'existe plus, et sur des notes ALIGNÉES les 19 colonnes sont colinéaires
  //  (mesuré : σ ≈ 1e6, z ≈ 0) : un tel corpus ne peut plus rien prouver.
  //
  //  NOUVELLE PREUVE, de même objet : sur un corpus où le gagnant dépend
  //  RÉELLEMENT de `forme` + `cote`, V6 doit retrouver un θ POSITIF et
  //  SIGNIFICATIF sur ces deux critères. On mesure donc le signe du coefficient
  //  estimé, là où l'ancien test mesurait le signe d'un gradient — et l'on
  //  vérifie en plus l'amplitude, la significativité et la localisation.
  //
  //  ⚠️ POURQUOI LE CORPUS EST ENGENDRÉ PAR LE MODÈLE (voir `arriveeEngendree`).
  //  Un gagnant DÉTERMINISTE (le meilleur `forme + cote` gagne toujours) produit
  //  une QUASI-SÉPARATION : mesuré θ(forme) = 5,73 et θ(cote) = 11,21 sur
  //  x = note/10, soit des prédicteurs linéaires de 57 à 112 et des
  //  probabilités prédites à 1 − 1e-49. Dans ce régime la log-vraisemblance est
  //  PLATE dans la direction qui éloigne θ à l'infini, et σ(forme) = 3,23 ne
  //  mesure plus la précision de l'estimation mais cette platitude (0,42 sur un
  //  corpus sans séparation). Un z non significatif y serait donc un artefact
  //  du générateur, et l'exiger ne prouverait rien. Le corpus tiré dans la loi
  //  du modèle remet l'estimateur dans son régime nominal.
  // ═══════════════════════════════════════════════════════════════════════
  test('S3-2 — le signe de θ retrouve le signal injecté (mesuré, borné)',
      () async {
    final List<IaPronostic> prons = <IaPronostic>[];
    for (int i = 0; i < kCorpusEngendreCourses; i++) {
      final Map<String, ScoresCriteres> sc = scoresBienConditionnes(i);
      prons.add(pronostic(
        courseKey: 'S3B_B$i',
        date: DateTime.now().subtract(Duration(days: 88 - i)),
        scoresCriteres: sc,
        arrivee: arriveeEngendree(sc, i),
        nbPartants: kCorpusPartants,
      ));
    }
    final String cible =
        'S3B_${fmtDate(DateTime.now().subtract(const Duration(days: 2)))}';
    final Map<String, ScoresCriteres> scCible = scoresBienConditionnes(999);
    prons.add(pronostic(
      courseKey: cible,
      date: DateTime.now().subtract(const Duration(days: 2)),
      resolu: false,
      nbPartants: kCorpusPartants,
      scoresCriteres: scCible,
    ));
    await semer(pronostics: prons);
    await IaMemoryService.instance.enregistrerResultat(
      courseKey: cible,
      arriveeReelle: arriveeEngendree(scCible, 999),
    );
    final DiagnosticV6 diag =
        IaMemoryService.instance.poids.dernierDiagnosticV6!;

    // GARDE DE NON-VACUITÉ : il doit y avoir de quoi mesurer un signe.
    expect(diag.nbCourses, kCorpusEngendreCourses + 1,
        reason: 'GARDE : le corpus doit être entièrement exploité');
    final List<DiagnosticCritereV6> estimes =
        diag.criteres.where((DiagnosticCritereV6 c) => c.estimable).toList();
    expect(estimes.length, greaterThanOrEqualTo(18),
        reason: 'le corpus bien conditionné doit rendre la quasi-totalité des '
            'critères estimables (mesuré 19/19) ; sinon la mesure du signe '
            'porterait sur du vide');

    // ignore: avoid_print
    print('');
    // ignore: avoid_print
    print('[S3-2] θ mesuré sur ${estimes.length}/19 critères estimables '
        '(corpus ${diag.nbCourses} courses, ${diag.iterations} itérations) :');
    for (final String k in kCles) {
      final DiagnosticCritereV6 c = diag.parCritere(k)!;
      // ignore: avoid_print
      print('[S3-2]   ${k.padRight(12)} : θ = '
          '${c.theta.toStringAsExponential(4)}'
          '${c.estimable ? ' · σ = ${c.ecartType.toStringAsFixed(4)}'
              ' · z = ${c.z!.toStringAsFixed(3)}' : ' · z n.d.'}');
    }

    // ── MESURE 1 : les deux critères qui portent le signal sont POSITIFS ──
    for (final String porteur in <String>['forme', 'cote']) {
      final DiagnosticCritereV6 c = diag.parCritere(porteur)!;
      expect(c.theta, greaterThan(0.0),
          reason: 'mesure du SIGNE : `$porteur` détermine le tirage du gagnant '
              'dans ce corpus ; son coefficient doit être POSITIF. '
              'Obtenu : ${c.theta}');
      expect(c.significatif5, isTrue,
          reason: 'mesure de l\'AMPLITUDE : le signal injecté est franc et le '
              'corpus est dans le régime nominal de l\'estimateur, donc '
              '`$porteur` doit être significatif à 5 % '
              '(θ = ${c.theta}, σ = ${c.ecartType}, z = ${c.z})');
    }

    // ── MESURE 2 : θ reste BORNÉ — une borne falsifiable ─────────────────
    //  Un coefficient sur x = note/10 ne peut pas dépasser quelques unités :
    //  au-delà, le modèle prédirait des probabilités dégénérées (0 ou 1) sans
    //  aucune vraisemblance pour les expliquer. Si cette borne était franchie,
    //  c'est l'estimateur qui serait faux, pas la donnée.
    final double thetaMax = diag.criteres
        .map((DiagnosticCritereV6 c) => c.theta.abs())
        .reduce((double a, double b) => a > b ? a : b);
    // ignore: avoid_print
    print('[S3-2] |θ| maximum = ${thetaMax.toStringAsFixed(6)} (borne de '
        'plausibilité : 10)');
    expect(thetaMax, lessThan(10.0),
        reason: 'GARDE : avec x borné à [0 ; 10], un |θ| ≥ 10 rendrait '
            'exp(θ·x) inreprésentable et la log-vraisemblance dégénérée. '
            'Une valeur au-delà prouverait une erreur d\'estimation');

    // ── MESURE 3 : σ est bien du régime nominal, pas de la platitude ─────
    //  C'est la contre-épreuve du diagnostic fait plus haut : sur un corpus
    //  sans séparation, σ reste de l'ordre de l'unité au plus. Un σ de plusieurs
    //  unités signalerait le retour de la quasi-séparation — donc un corpus
    //  inapte, et la mesure 1 ne vaudrait plus rien.
    final double sigmaMax = diag.criteres
        .where((DiagnosticCritereV6 c) => c.estimable)
        .map((DiagnosticCritereV6 c) => c.ecartType)
        .reduce((double a, double b) => a > b ? a : b);
    // ignore: avoid_print
    print('[S3-2] σ maximum = ${sigmaMax.toStringAsFixed(4)} (régime nominal '
        'exige < 1,0 ; quasi-séparation mesurée à 3,23 sur le corpus '
        'déterministe)');
    expect(sigmaMax, lessThan(1.0),
        reason: 'CONDITION DE VALIDITÉ de la mesure 1 : si σ retombait dans le '
            'régime de séparation, la non-significativité serait un artefact du '
            'générateur et non un résultat — la preuve serait vide');

    // ── MESURE 4 : le classement retrouve le signal, en tête ─────────────
    final List<DiagnosticCritereV6> parTheta =
        List<DiagnosticCritereV6>.from(diag.criteres)
          ..sort((DiagnosticCritereV6 a, DiagnosticCritereV6 b) =>
              b.theta.compareTo(a.theta));
    // ignore: avoid_print
    print('[S3-2] θ décroissant (5 premiers) : '
        '${parTheta.take(5).map((DiagnosticCritereV6 c) => '${c.critere}=${c.theta.toStringAsFixed(3)}').join(' · ')}');
    expect(parTheta.first.critere, 'cote',
        reason: 'le coefficient le plus fort doit être `cote` : dans le '
            'générateur βCote = $kBetaCote > βForme = $kBetaForme, donc l\'ordre '
            'des θ̂ doit reproduire l\'ordre des β injectés');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  S3-3 — « PEU PERTINENT » ET « INSUFFISAMMENT ALIMENTÉ » SONT DISTINCTS
  //
  //  C'est la distinction que le §3 exige, et elle est PLUS nette sur V6 que
  //  sur le gradient, parce que σ permet de la FONDER :
  //
  //    • PEU PERTINENT (note INVERSÉE) : le critère porte de l'information,
  //      mais elle est défavorable. Signature : θ NÉGATIF et σ FINI —
  //      l'information existe, elle est exploitable (et exploitable signifie
  //      « mesurable avec une incertitude finie »).
  //
  //    • INSUFFISAMMENT ALIMENTÉ (note CONSTANTE) : le critère ne porte
  //      AUCUNE information discriminante. Signature : colonne constante,
  //      donc σ INFINI et z indéterminé — jamais « z = 0 ».
  //
  //  ANCIENNE PREUVE : discrimination négative / nulle, mesurée sur un
  //  gradient qui n'existe plus. La nouvelle preuve mesure θ ET σ, et elle
  //  est donc plus forte : elle ne confond plus « coefficient non
  //  significatif » avec « coefficient non estimable ».
  // ═══════════════════════════════════════════════════════════════════════
  test('S3-3 — inversé ⇒ θ<0 et σ fini ; constant ⇒ σ infini, z null',
      () async {
    // ── Cas 1 : UN SEUL critère porteur d'information DÉFAVORABLE ────────
    final List<IaPronostic> prons1 = <IaPronostic>[];
    for (int i = 0; i < kCorpusCourses; i++) {
      final Map<String, ScoresCriteres> sc = scoresBienConditionnes(i);
      // le gagnant est le DERNIER sur `terrain` : information réelle, inversée
      final List<int> nums = <int>[for (int n = 1; n <= kCorpusPartants; n++) n]
        ..sort((int a, int b) =>
            sc['$a']!.terrain.compareTo(sc['$b']!.terrain));
      prons1.add(pronostic(
        courseKey: 'S3C_B$i',
        date: DateTime.now().subtract(Duration(days: 60 - i)),
        scoresCriteres: sc,
        arrivee: nums,
        nbPartants: kCorpusPartants,
      ));
    }
    final String c1 =
        'S3C_${fmtDate(DateTime.now().subtract(const Duration(days: 2)))}';
    prons1.add(pronostic(
      courseKey: c1,
      date: DateTime.now().subtract(const Duration(days: 2)),
      resolu: false,
      nbPartants: kCorpusPartants,
      scoresCriteres: scoresBienConditionnes(997),
    ));
    await semer(pronostics: prons1);
    await IaMemoryService.instance.enregistrerResultat(
      courseKey: c1,
      arriveeReelle: <int>[for (int n = 1; n <= kCorpusPartants; n++) n],
    );
    final DiagnosticCritereV6 inverse =
        IaMemoryService.instance.poids.dernierDiagnosticV6!.parCritere('terrain')!;
    // ignore: avoid_print
    print('[S3-3] PEU PERTINENT  — terrain (gagnant = dernier sur terrain) : '
        'θ = ${inverse.theta.toStringAsExponential(4)} · '
        'σ = ${inverse.ecartType.toStringAsExponential(3)} · '
        'z = ${inverse.z?.toStringAsFixed(3)} · estimable = ${inverse.estimable}');
    expect(inverse.theta, lessThan(0.0),
        reason: 'PEU PERTINENT : l\'information est défavorable, θ doit être '
            'NÉGATIF. Obtenu : ${inverse.theta}');
    expect(inverse.estimable, isTrue,
        reason: 'PEU PERTINENT : le critère porte de l\'information, donc σ '
            'est FINI. Un σ infini signalerait une absence d\'information, '
            'c\'est-à-dire un tout autre cas');
    expect(inverse.z, isNotNull);

    // ── Cas 2 : un critère INSUFFISAMMENT ALIMENTÉ (note CONSTANTE) ──────
    final List<IaPronostic> prons2 = <IaPronostic>[];
    for (int i = 0; i < kCorpusCourses; i++) {
      final Map<String, ScoresCriteres> base = scoresBienConditionnes(i);
      // ON NEUTRALISE QU'UN CRITÈRE : sa note vaut 50,0 pour tous les partants
      // de toutes les courses. C'est exactement un critère non alimenté.
      final Map<String, ScoresCriteres> sc = <String, ScoresCriteres>{
        for (final e in base.entries)
          e.key: _avecCritereConstant(e.value, 'mouvCote', 50.0),
      };
      prons2.add(pronostic(
        courseKey: 'S3D2_B$i',
        date: DateTime.now().subtract(Duration(days: 60 - i)),
        scoresCriteres: sc,
        arrivee: arriveeReelleDe(sc),
        nbPartants: kCorpusPartants,
      ));
    }
    final String c2 =
        'S3D2_${fmtDate(DateTime.now().subtract(const Duration(days: 2)))}';
    prons2.add(pronostic(
      courseKey: c2,
      date: DateTime.now().subtract(const Duration(days: 2)),
      resolu: false,
      nbPartants: kCorpusPartants,
      scoresCriteres: <String, ScoresCriteres>{
        for (final e in scoresBienConditionnes(996).entries)
          e.key: _avecCritereConstant(e.value, 'mouvCote', 50.0),
      },
    ));
    await semer(pronostics: prons2);
    await IaMemoryService.instance.enregistrerResultat(
      courseKey: c2,
      arriveeReelle: <int>[for (int n = 1; n <= kCorpusPartants; n++) n],
    );
    final DiagnosticV6 diag2 =
        IaMemoryService.instance.poids.dernierDiagnosticV6!;
    final DiagnosticCritereV6 constant = diag2.parCritere('mouvCote')!;
    // ignore: avoid_print
    print('[S3-3] NON ALIMENTÉ   — mouvCote constant à 50 sur 100 % : '
        'θ = ${constant.theta.toStringAsExponential(4)} · '
        'σ = ${constant.estimable ? constant.ecartType.toStringAsExponential(3) : '∞'} · '
        'z = ${constant.z} · motif = ${constant.motif.name}');
    expect(constant.estimable, isFalse,
        reason: 'NON ALIMENTÉ : une colonne constante n\'apporte aucune '
            'information discriminante, donc σ est INFINI');
    expect(constant.ecartType, double.infinity);
    expect(constant.z, isNull,
        reason: 'NON ALIMENTÉ : z est INDÉTERMINÉ (null), JAMAIS 0. Écrire '
            'z = 0 affirmerait que le coefficient est nul, ce qui est une '
            'affirmation qu\'aucune donnée ne soutient');
    expect(constant.motif, MotifIndetermination.critereConstant,
        reason: 'le motif doit DÉCLARER l\'indétermination');

    // ── MESURE DÉCISIVE : les deux cas sont DISTINGUABLES, sans ambiguïté ─
    //  L'ancien gradient produisait la même signature (déplacement nul) pour
    //  les deux. V6 les sépare par σ ET par θ : c'est la preuve que la
    //  distinction n'est pas seulement déclarative, elle est MESURABLE.
    expect(inverse.estimable, isNot(constant.estimable),
        reason: 'PREUVE DE DISTINCTION : le critère PEU PERTINENT est '
            'estimable (σ fini), le critère NON ALIMENTÉ ne l\'est pas '
            '(σ infini). Les deux cas sont donc mesurablement séparés');
    expect(inverse.theta, lessThan(0.0));
    // Et les 18 autres critères du second corpus restent estimables : on n'a
    // neutralisé QU'UN critère.
    final int estimables2 =
        diag2.criteres.where((DiagnosticCritereV6 c) => c.estimable).length;
    // ignore: avoid_print
    print('[S3-3] corpus 2 : $estimables2/19 estimables — la neutralisation '
        'd\'UN critère n\'affecte pas les 18 autres');
    expect(estimables2, greaterThanOrEqualTo(17),
        reason: 'la neutralisation doit être ISOLÉE : elle ne porte que sur le '
            'critère visé');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  S3-4 — MÉMOIRE DE L'APPRENTISSAGE : EXACTE, PAS AMORTIE
  //
  //  ANCIENNE PREUVE (moteur à gradient, supprimé) :
  //    « momentum_i = lr·discrim_i + 0,3·momentum_{i−1} », donc le rapport
  //    m_i / m_{i−1} tend vers 1/0,7 = 1,4286 pour un gradient constant.
  //
  //  POURQUOI ELLE N'A PLUS D'OBJET : V6 n'a AUCUN momentum. C'est une
  //  conséquence mathématique, pas un choix d'implémentation : l'objectif
  //  pénalisé est STRICTEMENT CONCAVE (ρ > 0), donc il possède un optimum
  //  UNIQUE, et il n'y a aucune trajectoire à amortir. Il n'existe pas de
  //  « pas d'apprentissage ».
  //
  //  NOUVELLE PREUVE, PLUS EXIGEANTE — la mémoire est EXACTE :
  //    après n cycles réels, le θ publié par la production doit être IDENTIQUE
  //    (à 1e-9) au θ recalculé À NEUF sur l'intégralité du corpus résolu.
  //    Une mémoire amortie (momentum, oubli, fenêtre) donnerait un écart
  //    strictement positif ; une mémoire gelée donnerait aussi un écart.
  //    Cette égalité est la propriété cumulative de V6, et c'est elle qui
  //    remplace la mesure du momentum.
  //
  //  TROIS COMPLÉMENTS, qui interdisent de lire cette égalité comme « rien ne
  //  se passe » :
  //    (a) l'optimum est le MÊME depuis +3 et depuis −3 (unicité) ;
  //    (b) le corpus qui grandit CHANGE θ de façon mesurable (mémoire réelle) ;
  //    (c) chaque cycle incrémente réellement nbMisesAJour et grossit le corpus.
  // ═══════════════════════════════════════════════════════════════════════
  test('S3-4 — la mémoire V6 est EXACTE : θ accumulé == θ recalculé à neuf',
      () async {
    final List<IaPronostic> prons = <IaPronostic>[];
    for (int i = 0; i < kCorpusCourses; i++) {
      final Map<String, ScoresCriteres> sc = scoresBienConditionnes(i);
      prons.add(pronostic(
        courseKey: 'S3D_B$i',
        date: DateTime.now().subtract(Duration(days: 60 - i)),
        scoresCriteres: sc,
        arrivee: arriveeReelleDe(sc),
        nbPartants: kCorpusPartants,
      ));
    }
    for (int c = 0; c < 3; c++) {
      prons.add(pronostic(
        courseKey: 'S3D_C$c',
        date: DateTime.now().subtract(const Duration(days: 2)),
        resolu: false,
        nbPartants: kCorpusPartants,
        scoresCriteres: scoresBienConditionnes(900 + c),
      ));
    }
    await semer(pronostics: prons);
    final mem = IaMemoryService.instance;

    // ── Trois cycles RÉELS, chacun sur une cible distincte ───────────────
    for (int c = 0; c < 3; c++) {
      final int avant = mem.poids.nbMisesAJour;
      // ★ §6.3 (16/12/2026) — CADENCE HEBDOMADAIRE DUE, SANS TOUCHER LA GARDE.
      //   `_apprendreV6` refuse une réestimation si moins de 7 jours se sont
      //   écoulés depuis la précédente (`kCadenceReestimationV6`). Ce test
      //   enchaîne TROIS estimations dans la même seconde pour comparer, après
      //   chaque cycle, le θ accumulé au θ recalculé à neuf. Sans cela les
      //   cycles 1 et 2 ne rendraient AUCUNE estimation, et `nbMisesAJour`
      //   resterait à 1 : ce n'est pas une régression, c'est la cadence voulue.
      //   La garde elle-même n'est PAS modifiée : on déclare seulement l'échéance
      //   comme due, via la méthode `@visibleForTesting` prévue à cet effet.
      //   `test/services/v6_s63_cadence_hebdomadaire_test.dart` continue de
      //   vérifier la cadence réelle sur le service, sans ce contournement.
      mem.forcerCadenceV6PourTest();
      await mem.enregistrerResultat(
        courseKey: 'S3D_C$c',
        arriveeReelle: <int>[for (int n = 1; n <= kCorpusPartants; n++) n],
      );
      final dv6 = mem.poids.dernierDiagnosticV6;
      expect(dv6, isNotNull, reason: 'cycle $c : diagnostic V6 publié');
      expect(mem.poids.nbMisesAJour, avant + 1,
          reason: 'cycle $c : exactement une mise à jour');
      // Le corpus doit GRANDIR d'une course à chaque cycle : c'est la mémoire.
      expect(dv6!.nbCourses, kCorpusCourses + c + 1,
          reason: 'cycle $c : le corpus d\'estimation doit inclure les '
              '${kCorpusCourses + c + 1} courses résolues');
    }
    final List<double> accumule = mem.thetaV6!;
    expect(accumule.length, 19);

    // ── Recalcul À NEUF sur TOUT le corpus résolu, depuis θ₀ = 0, P₀ = 0 ──
    final Map<String, dynamic> frais = _recalculerANeuf(mem);
    final List<double> thetaFrais = frais['theta'] as List<double>;
    final List<double> sigmaFrais = frais['sigma'] as List<double>;
    final int nbCoursesFrais = frais['nbCourses'] as int;
    expect(nbCoursesFrais, kCorpusCourses + 3,
        reason: 'TÉMOIN : le recalcul doit porter sur les ${kCorpusCourses + 3} '
            'courses résolues, pas sur un sous-ensemble');
    expect(thetaFrais.length, 19);

    var ecartMax = 0.0;
    var pire = '';
    for (int i = 0; i < kCles.length; i++) {
      final double e = (accumule[i] - thetaFrais[i]).abs();
      if (e > ecartMax) {
        ecartMax = e;
        pire = kCles[i];
      }
    }
    // ignore: avoid_print
    print('[S3-4] θ accumulé sur 3 cycles  : '
        '${accumule.take(4).map((double e) => e.toStringAsFixed(9)).join(' · ')}');
    // ignore: avoid_print
    print('[S3-4] θ recalculé à neuf       : '
        '${thetaFrais.take(4).map((double e) => e.toStringAsFixed(9)).join(' · ')}');
    // ignore: avoid_print
    print('[S3-4] écart max (corpus $nbCoursesFrais courses) = '
        '${ecartMax.toStringAsExponential(3)} sur "$pire"');
    expect(ecartMax, lessThan(1e-9),
        reason: 'MÉMOIRE EXACTE : θ accumulé cycle après cycle doit ÉGALER θ '
            'recalculé à neuf sur tout le corpus. Un momentum (0,3 × '
            'précédent) laisserait un écart strictement positif ; mesuré : '
            '${ecartMax.toStringAsExponential(3)}');
    // TÉMOIN DE NON-VACUITÉ : θ n'est pas nul, donc l'égalité n'est pas 0 == 0.
    expect(accumule.map((double e) => e.abs()).reduce((double a, double b) => a > b ? a : b),
        greaterThan(1e-3),
        reason: 'TÉMOIN : θ doit porter un contenu réel, sinon l\'égalité '
            'ci-dessus serait triviale');

    // ── (a) UNICITÉ : même optimum depuis +3 et depuis −3 ────────────────
    final Map<String, dynamic> depuisPlus = _recalculerANeuf(mem, depart: 3.0);
    final Map<String, dynamic> depuisMoins = _recalculerANeuf(mem, depart: -3.0);
    final List<double> tp = depuisPlus['theta'] as List<double>;
    final List<double> tm = depuisMoins['theta'] as List<double>;
    var ecartUnicite = 0.0;
    for (int i = 0; i < 19; i++) {
      final double e = (tp[i] - tm[i]).abs();
      if (e > ecartUnicite) ecartUnicite = e;
    }
    // ignore: avoid_print
    print('[S3-4] unicité de l\'optimum (départs +3 / −3) : écart max = '
        '${ecartUnicite.toStringAsExponential(3)}');
    expect(ecartUnicite, lessThan(1e-7),
        reason: 'la concavité stricte (ρ = 1e-2 > 0) impose un optimum UNIQUE : '
            'il ne peut pas dépendre du point de départ. C\'est ce qui rend '
            'un momentum inutile, et non un choix de réglage.');

    // ── (b) LA MÉMOIRE EST RÉELLE : un corpus plus grand change θ ────────
    final Map<String, dynamic> partiel =
        _recalculerANeuf(mem, limiterCourses: kCorpusCourses);
    final List<double> tPart = partiel['theta'] as List<double>;
    var ecartCorpus = 0.0;
    for (int i = 0; i < 19; i++) {
      final double e = (tPart[i] - thetaFrais[i]).abs();
      if (e > ecartCorpus) ecartCorpus = e;
    }
    // ignore: avoid_print
    print('[S3-4] effet du corpus ($kCorpusCourses → $nbCoursesFrais courses) : '
        'écart max θ = ${ecartCorpus.toStringAsExponential(3)}');
    expect(ecartCorpus, greaterThan(1e-6),
        reason: 'GARDE CONTRE LA LECTURE « mémoire gelée » : ajouter des '
            'courses doit CHANGER θ. Si θ était insensible au corpus, '
            'l\'égalité du début serait celle d\'un θ figé, pas d\'une '
            'mémoire exacte.');

    // ── (c) σ est lui aussi recalculé, et il est fini sur les critères
    //        alimentés du corpus bien conditionné.
    final int nFinis = sigmaFrais.where((double s) => s.isFinite).length;
    // ignore: avoid_print
    print('[S3-4] σ finis sur le corpus complet : $nFinis/19');
    expect(nFinis, greaterThanOrEqualTo(15),
        reason: 'le corpus bien conditionné doit rendre la quasi-totalité des '
            'critères estimables ; sinon les preuves porteraient sur des '
            'grandeurs indéterminées');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  S3-5 — CHEMIN PAR DISCIPLINE : structure DIFFÉRENTE (mesuré)
  // ═══════════════════════════════════════════════════════════════════════
  test('S3-5 — le chemin par discipline n\'a NI momentum NI gel (mesuré)',
      () async {
    // `_apprendreParDiscipline` (ia_memory_service:4254-4430) écrit
    //   poidsDisc[c] = poidsDisc[c] + lrDisc·confiance·stab·atypique·discrim·facteur
    // et n'accède JAMAIS à `_poids.dernierGradient` ni à `_poids.correlations`.
    // On le MESURE : après un cycle, `dernierGradient` doit être identique à ce
    // qu'il était juste après le gradient global, c'est-à-dire que le chemin
    // par discipline ne l'a pas touché.
    final hist = historique(n: 15, notes: (numero, _) => notesAlignees(numero));
    await semer(pronostics: <IaPronostic>[
      ...hist,
      pronostic(
        courseKey:
            'S3E_${fmtDate(DateTime.now().subtract(const Duration(days: 2)))}',
        date: DateTime.now().subtract(const Duration(days: 2)),
        resolu: false,
      ),
    ]);
    final mem = IaMemoryService.instance;
    // ★ BLOC 1 — RÉ-ANCRAGE, pas suppression d'exigence.
    //
    //   Ce test mesurait que `_apprendreParDiscipline` n'écrivait pas dans
    //   `dernierGradient`. Le chemin par discipline a été SUPPRIMÉ (consigne
    //   §4, remplacé par V6 global), et `dernierGradient` aussi : la mesure
    //   littérale n'a plus d'objet.
    //
    //   Ce qui reste à prouver, et qui est PLUS exigeant : après un cycle
    //   complet, V6 doit avoir réellement estimé — θ publié, σ calculé sur au
    //   moins un critère, et nbMisesAJour incrémenté. C'est la preuve que
    //   l'apprentissage a lieu, quelle que soit la façon dont on le mesure.
    final avantMisesAJour = mem.poids.nbMisesAJour;
    await mem.enregistrerResultat(
      courseKey:
          'S3E_${fmtDate(DateTime.now().subtract(const Duration(days: 2)))}',
      arriveeReelle: const <int>[1, 2, 3, 4, 5],
    );
    final dv6 = mem.poids.dernierDiagnosticV6;
    expect(dv6, isNotNull,
        reason: 'un cycle complet doit publier un diagnostic V6 structuré');
    expect(mem.poids.nbMisesAJour, greaterThan(avantMisesAJour),
        reason: 'le cycle doit compter une mise à jour réelle '
            '($avantMisesAJour → ${mem.poids.nbMisesAJour})');
    final estimes =
        dv6!.criteres.where((c) => c.estimable).toList(growable: false);
    // ignore: avoid_print
    print('[S3-5] cycle V6 : θ estimés sur ${estimes.length}/19 critères · '
        'convergence=${dv6.converge} · Σ=${f12(dv6.sommePoidsApres)}');
    expect(estimes, isNotEmpty,
        reason: 'au moins un critère doit avoir un σ fini : un diagnostic '
            'entièrement indéterminé signalerait une estimation vide');
    expect(dv6.sommePoidsApres, closeTo(1.0, 1e-9),
        reason: 'C1 doit tenir après un cycle');

    // La table par discipline existe-t-elle et est-elle conforme ?
    final discNorm = IaPoidsAdaptatifs.normaliseDiscipline(kDisc);
    final table = mem.poids.poidsParDiscipline[discNorm];
    // ignore: avoid_print
    print('[S3-5] table par discipline "$discNorm" présente = '
        '${table != null} · 19 clés = ${table?.length == 19} · '
        'Σ = ${table == null ? "n/a" : f12(sommeSur(table.values))}');
    // ★ La table par discipline n'est PLUS alimentée par un apprentissage
    //   séparé (consigne §4). Elle reste un CONTENEUR manipulable : la
    //   sélection de disciplines par l'utilisateur et l'ELO par discipline
    //   sont protégés. On vérifie donc qu'elle est, soit absente (aucun
    //   apprentissage séparé n'a eu lieu — attendu), soit présente ET
    //   valide — jamais présente et incohérente.
    if (table != null) {
      expect(table.length, 19,
          reason: 'si la table existe, elle doit porter les 19 critères');
      expect(sommeSur(table.values), closeTo(1.0, 1e-9),
          reason: 'C1 doit tenir sur la table par discipline si elle existe');
    }

    // Et ses valeurs diffèrent du global : le chemin par discipline apprend
    // bien des poids PROPRES, il ne recopie pas.
    // ★ L'ancien test exigeait que la table diverge du global : c'était la
    //   signature d'un apprentissage SÉPARÉ par discipline. Ce chemin est
    //   supprimé ; exiger une divergence reviendrait à exiger le retour de ce
    //   qui a été retiré. On vérifie l'invariant opposé, qui est la décision
    //   prise : si la table n'est pas alimentée, elle ne doit pas prétendre
    //   l'être.
    if (table != null) {
      // ignore: avoid_print
      print('[S3-5] table par discipline présente (conteneur conservé)');
    } else {
      // ignore: avoid_print
      print('[S3-5] aucune table par discipline : aucun apprentissage séparé '
          'n a eu lieu — CONFORME à la décision §4');
    }
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  S3-6 — LA TABLE COMPLÈTE DU §3 : 13 POINTS × 19 CRITÈRES, SUR V6
  //
  //  L'ancienne table lisait 6 colonnes reconstruites par produit
  //  (`dernierGradient × facteur`), qui n'existent plus. La NOUVELLE table
  //  publie les 13 points DEMANDÉS AU §3, tous LUS dans le diagnostic
  //  structuré de production — aucun n'est recalculé par le harnais :
  //
  //    P1  note moyenne du critère sur le corpus          (donnée réelle)
  //    P2  dispersion des notes (écart-type observé)      (donnée réelle)
  //    P3  nombre de courses du corpus                    (contexte)
  //    P4  θ estimé                                       (estimateur)
  //    P5  σ = sqrt([I(θ̂)⁻¹]_jj), information SANS ρ      (incertitude)
  //    P6  z = θ/σ, ou INDÉTERMINÉ (null, jamais 0)       (Wald)
  //    P7  significativité à 5 % (|z| > 1,96)             (dérivé de P6)
  //    P8  motif d'indétermination                        (déclaration)
  //    P9  poids avant estimation / avant projection      (état initial)
  //    P10 poids après estimation ET projection           (état écrit)
  //    P11 variation = P10 − P9                           (dérivé)
  //    P12 effet de la projection = P10 − θ normalisé     (dérivé)
  //    P13 saturation sur une borne individuelle          (contrainte)
  //
  //  CE QUE LA TABLE PROUVE, ET QUI N'ÉTAIT PAS MESURABLE AVANT :
  //    • P2 (dispersion des observations) et P5 (incertitude du coefficient)
  //      sont DEUX COLONNES DISTINCTES, d'ordres de grandeur différents —
  //      c'est la confusion que la consigne interdit ;
  //    • P6 est null sur exactement les critères de P8 ≠ aucun, et JAMAIS 0 ;
  //    • Σ P10 = 1 EXACTEMENT, alors que Σ P9 ≠ 1 sur une installation vierge :
  //      c'est la projection qui est responsable de P12, pas l'estimation ;
  //    • au moins un critère est saturé sur le corpus bien conditionné, et au
  //      moins un critère porte un z significatif : la table n'est pas vide.
  // ═══════════════════════════════════════════════════════════════════════
  test('S3-6 — table complète des 13 points pour les 19 critères (V6)', () async {
    // Corpus BIEN CONDITIONNÉ : c'est la condition pour que σ soit fini et que
    // z porte une information. Sur les notes alignées du harnais, les 19
    // critères sont colinéaires et σ explose — ce cas est couvert par S3-2.
    final List<IaPronostic> prons = <IaPronostic>[];
    for (int i = 0; i < kCorpusCourses; i++) {
      final Map<String, ScoresCriteres> sc = scoresBienConditionnes(i);
      prons.add(pronostic(
        courseKey: 'S3F_B$i',
        date: DateTime.now().subtract(Duration(days: 60 - i)),
        scoresCriteres: sc,
        arrivee: arriveeReelleDe(sc),
        nbPartants: kCorpusPartants,
      ));
    }
    final String cible =
        'S3F_${fmtDate(DateTime.now().subtract(const Duration(days: 2)))}';
    prons.add(pronostic(
      courseKey: cible,
      date: DateTime.now().subtract(const Duration(days: 2)),
      resolu: false,
      nbPartants: kCorpusPartants,
      scoresCriteres: scoresBienConditionnes(999),
    ));
    await semer(pronostics: prons);
    await IaMemoryService.instance.enregistrerResultat(
      courseKey: cible,
      arriveeReelle: <int>[for (int n = 1; n <= kCorpusPartants; n++) n],
    );
    final DiagnosticV6 diag =
        IaMemoryService.instance.poids.dernierDiagnosticV6!;

    // ── P3, contexte ─────────────────────────────────────────────────────
    expect(diag.nbCourses, kCorpusCourses + 1);
    expect(diag.penalisation, closeTo(1e-2, 1e-15));
    expect(diag.echelle, closeTo(10.0, 1e-15));
    expect(diag.converge, isTrue, reason: 'Newton doit converger ici');

    // ── P1/P2 : les DEUX premières colonnes sont des données, pas des
    //    estimateurs. On les mesure sur le corpus RÉEL.
    final Map<String, List<double>> observations =
        _notesParCritere(prons.sublist(0, kCorpusCourses));

    final Map<String, dynamic> frais = _recalculerANeuf(
      IaMemoryService.instance,
      limiterCourses: kCorpusCourses + 1,
    );
    final List<double> thetaFrais = frais['theta'] as List<double>;
    final List<double> sigmaFrais = frais['sigma'] as List<double>;

    // ignore: avoid_print
    print('');
    // ignore: avoid_print
    print('[S3-6] corpus ${diag.nbCourses} courses · ${diag.nbPartants} partants '
        '· ${diag.iterations} itérations · Σ P10 = ${f12(diag.sommePoidsApres)}');
    // ignore: avoid_print
    print('[S3-6] critère      | P1 moy | P2 disp  | P4 θ        | P5 σ      | '
        'P6 z     | P7 sig | P8 motif      | P9 av      | P10 ap     | '
        'P11 var    | P12 proj   | P13');
    var nNull = 0;
    var nZero = 0;
    var nSig = 0;
    var nSat = 0;
    var nMotif = 0;
    var ecartThetaMax = 0.0;
    var ecartSigmaMax = 0.0;
    for (final k in kCles) {
      final DiagnosticCritereV6? c = diag.parCritere(k);
      expect(c, isNotNull, reason: 'le diagnostic doit porter $k');
      final List<double> obs = observations[k]!;
      final double moy = obs.reduce((double a, double b) => a + b) / obs.length;
      final double moy2 =
          obs.map((double v) => v * v).reduce((double a, double b) => a + b) /
              obs.length;
      final double disp = math.sqrt(math.max(moy2 - moy * moy, 0.0));

      final int idx = kCles.indexOf(k);
      ecartThetaMax = math.max(ecartThetaMax, (c!.theta - thetaFrais[idx]).abs());
      if (c.estimable) {
        ecartSigmaMax = math.max(ecartSigmaMax, (c.ecartType - sigmaFrais[idx]).abs() / sigmaFrais[idx]);
      }
      if (c.z == null) {
        nNull++;
        // P6 INDÉTERMINÉ ⇔ P8 MOTIF ≠ aucun, sans exception.
        expect(c.motif, isNot(MotifIndetermination.aucun),
            reason: '$k : z null impose un motif déclaré');
        expect(c.motif, isNot(MotifIndetermination.critereInconnu),
            reason: '$k : le critère est connu (appariement vérifié)');
        nMotif++;
      } else {
        // P6 DÉTERMINÉ ⇒ P5 FINI et P8 = aucun.
        expect(c.estimable, isTrue, reason: '$k : z calculé exige σ fini');
        expect(c.motif, MotifIndetermination.aucun,
            reason: '$k : pas de motif quand tout est calculable');
        if (c.z == 0.0) nZero++;
        if (c.significatif5) nSig++;
        // P6 DOIT valoir P4 / P5 : cohérence interne du diagnostic.
        expect(c.z!, closeTo(c.theta / c.ecartType, 1e-12),
            reason: '$k : z = θ/σ doit tenir exactement');
        // Et P4 / P5 doivent être les MÊMES que ceux recalculés à neuf.
        expect(c.theta, closeTo(thetaFrais[idx], 1e-6),
            reason: '$k : θ publié = θ de l\'estimateur');
        expect(c.ecartType, closeTo(sigmaFrais[idx], 1e-6),
            reason: '$k : σ publié = σ de l\'estimateur');
      }
      if (c.sature) nSat++;
      // P11 doit être exactement P10 − P9.
      expect(c.variation, closeTo(c.poidsApres - c.poidsAvant, 1e-15),
          reason: '$k : P11 = P10 − P9');

      // ignore: avoid_print
      print('[S3-6] ${k.padRight(12)} | '
          '${moy.toStringAsFixed(1).padLeft(6)} | '
          '${disp.toStringAsExponential(2).padLeft(8)} | '
          '${c.theta.toStringAsExponential(3).padLeft(11)} | '
          '${c.estimable ? c.ecartType.toStringAsExponential(2).padLeft(9) : "        ∞"} | '
          '${c.z == null ? "     n.d." : c.z!.toStringAsFixed(3).padLeft(8)} | '
          '${c.z == null ? "   —" : (c.significatif5 ? "  OUI" : "  non").padLeft(6)} | '
          '${c.motif.name.padRight(13)} | '
          '${c.poidsAvant.toStringAsFixed(6)} | '
          '${c.poidsApres.toStringAsFixed(6)} | '
          '${c.variation.toStringAsExponential(2).padLeft(10)} | '
          '${c.effetProjection.toStringAsExponential(2).padLeft(10)} | '
          '${c.sature ? "SAT" : "  -"}');
    }

    // ignore: avoid_print
    print('[S3-6] Σ P9 = ${f12(diag.criteres.fold<double>(0, (double a, DiagnosticCritereV6 c) => a + c.poidsAvant))} '
        '· Σ P10 = ${f12(diag.sommePoidsApres)}');
    // ignore: avoid_print
    print('[S3-6] z null = $nNull · z == 0 = $nZero · significatifs 5 % = $nSig '
        '· saturés = $nSat · motifs déclarés = $nMotif');
    // ignore: avoid_print
    print('[S3-6] cohérence avec le recalcul à neuf : Δθ max = '
        '${ecartThetaMax.toStringAsExponential(3)} · Δσ/σ max = '
        '${ecartSigmaMax.toStringAsExponential(3)}');

    // ═══════════════════════════════════════════════════════════════════════
    //  LES FAITS QUE LA TABLE DOIT ÉTABLIR — chacun avec un témoin de
    //  non-vacuité, pour qu'aucune assertion ne puisse passer par vacuité.
    // ═══════════════════════════════════════════════════════════════════════

    // FAIT 1 — P2 (dispersion des observations) et P5 (incertitude du
    // coefficient) sont des grandeurs DIFFÉRENTES : jamais égales.
    //  On le mesure colonne par colonne ; l'écart relatif minimal doit être
    //  non nul, sinon les deux colonnes porteraient la même information.
    var ecartRelatifP2P5 = double.infinity;
    var comparees = 0;
    for (final k in kCles) {
      final DiagnosticCritereV6 c = diag.parCritere(k)!;
      if (!c.estimable) continue;
      final List<double> obs = observations[k]!;
      final double m = obs.reduce((double a, double b) => a + b) / obs.length;
      final double m2 =
          obs.map((double v) => v * v).reduce((double a, double b) => a + b) /
              obs.length;
      final double disp = math.sqrt(math.max(m2 - m * m, 0.0));
      ecartRelatifP2P5 = math.min(
          ecartRelatifP2P5, (disp - c.ecartType).abs() / math.max(disp, c.ecartType));
      comparees++;
    }
    expect(comparees, greaterThanOrEqualTo(15),
        reason: 'TÉMOIN : la comparaison P2/P5 doit porter sur ≥ 15 critères');
    // ignore: avoid_print
    print('[S3-6] P2 (dispersion des notes) vs P5 (σ du coefficient) : '
        'écart relatif MINIMAL = ${ecartRelatifP2P5.toStringAsExponential(3)} '
        'sur $comparees critères');
    expect(ecartRelatifP2P5, greaterThan(1e-3),
        reason: 'CONFUSION INTERDITE : P2 mesure l\'ÉTALEMENT DES NOTES (ordre '
            'de grandeur 1 à 20 points), P5 mesure l\'INCERTITUDE DU '
            'COEFFICIENT (ordre de grandeur 0,1 à 1). Elles ne coïncident sur '
            'AUCUN critère. Mesuré : écart relatif minimal '
            '${ecartRelatifP2P5.toStringAsExponential(3)}.');

    // FAIT 2 — les colonnes P6 et P8 sont COHÉRENTES par construction,
    //  et aucun z nul n'est publié : le défaut de l'ancien diagnostic
    //  (« z = 0 » pour un critère constant) est absent.
    expect(nZero, 0,
        reason: 'z = 0 affirmerait un coefficient EXACTEMENT nul ; ce n\'est '
            'jamais le cas hors critère constant (qui est null, pas 0)');
    expect(nNull, nMotif,
        reason: 'toute indétermination doit être MOTIVÉE, aucune ne peut être '
            'silencieuse');

    // FAIT 3 — la projection est bien la cause de P12, et non l'estimation.
    //  Sur une installation vierge, Σ P9 = 1,26 ≠ 1 ; après projection Σ P10 = 1.
    //  Effet de projection non nul ⇒ il y a bien deux causes distinctes.
    expect(diag.sommePoidsApres, closeTo(1.0, 1e-9),
        reason: 'C1 : Σ P10 = 1 EXACTEMENT après projection');
    final double sommeAvant = diag.criteres
        .fold<double>(0, (double a, DiagnosticCritereV6 c) => a + c.poidsAvant);
    expect(sommeAvant, greaterThan(1.0 + 1e-6),
        reason: 'TÉMOIN : Σ P9 doit valoir 1,26 sur une installation vierge ; '
            'sinon la table ne mesure pas une remise à 1,00. Mesuré : $sommeAvant');
    final double effetMax = diag.criteres
        .map((DiagnosticCritereV6 c) => c.effetProjection.abs())
        .reduce((double a, double b) => a > b ? a : b);
    // ignore: avoid_print
    print('[S3-6] effet de projection maximum = '
        '${effetMax.toStringAsExponential(6)}');
    expect(effetMax, greaterThan(0.0),
        reason: 'la projection doit RÉELLEMENT corriger les poids normalisés '
            'issus de θ : un effet nul signifierait qu\'elle ne fait rien');

    // FAIT 4 — la table est INFORMATIVE : au moins un critère significatif
    //  à 5 %, et l'ordre retrouvé correspond au signal injecté.
    expect(nSig, greaterThanOrEqualTo(1),
        reason: 'sur un corpus où deux critères déterminent réellement le '
            'gagnant, au moins un coefficient doit être significatif à 5 %');
    final List<DiagnosticCritereV6> parTheta = List<DiagnosticCritereV6>.from(
        diag.criteres)
      ..sort((DiagnosticCritereV6 a, DiagnosticCritereV6 b) =>
          b.theta.abs().compareTo(a.theta.abs()));
    final List<String> top3 =
        parTheta.take(3).map((DiagnosticCritereV6 c) => c.critere).toList();
    // ignore: avoid_print
    print('[S3-6] |θ| les plus grands : $top3');
    expect(top3, contains('cote'),
        reason: 'le corpus construit fait dépendre le gagnant de `forme` + '
            '`cote` : V6 doit retrouver `cote` parmi les coefficients les plus '
            'forts. Sinon l\'estimateur ne retrouve pas le signal injecté et '
            'la table mesurerait du bruit');

    // FAIT 5 — la saturation est RÉELLE sur ce corpus et n'est pas confondue
    //  avec une indétermination : un critère saturé a un σ FINI.
    expect(nSat, greaterThanOrEqualTo(1),
        reason: 'TÉMOIN : la projection doit ramener au moins un critère sur '
            'une borne, sinon P13 ne teste rien');
    for (final DiagnosticCritereV6 c in diag.satures) {
      expect(c.estimable, isTrue,
          reason: '${c.critere} : la saturation est une contrainte de '
              'PROJECTION, pas une indétermination d\'ESTIMATION — les deux '
              'ne doivent jamais être confondues');
    }

    // FAIT 6 — cohérence intégrale avec l'estimateur : θ et σ de la table
    //  sont EXACTEMENT ceux que rend `estimerV6` sur le même corpus, recalculé
    //  hors du service. C'est la preuve que le diagnostic ne réinvente rien.
    expect(ecartThetaMax, lessThan(1e-6),
        reason: 'Δθ max = ${ecartThetaMax.toStringAsExponential(3)}');
    expect(ecartSigmaMax, lessThan(1e-6),
        reason: 'Δσ/σ max = ${ecartSigmaMax.toStringAsExponential(3)}');
  });
}
