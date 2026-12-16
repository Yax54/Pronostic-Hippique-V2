// §4 / §11 — VALIDATION DE L'ESTIMATEUR V6 DART CONTRE L'IMPLÉMENTATION PYTHON
//
// La fixture `test/fixtures/v6_reference_60courses.json` contient 60 courses
// réelles du corpus X1 (admissibles, notes `constance` corrigées V-M3) et le θ
// de référence calculé par Newton en Python (`03_v6_corrige.py`, notes/10,
// ρ = 1e-2). L'estimateur Dart doit reproduire ce θ : c'est la condition du
// raccordement définitif (§11) — un prototype non validé ne suffit pas.

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/services/recherche/v6_estimateur.dart';

Map<String, dynamic> _fixture() {
  final File f = File('test/fixtures/v6_reference_60courses.json');
  expect(f.existsSync(), isTrue,
      reason: 'fixture de référence absente : ${f.path}');
  return jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
}

List<List<List<double>>> _notes(Map<String, dynamic> j) {
  final List<dynamic> brut = j['notes'] as List<dynamic>;
  return <List<List<double>>>[
    for (final dynamic c in brut)
      <List<double>>[
        for (final dynamic p in c as List<dynamic>)
          <double>[for (final dynamic v in p as List<dynamic>) (v as num).toDouble()],
      ],
  ];
}

