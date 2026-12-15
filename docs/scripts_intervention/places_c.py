# Test de reproduction du SECOND chemin de verdict du Simple Placé
# (AlertService._fetchResultatAuto), bâti sur le harnais existant a0_06.
src = open('/home/user/flutter_app/test/a0_06_p3_alert_service_fonctionnel_test.dart', encoding='utf-8').read()
pre = src[src.index("import 'dart:convert';"):src.index("void main() {")]
a = pre.index("/// Corps `/rapports-definitifs` :")
b = pre.index("// ───────────────────────────── État simulé")
serveur = r'''/// Rapports servis, paramétrés par scénario.
List<int> gArrivee = <int>[4, 2, 7, 9, 1];

/// Chevaux payés au Simple Placé → dividende pour 1 € en centimes, dans
/// l'ordre de publication.
Map<int, int> gPlaces = <int, int>{};

String _corpsRapports() => json.encode(<dynamic>[
      _bloc('E_SIMPLE_GAGNANT', <String>['${gArrivee.first}'],
          (kCoteGagnant * 100).round()),
      <String, dynamic>{
        'typePari': 'E_SIMPLE_PLACE',
        'rapports': <Map<String, dynamic>>[
          for (final e in gPlaces.entries)
            {'combinaison': '${e.key}', 'dividendePourUnEuro': e.value},
        ],
      },
      _bloc('E_QUINTE_PLUS', <String>[gArrivee.join('-')], 12000),
    ]);

MockClient _client() => MockClient((http.Request r) async {
      final String p = r.url.path;
      const Map<String, String> json = {'content-type': 'application/json'};
      if (p.contains('rapports-definitifs')) {
        return http.Response(_corpsRapports(), 200, headers: json);
      }
      if (p.contains('participants')) {
        return http.Response('{"participants":[]}', 200, headers: json);
      }
      if (p.contains('programme')) {
        return http.Response('{"programme":{"reunions":[]}}', 200,
            headers: json);
      }
      return http.Response('{}', 200, headers: json);
    });

'''
pre = pre[:a] + serveur + pre[b:]
entete = '''// É10 renforcée — SIMPLE PLACÉ, voie « AlertService » (résultat automatique).
//
// Deux défauts REPRODUITS sur le chemin réel (journal
// E10_PLACE_ALERTES_AVANT_correction.log), par le point d'entrée public
// `AlertService.init()`, réseau PMU simulé :
//
//  1. DIVIDENDE DU MAUVAIS CHEVAL. La cote Placé retenue était celle du
//     PREMIER cheval du rapport `E_SIMPLE_PLACE`, pas celle du cheval joué.
//     Le gain écrit dans le Profil était donc faux dès que les chevaux placés
//     n'avaient pas le même rapport — c'est-à-dire presque toujours.
//  2. TROISIÈME PLACE PAYÉE À TORT. Un cheval 3e était déclaré placé même
//     quand le rapport officiel ne payait que deux chevaux (4 à 7 inscrits).
//
// RÈGLE : le rapport `E_SIMPLE_PLACE` publié fait foi — il donne exactement
// les chevaux payés et le rapport de chacun.
//
//   AS-01  3 chevaux payés, cheval 3e    → placé, gain au rapport DU cheval
//   AS-02  2 chevaux payés, cheval 3e    → perdu (défaut : gagné, +64 €)
//   AS-03  2 chevaux payés, cheval 2e    → placé, gain au rapport DU cheval
//   AS-04  3 chevaux payés, cheval 4e    → perdu
'''
tests = r'''
/// Joue un Simple Placé de 20 € sur le n°7 et rend ce que la voie a écrit.
Future<UserPrediction> _jouer(
  String suffixe, {
  required List<int> arrivee,
  required Map<int, int> places,
}) async {
  gArrivee = arrivee;
  gPlaces = places;
  final DateTime dep = DateTime.now().subtract(const Duration(minutes: 40));
  final String sk = 'R1C1_${_ddmmyyyy(dep)}_$suffixe';
  await _reset(
    predictions: <Map<String, dynamic>>[
      _predJson(
          id: 'sp1',
          numR: 1,
          numC: 1,
          typePari: 'Simple Placé',
          cote: kCoteGagnant),
    ],
    tracked: <TrackedCourse>[
      _suivi(
          numR: 1,
          numC: 1,
          storageKey: sk,
          heureDepart: dep,
          typePari: 'Simple Placé'),
    ],
  );
  final PmuProvider pmu = PmuProvider();
  await pmu.reloadPredictions();
  expect(pmu.predictions.length, 1, reason: 'TÉMOIN : le pari est chargé');
  try {
    await http.runWithClient(
      () async {
        await _ouvrirAlertes(pmu);
        await _attendreQue(() => _pred(pmu, 'sp1').isCorrect != null);
      },
      () => _client(),
    );
  } finally {
    await _fermerAlertes();
  }
  final UserPrediction p = _pred(pmu, 'sp1');
  // ignore: avoid_print
  print('MESURE arrivée=$arrivee | payés=$places | n°7 : '
      'isCorrect=${_v(p.isCorrect)} gainRealise=${_v(p.gainRealise)}');
  return p;
}

void main() {
  tearDownAll(() {
    AlertService.instance.dispose();
  });

  test('AS-01 — 3 payés, 3e : placé, gain au rapport du cheval joué',
      () async {
    final p = await _jouer('as01',
        arrivee: [4, 2, 7, 9, 1], places: {4: 420, 2: 280, 7: 310});
    expect(p.isCorrect, isTrue);
    expect(p.gainRealise, closeTo(kMise * 3.10 - kMise, 1e-9),
        reason: '20 € × 3,10 − 20 = 42,00 € ; le rapport du n°4 (4,20) '
            'donnerait 64,00 €');
  });

  test('AS-02 — 2 payés, 3e : perdu', () async {
    final p =
        await _jouer('as02', arrivee: [4, 2, 7, 9, 1], places: {4: 420, 2: 280});
    expect(p.isCorrect, isFalse,
        reason: 'le rapport officiel ne paie que le 4 et le 2');
    expect(p.gainRealise, closeTo(-kMise, 1e-9));
  });

  test('AS-03 — 2 payés, 2e : placé, gain au rapport du cheval joué',
      () async {
    final p =
        await _jouer('as03', arrivee: [4, 7, 2, 9, 1], places: {4: 420, 7: 280});
    expect(p.isCorrect, isTrue);
    expect(p.gainRealise, closeTo(kMise * 2.80 - kMise, 1e-9),
        reason: '20 € × 2,80 − 20 = 36,00 €');
  });

  test('AS-04 — 3 payés, 4e : perdu', () async {
    final p = await _jouer('as04',
        arrivee: [4, 2, 9, 7, 1], places: {4: 420, 2: 280, 9: 310});
    expect(p.isCorrect, isFalse);
    expect(p.gainRealise, closeTo(-kMise, 1e-9));
  });
}
'''
open('/home/user/flutter_app/test/e10_simple_place_voie_alertes_test.dart', 'w', encoding='utf-8').write(entete + pre + tests)
print('test écrit')
