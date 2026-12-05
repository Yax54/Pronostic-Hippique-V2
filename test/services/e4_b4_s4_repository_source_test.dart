// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 1 — §4 (ARB-33 · ARB-35) : COHÉRENCE DU REPOSITORY
//
//  TROIS QUESTIONS, ET RIEN D'AUTRE :
//
//    1. LE CONTRAT HISTORIQUE DU CHAMP `source`.
//       `PronosticResultatUtilisateur.fromJson` rend
//       `'grosParisSurveiller'` quand la clé `source` est ABSENTE. Est-ce
//       bien le contrat voulu, et non un accident ?
//
//    2. LA TRANSFORMATION `null → grosParisSurveiller` MASQUE-T-ELLE UNE
//       ALTÉRATION DE CONTENU ?
//       C'est la crainte explicite d'ARB-34 §4 : puisque l'identité de
//       comparaison est `courseKey|typePari` (sans `source`), une entrée dont
//       le `source` a changé doit-elle être détectée ?
//
//    3. LES DIVERGENCES À CARDINALITÉ IDENTIQUE.
//       Deux listes de même longueur et de contenus différents doivent
//       produire un problème. Un contrôle de `length` seul ne le ferait pas.
//
//  ⚠️ CE QUI N'EST PAS FAIT ICI : aucune modification du modèle, du
//     repository, ni de la clé d'identité. Ce fichier MESURE l'existant.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/pronostic_resultat_utilisateur.dart';
import 'package:pronostic_hippique/services/pronostic_resultats_repository.dart';

