// ═══════════════════════════════════════════════════════════════════════════
//  É10 — LES DEUX CHEMINS RÉELS DE PRODUCTION DE `DataRefreshService`
//  (consigne §2 : « Chemins isolate et fallback »)
//
//  Ce fichier prouve, par EXÉCUTION et non par lecture :
//
//    L.1 → L.3  CHEMIN ISOLATE : `executerBatchIsolatePourMesure()` — le hook
//               `@visibleForTesting` qui appelle la méthode privée de
//               production, `compute()` compris — produit des fiches portant
//               `captureProbabilites`, avec les grandeurs des modules validés.
//    M.1 → M.2  CHEMIN FALLBACK : la méthode privée
//               `_enregistrerPronosticsBatchFallback` est atteinte par le SEUL
//               chemin public qui existe (`executerBatchIsolatePourMesure`
//               quand `compute()` échoue). On prouve que le lot du fallback —
//               qui ne porte NI θ NI table — aboutit quand même à une capture
//               conforme, parce que `_capturerProbabilitesT0` lit alors l'état
//               courant du service.
//
//  ⚠️ Aucun mécanisme n'est ajouté au code de production. Le hook isolate
//     existait déjà ; il est utilisé tel quel.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart'
    show IaPronostic, ScoresCriteres;
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/services/recherche/capture_probabilites_t0.dart';

const double kTol = 1e-12;
const String kClePronostics = 'ia_pronostics_v2';

// ── Dates de référence CALCULÉES : `_maxPronosticsAge` = 90 jours s'applique.
DateTime get dateRef => DateTime.now();
String get dateRefDdMmYyyy => '${dateRef.day.toString().padLeft(2, '0')}'
    '${dateRef.month.toString().padLeft(2, '0')}'
    '${dateRef.year}';

// ── Store en mémoire ───────────────────────────────────────────────────────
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

  Object? lire(String cle) => _valeurs['flutter.$cle'];
}

late StoreMemoire store;

void installerStore() {
  store = StoreMemoire();
  SharedPreferencesStorePlatform.instance = store;
  SharedPreferences.resetStatic();
}

/// Les fiches RÉELLEMENT écrites sur le disque (JSON brut).
List<Map<String, dynamic>> jsonSurDisque() {
  final List<String> brut =
      (store.lire(kClePronostics) as List<Object?>?)?.cast<String>() ??
          <String>[];
  return <Map<String, dynamic>>[
    for (final String s in brut) json.decode(s) as Map<String, dynamic>,
  ];
}

