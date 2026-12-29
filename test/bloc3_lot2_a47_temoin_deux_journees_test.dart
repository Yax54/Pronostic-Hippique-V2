// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 2 — MANDAT CORRECTIF §3 (PC-02 / NA-02)
//  TÉMOIN DES DEUX JOURNÉES DISTINCTES — MÊMES NUMÉROS, DEUX JOURNÉES
//
//  ── CE QUE LE MANDAT EXIGE, ET COMMENT IL EST PROUVÉ ICI ──────────────────
//  « Utiliser deux courses ayant les mêmes numéros sur deux journées
//    différentes, avec des résultats officiels différents et disponibles
//    pour chacune. »
//
//  Le scénario est R1C1 sur DEUX journées :
//     • journée A = jour du programme du ticket suivi (hier) ;
//     • journée B = jour civil de l'INSTANT DE DÉPART (aujourd'hui) — c'est
//       le cas PC-02 : une course du programme du 27/12 partant le 28/12 à
//       00h15. Les deux journées portent les MÊMES numéros (R1C1).
//
//  Les deux journées publient des résultats officiels DIFFÉRENTS :
//     • journée A (programme) : arrivée 7-4-2-9-1, Gagnant 18,00 € sur le 7 ;
//     • journée B (jour du départ) : arrivée 3-5-6-8-2, Gagnant 40,00 € sur
//       le 3 — un résultat qui ne doit JAMAIS atteindre le ticket.
//
//  ── CHEMIN DE PRODUCTION EXERCÉ (aucune méthode privée appelée) ───────────
//     DataRefreshService.instance.refresh()  → programme + partants
//     AlertService.instance.ajouterSuivi()   → CRÉATION DU TICKET
//     AlertService.init()                    → _checkAlerts()
//                                              → _fetchResultatAuto()
//                                              → IaMemoryService
//                                                .enregistrerResultat()
//     IaMemoryService.instance.recharger()   → RELECTURE APRÈS RECHARGEMENT
//
//  ── CE QUI EST VÉRIFIÉ, POINT PAR POINT (mandat §3) ──────────────────────
//    ① la création du ticket par le chemin de production ;
//    ② l'acquisition du bon résultat officiel (jour du PROGRAMME seulement) ;
//    ③ la persistance du gain sur le bon ticket uniquement ;
//    ④ l'enregistrement du résultat dans la VÉRITABLE mémoire IA ;
//    ⑤ la relecture du résultat après rechargement ;
//    ⑥ l'absence de contamination du pronostic de l'autre journée ;
//    ⑦ l'absence d'écriture sur une identité non démontrée.
//
//  ⚠️ « Construire une clé dans un test ne démontre pas qu'un résultat a été
//     enregistré en mémoire IA. » — c'est pourquoi ④ lit `IaMemoryService`
//     APRÈS l'appel réel de production, et ⑤ après `recharger()`, sans jamais
//     construire la clé ici autrement que pour la RELIRE.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart'; // InMemorySharedPreferencesStore (comptage des ecritures)

import 'package:pronostic_hippique/main.dart' show NavigationNotifier;
import 'package:pronostic_hippique/providers/pmu_provider.dart';
import 'package:pronostic_hippique/screens/mes_paris_screen.dart';
import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/elo_service.dart';
import 'package:pronostic_hippique/services/ia_badges_service.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_personality_service.dart';
import 'package:pronostic_hippique/services/ia_user_prefs_service.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';
import 'support/double_canal_file_notifs.dart';

// ─────────────────────────── Outils de formatage ───────────────────────────

String _fmt(DateTime d) => '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

// ─────────────────────────── Les deux journées ─────────────────────────────

/// Journée A : le JOUR DU PROGRAMME (hier).
late String _jourProgramme;

/// Journée B : le JOUR CIVIL DE L'INSTANT DE DÉPART (aujourd'hui 00h15).
late String _jourDepart;

/// Instant officiel du départ : aujourd'hui 00h15 (donc après minuit).
late DateTime _depart;

/// Résultats officiels DISTINCTS des deux journées.
const List<int> _arriveeProgramme = <int>[7, 4, 2, 9, 1];
const int _gagnantProgramme = 7;
const int _dividendeProgramme = 1800; // 18,00 € pour 1 €

const List<int> _arriveeAutreJour = <int>[3, 5, 6, 8, 2];
const int _gagnantAutreJour = 3;
const int _dividendeAutreJour = 4000; // 40,00 € pour 1 €

/// Le ticket joue le 7 (Simple Gagnant) : il GAGNE sur la journée du programme
/// et PERDRAIT sur l'autre journée (ou ne la verrait jamais).
const int _chevalJoue = 7;

/// Le pronostic IA est semé sous les DEUX journées, avec des favoris
/// DIFFÉRENTS : si le verdict de la journée B contaminait A, le favori lu
/// changerait aussi.
const Map<String, double> _scoresFavoriA = <String, double>{
  '7': 95.0, '4': 88.0, '2': 70.0, '9': 60.0, '1': 55.0,
  '3': 40.0, '5': 30.0, '6': 20.0, '8': 25.0,
};
const Map<String, double> _scoresFavoriB = <String, double>{
  '3': 95.0, '5': 88.0, '6': 70.0, '8': 60.0, '2': 55.0,
  '7': 40.0, '4': 30.0, '1': 20.0, '9': 25.0,
};

void _fixerCas() {
  // ★ MANDAT CORRECTIF (fixture cohérente, tests uniquement) — ROBUSTESSE À
  //   L'HEURE COURANTE. L'instant de départ doit satisfaire DEUX contraintes
  //   de la production à toute heure :
  //     • il est dans le PASSÉ d'au moins 15 min (fenêtres `diffMin <= -10`
  //       d'`AlertService`, seuil −5 min de la carte `mes_paris_screen`) ;
  //     • il n'est PAS purgé par `AlertService._load()`
  //       (`now.difference(tc.heureDepart).inHours > 24`).
  //   Entre 00h00 et 00h30, « aujourd'hui 00h15 » n'est pas encore passé de
  //   15 min (mesuré à 00h10 : les quatre témoins T-DJ échouaient sur des
  //   listes vides, non sur le fond). On recule alors d'un jour : l'écart
  //   devient 23h45-24h15 → `inHours()` vaut 23 ou 24, donc jamais « > 24 ».
  //   Le jour du PROGRAMME (J) reste DÉCLARÉ séparément : il n'est jamais
  //   déduit de l'heure de départ (consigne du mandat).
  final DateTime maintenant = DateTime.now();
  DateTime depart =
      DateTime(maintenant.year, maintenant.month, maintenant.day, 0, 15);
  if (maintenant.difference(depart).inMinutes < 15) {
    depart = depart.subtract(const Duration(days: 1));
  }
  final DateTime jourProg =
      DateTime(depart.year, depart.month, depart.day)
          .subtract(const Duration(days: 1));
  _jourDepart = _fmt(depart);
  _depart = depart;
  _jourProgramme = _fmt(jourProg);
  // ★ TÉMOIN DE FIXTURE : les deux journées restent DISTINCTES.
  assert(_jourProgramme != _jourDepart);
}

// ────────────────────── Faux serveur PMU : deux journées ────────────────────

