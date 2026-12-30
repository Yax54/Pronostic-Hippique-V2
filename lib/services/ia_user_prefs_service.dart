// ═══════════════════════════════════════════════════════════════════════════
//  IA USER PREFS SERVICE — v9.85
//  Déduit silencieusement les habitudes de l'utilisateur depuis ses paris
//  et adapte les conseils IA en conséquence.
// ═══════════════════════════════════════════════════════════════════════════
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'coordination_restauration.dart'; // ★ ARB-30
import 'ia_memory_service.dart'; // ★ BLOC 3 / LOT 3 — A16 : discipline du pronostic

class IaUserPrefs {
  // ── Types de paris favoris (fréquence) ──────────────────────────────────
  final Map<String, int> frequenceParType;   // ex: {'Quinté+': 12, 'Simple Gagnant': 5}
  // ── Hippodromes favoris (fréquence) ─────────────────────────────────────
  final Map<String, int> frequenceHippodrome; // ex: {'Le Bouscat': 8, 'Vincennes': 3}
  // ── Mises habituelles ───────────────────────────────────────────────────
  final List<double> misesUtilisees;          // historique des mises en €
  // ── Disciplines préférées ────────────────────────────────────────────────
  final Map<String, int> frequenceDiscipline; // ex: {'Plat': 10, 'Trot': 4}
  // ── Moment de la journée préféré ─────────────────────────────────────────
  final Map<int, int> frequenceHeure;         // ex: {14: 6, 15: 3} (heures)

  const IaUserPrefs({
    this.frequenceParType    = const {},
    this.frequenceHippodrome = const {},
    this.misesUtilisees      = const [],
    this.frequenceDiscipline = const {},
    this.frequenceHeure      = const {},
  });

  // ── Getters calculés ─────────────────────────────────────────────────────
  String get typeFavori {
    if (frequenceParType.isEmpty) return '';
    return frequenceParType.entries
        .reduce((a, b) => a.value > b.value ? a : b).key;
  }

  String get hippodromeFavori {
    if (frequenceHippodrome.isEmpty) return '';
    return frequenceHippodrome.entries
        .reduce((a, b) => a.value > b.value ? a : b).key;
  }

  double get miseMoyenne {
    if (misesUtilisees.isEmpty) return 5.0;
    return misesUtilisees.reduce((a, b) => a + b) / misesUtilisees.length;
  }

  double get miseHabituelle {
    if (misesUtilisees.isEmpty) return 5.0;
    // Mise la plus fréquente
    final freq = <double, int>{};
    for (final m in misesUtilisees) {
      final rounded = (m * 2).round() / 2; // arrondi à 0.5€
      freq[rounded] = (freq[rounded] ?? 0) + 1;
    }
    return freq.entries.reduce((a, b) => a.value > b.value ? a : b).key;
  }

  String get disciplineFavorite {
    if (frequenceDiscipline.isEmpty) return '';
    return frequenceDiscipline.entries
        .reduce((a, b) => a.value > b.value ? a : b).key;
  }

  // ── Sérialisation ─────────────────────────────────────────────────────────
  Map<String, dynamic> toJson() => {
    'parType':      frequenceParType,
    'hippodrome':   frequenceHippodrome,
    'mises':        misesUtilisees,
    'discipline':   frequenceDiscipline,
    'heure':        frequenceHeure.map((k, v) => MapEntry(k.toString(), v)),
  };

  factory IaUserPrefs.fromJson(Map<String, dynamic> j) {
    return IaUserPrefs(
      frequenceParType:    Map<String, int>.from(j['parType'] as Map? ?? {}),
      frequenceHippodrome: Map<String, int>.from(j['hippodrome'] as Map? ?? {}),
      misesUtilisees:      (j['mises'] as List? ?? []).map((e) => (e as num).toDouble()).toList(),
      frequenceDiscipline: Map<String, int>.from(j['discipline'] as Map? ?? {}),
      frequenceHeure:      (j['heure'] as Map? ?? {}).map((k, v) => MapEntry(int.parse(k.toString()), v as int)),
    );
  }
}

class IaUserPrefsService extends ChangeNotifier {
  static IaUserPrefsService? _instance;
  static IaUserPrefsService get instance {
    _instance ??= IaUserPrefsService._();
    return _instance!;
  }
  IaUserPrefsService._();

  static const _key = 'ia_user_prefs_v1';

  IaUserPrefs _prefs = const IaUserPrefs();
  IaUserPrefs get prefs => _prefs;

