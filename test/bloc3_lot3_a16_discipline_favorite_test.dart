// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 3 — A16 : DISCIPLINE FAVORITE + PROTECTION CONTRE LES DOUBLES
//                            COMPTAGES
// ═══════════════════════════════════════════════════════════════════════════
//
//  ── LES DEUX DÉFAUTS MESURÉS AVANT CORRECTIF ──────────────────────────────
//  D1  `IaUserPrefsService.analyserDepuisParis()` (ia_user_prefs_service.dart)
//      déclarait `final freqDisc = <String, int>{};`, la passait à
//      `IaUserPrefs(frequenceDiscipline: freqDisc)` … et NE L'ALIMENTAIT
//      JAMAIS. `IaUserPrefs.disciplineFavorite` rendait donc `''` en
//      permanence (l.61 : « si map vide → '' »), quels que soient les paris.
//      `TrackedCourse` ne porte AUCUN champ `discipline` (vérifié) : la seule
//      source légitime est le PRONOSTIC lié au ticket (`IaPronostic.discipline`,
//      ia_memory_models.dart:290), lu via `IaMemoryService.getPronostic()`
//      (ia_memory_service.dart:9640) sur la clé `iaMemKey`, à défaut `key`.
//  D2  La boucle comptait CHAQUE élément de la liste reçue, sans identité
//      d'événement : deux entrées désignant la MÊME course (relecture,
//      doublon de `trackedCourses`) gonflaient la fréquence — donc la
//      préférence — par un artefact de lecture.
//
//  ── CE QUI EST PROUVÉ (témoins) ───────────────────────────────────────────
//  T1  la discipline est RÉELLEMENT alimentée depuis le pronostic lié ;
//      `disciplineFavorite` est non vide et ÉGALE à la discipline majoritaire ;
//  T2  un même ÉVÉNEMENT relu deux fois ne compte qu'UNE fois
//      (`doublonsIgnores == 1`, fréquence identique à un seul passage) — et la
//      nuisance ne se limite pas à la discipline : `typeFavori` n'est pas
//      gonflé non plus ;
//  T3  CONTRE-ÉPREUVE : deux clés DISTINCTES de même discipline donnent bien
//      une fréquence de 2 → le dédoublonnage ne supprime pas les événements
//      réellement distincts (le contrôle est discriminant) ;
//  T4  un pronostic ABSENT ne fabrique AUCUNE discipline (« Plat »/« Trot »
//      inventés interdits) : `disciplinesNonResolues == 1`, `frequenceDiscipline`
//      inchangée ; le pari reste compté pour type/hippodrome (on ne cache pas
//      un pari réel) ;
//  T5  la discipline favorite est PERSISTÉE dans `ia_user_prefs_v1` et relue
//      par `IaUserPrefs.fromJson` (elle survit à un redémarrage) ;
//  T6  NON-RÉGRESSION : `typeFavori`, `hippodromeFavori`, `miseHabituelle`,
//      `heureFavorite` inchangés sur le même jeu de tickets.
//
//  ── CE QUI N'EST PAS TOUCHÉ ───────────────────────────────────────────────
//  Aucun seuil, aucun poids, aucune règle métier, aucun moteur IA
//  (`ia_pronostic_engine.dart` GELÉ). Le correctif corrige un COMPTAGE.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/arrivee_officielle_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/elo_service.dart';
import 'package:pronostic_hippique/services/ia_archive_service.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_user_prefs_service.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';

import 'support/double_canal_file_notifs.dart';

// ── Clés de stockage réelles ─────────────────────────────────────────────────
const String kPrefsKey = 'ia_user_prefs_v1';

/// État « préférences vides » : c'est ce que la production écrit avant tout
/// pari. Le semer garantit que `IaUserPrefsService.init()` repart d'un état
/// neutre (le singleton survit entre les tests, seul le disque est refait).
const String kPrefsVides =
    '{"parType":{},"hippodrome":{},"mises":[],"discipline":{},"heure":{}}';