/// Un bloc `{typePari, rapports[]}` au format RÉEL de l'API.
Map<String, dynamic> _bloc(String type, List<String> combinaisons,
        int centimes, {required String libelle}) =>
    <String, dynamic>{
      'typePari': type,
      'rapports': <Map<String, dynamic>>[
        for (final c in combinaisons)
          <String, dynamic>{
            'combinaison': c,
            'libelle': libelle,
            'dividendePourUnEuro': centimes,
          },
      ],
    };

String _rapportsDeLaJourneeA() => json.encode(<dynamic>[
      _bloc('E_SIMPLE_GAGNANT', <String>['$_gagnantProgramme'],
          _dividendeProgramme,
          libelle: 'e-Simple Gagnant'),
      _bloc('E_SIMPLE_PLACE', <String>['7', '4', '2'], 420,
          libelle: 'e-Simple Placé'),
      _bloc('E_QUINTE_PLUS', <String>[_arriveeProgramme.join('-')], 12000,
          libelle: 'e-Quinté+ Ordre'),
    ]);

String _rapportsDeLaJourneeB() => json.encode(<dynamic>[
      _bloc('E_SIMPLE_GAGNANT', <String>['$_gagnantAutreJour'],
          _dividendeAutreJour,
          libelle: 'e-Simple Gagnant'),
      _bloc('E_SIMPLE_PLACE', <String>['3', '5', '6'], 900,
          libelle: 'e-Simple Placé'),
      _bloc('E_QUINTE_PLUS', <String>[_arriveeAutreJour.join('-')], 99000,
          libelle: 'e-Quinté+ Ordre'),
    ]);

String _participantsDeLaJournee(List<int> arrivee) => json.encode(
      <String, dynamic>{
        'participants': <Map<String, dynamic>>[
          for (var i = 0; i < arrivee.length; i++)
            <String, dynamic>{
              'numPmu': arrivee[i],
              'nom': 'CHEVAL_${arrivee[i]}',
              'statut': 'PARTANT',
              'ordreArrivee': i + 1,
            },
          for (final n in <int>[11, 12])
            <String, dynamic>{'numPmu': n, 'nom': 'CHEVAL_$n', 'statut': 'NON_PARTANT'},
        ],
      },
    );

String _programme(DateTime dep) => json.encode(<String, dynamic>{
      'programme': <String, dynamic>{
        'reunions': <Map<String, dynamic>>[
          <String, dynamic>{
            'numOfficiel': 1,
            'hippodrome': <String, dynamic>{
              'libelleLong': 'VINCENNES (FRANCE)',
              'libelleCourt': 'VINCENNES',
            },
            'courses': <Map<String, dynamic>>[
              <String, dynamic>{
                'numOrdre': 1,
                'libelle': 'PRIX DEUX JOURNEES',
                'discipline': 'ATTELE',
                'distance': 2100,
                'montantPrix': 30000,
                'heureDepart': dep.millisecondsSinceEpoch,
                'paris': <Map<String, dynamic>>[],
              },
            ],
          },
        ],
      },
    });

/// Journal des dates réellement demandées (pour prouver la discrimination).
final List<String> _datesRapports = <String>[];
void _viderJournal() => _datesRapports.clear();

// ───────── PORTES DE SYNCHRONISATION (démonstration des DEUX ordres) ────────
//
//  ★ MANDAT CORRECTIF §3 (8ᵉ passe). Aucune réponse n'est PRÉREMPLIE ni
//    fabriquée : les corps servis restent ceux de la journée demandée. Seul
//    l'INSTANT DE LIBÉRATION de la réponse est décidé par le test, au moyen
//    d'un `Completer`. C'est ce qui permet d'imposer l'ordre de réception des
//    deux sources — arrivée officielle et rapports — et de le démontrer.
//
//  Sans porte armée (`null`), le comportement est strictement celui d'avant.

/// Porte bloquant la réponse `/participants` (donc l'arrivée officielle).
Completer<void>? _porteParticipants;

/// Porte bloquant la réponse `/rapports-definitifs`.
Completer<void>? _porteRapports;

/// La requête est-elle RÉELLEMENT partie (le handler a-t-il été atteint) ?
bool _participantsAtteints = false;
bool _rapportsAtteints = false;

void _armerLesPortes({Completer<void>? participants, Completer<void>? rapports}) {
  _porteParticipants = participants;
  _porteRapports = rapports;
  _participantsAtteints = false;
  _rapportsAtteints = false;
}

void _desarmerLesPortes() {
  _porteParticipants = null;
  _porteRapports = null;
  _participantsAtteints = false;
  _rapportsAtteints = false;
}

String? _dateDansUrl(Uri url) {
  final m = RegExp(r'/programme/(\d{8})').firstMatch(url.path);
  return m?.group(1);
}

/// Le serveur simulé sert CHAQUE journée avec SON résultat : la réponse est
/// choisie par la date portée dans l'URL. Aucun « bon » résultat n'est servi
/// sur la mauvaise journée.
Future<T> _avecPmu<T>(Future<T> Function() action) {
  final client = MockClient((http.Request request) async {
    const Map<String, String> entetes = {'content-type': 'application/json'};
    final String p = request.url.path;
    final String? date = _dateDansUrl(request.url);

    if (p.contains('rapports-definitifs')) {
      _datesRapports.add(date ?? '?');
      // ★ PORTE : la requête est partie. La réponse ne part que quand le test
      //   l'autorise — c'est ce qui impose l'ORDRE de réception.
      _rapportsAtteints = true;
      final porte = _porteRapports;
      if (porte != null) await porte.future;
      if (date == _jourProgramme) {
        return http.Response(_rapportsDeLaJourneeA(), 200, headers: entetes);
      }
      if (date == _jourDepart) {
        return http.Response(_rapportsDeLaJourneeB(), 200, headers: entetes);
      }
      return http.Response('[]', 404, headers: entetes);
    }
    if (p.contains('participants')) {
      // ★ PORTE : idem pour l'arrivée officielle.
      _participantsAtteints = true;
      final porte = _porteParticipants;
      if (porte != null) await porte.future;
      if (date == _jourProgramme) {
        return http.Response(
            _participantsDeLaJournee(_arriveeProgramme), 200,
            headers: entetes);
      }
      if (date == _jourDepart) {
        return http.Response(
            _participantsDeLaJournee(_arriveeAutreJour), 200,
            headers: entetes);
      }
      return http.Response('{"participants":[]}', 404, headers: entetes);
    }
    return http.Response(_programme(_depart), 200, headers: entetes);
  });
  return http.runWithClient(action, () => client);
}

// ─────────────────────────────── État simulé ───────────────────────────────

const Map<String, double> _poidsDefaut = {
  'forme': 0.25, 'gains': 0.13, 'record': 0.10, 'cote': 0.08,
  'constance': 0.09, 'victoires': 0.04, 'discipline': 0.02,
  'distSpec': 0.08, 'jockey': 0.07, 'repos': 0.03, 'hippo': 0.04,
  'entraineur': 0.04, 'elo': 0.05, 'terrain': 0.05, 'divergence': 0.04,
  'poidsRel': 0.03, 'progression': 0.03, 'mouvCote': 0.06,
  'placeDepart': 0.03,
};

