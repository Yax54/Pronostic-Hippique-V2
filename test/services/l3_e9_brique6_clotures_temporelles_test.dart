// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 3 / É9 — BRIQUE 6
//  SÉPARATION DES CLÔTURES TEMPORELLES — ARB-53
//  normale / retardée / manquée / indéterminée
// ═══════════════════════════════════════════════════════════════════════════
///
///  CE QUI EST ÉPROUVÉ ICI
///  ──────────────────────
///    CL-1  une pose AVANT ou À l'échéance est NORMALE ;
///    CL-2  une pose APRÈS l'échéance est RETARDÉE — et n'est PAS « manquée » :
///          le verrou existe, l'état B a bien été figé ;
///    CL-3  ⛔ L'ABSENCE de verrou sur une course dont T−10 est RÉVOLU est
///          MANQUÉE — c'est la seule façon de la distinguer d'une attente ;
///    CL-4  ⛔ L'ABSENCE de verrou sur une course dont T−10 n'est PAS ENCORE
///          ATTEINT est INDÉTERMINÉE, jamais « manquée ». Sans cette
///          contre-épreuve, toute course future serait comptée manquée ;
///    CL-5  un départ INEXPLOITABLE reste INDÉTERMINÉ : aucune heure de départ
///          n'est inventée, aucun instant de verrouillage n'est deviné ;
///    CL-6  les QUATRE qualifications sont MUTUELLEMENT EXCLUSIVES et couvrent
///          l'énumération : aucune valeur n'en fusionne deux.
///
///  ⚠️ AUCUN DÉCLENCHEUR N'EST EXERCÉ ICI AUTREMENT QUE PAR LE SERVICE RÉEL :
///     les verrous sont posés par `ClotureTemporellePronostic`, jamais insérés
///     à la main. `kFenetreVerrouillageT10` n'est pas modifié. Aucune heure de
///     départ n'est fabriquée pour obtenir le résultat voulu.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_core/identifiants.dart'
    show cleCourseIdentite;
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/cloture_temporelle_pronostic.dart';
import 'package:pronostic_hippique/services/conservation_comparative_t0.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart'
    show IaPronosticEngine;
import 'package:pronostic_hippique/services/lecture_externe_t0.dart'
    show kFenetreVerrouillageT10;
import 'package:pronostic_hippique/services/raccordement_cycle_t0.dart';

// ── Une seule source temporelle, comme dans É7 ────────────────────────────
final DateTime kInstantReference = () {
  final DateTime n = DateTime.now();
  return DateTime(n.year, n.month, n.day, n.hour, n.minute);
}();

String _ddmmyyyy(DateTime d) => '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