  // ── ★ TG71 — observabilité du refus d'écriture du magasin ─────────────────
  //
  //   MÊME FAMILLE QUE TG69 (PronosticResultatsRepository) et TG70
  //   (IaBadgesService) : `_sauvegarder()` rendait `void` en jetant le booléen
  //   de `sp.setString`. Un magasin qui REFUSE (retour `false`, sans
  //   exception) produisait donc une fausse réussite : `_prefs` recalculé
  //   annoncé en RAM et par `notifyListeners()`, alors qu'aucune écriture
  //   n'avait eu lieu — perte silencieuse au redémarrage.
  //
  //   AUCUNE règle métier, AUCUN poids, AUCUN seuil n'est touché : seul le
  //   compte-rendu de l'écriture est rendu au lieu d'être jeté.
  int _nbRefuseesStockage = 0;
  int get nbRefuseesStockage => _nbRefuseesStockage;
  Object? _derniereErreurEcriture;
  Object? get derniereErreurEcriture => _derniereErreurEcriture;

  // ── Init ──────────────────────────────────────────────────────────────────
  static Future<void> init() async {
    final svc   = instance;
    final sp    = await SharedPreferences.getInstance();
    final raw   = sp.getString(_key);
    if (raw != null) {
      try {
        svc._prefs = IaUserPrefs.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      } catch (_) {}
    }
  }

  // ── ★ A16 — OBSERVABILITÉ DU DÉDOUBLONNAGE ────────────────────────────────
  int _doublonsIgnores = 0;
  int get doublonsIgnores => _doublonsIgnores;
  int _disciplinesNonResolues = 0;
  int get disciplinesNonResolues => _disciplinesNonResolues;

  /// Discipline d'un ticket, lue dans le PRONOSTIC que la production lui a
  /// associé. Rend `''` si elle n'est pas établie — jamais une valeur inventée.
  ///
  /// Source : `iaMemKey` (clé mémoire du ticket), à défaut `key` (identité de
  /// la course). `IaMemoryService.getPronostic()` est la lecture publique.
  String _disciplineDuTicket(dynamic tc) {
    try {
      final String? memKey = tc.iaMemKey as String?;
      final String? keyTicket = tc.key as String?;
      for (final String? cand in <String?>[memKey, keyTicket]) {
        final String c = (cand ?? '').trim();
        if (c.isEmpty) continue;
        final p = IaMemoryService.instance.getPronostic(c);
        final String d = (p?.discipline ?? '').trim();
        if (d.isNotEmpty) return d;
      }
    } catch (_) {
      // Aucune discipline établie : on ne fabrique rien.
    }
    return '';
  }

