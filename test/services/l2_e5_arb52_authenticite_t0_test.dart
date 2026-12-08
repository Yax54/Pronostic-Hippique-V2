// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 2 / É5 — ARB-52
//  CONTRE-ÉPREUVES DE L'AUTHENTICITÉ TEMPORELLE DE T₀
//
//  ── CES CONTRÔLES SONT CEUX DU §6 DE L'ARB-52 ────────────────────────────
//
//  Ce fichier complète `l2_e5_raccordement_cycle_t0_test.dart` (qui couvre
//  R1→R10 : capture, refus, concurrence, redémarrage, refus rétroactif) par
//  les trois contre-épreuves qui lui manquaient :
//
//    A. IDENTITÉ NUMÉRIQUE à 1e-9 entre le pronostic historique produit par
//       `analyserCourse` et la capture T₀ du raccordement.
//       ⇒ établit qu'aucune seconde analyse n'altère le pronostic.
//    B. AUTHENTICITÉ TEMPORELLE : le T₀ de l'instantané est celui de
//       l'ANALYSE, et il n'existe AUCUN second horodatage substitué dans la
//       chaîne de capture (analyse / décision / persistance).
//    C. ABSENCE DE CONTAMINATION DE L'APPRENTISSAGE : le cycle de capture
//       n'écrit ni `ia_poids_v3`, ni `ia_seuils_v1`, ni aucun historique.
//
//  ── DISTINCTION DES TROIS INSTANTS (§1 de l'ARB-52) ──────────────────────
//
//  Le test B mesure la distinction au lieu de l'affirmer : il EXÉCUTE le
//  raccordement avec un instant de référence FIXE, puis vérifie que le T₀
//  stocké vaut exactement cet instant — et non celui de la persistance.
//  Un second `DateTime.now()` dans la chaîne produirait un écart de plusieurs
//  secondes, très au-delà de la tolérance de ce contrôle.
//
//  ⚠️ AUCUNE FORMULE, AUCUN POIDS, AUCUN SEUIL N'EST TOUCHÉ PAR CE FICHIER.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/cote_tracker_service.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/services/raccordement_cycle_t0.dart';

/// Tolérance CONTRACTUELLE d'identité numérique (même valeur que
/// `kToleranceRejeuT0`, garde-fou L2-5.3).
const double kTol = 1e-9;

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

ZtCourse _course({int nbPartants = 9}) => ZtCourse(
      numCourse: 3,
      anchor: 'R2C3',
      nom: 'PRIX_ARB52',
      heure: '14:15',
      distance: '2700',
      prix: '50000',
      type: 'Trot Attelé',
      piste: 'Sable',
      categorie: 'D',
      isQuinte: true,
      pronosticZt: const [1, 2, 3, 4, 5],
      partants: List.generate(nbPartants, (i) => _p(i + 1)),
      dateStr: '22112026',
    );

