// ═══════════════════════════════════════════════════════════════════════════
//  QuasiGrosParisService — Détection, stockage, helpers v10.75b
//
//  Clé SharedPreferences : 'ia_quasi_gros_paris_v1'
//  Deux sous-clés JSON :
//    'signaux'       → List<GrosPariSurveiller>  (signaux avant course)
//    'quasiGagnants' → List<QuasiGagnant>        (résultats archivés)
//
//  ★ v10.75b PATCH — Nouvelle clé : 'ia_gros_paris_resultats_v1'
//    'grosParisGagnants' → List<GrosPariGagnant> (vrais gagnants ordre/désordre)
//  Clé migration : 'ia_migration_gros_paris_desordre_v1_done'
//
//  Ne modifie JAMAIS : apprentissage IA, poids, premium officiel,
//  streaks, taux officiels, ROI, calendrier principal.
//  CRITIQUE : GrosPariGagnant.utilisableApprentissage = false TOUJOURS.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:math' show min;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'coordination_restauration.dart'; // ★ ARB-34

import '../models/quasi_gros_paris_models.dart';
import '../models/zt_models.dart';
import '../models/pronostic_resultat_utilisateur.dart'; // ★ v10.76
import '../models/resultat_migration_demarrage.dart'; // ★ LOT 6 / A38
import '../models/stats_gros_paris_jour.dart';          // ★ v10.78
import '../widgets/arrivee_reelle_widget.dart' show buildCourseKey;
import '../services/ia_memory_models.dart' show IaPronostic;
import 'pronostic_resultats_repository.dart'; // ★ v10.76

export '../models/quasi_gros_paris_models.dart'
    show
        TypeGrosPari,
        SourceQuasiGagnant,
        NiveauFiabiliteGrosPari,
        couleurNiveau,
        ChevalScoreIA,
        ComparaisonCourseIA,
        comparerCourseIA,
        GrosPariSurveiller,
        QuasiGagnant,
        // ★ v10.75 : évaluateur ordre/désordre
        ResultatPariType,
        EvaluationGrosPari,
        evaluerGrosPari,
        extraireArriveePMUComplete,
        prioritePari,
        // ★ v10.75b PATCH : gros paris gagnants
        ResultatGrosPariStatut,
        GrosPariGagnant,
        evaluerGrosPariOrdreDesordre,
        // ★ v10.76 : évaluateur unifié canonique
        EvaluationPari,
        evaluerPariOrdreDesordre,
        nbChevauxPourType;

export '../models/pronostic_resultat_utilisateur.dart' // ★ v10.76
    show
        PronosticResultatUtilisateur,
        HomeBestBetSnapshot,
        MigrationGrosParisResult;

export '../utils/date_utils.dart' // ★ v10.76
    show
        debutJour,
        finJour,
        dateFiltreStable,
        dateDansPeriodeStable,
        estAujourdhui,
        estDansLesNDerniersjours;

class QuasiGrosParisService {
  QuasiGrosParisService._();
  static final instance = QuasiGrosParisService._();

  static const String storageKey          = 'ia_quasi_gros_paris_v1';
  /// ★ v10.75b : clé séparée pour les vrais gagnants
  static const String storageKeyGagnants  = 'ia_gros_paris_resultats_v1';
  /// ★ v10.75b : flag migration one-shot (stockage initial)
  static const String migrationFlagKey    = 'ia_migration_gros_paris_desordre_v1_done';
  /// ★ v10.77 : flag migration stats — force réinjection dans PronosticResultatsRepository
  ///            pour que les écrans stats voient les Tiercés désordre
  static const String migrationStatsFlagKey = 'ia_migration_gros_paris_stats_v2_done';
  /// ★ v10.79 : flag migration types dérivés — réévalue chaque signal sur tous ses
  ///            sous-types (Quinté+ → Tiercé + Quarté+ + Quinté+) et écrit
  ///            gagnants ET perdants dans le repo pour des stats par type correctes.
  static const String migrationTypesDerivesKey =
      'ia_migration_gros_paris_types_derives_v1_done';

  /// ★ AUDIT 24/12 — CORRECTION (risques n°44..n°47) : LES DRAPEAUX DE MIGRATION
  ///   SONT CONTRÔLÉS. Un `setBool` refusé (false, SANS exception) laissait le
  ///   drapeau absent : la migration était REJOUÉE à chaque démarrage, en
  ///   recalculant tout depuis le 21/05/2026 — sans aucun signal.
  ///
  ///   ── CONTRE-ÉPREUVE D'IDEMPOTENCE (établie au code, pas supposée) ──────
  ///   `recalculerGrosParisHistorique` n'ajoute un gagnant que s'il n'est pas
  ///   déjà là (`dejaPresent`), ne retire un quasi que s'il existe, et n'écrit
  ///   dans `PronosticResultatsRepository` qu'au travers de
  ///   `ajouterOuRemplacer`, qui remplace par (courseKey, typePari, source) —
  ///   donc la même entrée deux fois donne la même entrée. Aucune suppression
  ///   inconditionnelle, aucun `clear()` de données durables côté repo.
  ///   ⇒ Le rejeu est IDEMPOTENT : aucune perte, aucun doublon. Le défaut est
  ///     le SILENCE, pas la corruption.
  ///
  ///   Le refus est donc compté (`nbRefusDrapeauxMigration`) et journalisé ;
  ///   la migration reste rejouable (c'est son rôle), mais elle n'est plus
  ///   silencieuse.
  int _nbRefusDrapeauxMigration = 0;
  int get nbRefusDrapeauxMigration => _nbRefusDrapeauxMigration;

  Object? _derniereErreurDrapeauMigration;
  Object? get derniereErreurDrapeauMigration =>
      _derniereErreurDrapeauMigration;

  Future<bool> _poserDrapeauMigration(
      SharedPreferences prefs, String cle, String operation) async {
    final bool ok = await prefs.setBool(cle, true);
    if (!ok) {
      _nbRefusDrapeauxMigration++;
      _derniereErreurDrapeauMigration = StateError(
          'drapeau de migration NON posé ($cle) par $operation : la migration '
          'sera rejouée au prochain démarrage (rejeu idempotent, aucune perte)');
      // ★ A38 (D2) — LE CACHE DU GREFFON MENT APRÈS UN REFUS.
      //
      //   MESURÉ (contrôle indépendant) : `SharedPreferences.setBool()` écrit
      //   son cache AVANT le magasin (`_setValue`). Sur retour `false`, le
      //   cache porte donc `true` alors que le disque n'a RIEN reçu. Le
      //   `getBool()` de la tentative suivante, dans le même isolat, lit ce
      //   cache et rend `true` — la migration répondait alors `dejaTerminee`
      //   et ne rejouait JAMAIS. Le défaut est en PRODUCTION, pas dans les
      //   tests.
      //
      //   On réaligne donc le cache sur le magasin (`reload()`), exactement
      //   comme `IaMemoryService._resynchroniserCachePrefs` (TG79). Aucun
      //   `resetStatic()` n'est utilisé, aucune clé n'est recréée à `false`,
      //   et un marqueur réellement persisté n'est jamais effacé : `reload()`
      //   RELIT, il n'écrit pas.
      await _resynchroniserCacheDrapeau(prefs, cle, operation);
      if (kDebugMode) debugPrint('[QuasiGros] ⚠️ $_derniereErreurDrapeauMigration');
      return false;
    }
    _derniereErreurDrapeauMigration = null;
    _drapeauxNonConfirmes.remove(cle);
    return true;
  }

  /// ★ A38 (D2) — clés dont le drapeau a été REFUSÉ et dont la persistance
  /// n'a pas encore pu être confirmée. Tant qu'une clé est ici, une nouvelle
  /// tentative ne peut pas conclure `dejaTerminee` sur la seule lecture du
  /// cache : elle vérifie d'abord le MAGASIN.
  final Set<String> _drapeauxNonConfirmes = <String>{};

