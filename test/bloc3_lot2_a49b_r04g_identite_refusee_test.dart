// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 2 — §2.3 : JUSTIFICATION FONCTIONNELLE DE R04-G
//
//  ── CE QUE CE FICHIER DÉMONTRÉ, PAR OBSERVATION DES TRAITEMENTS RÉELS ────
//
//  Le témoin R04-G (`test/v30_b5c_rdr04_ia_recalcul_test.dart`) porte-t-il
//  aujourd'hui `expect(deltaNotifs, 0)` là où il exigeait auparavant
//  `deltaNotifs >= 1`. L'inversion a été faite par `d02866e` (§4.2), et elle
//  est FACTUELLEMENT JUSTE si — et seulement si — AUCUN recalcul n'a eu lieu
//  lorsque l'identité est refusée. Ce fichier le mesure sur les DEUX canaux
//  observables et sur les données réelles relues :
//
//    • canal `DataRefreshService.notifyListeners()` (celui que compte
//      `deltaNotifs` dans R04-G) ;
//    • canal `IaMemoryService.notifyListeners()` (l'autre canal, celui de la
//      mémoire IA — aucun signal ne doit non plus être émis) ;
//    • RAM : `getPronostic(courseKey)` et `pronostics.length` ;
//    • DISQUE : présence du blob `ia_pronostics_v2` ;
//    • `_reunions` : la course en RAM reste intacte (aucune réinjection).
//
//  ET — la contrepartie indispensable, sans laquelle « 0 notification » ne
//  prouverait qu'un blocage systématique : le RECALCUL LÉGITIME, lui, rend
//  `true`, écrit le pronostic, réinjecte la course en RAM ET émet bien une
//  notification. Aucune protection acquise n'a donc été affaiblie.
//
//  ⚠️ FICHIER DE TEST UNIQUEMENT. Aucune formule, aucun seuil, aucune règle
//     financière n'est touché ; aucune assertion existante n'est modifiée.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';

/// ★ DÉFAUT DE HARNAIS CORRIGÉ (mesuré : `PMU API erreur programme: HTTP 400`
///   dans les journaux A49-B). `DataRefreshService.init()` déclenche
///   `_doRefresh()` → `ZoneTurfService.chargerProgramme()` → un `http.get`
///   RÉEL. Sous `flutter_test`, le client par défaut répond 400 : la journalisation
///   partait donc sur une requête réseau inexistante au lieu du chemin voulu.
///
///   Ici, le réseau est intercepté par un client de test qui rend une réponse
///   WELL-FORMED et VIDE (`programme: {reunions: []}`), exactement comme le
///   harnais A49-A : le cache local est alors conservé (comportement de
///   production : `reunions.isEmpty && _reunions.isNotEmpty`), et aucun
///   400 parasite n'apparaît dans les journaux.
http.Client _clientProgrammeVide() => MockClient((http.Request r) async =>
    http.Response(
      jsonEncode(<String, Object?>{
        'programme': <String, Object?>{'reunions': <Object?>[]},
      }),
      200,
      headers: const <String, String>{'content-type': 'application/json'},
    ));

// ─────────────────────────────── Outils ────────────────────────────────────

String _fmt(DateTime d) => '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

ZtPartant _partant(int num) => ZtPartant(
      numero: '$num',
      nom: 'CHEVAL_$num',
      driver: 'DRIVER_$num',
      entraineur: 'ENTR_$num',
      proprietaire: 'PROP_$num',
      gains: '${num * 10000}',
      record: '1\'1${num % 10}"0',
      musique: '1a2a3a4a5a',
      cote: '4.0',
      ageSexe: '5 M',
      poids: 57.0 + num,
      placeDepartInt: num,
      joursRepos: 10 + num,
      hippodromeActuel: 'VINCENNES',
      statsJockeyCsv: 'JOCKEY_$num|15|40|12',
      statsHippodromeCsv: 'VINCENNES|20|45|15',
      statsEntraineurCsv: 'ENTR_$num|12|33|8',
      eloRating: 1500.0,
      eloNbCourses: 20,
      eloVariationMois: 5.0,
      statsTerrainCsv: 'bon|6|2|4',
      gainsDernierAn: num * 5000,
      scoreIA: 70.0 - num,
    );

