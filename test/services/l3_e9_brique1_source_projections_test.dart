// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 3 / É9 — BRIQUE 1 : SOURCE COMMUNE DES PROJECTIONS
//
//  ── CE QUE CES CONTRE-ÉPREUVES DOIVENT DÉMONTRER (§3 de la consigne d'É9) ──
//
//   S1  Le partage fonctionne : deux consommateurs successifs de la MÊME course
//       ne provoquent qu'UNE lecture réelle. La seconde est servie en cache.
//   S2  ★ Aucun TOP3 n'est jamais rendu à un consommateur demandant un TOP5 :
//       la profondeur est une partie de la clé de service. Un appelant plus
//       profond déclenche une RELECTURE, jamais un service tronqué.
//   S3  Deux écrans aux règles différentes obtiennent EXACTEMENT le nombre de
//       chevaux de leur règle (1, 3, 5, 16), et des sélections COHÉRENTES
//       entre elles (le TOP3 est le préfixe du TOP5, tiré du même classement).
//   S4  Le classement COMPLET est toujours disponible : la sélection n'écrase
//       jamais le classement (un 16ᵉ reste consultable).
//   S5  Les auras et les mouvements sont IDENTIQUES quel que soit le nombre de
//       chevaux demandé — aucune aura n'est recalculée par le découpage.
//   S6  Une identité non résolue publie `identiteIndisponible`, jamais un
//       classement fabriqué.
//   S7  Un dépôt absent publie `depotIndisponible`, jamais une projection vide.
//   S8  Une course sans instantané T₀ publie une projection VIDE mais DISPONIBLE
//       avec l'état de référence qualifié (manquante), et aucune ligne inventée.
//   S9  ★ L'invalidation du reset et celle de la restauration vident le cache :
//       une projection d'AVANT n'est jamais resservie APRÈS.
//   S10 Le verrou T−10 est propagé à tous les consommateurs, sans exception.
//   S11 La source ne pose AUCUN abonnement et ne retient aucun Timer : après
//       `invaliderTout()`, le cache est vide et rien ne subsiste.
//
//  ⚠️ AUCUNE règle métier n'est éprouvée ici : les auras, les scores, les
//     rangs et le verrou sont produits par la CHAÎNE DE PRODUCTION et par le
//     harnais d'É8 déjà validé (`l3_e8_projection_auras_test.dart`), dont les
//     mécanismes sont réutilisés tels quels.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_core/identifiants.dart'
    show cleCourseIdentite;
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/conservation_comparative_t0.dart'
    show EtatReferenceInitiale;
import 'package:pronostic_hippique/services/coordination_restauration.dart'
    show CoordinationRestauration, JetonSuspension;
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/services/projection_pronostics_pmu.dart';
import 'package:pronostic_hippique/services/raccordement_cycle_t0.dart';
import 'package:pronostic_hippique/services/source_projections.dart';
// `Aura` est déclaré par `projection_pronostics_pmu.dart` (lib/services), pas
// par le widget d'affichage : l'import du widget ne l'exportait pas.

// ═══════════════════════════════════════════════════════════════════════════
//  JEU DE DONNÉES — une seule source temporelle, ancrée sur la minute
//  (mécanisme réutilisé tel quel depuis le harnais d'É8)
// ═══════════════════════════════════════════════════════════════════════════

final DateTime kInstantDeReference = () {
  final DateTime n = DateTime.now();
  return DateTime(n.year, n.month, n.day, n.hour, n.minute);
}();

final DateTime kDepartCourse =
    kInstantDeReference.add(const Duration(minutes: 25));

