// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 2 / É5 — AUD4-A01
//  DEMANDES DE REPLANIFICATION CONCURRENTES PERDUES — COALESCENCE + REJEU
//
//  ── LE DÉFAUT MESURÉ QUE CE FICHIER ÉPROUVE ──────────────────────────────
//
//  `RaccordementDeclencheurT10.planifier()` rendait IMMÉDIATEMENT sur une
//  demande concurrente :
//
//      if (_planificationEnCours) {
//        _dernierMotif = MotifNonPlanifie.dejaEnCours;
//        return;                       // ← la demande était PERDUE
//      }
//
//  Sérialiser était correct — deux `replanifier` concurrents armeraient des
//  minuteurs concurrents. Mais la demande elle-même était ABANDONNÉE : une
//  modification du programme reçue PENDANT une planification n'était jamais
//  traitée. Un report d'heure de départ, une course nouvellement connue ou une
//  course retirée signalés dans cette fenêtre n'étaient pris en compte qu'au
//  cycle de rafraîchissement suivant (15 minutes) — ou jamais.
//
//  ── CE QUE CHAQUE CONTRE-ÉPREUVE ÉTABLIT ─────────────────────────────────
//
//    C1  une modification reçue PENDANT une planification est TRAITÉE après
//    C2  un CHANGEMENT D'HEURE reçu pendant une planification est appliqué sur
//        la NOUVELLE cible, sans minuteur dupliqué
//    C3  une NOUVELLE COURSE reçue pendant une planification est armée
//    C4  une COURSE RETIRÉE pendant une planification est désarmée
//    C5  des demandes MULTIPLES sont COALESCÉES (un seul rejeu, pas N)
//    C6  une demande concurrente PENDANT UN RESET ne réactive JAMAIS
//        l'ancienne génération (le rejeu retraverse GARDE-FOU 0)
//    C7  aucun minuteur DUPLIQUÉ, quel que soit le nombre de demandes
//
//  ⚠️ CE QUE CE FICHIER REFUSE DE FAIRE :
//     · il ne modifie AUCUN service de l'IA, aucun poids, aucun critère ;
//     · il n'ajoute aucun délai arbitraire pour « faire passer » : la
//       concurrence est produite par une `ClotureTemporellePronostic`
//       INJECTÉE qui retient ses appels, ce qui rend la planification
//       réellement lente pendant que les demandes arrivent ;
//     · il n'appelle jamais `attendrePlanification()` pour masquer une perte :
//       c'est justement la perte qu'il mesure.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_core/identifiants.dart'
    show cleCourseIdentite;
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/adaptateur_identite_t0.dart'
    show dateIsoDepuisDdmmyyyy;
import 'package:pronostic_hippique/services/backup_service.dart';
import 'package:pronostic_hippique/services/cloture_temporelle_pronostic.dart';
import 'package:pronostic_hippique/services/cote_tracker_service.dart';
import 'package:pronostic_hippique/services/declencheur_temporel_t10.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/lecture_externe_t0.dart'
    show kFenetreVerrouillageT10;
import 'package:pronostic_hippique/services/raccordement_declencheur_t10.dart';

// ═══════════════════════════════════════════════════════════════════════════
//  SOURCE DE PROGRAMME CONTRÔLÉE
// ═══════════════════════════════════════════════════════════════════════════

class _SourceProgramme extends ChangeNotifier {
  List<ZtReunion> _reunions = const <ZtReunion>[];
  int _notifications = 0;

  List<ZtReunion> get reunions => _reunions;
  int get notifications => _notifications;

  void publier(List<ZtReunion> r) {
    _reunions = r;
    _notifications++;
    notifyListeners();
  }
}

// ═══════════════════════════════════════════════════════════════════════════
//  CLÔTURE RETENUE ET CONTRÔLÉE — c'est elle qui rend la concurrence RÉELLE
// ═══════════════════════════════════════════════════════════════════════════

/// Enveloppe la clôture RÉELLE. Chaque appel attend l'ouverture de la porte :
/// tant qu'elle est fermée, la planification est réellement en cours, et les
/// demandes arrivent VRAIMENT pendant ce temps.
///
/// ⚠️ Aucune ligne de production n'est modifiée : c'est le service de clôture
///    qui est substitué, par le point d'injection qui existe déjà
///    (`DeclencheurTemporelT10({cloture})`).
class _ClotureRetenue implements ClotureTemporellePronostic {
  _ClotureRetenue(this._reelle);