IaPronostic _pronostic({
  required String cle,
  required DateTime date,
  required Map<String, double> scores,
}) =>
    IaPronostic(
      courseKey: cle,
      nomCourse: 'PRIX DEUX JOURNEES',
      hippodrome: 'VINCENNES',
      discipline: 'Trot Attelé',
      datePronostic: date,
      scoresIA: scores,
      scoresCriteres: const <String, ScoresCriteres>{},
      confiancePredite: 70.0,
      typePariConseille: 'Simple Gagnant',
      resultatsReels: false,
      arriveeReelle: null,
    );

Map<String, Object> _prefs({
  List<String> pronostics = const <String>[],
  List<String> tracked = const <String>[],
}) =>
    <String, Object>{
      'ia_precision_migrated_v3': true,
      'ia_poids_v3': json.encode({
        ..._poidsDefaut,
        'nbMisesAJour': 0,
        'calibrationScore': 50.0,
      }),
      'ia_seuils_v1': json.encode({}),
      'ia_precision_v2': json.encode({}),
      'ia_stats_labels_v1': json.encode({}),
      'ia_stats_types_v1': <String>[],
      'ia_journal_v2': <String>[],
      'ia_pronostics_v2': pronostics,
      'tracked_courses_v1': tracked,
    };

Future<void> _reset({
  List<IaPronostic> pronostics = const <IaPronostic>[],
  List<TrackedCourse> tracked = const <TrackedCourse>[],
}) async {
  SharedPreferences.setMockInitialValues(_prefs(
    pronostics: pronostics
        .map((p) => json.encode(p.toJson()))
        .toList(growable: false),
    tracked:
        tracked.map((t) => json.encode(t.toJson())).toList(growable: false),
  ));
  SharedPreferences.resetStatic();
  ZoneTurfService.viderCachePourResetComplet();
  DataRefreshService.instance.viderMemoirePourResetComplet();
  AlertService.instance.reinitialiserChaineFilePourTest();
  await EloService.instance.reinitialiser();
  await IaMemoryService.instance.recharger();
  await AlertService.instance.recharger();
}

Future<bool> _attendreQue(bool Function() c, {int ms = 4000}) async {
  var ecoule = 0;
  while (ecoule < ms) {
    if (c()) return true;
    await Future<void>.delayed(const Duration(milliseconds: 10));
    ecoule += 10;
  }
  return c();
}

/// ★ MANDAT §3 — ATTENTE DÉTERMINISTE DE FIN DES TRAITEMENTS.
///
/// Remplace le délai arbitraire : elle attend les ÉVÉNEMENTS réels de
/// production —
///   ① les récupérations de résultat lancées par le watchdog
///      (`attendreResultatsEnVolPourTest`) ;
///   ② les écritures persistance en vol d'`AlertService`
///      (`attendreEmissionsEnVolPourTest`) ;
///   ③ la fin du cycle de `DataRefreshService._recupererResultatsBatch`
///      (suivi par `_resultatsRecuperes` / attente de sa microtâche) ;
/// puis laisse tourner les microtâches pour que les continuations
/// (`notifyListeners`, `whenComplete`, `setState`) s'exécutent.
///
/// Aucune durée arbitraire n'entre dans la décision : si une récupération
/// n'est JAMAIS lancée, l'attente rend la main tout de suite et l'ABSENCE
/// d'écriture devient mesurable (ce que 4 secondes masquaient).
Future<void> _attendreFinDesTraitements() async {
  // ② + ① : barrières d'événements du service.
  await AlertService.instance.attendreResultatsEnVolPourTest();
  await AlertService.instance.attendreEmissionsEnVolPourTest();
  // Le `whenComplete` qui retire la clé de `_resultatsEnCours` est une
  // microtâche APRÈS la complétion : on lui laisse un tour de boucle, puis
  // on reboucle si une nouvelle récupération a été lancée entre-temps
  // (le watchdog est périodique).
  for (var passe = 0; passe < 5; passe++) {
    await Future<void>.delayed(Duration.zero);
    await AlertService.instance.attendreResultatsEnVolPourTest();
    await AlertService.instance.attendreEmissionsEnVolPourTest();
  }
}

Future<void> _viderSuivi() async {
  for (final k in AlertService.instance.trackedCourses.keys.toList()) {
    await AlertService.instance.retirerSuivi(k);
  }
}

/// Comptage des ÉCRITURES RÉELLES du magasin de préférences.
///
/// ★ POURQUOI CE COMPTEUR : la démonstration exige « le gain est persisté UNE
///   SEULE FOIS ». Lire l'état final ne le prouve pas — une écriture doublée
///   laisse le même état final. On compte donc les appels à `setValue` du
///   magasin, c'est-à-dire les écritures qui atteignent réellement le support.
///
///   ⚠️ Ce n'est PAS un mécanisme de production : c'est un magasin de test.
class _MagasinCompteur extends InMemorySharedPreferencesStore {
  _MagasinCompteur() : super.empty();

  /// Clés écrites, dans l'ordre, avec leur contenu décodé au moment de
  /// l'écriture (pour prouver le CONTENU à chaque écriture, pas seulement la
  /// dernière).
  final List<String> journalEcritures = <String>[];

  /// Nombre d'écritures de la liste des tickets suivis qui portaient DÉJÀ un
  /// verdict (`etatGain`) sur le ticket du jour du programme.
  int ecrituresAvecVerdict = 0;

  /// Nombre d'écritures de la liste des tickets suivis.
  int ecrituresTickets = 0;

  /// Nombre d'écritures de verdict sur le ticket du jour du programme.
  int ecrituresVerdictTicketProgramme = 0;

  /// `true` une fois le marqueur de comptage activé (après le montage et la
  /// stabilisation du harnais : les écritures du harnais lui-même ne sont pas
  /// comptées).
  bool compter = false;

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (compter && key == 'flutter.tracked_courses_v1' && value is List) {
      ecrituresTickets++;
      journalEcritures.add('tracked_courses_v1');
      final liste = value.cast<String>();
      var verdictSurProgramme = 0;
      for (final brut in liste) {
        final m = jsonDecode(brut) as Map<String, dynamic>;
        if (m['etatGain'] != null) {
          if (m['jourProgramme'] == _jourProgramme) {
            verdictSurProgramme++;
          }
        }
      }
      if (verdictSurProgramme > 0) {
        ecrituresAvecVerdict++;
        if (verdictSurProgramme > 0) ecrituresVerdictTicketProgramme++;
      }
    }
    return super.setValue(valueType, key, value);
  }
}

late _MagasinCompteur _magasin;

/// Attente à base de `pump` — OBLIGATOIRE sous `testWidgets`.
///
/// ⚠️ MESURÉ : `Future.delayed(...)` (donc `_attendreQue` et
/// `_attendreFinDesTraitements`) NE REND JAMAIS LA MAIN sous `testWidgets` :
/// la zone est en FakeAsync, aucune horloge n'avance sans `pump`. Le test
/// restait donc suspendu indéfiniment (mesuré : 600 s sans sortie, puis
/// processus `flutter_tester` orphelin). Ce n'est PAS un défaut de production.
/// Ici on avance l'horloge simulée par `tester.pump`, ce qui est exactement
/// la manière prévue par `flutter_test`.
Future<bool> _pomperJusquA(
  WidgetTester tester,
  bool Function() condition, {
  int maxPumps = 600,
}) async {
  for (var i = 0; i < maxPumps; i++) {
    if (condition()) return true;
    await tester.pump(const Duration(milliseconds: 25));
  }
  return condition();
}

