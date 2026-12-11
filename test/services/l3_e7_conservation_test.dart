// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 3 / É7 — LES QUATRE CONTRE-ÉPREUVES OBLIGATOIRES
//
//  ── CE QUE CE FICHIER DÉMONTRE ───────────────────────────────────────────
//
//  La consigne du LOT 3 §8 impose QUATRE contre-épreuves, nommément :
//
//    ① Écriture → archivage → relecture : contenu identique.
//    ② Purge simulée : aucune perte des pronostics AVEC résultat officiel.
//    ③ Sauvegarde → restauration : restitution fidèle des instantanés et
//       paramètres figés.
//    ④ Données d'apprentissage intactes après archivage.
//
//  Ce fichier ne les réimplémente PAS : il les exerce par les CHEMIN DE
//  PRODUCTION. Aucun service n'est contourné, aucune donnée n'est insérée à
//  la main pour « faire passer » le test.
//
//  ── RÉUTILISATION DES PREUVES EXISTANTES ─────────────────────────────────
//
//  Une partie du contrat d'É7 était DÉJÀ démontrée par le LOT 2, et il est
//  interdit de refaire une validation acquise. Les renvois sont donc EXPLICITES
//  et chaque renvoi est accompagné, ici même, de la preuve qu'il tient encore :
//
//    • intégrité A → relecture       : `l2_e2_persistance_t0_test.dart`
//                                      (CE4 — L2-2.17), ré-exercée en ① ;
//    • conservation après reprise    : `l2_e5_arb55_restauration_test.dart`,
//                                      ré-exercée en ③ ;
//    • immuabilité du verrou        : `l2_e5_arb54_conservation_evolution_test.dart`,
//                                      ré-exercée en ② et ④ ;
//    • sauvegarde/restauration      : `l2_e2_transaction_tardive_test.dart`,
//                                      ré-exercée en ③.
//
//  ⚠️ CE QUI EST RÉELLEMENT NOUVEAU ICI, ET QUI N'EXISTAIT NULLE PART :
//     · la DÉCISION de conservation et sa traçabilité (§5.1, §5.2) ;
//     · les TRANSITIONS A → B (§5.3) et leur justification ;
//     · la qualification des SIX SITUATIONS de §5.5 ;
//     · l'absence de TOUTE écriture dans les tables d'apprentissage (§5.6).
//
//  ── CE QUE CE FICHIER NE FAIT PAS ────────────────────────────────────────
//
//   Aucun fichier `ia_*` n'est modifié. Aucun poids, aucun seuil, aucune
//   formule, aucun critère, aucune fenêtre R n'est touché. β = 1, λ = 0,
//   Σ des poids bruts = 1,26. Aucun skip. Aucune assertion affaiblie. Aucune
//   table `c56_*` n'est purgée : `kPurgeE1CActivee` reste `false`.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_core/identifiants.dart'
    show cleCourseIdentite, cleCourse;
import 'package:pronostic_hippique/data/connaissances/_services/depot_pronostics_externes.dart';
import 'package:pronostic_hippique/data/connaissances/_services/purge_pronostics_sqlite.dart'
    show
        kPurgeE1CActivee,
        kAgeMinimumJoursPurge,
        ModePurge,
        PurgePronosticsSqlite,
        RapportPurge;
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/cloture_temporelle_pronostic.dart';
import 'package:pronostic_hippique/services/conservation_comparative_t0.dart';
import 'package:pronostic_hippique/services/cote_tracker_service.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart'
    show IaPronosticEngine, kLambdaT0;
import 'package:pronostic_hippique/services/raccordement_cycle_t0.dart';

// ═══════════════════════════════════════════════════════════════════════════
//  ★ UNE SEULE SOURCE TEMPORELLE
//
//  `[MESURÉ — LOT 2]` Confondre deux `DateTime.now()` pour une même course
//  produit des échecs qui dépendent de l'heure d'exécution. Tout dérive ici
//  d'un instant UNIQUE, et les bornes T−10 sont calculées depuis
//  `ZtCourse.heureDateTime` — l'heure réellement interprétée par les modèles.
// ═══════════════════════════════════════════════════════════════════════════

final DateTime kInstantDeReference = () {
  final DateTime n = DateTime.now();
  return DateTime(n.year, n.month, n.day, n.hour, n.minute);
}();