// ───────────────────────────────────────────────────────────────────────────
//  Jumeau du constructeur réel `IaPronostic` (mêmes champs requis que la
//  fabrique du test A14 et que `a4_lot1_analyse_nonregression_test.dart`).
//  Seuls `courseKey` et `discipline` varient : c'est ce qui est éprouvé.
// ───────────────────────────────────────────────────────────────────────────
IaPronostic _pronostic(String courseKey, String discipline) {
  final DateTime jour = DateTime(2026, 11, 15);
  return IaPronostic(
    courseKey: courseKey,
    nomCourse: 'PRIX A16 $courseKey',
    hippodrome: 'Vincennes',
    discipline: discipline,
    datePronostic: jour,
    scoresIA: <String, double>{'1': 81.0, '2': 71.0, '3': 61.0},
    scoresCriteres: <String, ScoresCriteres>{
      '1': ScoresCriteres(
        forme: 70.0, gains: 65.0, record: 68.0, cote: 55.0, constance: 62.0,
        victoires: 60.0, discipline: 66.0, distSpec: 58.0, jockey: 64.0,
        repos: 70.0, hippo: 68.0, entraineur: 66.0, elo: 62.0, terrain: 64.0,
        divergence: 60.0, poidsRel: 66.0, progression: 63.0, mouvCote: 61.0,
        placeDepart: 59.0,
      ),
      '2': ScoresCriteres(
        forme: 60.0, gains: 58.0, record: 62.0, cote: 50.0, constance: 56.0,
        victoires: 54.0, discipline: 60.0, distSpec: 52.0, jockey: 58.0,
        repos: 64.0, hippo: 62.0, entraineur: 60.0, elo: 56.0, terrain: 58.0,
        divergence: 54.0, poidsRel: 50.0, progression: 57.0, mouvCote: 55.0,
        placeDepart: 53.0,
      ),
      '3': ScoresCriteres(
        forme: 52.0, gains: 50.0, record: 54.0, cote: 44.0, constance: 48.0,
        victoires: 46.0, discipline: 52.0, distSpec: 44.0, jockey: 50.0,
        repos: 56.0, hippo: 54.0, entraineur: 52.0, elo: 48.0, terrain: 50.0,
        divergence: 46.0, poidsRel: 52.0, progression: 49.0, mouvCote: 47.0,
        placeDepart: 45.0,
      ),
    },
    varianceScores: 42.0,
    arriveeReelle: const <int>[1, 2, 3, 4, 5],
    dateResultat: jour,
    resultatsReels: true,
    rangFavoriIaDansArrivee: 1,
    nbTop3DansArriveeReelle: 3,
    nbTop5DansArriveeReelle: 3,
    scorePerformance: 85.0,
    diagnosticApprentissage: 'Résultat officiel enregistré',
    confiancePredite: 71.5,
    typePariConseille: 'Simple Gagnant',
    tauxReussiteAuMoment: 42.5,
    precisionIA: 64.25,
    favoriIaNom: 'CHEVAL 1',
    coteFavoriPmu: 2.8,
    cotesPmuParNumero: const <String, double>{'1': 2.8, '2': 5.4, '3': 9.1},
  );
}

/// Ticket réel de production. `storageKey` porte l'identité d'ÉVÉNEMENT qui
/// sert au dédoublonnage ; `iaMemKey` porte la clé du pronostic lié.
TrackedCourse _ticket({
  required int numCourse,
  required String storageKey,
  required String? iaMemKey,
  String typePari = 'Simple Gagnant',
  String hippodrome = 'Vincennes',
  double mise = 10.0,
  int heure = 14,
}) {
  return TrackedCourse(
    numReunion: 1,
    numCourse: numCourse,
    nomCourse: 'PRIX A16 N°$numCourse',
    hippodrome: hippodrome,
    heureDepart: DateTime(2026, 11, 15, heure, 15),
    jourProgramme: '15112026',
    storageKey: storageKey,
    iaMemKey: iaMemKey,
    typePari: typePari,
    miseEngagee: mise,
    numerosJoues: const <int>[1],
  );
}

