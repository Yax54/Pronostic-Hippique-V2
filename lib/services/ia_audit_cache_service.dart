// ★ v10.32 — Cache léger pour l'Audit IA
// SharedPreferences key : "ia_audit_cache_v1"
// Lecture seule : aucune modification de poids, aucun apprentissage.

import 'dart:convert';
import 'package:flutter/foundation.dart' show kDebugMode, debugPrint;
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/elo_empreinte.dart' show empreinte64Brut;
import 'ia_memory_models.dart' show IaPronostic, ScoresCriteres;
import '../services/prefs_coherence.dart';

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

  /// ★ MANDAT 23/12 — ÉCRITURE PAR CHAMP, JAMAIS D'EFFACEMENT PARTIEL.
  ///
  /// DÉFAUT MESURÉ AVANT (les quatre onglets d'audit : 19 Critères, Morts,
  /// Corrélations, Discipline) :
  ///   chaque onglet faisait un `read-modify-write` :
  ///       final cacheActuel = await lireCacheCompatible(nb, identite);
  ///       await writeCache(... auditUtiliteGlobal: cacheActuel?[..], ...)
  ///   Or `lireCacheCompatible` rend `null` dès que l'EMPREINTE change — et
  ///   elle change à chaque nouveau résultat officiel ou score recalculé.
  ///   Les TROIS champs des autres onglets étaient donc réécrits à `null` :
  ///   ouvrir « Morts » après un résultat effaçait le cache des 19 Critères,
  ///   des Corrélations et de la Discipline. Rouvrir le premier onglet
  ///   relançait un recalcul complet (et effaçait celui des autres, à tour de
  ///   rôle) : le cache n'atteignait JAMAIS l'état « quatre onglets remplis »
  ///   après une actualisation, quel que soit l'ordre d'ouverture.
  ///
  /// DÉSORMAIS : un onglet n'écrit QUE son propre champ. `writeCache` ne
  /// remplace un champ que s'il reçoit une valeur non nulle ; il ne touche
  /// jamais aux champs qu'il ne reçoit pas. L'identité (effectif + empreinte)
  /// est réglée au niveau du DOCUMENT : si l'empreinte du cache a changé, tous
  /// les anciens champs sont réputés périmés et remis à `null` — pour que la
  /// lecture d'un champ d'un autre onglet ne présente jamais, comme valide, un
  /// résultat calculé sur une cohorte différente. C'est la correction, et non
  /// un affaiblissement : l'ancienne garde d'identité reste entière.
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

    // ── Fusion réglée par l'identité du document ───────────────────────────
    final cacheExistant = await readCache();
    if (empreinteCohorte != null &&
        cacheExistant != null &&
        cacheExistant['empreinteCohorte'] == empreinteCohorte &&
        cacheExistant['nbPronosticsAvecResultat'] == nbPronosticsAvecResultat) {
      for (final String champ in <String>[
        'auditUtiliteGlobal',
        'auditCriteresVivants',
        'auditCorrelations',
        'auditParDiscipline',
      ]) {
        if (data[champ] == null) data[champ] = cacheExistant[champ];
      }
    }
    // Identité nouvelle ou absente : rien n'est repris de l'ancien document.

    data['updatedAt'] = DateTime.now().toIso8601String();
    data['nbPronosticsAvecResultat'] = nbPronosticsAvecResultat;
    data['empreinteCohorte'] = empreinteCohorte;
    // Chaque champ n'est remplacé que par une valeur RÉELLE.
    if (auditUtiliteGlobal != null)    data['auditUtiliteGlobal']    = auditUtiliteGlobal;
    if (auditCriteresVivants != null)  data['auditCriteresVivants']  = auditCriteresVivants;
    if (auditCorrelations != null)     data['auditCorrelations']     = auditCorrelations;
    if (auditParDiscipline != null)    data['auditParDiscipline']    = auditParDiscipline;
    // ★ AUDIT 24/12 — CORRECTION n°(résidu L176) : LE BOOLÉEN D'ÉCRITURE EST LU.
    //
    //   ── LE DÉFAUT MESURÉ ────────────────────────────────────────────────
    //   `await prefs.setString(_key, jsonEncode(data));` jetait le booléen
    //   rendu par le magasin. Sur un refus (`false`, SANS exception), le champ
    //   de l'onglet venait d'être calculé (recalcul complet) et aucun signal
    //   n'était émis : l'écran d'audit affichait un résultat comme mis en
    //   cache alors que RIEN n'était écrit, et le prochain affichage
    //   relançait le même recalcul — sans que rien ne le signale.
    //
    //   ── LE CORRECTIF ────────────────────────────────────────────────────
    //   Même mécanisme que l'invalidation (compteur + dernière erreur), aucune
    //   nouvelle écriture, aucune donnée financière en jeu : le cache d'audit
    //   n'est qu'une performance. Le refus est COMPTÉ et JOURNALISÉ.
    final bool ok = await PrefsCoherence.instance.ecrire(() => prefs.setString(_key, jsonEncode(data)));
    if (!ok) {
      _nbRefusEcriture++;
      _derniereErreurEcriture = StateError(
          'cache d\'audit NON écrit ($_key) — le résultat affiché ne sera pas '
          'relu : le prochain affichage recalculera l\'onglet');
      if (kDebugMode) debugPrint('[AuditCache] ⚠️ $_derniereErreurEcriture');
      return;
    }
    _derniereErreurEcriture = null;
  }

  /// Nombre de refus d'écriture du cache d'audit (diagnostic).
  int _nbRefusEcriture = 0;
  int get nbRefusEcriture => _nbRefusEcriture;

  /// Dernière erreur d'écriture du cache d'audit, ou `null`.
  Object? _derniereErreurEcriture;
  Object? get derniereErreurEcriture => _derniereErreurEcriture;

  // ── Invalidation ─────────────────────────────────────────────────────────

  /// Appelé depuis ia_memory_service.dart quand de nouveaux résultats réels
  /// sont ajoutés. Invalide le cache sans recalcul immédiat.
  /// ★ AUDIT 24/12 — CORRECTION (risque n°71) : LE BOOLÉEN DU RETRAIT EST LU.
  ///
  ///   ── CONSTAT DE LA CONTRE-ÉPREUVE ────────────────────────────────────
  ///   `prefs.remove(_key)` jetait son booléen. Sur refus (false, SANS
  ///   exception), le cache restait sur le disque avec l'ANCIENNE empreinte.
  ///
  ///   ── CONSÉQUENCE FONCTIONNELLE RÉELLE : AUCUNE ───────────────────────
  ///   Toute lecture passe par `lireCacheCompatible`, qui exige
  ///   `cache['empreinteCohorte'] == empreinte` ET le même effectif : un
  ///   cache d'une autre cohorte est REFUSÉ (donc recalculé). Un cache qui
  ///   survit à un `invalidate()` ne peut être réutilisé que si son empreinte
  ///   est identique — c'est-à-dire si le contenu est identique, cas où il est
  ///   légitime. Le cache d'audit n'est qu'une performance : aucune décision
  ///   financière, aucune donnée utilisateur n'en dépend.
  ///
  ///   Le refus est néanmoins COMPTÉ et journalisé : l'échec n'est plus muet,
  ///   sans introduire aucune nouvelle écriture.
  int _nbRefusInvalidation = 0;
  int get nbRefusInvalidation => _nbRefusInvalidation;

  Object? _derniereErreurInvalidation;
  Object? get derniereErreurInvalidation => _derniereErreurInvalidation;

  Future<void> invalidate() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final bool ok = await PrefsCoherence.instance.ecrire(() => prefs.remove(_key));
      if (!ok) {
        _nbRefusInvalidation++;
        _derniereErreurInvalidation = StateError(
            'invalidation du cache d\'audit NON prise en compte ($_key) — '
            'le cache reste, mais son empreinte le rend inutilisable dès que '
            'la cohorte change');
        return;
      }
      _derniereErreurInvalidation = null;
    } catch (e) {
      _nbRefusInvalidation++;
      _derniereErreurInvalidation = e;
    }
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
