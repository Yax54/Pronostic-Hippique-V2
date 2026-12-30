// ══════════════════════════════════════════════════════════════════════════
//  VERSION INSTALLÉE — lecture auprès du PackageManager Android
//  ★ BLOC 3 / LOT 3 — A10 (« À propos »)
// ══════════════════════════════════════════════════════════════════════════
//
//  POURQUOI CE SERVICE EXISTE
//
//    La fiche « À propos » doit montrer la version que l'utilisateur a
//    RÉELLEMENT sur son appareil. Trois sources étaient disponibles, aucune
//    n'était la bonne :
//
//      • `RepriseRestaurationService._versionApplication` (« 9.94 ») décrit
//        les INSTANTANÉS de sauvegarde. Elle ne prouve rien sur l'APK
//        installé : elle peut être en retard d'une publication.
//      • `pubspec.yaml` (`version: 9.94.0+184`) n'est pas lisible à
//        l'exécution sans ajouter un asset au bundle.
//      • Une constante recopiée dans le code Dart serait une valeur EN DUR :
//        elle afficherait une version que rien ne vérifie.
//
//    La seule source de vérité est donc le `PackageManager` du système, qui
//    décrit l'archive effectivement installée. Il n'est joignable que par un
//    canal Flutter/Kotlin. Le canal `com.racepredictor.predict/permissions`
//    de `MainActivity.kt`, qui porte déjà les opérations applicatives
//    (permission de notification, réglages, notification réelle), reçoit
//    donc la méthode `versionApplication`. Aucun canal supplémentaire n'est
//    créé, aucune dépendance n'est ajoutée.
//
//  CE QUE CE SERVICE NE FAIT PAS
//
//      • il n'invente aucune valeur de repli chiffrée : en cas
//        d'indisponibilité il rend `disponible == false` et l'interface
//        affiche « Version non disponible » ;
//      • il ne met rien en cache entre deux ouvertures : la version est
//        relue à chaque ouverture de la fiche, donc une mise à jour de
//        l'application est visible immédiatement ;
//      • il n'écrit rien, n'ouvre aucun fichier, n'émet aucune requête.

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Résultat de la lecture de la version installée.
@immutable
class VersionInstallee {
  /// `true` seulement si le système a rendu une version exploitable.
  final bool disponible;

  /// `versionName` lue dans le `PackageManager` (ex. « 9.94.0 »).
  final String versionName;

  /// `longVersionCode` lue dans le `PackageManager` (ex. 184).
  final int versionCode;

  /// Motif d'indisponibilité, pour le diagnostic — jamais affiché brut.
  final String? motif;

  /// `motif` n'a de sens que pour une version indisponible ; il vaut `''`
  /// pour une version réellement lue.
  const VersionInstallee._({
    required this.disponible,
    required this.versionName,
    required this.versionCode,
  }) : motif = '';

  /// Version indisponible : aucune valeur chiffrée n'est fabriquée.
  const VersionInstallee.indisponible(this.motif)
      : disponible = false,
        versionName = '',
        versionCode = 0;

  /// Libellé prêt à afficher.
  ///
  /// Deux formes seulement : la version réelle, ou l'aveu d'indisponibilité.
  /// Il n'existe AUCUNE troisième branche qui fabriquerait un texte plausible.
  String get libelle {
    if (!disponible) return 'Version non disponible';
    final String nom = versionName.trim();
    if (nom.isEmpty) return 'Version non disponible';
    return 'Version $nom (build $versionCode)';
  }

  @override
  String toString() =>
      'VersionInstallee(disponible=$disponible, versionName="$versionName", '
      'versionCode=$versionCode, motif=$motif)';
}

/// Lecture de la version installée auprès du `PackageManager` Android.
class VersionApplicationService {
  VersionApplicationService({MethodChannel? canal})
      : _canal = canal ??
            const MethodChannel('com.racepredictor.predict/permissions');

  final MethodChannel _canal;

  static final VersionApplicationService instance =
      VersionApplicationService();

  /// Interroge le système.
  ///
  /// Toute défaillance (canal absent sur le Web, méthode non implémentée,
  /// erreur Kotlin, réponse de forme inattendue) rend une version
  /// INDISPONIBLE. Aucune exception ne remonte : l'ouverture de la fiche
  /// « À propos » ne doit jamais échouer à cause de cette lecture.
  Future<VersionInstallee> lire() async {
    try {
      final dynamic brut = await _canal.invokeMethod<dynamic>('versionApplication');
      if (brut is! Map) {
        return const VersionInstallee.indisponible('reponse-non-map');
      }
      final Object? nom = brut['versionName'];
      final Object? code = brut['versionCode'];
      if (nom is! String || code is! int) {
        return const VersionInstallee.indisponible('champs-absents');
      }
      if (nom.trim().isEmpty) {
        return const VersionInstallee.indisponible('versionName-vide');
      }
      return VersionInstallee._(
        disponible: true,
        versionName: nom,
        versionCode: code,
      );
    } on MissingPluginException {
      return const VersionInstallee.indisponible('canal-absent');
    } on PlatformException catch (e) {
      return VersionInstallee.indisponible('platform:${e.code}');
    } catch (e) {
      return VersionInstallee.indisponible('exception:${e.runtimeType}');
    }
  }
}
