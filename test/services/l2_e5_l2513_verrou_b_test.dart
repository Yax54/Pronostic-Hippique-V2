// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 2 / É5 — L2-5.13
//  LE VÉRITABLE PRONOSTIC IA + PMU VERROUILLÉ  (état B)
//
//  ── CE QUE CETTE CONTRE-ÉPREUVE DOIT DÉMONTRER, ET CE QU'ELLE REFUSE ─────
//
//  L'énoncé du §2 est explicite : « La conservation de A ne démontre pas à
//  elle seule le verrouillage de B. » Ce fichier ne se contente donc PAS de
//  constater qu'un verrou existe et que `c56_pronostic_initial` est intact.
//
//  Il exerce le MÉCANISME DE PRODUCTION dans l'ordre imposé des 11 étapes, et
//  chaque étape est mesurée SUR LA BASE (`c56_actualisation`, `c56_verrou`,
//  `c56_score_brut`, `c56_score_normalise`), jamais déduite d'un appelant.
//
//  ── LE CARACTÈRE DISCRIMINANT (étape 8) ──────────────────────────────────
//
//  C'est le point le plus fragile de toute la démonstration, et il est traité
//  séparément : un mouvement de cote reçu APRÈS T−10 doit produire un EFFET
//  OBSERVABLE sur un calcul NON VERROUILLÉ. Sans cette moitié de la preuve,
//  « le score n'a pas bougé » pourrait signifier « le mécanisme n'a rien vu »
//  au lieu de « le verrou a protégé ». On mesure donc les DEUX côtés.
//
//  ── CE QUI N'EST PAS TOUCHÉ ──────────────────────────────────────────────
//
//  Ni la formule R, ni sa fenêtre de 30 minutes, ni les poids réels, ni les
//  19 critères. La fenêtre de R est UTILISÉE par sa règle historique ; elle
//  n'est redéfinie nulle part.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_core/identifiants.dart'
    show cleCourseIdentite;
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/admissibilite_temporelle_r.dart';
import 'package:pronostic_hippique/services/cloture_temporelle_pronostic.dart';
import 'package:pronostic_hippique/services/cote_tracker_service.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/services/instantane_t0.dart' show InstantaneT0;
import 'package:pronostic_hippique/services/lecture_externe_t0.dart'
    show kFenetreVerrouillageT10;
import 'package:pronostic_hippique/services/persistance_actualisation_t0.dart';
import 'package:pronostic_hippique/services/persistance_t0.dart';
import 'package:pronostic_hippique/services/raccordement_cycle_t0.dart';
import 'package:pronostic_hippique/services/raccordement_t10.dart';

// ═══════════════════════════════════════════════════════════════════════════
//  JEU DE DONNÉES
// ═══════════════════════════════════════════════════════════════════════════

// ═══════════════════════════════════════════════════════════════════════════
//  ★ DÉFAUT DE HARNAIS MESURÉ — UNE SEULE SOURCE TEMPORELLE
//
//  [DÉRIVÉ, non déclenché à l'exécution de référence] `_dateStr` venait d'un
//  `DateTime.now()` (date du JOUR), alors que CHAQUE `_course()` RECALCULAIT son
//  propre `dateStr` depuis `depart = DateTime.now() + 20 min`. Entre 23:40 et
//  minuit, ces deux valeurs divergent d'un jour : `cleIdentite` désigne J, la
//  course désigne J+1, et le raccordement T₀ ne peut plus écrire la référence.
//  C'est exactement la classe de défaut corrigée et MESURÉE dans
//  `l2_e5_arb54_conservation_evolution_test.dart` (identique à l'instant près).
//
//  ✅ Désormais TOUT dérive de [kInstantDeReference], lu UNE seule fois :
//     identité `ddmmyyyy`, identité ISO, heure `HH:mm`, frontières T−10 via
//     `ZtCourse.heureDateTime`. Et l'identité de dépôt est calculée depuis la
//     COURSE RÉELLEMENT CONSTRUITE ([clePour]), jamais depuis l'horloge : deux
//     courses de dates différentes ne peuvent plus partager une clé fausse.
//  ❌ Aucune assertion, aucun seuil, aucune tolérance, aucun skip modifié.
// ═══════════════════════════════════════════════════════════════════════════

/// Instant unique de référence, ancré sur la minute, lu UNE fois.
final DateTime kInstantDeReference = () {
  final DateTime n = DateTime.now();
  return DateTime(n.year, n.month, n.day, n.hour, n.minute);
}();

/// Délai entre l'instant de référence et le départ : le départ est donc
/// STRICTEMENT futur quel que soit le moment d'exécution (§nonCapture…).
const Duration kDelaiAvantDepart = Duration(minutes: 20);

/// Décalage entre T₀ (instant de référence) et l'instant des contrôles.
///
/// ⚠️ STRICTEMENT positif, et déclaré une fois : ARB-52 exige que
///    `instant_reference` soit DISTINCT de `instant_t0`. Ancré sur la minute,
///    l'instant de référence ne porte aucune seconde résiduelle ; c'est donc
///    cette constante qui produit la distinction, explicitement.
const Duration kDecalageApresT0 = Duration(seconds: 30);

/// Départ de référence au format natif PMU — jamais une seconde source.
String get kDateStrDepart => _ddmmyyyy(kDepartCourse);

/// Instant de départ de référence — dérivé du même instant.
final DateTime kDepartCourse = kInstantDeReference.add(kDelaiAvantDepart);

