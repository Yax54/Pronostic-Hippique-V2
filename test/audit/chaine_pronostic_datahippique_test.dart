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
  7,
  10,
  12,
  9,
  1,
  15,
  4,
  5,
  3,
  8,
  6,
  11,
  13,
  14,
  16,
  2
];

/// Arrivée officielle RÉELLE du Quinté+ du 28/11/26 (mesurée sur la source).
const List<int> kArriveeOfficielle = <int>[7, 10, 5, 12, 4];

/// Formate une date en `AAAA-MM-JJ` (UTC), forme attendue par `cleCourse` et
/// par `dateCourse` du dépôt.
String _dateIso(DateTime d) {
  final u = d.toUtc();
  final a = u.year.toString().padLeft(4, '0');
  final m = u.month.toString().padLeft(2, '0');
  final j = u.day.toString().padLeft(2, '0');
  return '$a-$m-$j';
}

/// ══════════════════════════════════════════════════════════════════════════
///  ★ FIXTURES TEMPORELLES DÉRIVÉES DE L'HORLOGE — PLUS AUCUNE DATE FIGÉE
///
///  DÉFAUT MESURÉ (2026-12-06T11:28Z), ET IL N'EST PAS DANS LE CODE PRODUIT :
///
///    La fixture était `const String dateAvenir = '2026-12-05'` avec
///    `depart = DateTime.utc(2026, 12, 5, 13, 50)`. Ces valeurs étaient
///    FUTURES au moment de l'écriture du test. Le 2026-12-06 elles sont
///    devenues PASSÉES, donc :
///        `acquisLe = DateTime.now().toUtc()`  (2026-12-06T11:28Z)
///        `depart   = 2026-12-05T13:50Z`
///        `acquisLe.isAfter(depart)` ⇒ VRAI
///    et la règle (c) de `DepotPronosticsExternes.conserver` refuse — À JUSTE
///    TITRE — avec le motif `fuite_temporelle`.
///
///    ⇒ L'échec était un FAIT DE CALENDRIER, pas une régression de la chaîne
///      DATAHIPPIQUE ni une régression de ce chantier. Preuve d'antériorité :
///      la fixture a été introduite par `3f4c1e2` avec le commentaire « Course
///      dans le FUTUR pour que l'acquisition soit licite » — l'intention était
///      correcte, seule l'ancrage absolu était fragile.
///
///  ✅ CE QUI EST CORRIGÉ, ET CE QUI NE L'EST PAS :
///     · CORRIGÉ : les instants de la FIXTURE deviennent relatifs à l'instant
///       présent. Ils restent futurs (ou passés pour le cas négatif) quelle
///       que soit la date d'exécution.
///     · NON CORRIGÉ, NON TOUCHÉ : aucun seuil, aucun contrôle de non-fuite,
///       aucune règle métier, aucun motif de refus. Le contrat historique est
///       préservé mot pour mot — « acquis AVANT le départ ⇒ conservé et
///       utilisable / acquis APRÈS ⇒ refusé `fuite_temporelle` ».
///
///  ⚠️ NE PAS CONFONDRE AVEC UN VERROUILLAGE T−10 :
///     ce que ce fichier mesure est l'ACQUISITION confrontée à l'HEURE DE
///     DÉPART. Aucune fenêtre de dix minutes, aucun gel du pronostic IA + PMU,
///     aucune règle de coupure n'intervient ici, et aucune n'est introduite.
/// ══════════════════════════════════════════════════════════════════════════
DateTime get _maintenant => DateTime.now().toUtc();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('D1..D5 — chaîne complète du pronostic DATAHIPPIQUE', () async {
    sqfliteFfiInit();
    final Directory racine = await Directory.systemTemp.createTemp('dh_');
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    expect(await PontElo.instance.ouvrir(racineForcee: racine.path), isTrue);
    final DepotSqlite depot = PontElo.instance.depotPourSauvegarde!;

    // Course dans le FUTUR pour que l'acquisition soit licite — futur RELATIF
    // à l'instant d'exécution, donc jamais périmé.
    final DateTime departAvenir = _maintenant.add(const Duration(days: 30));
    final String dateAvenir = _dateIso(departAvenir);
    const String hippodrome = 'VINCENNES';
    const int numR = 1;
    const int numC = 4;

    final String cle = ident.cleCourse(
      dateCourse: dateAvenir,
      reunion: numR,
      course: numC,
      hippodrome: hippodrome,
    );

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
    final Map<String, Object?>? courseLue =
        await depot.chargerCourseParCle(cle);
    expect(courseLue, isNotNull,
        reason: 'la course doit être relisible par sa clé');
    expect(courseLue!['arrivee'], contains('7'),
        reason: "D4 : l'arrivée officielle doit être attachée à la course");
    // ignore: avoid_print
    print('[D4] course conservée : cle=$cle arrivee=${courseLue['arrivee']}');

    // ── D1/D2 : conservation AVEC PROVENANCE et PREUVE TEMPORELLE.
    //
    //  ⚠️ DEUX FOIS FAUX, ET LES DEUX DÉFAUTS SONT CORRIGÉS ICI.
    //
    //  DÉFAUT 1 — LE TEST FOURNISSAIT `publieLe = 2027-12-04`.
    //     MESURE (28/11/2026, R1C4) : l'endpoint PMU `/pronostics` ne publie
    //     AUCUN horodatage de publication. Ses seules clés racine sont
    //     `dateReunion`, `numeroReunion`, `numeroCourse`, `source`,
    //     `signature`, `selection`. `dateReunion` = `1795820400000` =
    //     28/11/2026 00:00 Europe/Paris, soit minuit du JOUR DE COURSE.
    //     ⇒ Toute date de publication non nulle dans ce test venait de MOI,
    //       pas de la source. C'est exactement ce que l'utilisateur a
    //       constaté : publication 04/12/2027 · acquisition 28/11/2026 ·
    //       utilisable = true. C'était une incohérence logiquement impossible,
    //       produite par une donnée FABRIQUÉE.
    //
    //  DÉFAUT 2 — `utilisableAvantCourse` valait `departConnu` seul, puis j'ai
    //     « corrigé » en exigeant la publication connue : ce qui aurait rendu
    //     le drapeau TOUJOURS faux en production, puisque la source ne publie
    //     jamais cette date. Second faux résultat, par excès de zèle.
    //
    //  ARCHITECTURE RETENUE : la preuve de non-fuite repose sur le SEUL fait
    //  non falsifiable — l'instant où NOTRE horloge a obtenu la donnée, face
    //  à l'heure de départ. `publieLe` reste `null` : la source ne le publie
    //  pas, on ne l'invente pas. Les contrôles sur une publication déclarée
    //  restent en défense, et sont éprouvés par D2-bis.
    final DateTime depart = departAvenir;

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
        // ★ `null` COMME EN PRODUCTION : la source ne le publie pas.
        publieLe: null,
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
    expect(c['acquisLe'], isNotNull,
        reason: 'D2 : l instant d ACQUISITION est factuel et conservé');
    // ★ CE QUI EST PROUVÉ, ET CE QUI NE L'EST PAS :
    //   la date de publication n'est PAS conservée, parce qu'elle n'existe
    //   pas à la source. On ne l'invente pas pour « faire vert ».
    expect(c['publieLe'], isNull,
        reason: 'D2 : la source ne publie aucune date → aucune date inventée');
    // ★ CE QUI PORTE LA GARANTIE : la preuve nommée, adossée à notre horloge.
    expect(c['preuveTemporelle'], 'acquisition_avant_depart');
    expect(c['utilisableAvantCourse'], isTrue);
    expect(c['classement'], kClassementDatahippique);
    // ignore: avoid_print
    print('[D1/D2] auteur=${c['auteur']} plateforme=${c['plateforme']} '
        'publieLe=${c['publieLe']} acquisLe=${c['acquisLe']} '
        'preuve=${c['preuveTemporelle']} utilisable=${c['utilisableAvantCourse']}');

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

    // ── D2-bis : INCOHÉRENCE publication ↔ acquisition.
    //
    //  ★ CAS QUE LA VERSION PRÉCÉDENTE ACCEPTAIT À TORT.
    //    Publication déclarée DANS LE FUTUR (après l'instant d'acquisition) :
    //    on ne peut pas avoir acquis ce qui n'était pas encore publié.
    //    C'est exactement le jeu d'horodatages que le rapport précédent
    //    présentait comme une preuve (publication 2027, acquisition 2026).
    // ⚠️ FUTUR RELATIF : `depart` est dérivé de l'horloge, donc toujours
    //    postérieur à l'acquisition. Aucun seuil n'est modifié : c'est la même
    //    règle (c) qui s'applique, sur une fixture non périssable.
    final DateTime departIncoherent = _maintenant.add(const Duration(days: 1));
    final String dateIncoherente = _dateIso(departIncoherent);
    final ResultatConservation rIncoherente =
        await DepotPronosticsExternes.instance.conserver(
      PronosticExterneBrut(
        source: SourcePronosticExterne.datahippique,
        auteurRevendique: 'DATAHIPPIQUE',
        dateCourse: dateIncoherente,
        reunion: 5,
        course: 2,
        hippodrome: 'ENGHIEN',
        classement: kClassementDatahippique,
        // Publication UN AN dans le futur : impossible à acquérir aujourd'hui.
        publieLe: _maintenant.add(const Duration(days: 366)),
        heureDepart: _maintenant.add(const Duration(days: 367)),
      ),
    );
    expect(rIncoherente.conserve, isFalse,
        reason: 'D2-bis : acquérir AVANT la publication est impossible');
    expect(rIncoherente.motif, 'incoherence_horodatage');
    expect(rIncoherente.detail, isNotEmpty,
        reason: 'le diagnostic doit être mesuré, pas supposé');
    // ignore: avoid_print
    print('[D2-bis] $dateIncoherente → ${rIncoherente.motif} '
        '(${rIncoherente.detail})');

    // ── D2-ter : publication INCONNUE ⇒ conservée et UTILISABLE.
    //
    //  ★ RECTIFICATION D'UNE ERREUR DE MA PART.
    //    La version précédente exigeait `utilisableAvantCourse == false` quand
    //    `publieLe` est `null`. Or MESURE : la source ne publie JAMAIS de date
    //    de publication. Exiger une publication connue pour déclarer la donnée
    //    utilisable rendait donc le drapeau TOUJOURS faux en production — un
    //    second faux résultat, par excès de zèle.
    //
    //  Ce que ce cas prouve maintenant : la preuve ne dépend PAS d'une
    //  déclaration de la source. Elle dépend de notre horloge face au départ.
    //  Ici l'acquisition (28/11/2026) précède le départ (07/12/2026) : la
    //  connaissance est utilisable, et aucune date de publication n'est
    //  inventée pour autant.
    final DateTime departSansPub = _maintenant.add(const Duration(days: 3));
    final String dateSansPublication = _dateIso(departSansPub);
    final ResultatConservation rSansPub =
        await DepotPronosticsExternes.instance.conserver(
      PronosticExterneBrut(
        source: SourcePronosticExterne.datahippique,
        auteurRevendique: 'DATAHIPPIQUE',
        dateCourse: dateSansPublication,
        reunion: 6,
        course: 1,
        hippodrome: 'CAGNES-SUR-MER',
        classement: <int>[3, 1, 7],
        publieLe: null,
        heureDepart: departSansPub,
      ),
    );
    expect(rSansPub.conserve, isTrue,
        reason: 'D2-ter : la donnée est conservée');
    final List<Map<String, Object?>> reluSansPub =
        await DepotPronosticsExternes.instance.pourCourse(
      dateCourse: dateSansPublication,
      reunion: 6,
      course: 1,
    );
    expect(reluSansPub.length, 1);
    expect(reluSansPub.first['publieLe'], isNull,
        reason: 'D2-ter : aucune date de publication inventée');
    expect(reluSansPub.first['preuveTemporelle'], 'acquisition_avant_depart',
        reason: 'D2-ter : la preuve vient de NOTRE horloge, pas de la source');
    expect(reluSansPub.first['utilisableAvantCourse'], isTrue);
    // ignore: avoid_print
    print('[D2-ter] $dateSansPublication → conservée, '
        'publieLe=null, '
        'preuve=${reluSansPub.first['preuveTemporelle']} '
        'utilisable=${reluSansPub.first['utilisableAvantCourse']}');

    // ── D2-quater : départ INCONNU ⇒ conservée mais NON utilisable.
    //
    //  Sans heure de départ, aucune conclusion sur la disponibilité avant
    //  course n'est possible. C'est le seul cas qui doit rendre le drapeau
    //  faux, et il doit le rendre.
    final String dateDepartInconnu =
        _dateIso(_maintenant.add(const Duration(days: 4)));
    final ResultatConservation rDepartInconnu =
        await DepotPronosticsExternes.instance.conserver(
      PronosticExterneBrut(
        source: SourcePronosticExterne.datahippique,
        auteurRevendique: 'DATAHIPPIQUE',
        dateCourse: dateDepartInconnu,
        reunion: 7,
        course: 1,
        hippodrome: 'MONS',
        classement: <int>[5, 2, 9],
        publieLe: null,
        heureDepart: null,
      ),
    );
    expect(rDepartInconnu.conserve, isTrue,
        reason: 'D2-quater : l absence de départ ne détruit pas la donnée');
    final List<Map<String, Object?>> reluDepartInconnu =
        await DepotPronosticsExternes.instance.pourCourse(
      dateCourse: dateDepartInconnu,
      reunion: 7,
      course: 1,
    );
    expect(reluDepartInconnu.length, 1);
    expect(reluDepartInconnu.first['preuveTemporelle'], 'depart_inconnu');
    expect(reluDepartInconnu.first['utilisableAvantCourse'], isFalse,
        reason: 'D2-quater : sans départ, aucune preuve possible');
    // ignore: avoid_print
    print('[D2-quater] $dateDepartInconnu → conservée, '
        'preuve=${reluDepartInconnu.first['preuveTemporelle']} '
        'utilisable=${reluDepartInconnu.first['utilisableAvantCourse']}');

    // ⚠️ CAS NÉGATIF (D3) : le départ doit être PASSÉ par rapport à
    //    l'acquisition. Il est donc dérivé lui aussi de l'horloge — un départ
    //    figé finirait, un jour, par être encore futur et le cas négatif
    //    cesserait d'être négatif. La règle mesurée reste identique :
    //    `acquisLe.isAfter(depart)` ⇒ refus `fuite_temporelle`.
    final DateTime departPasse = _maintenant.subtract(const Duration(days: 2));
    final String datePassee = _dateIso(departPasse);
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
        publieLe: departPasse.subtract(const Duration(hours: 4)),
        heureDepart: departPasse,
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
        // ⚠️ La publication doit PRÉCÉDER l'acquisition (règle (a)). Une
        //    publication placée après `now` déclencherait `incoherence_horodatage`
        //    et ferait refuser ce cas, qui doit être CONSERVÉ.
        publieLe: _maintenant.subtract(const Duration(days: 1)),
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
    expect(
        auteurs, containsAll(<String>['DATAHIPPIQUE', 'AUTEUR INDEPENDANT']));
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
