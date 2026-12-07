/// Implémentation SQLite réelle du dépôt de connaissances.
///
/// Consigne §5 / D-17 : SQLite est la technologie retenue pour les catégories
/// volumineuses et structurées. Cette implémentation utilise `sqflite` sur
/// Android et `sqflite_common_ffi` en test, qui exécutent tous deux le **moteur
/// SQLite natif** — les tests ne sont donc pas des simulations en mémoire.
///
/// Points de conception imposés par la consigne, et comment ils sont tenus :
///
/// * **Transactions** (§14, §16) : [transaction] encapsule toute unité de
///   travail atomique ; une interruption laisse la base dans son état antérieur.
/// * **Idempotence** (§14) : toutes les insertions utilisent un `INSERT OR
///   IGNORE` ou un `ON CONFLICT` sur une clé déterministe. Rejouer une étape ne
///   duplique rien.
/// * **Aucune purge** : ce fichier ne contient aucun `DELETE`. Les suppressions
///   relèvent d'une décision explicite de politique, jamais du stockage.
/// * **Valeurs protégées** : les ratings ELO sont écrits et relus en `REAL`
///   sans transformation ; `ControleMigration` compare avant/après.
library;

import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kDebugMode, debugPrint, visibleForTesting;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../_core/depot.dart';
import '../_core/empreinte_contenu.dart';
import '../_core/identifiants.dart';
import 'schema_sqlite.dart';
import 'schema_v6_c56.dart' show kInstructionsCreationV6;

/// Dépôt adossé à une base SQLite.
/// ★ É4-B3 — POLITIQUE APPLICABLE À UNE MÉTADONNÉE LORS D'UNE RESTAURATION.
///
/// La politique est décidée **par clé**, après lecture de ses lecteurs et
/// écrivains réels. Aucune clé n'est traitée « par défaut » : la table
/// `kPolitiqueMeta` porte la décision, et son exhaustivité est vérifiée par
/// test. Une clé absente de cette table est **conservée** (prudence), jamais
/// remise à zéro.
enum MetaPolitique {
  /// La valeur locale est la seule vérité : ni écrasée, ni remise à zéro.
  conservee,

  /// La valeur désigne une position dans une table remplacée : elle est
  /// remise à son état initial, dans le format natif de son lecteur.
  reinitialisee,

  /// La valeur doit être recalculée sur les données effectivement restaurées.
  reevaluee,
}

/// ★ AUDIT §2 — DÉCISION ELO, AVEC CE QU'IL FAUT RESTITUER.
///
///   Le défaut corrigé ici est un défaut de **réalisation**, pas de
///   raisonnement : `_politiqueElo` mesurait correctement l'instantané, puis
///   le diagnostic était publié… et **rien n'était écrit**. `meta` étant hors
///   du périmètre restauré, la ligne `elo_bascule_v1` de la base locale
///   **survivait** au remplacement des `elo_ratings` qu'elle décrit. Les
///   ratings devenaient ceux de l'instantané, le marqueur restait celui de
///   l'état local d'avant : état mixte, exactement ce que l'audit reproche.
class DecisionElo {
  DecisionElo({
    required this.classe,
    required this.marqueurSource,
    required this.nbRatingsSource,
    required this.motif,
  });

  /// Classe de cohérence ARB-24 (`'A'` — la seule que ce code produit).
  final String classe;

  /// Ligne `elo_bascule_v1` **de l'instantané**, à restituer telle quelle.
  /// `null` = la source n'en avait pas → l'absence doit être restituée.
  final Map<String, Object?>? marqueurSource;

  /// Nombre de ratings réellement présents dans la source.
  final int nbRatingsSource;

  /// Explication lisible de la décision (publiée au diagnostic).
  final List<String> motif;

  /// Vrai si le marqueur local a réellement changé lors de la restitution.
  bool restitue = false;
}

class DepotSqlite implements DepotConnaissances {
  DepotSqlite({
    required this.chemin,
    DatabaseFactory? fabrique,
    this.verbeux = false,
  }) : _fabrique = fabrique;

  /// Chemin du fichier de base. `inMemoryDatabasePath` pour un test isolé.
  final String chemin;

  /// Fabrique de bases. `null` ⇒ la fabrique par défaut de `sqflite`.
  /// En test, on passe `databaseFactoryFfi`, qui exécute le vrai SQLite.
  final DatabaseFactory? _fabrique;

  final bool verbeux;

  Database? _db;

  /// ★ AUDIT §10 — CETTE INSTANCE EST-ELLE COMPTÉE DANS LE REGISTRE ?
  ///
  ///   Une instance ne peut détenir la connexion qu'UNE fois : `ouvrir()` est
  ///   un no-op si `_db != null`. Le registre doit refléter cela, sinon
  ///   `fermer()` décrémente une entrée qu'il n'a jamais créée.
  bool _compteDansLeRegistre = false;

  /// Clé sous laquelle cette instance a été comptée, vide sinon.
  String _cleComptee = '';

  /// Exécuteur courant de la zone SYNCHRONE en cours. Vaut `null` hors
  /// transaction.
  ///
  /// ★ R21 §2/§3 (A3) — CE CHAMP N'EST PLUS LA SOURCE DE VÉRITÉ.
  ///
  ///   Défaut mesuré : ce champ est unique par instance. Une opération
  ///   INDÉPENDANTE qui s'exécutait pendant qu'une transaction était ouverte
  ///   trouvait `_txn != null` et voyait ses écritures silencieusement
  ///   rattachées à l'unité de travail d'un AUTRE appelant. Elle se terminait
  ///   sans erreur, puis le `rollback` de l'autre annulait ses écritures.
  ///   Un succès annoncé ne garantissait donc aucune persistance.
  ///
  ///   Deux corrections combinées :
  ///     1. `transaction()` SÉRIALISE désormais les unités de travail
  ///        (`_chaineTransactions`). Deux appelants indépendants ne peuvent
  ///        plus s'entrelacer : le second attend la fin du premier.
  ///     2. Le contexte est porté par une ZONE (`_ZoneTxn`), plus par ce
  ///        champ. Une opération sait donc si elle appartient VRAIMENT à
  ///        l'unité de travail en cours.
  ///
  ///   Le champ est CONSERVÉ mais n'est plus lu : il documente l'état observé
  ///   pendant la transition et permet à `estDansUneTransaction` de rester
  ///   exact si un ancien chemin l'écrivait. Il est maintenu à `null` par le
  ///   nouveau mécanisme, qui ne l'utilise pas.
  @visibleForTesting
  DatabaseExecutor? txnResiduelPourTest;

  /// Contexte de l'unité de travail en cours, porté par la zone asynchrone.
  static final Object _cleZone = Object();

  /// Sérialise les unités de travail : deux transactions indépendantes ne
  /// s'entrelacent plus. Sans cela, le défaut mesuré reste atteignable.
  Future<void> _chaineTransactions = Future<void>.value();

  /// Profondeur d'imbrication dans la zone courante (`0` = hors transaction).
  int get _profondeur =>
      (Zone.current[_cleZone] as _ZoneTxn?)?.profondeur ?? 0;

  Database get _base {
    final db = _db;
    if (db == null) {
      throw StateError('Dépôt non ouvert : appeler ouvrir() avant toute lecture.');
    }
    return db;
  }

  /// Exécuteur à utiliser pour toute requête.
  ///
  /// ★ R21 §2 (A3) — CORRECTION DU DÉFAUT TRANSACTIONNEL.
  ///
  ///   AVANT : `_txn ?? _base`. Un champ unique par instance décidait, pour
  ///   TOUS les appelants, quel exécuteur utiliser. Une opération indépendante
  ///   exécutée pendant qu'une transaction était ouverte recevait donc le
  ///   `Transaction` d'un autre appelant, et ses écritures étaient rattachées
  ///   à une unité de travail qui ne lui appartenait pas.
  ///
  ///   APRÈS : l'exécuteur est choisi d'après la ZONE, pas d'après un champ
  ///   global. Une opération n'obtient le `Transaction` que si elle s'exécute
  ///   RÉELLEMENT dans la zone de l'action d'une transaction. Hors de cette
  ///   zone, elle utilise `_base` — donc sa propre unité de travail.
  ///
  ///   ⚠️ CE QUE CELA NE FAIT PAS, ET QU'IL NE FAUT PAS CROIRE : cette seule
  ///      correction ne suffit pas. Écrire sur `_base` pendant qu'une
  ///      transaction est ouverte provoquerait un interblocage sur le verrou
  ///      d'écriture de SQLite. La garantie vient de la SÉRIALISATION dans
  ///      `transaction()` : deux unités de travail ne s'entrelacent plus.
  ///      Les deux mécanismes sont nécessaires, aucun ne remplace l'autre.
  DatabaseExecutor get _executeur =>
      (Zone.current[_cleZone] as _ZoneTxn?)?.executeur ?? _base;

  /// ★ É4-B4 — REFUS DE SERVIR SUR UN ÉTAT PARTIELLEMENT RESTAURÉ.
  ///
  ///   `[MESURÉ]` `restaurateur.dart:786-787` écrit `restauration_en_cours`
  ///   AVANT la restauration et l'efface (`''`) seulement après les contrôles.
  ///   La reprise au démarrage (`:1027-1028`) consulte cette clé pour savoir
  ///   quoi faire.
  ///
  ///   `[DÉRIVÉ]` Tant que cette clé est NON VIDE, la base peut être dans un
  ///   état intermédiaire : périmètre remplacé, contrôles non terminés. La
  ///   laisser servir des lectures métier reviendrait à produire des résultats
  ///   sur des données dont l'intégrité n'est pas établie — exactement ce que
  ///   la consigne interdit (« prévention du fonctionnement normal sur un état
  ///   partiellement restauré »).
  ///
  ///   ⚠️ CE GARDE N'EST PAS ACTIVÉ PAR DÉFAUT, et c'est délibéré : les tests
  ///      de restauration et le restaurateur lui-même lisent la base pendant
  ///      l'opération. L'activer reviendrait à interdire le travail légitime
  ///      de reprise. Il est donc **disponible et vérifié**, destiné au
  ///      démarrage applicatif (É4-B4 / ARB-19), et son activation réelle sera
  ///      décidée avec la modification ciblée de `main.dart`.
  ///
  /// Rend `null` si l'état est sain, sinon le chemin de l'instantané en cours.
  ///
  /// ★ ARB-40 §4 — DEUX MARQUEURS, UN SEUL LECTEUR.
  ///
  ///   DÉFAUT MESURÉ AVANT CETTE CORRECTION : seule `restauration_en_cours`
  ///   était lue. Or le chemin `.ptg` efface ce marqueur à sa clôture, AVANT
  ///   la resynchronisation des mémoires. Un échec de resynchronisation
  ///   laissait donc la base « normale » au démarrage suivant, alors que la
  ///   mémoire ne reflétait pas les données restaurées.
  ///
  ///   `restauration_a_valider` est posé par le restaurateur et n'est effacé
  ///   que par `Restaurateur.validerPersistance`, sur constat de cohérence.
  ///   Tant qu'il est présent, cet état EST un état suspendu : le fonctionnement
  ///   normal doit rester refusé.
  ///
  /// ⚠️ L'ordre compte : le marqueur de travail est plus grave que celui de
  ///    validation différée. En lire un seul suffirait à bloquer, mais rendre
  ///    le plus grave en premier rend le diagnostic exact.
  Future<String?> etatRestaurationSuspendu() async {
    final enCours = await _lireMetaTexte('restauration_en_cours');
    if (enCours != null) return enCours;
    return _lireMetaTexte('restauration_a_valider');
  }

  /// Lecture d'une méta texte, `null` si absente ou vide.
  Future<String?> _lireMetaTexte(String cle) async {
    final brut = await _executeur.query(
      'meta',
      columns: <String>['valeur'],
      where: 'cle = ?',
      whereArgs: <Object?>[cle],
      limit: 1,
    );
    if (brut.isEmpty) return null;
    final valeur = '${brut.first['valeur'] ?? ''}'.trim();
    return valeur.isEmpty ? null : valeur;
  }

  /// Lève si une restauration est restée en cours. Voir
  /// [etatRestaurationSuspendu].
  Future<void> exigerEtatSain({String? usage}) async {
    final suspendu = await etatRestaurationSuspendu();
    if (suspendu == null) return;
    throw StateError(
      'lecture refusée${usage == null ? '' : " ($usage)"} : une restauration '
      'est restée EN COURS (« $suspendu »). La base peut se trouver dans un '
      'état intermédiaire — périmètre remplacé, contrôles d\'intégrité non '
      'terminés. Servir des données dans cet état produirait des résultats '
      'sur une intégrité non établie. La reprise au démarrage '
      '(Restaurateur.reprendre) doit d\'abord s\'exécuter.',
    );
  }

  /// ★ R21 §9 (A3) — SONDE D'OBSERVATION, sans effet sur la sémantique.
  ///
  /// Rend `true` si une transaction est actuellement tenue PAR CETTE ZONE.
  /// Utilisée par `test/audit/r21_a3_transaction_concurrence_test.dart` pour
  /// vérifier qu'une opération indépendante ne se croit pas dans une
  /// transaction ouverte par un autre.
  @visibleForTesting
  bool get estDansUneTransaction => _profondeur > 0;

  /// Sonde de diagnostic : profondeur d'imbrication dans la zone courante.
  @visibleForTesting
  int get profondeurTransactionPourTest => _profondeur;

  DatabaseFactory get _factory => _fabrique ?? databaseFactory;

  /// Fabrique utilisée par ce dépôt.
  ///
  /// Exposée pour qu'un lecteur secondaire (instantané de restauration) ouvre la
  /// MÊME famille de moteur que le dépôt de production. Sans cela, un test
  /// ouvrirait une base FFI pour en lire une autre via le moteur Android.
  DatabaseFactory get fabriquePourRelecture => _factory;

  /// ★ É4-B4 — PROPRIÉTÉ DES CONNEXIONS, PAR CHEMIN.
  ///
  ///   ════════════════════════════════════════════════════════════════════
  ///   CE QUE LA MESURE A ÉTABLI `[MESURÉ]` sur `sqflite_common_ffi`
  ///   ════════════════════════════════════════════════════════════════════
  ///
  ///   1. `openDatabase(<même chemin>)` rend **la MÊME instance** :
  ///      `identical(a, b) == true`. Il n'y a donc PAS deux connexions
  ///      indépendantes, même après deux appels distincts.
  ///   2. Cette instance est **unique même avec `readOnly: true`** :
  ///      `identical(a, baseOouverteEnReadOnly) == true`. **`readOnly` est
  ///      donc IGNORÉ** quand le chemin est déjà ouvert en écriture. C'est le
  ///      point le plus dangereux, et le plus contre-intuitif.
  ///   3. `close()` sur l'une **ferme la connexion partagée** :
  ///      `a.isOpen == false` après fermeture de `b`. Toute lecture ultérieure
  ///      échoue en `database_closed`.
  ///
  ///   ════════════════════════════════════════════════════════════════════
  ///   CONSÉQUENCE, ET CE QUI EST IMPLÉMENTÉ
  ///   ════════════════════════════════════════════════════════════════════
  ///
  ///   * Deux `DepotSqlite` sur le MÊME chemin partagent une seule connexion.
  ///     Fermer l'un casse l'autre. Chaque dépôt doit donc savoir qu'il partage
  ///     la connexion, et `fermer()` ne doit fermer qu'APRÈS le DERNIER
  ///     utilisateur.
  ///   * Le décompte est tenu dans une table **statique**, par chemin
  ///     normalisé : c'est le seul état qui traverse les instances.
  ///   * Un instantané (chemin DIFFÉRENT) est une connexion réellement
  ///     distincte `[MESURÉ]` : `identical(s1, s2) == true` entre deux
  ///     ouvertures du MÊME instantané, mais distincte de la base locale.
  ///
  ///   ⚠️ LIMITE ASSUMÉE, ET IL FAUT LA DIRE : ce décompte est **intra-processus**.
  ///      Il ne protège pas contre un AUTRE processus (autre instance de
  ///      l'application) écrivant le même fichier. Cette protection-là relève
  ///      du verrou de fichier de SQLite, pas de ce code. Aucune affirmation de
  ///      transaction inter-processus n'est donc faite ici.
  static final Map<String, int> _proprietairesParChemin = <String, int>{};

  /// ★ AUDIT §10 — VERROU COMMUN DE LA PROPRIÉTÉ DES CONNEXIONS.
  ///
  ///   DÉFAUT MESURÉ AVANT CORRECTION : `ouvrir()` testait `if (_db != null)`
  ///   AVANT son `await`, donc deux appels simultanés franchissaient tous deux
  ///   le garde et incrémentaient chacun le registre — mesure : 2 détenteurs
  ///   pour UNE seule instance ouverte. Le décompte ne revenait alors jamais à
  ///   0, donc la `close()` réelle n'était JAMAIS atteinte : fuite de
  ///   connexion, et à terme `database_closed` côté autres détenteurs.
  ///
  ///   Portée : process entier, comme le registre qu'il protège. C'est une
  ///   chaîne de `Future`s (aucun verrou récursif), sur le modèle exact de
  ///   `_chaineTransactions`, dont le mécanisme est déjà validé par R21 — il
  ///   n'est ni remplacé, ni modifié.
  ///
  ///   ⚠️ LIMITE ASSUMÉE : intra-processus. Aucune atomicité inter-processus
  ///   n'est affirmée ; celle-ci relève du verrou de fichier de SQLite.
  static Future<void> _chaineConnexions = Future<void>.value();

  /// Exécute [action] en excluant toute autre mutation de propriété.
  static Future<T> _sousVerrouConnexions<T>(Future<T> Function() action) {
    final Future<T> resultat =
        _chaineConnexions.then((_) => action());
    _chaineConnexions = resultat.then<void>(
      (_) {},
      onError: (Object _) {},
    );
    return resultat;
  }

  /// Chemin normalisé servant de clé de propriété.
  ///
  /// ★ AUDIT §10 — LE COMMENTAIRE ANNONÇAIT UNE NORMALISATION QUI N'EXISTAIT
  ///   PAS. Mesure AVANT correction `[MESURÉ]` :
  ///
  ///     chemin   = /tmp/x/x.db
  ///     variante = /tmp/x/./x.db      (le MÊME fichier)
  ///
  ///     ouvrir(reel)   → clé « reel »     : 1 détenteur
  ///     ouvrir(variante) → clé « reel »  : 1,  clé « variante » : 1
  ///     fermer(premier) → clé « reel »   : 0
  ///
  ///   Conséquence mesurée, et c'est le défaut grave : la clé « reel » tombant
  ///   à 0, `fermer()` exécutait la VRAIE `close()` alors que le second dépôt
  ///   se servait de la MÊME connexion. C'est exactement le `database_closed`
  ///   que la mesure du §C5 avait reproduit, atteint ici par une simple
  ///   différence d'écriture — et donc aussi atteignable en production, où
  ///   `OrganisationFichiers` et un chemin forcé peuvent différer.
  ///
  ///   La normalisation est volontairement CONSERVATRICE : elle résout `.` et
  ///   `..` et les séparateurs, sans exiger que le fichier existe (il peut
  ///   s'agir d'un instantané à créer) et sans suivre les liens symboliques
  ///   (`resolveSymbolicLinks`, qui échouerait sur un chemin inexistant).
  ///   `[DÉCLARÉ]` Deux chemins désignant le même fichier par un LIEN
  ///   SYMBOLIQUE resteraient donc deux clés distinctes : cette limite est
  ///   assumée et dite, elle n'est pas dissimulée.
  static String _clePropriete(String chemin) {
    if (chemin.isEmpty) return chemin;
    try {
      return p.normalize(p.absolute(chemin));
    } catch (_) {
      // Une normalisation impossible ne doit pas empêcher d'ouvrir : on
      // retombe sur le chemin brut, comportement d'avant, plutôt que lever.
      return chemin;
    }
  }

  /// Nombre de détenteurs connus de la connexion sur [chemin].
  @visibleForTesting
  static int proprietairesPourTest(String chemin) =>
      _proprietairesParChemin[_clePropriete(chemin)] ?? 0;

  // ══════════════════════════════════════════════════════════════════════════
  //  ★ AUDIT §10 (N3b) — PARTAGE COMPTÉ DES CONNEXIONS D'INSTANTANÉ
  // ══════════════════════════════════════════════════════════════════════════
  //
  //  DÉFAUT MESURÉ `[MESURÉ]`, sonde `_sonde_reopen_test.dart` :
  //
  //    openDatabase(f)              → poignée A
  //    A.close()                    → OK
  //    openDatabase(f, readOnly)    → poignée B, identical(A,B) == false
  //    B.rawQuery('…')              → RÉUSSIT
  //
  //  Donc, contrairement au registre de propriété du DÉPÔT (où sqflite rend
  //  la MÊME instance et `identical == true`), une connexion d'instantané
  //  rouverte après `close()` est une poignée NEUVE. Mesure complémentaire
  //  `[MESURÉ]`, sonde `_sonde_n3_test.dart` : deux `openDatabase` SIMULTANÉS
  //  sur le même fichier rendent, eux, la MÊME instance
  //  (`identical == true`), et `close()` de l'une casse l'autre
  //  (`DatabaseException(error database_closed)`).
  //
  //  C'est exactement le défaut N3b : deux `restaurerDepuisInstantane`
  //  concurrents sur le MÊME instantané ouvrent la même poignée partagée, et
  //  le premier `finally { source.close(); }` la ferme sous les pieds du
  //  second → `database_closed` à `:3675`.
  //
  //  ⚠️ CE REGISTRE NE COMPTE QUE LES CONNEXIONS D'INSTANTANÉ. Il est
  //     DÉLIBÉRÉMENT distinct de `_proprietairesParChemin`, qui compte les
  //     INSTANCES DE DÉPÔT. Mélanger les deux ferait croire qu'un dépôt détient
  //     un instantané, ce qui est faux (contrat C4) — et
  //     `proprietairesPourTest(instantane)` doit continuer de rendre 0.
  static final Map<String, _ConnexionInstantane> _instantanesPartages =
      <String, _ConnexionInstantane>{};

  // ★ AUDIT §1 (nouveau tour) — LE REGISTRE PARTAGÉ A BESOIN DE SON PROPRE
  //   VERROU, ET LA MESURE A MONTRÉ POURQUOI.
  //
  //   `[MESURÉ]` sonde à 8 ouvertures simultanées du MÊME instantané :
  //
  //      8 appels lancés sans attendre → parts du registre = 1
  //      instances distinctes rendues                    = 1   (bonne nouvelle)
  //
  //   Une seule entrée pour HUIT appelants : entre le `if (existante != null)`
  //   et l'affectation, il y a un `await factory.openDatabase(...)`. Les huit
  //   appelants lisent donc `null`, ouvrent (sqflite déduplique, d'où l'unique
  //   instance), puis chacun ÉCRASE l'entrée du précédent. Sept parts sont
  //   perdues.
  //
  //   Conséquence, et c'est le défaut grave : la PREMIÈRE fermeture voit
  //   `parts == 1`, retire l'entrée et ferme RÉELLEMENT la poignée, alors que
  //   sept autres appelants se croient encore détenteurs → `database_closed`.
  //
  //   Pourquoi le verrou par CIBLE ne suffisait pas — c'est le point soulevé à
  //   juste titre : `_serialiseParCible` est indexé par la base CIBLE. Deux
  //   restaurations visant deux bases DIFFÉRENTES depuis le MÊME instantané
  //   franchissent deux verrous distincts et se retrouvent simultanément ici.
  //   La protection doit donc être indexée par l'IDENTITÉ DE L'INSTANTANÉ,
  //   et non par la cible.
  //
  //   ⚠️ CE N'EST PAS UN VERROU GLOBAL : la chaîne est indexée par clé
  //      d'instantané normalisée. Deux instantanés distincts ne s'attendent
  //      jamais. C'est la protection minimale qui couvre le défaut mesuré.
  static final Map<String, Future<void>> _chainesInstantanes =
      <String, Future<void>>{};

  /// Sérialise [action] vis-à-vis de toute autre manipulation du registre de
  /// partage pour l'instantané [cle].
  ///
  /// Même forme que `_chaineTransactions`, `_sousVerrouConnexions` et
  /// `_serialiseParCible` : une chaîne de `Future`s, aucun verrou récursif.
  static Future<T> _sousVerrouInstantane<T>(
    String cle,
    Future<T> Function() action,
  ) {
    final precedente = _chainesInstantanes[cle] ?? Future<void>.value();
    final Future<T> resultat = precedente.then((_) => action());
    final maillon = resultat.then<void>((_) {}, onError: (Object _) {});
    _chainesInstantanes[cle] = maillon;
    maillon.whenComplete(() {
      if (identical(_chainesInstantanes[cle], maillon)) {
        _chainesInstantanes.remove(cle);
      }
    });
    return resultat;
  }

  /// Ouvre — ou rejoint — la connexion de lecture sur [chemin], en lecture
  /// seule, et incrémente son décompte de partage.
  ///
  /// L'appelant DOIT appeler [_fermerInstantanePartage] dans un `finally`.
  static Future<Database> _ouvrirInstantanePartage(
    DatabaseFactory factory,
    String chemin,
  ) {
    final cle = _clePropriete(chemin);
    return _sousVerrouInstantane(cle, () async {
      final existante = _instantanesPartages[cle];
      if (existante != null) {
        existante.parts++;
        return existante.db;
      }
      final db = await factory.openDatabase(
        chemin,
        options: OpenDatabaseOptions(readOnly: true),
      );
      _instantanesPartages[cle] = _ConnexionInstantane(db);
      return db;
    });
  }

  /// Libère une part sur [chemin] et ne ferme réellement la connexion qu'au
  /// DERNIER partant — symétrique exact de `_fermerSousVerrou` pour les
  /// dépôts.
  static Future<void> _fermerInstantanePartage(String chemin) {
    final cle = _clePropriete(chemin);
    return _sousVerrouInstantane(cle, () async {
      final entree = _instantanesPartages[cle];
      if (entree == null) return;
      entree.parts--;
      if (entree.parts > 0) return;
      _instantanesPartages.remove(cle);
      try {
        await entree.db.close();
      } catch (_) {
        // Une fermeture qui échoue ne doit pas masquer l'erreur d'origine : la
        // part est déjà rendue, l'entrée déjà retirée.
      }
    });
  }

  /// Nombre de parts ouvertes sur l'instantané [chemin]. Mesure directe du
  /// registre de partage, utilisée par les tests.
  @visibleForTesting
  static int partsInstantanePourTest(String chemin) =>
      _instantanesPartages[_clePropriete(chemin)]?.parts ?? 0;

  /// ★ AUDIT §1 (nouveau tour) — POINTS D'ENTRÉE DE MESURE DU PARTAGE.
  ///
  /// Exposer le registre ne suffit pas à MESURER sa sûreté : il faut pouvoir
  /// provoquer l'entrelacement. Ces deux wrappers appellent les fonctions
  /// RÉELLES (aucune logique dupliquée), ce qui permet de lancer plusieurs
  /// ouvertures sans les attendre entre elles.
  @visibleForTesting
  static Future<Database> ouvrirInstantanePourTest(
    String chemin,
  ) =>
      _ouvrirInstantanePartage(databaseFactory, chemin);

  @visibleForTesting
  static Future<void> fermerInstantanePourTest(String chemin) =>
      _fermerInstantanePartage(chemin);

  /// Poignée SQLite RÉELLE de ce dépôt, pour mesurer l'ISOLATION.
  ///
  /// ★ AUDIT §1 (nouveau tour) — « vérifier l'isolation réelle des connexions
  ///   en lecture seule vis-à-vis des connexions ouvertes en écriture ».
  ///   Cette question ne peut pas être tranchée sans comparer les IDENTITÉS
  ///   des poignées : un `readOnly` qui rendrait la poignée d'écriture serait
  ///   indétectable autrement. `[MESURÉ]` sur un même chemin, `readOnly` est
  ///   effectivement ignoré — la preuve doit donc porter sur l'identité.
  @visibleForTesting
  Database get poigneePourTest => _base;

  // ══════════════════════════════════════════════════════════════════════════
  //  ★ AUDIT §10 (N3a) — SÉRIALISATION EXPLICITE PAR CIBLE
  // ══════════════════════════════════════════════════════════════════════════
  //
  //  DÉFAUT MESURÉ `[MESURÉ]`, sonde `_sonde_n3a_test.dart`, deux INSTANCES
  //  de dépôt distinctes sur la MÊME cible et deux instantanés DISJOINTS :
  //
  //    R1 = OK      R2 = OK      chevaux finaux = [B1]   (un instantané ENTIER)
  //
  //  Aucun mélange n'est donc observé. MAIS la mesure dit aussi pourquoi :
  //  `_chaineTransactions` est un champ d'INSTANCE, et sqflite rend la MÊME
  //  poignée pour deux dépôts sur le même fichier — la sérialisation observée
  //  vient donc du `transaction()` INTERNE de sqflite, pas d'une décision de
  //  ce code. C'est une protection INCIDENTE, dépendante de l'implémentation
  //  d'un paquet tiers, et qui n'est écrite nulle part comme contrat.
  //
  //  `[DÉCIDÉ]` On ne s'appuie pas sur un comportement non contractuel. La
  //  chaîne ci-dessous est indexée par la clé de CIBLE (chemin normalisé) :
  //  deux opérations incompatibles sur la même cible sont SÉRIALISÉES, quel
  //  que soit le nombre d'instances de dépôt. Les dépôts distincts restent
  //  indépendants pour des cibles distinctes.
  static final Map<String, Future<void>> _chainesParCible =
      <String, Future<void>>{};

  /// Sérialise [action] vis-à-vis de toute autre opération déclarant la même
  /// [cible]. Même forme que [_sousVerrouConnexions] et que
  /// `_chaineTransactions` : une chaîne de `Future`s, aucun verrou récursif.
  static Future<T> _serialiseParCible<T>(
    String cible,
    Future<T> Function() action,
  ) {
    final cle = _clePropriete(cible);
    final precedente = _chainesParCible[cle] ?? Future<void>.value();
    final Future<T> resultat = precedente.then((_) => action());
    final maillon = resultat.then<void>((_) {}, onError: (Object _) {});
    _chainesParCible[cle] = maillon;
    // Ne pas laisser la table croître indéfiniment : le maillon est retiré
    // quand il est le dernier de sa cible. Une entrée retirée trop tôt ne
    // casserait rien (la chaîne repartirait de `value()`), mais laisser une
    // entrée par fichier consulté est une fuite mémoire lente.
    maillon.whenComplete(() {
      if (identical(_chainesParCible[cle], maillon)) {
        _chainesParCible.remove(cle);
      }
    });
    return resultat;
  }

  /// Vrai si au moins une opération est en cours sur [cible] (diagnostic).
  @visibleForTesting
  static bool cibleOccupeePourTest(String cible) =>
      _chainesParCible.containsKey(_clePropriete(cible));

  /// ★ AUDIT §10 (N3a) — POINT D'ENTRÉE DE MESURE DE LA SÉRIALISATION.
  ///
  /// POURQUOI CETTE SONDE EXISTE, ET CE QUE LA MESURE A IMPOSÉ DE RECONNAÎTRE :
  ///
  ///   Un test qui n'observe que l'EFFET d'une sérialisation — « pas de
  ///   mélange de données » — n'est PAS discriminant ici. Contre-épreuve
  ///   exécutée : en neutralisant `_serialiseParCible` en simple passe-plat,
  ///   le test N3a RESTE VERT, parce que le `transaction()` interne de sqflite
  ///   sérialise déjà deux écritures sur la même poignée. L'effet observé ne
  ///   prouve donc pas que la garantie vient de ce code.
  ///
  ///   Cette sonde expose le mécanisme lui-même, pour qu'il soit mesuré
  ///   directement : deux actions sur la MÊME cible ne se chevauchent jamais ;
  ///   deux actions sur des cibles DIFFÉRENTES se chevauchent, ce qui prouve
  ///   que la sérialisation est bien PAR CIBLE et non globale.
  @visibleForTesting
  static Future<T> serialiserPourTest<T>(
    String cible,
    Future<T> Function() action,
  ) =>
      _serialiseParCible(cible, action);

