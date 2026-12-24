// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 2/3 — MÉMOIRE DURABLE D'IDEMPOTENCE DES GAINS TARDIFS
// ═══════════════════════════════════════════════════════════════════════════
//
//  ★ POURQUOI CE FICHIER N'EST PAS `alert_history_v1`
//
//  L'historique des alertes est TEMPORAIRE et PURGÉ. S'en servir comme unique
//  preuve qu'une notification a déjà été produite rendrait le doublon
//  inévitable dès la première purge — c'est-à-dire précisément ce que le
//  chantier interdit.
//
//  La preuve vit donc dans une clé DÉDIÉE et PERSISTANTE
//  (`gains_tardifs_notifies_v1`), qui survit :
//    • au redémarrage de l'application ;
//    • à l'export / import / restauration ;
//    • à la purge 24 h de `tracked_courses_v1` ;
//    • à la purge de l'historique des alertes ;
//    • à une nouvelle récupération du MÊME rapport officiel.
//
//  ★ TROIS FAMILLES DE MARQUEURS, JAMAIS CONFONDUES
//
//  DÉFAUT MESURÉ AVANT CORRECTION (commit `dcb4b49`, signalé puis corrigé ici) :
//  `ServiceGainsTardifs` utilisait UN SEUL marqueur (`ge1:`) pour deux
//  responsabilités différentes — « écriture faite » ET « ticket traité ». Comme
//  `ticketsARattraper()` écarte tout ticket dont `etatGain != null`, un ticket
//  dont l'écriture avait réussi mais dont la NOTIFICATION avait échoué (ou
//  avait été refusée parce que les notifications étaient désactivées) sortait
//  DÉFINITIVEMENT des candidats. La notification attendue disparaissait pour
//  toujours. C'est le défaut que les préfixes ci-dessous rendent impossible.
//
//    `ge1:<id>`  écriture du résultat officiel CONFIRMÉE sur le disque.
//    `gt1:<id>`  notification de remontée tardive ÉMISE ET CONFIRMÉE.
//    `gd1:<id>`  décision Accepter/Refuser CONFIRMÉE (audit ; la vérité
//                financière reste le champ `decisionGainPmu` du ticket).
//
//  ⚠️ UN SEUL PREFIXE PAR RESPONSABILITÉ. Un marqueur ne peut donc plus
//     servir de preuve pour une autre étape : « écriture faite » n'implique
//     jamais « notification faite », et inversement.
//
//  ⚠️ CETTE CLÉ N'EST **PAS** UNE DONNÉE FINANCIÈRE. Elle ne porte aucun
//     montant et aucun verdict. La perdre ne fausserait aucun calcul — elle ne
//     provoquerait qu'un doublon visuel ou une reprise. C'est pourquoi une
//     lecture illisible rend une carte VIDE plutôt qu'une exception : une
//     donnée de confort corrompue ne doit pas bloquer l'application,
//     contrairement à une donnée financière.
//
//  ⚠️ ELLE N'EST PAS NON PLUS LA SOURCE DE VÉRITÉ DES DÉCISIONS EN ATTENTE.
//     Une décision en attente se déduit du TICKET PERSISTÉ
//     (`montantOfficielPmu != null && decisionGainPmu == null`), donc elle
//     survit à la perte de cette clé. Le marqueur `gd1:` n'est qu'un témoin
//     d'audit : sa disparition ne rouvre jamais une décision déjà tranchée.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:shared_preferences/shared_preferences.dart';
import '../services/prefs_coherence.dart';

/// Clé `SharedPreferences` de la mémoire d'idempotence.
///
/// ⚠️ Elle est déclarée ICI et NULLE PART AILLEURS. Deux déclarations d'une
///    même clé rendraient possible une divergence silencieuse entre deux
///    écritures — le défaut classique qui produit des doublons.
const String kClePrefsGainsTardifsNotifies = 'gains_tardifs_notifies_v1';

/// Mémoire durable : quels tickets ont DÉJÀ franchi quelle étape, et quand.
class MemoireGainsTardifsNotifies {
  static const String clePrefs = kClePrefsGainsTardifsNotifies;

  final SharedPreferences _prefs;

  MemoireGainsTardifsNotifies(this._prefs);

  static Future<MemoireGainsTardifsNotifies> ouvrir() async =>
      MemoireGainsTardifsNotifies(await SharedPreferences.getInstance());