  final ClotureTemporellePronostic _reelle;
  final Completer<void> _porte = Completer<void>();

  /// Nombre d'appels RÉELLEMENT entrés dans la clôture (diagnostic).
  int appels = 0;

  void ouvrirLaPorte() {
    if (!_porte.isCompleted) _porte.complete();
  }

  @override
  Future<ResultatCloture> appliquer({
    required List<ZtReunion> reunions,
    required DateTime instant,
  }) async {
    appels++;
    await _porte.future;
    return _reelle.appliquer(reunions: reunions, instant: instant);
  }

  @override
  Future<ResultatCloture> appliquerCourse({
    required ZtCourse course,
    required String dateStrReunion,
    required int reunion,
    required DateTime instant,
  }) async {
    appels++;
    await _porte.future;
    return _reelle.appliquerCourse(
      course: course,
      dateStrReunion: dateStrReunion,
      reunion: reunion,
      instant: instant,
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
//  JEU DE DONNÉES
// ═══════════════════════════════════════════════════════════════════════════

const int kReunion = 4;

String get _dateStr {
  final DateTime n = DateTime.now();
  return '${n.day.toString().padLeft(2, '0')}'
      '${n.month.toString().padLeft(2, '0')}'
      '${n.year}';
}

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

ZtCourse _course({required DateTime depart, required int numCourse}) {
  final String hh = depart.hour.toString().padLeft(2, '0');
  final String mm = depart.minute.toString().padLeft(2, '0');
  final String jour = '${depart.day.toString().padLeft(2, '0')}'
      '${depart.month.toString().padLeft(2, '0')}'
      '${depart.year}';
  return ZtCourse(
    numCourse: numCourse,
    anchor: 'R${kReunion}C$numCourse',
    nom: 'PRIX_AUD4_$numCourse',
    heure: '$hh:$mm',
    distance: '2700',
    prix: '50000',
    type: 'Trot Attelé',
    piste: 'Sable',
    categorie: 'D',
    isQuinte: true,
    pronosticZt: const <int>[1, 2, 3, 4, 5],
    partants: List<ZtPartant>.generate(5, (int i) => _p(i + 1)),
    dateStr: jour,
  );
}

ZtReunion _reunion(List<ZtCourse> courses) => ZtReunion(
      code: 'R$kReunion',
      lieu: 'VINCENNES',
      discipline: 'Trot',
      dateStr: _dateStr,
      courses: courses,
    );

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

    racine = Directory.systemTemp.createTempSync('aud4a01_');
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    final bool ok = await PontElo.instance.ouvrir(racineForcee: racine.path);
    expect(ok, isTrue);
    final DepotSqlite? d = PontElo.instance.depotPourSauvegarde;
    expect(d, isNotNull);
    depot = d!;

    CoteTrackerService.instance.arreter();
    await CoteTrackerService.instance.viderCachePourResetComplet();
    BackupService.cablerCycleDeVieDeclencheurT10();
  });

  tearDown(() async {
    BackupService.cablerCycleDeVieDeclencheurT10();
    CoteTrackerService.instance.arreter();
    await CoteTrackerService.instance.viderCachePourResetComplet();
    await PontElo.instance.fermer();
    if (racine.existsSync()) racine.deleteSync(recursive: true);
  });

  String cleDe(int numCourse) => cleCourseIdentite(
        dateCourse: dateIsoDepuisDdmmyyyy(_dateStr) ?? _dateStr,
        reunion: kReunion,
        course: numCourse,
      );

  /// Raccordement dont la CLÔTURE est RETENUE : la concurrence est réelle.
  ({RaccordementDeclencheurT10 r, _ClotureRetenue cloture}) monter(
    _SourceProgramme source,
  ) {
    final _ClotureRetenue cloture =
        _ClotureRetenue(ClotureTemporellePronostic(depot: depot));
    final DeclencheurTemporelT10 d = DeclencheurTemporelT10(
      depot: depot,
      cloture: cloture,
    );
    final RaccordementDeclencheurT10 r = RaccordementDeclencheurT10(
      depot: depot,
      declencheur: d,
      source: source,
      programme: () => source.reunions,
      resetEnCours: () => false,
    );
    return (r: r, cloture: cloture);
  }

