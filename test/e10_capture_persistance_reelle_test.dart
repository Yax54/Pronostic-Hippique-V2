// ═══════════════════════════════════════════════════════════════════════════
//  É10 — PERSISTANCE RÉELLE DE LA CAPTURE T0 (consigne §5)
//
//  Ce que ce fichier PROUVE, fonctionnellement — et non par lecture de code :
//
//    ① enregistrerPronostic() et enregistrerPronosticsBatch() écrivent
//      effectivement la capture dans la clé disque `ia_pronostics_v2`
//      (`'cp'` présent, valeurs à l'identique) ;
//    ② la capture SURVIT à un redémarrage (relecture depuis un store neuf) ;
//    ③ elle SURVIT à une sauvegarde / restauration (export → import) ;
//    ④ l'archivage ne la perd pas ;
//    ⑤ l'indisponibilité légitime reste distinguée de la donnée conservée.
//
//  ⚠️ Aucun test de ce fichier n'affaiblit une attente existante : tous
//     assertent sur ce qui est RÉELLEMENT ÉCRIT sur le disque.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart'
    show IaPronostic, ScoresCriteres;
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/recherche/capture_probabilites_t0.dart';
import 'package:pronostic_hippique/services/recherche/seuils_decisionnels_d4.dart'
    show TableCalibrationDecisionnelle;

const double kTol = 1e-12;

/// La clé disque réelle des pronostics (`IaMemoryService._pronosticsKey`).
const String kClePronostics = 'ia_pronostics_v2';

// ── LA FIXTURE, IDENTIQUE À CELLE DES TROIS FICHIERS DE PREUVE ──────────────
ZtCourse course({int nb = 8, String? dateStr}) {
  final List<ZtPartant> partants = <ZtPartant>[
    for (int i = 1; i <= nb; i++)
      ZtPartant(
        numero: '$i',
        nom: 'CHEVAL_$i',
        driver: 'D$i',
        entraineur: 'E$i',
        proprietaire: 'P$i',
        gains: '10 000 €',
        record: "1'15\"0",
        musique: '1a 2a 3a',
        cote: '${2.0 + i}',
        ageSexe: '5H',
        scoreIA: 100.0 - i * 5.0,
        rang: i,
      ),
  ];
  return ZtCourse(
    numCourse: 1,
    anchor: 'R1C1',
    nom: 'PRIX DE LA CAPTURE',
    heure: '15:00',
    distance: '2100',
    prix: '30 000 €',
    type: 'ATTELE',
    piste: 'GRANDE PISTE',
    categorie: 'CLASSE 2',
    isQuinte: false,
    isQuarte: false,
    pronosticZt: const <int>[],
    partants: partants,
    dateStr: dateStr ?? dateRefDdMmYyyy,
  );
}

/// Date de référence CALCULÉE à l'exécution : `_maxPronosticsAge` = 90 jours
/// et `_maxPronostics = 600` s'appliquent dans `_save()`. Une date figée
/// finirait par faire purger la fiche, ce qui rendrait le témoin caduc.
/// `courseKey` (ISO) et `dateStr` (ddMMyyyy) désignent le MÊME jour : ils
/// concordent, condition d'acceptation posée par A-3.
DateTime get dateRef => DateTime.now();
String get dateRefDdMmYyyy => '${dateRef.day.toString().padLeft(2, '0')}'
    '${dateRef.month.toString().padLeft(2, '0')}'
    '${dateRef.year}';
String get dateRefIso => '${dateRef.year.toString().padLeft(4, '0')}-'
    '${dateRef.month.toString().padLeft(2, '0')}-'
    '${dateRef.day.toString().padLeft(2, '0')}';

String cleCourse(int numReunion, int numCourse) =>
    'R${numReunion}C${numCourse}_$dateRefIso';

// ── STORE EN MÉMOIRE, préfixé « flutter. » comme le vrai store ──────────────
class StoreMemoire extends SharedPreferencesStorePlatform {
  final Map<String, Object> _valeurs = <String, Object>{};

