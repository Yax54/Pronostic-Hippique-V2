// ═══════════════════════════════════════════════════════════════════════════
//  G.66 — ANOMALIE 3 : LES SEPT `H` SONT RECALCULÉES À β̂ AVANT PLATT,
//         LE CANDIDAT EST ÉVALUÉ SUR LA PÉRIODE INDÉPENDANTE, ET L'OBJET
//         PUBLIÉ DIT LA VÉRITÉ SUR SA PROPRE COHÉRENCE
//
//  ── LE DÉFAUT QUE CE FICHIER MESURE ───────────────────────────────────────
//
//  `construireCorpusRecalibration` calculait les sept `H` à la température
//  LIVRÉE `kS82BetaFige` (0,0871) — la seule qu'il connaisse, puisqu'il ne
//  sait pas encore quel β̂ sortira de l'estimation. `recalibrer()` ajustait
//  donc les paramètres Platt sur des `H(β₀)`, puis publiait ces paramètres
//  dans le MÊME objet que le β̂ ≠ β₀. Or la décision applique
//  `appliquerRecalage(platt, H(β̂))` : les deux moitiés de la même chaîne ne
//  parlaient pas de la même température, et rien ne le signalait.
//
//  ── CE QUE CE FICHIER EXIGE, ET COMMENT ──────────────────────────────────
//
//  ⚠️ « Un test constatant uniquement la présence d'un import, d'un objet ou
//     d'une provenance textuelle ne constitue pas une preuve suffisante. »
//     Aucune assertion de ce fichier ne relit ce que la fonction vient de
//     produire : chacune confronte une grandeur publiée à une grandeur
//     CALCULÉE INDÉPENDAMMENT ICI, par une chaîne écrite dans ce fichier.
//
//  Les dix contre-épreuves :
//
//    CP-1  Le recalcul est EFFECTIF : les sept `H` à β̂ diffèrent des `H(β₀)`
//          pour la MÊME course, et d'une quantité mesurée.
//    CP-2  Le recalculateur reçoit EXACTEMENT la distribution à β̂, l'effectif
//          réglementaire et les scores figés ; il est appelé une fois par
//          course d'ajustement ; le `y` établi est CONSERVÉ, jamais recopié.
//    CP-3  Les paramètres Platt publiés sont les maxima de vraisemblance des
//          paires `H(β̂)` — gradient quasi nul — et NE LE SONT PAS des paires
//          `H(β₀)` — gradient massif. Un ajustement écrit ici retrouve les
//          paramètres publiés, et ne retrouve pas ceux de `H(β₀)`.
//    CP-4  `ecartApresCandidat` est recalculé à la main, sur les scores figés.
//    CP-5  `ecartApres` — le déclencheur validé — est INCHANGÉ, et c'est lui
//          seul qui arme ; le candidat n'introduit aucune règle d'acceptation.
//    CP-6  Les deux modèles sont comparés sur LES MÊMES OBSERVATIONS : même
//          effectif, même taux observé, même période.
//    CP-7  L'objet réellement persisté et consommé porte `plattSurBetaPublie`
//          vrai, survit à l'aller-retour JSON et au magasin, et la table
//          SERVIE est bien la réestimée.
//    CP-8  Sans effectif réglementaire, la recalibration REFUSE
//          (`pairesNonRecalculables`) et le dernier état valide survit.
//    CP-9  ★ POINT DE VIGILANCE : un blob ANTÉRIEUR à G.66 n'a pas le champ.
//          Son absence ne certifie RIEN : `initiale_fable` ⇒ vrai (le β livré
//          EST le β publié), `reestimee` ⇒ faux, et la table livrée est servie
//          avec un motif nommé — sans rien effacer.
//    CP-10 NON-VACUITÉ : sans recalculateur l'objet publie `false` (le drapeau
//          n'est pas une constante), et le critère de CP-3 est violé d'un
//          facteur mesuré par le comportement d'avant G.66.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/recalibration_dynamique_store.dart';
import 'package:pronostic_hippique/services/recherche/calibration_probabilites.dart'
    show kS82BetaFige, probabilitesVictoireEchelle;
import 'package:pronostic_hippique/services/recherche/probabilites_pari_ia.dart'
    show ProbabilitesPariIa, probabilitesPourPari;
// ⚠️ Import de TEST uniquement : la garde R-13.1 ne porte que sur `lib/`.
import 'package:pronostic_hippique/services/recherche/raccordement_seuils_d4.dart'
    show TableServie, servirTableDecisionnelle;
import 'package:pronostic_hippique/services/recherche/recalibration_dynamique.dart';
import 'package:pronostic_hippique/services/service_recalibration_dynamique.dart';

const double kTol = 1e-12;

/// L'effectif réglementaire du corpus : un champ de 8 partants.
const int kNbPartants = 8;

// ───────────────────────────────────────────────────────────────────────────
//  CORPUS — REPRIS À L'IDENTIQUE DU HARNAIS §8.4 (R-4.7) ET DE G.49/G.65
//
//  ⚠️ 2 400 courses sur 120 journées, favori annoncé à 0,30 et gagnant à
//     12,5 % : c'est le corpus sur lequel il est MESURÉ que β baisse
//     (0,006198 contre 0,0871 livré) et que le déclencheur s'arme. C'est la
//     condition pour que « H(β̂) ≠ H(β₀) » mesure l'écart des données et non
//     un artefact de montage.
// ───────────────────────────────────────────────────────────────────────────

Map<String, double> _probs(int n, double pFavori) {
  final double reste = 1.0 - pFavori;
  final Map<String, double> out = <String, double>{'1': pFavori};
  final double part = n > 1 ? reste / (n - 1) : 0.0;
  for (int i = 2; i <= n; i++) {
    out['$i'] = part;
  }
  return out;
}

/// Les scores bruts V6 qui produisent EXACTEMENT [probs] à [beta] :
/// `softmax(β₀·s)ᵢ = pᵢ` ⟺ `sᵢ = ln(pᵢ)/β₀` (à une constante près).
Map<String, double> _scoresBrutsPour(
  Map<String, double> probs, {
  double beta = kS82BetaFige,
}) =>
    <String, double>{
      for (final MapEntry<String, double> e in probs.entries)
        if (e.value > 0.0) e.key: math.log(e.value) / beta,
    };

Map<String, PaireCalibration> _pairesDesEvenements(
  Map<String, double> probs,
  String gagnant,
  int graine,
) {
  final List<String> cles = probs.keys.toList()..sort();
  final double pPremier = probs[cles.first]!;
  final bool premierGagne = cles.first == gagnant;
  final double pPlace = (pPremier + 0.35).clamp(0.01, 0.95);
  final double pCouple = (pPremier * 0.75).clamp(0.01, 0.95);
  final double pCouplePlace = (pPlace * 0.90).clamp(0.01, 0.95);
  double tirage(int decalage) =>
      ((graine * 0.6180339887498949) + decalage * 0.37) % 1.0;

  return <String, PaireCalibration>{
    'simple_gagnant': PaireCalibration(h: pPremier, y: premierGagne ? 1 : 0),
    'simple_place_gp': PaireCalibration(
        h: pPlace, y: (premierGagne || tirage(0) < pPlace - pPremier) ? 1 : 0),
    'couple_gagnant':
        PaireCalibration(h: pCouple, y: tirage(1) < pCouple ? 1 : 0),
    'couple_place':
        PaireCalibration(h: pCouplePlace, y: tirage(2) < pCouplePlace ? 1 : 0),
    'tierce_critere': PaireCalibration(
        h: (pPremier * 0.55).clamp(0.01, 0.95),
        y: tirage(3) < (pPremier * 0.55).clamp(0.01, 0.95) ? 1 : 0),
    'trio_reel': PaireCalibration(
        h: (pPremier * 0.40).clamp(0.01, 0.95),
        y: tirage(4) < (pPremier * 0.40).clamp(0.01, 0.95) ? 1 : 0),
    'quarte_plus_critere': PaireCalibration(
        h: (pPremier * 0.30).clamp(0.01, 0.95),
        y: tirage(5) < (pPremier * 0.30).clamp(0.01, 0.95) ? 1 : 0),
  };
}