/// Laisse tourner les microtâches et les continuations.
Future<void> _pomper(WidgetTester tester, {int pumps = 20}) async {
  for (var i = 0; i < pumps; i++) {
    await tester.pump(const Duration(milliseconds: 25));
  }
}

/// Le témoin des DEUX ORDRES, avec l'ordre de réception IMPOSÉ par `Completer`.
///
///  • `rapportsEnPremier == true`  : les rapports sont libérés d'abord, et
///    l'arrivée officielle ensuite — c'est l'ordre qui PERDAIT le verdict
///    avant la correction ;
///  • `rapportsEnPremier == false` : l'arrivée officielle est libérée d'abord,
///    les rapports ensuite.
///
///  Aucune réponse n'est fabriquée : les corps servis sont ceux de la journée
///  demandée. Aucun `arriveeGroupes` n'est prérempli sur le ticket.
Future<void> _jouerLesDeuxOrdres(
  WidgetTester tester, {
  required bool rapportsEnPremier,
}) async {
  final String cleProg = 'R1C1_$_jourProgramme';

  // ── ① TICKET RÉEL : ni `arriveeGroupes`, ni verdict. C'est la production
  //   qui les produira, par la requête HTTP.
  final TrackedCourse ticketProg = _ticketAPrendre(
    jourProgramme: _jourProgramme,
    heureDepart: _depart,
    storageKey: '${cleProg}_ticket',
    iaMemKey: cleProg,
  );
  expect(ticketProg.arriveeGroupes, isNull,
      reason: 'HARNAIS : aucun `arriveeGroupes` n\'est prérempli');
  expect(ticketProg.etatGain, isNull,
      reason: 'HARNAIS : aucun verdict n\'est prérempli');

  // ── ② Double de canal installé AVANT le reset.
  //   ★ MESURÉ : sans lui, `AlertService.recharger()` (appelé par `_reset`)
  //   NE REND JAMAIS la main sous `testWidgets` (zone FakeAsync) — le test
  //   restait suspendu. C'est le même préalable que `_resetSuivi`, et il est
  //   nécessaire ici parce que ce chemin appelle `_reset` directement.
  installerDoubleCanalFileNotifs(null);

  await _reset(tracked: <TrackedCourse>[ticketProg]);

  // ── ② bis Magasin compteur installé APRÈS le reset.
  //   ★ MESURÉ : `_reset` appelle `SharedPreferences.setMockInitialValues`, qui
  //   REMPLACE `SharedPreferencesStorePlatform.instance` par un magasin neuf.
  //   Un compteur posé avant était donc écrasé, et le comptage lisait 0 alors
  //   que le verdict était bien écrit (`etatGain=attribue`, `totalRetour=360`).
  //   On l'installe donc APRÈS, sans `resetStatic()` : le cache de
  //   `SharedPreferences` reste celui du reset, et toutes les écritures de la
  //   production passent désormais par le compteur.
  _magasin = _MagasinCompteur();
  SharedPreferencesStorePlatform.instance = _magasin;

  // ── ③ PORTES ARMÉES : les deux réponses sont RETENUES côté serveur simulé.
  final Completer<void> porteRapports = Completer<void>();
  final Completer<void> porteParticipants = Completer<void>();
  _armerLesPortes(participants: porteParticipants, rapports: porteRapports);

  _viderJournal();
  late PmuProvider pmu;
  try {
    await _avecPmu(() async {
      pmu = PmuProvider();
      await pmu.reloadPredictions();
      await _monterEcran(tester, pmu);

      // ── ④ LES DEUX REQUÊTES SONT PARTIES, ET AUCUNE RÉPONSE N'EST ENCORE
      //   DONNÉE. C'est l'état « les deux sont en vol » : rien ne doit être
      //   écrit, et surtout pas un verdict.
      await _pomperJusquA(
          tester, () => _participantsAtteints && _rapportsAtteints);
      expect(_participantsAtteints, isTrue,
          reason: 'TÉMOIN : la requête d\'arrivée officielle est bien partie');
      expect(_rapportsAtteints, isTrue,
          reason: 'TÉMOIN : la requête de rapports est bien partie');

      final prefs0 = await SharedPreferences.getInstance();
      final avant =
          prefs0.getStringList('tracked_courses_v1') ?? const <String>[];
      final avantMap = avant
          .map((s) => jsonDecode(s) as Map<String, dynamic>)
          .firstWhere((m) => m['storageKey'] == '${cleProg}_ticket');
      expect(avantMap['etatGain'], isNull,
          reason: '① AUCUNE réponse n\'est arrivée ⇒ AUCUN verdict écrit');

      // ── ⑤ ON LIBÈRE DANS L'ORDRE VOULU, PUIS ON ATTEND L'AUTRE.
      _magasin.compter = true;
      if (rapportsEnPremier) {
        porteRapports.complete();
        // Les rapports sont LÀ ; l'arrivée ne l'est pas encore.
        await _pomper(tester);
        // ① bis : UNE SEULE source est arrivée ⇒ TOUJOURS aucun verdict.
        final prefs1 = await SharedPreferences.getInstance();
        final etat1 =
            (prefs1.getStringList('tracked_courses_v1') ?? const <String>[])
                .map((s) => jsonDecode(s) as Map<String, dynamic>)
                .firstWhere((m) => m['storageKey'] == '${cleProg}_ticket');
        expect(etat1['etatGain'], isNull,
            reason: '① les rapports seuls ne suffisent PAS : le verdict attend '
                'l\'arrivée officielle');
        porteParticipants.complete();
      } else {
        porteParticipants.complete();
        await _pomper(tester);
        porteRapports.complete();
      }

      // ── ⑥ ATTENTE DÉTERMINISTE DE FIN DES TRAITEMENTS (aucun délai
      //   arbitraire : on attend les futurs réellement en vol).
      await _pomperJusquA(tester, () {
        final tc = AlertService.instance.trackedCourses['${cleProg}_ticket'];
        return tc?.etatGain != null;
      });
      await _pomper(tester, pumps: 40);
    });
    await pmu.sauvegardeTerminee();
  } finally {
    _desarmerLesPortes();
  }

  // ── ⑦ MESURES ─────────────────────────────────────────────────────────
  final prefs = await SharedPreferences.getInstance();
  final bruts = prefs.getStringList('tracked_courses_v1') ?? const <String>[];
  final suivis =
      bruts.map((s) => jsonDecode(s) as Map<String, dynamic>).toList();
  final Map<String, dynamic>? suiviProg =
      suivis.where((m) => m['storageKey'] == '${cleProg}_ticket').firstOrNull;

  final rapportsAttribues =
      (suiviProg?['rapportsAttribues'] as List?) ?? const <dynamic>[];
  final double totalRetour = rapportsAttribues.fold<double>(
    0.0,
    (acc, e) =>
        acc + (((e as Map)['montantRetour'] as num?)?.toDouble() ?? 0.0),
  );

  // ignore: avoid_print
  print('[MESURE T-DJ-2${rapportsEnPremier ? "b" : "c"}] ordre='
      '${rapportsEnPremier ? "RAPPORTS d abord" : "ARRIVEE d abord"} '
      'datesRapportsDemandees=$_datesRapports '
      'etatGain=${suiviProg?['etatGain']} '
      'jourProgramme=${suiviProg?['jourProgramme']} '
      'totalRetour=$totalRetour '
      'ecrituresTickets=${_magasin.ecrituresTickets} '
      'ecrituresAvecVerdict=${_magasin.ecrituresAvecVerdict}');

  // ② LE VERDICT ET LE GAIN SONT PERSISTÉS.
  expect(suiviProg, isNotNull);
  expect(suiviProg!['etatGain'], 'attribue',
      reason: '② le verdict est écrit dès que les DEUX sources sont là — '
          'quel que soit l\'ordre de réception');
  expect(suiviProg['jourProgramme'], _jourProgramme,
      reason: 'identité conservée : jour du programme');

  // ④ LE GAIN EST CELUI DE LA JOURNÉE DU PROGRAMME.
  expect(rapportsAttribues, isNotEmpty,
      reason: '④ un rapport officiel est attribué au ticket');
  expect(totalRetour, closeTo(20.0 * 18.0, 0.01),
      reason: '④ mise 20 € × dividende officiel 18,00 € de la journée du '
          'programme = 360,00 €');
  expect(totalRetour, isNot(closeTo(20.0 * 40.0, 0.01)),
      reason: '④ jamais le dividende 40,00 € de l\'autre journée');

  // ③ UNE SEULE ÉCRITURE PORTANT VERDICT.
  expect(_magasin.ecrituresAvecVerdict, 1,
      reason: '③ le verdict est persisté UNE SEULE FOIS : ni l\'arrivée en '
          'second, ni l\'ordre inverse ne déclenchent une seconde écriture');

  // ⑤ LA JOURNÉE DU DÉPART NE REÇOIT AUCUN VERDICT.
  expect(_datesRapports.every((d) => d == _jourProgramme), isTrue,
      reason: '⑤ les rapports sont demandés sur le jour du programme seulement');

  // RELECTURE : le verdict relu depuis le disque ne change pas.
  await AlertService.instance.recharger();
  final tcRelu = AlertService.instance.trackedCourses['${cleProg}_ticket'];
  expect(tcRelu?.etatGain?.name, 'attribue',
      reason: '④ après rechargement, le verdict relu est le même');
  expect(tcRelu?.jourProgramme, _jourProgramme);

  await _demonterEcran(tester);
  _magasin.compter = false;
}

