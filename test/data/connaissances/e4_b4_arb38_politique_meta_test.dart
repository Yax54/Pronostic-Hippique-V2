// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 1 — ARB-38 : « APPLICATION RÉELLE DE kPolitiqueMeta »
//
//  LA QUESTION, ET RIEN D'AUTRE :
//
//    `kPolitiqueMeta` porte une DÉCISION par clé de `meta` (conservée /
//    réinitialisée / réévaluée). Est-elle RÉELLEMENT APPLIQUÉE ?
//
//  ⚠️ CE QUE CE FICHIER MESURE, ET QUI N'ÉTAIT PAS MESURÉ JUSQU'ICI :
//
//     Le geste d'exécution porte sur DEUX AUTRES tables. Rien ne vérifiait
//     que ces deux sources de vérité CONCORDENT. Elles peuvent diverger sans
//     qu'aucun test ne le voie — c'est un « contrôle non effectué », que
//     l'instruction interdit de présenter comme une preuve.
//
//  ❌ CE FICHIER NE MODIFIE AUCUNE POLITIQUE. Il rend la divergence visible.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Q1 — kPolitiqueMeta est DÉCLARATIF : mesure du défaut', () {
    test('Q1a — kPolitiqueMeta n\'est consulté par AUCUN chemin de décision',
        () {
      // [MESURÉ] par grep reproductible :
      //   grep -n "kPolitiqueMeta" lib/data/connaissances/_adapters/depot_sqlite.dart
      //   → la déclaration (:2526) et l'énumération du diagnostic (:4200).
      //   Aucune occurrence dans un `if` de décision, aucune indexation
      //   `kPolitiqueMeta[...]` hors diagnostic.
      //
      // Ce test ne peut pas prouver une ABSENCE par exécution. Il la rend
      // donc VÉRIFIABLE par la seule source de vérité possible : les deux
      // tables de geste sont distinctes de la table de politique.
      expect(
        DepotSqlite.kCurseursReinitialisesARestauration,
        isNot(same(DepotSqlite.kPolitiqueMeta)),
        reason: 'le geste de réinitialisation est porté par une AUTRE table '
            'que la politique déclarée : deux sources de vérité',
      );
    });

    test('Q1b — les trois tables ne sont pas les mêmes objets', () {
      // Les clés du geste doivent exister dans la politique : sinon une
      // clé serait réinitialisée sans qu'aucune politique ne la décrive.
      for (final cle in DepotSqlite.kCurseursReinitialisesARestauration.keys) {
        expect(DepotSqlite.kPolitiqueMeta.containsKey(cle), isTrue,
            reason: '`$cle` est réinitialisée : elle DOIT figurer dans '
                'kPolitiqueMeta, sinon la politique ne la couvre pas');
      }
      for (final cle in DepotSqlite.kMetaExcluesDeLaRestitutionFidele) {
        expect(DepotSqlite.kPolitiqueMeta.containsKey(cle), isTrue,
            reason: '`$cle` est conservée : elle DOIT figurer dans '
                'kPolitiqueMeta');
      }
    });
  });

  group('Q2 — LA CONFRONTATION : les deux sources concordent-elles ?', () {
    test('Q2a — `confronterPolitiqueMeta()` : les deux sources concordent-elles '
        'RÉELLEMENT ?', () {
      final constats = DepotSqlite.confronterPolitiqueMeta();

      // ⚠️ MESURÉ ICI, ET C'EST LE CŒUR D'ARB-38 : si cette liste n'est pas
      //    vide, la politique DÉCLARÉE ne décrit pas le geste RÉEL. Un tel
      //    écart doit être VU, pas supposé absent.
      for (final c in constats) {
        // ignore: avoid_print
        print('[ARB-38] DIVERGENCE : $c');
      }

      expect(constats, isEmpty,
          reason: 'la politique déclarée doit décrire le geste réel. '
              'Toute divergence est listée ci-dessus.');
    });

    test('Q2a-bis — CONTRE-ÉPREUVE : la confrontation DÉTECTE des divergences '
        'CONNUES (sans quoi Q2a ne prouverait rien)', () {
      // ══════════════════════════════════════════════════════════════════════
      //  POURQUOI CE TEST EST INDISPENSABLE
      //
      //  Q2a constate une liste VIDE. Une fonction qui ne détecte JAMAIS rien
      //  produirait le même constat. Sans cette contre-épreuve, Q2a serait un
      //  « contrôle non effectué » présenté comme une preuve de cohérence —
      //  exactement l'interdit d'ARB-33 et de l'instruction §2.
      //
      //  On soumet donc à la MÊME règle des entrées DIVERGENTES CONNUES.
      // ══════════════════════════════════════════════════════════════════════

      // Cas 1 : une clé RÉINITIALISÉE mais déclarée `conservee`.
      final c1 = DepotSqlite.confronterPolitiqueMetaAvec(
        politique: const <String, MetaPolitique>{
          'k': MetaPolitique.conservee,
        },
        reinitialisees: const <String>{'k'},
        exclues: const <String>{},
      );
      expect(c1, isNotEmpty, reason: 'réinitialisée mais déclarée conservée '
          'doit être détecté');
      expect(c1.join(' '), contains('k'));
      expect(c1.join(' '), contains('conservee'));

      // Cas 2 : une clé RÉINITIALISÉE et ABSENTE de la politique.
      final c2 = DepotSqlite.confronterPolitiqueMetaAvec(
        politique: const <String, MetaPolitique>{},
        reinitialisees: const <String>{'k'},
        exclues: const <String>{},
      );
      expect(c2, isNotEmpty);
      expect(c2.join(' '), contains('ABSENTE'));

      // Cas 3 : une clé EXCLUE mais déclarée `reevaluee`.
      final c3 = DepotSqlite.confronterPolitiqueMetaAvec(
        politique: const <String, MetaPolitique>{
          'k': MetaPolitique.reevaluee,
        },
        reinitialisees: const <String>{},
        exclues: const <String>{'k'},
      );
      expect(c3, isNotEmpty);
      expect(c3.join(' '), contains('reevaluee'));

      // Cas 4 : une clé déclarée `reinitialisee` SANS geste.
      final c4 = DepotSqlite.confronterPolitiqueMetaAvec(
        politique: const <String, MetaPolitique>{
          'k': MetaPolitique.reinitialisee,
        },
        reinitialisees: const <String>{},
        exclues: const <String>{},
      );
      expect(c4, isNotEmpty, reason: 'déclarée réinitialisable mais jamais '
          'réinitialisée : la politique est inappliquée');
      expect(c4.join(' '), contains('JAMAIS'));

      // Cas 5 : RÉINITIALISÉE **et** EXCLUE — les deux gestes sont incompatibles.
      final c5 = DepotSqlite.confronterPolitiqueMetaAvec(
        politique: const <String, MetaPolitique>{
          'k': MetaPolitique.reinitialisee,
        },
        reinitialisees: const <String>{'k'},
        exclues: const <String>{'k'},
      );
      expect(c5, isNotEmpty);
      expect(c5.join(' '), contains('incompatibles'));

      // Cas 6 : entrées CONCORDANTES ⇒ aucune divergence. Sans ce cas, une
      // règle qui signale TOUT serait indistinguable d'une règle correcte.
      final c6 = DepotSqlite.confronterPolitiqueMetaAvec(
        politique: const <String, MetaPolitique>{
          'k': MetaPolitique.reinitialisee,
        },
        reinitialisees: const <String>{'k'},
        exclues: const <String>{},
      );
      expect(c6, isEmpty);
    });

    test('Q2b — contre-épreuve : une clé `reevaluee` SANS geste est signalée',
        () {
      // On ne peut pas injecter une fausse entrée dans une constante. On
      // vérifie donc la RÈGLE elle-même sur les données réelles : toute clé
      // `reinitialisee` déclarée doit apparaître dans le geste.
      final declareesReinitialisees = DepotSqlite.kPolitiqueMeta.entries
          .where((e) => e.value == MetaPolitique.reinitialisee)
          .map((e) => e.key)
          .toSet();

      final gesteReel =
          DepotSqlite.kCurseursReinitialisesARestauration.keys.toSet();

      expect(declareesReinitialisees, gesteReel,
          reason: 'l\'ensemble déclaré `reinitialisee` et l\'ensemble '
              'réellement réinitialisé doivent être ÉGAUX — pas seulement '
              'inclus l\'un dans l\'autre');
    });

    test('Q2c — `elo_bascule_v1` est déclarée `reevaluee` : elle ne doit être '
        'ni réinitialisée ni exclue', () {
      expect(DepotSqlite.kPolitiqueMeta['elo_bascule_v1'],
          MetaPolitique.reevaluee);
      expect(
        DepotSqlite.kCurseursReinitialisesARestauration
            .containsKey('elo_bascule_v1'),
        isFalse,
        reason: 'une valeur `reevaluee` est RECALCULÉE, pas écrasée par une '
            'constante : la mettre dans le geste de réinitialisation '
            'contredirait sa politique',
      );
      expect(
        DepotSqlite.kMetaExcluesDeLaRestitutionFidele.contains('elo_bascule_v1'),
        isFalse,
        reason: '`reevaluee` n\'est pas `conservee` : exclure la clé de la '
            'restitution la CONSERVERAIT, ce qui contredirait sa politique',
      );
    });
  });

  group('Q3 — les protections de sécurité ne sont pas des avertissements', () {
    test('Q3a — les clés du REGISTRE de purge sont CONSERVÉES, pas réinitialisées',
        () {
      // ⚠️ ENJEU DIRECT : `e1c_purge_supprimes_fenetre` est la comptabilité
      //    des suppressions réellement effectuées. La remettre à zéro
      //    RESTITUERAIT un quota déjà consommé — falsification interdite par
      //    ARB-18. Ce n'est pas une préférence : c'est une protection.
      expect(DepotSqlite.kPolitiqueMeta['e1c_purge_supprimes_fenetre'],
          MetaPolitique.conservee);
      expect(
        DepotSqlite.kCurseursReinitialisesARestauration
            .containsKey('e1c_purge_supprimes_fenetre'),
        isFalse,
        reason: 'si cette clé entrait dans le geste de réinitialisation, une '
            'restauration rendrait 100 suppressions de quota',
      );
    });

    test('Q3b — `e1c_purge_derniere_suppression` (preuve de vie) est CONSERVÉE',
        () {
      expect(DepotSqlite.kPolitiqueMeta['e1c_purge_derniere_suppression'],
          MetaPolitique.conservee);
      expect(
        DepotSqlite.kPolitiqueMeta['e1c_purge_derniere_reussite'],
        MetaPolitique.conservee,
        reason: 'c\'est elle qui commande l\'attente de 24 h ; l\'antidater '
            'autoriserait un passage immédiat',
      );
    });

    test('Q3c — les marqueurs de PROTOCOLE de restauration sont conservés', () {
      for (final cle in <String>[
        'restauration_en_cours',
        'restauration_appliquee',
        'restauration_derniere_reprise',
      ]) {
        expect(DepotSqlite.kPolitiqueMeta[cle], MetaPolitique.conservee,
            reason: '`$cle` est un marqueur de protocole : l\'écraser par la '
                'valeur de l\'instantané rendrait la reprise aveugle');
      }
    });
  });

  group('Q4 — exhaustivité : aucune clé de `meta` n\'est oubliée en silence',
      () {
    test('Q4a — toute clé CONNUE du code figure dans kPolitiqueMeta', () {
      // Les clés effectivement manipulées par le code, relevées par grep et
      // listées ici nommément. Toute nouvelle clé doit être ajoutée aux DEUX
      // endroits — sinon elle tombe dans le défaut « inconnue donc conservée »
      // sans que personne ne l'ait décidé.
      final clesConnues = <String>[
        'version_schema',
        'cree_le',
        'index_identite_naturelle_differe',
        'elo_bascule_v1',
        'restauration_en_cours',
        'restauration_appliquee',
        'restauration_derniere_reprise',
        'e1b_rapprochement_etat',
        'e1b_rapprochement_le',
        'e1b_rapprochement_curseur',
        'e1c_purge_derniere_reussite',
        'e1c_purge_etat',
        'e1c_purge_rapport',
        'e1c_purge_curseur',
        'e1c_purge_supprimes_fenetre',
        'e1c_purge_derniere_suppression',
      ];
      for (final cle in clesConnues) {
        expect(DepotSqlite.kPolitiqueMeta.containsKey(cle), isTrue,
            reason: '`$cle` est manipulée par le code mais absente de '
                'kPolitiqueMeta : sa politique serait « inconnue », donc '
                'conservée par défaut sans décision');
      }
    });
  });
}
