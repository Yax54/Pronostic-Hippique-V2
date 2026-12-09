// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 3 / É9 — BRIQUE 4
//  INDICATEURS DE MOUVEMENT — AMPLITUDE, ENTRÉES/SORTIES, ORDRE
// ═══════════════════════════════════════════════════════════════════════════
///
///  CE QUI EST ÉPROUVÉ ICI
///  ──────────────────────
///    M1  deux états strictement semblables sont déclarés IDENTIQUES ;
///    M1bis même CHAMP mais ORDRE différent ⇒ `champIdentique` vrai et
///          `ordreIdentique` faux, donc `identique` FAUX. C'est la distinction
///          que la consigne exige entre « pronostics identiques » et
///          « changements d'ordre » : les confondre reviendrait à déclarer
///          « aucun changement » alors que le classement a bougé ;
///    M2  entrées et sorties sont détectées séparément, et triées ;
///    M3  l'amplitude est calculée sur les écarts ABSOLUS de rang, avec la
///          taille de cohorte réellement comparée ;
///    M3bis une descente et une montée de même grandeur contribuent
///          IDENTIQUEMENT à l'amplitude ⇒ aucune « amélioration » ne peut en
///          être déduite (exigence explicite : aucune conclusion automatique
///          d'amélioration à partir d'une simple variation) ;
///    M4  sans aucun cheval commun, l'amplitude est INDISPONIBLE (null), et
///          non zéro ;
///    M5  la cohorte comparée n'est jamais le nombre total de partants.
///
///  ⚠️ Tests unitaires purs : les indicateurs de mouvement ne touchent NI la
///     base, NI le résultat officiel, NI le moteur. Le dépôt fourni n'est
///     jamais ouvert — s'il l'était, ces tests échoueraient.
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

/// Construit un état dont le CLASSEMENT est l'ordre de la liste donnée.
EtatPronostic _etat(List<String> classement, {String instant = 'i'}) =>
    EtatPronostic(
      cleIdentite: 'ci_test',
      reference: ReferenceTemporelle.iaInitialeT0,
      classement: <ZtPartant>[for (final String n in classement) _p(n)],
      instant: instant,
    );