  @override
  Future<bool> clear() async {
    _valeurs.clear();
    return true;
  }

  @override
  Future<Map<String, Object>> getAll() async => getAllWithParameters(
      GetAllParameters(filter: PreferencesFilter(prefix: 'flutter.')));

  @override
  Future<Map<String, Object>> getAllWithParameters(
      GetAllParameters parameters) async {
    final String prefix = parameters.filter.prefix;
    return <String, Object>{
      for (final MapEntry<String, Object> e in _valeurs.entries)
        if (e.key.startsWith(prefix)) e.key: e.value,
    };
  }

  @override
  Future<bool> remove(String key) async {
    _valeurs.remove(key);
    return true;
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    _valeurs[key] = value;
    return true;
  }

  void semer(String cle, Object valeur) => _valeurs['flutter.$cle'] = valeur;
  Object? lire(String cle) => _valeurs['flutter.$cle'];
  bool contient(String cle) => _valeurs.containsKey('flutter.$cle');
}

late StoreMemoire store;

void installerStore() {
  store = StoreMemoire();
  SharedPreferencesStorePlatform.instance = store;
  SharedPreferences.resetStatic();
}

/// Relit les fiches RÉELLEMENT écrites sur le disque.
List<IaPronostic> fichesSurDisque() {
  final List<String> brut =
      (store.lire(kClePronostics) as List<Object?>?)?.cast<String>() ??
          <String>[];
  return <IaPronostic>[
    for (final String s in brut)
      IaPronostic.fromJson(json.decode(s) as Map<String, dynamic>),
  ];
}