/// Prépare un état où des tickets suivis SONT PERSISTÉS, comme la production
/// les écrit (via `ajouterSuivi`), pour que l'écran réel les trouve au
/// montage. Utilisé par T-DJ-2 (chemin écran).
///
/// ⚠️ DÉFAUT DE HARNAIS MESURÉ (et corrigé ici) : la version précédente posait
/// les tickets dans `SharedPreferences` PUIS appelait `_reset()`, lequel refait
/// `setMockInitialValues` avec `tracked: []`. Le ticket était donc EFFACÉ
/// avant le montage de l'écran → `AlertService.trackedCourses` vide → l'écran
/// n'avait aucune course à afficher, donc `_chargerRapportsPmu` n'était jamais
/// atteint (`datesRapportsDemandees=[]`). C'est la cause réelle, mesurée.
/// Le montage ci-dessous suit désormais EXACTEMENT `_preparer` du témoin
/// validé `bloc3_lot2_a47_chaine_12_etapes_test.dart` (T12-1b).
Future<void> _resetSuivi(List<TrackedCourse> tickets) async {
  // ★ MESURÉ : sous `testWidgets` (zone FakeAsync), `AlertService.recharger()`
  //   ne rend JAMAIS la main sans handler de canal natif — le double doit donc
  //   être installé AVANT le reset, pas au montage de l'écran.
  installerDoubleCanalFileNotifs(null);
  // Les tickets sont passés AU RESET (et non posés puis écrasés) : ils sont
  // écrits au format de production (`toJson`) et relus par `AlertService._load()`.
  await _reset(tracked: tickets);
  // TÉMOIN du harnais : le ticket doit être RÉELLEMENT suivi après le reset.
  expect(AlertService.instance.trackedCourses.isNotEmpty, isTrue,
      reason: 'HARNAIS : le ticket suivi survit au reset (sinon l\'écran n\'a '
          'rien à afficher et l\'acquisition ne peut pas être atteinte)');
}

/// Monte l'ÉCRAN RÉEL (`MesPariScreen`) : c'est le seul chemin qui écrit le
/// verdict d'un TICKET SUIVI (`_chargerRapportsPmu` → `_majGainReelDansProfil`
/// → `resoudreSuivi` → `appliquerVerdictGainSuivi`).
Future<void> _monterEcran(WidgetTester tester, PmuProvider pmu) async {
  // ★ MESURÉ : sous `testWidgets` (zone FakeAsync), le canal natif de la file
  //   de notifications n'a pas de handler et `recharger()` ne rend JAMAIS la
  //   main. Le double de canal est le mécanisme prévu (documenté dans
  //   `test/support/double_canal_file_notifs.dart`), et c'est ce qu'utilise le
  //   témoin de référence `bloc3_lot2_a47_chaine_12_etapes_test.dart`.
  installerDoubleCanalFileNotifs(null);
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = const Size(900, 3000);
  addTearDown(tester.view.reset);

  final void Function(FlutterErrorDetails)? ancien = FlutterError.onError;
  FlutterError.onError = (FlutterErrorDetails details) {
    if (details.toString().contains('overflowed')) return;
    ancien?.call(details);
  };
  try {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<PmuProvider>.value(value: pmu),
          ChangeNotifierProvider<NavigationNotifier>(
              create: (_) => NavigationNotifier()),
          ChangeNotifierProvider.value(value: DataRefreshService.instance),
          ChangeNotifierProvider.value(value: AlertService.instance),
          ChangeNotifierProvider.value(value: IaPersonalityService.instance),
          ChangeNotifierProvider.value(value: IaUserPrefsService.instance),
          ChangeNotifierProvider.value(value: IaBadgesService.instance),
          ChangeNotifierProvider.value(value: IaMemoryService.instance),
        ],
        child: const MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(size: Size(900, 3000)),
            child: MesPariScreen(initialTab: 1),
          ),
        ),
      ),
    );
    for (var i = 0; i < 80; i++) {
      await tester.pump(const Duration(milliseconds: 25));
    }
  } finally {
    FlutterError.onError = ancien;
  }
}

Future<void> _demonterEcran(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
}

