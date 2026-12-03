// ══════════════════════════════════════════════════════════════════════════
// R21 §4/§5/§6 — CONTRAT DE LECTURE ENTRE FLUTTER ET LE WORKER KOTLIN
//
// OBJET : prouver, sans appareil Android, les propriétés du contrat de données
// entre `alert_service.dart`, `widget_service.dart` et `HippiqueWorker.kt`.
//
// MÉTHODE — DEUX PIÈGES MESURÉS, ÉVITÉS ICI
//
//   1. VUE PRÉFIXÉE. Les tests Dart tournent par défaut dans une vue qui ajoute
//      `flutter.` à chaque clé, ET `setMockInitialValues` préfixe lui aussi une
//      clé qui contient déjà `flutter.`. Manipuler `flutter.x` sans changer de
//      vue ne modélise donc PAS le fichier physique. On utilise
//      `SharedPreferences.setPrefix('')` après `resetStatic()` pour se placer
//      dans la vue BRUTE, celle de Kotlin.
//
//   2. FORMAT DE LISTE. Le format n'est pas « préfixe + JSON » mais
//      « préfixe + '!' + JSON ». Source mesurée, plugin réellement enregistré
//      (`GeneratedPluginRegistrant.java:49` → `shared_preferences_android`
//      2.4.23) :
//        • `lib/src/strings.dart` :
//            listPrefix     = 'VGhpcyBpcyB0aGUgcHJlZml4IGZvciBhIGxpc3Qu'
//            jsonListPrefix = listPrefix + '!'
//        • `lib/src/shared_preferences_android.dart:54-57` :
//            api.setEncodedStringList(key, '$jsonListPrefix${jsonEncode(value)}')
//      L'anomalie Logcat mesurée le 30/11 affiche bien le `!` final :
//        Value VGhpcyBpcyB0aGUgcHJlZml4IGZvciBhIGxpc3Qu!
//          of type java.lang.String cannot be converted to JSONArray
//
// LIMITE EXPLICITE : tests UNITAIRES Dart sur une plateforme SIMULÉE. Ils
// prouvent le CONTRAT DE CLÉS et la CLASSE DE DÉFAUT. Ils ne prouvent AUCUN
// comportement Android réel, ne testent pas WorkManager, ne testent pas
// l'exécution du Worker, et ne remplacent pas un test d'intégration natif.
// ══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/notif_file_v2.dart';

/// Préfixe historique des listes encodées par la plateforme.
const String kPrefixeListePlateforme =
    'VGhpcyBpcyB0aGUgcHJlZml4IGZvciBhIGxpc3Qu';

/// Préfixe RÉEL des listes encodées en JSON par Dart : préfixe + `!`.
const String kPrefixeListeJson = '${kPrefixeListePlateforme}!';

/// Clé PHYSIQUE de la file de notifications, telle que le Worker la lit
/// (`KEY_PENDING_NOTIFS` dans `HippiqueWorker.kt`).
const String kClePhysiqueWorker = 'flutter.hippique_pending_notifs';

/// Reproduit en Dart la logique de `PrefsFlutter.lireListeJson` (Kotlin).
/// Vérifie l'ALGORITHME ; ne remplace pas l'exécution du code Kotlin.
({String? valeur, String? motif}) lireListeJsonTolerant(String? brut) {
  if (brut == null) return (valeur: null, motif: 'absent');
  if (brut.isEmpty) return (valeur: '[]', motif: null);
  // Le plus LONG d'abord : kPrefixeListeJson commence par kPrefixeListePlateforme.
  final String charge;
  if (brut.startsWith(kPrefixeListeJson)) {
    charge = brut.substring(kPrefixeListeJson.length);
  } else if (brut.startsWith(kPrefixeListePlateforme)) {
    return (
      valeur: null,
      motif: 'liste encodee par la plateforme (ancien format, non JSON)'
    );
  } else {
    charge = brut;
  }
  try {
    jsonDecode(charge);
    return (valeur: charge, motif: null);
  } catch (e) {
    return (valeur: null, motif: 'pas un tableau JSON (${e.runtimeType})');
  }
}

/// Vue BRUTE : celle du fichier `FlutterSharedPreferences`, donc celle de
/// Kotlin. À utiliser pour toute assertion sur une clé PHYSIQUE.
Future<SharedPreferences> prefsVueKotlin() async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  SharedPreferences.resetStatic();
  SharedPreferences.setPrefix('');
  return SharedPreferences.getInstance();
}

