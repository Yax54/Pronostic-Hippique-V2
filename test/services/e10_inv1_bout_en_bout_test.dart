// ═══════════════════════════════════════════════════════════════════════════
//  É10 RENFORCÉE · INVESTIGATION 1 — CONTRE-ÉPREUVE DE BOUT EN BOUT
//  « Une identité fabriquée par troncature obtient-elle RÉELLEMENT le
//    résultat officiel d'une vraie course ? »
// ═══════════════════════════════════════════════════════════════════════════
//
//  POURQUOI CE FICHIER EST SÉPARÉ DU CONTRAT PUR
//  ─────────────────────────────────────────────
//  `e10_inv1_identite_numerique_test.dart` mesure ce que la FONCTION rend.
//  Ce fichier-ci mesure ce que le SYSTÈME fait de ce qu'elle rend, jusqu'au
//  consommateur final. La consigne (§6.2) l'exige explicitement :
//  « Ajouter au minimum une contre-épreuve de bout en bout pertinente
//    permettant de déterminer si une identité invalide peut actuellement être
//    rapprochée d'une véritable course et conduire à l'exploitation de ses
//    résultats officiels. »
//
//  CHEMIN EXERCÉ — EXACTEMENT CELUI DE LA PRODUCTION
//  ───────────────────────────────────────────────
//    ① ligne réelle dans la table `pronostics` (colonne `contenu`)
//    ② `StatistiquesComparatives.construireIndexIdentites()`
//         → `SELECT contenu FROM pronostics WHERE contenu IS NOT NULL`
//         → `identiteDepuisContenu(contenu)`           ← la fonction étudiée
//         → `cleCourseIdentite(date, R, C)`
//    ③ `ResolutionIdentitePmu.resolution`
//    ④ `arriveeOfficiellePourIdentite(identite)`
//         → L0 (`ArriveeOfficielleService`) puis L1 (`ResultatOfficielRepository`)
//
//  Aucune de ces étapes n'est simulée : la base est une vraie base sqflite
//  ouverte, le dépôt est celui de production, la fonction est celle de
//  production. Seul le RÉSULTAT OFFICIEL est injecté — il vient d'une source
//  tierce, il est normal de le fournir plutôt que d'attendre un serveur.
//
//  ⛔ CETTE CONTRE-ÉPREUVE N'EST PAS UNE HYPOTHÈSE.
//     Elle est écrite AVANT la correction et son journal est conservé.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_core/identifiants.dart'
    show cleCourseIdentite;
import 'package:pronostic_hippique/services/chaine_financiere_officielle.dart'
    show identiteDepuisContenu;
import 'package:pronostic_hippique/services/gain_calculator.dart'
    show RapportPmu; // rapport PMU officiel : donnée TIERCE fournie au dépôt
import 'package:pronostic_hippique/services/resultat_officiel_repository.dart'
    show
        EntreeResultatOfficiel,
        IdentiteCoursePmu,
        ResultatEcritureResultat,
        ResultatOfficielRepository;
import 'package:pronostic_hippique/services/statistiques_comparatives.dart';

const String kDateIso = '2026-12-10';
const int kVraieReunion = 7;
const int kVraieCourse = 14;

/// La clé canonique de la VRAIE course R7C14 du 10/12/2026.
final String kCleVraie = cleCourseIdentite(
  dateCourse: kDateIso,
  reunion: kVraieReunion,
  course: kVraieCourse,
);

/// Insère une ligne dans la table RÉELLE `pronostics`.
///
/// Le schéma exige `contenu NOT NULL`, `empreinte NOT NULL UNIQUE`,
/// `cree_le`, `maj_le`. Aucune contrainte n'est contournée.
Future<void> insererContenu(
  DepotSqlite depot, {
  required String id,
  required String contenu,
}) async {
  await depot.executerSqlParametre(
    'INSERT INTO pronostics '
    '(id, cle_course, date_course, contenu, empreinte, archive, cree_le, maj_le) '
    'VALUES (?, ?, ?, ?, ?, 0, ?, ?)',
    <Object?>[
      id,
      null,
      kDateIso,
      contenu,
      'empreinte_$id',
      kDateIso,
      kDateIso,
    ],
  );
}