  // ── ★ TG86-c (audit 23/12) — COHÉRENCE APRÈS REFUS DU MAGASIN ───────────
  //
  //  DÉFAUT MESURÉ : `marquer()` rendait `false` quand le magasin refusait
  //  l'écriture, mais l'appelant ne conservait AUCUNE trace du marqueur. Le
  //  disque — donc `dejaMarque()` — restait alors en arrière. Or
  //  `dejaMarque()` est la SEULE porte d'entrée de l'idempotence : le ticket
  //  dont la notification venait d'être ÉMISE (et dont le marqueur n'avait pas
  //  pu être écrit) restait « non marqué ». Un simple compteur n'aurait rien
  //  changé : l'application aurait continué d'exploiter un état périmé.
  //
  //  CORRECTIF : superposition RAM. Un marqueur dont l'écriture a été REFUSÉE
  //  est retenu ICI, et `dejaMarque()`/`lireTout()` le voient — la RAM, plus
  //  récente, l'emporte sur le disque périmé, exactement comme pour les
  //  mouvements de cotes (`_clesMouvementsNonPersistees`) et la liste de
  //  surveillance ELO (`_listeNonPersistee`).
  //
  //  ⚠️ CE N'EST PAS UNE DONNÉE FINANCIÈRE : le marqueur ne porte aucun montant
  //     et aucun verdict (voir l'en-tête du fichier). Sa perte ne fausse aucun
  //     calcul ; en revanche sa NON-VUE provoquait un doublon de notification.
  final Map<String, String> _marqueursNonPersistes = <String, String>{};

  /// Vrai si au moins un marqueur n'a pas pu être écrit sur le support.
  bool get marqueursNonPersistes => _marqueursNonPersistes.isNotEmpty;

  /// Clés dont le marqueur existe en RAM mais PAS sur le disque.
  Set<String> get clesNonPersistees =>
      Set<String>.unmodifiable(_marqueursNonPersistes.keys);

  /// Nombre de refus d'écriture essuyés (diagnostic seul, jamais une décision).
  int nbRefuseesStockage = 0;

  /// Dernier refus d'écriture, ou `null` après un succès complet.
  String? derniereErreurEcriture;

  /// Oublie les marqueurs non persistés (vidage de cache / reset complet).
  void viderMarqueursNonPersistes() {
    _marqueursNonPersistes.clear();
    derniereErreurEcriture = null;
  }

  /// Une clé d'idempotence a-t-elle déjà été posée ?
  ///
  /// ⚠️ La clé testée est TOUJOURS une clé construite par
  ///    `cleIdempotenceEcriture` / `cleIdempotenceNotification` /
  ///    `cleIdempotenceDecision` — jamais l'identifiant brut. Les trois
  ///    familles ne peuvent donc pas se confondre.
  ///
  /// ★ TG86-c : la superposition RAM est consultée AVANT le disque. Un
  ///   marqueur dont l'écriture a été refusée reste donc VU — sans quoi
  ///   l'application réémettrait une notification déjà émise.
  bool dejaMarque(String cleIdempotence) =>
      _marqueursNonPersistes.containsKey(cleIdempotence) ||
      lireTout().containsKey(cleIdempotence);

  /// Compatibilité ascendante : ancien nom, même sémantique.
  bool dejaNotifie(String cleIdempotence) => dejaMarque(cleIdempotence);

  /// Tous les marqueurs connus : clé d'idempotence → horodatage ISO-8601.
  ///
  /// ★ TG86-c : le disque est complété (jamais écrasé) par la superposition
  ///   RAM, qui est la plus récente.
  Map<String, String> lireTout() {
    final Map<String, String> disque;
    try {
      disque = _lireDisque();
    } catch (_) {
      // Un disque illisible ne doit pas faire disparaître la RAM.
      return Map<String, String>.of(_marqueursNonPersistes);
    }
    if (_marqueursNonPersistes.isEmpty) return disque;
    return <String, String>{...disque, ..._marqueursNonPersistes};
  }

  /// Lecture BRUTE du support, sans superposition.
  Map<String, String> _lireDisque() {
    final brut = _prefs.getString(clePrefs);
    if (brut == null || brut.isEmpty) return <String, String>{};
    try {
      final decode = jsonDecode(brut);
      if (decode is! Map) return <String, String>{};
      final out = <String, String>{};
      decode.forEach((k, v) {
        if (k is! String) return;
        // La valeur est un horodatage d'audit ; une valeur d'un autre type est
        // ignorée plutôt que convertie : on ne fabrique pas une date.
        if (v is String) out[k] = v;
      });
      return out;
    } catch (_) {
      return <String, String>{};
    }
  }

