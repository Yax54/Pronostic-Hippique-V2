// Harnais partagé — faux serveur PMU servant des CAPTURES AUTHENTIQUES
// (`test/fixtures/recherche_pmu/multi/`) aux trois points d'accès réellement
// appelés par la chaîne financière officielle.
//
//   • `/rapports-definitifs` : fichier `R{r}C{c}_{JJMMAAAA}.json`, servi tel quel ;
//   • `/R{r}/C{c}`           : l'objet course du programme authentique
//                              `prog_{JJMMAAAA}.json`, servi tel quel ;
//   • `/participants`        : RECONSTITUÉ (aucune capture de ce point d'accès
//                              pour ces courses) : les chevaux classés portent
//                              leur rang authentique, les autres numéros
//                              déclarés sont servis `PARTANT` sans rang ni
//                              incident. Aucun incident n'est inventé.
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/arrivee_officielle_service.dart';
import 'package:pronostic_hippique/services/chaine_financiere_officielle.dart'
    show obtenirResultatOfficiel;
import 'package:pronostic_hippique/services/ia_archive_service.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/resultat_officiel_repository.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';

const String kDossierCaptures = 'test/fixtures/recherche_pmu/multi';

/// Programmes authentiques capturés, par date `JJMMAAAA`.
final Map<String, Map<String, dynamic>?> _programmes =
    <String, Map<String, dynamic>?>{};

Map<String, dynamic>? courseDuProgramme(String date, int r, int c) {
  final prog = _programmes.putIfAbsent(date, () {
    final f = File('$kDossierCaptures/prog_$date.json');
    return f.existsSync()
        ? json.decode(f.readAsStringSync()) as Map<String, dynamic>
        : null;
  });
  if (prog == null) return null;
  final reunions = ((prog['programme'] as Map)['reunions'] as List).cast<Map>();
  for (final reu in reunions) {
    if (reu['numOfficiel'] != r) continue;
    for (final co in (reu['courses'] as List).cast<Map>()) {
      if (co['numOrdre'] == c) return co.cast<String, dynamic>();
    }
  }
  return null;
}

String? rapportsAuthentiques(String date, int r, int c) {
  final f = File('$kDossierCaptures/R${r}C${c}_$date.json');
  return f.existsSync() ? f.readAsStringSync() : null;
}

/// Numéros que le point d'accès `/participants` sert `NON_PARTANT`.
///
/// ⚠️ CAPACITÉ STRICTEMENT DE TEST. Les captures authentiques ne contiennent
///    pas de non-partant ; sans cette injection, aucun témoin ne pourrait
///    démontrer l'écriture RÉELLE de `statutFavoriOfficiel`. Vide par défaut,
///    donc le comportement du harnais est inchangé tant qu'un test ne la
///    renseigne pas. Un test qui l'utilise DOIT la vider ensuite.
Set<int> nonPartantsInjectes = <int>{};

String participantsReconstitues(Map<String, dynamic> course) {
  final ordre = (course['ordreArrivee'] as List? ?? const <dynamic>[])
      .map((g) => (g as List).cast<int>())
      .toList();
  final rangs = <int, int>{};
  for (var i = 0; i < ordre.length; i++) {
    for (final n in ordre[i]) {
      rangs[n] = i + 1;
    }
  }
  final nb = (course['nombreDeclaresPartants'] as num?)?.toInt() ?? 0;
  return json.encode(<String, dynamic>{
    'participants': <Map<String, dynamic>>[
      for (var n = 1; n <= nb; n++)
        <String, dynamic>{
          'numPmu': n,
          'statut': nonPartantsInjectes.contains(n) ? 'NON_PARTANT' : 'PARTANT',
          if (rangs[n] != null) 'ordreArrivee': rangs[n],
        },
    ],
    'ecuries': <dynamic>[],
    'spriteCasaques': <String, dynamic>{},
    'cached': false,
  });
}

class CompteurReseau {
  int rapports = 0, participants = 0, courses = 0, autres = 0;
  int get total => rapports + participants + courses + autres;
}

/// Sert les captures authentiques. Une course absente des captures répond 404.
MockClient clientCapturesAuthentiques(CompteurReseau c) =>
    MockClient((http.Request req) async {
      const entetes = <String, String>{
        'content-type': 'application/json; charset=utf-8'
      };
      final p = req.url.path;
      final m = RegExp(r'/R(\d+)/C(\d+)').firstMatch(p);
      if (m == null) {
        c.autres++;
        return http.Response('{}', 404, headers: entetes);
      }
      final r = int.parse(m.group(1)!), co = int.parse(m.group(2)!);
      final date = RegExp(r'/(\d{8})/').firstMatch(p)?.group(1);
      final course = date == null ? null : courseDuProgramme(date, r, co);
      if (p.contains('rapports-definitifs')) {
        c.rapports++;
        final corps = course == null ? null : rapportsAuthentiques(date!, r, co);
        return corps == null
            ? http.Response('[]', 404, headers: entetes)
            : http.Response.bytes(utf8.encode(corps), 200, headers: entetes);
      }
      if (p.contains('participants')) {
        c.participants++;
        return course == null
            ? http.Response('{}', 404, headers: entetes)
            : http.Response.bytes(
                utf8.encode(participantsReconstitues(course)), 200,
                headers: entetes);
      }
      c.courses++;
      return course == null
          ? http.Response('{}', 404, headers: entetes)
          : http.Response.bytes(utf8.encode(json.encode(course)), 200,
              headers: entetes);
    });