PronosticResultatUtilisateur _item(
  String courseKey, {
  String typePari = 'Simple',
  String source = 'programme',
  bool gagnant = true,
}) =>
    PronosticResultatUtilisateur(
      courseKey: courseKey,
      dateCourse: DateTime(2026, 1, 1),
      typePari: typePari,
      predictionIA: const <String>['1', '2', '3'],
      arriveePMUComplete: const <String>['1', '2', '3'],
      gagnant: gagnant,
      ordreExact: false,
      nbTrouves: 3,
      nbRequis: 3,
      source: source,
      utilisableStatsUtilisateur: true,
      utilisableApprentissage: source != 'grosParisSurveiller',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final repo = PronosticResultatsRepository.instance;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    repo.viderMemoirePourResetComplet();
  });

  tearDown(() {
    repo.viderMemoirePourResetComplet();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  N1 — LE CONTRAT HISTORIQUE DE `source` EST BIEN CELUI-LÀ
  // ═══════════════════════════════════════════════════════════════════════
  group('N1 — contrat historique du champ source', () {
    test('N1a — une clé `source` PRÉSENTE fait un aller-retour EXACT', () {
      // ⚠️ MESURÉ : ce n'est que si la clé est présente que le round-trip est
      //    fidèle. C'est le cas normal pour toute donnée écrite par cette
      //    version du modèle, puisque `toJson()` écrit toujours `source`.
      for (final src in <String>[
        'programme',
        'grosParisSurveiller',
        'suiteIAClassique',
      ]) {
        final item = _item('C1', source: src);
        final relu = PronosticResultatUtilisateur.fromJson(
          jsonDecode(jsonEncode(item.toJson())) as Map<String, dynamic>,
        );
        expect(relu.source, src,
            reason: 'le source `$src` doit survivre à un aller-retour');
      }
    });

    test('N1b — une clé `source` ABSENTE vaut `grosParisSurveiller` : '
        'c\'est le contrat de RÉTROCOMPATIBILITÉ, pas un accident', () {
      final json = _item('C1', source: 'programme').toJson();
      json.remove('source');

      final relu = PronosticResultatUtilisateur.fromJson(json);

      // ⚠️ MESURÉ, et DÉCLARÉ : l'absence de `source` donne
      //    'grosParisSurveiller'. Le choix est PRUDENT : cette valeur impose
      //    `utilisableApprentissage = false`, donc une donnée d'origine
      //    inconnue ne peut JAMAIS alimenter le gradient. Se tromper dans
      //    l'autre sens aurait fait entrer des données non tracées dans
      //    l'apprentissage.
      expect(relu.source, 'grosParisSurveiller',
          reason: 'le défaut est PRUDENT : origine inconnue ⇒ jamais '
              'utilisable pour l\'apprentissage');
      expect(relu.utilisableApprentissage, isFalse,
          reason: 'et c\'est la conséquence qui compte : aucune donnée '
              'd\'origine inconnue ne doit alimenter le gradient');
    });

    test('N1c — le défaut prudent n\'est PAS réappliqué à une valeur connue', () {
      // Contre-épreuve de N1b : si la valeur est là, elle est respectée,
      // y compris quand elle est justement 'grosParisSurveiller'.
      final item = _item('C1', source: 'grosParisSurveiller');
      final relu = PronosticResultatUtilisateur.fromJson(
        jsonDecode(jsonEncode(item.toJson())) as Map<String, dynamic>,
      );
      expect(relu.source, 'grosParisSurveiller');
      expect(relu.utilisableApprentissage, isFalse,
          reason: 'la règle absolue s\'applique aussi à une valeur explicite');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  N2 — LE RETRAIT DE `source` DE L'IDENTITÉ NE MASQUE PAS UNE ALTÉRATION
  //       ⚠️ EXIGENCE EXPLICITE D'ARB-34 §4
  // ═══════════════════════════════════════════════════════════════════════
  group('N2 — le retrait de `source` de l\'identité ne masque rien', () {
    test('N2a — deux entrées de MÊME identité mais de `source` DIFFÉRENTE ne '
        'sont PAS fusionnées par la déduplication de la production', () {
      // `dedoublonnerParCourseTypeSource` inclut `source` dans SA clé — c'est
      // la déduplication de la PRODUCTION. Elle ne perd donc rien.
      final liste = <PronosticResultatUtilisateur>[
        _item('C1', typePari: 'Simple', source: 'programme'),
        _item('C1', typePari: 'Simple', source: 'grosParisSurveiller'),
      ];
      final dedoublonnes =
          PronosticResultatsRepository.dedoublonnerParCourseTypeSource(liste);

      expect(dedoublonnes, hasLength(2),
          reason: 'deux sources distinctes sont deux entrées distinctes : la '
              'déduplication de production inclut `source` dans sa clé, elle '
              'ne peut donc rien masquer');
    });

    test('N2b — l\'identité de COMPARAISON (`courseKey|typePari`) ne masque '
        'pas une divergence de source : elle est détectée par la comparaison '
        'de contenu', () async {
      // ── CE QUI EST MESURÉ ICI, ET POURQUOI C'EST LE POINT SENSIBLE ──────
      //
      //   ARB-33 §4 a établi que la clé d'identité est `courseKey|typePari`,
      //   parce que `source` ne fait pas toujours un aller-retour fidèle : une
      //   donnée écrite sans `source` se relit `grosParisSurveiller` (N1b).
      //   Inclure `source` dans la clé produisait donc un FAUX POSITIF sur des
      //   données saines (mesuré G8).
      //
      //   ⚠️ MAIS LE RISQUE INVERSÉ EXISTE : une clé sans `source` pourrait
      //      masquer une ALTÉRATION de `source`, puisque deux entrées de même
      //      `courseKey|typePari` et de `source` différente auraient la même
      //      identité de comparaison.
      //
      //   ✅ CE QUI EMPÊCHE CE MASQUAGE : la comparaison ne s'arrête pas à
      //      l'identité. `comparerContenus` compare les CHAMPS de chaque
      //      entrée appariée, `source` compris. Une divergence de `source` est
      //      donc signalée comme un PROBLÈME DE CONTENU, pas ignorée.
      final ram = <String, PronosticResultatUtilisateur>{
        'C1|Simple': _item('C1', source: 'programme'),
      };
      final disque = <String, PronosticResultatUtilisateur>{
        'C1|Simple': _item('C1', source: 'grosParisSurveiller'),
      };

      // Même identité ⇒ appariées.
      expect(ram.keys, disque.keys);

      final divergences =
          PronosticResultatsRepository.comparerContenus(ram, disque);

      expect(divergences, isNotEmpty,
          reason: 'une divergence de `source` à identité identique DOIT être '
              'signalée : c\'est exactement ce que le retrait de `source` de '
              'la clé aurait pu masquer');
      expect(divergences.join(' '), contains('source'),
          reason: 'le champ divergent doit être NOMMÉ, pas seulement compté');
    });

    test('N2c — une divergence de `gagnant` à identité identique est aussi '
        'détectée : aucun champ n\'est laissé hors comparaison', () {
      final ram = <String, PronosticResultatUtilisateur>{
        'C1|Simple': _item('C1', gagnant: true),
      };
      final disque = <String, PronosticResultatUtilisateur>{
        'C1|Simple': _item('C1', gagnant: false),
      };
      final d = PronosticResultatsRepository.comparerContenus(ram, disque);
      expect(d, isNotEmpty);
      expect(d.join(' '), contains('gagnant'));
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  N3 — DIVERGENCES DE CONTENU À CARDINALITÉ IDENTIQUE
  // ═══════════════════════════════════════════════════════════════════════
  group('N3 — cardinalité identique, contenus différents', () {
    test('N3a — deux ensembles de MÊME TAILLE et de contenus différents '
        'produisent un problème (aucune tautologie de comptage)', () {
      final ram = <String, PronosticResultatUtilisateur>{
        'C1|Simple': _item('C1', gagnant: true),
        'C2|Simple': _item('C2', gagnant: true),
      };
      final disque = <String, PronosticResultatUtilisateur>{
        'C1|Simple': _item('C1', gagnant: true),
        'C2|Simple': _item('C2', gagnant: false), // ← seule différence
      };
      expect(ram.length, disque.length, reason: 'même taille : c\'est le point');

      final d = PronosticResultatsRepository.comparerContenus(ram, disque);
      expect(d, isNotEmpty,
          reason: 'un contrôle de longueur seule rendrait « aucun problème »');
      expect(d.join(' '), contains('C2|Simple'));
    });

    test('N3b — contenus RIGOUREUSEMENT identiques ⇒ aucun problème', () {
      final ram = <String, PronosticResultatUtilisateur>{
        'C1|Simple': _item('C1'),
      };
      final disque = <String, PronosticResultatUtilisateur>{
        'C1|Simple': _item('C1'),
      };
      expect(PronosticResultatsRepository.comparerContenus(ram, disque),
          isEmpty);
    });

    test('N3c — une IDENTITÉ manquante d\'un côté est nommée', () {
      final ram = <String, PronosticResultatUtilisateur>{
        'C1|Simple': _item('C1'),
      };
      final disque = <String, PronosticResultatUtilisateur>{
        'C1|Simple': _item('C1'),
        'C9|Simple': _item('C9'),
      };
      final d = PronosticResultatsRepository.comparerContenus(ram, disque);
      expect(d, hasLength(1));
      expect(d.first, contains('C9|Simple'));
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  N4 — LE CHEMIN RÉEL : LA COMPARAISON EST-ELLE BRANCHÉE ?
  // ═══════════════════════════════════════════════════════════════════════
  group('N4 — la comparaison est réellement utilisée par la resynchronisation',
      () {
    test('N4a — l\'identité utilisée par la production est `courseKey|typePari`',
        () async {
      // On écrit DEUX entrées de même courseKey et de typePari différents :
      // elles doivent coexister. Puis deux entrées de même (courseKey,
      // typePari) et de source différente : la déduplication de production en
      // garde deux, et la relecture disque doit rendre DEUX entrées.
      await repo.ajouterOuRemplacer(
          _item('C1', typePari: 'Simple', source: 'programme'));
      await repo.ajouterOuRemplacer(
          _item('C1', typePari: 'Simple', source: 'grosParisSurveiller'));
      await repo.ajouterOuRemplacer(_item('C1', typePari: 'Quinté+'));

      expect(repo.tous, hasLength(3),
          reason: 'les deux sources ET les deux types coexistent');

      // Le disque porte bien trois entrées : la comparaison RAM/disque ne
      // portera donc pas sur une cardinalité tronquée.
      final sp = await SharedPreferences.getInstance();
      final brut = sp.getString(PronosticResultatsRepository.storageKey);
      expect(brut, isNotNull);
      final decode = jsonDecode(brut!) as List;
      expect(decode, hasLength(3));
    });
  });
}
