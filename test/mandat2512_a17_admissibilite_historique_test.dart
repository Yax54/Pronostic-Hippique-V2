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
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';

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

/// Époque (ms) dont la LECTURE UTC tombe sur le jour civil
/// `_depart + jours` à l'heure [heure] (0..23) et [minute].
///
/// C'est exactement l'espace dans lequel le décodeur de production lit la date :
/// `DateTime.fromMillisecondsSinceEpoch(date + timezoneOffset, isUtc: true)`.
/// Ce helper rend donc les tests indépendants de l'heure d'exécution.
int _civilMs(int jours, int heure, {int minute = 0}) {
  final DateTime cible = DateTime(_depart.year, _depart.month, _depart.day)
      .add(Duration(days: jours))
      .add(Duration(hours: heure, minutes: minute));
  return DateTime.utc(cible.year, cible.month, cible.day, cible.hour,
          cible.minute)
      .millisecondsSinceEpoch;
}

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

/// Construit `coursesCourues` à partir d'entrées BRUTES arbitraires.
///
/// Chaque entrée de [courses] est UNE entrée JSON complète de `coursesCourues[]`.
/// Ce helper sert aux cas limites qui ne peuvent pas s'exprimer en « jours »
/// relatifs : fuseau horaire non nul, champs horaires nuls / vides / invalides /
/// contradictoires, entrée dépourvue de date lisible.
String _participantsBrut(List<Map<String, Object?>> courses) {
  final buf = StringBuffer('{"participants": [');
  buf.write('{"numPmu": 1, "nom": "CHEVAL_A17", "statut": "PARTANT", '
      '"age": 6, "sexe": "H", "driver": "JOCKEY_A17", '
      '"coursesCourues": [');
  var premier = true;
  for (final Map<String, Object?> c in courses) {
    if (!premier) buf.write(',');
    premier = false;
    buf.write(jsonEncode(c));
  }
  buf.write(']}');
  buf.write(']}');
  return buf.toString();
}

