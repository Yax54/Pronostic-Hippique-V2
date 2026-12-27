// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 2 — §6 A30 : MUTUALISATION DU TRANSPORT « PROGRAMME »
//
//  ── LE DÉFAUT MESURÉ, AVANT CORRECTION ──────────────────────────────────
//
//  Deux sources de programme coexistent, l'une pour les écrans PMU
//  (`PmuProvider.loadProgramme` → `PmuApiService.fetchProgramme`, modèle
//  `PmuReunion`), l'autre pour les écrans de turf (`DataRefreshService` →
//  `ZoneTurfService.chargerProgramme`, modèle `ZtReunion`). Chacune émettait
//  SA requête HTTP vers le MÊME endpoint pour la MÊME date :
//
//      {base d'acquisition}/programme/{JJMMAAAA}?specialisation=INTERNET
//
//  ⚠️ L'URL LITTÉRALE N'EST PAS RECOPIÉE ICI : la garde structurelle U-1
//     (`test/data/connaissances/acquisition_pmu_test.dart`) impose qu'UNE
//     SEULE autorité d'URL existe dans `lib/` — `AcquisitionPmu.base`
//     (`lib/data/connaissances/_acquisition/acquisition_pmu.dart`). Ce module
//     ne construit AUCUNE URL : il reçoit l'URL déjà assemblée par ses deux
//     appelants et n'en fait que la mutualisation du transport. Recopier le
//     domaine ici, même en commentaire, ferait échouer cette garde (défaut
//     mesuré le 27/12/2026 : U-1 « 2 porteurs »).
//
//  MESURÉ (`test/bloc3_lot2_a30_mesure_http_programme_test.dart`, A30-3) :
//  au démarrage, `PmuProvider()` et `DataRefreshService.init()` partent en
//  parallèle et produisent **DEUX** requêtes identiques, à la même date, à
//  quelques centaines de millisecondes d'intervalle.
//
//  ── CE QUE CE MODULE FAIT, ET RIEN DE PLUS ───────────────────────────────
//
//  Il MUTUALISE LE TRANSPORT : deux demandes simultanées portant la MÊME URL
//  partagent la même requête en vol. La réponse HTTP est ensuite rendue à
//  CHAQUE appelant, qui la parse avec SON parseur et produit SON modèle.
//
//  ⇒ Les DEUX modèles (`PmuReunion` et `ZtReunion`) sont conservés : rien
//    n'est fusionné, aucun parseur n'est déplacé, aucun écran ne change.
//  ⇒ Aucune donnée n'est persistée : la table est vidée dès que la requête
//    se termine. Deux appels SÉQUENTIELS ne partagent donc rien — ce qui
//    préserve exactement le contrat mesuré M7-a (« deux cycles séquentiels =
//    deux interrogations de la source »).
//  ⇒ Aucune architecture de coordination n'est introduite : pas de stock, pas
//    de génération, pas de TTL — un simple partage de requête EN VOL, retiré
//    dans un `finally`.
//
//  ⚠️ PROTECTIONS : ce fichier ne touche AUCUN poids, AUCUN seuil, AUCUNE
//     formule, AUCUNE règle financière, AUCUNE règle de conservation ou de
//     purge, AUCUN mécanisme de score ou de critère.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:http/http.dart' as http;

/// Table des requêtes « programme » EN VOL, indexée par URL complète.
///
/// Elle ne contient QUE des requêtes en cours : l'entrée est retirée dans un
/// `finally`, donc une requête terminée n'est jamais réutilisée.
class ProgrammeBrutPmu {
  ProgrammeBrutPmu._();

  static final Map<String, Future<http.Response>> _enVol =
      <String, Future<http.Response>>{};

  /// Nombre de demandes réellement mutualisées (donc de requêtes ÉVITÉES).
  ///
  /// Compteur de mesure : il ne pilote aucune décision.
  static int _nbMutualisations = 0;
  static int get nbMutualisations => _nbMutualisations;

  @visibleForTesting
  static void reinitialiserCompteurPourTest() {
    _nbMutualisations = 0;
  }

  @visibleForTesting
  static int get nbRequetesEnVol => _enVol.length;

  /// Récupère le corps de la réponse « programme » d'une URL, en partageant la
  /// requête si la même URL est déjà en vol.
  ///
  /// Le `finally` retire l'entrée : la mutualisation est STRICTEMENT
  /// contemporaine à l'exécution de la requête.
  static Future<http.Response> get(
    String url, {
    required Map<String, String> headers,
    required Duration timeout,
    http.Client? client,
  }) {
    final Future<http.Response>? dejaEnVol = _enVol[url];
    if (dejaEnVol != null) {
      _nbMutualisations++;
      return dejaEnVol;
    }

    final Completer<http.Response> completer = Completer<http.Response>();
    final Future<http.Response> requete = completer.future;
    _enVol[url] = requete;

    Future<void> executer() async {
      try {
        // Sans client explicite, on passe par le `http.get` de haut niveau :
        // il honore le client injecté par `http.runWithClient` (harnais de
        // test) exactement comme le faisaient les deux appelants avant.
        final Future<http.Response> envoi = client != null
            ? client.get(Uri.parse(url), headers: headers)
            : http.get(Uri.parse(url), headers: headers);
        completer.complete(await envoi.timeout(timeout));
      } catch (e, p) {
        completer.completeError(e, p);
      } finally {
        // Retrait par IDENTITÉ : une requête plus récente sur la même URL
        // n'est jamais supprimée par le retrait d'une plus ancienne.
        if (identical(_enVol[url], requete)) {
          _enVol.remove(url);
        }
      }
    }

    executer();
    return requete;
  }
}