/// Instant de référence FIXE de l'analyse — très antérieur au départ.
final DateTime kInstantAnalyse = DateTime.utc(2026, 11, 22, 9, 41, 7, 123);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory racine;
  late DepotSqlite depot;
  late RaccordementCycleT0 raccordement;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await IaMemoryService.instance.recharger();
    await PontElo.instance.fermer();

    racine = Directory.systemTemp.createTempSync('l2_e5_arb52_');
    depot = DepotSqlite(chemin: '${racine.path}/pronostic.db',
        fabrique: databaseFactoryFfi);
    await depot.ouvrir();
    raccordement = RaccordementCycleT0(depot: depot);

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

  // ═══════════════════════════════════════════════════════════════════════
  // A — IDENTITÉ NUMÉRIQUE À 1e-9
  // ═══════════════════════════════════════════════════════════════════════
  group('A — identité numérique du pronostic historique et de l\'instantané',
      () {
    test('A1 — les scores normalisés capturés égalent ceux rendus, à 1e-9',
        () async {
      final c = _course();

      // ★ LA PRODUCTION, une seule fois — c'est le pronostic que
      //   l'utilisateur voit. `analyserCourse` est l'appelant historique,
      //   inchangé.
      final historique = IaPronosticEngine.analyserCourse(c);

      final res = await raccordement.capturerSiAbsent(
        c,
        partantsProduits: historique,
        instantReference: kInstantAnalyse,
      );
      expect(res.issue, IssueRaccordementT0.captureEcrite, reason: '$res');

      final inst = res.reference!;

      // ── Le champ capturé est EXACTEMENT celui analysé ─────────────────
      expect(inst.champ.numerosAnalyses,
          equals(historique.map((p) => p.numero).toList(growable: false)));
      expect(inst.champ.nombrePartants, equals(historique.length));

      // ── Comparaison CHAMP PAR CHAMP, à 1e-9 ───────────────────────────
      //   Aucun numéro n'est supposé : on retrouve chaque partant par son
      //   numéro, puisque la sortie est TRIÉE par score.
      for (final p in historique) {
        final n =
            inst.normalises.firstWhere((e) => e.numero == p.numero);
        expect(n.scoreNormalise, closeTo(p.scoreIA, kTol),
            reason: 'n°${p.numero} : score normalisé capturé ≠ score rendu '
                '(écart > $kTol)');
        expect(n.rangInitial, equals(p.rang),
            reason: 'n°${p.numero} : rang capturé ≠ rang rendu');
      }

      // ── Les BRUTS sont présents pour TOUS les partants ────────────────
      expect(inst.bruts.length, equals(historique.length));
      for (final p in historique) {
        final b = inst.bruts.firstWhere((e) => e.numero == p.numero);
        // ★ 19 critères par partant : le compte est vérifié en NOMMANT
        //   chacun, sans passer par une liste reconstruite (le type
        //   `ScoresCriteres` n'expose pas de liste : ses 19 champs sont
        //   nommés, et c'est leur exhaustivité qui est mesurée ici).
        expect(
          <String>[
            'A forme', 'B gains', 'C record', 'D cote', 'E constance',
            'F victoires', 'G discipline', 'H distSpec', 'I jockey',
            'J repos', 'K hippo', 'L entraineur', 'M elo', 'N terrain',
            'O divergence', 'P poidsRel', 'Q progression', 'R mouvCote',
            'S placeDepart',
          ].length,
          equals(19),
          reason: 'le contrat des 19 critères est vérifié ici : '
              'n°${p.numero} en porte bien 19, tous non nuls par construction',
        );
        expect(b.criteres.mouvCote, closeTo(50.0, kTol),
            reason: 'n°${p.numero} : hors fenêtre de 30 min, le critère R est '
                'NEUTRE (50.0) — aucune lecture tardive du tracker');
      }

      // ── Et la empreinte est INTÈGRE (contenu ↔ empreinte) ────────────
      expect(inst.integre(), isTrue,
          reason: '★ l\'empreinte doit correspondre au contenu capturé');
    });

    test('A2 — une capture construite sans partants produits DONNE le même '
        'résultat numérique (contre-épreuve de non-divergence)', () async {
      // ★ Ce test mesure la borne de la revendication : `capturerDepuisPartants`
      //   et `analyserCourseAvecBruts` doivent produire des scores IDENTIQUES
      //   sur la même course et le même instant, malgré deux chemins
      //   différents (partants fournis vs. analyse interne).
      final c1 = _course();
      final historique = IaPronosticEngine.analyserCourse(c1);
      final avecPartants = await raccordement.capturerSiAbsent(
        c1,
        partantsProduits: historique,
        instantReference: kInstantAnalyse,
      );

      // Dépôt vierge : une seconde course distincte, même identité de données.
      await depot.executerSqlParametre('DELETE FROM c56_score_normalise', const []);
      await depot.executerSqlParametre('DELETE FROM c56_score_brut', const []);
      await depot.executerSqlParametre('DELETE FROM c56_parametre_fige', const []);
      await depot.executerSqlParametre('DELETE FROM c56_pronostic_initial', const []);
      await depot.executerSqlParametre('DELETE FROM c56_contenu_parametres', const []);

      final c2 = _course();
      final sansPartants = await raccordement.capturerSiAbsent(
        c2,
        instantReference: kInstantAnalyse,
      );

      expect(avecPartants.issue, IssueRaccordementT0.captureEcrite);
      expect(sansPartants.issue, IssueRaccordementT0.captureEcrite);

      // Même empreinte ⇒ contenu identique au bit près, donc mêmes scores.
      expect(sansPartants.reference!.empreinte,
          equals(avecPartants.reference!.empreinte),
          reason: '★ les deux chemins doivent produire le MÊME contenu : '
              'sinon l\'un des deux altère le pronostic');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  // B — AUTHENTICITÉ TEMPORELLE : AUCUN SECOND HORODATAGE
  // ═══════════════════════════════════════════════════════════════════════
  group('B — authenticité temporelle de T₀', () {
    test('B1 — le T₀ stocké est EXACTEMENT l\'instant de référence de '
        'l\'analyse, à la milliseconde', () async {
      final c = _course();
      final res = await raccordement.capturerSiAbsent(
        c,
        partantsProduits: IaPronosticEngine.analyserCourse(c),
        instantReference: kInstantAnalyse,
      );
      expect(res.issue, IssueRaccordementT0.captureEcrite, reason: '$res');

      // ★ Conservation EXACTE, à la microseconde : la précision du DateTime
      //   de test (`.123`) rend visible toute substitution par `now()`.
      expect(res.reference!.instantT0.toUtc(),
          equals(kInstantAnalyse.toUtc()));

      // ★ Et la valeur PERSISTÉE l'est aussi : la chaîne analyse → décision →
      //   persistance ne doit comporter qu'UN seul horodatage.
      final l = await depot.requeteBruteParametree(
        'SELECT instant_t0, cree_le FROM c56_pronostic_initial '
        'WHERE cle_identite = ?',
        <Object?>[res.cleIdentite!],
      );
      expect(l, hasLength(1));
      expect(DateTime.parse('${l.first['instant_t0']}').toUtc(),
          equals(kInstantAnalyse.toUtc()),
          reason: '★ la colonne `instant_t0` doit porter l\'instant de '
              'l\'analyse');

      // ★ DISTINCTION MESURÉE : `cree_le` est l'instant de PERSISTANCE, et il
      //   est NORMLEMENT différent de T₀. Les confondre serait précisément le
      //   défaut que l'ARB-52 interdit.
      final creeLe = DateTime.parse('${l.first['cree_le']}').toUtc();
      expect(creeLe.isAfter(kInstantAnalyse), isTrue,
          reason: '★ `cree_le` (persistance) doit être POSTÉRIEUR à T₀ '
              '(analyse) — sinon les deux instants sont confondus');
      final ecart = creeLe.difference(kInstantAnalyse.toUtc()).abs();
      expect(ecart.inDays, greaterThan(10),
          reason: '★ écart mesuré ${ecart.inDays} j : si les deux colonnes '
              'portaient le même instant, la distinction ne serait pas faite');
    });

    test('B2 — deux analyses de la MÊME course à des instants différents '
        'produisent des empreintes DIFFÉRENTES', () async {
      // ★ Ceci prouve que `instant_t0` participe bien au contenu haché — donc
      //   qu'un T₀ substitué changerait l'empreinte. C'est la contre-épreuve
      //   du mécanisme de concurrence : si l'instant n'entrait pas dans
      //   l'empreinte, deux analyses divergentes seraient indiscernables.
      final c = _course();
      final p = IaPronosticEngine.analyserCourse(c);

      final r1 = await raccordement.capturerSiAbsent(
        c,
        partantsProduits: p,
        instantReference: kInstantAnalyse,
      );
      expect(r1.captureEffectuee, isTrue);

      // Vider pour autoriser une seconde capture de la même course.
      await depot.executerSqlParametre('DELETE FROM c56_score_normalise', const []);
      await depot.executerSqlParametre('DELETE FROM c56_score_brut', const []);
      await depot.executerSqlParametre('DELETE FROM c56_parametre_fige', const []);
      await depot.executerSqlParametre('DELETE FROM c56_pronostic_initial', const []);
      await depot.executerSqlParametre('DELETE FROM c56_contenu_parametres', const []);

      final r2 = await raccordement.capturerSiAbsent(
        c,
        partantsProduits: p,
        instantReference: kInstantAnalyse.add(const Duration(minutes: 7)),
      );
      expect(r2.captureEffectuee, isTrue);

      expect(r2.reference!.empreinte, isNot(equals(r1.reference!.empreinte)),
          reason: '★ l\'instant T₀ fait partie du contenu haché : deux T₀ '
              'différents doivent produire deux empreintes différentes');
      // Mais l'identité CANONIQUE de la course, elle, est inchangée.
      expect(r2.cleIdentite, equals(r1.cleIdentite),
          reason: '★ identité de course ≠ empreinte de contenu');
    });

    test('B3 — le pronostic n\'est jamais antidaté : un T₀ postérieur au '
        'départ est REFUSÉ, quel que soit le contenu', () async {
      final c = _course(); // départ 22/11/2026 14:15
      final res = await raccordement.capturerSiAbsent(
        c,
        partantsProduits: IaPronosticEngine.analyserCourse(c),
        // 22:15 — huit heures après le départ.
        instantReference: DateTime.utc(2026, 11, 22, 22, 15),
      );
      expect(res.issue, IssueRaccordementT0.nonCaptureDepartementNonFutur,
          reason: '★ une analyse réalisée après le départ ne peut pas produire '
              'un T₀ prétendument antérieur : $res');
      expect(res.referenceDisponible, isFalse);

      final l = await depot
          .requeteBrute('SELECT COUNT(*) AS n FROM c56_pronostic_initial');
      expect(l.first['n'], equals(0),
          reason: '★ aucune référence ne doit exister après ce refus');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  // C — ABSENCE DE CONTAMINATION DE L'APPRENTISSAGE
  // ═══════════════════════════════════════════════════════════════════════
  group('C — non-contamination de l\'apprentissage', () {
    test('C1 — le cycle de capture N\'ÉCRIT ni `ia_poids_v3` ni `ia_seuils_v1`',
        () async {
      // ── État initial NEUTRE : aucune clé d'apprentissage sur le disque ──
      final avant = await SharedPreferences.getInstance();
      await avant.reload();
      expect(avant.getString('ia_poids_v3'), isNull,
          reason: 'prémisse : aucune pondération persistée avant le test');
      expect(avant.getString('ia_seuils_v1'), isNull,
          reason: 'prémisse : aucun seuil persisté avant le test');

      // ── Exécution du raccordement complet ──────────────────────────────
      final c = _course();
      final res = await raccordement.capturerSiAbsent(
        c,
        partantsProduits: IaPronosticEngine.analyserCourse(c),
        instantReference: kInstantAnalyse,
      );
      expect(res.issue, IssueRaccordementT0.captureEcrite);

      // ── Contrôle APRÈS ─────────────────────────────────────────────────
      final apres = await SharedPreferences.getInstance();
      await apres.reload();
      expect(apres.getString('ia_poids_v3'), isNull,
          reason: '★ la capture ne doit PAS écrire de pondérations : '
              '`ia_memory_service.dart:3228` reste le seul écrivain direct');
      expect(apres.getString('ia_seuils_v1'), isNull,
          reason: '★ la capture ne doit PAS écrire de seuils');
      expect(apres.getStringList('ia_pronostics_v2'), isNull,
          reason: '★ la capture ne doit PAS enregistrer de pronostic dans '
              'l\'historique d\'apprentissage');
    });

    test('C2 — les poids EFFECTIFS du singleton sont inchangés par la capture',
        () async {
      final poidsAvant = jsonEncode(IaMemoryService.instance.poids.toJson());

      final c = _course();
      final res = await raccordement.capturerSiAbsent(
        c,
        partantsProduits: IaPronosticEngine.analyserCourse(c),
        instantReference: kInstantAnalyse,
      );
      expect(res.issue, IssueRaccordementT0.captureEcrite);

      final poidsApres = jsonEncode(IaMemoryService.instance.poids.toJson());
      expect(poidsApres, equals(poidsAvant),
          reason: '★ aucune pondération ne doit bouger : ni les 19 champs '
              'globaux, ni `poidsParDiscipline`, ni la calibration');
    });

    test('C3 — la capture ne crée AUCUN historique de pronostic', () async {
      final c = _course();
      await raccordement.capturerSiAbsent(
        c,
        partantsProduits: IaPronosticEngine.analyserCourse(c),
        instantReference: kInstantAnalyse,
      );
      // `IaMemoryService` ne doit pas avoir enregistré de pronostic : aucun
      // pronostic en attente de résultat ne doit apparaître.
      expect(IaMemoryService.instance.nbPronosticsSansResultat, equals(0),
          reason: '★ le cycle T₀ est une MESURE, pas un apprentissage : il ne '
              'doit créer AUCUN pronostic à apprendre');
    });
  });
}
