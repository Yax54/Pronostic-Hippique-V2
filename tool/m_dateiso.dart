// Quantification MESURÉE de la cascade _dateIso.
// On ne teste pas la fonction en isolation : on mesure ce que les PRODUCTEURS
// réels lui transmettent, et ce que les CONSOMMATEURS en déduisent.
import 'dart:convert';
import 'dart:io';

Future<void> main() async {
  // Les 5 dates réellement présentes dans test/fixtures_corpus/manifest.json.
  final List<dynamic> man = jsonDecode(
      File('test/fixtures_corpus/manifest.json').readAsStringSync()) as List<dynamic>;
  final Set<String> dates = <String>{
    for (final dynamic e in man) (e as Map<String, dynamic>)['date'] as String,
  };
  print('DATES DU CORPUS (format producteur DDMMYYYY) : ${dates.toList()..sort()}');
  print('');

  int total = 0;
  int luesAnneeDabord = 0;   // interprétation AAAAMMJJ (correcte)
  int luesJourDabord = 0;    // interprétation JJMMAAAA (le défaut historique)
  int ambigues = 0;
  int illisibles = 0;

  for (final String d in dates) {
    total++;
    // Reproduit EXACTEMENT la logique de _dateIso, sans l'importer (privée).
    final String? a = _anneeDabord(d);
    final String? j = _jourDabord(d);
    final String verdict;
    if (a != null && j == null) { verdict = 'AAAAMMJJ seul valide'; luesAnneeDabord++; }
    else if (j != null && a == null) { verdict = 'JJMMAAAA seul valide'; luesJourDabord++; }
    else if (a != null && j != null) { verdict = 'AMBIGU (les deux)'; ambigues++; }
    else { verdict = 'ILLISIBLE'; illisibles++; }
    print('  $d -> anneeDabord=${a ?? "null"} jourDabord=${j ?? "null"} => $verdict');
  }

  print('');
  print('BILAN sur $total date(s) :');
  print('  lisibles par la SEULE lecture AAAAMMJJ : $luesAnneeDabord');
  print('  lisibles par la SEULE lecture JJMMAAAA : $luesJourDabord'
      '  <-- c est le format REEL des producteurs');
  print('  ambigues (même résultat des deux lectures) : $ambigues');
  print('  illisibles : $illisibles');
  print('');
  print('INTERPRÉTATION : pour $luesJourDabord/$total dates, la lecture');
  print('AAAAMMJJ échouait. AVANT correction, _dateIso rendait null, donc :');
  print('  - CorpusPerformances.cleCourse() retombait sur la chaîne BRUTE ;');
  print('  - id_course des observations était stocké en JJMMAAAA|R|C ;');
  print('  - et les lecteurs cherchant AAAA-MM-JJ|R|C ne trouvaient RIEN.');
}

String? _anneeDabord(String s) {
  if (s.length != 8) return null;
  final int? a = int.tryParse(s.substring(0, 4));
  final int? m = int.tryParse(s.substring(4, 6));
  final int? j = int.tryParse(s.substring(6, 8));
  if (a == null || m == null || j == null) return null;
  if (a < 1900 || a > 2999) return null;
  if (m < 1 || m > 12 || j < 1 || j > 31) return null;
  return '${s.substring(0, 4)}-${s.substring(4, 6)}-${s.substring(6, 8)}';
}

String? _jourDabord(String s) {
  if (s.length != 8) return null;
  final int? j = int.tryParse(s.substring(0, 2));
  final int? m = int.tryParse(s.substring(2, 4));
  final int? a = int.tryParse(s.substring(4, 8));
  if (a == null || m == null || j == null) return null;
  if (a < 1900 || a > 2999) return null;
  if (m < 1 || m > 12 || j < 1 || j > 31) return null;
  return '${s.substring(4, 8)}-${s.substring(2, 4)}-${s.substring(0, 2)}';
}
