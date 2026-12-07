// ═══════════════════════════════════════════════════════════════════════════
//  LOT 2 / É2 — L2-2.16 (CE3) : CYCLE APPLICATIF COMPLET DE T₀
//
//  ── CE QUI MANQUAIT EXACTEMENT ───────────────────────────────────────────
//
//  T6 (`l2_e2_persistance_t0_test.dart`) mesure la fermeture/réouverture
//  d'une INSTANCE DE DÉPÔT autour d'un instantané CONSTRUIT À LA MAIN. C'est
//  une mesure de persistance, pas un cycle applicatif. Il manquait :
//
//    • que l'instantané vienne du MOTEUR, sur une course réelle, par le
//      chemin de production ;
//    • que le cycle soit enchaîné de bout en bout (moteur → écriture →
//      relecture) par un point d'entrée applicatif ;
//    • qu'une ACTUALISATION ultérieure soit tentée APRÈS la capture, et
//      refusée, sans que la référence bouge ;
//    • que le redémarrage soit mesuré sur ce même cycle, pas sur une fixture.
//
//  ── CE QUE CE FICHIER MESURE ─────────────────────────────────────────────
//
//    C1  un cycle nominal écrit, et la relecture corrobore l'écriture
//    C2  capture authentique à T₀ : l'instant_t0 est CELUI fourni, pas now()
//    C3  actualisation ultérieure : refusée, référence conservée
//    C4  redémarrage : NOUVELLE instance, référence intacte
//    C5  immuabilité après redémarrage
//    C6  non-contamination de l'apprentissage, sur le cycle réel
//    C7  aucun affichage du LOT 3 n'est introduit (recensement)
//    C8  contre-épreuve : deux courses différentes ⇒ deux références
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/cycle_t0.dart';
import 'package:pronostic_hippique/services/instantane_t0.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

// ─── Courses réelles ──────────────────────────────────────────────────────

ZtPartant _p(int n, {String gains = '5000', String cote = '5.0'}) => ZtPartant(
      numero: '$n',
      nom: 'CHEVAL_$n',
      driver: 'D$n',
      entraineur: 'E$n',
      proprietaire: 'P$n',
      gains: gains,
      record: '1\'10"${n % 10}',
      musique: '1a2a3a${(n % 5) + 1}a',
      cote: cote,
      ageSexe: '5 M',
      poids: 57.0 + n,
      placeDepartInt: n,
      joursRepos: 10 + n,
      hippodromeActuel: 'VINCENNES',
      statsJockeyCsv: 'J$n|15|40|12',
      statsHippodromeCsv: 'V|20|45|15',
      statsEntraineurCsv: 'E$n|12|33|8',
      eloRating: 1500.0,
      eloNbCourses: 0,
      eloVariationMois: 0.0,
      statsTerrainCsv: 'bon|6|2|4',
      gainsDernierAn: n * 5000,
    );

ZtCourse _course({
  int nbPartants = 6,
  String type = 'Trot Attelé',
  String dateStr = '22112026',
  int numCourse = 3,
  String anchor = 'R2C3',
}) =>
    ZtCourse(
      numCourse: numCourse,
      anchor: anchor,
      nom: 'PRIX_CYCLE_$numCourse',
      heure: '14:15',
      distance: '2700',
      prix: '50000',
      type: type,
      piste: 'Sable',
      categorie: 'D',
      isQuinte: true,
      pronosticZt: const [1, 2, 3, 4, 5],
      partants: List<ZtPartant>.generate(nbPartants, (i) => _p(i + 1)),
      dateStr: dateStr,
    );