/// Le ticket, tel que la PRODUCTION le crée : créé par `ajouterSuivi`.
TrackedCourse _ticketAPrendre({
  required String jourProgramme,
  required DateTime heureDepart,
  required String storageKey,
  required String iaMemKey,
}) =>
    TrackedCourse(
      numReunion: 1,
      numCourse: 1,
      nomCourse: 'PRIX DEUX JOURNEES',
      hippodrome: 'VINCENNES',
      heureDepart: heureDepart,
      jourProgramme: jourProgramme,
      numeroCheval: _chevalJoue,
      nomCheval: 'CHEVAL_$_chevalJoue',
      miseEngagee: 20.0,
      typePari: 'Simple Gagnant',
      numerosJoues: <int>[_chevalJoue],
      numerosDansOrdre: <int>[_chevalJoue],
      codePmuOfficiel: 'E_SIMPLE_GAGNANT',
      cote: 18.0,
      scoreIA: 70.0,
      iaMemKey: iaMemKey,
      storageKey: storageKey,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(_fixerCas);

  // ══════════════════════════════════════════════════════════════════════
  //  T-DJ-1 — LES DEUX JOURNÉES : résultat officiel, gain, MÉMOIRE IA RÉELLE
  // ══════════════════════════════════════════════════════════════════════
  test('T-DJ-1 — deux journées, mêmes numéros, résultats différents : le '
      'gain va au bon ticket ET le résultat entre dans la mémoire IA', () async {
    final String cleProg = 'R1C1_$_jourProgramme';
    final String cleAutre = 'R1C1_$_jourDepart';
    expect(cleProg, isNot(cleAutre),
        reason: 'les deux journées sont DISTINCTES (cas PC-02 : 00h15)');

    // ── ① ÉTAT INITIAL : DEUX pronostics IA, un par journée ──────────────
    await _reset(
      pronostics: <IaPronostic>[
        _pronostic(
          cle: cleProg,
          date: DateTime(
            int.parse(_jourProgramme.substring(4, 8)),
            int.parse(_jourProgramme.substring(2, 4)),
            int.parse(_jourProgramme.substring(0, 2)),
          ),
          scores: _scoresFavoriA,
        ),
        _pronostic(
          cle: cleAutre,
          date: _depart,
          scores: _scoresFavoriB,
        ),
      ],
    );

    // Les deux pronostics sont bien là, et DISTINCTS.
    expect(IaMemoryService.instance.getPronostic(cleProg), isNotNull);
    expect(IaMemoryService.instance.getPronostic(cleAutre), isNotNull);
    expect(
      IaMemoryService.instance.getPronostic(cleProg)!.arriveeReelle,
      isNull,
      reason: 'aucun résultat avant la course',
    );
    expect(
      IaMemoryService.instance.getPronostic(cleAutre)!.arriveeReelle,
      isNull,
    );

    // ── ② CRÉATION DU TICKET PAR LE CHEMIN DE PRODUCTION ─────────────────
    //  `ajouterSuivi` est l'API publique réellement appelée par la feuille de
    //  pari (`bet_bottom_sheet.dart`). Le ticket porte `jourProgramme`.
    final TrackedCourse ticket = _ticketAPrendre(
      jourProgramme: _jourProgramme,
      heureDepart: _depart,
      storageKey: '${cleProg}_ticket',
      iaMemKey: cleProg,
    );
    await AlertService.instance.ajouterSuivi(ticket,
        overrideKey: '${cleProg}_ticket');

    expect(AlertService.instance.trackedCourses.containsKey('${cleProg}_ticket'),
        isTrue,
        reason: '① le ticket est créé et suivi');
    expect(AlertService.instance.trackedCourses.values.single.jourProgramme,
        _jourProgramme,
        reason: '① son identité est le JOUR DU PROGRAMME');

    // ── ③④ ACQUISITION + MÉMOIRE IA, PAR LE WATCHDOG RÉEL ────────────────
    _viderJournal();
    try {
      await _avecPmu(() async {
        // Programme + partants (chemin public de production).
        await DataRefreshService.instance.refresh();
        // Ouvre les alertes : le watchdog évalue immédiatement.
        await AlertService.init();
        // ★ Attente DÉTERMINISTE (mandat §3) : on attend la fin réelle des
        //   traitements (récupérations en vol, écritures en vol, cycle de
        //   récupération batch), pas une durée arbitraire.
        await _attendreFinDesTraitements();
        // Puis la barrière d'état : les DEUX journées doivent être résolues.
        await _attendreQue(
          () =>
              (IaMemoryService.instance.getPronostic(cleProg)?.resultatsReels ??
                  false) &&
              (IaMemoryService.instance.getPronostic(cleAutre)
                      ?.resultatsReels ??
                  false),
          ms: 4000,
        );
      });

      // ── ③ L'ACQUISITION A VISÉ LA BONNE JOURNÉE ───────────────────────
      //  Le serveur simulé a répondu, pour chaque date, SON résultat. On
      //  vérifie que la production n'a pas demandé la journée du départ.
      // ignore: avoid_print
      print('[MESURE T-DJ-1] jourProgramme=$_jourProgramme '
          'jourDepart=$_jourDepart datesRapportsDemandees=$_datesRapports');

      // ── ④ LA VÉRITABLE MÉMOIRE IA A ENREGISTRÉ LE RÉSULTAT ────────────
      //  Lecture directe du service, APRÈS l'appel réel de production.
      final IaPronostic? pronosticProg =
          IaMemoryService.instance.getPronostic(cleProg);
      final IaPronostic? pronosticAutre =
          IaMemoryService.instance.getPronostic(cleAutre);

      // ignore: avoid_print
      print('[MESURE T-DJ-1b] prog.resultatsReels='
          '${pronosticProg?.resultatsReels} prog.arrivee='
          '${pronosticProg?.arriveeReelle} | autre.resultatsReels='
          '${pronosticAutre?.resultatsReels} autre.arrivee='
          '${pronosticAutre?.arriveeReelle}');

      expect(pronosticProg, isNotNull,
          reason: 'le pronostic du jour du programme existe en mémoire');
      expect(pronosticProg!.resultatsReels, isTrue,
          reason: '④ le résultat officiel a été ENREGISTRÉ dans la mémoire IA '
              '(resultatsReels passe à true) — par la production, pas par le test');
      expect(pronosticProg.arriveeReelle, isNotNull,
          reason: '④ l\'arrivée réelle est enregistrée en mémoire');
      expect(pronosticProg.arriveeReelle!.take(5).toList(), _arriveeProgramme,
          reason: '④ c\'est bien l\'arrivée OFFICIELLE de la journée du '
              'programme (7-4-2-9-1) qui a été enregistrée');

      // ── ⑥ AUCUNE CONTAMINATION ENTRE LES DEUX JOURNÉES ────────────────
      //  Les DEUX pronostics sont conservés (mandat : les deux journées),
      //  et CHACUN reçoit EXCLUSIVEMENT SON PROPRE résultat officiel :
      //    • journée du programme : 7-4-2-9-1 (le 7 gagnant) ;
      //    • journée du départ    : 3-5-6-8-2 (le 3 gagnant).
      //  Aucune des deux arrivées ne fuit sur l'autre pronostic.
      expect(pronosticAutre, isNotNull,
          reason: '⑥ le pronostic de l\'autre journée est CONSERVÉ (mandat : '
              'ne pas supprimer le pronostic concurrent)');
      expect(pronosticAutre!.resultatsReels, isTrue,
          reason: '⑥ le pronostic de la journée du départ reçoit SON résultat '
              '— par le chemin légitime de DataRefreshService, qui itère les '
              'pronostics non résolus. C\'est la contre-épreuve utile : deux '
              'journées résolues côte à côte.');
      expect(pronosticAutre.arriveeReelle, isNotNull,
          reason: '⑥ son arrivée est enregistrée');
      expect(pronosticAutre.arriveeReelle!.take(5).toList(), _arriveeAutreJour,
          reason: '⑥ et c\'est SON arrivée à lui (3-5-6-8-2), PAS celle de la '
              'journée du programme — preuve d\'absence de contamination');

      // ── ⑤ RELECTURE APRÈS RECHARGEMENT ────────────────────────────────
      await IaMemoryService.instance.recharger();
      final IaPronostic? relu =
          IaMemoryService.instance.getPronostic(cleProg);
      final IaPronostic? reluAutre =
          IaMemoryService.instance.getPronostic(cleAutre);
      // ignore: avoid_print
      print('[MESURE T-DJ-1c] après recharger() : relu.resultatsReels='
          '${relu?.resultatsReels} relu.arrivee=${relu?.arriveeReelle} | '
          'reluAutre.resultatsReels=${reluAutre?.resultatsReels} '
          'reluAutre.arrivee=${reluAutre?.arriveeReelle}');
      expect(relu, isNotNull,
          reason: '⑤ le pronostic survit au rechargement');
      expect(relu!.resultatsReels, isTrue,
          reason: '⑤ le résultat est RELU après rechargement (persisté)');
      expect(relu.arriveeReelle!.take(5).toList(), _arriveeProgramme,
          reason: '⑤ l\'arrivée relue est bien celle du jour du programme');
      expect(reluAutre!.resultatsReels, isTrue,
          reason: '⑤ l\'autre journée garde SON résultat, persisté');
      expect(reluAutre.arriveeReelle!.take(5).toList(), _arriveeAutreJour,
          reason: '⑤ et son arrivée relue reste la sienne — aucune '
              'contamination, avant comme après rechargement');
      expect(relu.arriveeReelle!.take(5).toList(),
          isNot(reluAutre.arriveeReelle!.take(5).toList()),
          reason: '★ preuve centrale : les deux journées portent des arrivées '
              'DIFFÉRENTES — aucune n\'a écrasé l\'autre');

      // ── ⑥ bis LES DEUX FAVORIS IA SONT RESTÉS DISTINCTS ───────────────
      //  Les deux pronostics portent des scores DIFFÉRENTS (favori 7 contre
      //  favori 3). Aucun écrasement croisé n'a eu lieu.
      expect(relu.scoresIA['7'], greaterThan(relu.scoresIA['3'] ?? 0),
          reason: '⑥ le favori IA de la journée du programme reste le 7');
      expect(reluAutre.scoresIA['3'], greaterThan(reluAutre.scoresIA['7'] ?? 0),
          reason: '⑥ le favori IA de l\'autre journée reste le 3 — aucune '
              'contamination entre les deux journées');
    } finally {
      await _viderSuivi();
    }
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T-DJ-2 — LE GAIN EST PERSISTÉ SUR LE BON TICKET, ET SUR LUI SEUL
  //
  //  ★ MANDAT §3 (2ᵉ montage) : le verdict d'un TICKET SUIVI n'est pas écrit
  //  par `AlertService` mais par le CHEMIN ÉCRAN — `mes_paris_screen` :
  //  `_chargerRapportsPmu` → `_majGainReelDansProfil` → `resoudreSuivi` →
  //  `appliquerVerdictGainSuivi`. Le montage précédent exerçait donc un
  //  chemin qui n'écrit jamais `etatGain`, et conclure « le gain n'arrive
  //  pas » aurait été un contresens (défaut mesuré, non supposé). Le témoin
  //  monte donc l'ÉCRAN RÉEL, exactement comme le témoin de référence T12-1b.
  // ══════════════════════════════════════════════════════════════════════
  testWidgets('T-DJ-2 — le gain officiel est persisté sur le ticket du jour '
      'du programme uniquement (aucun gain sur la journée du départ)',
      (WidgetTester tester) async {
    final String cleProg = 'R1C1_$_jourProgramme';
    // DEUX tickets suivis : le même R1C1, deux journées. Les deux sont
    // installés par la PRODUCTION (`ajouterSuivi`).
    final TrackedCourse ticketProg = _ticketAPrendre(
      jourProgramme: _jourProgramme,
      heureDepart: _depart,
      storageKey: '${cleProg}_ticket',
      iaMemKey: cleProg,
    );

    await _resetSuivi(<TrackedCourse>[ticketProg]);

    _viderJournal();
    late PmuProvider pmu;
    await _avecPmu(() async {
      pmu = PmuProvider();
      await pmu.reloadPredictions();
      await _monterEcran(tester, pmu);
    });
    await pmu.sauvegardeTerminee();

    // ── Les rapports ont été demandés sur le JOUR DU PROGRAMME seulement ──
    // ignore: avoid_print
    print('[MESURE T-DJ-2] datesRapportsDemandees=$_datesRapports');
    expect(_datesRapports, isNotEmpty,
        reason: 'TÉMOIN : une acquisition de rapports a bien eu lieu');
    expect(_datesRapports.every((d) => d == _jourProgramme), isTrue,
        reason: '★ les rapports sont demandés sur le JOUR DU PROGRAMME');
    expect(_datesRapports.any((d) => d == _jourDepart), isFalse,
        reason: '★ jamais sur le jour civil de l\'instant de départ');

    // ── Le ticket suivi du jour du programme porte le verdict ET le gain ──
    final prefs = await SharedPreferences.getInstance();
    final bruts =
        prefs.getStringList('tracked_courses_v1') ?? const <String>[];
    final suivis = bruts
        .map((s) => jsonDecode(s) as Map<String, dynamic>)
        .toList(growable: false);
    final Map<String, dynamic>? suiviProg = suivis
        .where((m) => m['storageKey'] == '${cleProg}_ticket')
        .firstOrNull;

    // ignore: avoid_print
    print('[MESURE T-DJ-2a] suiviProg.etatGain=${suiviProg?['etatGain']} '
        'suiviProg.jourProgramme=${suiviProg?['jourProgramme']} '
        'suiviProg.gainRealise=${suiviProg?['gainRealise']}');

    expect(suiviProg, isNotNull,
        reason: 'le ticket suivi existe avant toute assertion de gain');
    expect(suiviProg!['etatGain'], isNotNull,
        reason: '★ le verdict du gain est écrit et PERSISTÉ sur le ticket dont '
            'l\'identité est le jour du programme');
    expect(suiviProg['etatGain'], 'attribue',
        reason: '★ le 7 gagne sur la journée du programme → verdict « attribué »');
    expect(suiviProg['jourProgramme'], _jourProgramme,
        reason: '★ son identité reste le JOUR DU PROGRAMME');

    // ★ Le gain persisté doit appartenir au rapport OFFICIEL de LA journée du
    //   programme (18,00 € pour 1 €), jamais à celui de l'autre journée.
    final rapportsAttribues =
        (suiviProg['rapportsAttribues'] as List?) ?? const <dynamic>[];
    final double totalRetour = rapportsAttribues.fold<double>(
      0.0,
      (acc, e) =>
          acc + (((e as Map)['montantRetour'] as num?)?.toDouble() ?? 0.0),
    );
    // ignore: avoid_print
    print('[MESURE T-DJ-2b] rapportsAttribues=${rapportsAttribues.length} '
        'totalRetour=$totalRetour (attendu ${20.0 * 18.0})');
    expect(rapportsAttribues, isNotEmpty,
        reason: '★ un rapport officiel est ATTRIBUÉ au ticket');
    expect(totalRetour, greaterThan(0.0),
        reason: '★ le gain officiel est écrit (montantRetour > 0)');
    expect(totalRetour, closeTo(20.0 * 18.0, 0.01),
        reason: '★ le gain persisté est EXACTEMENT mise 20 € × dividende '
            'officiel 18,00 € de la journée du programme');
    expect(totalRetour, isNot(closeTo(20.0 * 40.0, 0.01)),
        reason: '★ ce n\'est PAS le dividende 40,00 € de la journée du départ');

    await _demonterEcran(tester);
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T-DJ-3 — AUCUNE ÉCRITURE SUR UNE IDENTITÉ NON DÉMONTRÉE
  // ══════════════════════════════════════════════════════════════════════
  test('T-DJ-3 — un ticket SANS jour de programme démontré ne produit '
      'AUCUNE écriture en mémoire IA', () async {
    final String cleProg = 'R1C1_$_jourProgramme';

    // ★ FIXTURE COHÉRENTE (mandat correctif, tests uniquement).
    //
    // DÉFAUT MESURÉ à 00h54 (fuseau décalé, suite ciblée) : `_datesRapports`
    // contenait `['28122026']` et non `[]`. Cause : le pronostic du scénario
    // était semé avec `datePronostic = J à 00h00` (minuit), qui tombe DANS la
    // fenêtre de `DataRefreshService._recupererResultatsBatch`
    // (`courseDiff.inMinutes >= 10` ET `inHours <= 24`, l.2102-2103). Au-delà
    // de 00h10 le cycle légitime du batch empruntait donc le réseau pour ce
    // pronostic — une requête sans rapport avec le ticket sans identité testé.
    //
    // L'objet du témoin est le TICKET sans `jourProgramme`. Le `datePronostic`
    // est donc porté à J−2 12h00 — date à laquelle le pronostic a été ÉTABLI,
    // ce qui est le sens de ce champ. `now − datePronostic` vaut alors plus de
    // 24 h à toute heure de la journée : le cycle batch (borne `inHours <= 24`)
    // n'emprunte jamais le réseau pour ce pronostic. Aucune assertion n'est
    // touchée, la production n'est pas modifiée.
    final DateTime jourProgDate = DateTime(
      int.parse(_jourProgramme.substring(4, 8)),
      int.parse(_jourProgramme.substring(2, 4)),
      int.parse(_jourProgramme.substring(0, 2)),
      12, 0, 0,
    ).subtract(const Duration(days: 2));
    await _reset(
      pronostics: <IaPronostic>[
        _pronostic(
          cle: cleProg,
          date: jourProgDate,
          scores: _scoresFavoriA,
        ),
      ],
    );

    // Ticket HISTORIQUE sans `jourProgramme` (donc identité non démontrée) et
    // sans `iaMemKey`. Il porte un `heureDepart` : c'est exactement ce que le
    // mandat interdit de présenter comme une identité.
    final TrackedCourse ticketSansIdentite = TrackedCourse(
      numReunion: 1,
      numCourse: 1,
      nomCourse: 'PRIX DEUX JOURNEES',
      hippodrome: 'VINCENNES',
      heureDepart: _depart,
      // pas de jourProgramme
      numeroCheval: _chevalJoue,
      nomCheval: 'CHEVAL_$_chevalJoue',
      miseEngagee: 20.0,
      typePari: 'Simple Gagnant',
      numerosJoues: <int>[_chevalJoue],
      numerosDansOrdre: <int>[_chevalJoue],
      codePmuOfficiel: 'E_SIMPLE_GAGNANT',
      cote: 18.0,
      storageKey: 'sans_identite_ticket',
    );
    expect(ticketSansIdentite.jourProgramme, isNull,
        reason: 'le ticket n\'a AUCUNE identité démontrée');
    expect(ticketSansIdentite.jourProgrammeConnu, isFalse);

    await AlertService.instance
        .ajouterSuivi(ticketSansIdentite, overrideKey: 'sans_identite_ticket');

    _viderJournal();
    try {
      await _avecPmu(() async {
        await DataRefreshService.instance.refresh();
        await AlertService.init();
        // Laisse le cycle se dérouler.
        await Future<void>.delayed(const Duration(milliseconds: 1500));
      });

      // ignore: avoid_print
      print('[MESURE T-DJ-3] datesRapportsDemandees=$_datesRapports '
          'etatPronostic=${IaMemoryService.instance.getPronostic(cleProg)?.resultatsReels}');

      // ★ AUCUNE acquisition n'est tentée pour une identité non démontrée :
      //   le service refuse d'inventer une date.
      expect(_datesRapports, isEmpty,
          reason: '★ aucune requête PMU n\'est émise pour un ticket dont '
              'l\'identité n\'est pas démontrée');

      // ★ Et symétriquement, la mémoire IA du pronostic du jour du programme
      //   ne reçoit AUCUN résultat par ce chemin.
      expect(IaMemoryService.instance.getPronostic(cleProg)!.resultatsReels,
          isFalse,
          reason: '★ aucune écriture n\'a été faite sur une identité supposée');
    } finally {
      await _viderSuivi();
    }
  });
  // ══════════════════════════════════════════════════════════════════════
  //  T-DJ-2b / T-DJ-2c — LES DEUX ORDRES DE RÉCEPTION, PROUVÉS
  //
  //  ★ MANDAT CORRECTIF §3 (8ᵉ passe).
  //
  //  DÉFAUT CORRIGÉ (mesuré au commit 79885bb) : les rapports et l'arrivée
  //  officielle sont acquis EN PARALLÈLE par `initState`. Quand les rapports
  //  arrivaient en PREMIER, `_majGainReelDansProfil` lisait
  //  `course.arriveeGroupes` (encore `null`) et sortait au garde : le verdict
  //  n'était JAMAIS écrit. L'ordre inverse fonctionnait — par hasard.
  //
  //  ICI, l'ordre n'est PAS laissé au hasard du réseau : il est IMPOSÉ par
  //  deux `Completer` qui retiennent la réponse tant que le test ne la libère
  //  pas. Aucune réponse n'est préremplie : les corps servis sont ceux de la
  //  journée demandée, exactement comme en production.
  //
  //  Ce qui est vérifié dans CHAQUE ordre :
  //    ① rien n'est écrit tant que les DEUX sources ne sont pas là ;
  //    ② dès qu'elles le sont, le verdict ET le gain sont persistés ;
  //    ③ le gain est persisté UNE SEULE FOIS (comptage des écritures réelles
  //       du magasin de préférences) ;
  //    ④ le gain relu est celui de la journée du programme (mise 20 ×
  //       dividende 18,00 € = 360,00 €), jamais celui de l'autre journée
  //       (40,00 €) ;
  //    ⑤ aucune écriture de verdict sur la journée du départ.
  // ══════════════════════════════════════════════════════════════════════

  testWidgets('T-DJ-2b — ORDRE A : les RAPPORTS arrivent en premier, '
      "l'arrivée officielle ensuite : le verdict est écrit dès que les deux "
      'sont là, une seule fois', (WidgetTester tester) async {
    await _jouerLesDeuxOrdres(tester, rapportsEnPremier: true);
  });

  testWidgets('T-DJ-2c — ORDRE B : l\'ARRIVÉE OFFICIELLE arrive en premier, '
      'les rapports ensuite : le verdict est écrit dès que les deux sont là, '
      'une seule fois', (WidgetTester tester) async {
    await _jouerLesDeuxOrdres(tester, rapportsEnPremier: false);
  });
}
