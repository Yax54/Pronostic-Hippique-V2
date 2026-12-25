// ═══════════════════════════════════════════════════════════════════════════
//  AUDIT 25/12/2026 — CONSTAT A14, ARBITRAGE §2 ET §3
//  CONTRE-ÉPREUVES TEMPORELLES : LES DEUX BORNES SIMULTANÉES
//
//  ── LE CONTRAT (arbitrage du 25/12/2026, §2) ─────────────────────────────
//  Pour toute analyse soumise au verrou T−10, DEUX conditions simultanées :
//      · `dernierSnap <= instantReference`      (rien d'après l'analyse)
//      · `dernierSnap <= limiteVerrouillageT10` (verrou PMU-7)
//  La BORNE EFFECTIVE est la PLUS RESTRICTIVE des deux.
//  L'égalité est admise aux deux bornes (`!isAfter`).
//
//  ── CE QUE CE FICHIER DÉMONTRE ───────────────────────────────────────────
//  P1  MONTAGE INITIAL (référence T−19,5 / observation T−15) : l'observation,
//      acquise AVANT le verrou mais APRÈS l'instant de référence, est
//      déclarée `exclu` avec `horsInstantReference == true`, et son exclusion
//      est EFFECTIVE : les scores normalisés et le classement sont identiques
//      à ceux d'une course SANS aucune preuve (aucune influence indue).
//  P2  CAS DE LA SONDE (référence T−20 / observation T−12) : respecte le
//      verrou T−10, viole la référence ⇒ exclusion effective.
//  P3  CAS LIMITES D'ÉGALITÉ : observation == instant de référence ⇒
//      admissible ; observation == limite T−10 ⇒ admissible ; +1 ms au-delà
//      de la borne effective ⇒ exclue.
//  P4  CONTRE-ÉPREUVE DE CONSERVATION : une observation réellement admissible
//      conserve son INFLUENCE, et exactement `poidsEffectif × 40`.
//  P5  MODES : en rejeu, aucune admissibilité n'est déclarée (le contrat T0
//      est préservé) ; en actualisation, la déclaration est systématique.
//  P6  GARDES : la borne effective est `min(référence, limite)`, jamais
//      l'une des deux seulement.
//
//  ⚠️ Aucune formule n'est touchée : ni barème, ni poids, ni fenêtre 30 min,
//     ni les sept seuils D4.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/admissibilite_temporelle_r.dart';
import 'package:pronostic_hippique/services/cote_tracker_service.dart';
import 'package:pronostic_hippique/services/elo_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';

final DateTime _t0 = DateTime.utc(2026, 11, 22, 8, 0, 0);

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

ZtCourse _course({int nbPartants = 9}) => ZtCourse(
      numCourse: 3,
      anchor: 'R1C3',
      nom: 'PRIX_A14_BORNES',
      heure: '14:15',
      distance: '2700',
      prix: '50000',
      type: 'Trot Attelé',
      piste: 'Sable',
      categorie: 'D',
      isQuinte: true,
      pronosticZt: const <int>[1, 2, 3, 4, 5],
      partants: List<ZtPartant>.generate(nbPartants, (int i) => _p(i + 1)),
      dateStr: '22112026',
    );

String _cle(ZtCourse c) => 'R1C3_${c.dateStr}';