List<CourseCalibrable> _corpus({
  required int nb,
  required int jours,
  required double pFavori,
  required double tauxFavori,
  int nbPartants = kNbPartants,
}) {
  final DateTime base = DateTime.utc(2026, 1, 1);
  final List<CourseCalibrable> out = <CourseCalibrable>[];
  final int periode = tauxFavori > 0 ? (1.0 / tauxFavori).round() : 0;
  for (int i = 0; i < nb; i++) {
    final DateTime d = base.add(Duration(days: i % jours));
    final bool favoriGagne = periode > 0 && (i % periode) == 0;
    final double variation =
        0.75 + 0.5 * (((i + 1) * 0.7548776662466927) % 1.0);
    final Map<String, double> probs = _probs(8, pFavori * variation);
    final String gagnant = favoriGagne ? '1' : '2';
    out.add(CourseCalibrable(
      date: d,
      probabilites: probs,
      scoresBruts: _scoresBrutsPour(probs),
      gagnant: gagnant,
      nbPartants: nbPartants,
      paires: _pairesDesEvenements(probs, gagnant, i),
    ));
  }
  return out;
}

/// Le corpus de référence : 2 400 courses, 120 journées, R-4.7.
List<CourseCalibrable> _corpusSurconfiant({int nbPartants = kNbPartants}) =>
    _corpus(
        nb: 2400,
        jours: 120,
        pFavori: 0.30,
        tauxFavori: 0.125,
        nbPartants: nbPartants);

/// Les 19 pondérations, construites ICI indépendamment.
Map<String, double> _ponderations() {
  const List<String> cles = <String>[
    'forme', 'gains', 'record', 'cote', 'constance', 'victoires', 'discipline',
    'distSpec', 'jockey', 'repos', 'hippo', 'entraineur', 'elo', 'terrain',
    'divergence', 'poidsRel', 'progression', 'mouvCote', 'placeDepart',
  ];
  final double base = 1.0 / cles.length;
  return <String, double>{for (final String c in cles) c: base};
}

// ───────────────────────────────────────────────────────────────────────────
//  CHAÎNE INDÉPENDANTE — LES SEPT `H` RECALCULÉES ICI
//
//  ⚠️ Elle ne réutilise AUCUN code privé du service : elle appelle les modules
//     PUBLICS (`selectionIaParScore`, `probabilitesVictoireEchelle`,
//     `probabilitesPourPari`) et applique elle-même la règle G.65 sur la
//     grandeur à lire. C'est ce qui rend CP-1 et CP-3 non circulaires.
// ───────────────────────────────────────────────────────────────────────────

const Map<String, String> kTypePari = <String, String>{
  'simple_gagnant': 'Simple Gagnant',
  'simple_place_gp': 'Simple Placé',
  'couple_gagnant': 'Couplé Gagnant',
  'couple_place': 'Couplé Placé',
  'tierce_critere': 'Tiercé',
  'trio_reel': 'Tiercé',
  'quarte_plus_critere': 'Quarté+',
};

const Map<String, int> kCombien = <String, int>{
  'simple_gagnant': 1,
  'simple_place_gp': 1,
  'couple_gagnant': 2,
  'couple_place': 2,
  'tierce_critere': 3,
  'trio_reel': 3,
  'quarte_plus_critere': 4,
};

/// Le `H` d'un événement pour une distribution donnée, OU `null`.
///
/// ⚠️ `trio_reel` lit `probabiliteReussitePari` (règle de la CATÉGORIE jouée,
///    N2) ; les six autres `probabiliteReussitePronostic` (convention de
///    l'application). C'est la distinction G.65, appliquée ici à la main.
double? _hIndependant({
  required Map<String, double> probs,
  required String evenement,
  required List<String> numeros,
}) {
  final ProbabilitesPariIa r = probabilitesPourPari(
    typePari: kTypePari[evenement]!,
    numeros: numeros,
    probabilitesVictoireBrutes: probs,
    nbPartants: kNbPartants,
  );
  if (!r.exploitable) return null;
  final double h = evenement == 'trio_reel'
      ? r.probabiliteReussitePari
      : r.probabiliteReussitePronostic;
  return (h.isFinite && h > 0.0 && h < 1.0) ? h : null;
}

/// Les paires `(H, y)` des sept événements sur [courses], à la température
/// [beta] — reconstruites intégralement dans ce fichier.
///
/// `y` est repris de la paire ÉTABLIE de la course : il vient de l'arrivée
/// officielle et ne dépend pas de β. On ne le recalcule donc pas.
Map<String, List<PaireCalibration>> _pairesIndependantes({
  required List<CourseCalibrable> courses,
  required double beta,
}) {
  final Map<String, List<PaireCalibration>> out =
      <String, List<PaireCalibration>>{
    for (final String e in kEvenementsCalibres) e: <PaireCalibration>[],
  };
  for (int i = 0; i < courses.length; i++) {
    final CourseCalibrable c = courses[i];
    final Map<String, double> probs =
        probabilitesVictoireEchelle(c.scoresBruts, beta: beta);
    if (probs.length < 2) continue;
    for (final String e in kEvenementsCalibres) {
      final PaireCalibration? etablie = c.paires[e];
      if (etablie == null) continue;
      final List<String> numeros = selectionIaParScore(c.scoresBruts, kCombien[e]!);
      if (numeros.length != kCombien[e]) continue;
      final double? h = _hIndependant(
          probs: probs, evenement: e, numeros: numeros);
      if (h == null) continue;
      out[e]!.add(PaireCalibration(h: h, y: etablie.y));
    }
  }
  return out;
}

// ───────────────────────────────────────────────────────────────────────────
//  VRAISEMBLANCE DE PLATT — GRADIENT ÉCRIT ICI, SANS PARTAGE DE CODE
// ───────────────────────────────────────────────────────────────────────────

double _sigmoide(double z) => 1.0 / (1.0 + math.exp(-z));
double _logit(double p) => math.log(p / (1.0 - p));

/// Le gradient de la log-vraisemblance `Σ [y·z − log(1+eᶻ)]`, `z = a + b·x`,
/// aux paramètres ([ordonnee], [pente]).
///
/// ⚠️ Au maximum de vraisemblance, ce gradient est NUL. Le mesurer est donc un
///    témoin direct de « ces paramètres ont été ajustés SUR CES PAIRES ».
List<double> _gradientPlatt(
  List<PaireCalibration> paires,
  double ordonnee,
  double pente,
) {
  double g0 = 0.0, g1 = 0.0;
  for (final PaireCalibration p in paires) {
    if (!p.estValide) continue;
    final double x = _logit(p.h);
    final double s = _sigmoide(ordonnee + pente * x);
    g0 += (p.y - s);
    g1 += (p.y - s) * x;
  }
  return <double>[g0, g1];
}

