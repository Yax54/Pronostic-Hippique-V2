// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 4 — A31 : RELIRE UNE PRÉFÉRENCE CORROMPUE NE RÉÉCRIT PAS
//
//  TÉMOIN COMPORTEMENTAL DART — point 2 et point 3 de la consigne
// ═══════════════════════════════════════════════════════════════════════════
//
//  CE QUI EST DÉMONTRÉ ICI
//    R1  une configuration CORROMPUE (type inadéquat) relue par
//        `AlertService.recharger()` ne provoque AUCUNE écriture sur disque :
//        le texte corrompu reste exactement tel quel, et le compteur
//        d'écritures acceptées ne bouge pas ;
//    R2  les préférences VALIDES qui entourent le champ fautif sont bien
//        relues (le champ fautif seul retombe au défaut) ;
//    R3  une configuration non-objet (« pas du json ») est relue sans
//        écriture non plus : le texte reste ;
//    R4  relire DEUX FOIS de suite reste sans écriture (idempotent) ;
//    R5  une configuration ABSENTE ne crée aucune clé.
//
//  LE POINT CRUCIAL : `_load()` lit, et RIEN de plus. Une réécriture
//  « silencieuse » de la configuration corrompue effacerait la preuve du
//  problème chez l'utilisateur et rendrait la comparaison AVANT/APRÈS
//  impossible. Ce test verrouille cette absence d'écriture.
//
//  LIMITE : test d'unité Dart sur un magasin simulé. Il ne prouve aucun
//  comportement Android.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/alert_service.dart';

import 'support/store_refuseur.dart';

const String kCleConfig = 'alert_config_v2';
const String kCleConfigFlutter = 'flutter.$kCleConfig';

late StoreRefuseur store;

/// Installe le magasin avec un texte brut sur la clé de configuration,
/// puis fait relire le service. Rend le service prêt.
Future<void> preparerAvec(String? brutConfig) async {
  SharedPreferences.resetStatic();
  store = installerStoreRefuseur(initial: <String, Object>{
    if (brutConfig != null) kCleConfig: brutConfig,
  });
  AlertService.instance.reinitialiserChaineFilePourTest();
  await AlertService.instance.recharger();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('R1 — une config à TYPE INADÉQUAT relue n\'écrit RIEN sur le disque',
      () async {
    const String corrompue =
        '{"courseImminente":"true","resultats":false,"rappelHeure":7}';
    await preparerAvec(corrompue);

    // Le texte corrompu est TOUJOURS là, au caractère près.
    expect(store.valeurs[kCleConfigFlutter], corrompue,
        reason: '★ la valeur corrompue reste intacte sur le disque');

    // Compteur d'écritures : seule l'initialisation en a posé une.
    final int ecritures = store.ecrituresAcceptees;
    await AlertService.instance.recharger();
    expect(store.ecrituresAcceptees, ecritures,
        reason: '★ relire ne provoque aucune écriture');

    // ignore: avoid_print
    print('[A31/R1] texteCorrompuIntact=true ecrituresApresRelecture='
        '${store.ecrituresAcceptees}');
  });

  test('R2 — les préférences VALIDES autour du champ fautif sont relues',
      () async {
    const String corrompue =
        '{"courseImminente":"true","resultats":false,"rappelHeure":7}';
    await preparerAvec(corrompue);

    // Le champ fautif retombe au défaut (`courseImminente` par défaut true),
    // mais les deux choix explicites valides sont CONSERVÉS.
    expect(AlertService.instance.config.activerResultats, isFalse,
        reason: '★ resultats=false est un choix valide : conservé');
    expect(AlertService.instance.config.rappelHeure, 7,
        reason: '★ rappelHeure=7 est un choix valide : conservé');
    // Et le champ fautif n'a pas contaminé les autres.
    expect(AlertService.instance.config.activerCourseImminente, isTrue,
        reason: 'défaut du champ fautif, non la chaîne "true"');
  });

  test('R3 — un texte NON-OBJET est relu sans écriture et sans exception',
      () async {
    const String corrompue = 'pas du json';
    await preparerAvec(corrompue);

    expect(store.valeurs[kCleConfigFlutter], corrompue,
        reason: '★ le texte illisible reste sur le disque');
    // Le service retombe sur les défauts, sans lever.
    expect(AlertService.instance.config.activerResultats,
        AlertConfig.defaut.activerResultats);
    final int ecritures = store.ecrituresAcceptees;
    await AlertService.instance.recharger();
    expect(store.ecrituresAcceptees, ecritures);
  });

  test('R4 — relire DEUX FOIS ne produit toujours aucune écriture', () async {
    const String corrompue = '{"vibrations":{},"sons":[]}';
    await preparerAvec(corrompue);
    final int avant = store.ecrituresAcceptees;

    await AlertService.instance.recharger();
    await AlertService.instance.recharger();
    await AlertService.instance.recharger();

    expect(store.ecrituresAcceptees, avant,
        reason: '★ relecture idempotente : aucune écriture cumulative');
    expect(store.valeurs[kCleConfigFlutter], corrompue);
  });

  test('R5 — une configuration ABSENTE ne crée aucune clé', () async {
    await preparerAvec(null);

    expect(store.valeurs.containsKey(kCleConfigFlutter), isFalse,
        reason: '★ relire sans clé n\'écrit pas de clé par défaut');
    expect(AlertService.instance.config.activerResultats,
        AlertConfig.defaut.activerResultats);
  });

  test('R6 — une config VALIDE relue reste intacte (pas de reformatage)',
      () async {
    // Le texte est valide mais écrit avec des espaces : une réécriture
    // l'aurait reformaté. On mesure qu'il n'en est rien.
    const String valide =
        '{ "courseImminente": true, "resultats": false, "rappelHeure": 6 }';
    await preparerAvec(valide);

    expect(store.valeurs[kCleConfigFlutter], valide,
        reason: '★ même une config valide n\'est pas reformatée à la lecture');
    expect(AlertService.instance.config.activerResultats, isFalse);
    expect(AlertService.instance.config.rappelHeure, 6);

    // Témoin de contrôle : la valeur relue correspond bien au JSON.
    final Map<String, dynamic> j =
        json.decode(valide) as Map<String, dynamic>;
    expect(j['rappelHeure'], 6);
  });
}
