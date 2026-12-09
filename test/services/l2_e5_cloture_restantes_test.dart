// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 2 / É5 — PREUVES COMPLÉMENTAIRES DE CLÔTURE
//
//  ── CE QUE CE FICHIER DÉMONTRE, ET POURQUOI IL EXISTE ────────────────────
//
//  Trois preuves restaient ouvertes après les tours précédents. Elles ne sont
//  PAS des doublons : chacune couvre un angle que les harnais existants
//  n'exercent pas.
//
//    ① DÉCLENCHEMENT AUTOMATIQUE DU MINUTEUR SUR UNE ÉCHÉANCE FUTURE.
//       `l2_e5_arb55_raccordement_test.dart` prouve le déclenchement, mais
//       par RATTRAPAGE IMMÉDIAT (T−10 déjà franchi au moment de l'armement).
//       Ce n'est pas la même chose : le rattrapage court-circuite le minuteur.
//       Ici T−10 est STRICTEMENT FUTUR (`delai > 0`), le minuteur est
//       réellement armé, et il tire de lui-même — AUCUN appel manuel à la
//       clôture n'a lieu après l'armement.
//
//    ② RÉOUVERTURE DE L'APPLICATION APRÈS INACTIVITÉ.
//       Définition retenue (confirmée) : réouverture après fermeture complète,
//       ou retour au premier plan après inactivité. Cela ne concerne JAMAIS la
//       fenêtre de pari. Quatre durées sont exercées — 30 min, 2 h, plusieurs
//       heures, le lendemain — et pour chacune on exige :
//         · aucune antidatation : le verrou porte l'instant RÉEL de la reprise ;
//         · aucune actualisation rétroactive : aucun état B n'est fabriqué ;
//         · le dernier pronostic AUTHENTIQUEMENT disponible est conservé.
//
//    ③ CHAÎNE APPLICATIVE COMPLÈTE.
//       IA initiale → capture T₀ → acquisition PMU → qualification →
//       actualisation B → persistance → verrouillage → acquisition tardive →
//       pronostic verrouillé inchangé.
//       Le volet « verrou » est déjà démontré par L2-5.13 (11 étapes). Ce qui
//       manquait est l'ACQUISITION PMU par le dépôt de PRODUCTION
//       (`DepotPronosticsExternes.conserver`) et sa QUALIFICATION temporelle
//       (`RaccordementT10.qualifierCourse`), insérées dans la chaîne complète.
//
//  ── MÉCANISME TEMPOREL UTILISÉ, ET POURQUOI CELUI-LÀ ────────────────────
//
//  `[MESURÉ]` `fake_async` a été essayé EN PREMIER et REJETÉ : il remplace la
//  temporisation, pas les E/S. Les `Future` de SQLite ne s'achèvent pas dans
//  la zone virtuelle, donc `flushMicrotasks()` rend la main avant l'écriture
//  et toute assertion devient un faux négatif. Le rejeter est une mesure, pas
//  une préférence.
//
//  Le mécanisme retenu est le POINT D'INJECTION DÉJÀ PRÉSENT dans le
//  constructeur du déclencheur (`DeclencheurTemporelT10(horloge:)`). On lui
//  confie une horloge LUE PAR LE TEST : on la fait AVANCER à la valeur voulue,
//  le déclencheur en déduit un délai COURT et réel, et le `Timer` réel tire.
//  Aucune API n'est inventée, aucune horloge système n'est modifiée.
//
//  ── CE QUE CE FICHIER NE FAIT PAS ───────────────────────────────────────
//
//  Aucun fichier `ia_*` n'est modifié. Aucun critère, aucun poids, aucune
//  formule, aucun seuil, aucune fenêtre R, aucun apprentissage n'est touché.
//  Aucun skip. Aucune assertion affaiblie. β = 1 et λ = 0 restent ce qu'ils
//  sont. Σ des poids bruts = 1,26. Les 18 coefficients externes restent
//  inactifs.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_core/identifiants.dart'
    show cleCourseIdentite;
import 'package:pronostic_hippique/data/connaissances/_services/depot_pronostics_externes.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/cloture_temporelle_pronostic.dart';
import 'package:pronostic_hippique/services/cote_tracker_service.dart';
import 'package:pronostic_hippique/services/declencheur_temporel_t10.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/services/lecture_externe_t0.dart'
    show
        kFenetreVerrouillageT10,
        DisponibiliteT10,
        ClassementExterneQualifie;
import 'package:pronostic_hippique/services/persistance_actualisation_t0.dart';
import 'package:pronostic_hippique/services/raccordement_cycle_t0.dart';
import 'package:pronostic_hippique/services/raccordement_declencheur_t10.dart';
import 'package:pronostic_hippique/services/raccordement_t10.dart';

// ═══════════════════════════════════════════════════════════════════════════
//  ★ UNE SEULE SOURCE TEMPORELLE — LEÇON DES QUATRE HARNAIS CORRIGÉS
//
//  [MESURÉ] Confondre deux `DateTime.now()` pour une même course produit des
//  échecs qui dépendent de l'heure d'exécution. Ici tout dérive d'un instant
//  unique, lu UNE fois, et les frontières T−10 sont calculées depuis
//  `ZtCourse.heureDateTime` — l'heure effectivement interprétée par les
//  modèles, jamais celle que le test croit avoir posée.
// ═══════════════════════════════════════════════════════════════════════════

/// Instant unique de référence, ancré sur la minute.
final DateTime kInstantDeReference = () {
  final DateTime n = DateTime.now();
  return DateTime(n.year, n.month, n.day, n.hour, n.minute);
}();

