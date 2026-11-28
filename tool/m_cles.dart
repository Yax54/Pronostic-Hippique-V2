import 'package:pronostic_hippique/data/connaissances/_core/identifiants.dart' as ident;

void main() {
  const String d = '2026-12-05';
  // 3 graphies du MÊME hippodrome, mesurées dans les producteurs réels.
  final List<String> graphies = <String>[
    'VINCENNES',
    'PARIS-VINCENNES',
    'HIPPODROME DE PARIS-VINCENNES',
  ];
  print('=== ESPACE TECHNIQUE : Identifiants.cleCourse (avec hippodrome) ===');
  for (final g in graphies) {
    print('  $g  -> ${ident.cleCourse(dateCourse: d, reunion: 1, course: 4, hippodrome: g)}');
  }
  print('');
  print('=== clé avec hippodrome VIDE (producteur qui ne le connaît pas) ===');
  print('  (vide) -> ${ident.cleCourse(dateCourse: d, reunion: 1, course: 4, hippodrome: '')}');
  print('  null   -> ${ident.cleCourse(dateCourse: d, reunion: 1, course: 4)}');
  print('');
  print('=== ESPACE IDENTITÉ : Identifiants.cleCourseIdentite (sans hippodrome) ===');
  for (final g in graphies) {
    print('  $g  -> ${ident.cleCourseIdentite(dateCourse: d, reunion: 1, course: 4)}');
  }
  print('  (vide) -> ${ident.cleCourseIdentite(dateCourse: d, reunion: 1, course: 4)}');
  print('');
  print('=== CORPUS : CorpusPerformances.cleCourse (forme brute, PAS un hash) ===');
  print('  JJMMAAAA -> ${ident.cleCourse(dateCourse: '05122026', reunion: 1, course: 4, hippodrome: '')}');
}