ZtCourse _course({
  required int numCourse,
  required String dateStr,
  String nom = 'PRIX A49-B',
  bool sansPartant6 = false,
}) =>
    ZtCourse(
      numCourse: numCourse,
      anchor: 'R1C$numCourse',
      nom: nom,
      heure: '13:45',
      distance: '2100',
      prix: '50000',
      type: 'Trot Attelé',
      piste: 'Cendrée',
      categorie: 'Course D',
      isQuinte: false,
      pronosticZt: const <int>[],
      partants: List<ZtPartant>.generate(6, (int i) {
        final int n = i + 1;
        final ZtPartant base = _partant(n);
        if (sansPartant6 && n == 6) {
          return base.copyWith(statutPmu: 'NON_PARTANT');
        }
        return base;
      }),
      dateStr: dateStr,
    );

ZtReunion _reunion({
  required String code,
  required String dateStr,
  required List<ZtCourse> courses,
}) =>
    ZtReunion(
      code: code,
      lieu: 'VINCENNES',
      discipline: 'Trot Attelé',
      dateStr: dateStr,
      courses: courses,
    );

/// Sème le CACHE LOCAL du jour puis le relit par le chemin de PRODUCTION
/// (`DataRefreshService.init()` → `_chargerCacheLocal()`), exactement comme
/// le harnais du témoin A48-T.
Future<void> _semerCacheLocal(List<ZtReunion> reunions) async {
  final String cle = 'cache_reunions_${_fmt(DateTime.now())}';
  SharedPreferences.setMockInitialValues(<String, Object>{
    'ia_precision_migrated_v3': true,
    'ia_poids_v3': json.encode(<String, Object?>{
      'nbMisesAJour': 0,
      'calibrationScore': 50.0,
    }),
    'ia_seuils_v1': json.encode(<String, Object?>{}),
    'ia_precision_v2': json.encode(<String, Object?>{}),
    'ia_stats_labels_v1': json.encode(<String, Object?>{}),
    'ia_stats_types_v1': <String>[],
    'ia_journal_v2': <String>[],
    cle: json.encode(reunions
        .map((ZtReunion r) => <String, Object?>{
              'code': r.code,
              'lieu': r.lieu,
              'discipline': r.discipline,
              'dateStr': r.dateStr,
              'courses': r.courses.map((ZtCourse c) => c.toJson()).toList(),
            })
        .toList()),
    '${cle}_ts': DateTime.now().millisecondsSinceEpoch,
  });

  ZoneTurfService.viderCachePourResetComplet();
  DataRefreshService.instance.viderMemoirePourResetComplet();
  await IaMemoryService.instance.recharger();
  await http.runWithClient(() => DataRefreshService.init(), _clientProgrammeVide);
  // Laisse le rafraîchissement réseau lancé par `init()` se terminer (le réseau
  // échoue en test ; le cache local est conservé) avant d'ouvrir les compteurs.
  await _laisserProgresser(60);
  await Future<void>.delayed(const Duration(milliseconds: 80));
  await _laisserProgresser(60);
}

