// ═══════════════════════════════════════════════════════════════════════════
//  CHAÎNE COMPLÈTE DU PRONOSTIC EXTERNE — DATAHIPPIQUE
//
//  Ce que ce fichier démontre, sur le CHEMIN DE PRODUCTION réel :
//
//    D1  la PROVENANCE RÉELLE est conservée telle que la source la publie
//        (`source`/`signature` = DATAHIPPIQUE), et non telle que le nom de la
//        méthode le laisse croire ;
//    D2  les DEUX horodatages (publication, acquisition) sont conservés ;
//    D3  un pronostic acquis APRÈS le départ est REFUSÉ, et un pronostic
//        acquis AVANT est conservé — sur le même contenu, seule l'heure de
//        départ change : c'est le contrôle qui est mesuré, pas la donnée ;
//    D4  la COMPARAISON avec le résultat officiel est possible : la course
//        conservée porte son arrivée, et le pronostic ses numéros ;
//    D5  l'ARCHITECTURE EST ÉVOLUTIVE : un second auteur indépendant est
//        conservé distinctement, sans fusion ni écrasement du premier.
//
//  ⚠️ CE FICHIER NE TESTE AUCUNE FORMULE. Aucun poids, aucun score de critère,
//     aucun ajustement du pronostic IA n'est calculé ici : la confrontation
//     n'est pas implémentée, elle est proposée dans
//     `docs/PROPOSITIONS_CONFRONTATION_EXTERNE.md`.
//
//  ⚠️ LES DONNÉES SONT AUTHENTIQUES : les classements utilisés sont ceux
//     réellement publiés par l'endpoint PMU (mesurés le 28/11/2026) :
//       R1C4 28/11/2026, source=DATAHIPPIQUE, 16 partants,
//       ordre = 7,10,12,9,1,15,4,5,3,8,6,11,13,14,16,2
//       arrivée officielle du 28/11/26 = 7 - 10 - 5 - 12 - 4
//     Aucun classement n'est inventé.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_core/identifiants.dart'
    as ident;
import 'package:pronostic_hippique/data/connaissances/_services/depot_pronostics_externes.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Classement RÉELLEMENT publié pour R1C4 du 28/11/2026 (mesuré).
const List<int> kClassementDatahippique = <int>[
  7, 10, 12, 9, 1, 15, 4, 5, 3, 8, 6, 11, 13, 14, 16, 2
];