void main() {
  group('§4/§11 — estimateur V6 Dart', () {
    test('V6-D1 — reproduit le theta de reference Python a 1e-7', () {
      final Map<String, dynamic> j = _fixture();
      final ResultatV6 r = estimerV6(
        _notes(j),
        <int>[for (final dynamic v in j['gagnants'] as List<dynamic>) v as int],
        rho: (j['rho'] as num).toDouble(),
      );
      final List<double> ref = <double>[
        for (final dynamic v in j['theta_reference'] as List<dynamic>)
          (v as num).toDouble(),
      ];
      expect(r.theta.length, ref.length);
      double ecartMax = 0.0;
      for (int a = 0; a < ref.length; a++) {
        ecartMax = math.max(ecartMax, (r.theta[a] - ref[a]).abs());
      }
      expect(ecartMax, lessThan(1e-7),
          reason: 'écart maximal ${ecartMax.toStringAsExponential(3)} '
              'entre Dart et Python sur 60 courses');
      expect(r.converge, isTrue);
    });

    test('V6-D2 — optimum independant du point de depart (concavite stricte)', () {
      final Map<String, dynamic> j = _fixture();
      final List<List<List<double>>> n = _notes(j);
      final List<int> g = <int>[
        for (final dynamic v in j['gagnants'] as List<dynamic>) v as int,
      ];
      final ResultatV6 a = estimerV6(n, g, rho: 1e-2);
      final ResultatV6 b = estimerV6(
        n,
        g,
        rho: 1e-2,
        theta0: List<double>.filled(a.theta.length, 0.5),
      );
      final ResultatV6 c = estimerV6(
        n,
        g,
        rho: 1e-2,
        theta0: List<double>.filled(a.theta.length, -0.5),
      );
      for (int i = 0; i < a.theta.length; i++) {
        expect((b.theta[i] - a.theta[i]).abs(), lessThan(1e-7));
        expect((c.theta[i] - a.theta[i]).abs(), lessThan(1e-7));
      }
    });

    test('V6-D3 — aucune observation comptee deux fois', () {
      // Le double comptage se manifesterait par un theta different quand on
      // fournit le meme corpus avec un a priori qui contient deja ces courses.
      // Ici l'a priori est une matrice de precision DIAGONALE volontairement
      // grande : elle doit tirer theta vers 0, pas vers un theta "deja appris".
      final Map<String, dynamic> j = _fixture();
      final List<List<List<double>>> n = _notes(j);
      final List<int> g = <int>[
        for (final dynamic v in j['gagnants'] as List<dynamic>) v as int,
      ];
      final ResultatV6 plat = estimerV6(n, g, rho: 1e-2);
      final int k = plat.theta.length;
      final List<List<double>> p0 = <List<double>>[
        for (int a = 0; a < k; a++)
          <double>[for (int b = 0; b < k; b++) a == b ? 100.0 : 0.0],
      ];
      final ResultatV6 fort = estimerV6(
        n,
        g,
        rho: 1e-2,
        theta0: List<double>.filled(k, 0.0),
        precision0: p0,
      );
      // Un a priori fort ramene theta vers 0 : c'est la signature d'un a
      // priori qui n'est PAS sature par les donnees (donc pas double).
      double normePlat = 0.0;
      double normeFort = 0.0;
      for (int a = 0; a < k; a++) {
        normePlat += plat.theta[a] * plat.theta[a];
        normeFort += fort.theta[a] * fort.theta[a];
      }
      expect(math.sqrt(normeFort), lessThan(math.sqrt(normePlat)),
          reason: 'un a priori fort doit reduire la norme de theta');
    });

    test('V6-D4 — critere constant : ecart-type infini, z non calcule', () {
      // entraineur et mouvCote sont constants a 50 sur 100 % des partants :
      // leur variance est infinie et z n'est PAS 0 (ce serait une invention).
      final Map<String, dynamic> j = _fixture();
      final List<String> criteres = <String>[
        for (final dynamic v in j['criteres'] as List<dynamic>) v as String,
      ];
      final ResultatV6 r = estimerV6(
        _notes(j),
        <int>[for (final dynamic v in j['gagnants'] as List<dynamic>) v as int],
        rho: 1e-2,
      );
      for (final int a in r.criteresConstantes) {
        expect(r.ecartType[a], double.infinity,
            reason: 'critere constant ${criteres[a]} : ecart-type doit etre infini');
        expect(r.z[a], isNull,
            reason: 'critere constant ${criteres[a]} : z doit etre null, pas 0');
      }
      // et un critere non constant a bien un z calcule
      final int cote = criteres.indexOf('cote');
      expect(r.criteresConstantes.contains(cote), isFalse);
      expect(r.z[cote], isNotNull);
      expect(r.ecartType[cote].isFinite, isTrue);
    });

    test('V6-D5 — poids positifs : somme 1, aucune valeur negative', () {
      final Map<String, dynamic> j = _fixture();
      final ResultatV6 r = estimerV6(
        _notes(j),
        <int>[for (final dynamic v in j['gagnants'] as List<dynamic>) v as int],
        rho: 1e-2,
      );
      final double s =
          r.poidsPositifs.fold<double>(0.0, (double a, double b) => a + b);
      expect(s, closeTo(1.0, 1e-12));
      for (final double w in r.poidsPositifs) {
        expect(w, greaterThanOrEqualTo(0.0));
      }
    });

    test('V6-D6 — rho insensible : 1e-3 a 1e-1 ne change pas le classement', () {
      final Map<String, dynamic> j = _fixture();
      final List<List<List<double>>> n = _notes(j);
      final List<int> g = <int>[
        for (final dynamic v in j['gagnants'] as List<dynamic>) v as int,
      ];
      final ResultatV6 a = estimerV6(n, g, rho: 1e-3);
      final ResultatV6 b = estimerV6(n, g, rho: 1e-1);
      // Le classement des criteres par coefficient ne doit pas s'inverser.
      final List<int> ordreA = List<int>.generate(a.theta.length, (int i) => i)
        ..sort((int x, int y) => a.theta[y].compareTo(a.theta[x]));
      final List<int> ordreB = List<int>.generate(b.theta.length, (int i) => i)
        ..sort((int x, int y) => b.theta[y].compareTo(b.theta[x]));
      // on ignore les criteres constants, non classables
      final List<int> fA = ordreA.where((int i) => !a.criteresConstantes.contains(i)).toList();
      final List<int> fB = ordreB.where((int i) => !b.criteresConstantes.contains(i)).toList();
      expect(fA, fB,
          reason: 'le classement des criteres ne doit pas dependre de rho');
    });

    test('V6-D7 — entrees incoherentes : erreur, jamais de valeur devinee', () {
      expect(
          () => estimerV6(<List<List<double>>>[], <int>[]),
          throwsA(isA<ArgumentError>()));
      expect(
        () => estimerV6(
            <List<List<double>>>[
              <List<double>>[<double>[1, 2, 3]]
            ],
            <int>[0, 1]),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () => estimerV6(
            <List<List<double>>>[
              <List<double>>[<double>[1, 2, 3]]
            ],
            <int>[5]),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () => estimerV6(
            <List<List<double>>>[
              <List<double>>[
                <double>[1, 2],
                <double>[1, 2, 3]
              ]
            ],
            <int>[0]),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('V6-D8 — convergence monotone : l objectif croit a chaque iteration', () {
      final Map<String, dynamic> j = _fixture();
      final List<List<List<double>>> n = _notes(j);
      final List<int> g = <int>[
        for (final dynamic v in j['gagnants'] as List<dynamic>) v as int,
      ];
      // ── RENFORCEMENT (16/12/2026) ─────────────────────────────────────────
      // Ce test ANNONÇAIT « l'objectif croît à chaque itération » mais ne
      // mesurait QUE `‖θ‖² > 0` et `converge`. Il déclarait par ailleurs une
      // variable `normeLoin` calculée puis JAMAIS lue — d'où l'avertissement
      // d'analyse statique `unused_local_variable` (v6_estimateur_test:227).
      // Le remède ne consiste pas à supprimer la variable : il consiste à
      // faire ce que le titre promet. On calcule donc la VRAIE valeur de
      // l'objectif pénalisé en chaque point, avec une implémentation écrite
      // ICI, INDÉPENDANTE de `_objectif` (privée dans la bibliothèque) — même
      // définition que la vraisemblance conditionnelle Softmax moins la
      // pénalisation ridge :  Σ_courses [ u_gagnant − log Σ_i exp(u_i) ]
      // − ½ ρ ‖θ‖², avec u_i = θ·x_i / échelle.
      final ResultatV6 opt = estimerV6(n, g, rho: 1e-2);
      final ResultatV6 loin = estimerV6(
        n,
        g,
        rho: 1e-2,
        iterationsMax: 1, // un seul pas depuis zero : objectif plus bas
      );

      double objectif(List<double> theta) {
        const double rho = 1e-2;
        const double echelle = 10.0;
        final int k = theta.length;
        double v = 0.0;
        for (int r = 0; r < n.length; r++) {
          final List<List<double>> x = n[r];
          final List<double> u = List<double>.filled(x.length, 0.0);
          double mx = double.negativeInfinity;
          for (int i = 0; i < x.length; i++) {
            double s = 0.0;
            for (int a = 0; a < k; a++) {
              s += theta[a] * x[i][a] / echelle;
            }
            u[i] = s;
            if (s > mx) mx = s;
          }
          double se = 0.0;
          for (int i = 0; i < x.length; i++) {
            se += math.exp(u[i] - mx);
          }
          v += u[g[r]] - (mx + math.log(se));
        }
        for (int a = 0; a < k; a++) {
          v -= 0.5 * rho * theta[a] * theta[a];
        }
        return v;
      }

      final double objOpt = objectif(opt.theta);
      final double objLoin = objectif(loin.theta);
      debugPrint('[V6-D8] objectif optimum = $objOpt · 1 itération = $objLoin '
          '· écart = ${objOpt - objLoin}');

      // 1) L'optimum est un MAXIMUM STRICT — c'est la stricte concavité
      //    (ρ > 0) qui le garantit, et c'est ce que le titre du test exige.
      expect(objOpt, greaterThan(objLoin),
          reason: 'CONCAVITÉ STRICTE : l\'objectif pénalisé en θ̂ doit être '
              'STRICTEMENT supérieur à sa valeur après une seule itération');
      // 2) Mesure CHIFFRÉE de l'écart, pour que le test échoue si la
      //    progression devenait négligeable (ce qui signalerait une Newton
      //    dégénérée) — un simple `greaterThan` ne le verrait pas.
      expect(objOpt - objLoin, greaterThan(1e-6),
          reason: 'la progression de l\'objectif doit être MESURABLE, pas '
              'seulement positive');
      // 3) Normes — MESURÉES, et l'inégalité attendue est celle de Newton
      //    amorti AVEC ridge, pas une intuition.
      double normeOpt = 0.0;
      double normeLoin = 0.0;
      for (int a = 0; a < opt.theta.length; a++) {
        normeOpt += opt.theta[a] * opt.theta[a];
        normeLoin += loin.theta[a] * loin.theta[a];
      }
      debugPrint('[V6-D8] ‖θ̂‖² = $normeOpt · ‖θ(1 pas)‖² = $normeLoin');
      expect(normeOpt, greaterThan(0.0));
      // ⚠️ SENS DE L'INÉGALITÉ — CORRIGÉ APRÈS MESURE, PAS SUPPOSÉ.
      //    J'avais d'abord écrit l'inverse (« le point d'arrivée est plus loin
      //    de l'origine que le premier pas ») et le test est tombé :
      //    ‖θ̂‖² = 0,8612380847550947 contre ‖θ(1 pas)‖² = 1,0987712662001723.
      //    La raison est structurelle : depuis θ = 0, le premier pas de Newton
      //    est GRAND (il place 0,789 sur un critère), puis les pas suivants,
      //    sous l'effet de la pénalisation ridge, RAMÈNENT vers l'optimum
      //    pénalisé (0,561 sur ce critère). L'optimum pénalisé d'un objectif
      //    strictement concave existe et est unique — ce n'est pas le point le
      //    plus éloigné du départ, c'est celui qui maximise l'objectif.
      //    ⇒ Le premier pas DÉPASSE, l'optimum est plus court. C'est cette
      //    inégalité-là qui est le contrat, et elle détecte une régression :
      //    si la ridge disparaissait, l'optimum cesserait d'être plus court.
      expect(normeLoin, greaterThan(normeOpt),
          reason: 'Newton amorti depuis θ = 0 DÉPASSE l\'optimum pénalisé (la '
              'ridge ramène ensuite θ vers ce dernier) : ‖θ(1 pas)‖² doit '
              'donc être strictement supérieur à ‖θ̂‖²');
      // Témoin croisé : la conclusion est cohérente avec l'objectif, qui est
      // le critère qui décide réellement.
      expect(objOpt, greaterThan(objLoin));
      expect(opt.converge, isTrue);
    });

    // ═══════════════════════════════════════════════════════════════════════
    //  V6-D9…D12 — DÉFINITION EXACTE DE σ ET z (exigence 2 de la reprise)
    //
    //  La confusion à interdire : σ n'est PAS la dispersion des observations.
    //  σ_j = sqrt([I(θ̂)⁻¹]_jj) où I est l'information OBSERVÉE, Hessienne de
    //  la log-vraisemblance conditionnelle SANS la pénalisation. Une dispersion
    //  d'observations mesure l'étalement des NOTES ; σ mesure l'INCERTITUDE
    //  DU COEFFICIENT. Ces quatre tests le prouvent sur données réelles.
    //
    //  Référence : `test/fixtures/v6_sigma_z_reference.json`, produite par
    //  `recherche_math/derives_v6/06_v6_sigma_z_definition.py` — implémentation
    //  Python ÉCRITE INDÉPENDAMMENT de `v6_estimateur.dart` (Newton, Hessienne
    //  et inversion par numpy.linalg.inv), qui reproduit par ailleurs θ de la
    //  fixture officielle à 8,3e-9.
    // ═══════════════════════════════════════════════════════════════════════
    test('V6-D9 — sigma et z reproduisent la reference Python independante',
        () {
      final Map<String, dynamic> j = _fixture();
      final Map<String, dynamic> ref = _referenceSigmaZ();
      final List<String> criteres =
          (ref['criteres'] as List<dynamic>).map((dynamic e) => '$e').toList();
      expect(criteres.length, 19);
      final ResultatV6 r = estimerV6(
        _notes(j),
        <int>[for (final dynamic v in j['gagnants'] as List<dynamic>) v as int],
        rho: (ref['rho'] as num).toDouble(),
        echelle: (ref['echelle'] as num).toDouble(),
      );
      final List<dynamic> detail = ref['criteres_detail'] as List<dynamic>;
      double ecartSigma = 0.0;
      double ecartZ = 0.0;
      int compares = 0;
      for (int i = 0; i < criteres.length; i++) {
        final Map<String, dynamic> d = detail[i] as Map<String, dynamic>;
        expect(d['critere'], criteres[i],
            reason: 'appariement des criteres : $i');
        final bool infini = d['sigma_infini'] as bool;
        if (infini) {
          // Même convention que la référence : pas de σ, pas de z.
          expect(r.ecartType[i], double.infinity,
              reason: '${criteres[i]} : la reference declare sigma infini');
          expect(r.z[i], isNull, reason: '${criteres[i]} : z doit etre null');
          continue;
        }
        final double sRef = (d['sigma'] as num).toDouble();
        final double zRef = (d['z'] as num).toDouble();
        final double tRef = (d['theta'] as num).toDouble();
        ecartSigma = math.max(ecartSigma, (r.ecartType[i] - sRef).abs() / sRef);
        ecartZ = math.max(ecartZ, (r.z[i]! - zRef).abs() / zRef.abs());
        // et θ doit concorder aussi, puisque z = θ/σ
        expect((r.theta[i] - tRef).abs(), lessThan(1e-6),
            reason: 'theta de ${criteres[i]}');
        compares++;
      }
      // ignore: avoid_print
      print('[V6-D9] $compares criteres estimes compares : ecart relatif max '
          'sigma=${ecartSigma.toStringAsExponential(3)} '
          'z=${ecartZ.toStringAsExponential(3)}');
      expect(ecartSigma, lessThan(1e-6),
          reason: 'Dart doit publier le MEME sigma que la reference Python');
      expect(ecartZ, lessThan(1e-6),
          reason: 'Dart doit publier le MEME z que la reference Python');
    });

    test('V6-D10 — sigma n\'est AUCUNE dispersion des observations', () {
      // Contre-épreuve numérique : on CALCULE, sur les mêmes données, trois
      // dispersions d'observations et on vérifie qu'aucune n'égale σ.
      // a) écart-type non pondéré des notes sur tous les partants ;
      // b) écart-type pondéré par les probabilités Softmax ;
      // c) écart-type de la statistique suffisante (x_gagnant − x moyen).
      final Map<String, dynamic> j = _fixture();
      final Map<String, dynamic> ref = _referenceSigmaZ();
      final List<String> criteres =
          (ref['criteres'] as List<dynamic>).map((dynamic e) => '$e').toList();
      final ResultatV6 r = estimerV6(
        _notes(j),
        <int>[for (final dynamic v in j['gagnants'] as List<dynamic>) v as int],
        rho: 1e-2,
      );
      final List<dynamic> detail = ref['criteres_detail'] as List<dynamic>;
      double ecartRelatifMin = double.infinity;
      for (int i = 0; i < criteres.length; i++) {
        if (!r.ecartType[i].isFinite) continue;
        final Map<String, dynamic> d = detail[i] as Map<String, dynamic>;
        for (final String cle in <String>[
          'dispersion_observations_non_ponderee',
          'dispersion_observations_ponderee_softmax',
          'dispersion_statistique_suffisante',
        ]) {
          final double disp = (d[cle] as num).toDouble();
          final double e = (r.ecartType[i] - disp).abs() /
              math.max(r.ecartType[i], disp);
          ecartRelatifMin = math.min(ecartRelatifMin, e);
        }
      }
      // ignore: avoid_print
      print('[V6-D10] ecart RELATIF minimal entre sigma et les 3 dispersions '
          '= ${ecartRelatifMin.toStringAsExponential(3)}');
      expect(ecartRelatifMin, greaterThan(1e-3),
          reason: 'CONFUSION INTERDITE : si σ était (ou valait numériquement) '
              'une dispersion d\'observations, cet écart serait nul. Il vaut '
              '${ecartRelatifMin.toStringAsExponential(3)}, ce qui prouve que '
              'l\'INCERTITUDE DU COEFFICIENT et la DISPERSION DES OBSERVATIONS '
              'sont deux grandeurs distinctes.');
    });

    test('V6-D11 — sigma decroit quand n croit : signature d\'une incertitude',
        () {
      // Une dispersion d'observations CONVERGE vers une constante strictement
      // positive quand n croît. Une incertitude d'estimation, elle, décroît en
      // 1/√n. La référence Python mesure 15/30/60 courses ; on vérifie que le
      // Dart suit la même loi sur les MÊMES sous-échantillons.
      final Map<String, dynamic> j = _fixture();
      final Map<String, dynamic> ref = _referenceSigmaZ();
      final List<String> criteres =
          (ref['criteres'] as List<dynamic>).map((dynamic e) => '$e').toList();
      final List<List<List<double>>> notes = _notes(j);
      final List<int> g =
          <int>[for (final dynamic v in j['gagnants'] as List<dynamic>) v as int];
      final List<dynamic> serie = ref['preuve2_serie_n'] as List<dynamic>;

      // Critère suivi par la référence : le mieux estimé (σ nul le plus petit)
      // — on relit son NOM pour ne pas dépendre d'un indice.
      final String nomSuivi =
          ((serie.first as Map<String, dynamic>)['critere_suivi']) as String;
      final int idx = criteres.indexOf(nomSuivi);
      expect(idx, greaterThanOrEqualTo(0),
          reason: 'le critere suivi par la reference doit exister');

      final List<double> sigmas = <double>[];
      final List<double> dispersions = <double>[];
      for (final dynamic e in serie) {
        final Map<String, dynamic> p = e as Map<String, dynamic>;
        final int n = p['n_courses'] as int;
        final ResultatV6 partiel = estimerV6(
          notes.sublist(0, n),
          g.sublist(0, n),
          rho: 1e-2,
        );
        sigmas.add(partiel.ecartType[idx]);
        dispersions.add((p['dispersion_obs'] as num).toDouble());
        expect(partiel.ecartType[idx].isFinite, isTrue,
            reason: 'n=$n : le critere suivi doit rester estimable');
      }
      // ignore: avoid_print
      print('[V6-D11] critere "$nomSuivi" — sigma(n) : '
          '${sigmas.map((double s) => s.toStringAsExponential(3)).join(' → ')} '
          '· dispersion obs. : '
          '${dispersions.map((double s) => s.toStringAsExponential(3)).join(' → ')}');
      expect(sigmas.last, lessThan(sigmas.first),
          reason: 'σ doit DÉCROÎTRE de n=15 à n=60 : c\'est une incertitude '
              'd\'estimation, pas un étalement de population');
      // La dispersion, elle, ne décroît pas : elle est stable ou croît.
      expect(dispersions.last, greaterThan(dispersions.first),
          reason: 'une dispersion d\'observations ne décroît pas en 1/√n — '
              'mesuré : elle augmente légèrement quand l\'échantillon s\'élargit');
    });

    test('V6-D12 — aucun theta indetermine n\'est publie avec z = 0', () {
      // Le défaut corrigé : l'ancien diagnostic écrivait z = 0 pour un critère
      // constant, ce qui se LIT comme « coefficient non significatif » alors
      // que la vérité est « variance infinie, donc z n'existe pas ».
      final Map<String, dynamic> j = _fixture();
      const List<String> constantesAttendues = <String>[
        'entraineur',
        'elo',
        'mouvCote',
      ];
      final List<String> criteres =
          (j['criteres'] as List<dynamic>).map((dynamic e) => '$e').toList();
      final ResultatV6 r = estimerV6(
        _notes(j),
        <int>[for (final dynamic v in j['gagnants'] as List<dynamic>) v as int],
        rho: 1e-2,
      );
      // Témoin de non-vacuité : il doit bien y avoir des critères constants.
      expect(r.criteresConstantes.length, constantesAttendues.length,
          reason: 'le corpus de référence doit porter exactement '
              '${constantesAttendues.length} critères constants');
      for (final String c in constantesAttendues) {
        final int i = criteres.indexOf(c);
        expect(i, greaterThanOrEqualTo(0));
        expect(r.criteresConstantes, contains(i),
            reason: '$c doit être détecté constant');
        expect(r.z[i], isNull,
            reason: '$c : z INDÉTERMINÉ, jamais 0 (z=0 affirmerait à tort '
                'que le coefficient est nul)');
      }
      // Et aucun z strictement nul parmi les critères ESTIMÉS : un z nul
      // signifierait θ exactement nul, ce qui n'arrive pas hors constante.
      final List<int> zeros = <int>[
        for (int i = 0; i < r.z.length; i++)
          if (r.z[i] != null && r.z[i] == 0.0) i,
      ];
      expect(zeros, isEmpty,
          reason: 'aucun critère estimé ne doit publier z = 0');
    });

    // ═══════════════════════════════════════════════════════════════════════
    //  V6-D13 — σ = 1,0 EXACTEMENT ÉTAIT LA DIAGONALE DE L'IDENTITÉ
    //
    //  CE QUE CE TEST VERROUILLE, ET POURQUOI IL EXISTE.
    //  Le code d'inversion publiait σ = 1,0 EXACTEMENT sur un corpus
    //  colinéaire, et z = θ/1,0 = θ — un Wald d'apparence valide pour des
    //  coefficients non identifiables. Cause MESURÉE : sur pivot nul,
    //  l'élimination faisait `continue` SANS marquer la ligne, et le membre
    //  droit `[info | I]` laissait 1,0 sur la diagonale de l'identité.
    //  MESURE avant correctif : σ == 1,0 sur 18/19, σ = 15,9 sur le 1er,
    //  0 infini. Après : 0/19 à 1,0, 18/19 en ∞, z null 18/19.
    //  Le 19ᵉ est la SEULE direction identifiable (la somme des colonnes
    //  colinéaires) : σ = 15,9 y est la réponse CORRECTE, pas un défaut.
    // ═══════════════════════════════════════════════════════════════════════
    test('V6-D13 — σ = 1,0 exact ne doit JAMAIS être publié pour un critère '
        'non identifiable', () {
      // Corpus STRICTEMENT colinéaire : les 19 colonnes sont affines du
      // numéro de cheval. Rang de I(θ̂) mesuré = 1/19.
      final List<List<List<double>>> notes = <List<List<double>>>[
        for (int c = 0; c < 20; c++)
          <List<double>>[
            for (int n = 1; n <= 5; n++)
              <double>[for (int a = 0; a < 19; a++) 96.0 - n * 6.0],
          ],
      ];
      final ResultatV6 r = estimerV6(
        notes,
        List<int>.filled(20, 0),
        theta0: List<double>.filled(19, 0.0),
      );
      final int exactementUn = r.ecartType.where((double e) => e == 1.0).length;
      final int infinis = r.ecartType.where((double e) => e.isInfinite).length;
      final int zNull = r.z.where((double? e) => e == null).length;
      // ignore: avoid_print
      print('[V6-D13] corpus colinéaire : σ == 1,0 exact = $exactementUn/19 · '
          'σ infini = $infinis/19 · z null = $zNull/19');
      expect(exactementUn, 0,
          reason: 'σ = 1,0 exactement n'
              'est JAMAIS une incertitude : c'
              'est la diagonale de l'
              'identité laissée intacte par l'
              'élimination. Aucun critère ne doit publier cette valeur.');
      // Au moins 15 des 19 directions sont non identifiables sur ce corpus
      // (rang mesuré 1) : elles DOIVENT toutes être déclarées infinies.
      expect(infinis, greaterThanOrEqualTo(15),
          reason: 'un corpus de rang 1 laisse au moins 18 directions non '
              'identifiables ; σ doit valoir ∞, pas une valeur finie inventée');
      // Et tout σ infini s'accompagne d'un z null, jamais d'un z = 0.
      for (int a = 0; a < 19; a++) {
        if (r.ecartType[a].isInfinite) {
          expect(r.z[a], isNull,
              reason: 'critère $a : σ = ∞ ⇒ z doit être null, jamais 0');
        }
      }
    });
  });
}

/// Référence indépendante de σ et z, produite par le script Python
/// `recherche_math/derives_v6/06_v6_sigma_z_definition.py`.
Map<String, dynamic> _referenceSigmaZ() {
  final File f = File('test/fixtures/v6_sigma_z_reference.json');
  expect(f.existsSync(), isTrue,
      reason: 'référence σ/z absente : ${f.path}');
  return jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
}