Future<void> _laisserProgresser([int tours = 40]) async {
  for (int i = 0; i < tours; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

List<int> _numerosEnRam(String codeReunion, int numCourse) {
  for (final ZtReunion r in DataRefreshService.instance.reunions) {
    if (r.code != codeReunion) continue;
    for (final ZtCourse c in r.courses) {
      if (c.numCourse == numCourse) {
        return c.partants
            .map((ZtPartant p) => int.tryParse(p.numero) ?? -1)
            .toList()
          ..sort();
      }
    }
  }
  return const <int>[];
}

Future<bool> _blobPronosticsPresent() async {
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  return prefs.containsKey('ia_pronostics_v2');
}

/// ★ INSTANTANÉ DU DISQUE — REMPLACE LES ASSERTIONS « 0 pronostic » QUI
///   ÉTAIENT FAUSSES PAR CONSTRUCTION DANS CE HARNAIS.
///
///   [MESURÉ] `DataRefreshService.init()` exécute
///   `_enregistrerPronosticsAuto()` (isolate) et inscrit donc, pour CHAQUE
///   course du programme chargé, un pronostic LÉGITIME. Exiger « mémoire IA
///   vide » après le semis était donc une assertion de HARNAIS erronée, pas
///   une propriété de la production (journal : `🧠 1 pronostic(s) IA
///   enregistrés (isolate)`).
///
///   La bonne mesure — plus forte, et indépendante de cet état initial — est
///   de comparer un INSTANTANÉ avant/après : si rien n'a été écrit ni
///   modifié, les deux instantanés sont identiques au caractère près.
Future<String> _instantaneDisque() async {
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  final List<String> cles = prefs.getKeys().toList()..sort();
  return jsonEncode(<String, String?>{
    for (final String k in cles) k: prefs.get(k)?.toString(),
  });
}

/// Instantané de la mémoire IA : identité de chaque pronostic + ses scores.
/// Sert à démontrer qu'un refus n'ALTÈRE aucune fiche existante.
String _instantaneMemoire() {
  final List<IaPronostic> ps = IaMemoryService.instance.pronostics.toList()
    ..sort((IaPronostic a, IaPronostic b) => a.courseKey.compareTo(b.courseKey));
  return jsonEncode(<String, Object?>{
    for (final IaPronostic p in ps)
      p.courseKey: <String, Object?>{
        'nom': p.nomCourse,
        'date': p.datePronostic.toIso8601String(),
        'scores': p.scoresIA,
        'confiance': p.confiancePredite,
      },
  });
}

/// Compte les notifications des DEUX canaux pendant [corps].
class _Compteurs {
  int refresh = 0;
  int memoire = 0;

  void brancher() {
    DataRefreshService.instance.addListener(_surRefresh);
    IaMemoryService.instance.addListener(_surMemoire);
  }

  void debrancher() {
    DataRefreshService.instance.removeListener(_surRefresh);
    IaMemoryService.instance.removeListener(_surMemoire);
  }

  void _surRefresh() => refresh++;
  void _surMemoire() => memoire++;
}

// A53 — la publication conserve les six officiels et ne classe que les cinq actifs.
List<int> _actifsPubliesR1C1() {
  final course = DataRefreshService.instance.reunions
      .singleWhere((r) => r.code == 'R1').courses
      .singleWhere((c) => c.numCourse == 1);
  expect(_numerosEnRam('R1', 1), [1, 2, 3, 4, 5, 6]);
  final six = course.partants.singleWhere((p) => p.numInt == 6);
  expect([six.statutPmu, six.rang, six.scoreIA], ['NON_PARTANT', 0, 0.0]);
  final actifs = course.partantsParRangIA.map((p) => p.numInt).toList();
  expect(actifs, unorderedEquals([1, 2, 3, 4, 5]));
  expect(course.partantsParRangIA.map((p) => p.rang), [1, 2, 3, 4, 5]);
  return actifs;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDownAll(() {
    DataRefreshService.instance.dispose();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  B-1 — TÉMOIN DE BASE : identité DÉMONTRÉE ⇒ le recalcul a lieu,
  //        il rend `true`, il ÉCRIT et il NOTIFIE (les deux canaux).
  //  Sans ce témoin, « 0 notification » ne distinguerait pas un refus d'un
  //  blocage systématique : la protection ne doit pas être un sur-blocage.
  // ═══════════════════════════════════════════════════════════════════════
  test('A49-B-1 — recalcul LÉGITIME : `true`, pronostic écrit, course '
      'réinjectée, notification émise', () async {
    final String jour = _fmt(DateTime.now());
    await _semerCacheLocal(<ZtReunion>[
      _reunion(code: 'R1', dateStr: jour, courses: <ZtCourse>[
        _course(numCourse: 1, dateStr: jour),
      ]),
    ]);

    final _Compteurs c = _Compteurs()..brancher();
    addTearDown(c.debrancher);

    final bool ok = await DataRefreshService.instance.reAnalyserCourse(
      courseKey: 'R1C1_$jour',
      course: _course(numCourse: 1, dateStr: jour, sansPartant6: true),
      codeReunionSource: 'R1',
      retraits: const <int>[6],
    );
    await _laisserProgresser(20);

    expect(ok, isTrue, reason: '★ identité démontrée : le recalcul a EU LIEU');

    // ── RAM : la fiche existe sous SON identité, et pas sous une autre.
    expect(IaMemoryService.instance.getPronostic('R1C1_$jour'), isNotNull,
        reason: '★ le pronostic est écrit sous l\'identité démontrée');
    expect(IaMemoryService.instance.pronostics.length, 1);

    // ── DISQUE : le blob est réellement présent.
    expect(await _blobPronosticsPresent(), isTrue,
        reason: '★ l\'écriture disque a bien eu lieu');

    // ── RAM `_reunions` : la course réinjectée n'a plus que 5 partants actifs.
    final List<int> apres = _actifsPubliesR1C1();
    expect(apres.length, 5, reason: '★ réinjection RAM (mesuré : $apres)');
    expect(apres.contains(6), isFalse);

    // ── CANAUX : la notification est bien émise quand le recalcul a lieu.
    expect(c.refresh, greaterThanOrEqualTo(1),
        reason: '★ canal DataRefreshService : un recalcul RÉEL est annoncé');
    expect(c.memoire, greaterThanOrEqualTo(1),
        reason: '★ canal IaMemoryService : la mémoire a bien été mise à jour');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  B-2 — LE CŒUR DE §2.3 : identité REFUSÉE (réunion parente fausse).
  //        C'est le scénario du témoin R04-G : aucun recalcul, donc
  //        AUCUNE notification — la raison même de l'inversion.
  // ═══════════════════════════════════════════════════════════════════════
  test('A49-B-2 — identité REFUSÉE (réunion parente fausse) : `false`, '
      'ZÉRO notification sur les DEUX canaux, aucun pronostic, RAM intacte',
      () async {
    final String jour = _fmt(DateTime.now());
    await _semerCacheLocal(<ZtReunion>[
      _reunion(code: 'R1', dateStr: jour, courses: <ZtCourse>[
        _course(numCourse: 1, dateStr: jour),
      ]),
      _reunion(code: 'R2', dateStr: jour, courses: <ZtCourse>[
        _course(numCourse: 1, dateStr: jour, nom: 'PRIX R2C1'),
      ]),
    ]);

    final String memoireAvant = _instantaneMemoire();
    final String disqueAvant = await _instantaneDisque();

    final _Compteurs c = _Compteurs()..brancher();
    addTearDown(c.debrancher);

    final bool ok = await DataRefreshService.instance.reAnalyserCourse(
      courseKey: 'R1C1_$jour',
      course: _course(numCourse: 1, dateStr: jour),
      codeReunionSource: 'R2', // ← la réunion parente réelle est R1
      retraits: const <int>[6],
    );
    await _laisserProgresser(20);

    // ── FAIT 1 : le retour d'exécution est explicite et faux.
    expect(ok, isFalse,
        reason: '★ identité non démontrée : le retour d\'exécution le DIT');

    // ── FAIT 2 : AUCUN des deux canaux n'a été notifié.
    expect(c.refresh, 0,
        reason: '★ canal DataRefreshService : aucun recalcul n\'a eu lieu, '
            'donc AUCUNE notification — c\'est la justification de '
            'l\'assertion inversée de R04-G');
    expect(c.memoire, 0,
        reason: '★ canal IaMemoryService : la garde est placée AVANT toute '
            'mutation, donc aucun signal n\'est émis');

    // ── FAIT 3 : rien n'a été écrit, ni modifié — RAM comme disque.
    //  (Les pronostics légitimes du semis restent tels quels : on compare
    //   l'instantané, ce qui est PLUS fort qu'un simple compte.)
    expect(_instantaneMemoire(), memoireAvant,
        reason: '★ la mémoire IA est identique au caractère près : aucune '
            'fiche créée, modifiée ni supprimée');
    expect(await _instantaneDisque(), disqueAvant,
        reason: '★ le disque est identique : aucune écriture n\'a eu lieu');

    // ── FAIT 4 : les DEUX courses en RAM sont intactes (aucune réinjection).
    expect(_numerosEnRam('R1', 1).length, 6,
        reason: '★ la R1C1 n\'a pas été réinjectée');
    expect(_numerosEnRam('R2', 1).length, 6,
        reason: '★ et la R2C1 n\'a pas été touchée non plus');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  B-3 — LES AUTRES CAUSES DE REFUS D'IDENTITÉ : jour contradictoire,
  //        et clé sans jour (jour non démontré). Aucune ne notifie.
  // ═══════════════════════════════════════════════════════════════════════
  test('A49-B-3 — jour contradictoire et clé sans jour : `false`, ZÉRO '
      'notification, aucune écriture', () async {
    final DateTime aujourdhui = DateTime.now();
    final String jour = _fmt(aujourdhui);
    final String hier = _fmt(aujourdhui.subtract(const Duration(days: 1)));

    await _semerCacheLocal(<ZtReunion>[
      _reunion(code: 'R1', dateStr: jour, courses: <ZtCourse>[
        _course(numCourse: 1, dateStr: jour),
      ]),
    ]);

    final _Compteurs c = _Compteurs()..brancher();
    addTearDown(c.debrancher);

    final String memoireAvant = _instantaneMemoire();
    final String disqueAvant = await _instantaneDisque();

    // (a) la clé porte le jour du jour, la COURSE porte celui d'hier.
    final bool jourContradictoire =
        await DataRefreshService.instance.reAnalyserCourse(
      courseKey: 'R1C1_$jour',
      course: _course(numCourse: 1, dateStr: hier),
      codeReunionSource: 'R1',
      retraits: const <int>[6],
    );

    // (b) la clé ne porte AUCUN jour ⇒ le jour n'est pas démontré.
    final bool cleSansJour = await DataRefreshService.instance
        .reAnalyserCourse(
      courseKey: 'R1C1',
      course: _course(numCourse: 1, dateStr: jour),
      codeReunionSource: 'R1',
      retraits: const <int>[6],
    );
    await _laisserProgresser(20);

    expect(jourContradictoire, isFalse,
        reason: '★ jour contradictoire ⇒ identité non démontrée ⇒ `false`');
    expect(cleSansJour, isFalse,
        reason: '★ clé sans jour ⇒ jour non démontré ⇒ `false`, '
            'jamais une supposition');

    expect(c.refresh, 0,
        reason: '★ deux refus, ZÉRO notification : le « faux signalement de '
            'recalcul » n\'existe plus');
    expect(c.memoire, 0);
    expect(_instantaneMemoire(), memoireAvant,
        reason: '★ deux refus : la mémoire IA est strictement inchangée');
    expect(await _instantaneDisque(), disqueAvant,
        reason: '★ aucune écriture disque');
    expect(_numerosEnRam('R1', 1).length, 6,
        reason: '★ la course en RAM est intacte');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  B-4 — LE SCÉNARIO DE R04-G, MONTÉ DÉTERMINISTE.
  //
  //  Le montage réutilise EXACTEMENT le mécanisme du témoin R04-G :
  //  `IaMemoryService.instance.hookApresGetInstancePourTest` (point de
  //  suspension qui n'existe qu'en test, nul en production) + un reset
  //  complet exécuté à l'intérieur de la fenêtre d'écriture.
  //
  //  Deux précautions, et deux seulement — ce sont elles qui rendent le
  //  scénario déterministe au lieu de dépendre de l'ordre des microtâches :
  //   ① la course est LÉGITIME (jour du programme, réunion, n° de course
  //     concordants) et PRÉSENTE dans `_reunions` : la garde d'identité
  //     (§4.3) ne peut donc PAS masquer le scénario en refusant la course
  //     avant le recalcul. Sans cela, le témoin mesurerait le refus
  //     d'identité et non la barrière de reset ;
  //   ② le reset appelé imbrique les BARRIÈRES RÉELLES — exactement l'ordre
  //     de `BackupService.reinitialiserComplet()` : `IaMemoryService` encadre
  //     (elle vide `_pronostics` et refuse l'écriture) et `DataRefreshService`
  //     est imbriquée dedans (elle incrémente la génération et vide `_reunions`
  //     dans son `finally`). MESURÉ : une seule des deux barrières ne suffit
  //     pas — avec le seul reset de `DataRefreshService`, `_pronostics`
  //     gardait le pronostic.
  //
  //  ⚠️ MESURÉ : ce que le montage initial (reset de `IaMemoryService`
  //     seulement, sans la barrière de `DataRefreshService`) donnait
  //     n'était pas le scénario voulu — il tombait après la mutation et
  //     laissait donc un succès. Le scénario est reconstruit ici pour
  //     viser la MÊME protection, pas une autre.
  // ═══════════════════════════════════════════════════════════════════════
  test('A49-B-4 — reset dans la fenêtre d\'écriture : le recalcul est '
      'annulé, rien n\'est annoncé, rien n\'est écrit', () async {
    final String jour = _fmt(DateTime.now());
    await _semerCacheLocal(<ZtReunion>[
      _reunion(code: 'R1', dateStr: jour, courses: <ZtCourse>[
        _course(numCourse: 1, dateStr: jour),
      ]),
    ]);

    // ① La course est LÉGITIME et PRÉSENTE en RAM : la garde d'identité
    //    laisse passer — c'est bien la barrière de reset qui sera mesurée.
    expect(_numerosEnRam('R1', 1).length, 6,
        reason: 'HARNAIS : la course légitime est bien chargée en RAM');

    final IaMemoryService mem = IaMemoryService.instance;
    final _Compteurs c = _Compteurs()..brancher();
    addTearDown(c.debrancher);

    int resets = 0;
    mem.hookApresGetInstancePourTest = () async {
      if (resets == 0) {
        resets++;
        // ② Les barrières réelles, IMBRIQUÉES comme dans BackupService :
        //    IaMemoryService (vide `_pronostics`, garde l'écriture) autour de
        //    DataRefreshService (incrémente la génération, vide `_reunions`).
        await mem.executerResetComplet(() async {
          await DataRefreshService.instance.executerResetComplet(() async {
            // L'effacement disque, comme le fait `BackupService` : la clé du
            // blob des pronostics disparaît. Le témoin mesure ensuite que
            // l'écriture EN VOL n'a pas pu la recréer.
            final SharedPreferences prefs =
                await SharedPreferences.getInstance();
            await prefs.remove('ia_pronostics_v2');
            await Future<void>.delayed(Duration.zero);
          });
        });
      }
    };
    addTearDown(() => mem.hookApresGetInstancePourTest = null);

    final int genAvant = DataRefreshService.instance.generationCache;
    final bool ok = await DataRefreshService.instance.reAnalyserCourse(
      courseKey: 'R1C1_$jour',
      course: _course(numCourse: 1, dateStr: jour, sansPartant6: true),
      codeReunionSource: 'R1',
      retraits: const <int>[6],
    );
    await _laisserProgresser(20);

    // ── FAIT 1 : le reset est INTERVENU DANS LA FENÊTRE VOULUE.
    expect(resets, 1,
        reason: 'HARNAIS : le reset a bien été déclenché depuis le point de '
            'suspension, donc PENDANT l\'opération');
    expect(DataRefreshService.instance.generationCache, greaterThan(genAvant),
        reason: '★ la génération du service a été incrémentée SOUS l\'opération '
            'engagée : elle est définitivement périmée');

    // ── FAIT 2 : aucune réinjection RAM obsolète.
    expect(DataRefreshService.instance.reunions, isEmpty,
        reason: '★ la RAM du service a été vidée par le reset');
    expect(_numerosEnRam('R1', 1), isEmpty,
        reason: '★ la course n\'a PAS été réinjectée depuis une réunion '
            'd\'AVANT le reset');

    // ── FAIT 3 : aucun pronostic fantôme — ni en RAM, ni sur le disque.
    expect(mem.getPronostic('R1C1_$jour'), isNull,
        reason: '★ aucun pronostic fantôme restauré');
    expect(mem.pronostics, isEmpty,
        reason: '★ `_pronostics` est vide : la mutation RAM, pourtant survenue '
            'avant le point de suspension, a été anéantie par le reset, et '
            'l\'écriture disque a été refusée');
    expect(await _blobPronosticsPresent(), isFalse,
        reason: '★ aucune écriture disque : le blob des pronostics est absent');

    // ── FAIT 4 : aucun succès de recalcul n'est annoncé.
    expect(ok, isFalse,
        reason: '★ l\'opération annulée ne rend jamais `true`');
    expect(c.refresh, 0,
        reason: '★ c\'est l\'assertion inversée de R04-G : le service '
            'n\'annonce PAS un recalcul qui n\'a pas eu lieu');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  B-5 — AUCUNE PROTECTION ACQUISE N'EST AFFAIBLIE : un pronostic
  //        LÉGITIME préexistant d'une AUTRE course survit intact à un refus.
  // ═══════════════════════════════════════════════════════════════════════
  test('A49-B-5 — un refus d\'identité ne détruit ni n\'altère un pronostic '
      'légitime préexistant d\'une autre course', () async {
    final String jour = _fmt(DateTime.now());
    await _semerCacheLocal(<ZtReunion>[
      _reunion(code: 'R1', dateStr: jour, courses: <ZtCourse>[
        _course(numCourse: 1, dateStr: jour),
      ]),
      _reunion(code: 'R2', dateStr: jour, courses: <ZtCourse>[
        _course(numCourse: 2, dateStr: jour, nom: 'PRIX R2C2'),
      ]),
    ]);

    // ① un recalcul LÉGITIME préalable : la R2C2 s'écrit.
    final bool ok1 = await DataRefreshService.instance.reAnalyserCourse(
      courseKey: 'R2C2_$jour',
      course: _course(numCourse: 2, dateStr: jour, nom: 'PRIX R2C2'),
      codeReunionSource: 'R2',
    );
    expect(ok1, isTrue, reason: 'HARNAIS : le pronostic légitime est créé');
    final String memoireAvant = _instantaneMemoire();
    final String disqueAvant = await _instantaneDisque();
    final int nbAvant = IaMemoryService.instance.pronostics.length;

    // ② un recalcul dont l'IDENTITÉ EST REFUSÉE.
    final _Compteurs c = _Compteurs()..brancher();
    addTearDown(c.debrancher);
    final bool ok2 = await DataRefreshService.instance.reAnalyserCourse(
      courseKey: 'R1C1_$jour',
      course: _course(numCourse: 1, dateStr: jour),
      codeReunionSource: 'R2',
      retraits: const <int>[3],
    );
    await _laisserProgresser(20);

    expect(ok2, isFalse);
    expect(c.refresh, 0, reason: '★ le refus n\'annonce rien');
    expect(c.memoire, 0);

    // ③ le pronostic légitime est INTOUCHÉ, et rien d'autre n'a changé.
    expect(IaMemoryService.instance.pronostics.length, nbAvant,
        reason: '★ la mémoire IA n\'a pas bougé');
    expect(_instantaneMemoire(), memoireAvant,
        reason: '★ instantané mémoire identique : ni la fiche légitime ni aucune '
            'autre n\'a été créée, modifiée ou supprimée');
    expect(await _instantaneDisque(), disqueAvant,
        reason: '★ instantané disque identique : aucune écriture');
    expect(IaMemoryService.instance.getPronostic('R2C2_$jour'), isNotNull,
        reason: '★ la fiche légitime est toujours là');
  });
}