  /// Attend que la planification soit VRAIMENT entrée dans la clôture.
  Future<void> attendreEntreeEnCloture(_ClotureRetenue c) async {
    for (int i = 0; i < 400 && c.appels == 0; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  // ════════════════════════════════════════════════════════════════════
  //  C1 — UNE MODIFICATION REÇUE PENDANT UNE PLANIFICATION EST TRAITÉE
  // ════════════════════════════════════════════════════════════════════
  test('C1 - une demande arrivee PENDANT une planification est bien TRAITEE '
      'apres celle-ci', () async {
    final DateTime maintenant = DateTime.now();
    // Départ DANS 5 min : T−10 est DÉJÀ PASSÉ, donc la clôture est demandée
    // immédiatement et le cycle dure tant que la porte reste fermée.
    final ZtCourse c = _course(
      depart: maintenant.add(const Duration(minutes: 5)),
      numCourse: 1,
    );
    final _SourceProgramme source = _SourceProgramme()
      ..publier(<ZtReunion>[_reunion(<ZtCourse>[c])]);

    final ({RaccordementDeclencheurT10 r, _ClotureRetenue cloture}) m =
        monter(source);
    final RaccordementDeclencheurT10 r = m.r;

    // ★ Le compteur est relevé AVANT l'installation : `nbPlanifications` ne
    //   s'incrémente qu'à la FIN d'un cycle, donc le relever pendant le cycle
    //   retenu le lirait encore à zéro et fausserait l'écart mesuré.
    final int plansAvantInstallation = r.nbPlanifications;

    r.installer();
    await attendreEntreeEnCloture(m.cloture);
    expect(m.cloture.appels, greaterThan(0),
        reason: 'précondition MESURÉE : la planification est réellement en '
            'cours, retenue dans la clôture');
    expect(r.nbPlanifications, plansAvantInstallation,
        reason: 'précondition : le cycle retenu ne s\'est PAS encore achevé');

    // ★ LA DEMANDE ARRIVE MAINTENANT — pendant la planification.
    final Future<void> concurrente =
        r.planifier(origine: 'demande concurrente C1');

    expect(r.demandeEnAttente, isTrue,
        reason: 'la demande concurrente doit être ENREGISTRÉE, pas perdue');

    m.cloture.ouvrirLaPorte();
    await concurrente;

    // ★ LA PREUVE : le travail a eu lieu APRÈS le cycle retenu.
    expect(r.demandeEnAttente, isFalse,
        reason: 'après le rejeu, plus aucune demande en attente');
    expect(r.nbPlanifications, plansAvantInstallation + 2,
        reason: '★ C1 : le cycle retenu + LE REJEU = 2 cycles. Sans le rejeu, '
            'il n\'y en aurait qu\'UN : c\'est exactement la demande perdue '
            'que la correction supprime');
    expect(r.dernierMotif, MotifNonPlanifie.planifie,
        reason: '★ C1 : la demande concurrente a été TRAITÉE, pas abandonnée');
    expect(r.declencheur.nbArmes, lessThanOrEqualTo(1),
        reason: 'aucun minuteur dupliqué');

    r.arreter();
  });

  // ════════════════════════════════════════════════════════════════════
  //  C2 — UN CHANGEMENT D'HEURE REÇU PENDANT UNE PLANIFICATION
  // ════════════════════════════════════════════════════════════════════
  test('C2 - un CHANGEMENT D HEURE recu pendant une planification est applique '
      'sur la NOUVELLE cible, sans minuteur duplique', () async {
    final DateTime maintenant = DateTime.now();
    final ZtCourse cAvant = _course(
      depart: maintenant.add(const Duration(minutes: 5)),
      numCourse: 2,
    );

    final _SourceProgramme source = _SourceProgramme()
      ..publier(<ZtReunion>[_reunion(<ZtCourse>[cAvant])]);

    final ({RaccordementDeclencheurT10 r, _ClotureRetenue cloture}) m =
        monter(source);
    final RaccordementDeclencheurT10 r = m.r;

    r.installer();
    await attendreEntreeEnCloture(m.cloture);
    expect(m.cloture.appels, greaterThan(0),
        reason: 'précondition : un cycle est réellement en cours');

    // ★ LE REPORT ARRIVE PENDANT LE CYCLE : +3 h, donc T−10 devient FUTUR et
    //   un minuteur doit être ARMÉ sur la NOUVELLE cible.
    final DateTime departApres = maintenant.add(const Duration(hours: 3));
    final ZtCourse cApres = _course(depart: departApres, numCourse: 2);
    final String cle = cleDe(2);

    source.publier(<ZtReunion>[_reunion(<ZtCourse>[cApres])]);
    final Future<void> rejeu = r.planifier(origine: 'report concurrent C2');

    expect(r.demandeEnAttente, isTrue, reason: 'le report est coalescé');

    m.cloture.ouvrirLaPorte();
    await rejeu;

    // ★ LA PREUVE : cible NOUVELLE, et UN seul minuteur.
    final DateTime? cible = r.declencheur.cibleArmee(cle);
    expect(cible, isNotNull,
        reason: '★ C2 : un minuteur existe après le report');
    // ⚠️ `heureDepart` est stockée à la MINUTE : la cible T−10 reconstruite
    //    depuis `ZtCourse.heure` n'a pas les sous-secondes de `departApres`.
    //    On compare donc à la seconde — c'est la précision RÉELLE de la
    //    donnée, et prétendre au-delà serait une assertion fausse.
    final DateTime attendu = DateTime(
      departApres.year,
      departApres.month,
      departApres.day,
      departApres.hour,
      departApres.minute,
    ).subtract(kFenetreVerrouillageT10);
    expect(cible!.toUtc().difference(attendu.toUtc()).inSeconds.abs(),
        lessThanOrEqualTo(1),
        reason: '★ C2 : la cible armée est celle du REPORT '
            '(${cible.toUtc()}) et non celle de l\'ancien horaire. Le report '
            'reçu PENDANT la planification a donc bien été traité.');
    expect(r.declencheur.nbArmes, 1,
        reason: '★ C2 : exactement UN minuteur — aucun doublon après report');

    r.arreter();
  });

  // ════════════════════════════════════════════════════════════════════
  //  C3 — UNE NOUVELLE COURSE REÇUE PENDANT UNE PLANIFICATION EST ARMÉE
  // ════════════════════════════════════════════════════════════════════
  test('C3 - une NOUVELLE COURSE recue pendant une planification est ARMEE',
      () async {
    final DateTime maintenant = DateTime.now();
    final ZtCourse c3 = _course(
      depart: maintenant.add(const Duration(minutes: 5)),
      numCourse: 3,
    );

    final _SourceProgramme source = _SourceProgramme()
      ..publier(<ZtReunion>[_reunion(<ZtCourse>[c3])]);

    final ({RaccordementDeclencheurT10 r, _ClotureRetenue cloture}) m =
        monter(source);
    final RaccordementDeclencheurT10 r = m.r;

    r.installer();
    await attendreEntreeEnCloture(m.cloture);
    expect(m.cloture.appels, greaterThan(0),
        reason: 'précondition : un cycle est réellement en cours');

    final String cle4 = cleDe(4);
    expect(r.declencheur.estArme(cle4), isFalse,
        reason: 'précondition : la course 4 n\'existe pas encore');

    // ★ LA COURSE 4 APPARAÎT pendant le cycle, avec un T−10 FUTUR.
    final ZtCourse c4 = _course(
      depart: maintenant.add(const Duration(hours: 4)),
      numCourse: 4,
    );
    source.publier(<ZtReunion>[_reunion(<ZtCourse>[c3, c4])]);
    final Future<void> rejeu = r.planifier(origine: 'course nouvelle C3');

    expect(r.demandeEnAttente, isTrue, reason: 'la nouvelle course est coalescée');

    m.cloture.ouvrirLaPorte();
    await rejeu;

    // ★ LA PREUVE.
    expect(r.declencheur.estArme(cle4), isTrue,
        reason: '★ C3 : la course apparue PENDANT le cycle est désormais ARMÉE');
    expect(r.declencheur.nbArmes, greaterThanOrEqualTo(1));

    r.arreter();
  });

  // ════════════════════════════════════════════════════════════════════
  //  C4 — UNE COURSE RETIRÉE PENDANT UNE PLANIFICATION EST DÉSARMÉE
  // ════════════════════════════════════════════════════════════════════
  test('C4 - une COURSE RETIREE pendant une planification est DESARMEE',
      () async {
    final DateTime maintenant = DateTime.now();
    final ZtCourse c5Tard = _course(
      depart: maintenant.add(const Duration(minutes: 5)),
      numCourse: 5,
    );
    final ZtCourse c6 = _course(
      depart: maintenant.add(const Duration(hours: 6)),
      numCourse: 6,
    );

    final _SourceProgramme source = _SourceProgramme()
      ..publier(<ZtReunion>[_reunion(<ZtCourse>[c5Tard, c6])]);

    final ({RaccordementDeclencheurT10 r, _ClotureRetenue cloture}) m =
        monter(source);
    final RaccordementDeclencheurT10 r = m.r;

    final String cle6 = cleDe(6);

    r.installer();
    await attendreEntreeEnCloture(m.cloture);
    expect(m.cloture.appels, greaterThan(0),
        reason: 'précondition MESURÉE : le cycle est retenu dans la clôture '
            'de la course 5 (son T−10 est déjà passé), donc le programme '
            'courant n\'a encore armé la course 6 à aucun moment');
    // ⚠️ ON N'EXIGE PAS que la course 6 soit armée À CET INSTANT : le cycle
    //    est retenu AVANT d'atteindre son T−10, donc elle ne l'est pas
    //    encore. C'est précisément ce qui rend le retrait observable — s'il
    //    n'est pas traité, la course 6 s'armera APRÈS ce cycle.

    // ★ LA COURSE 6 EST RETIRÉE pendant ce cycle.
    source.publier(<ZtReunion>[_reunion(<ZtCourse>[c5Tard])]);
    final Future<void> rejeu = r.planifier(origine: 'course retiree C4');
    expect(r.demandeEnAttente, isTrue, reason: 'le retrait est coalescé');

    m.cloture.ouvrirLaPorte();
    await rejeu;

    // ★ LA PREUVE.
    expect(r.declencheur.estArme(cle6), isFalse,
        reason: '★ C4 : une course retirée PENDANT le cycle est DÉSARMÉE');

    r.arreter();
  });

  // ════════════════════════════════════════════════════════════════════
  //  C5 — LES DEMANDES MULTIPLES SONT COALESCÉES EN UN SEUL REJEU
  // ════════════════════════════════════════════════════════════════════
  test('C5 - des demandes MULTIPLES pendant un meme cycle sont COALESCEES en '
      'UN seul rejeu', () async {
    final DateTime maintenant = DateTime.now();
    final ZtCourse c = _course(
      depart: maintenant.add(const Duration(minutes: 5)),
      numCourse: 7,
    );
    final _SourceProgramme source = _SourceProgramme()
      ..publier(<ZtReunion>[_reunion(<ZtCourse>[c])]);

    final ({RaccordementDeclencheurT10 r, _ClotureRetenue cloture}) m =
        monter(source);
    final RaccordementDeclencheurT10 r = m.r;

    // ★ Relevé AVANT l'installation : `nbPlanifications` ne s'incrémente
    //   qu'à la FIN d'un cycle, donc le lire pendant le cycle retenu le
    //   lirait encore à zéro et gonflerait l'écart mesuré d'une unité.
    final int plansAvant = r.nbPlanifications;

    r.installer();
    await attendreEntreeEnCloture(m.cloture);
    expect(m.cloture.appels, greaterThan(0),
        reason: 'précondition : un cycle est réellement en cours');
    expect(r.nbPlanifications, plansAvant,
        reason: 'précondition : le cycle retenu ne s\'est pas encore achevé');

    // ★ CINQ demandes concurrentes, plus deux notifications.
    final List<Future<void>> attentes = <Future<void>>[
      r.planifier(origine: 'multiple 1'),
      r.planifier(origine: 'multiple 2'),
      r.planifier(origine: 'multiple 3'),
      r.planifier(origine: 'multiple 4'),
      r.planifier(origine: 'multiple 5'),
    ];
    source.publier(<ZtReunion>[_reunion(<ZtCourse>[c])]);
    source.publier(<ZtReunion>[_reunion(<ZtCourse>[c])]);

    expect(r.demandeEnAttente, isTrue);

    m.cloture.ouvrirLaPorte();
    await Future.wait(attentes);

    // ★ LA PREUVE DE COALESCENCE : le cycle retenu + UN SEUL rejeu = 2.
    //   Sept demandes auraient produit 7 cycles si elles n'étaient pas
    //   coalescées ; sept cycles PERDUS auraient produit 1.
    expect(r.nbPlanifications - plansAvant, 2,
        reason: '★ C5 : 5 demandes + 2 notifications = UN seul rejeu, donc '
            '2 cycles en tout (le retenu + le rejeu) — ni 7, ni 1');
    expect(r.declencheur.nbArmes, lessThanOrEqualTo(1),
        reason: '★ C5 : et aucun minuteur dupliqué');

    r.arreter();
  });

  // ════════════════════════════════════════════════════════════════════
  //  C6 — PENDANT UN RESET, LE REJEU NE RÉACTIVE PAS L'ANCIENNE GÉNÉRATION
  // ════════════════════════════════════════════════════════════════════
  test('C6 - une demande concurrente pendant un RESET ne reactive JAMAIS '
      'l ancienne generation (le rejeu retraverse GARDE-FOU 0)', () async {
    final DateTime maintenant = DateTime.now();
    final ZtCourse c = _course(
      depart: maintenant.add(const Duration(minutes: 5)),
      numCourse: 8,
    );
    final _SourceProgramme source = _SourceProgramme()
      ..publier(<ZtReunion>[_reunion(<ZtCourse>[c])]);

    final ({RaccordementDeclencheurT10 r, _ClotureRetenue cloture}) m =
        monter(source);
    final RaccordementDeclencheurT10 r = m.r;

    r.installer();
    await attendreEntreeEnCloture(m.cloture);
    expect(m.cloture.appels, greaterThan(0),
        reason: 'précondition : un cycle est réellement en cours');

    // ★ UNE DEMANDE CONCURRENTE est coalescée…
    final Future<void> concurrente = r.planifier(origine: 'concurrente C6');
    expect(r.demandeEnAttente, isTrue,
        reason: 'la demande est bien dans la file de rejeu');

    // … puis un RESET ferme la porte. La clôture étant RÉELLEMENT retenue,
    //   `clotureEnCours` est vrai : l'attente bornée EXPIRE et le signale.
    //   C'est le comportement correct — et c'est ce que R12 démontre côté
    //   `BackupService` (reset REFUSÉ, rien d'effacé).
    final bool degage = await r.suspendrePourReset(
      delaiAttente: const Duration(milliseconds: 100),
    );
    expect(degage, isFalse,
        reason: '★ MESURÉ : la clôture est encore ENGAGÉE au-delà du délai — '
            'l\'attente bornée expire et le dit, au lieu de prétendre que '
            'l\'isolation est garantie');
    expect(r.clotureEnCours, isTrue,
        reason: 'la clôture est bien encore en cours à cet instant');
    // ⚠️ ET LA PORTE EST FERMÉE MALGRÉ TOUT : c'est ce qui importe ici. Une
    //   attente expirée n'autorise aucune planification.
    expect(r.suspenduPourReset, isTrue,
        reason: 'une attente expirée ne rouvre JAMAIS la porte');

    // On libère enfin l'ancien cycle : le rejeu va s'exécuter.
    m.cloture.ouvrirLaPorte();
    await concurrente;

    // ★ LA PREUVE : le rejeu a été REFUSÉ par GARDE-FOU 0.
    expect(r.declencheur.nbArmes, 0,
        reason: '★ C6 : le rejeu ne doit armer AUCUN minuteur pendant un reset');
    expect(r.suspenduPourReset, isTrue,
        reason: '★ C6 : le rejeu ne lève PAS la porte du reset');
    expect(r.dernierMotif, MotifNonPlanifie.resetEnCours,
        reason: '★ C6 : le rejeu a été refusé pour le motif EXACT du reset');
    expect(r.demandeEnAttente, isFalse,
        reason: 'la file de rejeu est vidée : aucune demande ne survit au cycle');

    r.arreter();
  });

  // ════════════════════════════════════════════════════════════════════
  //  C7 — AUCUN MINUTEUR DUPLIQUÉ SOUS UN FLOT DE DEMANDES
  // ════════════════════════════════════════════════════════════════════
  test('C7 - sous un flot de demandes, jamais plus d UN minuteur par course',
      () async {
    final DateTime maintenant = DateTime.now();
    final ZtCourse c = _course(
      depart: maintenant.add(const Duration(hours: 2)),
      numCourse: 9,
    );
    final _SourceProgramme source = _SourceProgramme()
      ..publier(<ZtReunion>[_reunion(<ZtCourse>[c])]);

    final ({RaccordementDeclencheurT10 r, _ClotureRetenue cloture}) m =
        monter(source);
    final RaccordementDeclencheurT10 r = m.r;

    r.installer();
    await r.attendrePlanification();
    expect(r.declencheur.nbArmes, 1, reason: 'précondition : 1 minuteur');

    // ★ 20 notifications d'affilée, sans attendre entre elles.
    for (int i = 0; i < 20; i++) {
      source.publier(<ZtReunion>[_reunion(<ZtCourse>[c])]);
    }
    await r.attendrePlanification();

    // ★ LA PREUVE : toujours UN seul minuteur pour cette course.
    expect(r.declencheur.nbArmes, 1,
        reason: '★ C7 : aucun doublon, quel que soit le nombre de demandes');
    expect(r.declencheur.estArme(cleDe(9)), isTrue);

    r.arreter();
  });
}
