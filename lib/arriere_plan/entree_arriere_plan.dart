// ══════════════════════════════════════════════════════════════════════════
// R21 §4 — POINT D'ENTRÉE DART DU PROTOTYPE DE LA SOLUTION C.
//
// ⚠️ PROTOTYPE ISOLÉ — NON INTÉGRÉ À LA PRODUCTION.
//    Aucun code de production n'importe ce fichier. Il n'est pas référencé par
//    `main.dart`, ne modifie aucun service et n'écrit aucune donnée de
//    production. Son seul rôle est de démontrer ce qu'un moteur Dart
//    sans interface peut réellement faire.
//
// CE QUE CE POINT D'ENTRÉE DÉMONTRE
//   1. Il est exécuté dans un isolate SÉPARÉ (celui du moteur secondaire), donc
//      il ne partage AUCUN singleton avec l'application ouverte. C'est la
//      contrainte que §3 demande de ne pas supposer : ici elle est mesurée.
//   2. Il peut ouvrir `SharedPreferences` (donc lire les données persistées)
//      dans cet isolate.
//   3. Il peut communiquer le résultat à Kotlin par le canal dédié.
//   4. Il peut rendre la main proprement, permettant la destruction du moteur.
//
// CE QU'IL NE PROUVE PAS
//   • Qu'un singleton Dart est partagé : au contraire, il montre l'inverse.
//   • Le comportement Android réel (Doze, restrictions, processus tué).
// ══════════════════════════════════════════════════════════════════════════

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Canal identique à celui du prototype Kotlin.
const MethodChannel _canal =
    MethodChannel('com.racepredictor.predict/arriere_plan_prototype');

/// Identifiant d'isolate, pour prouver qu'il diffère de celui de l'application.
String get _idIsolate => '${WidgetsBinding.instance.hashCode}';

/// Point d'entrée secondaire, nommé dans `DartEntrypoint` côté Kotlin.
///
/// La signature `void entreeArrierePlan()` est celle qu'exige
/// `DartExecutor.DartEntrypoint(bundlePath, nomDeLaFonction)`.
@pragma('vm:entry-point')
void entreeArrierePlan() {
  WidgetsFlutterBinding.ensureInitialized();

  _canal.setMethodCallHandler((MethodCall appel) async {
    if (appel.method != 'demarrer') return null;
    final Map<Object?, Object?> args =
        (appel.arguments as Map<Object?, Object?>?) ?? <Object?, Object?>{};
    final Map<String, Object?> rapport = await _executer(args);
    // On rend le rapport à Kotlin par le canal. Aucune exception ne remonte :
    // un moteur d'arrière-plan qui lève ne serait journalisé nulle part.
    try {
      await _canal.invokeMethod<void>('rapport', rapport);
    } catch (_) {
      // Kotlin a pu détruire le moteur : ce n'est pas une anomalie.
    }
    return null;
  });

  // Signal immédiat que le point d'entrée est bien VIVANT. Kotlin peut le
  // journaliser : c'est la preuve que `DartEntrypoint` a exécuté CE fichier et
  // non `main()` de l'application.
  _canal.invokeMethod<void>('rapport', <String, Object?>{
    'etape': 'demarrage',
    'isolate': _idIsolate,
  }).catchError((Object _) {});
}

/// Le travail réel du prototype.
///
/// Volontairement limité à des LECTURES : aucune écriture de production, aucune
/// requête réseau, aucun calcul ELO. Le prototype ne doit pas pouvoir modifier
/// l'état de l'application pendant qu'on l'étudie.
Future<Map<String, Object?>> _executer(Map<Object?, Object?> args) async {
  final Map<String, Object?> rapport = <String, Object?>{
    'etape': 'termine',
    'isolate': _idIsolate,
    'argument_recu': args['declencheur']?.toString() ?? '(aucun)',
  };
  try {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    // Lecture de deux clés de production pour prouver l'accès au stockage
    // partagé depuis l'isolate secondaire. Aucune écriture.
    rapport['prefs_accessibles'] = true;
    rapport['elo_present'] =
        prefs.getString('elo_ratings_v2')?.isNotEmpty ?? false;
    rapport['surveillance_presente'] =
        prefs.getString('surveillance_elo_v1')?.isNotEmpty ?? false;
  } catch (e) {
    // Un échec d'accès au stockage est une information ESSENTIELLE de l'étude :
    // il signalerait que la solution C ne peut pas lire les données en
    // arrière-plan. On le rapporte au lieu de le masquer.
    rapport['prefs_accessibles'] = false;
    rapport['erreur_prefs'] = e.toString();
  }
  return rapport;
}
