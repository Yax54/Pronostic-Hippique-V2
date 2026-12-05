// ═══════════════════════════════════════════════════════════════════════════
//  PronosticResultatsRepository — Singleton persistant v10.79
//
//  Clé SharedPreferences : 'pronostic_resultats_repository_v2'
//
//  Responsabilités :
//    • Stocker les PronosticResultatUtilisateur (gros paris — tous types dérivés)
//    • ajouterOuRemplacer() : idempotent, clé courseKey+typePari+source
//    • dedoublonnerParCourseTypeSource() : 1 entrée par (course × type × source)
//    • Lecture seule depuis l'extérieur (stats utilisateur, Calendrier, IA Stats)
//
//  ★ v10.79 : déduplication courseKey+typePari+source (remplace courseKey seul)
//  Permet à Tiercé / Quarté+ / Quinté+ d'une même course d'exister séparément.
//
//  RÈGLE ABSOLUE : utilisableApprentissage = false pour grosParisSurveiller
//  — ces données ne doivent JAMAIS alimenter le gradient descent.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'coordination_restauration.dart'; // ★ ARB-34

import '../models/pronostic_resultat_utilisateur.dart';
// ignore: unused_import — prioritePari conservé pour rétrocompat éventuelle
import '../models/quasi_gros_paris_models.dart' show prioritePari;

class PronosticResultatsRepository {
  PronosticResultatsRepository._();
  static final instance = PronosticResultatsRepository._();

  static const String storageKey = 'pronostic_resultats_repository_v2';

  final List<PronosticResultatUtilisateur> _items = [];
  bool _charge = false;

  // ── Accès lecture seule ────────────────────────────────────────────────
  List<PronosticResultatUtilisateur> get tous =>
      List.unmodifiable(_items);

  List<PronosticResultatUtilisateur> get gagnants =>
      List.unmodifiable(_items.where((e) => e.gagnant).toList());

  List<PronosticResultatUtilisateur> get utilisablesStats =>
      List.unmodifiable(
          _items.where((e) => e.utilisableStatsUtilisateur).toList());

  // ══════════════════════════════════════════════════════════════════════
  //  PERSISTENCE
  // ══════════════════════════════════════════════════════════════════════