  /// Marque UNE clé comme franchie. Rend `true` seulement si l'écriture a été
  /// acceptée par le support ET relue.
  ///
  /// ⚠️ LE RÉSULTAT EST RENDU, JAMAIS IGNORÉ. Un appelant qui marquerait sans
  ///    vérifier pourrait croire à une idempotence qui n'est pas persistée, et
  ///    produire un doublon au prochain cycle.
  ///
  /// ★ TG86-c — EN CAS DE REFUS, LE MARQUEUR RESTE VU (superposition RAM) :
  ///   l'application ne réémet donc PAS une notification déjà émise, alors que
  ///   le disque est en retard. Le `false` rendu dit seulement « ce n'est pas
  ///   sur le disque » — pas « ce n'est pas arrivé ».
  Future<bool> marquer(String cleIdempotence, {DateTime? quand}) async {
    final String horodatage = (quand ?? DateTime.now()).toIso8601String();
    var tout = lireTout();
    // Réécriture de la MÊME clé : on rafraîchit l'horodatage sans créer
    // d'entrée supplémentaire (aucune accumulation illimitée par ticket).
    tout[cleIdempotence] = horodatage;
    try {
      final encode = <String, dynamic>{...tout};
      final ok = await PrefsCoherence.instance.ecrire(() => _prefs.setString(clePrefs, jsonEncode(encode)));
      if (!ok) {
        _enregistrerRefus(cleIdempotence, horodatage);
        return false;
      }
      // Confirmation par RELECTURE du DISQUE seul (jamais de la superposition,
      // qui rendrait la confirmation triviale).
      await PrefsCoherence.instance.reload();
      if (!_lireDisque().containsKey(cleIdempotence)) {
        _enregistrerRefus(cleIdempotence, horodatage);
        return false;
      }
      // Succès : tout ce que le disque porte désormais sort de la superposition.
      _purgerSuperpositionConfirmee();
      return true;
    } catch (_) {
      _enregistrerRefus(cleIdempotence, horodatage);
      return false;
    }
  }

  /// Efface UN marqueur. N'est utilisé que pour annuler un marqueur dont la
  /// contrepartie n'a pas eu lieu — jamais pour « réessayer au hasard ».
  ///
  /// ★ TG86-c : l'effacement est lui aussi SUPERPOSÉ. Un effacement refusé par
  ///   le magasin ne doit pas laisser `dejaMarque()` répondre `true` — sinon une
  ///   notification annulée resterait considérée comme émise.
  Future<bool> effacer(String cleIdempotence) async {
    final tout = lireTout();
    if (!tout.containsKey(cleIdempotence)) return true;
    tout.remove(cleIdempotence);
    try {
      final ok =
          await PrefsCoherence.instance.ecrire(() => _prefs.setString(clePrefs, jsonEncode(<String, dynamic>{...tout})));
      if (!ok) {
        _enregistrerRefusEffacement(cleIdempotence);
        return false;
      }
      await PrefsCoherence.instance.reload();
      if (_lireDisque().containsKey(cleIdempotence)) {
        _enregistrerRefusEffacement(cleIdempotence);
        return false;
      }
      _marqueursNonPersistes.remove(cleIdempotence);
      _purgerSuperpositionConfirmee();
      derniereErreurEcriture = null;
      return true;
    } catch (_) {
      _enregistrerRefusEffacement(cleIdempotence);
      return false;
    }
  }

  // ── Interne : tenue de la superposition et du diagnostic ──────────────────

  void _enregistrerRefus(String cleIdempotence, String horodatage) {
    nbRefuseesStockage++;
    _marqueursNonPersistes[cleIdempotence] = horodatage;
    derniereErreurEcriture =
        'marqueur « $cleIdempotence » NON écrit sur le support ($clePrefs) : '
        'l\'idempotence repose sur la RAM jusqu\'à la prochaine écriture '
        'acceptée — aucune notification ne sera réémise pour autant';
    debugPrint('[GainsTardifs] ⚠️ $derniereErreurEcriture');
  }

  void _enregistrerRefusEffacement(String cleIdempotence) {
    nbRefuseesStockage++;
    // L'effacement est refusé : le marqueur est considéré EFFACÉ en RAM, car
    // c'est l'intention de l'appelant (annuler une contrepartie inexistante).
    _marqueursNonPersistes.remove(cleIdempotence);
    derniereErreurEcriture =
        'effacement du marqueur « $cleIdempotence » NON écrit sur le support '
        '($clePrefs) : le disque le porte encore, la RAM fait foi';
    debugPrint('[GainsTardifs] ⚠️ $derniereErreurEcriture');
  }

  void _purgerSuperpositionConfirmee() {
    if (_marqueursNonPersistes.isEmpty) {
      derniereErreurEcriture = null;
      return;
    }
    final disque = _lireDisque();
    _marqueursNonPersistes.removeWhere((k, _) => disque.containsKey(k));
    if (_marqueursNonPersistes.isEmpty) derniereErreurEcriture = null;
  }
}