  // ── Mise à jour depuis l'historique des paris ─────────────────────────────
  /// Appelé après chaque nouveau pari ou résultat pour mettre à jour les prefs
  Future<void> analyserDepuisParis(List<dynamic> trackedCourses) async {
    // ★ ARB-30 — LA RÉSERVATION EST PRISE AVANT LE RECALCUL ET LA MUTATION.
    //
    //   Le recalcul ci-dessous est certes pur (variables locales), mais il
    //   se termine par `_prefs = IaUserPrefs(...)` — une MUTATION RAM — suivie
    //   immédiatement de `_sauvegarder()`. Réserver ici, avant tout, garantit
    //   qu'aucune mutation RAM n'a lieu pendant une restauration : sans cela,
    //   `_prefs` serait remplacé alors que le disque n'est pas écrit, et la
    //   resynchronisation suivante écraserait silencieusement le résultat.
    if (!CoordinationRestauration.instance.demanderAutorisationEcriture()) {
      if (kDebugMode) {
        debugPrint('[IaUserPrefs] analyse REPORTÉE : restauration en cours — '
            'aucune mutation RAM, aucune écriture disque');
      }
      return;
    }

    // ★ TG71 — instantané de la mémoire AVANT mutation. Sur refus du magasin,
    //   la mémoire est remise à l'état du disque (RAM = disque) plutôt que de
    //   laisser croire à une persistance qui n'a pas eu lieu.
    final IaUserPrefs avant = _prefs;

    try {
      final freqType    = <String, int>{};
      final freqHippo   = <String, int>{};
      final freqDisc    = <String, int>{};
      final freqHeure   = <int, int>{};
      final mises       = <double>[];

      // ★ BLOC 3 / LOT 3 — A16 : PROTECTION CONTRE LES DOUBLES COMPTAGES + LA
      //   DISCIPLINE FAVORITE RÉELLEMENT ALIMENTÉE.
      //
      //   ── DÉFAUT 1 MESURÉ : `freqDisc` ÉTAIT TOUJOURS VIDE ─────────────────
      //   `final freqDisc = <String, int>{};` était déclaré, passé à
      //   `IaUserPrefs(frequenceDiscipline: freqDisc)`… et JAMAIS alimenté.
      //   `disciplineFavorite` rendait donc `''` en permanence, quels que
      //   soient les paris. `TrackedCourse` ne porte pas de champ
      //   `discipline` : la seule source légitime est le PRONOSTIC lié au
      //   ticket (`iaMemKey`, à défaut la clé du ticket) — c'est la donnée que
      //   la production écrit elle-même dans `IaMemoryService`.
      //
      //   ── DÉFAUT 2 MESURÉ : AUCUN DÉDOUBLONNAGE ───────────────────────────
      //   La boucle comptait CHAQUE élément de la liste reçue. Deux entrées
      //   désignant la MÊME course (une relecture, un doublon de
      //   `trackedCourses`, un ticket présent deux fois) étaient donc comptées
      //   DEUX fois : la fréquence — et donc la préférence — était gonflée par
      //   un artefact de lecture, pas par un choix de l'utilisateur.
      //
      //   ── LE CORRECTIF ────────────────────────────────────────────────────
      //   • un même ÉVÉNEMENT n'est compté qu'UNE fois : la clé est celle du
      //     ticket (`storageKey` s'il est renseigné, sinon `key`, qui dérive
      //     de l'identité officielle de la course). Un doublon est ignoré —
      //     silencieusement, mais il est COMPTÉ pour l'observabilité ;
      //   • une entrée SANS clé identifiable est comptée (on ne cache pas un
      //     pari réel) ; elle n'est simplement pas dédoublonnable ;
      //   • la discipline est lue dans le PRONOSTIC lié ; si le pronostic est
      //     absent, la discipline reste absente — on n'invente NI « Plat »,
      //     NI « Trot », et la fréquence n'est pas fabriquée.
      //
      //   AUCUN seuil, AUCUN poids, AUCUNE règle métier : la nuisance corrigée
      //   est un comptage, pas une décision.
      final Set<String> evenementsComptes = <String>{};
      int doublonsIgnores = 0;
      int disciplinesNonResolues = 0;

      for (final tc in trackedCourses) {
        // tc est un TrackedCourse — on accède via réflexion duck-typing
        try {
          // ── Identité de l'ÉVÉNEMENT (dédoublonnage) ──────────────────────
          // La clé du ticket : `storageKey` (clé de stockage unique avec
          // horodatage) prioritairement, sinon `key` (R1C1_jjmmaaaa, dérivée
          // de l'identité officielle). `null`/vide ⇒ pas d'identité, donc on
          // compte sans dédoublonner.
          //  ⚠️ LECTURE TOLÉRANTE DE L'IDENTITÉ — CORRECTIF DE RÉGRESSION MESURÉE.
          //  A16 avait écrit « une entrée SANS clé identifiable est comptée ».
          //  Or `tc.storageKey` / `tc.key` étaient lus en duck-typing NUS : sur
          //  un objet qui n'expose pas ces champs, l'accès LÈVE, le `catch (_)`
          //  englobant avale l'exception et l'ENTRÉE ENTIÈRE EST ÉCARTÉE —
          //  donc `frequenceParType` restait vide pour tout appelant passant un
          //  objet sans ces champs. Deux témoins de la suite globale le
          //  mesuraient (`V23-3`, `E7`) : attendu `['Tiercé']` / `{'Quinté+': 2}`,
          //  obtenu `[]` / `{}`. La lecture d'identité est donc isolée : un
          //  champ absent vaut `null`, jamais une entrée perdue. AUCUNE règle
          //  n'est changée : sans identité, l'entrée est comptée sans
          //  dédoublonnage, exactement comme A16 l'avait écrit.
          String? champTexte(Object? objet, String nom) {
            try {
              switch (nom) {
                case 'storageKey':
                  return (objet as dynamic).storageKey as String?;
                default:
                  return (objet as dynamic).key as String?;
              }
            } catch (_) {
              return null; // champ absent : pas d'identité, pas une perte
            }
          }

          final String? cleBrute =
              champTexte(tc, 'storageKey') ?? champTexte(tc, 'key');
          final String cle = (cleBrute ?? '').trim();
          if (cle.isNotEmpty) {
            if (!evenementsComptes.add(cle)) {
              doublonsIgnores++;
              continue; // ★ même événement déjà compté : ignoré
            }
          }

          final type    = tc.typePari as String? ?? '';
          final hippo   = tc.hippodrome as String? ?? '';
          final mise    = (tc.miseEngagee as double?) ?? 0.0;
          final heure   = (tc.heureDepart as DateTime?)?.hour ?? 0;

          if (type.isNotEmpty)  freqType[type]    = (freqType[type]   ?? 0) + 1;
          if (hippo.isNotEmpty) freqHippo[hippo]  = (freqHippo[hippo] ?? 0) + 1;
          if (mise > 0)         mises.add(mise);
          if (heure > 0)        freqHeure[heure]  = (freqHeure[heure] ?? 0) + 1;

          // ── Discipline : lue dans le PRONOSTIC lié, jamais inventée ──────
          final String disc = _disciplineDuTicket(tc);
          if (disc.isNotEmpty) {
            freqDisc[disc] = (freqDisc[disc] ?? 0) + 1;
          } else {
            disciplinesNonResolues++;
          }
        } catch (_) {}
      }
      _doublonsIgnores = doublonsIgnores;
      _disciplinesNonResolues = disciplinesNonResolues;

      // Garder max 50 mises pour le calcul de moyenne
      final misesRecentes = mises.length > 50 ? mises.sublist(mises.length - 50) : mises;

      _prefs = IaUserPrefs(
        frequenceParType:    freqType,
        frequenceHippodrome: freqHippo,
        misesUtilisees:      misesRecentes,
        frequenceDiscipline: freqDisc,
        frequenceHeure:      freqHeure,
      );

      final bool ecrite = await _sauvegarder();
      if (!ecrite) {
        _prefs = avant;
        if (kDebugMode) {
          debugPrint('[IaUserPrefs] ⛔ écriture REFUSÉE — préférences recalculées '
              'NON persistées : mémoire restaurée à l\'état disque '
              '(refus n°$_nbRefuseesStockage)');
        }
        return;
      }
    } finally {
      CoordinationRestauration.instance.terminerEcriture();
    }
    notifyListeners();
  }

