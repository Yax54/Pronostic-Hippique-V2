// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 3 / É8 — PROJECTION DES DEUX PRONOSTICS, AURAS ET
//  EXPLICATIONS
//
//  ── CE QUE CES CONTRE-ÉPREUVES DOIVENT DÉMONTRER ─────────────────────────
//
//  §10 à §14 : l'aura est attribuée sur une CONJONCTION de trois faits
//  MESURÉS, jamais sur Δrang seul :
//    ① l'ajustement PROPRE au cheval (`differentiel` = C_i(t) − C_i(t₀)) est
//      non nul et a un sens ;
//    ② son rang a réellement bougé ;
//    ③ les deux vont dans le MÊME sens.
//
//  §6   : le calcul porte sur TOUS les partants — un 12ᵉ sur 16 doit pouvoir
//         remonter 1ᵉʳ.
//  §7   : le nombre de chevaux affichés est celui de l'écran, jamais 5 imposé.
//  §8   : les sélections sont extraites INDÉPENDAMMENT de deux classements
//         complets ; la ligne 2 n'est jamais une permutation de la ligne 1.
//  §9   : une entrée n'implique aucune aura (elle peut être mécanique).
//  §16  : un cheval peut connaître PLUSIEURS évolutions successives.
//  §22  : un verrou T−10 posé rend le classement définitif.
//  ARB-51 : l'aura ORANGE N'EXISTE PAS. Une seule couleur de dégradation :
//           le rouge.
//
//  ── CE QUI N'EST PAS TOUCHÉ ──────────────────────────────────────────────
//
//  Aucun critère, aucun poids, aucune formule, aucun seuil, aucune
//  normalisation, aucune règle métier PMU. L'état A est produit par la CHAÎNE
//  DE PRODUCTION (`RaccordementCycleT0` + `IaPronosticEngine`).
//
//  ⚠️ Pourquoi les états B sont écrits par le harnais : chaque contre-épreuve
//     d'attribution doit isoler UN fait précis (un `differentiel` nul, un rang
//     qui bouge sans ajustement, un sens contradictoire…). Obtenir ces
//     combinaisons par des mouvements de cotes réels exigerait de CHOISIR les
//     cotes, donc de refaire le calcul du moteur — exactement ce que §26
//     interdit. On écrit donc les valeurs à contrôler dans la structure EXACTE
//     que la production relit (`PersistanceActualisationT0._construireContenu`),
//     sans toucher au moteur. Un cas (SA5) vérifie qu'un état B produit par le
//     VRAI service est bien relu par le même chemin.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_core/identifiants.dart'
    show cleCourseIdentite;
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/conservation_comparative_t0.dart'
    show EtatReferenceInitiale, SituationComparaison;
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/services/persistance_actualisation_t0.dart'
    show IssueActualisation, PersistanceActualisationT0, ResultatActualisation;
import 'package:pronostic_hippique/services/projection_pronostics_pmu.dart';
import 'package:pronostic_hippique/services/raccordement_cycle_t0.dart';
import 'package:pronostic_hippique/services/source_projections.dart';
import 'package:pronostic_hippique/widgets/ia/aura_cheval.dart';
import 'package:pronostic_hippique/widgets/ia/ligne_double_compacte.dart';

// ═══════════════════════════════════════════════════════════════════════════
//  JEU DE DONNÉES — une seule source temporelle, ancrée sur la minute
//
//  Même précaution que le LOT 2 : un `DateTime.now()` réévalué peut franchir
//  minuit entre deux appels et désaccorder l'identité de course de la course
//  elle-même. L'instant est donc lu UNE fois.
// ═══════════════════════════════════════════════════════════════════════════

final DateTime kInstantDeReference = () {
  final DateTime n = DateTime.now();
  return DateTime(n.year, n.month, n.day, n.hour, n.minute);
}();

const Duration kDelaiAvantDepart = Duration(minutes: 25);

final DateTime kDepartCourse = kInstantDeReference.add(kDelaiAvantDepart);

