// ═══════════════════════════════════════════════════════════════════════════
//  MANDAT UNIQUE DE CORRECTION RÉSIDUELLE ET DE CLÔTURE — 24/12/2026
//  CONSTAT A15 — CONTEXTE PARTAGÉ ENTRE ACQUISITIONS ZONE TURF
//
//  CONSTAT INITIAL : « des variables statiques partagées relatives à la
//  distance et à l'hippodrome peuvent créer un risque de contamination entre
//  traitements concurrents de courses différentes ».
//
//  CORRECTION DE RÉFÉRENCE : commit `642d3ed`
//    · `_hippodromeCourant` et `_distanceCourante` (statiques) SUPPRIMÉS ;
//    · `_chargerPartants` reçoit deux paramètres REQUIS `hippodromeCourse`
//      et `distanceCourse` ;
//    · les deux sites d'appel transmettent le contexte de LEUR course.
//
//  CE QUE CE FICHIER PROUVE, SUR LES VÉRITABLES CHEMINS DE PRODUCTION :
//    T1  chargements successifs (deux courses, deux contextes) ;
//    T2  chargements CONCURRENTS avec entrelacement DÉTERMINISTE (Completer,
//        aucun délai aléatoire) ;
//    T3  inversion de l'ordre de terminaison ;
//    T4  ouverture tardive d'une fiche course (`chargerPartantsCourse`) ;
//    T5  ouverture directe sans chargement préalable ;
//    T6  les trois calculs qui consommaient le contexte (critère hippodrome,
//        musique filtrée par distance, record chronométrique) donnent le MÊME
//        résultat en isolation et en concurrence ;
//    T7  protection structurelle (les statiques n'existent plus).
//
//  ⚠️ AUCUNE FORMULE, AUCUN BARÈME, AUCUN SEUIL, AUCUN POIDS N'EST TOUCHÉ.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';

// ── Dates : deux journées DISTINCTES, pour éviter la mutualisation par date ─
// `chargerProgramme` mutualise sur `dateStr` : deux appels de MÊME date
// partageraient une seule opération (comportement voulu). Deux dates
// différentes produisent donc réellement deux chargements parallèles — c'est
// le cas de production « l'utilisateur change de journée pendant un
// chargement ».
final DateTime _jourA = DateTime(2026, 12, 20);
final DateTime _jourB = DateTime(2026, 12, 21);

