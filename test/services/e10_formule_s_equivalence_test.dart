// É10 renforcée — formule S : le B utilisé est-il le C(t₀) authentique ?
//
//   Formulation de référence : S_i(t) = B_i + [C_i(t) − C_i(t₀)] + λ·E_i(t)
//   Implémentation           : S_i(t) = B_i + [C_i(t) − B_i]     + λ·E_i(t)
//
// Les deux coïncident si et seulement si B_i = C_i(t₀). Ce fichier MESURE les
// conditions de cette égalité, sans modifier le moteur ni aucun paramètre :
//
//   FS-01  numérique   : B est le brut de production, sans arrondi ni
//                        transformation, et survit à la sérialisation ;
//   FS-02  mathématique: recalculé avec les faits de T₀, C(t₀) redonne B ;
//   FS-03  mathématique: … y compris après un apprentissage (poids figés) ;
//   FS-04  temporelle  : … SAUF si l'état ELO a changé depuis T₀ — l'ELO
//                        n'est pas figé dans l'instantané (constat) ;
//   FS-05  NA-16       : S = C à l'arrondi flottant près, écart mesuré ;
//   FS-06  NA-16       : cet écart ne change aucun rang.
// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/elo_service.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/services/instantane_t0.dart';

final DateTime _t0 = DateTime(2026, 11, 22, 12, 0);

ZtPartant _p(int n, {String? cote, String? musique}) => ZtPartant(
      numero: '$n',
      nom: 'CHEVAL_$n',
      driver: 'D$n',
      entraineur: 'E$n',
      proprietaire: 'P$n',
      gains: '${1000 * n}',
      record: '1\'10"${n % 10}',
      musique: musique ?? '1a2a3a${(n % 5) + 1}a',
      cote: cote ?? '${3.0 + n}',
      ageSexe: '5 M',
      poids: 57.0 + n,
      placeDepartInt: n,
      joursRepos: 10 + n,
      hippodromeActuel: 'VINCENNES',
      statsJockeyCsv: 'J$n|15|40|12',
      statsHippodromeCsv: 'V|20|45|15',
      statsEntraineurCsv: 'E$n|12|33|8',
      eloRating: 1500.0 + n * 12.0,
      eloNbCourses: 18,
      eloVariationMois: 3.0,
      statsTerrainCsv: 'bon|6|2|4',
      gainsDernierAn: n * 5000,
    );

ZtCourse _course({List<ZtPartant>? partants}) => ZtCourse(
      numCourse: 3,
      anchor: 'R1C3',
      nom: 'PRIX_FS',
      heure: '14:15',
      distance: '2700',
      prix: '50000',
      type: 'Trot Attelé',
      piste: 'Sable',
      categorie: 'D',
      isQuinte: true,
      pronosticZt: const <int>[1, 2, 3, 4, 5],
      partants: partants ?? List<ZtPartant>.generate(9, (i) => _p(i + 1)),
      dateStr: '22112026',
    );

InstantaneT0 _instantane(ZtCourse c) {
  final capture = IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0);
  expect(capture.capturee, isTrue);
  return capture.instantane!;
}

ResultatControleT0 _controle(ZtCourse c, InstantaneT0 inst) =>
    IaPronosticEngine.controlerCourseT0(c, inst,
        mode: ModeControleT0.actualisation, instantReference: _t0);

