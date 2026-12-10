// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 3 / É9 — BRIQUE 7
//  CONTRE-ÉPREUVE RÉELLE DE LA QUALIFICATION `poseNormale`
//  (réserve §10.5 de CHECKLIST_LOT3_CHANTIER56.md)
// ═══════════════════════════════════════════════════════════════════════════
///
///  POURQUOI CETTE BRIQUE EXISTE
///  ────────────────────────────
///  La brique 6 a posé quatre qualifications, mais `poseNormale` n'a JAMAIS
///  été produite par une pose réelle :
///    · CL-2 ne produit qu'une pose RETARDÉE (+5 min) ;
///    · CL-1 n'observe qu'une ABSENCE de verrou.
///  Or `ClotureTemporellePronostic` ne pose un verrou que si
///  `instant >= depart − kFenetreVerrouillageT10`. Le retard est donc
///  arithmétiquement `>= 0`, et `poseNormale` ne peut apparaître QU'À
///  `retard == 0`, c'est-à-dire à l'égalité EXACTE T−10.
///
///  ⇒ Il fallait donc déclencher le service RÉEL à T−10 EXACTEMENT. C'est ce
///    que fait CN-1, sans insérer aucun verrou à la main, sans modifier
///    `kFenetreVerrouillageT10`, sans introduire de tolérance.
///
///  ANCRAGE TEMPOREL — pourquoi l'heure de départ est dérivée d'une horloge
///  ────────────────────────────────────────────────────────────────────────
///  `ZtCourse.heureDateTime` construit un `DateTime` LOCAL à partir de
///  `heure` + `dateStr`. Les instants de verrou, eux, sont écrits en UTC.
///  Pour que l'égalité T−10 soit EXACTE après conversion, le départ doit
///  porter une heure ronde : le décalage de fuseau (multiple entier de
///  15 min partout sur Terre) reste alors un multiple de 15 min, donc la
///  soustraction de 10 min tombe sur une minute valide, sans seconde parasite.
///  Un départ à `HH:30` garantit que T−10 vaut `HH:20`, quelle que soit la
///  position du fuseau par rapport à UTC.
///
///  ⚠️ LE DÉCLENCHEUR N'EST PAS SIMULÉ : c'est `ClotureTemporellePronostic`
///     qui décide, écrit, et publie son retard. La seule chose injectée est
///     l'HORLOGE (`horloge:` du service de qualification et `instant:` du
///     déclencheur), point d'injection prévu par la production elle-même.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_core/identifiants.dart'
    show cleCourseIdentite;
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/cloture_temporelle_pronostic.dart';
import 'package:pronostic_hippique/services/conservation_comparative_t0.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart'
    show IaPronosticEngine;
import 'package:pronostic_hippique/services/lecture_externe_t0.dart'
    show kFenetreVerrouillageT10;
import 'package:pronostic_hippique/services/persistance_actualisation_t0.dart'
    show ResultatActualisation;
import 'package:pronostic_hippique/services/raccordement_cycle_t0.dart';

// ── Une seule source temporelle, comme dans É7 et la brique 6 ─────────────
final DateTime kReference = () {
  final DateTime n = DateTime.now();
  return DateTime(n.year, n.month, n.day, n.hour, n.minute);
}();

String _ddmmyyyy(DateTime d) => '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