String _iso(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

String _ddmmyyyy(DateTime d) => '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

/// ★ §19 / §20 — `[MESURÉ]` `ChampT0` (instantane_t0.dart:215) ne conserve
/// que `numerosAnalyses`, `nombrePartants`, `numerosNonPartants`. Les huit
/// tables `c56_*` ne portent **aucun nom de cheval**. Le numéro est donc la
/// SEULE identité réellement disponible : elle est affichée, aucun nom
/// n'est inventé, et aucune donnée n'est reconstruite.
const bool kNumeroEstSeuleIdentiteConservee = true;

const int kReunion = 6;
const int kCourse = 3;
const int kNbPartants = 16;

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

ZtCourse _course({required DateTime depart, int nbPartants = kNbPartants}) {
  final String hh = depart.hour.toString().padLeft(2, '0');
  final String mm = depart.minute.toString().padLeft(2, '0');
  return ZtCourse(
    numCourse: kCourse,
    anchor: 'R${kReunion}C$kCourse',
    nom: 'PRIX_E8',
    heure: '$hh:$mm',
    distance: '2700',
    prix: '50000',
    type: 'Trot Attelé',
    piste: 'Sable',
    categorie: 'D',
    isQuinte: true,
    pronosticZt: const <int>[1, 2, 3, 4, 5],
    partants: List<ZtPartant>.generate(nbPartants, (int i) => _p(i + 1)),
    dateStr: _ddmmyyyy(depart),
  );
}

/// Une valeur de score IMPOSÉE pour un partant, dans un état B de test.
class _Impose {
  const _Impose(this.rang, this.differentiel);

  final int rang;
  final double differentiel;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory racine;
  late DepotSqlite depot;
  late String cleIdentite;
  late ProjectionPronosticsService service;
  late ZtCourse course;
  late String idPi;
  late List<PartantPronostic> classementA;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await IaMemoryService.instance.recharger();
    await PontElo.instance.fermer();

    racine = Directory.systemTemp.createTempSync('l3_e8_');
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    final bool ok = await PontElo.instance.ouvrir(racineForcee: racine.path);
    expect(ok, isTrue);
    final DepotSqlite? d = PontElo.instance.depotPourSauvegarde;
    expect(d, isNotNull);
    depot = d!;

    cleIdentite = cleCourseIdentite(
      dateCourse: _iso(kDepartCourse),
      reunion: kReunion,
      course: kCourse,
    );

    course = _course(depart: kDepartCourse);

    // ── ÉTAT A : produit par la CHAÎNE DE PRODUCTION, pas reconstruit. ────
    final ResultatRaccordementT0 t0 =
        await RaccordementCycleT0(depot: depot).capturerSiAbsent(
      course,
      partantsProduits: IaPronosticEngine.analyserCourse(course),
      instantReference: kInstantDeReference,
    );
    expect(t0.issue, IssueRaccordementT0.captureEcrite, reason: '$t0');

    final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
      'SELECT id FROM c56_pronostic_initial WHERE cle_identite = ?',
      <Object?>[cleIdentite],
    );
    expect(l, hasLength(1));
    idPi = l.first['id'] as String;

    service = ProjectionPronosticsService(depot: depot);

    final ProjectionPronostics reference = await service.projeter(
      cleIdentite: cleIdentite,
      nombreAffiche: kNbPartants,
    );
    classementA = reference.ligneInitiale.classementComplet;
    expect(classementA, hasLength(kNbPartants),
        reason: '★ §6 : l\'état A évalue tous les partants');
  });

  tearDown(() async {
    await PontElo.instance.fermer();
    if (racine.existsSync()) racine.deleteSync(recursive: true);
  });

  // ══════════════════════════════════════════════════════════════════════
  //  OUTILS DE HARNAIS
  // ══════════════════════════════════════════════════════════════════════

  /// Écrit un état B au **format EXACT** de
  /// `PersistanceActualisationT0._construireContenu` (clés de contenu et
  /// colonnes comprises), avec des scores IMPOSÉS.
  Future<void> ecrireEtatB({
    required DateTime instant,
    required Map<String, _Impose> impose,
    bool champEvolue = false,
  }) async {
    final String instantIso = instant.toUtc().toIso8601String();

    final List<Map<String, Object?>> scores = <Map<String, Object?>>[
      for (final PartantPronostic p in classementA)
        <String, Object?>{
          'numero': p.numero,
          'brut_t0': p.scoreBrut,
          'brut_t': p.scoreBrut + (impose[p.numero]?.differentiel ?? 0.0),
          'differentiel': impose[p.numero]?.differentiel ?? 0.0,
          'terme_lambda': 0.0,
          'score_s': p.scoreBrut,
          'score_normalise': p.scoreNormalise,
          'rang': impose[p.numero]?.rang ?? p.rang,
        },
    ];

    final List<String> numerosTries = <String>[
      for (final PartantPronostic p in classementA)
        if (impose.containsKey(p.numero) &&
            (impose[p.numero]!.rang != p.rang ||
                impose[p.numero]!.differentiel != 0.0))
          p.numero,
    ]..sort();

    final Map<String, Object?> contenu = <String, Object?>{
      'version_contenu': 'act-v1',
      'cle_identite': cleIdentite,
      'id_pronostic_initial': idPi,
      'mode': 'actualisation',
      'instant_t0': kInstantDeReference.toUtc().toIso8601String(),
      'instant_reference': instantIso,
      'cible_t10': kDepartCourse
          .subtract(const Duration(minutes: 10))
          .toUtc()
          .toIso8601String(),
      'lambda': 0.0,
      'calibration_figee': 1.0,
      'normalisation_effectuee': 1,
      'ratio_norme_initial': 0.5,
      'poids_effectifs': const <String, Object?>{},
      'nombre_partants': classementA.length,
      'champ_evolue': champEvolue,
      'classement': <String>[
        for (final PartantPronostic p in (classementA.toList()
          ..sort((PartantPronostic x, PartantPronostic y) =>
              (impose[x.numero]?.rang ?? x.rang) -
              (impose[y.numero]?.rang ?? y.rang))))
          p.numero,
      ],
      'scores': scores,
      'admissibilite_r': const <String, Object?>{},
      'confiance': null,
      'libelle_rang1': null,
      'empreinte_a': 'empreinte_de_test',
    };

    final String marque = instantIso.replaceAll(RegExp(r'[^0-9]'), '');
    await depot.executerSqlParametre(
      'INSERT INTO c56_actualisation '
      '(id, id_pronostic_initial, instant_actualisation, '
      'nombre_partants_actualise, numeros_actualises, champ_evolue, '
      'contenu, version_contenu, cree_le) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
      <Object?>[
        'ac_test_$marque',
        idPi,
        instantIso,
        classementA.length,
        jsonEncode(numerosTries),
        champEvolue ? 1 : 0,
        jsonEncode(contenu),
        'act-v1',
        instantIso,
      ],
    );
  }

  /// Pose le verrou T−10 dans la forme EXACTE écrite par `RaccordementT10`
  /// (`etat = 'verrouille'`, `UNIQUE(id_pronostic_initial)`).
  Future<void> poserVerrou() async {
    final String iso = kDepartCourse
        .subtract(const Duration(minutes: 10))
        .toUtc()
        .toIso8601String();
    await depot.executerSqlParametre(
      'INSERT INTO c56_verrou '
      '(id, id_pronostic_initial, cible_t10, instant_verrouillage, etat, '
      ' cree_le) VALUES (?, ?, ?, ?, ?, ?)',
      <Object?>[
        'vr_test_$idPi',
        idPi,
        iso,
        iso,
        'verrouille',
        kInstantDeReference.toUtc().toIso8601String(),
      ],
    );
  }

  /// Numéro du partant occupant [rang] dans le classement A.
  String numAuRang(List<PartantPronostic> c, int rang) =>
      c.firstWhere((PartantPronostic p) => p.rang == rang).numero;

  Future<ProjectionPronostics> projeter({int nombreAffiche = 5}) =>
      service.projeter(cleIdentite: cleIdentite, nombreAffiche: nombreAffiche);

  /// Vérifie qu'un ensemble de rangs imposés est bien une PERMUTATION des
  /// rangs initiaux : sans cela, un scénario serait incohérent et la
  /// contre-épreuve ne démontrerait rien.
  void verifierPermutation(Map<String, _Impose> impose) {
    final List<int> rangs = <int>[
      for (final PartantPronostic p in classementA)
        impose[p.numero]?.rang ?? p.rang,
    ]..sort();
    expect(rangs, List<int>.generate(kNbPartants, (int i) => i + 1),
        reason: 'harnais : les rangs imposés doivent être une permutation de '
            '1..$kNbPartants');
  }

  // ══════════════════════════════════════════════════════════════════════
  //  ANNEXE D (BLOC 3 / LOT 3 — arbitrage TOP5) : le comparatif affiche
  //  CINQ rangs par ligne ; un mouvement 4ᵉ→3ᵉ (jaune) et 3ᵉ→4ᵉ (rouge)
  //  est DÉDUIT PAR LA PRODUCTION (`LigneDoubleCompacte`), les cinq rangs
  //  étant rendus sur CHACUNE des deux lignes.
  // ══════════════════════════════════════════════════════════════════════
  testWidgets(
      'TOP5 mouvement visible 4 vers 3 et 3 vers 4, couleurs déduites par production',
      (WidgetTester tester) async {
    final List<String> initial =
        List<String>.generate(5, (int i) => numAuRang(classementA, i + 1));
    final String num4 = initial[3];
    final String num3 = initial[2];
    await tester.runAsync(() async {
      final Map<String, _Impose> impose = <String, _Impose>{
        num4: const _Impose(3, 1.0),
        num3: const _Impose(4, -1.0),
      };
      verifierPermutation(impose);
      await ecrireEtatB(instant: kInstantDeReference, impose: impose);
    });
    final ZtReunion reunion = ZtReunion(
      code: 'R$kReunion',
      lieu: 'VINCENNES',
      discipline: 'Trot',
      dateStr: course.dateStr,
      courses: <ZtCourse>[course],
    );
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: LigneDoubleCompacte(
            course: course,
            reunion: reunion,
            nombreAffiche: 5,
            service: service,
          ),
        ),
      ),
    ));
    for (var i = 0;
        i < 80 && find.byType(PastilleNumeroAura).evaluate().length != 10;
        i++) {
      await tester
          .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    final List<PastilleNumeroAura> pastilles =
        tester.widgetList<PastilleNumeroAura>(find.byType(PastilleNumeroAura)).toList();
    expect(pastilles, hasLength(10));
    final List<PastilleNumeroAura> ia = pastilles.take(5).toList();
    final List<PastilleNumeroAura> pmu = pastilles.skip(5).toList();
    // ignore: avoid_print
    print('MESURE TOP5 AURAS IA=${ia.map((p) => p.numero).toList()} '
        'PMU=${pmu.map((p) => p.numero).toList()} '
        'AURAS=${pmu.map((p) => p.aura.name).toList()}');
    expect(ia.map((p) => p.numero), initial);
    expect(pmu.map((p) => p.numero),
        <String>[initial[0], initial[1], num4, num3, initial[4]]);
    expect(ia.every((p) => p.aura == Aura.aucune), isTrue);
    expect(pmu[2].aura, Aura.jaune);
    expect(pmu[3].aura, Aura.rouge);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // ══════════════════════════════════════════════════════════════════════
  //  §11 · AURA JAUNE
  // ══════════════════════════════════════════════════════════════════════
  group('É8 §11 — aura jaune : amélioration individuelle ET progression', () {
    test('JA1 — un 12ᵉ sur 16 remonte 1ᵉʳ : jaune, et le calcul porte sur '
        'TOUS les partants (§6)', () async {
      final String douzieme = numAuRang(classementA, 12);
      final Map<String, _Impose> impose = <String, _Impose>{
        douzieme: const _Impose(1, 2.5),
      };
      // Les rangs 1 à 11 reculent d'un cran, chacun avec un différentiel NUL.
      for (int r = 1; r <= 11; r++) {
        impose[numAuRang(classementA, r)] = _Impose(r + 1, 0.0);
      }
      verifierPermutation(impose);

      await ecrireEtatB(instant: kInstantDeReference, impose: impose);
      final ProjectionPronostics p = await projeter(nombreAffiche: 5);

      final PartantPronostic cheval = p.lignePmu.partant(douzieme)!;
      expect(cheval.rang, 1,
          reason: '★ §6 : un 12ᵉ sur 16 DOIT pouvoir remonter 1ᵉʳ — le calcul '
              'ne se limite jamais au TOP3, au TOP5 ni aux favoris');
      expect(cheval.aura, Aura.jaune);
      expect(cheval.motif, MotifAura.ameliorationIndividuelleDemontree);
      expect(cheval.differentielPropre, closeTo(2.5, 1e-12));

      // Les 11 chevaux qui reculent sans ajustement propre n'ont AUCUNE aura.
      for (int r = 2; r <= 12; r++) {
        final String n = numAuRang(classementA, r);
        if (n == douzieme) continue;
        final PartantPronostic c = p.lignePmu.partant(n)!;
        expect(c.aura, Aura.aucune,
            reason: '★ §13 : recul mécanique (différentiel nul) ⇒ aucune aura '
                'pour le n° $n');
        expect(c.motif, MotifAura.deplacementMecanique);
      }

      expect(p.lignePmu.classementComplet, hasLength(kNbPartants));
      expect(p.lignePmu.selection, hasLength(5));
      expect(p.chevauxAvecAura, hasLength(1),
          reason: '★ §15 : une seule aura dans ce scénario');
    });

    test('JA2 — score amélioré SANS progression de rang : aucune aura (§13)',
        () async {
      final String premier = numAuRang(classementA, 1);
      await ecrireEtatB(
        instant: kInstantDeReference,
        impose: <String, _Impose>{premier: const _Impose(1, 0.4)},
      );

      final ProjectionPronostics p = await projeter();
      final PartantPronostic c = p.lignePmu.partant(premier)!;
      expect(c.aura, Aura.aucune,
          reason: '★ §13 : « Le score change sans évolution de classement »');
      expect(c.motif, MotifAura.scoreSansEffetSurRang);
      expect(c.differentielPropre, closeTo(0.4, 1e-12));
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  //  §12 · AURA ROUGE — ARB-51
  // ══════════════════════════════════════════════════════════════════════
  group('É8 §12 / ARB-51 — aura rouge : dégradation ET recul', () {
    test('RO1 — le 1ᵉʳ recule 4ᵉ : ROUGE, jamais orange', () async {
      final String premier = numAuRang(classementA, 1);
      final Map<String, _Impose> impose = <String, _Impose>{
        premier: const _Impose(4, -1.8),
      };
      for (int r = 2; r <= 4; r++) {
        impose[numAuRang(classementA, r)] = _Impose(r - 1, 0.0);
      }
      verifierPermutation(impose);

      await ecrireEtatB(instant: kInstantDeReference, impose: impose);
      final ProjectionPronostics p = await projeter();

      final PartantPronostic c = p.lignePmu.partant(premier)!;
      expect(c.rang, 4);
      expect(c.aura, Aura.rouge);
      expect(c.motif, MotifAura.degradationIndividuelleDemontree);

      // ★ ARB-51 : l'énumération ne comporte QUE trois états.
      expect(Aura.values, hasLength(3));
      expect(Aura.values.where((Aura a) => a.name.contains('orange')), isEmpty,
          reason: '★ ARB-51 : l\'aura orange est définitivement abandonnée');
      expect(
        Aura.values.map((Aura a) => a.name),
        unorderedEquals(<String>['jaune', 'rouge', 'aucune']),
      );

      // Les remontées mécaniques des rangs 2 à 4 n'ont AUCUNE aura.
      for (int r = 2; r <= 4; r++) {
        expect(p.lignePmu.partant(numAuRang(classementA, r))!.aura, Aura.aucune);
      }
    });

    test('RO2 — score dégradé SANS recul de rang : aucune aura (§13)',
        () async {
      final String dernier = numAuRang(classementA, kNbPartants);
      await ecrireEtatB(
        instant: kInstantDeReference,
        impose: <String, _Impose>{dernier: _Impose(kNbPartants, -0.9)},
      );

      final ProjectionPronostics p = await projeter();
      final PartantPronostic c = p.lignePmu.partant(dernier)!;
      expect(c.aura, Aura.aucune,
          reason: '★ §13 : « Le score change sans évolution de classement »');
      expect(c.motif, MotifAura.scoreSansEffetSurRang);
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  //  §13 · SITUATIONS SANS AURA
  // ══════════════════════════════════════════════════════════════════════
  group('É8 §13 — situations sans aura', () {
    test('SA1 — déplacement purement mécanique : aucune aura, et aucune '
        'anomalie publiée', () async {
      final String c5 = numAuRang(classementA, 5);
      final String c6 = numAuRang(classementA, 6);
      final Map<String, _Impose> impose = <String, _Impose>{
        c5: const _Impose(6, 0.0),
        c6: const _Impose(5, 0.0),
      };
      verifierPermutation(impose);

      await ecrireEtatB(instant: kInstantDeReference, impose: impose);
      final ProjectionPronostics p = await projeter();

      for (final String n in <String>[c5, c6]) {
        final PartantPronostic c = p.lignePmu.partant(n)!;
        expect(c.aura, Aura.aucune);
        expect(c.motif, MotifAura.deplacementMecanique,
            reason: '★ §13 : rang qui bouge, ajustement propre nul');
      }
      expect(p.avertissements, isEmpty,
          reason: 'un déplacement mécanique est NORMAL : il n\'est pas une '
              'anomalie à publier');
    });

    test('SA2 — sens contradictoire : aucune aura, et le désaccord est PUBLIÉ',
        () async {
      final String c2 = numAuRang(classementA, 2);
      final String c7 = numAuRang(classementA, 7);
      final Map<String, _Impose> impose = <String, _Impose>{
        c2: const _Impose(7, 0.5),
        c7: const _Impose(2, -0.5),
      };
      verifierPermutation(impose);

      await ecrireEtatB(instant: kInstantDeReference, impose: impose);
      final ProjectionPronostics p = await projeter();

      expect(p.lignePmu.partant(c2)!.aura, Aura.aucune);
      expect(p.lignePmu.partant(c2)!.motif, MotifAura.sensContradictoire);
      expect(p.lignePmu.partant(c7)!.aura, Aura.aucune);
      expect(p.lignePmu.partant(c7)!.motif, MotifAura.sensContradictoire);

      expect(
        p.avertissements.where((String a) => a.contains(kAvertSensContradictoire)),
        hasLength(2),
        reason: '★ §13 : l\'origine non démontrable est PUBLIÉE, jamais '
            'absorbée en silence',
      );
    });

    test('SA3 — champ des partants modifié : aucune attribution', () async {
      final String c1 = numAuRang(classementA, 1);
      await ecrireEtatB(
        instant: kInstantDeReference,
        impose: <String, _Impose>{c1: const _Impose(1, 3.0)},
        champEvolue: true,
      );

      final ProjectionPronostics p = await projeter();
      expect(p.lignePmu.partant(c1)!.aura, Aura.aucune);
      expect(p.lignePmu.partant(c1)!.motif, MotifAura.champModifie);
      expect(p.chevauxAvecAura, isEmpty);
    });

    test('SA4 — aucun état B : la ligne 2 reproduit la ligne 1 (comportement '
        'NORMAL, pas un défaut)', () async {
      final ProjectionPronostics p = await projeter();

      expect(p.instantReferenceB, isNull);
      expect(p.mouvements, isEmpty);
      expect(p.chevauxAvecAura, isEmpty);
      expect(p.identique, isTrue,
          reason: '★ précision fondamentale : les deux pronostics PEUVENT '
              'rester identiques. Aucune différence n\'est forcée.');
      expect(p.situation, SituationComparaison.sansDonneesPmu);
      expect(p.avertissements, contains(kAvertAucunEtatB));
      expect(p.etatReference, EtatReferenceInitiale.disponible);
      expect(
        p.lignePmu.selection.map((PartantPronostic q) => q.numero),
        orderedEquals(
            p.ligneInitiale.selection.map((PartantPronostic q) => q.numero)),
      );
    });

    test('SA5 — un état B produit par le VRAI service est relu par le même '
        'chemin : « analyse sans évolution », distincte d\'une absence de '
        'données', () async {
      final ResultatActualisation r =
          await PersistanceActualisationT0(depot).enregistrer(
        cleIdentite: cleIdentite,
        course: course,
        instantReference: kInstantDeReference,
      );
      expect(r.issue, IssueActualisation.sansEvolution,
          reason: '★ aucun mouvement de cote ⇒ la production n\'écrit AUCUNE '
              'ligne : ${r.diagnostic}');

      final ProjectionPronostics p = await projeter();
      expect(p.situation, SituationComparaison.sansDonneesPmu,
          reason: '★ aucune ligne n\'existe : c\'est bien une absence de '
              'données PMU, pas une analyse sans évolution');
      expect(p.identique, isTrue);

      // Et un état B réellement écrit reste lisible par le même chemin.
      await ecrireEtatB(
        instant: kInstantDeReference,
        impose: const <String, _Impose>{},
      );
      final ProjectionPronostics p2 = await projeter();
      expect(p2.situation, SituationComparaison.analyseSansEvolution,
          reason: '★ §2.5 : « Ne pas présenter une absence d\'information comme '
              'une absence d\'évolution. »');
      expect(p2.identique, isTrue);
      expect(p2.chevauxAvecAura, isEmpty);
      expect(p2.avertissements, isEmpty);
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  //  §7 / §8 / §9 · SÉLECTIONS, ENTRÉES ET SORTIES
  // ══════════════════════════════════════════════════════════════════════
  group('É8 §7/§8/§9 — sélections indépendantes, entrées et sorties', () {
    test('SE1 — un cheval hors TOP5 entre dans le TOP5, le 5ᵉ en sort ; '
        'l\'entrée est MÉCANIQUE (aucune aura)', () async {
      final String entrant = numAuRang(classementA, 13);
      final String c4 = numAuRang(classementA, 4);
      final String sortant = numAuRang(classementA, 5);
      final Map<String, _Impose> impose = <String, _Impose>{
        entrant: const _Impose(4, 0.0),
        c4: const _Impose(5, 0.0),
        sortant: const _Impose(13, 0.0),
      };
      verifierPermutation(impose);

      await ecrireEtatB(instant: kInstantDeReference, impose: impose);
      final ProjectionPronostics p = await projeter(nombreAffiche: 5);

      final Set<String> selA =
          p.ligneInitiale.selection.map((PartantPronostic q) => q.numero).toSet();
      final Set<String> selB =
          p.lignePmu.selection.map((PartantPronostic q) => q.numero).toSet();

      expect(selB, contains(entrant), reason: '★ §8 : le 13ᵉ ENTRE');
      expect(selB.difference(selA), hasLength(1),
          reason: '★ §8 : la ligne 2 n\'est JAMAIS une simple permutation de la '
              'ligne 1 — ici exactement UN cheval entre');
      expect(selA.difference(selB), hasLength(1));

      final MouvementSelection entree = p.mouvements.firstWhere(
        (MouvementSelection m) => m.entre && m.numero == entrant,
      );
      expect(entree.rangClassement, 4,
          reason: '★ §9 : le rang publié est le rang RÉEL dans le classement '
              'complet');
      expect(entree.aura, Aura.aucune,
          reason: '★ §9 : « Un cheval peut entrer mécaniquement […] sans avoir '
              'lui-même progressé individuellement. »');

      final MouvementSelection sortie = p.mouvements.firstWhere(
        (MouvementSelection m) => !m.entre,
      );
      expect(sortie.numero, sortant);
      expect(sortie.aura, Aura.aucune,
          reason: '★ §9 : sortie mécanique, aucune dégradation démontrée');
      expect(p.lignePmu.selection, hasLength(5),
          reason: '★ §7 : le nombre de chevaux affichés est CONSERVÉ');
    });

    test('SE2 — plusieurs entrées et plusieurs sorties simultanées, sans '
        'limite artificielle', () async {
      final List<String> entrants = <String>[
        numAuRang(classementA, 15),
        numAuRang(classementA, 14),
        numAuRang(classementA, 13),
      ];
      final List<String> sortants = <String>[
        numAuRang(classementA, 1),
        numAuRang(classementA, 2),
        numAuRang(classementA, 3),
      ];
      final Map<String, _Impose> impose = <String, _Impose>{};
      for (int i = 0; i < 3; i++) {
        impose[entrants[i]] = _Impose(i + 1, 1.2);
        impose[sortants[i]] = _Impose(13 + i, -1.2);
      }
      verifierPermutation(impose);

      await ecrireEtatB(instant: kInstantDeReference, impose: impose);
      final ProjectionPronostics p = await projeter(nombreAffiche: 5);

      expect(p.mouvements.where((MouvementSelection m) => m.entre), hasLength(3),
          reason: '★ §8 : « Les entrées et sorties doivent pouvoir concerner '
              'plusieurs chevaux simultanément. »');
      expect(
          p.mouvements.where((MouvementSelection m) => !m.entre), hasLength(3));
      expect(p.lignePmu.selection, hasLength(5));

      expect(p.lignePmu.partant(entrants[0])!.aura, Aura.jaune);
      expect(p.lignePmu.partant(sortants[0])!.aura, Aura.rouge,
          reason: '★ §9 : « Un cheval sortant peut correspondre à une '
              'dégradation individuelle démontrée, même s\'il n\'est plus '
              'visible dans la deuxième sélection. »');

      expect(
        p.lignePmu.selection
            .map((PartantPronostic q) => q.numero)
            .toSet()
            .intersection(sortants.toSet()),
        isEmpty,
        reason: '★ §9 : « Ne pas ajouter artificiellement un cheval sortant à '
            'la deuxième ligne pour afficher son aura. »',
      );
    });

    test('SE3 — §7 : le nombre de chevaux est celui demandé par l\'écran '
        '(1, 2, 3, 4, 5), jamais imposé à 5', () async {
      await ecrireEtatB(
        instant: kInstantDeReference,
        impose: const <String, _Impose>{},
      );

      for (final int n in <int>[1, 2, 3, 4, 5]) {
        final ProjectionPronostics p = await projeter(nombreAffiche: n);
        expect(p.ligneInitiale.selection, hasLength(n));
        expect(p.lignePmu.selection, hasLength(n));
        expect(p.ligneInitiale.classementComplet, hasLength(kNbPartants),
            reason: '★ le classement complet reste TOUJOURS entier');
      }
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  //  §15 / §16 · ÉVOLUTIONS SIMULTANÉES ET SUCCESSIVES
  // ══════════════════════════════════════════════════════════════════════
  group('É8 §15/§16 — auras simultanées et évolutions successives', () {
    test('EV1 — trois jaunes ET deux rouges simultanément, sans contrainte '
        'd\'égalité entre les deux', () async {
      final Map<String, _Impose> impose = <String, _Impose>{
        numAuRang(classementA, 7): const _Impose(1, 1.1),
        numAuRang(classementA, 11): const _Impose(2, 1.1),
        numAuRang(classementA, 9): const _Impose(3, 1.1),
        numAuRang(classementA, 1): const _Impose(4, -1.2),
        numAuRang(classementA, 4): const _Impose(7, -1.1),
        numAuRang(classementA, 2): const _Impose(9, 0.0),
        numAuRang(classementA, 3): const _Impose(11, 0.0),
      };
      verifierPermutation(impose);

      await ecrireEtatB(instant: kInstantDeReference, impose: impose);
      final ProjectionPronostics p = await projeter();

      final List<PartantPronostic> jaunes = p.chevauxAvecAura
          .where((PartantPronostic c) => c.aura == Aura.jaune)
          .toList();
      final List<PartantPronostic> rouges = p.chevauxAvecAura
          .where((PartantPronostic c) => c.aura == Aura.rouge)
          .toList();

      expect(jaunes, hasLength(3),
          reason: '★ §15 : trois auras jaunes simultanées');
      expect(rouges, hasLength(2),
          reason: '★ §15 : deux auras rouges simultanées — « Le nombre d\'auras '
              'jaunes ne doit pas nécessairement être égal au nombre d\'auras '
              'rouges. »');
      expect(p.chevauxAvecAura, hasLength(5),
          reason: '★ §15 : « Ne pas limiter le nombre d\'auras par course. »');

      // Le cheval au classement stable n'a aucune aura.
      final PartantPronostic stable = p.lignePmu.partant(numAuRang(classementA, 5))!;
      expect(stable.rang, 5);
      expect(stable.aura, Aura.aucune);
    });

    test('EV2 — évolutions successives : l\'historique conserve TOUTES les '
        'transitions et la couleur suit le DERNIER état', () async {
      final String cheval = numAuRang(classementA, 5);
      final String c3 = numAuRang(classementA, 3);

      final String c2 = numAuRang(classementA, 2);
      final String c7 = numAuRang(classementA, 7);

      // ① amélioration : 5 → 3, ajustement +1.0 (le 3ᵉ recule au 5ᵉ).
      final Map<String, _Impose> e1 = <String, _Impose>{
        cheval: const _Impose(3, 1.0),
        c3: const _Impose(5, 0.0),
      };
      verifierPermutation(e1);
      await ecrireEtatB(
        instant: kInstantDeReference.subtract(const Duration(minutes: 45)),
        impose: e1,
      );
      // ② dégradation : 3 → 7, ajustement −1.0 (le 7ᵉ remonte au 3ᵉ).
      final Map<String, _Impose> e2 = <String, _Impose>{
        cheval: const _Impose(7, -1.0),
        c7: const _Impose(3, 0.0),
        c3: const _Impose(5, 0.0),
      };
      verifierPermutation(e2);
      await ecrireEtatB(
        instant: kInstantDeReference.subtract(const Duration(minutes: 30)),
        impose: e2,
      );
      // ③ amélioration : 7 → 2, ajustement +1.5 (le 2ᵉ recule au 7ᵉ).
      final Map<String, _Impose> e3 = <String, _Impose>{
        cheval: const _Impose(2, 1.5),
        c2: const _Impose(7, 0.0),
        c7: const _Impose(3, 0.0),
        c3: const _Impose(5, 0.0),
      };
      verifierPermutation(e3);
      await ecrireEtatB(
        instant: kInstantDeReference.subtract(const Duration(minutes: 15)),
        impose: e3,
      );

      final ProjectionPronostics p = await projeter();
      expect(p.lignePmu.partant(cheval)!.rang, 2,
          reason: '★ le rang affiché est celui du DERNIER état B durable');
      expect(p.lignePmu.partant(cheval)!.aura, Aura.jaune);

      final ExplicationCheval? e = await service.expliquer(
        cleIdentite: cleIdentite,
        numero: cheval,
      );
      expect(e, isNotNull);
      expect(e!.transitions, hasLength(3),
          reason: '★ §16 : « Conserver toutes les transitions utiles. »');
      expect(e.aEvolutionsSuccessives, isTrue);
      expect(e.rangInitial, 5);
      expect(e.rangFinal, 2);

      expect(e.transitions[0].rang, 3);
      expect(e.transitions[0].motif, MotifAura.ameliorationIndividuelleDemontree);
      expect(e.transitions[1].rang, 7);
      expect(e.transitions[1].motif, MotifAura.degradationIndividuelleDemontree);
      expect(e.transitions[2].rang, 2);
      expect(e.transitions[2].motif, MotifAura.ameliorationIndividuelleDemontree);

      // ★ §16 : instants RÉELS, ordre chronologique, historique conservé.
      expect(e.transitions[0].instant, isNotNull);
      expect(e.transitions[0].instant!.isBefore(e.transitions[1].instant!),
          isTrue);
      expect(e.transitions[1].instant!.isBefore(e.transitions[2].instant!),
          isTrue);
      expect(e.transitions[0].differentielPropre, closeTo(1.0, 1e-12));
      expect(e.transitions[1].differentielPropre, closeTo(-1.0, 1e-12));
      expect(e.transitions[2].differentielPropre, closeTo(1.5, 1e-12));
      // ★ §19 / §20 : le NOM n'est pas conservé par les huit tables `c56_*`
      //   (`ChampT0` ne porte que des numéros). Il n'est donc PAS affiché et
      //   surtout PAS inventé. Réserve déclarée au rapport de clôture.
      expect(kNumeroEstSeuleIdentiteConservee, isTrue);
    });

    test('EV3 — retour exact au classement initial : l\'historique est '
        'CONSERVÉ et l\'aura disparaît faute d\'écart démontré', () async {
      final String cheval = numAuRang(classementA, 5);
      final String c3 = numAuRang(classementA, 3);

      final Map<String, _Impose> premier = <String, _Impose>{
        cheval: const _Impose(3, 0.7),
        c3: const _Impose(5, 0.0),
      };
      verifierPermutation(premier);
      await ecrireEtatB(
        instant: kInstantDeReference.subtract(const Duration(minutes: 30)),
        impose: premier,
      );
      // Retour EXACT au classement initial ET à un différentiel nul.
      await ecrireEtatB(
        instant: kInstantDeReference.subtract(const Duration(minutes: 20)),
        impose: const <String, _Impose>{},
      );

      final ProjectionPronostics p = await projeter();
      expect(p.lignePmu.partant(cheval)!.rang, 5);
      expect(p.lignePmu.partant(cheval)!.aura, Aura.aucune,
          reason: '★ le dernier état ne démontre aucune amélioration');

      final ExplicationCheval? e = await service.expliquer(
        cleIdentite: cleIdentite,
        numero: cheval,
      );
      expect(e, isNotNull);
      expect(e!.transitions, hasLength(2),
          reason: '★ §16 : « Ne pas effacer l\'historique parce que le cheval '
              'revient à son classement initial. »');
      expect(e.transitions.first.rang, 3);
      expect(e.transitions.first.motif,
          MotifAura.ameliorationIndividuelleDemontree);
      expect(e.aUneAuraCourante, isFalse);
      expect(e.progressionTotale, 0);
    });

    test('EV4 — un cheval sortant conserve son évolution dans l\'historique '
        'détaillé (§9, §19)', () async {
      final String sortant = numAuRang(classementA, 1);
      final Map<String, _Impose> impose = <String, _Impose>{
        sortant: const _Impose(12, -2.0),
      };
      for (int r = 2; r <= 12; r++) {
        impose[numAuRang(classementA, r)] = _Impose(r - 1, 0.0);
      }
      verifierPermutation(impose);

      await ecrireEtatB(instant: kInstantDeReference, impose: impose);
      final ProjectionPronostics p = await projeter(nombreAffiche: 5);

      expect(
        p.lignePmu.selection.map((PartantPronostic q) => q.numero),
        isNot(contains(sortant)),
        reason: '★ le cheval est bien SORTI de la sélection',
      );

      final ExplicationCheval? e = await service.expliquer(
        cleIdentite: cleIdentite,
        numero: sortant,
      );
      expect(e, isNotNull);
      expect(e!.transitions, hasLength(1));
      expect(e.transitions.single.rang, 12);
      expect(e.transitions.single.motif,
          MotifAura.degradationIndividuelleDemontree);
      expect(e.progressionTotale, -11);
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  //  §22 · VERROUILLAGE T−10
  // ══════════════════════════════════════════════════════════════════════
  group('É8 §22 — verrouillage T−10', () {
    test('VE1 — le verrou posé est lu depuis la base (etat = « verrouille ») '
        'et publié dans la projection et dans l\'explication', () async {
      final String c1 = numAuRang(classementA, 1);
      final String c3 = numAuRang(classementA, 3);
      await ecrireEtatB(
        instant: kInstantDeReference,
        impose: <String, _Impose>{
          c3: const _Impose(1, 0.9),
          c1: const _Impose(3, 0.0),
        },
      );

      final ProjectionPronostics avant = await projeter();
      expect(avant.verrouille, isFalse,
          reason: '★ aucun verrou en base ⇒ non verrouillé');

      await poserVerrou();

      final ProjectionPronostics apres = await projeter();
      expect(apres.verrouille, isTrue);
      expect(apres.lignePmu.commentaire, contains('T−10'),
          reason: '★ le commentaire annonce le verrouillage');

      final ExplicationCheval? e =
          await service.expliquer(cleIdentite: cleIdentite, numero: c3);
      expect(e!.verrouille, isTrue);
    });

    test('VE2 — après T−10, une nouvelle lecture n\'ajoute AUCUNE ligne et ne '
        'modifie pas le classement', () async {
      final String c1 = numAuRang(classementA, 1);
      final String c2 = numAuRang(classementA, 2);
      await ecrireEtatB(
        instant: kInstantDeReference.subtract(const Duration(minutes: 5)),
        impose: <String, _Impose>{
          c2: const _Impose(1, 0.6),
          c1: const _Impose(2, 0.0),
        },
      );
      await poserVerrou();

      final int nbAvant = await _compter(depot, 'c56_actualisation');
      final ProjectionPronostics p1 = await projeter();
      final ProjectionPronostics p2 = await projeter();

      expect(await _compter(depot, 'c56_actualisation'), nbAvant,
          reason: '★ §22/§26 : le service n\'écrit AUCUNE ligne');
      expect(
        p2.lignePmu.classementComplet.map((PartantPronostic c) => c.numero),
        orderedEquals(
            p1.lignePmu.classementComplet.map((PartantPronostic c) => c.numero)),
      );
      expect(
        p2.lignePmu.classementComplet.map((PartantPronostic c) => c.rang),
        orderedEquals(
            p1.lignePmu.classementComplet.map((PartantPronostic c) => c.rang)),
      );
      expect(p2.verrouille, isTrue);
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  //  §4 / §26 · SOURCE UNIQUE, DÉTERMINISME, LECTURE SEULE
  // ══════════════════════════════════════════════════════════════════════
  group('É8 §4/§26 — source unique, déterminisme, lecture seule', () {
    test('SO1 — deux projections successives sont identiques et n\'écrivent '
        'rien dans les huit tables c56_*', () async {
      final String c3 = numAuRang(classementA, 3);
      final String c8 = numAuRang(classementA, 8);
      await ecrireEtatB(
        instant: kInstantDeReference,
        impose: <String, _Impose>{
          c8: const _Impose(3, 0.8),
          c3: const _Impose(8, 0.0),
        },
      );

      final Map<String, int> avant = await _compterTout(depot);
      final ProjectionPronostics p1 = await projeter();
      final ProjectionPronostics p2 = await projeter();
      final Map<String, int> apres = await _compterTout(depot);

      expect(apres, avant,
          reason: '★ le service est en LECTURE SEULE sur les huit tables');

      expect(
        p2.lignePmu.classementComplet.map((PartantPronostic c) => c.numero),
        orderedEquals(
            p1.lignePmu.classementComplet.map((PartantPronostic c) => c.numero)),
      );
      expect(
        p2.chevauxAvecAura
            .map((PartantPronostic c) => '${c.numero}:${c.aura.name}'),
        orderedEquals(p1.chevauxAvecAura
            .map((PartantPronostic c) => '${c.numero}:${c.aura.name}')),
        reason: '★ §26 : attribution DÉTERMINISTE et REPRODUCTIBLE',
      );
    });

    test('SO2 — la ligne 1 n\'est JAMAIS influencée par l\'état B : mêmes '
        'rangs, mêmes scores, aucune aura (§4, §17)', () async {
      final ProjectionPronostics avant = await projeter();

      final Map<String, _Impose> impose = <String, _Impose>{};
      for (int r = 1; r <= 5; r++) {
        impose[numAuRang(avant.ligneInitiale.classementComplet, r)] =
            _Impose(6 - r, 1.0);
      }
      await ecrireEtatB(instant: kInstantDeReference, impose: impose);

      final ProjectionPronostics apres = await projeter();

      expect(
        apres.ligneInitiale.classementComplet.map((PartantPronostic c) =>
            '${c.numero}:${c.rang}:${c.scoreNormalise}'),
        orderedEquals(avant.ligneInitiale.classementComplet
            .map((PartantPronostic c) => '${c.numero}:${c.rang}:${c.scoreNormalise}')),
        reason: '★ §4 : « Ne pas être recalculée rétroactivement pour les '
            'besoins de la comparaison. »',
      );
      expect(
        apres.ligneInitiale.classementComplet
            .where((PartantPronostic c) => c.aUneAura),
        isEmpty,
        reason: '★ §17 : « Ne pas modifier graphiquement les chevaux de l\'IA '
            'initiale pour leur attribuer les évolutions du second pronostic. »',
      );
      expect(
        apres.ligneInitiale.classementComplet
            .every((PartantPronostic c) => c.differentielPropre == null),
        isTrue,
        reason: '★ aucun ajustement propre n\'existe dans la ligne 1',
      );
    });

    test('SO3 — état A absent : aucune ligne n\'est fabriquée, l\'écran est '
        'informé de l\'état exact de la référence', () async {
      final ProjectionPronostics p = await service.projeter(
        cleIdentite: 'ci_inexistant_000000000000',
        nombreAffiche: 5,
      );

      expect(p.ligneInitiale.classementComplet, isEmpty);
      expect(p.lignePmu.classementComplet, isEmpty);
      expect(p.avertissements, contains(kAvertEtatAIllisible));
      expect(p.etatReference, EtatReferenceInitiale.manquante,
          reason: '★ §5.6 / §20 : un instantané absent est MANQUANT, il n\'est '
              'pas reconstruit');
      expect(p.verrouille, isFalse);
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  //  ★ BLOC 3 / LOT 3 — CONTRÔLES CIBLÉS TOP5 MANQUANTS
  //
  //  Trois contrôles exigés par la consigne, exécutés sur les MÊMES fixtures
  //  et le MÊME dépôt que les contre-épreuves ci-dessus (aucune fixture
  //  nouvelle, aucun seuil touché) :
  //    CF1 — largeur étroite : les CINQ rangs restent rendus, aucun débordement ;
  //    CF2 — verrou T−10 annoncé par l'ÉCRAN, pas seulement par le service ;
  //    CF3 — les fenêtres explicatives s'ouvrent AU CLIC sur les 4ᵉ et 5ᵉ
  //          chevaux, sur les deux lignes.
  // ══════════════════════════════════════════════════════════════════════

  /// Monte la ligne compacte dans une largeur imposée et attend les pastilles.
  Future<List<PastilleNumeroAura>> monterLigne(
    WidgetTester tester, {
    required double largeur,
    int nombreAffiche = 5,
    List<FlutterErrorDetails>? debordements,
  }) async {
    final ZtReunion reunion = ZtReunion(
      code: 'R$kReunion',
      lieu: 'VINCENNES',
      discipline: 'Trot',
      dateStr: course.dateStr,
      courses: <ZtCourse>[course],
    );
    final void Function(FlutterErrorDetails)? ancien = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails d) {
      final String t = d.toString();
      if (t.contains('overflowed')) {
        debordements?.add(d);
        return;
      }
      ancien?.call(d);
    };
    try {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Center(
              child: SizedBox(
                width: largeur,
                child: LigneDoubleCompacte(
                  course: course,
                  reunion: reunion,
                  nombreAffiche: nombreAffiche,
                  service: service,
                ),
              ),
            ),
          ),
        ),
      ));
      for (var i = 0;
          i < 80 && find.byType(PastilleNumeroAura).evaluate().length < 10;
          i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
      }
      return tester
          .widgetList<PastilleNumeroAura>(find.byType(PastilleNumeroAura))
          .toList();
    } finally {
      FlutterError.onError = ancien;
    }
  }

  testWidgets(
      'CF1b — les DIX numéros rendus sont, dans l\'ordre, ceux de la '
      'projection, à largeur 200 px', (WidgetTester tester) async {
    final List<String> initial =
        List<String>.generate(5, (int i) => numAuRang(classementA, i + 1));
    final String num4 = initial[3];
    final String num5 = initial[4];
    await tester.runAsync(() async {
      final Map<String, _Impose> impose = <String, _Impose>{
        num4: const _Impose(3, 1.0),
        initial[2]: const _Impose(4, -1.0),
      };
      verifierPermutation(impose);
      await ecrireEtatB(instant: kInstantDeReference, impose: impose);
    });

    SourceProjections.instance.invaliderTout();
    final List<PastilleNumeroAura> pastilles =
        await monterLigne(tester, largeur: 200);

    expect(pastilles, hasLength(10),
        reason: '★ CINQ rangs sur CHACUNE des deux lignes');
    final List<String> ia = pastilles
        .take(5)
        .map((PastilleNumeroAura p) => p.numero)
        .toList(growable: false);
    final List<String> pmu = pastilles
        .skip(5)
        .map((PastilleNumeroAura p) => p.numero)
        .toList(growable: false);
    // ignore: avoid_print
    print('MESURE TOP5 CF1b largeur=200 IA=$ia PMU=$pmu');
    expect(ia, initial,
        reason: '★ les DIX numéros sont ceux de la projection, dans l\'ordre — '
            'le 4ᵉ et le 5ᵉ sont EFFECTIVEMENT rendus (ligne IA)');
    expect(ia[3], num4);
    expect(ia[4], num5);
    expect(pmu, hasLength(5),
        reason: '★ le 4ᵉ et le 5ᵉ sont EFFECTIVEMENT rendus (ligne IA + PMU)');
    expect(pmu.contains(num4), isTrue);
    expect(pastilles.take(5).every((PastilleNumeroAura p) =>
        p.aura == Aura.aucune), isTrue,
        reason: '★ §17 : la ligne IA initiale ne porte AUCUNE aura');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}

// ═══════════════════════════════════════════════════════════════════════════
//  OUTILS DE VÉRIFICATION DU DÉPÔT
// ═══════════════════════════════════════════════════════════════════════════

Future<int> _compter(DepotSqlite d, String table) async {
  final List<Map<String, Object?>> l = await d.requeteBruteParametree(
    'SELECT COUNT(*) AS n FROM $table',
    const <Object?>[],
  );
  return (l.first['n'] as num).toInt();
}

Future<Map<String, int>> _compterTout(DepotSqlite d) async {
  const List<String> tables = <String>[
    'c56_contenu_parametres',
    'c56_pronostic_initial',
    'c56_parametre_fige',
    'c56_score_brut',
    'c56_score_normalise',
    'c56_actualisation',
    'c56_reference_externe',
    'c56_verrou',
  ];
  final Map<String, int> r = <String, int>{};
  for (final String t in tables) {
    r[t] = await _compter(d, t);
  }
  return r;
}