String _dateStr(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

/// Un programme : UNE réunion, UNE course, des partants servis à part.
String _programme({
  required String lieu,
  required int numOfficiel,
  required int distance,
  required int numOrdre,
  required String discipline,
}) {
  final depart = DateTime.now().add(const Duration(hours: 5)).millisecondsSinceEpoch;
  return jsonEncode({
    'programme': {
      'reunions': [
        {
          'numOfficiel': numOfficiel,
          'hippodrome': {'libelleLong': '$lieu (FRANCE)', 'libelleCourt': lieu},
          'courses': [
            {
              'numOrdre': numOrdre,
              'libelle': 'PRIX A15 $lieu',
              'discipline': discipline,
              'distance': distance,
              'montantPrix': 30000,
              'paris': <Map<String, dynamic>>[],
              'nombreDeclaresPartants': 8,
              'heureDepart': depart,
            },
          ],
        },
      ],
    },
  });
}

/// Participants : un cheval dont l'historique est EXPLOITABLE.
///
/// L'historique porte UNIQUEMENT des courses à **VINCENNES sur 2100 m**.
/// Conséquence — c'est elle qui discrimine le contexte :
///   · course de VINCENNES 2100 m  ⇒ critère hippodrome, musique par
///     distance et record RENSEIGNÉS ;
///   · course de DEAUVILLE 1300 m  ⇒ les trois doivent rester VIDES.
/// Un contexte volé rend donc une valeur NON VIDE là où elle doit être vide
/// (ou l'inverse) : la contamination est visible dans la donnée publiée.
/// Participants du chemin `/participants` : pas de `coursesCourues` ici (c'est
/// `/performances-detaillees` qui les porte). Un seul partant suffit.
const String _participantsSansHistorique = '{"participants": ['
    '{"numPmu": 1, "nom": "CHEVAL_A15", "statut": "PARTANT", "age": 6,'
    ' "sexe": "H"}'
    ']}';

const String _participants = '{"participants": ['
    '{"numPmu": 1, "nom": "CHEVAL_A15", "statut": "PARTANT", "age": 6,'
    ' "sexe": "H",'
    ' "coursesCourues": ['
    '  {"date": 1735689600000, "timezoneOffset": 0,'
    '   "hippodrome": "VINCENNES", "discipline": "ATTELE",'
    '   "distance": 2100, "etatTerrain": "Bon",'
    '   "participants": ['
    '     {"itsHim": true, "place": {"place": 1},'
    '      "reductionKilometrique": 73000, "nomJockey": "JOCKEY_A15"}'
    '   ]}'
    ' ]}'
    ']}';


/// Exécute [action] avec un réseau PMU simulé.
///
/// [porte] : si fournie, l'appel à `performances-detaillees` de la journée
/// [jourPorte] s'y suspend jusqu'à complétion. C'est la synchronisation
/// DÉTERMINISTE de l'entrelacement — aucun `Future.delayed` de hasard.
Future<T> _avecPmu<T>(
  Future<T> Function() action, {
  Map<String, String>? programmes,
  Completer<void>? porte,
  String? jourPorte,
  Completer<void>? entree,
  List<String>? journal,
}) {
  final client = MockClient((request) async {
    final p = request.url.path;
    journal?.add(p);

    if (p.contains('performances-detaillees')) {
      if (porte != null && jourPorte != null && p.contains(jourPorte)) {
        if (entree != null && !entree.isCompleted) entree.complete();
        await porte.future;
      }
      // ⚠️ C'est CET endpoint qui porte `coursesCourues` : c'est lui qui
      // alimente `_HistoCheval`, donc les trois calculs de contexte.
      return http.Response(_participants, 200,
          headers: {'content-type': 'application/json'});
    }
    if (p.contains('participants')) {
      return http.Response(_participantsSansHistorique, 200,
          headers: {'content-type': 'application/json'});
    }
    // Programme : on choisit la fixture d'après la date présente dans l'URL.
    if (programmes != null) {
      for (final e in programmes.entries) {
        if (p.contains(e.key)) {
          return http.Response(e.value, 200,
              headers: {'content-type': 'application/json'});
        }
      }
    }
    return http.Response(_programme(
      lieu: 'VINCENNES',
      numOfficiel: 1,
      distance: 2100,
      numOrdre: 1,
      discipline: 'ATTELE',
    ), 200, headers: {'content-type': 'application/json'});
  });
  return http.runWithClient(action, () => client);
}

/// Les trois champs qui consommaient le contexte de course.
class _Contexte {
  final String hippodrome;
  final String musiqueDistance;
  final String record;
  const _Contexte(this.hippodrome, this.musiqueDistance, this.record);

  @override
  String toString() =>
      'hippodrome="$hippodrome" musiqueDist="$musiqueDistance" record="$record"';
}

_Contexte _contexteDe(ZtCourse c) {
  final ZtPartant p = c.partants.first;
  return _Contexte(p.statsHippodromeCsv, p.musiqueDistanceSpecifique, p.record);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    SharedPreferences.resetStatic();
    ZoneTurfService.viderCachePourResetComplet();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T1 — CHARGEMENTS SUCCESSIFS
  // ═══════════════════════════════════════════════════════════════════════
  test('A15-T1 deux chargements successifs conservent chacun leur contexte',
      () async {
    final String progA = _programme(
        lieu: 'VINCENNES', numOfficiel: 1, distance: 2100, numOrdre: 1, discipline: 'ATTELE');
    final String progB = _programme(
        lieu: 'DEAUVILLE', numOfficiel: 2, distance: 1300, numOrdre: 1, discipline: 'PLAT');

    final List<ZtReunion> a = await _avecPmu(
      () => ZoneTurfService.chargerProgramme(date: _jourA, forceRefresh: true),
      programmes: {_dateStr(_jourA): progA},
    );
    final List<ZtReunion> b = await _avecPmu(
      () => ZoneTurfService.chargerProgramme(date: _jourB, forceRefresh: true),
      programmes: {_dateStr(_jourB): progB},
    );

    expect(a, isNotEmpty);
    expect(b, isNotEmpty);

    final _Contexte ca = _contexteDe(a.first.courses.first);
    final _Contexte cb = _contexteDe(b.first.courses.first);

    // VINCENNES 2100 : l'historique (VINCENNES 2100) correspond ⇒ renseigné.
    expect(ca.hippodrome, isNotEmpty,
        reason: 'La course de VINCENNES doit retrouver son hippodrome.');
    expect(ca.musiqueDistance, contains('2100'),
        reason: 'La musique filtrée par distance doit contenir 2100.');
    expect(ca.record, isNotEmpty,
        reason: 'Le record doit être calculé sur une distance identique (2100).');

    // DEAUVILLE 1300 : rien ne correspond ⇒ les trois restent VIDES.
    expect(cb.hippodrome, isEmpty,
        reason: 'DEAUVILLE n\'est pas dans l\'historique : aucune stat inventée.');
    expect(cb.musiqueDistance, isEmpty,
        reason: '1300 m est hors de ±100 m de 2100 m : aucune entrée.');
    expect(cb.record, isEmpty,
        reason: 'Aucune course passée sur 1300 m : aucun record.');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T2 — CHARGEMENTS CONCURRENTS, ENTRELACEMENT DÉTERMINISTE
  // ═══════════════════════════════════════════════════════════════════════
  test('A15-T2 chargements concurrents : aucun contexte n\'en vole un autre',
      () async {
    final String progA = _programme(
        lieu: 'VINCENNES', numOfficiel: 1, distance: 2100, numOrdre: 1, discipline: 'ATTELE');
    final String progB = _programme(
        lieu: 'DEAUVILLE', numOfficiel: 2, distance: 1300, numOrdre: 1, discipline: 'PLAT');

    final Completer<void> porteA = Completer<void>();
    final Completer<void> entreeA = Completer<void>();

    // A est engagée et se suspend DANS l'acquisition des performances
    // détaillées — c'est exactement le point où l'ancien code relisait le
    // contexte partagé.
    final Future<List<ZtReunion>> fa = _avecPmu(
      () => ZoneTurfService.chargerProgramme(date: _jourA, forceRefresh: true),
      programmes: {_dateStr(_jourA): progA},
      porte: porteA,
      jourPorte: _dateStr(_jourA),
      entree: entreeA,
    );

    await entreeA.future.timeout(const Duration(seconds: 10));

    // Pendant que A est suspendue, B est engagée ET TERMINÉE.
    final List<ZtReunion> b = await _avecPmu(
      () => ZoneTurfService.chargerProgramme(date: _jourB, forceRefresh: true),
      programmes: {_dateStr(_jourB): progB},
    );
    expect(b, isNotEmpty);

    // On reprend A.
    porteA.complete();
    final List<ZtReunion> a = await fa;
    expect(a, isNotEmpty);

    final _Contexte ca = _contexteDe(a.first.courses.first);
    final _Contexte cb = _contexteDe(b.first.courses.first);

    expect(ca.hippodrome, isNotEmpty,
        reason: '★ A doit garder VINCENNES : sans le correctif elle recevait '
            'DEAUVILLE, écrit par B pendant sa suspension.');
    expect(ca.musiqueDistance, contains('2100'));
    expect(ca.record, isNotEmpty);
    expect(cb.hippodrome, isEmpty);
    expect(cb.musiqueDistance, isEmpty);
    expect(cb.record, isEmpty);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T3 — INVERSION DE L'ORDRE DE TERMINAISON
  // ═══════════════════════════════════════════════════════════════════════
  test('A15-T3 ordre de terminaison inversé : résultat identique', () async {
    final String progA = _programme(
        lieu: 'VINCENNES', numOfficiel: 1, distance: 2100, numOrdre: 1, discipline: 'ATTELE');
    final String progB = _programme(
        lieu: 'DEAUVILLE', numOfficiel: 2, distance: 1300, numOrdre: 1, discipline: 'PLAT');

    // Ici c'est B qui est suspendue ; A se termine d'abord.
    final Completer<void> porteB = Completer<void>();
    final Completer<void> entreeB = Completer<void>();

    final Future<List<ZtReunion>> fb = _avecPmu(
      () => ZoneTurfService.chargerProgramme(date: _jourB, forceRefresh: true),
      programmes: {_dateStr(_jourB): progB},
      porte: porteB,
      jourPorte: _dateStr(_jourB),
      entree: entreeB,
    );
    await entreeB.future.timeout(const Duration(seconds: 10));

    final List<ZtReunion> a = await _avecPmu(
      () => ZoneTurfService.chargerProgramme(date: _jourA, forceRefresh: true),
      programmes: {_dateStr(_jourA): progA},
    );
    porteB.complete();
    final List<ZtReunion> b = await fb;

    final _Contexte ca = _contexteDe(a.first.courses.first);
    final _Contexte cb = _contexteDe(b.first.courses.first);

    // Le résultat ne dépend PAS de l'ordre : A renseignée, B vide.
    expect(ca.hippodrome, isNotEmpty,
        reason: '★ A garde son contexte même quand c\'est B qui termine après.');
    expect(ca.musiqueDistance, contains('2100'));
    expect(ca.record, isNotEmpty);
    expect(cb.hippodrome, isEmpty);
    expect(cb.musiqueDistance, isEmpty);
    expect(cb.record, isEmpty);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T4 — OUVERTURE TARDIVE D'UNE FICHE COURSE
  // ═══════════════════════════════════════════════════════════════════════
  test('A15-T4 chargerPartantsCourse utilise le contexte de SA course',
      () async {
    final String progA = _programme(
        lieu: 'VINCENNES', numOfficiel: 1, distance: 2100, numOrdre: 1, discipline: 'ATTELE');

    // 1) On charge d'abord un programme (VINCENNES 2100).
    final List<ZtReunion> a = await _avecPmu(
      () => ZoneTurfService.chargerProgramme(date: _jourA, forceRefresh: true),
      programmes: {_dateStr(_jourA): progA},
    );
    expect(a, isNotEmpty);

    // 2) On ouvre une fiche appartenant à une AUTRE réunion : DEAUVILLE 1300.
    final ZtReunion reunionB = ZtReunion(
      code: 'R2',
      lieu: 'DEAUVILLE',
      discipline: 'Plat',
      dateStr: _dateStr(_jourB),
      courses: <ZtCourse>[],
    );
    final ZtCourse courseB = ZtCourse(
      numCourse: 1,
      anchor: 'R2C1',
      nom: 'PRIX A15 DEAUVILLE',
      heure: '13:50',
      distance: '1300m',
      prix: '30 000',
      type: 'Plat',
      piste: 'PSF',
      categorie: '',
      isQuinte: false,
      pronosticZt: <int>[],
      partants: <ZtPartant>[],
      dateStr: _dateStr(_jourB),
    );

    final List<ZtPartant> partants = await _avecPmu(
      () => ZoneTurfService.chargerPartantsCourse(courseB, reunionB),
      programmes: {
        _dateStr(_jourB): _programme(
            lieu: 'DEAUVILLE',
            numOfficiel: 2,
            distance: 1300,
            numOrdre: 1,
            discipline: 'PLAT'),
      },
    );
    expect(partants, isNotEmpty);

    final _Contexte cb =
        _Contexte(partants.first.statsHippodromeCsv,
            partants.first.musiqueDistanceSpecifique, partants.first.record);

    // ★ Sans le correctif, ce chemin ne renseignait AUCUN contexte : il
    //   héritait de VINCENNES 2100 (dernière réunion chargée) et produisait
    //   ici des valeurs non vides pour une course de DEAUVILLE.
    expect(cb.hippodrome, isEmpty,
        reason: '★ la fiche doit porter DEAUVILLE, pas l\'hippodrome de la '
            'dernière réunion chargée.');
    expect(cb.musiqueDistance, isEmpty,
        reason: '★ la musique doit être filtrée sur 1300 m, pas sur 2100 m.');
    expect(cb.record, isEmpty,
        reason: '★ aucun record ne doit être hérité d\'une autre distance.');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T5 — OUVERTURE DIRECTE SANS CHARGEMENT PRÉALABLE
  // ═══════════════════════════════════════════════════════════════════════
  test('A15-T5 ouverture directe sans chargement préalable', () async {
    // Aucun `chargerProgramme` n'a eu lieu : aucun état statique antérieur
    // n'existe. Le contexte doit venir de la course et de sa réunion.
    final ZtReunion reunionA = ZtReunion(
      code: 'R1',
      lieu: 'VINCENNES',
      discipline: 'Attelé',
      dateStr: _dateStr(_jourA),
      courses: <ZtCourse>[],
    );
    final ZtCourse courseA = ZtCourse(
      numCourse: 1,
      anchor: 'R1C1',
      nom: 'PRIX A15 VINCENNES',
      heure: '13:50',
      distance: '2100m',
      prix: '30 000',
      type: 'Attelé',
      piste: 'Cendrée',
      categorie: '',
      isQuinte: false,
      pronosticZt: <int>[],
      partants: <ZtPartant>[],
      dateStr: _dateStr(_jourA),
    );

    final List<ZtPartant> partants = await _avecPmu(
      () => ZoneTurfService.chargerPartantsCourse(courseA, reunionA),
    );
    expect(partants, isNotEmpty);

    final _Contexte ca = _Contexte(partants.first.statsHippodromeCsv,
        partants.first.musiqueDistanceSpecifique, partants.first.record);
    expect(ca.hippodrome, isNotEmpty,
        reason: '★ le contexte vient de la course, pas d\'un état antérieur.');
    expect(ca.musiqueDistance, contains('2100'));
    expect(ca.record, isNotEmpty);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T6 — LES CALCULS SONT IDENTIQUES EN ISOLATION ET EN CONCURRENCE
  // ═══════════════════════════════════════════════════════════════════════
  test('A15-T6 issue isolée == issue concurrente, à données identiques',
      () async {
    final String progA = _programme(
        lieu: 'VINCENNES', numOfficiel: 1, distance: 2100, numOrdre: 1, discipline: 'ATTELE');

    // ① Isolation : A seule.
    final List<ZtReunion> isole = await _avecPmu(
      () => ZoneTurfService.chargerProgramme(date: _jourA, forceRefresh: true),
      programmes: {_dateStr(_jourA): progA},
    );
    final _Contexte cIsole = _contexteDe(isole.first.courses.first);

    // ② Concurrence : on rejoue A avec B entrelacée (B terminée pendant que A
    //    est suspendue).
    ZoneTurfService.viderCachePourResetComplet();
    final String progB = _programme(
        lieu: 'DEAUVILLE', numOfficiel: 2, distance: 1300, numOrdre: 1, discipline: 'PLAT');
    final Completer<void> porte = Completer<void>();
    final Completer<void> entree = Completer<void>();
    final Future<List<ZtReunion>> fa = _avecPmu(
      () => ZoneTurfService.chargerProgramme(date: _jourA, forceRefresh: true),
      programmes: {_dateStr(_jourA): progA},
      porte: porte,
      jourPorte: _dateStr(_jourA),
      entree: entree,
    );
    await entree.future.timeout(const Duration(seconds: 10));
    await _avecPmu(
      () => ZoneTurfService.chargerProgramme(date: _jourB, forceRefresh: true),
      programmes: {_dateStr(_jourB): progB},
    );
    porte.complete();
    final List<ZtReunion> conc = await fa;
    final _Contexte cConc = _contexteDe(conc.first.courses.first);

    expect(cConc.hippodrome, cIsole.hippodrome,
        reason: '★ critère hippodrome : identique en isolation et en concurrence.');
    expect(cConc.musiqueDistance, cIsole.musiqueDistance,
        reason: '★ musique filtrée par distance : identique.');
    expect(cConc.record, cIsole.record,
        reason: '★ record chronométrique : identique.');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T7 — PROTECTION STRUCTURELLE PERMANENTE
  // ═══════════════════════════════════════════════════════════════════════
  test('A15-T7 les statiques partagés ont disparu, les paramètres sont requis',
      () {
    final String src =
        _sansCommentaires(_lire('lib/services/zone_turf_service.dart'));

    expect(src.contains('_hippodromeCourant'), isFalse,
        reason: 'Le champ statique partagé ne doit plus exister.');
    expect(src.contains('_distanceCourante'), isFalse,
        reason: 'Le champ statique partagé ne doit plus exister.');
    expect(src.contains('required String? hippodromeCourse'), isTrue,
        reason: 'Le contexte est un paramètre REQUIS.');
    expect(src.contains('required int distanceCourse'), isTrue,
        reason: 'Le contexte est un paramètre REQUIS.');
    expect(src.contains('hippodromeCourse: lieu'), isTrue,
        reason: 'chargerProgramme transmet l\'hippodrome de SA réunion.');
    expect(src.contains('distanceCourse: distanceM'), isTrue,
        reason: 'chargerProgramme transmet la distance de SA course.');
    expect(src.contains('hippodromeCourse: reunion.lieu'), isTrue,
        reason: 'chargerPartantsCourse transmet l\'hippodrome de SA réunion.');
    expect(src.contains('distanceCourse: int.tryParse'), isTrue,
        reason: 'chargerPartantsCourse transmet la distance de SA course.');
  });
}

/// Lecture du fichier de production : le témoin T7 est STRUCTUREL, il vérifie
/// l'absence de l'état partagé et la présence des paramètres requis.
String _lire(String chemin) => File(chemin).readAsStringSync();

/// Code SANS commentaires : un commentaire qui nomme l'ancien champ ne doit
/// pas être confondu avec sa présence dans le code actif.
String _sansCommentaires(String brut) => brut.split('\n').map((String l) {
      final String t = l.trimLeft();
      if (t.startsWith('//') || t.startsWith('*') || t.startsWith('/*')) {
        return '';
      }
      final int i = l.indexOf('//');
      return i >= 0 ? l.substring(0, i) : l;
    }).join('\n');
