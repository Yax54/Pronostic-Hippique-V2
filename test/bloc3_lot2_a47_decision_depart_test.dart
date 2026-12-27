// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 2 — §4 A47 : LE JOUR CIVIL DE MINUIT N'EST JAMAIS UNE HEURE
//  DE DÉPART CONFIRMÉE PAR UN CONSOMMATEUR DÉCISIONNEL
//
//  DEMANDE EXPLICITE DE LA CONSIGNE :
//    « le jour civil représenté à minuit ne doit jamais être exploité comme
//      une heure de départ confirmée par un consommateur décisionnel ou
//      temporel. »
//    « Le consommateur prioritaire est best_bet_screen.dart, notamment :
//      courseTerminee = signal.dateCourse.isBefore(DateTime.now()) »
//
//  DÉFAUT MESURÉ ICI, SUR LE CHEMIN RÉEL DE PRODUCTION :
//    `QuasiGrosParisService.detecterGrosPariPourCourse` remplit `dateCourse`
//    avec `course.dateCourseFiable`, qui vaut MINUIT DU JOUR lorsque l'heure
//    de départ n'est pas lisible (`heure == ''` ou `'?'`). L'écran Best Bet
//    décidait alors « course terminée » — donc désactivait le bouton
//    « Parier » — sur une heure qui n'a jamais été publiée.
//
//  CE QUI EST EXIGÉ : un état INDÉTERMINÉ (ni terminée, ni à parier) quand
//  l'instant de départ n'est pas établi, et la CONSERVATION des vrais départs
//  à minuit (heure lisible « 00:00 ») et après minuit.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/quasi_gros_paris_service.dart';