  /// Réaligne le cache de `prefs` sur le magasin après un refus de drapeau.
  ///
  /// Si la relecture échoue, la clé reste mémorisée dans
  /// [_drapeauxNonConfirmes] : la prochaine tentative saura que le cache de
  /// cette clé n'est PAS une preuve de persistance. Aucune écriture n'est
  /// effectuée ici.
  Future<void> _resynchroniserCacheDrapeau(
      SharedPreferences prefs, String cle, String operation) async {
    _drapeauxNonConfirmes.add(cle);
    try {
      await prefs.reload();
      // Cache = magasin. Le marqueur refusé n'est plus dans le cache : une
      // prochaine tentative relira donc la vraie valeur (`false`), sans jamais
      // qu'on ait écrit `false` pour effacer quoi que ce soit.
      _drapeauxNonConfirmes.remove(cle);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[QuasiGros] ⚠️ resynchronisation du cache prefs impossible '
            'après refus de « $cle » ($operation) : $e — la clé reste '
            'marquée NON CONFIRMÉE');
      }
    }
  }

  /// ★ A38 (D2) — lecture DURABLE d'un drapeau de migration.
  ///
  /// Un `getBool()` nu lit le CACHE du greffon, qui peut porter `true` alors
  /// que le magasin a REFUSÉ l'écriture. Ici :
  ///   · si un refus non résolu a été observé sur cette clé, on resynchronise
  ///     d'abord (`reload()`, lecture seule) ;
  ///   · `true` ne rend `dejaTerminee` que si le MAGASIN le confirme, ce que
  ///     `reload()` établit en remplaçant intégralement le cache.
  /// Aucune clé n'est jamais créée à `false`, aucun marqueur persisté n'est
  /// effacé, aucun `resetStatic()` n'est employé.
  Future<bool?> _drapeauDejaPose(SharedPreferences prefs, String cle) async {
    if (_drapeauxNonConfirmes.contains(cle)) {
      await _resynchroniserCacheDrapeau(prefs, cle, 'lecture durable');
      if (_drapeauxNonConfirmes.contains(cle)) return null;
    }
    return prefs.getBool(cle) ?? false;
  }

  // ─── Données en mémoire ────────────────────────────────────────────────
  final List<GrosPariSurveiller> _signaux         = [];
  final List<QuasiGagnant>       _quasiGagnants   = [];
  /// ★ v10.75b : vrais gagnants ordre/désordre (séparés des quasi)
  final List<GrosPariGagnant>    _grosParisGagnants = [];

  bool _charge = false;

  // ── ★ TG72 — observabilité du refus d'écriture du magasin ─────────────────
  //
  //   MÊME FAMILLE QUE TG69 (PronosticResultatsRepository), TG70
  //   (IaBadgesService) et TG71 (IaUserPrefsService) : `_sauvegarder()`
  //   rendait `void` en jetant les DEUX booléens de `prefs.setString`
  //   (`storageKey` et `storageKeyGagnants`). Un magasin qui REFUSE (retour
  //   `false`, sans exception) produisait une fausse réussite : les signaux
  //   étaient annoncés sauvegardés alors qu'aucune écriture n'avait eu lieu.
  //
  //   AUCUNE règle métier (évaluation ordre/désordre, types dérivés, purge
  //   90 jours, rétention) n'est touchée.
  int _nbRefuseesStockage = 0;
  int get nbRefuseesStockage => _nbRefuseesStockage;
  Object? _derniereErreurEcriture;
  Object? get derniereErreurEcriture => _derniereErreurEcriture;

  /// ★ A38 : DERNIÈRE ERREUR DE LECTURE du magasin (chargement).
  ///
  /// ── POURQUOI CE CHAMP EXISTE ──────────────────────────────────────────
  /// `charger()` absorbe l'erreur (`_charge = true; // ne jamais bloquer`).
  /// MESURÉ : avec une clé de signaux CORROMPUE, `_signaux` reste vide et la
  /// migration ne peut PAS distinguer « le magasin a échoué » de « l'historique
  /// est réellement vide » : elle posait son drapeau (`vide`) et plus rien ne
  /// rattrapait les données. Cette erreur est CONSERVÉE ici, sans changer le
  /// comportement de `charger()` (jamais bloquant, jamais d'exception).
  Object? _derniereErreurLecture;
  Object? get derniereErreurLecture => _derniereErreurLecture;

  List<GrosPariSurveiller> get signaux           => List.unmodifiable(_signaux);
  List<QuasiGagnant>       get quasiGagnants     => List.unmodifiable(_quasiGagnants);
  /// ★ v10.75b : accès lecture seule aux vrais gagnants
  List<GrosPariGagnant>    get grosParisGagnants => List.unmodifiable(_grosParisGagnants);

  // ══════════════════════════════════════════════════════════════════════
  //  HELPERS STATIQUES
  // ══════════════════════════════════════════════════════════════════════

  /// ★ v10.76 : Nombre de chevaux requis depuis le label String (ex: "Tiercé" → 3).
  /// Helper local pour éviter l'ambiguïté avec nbChevauxPourType(TypeGrosPari).
  static int _nbChevauxDepuisLabel(String typePari) {
    final t = typePari.toLowerCase();
    if (t.contains('quint')) return 5;
    if (t.contains('quart')) return 4;
    if (t.contains('tierc') || t.contains('trio')) return 3;
    if (t.contains('coupl')) return 2;
    return 1;
  }

  /// ★ v10.79 : Types dérivés à évaluer depuis un signal.
  /// Un signal Quinté+ contient implicitement Tiercé et Quarté+.
  /// Retourne les labels dans l'ordre croissant (Tiercé → Quarté+ → Quinté+).
  static List<String> _typesDerivesDepuisSignal(String typeLabel) {
    final t = typeLabel.toLowerCase();
    if (t.contains('quint')) return ['Tiercé', 'Quarté+', 'Quinté+'];
    if (t.contains('quart')) return ['Tiercé', 'Quarté+'];
    if (t.contains('tierc') || t.contains('trio')) return ['Tiercé'];
    return [typeLabel]; // fallback : type inconnu traité tel quel
  }

  /// ★ v10.79 : Ordre IA reconstruit depuis classementCompletIA si disponible.
  /// Priorité : classementCompletIA trié par rangIA croissant.
  /// Fallback : signal.numeros tel quel.
  static List<String> _numerosOrdreIA(GrosPariSurveiller signal) {
    if (signal.classementCompletIA.isNotEmpty) {
      final trie = [...signal.classementCompletIA]
        ..sort((a, b) => a.rangIA.compareTo(b.rangIA));
      return trie.map((c) => c.numero).toList();
    }
    return signal.numeros;
  }

  static int nbChevauxPourType(TypeGrosPari type) {
    switch (type) {
      case TypeGrosPari.tierce: return 3;
      case TypeGrosPari.quarte: return 4;
      case TypeGrosPari.quinte: return 5;
    }
  }

  static int nbQuasiRequis(TypeGrosPari type) {
    switch (type) {
      case TypeGrosPari.tierce: return 2;
      case TypeGrosPari.quarte: return 3;
      case TypeGrosPari.quinte: return 4;
    }
  }

  static String labelType(TypeGrosPari type) {
    switch (type) {
      case TypeGrosPari.tierce: return 'Tiercé';
      case TypeGrosPari.quarte: return 'Quarté+';
      case TypeGrosPari.quinte: return 'Quinté+';
    }
  }

  static NiveauFiabiliteGrosPari niveauDepuisFiabilite(double f) {
    if (f >= 80) return NiveauFiabiliteGrosPari.fort;
    if (f >= 65) return NiveauFiabiliteGrosPari.surveiller;
    if (f >= 50) return NiveauFiabiliteGrosPari.speculatif;
    return NiveauFiabiliteGrosPari.eviter;
  }

  static Color couleurFiabilite(NiveauFiabiliteGrosPari niveau) =>
      couleurNiveau(niveau);

  static String explicationGrosPari(GrosPariSurveiller signal) {
    final label = labelType(signal.type);
    final nb    = nbChevauxPourType(signal.type);
    return "L'IA détecte $nb chevaux nettement au-dessus du reste pour un $label. "
        "L'écart avec le cheval suivant est de "
        "+${signal.ecartAvecSuivant.toStringAsFixed(1)} points, "
        "ce qui crée un signal intéressant mais spéculatif.";
  }

  // ══════════════════════════════════════════════════════════════════════
  //  PERSISTENCE
  // ══════════════════════════════════════════════════════════════════════

  Future<void> charger() async {
    // ★ A38 (D1) — UN CHARGEMENT DONT LA LECTURE A ÉCHOUÉ N'EST PAS UN CACHE
    //   VALIDE.
    //
    //   MESURÉ : `_charge = true` était posé y compris dans le `catch`. Toute
    //   relecture ultérieure sortait immédiatement — une source RÉPARÉE ne
    //   pouvait donc plus être relue, et la migration restait bloquée en
    //   échec pour toujours, ou pire, concluait « historique vide ».
    //   Désormais : tant que `_derniereErreurLecture` est non nul, une nouvelle
    //   tentative LÉGITIME relit réellement la source. Aucune boucle
    //   automatique n'est créée : c'est l'appelant qui décide de réessayer.
    if (_charge && _derniereErreurLecture == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();

      // ★ A38 (D1) — RELIRE LA SOURCE, PAS LE CACHE.
      //
      //   Après une lecture en échec (ou partielle), le cache du greffon peut
      //   encore porter la valeur ILLISIBLE : une source RÉPARÉE sur le disque
      //   ne serait alors jamais vue, et la migration resterait bloquée à
      //   jamais. `reload()` relit le magasin (lecture seule, n'écrit rien) et
      //   remplace intégralement le cache. Aucune boucle automatique : c'est
      //   l'appelant qui décide de retenter.
      if (_derniereErreurLecture != null) {
        try {
          await prefs.reload();
        } catch (e) {
          if (kDebugMode) {
            debugPrint('[QuasiGros] ⚠️ relecture du magasin impossible : $e');
          }
        }
      }

      // Les erreurs d'ENTRÉE ne sont plus seulement journalisées : elles sont
      // comptées. Un blob lisible dont une entrée est corrompue n'est pas un
      // historique sain — la migration ne doit pas le traiter comme vide (D1).
      int illisibles = 0;
      final List<String> motifsIllisibles = <String>[];

      // ── Signaux + quasi-gagnants (clé historique) ───────────────────────
      final raw   = prefs.getString(storageKey);
      if (raw != null && raw.isNotEmpty) {
        final map = json.decode(raw) as Map<String, dynamic>;

        _signaux.clear();
        for (final item in (map['signaux'] as List? ?? [])) {
          try {
            _signaux.add(GrosPariSurveiller.fromJson(item as Map<String, dynamic>));
          } catch (e) {
            illisibles++;
            motifsIllisibles.add('signal: $e');
            if (kDebugMode) debugPrint('[QuasiGros] signal corrompu ignoré: $e');
          }
        }

        _quasiGagnants.clear();
        for (final item in (map['quasiGagnants'] as List? ?? [])) {
          try {
            _quasiGagnants.add(QuasiGagnant.fromJson(item as Map<String, dynamic>));
          } catch (e) {
            illisibles++;
            motifsIllisibles.add('quasiGagnant: $e');
            if (kDebugMode) debugPrint('[QuasiGros] quasi-gagnant corrompu ignoré: $e');
          }
        }
      }

      // ── ★ v10.75b : Gros paris gagnants (nouvelle clé séparée) ──────────
      final rawGagnants = prefs.getString(storageKeyGagnants);
      if (rawGagnants != null && rawGagnants.isNotEmpty) {
        final mapG = json.decode(rawGagnants) as Map<String, dynamic>;
        _grosParisGagnants.clear();
        for (final item in (mapG['grosParisGagnants'] as List? ?? [])) {
          try {
            _grosParisGagnants.add(
                GrosPariGagnant.fromJson(item as Map<String, dynamic>));
          } catch (e) {
            illisibles++;
            motifsIllisibles.add('grosPariGagnant: $e');
            if (kDebugMode) debugPrint('[QuasiGros] gros-pari-gagnant corrompu ignoré: $e');
          }
        }
      }

      if (kDebugMode) {
        debugPrint('[QuasiGros] Chargé : ${_signaux.length} signaux, '
            '${_quasiGagnants.length} quasi-gagnants, '
            '${_grosParisGagnants.length} gros-paris-gagnants'
            '${illisibles == 0 ? '' : ' — $illisibles entrée(s) ILLISIBLE(S)'}');
      }
      _charge = true;
      // ★ D1 : une lecture PARTIELLE laisse l'erreur en place. Un historique
      //   amputé n'est pas un historique vide, et `_derniereErreurLecture`
      //   reste donc non nul : la migration refusera de consommer son drapeau
      //   et le prochain `charger()` relira (source peut-être réparée).
      _derniereErreurLecture = illisibles == 0
          ? null
          : StateError('$illisibles entrée(s) illisible(s) du magasin Gros '
              'Paris (${motifsIllisibles.first})');
    } catch (e) {
      if (kDebugMode) debugPrint('[QuasiGros] Erreur chargement (ignoré): $e');
      _derniereErreurLecture = e; // ★ A38 : l'erreur est NOMMÉE, jamais jetée
      _charge = true; // ne jamais bloquer le démarrage
    }
  }

  /// ★ TG72 — rend `true` seulement si les DEUX écritures ont été acceptées.
  ///
  ///   `false` = le magasin a REFUSÉ (au moins une clé) ou a levé. Le refus
  ///   est compté et exposé (`nbRefuseesStockage`), jamais avalé en silence.
  Future<bool> _sauvegarder() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // ── Signaux + quasi (clé historique inchangée) ───────────────────────
      final map = {
        'signaux':       _signaux.map((s) => s.toJson()).toList(),
        'quasiGagnants': _quasiGagnants.map((q) => q.toJson()).toList(),
      };
      final bool okSignaux = await prefs.setString(storageKey, json.encode(map));
      // ── ★ v10.75b : Gros paris gagnants (clé séparée) ────────────────────
      final mapG = {
        'grosParisGagnants': _grosParisGagnants.map((g) => g.toJson()).toList(),
      };
      final bool okGagnants = await prefs.setString(storageKeyGagnants, json.encode(mapG));
      if (!okSignaux || !okGagnants) {
        _nbRefuseesStockage++;
        if (kDebugMode) {
          debugPrint('[QuasiGros] ⚠️ Sauvegarde REFUSÉE par le magasin '
              '(signaux=${okSignaux ? 'ok' : 'REFUS'}, '
              'gagnants=${okGagnants ? 'ok' : 'REFUS'}, '
              'refus n°$_nbRefuseesStockage)');
        }
      }
      return okSignaux && okGagnants;
    } catch (e) {
      _derniereErreurEcriture = e;
      if (kDebugMode) debugPrint('[QuasiGros] Erreur sauvegarde: $e');
      return false;
    }
  }

  // ══════════════════════════════════════════════════════════════════════
  //  ★ v10.75b — GROS PARIS GAGNANTS (Ordre/Désordre)
  // ══════════════════════════════════════════════════════════════════════

  /// Enregistre un vrai gagnant (ordre ou désordre) SANS toucher le gradient.
  /// Règle : appeler AVANT d'appeler detecterQuasiGagnant().
  /// Si l'évaluation est un vrai gagnant → enregistre ici et retourne true.
  /// Supprime également le quasi éventuellement présent pour cette course.
  Future<bool> enregistrerGrosPariGagnant({
    required GrosPariSurveiller signal,
    required EvaluationGrosPari evaluation,
    required List<String>       arriveePMUComplete,
  }) async {
    // Sécurité : ne rien faire si ce n'est pas un vrai gagnant
    if (!evaluation.estGagnant) return false;

    // ★ ARB-34 — L'AUTORISATION EST PRISE AVANT TOUTE MUTATION RAM.
    //
    //   MESURÉ : la mutation de `_grosParisGagnants` et
    //   `_quasiGagnants` précède `_sauvegarder()` DANS LA MÊME SECTION
    //   SYNCHRONE. Une garde placée dans `_sauvegarder()` serait donc trop
    //   tardive : le gagnant serait en RAM et jamais persisté — il
    //   disparaîtrait au redémarrage suivant, silencieusement (c'est
    //   exactement ce qu'ARB-30 a mesuré sur les badges).
    //
    //   `let` couvre TOUTE l'opération, `charger()` compris.
    return CoordinationRestauration.instance.executerEcriture<bool>(
      operation: 'QGP.enregistrerGrosPariGagnant',
      lorsqueRefuse: () {
        if (kDebugMode) {
          debugPrint('[QuasiGros] enregistrerGrosPariGagnant REPORTÉ : '
              'restauration en cours — aucune mutation, aucune écriture');
        }
        // ⚠️ On rend `false` SANS avoir touché la mémoire. `false` signifie
        //    déjà « pas enregistré » pour les appelants existants.
        return false;
      },
      action: () async {
        await charger();

        // Idempotence : vérifier si déjà enregistré pour cette course
        final dejaPresentIdx = _grosParisGagnants.indexWhere(
          (g) => g.courseKey == signal.courseKey && g.typePari == evaluation.typePari,
        );
        if (dejaPresentIdx >= 0) {
          if (kDebugMode) {
            debugPrint('[QuasiGros] Gagnant déjà enregistré pour '
                '${signal.courseKey} — ${evaluation.typePari}');
          }
          return true; // déjà présent, idempotent
        }

        // Créer le vrai gagnant
        final gagnant = GrosPariGagnant.depuisSignal(
          signal:             signal,
          evaluation:         evaluation,
          arriveePMUComplete: arriveePMUComplete,
        );
        // ★ TG72 — instantané AVANT mutation (RAM = disque en cas de refus).
        final List<GrosPariGagnant> avantGagnants = List.of(_grosParisGagnants);
        final List<QuasiGagnant>    avantQuasi    = List.of(_quasiGagnants);
        _grosParisGagnants.add(gagnant);

        // ── Nettoyer le quasi éventuel pour cette course ────────────────────
        // Un quasi sur la même course ne doit pas coexister avec un vrai gagnant
        final nbAvant = _quasiGagnants.length;
        _quasiGagnants.removeWhere((q) =>
            q.courseKey == signal.courseKey &&
            q.source == SourceQuasiGagnant.grosParisSurveiller);
        final nbSupprimes = nbAvant - _quasiGagnants.length;

        final bool ecrite = await _sauvegarder();
        if (!ecrite) {
          _grosParisGagnants
            ..clear()
            ..addAll(avantGagnants);
          _quasiGagnants
            ..clear()
            ..addAll(avantQuasi);
          if (kDebugMode) {
            debugPrint('[QuasiGros] ⛔ écriture REFUSÉE — gagnant '
                '« ${gagnant.labelStatut} » NON enregistré, mémoire restaurée');
          }
          // `false` signifie déjà « pas enregistré » pour les appelants.
          return false;
        }

        if (kDebugMode) {
          debugPrint('[QuasiGros] ✅ Gagnant enregistré : '
              '${gagnant.labelStatut} — ${signal.nomCourse} '
              '(${nbSupprimes > 0 ? "$nbSupprimes quasi supprimés" : "pas de quasi à supprimer"})');
        }
        return true;
      },
    );
  }

  // ══════════════════════════════════════════════════════════════════════
  //  ★ v10.75b — MIGRATION HISTORIQUE (one-shot, idempotente)
  // ══════════════════════════════════════════════════════════════════════

  /// Migration one-shot : rescanne les signaux × arrivées PMU disponibles
  /// pour reclasser les anciens quasi devenus vrais gagnants.
  /// Idempotente : protégée par flag 'ia_migration_gros_paris_desordre_v1_done'.
  /// ★ v10.76 : retourne MigrationGrosParisResult avec logs complets.
  /// JAMAIS bloquante — erreur = log + retour silencieux.
  ///
  /// ★ BLOC 3 / LOT 6 — A38 : LA MÉTHODE REND DÉSORMAIS UN
  /// [ResultatMigrationDemarrage]. Trois conséquences, et une seule règle :
  ///   1. le `bool` de [_poserDrapeauMigration] n'est plus JETÉ — un refus de
  ///      pose du drapeau est un échec, pas un succès silencieux ;
  ///   2. le drapeau n'est posé QUE si le recalcul a RÉELLEMENT eu lieu sur
  ///      une lecture réussie (`result.migrationPossible`). Un refus de la
  ///      coordination, un fournisseur indisponible, une écriture refusée ou
  ///      une exception laissent la migration À REFAIRE ;
  ///   3. la décision ne se déduit JAMAIS d'un compteur nul : un historique
  ///      réellement vide est nommé (`vide`), une lecture qui n'a pas abouti
  ///      aussi (`echec`).
  /// ⚠️ AUCUNE CLÉ, AUCUNE RÈGLE, AUCUN FILTRE, AUCUN SEUIL N'EST MODIFIÉ.
  Future<ResultatMigrationDemarrage> migrerGrosParisDesordreSiBesoin() async {
    const nom = 'migrerGrosParisDesordreSiBesoin';
    try {
      final prefs = await SharedPreferences.getInstance();
      // ★ A38 (D2) — lecture DURABLE du drapeau : un refus antérieur a pu
      //   laisser `true` dans le CACHE du greffon alors que le disque n'a
      //   rien reçu. `_drapeauDejaPose` réaligne alors sur le magasin.
      final migrationFaite = await _drapeauDejaPose(prefs, migrationFlagKey);
      if (migrationFaite == null) {
        return const ResultatMigrationDemarrage(
          nom: nom,
          etat: EtatMigrationDemarrage.echec,
          detail: 'drapeau non confirmé : relecture du magasin impossible',
        );
      }
      if (migrationFaite) {
        if (kDebugMode) {
          debugPrint('[GROS_PARIS_MIGRATION] déjà effectuée — skip');
        }
        return const ResultatMigrationDemarrage(
          nom: nom,
          etat: EtatMigrationDemarrage.dejaTerminee,
        );
      }

      if (kDebugMode) debugPrint('[GROS_PARIS_MIGRATION] START');

      await charger();

      // ★ A38 (D1) — GARDE DE SOURCE, IMMÉDIATEMENT APRÈS `charger()` ET
      //   AVANT `if (_signaux.isEmpty)`.
      //
      //   MESURÉ (contrôle indépendant) : une clé de signaux corrompue laisse
      //   `_signaux` vide. Sans cette garde, la migration concluait
      //   « historique réellement vide » et POSAIT SON DRAPEAU — plus rien ne
      //   rattrapait les données. Une source illisible N'EST PAS un historique
      //   vide.
      final Object? erreurLecture = _derniereErreurLecture;
      if (erreurLecture != null) {
        if (kDebugMode) {
          debugPrint('[GROS_PARIS_MIGRATION] lecture Gros Paris impossible : '
              '$erreurLecture — drapeau NON posé');
        }
        return ResultatMigrationDemarrage(
          nom: nom,
          etat: EtatMigrationDemarrage.echec,
          detail: 'lecture Gros Paris impossible : $erreurLecture '
              '— drapeau NON posé',
        );
      }

      if (_signaux.isEmpty) {
        // Aucun signal historique → marquer quand même comme fait.
        // ★ A38 : MAIS seulement si le drapeau a réellement été accepté.
        final bool drapeau = await _poserDrapeauMigration(
            prefs, migrationFlagKey, 'migrerGrosParisDesordreSiBesoin(vide)');
        if (kDebugMode) debugPrint('[GROS_PARIS_MIGRATION] aucun signal — DONE');
        return ResultatMigrationDemarrage(
          nom: nom,
          etat: drapeau
              ? EtatMigrationDemarrage.vide
              : EtatMigrationDemarrage.refusee,
          relecture: 0,
          detail: drapeau
              ? 'aucun signal historique (historique réellement vide)'
              : 'drapeau de migration refusé par le magasin',
        );
      }

      // ★ v10.76 : recalcul depuis le 21/05/2026 jusqu'à aujourd'hui
      final debut = DateTime(2026, 5, 21);
      final fin   = DateTime.now();
      final result = await recalculerGrosParisHistorique(
        debut: debut, fin: fin,
      );

      if (kDebugMode) {
        debugPrint('[GROS_PARIS_MIGRATION] signaux=${result.signauxAnalyses}');
        debugPrint('[GROS_PARIS_MIGRATION] gagnants=${result.gagnantsDesordre}');
        debugPrint('[GROS_PARIS_MIGRATION] quasiSupprimes=${result.quasiSupprimes}');
        debugPrint('[GROS_PARIS_MIGRATION] issue=${result.issue.name}');
      }

      // ★ A38 : LE DRAPEAU N'EST POSÉ QUE SI LE RECALCUL A EU LIEU.
      //
      //   Un refus de la coordination (`refuseParCoordination`), un fournisseur
      //   d'arrivées indisponible, une écriture refusée par le magasin ou une
      //   exception laissent `result.migrationPossible` FAUX : la migration
      //   reste à refaire au prochain démarrage. Avant, le drapeau était posé
      //   dans tous ces cas et plus rien ne rattrapait les données manquantes.
      if (!result.migrationPossible) {
        return ResultatMigrationDemarrage(
          nom: nom,
          etat: EtatMigrationDemarrage.refusee,
          relecture: result.signauxAnalyses,
          detail: 'recalcul non exploitable '
              '(${result.issue.name}${result.detailIssue == null ? '' : ' — ${result.detailIssue}'}) '
              '— drapeau NON posé, migration à rejouer',
        );
      }

      final bool drapeau = await _poserDrapeauMigration(
          prefs, migrationFlagKey, 'migrerGrosParisDesordreSiBesoin');

      if (kDebugMode) {
        debugPrint('[GROS_PARIS_MIGRATION] DONE — '
            '${_grosParisGagnants.length} gagnants au total');
      }

      return ResultatMigrationDemarrage(
        nom: nom,
        etat: drapeau
            ? (result.issue == IssueRecalculGrosParis.rienAMigrer
                ? EtatMigrationDemarrage.vide
                : EtatMigrationDemarrage.terminee)
            : EtatMigrationDemarrage.refusee,
        ecrituresConfirmees: result.gagnantsDesordre,
        relecture: result.signauxAnalyses,
        detail: drapeau
            ? null
            : 'drapeau de migration refusé par le magasin',
      );
    } catch (e) {
      // JAMAIS bloquant
      if (kDebugMode) debugPrint('[GROS_PARIS_MIGRATION] ERROR $e');
      // ★ A38 : l'échec est NOMMÉ, jamais confondu avec un succès.
      return ResultatMigrationDemarrage(
        nom: nom,
        etat: EtatMigrationDemarrage.echec,
        detail: 'exception : $e — drapeau NON posé',
      );
    }
  }

  /// ★ v10.77 — Migration stats v2 : réinjecte les gros paris gagnants
  /// dans PronosticResultatsRepository pour les rendre visibles dans tous
  /// les écrans stats (Précision par type, Calendrier OR, Mémoire IA).
  ///
  /// Idempotente : protégée par flag 'ia_migration_gros_paris_stats_v2_done'.
  /// Rejoue depuis le 21/05/2026 (première date avec des gros paris).
  /// JAMAIS bloquante — erreur = log + retour silencieux.
  /// ★ A38 : rend [ResultatMigrationDemarrage] ; drapeau posé seulement si le
  /// recalcul a réellement eu lieu (voir `migrerGrosParisDesordreSiBesoin`).
  Future<ResultatMigrationDemarrage> migrerGrosParisStatsSiBesoin() async {
    const nom = 'migrerGrosParisStatsSiBesoin';
    try {
      final prefs = await SharedPreferences.getInstance();
      // ★ A38 (D2) — lecture DURABLE du drapeau : un refus antérieur a pu
      //   laisser `true` dans le CACHE du greffon alors que le disque n'a
      //   rien reçu. `_drapeauDejaPose` réaligne alors sur le magasin.
      final migrationFaite = await _drapeauDejaPose(prefs, migrationStatsFlagKey);
      if (migrationFaite == null) {
        return const ResultatMigrationDemarrage(
          nom: nom,
          etat: EtatMigrationDemarrage.echec,
          detail: 'drapeau non confirmé : relecture du magasin impossible',
        );
      }
      if (migrationFaite) {
        if (kDebugMode) {
          debugPrint('[GROS_PARIS_STATS_V2] déjà effectuée — skip');
        }
        return const ResultatMigrationDemarrage(
          nom: nom,
          etat: EtatMigrationDemarrage.dejaTerminee,
        );
      }

      if (kDebugMode) debugPrint('[GROS_PARIS_STATS_V2] START');

      await charger();

      // ★ A38 (D1) — garde de source AVANT toute lecture dépendante.
      final Object? erreurLectureGrosParis = _derniereErreurLecture;
      if (erreurLectureGrosParis != null) {
        if (kDebugMode) {
          debugPrint('[GROS_PARIS_STATS_V2] lecture Gros Paris impossible : '
              '$erreurLectureGrosParis — drapeau NON posé');
        }
        return ResultatMigrationDemarrage(
          nom: nom,
          etat: EtatMigrationDemarrage.echec,
          detail: 'lecture Gros Paris impossible : $erreurLectureGrosParis '
              '— drapeau NON posé',
        );
      }

      // ★ A38 (D3) — contrôle de lecture du DÉPÔT CIBLE avant le recalcul
      //   partagé. Un dépôt illisible ne doit pas être réécrit : la valeur
      //   brute originale est la seule copie des résultats de l'utilisateur.
      final Object? depotInexploitable = await PronosticResultatsRepository
          .instance
          .causeDepotInexploitable();
      if (depotInexploitable != null) {
        if (kDebugMode) {
          debugPrint('[GROS_PARIS_STATS_V2] dépôt des résultats '
              'inexploitable : $depotInexploitable — drapeau NON posé');
        }
        return ResultatMigrationDemarrage(
          nom: nom,
          etat: EtatMigrationDemarrage.echec,
          detail: 'dépôt des résultats illisible : $depotInexploitable '
              '— drapeau NON posé, blob original préservé',
        );
      }

      // Charger le repository existant
      await PronosticResultatsRepository.instance.charger();

      // Recalculer depuis le 21/05/2026 pour forcer la réinjection dans le repository
      // (même si la migration v1 a déjà tourné — le repository était écrit mais pas lu)
      final debut = DateTime(2026, 5, 21);
      final fin   = DateTime.now();

      final result = await recalculerGrosParisHistorique(
        debut: debut, fin: fin,
      );

      if (kDebugMode) {
        debugPrint('[GROS_PARIS_STATS_V2] signaux=${result.signauxAnalyses}');
        debugPrint('[GROS_PARIS_STATS_V2] gagnants=${result.gagnantsDesordre}');
        debugPrint('[GROS_PARIS_STATS_V2] quasiSupprimes=${result.quasiSupprimes}');
        debugPrint('[GROS_PARIS_STATS_V2] issue=${result.issue.name}');
        debugPrint('[GROS_PARIS_STATS_V2] repository=${PronosticResultatsRepository.instance.tous.length} entrées');
      }

      // ★ A38 : le drapeau n'est posé que si le recalcul a eu lieu.
      if (!result.migrationPossible) {
        return ResultatMigrationDemarrage(
          nom: nom,
          etat: EtatMigrationDemarrage.refusee,
          relecture: result.signauxAnalyses,
          detail: 'recalcul non exploitable '
              '(${result.issue.name}${result.detailIssue == null ? '' : ' — ${result.detailIssue}'}) '
              '— drapeau NON posé, migration à rejouer',
        );
      }

      final bool drapeau = await _poserDrapeauMigration(
          prefs, migrationStatsFlagKey, 'migrerGrosParisStatsSiBesoin');

      if (kDebugMode) {
        debugPrint('[GROS_PARIS_STATS_V2] DONE');
      }

      return ResultatMigrationDemarrage(
        nom: nom,
        etat: drapeau
            ? (result.issue == IssueRecalculGrosParis.rienAMigrer
                ? EtatMigrationDemarrage.vide
                : EtatMigrationDemarrage.terminee)
            : EtatMigrationDemarrage.refusee,
        ecrituresConfirmees: result.gagnantsDesordre,
        relecture: result.signauxAnalyses,
        detail: drapeau
            ? null
            : 'drapeau de migration refusé par le magasin',
      );
    } catch (e) {
      // JAMAIS bloquant
      if (kDebugMode) debugPrint('[GROS_PARIS_STATS_V2] ERROR $e');
      return ResultatMigrationDemarrage(
        nom: nom,
        etat: EtatMigrationDemarrage.echec,
        detail: 'exception : $e — drapeau NON posé',
      );
    }
  }

  /// ★ v10.79 — Migration types dérivés (one-shot, idempotente).
  ///
  /// Rejoue tous les signaux depuis le 21/05/2026 en évaluant chaque sous-type
  /// dérivé (Quinté+ → Tiercé + Quarté+ + Quinté+) et écrit TOUS les résultats
  /// (gagnants ET perdants) dans PronosticResultatsRepository pour que les stats
  /// par type soient correctes.
  ///
  /// Protégée par flag 'ia_migration_gros_paris_types_derives_v1_done'.
  /// JAMAIS bloquante — erreur = log + retour silencieux.
  /// ★ A38 : rend [ResultatMigrationDemarrage] ; drapeau posé seulement si le
  /// recalcul a réellement eu lieu.
  Future<ResultatMigrationDemarrage> migrerStatsParTypesSiBesoin() async {
    const nom = 'migrerStatsParTypesSiBesoin';
    try {
      final prefs = await SharedPreferences.getInstance();
      // ★ A38 (D2) — lecture DURABLE du drapeau : un refus antérieur a pu
      //   laisser `true` dans le CACHE du greffon alors que le disque n'a
      //   rien reçu. `_drapeauDejaPose` réaligne alors sur le magasin.
      final migrationFaite = await _drapeauDejaPose(prefs, migrationTypesDerivesKey);
      if (migrationFaite == null) {
        return const ResultatMigrationDemarrage(
          nom: nom,
          etat: EtatMigrationDemarrage.echec,
          detail: 'drapeau non confirmé : relecture du magasin impossible',
        );
      }
      if (migrationFaite) {
        if (kDebugMode) {
          debugPrint('[GROS_PARIS_TYPES_DERIVES] déjà effectuée — skip');
        }
        return const ResultatMigrationDemarrage(
          nom: nom,
          etat: EtatMigrationDemarrage.dejaTerminee,
        );
      }

      if (kDebugMode) debugPrint('[GROS_PARIS_TYPES_DERIVES] START');

      await charger();

      // ★ A38 (D1) — garde de source AVANT toute lecture dépendante.
      final Object? erreurLectureGrosParis = _derniereErreurLecture;
      if (erreurLectureGrosParis != null) {
        if (kDebugMode) {
          debugPrint('[GROS_PARIS_TYPES_DERIVES] lecture Gros Paris impossible : '
              '$erreurLectureGrosParis — drapeau NON posé');
        }
        return ResultatMigrationDemarrage(
          nom: nom,
          etat: EtatMigrationDemarrage.echec,
          detail: 'lecture Gros Paris impossible : $erreurLectureGrosParis '
              '— drapeau NON posé',
        );
      }

      // ★ A38 (D3) — contrôle de lecture du DÉPÔT CIBLE avant le recalcul.
      final Object? depotInexploitable = await PronosticResultatsRepository
          .instance
          .causeDepotInexploitable();
      if (depotInexploitable != null) {
        if (kDebugMode) {
          debugPrint('[GROS_PARIS_TYPES_DERIVES] dépôt des résultats '
              'inexploitable : $depotInexploitable — drapeau NON posé');
        }
        return ResultatMigrationDemarrage(
          nom: nom,
          etat: EtatMigrationDemarrage.echec,
          detail: 'dépôt des résultats illisible : $depotInexploitable '
              '— drapeau NON posé, blob original préservé',
        );
      }

      await PronosticResultatsRepository.instance.charger();

      final debut = DateTime(2026, 5, 21);
      final fin   = DateTime.now();

      final result = await recalculerGrosParisHistorique(
        debut: debut, fin: fin,
      );

      if (kDebugMode) {
        debugPrint('[GROS_PARIS_TYPES_DERIVES] signaux=${result.signauxAnalyses}');
        debugPrint('[GROS_PARIS_TYPES_DERIVES] gagnants=${result.gagnantsDesordre}');
        debugPrint('[GROS_PARIS_TYPES_DERIVES] quasiSupprimes=${result.quasiSupprimes}');
        debugPrint('[GROS_PARIS_TYPES_DERIVES] issue=${result.issue.name}');
        debugPrint('[GROS_PARIS_TYPES_DERIVES] repository='
            '${PronosticResultatsRepository.instance.tous.length} entrées');
      }

      // ★ A38 : le drapeau n'est posé que si le recalcul a eu lieu.
      if (!result.migrationPossible) {
        return ResultatMigrationDemarrage(
          nom: nom,
          etat: EtatMigrationDemarrage.refusee,
          relecture: result.signauxAnalyses,
          detail: 'recalcul non exploitable '
              '(${result.issue.name}${result.detailIssue == null ? '' : ' — ${result.detailIssue}'}) '
              '— drapeau NON posé, migration à rejouer',
        );
      }

      final bool drapeau = await _poserDrapeauMigration(
          prefs, migrationTypesDerivesKey, 'migrerStatsParTypesSiBesoin');

      if (kDebugMode) debugPrint('[GROS_PARIS_TYPES_DERIVES] DONE');

      return ResultatMigrationDemarrage(
        nom: nom,
        etat: drapeau
            ? (result.issue == IssueRecalculGrosParis.rienAMigrer
                ? EtatMigrationDemarrage.vide
                : EtatMigrationDemarrage.terminee)
            : EtatMigrationDemarrage.refusee,
        ecrituresConfirmees: result.gagnantsDesordre,
        relecture: result.signauxAnalyses,
        detail: drapeau
            ? null
            : 'drapeau de migration refusé par le magasin',
      );
    } catch (e) {
      if (kDebugMode) debugPrint('[GROS_PARIS_TYPES_DERIVES] ERROR $e');
      return ResultatMigrationDemarrage(
        nom: nom,
        etat: EtatMigrationDemarrage.echec,
        detail: 'exception : $e — drapeau NON posé',
      );
    }
  }

  /// Rescanne les signaux × arrivées PMU depuis IaMemoryService.
  /// Reclasse quasi→gagnant et nettoie _quasiGagnants.
  /// ★ v10.76 : retourne MigrationGrosParisResult avec compteurs.
  /// ★ v10.79 : évalue tous les types dérivés, écrit gagnants ET perdants.
  /// Appelée par la migration one-shot et peut être relancée manuellement.
  Future<MigrationGrosParisResult> recalculerGrosParisHistorique({
    required DateTime debut,
    required DateTime fin,
  }) async {
    // ★ ARB-34 — RÉENTRANCE EXPLICITE, ET C'EST LE CAS QUI L'EXIGE.
    //
    //   Cette méthode écrit dans `PronosticResultatsRepository` (l.~620) en
    //   plus de ses propres listes. Elle appelle donc `ajouterOuRemplacer()`
    //   APRÈS avoir pris sa propre autorisation.
    //
    //   Sans réentrance, `ajouterOuRemplacer()` demanderait une seconde
    //   autorisation ; si une restauration démarrait entre-temps et appelait
    //   `suspendre()`, celle-ci attendrait une écriture EN VOL QUI ATTEND SA
    //   PROPRE AUTORISATION — interblocage jusqu'au délai de 5 s, puis échec
    //   de la restauration. La réentrance par zone supprime ce cas : l'appel
    //   imbriqué est reconnu et ne crée AUCUNE seconde écriture en vol.
    //
    //   ⚠️ AUCUNE RÈGLE MÉTIER N'EST TOUCHÉE : les compteurs, les évaluations
    //      et les qualifications restent exactement les mêmes.
    return CoordinationRestauration.instance
        .executerEcriture<MigrationGrosParisResult>(
      operation: 'QGP.recalculerGrosParisHistorique',
      lorsqueRefuse: () {
        if (kDebugMode) {
          debugPrint('[QuasiGros] recalculerGrosParisHistorique REPORTÉ : '
              'restauration en cours — aucun recalcul, aucune écriture');
        }
        // ⚠️ Aucun recalcul n'a eu lieu : rendre un résultat à zéro est
        //    EXACT, ce n'est pas une valeur inventée.
        // ★ A38 : et l'issue le DIT, pour que la migration ne confonde pas
        //   ce refus avec un historique vide.
        return MigrationGrosParisResult(
          signauxAnalyses:  0,
          gagnantsDesordre: 0,
          quasiSupprimes:   0,
          issue:            IssueRecalculGrosParis.refuseParCoordination,
          detailIssue:      'période de restauration ouverte',
        );
      },
      action: () => _executerRecalculHistorique(debut: debut, fin: fin),
    );
  }

  /// Corps historique de [recalculerGrosParisHistorique], déplacé tel quel.
  ///
  /// ⚠️ AUCUNE LIGNE DE LOGIQUE N'A CHANGÉ : seule l'enveloppe d'autorisation
  /// a été ajoutée autour. Le déplacement rend la réentrance lisible sans
  /// réindenter 130 lignes de règles métier, ce qui aurait été le meilleur
  /// moyen d'en modifier une par accident.
  Future<MigrationGrosParisResult> _executerRecalculHistorique({
    required DateTime debut,
    required DateTime fin,
  }) async {
    int signauxAnalyses  = 0;
    int nbNouveauxGagnants  = 0;
    int nbQuasiSupprimes    = 0;
    // ★ A38 : ISSEU D'ÉCRITURE DES RÉSULTATS (dépôt partagé).
    //
    //   MESURÉ : `ajouterOuRemplacer()` rendait `void` ; un refus (coordination
    //   ou magasin) était indistinguable d'une réussite. Les migrations 2 et 3
    //   posaient alors leur drapeau alors que le dépôt était incomplet.
    //   `nbEcrituresResultats` compte les écritures RÉELLEMENT acceptées,
    //   `nbEcrituresRefusees` les refus — les deux sont mesurés, jamais déduits.
    int nbEcrituresResultats = 0;
    int nbEcrituresRefusees  = 0;
    IssueAjoutResultat? premiereCauseRefus;
    // ★ A38 : issue du recalcul — c'est ELLE, et non un compteur nul, que la
    //   migration consulte pour décider si elle peut se déclarer terminée.
    IssueRecalculGrosParis issue = IssueRecalculGrosParis.effectue;
    String? detailIssue;

    try {
      await charger();

      // ★ A38 (D1) — GARDE DE SOURCE AVANT TOUTE LECTURE DÉPENDANTE, MUTATION
      //   RAM OU ÉCRITURE. C'est le chemin PARTAGÉ par les trois migrations
      //   QGP : une source illisible ne doit jamais produire `rienAMigrer`
      //   (ce qui ferait poser le drapeau), ni une écriture sur des données
      //   amputées.
      final Object? erreurLecture = _derniereErreurLecture;
      if (erreurLecture != null) {
        if (kDebugMode) {
          debugPrint('[QuasiGros] recalculerHistorique : lecture Gros Paris '
              'impossible ($erreurLecture) — aucun recalcul, aucune écriture');
        }
        return MigrationGrosParisResult(
          signauxAnalyses:  0,
          gagnantsDesordre: 0,
          quasiSupprimes:   0,
          issue:            IssueRecalculGrosParis.echec,
          detailIssue:      'lecture Gros Paris impossible : $erreurLecture',
        );
      }

      // Accès sans dépendance circulaire via IaMemoryPronosticsAccessor
      final iaMemory = IaMemoryPronosticsAccessor.getArriveesPMU();
      if (iaMemory == null) {
        if (kDebugMode) {
          debugPrint('[QuasiGros] recalculerHistorique : IaMemoryService non disponible');
        }
        // ★ A38 : un fournisseur INDISPONIBLE n'est pas un historique vide.
        //   Avant, ce cas rendait le même triplet de zéros qu'un historique
        //   vide, et la migration posait son drapeau : le rattrapage était
        //   perdu pour toujours.
        return MigrationGrosParisResult(
          signauxAnalyses:  0,
          gagnantsDesordre: 0,
          quasiSupprimes:   0,
          issue:            IssueRecalculGrosParis.echec,
          detailIssue:      'fournisseur d\'arrivées PMU indisponible',
        );
      }

      // ★ A38 (D3) — contrôle de lecture du DÉPÔT CIBLE avant toute mutation
      //   RAM ou écriture. Un dépôt illisible serait réécrit par
      //   `ajouterOuRemplacer()` : la valeur brute originale, seule copie des
      //   résultats de l'utilisateur, serait définitivement perdue. Ici, la
      //   garde précède la première mutation et l'issue le DIT (`echec`), pour
      //   que la migration ne consomme aucun drapeau.
      final Object? depotInexploitable =
          await PronosticResultatsRepository.instance.causeDepotInexploitable();
      if (depotInexploitable != null) {
        if (kDebugMode) {
          debugPrint('[QuasiGros] recalculerHistorique : dépôt des résultats '
              'inexploitable ($depotInexploitable) — aucun recalcul, aucune '
              'écriture, blob original préservé');
        }
        return MigrationGrosParisResult(
          signauxAnalyses:  0,
          gagnantsDesordre: 0,
          quasiSupprimes:   0,
          issue:            IssueRecalculGrosParis.echec,
          detailIssue:      'dépôt des résultats illisible : $depotInexploitable',
        );
      }

      // ★ TG72 — instantané AVANT la boucle qui mute `_grosParisGagnants` et
      //   `_quasiGagnants`. Sur refus du magasin, la mémoire est restaurée à
      //   l'état du disque et l'issue rendue est « aucun changement » — ce qui
      //   est exact, puisque rien n'a été persisté.
      final List<GrosPariGagnant> avantGagnants = List.of(_grosParisGagnants);
      final List<QuasiGagnant>    avantQuasi    = List.of(_quasiGagnants);

      for (final signal in _signaux) {
        // Filtre période
        if (signal.dateCourse.isBefore(debut) || signal.dateCourse.isAfter(fin)) {
          continue;
        }
        signauxAnalyses++;

        // Chercher l'arrivée PMU pour cette course
        final arrivee = iaMemory[signal.courseKey];
        if (arrivee == null || arrivee.isEmpty) continue;

        final arriveeStr   = arrivee.map((e) => e.toString()).toList();
        final typeSignal   = labelType(signal.type);

        // ★ v10.79 : ordre IA reconstruit depuis classementCompletIA si disponible
        final numerosIA = _numerosOrdreIA(signal);

        // ★ v10.79 : évaluer TOUS les types dérivés du signal
        // Signal Quinté+ → évalue Tiercé + Quarté+ + Quinté+
        // Signal Quarté+ → évalue Tiercé + Quarté+
        // Signal Tiercé  → évalue Tiercé
        for (final typeDerive in _typesDerivesDepuisSignal(typeSignal)) {
          final nb          = _nbChevauxDepuisLabel(typeDerive);
          final selectionDerive = numerosIA.take(nb).toList();

          if (selectionDerive.length < nb) continue; // pas assez de chevaux IA

          final eval = evaluerPariOrdreDesordre(
            typePari:           typeDerive,
            predictionIA:       selectionDerive,
            arriveePMUComplete: arriveeStr,
          );

          // ── Gagnants : enregistrer dans _grosParisGagnants (type signal uniquement)
          // On n'ajoute à _grosParisGagnants que le type du signal original,
          // pas les types dérivés inférieurs (Tiercé dérivé d'un Quinté+ reste
          // un résultat stats, pas un "vrai gagnant Gros Paris" au sens UI).
          if (eval.estGagnant && typeDerive == typeSignal) {
            final dejaPresent = _grosParisGagnants.any(
              (g) => g.courseKey == signal.courseKey && g.typePari == typeDerive,
            );
            if (!dejaPresent) {
              final evalGP = evaluerGrosPariOrdreDesordre(
                typePari:           typeDerive,
                selectionIA:        selectionDerive,
                arriveePMUComplete: arriveeStr,
              );
              final gagnant = GrosPariGagnant.depuisSignal(
                signal:             signal,
                evaluation:         evalGP,
                arriveePMUComplete: arriveeStr,
              );
              _grosParisGagnants.add(gagnant);
              nbNouveauxGagnants++;
            }

            // Supprimer le quasi éventuel pour ce type sur cette course
            final nbAvant = _quasiGagnants.length;
            _quasiGagnants.removeWhere((q) =>
                q.courseKey == signal.courseKey &&
                q.source == SourceQuasiGagnant.grosParisSurveiller);
            nbQuasiSupprimes += nbAvant - _quasiGagnants.length;
          }

          // ── Stats : écrire TOUS les résultats (gagnant, quasi, perdant)
          // dans PronosticResultatsRepository pour des stats par type correctes.
          // utilisableApprentissage = false — jamais dans le gradient.
          final resultat = PronosticResultatUtilisateur.depuisGrosPariGagnant(
            courseKey:          signal.courseKey,
            dateCourse:         signal.dateCourse,
            typePari:           typeDerive,
            predictionIA:       selectionDerive,
            arriveePMUComplete: arriveeStr,
            gagnant:            eval.estGagnant,
            ordreExact:         eval.ordreExact,
            nbTrouves:          eval.nbTrouves,
            nbRequis:           nb,
          );
          // ★ A38 : l'issue d'écriture est CONSOMMÉE. Avant, `ajouterOuRemplacer()`
          //   rendait `void` : un refus de la coordination (période de
          //   restauration) ou un refus du magasin (RAM remise à l'état du
          //   disque) passait pour une écriture acceptée, et la migration
          //   posait ensuite son drapeau sur un dépôt incomplet.
          final IssueAjoutResultat issueEcriture =
              await PronosticResultatsRepository.instance
                  .ajouterOuRemplacerAvecIssue(resultat);
          if (issueEcriture != IssueAjoutResultat.ajoutee) {
            nbEcrituresRefusees++;
            premiereCauseRefus ??= issueEcriture;
            if (kDebugMode) {
              debugPrint('[QuasiGros] ⚠️ résultat NON écrit '
                  '(${issueEcriture.name}) pour ${signal.courseKey} / '
                  '$typeDerive — le recalcul n\'est PAS réputé persisté');
            }
          } else {
            nbEcrituresResultats++;
          }
        }
      }

      if (nbNouveauxGagnants > 0 || nbQuasiSupprimes > 0) {
        final bool ecrite = await _sauvegarder();
        if (!ecrite) {
          _grosParisGagnants
            ..clear()
            ..addAll(avantGagnants);
          _quasiGagnants
            ..clear()
            ..addAll(avantQuasi);
          if (kDebugMode) {
            debugPrint('[QuasiGros] ⛔ écriture REFUSÉE — recalcul historique NON '
                'persisté ($nbNouveauxGagnants gagnants, $nbQuasiSupprimes quasi), '
                'mémoire restaurée');
          }
          return MigrationGrosParisResult(
            signauxAnalyses:  signauxAnalyses,
            gagnantsDesordre: 0,
            quasiSupprimes:   0,
            // ★ A38 : écriture REFUSÉE par le magasin ⇒ le recalcul n'est
            //   PAS persisté. La migration ne doit pas poser son drapeau.
            issue:            IssueRecalculGrosParis.echec,
            detailIssue:      'écriture refusée par le magasin (RAM restaurée)',
          );
        }
        if (kDebugMode) {
          debugPrint('[QuasiGros] Recalcul historique : '
              '+$nbNouveauxGagnants gagnants, $nbQuasiSupprimes quasi supprimés, '
              '$signauxAnalyses signaux analysés');
        }
      } else {
        if (kDebugMode) {
          debugPrint('[QuasiGros] Recalcul historique : aucun changement '
              '($signauxAnalyses signaux analysés)');
        }
      }
    } catch (e) {
      if (kDebugMode) debugPrint('[QuasiGros] recalculerHistorique erreur (ignorée): $e');
      // ★ A38 : une exception avalée n'est pas un succès. Elle est nommée.
      issue = IssueRecalculGrosParis.echec;
      detailIssue = 'exception pendant le recalcul : $e';
    }

    // ★ A38 : « rien à faire » se constate, il ne se déduit pas d'un zéro.
    //   `issue` vaut `effectue` tant qu'aucune cause d'échec n'a été vue ; si
    //   aucun signal n'a été analysé, il n'y avait effectivement rien à
    //   parcourir — c'est le cas « historique vide / période sans signal ».
    if (issue == IssueRecalculGrosParis.effectue && signauxAnalyses == 0) {
      issue = IssueRecalculGrosParis.rienAMigrer;
      detailIssue = 'aucun signal dans la période analysée';
    } else if (issue == IssueRecalculGrosParis.effectue) {
      // ★ A38 : relecture confirmée des écritures réellement acceptées par le
      //   dépôt. Un nombre est MESURÉ (retours `ajoutee`), jamais déduit.
      detailIssue = '$nbEcrituresResultats écriture(s) de résultat confirmée(s) '
          'par le dépôt';
    }

    // ★ A38 : une écriture de résultat REFUSÉE ⇒ le dépôt est incomplet, la
    //   migration ne peut PAS se déclarer terminée. L'issue est nommée avec sa
    //   cause réelle (coordination ou magasin), jamais un compteur à zéro.
    if (nbEcrituresRefusees > 0) {
      return MigrationGrosParisResult(
        signauxAnalyses:  signauxAnalyses,
        gagnantsDesordre: 0,
        quasiSupprimes:   0,
        issue:            IssueRecalculGrosParis.echec,
        detailIssue:      '$nbEcrituresRefusees écriture(s) de résultat '
            'refusée(s) (${premiereCauseRefus?.name}) — dépôt incomplet',
      );
    }

    return MigrationGrosParisResult(
      signauxAnalyses:  signauxAnalyses,
      gagnantsDesordre: nbNouveauxGagnants,
      quasiSupprimes:   nbQuasiSupprimes,
      issue:            issue,
      detailIssue:      detailIssue,
    );
  }

  // ══════════════════════════════════════════════════════════════════════
  //  ★ v10.76 — SUPPRESSION QUASI après requalification
  // ══════════════════════════════════════════════════════════════════════

  /// Supprime le quasi gagnant pour une course spécifique.
  /// Appelé quand un quasi est promu en vrai gagnant.
  Future<void> supprimerQuasiGagnantPourCourse(String courseKey) async {
    // ★ ARB-34 — autorisation prise AVANT `charger()` et avant le
    //   `removeWhere`, donc avant toute mutation RAM. Le `charger()` est
    //   inclus : il peut lui-même écrire (`_sauvegarder()` sur import), et
    //   une autorisation prise après lui laisserait cette écriture passer
    //   pendant la restauration.
    await CoordinationRestauration.instance.executerEcriture<void>(
      operation: 'QGP.supprimerQuasiGagnantPourCourse',
      lorsqueRefuse: () {
        if (kDebugMode) {
          debugPrint('[QuasiGros] supprimerQuasiGagnantPourCourse REPORTÉ : '
              'restauration en cours — aucune suppression');
        }
      },
      action: () async {
        await charger();
        // ★ TG72 — instantané AVANT mutation.
        final List<QuasiGagnant> avantQuasi = List.of(_quasiGagnants);
        final nbAvant = _quasiGagnants.length;
        _quasiGagnants.removeWhere((q) => q.courseKey == courseKey);
        final nbSupprimes = nbAvant - _quasiGagnants.length;
        if (nbSupprimes > 0) {
          final bool ecrite = await _sauvegarder();
          if (!ecrite) {
            _quasiGagnants
              ..clear()
              ..addAll(avantQuasi);
            if (kDebugMode) {
              debugPrint('[QuasiGros] ⛔ écriture REFUSÉE — suppression des '
                  '$nbSupprimes quasi de $courseKey NON persistée, '
                  'mémoire restaurée');
            }
            return;
          }
          if (kDebugMode) {
            debugPrint('[QuasiGros] supprimerQuasiGagnantPourCourse: '
                '$nbSupprimes quasi supprimés pour $courseKey');
          }
        }
      },
    );
  }

  /// Supprime tous les quasi gagnants pour un ensemble de courses gagnantes.
  /// Retourne le nombre de quasi supprimés.
  Future<int> supprimerQuasiRequalifies(
    Set<String> courseKeysGagnantes,
  ) async {
    // ★ ARB-34 — même enveloppe, même raison : `charger()` est INCLUS.
    return CoordinationRestauration.instance.executerEcriture<int>(
      operation: 'QGP.supprimerQuasiRequalifies',
      lorsqueRefuse: () {
        if (kDebugMode) {
          debugPrint('[QuasiGros] supprimerQuasiRequalifies REPORTÉ : '
              'restauration en cours — aucune suppression');
        }
        // Aucune suppression n'a eu lieu : 0 est EXACT, pas inventé.
        return 0;
      },
      action: () async {
        await charger();
        // ★ TG72 — instantané AVANT mutation.
        final List<QuasiGagnant> avantQuasi = List.of(_quasiGagnants);
        final nbAvant = _quasiGagnants.length;
        _quasiGagnants
            .removeWhere((q) => courseKeysGagnantes.contains(q.courseKey));
        final nbSupprimes = nbAvant - _quasiGagnants.length;
        if (nbSupprimes > 0) {
          final bool ecrite = await _sauvegarder();
          if (!ecrite) {
            _quasiGagnants
              ..clear()
              ..addAll(avantQuasi);
            if (kDebugMode) {
              debugPrint('[QuasiGros] ⛔ écriture REFUSÉE — $nbSupprimes quasi '
                  'NON supprimés en persistance, mémoire restaurée');
            }
            // Aucune suppression persistée : 0 est EXACT, pas inventé.
            return 0;
          }
          if (kDebugMode) {
            debugPrint('[QuasiGros] supprimerQuasiRequalifies: '
                '$nbSupprimes quasi supprimés pour '
                '${courseKeysGagnantes.length} courses gagnantes');
          }
        }
        return nbSupprimes;
      },
    );
  }

  /// Retourne les vrais gagnants filtrés par période.
  List<GrosPariGagnant> grosParisGagnantsPeriode({
    int? annee,
    int? mois,
    DateTimeRange? periode,
  }) {
    return _grosParisGagnants.where((g) {
      if (periode != null) {
        return !g.dateCourse.isBefore(periode.start) &&
               !g.dateCourse.isAfter(periode.end);
      }
      if (annee != null && mois != null) {
        return g.dateCourse.year == annee && g.dateCourse.month == mois;
      }
      return true;
    }).toList()
      ..sort((a, b) => b.dateCourse.compareTo(a.dateCourse));
  }

  /// Retourne les vrais gagnants d'aujourd'hui.
  List<GrosPariGagnant> grosParisGagnantsAujourdhui() {
    final today = DateTime.now();
    return _grosParisGagnants
        .where((g) =>
            g.dateCourse.year  == today.year &&
            g.dateCourse.month == today.month &&
            g.dateCourse.day   == today.day)
        .toList()
      ..sort((a, b) => b.dateCourse.compareTo(a.dateCourse));
  }

  /// Vérifie si une course a déjà un vrai gagnant enregistré.
  bool courseAGagnant(String courseKey) =>
      _grosParisGagnants.any((g) => g.courseKey == courseKey);

  /// ★ v10.81d — La carte devient orange si la courseKey correspond à un signal
  /// "Gros Paris à surveiller" gagnant.
  ///
  /// Critères (Option C — validée) :
  ///   1. même courseKey (trim exact)
  ///   2. source == 'grosParisSurveiller' ou 'Gros Paris à surveiller'
  ///
  /// sameType supprimé délibérément :
  ///   Le typePari du pronostic IA affiché (IaPronostic.typePariConseille) et
  ///   le typePari du signal GP (GrosPariGagnant.typePari) sont deux champs
  ///   indépendants qui ne sont pas garantis identiques (ex : carte "Couplé Gagnant"
  ///   sur une course dont le signal GP était "Tiercé").
  ///   La condition sameCourse && sourceOk est la règle correcte.
  ///
  /// La liste [grosParisGagnants] ne contient que des gagnants (ordre ou désordre).
  /// Si courseKey est vide → false immédiatement.
  bool courseATypeGrosParisGagnant({
    required String courseKey,
    required String typePari,   // conservé en signature pour compatibilité des appelants
  }) {
    if (courseKey.trim().isEmpty) return false;
    final keyClean = courseKey.trim();
    return grosParisGagnants.any((g) {
      final sameCourse = g.courseKey.trim() == keyClean;
      final sourceOk   = g.source == 'grosParisSurveiller' ||
                         g.source == 'Gros Paris à surveiller';
      return sameCourse && sourceOk;
    });
  }

  // ══════════════════════════════════════════════════════════════════════
  //  DÉTECTION — signal avant course (Best Bet)
  // ══════════════════════════════════════════════════════════════════════

  /// Détecte si une [course] correspond à un signal "Gros pari à surveiller"
  /// pour le [type] demandé. Retourne null si seuils non atteints.
  GrosPariSurveiller? detecterGrosPariPourCourse({
    required ZtCourse  course,
    required ZtReunion reunion,
    required TypeGrosPari type,
  }) {
    final nb       = nbChevauxPourType(type);
    final partants = [...course.partants]
      ..sort((a, b) => b.scoreIA.compareTo(a.scoreIA));

    if (partants.length <= nb) return null;

    final selection        = partants.take(nb).toList();
    final suivant          = partants[nb];
    final scoreMinSelection = selection.map((p) => p.scoreIA).reduce(min);
    final ecart            = scoreMinSelection - suivant.scoreIA;

    // Seuils prudents
    const seuilScoreMin = 65.0;
    const seuilEcart    = 10.0;

    if (scoreMinSelection < seuilScoreMin) return null;
    if (ecart < seuilEcart) return null;

    // ★ BLOC 3 / LOT 2 — A47 : LE JOUR DU SIGNAL VIENT DU PROGRAMME, JAMAIS
    //   D'UNE SENTINELLE. Avant correctif, `dateCourse` recevait
    //   `course.heureSurDateProgramme`, qui vaut `DateTime(2000,1,1,h,m)` quand
    //   `dateStr` est absent : le signal était alors daté de l'an 2000 (donc
    //   « terminé », filtré hors période, et écrit avec une date fausse).
    //   Une course dont le jour n'est pas publié ne peut pas être datée : on
    //   ne fabrique AUCUN signal plutôt que d'en produire un daté faux.
    final jourFiable = course.jourDuProgramme;
    if (jourFiable == null) {
      if (kDebugMode) {
        debugPrint('[QuasiGros][A47] signal REFUSÉ — jour du programme inconnu '
            '(dateStr="${course.dateStr}") : aucune date inventée');
      }
      return null;
    }
    // Jour certain + heure seulement si elle est lisible (sinon minuit).
    final dateCourseFiable = course.dateCourseFiable!;

    final scoreMoyen = selection.map((p) => p.scoreIA).reduce((a, b) => a + b) /
        selection.length;
    final fiabilite  = ((scoreMoyen * 0.7) + (ecart * 2.0)).clamp(0.0, 100.0);
    final niveau     = niveauDepuisFiabilite(fiabilite);

    final courseKey = buildCourseKey(
      reunionCode: reunion.code,
      numCourse:   course.numCourse,
      dateStr:     course.dateStr,
    );

    // ★ v10.74 : snapshot classement IA complet au moment du signal
    // Tous les partants triés par score décroissant, rang 1 = meilleur
    final classementComplet = <ChevalScoreIA>[];
    for (int i = 0; i < partants.length; i++) {
      final p = partants[i];
      classementComplet.add(ChevalScoreIA(
        numero: p.numero,
        nom:    p.nom,
        score:  p.scoreIA,
        rangIA: i + 1,
      ));
    }

    return GrosPariSurveiller(
      id:                   '${courseKey}_${type.name}',
      courseKey:            courseKey,
      dateCourse:           dateCourseFiable,
      nomCourse:            course.nom,
      hippodrome:           reunion.lieu,
      heure:                course.heure,
      discipline:           reunion.discipline,
      type:                 type,
      numeros:              selection.map((p) => p.numero).toList(),
      scoresParNumero:      {for (final p in selection) p.numero: p.scoreIA},
      scoreMoyenSelection:  scoreMoyen,
      ecartAvecSuivant:     ecart,
      fiabilite:            fiabilite,
      niveau:               niveau,
      createdAt:            DateTime.now(),
      classementCompletIA:  classementComplet, // ★ v10.74
      // ★ A47 — l'INSTANT de départ, établi seulement s'il est publié.
      //   `dateCourse` reste une DATE de rattachement (elle vaut minuit quand
      //   l'heure est illisible) : elle ne doit pas servir à décider si la
      //   course est terminée. `null` = indéterminé, jamais « terminée ».
      instantDepart:        course.instantDepartEtabli,
    );
  }

  /// Calcule tous les signaux du jour pour toutes les réunions données.
  /// Déduplication : une même course garde au plus 1 signal
  /// (priorité Quinté+ > Quarté+ > Tiercé).
  List<GrosPariSurveiller> calculerSignauxDuJour(List<ZtReunion> reunions) {
    final Map<String, GrosPariSurveiller> meilleurParCourse = {};

    for (final reunion in reunions) {
      for (final course in reunion.courses) {
        // Priorité décroissante : Quinté+ > Quarté+ > Tiercé
        for (final type in [TypeGrosPari.quinte, TypeGrosPari.quarte, TypeGrosPari.tierce]) {
          if (type == TypeGrosPari.quinte && !course.isQuinte) continue;
          if (type == TypeGrosPari.quarte && !course.isQuarte) continue;

          final signal = detecterGrosPariPourCourse(
            course:  course,
            reunion: reunion,
            type:    type,
          );
          if (signal != null) {
            final existing = meilleurParCourse[signal.courseKey];
            if (existing == null ||
                nbChevauxPourType(signal.type) > nbChevauxPourType(existing.type)) {
              meilleurParCourse[signal.courseKey] = signal;
            }
            break; // 1 seul signal par course (meilleur niveau trouvé en premier)
          }
        }
      }
    }

    final resultats = meilleurParCourse.values.toList()
      ..sort((a, b) => b.fiabilite.compareTo(a.fiabilite));

    if (kDebugMode) debugPrint('[QuasiGros] Signaux calculés : ${resultats.length}');
    return resultats;
  }

  // ══════════════════════════════════════════════════════════════════════
  //  DÉTECTION — quasi gagnant après résultat
  // ══════════════════════════════════════════════════════════════════════

  /// Détecte un quasi-gagnant (comparaison sans ordre).  ★ v10.75
  /// Retourne null si :
  ///  • pari déjà gagné en totalité (ordre ou désordre) → vrai gagnant, pas quasi
  ///  • seuil non atteint
  ///  • arrivée tronquée (< nb chevaux)
  /// L'arrivée COMPLÈTE est stockée dans QuasiGagnant.arriveeReelle.
  QuasiGagnant? detecterQuasiGagnant({
    required String             courseKey,
    required DateTime           dateCourse,
    required String             nomCourse,
    required String             hippodrome,
    required String             heure,
    required String             discipline,
    required TypeGrosPari       type,
    required SourceQuasiGagnant source,
    required List<String>       numerosIA,
    required List<String>       arriveeReelle, // arrivée COMPLÈTE ici
    required double             fiabilite,
  }) {
    final nb = nbChevauxPourType(type);
    // ★ v10.75 : requis n'est plus utilisé directement (évaluateur gère la logique)

    if (numerosIA.length     < nb) return null;
    if (arriveeReelle.length < nb) return null;

    // ★ v10.75 : utiliser l'évaluateur ordre/désordre
    final typePariStr = labelType(type);
    final eval = evaluerGrosPari(
      typePari:           typePariStr,
      selectionIA:        numerosIA,
      arriveePMUComplete: arriveeReelle, // arrivée COMPLÈTE transmise
    );

    // Vrai gagnant (ordre ou désordre) → NE PAS créer de quasi
    if (eval.estGagnant) return null;

    // Pas quasi → perdant
    if (!eval.estQuasi) return null;

    // Reconstituer les listes trouvés/manquants depuis l'évaluation
    final ia      = numerosIA.take(nb).map((e) => e.toString()).toSet();
    final pmuTopN = arriveeReelle.take(nb).map((e) => e.toString()).toSet();
    final trouves   = ia.intersection(pmuTopN).toList();
    final manquants = ia.difference(pmuTopN).toList();

    return QuasiGagnant(
      id:               '${courseKey}_${source.name}_${type.name}',
      courseKey:        courseKey,
      dateCourse:       dateCourse,
      nomCourse:        nomCourse,
      hippodrome:       hippodrome,
      heure:            heure,
      discipline:       discipline,
      type:             type,
      source:           source,
      numerosIA:        ia.toList(),
      arriveeReelle:    arriveeReelle, // ★ v10.75 : arrivée COMPLÈTE stockée
      numerosTrouves:   trouves,
      numerosManquants: manquants,
      nbTrouves:        trouves.length,
      nbRequis:         nb,
      fiabilite:        fiabilite,
      createdAt:        DateTime.now(),
    );
  }

  // ══════════════════════════════════════════════════════════════════════
  //  ★ v10.75 — DÉTECTION Vrai Gagnant depuis signal Gros Pari
  // ══════════════════════════════════════════════════════════════════════

  /// ★ v10.75 : Évalue un signal BestBet contre l'arrivée PMU.
  /// Retourne l'EvaluationGrosPari pour décision gagnant/quasi/perdant.
  /// Ne touche pas le gradient descent ni les poids IA.
  EvaluationGrosPari evaluerSignalContrePMU({
    required GrosPariSurveiller signal,
    required List<String>       arriveePMUComplete,
  }) {
    final typePariStr = labelType(signal.type);
    return evaluerGrosPari(
      typePari:           typePariStr,
      selectionIA:        signal.numeros,
      arriveePMUComplete: arriveePMUComplete,
    );
  }

  // ══════════════════════════════════════════════════════════════════════
  //  CALCUL QUASI GAGNANTS — source Programme IA
  // ══════════════════════════════════════════════════════════════════════

  /// Calcule les quasi gagnants depuis les pronostics IA pour un mois donné.
  /// Déduplication par courseKey (meilleur niveau gardé).
  /// ★ v10.73 : surcharge avec filtre DateTimeRange optionnel
  List<QuasiGagnant> calculerQuasiGagnantsDepuisPronostics({
    required List<IaPronostic> pronostics,
    int? annee,
    int? mois,
    DateTimeRange? periode, // ★ v10.73 : filtre période calendrier
  }) {
    final Map<String, QuasiGagnant> meilleurParCourse = {};

    for (final p in pronostics) {
      final date = p.datePronostic;
      // Filtre : période explicite prioritaire, sinon année/mois, sinon tout
      if (periode != null) {
        if (date.isBefore(periode.start) || date.isAfter(periode.end)) continue;
      } else if (annee != null && mois != null) {
        if (date.year != annee || date.month != mois) continue;
      }
      final arrivee = p.arriveeReelle;
      if (arrivee == null || arrivee.isEmpty)  continue;

      final arriveeStr = arrivee.map((e) => e.toString()).toList();
      final typePari   = p.typePariConseille ?? '';

      TypeGrosPari? type;
      if (typePari.contains('Quinté')) {
        type = TypeGrosPari.quinte;
      } else if (typePari.contains('Quarté')) {
        type = TypeGrosPari.quarte;
      }
      else if (typePari.contains('Tiercé')) {
        type = TypeGrosPari.tierce;
      }
      if (type == null) continue;

      // Numéros IA : top N selon scoresIA
      final nbVoulus = nbChevauxPourType(type);
      final numerosIA = (p.scoresIA.entries.toList()
            ..sort((a, b) => b.value.compareTo(a.value)))
          .take(nbVoulus)
          .map((e) => e.key)
          .toList();

      final qg = detecterQuasiGagnant(
        courseKey:     p.courseKey,
        dateCourse:    date,
        nomCourse:     p.nomCourse,
        hippodrome:    p.hippodrome,
        heure:         '',
        discipline:    p.discipline,
        type:          type,
        source:        SourceQuasiGagnant.programme,
        numerosIA:     numerosIA,
        arriveeReelle: arriveeStr,
        fiabilite:     p.confiancePredite ?? 0.0,
      );

      if (qg != null) {
        final existing = meilleurParCourse[p.courseKey];
        if (existing == null ||
            nbChevauxPourType(qg.type) > nbChevauxPourType(existing.type)) {
          meilleurParCourse[p.courseKey] = qg;
        }
      }
    }

    return meilleurParCourse.values.toList()
      ..sort((a, b) => b.dateCourse.compareTo(a.dateCourse));
  }

  // ══════════════════════════════════════════════════════════════════════
  //  CALCUL QUASI GAGNANTS — source Best Bet
  // ══════════════════════════════════════════════════════════════════════

  /// Calcule les quasi gagnants depuis les signaux Best Bet archivés,
  /// en les croisant avec les arrivées réelles fournies.
  /// ★ v10.73 : filtre DateTimeRange optionnel
  List<QuasiGagnant> calculerQuasiGagnantsBestBet({
    required Map<String, List<int>> arriveesParcourseKey,
    int? annee,
    int? mois,
    DateTimeRange? periode, // ★ v10.73 : filtre période calendrier
  }) {
    final Map<String, QuasiGagnant> meilleurParCourse = {};

    if (kDebugMode) {
      debugPrint('[QUASI_GAGNANTS_FILTER] BestBet — ${_signaux.length} signaux en mémoire, '
          'periode=${periode?.start.toIso8601String() ?? "null"} → '
          '${periode?.end.toIso8601String() ?? "null"}');
    }

    for (final signal in _signaux) {
      // Filtre : période explicite prioritaire, sinon année/mois, sinon tout
      if (periode != null) {
        if (signal.dateCourse.isBefore(periode.start) ||
            signal.dateCourse.isAfter(periode.end)) {
          continue;
        }
      } else if (annee != null && mois != null) {
        if (signal.dateCourse.year  != annee) continue;
        if (signal.dateCourse.month != mois)  continue;
      }

      final arrivee = arriveesParcourseKey[signal.courseKey];
      if (arrivee == null || arrivee.isEmpty) continue;

      final arriveeStr = arrivee.map((e) => e.toString()).toList();
      final qg = detecterQuasiGagnant(
        courseKey:     signal.courseKey,
        dateCourse:    signal.dateCourse,
        nomCourse:     signal.nomCourse,
        hippodrome:    signal.hippodrome,
        heure:         signal.heure,
        discipline:    signal.discipline,
        type:          signal.type,
        source:        SourceQuasiGagnant.grosParisSurveiller,
        numerosIA:     signal.numeros,
        arriveeReelle: arriveeStr,
        fiabilite:     signal.fiabilite,
      );

      if (qg != null) {
        final existing = meilleurParCourse[signal.courseKey];
        if (existing == null ||
            nbChevauxPourType(qg.type) > nbChevauxPourType(existing.type)) {
          meilleurParCourse[signal.courseKey] = qg;
        }
      }
    }

    return meilleurParCourse.values.toList()
      ..sort((a, b) => b.dateCourse.compareTo(a.dateCourse));
  }

  // ══════════════════════════════════════════════════════════════════════
  //  GESTION DES SIGNAUX
  // ══════════════════════════════════════════════════════════════════════

  /// Ajoute plusieurs signaux en batch (idempotent sur l'id).
  /// ★ v10.73 : MERGE — ne supprime jamais les anciens signaux du jour.
  /// Purge automatique des signaux > 90 jours.
  Future<void> ajouterSignauxBatch(List<GrosPariSurveiller> signaux) async {
    // ★ ARB-34 — autorisation AVANT `charger()` : le fuseau `_signaux` est
    //   réaffecté juste après, et ce serait une mutation RAM non couverte.
    return CoordinationRestauration.instance.executerEcriture<void>(
      operation: 'QGP.ajouterSignauxBatch',
      lorsqueRefuse: () {
        if (kDebugMode) {
          debugPrint('[QUASI_GROS_PARIS_SAVE] REPORTÉ : restauration en cours '
              '— aucun ajout, aucune purge, aucune écriture');
        }
        // ⚠️ Aucun signal n'a été ajouté ni purgé. Les 90 jours de rétention
        //    ne s'appliquent pas non plus : rien n'a été retiré.
      },
      action: () async {
        await charger();
        // ★ TG72 — instantané AVANT mutation : sur refus du magasin, la mémoire
        //   est remise à l'état du disque (RAM = disque).
        final List<GrosPariSurveiller> avant = List.of(_signaux);
        // Merge : anciens + nouveaux, les nouveaux écrasent par id
        final map = <String, GrosPariSurveiller>{
          for (final s in _signaux) s.id: s,
        };
        for (final s in signaux) {
          map[s.id] = s; // écrase si même id, sinon ajoute
        }
        _signaux
          ..clear()
          ..addAll(map.values);
        // Purge > 90 jours
        final limite = DateTime.now().subtract(const Duration(days: 90));
        _signaux.removeWhere((s) => s.dateCourse.isBefore(limite));
        final bool ecrite = await _sauvegarder();
        if (!ecrite) {
          _signaux
            ..clear()
            ..addAll(avant);
          if (kDebugMode) {
            debugPrint('[QUASI_GROS_PARIS_SAVE] ⛔ écriture REFUSÉE — '
                '${signaux.length} signal(aux) NON persisté(s), '
                'mémoire restaurée à l\'état disque');
          }
          return;
        }
        if (kDebugMode) {
          debugPrint('[QUASI_GROS_PARIS_SAVE] ${_signaux.length} signaux sauvegardés '
              '(batch: ${signaux.length})');
        }
      },
    );
  }

  /// ★ v10.73 : Sauvegarde immédiate des signaux du jour (appelé depuis BestBetScreen).
  /// Utilise le même merge que ajouterSignauxBatch pour ne pas écraser l'historique.
  Future<void> sauvegarderSignauxGrosParisDuJour(
    List<GrosPariSurveiller> signaux,
  ) async {
    if (signaux.isEmpty) return;
    await ajouterSignauxBatch(signaux); // délègue le merge + persistance
    if (kDebugMode) {
      debugPrint('[QUASI_GROS_PARIS_SAVE] Sauvegarde immédiate : '
          '${signaux.length} signaux du jour');
    }
  }

  /// ★ v10.73 : Charge les signaux depuis SharedPreferences (accès direct).
  /// Utile pour lecture sans passer par l'état mémoire (_signaux).
  Future<List<GrosPariSurveiller>> chargerSignauxGrosParis() async {
    await charger();
    if (kDebugMode) {
      debugPrint('[QUASI_GROS_PARIS_LOAD] ${_signaux.length} signaux en mémoire');
    }
    return List.unmodifiable(_signaux);
  }

  /// Retourne les signaux d'aujourd'hui, triés par fiabilité décroissante.
  /// ★ v10.73 : masque le niveau "eviter" (trop spéculatif pour l'affichage)
  List<GrosPariSurveiller> signauxAujourdhui() {
    final today = DateTime.now();
    return _signaux
        .where((s) =>
            s.dateCourse.year  == today.year &&
            s.dateCourse.month == today.month &&
            s.dateCourse.day   == today.day &&
            s.niveau != NiveauFiabiliteGrosPari.eviter) // ★ v10.73 : masquer "éviter"
        .toList()
      ..sort((a, b) => b.fiabilite.compareTo(a.fiabilite));
  }

  // ══════════════════════════════════════════════════════════════════════
  //  ★ v10.75 — Déduplication gagnants par course (priorité type pari)
  // ══════════════════════════════════════════════════════════════════════

  /// Déduplique une liste mixte de résultats par courseKey.
  /// Garde le pari de plus haut niveau (Quinté+ > Quarté+ > Tiercé > Couplé > Simple).
  /// Usage : éviter le doublon Simple gagnant + Tiercé gagnant sur la même course.
  static List<T> dedoublonnerGagnantsParCourse<T>({
    required List<T>       items,
    required String        Function(T) courseKeyOf,
    required String        Function(T) typePariOf,
  }) {
    final map = <String, T>{};
    for (final item in items) {
      final key = courseKeyOf(item);
      final old = map[key];
      if (old == null || prioritePari(typePariOf(item)) > prioritePari(typePariOf(old))) {
        map[key] = item;
      }
    }
    return map.values.toList();
  }

  /// ★ v10.73 : helpers de déduplication avec priorité Type + Source
  static int _prioriteType(TypeGrosPari type) {
    switch (type) {
      case TypeGrosPari.quinte: return 3;
      case TypeGrosPari.quarte: return 2;
      case TypeGrosPari.tierce: return 1;
    }
  }

  static int _prioriteSource(SourceQuasiGagnant source) {
    switch (source) {
      case SourceQuasiGagnant.grosParisSurveiller: return 2;
      case SourceQuasiGagnant.programme:           return 1;
    }
  }

  /// ★ v10.73 : Fusionne et déduplique par courseKey.
  /// Priorité : TypeGrosPari décroissant, puis SourceQuasiGagnant décroissante.
  static List<QuasiGagnant> dedoublonnerQuasiGagnants(
    List<QuasiGagnant> items,
  ) {
    final map = <String, QuasiGagnant>{};
    for (final qg in items) {
      final old = map[qg.courseKey];
      if (old == null) {
        map[qg.courseKey] = qg;
        continue;
      }
      final betterType =
          _prioriteType(qg.type) > _prioriteType(old.type);
      final sameTypeBetterSource =
          _prioriteType(qg.type) == _prioriteType(old.type) &&
          _prioriteSource(qg.source) > _prioriteSource(old.source);
      if (betterType || sameTypeBetterSource) {
        map[qg.courseKey] = qg;
      }
    }
    return map.values.toList();
  }

  // ══════════════════════════════════════════════════════════════════════
  //  ★ v10.78 — STATS GROS PARIS PAR JOUR (compteur 🔥 X/Y)
  // ══════════════════════════════════════════════════════════════════════

  /// Calcule les statistiques Gros Paris pour un jour donné.
  ///
  /// - Y ([StatsGrosParisJour.proposes]) = signaux enregistrés dans [_signaux]
  ///   pour ce [jour] (source de vérité : jamais recalculé après coup).
  /// - X ([StatsGrosParisJour.gagnes])   = signaux de ce [jour] qui figurent
  ///   dans [_grosParisGagnants].
  ///
  /// Préalable : [charger()] doit avoir été appelé (idempotent).
  /// Appelé côté widget (IaCalendrierTab) — pas de side-effect.
  StatsGrosParisJour calculerStatsGrosParisJour(DateTime jour) {
    // Y : tous les signaux dont la course se déroule ce jour-là
    final signauxDuJour = _signaux.where((s) =>
        s.dateCourse.year  == jour.year &&
        s.dateCourse.month == jour.month &&
        s.dateCourse.day   == jour.day,
    ).toList();

    if (signauxDuJour.isEmpty) return StatsGrosParisJour.vide;

    // X : combien de ces signaux ont un vrai gagnant enregistré
    final courseKeysSignaux = signauxDuJour.map((s) => s.courseKey).toSet();
    final nbGagnes = _grosParisGagnants.where((g) =>
        courseKeysSignaux.contains(g.courseKey),
    ).length;

    return StatsGrosParisJour(
      gagnes:   nbGagnes,
      proposes: signauxDuJour.length,
    );
  }

  /// Retourne une map [jour → StatsGrosParisJour] pour tout un mois.
  /// Seuls les jours avec au moins 1 signal sont inclus.
  Map<int, StatsGrosParisJour> calculerStatsGrosParisParJourDuMois({
    required int annee,
    required int mois,
  }) {
    final result = <int, StatsGrosParisJour>{};
    // Regrouper les signaux du mois par jour
    final parJour = <int, List<GrosPariSurveiller>>{};
    for (final s in _signaux) {
      if (s.dateCourse.year == annee && s.dateCourse.month == mois) {
        parJour.putIfAbsent(s.dateCourse.day, () => []).add(s);
      }
    }
    for (final entry in parJour.entries) {
      final jourDt = DateTime(annee, mois, entry.key);
      result[entry.key] = calculerStatsGrosParisJour(jourDt);
    }
    return result;
  }

  // ══════════════════════════════════════════════════════════════════════
  //  BACKUP
  // ══════════════════════════════════════════════════════════════════════

  Map<String, dynamic> exporterPourBackup() => {
    'signaux':           _signaux.map((s) => s.toJson()).toList(),
    'quasiGagnants':     _quasiGagnants.map((q) => q.toJson()).toList(),
    // ★ v10.75b : inclure les vrais gagnants dans le backup
    'grosParisGagnants': _grosParisGagnants.map((g) => g.toJson()).toList(),
  };

  /// ★ ARB-40 §5 (T13, enseignement) — L'ISSUE EST RENDUE, PLUS PERDUE.
  ///
  ///   ⚠️ CE QUI A CHANGÉ, ET CE QUI N'A **PAS** CHANGÉ :
  ///      · CHANGÉ : la méthode rend un [ResultatOperationInterne]. Avant, elle
  ///        rendait `Future<void>` ET avalait ses erreurs, si bien qu'un refus
  ///        de la porte était INDISCERNABLE d'un succès. `_restaurerDepuisJson`
  ///        annonçait donc `succes: true` sans jamais pouvoir constater qu'une
  ///        importation avait été refusée.
  ///      · INCHANGÉ : la porte, ses conditions, le jeton requis, le
  ///        comportement de refus. Aucune autorisation n'est élargie.
  ///
  ///   ⚠️ LA MUTATION RESTE DANS `_executerImportBackup`, QUI CONSERVE SON
  ///      `try/catch` HISTORIQUE. Ce n'est donc PAS cette méthode qui décide de
  ///      l'issue d'une erreur interne : elle rapporte ce que la porte a fait.
  ///      Le `catch` interne reste volontairement en place — le retirer
  ///      changerait le comportement de production au-delà de ce qui est exigé.
  Future<ResultatOperationInterne> importerDepuisBackup(
    Map<String, dynamic> data, {
    JetonSuspension? jetonRestauration,
  }) {
    // ★ ARB-34 §3 — OPÉRATION INTERNE DE RESTAURATION, DISTINGUÉE DES
    //   PRODUCTEURS ORDINAIRES.
    //
    //   Cette méthode écrit dans les mêmes listes qu'un producteur, mais elle
    //   appartient à l'opération de restauration. La bloquer pendant la
    //   resynchronisation empêcherait la restauration d'aboutir.
    //
    //   ⚠️ L'EXEMPTION N'EST PAS GÉNÉRALE : elle exige un JETON DE SUSPENSION
    //      VALIDE. Un producteur ordinaire n'en possède pas — il ne peut donc
    //      pas emprunter cette porte. Sans jeton ET avec une période critique
    //      ouverte, l'appel est REFUSÉ comme n'importe quel producteur.
    //
    //   ⚠️ `jetonRestauration` est FACULTATIF : absent, le comportement reste
    //   celui d'un producteur ordinaire (autorisé hors période critique,
    //   refusé pendant).
    return CoordinationRestauration.instance
        .executerOperationInterneObservable(
      operation: 'QGP.importerDepuisBackup',
      jeton: jetonRestauration,
      action: () => _executerImportBackup(data),
      // ★ ARB-40 §5 — LE CONTRÔLE PORTE SUR LE CONTENU ET LA PERSISTANCE.
      //
      //   ⚠️ CE QUI ÉTAIT INSUFFISANT, ET POURQUOI (mesuré sur `962b0ec`) :
      //      le contrôle précédent comparait les `id` DANS L'ORDRE. Or un
      //      `id` est un identifiant, pas un contenu : deux listes peuvent
      //      porter exactement les mêmes `id` dans le même ordre et des
      //      valeurs entièrement différentes (`numeros`, `scoresParNumero`,
      //      `arriveePMUComplete`, `numerosTrouves`, `nbTrouves`, `fiabilite`,
      //      `dateCourse`, …). La comparaison d'`id` aurait alors rendu `null`,
      //      c'est-à-dire « conforme » — un contrôle qui valide une altération
      //      de contenu.
      //
      //   ✅ AUCUN MÉCANISME NOUVEAU N'EST CRÉÉ : les trois modèles portent
      //      DÉJÀ leur sérialisation canonique (`toJson`), et le service s'en
      //      sert pour exporter ET pour sauvegarder. On confronte donc les
      //      maps sérialisées : c'est la même représentation que celle écrite
      //      sur le disque, donc la comparaison porte sur exactement les
      //      valeurs persistées. Aucune liste de champs n'est recopiée ici :
      //      si un champ est ajouté au modèle, il entre dans la comparaison
      //      sans qu'on touche à ce contrôle.
      //
      //   ⚠️ CE CONTRÔLE EST CE QUI REND `appliquee` CRÉDIBLE : sans lui, une
      //      exception absorbée par le `catch` historique du corps produirait
      //      « aucune levée » donc, à tort, une application réussie.
      controle: () => _verifierApplicationImport(data),
    );
  }

  /// Sérialise une liste de modèles en maps JSON, dans l'ordre.
  ///
  /// ⚠️ Utilise `toJson()` — la MÊME fonction que `_sauvegarder()` et
  ///    `exporterPourBackup()`. Il n'y a donc pas deux définitions de « la
  ///    valeur d'un objet » qui pourraient diverger.
  static List<Map<String, dynamic>> _serialiser<T>(
    List<T> objets,
    Map<String, dynamic> Function(T) versJson,
  ) =>
      objets.map(versJson).toList();

  /// Confronte deux listes de maps sérialisées, POSITION PAR POSITION.
  ///
  /// Rend `null` si identiques, sinon une description nommant le premier écart
  /// ET le champ divergent.
  ///
  /// ⚠️ POURQUOI L'ORDRE COMPTE ICI : l'import reconstruit les listes par
  ///    `add` successifs, dans l'ordre de la charge. L'ordre fait donc partie
  ///    de ce que l'opération promet. Un contenu identique mais réordonné
  ///    reste conforme si l'ordre annoncé est respecté — l'ordre est confronté,
  ///    pas imposé.
  ///
  /// ⚠️ PAS DE `package:collection` / `DeepCollectionEquality` : mesuré,
  ///    `collection` n'est ni déclaré dans `pubspec.yaml` ni importé dans
  ///    `lib/`. Ajouter une dépendance pour comparer deux maps serait un
  ///    changement d'environnement plus large que le besoin. On compare donc
  ///    par `json.encode`, qui donne une forme canonique stable pour des maps
  ///    de clés String construites par `toJson()` (mêmes clés, même ordre
  ///    d'insertion, valeurs scalaires/listes/maps).
  static String? _ecartEntreSeries(
    String etiquette,
    List<Map<String, dynamic>> attendus,
    List<Map<String, dynamic>> reels,
  ) {
    if (attendus.length != reels.length) {
      return '$etiquette : ${attendus.length} attendu(s), '
          '${reels.length} présent(s)';
    }
    for (var i = 0; i < attendus.length; i++) {
      final a = attendus[i];
      final r = reels[i];
      final ja = json.encode(a);
      final jr = json.encode(r);
      if (ja == jr) continue;
      // Les deux séries diffèrent : on NOMME le champ, pour que l'écart soit
      // diagnosticable sans relire ici la définition du modèle.
      final clesA = a.keys.toList();
      final clesR = r.keys.toList();
      final clesDivergentes = <String>[];
      for (final k in {...clesA, ...clesR}) {
        if (!a.containsKey(k) || !r.containsKey(k)) {
          clesDivergentes.add('$k (clé absente d\'un côté)');
          continue;
        }
        if (json.encode(a[k]) != json.encode(r[k])) {
          clesDivergentes.add('$k (attendu=${a[k]} ≠ réel=${r[k]})');
        }
      }
      final detail = clesDivergentes.isEmpty
          ? 'ordre des clés sérialisées différent'
          : clesDivergentes.join(', ');
      return '$etiquette : entrée $i divergentE sur $detail';
    }
    return null;
  }

  /// ★ ARB-42 §2 — CONFRONTATION DES VALEURS PERSISTÉES, POUR LE CONTRÔLE DE
  /// COHÉRENCE DU COORDINATEUR.
  ///
  /// DÉFAUT MESURÉ AVANT CETTE MÉTHODE : `_verifierQgp` du coordinateur ne
  /// comparait que des IDENTITÉS (`'${e['courseKey']}|${e['typePari']}'`) —
  /// c'est-à-dire, comme pour les badges avant ARB-42, le fait qu'une ligne
  /// EXISTE, et non ce qu'elle CONTIENT. Deux séries portant les mêmes
  /// `courseKey|typePari` avec des scores, des mises ou des cotes différents
  /// étaient déclarées cohérentes.
  ///
  /// ⚠️ MÉCANISME RÉUTILISÉ, PAS RÉÉCRIT : la confrontation passe par
  ///    `_ecartEntreSeries` (l.1467), déjà utilisée par
  ///    `_verifierApplicationImport` pour prouver qu'un import a bien été
  ///    appliqué. Ce comparateur sérialise avec `toJson()` — la MÊME fonction
  ///    que `_sauvegarder()` — et NOMME le champ divergent. Aucune seconde
  ///    définition de « la valeur d'un objet » n'est introduite ici.
  ///
  /// ⚠️ LECTURE SEULE STRICTE (protections ARB-35) : aucune écriture, aucune
  ///    mutation de `_signaux` / `_quasiGagnants` / `_grosParisGagnants`,
  ///    aucun `_sauvegarder()`, aucun `notifyListeners()`.
  ///
  /// [cle] accepte `storageKey` (qui porte `signaux` ET `quasiGagnants`) ou
  /// `storageKeyGagnants` (qui porte `grosParisGagnants`). Rend la liste des
  /// problèmes, vide si tout concorde.
  ///
  /// ⚠️ MÉTHODE D'INSTANCE, pas `static` : elle lit les trois séries RAM
  ///    (`_signaux`, `_quasiGagnants`, `_grosParisGagnants`). Les rendre en
  ///    paramètres aurait obligé l'appelant à les extraire lui-même — donc à
  ///    choisir COMMENT les lire, ce qui est précisément la duplication que
  ///    cette méthode évite.
  List<String> comparerSeriesPersistees({
    required String cle,
    required String? brut,
  }) {
    final problemes = <String>[];
    // ⚠️ Une clé ABSENTE n'est pas un problème ICI : c'est l'appelant qui
    //    décide (le coordinateur signale déjà « RAM non vide / clé absente »).
    //    Confondre les deux créerait un doublon de diagnostic.
    if (brut == null) return problemes;

    final Map<String, dynamic> conteneur;
    try {
      final decode = json.decode(brut);
      conteneur = decode is Map
          ? Map<String, dynamic>.from(decode)
          : <String, dynamic>{};
    } catch (_) {
      // Illisible : déjà signalé par l'appelant qui teste le décodage.
      return problemes;
    }

    // Chaque série est relue AU NIVEAU MODÈLE avec `fromJson` — la même
    // tolérance qu'`_executerImportBackup` : une entrée illisible est ignorée
    // par conception, donc elle est COMPTÉE et signalée comme perdue, jamais
    // confondue avec une absence légitime.
    void confronter<T>(
      String serie,
      T Function(Map<String, dynamic>) lire,
      Map<String, dynamic> Function(T) versJson,
      List<T> ram,
    ) {
      final illisibles = <String>[];
      final disque = <Map<String, dynamic>>[];
      for (final item in (conteneur[serie] as List? ?? const [])) {
        try {
          final objet = lire(Map<String, dynamic>.from(item as Map));
          disque.add(versJson(objet));
        } catch (e) {
          illisibles.add('$serie[$illisibles.length]: $e');
        }
      }
      if (illisibles.isNotEmpty) {
        problemes.add('qgp/$serie : ${illisibles.length} entrée(s) '
            'restaurée(s) ILLISIBLE(S) — perdues au chargement sans erreur '
            'remontée (${illisibles.first})');
      }
      final ecart = _ecartEntreSeries(
        'qgp/$serie',
        _serialiser(ram, versJson),
        disque,
      );
      if (ecart != null) problemes.add(ecart);
    }

    if (cle == storageKey) {
      confronter<GrosPariSurveiller>(
        'signaux',
        GrosPariSurveiller.fromJson,
        (e) => e.toJson(),
        _signaux,
      );
      confronter<QuasiGagnant>(
        'quasiGagnants',
        QuasiGagnant.fromJson,
        (e) => e.toJson(),
        _quasiGagnants,
      );
    } else if (cle == storageKeyGagnants) {
      confronter<GrosPariGagnant>(
        'grosParisGagnants',
        GrosPariGagnant.fromJson,
        (e) => e.toJson(),
        _grosParisGagnants,
      );
    }
    return problemes;
  }

  /// Relit une clé de stockage APRÈS `reload()` et la confronte à [attendu].
  ///
  /// ⚠️ `reload()` EST INDISPENSABLE — ce n'est pas une précaution. Mesuré
  ///    dans `shared_preferences-2.5.3/lib/src/shared_preferences_legacy.dart`
  ///    l.178-187 : `_setValue` écrit d'abord `_preferenceCache[key]`, PUIS
  ///    appelle `_store.setValue(...)`. Un `getString` sans `reload()`
  ///    rendrait donc la valeur même si l'écriture réelle avait échoué : le
  ///    contrôle ne mesurerait que le cache, pas la persistance. `reload()`
  ///    (l.227-232) vide ce cache et le reconstruit DEPUIS le store.
  Future<String?> _verifierPersistanceCle(
    String cle,
    List<Map<String, dynamic>> attendu,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final brut = prefs.getString(cle);
      if (brut == null || brut.isEmpty) {
        return 'persistance : la clé « $cle » est ABSENTE du stockage après '
            'relecture — la sauvegarde n\'a pas abouti';
      }
      final List<Map<String, dynamic>> relu;
      try {
        final decode = json.decode(brut);
        final liste = decode is Map ? decode[cle == storageKey
                ? 'signaux'
                : 'grosParisGagnants'] : decode;
        relu = ((liste as List?) ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      } catch (e) {
        return 'persistance : la clé « $cle » relue n\'est pas exploitable '
            '($e)';
      }
      // ⚠️ La forme persistée de `storageKey` est un OBJET à deux clés
      //    (`signaux`, `quasiGagnants`), pas une liste. La confrontation ne
      //    peut donc porter, pour cette clé, que sur la partie comparée ici.
      //    Cette limite est DÉCLARÉE plutôt que masquée : la preuve complète
      //    de `quasiGagnants` est faite par la relecture globale ci-dessous.
      return _ecartEntreSeries('persistance $cle', attendu, relu);
    } catch (e) {
      // ⚠️ Une relecture IMPOSSIBLE n'est pas une relecture conforme.
      return 'persistance : clé « $cle » NON VÉRIFIABLE ($e) — impossible '
          'd\'affirmer que la sauvegarde a abouti';
    }
  }

  /// Vérifie que la charge a été RÉELLEMENT appliquée — en contenu **et** en
  /// persistance.
  ///
  /// Rend `null` si conforme, sinon une description de l'écart.
  ///
  /// ⚠️ LECTURE SEULE : cette méthode ne modifie rien.
  Future<String?> _verifierApplicationImport(Map<String, dynamic> data) async {
    // ── 1. CONTENU ───────────────────────────────────────────────────────
    //  Les ATTENDUS sont obtenus en relisant la charge AU NIVEAU MODÈLE, avec
    //  la même tolérance que `_executerImportBackup` : une entrée illisible
    //  est ignorée par conception, donc non attendue. Elle est comptée, pour
    //  ne pas confondre « absente car illisible » avec « absente à tort ».
    final illisibles = <String>[];

    List<T> attendusDe<T>(
      String cle,
      T Function(Map<String, dynamic>) lire,
      Map<String, dynamic> Function(T) versJson,
    ) {
      final sortie = <T>[];
      var index = 0;
      for (final item in (data[cle] as List? ?? const [])) {
        try {
          sortie.add(lire(Map<String, dynamic>.from(item as Map)));
        } catch (e) {
          illisibles.add('$cle[$index]: $e');
        }
        index++;
      }
      return sortie;
    }

    final attendusSignaux = attendusDe<GrosPariSurveiller>(
        'signaux', GrosPariSurveiller.fromJson, (e) => e.toJson());
    final attendusQuasi = attendusDe<QuasiGagnant>(
        'quasiGagnants', QuasiGagnant.fromJson, (e) => e.toJson());
    final attendusGagnants = attendusDe<GrosPariGagnant>(
        'grosParisGagnants', GrosPariGagnant.fromJson, (e) => e.toJson());

    if (illisibles.isNotEmpty) {
      return 'import : ${illisibles.length} entrée(s) de la charge '
          'ILLISIBLE(S), donc non appliquée(s) — ${illisibles.first}';
    }

    // Confrontation des VALEURS, pas seulement des identités. La sérialisation
    // est celle du modèle lui-même (`toJson`) : aucune liste de champs n'est
    // recopiée ici.
    final ecartSignaux = _ecartEntreSeries(
      'signaux',
      _serialiser(attendusSignaux, (e) => e.toJson()),
      _serialiser(_signaux, (e) => e.toJson()),
    );
    if (ecartSignaux != null) return 'contenu NON CONFORME — $ecartSignaux';

    final ecartQuasi = _ecartEntreSeries(
      'quasiGagnants',
      _serialiser(attendusQuasi, (e) => e.toJson()),
      _serialiser(_quasiGagnants, (e) => e.toJson()),
    );
    if (ecartQuasi != null) return 'contenu NON CONFORME — $ecartQuasi';

    final ecartGagnants = _ecartEntreSeries(
      'grosParisGagnants',
      _serialiser(attendusGagnants, (e) => e.toJson()),
      _serialiser(_grosParisGagnants, (e) => e.toJson()),
    );
    if (ecartGagnants != null) return 'contenu NON CONFORME — $ecartGagnants';

    // ── 2. PERSISTANCE ───────────────────────────────────────────────────
    //  `storageKey` contient les DEUX séries `signaux` et `quasiGagnants` dans
    //  un objet JSON ; `_verifierPersistanceCle` en relit la partie nommée.
    final pSignaux = await _verifierPersistanceCle(
      storageKey,
      _serialiser(_signaux, (e) => e.toJson()),
    );
    if (pSignaux != null) return pSignaux;

    final pGagnants = await _verifierPersistanceCle(
      storageKeyGagnants,
      _serialiser(_grosParisGagnants, (e) => e.toJson()),
    );
    if (pGagnants != null) return pGagnants;

    // ⚠️ `quasiGagnants` est persisté dans le MÊME objet que `signaux`
    //    (`storageKey`) : la relecture ci-dessus en extrait `'signaux'`. Pour ne
    //    pas laisser la seconde série sans preuve de persistance, elle est
    //    relue explicitement.
    return _verifierPersistanceQuasi();
  }

  /// Preuve de persistance de la série `quasiGagnants`, portée par [storageKey].
  Future<String?> _verifierPersistanceQuasi() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final brut = prefs.getString(storageKey);
      if (brut == null || brut.isEmpty) {
        return 'persistance : la clé « $storageKey » est ABSENTE du stockage '
            'après relecture — la sauvegarde n\'a pas abouti';
      }
      final decode = json.decode(brut);
      final liste = (decode is Map ? decode['quasiGagnants'] : null) as List?;
      final relu = (liste ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      return _ecartEntreSeries(
        'persistance quasiGagnants',
        _serialiser(_quasiGagnants, (e) => e.toJson()),
        relu,
      );
    } catch (e) {
      return 'persistance : quasiGagnants NON VÉRIFIABLE ($e) — impossible '
          'd\'affirmer que la sauvegarde a abouti';
    }
  }

  /// Corps historique de [importerDepuisBackup], déplacé tel quel.
  Future<void> _executerImportBackup(Map<String, dynamic> data) async {
    try {
      _signaux.clear();
      for (final item in (data['signaux'] as List? ?? [])) {
        try {
          _signaux.add(GrosPariSurveiller.fromJson(item as Map<String, dynamic>));
        } catch (_) {}
      }
      _quasiGagnants.clear();
      for (final item in (data['quasiGagnants'] as List? ?? [])) {
        try {
          _quasiGagnants.add(QuasiGagnant.fromJson(item as Map<String, dynamic>));
        } catch (_) {}
      }
      // ★ v10.75b : restaurer les vrais gagnants (rétrocompat : absent = vide)
      _grosParisGagnants.clear();
      for (final item in (data['grosParisGagnants'] as List? ?? [])) {
        try {
          _grosParisGagnants.add(
              GrosPariGagnant.fromJson(item as Map<String, dynamic>));
        } catch (_) {}
      }
      _charge = true;
      // ★ TG72 — le booléen est CONSOMMÉ, mais la RAM n'est PAS restaurée ici.
      //
      //   ⚠️ CONTRAT SPÉCIFIQUE DU CHEMIN D'IMPORT — NE PAS CONFONDRE AVEC LES
      //      CINQ AUTRES APPELANTS. Cette méthode est appelée par
      //      `importerDepuisBackup()`, dont la porte ARB-40 §5 possède DÉJÀ un
      //      contrôle validé (`_verifierApplicationImport`, mesuré par T13, P3,
      //      P4) qui vérifie le contenu PUIS la persistance réelle (relecture
      //      après `reload()`). Ce contrôle est ce qui rend `appliquee` crédible.
      //
      //      Mesuré : restaurer la RAM ici (comme sur les 5 autres appels)
      //      faisait échouer le contrôle de CONTENU avant celui de PERSISTANCE
      //      (`contenu NON CONFORME — quasiGagnants : 0 attendu(s), 1 présent(s)`)
      //      et remplaait un diagnostic `persistance` par un diagnostic de
      //      contenu. Le refus restait bien rendu (`appliquee: false`), mais
      //      l'éart désignait la mauvaise cause.
      //
      //      ⇒ On consomme donc le booléen pour le RENDRE VISIBLE dans les logs,
      //      et on laisse le mécanisme existant prononcer le verdict (REFUS
      //      signalé, jamais silencieux : `appliquee: false` + `ecart`).
      final bool ecriteImport = await _sauvegarder();
      if (!ecriteImport) {
        if (kDebugMode) {
          debugPrint('[QuasiGros] ⛔ écriture REFUSÉE — import backup NON '
              'persisté ; le contrôle ARB-40 §5 va constater l\'éart');
        }
      }
      if (kDebugMode) {
        debugPrint('[QuasiGros] Backup importé : ${_signaux.length} signaux, '
            '${_quasiGagnants.length} quasi-gagnants, '
            '${_grosParisGagnants.length} gros-paris-gagnants');
      }
    } catch (e) {
      if (kDebugMode) debugPrint('[QuasiGros] Erreur import backup (ignoré): $e');
    }
  }

  // ══════════════════════════════════════════════════════════════════════
  //  ★ B5c — Vidage RAM pour reset complet
  // ══════════════════════════════════════════════════════════════════════

  /// Vide les TROIS caches RAM SANS écrire sur le disque.
  ///
  /// Appelé exclusivement par `BackupService.reinitialiserComplet()`, APRÈS
  /// que `ia_quasi_gros_paris_v1` et `ia_gros_paris_resultats_v1` ont été
  /// supprimées du stockage.
  ///
  /// Pourquoi ne pas réutiliser [importerDepuisBackup] avec une map vide ?
  /// Parce qu'elle termine par `_sauvegarder()` (l.1270), qui réécrirait les
  /// DEUX clés qu'on vient d'effacer, avec des listes vides.
  ///
  /// Pourquoi `_charge = false` est indispensable : `charger()` sort
  /// immédiatement si `_charge == true` (l.190). Sans cette remise à zéro,
  /// les trois listes resteraient peuplées en RAM et le prochain
  /// `ajouterSignauxBatch()` — `best_bet_screen.dart:197`, seul écrivain
  /// vivant — réécrirait toutes les anciennes entrées.
  ///
  /// Pourquoi les trois `clear()` sont indispensables *en plus* : les
  /// `clear()` internes de `charger()` sont CONDITIONNELS, et il existe
  /// DEUX gardes distinctes — l.196 pour `_signaux` et `_quasiGagnants`,
  /// l.220 pour `_grosParisGagnants`. Juste après un reset les deux clés
  /// sont absentes, donc les trois `clear()` seraient sautés et les
  /// anciennes entrées survivraient malgré `_charge = false`.
  ///
  /// ⚠️ Risques documentés, NON corrigés à cette étape :
  ///   R-4 une écriture déjà en vol dans `_sauvegarder()` (suspendue sur
  ///       `getInstance()` l.247, `setString()` l.253 ou l.258) pourrait
  ///       recréer les clés. Aucun chemin de production ne l'atteint : le
  ///       seul écrivain vivant est `ajouterSignauxBatch()`, jamais appelé
  ///       pendant un reset.
  ///   R-5 `_sauvegarder()` écrit les deux clés INCONDITIONNELLEMENT et
  ///       `BestBetScreen` recalcule puis réécrit à chaque ouverture : les
  ///       clés peuvent donc réapparaître VIDES après le reset. C'est une
  ///       recréation de clés vides, pas une résurrection de données.
  void viderMemoirePourResetComplet() {
    _signaux.clear();
    _quasiGagnants.clear();
    _grosParisGagnants.clear();
    _charge = false;
    _derniereErreurLecture = null; // ★ A38 : état de lecture remis à zéro
    // ★ A38 (D2) : comme un vrai redémarrage, la mémoire « drapeau refusé non
    //   confirmé » est un état de PROCESSUS. Un cache neuf relira le magasin.
    _drapeauxNonConfirmes.clear();
    if (kDebugMode) {
      debugPrint('[QuasiGros] 🧹 Caches vidés '
          '(reset complet, disque non réécrit)');
    }
  }
}

