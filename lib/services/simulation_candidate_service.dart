// ★ v10.32 — Service de gestion des pistes de simulation (lecture seule IA)
// SharedPreferences key : "simulation_candidates_v1"
// JAMAIS d'écriture dans IaMemoryService.

import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/simulation_candidate_model.dart';
import '../services/prefs_coherence.dart';

class SimulationCandidateService {
  static const String _key = 'simulation_candidates_v1';
  static const int _maxCandidates = 50;

  /// ★ AUDIT 24/12 — CORRECTION n°54/n°55/n°56 : DIAGNOSTIC DE PERSISTANCE.
  ///
  ///   Les trois écritures de ce service (`saveCandidate`, `deleteCandidate`,
  ///   `clearCandidates`) jetaient le booléen rendu par le magasin. Un refus
  ///   (`false`, SANS exception) laissait donc l'interface annoncer
  ///   « ✅ Piste enregistrée » alors que rien n'était persisté, ou faire
  ///   réapparaître une piste supprimée. Les trois méthodes rendent désormais
  ///   un `bool` fiable et le refus est compté + mémorisé ici.
  int _nbRefuseesStockage = 0;
  int get nbRefuseesStockage => _nbRefuseesStockage;

  Object? _derniereErreurEcriture;
  Object? get derniereErreurEcriture => _derniereErreurEcriture;

  bool _signalerRefus(String operation) {
    _nbRefuseesStockage++;
    _derniereErreurEcriture =
        StateError('écriture refusée par le magasin ($operation) sur « $_key »');
    return false;
  }

  // ── Lecture ───────────────────────────────────────────────────────────────

  Future<List<SimulationCandidate>> listCandidates() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_key) ?? [];
    final result = <SimulationCandidate>[];
    for (final s in raw) {
      try {
        result.add(SimulationCandidate.fromJson(
            jsonDecode(s) as Map<String, dynamic>));
      } catch (_) {
        // entrée corrompue ignorée
      }
    }
    // tri par date décroissante
    result.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return result;
  }

  // ── Sauvegarde ────────────────────────────────────────────────────────────

  /// Rend `true` si le magasin a CONFIRMÉ l'écriture (★ n°54).
  Future<bool> saveCandidate(SimulationCandidate candidate) async {
    final prefs = await SharedPreferences.getInstance();
    final existing = await listCandidates();

    // Supprimer un éventuel doublon (même id)
    final filtered = existing.where((c) => c.id != candidate.id).toList();
    filtered.insert(0, candidate);

    // Limiter à _maxCandidates
    final trimmed = filtered.take(_maxCandidates).toList();
    final bool ok = await PrefsCoherence.instance.ecrire(() => prefs.setStringList(
      _key,
      trimmed.map((c) => jsonEncode(c.toJson())).toList(),
    ));
    if (!ok) return _signalerRefus('saveCandidate');
    return true;
  }

  // ── Suppression ───────────────────────────────────────────────────────────

  /// Rend `true` si le magasin a CONFIRMÉ l'écriture (★ n°55).
  Future<bool> deleteCandidate(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final existing = await listCandidates();
    final filtered = existing.where((c) => c.id != id).toList();
    final bool ok = await PrefsCoherence.instance.ecrire(() => prefs.setStringList(
      _key,
      filtered.map((c) => jsonEncode(c.toJson())).toList(),
    ));
    if (!ok) return _signalerRefus('deleteCandidate');
    return true;
  }

  /// Rend `true` si le magasin a CONFIRMÉ le retrait (★ n°56).
  Future<bool> clearCandidates() async {
    final prefs = await SharedPreferences.getInstance();
    final bool ok = await PrefsCoherence.instance.ecrire(() => prefs.remove(_key));
    if (!ok) return _signalerRefus('clearCandidates');
    return true;
  }

  // ── Rechargement (rejouer) ────────────────────────────────────────────────

  /// Retourne discipline + coefficients pour préremplir SimulationScreen.
  /// Ne lance PAS la simulation automatiquement.
  Future<({String discipline, Map<String, double> coefficients})?> reloadCandidate(
      String id) async {
    final list = await listCandidates();
    final match = list.where((c) => c.id == id).firstOrNull;
    if (match == null) return null;
    return (discipline: match.discipline, coefficients: Map.of(match.coefficients));
  }

  // ── Génération d'ID unique ────────────────────────────────────────────────

  static String generateId() {
    final now = DateTime.now();
    return 'simu_${now.millisecondsSinceEpoch}';
  }
}