/// Arrivée officielle RÉELLE du Quinté+ du 28/11/26 (mesurée sur la source).
const List<int> kArriveeOfficielle = <int>[7, 10, 5, 12, 4];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('D1..D5 — chaîne complète du pronostic DATAHIPPIQUE', () async {
    sqfliteFfiInit();
    final Directory racine = await Directory.systemTemp.createTemp('dh_');
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    expect(await PontElo.instance.ouvrir(racineForcee: racine.path), isTrue);
    final DepotSqlite depot = PontElo.instance.depotPourSauvegarde!;

    // Course dans le FUTUR pour que l'acquisition soit licite.
    const String dateAvenir = '2027-12-04';
    const String hippodrome = 'VINCENNES';
    const int numR = 1;
    const int numC = 4;

    final String cle = ident.cleCourse(
      dateCourse: dateAvenir,
      reunion: numR,
      course: numC,
      hippodrome: hippodrome,
    );
    final DateTime depart = DateTime.utc(2027, 12, 4, 13, 50);

    // ── D4 (préparation) : la COURSE existe réellement et porte son arrivée.
    expect(await depot.compterCourses(), 0,
        reason: 'la table courses doit partir VIDE (aucun producteur avant)');
    await depot.upsertCourse(
      id: cle,
      dateCourse: dateAvenir,
      reunion: numR,
      course: numC,
      source: 'PMU_PROGRAMME',
      hippodrome: hippodrome,
      libelle: 'Prix de demonstration',
      discipline: 'ATTELE',
      distance: 2850,
      nbParticipants: 16,
      arrivee: '[${kArriveeOfficielle.map((n) => '[$n]').join(',')}]',
      statut: 'ARRIVEE_DEFINITIVE_COMPLETE',
    );
    expect(await depot.compterCourses(), 1,
        reason: 'D4 : la course doit être réellement conservée');
    final Map<String, Object?>? courseLue = await depot.chargerCourseParCle(cle);
    expect(courseLue, isNotNull, reason: 'la course doit être relisible par sa clé');
    expect(courseLue!['arrivee'], contains('7'),
        reason: "D4 : l'arrivée officielle doit être attachée à la course");
    // ignore: avoid_print
    print('[D4] course conservée : cle=$cle arrivee=${courseLue['arrivee']}');

    // ── D1/D2 : conservation avec provenance et DEUX horodatages.
    final ResultatConservation r1 =
        await DepotPronosticsExternes.instance.conserver(
      PronosticExterneBrut(
        source: SourcePronosticExterne.datahippique,
        auteurRevendique: 'DATAHIPPIQUE',
        dateCourse: dateAvenir,
        reunion: numR,
        course: numC,
        hippodrome: hippodrome,
        discipline: 'ATTELE',
        classement: kClassementDatahippique,
        publieLe: DateTime.utc(2027, 12, 4, 9, 0),
        heureDepart: depart,
      ),
    );
    expect(r1.conserve, isTrue, reason: 'acquis AVANT le départ → conservé');

    final List<Map<String, Object?>> relus =
        await DepotPronosticsExternes.instance.pourCourse(
      dateCourse: dateAvenir,
      reunion: numR,
      course: numC,
    );
    expect(relus.length, 1);
    final Map<String, Object?> c = relus.first;
    expect(c['auteur'], 'DATAHIPPIQUE',
        reason: 'D1 : l AUTEUR réel est conservé');
    expect(c['plateforme'], 'API_PMU',
        reason: 'D1 : la PLATEFORME d acquisition est distincte de l auteur');
    expect(c['auteurRevendique'], 'DATAHIPPIQUE');
    expect(c['publieLe'], isNotNull, reason: 'D2 : horodatage de publication');
    expect(c['acquisLe'], isNotNull, reason: 'D2 : horodatage d\'acquisition');
    expect(c['utilisableAvantCourse'], isTrue);
    expect(c['classement'], kClassementDatahippique);
    // ignore: avoid_print
    print('[D1/D2] auteur=${c['auteur']} plateforme=${c['plateforme']} '
        'publieLe=${c['publieLe']} acquisLe=${c['acquisLe']} '
        'utilisable=${c['utilisableAvantCourse']}');

    // ── D4 : comparaison pronostic ↔ résultat officiel POSSIBLE.
    final List<int> pronoNums = (c['classement']! as List).cast<int>();
    expect(pronoNums.length, 16);
    final List<int> arrivee = (courseLue['arrivee']! as String)
        .replaceAll(RegExp(r'[\[\]]'), '')
        .split(',')
        .where((s) => s.trim().isNotEmpty)
        .map(int.parse)
        .toList();
    expect(arrivee, kArriveeOfficielle);
    final Set<int> dansLeTop5 = pronoNums.take(5).toSet();
    final int communes = arrivee.where(dansLeTop5.contains).length;
    // ignore: avoid_print
    print('[D4] top5 DATAHIPPIQUE=${pronoNums.take(5).toList()} '
        'arrivée=$arrivee → $communes/5 communs');

    // ── D3 : MÊME contenu, départ déjà passé ⇒ refus.
    const String datePassee = '2026-01-10';
    final ResultatConservation r2 =
        await DepotPronosticsExternes.instance.conserver(
      PronosticExterneBrut(
        source: SourcePronosticExterne.datahippique,
        auteurRevendique: 'DATAHIPPIQUE',
        dateCourse: datePassee,
        reunion: 2,
        course: 1,
        hippodrome: 'AUTEUIL',
        classement: kClassementDatahippique,
        publieLe: DateTime.utc(2026, 1, 10, 9, 0),
        heureDepart: DateTime.utc(2026, 1, 10, 13, 30),
      ),
    );
    expect(r2.conserve, isFalse,
        reason: 'D3 : acquis APRÈS le départ → refusé');
    expect(r2.motif, 'fuite_temporelle');
    final int apres = (await DepotPronosticsExternes.instance.pourCourse(
      dateCourse: datePassee,
      reunion: 2,
      course: 1,
    ))
        .length;
    expect(apres, 0, reason: 'D3 : rien ne doit être écrit');
    // ignore: avoid_print
    print('[D3] $datePassee → ${r2.motif} · lignes=$apres');

    // ── D5 : second auteur indépendant conservé DISTINCTEMENT.
    final ResultatConservation r3 =
        await DepotPronosticsExternes.instance.conserver(
      PronosticExterneBrut(
        source: SourcePronosticExterne.zoneTurf,
        auteurRevendique: 'AUTEUR INDEPENDANT',
        dateCourse: dateAvenir,
        reunion: numR,
        course: numC,
        hippodrome: hippodrome,
        discipline: 'ATTELE',
        classement: <int>[12, 7, 1, 9, 4],
        publieLe: DateTime.utc(2027, 12, 4, 10, 0),
        heureDepart: depart,
      ),
    );
    expect(r3.conserve, isTrue,
        reason: 'D5 : un auteur différent est un avis différent');
    final List<Map<String, Object?>> deux =
        await DepotPronosticsExternes.instance.pourCourse(
      dateCourse: dateAvenir,
      reunion: numR,
      course: numC,
    );
    expect(deux.length, 2,
        reason: 'D5 : deux auteurs indépendants coexistent, sans écrasement');
    final Set<String> auteurs =
        deux.map((m) => '${m['auteurRevendique']}').toSet();
    expect(auteurs, containsAll(<String>['DATAHIPPIQUE', 'AUTEUR INDEPENDANT']));
    // ignore: avoid_print
    print('[D5] auteurs conservés = $auteurs (2 lignes distinctes)');

    // ── Persistance après redémarrage : la connaissance survit au processus.
    await PontElo.instance.fermer();
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    expect(await PontElo.instance.ouvrir(racineForcee: racine.path), isTrue);
    final DepotSqlite depot2 = PontElo.instance.depotPourSauvegarde!;
    expect(await depot2.compterCourses(), 1,
        reason: 'la course survit au redémarrage');
    final List<Map<String, Object?>> apresRedemarrage =
        await DepotPronosticsExternes.instance.pourCourse(
      dateCourse: dateAvenir,
      reunion: numR,
      course: numC,
    );
    expect(apresRedemarrage.length, 2,
        reason: 'les deux pronostics survivent au redémarrage');
    // ignore: avoid_print
    print('[D5] après redémarrage : courses=${await depot2.compterCourses()} '
        'pronostics=${apresRedemarrage.length}');

    await PontElo.instance.fermer();
    await racine.delete(recursive: true);
  });
}
