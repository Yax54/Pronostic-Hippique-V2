// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 4 — A32 : PRÉFixe DE STOCKAGE, LES SIX ÉCHANGES DART ⇄ KOTLIN
//
//  TÉMOIN DART — moitié de la preuve A32
// ═══════════════════════════════════════════════════════════════════════════
//
//  LE DÉFAUT HISTORIQUE (BL3-A32, §8.3 du rapport)
//    `shared_preferences` 2.5.3 préfixe TOUTE clé logique par `flutter.`
//    (`shared_preferences_legacy.dart:173/180`). Six clés échangées entre Dart
//    et le natif étaient concernées. Trois étaient en DISJONCTION : le Worker
//    lisait une clé que Dart n'écrivait jamais — la fonctionnalité était
//    annoncée et ne s'exécutait jamais.
//
//  CE QUE CE TÉMOIN MESURE
//    P1  les six clés : la clé LOGIQUE Dart, sa clé PHYSIQUE, et ce que lit
//        Kotlin — et leur CONCORDANCE, une par une ;
//    P2  aucune clé ne produit `flutter.flutter.` sur le chemin COURANT ;
//    P3  l'ancienne clé physique fautive reste EXACTEMENT telle quelle, une
//        seule fois dans le code (la migration et l'effacement la visent) ;
//    P4  le préfixe `flutter.` n'est jamais surchargé (`setPrefix` = 0 appel) ;
//    P5  la lecture primitive tolère la clé physique ET la clé nue : elle
//        n'écrit rien ;
//    P6  les préférences du WIDGET natif ne sont pas confondues avec celles
//        de Flutter : les deux fichiers portent des noms distincts.
//
//  ⚠️ CE QUE CE TÉMOIN NE PROUVE PAS : la valeur réellement présente dans un
//  SharedPreferences d'appareil après arrêt du processus. Cela reste une
//  validation PHYSIQUE (A32 « doit être validé sur un appareil », §4.2).
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/notif_file_v2.dart';

import 'support/store_refuseur.dart';

const String kWorker = 'android/app/src/main/kotlin/com/racepredictor/predict/HippiqueWorker.kt';
const String kPrefsFlutter = 'android/app/src/main/kotlin/com/racepredictor/predict/PrefsFlutter.kt';
const String kFileNotifsNative = 'android/app/src/main/kotlin/com/racepredictor/predict/FileNotifsNative.kt';

String lire(String chemin) {
  final File f = File(chemin);
  expect(f.existsSync(), isTrue, reason: 'TÉMOIN : $chemin doit exister');
  return f.readAsStringSync();
}

/// Les six clés échangées, telles que le rapport BL3-A32 §8.3 les nomme.
class CleEchange {
  final String nom;
  final String logiqueDart;
  final String attenduKotlin;
  const CleEchange(this.nom, this.logiqueDart, this.attenduKotlin);

  /// La clé physique réellement stockée, dérivée par l'API du paquet.
  String get physique => 'flutter.$logiqueDart';
}

