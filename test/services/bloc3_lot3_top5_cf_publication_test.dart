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

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:pronostic_hippique/widgets/ia/bloc_double_pronostic.dart';
import 'package:pronostic_hippique/widgets/ia/double_pronostic_view.dart';
import 'package:pronostic_hippique/services/cote_tracker_service.dart';
import 'package:pronostic_hippique/widgets/ia/fenetre_explication_aura.dart';
import 'package:pronostic_hippique/services/source_projections.dart';
import 'package:pronostic_hippique/services/raccordement_t10.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:pronostic_hippique/widgets/ia/ligne_double_compacte.dart';
import 'package:pronostic_hippique/widgets/ia/aura_cheval.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_core/identifiants.dart'
    show cleCourseIdentite;
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/conservation_comparative_t0.dart'
    show SituationComparaison;
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/services/persistance_actualisation_t0.dart'
    show PersistanceActualisationT0;
import 'package:pronostic_hippique/services/projection_pronostics_pmu.dart';
import 'package:pronostic_hippique/services/raccordement_cycle_t0.dart';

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

class _LectureRetardee extends ProjectionPronosticsService {
  _LectureRetardee(DepotSqlite depot) : super(depot: depot);
  final lue = Completer<ProjectionPronostics>();
  final reprise = Completer<void>();
  @override
  Future<ProjectionPronostics> projeter({required String cleIdentite, required int nombreAffiche}) async {
    final projection = await super.projeter(cleIdentite: cleIdentite, nombreAffiche: nombreAffiche);
    lue.complete(projection);
    await reprise.future;
    return projection;
  }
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
    // Nouveau dépôt de test avec la même clé: isoler le cache et le tracker
    // AVANT la capture, jamais entre la publication et les assertions.
    SourceProjections.instance.invaliderTout();
    await CoteTrackerService.instance.viderCachePourResetComplet();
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
  /// Numéro du partant occupant [rang] dans le classement A.
  String numAuRang(List<PartantPronostic> c, int rang) =>
      c.firstWhere((PartantPronostic p) => p.rang == rang).numero;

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
  //  §11 · AURA JAUNE
  // ══════════════════════════════════════════════════════════════════════
  testWidgets('CF1 largeur 200 chargement puis dix numeros', (tester) async {
    SourceProjections.instance.invaliderTout();
    final reunion = ZtReunion(code:'R$kReunion', lieu:'VINCENNES', discipline:'Trot', dateStr:course.dateStr, courses:[course]);
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:SingleChildScrollView(child:Center(child:SizedBox(width:200,child:LigneDoubleCompacte(course:course,reunion:reunion,nombreAffiche:5,service:service)))))));
    for(var i=0;i<80 && find.byType(PastilleNumeroAura).evaluate().length!=10;i++){
      await tester.runAsync(()=>Future<void>.delayed(const Duration(milliseconds:20)));
      await tester.pump();
    }
    expect(find.byType(PastilleNumeroAura),findsNWidgets(10));
    final exception=tester.takeException();
    debugPrint('CF1 PROD exception=$exception');
    expect(exception,isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('CF3 clics 4 et 5 IA et PMU lectures seules', (tester) async {
    SourceProjections.instance.invaliderTout();
    final initial=List<String>.generate(5,(i)=>numAuRang(classementA,i+1));
    final num4=initial[3];
    final num3=initial[2];
    await tester.runAsync(() async {
      final impose=<String,_Impose>{num4:const _Impose(3,1.0),num3:const _Impose(4,-1.0)};
      verifierPermutation(impose);
      await ecrireEtatB(instant:kInstantDeReference,impose:impose);
    });
    final reunion=ZtReunion(code:'R$kReunion',lieu:'VINCENNES',discipline:'Trot',dateStr:course.dateStr,courses:[course]);
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:SingleChildScrollView(child:Center(child:SizedBox(width:340,child:LigneDoubleCompacte(course:course,reunion:reunion,nombreAffiche:5,service:service)))))));
    for(var i=0;i<80 && find.byType(PastilleNumeroAura).evaluate().length!=10;i++){
      await tester.runAsync(()=>Future<void>.delayed(const Duration(milliseconds:20)));
      await tester.pump();
    }
    expect(find.byType(PastilleNumeroAura),findsNWidgets(10));
    final avant=(await tester.runAsync(()=>_compterTout(depot)))!;
    for(final index in [3,4,8,9]){
      final num=tester.widget<PastilleNumeroAura>(find.byType(PastilleNumeroAura).at(index)).numero;
      await tester.runAsync(() async {
        await tester.tap(find.byType(PastilleNumeroAura).at(index));
      });
      for(var i=0;i<80 && find.byType(FenetreExplicationAura).evaluate().isEmpty;i++){
        await tester.runAsync(()=>Future<void>.delayed(const Duration(milliseconds:20)));
        await tester.pump(const Duration(milliseconds:20));
      }
      expect(find.byType(FenetreExplicationAura),findsOneWidget);
      await tester.pump(const Duration(milliseconds:250));
      final fenetre=tester.widget<FenetreExplicationAura>(find.byType(FenetreExplicationAura));
      final e=fenetre.explication!;
      debugPrint('CF3 PROD index=$index numero=${e.numero} initial=${e.rangInitial} final=${e.rangFinal} motif=${e.motifCourant}');
      expect(e.numero,num);
      expect(e.rangInitial,initial.indexOf(num)+1);
      expect(e.rangFinal,num==num4?3:num==num3?4:5);
      expect(e.transitions,isNotEmpty);
      expect(e.transitions.last.differentielPropre,num==num4?1.0:num==num3?-1.0:0.0);
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(find.byType(FenetreExplicationAura),findsNothing);
    }
    final apres=(await tester.runAsync(()=>_compterTout(depot)))!;
    expect(apres,avant);
    expect(tester.takeException(),isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('CF2 ECRAN DEJA OUVERT au passage du vrai verrou', (tester) async {
    SourceProjections.instance.invaliderTout();
    final reunion=ZtReunion(code:'R$kReunion',lieu:'VINCENNES',discipline:'Trot',dateStr:course.dateStr,courses:[course]);
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:LigneDoubleCompacte(course:course,reunion:reunion,nombreAffiche:5,service:service))));
    for(var i=0;i<80 && find.byType(PastilleNumeroAura).evaluate().length!=10;i++){
      await tester.runAsync(()=>Future<void>.delayed(const Duration(milliseconds:20)));
      await tester.pump();
    }
    expect(find.text('IA + PMU susceptible d\'évoluer jusqu\'à T−10'),findsOneWidget);
    final res=await tester.runAsync(()=>RaccordementT10(depot:depot).appliquerVerrou(cleIdentite:cleIdentite,heureDepart:kDepartCourse,instant:kDepartCourse.subtract(const Duration(minutes:10))));
    expect(res!.ecrit,isTrue);
    for(var i=0;i<40 && find.text('IA + PMU verrouillé à T−10').evaluate().isEmpty;i++){
      await tester.runAsync(()=>Future<void>.delayed(const Duration(milliseconds:20)));
      await tester.pump();
    }
    debugPrint('CF2 OUVERT verrou=${find.text('IA + PMU verrouillé à T−10').evaluate().length}');
    expect(find.text('IA + PMU verrouillé à T−10'),findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  test('CF2 etat B reel : source doit relire apres ecriture admissible', () async {
    SourceProjections.instance.invaliderTout();
    await CoteTrackerService.instance.viderCachePourResetComplet();
    final reunion=ZtReunion(code:'R$kReunion',lieu:'VINCENNES',discipline:'Trot',dateStr:course.dateStr,courses:[course]);
    final avant=await SourceProjections.instance.obtenir(course:course,reunion:reunion,nombreAffiche:5);
    expect(avant.projection!.situation,SituationComparaison.sansDonneesPmu);
    CoteTrackerService.instance.chargerMouvementsDepuisMapIsolate(<String,dynamic>{
      'R${kReunion}C${kCourse}_${course.dateStr}': [
        for(final num in ['1','2','3'])
          <String,dynamic>{'numero':num,'nom':'CHEVAL_$num','coteDebut':10.0,'coteCourante':7.0,'variationPct':-30.0,'premierSnap':kInstantDeReference.subtract(const Duration(minutes:5)).millisecondsSinceEpoch,'dernierSnap':kInstantDeReference.millisecondsSinceEpoch,'nbSnapshots':4}
      ]
    });
    final res=await PersistanceActualisationT0(depot).enregistrer(cleIdentite:cleIdentite,course:course,instantReference:kInstantDeReference);
    expect(res.aEcrit,isTrue,reason:res.diagnostic);
    final direct=await service.projeter(cleIdentite:cleIdentite,nombreAffiche:5);
    final apres=await SourceProjections.instance.obtenir(course:course,reunion:reunion,nombreAffiche:5);
    debugPrint('CF2 B PROD direct=${direct.situation} source=${apres.projection!.situation} cache=${apres.depuisCache}');
    expect(direct.situation,isNot(SituationComparaison.sansDonneesPmu));
    expect(apres.projection!.situation,direct.situation);
  });

  testWidgets('CF2 les deux presentations deja ouvertes suivent B puis le verrou', (tester) async {
    SourceProjections.instance.invaliderTout();
    await tester.runAsync(()=>CoteTrackerService.instance.viderCachePourResetComplet());
    final reunion=ZtReunion(code:'R$kReunion',lieu:'VINCENNES',discipline:'Trot',dateStr:course.dateStr,courses:[course]);
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:SingleChildScrollView(child:Column(children:[
      LigneDoubleCompacte(course:course,reunion:reunion,nombreAffiche:5,service:service),
      BlocDoublePronostic(course:course,reunion:reunion,nombreAffiche:5,service:service),
    ])))));
    ProjectionPronostics? vue() => tester.widgetList<DoublePronosticView>(find.byType(DoublePronosticView)).firstOrNull?.projection;
    Future<void> attendre(bool Function() condition) async {
      for(var i=0;i<80 && !condition();i++){
        await tester.runAsync(()=>Future<void>.delayed(const Duration(milliseconds:20)));
        await tester.pump();
      }
      expect(condition(),isTrue);
    }
    await attendre(()=>vue()!=null && find.text("IA + PMU susceptible d'évoluer jusqu'à T−10").evaluate().isNotEmpty);
    expect(vue()!.situation,SituationComparaison.sansDonneesPmu);
    expect(vue()!.verrouille,isFalse);
    final b=await tester.runAsync(() async {
      CoteTrackerService.instance.chargerMouvementsDepuisMapIsolate(<String,dynamic>{
        'R${kReunion}C${kCourse}_${course.dateStr}': [
          for(final num in ['1','2','3'])
            <String,dynamic>{'numero':num,'nom':'CHEVAL_$num','coteDebut':10.0,'coteCourante':7.0,'variationPct':-30.0,'premierSnap':kInstantDeReference.subtract(const Duration(minutes:5)).millisecondsSinceEpoch,'dernierSnap':kInstantDeReference.millisecondsSinceEpoch,'nbSnapshots':4}
        ]
      });
      return PersistanceActualisationT0(depot).enregistrer(cleIdentite:cleIdentite,course:course,instantReference:kInstantDeReference);
    });
    expect(b!.aEcrit,isTrue,reason:b.diagnostic);
    await attendre(()=>vue()?.situation==SituationComparaison.analyseSansEvolution);
    final res=await tester.runAsync(()=>RaccordementT10(depot:depot).appliquerVerrou(cleIdentite:cleIdentite,heureDepart:kDepartCourse,instant:kDepartCourse.subtract(const Duration(minutes:10))));
    expect(res!.ecrit,isTrue);
    await attendre(()=>vue()?.verrouille==true && find.text('IA + PMU verrouillé à T−10').evaluate().isNotEmpty);
    expect(vue()!.ligneInitiale.selection,hasLength(5));
    expect(vue()!.lignePmu.selection,hasLength(5));
    debugPrint('CF2 DEUX VUES situation=${vue()!.situation} verrou=${vue()!.verrouille}');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  test('CF2 la lecture en vol ancienne ne republie pas le classement non verrouille', () async {
    final reunion=ZtReunion(code:'R$kReunion',lieu:'VINCENNES',discipline:'Trot',dateStr:course.dateStr,courses:[course]);
    final retardee=_LectureRetardee(depot);
    final ancienne=SourceProjections.instance.obtenirAvecService(course:course,reunion:reunion,nombreAffiche:5,service:retardee);
    try {
      expect((await retardee.lue.future.timeout(const Duration(seconds:5))).verrouille,isFalse);
      final pose=await RaccordementT10(depot:depot).appliquerVerrou(cleIdentite:cleIdentite,heureDepart:kDepartCourse,instant:kDepartCourse.subtract(const Duration(minutes:10)));
      expect(pose.ecrit,isTrue);
      final nouvelle=await SourceProjections.instance.obtenirAvecService(course:course,reunion:reunion,nombreAffiche:5,service:service);
      expect(nouvelle.projection!.verrouille,isTrue);
      retardee.reprise.complete();
      expect((await ancienne).estDisponible,isFalse);
      final apres=await SourceProjections.instance.obtenir(course:course,reunion:reunion,nombreAffiche:5);
      expect(apres.depuisCache,isTrue);
      expect(apres.projection!.verrouille,isTrue);
      debugPrint('CF2 EN VOL ancien rejeté, cache verrouillé conservé');
    } finally {
      if(!retardee.reprise.isCompleted) retardee.reprise.complete();
    }
  });

  test('CF2 production : verrou relu apres une vraie ecriture sans vider le cache', () async {
    SourceProjections.instance.invaliderTout();
    final reunion = ZtReunion(code:'R$kReunion', lieu:'VINCENNES', discipline:'Trot', dateStr:course.dateStr, courses:[course]);
    final avant = await SourceProjections.instance.obtenir(course:course, reunion:reunion, nombreAffiche:5);
    expect(avant.projection!.verrouille,isFalse);
    expect(SourceProjections.instance.aUneEntree(cleIdentite),isTrue);
    final res = await RaccordementT10(depot:depot).appliquerVerrou(cleIdentite:cleIdentite, heureDepart:kDepartCourse, instant:kDepartCourse.subtract(const Duration(minutes:10)));
    expect(res.ecrit,isTrue,reason:res.diagnostic);
    final direct=await service.projeter(cleIdentite:cleIdentite,nombreAffiche:5);
    final apres=await SourceProjections.instance.obtenir(course:course,reunion:reunion,nombreAffiche:5);
    debugPrint('CF2 PROD ecrit=${res.ecrit} direct=${direct.verrouille} source=${apres.projection!.verrouille} depuisCache=${apres.depuisCache}');
    expect(direct.verrouille,isTrue);
    expect(apres.projection!.verrouille,isTrue);
  });

}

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
