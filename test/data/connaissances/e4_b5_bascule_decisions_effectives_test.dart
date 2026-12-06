// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 1 — LIGNE 4.5 + ARB-41
//  LES DÉCISIONS EFFECTIVES DE `BasculeElo`, PROUVÉES CHEZ LEUR CONSOMMATEUR
//
//  EXIGENCE (checklist, ligne 4.5) :
//    « Les **décisions effectives** de `BasculeElo` sont vérifiées (pas la
//      conservation d'une chaîne JSON) ».
//
//  ARB-41 (arbitrage du présent tour) : la correction de l'incohérence entre
//  les sources persistantes ELO (`elo_service`, `elo_ratings_v1`,
//  `elo_ratings_v2`, SQLite) est AUTORISÉE, dans le périmètre strict des
//  sources, de la détection, du choix de référence, du chargement, de la
//  migration et de la restauration NON DESTRUCTIVES. Aucune formule, aucun
//  rating, aucun coefficient, aucun seuil n'est touché.
//
//  ★ CE QUE CE FICHIER PREND AU SÉRIEUX, ET QUI CHANGE TOUT.
//    `bascule_elo_test.dart` vérifie `BilanBasculeElo.sqliteEstReference` —
//    la valeur d'un booléen. Or un booléen n'est PAS une décision : une
//    décision est ce qui CHANGE le comportement. Le consommateur réel est
//    `EloService._charger()` (`lib/services/elo_service.dart:2575`) :
//
//        if (bilanBascule.sqliteEstReference && depot != null) { ... lit SQLite ... }
//        if (!luDepuisSqlite) { ... lit SharedPreferences ... }
//
//    Ce fichier ne teste donc PAS le booléen : il teste **de quelle source
//    les ratings sont effectivement lus**, en comparant
//    `EloService.instantaneRatingsRam` à deux jeux de données
//    DÉLIBÉRÉMENT DIFFÉRENTS placés dans les deux supports.
//
//  ★ LE POINT DE MESURE EST UN RATING, PAS UN RÔLE.
//    SQLite et SharedPreferences portent les mêmes identités avec des valeurs
//    différentes. Après `rechargerDepuisStockage()`, la valeur présente dans
//    `instantaneRatingsRam` NOMME la source lue. Sans valeurs distinctes, le
//    test serait aveugle — c'est la contre-épreuve permanente de ce fichier.
//
//  ⚠️ CE QUE CE FICHIER NE PROUVE PAS :
//     • comportement sur appareil Android réel (chemin de production sqflite) ;
//     • qu'aucune autre clé de SharedPreferences n'entre dans la décision ;
//     • la justesse du calcul ELO lui-même (aucun rating n'est recalculé ici).
//       Ce fichier ne fait que DÉPLACER et LIRE des valeurs.
// ═══════════════════════════════════════════════════════════════════════════
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_core/depot.dart';
import 'package:pronostic_hippique/data/connaissances/_migration/bascule_elo.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/elo_service.dart';

// ───────────────────────────────────────────────────────────────────────────
//  Deux jeux de valeurs DÉLIBÉRÉMENT incompatibles.
//
//  Les ratings diffèrent, les nombres de courses diffèrent, les variations
//  diffèrent : un test qui se tromperait de source ne pourrait pas passer par
//  hasard. Aucune valeur n'est « réaliste » : elles sont choisies pour être
//  DISCRIMINANTES.
// ───────────────────────────────────────────────────────────────────────────

/// Clé de SharedPreferences réellement lue et écrite par `EloService`.
///
/// ⚠️ LITTÉRAL DE TEST ASSUMÉ, ET NON UN DOUBLON PAR NÉGLIGENCE : cette clé est
///    PRIVÉE en production (`EloService._prefsKey`, `elo_service.dart:864`) et
///    n'est pas exposée. Les tests existants la recopient de la même façon
///    (`e4_b4_arb35_elo_lecture_seule_test.dart`). Sa constance face à la
///    production est PROUVÉE par ELO-4.5-k, qui confronte les deux textes.
const String _clePrefsService = 'elo_ratings_v2';

/// Valeurs présentes dans SQLite quand on veut prouver que SQLite est lu.
const double _ratingSqlite = 1999.25;
const int _nbSqlite = 77;
const double _varSqlite = -33.5;

/// Valeurs présentes dans SharedPreferences quand on veut prouver qu'elle est
/// lue. Elles n'ont AUCUN rapport avec celles de SQLite.
const double _ratingPrefs = 1234.5;
const int _nbPrefs = 11;
const double _varPrefs = 4.75;