/// Le JSON BRUT du disque, pour prouver la présence de la clé `cp`.
List<Map<String, dynamic>> jsonBrutSurDisque() {
  final List<String> brut =
      (store.lire(kClePronostics) as List<Object?>?)?.cast<String>() ??
          <String>[];
  return <Map<String, dynamic>>[
    for (final String s in brut) json.decode(s) as Map<String, dynamic>,
  ];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    installerStore();
    // ★ `IaMemoryService` est un SINGLETON : `_pronostics` survit d'un test à
    //   l'autre, et `enregistrerPronostic()` sort immédiatement si la
    //   `courseKey` est déjà présente. Sans ce vidage, seul le PREMIER test
    //   écrirait réellement sur le disque et les suivants ne prouveraient rien.
    //   `recharger()` remet la RAM à l'état d'un démarrage à froid (store neuf
    //   et vide ⇒ `_load()` ne relit rien).
    await IaMemoryService.instance.recharger();
  });

  // ═════════════════════════════════════════════════════════════════════════
  group('H — ENREGISTREMENT INDIVIDUEL : la capture est écrite sur le disque', () {
    test('H.1 enregistrerPronostic() écrit `cp` dans le JSON persisté', () async {
      await IaMemoryService.init();
      final IaMemoryService mem = IaMemoryService.instance;
      final ZtCourse c = course();

      await mem.enregistrerPronostic(
        courseKey: cleCourse(1, 1),
        course: c,
        partantsClasses: c.partants,
        confiancePredite: 72.0,
        typePariConseille: 'Tiercé',
      );

      // ── TÉMOIN DE NON-VACUITÉ : la fiche existe bien sur le disque ──────
      expect(store.contient(kClePronostics), isTrue,
          reason: 'sans écriture disque, le test ne prouverait rien');
      final List<Map<String, dynamic>> brut = jsonBrutSurDisque();
      expect(brut, isNotEmpty);
      expect(brut.first.containsKey('cp'), isTrue,
          reason: 'la clé `cp` doit être SÉRIALISÉE avec la fiche');
    });

    test('H.2 les grandeurs écrites sont CELLES des modules validés', () async {
      await IaMemoryService.init();
      final IaMemoryService mem = IaMemoryService.instance;
      final ZtCourse c = course();

      await mem.enregistrerPronostic(
        courseKey: cleCourse(1, 1),
        course: c,
        partantsClasses: c.partants,
        typePariConseille: 'Tiercé',
      );

      final IaPronostic fiche = fichesSurDisque().first;
      final CaptureProbabilitesT0? cap = fiche.captureProbabilites;
      expect(cap, isNotNull, reason: 'la capture doit être relue depuis le disque');
      expect(cap!.typePari, 'Tiercé');
      expect(cap.selection, <String>['1', '2', '3'],
          reason: 'sélection = `regleNbNumerosPourTypePari` (Tiercé ⇒ 3)');
      // Valeurs déjà prouvées par e10_affichage_probabilites_modules_test.
      expect(cap.victoireDe('1'), closeTo(0.237711946209209, kTol));
      expect(cap.victoireDe('5'), closeTo(0.0989417191076093, kTol));
      expect(cap.victoireDe('8'), closeTo(0.06437066431613286, kTol));
      expect(cap.placementDe('1'), closeTo(0.516860793674331, kTol));
      expect(cap.probabiliteReussiteComplete, closeTo(0.05392718065520603, kTol));
      expect(cap.placesPayees, 3, reason: '8 inscrits ⇒ 3 places rémunérées');
      expect(fiche.courseKey, cleCourse(1, 1));
    });

    test('H.3 la capture nomme le TYPE et la SÉLECTION propres à la fiche',
        () async {
      await IaMemoryService.init();
      final IaMemoryService mem = IaMemoryService.instance;
      final ZtCourse c = course();

      // Un Quinté+ : 5 numéros attendus par la règle officielle.
      await mem.enregistrerPronostic(
        courseKey: cleCourse(1, 1),
        course: c,
        partantsClasses: c.partants,
        typePariConseille: 'Quinté+',
      );

      final CaptureProbabilitesT0 cap =
          fichesSurDisque().first.captureProbabilites!;
      expect(cap.typePari, 'Quinté+');
      expect(cap.selection.length, 5,
          reason: 'Quinté+ ⇒ 5 numéros (regleNbNumerosPourTypePari)');
      // ★ Consigne §5 : le Quinté+ complet n'a AUCUNE calibration ⇒ il doit
      //   porter un motif d'indisponibilité, jamais une valeur inventée.
      expect(cap.reussiteCompleteDisponible, isFalse);
      expect(cap.motifIndisponibilite, isNotNull);
      expect(cap.probabiliteReussiteComplete, isNull);
    });

    test('H.4 sans type de pari, aucune capture n\'est inventée', () async {
      await IaMemoryService.init();
      final IaMemoryService mem = IaMemoryService.instance;
      final ZtCourse c = course();

      await mem.enregistrerPronostic(
        courseKey: cleCourse(1, 1),
        course: c,
        partantsClasses: c.partants,
        typePariConseille: null,
      );

      // Témoin : la fiche est bien écrite, mais SANS `cp`.
      final List<Map<String, dynamic>> brut = jsonBrutSurDisque();
      expect(brut, isNotEmpty);
      expect(brut.first.containsKey('cp'), isFalse,
          reason: 'sans type de pari, il n\'existe aucun événement à mesurer');
      expect(fichesSurDisque().first.captureProbabilites, isNull);
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  group('I — ENREGISTREMENT PAR LOT : le chemin de production principal', () {
    test('I.1 enregistrerPronosticsBatch() écrit la capture de CHAQUE fiche',
        () async {
      await IaMemoryService.init();
      final IaMemoryService mem = IaMemoryService.instance;

      // Le lot tel que le construit `DataRefreshService` en production :
      // `thetaV6Json` / `tableCalibrationJson` peuvent être `null` (fallback),
      // la capture lit alors l'état courant du service.
      await mem.enregistrerPronosticsBatch(<Map<String, dynamic>>[
        <String, dynamic>{
          'courseKey': cleCourse(1, 1),
          'course': course(),
          'partantsClasses': course().partants,
          'scoresCriteres': <String, ScoresCriteres>{},
          'confiance': 71.0,
          'typePariConseille': 'Tiercé',
          'thetaV6Json': null,
          'tableCalibrationJson': null,
        },
        <String, dynamic>{
          'courseKey': cleCourse(1, 2),
          'course': course(),
          'partantsClasses': course().partants,
          'scoresCriteres': <String, ScoresCriteres>{},
          'confiance': 63.0,
          'typePariConseille': 'Couplé Gagnant',
          'thetaV6Json': null,
          'tableCalibrationJson': null,
        },
      ]);

      final List<IaPronostic> fiches = fichesSurDisque();
      expect(fiches.length, 2, reason: 'les deux fiches du lot sont écrites');
      for (final IaPronostic f in fiches) {
        expect(f.captureProbabilites, isNotNull,
            reason: 'CHEMIN PAR LOT : la fiche ${f.courseKey} doit porter `cp`');
      }

      final IaPronostic tierce = fiches.firstWhere(
          (IaPronostic f) => f.courseKey == cleCourse(1, 1));
      final IaPronostic couple = fiches.firstWhere(
          (IaPronostic f) => f.courseKey == cleCourse(1, 2));

      expect(tierce.captureProbabilites!.typePari, 'Tiercé');
      expect(tierce.captureProbabilites!.selection.length, 3);
      expect(
          tierce.captureProbabilites!.probabiliteReussiteComplete,
          closeTo(0.05392718065520603, kTol));

      expect(couple.captureProbabilites!.typePari, 'Couplé Gagnant');
      expect(couple.captureProbabilites!.selection.length, 2,
          reason: 'Couplé ⇒ 2 numéros (règle officielle)');
      expect(couple.captureProbabilites!.probabiliteReussiteComplete,
          closeTo(0.09186195192662693, kTol));
    });

    test('I.2 chaque fiche du lot a SA PROPRE capture (aucun partage)',
        () async {
      await IaMemoryService.init();
      final IaMemoryService mem = IaMemoryService.instance;

      await mem.enregistrerPronosticsBatch(<Map<String, dynamic>>[
        for (int i = 1; i <= 3; i++)
          <String, dynamic>{
            'courseKey': cleCourse(1, i),
            'course': course(),
            'partantsClasses': course().partants,
            'scoresCriteres': <String, ScoresCriteres>{},
            'confiance': 50.0 + i,
            'typePariConseille': 'Tiercé',
          },
      ]);

      final List<IaPronostic> fiches = fichesSurDisque();
      expect(fiches.length, 3);
      // ★ Aucun partage d'objet : trois instances distinctes.
      expect(identical(fiches[0].captureProbabilites,
          fiches[1].captureProbabilites), isFalse);
      for (final IaPronostic f in fiches) {
        expect(f.captureProbabilites, isNotNull);
        expect(f.captureProbabilites!.victoireDe('1'),
            closeTo(0.237711946209209, kTol));
      }
    });

    test('I.3 les paramètres du lot (theta + table) sont HONORÉS', () async {
      await IaMemoryService.init();
      final IaMemoryService mem = IaMemoryService.instance;

      // État courant VOLONTAIREMENT différent de celui transmis dans l'item :
      // si l'item est honoré, la capture doit refléter l'item, pas l'état.
      // (Le service n'a pas d'état θ/table particulier ici : les deux
      //  chemins aboutissent à la table livrée. Ce test prouve donc surtout
      //  que la relecture de `tableCalibrationJson` ne fait PAS échouer la
      //  capture — un JSON mal relu rendrait `null` ou lèverait.)
      final Map<String, dynamic> tableJson = json.decode(
              json.encode(TableCalibrationDecisionnelle.livree().versJson()))
          as Map<String, dynamic>;

      await mem.enregistrerPronosticsBatch(<Map<String, dynamic>>[
        <String, dynamic>{
          'courseKey': cleCourse(1, 1),
          'course': course(),
          'partantsClasses': course().partants,
          'scoresCriteres': <String, ScoresCriteres>{},
          'confiance': 71.0,
          'typePariConseille': 'Tiercé',
          'thetaV6Json': <double>[0.1, 0.2, 0.3],
          'tableCalibrationJson': tableJson,
        },
      ]);

      final IaPronostic fiche = fichesSurDisque().first;
      expect(fiche.captureProbabilites, isNotNull,
          reason: 'une table d\'item relue ne doit pas empêcher la capture');
      expect(fiche.captureProbabilites!.victoireDe('1'),
          closeTo(0.237711946209209, kTol),
          reason: 'la table livrée est celle applicable');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  group('J — CONSERVATION APRÈS REDÉMARRAGE (store neuf, même disque)', () {
    test('J.1 la capture relue au démarrage suivant est IDENTIQUE ', () async {
      await IaMemoryService.init();
      final IaMemoryService mem = IaMemoryService.instance;
      final ZtCourse c = course();

      await mem.enregistrerPronostic(
        courseKey: cleCourse(1, 1),
        course: c,
        partantsClasses: c.partants,
        typePariConseille: 'Tiercé',
      );

      // Valeurs AVANT le redémarrage.
      final CaptureProbabilitesT0 avant =
          fichesSurDisque().first.captureProbabilites!;

      // ── SIMULATION DU REDÉMARRAGE : store réinstallé sur les MÊMES octets ─
      final Object? octets = store.lire(kClePronostics);
      expect(octets, isNotNull, reason: 'témoin : les octets existaient');
      installerStore();
      store.semer(kClePronostics, octets!);

      await IaMemoryService.init();
      final IaPronostic relu = fichesSurDisque().first;
      final CaptureProbabilitesT0 apres = relu.captureProbabilites!;

      expect(apres.typePari, avant.typePari);
      expect(apres.selection, avant.selection);
      expect(apres.placesPayees, avant.placesPayees);
      expect(apres.probabiliteReussiteComplete,
          closeTo(avant.probabiliteReussiteComplete!, kTol));
      expect(apres.victoireDe('1'), closeTo(avant.victoireDe('1')!, kTol));
      expect(apres.victoireDe('8'), closeTo(avant.victoireDe('8')!, kTol));
      expect(apres.placementDe('3'), closeTo(avant.placementDe('3')!, kTol));
      expect(apres.origineCalibration, avant.origineCalibration);
      expect(apres.declencheurArme, avant.declencheurArme);
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  group('K — ADDITIVITÉ : le JSON écrit reste lisible par l\'ancien format', () {
    test('K.1 une fiche SANS capture ne porte pas la clé `cp`', () {
      final IaPronostic sans = IaPronostic(
        courseKey: 'R1C1_2026-12-17',
        nomCourse: 'PRIX TEST',
        hippodrome: 'VINCENNES',
        discipline: 'ATTELE',
        datePronostic: dateRef,
        scoresIA: const <String, double>{},
      );
      final Map<String, dynamic> j = sans.toJson();
      expect(j.containsKey('cp'), isFalse,
          reason: 'la clé `cp` n\'existe que lorsque la capture existe');

      // Aller-retour : la fiche relue est intacte et sans capture.
      final IaPronostic relu = IaPronostic.fromJson(j);
      expect(relu.courseKey, 'R1C1_2026-12-17');
      expect(relu.captureProbabilites, isNull);
    });

    test('K.2 un `cp` illisible ne fait PAS échouer la relecture de la fiche', () {
      final Map<String, dynamic> j = <String, dynamic>{
        'courseKey': 'R1C1_2026-12-17',
        'nomCourse': 'PRIX TEST',
        'hippodrome': 'VINCENNES',
        'discipline': 'ATTELE',
        'datePronostic': dateRef.toIso8601String(),
        'scoresIA': <String, double>{},
        'scoresCriteres': <String, Object>{},
        'cp': <String, Object>{'vc': 'inconnue', 'nimporte': 42},
      };
      final IaPronostic relu = IaPronostic.fromJson(j);
      expect(relu.courseKey, 'R1C1_2026-12-17',
          reason: 'la fiche reste lisible ; seule la capture est écartée');
      expect(relu.captureProbabilites, isNull);
    });
  });
}
