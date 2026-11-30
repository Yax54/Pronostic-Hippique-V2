// ══════════════════════════════════════════════════════════════════════════
// R21 §5 — INTEROPÉRABILITÉ RÉELLE Dart → Kotlin.
//
// Ce test ÉCRIT un fichier contenant des entrées produites par le VRAI module
// `notif_file_v2.dart`, pour qu'un harnais Kotlin les relise ensuite.
// C'est une preuve d'intégration entre les deux langages, pas une simulation.
//
// Ce que cela prouve   : un contenu sérialisé par Dart est décodable par la
//                        logique Kotlin du Worker, sans perte.
// Ce que cela ne prouve PAS : l'émission réelle d'une notification Android.
// ══════════════════════════════════════════════════════════════════════════
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/services/notif_file_v2.dart';

void main() {
  test('produit le corpus d\'interopérabilité pour Kotlin', () {
    // Contenus volontairement hostiles.
    final cas = <String, String>{
      'pipe': 'Cote | 3.5 | 4.1',
      'newline': 'Ligne 1\nLigne 2',
      'crlf': 'A\r\nB',
      'accents': 'Départ imminent à Évry — favori',
      'emoji': '🏇 Gagnant 🎉',
      'json': '{"a":1,"b":[2,3]}',
      'tab': 'a\tb',
      'quotes': 'Il dit "ok" et \'oui\'',
      'backslash': r'C:\temp\x',
      'vide': '',
      'unicode': '日本語 éàü ñ',
    };

    final entrees = <String>[];
    var idSeq = 1000;
    for (final e in cas.entries) {
      entrees.add(EntreeNotifV2(
        id: idSeq++,
        cat: CatNotif.favori,
        titre: 'T-${e.key}',
        message: e.value,
        timestampMs: 1700000000000 + idSeq,
      ).encoder());
    }
    // Une entrée par catégorie, pour vérifier le contrat de noms.
    var idCat = 2000;
    for (final cat in CatNotif.values) {
      entrees.add(EntreeNotifV2(
        id: idCat++,
        cat: cat,
        titre: 'cat-${cat.name}',
        message: 'm-${cat.name}',
        timestampMs: 1700000000000,
      ).encoder());
    }
    // Deux entrées hétérogènes.
    entrees.add('999|Titre hérité|Message hérité|1699999999999');

    final fichier = File('/home/user/flutter_app/tool/preuves_kotlin/corpus_interop.json');
    fichier.writeAsStringSync(jsonEncode({
      'generePar': 'test/audit/r21_interop_dart_kotlin_test.dart',
      'attendu': cas,          // contenu exact que Kotlin doit retrouver
      'entrees': entrees,
    }));

    expect(fichier.existsSync(), isTrue);
    expect(entrees.length, cas.length + CatNotif.values.length + 1);
    // ignore: avoid_print
    print('corpus écrit : ${entrees.length} entrées → ${fichier.path}');
  });
}
