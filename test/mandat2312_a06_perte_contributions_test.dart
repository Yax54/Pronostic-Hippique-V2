// ═══════════════════════════════════════════════════════════════════════════
//  ★ MANDAT RÉSIDUEL 24/12 — CONSTAT A06 : EFFACEMENT DES CONTRIBUTIONS
//  ENTRE PRODUCTEURS (ventilation `_statsTypesParSource`)
//
//  ── CE QUI EST MESURÉ ICI, SUR LES VÉRITABLES CHEMINS DE PRODUCTION ─────
//
//  1. `PmuProvider.validatePrediction()` → `_syncStatsTypesIA()` publie la
//     part du producteur `profil` (`source: 'profil'`).
//  2. `IaMemoryService.analyseJourneeComplete(predictionsUtilisateur:)` publie
//     SANS source (`mettreAJourStatsTypes(statsFusionnees)`) — chemin
//     historique « remplacement global », NON MODIFIÉ par ce lot.
//  3. La publication `profil` qui SUIT ne doit retirer que la part de
//     `profil`. Elle ne doit pas effacer :
//        · les statistiques IA du jour (entrées sans `cleIdentite`) ;
//        · la contribution du producteur `suivi_ia`.
//
//  RÈGLE MÉTIER (arbitrage définitif) : une publication ne supprime jamais
//  une contribution valide d'un autre producteur, même sur le même type de
//  pari ; l'absence de `cleIdentite` n'autorise aucun effacement.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/pmu_models.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/providers/pmu_provider.dart';
import 'package:pronostic_hippique/services/elo_service.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';

// ─────────────────────────── Outils (patron v10_a6s) ───────────────────────

