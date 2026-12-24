// ═══════════════════════════════════════════════════════════════════════════
//  TG86-c — DÉDUPLICATION DES GAINS TARDIFS APRÈS REFUS DE PERSISTANCE
// ═══════════════════════════════════════════════════════════════════════════
//
//  CONSIGNE (audit 23/12) : « Un compteur d'erreurs ou un message de
//  diagnostic ne suffit pas si l'application continue d'exploiter des
//  données périmées, incohérentes ou incorrectes. »
//
//  DÉFAUT MESURÉ AVANT CORRECTIF
//  ──────────────────────────────
//  `MemoireGainsTardifsNotifies.marquer()` rendait `false` quand le magasin
//  refusait l'écriture — et c'était TOUT. `dejaMarque()` ne lisait que le
//  disque, resté en arrière. Le ticket dont la notification venait d'être
//  réellement émise restait donc « NON marqué » : au cycle suivant, la même
//  notification était RÉÉMISE. Le défaut n'était pas le silence du booléen,
//  c'était la CONSÉQUENCE : un doublon de notification.
//
//  CORRECTIF (gains_tardifs_notifies_store.dart, TG86-c)
//  ────────────────────────────────────────────────────
//  Superposition RAM `_marqueursNonPersistes` : un marqueur dont l'écriture a
//  été refusée reste VU par `dejaMarque()` / `lireTout()`. La RAM, plus
//  récente, l'emporte sur le disque périmé. L'effacement est superposé de la
//  même façon (un effacement refusé ne laisse pas `dejaMarque()` répondre
//  `true`).
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/services/gains_tardifs_notifies_store.dart';

import 'support/store_refuseur.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const cle = kClePrefsGainsTardifsNotifies;

  test('TG86-c1 — refus de marquer : le marqueur reste VU (aucun doublon)',
      () async {
    final store = installerStoreRefuseur().refuser(<String>[cle]);
    final memoire = await MemoireGainsTardifsNotifies.ouvrir();

    final bool ok = await memoire.marquer('gt1:ticket-1');
    final bool vu = memoire.dejaMarque('gt1:ticket-1');

    debugPrint('[TG86-c1] ok=$ok | vu=$vu | nbRefus=${memoire.nbRefuseesStockage} '
        '| surDisque=${store.contient(cle)} '
        '| nonPersistes=${memoire.clesNonPersistees}');

    expect(ok, isFalse, reason: 'le magasin a refusé : marquer doit dire false');
    expect(store.contient(cle), isFalse,
        reason: 'rien ne doit être sur le disque');
    expect(vu, isTrue,
        reason: '★ la RAM fait foi : le marqueur reste VU, donc AUCUNE '
            'notification identique ne sera réémise');
    expect(memoire.nbRefuseesStockage, 1);
    expect(memoire.clesNonPersistees, contains('gt1:ticket-1'));
    expect(memoire.derniereErreurEcriture, isNotNull);
  });

  test('TG86-c2 — le marqueur non persisté survit à une relecture du disque',
      () async {
    installerStoreRefuseur().refuser(<String>[cle]);
    final memoire = await MemoireGainsTardifsNotifies.ouvrir();
    await memoire.marquer('gt1:ticket-2');

    // Une autre clé (non refusée) est écrite : le disque porte désormais du
    // contenu, mais toujours PAS le marqueur refusé.
    await memoire.marquer('ge1:ticket-2');

    final bool vu = memoire.dejaMarque('gt1:ticket-2');
    debugPrint('[TG86-c2] vu=$vu | tous=${memoire.lireTout().keys.toList()}');
    expect(vu, isTrue,
        reason: 'lireTout() doit fusionner disque + superposition RAM');
    expect(memoire.lireTout().containsKey('gt1:ticket-2'), isTrue);
  });

  test('TG86-c3 — refus puis acceptation : le disque rattrape et la '
      'superposition se vide', () async {
    final store = installerStoreRefuseur().refuser(<String>[cle]);
    final memoire = await MemoireGainsTardifsNotifies.ouvrir();
    await memoire.marquer('gt1:ticket-3');
    expect(memoire.marqueursNonPersistes, isTrue);

    store.accepter(<String>[cle]);
    final bool ok = await memoire.marquer('gt1:ticket-3');
    debugPrint('[TG86-c3] ok=$ok | surDisque=${store.contient(cle)} '
        '| superposition=${memoire.marqueursNonPersistes}');

    expect(ok, isTrue);
    expect(store.contient(cle), isTrue);
    expect(memoire.marqueursNonPersistes, isFalse,
        reason: 'le disque porte le marqueur : la superposition est purgée');
    expect(memoire.dejaMarque('gt1:ticket-3'), isTrue);
  });

  test('TG86-c4 — effacement refusé : dejaMarque répond false (l\'intention '
      'de l\'appelant est respectée)', () async {
    final store = installerStoreRefuseur();
    final memoire = await MemoireGainsTardifsNotifies.ouvrir();
    expect(await memoire.marquer('gd1:ticket-4'), isTrue,
        reason: 'écriture acceptée d\'abord');
    expect(memoire.dejaMarque('gd1:ticket-4'), isTrue);

    store.refuser(<String>[cle]);
    final bool efface = await memoire.effacer('gd1:ticket-4');
    debugPrint('[TG86-c4] efface=$efface | vuApres=${memoire.dejaMarque('gd1:ticket-4')} '
        '| surDisque=${store.contient(cle)}');

    expect(efface, isFalse, reason: 'le magasin a refusé la réécriture');
    expect(memoire.dejaMarque('gd1:ticket-4'), isFalse,
        reason: '★ la RAM porte l\'effacement : le marqueur ne doit plus '
            'être considéré comme posé');
    expect(memoire.derniereErreurEcriture, isNotNull);
  });

  test('TG86-c5 — après un refus, un REDÉMARRAGE (cache statique vidé) relit '
      'le disque : le marqueur n\'y est pas, mais la RAM de la session le '
      'portait tant qu\'elle vivait', () async {
    installerStoreRefuseur().refuser(<String>[cle]);
    final memoire = await MemoireGainsTardifsNotifies.ouvrir();
    await memoire.marquer('gt1:ticket-5');
    expect(memoire.dejaMarque('gt1:ticket-5'), isTrue);

    simulerRedemarrage();
    final apres = await MemoireGainsTardifsNotifies.ouvrir();
    debugPrint('[TG86-c5] apresRedemarrage=${apres.dejaMarque('gt1:ticket-5')}');
    // Déclaré, non masqué : la superposition est une donnée de SESSION. Après
    // un redémarrage réel, un marqueur dont l'écriture a été refusée n'est plus
    // visible — c'est inévitable sans support d'écriture, et cela ne fausse
    // AUCUN calcul (le marqueur n'est pas une donnée financière : voir
    // l'en-tête du fichier de stockage). Au pire, une notification est
    // réémise une fois, ce que la garde `_sentAlertIds` d'AlertService limite.
    expect(apres.dejaMarque('gt1:ticket-5'), isFalse,
        reason: 'documenté : la superposition ne survit pas à un redémarrage');
  });
}
