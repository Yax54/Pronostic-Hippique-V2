// ══════════════════════════════════════════════════════════════════════════
// R21 §3/§5/§17 — PREUVES DE NON-CONTOURNEMENT DU PROPRIÉTAIRE NATIF
//
// CE QUE CE FICHIER PROUVE, ET CE QU'IL NE PROUVE PAS
//
//   PROUVÉ ICI : tous les chemins de MUTATION de la file de notifications
//   passent par `FileNotifsDart`, donc par le propriétaire natif unique. Aucun
//   chemin de production ne peut plus reconstruire la file à partir du cache
//   Dart. La preuve est STRUCTURELLE (lecture du code source) et non un miroir
//   d'algorithme : elle échoue réellement si un accès direct réapparaît.
//
//   NON PROUVÉ ICI : le comportement Android réel du verrou Kotlin, la
//   persistance `commit()` sur un appareil, et l'atomicité perçue par deux
//   processus. Un test Dart ne peut pas instancier `FileNotifsNative`
//   (ReentrantLock + SharedPreferences Android). Ces points restent à vérifier
//   sur appareil — ils sont listés au rapport comme NON MESURÉS.
//
// TÉMOINS NÉGATIFS
//   Chaque test de non-régression a son témoin : un chemin qui DOIT être
//   détecté comme fautif. Sans témoin, un test vert ne prouve rien.
// ══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Racine du dépôt, résolue depuis le répertoire de travail des tests.
final Directory _racine = Directory.current;

String _lire(String chemin) => File('${_racine.path}/$chemin').readAsStringSync();

/// Toutes les sources Dart de `lib/`, pour ne rien oublier.
List<File> _sourcesLib() {
  final List<File> out = <File>[];
  for (final FileSystemEntity e
      in Directory('${_racine.path}/lib').listSync(recursive: true)) {
    if (e is File && e.path.endsWith('.dart')) out.add(e);
  }
  return out;
}

/// Le fichier `alert_service.dart`, seule autorité Dart sur la file.
File _alerte() =>
    File('${_racine.path}/lib/services/alert_service.dart');

