// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 3 / É9 — BRIQUE 4
//  PERFORMANCES PAR PROFONDEUR DE SÉLECTION
// ═══════════════════════════════════════════════════════════════════════════
///
///  CE QUI EST ÉPROUVÉ ICI
///  ──────────────────────
///    D1  les cinq profondeurs rendues sont EXACTEMENT celles des paris PMU
///        (1, 2, 3, 4, 5), et elles sont TOUTES présentes, y compris celles
///        dont la mesure est impossible ;
///    D2  chaque profondeur est calculée avec la BONNE profondeur — un TOP4
///        n'est pas un TOP5 ;
///    D3  une profondeur indisponible porte `null`, elle n'est ni omise ni
///        remplacée par 0.0 (qui se lirait « rien trouvé ») ;
///    D4  la profondeur est bornée par le nombre de partants : demander un TOP5
///        sur 3 partants ne divise pas par 5 ;
///    D5  ⚠️ LA LIMITE D'INTERPRÉTATION EST ÉPROUVÉE : `kProfondeursPari` est
///        une constante de MESURE, elle n'est pas dérivée du type de pari
///        décidé. Aucune attribution de décision n'est possible, et le test
///        fige les valeurs pour qu'aucune dérive ne s'introduise.
///
///  ⚠️ Rappel de la limite documentée dans le service : le type de pari décidé
///     n'est conservé ni en colonne ni dans `InstantaneT0.toJson()`. « TOP5 »
///     n'est donc PAS « Quinté+ conseillé ».
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' show inMemoryDatabasePath;

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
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

EtatPronostic _etat(List<String> classement) => EtatPronostic(
      cleIdentite: 'ci_test',
      reference: ReferenceTemporelle.iaInitialeT0,
      classement: <ZtPartant>[for (final String n in classement) _p(n)],
      instant: 'i',
    );

void main() {
  late StatistiquesComparatives st;

  setUpAll(() {
    st = StatistiquesComparatives(
      depot: DepotSqlite(chemin: inMemoryDatabasePath),
    );
  });

  group('D1 — les cinq profondeurs', () {
    test('D1 les profondeurs sont 1..5 et toutes présentes', () {
      expect(StatistiquesComparatives.kProfondeursPari,
          <int>[1, 2, 3, 4, 5],
          reason: '★ 5/4/3 mesurés, comme `regleNbNumerosPourTypePari` — '
              'mais recopiés ici comme constante de MESURE, pas comme règle '
              'métier : aucune décision de pari n\'est prise dans ce service');

      final Map<int, double?> perf = st.performanceParProfondeur(
        _etat(<String>['1', '2', '3', '4', '5']),
        <List<int>>[
          <int>[1],
          <int>[2],
          <int>[3],
          <int>[4],
          <int>[5],
        ],
      );

      expect(perf.keys.toList()..sort(), <int>[1, 2, 3, 4, 5]);
    });
  });

  group('D2 — chaque profondeur utilise la bonne profondeur', () {
    test('D2 un TOP4 n\'est pas un TOP5', () {
      //   ★ L'ARRIVÉE DOIT RENSEIGNER 5 PLACES pour que TOP5 soit mesurable.
      //
      //   1er jet de ce test : l'arrivée ne donnait que 4 places, et D2
      //   attendait 4/5. C'était une affirmation FABRIQUÉE — avec 4 places
      //   connues et 5 chevaux à examiner, on ne peut pas dire que le 5e n'est
      //   pas arrivé. Le service avait raison de rendre `null` ; c'est
      //   l'attente qui était fausse, et elle a été corrigée ici.
      //
      //   Arrivée : 1, 2, 3, 4 puis 6 en 5e place. Le 5 n'est PAS arrivé.
      final List<List<int>> arrivee = <List<int>>[
        <int>[1],
        <int>[2],
        <int>[3],
        <int>[4],
        <int>[6],
      ];
      final Map<int, double?> perf = st.performanceParProfondeur(
        _etat(<String>['1', '2', '3', '4', '5']),
        arrivee,
      );

      //   1→1/1, 2→2/2, 3→3/3, 4→4/4.
      expect(perf[1], closeTo(1.0, 1e-12));
      expect(perf[2], closeTo(1.0, 1e-12));
      expect(perf[3], closeTo(1.0, 1e-12));
      expect(perf[4], closeTo(1.0, 1e-12));

      //   TOP5 : 4 arrivés sur 5 pris ⇒ 4/5, et NON 1.0.
      expect(perf[5], closeTo(4 / 5, 1e-12),
          reason: '★ si le résultat de la profondeur 5 valait 1.0, c\'est que '
              'cette profondeur aurait été calculée comme une profondeur 4');
    });
  });

  group('D3 — indisponibilité visible, jamais zéro', () {
    test('D3 une arrivée partielle laisse les hautes profondeurs nulles', () {
      //   Seul le vainqueur est connu.
      final List<List<int>> partielle = <List<int>>[
        <int>[1],
      ];
      final Map<int, double?> perf = st.performanceParProfondeur(
        _etat(<String>['1', '2', '3']),
        partielle,
      );

      expect(perf[1], closeTo(1.0, 1e-12),
          reason: '★ le vainqueur est connu : TOP1 est mesurable');
      expect(perf[2], isNull);
      expect(perf[3], isNull);
      expect(perf[4], isNull);
      expect(perf[5], isNull,
          reason: '★ null et non 0.0 : 0.0 signifierait « aucun trouvé », '
              'qui est une affirmation qu\'on ne peut pas faire');
    });
  });

  group('D4 — la profondeur est bornée par le nombre de partants', () {
    test('D4 un TOP5 sur 3 partants divise par 3, pas par 5', () {
      final Map<int, double?> perf = st.performanceParProfondeur(
        _etat(<String>['1', '2', '3']),
        <List<int>>[
          <int>[1],
          <int>[2],
          <int>[3],
        ],
      );

      expect(perf[5], closeTo(1.0, 1e-12),
          reason: '★ 3 pris, 3 trouvés ⇒ 3/3. Diviser par 5 donnerait 0,6 et '
              'pénaliserait une course à petit champ');
    });
  });

  group('D5 — aucune attribution de décision', () {
    test('D5 la constante de mesure ne dépend d\'aucun type de pari', () {
      //   ⚠️ CE TEST FIGE UNE LIMITE, IL NE LA CONTOURNE PAS.
      //   `kProfondeursPari` est une constante figée. Elle ne peut pas varier
      //   selon la course, puisqu'aucune donnée de type de pari n'est
      //   conservée. Si quelqu'un la rendait dépendante d'un contexte, ce test
      //   signalerait la dérive.
      expect(StatistiquesComparatives.kProfondeursPari.length, 5);
      expect(StatistiquesComparatives.kProfondeursPari.first, 1);
      expect(StatistiquesComparatives.kProfondeursPari.last, 5);

      //   Deux états différents produisent le MÊME jeu de clés : la
      //   profondeur ne s'adapte pas à la course.
      final Iterable<int> clesA = st
          .performanceParProfondeur(
            _etat(<String>['1', '2']),
            <List<int>>[
              <int>[1],
              <int>[2],
            ],
          )
          .keys;
      final Iterable<int> clesB = st
          .performanceParProfondeur(
            _etat(<String>['7', '8', '9', '10', '11']),
            <List<int>>[
              <int>[7],
              <int>[8],
              <int>[9],
              <int>[10],
              <int>[11],
            ],
          )
          .keys;
      expect(clesA, clesB,
          reason: '★ le jeu de profondeurs est identique quelle que soit la '
              'course : aucune attribution de décision n\'est possible');
    });
  });
}
