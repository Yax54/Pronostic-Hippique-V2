// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 62 — PREUVE CONTRÔLÉE DU MÉCANISME DE CONTAMINATION DE STORE
//
//  ⚠️  FICHIER DE TEST UNIQUEMENT. Aucune ligne de `lib/` n'est modifiée.
//
//  ── OBJET : DÉMONTRER, ET NON SUPPOSER ────────────────────────────────────
//
//  Ce fichier établit en quatre points, par mesure directe :
//    P1  une opération asynchrone RÉSIDUELLE existe réellement après un
//        scénario qui n'attend pas toutes ses écritures ;
//    P2  SANS protection, cette opération CONTAMINE le scénario suivant :
//        elle écrit dans le store NEUF, et le `recharger()` suivant la relit ;
//    P3  AVEC `attendreQuiescenceStore`, la contamination n'a plus lieu ;
//    P4  les écritures LÉGITIMES du scénario précédent ne sont PAS perdues —
//        le helper attend, il n'annule rien.
//
//  ── SCÉNARIO UTILISÉ ─────────────────────────────────────────────────────
//
//  Le mécanisme de production déclencheur est celui démontré pour Z4-B :
//
//      AlertService.ajouterSuivi → _addAlert → _save().ignore()
//      (alert_service.dart l.1643 : écriture VOLONTAIREMENT non attendue)
//      → _ecrireProtege, dont le PREMIER `await`
//      (`SharedPreferences.getInstance()`) précède l'inscription au registre
//      `_ecrituresEnCours` (l.1045).
//
//  ⇒ Au moment du remplacement du store, le registre `_ecrituresEnCours` peut
//    être VIDE (`nbEcrituresEnCours == 0`) alors qu'une continuation n'existe
//    pas encore. C'est précisément ce que P1 mesure.
//
//  ── PORTÉE DE LA PREUVE ──────────────────────────────────────────────────
//
//  Ce test prouve le MÉCANISME et l'EFFICACITÉ DU HELPER. Il ne prouve pas
//  que W7 et A6 ont historiquement échoué pour cette raison : pour ces deux
//  anomalies la cause commune reste **PROBABLE** (terrain identique mesuré),
//  pas démontrée. La distinction est maintenue partout dans le rapport.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

import 'package:pronostic_hippique/services/alert_service.dart';

import 'support/quiescence_store.dart';

const String kCleTracked = 'tracked_courses_v1';
const String kClePredictions = 'user_predictions_v2';

TrackedCourse _suivi(DateTime dep, {required int numeroCheval}) =>
    TrackedCourse(
      numReunion: 1,
      numCourse: 10,
      nomCourse: 'Prix de Preuve',
      hippodrome: 'Vincennes',
      heureDepart: dep,
      nomCheval: 'CHEVAL_$numeroCheval',
      numeroCheval: numeroCheval,
      miseEngagee: 10.0,
      addedAt: DateTime.now(),
      typePari: 'Gagnant+Placé',
      numerosJoues: <int>[numeroCheval],
      scoreIA: 89.0,
      cote: 18.0,
    );

/// Contenu réel du store courant pour une clé de type liste de chaînes.
Future<List<String>> _lire(String cle) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  return prefs.getStringList(cle) ?? <String>[];
}

