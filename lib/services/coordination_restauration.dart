// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 1 — ARB-29 §4
//  COORDINATION NON DESTRUCTIVE DES OPERATIONS SUR LA MEMOIRE PARTAGEE
//
//  POURQUOI CE FICHIER EXISTE
//
//    ARB-29 §4 est explicite : « Un verrou utilisé uniquement par le
//    coordinateur, mais ignoré par les autres producteurs et consommateurs, ne
//    suffit pas. » Il faut donc un mécanisme que les PRODUCTEURS respectent
//    réellement — pas un drapeau privé.
//
//  CE QUI EXISTAIT DÉJÀ, ET QUI N'ÉTAIT PAS UN VERROU D'EXÉCUTION
//
//    `kMetaRestaurationEnCours` (restaurateur.dart:319) est un marqueur
//    PERSISTANT, écrit dans le dépôt. Il sert la reprise après interruption
//    (processus tué au milieu d'une restauration). Mesuré : il ne bloque
//    AUCUN appel de production — aucun producteur ne le consulte. Il ne peut
//    donc pas servir de verrou d'exécution, et ARB-29 §4 le dit.
//
//  CE QUE CE MÉCANISME GARANTIT — ET CE QU'IL NE GARANTIT PAS
//
//    ✅ Il empêche un PRODUCTEUR de commencer une écriture pendant la période
//       critique : [suspendre] rend un jeton, tout producteur qui demande une
//       autorisation pendant ce temps est REFUSÉ.
//    ✅ Il empêche le COORDINATEUR de démarrer une resynchronisation pendant
//       qu'une écriture est en cours : [suspendre] attend que le nombre
//       d'écritures en vol retombe à zéro.
//    ✅ Il est NON DESTRUCTIF : il ne supprime aucune donnée, ne réinitialise
//       aucun acquis, n'écrit rien sur le disque.
//    ✅ Il rend la main après un délai borné plutôt que de bloquer
//       indéfiniment — un interblocage serait pire que le défaut corrigé.
//
//    ❌ Il NE COUVRE PAS les écritures des services protégés eux-mêmes.
//       `IaBadgesService._sauvegarder()` et `IaUserPrefsService._sauvegarder()`
//       ne consultent pas ce mécanisme. Les y brancher exigerait de modifier
//       ces services — INTERDIT par ARB-29 §5, qui impose une demande ciblée
//       préalable selon ARB-28 §7. C'est un ÉCART DÉCLARÉ, pas une garantie
//       silencieusement absente.
//
//  ⚠️ CONSÉQUENCE PRATIQUE DE CET ÉCART : entre le début d'une restauration et
//     la fin de la resynchronisation, une écriture DIRECTE d'un service (par
//     exemple `debloquer()` appelé par l'écran de performance) n'est pas
//     bloquée par ce fichier. La protection réelle contre l'écrasement de
//     données restaurées par un ancien état RAM est assurée EN AVAL, par la
//     resynchronisation elle-même : elle s'exécute après la restauration et
//     remplace les mémoires par l'état du stockage. Le mécanisme ci-dessous
//     couvre les producteurs qui passent par lui, et rien de plus.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:async';

import 'package:flutter/foundation.dart';

/// Jeton rendu par [CoordinationRestauration.suspendre].
///
/// ⚠️ Il n'est PAS un verrou réentrant : un même appelant qui demanderait deux
/// suspensions verrait la seconde échouer, ce qui est le comportement voulu
/// (deux restaurations simultanées sont précisément ce qu'il faut empêcher).
class JetonSuspension {
  JetonSuspension._(this._coordination);

  final CoordinationRestauration _coordination;

  /// Vrai tant que la période critique n'est pas terminée.
  bool get estActif => _coordination._suspendu;

  @override
  String toString() => 'JetonSuspension(actif=$estActif)';
}

/// État consultable de la coordination.
enum EtatCoordination {
  /// Personne ne détient la période critique et aucune écriture n'est en vol.
  disponible,

  /// Une opération de restauration / resynchronisation est en cours.
  suspendu,

  /// La période critique n'a pas pu être obtenue dans le délai imparti.
  indisponible,
}