  @override
  Future<void> ouvrir() => _sousVerrouConnexions(_ouvrirSousVerrou);

  /// Ouverture réellement sérialisée. Voir [_sousVerrouConnexions].
  ///
  /// ★ AUDIT §10 — CE QUI A CHANGÉ, ET POURQUOI LE COMPTAGE EST MAINTENANT
  ///   PAR INSTANCE.
  ///
  ///   Le comptage d'avant était indexé par CHEMIN, ce qui supposait qu'un
  ///   même dépôt pouvait ouvrir deux fois et compter deux fois. Faux : après
  ///   le garde `if (_db != null) return;`, une SECONDE ouverture de la même
  ///   instance est un no-op. Le registre décrivait donc des « détenteurs »
  ///   qui n'existaient pas.
  ///
  ///   Le registre compte désormais les INSTANCES détenant réellement la
  ///   connexion, une seule fois chacune (`_compteDansLeRegistre`). Deux
  ///   dépôts sur le même fichier ⇒ 2 ; une seule instance ouverte deux fois ⇒
  ///   1. C'est la seule lecture qui rende `fermer()` sûr : on ne ferme
  ///   réellement qu'au dernier détenteur RÉEL.
  Future<void> _ouvrirSousVerrou() async {
    if (_db != null) return;
    final cle = _clePropriete(chemin);
    final base = await _factory.openDatabase(
      chemin,
      options: OpenDatabaseOptions(
        version: kVersionSchema,
        onConfigure: (db) async {
          // Clés étrangères : une participation ne peut pas référencer une
          // course inexistante. Cela protège la cohérence des références (§15).
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: (db, version) async {
          await _appliquerSchema(db);
        },
        onUpgrade: (db, ancienne, nouvelle) async {
          // La migration est ÉCRITE, jamais devinée (voir `migrerSchema`).
          await migrerSchema(db, ancienne, nouvelle);
        },
        // ★ ARB-46 (LOT 2, §3 de la consigne) — REFUS NON DESTRUCTIF D'UN
        //   DOWNGRADE. Ce rappel est la CORRECTION du défaut mesuré.
        //
        //   `[MESURÉ]` avant correction (preuve D2.a) : sans ce rappel,
        //   sqflite ne lève rien et réécrit `PRAGMA user_version` à 6 en
        //   laissant `meta.version_schema` à 7 — incohérence silencieuse.
        //
        //   `[MESURÉ]` avec ce rappel (preuves D1.b puis D2.b à D2.f) : lever
        //   ici annule la transaction d'ouverture de sqflite, donc `setVersion`
        //   n'est JAMAIS atteint. Conséquences mesurées, une par une :
        //     · `PRAGMA user_version` reste à sa valeur d'origine ;
        //     · `meta.version_schema` n'est pas touché ;
        //     · le CONTENU des tables est intact ;
        //     · l'intégrité structurelle est intacte ;
        //     · aucune écriture n'a eu lieu : le refus est non destructif.
        //
        //   ⚠️ CE N'EST PAS `onDatabaseDowngradeDelete` : on ne supprime ni ne
        //      recrée RIEN. Refuser est réversible ; supprimer ne l'est pas.
        //      Le LOT 1 measure déjà que `onDatabaseDowngradeDelete` n'est
        //      utilisé nulle part (§8.8-F1) ; ce rappel ne l'introduit pas.
        onDowngrade: (db, ancienne, nouvelle) async {
          throw StateError(
            'ouverture refusée : la base « ${p.basename(chemin)} » déclare le '
            'schéma v$ancienne, alors que cette application implémente '
            'v$nouvelle. Une base écrite par une version PLUS RÉCENTE n\'est '
            'ni rétrogradée ni supprimée : ses tables peuvent porter une '
            'sémantique que ce code ignore, et les réinterpréter produirait '
            'des résultats faux présentés comme valides. Aucune version n\'a '
            'été réécrite, aucune table n\'a été supprimée, aucune ligne n\'a '
            'été modifiée : la base et ses données sont intactes. Utilisez la '
            'version de l\'application qui a produit cette base.',
          );
        },

      ),
    );
    _db = base;
    if (!_compteDansLeRegistre) {
      _compteDansLeRegistre = true;
      _cleComptee = cle;
      _proprietairesParChemin[cle] = (_proprietairesParChemin[cle] ?? 0) + 1;
    }
    if (verbeux) {
      // ignore: avoid_print
      print('[DepotSqlite] ouvert: $chemin (schéma v$kVersionSchema, '
          '${_proprietairesParChemin[cle]} détenteur(s))');
    }
  }

  Future<void> _appliquerSchema(Database db) async {
    for (final instruction in kInstructionsCreation) {
      await db.execute(instruction);
    }
    // ★ É4-C §8.7 — « neuve v5 ≡ migrée v5 ».
    //
    //   Une base CRÉÉE par ce code doit porter exactement le même schéma qu'une
    //   base MIGRÉE depuis la v4. Sans cette boucle, une base neuve n'aurait
    //   aucune table `c56_*` alors que `meta.version_schema` annoncerait 5 :
    //   deux états différents pour une même version, ce qui est précisément le
    //   défaut que §8.7 interdit. La comparaison des deux états est mesurée par
    //   test (`e4c_migration_v4_v5_test.dart`, §8.7).
    //
    // ★ ARB-46 (LOT 2) — CE N'EST PLUS LE DDL v5 QUI EST APPLIQUÉ ICI, MAIS LE
    //   DDL v6. Et c'est le SEUL qui doit l'être.
    //
    //   ⚠️ DÉFAUT QUE CETTE SUBSTITUTION ÉVITE, ET QUI SERAIT SILENCIEUX :
    //      `kInstructionsCreationV6` est en `IF NOT EXISTS`. Appliquer la v5
    //      PUIS la v6 sur une base neuve laisserait donc les huit tables dans
    //      leur forme v5 — `cle_identite` NULLABLE et sans `UNIQUE` — puisque
    //      les `CREATE TABLE` de la v6 ne feraient rien : les tables
    //      existeraient déjà. La base annoncerait v6 en portant le schéma v5.
    //      Une base neuve n'a pas d'état antérieur à préserver : elle reçoit
    //      donc DIRECTEMENT l'état final, sans passage par la v5.
    //
    //   ⚠️ CONSÉQUENCE ASSUMÉE : les instructions v5 ne sont plus exécutées à
    //      la création. Elles restent la RÉFÉRENCE DE MIGRATION, utilisée par
    //      `migrerVersV5` pour construire une base v5 véritable — ce dont les
    //      preuves historiques du LOT 1 et les preuves v5 → v6 ont besoin.
    for (final instruction in kInstructionsCreationV6) {
      await db.execute(instruction);
    }
    final maintenant = DateTime.now().toUtc().toIso8601String();
    await db.insert('meta', <String, Object?>{
      'cle': 'version_schema',
      'valeur': '$kVersionSchema',
      'maj_le': maintenant,
    });
    await db.insert('meta', <String, Object?>{
      'cle': 'cree_le',
      'valeur': maintenant,
      'maj_le': maintenant,
    });
  }

  @override
  Future<void> fermer() => _sousVerrouConnexions(_fermerSousVerrou);

  /// Fermeture réellement sérialisée. Voir [_sousVerrouConnexions].
  ///
  /// ★ AUDIT §10 — « garantir une fermeture effective lorsque le dernier
  ///   propriétaire libère la connexion ».
  ///
  ///   Le drapeau `_compteDansLeRegistre` est ESSENTIEL ici : sans lui, un
  ///   `fermer()` répété décrémenterait un registre qu'il n'a pas lui-même
  ///   incrémenté, et ferait passer la clé sous zéro — donc ouvrirait la
  ///   porte à une `close()` prématurée chez un autre détenteur.
  ///
  ///   ⚠️ La clé décrémentée est `_cleComptee`, c'est-à-dire celle qui avait
  ///      été incrémentée à l'ouverture. Recalculer `_clePropriete(chemin)` ici
  ///      donnerait le même résultat aujourd'hui, mais découpler les deux
  ///      ferait qu'une future évolution de la normalisation déséquilibrerait
  ///      silencieusement le registre.
  Future<void> _fermerSousVerrou() async {
    final db = _db;
    _db = null;
    if (db == null) return;

    if (!_compteDansLeRegistre) {
      // Instance jamais comptée : on ne touche PAS au registre. Cas d'une
      // fermeture répétée, ou d'une fermeture après échec d'ouverture.
      await db.close();
      return;
    }
    _compteDansLeRegistre = false;
    final cle = _cleComptee.isNotEmpty ? _cleComptee : _clePropriete(chemin);
    _cleComptee = '';
    final restants = (_proprietairesParChemin[cle] ?? 1) - 1;
    if (restants <= 0) {
      _proprietairesParChemin.remove(cle);
      // ★ É4-B4 — FERMETURE RÉELLE SEULEMENT AU DERNIER DÉTENTEUR.
      //
      //   `[MESURÉ]` deux `openDatabase` sur le MÊME chemin rendent la MÊME
      //   instance, et `close()` la ferme pour tous. Fermer ici alors qu'un
      //   autre dépôt l'utilise encore provoquerait exactement le
      //   `database_closed` que la mesure a reproduit.
      await db.close();
    } else {
      _proprietairesParChemin[cle] = restants;
      // La connexion reste ouverte : un autre détenteur s'en sert.
    }
  }

  @override
  Future<int> versionSchema() async {
    final rows = await _executeur.query('meta',
        columns: <String>['valeur'], where: 'cle = ?', whereArgs: <Object?>['version_schema']);
    if (rows.isEmpty) return 0;
    return int.tryParse('${rows.first['valeur']}') ?? 0;
  }

  @override
  Future<T> transaction<T>(Future<T> Function() action) async {
    // ══════════════════════════════════════════════════════════════════════
    //  ★ R21 §2/§3 (A3) — CORRECTION DU DÉFAUT TRANSACTIONNEL MESURÉ
    // ══════════════════════════════════════════════════════════════════════
    //
    //  DÉFAUT MESURÉ (test/audit/r21_a3_transaction_concurrence_test.dart,
    //  T3b) : `if (_txn != null) return action();` faisait qu'une opération
    //  INDÉPENDANTE exécutée pendant qu'une transaction était ouverte était
    //  silencieusement fondue dans l'unité de travail de l'autre appelant.
    //  Elle se terminait SANS erreur, puis le rollback de l'autre annulait
    //  ses écritures. Le succès annoncé ne garantissait aucune persistance.
    //
    //  CAUSE STRUCTURELLE : la seule présence de `_txn != null` ne dit RIEN
    //  sur l'appartenance de l'appelant courant à cette transaction. Un champ
    //  d'instance ne peut pas porter une propriété qui appartient à une zone
    //  asynchrone.
    //
    //  CORRECTION — deux mécanismes, tous deux nécessaires :
    //
    //    1. VÉRITABLE IMBRICATION : reconnue par la ZONE (`_ZoneTxn`). Seule
    //       une opération qui s'exécute DANS l'action d'une transaction en
    //       cours est traitée comme imbriquée. Elle rejoint l'unité de travail
    //       parente — comportement conservé, et désormais EXPLICITE au lieu
    //       d'être déduit d'un champ global.
    //
    //    2. OPÉRATION INDÉPENDANTE : SÉRIALISÉE par `_chaineTransactions`.
    //       Elle attend la fin de l'unité de travail en cours, puis ouvre la
    //       sienne. Elle ne peut donc plus être absorbée, ni s'entrelacer.
    //
    //  POURQUOI PAS UN SAVEPOINT : un savepoint ne libère pas l'opération du
    //  rollback de la transaction parente. Il ne garantirait donc AUCUNE
    //  persistance indépendante — exactement ce que la consigne interdit de
    //  prétendre. La sérialisation est la seule réponse proportionnée.
    //
    //  PAS DE BLOCAGE D'INTERFACE : aucune attente ne porte sur une entrée
    //  utilisateur, un accès réseau ou un calcul long. L'attente est bornée à
    //  la durée d'une unité de travail SQLite, qui est locale et courte.
    //  PAS D'INTERBLOCAGE : l'attente est une simple chaîne de `Future`s
    //  (aucun verrou récursif) ; une transaction imbriquée ne passe jamais
    //  par cette attente.
    // ══════════════════════════════════════════════════════════════════════

    // ── Cas 1 : véritable imbrication → on rejoint l'unité de travail ──────
    final _ZoneTxn? courante = Zone.current[_cleZone] as _ZoneTxn?;
    if (courante != null) {
      return Zone.current.fork(zoneValues: <Object?, Object?>{
        _cleZone: _ZoneTxn(courante.executeur, courante.profondeur + 1),
      }).run(action);
    }

    // ── Cas 2 : opération indépendante → sérialisée ────────────────────────
    final Future<T> resultat = _chaineTransactions.then((_) async {
      // RELECTURE APRÈS L'ATTENTE : entre l'appel et l'exécution, l'unité
      // précédente s'est terminée. On n'hérite donc d'aucun contexte.
      final DatabaseExecutor? residuel =
          (Zone.current[_cleZone] as _ZoneTxn?)?.executeur;
      if (residuel != null) {
        // Ne peut survenir que si une zone a fui : on refuse plutôt que de
        // rattacher une opération indépendante à une transaction inconnue.
        throw StateError(
          'transaction() indépendante appelée depuis une zone '
          'transactionnelle : refusé (le contexte ne doit pas fuir)',
        );
      }
      return _base.transaction<T>((txn) async {
        // Le contexte est posé DANS la zone de l'action : toutes les
        // opérations qu'elle déclenche, y compris après un `await`, le voient.
        return Zone.current.fork(zoneValues: <Object?, Object?>{
          _cleZone: _ZoneTxn(txn, 1),
        }).run(action);
      });
    });

    // La chaîne ne doit jamais rester bloquée sur une erreur : on l'absorbe
    // pour la sérialisation, tout en la PROPAGEANT à l'appelant.
    _chaineTransactions = resultat.then<void>(
      (_) {},
      onError: (Object _) {},
    );

    return resultat;
  }

  // ------------------------------------------------------------------ chevaux

  @override
  Future<void> upsertCheval(IdentiteCheval identite, {String? nomAffichage}) async {
    final maintenant = DateTime.now().toUtc().toIso8601String();
    await _executeur.insert(
      'chevaux',
      <String, Object?>{
        'id': identite.id,
        'nom_normalise': identite.nomNormalise,
        'nom_affichage': nomAffichage ?? identite.nomNormalise,
        'niveau_identite': identite.niveau.name,
        'id_fournisseur': identite.idFournisseur,
        'annee_naissance': identite.anneeNaissance,
        'sexe': identite.sexe,
        'cree_le': maintenant,
        'maj_le': maintenant,
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  @override
  Future<void> ajouterAlias(String idCheval, String alias, String provenance) async {
    final maintenant = DateTime.now().toUtc().toIso8601String();
    await _executeur.insert(
      'chevaux_alias',
      <String, Object?>{
        'id_cheval': idCheval,
        'alias_normalise': normaliserNom(alias),
        'provenance': provenance,
        'cree_le': maintenant,
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  @override
  Future<List<Map<String, Object?>>> chevauxParNom(String nomNormalise) {
    return _executeur.query('chevaux',
        where: 'nom_normalise = ?', whereArgs: <Object?>[nomNormalise]);
  }

  @override
  Future<int> compterChevaux() async => _compter('chevaux');

  // -------------------------------------------------------- entités nommées

  @override
  Future<String> upsertEntiteNommee({
    required String role,
    required String nom,
  }) async {
    final id = cleEntiteNommee(role: role, nom: nom);
    final maintenant = DateTime.now().toUtc().toIso8601String();
    await _executeur.insert(
      'entites_nommees',
      <String, Object?>{
        'id': id,
        'role': role,
        'nom_normalise': normaliserNom(nom),
        'nom_affichage': nom,
        'cree_le': maintenant,
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
    return id;
  }

  @override
  Future<int> compterEntites() async => _compter('entites_nommees');

  // --------------------------------------------------------------------- ELO

  @override
  Future<void> upsertElo(LigneElo ligne) async {
    final maintenant = DateTime.now().toUtc().toIso8601String();
    final valeurs = <String, Object?>{
      'id': ligne.cle,
      'nom_origine': ligne.nomOrigine,
      'nom_normalise': normaliserNom(ligne.nomOrigine),
      'discipline': ligne.discipline,
      'rating': ligne.rating,
      'nb': ligne.nb,
      'var': ligne.var_,
      'id_cheval': ligne.idCheval,
      'cree_le': maintenant,
      'maj_le': maintenant,
    };
    // Remplacement de la valeur courante, la ligne garde sa clé d'origine :
    // aucune valeur n'est moyennée, additionnée ni fusionnée (D-24).
    await _executeur.insert('elo_ratings', valeurs,
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<LigneElo?> lireElo(String cle) async {
    final rows = await _base
        .query('elo_ratings', where: 'id = ?', whereArgs: <Object?>[cle], limit: 1);
    if (rows.isEmpty) return null;
    return _eloDepuisLigne(rows.first);
  }

  /// Supprime un rating par sa clé.
  ///
  /// Existe pour que la suppression volontaire soit une **opération du dépôt**
  /// et non un `DELETE` improvisé ailleurs. Aucun code de production ne
  /// supprime de rating : D-20 l'interdit. Cette méthode sert à rendre
  /// testable l'état « base légitimement vide », qui doit être distingué
  /// d'une migration à faire — c'est le cœur de la bascule.
  Future<void> supprimerEloPourTest(String cle) async {
    await _executeur.delete('elo_ratings', where: 'id = ?', whereArgs: <Object?>[cle]);
  }

  @override
  Future<List<LigneElo>> tousLesElo() async {
    final rows = await _executeur.query('elo_ratings', orderBy: 'id ASC');
    return rows.map(_eloDepuisLigne).toList(growable: false);
  }

  LigneElo _eloDepuisLigne(Map<String, Object?> r) => LigneElo(
        cle: '${r['id']}',
        nomOrigine: '${r['nom_origine']}',
        discipline: '${r['discipline']}',
        // Lecture en double sans arrondi : la valeur doit être identique.
        rating: (r['rating'] as num).toDouble(),
        nb: (r['nb'] as num).toInt(),
        var_: (r['var'] as num).toDouble(),
        idCheval: r['id_cheval'] as String?,
      );

  @override
  Future<int> compterElo() async => _compter('elo_ratings');

  /// Note du rating d'une clé, ou `null` si la clé est absente.
  ///
  /// Réservé aux contrôles de non-régression : permet de vérifier une valeur
  /// précise sans charger toute la table.
  @visibleForTesting
  Future<double?> tireEloPourTest(String cle) async {
    final rows = await _base.query('elo_ratings',
        columns: <String>['rating'], where: 'id = ?', whereArgs: <Object?>[cle]);
    if (rows.isEmpty) return null;
    return (rows.first['rating'] as num).toDouble();
  }

  @override
  Future<void> upsertEloEnLot(List<LigneElo> lignes) async {
    if (lignes.isEmpty) return;
    final maintenant = DateTime.now().toUtc().toIso8601String();
    // Découpage en paquets : chaque paquet reste très en dessous des limites de
    // variables liées d'une instruction SQLite (999 par défaut), tout en
    // évitant 9 001 allers-retours.
    const int taillePaquet = 100;
    for (var debut = 0; debut < lignes.length; debut += taillePaquet) {
      final fin = (debut + taillePaquet).clamp(0, lignes.length);
      final paquet = lignes.sublist(debut, fin);
      final valeurs = <Object?>[];
      final marques = <String>[];
      for (final l in paquet) {
        marques.add('(?,?,?,?,?,?,?,?,?,?)');
        valeurs
          ..add(l.cle)
          ..add(l.nomOrigine)
          ..add(normaliserNom(l.nomOrigine))
          ..add(l.discipline)
          ..add(l.rating)
          ..add(l.nb)
          ..add(l.var_)
          ..add(l.idCheval)
          ..add(maintenant)
          ..add(maintenant);
      }
      await _executeur.rawInsert(
        'INSERT OR REPLACE INTO elo_ratings '
        '(id, nom_origine, nom_normalise, discipline, rating, nb, var, '
        'id_cheval, cree_le, maj_le) VALUES ${marques.join(",")}',
        valeurs,
      );
    }
  }

  @override
  Future<Map<String, LigneElo>> lireEloEnLot(List<String> cles) async {
    final resultat = <String, LigneElo>{};
    if (cles.isEmpty) return resultat;
    const int taillePaquet = 400;
    for (var debut = 0; debut < cles.length; debut += taillePaquet) {
      final fin = (debut + taillePaquet).clamp(0, cles.length);
      final paquet = cles.sublist(debut, fin);
      final marques = List<String>.filled(paquet.length, '?').join(',');
      final rows = await _executeur.rawQuery(
        'SELECT * FROM elo_ratings WHERE id IN ($marques)',
        paquet,
      );
      for (final r in rows) {
        final ligne = _eloDepuisLigne(r);
        resultat[ligne.cle] = ligne;
      }
    }
    return resultat;
  }

  @override
  Future<void> ecrireEtatElo(String cle, String valeur) async {
    final maintenant = DateTime.now().toUtc().toIso8601String();
    await _executeur.insert(
      'elo_etats',
      <String, Object?>{'cle': cle, 'valeur': valeur, 'maj_le': maintenant},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // ------------------------------------------------------ performances (§8/§9)

  static Map<String, Object?> _lignePerformance(
    PerformanceStockee p,
    String maintenant,
  ) =>
      <String, Object?>{
        'id': p.id,
        'id_cheval': p.idCheval,
        'nom_cheval_brut': p.nomChevalBrut,
        'discipline': p.discipline,
        'date_perf': p.datePerf,
        'hippodrome': p.hippodrome,
        'place': p.place,
        'reduction_km': p.reductionKm,
        'gains': p.gains,
        'distance': p.distanceMetres,
        'etat_terrain': p.etatTerrain,
        'musique': p.musique,
        'source': p.source,
        'charge_brute': p.chargeBrute,
        'cree_le': maintenant,
      };

  @override
  /// Écriture d'une performance : ACTUALISATION CIBLÉE, jamais remplacement
  /// intégral.
  ///
  /// ═══════════════════════════════════════════════════════════════════════
  ///  DÉFAUT RÉEL CORRIGÉ ICI, ET SA MESURE
  ///
  ///  La première version utilisait `ConflictAlgorithm.replace`. Mesure sur le
  ///  moteur SQLite réel : une republication **partielle** (le PMU ne renvoie
  ///  que la place corrigée, sans gains ni musique) a produit
  ///  `{id:A, nom:X, place:1, gains:null, musique:null}` — les deux champs
  ///  authentiques déjà connus ont été EFFACÉS.
  ///
  ///  Autre conséquence de `replace`, moins visible et plus grave : `REPLACE`
  ///  exécute en réalité un DELETE puis un INSERT. Toute ligne d'une autre
  ///  table qui référencerait cette performance par clé étrangère verrait sa
  ///  référence supprimée ou mise à NULL selon la clause `ON DELETE`.
  ///  Remplacer une ligne n'est donc jamais une opération neutre.
  ///
  ///  CONSÉQUENCE DES DEUX EXIGENCES DU MANDAT :
  ///    • « une réponse PMU incomplète ne doit pas dégrader les connaissances
  ///      déjà acquises » → on n'écrit QUE les champs réellement publiés ;
  ///    • « ne pas perdre la traçabilité des anciennes valeurs » → l'ancienne
  ///      valeur est conservée dans le journal avant d'être corrigée.
  ///
  ///  Aucune donnée n'est devinée : un champ non publié laisse la valeur
  ///  existante intacte, il ne l'écrase pas par NULL.
  /// ═══════════════════════════════════════════════════════════════════════
  @override
  Future<bool> insererPerformance(PerformanceStockee performance) async {
    final maintenant = DateTime.now().toUtc().toIso8601String();
    final ligne = _lignePerformance(performance, maintenant);

    // Champs réellement publiés : tout sauf la clé et l'horodatage d'écriture.
    final aEcrire = <String, Object?>{
      for (final e in ligne.entries)
        if (e.key != 'id' && e.key != 'cree_le' && e.value != null)
          e.key: e.value,
    };

    final existante = await _executeur.query(
      'performances',
      where: 'id = ?',
      whereArgs: <Object?>[performance.id],
      limit: 1,
    );

    if (existante.isEmpty) {
      // Première connaissance de cette participation : insertion complète.
      final id = await _executeur.insert(
        'performances',
        ligne,
        conflictAlgorithm: ConflictAlgorithm.abort,
      );
      return id > 0;
    }

    final avant = existante.first;

    // Y a-t-il réellement quelque chose à corriger ? Si tous les champs
    // publiés sont déjà identiques, on n'écrit RIEN : c'est la détection du
    // « changement utile » exigée par le mandat, et cela évite une écriture
    // disque par rejeu.
    var changeUtile = false;
    aEcrire.forEach((k, v) {
      if (avant[k] != v) changeUtile = true;
    });
    if (!changeUtile) return false;

    // Traçabilité : on note les ANCIENNES valeurs des champs effectivement
    // corrigés, avant de les remplacer. Une correction officielle cesse ainsi
    // d'être une perte silencieuse d'information.
    final anciennes = <String, Object?>{
      for (final k in aEcrire.keys) k: avant[k],
    };
    try {
      await journaliser(
        operation: 'performance_corrigee',
        etape: performance.id,
        statut: 'correction_officielle',
        detail: '{"avant":${_jsonSur(anciennes)},"apres":${_jsonSur(aEcrire)}}',
      );
    } catch (e) {
      // Un journal indisponible ne doit pas empêcher l'enregistrement de la
      // correction officielle : on continue, le défaut est tracé.
      if (kDebugMode) debugPrint('[DepotSqlite] journal correction : $e');
    }

    await _executeur.update(
      'performances',
      aEcrire,
      where: 'id = ?',
      whereArgs: <Object?>[performance.id],
    );
    return true;
  }

  /// Sérialise une petite map en JSON sans dépendre de `dart:convert` dans
  /// l'adaptateur : les valeurs sont des scalaires SQLite.
  static String _jsonSur(Map<String, Object?> m) {
    final parties = m.entries.map((e) {
      final v = e.value;
      final val = v == null ? 'null' : (v is num ? '$v' : '"$v"');
      return '"${e.key}":$val';
    });
    return '{${parties.join(",")}}';
  }

  /// Colonnes d'une performance qui peuvent être mises à jour.
  ///
  /// `id` est la clé (jamais mise à jour) et `cree_le` la trace d'écriture ;
  /// tout le reste est une donnée publiée, donc susceptible d'être corrigée.
  static const List<String> _colonnesPerfMaj = <String>[
    'id_cheval',
    'nom_cheval_brut',
    'discipline',
    'date_perf',
    'hippodrome',
    'place',
    'reduction_km',
    'gains',
    'distance',
    'etat_terrain',
    'musique',
    'source',
    'charge_brute',
  ];

  @override
  Future<int> insererPerformancesEnLot(
    List<PerformanceStockee> performances,
  ) async {
    if (performances.isEmpty) return 0;

    final maintenant = DateTime.now().toUtc().toIso8601String();
    final avant = await compterPerformances();

    // ══════════════════════════════════════════════════════════════════════
    //  UPSERT CIBLÉ, DANS UNE SEULE TRANSACTION
    //
    //  Deux défauts réels sont corrigés ici, tous deux MESURÉS :
    //
    //  ① `ConflictAlgorithm.replace` faisait un DELETE+INSERT : une
    //     republication partielle effaçait les champs authentiques non
    //     republiés (mesure : gains 12500 → null, musique effacée).
    //
    //  ② Une boucle d'écritures unitaires NON transactionnelles (version
    //     intermédiaire) laissait la base dans un état PARTIEL observable
    //     pendant l'écriture : mesure 69 → 9 lignes visibles en cours de lot.
    //     Un lot doit être atomique.
    //
    //  `ON CONFLICT(id) DO UPDATE SET c = COALESCE(excluded.c, performances.c)`
    //  donne exactement la sémantique exigée :
    //    • la ligne n'est JAMAIS supprimée (aucun DELETE, donc aucune
    //      référence orpheline possible) ;
    //    • un champ NON publié (NULL côté source) laisse la valeur existante
    //      intacte, au lieu de l'écraser ;
    //    • un champ publié et différent est corrigé.
    // ══════════════════════════════════════════════════════════════════════
    final affectations = _colonnesPerfMaj
        .map((c) => '$c = COALESCE(excluded.$c, performances.$c)')
        .join(', ');

    final placeholders =
        List<String>.filled(_colonnesPerfMaj.length + 2, '?').join(', ');
    final colonnes = <String>['id', ..._colonnesPerfMaj, 'cree_le'].join(', ');

    final sql = 'INSERT INTO performances ($colonnes) '
        'VALUES ($placeholders) '
        'ON CONFLICT(id) DO UPDATE SET $affectations';

    // `transaction(action)` du dépôt encapsule l'unité de travail ; le batch
    // est celui de l'exécuteur courant, donc il participe à cette transaction.
    await transaction(() async {
      final batch = _executeur.batch();
      for (final p in performances) {
        final ligne = _lignePerformance(p, maintenant);
        batch.rawInsert(sql, <Object?>[
          ligne['id'],
          for (final c in _colonnesPerfMaj) ligne[c],
          ligne['cree_le'],
        ]);
      }
      await batch.commit(noResult: true);
    });

    final apres = await compterPerformances();
    final crees = apres - avant;
    return crees < 0 ? 0 : crees;
  }

  static PerformanceStockee _performanceDepuisLigne(
    Map<String, Object?> r,
  ) =>
      PerformanceStockee(
        id: '${r['id']}',
        idCheval: r['id_cheval'] as String?,
        nomChevalBrut: '${r['nom_cheval_brut']}',
        discipline: r['discipline'] as String?,
        datePerf: r['date_perf'] as String?,
        hippodrome: r['hippodrome'] as String?,
        place: (r['place'] as num?)?.toInt(),
        reductionKm: (r['reduction_km'] as num?)?.toDouble(),
        gains: (r['gains'] as num?)?.toDouble(),
        distanceMetres: (r['distance'] as num?)?.toInt(),
        etatTerrain: r['etat_terrain'] as String?,
        musique: r['musique'] as String?,
        source: '${r['source']}',
        chargeBrute: r['charge_brute'] as String?,
      );

  @override
  Future<List<PerformanceStockee>> performancesDuCheval(
    String idCheval, {
    int limite = 20,
  }) async {
    final rows = await _executeur.query(
      'performances',
      where: 'id_cheval = ?',
      whereArgs: <Object?>[idCheval],
      // Tri décroissant sur la date : les critères exploitent les courses les
      // plus récentes d'abord (§9). `date_perf` est ISO-8601, donc l'ordre
      // lexicographique est l'ordre chronologique.
      orderBy: 'date_perf DESC',
      limit: limite,
    );
    return rows.map(_performanceDepuisLigne).toList(growable: false);
  }

  @override
  Future<List<PerformanceStockee>> performancesParNom(
    String nomBrut, {
    int limite = 20,
  }) async {
    // ⚠️ §7 : le nom n'est PAS une preuve d'identité. On interroge sur le nom
    // BRUT exact, pas sur `nom_normalise` : deux graphies différentes du même
    // cheval ne sont pas fusionnées ici, et deux chevaux homonymes ne le sont
    // pas davantage. Le regroupement relève de la consolidation, pas de cette
    // lecture.
    final rows = await _executeur.query(
      'performances',
      where: 'nom_cheval_brut = ?',
      whereArgs: <Object?>[nomBrut],
      orderBy: 'date_perf DESC',
      limit: limite,
    );
    return rows.map(_performanceDepuisLigne).toList(growable: false);
  }

  @override
  Future<bool> enregistrerObservation({
    required String type,
    String? idCourse,
    String? idCheval,
    required String contenu,
    required String source,
  }) async {
    final maintenant = DateTime.now().toUtc().toIso8601String();
    // Empreinte = identité de CONTENU. Réenregistrer la même composition
    // n'ajoute donc pas de ligne : la contrainte UNIQUE(empreinte) et
    // `ignore` rendent l'opération idempotente. On n'utilise PAS `replace`
    // ici : une observation est un fait daté, on ne réécrit pas un fait.
    final empreinte = empreinteValeur(<String, Object?>{
      'type': type,
      'id_course': idCourse,
      'id_cheval': idCheval,
      'contenu': contenu,
    });
    final id = await _executeur.insert(
      'observations',
      <String, Object?>{
        'id': empreinte.substring(0, 32),
        'type': type,
        'id_course': idCourse,
        'id_cheval': idCheval,
        'horodatage': maintenant,
        'contenu': contenu,
        'empreinte': empreinte,
        'source': source,
        'cree_le': maintenant,
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
    return id > 0;
  }

  @override
  Future<String?> chargerObservation({
    required String type,
    String? idCourse,
  }) async {
    final rows = await _executeur.query(
      'observations',
      columns: <String>['contenu'],
      where: idCourse == null ? 'type = ?' : 'type = ? AND id_course = ?',
      whereArgs: idCourse == null ? <Object?>[type] : <Object?>[type, idCourse],
      // La plus récente d'abord : une composition republiée plus tard prime,
      // sans que l'ancienne soit effacée (traçabilité conservée).
      orderBy: 'horodatage DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final v = rows.first['contenu'];
    return v is String ? v : null;
  }

  @override
  Future<List<String>> chargerObservationsParType(String type) async {
    final rows = await _executeur.query(
      'observations',
      columns: <String>['contenu'],
      where: 'type = ?',
      whereArgs: <Object?>[type],
      orderBy: 'horodatage DESC',
    );
    if (rows.isEmpty) return const <String>[];
    return <String>[
      for (final Map<String, Object?> r in rows)
        if (r['contenu'] is String) r['contenu']! as String,
    ];
  }

  @override
  Future<List<String>> chargerObservationsParCheval({
    required String type,
    required String idCheval,
  }) async {
    if (idCheval.trim().isEmpty) return const <String>[];
    final rows = await _executeur.query(
      'observations',
      columns: <String>['contenu'],
      // ⚠️ Lecture par IDENTITÉ DE CHEVAL, pas par clé de course reconstruite.
      //    C'est la colonne prévue au schéma depuis l'origine ; l'index
      //    `idx_obs_course` couvre `id_course`, la recherche par `id_cheval`
      //    reste un scan filtré sur `type`, ce qui est acceptable : le volume
      //    d'observations d'un type donné reste borné par le nombre de courses.
      where: 'type = ? AND id_cheval = ?',
      whereArgs: <Object?>[type, idCheval.trim()],
      orderBy: 'horodatage DESC',
    );
    if (rows.isEmpty) return const <String>[];
    return <String>[
      for (final Map<String, Object?> r in rows)
        if (r['contenu'] is String) r['contenu']! as String,
    ];
  }

  @override
  Future<int> compterPerformances() async {
    final rows = await _executeur
        .rawQuery('SELECT COUNT(*) AS n FROM performances');
    return (rows.first['n'] as num).toInt();
  }

  // ---------------------------------------------------------------- courses
  //
  //  ★ DÉFAUT COMBLÉ — la table `courses` existait dans le schéma v2 mais
  //    n'avait AUCUN écrivain ni AUCUN lecteur dans l'interface du dépôt.
  //    Aucune course n'était donc jamais conservée, et `pronostics.cle_course`
  //    ne pouvait désigner aucune ligne réelle.
  //
  //  La clé primaire est le mécanisme VALIDÉ `Identifiants.cleCourse` — le même
  //  que `pronostics.cle_course`. Les deux tables partagent donc réellement le
  //  même espace de clés.

  @override
  Future<bool> upsertCourse({
    required String id,
    required String dateCourse,
    required int reunion,
    required int course,
    required String source,
    String hippodrome = '',
    String? libelle,
    String? discipline,
    int? distance,
    String? categorie,
    String? etatTerrain,
    String? typePiste,
    int? nbParticipants,
    String? arrivee,
    String statut = 'connue',
    String? chargeBrute,
    String? empreinteSource,
  }) async {
    final maintenant = DateTime.now().toUtc().toIso8601String();
    // ★ Identité VALIDÉE : `date + réunion + course`, SANS hippodrome.
    //   C'est elle qui décide « est-ce la même course ? ». `id` (qui inclut
    //   l'hippodrome) reste la clé technique, mais une course déjà présente
    //   sous une AUTRE graphie d'hippodrome est retrouvée par cette clé.
    final String identite = cleCourseIdentite(
      dateCourse: dateCourse,
      reunion: reunion,
      course: course,
    );

    // ── 1. La course est-elle déjà connue SOUS CETTE IDENTITÉ ?
    //
    //  ★ DEUX RECHERCHES, DANS CET ORDRE, ET LA SECONDE EST LA VRAIE GARANTIE.
    //
    //  (1) par `cle_identite` — rapide, couvre tout ce qui a été écrit depuis
    //      la v3 ;
    //  (2) par l'IDENTITÉ NATURELLE `(date_course, reunion, course)` — couvre
    //      les lignes ANTÉRIEURES à la v3, dont `cle_identite` est NULL.
    //
    //  DÉFAUT MESURÉ. Ne faire que (1) laissait une faille : une ligne ancienne
    //  (cle_identite NULL) n'était pas retrouvée, donc une SECONDE ligne était
    //  insérée pour la même course dès que la graphie d'hippodrome changeait.
    //  La table porte désormais un index UNIQUE sur l'identité naturelle, donc
    //  cette seconde insertion échouerait — l'upsert doit donc la retrouver
    //  AVANT d'insérer, sinon il lèverait une exception au lieu de fusionner.
    //
    //  ⚠️ AUCUNE RECOMPUTATION RÉTROACTIVE : la ligne ancienne n'est pas
    //     réécrite pour « corriger » son `id`. On réutilise son `id` tel quel et
    //     on renseigne seulement `cle_identite`, qui est une colonne de
    //     rapprochement, pas une identité.
    final List<Map<String, Object?>> dejaLa = await _executeur.query(
      'courses',
      columns: <String>['id', 'cle_identite'],
      where: 'date_course = ? AND reunion = ? AND course = ?',
      whereArgs: <Object?>[dateCourse.trim(), reunion, course],
      limit: 1,
    );
    final String idReel =
        dejaLa.isEmpty ? id : (dejaLa.first['id'] as String? ?? id);

    final int idLigne = await _executeur.insert(
      'courses',
      <String, Object?>{
        'id': idReel,
        'cle_identite': identite,
        'date_course': dateCourse.trim(),
        'reunion': reunion,
        'course': course,
        'hippodrome': hippodrome.trim().toUpperCase(),
        'libelle': libelle,
        'discipline': discipline,
        'distance': distance,
        'categorie': categorie,
        'etat_terrain': etatTerrain,
        'type_piste': typePiste,
        'nb_participants': nbParticipants,
        'arrivee': arrivee,
        'statut': statut,
        'source': source,
        'charge_brute': chargeBrute,
        'empreinte_source': empreinteSource,
        'cree_le': maintenant,
        'maj_le': maintenant,
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
    if (idLigne == 0) {
      // La course existait : mise à jour des champs variables uniquement.
      // `cree_le` est PRÉSERVÉ — il dit quand la course a été vue la 1re fois.
      //
      // ★ DÉFAUT MESURÉ ET CORRIGÉ — PERTE DE DONNÉES.
      //   La version précédente écrasait `arrivee`, `hippodrome`, `distance`,
      //   `discipline`, `categorie`, `etat_terrain`, `type_piste` et
      //   `nb_participants` par `null` dès qu'un second producteur ne les
      //   fournissait pas. Mesuré : un producteur de corpus (qui ne publie pas
      //   d'arrivée) effaçait l'arrivée officielle déjà conservée par le
      //   producteur de programme.
      //
      //   RÈGLE APPLIQUÉE : on n'écrase JAMAIS une valeur connue par une
      //   absence. Une valeur `null` signifie « cette source ne le publie
      //   pas », et non « la valeur n'existe pas ». Seule une valeur
      //   effectivement fournie remplace l'ancienne.
      final Map<String, Object?> champs = <String, Object?>{
        'statut': statut,
        'source': source,
        'cle_identite': identite,
        'maj_le': maintenant,
      };
      void siConnu(String cle, Object? nouvelle) {
        if (nouvelle != null && '$nouvelle'.trim().isNotEmpty) {
          champs[cle] = nouvelle;
        }
      }

      siConnu('hippodrome', hippodrome);
      siConnu('libelle', libelle);
      siConnu('discipline', discipline);
      siConnu('distance', distance);
      siConnu('categorie', categorie);
      siConnu('etat_terrain', etatTerrain);
      siConnu('type_piste', typePiste);
      siConnu('nb_participants', nbParticipants);
      siConnu('arrivee', arrivee);
      siConnu('charge_brute', chargeBrute);
      siConnu('empreinte_source', empreinteSource);

      // `hippodrome` est normalisé quand il est fourni (voir siConnu).
      if (champs.containsKey('hippodrome')) {
        champs['hippodrome'] = hippodrome.trim().toUpperCase();
      }

      await _executeur.update(
        'courses',
        champs,
        where: 'id = ?',
        whereArgs: <Object?>[idReel],
      );
      return false;
    }
    return true;
  }

  @override
  Future<Map<String, Object?>?> chargerCourseParCle(String id) async {
    if (id.trim().isEmpty) return null;
    final rows = await _executeur.query('courses',
        where: 'id = ?', whereArgs: <Object?>[id.trim()], limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  @override
  Future<List<Map<String, Object?>>> chargerCoursesParDate(
      String dateCourse) async {
    if (dateCourse.trim().isEmpty) return const <Map<String, Object?>>[];
    return _executeur.query(
      'courses',
      where: 'date_course = ?',
      whereArgs: <Object?>[dateCourse.trim()],
      orderBy: 'reunion ASC, course ASC',
    );
  }

  @override
  Future<int> compterCourses() async => _compter('courses');

  // ---------------------------------------------------------------- rapports

  @override
  Future<bool> insererRapport(RapportStocke rapport) async {
    final maintenant = DateTime.now().toUtc().toIso8601String();
    // `INSERT OR IGNORE` sur une empreinte UNIQUE : une seconde insertion du
    // même contenu est un no-op. C'est l'idempotence exigée par §14.
    final id = await _executeur.insert(
      'rapports',
      <String, Object?>{
        'id': rapport.empreinte,
        'date_rapport': rapport.dateRapport,
        'empreinte': rapport.empreinte,
        'schema_version': rapport.schemaVersion,
        'contenu': rapport.contenu,
        'contenu_normalise': rapport.contenuNormalise,
        'taille_origine': rapport.tailleOrigine,
        'cree_le': maintenant,
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
    return id != 0;
  }

  @override
  Future<void> ajouterCopieRapport(CopieRapport copie) async {
    final maintenant = DateTime.now().toUtc().toIso8601String();
    await _executeur.insert(
      'rapports_sources',
      <String, Object?>{
        'empreinte': copie.empreinte,
        'source': copie.source,
        'position': copie.position,
        'chemin': copie.chemin,
        'cree_le': maintenant,
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  @override
  Future<List<RapportStocke>> tousLesRapports() async {
    final rows = await _executeur.query('rapports', orderBy: 'date_rapport ASC, id ASC');
    return rows
        .map((r) => RapportStocke(
              empreinte: '${r['empreinte']}',
              dateRapport: '${r['date_rapport']}',
              contenu: '${r['contenu']}',
              contenuNormalise: '${r['contenu_normalise']}',
              tailleOrigine: (r['taille_origine'] as num).toInt(),
              schemaVersion: (r['schema_version'] as num).toInt(),
            ))
        .toList(growable: false);
  }

  @override
  Future<int> compterRapports() async => _compter('rapports');

  @override
  Future<int> compterCopiesRapport() async => _compter('rapports_sources');

  @override
  Future<List<CopieRapport>> copiesDuRapport(String empreinte) async {
    final rows = await _executeur.query('rapports_sources',
        where: 'empreinte = ?', whereArgs: <Object?>[empreinte]);
    return rows
        .map((r) => CopieRapport(
              empreinte: '${r['empreinte']}',
              source: '${r['source']}',
              position: (r['position'] as num).toInt(),
              chemin: r['chemin'] as String?,
            ))
        .toList(growable: false);
  }

  // ---------------------------------------------------------------- bilans

  @override
  Future<bool> insererBilan(BilanStocke bilan) async {
    final maintenant = DateTime.now().toUtc().toIso8601String();
    // `INSERT OR IGNORE` sur `empreinte` UNIQUE : rejouer une migration ne
    // duplique aucun bilan (§14, idempotence).
    final id = await _executeur.insert(
      'bilans',
      <String, Object?>{
        'id': bilan.id,
        'type': bilan.type,
        'periode_debut': bilan.periodeDebut,
        'periode_fin': bilan.periodeFin,
        'annee': bilan.annee,
        'mois': bilan.mois,
        'semaine': bilan.semaine,
        'contenu': bilan.contenu,
        'empreinte': bilan.empreinte,
        'schema_version': bilan.schemaVersion,
        'cree_le': maintenant,
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
    return id != 0;
  }

  @override
  Future<void> ajouterReferenceBilan(
    ReferenceRapport reference,
    String idBilan,
  ) async {
    // La clé primaire (id_bilan, role, ordre) conserve ordre ET multiplicité.
    // `empreinte` pointe une version EXACTE du rapport (§13).
    await _executeur.insert(
      'bilans_references',
      <String, Object?>{
        'id_bilan': idBilan,
        'role': reference.role,
        'empreinte': reference.empreinte,
        'ordre': reference.ordre,
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  @override
  Future<List<BilanStocke>> tousLesBilans({String? type}) async {
    final rows = await _executeur.query(
      'bilans',
      where: type == null ? null : 'type = ?',
      whereArgs: type == null ? null : <Object?>[type],
      orderBy: 'periode_debut ASC, id ASC',
    );
    final resultats = <BilanStocke>[];
    for (final r in rows) {
      final id = '${r['id']}';
      final refs = await _executeur.query('bilans_references',
          where: 'id_bilan = ?', whereArgs: <Object?>[id], orderBy: 'ordre ASC');
      resultats.add(BilanStocke(
        id: id,
        type: '${r['type']}',
        contenu: '${r['contenu']}',
        empreinte: '${r['empreinte']}',
        schemaVersion: (r['schema_version'] as num).toInt(),
        periodeDebut: r['periode_debut'] as String?,
        periodeFin: r['periode_fin'] as String?,
        annee: (r['annee'] as num?)?.toInt(),
        mois: (r['mois'] as num?)?.toInt(),
        semaine: (r['semaine'] as num?)?.toInt(),
        references: <ReferenceRapport>[
          for (final x in refs)
            ReferenceRapport(
              role: '${x['role']}',
              empreinte: '${x['empreinte']}',
              ordre: (x['ordre'] as num).toInt(),
            ),
        ],
      ));
    }
    return resultats;
  }

  @override
  Future<int> compterBilans({String? type}) async {
    if (type == null) return _compter('bilans');
    final rows = await _executeur.rawQuery(
      'SELECT COUNT(*) AS n FROM bilans WHERE type = ?',
      <Object?>[type],
    );
    return (rows.first['n'] as num).toInt();
  }

  @override
  Future<int> compterReferencesOrphelines() async {
    final rows = await _executeur.rawQuery(
      'SELECT COUNT(*) AS n FROM bilans_references r '
      'LEFT JOIN rapports p ON p.empreinte = r.empreinte '
      'WHERE p.empreinte IS NULL',
    );
    return (rows.first['n'] as num).toInt();
  }

  /// ★ ARB-39 — LES EMPREINTES RÉELLEMENT ORPHELINES, PAS SEULEMENT LEUR NOMBRE.
  ///
  ///   `compterReferencesOrphelines` rend un compte, ce qui suffit pour
  ///   ALERTER mais pas pour CLASSER. Une référence orpheline peut avoir deux
  ///   origines très différentes, et les confondre coûte soit une perte de
  ///   données, soit la compatibilité avec les anciennes sauvegardes :
  ///
  ///     • elle était DÉJÀ orpheline dans la sauvegarde (le bilan cite un
  ///       rapport que le fichier ne contient pas) ⇒ l'opération n'en est pas
  ///       la cause, et le format historique étant gelé, on ne peut pas la
  ///       réparer : c'est une INFORMATION ;
  ///     • elle est apparue APRÈS l'écriture ⇒ c'est une INCOHÉRENCE
  ///       introduite ici, donc BLOQUANTE.
  ///
  ///   Distinguer les deux exige l'IDENTITÉ des empreintes, pas leur nombre :
  ///   c'est la leçon d'ARB-37 (comparer par identités et valeurs, jamais par
  ///   cardinalité).
  Future<List<String>> empreintesReferencesOrphelines() async {
    final rows = await _executeur.rawQuery(
      'SELECT DISTINCT r.empreinte AS e FROM bilans_references r '
      'LEFT JOIN rapports p ON p.empreinte = r.empreinte '
      'WHERE p.empreinte IS NULL ORDER BY r.empreinte',
    );
    return <String>[for (final r in rows) '${r['e']}'];
  }

  // -------------------------------------------------------------- pronostics

  @override
  Future<bool> insererPronostic({
    required String empreinte,
    required String contenu,
    String? dateCourse,
    String? cleCourse,
    String? resultatOfficiel,
    bool archive = false,
  }) async {
    final maintenant = DateTime.now().toUtc().toIso8601String();
    final id = await _executeur.insert(
      'pronostics',
      <String, Object?>{
        'id': empreinte,
        'cle_course': cleCourse,
        'date_course': dateCourse,
        'contenu': contenu,
        'empreinte': empreinte,
        'resultat_officiel': resultatOfficiel,
        'archive': archive ? 1 : 0,
        'cree_le': maintenant,
        'maj_le': maintenant,
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
    return id != 0;
  }

  @override
  Future<List<String>> chargerPronosticsParDate(String dateCourse) async {
    if (dateCourse.trim().isEmpty) return const <String>[];
    final rows = await _executeur.query(
      'pronostics',
      columns: <String>['contenu'],
      where: 'date_course = ?',
      whereArgs: <Object?>[dateCourse.trim()],
      orderBy: 'cree_le DESC',
    );
    if (rows.isEmpty) return const <String>[];
    return <String>[
      for (final Map<String, Object?> r in rows)
        if (r['contenu'] is String) r['contenu']! as String,
    ];
  }

  /// ★ CHANTIER 56 / É1-B — LECTURE DU FOND RÉEL DU STOCK (§1).
  ///
  /// POURQUOI UN `MIN()` EN SQL PLUTÔT QU'UN BALAYAGE DART
  ///   Lire toutes les lignes pour en extraire la plus petite date ferait
  ///   payer un transfert proportionnel à la taille de la base, à chaque
  ///   passage du chemin C. `MIN(date_course)` laisse ce travail à SQLite, sur
  ///   l'index `idx_pronostics_date` qui existe DÉJÀ (créé par le schéma v4) :
  ///   aucune création d'index n'est donc nécessaire, et aucune migration.
  ///
  /// POURQUOI UNE SECONDE REQUÊTE DE CONTRÔLE, ET SON COÛT RÉEL
  ///   `MIN()` sur une colonne TEXTE rend le minimum LEXICOGRAPHIQUE. Ce
  ///   n'est le minimum CHRONOLOGIQUE que si toutes les valeurs sont en
  ///   `AAAA-MM-JJ` à largeur fixe. Cette convention est réelle (mesurée dans
  ///   `pmu_provider.dart`), mais une ligne importée ou restaurée pourrait la
  ///   violer.
  ///
  ///   ⚠️ DÉFAUT MESURÉ PENDANT L'ÉCRITURE DE CETTE MÉTHODE : filtrer la
  ///      valeur rendue par `MIN()` est INSUFFISANT. Sur `{'2026-1-5',
  ///      '2026-12-01'}`, `MIN()` rend `'2026-1-5'` — le minimum
  ///      lexicographique — et un filtre appliqué APRÈS ne rendrait donc que
  ///      `null`, alors qu'une date parfaitement valide existe. Le filtre de
  ///      forme doit donc être appliqué DANS la requête (`GLOB`), pour que le
  ///      minimum soit calculé SUR LES SEULES VALEURS CONFORMES.
  ///      Mesure : `MIN` brut → `'2026-1-5'` ; `MIN ... WHERE GLOB` →
  ///      `'2026-12-01'`.
  ///
  ///   Le coût de ce filtre est celui du même parcours d'index qu'un `MIN`
  ///   simple : aucune lecture supplémentaire de ligne n'est nécessaire.
  ///
  /// DISTINCTION ABSOLUE : « aucune ligne » (`null`) ≠ « lecture impossible »
  ///   (exception qui REMONTE). Aucune exception de lecture n'est absorbée ici :
  ///   l'assimiler à une base vide ferait croire au chemin C qu'il a atteint le
  ///   fond du stock, et arrêterait définitivement la couverture historique.
  @override
  Future<String?> plusAncienneDatePronostic() async {
    final rows = await _executeur.rawQuery(
      // GLOB et non LIKE : `LIKE` traite `_` et `%` comme des jokers, et
      // accepterait donc des formes non conformes.
      //
      // ★ DEUX FILTRES DANS LA REQUÊTE, ET NON UN SEUL — DÉFAUT MESURÉ.
      //
      //   ① `GLOB` : la FORME à largeur fixe. Sans elle, `2026-1-5` serait le
      //      minimum lexicographique et une date valide serait perdue.
      //
      //   ② `date(date_course) = date_course` : le CALENDRIER. Sans elle, une
      //      valeur bien formée mais impossible (`2026-02-31`) resterait le
      //      minimum lexicographique du stock, et le filtre Dart la rejetterait
      //      APRÈS coup — la méthode rendrait alors `null` ALORS QU'UNE DATE
      //      VALIDE EXISTE. C'est exactement le défaut mesuré par le test
      //      P5bis avant cette correction (`Expected: '2026-06-15'`,
      //      `Actual: <null>`).
      //
      //   ⚠️ POURQUOI `date(...)` EST LE BON CONTRÔLE, ET POURQUOI `=` SUFFIT.
      //      Mesuré sur SQLite :
      //          date('2026-02-31') -> '2026-03-03'  (≠ entrée ⇒ écartée)
      //          date('2026-04-31') -> '2026-05-01'  (≠ entrée ⇒ écartée)
      //          date('2026-13-01') -> NULL          (⇒ écartée)
      //          date('2024-02-29') -> '2024-02-29'  (= entrée ⇒ conservée)
      //      `date()` NORMALISE comme `DateTime.tryParse` au lieu de rejeter,
      //      mais contrairement à lui il rend aussi `NULL` sur un mois hors
      //      bornes ; l'égalité couvre donc les deux cas, et le 29 février
      //      bissextile reste accepté.
      //
      //   Coût : aucun index ne peut servir un filtre sur `date()`, mais la
      //   requête reste un agrégat unique sur `pronostics` (≤ 600 lignes par
      //   construction, `_maxPronostics`), une fois par lot de 90 jours.
      "SELECT MIN(date_course) AS plus_ancienne FROM pronostics "
      "WHERE date_course GLOB "
      "'[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' "
      "AND date(date_course) = date_course",
    );
    if (rows.isEmpty) return null;

    final brut = rows.first['plus_ancienne'];
    // Base vide, ou aucune valeur conforme : `MIN()` rend `NULL`.
    if (brut is! String) return null;
    final candidat = brut.trim();
    if (candidat.isEmpty) return null;

    // Contrôle Dart en SECOND rideau : `GLOB` est une garantie de FORME, pas
    // de plausibilité. Une valeur comme `0000-00-00` passerait le `GLOB` tout
    // en triant n'importe où ; elle est refusée ici.
    if (!_estDateIsoLargeurFixe(candidat)) return null;

    // Double vérification : une ligne porte-t-elle RÉELLEMENT cette valeur ?
    final controle = await _executeur.query(
      'pronostics',
      columns: const <String>['date_course'],
      where: 'date_course = ?',
      whereArgs: <Object?>[candidat],
      limit: 1,
    );
    if (controle.isEmpty) return null;
    final relu = controle.first['date_course'];
    if (relu is! String) return null;
    return relu.trim() == candidat ? candidat : null;
  }

  /// `AAAA-MM-JJ` exactement, avec des chiffres aux bonnes positions,
  /// **et une date réellement existante au calendrier**.
  ///
  /// Trois exigences distinctes, volontairement séparées parce qu'elles
  /// échouent pour des raisons différentes :
  ///
  ///  ① FORME À LARGEUR FIXE. `2026-1-5` est refusé, parce que sa comparaison
  ///    lexicographique ne serait pas chronologique (`2026-1-5` > `2026-12-01`).
  ///    C'est ce qui rend `MIN()` utilisable.
  ///
  ///  ② CHAMPS PLAUSIBLES. Un mois hors 01–12 ou un jour hors 01–31 trierait
  ///    n'importe où : `0000-99-99` serait le minimum de tout le stock.
  ///
  ///  ③ ★ DATE CALENDAIREMENT VALIDE — LA DISTINCTION DEMANDÉE.
  ///    `2026-02-31` satisfait ① et ② (forme parfaite, mois 02, jour 31) tout
  ///    en n'existant pas. Sans ce troisième contrôle, une telle valeur
  ///    deviendrait le « fond du stock » et la borne de fin du curseur serait
  ///    calculée sur une date impossible.
  ///
  ///    ⚠️ MESURE QUI JUSTIFIE L'ALLER-RETOUR DE FORMATAGE :
  ///       `DateTime.tryParse` ne rejette PAS ces valeurs, il les NORMALISE
  ///       silencieusement (mesuré) :
  ///           '2026-02-31' -> 2026-03-03     '2026-02-30' -> 2026-03-02
  ///           '2026-13-01' -> 2027-01-01     '2026-04-31' -> 2026-05-01
  ///       Un simple `DateTime.tryParse(...) != null` ne prouve donc RIEN.
  ///       Seul l'aller-retour — analyser PUIS reformater, et exiger l'égalité
  ///       avec l'entrée — distingue une date valide d'une date normalisée.
  static bool _estDateIsoLargeurFixe(String v) {
    // ① Forme à largeur fixe.
    if (v.length != 10) return false;
    if (v[4] != '-' || v[7] != '-') return false;
    for (var i = 0; i < 10; i++) {
      if (i == 4 || i == 7) continue;
      final c = v.codeUnitAt(i);
      if (c < 0x30 || c > 0x39) return false; // 0-9
    }

    // ② Champs plausibles : écarte `0000-99-99`, qui trierait n'importe où.
    final mois = int.parse(v.substring(5, 7));
    final jour = int.parse(v.substring(8, 10));
    if (mois < 1 || mois > 12 || jour < 1 || jour > 31) return false;

    // ③ Date calendairement valide, prouvée par l'aller-retour de formatage.
    final parsee = DateTime.tryParse(v);
    if (parsee == null) return false;
    if (parsee.toIso8601String().substring(0, 10) != v) return false;
    return true;
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  ★ CHANTIER 56 / É1-C — TROIS PRIMITIVES DE PURGE
  // ══════════════════════════════════════════════════════════════════════════

  /// Colonnes minimales nécessaires à l'examen d'un candidat de purge.
  ///
  /// `contenu` est INDISPENSABLE : c'est la seule source de `dateCourse`,
  /// `reunion` et `course`, donc de l'identité. `cle_course` ne peut pas la
  /// remplacer (c'est un hash, non décodable). `maj_le` n'est pas lu : la
  /// décision de purge n'en a pas besoin.
  static const List<String> _colonnesCandidat = <String>[
    'empreinte',
    'date_course',
    'cle_course',
    'contenu',
    'resultat_officiel',
    'archive',
    'cree_le',
  ];

  PronosticCandidat _candidatDepuisLigne(Map<String, Object?> r) {
    final archive = r['archive'];
    final brut = r['contenu'];
    return PronosticCandidat(
      empreinte: r['empreinte'] is String ? r['empreinte']! as String : '',
      dateCourse:
          r['date_course'] is String ? r['date_course']! as String : null,
      cleCourse: r['cle_course'] is String ? r['cle_course']! as String : null,
      // Un `contenu` non textuel est rendu VIDE, pas filtré : la ligne reste
      // visible et sera déclarée indéterminable par l'appelant (§4.2.2, E3).
      contenu: brut is String ? brut : '',
      resultatOfficiel: r['resultat_officiel'] is String
          ? r['resultat_officiel']! as String
          : null,
      // `archive` est `INTEGER NOT NULL DEFAULT 0` au schéma. Une valeur non
      // numérique inattendue est traitée comme NON nulle (⇒ protégée), jamais
      // comme zéro : on ne désarme pas une protection par accident.
      archive: archive is int ? archive : (archive is num ? archive.toInt() : 1),
      creeLe: r['cree_le'] is String ? r['cree_le']! as String : null,
    );
  }

  @override
  Future<List<PronosticCandidat>> lireCandidatsPurge({
    required String avantDate,
    String? apresDate,
    String? apresEmpreinte,
    required int limite,
  }) async {
    final borne = avantDate.trim();
    if (borne.isEmpty) return const <PronosticCandidat>[];
    if (limite <= 0) return const <PronosticCandidat>[];

    // ── CURSEUR D'AVANCEMENT — progression déterministe, sans boucle ──────
    //
    //   Le candidat suivant est STRICTEMENT après le couple
    //   (apresDate, apresEmpreinte), dans l'ordre `date_course ASC, empreinte ASC`.
    //   Deux conséquences, toutes deux exigées :
    //     • une page pleine de candidats NON admissibles n'empêche pas
    //       d'atteindre les suivants (le curseur avance, page après page) ;
    //     • le parcours ne boucle pas : chaque appel reprend après le dernier
    //       élément EXAMINÉ, jamais après le dernier élément SUPPRIMÉ.
    //
    //   L'ordre sur `empreinte` est nécessaire car `date_course` n'est pas
    //   unique : sans lui, deux lignes d'une même date pourraient être
    //   sautées ou relues indéfiniment.
    final String where;
    final List<Object?> args;
    final String d = (apresDate ?? '').trim();
    final String e = (apresEmpreinte ?? '').trim();
    if (d.isEmpty && e.isEmpty) {
      where = 'date_course IS NOT NULL AND date_course < ?';
      args = <Object?>[borne];
    } else {
      where = 'date_course IS NOT NULL AND date_course < ? AND '
          '(date_course > ? OR (date_course = ? AND empreinte > ?))';
      args = <Object?>[borne, d.isEmpty ? '' : d, d.isEmpty ? '' : d, e];
    }

    final rows = await _executeur.query(
      'pronostics',
      columns: _colonnesCandidat,
      where: where,
      whereArgs: args,
      orderBy: 'date_course ASC, empreinte ASC',
      limit: limite,
    );
    if (rows.isEmpty) return const <PronosticCandidat>[];
    return <PronosticCandidat>[
      for (final Map<String, Object?> r in rows) _candidatDepuisLigne(r),
    ];
  }

  @override
  Future<PronosticCandidat?> pronosticParEmpreinte(String empreinte) async {
    final cle = empreinte.trim();
    if (cle.isEmpty) return null;
    final rows = await _executeur.query(
      'pronostics',
      columns: _colonnesCandidat,
      where: 'empreinte = ?',
      whereArgs: <Object?>[cle],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return _candidatDepuisLigne(rows.first);
  }

  @override
  Future<bool> supprimerPronosticParEmpreinte(String empreinte) async {
    final cle = empreinte.trim();
    if (cle.isEmpty) return false;
    final n = await _executeur.delete(
      'pronostics',
      where: 'empreinte = ?',
      whereArgs: <Object?>[cle],
    );
    return n > 0;
  }

  @override
  Future<List<PronosticConserve>> chargerPronosticsAvecEmpreinte(
      String dateCourse) async {
    final date = dateCourse.trim();
    if (date.isEmpty) return const <PronosticConserve>[];
    final rows = await _executeur.query(
      'pronostics',
      columns: <String>[
        'empreinte',
        'contenu',
        'date_course',
        'cle_course',
        'resultat_officiel',
        'cree_le',
      ],
      where: 'date_course = ?',
      whereArgs: <Object?>[date],
      orderBy: 'cree_le DESC',
    );
    if (rows.isEmpty) return const <PronosticConserve>[];
    final out = <PronosticConserve>[];
    for (final Map<String, Object?> r in rows) {
      // ★ Une ligne dont le `contenu` est vide ou non textuel est RENDUE, pas
      //   filtrée : la faire disparaître de la lecture la rendrait invisible à
      //   tout contrôle (dont une future purge), alors qu'elle est justement
      //   l'état le plus suspect. C'est à l'appelant de la déclarer
      //   indéterminable — ce qu'il fait.
      final brut = r['contenu'];
      final contenu = brut is String ? brut : '';
      final empreinte = r['empreinte'];
      out.add(PronosticConserve(
        empreinte: empreinte is String ? empreinte : '',
        contenu: contenu,
        dateCourse: r['date_course'] is String ? r['date_course']! as String : null,
        cleCourse: r['cle_course'] is String ? r['cle_course']! as String : null,
        resultatOfficiel: r['resultat_officiel'] is String
            ? r['resultat_officiel']! as String
            : null,
        creeLe: r['cree_le'] is String ? r['cree_le']! as String : null,
      ));
    }
    return out;
  }

  @override
  Future<bool> marquerResultatOfficiel({
    required String empreinte,
    required String resultatOfficiel,
  }) async {
    final cle = empreinte.trim();
    final valeur = resultatOfficiel.trim();
    // Garde-fous d'entrée : on ne désarme JAMAIS la conservation par accident.
    // Une empreinte vide ne désigne aucune ligne ; une valeur vide n'est pas
    // un résultat. Les deux sont refusées sans écrire quoi que ce soit.
    if (cle.isEmpty || valeur.isEmpty) return false;

    // Idempotence forte : si la ligne porte DÉJÀ exactement cette valeur, il
    // n'y a rien à écrire. On ne touche pas `maj_le` — réécrire un horodatage
    // identique serait une écriture sans effet observable mais qui brouillerait
    // la lecture « la ligne a-t-elle été modifiée ? ».
    final existantes = await _executeur.query(
      'pronostics',
      columns: <String>['resultat_officiel'],
      where: 'empreinte = ?',
      whereArgs: <Object?>[cle],
      limit: 1,
    );
    if (existantes.isEmpty) return false;
    final actuel = existantes.first['resultat_officiel'];
    if (actuel is String && actuel.trim() == valeur) return true;

    // ⚠️ SEULES `resultat_officiel` et `maj_le` sont écrites.
    //    `contenu`, `empreinte`, `cle_course`, `date_course` et `cree_le` ne
    //    figurent pas dans le `Map` : ils restent bit à bit inchangés (§5.4).
    final maj = await _executeur.update(
      'pronostics',
      <String, Object?>{
        'resultat_officiel': valeur,
        'maj_le': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'empreinte = ?',
      whereArgs: <Object?>[cle],
    );
    return maj > 0;
  }

  @override
  Future<int> compterPronostics({bool? archive}) async {
    final rows = await _executeur.rawQuery(
      archive == null
          ? 'SELECT COUNT(*) AS n FROM pronostics'
          : 'SELECT COUNT(*) AS n FROM pronostics WHERE archive = ?',
      archive == null ? const <Object?>[] : <Object?>[archive ? 1 : 0],
    );
    return (rows.first['n'] as num).toInt();
  }

  @override
  Future<int> compterPronosticsAvecResultat() async {
    final rows = await _executeur.rawQuery(
      'SELECT COUNT(*) AS n FROM pronostics WHERE resultat_officiel IS NOT NULL',
    );
    return (rows.first['n'] as num).toInt();
  }

  // ---------------------------------------------------------------- conflits

  @override
  Future<void> enregistrerConflit({
    required String categorie,
    required String description,
    String? cleEntite,
    String? valeurLocale,
    String? valeurDistante,
  }) async {
    final maintenant = DateTime.now().toUtc().toIso8601String();
    final id = empreinteValeur(<String, Object?>{
      'categorie': categorie,
      'cle': cleEntite,
      'locale': valeurLocale,
      'distante': valeurDistante,
      'description': description,
    }).substring(0, 32);
    await _executeur.insert(
      'conflits',
      <String, Object?>{
        'id': id,
        'categorie': categorie,
        'cle_entite': cleEntite,
        'description': description,
        'valeur_locale': valeurLocale,
        'valeur_distante': valeurDistante,
        'resolution': 'en_attente',
        'cree_le': maintenant,
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  @override
  Future<int> compterConflits({String? resolution}) async {
    final rows = await _executeur.rawQuery(
      resolution == null
          ? 'SELECT COUNT(*) AS n FROM conflits'
          : 'SELECT COUNT(*) AS n FROM conflits WHERE resolution = ?',
      resolution == null ? const <Object?>[] : <Object?>[resolution],
    );
    return (rows.first['n'] as num).toInt();
  }

  // ----------------------------------------------------------------- journal

  @override
  Future<void> journaliser({
    required String operation,
    required String etape,
    required String statut,
    String? detail,
  }) async {
    final maintenant = DateTime.now().toUtc().toIso8601String();
    final id = empreinteValeur(<String, Object?>{
      'op': operation,
      'etape': etape,
      'statut': statut,
      'detail': detail,
    }).substring(0, 32);
    await _executeur.insert(
      'journal_operations',
      <String, Object?>{
        'id': id,
        'operation': operation,
        'etape': etape,
        'statut': statut,
        'detail': detail,
        'horodatage': maintenant,
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  @override
  Future<List<Map<String, Object?>>> journalDeLOperation(String operation) {
    return _executeur.query('journal_operations',
        where: 'operation = ?',
        whereArgs: <Object?>[operation],
        orderBy: 'horodatage ASC');
  }

  // -------------------------------------------------------------------- méta

  @override
  Future<void> ecrireMeta(String cle, String valeur) async {
    final maintenant = DateTime.now().toUtc().toIso8601String();
    await _executeur.insert(
      'meta',
      <String, Object?>{'cle': cle, 'valeur': valeur, 'maj_le': maintenant},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<String?> lireMeta(String cle) async {
    // ★ CORRECTIF É1-C / F-2 (défaut démontré, correction minimale).
    //
    //   Cette lecture passait par `_base`, c'est-à-dire la connexion BRUTE.
    //   Hors transaction, `_executeur` rend justement `_base` (voir :119-120) :
    //   le comportement observable est donc IDENTIQUE dans tous les appels
    //   existants.
    //
    //   Dans une transaction, en revanche, le verrou d'écriture est tenu par
    //   l'exécuteur transactionnel ; une requête sur `_base` attendrait ce
    //   verrou, donc s'interbloquerait (ce risque est décrit en :104-117).
    //
    //   La purge doit relire le registre des suppressions DANS la transaction
    //   qui supprime, sinon le quota serait vérifié sur une valeur périmée.
    //   `ecrireMeta` utilise déjà `_executeur` ; la lecture devait faire de
    //   même, sans quoi la relecture serait impossible.
    final rows = await _executeur
        .query('meta', where: 'cle = ?', whereArgs: <Object?>[cle], limit: 1);
    if (rows.isEmpty) return null;
    return '${rows.first['valeur']}';
  }

  Future<int> _compter(String table) async {
    final rows = await _executeur.rawQuery('SELECT COUNT(*) AS n FROM $table');
    return (rows.first['n'] as num).toInt();
  }

  /// Exécute une instruction SQL brute. Réservé aux diagnostics et aux tests de
  /// volumétrie : la logique métier ne doit pas dépendre de cette méthode.
  Future<void> executerSqlBrut(String sql) async {
    await _executeur.execute(sql);
  }

  /// Exécute une requête SQL brute en LECTURE et rend ses lignes.
  ///
  /// Chantier 56 / É1-B : sert aux sondes d'intégrité (`PRAGMA integrity_check`,
  /// `PRAGMA foreign_key_check`), qui ne rentrent dans aucune des méthodes
  /// typées du dépôt. Aucun chemin d'écriture ne passe par ici.
  Future<List<Map<String, Object?>>> requeteBrute(String sql) async {
    return _executeur.rawQuery(sql);
  }

  /// ★ ARB-46 (LOT 2, É2, L2-2.3) — REQUÊTE BRUTE **PARAMÉTRÉE**, EN LECTURE.
  ///
  /// ── POURQUOI CETTE MÉTHODE EXISTE ────────────────────────────────────────
  ///
  ///   `requeteBrute` n'accepte PAS d'arguments : elle ne peut recevoir qu'un
  ///   SQL déjà concaténé. Pour une écriture d'instantané T₀, dont plusieurs
  ///   valeurs viennent de données de course (identités, disciplines, numéros),
  ///   concaténer reviendrait à construire du SQL à partir de données —
  ///   c'est-à-dire à réintroduire une injection dans un chemin neuf, alors que
  ///   le reste du dépôt utilise des paramètres liés (`rawInsert(sql, args)`).
  ///
  ///   Cette surcharge ne change RIEN au comportement : elle passe par le même
  ///   `_executeur`, donc par la MÊME zone transactionnelle. Un appel fait
  ///   depuis `transaction()` rejoint l'unité de travail en cours ; un appel
  ///   hors transaction utilise la connexion de base. Aucun chemin parallèle
  ///   n'est ouvert.
  Future<List<Map<String, Object?>>> requeteBruteParametree(
    String sql,
    List<Object?> args,
  ) async {
    return _executeur.rawQuery(sql, args);
  }

  /// ★ ARB-46 (LOT 2, É2, L2-2.3) — EXÉCUTION BRUTE **PARAMÉTRÉE**.
  ///
  ///   Pendant en écriture de [requeteBruteParametree], avec la même garantie :
  ///   même `_executeur`, donc même zone transactionnelle. Rend le `rowid`
  ///   inséré, comme `rawInsert`.
  ///
  ///   ⚠️ Comme `executerSqlBrut`, cette méthode est un OUTIL DE RACCORDEMENT.
  ///      Elle n'introduit aucune règle métier : les contraintes (NOT NULL,
  ///      UNIQUE, FK) restent celles du schéma, et c'est voulu — un `INSERT`
  ///      simple doit ÉCHOUER sur une clé déjà prise, c'est ce qui porte
  ///      l'immuabilité du premier instantané.
  Future<int> executerSqlParametre(String sql, List<Object?> args) async {
    return _executeur.rawInsert(sql, args);
  }

  /// Exporte la liste des tables et leur nombre de lignes. Sert aux diagnostics
  /// et aux contrôles d'intégrité de sauvegarde (§15 : inventaire des blocs).
  Future<Map<String, int>> inventaire() async {
    final tables = await _executeur.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table' "
      "AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'android_%' ORDER BY name",
    );
    final out = <String, int>{};
    for (final t in tables) {
      final nom = '${t['name']}';
      out[nom] = await _compter(nom);
    }
    return out;
  }

  /// Contrôle d'intégrité du moteur SQLite lui-même.
  /// `ok` ⇒ aucune corruption détectée (§15, contrôle d'intégrité global).
  Future<String> integrite() async {
    final rows = await _executeur.rawQuery('PRAGMA integrity_check');
    return rows.map((r) => '${r.values.first}').join('; ');
  }

  /// Taille du fichier de base en octets, `0` si la base est en mémoire.
  Future<int> tailleFichier() async {
    if (chemin == inMemoryDatabasePath) return 0;
    final rows = await _executeur.rawQuery(
      'SELECT page_count * page_size AS n FROM pragma_page_count(), pragma_page_size()',
    );
    return (rows.first['n'] as num?)?.toInt() ?? 0;
  }

  /// Sérialise une ligne de rating pour les tests de non-régression.
  static String encoderElo(LigneElo ligne) => jsonEncode(ligne.toJson());

  // ════════════════════════════════════════════════════════════════════════
  //  INSTANTANÉ ET RESTAURATION DU MAGASIN SQLITE ENTIER
  //
  //  Pourquoi ces deux méthodes existent :
  //
  //  Une transaction SQLite ne protège QUE SQLite. Or une sauvegarde/restauration
  //  doit couvrir SharedPreferences (aucune transaction), SQLite et les fichiers
  //  permanents. La cohérence entre ces supports ne peut donc pas venir d'une
  //  transaction : elle vient d'un INSTANTANÉ commun pris avant toute écriture,
  //  dont le retour arrière restaure chaque support séparément.
  //
  //  L'instantané utilise `VACUUM INTO`, qui produit un fichier SQLite complet et
  //  cohérent SANS charger la base en RAM (§15, §19). Les données déjà écrites
  //  restent lisibles : le fichier produit est une base valide, ouvrable, et
  //  contrôlable par `PRAGMA integrity_check`.
  //
  //  La restauration ne remplace pas le fichier par un `rename` : elle rouvre
  //  l'instantané comme source et recopie les lignes dans les tables existantes,
  //  dans une transaction unique. Cela évite d'invalider les descripteurs ouverts
  //  et garde le schéma courant, donc les migrations déjà appliquées.
  // ════════════════════════════════════════════════════════════════════════

  /// Écrit une copie cohérente de la base entière vers [cheminCible].
  ///
  /// Retourne le nombre de lignes copiées, par table. Aucune donnée chargée en
  /// RAM : `VACUUM INTO` est exécuté par le moteur.
  Future<Map<String, int>> instantaneVers(String cheminCible) async {
    final cible = File(cheminCible);
    if (await cible.exists()) await cible.delete();
    final parent = cible.parent;
    if (!await parent.exists()) await parent.create(recursive: true);

    // `VACUUM INTO` refuse d'écraser un fichier existant : la suppression
    // ci-dessus est donc nécessaire, et volontairement limitée à la cible.
    await _base.execute('VACUUM INTO ?', <Object?>[cheminCible]);
    await _base.execute('PRAGMA wal_checkpoint(TRUNCATE)');
    return inventaire();
  }

  /// ★ Chantier 56 / É4-B1 — PLAN DE LA DERNIÈRE RESTAURATION (diagnostic).
  ///
  /// Ne participe à aucune décision : il expose ce que la restauration a
  /// RÉELLEMENT décidé, pour qu'un test puisse le constater au lieu de le
  /// supposer. Clés : `perimetre` (tables écrites), `conservees` (tables du
  /// schéma courant hors instantané, contenu local préservé), `ignorees`
  /// (tables de l'instantané absentes du schéma courant, non écrites),
  /// `ordre_insertion`, `ordre_suppression`.
  @visibleForTesting
  Map<String, List<String>>? dernierPlanRestaurationPourTest;

  /// ★ Chantier 56 / É4-B2 — MESURES DES RÉFÉRENCES ACTIVES DU DERNIER ESSAI.
  ///
  /// Une entrée par clé étrangère en conflit, sous la forme
  /// `table.colonne -> parent.colonne_cible = N`, où `N` est le nombre de
  /// lignes CONSERVÉES qui référencent réellement une ligne du parent qui va
  /// être supprimée.
  ///
  /// Renseigné à chaque restauration qui atteint le contrôle, y compris quand
  /// elle aboutit (toutes les mesures valent alors 0) et quand elle est
  /// refusée. Il n'est donc PAS limité au cas d'échec : c'est ce qui permet de
  /// distinguer « aucune référence active » de « contrôle non effectué ».
  ///
  /// Comme [dernierPlanRestaurationPourTest], il ne participe à aucune
  /// décision : il ne sert qu'à rendre le comportement vérifiable.
  @visibleForTesting
  final List<String> mesuresReferencesActives = <String>[];

  /// Remplace le CONTENU de la base courante par celui d'un instantané.
  ///
  /// Toutes les tables sont vidées puis rechargées dans une **transaction
  /// unique** : soit l'état de l'instantané est intégralement rétabli, soit la
  /// base reste exactement dans son état antérieur.
  ///
  /// [verifierClesEtrangeres] est activé par défaut : après recharge, un
  /// `PRAGMA foreign_key_check` doit ne rien signaler. Un instantané
  /// incohérent est donc détecté ici, jamais découvert plus tard.
  ///
  /// ★ É4-B1 — L'ORDRE D'INSERTION N'EST PLUS ALPHABÉTIQUE.
  ///
  ///   Défaut mesuré avant correction : `aRemplir..sort()` puis insertion dans
  ///   cet ordre. Dès qu'une table enfant se trouve alphabétiquement avant son
  ///   parent (famille de tables « c56 » : la table d'actualisation précède
  ///   celle du pronostic initial), l'insertion échoue avec
  ///   `sqlite_error: 787, FOREIGN KEY constraint failed`. Le
  ///   défaut est LATENT en v4 : les 3 paires réellement déclarées
  ///   (`bilans` < `bilans_references`, `chevaux` < `chevaux_alias`,
  ///   `courses` < `participations`) sont déjà dans le bon ordre alphabétique.
  ///
  ///   L'ordre vient désormais du graphe lu par `PRAGMA foreign_key_list`
  ///   (voir [_ordreInsertion]) et il est calculé AVANT la transaction : un
  ///   refus pour cycle ou dépendance incompatible ne laisse aucune écriture.
  ///   L'ordre de SUPPRESSION en est l'inverse exact (É4-B2) : les deux ordres
  ///   descendent de la MÊME lecture du graphe.
  /// ★ ARB-18 — CURSEURS DE BALAYAGE RÉINITIALISÉS PAR UNE RESTAURATION.
  ///
  /// Chaque entrée porte **le format réellement attendu par son lecteur**, et
  /// non une valeur « neutre » supposée. `[MESURÉ]` sur le code :
  ///
  ///   * `e1c_purge_curseur` est lu par `_decoderCurseur`
  ///     (`purge_pronostics_sqlite.dart:1316`) comme un **JSON**
  ///     `{"d":<date|null>,"e":<empreinte|null>}`. Écrire `'0'` produirait un
  ///     JSON invalide : `_decoderCurseur` rend `(null, null)`, donc « tout
  ///     réexaminer ». Le résultat est fonctionnellement le même, mais par
  ///     DÉGRADATION, non par contrat — et un diagnostic ne pourrait plus
  ///     distinguer « remis à zéro par une restauration » de « corrompu ».
  ///     La valeur écrite est donc l'encodage CONFORME d'un curseur vide.
  ///
  ///   * `e1b_rapprochement_curseur` est lu par `int.tryParse(...) ?? 0`
  ///     (`zone_turf_service.dart:1267`) : c'est un **entier de recul en
  ///     jours**. `'0'` y est la valeur NATIVE — le service l'écrit lui-même
  ///     ainsi (`:1466`, `:1478`). Aucune adaptation nécessaire.
  ///
  /// ⚠️ La remise à zéro ci-dessus ne recrée **aucun quota** : le quota de la
  ///    fenêtre glissante dépend exclusivement de la clé
  ///    `e1c_purge_supprimes_fenetre`, qui n'est pas touchée (voir plus bas).
  static const Map<String, String> kCurseursReinitialisesARestauration =
      <String, String>{
    'e1c_purge_curseur': '{"d":null,"e":null}',
    'e1b_rapprochement_curseur': '0',
  };

  /// ★ AUDIT §4 (ARB-27 B) — CLÉS DE `meta` EXCLUES DE LA RESTITUTION FIDÈLE.
  ///
  ///   Ce sont les clés du PROTOCOLE DE RESTAURATION lui-même, et seulement
  ///   elles. Les réécrire avec la valeur de l'instantané ressusciterait les
  ///   marqueurs que la reprise vient d'effacer : la reprise suivante croirait
  ///   à un travail interrompu qui n'existe plus, et boucherait le démarrage
  ///   pour rien. C'est un écart nécessaire, pas un confort.
  ///
  ///   ⚠️ TOUTE AUTRE CLÉ EST RESTITUÉE. Cette liste ne doit jamais servir à
  ///      « conserver ce qui arrange » : ce serait une réintroduction du défaut
  ///      corrigé. Toute addition ici exige une raison de protocole démontrée.
  ///
  /// ══ ★ ARB-40 §5 (tour 7) — DEUX DÉFAUTS MESURÉS ICI, ET LEUR CORRECTIF ═══
  ///
  ///   `[MESURÉ]` AVANT CE CORRECTIF, `_restituerMetaPerimetre` itérait sur
  ///   `kMetaExcluesDeLaRestitutionFidele`, qui ne contenait que TROIS clés.
  ///   Deux conséquences, toutes deux démontrables par lecture du code :
  ///
  ///   1. **`restauration_a_valider` était RESTITUÉE depuis l'instantané.**
  ///      La clôture du restaurateur POSE ce marqueur (`:1304`) — il décrit un
  ///      travail TERMINÉ mais non validé. Un retour arrière technique réécrivait
  ///      donc la valeur de l'instantané, capturée AVANT que ce marqueur soit
  ///      posé : elle est ABSENTE de l'instantané, donc la boucle de suppression
  ///      ci-dessous EFFAÇAIT le marqueur local. Le verdict « restauration à
  ///      valider » disparaissait sur simple rollback. C'est directement
  ///      contraire à la garantie « conservation des éléments de récupération
  ///      jusqu'à validation définitive ».
  ///
  ///   2. **Une sauvegarde ORDINAIRE pouvait IMPORTER un état de suspension.**
  ///      `RestaurationParLot` restaure `meta` clé par clé depuis la source, en
  ///      n'excluant que cette même liste de trois clés. Un instantané anonyme
  ///      portant `restauration_a_valider` (ou `restauration_en_cours`) imposait
  ///      donc à l'installation un état de suspension qu'aucune opération locale
  ///      n'avait produit : faux blocage permanent au démarrage suivant.
  ///
  ///   ✅ LES DEUX SE CORRIGENT PAR LA MÊME ADDITION, et elle est de PROTOCOLE :
  ///      `restauration_a_valider` est un marqueur du protocole de restauration,
  ///      exactement comme les trois autres. Il est désormais NON RESTITUÉ et
  ///      NON IMPORTÉ. Les éléments de récupération restent donc ceux de
  ///      l'installation LOCALE, qui est la seule à savoir ce qu'elle a
  ///      réellement interrompu — même raisonnement qu'É4-B3 pour `meta` entière.
  ///
  ///   ⚠️ CE QUE CELA N'AUTORISE PAS : la liste ne devient pas « tout ce qui
  ///      gêne ». Elle ne contient que des clés dont l'écrivain est le
  ///      restaurateur lui-même. Aucune donnée métier, aucun curseur, aucune
  ///      préférence utilisateur n'y entre.
  static const Set<String> kMetaExcluesDeLaRestitutionFidele = <String>{
    'restauration_en_cours',
    'restauration_appliquee',
    'restauration_derniere_reprise',
    // ★ ARB-40 §5 — travail TERMINÉ mais NON VALIDÉ. Voir le bloc ci-dessus.
    'restauration_a_valider',
  };

  /// Curseurs effectivement réinitialisés lors du dernier appel à
  /// [restaurerDepuisInstantane]. Vide si `pronostics` n'était pas dans le
  /// périmètre, donc si rien n'a été réinitialisé.
  @visibleForTesting
  final List<String> curseursReinitialises = <String>[];

  /// ★ ARB-38 — CONFRONTATION ENTRE LA POLITIQUE DÉCLARÉE ET LE GESTE RÉEL.
  ///
  /// ══ LE DÉFAUT QUE CETTE FONCTION REND MESURABLE ══════════════════════════
  ///
  ///   `[MESURÉ]` AVANT LE CORRECTIF 1.13 : `kPolitiqueMeta` n'était lu QUE par
  ///   sa propre énumération dans le diagnostic (`:4200` à l'époque,
  ///   `for (final e in kPolitiqueMeta.entries)`). Aucun chemin d'exécution ne
  ///   le consultait pour DÉCIDER. Le geste réel est porté par deux autres
  ///   tables :
  ///
  ///     * [kCurseursReinitialisesARestauration] (2 clés) — la
  ///       « réinitialisation » ;
  ///     * [kMetaExcluesDeLaRestitutionFidele] (3 clés) — la « conservation ».
  ///
  ///   ★ 1.13 — CE N'EST PLUS ENTIÈREMENT VRAI, ET LA DIFFÉRENCE COMPTE.
  ///   Le chemin de RÉINITIALISATION consulte désormais `kPolitiqueMeta` comme
  ///   SECOND FILTRE : une clé n'est remise à zéro que si elle est à la fois
  ///   voulue par le protocole ET déclarée `reinitialisee`. Les deux sources
  ///   restent DISTINCTES — c'est ce qui permet à leur divergence d'être
  ///   détectée au lieu d'être invisible — mais la politique GOUVERNE au lieu
  ///   d'être purement documentaire. La « conservation » de son côté reste
  ///   portée par [kMetaExcluesDeLaRestitutionFidele] seule.
  ///   `[DÉRIVÉ]` Sur l'état actuel des constantes, l'ensemble déclaré et
  ///   l'ensemble du geste sont égaux (assertion ARB-38 Q2b), donc le filtre
  ///   laisse passer toutes les clés : comportement observable IDENTIQUE,
  ///   vérifié par test et non supposé.
  ///
  ///   Deux sources de vérité pour une même décision. Elles peuvent donc
  ///   DIVERGER sans que rien ne le signale : une clé déclarée `reevaluee`
  ///   dans `kPolitiqueMeta` serait, en pratique, restituée fidèlement en
  ///   retour arrière technique — donc ni conservée, ni réévaluée, mais
  ///   RESTITUÉE, ce que `kPolitiqueMeta` n'exprime pas.
  ///
  /// ══ CE QUE CETTE FONCTION FAIT, ET CE QU'ELLE NE FAIT PAS ════════════════
  ///
  ///   ✅ Elle rend la divergence LISIBLE et TESTABLE, clé par clé.
  ///   ❌ Elle ne change AUCUNE décision. Brancher `kPolitiqueMeta` sur
  ///      l'exécution modifierait le comportement de la restauration — c'est
  ///      une décision qui n'a pas été donnée, et la sécurité de la
  ///      restauration prime sur l'élégance.
  ///
  ///   ⚠️ Une clé ABSENTE de `kPolitiqueMeta` est « inconnue » et conservée
  ///      par défaut (voir la documentation de `kPolitiqueMeta`). Elle n'est
  ///      donc pas listée comme divergence : ce n'est pas une contradiction,
  ///      c'est le défaut prudent explicitement documenté.
  ///
  /// Renvoie une liste vide si et seulement si les deux sources concordent.
  static List<String> confronterPolitiqueMeta() => confronterPolitiqueMetaAvec(
        politique: kPolitiqueMeta,
        reinitialisees: kCurseursReinitialisesARestauration.keys.toSet(),
        exclues: kMetaExcluesDeLaRestitutionFidele,
      );

  /// ★ ARB-38 — CŒUR PUR DE LA CONFRONTATION, SOUMIS À DES ENTRÉES ARBITRAIRES.
  ///
  /// ══ POURQUOI CETTE SURCHARGE EXISTE ═══════════════════════════════════════
  ///
  ///   [confronterPolitiqueMeta] ne peut être testée qu'avec les constantes
  ///   RÉELLES. Un test qui l'appelle et constate une liste vide ne prouve
  ///   RIEN : la fonction pourrait aussi bien ne jamais rien détecter, et le
  ///   résultat serait identique. C'est exactement le « contrôle non effectué
  ///   présenté comme preuve » qu'ARB-33 interdit.
  ///
  ///   ✅ Cette surcharge prend ses trois sources EN PARAMÈTRES. On peut donc
  ///      lui soumettre des entrées DIVERGENTES CONNUES et vérifier qu'elle les
  ///      DÉTECTE — contre-épreuve, au même sens qu'ARB-35 J4.
  ///
  ///   ⚠️ Elle n'est ni une variation de la règle ni un second mécanisme :
  ///      [confronterPolitiqueMeta] l'appelle avec les constantes. Une seule
  ///      implémentation de la règle.
  @visibleForTesting
  static List<String> confronterPolitiqueMetaAvec({
    required Map<String, MetaPolitique> politique,
    required Set<String> reinitialisees,
    required Set<String> exclues,
  }) {
    final constats = <String>[];

    // ── 1. Chaque clé RÉINITIALISÉE doit être déclarée `reinitialisee`. ──
    for (final cle in reinitialisees) {
      final declaree = politique[cle];
      if (declaree == null) {
        constats.add('$cle : RÉINITIALISÉE par le geste réel mais ABSENTE de '
            'kPolitiqueMeta — la politique déclarée ne la couvre pas');
      } else if (declaree != MetaPolitique.reinitialisee) {
        constats.add('$cle : RÉINITIALISÉE par le geste réel mais déclarée '
            '`${declaree.name}` dans kPolitiqueMeta');
      }
    }

    // ── 2. Chaque clé EXCLUE de la restitution doit être `conservee`. ────
    for (final cle in exclues) {
      final declaree = politique[cle];
      if (declaree == null) {
        constats.add('$cle : CONSERVÉE (exclue de la restitution) mais ABSENTE '
            'de kPolitiqueMeta — la politique déclarée ne la couvre pas');
      } else if (declaree != MetaPolitique.conservee) {
        constats.add('$cle : CONSERVÉE par le geste réel mais déclarée '
            '`${declaree.name}` dans kPolitiqueMeta');
      }
    }

    // ── 3. L'inverse : une clé déclarée `reinitialisee` doit être dans le
    //       geste de réinitialisation, sinon elle ne l'est jamais. ─────────
    for (final entree in politique.entries) {
      if (entree.value != MetaPolitique.reinitialisee) continue;
      if (!reinitialisees.contains(entree.key)) {
        constats.add('${entree.key} : déclarée `reinitialisee` dans '
            'kPolitiqueMeta mais ABSENTE de kCurseursReinitialisesARestauration '
            '— elle ne sera donc JAMAIS réinitialisée');
      }
    }

    // ── 4. Une clé ne peut pas être à la fois réinitialisée et exclue. ────
    for (final cle in reinitialisees) {
      if (exclues.contains(cle)) {
        constats.add('$cle : à la fois RÉINITIALISÉE (restauration volontaire) '
            'et EXCLUE de la restitution fidèle (retour arrière) — les deux '
            'gestes sont incompatibles sur la même clé');
      }
    }

    return constats;
  }

  /// ★ ARB-27 — curseurs RESTITUÉS (retour arrière technique), avec la valeur
  ///   AUTHENTIQUE de l'instantané. Distinct de [curseursReinitialises] : une
  ///   réinitialisation et une restitution sont deux opérations opposées, et
  ///   les confondre dans un même champ rendrait la politique invérifiable.
  @visibleForTesting
  final List<String> curseursRestitues = <String>[];

  /// ★ É4-B3 — POLITIQUE PAR MÉTADONNÉE, DÉCIDÉE INDIVIDUELLEMENT.
  ///
  ///   `meta` est un état **local**. La restaurer depuis un instantané
  ///   reviendrait à adopter la mémoire d'une autre installation — donc à
  ///   oublier ce que celle-ci a réellement fait. Elle est par conséquent
  ///   **exclue du mécanisme générique de remplacement**, et chaque clé est
  ///   traitée ci-dessous selon son rôle RÉEL, mesuré sur son lecteur et son
  ///   écrivain.
  ///
  ///   Trois politiques, et trois seulement :
  ///
  ///   * [MetaPolitique.conservee] — la valeur locale est la seule vérité.
  ///     Ni écrasée par l'instantané, ni remise à zéro.
  ///   * [MetaPolitique.reinitialisee] — la valeur désigne une POSITION dans
  ///     une table remplacée : elle survit à ce qu'elle décrit, donc elle est
  ///     remise à son état initial, dans le format natif de son lecteur.
  ///   * [MetaPolitique.reevaluee] — la valeur doit être RECALCULÉE après
  ///     restauration, car sa cohérence dépend des données restaurées.
  ///
  ///   ⚠️ Une clé qui n'apparaît pas dans cette table n'est ni conservée par
  ///      décision, ni réinitialisée : elle est **inconnue**, et une clé
  ///      inconnue de `meta` est conservée par prudence (on ne détruit pas un
  ///      état qu'on ne sait pas interpréter). Ce défaut est explicite afin
  ///      qu'un ajout de clé ne devienne pas silencieusement une remise à zéro.
  static const Map<String, MetaPolitique> kPolitiqueMeta =
      <String, MetaPolitique>{
    // ── Identité de l'installation et du schéma ──────────────────────────
    // Écrit par `_appliquerSchema` (:174-183) et `migrerSchema`
    // (`schema_sqlite.dart:552`). Décrit CETTE base, pas celle de
    // l'instantané. Écrasée, elle ferait croire à une version qui n'est pas
    // celle du fichier réel.
    'version_schema': MetaPolitique.conservee,
    'cree_le': MetaPolitique.conservee,

    // ── Diagnostic de migration ──────────────────────────────────────────
    // Constante rédigée par `migrerSchema` (`schema_sqlite.dart:536-541`)
    // quand des doublons d'identité empêchent la création de l'index unique.
    // C'est un CONSTAT SUR LA BASE LOCALE : la restaurer effacerait un
    // avertissement toujours valable, ou en importerait un qui ne concerne
    // pas cette base.
    'index_identite_naturelle_differe': MetaPolitique.conservee,

    // ── ELO : marqueur de bascule ────────────────────────────────────────
    // Voir `_reevaluerBasculeElo` ci-dessous. Il ne peut pas être conservé
    // aveuglément (l'instantané peut décrire des ratings antérieurs à la
    // bascule) ni écrasé aveuglément (il écraserait une bascule locale
    // effectuée depuis). Il est donc RECALCULÉ sur les données restaurées.
    'elo_bascule_v1': MetaPolitique.reevaluee,

    // ── Marqueurs de reprise de restauration ─────────────────────────────
    // Écrits par `restaurateur.dart` (:786-787, :863-869, :905-906) et lus
    // par la reprise au démarrage (:1027-1028). Ce sont des marqueurs de
    // PROTOCOLE, pas des données : les écraser par la valeur de l'instantané
    // rendrait la reprise aveugle sur une restauration interrompue.
    'restauration_en_cours': MetaPolitique.conservee,
    'restauration_appliquee': MetaPolitique.conservee,
    'restauration_derniere_reprise': MetaPolitique.conservee,
    // ★ ARB-40 §5 — travail TERMINÉ, validation NON acquittée (restaurateur
    //   `:1304`). Déclaré `conservee` parce qu'il décrit un état de CETTE
    //   installation, et qu'il est en outre EXCLU de la restitution fidèle :
    //   l'écraser par la valeur de l'instantané (où il est absent) effacerait le
    //   verdict, ou en importerait un qui ne concerne pas cette installation.
    'restauration_a_valider': MetaPolitique.conservee,

    // ── É1-B : état du rapprochement ─────────────────────────────────────
    // `zone_turf_service.dart:1044` : état textuel du cycle (`en_cours`,
    // `termine`, `interrompu`). Décrit un cycle EN COURS sur CETTE
    // installation. Écrasé par `en_cours` d'un instantané, il ferait croire
    // à un cycle actif qui n'existe pas.
    'e1b_rapprochement_etat': MetaPolitique.conservee,
    // `:1048` : horodatage de fin du dernier cycle. C'est une PREUVE datée
    // d'un travail réellement effectué ici. La restaurer antidaterait le
    // travail local ou importerait une date étrangère.
    'e1b_rapprochement_le': MetaPolitique.conservee,
    // `:1060` : POSITION de reprise (recul en jours) dans le balayage de
    // `pronostics`. Table remplacée ⇒ position invalide ⇒ réinitialisée.
    'e1b_rapprochement_curseur': MetaPolitique.reinitialisee,

    // ── É1-C : purge ─────────────────────────────────────────────────────
    // `:669` : date du dernier passage RÉUSSI, qui commande l'attente de
    // 24 h (`doitAttendreProchainPassage`). C'est une PREUVE de travail
    // local. La restaurer pourrait soit bloquer à tort 24 h, soit au
    // contraire autoriser un passage immédiat en antidatant — la seconde
    // possibilité étant la dangereuse.
    'e1c_purge_derniere_reussite': MetaPolitique.conservee,
    // `:1283` : dernier état (`ok` / `plafond`). Constat local.
    'e1c_purge_etat': MetaPolitique.conservee,
    // `:1284` : rapport JSON du dernier passage. Constat local.
    'e1c_purge_rapport': MetaPolitique.conservee,
    // `:979`, `:1277` : POSITION de reprise dans le balayage de
    // `pronostics` (JSON `{"d":…,"e":…}`). Table remplacée ⇒ réinitialisée,
    // au format natif.
    'e1c_purge_curseur': MetaPolitique.reinitialisee,
    // `:993`, `:1244` : REGISTRE CUMULÉ des suppressions sur 24 h, encodé
    // `{"v":1,"h":[<ms epoch>…]}`. C'est la COMPTABILITÉ des suppressions
    // réellement effectuées ici. La remettre à zéro restituerait un quota
    // déjà consommé : falsification interdite par ARB-18.
    'e1c_purge_supprimes_fenetre': MetaPolitique.conservee,
    // `:995`, `:1269`, `:1628` : PREUVE DE VIE — horodatage (ms epoch) de la
    // dernière suppression. Sert à distinguer un registre légitimement vide
    // d'un registre DISPARU (`RegistreFenetre.confronter`). La perdre
    // rendrait l'absence de registre suspecte, donc bloquerait la purge.
    'e1c_purge_derniere_suppression': MetaPolitique.conservee,
  };

  /// ★ É4-B3 — MÉTADONNÉES DONT L'ABSENCE EST UNE INFORMATION.
  ///
  ///   Pour ces clés, « absente » et « présente avec une valeur vide » ont des
  ///   significations DIFFÉRENTES, et le code les distingue déjà :
  ///
  ///   * `e1c_purge_derniere_suppression` : `decoderMarqueur(null)` rend
  ///     `null`, alors qu'une chaîne vide rend `null` AUSSI — mais
  ///     `RegistreFenetre.confronter` reçoit `null` dans les deux cas, donc
  ///     la distinction est portée par la présence du REGISTRE, pas par cette
  ///     clé. Aucune écriture n'est donc faite ici : la clé n'est jamais
  ///     créée par la restauration.
  ///
  ///   Ce champ existe pour rendre la vérification EXPLICITE plutôt que
  ///   laissée à l'interprétation.
  static const List<String> kMetaDontAbsenceEstSignifiante = <String>[
    'e1c_purge_derniere_suppression',
    'e1c_purge_supprimes_fenetre',
  ];

  /// Détail des clés de `meta` réellement réévaluées lors du dernier appel.
  @visibleForTesting
  final List<String> metaReevaluees = <String>[];

  /// ★ AUDIT §2 — DÉCISION ELO DE LA DERNIÈRE RESTAURATION.
  ///
  ///   Porte le marqueur **de l'instantané** à restituer et indique si la
  ///   restitution a EFFECTIVEMENT changé la base locale (`restitue`). Sans ce
  ///   drapeau, un test ne pourrait pas distinguer « le marqueur était déjà
  ///   identique » de « le marqueur a été correctement remplacé » — c'est
  ///   précisément le défaut des tests E1/E6 relevé par l'audit.
  @visibleForTesting
  DecisionElo? get derniereDecisionEloPourTest => _decisionElo;
  DecisionElo? _decisionElo;

  /// ★ É4-B3 §5 — DIAGNOSTIC TRI-ORIGINE DES INCOHÉRENCES RÉFÉRENTIELLES.
  ///
  /// Renseigné à CHAQUE tentative de restauration, y compris lorsque celle-ci
  /// est refusée. Clés : `preexistante_locale`, `preexistante_instantane`,
  /// `preexistante_constatee`, `introduite_par_operation`, et les trois
  /// compteurs bruts. `null` tant qu'aucune restauration n'a été tentée.
  @visibleForTesting
  Map<String, List<String>>? dernierDiagnosticIncoherencesPourTest;

  /// ★ ARB-26 — MARQUEUR DE NON-MESURE, DISTINCT D'UNE MESURE VIDE.
  ///
  ///   `[MESURÉ]` avant la correction ARB-26 : le diagnostic n'était construit
  ///   qu'en fin de parcours nominal. Une liste VIDE signifiait donc aussi bien
  ///   « aucun contrôle n'a rien trouvé » que « aucun contrôle n'a été
  ///   exécuté » — deux affirmations opposées portées par la même valeur.
  ///   Une liste vide ne doit plus jamais être ambiguë : ce littéral la
  ///   remplace quand la mesure n'a pas eu lieu.
  static const String kDiagnosticNonMesure =
      'NON MESURÉ — contrôle non atteint';

  /// ★ ARB-26 — DIAGNOSTIC D'UNE OPÉRATION REFUSÉE AVANT TOUTE MESURE.
  ///
  ///   Cas d'usage : la garde « source et destination identiques », qui refuse
  ///   avant même l'ouverture de l'instantané. Aucune mesure n'existe, et
  ///   laisser le champ à `null` — ou, pire, à la valeur d'une opération
  ///   précédente — rendrait le refus indistinguable d'une absence de contrôle.
  static Map<String, List<String>> diagnosticNonMesure(String motif) =>
      <String, List<String>>{
        'preexistante_locale': const <String>[kDiagnosticNonMesure],
        'preexistante_instantane': const <String>[kDiagnosticNonMesure],
        'preexistante_constatee': const <String>[kDiagnosticNonMesure],
        'introduite_par_operation': const <String>[kDiagnosticNonMesure],
        'mesures_effectuees': <String>['aucune — $motif'],
        'mesure_locale_avant': const <String>[kDiagnosticNonMesure],
        'mesure_instantane': const <String>[kDiagnosticNonMesure],
        'mesure_apres_remplacement': const <String>[kDiagnosticNonMesure],
      };

  /// ★ É4-B3 — VERSION DU SCHÉMA DÉCLARÉE PAR L'INSTANTANÉ.
  ///
  /// Lue par `PRAGMA user_version` sur l'instantané OUVERT EN LECTURE SEULE,
  /// donc **avant toute écriture** sur la base cible. `[MESURÉ]` cette lecture
  /// est possible en `readOnly`, et `[MESURÉ]` `PRAGMA user_version` est
  /// transactionnel : une restauration annulée ne peut pas laisser derrière
  /// elle une version incohérente.
  ///
  /// Rend `null` si l'instantané ne déclare aucune version (base créée hors de
  /// `DepotSqlite`), ce qui est un cas **refusé** par l'appelant.
  Future<int?> _versionInstantane(Database source) async {
    final lignes = await source.rawQuery('PRAGMA user_version');
    if (lignes.isEmpty) return null;
    final brut = lignes.first['user_version'];
    if (brut is! int) return null;
    return brut;
  }

  /// ★ É4-B3 §5 — SIGNAL INTERNE DE REFUS DIFFÉRÉ.
  ///
  ///   Il ne sert QU'À annuler la transaction : il n'est jamais rendu à
  ///   l'appelant, qui reçoit un `StateError` motivé par le diagnostic
  ///   tri-origine (voir `dernierDiagnosticIncoherencesPourTest`).
  ///   Le refus reste donc NON DESTRUCTIF : la transaction est annulée et
  ///   rien n'est conservé.
  /// ★ É4-B3 §4 — STRUCTURE RÉELLE : inventaire des colonnes d'une base.
  ///
  /// Rend, pour chaque table (hors `sqlite_%` et `android_%`), la liste brute
  /// des lignes de `PRAGMA table_info` : `name`, `type`, `notnull`, `pk`.
  ///
  /// `[MESURÉ]` `PRAGMA table_info` est lisible sur une base ouverte en
  /// `readOnly` et ne modifie rien : l'inventaire de l'instantané peut donc
  /// être pris avant toute écriture.
  Future<Map<String, List<Map<String, Object?>>>> _colonnes(Database db) async {
    final tables = <String>[
      for (final r in await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' "
        "AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'android_%' "
        "ORDER BY name",
      ))
        '${r['name']}',
    ];
    final inventaire = <String, List<Map<String, Object?>>>{};
    for (final table in tables) {
      inventaire[table] = await db.rawQuery('PRAGMA table_info("$table")');
    }
    return inventaire;
  }

  /// Normalisation d'un type déclaré : `PRAGMA table_info` rend le type tel
  /// qu'écrit dans le `CREATE TABLE`, casse et espaces compris.
  static String _typeNormalise(Object? type) =>
      '${type ?? ""}'.toUpperCase().replaceAll(RegExp(r'\s+'), ' ').trim();

  /// ★ É4-B3 §4 — COMPARAISON DE STRUCTURE : UN NUMÉRO DE VERSION NE SUFFIT PAS.
  ///
  ///   ════════════════════════════════════════════════════════════════════
  ///   POURQUOI CE CONTRÔLE EXISTE
  ///   ════════════════════════════════════════════════════════════════════
  ///
  ///   Le contrôle de version (`PRAGMA user_version`) est NÉCESSAIRE mais
  ///   INSUFFISANT. `PRAGMA user_version` est un ENTIER LIBRE : rien dans le
  ///   moteur SQLite n'impose qu'il décrive la structure réelle du fichier.
  ///   Un fichier peut donc annoncer `user_version = 4` et contenir tout autre
  ///   chose — un autre schéma, un schéma tronqué, une table renommée.
  ///
  ///   `[DÉRIVÉ]` Accepter un tel fichier ne provoquerait pas un refus
  ///   franc : l'insertion se ferait colonne par colonne depuis
  ///   `source.query(table)`. Une colonne absente de l'instantané serait donc
  ///   silencieusement laissée à sa valeur par défaut, ou provoquerait un
  ///   `NOT NULL constraint failed` au milieu du remplacement. Une colonne en
  ///   trop dans l'instantané provoquerait « no such column » — c'est-à-dire
  ///   une panne APRÈS le vidage du périmètre. Les deux sont exactement ce que
  ///   le contrat interdit : une écriture avant démonstration de sûreté.
  ///
  ///   ════════════════════════════════════════════════════════════════════
  ///   CE QUI EST COMPARÉ, ET CE QUI N'EST PAS COMPARÉ
  ///   ════════════════════════════════════════════════════════════════════
  ///
  ///   Comparé, table par table (sur l'ensemble des tables du schéma LOCAL) :
  ///     * présence de la table dans l'instantané ;
  ///     * ensemble des noms de colonnes, dans LES DEUX SENS (une colonne
  ///       manquante et une colonne inconnue sont deux incompatibilités
  ///       distinctes) ;
  ///     * type déclaré de chaque colonne commune, normalisé ;
  ///     * contrainte `NOT NULL` et appartenance à la clé primaire.
  ///
  ///   NON comparé, et c'est délibéré : les `DEFAULT`, les index et les
  ///   déclencheurs. Un `DEFAULT` différent ne casse aucune insertion puisque
  ///   l'insertion fournit explicitement toutes les colonnes ; les index et
  ///   déclencheurs appartiennent à la base CIBLE (ils ne sont pas remplacés),
  ///   donc leur absence dans l'instantané n'a aucun effet sur l'opération.
  ///   Les déclarer « incompatibles » serait un refus sans objet.
  ///
  ///   ⚠️ CE CONTRÔLE NE DISPENSE DE RIEN : il s'ajoute au contrôle de version,
  ///      il ne le remplace pas. Les deux refus coexistent.
  Future<List<String>> _structureIncompatible(
    Database source,
    List<String> perimetre,
  ) async {
    final locale = await _colonnes(_base);
    final instantane = await _colonnes(source);
    final ecarts = <String>[];

    // ⚠️ LA COMPARAISON PORTE SUR LE PÉRIMÈTRE RESTAURÉ, PAS SUR TOUTES LES
    //    TABLES LOCALES. Une table présente en local et ABSENTE de
    //    l'instantané est le cas NORMAL « conservees » d'É4-B1/É4-B2 : elle
    //    n'est pas écrasée, donc son absence de l'instantané n'est pas une
    //    incompatibilité mais une conservation. La traiter comme un écart
    //    transformerait chaque restauration partielle en refus.
    final aComparer = perimetre.toSet();
    for (final entree in locale.entries) {
      if (!aComparer.contains(entree.key)) continue;
      final table = entree.key;
      final colonnesLocale = entree.value;
      final colonnesInstantane = instantane[table];
      if (colonnesInstantane == null) {
        ecarts.add('table « $table » ABSENTE de l\'instantané');
        continue;
      }
      final nomsLocale = <String>[for (final c in colonnesLocale) '${c['name']}'];
      final nomsInstantane = <String>[
        for (final c in colonnesInstantane) '${c['name']}',
      ];
      final manquantes =
          nomsLocale.where((n) => !nomsInstantane.contains(n)).toList();
      final enTrop =
          nomsInstantane.where((n) => !nomsLocale.contains(n)).toList();
      if (manquantes.isNotEmpty) {
        ecarts.add('« $table » : colonne(s) ABSENTE(S) de l\'instantané '
            '$manquantes (elles prendraient leur valeur par défaut, ou '
            'feraient échouer un NOT NULL)');
      }
      if (enTrop.isNotEmpty) {
        ecarts.add('« $table » : colonne(s) INCONNUE(S) du schéma local '
            '$enTrop (l\'insertion échouerait sur « no such column » après le '
            'vidage du périmètre)');
      }

      final parNom = <String, Map<String, Object?>>{
        for (final c in colonnesInstantane) '${c['name']}': c,
      };
      for (final c in colonnesLocale) {
        final nom = '${c['name']}';
        final autre = parNom[nom];
        if (autre == null) continue; // déjà signalée ci-dessus
        final typeLocal = _typeNormalise(c['type']);
        final typeInstantane = _typeNormalise(autre['type']);
        if (typeLocal != typeInstantane) {
          ecarts.add('« $table ».$nom : type « $typeInstantane » dans '
              'l\'instantané, « $typeLocal » attendu');
        }
        if ((c['notnull'] ?? 0) != (autre['notnull'] ?? 0)) {
          ecarts.add('« $table ».$nom : contrainte NOT NULL différente '
              '(${autre['notnull'] ?? 0} dans l\'instantané, '
              '${c['notnull'] ?? 0} attendu)');
        }
        if ((c['pk'] ?? 0) != (autre['pk'] ?? 0)) {
          ecarts.add('« $table ».$nom : appartenance à la clé primaire '
              'différente');
        }
      }
    }
    return ecarts;
  }

  /// ★ É4-B3 — RÉÉVALUATION DE `elo_bascule_v1` SUR LES DONNÉES RESTAURÉES.
  ///
  ///   ════════════════════════════════════════════════════════════════════
  ///   CE QUE LE MARQUEUR EST, ET CE QU'IL N'EST PAS
  ///   ════════════════════════════════════════════════════════════════════
  ///
  ///   `[MESURÉ]` `elo_bascule_v1` est écrit par `BasculeElo._poserMarqueur`
  ///   (`bascule_elo.dart:550-566`) avec le contenu
  ///   `{etat, date, nb_lignes, source, schema}` — donc `nb_lignes` = nombre
  ///   de ratings produits par la bascule, et `etat` = son état. Il est lu par
  ///   `lireMarqueur` (`:168-179`), qui traite un marqueur ILLISIBLE comme
  ///   ABSENT.
  ///
  ///   `[DÉRIVÉ]` Ce marqueur n'est PAS une autorisation d'exécuter la
  ///   bascule : c'est une TRACE. Rien dans le moteur ELO ne le relit pour
  ///   décider d'exécuter la conversion. Sa conservation ou son écrasement ne
  ///   peut donc provoquer **ni conversion manquante, ni conversion répétée**.
  ///
  ///   ⚠️ CE QUE JE NE FAIS PAS : je n'écris AUCUNE valeur fabriquée dans ce
  ///      marqueur. Y inscrire le nombre de lignes restaurées affirmerait une
  ///      conversion qui n'a peut-être pas eu lieu — la donnée inventée que la
  ///      consigne interdit. Le marqueur ne peut donc pas être « recalculé ».
  ///
  ///   ════════════════════════════════════════════════════════════════════
  ///   CE QUI EST FAIT : mesurer et exposer l'incohérence, sans la corriger
  ///   ════════════════════════════════════════════════════════════════════
  ///
  ///   Le risque réel n'est pas le marqueur, c'est l'écart entre la trace et
  ///   les ratings effectivement restaurés. Cet écart est mesuré et publié
  ///   dans `meta_reevaluees` : marqueur cohérent, incohérent, absent, ou
  ///   illisible. Aucun des acquis ELO n'est altéré.
  ///
  ///   ⚠️ SI UN COMPORTEMENT AUTOMATIQUE EST VOULU, il faut une décision
  ///      métier explicite. **ARB-24 la fournit** : voir [_politiqueElo].

  /// ★ ARB-24 — POLITIQUE DE COHÉRENCE DU MARQUEUR ELO.
  ///
  ///   ════════════════════════════════════════════════════════════════════
  ///   CE QUE L'ARBITRAGE DEMANDE
  ///   ════════════════════════════════════════════════════════════════════
  ///
  ///   Le simple signalement suivi d'un usage normal n'est PAS retenu.
  ///   Il faut, avant d'autoriser la restauration, établir la cohérence entre
  ///   la trace `elo_bascule_v1` et les ratings RÉELLEMENT restaurés :
  ///
  ///     * **Cas A — cohérence démontrée** → restauration autorisée.
  ///     * **Cas B — cohérence rétablissable avec certitude** → traitement
  ///       ciblé de la seule métadonnée, autorisé, dès lors que les données
  ///       authentiques de l'instantané permettent de déterminer SANS
  ///       AMBIGUÏTÉ le marqueur correspondant réellement à l'état restauré.
  ///     * **Cas C — cohérence indémontrable** → **REFUS NON DESTRUCTIF**.
  ///
  ///   ════════════════════════════════════════════════════════════════════
  ///   COMMENT LE CAS B EST DÉCIDÉ — ET POURQUOI SI PEU DE CHOSES Y ENTRENT
  ///   ════════════════════════════════════════════════════════════════════
  ///
  ///   « Rétablissable avec certitude » exige que le marqueur correct soit
  ///   DÉDUCTIBLE des données de l'instantané. Or `[MESURÉ]` un instantané
  ///   produit par `VACUUM INTO` emporte `meta`. Le marqueur restauré est donc
  ///   EXACTEMENT celui que l'instantané portait : il est authentique, pas
  ///   déduit. Deux issues seulement :
  ///
  ///     * le marqueur de l'instantané est LISIBLE et son `nb_lignes` égale le
  ///       nombre de ratings de l'instantané → **Cas A** (rien à faire) ;
  ///     * le marqueur de l'instantané est LISIBLE et `nb_lignes` diffère du
  ///       nombre de ratings de l'instantané → **Cas C**. Ce désaccord est
  ///       INTERNE à la sauvegarde : aucune donnée ne dit lequel des deux
  ///       ment. Le « corriger » serait choisir au hasard la moitié à
  ///       réécrire — donc fabriquer une valeur (§ Cas C interdit).
  ///     * le marqueur de l'instantané est ABSENT ou ILLISIBLE → **Cas C**.
  ///       Fabrication interdite, et « déclencher une conversion sans preuve »
  ///       l'est aussi : il n'existe aucune preuve que la conversion a eu
  ///       lieu ou non.
  ///     * AUCUN rating dans l'instantané ET marqueur absent → **Cas A** par
  ///       vacuité : il n'y a rien à décrire, et l'absence de trace est
  ///       exactement ce qu'une installation sans ELO porte déjà.
  ///
  ///   ⚠️ CE CAS « AUCUN RATING, MARQUEUR ABSENT » N'EST PAS UNE FABRICATION :
  ///      on ne crée AUCUNE clé. On constate que l'état restauré (zéro rating)
  ///      est décrit par l'absence de trace, qui est l'état natif du dépôt.
  ///
  ///   ════════════════════════════════════════════════════════════════════
  ///   CE QUI N'EST JAMAIS FAIT
  ///   ════════════════════════════════════════════════════════════════════
  ///
  ///   Aucune valeur ELO, aucun coefficient, aucune formule, aucun mécanisme
  ///   d'apprentissage n'est touché. Aucune conversion n'est déclenchée ni
  ///   répétée. Aucun marqueur n'est inventé.
  ///
  ///   [rollbackTechnique] distingue le ROLLBACK TECHNIQUE (retour à un
  ///   instantané connu, on veut l'état EXACT de cet instantané) de la
  ///   RESTAURATION VOLONTAIRE (l'utilisateur choisit une sauvegarde). La
  ///   distinction ne change pas la politique de cohérence — les trois cas
  ///   s'appliquent identiquement — mais elle est publiée au diagnostic, sans
  ///   quoi les deux opérations seraient indiscernables dans les rapports.
  /// ★ AUDIT §2 — CONSTRUIT LA DÉCISION, SANS RIEN ÉCRIRE.
  ///
  ///   La fonction ne fait que MESURER et DÉCIDER. L'écriture est faite par
  ///   [_restituerMarqueurElo], après le remplacement du périmètre : c'est le
  ///   seul ordre qui garantisse que le marqueur écrit décrit les ratings
  ///   réellement présents dans la base locale.
  Future<DecisionElo> _deciderElo({
    required Database source,
    required bool rollbackTechnique,
  }) async {
    metaReevaluees.clear();

    // ── MESURES PRISES SUR L'INSTANTANÉ, PAS SUR LA BASE LOCALE ──────────
    //
    //   C'est la correction décisive : la version précédente interrogeait
    //   `_executeur` (la base locale) À L'INTÉRIEUR de la transaction, mais
    //   AVANT le remplacement des tables. Elle mesurait donc l'état d'AVANT
    //   la restauration, et publiait un diagnostic qui ne parlait pas des
    //   données restaurées. `[MESURÉ]` : l'appel était situé avant la boucle
    //   `ordreSuppression`. Les mesures ci-dessous portent sur `source`, qui
    //   est la seule autorité sur ce qui va être écrit.
    final marqueurSource = await _marqueurEloDe(source);
    final ratingsSource = await _compterRatings(source);

    // ★ AUDIT §2 — LA VALEUR AUTHENTIQUE À RESTITUER, ET ELLE SEULE.
    //
    //   On lit la LIGNE ENTIÈRE (`cle`, `valeur`, `maj_le`) pour la réécrire
    //   telle quelle. Ce n'est pas une valeur « recalculée », ni « normalisée »,
    //   ni « réparée » : c'est la trace de l'instantané, à l'octet près.
    //
    //   ⚠️ Une trace PRÉSENTE mais ILLISIBLE est elle aussi restituée TELLE
    //      QUELLE. `BasculeElo.lireMarqueur` la traite comme absente à la
    //      lecture — c'est le contrat historique, et le reproduire à
    //      l'identique est la seule façon de ne pas changer le comportement du
    //      moteur. La « réparer » en l'effaçant ou en la remplaçant
    //      fabriquerait une valeur.
    final entreeSource = await _entreeMeta(source, 'elo_bascule_v1');
    final motif = <String>[];

    // ── ABSENCE DE MARQUEUR = ÉTAT NATIF LÉGITIME → Cas A ────────────────
    //
    //   ★ CORRECTION D'UNE ERREUR DE CONCEPTION, MESURÉE PAR LA
    //     NON-RÉGRESSION (`raccordement_backup_test`, `reprise_restauration`).
    //
    //   Ma première version traitait « des ratings existent mais aucun
    //   marqueur n'est posé » comme une incohérence (Cas C) et REFUSAIT. C'est
    //   FAUX, et le code du moteur le démontre : `upsertElo` écrit des
    //   `elo_ratings` sans jamais passer par `BasculeElo`. Le marqueur
    //   `elo_bascule_v1` ne trace QUE la migration depuis `prefs` ; son
    //   absence signifie « cette migration n'a pas eu lieu ici », pas « les
    //   ratings sont faux ».
    //
    //   `[MESURÉ]` `BasculeElo.determinerEtat` traite d'ailleurs explicitement
    //   ce cas, et sans danger : marqueur absent + `prefs` vide → état
    //   `premiereInstallation`, donc AUCUNE migration n'est rejouée. Refuser
    //   la restauration ici bloquait des états parfaitement normaux — dont le
    //   RETOUR ARRIÈRE, qui est le filet de sécurité de l'application.
    if (marqueurSource == null) {
      final corrompu = await _marqueurEloCorrompu(source);
      final quoi = corrompu
          ? 'trace PRÉSENTE mais ILLISIBLE'
          : (ratingsSource == 0
              ? 'aucun rating et aucun marqueur'
              : '$ratingsSource rating(s) et aucun marqueur');
      final explication = corrompu
          ? 'La valeur est restituée TELLE QUELLE, jamais réparée, jamais '
              'inventée, aucune conversion déclenchée.'
          : 'L\'absence de trace est un état NATIF (le marqueur ne trace que '
              'la migration depuis prefs ; les ratings peuvent être écrits '
              'sans elle). Aucune clé créée, aucune valeur fabriquée, aucune '
              'conversion déclenchée.';
      motif.add(
        'elo_bascule_v1 : $quoi dans l\'instantané → Cas A. $explication',
      );
      metaReevaluees.addAll(motif);
      return DecisionElo(
        classe: 'A',
        marqueurSource: entreeSource,
        nbRatingsSource: ratingsSource,
        motif: motif,
      );
    }

    final nbLignes = marqueurSource['nb_lignes'];
    final etat = '${marqueurSource['etat'] ?? "?"}';

    if (nbLignes is int && nbLignes == ratingsSource) {
      motif.add(
        'elo_bascule_v1 : COHÉRENT dans l\'instantané — trace « $etat » '
        'annonce $nbLignes ligne(s), l\'instantané en contient '
        '$ratingsSource → Cas A. Trace authentique restituée telle quelle.',
      );
    } else {
      // ── LE NOMBRE DU MARQUEUR N'EST PAS UNE CONTRAINTE D'ÉGALITÉ ────────
      //
      //   ★ CORRECTION D'UNE INVARIANTE INVENTÉE, tranchée par ARB-24 §2 :
      //     « ne pas utiliser le nombre de ratings enregistré historiquement
      //     dans le marqueur comme une obligation d'égalité permanente avec le
      //     nombre actuel de ratings. Le contenu de la base peut évoluer après
      //     la création du marqueur. »
      //
      //   C'est exact, et le moteur le confirme : `nb_lignes` est une TRACE
      //   HISTORIQUE posée au moment de la bascule, pas un compteur à tenir à
      //   jour. `determinerEtat` ne le lit JAMAIS pour décider — il ne lit que
      //   l'`etat` du marqueur et la présence de ratings dans `prefs`.
      //
      //   Un écart entre `nb_lignes` et le nombre actuel est donc SIGNALÉ comme
      //   information, jamais traité comme un refus.
      motif.add(
        'elo_bascule_v1 : trace « $etat » annonce '
        '${nbLignes ?? "un nombre inconnu"} ligne(s) lors de la bascule, '
        'l\'instantané en contient $ratingsSource. Écart SIGNALÉ seulement : '
        '`nb_lignes` est une trace historique, PAS une contrainte d\'égalité '
        '(`determinerEtat` ne la lit pas). Trace restituée telle quelle.',
      );
    }
    metaReevaluees.addAll(motif);
    return DecisionElo(
      classe: 'A',
      marqueurSource: entreeSource,
      nbRatingsSource: ratingsSource,
      motif: motif,
    );
  }

  /// ★ AUDIT §2 — RESTITUE LE MARQUEUR ELO DE L'INSTANTANÉ DANS LA BASE LOCALE.
  ///
  ///   Appelée APRÈS le remplacement du périmètre et AVANT le contrôle final de
  ///   clés étrangères, DANS la transaction : un échec annule tout.
  ///
  ///   Sans cette restitution, `meta` étant exclue du périmètre (É4-B3), le
  ///   marqueur local survivait au remplacement des ratings : la base locale
  ///   finissait avec les ratings de l'instantané et le marqueur de l'ancien
  ///   état. C'était le défaut signalé par l'audit indépendant.
  ///
  ///   [rollbackTechnique] ne change PAS la décision de cohérence — la
  ///   restitution fidèle est la bonne politique dans les deux cas. Ce qui
  ///   change, c'est ce qu'on a le droit de faire EN PLUS (voir ARB-27) : le
  ///   retour arrière ne réinitialise pas les curseurs de balayage, parce que
  ///   l'état antérieur auquel il revient les avait dans l'état où ils étaient.
  Future<void> _restituerMarqueurElo(DecisionElo decision) async {
    final local = await _entreeMeta(_executeur, 'elo_bascule_v1');
    final source = decision.marqueurSource;

    // Comparaison sur la VALEUR : `maj_le` peut différer sans que la trace
    // elle-même ait changé de sens. On réécrit quand la valeur diffère, ou
    // quand la présence diffère — c'est la restitution de l'ÉTAT.
    final identique = (local == null && source == null) ||
        (local != null &&
            source != null &&
            '${local['valeur']}' == '${source['valeur']}');
    if (identique) {
      decision.restitue = false;
      return;
    }

    await _restituerMeta(_executeur, 'elo_bascule_v1', source);
    decision.restitue = true;
  }

  /// Lit le marqueur `elo_bascule_v1` d'une base, avec la MÊME règle que
  /// `BasculeElo.lireMarqueur` : illisible = absent. Rend `null` si la table
  /// `meta` n'existe pas (instantané d'un schéma sans métadonnées).
  /// ★ ARB-24 — LE MARQUEUR EST-IL PRÉSENT MAIS ILLISIBLE ?
  ///
  ///   Distinction indispensable : « ligne ABSENTE » (état natif, Cas A) et
  ///   « ligne PRÉSENTE mais indéchiffrable » (trace corrompue, Cas C) ne
  ///   veulent pas dire la même chose. `lireMarqueur` les confond en les
  ///   traitant toutes deux comme absentes ; ici la différence est MESURÉE,
  ///   parce que ARB-24 demande de refuser une incohérence indémontrable —
  ///   or une trace corrompue est précisément cela.
  Future<bool> _marqueurEloCorrompu(Database db) async {
    List<Map<String, Object?>> lignes;
    try {
      lignes = await db.query(
        'meta',
        columns: <String>['valeur'],
        where: 'cle = ?',
        whereArgs: <Object?>['elo_bascule_v1'],
        limit: 1,
      );
    } catch (_) {
      return false; // pas de table meta : pas de trace du tout
    }
    if (lignes.isEmpty) return false;
    final brut = '${lignes.first['valeur'] ?? ""}';
    if (brut.trim().isEmpty) return false; // vide = pas de trace
    try {
      final decode = jsonDecode(brut);
      return decode is! Map;
    } catch (_) {
      return true; // présente mais indéchiffrable
    }
  }

  Future<Map<String, Object?>?> _marqueurEloDe(Database db) async {
    List<Map<String, Object?>> lignes;
    try {
      lignes = await db.query(
        'meta',
        columns: <String>['valeur'],
        where: 'cle = ?',
        whereArgs: <Object?>['elo_bascule_v1'],
        limit: 1,
      );
    } catch (_) {
      return null; // table absente : aucune trace, pas une erreur
    }
    if (lignes.isEmpty) return null;
    final brut = '${lignes.first['valeur'] ?? ""}';
    if (brut.trim().isEmpty) return null;
    try {
      final decode = jsonDecode(brut);
      if (decode is! Map) return null;
      return <String, Object?>{for (final e in decode.entries) '${e.key}': e.value};
    } catch (_) {
      return null;
    }
  }

  /// Compte les ratings d'une base, `0` si la table est absente.
  Future<int> _compterRatings(Database db) async {
    try {
      final r = await db.rawQuery('SELECT COUNT(*) AS n FROM elo_ratings');
      return int.tryParse('${r.first['n'] ?? 0}') ?? 0;
    } catch (_) {
      return 0;
    }
  }

  /// ★ AUDIT §2 — LIT UNE LIGNE ENTIÈRE DE `meta`, PAS SEULEMENT SA VALEUR.
  ///
  ///   La restitution d'une métadonnée exige les TROIS colonnes du DDL réel
  ///   (`schema_sqlite.dart:38-42`) : `cle` (PK), `valeur` (TEXT NOT NULL) et
  ///   `maj_le` (TEXT NOT NULL). Ne restituer que `valeur` réécrirait `maj_le`
  ///   avec l'heure de la restauration — c'est-à-dire daterait la trace de
  ///   l'opération qui l'a déplacée au lieu de l'instant où elle a été écrite.
  ///   La preuve temporelle serait falsifiée.
  ///
  ///   Rend `null` si la clé est absente ou si la table `meta` n'existe pas
  ///   (instantané d'un schéma sans métadonnées) : dans les deux cas il n'y a
  ///   **aucune valeur authentique à restituer**, ce qui n'est pas une erreur.
  Future<Map<String, Object?>?> _entreeMeta(
    DatabaseExecutor db,
    String cle,
  ) async {
    List<Map<String, Object?>> lignes;
    try {
      lignes = await db.query(
        'meta',
        columns: <String>['cle', 'valeur', 'maj_le'],
        where: 'cle = ?',
        whereArgs: <Object?>[cle],
        limit: 1,
      );
    } catch (_) {
      return null;
    }
    if (lignes.isEmpty) return null;
    return <String, Object?>{
      'cle': cle,
      'valeur': '${lignes.first['valeur'] ?? ""}',
      'maj_le': '${lignes.first['maj_le'] ?? ""}',
    };
  }

  /// ★ AUDIT §2 — RESTITUE UNE CLÉ DE `meta` **TELLE QU'ELLE ÉTAIT**, ou son
  ///   ABSENCE.
  ///
  ///   `entree == null` signifie « la clé était absente de la source » : la
  ///   restitution fidèle de cet état est la **suppression** de la ligne
  ///   locale. Ne rien faire laisserait coexister une trace locale avec des
  ///   données qui ne sont pas les siennes — exactement le défaut que l'audit
  ///   a identifié.
  ///
  ///   ⚠️ Ce n'est PAS une écriture inventée : la valeur écrite est **celle de
  ///      la source**, octet pour octet, et `maj_le` est **celui de la
  ///      source**. Aucune donnée n'est fabriquée.
  Future<void> _restituerMeta(
    DatabaseExecutor db,
    String cle,
    Map<String, Object?>? entree,
  ) async {
    if (entree == null) {
      await db.delete('meta', where: 'cle = ?', whereArgs: <Object?>[cle]);
      return;
    }
    await db.insert('meta', entree, conflictAlgorithm: ConflictAlgorithm.replace);
  }


  /// ★ AUDIT §4 (ARB-27 B) — RESTITUE `meta` À L'IDENTIQUE DEPUIS LA SOURCE.
  ///
  ///   `meta` est exclue du périmètre de remplacement (É4-B3). Un RETOUR
  ///   ARRIÈRE TECHNIQUE doit pourtant rendre l'état antérieur tel qu'il était,
  ///   métadonnées comprises — audit §4 B : « restituer fidèlement les données
  ///   authentiques ET les métadonnées de l'état antérieur, y compris le
  ///   marqueur ELO ou sa réelle absence ».
  ///
  ///   Comportement, sans exception :
  ///     • clé présente dans la source → réécrite avec les TROIS colonnes
  ///       (`cle`, `valeur`, `maj_le`), à l'octet près ;
  ///     • clé absente de la source mais présente localement → SUPPRIMÉE ;
  ///     • clé de protocole (`kMetaExcluesDeLaRestitutionFidele`) → NON
  ///       TOUCHÉE, quel que soit son état dans la source.
  ///
  ///   Le troisième point est le seul écart, et il est nécessaire : sans lui,
  ///   la restitution réécrirait `restauration_en_cours` avec la valeur de
  ///   l'instantané, donc ré-armerait le marqueur que la reprise vient
  ///   d'effacer.
  ///
  ///   Rend le nombre de clés écrites et supprimées, pour le diagnostic.
  Future<({int ecrites, int supprimees})> _restituerMetaPerimetre(
    DatabaseExecutor source,
  ) async {
    // Source sans table `meta` : rien à restituer, et surtout rien à supprimer
    // (une source amputée n'est pas une preuve d'absence).
    final existe = await source.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table' AND name='meta'",
    );
    if (existe.isEmpty) {
      return (ecrites: 0, supprimees: 0);
    }

    final local = await _executeur.query('meta', columns: <String>['cle']);
    final clesLocales = <String>{
      for (final l in local) '${l['cle']}',
    };
    final lignesSource = await source.query('meta');
    final clesSource = <String>{
      for (final l in lignesSource)
        if (!kMetaExcluesDeLaRestitutionFidele.contains('${l['cle']}'))
          '${l['cle']}',
    };

    var ecrites = 0;
    for (final ligne in lignesSource) {
      final cle = '${ligne['cle']}';
      if (kMetaExcluesDeLaRestitutionFidele.contains(cle)) continue;
      await _executeur.insert(
        'meta',
        ligne,
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      ecrites++;
    }

    var supprimees = 0;
    for (final cle in clesLocales) {
      if (kMetaExcluesDeLaRestitutionFidele.contains(cle)) continue;
      if (clesSource.contains(cle)) continue;
      await _executeur.delete('meta', where: 'cle = ?', whereArgs: <Object?>[cle]);
      supprimees++;
    }

    return (ecrites: ecrites, supprimees: supprimees);
  }

  Future<void> restaurerDepuisInstantane(
    String cheminInstantane, {
    bool verifierClesEtrangeres = true,
    bool accepterMigrationAscendante = false,
    bool rollbackTechnique = false,
  }) {
    // ★ AUDIT §10 (N3a) — LA CIBLE EST CETTE BASE LOCALE, PAS L'INSTANTANÉ.
    //
    //   Deux restaurations VISANT LA MÊME BASE sont donc sérialisées, que
    //   l'instantané soit le même ou non, et quel que soit le nombre
    //   d'instances de `DepotSqlite` en jeu. C'est la garantie que la mesure
    //   `_sonde_n3a_test.dart` a montrée comme seulement INCIDENTE avant cette
    //   correction (elle venait du `transaction()` interne de sqflite).
    //
    //   ⚠️ La sérialisation couvre l'OUVERTURE de l'instantané elle-même, pas
    //      seulement la transaction d'écriture : la fenêtre mesurée de
    //      `:3170` (ouverture) à `:3388` (transaction) aurait sinon laissé
    //      deux appelants lire l'instantané en même temps. La lecture
    //      simultanée est inoffensive ; c'est l'entrelacement des ÉCRITURES
    //      qui ne l'est pas — et il est, lui, entièrement couvert ici.

    // ★ AUDIT §1a (nouveau tour) — LA CIBLE ET LA SOURCE NE PEUVENT PAS ÊTRE
    //   LE MÊME FICHIER. MESURÉ AVANT CORRECTION : cet appel ne produisait
    //   AUCUN refus. Il bloquait 30 secondes (`Warning database has been
    //   locked for 0:00:10`), puis levait un `TimeoutException`. C'est le pire
    //   des deux mondes : ni protection, ni message compréhensible — et, en
    //   production, l'application restait figée au lieu de refuser proprement.
    //
    //   La comparaison se fait sur la clé NORMALISÉE (`_clePropriete`), la même
    //   que celle du registre de propriété : deux écritures différentes du même
    //   chemin (`dir/./x.db` et `dir/x.db`) doivent être reconnues comme un
    //   seul et même fichier, sinon la garde serait contournable par la simple
    //   graphie du chemin.
    // ★ ARB-26 — ISOLATION ENTRE OPÉRATIONS.
    //
    //   Le diagnostic de l'opération PRÉCÉDENTE ne doit jamais pouvoir être lu
    //   comme celui de celle-ci. Un état « NON MESURÉ » est donc posé AVANT
    //   toute chose : aucune lecture, y compris pendant l'exécution, ne peut
    //   tomber sur la valeur laissée par une autre opération. `null` ne
    //   conviendrait pas : il ne distingue pas « jamais tenté » de « en cours ».
    dernierDiagnosticIncoherencesPourTest = diagnosticNonMesure(
      'opération démarrée, aucune mesure encore publiée',
    );

    if (_clePropriete(cheminInstantane) == _clePropriete(chemin)) {
      // ★ ARB-26 — le refus ci-dessous précède TOUTE mesure : il doit être
      //   publié comme « non mesuré », jamais comme « aucun problème trouvé ».
      dernierDiagnosticIncoherencesPourTest = diagnosticNonMesure(
        'refus avant mesure : source et destination désignent le même fichier',
      );
      throw ArgumentError(
        'restauration refusée : la source et la destination désignent le MÊME '
        'fichier (« ${p.basename(chemin)} »). Restaurer une base depuis '
        'elle-même écrirait dans sa propre source de vérité.',
      );
    }

    return _serialiseParCible(
      chemin,
      () => _restaurerDepuisInstantaneSousVerrou(
        cheminInstantane,
        verifierClesEtrangeres: verifierClesEtrangeres,
        accepterMigrationAscendante: accepterMigrationAscendante,
        rollbackTechnique: rollbackTechnique,
      ),
    );
  }

  /// Corps réel de la restauration. Toujours exécuté sous
  /// `_serialiseParCible(chemin, …)` : ne jamais l'appeler directement.
  Future<void> _restaurerDepuisInstantaneSousVerrou(
    String cheminInstantane, {
    bool verifierClesEtrangeres = true,
    bool accepterMigrationAscendante = false,
    bool rollbackTechnique = false,
  }) async {
    // ★ É4-B3 — LA SOURCE PEUT DEVENIR UNE COPIE MIGRÉE, JAMAIS L'ORIGINAL.
    //
    //   Elle est donc mutable : si l'instantané est ANTÉRIEUR au schéma
    //   courant, c'est une COPIE TEMPORAIRE migrée qui est lue. L'instantané
    //   fourni par l'appelant n'est JAMAIS réécrit — c'est la sauvegarde, et
    //   une restauration ne doit pas modifier ce qu'elle restaure.
    //
    // ★ AUDIT §10 (N3b) — LA CONNEXION DE LECTURE EST PARTAGÉE ET COMPTÉE.
    //
    //   `[MESURÉ]` deux `openDatabase` simultanés sur le même fichier rendent
    //   la MÊME poignée (`identical == true`), et `close()` de l'une casse
    //   l'autre. Le `finally` fermait donc la connexion sous les pieds d'un
    //   autre appelant → `database_closed` à `:3675`. La poignée est désormais
    //   obtenue par `_ouvrirInstantanePartage`, qui ne la ferme qu'au dernier
    //   partant.
    Database source = await _ouvrirInstantanePartage(_factory, cheminInstantane);
    // Chemin sur lequel cette invocation détient une part, `null` si aucune.
    String? cheminSourcePartagee = cheminInstantane;
    // Chemin de la copie temporaire, s'il y en a une. Supprimé en `finally`.
    String? copieTemporaire;
    // ★ É4-B3 — trace de la migration effectuée, exposée au diagnostic.
    String? migrationAppliquee;

    // ★ É4-B3 §5 — DIAGNOSTIC TRI-ORIGINE DES INCOHÉRENCES.
    //
    //   Un refus ne doit pas seulement dire « c'est incohérent » : il doit
    //   dire D'OÙ VIENT l'incohérence. Trois origines sont distinguées, et
    //   aucune n'est devinée — chacune est MESURÉE :
    //
    //     (a) PRÉEXISTANTE EN LOCAL   : `PRAGMA foreign_key_check` sur la base
    //         locale AVANT toute écriture, moins les violations qui existaient
    //         déjà dans l'instantané lui-même ;
    //     (b) PRÉSENTE DANS L'INSTANTANÉ : le même contrôle sur l'instantané,
    //         ouvert en lecture seule, avant toute écriture ;
    //     (c) INTRODUITE PAR L'OPÉRATION : les violations constatées À
    //         L'INTÉRIEUR de la transaction, après le remplacement, moins
    //         l'union de (a) et (b).
    //
    //   ⚠️ AUCUNE RÉPARATION. Ce diagnostic ne supprime aucune ligne
    //      orpheline, n'invente aucune donnée manquante, ne désactive jamais
    //      les clés étrangères. Il décrit, il ne corrige pas.
    // ★ AUDIT §7 — comptes reellement ecrits, table par table.
    final comptesRestitues = <String, String>{};
    final incoherencesLocalesAvant = <String>[];
    final incoherencesInstantane = <String>[];
    final List<String> violationsDetectees = <String>[];
    String? motifRefusConflits;
    // ★ ARB-26 — diagnostic RÉELLEMENT classé, s'il a pu l'être.
    //   `null` = la classification n'a pas été atteinte (refus en amont, refus
    //   de conflits, violation intra-transaction, exception quelconque). Le
    //   `finally` publie alors les mesures BRUTES réellement effectuées, et
    //   marque explicitement NON MESURÉ ce qui n'a pas pu l'être.
    Map<String, List<String>>? diagnosticClasse;
    // ★ ARB-26 — CE QUI A RÉELLEMENT ÉTÉ MESURÉ.
    //
    //   ⚠️ UNE LISTE VIDE N'EST PAS UNE ABSENCE DE MESURE, et l'inverse est
    //      vrai aussi. Sans ces drapeaux, le `finally` ne pourrait pas
    //      distinguer « zéro violation, mesuré » de « jamais mesuré » : il
    //      publierait l'un pour l'autre, ce qui est exactement l'ambiguïté
    //      qu'ARB-26 interdit. Chaque drapeau est posé JUSTE APRÈS la boucle
    //      de mesure correspondante, donc il ne peut pas mentir.
    var mesureLocaleAvantEffectuee = false;
    var mesureInstantaneEffectuee = false;
    var controleApresRemplacementExecute = false;
    try {
      // ── ★ É4-B3 §5 — MESURE (b) : COHÉRENCE DE L'INSTANTANÉ SEUL ────────
      //
      //   Faite AVANT toute écriture, sur l'instantané ouvert en lecture
      //   seule. C'est la seule façon d'affirmer qu'une incohérence était
      //   DÉJÀ dans la sauvegarde, plutôt que de l'attribuer à l'opération.
      //
      //   ⚠️ `PRAGMA foreign_key_check` ne détecte NI les destructions
      //      CASCADE NI les mises à NULL `SET NULL` (mesuré en É4-B1). Il ne
      //      prétend donc pas démontrer la cohérence : il NOMME les
      //      violations de clé étrangère réellement présentes, et rien de plus.
      for (final v in await source.rawQuery('PRAGMA foreign_key_check')) {
        incoherencesInstantane.add(
          'table « ${v['table']} », ligne ${v['rowid']}, '
          'cible « ${v['parent']} »',
        );
      }
      // ★ ARB-26 — la mesure a EU LIEU, y compris si elle n'a rien trouvé.
      mesureInstantaneEffectuee = true;

      // ── ★ É4-B3 §5 — MESURE (a) : COHÉRENCE DE LA BASE LOCALE AVANT ─────
      //
      //   Également AVANT toute écriture : c'est l'état d'entrée. Une
      //   incohérence trouvée ici n'a pas pu être créée par l'opération,
      //   puisqu'aucune écriture n'a encore eu lieu.
      for (final v
          in await _base.rawQuery('PRAGMA foreign_key_check')) {
        incoherencesLocalesAvant.add(
          'table « ${v['table']} », ligne ${v['rowid']}, '
          'cible « ${v['parent']} »',
        );
      }
      // ★ ARB-26 — la mesure de l'état d'entrée a EU LIEU.
      mesureLocaleAvantEffectuee = true;

      // l'instantané est un cas normal (instantané plus ancien) ; une table de
      // l'instantané absente du schéma courant est ignorée, car elle ne peut pas
      // être écrite. Les deux cas sont comptés, pas devinés.
      final tablesInstantane = <String>{
        for (final r in await source.rawQuery(
          "SELECT name FROM sqlite_master WHERE type='table' "
          "AND name NOT LIKE 'sqlite_%' ORDER BY name",
        ))
          '${r['name']}',
      };
      final tablesCourantes = <String>{
        for (final r in await _base.rawQuery(
          "SELECT name FROM sqlite_master WHERE type='table' "
          "AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'android_%'",
        ))
          '${r['name']}',
      };

      // ★ É4-B3 — LES MÉTADONNÉES SONT UN ÉTAT LOCAL, PAS UNE DONNÉE SAUVEGARDÉE.
      //
      //   DÉFAUT MESURÉ, reproduit par `e4_b3_metadonnees_test.dart` groupe D
      //   avant la présente correction : `meta` figurait dans `aRemplir` comme
      //   n'importe quelle table. Elle était donc VIDÉE (`delete('meta')`)
      //   avant d'être rechargée depuis l'instantané. Conséquences mesurées,
      //   une par test :
      //
      //     * le registre cumulatif des suppressions É1-C
      //       (`e1c_purge_supprimes_fenetre`) revenait de `'40'` à `'0'` :
      //       des pronostics RÉELLEMENT supprimés depuis l'instantané
      //       redevenaient « jamais supprimés ». C'est une falsification de la
      //       comptabilité des suppressions ;
      //     * le marqueur de restauration en cours
      //       (`restauration_en_cours`) disparaissait (`null`) : la reprise au
      //       démarrage devenait aveugle sur une restauration interrompue ;
      //     * `cree_le` était réécrit avec la valeur de l'instantané.
      //
      //   `meta` est donc EXCLUE du périmètre restauré. Elle n'est ni vidée ni
      //   rechargée : elle reste celle de la base locale, qui est la seule
      //   vérité sur l'état de CETTE installation.
      //
      //   ⚠️ CE QUE CELA N'AUTORISE PAS : ce n'est pas une porte ouverte à
      //      « restaurer ce qui arrange ». Aucune autre table n'est exclue, et
      //      aucune donnée métier n'est concernée. `meta` ne contient que des
      //      marqueurs d'état, des curseurs et des dates d'installation.
      //
      //   ⚠️ EXCEPTION, APPLIQUÉE PLUS BAS (ARB-18) : les deux CURSEURS de
      //      balayage (`e1c_purge_curseur`, `e1b_rapprochement_curseur`) sont,
      //      eux, REMIS À ZÉRO — parce qu'ils désignent une position dans la
      //      table `pronostics` qui vient d'être intégralement remplacée. Un
      //      curseur qui survit à ce qu'il décrit est un curseur faux.
      const String tableMeta = 'meta';
      final aRemplir = tablesInstantane.intersection(tablesCourantes)
          .where((t) => t != tableMeta)
          .toList()
        ..sort();
      // Une table conservée peut être `meta` : elle n'est alors pas « hors
      // périmètre » au sens d'É4-B2, puisqu'elle ne référence aucune table du
      // périmètre. Elle est simplement laissée intacte.
      final conservees = tablesCourantes
          .difference(tablesInstantane)
          .followedBy(<String>[
        // `meta` est explicitement AJOUTÉE aux tables laissées intactes, pour
        // que le plan de diagnostic dise la vérité : elle n'est pas restaurée.
        tableMeta,
      ])
          .toList()
        ..sort();
      final ignorees = tablesInstantane.difference(tablesCourantes).toList()
        ..sort();

      // ── ★ É4-B3 — CONTRÔLE DE COMPATIBILITÉ DE VERSION ──────────────────
      //
      //   `PRAGMA user_version` est lu sur l'INSTANTANÉ, ouvert en lecture
      //   seule : donc AVANT la moindre écriture, et non après une première
      //   suppression qui aurait déjà détruit la base cible.
      //
      //   `[MESURÉ]` cette lecture fonctionne sur une base `readOnly`, et
      //   `[MESURÉ]` `PRAGMA user_version` est transactionnel. Le contrôle
      //   peut donc être fait au bon endroit sans risque d'incohérence
      //   résiduelle si l'opération est ensuite refusée.
      final versionInstantane = await _versionInstantane(source);

      // ★ REFUS 1 — instantané plus RÉCENT que le schéma courant.
      //
      //   Un instantané écrit par une version FUTURE peut déclarer les mêmes
      //   noms de tables tout en changeant la SÉMANTIQUE d'une colonne
      //   existante. Comparer les seuls noms de tables ne suffirait donc pas,
      //   et c'est pourquoi le critère est la VERSION, pas l'inventaire.
      //
      //   Ce refus est NON DESTRUCTIF : il précède le premier `DELETE`.
      if (versionInstantane != null && versionInstantane > kVersionSchema) {
        throw StateError(
          'restauration refusée : l\'instantané « $cheminInstantane » '
          'déclare le schéma v$versionInstantane, alors que cette application '
          'implémente v$kVersionSchema. Un instantané écrit par une version '
          'PLUS RÉCENTE peut décrire les mêmes tables avec une sémantique '
          'différente : le restaurer reviendrait à interpréter des données '
          'inconnues avec des règles périmées, panne silencieuse impossible à '
          'détecter après coup. Aucune écriture n\'a été effectuée : la base '
          'est intacte. Utilisez la version de l\'application qui a produit '
          'cet instantané.',
        );
      }

      // ★ REFUS 2 — instantané sans version identifiable.
      //
      //   Une base sans `user_version` n'a pas été créée par ce dépôt, ou a
      //   été produite par un outil qui ne la renseigne pas. Son schéma n'est
      //   donc pas connu : ni trop récent, ni trop ancien, mais INCONNU. Ce
      //   n'est pas un cas à deviner.
      if (versionInstantane == null || versionInstantane <= 0) {
        throw StateError(
          'restauration refusée : l\'instantané « $cheminInstantane » ne '
          'déclare aucune version de schéma (`PRAGMA user_version` = 0 ou '
          'absent). Son schéma est donc INCONNU : '
          'ni postérieur, ni antérieur, mais indéterminé. Restaurer sans '
          'connaître le schéma reviendrait à écrire des colonnes dont on ne '
          'sait rien. Aucune écriture n\'a été effectuée : la base est '
          'intacte.',
        );
      }

      // ★ REFUS 3 — instantané ANTÉRIEUR : migration sur COPIE TEMPORAIRE.
      //
      //   Un instantané de version antérieure est lisible, mais son schéma
      //   n'est pas celui que ce code écrit : des colonnes peuvent manquer.
      //   Il est donc MIGRÉ — jamais l'original, toujours une copie.
      //
      //   ⚠️ AUCUNE MIGRATION DESCENDANTE N'EST FAITE ICI, et il ne faut pas
      //      en ajouter : rétrograder un schéma détruirait des colonnes que la
      //      version antérieure ne connaît pas, donc des données. Un instantané
      //      antérieur est MONTÉ (v3 → v4), jamais l'inverse.
      //
      //   ⚠️ AUTORISATION EXPLICITE EXIGÉE : cette montée peut faire
      //      disparaître de l'installation des données que l'instantané ne
      //      connaît pas. Elle est donc REFUSÉE par défaut, et l'appelant doit
      //      passer `accepterMigrationAscendante: true` en connaissance de
      //      cause.
      if (versionInstantane < kVersionSchema) {
        if (!accepterMigrationAscendante) {
          throw StateError(
            'restauration refusée : l\'instantané « $cheminInstantane » '
            'déclare le schéma v$versionInstantane, antérieur à '
            'v$kVersionSchema. Une montée de version est techniquement '
            'possible — elle se ferait sur une COPIE TEMPORAIRE, jamais sur '
            'l\'instantané — mais elle doit être explicitement autorisée : '
            'elle peut faire disparaître de cette installation des tables ou '
            'des contenus que l\'instantané ne connaît pas. '
            'Restauration non destructive : aucune écriture n\'a été '
            'effectuée, la base est intacte. Relancez avec '
            '`accepterMigrationAscendante: true` après avoir vérifié qu\'aucune '
            'donnée locale non sauvegardée ne sera perdue.',
          );
        }

        // ── COPIE TEMPORAIRE : c'est ELLE qui est migrée et lue ────────────
        final dossierTemp = Directory.systemTemp.createTempSync('e4b3_mig_');
        copieTemporaire = '${dossierTemp.path}/instantane_migre.db';
        // ★ AUDIT §10 (N3b) — ON REND LA PART, ON NE FERME PAS LA POIGNÉE.
        //
        //   `source.close()` ici fermait la connexion PARTAGÉE de l'instantané
        //   d'origine, alors que le `finally` allait de toute façon tenter de
        //   la fermer une seconde fois (et qu'un autre appelant pouvait s'en
        //   servir). La part est rendue, puis la part sur la copie temporaire
        //   est prise juste après — les deux compteurs sont distincts car les
        //   chemins sont distincts.
        await _fermerInstantanePartage(cheminSourcePartagee);
        cheminSourcePartagee = null;
        File(cheminInstantane).copySync(copieTemporaire);

        final migrable = await _factory.openDatabase(
          copieTemporaire,
          options: OpenDatabaseOptions(
            version: kVersionSchema,
            onUpgrade: (db, ancienne, nouvelle) async {
              await migrerSchema(db, ancienne, nouvelle);
            },
          ),
        );
        await migrable.close();

        // La copie temporaire est ouverte par le MÊME registre de partage :
        // deux migrations simultanées du même instantané vers la même copie…
        // ne peuvent pas arriver, la cible étant sérialisée en amont — mais
        // l'uniformité évite qu'un futur chemin de code oublie la règle.
        source = await _ouvrirInstantanePartage(_factory, copieTemporaire);
        cheminSourcePartagee = copieTemporaire;

        // Re-mesure APRÈS migration : c'est le schéma réellement lu qui
        // décide, pas celui d'avant la copie.
        final apresMigration = await _versionInstantane(source);
        if (apresMigration != kVersionSchema) {
          throw StateError(
            'restauration refusée : après migration de la copie temporaire, '
            'la version lue est ${apresMigration ?? "inconnue"} au lieu de '
            'v$kVersionSchema. La migration ne s\'est donc pas appliquée comme '
            'attendu. Aucune écriture n\'a été effectuée sur la base cible : '
            'la base est intacte.',
          );
        }
        migrationAppliquee = '$versionInstantane -> $kVersionSchema (copie)';
      }

      // ── ★ É4-B3 §4 — STRUCTURE RÉELLE DE L'INSTANTANÉ ─────────────────────
      //
      //   Le contrôle de version ci-dessus est NÉCESSAIRE mais INSUFFISANT :
      //   `PRAGMA user_version` est un entier libre, que rien dans le moteur
      //   n'oblige à décrire la structure réelle du fichier. Un instantané
      //   peut donc annoncer v$kVersionSchema et contenir un autre schéma.
      //
      //   Le contrôle est fait ICI, c'est-à-dire APRÈS la migration éventuelle
      //   (c'est la structure RÉELLEMENT LUE qui compte) et AVANT tout calcul
      //   d'ordre, donc avant le premier `DELETE` : le refus est NON
      //   DESTRUCTIF par construction.
      //
      //   ⚠️ La comparaison porte sur les tables du schéma LOCAL. Une table
      //      supplémentaire dans l'instantané reste le cas normal de
      //      `ignorees` (instantané plus récent ou produit ailleurs) : elle
      //      n'est pas écrite, donc elle n'est pas une incompatibilité.
      final ecartsStructure = await _structureIncompatible(source, aRemplir);
      if (ecartsStructure.isNotEmpty) {
        throw StateError(
          'restauration refusée : l\'instantané « $cheminInstantane » annonce '
          'le schéma v$versionInstantane, mais sa STRUCTURE RÉELLE est '
          'incompatible avec v$kVersionSchema — '
          '${ecartsStructure.length} écart(s) : ${ecartsStructure.join(" ; ")}. '
          'Le numéro de version ne décrit pas la structure du fichier : le '
          'restaurer écrirait des colonnes dont le sens ou l\'existence n\'est '
          'pas démontrée, et le remplacement du périmètre échouerait APRÈS le '
          'vidage. Aucune écriture n\'a été effectuée : la base est intacte.',
        );
      }

      // ── PÉRIMÈTRE : tables conservées référençant le périmètre restauré ───
      //
      // Explicitement identifié, jamais silencieux. Une table conservée n'est
      // PAS écrasée : elle garde son contenu local. Mais si elle référence une
      // table restaurée, le remplacement du parent l'expose à trois effets
      // RÉELLEMENT MESURÉS sur le moteur (É4-B1, fixtures A → F) :
      //
      //   * `ON DELETE RESTRICT` : le DELETE du parent échoue (code 1811) et la
      //     transaction est annulée. La restauration devient impossible, même
      //     quand l'identité du parent est rétablie à l'identique à la fin.
      //   * `ON DELETE CASCADE` : le DELETE réussit et DÉTRUIT les lignes de la
      //     table conservée, sans aucune erreur.
      //   * `ON DELETE SET NULL` : le DELETE réussit et VIDE la référence de la
      //     table conservée, sans aucune erreur.
      //
      // `PRAGMA foreign_key_check` ne voit ni la destruction CASCADE ni
      // l'altération SET NULL : il ne resterait aucune référence orpheline. Un
      // contrôle vide ne démontre donc PAS la préservation d'une table
      // conservée — c'est précisément pourquoi ce contrôle ne suffit pas ici.
      final conflits = await _conflitsHorsPerimetre(
        conservees: conservees,
        perimetre: aRemplir,
      );

      // ── ORDRE D'INSERTION : lu sur les dépendances RÉELLES, hors écriture ─
      //
      // Le calcul est fait AVANT la transaction. Un cycle ou une dépendance
      // incompatible lève ici, alors qu'aucune ligne n'a encore été supprimée
      // ni écrite : le refus est donc NON DESTRUCTIF par construction.
      final ordreInsertion = await _ordreInsertion(aRemplir);
      // ★ É4-B2 — SOURCE DE VÉRITÉ UNIQUE POUR LES DEUX ORDRES.
      //
      // La suppression n'a plus de liste fixe. Elle est EXACTEMENT l'inverse de
      // l'ordre d'insertion, donc l'inverse du même graphe. Deux ordres dérivés
      // d'une seule lecture des clés étrangères ne peuvent plus diverger, et
      // aucune table n'est « oubliée puis ajoutée à la fin ».
      final ordreSuppression = ordreInsertion.reversed.toList();

      // ══════════════════════════════════════════════════════════════════════
      //  ★ ARB-24 — COHÉRENCE DU MARQUEUR ELO, VERIFIÉE AVANT TOUTE ÉCRITURE
      // ══════════════════════════════════════════════════════════════════════
      //
      //  Placé ICI, donc APRÈS la vérification de version et de structure
      //  (l'instantané est désormais connu comme lisible avec le bon schéma)
      //  et AVANT la transaction : un refus Cas C est donc strictement NON
      //  DESTRUCTIF, et la base locale n'a pas été touchée.
      //
      //  ⚠️ Ce contrôle porte sur l'INSTANTANÉ (`source`), pas sur la base
      //     locale : c'est ce qui va être écrit qui doit être cohérent.
      final decisionElo = await _deciderElo(
        source: source,
        rollbackTechnique: rollbackTechnique,
      );
      _decisionElo = decisionElo;
      final classeElo = decisionElo.classe;
      // ★ AUCUN REFUS ICI — voir la matrice de comportement ci-dessus.
      //
      //   `_politiqueElo` ne rend jamais 'C' : le contrat `BasculeElo`
      //   définit une décision SÛRE pour toute combinaison (SQLite, prefs,
      //   marqueur), donc aucune incohérence n'est démontrable sans inventer
      //   une invariante. Le diagnostic est publié, la décision de démarrage
      //   est annoncée, et la restauration se poursuit.
      assert(classeElo == 'A', 'aucun Cas C ne doit être produit');
      await transaction<void>(() async {
        // ── É4-B2 — REFUS NON DESTRUCTIF DES DÉPENDANCES INCOMPATIBLES ────
        //
        // ★ LE CRITÈRE EST LE NOMBRE DE RÉFÉRENCES **ACTIVES**, jamais la
        //   vacuité de la table.
        //
        //   Une table conservée VIDE ne peut être ni détruite ni altérée —
        //   mais une table PLEINE ne l'est pas davantage si aucune de ses
        //   lignes ne référence une donnée réellement supprimée : FK toutes
        //   NULLES, valeurs orphelines, ou clé composite partiellement NULLE
        //   produisent exactement zéro référence active. Refuser dans ces cas
        //   serait un blocage sans objet.
        //
        //   À l'inverse, une seule référence active suffit à exposer une ligne
        //   à la destruction (CASCADE), à l'altération (SET NULL) ou au refus
        //   du moteur (RESTRICT / NO ACTION). C'est ce nombre-là qui décide,
        //   et il est mesuré contre le PARENT réellement supprimé.
        //
        // Le comptage a lieu DANS la transaction, AVANT toute écriture. Il ne
        // peut donc pas être invalidé par une écriture concurrente entre le
        // comptage et la suppression. Un refus ici lève avant le premier
        // `DELETE` : aucune ligne n'a été touchée, et le rollback est de toute
        // façon intégral.
        //
        // ⚠️ ALTERNATIVE EXAMINÉE ET ÉCARTÉE : `PRAGMA defer_foreign_keys`.
        //    Il reporterait le contrôle des RESTRICT au commit et rendrait le
        //    cas B réalisable. Il ne change RIEN aux actions CASCADE et SET
        //    NULL, qui ne sont pas des vérifications de contrainte mais des
        //    actions référentielles : la destruction silencieuse subsisterait.
        //    Un mécanisme qui sauve un cas sur trois tout en laissant deux
        //    pertes de données silencieuses est plus dangereux qu'un refus
        //    uniforme, parce qu'il donne la même apparence de succès aux trois.
        //    Le refus uniforme est donc retenu, conformément au contrat.
        if (conflits.isNotEmpty) {
          final details = <String>[];
          // ★ É4-B2 — les mesures sont CONSERVÉES, pas seulement consommées.
          //
          //   Elles sont exposées dans le plan de diagnostic : un refus doit
          //   pouvoir être vérifié, et une autorisation aussi. Sans elles, un
          //   test ne pourrait constater que « ça a échoué » ou « ça a réussi »,
          //   jamais POURQUOI la référence a été jugée active ou inactive.
          mesuresReferencesActives.clear();
          curseursReinitialises.clear();
          curseursRestitues.clear();
          for (final conflit in conflits) {
            final table = '${conflit['table']}';
            final parent = '${conflit['parent']}';

            // ── LE CRITÈRE N'EST PAS « LA TABLE EST-ELLE VIDE ? » ───────────
            //
            // Il est « COMBIEN de lignes conservées référencent RÉELLEMENT une
            // ligne du parent qui va être supprimée ? ». Une table pleine dont
            // toutes les FK sont NULL, ou dont toutes les valeurs sont
            // orphelines, n'expose aucune ligne : refuser serait un blocage
            // inutile (voir la documentation de [_referencesActives]).
            final nombre = await _referencesActives(
              table: table,
              colonnes: (conflit['colonnes']! as List<String>),
              parent: parent,
              colonnesCible: (conflit['colonnes_cible']! as List<String>),
            );
            mesuresReferencesActives.add(
              '$table.${conflit['colonne']} -> $parent.'
              '${conflit['colonne_cible']} = $nombre',
            );
            if (nombre == 0) continue; // Aucune référence active : rien à perdre.

            // ── DIAGNOSTIC PAR ACTION RÉELLEMENT MESURÉE ────────────────────
            //
            // Chaque action produit une conséquence DIFFÉRENTE, et l'annoncer
            // sans la nommer reviendrait à refuser sans pouvoir dire pourquoi.
            // Les trois formulations ci-dessous reprennent littéralement les
            // trois comportements mesurés sur le moteur (voir fixtures F1/F2
            // et le cas B du fichier de test d'ordonnancement).
            final action = '${conflit['action']}'.toUpperCase();
            final effet = switch (action) {
              'CASCADE' => 'ces lignes seraient DÉTRUITES sans aucune erreur '
                  'au moment du vidage du parent',
              'SET NULL' => 'la colonne ${conflit['colonne']} de ces lignes '
                  'serait MISE À NULL sans aucune erreur au moment du vidage '
                  'du parent',
              'RESTRICT' => 'le vidage du parent ÉCHOUERAIT sur la contrainte '
                  'RESTRICT (code 1811) — y compris lorsque la clé référencée '
                  'subsiste dans l\'instantané, car le vidage précède tout '
                  'rechargement',
              'NO ACTION' => 'le vidage du parent ÉCHOUERAIT sur la contrainte '
                  '(code 1811) : NO ACTION se comporte comme RESTRICT lorsque '
                  'la vérification n\'est pas différée',
              _ => 'conséquence NON déterminée par mesure pour l\'action '
                  '« $action » : elle n\'est donc pas déclarée sûre',
            };
            details.add(
              '« $table » (${conflit['colonne']} → $parent.'
              '${conflit['colonne_cible']}, ON DELETE $action) : $nombre '
              'ligne(s) référencent réellement des données qui seront '
              'supprimées — $effet',
            );
          }

          // ★ É4-B3 §5 — LE REFUS EST CONSERVÉ, MAIS PRONONCÉ APRÈS LA MESURE
          //   DES INCOHÉRENCES.
          //
          //   Une exception levée ICI interdit de mesurer l'état
          //   référentiel de la base : or c'est exactement cette mesure qui
          //   permet de DISTINGUER une incohérence PRÉEXISTANTE (locale ou
          //   dans l'instantané) d'une incohérence INTRODUITE par l'opération.
          //   Le refus est donc mémorisé, puis levé APRÈS la transaction —
          //   laquelle est de toute façon annulée, donc sans aucune écriture
          //   conservée. Le caractère NON DESTRUCTIF est identique, et le
          //   diagnostic devient possible.
          if (details.isNotEmpty) {
            motifRefusConflits = 'restauration refusée : ${details.length} '
                'table(s) conservée(s) portent des RÉFÉRENCES ACTIVES vers une '
                'table du périmètre restauré — ${details.join(" ; ")}. '
                'Or le périmètre est vidé avant d\'être rechargé. '
                'Aucune écriture n\'a été effectuée : la base est intacte. '
                'Aucune stratégie sûre de restauration partielle n\'est '
                'implémentée (elle exigerait un moteur de fusion, hors '
                'périmètre) ; l\'opération est donc refusée plutôt que '
                'partiellement appliquée.';
            // ★ É4-B3 §5 — AUCUNE ÉCRITURE N'A ENCORE EU LIEU ici : sortir de
            //   la transaction sans rien écrire est strictement NON
            //   DESTRUCTIF, et permet de publier le diagnostic tri-origine
            //   mesuré après la transaction. Le motif est relevé plus bas.
            return;
          }
        }

        // ★ ARB-18 — RÉINITIALISATION CIBLÉE DES CURSEURS DE BALAYAGE.
        //
        //   Un curseur désigne une POSITION DE REPRISE dans un balayage de la
        //   table `pronostics`. Or le périmètre vient d'être intégralement
        //   remplacé : la position ne désigne plus rien de valide. La
        //   conserver ferait reprendre le balayage au milieu d'un ensemble qui
        //   n'existe plus — le curseur survivrait à ce qu'il décrit.
        //
        //   PORTÉE STRICTEMENT LIMITÉE À DEUX CLÉS, décidées dans
        //   `kPolitiqueMeta` après lecture de leurs LECTEURS RÉELS :
        //     * `e1c_purge_curseur`        → JSON `{"d":null,"e":null}`
        //       (lu par `_decoderCurseur`, JAMAIS un `'0'` : ce serait un
        //        JSON invalide, correct par accident de dégradation) ;
        //     * `e1b_rapprochement_curseur` → `'0'` (recul en jours, valeur
        //       NATIVE du service, qui l'écrit ainsi lui-même).
        //
        //   ⚠️ NE SONT PAS REMIS À ZÉRO, et ce n'est pas un oubli :
        //      `e1c_purge_supprimes_fenetre` est la COMPTABILITÉ des
        //      suppressions réellement effectuées (registre 24 h, encodé
        //      `{"v":1,"h":[...]}`) et `e1c_purge_derniere_suppression` en est
        //      la PREUVE DE VIE. Les remettre à zéro restituerait au purgeur
        //      un quota déjà consommé — falsification de la comptabilité des
        //      suppressions, interdite par ARB-18.
        //      `e1c_purge_derniere_reussite` est également CONSERVÉE : c'est
        //      elle qui commande l'attente de 24 h, et l'antidater
        //      autoriserait un passage immédiat.
        //
        //   La réinitialisation n'a lieu que si `pronostics` fait réellement
        //   partie du périmètre remplacé : sans remplacement de cette table,
        //   le curseur décrit toujours la même donnée et reste valide.
        //
        // ★ ARB-27 — SAUF EN RETOUR ARRIÈRE TECHNIQUE, QUI RESTITUE AU CONTRAIRE
        //   LA VALEUR AUTHENTIQUE DE L'INSTANTANÉ.
        //
        //   `[DÉCIDÉ]` Restauration volontaire ≠ retour arrière technique.
        //   Les deux partagent le mécanisme SQLite, pas la politique métier.
        //
        //   ★ DÉFAUT DE MA PREMIÈRE CORRECTION, RÉVÉLÉ PAR LE TEST R2 :
        //     « ne pas réinitialiser » NE SUFFIT PAS. `meta` n'étant pas
        //     restaurée, ne rien faire laissait le curseur LOCAL AVANCÉ
        //     survivre — un état que l'antérieur ne contenait pas. Le test a
        //     échoué avec `{"d":"2026-06-01"}` (valeur postérieure) au lieu de
        //     `{"d":"2026-01-15"}` (valeur de l'instantané).
        //
        //   La restitution fidèle exige donc DEUX gestes distincts :
        //     * restauration volontaire → RÉINITIALISER (ARB-18) : les données
        //       viennent d'AILLEURS, le curseur local survit à ce qu'il
        //       décrivait ;
        //     * retour arrière technique → RÉÉCRIRE la valeur de l'instantané,
        //       à l'octet près, ou restituer son ABSENCE si la clé n'existait
        //       pas encore à cet instant.
        if (aRemplir.contains('pronostics')) {
          if (rollbackTechnique) {
            // ══════════════════════════════════════════════════════════════
            //  ★ AUDIT §4 (ARB-27 B) — RESTITUTION FIDÈLE DE `meta` EN
            //    RETOUR ARRIÈRE TECHNIQUE.
            //
            //  DÉFAUT MESURÉ AVANT CETTE CORRECTION, ET RÉVÉLÉ PAR LE TEST
            //  `e4_b4_amorcage_test.dart` cas B1 — PAS PAR UNE LECTURE :
            //
            //    `meta` est EXCLUE du périmètre restauré (É4-B3). Ma première
            //    correction ARB-27 restituait donc DEUX curseurs nommément
            //    désignés, et RIEN D'AUTRE. Conséquence concrète observée :
            //
            //      1. écriture `etat_initial = 'avant'` ;
            //      2. instantané capturé (contient `etat_initial = 'avant'`) ;
            //      3. opération interrompue, `etat_initial = 'apres_coupure'` ;
            //      4. retour arrière technique exécuté ;
            //      5. → `etat_initial` valait TOUJOURS `'apres_coupure'`.
            //
            //    Le retour arrière annonçait donc un succès sans avoir rétabli
            //    l'état antérieur. Un retour arrière qui ne rétablit pas est un
            //    faux retour arrière, et c'est précisément ce que l'audit
            //    interdisait : « restituer fidèlement les données authentiques
            //    ET les métadonnées de l'état antérieur ».
            //
            //  CE QUI EST RESTITUÉ, ET CE QUI NE L'EST PAS — SANS AMBIGUÏTÉ :
            //
            //    • les clés `meta` de l'INSTANTANÉ sont réécrites à l'octet
            //      près (valeur ET `maj_le`, les trois colonnes) ;
            //    • une clé ABSENTE de l'instantané est SUPPRIMÉE localement,
            //      sinon une clé créée après l'instantané survivrait à un
            //      retour arrière — état mixte, jamais existé ;
            //    • les clés de CONTRÔLE DU PROTOCOLE sont explicitement
            //      EXCLUES : `restauration_en_cours`, `restauration_appliquee`,
            //      `restauration_derniere_reprise`. Les réécrire avec la valeur
            //      de l'instantané ressusciterait les marqueurs que la reprise
            //      vient d'effacer, et la reprise suivante croirait à un travail
            //      inachevé qui n'existe plus. C'est le seul écart au littéral
            //      « tout restituer », et il est nécessaire.
            //
            //  ⚠️ CE QUE CELA NE FAIT PAS : aucune règle métier n'est créée.
            //     Aucune formule, aucun seuil, aucun compteur, aucune mémoire
            //     d'apprentissage n'est recalculé. On réécrit des valeurs qui
            //     ont réellement existé, et l'absence de celles qui n'ont jamais
            //     existé.
            await _restituerMetaPerimetre(source);
            for (final cle in kCurseursReinitialisesARestauration.keys) {
              final entree = await _entreeMeta(source, cle);
              curseursRestitues.add(
                '$cle = ${entree == null ? "ABSENT (comme dans l'instantané)" : entree['valeur']}',
              );
            }
          } else {
            final maintenant = DateTime.now().toUtc().toIso8601String();
            // ★ 1.13 — LE GESTE DE RÉINITIALISATION EST DÉSORMAIS GOUVERNÉ
            //   PAR LA POLITIQUE DÉCLARÉE.
            //
            //   ══ LE DÉFAUT CORRIGÉ, ET SA MESURE ══════════════════════════
            //
            //   `[MESURÉ]` avant ce correctif, `kPolitiqueMeta` n'était lue QUE
            //   par sa propre énumération dans le diagnostic (`:4399`). Aucun
            //   chemin d'exécution ne la consultait pour décider. Conséquence
            //   concrète : une clé déclarée `conservee` ou `reevaluee` mais
            //   présente dans `kCurseursReinitialisesARestauration` aurait été
            //   REMISE À ZÉRO quand même. La politique déclarée ne gouvernait
            //   donc rien, et le geste gouvernait seul.
            //
            //   ══ CE QUE LA CORRECTION FAIT, ET CE QU'ELLE NE FAIT PAS ══════
            //
            //   ✅ Elle ne REMPLACE PAS la table de geste : elle en fait un
            //      SECOND FILTRE. Une clé n'est réinitialisée que si elle est
            //      à la fois VOULUE par le protocole (table de geste) et
            //      AUTORISÉE par la politique déclarée. Les deux sources
            //      restent distinctes — c'est ce qui permet à leur divergence
            //      d'être détectée (ARB-38 Q1a) au lieu d'être invisible.
            //   ✅ Le FORMAT de la valeur vient TOUJOURS de la table de geste :
            //      c'est elle qui porte le format natif du lecteur. La politique
            //      dit « oui / non », jamais « quelle valeur ».
            //   ✅ Une divergence est TRACÉE et rendue inopérante : la clé n'est
            //      pas réinitialisée, et l'écart est publié.
            //   ❌ Elle ne change AUCUNE valeur de politique, ni aucun format,
            //      ni aucun quota. `[DÉRIVÉ]` Sur l'état actuel des constantes,
            //      l'ensemble déclaré `reinitialisee` est EXACTEMENT l'ensemble
            //      du geste (assertion ARB-38 Q2b), donc ce filtre laisse passer
            //      la totalité des clés : le comportement observable est
            //      IDENTIQUE. C'est vérifié par contre-épreuve de test, pas
            //      supposé.
            //
            //   ⚠️ Si l'écart survenait, REFUSER est la seule issue
            //      non destructive : réinitialiser violerait la politique,
            //      sauter silencieusement créerait un état qu'aucune des deux
            //      tables ne décrit. Le refus annule la transaction, donc la
            //      base reste intacte.
            final reinitialisationsAutorisees =
                <MapEntry<String, String>>[];
            final reinitialisationsRefusees = <String>[];
            for (final entree
                in kCurseursReinitialisesARestauration.entries) {
              final declaree = kPolitiqueMeta[entree.key];
              if (declaree == MetaPolitique.reinitialisee) {
                reinitialisationsAutorisees.add(entree);
              } else {
                reinitialisationsRefusees.add(
                  '${entree.key} (déclarée '
                  '`${declaree?.name ?? "ABSENTE de kPolitiqueMeta"}`)',
                );
              }
            }
            if (reinitialisationsRefusees.isNotEmpty) {
              throw StateError(
                'restauration refusée : la politique déclarée dans '
                'kPolitiqueMeta n\'autorise pas la réinitialisation de '
                '${reinitialisationsRefusees.length} clé(s) pourtant présentes '
                'dans kCurseursReinitialisesARestauration : '
                '${reinitialisationsRefusees.join(" ; ")}. '
                'Réinitialiser violerait la politique ; sauter silencieusement '
                'produirait un état qu\'aucune des deux tables ne décrit. '
                'La transaction est annulée : la base reste intacte.',
              );
            }
            // ★ É4-B3 — LE FORMAT VIENT DE `kCurseursReinitialisesARestauration`,
            //   qui porte la valeur CONFORME au lecteur de chaque clé. Écrire un
            //   `'0'` uniforme était un raccourci non démontré : pour
            //   `e1c_purge_curseur` — qui attend un JSON — cela produisait une
            //   valeur illisible, traitée comme « tout réexaminer » par
            //   dégradation et non par contrat.
            for (final entree in reinitialisationsAutorisees) {
              await _executeur.insert(
                tableMeta,
                <String, Object?>{
                  'cle': entree.key,
                  'valeur': entree.value,
                  'maj_le': maintenant,
                },
                conflictAlgorithm: ConflictAlgorithm.replace,
              );
              curseursReinitialises.add(entree.key);
            }
          }
        }

        // ── SUPPRESSION : inverse exact de l'ordre d'insertion ────────────
        // Enfants avant parents, sans liste fixe. Aucune table écartée.
        for (final table in ordreSuppression) {
          await _executeur.delete(table);
        }
        // ══════════════════════════════════════════════════════════════════
        //  ★ AUDIT §7 — INSERTION QUI REFUSE LES CONFLITS, ET COMPTE CE
        //    QUI EST RÉELLEMENT ÉCRIT
        // ══════════════════════════════════════════════════════════════════
        //
        //  DÉFAUT CORRIGÉ `[MESURÉ]` : la boucle utilisait
        //  `ConflictAlgorithm.replace`. Sur une table VIDÉE juste avant, un
        //  conflit d'unicité ne peut PAS venir de la base locale — il vient de
        //  l'instantané, ou d'une contrainte que le schéma local possède et que
        //  la source n'avait pas. Dans les deux cas, `replace` DÉTRUIT une
        //  ligne sans erreur : deux lignes distinctes de l'instantané
        //  deviendraient une seule, et la restauration serait déclarée réussie.
        //
        //  `[DÉCIDÉ]` Le contrat impose le remplacement INTÉGRAL de tables
        //  préalablement vidées. Une insertion qui masque une perte est donc
        //  incompatible avec ce contrat : on insère avec `fail`, un conflit
        //  lève, la transaction est annulée, la base reste intacte.
        //
        //  ⚠️ PORTÉE STRICTEMENT LIMITÉE À CETTE BOUCLE. Les autres usages de
        //     `ConflictAlgorithm.replace` du dépôt (`upsertElo`, `meta`, …)
        //     relèvent d'upserts métier légitimes et ne sont PAS modifiés : la
        //     consigne interdit de les toucher sans autorisation.
        //
        //  ⚠️ CE QUI N'EST PAS DÉMONTRÉ PAR LE SEUL `rowCount` : une écriture
        //     réussie ne prouve pas une donnée identique. Le compte est donc
        //     comparé, table par table, entre la source et la destination.
        for (final table in ordreInsertion) {
          final lignes = await source.query(table);
          for (final ligne in lignes) {
            // `fail` : aucun écrasement silencieux. Un conflit d'unicité sur
            // une table vidée signale une incompatibilité réelle.
            await _executeur.insert(table, ligne,
                conflictAlgorithm: ConflictAlgorithm.fail);
          }
          final attendus = lignes.length;
          final ecrits = Sqflite.firstIntValue(
                await _executeur.rawQuery('SELECT COUNT(*) FROM "$table"'),
              ) ??
              -1;
          comptesRestitues[table] = '$ecrits/$attendus';
          if (ecrits != attendus) {
            throw StateError(
              'restauration annulée : la table « $table » devait recevoir '
              '$attendus ligne(s) de l\'instantané, $ecrits y ont été '
              'réellement écrites. L\'identité des données restaurées n\'est '
              'pas démontrée : le contrat tout-ou-rien impose l\'annulation '
              'plutôt qu\'une base partiellement peuplée. Aucune écriture n\'est '
              'conservée.',
            );
          }
        }

        // ══════════════════════════════════════════════════════════════════
        //  ★ AUDIT §2 — RESTITUTION DU MARQUEUR ELO (défaut principal)
        // ══════════════════════════════════════════════════════════════════
        //
        //  PLACÉ ICI, APRÈS le remplacement et AVANT le contrôle FK : le
        //  marqueur écrit décrit donc les ratings réellement présents.
        //
        //  LE DÉFAUT CORRIGÉ `[MESURÉ]` : `meta` est exclue du périmètre
        //  restauré (É4-B3, l.2778-2781), et `_politiqueElo` ne produisait
        //  qu'un diagnostic. La ligne `elo_bascule_v1` de la base locale
        //  SURVIVAIT donc au remplacement des `elo_ratings`. Résultat : les
        //  ratings de l'instantané avec le marqueur de l'ancien état local.
        //
        //  ⚠️ LE MARQUEUR N'EST PAS « RECALCULÉ ». Il est RESTITUÉ : la
        //     valeur et `maj_le` de l'instantané sont réécrits à l'octet près.
        //     Aucun nombre de ratings n'est inscrit, aucune égalité
        //     `nb_lignes`/ratings n'est imposée (ARB-24 §2, invariant réfuté).
        await _restituerMarqueurElo(decisionElo);

        // ★ É4-B1 — LE CONTRÔLE EST DÉSORMAIS DANS LA TRANSACTION.
        //
        //   AVANT : ce contrôle s'exécutait APRÈS le `commit`. Il levait bien
        //   une exception, mais sur une base DÉJÀ remplacée : le contrat
        //   annoncé (« soit la base reste exactement dans son état antérieur »)
        //   était donc faux dans ce cas précis. C'est exactement le type
        //   d'écart entre le commentaire et le code que le chantier interdit.
        //
        //   APRÈS : une violation annule la transaction entière. Le refus est
        //   donc réellement NON DESTRUCTIF, y compris pour l'incohérence
        //   résiduelle impliquant une table conservée.
        //
        //   Les clés étrangères restent ACTIVES : ce code n'émet jamais
        //   `PRAGMA foreign_keys = OFF`.
        if (verifierClesEtrangeres) {
          final violations =
              await _executeur.rawQuery('PRAGMA foreign_key_check');
          // ★ ARB-26 — le contrôle d'APRÈS REMPLACEMENT a réellement eu lieu.
          //   Il est posé AVANT le test de vacuité : « zéro violation » est
          //   une MESURE, pas une absence de contrôle.
          controleApresRemplacementExecute = true;
          if (violations.isNotEmpty) {
            // ★ É4-B3 §5 — CE CONTRÔLE EST APRÈS ÉCRITURE : il doit annuler la
            //   transaction, donc LEVER. Il publie les deux mesures brutes
            //   (instantané et base d'entrée) mais ne prétend pas classer
            //   l'origine en trois catégories : la transaction est déjà
            //   annulée et la classification perdrait son sens.
            violationsDetectees.addAll(<String>[
              for (final v in violations)
                'table « ${v['table']} », ligne ${v['rowid']}, '
                    'cible « ${v['parent']} »',
            ]);
            final premier = violations.first;
            throw StateError(
              'incohérence référentielle après restauration : '
              '${violations.length} violation(s) de clé étrangère '
              '(table « ${premier['table']} », ligne ${premier['rowid']}, '
              'cible « ${premier['parent']} »). '
              'Restauration annulée : la base est restée dans son état '
              'antérieur. Mesures d\'origine : '
              '${incoherencesInstantane.length} violation(s) déjà présentes '
              'dans l\'instantané, ${incoherencesLocalesAvant.length} dans la '
              'base locale avant restauration. '
              'Aucune réparation automatique : aucune ligne supprimée, aucune '
              'donnée inventée, aucune clé étrangère désactivée.',
            );
          }
        }
      });

      // ══════════════════════════════════════════════════════════════════════
      //  ★ É4-B3 §5 — DIAGNOSTIC EXPLICITE, PUIS REFUS S'IL Y A LIEU
      // ══════════════════════════════════════════════════════════════════════
      //
      //  La transaction ci-dessus est TERMINÉE à ce point : soit elle a
      //  abouti, soit elle a été INTERROMPUE par le refus des conflits.
      //  cas la base est restée exactement dans son état d'entrée — le refus
      //  est donc non destructif, comme avant, mais il peut désormais être
      //  MOTIVÉ par son origine.
      //
      //  Les trois catégories sont construites par ENSEMBLES, jamais par
      //  déduction : une violation est classée (c) seulement si elle n'est ni
      //  dans l'instantané, ni dans l'état local d'entrée.
      final Set<String> dejaInstantane = incoherencesInstantane.toSet();
      final Set<String> dejaLocal = incoherencesLocalesAvant.toSet();
      final Set<String> constatees = violationsDetectees.toSet();
      final introduites = constatees
          .difference(dejaInstantane)
          .difference(dejaLocal)
          .toList()
        ..sort();
      final preexistantes = constatees
          .intersection(dejaInstantane.union(dejaLocal))
          .toList()
        ..sort();

      diagnosticClasse = <String, List<String>>{
        'preexistante_locale': List<String>.unmodifiable(
          incoherencesLocalesAvant.toList()..sort(),
        ),
        // (B) L'instantané porte LUI-MÊME l'incohérence.
        'preexistante_instantane': List<String>.unmodifiable(
          incoherencesInstantane.toList()..sort(),
        ),
        // (A∪B) constatées après remplacement : donc antérieures à l'opération.
        'preexistante_constatee': List<String>.unmodifiable(preexistantes),
        // (C) Ni dans l'instantané, ni en local avant : apparues PENDANT.
        'introduite_par_operation': List<String>.unmodifiable(introduites),
        // ★ ARB-26 — LES TROIS CONTRÔLES ONT RÉELLEMENT EU LIEU.
        //   Ce champ est la SEULE affirmation autorisée à ce sujet : il est
        //   écrit ici, donc uniquement quand les trois mesures ont été prises.
        //   Un diagnostic publié sans lui ne prouve aucune exécution.
        //
        //   ⚠️ `apres_remplacement` est conditionné au drapeau, PAS à la
        //      vacuité de `constatees`. Avec `verifierClesEtrangeres: false`,
        //      les catégories seraient TOUTES vides alors qu'aucun contrôle
        //      n'aurait eu lieu : c'est exactement l'ambiguïté interdite, et
        //      elle est rendue lisible ici plutôt que corrigée par un
        //      commentaire. Mesuré : aucun appelant ne passe `false`, mais un
        //      diagnostic ne doit pas dépendre de cette accident.
        'mesures_effectuees': List<String>.unmodifiable(<String>[
          'locale_avant=${incoherencesLocalesAvant.length}',
          'instantane=${incoherencesInstantane.length}',
          controleApresRemplacementExecute
              ? 'apres_remplacement=${constatees.length}'
              : 'apres_remplacement=$kDiagnosticNonMesure',
        ]),
        // Mesures BRUTES, pour qu'aucune catégorie ne soit invérifiable.
        'mesure_locale_avant': List<String>.unmodifiable(
          <String>['${incoherencesLocalesAvant.length} violation(s)'],
        ),
        'mesure_instantane': List<String>.unmodifiable(
          <String>['${incoherencesInstantane.length} violation(s)'],
        ),
        'mesure_apres_remplacement': List<String>.unmodifiable(
          <String>['${constatees.length} violation(s)'],
        ),
      };

      final motif = motifRefusConflits;
      if (motif != null) throw StateError(motif);

      if (introduites.isNotEmpty) {
        throw StateError(
          'incohérence INTRODUITE PAR L\'OPÉRATION : ${introduites.length} '
          'violation(s) de clé étrangère qui n\'existaient NI dans '
          'l\'instantané (${dejaInstantane.length} constatée(s) à la source) '
          'NI dans la base locale avant restauration '
          '(${dejaLocal.length} constatée(s) à l\'entrée) — '
          '${introduites.join(" ; ")}. '
          'Restauration annulée : la base est restée dans son état antérieur. '
          'Aucune réparation automatique n\'est tentée : ce diagnostic ne '
          'supprime aucune ligne, n\'invente aucune donnée et ne désactive '
          'aucune clé étrangère.',
        );
      }

      if (preexistantes.isNotEmpty) {
        throw StateError(
          'incohérence PRÉEXISTANTE : ${preexistantes.length} violation(s) de '
          'clé étrangère constatée(s) après remplacement étaient DÉJÀ '
          'présentes avant l\'opération — '
          '${dejaInstantane.isEmpty ? "" : "${dejaInstantane.length} dans l'instantané lui-même ; "}'
          '${dejaLocal.isEmpty ? "" : "${dejaLocal.length} dans la base locale à l'entrée ; "}'
          'aucune n\'a été créée par la restauration. Détail : '
          '${preexistantes.join(" ; ")}. '
          'Restauration annulée : la base est restée dans son état antérieur. '
          'La réparation d\'une base corrompue est HORS PÉRIMÈTRE de ce lot : '
          'aucune ligne orpheline n\'est supprimée, aucune donnée manquante '
          'n\'est inventée, aucune clé étrangère n\'est désactivée.',
        );
      }

      dernierPlanRestaurationPourTest = <String, List<String>>{
        'perimetre': List<String>.unmodifiable(aRemplir),
        'conservees': List<String>.unmodifiable(conservees),
        'ignorees': List<String>.unmodifiable(ignorees),
        // Liste des TABLES conservées référençant le périmètre (vue condensée).
        'conservees_referencant_perimetre': List<String>.unmodifiable(
          <String>{for (final c in conflits) '${c['table']}'}.toList()..sort(),
        ),
        // ★ É4-B2 — détail de chaque clé en conflit, action ON DELETE incluse.
        'conflits_hors_perimetre': List<String>.unmodifiable(<String>[
          for (final c in conflits)
            '${c['table']}.${c['colonne']} -> ${c['parent']}.'
                '${c['colonne_cible']} [${c['action']}]',
        ]),
        // ★ É4-B2 — RÉFÉRENCES ACTIVES mesurées, table par table. Un `= 0`
        // signifie « dépendance présente mais aucune ligne réellement
        // exposée » : c'est la preuve qu'une restauration autorisée ne l'a pas
        // été par négligence.
        'references_actives': List<String>.unmodifiable(mesuresReferencesActives),
        'ordre_insertion': List<String>.unmodifiable(ordreInsertion),
        'ordre_suppression': List<String>.unmodifiable(ordreSuppression),
        // ★ É4-B3 — version déclarée par l'instantané, et métadonnées
        // EXCLUES du périmètre. Un test peut donc constater que l'exclusion
        // n'est pas une omission silencieuse mais une décision lisible.
        // À ce point, les deux refus ci-dessus ont établi que la version est
        // connue et non postérieure au schéma courant : elle est donc non
        // nulle (le promoteur de types le démontre, pas un commentaire).
        'version_instantane': <String>['$versionInstantane'],
        'meta_intacte': List<String>.unmodifiable(<String>[
          'meta (état local : non restaurée, non vidée)',
        ]),
        // ★ ARB-18 — curseurs effectivement remis à zéro, avec leur valeur.
        'curseurs_reinitialises': List<String>.unmodifiable(<String>[
          for (final c in curseursRestitues) 'RESTITUÉ : $c',
          for (final c in curseursReinitialises)
            '$c = ${kCurseursReinitialisesARestauration[c]}',
        ]),
        // ★ É4-B3 — politique appliquée PAR CLÉ, et diagnostic de cohérence
        // ELO. Exposés pour qu'une politique ne soit pas une intention
        // déclarée mais une décision lisible et vérifiable par test.
        'meta_politique': List<String>.unmodifiable(<String>[
          for (final e in kPolitiqueMeta.entries)
            '${e.key} = ${e.value.name}',
        ]),
        'meta_reevaluees': List<String>.unmodifiable(
          List<String>.of(metaReevaluees),
        ),
        // ★ ARB-24 — classe de cohérence ELO retenue (A ou C ; un Cas C
        // ayant déjà levé, seule A parvient ici) et nature de l'opération.
        'elo_classe': <String>['A (cohérence démontrée)'],
        'nature_operation': <String>[
          rollbackTechnique ? 'rollback technique' : 'restauration volontaire',
        ],
        // ★ ARB-27 — politique RÉELLEMENT appliquée aux curseurs, qui diffère
        //   selon la nature de l'opération. Sans cette ligne, la distinction
        //   serait une intention déclarée en commentaire et non une décision
        //   lisible par test.
        'curseurs_politique': <String>[
          rollbackTechnique
              ? 'CONSERVÉS (restitution fidèle : l\'état antérieur avait ses '
                  'propres curseurs, cohérents avec ses propres données)'
              : 'RÉINITIALISÉS si le périmètre remplace pronostics (ARB-18)',
        ],
        // ★ AUDIT §7 — identité des données RÉELLEMENT écrites, table par
        //   table, au format `écrites/attendues`. Un `=` de part et d'autre
        //   signifie que la source et la destination portent le même nombre de
        //   lignes : la réussite des écritures ne suffit pas à l'affirmer.
        'comptes_restitues': List<String>.unmodifiable(<String>[
          for (final e in comptesRestitues.entries) '${e.key} = ${e.value}',
        ]),
        // ★ AUDIT §2 — le marqueur ELO a-t-il RÉELLEMENT changé la base ?
        //   `false` = il était déjà identique, `true` = il a été remplacé (ou
        //   son absence restituée). Publier ce drapeau évite qu'un test
        //   confonde « rien à faire » et « restitution effectuée ».
        'elo_restitue': <String>[
          decisionElo.restitue
              ? 'OUI — ${decisionElo.marqueurSource == null ? "ABSENCE" : "trace"} de l\'instantané écrite dans meta'
              : 'NON — identique à l\'état local, aucune écriture nécessaire',
        ],
        // ★ É4-B3 — migration effectuée, ou liste vide si aucune.
        'migration': List<String>.unmodifiable(<String>[
          if (migrationAppliquee != null) migrationAppliquee,
        ]),
      };
    } finally {
      // ══════════════════════════════════════════════════════════════════════
      //  ★ ARB-26 — PUBLICATION DU DIAGNOSTIC SUR TOUS LES CHEMINS
      // ══════════════════════════════════════════════════════════════════════
      //
      //  DÉFAUT MESURÉ AVANT CETTE CORRECTION : la publication n'existait
      //  qu'en fin de parcours NOMINAL. Sur les refus prononcés avant
      //  (version inconnue, version future, structure incompatible, conflits
      //  hors périmètre) et sur la violation de clé étrangère détectée DANS la
      //  transaction, le champ gardait la valeur de l'opération PRÉCÉDENTE —
      //  ou `null`. Dans les deux cas, un refus d'origine INCONNUE pouvait être
      //  lu comme un refus d'origine CONNUE, et une liste vide pouvait être lue
      //  comme « aucun contrôle n'a rien trouvé » alors qu'aucun contrôle
      //  n'avait eu lieu.
      //
      //  CE QUE CETTE PUBLICATION FAIT, ET NE FAIT PAS :
      //   ✅ Elle publie, sur TOUS les chemins, les mesures RÉELLEMENT prises.
      //   ✅ Elle distingue explicitement « zéro violation constatée » (liste
      //      vide mesurée) de « contrôle non effectué » (littéral de non-mesure).
      //   ✅ Elle conserve la classification déjà validée quand elle existe.
      //   ❌ Elle ne MODIFIE aucune décision de refus : elle est placée dans le
      //      `finally`, après que le refus a été prononcé.
      //   ❌ Elle ne MASQUE aucune exception : aucune instruction de ce bloc ne
      //      peut lever (pas d'`await`, pas d'entrée/sortie).
      //   ❌ Elle n'INTERFÈRE avec le rollback : elle ne touche à aucune
      //      connexion ni à aucune donnée, elle publie des listes en mémoire.
      //   ⚠️ Elle n'est PAS la preuve que les contrôles ont eu lieu : seul le
      //      champ `mesures_effectuees` peut l'affirmer, et il n'est écrit que
      //      par la classification réelle.
      try {
        final classe = diagnosticClasse;
        if (classe != null) {
          // La classification a eu lieu : elle est publiée telle quelle, sans
          // aucune retouche. C'est le seul cas où les quatre catégories sont
          // renseignées comme des FAITS.
          dernierDiagnosticIncoherencesPourTest = classe;
        } else {
          // La classification n'a PAS été atteinte. On publie les mesures
          // BRUTES réellement prises, et on marque NON MESURÉ ce qui n'a pas
          // pu l'être. Aucune origine n'est attribuée par défaut.
          //
          // ⚠️ LES DRAPEAUX SONT INDISPENSABLES ICI. Publier
          //    `[kDiagnosticNonMesure]` pour une mesure VIDE mais EFFECTUÉE
          //    serait un second mensonge, symétrique du premier : on
          //    annoncerait « non mesuré » alors que le contrôle a eu lieu et
          //    n'a rien trouvé. Le sens de chaque liste est donc :
          //
          //      • drapeau FAUX + liste vide  ⇒ [NON MESURÉ]  (aucun contrôle)
          //      • drapeau VRAI + liste vide  ⇒ []             (zéro trouvé)
          //      • drapeau VRAI + liste pleine ⇒ les violations constatées
          //
          //    Un lecteur peut donc distinguer les trois cas sans jamais
          //    avoir à interpréter une liste vide.
          dernierDiagnosticIncoherencesPourTest = <String, List<String>>{
            'preexistante_locale': List<String>.unmodifiable(
              mesureLocaleAvantEffectuee
                  ? (incoherencesLocalesAvant.toList()..sort())
                  : const <String>[kDiagnosticNonMesure],
            ),
            'preexistante_instantane': List<String>.unmodifiable(
              mesureInstantaneEffectuee
                  ? (incoherencesInstantane.toList()..sort())
                  : const <String>[kDiagnosticNonMesure],
            ),
            // Aucune classification n'a eu lieu : ces deux clés ne peuvent
            // pas être renseignées. Les laisser vides serait un mensonge par
            // omission ; y écrire une catégorie serait une attribution
            // ARTIFICIELLE, interdite par ARB-26.
            'preexistante_constatee': const <String>[kDiagnosticNonMesure],
            'introduite_par_operation': const <String>[kDiagnosticNonMesure],
            'mesures_effectuees': List<String>.unmodifiable(<String>[
              if (mesureLocaleAvantEffectuee)
                'locale_avant=${incoherencesLocalesAvant.length}'
              else
                'locale_avant=$kDiagnosticNonMesure',
              if (mesureInstantaneEffectuee)
                'instantane=${incoherencesInstantane.length}'
              else
                'instantane=$kDiagnosticNonMesure',
              if (controleApresRemplacementExecute)
                'apres_remplacement=${violationsDetectees.length}'
              else
                'apres_remplacement=$kDiagnosticNonMesure',
              'classification=non atteinte',
            ]),
            'mesure_locale_avant': List<String>.unmodifiable(
              <String>[
                mesureLocaleAvantEffectuee
                    ? '${incoherencesLocalesAvant.length} violation(s)'
                    : kDiagnosticNonMesure,
              ],
            ),
            'mesure_instantane': List<String>.unmodifiable(
              <String>[
                mesureInstantaneEffectuee
                    ? '${incoherencesInstantane.length} violation(s)'
                    : kDiagnosticNonMesure,
              ],
            ),
            'mesure_apres_remplacement': List<String>.unmodifiable(
              <String>[
                controleApresRemplacementExecute
                    ? '${violationsDetectees.length} violation(s)'
                    : kDiagnosticNonMesure,
              ],
            ),
          };
        }
      } catch (_) {
        // Publier ne doit JAMAIS remplacer l'exception d'origine. Si la
        // publication échouait, le champ resterait dans son état « non mesuré »
        // posé au début de l'opération — ce qui est l'information correcte.
      }

      // ★ AUDIT §10 (N3b) — ON REND UNE PART, ON NE FERME PAS LA CONNEXION.
      //
      //   `await source.close();` fermait la poignée PARTAGÉE : deux lectures
      //   concurrentes du même instantané se casssaient mutuellement en
      //   `database_closed` (défaut N3b mesuré). `_fermerInstantanePartage` ne
      //   ferme réellement qu'au dernier partant.
      if (cheminSourcePartagee != null) {
        await _fermerInstantanePartage(cheminSourcePartagee);
      }
      // ★ La copie temporaire est TOUJOURS supprimée, y compris en cas
      //   d'échec : elle contient une copie intégrale des données et ne doit
      //   pas s'accumuler dans le dossier temporaire.
      if (copieTemporaire != null) {
        try {
          File(copieTemporaire).deleteSync();
          Directory(File(copieTemporaire).parent.path).deleteSync();
        } catch (_) {
          // La suppression ne doit pas masquer l'erreur d'origine.
        }
      }
    }
  }

  /// ★ Chantier 56 / É4-B2 — CONFLITS RÉELS ENTRE TABLES CONSERVÉES ET PÉRIMÈTRE.
  ///
  /// Rend, pour chaque clé étrangère d'une table CONSERVÉE (présente dans le
  /// schéma courant, absente de l'instantané) qui pointe vers une table du
  /// périmètre RESTAURÉ, la description EXACTE de ce qui se produirait :
  /// table, colonnes, parent, colonnes cibles, action `ON DELETE` déclarée.
  ///
  /// ★ CE QUE LA MESURE A IMPOSÉ DE CORRIGER ICI :
  ///
  ///   `PRAGMA foreign_key_list` rend **une ligne par COLONNE** d'une clé
  ///   composite, toutes ces lignes partageant le même `id`. `[MESURÉ]` sur le
  ///   moteur réel :
  ///
  ///     FK composite (a, b) → courses(id_course, numero_programme) rend
  ///     deux lignes `{id: 0, seq: 0, from: a, to: id_course}` et
  ///     `{id: 0, seq: 1, from: b, to: numero_programme}`.
  ///
  ///   La version précédente construisait un conflit PAR LIGNE, en lisant
  ///   `fk['to']` : pour une clé composite, elle rapportait donc deux
  ///   « conflits » dont chacun ne nommait qu'une colonne, et le comptage des
  ///   lignes exposées aurait été fait deux fois sur la même clé. Les clés
  ///   sont désormais REGROUPÉES par `id`, ce qui restitue une clé = un
  ///   conflit, avec la liste ordonnée de ses colonnes.
  ///
  ///   Second point mesuré : `to` n'est pas toujours le nom réel de la colonne
  ///   cible. Pour une FK vers une clé primaire, SQLite rend `to: id` alors que
  ///   la colonne s'appelle `id_course` dans `participations`. `[MESURÉ]`
  ///   La correspondance exacte est lue par `PRAGMA foreign_key_list` du
  ///   PARENT (`seq`), et non déduite du nom rendu.
  ///
  /// ⚠️ CETTE MÉTHODE NE DÉCIDE PAS. Elle CONSTATE et rapporte. La décision de
  /// refuser appartient à l'appelant, qui la prend dans la transaction, après
  /// avoir mesuré les RÉFÉRENCES ACTIVES réelles.
  Future<List<Map<String, Object?>>> _conflitsHorsPerimetre({
    required List<String> conservees,
    required List<String> perimetre,
  }) async {
    final cible = perimetre.toSet();
    final conflits = <Map<String, Object?>>[];
    for (final table in conservees) {
      final fks = await _base.rawQuery(
        "PRAGMA foreign_key_list('${table.replaceAll("'", "''")}')",
      );

      // ── REGROUPEMENT PAR `id` : une CLÉ = un conflit, pas une colonne ────
      //
      // `id` est l'identifiant de la clé dans la table ; `seq` est le rang de
      // la colonne dans cette clé. L'ordre des colonnes compte : il doit
      // rester celui de la déclaration pour que la correspondance avec le
      // parent soit exacte.
      final parCle = <int, Map<String, Object?>>{};
      for (final fk in fks) {
        final identifiant = int.parse('${fk['id']}');
        final parent = '${fk['table']}';
        final entree = parCle.putIfAbsent(identifiant, () => <String, Object?>{
              'parent': parent,
              'colonnes': <String>[],
              'colonnes_cible': <String>[],
              'action': '${fk['on_delete']}',
              'interpretation': '${fk['match']}',
            });
        (entree['colonnes']! as List<String>).add('${fk['from']}');
        (entree['colonnes_cible']! as List<String>).add('${fk['to']}');
      }

      for (final entree in parCle.values) {
        final parent = '${entree['parent']}';
        if (!cible.contains(parent)) continue;
        final colonnes = entree['colonnes']! as List<String>;
        conflits.add(<String, Object?>{
          'table': table,
          'colonnes': List<String>.unmodifiable(colonnes),
          'parent': parent,
          'colonnes_cible':
              List<String>.unmodifiable(entree['colonnes_cible']! as List<String>),
          'action': entree['action'],
          // Rendu lisible, sans ambiguïté sur le caractère composite.
          'colonne': colonnes.join(', '),
          'colonne_cible': (entree['colonnes_cible']! as List<String>).join(', '),
        });
      }
    }
    conflits.sort((a, b) => '${a['table']}|${a['colonne']}'
        .compareTo('${b['table']}|${b['colonne']}'));
    return conflits;
  }

  /// ★ Chantier 56 / É4-B2 — RÉFÉRENCES **ACTIVES** D'UNE TABLE CONSERVÉE.
  ///
  /// Compte les lignes d'une table CONSERVÉE qui référencent RÉELLEMENT une
  /// ligne présente dans le périmètre restauré — et seulement celles-là.
  ///
  /// ★ POURQUOI LE COMPTAGE DES LIGNES DE LA TABLE NE SUFFIT PAS :
  ///
  ///   Une table conservée non vide n'a pas nécessairement de référence
  ///   active. Une FK est « active » pour une ligne si TOUTES ses colonnes
  ///   sont NON NULLES et si la ligne parente correspondante EXISTE. Trois
  ///   situations produisent donc zéro référence active alors que la table est
  ///   pleine :
  ///
  ///   1. **FK NULLABLE, colonne à NULL** : SQLite ne vérifie pas une FK dont
  ///      une colonne est NULL, et le vidage du parent ne déclenche alors
  ///      AUCUNE action (`SET NULL` n'a rien à mettre à NULL, `CASCADE` n'a
  ///      aucune ligne à atteindre, `RESTRICT` n'a rien à protéger).
  ///   2. **Valeur non NULLE mais orpheline** : elle ne correspond à aucune
  ///      ligne du parent, donc le `DELETE` du parent ne l'atteint pas.
  ///   3. **Clé composite partiellement NULLE** : au moins une colonne à NULL
  ///      suffit à désactiver la contrainte.
  ///
  ///   Refuser dans ces cas bloquerait des restaurations parfaitement sûres :
  ///   c'est exactement le « refus inutile » qu'il faut éviter, sans pour
  ///   autant affaiblir la protection là où une référence EST active.
  ///
  /// ★ DIRECTION DE LA MESURE, ET POURQUOI ELLE EST LA BONNE :
  ///
  ///   On ne demande pas « les lignes conservées trouvent-elles un parent ? »
  ///   mais « **quelles lignes du PARENT sont référencées ?** ». C'est la
  ///   seconde question qui décide : l'action référentielle ne se déclenche
  ///   que pour un parent RÉELLEMENT supprimé. Le nombre rendu est donc
  ///   exactement le nombre de lignes conservées qui seraient détruites
  ///   (`CASCADE`), altérées (`SET NULL`) ou bloqueraient (`RESTRICT`).
  ///
  /// ★ CE QUI REND CETTE MESURE SÛRE :
  ///
  ///   Elle est effectuée DANS la transaction, avant le premier `DELETE`. Le
  ///   nombre de parents référencés ne peut donc pas changer entre la mesure
  ///   et le vidage. Si la mesure et le vidage étaient séparés par une
  ///   transaction, une écriture concurrente pourrait les désynchroniser.
  Future<int> _referencesActives({
    required String table,
    required List<String> colonnes,
    required String parent,
    required List<String> colonnesCible,
  }) async {
    if (colonnes.isEmpty) return 0;

    String ref(String c) => '"${c.replaceAll('"', '""')}"';

    // ── Conditions d'ACTIVATION de la contrainte ─────────────────────────
    // Toutes les colonnes de la clé doivent être NON NULLES : c'est la règle
    // SQLite pour qu'une FK soit vérifiée.
    final activation = colonnes.map((c) => 't.${ref(c)} IS NOT NULL').join(' AND ');

    // ── Correspondance avec le PARENT ────────────────────────────────────
    //
    // `EXISTS` est préféré à un `JOIN` : il s'arrête à la première
    // correspondance, ne duplique aucune ligne, et rend la même chose quel que
    // soit le nombre de parents homonymes.
    final correspondance = <String>[];
    for (var i = 0; i < colonnes.length; i++) {
      // Si le parent déclare moins de colonnes que l'enfant (schéma incohérent
      // — possible, SQLite ne l'interdit pas), la correspondance est
      // déclarée IMPOSSIBLE plutôt que devinée : on ne peut pas affirmer
      // qu'aucune référence n'est active.
      if (i >= colonnesCible.length) {
        throw StateError(
          'clé étrangère illisible : « $table » déclare ${colonnes.length} '
          'colonne(s) vers « $parent », qui n\'en expose que '
          '${colonnesCible.length} dans PRAGMA foreign_key_list. '
          'Restauration refusée sans aucune écriture : l\'activité des '
          'références ne peut pas être établie, donc la sécurité non plus.',
        );
      }
      correspondance.add(
        'p.${ref(colonnesCible[i])} = t.${ref(colonnes[i])}',
      );
    }

    final sql = 'SELECT COUNT(*) AS n FROM "${table.replaceAll('"', '""')}" t '
        'WHERE $activation AND EXISTS (SELECT 1 FROM '
        '"${parent.replaceAll('"', '""')}" p WHERE ${correspondance.join(' AND ')})';

    // Le comptage porte sur des lignes DISTINCTES de la table conservée : une
    // même ligne ne peut pas être comptée deux fois, quel que soit le nombre
    // de parents correspondants. `COUNT(*)` sur `t` avec `EXISTS` garantit
    // exactement cela.
    final lignes = await _executeur.rawQuery(sql);
    final nombre = int.parse('${lignes.first['n'] ?? 0}');

    // Garde-fou de cohérence : ce nombre ne peut pas dépasser le nombre total
    // de lignes de la table. S'il le dépassait, la requête serait fausse et
    // il vaudrait mieux refuser que protéger à moitié.
    final total = await _executeur
        .rawQuery('SELECT COUNT(*) AS n FROM "${table.replaceAll('"', '""')}"');
    final totalLignes = int.parse('${total.first['n'] ?? 0}');
    if (nombre > totalLignes) {
      throw StateError(
        'mesure incohérente : $nombre référence(s) active(s) détectée(s) dans '
        '« $table » pour $totalLignes ligne(s) au total. '
        'Restauration refusée sans aucune écriture : la sécurité ne peut pas '
        'être établie sur une mesure contradictoire.',
      );
    }
    return nombre;
  }

  /// ★ Chantier 56 / É4-B1 — DÉPENDANCES RÉELLES LUES SUR LE MOTEUR.
  ///
  /// Rend, pour chaque table demandée, l'ensemble des tables qu'elle RÉFÉRENCE
  /// (`PRAGMA foreign_key_list`), restreint aux tables réellement présentes
  /// dans le schéma courant.
  ///
  /// Trois distinctions sont faites, aucune n'est devinée :
  ///
  ///  * **Référence sans table cible** : la table visée n'existe pas dans le
  ///    schéma courant. Cas anormal — une table pourrait être vidée sans que son
  ///    parent existe. Levée explicite, jamais silencieuse.
  ///  * **Référence hors périmètre restauré** : la cible existe mais n'est pas
  ///    dans l'instantané. Ce n'est PAS une anomalie : la table conservée garde
  ///    son contenu local. Le cas est nommé par [_conflitsHorsPerimetre] puis
  ///    tranché, contenu en main, par le refus non destructif de
  ///    `restaurerDepuisInstantane` (É4-B2).
  ///  * **Référence interne au périmètre** : contrainte d'ordre topologique.
  ///
  /// Le sens retenu est celui qui décide de l'INSERTION : `enfant → parent`.
  Future<Map<String, Set<String>>> _grapheDependances(
    List<String> tables,
  ) async {
    final perimetre = tables.toSet();
    final tablesCourantes = <String>{
      for (final r in await _base.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' "
        "AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'android_%'",
      ))
        '${r['name']}',
    };

    final graphe = <String, Set<String>>{};
    for (final table in perimetre) {
      final parents = <String>{};
      // `PRAGMA foreign_key_list` n'accepte pas de paramètre lié : le nom est
      // donc interpolé. Il ne vient JAMAIS d'une entrée utilisateur — il est
      // issu de `sqlite_master` ou de la liste de tables passée par
      // `restaurerDepuisInstantane`, elle-même issue de `sqlite_master`. Les
      // apostrophes sont doublées pour rester une chaîne SQL valide.
      final fks = await _base.rawQuery(
        "PRAGMA foreign_key_list('${table.replaceAll("'", "''")}')",
      );
      for (final fk in fks) {
        final cible = '${fk['table']}';
        if (!tablesCourantes.contains(cible)) {
          throw StateError(
            'instantané incompatible : la table « $table » déclare une clé '
            'étrangère vers « $cible », absente du schéma courant. '
            'Restauration refusée sans aucune écriture.',
          );
        }
        parents.add(cible);
      }
      graphe[table] = parents;
    }
    return graphe;
  }

  /// ★ Chantier 56 / É4-B1 — ORDRE D'INSERTION TOPOLOGIQUE, DÉTERMINISTE.
  ///
  /// Les tables du périmètre sont rendues **parents avant enfants**. Une
  /// dépendance vers une table HORS périmètre n'impose aucun ordre (la table
  /// conservée n'est pas écrite) : elle est seulement contrôlée en aval, après
  /// restauration, par `PRAGMA foreign_key_check`.
  ///
  /// DÉTERMINISME : à chaque tour, c'est la plus petite table alphabétiquement
  /// parmi celles qui sont prêtes qui est émise. Deux restaurations du même
  /// instantané produisent donc exactement le même ordre — vérifiable, et
  /// vérifié par le test.
  ///
  /// REFUS EXPLICITE, JAMAIS UN ORDRE APPROXIMATIF :
  ///  * cycle de dépendances ⇒ `StateError` nommant les tables bloquées ;
  ///  * dépendance vers une table inexistante ⇒ `StateError` (voir
  ///    [_grapheDependances]).
  ///
  /// ⚠️ PORTÉE : cette méthode ne décide QUE de l'ordre d'insertion. L'ordre de
  ///    suppression en est l'INVERSE EXACT (É4-B2) : il n'existe plus
  ///    d'ordonnancement de suppression distinct.
  Future<List<String>> _ordreInsertion(List<String> tables) async {
    final graphe = await _grapheDependances(tables);
    final perimetre = tables.toSet();

    // Parents internes au périmètre uniquement : une dépendance externe ne
    // crée aucune contrainte d'ordre entre tables restaurées.
    final parentsInternes = <String, Set<String>>{
      for (final e in graphe.entries)
        e.key: e.value.where(perimetre.contains).toSet(),
    };

    final ordre = <String>[];
    // Une table n'est émise que lorsque TOUS ses parents internes ont été
    // émis : `parentsRestants[t]` décompte les parents encore absents.
    final parentsRestants = <String, int>{
      for (final e in parentsInternes.entries) e.key: e.value.length,
    };
    final enfantsDe = <String, Set<String>>{};
    for (final e in parentsInternes.entries) {
      for (final parent in e.value) {
        enfantsDe.putIfAbsent(parent, () => <String>{}).add(e.key);
      }
    }

    // `SplayTreeSet` maintient l'ordre alphabétique en permanence : le
    // balayage produit déjà les tables prêtes dans l'ordre. Aucun tri
    // répété n'est donc nécessaire — la complexité reste O(n²) au pire, sur
    // 18 à 26 tables.
    final restants = SplayTreeSet<String>.of(perimetre);
    while (restants.isNotEmpty) {
      String? table;
      for (final candidate in restants) {
        if ((parentsRestants[candidate] ?? 0) == 0) {
          table = candidate; // Première prête = plus petite alphabétiquement.
          break;
        }
      }
      if (table == null) {
        final bloques = restants.toList();
        throw StateError(
          'instantané incohérent : cycle de dépendances entre les tables '
          'suivantes, aucune n\'étant insérable avant une autre : '
          '${bloques.join(", ")}. '
          'Restauration refusée sans aucune écriture.',
        );
      }
      restants.remove(table);
      ordre.add(table);
      for (final enfant in enfantsDe[table] ?? const <String>{}) {
        parentsRestants[enfant] = (parentsRestants[enfant] ?? 1) - 1;
      }
    }
    return ordre;
  }

  /// ★ Chantier 56 / É4-B2 — LA LISTE FIXE EST SUPPRIMÉE.
  ///
  /// HISTORIQUE, ET POURQUOI ELLE N'EXISTE PLUS :
  ///
  ///   Avant É4-B2, la suppression utilisait une liste figée de 18 noms. Toute
  ///   table absente de cette liste était simplement ajoutée à la fin
  ///   (`resultat.addAll(restantes)`). Le défaut était structurel : une table
  ///   enfant non listée se retrouvait APRÈS son parent, et le `DELETE` violait
  ///   la contrainte (code 1811). La liste était correcte par coïncidence pour
  ///   les 18 tables existantes, et fausse dès qu'une table était ajoutée —
  ///   exactement ce que la migration v5 allait provoquer avec `c56_*`.
  ///
  ///   L'ordre de suppression est désormais `ordreInsertion.reversed` : une
  ///   seule lecture du graphe, deux ordres rigoureusement inverses. Il ne peut
  ///   plus exister de table « oubliée », ni d'ordre correct par accident.
  ///
  /// Aucune conservation de l'ancienne liste n'est justifiée : la garder en
  /// parallèle aurait recréé une seconde source de vérité, donc la possibilité
  /// de deux ordres divergents.
  // Fin de la section d'ordonnancement.
}

/// ★ R21 §3 (A3) — CONTEXTE DE L'UNITÉ DE TRAVAIL, porté par la zone asynchrone.
///
/// POURQUOI UNE ZONE ET NON UN CHAMP :
///   Un champ d'instance est partagé par TOUS les appelants du dépôt. Il ne
///   peut donc pas exprimer « cette opération appartient à cette unité de
///   travail » — propriété qui appartient à une chaîne asynchrone, pas à un
///   objet. Une zone suit exactement la chaîne asynchrone : elle est donc le
///   bon support.
///
/// `profondeur` vaut 1 pour une transaction racine, et s'incrémente à chaque
/// imbrication RÉELLE. C'est ce qui distingue une véritable transaction
/// imbriquée d'une opération indépendante qui aurait hérité du contexte.
class _ZoneTxn {
  const _ZoneTxn(this.executeur, this.profondeur);
  final DatabaseExecutor executeur;
  final int profondeur;
}

/// ★ AUDIT §10 (N3b) — CONNEXION D'INSTANTANÉ PARTAGÉE, AVEC SON DÉCOMPTE.
///
/// Une entrée de `DepotSqlite._instantanesPartages` : la poignée de lecture
/// et le nombre d'appelants qui la tiennent. La connexion n'est fermée qu'au
/// dernier partant, jamais avant — sinon le `database_closed` mesuré revient.
class _ConnexionInstantane {
  _ConnexionInstantane(this.db);
  final Database db;
  int parts = 1;
}

// ═══════════════════════════════════════════════════════════════════════════
//  SONDES D'INTÉGRITÉ SQLITE (chantier 56 — É1-B)
// ═══════════════════════════════════════════════════════════════════════════
//
//  Ces deux accesseurs n'existaient pas sous forme publique. Ils sont ajoutés
//  ici, et non dans la classe, pour ne modifier AUCUNE signature existante ni
//  l'ordre des membres de `DepotSqlite`.
//
//  Ils sont en LECTURE SEULE : aucun des deux n'écrit, ne migre ni ne purge.

/// `true` si `PRAGMA integrity_check` rend `ok`.
///
/// Un doute sur l'intégrité n'est jamais converti en succès : toute réponse
/// autre que le littéral `ok` rend `false`.
Future<bool> integriteSqliteOk(DepotSqlite depot) async {
  final rows = await depot.requeteBrute('PRAGMA integrity_check');
  if (rows.isEmpty) return false;
  final premiere = rows.first.values.first;
  return premiere is String && premiere.toLowerCase() == 'ok';
}

/// Les violations de clé étrangère signalées par SQLite.
///
/// Rend une liste VIDE quand il n'y en a aucune — jamais `null`.
Future<List<Map<String, Object?>>> violationsClesEtrangeresSqlite(
    DepotSqlite depot) async {
  return depot.requeteBrute('PRAGMA foreign_key_check');
}
