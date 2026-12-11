// ═══════════════════════════════════════════════════════════════════════════
//  É10 RENFORCÉE · INVESTIGATION 1 — VALIDATION NUMÉRIQUE DE
//  `identiteDepuisContenu()`
// ═══════════════════════════════════════════════════════════════════════════
//
//  ⛔ CE QUE CETTE CONTRE-ÉPREUVE ÉTABLIT, ET CE QU'ELLE NE FABRIQUE PAS.
//
//  `[DÉCLARÉ]` L'inspection indépendante du ZIP R16 a relevé, par lecture
//  statique, que `identiteDepuisContenu()` convertit `reunion`/`course` par
//  `.toInt()` sans vérifier le caractère ENTIER de la valeur. Une réunion
//  `7.5` deviendrait alors `7`, et une course `14.5` deviendrait `14`.
//
//  `[MESURÉ]` (sondage Dart hors projet, /tmp/e10probe) — trois faits qui
//  conditionnent la rédaction de ces tests :
//    1. `jsonDecode('{"reunion":1e400}')` rend `Infinity` (`double`). Le
//       débordement numérique est donc un chemin RÉEL vers un `num` non fini,
//       depuis un contenu simplement STOCKÉ — sans code hostile.
//    2. `(1e400 as num).toInt()` LÈVE `UnsupportedError`. En R16, un contenu
//       conservé portant `1e400` fait donc ÉCHOUER la fonction au lieu de la
//       faire rendre `null` : le parcours appelant est interrompu.
//    3. `jsonDecode('NaN')` et `jsonDecode('Infinity')` LÈVENT une
//       `FormatException` : `NaN` n'est PAS atteignable par un contenu JSON.
//       Aucune exigence n'est donc formulée ici sur `NaN` — ce serait éprouver
//       un chemin qui n'existe pas.
//    4. `double.infinity == double.infinity.truncateToDouble()` vaut `true`.
//       Un contrôle d'intégralité par `truncateToDouble` SEUL laisserait donc
//       passer l'infini : le contrôle doit aussi porter sur `isFinite`.
//
//  ⚠️ CES TESTS SONT ÉCRITS COMME DES EXIGENCES DE CONTRAT, PAS COMME DES
//     PRÉDICTIONS. Ceux qui échouent en R16 constituent les constats à
//     documenter ; ils ne sont pas affaiblis pour devenir verts.
//
//  Sources des exigences, lues dans le code et non supposées :
//   · `IdentiteCoursePmu.construire` (`resultat_officiel_repository.dart:171`)
//     exige `int?` et valide un aller-retour calendaire ;
//   · `IdentiteCoursePmu.estValide` (`:108`) exige `numReunion > 0`,
//     `numCourse > 0`, et `1900 <= year <= 2200` ;
//   · le commentaire de `identiteDepuisContenu` (`:793-795`) déclare :
//     « on accepte l'entier exact, jamais un arrondi ».

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/data/connaissances/_core/identifiants.dart';
import 'package:pronostic_hippique/services/chaine_financiere_officielle.dart';
import 'package:pronostic_hippique/services/resultat_officiel_repository.dart';

/// Construit le contenu EXACT soumis à la fonction de production.
///
/// [rJson] et [cJson] sont des fragments JSON **littéraux** : ils permettent de
/// soumettre `7.0`, `7.5`, `1e400`, `"7"`… sans que `jsonEncode` ne normalise
/// la représentation (il écrirait `7` pour `7.0`, ce qui masquerait le cas).
String _contenu(String rJson, String cJson, String date) =>
    '{"dateCourse":"$date","reunion":$rJson,"course":$cJson}';

/// Le seul point d'entrée de production, exercé TEL QUEL.
IdentiteCoursePmu? _ref(String rJson, String cJson, String date) =>
    identiteDepuisContenu(_contenu(rJson, cJson, date));

/// Variante typée : encode la valeur comme le ferait un producteur Dart.
IdentiteCoursePmu? _refEncode(Object? r, Object? c, String date) =>
    identiteDepuisContenu(
      '{"dateCourse":"$date","reunion":${jsonEncode(r)},'
      '"course":${jsonEncode(c)}}',
    );

