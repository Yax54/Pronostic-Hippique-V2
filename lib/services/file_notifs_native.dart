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

  // ══════════════════════════════════════════════════════════════════════
  //  ★ R21 §6/§8 — NE PAS CONFONDRE « EN MÉMOIRE » ET « PERSISTÉ »
  // ══════════════════════════════════════════════════════════════════════
  //
  //  LIMITE MESURÉE SUR LA SOURCE AOSP (pas supposée) :
  //  `SharedPreferencesImpl.EditorImpl.commit()` appelle `commitToMemory()`,
  //  qui écrit dans `mMap` (la carte mémoire partagée), PUIS `writeToFile`.
  //  En cas d'échec disque, `writeToFile` termine par
  //  `mcr.setDiskWriteResult(false, false)` et **ne restaure jamais `mMap`**.
  //  La mémoire reste donc en avance sur le disque jusqu'à la mort du processus.
  //
  //  ⚠️ DEUX TENTATIVES DE CORRECTION ONT ÉTÉ FAUSSES, ET ELLES SONT
  //     CONSIGNÉES ICI POUR QU'ELLES NE SOIENT PAS REPRODUITES :
  //     1. `verifierPersistance(attendu)` relisait `getString(...)` : or
  //        `getString` lit la carte mémoire polluée, donc ce contrôle aurait
  //        rendu `ok = true` EXACTEMENT dans le cas mesuré. Fausse confirmation.
  //     2. `resynchroniserDepuisDisque()` appelait `SharedPreferences.reload()`
  //        — méthode qui N'EXISTE PAS. Le stub du harnais l'avait inventée, ce
  //        qui fabriquait la preuve. Compilée contre le vrai `android.jar`,
  //        elle produit `error: unresolved reference 'reload'`.
  //
  //  CE QUI EST FAIT, AVEC L'API PUBLIQUE UNIQUEMENT : le propriétaire natif
  //  MÉMORISE un état de persistance incertain (`ecritureIncertaine`) et refuse
  //  désormais toute écriture tant qu'une réparation n'a pas été acceptée par
  //  le stockage. On ne nettoie pas la mémoire — c'est impossible — mais on
  //  empêche la propagation mesurée (un ajout ultérieur PERSISTE le fantôme).
  //
  //  ⚠️ GARANTIE APPORTÉE, SANS EXCÈS : plus jamais de confirmation mensongère,
  //     et l'état fantôme ne peut plus être persisté par accident. Ce n'est PAS
  //     une garantie de persistance : aucune API publique ne permet de la
  //     vérifier après coup, et cette limite appartient à Android.

  /// État de persistance du propriétaire natif.
  ///
  /// `ok` est TOUJOURS `false` : cette lecture ne confirme aucune persistance.
  /// Le champ `motif` indique si des écritures sont suspendues.
  static Future<ResultatFileNative> etatPersistance() =>
      _appeler('etatPersistance');

  /// Réparation EXPLICITE après un refus de stockage.
  ///
  /// [entreesPersistees] doit être l'état réellement présent sur le disque.
  /// L'incertitude n'est levée QUE si le stockage accepte l'écriture. Un refus
  /// conserve l'incertitude : aucune confirmation mensongère n'est possible.
  static Future<ResultatFileNative> reparerApresRefus(
          List<String> entreesPersistees) =>
      _appeler('reparerApresRefus',
          <String, Object?>{'entrees': entreesPersistees});

  // ══════════════════════════════════════════════════════════════════════
  //  ★ R21 §6/§8 — `etatPersiste()` SUPPRIMÉE (G.63)
  // ══════════════════════════════════════════════════════════════════════
  //
  //  La méthode rendait `String?` : l'encodage de la file tel que le
  //  propriétaire natif l'aurait écrit. Elle a été retirée POUR DEUX RAISONS
  //  CONVERGENTES, mesurées :
  //
  //    1. AUCUN CONSOMMATEUR. `grep` sur tout le dépôt (lib/, test/, tool/)
  //       ne trouve plus un seul appelant : la seule occurrence restante était
  //       sa propre déclaration. Le canal Kotlin correspondant, devenu
  //       orphelin, a été supprimé dans le même mouvement (G.63).
  //    2. ELLE CONTREDISAIT L'ARBITRAGE §6/§8. La valeur provenait de `mMap`,
  //       la carte mémoire de `SharedPreferencesImpl` — celle-là même que
  //       `commit()` met à jour AVANT d'écrire sur disque et ne restaure
  //       jamais en cas d'échec. Rendre cette valeur sous le nom « état
  //       persisté » invite à la lire comme une confirmation de persistance :
  //       exactement la fausse preuve que §6/§8 interdit.
  //
  //  CE QUI RESTE, ET QUI EST LE CONTRAT VALIDE :
  //    • `lire()`      — état courant lu sur le stockage natif, sous le verrou ;
  //    • `etatPersistance()` — expose l'incertitude de persistance ; `ok` est
  //                            TOUJOURS `false`, elle ne confirme donc rien ;
  //    • `reparerApresRefus()` — réécrit l'état réellement persisté ;
  //                              l'incertitude n'est levée que si le stockage
  //                              accepte.
  //
  //  Aucune régression de persistance : la donnée n'était lue par personne, et
  //  les règles R21 de verrouillage, de déduplication et de réparation
  //  restent entièrement en vigueur (guardes r21_t7 / r21_t8 / harnais JVM).
}