// ══════════════════════════════════════════════════════════════════════════
//  ★ v10.75b — IaMemoryPronosticsAccessor
//  Shim sans dépendance circulaire pour accéder aux pronostics depuis
//  IaMemoryService. IaMemoryService s'enregistre lui-même au démarrage.
// ══════════════════════════════════════════════════════════════════════════

/// IaMemoryService s'enregistre ici au démarrage (dans init()).
/// Permet à QuasiGrosParisService d'accéder aux arrivées PMU
/// SANS créer de dépendance circulaire.
class IaMemoryPronosticsAccessor {
  static List<IaPronostic> Function()? _pronosticsGetter;

  /// Appelé par IaMemoryService.init() pour s'enregistrer.
  static void register(List<IaPronostic> Function() getter) {
    _pronosticsGetter = getter;
  }

  /// Reconstruit `Map<courseKey, arrivée PMU int>` depuis les pronostics.
  static Map<String, List<int>>? getArriveesPMU() {
    final getter = _pronosticsGetter;
    if (getter == null) return null;
    try {
      final pronostics = getter();
      final map = <String, List<int>>{};
      for (final p in pronostics) {
        final arr = p.arriveeReelle;
        if (arr != null && arr.isNotEmpty) {
          map[p.courseKey] = arr;
        }
      }
      return map;
    } catch (_) {
      return null;
    }
  }
}
