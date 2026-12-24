// ═══════════════════════════════════════════════════════════════════════════
//  ★ AUDIT EXHAUSTIF 23/12 — TG72 : `QuasiGrosParisService._sauvegarder()`
//
//  FAMILLE : « _sauvegarder() de service rend void — booléen jeté »
//           (comme TG69, TG70, TG71).
//
//  QUESTION TRANCHÉE PAR L'EXÉCUTION
//  ─────────────────────────────────
//  `_sauvegarder()` (quasi_gros_paris_service.dart) jetait les DEUX booléens
//  de `prefs.setString` (`storageKey` et `storageKeyGagnants`).
//  `ajouterSignauxBatch()` mute `_signaux` puis l'appelle et annonce
//  « N signaux sauvegardés ». Si le magasin REFUSE (retour `false`, sans
//  exception), le service annonçait-il une réussite inexistante ?
//
//  ⚠️ AUCUNE règle métier (évaluation ordre/désordre, types dérivés, purge
//     90 jours, rétention) n'est touchée : seul le compte-rendu d'écriture
//     est mesuré.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/quasi_gros_paris_service.dart';

import 'support/store_refuseur.dart';

GrosPariSurveiller _signal(String id) => GrosPariSurveiller(
      id: id,
      courseKey: 'TG72-$id',
      dateCourse: DateTime.now(),
      nomCourse: 'TG72 course $id',
      hippodrome: 'VINCENNES-TG72',
      heure: '14h00',
      discipline: 'TROT_ATTELE',
      type: TypeGrosPari.quinte,
      numeros: const <String>['1', '2', '3', '4', '5'],
      scoresParNumero: const <String, double>{'1': 91.0, '2': 88.0},
      scoreMoyenSelection: 87.5,
      ecartAvecSuivant: 4.25,
      fiabilite: 82.0,
      niveau: NiveauFiabiliteGrosPari.fort,
      createdAt: DateTime.now(),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late StoreRefuseur store;
  final svc = QuasiGrosParisService.instance;

  setUp(() {
    store = installerStoreRefuseur();
    svc.viderMemoirePourResetComplet();
  });

  tearDown(() {
    svc.viderMemoirePourResetComplet();
  });

  test('TG72 — ajouterSignauxBatch() quand le magasin REFUSE l\'écriture : '
      'le signal reste en RAM, absent du disque, refus non signalé', () async {
    // Le magasin refuse la clé historique des signaux.
    store.refuser(<String>[QuasiGrosParisService.storageKey]);

    final int avant = svc.signaux.length;

    await svc.ajouterSignauxBatch(<GrosPariSurveiller>[_signal('s1')]);

    final bool surDisque = store.contient(QuasiGrosParisService.storageKey);
    final int apres = svc.signaux.length;
    final int nbRefus = svc.nbRefuseesStockage;

    // ignore: avoid_print
    print('[TG72] avant=$avant | apres=$apres | surDisque=$surDisque | '
        'refusees=$nbRefus');

    // 1. Le magasin a refusé : rien n'est sur le disque.
    expect(surDisque, isFalse);

    // ★ 2. RAM = disque : la mutation refusée n'est PAS laissée en mémoire.
    expect(apres, avant,
        reason: '★ TG72 : la RAM doit être restaurée à l\'état du disque');

    // ★ 3. Le refus doit être COMPTÉ (ajouté par le correctif).
    expect(nbRefus, 1,
        reason: '★ TG72 : un refus d\'écriture doit être compté');

    // ★ 4. Après redémarrage simulé, la clé reste absente du disque.
    svc.viderMemoirePourResetComplet();
    simulerRedemarrage();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(QuasiGrosParisService.storageKey), isNull,
        reason: '★ TG72 : la clé reste absente du disque');
  });

  test('TG72-b — supprimerQuasiRequalifies() rend 0 quand le magasin REFUSE '
      '(aucune suppression persistée)', () async {
    store.refuser(<String>[QuasiGrosParisService.storageKey]);

    final int rendu = await svc.supprimerQuasiRequalifies(<String>{'TG72-s1'});

    // ignore: avoid_print
    print('[TG72-b] rendu=$rendu | refusees=${svc.nbRefuseesStockage}');

    expect(rendu, 0,
        reason: '★ TG72 : aucune suppression persistée ⇒ 0 exact');
  });
}