/// Vue DART habituelle : le préfixe `flutter.` est appliqué automatiquement.
Future<SharedPreferences> prefsVueDart() async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  SharedPreferences.resetStatic();
  return SharedPreferences.getInstance();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('R21 §4 — le préfixe mesuré dans l\'anomalie Logcat', () {
    test('T0a — le préfixe plateforme se décode en la phrase attendue', () {
      expect(utf8.decode(base64Decode(kPrefixeListePlateforme)),
          'This is the prefix for a list.');
    });

    test(
        'T0b — le préfixe des listes JSON vaut le préfixe plateforme SUIVI de !',
        () {
      // C'est le point que l'anomalie Logcat révèle : le `!` est présent.
      expect(kPrefixeListeJson, '${kPrefixeListePlateforme}!');
      expect(kPrefixeListeJson.endsWith('!'), isTrue);
      // Le `!` ne peut pas provenir d'un encodage Base64 : il sépare sans
      // ambiguïté le format JSON du format sérialisé par la plateforme.
      expect(utf8.decode(base64Decode(kPrefixeListePlateforme)).contains('!'),
          isFalse);
    });
  });

  group('R21 §4/§6 — clé physique de la file de notifications', () {
    test(
        'T1a — la clé logique Dart + préfixe = la clé physique lue par le Worker',
        () {
      expect(kCleLogiqueFileNotifs, 'hippique_pending_notifs',
          reason: 'la clé logique ne doit pas déjà contenir le préfixe');
      expect('flutter.$kCleLogiqueFileNotifs', kClePhysiqueWorker,
          reason:
              'clé physique écrite par Dart == clé physique lue par le Worker');
    });

    test(
        'T1b — l\'ancienne clé logique fautive produisait une AUTRE clé physique',
        () {
      expect('flutter.$kCleLogiqueFautive', isNot(kClePhysiqueWorker),
          reason: 'les deux clés physiques sont distinctes : une lecture ne '
              'peut pas satisfaire l\'autre');
    });

    test(
        'T1c — écriture par la clé logique (Dart) : la valeur physique est un JSON nu',
        () async {
      final dart = await prefsVueDart();
      await dart.setString(
        kCleLogiqueFileNotifs,
        jsonEncode(<String>[
          '{"id":1,"cat":"favori","titre":"T","message":"M","ts":1000}',
        ]),
      );
      // setString n'ajoute AUCUN préfixe de liste.
      final String vuParDart = dart.getString(kCleLogiqueFileNotifs)!;
      expect(vuParDart.startsWith(kPrefixeListePlateforme), isFalse);
      expect(() => jsonDecode(vuParDart), returnsNormally);
      expect(jsonDecode(vuParDart), isA<List<dynamic>>());
    });

    test('T1d — PREUVE DU DÉFAUT : le fichier ne contient PAS la clé nue',
        () async {
      final fichier = await prefsVueKotlin();

      // Ce que Dart écrit réellement (clé logique → clé physique préfixée).
      await fichier.setString(kClePhysiqueWorker, jsonEncode(<String>['x']));
      expect(fichier.getString(kClePhysiqueWorker), isNotNull);

      // Ce que l'ANCIEN Worker interrogeait :
      //   getString(KEY_PENDING_NOTIFS.removePrefix("flutter."))
      // soit « hippique_pending_notifs ». Cette entrée n'existe pas → null.
      expect(fichier.getString('hippique_pending_notifs'), isNull,
          reason: 'la clé nue n\'existe PAS dans le fichier : l\'ancienne '
              'lecture rendait toujours null et sortait avant de vider la '
              'file. C\'est le défaut corrigé.');
    });
  });

  group('R21 §4 — CLASSE de défaut : setStringList préfixe la valeur', () {
    // ────────────────────────────────────────────────────────────────────
    // LIMITE DU HARNAIS, EXPLICITEMENT ASSUMÉE
    //   La plateforme SIMULÉE utilisée par `flutter test` ne reproduit pas
    //   l'encodage natif : `setStringList` y stocke la liste directement, si
    //   bien qu'un `getString` rend `null` et non la chaîne préfixée. Le mock
    //   ne peut donc PAS prouver le format physique.
    //   Les deux tests suivants construisent donc la valeur EXACTEMENT comme
    //   le fait le plugin sur Android, en citant la source :
    //     `shared_preferences_android-2.4.23/lib/src/shared_preferences_android.dart:54-57`
    //       api.setEncodedStringList(key, '$jsonListPrefix${jsonEncode(value)}')
    //     `shared_preferences_android-2.4.23/lib/src/strings.dart`
    //       jsonListPrefix = 'VGhpcyBpcyB0aGUgcHJlZml4IGZvciBhIGxpc3Qu!'
    //   Ils vérifient l'ALGORITHME de lecture, pas une écriture réelle.
    // ────────────────────────────────────────────────────────────────────

    test('T2a — la valeur construite comme sur Android casse JSONArray', () {
      // Format physique réel d'une liste écrite par `setStringList`.
      final String valeurPhysique =
          '$kPrefixeListeJson${jsonEncode(<String>['a', 'b'])}';

      expect(valeurPhysique.startsWith(kPrefixeListeJson), isTrue,
          reason: 'la valeur physique commence par le préfixe des listes JSON, '
              'y compris le ! final');
      expect(valeurPhysique.substring(kPrefixeListeJson.length), '["a","b"]');

      // Un `org.json.JSONArray(valeurPhysique)` échouerait de la même façon.
      expect(() => jsonDecode(valeurPhysique), throwsA(isA<FormatException>()),
          reason: 'message Logcat mesuré : « Value VGhpcy…listQu! of type '
              'java.lang.String cannot be converted to JSONArray »');
    });

    test(
        'T2b — la lecture tolérante récupère la liste intacte (préfixe avec !)',
        () {
      final String valeurPhysique =
          '$kPrefixeListeJson${jsonEncode(<String>['a', 'b'])}';

      final lecture = lireListeJsonTolerant(valeurPhysique);
      expect(lecture.motif, isNull);
      expect(jsonDecode(lecture.valeur!), <String>['a', 'b']);
    });

    test('T2c — la lecture tolérante accepte aussi une valeur SANS préfixe',
        () {
      final lecture = lireListeJsonTolerant('["a","b"]');
      expect(lecture.motif, isNull);
      expect(jsonDecode(lecture.valeur!), <String>['a', 'b']);
    });

    test(
        'T2d — une liste de l\'ANCIEN format plateforme est refusée explicitement',
        () {
      // Valeur d'une liste sérialisée par la plateforme : préfixe SANS `!`,
      // suivie d'un encodage Base64 qui n'est pas du JSON.
      final ancien =
          '${kPrefixeListePlateforme}rO0ABXNyABFqYXZhLnV0aWwuQXJyYXlMaXN0';
      final lecture = lireListeJsonTolerant(ancien);
      expect(lecture.motif, isNotNull,
          reason: 'le préfixe SANS ! signale une liste non JSON : on ne '
              'prétend pas la lire plutôt que d\'échouer sur un message obscur');
      expect(lecture.valeur, isNull);
    });

    test('T2e — une valeur réellement illisible est signalée, jamais tronquée',
        () {
      final lecture = lireListeJsonTolerant('PAS DU JSON');
      expect(lecture.motif, isNotNull);
      expect(lecture.valeur, isNull, reason: 'rien n\'est inventé');
    });
  });

  group('R21 §6 — cours SUIVIES : la clé corrigée est bien une liste', () {
    test(
        'T3 — tracked_courses_v1 : ancienne lecture en échec, lecture corrigée OK',
        () async {
      // 1) Le PRODUCTEUR est bien un setStringList : on le vérifie sur le mock,
      //    où l'on peut constater que getStringList rend la liste attendue.
      final dart = await prefsVueDart();
      await dart.setStringList('tracked_courses_v1', <String>[
        '{"numReunion":1,"numCourse":2,"miseEngagee":10.0}',
      ]);
      final relu = dart.getStringList('tracked_courses_v1');
      expect(relu, isNotNull, reason: 'la clé est bien une liste StringList');
      expect(relu!.length, 1);

      // 2) Le FORMAT physique correspondant, construit comme sur Android.
      final String valeurPhysique = '$kPrefixeListeJson${jsonEncode(relu)}';

      // 3) Ancienne lecture Kotlin : getString + JSONArray → échec systématique.
      expect(() => jsonDecode(valeurPhysique), throwsA(isA<FormatException>()),
          reason: 'échec avalé par `catch (e: Exception) { /* continuer */ }` '
              '→ filtre « suivies » jamais satisfait, Worker malgré tout SUCCESS');

      // 4) Lecture CORRIGÉE (PrefsFlutter.lireListeJson).
      final lecture = lireListeJsonTolerant(valeurPhysique);
      expect(lecture.motif, isNull);
      final liste = jsonDecode(lecture.valeur!) as List<dynamic>;
      expect(liste.length, 1);
      // Chaque entrée est elle-même une CHAÎNE JSON (contrat de
      // `tracked_courses_v1`) : on la décode pour accéder au champ.
      final entree = jsonDecode(liste.first as String) as Map<String, dynamic>;
      expect(entree['numReunion'], 1);
      expect(entree['numCourse'], 2);
      expect(entree['miseEngagee'], 10.0);
    });
  });

  group('R21 §6 — clés NON listes : aucun préfixe, aucune correction à faire',
      () {
    test('T4 — les clés écrites en setString restent lisibles telles quelles',
        () async {
      final fichier = await prefsVueKotlin();

      final clesPhysiques = <String, String>{
        'flutter.hippique_favorites_v1': '[]',
        'flutter.alert_config_v2': '{"scopeToutes":true}',
        'flutter.ia_rapport_hebdo_v1': '{"nbJours":7}',
        'flutter.alerte_sommeil_v1': '{"actif":false}',
        'flutter.elo_ratings_v2': '{}',
      };
      for (final e in clesPhysiques.entries) {
        await fichier.setString(e.key, e.value);
      }

      for (final cle in clesPhysiques.keys) {
        final String v = fichier.getString(cle)!;
        expect(v.startsWith(kPrefixeListePlateforme), isFalse,
            reason: '$cle ne porte aucun préfixe de liste');
        expect(() => jsonDecode(v), returnsNormally,
            reason: '$cle est un JSON directement exploitable par Kotlin');
      }
    });
  });
}