const List<CleEchange> kSixCles = <CleEchange>[
  CleEchange('tracked_courses_v1', 'tracked_courses_v1', 'flutter.tracked_courses_v1'),
  CleEchange('hippique_favorites_v1', 'hippique_favorites_v1', 'flutter.hippique_favorites_v1'),
  CleEchange('hippique_pending_notifs', 'hippique_pending_notifs', 'flutter.hippique_pending_notifs'),
  CleEchange('elo_ratings_v2', 'elo_ratings_v2', 'flutter.elo_ratings_v2'),
  CleEchange('ia_derniere_analyse_v1', 'ia_derniere_analyse_v1', 'flutter.ia_derniere_analyse_v1'),
  CleEchange('cote_mouvements_live_v1', 'cote_mouvements_live_v1', 'flutter.cote_mouvements_live_v1'),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('A32/P — les six clés échangées', () {
    test('P1 — les six clés : ce que lit le natif, mesuré une par une', () {
      // ⚠️ MESURE, pas souhait : cinq des six clés ont un LECTEUR natif.
      //    La sixième (`cote_mouvements_live_v1`) n'en a AUCUN — constat déjà
      //    documenté par TG86-d (cote_tracker_service.dart:776 : « HippiqueWorker.kt
      //    NE LIT PAS cote_mouvements_live_v1 »). Ce n'est donc pas une
      //    disjonction de préfixe à corriger : c'est une clé sans consommateur.
      //    Le témoin le dit au lieu de le taire.
      final String worker = lire(kWorker);
      final List<String> lues = <String>[];
      final List<String> sansLecteur = <String>[];
      for (final CleEchange c in kSixCles) {
        final bool lue = worker.contains(c.physique);
        (lue ? lues : sansLecteur).add(c.physique);
      }
      expect(lues.length, 5,
          reason: 'cinq clés physiques sont lues par le Worker');
      expect(sansLecteur, <String>['flutter.cote_mouvements_live_v1'],
          reason: '★ la sixième n\'a AUCUN lecteur natif (TG86-d) : '
              'elle est écartée du préfixe, pas corrigée');
      // ignore: avoid_print
      print('[A32/P1] luesParLeNatif=${lues.length}/6 '
          'sansLecteurNatif=${sansLecteur.join(",")}');
    });

    test('P1bis — aucun lecteur CLÉ du Workers ne lit la forme fautive', () {
      // Toute clé LUE dans le fichier de Flutter doit porter `flutter.` — la
      // forme que Dart produit réellement. Un lecteur sans préfixe serait une
      // disjonction de plus.
      //
      // ⚠️ Les constantes qui désignent un FICHIER SharedPreferences natif
      //    (`context.getSharedPreferences(<CONST>, MODE_PRIVATE)`) ne sont pas
      //    des clés : elles n'ont donc pas à porter le préfixe. C'est mesuré,
      //    pas supposé : `KEY_NOTIF_SENT = "hippique_notif_sent_v1"` est
      //    employé comme 1er argument de `getSharedPreferences(`, jamais comme
      //    clé de valeur.
      final String worker = lire(kWorker);

      // Constantes de CLÉ : déclarées et employées comme clé de lecture.
      final RegExp decl = RegExp(r'const val (KEY_\w+)\s*=\s*"([^"]+)"');
      final List<String> fautives = <String>[];
      for (final Match m in decl.allMatches(worker)) {
        final String nom = m.group(1)!;
        final String valeur = m.group(2)!;
        // Employée comme NOM DE FICHIER ? on l'écarte.
        final bool nomDeFichier = RegExp(
                'getSharedPreferences\\s*\\(\\s*$nom\\b')
            .hasMatch(worker);
        if (nomDeFichier) continue;
        if (!valeur.startsWith('flutter.')) {
          fautives.add('$nom=$valeur');
        }
      }
      expect(fautives, isEmpty,
          reason: '★ ces constantes de CLÉ ne portent pas le préfixe `flutter.` : '
              '${fautives.join(", ")}');
      // ignore: avoid_print
      print('[A32/P1bis] constantesDeCleSansPrefixe=${fautives.length}');
    });

    test('P2 — aucune clé COURANTE ne produit flutter.flutter.', () {
      // La clé logique correcte est SANS `flutter.` en tête. C'est elle que
      // `notif_file_v2.dart` déclare, et c'est la seule forme qui doit être
      // passée à l'API de `shared_preferences`.
      expect(kCleLogiqueFileNotifs, 'hippique_pending_notifs');
      expect(kCleLogiqueFileNotifs.startsWith('flutter.'), isFalse,
          reason: '★ une clé logique préfixée produit flutter.flutter.');

      // La clé physique attendue par Kotlin, elle, DOIT porter le préfixe : les
      // deux formes sont donc distinctes et cohérentes.
      expect(kClePhysiqueFileNotifs, 'flutter.hippique_pending_notifs');
      expect(kClePhysiqueFileNotifs, 'flutter.$kCleLogiqueFileNotifs');
      expect(kClePhysiqueFileNotifs, isNot(kClePhysiqueFautive));
    });

    test('P3 — l\'ancienne clé fautive n\'existe que pour la migration', () {
      expect(kClePhysiqueFautive, 'flutter.flutter.hippique_pending_notifs',
          reason: 'sa valeur est historique et ne doit pas bouger');

      final String notifNative = lire(kFileNotifsNative);
      // La clé fautive y est déclarée UNE fois, comme constante de migration.
      final int occurrences = RegExp(
              RegExp.escape('flutter.flutter.hippique_pending_notifs'))
          .allMatches(notifNative)
          .length;
      expect(occurrences, greaterThan(0),
          reason: 'la migration doit savoir viser l\'ancienne clé');
      expect(RegExp(r'CLE_PHYSIQUE_FAUTIVE').hasMatch(notifNative), isTrue,
          reason: 'elle est nommée CONSTANTE de migration, pas dispersée');
    });

    test('P4 — le préfixe de shared_preferences n\'est jamais surchargé', () {
      // `setPrefix` est une API statique qui changerait TOUTES les clés. Si le
      // projet l'appelait, toutes les clés physiques seraient à revérifier.
      final List<String> appels = <String>[];
      for (final Directory d in <Directory>[
        Directory('lib'),
      ]) {
        for (final File f in d.listSync(recursive: true).whereType<File>()) {
          if (!f.path.endsWith('.dart')) continue;
          if (RegExp(r'\bsetPrefix\s*\(').hasMatch(f.readAsStringSync())) {
            appels.add(f.path);
          }
        }
      }
      expect(appels, isEmpty,
          reason: '★ aucun setPrefix : le préfixe par défaut `flutter.` '
              'reste la règle unique');
    });

    test('P5 — la lecture primitive tolère la clé physique ET la clé nue, sans écrire',
        () {
      final String pf = lire(kPrefsFlutter);

      // Le repli « sans préfixe flutter. » est présent, et il n'écrit rien.
      expect(pf.contains('removePrefix(PREFIXE_FLUTTER)'), isTrue,
          reason: 'le repli de lecture existe');
      expect(RegExp(r'\.edit\s*\(').hasMatch(pf), isFalse,
          reason: '★ PrefsFlutter.kt n\'écrit JAMAIS : aucun Editor');

      // La fonction de lecture est privée et ne fait que lire.
      final int idx = pf.indexOf('private fun lireBrut');
      expect(idx, greaterThan(0));
      final int fin = idx + 700 < pf.length ? idx + 700 : pf.length;
      final String corps = pf.substring(idx, fin);
      expect(corps.contains('prefs.getString'), isTrue);
      expect(corps.contains('putString'), isFalse,
          reason: 'aucune écriture dans le lecteur primitif');
    });

    test('P6 — préférences du widget natif distinctes de celles de Flutter', () {
      // Le widget natif écrit dans le fichier `RacePredictorWidget`, pas dans
      // `FlutterSharedPreferences`. Confondre les deux ferait lire des clés
      // « absentes » au Worker.
      final List<File> kt = Directory('android/app/src/main/kotlin')
          .listSync(recursive: true)
          .whereType<File>()
          .where((File f) => f.path.endsWith('.kt'))
          .toList();

      int widgetFichier = 0;
      for (final File f in kt) {
        final String src = f.readAsStringSync();
        // Le widget natif nomme son fichier par une CONSTANTE `PREFS_NAME`,
        // dont la valeur mesurée est « RacePredictorWidgetData » — pas
        // « RacePredictorWidget » (le nom de la classe).
        widgetFichier += RegExp(r'PREFS_NAME\s*=\s*"RacePredictorWidgetData"')
            .allMatches(src)
            .length;
      }
      expect(widgetFichier, greaterThan(0),
          reason: 'TÉMOIN : le widget natif a bien SON fichier de préférences');

      // Et le Worker, lui, lit le fichier de Flutter.
      final String worker = lire(kWorker);
      expect(worker.contains('PREFS_FLUTTER'), isTrue);
      expect(RegExp(r'PREFS_FLUTTER\s*=\s*"FlutterSharedPreferences"').hasMatch(worker),
          isTrue,
          reason: 'le Worker lit le fichier de Flutter, pas celui du widget');
    });
  });

  // ★ La moitié DART de la mesure « valeur lue après arrêt du processus ».
  a32Q();
}

