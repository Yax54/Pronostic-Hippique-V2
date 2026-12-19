// ══════════════════════════════════════════════════════════════════════════
// R21 §6/§8 — G.63 : CORRESPONDANCE BIDIRECTIONNELLE DU CANAL `file_notifs`
//
// POURQUOI CE FICHIER EXISTE
//
//   `test/audit/r21_t7_proprietaire_natif_test.dart` (G5b) vérifie UN SEUL SENS
//   de la correspondance : « chaque méthode Dart a son handler Kotlin ». L'autre
//   sens n'était gardé par rien.
//
//   C'est exactement par cette porte que le défaut est passé : `dbadada` a
//   retiré `FileNotifsNative.etatPersisteSousVerrou` en même temps que la
//   branche Dart correspondante, mais a LAISSÉ la branche Kotlin
//   `"etatPersiste" ->` dans `MainActivity.kt`. Résultat mesuré :
//     MainActivity.kt:324:50 Unresolved reference 'etatPersisteSousVerrou'
//   soit une compilation Android cassée, sans qu'AUCUN test Dart ne devienne
//   rouge. Un garde à sens unique ne voit pas un orphelin.
//
// CE QUE CE FICHIER PROUVE
//
//   Les TROIS listes d'opérations du canal — Dart (`_appeler('…')`), Kotlin
//   (`"…" ->` dans le bloc `FILE_NOTIFS_CHANNEL`) et le double de test
//   (`case '…':`) — sont ÉGALES comme ensembles. Toute divergence, dans
//   quelque sens que ce soit, fait échouer le test.
//
// CE QU'IL NE PROUVE PAS
//
//   • Il lit le CODE SOURCE, pas le comportement d'exécution du verrou.
//   • Il ne dit rien d'un canal `MethodChannel` AUTRE que `file_notifs`.
//   • Une branche Kotlin dont le corps n'appellerait rien resterait « présente » :
//     c'est un garde de NOM, pas de sémantique. La sémantique est couverte par
//     r21_t7 / r21_t8 et par le harnais JVM.
//
// TÉMOINS NÉGATIFS
//
//   Chaque détecteur est d'abord exercé sur une entrée fautive CONSTRUITE, pour
//   qu'un test vert ne soit pas creux. Un détecteur qui ne détecte jamais rien
//   passerait au vert sur du code parfait comme sur du code cassé.
// ══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Racine du dépôt, résolue depuis le répertoire de travail des tests.
final Directory _racine = Directory.current;

String _lire(String chemin) =>
    File('${_racine.path}/$chemin').readAsStringSync();

const String _cheminMain =
    'android/app/src/main/kotlin/com/racepredictor/predict/MainActivity.kt';
const String _cheminNatif =
    'android/app/src/main/kotlin/com/racepredictor/predict/FileNotifsNative.kt';
const String _cheminDart = 'lib/services/file_notifs_native.dart';
const String _cheminDouble = 'test/support/double_canal_file_notifs.dart';

/// Retire les commentaires d'un source Kotlin ou Dart.
///
/// Nécessaire ici : les commentaires de justification CITENT légitimement les
/// noms supprimés (`etatPersiste`, `etatPersisteSousVerrou`). Sans ce retrait,
/// une recherche de nom sur le source brut trouverait la justification de la
/// suppression et conclurait à tort que le code est encore là.
String _sansCommentaires(String src) {
  final StringBuffer out = StringBuffer();
  bool dansBloc = false;
  for (final String ligne in src.split('\n')) {
    final String t = ligne.trimLeft();
    if (dansBloc) {
      if (t.contains('*/')) dansBloc = false;
      continue;
    }
    if (t.startsWith('/*')) {
      if (!t.contains('*/')) dansBloc = true;
      continue;
    }
    if (t.startsWith('//') || t.startsWith('*')) continue;
    out.writeln(ligne);
  }
  return out.toString();
}