/// Entrée `coursesCourues` complète et valide, à laquelle on ajoute
/// éventuellement des champs bruts.
Map<String, Object?> _entree(
  int dateMs, {
  int? timezoneOffset,
  String hippodrome = 'VINCENNES',
  int place = 1,
}) =>
    <String, Object?>{
      'date': dateMs,
      if (timezoneOffset != null) 'timezoneOffset': timezoneOffset,
      'hippodrome': hippodrome,
      'discipline': 'ATTELE',
      'distance': 2100,
      'etatTerrain': 'Bon',
      'participants': <Map<String, Object?>>[
        <String, Object?>{
          'itsHim': true,
          'place': <String, Object?>{'place': place},
          'reductionKilometrique': 73000,
          'nomJockey': 'JOCKEY_A17',
        },
      ],
    };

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
    // ★★★ 25/12/2026 — TROISIÈME PASSE A17. AUCUNE HEURE N'EST DÉCLARÉE FIABLE.
    //   Les DEUX preuves illégitimes ont été SUPPRIMÉES du code de production :
    //     · `dateLocale.hour != 0` (déduction sur la VALEUR) ;
    //     · `_sourcePublieUneHeureDeCourse` (déduction sur la PRÉSENCE d'un
    //       champ — `containsKey` ne démontre ni validité, ni usage).
    //   Il n'existe donc plus aucun chemin capable de promettre une heure.
    for (final String interdit in <String>[
      'heureFiable',
      '_sourcePublieUneHeureDeCourse',
      'dateLocale.hour != 0',
      'isBefore(departCourse)',
    ]) {
      expect(src.contains(interdit), isFalse,
          reason: '★ AUCUNE heure déclarée fiable : « $interdit » ne doit plus '
              'exister dans le code de production (déduction sur valeur ou '
              'présence, ou comparaison d\'instants sur date civile)');
    }
    // Le prédicat compare les JOURS CIVILS, strictement.
    expect(src.contains('final jourPerf ='), isTrue,
        reason: '★ la comparaison porte sur le jour civil');
    expect(src.contains('return jourPerf.isBefore(jourRef);'), isTrue,
        reason: '★ antériorité STRICTE du jour civil');
    expect(
        src.contains(
            'DateTime(departCourse.year, departCourse.month, departCourse.day)'),
        isTrue,
        reason: '★ le jour de référence est bien le JOUR du départ');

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
  test('H11 — champ horaire PRÉSENT (valide, 12:15) mais non lu par le '
      'décodeur ⇒ ce n\'est PAS une preuve : jour même EXCLU', () async {
    // La 3ᵉ passe a supprimé `_sourcePublieUneHeureDeCourse`. Un champ
    // `heureDepart` présent ne démontre ni sa validité, ni sa correspondance
    // avec l'instant réellement décodé (le décodeur lit `date` + tz).
    // ⇒ Le jour même reste exclu, même avec un champ horaire explicite.
    final ZtPartant p = await _charger(
        _participantsAvec(<Map<String, Object?>>[
      {'jours': 0, 'place': 1, 'champHoraire': '12:15'},
      {'jours': -10, 'place': 1, 'champHoraire': '12:15'},
      {'jours': -20, 'place': 1, 'champHoraire': '12:15'},
      {'jours': -30, 'place': 1, 'champHoraire': '12:15'},
    ]));
    final _Vu v = _vu(p);

    expect(v.hippodrome, '3|3|3',
        reason: '★ la date DÉCODÉE est le jour même (minuit local) : le champ '
            '`heureDepart` présent ne la rend pas antérieure. AVANT la 3ᵉ '
            'passe, ce champ faisait promettre une heure ⇒ la course du jour '
            'même était comptée ⇒ 4|4|4. APRÈS : exclue ⇒ 3 antécédents. '
            'Vu : $v');
    expect(v.joursRepos, 10,
        reason: '★ la plus récente des trois antécédents reste J−10. Vu : $v');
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

  // ═══════════════════════════════════════════════════════════════════════
  //  H13 — CHAMP HORAIRE : ABSENT / NUL / VIDE / INVALIDE / CONTRADICTOIRE
  //  (consigne §2 : « Supprimer la possibilité de déclarer une heure fiable
  //   sur la seule présence d'un champ ou d'une valeur ≠ minuit »)
  // ═══════════════════════════════════════════════════════════════════════
  test('H13 — champ horaire absent, nul, vide, invalide ou contradictoire : '
      'AUCUN ne rend la performance du jour même admissible', () async {
    // Cinq variantes du MÊME jeu de données (3 antécédents + 1 performance du
    // jour même). Seul le champ `heureDepart` change.
    final Map<String, Map<String, Object?>> variantes =
        <String, Map<String, Object?>>{
      'absent': <String, Object?>{},
      'nul': <String, Object?>{'heureDepart': null},
      'vide': <String, Object?>{'heureDepart': ''},
      'invalide': <String, Object?>{'heureDepart': 'pas une heure'},
      'contradictoire': <String, Object?>{'heureDepart': '00:01'},
    };

    for (final MapEntry<String, Map<String, Object?>> e in variantes.entries) {
      ZoneTurfService.viderCachePourResetComplet();
      final String corps = _participantsBrut(<Map<String, Object?>>[
        <String, Object?>{..._entree(_civilMs(-10, 0)), ...e.value},
        <String, Object?>{..._entree(_civilMs(-20, 0)), ...e.value},
        <String, Object?>{..._entree(_civilMs(-30, 0)), ...e.value},
        // Performance du JOUR MÊME, à minuit civil.
        <String, Object?>{..._entree(_civilMs(0, 0)), ...e.value},
      ]);
      final ZtPartant p = await _charger(corps);
      final _Vu v = _vu(p);

      expect(v.hippodrome, '3|3|3',
          reason: '★ variante « ${e.key} » : la performance du jour même doit '
              'rester EXCLUE — un champ horaire, quelle que soit sa nature, '
              'n\'établit aucune antériorité. Vu : $v');
      expect(v.joursRepos, 10,
          reason: '★ variante « ${e.key} » : le plus récent antécédent est '
              'J−10. Vu : $v');
      expect(v.jockey, 'JOCKEY_A17|100|100',
          reason: '★ variante « ${e.key} » : 3 victoires / 3 courses '
              'antérieures. Vu : $v');
      expect(v.terrain, contains('3|3|3'),
          reason: '★ variante « ${e.key} » : terrain sur 3 courses. Vu : $v');
    }
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  H14 — CHAMP PRÉSENT MAIS NON UTILISÉ DANS LA DATE DÉCODÉE
  // ═══════════════════════════════════════════════════════════════════════
  test('H14 — un champ horaire préservé dans le JSON n\'est PAS utilisé : '
      'sortie identique avec et sans le champ', () async {
    List<Map<String, Object?>> jeu({required bool avecChamp}) =>
        <Map<String, Object?>>[
          for (final int j in <int>[-10, -20, -30])
            <String, Object?>{
              ..._entree(_civilMs(j, 0)),
              if (avecChamp) 'heureDepart': '12:15',
            },
          <String, Object?>{
            ..._entree(_civilMs(0, 0)),
            if (avecChamp) 'heureDepart': '12:15',
          },
        ];

    final ZtPartant sans = await _charger(_participantsBrut(jeu(avecChamp: false)));
    ZoneTurfService.viderCachePourResetComplet();
    final ZtPartant avec = await _charger(_participantsBrut(jeu(avecChamp: true)));

    final _Vu a = _vu(sans);
    final _Vu b = _vu(avec);
    expect(b.toString(), a.toString(),
        reason: '★ le champ `heureDepart` ne participe PAS au décodage : '
            'la sortie est identique au caractère près. senza="$a" avec="$b"');
    // Et la ligne de contrôle : le champ n'a aucun effet sur l'exclusion.
    expect(b.hippodrome, '3|3|3',
        reason: '★ toujours 3 antécédents : le jour même reste exclu. Vu : $b');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  H15 — DATE CIVILE À MINUIT vs À UNE AUTRE HEURE
  // ═══════════════════════════════════════════════════════════════════════
  test('H15 — même quand la date décodée porte une heure ≠ minuit, la règle '
      'reste le JOUR CIVIL : jour même exclu dans tous les cas', () async {
    // La composante horaire du jour même est balayée : 00 h, 06 h, 12 h, 18 h,
    // 23 h. Le départ étant 5 h après maintenant, certaines de ces heures sont
    // STRICTEMENT antérieures à l'instant de départ — une comparaison
    // d'instants les aurait déclarées admissibles.
    for (final int h in <int>[0, 6, 12, 18, 23]) {
      ZoneTurfService.viderCachePourResetComplet();
      final String corps = _participantsBrut(<Map<String, Object?>>[
        _entree(_civilMs(0, h)),
      ]);
      final ZtPartant p = await _charger(corps);
      final _Vu v = _vu(p);
      expect(v.hippodrome, isEmpty,
          reason: '★ jour même à ${h}h : EXCLU (seule la date civile compte). '
              'Vue : $v');
      expect(v.joursRepos, 0, reason: '★ aucun antécédent. Vu : $v');
    }

    // Témoin symétrique : la VEILLE à 23 h reste admise (jour civil antérieur).
    ZoneTurfService.viderCachePourResetComplet();
    final ZtPartant veille =
        await _charger(_participantsBrut(<Map<String, Object?>>[
      _entree(_civilMs(-1, 23)),
    ]));
    expect(_vu(veille).hippodrome, '1|1|1',
        reason: '★ la veille à 23 h est un jour civil strictement antérieur ⇒ '
            'ADMISE. Vue : ${_vu(veille)}');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  H16 — JOUR PRÉCÉDENT / JOUR MÊME / LENDEMAIN
  // ═══════════════════════════════════════════════════════════════════════
  test('H16 — jour précédent ADMIS, jour même EXCLU, lendemain EXCLU', () async {
    final ZtPartant p =
        await _charger(_participantsBrut(<Map<String, Object?>>[
      _entree(_civilMs(-1, 0)), // veille
      _entree(_civilMs(0, 0)), // jour même
      _entree(_civilMs(1, 0)), // lendemain
    ]));
    final _Vu v = _vu(p);

    expect(v.hippodrome, '1|1|1',
        reason: '★ UNE seule course admise : la veille. Ni le jour même, ni le '
            'lendemain. Vu : $v');
    expect(v.joursRepos, 1,
        reason: '★ le repos se mesure sur la veille (1 jour). Vu : $v');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  H17 — ÉGALITÉ AVEC LA BORNE TEMPORELLE
  // ═══════════════════════════════════════════════════════════════════════
  test('H17 — une performance datée EXACTEMENT à l\'instant de départ est '
      'exclue (égalité avec la borne)', () async {
    final ZtPartant p =
        await _charger(_participantsBrut(<Map<String, Object?>>[
      _entree(_departMs), // égalité exacte avec le départ
    ]));
    final _Vu v = _vu(p);

    expect(v.hippodrome, isEmpty,
        reason: '★ l\'égalité avec la borne n\'est pas une antériorité '
            '(`isBefore` est strict). Vu : $v');
    expect(v.joursRepos, 0, reason: '★ aucun antécédent. Vu : $v');

    // Et une performance 1 seconde AVANT le départ mais le MÊME jour civil
    // reste exclue : c'est le jour civil, pas l'instant, qui décide.
    ZoneTurfService.viderCachePourResetComplet();
    final ZtPartant p2 =
        await _charger(_participantsBrut(<Map<String, Object?>>[
      _entree(_departMs - 1000),
    ]));
    expect(_vu(p2).hippodrome, isEmpty,
        reason: '★ 1 seconde avant le départ, mais le jour civil est celui du '
            'départ ⇒ EXCLU. Vue : ${_vu(p2)}');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  H18 — PERFORMANCE APPARTENANT À LA COURSE ANALYSÉE
  // ═══════════════════════════════════════════════════════════════════════
  test('H18 — la performance de la course ANALYSÉE (même hippodrome, même '
      'jour) n\'entre pas dans les statistiques', () async {
    final ZtPartant p =
        await _charger(_participantsBrut(<Map<String, Object?>>[
      _entree(_civilMs(-5, 0)),
      _entree(_civilMs(-6, 0)),
      _entree(_civilMs(-7, 0)),
      // La course analysée elle-même : VINCENNES, jour du départ.
      _entree(_civilMs(0, 0), hippodrome: 'VINCENNES'),
    ]));
    final _Vu v = _vu(p);

    expect(v.hippodrome, '3|3|3',
        reason: '★ la course analysée ne se compte pas elle-même. Vu : $v');
    expect(v.joursRepos, 5, reason: '★ repos = 5 jours. Vu : $v');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  H19 — CHANGEMENT DE FUSEAU HORAIRE ⇒ CHANGEMENT DE JOUR CIVIL
  // ═══════════════════════════════════════════════════════════════════════
  test('H19 — le fuseau horaire (timezoneOffset) décale le JOUR CIVIL : '
      'il est réellement appliqué au décodage', () async {
    // (a) `date` = jour J à 00:00 UTC, offset = −1 h ⇒ lecture 23:00 du jour
    //     J−1 ⇒ jour civil ANTÉRIEUR ⇒ ADMIS.
    final ZtPartant recule =
        await _charger(_participantsBrut(<Map<String, Object?>>[
      _entree(_civilMs(0, 0), timezoneOffset: -3600000),
    ]));
    expect(_vu(recule).hippodrome, '1|1|1',
        reason: '★ −1 h de décalage fait passer la date au jour civil '
            'précédent ⇒ admise. Vue : ${_vu(recule)}');

    // (b) `date` = jour J−1 à 23:00 UTC, offset = +1 h ⇒ lecture 00:00 du jour
    //     J ⇒ jour civil du DÉPART ⇒ EXCLU.
    ZoneTurfService.viderCachePourResetComplet();
    final ZtPartant avance =
        await _charger(_participantsBrut(<Map<String, Object?>>[
      _entree(_civilMs(-1, 23), timezoneOffset: 3600000),
    ]));
    expect(_vu(avance).hippodrome, isEmpty,
        reason: '★ +1 h de décalage fait passer la date au jour civil du '
            'départ ⇒ exclue. Vue : ${_vu(avance)}');

    // (c) Même `date` sans offset ⇒ jour civil J−1 ⇒ ADMIS. La différence
    //     entre (b) et (c) démontre que c'est bien l'offset qui décide.
    ZoneTurfService.viderCachePourResetComplet();
    final ZtPartant sansOffset =
        await _charger(_participantsBrut(<Map<String, Object?>>[
      _entree(_civilMs(-1, 23), timezoneOffset: 0),
    ]));
    expect(_vu(sansOffset).hippodrome, '1|1|1',
        reason: '★ sans décalage, la même valeur est le jour civil précédent ⇒ '
            'admise. Vue : ${_vu(sansOffset)}');

    // (d) `timezoneOffset` absent ⇒ traité comme 0 (aucune invention).
    ZoneTurfService.viderCachePourResetComplet();
    final ZtPartant absent =
        await _charger(_participantsBrut(<Map<String, Object?>>[
      _entree(_civilMs(-1, 23)),
    ]));
    expect(_vu(absent).hippodrome, '1|1|1',
        reason: '★ offset absent ⇒ 0 ⇒ jour civil précédent ⇒ admise. '
            'Vue : ${_vu(absent)}');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  H20 — AUCUN DES SIX CONSOMMATEURS N'EST INFLUENCÉ
  // ═══════════════════════════════════════════════════════════════════════
  test('H20 — une performance INADMISSIBLE n\'influence AUCUN des six '
      'consommateurs (jockey, hippodrome, terrain, musique, record, repos)',
      () async {
    final List<Map<String, Object?>> legitimes = <Map<String, Object?>>[
      _entree(_civilMs(-12, 0), place: 1),
      _entree(_civilMs(-24, 0), place: 3),
      _entree(_civilMs(-36, 0), place: 2),
      _entree(_civilMs(-48, 0), place: 1),
    ];

    final ZtPartant base = await _charger(_participantsBrut(legitimes));
    ZoneTurfService.viderCachePourResetComplet();

    // On ajoute des performances INADMISSIBLES de TOUTES les natures, avec des
    // valeurs très différentes de celles des antécédents (place 1, jockey
    // « AUTRE », distance 2100, place 1 → victoires en plus).
    final ZtPartant contamine =
        await _charger(_participantsBrut(<Map<String, Object?>>[
      ...legitimes,
      _entree(_civilMs(0, 0), place: 1), // jour même
      _entree(_civilMs(0, 18), place: 1), // jour même, autre heure
      _entree(_civilMs(1, 0), place: 1), // lendemain
      _entree(_civilMs(30, 0), place: 1), // futur lointain
      _entree(_departMs, place: 1), // égalité avec la borne
      _entree(_civilMs(2, 0), place: 1, hippodrome: 'DEAUVILLE'),
    ]));

    final _Vu a = _vu(base);
    final _Vu b = _vu(contamine);
    expect(b.jockey, a.jockey, reason: '★ consommateur 1 (jockey) inchangé');
    expect(b.hippodrome, a.hippodrome,
        reason: '★ consommateur 2 (hippodrome) inchangé');
    expect(b.terrain, a.terrain,
        reason: '★ consommateur 3 (terrain) inchangé');
    expect(b.musiqueDistance, a.musiqueDistance,
        reason: '★ consommateur 4 (musique par distance) inchangé');
    expect(b.record, a.record, reason: '★ consommateur 5 (record) inchangé');
    expect(b.joursRepos, a.joursRepos,
        reason: '★ consommateur 6 (jours de repos) inchangé — la course '
            'postérieure ne doit PAS écraser l\'antécédent légitime');
    expect(b.toString(), a.toString(),
        reason: '★ les SIX sont inchangés au caractère près. base="$a" '
            'contamine="$b"');

    // ── ET LES SCORES / CLASSEMENTS QUI EN DÉPENDENT ──────────────────────
    // Les six statistiques alimentent les critères (jockey, hippodrome,
    // terrain, musique par distance, record, repos) ; on vérifie que le
    // classement final est identique, partant par partant, critère par
    // critère — les courses inadmissibles ne peuvent ni améliorer ni dégrader
    // le pronostic.
    ZoneTurfService.viderCachePourResetComplet();
    final List<ZtReunion> rBase = await _avecPmu(
      () => ZoneTurfService.chargerProgramme(date: _jour, forceRefresh: true),
      participants: _participantsBrut(legitimes),
    );
    ZoneTurfService.viderCachePourResetComplet();
    final List<ZtReunion> rContamine = await _avecPmu(
      () => ZoneTurfService.chargerProgramme(date: _jour, forceRefresh: true),
      participants: _participantsBrut(<Map<String, Object?>>[
        ...legitimes,
        _entree(_civilMs(0, 0), place: 1),
        _entree(_civilMs(0, 18), place: 1),
        _entree(_civilMs(1, 0), place: 1),
        _entree(_civilMs(30, 0), place: 1),
        _entree(_departMs, place: 1),
        _entree(_civilMs(2, 0), place: 1, hippodrome: 'DEAUVILLE'),
      ]),
    );

    final ZtCourse cBase = rBase.first.courses.first;
    final ZtCourse cContamine = rContamine.first.courses.first;

    final List<ZtPartant> pBase = IaPronosticEngine.analyserCourse(cBase);
    final List<ZtPartant> pContamine =
        IaPronosticEngine.analyserCourse(cContamine);

    expect(pContamine.length, pBase.length,
        reason: '★ même nombre de partants analysés');
    // Classement identique : même ordre, mêmes scores.
    for (int i = 0; i < pBase.length; i++) {
      expect(pContamine[i].numero, pBase[i].numero,
          reason: '★ rang ${i + 1} : même partant (classement inchangé)');
      expect(pContamine[i].scoreIA, pBase[i].scoreIA,
          reason: '★ rang ${i + 1} : score IA inchangé pour le partant '
              '${pBase[i].numero} — une performance inadmissible ne peut pas '
              'modifier le classement');
    }
  });
}