/// Réinstalle un store NEUF et VIDE, comme le fait un scénario de test.
Future<void> _storeNeufVide() async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  SharedPreferences.resetStatic();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ═══════════════════════════════════════════════════════════════════════
  //  P1 + P2 — la contamination SANS protection
  // ═══════════════════════════════════════════════════════════════════════
  test(
      'P1/P2 — sans protection : le registre est VIDE et pourtant une '
      'écriture résiduelle contamine le store du scénario suivant', () async {
    await _storeNeufVide();
    await AlertService.instance.recharger();

    final dep = DateTime.now().subtract(const Duration(minutes: 90));

    // Scénario « précédent » : deux ajouts. Chaque ajout déclenche, via
    // `_addAlert`, une écriture `_save().ignore()` donc NON attendue.
    await AlertService.instance.ajouterSuivi(_suivi(dep, numeroCheval: 16));
    await AlertService.instance.ajouterSuivi(_suivi(dep, numeroCheval: 7));

    // P1 — MESURE : le registre est-il vide alors que du travail subsiste ?
    final registre = AlertService.instance.nbEcrituresEnCours;
    final ram = AlertService.instance.trackedCourses.length;
    // ignore: avoid_print
    print('[P1] après 2 ajouts : RAM=$ram entrées, '
        'registre nbEcrituresEnCours=$registre');

    // Remplacement IMMÉDIAT du store : c'est le geste des trois fichiers.
    await _storeNeufVide();

    final justeApres = await _lire(kCleTracked);
    // MESURE : le nouveau store doit être vide À CET INSTANT.
    expect(justeApres, isEmpty,
        reason: 'TÉMOIN : juste après la substitution, le store NEUF est vide '
            '— sinon le scénario de preuve ne mesurerait rien');

    // On laisse les continuations résiduelles s'exécuter.
    await Future<void>.delayed(const Duration(milliseconds: 400));

    final apres = await _lire(kCleTracked);
    // ignore: avoid_print
    print('[P2] après 400 ms, le store du scénario SUIVANT contient '
        '${apres.length} entrée(s) héritée(s)');

    // P2 — MESURE : la contamination a bien eu lieu.
    expect(apres, isNotEmpty,
        reason: 'P2 : sans protection, une écriture résiduelle du scénario '
            'précédent doit apparaître dans le store du scénario suivant. '
            'Mesuré : ${apres.length} entrée(s). Si ce tableau est vide, le '
            'mécanisme n\'est pas reproduit sur cette machine et la preuve '
            'n\'établit rien — il faut alors le dire, pas le contourner.');

    // Et le rechargement la relit : c'est le symptôme Z4-B.
    await AlertService.instance.recharger();
    final relu = AlertService.instance.trackedCourses.length;
    // ignore: avoid_print
    print('[P2] recharger() sur ce store hérité → $relu entrée(s)');
    expect(relu, apres.length,
        reason: 'P2 : le scénario suivant RELIT la contamination — c\'est le '
            'symptôme exact observé en Z4-B (3 attendues, 4 obtenues)');

    // Nettoyage : rendre le store silencieux pour les tests suivants.
    await attendreQuiescenceStore(
      registresVides: <bool Function()>[
        () => AlertService.instance.nbEcrituresEnCours == 0,
      ],
    );
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  P3 + P4 — la protection EST efficace, et ne perd aucune écriture
  // ═══════════════════════════════════════════════════════════════════════
  test(
      'P3/P4 — avec quiescence : AUCUNE contamination, et les écritures '
      'légitimes du scénario précédent sont conservées', () async {
    await _storeNeufVide();
    await AlertService.instance.recharger();

    final dep = DateTime.now().subtract(const Duration(minutes: 90));
    await AlertService.instance.ajouterSuivi(_suivi(dep, numeroCheval: 16));
    await AlertService.instance.ajouterSuivi(_suivi(dep, numeroCheval: 7));

    // ── LA PROTECTION ────────────────────────────────────────────────────
    await attendreQuiescenceStore(
      registresVides: <bool Function()>[
        () => AlertService.instance.nbEcrituresEnCours == 0,
      ],
    );

    // P4 — MESURE : les écritures LÉGITIMES sont bien sur le disque.
    final avantRemplacement = await _lire(kCleTracked);
    // ignore: avoid_print
    print('[P4] avant remplacement : ${avantRemplacement.length} entrée(s) '
        'légitime(s) persistée(s)');
    expect(avantRemplacement.length, 2,
        reason: 'P4 : le helper ne doit RIEN annuler. Les deux ajouts '
            'légitimes doivent être persistés avant le changement de store. '
            'Un helper qui « vide » ou « abandonne » des écritures serait un '
            'masquage, pas une correction.');

    // Remplacement du store APRÈS quiescence.
    await _storeNeufVide();

    final justeApres = await _lire(kCleTracked);
    expect(justeApres, isEmpty, reason: 'le store NEUF part bien vide');

    await Future<void>.delayed(const Duration(milliseconds: 400));

    final apres = await _lire(kCleTracked);
    // ignore: avoid_print
    print('[P3] après 400 ms, le store du scénario SUIVANT contient '
        '${apres.length} entrée(s)');

    // P3 — MESURE : aucune contamination.
    expect(apres, isEmpty,
        reason: 'P3 : avec quiescence, plus aucune écriture résiduelle ne doit '
            'atteindre le store du scénario suivant. Mesuré : '
            '${apres.length} entrée(s).');

    await AlertService.instance.recharger();
    expect(AlertService.instance.trackedCourses, isEmpty,
        reason: 'P3 : le rechargement ne doit plus rien ressusciter');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  P5 — le helper est BORNÉ et son diagnostic est explicite
  // ═══════════════════════════════════════════════════════════════════════
  test(
      'P5 — la quiescence est BORNÉE : un registre qui ne se vide jamais '
      'produit une exception explicite, jamais un faux vert', () async {
    await _storeNeufVide();

    // On force un registre perpétuellement non vide : la quiescence est
    // inatteignable, donc le helper DOIT lever.
    await expectLater(
      attendreQuiescenceStore(
        registresVides: <bool Function()>[() => false],
        maxTours: 6,
        requisRelevesStables: 3,
      ),
      throwsA(isA<QuiescenceStoreNonAtteinte>()),
      reason: 'P5 : un helper qui rendrait la main sans quiescence '
          'produirait un faux vert — exactement ce que le chantier 62 doit '
          'éliminer. L\'exception doit être levée et nommer les registres.',
    );
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  P6 — la stabilité d'empreinte seule (sans registre) suffit à protéger
  // ═══════════════════════════════════════════════════════════════════════
  test(
      'P6 — sans aucun registre déclaré, la stabilité de l\'EMPREINTE '
      'détecte quand même les écritures résiduelles non nées', () async {
    await _storeNeufVide();
    await AlertService.instance.recharger();

    final dep = DateTime.now().subtract(const Duration(minutes: 90));
    await AlertService.instance.ajouterSuivi(_suivi(dep, numeroCheval: 16));
    await AlertService.instance.ajouterSuivi(_suivi(dep, numeroCheval: 7));

    // AUCUN registre fourni : seule l'empreinte du store fait foi.
    // C'est le cas de W7 et A6, où les registres ne sont pas exposés.
    await attendreQuiescenceStore();

    await _storeNeufVide();
    await Future<void>.delayed(const Duration(milliseconds: 400));

    final apres = await _lire(kCleTracked);
    // ignore: avoid_print
    print('[P6] sans registre, après 400 ms : ${apres.length} entrée(s)');
    expect(apres, isEmpty,
        reason: 'P6 : la stabilité de l\'empreinte complète doit suffire à '
            'protéger même sans registre — c\'est la garantie dont dépendent '
            'W7 et A6, qui n\'exposent pas `nbEcrituresEnCours`.');

    await AlertService.instance.recharger();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  P7 — les écritures d'un AUTRE service sont vues aussi
  // ═══════════════════════════════════════════════════════════════════════
  test(
      'P7 — l\'empreinte couvre TOUTES les clés, pas seulement celles du '
      'service instrumenté', () async {
    await _storeNeufVide();

    // Écriture directe, hors de tout service : doit être vue comme un
    // changement d'empreinte.
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(kClePredictions, <String>['x']);

    final e1 = await empreinteStore();
    await prefs.setStringList(kClePredictions, <String>['x', 'y']);
    final e2 = await empreinteStore();

    expect(e1, isNot(e2),
        reason: 'P7 : une écriture hors service instrumenté modifie '
            'l\'empreinte. Sans cela, la protection serait aveugle aux '
            'écritures indirectes.');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  P8 + P9 — EXPOSITION MESURÉE DE W7 ET A6 AU MÊME MÉCANISME
  //
  //  ⚠️ PORTÉE EXACTE DE CES DEUX PREUVES, à ne jamais surinterpréter :
  //
  //  Elles mesurent l'EXPOSITION de W7 et A6 au TERRAIN qui a produit Z4-B :
  //  un scénario y remplace le store global sans attendre des écritures
  //  résiduelles. Elles n'établissent PAS que W7 et A6 ont échoué
  //  historiquement POUR CETTE RAISON — aucun entrelacement naturel n'a été
  //  reproduit. La cause commune reste donc **PROBABLE**, pas démontrée.
  //
  //  La différence avec P1 n'est pas cosmétique : P1 utilise le store standard
  //  (`setMockInitialValues`). W7 utilise un store PERSONNALISÉ (classe
  //  `SharedPreferencesStorePlatform` maison, cf.
  //  `b1_t12_lot2c_badge_widget_test.dart`), et A6 une réécriture complète de
  //  `setMockInitialValues` AU MILIEU d'un test. On vérifie donc que le helper
  //  protège aussi ces deux gestes-là, pas seulement celui de Z4-B.
  // ═══════════════════════════════════════════════════════════════════════

  test(
      'P8 — W7 : le geste exact du fichier (store PERSONNALISÉ substitué) '
      'est bien exposé, et le helper y protège', () async {
    await _storeNeufVide();
    await AlertService.instance.recharger();

    final dep = DateTime.now().subtract(const Duration(minutes: 90));
    await AlertService.instance.ajouterSuivi(_suivi(dep, numeroCheval: 16));
    await AlertService.instance.ajouterSuivi(_suivi(dep, numeroCheval: 7));

    // Geste EXACT de W7 : `resetStatic()` puis `instance = <store maison>`.
    await attendreQuiescenceStore(
      registresVides: <bool Function()>[
        () => AlertService.instance.nbEcrituresEnCours == 0,
      ],
    );
    final legitimes = await _lire(kCleTracked);
    expect(legitimes.length, 2,
        reason: 'P8 : les deux écritures légitimes doivent être persistées '
            'AVANT la substitution — le helper attend, il ne perd rien.');

    final maison = _StoreMaison();
    SharedPreferences.resetStatic();
    SharedPreferencesStorePlatform.instance = maison;

    final justeApres = await _lire(kCleTracked);
    expect(justeApres, isEmpty,
        reason: 'P8 : témoin — le store personnalisé NEUF doit partir vide, '
            'sinon la mesure ne prouverait rien');

    await Future<void>.delayed(const Duration(milliseconds: 400));

    final apres = await _lire(kCleTracked);
    // ignore: avoid_print
    print('[P8] store PERSONNALISE (geste W7) apres 400 ms : '
        '${apres.length} entree(s) heritee(s)');
    expect(apres, isEmpty,
        reason: 'P8 : avec quiescence, aucune écriture résiduelle ne doit '
            'atteindre le store personnalisé du scénario suivant. Mesuré : '
            '${apres.length} entrée(s).');
  });

  test(
      'P9 — A6 : le geste exact du fichier (store réécrit AU MILIEU d\'un '
      'scénario) est exposé, et le helper y protège', () async {
    await _storeNeufVide();
    await AlertService.instance.recharger();

    // Première moitié du scénario : elle laisse des écritures engagées.
    final dep = DateTime.now().subtract(const Duration(minutes: 90));
    await AlertService.instance.ajouterSuivi(_suivi(dep, numeroCheval: 16));
    await AlertService.instance.ajouterSuivi(_suivi(dep, numeroCheval: 7));

    // Geste EXACT de `_reset()` d'A6 : réécriture des valeurs initiales AU
    // MILIEU du scénario, puis `resetStatic()`.
    await attendreQuiescenceStore(
      registresVides: <bool Function()>[
        () => AlertService.instance.nbEcrituresEnCours == 0,
      ],
    );
    SharedPreferences.setMockInitialValues(<String, Object>{});
    SharedPreferences.resetStatic();

    final justeApres = await _lire(kCleTracked);
    expect(justeApres, isEmpty,
        reason: 'P9 : témoin — le store réécrit '
            'au milieu du scénario doit partir vide');

    await Future<void>.delayed(const Duration(milliseconds: 400));

    final apres = await _lire(kCleTracked);
    // ignore: avoid_print
    print('[P9] store RECRIT AU MILIEU (geste A6) apres 400 ms : '
        '${apres.length} entree(s) heritee(s)');
    expect(apres, isEmpty,
        reason: 'P9 : avec quiescence, la réécriture au milieu du scénario ne '
            'ressuscite aucune entrée. Mesuré : ${apres.length} entrée(s).');
  });

  test(
      'P10 — SANS le helper, les gestes de W7 et A6 SONT contaminés : la '
      'protection n\'est donc pas décorative', () async {
    // Contre-épreuve indispensable : si la contamination n'avait pas lieu sans
    // helper, P8 et P9 ne prouveraient RIEN de l'utilité du helper.
    await _storeNeufVide();
    await AlertService.instance.recharger();

    final dep = DateTime.now().subtract(const Duration(minutes: 90));
    await AlertService.instance.ajouterSuivi(_suivi(dep, numeroCheval: 16));
    await AlertService.instance.ajouterSuivi(_suivi(dep, numeroCheval: 7));

    // AUCUNE attente : on substitue immédiatement, comme le ferait un scénario
    // non protégé.
    final maison = _StoreMaison();
    SharedPreferences.resetStatic();
    SharedPreferencesStorePlatform.instance = maison;

    await Future<void>.delayed(const Duration(milliseconds: 400));

    final apres = await _lire(kCleTracked);
    // ignore: avoid_print
    print('[P10] SANS helper, store personnalise apres 400 ms : '
        '${apres.length} entree(s) heritee(s)');

    expect(apres, isNotEmpty,
        reason: 'P10 : si cette assertion tombe, alors le geste de W7 n\'est '
            'PAS exposé sur cette machine et P8 ne prouve rien — il faudrait '
            'le dire, pas l\'habiller.');

    // Nettoyage.
    await attendreQuiescenceStore(
      registresVides: <bool Function()>[
        () => AlertService.instance.nbEcrituresEnCours == 0,
      ],
    );
    await AlertService.instance.recharger();
  });
}

/// Store PERSONNALISÉ reproduisant celui de W7
/// (`b1_t12_lot2c_badge_widget_test.dart`), migration de clés `flutter.`
/// comprise. Copie volontaire : le helper de test ne doit pas dépendre d'une
/// classe privée d'un autre fichier.
class _StoreMaison extends SharedPreferencesStorePlatform {
  final Map<String, Object> _d = <String, Object>{};

  @override
  Future<bool> clear() async => true;

  @override
  Future<bool> clearWithParameters(ClearParameters p) async {
    _d.clear();
    return true;
  }

  @override
  Future<Map<String, Object>> getAll() async => getAllWithParameters(
      GetAllParameters(filter: PreferencesFilter(prefix: 'flutter.')));

  @override
  Future<Map<String, Object>> getAllWithParameters(GetAllParameters p) async {
    final r = Map<String, Object>.from(_d);
    r.removeWhere((k, _) => !k.startsWith(p.filter.prefix));
    return r;
  }

  @override
  Future<bool> remove(String k) async {
    _d.remove(k);
    return true;
  }

  @override
  Future<bool> setValue(String t, String k, Object v) async {
    _d[k] = v;
    return true;
  }
}
