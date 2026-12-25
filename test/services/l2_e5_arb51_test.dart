// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 — LOT 2 / É5 — ARB-51
//  CONTRE-ÉPREUVES A → I : ADMISSIBILITÉ TEMPORELLE DU CRITÈRE R
//
//  ── CE QUE CE FICHIER DÉMONTRE, ET CONTRE QUOI ───────────────────────────
//
//  A. Rejeu T₀ inchangé malgré des mouvements ultérieurs.
//  B. Mouvement acquis AVANT T−10 : admissible dans la fenêtre historique de R.
//  C. Mouvement acquis EXACTEMENT à T−10 : admissible (égalité — contrat PMU-7).
//  D. Mouvement acquis APRÈS T−10 : exclu du calcul verrouillé.
//  E. Mouvement admissible suivi d'un mouvement hors délai : la référence
//     admissible est CONSERVÉE, la tardive ne l'écrase pas.
//  F. Acquisition temporellement indéterminée : aucune admissibilité
//     artificielle.
//  G. Calcul effectué tardivement : aucune fuite temporelle.
//  H. Comportement historique de `scoreCritereR` / `estDansFenetre` INTACT.
//  I. Acquisition PMU maintenue après verrouillage et après validation d'un pari.
//
//  ── RÈGLE DE MESURE ──────────────────────────────────────────────────────
//
//  Toutes les vérifications numériques sont faites avec les POIDS EFFECTIFS
//  réellement figés à T₀ (`inst.parametres.poidsEffectifs`), JAMAIS avec le
//  poids brut 0,06 de la table `IaPoidsAdaptatifs.defaut()`. La distinction est
//  mesurée explicitement en H4 : les deux valeurs sont assertées DIFFÉRENTES,
//  ce qui interdit de réussir par confusion.
//
//  ── HORLOGE ──────────────────────────────────────────────────────────────
//
//  Le moteur de contrôle reçoit désormais `instantReference` : la contre-épreuve
//  G peut donc simuler un calcul mené TRÈS en retard sans toucher à l'horloge
//  système, et sans dépendre du moment où la suite est exécutée.
//
//  ⚠️ Les tests portant sur `estDansFenetre` (historique, qui lit
//     `DateTime.now()` en interne) utilisent une course calée sur l'horloge
//     RÉELLE et VÉRIFIENT leur prémisse. Un test dont la prémisse est fausse
//     doit échouer bruyamment, pas passer à vide.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/admissibilite_temporelle_r.dart';
import 'package:pronostic_hippique/services/cote_tracker_service.dart';
import 'package:pronostic_hippique/services/elo_service.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/services/lecture_externe_t0.dart';

final DateTime _t0 = DateTime.utc(2026, 3, 17, 9, 41, 7, 123);

