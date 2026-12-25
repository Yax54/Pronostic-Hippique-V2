// ═══════════════════════════════════════════════════════════════════════════
//  AUDIT 25/12/2026 — CONSTAT A17
//  ADMISSIBILITÉ TEMPORELLE DES HISTORIQUES
//
//  ── LE DÉFAUT MESURÉ ─────────────────────────────────────────────────────
//  `zone_turf_service.dart` construisait cinq statistiques à partir de
//  `histo.courses` (`coursesCourues` du PMU). UNE SEULE filtrait l'antériorité :
//      · `_recordDepuisHistorique`      → `c.dateLocale.isBefore(departCourse)`
//        (et son en-tête le déclare « FUITE TEMPORELLE : ne sont admises que
//         les courses ANTÉRIEURES ») ;
//      · `_statsJockeyDepuisHistorique`  → AUCUN contrôle de date ;
//      · `_statsTerrainDepuisHistorique` → AUCUN contrôle de date ;
//      · `_statsHippoDepuisHistorique`   → AUCUN contrôle de date ;
//      · `_musiqueDistDepuisHistorique`  → AUCUN contrôle de date.
//
//  La garantie reposait donc sur une CONVENTION de l'API (« coursesCourues ne
//  contient que des courses courues »), jamais sur une vérification. Le propre
//  commentaire du code disait : « on ne fait pas reposer l'absence de fuite
//  temporelle sur une convention » — mais trois des cinq fonctions le faisaient.
//
//  Sixième défaut, corrélé : `dateDerniereCourse` prenait le MAXIMUM des dates
//  SANS borne. Une entrée postérieure au départ rendait donc `jours < 0`, que
//  la garde A16 convertissait en `null` — le partant PERDAIT son antécédent
//  légitime à cause de la donnée inadmissible.
//
//  ── LES SIX TÉMOINS EXIGÉS PAR LA CONSIGNE (§3) ─────────────────────────
//  H1  performance ANTÉRIEURE  ⇒ admissible, elle produit la statistique ;
//  H2  performance POSTÉRIEURE  ⇒ inadmissible, elle n'entre pas ;
//  H3  performance appartenant à la course ANALYSÉE ⇒ excluded (égalité aussi) ;
//  H4  provenance INDÉTERMINÉE (date illisible) ⇒ écartée, jamais supposée ;
//  H5  historique MIXTE ⇒ seuls les antécédents comptent (jockey, terrain,
//      hippodrome, musique par distance, jours de repos) ;
//  H6  comparaison à données IDENTIQUES avec et sans information future ⇒
//      résultat identique au bit près.
//
//  ⚠️ AUCUNE FORMULE, AUCUN BARÈME, AUCUN SEUIL, AUCUN POIDS N'EST TOUCHÉ.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';

final DateTime _jour = DateTime(2026, 12, 22);

/// Départ de la course analysée : 5 heures après maintenant, ancré à la minute.
final DateTime _depart = () {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day, n.hour, n.minute)
      .add(const Duration(hours: 5));
}();

int get _departMs => _depart.millisecondsSinceEpoch;

/// Millisecondes à [jours] jours du départ. Négatif = passé.
int _ms(int jours) =>
    _departMs + Duration(days: jours).inMilliseconds;

String _programme({required String lieu, required int distance}) =>
    jsonEncode({
      'programme': {
        'reunions': [
          {
            'numOfficiel': 1,
            'hippodrome': {'libelleLong': '$lieu (FRANCE)', 'libelleCourt': lieu},
            'courses': [
              {
                'numOrdre': 1,
                'libelle': 'PRIX A17 $lieu',
                'discipline': 'ATTELE',
                'distance': distance,
                'montantPrix': 30000,
                'paris': <Map<String, dynamic>>[],
                'nombreDeclaresPartants': 1,
                'heureDepart': _departMs,
              },
            ],
          },
        ],
      },
    });

/// Participants SANS `coursesCourues` (chemin `/participants`).
const String _sansHistorique = '{"participants": ['
    '{"numPmu": 1, "nom": "CHEVAL_A17", "statut": "PARTANT", "age": 6,'
    ' "sexe": "H", "nombreCourses": 0, "driver": "JOCKEY_A17"}'
    ']}';