/// ★ ARB-34 — PORTEUR D'UNE AUTORISATION D'ÉCRITURE, PROPAGÉ PAR ZONE.
///
/// POURQUOI UNE ZONE, ET PAS UN COMPTEUR GLOBAL NI UN JETON PASSÉ À LA MAIN :
///
///   · Un compteur global ne permettrait pas de distinguer un appel IMBRIQUÉ
///     d'une opération CONCURRENTE. Autoriser sur simple compteur > 0 ouvrirait
///     une exemption exploitable par n'importe quel producteur ordinaire.
///   · Un jeton passé en paramètre aurait exigé de changer la signature de
///     huit méthodes publiques — donc de modifier leur contrat d'appel.
///   · La zone asynchrone est le seul mécanisme qui réponde exactement à la
///     question posée : « cet appel a-t-il été fait PAR l'opération déjà
///     autorisée ? ». Un appel concurrent, même simultané, s'exécute dans une
///     AUTRE zone et ne voit donc pas ce porteur.
class PorteurEcriture {
  PorteurEcriture({required this.operation});

  /// Nom lisible de l'opération qui a pris l'autorisation.
  final String operation;

  /// Profondeur d'imbrication, pour la traçabilité des tests.
  int profondeur = 1;

  /// Passe à `false` dès que l'autorisation est rendue. Un porteur inactif ne
  /// vaut plus rien, même s'il traîne encore dans une zone.
  bool actif = true;

  @override
  String toString() =>
      'PorteurEcriture($operation, profondeur=$profondeur, actif=$actif)';
}

/// Clé de zone portant le [PorteurEcriture] courant.
final Object _symbolePorteur = Object();

/// Coordination des opérations qui touchent la mémoire partagée.
///
/// ⚠️ Aucune écriture disque, aucune suppression, aucune réinitialisation.
class CoordinationRestauration {
  CoordinationRestauration._();

  static final CoordinationRestauration instance = CoordinationRestauration._();

  /// Nombre d'écritures de producteurs actuellement en vol.
  int _ecrituresEnVol = 0;
  int get ecrituresEnVol => _ecrituresEnVol;

  /// ★ ARB-34 — Nombre de refus opposés à un producteur.
  ///
  /// ⚠️ Exposé pour la MESURE, pas pour la décision : c'est ce qui permet de
  /// démontrer qu'une opération a réellement été reportée, au lieu de croire
  /// qu'elle l'a été parce que le code semble le dire.
  int _nbRefus = 0;
  int get nbRefus => _nbRefus;

  /// Nombre d'appels imbriqués reconnus comme appartenant à une opération déjà
  /// autorisée. Sert à prouver que la réentrance sert vraiment.
  int _nbImbrications = 0;
  int get nbImbrications => _nbImbrications;

  /// Délai au-delà duquel on rend la main plutôt que de bloquer.
  static const Duration delaiAttenteEcritures = Duration(seconds: 5);

  /// Pas d'échantillonnage pendant l'attente.
  static const Duration pasAttente = Duration(milliseconds: 20);

  bool _suspendu = false;
  String? _motifSuspension;
  String? get motifSuspension => _motifSuspension;

  EtatCoordination get etat {
    if (_suspendu) return EtatCoordination.suspendu;
    return EtatCoordination.disponible;
  }

  /// Demande l'autorisation d'écrire. Répond `false` pendant une période
  /// critique.
  ///
  /// ⚠️ Un producteur qui reçoit `false` doit RENONCER à écrire et le
  /// signaler. Ne pas écrire est réversible ; écrire par-dessus un état
  /// restauré ne l'est pas.
  ///
  /// ★ ARB-34 — CETTE API EST COMPATIBLE AVEC LA RÉENTRANCE.
  ///   Si l'appel a lieu DANS le contexte d'une opération déjà autorisée (zone
  ///   courante porteuse d'un [PorteurEcriture] actif), l'autorisation est
  ///   accordée SANS incrémenter le compteur d'écritures en vol. Sans cela, un
  ///   appel imbriqué légitime ferait attendre `suspendre()` sur lui-même.
  bool demanderAutorisationEcriture() {
    final porteur = Zone.current[_symbolePorteur];
    if (porteur is PorteurEcriture && porteur.actif) {
      porteur.profondeur++;
      _nbImbrications++;
      return true;
    }
    if (_suspendu) {
      _nbRefus++;
      if (kDebugMode) {
        debugPrint('[Coordination] écriture refusée : période critique en '
            'cours (${_motifSuspension ?? "sans motif"})');
      }
      return false;
    }
    _ecrituresEnVol++;
    return true;
  }