Future<CompteurReseau> sousCapturesAuthentiques(
    Future<void> Function() corps) async {
  final c = CompteurReseau();
  await http.runWithClient(corps, () => clientCapturesAuthentiques(c));
  return c;
}

/// Mémoire IA amorcée avec [pronostics], dépôt des résultats officiels VIDE.
Future<void> amorcerMemoireEtDepotVides(List<IaPronostic> pronostics) async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    'flutter.ia_pronostics_v2':
        pronostics.map((p) => json.encode(p.toJson())).toList(),
    'flutter.ia_precision_migrated_v3': true,
  });
  SharedPreferences.resetStatic();
  ZoneTurfService.viderCachePourResetComplet();
  ArriveeOfficielleService.instance.viderMemoireSeulement();
  await IaArchiveService.instance.reinitialiserMemoirePourTest();
  await IaMemoryService.instance.recharger();
  await IaArchiveService.instance.charger();
  final repo = ResultatOfficielRepository.instance;
  repo.oublierChargementPourTest();
  await repo.viderPourTest();
  repo.oublierChargementPourTest();
  await repo.charger();
}

/// Pronostic dont le classement IA est exactement [ordreIA] (scores décroissants).
IaPronostic pronosticSur(
  String courseKey, {
  required String typePari,
  required List<int> ordreIA,
  List<int>? arrivee,
  DateTime? jour,
  String discipline = 'Steeple-chase',
}) {
  final d = jour ?? DateTime.now().subtract(const Duration(days: 3));
  final scores = <String, double>{
    for (var i = 0; i < ordreIA.length; i++) '${ordreIA[i]}': 95.0 - 5.0 * i,
  };
  final top3 = arrivee == null
      ? null
      : ordreIA.take(3).where((n) => arrivee.take(3).contains(n)).length;
  final top5 = arrivee == null
      ? null
      : ordreIA.take(5).where((n) => arrivee.take(5).contains(n)).length;
  final rang = arrivee == null ? -1 : arrivee.indexOf(ordreIA.first);
  return IaPronostic(
    courseKey: courseKey,
    nomCourse: 'Course $courseKey',
    hippodrome: 'Auteuil',
    discipline: discipline,
    datePronostic: d,
    dateResultat: arrivee == null ? null : d,
    scoresIA: scores,
    scoresCriteres: const <String, ScoresCriteres>{},
    resultatsReels: arrivee != null,
    arriveeReelle: arrivee,
    typePariConseille: typePari,
    confiancePredite: 70.0,
    varianceScores: 12.5,
    favoriIaNom: 'Cheval ${ordreIA.first}',
    rangFavoriIaDansArrivee: rang >= 0 ? rang + 1 : null,
    nbTop3DansArriveeReelle: top3,
    nbTop5DansArriveeReelle: top5,
  );
}

/// Un cheval dont TOUS les critères valent [v] (score simulé = [v] à
/// multiplicateurs neutres) — nécessaire au Laboratoire, qui reclasse.
ScoresCriteres criteresUniformes(double v) => ScoresCriteres(
      forme: v, gains: v, record: v, cote: v, constance: v, victoires: v,
      discipline: v, distSpec: v, jockey: v, repos: v, hippo: v,
      entraineur: v, elo: v, terrain: v, divergence: v, poidsRel: v,
      progression: v, mouvCote: v, placeDepart: v,
    );