String _iso(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

const int kReunion = 6;
const int kCourse = 3;
const int kNbPartants = 7;

ZtPartant _p(int n) => ZtPartant(
      numero: '$n',
      nom: 'CHEVAL_$n',
      driver: 'D$n',
      entraineur: 'E$n',
      proprietaire: 'P$n',
      gains: '${1000 * n}',
      record: '1\'13"${n % 10}',
      musique: '2a1a4a${(n % 5) + 1}a',
      cote: '${3.0 + n}',
      ageSexe: '5 M',
      poids: 55.5 + n,
      placeDepartInt: n,
      joursRepos: 10 + n,
      hippodromeActuel: 'ENGHIEN',
      statsJockeyCsv: 'J$n|12|33|9',
      statsHippodromeCsv: 'E|15|40|11',
      statsEntraineurCsv: 'E$n|10|27|6',
      eloRating: 1510.0 + n * 9.0,
      eloNbCourses: 18,
      eloVariationMois: 1.8,
      statsTerrainCsv: 'bon|6|3|2',
      gainsDernierAn: n * 3900,
    );

/// Course dont le départ porte une heure RONDE, choISIE PLUSIEURS HEURES
/// APRÈS l'instant de référence.
///
/// ★ DEUX CONTRAINTES, ET ELLES SONT INDISSOCIABLES :
///
///   1. **Le départ doit être POSTÉRIEUR à T₀.** L'actualisation admissible est
///      refusée si `instantReference < instant_t0` (`IssueActualisation.
///      antidatee`). Si le départ tombait dans le passé ou tout près de
///      l'instant courant, T−10 précéderait T₀ et l'état B ne pourrait pas
///      être écrit — la contre-épreuve de `poseNormale` perdrait sa preuve
///      principale.
///
///      ⚠️ `[MESURÉ — 1er échec de la brique 7]` Ancrer le départ sur
///         `kReference.hour:30` rendait le test DÉPENDANT DE L'HEURE DE
///         CHARGEMENT : vert à 12:14, rouge en suite complète chargée à
///         14:58. La même faute ne doit pas être refaite.
///
///   2. **L'heure doit être RONDE (`HH:30`).** `ZtCourse.heureDateTime`
///      construit un `DateTime` LOCAL ; les instants de verrou sont en UTC.
///      Tout décalage de fuseau est un multiple de 15 min, donc
///      `HH:30 − 10 min = HH:20` reste une minute entière dans les deux
///      référentiels — l'égalité T−10 survit à la conversion.
///
///   Un décalage de jour est sans danger ICI, parce que `dateStr` est dérivé de
///   `depart` lui-même : `heureDateTime` reconstruit donc exactement le départ
///   voulu, dans le bon jour. Ce n'est vrai que parce que les deux champs
///   proviennent de la MÊME source.
ZtCourse _courseDuJour() {
  //   Marge de 6 h : le départ reste dans le futur même si le chargement du
  //   fichier intervient longtemps après `kReference`.
  final DateTime brut = kReference.add(const Duration(hours: 6));
  final DateTime depart = DateTime(brut.year, brut.month, brut.day, brut.hour, 30);

  //   ⚠️ Un franchissement de minuit est SANS EFFET : `dateStr` est dérivé de
  //      `depart` lui-même, donc `heureDateTime` reconstruit exactement le
  //      départ voulu, dans le bon jour. C'est la seule construction qui reste
  //      juste quelle que soit l'heure de chargement du fichier.
  expect(depart.isAfter(kReference.add(const Duration(hours: 4))), isTrue,
      reason: 'le départ doit rester largement POSTÉRIEUR à T₀, sinon '
          'l\'actualisation admissible serait refusée par `antidatee`');

  return ZtCourse(
    numCourse: kCourse,
    anchor: 'R${kReunion}C$kCourse',
    nom: 'PRIX_VERROUILLAGE_NORMAL',
    heure: '${depart.hour.toString().padLeft(2, '0')}:30',
    distance: '2875',
    prix: '52000',
    type: 'Trot Monté',
    piste: 'Cendrée',
    categorie: 'C',
    isQuinte: false,
    pronosticZt: const <int>[2, 1, 4, 3, 5],
    partants: List<ZtPartant>.generate(kNbPartants, (int i) => _p(i + 1)),
    dateStr: _ddmmyyyy(depart),
  );
}

/// Heure de départ telle qu'elle sera RÉELLEMENT interprétée par le modèle.
///
/// ★ On ne recalcule PAS la règle : on lit `course.heureDateTime`, la seule
///   autorité, afin de ne jamais construire une seconde vérité temporelle.
DateTime _departReel(ZtCourse c) => c.heureDateTime;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory racine;
  late DepotSqlite depot;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await IaMemoryService.instance.recharger();
    await PontElo.instance.fermer();

    racine = Directory.systemTemp.createTempSync('l3_e9_verrou_normal_');
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    final bool ok = await PontElo.instance.ouvrir(racineForcee: racine.path);
    expect(ok, isTrue, reason: 'le dépôt structuré doit s\'ouvrir');
    final DepotSqlite? d = PontElo.instance.depotPourSauvegarde;
    expect(d, isNotNull, reason: 'dépôt de production disponible');
    depot = d!;
  });

  tearDown(() async {
    await PontElo.instance.fermer();
    if (racine.existsSync()) racine.deleteSync(recursive: true);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  OUTILS — le CHEMIN RÉEL, jamais une insertion à la main
  // ═══════════════════════════════════════════════════════════════════════

  String cleDe(ZtCourse c) => cleCourseIdentite(
        dateCourse: _iso(DateTime(
          int.parse(c.dateStr.substring(4, 8)),
          int.parse(c.dateStr.substring(2, 4)),
          int.parse(c.dateStr.substring(0, 2)),
        )),
        reunion: kReunion,
        course: kCourse,
      );

  Future<void> capturerT0(
    ZtCourse c, {
    required DateTime instantReference,
  }) async {
    final ResultatRaccordementT0 r =
        await RaccordementCycleT0(depot: depot).capturerSiAbsent(
      c,
      partantsProduits: IaPronosticEngine.analyserCourse(c),
      instantReference: instantReference,
    );
    expect(r.captureEffectuee, isTrue,
        reason: 'l\'instantané T₀ doit réellement être écrit');
  }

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

  Future<VerdictVerrouillage> qualifier(
    String cle, {
    required DateTime maintenant,
  }) =>
      ConservationComparativeT0(
        depot: depot,
        horloge: () => maintenant,
      ).qualifierConservation(cle).then((ConservationCourse c) => c.verrouillage);

  Future<int> compter(String table) async {
    final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
      'SELECT COUNT(*) AS n FROM $table',
      const <Object?>[],
    );
    return (l.first['n'] as num).toInt();
  }

  Future<Map<String, Object?>?> ligneVerrou(String cle) async {
    final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
      'SELECT v.cible_t10, v.instant_verrouillage, v.etat '
      'FROM c56_verrou v '
      'JOIN c56_pronostic_initial p ON p.id = v.id_pronostic_initial '
      'WHERE p.cle_identite = ? LIMIT 1',
      <Object?>[cle],
    );
    return l.isEmpty ? null : l.first;
  }

  /// Empreinte d'IMMUABILITÉ du pronostic figé : identité + contenu + version.
  ///
  /// ★ `empreinte` porte une contrainte `UNIQUE` : si elle changeait, le
  ///   pronostic aurait été réécrit — ce que le verrou interdit.
  Future<Map<String, Object?>> empreintePronostic(String cle) async {
    final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
      'SELECT empreinte, contenu, version_contenu, instant_t0 '
      'FROM c56_pronostic_initial WHERE cle_identite = ? LIMIT 1',
      <Object?>[cle],
    );
    expect(l, isNotEmpty, reason: 'la référence T₀ doit exister');
    return l.first;
  }

  // ═══════════════════════════════════════════════════════════════════════
  //  CN-1 · VERROUILLAGE EFFECTIVEMENT RÉALISÉ À T−10
  // ═══════════════════════════════════════════════════════════════════════
  test('CN-1 — le verrou est posé à T−10 EXACTEMENT, persisté, qualifié '
      '`poseNormale`, le pronostic reste figé et aucun recalcul rétroactif '
      'n\'a lieu', () async {
    // ── A. Course dont le départ porte l'heure ronde, à distance de T₀. ──
    final ZtCourse c = _courseDuJour();
    final DateTime depart = _departReel(c);

    //   La sentinelle année 2000 signalerait un départ inexploitable : on
    //   vérifie que ce n'est PAS le cas, sinon le test ne prouverait rien.
    expect(depart.year, kReference.year,
        reason: 'le départ doit être exploitable, jamais la sentinelle');

    // ── B. T₀ capturé AVANT T−10 (le pronostic précède sa clôture). ─────
    await capturerT0(c, instantReference: kReference);
    final String cle = cleDe(c);
    final Map<String, Object?> empreinteAvant = await empreintePronostic(cle);
    final int nbPronosticsAvant = await compter('c56_pronostic_initial');

    //   ⚠️ GARDE ANTI-ASSERTION-VIDE : `empreinte` et `instant_t0` sont
    //      `TEXT NOT NULL` (schéma v6). Si l'un était nul, l'égalité
    //      ci-dessous pourrait être satisfaite par deux absences, et la
    //      preuve d'immobilité ne vaudrait rien. On l'exclut explicitement.
    expect(empreinteAvant['empreinte'], isNotNull,
        reason: 'une empreinte nulle rendrait la preuve d\'immobilité vaine');
    expect(empreinteAvant['contenu'], isNotNull);
    expect(empreinteAvant['instant_t0'], isNotNull);

    // ══ 1. LA CIBLE T−10 ET SON ATTEINTE EXACTE ═════════════════════════
    final DateTime cible = depart.subtract(kFenetreVerrouillageT10);
    expect(await compter('c56_verrou'), 0,
        reason: 'aucun verrou ne préexiste : la pose sera réelle');

    // ══ 2. LE DÉCLENCHEUR RÉEL, APPELÉ À T−10 EXACTEMENT ════════════════
    final ResultatCloture r = await cloturer(c, instant: cible);

    expect(r.issues['R$kReunion/C$kCourse'], IssueCloture.verrouPose,
        reason: '★ le service doit POSER le verrou, pas le trouver posé');
    expect(r.verrousPoses, 1, reason: 'une écriture réelle, comptée comme telle');
    expect(r.verrousDejaPoses, 0);
    expect(r.echecs, 0, reason: 'aucun échec d\'écriture');
    expect(r.examinees, 1, reason: 'la course est bien parvenue à T−10');

    //   Le retard MESURÉ par la production doit être NULLE : c'est la
    //   définition même d'une clôture ponctuelle (PAS une tolérance).
    final Duration? retard = r.retards['R$kReunion/C$kCourse'];
    expect(retard, isNotNull);
    expect(retard, Duration.zero,
        reason: '★ décidé À T−10 : retard nul, et il est publié');
    expect(r.retardMaximal, Duration.zero);
    expect(r.comporteUnRetard, isFalse,
        reason: 'aucune clôture tardive ne doit être présentée comme à l\'heure'
            ' — ici elle l\'est réellement');

    // ══ 3. PERSISTANCE RÉELLE DANS SQLITE ═══════════════════════════════
    expect(await compter('c56_verrou'), 1,
        reason: '★ la ligne existe en base, elle n\'est pas seulement décidée');

    final Map<String, Object?>? v = await ligneVerrou(cle);
    expect(v, isNotNull, reason: 'le verrou est rattaché par identité');
    final String cibleStockee = v!['cible_t10'] as String;
    final String poseStockee = v['instant_verrouillage'] as String;
    expect(v['etat'], 'verrouille');

    //   CONCORDANCE entre l'heure cible et l'heure effective du verrouillage,
    //   lues dans la BASE (pas dans l'objet rendu par le service).
    expect(DateTime.parse(cibleStockee).toUtc(), cible.toUtc(),
        reason: '★ `cible_t10` persistée == `depart − 10 min`');
    expect(DateTime.parse(poseStockee).toUtc(), cible.toUtc(),
        reason: '★ `instant_verrouillage` persisté == T−10 exactement');

    // ══ 4. L'ÉTAT B A BIEN ÉTÉ FIGÉ SOUS LE VERROU ══════════════════════
    final ResultatActualisation? act = r.actualisations['R$kReunion/C$kCourse'];
    expect(act, isNotNull,
        reason: 'l\'actualisation admissible doit avoir été tentée AVANT le '
            'verrou, à l\'égalité T−10');
    expect(act!.etatBPresent, isTrue,
        reason: '★ le verrou protège un état B réel, pas un état vide');

    // ══ 5. QUALIFICATION `poseNormale` — LE CŒUR DE LA RÉSERVE §10.5 ════
    final VerdictVerrouillage verdict =
        await qualifier(cle, maintenant: cible);
    expect(verdict, VerdictVerrouillage.poseNormale,
        reason: '★ `poseNormale` enfin produite par une pose RÉELLE à T−10');
    expect(verdict, isNot(VerdictVerrouillage.poseRetardee),
        reason: 'un retard nul n\'est pas un retard');
    expect(verdict, isNot(VerdictVerrouillage.manquee),
        reason: 'le verrou existe : il ne peut pas être manqué');
    expect(verdict, isNot(VerdictVerrouillage.indeterminate),
        reason: 'toutes les données sont présentes');

    // ══ 6. IDEMPOTENCE + ABSENCE DE RECALCUL RÉTROACTIF ═════════════════
    final int actAvant = await compter('c56_actualisation');

    //   Une SECONDE clôture, une minute APRÈS T−10, sur la même course.
    final ResultatCloture r2 = await cloturer(
      c,
      instant: cible.add(const Duration(minutes: 1)),
    );
    expect(r2.issues['R$kReunion/C$kCourse'], IssueCloture.verrouDejaPose,
        reason: '★ un verrou existant n\'est jamais réécrit : succès, pas échec');
    expect(r2.verrousPoses, 0, reason: 'aucune seconde écriture de verrou');
    expect(await compter('c56_verrou'), 1, reason: 'toujours une seule ligne');

    //   L'instant d'origine du verrou est CONSERVÉ, pas remplacé par l'instant
    //   tardif : c'est ce qui interdit de « dater » après coup une clôture.
    final Map<String, Object?>? v2 = await ligneVerrou(cle);
    expect(v2!['instant_verrouillage'], poseStockee,
        reason: '★ l\'instant de verrouillage d\'origine est conservé tel quel');

    //   Aucune actualisation postérieure à T−10 n'est écrite : la borne
    //   d'admissibilité refuse, et le pronostic n'est pas réactualisé.
    expect(await compter('c56_actualisation'), actAvant,
        reason: '★ aucune écriture d\'état B après le verrou');

    final ResultatActualisation? act2 = r2.actualisations['R$kReunion/C$kCourse'];
    expect(act2, isNotNull);
    expect(act2!.aEcrit, isFalse,
        reason: 'rien n\'est écrit hors de la fenêtre admissible');
    expect(act2.refuse, isTrue,
        reason: 'le refus est nommé, jamais silencieux');

    // ══ 7. STABILITÉ DU PRONOSTIC IA + PMU APRÈS VERROUILLAGE ═══════════
    final Map<String, Object?> empreinteApres = await empreintePronostic(cle);
    expect(empreinteApres['empreinte'], isNotNull);
    expect(empreinteApres['empreinte'], empreinteAvant['empreinte'],
        reason: '★ `empreinte` est UNIQUE : identique ⇒ aucun recalcul rétroactif');
    expect(empreinteApres['contenu'], empreinteAvant['contenu'],
        reason: '★ le contenu du pronostic est INCHANGÉ');
    expect(empreinteApres['version_contenu'], empreinteAvant['version_contenu']);
    expect(empreinteApres['instant_t0'], empreinteAvant['instant_t0'],
        reason: '★ T₀ n\'est pas réécrit par la clôture');

    //   Aucun pronostic n'a été CRÉÉ par la clôture : elle fige, elle ne
    //   produit pas un second pronostic (pas de reconstruction rétroactive).
    expect(await compter('c56_pronostic_initial'), nbPronosticsAvant,
        reason: '★ la clôture n\'ajoute AUCUNE ligne de pronostic');

    //   Et la qualification ne dépend PAS de l'instant d'interrogation : elle
    //   dépend de l'instant RÉELLEMENT PERSISTÉ.
    expect(await qualifier(cle, maintenant: cible.add(const Duration(minutes: 1))),
        VerdictVerrouillage.poseNormale,
        reason: 'qualifier plus tard ne transforme pas une pose normale en '
            'retard : le retard est celui de la POSE, pas de la lecture');
    expect(
        await qualifier(cle, maintenant: cible.add(const Duration(hours: 5))),
        VerdictVerrouillage.poseNormale,
        reason: 'la qualification reste stable après la course');
  });
}