double _ecartMax(Iterable<ScoreControleT0> scores,
        double Function(ScoreControleT0) f) =>
    scores.fold<double>(0, (m, s) => f(s).abs() > m ? f(s).abs() : m);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    EloService.instance.viderMemoirePourResetComplet();
    await IaMemoryService.instance.recharger();
  });
  tearDown(() => EloService.instance.viderMemoirePourResetComplet());

  test('FS-01 — B est le brut de production, exact, et survit au stockage',
      () {
    final c = _course();
    final inst = _instantane(c);
    final res = _controle(c, inst);
    expect(res.scores.length, c.partants.length);
    final brutsFiges = <String, double>{
      for (final b in inst.bruts) b.numero: b.scoreBrut,
    };
    for (final s in res.scores) {
      // Égalité BIT À BIT : aucune tolérance.
      expect(s.brutT0, brutsFiges[s.numero],
          reason: 'B du n° ${s.numero} n\'est pas le brut figé');
    }
    // Aller-retour par le texte conservé : mêmes doubles, bit à bit.
    final relu = InstantaneT0.fromJson(
        jsonDecode(jsonEncode(inst.toJson())) as Map<String, dynamic>);
    for (final b in relu.bruts) {
      expect(b.scoreBrut, brutsFiges[b.numero],
          reason: 'la sérialisation a modifié le brut du n° ${b.numero}');
    }
    expect(relu.calculerEmpreinte(), inst.calculerEmpreinte());
  });

  test('FS-02 — avec les faits de T₀, C(t₀) recalculé redonne B', () {
    final c = _course();
    final inst = _instantane(c);
    final res = _controle(c, inst);
    final double ecart = _ecartMax(res.scores, (s) => s.brutT - s.brutT0);
    print('FS-02 ecart max |C(t0) - B| = $ecart');
    expect(ecart, lessThanOrEqualTo(kToleranceRejeuT0));
    expect(_ecartMax(res.scores, (s) => s.differentiel),
        lessThanOrEqualTo(kToleranceRejeuT0),
        reason: 'aucun fait n\'a changé : le différentiel doit être nul');
  });

  test('FS-03 — … y compris après un apprentissage (poids figés)', () async {
    final c = _course();
    final inst = _instantane(c);
    await IaMemoryService.instance.enregistrerPronostic(
      courseKey: 'R1C3_22112026',
      course: c,
      partantsClasses: IaPronosticEngine.analyserCourse(c),
      scoresCriteresMap: IaPronosticEngine.extraireScoresCriteres(c),
    );
    await IaMemoryService.instance.enregistrerResultat(
      courseKey: 'R1C3_22112026',
      arriveeReelle: const <int>[3, 1, 2, 5, 4],
    );
    final res = _controle(c, inst);
    final double ecart = _ecartMax(res.scores, (s) => s.brutT - s.brutT0);
    print('FS-03 ecart max |C(t0) - B| apres apprentissage = $ecart');
    expect(ecart, lessThanOrEqualTo(kToleranceRejeuT0));
  });

  test('FS-04 — CONSTAT : un ELO modifié après T₀ entre dans C(t) − B',
      () async {
    final c = _course();
    final inst = _instantane(c);
    expect(_ecartMax(_controle(c, inst).scores, (s) => s.differentiel),
        lessThanOrEqualTo(kToleranceRejeuT0),
        reason: 'témoin : avant tout changement, le différentiel est nul');

    // Entre T₀ et t, une AUTRE course est courue et met à jour l'ELO des
    // mêmes chevaux. Le programme de la course étudiée, lui, n'a pas changé.
    await EloService.instance.mettreAJourApresArrivee(
      arrivee: const <int>[9, 8, 7, 6, 5, 4, 3, 2, 1],
      partants: c.partants,
      discipline: c.type,
      courseKey: 'R4C1_21112026',
    );
    final res = _controle(c, inst);
    final double ecart = _ecartMax(res.scores, (s) => s.differentiel);
    print('FS-04 ecart max |C(t) - B| apres mise a jour ELO = $ecart');

    // Ce que le code fait aujourd'hui, mesuré et verrouillé ici pour qu'un
    // changement soit visible : l'ELO courant est relu, il n'est pas figé.
    expect(ecart, greaterThan(kToleranceRejeuT0),
        reason: 'l\'état ELO n\'est pas figé dans l\'instantané : sa mise à '
            'jour entre T₀ et t entre dans le différentiel');
    // B, lui, n'a pas bougé : c'est C(t) qui porte le changement.
    final brutsFiges = <String, double>{
      for (final b in inst.bruts) b.numero: b.scoreBrut,
    };
    for (final s in res.scores) {
      expect(s.brutT0, brutsFiges[s.numero]);
    }
  });

  group('NA-16 — S = B + (C − B) en virgule flottante', () {
    // Un champ dont les faits ont changé depuis T₀ : C ≠ B.
    ZtCourse evolue() => _course(partants: <ZtPartant>[
          for (var n = 1; n <= 9; n++)
            _p(n, cote: '${2.5 + n * 1.37}', musique: '${(n % 4) + 1}a1a5a2a'),
        ]);

    test('FS-05 — écart |S − C| mesuré, borné par la tolérance de rejeu', () {
      final inst = _instantane(_course());
      final res = _controle(evolue(), inst);
      expect(_ecartMax(res.scores, (s) => s.differentiel), greaterThan(1e-6),
          reason: 'témoin : les faits ont réellement changé');
      final double ecart = _ecartMax(res.scores, (s) => s.scoreS - s.brutT);
      final int exacts =
          res.scores.where((s) => s.scoreS == s.brutT).length;
      print('FS-05 ecart max |S - C| = $ecart ; '
          'egalite bit a bit : $exacts / ${res.scores.length}');
      // Contrat existant : la tolérance de rejeu, 1e-9. L'écart flottant en
      // est éloigné de plusieurs ordres de grandeur.
      expect(ecart, lessThanOrEqualTo(kToleranceRejeuT0));
      expect(ecart, lessThan(1e-12));
      for (final s in res.scores) {
        expect(s.termeLambda, 0.0, reason: 'λ = 0');
      }
    });

    test('FS-07 — borne de l\'écart sur 100 000 tirages (arithmétique pure)',
        () {
      // Le jeu de FS-05 ne produit aucun écart (9 valeurs). La borne est donc
      // mesurée directement sur l'opération, pour B et C entre 0 et 100.
      final rnd = math.Random(20261212);
      var differents = 0;
      var ecartMax = 0.0;
      for (var i = 0; i < 100000; i++) {
        final double b = rnd.nextDouble() * 100;
        final double c = rnd.nextDouble() * 100;
        final double s = b + (c - b) + kLambdaT0 * kEnergieT0NonCalculee;
        if (s != c) {
          differents++;
          final double e = (s - c).abs();
          if (e > ecartMax) ecartMax = e;
        }
      }
      print('FS-07 S != C : $differents / 100000 ; ecart max = $ecartMax');
      expect(differents, greaterThan(0),
          reason: 'NA-16 : S = C n\'est pas vrai au bit près');
      // 1e-12 est la tolérance d'identité déjà en vigueur pour M1/M2/M3
      // (`MesureM1M2M3.kToleranceIdentite`) ; 1e-9 celle du rejeu.
      expect(ecartMax, lessThan(1e-12));
      expect(ecartMax, lessThan(kToleranceRejeuT0));
    });

    test('FS-06 — le classement par S est celui par C', () {
      final inst = _instantane(_course());
      final res = _controle(evolue(), inst);
      List<String> ordre(double Function(ScoreControleT0) f) =>
          (List<ScoreControleT0>.from(res.scores)
                ..sort((a, b) {
                  final c = f(b).compareTo(f(a));
                  return c != 0 ? c : a.numero.compareTo(b.numero);
                }))
              .map((s) => s.numero)
              .toList();
      expect(ordre((s) => s.scoreS), ordre((s) => s.brutT));
      // Écart minimal entre deux C voisins, comparé à l'écart flottant.
      final tries = res.scores.map((s) => s.brutT).toList()..sort();
      var minEcart = double.infinity;
      for (var i = 1; i < tries.length; i++) {
        final d = tries[i] - tries[i - 1];
        if (d < minEcart) minEcart = d;
      }
      print('FS-06 plus petit ecart entre deux C voisins = $minEcart');
    });
  });
}
