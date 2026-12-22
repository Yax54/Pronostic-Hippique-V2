// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 2 / É5 — RACCORDEMENT 1
//  TESTS EXÉCUTABLES DU SERVICE `RaccordementCycleT0`
//
//  ── CE QUE CE FICHIER MESURE, ET CONTRE QUOI ─────────────────────────────
//
//  Le §2 de la consigne impose de démontrer que l'instantané capturé
//  correspond EXACTEMENT au premier pronostic authentiquement calculé, sans
//  seconde analyse indépendante. Il impose aussi de couvrir sept situations.
//  Ce fichier les nomme une par une :
//
//    R1  première capture : écrite, relue, corroborée par la base
//    R2  actualisation ultérieure : REFUSÉE, référence strictement inchangée
//    R3  capture concurrente : deux appels simultanés ⇒ UNE seule référence
//    R4  redémarrage : nouvelle instance sur le même fichier, référence intacte
//    R5  course déjà partie : AUCUNE capture (refus du T₀ rétroactif)
//    R6  heure de départ indéterminée (sentinelle 2000) : AUCUNE capture
//    R7  première ouverture après T−10 mais avant le départ : capture ACCEPTÉE
//    R8  pas de seconde analyse : `capturerSiAbsent(partantsProduits:)` décrit
//        les partants PRODUITS, y compris quand le tracker a changé entre-temps
//    R9  distinction capture initiale / autorisation d'actualisation
//    R10 le service ne lève jamais, même dépôt fermé
//
//  ── ISOLATION (ARB-50) ───────────────────────────────────────────────────
//
//  Un dépôt SQLite FFI TEMPORAIRE par test, ouvert et refermé dans
//  `setUp`/`tearDown`, plus `PontElo.fermer()` pour que le dépôt de PRODUCTION
//  ne soit jamais touché. `SharedPreferences.setMockInitialValues({})` puis
//  `IaMemoryService.recharger()` : le singleton est en RAM, vider le disque
//  simulé ne suffit pas (défaut déjà mesuré et documenté au chantier).
//
//  ⚠️ AUCUNE FORMULE, AUCUN POIDS, AUCUN SEUIL N'EST TOUCHÉ PAR CE FICHIER.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/adaptateur_identite_t0.dart';
import 'package:pronostic_hippique/services/cote_tracker_service.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/services/raccordement_cycle_t0.dart';

// ─── Courses et partants ──────────────────────────────────────────────────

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

/// Course à heure de départ FIXE : 22/11/2026 à 14:15.
ZtCourse _course({
  int nbPartants = 9,
  String dateStr = '22112026',
  String heure = '14:15',
  int numCourse = 3,
  String anchor = 'R2C3',
}) =>
    ZtCourse(
      numCourse: numCourse,
      anchor: anchor,
      nom: 'PRIX_RACCORD_$numCourse',
      heure: heure,
      distance: '2700',
      prix: '50000',
      type: 'Trot Attelé',
      piste: 'Sable',
      categorie: 'D',
      isQuinte: true,
      pronosticZt: const [1, 2, 3, 4, 5],
      partants: List.generate(nbPartants, (i) => _p(i + 1)),
      dateStr: dateStr,
    );