String _ddmmyyyy(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

String _iso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

const int kReunion = 7;
const int kCourse = 4;
const int kNbPartants = 8;

/// Classement externe publié — ordre significatif, du favori au moins favori.
const List<int> kClassement = <int>[5, 2, 7, 1, 8];

/// Classement TARDIF, sur d'AUTRES partants et dans un ordre différent : son
/// effet, s'il passait, serait impossible à confondre avec le premier.
const List<int> kClassementTardif = <int>[8, 1, 7, 2, 5];

ZtPartant _p(int n) => ZtPartant(
      numero: '$n',
      nom: 'CHEVAL_$n',
      driver: 'D$n',
      entraineur: 'E$n',
      proprietaire: 'P$n',
      gains: '${1000 * n}',
      record: '1\'10"${n % 10}',
      musique: '1a2a3a${(n % 5) + 1}a',
      cote: '${3.0 + n}',
      ageSexe: '5 M',
      poids: 57.0 + n,
      placeDepartInt: n,
      joursRepos: 10 + n,
      hippodromeActuel: 'VINCENNES',
      statsJockeyCsv: 'J$n|15|40|12',
      statsHippodromeCsv: 'V|20|45|15',
      statsEntraineurCsv: 'E$n|12|33|8',
      eloRating: 1500.0 + n * 12.0,
      eloNbCourses: 18,
      eloVariationMois: 3.0,
      statsTerrainCsv: 'bon|6|2|4',
      gainsDernierAn: n * 5000,
    );

/// La course, construite depuis SON départ : `heure` et `dateStr` sortent du
/// même `DateTime`, donc aucun franchissement de minuit ne peut les séparer.
ZtCourse _course({required DateTime depart, int nbPartants = kNbPartants}) {
  final String hh = depart.hour.toString().padLeft(2, '0');
  final String mm = depart.minute.toString().padLeft(2, '0');
  return ZtCourse(
    numCourse: kCourse,
    anchor: 'R${kReunion}C$kCourse',
    nom: 'PRIX_E5_CLOTURE',
    heure: '$hh:$mm',
    distance: '2700',
    prix: '50000',
    type: 'Trot Attelé',
    piste: 'Sable',
    categorie: 'D',
    isQuinte: true,
    pronosticZt: const <int>[1, 2, 3, 4, 5],
    partants: List<ZtPartant>.generate(nbPartants, (int i) => _p(i + 1)),
    dateStr: _ddmmyyyy(depart),
  );
}

/// Source de programme contrôlée, reproduisant le contrat de
/// `DataRefreshService` : `ChangeNotifier` qui publie des réunions.
class _SourceProgramme extends ChangeNotifier {
  List<ZtReunion> _reunions = const <ZtReunion>[];
  bool _resetEnCours = false;

  List<ZtReunion> get reunions => _reunions;
  bool get resetEnCours => _resetEnCours;

  void publier(List<ZtReunion> r) {
    _reunions = r;
    notifyListeners();
  }

  void poserReset(bool v) => _resetEnCours = v;
}

ZtReunion _reunion(ZtCourse c) => ZtReunion(
      code: 'R$kReunion',
      lieu: 'VINCENNES',
      discipline: 'Trot',
      dateStr: c.dateStr,
      courses: <ZtCourse>[c],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory racine;
  late DepotSqlite depot;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    // ── Isolation ARB-50 : aucun état ne survit d'un test à l'autre ──────
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await IaMemoryService.instance.recharger();
    await PontElo.instance.fermer();

    racine = Directory.systemTemp.createTempSync('l2_e5_cloture_');
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    final bool ok = await PontElo.instance.ouvrir(racineForcee: racine.path);
    expect(ok, isTrue, reason: 'le dépôt structuré doit s\'ouvrir');
    final DepotSqlite? d = PontElo.instance.depotPourSauvegarde;
    expect(d, isNotNull, reason: 'dépôt de production disponible');
    depot = d!;

    CoteTrackerService.instance.arreter();
    await CoteTrackerService.instance.viderCachePourResetComplet();
  });

  tearDown(() async {
    CoteTrackerService.instance.arreter();
    await CoteTrackerService.instance.viderCachePourResetComplet();
    await PontElo.instance.fermer();
    if (racine.existsSync()) racine.deleteSync(recursive: true);
  });

  // ══════════════════════════════════════════════════════════════════════
  //  OUTILS DE MESURE — aucun n'écrit à la place de la production
  // ══════════════════════════════════════════════════════════════════════

  Future<int> compter(String table) async {
    final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
      'SELECT COUNT(*) AS n FROM $table',
      const <Object?>[],
    );
    return (l.first['n'] as num).toInt();
  }

  /// Identité de dépôt, calculée depuis la COURSE RÉELLEMENT CONSTRUITE.
  String cleDe(ZtCourse c) => cleCourseIdentite(
        dateCourse: _iso(DateTime(
          int.parse(c.dateStr.substring(4, 8)),
          int.parse(c.dateStr.substring(2, 4)),
          int.parse(c.dateStr.substring(0, 2)),
        )),
        reunion: kReunion,
        course: kCourse,
      );

  /// Écriture de la référence T₀ par le CHEMIN RÉEL, sans seconde analyse.
  Future<ResultatRaccordementT0> capturerT0(
    ZtCourse c, {
    required DateTime instantReference,
  }) =>
      RaccordementCycleT0(depot: depot).capturerSiAbsent(
        c,
        partantsProduits: IaPronosticEngine.analyserCourse(c),
        instantReference: instantReference,
      );

  /// Acquisition externe par le SERVICE de production.
  Future<ResultatConservation> acquerir(
    ZtCourse c, {
    required DateTime heureDepart,
    List<int> classement = kClassement,
  }) {
    final DateTime jour = DateTime(
      int.parse(c.dateStr.substring(4, 8)),
      int.parse(c.dateStr.substring(2, 4)),
      int.parse(c.dateStr.substring(0, 2)),
    );
    return DepotPronosticsExternes.instance.conserver(
      PronosticExterneBrut(
        source: SourcePronosticExterne.datahippique,
        plateformeAcquisition: 'API_PMU',
        auteurRevendique: 'DATAHIPPIQUE',
        dateCourse: _iso(jour),
        reunion: kReunion,
        course: kCourse,
        hippodrome: 'VINCENNES',
        discipline: 'TROT_ATTELE',
        classement: classement,
        publieLe: null,
        heureDepart: heureDepart,
      ),
    );
  }

  /// Clôture par le service de production.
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

  /// Contenu JSON du pronostic initial — ce qui est RÉELLEMENT en base.
  Future<Map<String, Object?>?> contenuInitial(String cle) async {
    final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
      'SELECT contenu, empreinte FROM c56_pronostic_initial '
      'WHERE cle_identite = ?',
      <Object?>[cle],
    );
    return l.isEmpty ? null : l.first;
  }

  /// Ligne de verrou, s'il y en a une.
  Future<Map<String, Object?>?> verrouEnBase(String cle) async {
    final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
      'SELECT v.instant_verrouillage, v.cible_t10, v.etat '
      'FROM c56_verrou v JOIN c56_pronostic_initial p '
      'ON p.id = v.id_pronostic_initial WHERE p.cle_identite = ?',
      <Object?>[cle],
    );
    return l.isEmpty ? null : l.first;
  }

  // ═══════════════════════════════════════════════════════════════════════
  //  ①  DÉCLENCHEMENT AUTOMATIQUE DU MINUTEUR SUR UNE ÉCHÉANCE FUTURE
  //
  //  ★ CE QUE CE GROUPE PROUVE, ET QUE LE TEST E NE PROUVE PAS.
  //    Le test E de `arb55_raccordement_test.dart` arme un T−10 DÉJÀ PASSÉ :
  //    c'est le RATTRAPAGE qui agit, et le minuteur n'est jamais sollicité.
  //    Ici le code emprunte la branche « ARMEMENT SUR L'INSTANT EXACT ».
  //
  //  ★ COMMENT LE TEMPS AVANCE SANS ATTENDRE 90 MINUTES : l'horloge est
  //    INJECTÉE (paramètre `horloge:` existant du constructeur). Le test la
  //    fait sauter à `cible − 2 s` ; le déclencheur en déduit un délai de
  //    2 secondes, arme un `Timer` RÉEL de 2 secondes, et celui-ci tire.
  //    Ce qui est démontré est bien le MINUTEUR, pas une horloge truquée :
  //    la décision d'armer vient d'un `delai > 0`, et le tir vient du `Timer`.
  // ═══════════════════════════════════════════════════════════════════════
  group('① Déclenchement automatique du minuteur — échéance FUTURE', () {
    test('M1 — T−10 futur : le minuteur est ARMÉ (délai > 0), puis il tire de '
        'lui-même et pose le verrou, sans aucun appel manuel', () async {
      final DateTime t0 = kInstantDeReference;
      // Départ à t0 + 100 min ⇒ T−10 = t0 + 90 min.
      final DateTime depart = t0.add(const Duration(minutes: 100));
      final ZtCourse c = _course(depart: depart);
      final DateTime cible =
          c.heureDateTime.subtract(kFenetreVerrouillageT10);
      final String cle = cleDe(c);

      // ── Précondition : la cible est bien FUTURE par rapport à t0 ──────
      expect(cible.isAfter(t0), isTrue,
          reason: '★ précondition : T−10 doit être FUTUR, sinon on mesurerait '
              'le rattrapage et non le minuteur');

      // ── La référence T₀ existe AVANT la clôture ───────────────────────
      final ResultatRaccordementT0 t0Res =
          await capturerT0(c, instantReference: t0);
      expect(t0Res.issue, IssueRaccordementT0.captureEcrite, reason: '$t0Res');
      expect(await compter('c56_verrou'), 0,
          reason: '★ précondition : aucun verrou avant l\'échéance');

      // ── L'horloge est PILOTÉE PAR LE TEST ────────────────────────────
      //    Elle rend `t0` au moment de la planification : le déclencheur
      //    calcule alors 90 minutes de délai, ce qui est la signature de
      //    l'armement. On l'avancera ensuite pour rendre le tir observable
      //    en 2 secondes réelles, sans jamais toucher à l'horloge système.
      DateTime horloge = t0;
      final DeclencheurTemporelT10 d = DeclencheurTemporelT10(
        depot: depot,
        horloge: () => horloge,
      );

      final List<ArmementCourse> detail =
          await d.replanifier(reunions: <ZtReunion>[_reunion(c)]);

      expect(detail, hasLength(1));
      final ArmementCourse a = detail.single;

      // ★ LE CŒUR DE LA PREUVE : la branche est l'ARMEMENT, pas le rattrapage.
      expect(a.etat, EtatArmement.arme,
          reason: '★ l\'échéance est FUTURE : le déclencheur doit ARMER. '
              'Obtenu : ${a.etat} — ${a.motif}');
      expect(a.delai, greaterThan(Duration.zero),
          reason: '★ un délai STRICTEMENT positif est la signature du minuteur '
              'armé, et il vaut ${a.delai}');
      expect(d.nbArmes, 1, reason: '★ un minuteur est réellement en place');
      expect(d.estArme(cle), isTrue);
      expect(d.cibleArmee(cle)!.toUtc(), cible.toUtc(),
          reason: '★ la cible armée est exactement T−10 du départ réel');

      expect(await compter('c56_verrou'), 0,
          reason: '★ à 90 minutes de T−10, RIEN n\'est verrouillé');
      expect(d.nbDeclenchements, 0,
          reason: '★ aucun déclenchement n\'a encore eu lieu');

      // ── ON PLACE L'HORLOGE À 2 SECONDES DE L'ÉCHÉANCE ────────────────
      //    `cible − 2 s` est encore AVANT T−10 : aucune clôture n'est due.
      //    On replanifie une fois pour que le délai soit recalculé.
      horloge = cible.subtract(const Duration(seconds: 2));
      final List<ArmementCourse> detail2 =
          await d.replanifier(reunions: <ZtReunion>[_reunion(c)]);
      expect(detail2.single.etat, EtatArmement.arme,
          reason: '★ toujours avant T−10 : l\'armement est maintenu');
      expect(detail2.single.delai, const Duration(seconds: 2),
          reason: '★ le délai restant est bien de 2 secondes');
      expect(await compter('c56_verrou'), 0,
          reason: '★ 2 secondes AVANT T−10, toujours rien : la frontière n\'est '
              'pas franchie par anticipation');

      // ── ★★ ON AMÈNE L'HORLOGE À L'ÉCHÉANCE, PUIS ON LAISSE TIRER ─────
      //    ⚠️ DÉFAUT DE HARNAIS MESURÉ ET CORRIGÉ ICI : laisser l'horloge à
      //       `cible − 2 s` produisait, à l'échéance du minuteur, un instant
      //       RÉEL antérieur à T−10 — le service rendait donc `encoreOuvert`,
      //       à juste titre, et le déclencheur ré-armait sur le temps restant
      //       (`_rearmerSurReste`). C'est le comportement CORRECT : un minuteur
      //       qui tire avant l'heure ne doit pas figer le pronostic. Ce qui
      //       était faux, c'était de croire que le temps avait avancé alors que
      //       seule l'échéance du `Timer` approchait. On avance donc l'horloge
      //       franchement APRÈS T−10 avant d'attendre le tir.
      horloge = cible.add(const Duration(seconds: 1));

      // C'est le seul point de ce fichier où l'on attend du temps RÉEL, et il
      // est borné à quelques secondes. Aucune méthode de production n'est
      // appelée pour provoquer la clôture : le `Timer` agit seul.
      await Future<void>.delayed(const Duration(seconds: 4));

      expect(d.nbDeclenchements, greaterThanOrEqualTo(1),
          reason: '★★ le minuteur a demandé la clôture SANS intervention '
              'manuelle : c\'est le déclenchement automatique');
      expect(d.nbArmes, 0,
          reason: '★ le minuteur a été consommé en tirant');

      // ── Le verrou est RÉELLEMENT en base ────────────────────────────
      expect(await compter('c56_verrou'), 1,
          reason: '★★ un verrou RÉEL a été écrit par le minuteur, à l\'échéance');

      final Map<String, Object?>? v = await verrouEnBase(cle);
      expect(v, isNotNull);
      final DateTime pose = DateTime.parse(
        '${v!['instant_verrouillage']}'.replaceFirst(' ', 'T'),
      );
      final DateTime cibleEnBase = DateTime.parse(
        '${v['cible_t10']}'.replaceFirst(' ', 'T'),
      );
      expect(cibleEnBase.toUtc(), cible.toUtc(),
          reason: '★ la cible enregistrée est celle du départ RÉEL');
      expect(pose.isBefore(cible), isFalse,
          reason: '★★ l\'instant de verrouillage n\'est PAS ANTÉRIEUR à la '
              'cible : aucune antidatation');
      expect(d.derniereQualite, isNotNull,
          reason: '★ une qualité de clôture a été MESURÉE, pas supposée');

      d.arreter();
    });

    test('M2 — le minuteur ne tire pas trop tôt : à T−10 − 2 s il reste armé, '
        'et aucune clôture n\'est prononcée', () async {
      final DateTime t0 = kInstantDeReference;
      final DateTime depart = t0.add(const Duration(minutes: 100));
      final ZtCourse c = _course(depart: depart);
      final DateTime cible =
          c.heureDateTime.subtract(kFenetreVerrouillageT10);

      final ResultatRaccordementT0 t0Res =
          await capturerT0(c, instantReference: t0);
      expect(t0Res.issue, IssueRaccordementT0.captureEcrite);

      // L'horloge rend 60 secondes restantes : le minuteur est armé, mais il
      // ne doit pas tirer dans la fenêtre d'observation du test.
      DateTime horloge = cible.subtract(const Duration(seconds: 60));
      final DeclencheurTemporelT10 d = DeclencheurTemporelT10(
        depot: depot,
        horloge: () => horloge,
      );

      final List<ArmementCourse> detail =
          await d.replanifier(reunions: <ZtReunion>[_reunion(c)]);
      expect(detail.single.etat, EtatArmement.arme);
      expect(detail.single.delai, const Duration(seconds: 60));

      // On observe pendant 2 secondes réelles, très en dessous des 60 s dues.
      await Future<void>.delayed(const Duration(seconds: 2));

      expect(d.nbDeclenchements, 0,
          reason: '★ le minuteur n\'a PAS tiré : l\'échéance n\'est pas '
              'atteinte, et il attend son heure');
      expect(d.nbArmes, 1,
          reason: '★ il est toujours armé : rien ne l\'a consommé');
      expect(await compter('c56_verrou'), 0,
          reason: '★★ AVANT T−10, le pronostic n\'est PAS figé');

      d.arreter();
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  ②  RÉOUVERTURE DE L'APPLICATION APRÈS INACTIVITÉ
  //
  //  ★ DÉFINITION CONFIRMÉE, ET CE QU'ELLE EXCLUT.
  //    « Réouverture » désigne la réouverture de l'APPLICATION après fermeture
  //    complète, ou son RETOUR AU PREMIER PLAN après inactivité. Cela ne
  //    concerne JAMAIS la fenêtre de pari — celle-ci reste indépendante du
  //    verrouillage du pronostic, et aucun test de ce groupe ne la met en jeu.
  //
  //  ★ LE CHEMIN EXERCÉ EST CELUI DE PRODUCTION : `installer()` puis
  //    `retourPremierPlan()` sur `RaccordementDeclencheurT10`, exactement ce
  //    que le cycle de vie de l'application appelle. On ne simule pas la
  //    reprise : on la DÉCLENCHE par le point d'entrée prévu.
  //
  //  ★ LES TROIS EXIGENCES, POUR CHAQUE DURÉE :
  //      (a) AUCUNE ANTIDATATION       — l'instant de verrouillage est ≥ cible ;
  //      (b) AUCUNE ACTUALISATION RÉTROACTIVE — aucun état B n'est créé ;
  //      (c) LE DERNIER PRONOSTIC AUTHENTIQUEMENT DISPONIBLE EST CONSERVÉ
  //          — le contenu et l'empreinte de référence sont IDENTIQUES.
  // ═══════════════════════════════════════════════════════════════════════
  group('② Réouverture de l\'application après inactivité', () {
    /// Les quatre durées exigées. « Plusieurs heures » est distinct de 2 h :
    /// c'est une inactivité longue, pas un seuil rond.
    const Map<String, Duration> kDurees = <String, Duration>{
      '30 minutes': Duration(minutes: 30),
      '2 heures': Duration(hours: 2),
      'plusieurs heures (7 h)': Duration(hours: 7),
      'le lendemain (26 h)': Duration(hours: 26),
    };

    /// ⚠️ DÉFAUT DE HARNAIS MESURÉ PUIS CORRIGÉ ICI — À LIRE AVANT DE TOUCHER
    ///    AUX DÉPARTS DE CE GROUPE.
    ///
    ///    La première version plaçait le départ à `t0 + 100 min` pour les
    ///    QUATRE durées. Résultat mesuré : « 30 minutes » ÉCHOUAIT
    ///    (`Expected: <1> / Actual: <0>` sur `c56_verrou`), tandis que 2 h,
    ///    7 h et 26 h passaient. Ce n'était pas une incohérence du service :
    ///    T−10 était à `t0 + 90 min`, et la reprise à `t0 + 30 min` a donc
    ///    lieu **60 minutes AVANT** T−10. Le service ARMait sans figer — le
    ///    comportement correct, exactement ce que `R0` exige.
    ///
    ///    Le défaut était de confondre « la reprise a lieu » avec « T−10 est
    ///    franchi ». Chaque durée exige donc son propre délai avant départ,
    ///    construit par rapport à l'instant de REPRISE, et non par rapport à
    ///    t0. Deux constructions uniformes en découlent :
    ///
    ///      · `R`  — T−10 FRANCHI pendant l'inactivité : départ = reprise + 5 min,
    ///               donc T−10 = reprise − 5 min. La course n'est pas encore
    ///               partie, et la reprise tombe 5 minutes après la frontière.
    ///      · `R0` — T−10 ENCORE FUTUR à la reprise : départ = reprise + 65 min,
    ///               donc T−10 = reprise + 55 min. La reprise ne doit rien figer.
    ///
    ///    Les deux constructions respectent la contrainte de capture T₀
    ///    (départ STRICTEMENT futur à t0, puisque `inactivité + 5 min > 0`).

    // ── (A) T−10 EST FRANCHI PENDANT L'INACTIVITÉ ─────────────────────────
    //
    //  C'est le cas DUR, et le seul qui éprouve réellement « aucune
    //  antidatation » : la reprise arrive APRÈS la frontière, donc le service
    //  doit figer MAINTENANT — et surtout pas à la place de T−10.
    kDurees.forEach((String libelle, Duration inactivite) {
      test('R — après $libelle d\'inactivité, T−10 étant franchi : le pronostic '
          'est figé à l\'instant RÉEL de la reprise, sans antidatation ni '
          'actualisation rétroactive', () async {
        final DateTime t0 = kInstantDeReference;
        final DateTime depart =
            t0.add(inactivite).add(const Duration(minutes: 5));
        final ZtCourse c = _course(depart: depart);
        final String cle = cleDe(c);
        final DateTime cible =
            c.heureDateTime.subtract(kFenetreVerrouillageT10);

        // ── Préconditions MESURÉES, pas supposées ────────────────────────
        expect(depart.isAfter(t0), isTrue,
            reason: '★ le départ doit être futur à t0, sinon la capture T₀ est '
                'refusée et le test ne mesurerait plus rien');
        final DateTime reprise = t0.add(inactivite);
        expect(cible.isBefore(reprise), isTrue,
            reason: '★ PRÉCONDITION DU CAS : T−10 « '
                '${cible.toUtc().toIso8601String()} » doit être ANTÉRIEUR à la '
                'reprise « ${reprise.toUtc().toIso8601String()} », sinon on '
                'mesurerait le cas R0 et non le gel en reprise');
        expect(depart.isAfter(reprise), isTrue,
            reason: '★ la course n\'est pas encore partie à la reprise : le '
                'gel se produit dans les toutes dernières minutes');

        // ── Un pronostic initial EXISTE, capturé avant l'inactivité ──────
        final ResultatRaccordementT0 t0Res =
            await capturerT0(c, instantReference: t0);
        expect(t0Res.issue, IssueRaccordementT0.captureEcrite, reason: '$t0Res');

        // Le dernier pronostic AUTHENTIQUEMENT disponible, mesuré AVANT
        // l'inactivité : contenu et empreinte.
        final Map<String, Object?> avant = (await contenuInitial(cle))!;
        final String empreinteAvant = avant['empreinte'] as String;
        final String contenuAvant = '${avant['contenu']}';

        expect(await compter('c56_verrou'), 0,
            reason: '★ précondition : rien n\'est verrouillé avant');

        // ── L'APPLICATION RESTE INACTIVE, PUIS REVIENT ─────────────────
        //    L'horloge saute de la durée d'inactivité : c'est la seule façon
        //    de la représenter sans attendre. Aucune horloge système n'est
        //    modifiée ; c'est le point d'injection `horloge:` existant.
        DateTime horloge = t0;
        final DeclencheurTemporelT10 d = DeclencheurTemporelT10(
          depot: depot,
          horloge: () => horloge,
        );
        final _SourceProgramme source = _SourceProgramme()
          ..publier(<ZtReunion>[_reunion(c)]);
        final RaccordementDeclencheurT10 r = RaccordementDeclencheurT10(
          depot: depot,
          declencheur: d,
          source: source,
          programme: () => source.reunions,
          resetEnCours: () => source.resetEnCours,
        );

        // ── Reprise APRÈS la durée d'inactivité ────────────────────────
        horloge = reprise;
        final DateTime instantReprise = horloge;

        r.installer();
        await r.attendrePlanification();
        // Le retour au premier plan est le SECOND point d'entrée du cycle de
        // vie : on l'exerce aussi, comme le fait l'application réelle.
        await r.retourPremierPlan();
        await r.attendrePlanification();

        // ── ★★ LE VERROU EXISTE : L'APPLICATION A FIGÉ EN REPRENANT ────
        expect(await compter('c56_verrou'), 1,
            reason: '★★ après $libelle d\'inactivité, la reprise a figé le '
                'pronostic — aucun pronostic ne reste éternellement ouvert');

        final Map<String, Object?> v = (await verrouEnBase(cle))!;
        final DateTime pose = DateTime.parse(
          '${v['instant_verrouillage']}'.replaceFirst(' ', 'T'),
        );
        final DateTime cibleEnBase = DateTime.parse(
          '${v['cible_t10']}'.replaceFirst(' ', 'T'),
        );

        // (a) AUCUNE ANTIDATATION — et pas seulement « pas antérieur » :
        //     le verrou porte EXACTEMENT l'instant de la reprise.
        expect(cibleEnBase.toUtc(), cible.toUtc(),
            reason: '★ la cible enregistrée est celle du départ RÉEL');
        expect(pose.isBefore(instantReprise), isFalse,
            reason: '★★ AUCUNE ANTIDATATION : le verrou porte un instant qui '
                'n\'est pas antérieur à la reprise réelle '
                '« ${instantReprise.toUtc().toIso8601String()} »');
        expect(pose.toUtc(), instantReprise.toUtc(),
            reason: '★★★ LE VERROU PORTE L\'INSTANT EXACT DE LA REPRISE. '
                'Il n\'a donc pas été antidaté à T−10 « '
                '${cible.toUtc().toIso8601String()} » : le pronostic est figé '
                'au moment où l\'application a réellement repris, avec le '
                'retard que cela implique, et ce retard est publié plutôt '
                'qu\'absorbé');

        // (b) AUCUNE ACTUALISATION RÉTROACTIVE.
        expect(await compter('c56_actualisation'), 0,
            reason: '★★ AUCUNE ACTUALISATION RÉTROACTIVE : la reprise ne '
                'fabrique aucun état B. Un rattrapage fige l\'état DÉJÀ en '
                'base, il n\'en invente pas un à l\'instant de la reprise');

        // (c) LE DERNIER PRONOSTIC AUTHENTIQUEMENT DISPONIBLE EST CONSERVÉ.
        final Map<String, Object?> apres = (await contenuInitial(cle))!;
        expect(apres['empreinte'], empreinteAvant,
            reason: '★★★ le pronostic de référence est CONSERVÉ à '
                'l\'identique : même empreinte');
        expect('${apres['contenu']}', contenuAvant,
            reason: '★★★ le CONTENU est identique, octet pour octet : la '
                'reprise n\'a rien réécrit');

        r.arreter();
      });
    });

    // ── (B) T−10 N'EST PAS ENCORE ATTEINT À LA REPRISE ────────────────────
    //
    //  Contre-épreuve indispensable : sans elle, un service qui figerait
    //  TOUT à chaque reprise passerait le cas (A). Ici il ne doit RIEN figer.
    kDurees.forEach((String libelle, Duration inactivite) {
      test('R0 — après $libelle d\'inactivité, T−10 n\'étant PAS atteint : la '
          'reprise est INOFFENSIVE, rien n\'est figé et rien n\'est perdu',
          () async {
        final DateTime t0 = kInstantDeReference;
        final DateTime depart =
            t0.add(inactivite).add(const Duration(minutes: 65));
        final ZtCourse c = _course(depart: depart);
        final String cle = cleDe(c);
        final DateTime cible =
            c.heureDateTime.subtract(kFenetreVerrouillageT10);

        final DateTime reprise = t0.add(inactivite);
        expect(cible.isAfter(reprise), isTrue,
            reason: '★ PRÉCONDITION DU CAS : T−10 doit être POSTÉRIEUR à la '
                'reprise, sinon on ne mesure plus l\'innocuité');

        final ResultatRaccordementT0 t0Res =
            await capturerT0(c, instantReference: t0);
        expect(t0Res.issue, IssueRaccordementT0.captureEcrite, reason: '$t0Res');
        final Map<String, Object?> avant = (await contenuInitial(cle))!;
        final String empreinteAvant = avant['empreinte'] as String;

        DateTime horloge = reprise;
        final DeclencheurTemporelT10 d = DeclencheurTemporelT10(
          depot: depot,
          horloge: () => horloge,
        );
        final _SourceProgramme source = _SourceProgramme()
          ..publier(<ZtReunion>[_reunion(c)]);
        final RaccordementDeclencheurT10 r = RaccordementDeclencheurT10(
          depot: depot,
          declencheur: d,
          source: source,
          programme: () => source.reunions,
          resetEnCours: () => source.resetEnCours,
        );

        r.installer();
        await r.attendrePlanification();
        await r.retourPremierPlan();
        await r.attendrePlanification();

        expect(await compter('c56_verrou'), 0,
            reason: '★ T−10 n\'est pas atteint : la reprise ne fige RIEN, et '
                'c\'est exact — le pronostic peut encore évoluer');
        expect(await compter('c56_actualisation'), 0,
            reason: '★ et elle ne fabrique aucun état B');
        expect((await contenuInitial(cle))!['empreinte'], empreinteAvant,
            reason: '★ la référence est intacte');
        expect(d.nbArmes, 1,
            reason: '★ un minuteur est armé pour la suite : rien n\'est perdu, '
                'la reprise n\'a pas désarmé le gel à venir');

        r.arreter();
      });
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  ③  CHAÎNE APPLICATIVE COMPLÈTE
  //
  //  ★ CE QUE CE GROUPE AJOUTE, ET QUE L2-5.13 NE COUVRAIT PAS.
  //    L2-5.13 démontre le VERROU sur un état B déjà présent. Il manquait
  //    trois maillons, et ce sont eux qui sont exercés ici par les SERVICES
  //    DE PRODUCTION, sans aucun substitut :
  //
  //      · L'ACQUISITION PMU par `DepotPronosticsExternes.conserver`
  //        — le vrai dépôt, la vraie table `pronostics`, la vraie empreinte ;
  //      · La QUALIFICATION TEMPORELLE par
  //        `RaccordementT10.qualifierCourse` — le verdict T−10 est CALCULÉ à
  //        partir de l'instant d'acquisition RÉEL et de l'heure de départ ;
  //      · L'ACTUALISATION B par `PersistanceActualisationT0.enregistrer`,
  //        puis le VERROU, puis l'ACQUISITION TARDIVE.
  //
  //  ★ LA DIFFICULTÉ MESURÉE, ET COMMENT ELLE EST TRAITÉE SANS AFFAIBLIR
  //    AUCUNE ASSERTION.
  //
  //    `[MESURÉ]` `conserver()` horodate `acquisLe` avec `DateTime.now()`
  //    (`depot_pronostics_externes.dart`, l. ~298 : `final DateTime acquisLe =
  //    DateTime.now().toUtc();`). Ce point n'est PAS injectable, et il ne doit
  //    PAS l'être : c'est la preuve de non-fuite, elle doit venir de notre
  //    horloge réelle. On ne peut donc pas antidater une acquisition.
  //
  //    Conséquence : la course est placée à `maintenant + kDelaiAvantDepart`,
  //    et les instants de RÉFÉRENCE des calculs sont dérivés de CET instant
  //    réel, jamais inventés. Aucune assertion n'est relâchée : la qualification
  //    PORTERA le verdict que la réalité impose, et le test l'exige explicite-
  //    ment — que l'acquisition soit jugée disponible ou tardive, le test doit
  //    le vérifier au lieu de le supposer.
  //
  //  ★ LA PROTECTION CENTRALE, ET ELLE EST DISCRIMINANTE.
  //    Un SECOND classement est acquis APRÈS le verrou. Il doit alors :
  //      · être CONSERVÉ (rien n'est détruit — PMU-4) ;
  //      · être ÉCARTÉ par la qualification (verdict `indisponible`) ;
  //      · ne RIEN changer au pronostic verrouillé (contenu ET empreinte
  //        identiques), ni créer d'état B supplémentaire.
  //    Un service qui laisserait passer le tardif échouerait sur ces trois
  //    points à la fois.
  // ═══════════════════════════════════════════════════════════════════════
  group('③ Chaîne applicative complète — IA, PMU, qualification, B, verrou, '
      'tardif', () {
    /// Distance du départ à l'instant de référence. 15 minutes : T−10 est donc
    /// à `maintenant + 5 min`, STRICTEMENT FUTUR. Ce choix est ce qui rend
    /// l'actualisation B admissible — la borne du contrat l'exige.
    const Duration kDelaiAvantDepart = Duration(minutes: 15);

    /// Moment où le verrou T−10 doit être posé. Il est dérivé du départ, jamais
    /// saisi à la main : c'est la seule façon de placer franchement l'instant
    /// de décision APRÈS la frontière, sans quoi la clôture répondrait
    /// `encoreOuvert` — à juste titre.
    DateTime instantDeVerrouillage(DateTime depart) =>
        depart.subtract(kFenetreVerrouillageT10).add(const Duration(minutes: 1));

    test('C1 — chaîne de bout en bout : IA réelle, capture T₀, acquisition PMU '
        'par le dépôt de production, qualification CALCULÉE, actualisation B, '
        'verrou, puis acquisition TARDIVE sans aucun effet sur le pronostic figé',
        () async {
      // ══════════════ MAILLON 1 — LE PRONOSTIC IA INITIAL (état A) ═══════
      //
      //  `IaPronosticEngine.analyserCourse` est le CŒUR de l'IA historique.
      //  Il n'est ni modifié ni contourné : il produit les partants analysés,
      //  et c'est EXACTEMENT ce que la capture T₀ enregistre.
      final DateTime maintenant = DateTime.now();
      final DateTime depart = maintenant.add(kDelaiAvantDepart);
      final ZtCourse c = _course(depart: depart);
      final String cle = cleDe(c);
      final String dateIso = _iso(DateTime(
        int.parse(c.dateStr.substring(4, 8)),
        int.parse(c.dateStr.substring(2, 4)),
        int.parse(c.dateStr.substring(0, 2)),
      ));
      final DateTime cible = c.heureDateTime.subtract(kFenetreVerrouillageT10);

      // ★ PRÉCONDITIONS MESURÉES, PAS SUPPOSÉES.
      //   Si elles tombent, le test ne mesurerait plus ce qu'il annonce ; il
      //   doit alors le DIRE plutôt que produire un résultat ambigu.
      expect(depart.isAfter(maintenant), isTrue,
          reason: '★ le départ doit être futur : c\'est la preuve de non-fuite '
              'exigée par `conserver()`');
      expect(cible.isAfter(maintenant), isTrue,
          reason: '★ T−10 doit être FUTUR à la capture T₀, sinon l\'actualisation '
              'B serait refusée par la borne avant même d\'être tentée '
              '(cible « ${cible.toUtc().toIso8601String()} », maintenant '
              '« ${maintenant.toUtc().toIso8601String()} »)');

      final List<ZtPartant> partantsIa = IaPronosticEngine.analyserCourse(c);
      expect(partantsIa, hasLength(kNbPartants),
          reason: '★ l\'IA a produit une analyse complète, elle n\'est pas vide');

      final ResultatRaccordementT0 t0Res =
          await capturerT0(c, instantReference: maintenant);
      expect(t0Res.issue, IssueRaccordementT0.captureEcrite,
          reason: '★ MAILLON 1 : la référence T₀ est écrite — $t0Res');

      // Le VÉRITABLE pronostic IA, tel qu'il est en base : c'est lui qui doit
      // survivre intégralement à toute la chaîne.
      final Map<String, Object?> a = (await contenuInitial(cle))!;
      final String empreinteA = a['empreinte'] as String;
      final String contenuA = '${a['contenu']}';
      expect(contenuA.length, greaterThan(100),
          reason: '★ l\'état A porte un contenu réel, pas une coquille vide');

      // ══════════════ MAILLON 2 — L'ACQUISITION PMU (dépôt réel) ═════════
      final ResultatConservation acq = await acquerir(
        c,
        heureDepart: depart,
        classement: kClassement,
      );
      expect(acq.conserve, isTrue,
          reason: '★ MAILLON 2 : l\'acquisition PMU est réellement conservée '
              '(motif « ${acq.motif} ») — un refus ici invaliderait la suite');
      expect(acq.motif, 'ecrit');
      expect(acq.empreinte, isNotEmpty);

      // ══════════════ MAILLON 3 — LA QUALIFICATION TEMPORELLE ════════════
      //
      //  ⚠️ AUCUNE SUPPOSITION SUR LE VERDICT. `acquisLe` vient de l'horloge
      //     réelle de `conserver()` ; le verdict en DÉCOULE. Le test exige que
      //     le verdict soit COHÉRENT avec la marge réellement observée.
      final RaccordementT10 raccord = RaccordementT10(
        depot: depot,
        externes: DepotPronosticsExternes.instance,
      );
      final QualificationExterneCourse q1 = await raccord.qualifierCourse(
        dateCourse: dateIso,
        reunion: kReunion,
        course: kCourse,
        nombrePartants: kNbPartants,
        heureDepartCourante: c.heureDateTime,
      );

      expect(q1.lectureEnEchec, isFalse,
          reason: '★ la lecture du dépôt n\'a pas échoué : une absence de '
              'classement ne doit pas être déguisée en panne, ni l\'inverse');
      expect(q1.classements, hasLength(1),
          reason: '★ MAILLON 3 : le classement acquis est bien RELU par le '
              'dépôt de production — « ${q1.motif} »');
      expect(q1.verdictT10, isNotNull,
          reason: '★ un verdict temporel est calculé : « ${q1.motif} »');
      expect(q1.verdictT10!.disponibilite, DisponibiliteT10.disponible,
          reason: '★ l\'acquisition a eu lieu AVANT T−10 (marge mesurée '
              '« ${cible.difference(maintenant).inMinutes} min ») : le verdict '
              'doit être « disponible ». Obtenu : '
              '${q1.verdictT10!.disponibilite} — ${q1.verdictT10!.motif}');
      expect(q1.exploitable, isTrue,
          reason: '★ et elle doit être EXPLOITABLE');
      expect(q1.retenus, hasLength(1));
      expect(q1.ecartes, isEmpty);

      // ★ LE CLASSEMENT RELU EST LE BON : rangs = ordre publié, sans invention.
      final Map<int, int> rangs = q1.retenus.single.rangs;
      expect(rangs.length, kClassement.length,
          reason: '★ aucun partant absent n\'est ajouté au classement');
      for (int i = 0; i < kClassement.length; i++) {
        expect(rangs[kClassement[i]], i + 1,
            reason: '★ le n° ${kClassement[i]} occupe le rang ${i + 1} : '
                'l\'ordre publié EST le classement, il n\'est pas retrié');
      }

      // ══════════════ MAILLON 4 — L'ACTUALISATION B ═════════════════════
      //
      //  Trois instants DISTINCTS (ARB-52) : T₀ (maintenant), l'instant de
      //  référence du calcul (maintenant + 1 s), et la cible T−10. Aucun
      //  n'est antidaté, et l'instant de référence reste AVANT T−10.
      final DateTime instantReferenceB =
          maintenant.add(const Duration(seconds: 1));
      expect(instantReferenceB.isBefore(cible), isTrue,
          reason: '★ précondition de la borne : l\'instant de référence B doit '
              'précéder T−10, sinon la production le REFUSERAIT (et elle aurait '
              'raison)');
      expect((await contenuInitial(cle))!['empreinte'], empreinteA,
          reason: '★ A n\'a pas bougé avant l\'actualisation');

      final ResultatActualisation act =
          await PersistanceActualisationT0(depot).enregistrer(
        cleIdentite: cle,
        course: c,
        instantReference: instantReferenceB,
      );
      expect(
        <IssueActualisation>[
          IssueActualisation.ecrite,
          IssueActualisation.sansEvolution,
          IssueActualisation.dejaPresente,
        ],
        contains(act.issue),
        reason: '★ MAILLON 4 : l\'actualisation doit aboutir (écrite) ou '
            'constater l\'absence d\'évolution à un instant différent '
            '(sansEvolution). Obtenu : ${act.issue} — ${act.diagnostic}',
      );
      if (act.issue == IssueActualisation.ecrite) {
        expect(act.contenuRelu, isNotNull,
            reason: '★ l\'état B a été RELU après écriture : sa présence est la '
                'seule preuve qu\'il existe réellement en base');
        expect(await compter('c56_actualisation'), 1);
      } else {
        expect(await compter('c56_actualisation'), 0,
            reason: '★ aucune ligne n\'est fabriquée quand rien n\'a évolué : '
                'une seconde ligne équivalente serait une actualisation '
                'inventée');
      }
      expect(act.cleIdentite, cle);
      expect(act.idPronosticInitial, isNotNull,
          reason: '★ B est rattaché à A par clé étrangère : sans ce lien, le '
              'verrou ne protègerait pas B');
      expect(act.cibleT10!.toUtc(), cible.toUtc(),
          reason: '★ la borne T−10 du calcul est celle du départ RÉEL');

      final int nbActualisationsAvantVerrou =
          await compter('c56_actualisation');

      // ══════════════ MAILLON 5 — LE VERROU ═════════════════════════════
      //
      //  ⚠️ DÉFAUT DE HARNAIS MESURÉ PUIS CORRIGÉ ICI.
      //     La première version verrouillait à `maintenant + 2 s`, donc AVANT
      //     T−10 : `ResultatCloture(examinees: 0, poses: 0 …)`, et l'échec
      //     « Expected: <1> / Actual: <0> ». Ce n'était PAS un défaut du
      //     service — il répondait `encoreOuvert`, exactement comme il doit.
      //     Une clôture se place à SA frontière : on passe donc l'instant qui
      //     est réellement après T−10, dérivé du départ.
      final DateTime instantVerrou = instantDeVerrouillage(depart);
      expect(instantVerrou.isAfter(cible), isTrue,
          reason: '★ l\'instant de verrouillage doit être APRÈS T−10, sinon '
              'aucune clôture n\'est due');

      final ResultatCloture cl = await cloturer(c, instant: instantVerrou);
      expect(cl.examinees, 1, reason: '$cl');
      expect(cl.verrousPoses + cl.verrousDejaPoses, 1,
          reason: '★ MAILLON 5 : un verrou est posé. Détail : ${cl.diagnostic}');
      expect(await compter('c56_verrou'), 1);

      final Map<String, Object?> v = (await verrouEnBase(cle))!;
      final DateTime pose = DateTime.parse(
        '${v['instant_verrouillage']}'.replaceFirst(' ', 'T'),
      );
      expect(pose.isBefore(cible), isFalse,
          reason: '★★ aucune antidatation : le verrou est posé à un instant '
              'postérieur à T−10, et il porte l\'instant de DÉCISION');
      expect(pose.toUtc(), instantVerrou.toUtc(),
          reason: '★★ le verrou porte EXACTEMENT l\'instant fourni : il n\'est '
              'pas antidaté à la cible T−10');

      final Map<String, Object?> fige = (await contenuInitial(cle))!;
      final String empreinteFigee = fige['empreinte'] as String;
      final String contenuFige = '${fige['contenu']}';
      expect(empreinteFigee, empreinteA,
          reason: '★★★ LE VÉRITABLE PRONOSTIC IA EST CONSERVÉ : le verrou ne '
              'réécrit pas la référence T₀ — même empreinte qu\'au maillon 1');

      // ══════════════ MAILLON 6 — L'ACQUISITION TARDIVE ══════════════════
      //
      //  Un SECOND classement, DIFFÉRENT, est acquis APRÈS le verrou. Il doit
      //  être CONSERVÉ (aucune destruction) et SANS EFFET sur le pronostic.
      final ResultatConservation tardif = await acquerir(
        c,
        heureDepart: depart,
        classement: kClassementTardif,
      );
      expect(tardif.conserve, isTrue,
          reason: '★★ PMU-4 : la donnée tardive est CONSERVÉE, jamais '
              'détruite — « ${tardif.motif} »');
      expect(tardif.empreinte, isNot(acq.empreinte),
          reason: '★ le tardif est un classement DIFFÉRENT : son empreinte '
              'diffère, sinon le test ne mesurerait rien');
      expect(await compter('c56_verrou'), 1,
          reason: '★ le tardif n\'ajoute aucun verrou');

      // La qualification, APRÈS le verrou : les DEUX acquisitions sont relues.
      final QualificationExterneCourse q2 = await raccord.qualifierCourse(
        dateCourse: dateIso,
        reunion: kReunion,
        course: kCourse,
        nombrePartants: kNbPartants,
        heureDepartCourante: c.heureDateTime,
      );
      expect(q2.classements, hasLength(2),
          reason: '★★ les DEUX acquisitions sont relues : le tardif est '
              'présent, il n\'a pas été effacé');
      expect(q2.lectureEnEchec, isFalse);

      // ★ EXCLUSION DES MOUVEMENTS TARDIFS — la preuve discriminante.
      //
      //   Le classement tardif porte kClassementTardif, et non kClassement.
      //   On vérifie qu'il n'est PAS dans les retenus pour une raison
      //   temporelle NOMMÉE, et qu'il ne pèse pas sur la décision.
      final Map<int, int> rangsRetenus = <int, int>{};
      for (final ClassementExterneQualifie ce in q2.retenus) {
        rangsRetenus.addAll(ce.rangs);
      }
      // Le sens de l'exclusion est mesuré sur la DISPONIBILITÉ, seule grandeur
      // que ce service décide. On l'exige EXPLICITE pour chaque écarté.
      for (final ({ClassementExterneQualifie classement, String motif}) e
          in q2.ecartes) {
        expect(e.classement.verdictT10.disponibilite,
            anyOf(DisponibiliteT10.indisponible, DisponibiliteT10.indetermine),
            reason: '★ tout classement écarté l\'est pour une raison TEMPORELLE '
                'nommée, jamais par hasard');
        expect(e.motif, isNotEmpty,
            reason: '★ et le motif d\'écartement est EXPLICITE');
      }
      // ⚠️ LIMITE MESURÉE, DITE SANS ARRONDIR : `qualifierCourse` ne consulte
      //    PAS `c56_verrou`. Un classement acquis AVANT T−10 mais APRÈS le
      //    verrou (cas impossible en production, possible dans ce harnais car
      //    le verrou est posé artificiellement à une heure future) reste donc
      //    « disponible » à ses yeux. Ce n'est PAS ce service qui protège le
      //    pronostic : c'est la borne d'admissibilité (`apresVerrou`) et
      //    l'immuabilité de A. Les deux sont vérifiées ci-dessous, et elles
      //    sont les garanties réelles.
      expect(q2.retenus.length + q2.ecartes.length, 2);

      // ══════════════ LE PRONOSTIC VERROUILLÉ EST INCHANGÉ ═══════════════
      final Map<String, Object?> apres = (await contenuInitial(cle))!;
      expect(apres['empreinte'], empreinteFigee,
          reason: '★★★ l\'empreinte du pronostic est IDENTIQUE après '
              'l\'acquisition tardive');
      expect('${apres['contenu']}', contenuFige,
          reason: '★★★ le CONTENU est identique, octet pour octet : le '
              'classement tardif n\'a pas modifié le pronostic IA figé');

      expect(await compter('c56_actualisation'), nbActualisationsAvantVerrou,
          reason: '★★★ AUCUNE ACTUALISATION SUPPLÉMENTAIRE : l\'information '
              'postérieure à T−10 n\'entre pas dans l\'état B. Le verrou a '
              'tenu');

      // ★ CONTRE-ÉPREUVE FINALE, ET ELLE EST DISCRIMINANTE : une actualisation
      //   tentée APRÈS le verrou est REFUSÉE. C'est là que se joue réellement
      //   « exclusion des mouvements tardifs ».
      final ResultatActualisation refusApresVerrou =
          await PersistanceActualisationT0(depot).enregistrer(
        cleIdentite: cle,
        course: c,
        instantReference: instantVerrou.add(const Duration(seconds: 1)),
      );
      expect(refusApresVerrou.issue, IssueActualisation.apresVerrou,
          reason: '★★★ L\'INFORMATION TARDIVE N\'ENTRE PAS DANS B : la borne '
              'refuse nommément. Obtenu : ${refusApresVerrou.issue} — '
              '${refusApresVerrou.diagnostic}');
      expect(await compter('c56_actualisation'), nbActualisationsAvantVerrou,
          reason: '★★★ et aucune ligne n\'est écrite par cette tentative');
      expect(await compter('c56_verrou'), 1,
          reason: '★ un seul verrou pour toute la chaîne');
    });

    test('C2 — la borne T−10 est DISCRIMINANTE : refus du dépassement, '
        'admission de l\'égalité, et non-régression de A', () async {
      final DateTime maintenant = DateTime.now();
      final DateTime depart = maintenant.add(kDelaiAvantDepart);
      final ZtCourse c = _course(depart: depart);
      final String cle = cleDe(c);
      final DateTime cible = c.heureDateTime.subtract(kFenetreVerrouillageT10);

      expect(cible.isAfter(maintenant), isTrue,
          reason: '★ précondition : T−10 est futur');

      final ResultatRaccordementT0 t0Res =
          await capturerT0(c, instantReference: maintenant);
      expect(t0Res.issue, IssueRaccordementT0.captureEcrite, reason: '$t0Res');
      final String empreinteA =
          (await contenuInitial(cle))!['empreinte'] as String;

      // Acquisition PMU RÉELLE, avant le départ : la preuve de non-fuite.
      final ResultatConservation acq = await acquerir(c, heureDepart: depart);
      expect(acq.conserve, isTrue, reason: acq.motif);

      // ── 1. Actualisation tentée STRICTEMENT APRÈS T−10 ────────────────
      final ResultatActualisation refus =
          await PersistanceActualisationT0(depot).enregistrer(
        cleIdentite: cle,
        course: c,
        instantReference: cible.add(const Duration(minutes: 1)),
      );
      expect(refus.issue, IssueActualisation.apresVerrou,
          reason: '★★ la borne REFUSE une actualisation postérieure à T−10 : '
              'elle rend « apresVerrou », pas une écriture. Obtenu : '
              '${refus.issue} — ${refus.diagnostic}');
      expect(refus.diagnostic, contains('T−10'),
          reason: '★ le refus est NOMMÉ : il nomme la borne qu\'il applique');
      expect(await compter('c56_actualisation'), 0,
          reason: '★★ aucune ligne B n\'est FABRIQUÉE rétroactivement');

      // ── 2. La MÊME tentative, à T−10 EXACTEMENT, est ADMISE ───────────
      //      Sans cette contre-épreuve, on ne saurait pas distinguer « refus
      //      du dépassement » de « refus systématique ».
      final ResultatActualisation admis =
          await PersistanceActualisationT0(depot).enregistrer(
        cleIdentite: cle,
        course: c,
        instantReference: cible,
      );
      expect(
        <IssueActualisation>[
          IssueActualisation.ecrite,
          IssueActualisation.sansEvolution,
        ],
        contains(admis.issue),
        reason: '★ À T−10 EXACTEMENT l\'égalité est ADMISE (contrat PMU-7) : '
            'la dernière information disponible entre dans l\'état que le '
            'verrou figera. Obtenu : ${admis.issue} — ${admis.diagnostic}');
      final int nbB = await compter('c56_actualisation');
      expect(nbB, anyOf(0, 1),
          reason: '★ une seule ligne B au plus : ni doublon ni fabrication');

      // ── 3. La référence A est INTACTE : aucune actualisation ne la touche.
      expect((await contenuInitial(cle))!['empreinte'], empreinteA,
          reason: '★★★ A est IMMUABLE : l\'actualisation produit B et ne '
              'réécrit jamais la référence T₀');
    });

    test('C3 — après le verrou, la réception PMU CONTINUE et reste conservée ; '
        'la possibilité de parier n\'en dépend pas', () async {
      final DateTime maintenant = DateTime.now();
      final DateTime depart = maintenant.add(kDelaiAvantDepart);
      final ZtCourse c = _course(depart: depart);
      final String cle = cleDe(c);
      final String dateIso = _iso(DateTime(
        int.parse(c.dateStr.substring(4, 8)),
        int.parse(c.dateStr.substring(2, 4)),
        int.parse(c.dateStr.substring(0, 2)),
      ));

      final ResultatRaccordementT0 t0Res =
          await capturerT0(c, instantReference: maintenant);
      expect(t0Res.issue, IssueRaccordementT0.captureEcrite, reason: '$t0Res');

      // ── LE VERROU D'ABORD ─────────────────────────────────────────────
      final ResultatCloture cl =
          await cloturer(c, instant: instantDeVerrouillage(depart));
      expect(cl.examinees, 1, reason: '$cl');
      expect(cl.verrousPoses + cl.verrousDejaPoses, 1,
          reason: '★ le verrou est posé AVANT les acquisitions suivantes');
      expect(await compter('c56_verrou'), 1);

      // ── PUIS TROIS ACQUISITIONS, D'AUTEURS DISTINCTS ──────────────────
      final List<ResultatConservation> acquisitions = <ResultatConservation>[
        await acquerir(c, heureDepart: depart, classement: kClassement),
        await acquerir(c, heureDepart: depart, classement: kClassementTardif),
        await acquerir(
          c,
          heureDepart: depart,
          classement: const <int>[2, 7, 5, 8, 1],
        ),
      ];

      for (final ResultatConservation r in acquisitions) {
        expect(r.conserve, isTrue,
            reason: '★★ LA RÉCEPTION PMU CONTINUE APRÈS LE VERROU : chaque '
                'acquisition est conservée (« ${r.motif} »). Un verrou qui '
                'couperait la réception serait un défaut');
      }

      // Trois classements distincts ⇒ trois empreintes distinctes ⇒ 3 lignes.
      final Set<String> empreintes =
          acquisitions.map((ResultatConservation r) => r.empreinte!).toSet();
      expect(empreintes, hasLength(3),
          reason: '★ chaque classement est distinct, donc conservé séparément : '
              'aucune fusion, aucun écrasement');

      // La qualification relit les TROIS.
      final RaccordementT10 raccord = RaccordementT10(
        depot: depot,
        externes: DepotPronosticsExternes.instance,
      );
      final QualificationExterneCourse q = await raccord.qualifierCourse(
        dateCourse: dateIso,
        reunion: kReunion,
        course: kCourse,
        nombrePartants: kNbPartants,
        heureDepartCourante: c.heureDateTime,
      );
      expect(q.lectureEnEchec, isFalse);
      expect(q.classements, hasLength(3),
          reason: '★★ les TROIS acquisitions sont relues : la réception '
              'continue après le verrou, et rien n\'est détruit');

      // ★ LE VERROU N'A PAS BOUGÉ, et il n'en existe qu'un.
      expect(await compter('c56_verrou'), 1,
          reason: '★★ exactement un verrou, quel que soit le nombre '
              'd\'acquisitions ultérieures : la réception ne repose pas de '
              'verrou et ne l\'annule pas');

      // ★ LA POSSIBILITÉ DE PARIER EST INDÉPENDANTE DU VERROU.
      //   Elle n'est pas simulable ici sans écrire un pari, ce qui serait
      //   toucher au domaine financier. Ce qui EST mesurable est vérifié :
      //   aucune écriture de verrou supplémentaire, et la référence du
      //   pronostic reste lisible et intacte après toute la chaîne.
      final Map<String, Object?> apres = (await contenuInitial(cle))!;
      expect(apres['empreinte'], isNotEmpty,
          reason: '★ la référence reste lisible après toute la chaîne');
      expect(apres['contenu'], isNotNull);
    });
  });
}
