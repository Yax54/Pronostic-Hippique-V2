// ══════════════════════════════════════════════════════════════════════════
// R21 §3/§5 — ACCÈS DART AU PROPRIÉTAIRE NATIF DE LA FILE DE NOTIFICATIONS
//
// POURQUOI CE FICHIER EXISTE
//   Défaut mesuré, décisif : l'API « legacy » de `shared_preferences` lit
//   `_preferenceCache` et JAMAIS le stockage natif.
//     shared_preferences-2.5.3/lib/src/shared_preferences_legacy.dart:130
//       String? getString(String key) => _preferenceCache[key] as String?;
//   La documentation du paquet l'écrit elle-même : « It is NOT guaranteed that
//   this cache and the device prefs will remain in sync ». Conséquence : une
//   écriture faite par le Workers Kotlin est INVISIBLE pour Dart tant qu'aucun
//   `reload()` n'a eu lieu. Un « lire → ajouter → réécrire » côté Dart
//   reconstruisait donc la file à partir d'un instantané périmé et écrasait
//   l'écriture native.
//
//   Un verrou Kotlin seul ne corrige PAS cela : il sérialise les écrivains,
//   il ne rafraîchit pas le cache Dart. Les deux corrections sont nécessaires.
//
// CE QUE CE FICHIER EST
//   Un client MINCE (aucune logique métier) du propriétaire natif
//   `FileNotifsNative.kt`. Il ne crée ni stockage, ni copie persistante, ni
//   second cache : il transmet une opération élémentaire et restitue l'état
//   actuel rendu par le natif.
//
// CE QUE CE FICHIER N'EST PAS
//   Ni un service, ni un dépôt, ni une abstraction de persistance. Il n'est
//   utilisé que par `AlertService` pour cette file, et par rien d'autre.
//
// LIMITE HONNÊTE (à ne jamais masquer)
//   Le canal `MethodChannel` exige un moteur Flutter actif. Il est donc
//   indisponible dans un isolate de `compute()` (mesuré : un isolate n'a pas
//   de `BinaryMessenger`) et dans un contexte sans `MainActivity`. Les appelants
//   DOIVENT traiter `null` comme « propriétaire natif indisponible » et ne
//   jamais réécrire la file par un autre chemin dans ce cas : la laisser
//   intacte est toujours préférable à l'écraser avec un instantané périmé.
// ══════════════════════════════════════════════════════════════════════════

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Résultat d'une opération déléguée au propriétaire natif.
///
/// [ok] est le booléen RÉELLEMENT rendu par le stockage natif (`commit()`).
/// Il n'est jamais supposé : un refus est un refus.
@immutable
class ResultatFileNative {
  const ResultatFileNative({
    required this.ok,
    required this.entrees,
    required this.motif,
  });

  /// `false` = le stockage a refusé l'écriture, ou le natif a échoué.
  final bool ok;

  /// État ACTUEL de la file, tel que lu par le natif APRÈS l'opération.
  final List<String> entrees;

  /// Motif lisible, pour le diagnostic. Jamais utilisé pour décider.
  final String motif;

  bool get estIndisponible => motif == _motifIndisponible;

  static const String _motifIndisponible = 'natif indisponible';

  static const ResultatFileNative indisponible = ResultatFileNative(
    ok: false,
    entrees: <String>[],
    motif: _motifIndisponible,
  );

  @override
  String toString() =>
      'ResultatFileNative(ok: $ok, ${entrees.length} entrée(s), $motif)';
}

/// Client du propriétaire natif unique de `hippique_pending_notifs`.
class FileNotifsDart {
  FileNotifsDart._();

  static const MethodChannel _canal =
      MethodChannel('com.racepredictor.predict/file_notifs');

  /// Diagnostic : `null` = jamais tenté, `true` = a répondu, `false` = absent.
  ///
  /// ⚠️ R21 §2 — CET INDICATEUR EST **PUREMENT INFORMATIF**. Il ne
  ///    COURT-CIRCUITE plus les appels.
  ///
  ///    ANOMALIE MESURÉE ET CORRIGÉE ICI : la première version faisait
  ///    `if (_canalDisponible == false) return indisponible;`. Un SEUL échec
  ///    transitoire — moteur pas encore attaché, `MissingPluginException`
  ///    levée une fois — condamnait DÉFINITIVEMENT toutes les tentatives
  ///    suivantes du processus. Chaque notification enfilée ensuite était
  ///    perdue, sans recours. Un cache négatif permanent transforme un
  ///    incident passager en perte définitive : c'est inacceptable sur une
  ///    donnée que rien ne peut reconstruire.
  ///
  ///    Le coût du retrait est nul en pratique : `MissingPluginException` est
  ///    levée localement par le canal, sans aller-retour natif. Mieux vaut
  ///    réessayer à chaque opération que perdre une notification.
  static bool? _canalDisponible;