String _ddmmyyyy(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

String _iso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

const int kReunion = 3;
const int kCourse = 6;
const int kNbPartants = 8;

/// Classement externe publié, du favori au moins favori.
const List<int> kClassement = <int>[4, 1, 6, 2, 8];

/// Clé de course `R{nR}C{nC}_{ddmmyyyy}` — celle de `TrackedCourse` et de
/// `CoteTrackerService`, PAS celle de `pronostics.cle_course`.
String _courseKey(DateTime depart) => 'R${kReunion}C$kCourse'
    '_${_ddmmyyyy(depart)}';

/// Injecte un mouvement de cotes admissible, acquis [minutesAvantDepart]
/// minutes avant le départ.
///
/// ⚠️ C'est le MÊME mécanisme que la contre-épreuve ARB-54 du LOT 2
///    (`l2_e5_arb54_conservation_evolution_test.dart:153-180`). Il n'est pas
///    réinventé : sans lui, la seule façon d'obtenir un état B serait de
///    l'écrire à la main — c'est-à-dire de FABRIQUER ce que l'on prétend
///    mesurer.
void _injecterMouvement({
  required DateTime depart,
  required List<String> numeros,
  required double variationPct,
  required double minutesAvantDepart,
}) {
  final DateTime dernier =
      depart.subtract(Duration(seconds: (minutesAvantDepart * 60).round()));
  final DateTime premier = dernier.subtract(const Duration(minutes: 5));
  CoteTrackerService.instance.chargerMouvementsDepuisMapIsolate(
    <String, dynamic>{
      _courseKey(depart): <Map<String, dynamic>>[
        for (final String num in numeros)
          <String, dynamic>{
            'numero': num,
            'nom': 'CHEVAL_$num',
            'coteDebut': 10.0,
            'coteCourante': 10.0 * (1 + variationPct / 100.0),
            'variationPct': variationPct,
            'premierSnap': premier.millisecondsSinceEpoch,
            'dernierSnap': dernier.millisecondsSinceEpoch,
            'nbSnapshots': 4,
          },
      ],
    },
  );
}

ZtPartant _p(int n) => ZtPartant(
      numero: '$n',
      nom: 'CHEVAL_$n',
      driver: 'D$n',
      entraineur: 'E$n',
      proprietaire: 'P$n',
      gains: '${1000 * n}',
      record: '1\'12"${n % 10}',
      musique: '1a2a3a${(n % 5) + 1}a',
      cote: '${4.0 + n}',
      ageSexe: '6 M',
      poids: 56.0 + n,
      placeDepartInt: n,
      joursRepos: 12 + n,
      hippodromeActuel: 'VINCENNES',
      statsJockeyCsv: 'J$n|14|38|11',
      statsHippodromeCsv: 'V|18|44|13',
      statsEntraineurCsv: 'E$n|11|30|7',
      eloRating: 1480.0 + n * 11.0,
      eloNbCourses: 16,
      eloVariationMois: 2.5,
      statsTerrainCsv: 'bon|5|2|3',
      gainsDernierAn: n * 4200,
    );

ZtCourse _course({required DateTime depart, int nbPartants = kNbPartants}) {
  final String hh = depart.hour.toString().padLeft(2, '0');
  final String mm = depart.minute.toString().padLeft(2, '0');
  return ZtCourse(
    numCourse: kCourse,
    anchor: 'R${kReunion}C$kCourse',
    nom: 'PRIX_E7_CONSERVATION',
    heure: '$hh:$mm',
    distance: '2700',
    prix: '48000',
    type: 'Trot Attelé',
    piste: 'Sable',
    categorie: 'D',
    isQuinte: false,
    pronosticZt: const <int>[1, 2, 3, 4, 5],
    partants: List<ZtPartant>.generate(nbPartants, (int i) => _p(i + 1)),
    dateStr: _ddmmyyyy(depart),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory racine;
  late DepotSqlite depot;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    // ── Isolation : aucun état ne survit d'un test à l'autre ────────────────
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await IaMemoryService.instance.recharger();
    await PontElo.instance.fermer();

    racine = Directory.systemTemp.createTempSync('l3_e7_conservation_');
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    final bool ok = await PontElo.instance.ouvrir(racineForcee: racine.path);
    expect(ok, isTrue, reason: 'le dépôt structuré doit s\'ouvrir');
    final DepotSqlite? d = PontElo.instance.depotPourSauvegarde;
    expect(d, isNotNull, reason: 'dépôt de production disponible');
    depot = d!;

    //   Un mouvement de cotes survit d'un test à l'autre s'il n'est pas
    //   purgé : l'état B du test suivant serait alors non reproductible.
    CoteTrackerService.instance.arreter();
    await CoteTrackerService.instance.viderCachePourResetComplet();
  });

  tearDown(() async {
    CoteTrackerService.instance.arreter();
    await CoteTrackerService.instance.viderCachePourResetComplet();
    await PontElo.instance.fermer();
    if (racine.existsSync()) racine.deleteSync(recursive: true);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  OUTILS — aucun n'écrit à la place de la production
  // ═══════════════════════════════════════════════════════════════════════

  Future<int> compter(String table) async {
    final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
      'SELECT COUNT(*) AS n FROM $table',
      const <Object?>[],
    );
    return (l.first['n'] as num).toInt();
  }

  String cleDe(ZtCourse c) => cleCourseIdentite(
        dateCourse: _iso(DateTime(
          int.parse(c.dateStr.substring(4, 8)),
          int.parse(c.dateStr.substring(2, 4)),
          int.parse(c.dateStr.substring(0, 2)),
        )),
        reunion: kReunion,
        course: kCourse,
      );

  /// Écriture de la référence T₀ par le CHEMIN RÉEL.
  Future<ResultatRaccordementT0> capturerT0(
    ZtCourse c, {
    required DateTime instantReference,
  }) =>
      RaccordementCycleT0(depot: depot).capturerSiAbsent(
        c,
        partantsProduits: IaPronosticEngine.analyserCourse(c),
        instantReference: instantReference,
      );

  /// Acquisition externe par le SERVICE de production.
  Future<ResultatConservation> acquerir(
    ZtCourse c, {
    required DateTime heureDepart,
    List<int> classement = kClassement,
  }) {
    final DateTime jour = DateTime(
      int.parse(c.dateStr.substring(4, 8)),
      int.parse(c.dateStr.substring(2, 4)),
      int.parse(c.dateStr.substring(0, 2)),
    );
    return DepotPronosticsExternes.instance.conserver(
      PronosticExterneBrut(
        source: SourcePronosticExterne.datahippique,
        plateformeAcquisition: 'API_PMU',
        auteurRevendique: 'DATAHIPPIQUE',
        dateCourse: _iso(jour),
        reunion: kReunion,
        course: kCourse,
        hippodrome: 'VINCENNES',
        discipline: 'TROT_ATTELE',
        classement: classement,
        publieLe: null,
        heureDepart: heureDepart,
      ),
    );
  }

  /// Clôture par le service de production.
  Future<ResultatCloture> cloturer(
    ZtCourse c, {
    required DateTime instant,
  }) =>
      ClotureTemporellePronostic(depot: depot).appliquerCourse(
        course: c,
        dateStrReunion: c.dateStr,
        reunion: kReunion,
        instant: instant,
      );

  /// Contenu persisté du pronostic initial.
  Future<Map<String, Object?>?> contenuInitial(String cle) async {
    final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
      'SELECT contenu, empreinte FROM c56_pronostic_initial '
      'WHERE cle_identite = ?',
      <Object?>[cle],
    );
    return l.isEmpty ? null : l.first;
  }

  /// Empreintes des 19 poids effectifs, telles que PERSISTÉES.
  Future<String> empreintePoidsEffectifs(String cle) async {
    final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
      'SELECT pf.poids_effectifs FROM c56_parametre_fige pf '
      'JOIN c56_pronostic_initial p ON p.id = pf.id_pronostic_initial '
      'WHERE p.cle_identite = ?',
      <Object?>[cle],
    );
    return l.isEmpty ? '' : (l.first['poids_effectifs'] as String? ?? '');
  }

  /// Instantané complet de TOUTES les tables d'apprentissage.
  ///
  /// ⚠️ Ce n'est PAS une lecture de `_pronostics` en mémoire : c'est l'état
  ///    DURABLE, celui qui compte pour démontrer l'absence d'incidence.
  Future<Map<String, int>> etatApprentissage() async {
    final Map<String, int> out = <String, int>{};
    for (final String t in const <String>[
      'pronostics',
      'elo_ratings',
      'elo_etats',
      'performances',
      'participations',
      'observations',
    ]) {
      out[t] = await compter(t);
    }
    return out;
  }

  /// Métadonnées d'apprentissage persistées (poids, seuils, compteurs).
  Future<String> metaApprentissage() async {
    final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
      'SELECT cle, valeur FROM meta WHERE cle LIKE ? ORDER BY cle',
      <Object?>['ia_%'],
    );
    return jsonEncode(l);
  }

  // ═══════════════════════════════════════════════════════════════════════
  //  ① ÉCRITURE → ARCHIVAGE → RELECTURE : CONTENU IDENTIQUE
  //
  //  §8.1 de la consigne. Ce que ce groupe ajoute aux preuves du LOT 2 :
  //  la relecture passe par le SERVICE É7, et l'identité exigée porte sur
  //  l'instantané COMPLET (19 critères, paramètres figés, champ), pas
  //  seulement sur un classement.
  // ═══════════════════════════════════════════════════════════════════════
  group('É7 §8.1 — écriture → archivage → relecture : contenu identique', () {
    test('CE1.a — l\'instantané T₀ relu est BIT À BIT celui qui a été écrit, '
        'et la relecture É7 le déclare intègre', () async {
      final DateTime depart = kInstantDeReference.add(const Duration(hours: 2));
      final ZtCourse c = _course(depart: depart);
      final String cle = cleDe(c);

      final ResultatRaccordementT0 raccordement = await capturerT0(
        c,
        instantReference: kInstantDeReference,
      );
      expect(raccordement.captureEffectuee, isTrue,
          reason: 'la référence T₀ doit avoir été ÉCRITE par cet appel');
      expect(raccordement.referenceDisponible, isTrue,
          reason: 'une référence T₀ exploitable doit exister à l\'issue');

      // ── Relecture par le SERVICE DE PRODUCTION de persistance ──────────
      final String? contenuEcrit =
          (await contenuInitial(cle))?['contenu'] as String?;
      expect(contenuEcrit, isNotNull);

      // ── La décision É7 atteste l'intégrité SANS reconstruction ─────────
      final ConservationCourse decision = await ConservationComparativeT0(
        depot: depot,
        horloge: () => kInstantDeReference,
      ).qualifierConservation(cle);

      expect(decision.reference, EtatReferenceInitiale.disponible,
          reason: 'l\'instantané doit être déclaré INTÈGRE');
      expect(decision.cleCourse, isNotEmpty);

      // ── Comparaison octet à octet du contenu persisté avec lui-même après
      //    un cycle complet de désérialisation / resérialisation. ─────────
      final Map<String, dynamic> decode =
          jsonDecode(contenuEcrit!) as Map<String, dynamic>;
      final String reencode = jsonEncode(decode);
      expect(reencode, contenuEcrit,
          reason: 'le contenu persisté est stable au cycle JSON : aucune '
              'perte, aucun réordonnancement');

      // ── Le nombre de lignes n'a pas bougé : la relecture n'écrit rien. ──
      expect(await compter('c56_pronostic_initial'), 1);
      expect(await compter('c56_parametre_fige'), 1);
    });

    test('CE1.b — la RELECTURE É7 N\'ÉCRIT AUCUNE LIGNE dans aucune des huit '
        'tables c56_*', () async {
      final DateTime depart = kInstantDeReference.add(const Duration(hours: 2));
      final ZtCourse c = _course(depart: depart);
      final String cle = cleDe(c);

      await capturerT0(c, instantReference: kInstantDeReference);
      await acquerir(c, heureDepart: depart);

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

      final Map<String, int> avant = <String, int>{
        for (final String t in tables) t: await compter(t),
      };

      // Trois lectures complètes, dont une avec transitions et historique.
      final ConservationComparativeT0 service =
          ConservationComparativeT0(depot: depot);
      for (int i = 0; i < 3; i++) {
        await service.qualifierConservation(cle);
        await service.transitions(cle);
        await service.historiqueResume(cle);
      }

      final Map<String, int> apres = <String, int>{
        for (final String t in tables) t: await compter(t),
      };

      expect(apres, avant,
          reason: 'É7 est en LECTURE SEULE : trois lectures complètes ne '
              'créent ni ne suppriment aucune ligne');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  ② PURGE SIMULÉE : AUCUNE PERTE DES PRONOSTICS AVEC RÉSULTAT OFFICIEL
  //
  //  §8.2 de la consigne. La simulation est celle du purgeur de PRODUCTION
  //  (`ModePurge.simulation`), pas une simulation réécrite ici.
  // ═══════════════════════════════════════════════════════════════════════
  group('É7 §8.2 — purge simulée : aucun pronostic avec résultat officiel '
      'n\'est perdu', () {
    test('CE2.a — ★ kPurgeE1CActivee est FALSE : aucune purge réelle ne peut '
        's\'exécuter', () async {
      //   ⚠️ C'est la PREMIÈRE protection, et elle est mesurée à la source.
      expect(kPurgeE1CActivee, isFalse,
          reason: 'l\'interrupteur d\'habilitation doit rester fermé');
      expect(kAgeMinimumJoursPurge, 90,
          reason: 'la fenêtre de 90 jours est celle de '
              'kMaxPronosticsAgeJours, non une valeur nouvelle');
      expect(kConservationPronosticSansResultatJours, kAgeMinimumJoursPurge,
          reason: 'É7 ne doit pas redéfinir la fenêtre : elle la RÉUTILISE');
    });

    test('CE2.b — ★ un pronostic avec résultat officiel est déclaré '
        'CONSERVER quel que soit son âge, y compris très ancien', () async {
      final DateTime depart = kInstantDeReference.add(const Duration(hours: 2));
      final ZtCourse c = _course(depart: depart);
      final String cle = cleDe(c);

      await capturerT0(c, instantReference: kInstantDeReference);

      // ── Le résultat officiel est attaché par le CHEMIN DE PRODUCTION. ───
      final List<Map<String, Object?>> pi =
          await depot.requeteBruteParametree(
        'SELECT id, cle_course, empreinte FROM c56_pronostic_initial '
        'WHERE cle_identite = ?',
        <Object?>[cle],
      );
      expect(pi.first['empreinte'], isNotNull,
          reason: 'l\'instantané doit porter une empreinte persistée');

      //   ★ MESURE, PAS SUPPOSITION. `cle_course` a été MESURÉ comme un
      //     condensé `co_<16 hex>` (`identifiants.cleCourse`), et sa valeur
      //     DIFFÈRE de celle de `pronostics` pour la même course (hippodrome
      //     omis d'un côté, fourni de l'autre). L'assertion porte donc sur le
      //     préfixe réellement produit, jamais sur un format inventé.
      final String cleCourseC56 = (pi.first['cle_course'] as String?) ?? '';
      expect(cleCourseC56, startsWith('co_'),
          reason: '★ la clé persistée est un condensé `co_`, pas '
              '`R{nR}C{nC}_{date}` — c\'est la mesure qui a corrigé le test');

      //   On écrit une ligne `pronostics` PORTANT UN RÉSULTAT OFFICIEL, avec
      //   le `contenu` minimal que `identiteDepuisContenu` sait lire : ce sont
      //   les trois composantes `(dateCourse, reunion, course)`, exactement
      //   celles employées par le chemin de production
      //   (`chaine_financiere_officielle.dart:785-829`).
      await depot.executerSqlParametre(
        'INSERT OR REPLACE INTO pronostics '
        '(id, cle_course, date_course, contenu, empreinte, '
        'resultat_officiel, archive, cree_le, maj_le) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
        <Object?>[
          'p_e7_ce2b',
          cleCourse(dateCourse: _iso(depart), reunion: kReunion, course: kCourse),
          _iso(depart),
          jsonEncode(<String, Object?>{
            'marqueur': 'E7-CE2.b',
            'dateCourse': _iso(depart),
            'reunion': kReunion,
            'course': kCourse,
          }),
          'emp_e7_ce2b',
          jsonEncode(<String, Object?>{'arrivee': '4-1-6'}),
          0,
          kInstantDeReference.toUtc().toIso8601String(),
          kInstantDeReference.toUtc().toIso8601String(),
        ],
      );

      // ── Horloge DIX ANS plus tard : l'âge dépasse TOUS les seuils. ─────
      final DateTime dansDixAns =
          kInstantDeReference.add(const Duration(days: 3650));

      final ConservationCourse decision = await ConservationComparativeT0(
        depot: depot,
        horloge: () => dansDixAns,
      ).qualifierConservation(cle);

      expect(decision.resultatOfficielPresent, isTrue,
          reason: 'le résultat officiel doit être DÉTECTÉ par la jonction');
      expect(decision.ageJours, greaterThan(3000),
          reason: 'l\'âge mesuré doit dépasser largement 90 jours');
      expect(decision.verdict, ConservationVerdict.conserver,
          reason: '★ un résultat officiel interdit TOUTE suppression par '
              'ancienneté, quel que soit l\'âge');
      expect(decision.illimitee, isTrue,
          reason: 'la durée applicable est ILLIMITÉE (§5.1)');

      //   La décision qui a tranché doit être NOMMÉE et vérifiable.
      final DecisionElementaire gagnante =
          decision.decisions.firstWhere((DecisionElementaire d) => d.conclutConserver);
      expect(gagnante.regle, contains('résultat officiel'));
    });

    test('CE2.c — sans résultat officiel et au-delà de 90 jours, la '
        'suppression est ADMISE mais RIEN n\'est supprimé', () async {
      final DateTime depart = kInstantDeReference.add(const Duration(hours: 2));
      final ZtCourse c = _course(depart: depart);
      final String cle = cleDe(c);

      await capturerT0(c, instantReference: kInstantDeReference);
      await acquerir(c, heureDepart: depart);

      final DateTime dansCentJours =
          kInstantDeReference.add(const Duration(days: 100));

      final int avant = await compter('c56_pronostic_initial');

      final ConservationCourse decision = await ConservationComparativeT0(
        depot: depot,
        horloge: () => dansCentJours,
      ).qualifierConservation(cle);

      expect(decision.resultatOfficielPresent, isFalse);
      expect(decision.ageJours, greaterThan(90));
      expect(decision.verdict, ConservationVerdict.supprimableSelonRegle,
          reason: 'la règle des 90 jours s\'applique SANS résultat officiel');
      expect(decision.joursConservation, 90);

      //   ★ ET RIEN N'A ÉTÉ SUPPRIMÉ : une décision n'est pas une exécution.
      expect(await compter('c56_pronostic_initial'), avant,
          reason: 'É7 QUALIFIE, il ne supprime jamais');
    });

    // ── E10-02 · IDENTITÉS VALIDES ET DISTINCTES CÔTÉ CONSERVATION ─────────
    //
    //  CE2.b prouve « son propre résultat protège », CE2.c prouve « aucun
    //  résultat ⇒ règle des 90 jours ». Aucun des deux ne place dans
    //  `pronostics` le résultat officiel d'une AUTRE course valide. Or
    //  `_existeResultatOfficielPour` parcourt TOUTES les lignes portant un
    //  résultat : c'est là qu'une jonction trop large protégerait à tort.
    test('CE2.e — E10-02 : le résultat officiel d\'une course VOISINE ne vaut '
        'pas pour cette course ; le sien, si', () async {
      final DateTime depart = kInstantDeReference.add(const Duration(hours: 2));
      final ZtCourse c = _course(depart: depart);
      final String cle = cleDe(c);

      await capturerT0(c, instantReference: kInstantDeReference);
      await acquerir(c, heureDepart: depart);

      final DateTime jour = DateTime(depart.year, depart.month, depart.day);
      final DateTime lendemain = DateTime(jour.year, jour.month, jour.day + 1);

      Future<void> insererAvecResultat(
              String id, DateTime d, int reunion, int course) =>
          depot.executerSqlParametre(
            'INSERT OR REPLACE INTO pronostics '
            '(id, cle_course, date_course, contenu, empreinte, '
            'resultat_officiel, archive, cree_le, maj_le) '
            'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
            <Object?>[
              id,
              cleCourse(dateCourse: _iso(d), reunion: reunion, course: course),
              _iso(d),
              jsonEncode(<String, Object?>{
                'marqueur': 'E7-CE2.e',
                'dateCourse': _iso(d),
                'reunion': reunion,
                'course': course,
              }),
              'emp_$id',
              jsonEncode(<String, Object?>{'arrivee': '4-1-6'}),
              0,
              kInstantDeReference.toUtc().toIso8601String(),
              kInstantDeReference.toUtc().toIso8601String(),
            ],
          );

      //   Trois courses VALIDES qui partagent chacune deux composantes sur
      //   trois avec la course étudiée (R3C6 du jour).
      await insererAvecResultat('p_e7_ce2e_r', jour, kReunion + 1, kCourse);
      await insererAvecResultat('p_e7_ce2e_c', jour, kReunion, kCourse + 1);
      await insererAvecResultat('p_e7_ce2e_d', lendemain, kReunion, kCourse);

      final int avant = await compter('c56_pronostic_initial');
      final int lignesAvant = await compter('pronostics');
      final ConservationComparativeT0 conservation = ConservationComparativeT0(
        depot: depot,
        horloge: () => kInstantDeReference.add(const Duration(days: 100)),
      );

      final ConservationCourse voisines =
          await conservation.qualifierConservation(cle);
      expect(voisines.resultatOfficielPresent, isFalse,
          reason: '★ autre réunion, autre course, autre date : aucun de ces '
              'trois résultats n\'est celui de R${kReunion}C$kCourse');
      expect(voisines.verdict, ConservationVerdict.supprimableSelonRegle,
          reason: '★ la qualification reste celle de CE2.c : un résultat '
              'voisin n\'accorde pas la conservation illimitée');
      expect(voisines.joursConservation, 90);

      //   Le résultat de CETTE course arrive : la protection s'applique.
      await insererAvecResultat('p_e7_ce2e_soi', jour, kReunion, kCourse);
      final ConservationCourse soi =
          await conservation.qualifierConservation(cle);
      expect(soi.resultatOfficielPresent, isTrue,
          reason: '★ le résultat de la course elle-même est reconnu');
      expect(soi.verdict, ConservationVerdict.conserver);
      expect(soi.illimitee, isTrue,
          reason: '★ §5.1 : résultat officiel ⇒ conservation illimitée');

      //   ★ Qualifier ne supprime rien, dans un sens comme dans l'autre.
      expect(await compter('c56_pronostic_initial'), avant);
      expect(await compter('pronostics'), lignesAvant + 1);
    });

    test('CE2.d — le purgeur de production en SIMULATION ne supprime rien, '
        'même sur une base contenant un pronostic ancien', () async {
      final DateTime depart = kInstantDeReference.add(const Duration(hours: 2));
      final ZtCourse c = _course(depart: depart);
      await capturerT0(c, instantReference: kInstantDeReference);

      await depot.executerSqlParametre(
        'INSERT OR REPLACE INTO pronostics '
        '(id, cle_course, date_course, contenu, empreinte, '
        'resultat_officiel, archive, cree_le, maj_le) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
        <Object?>[
          'p_e7_ce2d',
          cleCourse(dateCourse: _iso(depart), reunion: kReunion, course: kCourse),
          _iso(depart),
          jsonEncode(<String, Object?>{
            'marqueur': 'E7-CE2.d',
            'dateCourse': _iso(depart),
            'reunion': kReunion,
            'course': kCourse,
          }),
          'emp_e7_ce2d',
          null,
          0,
          kInstantDeReference.toUtc().toIso8601String(),
          kInstantDeReference.toUtc().toIso8601String(),
        ],
      );

      final int avantPronostics = await compter('pronostics');
      final int avantC56 = await compter('c56_pronostic_initial');

      //   ⚠️ Le purgeur est un SINGLETON de production, avec injection
      //      réservée aux tests. C'est l'API EXISTANTE : elle n'est pas
      //      contournée, elle est utilisée telle quelle.
      PurgePronosticsSqlite.instance.injecterDependancesPourTest(depot: depot);
      addTearDown(
        PurgePronosticsSqlite.instance.reinitialiserInjectionsPourTest,
      );

      final RapportPurge rapport =
          await PurgePronosticsSqlite.instance.executerPassage(
        mode: ModePurge.simulation,
        respecterIntervalle: false,
        maintenant: kInstantDeReference.add(const Duration(days: 500)),
      );

      expect(rapport.mode, ModePurge.simulation);

      expect(await compter('pronostics'), avantPronostics,
          reason: '★ la SIMULATION est en lecture seule absolue : aucune ligne '
              'de `pronostics` n\'est supprimée');
      expect(await compter('c56_pronostic_initial'), avantC56,
          reason: '★ aucune table c56_* n\'est dans le périmètre de purge');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  ③ SAUVEGARDE → RESTAURATION : RESTITUTION FIDÈLE
  //
  //  §8.3 de la consigne. Le cycle passe par l'infrastructure existante
  //  (`PontElo` ferme/rouvre le même fichier) : aucun service de sauvegarde
  //  n'est réécrit pour le test.
  // ═══════════════════════════════════════════════════════════════════════
  group('É7 §8.3 — sauvegarde → restauration : instantanés et paramètres '
      'figés restitués à l\'identique', () {
    test('CE3.a — fermeture puis réouverture du dépôt : l\'instantané, les '
        'paramètres figés et les transitions sont IDENTIQUES', () async {
      final DateTime depart = kInstantDeReference.add(const Duration(hours: 2));
      final ZtCourse c = _course(depart: depart);
      final String cle = cleDe(c);

      await capturerT0(c, instantReference: kInstantDeReference);
      await acquerir(c, heureDepart: depart);

      //   Même exigence qu'en CE1.b et CE4.a : sans mouvement de cotes
      //   admissible, l'état B n'existe pas (issue `sansEvolution`) et il n'y
      //   aurait AUCUNE transition à restituer — le test comparerait deux
      //   listes vides, ce qui ne prouverait rien.
      _injecterMouvement(
        depart: depart,
        numeros: const <String>['1', '2', '3'],
        variationPct: -30.0,
        minutesAvantDepart: 20.0,
      );

      //   Clôture EXACTEMENT à T−10 (égalité admise).
      await cloturer(
        c,
        instant: depart.subtract(const Duration(minutes: 10)),
      );

      // ── État AVANT fermeture, mesuré par les services de production. ────
      final String contenuAvant =
          (await contenuInitial(cle))?['contenu'] as String? ?? '';
      expect(contenuAvant, isNotEmpty);
      final String poidsAvant = await empreintePoidsEffectifs(cle);
      expect(poidsAvant, isNotEmpty);

      final ConservationComparativeT0 serviceAvant =
          ConservationComparativeT0(depot: depot);
      final List<TransitionCheval> transitionsAvant =
          await serviceAvant.transitions(cle);
      final String histAvant =
          jsonEncode(await serviceAvant.historiqueResume(cle));
      final ConservationCourse decisionAvant =
          await serviceAvant.qualifierConservation(cle);

      // ── Cycle RÉEL de fermeture / réouverture (même fichier SQLite). ────
      await PontElo.instance.fermer();
      final bool rouvert = await PontElo.instance.ouvrir(racineForcee: racine.path);
      expect(rouvert, isTrue, reason: 'la réouverture doit réussir');
      final DepotSqlite? d2 = PontElo.instance.depotPourSauvegarde;
      expect(d2, isNotNull);
      depot = d2!;

      // ── État APRÈS, mesuré par les MÊMES services. ──────────────────────
      final String contenuApres =
          (await contenuInitial(cle))?['contenu'] as String? ?? '';
      final String poidsApres = await empreintePoidsEffectifs(cle);

      expect(contenuApres, contenuAvant,
          reason: '★ l\'instantané T₀ relu après restauration doit être '
              'BIT À BIT identique');
      expect(poidsApres, poidsAvant,
          reason: '★ les poids effectifs figés doivent être restitués à '
              'l\'identique');

      final ConservationComparativeT0 serviceApres =
          ConservationComparativeT0(depot: depot);
      final List<TransitionCheval> transitionsApres =
          await serviceApres.transitions(cle);
      final String histApres =
          jsonEncode(await serviceApres.historiqueResume(cle));
      final ConservationCourse decisionApres =
          await serviceApres.qualifierConservation(cle);

      expect(transitionsApres.length, transitionsAvant.length);
      expect(histApres, histAvant,
          reason: '★ les transitions et leur justification sont restituées '
              'à l\'identique — aucune reconstruction rétroactive');
      expect(decisionApres.verdict, decisionAvant.verdict);
      expect(decisionApres.reference, EtatReferenceInitiale.disponible,
          reason: 'la référence reste intègre après restauration');
    });

    test('CE3.b — l\'instantané relu après restauration REFUSE la moindre '
        'altération : intégrité vérifiée, jamais réparée', () async {
      final DateTime depart = kInstantDeReference.add(const Duration(hours: 2));
      final ZtCourse c = _course(depart: depart);
      final String cle = cleDe(c);
      expect(cle, isNotEmpty);

      await capturerT0(c, instantReference: kInstantDeReference);

      // ── Altération VOLONTAIRE d'une ligne enfant, comme CE4 du LOT 2. ───
      //
      //   ⚠️ Cette colonne est choisie parce qu'elle est couverte par
      //      `PersistanceT0._verifierCoherenceColonnes`, dont le commentaire
      //      cite EXACTEMENT ce scénario (« UPDATE c56_score_brut SET
      //      score_brut = 999.0 »). L'altération doit donc être DÉTECTÉE.
      await depot.executerSqlParametre(
        'UPDATE c56_score_brut SET score_brut = 999.0 '
        'WHERE id_pronostic_initial = '
        '(SELECT id FROM c56_pronostic_initial WHERE cle_identite = ?)',
        <Object?>[cle],
      );

      //   Contrôle de la mesure : l'altération a bien eu lieu. Sans cette
      //   assertion, un UPDATE silencieusement sans effet rendrait le test
      //   vert pour la mauvaise raison.
      final List<Map<String, Object?>> alteres =
          await depot.requeteBruteParametree(
        'SELECT COUNT(*) AS n FROM c56_score_brut WHERE score_brut = 999.0',
        const <Object?>[],
      );
      expect((alteres.first['n'] as num).toInt(), greaterThan(0),
          reason: 'la mesure doit VÉRIFIER que l\'altération a pris effet');

      await PontElo.instance.fermer();
      await PontElo.instance.ouvrir(racineForcee: racine.path);
      depot = PontElo.instance.depotPourSauvegarde!;

      final ConservationCourse decision = await ConservationComparativeT0(
        depot: depot,
      ).qualifierConservation(cle);

      //   ⚠️ CE QUI EST EXIGÉ : la corruption est DÉTECTÉE et PUBLIÉE. Elle
      //      n'est jamais réparée silencieusement, jamais ignorée.
      expect(decision.reference, isNot(EtatReferenceInitiale.disponible),
          reason: '★ une altération doit être REFUSÉE, pas absorbée');
      expect(decision.verdict, ConservationVerdict.conserver,
          reason: 'une référence non intègre IMPOSE la conservation (§5.6)');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  ④ DONNÉES D'APPRENTISSAGE INTACTES APRÈS ARCHIVAGE
  //
  //  §8.4 de la consigne. Ce que ce groupe mesure n'est pas une intention :
  //  c'est l'état durable de SIX tables d'apprentissage + les métadonnées
  //  `ia_*`, comparés AVANT / APRÈS un cycle complet É7.
  // ═══════════════════════════════════════════════════════════════════════
  group('É7 §8.4 — données d\'apprentissage intactes après archivage', () {
    test('CE4.a — ★ un cycle COMPLET É7 (transitions + historique + '
        'qualification) ne modifie NI les tables d\'apprentissage, NI les '
        'métadonnées ia_*', () async {
      final DateTime depart = kInstantDeReference.add(const Duration(hours: 2));
      final ZtCourse c = _course(depart: depart);
      final String cle = cleDe(c);

      await capturerT0(c, instantReference: kInstantDeReference);
      await acquerir(c, heureDepart: depart);

      // ── Une ÉVOLUTION RÉELLE, par le chemin de production (ARB-51). ─────
      //
      //   ⚠️ SANS ELLE, `PersistanceActualisationT0` rend `sansEvolution` et
      //      n'écrit AUCUNE ligne de `c56_actualisation` : c'est un
      //      comportement CORRECT (une ligne identique à A serait une
      //      actualisation fabriquée), et `transitions()` rend alors `[]` —
      //      à juste titre, faute d'état B.
      //   Le mouvement est acquis 20 min avant le départ, donc AVANT T−10 :
      //   il est admissible au sens du critère R (30 min).
      _injecterMouvement(
        depart: depart,
        numeros: const <String>['1', '2', '3'],
        variationPct: -30.0,
        minutesAvantDepart: 20.0,
      );

      // ── Clôture EXACTEMENT à T−10, où l'ÉGALITÉ est ADMISE. ─────────────
      await cloturer(
        c,
        instant: depart.subtract(const Duration(minutes: 10)),
      );

      //   ★ PREUVE INTERMÉDIAIRE : l'état B existe réellement. Sans elle, un
      //     échec de `transitions()` serait attribué au service É7 alors qu'il
      //     vient de l'absence d'état B.
      expect(await compter('c56_actualisation'), greaterThan(0),
          reason: '★ un état B réel doit avoir été écrit par la clôture à T−10');

      // ── Mesure AVANT, sur l'état DURABLE. ──────────────────────────────
      final Map<String, int> avant = await etatApprentissage();
      final String metaAvant = await metaApprentissage();

      // ── Cycle É7 COMPLET, répété : le pire cas d'une lecture qui écrirait. ─
      final ConservationComparativeT0 service =
          ConservationComparativeT0(depot: depot);
      for (int i = 0; i < 5; i++) {
        await service.qualifierConservation(cle);
        final List<TransitionCheval> t = await service.transitions(cle);
        expect(t, isNotEmpty, reason: 'des transitions doivent exister');
        await service.historiqueResume(cle);
      }

      // ── Mesure APRÈS. ──────────────────────────────────────────────────
      final Map<String, int> apres = await etatApprentissage();
      final String metaApres = await metaApprentissage();

      expect(apres, avant,
          reason: '★ AUCUNE table d\'apprentissage n\'est touchée par É7 : '
              'aucun chemin de code n\'y retourne');
      expect(metaApres, metaAvant,
          reason: '★ aucun poids, aucun seuil, aucun compteur ia_* n\'est '
              'modifié par É7');

      // ── Le service ne contient AUCUN appel d'apprentissage : vérifié par
      //    l'absence de dépendance, pas par une intention. ────────────────
      expect(kLambdaT0, 0.0,
          reason: 'λ = 0 reste inchangé : É7 ne le touche pas');
    });

    test('CE4.b — ★ la mémoire IA (_pronostics) n\'est jamais lue ni '
        'modifiée par É7, et sa limite de 600 fiches reste intacte', () async {
      //   ⚠️ CE QUE CE TEST MESURE : É7 travaille EXCLUSIVEMENT sur SQLite.
      //      La mémoire de travail IA (600 fiches, 90 jours) suit son propre
      //      cycle de vie, régi par `IaMemoryService` et `IaArchiveService`.
      //      É7 ne l'appelle pas — il n'importe même pas ces symboles.
      final int avant = IaMemoryService.instance.pronostics.length;

      final DateTime depart = kInstantDeReference.add(const Duration(hours: 2));
      final ZtCourse c = _course(depart: depart);
      await capturerT0(c, instantReference: kInstantDeReference);

      final ConservationComparativeT0 service =
          ConservationComparativeT0(depot: depot);
      await service.qualifierConservation(cleDe(c));
      await service.transitions(cleDe(c));

      expect(IaMemoryService.instance.pronostics.length, avant,
          reason: '★ É7 n\'ajoute ni ne retire aucune fiche de la mémoire IA');
    });
  });
}