/// Ajustement de Platt INDÉPENDANT : Newton amorti sur la log-vraisemblance.
///
/// Écrit dans ce fichier pour ne rien partager avec `ajusterPlatt` : c'est ce
/// qui permet d'affirmer « un second ajustement retrouve les paramètres
/// publiés » sans relire le résultat du premier.
List<double>? _plattIndependant(List<PaireCalibration> paires) {
  final List<PaireCalibration> v =
      paires.where((PaireCalibration p) => p.estValide).toList();
  if (v.length < 2) return null;

  double vraisemblance(double a, double b) {
    double ll = 0.0;
    for (final PaireCalibration p in v) {
      final double z = a + b * _logit(p.h);
      ll += p.y == 1
          ? -math.log(1.0 + math.exp(-z))
          : -math.log(1.0 + math.exp(z));
    }
    return ll;
  }

  double a = 0.0, b = 1.0;
  double courant = vraisemblance(a, b);
  for (int it = 0; it < 4000; it++) {
    final List<double> g = _gradientPlatt(v, a, b);
    if (g[0].abs() + g[1].abs() < 1e-13) break;
    double h00 = 0.0, h01 = 0.0, h11 = 0.0;
    for (final PaireCalibration p in v) {
      final double x = _logit(p.h);
      final double s = _sigmoide(a + b * x);
      final double w = s * (1.0 - s);
      h00 += w;
      h01 += w * x;
      h11 += w * x * x;
    }
    final double det = h00 * h11 - h01 * h01;
    if (!det.isFinite || det.abs() < 1e-18) return null;
    final double da = (h11 * g[0] - h01 * g[1]) / det;
    final double db = (h00 * g[1] - h01 * g[0]) / det;
    double pas = 1.0;
    bool accepte = false;
    for (int k = 0; k < 60; k++) {
      final double na = a + da * pas;
      final double nb = b + db * pas;
      final double val = vraisemblance(na, nb);
      if (val.isFinite && val >= courant) {
        a = na;
        b = nb;
        courant = val;
        accepte = true;
        break;
      }
      pas *= 0.5;
    }
    if (!accepte) break;
  }
  return <double>[a, b];
}

// ───────────────────────────────────────────────────────────────────────────
//  ÉCART PRÉVU/OBSERVÉ DU PREMIER — CALCULÉ À LA MAIN
// ───────────────────────────────────────────────────────────────────────────

/// Les observations « premier » d'un modèle dont les distributions sont
/// [distributionDe] : départage sur la PLUS PETITE clé numérique, comme la
/// règle du module — mais la règle est écrite ici.
List<ObservationPremier> _observations(
  List<CourseCalibrable> courses,
  Map<String, double> Function(CourseCalibrable) distributionDe,
) {
  final List<ObservationPremier> out = <ObservationPremier>[];
  for (final CourseCalibrable c in courses) {
    final Map<String, double> probs = distributionDe(c);
    if (probs.length < 2 || !probs.containsKey(c.gagnant)) continue;
    final List<String> cles = probs.keys.toList()..sort();
    String meilleur = cles.first;
    double maxi = probs[cles.first]!;
    for (final String k in cles.skip(1)) {
      if (probs[k]! > maxi) {
        maxi = probs[k]!;
        meilleur = k;
      }
    }
    out.add(ObservationPremier(
      date: c.date,
      premierPrevu: maxi,
      premierGagnant: meilleur == c.gagnant,
    ));
  }
  return out;
}

