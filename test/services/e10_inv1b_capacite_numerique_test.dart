// ═══════════════════════════════════════════════════════════════════════════
//  É10 RENFORCÉE · E10-01 — CONTRE-ÉPREUVES COMPLÉMENTAIRES
//  « Une conversion acceptée ne doit pas fabriquer une identité DIFFÉRENTE
//    de la valeur numérique admissible. »
// ═══════════════════════════════════════════════════════════════════════════
//
//  POURQUOI CE FICHIER EXISTE
//  ──────────────────────────
//  La correction E10-01 (commit 6acb4d3) contrôle `isFinite` puis l'intégralité
//  (`v != v.truncateToDouble()`). Ces deux contrôles arrêtent l'infini et le
//  fractionnaire. Ils **ne disent rien** de la capacité de `int` à représenter
//  la valeur : un `double` fini, entier, mais plus grand que 2^63 n'est ni
//  infini ni fractionnaire.
//
//  `[MESURÉ]` (sondage Dart hors projet) : en Dart, `(1e20).toInt()` ne lève
//  pas — il **SATURE** à 9223372036854775807. Huit valeurs distinctes
//  (`1e19`, `1.5e19`, `2e19`, `1e20`, `1e30`, `1e308`, `9223372036854775808`,
//  `12345678901234567890`) produisent donc **le même `int`**.
//
//  Conséquence mesurée sur la fonction de production en 6c2ee23 :
//  huit contenus distincts rendent la MÊME `courseKey`
//  `R9223372036854775807C14_10122026`. C'est exactement ce que l'exigence
//  interdit.
//
//  ⚠️ LA LIMITE DE PRÉCISION DU DÉCODEUR N'EST PAS CORRIGÉE ICI.
//     `jsonDecode('7.0000000000000001')` rend `7.0` : la perte a lieu DANS le
//     décodeur, avant toute lecture. Elle est mesurée et documentée (ID-36),
//     jamais imputée à tort à la fonction.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/data/connaissances/_core/identifiants.dart';
import 'package:pronostic_hippique/services/chaine_financiere_officielle.dart';
import 'package:pronostic_hippique/services/resultat_officiel_repository.dart';

String _c(String rJson, String cJson, [String date = '2026-12-10']) =>
    '{"dateCourse":"$date","reunion":$rJson,"course":$cJson}';

/// Le seul point d'entrée de production, exercé tel quel.
IdentiteCoursePmu? _id(String rJson, String cJson) => identiteDepuisContenu(
      _c(rJson, cJson),
    );

/// 2^63, borne haute EXCLUSIVE de l'intervalle des `int` signés 64 bits.
const double k2p63 = 9223372036854775808.0;