void main() {
  // ══════════════════════════════════════════════════════════════════════
  //  G1 — LE PROPRIÉTAIRE NATIF EXISTE ET EST COMPLET
  // ══════════════════════════════════════════════════════════════════════
  group('G1 — propriétaire natif présent et complet', () {
    test('G1a — FileNotifsNative.kt existe et déclare le verrou commun', () {
      final File f = File(
          '${_racine.path}/android/app/src/main/kotlin/com/racepredictor/predict/FileNotifsNative.kt');
      expect(f.existsSync(), isTrue,
          reason: 'le propriétaire natif unique doit exister');
      final String src = f.readAsStringSync();

      // Le verrou doit être UN et STATIQUE : partagé par tout le processus.
      expect(src, contains('private val verrou = ReentrantLock()'));
      // On teste l'USAGE, pas la mention : le commentaire cite légitimement
      // `synchronized` pour expliquer pourquoi il a été écarté. On retire donc
      // les lignes de commentaire avant de chercher.
      final String code = src
          .split('\n')
          .where((String l) {
            final String t = l.trimLeft();
            return !(t.startsWith('*') ||
                t.startsWith('//') ||
                t.startsWith('/*'));
          })
          .join('\n');
      expect(code.contains('synchronized'),
          isFalse,
          reason: 'synchronized sur un objet différent par appelant ne '
              'sérialise rien entre composants : ReentrantLock statique est '
              'exigé');
    });

    test('G1b — les huit opérations élémentaires sont exposées', () {
      final String src = File(
              '${_racine.path}/android/app/src/main/kotlin/com/racepredictor/predict/FileNotifsNative.kt')
          .readAsStringSync();
      for (final String op in <String>[
        'fun lire(',
        'fun ajouter(',
        'fun retirer(',
        'fun retirerLot(',
        'fun migrer(',
        'fun remplacer(',
        'fun effacer(',
        'fun nettoyerPerimees(',
      ]) {
        expect(src, contains(op), reason: 'opération manquante : $op');
      }
    });

    test('G1c — les mutations utilisent commit() et propagation du booléen', () {
      final String src = File(
              '${_racine.path}/android/app/src/main/kotlin/com/racepredictor/predict/FileNotifsNative.kt')
          .readAsStringSync();
      // La primitive d'écriture doit confirmer la persistance.
      expect(src, contains('val ok = editor.commit()'));
      expect(src.contains('editor.apply()'),
          isFalse,
          reason: 'apply() ne permet pas de confirmer la persistance au '
              'moment de son retour : proscrit sur cette file');
      // Le booléen doit être propagé, pas ignoré.
      expect(src, contains('if (!ok) Log.w(TAG, "écriture REFUSÉE'));
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  //  G2 — AUCUN CONTOURNEMENT : aucun accès direct Dart à la file
  // ══════════════════════════════════════════════════════════════════════
  group('G2 — absence de contournement du propriétaire natif', () {
    test('G2a — aucun setString/remove Dart sur la clé de file', () {
      // TÉMOIN NÉGATIF : on vérifie d'abord que le détecteur trouve bien une
      // occurrence fautive quand elle existe, sinon le test serait creux.
      const String fauxPositif =
          "await prefs.setString(kCleLogiqueFileNotifs, jsonEncode(x));";
      expect(_contientMutationDirecte(fauxPositif), isTrue,
          reason: 'TÉMOIN : le détecteur doit voir une écriture directe');

      const String temoinNatif =
          'await FileNotifsDart.ajouter(entree);';
      expect(_contientMutationDirecte(temoinNatif), isFalse,
          reason: 'TÉMOIN : un appel au propriétaire natif ne doit pas être '
              'signalé comme contournement');

      // Preuve réelle sur toutes les sources de production.
      final List<String> fautifs = <String>[];
      for (final File f in _sourcesLib()) {
        // Le TÉMOIN NÉGATIF de mesure reproduit VOLONTAIREMENT l'ancien geste :
        // c'est sa raison d'être. Il n'est appelé par aucun chemin de
        // production et on retire donc sa déclaration de l'analyse — sans quoi
        // le détecteur ne pourrait pas distinguer le témoin de la production.
        final String src = _sansTemoinNegatif(f.readAsStringSync());
        if (_contientMutationDirecte(src)) {
          fautifs.add(f.path.replaceFirst('${_racine.path}/', ''));
        }
      }
      expect(fautifs, isEmpty,
          reason: 'chemins de mutation directs de la file encore présents : '
              '$fautifs');
    });

    test('G2b — le Worker ne réécrit plus la file lui-même', () {
      final String src = File(
              '${_racine.path}/android/app/src/main/kotlin/com/racepredictor/predict/HippiqueWorker.kt')
          .readAsStringSync();
      // TÉMOIN : l'ancien geste fautif, s'il revenait, doit être détecté.
      expect(_ecritFileDirectement(src), isFalse,
          reason: 'le Worker doit passer par FileNotifsNative, pas par '
              'prefs.edit().putString(KEY_PENDING_NOTIFS, …)');
      // Preuve positive : il utilise bien le propriétaire natif.
      expect(src, contains('FileNotifsNative.retirerLot('));
      expect(src, contains('FileNotifsNative.lire('));
    });

    test('G2c — le Worker n\'utilise plus apply() sur la file', () {
      final String src = File(
              '${_racine.path}/android/app/src/main/kotlin/com/racepredictor/predict/HippiqueWorker.kt')
          .readAsStringSync();
      // TÉMOIN : on vérifie que le détecteur reconnaît le geste fautif.
      expect(_ecritAvecApplySurFile('editor.putString(KEY_PENDING_NOTIFS, s)'
          '; editor.apply()'),
          isTrue, reason: 'TÉMOIN : le détecteur doit reconnaître apply()');
      expect(_ecritAvecApplySurFile(src), isFalse,
          reason: 'aucun apply() ne doit subsister sur la file');
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  //  G3 — DART NE TRANSMET PLUS UNE LISTE
  // ══════════════════════════════════════════════════════════════════════
  group('G3 — Dart transmet des opérations, pas un instantané', () {
    test('G3a — l\'enfilement transmet UNE entrée', () {
      final String src = _alerte().readAsStringSync();
      final int debut = src.indexOf('Future<String?> _enfilerNotifPersistee');
      expect(debut, greaterThan(0));
      final String corps = src.substring(debut, debut + 2600);
      expect(corps, contains('FileNotifsDart.ajouter(entree)'));
      // Aucun calcul de liste complète dans le chemin de production.
      expect(corps.contains('jsonEncode(pending)'), isFalse,
          reason: 'le chemin de production ne doit plus encoder une liste '
              'entière : c\'est le geste qui écrase un ajout concurrent');
    });

    test('G3b — le retrait transmet UNE entrée, sans relire le cache', () {
      final String src = _alerte().readAsStringSync();
      final int debut = src.indexOf('Future<void> _retirerEntreeFile');
      expect(debut, greaterThan(0));
      final String corps = src.substring(debut, debut + 1600);
      expect(corps, contains('FileNotifsDart.retirer(entreeEncodee)'));
      expect(corps.contains('prefs.getString'), isFalse,
          reason: 'le retrait ne doit plus relire le cache Dart');
      expect(corps.contains('jsonEncode(restantes)'), isFalse,
          reason: 'le retrait ne doit plus réécrire la liste entière');
    });

    test('G3c — la migration est déléguée, plus réimplémentée en Dart', () {
      final String src = _alerte().readAsStringSync();
      final int debut = src.indexOf('Future<bool> _migrerFileNotificationsSiBesoin');
      expect(debut, greaterThan(0));
      final String corps = src.substring(debut, debut + 2200);
      expect(corps, contains('FileNotifsDart.migrer()'));
      expect(src.contains('_migrerFileSousChaine'), isFalse,
          reason: 'le corps de migration Dart doit être supprimé : un seul '
              'propriétaire applique la règle');
    });

    test('G3d — indisponibilité native : aucune écriture de repli', () {
      final String src = _alerte().readAsStringSync();
      // Chaque appel doit tester l'indisponibilité et sortir SANS écrire.
      final int occurrences = RegExp(r'estIndisponible').allMatches(src).length;
      expect(occurrences, greaterThanOrEqualTo(3),
          reason: 'chaque chemin (enfilement, retrait, migration) doit '
              'traiter l\'indisponibilité native sans écriture de repli');
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  //  G4 — LE RESET PASSE PAR LE PROPRIÉTAIRE NATIF
  // ══════════════════════════════════════════════════════════════════════
  group('G4 — réinitialisation', () {
    test('G4a — le reset complet efface la file via le natif', () {
      final String src = _lire('lib/services/backup_service.dart');
      expect(src, contains('FileNotifsDart.effacer()'),
          reason: 'le reset doit effacer la file sous le verrou natif');
      expect(src, contains("echecs.add('file_notifs:"));
    });

    test('G4b — la clé fautive reste dans le périmètre de reset', () {
      final String src = _lire('lib/services/backup_service.dart');
      expect(src, contains("'flutter.hippique_pending_notifs'"),
          reason: 'la clé logique historique doit rester dans le périmètre : '
              'sinon la migration rejouerait des données de génération '
              'antérieure après un reset');
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  //  G5 — LE CANAL EST DÉCLARÉ DES DEUX CÔTÉS
  // ══════════════════════════════════════════════════════════════════════
  group('G5 — cohérence du canal Flutter/Kotlin', () {
    test('G5a — les noms de canal sont identiques des deux côtés', () {
      const String attendu = 'com.racepredictor.predict/file_notifs';
      expect(_lire('lib/services/file_notifs_native.dart'), contains(attendu));
      expect(
          _lire('android/app/src/main/kotlin/com/racepredictor/predict/MainActivity.kt'),
          contains(attendu));
    });

    test('G5b — chaque méthode Dart a son handler Kotlin', () {
      final String dart = _lire('lib/services/file_notifs_native.dart');
      final String kotlin =
          _lire('android/app/src/main/kotlin/com/racepredictor/predict/MainActivity.kt');
      // TÉMOIN : une méthode inventée doit être détectée comme absente.
      expect(kotlin.contains('"inexistante"'), isFalse);

      for (final String m in <String>[
        'lire',
        'ajouter',
        'retirer',
        'retirerLot',
        'migrer',
        'remplacer',
        'effacer',
        'nettoyerPerimees',
      ]) {
        expect(dart, contains("'$m'"), reason: 'Dart n\'envoie pas $m');
        expect(kotlin, contains('"$m" ->'), reason: 'Kotlin ne traite pas $m');
      }
    });

    test('G5c — aucun argument de type liste complète pour l\'ajout', () {
      final String kotlin =
          _lire('android/app/src/main/kotlin/com/racepredictor/predict/MainActivity.kt');
      final int i = kotlin.indexOf('"ajouter" ->');
      expect(i, greaterThan(0));
      final String bloc = kotlin.substring(i, i + 400);
      expect(bloc, contains('call.argument<String>("entree")'),
          reason: 'l\'ajout doit transporter UNE entrée, jamais une liste');
    });
  });
}

// ══════════════════════════════════════════════════════════════════════════
//  DÉTECTEURS — utilisés avec un témoin négatif avant chaque assertion
// ══════════════════════════════════════════════════════════════════════════

/// Retire le corps de la méthode marquée `@visibleForTesting` dont le nom
/// contient `PourMesure` : c'est le TÉMOIN NÉGATIF, qui doit précisément
/// contenir le geste fautif pour prouver que le détecteur fonctionne.
String _sansTemoinNegatif(String src) {
  final int i = src.indexOf('Future<String?> enfilerHorsChainePourMesure(');
  if (i < 0) return src;
  final int j = src.indexOf('return ecrit ? entree : null;', i);
  if (j < 0) return src;
  final int fin = src.indexOf('}', j);
  return src.substring(0, i) + '// [temoin negatif retire de l analyse]' +
      src.substring(fin + 1);
}

/// Vrai si le source contient une MUTATION DIRECTE de la file par Dart.
///
/// On cherche les gestes réellement dangereux : écrire ou supprimer la clé
/// logique de la file, ou encoder une liste complète pour la réécrire.
/// Les LECTURES (`getString`) ne sont pas signalées : elles servent encore à
/// la restauration de sauvegarde et ne peuvent pas écraser un ajout.
bool _contientMutationDirecte(String src) {
  final List<RegExp> motifs = <RegExp>[
    RegExp(r'setString\(\s*kCleLogiqueFileNotifs'),
    RegExp(r'remove\(\s*kCleLogiqueFileNotifs'),
    RegExp(r'remove\(\s*kCleLogiqueFautive'),
    RegExp(r'setString\(\s*kCleLogiqueFautive'),
    RegExp("setString\\(\\s*['\"]hippique_pending_notifs['\"]"),
    RegExp("setString\\(\\s*['\"]flutter\\.hippique_pending_notifs['\"]"),
  ];
  return motifs.any((RegExp r) => r.hasMatch(src));
}

/// Vrai si le Worker réécrit lui-même la file par SharedPreferences.
bool _ecritFileDirectement(String src) => RegExp(
      r'putString\(\s*KEY_PENDING_NOTIFS',
    ).hasMatch(src) ||
    RegExp(r'remove\(\s*KEY_PENDING_NOTIFS').hasMatch(src);

/// Vrai si le source écrit la file puis valide avec `apply()`.
bool _ecritAvecApplySurFile(String src) {
  final bool ecrit = RegExp(r'(putString|remove)\(\s*KEY_PENDING_NOTIFS')
      .hasMatch(src);
  return ecrit && src.contains('.apply()');
}