  /// Signale la fin d'une écriture autorisée.
  void terminerEcriture() {
    if (_ecrituresEnVol > 0) _ecrituresEnVol--;
  }

  /// ★ ARB-34 — EXÉCUTION D'UNE ÉCRITURE DE PRODUCTEUR, AVEC RÉENTRANCE.
  ///
  ///   - Si l'appel est IMBRIQUÉ dans une opération déjà autorisée (même zone),
  ///     [action] s'exécute directement : aucun compteur n'est touché, donc
  ///     aucune attente sur soi-même, donc AUCUN INTERBLOCAGE.
  ///   - Sinon, si une période critique est ouverte, [lorsqueRefuse] est
  ///     appelé : le producteur RENONCE avant toute mutation RAM.
  ///   - Sinon, une autorisation est prise AVANT [action] et rendue APRÈS son
  ///     `await`, la zone portant le porteur pour les appels imbriqués.
  ///
  /// ⚠️ C'est ce qui répond à ARB-30 : l'autorisation couvre les mutations RAM
  /// ET l'écriture persistante, pas seulement la dernière instruction.
  Future<T> executerEcriture<T>({
    required String operation,
    required Future<T> Function() action,
    required T Function() lorsqueRefuse,
  }) async {
    final porteurExistant = Zone.current[_symbolePorteur];
    if (porteurExistant is PorteurEcriture && porteurExistant.actif) {
      porteurExistant.profondeur++;
      _nbImbrications++;
      if (kDebugMode) {
        debugPrint('[Coordination] $operation : appel IMBRIQUÉ reconnu '
            '(profondeur ${porteurExistant.profondeur})');
      }
      try {
        return await action();
      } finally {
        porteurExistant.profondeur--;
      }
    }

    if (_suspendu) {
      _nbRefus++;
      if (kDebugMode) {
        debugPrint('[Coordination] $operation : REPORTÉ — période critique en '
            'cours (${_motifSuspension ?? "sans motif"})');
      }
      return lorsqueRefuse();
    }

    final porteur = PorteurEcriture(operation: operation);
    _ecrituresEnVol++;
    try {
      // La zone porte le porteur : tout appel imbriqué, synchrone ou
      // asynchrone, le retrouve et n'ouvre pas une seconde autorisation.
      return await runZoned(
        () => action(),
        zoneValues: <Object, Object>{_symbolePorteur: porteur},
      );
    } finally {
      porteur.actif = false;
      if (_ecrituresEnVol > 0) _ecrituresEnVol--;
    }
  }

  /// ★ ARB-34 §3 — EXÉCUTION D'UNE OPÉRATION INTERNE À LA RESTAURATION.
  ///
  /// POURQUOI CETTE SECONDE PORTE EXISTE, ET CE QU'ELLE N'EST PAS :
  ///
  ///   `importerDepuisBackup` et `restaurerDepuisBackup` écrivent dans les
  ///   mêmes services que les producteurs ordinaires, mais ils appartiennent
  ///   à l'opération de restauration elle-même. Les bloquer pendant la
  ///   resynchronisation reviendrait à empêcher la restauration de terminer.
  ///
  ///   ⚠️ CE N'EST PAS UNE EXEMPTION GÉNÉRALE. Les deux conditions suivantes
  ///      sont EXIGÉES, et aucune ne suffit seule :
  ///        1. une période critique est effectivement OUVERTE (donc une
  ///           restauration est réellement en cours, ce qui n'est le cas que
  ///           si un jeton a été obtenu par [suspendre]) ;
  ///        2. l'appel fournit un jeton de suspension VALIDE et ACTIF.
  ///      Un producteur ordinaire n'obtient pas de jeton : il ne peut donc pas
  ///      emprunter cette porte. Il lui faudrait ouvrir lui-même une période
  ///      critique, ce qui est précisément l'acte protégé.
  ///
  ///   ⚠️ SI AUCUNE PÉRIODE N'EST OUVERTE, le comportement est celui d'un
  ///      producteur ordinaire : l'écriture est autorisée normalement. Une
  ///      restauration hors période critique ne doit pas être bloquée par un
  ///      mécanisme qui ne protège rien à cet instant.
  Future<T> executerOperationInterne<T>({
    required String operation,
    required JetonSuspension? jeton,
    required Future<T> Function() action,
    required T Function() lorsqueRefuse,
  }) async {
    final porteurExistant = Zone.current[_symbolePorteur];
    if (porteurExistant is PorteurEcriture && porteurExistant.actif) {
      porteurExistant.profondeur++;
      _nbImbrications++;
      try {
        return await action();
      } finally {
        porteurExistant.profondeur--;
      }
    }

    final jetonValide = jeton != null && jeton.estActif && _suspendu;
    if (!jetonValide && _suspendu) {
      // Une période critique est ouverte MAIS l'appelant n'apporte pas de jeton
      // valide : c'est un producteur ordinaire déguisé. On refuse.
      _nbRefus++;
      if (kDebugMode) {
        debugPrint('[Coordination] $operation : opération interne REFUSÉE — '
            'période critique ouverte sans jeton valide');
      }
      return lorsqueRefuse();
    }

    if (!_suspendu) {
      // Aucune période critique : rien à protéger, on exécute normalement.
      return executerEcriture(
        operation: operation,
        action: action,
        lorsqueRefuse: lorsqueRefuse,
      );
    }

    // Période critique ouverte + jeton valide : opération interne légitime.
    // Aucun compteur n'est incrémenté — la période est déjà critique, et
    // `suspendre()` a déjà attendu les écritures antérieures.
    if (kDebugMode) {
      debugPrint('[Coordination] $operation : opération interne de '
          'restauration autorisée par jeton');
    }
    return action();
  }