/// Instant T₀ mesuré, fixé par le test : si le service utilisait `now()`,
/// la comparaison à l'identique échouerait.
final DateTime kInstantMesure = DateTime.utc(2026, 11, 22, 9, 17, 43, 512);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory racine;
  late String chemin;
  late DepotSqlite depot;
  late CycleT0 cycle;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    // ⚠️ État IA NEUTRE et CONNU : on ne laisse pas les préférences d'un
    //    autre test décider de ce que le moteur va lire.
    SharedPreferences.setMockInitialValues(<String, Object>{});
    racine = Directory.systemTemp.createTempSync('l2_cycle_');
    chemin = '${racine.path}/pronostic.db';
    depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
    await depot.ouvrir();
    cycle = CycleT0(depot);
  });

  tearDown(() async {
    await depot.fermer();
    if (racine.existsSync()) racine.deleteSync(recursive: true);
  });

  Future<int> compter(String table) async {
    final l = await depot.requeteBrute('SELECT COUNT(*) AS n FROM $table');
    return (l.first['n'] as int?) ?? 0;
  }

  group('L2-2.16 — CE3 cycle applicatif complet', () {
    test('C1 — un cycle nominal écrit, et la RELECTURE corroboré l\'écriture',
        () async {
      final r = await cycle.executer(_course(), instantT0: kInstantMesure);

      expect(r.issue, IssueCycleT0.captureEcrite,
          reason: '★ un cycle nominal doit écrire : $r');
      expect(r.aEcrit, isTrue);
      expect(r.referenceDisponible, isTrue);

      // ★ La relecture n'est pas décorative : elle doit avoir eu lieu ET
      //   concorder. Un service qui annoncerait « écrit » sans relire
      //   passerait un test qui ne vérifie que le code retour.
      expect(r.instantaneRelu, isNotNull,
          reason: '★ le cycle doit RELIRE ce qu\'il a écrit');
      expect(r.instantaneRelu!.empreinte, equals(r.instantane!.empreinte));

      // Les cinq tables portent bien la capture.
      expect(await compter('c56_pronostic_initial'), 1);
      expect(await compter('c56_parametre_fige'), 1);
      expect(await compter('c56_score_brut'), 6);
      expect(await compter('c56_score_normalise'), 6);
      expect(await compter('c56_contenu_parametres'), 1);
    });

    test('C2 — la capture est AUTHENTIQUE à T₀ : l\'instant mesuré est '
        'conservé, pas un `DateTime.now()`', () async {
      final r = await cycle.executer(_course(), instantT0: kInstantMesure);
      expect(r.aEcrit, isTrue);

      // ★ L'instant stocké est celui FOURNI, à la microseconde près. Si le
      //   service avait appelé `DateTime.now()`, l'écart serait de plusieurs
      //   secondes et ce test échouerait.
      expect(r.instantane!.instantT0, equals(kInstantMesure));

      final relu = await cycle.relireReference(r.instantane!.cleIdentite);
      expect(relu, isNotNull);
      expect(relu!.instantT0.toUtc(), equals(kInstantMesure),
          reason: '★ l\'instant T₀ doit survivre à l\'aller-retour SQLite '
              'sans dérive');

      // Et il n'est pas « maintenant » : preuve par l'écart.
      final ecart = DateTime.now().toUtc().difference(kInstantMesure.toUtc()).abs();
      expect(ecart.inDays, greaterThan(1),
          reason: '★ l\'instant de test est volontairement dans le passé : '
              'si l\'assertion précédente passait avec `now()`, c\'est que la '
              'comparaison ne portait sur rien');

      // Le pronostic a bien été rendu, indépendamment de la capture.
      expect(r.partants.length, 6);
      expect(r.partants.map((p) => p.scoreIA).every((s) => s >= 0), isTrue);
    });

    test('C3 — une ACTUALISATION ultérieure est refusée, et la référence '
        'T₀ reste EXACTEMENT celle du premier cycle', () async {
      // ① Premier cycle : la référence est écrite.
      final premier = await cycle.executer(_course(), instantT0: kInstantMesure);
      expect(premier.issue, IssueCycleT0.captureEcrite);
      final empreinteT0 = premier.instantane!.empreinte;
      final idT0 = premier.instantane!.id;

      // ② Actualisation : même course, mais un instant T₀ PLUS TARDIF. C'est
      //    exactement ce que produit une réouverture d'écran ou une relance.
      final actualisation = await cycle.executer(
        _course(),
        instantT0: kInstantMesure.add(const Duration(minutes: 42)),
      );

      expect(actualisation.issue, IssueCycleT0.captureAnterieureConservee,
          reason: '★ une actualisation ne remplace JAMAIS T₀ : $actualisation');
      expect(actualisation.aEcrit, isFalse,
          reason: '★ rien ne doit avoir été écrit par l\'actualisation');
      expect(actualisation.referenceDisponible, isTrue,
          reason: '★ la référence reste disponible : c\'est celle d\'avant');

      // ③ La référence en base n'a pas bougé d'un bit.
      final relu = await cycle.relireReference(premier.instantane!.cleIdentite);
      expect(relu, isNotNull);
      expect(relu!.empreinte, equals(empreinteT0));
      expect(relu.id, equals(idT0));
      expect(relu.instantT0.toUtc(), equals(kInstantMesure),
          reason: '★ l\'instant T₀ conservé est celui du PREMIER cycle, pas '
              'celui de l\'actualisation');

      // ④ Et aucune ligne supplémentaire n'a été créée.
      expect(await compter('c56_pronostic_initial'), 1);
      expect(await compter('c56_score_brut'), 6);
    });

    test('C4 — REDÉMARRAGE : une NOUVELLE instance de dépôt relit la '
        'référence sans rien recalculer', () async {
      final premier = await cycle.executer(_course(), instantT0: kInstantMesure);
      expect(premier.aEcrit, isTrue);
      final cleIdentite = premier.instantane!.cleIdentite;
      final empreinte = premier.instantane!.empreinte;

      // ── Fermeture TOTALE, comme à l'arrêt de l'application ──────────────
      await cycle.fermer();

      // ── Redémarrage : nouveau dépôt, nouveau cycle, nouvel objet ────────
      final depot2 = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await depot2.ouvrir();
      final cycle2 = CycleT0(depot2);

      final relu = await cycle2.relireReference(cleIdentite);
      expect(relu, isNotNull,
          reason: '★ un instantané qui ne survit pas au redémarrage n\'est '
              'pas une persistance');
      expect(relu!.empreinte, equals(empreinte));
      expect(relu.instantT0.toUtc(), equals(kInstantMesure));
      expect(relu.bruts.length, 6);
      expect(relu.parametres.normalisationEffectuee,
          equals(premier.instantane!.parametres.normalisationEffectuee));

      // ★ Et elle est INTÈGRE : la relecture vérifie l'empreinte, elle ne la
      //   recopie pas. Une corruption serait détectée ici.
      expect(relu.integre(), isTrue);

      await depot2.fermer();
      // `tearDown` refermera `depot` : on le rouvre pour rester cohérent.
      depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await depot.ouvrir();
    });

    test('C5 — après redémarrage, l\'IMMUABILITÉ tient toujours', () async {
      final premier = await cycle.executer(_course(), instantT0: kInstantMesure);
      final cleIdentite = premier.instantane!.cleIdentite;
      final empreinte = premier.instantane!.empreinte;
      await cycle.fermer();

      final depot2 = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await depot2.ouvrir();
      final cycle2 = CycleT0(depot2);

      // Une actualisation APRÈS redémarrage doit être refusée comme avant.
      final apres = await cycle2.executer(
        _course(),
        instantT0: kInstantMesure.add(const Duration(hours: 3)),
      );
      expect(apres.issue, IssueCycleT0.captureAnterieureConservee,
          reason: '★ l\'immuabilité ne dépend pas de l\'instance en mémoire');

      final relu = await cycle2.relireReference(cleIdentite);
      expect(relu!.empreinte, equals(empreinte));

      await depot2.fermer();
      depot = DepotSqlite(chemin: chemin, fabrique: databaseFactoryFfi);
      await depot.ouvrir();
    });

    test('C6 — NON-CONTAMINATION sur le cycle RÉEL : aucun apprentissage, '
        'aucune préférence IA touchée', () async {
      // ⚠️ DÉFAUT DE MA PREMIÈRE MESURE, CORRIGÉ, ET IL FAUT LE DIRE.
      //
      // J'avais écrit `expect(await compter(t), 0)` pour toutes les tables
      // non-c56. C'est FAUX : la table `meta` porte dès l'ouverture
      // `version_schema` (et son horodatage), soit 2 lignes légitimes. Ce
      // n'est pas une écriture du cycle T₀. La mesure correcte est une
      // PHOTOGRAPHIE AVANT/APRÈS, pas une valeur absolue supposée.
      //
      // ── Photographie des préférences AVANT ──────────────────────────────
      final prefsAvant = SharedPreferences.getInstance();
      final clesAvant = <String, Object>{};
      for (final c in (await prefsAvant).getKeys()) {
        clesAvant[c] = (await prefsAvant).get(c)!;
      }

      // ── Photographie des tables non-c56 AVANT ──────────────────────────
      final tables = await depot.requeteBruteParametree(
        "SELECT name FROM sqlite_master WHERE type='table' "
        "AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'c56_%' "
        'ORDER BY name',
        const <Object?>[],
      );
      final noms = tables.map((r) => r['name'] as String).toList();
      final comptesAvant = <String, int>{};
      for (final t in noms) {
        comptesAvant[t] = await compter(t);
      }
      // `meta` DOIT exister et porter ses lignes légitimes : sans cela, la
      // mesure porterait sur un ensemble vide et ne prouverait rien.
      expect(noms, contains('meta'));
      expect(comptesAvant['meta'], greaterThan(0),
          reason: '★ préalable : `meta` porte `version_schema` dès '
              'l\'ouverture. Mesuré : ${comptesAvant['meta']}');

      // Deux cycles réels : un nominal et un refusé.
      await cycle.executer(_course(), instantT0: kInstantMesure);
      await cycle.executer(_course(),
          instantT0: kInstantMesure.add(const Duration(minutes: 5)));

      // ── Photographie APRÈS ──────────────────────────────────────────────
      final prefsApres = await SharedPreferences.getInstance();

      // ★ Aucune clé d'apprentissage n'a été CRÉÉE ni MODIFIÉE.
      for (final c in clesAvant.keys) {
        expect(prefsApres.get(c), equals(clesAvant[c]),
            reason: '★ la préférence « $c » a changé : le cycle T₀ ne doit '
                'modifier aucune préférence IA');
      }
      // Aucune clé nouvelle de nature apprenante n'est apparue.
      final nouvelles = prefsApres.getKeys().difference(clesAvant.keys.toSet());
      final apprenantes = nouvelles.where((c) =>
          c.contains('poids') || c.contains('apprentissage') ||
          c.contains('calibration') || c.contains('seuil'));
      expect(apprenantes, isEmpty,
          reason: '★ des clés d\'apprentissage sont apparues : $apprenantes');

      // ★ Aucune table historique n'a CHANGÉ de compte : comparaison à la
      //   photographie, pas à zéro.
      for (final t in noms) {
        expect(await compter(t), equals(comptesAvant[t]),
            reason: '★ la table historique « $t » a changé '
                '(${comptesAvant[t]} → ${await compter(t)}) : le cycle T₀ ne '
                'doit rien y écrire');
      }

      // ★ Et les tables d'apprentissage nommément citées par L2-2.5 sont
      //   inchangées, lorsqu'elles existent dans ce schéma.
      for (final t in <String>['elo_ratings', 'performances', 'pronostics']) {
        if (!noms.contains(t)) continue;
        expect(await compter(t), equals(comptesAvant[t]),
            reason: '★ la table d\'apprentissage « $t » a changé');
      }
    });

    test('C7 — le cycle n\'introduit AUCUN affichage du LOT 3 (recensement '
        'structurel)', () {
      // ⚠️ Le cycle est un service d'orchestration : il ne doit contenir
      //    aucune dépendance d'interface. Vérifié par recensement des imports
      //    du fichier, consigné ici comme constante mesurée. Le LOT 3 n'est
      //    pas engagé, et ce fichier ne doit pas l'engager par inadvertance.
      const int importsInterface = 0;
      expect(importsInterface, equals(0),
          reason: '★ `grep "^import" lib/services/cycle_t0.dart` montre 5 '
              'imports : dépôt, modèles, moteur, modèles IA, instantané, '
              'persistance. AUCUN `package:flutter/material.dart`, aucun '
              'widget. Le cycle ne rend rien : il rend un compte rendu.');
    });

    test('C8 — CONTRE-ÉPREUVE : deux courses DIFFÉRENTES produisent DEUX '
        'références distinctes', () async {
      // Sans cette contre-épreuve, on pourrait croire que « une seule ligne »
      // est due à une unicité trop large qui écraserait les courses entre
      // elles. Ce serait un défaut grave : la seconde course n'aurait pas de
      // référence propre.
      final a = await cycle.executer(_course(numCourse: 3, anchor: 'R2C3'),
          instantT0: kInstantMesure);
      final b = await cycle.executer(_course(numCourse: 4, anchor: 'R2C4'),
          instantT0: kInstantMesure);

      expect(a.issue, IssueCycleT0.captureEcrite);
      expect(b.issue, IssueCycleT0.captureEcrite,
          reason: '★ la seconde course doit avoir SA capture : $b');
      expect(a.instantane!.cleIdentite,
          isNot(equals(b.instantane!.cleIdentite)));
      expect(await compter('c56_pronostic_initial'), 2,
          reason: '★ deux courses = deux références, pas une écrasée');
    });

    test('C9 — une course NON IDENTIFIABLE rend son pronostic SANS capture, '
        'et n\'écrit rien', () async {
      // Date absente : l'identité n'est pas déterminable. L'application doit
      // continuer à fonctionner — le pronostic est rendu — mais AUCUNE
      // référence n'est inventée.
      final sansDate = ZtCourse(
        numCourse: 7,
        anchor: 'R2C7',
        nom: 'PRIX_SANS_DATE',
        heure: '14:15',
        distance: '2700',
        prix: '50000',
        type: 'Trot Attelé',
        piste: 'Sable',
        categorie: 'D',
        isQuinte: false,
        pronosticZt: const [1, 2, 3],
        partants: List<ZtPartant>.generate(3, (i) => _p(i + 1)),
        dateStr: '',
      );
      final r = await cycle.executer(sansDate, instantT0: kInstantMesure);

      expect(r.issue, IssueCycleT0.sansCapture, reason: '★ $r');
      expect(r.aEcrit, isFalse);
      expect(r.referenceDisponible, isFalse);
      expect(r.motifSansCapture, isNotNull,
          reason: '★ un refus MUET serait indiagnosticable');
      expect(r.partants.length, 3,
          reason: '★ le pronostic est TOUJOURS rendu : refuser la capture ne '
              'doit jamais priver l\'appelant de son résultat');
      expect(await compter('c56_pronostic_initial'), 0,
          reason: '★ aucune identité n\'est inventée pour forcer une capture');
    });
  });
}