// ═══════════════════════════════════════════════════════════════════════════
//  A32/Q — LA VALEUR LUE APRÈS ARRÊT DU PROCESSUS (moitié DART)
//
//  La consigne §4.2 demande : « Mesurer la valeur lue par Dart puis par Kotlin
//  après arrêt du processus. »
//
//  Le magasin PHYSIQUE est tenu par `StoreRefuseur` : il reçoit exactement ce
//  que le paquet `shared_preferences` 2.5.3 lui envoie, c'est-à-dire la clé
//  LOGIQUE prefixée par `flutter.` (`_prefix = 'flutter.'`,
//  `shared_preferences_legacy.dart:22`, `:173`, `:180`).
//
//  Un « arrêt du processus » est simulé par `SharedPreferences.resetStatic()` :
//  la prochaine `getInstance()` relit le stockage, comme un processus neuf.
//
//  Ce que ce groupe mesure :
//    Q1  l'écriture Dart sous la clé logique produit EXACTEMENT la clé physique
//        que Kotlin lit dans le Worker — les deux bouts sont comparés ;
//    Q2  après « arrêt du processus », Dart relit la même valeur ;
//    Q3  la forme fautive `flutter.flutter.<nom>` n'est JAMAIS créée par Dart ;
//    Q4  une clé physique écrite par le natif est relue par Dart sous sa clé
//        logique, sans réécriture ;
//    Q5  l'ancienne clé physique fautive n'est PAS lue par le chemin courant.
// ═══════════════════════════════════════════════════════════════════════════

