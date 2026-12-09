// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 2 / É5 — ARB-53
//  CONTRE-ÉPREUVES A → O DU COORDINATEUR DE RAPPROCHEMENT
//
//  ── PRINCIPE DE CE FICHIER ───────────────────────────────────────────────
//
//  Chaque contre-épreuve exerce le COORDINATEUR RÉEL, sur les DÉPÔTS RÉELS
//  (`c56_pronostic_initial`, `pronostics`, `c56_reference_externe`,
//  `c56_verrou`) ouverts sur un moteur SQLite réel (`databaseFactoryFfi`).
//  Aucun double, aucune maquette de service : ce qui est mesuré est le
//  comportement de production.
//
//  ── CE QUE CE FICHIER NE FABRIQUE PAS ────────────────────────────────────
//
//    · Aucune acquisition n'est insérée à la main dans `pronostics` : toutes
//      passent par `DepotPronosticsExternes.conserver`, c'est-à-dire par le
//      service qui écrit `acquisLe` avec NOTRE horloge. Fabriquer un
//      `acquisLe` antidaté rendrait « admissible » n'importe quelle donnée et
//      viderait les contre-épreuves de leur sens.
//    · Aucune heure de départ n'est inventée quand elle est inconnue : le cas
//      « indéterminé » est obtenu en n'en fournissant AUCUNE (écriture sans
//      `heureDepart`, puis qualification sans `heureDepartCourante`).
//    · Aucune référence T₀ n'est créée par un identifiant fictif : la seule
//      voie est `RaccordementCycleT0`, qui écrit par le cycle transactionnel.
//
//  ── SUR L'ÉVÉNEMENT B ET `PmuProvider` ───────────────────────────────────
//
//  `PmuProvider` n'expose pas `_conserverPronostic` (méthode statique privée).
//  Les contre-épreuves A→O portent sur le COORDINATEUR et sa confirmation
//  d'acquisition, elles utilisent donc le chemin d'écriture réel
//  (`DepotPronosticsExternes.conserver`) puis notifient comme le fait le
//  fournisseur. Le BRANCHEMENT de `PmuProvider` vers le coordinateur est
//  mesuré séparément dans `l2_e5_arb53_branchement_test.dart`, par le vrai
//  chemin `loadEquidiaPronostics` et le VRAI client HTTP.
//
//  ⚠️ AUCUNE FORMULE, AUCUN POIDS, AUCUN SEUIL, AUCUN CRITÈRE N'EST TOUCHÉ.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_services/depot_pronostics_externes.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/models/pmu_models.dart' show UserPrediction;
import 'package:pronostic_hippique/providers/pmu_provider.dart' show PmuProvider;
import 'package:pronostic_hippique/services/cloture_temporelle_pronostic.dart';
import 'package:pronostic_hippique/services/coordinateur_rapprochement_pmu.dart';
import 'package:pronostic_hippique/services/cote_tracker_service.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/services/lecture_externe_t0.dart'
    show DisponibiliteT10;
import 'package:pronostic_hippique/services/raccordement_cycle_t0.dart';
import 'package:pronostic_hippique/services/raccordement_t10.dart';

// ─── Jeu de données : une course RÉELLE du point de vue des modèles ────────

/// ═══════════════════════════════════════════════════════════════════════════
///  ★ DÉFAUT DE HARNAIS MESURÉ ET CORRIGÉ ICI — UNE SEULE SOURCE TEMPORELLE
///
///  ── CE QUI ÉTAIT FAIT, ET POURQUOI C'ÉTAIT FAUX ───────────────────────────
///
///  La date venait d'un `DateTime.now()` (le jour de la machine), tandis que
///  l'heure du départ était CODÉE EN DUR à `'20:00'`, avec ce commentaire :
///
///      « l'HEURE est choisie tardive : la course est donc authentiquement à
///        venir, ce dont dépend le garde-fou anti-rétroactif »
///
///  Cette hypothèse est FAUSSE pendant 4 heures par jour. Entre 20:00 et
///  minuit, le départ `aujourd'hui 20:00` est DÉJÀ PASSÉ.
///
///  ── LA MESURE, SANS AMBIGUÏTÉ `[MESURÉ]` ─────────────────────────────────
///
///  Suite complète lancée à 22:04 (fuseau UTC) → 29 échecs dans ce seul
///  fichier, tous de la même famille :
///
///      départ « 2026-12-08T20:00:00.000 » NON POSTÉRIEUR à l'instant de
///      référence « 2026-12-08T22:04:27 »
///      → IssueRaccordementT0.nonCaptureDepartementNonFutur
///      → puis, en cascade, IssueRapprochement.sansReferenceT0
///
///  Le MÊME fichier relancé à 06:18 → `+40: All tests passed!`.
///
///  Ce n'était donc ni un défaut de production, ni une assertion fausse :
///  c'était le harnais qui construisait l'identité d'une même course à partir
///  de DEUX sources indépendantes — la date réelle, l'heure figée.
///
///  ── CE QUE LA CORRECTION FAIT, ET CE QU'ELLE NE FAIT PAS ──────────────────
///
///  ✅ UN SEUL instant de départ, [kDepartCourse], dont TOUT dérive : la date
///     PMU (`ddmmyyyy`), la date ISO canonique, l'heure `HH:mm`, et les
///     frontières T−10 calculées depuis `ZtCourse.heureDateTime` — c'est-à-dire
///     depuis l'heure EFFECTIVEMENT interprétée par les modèles, pas depuis une
///     reconstruction parallèle.
///  ✅ Le départ est placé SUFFISAMMENT loin dans le futur (24 h), donc il
///     reste futur quel que soit le moment de l'exécution : avant 20:00,
///     après 20:00, et au passage à minuit.
///  ❌ Aucune assertion métier n'est touchée ; aucun seuil, aucune tolérance,
///     aucun skip n'est ajouté. Seule la DONNÉE DE TEST change.
///  ❌ Aucun code de production n'est modifié, aucune API inventée : les
///     points d'injection existants (`instantReference:`, `instant:`) sont
///     utilisés tels quels.
///
///  ⚠️ LES HEURES EXPLICITES RESTENT POSSIBLES — et c'est nécessaire : deux
///     tests éprouvent délibérément une heure fixe dans un contexte contrôlé
///     (ambiguïté de programme, repli à 18:00). Ils passent `heure:` et
///     obtiennent la date du MÊME instant, donc leur identité reste cohérente.
/// ═══════════════════════════════════════════════════════════════════════════

/// HEURE PAR DÉFAUT DU DÉPART, exprimée comme un DÉCALAGE depuis maintenant.
///
/// ⚠️ C'est un décalage, PAS une heure de la journée : une heure de la journée
///    rendrait le départ passé une partie de la journée, ce qui est exactement
///    le défaut corrigé ci-dessus.
const Duration kDecalageDepartParDefaut = Duration(hours: 24);

/// Instant de départ UNIQUE du jeu de données, calculé une seule fois.
///
/// Il est ancré sur la minute (les heures de course sont stockées à la minute
/// par le modèle), puis décalé de [kDecalageDepartParDefaut].
final DateTime kDepartCourse = () {
  final DateTime n = DateTime.now();
  return DateTime(n.year, n.month, n.day, n.hour, n.minute)
      .add(kDecalageDepartParDefaut);
}();

/// Heure `HH:mm` du départ PAR DÉFAUT — dérivée de [kDepartCourse], jamais
/// écrite en dur.
String get kHeureDepartParDefaut =>
    '${kDepartCourse.hour.toString().padLeft(2, '0')}:'
    '${kDepartCourse.minute.toString().padLeft(2, '0')}';

/// Date de course au format natif PMU (`ddmmyyyy`), dérivée de [kDepartCourse].
String get _dateStr =>
    '${kDepartCourse.day.toString().padLeft(2, '0')}'
    '${kDepartCourse.month.toString().padLeft(2, '0')}'
    '${kDepartCourse.year}';

/// Date ISO correspondante — c'est l'identité canonique attendue.
String get _dateIso {
  final String d = _dateStr;
  return '${d.substring(4, 8)}-${d.substring(2, 4)}-${d.substring(0, 2)}';
}

const int kReunion = 2;
const int kCourse = 3;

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

/// Course de test : 9 partants, départ à [kHeureDepartParDefaut].
///
/// ⚠️ Le défaut de [heure] n'est PLUS une heure de la journée écrite en dur :
///    c'est l'heure de [kDepartCourse], donc celle d'un départ réellement futur
///    quelle que soit l'heure d'exécution. Les tests qui éprouvent une heure
///    FIXE dans un contexte contrôlé continuent de la passer explicitement.
ZtCourse _course({String? heure, int nbPartants = 9}) => ZtCourse(
      numCourse: kCourse,
      anchor: 'R${kReunion}C$kCourse',
      nom: 'PRIX_ARB53',
      heure: heure ?? kHeureDepartParDefaut,
      distance: '2700',
      prix: '50000',
      type: 'Trot Attelé',
      piste: 'Sable',
      categorie: 'D',
      isQuinte: true,
      pronosticZt: const <int>[1, 2, 3, 4, 5],
      partants: List<ZtPartant>.generate(nbPartants, (int i) => _p(i + 1)),
      dateStr: _dateStr,
    );

/// Programme chargé, tel que `DataRefreshService.instance.reunions` le porte.
List<ZtReunion> _programme({String? heure, int nbPartants = 9}) =>
    <ZtReunion>[
      ZtReunion(
        code: 'R$kReunion',
        lieu: 'VINCENNES',
        discipline: 'Trot',
        dateStr: _dateStr,
        courses: <ZtCourse>[_course(heure: heure, nbPartants: nbPartants)],
      ),
    ];