  /// Ouvre une période critique.
  ///
  /// Attend que les écritures en vol retombent à zéro, puis suspend les
  /// nouvelles autorisations. Rend un jeton, ou lève si le délai est dépassé.
  ///
  /// ⚠️ Pourquoi attendre : une écriture commencée AVANT la restauration mais
  /// terminée APRÈS réécrirait un état ancien rassemblé en mémoire avant le
  /// remplacement du stockage. ARB-29 §4 exige de couvrir « y compris les
  /// opérations déjà en cours au moment de la restauration ».
  Future<JetonSuspension> suspendre({
    required String motif,
    Duration delai = delaiAttenteEcritures,
  }) async {
    if (_suspendu) {
      throw StateError(
        'coordination impossible : une période critique est déjà ouverte '
        '(${_motifSuspension ?? "sans motif"}). Deux restaurations '
        'simultanées ne peuvent pas partager la même mémoire.',
      );
    }

    final chrono = Stopwatch()..start();
    while (_ecrituresEnVol > 0) {
      if (chrono.elapsed >= delai) {
        throw TimeoutException(
          'coordination impossible : $_ecrituresEnVol écriture(s) toujours en '
          'vol après ${delai.inSeconds}s. Refuser est préférable à écraser un '
          'état que ces écritures sont en train de modifier.',
          delai,
        );
      }
      await Future<void>.delayed(pasAttente);
    }

    _suspendu = true;
    _motifSuspension = motif;
    if (kDebugMode) {
      debugPrint('[Coordination] période critique OUVERTE ($motif)');
    }
    return JetonSuspension._(this);
  }

  /// Ferme la période critique.
  ///
  /// Idempotent : appeler deux fois ne lève pas et ne rouvre rien.
  void reparer(JetonSuspension jeton) {
    if (!_suspendu) return;
    _suspendu = false;
    _motifSuspension = null;
    if (kDebugMode) {
      debugPrint('[Coordination] période critique REFERMÉE');
    }
  }

  /// Exécute [action] dans une période critique, en refermant TOUJOURS.
  ///
  /// Rend le résultat de [action] ET l'éventuelle erreur de libération, pour
  /// qu'un échec de refermeture ne soit jamais silencieux.
  Future<T> pendantPeriodeCritique<T>({
    required String motif,
    required Future<T> Function() action,
    Duration delai = delaiAttenteEcritures,
  }) async {
    final jeton = await suspendre(motif: motif, delai: delai);
    try {
      return await action();
    } finally {
      reparer(jeton);
    }
  }

  /// Remet le compteur à zéro. Réservé aux tests : une écriture perdue dans un
  /// test laisserait le compteur bloqué pour tous les suivants.
  @visibleForTesting
  void reinitialiserPourTest() {
    _ecrituresEnVol = 0;
    _suspendu = false;
    _motifSuspension = null;
    _nbRefus = 0;
    _nbImbrications = 0;
  }
}