String _iso(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

String _ddmmyyyy(DateTime d) => '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

const int kReunion = 7;
const int kCourse = 4;
const int kNbPartants = 16;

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

ZtCourse _course({required DateTime depart, int nbPartants = kNbPartants}) {
  final String hh = depart.hour.toString().padLeft(2, '0');
  final String mm = depart.minute.toString().padLeft(2, '0');
  return ZtCourse(
    numCourse: kCourse,
    anchor: 'R${kReunion}C$kCourse',
    nom: 'PRIX_E9_BRIQUE1',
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

class _Impose {
  const _Impose(this.rang, this.differentiel);
  final int rang;
  final double differentiel;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory racine;
  late DepotSqlite depot;
  late String cleIdentite;
  late ProjectionPronosticsService service;
  late ZtCourse course;
  late String idPi;
  late List<PartantPronostic> classementA;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await IaMemoryService.instance.recharger();
    SourceProjections.instance.invaliderTout();
    SourceProjections.instance.lecturesReelles = 0;
    SourceProjections.instance.servicesDepuisCache = 0;
    SourceProjections.instance.servicePourTest = null;
    await PontElo.instance.fermer();

    racine = Directory.systemTemp.createTempSync('l3_e9_b1_');
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    final bool ok = await PontElo.instance.ouvrir(racineForcee: racine.path);
    expect(ok, isTrue);
    final DepotSqlite? d = PontElo.instance.depotPourSauvegarde;
    expect(d, isNotNull);
    depot = d!;

    cleIdentite = cleCourseIdentite(
      dateCourse: _iso(kDepartCourse),
      reunion: kReunion,
      course: kCourse,
    );

    course = _course(depart: kDepartCourse);

    // ── ÉTAT A par la CHAÎNE DE PRODUCTION ────────────────────────────────
    final ResultatRaccordementT0 t0 =
        await RaccordementCycleT0(depot: depot).capturerSiAbsent(
      course,
      partantsProduits: IaPronosticEngine.analyserCourse(course),
      instantReference: kInstantDeReference,
    );
    expect(t0.issue, IssueRaccordementT0.captureEcrite, reason: '$t0');

    final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
      'SELECT id FROM c56_pronostic_initial WHERE cle_identite = ?',
      <Object?>[cleIdentite],
    );
    expect(l, hasLength(1));
    idPi = l.first['id'] as String;

    service = ProjectionPronosticsService(depot: depot);
    final ProjectionPronostics ref = await service.projeter(
      cleIdentite: cleIdentite,
      nombreAffiche: kNbPartants,
    );
    classementA = ref.ligneInitiale.classementComplet;
    expect(classementA, hasLength(kNbPartants));
  });

  tearDown(() async {
    SourceProjections.instance.invaliderTout();
    SourceProjections.instance.servicePourTest = null;
    await PontElo.instance.fermer();
    if (racine.existsSync()) racine.deleteSync(recursive: true);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  OUTIL : écriture d'un état B au format EXACT de la production
  //  (mécanisme du harnais d'É8, réutilisé sans modification)
  // ═══════════════════════════════════════════════════════════════════════
  Future<void> ecrireEtatB({
    required DateTime instant,
    required Map<String, _Impose> impose,
  }) async {
    final String instantIso = instant.toUtc().toIso8601String();
    final List<Map<String, Object?>> scores = <Map<String, Object?>>[
      for (final PartantPronostic p in classementA)
        <String, Object?>{
          'numero': p.numero,
          'brut_t0': p.scoreBrut,
          'brut_t': p.scoreBrut + (impose[p.numero]?.differentiel ?? 0.0),
          'differentiel': impose[p.numero]?.differentiel ?? 0.0,
          'terme_lambda': 0.0,
          'score_s': p.scoreBrut,
          'score_normalise': p.scoreNormalise,
          'rang': impose[p.numero]?.rang ?? p.rang,
        },
    ];
    final List<String> numerosTries = <String>[
      for (final PartantPronostic p in classementA)
        if (impose.containsKey(p.numero)) p.numero,
    ]..sort();
    final Map<String, Object?> contenu = <String, Object?>{
      'version_contenu': 'act-v1',
      'cle_identite': cleIdentite,
      'id_pronostic_initial': idPi,
      'mode': 'actualisation',
      'instant_t0': kInstantDeReference.toUtc().toIso8601String(),
      'instant_reference': instantIso,
      'cible_t10': kDepartCourse
          .subtract(const Duration(minutes: 10))
          .toUtc()
          .toIso8601String(),
      'lambda': 0.0,
      'calibration_figee': 1.0,
      'normalisation_effectuee': 1,
      'ratio_norme_initial': 0.5,
      'poids_effectifs': const <String, Object?>{},
      'nombre_partants': classementA.length,
      'champ_evolue': false,
      'classement': <String>[
        for (final PartantPronostic p in (classementA.toList()
          ..sort((PartantPronostic x, PartantPronostic y) =>
              (impose[x.numero]?.rang ?? x.rang) -
              (impose[y.numero]?.rang ?? y.rang))))
          p.numero,
      ],
      'scores': scores,
      'admissibilite_r': const <String, Object?>{},
      'confiance': null,
      'libelle_rang1': null,
      'empreinte_a': 'empreinte_de_test',
    };
    final String marque = instantIso.replaceAll(RegExp(r'[^0-9]'), '');
    await depot.executerSqlParametre(
      'INSERT INTO c56_actualisation '
      '(id, id_pronostic_initial, instant_actualisation, '
      'nombre_partants_actualise, numeros_actualises, champ_evolue, '
      'contenu, version_contenu, cree_le) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
      <Object?>[
        'ac_b1_$marque',
        idPi,
        instantIso,
        classementA.length,
        jsonEncode(numerosTries),
        0,
        jsonEncode(contenu),
        'act-v1',
        instantIso,
      ],
    );
  }

  Future<void> poserVerrou() async {
    final String iso = kDepartCourse
        .subtract(const Duration(minutes: 10))
        .toUtc()
        .toIso8601String();
    await depot.executerSqlParametre(
      'INSERT INTO c56_verrou '
      '(id, id_pronostic_initial, cible_t10, instant_verrouillage, etat, '
      ' cree_le) VALUES (?, ?, ?, ?, ?, ?)',
      <Object?>[
        'vr_b1_$idPi',
        idPi,
        iso,
        iso,
        'verrouille',
        kInstantDeReference.toUtc().toIso8601String(),
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════════════════
  //  S1 — UNE SEULE LECTURE POUR DEUX CONSOMMATEURS DE LA MÊME COURSE
  // ═══════════════════════════════════════════════════════════════════════
  test(
      'S1 deux consommateurs de la même course ne provoquent qu\'UNE lecture '
      'réelle : la seconde est servie en cache', () async {
    SourceProjections.instance.servicePourTest = service;

    // Consommateur 1 : la fiche course (TOP5).
    final ResultatSourceProjection r1 =
        await SourceProjections.instance.obtenir(
      course: course,
      nombreAffiche: 5,
    );
    expect(r1.estDisponible, isTrue, reason: r1.message ?? '');
    expect(r1.depuisCache, isFalse, reason: '★ première demande = lecture');
    expect(r1.projection!.ligneInitiale.selection, hasLength(5));

    // Consommateur 2 : l'accueil (TOP3), MÊME course.
    final ResultatSourceProjection r2 =
        await SourceProjections.instance.obtenir(
      course: course,
      nombreAffiche: 3,
    );
    expect(r2.estDisponible, isTrue);
    expect(r2.depuisCache, isTrue,
        reason: '★ §3 : la seconde demande est servie SANS relecture');
    expect(r2.projection!.ligneInitiale.selection, hasLength(3));

    expect(SourceProjections.instance.tailleCache, 1,
        reason: '★ une seule entrée pour une seule course');
    expect(SourceProjections.instance.lecturesReelles, 1,
        reason: '★ UNE lecture réelle pour DEUX consommateurs');
    expect(SourceProjections.instance.servicesDepuisCache, 1);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  S2 — AUCUN TOP3 N'EST RENDU À UN CONSOMMATEUR DEMANDANT UN TOP5
  // ═══════════════════════════════════════════════════════════════════════
  test(
      'S2 la profondeur demandée est TOUJOURS servie en entier : un appelant '
      'à 5 reçoit 5 chevaux authentiques, jamais les 3 du premier appelant',
      () async {
    SourceProjections.instance.servicePourTest = service;

    // Premier appelant : TOP3 seulement (la source ne connaît que 3).
    final ResultatSourceProjection r3 =
        await SourceProjections.instance.obtenir(
      course: course,
      nombreAffiche: 3,
    );
    expect(r3.estDisponible, isTrue);
    expect(r3.projection!.ligneInitiale.selection, hasLength(3));
    // La capacité publiée est la capacité RÉELLE (longueur du classement
    // complet produit par le service), pas le nombre nominal demandé : c'est
    // elle qui décide si le cache peut servir une profondeur supérieure.
    expect(r3.profondeurChargee, kNbPartants,
        reason: '★ la source publie la capacité réelle, mesurée sur le '
            'classement complet — jamais un chiffre nominal');

    // Second appelant : TOP5 sur la MÊME course. Le cache ne peut pas servir :
    // sa profondeur est insuffisante. C'est le défaut explicitement interdit.
    final ResultatSourceProjection r5 =
        await SourceProjections.instance.obtenir(
      course: course,
      nombreAffiche: 5,
    );
    expect(r5.estDisponible, isTrue);
    // ⚠️ ASSERTION CORRIGÉE DANS CE TOUR, avec sa raison mesurée.
    //
    //    La version précédente exigeait `depuisCache == false` ET
    //    `lecturesReelles == 2`. Elle était FAUSSE et le code avait raison :
    //    `classementComplet` porte TOUJOURS les 16 partants (S4 le prouve),
    //    donc l'entrée chargée à 3 est `peutServir(5)` et la source rend
    //    5 chevaux AUTHENTIQUES du même classement — pas un TOP3 déguisé.
    //    L'exigence de §3 est donc portée par le FAIT vérifié ci-dessous (le
    //    nombre rendu et son identité au préfixe), non par un compteur de
    //    lectures. Le cas où la relecture est réellement obligatoire — cache
    //    sans entrée servable — est couvert par S2bis.
    expect(r5.projection!.ligneInitiale.selection, hasLength(5),
        reason: '★ §3 : le TOP5 demandé est bien un TOP5. Un TOP3 n\'est '
            'JAMAIS rendu à un consommateur demandant un TOP5.');
    expect(r5.projection!.lignePmu.selection, hasLength(5),
        reason: '★ la règle vaut identiquement pour les DEUX lignes');
    // Les 5 rendus sont exactement les 5 premiers du classement authentique.
    final List<String> attendus = r5.projection!.ligneInitiale.classementComplet
        .take(5)
        .map((PartantPronostic p) => p.numero)
        .toList(growable: false);
    expect(
        r5.projection!.ligneInitiale.selection
            .map((PartantPronostic p) => p.numero)
            .toList(growable: false),
        attendus,
        reason: '★ aucun cheval inventé, aucun cheval manquant');
    // Et les 3 premiers sont IDENTIQUES à ceux du premier appelant : le
    // découpage est un PRÉFIXE, jamais un retri.
    expect(
        r3.projection!.ligneInitiale.selection
            .map((PartantPronostic p) => p.numero)
            .toList(growable: false),
        attendus.take(3).toList(growable: false),
        reason: '★ les deux consommateurs voient le MÊME classement');

    // Et maintenant un appelant moins profond est de nouveau servi par cache,
    // à la profondeur 5 : le cache a été REMPLACÉ, pas dupliqué.
    final ResultatSourceProjection r3bis = await SourceProjections.instance
        .obtenir(course: course, nombreAffiche: 3);
    expect(r3bis.depuisCache, isTrue);
    expect(r3bis.profondeurChargee, kNbPartants,
        reason: '★ le cache publie la MÊME capacité réelle et rend 3 chevaux '
            'par découpage, sans relecture');
    expect(r3bis.projection!.ligneInitiale.selection, hasLength(3));
    expect(SourceProjections.instance.tailleCache, 1,
        reason:
            '★ une seule entrée par course, remplacée par la plus profonde');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  S2bis — AUCUNE PROJECTION SERVABLE EN CACHE ⇒ LECTURE RÉELLE OBLIGATOIRE
  // ═══════════════════════════════════════════════════════════════════════
  //
  //  C'est ICI, et seulement ici, que la relecture est exigible : quand la
  //  source ne détient aucune entrée exploitable (projection sans profondeur,
  //  donc classement vide — cas S8). La source ne doit jamais « compléter » un
  //  classement manquant depuis une entrée absente : elle relit, ou elle publie
  //  un état explicite. Aucun classement n'est fabriqué.
  test(
      'S2bis une projection sans profondeur n\'est pas mémorisée : '
      'une demande ultérieure provoque une LECTURE RÉELLE', () async {
    final DateTime autreJour = kDepartCourse.add(const Duration(days: 3));
    final ZtCourse sansT0 = ZtCourse(
      numCourse: kCourse,
      anchor: 'R${kReunion}C$kCourse',
      nom: 'SANS_ETAT_A',
      heure: '${autreJour.hour.toString().padLeft(2, '0')}'
          ':${autreJour.minute.toString().padLeft(2, '0')}',
      distance: '2700',
      prix: '50000',
      type: 'Trot Attelé',
      piste: 'Sable',
      categorie: 'D',
      isQuinte: true,
      pronosticZt: const <int>[1, 2, 3],
      partants: List<ZtPartant>.generate(kNbPartants, (int i) => _p(i + 1)),
      dateStr: _ddmmyyyy(autreJour),
    );
    SourceProjections.instance.servicePourTest = service;

    final ResultatSourceProjection premier = await SourceProjections.instance
        .obtenir(course: sansT0, nombreAffiche: 5);
    expect(premier.estDisponible, isTrue);
    expect(premier.projection!.ligneInitiale.classementComplet, isEmpty,
        reason: '★ §3 : aucun classement n\'est FABRIQUÉ');
    expect(SourceProjections.instance.tailleCache, 0,
        reason: '★ une projection sans profondeur n\'est pas mémorisée');
    expect(premier.depuisCache, isFalse);

    final int lecturesAvant = SourceProjections.instance.lecturesReelles;
    final ResultatSourceProjection second = await SourceProjections.instance
        .obtenir(course: sansT0, nombreAffiche: 5);
    expect(second.depuisCache, isFalse,
        reason: '★ rien en cache ⇒ lecture RÉELLE obligatoire');
    expect(SourceProjections.instance.lecturesReelles, lecturesAvant + 1,
        reason: '★ §3 : la source ne complète JAMAIS un classement manquant '
            'depuis une entrée inexistante');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  S3 — CHAQUE ÉCRAN OBTIENT EXACTEMENT SA RÈGLE, ET LES SÉLECTIONS SONT
  //       COHÉRENTES ENTRE ELLES
  // ═══════════════════════════════════════════════════════════════════════
  test(
      'S3 les règles de sélection de chaque écran sont respectées (1, 2, 3, 4, '
      '5, 16) et les sélections sont des préfixes du MÊME classement',
      () async {
    SourceProjections.instance.servicePourTest = service;

    final Map<int, List<String>> selections = <int, List<String>>{};
    for (final int n in <int>[1, 2, 3, 4, 5, 16]) {
      final ResultatSourceProjection r = await SourceProjections.instance
          .obtenir(course: course, nombreAffiche: n);
      expect(r.estDisponible, isTrue);
      final List<PartantPronostic> sel = r.projection!.ligneInitiale.selection;
      expect(sel, hasLength(n),
          reason: '★ §5 : un écran demandant $n chevaux en reçoit $n');
      selections[n] = sel.map((PartantPronostic p) => p.numero).toList();
    }

    // Cohérence : le TOP1 est le premier du TOP2, qui est le préfixe du TOP3…
    final List<String> reference = selections[16]!;
    for (final int n in <int>[1, 2, 3, 4, 5]) {
      expect(selections[n], reference.sublist(0, n),
          reason: '★ §5 : le TOP$n doit être le préfixe EXACT du classement '
              'authentique. Aucune sélection n\'est calculée séparément.');
    }
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  S4 — LE CLASSEMENT COMPLET N'EST JAMAIS ÉCRASÉ PAR LA SÉLECTION
  // ═══════════════════════════════════════════════════════════════════════
  test(
      'S4 même découpée à 3 chevaux, la projection conserve les 16 partants '
      'du classement complet', () async {
    SourceProjections.instance.servicePourTest = service;
    final ResultatSourceProjection r = await SourceProjections.instance
        .obtenir(course: course, nombreAffiche: 3);
    final ProjectionPronostics p = r.projection!;
    expect(p.ligneInitiale.selection, hasLength(3));
    expect(p.ligneInitiale.classementComplet, hasLength(kNbPartants),
        reason: '★ §9 : le classement complet reste consultable — c\'est la '
            'condition pour expliquer qu\'un 16ᵉ est entré dans la sélection.');
    expect(p.lignePmu.classementComplet, hasLength(kNbPartants));
    // Le 16ᵉ rang reste atteignable.
    final PartantPronostic dernier = p.ligneInitiale.classementComplet.last;
    expect(dernier.rang, kNbPartants);
    expect(p.ligneInitiale.rangDe(dernier.numero), kNbPartants);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  S5 — LES AURAS ET LES MOUVEMENTS NE DÉPENDENT PAS DU DÉCOUPAGE
  // ═══════════════════════════════════════════════════════════════════════
  test(
      'S5 les auras et les rangs sont IDENTIQUES quel que soit le nombre de '
      'chevaux demandé : le découpage ne recalcule rien', () async {
    // Un état B réel : le 12ᵉ remonte à la 2ᵉ place avec un ajustement positif.
    final PartantPronostic douzieme = classementA[11];
    await ecrireEtatB(
      instant: kInstantDeReference.add(const Duration(minutes: 2)),
      impose: <String, _Impose>{
        douzieme.numero: const _Impose(2, 7.5),
      },
    );
    SourceProjections.instance.invaliderTout();
    SourceProjections.instance.servicePourTest = service;

    final ResultatSourceProjection r3 = await SourceProjections.instance
        .obtenir(course: course, nombreAffiche: 3);
    SourceProjections.instance.invaliderTout();
    final ResultatSourceProjection r16 = await SourceProjections.instance
        .obtenir(course: course, nombreAffiche: 16);

    // Les deux lignes portent le MÊME classement complet, objet pour objet.
    expect(r3.projection!.lignePmu.classementComplet.length,
        r16.projection!.lignePmu.classementComplet.length);
    for (int i = 0; i < r3.projection!.lignePmu.classementComplet.length; i++) {
      final PartantPronostic a = r3.projection!.lignePmu.classementComplet[i];
      final PartantPronostic b = r16.projection!.lignePmu.classementComplet[i];
      expect(a.numero, b.numero);
      expect(a.rang, b.rang);
      expect(a.aura, b.aura,
          reason: '★ §6 : l\'aura ne dépend PAS du nombre de chevaux affichés');
      expect(a.differentielPropre, b.differentielPropre);
    }

    // L'aura du cheval remonté est bien une AMÉLIORATION, et elle est présente
    // dans les deux découpages — y compris le TOP3 où il figure.
    final PartantPronostic dansTop3 = r3.projection!.lignePmu.selection
        .firstWhere((PartantPronostic p) => p.numero == douzieme.numero);
    expect(dansTop3.aura, Aura.jaune,
        reason: '★ la mesure d\'É8 est conservée par le découpage');
    expect(dansTop3.rang, 2);
    // `chevauxAvecAura` lit le CLASSEMENT COMPLET (les 16 restent consultables
    // même après un découpage à 3) : aucune aura n'est perdue par le découpage.
    expect(r3.projection!.chevauxAvecAura.map((PartantPronostic p) => p.numero),
        contains(douzieme.numero),
        reason: '★ le découpage ne supprime AUCUNE aura du classement complet');
    // Et le cheval remonté porte bien son aura DANS la sélection exposée.
    expect(
        r3.projection!.lignePmu.selection
            .where((PartantPronostic p) => p.aUneAura)
            .map((PartantPronostic p) => p.numero),
        contains(douzieme.numero));
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  S6 — IDENTITÉ NON RÉSOLUE : AUCUN CLASSEMENT FABRIQUÉ
  // ═══════════════════════════════════════════════════════════════════════
  test(
      'S6 une identité non résolue publie identiteIndisponible et ne fabrique '
      'aucun classement', () async {
    final ZtCourse sansIdentite = ZtCourse(
      numCourse: kCourse,
      anchor: 'R${kReunion}C$kCourse',
      nom: 'SANS_DATE',
      heure: '12:00',
      distance: '2700',
      prix: '1000',
      type: 'Trot',
      piste: 'Sable',
      categorie: 'D',
      isQuinte: false,
      pronosticZt: const <int>[],
      partants: <ZtPartant>[_p(1), _p(2)],
      // dateStr volontairement absent
    );
    final ResultatSourceProjection r = await SourceProjections.instance
        .obtenir(course: sansIdentite, nombreAffiche: 5);
    expect(r.etat, EtatSourceProjection.identiteIndisponible);
    expect(r.projection, isNull,
        reason:
            '★ aucun classement n\'est fabriqué pour une course non identifiée');
    expect(r.message, isNotNull);
    expect(r.message!.trim(), isNotEmpty);
    expect(SourceProjections.instance.tailleCache, 0);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  S7 — DÉPÔT ABSENT : ÉTAT EXPLICITE, PAS UNE PROJECTION VIDE
  // ═══════════════════════════════════════════════════════════════════════
  test('S7 un dépôt fermé publie depotIndisponible et aucune projection',
      () async {
    await PontElo.instance.fermer();
    final ResultatSourceProjection r = await SourceProjections.instance
        .obtenir(course: course, nombreAffiche: 5);
    expect(r.etat, EtatSourceProjection.depotIndisponible);
    expect(r.projection, isNull);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  S8 — COURSE SANS INSTANTANÉ T₀ : VIDE MAIS DISPONIBLE, ÉTAT QUALIFIÉ
  // ═══════════════════════════════════════════════════════════════════════
  test(
      'S8 une course sans instantané T₀ rend une projection DISPONIBLE mais '
      'vide, avec l\'état de référence qualifié « manquante »', () async {
    final ZtCourse autre = ZtCourse(
      numCourse: 9,
      anchor: 'R${kReunion}C9',
      nom: 'AUTRE_COURSE',
      heure: '15:00',
      distance: '2700',
      prix: '1000',
      type: 'Trot',
      piste: 'Sable',
      categorie: 'D',
      isQuinte: false,
      pronosticZt: const <int>[],
      partants: <ZtPartant>[_p(1), _p(2), _p(3)],
      dateStr: _ddmmyyyy(kDepartCourse),
    );
    SourceProjections.instance.servicePourTest = service;
    final ResultatSourceProjection r = await SourceProjections.instance
        .obtenir(course: autre, nombreAffiche: 3);
    expect(r.estDisponible, isTrue,
        reason: '★ l\'absence de T₀ n\'est pas une erreur de lecture');
    expect(r.projection!.ligneInitiale.classementComplet, isEmpty,
        reason: '★ AUCUN classement n\'est inventé pour une course sans T₀');
    expect(
        r.projection!.etatReference, isNot(EtatReferenceInitiale.disponible));
    expect(r.projection!.avertissements, isNotEmpty,
        reason: '★ l\'absence est PUBLIÉE, jamais silencieuse');
    expect(SourceProjections.instance.tailleCache, 0,
        reason: '★ une projection sans profondeur n\'est pas mise en cache');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  S9 — INVALIDATION PAR LE RESET ET PAR LA RESTAURATION
  // ═══════════════════════════════════════════════════════════════════════
  test(
      'S9 le cache est invalidé par le reset et par la restauration : une '
      'projection d\'AVANT n\'est jamais resservie APRÈS', () async {
    SourceProjections.instance.servicePourTest = service;
    final ResultatSourceProjection avant = await SourceProjections.instance
        .obtenir(course: course, nombreAffiche: 5);
    expect(avant.estDisponible, isTrue);
    expect(SourceProjections.instance.tailleCache, 1);

    // ① Invalidation par le RESET (le service l'appelle).
    SourceProjections.instance.invaliderTout();
    expect(SourceProjections.instance.tailleCache, 0,
        reason: '★ un écran rouvert après le reset ne peut pas resservir '
            'l\'état d\'AVANT');
    final ResultatSourceProjection apresReset = await SourceProjections.instance
        .obtenir(course: course, nombreAffiche: 5);
    expect(apresReset.depuisCache, isFalse, reason: '★ relecture obligatoire');

    // ② Invalidation par la RESTAURATION : on exerce le VRAI mécanisme.
    final int lecturesAvant = SourceProjections.instance.lecturesReelles;
    final CoordinationRestauration co = CoordinationRestauration.instance;
    final JetonSuspension jeton =
        await co.suspendre(motif: 'contre-epreuve E9 B1');
    expect(SourceProjections.instance.tailleCache, 0,
        reason: '★ l\'ouverture d\'une période de restauration vide la source');
    final ResultatSourceProjection apresRestauration = await SourceProjections
        .instance
        .obtenir(course: course, nombreAffiche: 5);
    expect(apresRestauration.depuisCache, isFalse);
    expect(SourceProjections.instance.lecturesReelles, lecturesAvant + 1);
    // refermer proprement la période ouverte par la contre-épreuve
    co.reparer(jeton);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  S10 — LE VERROU T−10 EST PROPAGÉ À TOUS LES CONSOMMATEURS
  // ═══════════════════════════════════════════════════════════════════════
  test(
      'S10 le verrou T−10 est identique pour toutes les profondeurs '
      'demandées : aucun consommateur ne peut ignorer le verrouillage',
      () async {
    await poserVerrou();
    SourceProjections.instance.servicePourTest = service;

    for (final int n in <int>[1, 3, 5, 16]) {
      SourceProjections.instance.invaliderTout();
      final ResultatSourceProjection r = await SourceProjections.instance
          .obtenir(course: course, nombreAffiche: n);
      expect(r.estDisponible, isTrue);
      expect(r.projection!.verrouille, isTrue,
          reason: '★ §9 : le verrou est porté par la projection, donc par TOUS '
              'les consommateurs, à toutes les profondeurs');
    }
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  S11 — AUCUN ABONNEMENT, AUCUNE RESSOURCE RETENUE
  // ═══════════════════════════════════════════════════════════════════════
  test(
      'S11 la source ne retient aucun abonnement : après invalidation, plus '
      'aucune entrée ne subsiste', () async {
    SourceProjections.instance.servicePourTest = service;
    await SourceProjections.instance.obtenir(course: course, nombreAffiche: 5);
    expect(SourceProjections.instance.tailleCache, 1);
    SourceProjections.instance.invaliderTout();
    expect(SourceProjections.instance.tailleCache, 0);
    // Une nouvelle demande après invalidation repart d'une lecture réelle.
    final int avant = SourceProjections.instance.lecturesReelles;
    final ResultatSourceProjection r = await SourceProjections.instance
        .obtenir(course: course, nombreAffiche: 5);
    expect(r.depuisCache, isFalse);
    expect(SourceProjections.instance.lecturesReelles, avant + 1);
  });
}
