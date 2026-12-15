# Génère le test de reproduction « places payées » à partir du harnais
# d'écran réel existant (a0_04), sans modifier ce dernier.
src = open('/home/user/flutter_app/test/a0_04_p1_p4_mes_paris_fonctionnel_test.dart', encoding='utf-8').read()
pre = src[src.index("import 'dart:convert';"):src.index("void main() {")]
a = pre.index("/// Arrivée officielle servie")
b = pre.index("/// Rapports définitifs PMU réellement attendus")
participants = '''/// Arrivée servie : TOUS les chevaux ayant couru, dans l'ordre. Les inscrits
/// sont ces chevaux PLUS les non-partants.
List<int> gArrivee = <int>[7, 4, 2, 9, 1];
List<int> gNonPartants = <int>[];

String _corpsParticipants() => json.encode({
      'participants': <Map<String, dynamic>>[
        for (var i = 0; i < gArrivee.length; i++)
          {
            'numPmu': gArrivee[i],
            'nom': 'CHEVAL_${gArrivee[i]}',
            'statut': 'PARTANT',
            'ordreArrivee': i + 1,
          },
        for (final n in gNonPartants)
          {'numPmu': n, 'nom': 'CHEVAL_$n', 'statut': 'NON_PARTANT'},
      ],
    });

'''
pre = pre[:a] + participants + pre[b:]
entete = '''// É10 renforcée — NOMBRE DE PLACES PAYÉES AU SIMPLE PLACÉ (Mes Paris).
//
// Règlement des paris (l. 1251-1258) : un Simple Placé est payé si le cheval
// occupe l'une des DEUX premières places quand la course compte de 4 à 7
// chevaux INSCRITS, l'une des TROIS premières à partir de 8 inscrits.
//
// DÉFAUT REPRODUIT (journal E10_PLACES_PAYEES_AVANT_correction.log) :
// `mes_paris_screen.dart` calculait le nombre de places sur
// `course.numerosJoues.length` — le nombre de chevaux JOUÉS, soit 1 pour un
// pari simple — et non sur le champ de la course. Un Simple Placé n'était donc
// jamais payé à la 3e place, quel que soit le nombre d'inscrits. La branche
// Gagnant+Placé prenait, elle, toujours les 3 premiers, même de 4 à 7 inscrits.
//
// Ces tests montent le VÉRITABLE `MesPariScreen` (harnais de
// `a0_04_p1_p4_mes_paris_fonctionnel_test.dart`, réseau PMU simulé) et
// observent ce que l'écran ÉCRIT : `TrackedCourse.isGagne` et la prédiction du
// Profil.
//
//   PL-01  10 inscrits, cheval 3e, Simple Placé  → PLACÉ      (défaut : perdu)
//   PL-02   7 inscrits, cheval 3e, Simple Placé  → non placé
//   PL-03   7 inscrits, cheval 2e, Simple Placé  → PLACÉ
//   PL-04   8 inscrits dont 1 non-partant, 3e    → PLACÉ (on compte les inscrits)
//   PL-05   7 inscrits, cheval 3e, Gagnant+Placé → non placé  (défaut : gagné)
//   PL-06  10 inscrits, cheval 3e, Gagnant+Placé → placé ; P1 préservée
//   PL-07  10 inscrits, cheval 4e, Simple Placé  → non placé
'''
tests = r'''
typedef Issue = ({bool? isGagne, bool? isCorrect, String? message});

/// Joue le scénario sur l'écran réel et rend ce que l'écran a écrit.
Future<Issue> _jouer(
  WidgetTester tester, {
  required String typePari,
  required List<int> arrivee,
  List<int> nonPartants = const <int>[],
}) async {
  gArrivee = arrivee;
  gNonPartants = nonPartants;
  final dep = DateTime.now().subtract(const Duration(minutes: 60));
  final pred = _pred(typePari, id: 'p_1');
  await _preparer(tester, preds: <UserPrediction>[pred]);
  SharedPreferences.setMockInitialValues({
    ..._prefs(preds: <UserPrediction>[pred]),
    'tracked_courses_v1': <String>[
      json.encode(_suivi(dep, typePari: typePari).toJson()),
    ],
  });
  await AlertService.instance.recharger();
  expect(AlertService.instance.trackedCourses.values.first.isGagne, isNull,
      reason: 'TÉMOIN : aucun résultat préexistant');

  late PmuProvider pmu;
  await _avecPmu(rapportsVides: true, () async {
    pmu = PmuProvider();
    await pmu.reloadPredictions();
    await _monterMesParis(tester, pmu);
  });
  expect(find.text('CHEVAL_$kNumeroCheval'), findsWidgets,
      reason: 'TÉMOIN : la carte de la course suivie est rendue');

  final tc = AlertService.instance.trackedCourses.values.first;
  final apres = pmu.predictions.firstWhere((p) => p.id == 'p_1');
  final Issue issue = (
    isGagne: tc.isGagne,
    isCorrect: apres.isCorrect,
    message: tc.messageResultat,
  );
  // ignore: avoid_print
  print('MESURE $typePari | inscrits=${arrivee.length + nonPartants.length} '
      '| rang du n°$kNumeroCheval=${arrivee.indexOf(kNumeroCheval) + 1} '
      '| isGagne=${issue.isGagne} | isCorrect=${issue.isCorrect} '
      '| message=${issue.message}');
  await _demonter(tester);
  return issue;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('PL-01 — 10 inscrits, 3e : le Simple Placé est PAYÉ',
      (tester) async {
    final r = await _jouer(tester,
        typePari: 'Simple Placé', arrivee: [4, 2, 7, 9, 1, 3, 5, 6, 8, 10]);
    expect(r.isGagne, isTrue,
        reason: '8 inscrits et plus : les trois premiers sont payés');
    expect(r.isCorrect, isTrue);
    expect(r.message, contains('Placé'));
  });

  testWidgets('PL-02 — 7 inscrits, 3e : le Simple Placé n\'est PAS payé',
      (tester) async {
    final r = await _jouer(tester,
        typePari: 'Simple Placé', arrivee: [4, 2, 7, 1, 3, 5, 6]);
    expect(r.isGagne, isFalse,
        reason: 'de 4 à 7 inscrits : seuls les deux premiers sont payés');
    expect(r.isCorrect, isFalse);
  });

  testWidgets('PL-03 — 7 inscrits, 2e : le Simple Placé est payé',
      (tester) async {
    final r = await _jouer(tester,
        typePari: 'Simple Placé', arrivee: [4, 7, 2, 1, 3, 5, 6]);
    expect(r.isGagne, isTrue);
    expect(r.isCorrect, isTrue);
  });

  testWidgets(
      'PL-04 — 8 inscrits dont un non-partant, 3e : payé (on compte les '
      'inscrits, pas les partants)', (tester) async {
    final r = await _jouer(tester,
        typePari: 'Simple Placé',
        arrivee: [4, 2, 7, 1, 3, 5, 6],
        nonPartants: [8]);
    expect(r.isGagne, isTrue,
        reason: 'le règlement compte les chevaux inscrits sur la liste '
            'officielle : 8, donc trois places');
  });

  testWidgets('PL-05 — 7 inscrits, 3e : le Gagnant+Placé n\'est PAS placé',
      (tester) async {
    final r = await _jouer(tester,
        typePari: 'Gagnant+Placé', arrivee: [4, 2, 7, 1, 3, 5, 6]);
    expect(r.isGagne, isFalse,
        reason: 'de 4 à 7 inscrits, la 3e place ne paie pas le Placé');
    expect(r.isCorrect, isNull,
        reason: 'P1 préservée : aucune écriture financière pour un G+P');
  });

  testWidgets('PL-06 — 10 inscrits, 3e : Gagnant+Placé placé, P1 préservée',
      (tester) async {
    final r = await _jouer(tester,
        typePari: 'Gagnant+Placé', arrivee: [4, 2, 7, 9, 1, 3, 5, 6, 8, 10]);
    expect(r.isGagne, isTrue);
    expect(r.isCorrect, isNull,
        reason: 'P1 préservée : aucune écriture financière pour un G+P');
  });

  testWidgets('PL-07 — 10 inscrits, 4e : le Simple Placé n\'est pas payé',
      (tester) async {
    final r = await _jouer(tester,
        typePari: 'Simple Placé', arrivee: [4, 2, 9, 7, 1, 3, 5, 6, 8, 10]);
    expect(r.isGagne, isFalse);
    expect(r.isCorrect, isFalse);
  });
}
'''
open('/home/user/flutter_app/test/e10_places_payees_simple_place_test.dart', 'w', encoding='utf-8').write(entete + pre + tests)
print('test écrit')