  /// Nombre d'échecs consécutifs observés, pour le diagnostic uniquement.
  static int _echecsConsecutifs = 0;

  static bool? get canalDisponible => _canalDisponible;

  static int get echecsConsecutifsPourDiagnostic => _echecsConsecutifs;

  /// Remet le diagnostic à zéro. Réservé aux tests.
  @visibleForTesting
  static void reinitialiserDiagnosticPourTest() {
    _canalDisponible = null;
    _echecsConsecutifs = 0;
  }

  /// Envoie une opération et normalise la réponse.
  ///
  /// Rend [ResultatFileNative.indisponible] si le canal est absent (isolate,
  /// test, plateforme non Android). L'appelant DOIT alors s'abstenir de toute
  /// écriture de repli : c'est la règle qui garantit qu'aucun chemin ne peut
  /// écraser la file avec un instantané périmé.
  static Future<ResultatFileNative> _appeler(
    String methode, [
    Map<String, Object?>? arguments,
  ]) async {
    // ⚠️ AUCUN court-circuit ici : voir la note sur `_canalDisponible`.
    try {
      final Object? reponse =
          await _canal.invokeMethod<Object?>(methode, arguments);
      _canalDisponible = true;
      _echecsConsecutifs = 0;
      if (reponse is! Map) {
        return const ResultatFileNative(
          ok: false,
          entrees: <String>[],
          motif: 'reponse invalide',
        );
      }
      final Object? brut = reponse['entrees'];
      final List<String> entrees = brut is List
          ? brut.map((e) => e.toString()).toList(growable: false)
          : const <String>[];
      return ResultatFileNative(
        ok: reponse['ok'] == true,
        entrees: entrees,
        motif: (reponse['motif'] ?? '').toString(),
      );
    } on MissingPluginException {
      // Canal absent : ce n'est PAS une erreur, c'est une indisponibilité.
      // On note le diagnostic SANS en faire un verrou pour la suite.
      _canalDisponible = false;
      _echecsConsecutifs++;
      return ResultatFileNative.indisponible;
    } on PlatformException catch (e) {
      _canalDisponible = true;
      _echecsConsecutifs = 0;
      debugPrint('FileNotifsDart[$methode] erreur native : ${e.code} ${e.message}');
      return ResultatFileNative(
        ok: false,
        entrees: const <String>[],
        motif: 'erreur native:${e.code}',
      );
    } catch (e) {
      _canalDisponible = true;
      _echecsConsecutifs = 0;
      debugPrint('FileNotifsDart[$methode] échec : $e');
      return ResultatFileNative(
        ok: false,
        entrees: const <String>[],
        motif: 'echec',
      );
    }
  }

  /// État ACTUEL de la file, lu par le natif (jamais depuis le cache Dart).
  static Future<ResultatFileNative> lire() => _appeler('lire');

  /// Ajoute une entrée. Règle du plafond appliquée côté natif.
  static Future<ResultatFileNative> ajouter(String entree) =>
      _appeler('ajouter', <String, Object?>{'entree': entree});

  /// Retire une entrée désignée par son encodage exact (idempotent).
  static Future<ResultatFileNative> retirer(String entree) =>
      _appeler('retirer', <String, Object?>{'entree': entree});

  /// Retire un lot d'entrées. Utilisé par la phase de retrait du Worker.
  static Future<ResultatFileNative> retirerLot(Set<String> entrees) =>
      _appeler('retirerLot', <String, Object?>{'entrees': entrees.toList()});

  /// Rejoue la migration de l'ancienne clé fautive, sous verrou natif.
  static Future<ResultatFileNative> migrer() => _appeler('migrer');

  /// Remplacement intégral — RÉSERVÉ à la restauration de sauvegarde.
  static Future<ResultatFileNative> remplacer(List<String> entrees) =>
      _appeler('remplacer', <String, Object?>{'entrees': entrees});

  /// Efface les deux clés physiques (courante et historique). Reset.
  static Future<ResultatFileNative> effacer() => _appeler('effacer');

  /// Nettoie les entrées périmées selon la règle métier existante.
  static Future<ResultatFileNative> nettoyerPerimees() =>
      _appeler('nettoyerPerimees');
}