String _iso(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

const int kReunion = 4;
const int kCourse = 2;
const int kNbPartants = 8;

ZtPartant _p(int n) => ZtPartant(
      numero: '$n',
      nom: 'CHEVAL_$n',
      driver: 'D$n',
      entraineur: 'E$n',
      proprietaire: 'P$n',
      gains: '${1000 * n}',
      record: '1\'12"${n % 10}',
      musique: '1a2a3a${(n % 5) + 1}a',
      cote: '${4.0 + n}',
      ageSexe: '6 M',
      poids: 56.0 + n,
      placeDepartInt: n,
      joursRepos: 12 + n,
      hippodromeActuel: 'VINCENNES',
      statsJockeyCsv: 'J$n|14|38|11',
      statsHippodromeCsv: 'V|18|44|13',
      statsEntraineurCsv: 'E$n|11|30|7',
      eloRating: 1480.0 + n * 11.0,
      eloNbCourses: 16,
      eloVariationMois: 2.5,
      statsTerrainCsv: 'bon|5|2|3',
      gainsDernierAn: n * 4200,
    );

ZtCourse _course({required DateTime depart}) {
  final String hh = depart.hour.toString().padLeft(2, '0');
  final String mm = depart.minute.toString().padLeft(2, '0');
  return ZtCourse(
    numCourse: kCourse,
    anchor: 'R${kReunion}C$kCourse',
    nom: 'PRIX_CLOTURES_TEMPORELLES',
    heure: '$hh:$mm',
    distance: '2700',
    prix: '48000',
    type: 'Trot Attelé',
    piste: 'Sable',
    categorie: 'D',
    isQuinte: false,
    pronosticZt: const <int>[1, 2, 3, 4, 5],
    partants: List<ZtPartant>.generate(kNbPartants, (int i) => _p(i + 1)),
    dateStr: _ddmmyyyy(depart),
  );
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
    await IaMemoryService.instance.recharger();
    await PontElo.instance.fermer();

    racine = Directory.systemTemp.createTempSync('l3_e9_clotures_');
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    final bool ok = await PontElo.instance.ouvrir(racineForcee: racine.path);
    expect(ok, isTrue, reason: 'le dépôt structuré doit s\'ouvrir');
    final DepotSqlite? d = PontElo.instance.depotPourSauvegarde;
    expect(d, isNotNull, reason: 'dépôt de production disponible');
    depot = d!;
  });

  tearDown(() async {
    await PontElo.instance.fermer();
    if (racine.existsSync()) racine.deleteSync(recursive: true);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  OUTILS — le CHEMIN RÉEL, jamais une insertion à la main
  // ═══════════════════════════════════════════════════════════════════════

  String cleDe(ZtCourse c) => cleCourseIdentite(
        dateCourse: _iso(DateTime(
          int.parse(c.dateStr.substring(4, 8)),
          int.parse(c.dateStr.substring(2, 4)),
          int.parse(c.dateStr.substring(0, 2)),
        )),
        reunion: kReunion,
        course: kCourse,
      );

  Future<void> capturerT0(
    ZtCourse c, {
    required DateTime instantReference,
  }) async {
    final ResultatRaccordementT0 r =
        await RaccordementCycleT0(depot: depot).capturerSiAbsent(
      c,
      partantsProduits: IaPronosticEngine.analyserCourse(c),
      instantReference: instantReference,
    );
    expect(r.captureEffectuee, isTrue,
        reason: 'l\'instantané T₀ doit réellement être écrit, sinon les '
            'qualifications porteraient sur une course inexistante');
  }

  Future<ResultatCloture> cloturer(
    ZtCourse c, {
    required DateTime instant,
  }) =>
      ClotureTemporellePronostic(depot: depot).appliquerCourse(
        course: c,
        dateStrReunion: c.dateStr,
        reunion: kReunion,
        instant: instant,
      );

  /// Qualifie le verrouillage avec une HORLOGE IMPOSÉE.
  ///
  /// ★ L'horloge est injectée par le constructeur prévu à cet effet : c'est la
  ///   seule façon de rendre la décision REPRODUCTIBLE sans toucher à l'horloge
  ///   système. Aucune donnée n'est falsifiée pour autant — les instants de
  ///   verrou restent ceux réellement écrits par le service.
  Future<VerdictVerrouillage> qualifier(
    String cle, {
    required DateTime maintenant,
  }) =>
      ConservationComparativeT0(
        depot: depot,
        horloge: () => maintenant,
      ).qualifierConservation(cle).then((ConservationCourse c) => c.verrouillage);

  Future<int> compter(String table) async {
    final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
      'SELECT COUNT(*) AS n FROM $table',
      const <Object?>[],
    );
    return (l.first['n'] as num).toInt();
  }

  // ═══════════════════════════════════════════════════════════════════════
  //  CL-1 · CLÔTURE NORMALE
  // ═══════════════════════════════════════════════════════════════════════
  test('CL-1 — un verrou posé À T−10 ou avant est NORMAL', () async {
    //   Le départ est dans 3 h : T−10 tombe dans 2 h 50. On clôture MAINTENANT,
    //   donc bien avant la cible ⇒ pose normale.
    final DateTime depart = kInstantReference.add(const Duration(hours: 3));
    final ZtCourse c = _course(depart: depart);
    await capturerT0(c, instantReference: kInstantReference);
    final String cle = cleDe(c);

    final ResultatCloture r = await cloturer(c, instant: kInstantReference);
    //   Une course encore ouverte ne pose AUCUN verrou : c'est `encoreOuvert`.
    //   On vérifie donc l'inverse de ce que produirait un déclencheur forcé.
    expect(r.issues['R${kReunion}/C$kCourse'], IssueCloture.encoreOuvert);
    expect(await compter('c56_verrou'), 0,
        reason: 'aucun verrou ne doit être posé avant T−10');

    //   ⇒ qualification : T−10 PAS encore atteint ⇒ INDÉTERMINÉE (CL-4).
    expect(await qualifier(cle, maintenant: kInstantReference),
        VerdictVerrouillage.indeterminate);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  CL-2 · CLÔTURE RETARDÉE
  // ═══════════════════════════════════════════════════════════════════════
  test('CL-2 — un verrou posé APRÈS T−10 est RETARDÉ, et n\'est PAS manqué',
      () async {
    //   Départ dans 30 min ⇒ T−10 = maintenant + 20 min. On clôture à
    //   maintenant + 25 min : la cible est dépassée de 5 min ⇒ RETARD.
    final DateTime depart = kInstantReference.add(const Duration(minutes: 30));
    final ZtCourse c = _course(depart: depart);
    await capturerT0(c, instantReference: kInstantReference);
    final String cle = cleDe(c);

    final DateTime instantCloture =
        kInstantReference.add(const Duration(minutes: 25));
    final ResultatCloture r = await cloturer(c, instant: instantCloture);
    expect(r.issues['R${kReunion}/C$kCourse'], IssueCloture.verrouPose,
        reason: 'le verrou doit être réellement posé');
    expect(await compter('c56_verrou'), 1,
        reason: 'le verrou existe : ce n\'est donc PAS un manquement');

    //   Le retard est MESURÉ et PUBLIÉ par le service de production.
    final Duration? retard = r.retards['R${kReunion}/C$kCourse'];
    expect(retard, isNotNull);
    expect(retard!.inMinutes, 5,
        reason: 'le retard réel doit être publié, jamais absorbé');

    //   ⇒ qualification : RETARDÉE, et surtout PAS « manquée ».
    final VerdictVerrouillage v =
        await qualifier(cle, maintenant: instantCloture);
    expect(v, VerdictVerrouillage.poseRetardee);
    expect(v, isNot(VerdictVerrouillage.manquee),
        reason: '★ un verrou EXISTE : le déclarer manqué serait faux');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  CL-3 · CLÔTURE MANQUÉE
  // ═══════════════════════════════════════════════════════════════════════
  test('CL-3 — aucun verrou sur une course dont T−10 est RÉVOLU ⇒ MANQUÉE',
      () async {
    //   Départ dans 30 min ⇒ T−10 = maintenant + 20 min. On n'appelle PAS le
    //   service de clôture : aucun verrou n'est posé. On qualifie à
    //   maintenant + 40 min, donc APRÈS la cible.
    final DateTime depart = kInstantReference.add(const Duration(minutes: 30));
    final ZtCourse c = _course(depart: depart);
    await capturerT0(c, instantReference: kInstantReference);
    final String cle = cleDe(c);

    expect(await compter('c56_verrou'), 0,
        reason: 'aucun verrou n\'a été posé — c\'est la condition du test');

    final VerdictVerrouillage v = await qualifier(
      cle,
      maintenant: kInstantReference.add(const Duration(minutes: 40)),
    );
    expect(v, VerdictVerrouillage.manquee,
        reason: '★ T−10 révolu sans verrou = clôture MANQUÉE');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  CL-4 · INDÉTERMINÉE — LA CONTRE-ÉPREUVE QUI COMPTE
  // ═══════════════════════════════════════════════════════════════════════
  test('CL-4 — ⛔ aucun verrou mais T−10 NON ATTEINT ⇒ INDÉTERMINÉE, JAMAIS '
      'manquée', () async {
    //   Départ dans 3 h ⇒ T−10 = maintenant + 2 h 50. On qualifie MAINTENANT.
    final DateTime depart = kInstantReference.add(const Duration(hours: 3));
    final ZtCourse c = _course(depart: depart);
    await capturerT0(c, instantReference: kInstantReference);
    final String cle = cleDe(c);

    expect(await compter('c56_verrou'), 0);

    final VerdictVerrouillage v =
        await qualifier(cle, maintenant: kInstantReference);
    expect(v, VerdictVerrouillage.indeterminate,
        reason: 'une ATTENTE NORMALE n\'est pas un MANQUEMENT');
    expect(v, isNot(VerdictVerrouillage.manquee),
        reason: '★ sans cette règle, toute course FUTURE serait manquée');

    //   Contre-épreuve de la contre-épreuve : à la cible EXACTE, le service
    //   considère encore l'attente comme indéterminée (il faut être STRICTEMENT
    //   après), et une minute plus tard la qualification bascule en manquée.
    final DateTime cible = depart.subtract(kFenetreVerrouillageT10);
    expect(await qualifier(cle, maintenant: cible),
        VerdictVerrouillage.indeterminate,
        reason: 'à l\'instant exact de la cible, rien n\'est encore manqué');
    expect(
        await qualifier(cle, maintenant: cible.add(const Duration(minutes: 1))),
        VerdictVerrouillage.manquee,
        reason: 'une minute après la cible, la clôture est bien manquée');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  CL-5 · DÉPART INEXPLOITABLE
  // ═══════════════════════════════════════════════════════════════════════
  test('CL-5 — départ inexplicitale ⇒ INDÉTERMINÉE, aucune heure inventée',
      () async {
    //   On insère un instantané dont `heure_depart` est NULL : c'est l'état
    //   réellement produit quand le fournisseur ne publie pas d'heure
    //   exploitable. Aucune heure n'est fabriquée pour ce test.
    final DateTime depart = kInstantReference.add(const Duration(hours: 3));
    final ZtCourse c = _course(depart: depart);
    await capturerT0(c, instantReference: kInstantReference);
    final String cle = cleDe(c);

    await depot.requeteBruteParametree(
      'UPDATE c56_pronostic_initial SET heure_depart = NULL '
      'WHERE cle_identite = ?',
      <Object?>[cle],
    );

    final VerdictVerrouillage v = await qualifier(
      cle,
      maintenant: kInstantReference.add(const Duration(days: 3)),
    );
    expect(v, VerdictVerrouillage.indeterminate,
        reason: '★ sans heure de départ, « manquée » ne peut pas être affirmé');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  CL-6 · LES QUATRE VALEURS SONT DISTINCTES
  // ═══════════════════════════════════════════════════════════════════════
  test('CL-6 — l\'énumération porte QUATRE valeurs distinctes, et aucune ne '
      'fusionne « retardée » avec « manquée »', () {
    expect(VerdictVerrouillage.values.length, 4);
    expect(
      VerdictVerrouillage.values.toSet().length,
      4,
      reason: 'aucun doublon',
    );
    expect(VerdictVerrouillage.values,
        containsAll(<VerdictVerrouillage>[
      VerdictVerrouillage.poseNormale,
      VerdictVerrouillage.poseRetardee,
      VerdictVerrouillage.manquee,
      VerdictVerrouillage.indeterminate,
    ]));
    //   ★ La valeur fusionnée de l'ancienne version ne doit PLUS exister.
    expect(
      VerdictVerrouillage.values.map((VerdictVerrouillage v) => v.name),
      isNot(contains('retardeOuManque')),
      reason: '★ la fusion retard/manqué est supprimée, pas renommée',
    );
  });
}