/// Publie le résultat officiel de la VRAIE course R7C14 (arrivée seule).
Future<void> publierResultatVraieCourse(DepotSqlite depot) async {
  final IdentiteCoursePmu? id = IdentiteCoursePmu.construire(
    date: DateTime(2026, 12, 10),
    numReunion: kVraieReunion,
    numCourse: kVraieCourse,
  );
  expect(id, isNotNull, reason: 'la vraie identité est valide');
  final ResultatEcritureResultat r =
      await ResultatOfficielRepository.instance.enregistrer(
    entree: EntreeResultatOfficiel(
      identite: id!,
      arriveeGroupes: const <List<int>>[
        <int>[3],
      ],
      arriveeDefinitive: true,
      rapports: const <RapportPmu>[],
    ),
  );
  expect(r.estEcrit, isTrue,
      reason: '★ le résultat officiel doit être conservé : ${r.statut}');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory racine;
  late DepotSqlite depot;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    //   Isolation du singleton : sans ce vidage, une entrée publiée survivrait
    //   d'un test à l'autre et la démonstration serait invalide.
    await ResultatOfficielRepository.instance.viderPourTest();
    await PontElo.instance.fermer();

    racine = Directory.systemTemp.createTempSync('e10_inv1_e2e_');
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    final bool ok = await PontElo.instance.ouvrir(racineForcee: racine.path);
    expect(ok, isTrue, reason: '★ base SQLite AUTHENTIQUE obligatoire');
    depot = PontElo.instance.depotPourSauvegarde!;
  });

  tearDown(() async {
    await PontElo.instance.fermer();
    if (racine.existsSync()) racine.deleteSync(recursive: true);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  ID-24 — LE CŒUR : un contenu qui ne désigne AUCUNE course réelle
  //          obtient-il le résultat officiel d'une VRAIE course ?
  // ═════════════════════════════════════════════════════════════════════════

  test('ID-24 — un contenu désignant une réunion INEXISTANTE (7.5) ne doit pas '
      'obtenir le résultat officiel de la vraie R7C14', () async {
    //   Aucune ligne « réunion 7 » n'est insérée : la SEULE ligne de la base
    //   décrit une réunion 7.5, qui n'existe dans aucun référentiel PMU.
    await insererContenu(
      depot,
      id: 'falsifie',
      contenu: '{"dateCourse":"$kDateIso","reunion":7.5,"course":14}',
    );

    //   Le résultat officiel de la VRAIE course R7C14 est publié, comme le
    //   ferait `ChaineFinanciereOfficielle` à l'issue de la course.
    await publierResultatVraieCourse(depot);

    final StatistiquesComparatives st = StatistiquesComparatives(depot: depot);
    final Map<String, ResolutionIdentitePmu> index =
        await st.construireIndexIdentites();

    //   L'index doit contenir la vraie course (source ② = entrée officielle).
    final ResolutionIdentitePmu? res = index[kCleVraie];
    expect(res, isNotNull,
        reason: 'la vraie course est présente via son résultat officiel');

    final ({IdentiteCoursePmu? identite, MotifRapprochementIdentite motif})
        resolution = res!.resolution;
    expect(resolution.identite, isNotNull,
        reason: 'la vraie R7C14 doit être résolue (motif : '
            '${resolution.motif.name})');

    //   ★ LA MESURE QUI COMPTE : le contenu falsifié a-t-il été LU comme une
    //     identité de la vraie course ? On compte les identités distinctes
    //     rattachées à la clé de la vraie course.
    //
    //     `res.identites` est un `Set<IdentiteCoursePmu>`. Un contenu 7.5
    //     tronqué en 7 produit une identité ÉGALE à la vraie : il n'ajoute
    //     donc AUCUN élément distinct et reste INVISIBLE. C'est précisément
    //     le défaut — il n'y a pas d'ambiguïté signalée, il y a FUSION
    //     SILENCIEUSE.
    final IdentiteCoursePmu identiteResolue = resolution.identite!;

    //   Ce que le système obtient réellement pour cette identité :
    final List<List<int>>? arrivee =
        st.arriveeOfficiellePourIdentite(identiteResolue);

    //   ───────────────────────────────────────────────────────────────────
    //   MESURE 1 (directe) : la fonction elle-même fabrique-t-elle l'identité ?
    //   ───────────────────────────────────────────────────────────────────
    final IdentiteCoursePmu? depuisFalsifie = identiteDepuisContenu(
      '{"dateCourse":"$kDateIso","reunion":7.5,"course":14}',
    );

    if (depuisFalsifie == null) {
      //   ✔ COMPORTEMENT CORRECT : le contenu falsifié n'est pas converti, donc
      //     la ligne est ignorée par `construireIndexIdentites` (`continue`),
      //     donc elle ne peut atteindre aucun résultat officiel.
      return;
    }

    //   ✘ LE DÉFAUT EST ÉTABLI PAR LA MESURE. On établit maintenant sa
    //     CONSÉQUENCE jusqu'au bout de la chaîne.
    expect(depuisFalsifie.courseKey, isNot(equals(identiteResolue.courseKey)),
        reason: '★ DÉFAUT : le contenu d\'une réunion INEXISTANTE (7.5) est '
            'converti en l\'identité de la VRAIE course '
            '${identiteResolue.courseKey}');

    expect(
      arrivee,
      isNull,
      reason: '★ CONSÉQUENCE DE PRODUCTION : une ligne `pronostics` qui ne '
          'désigne AUCUNE course réelle obtient l\'arrivée officielle de la '
          'vraie ${identiteResolue.courseKey} ($arrivee). Elle est donc '
          'exploitable par les statistiques et les simulations financières '
          'comme si elle décrivait cette course',
    );
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  ID-25 — Symétrie : la course fractionnaire 14.5
  // ═════════════════════════════════════════════════════════════════════════

  test('ID-25 — un contenu portant course 14.5 ne doit pas obtenir le résultat '
      'officiel de la vraie R7C14', () async {
    await insererContenu(
      depot,
      id: 'falsifie_c',
      contenu: '{"dateCourse":"$kDateIso","reunion":7,"course":14.5}',
    );
    await publierResultatVraieCourse(depot);

    final StatistiquesComparatives st = StatistiquesComparatives(depot: depot);
    final Map<String, ResolutionIdentitePmu> index =
        await st.construireIndexIdentites();

    final IdentiteCoursePmu? depuisFalsifie = identiteDepuisContenu(
      '{"dateCourse":"$kDateIso","reunion":7,"course":14.5}',
    );
    if (depuisFalsifie == null) return; // correct

    final ResolutionIdentitePmu? res = index[kCleVraie];
    expect(res, isNotNull);
    final IdentiteCoursePmu identite = res!.resolution.identite!;

    expect(depuisFalsifie.courseKey, isNot(equals(identite.courseKey)),
        reason: '★ DÉFAUT symétrique : course 14.5 tronquée en 14 ⇒ identité '
            'de la vraie ${identite.courseKey}');
    expect(st.arriveeOfficiellePourIdentite(identite), isNull,
        reason: '★ CONSÉQUENCE : le contenu 14.5 obtient l\'arrivée officielle '
            'de la vraie course');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  ID-26 — TÉMOIN NÉGATIF : une course RÉELLE et DISTINCTE ne reçoit rien
  // ═════════════════════════════════════════════════════════════════════════

  test('ID-26 — témoin négatif : une autre course réelle (R8C1) ne reçoit PAS '
      'le résultat de R7C14', () async {
    //   Ce témoin borne la démonstration : l'index ne distribue pas le résultat
    //   à n'importe qui. Si ce test passait « par accident », les deux
    //   précédents ne prouveraient rien.
    await publierResultatVraieCourse(depot);

    final StatistiquesComparatives st = StatistiquesComparatives(depot: depot);
    await st.construireIndexIdentites();

    final IdentiteCoursePmu? autre = IdentiteCoursePmu.construire(
      date: DateTime(2026, 12, 10),
      numReunion: 8,
      numCourse: 1,
    );
    expect(autre, isNotNull);
    expect(st.arriveeOfficiellePourIdentite(autre!), isNull,
        reason: '★ témoin : R8C1 du même jour ne doit rien recevoir de R7C14');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  ID-27 — MESURE D'INDEX : la course FANTÔME entre-t-elle dans l'index
  //          comme si elle était une course réelle ?
  // ═════════════════════════════════════════════════════════════════════════
  //
  //  `construireIndexIdentites` est le SEUL producteur de l'index exploité par
  //  le panneau de statistiques comparatives. Chaque entrée de cet index est
  //  une « course candidate » soumise aux mesures M1/M2/M3 et aux simulations
  //  financières. La question posée ici n'est donc pas cosmétique : elle
  //  détermine si une ligne qui ne désigne aucune course réelle devient une
  //  course candidate à part entière.

  test('ID-27 — une ligne `pronostics` à réunion 7.5 ne doit produire AUCUNE '
      'course candidate dans l\'index', () async {
    //   Mesure BINAIRE, sans équivoque : la seule ligne de la base décrit une
    //   réunion 7.5 (inexistante). AUCUN résultat officiel n'est publié.
    //
    //   · Comportement CORRECT ⇒ `identiteDepuisContenu` refuse ⇒ la ligne est
    //     ignorée par `construireIndexIdentites` ⇒ index VIDE.
    //   · Défaut R16 ⇒ la ligne est convertie en identité de la VRAIE R7C14 ⇒
    //     l'index contient une « course candidate » qui ne correspond à aucune
    //     course réelle, et qui sera soumise aux mesures et simulations.
    await insererContenu(
      depot,
      id: 'fantome',
      contenu: '{"dateCourse":"$kDateIso","reunion":7.5,"course":14}',
    );

    final StatistiquesComparatives st = StatistiquesComparatives(depot: depot);
    final Map<String, ResolutionIdentitePmu> index =
        await st.construireIndexIdentites();

    expect(
      index,
      isEmpty,
      reason: '★ DÉFAUT : la ligne à réunion 7.5 est devenue la course '
          'candidate ${index.keys.toList()} — c\'est-à-dire la VRAIE R7C14, '
          'alors qu\'aucune ligne ne décrit cette réunion. Une course qui '
          'n\'existe dans aucun référentiel entre dans les statistiques',
    );
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  ID-37 — MESURE D'INDEX : la saturation crée-t-elle une course candidate ?
  // ═════════════════════════════════════════════════════════════════════════
  //
  //  Même exigence que ID-27, appliquée au défaut de CAPACITÉ (E10-01-b).
  //  Une réunion `1e20` n'est ni infinie ni fractionnaire : les contrôles de
  //  E10-01 ne l'arrêtaient pas. `[MESURÉ]` : elle saturait à
  //  9223372036854775807 et produisait la clé canonique `ci_7d2510698071a5ec`.

  test('ID-37 — une ligne `pronostics` à réunion 1e20 ne doit produire AUCUNE '
      'course candidate dans l\'index', () async {
    await insererContenu(
      depot,
      id: 'saturee',
      contenu: '{"dateCourse":"$kDateIso","reunion":1e20,"course":14}',
    );

    final StatistiquesComparatives st = StatistiquesComparatives(depot: depot);
    final Map<String, ResolutionIdentitePmu> index =
        await st.construireIndexIdentites();

    expect(
      index,
      isEmpty,
      reason: '★ DÉFAUT DE SATURATION : la ligne à réunion 1e20 est devenue la '
          'course candidate ${index.keys.toList()} — une réunion qui n\'existe '
          'dans aucun référentiel entre dans les statistiques',
    );
  });

  test('ID-38 — deux contenus saturés DISTINCTS ne produisent pas UNE SEULE '
      'course candidate', () async {
    //   Deux lignes distinctes (réunion 1e20 et 1e30). Si la saturation les
    //   fond en un même `int`, elles ne forment qu'UNE course candidate — et la
    //   protection `ambigu` ne peut plus rien voir.
    await insererContenu(
      depot,
      id: 'sat20',
      contenu: '{"dateCourse":"$kDateIso","reunion":1e20,"course":14}',
    );
    await insererContenu(
      depot,
      id: 'sat30',
      contenu: '{"dateCourse":"$kDateIso","reunion":1e30,"course":14}',
    );

    final StatistiquesComparatives st = StatistiquesComparatives(depot: depot);
    final Map<String, ResolutionIdentitePmu> index =
        await st.construireIndexIdentites();

    //   Comportement attendu : aucune des deux n'entre dans l'index. Si l'une
    //   y entre, les deux y entrent FONDUES — ce qui est le défaut.
    expect(
      index,
      isEmpty,
      reason: '★ les deux contenus saturés produisent la clé '
          '${index.keys.toList()} — fusion silencieuse de deux courses '
          'inexistantes en une seule',
    );
  });
}
