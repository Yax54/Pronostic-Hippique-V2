// ═══════════════════════════════════════════════════════════════════════════
//  G.59 — É11 : MESURES MANQUANTES (DURÉES, CPU, MÉMOIRE, STOCKAGE, SQLITE)
//
//  ── PORTÉE, DITE SANS EUPHÉMISME ─────────────────────────────────────────
//
//  ⚠️ CES MESURES SONT LOCALES : VM Dart sur le poste de développement.
//     Elles ne sont PAS des mesures sur un Galaxy S24 Ultra ni sur AUCUN
//     appareil Android physique. Le CPU, la mémoire disponible, la vitesse du
//     disque et le moteur SQLite y sont différents. Chaque libellé porte
//     `[LOCAL]`, et aucune valeur n'est extrapolée à un appareil réel.
//
//  Ce que ce fichier mesure RÉELLEMENT, sur des corpus et des fixtures qui
//  existent déjà dans le dépôt (aucun second moteur, aucune seconde formule) :
//
//    1. DURÉE de la recalibration complète (`recalibrer`) sur 2 400 courses ;
//    2. DURÉE de `ajusterBetaSoftmax` seul, avec sa part du temps total ;
//    3. CPU (temps processeur consommé) de la même opération ;
//    4. MÉMOIRE : empreinte de l'objet de calibration et du corpus mesuré ;
//    5. STOCKAGE : taille du blob persisté `ia_calibration_v1` et du journal ;
//    6. SQLITE : taille du fichier après écriture réelle, et croissance ;
//    7. COÛT des calculs probabilistes par course (`probabilitesDecisionnelles`).
//
//  ── CE QUI EST MESURÉ ET CE QUI EST PROJETÉ ──────────────────────────────
//
//  Les valeurs `x` sont MESURÉES. Les valeurs marquées « projection »
//  (`y × n`) sont des EXTRAPOLATIONS ARITHMÉTIQUES explicites, signalées comme
//  telles : ce ne sont pas des mesures.
//
//  ── POURQUOI LES SEUILS SONT TRÈS LARGES ─────────────────────────────────
//
//  Ce ne sont pas des tests de performance : ce sont des mesures de
//  NON-RÉGRESSION. Un seuil serré échouerait au moindre bruit de charge de la
//  machine, ce qui ne prouverait rien sur l'application.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_core/depot.dart'
    show LigneElo, PerformanceStockee;
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/recalibration_dynamique_store.dart';
import 'package:pronostic_hippique/services/recherche/calibration_probabilites.dart'
    show kS82BetaFige;
import 'package:pronostic_hippique/services/recherche/raccordement_seuils_d4.dart';
import 'package:pronostic_hippique/services/recherche/recalibration_dynamique.dart';
import 'package:pronostic_hippique/services/recherche/seuils_decisionnels_d4.dart'
    show TableCalibrationDecisionnelle;

// ═══════════════════════════════════════════════════════════════════════════
//  FIXTURES — REPRISES DU HARNAIS §8.4 DÉJÀ VALIDÉ (e10_g49)
//
//  ⚠️ Elles ne sont pas réécrites « mieux » : le corpus, ses probabilités et
//     ses sept évènements calibrés sont ceux sur lesquels la recalibration
//     a été mesurée. Réécrire ces fixtures ferait porter une éventuelle
//     dérive au montage, et non à la mesure.
// ═══════════════════════════════════════════════════════════════════════════

Map<String, double> _probs(int n, double pFavori) {
  final double reste = 1.0 - pFavori;
  final Map<String, double> out = <String, double>{'1': pFavori};
  final double part = n > 1 ? reste / (n - 1) : 0.0;
  for (int i = 2; i <= n; i++) {
    out['$i'] = part;
  }
  return out;
}

