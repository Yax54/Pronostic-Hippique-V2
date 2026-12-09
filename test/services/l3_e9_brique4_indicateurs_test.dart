// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 3 / É9 — BRIQUE 4
//  INDICATEURS TOP N ET RANG MOYEN — VALEURS VÉRIFIÉES À LA MAIN
// ═══════════════════════════════════════════════════════════════════════════
///
///  CE QUI EST ÉPROUVÉ ICI
///  ──────────────────────
///    T1  TOP1 = réussite du premier cheval (cohérence entre indicateurs) ;
///    T2  TOP3 compte bien les 3 PREMIERS du pronostic, pas 3 chevaux
///        quelconques ;
///    T3  une arrivée qui ne renseigne QUE le vainqueur rend TOP3
///        INDISPONIBLE — on ne fabrique pas un « non-arrivé » ;
///    T4  le rang moyen utilise les rangs RÉELS, et pénalise un non-classé
///        sans jamais le noter 0 (qui se lirait « premier ») ;
///    T5  `champIdentique` distingue un changement de champ d'un changement
///        de données.
///
///  ⚠️ Tests unitaires purs : aucune I/O. Les listes viennent du dépôt réel
///     dans le test P, elles sont construites ici pour vérifier l'arithmétique.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' show inMemoryDatabasePath;

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/mesure_m1_m2_m3.dart';
import 'package:pronostic_hippique/services/statistiques_comparatives.dart';

ZtPartant _p(String n) => ZtPartant(
      numero: n,
      nom: 'C$n',
      driver: '',
      entraineur: '',
      proprietaire: '',
      gains: '',
      record: '',
      musique: '',
      cote: '',
      ageSexe: '',
    );

List<ZtPartant> _champ(List<String> numeros) =>
    <ZtPartant>[for (final String n in numeros) _p(n)];