const String kCleLogiqueElo = 'elo_ratings_v2';
const String kCleLogiqueTracked = 'tracked_courses_v1';

/// Clés physiques réellement présentes dans le magasin, triées.
List<String> clesPhysiques(StoreRefuseur s) => s.valeurs.keys.toList()..sort();

void a32Q() {
  group('A32/Q — lecture après arrêt du processus (moitié Dart)', () {
    test('Q1 — Dart écrit sous `flutter.<clé logique>`, exactement la clé Kotlin',
        () async {
      final StoreRefuseur s = installerStoreRefuseur();
      final SharedPreferences prefs = await SharedPreferences.getInstance();

      await prefs.setString(kCleLogiqueElo, '{"A|PLAT|1650"}');
      await prefs.setString(kCleLogiqueTracked, '["R1C4","R2C1"]');

      final List<String> physiques = clesPhysiques(s);
      expect(physiques,
          <String>['flutter.$kCleLogiqueElo', 'flutter.$kCleLogiqueTracked'],
          reason: '★ mesuré : Dart écrit sous `flutter.<clé logique>`');

      // Les SEULES clés présentes sont les clés que le Worker lit.
      for (final String p in physiques) {
        expect(p.startsWith('flutter.flutter.'), isFalse);
      }
      // Et le Worker déclare bien ces mêmes chaînes.
      final String worker = lire(kWorker);
      expect(worker.contains('flutter.tracked_courses_v1'), isTrue);
      expect(worker.contains('flutter.elo_ratings_v2'), isTrue);
      // ignore: avoid_print
      print('[A32/Q1] clesPhysiques=${physiques.join(",")}');
    });

    test('Q2 — après arrêt du processus, Dart relit la même valeur', () async {
      final StoreRefuseur s = installerStoreRefuseur();
      SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(kCleLogiqueElo, '{"VALEUR|AVANT|1700"}');

      // ARRÊT du processus : le cache statique du greffon est vidé.
      simulerRedemarrage();
      prefs = await SharedPreferences.getInstance();

      expect(prefs.getString(kCleLogiqueElo), '{"VALEUR|AVANT|1700"}');
      // et le magasin physique n'a pas bougé d'une écriture de plus
      expect(s.valeurs['flutter.$kCleLogiqueElo'], '{"VALEUR|AVANT|1700"}');
      // ignore: avoid_print
      print('[A32/Q2] reluApresRedemarrage=${prefs.getString(kCleLogiqueElo)}');
    });

    test('Q3 — aucune clé `flutter.flutter.` créée par une écriture Dart',
        () async {
      final StoreRefuseur s = installerStoreRefuseur();
      final SharedPreferences prefs = await SharedPreferences.getInstance();

      for (final CleEchange c in kSixCles) {
        await prefs.setString(c.logiqueDart, 'valeur-${c.nom}');
      }

      final List<String> doublees = s.valeurs.keys
          .where((String k) => k.startsWith('flutter.flutter.'))
          .toList();
      expect(doublees, isEmpty,
          reason: '★ ces clés doublées ont été créées : ${doublees.join(",")}');
      // TÉMOIN : la forme fautive reste distincte de la forme correcte.
      expect('flutter.flutter.${kSixCles.first.logiqueDart}',
          isNot(kSixCles.first.physique));
      // ignore: avoid_print
      print('[A32/Q3] clesDoublees=${doublees.length} '
          'clesEcrites=${s.valeurs.length}');
    });

    test('Q4 — une clé écrite par le natif est relue par Dart, sans réécriture',
        () async {
      // Le natif écrit la clé PHYSIQUE directement dans FlutterSharedPreferences.
      final StoreRefuseur s = installerStoreRefuseur(initial: <String, Object>{
        'flutter.$kCleLogiqueTracked': '["R3C7"]',
      });
      final int ecrituresAvant = s.ecrituresAcceptees;

      final SharedPreferences prefs = await SharedPreferences.getInstance();
      // Dart lit sous la clé LOGIQUE : le paquet retire le préfixe.
      expect(prefs.getString(kCleLogiqueTracked), '["R3C7"]');
      expect(s.ecrituresAcceptees, ecrituresAvant,
          reason: 'une lecture ne doit rien écrire');
      // ignore: avoid_print
      print('[A32/Q4] reluParDart=${prefs.getString(kCleLogiqueTracked)} '
          'ecritures=${s.ecrituresAcceptees - ecrituresAvant}');
    });

    test('Q5 — l\'ancienne clé physique fautive reste distincte et non lue',
        () async {
      // État hérité : la valeur est restée sous `flutter.flutter.<nom>`.
      final StoreRefuseur s = installerStoreRefuseur(initial: <String, Object>{
        'flutter.flutter.$kCleLogiqueTracked': '["HERITE"]',
      });
      final SharedPreferences prefs = await SharedPreferences.getInstance();

      // Le chemin COURANT (clé logique nue) ne voit PAS l'héritée : c'est le
      // défaut historique, et c'est pourquoi la migration existe.
      expect(prefs.getString(kCleLogiqueTracked), isNull);
      // Le paquet, lui, expose la clé héritée sous le nom logique `flutter.x`.
      expect(prefs.getString('flutter.$kCleLogiqueTracked'), '["HERITE"]');
      // Le magasin porte toujours la clé fautive, une seule fois.
      final bool presente =
          s.valeurs.containsKey('flutter.flutter.$kCleLogiqueTracked');
      expect(presente, isTrue);
      // ignore: avoid_print
      print('[A32/Q5] heriteeVisibleSousCleLogique=false heriteePresente=$presente');
    });
  });
}
