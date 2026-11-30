// ════════════════════════════════════════════════════════════════════════════
// R21 tour 6 — §3 : INVENTAIRE AUTOMATISÉ DES DONNÉES PERSISTANTES
//
// BUT : produire, par MESURE et non par lecture approximative, la liste des
// clés persistées par l'application et leur statut vis-à-vis du périmètre de
// réinitialisation complet. Le résultat est écrit dans un fichier pour être
// consolidé hors test.
//
// CE QUE CE TEST PROUVE : l'état réel du périmètre (`clesSauvegardeesPourTest`),
// comparé à une extraction statique des clés citées dans `lib/`.
// CE QU'IL NE PROUVE PAS : qu'une clé citée dans `lib/` est réellement écrite
// (une constante peut être déclarée sans être persistée). La colonne
// « citée » est donc un SUR-ENSEMBLE, et l'écart doit être examiné à la main.
// ════════════════════════════════════════════════════════════════════════════
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/backup_service.dart';

void main() {
  test('inventaire des clés persistantes vs périmètre de reset', () {
    final List<String> perimetre = BackupService.clesSauvegardeesPourTest();
    final Set<String> dansPerimetre = perimetre.toSet();

    // Extraction statique : toutes les chaînes qui RESSEMBLENT à une clé de
    // persistance, dans lib/ uniquement (jamais dans test/ ou tool/).
    final RegExp cleCandidate =
        RegExp(r"'([a-z][a-z0-9_]{3,}_v[0-9]+[a-z0-9_]*)'");
    final Map<String, Set<String>> occurrences = <String, Set<String>>{};

    final Directory lib = Directory('lib');
    expect(lib.existsSync(), isTrue);
    for (final FileSystemEntity f in lib.listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final String contenu = f.readAsStringSync();
      for (final RegExpMatch m in cleCandidate.allMatches(contenu)) {
        final String cle = m.group(1)!;
        occurrences.putIfAbsent(cle, () => <String>{}).add(f.path);
      }
    }

    final List<String> citees = occurrences.keys.toList()..sort();
    final List<String> horsPerimetre =
        citees.where((c) => !dansPerimetre.contains(c)).toList()..sort();
    final List<String> perimetreSansCitation =
        perimetre.where((c) => !occurrences.containsKey(c)).toList()..sort();

    final StringBuffer sb = StringBuffer();
    sb.writeln('PERIMETRE_RESET=${perimetre.length}');
    sb.writeln('CLES_CITEES_DANS_LIB=${citees.length}');
    sb.writeln('HORS_PERIMETRE=${horsPerimetre.length}');
    sb.writeln('PERIMETRE_SANS_CITATION=${perimetreSansCitation.length}');
    sb.writeln();
    sb.writeln('--- HORS PERIMETRE (citees dans lib/, absentes du reset) ---');
    for (final String c in horsPerimetre) {
      sb.writeln('$c\t${occurrences[c]!.join(",")}');
    }
    sb.writeln();
    sb.writeln('--- DANS PERIMETRE (ordre reel du reset) ---');
    for (int i = 0; i < perimetre.length; i++) {
      sb.writeln('${i + 1}\t${perimetre[i]}');
    }
    File('/tmp/inventaire_cles.txt').writeAsStringSync(sb.toString());

    // Le test ne juge pas la conformité : il CONSTATE et exporte. Une clé hors
    // périmètre n'est pas nécessairement un défaut (réglage, cache, donnée
    // externe). C'est l'examen de la liste qui décide.
    expect(perimetre.length, greaterThan(0));
    expect(citees.length, greaterThan(0));
  });
}