/// Même pronostic que [pronosticSur], SANS résultat, avec des critères
/// uniformes alignés sur le classement IA.
///
/// ★ RECTIFICATION 14/12/2026 — CAUSE MESURÉE D'EF-02 ET DE MP-01.
///
/// Ce helper alimentait `ordreIA` mais laissait `nbInscrits` ET
/// `nbPartantsAnalyses` à `null`. Or ARB-57 s'applique désormais dès le
/// premier pronostic (date de rupture et borne d'activation supprimées,
/// l'installation repartant neuve) : sans effectif, le verdict rend
/// `indetermine`, l'indéterminé est — à juste titre — exclu du dénominateur,
/// et la course disparaissait purement et simplement des statistiques.
///
/// La production, elle, renseigne toujours l'effectif (`nombreDeclaresPartants`
/// lu au programme PMU : `ia_memory_service` l.3583, 3776, 7309) et
/// `nbPartantsAnalyses`. Le harnais fait désormais de même, avec les valeurs
/// AUTHENTIQUES lues dans le programme quand la course y figure — jamais
/// inventées. Si la course est absente du programme, on retombe sur la taille
/// de l'ordre IA, qui est une borne inférieure honnête du nombre de partants.
IaPronostic pronosticEnAttente(
  String courseKey, {
  required String typePari,
  required List<int> ordreIA,
  DateTime? jour,
  String discipline = 'Steeple-chase',
  int? nbInscrits,
  int? nbPartantsAnalyses,
}) {
  final d = jour ?? DateTime.now().subtract(const Duration(days: 3));
  // Effectif AUTHENTIQUE du programme PMU, quand la course y est présente.
  // courseKey a la forme 'R{r}C{c}_{jjmmAAAA}'.
  final m = RegExp(r'^R(\d+)C(\d+)_(\d{8})$').firstMatch(courseKey);
  int? effectifProgramme;
  if (m != null) {
    final co = courseDuProgramme(
        m.group(3)!, int.parse(m.group(1)!), int.parse(m.group(2)!));
    effectifProgramme = co?['nombreDeclaresPartants'] as int?;
  }
  return IaPronostic(
    courseKey: courseKey,
    nomCourse: 'Course $courseKey',
    hippodrome: 'Auteuil',
    discipline: discipline,
    datePronostic: d,
    scoresIA: <String, double>{
      for (var i = 0; i < ordreIA.length; i++) '${ordreIA[i]}': 95.0 - 5.0 * i,
    },
    scoresCriteres: <String, ScoresCriteres>{
      for (var i = 0; i < ordreIA.length; i++)
        '${ordreIA[i]}': criteresUniformes(95.0 - 5.0 * i),
    },
    typePariConseille: typePari,
    confiancePredite: 70.0,
    varianceScores: 12.5,
    favoriIaNom: 'Cheval ${ordreIA.first}',
    nbInscrits: nbInscrits ?? effectifProgramme,
    nbPartantsAnalyses: nbPartantsAnalyses ?? effectifProgramme ?? ordreIA.length,
  );
}

/// Arrivée officielle plate de la capture (premier cheval de chaque rang).
List<int> arriveeAuthentique(String date, int r, int c) => <int>[
      for (final g in (courseDuProgramme(date, r, c)!['ordreArrivee'] as List))
        ...(g as List).cast<int>(),
    ];

/// Inscrit dans L0 (arrivées officielles) les arrivées AUTHENTIQUES des courses
/// données, avec leur `nombreDeclaresPartants`. À appeler après
/// [amorcerMemoireEtDepotVides].
Future<void> amorcerArriveesOfficielles(
    String date, List<(int, int)> courses) async {
  final l0 = ArriveeOfficielleService.instance;
  l0.viderMemoireSeulement();
  await l0.charger();
  for (final (r, c) in courses) {
    final co = courseDuProgramme(date, r, c)!;
    final e = await l0.enregistrer(EntreeArrivee(
      courseKey: 'R${r}C${c}_$date',
      rangs: <List<int>>[
        for (final g in co['ordreArrivee'] as List) (g as List).cast<int>(),
      ],
      declares: (co['nombreDeclaresPartants'] as num).toInt(),
    ));
    if (!e.succes) throw StateError('L0 : écriture refusée pour R${r}C$c');
  }
}

/// Numéros payés au Simple Placé, lus dans la capture authentique.
Set<int> placesPayeesAuthentiques(String date, int r, int c) {
  final blocs = json.decode(rapportsAuthentiques(date, r, c)!) as List;
  for (final b in blocs.cast<Map>()) {
    if (b['typePari'] == 'E_SIMPLE_PLACE') {
      return <int>{
        for (final x in (b['rapports'] as List).cast<Map>())
          int.parse('${x['combinaison']}'.trim()),
      };
    }
  }
  return <int>{};
}

/// Fait conserver par la chaîne officielle les résultats AUTHENTIQUES des
/// courses données (rapports + arrivée + participants reconstitués).
Future<void> conserverResultatsOfficiels(
    String date, List<(int, int)> courses) async {
  await sousCapturesAuthentiques(() async {
    for (final (r, c) in courses) {
      final rec = await obtenirResultatOfficiel(
        identite: IdentiteCoursePmu.depuisCourseKey('R${r}C${c}_$date')!,
        autoriserReseau: true,
      );
      if (!rec.estDisponible) {
        throw StateError('résultat officiel non obtenu pour R${r}C$c');
      }
    }
  });
}