/// Classement externe publié (ordre significatif, du favori au moins favori).
const List<int> kClassement = <int>[5, 2, 7, 1, 9];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory racine;
  late DepotSqlite depot;
  late CoordinateurRapprochementPmu coordinateur;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    // ── Isolation ARB-50 ────────────────────────────────────────────────
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await IaMemoryService.instance.recharger();
    await PontElo.instance.fermer();

    racine = Directory.systemTemp.createTempSync('l2_e5_arb53_');
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    final bool ok = await PontElo.instance.ouvrir(racineForcee: racine.path);
    expect(ok, isTrue, reason: 'le dépôt structuré doit s\'ouvrir');
    final DepotSqlite? d = PontElo.instance.depotPourSauvegarde;
    expect(d, isNotNull, reason: 'dépôt de production disponible');
    depot = d!;

    coordinateur = CoordinateurRapprochementPmu(depot: depot);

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
  //  OUTILS DE MESURE — aucun n'écrit à la place de la production
  // ═══════════════════════════════════════════════════════════════════════

  /// Écrit un T₀ par le CHEMIN RÉEL (`RaccordementCycleT0`), sans seconde
  /// analyse : les partants produits par `analyserCourse` sont transmis.
  Future<ResultatRaccordementT0> ecrireT0({
    DateTime? instantReference,
    ZtCourse? course,
  }) {
    final ZtCourse c = course ?? _course();
    return RaccordementCycleT0(depot: depot).capturerSiAbsent(
      c,
      partantsProduits: IaPronosticEngine.analyserCourse(c),
      instantReference: instantReference ?? DateTime.now(),
    );
  }

  /// Écrit une acquisition externe par le SERVICE de production.
  ///
  /// [heureDepart] est TRANSMISE telle quelle : `null` signifie « départ
  /// inconnu », et c'est ainsi que le cas `indetermine` est obtenu — sans
  /// jamais inventer d'heure.
  Future<ResultatConservation> ecrireExterne({
    List<int> classement = kClassement,
    DateTime? heureDepart,
    String auteur = 'DATAHIPPIQUE',
  }) {
    return DepotPronosticsExternes.instance.conserver(
      PronosticExterneBrut(
        source: SourcePronosticExterne.datahippique,
        plateformeAcquisition: 'API_PMU',
        auteurRevendique: auteur,
        dateCourse: _dateIso,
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

  /// Appel du coordinateur avec un contexte EXPLICITE (aucune déduction).
  Future<ResultatRapprochement> rapprocher({
    required EvenementRapprochement evenement,
    required DateTime? heureDepart,
    int? nombrePartants = 9,
  }) {
    return coordinateur.rapprocher(
      evenement: evenement,
      dateIso: _dateIso,
      reunion: kReunion,
      course: kCourse,
      heureDepartCourante: heureDepart,
      nombrePartants: nombrePartants,
    );
  }

  /// Nombre de références externes RÉELLEMENT en base pour ce T₀.
  Future<int> compterReferences() async {
    final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
      'SELECT COUNT(*) AS n FROM c56_reference_externe',
      const <Object?>[],
    );
    return (l.first['n'] as num).toInt();
  }

  Future<int> compterT0() async {
    final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
      'SELECT COUNT(*) AS n FROM c56_pronostic_initial',
      const <Object?>[],
    );
    return (l.first['n'] as num).toInt();
  }

  Future<int> compterVerrous() async {
    final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
      'SELECT COUNT(*) AS n FROM c56_verrou',
      const <Object?>[],
    );
    return (l.first['n'] as num).toInt();
  }

  // Départ lointain : l'acquisition est CERTAINEMENT admissible.
  DateTime departLointain() => DateTime.now().add(const Duration(hours: 6));

  // Départ imminent : l'acquisition est CERTAINEMENT dans les 10 minutes.
  DateTime departImminent() => DateTime.now().add(const Duration(minutes: 5));

  // ═══════════════════════════════════════════════════════════════════════
  //  A — T₀ AVANT LES INFORMATIONS PMU
  // ═══════════════════════════════════════════════════════════════════════
  group('A — T₀ disponible AVANT les informations PMU', () {
    test('A1 — T₀ seul : aucune information externe, rien d\'écrit', () async {
      final ResultatRaccordementT0 t0 = await ecrireT0();
      expect(t0.issue, IssueRaccordementT0.captureEcrite, reason: '$t0');

      final ResultatRapprochement r = await rapprocher(
        evenement: EvenementRapprochement.t0Disponible,
        heureDepart: departLointain(),
      );

      expect(r.issue, IssueRapprochement.sansInformationExterne);
      expect(r.idPronosticInitial, isNotNull,
          reason: '★ T₀ existe RÉELLEMENT : l\'id est relu, pas supposé');
      expect(await compterReferences(), 0,
          reason: '★ rien n\'est écrit quand il n\'y a rien à rattacher');
    });

    test('A2 — puis les informations arrivent : la qualification est ÉCRITE',
        () async {
      final ResultatRaccordementT0 t0 = await ecrireT0();
      expect(t0.issue, IssueRaccordementT0.captureEcrite);

      // 1) T₀ d'abord — le coordinateur constate l'absence d'externe.
      final ResultatRapprochement avant = await rapprocher(
        evenement: EvenementRapprochement.t0Disponible,
        heureDepart: departLointain(),
      );
      expect(avant.issue, IssueRapprochement.sansInformationExterne);

      // 2) L'acquisition a lieu, par le service de production.
      final ResultatConservation c =
          await ecrireExterne(heureDepart: departLointain());
      expect(c.conserve, isTrue, reason: 'l\'écriture doit aboutir : $c');

      // 3) L'événement B rattrape le tout.
      final ResultatRapprochement apres = await rapprocher(
        evenement: EvenementRapprochement.externeAcquis,
        heureDepart: departLointain(),
      );

      expect(apres.issue, IssueRapprochement.qualificationPersistee,
          reason: '${apres.diagnostic}');
      expect(apres.ecritureEffective, isTrue,
          reason: '★ écritureEffective, pas seulement sourcesReunies');
      expect(apres.persistance!.ecrites, 1);
      expect(await compterReferences(), 1);

      // ★ La référence porte le VRAI identifiant du T₀, et le classement publié.
      final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
        'SELECT id_pronostic_initial, auteur, classement, acquis_le, '
        'disponible_avant_t10 FROM c56_reference_externe',
        const <Object?>[],
      );
      expect(l, hasLength(1));
      expect(l.first['id_pronostic_initial'], equals(t0.reference!.id),
          reason: '★ rattachement à la ligne T₀ RÉELLE');
      expect(l.first['classement'], equals(kClassement.join(',')));
      expect((l.first['disponible_avant_t10'] as num).toInt(), 1,
          reason: 'acquisition largement avant T−10 ⇒ 1');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  B — LES INFORMATIONS PMU AVANT T₀
  // ═══════════════════════════════════════════════════════════════════════
  group('B — informations PMU AVANT T₀', () {
    test('B1 — PMU seul : aucune référence T₀, RIEN n\'est perdu', () async {
      final ResultatConservation c =
          await ecrireExterne(heureDepart: departLointain());
      expect(c.conserve, isTrue, reason: '$c');

      final ResultatRapprochement r = await rapprocher(
        evenement: EvenementRapprochement.externeAcquis,
        heureDepart: departLointain(),
      );

      expect(r.issue, IssueRapprochement.sansReferenceT0);
      expect(r.idPronosticInitial, isNull,
          reason: '★ aucun identifiant n\'est FABRIQUÉ');
      expect(await compterT0(), 0);
      expect(await compterReferences(), 0,
          reason: '★ rien n\'est rattaché à un T₀ inexistant');

      // ★ §4 — AUCUNE PERTE : la donnée est TOUJOURS dans son dépôt d'origine.
      final List<Map<String, Object?>> source =
          await DepotPronosticsExternes.instance.pourCourse(
        dateCourse: _dateIso,
        reunion: kReunion,
        course: kCourse,
      );
      expect(source, hasLength(1),
          reason: '★ l\'information reste CONSERVÉE malgré l\'absence de T₀');
      expect(source.first['classement'], equals(kClassement));
      expect(source.first['acquisLe'], isNotNull,
          reason: '★ l\'instant d\'acquisition authentique est intact');
    });

    test('B2 — T₀ arrive ensuite : la donnée ANTÉRIEURE est retrouvée et '
        'rattachée, sans antidatation', () async {
      final ResultatConservation c0 =
          await ecrireExterne(heureDepart: departLointain());
      expect(c0.conserve, isTrue, reason: '$c0');

      // Instant d'acquisition RÉEL, relu dans le dépôt avant toute action.
      final List<Map<String, Object?>> avant =
          await DepotPronosticsExternes.instance.pourCourse(
        dateCourse: _dateIso,
        reunion: kReunion,
        course: kCourse,
      );
      final String acquisAvant = '${avant.first['acquisLe']}';

      final ResultatRapprochement enAttente = await rapprocher(
        evenement: EvenementRapprochement.externeAcquis,
        heureDepart: departLointain(),
      );
      expect(enAttente.issue, IssueRapprochement.sansReferenceT0);

      // Le T₀ est produit APRÈS l'acquisition — c'est tout l'intérêt du cas.
      final ResultatRaccordementT0 t0 = await ecrireT0();
      expect(t0.issue, IssueRaccordementT0.captureEcrite, reason: '$t0');

      final ResultatRapprochement r = await rapprocher(
        evenement: EvenementRapprochement.t0Disponible,
        heureDepart: departLointain(),
      );
      expect(r.issue, IssueRapprochement.qualificationPersistee,
          reason: '${r.diagnostic}');
      expect(await compterReferences(), 1);

      // ★ L'INSTANT D'ACQUISITION N'A PAS ÉTÉ RÉÉCRIT : il est ANTÉRIEUR au T₀
      //   et strictement égal à celui mesuré avant le rapprochement.
      final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
        'SELECT acquis_le FROM c56_reference_externe',
        const <Object?>[],
      );
      expect('${l.first['acquis_le']}', equals(acquisAvant),
          reason: '★ acquis_le conservé tel quel, jamais reconstruit');
      final DateTime acquis = DateTime.parse('${l.first['acquis_le']}');
      expect(acquis.isBefore(t0.reference!.instantT0), isTrue,
          reason: '★ l\'acquisition est bien ANTÉRIEURE au T₀ : le '
              'rapprochement n\'antidate rien, il constate un ordre réel');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  C — LES DEUX ÉVÉNEMENTS SIMULTANÉS
  // ═══════════════════════════════════════════════════════════════════════
  group('C — événements simultanés', () {
    test('C1 — T₀ et acquisition écrits puis rapprochés « en même temps » : '
        'une seule référence, aucun doublon', () async {
      // Les deux écritures sont lancées SANS ordre garanti.
      final List<Object> resultats = await Future.wait(<Future<Object>>[
        ecrireT0(),
        ecrireExterne(heureDepart: departLointain()),
      ]);
      expect((resultats[0] as ResultatRaccordementT0).issue,
          IssueRaccordementT0.captureEcrite);
      expect((resultats[1] as ResultatConservation).conserve, isTrue);

      // Deux rapprochements concurrents sur la MÊME course.
      // ★ UNE SEULE valeur de départ, sinon l'on mesurerait un report.
      final DateTime depart = departLointain();
      final List<ResultatRapprochement> deux =
          await Future.wait<ResultatRapprochement>(<Future<ResultatRapprochement>>[
        rapprocher(
            evenement: EvenementRapprochement.t0Disponible,
            heureDepart: depart),
        rapprocher(
            evenement: EvenementRapprochement.externeAcquis,
            heureDepart: depart),
      ]);

      // ★ §6 — La sérialisation par course fait que l'un écrit, l'autre
      //   constate. JAMAIS deux lignes.
      expect(await compterReferences(), 1,
          reason: '★ UNE seule référence malgré deux rapprochements '
              'concurrents : ${deux.map((e) => e.issue.name).toList()}');
      expect(await compterT0(), 1,
          reason: '★ UN seul instantané T₀ : la concurrence est saine');

      // ★ LES DEUX RÉUSSISSENT. L'un écrit ; l'autre constate, et si l'heure
      //   de départ transmise diffère à la microseconde il doit RECALCULER
      //   l'éligibilité — ce n'est pas un échec, c'est un fait (ARB-53 §3).
      for (final ResultatRapprochement e in deux) {
        expect(e.succes, isTrue,
            reason: '★ une issue idempotente n\'est pas une erreur : '
                '${e.issue.name} — ${e.diagnostic}');
        expect(e.defautTechnique, isFalse);
      }
      expect(
        deux.where((e) => e.ecritureEffective).length,
        1,
        reason: '★ un seul appel ANNONCE une écriture : '
            '${deux.map((e) => e.issue.name).toList()}',
      );
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  D — ÉVÉNEMENTS RÉPÉTÉS ET CONCURRENTS
  // ═══════════════════════════════════════════════════════════════════════
  group('D — événements répétés et concurrents', () {
    test('D1 — cinq rapprochements concurrents après écriture : UNE référence',
        () async {
      await ecrireT0();
      final ResultatConservation c =
          await ecrireExterne(heureDepart: departLointain());
      expect(c.conserve, isTrue);

      // ★ UNE SEULE valeur de départ pour les cinq appels : sans cela, chaque
      //   appel porterait une heure différente et l'on mesurerait un report
      //   d'horaire, pas une concurrence.
      final DateTime depart = departLointain();

      final List<ResultatRapprochement> cinq = await Future.wait(
        List<Future<ResultatRapprochement>>.generate(
          5,
          (int _) => rapprocher(
            evenement: EvenementRapprochement.externeAcquis,
            heureDepart: depart,
          ),
        ),
      );

      expect(await compterReferences(), 1,
          reason: '★ cinq appels ⇒ UNE référence. Issues : '
              '${cinq.map((e) => e.issue.name).toList()}');
      // Exactement un appel écrit, les quatre autres constatent.
      expect(
        cinq.where((e) => e.issue == IssueRapprochement.qualificationPersistee)
            .length,
        1,
        reason: '★ un seul appel ANNONCE une écriture');
      expect(
        cinq
            .where((e) => e.issue == IssueRapprochement.dejaQualifie)
            .length,
        4,
        reason: '★ les quatre autres constatent l\'idempotence, et ce n\'est '
            'PAS un échec : ${cinq.map((e) => e.issue.name).toList()}');
      // ★ Aucune anomalie, aucun défaut technique, aucun refus.
      for (final ResultatRapprochement e in cinq) {
        expect(e.succes, isTrue, reason: '${e.issue.name} — ${e.diagnostic}');
        expect(e.defautTechnique, isFalse);
        expect(e.issue, isNot(IssueRapprochement.referenceRefusee));
      }
    });

    test('D2 — la RÉPÉTITION d\'une acquisition identique est un doublon '
        'technique et n\'écrase JAMAIS `acquis_le` (ARB-17)', () async {
      await ecrireT0();
      // ★ La MÊME heure de départ est réutilisée : c'est la condition pour que
      //   le triplet soit réellement identique. Une heure recalculée à la
      //   microseconde près produirait un REPORT d'horaire, cas distinct.
      final DateTime depart = departLointain();
      await ecrireExterne(heureDepart: depart);

      final ResultatRapprochement premier = await rapprocher(
        evenement: EvenementRapprochement.externeAcquis,
        heureDepart: depart,
      );
      expect(premier.issue, IssueRapprochement.qualificationPersistee,
          reason: premier.diagnostic);

      final List<Map<String, Object?>> avant = await depot.requeteBruteParametree(
        'SELECT acquis_le FROM c56_reference_externe',
        const <Object?>[],
      );
      final String acquisOrigine = '${avant.first['acquis_le']}';

      // Seconde acquisition IDENTIQUE (même auteur, même classement).
      final ResultatConservation c2 = await ecrireExterne(heureDepart: depart);
      expect(c2.motif, 'doublon',
          reason: '★ la conservation elle-même reconnaît le doublon : $c2');

      final ResultatRapprochement second = await rapprocher(
        evenement: EvenementRapprochement.externeAcquis,
        heureDepart: depart,
      );
      // ★ Une opération idempotente RÉUSSIE n'est pas une erreur.
      expect(second.issue, IssueRapprochement.dejaQualifie,
          reason: '★ aucun échec : ${second.diagnostic}');
      expect(second.succes, isTrue);
      expect(second.ecritureEffective, isFalse);
      expect(second.defautTechnique, isFalse);
      expect(await compterReferences(), 1);

      final List<Map<String, Object?>> apres = await depot.requeteBruteParametree(
        'SELECT acquis_le FROM c56_reference_externe',
        const <Object?>[],
      );
      expect('${apres.first['acquis_le']}', equals(acquisOrigine),
          reason: '★ ARB-17 : `acquis_le` d\'origine INTACT');
    });

    test('D3 — ★ un REPORT d\'horaire (même triplet, départ différent) est '
        'une RÉUSSITE, pas un échec', () async {
      await ecrireT0();
      final DateTime departInitial =
          DateTime.now().add(const Duration(hours: 6));
      await ecrireExterne(heureDepart: departInitial);

      final ResultatRapprochement premier = await rapprocher(
        evenement: EvenementRapprochement.externeAcquis,
        heureDepart: departInitial,
      );
      expect(premier.issue, IssueRapprochement.qualificationPersistee);

      final List<Map<String, Object?>> avant = await depot.requeteBruteParametree(
        'SELECT acquis_le FROM c56_reference_externe',
        const <Object?>[],
      );
      final String acquisOrigine = '${avant.first['acquis_le']}';

      // ★ La course est REPORTÉE : l'heure applicable change. Aucune écriture
      //   ne doit avoir lieu (acquis_le est la PREUVE), mais l'éligibilité doit
      //   être recalculée. Ce n'est pas un défaut technique.
      final ResultatRapprochement reporte = await rapprocher(
        evenement: EvenementRapprochement.externeAcquis,
        heureDepart: departInitial.add(const Duration(hours: 1)),
      );

      expect(reporte.issue, IssueRapprochement.eligibiliteARecalculer,
          reason: '★ ${reporte.diagnostic}');
      expect(reporte.succes, isTrue,
          reason: '★ un report est un FAIT, pas une panne');
      expect(reporte.defautTechnique, isFalse);
      expect(reporte.ecritureEffective, isFalse,
          reason: '★ aucune écriture : `acquis_le` ne doit pas être écrasé');
      expect(await compterReferences(), 1);

      final List<Map<String, Object?>> apres = await depot.requeteBruteParametree(
        'SELECT acquis_le FROM c56_reference_externe',
        const <Object?>[],
      );
      expect('${apres.first['acquis_le']}', equals(acquisOrigine),
          reason: '★ la preuve temporelle d\'origine est INTACTE');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  F — ÉCHEC DE PERSISTANCE T₀
  // ═══════════════════════════════════════════════════════════════════════
  group('F — échec de la persistance T₀', () {
    test('F1 — T₀ NON écrit : les informations restent conservées, aucune '
        'référence fabriquée, et le rapprochement ultérieur ABOUTIT', () async {
      // 1) Acquisition AVANT tout T₀.
      final ResultatConservation c =
          await ecrireExterne(heureDepart: departLointain());
      expect(c.conserve, isTrue, reason: '$c');

      // 2) La capture T₀ ÉCHOUE : le dépôt structuré est fermé.
      //
      //    ⚠️ ON PASSE PAR `PontElo.fermer()`, PAS PAR `depot.fermer()`.
      //       MESURÉ : `PontElo.ouvrir()` ne réouvre PAS si le chemin n'a pas
      //       changé (`if (_organisation?.cheminBase == org.cheminBase) return
      //       true;`). Fermer `DepotSqlite` dans son dos laisserait donc le
      //       pont croire l'ouverture valide, et toutes les lectures rendraient
      //       zéro ligne SANS erreur — un faux « aucune donnée ».
      await PontElo.instance.fermer();
      final ResultatRaccordementT0 echec =
          await RaccordementCycleT0(depot: depot).capturerSiAbsent(
        _course(),
        partantsProduits: IaPronosticEngine.analyserCourse(_course()),
        instantReference: DateTime.now(),
      );
      // ★ Aucune exception ne remonte : l'échec est NOMMÉ.
      expect(echec.issue, IssueRaccordementT0.incoherence, reason: '$echec');
      expect(echec.reference, isNull,
          reason: '★ aucune référence n\'est annoncée quand l\'écriture échoue');
      expect(echec.captureEffectuee, isFalse);

      // 3) Le dépôt est rouvert : la donnée d'origine est TOUJOURS là.
      expect(await PontElo.instance.ouvrir(racineForcee: racine.path), isTrue);
      depot = PontElo.instance.depotPourSauvegarde!;
      final List<Map<String, Object?>> source =
          await DepotPronosticsExternes.instance.pourCourse(
        dateCourse: _dateIso,
        reunion: kReunion,
        course: kCourse,
      );
      expect(source, hasLength(1),
          reason: '★ §4 — la donnée survit à l\'échec du T₀');

      // 4) Le coordinateur, consulté, ne fabrique AUCUNE référence.
      //
      //    ⚠️ Il est RECONSTRUIT : celui de `setUp` porte le dépôt FERMÉ de
      //       l'étape 2. Le réutiliser mesurerait une fermeture, pas un défaut
      //       de rapprochement — l'erreur a été commise et corrigée ici.
      final CoordinateurRapprochementPmu apresEchec =
          CoordinateurRapprochementPmu(depot: depot);
      final ResultatRapprochement sansRef = await apresEchec.rapprocher(
        evenement: EvenementRapprochement.externeAcquis,
        dateIso: _dateIso,
        reunion: kReunion,
        course: kCourse,
        heureDepartCourante: departLointain(),
        nombrePartants: 9,
      );
      expect(sansRef.issue, IssueRapprochement.sansReferenceT0,
          reason: '★ aucun identifiant fictif : ${sansRef.diagnostic}');
      expect(await compterReferences(), 0);

      // 5) ★ REPRISE : T₀ est enfin écrit, et la qualification aboutit.
      final ResultatRaccordementT0 t0 = await ecrireT0();
      expect(t0.issue, IssueRaccordementT0.captureEcrite, reason: '$t0');

      final ResultatRapprochement repris = await apresEchec.rapprocher(
        evenement: EvenementRapprochement.t0Disponible,
        dateIso: _dateIso,
        reunion: kReunion,
        course: kCourse,
        heureDepartCourante: departLointain(),
        nombrePartants: 9,
      );
      expect(repris.issue, IssueRapprochement.qualificationPersistee,
          reason: '★ après échec, la reprise aboutit : ${repris.diagnostic}');
      expect(await compterReferences(), 1);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  G — ÉCHEC DE LA QUALIFICATION EXTERNE
  // ═══════════════════════════════════════════════════════════════════════
  group('G — échec de la qualification externe', () {
    test('G1 — LECTURE en échec : anomalie NOMMÉE, pas une « absence »',
        () async {
      await ecrireT0();

      // Le dépôt structuré est fermé : `pourCourse` ne peut plus lire. C'est
      // un INCIDENT TECHNIQUE, distinct d'une journée sans publication.
      await PontElo.instance.fermer();

      final ResultatRapprochement r = await coordinateur.rapprocher(
        evenement: EvenementRapprochement.externeAcquis,
        dateIso: _dateIso,
        reunion: kReunion,
        course: kCourse,
        heureDepartCourante: departLointain(),
        nombrePartants: 9,
      );

      // ★ Aucune exception n'est propagée (§7)…
      // ★ …et l'issue n'est PAS `sansInformationExterne`.
      expect(r.issue, isNot(IssueRapprochement.sansInformationExterne),
          reason: '★ un échec de lecture n\'est pas une absence d\'information');
      expect(r.issue, IssueRapprochement.anomalie,
          reason: '★ issue nommée : ${r.issue.name} — ${r.diagnostic}');
      expect(r.defautTechnique, isTrue);
      expect(r.diagnostic.toLowerCase(), contains('lecture'));
    });

    test('G2 — après une lecture en échec, la reprise aboutit sans perte',
        () async {
      await ecrireT0();
      final DateTime depart = departLointain();
      await ecrireExterne(heureDepart: depart);

      // ⚠️ Même remarque qu'en F1 : la fermeture passe par `PontElo`.
      await PontElo.instance.fermer();
      final ResultatRapprochement echec = await coordinateur.rapprocher(
        evenement: EvenementRapprochement.externeAcquis,
        dateIso: _dateIso,
        reunion: kReunion,
        course: kCourse,
        heureDepartCourante: depart,
        nombrePartants: 9,
      );
      expect(echec.issue, IssueRapprochement.anomalie);

      expect(await PontElo.instance.ouvrir(racineForcee: racine.path), isTrue);
      depot = PontElo.instance.depotPourSauvegarde!;

      final ResultatRapprochement repris =
          await CoordinateurRapprochementPmu(depot: depot).rapprocher(
        evenement: EvenementRapprochement.externeAcquis,
        dateIso: _dateIso,
        reunion: kReunion,
        course: kCourse,
        heureDepartCourante: depart,
        nombrePartants: 9,
      );
      expect(repris.issue, IssueRapprochement.qualificationPersistee,
          reason: '★ reprise idempotente : ${repris.diagnostic}');
      expect(await compterReferences(), 1);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  H — IDENTITÉ DIVERGENTE OU AMBIGUË
  // ═══════════════════════════════════════════════════════════════════════
  group('H — identité divergente : refus avec diagnostic', () {
    test('H1 — date mal formée : refus, aucune écriture, aucune exception',
        () async {
      await ecrireT0();
      await ecrireExterne(heureDepart: departLointain());

      final ResultatRapprochement r = await coordinateur.rapprocher(
        evenement: EvenementRapprochement.externeAcquis,
        dateIso: '22/11/2026', // format non ISO
        reunion: kReunion,
        course: kCourse,
        heureDepartCourante: departLointain(),
        nombrePartants: 9,
      );
      expect(r.issue, IssueRapprochement.identiteIndeterminee,
          reason: '★ ${r.diagnostic}');
      expect(r.cleIdentite, isNull);
      expect(r.diagnostic, contains('date_format_invalide'));
      expect(await compterReferences(), 0,
          reason: '★ aucune association sur une identité indéterminée');
    });

    test('H2 — numéro de course nul : refus par `numero_non_positif`', () async {
      final ResultatRapprochement r = await coordinateur.rapprocher(
        evenement: EvenementRapprochement.t0Disponible,
        dateIso: _dateIso,
        reunion: kReunion,
        course: 0,
        heureDepartCourante: departLointain(),
        nombrePartants: 9,
      );
      expect(r.issue, IssueRapprochement.identiteIndeterminee);
      expect(r.diagnostic, contains('numero_non_positif'));
    });

    test('H3 — ★ une AUTRE course (même date, autre réunion) n\'est PAS '
        'associée : l\'identité ne se réduit pas au nom ni à l\'hippodrome',
        () async {
      await ecrireT0();
      await ecrireExterne(heureDepart: departLointain());
      final ResultatRapprochement ok = await rapprocher(
        evenement: EvenementRapprochement.externeAcquis,
        heureDepart: departLointain(),
      );
      expect(ok.issue, IssueRapprochement.qualificationPersistee);
      expect(await compterReferences(), 1);

      // Même date, MÊME hippodrome, MÊME discipline, MAIS autre réunion.
      final ResultatRapprochement autre = await coordinateur.rapprocher(
        evenement: EvenementRapprochement.externeAcquis,
        dateIso: _dateIso,
        reunion: kReunion + 1,
        course: kCourse,
        heureDepartCourante: departLointain(),
        nombrePartants: 9,
      );
      expect(autre.issue, IssueRapprochement.sansReferenceT0,
          reason: '★ l\'autre course n\'a pas de T₀ : aucune référence ne lui '
              'est rattachée — ${autre.diagnostic}');
      expect(autre.cleIdentite, isNot(equals(ok.cleIdentite)),
          reason: '★ deux identités canoniques DISTINCTES');
      expect(await compterReferences(), 1,
          reason: '★ le nombre de références n\'a pas bougé');
    });

    test('H4 — le contexte de programme AMBIGU est refusé (deux réunions du '
        'même code)', () {
      final List<ZtReunion> programmeAmbigue = <ZtReunion>[
        ..._programme(),
        ZtReunion(
          code: 'R$kReunion',
          lieu: 'AUTRE',
          discipline: 'Trot',
          dateStr: _dateStr,
          courses: <ZtCourse>[_course(heure: '18:00')],
        ),
      ];
      final ContexteCoursePmu ctx =
          CoordinateurRapprochementPmu.resoudreContexteDepuisProgramme(
        reunions: programmeAmbigue,
        dateIso: _dateIso,
        reunion: kReunion,
        course: kCourse,
      );
      expect(ctx.trouvee, isFalse, reason: '★ ${ctx.motif}');
      expect(ctx.heureDepartCourante, isNull,
          reason: '★ aucune heure choisie arbitrairement');
      expect(ctx.nombrePartants, isNull);
      expect(ctx.motif, contains('ambigu'));
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  I — LES TROIS ÉTATS true / false / null SONT CONSERVÉS
  // ═══════════════════════════════════════════════════════════════════════
  group('I — tri-état de la disponibilité, jamais réduit à deux valeurs', () {
    test('I1 — acquisition LOINTAINE dans le temps ⇒ disponible = 1', () async {
      await ecrireT0();
      await ecrireExterne(heureDepart: departLointain());
      final ResultatRapprochement r = await rapprocher(
        evenement: EvenementRapprochement.externeAcquis,
        heureDepart: departLointain(),
      );
      expect(r.issue, IssueRapprochement.qualificationPersistee, reason: '${r.diagnostic}');

      final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
        'SELECT disponible_avant_t10 FROM c56_reference_externe',
        const <Object?>[],
      );
      expect((l.first['disponible_avant_t10'] as num).toInt(), 1);
    });

    test('I2 — acquisition à MOINS de 10 minutes ⇒ indisponible = 0, et '
        'AUCUNE référence exploitable', () async {
      await ecrireT0();
      final ResultatConservation c =
          await ecrireExterne(heureDepart: departImminent());
      expect(c.conserve, isTrue, reason: '$c');

      final DateTime immin = DateTime.now().add(const Duration(minutes: 5));
      final ResultatRapprochement r = await rapprocher(
        evenement: EvenementRapprochement.externeAcquis,
        heureDepart: immin,
      );

      // ★ §6 — l'information est CONSERVÉE mais JAMAIS persistée comme
      //   exploitable : c'est la garantie mécanique qu'elle ne peut pas être
      //   relue plus tard comme une référence admissible.
      expect(r.issue, IssueRapprochement.aucuneInformationExploitable,
          reason: '★ ${r.diagnostic}');
      expect(r.qualification!.ecartes, hasLength(1));
      expect(r.qualification!.retenus, isEmpty);
      expect(await compterReferences(), 0,
          reason: '★ RIEN n\'est écrit comme exploitable');
    });

    test('I3 — ★ départ INCONNU ⇒ indéterminé ⇒ `null` en base, JAMAIS 0 ni 1',
        () async {
      // ★ L'heure de départ n'est PAS fournie à l'écriture : c'est le cas
      //   `depart_inconnu`, obtenu sans inventer d'heure.
      await ecrireT0();
      await ecrireExterne(heureDepart: null);

      // ★ Et la qualification reçoit elle aussi `null` : aucune heure n'est
      //   déduite du programme ni de l'horloge.
      final ResultatRapprochement r = await coordinateur.rapprocher(
        evenement: EvenementRapprochement.externeAcquis,
        dateIso: _dateIso,
        reunion: kReunion,
        course: kCourse,
        heureDepartCourante: null,
        nombrePartants: 9,
      );

      // ★ §3 — « Lorsque l'heure de départ est inconnue, ne jamais déclarer une
      //   acquisition admissible. »
      expect(r.qualification!.verdictT10!.disponibilite,
          DisponibiliteT10.indetermine,
          reason: '★ jamais `disponible` sans heure de départ');
      expect(r.issue, IssueRapprochement.aucuneInformationExploitable,
          reason: '${r.diagnostic}');
      expect(await compterReferences(), 0,
          reason: '★ aucune référence écrite sur une preuve inexistante');

      // ★ La donnée est néanmoins CONSERVÉE dans son dépôt d'origine.
      final List<Map<String, Object?>> source =
          await DepotPronosticsExternes.instance.pourCourse(
        dateCourse: _dateIso,
        reunion: kReunion,
        course: kCourse,
      );
      expect(source, hasLength(1),
          reason: '★ conservation garantie malgré l\'indétermination');
      expect(source.first['preuveTemporelle'], 'depart_inconnu',
          reason: '★ la preuve temporelle dit la VÉRITÉ : non concluante');
      expect(source.first['utilisableAvantCourse'], anyOf(false, 0),
          reason: '★ et la donnée n\'est pas déclarée utilisable');
    });

    test('I4 — ★ l\'indétermination est RÉVERSIBLE : dès que le départ devient '
        'authentiquement connu, la qualification aboutit', () async {
      await ecrireT0();
      await ecrireExterne(heureDepart: null);

      final ResultatRapprochement indetermine =
          await coordinateur.rapprocher(
        evenement: EvenementRapprochement.externeAcquis,
        dateIso: _dateIso,
        reunion: kReunion,
        course: kCourse,
        heureDepartCourante: null,
        nombrePartants: 9,
      );
      expect(indetermine.issue, IssueRapprochement.aucuneInformationExploitable);
      expect(await compterReferences(), 0);

      // ★ Le contexte temporel devient disponible : le programme chargé publie
      //   désormais l'heure de départ. Aucune écriture n'a eu lieu entre-temps,
      //   et surtout `acquis_le` n'a PAS été retouché.
      final List<Map<String, Object?>> avant =
          await DepotPronosticsExternes.instance.pourCourse(
        dateCourse: _dateIso,
        reunion: kReunion,
        course: kCourse,
      );
      final String acquisOrigine = '${avant.first['acquisLe']}';

      final DateTime depart = departLointain();
      final ResultatRapprochement qualifie =
          await CoordinateurRapprochementPmu(depot: depot).rapprocher(
        evenement: EvenementRapprochement.externeAcquis,
        dateIso: _dateIso,
        reunion: kReunion,
        course: kCourse,
        heureDepartCourante: depart,
        nombrePartants: 9,
      );
      expect(qualifie.issue, IssueRapprochement.qualificationPersistee,
          reason: '★ qualification ultérieure possible : ${qualifie.diagnostic}');
      expect(await compterReferences(), 1);

      // ★ Aucune modification de l'heure RÉELLE d'acquisition.
      final List<Map<String, Object?>> apres =
          await DepotPronosticsExternes.instance.pourCourse(
        dateCourse: _dateIso,
        reunion: kReunion,
        course: kCourse,
      );
      expect('${apres.first['acquisLe']}', equals(acquisOrigine),
          reason: '★ `acquis_le` jamais retouché par la qualification');
    });

    test('I5 — le contexte de programme rend l\'heure RÉELLE et le nombre de '
        'partants, sans rien inventer', () {
      final ContexteCoursePmu ctx =
          CoordinateurRapprochementPmu.resoudreContexteDepuisProgramme(
        reunions: _programme(heure: '20:00', nbPartants: 9),
        dateIso: _dateIso,
        reunion: kReunion,
        course: kCourse,
      );
      expect(ctx.trouvee, isTrue, reason: ctx.motif);
      expect(ctx.nombrePartants, 9);
      expect(ctx.heureDepartCourante, isNotNull);
      expect(ctx.heureDepartCourante!.hour, 20);
      expect(ctx.heureDepartCourante!.minute, 0);
    });

    test('I6 — une course ABSENTE du programme rend un contexte nul, jamais '
        'des valeurs de repli', () {
      final ContexteCoursePmu absent =
          CoordinateurRapprochementPmu.resoudreContexteDepuisProgramme(
        reunions: _programme(),
        dateIso: _dateIso,
        reunion: kReunion,
        course: 99,
      );
      expect(absent.trouvee, isFalse);
      expect(absent.heureDepartCourante, isNull);
      expect(absent.nombrePartants, isNull);

      // Un programme d'un AUTRE jour ne doit pas prêter son heure de départ.
      final ContexteCoursePmu autreJour =
          CoordinateurRapprochementPmu.resoudreContexteDepuisProgramme(
        reunions: _programme(),
        dateIso: '2020-01-01',
        reunion: kReunion,
        course: kCourse,
      );
      expect(autreJour.trouvee, isFalse);
      expect(autreJour.heureDepartCourante, isNull);
      expect(autreJour.motif, contains('2020-01-01'));
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  J — ACTUALISATION ADMISSIBLE AVANT ET À T−10
  // ═══════════════════════════════════════════════════════════════════════
  group('J — actualisation admissible avant et à T−10', () {
    test('J1 — avant T−10 : une SECONDE information d\'un autre auteur est '
        'admise et écrite', () async {
      await ecrireT0();
      final DateTime depart = departLointain();
      await ecrireExterne(heureDepart: depart, auteur: 'DATAHIPPIQUE');

      final ResultatRapprochement un = await rapprocher(
        evenement: EvenementRapprochement.externeAcquis,
        heureDepart: depart,
      );
      expect(un.issue, IssueRapprochement.qualificationPersistee);

      // ★ Un AVIS DIFFÉRENT (autre auteur) est une information distincte.
      await ecrireExterne(
        heureDepart: depart,
        auteur: 'AUTRE_AUTEUR',
        classement: const <int>[2, 5, 1, 9, 7],
      );
      final ResultatRapprochement deux = await rapprocher(
        evenement: EvenementRapprochement.externeAcquis,
        heureDepart: depart,
      );
      expect(deux.issue, IssueRapprochement.qualificationPersistee,
          reason: '★ ${deux.diagnostic}');
      expect(await compterReferences(), 2,
          reason: '★ deux auteurs ⇒ deux références distinctes, jamais fusionnées');
    });

    test('J2 — ★ l\'ÉGALITÉ exacte à T−10 est ADMISE', () async {
      await ecrireT0();
      final DateTime depart = DateTime.now().add(const Duration(hours: 1));
      await ecrireExterne(heureDepart: depart);

      // L'acquisition a eu lieu MAINTENANT, donc la marge réelle est d'environ
      // 60 min. Pour tester l'ÉGALITÉ, on qualifie avec un départ tel que la
      // marge vaille EXACTEMENT la fenêtre : depart − acquis = 10 min.
      final List<Map<String, Object?>> l =
          await DepotPronosticsExternes.instance.pourCourse(
        dateCourse: _dateIso,
        reunion: kReunion,
        course: kCourse,
      );
      final DateTime acquis = DateTime.parse('${l.first['acquisLe']}');
      final DateTime departEgal =
          acquis.add(const Duration(minutes: 10));

      final ResultatRapprochement r = await rapprocher(
        evenement: EvenementRapprochement.externeAcquis,
        heureDepart: departEgal,
      );
      expect(r.qualification!.verdictT10!.disponibilite,
          DisponibiliteT10.disponible,
          reason: '★ marge exactement 10 min ⇒ DISPONIBLE (égalité admise)');
      expect(r.qualification!.verdictT10!.margeMinutes, 10);
      expect(await compterReferences(), 1);
    });
  });

  group('E — redémarrage entre les deux événements', () {
    test('E1 — acquisition, REDÉMARRAGE, puis T₀ : la qualification aboutit',
        () async {
      await ecrireExterne(heureDepart: departLointain());
      final ResultatRapprochement avant =
          await rapprocher(
        evenement: EvenementRapprochement.externeAcquis,
        heureDepart: departLointain(),
      );
      expect(avant.issue, IssueRapprochement.sansReferenceT0);

      // ── REDÉMARRAGE SIMULÉ : le dépôt est fermé puis réouvert sur le même
      //    chemin, et le coordinateur est reconstruit (aucun état en RAM).
      await PontElo.instance.fermer();
      expect(await PontElo.instance.ouvrir(racineForcee: racine.path), isTrue);
      depot = PontElo.instance.depotPourSauvegarde!;
      final CoordinateurRapprochementPmu apresRedemarrage =
          CoordinateurRapprochementPmu(depot: depot);

      final ResultatRaccordementT0 t0 = await ecrireT0();
      expect(t0.issue, IssueRaccordementT0.captureEcrite, reason: '$t0');

      final ResultatRapprochement r = await apresRedemarrage.rapprocher(
        evenement: EvenementRapprochement.t0Disponible,
        dateIso: _dateIso,
        reunion: kReunion,
        course: kCourse,
        heureDepartCourante: departLointain(),
        nombrePartants: 9,
      );
      expect(r.issue, IssueRapprochement.qualificationPersistee,
          reason: '★ le coordinateur ne conserve AUCUN état en mémoire : '
              '${r.diagnostic}');
      expect(await compterReferences(), 1);
    });

    test('E2 — le VERROU survit au redémarrage (raccordement 4)', () async {
      final ResultatRaccordementT0 t0 = await ecrireT0();
      final DateTime depart = DateTime.now().subtract(const Duration(minutes: 1));

      final ResultatVerrouT10 pose =
          await RaccordementT10(depot: depot).appliquerVerrou(
        cleIdentite: t0.cleIdentite!,
        heureDepart: depart,
        instant: DateTime.now(),
      );
      expect(pose.verrouille, isTrue, reason: '${pose.diagnostic}');
      expect(pose.ecrit, isTrue);
      expect(await compterVerrous(), 1);

      await PontElo.instance.fermer();
      expect(await PontElo.instance.ouvrir(racineForcee: racine.path), isTrue);
      depot = PontElo.instance.depotPourSauvegarde!;

      final ResultatVerrouT10? relu =
          await RaccordementT10(depot: depot).relireVerrou(
        cleIdentite: t0.cleIdentite!,
        heureDepart: depart,
      );
      expect(relu, isNotNull, reason: '★ le verrou est RELU après redémarrage');
      expect(relu!.verrouille, isTrue);
      expect(relu.instantVerrouillage!.toUtc(),
          equals(pose.instantVerrouillage!.toUtc()),
          reason: '★ l\'instant d\'origine est conservé, jamais réécrit');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  OUTILS DU RACCORDEMENT 4 — la clôture par le DÉCLENCHEUR RÉEL
  //
  //  ⚠️ Aucune de ces aides n'appelle `appliquerVerrou` à la main : elles
  //     passent toutes par `ClotureTemporellePronostic`, c'est-à-dire par le
  //     mécanisme effectivement branché dans `DataRefreshService`. Un appel
  //     direct prouverait que la méthode fonctionne, pas que la production
  //     l'invoque.
  // ═══════════════════════════════════════════════════════════════════════

  /// Départ réel de la course telle que la décrit `_course()`.
  ///
  /// ⚠️ LU DEPUIS `ZtCourse.heureDateTime`, c'est-à-dire depuis l'heure
  ///    EFFECTIVEMENT INTERPRÉTÉE par les modèles (qui recombine `dateStr` et
  ///    `heure`). Reconstruire une frontière par un calcul parallèle
  ///    reviendrait à mesurer autre chose que ce que la production lit.
  DateTime departDeLaCourse({String? heure}) =>
      _course(heure: heure).heureDateTime;

  /// Clôture appliquée au PROGRAMME, avec l'instant fourni.
  ///
  /// `instant` est le point d'injection EXISTANT de `appliquerCourse` : aucun
  /// recours à l'horloge réelle n'est nécessaire, et aucun n'est ajouté.
  Future<ResultatCloture> cloturer({
    required DateTime instant,
    ZtCourse? course,
  }) {
    return ClotureTemporellePronostic(depot: depot).appliquerCourse(
      course: course ?? _course(),
      dateStrReunion: _dateStr,
      reunion: kReunion,
      instant: instant,
    );
  }

  /// Instant situé EXACTEMENT à T−10 du départ de la course.
  DateTime instantEgalT10({String? heure}) =>
      departDeLaCourse(heure: heure)
          .subtract(const Duration(minutes: 10));

  /// Instant situé 1 minute AVANT T−10 (le pronostic peut encore évoluer).
  DateTime instantAvantT10({String? heure}) => instantEgalT10(
        heure: heure,
      ).subtract(const Duration(minutes: 1));

  /// Instant situé 1 minute APRÈS T−10 (le pronostic est figé).
  DateTime instantApresT10({String? heure}) =>
      instantEgalT10(heure: heure).add(const Duration(minutes: 1));

  /// Politique de sélection du pronostic, lue pour mesurer qu'elle ne bouge pas.
  ///
  /// ★ `analyserCourse` trie par score DÉCROISSANT : `partants.first` n'est PAS
  ///   le cheval n°1. C'est exactement ce que ce relevé conserve, et c'est
  ///   pourquoi il porte sur une liste ORDONNÉE et non sur un ensemble.
  ///
  /// ⚠️ `numero` est un `String` dans le moteur : le convertir en `int` ici
  ///    a produit l'erreur mesurée `type 'String' is not a subtype of type
  ///    'int'`. On conserve donc la forme réelle, sans conversion.
  List<String> selectionPronostique() => IaPronosticEngine.analyserCourse(
        _course(),
      )
          .map((dynamic p) => p.numero as String)
          .toList(growable: false);

  /// Provider PMU construit avec le RÉSEAU SIMULÉ.
  ///
  /// ⚠️ DÉFAUT DE HARNAIS MESURÉ : `PmuProvider()` déclenche `loadProgramme()`
  ///    dans son constructeur. Sous `flutter_test`, toute requête HTTP réelle
  ///    rend **400** ; `_loadSavedPredictions()` restait alors EN COURS au
  ///    moment où le test appelait `addPrediction` / `reloadPredictions`, et
  ///    ce dernier balayait la liste en la vidant. Le pari était donc écrit
  ///    puis RELU comme absent — un faux négatif de harnais, pas un défaut de
  ///    production.
  ///
  ///    Correctif : client simulé « programme vide » (le contrat minimal de
  ///    l'endpoint), et attente explicite de la fin du chargement initial.
  ///    AUCUNE assertion n'est affaiblie : le réseau est simulé, pas supprimé.
  Future<PmuProvider> creerProvider() async {
    final http.Client clientSimule = MockClient((http.Request request) async {
      return http.Response(
        jsonEncode(<String, Object?>{
          'programme': <String, Object?>{'reunions': <Object?>[]},
        }),
        200,
        headers: const <String, String>{'content-type': 'application/json'},
      );
    });
    final PmuProvider provider = await http.runWithClient(() async {
      final PmuProvider p = PmuProvider();
      // Le chargement initial du constructeur doit être TERMINÉ avant toute
      // écriture : sinon la relecture écrase ce que le test vient d'ajouter.
      await p.sauvegardeTerminee();
      await p.reloadPredictions();
      return p;
    }, () => clientSimule);
    return provider;
  }

  /// Relit les prédictions depuis le DISQUE, dans une instance NEUVE.
  Future<List<UserPrediction>> predictionsDepuisDisque() async {
    final http.Client clientSimule = MockClient((http.Request request) async {
      return http.Response(
        jsonEncode(<String, Object?>{
          'programme': <String, Object?>{'reunions': <Object?>[]},
        }),
        200,
        headers: const <String, String>{'content-type': 'application/json'},
      );
    });
    return http.runWithClient(() async {
      final PmuProvider neuf = PmuProvider();
      await neuf.reloadPredictions();
      final List<UserPrediction> l = neuf.predictions.toList();
      // ⚠️ DÉFAUT DE HARNAIS MESURÉ ET CORRIGÉ ICI : fermer le provider
      //    immédiatement déclenchait
      //        « A PmuProvider was used after being disposed »
      //    parce que `loadProgramme()`, lancé par le CONSTRUCTEUR, appelle
      //    `notifyListeners()` après un `await` — donc APRÈS mon `dispose()`.
      //    Ce n'était pas un défaut du provider : c'était moi qui fermais un
      //    objet encore en cours d'utilisation. On laisse donc le chargement
      //    initial se terminer avant de fermer. Aucune assertion n'est
      //    touchée : seule la fermeture est déplacée.
      await Future<void>.delayed(const Duration(milliseconds: 50));
      neuf.dispose();
      return l;
    }, () => clientSimule);
  }

  // ═══════════════════════════════════════════════════════════════════════
  //  K — VERROUILLAGE SANS AUCUNE ACQUISITION PMU  (≈ PMU-3)
  //  §5 : « ne pas dépendre exclusivement d'une acquisition PMU ».
  // ═══════════════════════════════════════════════════════════════════════
  group('K — le verrou est posé SANS aucune acquisition PMU', () {
    test('K1 — T₀ seul, aucune acquisition : le verrou est posé quand même',
        () async {
      final ResultatRaccordementT0 t0 = await ecrireT0();
      expect(t0.issue, IssueRaccordementT0.captureEcrite, reason: '$t0');

      // ★ PREUVE D'INDÉPENDANCE : rien n'a été acquis à ce stade.
      expect(await compterReferences(), 0,
          reason: '★ aucune référence externe n\'existe : indépendance réelle');

      final ResultatCloture c = await cloturer(instant: instantApresT10());
      expect(c.verrousPoses, 1, reason: '${c.diagnostic}');
      expect(c.ecritureEffective, isTrue);
      expect(c.defautTechnique, isFalse);
      expect(await compterVerrous(), 1,
          reason: '★ le verrou est posé SANS aucune acquisition PMU');
      expect(await compterReferences(), 0,
          reason: '★ la clôture n\'a créé AUCUNE référence externe');
    });

    test('K2 — sans T₀, la clôture ne fabrique AUCUNE référence', () async {
      // Aucun T₀ n'a été écrit : il n'y a pas de pronostic à figer.
      final ResultatCloture c = await cloturer(instant: instantApresT10());
      expect(c.verrousPoses, 0);
      expect(c.ecritureEffective, isFalse,
          reason: '★ rien n\'est annoncé comme écrit');
      expect(c.issues.values, contains(IssueCloture.sansReferenceT0),
          reason: '★ l\'absence de T₀ est NOMMÉE, pas confondue avec un échec : '
              '${c.diagnostic}');
      expect(c.defautTechnique, isFalse,
          reason: '★ « rien à figer » n\'est pas un défaut technique');
      expect(await compterVerrous(), 0);
      expect(await compterT0(), 0);
    });

    test('K3 — départ INCONNU : aucune décision, aucun verrou inventé',
        () async {
      // `dateStr` non exploitable ⇒ `heureDateTime` rend la SENTINELLE 2000.
      final ZtCourse sansDate = _course();
      sansDate.dateStr = '';

      final ResultatCloture c = await cloturer(
        instant: instantApresT10(),
        course: sansDate,
      );
      expect(c.issues.values, contains(IssueCloture.departIndetermine),
          reason: '★ la sentinelle est REFUSÉE, jamais prise pour une heure');
      expect(c.verrousPoses, 0);
      expect(c.examinees, 0,
          reason: '★ une course sans départ n\'est pas « examinée » : '
              'il n\'y a rien à décider');
      expect(await compterVerrous(), 0);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  L — ACQUISITION APRÈS VERROUILLAGE : LE PRONOSTIC EST INCHANGÉ
  //  (≈ PMU-3 / PMU-4)
  // ═══════════════════════════════════════════════════════════════════════
  group('L — acquisition après verrouillage : pronostic inchangé', () {
    test('L1 — le T₀ verrouillé n\'est PAS réécrit par une acquisition tardive',
        () async {
      final ResultatRaccordementT0 t0 = await ecrireT0();
      expect(t0.issue, IssueRaccordementT0.captureEcrite);

      final List<Map<String, Object?>> avant = await depot
          .requeteBruteParametree(
        'SELECT empreinte, contenu, instant_t0 FROM c56_pronostic_initial '
        'WHERE cle_identite = ?',
        <Object?>[t0.cleIdentite!],
      );
      expect(avant, hasLength(1));
      final Object? empreinteAvant = avant.first['empreinte'];
      final Object? contenuAvant = avant.first['contenu'];
      final Object? instantAvant = avant.first['instant_t0'];

      // 1) Verrou posé APRÈS T−10.
      final ResultatCloture c1 = await cloturer(instant: instantApresT10());
      expect(c1.verrousPoses, 1, reason: '${c1.diagnostic}');

      // 2) Une acquisition externe arrive APRÈS le verrouillage, avec un
      //    classement DIFFÉRENT de celui qui aurait prévalu avant.
      final ResultatConservation cons = await ecrireExterne(
        classement: const <int>[1, 9, 2, 7, 5],
        heureDepart: departDeLaCourse(),
      );
      expect(cons.conserve, isTrue,
          reason: '★ la donnée tardive est CONSERVÉE, jamais détruite');

      // 3) Le rapprochement est exercé : il ne doit rien casser.
      await rapprocher(
        evenement: EvenementRapprochement.externeAcquis,
        heureDepart: departDeLaCourse(),
      );

      // 4) Le pronostic T₀ est BIT POUR BIT inchangé.
      final List<Map<String, Object?>> apres = await depot
          .requeteBruteParametree(
        'SELECT empreinte, contenu, instant_t0 FROM c56_pronostic_initial '
        'WHERE cle_identite = ?',
        <Object?>[t0.cleIdentite!],
      );
      expect(apres, hasLength(1), reason: '★ toujours UNE seule ligne T₀');
      expect(apres.first['empreinte'], empreinteAvant,
          reason: '★ l\'empreinte du pronostic est INCHANGÉE');
      expect(apres.first['contenu'], contenuAvant,
          reason: '★ le contenu du pronostic est INCHANGÉ');
      expect(apres.first['instant_t0'], instantAvant,
          reason: '★ l\'instant T₀ est INCHANGÉ (aucune antidatation)');

      // 5) La donnée tardive est bien LÀ, conservée et datée.
      expect(await compterReferences(), 1,
          reason: '★ la donnée post-T−10 est conservée ET qualifiée');
    });

    test('L2 — une acquisition NE RÉÉCRIT PAS l\'instant d\'origine du verrou',
        () async {
      await ecrireT0();

      final ResultatCloture c1 = await cloturer(instant: instantApresT10());
      expect(c1.verrousPoses, 1);

      final List<Map<String, Object?>> v1 = await depot
          .requeteBruteParametree(
        'SELECT instant_verrouillage, cible_t10 FROM c56_verrou',
        const <Object?>[],
      );
      expect(v1, hasLength(1));

      // Une acquisition, puis une SECONDE clôture plus tardive.
      await ecrireExterne(heureDepart: departDeLaCourse());
      final ResultatCloture c2 = await cloturer(
        instant: instantApresT10().add(const Duration(minutes: 30)),
      );

      expect(c2.verrousDejaPoses, 1,
          reason: '★ verrou déjà posé ⇒ SUCCÈS, jamais un échec : '
              '${c2.diagnostic}');
      expect(c2.verrousPoses, 0);
      expect(c2.ecritureEffective, isFalse,
          reason: '★ aucune écriture annoncée à tort');
      expect(c2.defautTechnique, isFalse);

      final List<Map<String, Object?>> v2 = await depot
          .requeteBruteParametree(
        'SELECT instant_verrouillage, cible_t10 FROM c56_verrou',
        const <Object?>[],
      );
      expect(v2, hasLength(1));
      expect(v2.first['instant_verrouillage'], v1.first['instant_verrouillage'],
          reason: '★ l\'instant d\'origine du verrou est CONSERVÉ');
      expect(await compterVerrous(), 1);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  M — L'ACQUISITION CONTINUE APRÈS VALIDATION D'UN PARI (≈ PMU-1)
  //  §4 : « indépendance effective de l'acquisition PMU »
  // ═══════════════════════════════════════════════════════════════════════
  group('M — l\'acquisition reste indépendante d\'un pari', () {
    test('M1 — un pari validé ne bloque ni la clôture ni l\'acquisition',
        () async {
      final ResultatRaccordementT0 t0 = await ecrireT0();

      // ── Le pari est écrit par le service RÉEL (SharedPreferences). ────
      final PmuProvider provider = await creerProvider();
      provider.addPrediction(UserPrediction(
        id: 'pred_arb53_1',
        dateStr: _dateStr,
        numReunion: kReunion,
        numCourse: kCourse,
        nomCourse: 'PRIX_ARB53',
        hippodrome: 'VINCENNES',
        numeroCheval: 5,
        nomCheval: 'CHEVAL_5',
        cote: 6.5,
        typePari: 'Simple Gagnant',
        createdAt: DateTime.now(),
      ));
      await provider.sauvegardeTerminee();
      expect(provider.hasPredictionForCourse(kReunion, kCourse), isTrue);

      // ── La clôture s'applique MALGRÉ le pari, sans le lire. ───────────
      final ResultatCloture c = await cloturer(instant: instantApresT10());
      expect(c.verrousPoses, 1,
          reason: '★ le pari n\'empêche RIEN : ${c.diagnostic}');
      expect(await compterVerrous(), 1);

      // ── L'acquisition externe continue après la validation. ───────────
      final ResultatConservation cons = await ecrireExterne(
        heureDepart: departDeLaCourse(),
      );
      expect(cons.conserve, isTrue,
          reason: '★ l\'acquisition PMU N\'EST PAS interrompue par le pari');

      // ── Le pari est TOUJOURS là, intact. ─────────────────────────────
      expect(provider.hasPredictionForCourse(kReunion, kCourse), isTrue,
          reason: '★ le pari survit à la clôture');
      expect(provider.predictions, hasLength(1));
      expect(provider.predictions.first.numeroCheval, 5);
      expect(t0.cleIdentite, isNotNull);

      provider.dispose();
    });

    test('M2 — l\'acquisition continue MÊME si le verrou est déjà posé',
        () async {
      await ecrireT0();
      await cloturer(instant: instantApresT10());
      expect(await compterVerrous(), 1);

      // Deux acquisitions successives APRÈS le verrou : un premier
      // classement, puis un second DIFFÉRENT (nouvelle acquisition utile).
      final ResultatConservation a = await ecrireExterne(
        classement: const <int>[5, 2, 7, 1, 9],
        heureDepart: departDeLaCourse(),
      );
      expect(a.conserve, isTrue, reason: '★ première acquisition acceptée');

      final ResultatConservation b = await ecrireExterne(
        classement: const <int>[7, 5, 1, 2, 9],
        heureDepart: departDeLaCourse(),
      );
      expect(b.conserve, isTrue,
          reason: '★ seconde acquisition CONSERVÉE : le verrou n\'arrête pas '
              'l\'acquisition, il fige le PRONOSTIC');

      expect(await compterVerrous(), 1,
          reason: '★ le verrou reste UNIQUE');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  N — AUCUNE MODIFICATION AUTOMATIQUE D'UN PARI (≈ PMU-5)
  // ═══════════════════════════════════════════════════════════════════════
  group('N — aucun pari n\'est modifié automatiquement', () {
    test('N1 — la clôture et une donnée tardive laissent le pari INTACT',
        () async {
      await ecrireT0();

      final PmuProvider provider = await creerProvider();
      final UserPrediction pari = UserPrediction(
        id: 'pred_arb53_2',
        dateStr: _dateStr,
        numReunion: kReunion,
        numCourse: kCourse,
        nomCourse: 'PRIX_ARB53',
        hippodrome: 'VINCENNES',
        numeroCheval: 2,
        nomCheval: 'CHEVAL_2',
        cote: 4.25,
        typePari: 'Simple Placé',
        createdAt: DateTime(2026, 12, 1, 9, 30),
      );
      provider.addPrediction(pari);
      await provider.sauvegardeTerminee();

      // Relevé AVANT toute clôture / acquisition.
      final UserPrediction avant = provider.getPredictionForCourse(
        kReunion,
        kCourse,
      )!;
      final Object? avantCheval = avant.numeroCheval;
      final Object? avantType = avant.typePari;
      final Object? avantCote = avant.cote;
      final Object? avantCree = avant.createdAt;
      final Object? avantIsCorrect = avant.isCorrect;
      final Object? avantGain = avant.gainRealise;
      final Object? avantMise = avant.montantMise;

      // Clôture + météo tardive + rapprochement.
      await cloturer(instant: instantApresT10());
      await ecrireExterne(
        classement: const <int>[9, 1, 2, 5, 7],
        heureDepart: departDeLaCourse(),
      );
      await rapprocher(
        evenement: EvenementRapprochement.externeAcquis,
        heureDepart: departDeLaCourse(),
      );

      // Le pari est INCHANGÉ, champ par champ.
      final UserPrediction apres = provider.getPredictionForCourse(
        kReunion,
        kCourse,
      )!;
      expect(apres.numeroCheval, avantCheval,
          reason: '★ le cheval joué n\'est jamais substitué');
      expect(apres.typePari, avantType);
      expect(apres.cote, avantCote,
          reason: '★ la cote enregistrée au pari n\'est jamais réécrite');
      expect(apres.createdAt, avantCree);
      expect(apres.isCorrect, avantIsCorrect,
          reason: '★ le verdict n\'est pas fabriqué par la clôture');
      expect(apres.gainRealise, avantGain,
          reason: '★ aucun gain n\'est calculé par la clôture');
      expect(apres.montantMise, avantMise);

      // Et le pari a bien survécu à l'aller-retour disque : on le vérifie
      // dans une instance NEUVE, pas dans la RAM de celle qui l'a écrit.
      final List<UserPrediction> surDisque = await predictionsDepuisDisque();
      final UserPrediction relu = surDisque.firstWhere(
        (UserPrediction p) =>
            p.numReunion == kReunion && p.numCourse == kCourse,
        orElse: () => throw StateError('★ le pari a DISPARU du disque'),
      );
      expect(relu.numeroCheval, avantCheval);
      expect(relu.typePari, avantType);
      expect(relu.cote, avantCote);
      expect(relu.isCorrect, avantIsCorrect);
      expect(relu.gainRealise, avantGain);

      provider.dispose();
    });

    test('N2 — une écriture de pari REFUSÉE n\'est pas présentée comme réussie',
        () async {
      final PmuProvider provider = await creerProvider();
      await provider.reloadPredictions();
      final int avant = provider.predictions.length;

      provider.refuserProchaineEcriturePourTest();
      provider.addPrediction(UserPrediction(
        id: 'pred_arb53_3',
        dateStr: _dateStr,
        numReunion: kReunion,
        numCourse: kCourse,
        nomCourse: 'PRIX_ARB53',
        hippodrome: 'VINCENNES',
        numeroCheval: 7,
        nomCheval: 'CHEVAL_7',
        cote: 9.0,
        typePari: 'Couplé Gagnant',
        createdAt: DateTime.now(),
      ));
      await provider.sauvegardeTerminee();

      // ★ L'écriture a été REFUSÉE par le support : le disque ne doit pas
      //   contenir le ticket. On le vérifie par une instance NEUVE qui relit
      //   depuis SharedPreferences — pas depuis la RAM de l'instance.
      final List<UserPrediction> surDisque = await predictionsDepuisDisque();
      expect(surDisque.length, avant,
          reason: '★ l\'écriture refusée n\'a laissé AUCUNE trace sur disque');
      expect(
          surDisque.any((UserPrediction p) =>
              p.numReunion == kReunion && p.numCourse == kCourse),
          isFalse,
          reason: '★ le ticket refusé n\'existe pas sur disque');

      provider.dispose();
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  O — AUCUNE CONTAMINATION DE L'APPRENTISSAGE (≈ PMU-2)
  //  §5 / protections : « aucun poids, aucun historique d'apprentissage »
  // ═══════════════════════════════════════════════════════════════════════
  group('O — aucun effet sur l\'apprentissage IA', () {
    test('O1 — la clôture ne touche NI les poids NI le journal IA', () async {
      await ecrireT0();

      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final Object? poidsAvant = prefs.getString('ia_poids_v3');
      final Object? journalAvant = prefs.getString('ia_journal_v2');
      final Object? statsAvant = prefs.getString('ia_stats_types_v1');

      final ResultatCloture c = await cloturer(instant: instantApresT10());
      expect(c.verrousPoses, 1, reason: '${c.diagnostic}');

      final SharedPreferences apres = await SharedPreferences.getInstance();
      expect(apres.getString('ia_poids_v3'), poidsAvant,
          reason: '★ les POIDS d\'apprentissage sont INCHANGÉS');
      expect(apres.getString('ia_journal_v2'), journalAvant,
          reason: '★ le JOURNAL d\'apprentissage est INCHANGÉ');
      expect(apres.getString('ia_stats_types_v1'), statsAvant,
          reason: '★ les STATISTIQUES par type sont INCHANGÉES');
    });

    test('O2 — une acquisition tardive ne déclenche AUCUN apprentissage',
        () async {
      await ecrireT0();
      final List<String> selectionAvant = selectionPronostique();
      expect(selectionAvant, isNotEmpty,
          reason: '★ la politique de sélection est mesurable');

      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final Object? poidsAvant = prefs.getString('ia_poids_v3');

      await cloturer(instant: instantApresT10());
      final ResultatConservation cons = await ecrireExterne(
        classement: const <int>[3, 8, 4, 6, 2],
        heureDepart: departDeLaCourse(),
      );
      expect(cons.conserve, isTrue);
      await rapprocher(
        evenement: EvenementRapprochement.externeAcquis,
        heureDepart: departDeLaCourse(),
      );

      // ★ La politique de sélection est IDENTIQUE : aucune donnée externe
      //   n'entre dans le calcul du pronostic.
      expect(selectionPronostique(), selectionAvant,
          reason: '★ la sélection IA est INCHANGÉE par la donnée externe');

      final SharedPreferences apres = await SharedPreferences.getInstance();
      expect(apres.getString('ia_poids_v3'), poidsAvant,
          reason: '★ AUCUNE écriture de poids n\'a eu lieu');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  PMU-2 / PMU-4 / PMU-6 / PMU-7 — contrats PMU pris là où ils NE SONT PAS
  //  déjà couverts. Mutualisés, jamais dupliqués :
  //    · PMU-1 → M1/M2       (acquisition continue malgré un pari)
  //    · PMU-3 → K1/L1/L2    (post-T−10 ⇒ pronostic inchangé)
  //    · PMU-5 → N1          (pari non modifié)
  // ═══════════════════════════════════════════════════════════════════════
  group('PMU — contrats résiduels', () {
    test('PMU-2 — le pronostic ÉVOLUE avant T−10, même avec un pari enregistré',
        () async {
      final ResultatRaccordementT0 t0 = await ecrireT0();

      final PmuProvider provider = await creerProvider();
      provider.addPrediction(UserPrediction(
        id: 'pred_pmu2',
        dateStr: _dateStr,
        numReunion: kReunion,
        numCourse: kCourse,
        nomCourse: 'PRIX_ARB53',
        hippodrome: 'VINCENNES',
        numeroCheval: 1,
        nomCheval: 'CHEVAL_1',
        cote: 3.5,
        typePari: 'Simple Gagnant',
        createdAt: DateTime.now(),
      ));
      await provider.sauvegardeTerminee();

      // AVANT T−10 : la clôture ne doit RIEN figer.
      final ResultatCloture avant = await cloturer(instant: instantAvantT10());
      expect(avant.verrousPoses, 0);
      expect(avant.issues.values, contains(IssueCloture.encoreOuvert),
          reason: '★ avant T−10, le pronostic peut encore évoluer');
      expect(await compterVerrous(), 0,
          reason: '★ aucun verrou posé avant T−10, malgré le pari');

      // Une acquisition externe arrive : elle est conservée et qualifiée.
      final ResultatConservation cons = await ecrireExterne(
        heureDepart: departDeLaCourse(),
      );
      expect(cons.conserve, isTrue);

      final ResultatRapprochement r = await rapprocher(
        evenement: EvenementRapprochement.externeAcquis,
        heureDepart: departDeLaCourse(),
      );
      expect(r.succes, isTrue, reason: '★ ${r.diagnostic}');
      expect(t0.cleIdentite, isNotNull);

      expect(await compterVerrous(), 0,
          reason: '★ toujours AUCUN verrou : T−10 n\'est pas atteint');

      provider.dispose();
    });

    test('PMU-4 — la donnée post-T−10 est conservée ET qualifiée', () async {
      await ecrireT0();
      final ResultatCloture c = await cloturer(instant: instantApresT10());
      expect(c.verrousPoses, 1);

      // Donnée reçue APRÈS le verrou.
      final ResultatConservation cons = await ecrireExterne(
        classement: const <int>[8, 6, 4, 2, 1],
        heureDepart: departDeLaCourse(),
      );
      expect(cons.conserve, isTrue,
          reason: '★ la donnée tardive est CONSERVÉE, jamais détruite');

      // ★ LA LECTURE PASSE PAR LE DÉPÔT DE PRODUCTION, pas par une requête
      //   SQL écrite à la main : `pronostics` ne porte NI `classement` NI
      //   `acquis_le` en colonnes — ce sont des champs du CONTENU JSON. Une
      //   requête inventée mesurerait le schéma que j'ai imaginé, pas celui
      //   qui existe. `pourCourse` est le lecteur réel, et c'est celui que
      //   `qualifierCourse` utilise.
      final List<Map<String, Object?>> lignes =
          await DepotPronosticsExternes.instance.pourCourse(
        dateCourse: _dateIso,
        reunion: kReunion,
        course: kCourse,
      );
      expect(lignes, hasLength(1),
          reason: '★ la ligne source subsiste dans le dépôt d\'origine');
      expect('${lignes.first['classement']}', contains('8'),
          reason: '★ le classement tardif est CONSERVÉ tel qu\'acquis');
      expect(lignes.first['acquisLe'], isNotNull,
          reason: '★ son instant d\'acquisition RÉEL est conservé');
    });

    test('PMU-6 — les résultats officiels restent récupérables après clôture',
        () async {
      await ecrireT0();
      final ResultatCloture c = await cloturer(instant: instantApresT10());
      expect(c.verrousPoses, 1);

      // ★ La clôture n'écrit QUE dans `c56_verrou`. On le prouve en
      //   inventoriant les tables touchées : aucune table de résultats,
      //   d'arrivées ni de paris n'existe dans ce dépôt structuré, et la
      //   clôture ne crée aucune ligne ailleurs.
      expect(await compterT0(), 1, reason: '★ un seul T₀, inchangé');
      expect(await compterVerrous(), 1, reason: '★ un seul verrou');

      final List<Map<String, Object?>> arrivees = await depot
          .requeteBruteParametree(
        'SELECT COUNT(*) AS n FROM c56_pronostic_initial '
        'WHERE arrivee_definitive IS NOT NULL',
        const <Object?>[],
      );
      expect((arrivees.first['n'] as num).toInt(), 0,
          reason: '★ la clôture n\'a écrit AUCUNE arrivée : la récupération '
              'des résultats officiels reste entièrement indépendante');
    });

    test('PMU-7 — ÉGALITÉ EXACTE à T−10 : le verrou est franchi, pas avant',
        () async {
      await ecrireT0();

      // ── Un instant STRICTEMENT antérieur ne verrouille pas. ──────────
      final ResultatCloture avant = await cloturer(instant: instantAvantT10());
      expect(avant.verrousPoses, 0);
      expect(await compterVerrous(), 0,
          reason: '★ à T−10 − 1 min, le pronostic n\'est PAS figé');

      // ── L'ÉGALITÉ EXACTE verrouille. ──────────────────────────────────
      final DateTime egal = instantEgalT10();
      final ResultatCloture pile = await cloturer(instant: egal);
      expect(pile.verrousPoses, 1,
          reason: '★ à T−10 EXACTEMENT, le verrou est posé : '
              '${pile.diagnostic}');
      expect(await compterVerrous(), 1);

      // ── L'instant conservé est bien celui de l'égalité. ───────────────
      final List<Map<String, Object?>> v = await depot.requeteBruteParametree(
        'SELECT instant_verrouillage, cible_t10 FROM c56_verrou',
        const <Object?>[],
      );
      expect(v, hasLength(1));
      final DateTime cible = DateTime.parse('${v.first['cible_t10']}');
      final DateTime pose = DateTime.parse('${v.first['instant_verrouillage']}');

      // ⚠️ CORRECTION D'UN ATTENDU FAUX, CONSERVÉE ICI.
      //    J'avais écrit `egal − 10 min`. C'était une SECONDE soustraction :
      //    `egal` EST DÉJÀ le départ moins 10 minutes, et `cible_t10` vaut le
      //    départ moins 10 minutes. La mesure a rendu `egal`, pas
      //    `egal − 10 min`. C'est mon attendu qui était faux, PAS le
      //    comportement — la cible enregistrée est bien celle du départ réel.
      expect(cible.toUtc(), egal.toUtc(),
          reason: '★ la cible T−10 conservée est celle du départ réel, '
              'soit exactement l\'instant de l\'égalité');
      expect(pose.toUtc(), egal.toUtc(),
          reason: '★ l\'instant de verrouillage conservé est l\'instant de '
              'l\'ÉGALITÉ exacte, ni avant ni après');

      // ★ ET LA CONTRE-ÉPREUVE NÉGATIVE, SANS LAQUELLE CE QUI PRÉCÈDE NE
      //   PROUVE RIEN : décaler d'une seconde avant T−10 ne verrouille pas.
      //   Sans elle, un verrou qui se poserait TOUJOURS passerait ce test.
      final ResultatCloture uneSecondeAvant = await cloturer(
        instant: egal.subtract(const Duration(seconds: 1)),
      );
      expect(uneSecondeAvant.verrousPoses, 0,
          reason: '★ à T−10 − 1 s, aucun nouveau verrou');
      expect(await compterVerrous(), 1,
          reason: '★ le verrou déjà posé reste UNIQUE');
    });
  });
}
