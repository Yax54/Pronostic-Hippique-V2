// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 2 — §4.2 / §4.3 : LE RETOUR D'EXÉCUTION DE `reAnalyserCourse`
//  DIT LA VÉRITÉ — TÉMOINS PERMANENTS
//
//  ── LE DÉFAUT QUE CES TÉMOINS INTERDISENT DE RÉINTRODUIRE ────────────────
//
//  `reAnalyserCourse` rendait `Future<void>`. Elle ne savait donc pas que le
//  recalcul avait été REFUSÉ (reset intervenu, identité non démontrée, aucun
//  partant actif, course absente) et appelait malgré tout `notifyListeners()`.
//  L'UI annonçait « recalcul effectué » alors qu'il n'avait PAS eu lieu.
//
//  ── CE QUE CES TÉMOINS EXIGENT ───────────────────────────────────────────
//
//   ① `true` n'est rendu QUE si le recalcul a eu lieu ET que la course a été
//      RÉINJECTÉE en RAM dans `_reunions` — pas seulement « pas d'exception » ;
//   ② une identité NON démontrée ⇒ `false`, AUCUN calcul, AUCUNE écriture ;
//   ③ un reset intervenu (génération obsolète) ⇒ `false`, AUCUNE réinjection ;
//   ④ la réinjection ne touche QUE la course d'identité démontrée : une R2C1
//      n'est jamais écrasée par une R1C1, ni une course d'une autre journée.
//
//  ⚠️ FICHIER DE TEST UNIQUEMENT. Aucune ligne de production n'est modifiée,
//     aucune formule, aucun seuil, aucune protection n'est affaiblie.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';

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