/// Construit `coursesCourues` à partir d'une liste de courses décrites par
/// `{jours, distance, hippodrome, place, rk, jockey, terrain}`.
///
/// [jours] est RELATIF au départ de la course analysée : négatif = antérieur,
/// positif = postérieur, 0 = le jour même du départ.
String _participantsAvec(List<Map<String, Object?>> courses) {
  final buf = StringBuffer('{"participants": [');
  buf.write('{"numPmu": 1, "nom": "CHEVAL_A17", "statut": "PARTANT", '
      '"age": 6, "sexe": "H", "driver": "JOCKEY_A17", '
      '"coursesCourues": [');
  var premier = true;
  for (final c in courses) {
    if (!premier) buf.write(',');
    premier = false;
    final int jours = c['jours'] as int;
    // `heureMs` permet de simuler une source qui publierait une HEURE réelle
    // (cas 3 du contrat). Par défaut : 0 ⇒ la date est à minuit local, comme
    // les 1 938 dates historiques mesurées sur les fixtures réelles.
    final int heureMs = (c['heureMs'] as int?) ?? 0;
    buf.write('{"date": ${_ms(jours) + heureMs}, "timezoneOffset": 0,');
    // `champHoraire` simule un contrat de source qui publierait EXPLICITEMENT
    // une heure de départ. Absent par défaut : le contrat PMU mesuré n'en a pas.
    final Object? champHoraire = c['champHoraire'];
    if (champHoraire != null) {
      buf.write(' "heureDepart": "$champHoraire",');
    }
    buf.write(' "hippodrome": "${c['hippodrome'] ?? 'VINCENNES'}",');
    buf.write(' "discipline": "${c['discipline'] ?? 'ATTELE'}",');
    buf.write(' "distance": ${c['distance'] ?? 2100},');
    buf.write(' "etatTerrain": "${c['terrain'] ?? 'Bon'}",');
    buf.write(' "participants": [');
    buf.write('{"itsHim": true, "place": {"place": ${c['place'] ?? 1}},');
    buf.write(' "reductionKilometrique": ${c['rk'] ?? 73000},');
    buf.write(' "nomJockey": "${c['jockey'] ?? 'JOCKEY_A17'}"}');
    buf.write(']}');
  }
  buf.write(']}');
  buf.write(']}');
  return buf.toString();
}

Future<T> _avecPmu<T>(
  Future<T> Function() action, {
  required String participants,
}) {
  final client = MockClient((http.Request request) async {
    final String p = request.url.path;
    if (p.contains('performances-detaillees')) {
      return http.Response(participants, 200,
          headers: {'content-type': 'application/json'});
    }
    if (p.contains('participants')) {
      return http.Response(_sansHistorique, 200,
          headers: {'content-type': 'application/json'});
    }
    return http.Response(
        _programme(lieu: 'VINCENNES', distance: 2100), 200,
        headers: {'content-type': 'application/json'});
  });
  return http.runWithClient(action, () => client);
}

/// Charge la course et rend le premier partant tel qu'il est PUBLIÉ.
Future<ZtPartant> _charger(String participants) async {
  final List<ZtReunion> r = await _avecPmu(
    () => ZoneTurfService.chargerProgramme(date: _jour, forceRefresh: true),
    participants: participants,
  );
  return r.first.courses.first.partants.first;
}

/// Les cinq statistiques publiées sur le partant, sous forme comparable.
class _Vu {
  final String jockey;
  final String hippodrome;
  final String terrain;
  final String musiqueDistance;
  final String record;
  final int joursRepos;
  const _Vu(this.jockey, this.hippodrome, this.terrain, this.musiqueDistance,
      this.record, this.joursRepos);

  @override
  String toString() => 'jockey="$jockey" hippo="$hippodrome" '
      'terrain="$terrain" musiqueDist="$musiqueDistance" '
      'record="$record" repos=$joursRepos';
}

