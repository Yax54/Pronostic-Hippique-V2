// ★ v10.32 — Cache léger pour l'Audit IA
// SharedPreferences key : "ia_audit_cache_v1"
// Lecture seule : aucune modification de poids, aucun apprentissage.

import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/elo_empreinte.dart' show empreinte64Brut;
import 'ia_memory_models.dart' show IaPronostic, ScoresCriteres;

class IaAuditCacheService {
  static const String _key = 'ia_audit_cache_v1';

  // ── Modèle cache ──────────────────────────────────────────────────────────

  static Map<String, dynamic> _empty() => {
    'updatedAt': null,
    'nbPronosticsAvecResultat': 0,
    // ★ PC-15 / BL2-A18 — empreinte du CONTENU de la cohorte.
    'empreinteCohorte': null,
    'auditUtiliteGlobal': null,
    'auditCriteresVivants': null,
    'auditCorrelations': null,
    'auditParDiscipline': null,
  };

  // ── Lecture ───────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>?> readCache() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null) return null;
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  /// ★ PC-15 / BL2-A18 — LA VALIDITÉ EXIGE L'EMPREINTE DU CONTENU.
  ///
  /// AVANT : `cached == nbPronosticsAvecResultat`. Un même NOMBRE de
  /// pronostics ne garantit pas les mêmes DONNÉES : un résultat officiel
  /// corrigé, un score recalculé, une référence modifiée laissaient le cache
  /// « valide » et l'utilisateur voyait des statistiques périmées.
  ///
  /// Désormais : le nombre reste vérifié (test rapide et peu coûteux), MAIS
  /// l'empreinte du CONTENU de la cohorte est exigée aussi. Un cache écrit
  /// avant cette correction ne porte pas d'empreinte : il est traité comme
  /// INVALIDE et recalculé — jamais réutilisé sous une nouvelle identité.
  ///
  /// Le calcul de l'empreinte est délégué à [empreinteCohorte], qui réutilise
  /// `empreinte64Brut` (déterministe, sans `hashCode`).
  Future<bool> isCacheValid(
    int nbPronosticsAvecResultat, {
    String? empreinteCohorte,
  }) async {
    return (await lireCacheCompatible(
      nbPronosticsAvecResultat, empreinteCohorte,
    )) != null;
  }

  /// Le contenu rendu et son identité proviennent de la même lecture.
  Future<Map<String, dynamic>?> lireCacheCompatible(
      int effectif, String? empreinte) async {
    if (empreinte == null) return null;
    final cache = await readCache();
    if (cache == null ||
        cache['nbPronosticsAvecResultat'] != effectif ||
        cache['empreinteCohorte'] != empreinte) {
      return null;
    }
    return cache;
  }

  /// ★ PC-15 / BL2-A18 — EMPREINTE DÉTERMINISTE D'UNE COHORTE.
  ///
  /// Construite sur les SEULS éléments qui peuvent changer le résultat d'un
  /// audit : l'identité de la course, le résultat officiel conservé et les
  /// scores de critères (sous forme canonique, clés triées). Toute
  /// modification pertinente — résultat, score, référence — change
  /// l'empreinte, même à nombre de pronostics constant.
  ///
  /// ⚠️ Fonction PURE : aucune lecture d'état, aucune écriture, aucun
  ///    apprentissage. Ne peut pas lever.
  static String empreinteCohorte(List<dynamic> pronostics) {
    final List<String> lignes = <String>[];
    for (final dynamic p in pronostics) {
      final String cle = (p.courseKey as String?) ?? '';
      final String arrivee = (p.arriveeReelle as List?)?.join(',') ?? '';
      final Map<String, dynamic> scores = <String, dynamic>{};
      final dynamic sc = p.scoresCriteres;
      if (sc is Map) {
        final List<String> cles = sc.keys.map((k) => k.toString()).toList()
          ..sort();
        for (final String k in cles) {
          final dynamic v = sc[k];
          // Les vrais objets de production ont 19 champs, et non une
          // représentation textuelle spécifique à leurs valeurs.
          scores[k] = v is ScoresCriteres
              ? v.toJson().map((c, note) => MapEntry(c, note.toString()))
              : v.toString();
        }
      }
      lignes.add(jsonEncode(<Object?>[
        cle, arrivee, scores,
        if (p is IaPronostic) ...<Object?>[p.discipline, p.resultatsReels],
      ]));
    }
    lignes.sort();
    return empreinte64Brut('cohorte-v2|${jsonEncode(lignes)}');
  }

  // ── Écriture ──────────────────────────────────────────────────────────────

  Future<void> writeCache({
    required int nbPronosticsAvecResultat,
    String? empreinteCohorte,
    required dynamic auditUtiliteGlobal,
    required dynamic auditCriteresVivants,
    required dynamic auditCorrelations,
    required dynamic auditParDiscipline,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final data = _empty();
    data['updatedAt'] = DateTime.now().toIso8601String();
    data['nbPronosticsAvecResultat'] = nbPronosticsAvecResultat;
    data['empreinteCohorte'] = empreinteCohorte;
    data['auditUtiliteGlobal'] = auditUtiliteGlobal;
    data['auditCriteresVivants'] = auditCriteresVivants;
    data['auditCorrelations'] = auditCorrelations;
    data['auditParDiscipline'] = auditParDiscipline;
    await prefs.setString(_key, jsonEncode(data));
  }

  // ── Invalidation ─────────────────────────────────────────────────────────

  /// Appelé depuis ia_memory_service.dart quand de nouveaux résultats réels
  /// sont ajoutés. Invalide le cache sans recalcul immédiat.
  Future<void> invalidate() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }

  // ── Métadonnées ───────────────────────────────────────────────────────────

  Future<DateTime?> lastUpdated() async {
    final cache = await readCache();
    if (cache == null) return null;
    final s = cache['updatedAt'] as String?;
    if (s == null) return null;
    return DateTime.tryParse(s);
  }
}