String _fmt(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

ZtPartant _p(int n) => ZtPartant(
      numero: '$n',
      nom: 'CHEVAL_$n',
      driver: 'D$n',
      entraineur: 'E$n',
      proprietaire: 'P$n',
      gains: '${1000 * n}',
      record: '1\'10"0',
      musique: '1a2a3a4a5a',
      cote: '4.0',
      ageSexe: '5 M',
      poids: 57.0 + n,
      placeDepartInt: n,
      joursRepos: 10 + n,
      hippodromeActuel: 'VINCENNES',
      statsJockeyCsv: 'J|15|40|12',
      statsHippodromeCsv: 'V|20|45|15',
      statsEntraineurCsv: 'E|12|33|8',
      eloRating: 1500.0 + n * 10,
      eloNbCourses: 20,
      eloVariationMois: 5.0,
      statsTerrainCsv: 'bon|6|2|4',
      gainsDernierAn: n * 5000,
    );

ZtCourse _course(int num, DateTime quand) => ZtCourse(
      numCourse: num,
      anchor: 'R1C$num',
      nom: 'PRIX_$num',
      heure: '${quand.hour.toString().padLeft(2, '0')}:'
          '${quand.minute.toString().padLeft(2, '0')}',
      distance: '2700',
      prix: '50000',
      type: 'Trot Attelé',
      piste: 'Sable',
      categorie: 'D',
      isQuinte: true,
      pronosticZt: const [1, 2, 3, 4, 5],
      partants: List.generate(8, (j) => _p(j + 1)),
      dateStr: _fmt(quand),
    );

ZtReunion _reunion(String code, List<DateTime> departs) => ZtReunion(
      code: code,
      lieu: 'VINCENNES',
      discipline: 'Trot',
      dateStr: _fmt(departs.first),
      courses: [
        for (var i = 0; i < departs.length; i++) _course(i + 1, departs[i]),
      ],
    );

Map<String, Object> _prefs() => <String, Object>{
      'ia_precision_migrated_v3': true,
      'ia_poids_v3': json.encode({
        'forme': 0.25,
        'gains': 0.13,
        'record': 0.10,
        'cote': 0.08,
        'constance': 0.09,
        'victoires': 0.04,
        'discipline': 0.02,
        'distSpec': 0.08,
        'jockey': 0.07,
        'repos': 0.03,
        'hippo': 0.04,
        'entraineur': 0.04,
        'elo': 0.05,
        'terrain': 0.05,
        'divergence': 0.04,
        'poidsRel': 0.03,
        'progression': 0.03,
        'mouvCote': 0.06,
        'placeDepart': 0.03,
        'nbMisesAJour': 0,
        'calibrationScore': 50.0,
      }),
      'ia_seuils_v1': json.encode({}),
      'ia_precision_v2': json.encode({}),
      'ia_stats_labels_v1': json.encode({}),
      'ia_stats_types_v1': <String>[],
      'ia_journal_v2': <String>[],
      'user_predictions_v2': <String>[],
      'tracked_courses_v1': <String>[],
    };

Future<void> _creerPronostics(List<ZtReunion> reunions) async {
  final batch = <Map<String, dynamic>>[];
  for (final r in reunions) {
    final m = RegExp(r'R(\d+)').firstMatch(r.code);
    final numR = m != null ? int.tryParse(m.group(1) ?? '1') ?? 1 : 1;
    for (final c in r.courses) {
      final key = 'R${numR}C${c.numCourse}_${_fmt(c.heureDateTime)}';
      if (IaMemoryService.instance.getPronostic(key) != null) continue;
      final (pc, sc) = IaPronosticEngine.analyserCourseAvecCriteres(c);
      batch.add({
        'courseKey': key,
        'course': c,
        'partantsClasses': pc,
        'scoresCriteres': sc,
        'confiance': c.confianceIA,
        'typePariConseille': 'Quinté+',
      });
    }
  }
  await IaMemoryService.instance.enregistrerPronosticsBatch(batch);
}

String _reponsePmu(int numGagnant) => json.encode([
      {
        'typePari': 'E_SIMPLE_GAGNANT',
        'rapports': [
          {'combinaison': '$numGagnant', 'dividendePourUnEuro': 350},
        ],
      },
      {
        'typePari': 'E_QUINTE_ORDRE',
        'rapports': [
          {
            'combinaison': '$numGagnant-'
                '${numGagnant == 1 ? 2 : 1}-3-4-5',
          },
        ],
      },
    ]);

Future<T> _avecPmuSimule<T>(Future<T> Function() action) {
  final client = MockClient((request) async {
    final m = RegExp(r'/C(\d+)/').firstMatch(request.url.path);
    final numC = m != null ? int.tryParse(m.group(1) ?? '0') ?? 0 : 0;
    return http.Response(_reponsePmu(1 + (numC % 8)), 200,
        headers: {'content-type': 'application/json'});
  });
  return http.runWithClient(action, () => client);
}

StatsTypePari? _stat(String type) {
  for (final StatsTypePari s in IaMemoryService.instance.statsParType) {
    if (s.typePari == type) return s;
  }
  return null;
}

String _desc(StatsTypePari? s) => s == null
    ? 'ABSENT'
    : 'nj=${s.nbJoues} ng=${s.nbGagnes} np=${s.nbPerdus} gn=${s.gainNet}';

/// Nombre d'entrées par source, pour un type donné, lu sur le DISQUE
/// (`ia_stats_types_sources_v1`) — aucun accesseur de test à ajouter.
Future<Map<String, int>> _ventilationParSource(String type) async {
  final SharedPreferences sp = await SharedPreferences.getInstance();
  final String? brut = sp.getString('ia_stats_types_sources_v1');
  if (brut == null) return <String, int>{};
  final Map<String, dynamic> racine = json.decode(brut) as Map<String, dynamic>;
  final Map<String, dynamic> sources =
      (racine['sources'] as Map<String, dynamic>?) ?? <String, dynamic>{};
  return <String, int>{
    for (final MapEntry<String, dynamic> e in sources.entries)
      e.key: (e.value as List<dynamic>)
          .where((dynamic x) => (x as Map<String, dynamic>)['tp'] == type)
          .length,
  };
}

/// Laisse la publication non attendue de `_syncStatsTypesIA` s'achever.
Future<void> _laisserLaSyncSeTerminer() async {
  for (int i = 0; i < 120; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

/// Publie la part `profil` par le VÉRITABLE chemin
/// (`validatePrediction` → `_syncStatsTypesIA` → `mettreAJourStatsTypes`).
Future<void> _publierProfilParLeVraiChemin({
  required String id,
  required String typePari,
  required bool isCorrect,
  required double mise,
  required double cote,
  double? gainRealise,
}) async {
  final provider = PmuProvider();
  await _laisserLaSyncSeTerminer();

  provider.addPrediction(
    UserPrediction(
      id: id,
      dateStr: '20/12/2026',
      numReunion: 4,
      numCourse: 9,
      nomCourse: 'PRIX A06',
      hippodrome: 'VINCENNES',
      numeroCheval: 3,
      nomCheval: 'CHEVAL_3',
      cote: cote,
      typePari: typePari,
      createdAt: DateTime(2026, 12, 20, 14, 0),
      scoreIA: 70.0,
      montantMise: mise,
      numerosJoues: const <int>[3],
    ),
  );

  final String reelId = provider.predictions
      .firstWhere((e) => e.id == id)
      .id;

  provider.validatePrediction(
    reelId,
    isCorrect: isCorrect,
    montantMise: mise,
    gainRealise: gainRealise,
  );

  await _laisserLaSyncSeTerminer();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('A06-T1 — après la publication globale d\'analyseJourneeComplete, une '
      'publication `profil` ne doit pas effacer les statistiques IA du jour '
      'ni la part `suivi_ia` du même type de pari', () async {
    SharedPreferences.setMockInitialValues(_prefs());
    SharedPreferences.resetStatic();
    await EloService.instance.reinitialiser();
    IaMemoryService.instance.resetPourTest();
    await IaMemoryService.instance.recharger();

    // ── 1. ÉTAT INITIAL : le profil a publié sa part (Quinté+ gagné, 40 €) ──
    await IaMemoryService.instance.mettreAJourStatsTypes(
      <Map<String, dynamic>>[
        <String, dynamic>{
          'typePari': 'Quinté+',
          'isCorrect': true,
          'gainNet': 40.0,
          'cleIdentite': 'profil:_a06_1',
        },
      ],
      source: 'profil',
    );

    // ── 2. LA JOURNÉE : pronostic IA résolu + paris utilisateur ────────────
    final DateTime j1 = DateTime.now().subtract(const Duration(days: 1));
    await _creerPronostics([
      _reunion('R1', [DateTime(j1.year, j1.month, j1.day, 14, 15)]),
    ]);

    final predictionsUtilisateur = <Map<String, dynamic>>[
      // part `profil` (même type, même identité que ci-dessus)
      <String, dynamic>{
        'typePari': 'Quinté+',
        'isCorrect': true,
        'gainNet': 40.0,
        'cleIdentite': 'profil:_a06_1',
      },
      // part `suivi_ia` (même type de pari, identité distincte)
      <String, dynamic>{
        'typePari': 'Quinté+',
        'isCorrect': false,
        'gainNet': -10.0,
        'cleIdentite': 'suivi:s_a06_1',
      },
    ];

    await _avecPmuSimule(
      () => IaMemoryService.instance.analyseJourneeComplete(
        date: j1,
        predictionsUtilisateur: predictionsUtilisateur,
      ),
    );

    // Une SECONDE passe : `statsIa` est construit depuis `pronosticsJour`
    // capturé AVANT la résolution ⇒ vide au 1er passage, renseigné au 2e.
    await _avecPmuSimule(
      () => IaMemoryService.instance.analyseJourneeComplete(
        date: j1,
        predictionsUtilisateur: predictionsUtilisateur,
      ),
    );

    // ignore: avoid_print
    print('[A06-T1] DIAG pronostics=${IaMemoryService.instance.pronostics.map((p) => '${p.courseKey} res=${p.resultatsReels} rang=${p.rangFavoriIaDansArrivee} tp=${p.typePariConseille}').join(' ; ')}');
    final StatsTypePari? apresGlobal = _stat('Quinté+');
    final Map<String, int> ventGlobal = await _ventilationParSource('Quinté+');
    // ignore: avoid_print
    print('[A06-T1] APRÈS publication globale (sans source) → '
        '${_desc(apresGlobal)} | ventilation=$ventGlobal');

    expect(apresGlobal, isNotNull);
    expect(apresGlobal!.nbJoues, 3,
        reason: 'TÉMOIN : profil (1) + suivi (1) + IA du jour (1) = 3 tickets');
    expect(apresGlobal.gainNet, closeTo(30.0, 1e-9),
        reason: 'TÉMOIN : 40 € + (−10 €) + 0 € = 30 €');

    // ── 3. NOUVELLE PUBLICATION `profil` PAR LE VÉRITABLE CHEMIN ───────────
    await _publierProfilParLeVraiChemin(
      id: '_a06_1',
      typePari: 'Quinté+',
      isCorrect: true,
      mise: 10.0,
      cote: 5.0,
      gainRealise: 40.0,
    );

    final StatsTypePari? apresProfil = _stat('Quinté+');
    final Map<String, int> ventProfil = await _ventilationParSource('Quinté+');
    // ignore: avoid_print
    print('[A06-T1] APRÈS publication `profil` → ${_desc(apresProfil)} | '
        'ventilation=$ventProfil');

    // La part `profil` est remplacée : 1 ticket, +40 €.
    // Les DEUX autres contributions du même type doivent SURVIVRE :
    //   · la perte du suivi (−10 €) ;
    //   · la statistique IA du jour (1 ticket, 0 €, sans `cleIdentite`).
    expect(apresProfil, isNotNull);
    expect(apresProfil!.nbJoues, 3,
        reason: '★ A06 : la publication `profil` ne remplace QUE sa part. '
            's`suivi_ia` (1) et la stat IA du jour (1) survivent. '
            'Mesuré : ${_desc(apresProfil)}');
    expect(apresProfil.nbPerdus, 2,
        reason: '★ A06 : les DEUX perdus (suivi −10 € et stat IA du jour, '
            'rang=null ⇒ isCorrect=false) ne doivent pas disparaître. '
            'Mesuré : ${_desc(apresProfil)}');
    expect(apresProfil.gainNet, closeTo(30.0, 1e-9),
        reason: '★ A06 : 40 + (−10) + 0 = 30 €. '
            'Mesuré : ${_desc(apresProfil)}');

    // ── 4. RELECTURE APRÈS REDÉMARRAGE : la perte ne revient pas ───────────
    IaMemoryService.instance.resetPourTest();
    await IaMemoryService.instance.recharger();

    final StatsTypePari? apresRelance = _stat('Quinté+');
    // ignore: avoid_print
    print('[A06-T1] APRÈS redémarrage → ${_desc(apresRelance)}');

    expect(apresRelance, isNotNull);
    expect(apresRelance!.nbJoues, 3,
        reason: '★ A06 : l\'état persisté conserve les trois contributions');
    expect(apresRelance.gainNet, closeTo(30.0, 1e-9));
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A06-T2 — PUBLICATION ULTÉRIEURE `suivi_ia` : la part `profil` et la
  //  statistique IA du jour survivent, et rien n'est compté deux fois.
  // ═══════════════════════════════════════════════════════════════════════
  test('A06-T2 — une publication `suivi_ia` ne retire que sa part ; la part '
      '`profil` et la statistique IA du jour survivent', () async {
    SharedPreferences.setMockInitialValues(_prefs());
    SharedPreferences.resetStatic();
    await EloService.instance.reinitialiser();
    IaMemoryService.instance.resetPourTest();
    await IaMemoryService.instance.recharger();

    final DateTime j1 = DateTime.now().subtract(const Duration(days: 1));
    await _creerPronostics([
      _reunion('R1', [DateTime(j1.year, j1.month, j1.day, 14, 15)]),
    ]);

    // Publication globale (sans source) : profil + suivi + IA du jour.
    final List<Map<String, dynamic>> predictionsUtilisateur =
        <Map<String, dynamic>>[
      <String, dynamic>{
        'typePari': 'Quinté+',
        'isCorrect': true,
        'gainNet': 40.0,
        'cleIdentite': 'profil:_a06_2',
      },
      <String, dynamic>{
        'typePari': 'Quinté+',
        'isCorrect': false,
        'gainNet': -10.0,
        'cleIdentite': 'suivi:s_a06_2',
      },
    ];
    await _avecPmuSimule(
      () => IaMemoryService.instance.analyseJourneeComplete(
        date: j1,
        predictionsUtilisateur: predictionsUtilisateur,
      ),
    );
    await _avecPmuSimule(
      () => IaMemoryService.instance.analyseJourneeComplete(
        date: j1,
        predictionsUtilisateur: predictionsUtilisateur,
      ),
    );

    final StatsTypePari? apresGlobal = _stat('Quinté+');
    // ignore: avoid_print
    print('[A06-T2] après publication globale → ${_desc(apresGlobal)}');
    expect(apresGlobal!.nbJoues, 3);
    expect(apresGlobal.gainNet, closeTo(30.0, 1e-9));

    // ── Publication `suivi_ia` par le vrai chemin du producteur ───────────
    // Le producteur `suivi_ia` transmet sa photographie complète : ici le
    // suivi s_a06_2 (perdu, −10 €) et un NOUVEAU ticket suivi (gagné, +6 €).
    await IaMemoryService.instance.mettreAJourStatsTypes(
      <Map<String, dynamic>>[
        <String, dynamic>{
          'typePari': 'Quinté+',
          'isCorrect': false,
          'gainNet': -10.0,
          'cleIdentite': 'suivi:s_a06_2',
        },
        <String, dynamic>{
          'typePari': 'Quinté+',
          'isCorrect': true,
          'gainNet': 6.0,
          'cleIdentite': 'suivi:s_a06_3',
        },
      ],
      source: 'suivi_ia',
    );

    final StatsTypePari? apresSuivi = _stat('Quinté+');
    final Map<String, int> ventSuivi = await _ventilationParSource('Quinté+');
    // ignore: avoid_print
    print('[A06-T2] après publication `suivi_ia` → ${_desc(apresSuivi)} | '
        'ventilation=$ventSuivi');

    //  profil (1, +40) + suivi (2, −4) + IA du jour (1, 0) = 4 tickets, 36 €
    expect(apresSuivi!.nbJoues, 4,
        reason: '★ A06 : la part `profil` (1) et la stat IA du jour (1) '
            'survivent à la publication `suivi_ia`. Mesuré : '
            '${_desc(apresSuivi)}');
    expect(apresSuivi.gainNet, closeTo(36.0, 1e-9),
        reason: '★ A06 : 40 + (−10) + 6 + 0 = 36 €. Mesuré : '
            '${_desc(apresSuivi)}');

    // ── AUCUN DOUBLE COMPTAGE : l'identité `suivi:s_a06_2` reste UNIQUE ────
    // L'entrée homonyme de l'héritage a été décaissée (même identité), pas
    // conservée en double.
    await IaMemoryService.instance.mettreAJourStatsTypes(
      <Map<String, dynamic>>[
        <String, dynamic>{
          'typePari': 'Quinté+',
          'isCorrect': false,
          'gainNet': -10.0,
          'cleIdentite': 'suivi:s_a06_2',
        },
        <String, dynamic>{
          'typePari': 'Quinté+',
          'isCorrect': true,
          'gainNet': 6.0,
          'cleIdentite': 'suivi:s_a06_3',
        },
      ],
      source: 'suivi_ia',
    );
    final StatsTypePari? apresRepetition = _stat('Quinté+');
    // ignore: avoid_print
    print('[A06-T2] après publication répétée → ${_desc(apresRepetition)}');
    expect(apresRepetition!.nbJoues, 4,
        reason: '★ A06 : une publication répétée sans changement de données ne '
            'duplique rien. Mesuré : ${_desc(apresRepetition)}');
    expect(apresRepetition.gainNet, closeTo(36.0, 1e-9));

    // ── RELECTURE APRÈS REDÉMARRAGE ────────────────────────────────────────
    IaMemoryService.instance.resetPourTest();
    await IaMemoryService.instance.recharger();
    final StatsTypePari? apresRelance = _stat('Quinté+');
    // ignore: avoid_print
    print('[A06-T2] après redémarrage → ${_desc(apresRelance)}');
    expect(apresRelance!.nbJoues, 4);
    expect(apresRelance.gainNet, closeTo(36.0, 1e-9));
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A06-T3 — SUPPRESSION LÉGITIME PAR SON PROPRE PRODUCTEUR : le ticket
  //  n'est plus dans la photographie du profil ⇒ il disparaît, une seule
  //  fois, et les autres producteurs restent intacts.
  // ═══════════════════════════════════════════════════════════════════════
  test('A06-T3 — la suppression d\'un ticket par son propre producteur est '
      'légitime et n\'entraîne aucune autre perte', () async {
    SharedPreferences.setMockInitialValues(_prefs());
    SharedPreferences.resetStatic();
    await EloService.instance.reinitialiser();
    IaMemoryService.instance.resetPourTest();
    await IaMemoryService.instance.recharger();

    await IaMemoryService.instance.mettreAJourStatsTypes(
      <Map<String, dynamic>>[
        <String, dynamic>{
          'typePari': 'Quinté+',
          'isCorrect': true,
          'gainNet': 40.0,
          'cleIdentite': 'profil:_a06_3a',
        },
        <String, dynamic>{
          'typePari': 'Quinté+',
          'isCorrect': false,
          'gainNet': -10.0,
          'cleIdentite': 'profil:_a06_3b',
        },
      ],
      source: 'profil',
    );
    await IaMemoryService.instance.mettreAJourStatsTypes(
      <Map<String, dynamic>>[
        <String, dynamic>{
          'typePari': 'Quinté+',
          'isCorrect': true,
          'gainNet': 6.0,
          'cleIdentite': 'suivi:s_a06_3',
        },
      ],
      source: 'suivi_ia',
    );
    expect(_stat('Quinté+')!.nbJoues, 3);
    expect(_stat('Quinté+')!.gainNet, closeTo(36.0, 1e-9));

    // Le profil retire SON ticket perdu : sa photographie n'en porte plus qu'un.
    await IaMemoryService.instance.mettreAJourStatsTypes(
      <Map<String, dynamic>>[
        <String, dynamic>{
          'typePari': 'Quinté+',
          'isCorrect': true,
          'gainNet': 40.0,
          'cleIdentite': 'profil:_a06_3a',
        },
      ],
      source: 'profil',
    );

    final StatsTypePari? apres = _stat('Quinté+');
    // ignore: avoid_print
    print('[A06-T3] après suppression par le profil → ${_desc(apres)}');
    expect(apres!.nbJoues, 2,
        reason: '★ A06 : le ticket perdu du profil disparaît (suppression '
            'légitime) ; la part suivi reste. Mesuré : ${_desc(apres)}');
    expect(apres.gainNet, closeTo(46.0, 1e-9),
        reason: '★ A06 : 40 + 6 = 46 € (le −10 € du profil retiré). '
            'Mesuré : ${_desc(apres)}');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A06-T4 — UNE PUBLICATION GLOBALE (sans source) RESTE UN REMPLACEMENT
  //  GLOBAL LÉGITIME : le comportement historique est PRÉSERVÉ.
  // ═══════════════════════════════════════════════════════════════════════
  test('A06-T4 — la publication globale (sans source) reste un remplacement '
      'global : comportement historique préservé', () async {
    SharedPreferences.setMockInitialValues(_prefs());
    SharedPreferences.resetStatic();
    await EloService.instance.reinitialiser();
    IaMemoryService.instance.resetPourTest();
    await IaMemoryService.instance.recharger();

    await IaMemoryService.instance.mettreAJourStatsTypes(
      <Map<String, dynamic>>[
        <String, dynamic>{
          'typePari': 'Simple Gagnant',
          'isCorrect': true,
          'gainNet': 12.0,
          'cleIdentite': 'profil:_a06_4',
        },
      ],
      source: 'profil',
    );
    expect(_stat('Simple Gagnant')!.gainNet, closeTo(12.0, 1e-9));

    // Appel SANS source : remplacement global (contrat historique R7/T6).
    await IaMemoryService.instance.mettreAJourStatsTypes(
      <Map<String, dynamic>>[
        <String, dynamic>{
          'typePari': 'Simple Placé',
          'isCorrect': true,
          'gainNet': 5.0,
        },
      ],
    );

    final Map<String, int> vent = await _ventilationParSource('Simple Placé');
    final Map<String, int> vent2 = await _ventilationParSource('Simple Gagnant');
    // ignore: avoid_print
    print('[A06-T4] après appel sans source → Simple Placé=$vent | '
        'Simple Gagnant=$vent2 | ${_desc(_stat('Simple Placé'))}');

    expect(_stat('Simple Gagnant'), isNull,
        reason: '★ A06 : l\'appel sans source REMPLACE globalement '
            '(comportement historique conservé).');
    expect(_stat('Simple Placé')!.gainNet, closeTo(5.0, 1e-9));
    expect(vent.containsKey('__heritage__'), isTrue,
        reason: '★ A06 : la contribution reçue est publiée sous l\'héritage');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A06-T5 — NON-CRÉATION D'IDENTITÉ : une entrée héritée SANS identité
  //  n'est jamais écartée par hypothèse.
  // ═══════════════════════════════════════════════════════════════════════
  test('A06-T5 — aucune identité n\'est inventée : les entrées héritées sans '
      '`cleIdentite` sont conservées', () async {
    SharedPreferences.setMockInitialValues(_prefs());
    SharedPreferences.resetStatic();
    await EloService.instance.reinitialiser();
    IaMemoryService.instance.resetPourTest();
    await IaMemoryService.instance.recharger();

    // Publication globale SANS identités (cas des statistiques IA du jour).
    await IaMemoryService.instance.mettreAJourStatsTypes(
      <Map<String, dynamic>>[
        <String, dynamic>{
          'typePari': 'Quinté+',
          'isCorrect': false,
          'gainNet': 0.0,
        },
        <String, dynamic>{
          'typePari': 'Quinté+',
          'isCorrect': true,
          'gainNet': 0.0,
        },
      ],
    );
    expect(_stat('Quinté+')!.nbJoues, 2);

    // Le profil publie un ticket du MÊME type, avec sa propre identité.
    await IaMemoryService.instance.mettreAJourStatsTypes(
      <Map<String, dynamic>>[
        <String, dynamic>{
          'typePari': 'Quinté+',
          'isCorrect': true,
          'gainNet': 40.0,
          'cleIdentite': 'profil:_a06_5',
        },
      ],
      source: 'profil',
    );

    final StatsTypePari? apres = _stat('Quinté+');
    // ignore: avoid_print
    print('[A06-T5] après publication `profil` → ${_desc(apres)}');
    expect(apres!.nbJoues, 3,
        reason: '★ A06 : les 2 entrées héritées sans identité sont '
            'CONSERVÉES (aucune identité inventée) + la part profil. '
            'Mesuré : ${_desc(apres)}');
    expect(apres.gainNet, closeTo(40.0, 1e-9));
  });
}