/// L'écart calculé À LA MAIN : moyenne des prévus, taux observé, et
/// `ET = 0,45/√n`, `seuil = 2·ET` (D2). Aucun appel à `ecartPremier`.
Map<String, double> _ecartALaMain(List<ObservationPremier> obs) {
  final int n = obs.length;
  double somme = 0.0;
  int gagnants = 0;
  for (final ObservationPremier o in obs) {
    somme += o.premierPrevu;
    if (o.premierGagnant) gagnants++;
  }
  final double prevu = somme / n;
  final double observe = gagnants / n;
  final double et = 0.45 / math.sqrt(n);
  return <String, double>{
    'nbCourses': n.toDouble(),
    'prevu': prevu,
    'observe': observe,
    'ecart': prevu - observe,
    'erreurType': et,
    'seuil': 2.0 * et,
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ═══════════════════════════════════════════════════════════════════════
  //  MONTAGE UNIQUE — LA RECALIBRATION DE PRODUCTION, MESURÉE UNE FOIS
  //
  //  ⚠️ `setUpAll` et non `setUp` : les 2 400 courses et le recalcul des sept
  //     `H` à deux températures coûtent cher, et les dix contre-épreuves
  //     portent sur LE MÊME objet — c'est la condition pour qu'elles se
  //     comparent entre elles.
  // ═══════════════════════════════════════════════════════════════════════

  late List<CourseCalibrable> corpus;
  late ObjetCalibrationDate objet;
  late BilanRecalibration bilan;
  late List<CourseCalibrable> ajustement;
  late List<CourseCalibrable> evaluation;
  late Map<String, List<PaireCalibration>> pairesHat;
  late Map<String, List<PaireCalibration>> pairesZero;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    corpus = _corpusSurconfiant();
    final MagasinCalibration magasin = await MagasinCalibration.ouvrir();
    bilan = await executerRecalibration(
      courses: corpus,
      ponderations: _ponderations(),
      magasin: magasin,
    );
    expect(bilan.resultat, isNotNull,
        reason: 'la production doit avoir statué : ${bilan.libelle}');
    expect(bilan.resultat!.estReussie, isTrue,
        reason: '${bilan.resultat!.motif} — ${bilan.resultat!.detail}');
    objet = bilan.resultat!.objet!;
    final DateTime rupture = objet.dateRupture!;
    ajustement = <CourseCalibrable>[
      for (final CourseCalibrable c in corpus)
        if (c.date.isBefore(rupture)) c,
    ];
    evaluation = <CourseCalibrable>[
      for (final CourseCalibrable c in corpus)
        if (!c.date.isBefore(rupture)) c,
    ];
    pairesHat =
        _pairesIndependantes(courses: ajustement, beta: objet.parametres.beta);
    pairesZero =
        _pairesIndependantes(courses: ajustement, beta: kS82BetaFige);
    // ignore: avoid_print
    print('[G66][CP] betaHat=${objet.parametres.beta} (livre=$kS82BetaFige) '
        'ajust=${objet.nbCoursesAjustement} eval=${objet.nbCoursesEvaluation} '
        'plattSurBetaPublie=${objet.plattSurBetaPublie} '
        'ecartApres=${objet.ecartApres?.ecart} '
        'ecartApresCandidat=${objet.ecartApresCandidat?.ecart}');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  CP-1 — LE RECALCUL EST EFFECTIF : LES SEPT `H` À β̂ NE SONT PAS CELLES
  //         DE β₀, POUR LA MÊME COURSE
  // ═══════════════════════════════════════════════════════════════════════
  group('CP-1 — recalcul effectif des sept H à β̂', () {
    test('CP-1.a — β̂ ≠ β₀ : la température retenue n\'est pas la livrée', () {
      expect(objet.parametres.beta, isNot(closeTo(kS82BetaFige, 1e-9)),
          reason: 'sur ce corpus, β̂ doit DIFFÉRER du β livré, sinon la '
              'recalibration ne distinguerait rien');
      expect(objet.parametres.beta, lessThan(kS82BetaFige),
          reason: 'R-4.7 : le modèle est surconfiant, β̂ BAISSE');
      expect(objet.parametres.beta, greaterThan(0.0),
          reason: 'β doit rester une température valide');
    });

    test('CP-1.b — les sept H diffèrent entre β̂ et β₀ sur la MÊME course', () {
      final CourseCalibrable c = ajustement.first;
      final Map<String, double> pHat =
          probabilitesVictoireEchelle(c.scoresBruts, beta: objet.parametres.beta);
      final Map<String, double> pZero =
          probabilitesVictoireEchelle(c.scoresBruts, beta: kS82BetaFige);

      // Témoin de non-confusion des deux distributions.
      expect(pHat['1']!, isNot(closeTo(pZero['1']!, 1e-6)),
          reason: 'les deux températures doivent produire des distributions '
              'distinctes : ${pHat['1']} contre ${pZero['1']}');

      final Map<String, double> ecarts = <String, double>{};
      for (final String e in kEvenementsCalibres) {
        final List<String> numeros =
            selectionIaParScore(c.scoresBruts, kCombien[e]!);
        final double? hHat =
            _hIndependant(probs: pHat, evenement: e, numeros: numeros);
        final double? hZero =
            _hIndependant(probs: pZero, evenement: e, numeros: numeros);
        expect(hHat, isNotNull, reason: '$e : H(β̂) doit être publiable');
        expect(hZero, isNotNull, reason: '$e : H(β₀) doit être publiable');
        ecarts[e] = (hHat! - hZero!).abs();
        expect(ecarts[e], greaterThan(1e-4),
            reason: '$e : les deux H doivent DIFFÉRER. Mesuré : '
                'H(β̂)=$hHat, H(β₀)=$hZero, écart=${ecarts[e]}');
      }
      // ignore: avoid_print
      print('[G66][CP-1] écarts |H(β̂)−H(β₀)| : $ecarts');
    });

    test('CP-1.c — le même écart existe sur TOUT l\'ajustement, pas sur un cas',
        () {
      // Témoin d'échelle : pour chaque événement, la moyenne des |H(β̂) − H(β₀)|
      // sur les 1 200 courses d'ajustement est strictement positive et
      // significative. Un « recalcul » qui ne toucherait qu'une course
      // passerait CP-1.b mais échouerait ici.
      for (final String e in kEvenementsCalibres) {
        final List<PaireCalibration> a = pairesHat[e]!;
        final List<PaireCalibration> b = pairesZero[e]!;
        expect(a.length, greaterThan(1000),
            reason: '$e : l\'ajustement doit porter sur un effectif réel');
        expect(a.length, b.length,
            reason: '$e : les deux températures doivent porter sur les MÊMES '
                'courses — sinon la comparaison mélangerait deux échantillons');
        double somme = 0.0;
        int differents = 0;
        for (int i = 0; i < a.length; i++) {
          final double d = (a[i].h - b[i].h).abs();
          somme += d;
          if (d > 1e-9) differents++;
        }
        final double moyenne = somme / a.length;
        expect(differents, equals(a.length),
            reason: '$e : CHAQUE course doit avoir une H différente à β̂ — '
                '$differents/${a.length} seulement');
        expect(moyenne, greaterThan(1e-4),
            reason: '$e : l\'écart moyen doit être mesurable ($moyenne)');
      }
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  CP-2 — LE RECALCULATEUR REÇOIT LA BONNE GRANDEUR, ET SON `y` EST
  //         CONSERVÉ, JAMAIS RECOPIÉ
  // ═══════════════════════════════════════════════════════════════════════
  group('CP-2 — le recalculateur est appelé avec la distribution à β̂', () {
    test('CP-2.a — la distribution reçue est EXACTEMENT celle de β̂', () async {
      // On fournit notre PROPRE recalculateur et on observe ce qu'il reçoit :
      // c'est la seule façon de mesurer, sans lire le source, que le moteur
      // transmet bien la température qu'il vient d'estimer.
      final List<Map<String, double>> recues = <Map<String, double>>[];
      final List<int> effectifs = <int>[];
      final List<Map<String, PaireCalibration>> etablies =
          <Map<String, PaireCalibration>>[];

      final ResultatRecalibration r = recalibrer(
        courses: corpus,
        ponderations: _ponderations(),
        recalculateurPaires: ({
          required Map<String, double> probabilites,
          required Map<String, double> scores,
          required Map<String, PaireCalibration> pairesEtablies,
          required int nbPartants,
        }) {
          recues.add(probabilites);
          effectifs.add(nbPartants);
          etablies.add(pairesEtablies);
          // On ne rend AUCUNE paire : `recalibrer` doit alors REFUSER plutôt
          // que de fabriquer un ajustement. C'est ce que mesure CP-2.a.
          return null;
        },
      );
      // Le recalculateur ci-dessus rend un dictionnaire vide : `recalibrer`
      // doit REFUSER plutôt que d'inventer. C'est la première chose mesurée.
      expect(r.estReussie, isFalse,
          reason: 'un recalculateur qui ne rend rien doit faire REFUSER, '
              'jamais produire des paramètres sur des paires inventées');
      expect(r.motif, MotifRefusRecalibration.pairesNonRecalculables);

      // ① Le recalculateur a été appelé une fois par course d'ajustement.
      expect(recues.length, objet.nbCoursesAjustement,
          reason: 'le recalcul doit porter sur CHAQUE course d\'ajustement : '
              '${recues.length} appel(s) pour ${objet.nbCoursesAjustement}');
      // ② L'effectif transmis est l'effectif réglementaire de la course.
      expect(effectifs.every((int e) => e == kNbPartants), isTrue,
          reason: 'les places payées et les combinatoires dépendent de '
              'l\'effectif : il doit être transmis intact');
      // ③ Les paires établies sont transmises (le `y` vient d'elles).
      expect(etablies.every((Map<String, PaireCalibration> m) => m.isNotEmpty),
          isTrue,
          reason: 'les `y` établis doivent être transmis, jamais recalculés');
      // ④ La distribution reçue est celle de β̂, au chiffre près.
      final CourseCalibrable c0 = ajustement.first;
      final Map<String, double> attendu =
          probabilitesVictoireEchelle(c0.scoresBruts, beta: objet.parametres.beta);
      expect(recues.first.length, attendu.length);
      for (final String k in attendu.keys) {
        expect(recues.first[k], closeTo(attendu[k]!, kTol),
            reason: 'la distribution transmise doit être celle de β̂ pour le '
                'cheval $k');
      }
      // Et elle n'est PAS celle de β₀.
      final Map<String, double> zero =
          probabilitesVictoireEchelle(c0.scoresBruts, beta: kS82BetaFige);
      expect(recues.first['1']!, isNot(closeTo(zero['1']!, 1e-6)),
          reason: 'témoin de non-vacuité : la distribution reçue n\'est pas '
              'celle de la température livrée');
    });

    test('CP-2.b — les `y` établies sont CONSERVÉES par le recalcul', () {
      // Le recalcul ne touche que le `H`. On le mesure en comparant, événement
      // par événement, la suite des `y` avant et après.
      for (final String e in kEvenementsCalibres) {
        final List<int> avant = <int>[
          for (final CourseCalibrable c in ajustement)
            if (c.paires[e] != null) c.paires[e]!.y,
        ];
        final List<int> apres = <int>[
          for (final PaireCalibration p in pairesHat[e]!) p.y,
        ];
        expect(apres.length, avant.length,
            reason: '$e : le recalcul ne doit ni ajouter ni retirer de paire');
        for (int i = 0; i < avant.length; i++) {
          expect(apres[i], avant[i],
              reason: '$e : le `y` de la course $i a été ALTÉRÉ — il vient de '
                  'l\'arrivée officielle et ne dépend pas de β');
        }
        // Témoin de non-vacuité : les `y` ne sont pas constants, donc
        // l'égalité ci-dessus n'est pas une trivialité.
        expect(avant.toSet().length, 2,
            reason: '$e : les issues doivent varier, sinon la pente Platt '
                'n\'est pas identifiable');
      }
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  CP-3 — LES PARAMÈTRES PLATT PUBLIÉS SONT LES MLE DES PAIRES `H(β̂)`
  // ═══════════════════════════════════════════════════════════════════════
  group('CP-3 — Platt ajusté sur les nouvelles probabilités', () {
    test('CP-3.a — gradient NUL aux paramètres publiés, sur les paires H(β̂)',
        () {
      for (final String e in kEvenementsCalibres) {
        final Platt p = objet.parametres.platt[e]!;
        final List<double> g = _gradientPlatt(
            pairesHat[e]!, p.ordonnee, p.pente);
        expect(g[0].abs(), lessThan(1e-6),
            reason: '$e : au MLE, ∂ℓ/∂a = 0. Mesuré : ${g[0]}');
        expect(g[1].abs(), lessThan(1e-6),
            reason: '$e : au MLE, ∂ℓ/∂b = 0. Mesuré : ${g[1]}');
      }
    });

    test('CP-3.b — le MÊME gradient sur les paires H(β₀) est MASSIF', () {
      // C'est la contre-épreuve du défaut : si Platt avait été ajusté sur les
      // H(β₀), les paramètres publiés ne seraient pas stationnaires pour ces
      // paires-là. On mesure l'écart, on ne l'affirme pas.
      double pire = 0.0;
      for (final String e in kEvenementsCalibres) {
        final Platt p = objet.parametres.platt[e]!;
        final List<double> g = _gradientPlatt(
            pairesZero[e]!, p.ordonnee, p.pente);
        final double norme = g[0].abs() + g[1].abs();
        if (norme > pire) pire = norme;
        expect(norme, greaterThan(100.0),
            reason: '$e : sur les paires H(β₀), les paramètres publiés NE SONT '
                'PAS stationnaires. Mesuré : ${g[0]} / ${g[1]}');
      }
      // ignore: avoid_print
      print('[G66][CP-3] gradient maximal sur H(β₀) : $pire');
    });

    test('CP-3.c — un ajustement écrit ICI retrouve les paramètres publiés', () {
      for (final String e in kEvenementsCalibres) {
        final Platt publie = objet.parametres.platt[e]!;
        final List<double>? fit = _plattIndependant(pairesHat[e]!);
        expect(fit, isNotNull, reason: '$e : l\'ajustement doit converger');
        // Tolérance RELATIVE : l'ordonnée peut valoir 66 (couple/trio) et
        // l'échelle du problème varie d'un événement à l'autre.
        final double tolA = 1e-3 * (1.0 + publie.ordonnee.abs());
        final double tolB = 1e-3 * (1.0 + publie.pente.abs());
        expect(fit![0], closeTo(publie.ordonnee, tolA),
            reason: '$e : ordonnée publiée ${publie.ordonnee} contre '
                'ajustement indépendant ${fit[0]}');
        expect(fit[1], closeTo(publie.pente, tolB),
            reason: '$e : pente publiée ${publie.pente} contre '
                'ajustement indépendant ${fit[1]}');
      }
    });

    test('CP-3.d — l\'ajustement sur H(β₀) rend des paramètres TRÈS différents',
        () {
      // Non-vacuité : le critère de CP-3.c discrimine bien les deux montages.
      int tresDifferents = 0;
      for (final String e in kEvenementsCalibres) {
        final Platt publie = objet.parametres.platt[e]!;
        final List<double>? fitZero = _plattIndependant(pairesZero[e]!);
        expect(fitZero, isNotNull);
        final double ecartA = (fitZero![0] - publie.ordonnee).abs();
        final double ecartB = (fitZero[1] - publie.pente).abs();
        if (ecartA > 1.0 || ecartB > 0.05) tresDifferents++;
      }
      expect(tresDifferents, equals(kEvenementsCalibres.length),
          reason: 'les paramètres ajustés sur H(β₀) doivent différer des '
              'publiés pour LES SEPT événements : $tresDifferents/${kEvenementsCalibres.length}');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  CP-4 — L'ÉVALUATION DU MODÈLE CANDIDAT SUR LA PÉRIODE INDÉPENDANTE
  // ═══════════════════════════════════════════════════════════════════════
  group('CP-4 — le candidat est évalué sur la période indépendante', () {
    test('CP-4.a — `ecartApresCandidat` est publié et non nul', () {
      expect(objet.ecartApresCandidat, isNotNull,
          reason: 'l\'objet doit porter l\'écart du candidat : sans lui, la '
              'comparaison des modèles serait impossible');
      expect(objet.ecartApresCandidat!.nbCourses,
          equals(objet.nbCoursesEvaluation),
          reason: 'le candidat doit être évalué sur TOUTE la période '
              'd\'évaluation');
      expect(objet.ecartApresCandidat!.nbCourses, evaluation.length,
          reason: 'compté ici sur la partition recalculée indépendamment');
    });

    test('CP-4.b — sa valeur est retrouvée par un calcul fait À LA MAIN', () {
      final List<ObservationPremier> obs = _observations(evaluation,
          (CourseCalibrable c) {
        return probabilitesVictoireEchelle(c.scoresBruts,
            beta: objet.parametres.beta);
      });
      expect(obs.length, objet.ecartApresCandidat!.nbCourses,
          reason: 'les observations reconstruites doivent être les MÊMES');
      final Map<String, double> m = _ecartALaMain(obs);
      final EcartPremier publie = objet.ecartApresCandidat!;

      expect(publie.premierPrevuMoyen, closeTo(m['prevu']!, 1e-9),
          reason: 'prévu publié ${publie.premierPrevuMoyen} contre '
              '${m['prevu']}');
      expect(publie.premierObserve, closeTo(m['observe']!, 1e-9),
          reason: 'observé publié ${publie.premierObserve} contre '
              '${m['observe']}');
      expect(publie.ecart, closeTo(m['ecart']!, 1e-9),
          reason: 'écart publié ${publie.ecart} contre ${m['ecart']}');
      expect(publie.erreurType, closeTo(m['erreurType']!, 1e-15),
          reason: 'D2 : ET = 0,45/√n');
      expect(publie.seuil, closeTo(m['seuil']!, 1e-15),
          reason: 'D2 : seuil = 2·ET');
      // ignore: avoid_print
      print('[G66][CP-4] candidat : prévu=${publie.premierPrevuMoyen} '
          'observé=${publie.premierObserve} écart=${publie.ecart} '
          'ET=${publie.erreurType} seuil=${publie.seuil}');
    });

    test('CP-4.c — le candidat n\'est pas le modèle courant', () {
      expect(objet.ecartApresCandidat!.ecart,
          isNot(closeTo(objet.ecartApres!.ecart, 1e-6)),
          reason: 'si les deux écarts étaient égaux, la mesure ne '
              'distinguerait pas les deux modèles');
      expect((objet.ecartApresCandidat!.ecart - objet.ecartApres!.ecart).abs(),
          greaterThan(0.01),
          reason: 'l\'écart entre les deux modèles doit être mesurable');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  CP-5 — LE DÉCLENCHEUR VALIDÉ N'EST PAS TOUCHÉ, ET LUI SEUL ARME
  // ═══════════════════════════════════════════════════════════════════════
  group('CP-5 — `ecartApres` inchangé, déclencheur porté par lui seul', () {
    test('CP-5.a — `ecartApres` est retrouvé par le calcul à la main', () {
      final List<ObservationPremier> obs = _observations(evaluation,
          (CourseCalibrable c) => c.probabilites);
      final Map<String, double> m = _ecartALaMain(obs);
      final EcartPremier publie = objet.ecartApres!;
      expect(publie.nbCourses, m['nbCourses']!.toInt());
      expect(publie.premierPrevuMoyen, closeTo(m['prevu']!, 1e-9),
          reason: 'prévu ${publie.premierPrevuMoyen} contre ${m['prevu']}');
      expect(publie.premierObserve, closeTo(m['observe']!, 1e-9));
      expect(publie.ecart, closeTo(m['ecart']!, 1e-9));
      expect(publie.erreurType, closeTo(m['erreurType']!, 1e-15));
    });

    test('CP-5.b — `declencheurArme` est celui de `ecartApres`, pas du candidat',
        () {
      expect(objet.declencheurArme, objet.ecartApres!.declencheurArme,
          reason: 'la seule règle d\'acceptation reste le déclencheur validé');
      expect(objet.declencheurArme, isTrue,
          reason: 'sur ce corpus R-4.7, le déclencheur doit être ARMÉ : '
              'sinon la persistance n\'aurait pas lieu et la mesure serait '
              'vide');
      // Le candidat, lui, n'arme pas sur ce corpus : les deux lectures sont
      // bien distinctes, et c'est celle de `ecartApres` qui gouverne.
      expect(objet.ecartApresCandidat!.declencheurArme, isFalse,
          reason: 'value=${objet.ecartApresCandidat!.ecart} '
              'seuil=${objet.ecartApresCandidat!.seuil}');
      expect(bilan.persistee, isTrue,
          reason: 'la persistance doit avoir eu lieu, donc le déclencheur de '
              '`ecartApres` a bien gouverné');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  CP-6 — LES DEUX MODÈLES SONT COMPARÉS SUR LES MÊMES OBSERVATIONS
  // ═══════════════════════════════════════════════════════════════════════
  group('CP-6 — comparaison sur les mêmes observations', () {
    test('CP-6.a — même effectif, même période, même taux observé', () {
      final EcartPremier courant = objet.ecartApres!;
      final EcartPremier candidat = objet.ecartApresCandidat!;

      expect(candidat.nbCourses, equals(courant.nbCourses),
          reason: 'les deux modèles doivent porter sur le MÊME nombre de '
              'courses : ${courant.nbCourses} contre ${candidat.nbCourses}');
      expect(candidat.nbCourses, equals(evaluation.length),
          reason: 'et ce nombre est celui de la période postérieure à la '
              'rupture');
      // Le taux OBSERVÉ ne dépend pas du modèle : s'il diffère, c'est que les
      // deux écarts ne portent pas sur les mêmes courses.
      expect(candidat.premierObserve, closeTo(courant.premierObserve, 1e-12),
          reason: 'le taux observé est une propriété des DONNÉES : '
              '${courant.premierObserve} contre ${candidat.premierObserve}');
      // Même erreur-type, donc même effectif (D2, seuil complet 0,9/√n).
      expect(candidat.erreurType, closeTo(courant.erreurType, 1e-15),
          reason: 'même effectif ⇒ même erreur-type');
      // Les prévus, eux, DOIVENT différer : c'est le modèle qui change.
      expect(candidat.premierPrevuMoyen,
          isNot(closeTo(courant.premierPrevuMoyen, 1e-6)),
          reason: 'les prévus doivent différer, sinon les deux modèles sont '
              'le même');
    });

    test('CP-6.b — la partition est bien celle de la rupture publiée', () {
      // Témoin de non-chevauchement : somme des parts = effectif total, et
      // aucune course des deux côtés.
      expect(ajustement.length + evaluation.length, corpus.length,
          reason: '${ajustement.length} + ${evaluation.length} ≠ '
              '${corpus.length}');
      expect(
          ajustement
              .any((CourseCalibrable c) => !c.date.isBefore(objet.dateRupture!)),
          isFalse,
          reason: 'aucune course d\'ajustement ne doit être postérieure à la '
              'rupture');
      expect(
          evaluation
              .any((CourseCalibrable c) => c.date.isBefore(objet.dateRupture!)),
          isFalse,
          reason: 'aucune course d\'évaluation ne doit être antérieure à la '
              'rupture');
      expect(objet.nbCoursesAjustement, ajustement.length);
      expect(objet.nbCoursesEvaluation, evaluation.length);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  CP-7 — L'OBJET PERSISTÉ ET CONSOMMÉ EST COHÉRENT
  // ═══════════════════════════════════════════════════════════════════════
  group('CP-7 — cohérence de l\'objet persisté et consommé', () {
    test('CP-7.a — la production publie `plattSurBetaPublie` vrai et il survit '
        'au JSON', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final MagasinCalibration magasin = await MagasinCalibration.ouvrir();
      final BilanRecalibration b = await executerRecalibration(
        courses: _corpusSurconfiant(),
        ponderations: _ponderations(),
        magasin: magasin,
      );
      expect(b.persistee, isTrue, reason: '${b.resultat?.detail}');
      final ObjetCalibrationDate o = b.resultat!.objet!;
      expect(o.plattSurBetaPublie, isTrue,
          reason: 'la production fournit le recalculateur : l\'objet doit '
              'DÉCLARER que Platt est ajusté au β publié');

      // ① Aller-retour JSON : les deux champs G.66 sont préservés.
      final Map<String, dynamic> json =
          jsonDecode(jsonEncode(o.toJson())) as Map<String, dynamic>;
      expect(json['plattSurBetaPublie'], isTrue);
      expect(json['ecartApresCandidat'], isNotNull,
          reason: 'l\'écart du candidat doit être sérialisé');
      final ObjetCalibrationDate reluJson =
          ObjetCalibrationDate.depuisJson(json)!;
      expect(reluJson.plattSurBetaPublie, isTrue,
          reason: 'le drapeau doit survivre à l\'aller-retour JSON');
      expect(reluJson.ecartApresCandidat, isNotNull);
      expect(reluJson.ecartApresCandidat!.ecart,
          closeTo(o.ecartApresCandidat!.ecart, 1e-9),
          reason: 'l\'écart du candidat relu doit être celui écrit');
      expect(reluJson.parametres.beta, closeTo(o.parametres.beta, kTol));

      // ② Relecture par le magasin : ce que le consommateur reçoit.
      final ObjetCalibrationDate relu = magasin.lire()!;
      expect(relu.plattSurBetaPublie, isTrue);
      expect(relu.parametres.beta, closeTo(o.parametres.beta, kTol));

      // ③ La table SERVIE est la réestimée, sans motif de repli.
      final TableServie servie = servirTableDecisionnelle(magasin: magasin);
      expect(servie.table.estReestimee, isTrue,
          reason: 'motif : ${servie.motif}');
      expect(servie.motif, isNull,
          reason: 'aucun repli ne doit subsister : ${servie.motif}');
      expect(servie.table.parametres.beta, closeTo(o.parametres.beta, kTol),
          reason: 'le β servi doit être le β réestimé');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  CP-8 — SANS EFFECTIF RÉGLEMENTAIRE, LA RECALIBRATION REFUSE
  // ═══════════════════════════════════════════════════════════════════════
  group('CP-8 — refus motivé quand l\'effectif réglementaire manque', () {
    test('CP-8.a — `nbPartants` absent ⇒ `pairesNonRecalculables`, rien n\'est '
        'persisté, l\'état valide survit', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final MagasinCalibration magasin = await MagasinCalibration.ouvrir();
      final ObjetCalibrationDate anterieur = objetInitialPour(_ponderations());
      expect(await magasin.enregistrer(anterieur), isTrue,
          reason: 'le montage doit partir d\'un état persisté valide');

      final BilanRecalibration b = await executerRecalibration(
        courses: _corpusSurconfiant(nbPartants: 0),
        ponderations: _ponderations(),
        magasin: magasin,
      );
      expect(b.resultat, isNotNull);
      expect(b.resultat!.estReussie, isFalse,
          reason: 'sans effectif, les places payées et les combinatoires ne '
              'sont pas déterminables : la recalibration doit REFUSER');
      expect(b.resultat!.motif, MotifRefusRecalibration.pairesNonRecalculables,
          reason: 'motif mesuré : ${b.resultat!.motif}');
      expect(b.persistee, isFalse);
      // Le dernier état valide est intact : la date relue est celle d'AVANT.
      final ObjetCalibrationDate relu = magasin.lire()!;
      expect(relu.dateMesure, anterieur.dateMesure,
          reason: 'un refus ne doit jamais écraser l\'état valide');
      expect(relu.origine, kOrigineCalibrationInitiale);
    });

    test('CP-8.b — le même corpus AVEC effectif réussit : le refus vient bien '
        'de là', () {
      // Non-vacuité : la seule différence entre CP-8.a et le montage principal
      // est `nbPartants`. Le refus ne peut donc venir que de lui.
      expect(bilan.resultat!.estReussie, isTrue);
      expect(objet.nbCoursesAjustement, 1200,
          reason: 'la période d\'ajustement mesurée');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  CP-9 — ★ POINT DE VIGILANCE : L'ABSENCE DU CHAMP NE CERTIFIE RIEN
  //
  //  Un blob persisté AVANT G.66 ne porte pas `plattSurBetaPublie`. Lui donner
  //  `true` serait une CERTIFICATION GRATUITE : avant G.66, `recalibrer()`
  //  n'a jamais recalculé les `H` à β̂, si bien qu'une calibration RÉESTIMÉE
  //  de cette époque porte, par construction, des paramètres Platt ajustés à
  //  0,0871 alors que son β publié diffère.
  //
  //  La règle est donc portée par la PROVENANCE, déjà présente dans l'objet :
  //    · `initiale_fable` ⇒ `true` — les sept recalages de Fable (β 0,0871)
  //      sont ajustés au β que CET objet publie (0,0871) ;
  //    · `reestimee` ⇒ `false` — la cohérence n'est pas démontrée.
  //  Et c'est le mécanisme DÉJÀ EN PLACE (repli sur la table livrée) qui
  //  décide, sans rien effacer.
  // ═══════════════════════════════════════════════════════════════════════
  group('CP-9 — vigilance : blob antérieur à G.66, champ absent', () {
    /// Un blob JSON d'objet, SANS le champ `plattSurBetaPublie` — c'est
    /// exactement ce qu'un disque porte avant G.66.
    Map<String, dynamic> blobSansChamp({
      required String origine,
      required double beta,
    }) {
      final ObjetCalibrationDate base = objetInitialPour(_ponderations());
      final ObjetCalibrationDate modele = ObjetCalibrationDate(
        versionSchema: base.versionSchema,
        origine: origine,
        dateMesure: base.dateMesure,
        empreintePonderations: base.empreintePonderations,
        parametres: ParametresCalibration(
          beta: beta,
          gamma: base.parametres.gamma,
          platt: base.parametres.platt,
        ),
        ecartAvant: base.ecartAvant,
        ecartApres: base.ecartApres,
        eceAvant: base.eceAvant,
        eceApres: base.eceApres,
        nbCoursesAjustement: base.nbCoursesAjustement,
        nbCoursesEvaluation: base.nbCoursesEvaluation,
        dateRupture: base.dateRupture,
      );
      final Map<String, dynamic> json = modele.toJson();
      json.remove('plattSurBetaPublie');
      json.remove('ecartApresCandidat');
      expect(json.containsKey('plattSurBetaPublie'), isFalse,
          reason: 'le montage doit produire un blob SANS le champ');
      return json;
    }

    Future<MagasinCalibration> magasinAvec(Map<String, dynamic> blob) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        kClePrefsCalibration: jsonEncode(blob),
      });
      return MagasinCalibration.ouvrir();
    }

    test('CP-9.a — `initiale_fable` + champ absent ⇒ `true` : le β livré EST '
        'le β publié', () async {
      final Map<String, dynamic> blob = blobSansChamp(
        origine: kOrigineCalibrationInitiale,
        beta: kS82BetaFige,
      );
      final ObjetCalibrationDate? relu = ObjetCalibrationDate.depuisJson(blob);
      expect(relu, isNotNull, reason: 'un blob lisible doit rester lisible');
      expect(relu!.plattSurBetaPublie, isTrue,
          reason: 'pour la table livrée de Fable, β = 0,0871 EST le β publié : '
              'aucun écart de température n\'existe');

      final MagasinCalibration magasin = await magasinAvec(blob);
      expect(magasin.restaurer().etat, EtatRestaurationCalibration.restaure,
          reason: 'rétrocompatibilité : le blob d\'avant G.66 reste lisible');
      final TableServie s = servirTableDecisionnelle(magasin: magasin);
      expect(s.table.estReestimee, isFalse);
      expect(s.motif, isNull,
          reason: 'la table livrée est servie sans repli : ${s.motif}');
      expect(s.table.parametres.beta, closeTo(kS82BetaFige, 1e-12));
    });

    test('CP-9.b — `reestimee` + champ absent ⇒ `false`, et la table livrée '
        'est servie avec un motif NOMMÉ', () async {
      const double betaAncien = 0.0713;
      final Map<String, dynamic> blob = blobSansChamp(
        origine: kOrigineCalibrationReestimee,
        beta: betaAncien,
      );
      final ObjetCalibrationDate? relu = ObjetCalibrationDate.depuisJson(blob);
      expect(relu, isNotNull);
      expect(relu!.plattSurBetaPublie, isFalse,
          reason: 'une calibration RÉESTIMÉE d\'avant G.66 n\'a pas vu ses H '
              'recalculées : sa cohérence n\'est pas démontrée, donc elle '
              'n\'est pas affirmée');
      expect(relu.estReestimee, isTrue);

      final MagasinCalibration magasin = await magasinAvec(blob);
      // ① L'objet reste LISIBLE : rien n'est supprimé ni réécrit.
      expect(magasin.restaurer().etat, EtatRestaurationCalibration.restaure,
          reason: 'la rétrocompatibilité des sauvegardes est une protection');
      expect(magasin.lire(), isNotNull,
          reason: 'aucune donnée historique n\'est supprimée');
      expect(magasin.lire()!.parametres.beta, closeTo(betaAncien, 1e-12),
          reason: 'l\'objet reste sur le disque, avec son β, pour diagnostic');

      // ② Ce qui est SERVI est la table livrée, avec un motif nommé.
      final TableServie s = servirTableDecisionnelle(magasin: magasin);
      expect(s.table.estReestimee, isFalse,
          reason: 'une calibration dont la cohérence Platt n\'est pas '
              'démontrée ne doit pas être servie. Motif : ${s.motif}');
      expect(s.table.parametres.beta, closeTo(kS82BetaFige, 1e-12),
          reason: 'c\'est le β livré qui doit être servi');
      expect(s.etatRestauration, EtatRestaurationCalibration.restaure,
          reason: 'la restauration a bien eu lieu : c\'est le SERVICE qui '
              'refuse, pas la lecture');
      expect(s.motif, isNotNull, reason: 'un refus sans motif est une panne '
          'déguisée');
      expect(s.motif!.contains('G.66'), isTrue,
          reason: 'le motif doit nommer la cause. Mesuré : ${s.motif}');
      expect(s.motif!.contains('table livrée conservée'), isTrue,
          reason: 'le repli doit être celui du dernier état valide');
      // ignore: avoid_print
      print('[G66][CP-9] motif de repli mesuré : ${s.motif}');
    });

    test('CP-9.c — `reestimee` + champ EXPLICITE vrai (production G.66) ⇒ '
        'servie', () async {
      // Le pendant positif : quand la cohérence EST démontrée — ce que la
      // production G.66 déclare — la réestimation est bien servie.
      final ObjetCalibrationDate base = objetInitialPour(_ponderations());
      final ObjetCalibrationDate moderne = ObjetCalibrationDate(
        versionSchema: base.versionSchema,
        origine: kOrigineCalibrationReestimee,
        dateMesure: base.dateMesure,
        empreintePonderations: base.empreintePonderations,
        parametres: ParametresCalibration(
          beta: 0.0713,
          gamma: base.parametres.gamma,
          platt: base.parametres.platt,
        ),
        ecartAvant: base.ecartAvant,
        ecartApres: base.ecartApres,
        eceAvant: base.eceAvant,
        eceApres: base.eceApres,
        nbCoursesAjustement: base.nbCoursesAjustement,
        nbCoursesEvaluation: base.nbCoursesEvaluation,
        dateRupture: base.dateRupture,
        plattSurBetaPublie: true,
      );
      final Map<String, dynamic> json = moderne.toJson();
      expect(json['plattSurBetaPublie'], isTrue);
      final ObjetCalibrationDate relu = ObjetCalibrationDate.depuisJson(json)!;
      expect(relu.plattSurBetaPublie, isTrue);

      final MagasinCalibration magasin = await magasinAvec(json);
      final TableServie s = servirTableDecisionnelle(magasin: magasin);
      expect(s.table.estReestimee, isTrue,
          reason: 'une réestimation déclarée cohérente doit être servie. '
              'Motif : ${s.motif}');
      expect(s.motif, isNull);
      expect(s.table.parametres.beta, closeTo(0.0713, 1e-9));
    });

    test('CP-9.d — `reestimee` + champ EXPLICITE faux ⇒ même repli nommé',
        () async {
      final ObjetCalibrationDate base = objetInitialPour(_ponderations());
      final ObjetCalibrationDate declare = ObjetCalibrationDate(
        versionSchema: base.versionSchema,
        origine: kOrigineCalibrationReestimee,
        dateMesure: base.dateMesure,
        empreintePonderations: base.empreintePonderations,
        parametres: ParametresCalibration(
          beta: 0.0713,
          gamma: base.parametres.gamma,
          platt: base.parametres.platt,
        ),
        ecartAvant: base.ecartAvant,
        ecartApres: base.ecartApres,
        eceAvant: base.eceAvant,
        eceApres: base.eceApres,
        nbCoursesAjustement: base.nbCoursesAjustement,
        nbCoursesEvaluation: base.nbCoursesEvaluation,
        dateRupture: base.dateRupture,
        plattSurBetaPublie: false,
      );
      final MagasinCalibration magasin =
          await magasinAvec(declare.toJson());
      final TableServie s = servirTableDecisionnelle(magasin: magasin);
      expect(s.table.estReestimee, isFalse);
      expect(s.motif, contains('G.66'));
      // La donnée reste là : on refuse de la SERVIR, on ne l'efface pas.
      expect(magasin.lire(), isNotNull);
    });

    test('CP-9.e — la table livrée est la MÊME dans tous les cas de repli', () {
      // Témoin d'égalité : quel que soit le motif de repli, c'est le dernier
      // état valide — les paramètres de Fable — qui est servi.
      final TableServie aucunMagasin = servirTableDecisionnelle();
      expect(aucunMagasin.table.estReestimee, isFalse);
      expect(aucunMagasin.table.parametres.beta,
          closeTo(kS82BetaFige, 1e-12));
      for (final String e in kEvenementsCalibres) {
        expect(aucunMagasin.table.parametres.platt[e]!.pente,
            closeTo(kParametresInitiaux.platt[e]!.pente, 1e-12),
            reason: '$e : la table livrée doit porter les sept recalages de '
                'Fable, intacts');
      }
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  CP-10 — NON-VACUITÉ DES TÉMOINS
  // ═══════════════════════════════════════════════════════════════════════
  group('CP-10 — non-vacuité', () {
    test('CP-10.a — SANS recalculateur, l\'objet publie `false`', () {
      // Si `plattSurBetaPublie` valait `true` en dur, le drapeau ne mesurerait
      // rien. On mesure donc qu'il DÉCLARE le cas dégradé.
      final ResultatRecalibration r = recalibrer(
        courses: _corpusSurconfiant(),
        ponderations: _ponderations(),
      );
      expect(r.estReussie, isTrue,
          reason: 'sans recalculateur la recalibration reste possible sur un '
              'corpus de laboratoire : ${r.motif} — ${r.detail}');
      expect(r.objet!.plattSurBetaPublie, isFalse,
          reason: 'les paires fournies sont employées TELLES QUELLES : le '
              'fait doit être publié, jamais tu');
      expect(r.objet!.ecartApresCandidat, isNotNull,
          reason: 'le candidat est évalué même sans recalculateur : il ne '
              'dépend que des scores');
    });

    test('CP-10.b — le critère de CP-3 discrimine le défaut d\'un facteur '
        'mesuré', () {
      // En reproduisant le comportement d'avant G.66 — Platt ajusté sur les
      // paires H(β₀) —, le critère « gradient nul » est violé. On mesure le
      // rapport, pour montrer que le témoin n'est pas une coquille vide.
      double maxZero = 0.0;
      double maxHat = 0.0;
      for (final String e in kEvenementsCalibres) {
        final Platt p = objet.parametres.platt[e]!;
        final List<double> gHat = _gradientPlatt(pairesHat[e]!, p.ordonnee, p.pente);
        final List<double> gZero =
            _gradientPlatt(pairesZero[e]!, p.ordonnee, p.pente);
        final double nHat = gHat[0].abs() + gHat[1].abs();
        final double nZero = gZero[0].abs() + gZero[1].abs();
        if (nHat > maxHat) maxHat = nHat;
        if (nZero > maxZero) maxZero = nZero;
      }
      expect(maxHat, lessThan(1e-6),
          reason: 'au montage retenu, le gradient est nul : $maxHat');
      expect(maxZero, greaterThan(100.0),
          reason: 'au montage d\'avant G.66, il est massif : $maxZero');
      // ignore: avoid_print
      print('[G66][CP-10] gradient max |H(β̂)|=$maxHat contre '
          '|H(β₀)|=$maxZero — rapport ${maxZero / maxHat}');
      expect(maxZero / maxHat, greaterThan(1e6),
          reason: 'le témoin doit discriminer les deux montages d\'un facteur '
              'considérable');
    });

    test('CP-10.c — `plattSurBetaPublie` n\'est pas une constante du code', () {
      // Deux objets produits par la MÊME fonction, dans deux conditions
      // différentes, portent deux valeurs différentes : le drapeau MESURE.
      final ResultatRecalibration avec = bilan.resultat!;
      final ResultatRecalibration sans = recalibrer(
        courses: _corpusSurconfiant(),
        ponderations: _ponderations(),
      );
      expect(avec.objet!.plattSurBetaPublie, isNot(sans.objet!.plattSurBetaPublie),
          reason: 'les deux conditions doivent produire deux déclarations '
              'distinctes');
    });
  });
}