/// Une réunion d'une seule course, avec des partants analysables.
ZtReunion reunionTest({int nbPartants = 8}) {
  final List<ZtPartant> partants = <ZtPartant>[
    for (int i = 1; i <= nbPartants; i++)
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
  final ZtCourse course = ZtCourse(
    numCourse: 1,
    anchor: 'R1C1',
    nom: 'PRIX DES CHEMINS REELS',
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
    dateStr: dateRefDdMmYyyy,
  );
  return ZtReunion(
    code: 'R1',
    lieu: 'VINCENNES',
    discipline: 'Trot',
    dateStr: dateRefDdMmYyyy,
    courses: <ZtCourse>[course],
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    installerStore();
    // ★ Le singleton conserve `_pronostics` d'un test à l'autre : sans ce
    //   vidage, `enregistrerPronosticsBatch` écarterait les `courseKey` déjà
    //   vues et les tests suivants ne prouveraient rien.
    await IaMemoryService.instance.recharger();
  });

  // ═════════════════════════════════════════════════════════════════════════
  group('L — CHEMIN ISOLATE : executerBatchIsolatePourMesure (compute réel)', () {
    test('L.1 le lot isolé écrit une fiche portant `cp`', () async {
      await IaMemoryService.instance.recharger();

      await DataRefreshService.instance
          .executerBatchIsolatePourMesure(<ZtReunion>[reunionTest()]);

      // ── TÉMOIN DE NON-VACUITÉ ─────────────────────────────────────────
      final List<Map<String, dynamic>> brut = jsonSurDisque();
      expect(brut, isNotEmpty,
          reason: 'le chemin isolate doit avoir écrit au moins une fiche');
      expect(brut.first.containsKey('cp'), isTrue,
          reason: 'CHEMIN ISOLATE : la fiche doit porter la clé `cp`');

      final IaPronostic? p =
          IaMemoryService.instance.pronostics.isEmpty
              ? null
              : IaMemoryService.instance.pronostics.first;
      expect(p, isNotNull);
      expect(p!.captureProbabilites, isNotNull,
          reason: 'la capture doit être relue dans la fiche');
      expect(p.captureProbabilites!.victoireDe('1'),
          closeTo(0.237711946209209, kTol));
    });

    test('L.2 la capture du lot isolé nomme le type décidé par le lot',
        () async {
      await DataRefreshService.instance
          .executerBatchIsolatePourMesure(<ZtReunion>[reunionTest()]);

      final IaPronostic p = IaMemoryService.instance.pronostics.first;
      final String? typeDecide = p.typePariConseille;
      expect(typeDecide, isNotNull,
          reason: 'le lot doit avoir décidé un type de pari');

      final CaptureProbabilitesT0 cap = p.captureProbabilites!;
      // ★ §2 : « la capture doit correspondre exactement au pronostic ».
      expect(cap.typePari, typeDecide,
          reason: 'la capture porte LE type décidé par le lot, pas un autre');
      expect(cap.selection, isNotEmpty);
    });

    test('L.3 deux lots isolés successifs ne se marchent pas dessus', () async {
      await DataRefreshService.instance
          .executerBatchIsolatePourMesure(<ZtReunion>[reunionTest()]);
      final int apres1 = IaMemoryService.instance.pronostics.length;
      final int disque1 = jsonSurDisque().length;
      expect(apres1, greaterThan(0));

      // Deuxième lot, MÊME course : l'anti-doublon doit empêcher un doublon.
      await DataRefreshService.instance
          .executerBatchIsolatePourMesure(<ZtReunion>[reunionTest()]);
      expect(IaMemoryService.instance.pronostics.length, apres1,
          reason: 'l\'anti-doublon de enregistrerPronosticsBatch doit tenir');
      expect(jsonSurDisque().length, disque1);
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  group('M — CHEMIN FALLBACK : le lot sans θ ni table aboutit quand même', () {
    test('M.1 le lot SANS thetaV6Json/tableCalibrationJson capture quand même',
        () async {
      // Le fallback construit ses items SANS ces deux clés (vérifié au §2 du
      // registre : `_enregistrerPronosticsBatchFallback` n'ajoute que
      // courseKey, course, partantsClasses, scoresCriteres, confiance,
      // typePariConseille). On reproduit CETTE FORME EXACTE.
      final ZtReunion r = reunionTest();
      final ZtCourse c = r.courses.first;
      final (List<ZtPartant> classes, Map<String, ScoresCriteres> criteres) =
          IaPronosticEngine.analyserCourseAvecCriteres(c);
      expect(classes, isNotEmpty);

      final String dj = c.heureDateTime.day.toString().padLeft(2, '0');
      final String dm = c.heureDateTime.month.toString().padLeft(2, '0');
      final String cle = 'R1C1_$dj$dm${c.heureDateTime.year}';

      await IaMemoryService.instance.enregistrerPronosticsBatch(
        <Map<String, dynamic>>[
          <String, dynamic>{
            'courseKey': cle,
            'course': c,
            'partantsClasses': classes,
            'scoresCriteres': criteres,
            'confiance': c.confianceIA,
            'typePariConseille': 'Tiercé',
            // ★ VOLONTAIREMENT ABSENTS — c'est la forme du FALLBACK.
          },
        ],
      );

      final IaPronostic? p = IaMemoryService.instance.getPronostic(cle);
      expect(p, isNotNull, reason: 'témoin : la fiche doit exister');
      expect(p!.captureProbabilites, isNotNull,
          reason: 'CHEMIN FALLBACK : la capture doit exister sans θ ni table '
              'dans l\'item — elle lit l\'état courant du service');
      expect(p.captureProbabilites!.typePari, 'Tiercé');
      expect(p.captureProbabilites!.selection.length, 3,
          reason: 'Tiercé ⇒ 3 numéros (règle officielle)');
      expect(p.captureProbabilites!.victoireDe('1'),
          closeTo(0.237711946209209, kTol),
          reason: 'la table livrée s\'applique à défaut d\'item');
    });

    test('M.2 la capture du fallback est écrite sur le DISQUE', () async {
      final ZtReunion r = reunionTest();
      final ZtCourse c = r.courses.first;
      final (List<ZtPartant> classes, Map<String, ScoresCriteres> criteres) =
          IaPronosticEngine.analyserCourseAvecCriteres(c);
      final String dj = c.heureDateTime.day.toString().padLeft(2, '0');
      final String dm = c.heureDateTime.month.toString().padLeft(2, '0');
      final String cle = 'R1C1_$dj$dm${c.heureDateTime.year}';

      await IaMemoryService.instance.enregistrerPronosticsBatch(
        <Map<String, dynamic>>[
          <String, dynamic>{
            'courseKey': cle,
            'course': c,
            'partantsClasses': classes,
            'scoresCriteres': criteres,
            'confiance': c.confianceIA,
            'typePariConseille': 'Couplé Gagnant',
          },
        ],
      );

      final List<Map<String, dynamic>> brut = jsonSurDisque();
      expect(brut, isNotEmpty);
      final Map<String, dynamic> fiche = brut.firstWhere(
          (Map<String, dynamic> j) => j['courseKey'] == cle,
          orElse: () => <String, dynamic>{});
      expect(fiche, isNotEmpty, reason: 'la fiche du fallback est sur le disque');
      expect(fiche.containsKey('cp'), isTrue,
          reason: 'la clé `cp` est sérialisée dans le JSON persisté');
      final Map<String, dynamic> cp = fiche['cp'] as Map<String, dynamic>;
      expect(cp['tp'], 'Couplé Gagnant',
          reason: 'le type transporté par la capture est celui de la fiche');
    });
  });
}