/// Extrait le bloc `when` du canal `file_notifs` dans `MainActivity.kt`.
///
/// Bornes mesurées : de l'ouverture `MethodChannel(…, FILE_NOTIFS_CHANNEL)`
/// jusqu'au `else -> result.notImplemented()` du même `when`.
String _blocCanalKotlin(String source) {
  final String code = _sansCommentaires(source);
  final int debut = code.indexOf('FILE_NOTIFS_CHANNEL)');
  if (debut < 0) return '';
  final int fin = code.indexOf('else -> result.notImplemented()', debut);
  if (fin < 0) return '';
  return code.substring(debut, fin);
}

/// Noms d'opérations déclarés côté Kotlin : `"nom" ->`.
Set<String> _operationsKotlin(String source) {
  final String bloc = _blocCanalKotlin(source);
  return RegExp(r'"([a-zA-Z0-9_]+)"\s*->')
      .allMatches(bloc)
      .map((RegExpMatch m) => m.group(1)!)
      .toSet();
}

/// Noms d'opérations envoyées côté Dart : `_appeler('nom'`.
Set<String> _operationsDart(String source) {
  final String code = _sansCommentaires(source);
  return RegExp(r"_appeler\(\s*'([a-zA-Z0-9_]+)'")
      .allMatches(code)
      .map((RegExpMatch m) => m.group(1)!)
      .toSet();
}

/// Noms d'opérations simulées par le double de test : `case 'nom':`.
Set<String> _operationsDouble(String source) {
  final String code = _sansCommentaires(source);
  return RegExp(r"case\s*'([a-zA-Z0-9_]+)'\s*:")
      .allMatches(code)
      .map((RegExpMatch m) => m.group(1)!)
      .toSet();
}