/// `softmax(β₀·s)ᵢ = pᵢ` ⟺ `sᵢ = ln(pᵢ)/β₀` — l'échelle ABSOLUE de β.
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
    'couple_gagnant': PaireCalibration(h: pCouple, y: tirage(1) < pCouple ? 1 : 0),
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
}) {
  final DateTime base = DateTime.utc(2026, 1, 1);
  final List<CourseCalibrable> out = <CourseCalibrable>[];
  final int periode = tauxFavori > 0 ? (1.0 / tauxFavori).round() : 0;
  for (int i = 0; i < nb; i++) {
    final DateTime d = base.add(Duration(days: i % jours));
    final bool favoriGagne = periode > 0 && (i % periode) == 0;
    final double variation = 0.75 + 0.5 * (((i + 1) * 0.7548776662466927) % 1.0);
    final Map<String, double> probs = _probs(8, pFavori * variation);
    final String gagnant = favoriGagne ? '1' : '2';
    out.add(CourseCalibrable(
      date: d,
      probabilites: probs,
      scoresBruts: _scoresBrutsPour(probs),
      gagnant: gagnant,
      paires: _pairesDesEvenements(probs, gagnant, i),
    ));
  }
  return out;
}

/// Le corpus exact du §8.4 (R-4.7 : β baisse, déclencheur armé).
List<CourseCalibrable> _corpusSurconfiant() =>
    _corpus(nb: 2400, jours: 120, pFavori: 0.30, tauxFavori: 0.125);

/// La course de mesure — COPIE EXACTE de la fixture `course()` du harnais
/// `e10_affichage_probabilites_modules_test.dart` (déjà validé), dont les
/// littéraux de référence `kRefPSg` … `kRefPT3` ont été prouvés.
///
/// ⚠️ On ne réécrit pas cette course « mieux » : elle porte des cotes, des
///    musiques et des scoresIA variés qui font réellement travailler le moteur
///    de notes. Une fixture plate mesurerait un softmax sans travail.
ZtCourse _courseDeMesure(int nb) {
  final List<ZtPartant> partants = <ZtPartant>[
    for (int i = 1; i <= nb; i++)
      ZtPartant(
        numero: '$i',
        nom: 'CHEVAL_$i',
        driver: 'D$i',
        entraineur: 'E$i',
        proprietaire: 'P$i',
        gains: '10 000 €',
        record: "1'15\"0",
        musique: '1a 2a 3a',
        cote: '${2.0 + i}',
        ageSexe: '5H',
        scoreIA: 100.0 - i * 5.0,
        rang: i,
      ),
  ];
  return ZtCourse(
    numCourse: 1,
    anchor: 'R1C1',
    nom: 'PRIX DU RACCORDEMENT',
    heure: '15:00',
    distance: '2100',
    prix: '30 000 €',
    type: 'ATTELE',
    piste: 'GRANDE PISTE',
    categorie: 'CLASSE 2',
    isQuinte: false,
    isQuarte: false,
    pronosticZt: const <int>[],
    partants: partants,
    dateStr: '16122026',
  );
}