void main() {
  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE 1 — CONTRAT NOMINAL : LES ENTIERS EXACTS SONT ACCEPTÉS
  // ═════════════════════════════════════════════════════════════════════════

  test('ID-1 — réunion 7 et course 14 (entiers JSON) ⇒ identité exacte', () {
    final IdentiteCoursePmu? id = _ref('7', '14', '2026-12-10');
    expect(id, isNotNull, reason: '★ un entier exact doit rester accepté');
    expect(id!.numReunion, 7);
    expect(id.numCourse, 14);
    expect(id.courseKey, 'R7C14_10122026');
  });

  test('ID-2 — réunion 7.0 et course 14.0 (doubles entiers) ⇒ identité exacte',
      () {
    //   Le commentaire du code dit : « on accepte l'entier exact, jamais un
    //   arrondi ». Un `double` de valeur 7.0 EST un entier exact : il doit être
    //   accepté, sinon on casserait la compatibilité des producteurs que ce
    //   commentaire déclare exister.
    final IdentiteCoursePmu? id = _ref('7.0', '14.0', '2026-12-10');
    expect(id, isNotNull,
        reason: '★ 7.0 est un entier EXACT : le refuser serait une régression');
    expect(id!.numReunion, 7);
    expect(id.numCourse, 14);
    expect(id.courseKey, 'R7C14_10122026');
  });

  test('ID-3 — réunion 7.5 (fractionnaire) ne doit JAMAIS produire une identité',
      () {
    //   ★ CŒUR DE L'INVESTIGATION. Une réunion fractionnaire n'existe pas dans
    //     le référentiel PMU. La tronquer à 7 fabriquerait l'identité d'une
    //     AUTRE course — la réunion 7 — et attribuerait à cette course un
    //     contenu qui ne lui appartient pas.
    expect(_ref('7.5', '14', '2026-12-10'), isNull,
        reason: '★ une réunion FRACTIONNAIRE doit être REFUSÉE, jamais '
            'tronquée : la troncature fabriquerait une identité réelle '
            'appartenant à une autre course');
  });

  test('ID-4 — course 14.5 (fractionnaire) ne doit JAMAIS produire une identité',
      () {
    expect(_ref('7', '14.5', '2026-12-10'), isNull,
        reason: '★ une course FRACTIONNAIRE doit être REFUSÉE, jamais '
            'tronquée : 14.5 → 14 fabriquerait l\'identité de la course 14');
  });

  test('ID-5 — les deux composantes fractionnaires ⇒ refus', () {
    expect(_ref('7.8', '14.5', '2026-12-10'), isNull,
        reason: '★ 7.8 → 7 et 14.5 → 14 : deux troncatures cumulées');
  });

  test('ID-6 — fractionnaire TRÈS proche de l\'entier ⇒ refus', () {
    //   Un écart de 1e-9 n'est pas plus « entier » qu'un écart de 0.5 : le
    //   contrat est l'ENTIER EXACT, pas « presque entier ». Aucun seuil de
    //   tolérance n'est inventé ici.
    expect(_ref('7.000000001', '14', '2026-12-10'), isNull,
        reason: '★ « presque 7 » n\'est pas 7 : aucun seuil de tolérance');
    expect(_ref('7', '14.999999999', '2026-12-10'), isNull,
        reason: '★ « presque 15 » n\'est pas 15');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE 2 — VALEURS HORS DOMAINE ET NON FINIES
  // ═════════════════════════════════════════════════════════════════════════

  test('ID-7 — zéros ⇒ refus (estValide exige > 0)', () {
    expect(_ref('0', '14', '2026-12-10'), isNull, reason: '★ réunion 0');
    expect(_ref('7', '0', '2026-12-10'), isNull, reason: '★ course 0');
    expect(_ref('0', '0', '2026-12-10'), isNull, reason: '★ les deux à zéro');
  });

  test('ID-8 — zéros fractionnaires ⇒ refus', () {
    expect(_ref('0.0', '14', '2026-12-10'), isNull, reason: '★ réunion 0.0');
    expect(_ref('7', '0.0', '2026-12-10'), isNull, reason: '★ course 0.0');
  });

  test('ID-9 — négatifs ⇒ refus', () {
    expect(_ref('-7', '14', '2026-12-10'), isNull, reason: '★ réunion négative');
    expect(_ref('7', '-14', '2026-12-10'), isNull, reason: '★ course négative');
    expect(_ref('-7.5', '14', '2026-12-10'), isNull,
        reason: '★ réunion négative ET fractionnaire : −7.5 → −7 par toInt() '
            'tronque VERS ZÉRO, donc vers une valeur encore différente');
  });

  test('ID-10 — `num` non fini ATTEIGNABLE depuis un contenu JSON ⇒ refus, '
      'SANS exception levée', () {
    //   Chemin établi par mesure, non par hypothèse :
    //     jsonDecode('{"reunion":1e400}') rend Infinity (double) ;
    //     (1e400 as num).toInt() LÈVE UnsupportedError.
    //   ⇒ En R16, un contenu conservé portant `1e400` fait LEVER la fonction.
    //     Le parcours appelant (purge, index, conservation) est interrompu.
    //     L'exigence est donc : refuser AVANT toute conversion.
    expect(() => _ref('1e400', '14', '2026-12-10'), returnsNormally,
        reason: '★ un contenu stocké non nul ne doit jamais faire lever la '
            'fonction : mesuré, (1e400).toInt() lève UnsupportedError');
    expect(_ref('1e400', '14', '2026-12-10'), isNull,
        reason: '★ Infinity ne désigne aucune réunion');

    expect(() => _ref('7', '1e400', '2026-12-10'), returnsNormally,
        reason: '★ même exigence sur la composante course');
    expect(_ref('7', '1e400', '2026-12-10'), isNull);

    expect(() => _ref('-1e400', '14', '2026-12-10'), returnsNormally,
        reason: '★ negativeInfinity : également refusé sans conversion');
    expect(_ref('-1e400', '14', '2026-12-10'), isNull);

    //   `NaN` n'est PAS atteignable par un contenu JSON : jsonDecode('NaN')
    //   lève une FormatException (mesuré). Le cas est donc documenté ici sans
    //   être exigé de la fonction — on n'éprouve pas un chemin inexistant.
    expect(() => jsonDecode('NaN'), throwsFormatException,
        reason: '★ constat : NaN n\'est pas du JSON ; il ne peut pas entrer '
            'par la colonne `contenu`');
  });

  test('ID-11 — valeur hors domaine admissible d\'une réunion PMU', () {
    //   Aucune plage métier n'est inventée ici : borner `numReunion` serait une
    //   NOUVELLE règle métier, interdite par la consigne (§6.2). Ce test
    //   DOCUMENTE le contrat actuel : une valeur qu'aucun opérateur ne publie
    //   ne doit jamais être TRONQUÉE en une autre valeur ; elle est soit
    //   refusée, soit conservée telle quelle.
    final IdentiteCoursePmu? absurde = _ref('10000', '14', '2026-12-10');
    expect(absurde == null || absurde.numReunion == 10000, isTrue,
        reason: '★ réunion 10000 : soit refusée, soit conservée TELLE QUELLE. '
            'Jamais tronquée en une autre valeur');

    //   Le corollaire qui compte : elle ne rejoint la vraie course de réunion 7.
    final IdentiteCoursePmu? vraie = _ref('7', '14', '2026-12-10');
    expect(vraie, isNotNull);
    expect(absurde?.courseKey, isNot(equals(vraie!.courseKey)));
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE 3 — TYPES ET CONTENUS NON NUMÉRIQUES
  // ═════════════════════════════════════════════════════════════════════════

  test('ID-12 — chaînes de caractères ⇒ refus (types JSON inattendus)', () {
    expect(_ref('"7"', '14', '2026-12-10'), isNull,
        reason: '★ "7" est une CHAÎNE : la convertir serait une règle '
            'd\'acceptation NOUVELLE, non déclarée historiquement');
    expect(_ref('7', '"14"', '2026-12-10'), isNull, reason: '★ "14" chaîne');
    expect(_ref('"7"', '"14"', '2026-12-10'), isNull, reason: '★ les deux');
    expect(_refEncode('7', '14', '2026-12-10'), isNull,
        reason: '★ via jsonEncode aussi : les chaînes restent refusées');
  });

  test('ID-13 — champs absents ⇒ refus', () {
    expect(identiteDepuisContenu('{"dateCourse":"2026-12-10","reunion":7}'),
        isNull,
        reason: '★ `course` absent');
    expect(identiteDepuisContenu('{"dateCourse":"2026-12-10","course":14}'),
        isNull,
        reason: '★ `reunion` absent');
    expect(identiteDepuisContenu('{"reunion":7,"course":14}'), isNull,
        reason: '★ `dateCourse` absent');
  });

  test('ID-14 — contenu JSON invalide ⇒ refus', () {
    expect(identiteDepuisContenu(''), isNull, reason: '★ chaîne vide');
    expect(identiteDepuisContenu('pas du json'), isNull,
        reason: '★ texte non JSON');
    expect(identiteDepuisContenu('[1,2,3]'), isNull,
        reason: '★ tableau JSON, pas un objet');
    expect(identiteDepuisContenu('null'), isNull, reason: '★ null JSON');
  });

  test('ID-15 — `dateCourse` d\'un type inattendu ⇒ refus', () {
    expect(
        identiteDepuisContenu('{"dateCourse":20261210,"reunion":7,"course":14}'),
        isNull,
        reason: '★ date numérique : la lecture attend une chaîne');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE 4 — DATES
  // ═════════════════════════════════════════════════════════════════════════

  test('ID-16 — dates inexistantes ⇒ refus', () {
    expect(_ref('7', '14', '2026-02-31'), isNull, reason: '★ 31 février');
    expect(_ref('7', '14', '2026-04-31'), isNull, reason: '★ 31 avril (30 jours)');
    expect(_ref('7', '14', '2027-02-29'), isNull,
        reason: '★ 29 février d\'une année NON bissextile');
    expect(_ref('7', '14', '2026-13-01'), isNull, reason: '★ mois 13');
    expect(_ref('7', '14', '2026-00-10'), isNull, reason: '★ mois 0');
    expect(_ref('7', '14', '2026-12-00'), isNull, reason: '★ jour 0');
  });

  test('ID-17 — dates bissextiles VALIDES ⇒ acceptées', () {
    final IdentiteCoursePmu? id = _ref('7', '14', '2028-02-29');
    expect(id, isNotNull,
        reason: '★ 2028 est bissextile : le 29 février est une date RÉELLE');
    expect(id!.date.day, 29);
    expect(id.date.month, 2);
    expect(id.courseKey, 'R7C14_29022028');
  });

  test('ID-18 — 29 février d\'une année séculaire non bissextile ⇒ refus', () {
    //   ⚠️ 1900 n'est PAS bissextile (séculaire non divisible par 400) ;
    //      2000 l'est. Vérifie que le contrôle calendrier est réel.
    expect(_ref('7', '14', '1900-02-29'), isNull,
        reason: '★ 1900 n\'est pas bissextile');
    expect(_ref('7', '14', '2000-02-29'), isNotNull,
        reason: '★ 2000 est bissextile (divisible par 400)');
  });

  test('ID-19 — année hors domaine `estValide` ⇒ refus', () {
    expect(_ref('7', '14', '1899-12-10'), isNull,
        reason: '★ year < 1900 : estValide refuse');
    expect(_ref('7', '14', '2201-12-10'), isNull,
        reason: '★ year > 2200 : estValide refuse');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  GROUPE 5 — DÉMONSTRATION DE LA CONSÉQUENCE DE PRODUCTION
  // ═════════════════════════════════════════════════════════════════════════
  //
  //  ⛔ CE GROUPE MESURE CE QUE LA TRONCATURE PERMET D'ATTEINDRE, et pas
  //     seulement ce que la fonction rend.
  //
  //  `[DÉRIVÉ]` `cleCourseIdentite()` hache `date|R|C`. Si `7.5` devient `7`,
  //  alors le contenu d'une réunion INEXISTANTE produit la MÊME clé canonique
  //  que la réunion 7 réellement conservée. Les deux identités sont alors
  //  réunies dans le même ensemble de `ResolutionIdentitePmu` :
  //   · si elles sont ÉGALES, aucune ambiguïté n'est signalée — le contenu
  //     falsifié se fond dans la vraie course ;
  //   · si elles diffèrent, la résolution répond `ambigu` et REFUSE — la vraie
  //     course devient alors NON RAPPROCHABLE, donc exclue des statistiques.
  //
  //  ⚠️ Ces tests sont écrits en « garde » : si la fonction refuse déjà la
  //     valeur, la conséquence est IMPOSSIBLE et le test passe en constatant
  //     l'absence de conséquence. Ils ne deviennent des ÉCHECS que si la
  //     fonction fabrique effectivement l'identité usurpée.

  test('ID-20 — une réunion fractionnaire ne partage PAS la clé canonique de la '
      'vraie course', () {
    const String date = '2026-12-10';

    final IdentiteCoursePmu? vraie = _ref('7', '14', date);
    final IdentiteCoursePmu? falsifiee = _ref('7.5', '14', date);
    expect(vraie, isNotNull, reason: 'la vraie course est lisible');

    if (falsifiee == null) {
      //   ✔ Comportement CORRECT : le contenu falsifié ne produit pas
      //     d'identité, donc aucune clé, donc aucune fusion possible.
      return;
    }

    //   ✘ DÉFAUT ÉTABLI : une réunion 7.5 a produit une identité. On mesure
    //     alors si cette identité usurpe la clé de la vraie course.
    final String cleVraie = cleCourseIdentite(
      dateCourse: date,
      reunion: vraie!.numReunion,
      course: vraie.numCourse,
    );
    final String cleFalsifiee = cleCourseIdentite(
      dateCourse: date,
      reunion: falsifiee.numReunion,
      course: falsifiee.numCourse,
    );
    expect(cleFalsifiee, isNot(equals(cleVraie)),
        reason: '★ DÉFAUT : 7.5 a été tronqué en 7 et produit la clé '
            'canonique de la VRAIE course R7C14 — le contenu d\'une réunion '
            'inexistante est attribué à une course réelle '
            '(clé usurpée : $cleFalsifiee)');
  });

  test('ID-21 — la troncature ne fabrique jamais la courseKey PMU exacte d\'une '
      'course existante', () {
    const String date = '2026-12-10';
    final IdentiteCoursePmu? vraie = _ref('7', '14', date);
    expect(vraie, isNotNull);

    final IdentiteCoursePmu? falsifiee = _ref('7.5', '14', date);
    if (falsifiee == null) return; // correct

    expect(falsifiee.courseKey, isNot(equals(vraie!.courseKey)),
        reason: '★ DÉFAUT : la réunion 7.5 produit EXACTEMENT la courseKey PMU '
            'R7C14_10122026 de la vraie course. Toute la chaîne financière '
            '(L0, L1, rapports, gains) indexe sur cette clé');
  });

  test('ID-22 — deux contenus DISTINCTS ne rendent jamais des identités ÉGALES',
      () {
    //   `identiteDepuisContenu` est le SEUL point de passage des composantes
    //   vers `IdentiteCoursePmu` pour les contenus conservés. Si deux contenus
    //   distincts (7.5 et 7) rendent la MÊME identité, la protection `ambigu`
    //   de `ResolutionIdentitePmu` devient INOPÉRANTE pour ce cas : elle ne
    //   peut pas distinguer deux identités devenues égales.
    const String date = '2026-12-10';
    final IdentiteCoursePmu? a = _ref('7', '14', date);
    final IdentiteCoursePmu? b = _ref('7.5', '14', date);

    if (b == null) return; // correct : aucune collision possible
    expect(a == b, isFalse,
        reason: '★ DÉFAUT : deux contenus DIFFÉRENTS (réunion 7 et réunion '
            '7.5) rendent des identités ÉGALES. L\'ensemble '
            '`ResolutionIdentitePmu.identites` les fusionne, et le motif '
            '`ambigu` ne peut plus les distinguer');
  });

  test('ID-23 — une course fractionnaire ne fabrique pas l\'identité de la '
      'course entière (symétrie)', () {
    const String date = '2026-12-10';
    final IdentiteCoursePmu? vraie = _ref('7', '14', date);
    final IdentiteCoursePmu? falsifiee = _ref('7', '14.5', date);
    expect(vraie, isNotNull);
    if (falsifiee == null) return;
    expect(falsifiee.courseKey, isNot(equals(vraie!.courseKey)),
        reason: '★ DÉFAUT symétrique : 14.5 → 14 usurpe R7C14_10122026');
  });
}