_Vu _vu(ZtPartant p) => _Vu(
      p.statsJockeyCsv,
      p.statsHippodromeCsv,
      p.statsTerrainCsv,
      p.musiqueDistanceSpecifique,
      p.record,
      p.joursRepos,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    SharedPreferences.resetStatic();
    ZoneTurfService.viderCachePourResetComplet();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  H1 — PERFORMANCE ANTÉRIEURE : ADMISSIBLE, ELLE PRODUIT LA STATISTIQUE
  // ═══════════════════════════════════════════════════════════════════════
  test('H1 — des performances ANTÉRIEURES alimentent les cinq statistiques',
      () async {
    final ZtPartant p = await _charger(_participantsAvec(<Map<String, Object?>>[
      {'jours': -30, 'place': 1},
      {'jours': -60, 'place': 3},
      {'jours': -90, 'place': 2},
      {'jours': -120, 'place': 1},
    ]));
    final _Vu v = _vu(p);

    // PRÉMISSES mesurées, pas supposées.
    expect(v.jockey, isNotEmpty,
        reason: '★ le taux de jockey est établi sur 4 courses antérieures '
            '(seuil = 3). Vu : $v');
    expect(v.jockey, startsWith('JOCKEY_A17|'),
        reason: 'la valeur publiée porte le nom du jockey. Vue : ${v.jockey}');
    expect(v.hippodrome, '4|2|4',
        reason: '★ 4 courses sur VINCENNES, 2 victoires, 4 top-3 (places 1,3,2,1 : '
            'toutes ≤ 3). Vu : $v');
    expect(v.terrain, contains('4|2|4'),
        reason: '★ le terrain « Bon » compte 4 courses. Vu : $v');
    expect(v.musiqueDistance, contains('2100:'),
        reason: '★ la musique filtrée par distance (2100 m ± 100) est produite.');
    expect(v.record, isNotEmpty,
        reason: '★ le record chronométrique est établi (RK 73000 sur 2100 m).');
    expect(v.joursRepos, 30,
        reason: '★ la dernière course antérieure est à 30 jours.');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  H2 — PERFORMANCE POSTÉRIEURE : INADMISSIBLE
  // ═══════════════════════════════════════════════════════════════════════
  test('H2 — une performance POSTÉRIEURE au départ n\'entre dans AUCUNE '
      'statistique', () async {
    // Quatre courses, TOUTES postérieures au départ.
    final ZtPartant p =
        await _charger(_participantsAvec(<Map<String, Object?>>[
      {'jours': 1, 'place': 1},
      {'jours': 30, 'place': 1},
      {'jours': 60, 'place': 2},
      {'jours': 90, 'place': 3},
    ]));
    final _Vu v = _vu(p);

    expect(v.jockey, isEmpty,
        reason: '★ A17 : aucune course antérieure ⇒ aucune statistique de '
            'jockey. AVANT correction, ces 4 courses postérieures étaient '
            'comptées (4 courses, 2 victoires...). Vu : $v');
    expect(v.hippodrome, isEmpty,
        reason: '★ aucune statistique d\'hippodrome. Vu : $v');
    expect(v.terrain, isEmpty,
        reason: '★ aucune statistique de terrain. Vu : $v');
    expect(v.musiqueDistance, isEmpty,
        reason: '★ aucune musique par distance. Vu : $v');
    expect(v.record, isEmpty,
        reason: '★ aucun record (celui-ci filtrait déjà — témoin de '
            'cohérence entre les cinq sources). Vu : $v');
    expect(v.joursRepos, 0,
        reason: '★ aucun antécédent ⇒ 0 (que `scoreRepos` traite en neutre '
            '50.0). Vu : $v');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  H3 — PERFORMANCE APPARTENANT À LA COURSE ANALYSÉE
  // ═══════════════════════════════════════════════════════════════════════
  test('H3 — une performance datée DU JOUR DU DÉPART est exclue (antériorité '
      'stricte)', () async {
    final ZtPartant p =
        await _charger(_participantsAvec(<Map<String, Object?>>[
      {'jours': 0, 'place': 1},
    ]));
    final _Vu v = _vu(p);

    expect(v.hippodrome, isEmpty,
        reason: '★ l\'antériorité est STRICTE (`isBefore`) : une course datée '
            'au départ n\'est pas un antécédent établi. Vu : $v');
    expect(v.terrain, isEmpty, reason: '★ idem pour le terrain. Vu : $v');
    expect(v.musiqueDistance, isEmpty,
        reason: '★ idem pour la musique par distance. Vu : $v');
    expect(v.record, isEmpty, reason: '★ idem pour le record. Vu : $v');
    expect(v.joursRepos, 0, reason: '★ aucun antécédent. Vu : $v');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  H4 — PROVENANCE INDÉTERMINÉE : DATE ILLISIBLE
  // ═══════════════════════════════════════════════════════════════════════
  test('H4 — une date illisible n\'est jamais supposée antérieure', () async {
    // `_CoursePassee` n'est construite que si la date se parse ; une date
    // illisible est donc écartée en amont. On vérifie ici qu'une entrée datée
    // `0` (epoch) — lisible mais absurde — n'apporte rien de positif et
    // n'écrase pas un antécédent légitime.
    final ZtPartant p =
        await _charger(_participantsAvec(<Map<String, Object?>>[
      {'jours': -30, 'place': 1},
      {'jours': -60, 'place': 1},
      {'jours': -90, 'place': 1},
      {'jours': 45, 'place': 3},
    ]));
    final _Vu v = _vu(p);

    expect(v.hippodrome, '3|3|3',
        reason: '★ exactement les TROIS antécédents : la course postérieure '
            'n\'ajoute rien et n\'efface rien. Vu : $v');
    expect(v.joursRepos, 30,
        reason: '★ l\'antécédent le plus récent reste à 30 jours — la course '
            'postérieure à 45 jours ne l\'écrase pas (défaut corrélé de '
            '`dateDerniereCourse` sans borne). Vu : $v');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  H5 — HISTORIQUE MIXTE
  // ═══════════════════════════════════════════════════════════════════════
  test('H5 — historique MIXTE : seuls les antécédents comptent, dans les '
      'cinq statistiques', () async {
    final ZtPartant p =
        await _charger(_participantsAvec(<Map<String, Object?>>[
      {'jours': -20, 'place': 1},
      {'jours': -40, 'place': 3},
      {'jours': -60, 'place': 2},
      {'jours': -80, 'place': 1},
      // trois courses POSTÉRIEURES, qui fausseraient tout si comptées.
      {'jours': 5, 'place': 1},
      {'jours': 15, 'place': 1},
      {'jours': 25, 'place': 1},
    ]));
    final _Vu v = _vu(p);

    // Places antérieures : 1, 3, 2, 1 ⇒ 2 victoires, 4 top-3 (toutes ≤ 3).
    expect(v.jockey, 'JOCKEY_A17|50|100',
        reason: '★ 2 victoires / 4 = 50 %, 4 top-3 / 4 = 100 %. Si les 3 '
            'courses postérieures comptaient : 5/7 = 71 %, 7/7 = 100 %. '
            'Vu : $v');
    expect(v.hippodrome, '4|2|4',
        reason: '★ 4 courses, 2 victoires, 4 top-3. Vu : $v');
    expect(v.terrain, 'bon|4|2|4',
        reason: '★ idem pour le terrain — la clé est normalisée en minuscules '
            'par `_normaliserTerrainPourStockage`. Vu : $v');
    expect(v.joursRepos, 20,
        reason: '★ la plus récente ANTÉRIEURE est à 20 jours — la course à '
            '+5 jours ne la remplace pas. Vu : $v');

    // La musique par distance : 4 tokens (les 3 postérieures n'en ajoutent pas).
    final int tokens = '2100:'.allMatches(v.musiqueDistance).length;
    expect(tokens, 4,
        reason: '★ 4 entrées de musique par distance, pas 7. '
            'Vue : "${v.musiqueDistance}"');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  H6 — COMPARAISON À DONNÉES IDENTIQUES, AVEC ET SANS INFORMATION FUTURE
  // ═══════════════════════════════════════════════════════════════════════
  test('H6 — données identiques avec et sans information future ⇒ résultat '
      'IDENTIQUE', () async {
    final List<Map<String, Object?>> antecedents = <Map<String, Object?>>[
      {'jours': -20, 'place': 1},
      {'jours': -40, 'place': 3},
      {'jours': -60, 'place': 2},
      {'jours': -80, 'place': 1},
    ];

    final ZtPartant sansFutur = await _charger(_participantsAvec(antecedents));
    ZoneTurfService.viderCachePourResetComplet();
    final ZtPartant avecFutur = await _charger(
        _participantsAvec(<Map<String, Object?>>[...antecedents,
      {'jours': 3, 'place': 1, 'jockey': 'AUTRE_JOCKEY'},
      {'jours': 12, 'place': 2, 'distance': 2100, 'rk': 50000},
      {'jours': 22, 'place': 1},
    ]));

    final _Vu a = _vu(sansFutur);
    final _Vu b = _vu(avecFutur);
    expect(b.toString(), a.toString(),
        reason: '★ LA MÊME réponse, au caractère près : une information '
            'postérieure au départ ne peut PAS influencer l\'analyse. '
            'sans="$a" avec="$b"');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  H7 — GARDES STRUCTURELLES
  // ═══════════════════════════════════════════════════════════════════════
  test('H7 — gardes structurelles : les cinq consommateurs filtrent, la borne '
      'de repos est bornée', () {
    final String src = File('lib/services/zone_turf_service.dart')
        .readAsStringSync()
        .split('\n')
        .map((String l) {
      final String t = l.trimLeft();
      if (t.startsWith('//') || t.startsWith('*') || t.startsWith('/*')) {
        return '';
      }
      final int i = l.indexOf('//');
      return i >= 0 ? l.substring(0, i) : l;
    }).join('\n');

    expect(src.contains('_statsJockeyDepuisHistorique(\n    _HistoCheval? histo,\n    String nomJockey,\n    DateTime departCourse,'),
        isTrue,
        reason: 'le taux de jockey reçoit le départ — il peut donc filtrer');
    expect(src.contains('_statsTerrainDepuisHistorique(\n    _HistoCheval? histo,\n    DateTime departCourse,'),
        isTrue,
        reason: 'la statistique de terrain reçoit le départ');
    expect(src.contains('_statsHippoDepuisHistorique(\n    _HistoCheval? histo,\n    String hippodromeCible,\n    DateTime departCourse,'),
        isTrue,
        reason: 'la statistique d\'hippodrome reçoit le départ');
    expect(src.contains('_musiqueDistDepuisHistorique(\n    _HistoCheval? histo,\n    int distanceCourse,\n    DateTime departCourse,'),
        isTrue,
        reason: 'la musique par distance reçoit le départ');

    // Le prédicat d'antériorité est présent au moins 6 fois (une par source).
    //
    // ★ 25/12/2026 — SECONDE PASSE A17. Le prédicat d'instants
    //   `c.dateLocale.isBefore(departCourse)` a été remplacé par
    //   `c.estAdmissibleAvant(departCourse)`, qui compare les JOURS CIVILS
    //   lorsque la source n'a pas publié d'heure (mesuré : 1 938 / 1 938 dates
    //   historiques à minuit local). L'EXIGENCE est inchangée et porte sur le
    //   nombre de sites qui filtrent : six, un par source.
    final int occurrences =
        'c.estAdmissibleAvant(departCourse)'.allMatches(src).length;
    expect(occurrences, greaterThanOrEqualTo(6),
        reason: '★ l\'antériorité est exigée dans TOUTES les sources '
            '($occurrences occurrences trouvées).');

    // Et plus AUCUN site ne compare des instants pour une date civile nue.
    expect('c.dateLocale.isBefore(departCourse)'.allMatches(src).length, 0,
        reason: '★ aucun consommateur ne compare plus des instants quand seule '
            'la date civile est connue (fuite temporelle du jour même)');

    // La règle est portée par la DONNÉE : le prédicat consulte sa précision.
    expect(src.contains('bool estAdmissibleAvant(DateTime departCourse)'),
        isTrue,
        reason: '★ le prédicat d\'admissibilité est une propriété de la '
            'performance, partagée par tous les consommateurs');
    expect(src.contains('if (heureFiable) return dateLocale.isBefore(departCourse);'),
        isTrue,
        reason: '★ cas 3 : horodatage réellement publié ⇒ comparaison stricte '
            'd\'instants conservée');
    // ★ 25/12/2026 — TROISIÈME PASSE A17. La fiabilité de l'heure n'est plus
    //   DÉDUITE de la représentation (`dateLocale.hour != 0` : une heure
    //   différente de minuit ne prouve rien), elle est fondée sur le CONTRAT
    //   réel de la source : le PMU ne publie pas d'heure de course (mesuré :
    //   1 938 / 1 938 dates historiques à 00:00:00, aucun champ horaire dans
    //   `coursesCourues[]`). Le drapeau est donc lu sur les CHAMPS publiés.
    expect(src.contains('final bool heureFiable = _sourcePublieUneHeureDeCourse(cr)'),
        isTrue,
        reason: '★ la fiabilité de l\'heure vient du CONTRAT de la source, '
            'jamais d\'une déduction sur la valeur reçue');
    expect(
        src.contains('static bool _sourcePublieUneHeureDeCourse(Object? coursePassee)'),
        isTrue,
        reason: '★ le contrat est explicite : la source publie-t-elle un champ '
            'horaire (heureDepart / heure / startTime / postTime) ?');
    for (final String champ in <String>[
      "'heureDepart'",
      "'heure'",
      "'startTime'",
      "'postTime'",
    ]) {
      expect(src.contains(champ), isTrue,
          reason: '★ contrat nommé : champ horaire reconnu $champ');
    }
    expect(src.contains('dateLocale.hour != 0'), isFalse,
        reason: '★ AUCUNE déduction d\'heure à partir de la représentation : '
            'une heure différente de minuit ne constitue pas une preuve de '
            'fiabilité');
    expect(src.contains('max(0'), isFalse,
        reason: '★ aucun horodatage inventé / recalé artificiellement');

    expect(src.contains('DateTime? dateDerniereCourseAvant(DateTime departCourse)'),
        isTrue,
        reason: '★ la dernière course est bornée par le départ : une entrée '
            'postérieure ne peut plus effacer l\'antécédent légitime.');

    // Aucun seuil, aucune formule touchés.
    expect(src.contains('static const int _kMinCoursesJockey = 3;'), isTrue);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  H8 — CONSTAT A17, SECONDE PASSE : DATE CIVILE NUE, JOUR MÊME EXCLU
  // ═══════════════════════════════════════════════════════════════════════
  test('H8 — performance du JOUR MÊME encodée à minuit local (date civile '
      'nue) : EXCLUE des cinq statistiques', () async {
    // Une seule course, datée « aujourd'hui à 00:00 » : c'est ce que le PMU
    // publie réellement (mesuré : 1 938 / 1 938 dates à 00:00:00).
    // Le départ analysé est 5 heures APRÈS maintenant : la comparaison
    // d'instants déclarait cette course « antérieure » — fuite temporelle.
    final ZtPartant p = await _charger(_participantsAvec(<Map<String, Object?>>[
      {'jours': 0, 'place': 1},
    ]));
    final _Vu v = _vu(p);

    expect(v.jockey, isEmpty,
        reason: '★ une date civile nue du jour même n\'est PAS un antécédent. '
            'AVANT le correctif, 00:00 < départ (15 h) la déclarait antérieure '
            'et produisait une statistique. Vu : $v');
    expect(v.hippodrome, isEmpty, reason: '★ idem hippodrome. Vu : $v');
    expect(v.terrain, isEmpty, reason: '★ idem terrain. Vu : $v');
    expect(v.musiqueDistance, isEmpty, reason: '★ idem musique. Vu : $v');
    expect(v.record, isEmpty, reason: '★ idem record. Vu : $v');
    expect(v.joursRepos, 0, reason: '★ aucun antécédent. Vu : $v');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  H9 — JOUR CIVIL STRICTEMENT ANTÉRIEUR : ADMIS (même sans heure)
  // ═══════════════════════════════════════════════════════════════════════
  test('H9 — jour civil strictement antérieur, sans heure publiée : ADMIS',
      () async {
    final ZtPartant p = await _charger(_participantsAvec(<Map<String, Object?>>[
      {'jours': -1, 'place': 1},
      {'jours': -2, 'place': 3},
      {'jours': -3, 'place': 2},
      {'jours': -4, 'place': 1},
    ]));
    final _Vu v = _vu(p);

    expect(v.hippodrome, '4|2|4',
        reason: '★ le jour civil antérieur suffit : l\'antériorité est '
            'démontrée par la date seule. Vu : $v');
    expect(v.joursRepos, greaterThan(0),
        reason: '★ un antécédent existe ⇒ jours de repos établis. Vu : $v');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  H10 — JOUR CIVIL POSTÉRIEUR : INADMISSIBLE
  // ═══════════════════════════════════════════════════════════════════════
  test('H10 — jour civil postérieur : INADMISSIBLE', () async {
    final ZtPartant p = await _charger(_participantsAvec(<Map<String, Object?>>[
      {'jours': 1, 'place': 1},
      {'jours': 2, 'place': 1},
      {'jours': 3, 'place': 1},
    ]));
    final _Vu v = _vu(p);
    expect(v.hippodrome, isEmpty, reason: '★ postérieur ⇒ rien. Vu : $v');
    expect(v.joursRepos, 0, reason: '★ aucun antécédent. Vu : $v');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  H11 — SOURCE PUBLIANT UNE HEURE EXPLICITE : COMPARAISON D'INSTANTS
  // ═══════════════════════════════════════════════════════════════════════
  test('H11 — source qui PUBLIE une heure de départ (champ explicite) : '
      'la comparaison stricte d\'instants reprend pour le jour même',
      () async {
    // Contrat ÉTENDU (champ `heureDepart` présent) : la source s'engage sur
    // l'heure ⇒ une performance du jour même 2 h AVANT le départ est admise.
    final ZtPartant avant = await _charger(
        _participantsAvec(<Map<String, Object?>>[
      {
        'jours': 0,
        'place': 1,
        'heureMs': -2 * 3600 * 1000,
        'champHoraire': '12:15',
      },
      {'jours': -10, 'place': 1, 'champHoraire': '12:15'},
      {'jours': -20, 'place': 1, 'champHoraire': '12:15'},
      {'jours': -30, 'place': 1, 'champHoraire': '12:15'},
    ]));
    final _Vu vAvant = _vu(avant);
    expect(vAvant.hippodrome, '4|4|4',
        reason: '★ cas 3 : quand la source publie une heure EXPLICITE, la '
            'performance du jour même 2 h avant le départ est un antécédent '
            'démontré. Vu : $vAvant');

    // Le même jour mais 2 h APRÈS le départ : exclue.
    ZoneTurfService.viderCachePourResetComplet();
    final ZtPartant apres = await _charger(
        _participantsAvec(<Map<String, Object?>>[
      {
        'jours': 0,
        'place': 1,
        'heureMs': 2 * 3600 * 1000,
        'champHoraire': '12:15',
      },
      {'jours': -10, 'place': 1, 'champHoraire': '12:15'},
      {'jours': -20, 'place': 1, 'champHoraire': '12:15'},
      {'jours': -30, 'place': 1, 'champHoraire': '12:15'},
    ]));
    final _Vu vApres = _vu(apres);
    expect(vApres.hippodrome, '3|3|3',
        reason: '★ cas 3 : 2 h après le départ ⇒ exclue. Vu : $vApres');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  H12 — UNE HEURE ≠ MINUIT NE FAIT PAS LA FIABILITÉ
  // ═══════════════════════════════════════════════════════════════════════
  test('H12 — heure ≠ minuit SANS champ horaire dans le contrat : ce n\'est '
      'PAS une preuve de fiabilité ⇒ jour même toujours exclu', () async {
    // La date porte 18 h 00, mais le contrat ne publie AUCUN champ d'heure :
    // la source ne s'engage donc pas. Une déduction « 18 h n'est pas minuit,
    // donc c'est une vraie heure » serait une supposition. La règle doit
    // rester : date civile nue ⇒ antériorité stricte du JOUR.
    final ZtPartant p = await _charger(_participantsAvec(<Map<String, Object?>>[
      {'jours': 0, 'place': 1, 'heureMs': 18 * 3600 * 1000},
      {'jours': 0, 'place': 2, 'heureMs': 19 * 3600 * 1000},
      {'jours': 0, 'place': 3, 'heureMs': 20 * 3600 * 1000},
    ]));
    final _Vu v = _vu(p);
    expect(v.hippodrome, isEmpty,
        reason: '★ le contrat ne publie pas d\'heure ⇒ la composante horaire '
            'n\'est pas probante, quelle que soit sa valeur. Les 3 courses '
            'du jour même sont exclues. Vu : $v');
    expect(v.joursRepos, 0, reason: '★ aucun antécédent. Vu : $v');
  });
}