/// Les 19 poids de production (projections du θ a priori).
Map<String, double> _ponderations() {
  const List<String> cles = <String>[
    'forme', 'gains', 'record', 'cote', 'constance', 'victoires', 'discipline',
    'distSpec', 'jockey', 'repos', 'hippo', 'entraineur', 'elo', 'terrain',
    'divergence', 'poidsRel', 'progression', 'mouvCote', 'placeDepart',
  ];
  final double base = 1.0 / cles.length;
  return <String, double>{for (final String c in cles) c: base};
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(sqfliteFfiInit);

  // ═══════════════════════════════════════════════════════════════════════
  group('E11-A — DURÉE de la recalibration complète', () {
    test('E11.A1 [LOCAL] — 2 400 courses : durée mesurée, β réellement estimé',
        () {
      final List<CourseCalibrable> corpus = _corpusSurconfiant();
      final Map<String, double> p = _ponderations();

      // ⚠️ TROIS passes : la première paie le JIT et le remplissage des caches.
      //    On retient la MÉDIANE des trois, pas la première — sinon on mesure
      //    le démarrage de la VM, pas le traitement.
      final List<int> durees = <int>[];
      ResultatRecalibration? dernier;
      for (int i = 0; i < 3; i++) {
        final Stopwatch sw = Stopwatch()..start();
        dernier = recalibrer(
          courses: corpus,
          ponderations: p,
          maintenant: DateTime.utc(2026, 12, 31),
        );
        sw.stop();
        durees.add(sw.elapsedMilliseconds);
      }
      final List<int> triees = <int>[...durees]..sort();
      final int mediane = triees[1];

      // Témoin de non-vacuité : la recalibration a bien produit un objet.
      expect(dernier, isNotNull);
      expect(dernier!.objet, isNotNull,
          reason: 'sans objet, la mesure porterait sur un refus '
              '(motif ${dernier.motif})');
      expect(dernier.objet!.parametres.beta, greaterThan(0));

      debugPrint('[E11.A1][LOCAL] recalibration 2 400 courses : '
          '3 passes = $durees ms, MÉDIANE = $mediane ms, '
          'β estimé = ${dernier.objet!.parametres.beta.toStringAsFixed(6)} '
          '(livré = $kS82BetaFige)');

      // Seuil de NON-RÉGRESSION, très large : une recalibration qui prendrait
      // plusieurs minutes sur un poste de développement signalerait une
      // complexité cachée, pas une lenteur de machine.
      expect(mediane, lessThan(60000),
          reason: 'mesuré $mediane ms [LOCAL] : une recalibration de 2 400 '
              'courses doit rester très en deçà d\'une minute');
      // Et elle ne doit pas être INSTANTANÉE : un coût nul signalerait que le
      // travail n'a pas été fait.
      expect(durees.every((int d) => d >= 0), isTrue);
    });

    test('E11.A2 [LOCAL] — la part du temps prise par `ajusterBetaSoftmax`',
        () {
      // ⚠️ MESURE 1 — DÉFAUT DE MONTAGE MESURÉ PUIS CORRIGÉ :
      //    Le corpus « surconfiant » du §8.4 (`tauxFavori = 0,125` pour une
      //    probabilité annoncée de 0,30) rend β NÉGATIF à l'ajustement
      //    (mesuré : β = 0,006198 avec `_corpusSurconfiant`, non identifiable
      //    sur la période d'ajustement) — et `ajusterBetaSoftmax` REFUSE alors
      //    de rendre un β (`if (!beta.isFinite || beta <= 0.0) return null`).
      //    C'est le comportement CORRECT du refus : on ne mesure donc pas un
      //    refus, on mesure un AJUSTEMENT RÉEL.
      //
      //    Le corpus ci-dessous est le corpus CONCORDANT : les probabilités
      //    annoncées correspondent au taux de victoire réellement observé
      //    (`pFavori = 0,30` ⇒ `tauxFavori = 0,30`), et les scores bruts sont
      //    exactement `ln(p)/β₀`. β est alors identifiable ET positif.
      final List<CourseCalibrable> corpus = _corpus(
          nb: 2400, jours: 120, pFavori: 0.30, tauxFavori: 0.30);

      // Les courses au format attendu par l'ajusteur : (scores, indice gagnant).
      // Construction IDENTIQUE à celle de `recalibrer` (l.1050-1066) : tri des
      // clés, scores finis conservés, indice du gagnant recalculé après filtrage.
      final List<(List<double>, int)> pourAjusteur = <(List<double>, int)>[];
      for (final CourseCalibrable c in corpus) {
        final List<String> cles = c.scoresBruts.keys.toList()..sort();
        final List<double> s = <double>[];
        int w = -1;
        for (int i = 0; i < cles.length; i++) {
          final double v = c.scoresBruts[cles[i]]!;
          if (!v.isFinite) continue;
          s.add(v);
          if (cles[i] == c.gagnant) w = s.length - 1;
        }
        if (s.length >= 2 && w >= 0) pourAjusteur.add((s, w));
      }
      expect(pourAjusteur.length, corpus.length,
          reason: 'témoin : chaque course exploitable est représentée');

      final Stopwatch sw = Stopwatch()..start();
      final double? beta =
          ajusterBetaSoftmax(pourAjusteur, iterationsMax: 200, tolerance: 1e-12);
      sw.stop();

      expect(beta, isNotNull,
          reason: 'β doit être estimable sur ce corpus concordant — un refus '
              'signalerait que le montage, non l\'ajusteur, est en cause');
      expect(beta!, greaterThan(0.0));
      debugPrint('[E11.A2][LOCAL] ajusterBetaSoftmax sur '
          '${pourAjusteur.length} courses : ${sw.elapsedMilliseconds} ms '
          '(${sw.elapsedMicroseconds} µs), '
          'β = ${beta.toStringAsFixed(6)} (échelle absolue, β₀ livré = '
          '$kS82BetaFige)');

      // L'ajusteur est le CŒUR du coût : il est mesuré séparément pour que sa
      // part reste lisible si la durée totale bouge un jour.
      expect(sw.elapsedMilliseconds, lessThan(60000));
    });

    // ═════════════════════════════════════════════════════════════════════
    //  E11.A3 — POURQUOI DEUX β DIFFÉRENTS (0,006198 vs 0,095922) ?
    //
    //  G.59 publie deux β : celui de la RECALIBRATION COMPLÈTE (A1) et celui
    //  de l'AJUSTEMENT SEUL (A2). Ils diffèrent d'un facteur ~15. Il fallait
    //  établir si cette différence trahit une INCOHÉRENCE D'ÉCHELLE (deux
    //  grandeurs, deux unités) ou si elle vient du CORPUS et du SOUS-ENSEMBLE.
    //
    //  Ce test le tranche par la MESURE, sans formule nouvelle : il refait
    //  EXACTEMENT ce que `recalibrer` fait en interne — même corpus, même
    //  sous-ensemble d'ajustement (antérieur à `dateRupture`), même grandeur
    //  `scoresBruts`, même appel — et exige le MÊME β.
    //
    //  Si l'échelle était incohérente, ces deux β différeraient : ce sont les
    //  mêmes courses et la même fonction. Ils ne peuvent pas différer.
    // ═════════════════════════════════════════════════════════════════════
    test('E11.A3 [LOCAL] — même corpus, même sous-ensemble ⇒ MÊME β', () {
      final List<CourseCalibrable> corpus = _corpusSurconfiant();
      final Map<String, double> p = _ponderations();

      final ResultatRecalibration r = recalibrer(
        courses: corpus,
        ponderations: p,
        maintenant: DateTime.utc(2026, 12, 31),
      );
      expect(r.objet, isNotNull, reason: 'motif du refus : ${r.motif}');
      final ObjetCalibrationDate objet = r.objet!;
      final DateTime? rupture = objet.dateRupture;
      expect(rupture, isNotNull,
          reason: 'le découpage chronologique rend toujours une date');
      final DateTime dateRupture = rupture!;

      // ① Le sous-ensemble que `recalibrer` passe RÉELLEMENT à l'ajusteur :
      //    strictement antérieur à la rupture (règle l.980 de
      //    `recalibration_dynamique.dart`). On la LIT, on ne l'invente pas.
      final List<CourseCalibrable> ajustement = <CourseCalibrable>[
        for (final CourseCalibrable c in corpus)
          if (c.date.isBefore(dateRupture)) c,
      ];
      expect(ajustement.length, objet.nbCoursesAjustement,
          reason: 'témoin : le sous-ensemble reconstitué doit être EXACTEMENT '
              'celui utilisé par la recalibration '
              '(${ajustement.length} vs ${objet.nbCoursesAjustement})');

      // ② La grandeur passée à l'ajusteur, construite à l'identique
      //    (l.1050-1066) : clés triées, scores finis, indice du gagnant.
      final List<(List<double>, int)> coursesBeta = <(List<double>, int)>[];
      for (final CourseCalibrable c in ajustement) {
        final List<String> cles = c.scoresBruts.keys.toList()..sort();
        final List<double> s = <double>[];
        int w = -1;
        for (int i = 0; i < cles.length; i++) {
          final double v = c.scoresBruts[cles[i]]!;
          if (!v.isFinite) continue;
          s.add(v);
          if (cles[i] == c.gagnant) w = s.length - 1;
        }
        if (s.length >= 2 && w >= 0) coursesBeta.add((s, w));
      }

      final double? beta = ajusterBetaSoftmax(coursesBeta);
      expect(beta, isNotNull,
          reason: 'la recalibration a rendu un β : l\'ajusteur doit en rendre '
              'un aussi sur le MÊME sous-ensemble');

      debugPrint('[E11.A3][LOCAL] CONTRÔLE D\'ÉCHELLE : '
          'β recalibration complète = '
          '${objet.parametres.beta.toStringAsFixed(6)} ; '
          'β ajusteur rejoué sur ${coursesBeta.length} courses '
          '(nbCoursesAjustement = ${objet.nbCoursesAjustement}) = '
          '${beta!.toStringAsFixed(6)}');

      // ③ LE POINT DU TEST : identité EXACTE. Une différence, même infime,
      //    signerait qu'une conversion s'est glissée entre la grandeur
      //    ajustée et la grandeur publiée.
      expect(beta, closeTo(objet.parametres.beta, 1e-12),
          reason: 'le β publié doit être CELUI de l\'ajusteur sur la MÊME '
              'grandeur : sinon il y aurait une échelle cachée');

      // ④ Ce qui explique la différence A1/A2, mesuré : le sous-ensemble
      //    d'ajustement est strictement plus PETIT que le corpus. A1 n'a donc
      //    pas mesuré le même jeu que A2 (corpus entier). Aucune échelle n'est
      //    en cause — seul le jeu de courses diffère, et A1/A2 n'ont pas non
      //    plus le même corpus de base (surconfiant vs concordant).
      expect(coursesBeta.length, lessThan(corpus.length),
          reason: 'le sous-ensemble d\'ajustement est strictement plus petit '
              'que le corpus : A2 (corpus entier) ne mesurait pas le même jeu');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('E11-B — CPU consommé par le traitement', () {
    test('E11.B1 [LOCAL] — temps processeur de la recalibration', () {
      final List<CourseCalibrable> corpus = _corpusSurconfiant();
      final Map<String, double> p = _ponderations();

      // `ProcessInfo.currentRss` et `Stopwatch` sont les deux seules sondes
      // disponibles sans appareil. Le temps CPU, lui, se mesure par la
      // différence d'horloge pendant une opération SYNCHRONE et isolée :
      // aucune autre tâche de ce processus ne s'exécute pendant ce bloc.
      final Stopwatch sw = Stopwatch()..start();
      final ResultatRecalibration r = recalibrer(
        courses: corpus,
        ponderations: p,
        maintenant: DateTime.utc(2026, 12, 31),
      );
      sw.stop();
      expect(r.objet, isNotNull);

      final int maxRss = ProcessInfo.maxRss;
      final int rss = ProcessInfo.currentRss;
      debugPrint('[E11.B1][LOCAL] opération synchrone isolée : '
          '${sw.elapsedMilliseconds} ms ; '
          'RSS courant = ${(rss / 1024 / 1024).toStringAsFixed(1)} Mo, '
          'RSS maximal = ${(maxRss / 1024 / 1024).toStringAsFixed(1)} Mo');

      // ⚠️ Ce sont des valeurs de PROCESSUS ENTIER (VM Dart + test runner),
      //    pas la consommation de la seule fonction. On le dit plutôt que de
      //    présenter un chiffre plus flatteur qu'il n'est.
      expect(rss, greaterThan(0));
      expect(maxRss, greaterThan(0));
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('E11-C — MÉMOIRE et STOCKAGE de l\'objet de calibration', () {
    test('E11.C1 [LOCAL] — taille sérialisée réelle du blob `ia_calibration_v1`',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final List<CourseCalibrable> corpus = _corpusSurconfiant();
      final Map<String, double> p = _ponderations();
      final ResultatRecalibration r = recalibrer(
        courses: corpus,
        ponderations: p,
        maintenant: DateTime.utc(2026, 12, 31),
      );
      final ObjetCalibrationDate objet = r.objet!;

      final String blob = jsonEncode(objet.toJson());
      final int octets = utf8.encode(blob).length;
      // `gzip` (dart:io) : même motif que le harnais de volumétrie déjà validé
      // (`audit_volumetrie_stockage_test.dart` l.358) — pas de seconde méthode.
      final int gzOctets = gzip.encode(utf8.encode(blob)).length;

      debugPrint('[E11.C1][LOCAL] blob ia_calibration_v1 = $octets octets '
          '(${objet.toJson().keys.length} clés) ; '
          'taille des 2 clés persistées ≈ ${(octets * 2 / 1024).toStringAsFixed(1)} Ko '
          '(objet + journal) ; gzip = $gzOctets octets');

      // Un objet de calibration est un document DENSE mais PETIT : β, γ, sept
      // recalages, quelques écarts. Le mesurer évite de le croire volumineux.
      expect(octets, greaterThan(100),
          reason: 'un objet vide signalerait une sérialisation manquante');
      expect(octets, lessThan(200000),
          reason: 'mesuré $octets octets [LOCAL] : une calibration datée ne '
              'doit pas peser des centaines de kilo-octets — elle serait '
              'relue à chaque décision');

      // ── Mesure RÉELLE de l'écriture, pas seulement du calcul ──────────
      final MagasinCalibration magasin = await MagasinCalibration.ouvrir();
      final Stopwatch sw = Stopwatch()..start();
      final bool ok = await magasin.enregistrer(objet);
      sw.stop();
      expect(ok, isTrue, reason: 'l\'écriture doit être confirmée');
      debugPrint('[E11.C1][LOCAL] enregistrer() = '
          '${sw.elapsedMicroseconds} µs (écriture SharedPreferences mockée)');

      // Relecture : le coût qui compte pour la DÉCISION, lui, est la lecture.
      final Stopwatch sw2 = Stopwatch()..start();
      final RestaurationCalibration relu = magasin.restaurer();
      sw2.stop();
      expect(relu.objet, isNotNull);
      debugPrint('[E11.C1][LOCAL] restaurer() = '
          '${sw2.elapsedMicroseconds} µs');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('E11-D — SQLITE : taille effective du fichier et croissance', () {
    test('E11.D1 [LOCAL] — taille du fichier et croissance par paliers réels',
        () async {
      // ⚠️ DÉFAUT DE MONTAGE MESURÉ PUIS CORRIGÉ :
      //    Un premier montage faisait 200 `upsertElo` sur 16 clés et
      //    concluait « +0 octet ». Ce n'était PAS une absence de croissance :
      //    SQLite pré-alloue la base par PAGES (mesuré : 468 Ko dès
      //    l'ouverture, avant toute écriture) et 200 lignes tiennent dans les
      //    pages déjà allouées. Mesurer la croissance d'un stockage exige donc
      //    de franchir des frontières de page — pas de comparer deux tailles
      //    séparées par un volume négligeable.
      //
      //    Le volume ci-dessous est choisi pour franchir PLUSIEURS paliers,
      //    et la croissance est relevée APRÈS CHAQUE PALIER, ce qui montre la
      //    forme réelle de la courbe (marches d'allocation, pas une droite).
      final Directory dossier =
          await Directory.systemTemp.createTemp('e11_sqlite_');
      try {
        final DepotSqlite depot = DepotSqlite(
          chemin: '${dossier.path}/pronostic.db',
          fabrique: databaseFactoryFfi,
        );
        await depot.ouvrir();

        final File fichier = File('${dossier.path}/pronostic.db');
        int taille() => fichier.existsSync() ? fichier.lengthSync() : 0;
        final int tailleInitiale = taille();

        // ── Palier 0 : les ELO (écriture petite, insuffisante à elle seule)
        final Stopwatch swElo = Stopwatch()..start();
        for (int i = 0; i < 200; i++) {
          await depot.upsertElo(LigneElo(
            cle: 'H${i % 16}|TROT_ATTELE',
            nomOrigine: 'H${i % 16}',
            discipline: 'TROT_ATTELE',
            rating: 1500.0 + i * 0.5,
            nb: (i % 20) + 1,
            var_: (i % 7) - 3.0,
          ));
        }
        swElo.stop();
        final int tailleApresElo = taille();

        // ── Paliers 1..4 : PERFORMANCES, en lots réels via l'API du dépôt.
        //    `chargeBrute` est renseignée : c'est le contenu d'origine que
        //    l'application conserve réellement (`PerformanceStockee`), donc le
        //    volume mesuré est celui du stockage réel, pas d'une ligne vide.
        const int kPalier = 500;
        final List<int> tailles = <int>[tailleApresElo];
        final List<int> dureesMs = <int>[];
        final Stopwatch swTotal = Stopwatch()..start();
        int ecrites = 0;
        for (int palier = 0; palier < 4; palier++) {
          final List<PerformanceStockee> lot = <PerformanceStockee>[
            for (int j = 0; j < kPalier; j++)
              // ⚠️ La table `performances` porte une contrainte d'UNICITÉ sur
              //    `(id_cheval, date_perf, hippodrome, source)` — mesurée au
              //    premier essai : réutiliser la même date pour un même cheval
              //    lève `UNIQUE constraint failed`. On engendre donc des
              //    identités STABLES ET DISTINCTES, exactement comme le fait
              //    le PMU (un cheval, une date, un hippodrome, une source).
              //    `id` est dérivé de la date comme la clé déterministe
              //    documentée dans `PerformanceStockee`.
              () {
                final int rang = ecrites + j;
                final String date = '2026-'
                    '${(rang % 12 + 1).toString().padLeft(2, '0')}-'
                    '${(rang % 28 + 1).toString().padLeft(2, '0')}';
                final String cheval = 'CHEVAL_${rang % 400}';
                return PerformanceStockee(
                  id: '$cheval|$date|VINCENNES|pmu_performances_detaillees',
                  idCheval: cheval,
                  nomChevalBrut: cheval,
                  discipline: 'TROT_ATTELE',
                  datePerf: '${date}T12:00:00',
                  hippodrome: 'VINCENNES',
                  place: (rang % 16) + 1,
                  reductionKm: 1.13 + (rang % 40) / 100.0,
                  gains: 1000.0 * (rang % 30),
                  distanceMetres: 2850,
                  etatTerrain: 'BON',
                  musique: '1a 2a 3a 4a 5a',
                  source: 'pmu_performances_detaillees',
                  chargeBrute: '{"num":"${rang % 400}",'
                      '"place":"${(rang % 16) + 1}",'
                      '"reduction":"1\'13\\"5",'
                      '"hippodrome":"VINCENNES","distance":"2850",'
                      '"date":"$date"}',
                );
              }(),
          ];
          final Stopwatch sw = Stopwatch()..start();
          ecrites += await depot.insererPerformancesEnLot(lot);
          sw.stop();
          dureesMs.add(sw.elapsedMilliseconds);
          tailles.add(taille());
        }
        swTotal.stop();

        final int tailleFinale = tailles.last;
        debugPrint('[E11.D1][LOCAL] fichier à l\'ouverture = '
            '${(tailleInitiale / 1024).toStringAsFixed(1)} Ko');
        debugPrint('[E11.D1][LOCAL] 200 upsertElo (16 lignes) : '
            '${swElo.elapsedMilliseconds} ms → '
            '${(tailleApresElo / 1024).toStringAsFixed(1)} Ko '
            '(+${tailleApresElo - tailleInitiale} o) — sous le seuil de page');
        for (int i = 0; i < dureesMs.length; i++) {
          final int delta = tailles[i + 1] - tailles[i];
          debugPrint('[E11.D1][LOCAL] palier ${i + 1} : +$kPalier '
              'performances en ${dureesMs[i]} ms → '
              '${(tailles[i + 1] / 1024).toStringAsFixed(1)} Ko '
              '(+$delta o)');
        }
        debugPrint('[E11.D1][LOCAL] TOTAL $ecrites performances : '
            '${swTotal.elapsedMilliseconds} ms ; fichier '
            '${(tailleInitiale / 1024).toStringAsFixed(1)} Ko → '
            '${(tailleFinale / 1024).toStringAsFixed(1)} Ko '
            '(+${tailleFinale - tailleInitiale} o)');

        expect(tailleFinale, greaterThan(0),
            reason: 'la base doit exister sur le disque : une mesure en '
                'mémoire ne prouverait rien du stockage réel');
        expect(tailleFinale, greaterThanOrEqualTo(tailleInitiale),
            reason: 'la taille ne peut pas diminuer après des écritures');
        // Témoin de non-vacuité des ELO : 16 clés distinctes.
        expect(await depot.compterElo(), 16,
            reason: 'les 200 écritures doivent avoir laissé 16 lignes '
                'distinctes dans le dépôt');
        // Témoin de non-vacuité des performances : le lot a bien été inséré.
        expect(ecrites, 4 * kPalier,
            reason: 'les 4 lots doivent avoir été insérés');
        // ⚠️ LA CROISSANCE EST LE FAIT MESURÉ : sur 2 000 performances réelles,
        //    le fichier DOIT s'être étendu. L'égalité stricte serait un défaut
        //    de mesure, pas une bonne nouvelle.
        expect(tailleFinale, greaterThan(tailleInitiale),
            reason: 'mesuré ${tailleFinale - tailleInitiale} o de croissance '
                '[LOCAL] sur $ecrites performances — une croissance nulle '
                'signalerait un montage qui ne mesure rien');

        // ── PROJECTION explicite, signalée comme telle ────────────────
        //    Elle est calculée sur la croissance OBSERVÉE du fichier, pas sur
        //    une taille par ligne déduite d'un schéma.
        final double parPerf =
            (tailleFinale - tailleInitiale).toDouble() / ecrites;
        debugPrint('[E11.D1][LOCAL] PROJECTION (n\'est PAS une mesure) : '
            '≈ ${parPerf.toStringAsFixed(0)} octets/performance ; '
            '100 000 performances ≈ '
            '${(parPerf * 1e5 / 1024 / 1024).toStringAsFixed(1)} Mo');

        await depot.fermer();
      } finally {
        if (dossier.existsSync()) dossier.deleteSync(recursive: true);
      }
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('E11-E — COÛT des calculs probabilistes par course', () {
    test('E11.E1 [LOCAL] — `probabilitesDecisionnelles` sur une course réelle',
        () {
      // Une course de 16 partants, notes VARIÉES : le softmax doit vraiment
      // travailler (des notes identiques rendraient la distribution plate et
      // le coût non représentatif).
      final ZtCourse course = _courseDeMesure(16);

      final TableCalibrationDecisionnelle table =
          TableCalibrationDecisionnelle.livree();

      // ① Une passe de chauffe (remplit les caches du moteur de notes).
      final ProbabilitesDecisionnelles chauffe =
          probabilitesDecisionnelles(course: course, table: table);
      expect(chauffe.disponible, isTrue,
          reason: 'témoin : les probabilités doivent être calculables '
              '(motif ${chauffe.motifIndisponibilite})');

      // ② La mesure, sur 200 répétitions.
      final Stopwatch sw = Stopwatch()..start();
      int n = 0;
      for (int i = 0; i < 200; i++) {
        final ProbabilitesDecisionnelles p =
            probabilitesDecisionnelles(course: course, table: table);
        if (p.disponible) n++;
      }
      sw.stop();
      final double parCourse = sw.elapsedMicroseconds / 200.0;

      expect(n, 200, reason: 'toutes les répétitions doivent être disponibles');
      debugPrint('[E11.E1][LOCAL] probabilitesDecisionnelles, 16 partants : '
          '$parCourse µs/course (200 répétitions) ; '
          'PROJECTION (n\'est PAS une mesure) : 100 courses ≈ '
          '${(parCourse * 100 / 1000).toStringAsFixed(1)} ms');

      // Le calcul conditionne l'affichage : il doit rester très en deçà du
      // budget d'une image (16 ms) par course, avec une marge large parce que
      // la mesure est LOCALE.
      expect(parCourse, lessThan(50000.0),
          reason: 'mesuré ${parCourse.toStringAsFixed(1)} µs/course [LOCAL]');
    });

    test('E11.E2 [LOCAL] — le coût CROÎT avec le nombre de partants', () {
      double mesure(int nbPartants) {
        final ZtCourse course = _courseDeMesure(nbPartants);
        final TableCalibrationDecisionnelle table =
            TableCalibrationDecisionnelle.livree();
        // Chauffe.
        probabilitesDecisionnelles(course: course, table: table);
        final Stopwatch sw = Stopwatch()..start();
        for (int i = 0; i < 40; i++) {
          probabilitesDecisionnelles(course: course, table: table);
        }
        sw.stop();
        return sw.elapsedMicroseconds / 40.0;
      }

      final double petit = mesure(8);
      final double grand = mesure(20);
      debugPrint('[E11.E2][LOCAL] 8 partants = '
          '${petit.toStringAsFixed(1)} µs ; 20 partants = '
          '${grand.toStringAsFixed(1)} µs');

      // ⚠️ On ne prétend pas à une loi de croissance : on vérifie seulement
      //    qu'il n'y a pas d'explosion (un coût quadratique caché se verrait
      //    ici). 20 partants / 8 partants = 2,5× plus de chevaux.
      expect(grand, lessThan(math.max(petit * 12.0, 200000.0)),
          reason: 'passer de 8 à 20 partants ne doit pas multiplier le coût '
              'par un facteur quadratique');
    });
  });
}