const String _nomCheval = 'IDEAL DU MOULIN';

/// JSON des ratings au format relu par `BasculeElo` (`v['rating'] is num`) et
/// par `EloService` (`nom`/`rating`/`nb`/`var`).
String _jsonPrefs({
  required String nom,
  required double rating,
  required int nb,
  required double var_,
  String discipline = 'trot',
}) =>
    jsonEncode(<String, Object?>{
      '$nom|$discipline': <String, Object?>{
        'nom': nom,
        'rating': rating,
        'nb': nb,
        'var': var_,
      },
    });

/// JSON d'un rating au format **ancien** : la clé ne porte AUCUNE discipline.
String _jsonV1({required String nom, required double rating, int nb = 5}) =>
    jsonEncode(<String, Object?>{
      nom: <String, Object?>{'rating': rating, 'nb': nb, 'var': 1.0},
    });

/// Écrit un rating dans le dépôt structuré (vraie table `elo_ratings`).
Future<void> _ecrireSqlite(
  DepotSqlite depot, {
  required String nom,
  required double rating,
  required int nb,
  required double var_,
}) =>
    depot.upsertElo(LigneElo(
      cle: '$nom|trot',
      nomOrigine: nom,
      discipline: 'trot',
      rating: rating,
      nb: nb,
      var_: var_,
    ));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dossier;
  late String racine;

  setUpAll(() {
    sqfliteFfiInit();
    // ⚠️ Le pont doit utiliser le MÊME moteur que les tests : sans cela,
    //    `PontElo.ouvrir()` tenterait `sqflite` natif, indisponible en test,
    //    et le dépôt serait `null` ⇒ tous les cas dégénéreraient en
    //    « anomalie de stockage » sans que le test le dise.
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
  });

  setUp(() async {
    // ── Isolation (mesurée nécessaire : ce sont des singletons) ────────────
    //  `EloService._ratings` et `_charge` survivent d'un test à l'autre, tout
    //  comme l'état du pont. On remet les DEUX à zéro, comme le ferait un
    //  redémarrage de processus.
    SharedPreferences.setMockInitialValues(<String, Object>{});
    EloService.instance.viderMemoirePourResetComplet();
    await PontElo.instance.fermer();

    dossier = await Directory.systemTemp.createTemp('ptg_45_');
    racine = dossier.path;
  });

  tearDown(() async {
    await PontElo.instance.fermer();
    if (dossier.existsSync()) {
      dossier.deleteSync(recursive: true);
    }
  });

  /// Ouvre le pont sur le dossier isolé et rend le dépôt réel.
  Future<DepotSqlite> ouvrirPont() async {
    final ok = await PontElo.instance.ouvrir(racineForcee: racine);
    expect(ok, isTrue,
        reason: 'le pont doit s\'ouvrir sur le moteur SQLite réel (FFI)');
    final depot = PontElo.instance.depotPourSauvegarde;
    expect(depot, isNotNull,
        reason: 'sans dépôt, tous les cas dégénéreraient en « anomalie de '
            'stockage » et le test ne prouverait rien');
    return depot!;
  }

  /// Ratings effectivement en mémoire après un rechargement depuis le stockage.
  Future<Map<String, EloScore>> rechargerEtLire() async {
    await EloService.instance.rechargerDepuisStockage();
    return EloService.instance.instantaneRatingsRam;
  }

  /// Le rating retenu et ses champs, lus en RAM.
  ({double rating, int nb, double var_, String nom})? enRam(
      Map<String, EloScore> ram) {
    for (final e in ram.entries) {
      if (e.key.startsWith(_nomCheval)) {
        return (
          rating: e.value.rating,
          nb: e.value.nbCourses,
          var_: e.value.variationMois,
          nom: e.value.nomCheval,
        );
      }
    }
    return null;
  }

  /// Écrit une clé de préférences contenant un rating unique.
  Future<void> ecrirePrefs(String cle,
      {required double rating, int nb = _nbPrefs, double var_ = _varPrefs}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(cle, _jsonPrefs(nom: _nomCheval, rating: rating, nb: nb, var_: var_));
  }

  // ═════════════════════════════════════════════════════════════════════════
  //  ELO-4.5-a — SQLite DÉJÀ RÉFÉRENCE : la décision est produite par
  //  `BasculeElo` et le consommateur lit la source désignée.
  // ═════════════════════════════════════════════════════════════════════════
  test('ELO-4.5-a — SQLite désigné référence ⇒ les ratings LUS viennent de '
      'SQLite, et le verdict est produit par BasculeElo', () async {
    final depot = await ouvrirPont();

    await _ecrireSqlite(depot,
        nom: _nomCheval,
        rating: _ratingSqlite,
        nb: _nbSqlite,
        var_: _varSqlite);
    await depot.ecrireMeta(
      kMetaBasculeElo,
      jsonEncode(<String, Object?>{'etat': 'migree', 'schema': 1, 'nb_lignes': 1}),
    );
    // Une valeur DIFFÉRENTE dans la clé du service : elle doit être IGNORÉE.
    await ecrirePrefs(_clePrefsService, rating: _ratingPrefs);

    final ram = await rechargerEtLire();

    final bilan = EloService.instance.bilanBascule;
    expect(bilan, isNotNull,
        reason: 'le service doit avoir exécuté BasculeElo et conservé son bilan');
    expect(bilan!.etat, EtatBasculeElo.migrationDejaFaite,
        reason: '★ le verdict vient de BasculeElo.determinerEtat (marqueur '
            'valide + base peuplée), pas de la fixture');
    expect(bilan.sqliteEstReference, isTrue);
    expect(bilan.migrationExecutee, isFalse,
        reason: 'une base déjà peuplée et marquée ne doit RIEN réécrire');

    final lu = enRam(ram);
    expect(lu, isNotNull, reason: 'un rating doit être en mémoire');
    expect(lu!.rating, _ratingSqlite,
        reason: '★ la RAM doit porter la valeur de SQLite ($_ratingSqlite) et '
            'NON celle de prefs ($_ratingPrefs) : c\'est la seule mesure qui '
            'prouve l\'usage effectif de la source désignée');
    expect(lu.nb, _nbSqlite);
    expect(lu.var_, _varSqlite);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  ELO-4.5-b — `elo_ratings_v2` PRÉSENT SANS `elo_service`.
  //
  //  ★ C'EST LE CŒUR D'ARB-41. Avant correction, ce cas produisait
  //    `premiereInstallation` : la mémoire était vidée sans que
  //    `elo_ratings_v2` soit jamais lu, et aucune migration n'avait lieu.
  // ═════════════════════════════════════════════════════════════════════════
  test('ELO-4.5-b — `elo_ratings_v2` présent sans `elo_service` ⇒ migration '
      'RÉELLE et ratings effectivement chargés (ARB-41)', () async {
    final depot = await ouvrirPont();
    await ecrirePrefs(_clePrefsService, rating: _ratingPrefs);

    final ram = await rechargerEtLire();

    final bilan = EloService.instance.bilanBascule!;
    expect(bilan.etat, EtatBasculeElo.migrationNecessaire,
        reason: '★ ARB-41 : la source persistante RÉELLE est `elo_ratings_v2`, '
            'celle que le service écrit et lit. Elle porte 1 rating ⇒ '
            'l\'état est une migration à faire, et NON une première '
            'installation');
    expect(bilan.nbLignesPrefs, 1,
        reason: '★ le comptage voit maintenant le rating réel du service');
    expect(bilan.migrationExecutee, isTrue,
        reason: '★ la migration doit avoir EU LIEU : c\'est la décision '
            'effective, pas la conservation d\'une chaîne JSON');
    expect(bilan.identiques, isTrue, reason: bilan.erreur ?? '');
    expect(await depot.compterElo(), 1,
        reason: '★ le rating du service doit atteindre SQLite');

    // ★ CONSÉQUENCE MESURÉE : la mémoire porte la valeur du service.
    final lu = enRam(ram);
    expect(lu, isNotNull,
        reason: '★ ARB-41 : avant correction la mémoire était VIDE — c\'était '
            'la perte de session. Elle doit maintenant porter le rating.');
    expect(lu!.rating, _ratingPrefs,
        reason: '★ la valeur lue est celle de `elo_ratings_v2` ($_ratingPrefs)');
    expect(lu.nb, _nbPrefs);
    expect(lu.var_, _varPrefs);

    // Contre-épreuve : rien n'a été écrasé dans prefs (migration non
    // destructive, aucune clé supprimée sans nécessité démontrée).
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(_clePrefsService), isNotNull,
        reason: 'la migration ne supprime pas la source');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  ELO-4.5-b-bis — PREMIÈRE INSTALLATION RÉELLE : rien nulle part.
  //
  //  Contre-épreuve indispensable de ELO-4.5-b : sans elle, on ne saurait pas
  //  distinguer « ARB-41 fait migrer tout état » de « ARB-41 ne fait plus
  //  jamais rien ». Une vraie installation neuve doit rester une vraie
  //  installation neuve.
  // ═════════════════════════════════════════════════════════════════════════
  test('ELO-4.5-b-bis — première installation RÉELLE (aucune source) ⇒ '
      '`premiereInstallation`, mémoire vide, aucune migration', () async {
    final depot = await ouvrirPont();

    final ram = await rechargerEtLire();

    final bilan = EloService.instance.bilanBascule!;
    expect(bilan.etat, EtatBasculeElo.premiereInstallation,
        reason: '★ contre-épreuve : sans AUCUNE source peuplée, l\'état reste '
            'une première installation');
    expect(bilan.nbLignesPrefs, 0);
    expect(bilan.migrationExecutee, isFalse);
    expect(await depot.compterElo(), 0);
    expect(ram, isEmpty,
        reason: '★ une installation neuve n\'a aucun rating : c\'est l\'état '
            'légitime, et la substitution vide est correcte ICI');
    expect(_ratingPrefs, isNot(equals(_ratingSqlite)),
        reason: 'les deux jeux restent discernables');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  ELO-4.5-c — SOURCES DIVERGENTES : `elo_ratings_v2` ET `elo_service`.
  //
  //  Contrat appliqué (ARB-41 §4 : « appliquer les règles de référence déjà
  //  établies ») : `elo_ratings_v2` est la source du SERVICE, elle prime.
  //  `elo_service` n'est qu'un dernier recours. Aucune fusion, aucune
  //  suppression : la source non retenue est SIGNALÉE.
  // ═════════════════════════════════════════════════════════════════════════
  test('ELO-4.5-c — sources divergentes ⇒ `elo_ratings_v2` prime, '
      '`elo_service` n\'est ni fusionné ni supprimé', () async {
    final depot = await ouvrirPont();
    await ecrirePrefs(_clePrefsService, rating: _ratingSqlite);
    await ecrirePrefs(BasculeElo.clePrefsElo, rating: _ratingPrefs);

    final ram = await rechargerEtLire();

    final bilan = EloService.instance.bilanBascule!;
    expect(bilan.migrationExecutee, isTrue, reason: bilan.erreur ?? '');
    expect(await depot.compterElo(), 1,
        reason: '★ une seule source est migrée : aucune fusion ne doit créer '
            'deux lignes pour la même identité');

    final lignes = await depot.tousLesElo();
    expect(lignes.length, 1, reason: '★ AUCUNE FUSION : une ligne, pas deux');
    expect(lignes.first.rating, _ratingSqlite,
        reason: '★ la valeur migrée est celle de `elo_ratings_v2` '
            '($_ratingSqlite), la source du service — pas celle de '
            '`elo_service` ($_ratingPrefs)');

    // ★ La divergence est RENDUE OBSERVABLE, pas silencieuse.
    expect(bilan.messages.join(' | '), contains('elo_service'),
        reason: '★ la source non retenue doit être NOMMÉE dans le bilan : '
            'la taire serait le défaut qu\'ARB-41 corrige');

    // ★ Ni fusion, ni suppression : les deux clés restent sur disque.
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(_clePrefsService), isNotNull);
    expect(prefs.getString(BasculeElo.clePrefsElo), isNotNull,
        reason: '★ ARB-41 §3 : aucune clé historique n\'est supprimée sans '
            'nécessité démontrée');

    final lu = enRam(ram);
    expect(lu!.rating, _ratingSqlite);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  ELO-4.5-c-bis — `elo_service` SEUL : dernier recours, il est migré.
  //
  //  Ce cas prouve que la clé historique n'a pas été simplement supprimée du
  //  périmètre : elle reste lue quand elle est la seule à porter des données.
  // ═════════════════════════════════════════════════════════════════════════
  test('ELO-4.5-c-bis — `elo_service` seul ⇒ il est retenu en dernier recours '
      'et migré', () async {
    final depot = await ouvrirPont();
    await ecrirePrefs(BasculeElo.clePrefsElo, rating: _ratingPrefs);

    final ram = await rechargerEtLire();
    final bilan = EloService.instance.bilanBascule!;

    expect(bilan.etat, EtatBasculeElo.migrationNecessaire,
        reason: '★ `elo_service` reste une source lisible (aucune clé '
            'supprimée du périmètre)');
    expect(bilan.migrationExecutee, isTrue, reason: bilan.erreur ?? '');
    expect(await depot.compterElo(), 1);

    final lu = enRam(ram);
    expect(lu!.rating, _ratingPrefs,
        reason: '★ la valeur migrée est celle d\'`elo_service`');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  ELO-4.5-f — ANCIEN FORMAT LÉGITIME : `elo_ratings_v1`, clé SANS
  //  discipline.
  //
  //  ★ Avant correction : `premiereInstallation`, mémoire vide, et la branche
  //    de migration v1→v2 du service (sous `!luDepuisSqlite`) JAMAIS atteinte.
  // ═════════════════════════════════════════════════════════════════════════
  test('ELO-4.5-f — ancien format `elo_ratings_v1` ⇒ migré sous la forme de '
      'clé que le MOTEUR interroge', () async {
    final depot = await ouvrirPont();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        kClePrefsEloV1, _jsonV1(nom: _nomCheval, rating: _ratingPrefs));

    final ram = await rechargerEtLire();
    final bilan = EloService.instance.bilanBascule!;

    expect(bilan.etat, EtatBasculeElo.migrationNecessaire,
        reason: '★ un ancien format peuplé n\'est PAS une première installation');
    expect(bilan.migrationExecutee, isTrue, reason: bilan.erreur ?? '');

    final lignes = await depot.tousLesElo();
    expect(lignes.length, 1);
    // ★ La règle de mise en forme est celle de la PRODUCTION
    //   (`elo_service.dart:2619-2624`) : une clé v1 devient `NOM|`.
    expect(lignes.first.cle, '$_nomCheval|',
        reason: '★ sans cette mise en forme, la ligne serait en base mais '
            'JAMAIS retrouvée : le moteur interroge `NOM|`');
    expect(lignes.first.discipline, '',
        reason: '★ discipline vide : aucune discipline n\'est INVENTÉE');
    expect(lignes.first.rating, _ratingPrefs,
        reason: '★ la valeur n\'est pas recalculée');

    final lu = enRam(ram);
    expect(lu, isNotNull);
    expect(lu!.rating, _ratingPrefs);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  ELO-4.5-d — RÉPLIQUE EN RETARD : le seul état où une migration déjà
  //  faite est REJOUÉE.
  //
  //  ★ Avant correction, avec des ratings dans `elo_ratings_v2` et un marqueur
  //    `migration_necessaire`, l'état rendu était `migrationDejaFaite`
  //    (`nbPrefs == 0`) : SQLite n'était JAMAIS rattrapé. La perte silencieuse
  //    que le correctif de réplique avait fermée revenait par cette porte.
  // ═════════════════════════════════════════════════════════════════════════
  test('ELO-4.5-d — réplique en retard ⇒ migration rejouée, rattrapage '
      'visible par le consommateur', () async {
    final depot = await ouvrirPont();

    await depot.ecrireMeta(
      kMetaBasculeElo,
      jsonEncode(<String, Object?>{
        'etat': 'migration_necessaire',
        'schema': 1,
        'nb_lignes': 0,
      }),
    );
    await ecrirePrefs(_clePrefsService, rating: _ratingPrefs);

    final ram = await rechargerEtLire();

    final bilan = EloService.instance.bilanBascule!;
    expect(bilan.etat, EtatBasculeElo.repliqueEnRetard,
        reason: '★ marqueur `migration_necessaire` + source peuplée ⇒ réplique '
            'en retard (verdict de BasculeElo, pas de la fixture)');
    expect(bilan.migrationExecutee, isTrue,
        reason: '★ le rejeu doit avoir EU LIEU — c\'est le comportement que le '
            'contrat exige dans ce cas');
    expect(await depot.compterElo(), 1,
        reason: '★ ARB-41 : la réplique doit avoir RATTRAPÉ le rating manquant. '
            'Avant correction la base restait à 0 ligne');

    final lu = enRam(ram);
    expect(lu, isNotNull);
    expect(lu!.rating, _ratingPrefs,
        reason: '★ valeur rattrapée = celle du service');

    // Le marqueur est reposé en « migrée » : le rejeu ne boucle pas.
    final marqueur = await const BasculeElo().lireMarqueur(depot);
    expect(marqueur!['etat'], 'migree');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  ELO-4.5-e — RESTAURATION : le marqueur PRIME sur toute décision
  //  antérieure, et rien n'est réimporté.
  // ═════════════════════════════════════════════════════════════════════════
  test('ELO-4.5-e — restauration ⇒ le marqueur prime, SQLite est lu malgré '
      'des ratings résiduels dans les sources prefs', () async {
    final depot = await ouvrirPont();

    await _ecrireSqlite(depot,
        nom: _nomCheval,
        rating: _ratingSqlite,
        nb: _nbSqlite,
        var_: _varSqlite);
    await depot.ecrireMeta(
      kMetaBasculeElo,
      jsonEncode(<String, Object?>{
        'etat': 'restauration',
        'schema': 1,
        'nb_lignes': 1,
      }),
    );

    // Résidus dans LES DEUX clés de prefs : aucun ne doit être réimporté.
    await ecrirePrefs(BasculeElo.clePrefsElo, rating: _ratingPrefs);
    await ecrirePrefs(_clePrefsService, rating: 1500.0, nb: 5, var_: 1.5);

    final ram = await rechargerEtLire();

    final bilan = EloService.instance.bilanBascule!;
    expect(bilan.etat, EtatBasculeElo.restauration,
        reason: '★ le marqueur `restauration` doit primer');
    expect(bilan.sqliteEstReference, isTrue);
    expect(bilan.migrationExecutee, isFalse,
        reason: '★ une restauration ne migre RIEN');

    final lu = enRam(ram);
    expect(lu, isNotNull);
    expect(lu!.rating, _ratingSqlite,
        reason: '★ la valeur retenue est celle de SQLite ($_ratingSqlite), PAS '
            'les résidus de `elo_service` ($_ratingPrefs) ni ceux de '
            '`elo_ratings_v2` (1500.0)');
    expect(lu.nb, _nbSqlite);

    expect(await depot.compterElo(), 1,
        reason: '★ la base garde exactement sa ligne : rien n\'est écrasé');
    final lignes = await depot.tousLesElo();
    expect(lignes.first.rating, _ratingSqlite);
  });

  test('ELO-4.5-e-bis — après une restauration, le marqueur reste celui de la '
      'sauvegarde au redémarrage suivant (mesure, pas supposition)', () async {
    await ouvrirPont();
    final depot = PontElo.instance.depotPourSauvegarde!;
    await _ecrireSqlite(depot,
        nom: _nomCheval, rating: _ratingSqlite, nb: _nbSqlite, var_: _varSqlite);
    await const BasculeElo()
        .marquerRestauration(depot, nbLignes: 1, versionSauvegarde: 'ptg/1');

    // 1er démarrage.
    final ram1 = await rechargerEtLire();
    // 2e démarrage (le service est remis dans l'état d'un processus neuf, la
    // donnée de prefs et la base restant identiques).
    EloService.instance.viderMemoirePourResetComplet();
    await EloService.instance.rechargerDepuisStockage();

    final b1 = EloService.instance.bilanBascule!;
    expect(b1.etat, EtatBasculeElo.restauration,
        reason: '★ MESURÉ : le marqueur de restauration n\'est pas consommé par '
            'un démarrage ; il reste l\'état de référence tant qu\'aucune '
            'autre décision ne le remplace');
    expect(enRam(ram1)!.rating, _ratingSqlite);
    expect(
        enRam(EloService.instance.instantaneRatingsRam)!.rating, _ratingSqlite,
        reason: '★ la valeur ne dérive pas d\'un démarrage à l\'autre');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  ELO-4.5-g — REDÉMARRAGE APRÈS MIGRATION : aucune migration en double.
  // ═════════════════════════════════════════════════════════════════════════
  test('ELO-4.5-g — redémarrage après migration ⇒ aucune migration en double, '
      'valeurs inchangées', () async {
    final depot = await ouvrirPont();
    await ecrirePrefs(_clePrefsService, rating: _ratingPrefs);

    await rechargerEtLire();
    expect(await depot.compterElo(), 1);
    final empreinte1 = await depot.tousLesElo();

    // Redémarrage : on vide la mémoire du service, on relit.
    EloService.instance.viderMemoirePourResetComplet();
    final ram2 = await rechargerEtLire();

    final bilan2 = EloService.instance.bilanBascule!;
    expect(bilan2.etat, EtatBasculeElo.migrationDejaFaite,
        reason: '★ le marqueur posé par la 1re migration empêche le rejeu');
    expect(bilan2.migrationExecutee, isFalse,
        reason: '★ AUCUNE migration en double');

    final empreinte2 = await depot.tousLesElo();
    expect(empreinte2.length, empreinte1.length);
    for (var i = 0; i < empreinte1.length; i++) {
      expect(empreinte2[i].cle, empreinte1[i].cle);
      expect(empreinte2[i].rating, empreinte1[i].rating);
      expect(empreinte2[i].nb, empreinte1[i].nb);
      expect(empreinte2[i].var_, empreinte1[i].var_);
    }
    expect(enRam(ram2)!.rating, _ratingPrefs);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  ELO-4.5-h — PRÉSERVATION EXACTE : valeurs, identités, champs.
  // ═════════════════════════════════════════════════════════════════════════
  test('ELO-4.5-h — la migration préserve clé, nom, discipline, rating au bit '
      'près, nb et var', () async {
    final depot = await ouvrirPont();

    // Des valeurs « laides » exprès : toute reconstruction les altérerait.
    const double rating = 1448.322864781434;
    const double variation = -51.677135218565944;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _clePrefsService,
      jsonEncode(<String, Object?>{
        'IDEAL DU MOULIN|trot_attele': <String, Object?>{
          'nom': 'IDEAL DU MOULIN',
          'rating': rating,
          'nb': 42,
          'var': variation,
        },
        // Orphelin d'identité non résolue : D-20 impose de le conserver.
        'OURAGAN DE CELLAND|': <String, Object?>{
          'nom': 'OURAGAN DE CELLAND',
          'rating': 1500.0,
          'nb': 3,
          'var': 0.0,
        },
      }),
    );

    await rechargerEtLire();
    expect(await depot.compterElo(), 2,
        reason: '★ D-20 : l\'orphelin n\'est pas écarté');

    final ideal = await depot.lireElo('IDEAL DU MOULIN|trot_attele');
    expect(ideal, isNotNull);
    expect(ideal!.cle, 'IDEAL DU MOULIN|trot_attele',
        reason: '★ la clé est conservée VERBATIM');
    expect(ideal.nomOrigine, 'IDEAL DU MOULIN');
    expect(ideal.discipline, 'trot_attele');
    expect(ideal.rating, rating,
        reason: '★ la valeur ELO est bit-à-bit identique, sans arrondi');
    expect(ideal.nb, 42);
    expect(ideal.var_, variation);

    final orphelin = await depot.lireElo('OURAGAN DE CELLAND|');
    expect(orphelin, isNotNull);
    expect(orphelin!.discipline, '');
    expect(orphelin.rating, 1500.0);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  ELO-4.5-i — ABSENCE D'ÉCRASEMENT ULTÉRIEUR : une source préfs vidée
  //  après migration ne doit PAS vider les acquis de SQLite.
  //
  //  ★ C'est le symétrique du défaut ARB-41 : si un nettoyage de prefs (ou un
  //    `remove` de la v1→v2 du service, `elo_service.dart:2630`) faisait
  //    conclure à un état « vide », les ratings acquis seraient perdus.
  // ═════════════════════════════════════════════════════════════════════════
  test('ELO-4.5-i — source prefs vidée APRÈS migration ⇒ les acquis de SQLite '
      'ne sont PAS écrasés', () async {
    final depot = await ouvrirPont();
    await ecrirePrefs(_clePrefsService, rating: _ratingPrefs);

    await rechargerEtLire();
    expect(await depot.compterElo(), 1);

    // La clé de prefs disparaît (nettoyage, ou `remove(_prefsKeyOld)` après
    // migration v1→v2 côté service).
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_clePrefsService);

    EloService.instance.viderMemoirePourResetComplet();
    final ram2 = await rechargerEtLire();

    final bilan2 = EloService.instance.bilanBascule!;
    expect(bilan2.sqliteEstReference, isTrue,
        reason: '★ le marqueur posé par la migration reste valide');
    expect(await depot.compterElo(), 1,
        reason: '★ ARB-41 §3 : les acquis ne sont ni réinitialisés ni écrasés');
    final lu = enRam(ram2);
    expect(lu, isNotNull,
        reason: '★ MESURÉ : les acquis restent chargés depuis SQLite même si '
            'la source prefs a disparu');
    expect(lu!.rating, _ratingPrefs);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  ELO-4.5-j — SQLite LÉGITIMEMENT VIDE.
  //
  //  Une base marquée puis vidée ne doit PAS réimporter d'anciennes données
  //  prefss : c'est la protection centrale de `BasculeElo`, conservée.
  // ═════════════════════════════════════════════════════════════════════════
  test('ELO-4.5-j — SQLite légitimement vide ⇒ AUCUNE réimportation depuis '
      'prefs, mémoire vide', () async {
    final depot = await ouvrirPont();
    // Marqueur de migration réussie, base vide (l'utilisateur n'a plus rien).
    await depot.ecrireMeta(
      kMetaBasculeElo,
      jsonEncode(<String, Object?>{'etat': 'migree', 'schema': 1, 'nb_lignes': 0}),
    );
    // Et pourtant des ratings traînent dans la source prefs : le piège.
    await ecrirePrefs(_clePrefsService, rating: _ratingPrefs);

    final ram = await rechargerEtLire();

    final bilan = EloService.instance.bilanBascule!;
    expect(bilan.etat, EtatBasculeElo.baseLegitimementVide,
        reason: '★ marqueur présent + base vide ⇒ état LÉGITIME, pas une '
            'migration');
    expect(bilan.migrationExecutee, isFalse,
        reason: '★ le cœur de la protection : aucune réimportation');
    expect(await depot.compterElo(), 0,
        reason: '★ la base doit RESTER vide');
    expect(ram, isEmpty,
        reason: '★ et la mémoire aussi : c\'est l\'état attendu, pas une perte');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  ELO-4.5-k — LA DUPLICATION DE LITTÉRAL EST RENDUE OBSERVABLE.
  //
  //  `kClePrefsEloV2` / `kClePrefsEloV1` sont recopiés depuis des constantes
  //  PRIVÉES d'`EloService` (`_prefsKey`, `_prefsKeyOld`). Une copie silencieuse
  //  pourrait diverger sans que rien ne le dise. Ce test confronte les DEUX
  //  TEXTES : si l'un change sans l'autre, il échoue.
  //
  //  Ce n'est pas une preuve de comportement — c'est une preuve d'ACCORD entre
  //  deux déclarations, exactement comme le fait E1 pour les 19 critères.
  // ═════════════════════════════════════════════════════════════════════════
  test('ELO-4.5-k — ARB-41 : les clés de `BasculeElo` sont IDENTIQUES à celles '
      'déclarées par `EloService`', () {
    final source = File('lib/services/elo_service.dart').readAsStringSync();

    final v2 = RegExp(r"static const String _prefsKey\s*=\s*'([^']+)'")
        .firstMatch(source);
    final v1 = RegExp(r"static const String _prefsKeyOld\s*=\s*'([^']+)'")
        .firstMatch(source);

    expect(v2, isNotNull,
        reason: '★ la déclaration `_prefsKey` doit rester extractible : sans '
            'elle, ce test ne prouverait plus rien');
    expect(v1, isNotNull, reason: '★ idem pour `_prefsKeyOld`');

    // ignore: avoid_print
    print('[ARB-41] production : _prefsKey=${v2!.group(1)} | '
        '_prefsKeyOld=${v1!.group(1)}');

    expect(kClePrefsEloV2, v2.group(1),
        reason: '★ ARB-41 : `kClePrefsEloV2` doit nommer LA MÊME clé que '
            '`EloService._prefsKey`. Une divergence reproduirait exactement '
            'le défaut corrigé.');
    expect(kClePrefsEloV1, v1.group(1),
        reason: '★ ARB-41 : idem pour le format ancien');

    // Contre-épreuve : les deux clés de production sont bien DISTINCTES, donc
    // le test ne passe pas par indifférence (deux constantes égales).
    expect(kClePrefsEloV2, isNot(equals(kClePrefsEloV1)),
        reason: '★ contre-épreuve : v2 et v1 sont deux formats différents');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  ELO-4.5-l — AUCUNE SOURCE NE JUSTIFIE UN ARBITRAGE INVENTÉ.
  //
  //  Quand plusieurs sources portent des données DIFFÉRENTES pour la MÊME
  //  identité, la règle de priorité tranche (ELO-4.5-c). Quand une source est
  //  illisible, elle n'est PAS retenue — et cela ne doit pas faire perdre les
  //  autres.
  // ═════════════════════════════════════════════════════════════════════════
  test('ELO-4.5-l — source de priorité haute ILLISIBLE ⇒ repli sur la source '
      'suivante, aucune exception', () async {
    final depot = await ouvrirPont();
    final prefs = await SharedPreferences.getInstance();
    // v2 illisible (JSON invalide) : elle ne doit ni lever, ni être retenue.
    await prefs.setString(_clePrefsService, 'ceci-n-est-pas-du-json{{{');
    // v1 porte une donnée valide : elle doit être retenue.
    await prefs.setString(
        kClePrefsEloV1, _jsonV1(nom: _nomCheval, rating: _ratingPrefs));

    final ram = await rechargerEtLire();
    final bilan = EloService.instance.bilanBascule!;

    expect(bilan.migrationExecutee, isTrue,
        reason: '★ une source illisible ne bloque pas une migration possible : '
            '${bilan.erreur ?? ""}');
    final lignes = await depot.tousLesElo();
    expect(lignes.length, 1);
    expect(lignes.first.rating, _ratingPrefs,
        reason: '★ la valeur retenue vient de la source LISIBLE');
    expect(enRam(ram)!.rating, _ratingPrefs);
  });
}