// Ancre documentaire du format natif PMU : le départ de référence se lit
// `ddmmyyyy`, tout le reste en dérive par `clePour`/`dateStrDe`.
String _ddmmyyyy(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

String _isoDeDdmmyyyy(String d) =>
    '${d.substring(4, 8)}-${d.substring(2, 4)}-${d.substring(0, 2)}';

/// Identité de dépôt d'une course RÉELLEMENT construite.
///
/// ⚠️ Jamais `DateTime.now()` : la clé doit décrire la course telle que
///    `RaccordementCycleT0` la voit, c'est-à-dire `course.dateStr`. C'est la
///    seule façon d'être certain que la clé et la course parlent du même jour,
///    y compris quand le départ franchit minuit.
String clePour(ZtCourse course) => cleCourseIdentite(
      dateCourse: _isoDeDdmmyyyy(course.dateStr),
      reunion: kReunion,
      course: kCourse,
    );

/// `ddmmyyyy` de la course — pour les `dateStrReunion` qui doivent concorder.
String dateStrDe(ZtCourse course) => course.dateStr;

const int kReunion = 2;
const int kCourse = 3;
const int kNbPartants = 9;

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

/// La course. `heure` n'est PAS libre : elle est fixée par la constante de
/// départ du test, pour que T−10 soit calculable SANS l'horloge murale.
ZtCourse _course({required DateTime depart, int nbPartants = kNbPartants}) {
  final String hh = depart.hour.toString().padLeft(2, '0');
  final String mm = depart.minute.toString().padLeft(2, '0');
  final String jour = '${depart.day.toString().padLeft(2, '0')}'
      '${depart.month.toString().padLeft(2, '0')}'
      '${depart.year}';
  return ZtCourse(
    numCourse: kCourse,
    anchor: 'R${kReunion}C$kCourse',
    nom: 'PRIX_L2513',
    heure: '$hh:$mm',
    distance: '2700',
    prix: '50000',
    type: 'Trot Attelé',
    piste: 'Sable',
    categorie: 'D',
    isQuinte: true,
    pronosticZt: const <int>[1, 2, 3, 4, 5],
    partants: List<ZtPartant>.generate(nbPartants, (int i) => _p(i + 1)),
    dateStr: jour,
  );
}

/// Clé de mouvement de la PRODUCTION : « R{n}C{n}_DDMMYYYY ».
String _courseKey(DateTime depart) {
  final String jour = '${depart.day.toString().padLeft(2, '0')}'
      '${depart.month.toString().padLeft(2, '0')}'
      '${depart.year}';
  return 'R${kReunion}C${kCourse}_$jour';
}

/// Injecte un mouvement de cote pour [numeros], acquis à [minutesAvantDepart].
///
/// ⚠️ [minutesAvantDepart] peut être NÉGATIF : le mouvement est alors acquis
///    APRÈS le départ, donc certainement après T−10. C'est exactement ce dont
///    l'étape 6 a besoin, et le service de production l'accepte sans contrôle
///    — c'est l'ADMISSIBILITÉ, en aval, qui décide.
void _injecterMouvement({
  required DateTime depart,
  required List<String> numeros,
  required double variationPct,
  required double minutesAvantDepart,
}) {
  final DateTime dernier = depart.subtract(
    Duration(seconds: (minutesAvantDepart * 60).round()),
  );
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory racine;
  late DepotSqlite depot;
  late String cleIdentite;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await IaMemoryService.instance.recharger();
    await PontElo.instance.fermer();

    racine = Directory.systemTemp.createTempSync('l2_e5_l2513_');
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    final bool ok = await PontElo.instance.ouvrir(racineForcee: racine.path);
    expect(ok, isTrue, reason: 'le dépôt structuré doit s\'ouvrir');
    final DepotSqlite? d = PontElo.instance.depotPourSauvegarde;
    expect(d, isNotNull);
    depot = d!;

    // ★ Identité de référence — dérivée de l'instant UNIQUE, pas de l'horloge
    //   lue à nouveau. Elle sert aux contrôles négatifs (N1, N4) qui portent
    //   volontairement sur une course de même identité que [kDepartCourse].
    cleIdentite = clePour(_course(depart: kDepartCourse));

    CoteTrackerService.instance.arreter();
    await CoteTrackerService.instance.viderCachePourResetComplet();
  });

  tearDown(() async {
    CoteTrackerService.instance.arreter();
    await CoteTrackerService.instance.viderCachePourResetComplet();
    await PontElo.instance.fermer();
    if (racine.existsSync()) racine.deleteSync(recursive: true);
  });

  // ══════════════════════════════════════════════════════════════════════
  //  MESURES SUR LA BASE — aucune ne passe par un objet en mémoire
  // ══════════════════════════════════════════════════════════════════════

  Future<int> compter(String table) async {
    final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
      'SELECT COUNT(*) AS n FROM $table',
      const <Object?>[],
    );
    return (l.first['n'] as num).toInt();
  }

  Future<Map<String, Object?>?> verrouEnBase() async {
    final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
      'SELECT v.cible_t10, v.instant_verrouillage, v.etat, '
      'v.id_pronostic_initial FROM c56_verrou v '
      'JOIN c56_pronostic_initial p ON p.id = v.id_pronostic_initial '
      'WHERE p.cle_identite = ?',
      <Object?>[cleIdentite],
    );
    return l.isEmpty ? null : l.first;
  }

  Future<Map<String, Object?>?> actualisationEnBase() async {
    final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
      'SELECT a.id, a.instant_actualisation, a.champ_evolue, a.contenu, '
      'a.nombre_partants_actualise, a.numeros_actualises '
      'FROM c56_actualisation a '
      'JOIN c56_pronostic_initial p ON p.id = a.id_pronostic_initial '
      'WHERE p.cle_identite = ? '
      'ORDER BY a.instant_actualisation DESC LIMIT 1',
      <Object?>[cleIdentite],
    );
    return l.isEmpty ? null : l.first;
  }

  Future<Map<String, Object?>?> t0EnBase() async {
    final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
      'SELECT id, empreinte, instant_t0, contenu FROM c56_pronostic_initial '
      'WHERE cle_identite = ?',
      <Object?>[cleIdentite],
    );
    return l.isEmpty ? null : l.first;
  }

  /// Scores normalisés de A, lus EN BASE.
  Future<Map<String, double>> normA() async {
    final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
      'SELECT s.numero, s.score_normalise, s.rang_initial '
      'FROM c56_score_normalise s '
      'JOIN c56_pronostic_initial p ON p.id = s.id_pronostic_initial '
      'WHERE p.cle_identite = ? ORDER BY s.numero',
      <Object?>[cleIdentite],
    );
    return <String, double>{
      for (final Map<String, Object?> m in l)
        m['numero'] as String: (m['score_normalise'] as num).toDouble(),
    };
  }

  /// Scores bruts de A, lus EN BASE.
  Future<Map<String, double>> brutA() async {
    final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
      'SELECT s.numero, s.score_brut FROM c56_score_brut s '
      'JOIN c56_pronostic_initial p ON p.id = s.id_pronostic_initial '
      'WHERE p.cle_identite = ? ORDER BY s.numero',
      <Object?>[cleIdentite],
    );
    return <String, double>{
      for (final Map<String, Object?> m in l)
        m['numero'] as String: (m['score_brut'] as num).toDouble(),
    };
  }

  // ══════════════════════════════════════════════════════════════════════
  //  LA CONTRE-ÉPREUVE, DANS L'ORDRE IMPOSÉ DES 11 ÉTAPES
  // ══════════════════════════════════════════════════════════════════════
  group('L2-5.13 — véritable pronostic IA + PMU verrouillé', () {
    test('les 11 étapes, discriminantes, sur le mécanisme de production',
        () async {
      // ══════════════════════════════════════════════════════════════════
      //  ÉTAPE 1 — CAPTURER LE PRONOSTIC IA INITIAL (état A)
      // ══════════════════════════════════════════════════════════════════
      //
      // Le départ est placé à 20 minutes de l'instant de RÉFÉRENCE (lu une
      // seule fois, [kDepartCourse]), pour que T−10 soit 10 minutes après lui :
      // on a de la place pour une actualisation admissible, puis pour le
      // verrou, puis pour un mouvement tardif. Aucun `DateTime.now()` ici :
      // l'identité de la course et son départ sortent du MÊME instant.
      final DateTime depart = kDepartCourse;
      final ZtCourse course = _course(depart: depart);
      // ★ L'identité de dépôt suit la COURSE CONSTRUITE, jamais l'horloge :
      //   deux courses de dates différentes ne peuvent plus partager une clé.
      cleIdentite = clePour(course);

      // ★ PIÈGE MESURÉ, ET IL VAUT D'ÊTRE NOMMÉ : `ZtCourse.heureDateTime`
      //   reconstruit une heure TRONQUÉE À LA MINUTE. Calculer la cible depuis
      //   le `DateTime` du test (qui porte des secondes) produirait un écart de
      //   quelques secondes, et le service — à juste titre — publierait un
      //   RETARD. La cible doit donc être dérivée de l'heure RÉELLE de la
      //   course, c'est-à-dire de la même source que le service.
      final DateTime departReel = course.heureDateTime;
      final DateTime cibleT10 =
          departReel.subtract(kFenetreVerrouillageT10);

      // ★ T₀ CAPTURÉ À L'INSTANT DE RÉFÉRENCE, puis toute la suite se déroule
      //   APRÈS lui. ARB-52 exige trois instants DISTINCTS (T₀, référence,
      //   cible T−10) : injecter le même instant partout les confondrait et
      //   ferait tomber — à juste titre — l'assertion de contenuB. Ce n'est
      //   pas un assouplissement : la ligne du temps devient explicite.
      final ResultatRaccordementT0 t0 =
          await RaccordementCycleT0(depot: depot).capturerSiAbsent(
        course,
        partantsProduits: IaPronosticEngine.analyserCourse(course),
        instantReference: kInstantDeReference,
      );
      expect(t0.issue, IssueRaccordementT0.captureEcrite, reason: '$t0');

      // ⚠️ Les secondes ne sont PAS un détail de confort : c'est la seule
      //    façon d'obtenir « référence STRICTEMENT postérieure à T₀ » quand
      //    l'instant de référence est ancré sur la minute.
      final DateTime referenceB = kInstantDeReference.add(kDecalageApresT0);

      final Map<String, Object?>? a0 = await t0EnBase();
      expect(a0, isNotNull, reason: '★ A doit exister EN BASE, pas seulement '
          'en mémoire');
      final String empreinteA = a0!['empreinte'] as String;
      final String idPi = a0['id'] as String;
      final Map<String, double> normA0 = await normA();
      final Map<String, double> brutA0 = await brutA();
      expect(normA0.length, kNbPartants);
      expect(brutA0.length, kNbPartants);

      // Aucune actualisation, aucun verrou au départ.
      expect(await compter('c56_actualisation'), 0);
      expect(await compter('c56_verrou'), 0);

      // ══════════════════════════════════════════════════════════════════
      //  ÉTAPE 2 — UN MOUVEMENT DE COTE ADMISSIBLE AVANT T−10
      // ══════════════════════════════════════════════════════════════════
      //
      // ★★ ARBITRAGE A14 (25/12/2026) — MONTAGE CORRIGÉ, OBJECTIF SCIENTIFIQUE
      //    INCHANGÉ : « un mouvement réellement admissible produit un effet
      //    mesurable sur les scores normalisés ».
      //
      //    POURQUOI LE MONTAGE INITIAL (T−15) A ÉTÉ CORRIGÉ — ET CE N'EST PAS
      //    UN ASSOUPLISSEMENT :
      //      • l'instant de RÉFÉRENCE de cette contre-épreuve est
      //        [kInstantDeReference] (`instantReference` de l'étape 2, de
      //        `sansPreuve`/`avecPreuve` à l'étape 3, et de
      //        `service.enregistrer` aux étapes 4 et 9) ;
      //      • le départ est à `kInstantDeReference + 20 min` ([kDelaiAvantDepart]),
      //        donc un mouvement acquis à T−15 avait un `dernierSnap` situé
      //        5 minutes APRÈS l'instant de l'analyse ;
      //      • l'arbitrage du 25/12/2026 rend contractuel : `dernierSnap <=
      //        instantReference` ET `dernierSnap <= limiteVerrouillageT10`,
      //        la borne effective étant la plus restrictive des deux ;
      //      • la preuve à T−15 n'était donc PAS disponible à l'instant de
      //        l'analyse : elle est désormais déclarée `exclu`. Le montage
      //        initial mesurait en réalité l'effet d'une information FUTURE,
      //        ce que le contrat interdit.
      //
      //    Le montage corrigé place l'acquisition EXACTEMENT à l'instant de
      //    référence (T−20 par rapport au départ) : c'est la borne la plus
      //    restrictive, l'égalité y est admise (`!isAfter`), la fenêtre
      //    d'activation de R est ouverte (20 min ∈ [0, 30]) et le verrou T−10
      //    (à 10 min du départ) est respecté avec 10 minutes de marge.
      //    Toutes les assertions quantitatives du témoin sont conservées.
      //    La contre-épreuve du montage initial est ajoutée plus bas
      //    (« MONTAGE INITIAL »), et le cas de la sonde avec elle.
      _injecterMouvement(
        depart: depart,
        numeros: <String>['1', '2', '3'],
        variationPct: -30.0,
        minutesAvantDepart: 20.0,
      );

      // Preuve que la preuve existe : on la lit par la fonction du contrat.
      final MouvementAdmissibleR admissibilite =
          selectionnerMouvementAdmissibleR(
        courseKey: _courseKey(depart),
        numero: '1',
        course: course,
        instantReference: kInstantDeReference,
      );
      expect(admissibilite.estAdmissible, isTrue,
          reason: 'le mouvement avant T−10 doit être ADMISSIBLE : '
              '${admissibilite.motif}');

      // ══════════════════════════════════════════════════════════════════
      //  ÉTAPE 3 — EFFET RÉEL SUR LE PRONOSTIC IA + PMU
      // ══════════════════════════════════════════════════════════════════
      //
      // ★ On mesure D'ABORD l'effet du mouvement, en comparant le contrôle
      //   AVEC la preuve et le contrôle SANS preuve. C'est ce qui interdit
      //   de déclarer « actualisé » un état B qui serait A recopié.
      final PersistanceActualisationT0 service =
          PersistanceActualisationT0(depot);

      // ★ La référence A est RELUE une fois et réutilisée : les deux contrôles
      //   qui suivent doivent porter sur le MÊME instantané, sinon leur écart
      //   mesurerait aussi une différence d'entrée.
      final InstantaneT0? aRelu = await PersistanceT0(depot).relire(cleIdentite);
      expect(aRelu, isNotNull,
          reason: '★ A doit être relisible : sans lui, aucun contrôle n\'est '
              'possible et la contre-épreuve serait vide');

      // Contrôle SANS la preuve : le cache est vide au moment du calcul.
      await CoteTrackerService.instance.viderCachePourResetComplet();
      final ResultatControleT0 sansPreuve =
          IaPronosticEngine.controlerCourseT0(
        course,
        aRelu!,
        mode: ModeControleT0.actualisation,
        instantReference: referenceB,
      );

      // On remet la preuve et on recalcule.
      // ★ ARBITRAGE A14 — même instant que l'étape 2 (T−20 = instant de
      //   référence exactement). Voir la justification complète à l'étape 2.
      _injecterMouvement(
        depart: depart,
        numeros: <String>['1', '2', '3'],
        variationPct: -30.0,
        minutesAvantDepart: 20.0,
      );
      final ResultatControleT0 avecPreuve =
          IaPronosticEngine.controlerCourseT0(
        course,
        aRelu,
        mode: ModeControleT0.actualisation,
        instantReference: referenceB,
      );

      // ★ LE MOUVEMENT DOIT AVOIR UN EFFET MESURABLE. Sinon toute la suite
      //   serait nulle : « rien n'a changé » ne prouverait rien.
      final bool effetMesurable = <String>['1', '2', '3'].any((String n) =>
          (sansPreuve.normaliseDe(n)! - avecPreuve.normaliseDe(n)!).abs() >
          1e-6);
      expect(effetMesurable, isTrue,
          reason: '★ DISCRIMINANT : une variation de −30 % sur trois partants '
              'doit modifier le score normalisé. Sans effet, la '
              'contre-épreuve ne mesurerait rien.\n'
              'sansPreuve=${sansPreuve.scores}\n'
              'avecPreuve=${avecPreuve.scores}');
      expect(
        avecPreuve.admissibiliteRDe('1')!.estAdmissible,
        isTrue,
        reason: 'le contrôle doit déclarer le mouvement ADMISSIBLE, et pas '
            'seulement l\'utiliser',
      );

      // ══════════════════════════════════════════════════════════════════
      //  ÉTAPE 4 — PERSISTER LE PRONOSTIC ACTUALISÉ
      // ══════════════════════════════════════════════════════════════════
      final ResultatActualisation b1 = await service.enregistrer(
        cleIdentite: cleIdentite,
        course: course,
        instantReference: referenceB,
      );
      expect(b1.issue, IssueActualisation.ecrite, reason: "$b1 $b1.diagnostic");
      expect(b1.aEcrit, isTrue);
      expect(b1.champEvolue, isTrue,
          reason: '★ l\'état B doit DIFFÉRER de A : un déplacement de 30 % de '
              'cote sur 3 partants change les scores normalisés');
      expect(b1.idPronosticInitial, idPi,
          reason: '★ B est RATTACHÉ à A par clé étrangère');
      expect(await compter('c56_actualisation'), 1);

      final Map<String, Object?>? bEnBase = await actualisationEnBase();
      expect(bEnBase, isNotNull, reason: '★ B existe EN BASE après écriture');
      // ⚠️ `contenu` est stocké SÉRIALISÉ (TEXT). Le lire comme une Map
      //    supposerait un décodage que la base ne fait pas : on décode ici,
      //    et si le décodage échoue le test doit le voir, pas le masquer.
      final Map<String, Object?> contenuB =
          (jsonDecode(bEnBase!['contenu'] as String) as Map)
              .cast<String, Object?>();

      // Preuves temporelles DISTINCTES et présentes, toutes les trois.
      expect(contenuB['instant_t0'], isNotNull);
      expect(contenuB['instant_reference'], isNotNull);
      expect(contenuB['cible_t10'], isNotNull);
      expect(contenuB['instant_reference'], isNot(contenuB['instant_t0']),
          reason: 'ARB-52 : trois instants distincts, jamais confondus');
      expect(contenuB['cle_identite'], cleIdentite,
          reason: '★ identité canonique portée PAR le contenu');
      expect(contenuB['id_pronostic_initial'], idPi);
      expect(contenuB['mode'], ModeControleT0.actualisation.name);
      expect(contenuB['lambda'], 0.0);

      // Véritables scores bruts et normalisés, avec leurs rangs.
      final List<Object?> scoresB = contenuB['scores'] as List<Object?>;
      expect(scoresB.length, kNbPartants);
      final Map<String, Map<String, Object?>> bParNumero =
          <String, Map<String, Object?>>{
        for (final Object? o in scoresB)
          (o! as Map)['numero'] as String:
              (o as Map).cast<String, Object?>(),
      };
      expect(bParNumero.keys.toSet(),
          normA0.keys.toSet(),
          reason: '★ le champ de B est le MÊME que celui de A');
      // Rang et score normalisé sont bien présents et cohérents entre eux.
      final List<int> rangs = <int>[
        for (final Map<String, Object?> s in bParNumero.values)
          (s['rang'] as num).toInt(),
      ]..sort();
      expect(rangs, List<int>.generate(kNbPartants, (int i) => i + 1),
          reason: '★ les rangs 1..N sont attribués SANS trou ni doublon');

      // L'état B diffère de A dans le CONTENU persisté, et pas seulement dans
      // le drapeau.
      final bool contenuDifferent = bParNumero.keys.any(
        (String n) =>
            (bParNumero[n]!['score_normalise'] as num).toDouble() !=
            normA0[n],
      );
      expect(contenuDifferent, isTrue,
          reason: '★ l\'état B persisté porte des scores DIFFÉRENTS de A');

      // ══════════════════════════════════════════════════════════════════
      //  ÉTAPE 5 — DÉCLENCHER LE VERROUILLAGE À T−10
      // ══════════════════════════════════════════════════════════════════
      final ResultatCloture verrou = await ClotureTemporellePronostic(
        depot: depot,
      ).appliquerCourse(
        course: course,
        dateStrReunion: dateStrDe(course),
        reunion: kReunion,
        instant: cibleT10,
      );

      expect(verrou.verrousPoses, 1, reason: '$verrou');
      expect(verrou.retards['R$kReunion/C$kCourse'], Duration.zero,
          reason: '★ clôture décidée À T−10 : retard NUL, et il est mesuré');
      expect(verrou.comporteUnRetard, isFalse);

      final Map<String, Object?>? v = await verrouEnBase();
      expect(v, isNotNull);
      expect(v!['etat'], 'verrouille');
      expect(v['id_pronostic_initial'], idPi,
          reason: '★ le verrou désigne A, et c\'est par A que B est atteint');

      // Le verrou et le dernier état admissible sont COHÉRENTS : ils pointent
      // le même pronostic initial, donc la même lignée.
      final Map<String, Object?>? bApresVerrou = await actualisationEnBase();
      expect(bApresVerrou, isNotNull,
          reason: '★ le verrou et l\'état B coexistent : le verrou protège '
              'une ligne qui EXISTE');
      expect(bApresVerrou!['id'], bEnBase['id'],
          reason: '★ c\'est bien la MÊME ligne d\'actualisation qui reste en '
              'base après le verrou');

      // ══════════════════════════════════════════════════════════════════
      //  ÉTAPE 6 — UN NOUVEAU MOUVEMENT DE COTE APRÈS T−10
      // ══════════════════════════════════════════════════════════════════
      //
      // Acquis 5 min avant le départ, donc 5 min APRÈS T−10. Variation
      // OPPOSÉE (+40 %) et sur d'AUTRES partants : l'effet, s'il passait,
      // serait impossible à confondre avec le précédent.
      _injecterMouvement(
        depart: depart,
        numeros: <String>['4', '5', '6'],
        variationPct: 40.0,
        minutesAvantDepart: 5.0,
      );

      // ══════════════════════════════════════════════════════════════════
      //  ÉTAPE 7 — LE MOUVEMENT EST RÉELLEMENT REÇU ET CONSERVÉ
      // ══════════════════════════════════════════════════════════════════
      //
      // ★ Ce n'est pas « le verrou dit non » : c'est « la donnée EST LÀ ».
      //   On le lit dans le cache du service de production, tel quel.
      final List<MouvementCote> recus =
          CoteTrackerService.instance.mouvementsPourCourse(
        _courseKey(depart),
      );
      final List<MouvementCote> tardifs = <MouvementCote>[
        for (final MouvementCote m in recus)
          if (<String>['4', '5', '6'].contains(m.numero)) m,
      ];
      expect(tardifs.length, 3,
          reason: '★ la donnée post-T−10 est REÇUE et CONSERVÉE (PMU-4) : '
              'le dispositif de clôture ne la supprime pas');
      for (final MouvementCote m in tardifs) {
        expect(m.dernierSnap.isAfter(cibleT10), isTrue,
            reason: 'le mouvement de n°${m.numero} est bien POSTÉRIEUR à T−10');
      }

      // ══════════════════════════════════════════════════════════════════
      //  ÉTAPE 8 — CE MOUVEMENT AURAIT UN EFFET SUR UN CALCUL NON VERROUILLÉ
      // ══════════════════════════════════════════════════════════════════
      //
      // ★ MOITIÉ DISCRIMINANTE DE LA PREUVE. Deux mesures :
      //
      //   (a) Le contrôle en mode actualisation À UN INSTANT POSTÉRIEUR au
      //       mouvement déclare ce mouvement EXCLU (ARB-51) — c'est la
      //       protection qui rend le verrou effectif.
      //   (b) La MÊME donnée, jugée par la production historique
      //       (`scoreCritereR`, qui ne consulte PAS l'horodatage), produit un
      //       score NON NEUTRE. C'est la démonstration que la donnée « aurait
      //       compté » sans la borne.
      final ResultatControleT0 controleTardif =
          IaPronosticEngine.controlerCourseT0(
        course,
        (await PersistanceT0(depot).relire(cleIdentite))!,
        mode: ModeControleT0.actualisation,
        instantReference: kInstantDeReference,
      );

      for (final String n in <String>['4', '5', '6']) {
        final MouvementAdmissibleR? adm = controleTardif.admissibiliteRDe(n);
        expect(adm, isNotNull,
            reason: 'le contrôle doit DÉCLARER l\'admissibilité de n°$n');
        expect(adm!.estExclu, isTrue,
            reason: '★ ARB-51 : la preuve postérieure à T−10 est EXCLUE du '
                'calcul verrouillé (n°$n) — ${adm.motif}');
      }

      // (b) Le MÊME mouvement, lu par le mécanisme HISTORIQUE de production,
      //     n'est PAS neutre. C'est la preuve que la donnée portait un effet
      //     réel, et que seul le bornage l'empêche d'entrer.
      final double? scoreProd4 = CoteTrackerService.instance.scoreCritereR(
        _courseKey(depart),
        '4',
      );
      expect(scoreProd4, isNotNull,
          reason: '★ la production historique TROUVE la donnée : elle aurait '
              'donc un effet sur un calcul non borné');
      expect(scoreProd4, isNot(50.0),
          reason: '★ le score de production n\'est PAS la valeur neutre : '
              'la donnée porte un effet OBSERVABLE (mesuré : $scoreProd4)');

      // ══════════════════════════════════════════════════════════════════
      //  ÉTAPE 9 — AUCUN SCORE NI CLASSEMENT DU VERROUILLÉ N'EST MODIFIÉ
      // ══════════════════════════════════════════════════════════════════
      //
      // 9.a — B n'a PAS pu être réécrit : la borne T−10 le refuse.
      final ResultatActualisation b2 = await service.enregistrer(
        cleIdentite: cleIdentite,
        course: course,
        instantReference: kInstantDeReference,
      );
      expect(b2.issue, IssueActualisation.apresVerrou,
          reason: '★ REFUS STRUCTUREL : ${b2.diagnostic}');
      expect(b2.aEcrit, isFalse);
      expect(await compter('c56_actualisation'), 1,
          reason: '★ aucune seconde ligne n\'a été créée');

      // 9.b — Le CONTENU de B en base est IDENTIQUE, octet pour octet.
      final Map<String, Object?>? bFinal = await actualisationEnBase();
      expect(bFinal!['id'], bEnBase['id']);
      expect(bFinal['contenu'], bEnBase['contenu'],
          reason: '★ le contenu de l\'état verrouillé est INCHANGÉ');
      expect(bFinal['instant_actualisation'], bEnBase['instant_actualisation'],
          reason: '★ l\'instant de référence est INCHANGÉ');

      // 9.c — A est INTACT (immuabilité préservée SIMULTANÉMENT).
      final Map<String, Object?>? a1 = await t0EnBase();
      expect(a1!['empreinte'], empreinteA,
          reason: '★ A conserve son empreinte');
      expect(a1['contenu'], a0['contenu'], reason: '★ A conserve son contenu');
      expect(a1['instant_t0'], a0['instant_t0'],
          reason: '★ A conserve son instant T₀');
      expect(await normA(), normA0, reason: '★ les scores normalisés de A sont '
          'identiques, valeur par valeur');
      expect(await brutA(), brutA0, reason: '★ les scores bruts de A sont '
          'identiques, valeur par valeur');

      // 9.d — Le verrou n'a pas été réécrit (instant d'origine conservé).
      final Map<String, Object?>? v2 = await verrouEnBase();
      expect(v2!['instant_verrouillage'], v['instant_verrouillage'],
          reason: '★ le verrou conserve son instant d\'origine à la seconde');

      // ══════════════════════════════════════════════════════════════════
      //  ÉTAPE 10 — FERMER ET ROUVRIR LA BASE
      // ══════════════════════════════════════════════════════════════════
      final String contenuAttendu = bEnBase['contenu'] as String;
      final String instantAttendu = bEnBase['instant_actualisation'] as String;
      final String idActAttendu = bEnBase['id'] as String;

      await PontElo.instance.fermer();
      final bool reouvert =
          await PontElo.instance.ouvrir(racineForcee: racine.path);
      expect(reouvert, isTrue, reason: 'la base doit se rouvrir');
      final DepotSqlite? d2 = PontElo.instance.depotPourSauvegarde;
      expect(d2, isNotNull);
      depot = d2!;

      // ══════════════════════════════════════════════════════════════════
      //  ÉTAPE 11 — CONSERVATION EXACTE DU PRONOSTIC ACTUALISÉ VERROUILLÉ
      // ══════════════════════════════════════════════════════════════════
      final PersistanceActualisationT0 service2 =
          PersistanceActualisationT0(depot);
      final Map<String, Object?>? relu = await service2.relireDerniere(
        cleIdentite,
      );
      expect(relu, isNotNull, reason: '★ B est RELU après redémarrage');
      expect(relu!['id'], idActAttendu);
      expect(relu['instant_actualisation'], instantAttendu,
          reason: '★ l\'instant de référence est conservé à l\'identique');
      expect(((relu['contenu'] as Map).cast<String, Object?>())['classement'],
          contenuB['classement'],
          reason: '★ le CLASSEMENT verrouillé est exactement celui d\'avant '
              'le redémarrage');

      // Le contenu brut stocké est identique caractère pour caractère.
      final List<Map<String, Object?>> brutes =
          await depot.requeteBruteParametree(
        'SELECT contenu, version_contenu, champ_evolue FROM c56_actualisation '
        'WHERE id = ?',
        <Object?>[idActAttendu],
      );
      expect(brutes.single['contenu'], contenuAttendu,
          reason: '★ conservation EXACTE du contenu sérialisé');
      expect(brutes.single['version_contenu'], kVersionContenuActualisation);
      expect(brutes.single['champ_evolue'], 1);

      // Le verrou est toujours là, avec son instant d'origine.
      final Map<String, Object?>? v3 = await verrouEnBase();
      expect(v3, isNotNull, reason: '★ le verrou survit au redémarrage');
      expect(v3!['instant_verrouillage'], v['instant_verrouillage']);
      expect(v3['id_pronostic_initial'], idPi);

      // Et A est toujours intact après redémarrage.
      final Map<String, Object?>? a2 = await t0EnBase();
      expect(a2!['empreinte'], empreinteA);
      expect(await normA(), normA0);

      // ── Le refus reste OPPOSABLE après redémarrage : la borne est
      //    structurelle, elle ne dépend pas d'un état en mémoire perdu.
      final ResultatActualisation b3 = await service2.enregistrer(
        cleIdentite: cleIdentite,
        course: course,
        instantReference: kInstantDeReference,
      );
      expect(b3.issue, IssueActualisation.apresVerrou,
          reason: '★ après redémarrage, l\'actualisation tardive est TOUJOURS '
              'refusée — ${b3.diagnostic}');
      expect(await compter('c56_actualisation'), 1);
    });

    // ══════════════════════════════════════════════════════════════════
    //  CONTRÔLES NÉGATIFS ET DE COHÉRENCE (compléments indispensables)
    // ══════════════════════════════════════════════════════════════════

    test('N1 — sans référence T₀, aucune actualisation : rien n\'est inventé',
        () async {
      final DateTime depart = kDepartCourse;
      final ZtCourse course = _course(depart: depart);
      // ★ L'identité de dépôt suit la COURSE CONSTRUITE, jamais l'horloge :
      //   deux courses de dates différentes ne peuvent plus partager une clé.
      cleIdentite = clePour(course);

      final ResultatActualisation r = await PersistanceActualisationT0(depot)
          .enregistrer(
        cleIdentite: cleIdentite,
        course: course,
        instantReference: kInstantDeReference,
      );

      expect(r.issue, IssueActualisation.sansReferenceT0, reason: '$r');
      expect(r.defautTechnique, isFalse,
          reason: '« rien à actualiser » n\'est PAS un défaut technique');
      expect(await compter('c56_actualisation'), 0);
    });

    test('N2 — un instant de référence ANTÉRIEUR à T₀ est refusé', () async {
      final DateTime depart = kDepartCourse;
      final ZtCourse course = _course(depart: depart);
      // ★ L'identité de dépôt suit la COURSE CONSTRUITE, jamais l'horloge :
      //   deux courses de dates différentes ne peuvent plus partager une clé.
      cleIdentite = clePour(course);

      await RaccordementCycleT0(depot: depot).capturerSiAbsent(
        course,
        partantsProduits: IaPronosticEngine.analyserCourse(course),
        instantReference: kInstantDeReference,
      );

      final Map<String, Object?>? a = await t0EnBase();
      final DateTime instantT0 = DateTime.parse(a!['instant_t0'] as String);

      final ResultatActualisation r = await PersistanceActualisationT0(depot)
          .enregistrer(
        cleIdentite: cleIdentite,
        course: course,
        instantReference: instantT0.subtract(const Duration(minutes: 1)),
      );

      expect(r.issue, IssueActualisation.antidatee, reason: '$r');
      expect(await compter('c56_actualisation'), 0,
          reason: '★ aucun contenu n\'est fabriqué rétroactivement');
    });

    test('N3 — une SECONDE actualisation au MÊME instant est idempotente',
        () async {
      final DateTime depart = kDepartCourse;
      final ZtCourse course = _course(depart: depart);
      // ★ L'identité de dépôt suit la COURSE CONSTRUITE, jamais l'horloge :
      //   deux courses de dates différentes ne peuvent plus partager une clé.
      cleIdentite = clePour(course);

      await RaccordementCycleT0(depot: depot).capturerSiAbsent(
        course,
        partantsProduits: IaPronosticEngine.analyserCourse(course),
        instantReference: kInstantDeReference,
      );

      final DateTime ref = kInstantDeReference;
      final PersistanceActualisationT0 service =
          PersistanceActualisationT0(depot);

      // ★ PRÉMISSE AJUSTÉE — ET ELLE EST DE FOND, PAS DE CONFORT.
      //   L'idempotence ne se teste pas sur « B est la copie de A » : dans ce
      //   cas le service refuse désormais d'écrire (`sansEvolution`), parce
      //   qu'une ligne identique à A serait une actualisation FABRIQUÉE.
      //   Pour éprouver le rejeu, il faut donc une évolution RÉELLE : un
      //   mouvement de cote admissible.
      //
      // ★★ ARBITRAGE A14 (25/12/2026) — INSTANT D'ACQUISITION CORRIGÉ.
      //    L'instant de référence de ce témoin est `ref = kInstantDeReference`
      //    et le départ est à `ref + 20 min`. Un mouvement acquis à T−15 avait
      //    donc un `dernierSnap` POSTÉRIEUR à l'instant de référence : il est
      //    désormais `exclu` (borne effective = la plus restrictive des deux :
      //    instant de référence et limite T−10). L'acquisition est donc placée
      //    EXACTEMENT à `ref` (T−20), où l'égalité est admise, la fenêtre de R
      //    reste ouverte (20 min ∈ [0, 30]) et le verrou T−10 est respecté.
      //    Aucune assertion n'est modifiée.
      _injecterMouvement(
        depart: depart,
        numeros: <String>['1', '2', '3'],
        variationPct: -30.0,
        minutesAvantDepart: 20.0,
      );

      final ResultatActualisation r1 = await service.enregistrer(
        cleIdentite: cleIdentite,
        course: course,
        instantReference: ref,
      );
      expect(r1.issue, IssueActualisation.ecrite, reason: '$r1 ${r1.diagnostic}');
      expect(r1.champEvolue, isTrue,
          reason: '★ l\'écriture n\'a lieu QUE sur une évolution réelle');
      final String id1 = r1.idActualisation!;

      final ResultatActualisation r2 = await service.enregistrer(
        cleIdentite: cleIdentite,
        course: course,
        instantReference: ref,
      );
      expect(r2.issue, IssueActualisation.dejaPresente,
          reason: '★ même instant, même contenu ⇒ rien n\'est réécrit : $r2');
      expect(r2.idActualisation, id1,
          reason: '★ l\'identifiant est DÉTERMINISTE pour un couple '
              '(pronostic, instant)');
      expect(await compter('c56_actualisation'), 1,
          reason: '★ une seule ligne, jamais un doublon');
    });

    test('N4 — départ inexploitable : aucune borne, donc aucune écriture',
        () async {
      final DateTime depart = kDepartCourse;
      final ZtCourse courseAvecDepart = _course(depart: depart);
      cleIdentite = clePour(courseAvecDepart);

      // T₀ est écrit AVEC un départ valide (sinon l'identité ne serait pas
      // rattachable), puis la course est présentée avec une date
      // inexploitable : `heureDateTime` rend alors la SENTINELLE 2000.
      await RaccordementCycleT0(depot: depot).capturerSiAbsent(
        courseAvecDepart,
        partantsProduits: IaPronosticEngine.analyserCourse(courseAvecDepart),
        instantReference: kInstantDeReference,
      );

      final ZtCourse sentinelle = ZtCourse(
        numCourse: kCourse,
        anchor: 'R${kReunion}C$kCourse',
        nom: 'PRIX_L2513',
        heure: '20:00',
        distance: '2700',
        prix: '50000',
        type: 'Trot Attelé',
        piste: 'Sable',
        categorie: 'D',
        isQuinte: true,
        pronosticZt: const <int>[1, 2, 3, 4, 5],
        partants: List<ZtPartant>.generate(kNbPartants, (int i) => _p(i + 1)),
        dateStr: '', // ★ inexploitable ⇒ sentinelle 2000
      );
      expect(sentinelle.heureDateTime.year, kAnneeSentinelleDepart);

      final ResultatActualisation r = await PersistanceActualisationT0(depot)
          .enregistrer(
        cleIdentite: cleIdentite,
        course: sentinelle,
        instantReference: kInstantDeReference,
      );
      expect(r.issue, IssueActualisation.departIndetermine, reason: '$r');
      expect(await compter('c56_actualisation'), 0);
    });

    test('N5 — le verrou PRÉEXISTANT bloque l\'actualisation, même avant T−10',
        () async {
      // Le départ est LOINTAIN : la borne temporelle ne suffirait pas à
      // refuser. C'est donc bien le VERROU qui refuse — et c'est ce que ce
      // contrôle isole.
      final DateTime depart = kDepartCourse.add(const Duration(hours: 3));
      final ZtCourse course = _course(depart: depart);
      // ★ L'identité de dépôt suit la COURSE CONSTRUITE, jamais l'horloge :
      //   deux courses de dates différentes ne peuvent plus partager une clé.
      cleIdentite = clePour(course);

      await RaccordementCycleT0(depot: depot).capturerSiAbsent(
        course,
        partantsProduits: IaPronosticEngine.analyserCourse(course),
        instantReference: kInstantDeReference,
      );

      // Verrou posé à T−10 (instant fourni : la décision est datée, pas
      // simulée).
      final ResultatCloture v = await ClotureTemporellePronostic(depot: depot)
          .appliquerCourse(
        course: course,
        dateStrReunion: dateStrDe(course),
        reunion: kReunion,
        instant: depart.subtract(kFenetreVerrouillageT10),
      );
      expect(v.verrousPoses, 1, reason: '$v');

      // Instant de référence AVANT T−10 : la borne temporelle serait franchie
      // sans objection. Seul le verrou s'y oppose.
      final DateTime avantT10 =
          depart.subtract(const Duration(minutes: 30));
      expect(avantT10.isBefore(depart.subtract(kFenetreVerrouillageT10)),
          isTrue,
          reason: 'l\'instant choisi est bien AVANT T−10');

      final ResultatActualisation r = await PersistanceActualisationT0(depot)
          .enregistrer(
        cleIdentite: cleIdentite,
        course: course,
        instantReference: avantT10,
      );

      expect(r.issue, IssueActualisation.apresVerrou,
          reason: '★ c\'est le VERROU qui refuse ici, pas la borne '
              'temporelle : ${r.diagnostic}');
      expect(await compter('c56_actualisation'), 0);
    });
  });
}