void main() {
  // ══════════════════════════════════════════════════════════════════════
  //  K — LA SUPPRESSION G.63 EST COMPLÈTE ET DÉFINITIVE
  // ══════════════════════════════════════════════════════════════════════
  group('K — `etatPersiste` / `etatPersisteSousVerrou` absents du code', () {
    test('K1 — aucune branche Kotlin orpheline dans MainActivity.kt', () {
      final Set<String> kotlin = _operationsKotlin(_lire(_cheminMain));
      expect(kotlin, isNotEmpty,
          reason: 'TÉMOIN : l\'extraction doit trouver des branches, sinon '
              'un ensemble vide rendrait l\'absence triviale');
      expect(kotlin.contains('etatPersiste'), isFalse,
          reason: 'la branche orpheline qui cassait la compilation Android '
              'est encore présente');
      // Le nom de la fonction native supprimée ne doit plus être RÉFÉRENCÉ.
      final String code = _sansCommentaires(_lire(_cheminMain));
      expect(code.contains('etatPersisteSousVerrou'), isFalse,
          reason: 'appel résiduel à une méthode native supprimée');
    });

    test('K2 — la méthode Dart `etatPersiste()` est supprimée', () {
      final String code = _sansCommentaires(_lire(_cheminDart));
      expect(code.contains('etatPersiste'), isFalse,
          reason: 'le client Dart de la méthode supprimée subsiste');

      // POINT D'ENTRÉE UNIQUE. `etatPersiste()` était la SEULE opération à
      // appeler `_canal.invokeMethod` directement, court-circuitant `_appeler`
      // et donc sa normalisation des réponses. Sa suppression doit ramener le
      // fichier à UNE seule invocation, celle de `_appeler`.
      //
      // C'est cette propriété qui garantit que `etatPersiste` ne peut pas
      // revenir discrètement sous forme d'un second chemin d'accès au canal.
      final int nbInvoke = 'invokeMethod'.allMatches(code).length;
      expect(nbInvoke, 1,
          reason: 'un seul point d\'entrée attendu (`_appeler`) ; mesuré : '
              '$nbInvoke. Un second invokeMethod serait un contournement de la '
              'normalisation des réponses');
      expect(code.split('static Future<ResultatFileNative> _appeler(').length,
          2,
          reason: 'TÉMOIN : `_appeler` doit exister exactement une fois');

      expect(_operationsDart(_lire(_cheminDart)).contains('etatPersistance'),
          isTrue,
          reason: 'TÉMOIN : les opérations réelles doivent être visibles');
    });

    test('K3 — le double de test ne simule plus `etatPersiste`', () {
      final Set<String> double_ = _operationsDouble(_lire(_cheminDouble));
      expect(double_, isNotEmpty, reason: 'TÉMOIN : extraction non vide');
      expect(double_.contains('etatPersiste'), isFalse,
          reason: 'le double simulerait une méthode qui n\'existe plus');
      expect(double_.contains('etatPersistance'), isTrue,
          reason: 'TÉMOIN : les opérations réelles doivent rester simulées');
    });

    test('K4 — la fonction native `etatPersisteSousVerrou` n\'est pas de retour',
        () {
      final String code = _sansCommentaires(_lire(_cheminNatif));
      expect(code.contains('etatPersisteSousVerrou'), isFalse,
          reason: 'la fonction supprimée par dbadada ne doit PAS être '
              'restaurée : elle rendait une valeur issue de `mMap`, qui n\'est '
              'pas une preuve de persistance (R21 §6/§8)');
      // TÉMOIN : le fichier doit bien contenir du code réel.
      expect(code.contains('fun etatPersistance('), isTrue);
      expect(code.contains('fun reparerApresRefus('), isTrue);
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  //  B — CORRESPONDANCE BIDIRECTIONNELLE DES TROIS LISTES
  // ══════════════════════════════════════════════════════════════════════
  group('B — Dart, Kotlin et le double déclarent le MÊME ensemble', () {
    test('B1 — trois ensembles égaux (ni orphelin, ni méthode fantôme)', () {
      final Set<String> dart = _operationsDart(_lire(_cheminDart));
      final Set<String> kotlin = _operationsKotlin(_lire(_cheminMain));
      final Set<String> double_ = _operationsDouble(_lire(_cheminDouble));

      expect(dart, isNotEmpty);
      expect(kotlin, isNotEmpty);

      // SENS 1 (déjà couvert par G5b, revérifié ici) : toute méthode Dart a
      // son handler Kotlin.
      expect(kotlin.containsAll(dart), isTrue,
          reason: 'méthodes Dart sans handler Kotlin : '
              '${dart.difference(kotlin).toList()..sort()}');

      // SENS 2 (LE SENS QUI MANQUAIT) : tout handler Kotlin a son client Dart.
      expect(dart.containsAll(kotlin), isTrue,
          reason: 'handlers Kotlin sans client Dart — c\'est un ORPHELIN, '
              'exactement la cause du défaut G.63 : '
              '${kotlin.difference(dart).toList()..sort()}');

      // Le double doit couvrir exactement le même ensemble.
      expect(double_.containsAll(dart), isTrue,
          reason: 'opérations non simulées : '
              '${dart.difference(double_).toList()..sort()}');
      expect(dart.containsAll(double_), isTrue,
          reason: 'le double simule des opérations inexistantes : '
              '${double_.difference(dart).toList()..sort()}');
    });

    test('B2 — les opérations R21 de persistance réelle sont toujours là', () {
      final Set<String> dart = _operationsDart(_lire(_cheminDart));
      final Set<String> kotlin = _operationsKotlin(_lire(_cheminMain));
      final Set<String> double_ = _operationsDouble(_lire(_cheminDouble));

      for (final String op in <String>[
        'lire',
        'ajouter',
        'retirer',
        'retirerLot',
        'migrer',
        'remplacer',
        'effacer',
        'nettoyerPerimees',
        'etatPersistance',
        'reparerApresRefus',
      ]) {
        expect(dart.contains(op), isTrue, reason: 'Dart : $op manquante');
        expect(kotlin.contains(op), isTrue, reason: 'Kotlin : $op manquante');
        expect(double_.contains(op), isTrue, reason: 'double : $op manquant');
      }
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  //  P — LES PROTECTIONS R21 NE SONT PAS AFFAIBLIES PAR LA SUPPRESSION
  // ══════════════════════════════════════════════════════════════════════
  group('P — protections R21 intactes après G.63', () {
    test('P1 — verrou unique, commit() propagé, refus explicite', () {
      final String code = _sansCommentaires(_lire(_cheminNatif));

      // Verrou unique STATIQUE et réentrant.
      expect(code, contains('private val verrou = ReentrantLock()'));
      // Toute écriture confirme la persistance et propage le booléen.
      expect(code, contains('val ok = editor.commit()'));
      expect(code.contains('editor.apply()'), isFalse,
          reason: 'apply() ne confirme pas la persistance : proscrit');
      expect(code, contains('if (!ok) Log.w(TAG, "écriture REFUSÉE'));
      // Garde d'incertitude : aucune écriture acceptée sous incertitude.
      expect(code, contains('private fun refusSiIncertain()'));
      expect(code, contains('private fun ecrireSousVerrou('));
      expect(code, contains('private fun lireSousVerrou('));
    });

    test('P2 — `etatPersistance` ne confirme JAMAIS de persistance', () {
      final String code = _sansCommentaires(_lire(_cheminNatif));
      final int i = code.indexOf('fun etatPersistance(');
      expect(i, greaterThan(0));
      final String corps = code.substring(i, i + 900);
      expect(corps, contains('ok = false'),
          reason: 'etatPersistance doit rendre ok=false TOUJOURS : une lecture '
              'ne confirme aucune persistance');
    });
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T — TÉMOINS NÉGATIFS : LES DÉTECTEURS DÉTECTENT VRAIMENT
  // ══════════════════════════════════════════════════════════════════════
  group('T — témoins négatifs des détecteurs', () {
    test('T1 — une branche Kotlin orpheline SERAIT détectée', () {
      // Reproduction exacte du défaut G.63 : handler Kotlin sans client Dart.
      const String kotlinFautif = '''
        MethodChannel(messenger, FILE_NOTIFS_CHANNEL).setMethodCallHandler {
            when (call.method) {
                "lire" -> { result.success(1) }
                "etatPersiste" -> {
                    result.success(FileNotifsNative.etatPersisteSousVerrou(ctx))
                }
                else -> result.notImplemented()
            }
        }
      ''';
      final Set<String> trouve = _operationsKotlin(kotlinFautif);
      expect(trouve.contains('etatPersiste'), isTrue,
          reason: 'TÉMOIN : le détecteur doit voir la branche orpheline, '
              'sinon le test K1 serait creux');
      expect(trouve.contains('lire'), isTrue);
    });

    test('T2 — une méthode Dart résiduelle SERAIT détectée', () {
      const String dartFautif = '''
        static Future<ResultatFileNative> lire() => _appeler('lire');
        static Future<String?> etatPersiste() async =>
            await _canal.invokeMethod<Object?>('etatPersiste');
      ''';
      final Set<String> trouve = _operationsDart(dartFautif);
      expect(trouve.contains('lire'), isTrue);
      // `etatPersiste` n'utilisait PAS `_appeler` : il faut donc aussi le
      // détecteur de code brut, sinon ce témoin passerait au vert à tort.
      expect(_sansCommentaires(dartFautif).contains('etatPersiste'), isTrue,
          reason: 'TÉMOIN : la recherche brute doit voir le nom');
    });

    test('T3 — un commentaire citant le nom supprimé n\'est PAS un résidu',
        () {
      // Garantit que K1/K2/K4 ne se déclenchent pas sur leur propre
      // justification : le retrait des commentaires doit être effectif.
      const String avecCommentaire = '''
        // ★ R21 §6/§8 — BRANCHE `etatPersiste` SUPPRIMÉE (G.63).
        /* etatPersisteSousVerrou n'existe plus */
        fun lire(): Resultat = Resultat(ok = true)
      ''';
      final String code = _sansCommentaires(avecCommentaire);
      expect(code.contains('etatPersiste'), isFalse,
          reason: 'TÉMOIN : le commentaire ne doit plus être visible');
      expect(code.contains('fun lire('), isTrue,
          reason: 'TÉMOIN : le code réel doit rester');
    });
  });
}