void main() {
  //   Une instance sans dépôt n'est pas utilisable : les indicateurs sont des
  //   fonctions pures, on les obtient via un dépôt factice minimal.
  //   ⚠️ Aucun accès SQLite n'est déclenché par les indicateurs eux-mêmes.
  late StatistiquesComparatives st;

  setUpAll(() {
    //   ★ Un dépôt sur une base EN MÉMOIRE, jamais ouvert : les indicateurs
    //     testés ici ne déclenchent AUCUNE lecture. S'ils en déclenchaient une,
    //     le test échouerait — ce qui est précisément la preuve de pureté
    //     recherchée.
    st = StatistiquesComparatives(
      depot: DepotSqlite(chemin: inMemoryDatabasePath),
    );
  });

  group('T1-T3 — TOP N', () {
    test('T1 TOP1 est exactement l\'indicateur du premier cheval', () {
      final List<List<int>> arrivee = <List<int>>[
        <int>[3],
        <int>[7],
        <int>[1],
      ];
      final IndicateurPerformance top1 = st.indicateurTopN(arrivee, 1);
      final IndicateurPerformance premier = st.indicateurPremierCheval(arrivee);

      //   Tête = 3, vainqueur = 3 ⇒ 1.0 des deux côtés.
      expect(top1(_champ(<String>['3', '7', '1'])), 1.0);
      expect(premier(_champ(<String>['3', '7', '1'])), 1.0);

      //   Tête = 9, vainqueur = 3 ⇒ 0.0 des deux côtés.
      expect(top1(_champ(<String>['9', '7', '1'])), 0.0);
      expect(premier(_champ(<String>['9', '7', '1'])), 0.0);
    });

    test('T2 TOP3 compte les 3 PREMIERS du pronostic, et seulement eux', () {
      final List<List<int>> arrivee = <List<int>>[
        <int>[3],
        <int>[7],
        <int>[1],
      ];
      final IndicateurPerformance top3 = st.indicateurTopN(arrivee, 3);

      //   Les 3 premiers du pronostic sont tous arrivés ⇒ 3/3 = 1.0.
      expect(top3(_champ(<String>['3', '7', '1', '9', '11'])), 1.0);

      //   2 sur 3 ⇒ 2/3.
      expect(top3(_champ(<String>['3', '7', '9'])), closeTo(2 / 3, 1e-12));

      //   1 sur 3 ⇒ 1/3.
      expect(top3(_champ(<String>['3', '9', '11'])), closeTo(1 / 3, 1e-12));

      //   ⚠️ Un cheval arrivé mais situé APRÈS le 3e rang du pronostic ne
      //      doit PAS compter : le TOP3 porte sur la tête du pronostic.
      expect(top3(_champ(<String>['9', '11', '13', '3', '7'])),
          closeTo(0 / 3, 1e-12),
          reason: '★ le 4e et le 5e du pronostic ne font pas partie du TOP3');
    });

    test('T3 une arrivée qui ne donne QUE le vainqueur rend TOP3 indisponible',
        () {
      //   Arrivée partielle : un seul groupe non vide.
      final List<List<int>> partielle = <List<int>>[
        <int>[3],
      ];
      final IndicateurPerformance top3 = st.indicateurTopN(partielle, 3);
      expect(top3(_champ(<String>['3', '7', '1'])), isNull,
          reason: '★ on ne peut pas affirmer que 7 et 1 ne sont pas arrivés : '
              'on ne connaît qu\'une place. Aucune donnée n\'est fabriquée.');

      //   Mais TOP1 reste calculable.
      final IndicateurPerformance top1 = st.indicateurTopN(partielle, 1);
      expect(top1(_champ(<String>['3', '7', '1'])), 1.0);
    });

    test('T3bis une arrivée VIDE rend tous les TOP n indisponibles', () {
      final IndicateurPerformance top3 =
          st.indicateurTopN(const <List<int>>[], 3);
      expect(top3(_champ(<String>['3', '7', '1'])), isNull);
    });
  });

  group('T4 — RANG MOYEN', () {
    test('T4 le rang moyen utilise les rangs RÉELS de l\'arrivée', () {
      final List<List<int>> arrivee = <List<int>>[
        <int>[3],
        <int>[7],
        <int>[1],
        <int>[9],
      ];
      final IndicateurPerformance rm =
          st.indicateurRangMoyen(arrivee, 3, nonClasse: 99);

      //   Pronostic : 3 (rang 1), 7 (rang 2), 1 (rang 3) ⇒ moyenne 2.0.
      expect(rm(_champ(<String>['3', '7', '1'])), closeTo(2.0, 1e-12));

      //   Pronostic : 9 (rang 4), 3 (rang 1), 7 (rang 2) ⇒ (4+1+2)/3 = 7/3.
      expect(rm(_champ(<String>['9', '3', '7'])), closeTo(7 / 3, 1e-12));
    });

    test('T4bis un cheval non classé est PÉNALISÉ, jamais noté 0', () {
      final List<List<int>> arrivee = <List<int>>[
        <int>[3],
        <int>[7],
        <int>[1],
      ];
      final IndicateurPerformance rm =
          st.indicateurRangMoyen(arrivee, 3, nonClasse: 99);

      //   Le 5 n'est pas dans l'arrivée ⇒ rang 99, pas 0.
      //   (1 + 99 + 2)/3 = 102/3 = 34.0
      expect(rm(_champ(<String>['3', '5', '7'])), closeTo(34.0, 1e-12),
          reason: '★ 0 se lirait « premier » : c\'est 99 qui est utilisé');
    });

    test('T4ter le rang moyen est INDISPONIBLE sans arrivée', () {
      final IndicateurPerformance rm =
          st.indicateurRangMoyen(const <List<int>>[], 3, nonClasse: 99);
      expect(rm(_champ(<String>['3', '7', '1'])), isNull);
    });
  });

  group('T5 — `champIdentique` distingue champ et données', () {
    test('T5 même ensemble de numéros ⇒ champ identique', () {
      final MesuresM1M2M3 r = const MesureM1M2M3().mesurer(
        entree: EntreeMesure(
          partantsB: _champ(<String>['1', '2', '3']),
          partantsC: _champ(<String>['3', '1', '2']),
          partantsS: _champ(<String>['2', '3', '1']),
          lambda: 0.0,
        ),
        P: (List<ZtPartant> l) => l.length.toDouble(),
      );
      expect(r.champIdentique, isTrue,
          reason: '★ l\'ORDRE ne change pas le champ : ce sont les mêmes chevaux');
    });

    test('T5bis un numéro retiré ⇒ champ différent', () {
      final MesuresM1M2M3 r = const MesureM1M2M3().mesurer(
        entree: EntreeMesure(
          partantsB: _champ(<String>['1', '2', '3']),
          partantsC: _champ(<String>['1', '2']),
          partantsS: _champ(<String>['1', '2']),
          lambda: 0.0,
        ),
        P: (List<ZtPartant> l) => l.length.toDouble(),
      );
      expect(r.champIdentique, isFalse,
          reason: '★ un partant en moins n\'est pas un même champ');
    });
  });
}