void main() {
  late StatistiquesComparatives st;

  setUpAll(() {
    //   ★ Base EN MÉMOIRE, jamais ouverte : preuve de pureté des mouvements.
    st = StatistiquesComparatives(
      depot: DepotSqlite(chemin: inMemoryDatabasePath),
    );
  });

  group('M1 — identité et ordre', () {
    test('M1 deux états strictement semblables ⇒ identique', () {
      final MouvementsClassement m = st.mouvements(
        _etat(<String>['1', '2', '3']),
        _etat(<String>['1', '2', '3']),
      );

      expect(m.champIdentique, isTrue);
      expect(m.ordreIdentique, isTrue);
      expect(m.identique, isTrue,
          reason: '★ même champ ET même ordre : c\'est la seule définition '
              'recevable de « pronostic identique »');
      expect(m.entrees, isEmpty);
      expect(m.sorties, isEmpty);
    });

    test('M1bis même CHAMP, ORDRE différent ⇒ PAS identique', () {
      final MouvementsClassement m = st.mouvements(
        _etat(<String>['1', '2', '3']),
        _etat(<String>['3', '1', '2']),
      );

      expect(m.champIdentique, isTrue,
          reason: '★ ce sont les mêmes chevaux : le champ est inchangé');
      expect(m.ordreIdentique, isFalse,
          reason: '★ mais le classement a bougé');
      expect(m.identique, isFalse,
          reason: '★ la conjonction champ+ordre interdit de dire '
              '« aucun changement »');
    });
  });

  group('M2 — entrées et sorties', () {
    test('M2 un retrait et un ajout sont détectés séparément', () {
      final MouvementsClassement m = st.mouvements(
        _etat(<String>['1', '2', '3']),
        _etat(<String>['1', '2', '4']),
      );

      expect(m.sorties, <String>['3'],
          reason: '★ le 3 était dans B, plus dans S');
      expect(m.entrees, <String>['4'],
          reason: '★ le 4 est dans S, absent de B');
      expect(m.champIdentique, isFalse);
    });

    test('M2bis entrées et sorties sont triées', () {
      final MouvementsClassement m = st.mouvements(
        _etat(<String>['1', '2', '3']),
        _etat(<String>['5', '1', '4']),
      );

      expect(m.sorties, <String>['2', '3']);
      expect(m.entrees, <String>['4', '5']);
    });
  });

  group('M3 — amplitude des variations', () {
    test('M3 écarts absolus exacts et cohorte réelle', () {
      final AmplitudeVariations a = st.amplitudeVariations(
        _etat(<String>['1', '2', '3', '4']),
        _etat(<String>['4', '3', '2', '1']),
      )!;

      //   Rangs dans B : 1→1, 2→2, 3→3, 4→4.
      //   Rangs dans S : 1→4, 2→3, 3→2, 4→1.
      //   Écarts absolus : 3, 1, 1, 3 ⇒ max 3, somme 8, moyenne 2.0.
      expect(a.nbChevauxCommuns, 4);
      expect(a.ecartMaximal, 3);
      expect(a.ecartMoyen, closeTo(2.0, 1e-12));
      expect(a.nbChevauxDeplaces, 4,
          reason: '★ les quatre chevaux ont changé de rang');
    });

    test('M3bis montée et descente de même grandeur pèsent IDENTIQUEMENT', () {
      final AmplitudeVariations a = st.amplitudeVariations(
        _etat(<String>['1', '2', '3']),
        _etat(<String>['3', '2', '1']),
      )!;

      //   1 passe de 1 à 3 (DESCENTE de 2 places) ; 3 passe de 3 à 1 (MONTÉE
      //   de 2 places) ; 2 ne bouge pas. Les deux mouvements opposés entrent
      //   pour la même valeur ⇒ aucune « amélioration » ne peut être lue.
      expect(a.ecartMaximal, 2);
      expect(a.ecartMoyen, closeTo(4 / 3, 1e-12),
          reason: '★ (2 + 0 + 2)/3 = 4/3 : la moyenne ignore le SENS, par '
              'construction');
      expect(a.nbChevauxDeplaces, 2);
      expect(a.nbChevauxCommuns, 3);
    });

    test('M3ter un classement inchangé donne une amplitude nulle', () {
      final AmplitudeVariations a = st.amplitudeVariations(
        _etat(<String>['1', '2', '3']),
        _etat(<String>['1', '2', '3']),
      )!;

      expect(a.ecartMaximal, 0);
      expect(a.ecartMoyen, closeTo(0.0, 1e-12));
      expect(a.nbChevauxDeplaces, 0);
    });
  });

  group('M4 — indisponibilité', () {
    test('M4 aucun cheval commun ⇒ amplitude INDISPONIBLE, pas zéro', () {
      final AmplitudeVariations? a = st.amplitudeVariations(
        _etat(<String>['1', '2']),
        _etat(<String>['3', '4']),
      );

      expect(a, isNull,
          reason: '★ une amplitude de 0 se lirait « aucun mouvement » alors '
              'qu\'aucun cheval n\'est comparable : on ne publie rien');
    });
  });

  group('M5 — la cohorte n\'est pas le nombre de partants', () {
    test('M5 la cohorte comparée exclut les chevaux non communs', () {
      final AmplitudeVariations a = st.amplitudeVariations(
        _etat(<String>['1', '2', '3', '4', '5']),
        _etat(<String>['1', '2', '3']),
      )!;

      expect(a.nbChevauxCommuns, 3,
          reason: '★ 5 partants dans B, 3 dans S : la cohorte vaut 3, jamais 5');
      expect(a.ecartMaximal, 0,
          reason: '★ les trois communs gardent leur rang');
      expect(a.nbChevauxDeplaces, 0);
    });
  });
}