/// Injecte UNE preuve par partant, de `dernierSnap` EXACTEMENT [dernierSnap].
///
/// [numeros] vaut par défaut TOUT le champ : une preuve ne concernant qu'un
/// numéro laisserait les autres à leur différentiel nul, et une assertion
/// « le différentiel vaut poidsEffectif × 40 pour tous » ne mesurerait alors
/// plus l'effet du critère R mais l'absence de preuve.
void _injecterA({
  required ZtCourse c,
  required DateTime dernierSnap,
  double variationPct = -60.0,
  List<String>? numeros,
}) {
  final List<String> cible =
      numeros ?? <String>[for (var n = 1; n <= c.partants.length; n++) '$n'];
  CoteTrackerService.instance.chargerMouvementsDepuisMapIsolate(
    <String, dynamic>{
      _cle(c): <Map<String, dynamic>>[
        for (final String numero in cible)
          <String, dynamic>{
            'numero': numero,
            'nom': 'CHEVAL_$numero',
            'coteDebut': 5.0,
            'coteCourante': 5.0 * (1 + variationPct / 100.0),
            'variationPct': variationPct,
            'premierSnap': dernierSnap
                .subtract(const Duration(minutes: 5))
                .millisecondsSinceEpoch,
            'dernierSnap': dernierSnap.millisecondsSinceEpoch,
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
  //  P1 — MONTAGE INITIAL : référence T−19,5 / observation T−15
  // ═══════════════════════════════════════════════════════════════════════
  test('P1 — référence T−19,5 / observation T−15 : EXCLUE, et son exclusion '
      'est EFFECTIVE (aucune influence indue)', () {
    final c = _course();
    final departure = c.heureDateTime;
    final limite = limiteVerrouillageT10(c)!;

    // Référence 19,5 min avant le départ ; observation acquise à T−15.
    final DateTime ref = departure.subtract(
        const Duration(seconds: 19 * 60 + 30));
    final DateTime observation = departure.subtract(const Duration(minutes: 15));

    // PRÉMISSES, vérifiées plutôt que supposées.
    expect(observation.isBefore(limite), isTrue,
        reason: 'l\'observation est ANTÉRIEURE au verrou T−10 : le verrou '
            'seul ne la rejetterait pas.');
    expect(observation.isAfter(ref), isTrue,
        reason: 'l\'observation est POSTÉRIEURE à l\'instant de référence : '
            'elle n\'était pas disponible pour une analyse référencée là.');
    expect(ref.isBefore(limite), isTrue,
        reason: 'la borne effective est donc l\'instant de référence.');

    final inst = IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0)
        .instantane!;

    // ── Mesure SANS aucune preuve : c'est la référence de comparaison.
    final sansPreuve = IaPronosticEngine.controlerCourseT0(c, inst,
        mode: ModeControleT0.actualisation, instantReference: ref);

    _injecterA(c: c, dernierSnap: observation);

    final avecPreuve = IaPronosticEngine.controlerCourseT0(c, inst,
        mode: ModeControleT0.actualisation, instantReference: ref);

    final adm = avecPreuve.admissibiliteRDe('1')!;
    expect(adm.admissibilite, AdmissibiliteMouvementR.exclu,
        reason: 'une observation postérieure à l\'instant de référence est '
            'EXCLUE du calcul correspondant. Motif mesuré : ${adm.motif}');
    expect(adm.horsInstantReference, isTrue,
        reason: '★ l\'exclusion vient de l\'INSTANT DE RÉFÉRENCE, non du '
            'verrou T−10 — la déclaration doit le dire.');
    expect(adm.borneEffective, ref,
        reason: '★ la borne effective est la plus restrictive des deux : '
            'l\'instant de référence (${ref.toIso8601String()}).');
    expect(adm.scoreOuNull, isNull,
        reason: 'aucun score n\'est rendu pour une preuve exclue');
    expect(mouvCoteAdmissibleOuNeutre(adm), 50.0,
        reason: 'la valeur neutre du contrat historique est employée');

    // ── ABSENCE D'INFLUENCE INDUE, mesurée sur les scores NORMALISÉS et le
    //    CLASSEMENT, pas seulement sur la déclaration.
    expect(avecPreuve.scores.length, sansPreuve.scores.length);
    for (var i = 0; i < sansPreuve.scores.length; i++) {
      final a = sansPreuve.scores[i];
      final b = avecPreuve.scores[i];
      expect(b.numero, a.numero);
      expect(b.brutT, a.brutT,
          reason: '★ N°${a.numero} : une preuve exclue ne doit PAS entrer '
              'dans le calcul. brutT ${b.brutT} ≠ ${a.brutT}.');
      expect(b.scoreNormalise, a.scoreNormalise,
          reason: '★ N°${a.numero} : score normalisé inchangé.');
      expect(b.rang, a.rang,
          reason: '★ N°${a.numero} : le classement est inchangé.');
    }
    expect(avecPreuve.confiance, sansPreuve.confiance,
        reason: 'la confiance ne doit pas bouger sur une donnée exclue.');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  P2 — CAS DE LA SONDE : référence T−20 / observation T−12
  // ═══════════════════════════════════════════════════════════════════════
  test('P2 — référence T−20 / observation T−12 : respecte T−10 mais viole la '
      'référence ⇒ exclusion effective', () {
    final c = _course();
    final departure = c.heureDateTime;
    final limite = limiteVerrouillageT10(c)!;

    final DateTime ref = departure.subtract(const Duration(minutes: 20));
    final DateTime observation = departure.subtract(const Duration(minutes: 12));

    expect(observation.isBefore(limite), isTrue,
        reason: 'PRÉMISSE : T−12 respecte le verrou T−10.');
    expect(observation.isAfter(ref), isTrue,
        reason: 'PRÉMISSE : T−12 viole l\'instant de référence T−20.');

    final inst = IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0)
        .instantane!;

    final sansPreuve = IaPronosticEngine.controlerCourseT0(c, inst,
        mode: ModeControleT0.actualisation, instantReference: ref);

    _injecterA(c: c, dernierSnap: observation);

    final avecPreuve = IaPronosticEngine.controlerCourseT0(c, inst,
        mode: ModeControleT0.actualisation, instantReference: ref);

    final adm = avecPreuve.admissibiliteRDe('1')!;
    expect(adm.admissibilite, AdmissibiliteMouvementR.exclu,
        reason: '★ le verrou T−10 seul l\'aurait ADMISE : c\'est l\'instant de '
            'référence qui l\'exclut. Motif : ${adm.motif}');
    expect(adm.horsInstantReference, isTrue);
    expect(adm.borneEffective, ref);
    expect(mouvCoteAdmissibleOuNeutre(adm), 50.0);

    // Exclusion EFFECTIVE : le différentiel est celui de la valeur neutre.
    for (final s in avecPreuve.scores) {
      expect(s.differentiel, 0.0,
          reason: '★ N°${s.numero} : la valeur neutre ne produit aucun '
              'différentiel. Mesuré ${s.differentiel}.');
    }
    for (var i = 0; i < sansPreuve.scores.length; i++) {
      expect(avecPreuve.scores[i].brutT, sansPreuve.scores[i].brutT);
      expect(avecPreuve.scores[i].rang, sansPreuve.scores[i].rang);
    }
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  P3 — CAS LIMITES D'ÉGALITÉ AUX BORNES
  // ═══════════════════════════════════════════════════════════════════════
  group('P3 — égalités aux bornes', () {
    test('P3a — observation EXACTEMENT à l\'instant de référence : ADMISE', () {
      final c = _course();
      final DateTime depart = c.heureDateTime;
      final DateTime ref = depart.subtract(const Duration(minutes: 20));

      final inst = IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0)
          .instantane!;
      _injecterA(c: c, dernierSnap: ref);

      final res = IaPronosticEngine.controlerCourseT0(c, inst,
          mode: ModeControleT0.actualisation, instantReference: ref);
      final adm = res.admissibiliteRDe('1')!;

      expect(adm.admissibilite, AdmissibiliteMouvementR.admissible,
          reason: '★ l\'égalité à l\'instant de référence est admise : la '
              'donnée acquise à cet instant est disponible pour l\'analyse '
              'référencée là. Motif : ${adm.motif}');
      expect(adm.dernierSnap, ref);
      expect(adm.borneEffective, ref);
      expect(adm.horsInstantReference, isFalse);
      expect(adm.score, 90.0);
    });

    test('P3b — observation EXACTEMENT à T−10 : ADMISE (PMU-7)', () {
      final c = _course();
      final DateTime limite = limiteVerrouillageT10(c)!;
      // Référence = la limite : les deux bornes coïncident.
      final inst = IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0)
          .instantane!;
      _injecterA(c: c, dernierSnap: limite);

      final res = IaPronosticEngine.controlerCourseT0(c, inst,
          mode: ModeControleT0.actualisation, instantReference: limite);
      final adm = res.admissibiliteRDe('1')!;

      expect(adm.admissibilite, AdmissibiliteMouvementR.admissible,
          reason: 'Motif : ${adm.motif}');
      expect(adm.borneEffective, limite,
          reason: '★ à T−10 exactement, les deux bornes coïncident : la borne '
              'effective est la limite T−10.');
      expect(adm.score, 90.0);
    });

    test('P3c — 1 milliseconde APRÈS l\'instant de référence (ref < limite) : '
        'EXCLUE', () {
      final c = _course();
      final DateTime depart = c.heureDateTime;
      final DateTime ref = depart.subtract(const Duration(minutes: 20));
      final DateTime limite = limiteVerrouillageT10(c)!;
      final DateTime justeApres = ref.add(const Duration(milliseconds: 1));

      expect(justeApres.isBefore(limite), isTrue,
          reason: 'PRÉMISSE : la milliseconde suivante est encore avant le '
              'verrou T−10 — seule la référence l\'exclut.');

      final inst = IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0)
          .instantane!;
      _injecterA(c: c, dernierSnap: justeApres);

      final res = IaPronosticEngine.controlerCourseT0(c, inst,
          mode: ModeControleT0.actualisation, instantReference: ref);
      final adm = res.admissibiliteRDe('1')!;

      expect(adm.admissibilite, AdmissibiliteMouvementR.exclu,
          reason: '★ la borne est INCLUSIVE (`!isAfter`), donc 1 ms au-delà '
              'est déjà exclue. Motif : ${adm.motif}');
      expect(adm.horsInstantReference, isTrue);
      expect(adm.borneEffective, ref);
    });

    test('P3d — 1 milliseconde APRÈS T−10 (référence = limite) : EXCLUE', () {
      final c = _course();
      final DateTime limite = limiteVerrouillageT10(c)!;
      final DateTime justeApres = limite.add(const Duration(milliseconds: 1));

      final inst = IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0)
          .instantane!;
      _injecterA(c: c, dernierSnap: justeApres);

      final res = IaPronosticEngine.controlerCourseT0(c, inst,
          mode: ModeControleT0.actualisation, instantReference: limite);
      final adm = res.admissibiliteRDe('1')!;

      expect(adm.admissibilite, AdmissibiliteMouvementR.exclu,
          reason: 'Motif : ${adm.motif}');
      expect(adm.horsInstantReference, isFalse,
          reason: '★ ici l\'exclusion vient du VERROU T−10, pas de la '
              'référence (elles coïncident) : la déclaration distingue.');
      expect(adm.borneEffective, limite);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  P4 — CONTRE-ÉPREUVE DE CONSERVATION DIFFÉRENTIELLE
  // ═══════════════════════════════════════════════════════════════════════
  test('P4 — contre-épreuve : une observation ADMISSIBLE conserve son '
      'influence, exactement poidsEffectif × 40', () {
    final c = _course();
    final DateTime depart = c.heureDateTime;
    final DateTime ref = depart.subtract(const Duration(minutes: 20));
    final DateTime observation = depart.subtract(const Duration(minutes: 25));

    expect(observation.isBefore(ref), isTrue,
        reason: 'PRÉMISSE : l\'observation est ANTÉRIEURE à la référence, '
            'donc disponible.');
    expect(observation.isBefore(limiteVerrouillageT10(c)!), isTrue,
        reason: 'PRÉMISSE : et antérieure au verrou T−10.');

    final inst = IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0)
        .instantane!;

    final double wEff = inst.parametres.poidsEffectifs['mouvCote']!;
    expect(wEff, isNot(equals(0.06)),
        reason: 'PRÉMISSE : le poids employé est le poids EFFECTIF, jamais la '
            'table brute 0,06 — sinon la dérivation ne prouverait rien.');

    _injecterA(c: c, dernierSnap: observation);

    final res = IaPronosticEngine.controlerCourseT0(c, inst,
        mode: ModeControleT0.actualisation, instantReference: ref);
    final adm = res.admissibiliteRDe('1')!;

    expect(adm.admissibilite, AdmissibiliteMouvementR.admissible,
        reason: 'Motif : ${adm.motif}');
    expect(adm.score, 90.0, reason: '−60 % ⇒ 90,0 (barème lu, non recalculé)');

    for (final s in res.scores) {
      expect(s.differentiel, closeTo(wEff * (90.0 - 50.0), 1e-9),
          reason: '★ N°${s.numero} : différentiel=${s.differentiel}, attendu '
              '${wEff * 40} — une observation admissible DOIT peser, et de '
              'l\'ampleur exacte du poids effectif.');
    }
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  P5 — CONTRATS DES MODES
  // ═══════════════════════════════════════════════════════════════════════
  test('P5 — le mode rejeu ne déclare AUCUNE admissibilité (contrat T0 '
      'préservé)', () {
    final c = _course();
    final DateTime depart = c.heureDateTime;
    final inst = IaPronosticEngine.analyserCourseAvecBruts(c, instantT0: _t0)
        .instantane!;

    // Une preuve parfaitement admissible en actualisation.
    _injecterA(c: c, dernierSnap: depart.subtract(const Duration(minutes: 25)));

    final rejeu = IaPronosticEngine.controlerCourseT0(c, inst);
    expect(rejeu.mode, ModeControleT0.rejeu);
    expect(rejeu.mouvCoteAdmissibilite, isNull,
        reason: '★ le rejeu n\'a consulté aucune donnée de mouvement : il ne '
            'doit donc rien déclarer. Le contrat T0 est préservé.');
    expect(rejeu.admissibiliteRDe('1'), isNull);

    final actualisation = IaPronosticEngine.controlerCourseT0(c, inst,
        mode: ModeControleT0.actualisation,
        instantReference: depart.subtract(const Duration(minutes: 20)));
    expect(actualisation.admissibiliteRDe('1'), isNotNull,
        reason: 'en actualisation, la déclaration est systématique.');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  P6 — GARDES STRUCTURELLES SUR LA BORNE EFFECTIVE
  // ═══════════════════════════════════════════════════════════════════════
  test('P6 — la borne effective est le MINIMUM des deux bornes', () {
    final c = _course();
    final DateTime limite = limiteVerrouillageT10(c)!;
    final DateTime depart = c.heureDateTime;

    // Référence plus restrictive que le verrou ⇒ la référence gagne.
    final DateTime refAvant = depart.subtract(const Duration(minutes: 20));
    expect(refAvant.isBefore(limite), isTrue);
    _injecterA(c: c, dernierSnap: depart.subtract(const Duration(minutes: 22)));
    final a = selectionnerMouvementAdmissibleR(
      courseKey: _cle(c),
      numero: '1',
      course: c,
      instantReference: refAvant,
    );
    expect(a.borneEffective, refAvant,
        reason: '★ borne effective = instant de référence (le plus restrictif).');

    // Référence POSTÉRIEURE à la limite ⇒ le verrou gagne.
    final DateTime refApres = depart.subtract(const Duration(minutes: 5));
    expect(refApres.isAfter(limite), isTrue);
    final b = selectionnerMouvementAdmissibleR(
      courseKey: _cle(c),
      numero: '1',
      course: c,
      instantReference: refApres,
    );
    expect(b.borneEffective, limite,
        reason: '★ borne effective = limite T−10 (le plus restrictif), jamais '
            'l\'instant de référence quand celui-ci est plus tardif.');
  });
}