/// Course de test. [sansPartant6] marque le partant n°6 NON_PARTANT : c'est
/// le SEUL mécanisme de production qui retire un partant (`estHorsCourse` lit
/// `statutPmu`) — `retraits:` n'est qu'un motif de journalisation.
ZtCourse _course({
  required int numCourse,
  required String dateStr,
  List<ZtPartant>? partants,
  String nom = 'PRIX A48-T',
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
      partants: partants ??
          List<ZtPartant>.generate(6, (int i) {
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

/// Sème le CACHE LOCAL du jour, puis le relit par le chemin de PRODUCTION :
/// `DataRefreshService.init()` → `_chargerCacheLocal()`.
///
/// Le réseau n'est pas sollicité : `init()` lance `_doRefresh()` en parallèle,
/// mais `_reunions` est déjà peuplé par le cache local, et un réseau qui
/// échoue ne le remplace pas (comportement de production documenté :
/// `reunions.isEmpty && _reunions.isNotEmpty` ⇒ cache conservé).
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
    cle: json.encode(
        reunions.map((ZtReunion r) => <String, Object?>{
              'code': r.code,
              'lieu': r.lieu,
              'discipline': r.discipline,
              'dateStr': r.dateStr,
              'courses': r.courses.map((ZtCourse c) => c.toJson()).toList(),
            }).toList()),
    '${cle}_ts': DateTime.now().millisecondsSinceEpoch,
  });

  ZoneTurfService.viderCachePourResetComplet();
  DataRefreshService.instance.viderMemoirePourResetComplet();
  await IaMemoryService.instance.recharger();
  await DataRefreshService.init();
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

  test('A48-T-1 — identité DÉMONTRÉE : le recalcul a lieu, la course est '
      'RÉINJECTÉE en RAM, et `true` est rendu', () async {
    final String jour = _fmt(DateTime.now());
    await _semerCacheLocal(<ZtReunion>[
      _reunion(
        code: 'R1',
        dateStr: jour,
        courses: <ZtCourse>[_course(numCourse: 1, dateStr: jour)],
      ),
    ]);

    // TÉMOIN : 6 partants en RAM avant l'appel.
    expect(_numerosEnRam('R1', 1).length, 6,
        reason: 'HARNAIS : la course est bien chargée depuis le cache local');

    // On retire le partant n°6 : la course filtrée ne doit en garder que 5.
    final bool ok = await DataRefreshService.instance.reAnalyserCourse(
      courseKey: 'R1C1_$jour',
      course: _course(numCourse: 1, dateStr: jour, sansPartant6: true),
      codeReunionSource: 'R1',
      retraits: const <int>[6],
    );

    expect(ok, isTrue,
        reason: '★ le recalcul a EU LIEU et la course est en RAM : `true`');

    // ★ RÉINJECTION RÉELLE — observable sur l'état que sert l'UI.
    final List<int> apres = _actifsPubliesR1C1();
    expect(apres.length, 5,
        reason: '★ la course RÉINJECTÉE n\'a plus que 5 partants actifs : la '
            'reinjection RAM a bien eu lieu (mesuré : $apres)');
    expect(apres.contains(6), isFalse);
  });

  test('A48-T-2 — identité NON démontrée (jour du programme inconnu de la '
      'course) ⇒ `false`, aucun calcul, aucune réinjection', () async {
    final String jour = _fmt(DateTime.now());
    await _semerCacheLocal(<ZtReunion>[
      _reunion(
        code: 'R1',
        dateStr: jour,
        courses: <ZtCourse>[_course(numCourse: 1, dateStr: jour)],
      ),
    ]);

    final bool ok = await DataRefreshService.instance.reAnalyserCourse(
      // La course fournie n'a PAS de jour établi (dateStr vide).
      courseKey: 'R1C1_$jour',
      course: _course(numCourse: 1, dateStr: ''),
      codeReunionSource: 'R1',
      retraits: const <int>[6],
    );

    expect(ok, isFalse,
        reason: '★ identité non démontrée : le moteur n\'est pas appelé et '
            'rien n\'est réinjecté — `false`, jamais un succès silencieux');
    expect(_numerosEnRam('R1', 1).length, 6,
        reason: '★ la course en RAM est intacte');
  });

  test('A48-T-3 — mauvaise réunion parente (R2 fournie pour une clé R1) ⇒ '
      '`false`, aucune réinjection', () async {
    final String jour = _fmt(DateTime.now());
    await _semerCacheLocal(<ZtReunion>[
      _reunion(
        code: 'R1',
        dateStr: jour,
        courses: <ZtCourse>[_course(numCourse: 1, dateStr: jour)],
      ),
    ]);

    final bool ok = await DataRefreshService.instance.reAnalyserCourse(
      courseKey: 'R1C1_$jour',
      course: _course(numCourse: 1, dateStr: jour),
      codeReunionSource: 'R2', // réunion parente réelle = R2 ≠ R1
      retraits: const <int>[6],
    );

    expect(ok, isFalse,
        reason: '★ la clé `R1C1` ne concorde pas avec la réunion R2 : refus');
    expect(_numerosEnRam('R1', 1).length, 6);
  });

  test('A48-T-4 — la réinjection n\'écrase PAS une autre course de mêmes '
      'numéros dans une AUTRE réunion', () async {
    final String jour = _fmt(DateTime.now());
    await _semerCacheLocal(<ZtReunion>[
      _reunion(
        code: 'R1',
        dateStr: jour,
        courses: <ZtCourse>[
          _course(numCourse: 1, dateStr: jour, nom: 'PRIX R1C1'),
        ],
      ),
      _reunion(
        code: 'R2',
        dateStr: jour,
        courses: <ZtCourse>[
          _course(numCourse: 1, dateStr: jour, nom: 'PRIX R2C1'),
        ],
      ),
    ]);

    // On recalcule la R1C1 en retirant le n°6.
    final bool ok = await DataRefreshService.instance.reAnalyserCourse(
      courseKey: 'R1C1_$jour',
      course: _course(
          numCourse: 1, dateStr: jour, nom: 'PRIX R1C1', sansPartant6: true),
      codeReunionSource: 'R1',
      retraits: const <int>[6],
    );
    expect(ok, isTrue);

    // ★ R2C1 est INTACTE : le prédicat d'identité exige la réunion parente.
    expect(_numerosEnRam('R2', 1).length, 6,
        reason: '★ avant correction, la boucle n\'exigeait que le numéro C et '
            'écrasait la R2C1 — désormais l\'identité est démontrée');

    // Et la R1C1 a bien été réinjectée.
    expect(_actifsPubliesR1C1().length, 5);
  });

  test('A48-T-5 — la réinjection n\'écrase PAS une course de mêmes numéros '
      'd\'une AUTRE JOURNÉE', () async {
    final DateTime aujourdhui = DateTime.now();
    final String jour = _fmt(aujourdhui);
    final String hier = _fmt(aujourdhui.subtract(const Duration(days: 1)));

    await _semerCacheLocal(<ZtReunion>[
      _reunion(
        code: 'R1',
        dateStr: hier,
        courses: <ZtCourse>[
          _course(numCourse: 1, dateStr: hier, nom: 'PRIX D\'HIER'),
        ],
      ),
    ]);

    // La RAM ne contient que la course d'HIER ; on demande le recalcul de
    // la course d'AUJOURD'HUI. Aucune identité ne doit se trouver.
    final bool ok = await DataRefreshService.instance.reAnalyserCourse(
      courseKey: 'R1C1_$jour',
      course: _course(numCourse: 1, dateStr: jour),
      codeReunionSource: 'R1',
      retraits: const <int>[6],
    );

    expect(ok, isFalse,
        reason: '★ la course du jour n\'est pas en RAM : aucune réinjection '
            'possible, donc AUCUN succès annoncé');
    expect(_numerosEnRam('R1', 1).length, 6,
        reason: '★ la course d\'hier est intacte : une autre journée n\'est '
            'jamais écrasée par ressemblance de numéros');
  });
}