// ─── Course à heure de départ FIXE (aucune dépendance à l'horloge) ────────
// 22/11/2026 à 14:15 ⇒ départ = DateTime(2026,11,22,14,15), local.
ZtPartant _p(int n) => ZtPartant(
      numero: '$n',
      nom: 'CHEVAL_$n',
      driver: 'D$n',
      entraineur: 'E$n',
      proprietaire: 'P$n',
      gains: '${1000 * n}',
      record: '1\'10"${n % 10}',
      musique: '1a2a3a${(n % 5) + 1}a',
      cote: '${3.0 + n}',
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

ZtCourse _course({int nbPartants = 9, String heure = '14:15'}) => ZtCourse(
      numCourse: 3,
      anchor: 'R1C3',
      nom: 'PRIX_ARB51',
      heure: heure,
      distance: '2700',
      prix: '50000',
      type: 'Trot Attelé',
      piste: 'Sable',
      categorie: 'D',
      isQuinte: true,
      pronosticZt: const [1, 2, 3, 4, 5],
      partants: List.generate(nbPartants, (i) => _p(i + 1)),
      dateStr: '22112026',
    );

String _cle(ZtCourse c) => 'R1C3_${c.dateStr}';

/// Injecte UNE preuve de mouvement pour [numeros], avec un `dernierSnap` placé
/// à [minutesAvantDepart] avant le départ.
///
/// Le mouvement est un COMPOSITE : `coteDebut` .. `coteCourante` sur
/// `[premierSnap, dernierSnap]`. [minutesAvantDepartPremier] place le début.
void _injecter(
  ZtCourse c, {
  required double variationPct,
  required double minutesAvantDepart,
  List<String>? numeros,
  double? minutesAvantDepartPremier,
}) {
  final depart = c.heureDateTime;
  final dernier =
      depart.subtract(Duration(seconds: (minutesAvantDepart * 60).round()));
  final premier = depart.subtract(Duration(
      seconds: ((minutesAvantDepartPremier ??
                  minutesAvantDepart + 5) *
              60)
          .round()));
  final cible = numeros ?? [for (var n = 1; n <= c.partants.length; n++) '$n'];
  CoteTrackerService.instance.chargerMouvementsDepuisMapIsolate(
    <String, dynamic>{
      _cle(c): <Map<String, dynamic>>[
        for (final num in cible)
          <String, dynamic>{
            'numero': num,
            'nom': 'CHEVAL_$num',
            'coteDebut': 5.0,
            'coteCourante': 5.0 * (1 + variationPct / 100.0),
            'variationPct': variationPct,
            'premierSnap': premier.millisecondsSinceEpoch,
            'dernierSnap': dernier.millisecondsSinceEpoch,
            'nbSnapshots': 4,
          },
      ],
    },
  );
}

Future<void> _purger() async {
  CoteTrackerService.instance.arreter();
  await CoteTrackerService.instance.viderCachePourResetComplet();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    EloService.instance.viderMemoirePourResetComplet();
    await _purger();
  });

  tearDown(() async {
    await _purger();
  });

  // ═══════════════════════════════════════════════════════════════════════
  // A — REJEU T₀ INCHANGÉ MALGRÉ DES MOUVEMENTS ULTÉRIEURS
  // ═══════════════════════════════════════════════════════════════════════
  group('A — rejeu T₀ inchangé malgré des mouvements ultérieurs', () {
    test('A1 — aucune lecture de mouvement en rejeu, même admissibles', () {
      final c = _course();
      final capture =
          IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0);
      expect(capture.capturee, isTrue);
      final inst = capture.instantane!;
      expect(inst.bruts.every((b) => b.criteres.mouvCote == 50.0), isTrue,
          reason: 'Prémisse : à T₀, aucune preuve de mouvement n\'existait.');

      // Mouvements ULTÉRIEURS, et même ADMISSIBLES au sens de T−10.
      _injecter(c, variationPct: -60.0, minutesAvantDepart: 15);

      final rejeu = IaPronosticEngine.controlerCourseT0(c, inst);
      expect(rejeu.ecartRejeuBruts, lessThanOrEqualTo(kToleranceRejeuT0),
          reason: 'Écart mesuré : ${rejeu.ecartRejeuBruts}');
      expect(rejeu.ecartRejeuCriteres, lessThanOrEqualTo(kToleranceRejeuT0));
      for (final s in rejeu.scores) {
        expect(s.differentiel, 0.0);
      }
    });

    test('A2 — le rejeu ne DÉCLARE aucune admissibilité', () {
      final c = _course();
      final inst = IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0)
          .instantane!;
      _injecter(c, variationPct: -60.0, minutesAvantDepart: 15);

      final rejeu = IaPronosticEngine.controlerCourseT0(c, inst);
      expect(rejeu.mouvCoteAdmissibilite, isNull,
          reason: 'Le rejeu n\'a consulté AUCUNE donnée de mouvement : il ne '
              'doit donc rien déclarer sur leur admissibilité. Une map non '
              'nulle signalerait une lecture qui n\'a pas eu lieu.');
      expect(rejeu.admissibiliteRDe('1'), isNull);
    });

    test('A3 — rejeu identique AVANT et APRÈS injection massive', () {
      final c = _course();
      final inst = IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0)
          .instantane!;

      final avant = IaPronosticEngine.controlerCourseT0(c, inst);
      // 9 numéros, 3 preuves chacun, mélange admissible/tardif.
      _injecter(c, variationPct: -60.0, minutesAvantDepart: 25);
      _injecter(c, variationPct: 60.0, minutesAvantDepart: 8);
      _injecter(c, variationPct: -20.0, minutesAvantDepart: 1);

      final apres = IaPronosticEngine.controlerCourseT0(c, inst);
      expect(apres.scores.length, avant.scores.length);
      for (var i = 0; i < avant.scores.length; i++) {
        expect(apres.scores[i].numero, avant.scores[i].numero);
        expect(apres.scores[i].brutT, avant.scores[i].brutT,
            reason: 'Le rejeu doit être BIT À BIT identique.');
        expect(apres.scores[i].scoreNormalise, avant.scores[i].scoreNormalise);
        expect(apres.scores[i].rang, avant.scores[i].rang);
      }
      expect(apres.confiance, avant.confiance);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  // B / C / D — LES TROIS POSITIONS VIS-À-VIS DE T−10
  // ═══════════════════════════════════════════════════════════════════════
  group('B/C/D — avant, à, et après la limite T−10', () {
    test('B1 — acquis à T−20 : ADMISSIBLE, score lu tel quel', () {
      final c = _course();
      final inst = IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0)
          .instantane!;
      _injecter(c, variationPct: -60.0, minutesAvantDepart: 20);

      // Instant de référence : 15 min avant le départ ⇒ fenêtre R ouverte
      // ([0, 30] min) et acquisition (20 min avant) déjà disponible.
      final ref = c.heureDateTime.subtract(const Duration(minutes: 15));
      final res = IaPronosticEngine.controlerCourseT0(c, inst,
          mode: ModeControleT0.actualisation, instantReference: ref);

      final adm = res.admissibiliteRDe('1')!;
      expect(adm.admissibilite, AdmissibiliteMouvementR.admissible,
          reason: 'Motif mesuré : ${adm.motif}');
      expect(adm.score, 90.0, reason: '−60 % ⇒ scoreIA = 90.0 (barème lu, '
          'jamais recalculé).');
      expect(adm.variationPct, -60.0);
      // L'acquisition est ANTÉRIEURE au verrou : 20 min > 10 min.
      expect(limiteVerrouillageT10(c)!
              .isAfter(adm.dernierSnap!),
          isTrue,
          reason: 'La preuve doit être strictement avant la limite.');
    });

    test('B2 — acquis à T−20 : le différentiel vaut poids EFFECTIF × 40', () {
      final c = _course();
      final inst = IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0)
          .instantane!;
      _injecter(c, variationPct: -60.0, minutesAvantDepart: 20);
      final ref = c.heureDateTime.subtract(const Duration(minutes: 15));
      final res = IaPronosticEngine.controlerCourseT0(c, inst,
          mode: ModeControleT0.actualisation, instantReference: ref);

      // ⚠️ POIDS EFFECTIF, exigé par la consigne. On vérifie d'abord qu'il
      //    DIFFÈRE du poids brut 0.06, pour que la mesure ne puisse pas
      //    réussir par confusion des deux tables.
      final wEff = inst.parametres.poidsEffectifs['mouvCote']!;
      expect(wEff, isNot(equals(0.06)),
          reason: 'Le poids effectif mesuré est $wEff ; s\'il valait 0.06, la '
              'dérivation ci-dessous ne distinguerait pas les deux tables.');
      expect(wEff, greaterThan(0.0));

      for (final s in res.scores) {
        expect(s.differentiel, closeTo(wEff * (90.0 - 50.0), 1e-9),
            reason: 'N°${s.numero} : différentiel=${s.differentiel}, '
                'attendu=${wEff * 40} (poids EFFECTIF × écart de score).');
      }
    });

    test('C1 — acquis EXACTEMENT à T−10 : ADMISSIBLE (égalité)', () {
      final c = _course();
      final inst = IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0)
          .instantane!;
      final depart = c.heureDateTime;
      final limite = limiteVerrouillageT10(c)!;
      expect(limite, depart.subtract(kFenetreVerrouillageT10));

      // dernierSnap EXACTEMENT égal à la limite.
      CoteTrackerService.instance.chargerMouvementsDepuisMapIsolate(
        <String, dynamic>{
          _cle(c): <Map<String, dynamic>>[
            <String, dynamic>{
              'numero': '1',
              'nom': 'CHEVAL_1',
              'coteDebut': 5.0,
              'coteCourante': 2.0,
              'variationPct': -60.0,
              'premierSnap': limite
                  .subtract(const Duration(minutes: 5))
                  .millisecondsSinceEpoch,
              'dernierSnap': limite.millisecondsSinceEpoch,
              'nbSnapshots': 4,
            },
          ],
        },
      );

      // ★ ARBITRAGE A14 (25/12/2026) — MONTAGE CORRIGÉ, OBJECTIF INCHANGÉ.
      //
      //   Le montage initial plaçait la référence à T−12 alors que la preuve
      //   est acquise à T−10 : la preuve était donc POSTÉRIEURE à l'instant de
      //   l'analyse. Avec les deux bornes simultanées (arbitrage A14 : la plus
      //   restrictive des deux), ce montage rend `exclu` — et c'est correct :
      //   une donnée non encore disponible ne peut pas établir une analyse
      //   référencée à cet instant.
      //
      //   L'OBJECTIF SCIENTIFIQUE DU TÉMOIN EST CONSERVÉ : « l'égalité à T−10
      //   est ADMISE » (contrat PMU-7). Pour le mesurer, la référence est
      //   placée EXACTEMENT à la limite : la preuve, acquise à cet instant, est
      //   alors disponible, et l'égalité des DEUX bornes est éprouvée d'un même
      //   geste (borne effective = T−10 = instant de référence).
      //
      //   ⚠️ Aucune exigence n'est réduite : les assertions quantitatives
      //      (dernierSnap == limite, score == 90.0, cohérence avec
      //      `calculerDisponibiliteT10`) sont intégralement conservées.
      final ref = limite;
      final res = IaPronosticEngine.controlerCourseT0(c, inst,
          mode: ModeControleT0.actualisation, instantReference: ref);

      final adm = res.admissibiliteRDe('1')!;
      expect(adm.admissibilite, AdmissibiliteMouvementR.admissible,
          reason: 'L\'égalité T−10 est ADMISE (contrat PMU-7, '
              '`calculerDisponibiliteT10` : `marge >= kFenetreVerrouillageT10`). '
              'Motif : ${adm.motif}');
      expect(adm.dernierSnap, limite);
      expect(adm.score, 90.0);
      expect(adm.borneEffective, limite,
          reason: 'À T−10 exactement, les deux bornes coïncident : la borne '
              'effective est la limite T−10 elle-même.');

      // Cohérence avec le verdict de disponibilité du contrat existant.
      final verdict = calculerDisponibiliteT10(
          acquisLe: limite, heureDepart: depart);
      expect(verdict.disponibilite, DisponibiliteT10.disponible,
          reason: 'La protection ARB-51 doit être cohérente avec le verdict '
              'T−10 déjà contractuel.');
    });

    test('D1 — acquis à T−9 (après le verrou) : EXCLU', () {
      final c = _course();
      final inst = IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0)
          .instantane!;
      _injecter(c, variationPct: -60.0, minutesAvantDepart: 9);
      final ref = c.heureDateTime.subtract(const Duration(minutes: 9));
      final res = IaPronosticEngine.controlerCourseT0(c, inst,
          mode: ModeControleT0.actualisation, instantReference: ref);

      final adm = res.admissibiliteRDe('1')!;
      expect(adm.admissibilite, AdmissibiliteMouvementR.exclu,
          reason: 'Motif : ${adm.motif}');
      expect(adm.score, isNull,
          reason: 'Aucun score n\'est rendu pour une preuve exclue.');
      expect(adm.scoreOuNull, isNull);
      // Le calcul utilise la valeur neutre, MAIS la déclaration reste `exclu`.
      expect(mouvCoteAdmissibleOuNeutre(adm), 50.0);
    });

    test('D2 — acquis APRÈS LE DÉPART : EXCLU', () {
      final c = _course();
      final inst = IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0)
          .instantane!;
      // 3 minutes APRÈS le départ ⇒ dernierSnap > heureDepart.
      final depart = c.heureDateTime;
      CoteTrackerService.instance.chargerMouvementsDepuisMapIsolate(
        <String, dynamic>{
          _cle(c): <Map<String, dynamic>>[
            <String, dynamic>{
              'numero': '1',
              'nom': 'CHEVAL_1',
              'coteDebut': 5.0,
              'coteCourante': 2.0,
              'variationPct': -60.0,
              'premierSnap': depart
                  .subtract(const Duration(minutes: 5))
                  .millisecondsSinceEpoch,
              'dernierSnap': depart
                  .add(const Duration(minutes: 3))
                  .millisecondsSinceEpoch,
              'nbSnapshots': 4,
            },
          ],
        },
      );
      final ref = depart.subtract(const Duration(minutes: 2));
      final res = IaPronosticEngine.controlerCourseT0(c, inst,
          mode: ModeControleT0.actualisation, instantReference: ref);
      final adm = res.admissibiliteRDe('1')!;
      expect(adm.admissibilite, AdmissibiliteMouvementR.exclu,
          reason: 'Une cote post-départ n\'appartient à aucun pronostic '
              'verrouillé. Motif : ${adm.motif}');
    });

    test('D3 — la valeur neutralisée n\'est PAS déclarée admissible', () {
      final c = _course();
      final inst = IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0)
          .instantane!;
      _injecter(c, variationPct: -60.0, minutesAvantDepart: 9);
      final ref = c.heureDateTime.subtract(const Duration(minutes: 9));
      final res = IaPronosticEngine.controlerCourseT0(c, inst,
          mode: ModeControleT0.actualisation, instantReference: ref);
      final adm = res.admissibiliteRDe('1')!;
      // La valeur vaut 50.0 — la même qu'un critère neutre. Mais l'objet
      // d'admissibilité, lui, dit `exclu` et porte un motif.
      expect(mouvCoteAdmissibleOuNeutre(adm), 50.0);
      expect(adm.estAdmissible, isFalse);
      expect(adm.estExclu, isTrue);
      expect(adm.motif, isNotEmpty);
      expect(adm.dernierSnap, isNotNull,
          reason: 'La preuve existe et est DATÉE : c\'est son rejet qui est '
              'déclaré, pas son absence.');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  // E — ADMISSIBLE PUIS TARDIF : CONSERVATION DE LA RÉFÉRENCE
  // ═══════════════════════════════════════════════════════════════════════
  group('E — mouvement admissible suivi d\'un mouvement hors délai', () {
    test('E1 — la preuve admissible est CONSERVÉE, la tardive écartée', () {
      final c = _course();
      final inst = IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0)
          .instantane!;

      // Deux preuves injectées SIMULTANÉMENT dans le cache, comme le ferait
      // une rétention multi-preuves : une admissible (T−20), une tardive (T−5).
      final depart = c.heureDateTime;
      CoteTrackerService.instance.chargerMouvementsDepuisMapIsolate(
        <String, dynamic>{
          _cle(c): <Map<String, dynamic>>[
            <String, dynamic>{
              'numero': '1',
              'nom': 'CHEVAL_1',
              'coteDebut': 5.0,
              'coteCourante': 2.0, // −60 % ⇒ 90.0
              'variationPct': -60.0,
              'premierSnap': depart
                  .subtract(const Duration(minutes: 26))
                  .millisecondsSinceEpoch,
              'dernierSnap': depart
                  .subtract(const Duration(minutes: 20))
                  .millisecondsSinceEpoch,
              'nbSnapshots': 4,
            },
            <String, dynamic>{
              'numero': '1',
              'nom': 'CHEVAL_1',
              'coteDebut': 2.0,
              'coteCourante': 8.0, // +300 % ⇒ 15.0
              'variationPct': 300.0,
              'premierSnap': depart
                  .subtract(const Duration(minutes: 8))
                  .millisecondsSinceEpoch,
              'dernierSnap': depart
                  .subtract(const Duration(minutes: 5))
                  .millisecondsSinceEpoch,
              'nbSnapshots': 3,
            },
          ],
        },
      );

      final ref = depart.subtract(const Duration(minutes: 4));
      final res = IaPronosticEngine.controlerCourseT0(c, inst,
          mode: ModeControleT0.actualisation, instantReference: ref);
      final adm = res.admissibiliteRDe('1')!;

      expect(adm.admissibilite, AdmissibiliteMouvementR.admissible,
          reason: 'Motif : ${adm.motif}');
      expect(adm.score, 90.0,
          reason: 'La référence admissible (−60 % ⇒ 90.0) doit être '
              'CONSERVÉE, et non remplacée par la tardive (+300 % ⇒ 15.0). '
              'Score obtenu : ${adm.score}');
      expect(adm.dernierSnap,
          depart.subtract(const Duration(minutes: 20)));
      expect(adm.motif, contains('écartée'),
          reason: 'Le motif doit DÉCLARER que la preuve tardive a été écartée.');
    });

    test('E2 — contrôle global : aucune trace de la preuve tardive', () {
      final c = _course(nbPartants: 3);
      final inst = IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0)
          .instantane!;
      final depart = c.heureDateTime;
      CoteTrackerService.instance.chargerMouvementsDepuisMapIsolate(
        <String, dynamic>{
          _cle(c): <Map<String, dynamic>>[
            for (final num in <String>['1', '2', '3']) ...<Map<String, dynamic>>[
              <String, dynamic>{
                'numero': num,
                'nom': 'CHEVAL_$num',
                'coteDebut': 5.0,
                'coteCourante': 2.0,
                'variationPct': -60.0,
                'premierSnap': depart
                    .subtract(const Duration(minutes: 26))
                    .millisecondsSinceEpoch,
                'dernierSnap': depart
                    .subtract(const Duration(minutes: 20))
                    .millisecondsSinceEpoch,
                'nbSnapshots': 2,
              },
              <String, dynamic>{
                'numero': num,
                'nom': 'CHEVAL_$num',
                'coteDebut': 2.0,
                'coteCourante': 8.0,
                'variationPct': 300.0,
                'premierSnap': depart
                    .subtract(const Duration(minutes: 8))
                    .millisecondsSinceEpoch,
                'dernierSnap': depart
                    .subtract(const Duration(minutes: 5))
                    .millisecondsSinceEpoch,
                'nbSnapshots': 2,
              },
            ],
          ],
        },
      );

      final ref = depart.subtract(const Duration(minutes: 4));
      final res = IaPronosticEngine.controlerCourseT0(c, inst,
          mode: ModeControleT0.actualisation, instantReference: ref);

      final wEff = inst.parametres.poidsEffectifs['mouvCote']!;
      for (final s in res.scores) {
        final adm = res.admissibiliteRDe(s.numero)!;
        expect(adm.score, 90.0, reason: 'N°${s.numero} : ${adm.motif}');
        // Le différentiel doit correspondre à 90.0, JAMAIS à 15.0.
        expect(s.differentiel, closeTo(wEff * (90.0 - 50.0), 1e-9),
            reason: 'N°${s.numero} : si la preuve tardive avait écrasé '
                'l\'admissible, le différentiel serait '
                '${wEff * (15.0 - 50.0)}. Mesuré ${s.differentiel}.');
        expect(s.differentiel, isNot(closeTo(wEff * (15.0 - 50.0), 1e-6)));
      }
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  // F — INDÉTERMINATION : AUCUNE ADMISSIBILITÉ ARTIFICIELLE
  // ═══════════════════════════════════════════════════════════════════════
  group('F — acquisition temporellement indéterminée', () {
    test('F1 — aucun mouvement du tout ⇒ INDÉTERMINÉ, pas admissible', () {
      final c = _course();
      final inst = IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0)
          .instantane!;
      final ref = c.heureDateTime.subtract(const Duration(minutes: 15));
      final res = IaPronosticEngine.controlerCourseT0(c, inst,
          mode: ModeControleT0.actualisation, instantReference: ref);
      final adm = res.admissibiliteRDe('1')!;
      expect(adm.admissibilite, AdmissibiliteMouvementR.indetermine,
          reason: 'Motif : ${adm.motif}');
      expect(adm.score, isNull);
      expect(mouvCoteAdmissibleOuNeutre(adm), 50.0);
    });

    test('F2 — horodatage absent (epoch 0) ⇒ INDÉTERMINÉ', () {
      final c = _course();
      final inst = IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0)
          .instantane!;
      CoteTrackerService.instance.chargerMouvementsDepuisMapIsolate(
        <String, dynamic>{
          _cle(c): <Map<String, dynamic>>[
            <String, dynamic>{
              'numero': '1',
              'nom': 'CHEVAL_1',
              'coteDebut': 5.0,
              'coteCourante': 2.0,
              'variationPct': -60.0,
              'premierSnap': 0, // absent
              'dernierSnap': 0, // absent
              'nbSnapshots': 2,
            },
          ],
        },
      );
      final ref = c.heureDateTime.subtract(const Duration(minutes: 15));
      final res = IaPronosticEngine.controlerCourseT0(c, inst,
          mode: ModeControleT0.actualisation, instantReference: ref);
      final adm = res.admissibiliteRDe('1')!;
      expect(adm.admissibilite, AdmissibiliteMouvementR.indetermine,
          reason: 'Un horodatage absent n\'autorise AUCUNE conclusion. '
              'Motif : ${adm.motif}');
      expect(adm.score, isNull);
    });

    test('F3 — horodatages incohérents (fin avant début) ⇒ INDÉTERMINÉ', () {
      final c = _course();
      final inst = IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0)
          .instantane!;
      final depart = c.heureDateTime;
      CoteTrackerService.instance.chargerMouvementsDepuisMapIsolate(
        <String, dynamic>{
          _cle(c): <Map<String, dynamic>>[
            <String, dynamic>{
              'numero': '1',
              'nom': 'CHEVAL_1',
              'coteDebut': 5.0,
              'coteCourante': 2.0,
              'variationPct': -60.0,
              // DERNIER avant PREMIER : incohérent.
              'premierSnap': depart
                  .subtract(const Duration(minutes: 10))
                  .millisecondsSinceEpoch,
              'dernierSnap': depart
                  .subtract(const Duration(minutes: 25))
                  .millisecondsSinceEpoch,
              'nbSnapshots': 3,
            },
          ],
        },
      );
      final ref = depart.subtract(const Duration(minutes: 20));
      final res = IaPronosticEngine.controlerCourseT0(c, inst,
          mode: ModeControleT0.actualisation, instantReference: ref);
      final adm = res.admissibiliteRDe('1')!;
      expect(adm.admissibilite, AdmissibiliteMouvementR.indetermine,
          reason: 'Une preuve à horodatage incohérent ne porte aucune preuve '
              'temporelle. Motif : ${adm.motif}');
    });

    test('F4 — heure de départ indéterminée ⇒ INDÉTERMINÉ', () {
      // dateStr vide ⇒ `heureDateTime` rend la sentinelle 2000.
      final c = ZtCourse(
        numCourse: 3,
        anchor: 'R1C3',
        nom: 'PRIX_SANS_DATE',
        heure: '14:15',
        distance: '2700',
        prix: '50000',
        type: 'Trot Attelé',
        piste: 'Sable',
        categorie: 'D',
        isQuinte: false,
        pronosticZt: const [1, 2, 3],
        partants: List.generate(3, (i) => _p(i + 1)),
        dateStr: '',
      );
      expect(c.heureDateTime.year, kAnneeSentinelleHeureDepart,
          reason: 'Prémisse : la sentinelle est bien 2000.');
      expect(limiteVerrouillageT10(c), isNull,
          reason: 'Aucune limite ne doit être FABRIQUÉE sur une date sentinelle.');
      expect(fenetreRActiveA(c, DateTime.now()), isFalse);

      final adm = selectionnerMouvementAdmissibleR(
        courseKey: 'R1C3_',
        numero: '1',
        course: c,
        instantReference: DateTime.now(),
      );
      expect(adm.admissibilite, AdmissibiliteMouvementR.indetermine,
          reason: 'Motif : ${adm.motif}');
      expect(adm.score, isNull);
    });

    test('F5 — hors fenêtre R à l\'instant de référence ⇒ INDÉTERMINÉ', () {
      final c = _course();
      final inst = IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0)
          .instantane!;
      _injecter(c, variationPct: -60.0, minutesAvantDepart: 20);
      // Instant de référence = 90 min avant le départ : fenêtre R FERMÉE.
      final ref = c.heureDateTime.subtract(const Duration(minutes: 90));
      expect(fenetreRActiveA(c, ref), isFalse);

      final res = IaPronosticEngine.controlerCourseT0(c, inst,
          mode: ModeControleT0.actualisation, instantReference: ref);
      final adm = res.admissibiliteRDe('1')!;
      expect(adm.admissibilite, AdmissibiliteMouvementR.indetermine,
          reason: 'Hors fenêtre, le critère est neutre par CONTRAT '
              'HISTORIQUE — ce n\'est pas une exclusion pour retard. '
              'Motif : ${adm.motif}');
      expect(adm.score, isNull);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  // G — CALCUL TARDIF : AUCUNE FUITE TEMPORELLE
  // ═══════════════════════════════════════════════════════════════════════
  group('G — calcul effectué tardivement', () {
    test('G1 — calcul mené APRÈS le départ : aucune fuite', () {
      final c = _course();
      final inst = IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0)
          .instantane!;
      _injecter(c, variationPct: -60.0, minutesAvantDepart: 20);

      // Calcul mené 5 minutes APRÈS le départ.
      final tardif = c.heureDateTime.add(const Duration(minutes: 5));
      final res = IaPronosticEngine.controlerCourseT0(c, inst,
          mode: ModeControleT0.actualisation, instantReference: tardif);

      final adm = res.admissibiliteRDe('1')!;
      expect(adm.admissibilite, AdmissibiliteMouvementR.indetermine,
          reason: 'Après le départ, la fenêtre R est fermée par le contrat '
              'historique. Motif : ${adm.motif}');
      expect(mouvCoteAdmissibleOuNeutre(adm), 50.0);
      // Et surtout : le calcul tardif ne doit PAS produire un différentiel de
      // 90.0 sous prétexte que la donnée est là.
      final wEff = inst.parametres.poidsEffectifs['mouvCote']!;
      for (final s in res.scores) {
        expect(s.differentiel.abs(),
            lessThan(wEff * (90.0 - 50.0) / 2),
            reason: 'Fuite temporelle : un calcul tardif ne doit pas exploiter '
                'un mouvement comme s\'il était encore admissible.');
      }
    });

    test('G2 — un mouvement POSTÉRIEUR à l\'instant de référence est exclu', () {
      final c = _course();
      final inst = IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0)
          .instantane!;
      // Acquis à T−8 (postérieur au verrou).
      _injecter(c, variationPct: -60.0, minutesAvantDepart: 8);
      // Instant de référence ANTÉRIEUR à cette acquisition : T−20.
      final ref = c.heureDateTime.subtract(const Duration(minutes: 20));
      final res = IaPronosticEngine.controlerCourseT0(c, inst,
          mode: ModeControleT0.actualisation, instantReference: ref);
      final adm = res.admissibiliteRDe('1')!;
      expect(adm.admissibilite, AdmissibiliteMouvementR.exclu,
          reason: 'La donnée n\'existait pas encore à l\'instant de référence '
              'ET viole le verrou T−10. Motif : ${adm.motif}');
    });

    test('G3 — l\'instant de référence change le verdict, pas l\'horloge', () {
      final c = _course();
      final inst = IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0)
          .instantane!;
      // Verrou de référence : le mouvement EST dans le cache vivant avant le
      // rejeu. Le rejeu ne doit malgré tout jamais le consulter.
      _injecter(c, variationPct: -60.0, minutesAvantDepart: 20);
      final rejeu = IaPronosticEngine.controlerCourseT0(c, inst,
          mode: ModeControleT0.rejeu);
      // Le rejeu ne consulta jamais le cache vivant : l'injection postérieure
      // ne peut donc pas modifier son verdict (contre-épreuve G, volet rejeu).
      expect(rejeu.admissibiliteRDe('1'), isNull,
          reason: 'En rejeu, aucune admissibilité n\'est déclarée : les preuves '
              'viennent exclusivement de l\'instantané.');

      final admOuvert = selectionnerMouvementAdmissibleR(
        courseKey: _cle(c),
        numero: '1',
        course: c,
        instantReference: c.heureDateTime.subtract(const Duration(minutes: 15)),
      );
      final admFerme = selectionnerMouvementAdmissibleR(
        courseKey: _cle(c),
        numero: '1',
        course: c,
        instantReference: c.heureDateTime.subtract(const Duration(minutes: 45)),
      );
      expect(admOuvert.admissibilite, AdmissibiliteMouvementR.admissible);
      expect(admFerme.admissibilite, AdmissibiliteMouvementR.indetermine,
          reason: 'Le MÊME cache, le MÊME mouvement : seul l\'instant de '
              'référence diffère. C\'est la preuve que l\'horloge d\'exécution '
              'n\'est pas consultée.');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  // H — COMPORTEMENT HISTORIQUE INTACT
  // ═══════════════════════════════════════════════════════════════════════
  group('H — scoreCritereR et estDansFenetre INCHANGÉS', () {
    test('H1 — signature et sémantique de scoreCritereR inchangées', () {
      // `scoreCritereR` rend `null` hors présence, et `scoreIA` sinon —
      // SANS AUCUN filtre temporel. C'est le comportement historique, et il
      // doit rester ainsi : la protection ARB-51 est AILLEURS.
      final c = _course();
      final cle = _cle(c);
      expect(CoteTrackerService.instance.scoreCritereR(cle, '1'), isNull,
          reason: 'Aucune preuve ⇒ null, comportement historique.');
      // Mouvement TARDIF (T−2) : l'historique le rend QUAND MÊME.
      _injecter(c, variationPct: -60.0, minutesAvantDepart: 2);
      expect(CoteTrackerService.instance.scoreCritereR(cle, '1'), 90.0,
          reason: '⚠️ L\'historique NE filtre PAS par horodatage. C\'est '
              'exactement le comportement mesuré dans le rapport ARB-51, et '
              'il est CONSERVÉ : la correction est propre au moteur de '
              'contrôle.');
      // La protection, elle, refuse cette même preuve.
      final adm = selectionnerMouvementAdmissibleR(
        courseKey: cle,
        numero: '1',
        course: c,
        instantReference: c.heureDateTime.subtract(const Duration(minutes: 1)),
      );
      expect(adm.admissibilite, AdmissibiliteMouvementR.exclu,
          reason: 'Le contraste EST la démonstration : même donnée, verdict '
              'différent selon le composant.');
    });

    test('H2 — la règle recopiée coïncide avec estDansFenetre à l\'instant réel',
        () {
      // estDansFenetre lit DateTime.now(). On cale donc la course sur
      // l'horloge RÉELLE et on vérifie la PRÉMISSE avant de comparer.
      final maintenant = DateTime.now();
      for (final decalage in <int>[0, 15, 29, 31, 45]) {
        final depart = maintenant.add(Duration(minutes: decalage));
        final c = ZtCourse(
          numCourse: 3,
          anchor: 'R1C3',
          nom: 'PRIX_H2',
          heure: '${depart.hour.toString().padLeft(2, '0')}:'
              '${depart.minute.toString().padLeft(2, '0')}',
          distance: '2700',
          prix: '50000',
          type: 'Trot Attelé',
          piste: 'Sable',
          categorie: 'D',
          isQuinte: false,
          pronosticZt: const [1, 2, 3],
          partants: List.generate(3, (i) => _p(i + 1)),
          dateStr: '${depart.day.toString().padLeft(2, '0')}'
              '${depart.month.toString().padLeft(2, '0')}'
              '${depart.year}',
        );
        // ⚠️ `estDansFenetre` utilise `.inMinutes`, qui TRONQUE. On compare
        //    donc la règle recopiée évaluée sur la MÊME horloge, à la minute
        //    près. Un décalage possible de 1 min vient de la troncature et de
        //    l'écoulement du temps entre les deux appels : on tolère ce cas
        //    UNIQUEMENT en comparant à nouveau avec l'horloge relue.
        final hist = CoteTrackerService.instance.estDansFenetre(c);
        final recopie = fenetreRActiveA(c, DateTime.now());
        if (hist != recopie) {
          // Re-mesure : si l'écart persiste, c'est une VRAIE divergence.
          final hist2 = CoteTrackerService.instance.estDansFenetre(c);
          final recopie2 = fenetreRActiveA(c, DateTime.now());
          expect(recopie2, hist2,
              reason: 'DÉFAUT : la règle recopiée (fenetreRActiveA) DIVERGE de '
                  'l\'historique `estDansFenetre` pour un décalage de '
                  '$decalage min. hist=$hist2, recopie=$recopie2');
        }
      }
    });

    test('H3 — la fenêtre de 30 min n\'a pas été déplacée', () {
      // Bornes mesurées : 30 ouvert, 31 fermé.
      final depart = DateTime(2030, 6, 1, 14, 15);
      final c = ZtCourse(
        numCourse: 3,
        anchor: 'R1C3',
        nom: 'PRIX_H3',
        heure: '14:15',
        distance: '2700',
        prix: '50000',
        type: 'Trot Attelé',
        piste: 'Sable',
        categorie: 'D',
        isQuinte: false,
        pronosticZt: const [1, 2, 3],
        partants: List.generate(3, (i) => _p(i + 1)),
        dateStr: '01062030',
      );
      expect(c.heureDateTime, depart);
      expect(fenetreRActiveA(c, depart.subtract(const Duration(minutes: 30))),
          isTrue, reason: '30 min : borne INCLUSIVE, ouverte.');
      expect(fenetreRActiveA(c, depart.subtract(const Duration(minutes: 31))),
          isFalse, reason: '31 min : fermée.');
      expect(fenetreRActiveA(c, depart), isTrue, reason: '0 min : ouverte.');
      expect(fenetreRActiveA(c, depart.add(const Duration(minutes: 1))),
          isFalse, reason: 'Après le départ : fermée.');
      expect(kFenetreActiveCritereRMinutes, 30,
          reason: 'La constante recopiée doit valoir 30, comme l\'historique.');
    });

    test('H4 — table BRUTE (0,06) et poids EFFECTIF sont DISTINCTS et situés',
        () {
      // ⚠️ ERREUR D'ATTENDU CORRIGÉE ICI, APRÈS MESURE — PAS DANS LE CODE.
      //
      //    Un premier jet assertait `inst.parametres.poidsComplets['mouvCote']
      //    == 0.06`. FAUX, et la mesure l'a établi :
      //
      //      IaPoidsAdaptatifs.defaut().mouvCote                        = 0.06
      //      IaPoidsAdaptatifs.defaut().poidsEffectifsPourDiscipline(..)  = 0.06
      //      IaMemoryService.instance.poids.mouvCote (APRÈS reset)        = 0.0436366…
      //
      //    ⇒ `0.06` est le poids de la TABLE BRUTE `defaut()`. Le service, lui,
      //      détient `IaPoidsAdaptatifs.effectif()` (`ia_memory_service.dart`
      //      reset complet), c'est-à-dire la table DÉJÀ normalisée. L'instantané
      //      capture `poids.toJson()` du service : il ne contient donc QUE des
      //      poids effectifs. C'est exactement la distinction que la consigne
      //      impose de ne pas confondre — et la confusion était dans mon
      //      assertion, pas dans le moteur.
      final brut = IaPoidsAdaptatifs.defaut().mouvCote;
      expect(brut, 0.06,
          reason: 'La table BRUTE historique porte bien 0,06, et elle n\'est '
              'pas modifiée.');

      final c = _course();
      final inst = IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0)
          .instantane!;
      final eff = inst.parametres.poidsEffectifs['mouvCote']!;
      final effDansComplets = inst.parametres.poidsComplets['mouvCote'];
      expect(eff, isNot(equals(brut)),
          reason: 'Le poids EFFECTIF ($eff) doit différer du brut ($brut).');
      expect(effDansComplets, eff,
          reason: 'Les poids COMPLETS capturés sont déjà EFFECTIFS : '
              'poidsComplets[mouvCote]=$effDansComplets, '
              'poidsEffectifs[mouvCote]=$eff. Aucun 0,06 ne doit subsister '
              'dans l\'instantané.');

      // Et la somme réellement figée n'est PAS 1,26 : c'est 1,0.
      final sommeEff =
          inst.parametres.poidsEffectifs.values.fold(0.0, (a, b) => a + b);
      expect(sommeEff, closeTo(1.0, 1e-9),
          reason: 'Σ des poids EFFECTIFS figés = $sommeEff. Le total 1,26 '
              'concerne la table BRUTE historique et ne doit PAS être imposé '
              'aux poids effectifs normalisés.');
    });

    test('H5 — la rétention est mesurée : une preuve composite par numéro', () {
      final c = _course();
      _injecter(c, variationPct: -60.0, minutesAvantDepart: 20);
      final mesure = mesurerRetentionMouvements(_cle(c));
      expect(mesure.nbNumerosDistincts, 9);
      expect(mesure.nbPreuvesObservees, 9,
          reason: 'Une preuve par numéro dans le cache réel.');
      expect(mesure.compositeUniqueParCourse, isTrue,
          reason: 'CONSTAT MESURÉ : le cycle de polling REMPLACE la liste '
              '(`cote_tracker_service.dart:602`). Une preuve admissible peut '
              'avoir été écrasée par un cycle postérieur au verrou.');
      expect(mesure.constat, isNotEmpty);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  // I — ACQUISITION MAINENUE APRÈS VERROUILLAGE ET APRÈS PARI
  // ═══════════════════════════════════════════════════════════════════════
  group('I — acquisition maintenue après verrouillage et après pari', () {
    test('I1 — le cache accepte de NOUVELLES preuves après T−10', () {
      final c = _course();
      // Preuve à T−20.
      _injecter(c, variationPct: -60.0, minutesAvantDepart: 20);
      expect(CoteTrackerService.instance.mouvementsPourCourse(_cle(c)).length,
          9);

      // Acquisition APRÈS le verrou : la collecte CONTINUE (doctrine §48.5,
      // PMU-4 : la donnée tardive est CONSERVÉE, non détruite).
      _injecter(c, variationPct: 40.0, minutesAvantDepart: 4);
      final preuves = CoteTrackerService.instance.mouvementsPourCourse(_cle(c));
      expect(preuves.length, greaterThan(9),
          reason: 'L\'acquisition PMU ne doit JAMAIS être interrompue par le '
              'verrouillage du pronostic : §48.5 point 4 et PMU-4.');
      final tardifs = preuves.where((m) =>
          m.dernierSnap.isAfter(limiteVerrouillageT10(c)!)).toList();
      expect(tardifs, isNotEmpty,
          reason: 'Les preuves post-verrou doivent être CONSERVÉES et '
              'datables, donc exploitables pour analyses ultérieures.');
    });

    test('I2 — la donnée tardive conservée n\'entre PAS dans le verrou', () {
      final c = _course();
      final inst = IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0)
          .instantane!;
      _injecter(c, variationPct: -60.0, minutesAvantDepart: 20);
      _injecter(c, variationPct: 40.0, minutesAvantDepart: 4);

      // Lecture de vérification : les DEUX preuves existent bien en cache.
      final preuves = CoteTrackerService.instance.mouvementsPourCourse(_cle(c));
      expect(preuves.where((m) => m.variationPct == -60.0).length, 9);
      expect(preuves.where((m) => m.variationPct == 40.0).length, 9);

      final ref = c.heureDateTime.subtract(const Duration(minutes: 3));
      final res = IaPronosticEngine.controlerCourseT0(c, inst,
          mode: ModeControleT0.actualisation, instantReference: ref);
      for (final s in res.scores) {
        final adm = res.admissibiliteRDe(s.numero)!;
        expect(adm.score, 90.0,
            reason: 'N°${s.numero} : la preuve admissible (−60 % ⇒ 90.0) est '
                'retenue, la tardive (+40 % ⇒ 15.0) est écartée. Motif : '
                '${adm.motif}');
      }
    });

    test('I3 — la conservation de la donnée tardive ne change aucun verdict',
        () async {
      // On compare un monde SANS preuve tardive et un monde AVEC, à instant
      // de référence identique : les verdicts doivent être IDENTIQUES.
      Future<List<AdmissibiliteMouvementR>> verdicts({required bool avecTardif}) async {
        await _purger();
        final c = _course(nbPartants: 3);
        final inst =
            IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0)
                .instantane!;
        _injecter(c, variationPct: -60.0, minutesAvantDepart: 20);
        if (avecTardif) {
          _injecter(c, variationPct: 40.0, minutesAvantDepart: 4);
        }
        final ref = c.heureDateTime.subtract(const Duration(minutes: 3));
        final res = IaPronosticEngine.controlerCourseT0(c, inst,
            mode: ModeControleT0.actualisation, instantReference: ref);
        return <AdmissibiliteMouvementR>[
          for (final s in res.scores) res.admissibiliteRDe(s.numero)!.admissibilite,
        ];
      }

      final sans = await verdicts(avecTardif: false);
      final avec = await verdicts(avecTardif: true);
      expect(avec, sans,
          reason: 'La présence d\'une preuve tardive ne doit modifier AUCUN '
              'verdict : $sans vs $avec');
      expect(sans.every((v) => v == AdmissibiliteMouvementR.admissible), isTrue);
    });
  });
}