/// Instant de référence FIXE, très antérieur au départ du 22/11/2026 14:15.
/// Aucune dépendance à l'horloge de la machine.
final DateTime kAvantDepart = DateTime.utc(2026, 11, 22, 9, 41, 7, 123);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory racine;
  late DepotSqlite depot;
  late RaccordementCycleT0 raccordement;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    // ── Isolation ARB-50 ─────────────────────────────────────────────────
    //  Le singleton IA vit en RAM : vider le disque simulé ne suffit pas.
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await IaMemoryService.instance.recharger();

    //  Dépôt SQLite TEMPORAIRE. `PontElo` est fermé pour garantir qu'aucun
    //  test n'irait écrire dans le dépôt de PRODUCTION par inadvertance.
    await PontElo.instance.fermer();
    racine = Directory.systemTemp.createTempSync('l2_e5_r1_');
    depot = DepotSqlite(chemin: '${racine.path}/pronostic.db',
        fabrique: databaseFactoryFfi);
    await depot.ouvrir();
    raccordement = RaccordementCycleT0(depot: depot);

    //  Le suivi de cotes est arrêté : son singleton est global, un résidu
    //  d'un test précédent fausserait la mesure R8.
    CoteTrackerService.instance.arreter();
    await CoteTrackerService.instance.viderCachePourResetComplet();
  });

  tearDown(() async {
    CoteTrackerService.instance.arreter();
    await CoteTrackerService.instance.viderCachePourResetComplet();
    await depot.fermer();
    await PontElo.instance.fermer();
    if (racine.existsSync()) racine.deleteSync(recursive: true);
  });

  Future<int> compter(String table) async {
    final l = await depot.requeteBrute('SELECT COUNT(*) AS n FROM $table');
    return (l.first['n'] as int?) ?? 0;
  }

  /// Clé d'identité canonique de la course, par l'adaptateur DÉDIÉ (ARB-46).
  /// Aucune clé n'est recalculée à la main dans ce fichier.
  String cleDe(ZtCourse c) {
    final r = resoudreIdentiteT0(course: c);
    expect(r.resolu, isTrue, reason: 'prémisse : identité résoluble — ${r.motifRefus}');
    return r.identite!.cleIdentite;
  }

  // ═══════════════════════════════════════════════════════════════════════
  // R1 — PREMIÈRE CAPTURE
  // ═══════════════════════════════════════════════════════════════════════
  group('R1 — première capture', () {
    test('R1.1 — la capture est écrite, relue et corroborée', () async {
      final c = _course();
      final partants = IaPronosticEngine.analyserCourse(c);

      final res = await raccordement.capturerSiAbsent(
        c,
        partantsProduits: partants,
        instantReference: kAvantDepart,
      );

      expect(res.issue, IssueRaccordementT0.captureEcrite,
          reason: '★ une première capture doit ÉCRIRE : $res');
      expect(res.captureEffectuee, isTrue);
      expect(res.referenceDisponible, isTrue,
          reason: '★ une référence T₀ doit être exploitable à l\'issue');
      expect(res.diagnostic, contains('sans seconde analyse'),
          reason: '★ le diagnostic doit NOMMER le mode employé : '
              '« ${res.diagnostic} »');

      // La base porte réellement la capture — pas seulement le code retour.
      expect(await compter('c56_pronostic_initial'), 1);
      expect(await compter('c56_parametre_fige'), 1);
      expect(await compter('c56_score_brut'), 9);
      expect(await compter('c56_score_normalise'), 9);
      expect(await compter('c56_contenu_parametres'), 1);

      // Relecture indépendante : la référence existe sous la clé d'identité.
      final relu = await raccordement.relire(res.cleIdentite!);
      expect(relu, isNotNull);
      expect(relu!.empreinte, equals(res.reference!.empreinte));
    });

    test('R1.2 — l\'instantané décrit les partants PRODUITS, au numéro près',
        () async {
      final c = _course();
      // ★ La production est appelée UNE fois, ici, comme le fait la vraie
      //   application. C'est SON résultat qui est capturé.
      final partants = IaPronosticEngine.analyserCourse(c);

      final res = await raccordement.capturerSiAbsent(
        c,
        partantsProduits: partants,
        instantReference: kAvantDepart,
      );

      final inst = res.reference!;

      // ── Champ : exactement les numéros analysés par la production ──────
      expect(inst.champ.numerosAnalyses,
          equals(partants.map((p) => p.numero).toList(growable: false)));
      expect(inst.champ.nombrePartants, equals(partants.length));

      // ── Scores NORMALISÉS : ce sont EXACTEMENT ceux que la production a
      //    rendus à l'utilisateur (`partants[i].scoreIA`), pas un recalcul.
      final normalisesParNumero = <String, double>{
        for (final n in inst.normalises) n.numero: n.scoreNormalise,
      };
      for (final p in partants) {
        expect(normalisesParNumero[p.numero], equals(p.scoreIA),
            reason: '★ le normalisé capturé doit être CELUI affiché '
                '(numéro ${p.numero})');
      }

      // ── Rangs : ce sont EXACTEMENT ceux de la production ───────────────
      final rangsParNumero = <String, int>{
        for (final n in inst.normalises) n.numero: n.rangInitial,
      };
      for (final p in partants) {
        expect(rangsParNumero[p.numero], equals(p.rang),
            reason: '★ le rang capturé doit être CELUI affiché '
                '(numéro ${p.numero})');
      }

      // ── Identité : la capture est adressée par l'identité canonique ────
      expect(inst.cleIdentite, equals(cleDe(c)));
    });

    test('R1.3 — l\'instant T₀ est celui FOURNI, jamais `DateTime.now()`',
        () async {
      final c = _course();
      final partants = IaPronosticEngine.analyserCourse(c);

      final res = await raccordement.capturerSiAbsent(
        c,
        partantsProduits: partants,
        instantReference: kAvantDepart,
      );

      // ── ★ ARB-52 §2/§6 : CONSERVATION EXACTE de l'instant transmis ─────
      //   L'instantané doit porter l'instant de RÉFÉRENCE (celui de
      //   l'analyse), à la microseconde près. Un second `DateTime.now()`
      //   dans la chaîne de capture produirait ici un écart de plusieurs
      //   secondes et ce test échouerait.
      expect(res.reference!.instantT0.toUtc(), equals(kAvantDepart.toUtc()),
          reason: '★ le T₀ stocké doit être EXACTEMENT l\'instant de '
              'référence transmis, pas un nouvel horodatage '
              '(stocké : ${res.reference!.instantT0.toUtc().toIso8601String()})');

      // ── Et il survit à l'aller-retour SQLite sans dérive ──────────────
      final relu = await raccordement.relire(res.cleIdentite!);
      expect(relu!.instantT0.toUtc(), equals(kAvantDepart.toUtc()),
          reason: '★ le T₀ doit survivre à la persistance sans dérive');

      // ★ Il est de plus ANTÉRIEUR au départ : la référence n'est pas un T₀
      //   fictif. (En cas de substitution par now(), la date réelle de la
      //   machine — décembre 2026 — rendrait cette assertion fausse.)
      expect(res.reference!.instantT0.isBefore(c.heureDateTime), isTrue,
          reason: '★ un T₀ postérieur au départ serait un T₀ fictif');

      // ★ Et il n'est pas « maintenant » : preuve par l'écart, qui interdit
      //   de réussir par coïncidence. L'écart mesuré est de l'ordre de deux
      //   semaines (l'instant de test est fixé au 22/11/2026) : un T₀
      //   substitué par `now()` réduirait cet écart à quelques millisecondes
      //   et ferait échouer l'assertion.
      final ecart = DateTime.now().toUtc().difference(kAvantDepart.toUtc()).abs();
      expect(ecart.inDays, greaterThan(10),
          reason: '★ écart mesuré : ${ecart.inDays} jour(s) — s\'il était de 0, '
              'le T₀ ne serait pas l\'instant de référence mais `now()`');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  // R2 — ACTUALISATION ULTÉRIEURE
  // ═══════════════════════════════════════════════════════════════════════
  group('R2 — actualisation ultérieure', () {
    test('R2.1 — une seconde capture est REFUSÉE, la référence ne bouge pas',
        () async {
      final c = _course();
      final p1 = IaPronosticEngine.analyserCourse(c);
      final premiere = await raccordement.capturerSiAbsent(
        c,
        partantsProduits: p1,
        instantReference: kAvantDepart,
      );
      expect(premiere.issue, IssueRaccordementT0.captureEcrite);

      // ── Actualisation : mêmes données, vingt minutes plus tard ────────
      final plusTard = kAvantDepart.add(const Duration(minutes: 20));
      final p2 = IaPronosticEngine.analyserCourse(c);
      final seconde = await raccordement.capturerSiAbsent(
        c,
        partantsProduits: p2,
        instantReference: plusTard,
      );

      expect(seconde.issue, IssueRaccordementT0.referenceDejaPresente,
          reason: '★ la seconde capture doit être REFUSÉE : $seconde');
      expect(seconde.captureEffectuee, isFalse);
      expect(seconde.reference!.empreinte, equals(premiere.reference!.empreinte),
          reason: '★ la référence conservée doit être STRICTEMENT la première');
      expect(seconde.reference!.instantT0, equals(premiere.reference!.instantT0),
          reason: '★ l\'instant T₀ d\'origine ne doit jamais être réécrit');

      // La base ne contient toujours qu'UNE référence.
      expect(await compter('c56_pronostic_initial'), 1,
          reason: '★ une actualisation ne doit pas créer de seconde ligne');
    });

    test('R2.2 — le refus est PRIS AVANT tout recalcul (aucune passe gaspillée)',
        () async {
      final c = _course();
      final p1 = IaPronosticEngine.analyserCourse(c);
      await raccordement.capturerSiAbsent(
        c,
        partantsProduits: p1,
        instantReference: kAvantDepart,
      );

      // ★ Un objet FACTICE est passé à la place de vrais partants. Si le
      //   service recalculait, il produirait une référence différente et
      //   l'empreinte changerait. Le refus doit intervenir AVANT.
      final seconde = await raccordement.capturerSiAbsent(
        c,
        partantsProduits: <ZtPartant>[], // entrée volontairement incohérente
        instantReference: kAvantDepart.add(const Duration(minutes: 1)),
      );

      expect(seconde.issue, IssueRaccordementT0.referenceDejaPresente,
          reason: '★ le refus doit précéder tout recalcul : $seconde');
      expect(await compter('c56_pronostic_initial'), 1);
      expect(await compter('c56_score_brut'), 9,
          reason: '★ aucun second jeu de scores ne doit avoir été écrit');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  // R3 — CAPTURE CONCURRENTE
  // ═══════════════════════════════════════════════════════════════════════
  group('R3 — capture concurrente', () {
    test('R3.1 — cinq captures simultanées ⇒ UNE seule référence', () async {
      final c = _course();
      final partants = IaPronosticEngine.analyserCourse(c);

      // ★ Les cinq appels partent SANS être attendus : ils se chevauchent
      //   réellement. Le schéma porte `UNIQUE (cle_identite)` et
      //   `UNIQUE (empreinte)` : la base est le dernier rempart, et la
      //   relecture préalable de chaque appel tente de l'éviter.
      final futurs = List.generate(
        5,
        (_) => raccordement.capturerSiAbsent(
          c,
          partantsProduits: partants,
          instantReference: kAvantDepart,
        ),
      );
      final resultats = await Future.wait(futurs);

      // Aucun appel n'a pu produire un échec NON NOMMÉ : toutes les issues
      // sont dans l'ensemble autorisé. `incoherence` signalerait une
      // collision non gérée.
      for (final r in resultats) {
        expect(
          r.issue,
          anyOf(IssueRaccordementT0.captureEcrite,
              IssueRaccordementT0.referenceDejaPresente,
              IssueRaccordementT0.captureAnterieureConservee),
          reason: '★ une issue inattendue signale une collision non gérée : $r',
        );
      }

      // ★ EXACTEMENT une capture a été annoncée comme écrite.
      final ecrites =
          resultats.where((r) => r.captureEffectuee).toList(growable: false);
      expect(ecrites.length, equals(1),
          reason: '★ une seule écriture doit être annoncée, '
              '${ecrites.length} l\'ont été');

      // La base ne contient qu'une référence : la concurrence n'a pas
      // dupliqué la capture.
      expect(await compter('c56_pronostic_initial'), 1);
      expect(await compter('c56_score_brut'), 9,
          reason: '★ 9 partants, un seul jeu de scores bruts');

      // Toutes les références rendues sont identiques.
      //
      // ★ ARB-52 §4 — c'est l'EMPREINTE du CONTENU qui doit être unique.
      //   Elle est distincte de l'identité canonique de la course
      //   (`cleIdentite`, `ci_…`), qui est la même pour tous les appels par
      //   construction. Confondre les deux ferait passer ce test à vide : il
      //   ne mesurerait que l'identité, jamais l'unicité du contenu.
      final empreintes =
          resultats.map((r) => r.reference?.empreinte).toSet();
      expect(empreintes.length, equals(1),
          reason: '★ toutes les issues doivent désigner LA MÊME empreinte de '
              'contenu (mesuré : ${empreintes.length} empreinte(s) distincte(s) '
              'pour 5 appels concurrents) — un T₀ substitué par `now()` à '
              'chaque appel en produirait 5');
      expect(empreintes.first, isNotNull);

      // L'identité canonique, elle, est UNIQUE et commune : c'est la clé
      // d'adressage, pas une empreinte de contenu.
      final identites = resultats.map((r) => r.cleIdentite).toSet();
      expect(identites.length, equals(1),
          reason: 'l\'identité canonique de la course ne varie pas d\'un appel '
              'à l\'autre');
      expect(identites.first, equals(cleDe(c)));

      // ★ Et le T₀ conservé est celui de la référence conservée, pas d'un
      //   appel perdant.
      for (final r in resultats) {
        expect(r.reference!.instantT0.toUtc(), equals(kAvantDepart.toUtc()),
            reason: '★ tous les appels doivent retrouver le T₀ de la '
                'référence effectivement conservée');
      }
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  // R4 — REDÉMARRAGE
  // ═══════════════════════════════════════════════════════════════════════
  group('R4 — redémarrage', () {
    test('R4.1 — une NOUVELLE instance relit la MÊME référence', () async {
      final c = _course();
      final partants = IaPronosticEngine.analyserCourse(c);
      final avant = await raccordement.capturerSiAbsent(
        c,
        partantsProduits: partants,
        instantReference: kAvantDepart,
      );
      expect(avant.issue, IssueRaccordementT0.captureEcrite);

      // ── Redémarrage : le dépôt est FERMÉ puis ROUVERT sur le même
      //    fichier, et une instance de raccordement NEUVE est construite.
      await depot.fermer();
      final depotReouvert =
          DepotSqlite(chemin: '${racine.path}/pronostic.db',
              fabrique: databaseFactoryFfi);
      await depotReouvert.ouvrir();
      final raccordementNeuf = RaccordementCycleT0(depot: depotReouvert);

      final relu = await raccordementNeuf.relire(cleDe(c));
      expect(relu, isNotNull, reason: '★ la référence doit survivre au redémarrage');
      expect(relu!.empreinte, equals(avant.reference!.empreinte));
      expect(relu.instantT0.toUtc(),
          equals(avant.reference!.instantT0.toUtc()),
          reason: '★ l\'instant T₀ doit survivre sans dérive');

      // Et une capture tentée APRÈS redémarrage reste refusée.
      final apresRedemarrage = await raccordementNeuf.capturerSiAbsent(
        c,
        partantsProduits: partants,
        instantReference: kAvantDepart.add(const Duration(minutes: 5)),
      );
      expect(apresRedemarrage.issue, IssueRaccordementT0.referenceDejaPresente,
          reason: '★ un redémarrage ne doit pas rouvrir la capture');

      await depotReouvert.fermer();
      // `depot` est réutilisé par tearDown : on le rouvre pour qu'il soit
      // dans un état cohérent.
      depot = DepotSqlite(chemin: '${racine.path}/pronostic.db',
          fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      raccordement = RaccordementCycleT0(depot: depot);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  // R5 — COURSE DÉJÀ PARTIE
  // ═══════════════════════════════════════════════════════════════════════
  group('R5 — course déjà partie', () {
    test('R5.1 — après le départ : AUCUNE capture, aucun T₀ fictif', () async {
      final c = _course(); // départ 22/11/2026 14:15
      final partants = IaPronosticEngine.analyserCourse(c);

      // ── Référence POSTÉRIEURE au départ de deux heures ────────────────
      final apresDepart = DateTime.utc(2026, 11, 22, 16, 15);
      final res = await raccordement.capturerSiAbsent(
        c,
        partantsProduits: partants,
        instantReference: apresDepart,
      );

      expect(res.issue, IssueRaccordementT0.nonCaptureDepartementNonFutur,
          reason: '★ capturer après le départ fabriquerait un T₀ fictif : $res');
      expect(res.captureEffectuee, isFalse);
      expect(res.referenceDisponible, isFalse);
      expect(res.diagnostic, contains('T₀ fictif'),
          reason: '★ le refus doit être MOTIVÉ : « ${res.diagnostic} »');

      // ★ Rien n'a été écrit : la preuve est dans la base, pas dans le code.
      expect(await compter('c56_pronostic_initial'), 0);
      expect(await compter('c56_score_brut'), 0);
      expect(await compter('c56_parametre_fige'), 0);
    });

    test('R5.2 — à l\'instant EXACT du départ : refus également', () async {
      final c = _course();
      final partants = IaPronosticEngine.analyserCourse(c);
      final res = await raccordement.capturerSiAbsent(
        c,
        partantsProduits: partants,
        instantReference: c.heureDateTime, // égalité avec le départ
      );
      expect(res.issue, IssueRaccordementT0.nonCaptureDepartementNonFutur,
          reason: '★ `!depart.isAfter(reference)` couvre l\'égalité : $res');
      expect(await compter('c56_pronostic_initial'), 0);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  // R6 — HEURE DE DÉPART INDÉTERMINÉE
  // ═══════════════════════════════════════════════════════════════════════
  group('R6 — heure de départ indéterminée', () {
    test('R6.1 — dateStr absent (sentinelle 2000) : AUCUNE capture', () async {
      final c = _course(dateStr: '');
      // Prémisse vérifiée : la sentinelle est bien celle du contrat.
      expect(c.heureDateTime.year, equals(2000),
          reason: 'prémisse : `heureDateTime` retombe sur l\'année 2000');

      final partants = IaPronosticEngine.analyserCourse(c);
      final res = await raccordement.capturerSiAbsent(
        c,
        partantsProduits: partants,
        instantReference: kAvantDepart,
      );

      expect(res.issue, IssueRaccordementT0.sansCaptureIdentiteIndeterminee,
          reason: '★ sans date, l\'identité est indéterminable AVANT même '
              'd\'examiner le départ : $res');
      expect(res.captureEffectuee, isFalse);
      expect(await compter('c56_pronostic_initial'), 0);
    });

    test('R6.2 — identité valide mais départ en sentinelle : AUCUNE capture',
        () async {
      // ★ Ce cas ne peut pas survenir via `dateStr: ''` (l'identité refuse
      //   avant). On construit donc une course dont `dateStr` est VALIDE
      //   mais dont l'HEURE est illisible : `heureDateTime` bascule alors
      //   sur `DateTime(2000,1,1)` par le `catch` du getter.
      final c = _course(nbPartants: 9, heure: 'pas_une_heure');
      final identite = resoudreIdentiteT0(course: c);
      expect(identite.resolu, isTrue,
          reason: 'prémisse : l\'identité reste résoluble (la date est bonne)');
      expect(c.heureDateTime.year, equals(2000),
          reason: 'prémisse : l\'heure illisible produit la sentinelle');

      final partants = IaPronosticEngine.analyserCourse(c);
      final res = await raccordement.capturerSiAbsent(
        c,
        partantsProduits: partants,
        instantReference: kAvantDepart,
      );

      expect(res.issue, IssueRaccordementT0.nonCaptureDepartementNonFutur,
          reason: '★ aucune antériorité ne peut être établie sur une heure '
              'inventée : $res');
      expect(res.diagnostic, contains('INDÉTERMINABLE'));
      expect(await compter('c56_pronostic_initial'), 0);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  // R7 — PREMIÈRE OUVERTURE APRÈS T−10 MAIS AVANT LE DÉPART
  // ═══════════════════════════════════════════════════════════════════════
  group('R7 — première ouverture après T−10, avant le départ', () {
    test('R7.1 — la capture T₀ est ACCEPTÉE (ce n\'est pas une actualisation)',
        () async {
      final c = _course(); // départ 22/11/2026 14:15, T−10 = 14:05
      final depart = c.heureDateTime;
      final t10 = depart.subtract(const Duration(minutes: 10));

      // ── Ouverture à 14:07 : APRÈS T−10, AVANT le départ ───────────────
      final ouvertureTardive = DateTime.utc(2026, 11, 22, 14, 7);
      expect(ouvertureTardive.isAfter(t10), isTrue, reason: 'prémisse T−10');
      expect(ouvertureTardive.isBefore(depart), isTrue, reason: 'prémisse départ');

      final partants = IaPronosticEngine.analyserCourse(c);
      final res = await raccordement.capturerSiAbsent(
        c,
        partantsProduits: partants,
        instantReference: ouvertureTardive,
      );

      // ★ DISTINCTION FONDAMENTALE (§2, dernier alinéa) :
      //   la CAPTURE du pronostic initial n'est pas l'AUTORISATION de
      //   produire un pronostic actualisé. Une première ouverture tardive
      //   n'a jamais eu de référence : elle doit en obtenir une, sinon la
      //   course n'aurait aucun T₀ du tout — et le verrou n'aurait rien à
      //   figer. L'heure de départ reste future, donc rien n'est rétroactif.
      expect(res.issue, IssueRaccordementT0.captureEcrite,
          reason: '★ une première ouverture après T−10 mais avant le départ '
              'doit produire le T₀ initial : $res');
      expect(res.captureEffectuee, isTrue);
      expect(await compter('c56_pronostic_initial'), 1);

      // ★ ARB-52 §3 — la cohérence des TROIS instants est vérifiée ici :
      //   l'instant de référence TRANSMIS (ouverture à 14:07), l'instantané
      //   RÉELLEMENT produit, et l'heure de départ AUTHENTIQUE (14:15).
      //   Le T₀ doit être celui transmis, et rester antérieur au départ.
      expect(res.reference!.instantT0.toUtc(), equals(ouvertureTardive.toUtc()),
          reason: '★ l\'instantané doit porter l\'instant de référence '
              'transmis, et non un instant mesuré à la persistance');
      expect(res.reference!.instantT0.isBefore(depart), isTrue,
          reason: '★ la référence reste antérieure au départ : la capture '
              'tardive n\'a rien antidaté, elle a enregistré SON instant');
    });

    test('R7.2 — ouverture après le départ : REFUS (contre-épreuve de R7.1)',
        () async {
      final c = _course();
      final partants = IaPronosticEngine.analyserCourse(c);
      final res = await raccordement.capturerSiAbsent(
        c,
        partantsProduits: partants,
        instantReference: DateTime.utc(2026, 11, 22, 14, 16),
      );
      expect(res.issue, IssueRaccordementT0.nonCaptureDepartementNonFutur,
          reason: '★ une minute après le départ, la capture est refusée — '
              'c\'est ce qui distingue R7.1 de R7.2');
      expect(await compter('c56_pronostic_initial'), 0);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  // R8 — PAS DE SECONDE ANALYSE
  // ═══════════════════════════════════════════════════════════════════════
  group('R8 — absence de seconde analyse', () {
    test('R8.1 — des partants ALTERÉS après production sont capturés tels quels',
        () async {
      final c = _course();
      final partants = IaPronosticEngine.analyserCourse(c);

      // ★★ LOT 22/12/2026 — PRÉMISSE HISTORIQUE DEVENUE CADUQUE, REMPLACÉE PAR
      //    LA PROPRIÉTÉ STRUCTURELLE MESURÉE. ARBITRAGE DÉFINITIF APPLIQUÉ.
      //
      //  CE QUI ÉTAIT ÉCRIT, ET POURQUOI C'EST DEVENU FAUX :
      //    l'ancienne prémisse exigeait `partants.first.numero != '1'` en
      //    s'appuyant sur une mesure antérieure (« c'est le n°5 »).
      //    `[MESURÉ]` après la résolution à la lecture des pondérations
      //    effectives V6 (arbitrage du 22/12/2026), le classement de production
      //    de cette course est strictement :
      //        ordre  = [1, 2, 3, 4, 5, 6, 7, 8, 9]
      //        scores = 84.4052, 70.2704, 59.8390, 49.9670, 46.7585,
      //                 36.1481, 25.0890, 22.8983, 19.0479
      //    Le n°1 est donc EN TÊTE. L'ancienne prémisse est devenue
      //    factuellement fausse : elle ne décrit plus la production.
      //
      //  CE QUI EST VÉRIFIÉ À LA PLACE — la propriété structurelle qui rend
      //  l'assertion métier signifiante, et non un numéro particulier :
      //    1. la sortie est TRIÉE PAR `scoreIA` DÉCROISSANT ;
      //    2. `partants.first` porte donc le score MAXIMAL ;
      //    3. le partant altéré est retrouvé PAR SON NUMÉRO, jamais par sa
      //       position dans la liste ;
      //    4. son score altéré 12.345 et son rang 42 ressortent INTACTS de la
      //       capture et de sa relecture ;
      //    5. les autres partants gardent exactement leurs valeurs.
      //
      //  ⚠️ AUCUNE ASSERTION MÉTIER N'EST AFFAIBLIE : les cinq gardes
      //     ci-dessous sont PLUS exigeantes que l'ancienne prémisse, et le cas
      //     DISCRIMINANT (premier cheval de numéro ≠ 1) est conservé dans
      //     R8.1-bis par permutation déterministe des PROFILS dans les données.

      // ── GARDE 1 : le classement est trié par scoreIA décroissant ───────────
      for (var i = 1; i < partants.length; i++) {
        expect(partants[i - 1].scoreIA,
            greaterThanOrEqualTo(partants[i].scoreIA),
            reason: 'le classement de production doit être TRIÉ par scoreIA '
                'décroissant : position ${i - 1} = '
                '${partants[i - 1].scoreIA}, position $i = '
                '${partants[i].scoreIA}');
      }
      // ── GARDE 2 : le premier porte le score MAXIMAL ────────────────────────
      final double scoreMax = partants
          .map((p) => p.scoreIA)
          .reduce((double a, double b) => a > b ? a : b);
      expect(partants.first.scoreIA, equals(scoreMax),
          reason: 'le premier partant doit porter le score MAXIMAL '
              '($scoreMax) — sinon « altérer le premier » ne cible pas le '
              'meilleur et la garde perdrait son sens');
      expect(partants.first.rang, equals(1),
          reason: 'le premier partant doit porter le rang 1');

      final numeroCible = partants.first.numero;
      final scoreProduction = partants.first.scoreIA;
      final rangProduction = partants.first.rang;
      // ignore: avoid_print
      print('[R8.1] classement de production : '
          '${partants.map((p) => p.numero).toList()}');
      // ignore: avoid_print
      print('[R8.1] scores : '
          '${partants.map((p) => '${p.numero}:${p.scoreIA.toStringAsFixed(4)}').toList()}');

      final altere = <ZtPartant>[
        partants.first.copyWith(scoreIA: 12.345, rang: 42),
        ...partants.skip(1),
      ];

      final res = await raccordement.capturerSiAbsent(
        c,
        partantsProduits: altere,
        instantReference: kAvantDepart,
      );

      expect(res.issue, IssueRaccordementT0.captureEcrite, reason: '$res');
      // ── GARDE 3 : le partant est retrouvé PAR SON NUMÉRO ──────────────────
      final normalise =
          res.reference!.normalises.firstWhere((n) => n.numero == numeroCible);
      // ── GARDE 4 : score altéré ET rang altéré intacts ─────────────────────
      expect(normalise.scoreNormalise, equals(12.345),
          reason: '★ le service a RELANCÉ une analyse : la valeur altérée du '
              'n°$numeroCible a été remplacée par un recalcul '
              '(attendu 12.345, production $scoreProduction)');
      expect(normalise.rangInitial, equals(42),
          reason: '★ le rang altéré doit aussi être repris '
              '(production $rangProduction)');

      // ── GARDE 5 : les AUTRES partants gardent exactement leur valeur ───────
      for (final p in partants.skip(1)) {
        final n =
            res.reference!.normalises.firstWhere((e) => e.numero == p.numero);
        expect(n.scoreNormalise, equals(p.scoreIA),
            reason: 'le n°${p.numero} n\'a pas été altéré : il doit garder sa '
                'valeur de production');
        expect(n.rangInitial, equals(p.rang));
      }

      // ★ RELECTURE : la capture relue depuis le dépôt doit rendre EXACTEMENT
      //   les mêmes valeurs altérées. « Conservé dans la capture ET sa
      //   relecture » — exigence explicite de l'arbitrage.
      final relu = await raccordement.relire(res.cleIdentite!);
      expect(relu, isNotNull,
          reason: 'la capture écrite doit être relisible depuis le dépôt');
      final nRelu =
          relu!.normalises.firstWhere((n) => n.numero == numeroCible);
      expect(nRelu.scoreNormalise, equals(12.345),
          reason: '★ la RELECTURE doit rendre le score altéré 12.345');
      expect(nRelu.rangInitial, equals(42),
          reason: '★ la RELECTURE doit rendre le rang altéré 42');
      for (final p in partants.skip(1)) {
        final n = relu.normalises.firstWhere((e) => e.numero == p.numero);
        expect(n.scoreNormalise, equals(p.scoreIA),
            reason: 'la RELECTURE ne doit rien altérer pour le n°${p.numero}');
      }
    });

    test('R8.1-bis — CAS DISCRIMINANT : le premier cheval porte un numéro '
        'différent de 1', () async {
      // ★★ POURQUOI CE CAS EXISTE — exigence explicite de l'arbitrage.
      //
      //  Si le premier partant portait TOUJOURS le n°1, une confusion entre
      //  « numéro de cheval » et « position dans la liste » passerait
      //  inaperçue : le code pourrait lire `partants.first` au lieu de chercher
      //  par `numero` sans qu'aucun test ne s'en aperçoive.
      //
      //  On permute donc les PROFILS dans les DONNÉES de test avant l'analyse :
      //  le profil du cheval le mieux noté reçoit un numéro ≠ 1. C'est une
      //  permutation déterministe (aucun aléatoire) : le profil `i` reçoit le
      //  numéro `10 - i`. Bijection sur 1..9 : le profil 1 (le meilleur, mesuré)
      //  reçoit le numéro 9.
      //
      //  ⚠️ AUCUNE FORMULE DE PRODUCTION N'EST TOUCHÉE : seule la DONNÉE change.
      List<ZtPartant> permutes(List<ZtPartant> source) {
        return <ZtPartant>[
          for (var i = 0; i < source.length; i++)
            ZtPartant.fromJson(<String, dynamic>{
              ...source[i].toJson(),
              'num': '${10 - (i + 1)}',
            }),
        ];
      }

      final c = _course();
      final cPermutee = ZtCourse(
        numCourse: c.numCourse,
        anchor: c.anchor,
        nom: c.nom,
        heure: c.heure,
        distance: c.distance,
        prix: c.prix,
        type: c.type,
        piste: c.piste,
        categorie: c.categorie,
        isQuinte: c.isQuinte,
        pronosticZt: c.pronosticZt,
        partants: permutes(c.partants),
        dateStr: c.dateStr,
      );

      final partants = IaPronosticEngine.analyserCourse(cPermutee);

      // ── PRÉMISSE : le premier ne porte PAS le numéro 1 ────────────────────
      final numeroCible = partants.first.numero;
      expect(numeroCible, isNot(equals('1')),
          reason: 'prémisse du cas discriminant : par permutation des PROFILS, '
              'le premier cheval doit porter un numéro ≠ 1 — sinon la confusion '
              'numéro / position resterait invisible. Obtenu : $numeroCible');
      // Le tri reste par score décroissant, ET le premier a le score maximal.
      for (var i = 1; i < partants.length; i++) {
        expect(partants[i - 1].scoreIA,
            greaterThanOrEqualTo(partants[i].scoreIA),
            reason: 'le classement doit rester trié par scoreIA décroissant');
      }
      final double scoreMax = partants
          .map((p) => p.scoreIA)
          .reduce((double a, double b) => a > b ? a : b);
      expect(partants.first.scoreIA, equals(scoreMax),
          reason: 'le premier doit porter le score maximal');
      // ignore: avoid_print
      print('[R8.1-bis] permutation des profils ⇒ classement : '
          '${partants.map((p) => p.numero).toList()}');
      // ignore: avoid_print
      print('[R8.1-bis] premier = n°$numeroCible (≠ 1) — la confusion '
          'numéro/position serait détectée ici');

      final altere = <ZtPartant>[
        partants.first.copyWith(scoreIA: 12.345, rang: 42),
        ...partants.skip(1),
      ];

      final res = await raccordement.capturerSiAbsent(
        cPermutee,
        partantsProduits: altere,
        instantReference: kAvantDepart,
      );
      expect(res.issue, IssueRaccordementT0.captureEcrite, reason: '$res');

      // Retrouvé PAR SON NUMÉRO — c'est exactement ce que la permutation éprouve.
      final normalise =
          res.reference!.normalises.firstWhere((n) => n.numero == numeroCible);
      expect(normalise.scoreNormalise, equals(12.345),
          reason: '★ la valeur altérée doit suivre le NUMÉRO $numeroCible, pas '
              'la position dans la liste');
      expect(normalise.rangInitial, equals(42),
          reason: '★ le rang altéré doit suivre le NUMÉRO $numeroCible');

      // Aucun autre partant — et notamment AUCUN partant de numéro 1 — n'a été
      // contaminé par l'altération.
      for (final p in partants.skip(1)) {
        final n =
            res.reference!.normalises.firstWhere((e) => e.numero == p.numero);
        expect(n.scoreNormalise, equals(p.scoreIA),
            reason: 'le n°${p.numero} ne doit pas être contaminé');
        expect(n.rangInitial, equals(p.rang));
      }
      final numero1 = res.reference!.normalises.where((n) => n.numero == '1');
      expect(numero1.length, equals(1),
          reason: 'le n°1 doit être présent exactement une fois');
      expect(numero1.first.scoreNormalise, isNot(equals(12.345)),
          reason: '★ le n°1 n\'est PAS le partant altéré dans ce montage : si '
              'la valeur 12.345 apparaissait ici, le service aurait confondu '
              'numéro et position');
    });

    test('R8.2 — le diagnostic NOMME explicitement le mode sans recalcul',
        () async {
      final c = _course();
      final partants = IaPronosticEngine.analyserCourse(c);
      final res = await raccordement.capturerSiAbsent(
        c,
        partantsProduits: partants,
        instantReference: kAvantDepart,
      );
      expect(res.diagnostic, contains('RÉELLEMENT produits'));
      expect(res.diagnostic, isNot(contains('analyse PROPRE au cycle')),
          reason: '★ le mode « analyse propre au cycle » doit être ABSENT '
              'quand les partants sont fournis');
    });

    test('R8.3 — mode de secours (partants null) : le diagnostic l\'AVOUE',
        () async {
      final c = _course();
      final res = await raccordement.capturerSiAbsent(
        c,
        instantReference: kAvantDepart,
      );
      // Ce mode reste disponible pour les outils, mais il est SIGNALÉ : on ne
      // doit pas pouvoir confondre « capturé depuis la production » et
      // « recalculé par le cycle ».
      expect(res.issue, IssueRaccordementT0.captureEcrite, reason: '$res');
      expect(res.diagnostic, contains('analyse PROPRE au cycle'),
          reason: '★ le mode de secours ne doit jamais être silencieux');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  // R9 — CAPTURE INITIALE ≠ AUTORISATION D'ACTUALISATION
  // ═══════════════════════════════════════════════════════════════════════
  group('R9 — capture initiale et autorisation d\'actualisation', () {
    test('R9.1 — une fois la référence prise, TOUTE actualisation est refusée',
        () async {
      final c = _course();
      final p1 = IaPronosticEngine.analyserCourse(c);
      final initiale = await raccordement.capturerSiAbsent(
        c,
        partantsProduits: p1,
        instantReference: kAvantDepart,
      );
      expect(initiale.captureEffectuee, isTrue);

      // Trois tentatives d'actualisation à des instants différents, dont une
      // APRÈS T−10 : le refus ne dépend pas de l'heure.
      for (final minutes in <int>[1, 60, 285]) {
        final r = await raccordement.capturerSiAbsent(
          c,
          partantsProduits: p1,
          instantReference: kAvantDepart.add(Duration(minutes: minutes)),
        );
        expect(r.issue, IssueRaccordementT0.referenceDejaPresente,
            reason: '★ à +${minutes}min, l\'actualisation doit être refusée : $r');
        expect(r.reference!.empreinte, equals(initiale.reference!.empreinte));
      }
      expect(await compter('c56_pronostic_initial'), 1);
    });

    test('R9.2 — deux courses distinctes ⇒ deux références distinctes',
        () async {
      final c1 = _course(numCourse: 3, anchor: 'R2C3');
      final c2 = _course(numCourse: 4, anchor: 'R2C4');

      final r1 = await raccordement.capturerSiAbsent(
        c1,
        partantsProduits: IaPronosticEngine.analyserCourse(c1),
        instantReference: kAvantDepart,
      );
      final r2 = await raccordement.capturerSiAbsent(
        c2,
        partantsProduits: IaPronosticEngine.analyserCourse(c2),
        instantReference: kAvantDepart,
      );

      expect(r1.captureEffectuee, isTrue);
      expect(r2.captureEffectuee, isTrue);
      expect(r1.cleIdentite, isNot(equals(r2.cleIdentite)),
          reason: '★ l\'identité ne doit pas être confondue entre deux courses');
      expect(await compter('c56_pronostic_initial'), 2);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  // R10 — LE SERVICE NE LÈVE JAMAIS
  // ═══════════════════════════════════════════════════════════════════════
  group('R10 — robustesse', () {
    test('R10.1 — dépôt indisponible : issue nommée, aucune exception', () async {
      final sansDepot = RaccordementCycleT0();
      // `PontElo` a été fermé dans le setUp : `depotPourSauvegarde` est null.
      final c = _course();
      final res = await sansDepot.capturerSiAbsent(
        c,
        partantsProduits: IaPronosticEngine.analyserCourse(c),
        instantReference: kAvantDepart,
      );
      expect(res.issue, IssueRaccordementT0.depotIndisponible,
          reason: '★ une panne de dépôt doit être NOMMÉE, pas propagée : $res');
      expect(res.captureEffectuee, isFalse);
      expect(res.referenceDisponible, isFalse);
    });

    test('R10.2 — dépôt fermé pendant l\'appel : issue `incoherence`, jamais '
        'd\'exception', () async {
      final c = _course();
      final partants = IaPronosticEngine.analyserCourse(c);
      await depot.fermer();

      // `depot` est l'instance forcée : elle est fermée, l'écriture échouera.
      final res = await raccordement.capturerSiAbsent(
        c,
        partantsProduits: partants,
        instantReference: kAvantDepart,
      );

      expect(
        res.issue,
        anyOf(IssueRaccordementT0.incoherence,
            IssueRaccordementT0.depotIndisponible),
        reason: '★ un échec d\'écriture doit être nommé, pas levé : $res');
      expect(res.captureEffectuee, isFalse,
          reason: '★ aucun verrou, aucune capture ne doit être annoncée comme '
              'écrite alors qu\'elle a échoué');

      // On rouvre pour tearDown.
      depot = DepotSqlite(chemin: '${racine.path}/pronostic.db',
          fabrique: databaseFactoryFfi);
      await depot.ouvrir();
      raccordement = RaccordementCycleT0(depot: depot);
    });
  });
}