/// Remise à zéro du stockage et des singletons (même bloc que le harnais A14
/// et que `a0_07_p6_p7_ia_performance_fonctionnel_test.dart`), puis semis des
/// pronostics au format RÉEL `ia_pronostics_v2` (`IaPronostic.toJson()`).
Future<void> _preparer(List<IaPronostic> pronostics) async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    'ia_pronostics_v2': pronostics
        .map((IaPronostic p) => json.encode(p.toJson()))
        .toList(growable: false),
    kPrefsKey: kPrefsVides,
  });
  SharedPreferences.resetStatic();

  installerDoubleCanalFileNotifs(null);
  AlertService.instance.reinitialiserChaineFilePourTest();
  ZoneTurfService.viderCachePourResetComplet();
  DataRefreshService.instance.viderMemoirePourResetComplet();
  IaArchiveService.instance.oublierChargementPourTest();
  ArriveeOfficielleService.instance.viderMemoireSeulement();
  await ArriveeOfficielleService.instance.charger();
  await EloService.instance.reinitialiser();
  await IaMemoryService.instance.recharger();

  // Le singleton `IaUserPrefsService` survit aux tests : `init()` relit
  // l'état vide semé ci-dessus, ce qui remet `_prefs` à zéro.
  await IaUserPrefsService.init();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('BLOC 3 / LOT 3 — A16 : discipline favorite et dédoublonnage', () {
    test('T1 — frequenceDiscipline alimentée depuis le pronostic lié ; '
        'disciplineFavorite = discipline majoritaire', () async {
      await _preparer(<IaPronostic>[
        _pronostic('R1C1_15112026', 'Trot Attelé'),
        _pronostic('R1C2_15112026', 'Plat'),
        _pronostic('R1C3_15112026', 'Trot Attelé'),
      ]);

      final List<TrackedCourse> tickets = <TrackedCourse>[
        _ticket(numCourse: 1, storageKey: 'R1C1_15112026_S', iaMemKey: 'R1C1_15112026'),
        _ticket(numCourse: 2, storageKey: 'R1C2_15112026_S', iaMemKey: 'R1C2_15112026'),
        _ticket(numCourse: 3, storageKey: 'R1C3_15112026_S', iaMemKey: 'R1C3_15112026'),
      ];

      await IaUserPrefsService.instance.analyserDepuisParis(tickets);

      final IaUserPrefs p = IaUserPrefsService.instance.prefs;
      debugPrint('[A16-T1] frequenceDiscipline=${p.frequenceDiscipline} '
          'disciplineFavorite="${p.disciplineFavorite}" '
          'doublons=${IaUserPrefsService.instance.doublonsIgnores} '
          'nonResolues=${IaUserPrefsService.instance.disciplinesNonResolues}');

      // ★ D1 : la map n'est plus vide — elle porte les disciplines RÉELLES.
      expect(p.frequenceDiscipline, isNotEmpty,
          reason: 'A16-D1 : freqDisc était toujours vide avant correctif');
      expect(p.frequenceDiscipline['Trot Attelé'], 2);
      expect(p.frequenceDiscipline['Plat'], 1);
      expect(p.disciplineFavorite, 'Trot Attelé');
      expect(IaUserPrefsService.instance.doublonsIgnores, 0);
      expect(IaUserPrefsService.instance.disciplinesNonResolues, 0);
    });

    test('T2 — un même événement relu deux fois ne compte qu\'une fois', () async {
      await _preparer(<IaPronostic>[
        _pronostic('R1C1_15112026', 'Trot Attelé'),
      ]);

      final TrackedCourse t = _ticket(
          numCourse: 1, storageKey: 'R1C1_15112026_S', iaMemKey: 'R1C1_15112026');

      await IaUserPrefsService.instance.analyserDepuisParis(<TrackedCourse>[t]);
      final Map<String, int> freq1 = Map<String, int>.from(
          IaUserPrefsService.instance.prefs.frequenceDiscipline);
      final String favori1 = IaUserPrefsService.instance.prefs.typeFavori;
      final int doublons1 = IaUserPrefsService.instance.doublonsIgnores;

      // ★ Deuxième lecture du MÊME événement (même storageKey).
      await IaUserPrefsService.instance
          .analyserDepuisParis(<TrackedCourse>[t, t]);

      final Map<String, int> freq2 = Map<String, int>.from(
          IaUserPrefsService.instance.prefs.frequenceDiscipline);
      final String favori2 = IaUserPrefsService.instance.prefs.typeFavori;
      final int doublons2 = IaUserPrefsService.instance.doublonsIgnores;

      debugPrint('[A16-T2] freq1=$freq1 freq2=$freq2 '
          'doublons1=$doublons1 doublons2=$doublons2');

      // ★ Le doublon est IGNORÉ : la fréquence est celle d'UN seul pari.
      expect(freq2['Trot Attelé'], 1,
          reason: 'un même événement ne doit compter qu\'une fois');
      expect(freq2, equals(freq1));
      expect(doublons2, 1, reason: 'le doublon ignoré doit être COMPTÉ');
      expect(doublons1, 0);
      expect(favori2, favori1);
      expect(favori2, 'Simple Gagnant');
    });

    test('T3 — contre-épreuve : deux clés DISTINCTES de même discipline '
        'donnent bien une fréquence de 2', () async {
      await _preparer(<IaPronostic>[
        _pronostic('R1C1_15112026', 'Trot Attelé'),
        _pronostic('R1C2_15112026', 'Trot Attelé'),
      ]);

      await IaUserPrefsService.instance.analyserDepuisParis(<TrackedCourse>[
        _ticket(numCourse: 1, storageKey: 'R1C1_15112026_S', iaMemKey: 'R1C1_15112026'),
        _ticket(numCourse: 2, storageKey: 'R1C2_15112026_S', iaMemKey: 'R1C2_15112026'),
      ]);

      final IaUserPrefs p = IaUserPrefsService.instance.prefs;
      debugPrint('[A16-T3] frequenceDiscipline=${p.frequenceDiscipline} '
          'doublons=${IaUserPrefsService.instance.doublonsIgnores}');

      // ★ Le dédoublonnage ne supprime pas les événements réellement distincts.
      expect(p.frequenceDiscipline['Trot Attelé'], 2);
      expect(IaUserPrefsService.instance.doublonsIgnores, 0);
      expect(p.disciplineFavorite, 'Trot Attelé');
    });

    test('T4 — pronostic absent : aucune discipline inventée, le pari reste '
        'compté pour type et hippodrome', () async {
      await _preparer(<IaPronostic>[
        _pronostic('R1C1_15112026', 'Trot Attelé'),
      ]);

      await IaUserPrefsService.instance.analyserDepuisParis(<TrackedCourse>[
        _ticket(numCourse: 1, storageKey: 'R1C1_15112026_S', iaMemKey: 'R1C1_15112026'),
        // ★ Aucun pronostic lié : la clé ne correspond à rien.
        _ticket(
            numCourse: 9,
            storageKey: 'R9C9_15112026_S',
            iaMemKey: 'R9C9_15112026',
            hippodrome: 'Deauville',
            mise: 30.0,
            heure: 16),
      ]);

      final IaUserPrefs p = IaUserPrefsService.instance.prefs;
      debugPrint('[A16-T4] frequenceDiscipline=${p.frequenceDiscipline} '
          'nonResolues=${IaUserPrefsService.instance.disciplinesNonResolues} '
          'freqType=${p.frequenceParType} freqHippo=${p.frequenceHippodrome}');

      expect(IaUserPrefsService.instance.disciplinesNonResolues, 1);
      // ★ Seule la discipline ÉTABLIE est présente — rien n'est fabriqué.
      expect(p.frequenceDiscipline, equals(<String, int>{'Trot Attelé': 1}));
      expect(p.frequenceDiscipline.containsKey('Plat'), isFalse);
      expect(p.disciplineFavorite, 'Trot Attelé');
      // ★ Le pari sans pronostic n'est pas caché : il compte toujours.
      expect(p.frequenceHippodrome['Deauville'], 1);
      expect(p.frequenceParType['Simple Gagnant'], 2);
    });

    test('T5 — la discipline favorite est persistée dans ia_user_prefs_v1 '
        'et relue par IaUserPrefs.fromJson', () async {
      await _preparer(<IaPronostic>[
        _pronostic('R1C1_15112026', 'Plat'),
        _pronostic('R1C2_15112026', 'Plat'),
        _pronostic('R1C3_15112026', 'Trot Attelé'),
      ]);

      await IaUserPrefsService.instance.analyserDepuisParis(<TrackedCourse>[
        _ticket(numCourse: 1, storageKey: 'R1C1_15112026_S', iaMemKey: 'R1C1_15112026'),
        _ticket(numCourse: 2, storageKey: 'R1C2_15112026_S', iaMemKey: 'R1C2_15112026'),
        _ticket(numCourse: 3, storageKey: 'R1C3_15112026_S', iaMemKey: 'R1C3_15112026'),
      ]);

      final SharedPreferences sp = await SharedPreferences.getInstance();
      final String? brut = sp.getString(kPrefsKey);
      debugPrint('[A16-T5] brut=$brut');
      expect(brut, isNotNull);

      final IaUserPrefs relu =
          IaUserPrefs.fromJson(jsonDecode(brut!) as Map<String, dynamic>);
      expect(relu.disciplineFavorite, 'Plat',
          reason: 'la discipline favorite doit survivre à un redémarrage');
      expect(relu.frequenceDiscipline['Plat'], 2);
      expect(relu.frequenceDiscipline['Trot Attelé'], 1);
    });

    test('T6 — non-régression : typeFavori, hippodromeFavori, miseHabituelle '
        'et heureFavorite inchangés', () async {
      await _preparer(<IaPronostic>[
        _pronostic('R1C1_15112026', 'Trot Attelé'),
        _pronostic('R1C2_15112026', 'Trot Attelé'),
        _pronostic('R1C3_15112026', 'Plat'),
      ]);

      await IaUserPrefsService.instance.analyserDepuisParis(<TrackedCourse>[
        _ticket(
            numCourse: 1,
            storageKey: 'R1C1_15112026_S',
            iaMemKey: 'R1C1_15112026',
            typePari: 'Quinté+',
            hippodrome: 'Vincennes',
            mise: 20.0,
            heure: 13),
        _ticket(
            numCourse: 2,
            storageKey: 'R1C2_15112026_S',
            iaMemKey: 'R1C2_15112026',
            typePari: 'Quinté+',
            hippodrome: 'Vincennes',
            mise: 20.0,
            heure: 13),
        _ticket(
            numCourse: 3,
            storageKey: 'R1C3_15112026_S',
            iaMemKey: 'R1C3_15112026',
            typePari: 'Simple Gagnant',
            hippodrome: 'Deauville',
            mise: 20.0,
            heure: 15),
      ]);

      final IaUserPrefs p = IaUserPrefsService.instance.prefs;
      debugPrint('[A16-T6] typeFavori=${p.typeFavori} '
          'hippo=${p.hippodromeFavori} mise=${p.miseHabituelle} '
          'heure=${p.frequenceHeure}');

      expect(p.typeFavori, 'Quinté+');
      expect(p.hippodromeFavori, 'Vincennes');
      expect(p.miseHabituelle, 20.0);
      expect(p.frequenceHeure[13], 2);
      expect(p.frequenceHeure[15], 1);
      // ★ et la discipline reste cohérente avec le même jeu.
      expect(p.disciplineFavorite, 'Trot Attelé');
      expect(p.frequenceDiscipline['Trot Attelé'], 2);
      expect(p.frequenceDiscipline['Plat'], 1);
    });

    // ═════════════════════════════════════════════════════════════════════
    //  T7 — RÉGRESSION MESURÉE PAR LA SUITE GLOBALE (correctif du dédoublonnage)
    //
    //  DÉFAUT MESURÉ (suite globale sur 8ee9fe1) : deux témoins historiques,
    //  `v23_b5c_reset_user_prefs_test.V23-3` (attendu `['Tiercé']`, obtenu
    //  `[]`) et `e4_b4_arb30_ecritures_concurrentes_test.E7` (attendu
    //  `{'Quinté+': 2}`, obtenu `{}`), sont tombés parce que le dédoublonnage
    //  d'A16 lisait `tc.storageKey` / `tc.key` en duck-typing NU : sur un objet
    //  qui n'expose pas ces champs, l'accès LÈVE, le `catch (_)` englobant
    //  avale l'exception et l'ENTRÉE ENTIÈRE EST ÉCARTÉE — alors qu'A16 avait
    //  écrit « une entrée SANS clé identifiable est comptée ».
    //
    //  CE TÉMOIN FIXE L'INVARIANT : un objet sans identité lisible est COMPTÉ
    //  (type, hippodrome, mise, heure), et n'est simplement pas dédoublonné ;
    //  seuls les doublons d'identité RÉELLEMENT identique sont ignorés.
    // ═════════════════════════════════════════════════════════════════════
    test(
        'T7 — un ticket SANS champ identité lisible reste COMPTÉ (aucune '
        'entrée perdue : la lecture d\'identité est tolérante)', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        kPrefsKey: kPrefsVides,
      });
      await IaUserPrefsService.init();

      //  Objet de forme réduite : NI `storageKey` NI `key`. C'est exactement
      //  la forme des doublures `_FauxTracked` (V23-3) et `_FauxPari` (E7).
      await IaUserPrefsService.instance.analyserDepuisParis(<dynamic>[
        _TicketSansIdentite('Tiercé', 'AUTRE-HIPPODROME', 7.0,
            DateTime(2026, 6, 1, 16)),
        _TicketSansIdentite('Quinté+', 'Vincennes', 5.0,
            DateTime(2026, 6, 1, 13)),
        _TicketSansIdentite('Quinté+', 'Vincennes', 5.0,
            DateTime(2026, 6, 1, 13)),
      ]);

      final IaUserPrefs p = IaUserPrefsService.instance.prefs;
      // ignore: avoid_print
      print('[A16-T7] parType=${p.frequenceParType} '
          'hippo=${p.frequenceHippodrome} mises=${p.miseHabituelle}');

      // ★ AVANT correctif : `frequenceParType` restait VIDE (toutes les
      //   entrées étaient perdues par l'exception). Après : chaque entrée
      //   sans identité est comptée, sans dédoublonnage.
      expect(p.frequenceParType['Tiercé'], 1,
          reason: '★ une entrée sans identité n\'est jamais perdue');
      expect(p.frequenceParType['Quinté+'], 2,
          reason: '★ sans identité, AUCUN dédoublonnage : les deux entrées '
              'comptent — c\'est le sens écrit par A16');
      expect(p.frequenceHippodrome['Vincennes'], 2);
      expect(p.frequenceHippodrome['AUTRE-HIPPODROME'], 1);
      expect(p.frequenceHeure[13], 2);
      expect(p.frequenceHeure[16], 1);
      //  Le dédoublonnage d'identités RÉELLES reste actif (contrôle positif).
      expect(IaUserPrefsService.instance.doublonsIgnores, 0,
          reason: 'aucune identité lisible ⇒ aucun doublon à ignorer');
    });
  });
}

/// Ticket de forme RÉDUITE : aucun champ `storageKey`, aucun champ `key`.
/// C'est la forme qu'exposent les doublures historiques des témoins V23-3
/// et E7 ; elle sert à prouver que l'absence d'identité ne perd pas l'entrée.
class _TicketSansIdentite {
  _TicketSansIdentite(
      this.typePari, this.hippodrome, this.miseEngagee, this.heureDepart);
  final String typePari;
  final String hippodrome;
  final double miseEngagee;
  final DateTime heureDepart;
}