  Future<bool> _sauvegarder() async {
    // L'autorisation est prise par `analyserDepuisParis()` AVANT la mutation
    // de `_prefs`, et libérée après cet `await`. Le contenu écrit et le
    // format persistant sont inchangés (ARB-30).
    //
    // ★ TG71 — le booléen de `setString` est CONSOMMÉ : `false` = le magasin a
    //   REFUSÉ (sans lever), le refus est compté et rendu à l'appelant.
    try {
      final sp = await SharedPreferences.getInstance();
      final bool ok = await sp.setString(_key, jsonEncode(_prefs.toJson()));
      if (!ok) {
        _nbRefuseesStockage++;
        if (kDebugMode) {
          debugPrint('[IaUserPrefs] ⚠️ Sauvegarde REFUSÉE par le magasin '
              '(refus n°$_nbRefuseesStockage)');
        }
      }
      return ok;
    } catch (e) {
      _derniereErreurEcriture = e;
      if (kDebugMode) debugPrint('[IaUserPrefs] Erreur sauvegarde: $e');
      return false;
    }
  }

  // ── Conseils personnalisés ────────────────────────────────────────────────

  /// Barème de mise selon le SCORE IA (note sur 100).
  ///
  /// ★ É10 renforcée / NA-19 — ce barème est CONVENTIONNEL : paliers 60, 75,
  /// 88 et multiplicateurs ×0,5 / ×1 / ×1,5 / ×2 sont des constantes choisies.
  /// Le score n'est pas une probabilité de gain et aucun étalonnage ne relie
  /// ces paliers à une rentabilité mesurée. Les valeurs sont inchangées ;
  /// l'unique écran qui les affiche (`profile_progression_tab.dart`) le dit.
  /// Ce barème n'est lu par aucun calcul de gain ni par aucune mise réelle.
  double miseSuggeree(double scoreIA) {
    final base = _prefs.miseHabituelle > 0 ? _prefs.miseHabituelle : 5.0;
    if (scoreIA >= 88) return (base * 2.0).clamp(2.0, 200.0);
    if (scoreIA >= 75) return (base * 1.5).clamp(2.0, 200.0);
    if (scoreIA >= 60) return base.clamp(2.0, 200.0);
    return (base * 0.5).clamp(2.0, 200.0);
  }