/// Jour civil du test, au format PMU `ddmmyyyy`.
String _ddmmyyyy(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

/// Partants qui franchissent les seuils du signal (score ≥ 65, écart ≥ 10).
List<ZtPartant> _partants() {
  const List<List<Object>> donnees = <List<Object>>[
    <Object>['1', 90.0],
    <Object>['2', 88.0],
    <Object>['3', 80.0],
    <Object>['4', 40.0],
  ];
  return donnees
      .map((List<Object> d) => ZtPartant(
            numero: d[0] as String,
            nom: 'CHEVAL ${d[0]}',
            driver: 'DRIVER',
            entraineur: 'ENTRAINEUR',
            proprietaire: 'PROPRIETAIRE',
            gains: '1000',
            record: '1a',
            musique: '1a',
            cote: '5.0',
            ageSexe: 'H5',
            scoreIA: d[1] as double,
          ))
      .toList();
}

/// Course réelle telle que la construit le programme, avec l'heure voulue.
///
/// ★ MANDAT CORRECTIF — [departEpochMs] est l'INSTANT OFFICIEL du départ,
///   celui que `zone_turf_service` transmet depuis `heureDepart` du JSON PMU
///   (`departEpochMs: ts > 0 ? ts : null`, zt_models.dart). Le fournir est
///   INDISPENSABLE pour un départ après minuit : sans lui, l'instant serait
///   RECONSTRUIT sur le jour du programme et donc faux de 24 heures (PC-02).
ZtCourse _course({
  required String dateStr,
  required String heure,
  int? departEpochMs,
}) =>
    ZtCourse(
      numCourse: 3,
      anchor: 'R1C3',
      nom: 'PRIX A47 DECISION',
      heure: heure,
      distance: '2700m',
      prix: '50000',
      type: 'Trot Attelé',
      piste: '',
      categorie: '',
      isQuinte: false,
      isQuarte: false,
      pronosticZt: const <int>[],
      partants: _partants(),
      dateStr: dateStr,
      departEpochMs: departEpochMs,
    );

ZtReunion _reunion(String dateStr, ZtCourse course) => ZtReunion(
      code: 'R1',
      lieu: 'VINCENNES',
      discipline: 'Trot',
      dateStr: dateStr,
      courses: <ZtCourse>[course],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('A47-D1 — CONTRE-ÉPREUVE : heure de départ ILLISIBLE ⇒ la course ne '
      'peut pas être déclarée terminée', () {
    final DateTime maintenant = DateTime.now();
    final String aujourdhui = _ddmmyyyy(maintenant);

    // `heure == '?'` : c'est ce que le modèle porte quand l'heure manque
    // (ZtCourse.fromJson : `j['heure'] as String? ?? '?'`).
    final ZtCourse course = _course(dateStr: aujourdhui, heure: '?');
    final ZtReunion reunion = _reunion(aujourdhui, course);

    final GrosPariSurveiller? signal =
        QuasiGrosParisService.instance.detecterGrosPariPourCourse(
      course: course,
      reunion: reunion,
      type: TypeGrosPari.tierce,
    );

    expect(signal, isNotNull, reason: 'les seuils du signal sont franchis');

    // ignore: avoid_print
    print('[MESURE A47-D1] dateCourse=${signal!.dateCourse} '
        'heure="${course.heure}" instantDepartEtabli=${course.instantDepartEtabli}');

    // L'instant de départ n'est PAS établi : l'heure publiée est illisible.
    expect(course.instantDepartEtabli, isNull,
        reason: '★ heure illisible ⇒ aucun instant de départ établi');

    // C'est EXACTEMENT l'expression de production (best_bet_screen, 2 sites).
    final bool courseTerminee = signal.estTermineeAu(maintenant);
    expect(courseTerminee, isFalse,
        reason: '★ le jour civil de minuit ne peut pas faire conclure '
            '« course terminée » : l\'heure de départ est inconnue');
  });

  test('A47-D2 — TÉMOIN : un VRAI départ à minuit reste terminé', () {
    final DateTime maintenant = DateTime.now();
    final String hier = _ddmmyyyy(maintenant.subtract(const Duration(days: 1)));

    final ZtCourse course = _course(dateStr: hier, heure: '00:00');
    final ZtReunion reunion = _reunion(hier, course);

    expect(course.instantDepartEtabli, isNotNull,
        reason: 'un « 00:00 » PUBLIÉ est une heure lisible, donc établie');

    final GrosPariSurveiller? signal =
        QuasiGrosParisService.instance.detecterGrosPariPourCourse(
      course: course,
      reunion: reunion,
      type: TypeGrosPari.tierce,
    );
    expect(signal, isNotNull);

    // ignore: avoid_print
    print('[MESURE A47-D2] heure="${course.heure}" '
        'instantDepartEtabli=${course.instantDepartEtabli}');

    expect(signal!.estTermineeAu(maintenant), isTrue,
        reason: '★ un départ réellement publié à minuit, déjà passé, reste '
            'un départ établi — il ne faut PAS le neutraliser');
  });

  // ────────────────────────────────────────────────────────────────────────
  //  ★ MANDAT CORRECTIF — A47-D3 RÉÉCRIT SUR LE CONTRAT PC-02.
  //
  //  DÉFAUT DU MONTAGE PRÉCÉDENT (mesuré) : le test ne fournissait PAS
  //  `departEpochMs`, et ses assertions exigeaient `depart.day == hier.day` —
  //  c'est-à-dire précisément la RECONSTRUCTION FAUTIVE (programme 27/12 +
  //  « 00:15 » ⇒ 27/12 00:15) que PC-02 / NA-02 avait corrigée dans les
  //  BLOCS 1 et 2. Le test validait donc le défaut : il était vert pour la
  //  mauvaise raison.
  //
  //  DONNÉES DU MANDAT, à l'identique : programme du 27/12/2026, départ
  //  officiel le 28/12/2026 à 00h15, `dateStr = '27122026'`, `heure = '00:15'`,
  //  `departEpochMs` = instant réel du 28/12 00h15.
  // ────────────────────────────────────────────────────────────────────────
  test('A47-D3 — TÉMOIN PC-02 : programme J, départ officiel J+1 à 00h15 ⇒ '
      'l\'instant officiel est conservé, l\'identité reste le jour du programme',
      () {
    // Instant OFFICIEL du départ : le 28/12/2026 à 00h15 (J+1).
    final DateTime departOfficiel = DateTime(2026, 12, 28, 0, 15);
    final int departEpochMs = departOfficiel.millisecondsSinceEpoch;

    final ZtCourse course = _course(
      dateStr: '27122026',
      heure: '00:15',
      departEpochMs: departEpochMs,
    );
    final ZtReunion reunion = _reunion('27122026', course);

    // ignore: avoid_print
    print('[MESURE A47-D3] heure="${course.heure}" '
        'departEpochMs=$departEpochMs '
        'instantDepartEtabli=${course.instantDepartEtabli} '
        'jourDuProgramme=${course.jourDuProgramme}');

    // ① L'INSTANT est celui de la SOURCE, à la microseconde près.
    final DateTime? depart = course.instantDepartEtabli;
    expect(depart, isNotNull, reason: 'un horodatage officiel est publié');
    expect(depart, departOfficiel,
        reason: '★ le départ officiel J+1 00h15 est CONSERVÉ tel quel');
    expect(depart!.day, 28,
        reason: '★ le 28 — et NON le 27 : la reconstruction du jour du '
            'programme rendrait 27/12 00h15, soit 24 h d\'erreur (PC-02)');
    expect(depart.month, 12);
    expect(depart.year, 2026);
    expect(depart.hour, 0);
    expect(depart.minute, 15);

    // ② Le JOUR DU PROGRAMME reste le 27 : l'IDENTITÉ ne glisse pas au J+1.
    expect(course.jourDuProgramme, DateTime(2026, 12, 27),
        reason: '★ identité officielle = jour du programme (27/12)');
    expect(course.jourProgrammeJjmmaaaa, '27122026',
        reason: '★ la clé d\'identité porte le jour du PROGRAMME');

    // ③ L'instant et le jour du programme sont BIEN deux informations
    //    distinctes (le lendemain n\'est pas le jour du programme).
    expect(course.jourProgrammeJjmmaaaa,
        isNot(_ddmmyyyy(depart)),
        reason: '★ une course de J partant à J+1 : jour du programme ≠ jour '
            'civil du départ');

    // ④ Décisions temporelles : elles suivent l'INSTANT RÉEL.
    expect(course.instantDepartEtabli!.isAfter(DateTime(2026, 12, 28, 0, 10)),
        isTrue);
    expect(course.instantDepartEtabli!.isBefore(DateTime(2026, 12, 28, 0, 20)),
        isTrue);

    // ⑤ Le signal de gros pari porte la même séparation.
    final GrosPariSurveiller? signal =
        QuasiGrosParisService.instance.detecterGrosPariPourCourse(
      course: course,
      reunion: reunion,
      type: TypeGrosPari.tierce,
    );
    expect(signal, isNotNull);
    expect(signal!.instantDepart, departOfficiel,
        reason: '★ le signal porte l\'instant officiel, pas une reconstruction');
    expect(signal.courseKey, 'R1C3_27122026',
        reason: '★ la clé du signal est le jour du PROGRAMME');

    // Avant le départ officiel : la course n'est pas terminée.
    expect(signal.estTermineeAu(DateTime(2026, 12, 28, 0, 10)), isFalse,
        reason: '★ 5 min avant le départ officiel ⇒ pas terminée');
    // Après le départ officiel : elle l'est.
    expect(signal.estTermineeAu(DateTime(2026, 12, 28, 0, 20)), isTrue,
        reason: '★ 5 min après le départ officiel ⇒ terminée');

    // ⑥ CONTRÔLE À J, 23h50 : le départ n'est pas encore atteint, alors que
    //    le jour du programme (le 27) est déjà commencé depuis 23h50.
    expect(signal.estTermineeAu(DateTime(2026, 12, 27, 23, 50)), isFalse,
        reason: '★ à 23h50 le 27/12, le départ officiel du 28/12 00h15 n\'a '
            'PAS encore eu lieu : la reconstruction du jour du programme '
            '(27/12 00h15) aurait conclu l\'inverse');
  });

  test('A47-D4 — CONTRE-ÉPREUVE : un jour impossible ne produit AUCUN signal '
      'daté faux', () {
    final ZtCourse course = _course(dateStr: '32022026', heure: '14:15');
    final ZtReunion reunion = _reunion('32022026', course);

    expect(course.jourDuProgramme, isNull,
        reason: '32/02/2026 n\'est pas une date calendaire valide');
    expect(course.instantDepartEtabli, isNull);

    final GrosPariSurveiller? signal =
        QuasiGrosParisService.instance.detecterGrosPariPourCourse(
      course: course,
      reunion: reunion,
      type: TypeGrosPari.tierce,
    );
    expect(signal, isNull,
        reason: '★ aucune date inventée : pas de signal plutôt qu\'un signal '
            'daté faux');
  });

  test('A47-D5 — CONTRE-ÉPREUVE : date valide + heure ABSENTE (champ vide) '
      '⇒ jour connu, instant NON établi', () {
    final DateTime maintenant = DateTime.now();
    final String aujourdhui = _ddmmyyyy(maintenant);

    // `heure == ''` : le champ n'a rien reçu.
    final ZtCourse course = _course(dateStr: aujourdhui, heure: '');

    expect(course.jourDuProgramme, isNotNull,
        reason: '★ le JOUR est connu : il ne doit pas être perdu');
    expect(course.jourDuProgramme!.year, maintenant.year);
    expect(course.instantDepartEtabli, isNull,
        reason: '★ mais l\'INSTANT de départ n\'est pas établi');

    final ZtReunion reunion = _reunion(aujourdhui, course);
    final GrosPariSurveiller? signal =
        QuasiGrosParisService.instance.detecterGrosPariPourCourse(
      course: course,
      reunion: reunion,
      type: TypeGrosPari.tierce,
    );
    expect(signal, isNotNull,
        reason: 'le jour est connu : le signal peut exister et être daté');
    expect(signal!.dateCourse, course.jourDuProgramme,
        reason: '★ la date de rattachement reste le jour civil certain');
    expect(signal.estTermineeAu(maintenant), isFalse,
        reason: '★ et cet état reste INDÉTERMINÉ : ni terminée, ni affirmée');
  });

  test('A47-D6 — TÉMOIN : un signal historique sans `instantDepart` reste '
      'indéterminé (aucune heure inventée rétroactivement)', () {
    // Signal sérialisé par la version antérieure : pas de champ instantDepart.
    final Map<String, dynamic> historique = <String, dynamic>{
      'id': 'R1C3_27022026_tierce',
      'courseKey': 'R1C3_27022026',
      'dateCourse': '2026-02-27T00:00:00.000',
      'nomCourse': 'PRIX HISTORIQUE',
      'hippodrome': 'VINCENNES',
      'heure': '?',
      'discipline': 'Trot',
      'type': 'tierce',
      'numeros': <String>['1', '2', '3'],
      'scoresParNumero': <String, dynamic>{'1': 90.0},
      'scoreMoyenSelection': 86.0,
      'ecartAvecSuivant': 40.0,
      'fiabilite': 70.0,
      'niveau': 'surveiller',
      'createdAt': '2026-02-27T09:00:00.000',
    };

    final GrosPariSurveiller s = GrosPariSurveiller.fromJson(historique);

    expect(s.dateCourse, DateTime(2026, 2, 27),
        reason: '★ la DONNÉE historique est conservée intacte');
    expect(s.instantDepart, isNull,
        reason: '★ aucun instant n\'est fabriqué à partir du minuit de '
            'rattachement');
    expect(s.estTermineeAu(DateTime(2026, 12, 27)), isFalse,
        reason: '★ un signal historique reste INDÉTERMINÉ : il n\'est pas '
            'déclaré terminé sur une heure qui n\'a jamais existé');

    // Aller-retour : la sérialisation ne perd rien et n'ajoute rien d'inventé.
    final Map<String, dynamic> re = s.toJson();
    expect(re.containsKey('instantDepart'), isFalse,
        reason: '★ aucune clé inventée pour un instant non établi');
    expect(re['dateCourse'], '2026-02-27T00:00:00.000');

    // Et un signal AVEC instant établi le conserve, lui.
    final GrosPariSurveiller avecInstant = GrosPariSurveiller.fromJson(
      <String, dynamic>{
        ...historique,
        'instantDepart': '2026-02-27T14:15:00.000',
      },
    );
    expect(avecInstant.instantDepart, DateTime(2026, 2, 27, 14, 15));
    expect(avecInstant.estTermineeAu(DateTime(2026, 12, 27)), isTrue);
    expect(avecInstant.toJson()['instantDepart'], '2026-02-27T14:15:00.000');
  });
}