  Future<void> charger() async {
    if (_charge) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(storageKey);
      if (raw != null && raw.isNotEmpty) {
        final list = json.decode(raw) as List? ?? [];
        _items.clear();
        for (final item in list) {
          try {
            _items.add(PronosticResultatUtilisateur.fromJson(
                item as Map<String, dynamic>));
          } catch (e) {
            if (kDebugMode) {
              debugPrint('[PronosticRepo] item corrompu ignoré: $e');
            }
          }
        }
      }
      if (kDebugMode) {
        debugPrint('[PronosticRepo] Chargé : ${_items.length} résultats');
      }
      _charge = true;
    } catch (e) {
      if (kDebugMode) debugPrint('[PronosticRepo] Erreur chargement: $e');
      _charge = true; // ne jamais bloquer
    }
  }

  Future<void> _sauvegarder() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = json.encode(
          _items.map((e) => e.toJson()).toList());
      await prefs.setString(storageKey, encoded);
    } catch (e) {
      if (kDebugMode) debugPrint('[PronosticRepo] Erreur sauvegarde: $e');
    }
  }

  // ══════════════════════════════════════════════════════════════════════
  //  ajouterOuRemplacer — idempotent, clé courseKey+typePari+source
  //  ★ v10.79 : ne garde plus 1 seul pari par course.
  //  Chaque (course × type × source) est une entrée distincte.
  //  Permet Tiercé / Quarté+ / Quinté+ de la même course dans les stats.
  // ══════════════════════════════════════════════════════════════════════

  Future<void> ajouterOuRemplacer(PronosticResultatUtilisateur item) async {
    // ★ ARB-34 — AUTORISATION AVANT TOUTE MUTATION RAM.
    //
    //   MESURÉ : `_items.removeWhere` puis `_items.add` puis `clear/addAll`
    //   précèdent `_sauvegarder()` SANS frontière asynchrone. Une garde dans
    //   `_sauvegarder()` serait trop tardive : le résultat serait en RAM et
    //   jamais persisté, donc perdu au redémarrage suivant (défaut mesuré par
    //   ARB-30 sur les badges).
    //
    //   ⚠️ RÉENTRANCE : cette méthode est appelée par
    //      `QGP.recalculerGrosParisHistorique`, qui détient déjà une
    //      autorisation. La réentrance par zone la reconnaît et n'ouvre PAS de
    //      seconde écriture en vol — sans quoi `suspendre()` attendrait une
    //      écriture qui attend sa propre autorisation (interblocage).
    return CoordinationRestauration.instance.executerEcriture<void>(
      operation: 'Repo.ajouterOuRemplacer',
      lorsqueRefuse: () {
        if (kDebugMode) {
          debugPrint('[PronosticRepo] ajouterOuRemplacer REPORTÉ : '
              'restauration en cours — aucune mutation, aucune écriture');
        }
        // ⚠️ Aucun résultat n'a été ajouté. On ne lève pas : l'appelant
        //    (`recalculerHistorique`, import, écrans) n'a pas à traiter un
        //    échec qui n'en est pas un — l'opération est seulement reportée.
      },
      action: () async {
        await charger();

        // Supprimer le doublon exact (courseKey + typePari + source)
        _items.removeWhere((e) =>
            e.courseKey == item.courseKey &&
            e.typePari  == item.typePari  &&
            e.source    == item.source);

        _items.add(item);

        // ★ v10.79 : déduplication courseKey+typePari+source (pas courseKey seul)
        final dedoublonnes = dedoublonnerParCourseTypeSource(_items);
        _items
          ..clear()
          ..addAll(dedoublonnes);

        await _sauvegarder();

        if (kDebugMode) {
          debugPrint('[PronosticRepo] ajouterOuRemplacer: '
              '${item.courseKey} ${item.typePari} '
              '(${item.gagnant ? "✅ gagnant" : "❌ perdant"}) '
              '— total: ${_items.length}');
        }
      },
    );
  }

  // ══════════════════════════════════════════════════════════════════════
  //  ★ v10.79 — dedoublonnerParCourseTypeSource
  //  Clé : courseKey + typePari + source
  //  Permet Tiercé / Quarté+ / Quinté+ de coexister pour une même course.
  //  Le dernier item écrit pour une clé donnée gagne (idempotent).
  // ══════════════════════════════════════════════════════════════════════

  static List<PronosticResultatUtilisateur> dedoublonnerParCourseTypeSource(
    List<PronosticResultatUtilisateur> items,
  ) {
    final map = <String, PronosticResultatUtilisateur>{};
    for (final item in items) {
      final key = '${item.courseKey}|${item.typePari}|${item.source}';
      map[key] = item; // dernier écrase — idempotent
    }
    return map.values.toList();
  }

  // ══════════════════════════════════════════════════════════════════════
  //  Filtres utilitaires (lecture seule — jamais dans gradient)
  // ══════════════════════════════════════════════════════════════════════

  /// Résultats pour une période donnée.
  List<PronosticResultatUtilisateur> pourPeriode({
    required DateTime debut,
    required DateTime fin,
  }) {
    return _items
        .where((e) =>
            !e.dateCourse.isBefore(debut) && !e.dateCourse.isAfter(fin))
        .toList()
      ..sort((a, b) => b.dateCourse.compareTo(a.dateCourse));
  }

  /// Résultats d'une date précise.
  List<PronosticResultatUtilisateur> pourDate(DateTime date) {
    return _items
        .where((e) =>
            e.dateCourse.year  == date.year &&
            e.dateCourse.month == date.month &&
            e.dateCourse.day   == date.day)
        .toList()
      ..sort((a, b) => b.dateCourse.compareTo(a.dateCourse));
  }

  /// Stats par type de pari (lecture seule, jamais apprentissage).
  /// Retourne : {'Tiercé': {'nb': 5, 'gagnants': 2, 'ordre': 1, 'desordre': 1}}
  Map<String, Map<String, int>> statsParType({
    DateTime? debut,
    DateTime? fin,
  }) {
    final filtered = (debut != null && fin != null)
        ? pourPeriode(debut: debut, fin: fin)
        : _items.where((e) => e.utilisableStatsUtilisateur).toList();

    final stats = <String, Map<String, int>>{};

    for (final item in filtered) {
      if (!item.utilisableStatsUtilisateur) continue;
      final t = item.typePari;
      stats.putIfAbsent(t, () => {'nb': 0, 'gagnants': 0, 'ordre': 0, 'desordre': 0});
      stats[t]!['nb'] = (stats[t]!['nb'] ?? 0) + 1;
      if (item.gagnant) {
        stats[t]!['gagnants'] = (stats[t]!['gagnants'] ?? 0) + 1;
        if (item.ordreExact) {
          stats[t]!['ordre'] = (stats[t]!['ordre'] ?? 0) + 1;
        } else {
          stats[t]!['desordre'] = (stats[t]!['desordre'] ?? 0) + 1;
        }
      }
    }

    return stats;
  }

  // ══════════════════════════════════════════════════════════════════════
  //  Export backup
  // ══════════════════════════════════════════════════════════════════════

  Map<String, dynamic> exporterPourBackup() => {
    'pronosticResultats': _items.map((e) => e.toJson()).toList(),
    'nbResultats': _items.length,
    'nbGagnants':  _items.where((e) => e.gagnant).length,
  };

  Future<void> restaurerDepuisBackup(
    Map<String, dynamic> data, {
    JetonSuspension? jetonRestauration,
  }) async {
    // ★ ARB-34 §3 — OPÉRATION INTERNE DE RESTAURATION.
    // Même porte que `QGP.importerDepuisBackup` : exige un JETON VALIDE.
    // Un producteur ordinaire n'en a pas et reste donc refusé pendant une
    // période critique.
    return CoordinationRestauration.instance.executerOperationInterne<void>(
      operation: 'Repo.restaurerDepuisBackup',
      jeton: jetonRestauration,
      lorsqueRefuse: () {
        if (kDebugMode) {
          debugPrint('[PronosticRepo] restaurerDepuisBackup REPORTÉ : '
              'restauration en cours sans jeton valide — aucune mutation');
        }
      },
      action: () => _executerRestaurationDepuisBackup(data),
    );
  }

  /// Corps historique de [restaurerDepuisBackup], déplacé tel quel.
  Future<void> _executerRestaurationDepuisBackup(
    Map<String, dynamic> data,
  ) async {
    try {
      final list = data['pronosticResultats'] as List? ?? [];
      _items.clear();
      for (final item in list) {
        try {
          _items.add(PronosticResultatUtilisateur.fromJson(
              item as Map<String, dynamic>));
        } catch (e) {
          if (kDebugMode) {
            debugPrint('[PronosticRepo] restauration item corrompu ignoré: $e');
          }
        }
      }
      await _sauvegarder();
      if (kDebugMode) {
        debugPrint('[PronosticRepo] Restauré : ${_items.length} résultats');
      }
    } catch (e) {
      // Ne jamais bloquer la restauration
      if (kDebugMode) debugPrint('[PronosticRepo] Erreur restauration: $e');
    }
  }

  // ══════════════════════════════════════════════════════════════════════
  //  ★ B5c — Vidage RAM pour reset complet
  // ══════════════════════════════════════════════════════════════════════

  /// Vide l'état RAM SANS écrire sur le disque.
  ///
  /// Appelé exclusivement par `BackupService.reinitialiserComplet()`, APRÈS
  /// que `pronostic_resultats_repository_v2` a été supprimée du stockage.
  ///
  /// Pourquoi ne pas réutiliser [restaurerDepuisBackup] avec une map vide ?
  /// Parce qu'elle termine par `_sauvegarder()`, qui réécrirait la clé qu'on
  /// vient d'effacer — avec `[]` au lieu de rien.
  ///
  /// Pourquoi `_charge = false` est indispensable : `charger()` sort
  /// immédiatement si `_charge == true` (l.52). Sans cette remise à zéro,
  /// `_items` resterait peuplé en RAM et le prochain `ajouterOuRemplacer()`
  /// réécrirait les anciennes entrées sur le disque.
  ///
  /// Pourquoi `_items.clear()` est indispensable *en plus* : le `clear()`
  /// interne de `charger()` (l.58) est CONDITIONNEL — il ne s'exécute que si
  /// la clé existe et n'est pas vide. Juste après un reset la clé est
  /// absente, donc ce `clear()` serait sauté et les anciennes entrées
  /// survivraient malgré `_charge = false`. Les deux lignes sont nécessaires.
  ///
  /// ⚠️ Risque documenté, NON corrigé à cette étape : une écriture déjà en
  /// vol dans `_sauvegarder()` (suspendue sur `getInstance()` ou
  /// `setString()`) pourrait recréer la clé après ce vidage. Aucun chemin de
  /// production ne l'atteint aujourd'hui (3 migrations one-shot au démarrage
  /// + restauration de backup), mais la fenêtre théorique existe.
  void viderMemoirePourResetComplet() {
    _items.clear();
    _charge = false;
    if (kDebugMode) {
      debugPrint('[PronosticRepo] 🧹 Mémoire vidée '
          '(reset complet, disque non réécrit)');
    }
  }
}