  /// Message personnalisé selon les préférences
  String messagePersonnalise(String nomCourse, String hippodrome, String typePariConseille) {
    final parts = <String>[];

    // Hippodrome favori
    if (_prefs.hippodromeFavori.isNotEmpty &&
        hippodrome.toLowerCase().contains(_prefs.hippodromeFavori.toLowerCase())) {
      parts.add('C\'est ton hippodrome préféré — ${_prefs.hippodromeFavori}. Tu le connais bien.');
    }

    // Type de pari habituel
    if (_prefs.typeFavori.isNotEmpty && typePariConseille == _prefs.typeFavori) {
      parts.add('Je te suggère le ${_prefs.typeFavori} — ta stratégie habituelle.');
    }

    // Mise suggérée
    final miseBase = _prefs.miseHabituelle;
    if (miseBase > 0) {
      parts.add('Mise habituelle : ${miseBase.toStringAsFixed(0)} €.');
    }

    return parts.isEmpty ? '' : parts.join(' ');
  }

  /// Résumé des préférences pour l'affichage dans le profil
  String get resumePreferences {
    final parts = <String>[];
    if (_prefs.typeFavori.isNotEmpty)       parts.add(_prefs.typeFavori);
    if (_prefs.hippodromeFavori.isNotEmpty) parts.add(_prefs.hippodromeFavori);
    if (_prefs.miseHabituelle > 0)         parts.add('${_prefs.miseHabituelle.toStringAsFixed(0)} €/course');
    return parts.isEmpty ? 'Aucune préférence détectée' : parts.join(' · ');
  }

  // ══════════════════════════════════════════════════════════════════════
  //  ★ B5c — Vidage RAM pour reset complet
  // ══════════════════════════════════════════════════════════════════════

  /// Remet les préférences à leur valeur par défaut SANS écrire sur le disque.
  ///
  /// Appelé exclusivement par `BackupService.reinitialiserComplet()`, APRÈS
  /// que `ia_user_prefs_v1` a été supprimée du stockage.
  ///
  /// Réinitialisation par une instance `const IaUserPrefs()` VIDES et non un
  /// `clear()` de collection : `_prefs` est un objet immuable remplacé en bloc
  /// (l.137), pas une collection mutable.
  ///
  /// Pourquoi ce vidage est nécessaire : `_prefs` est lu par 3 widgets
  /// (profile_profil_tab.dart:685, profile_progression_tab.dart:230 et :263).
  /// Sans ce vidage, la section « Préférences détectées » continuait d'afficher
  /// l'ancien hippodrome favori, l'ancienne mise habituelle et les anciennes
  /// suggestions de mise — alors que le disque était vide.
  ///
  /// Pourquoi il n'y a AUCUN flag `_charge` à réarmer : ce service n'a pas de
  /// lecteur paresseux. `init()` (l.99) n'est appelé qu'une fois, au démarrage
  /// (main.dart:72), et n'est jamais rejoué après un reset.
  ///
  /// ⚠️ Risque RÉSIDUEL RÉEL, NON corrigé à cette étape (voir R-8) :
  ///   après ce vidage, un `analyserDepuisParis()` qui s'exécuterait AVANT que
  ///   `AlertService` (source de `preds`) n'ait été vidé pourrait recalculer
  ///   des préférences depuis des données périmées et les réécrire. En pratique
  ///   le risque est neutralisé : `analyserDepuisParis` est TOUJOURS appelé APRÈS
  ///   le vidage d'`AlertService` dans le même méthode `_lancerAnalyseJournee`,
  ///   et `verifierTout` (qui dure bien plus longtemps) s'intercale entre les
  ///   deux. Sans correctif sur `AlertService` (étape 5), cette garantie
  ///   n'est pas démontrable — voir le rapport B5c-4.
  ///
  /// ⚠️ Pas de résurrection DISQUE possible par ce service : `_sauvegarder()`
  ///   (l.149) a UN SEUL appelant, `analyserDepuisParis()` (l.145), qui
  ///   REMPLACE `_prefs` (l.137) par un recalcul complet. Ce service ne fait
  ///   JAMAIS de fusion avec l'ancien état. Ce n'est pas le défaut des
  ///   étapes 1, 2 et 3.
  void viderMemoirePourResetComplet() {
    final avait = _prefs.frequenceParType.isNotEmpty ||
        _prefs.frequenceHippodrome.isNotEmpty ||
        _prefs.misesUtilisees.isNotEmpty ||
        _prefs.frequenceDiscipline.isNotEmpty ||
        _prefs.frequenceHeure.isNotEmpty;
    _prefs = const IaUserPrefs();
    if (kDebugMode) {
      debugPrint('[IaUserPrefs] 🧹 Préférences réinitialisées '
          '(reset complet, disque non réécrit — avait des données : $avait)');
    }
    notifyListeners();
  }

  static const List<String> keysBackup = [_key];
}