void main() {
  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE 6 — CAPACITÉ DE REPRÉSENTATION D'UN `int`
  // ═════════════════════════════════════════════════════════════════════════

  test('ID-28 — un `double` fini HORS capacité int ne doit pas être saturé', () {
    //   `[MESURÉ]` : (1e19).toInt(), (1e20).toInt(), (1e30).toInt(),
    //   (1e308).toInt() rendent TOUS 9223372036854775807. Aucune de ces
    //   valeurs n'est un numéro de réunion admissible, mais surtout : aucune
    //   conversion ne doit FABRIQUER une valeur qui n'est pas la leur.
    for (final String r in <String>['1e19', '1e20', '1e30', '1e308']) {
      expect(_id(r, '14'), isNull,
          reason: '★ réunion "$r" : un double fini hors capacité int doit être '
              'REFUSÉ, jamais saturé à 9223372036854775807');
    }
    for (final String c in <String>['1e19', '1e20', '1e30', '1e308']) {
      expect(_id('7', c), isNull,
          reason: '★ course "$c" : même exigence sur la seconde composante');
    }
  });

  test('ID-29 — les équivalents NÉGATIFS ne doivent pas être saturés', () {
    for (final String r in <String>['-1e19', '-1e20', '-1e30', '-1e308']) {
      expect(_id(r, '14'), isNull,
          reason: '★ réunion "$r" : (double négatif).toInt() sature à '
              '-9223372036854775808 — refus attendu');
    }
    for (final String c in <String>['-1e19', '-1e20', '-1e30']) {
      expect(_id('7', c), isNull, reason: '★ course "$c"');
    }
  });

  test('ID-30 — AUCUNE COLLISION : des valeurs numériques distinctes ne '
      'produisent jamais la même identité', () {
    //   ★ C'EST L'EXIGENCE CENTRALE DU §5 : « une conversion acceptée ne
    //     fabrique pas une identité différente de la valeur numérique
    //     admissible ». Ici la collision est mesurée, pas supposée.
    final List<String> entrees = <String>[
      '1e19', '1.5e19', '2e19', '1e20', '1e30', '1e308',
      '9223372036854775808', '12345678901234567890',
    ];

    final Map<String, List<String>> parCle = <String, List<String>>{};
    for (final String r in entrees) {
      final IdentiteCoursePmu? id = _id(r, '14');
      if (id == null) continue; // correct : refusé, aucune clé produite
      parCle.putIfAbsent(id.courseKey, () => <String>[]).add(r);
    }

    final List<String> collisions = <String>[
      for (final MapEntry<String, List<String>> e in parCle.entries)
        if (e.value.length > 1) '${e.key} ← ${e.value}',
    ];

    expect(collisions, isEmpty,
        reason: '★ DÉFAUT DE SATURATION : ${parCle.length} clé(s) pour '
            '${entrees.length} entrées distinctes. Collisions : $collisions');
  });

  test('ID-31 — la clé canonique respecte elle aussi l\'absence de collision',
      () {
    //   `cleCourseIdentite` hache `date|R|C`. Une saturation produit une clé
    //   canonique identique pour des contenus distincts : la protection
    //   `ambigu` de `ResolutionIdentitePmu` redevient alors inopérante,
    //   exactement comme dans E10-01.
    final Map<String, List<String>> parCle = <String, List<String>>{};
    for (final String r in <String>['1e19', '1e20', '1e30', '1e308']) {
      final IdentiteCoursePmu? id = _id(r, '14');
      if (id == null) continue;
      final String cle = cleCourseIdentite(
        dateCourse: '2026-12-10',
        reunion: id.numReunion,
        course: id.numCourse,
      );
      parCle.putIfAbsent(cle, () => <String>[]).add(r);
    }
    final List<String> collisions = <String>[
      for (final MapEntry<String, List<String>> e in parCle.entries)
        if (e.value.length > 1) '${e.key} ← ${e.value}',
    ];
    expect(collisions, isEmpty,
        reason: '★ DÉFAUT : clé(s) canonique(s) partagée(s) par des réunions '
            'distinctes : $collisions');
  });

  test('ID-32 — les grands entiers EXACTEMENT représentables restent acceptés',
      () {
    //   Le bornage ne doit pas devenir une interdiction des grands nombres :
    //   un `int` Dart accepte jusqu'à 2^63-1, et 2^53 est exactement
    //   représentable en `double`. Ces valeurs traversent le chemin `is int`
    //   (entiers JSON) et doivent rester intactes.
    final IdentiteCoursePmu? p53 = _id('9007199254740993', '14');
    expect(p53, isNotNull, reason: '★ 2^53+1 arrive en `int` : accepté');
    expect(p53!.numReunion, 9007199254740993,
        reason: '★ la valeur doit être CONSERVÉE, jamais altérée');

    final IdentiteCoursePmu? maxInt = _id('9223372036854775807', '14');
    expect(maxInt, isNotNull,
        reason: '★ 2^63-1 arrive en `int` JSON : aucune conversion, donc aucun '
            'risque de saturation');
    expect(maxInt!.numReunion, 9223372036854775807);

    //   ⚠️ `-2^63` arrive lui aussi en `int` (`jsonDecode` mesuré), mais il est
    //      refusé par la règle MÉTIER PRÉEXISTANTE `estValide`
    //      (`numReunion > 0`), et non par un contrôle de capacité. Ce n'est
    //      donc pas un défaut, et ce n'est pas non plus une troncature : la
    //      valeur n'est jamais convertie. On documente les deux faits.
    expect(_id('-9223372036854775808', '14'), isNull,
        reason: '★ -2^63 : refusé par `estValide` (numReunion > 0), règle '
            'métier PRÉEXISTANTE — aucun rapport avec la capacité int');
  });

  test('ID-33 — les entiers exacts usuels restent acceptés (non-régression)',
      () {
    //   Garde explicite : le bornage ne doit PAS casser ce que E10-01 a établi.
    for (final (String rj, int attendu) in <(String, int)>[
      ('7', 7),
      ('7.0', 7),
      ('14.0', 14),
      ('10000.0', 10000),
      ('30.0', 30),
    ]) {
      final IdentiteCoursePmu? id = _id(rj, '14');
      expect(id, isNotNull, reason: '★ réunion "$rj" doit rester acceptée');
      expect(id!.numReunion, attendu,
          reason: '★ "$rj" doit conserver sa valeur exacte');
    }
    //   Et une réunion 10 000 sous forme ENTIÈRE JSON reste acceptée : aucune
    //   limite métier n'est introduite (§5).
    final IdentiteCoursePmu? r10000 = _id('10000', '14');
    expect(r10000, isNotNull);
    expect(r10000!.numReunion, 10000);
  });

  test('ID-34 — frontière 2^63 : la borne est EXCLUSIVE et le résultat exact',
      () {
    //   `[MESURÉ]` : en double, 2^63 et 2^63-1 sont INDISTINGUABLES
    //   (9223372036854775807.0 == 9223372036854775808.0 vaut true). Une borne
    //   `v < 2^63` refuse donc 2^63 en double — et c'est correct : sous forme
    //   DOUBLE, aucune valeur ≥ 2^63 ne doit être convertie.
    //
    //   ⚠️ Sous forme ENTIÈRE JSON, 2^63-1 arrive en `int` : il est accepté
    //      (ID-32). Les deux chemins ne se confondent pas.
    expect(_id('9223372036854775808', '14'), isNull,
        reason: '★ 2^63 sous forme de double : refusé, il n\'est pas '
            'représentable comme int et ne doit pas saturer');
    expect(_id('9223372036854775807.0', '14'), isNull,
        reason: '★ 2^63-1 écrit en DOUBLE est indistinguable de 2^63 '
            '(mesuré) : il est donc refusé — jamais saturé');
    //   Le même nombre sous forme entière passe : chemin `is int`.
    expect(_id('9223372036854775807', '14'), isNotNull,
        reason: '★ 2^63-1 sous forme ENTIÈRE : conservé exactement');
  });

  test('ID-39 — immédiatement AU-DESSUS de la frontière : 2^63+1 ne doit pas '
      'produire l\'identité de 2^63-1', () {
    //   ══════════════════════════════════════════════════════════════════════
    //   CE QUE CETTE CONTRE-ÉPREUVE AJOUTE `[MESURÉ]`
    //   ══════════════════════════════════════════════════════════════════════
    //   ID-28 à ID-36 testaient déjà 1e19 / 1e20 / 1e30 / 1e308 et 2^63. Il
    //   manquait le voisinage IMMÉDIAT de la frontière, et surtout la
    //   vérification que le SEUL entier que la saturation fabriquait
    //   (`9223372036854775807`) ne se retrouve pas sur deux entrées distinctes.
    //
    //   Sondage Dart (tool/, jetable) sur la fonction de PRODUCTION :
    //     « 9223372036854775809 »  → double 9.2233720368547758e18 → REFUSÉ
    //     «-9223372036854775809 »  → double -9.2233720368547758e18 → REFUSÉ
    //     « 9223372036854775807 »  → int, ACCEPTÉ, conservé tel quel
    //     « 9223372036854775808 »  → double 9.2233720368547758e18 → REFUSÉ
    //   Aucune de ces entrées ne rend une identité; aucune ne collisionne.
    expect(_id('9223372036854775809', '14'), isNull,
        reason: '★ 2^63+1 : hors capacité sous sa forme décodée (double) — '
            'refusé, jamais saturé à 9223372036854775807');
    expect(_id('-9223372036854775809', '14'), isNull,
        reason: '★ -(2^63+1) : symétrique');
    expect(_id('7', '9223372036854775809'), isNull,
        reason: '★ même exigence sur le champ COURSE');

    //   ★ LE CŒUR : la valeur fabriquée par l'ancienne saturation est
    //     9223372036854775807. Elle ne doit apparaître QUE pour l'entrée qui
    //     vaut réellement 2^63-1 — jamais pour une entrée voisine.
    final IdentiteCoursePmu? maxInt = _id('9223372036854775807', '14');
    expect(maxInt, isNotNull,
        reason: '★ 2^63-1 sous forme ENTIÈRE reste accepté (règle inchangée)');
    expect(maxInt!.numReunion, 9223372036854775807,
        reason: '★ valeur conservée exactement, non fabriquée');

    for (final String voisin in <String>[
      '9223372036854775808',
      '9223372036854775809',
      '1e19',
      '-9223372036854775809',
    ]) {
      expect(_id(voisin, '14'), isNull,
          reason: '★ "$voisin" ne doit PAS produire 9223372036854775807 par '
              'saturation : ce serait la collision corrigée en E10-01-b');
    }
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE 7 — PRÉCISION DU DÉCODEUR JSON (limite NON corrigée)
  // ═════════════════════════════════════════════════════════════════════════

  test('ID-35 — la perte de précision a lieu DANS jsonDecode, avant la fonction',
      () {
    //   `[MESURÉ]` : jsonDecode('7.0000000000000001') rend 7.0 ; idem pour
    //   6.9999999999999999. La fonction reçoit 7.0 dans les DEUX cas et ne
    //   peut donc pas les distinguer — aucune lecture du contenu ne le peut,
    //   puisque le texte original a déjà été converti.
    expect(jsonDecode('7.0000000000000001'), 7.0,
        reason: '★ constat : deux textes distincts décodent au MÊME double');
    expect(jsonDecode('6.9999999999999999'), 7.0,
        reason: '★ idem pour la borne inférieure');

    //   ★ RECTIFICATION DU 12/12/2026 (É10 renforcée, E10-R1, PC-13).
    //
    //   Jusqu'au commit `ca52eba`, cette contre-épreuve FIXAIT la limite :
    //   elle attendait `numReunion == 7`, parce qu'une validation placée après
    //   `jsonDecode` ne peut pas voir la précision déjà perdue. Les deux
    //   constats ci-dessus restent vrais et restent vérifiés.
    //
    //   La limite est désormais levée À LA BONNE FRONTIÈRE : le contrôle
    //   `identitePrecisionPerdue` s'exerce sur le TEXTE du contenu, avant
    //   décodage. L'ancienne assertion est donc inversée, sur demande
    //   explicite ; sa preuve d'origine reste dans l'historique git et dans
    //   `docs/SUIVI_E10_RENFORCEE_CHANTIER56.md`.
    expect(_id('7.0000000000000001', '14'), isNull,
        reason: '★ le texte ne désigne PAS la réunion 7 : aucune identité');
    expect(_id('6.9999999999999999', '14'), isNull,
        reason: '★ idem pour la borne inférieure');
    expect(_id('7.0', '14')?.numReunion, 7,
        reason: '★ témoin : un entier exact écrit `7.0` reste accepté');

    //   Contre-exemple mesuré qui BORNE la limite : 14.000000000000001 ne
    //   s'arrondit pas à 14, et reste correctement refusé (fractionnaire).
    expect(jsonDecode('14.000000000000001'), isNot(14.0),
        reason: '★ un écart plus grand survit au décodage : il est donc refusé '
            'par le contrôle d\'intégralité');
    expect(_id('7', '14.000000000000001'), isNull,
        reason: '★ refusé, et c\'est le comportement correct');
  });

  test('ID-36 — le décodeur ne doit pas être réécrit : limite documentée', () {
    //   ⚠️ Cette contre-épreuve n'EXIGE RIEN de la fonction. Elle fixe le
    //      fait mesuré pour qu'il ne soit ni oublié ni présenté comme corrigé.
    //
    //   CE QUE LE CONTRAT EXIGE   : refuser toute valeur non entière.
    //   CE QUE LA FONCTION PEUT   : contrôler ce que `jsonDecode` lui rend.
    //   CE QU'ELLE NE PEUT PAS     : retrouver une précision détruite avant
    //                                sa première instruction.
    //
    //   Résolution possible seulement en contrôlant le texte brut — §4
    //   l'interdisait sans décision utilisateur. Décision rendue le
    //   12/12/2026 (E10-R1) : le décodeur n'est PAS réécrit ; un contrôle du
    //   texte des seuls champs d'identité précède le décodage (ID-35).
    expect(jsonDecode('7.0000000000000001') == jsonDecode('7.0'), isTrue,
        reason: '★ MESURÉ : deux contenus distincts rendent une valeur '
            'identique avant toute lecture par la fonction');
  });
}
