// ═══════════════════════════════════════════════════════════════════════════
//  TG86-b — SURVEILLANCE ELO : L'ÉTAT DEMANDÉ SURVIT AU REFUS DU MAGASIN
// ═══════════════════════════════════════════════════════════════════════════
//
//  REMPLACE LE MONTAGE INCOMPLET `TG85-n63/64` (déclaré `skip:` en TG85).
//  Motif du skip : l'état fourni (progression 4.0) n'était PAS éligible, donc
//  `bilan.ecritureNecessaire` valait faux et `_ecrire()` n'était JAMAIS appelé.
//
//  ICI : un cheval ÉLIGIBLE (progression > 60, nbCourses >= 5, rating > 1600 —
//  seuils recopiés, jamais choisis) ⇒ `bilan.ajoutes == 1` ⇒ écriture réelle.
//
//  DÉFAUT MESURÉ AVANT CORRECTIF
//  ──────────────────────────────
//  `_ecrire()` jetait le booléen. Sur refus, `charger()` relisait le disque et
//  `rafraichirCache()` réinjectait cette ancienne liste dans le cache
//  d'affichage : un cheval entrant en surveillance n'affichait jamais son
//  indicateur ; un cheval retiré restait affiché indéfiniment.
//
//  CORRECTIF (surveillance_elo_service.dart, TG85-b)
//  ─────────────────────────────────────────────────
//  Overlay `_listeNonPersistee` : `charger()` renvoie l'état DEMANDÉ (RAM, plus
//  récent) tant que l'écriture n'a pas été confirmée.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/surveillance_elo_criteres.dart'
    show EtatEloCheval;
import 'package:pronostic_hippique/services/surveillance_elo_service.dart';

import 'support/store_refuseur.dart';

/// Cheval ÉLIGIBLE : progression 75 > 60, 12 courses >= 5, rating 1620 > 1600.
const EtatEloCheval _eligible = EtatEloCheval(
  nom: 'CHEVAL TG86',
  discipline: 'TROT_ATTELE',
  rating: 1620.0,
  progressionMois: 75.0,
  nbCourses: 12,
);

/// Cheval NON éligible (progression 4 <= 60).
const EtatEloCheval _nonEligible = EtatEloCheval(
  nom: 'CHEVAL TG86',
  discipline: 'TROT_ATTELE',
  rating: 1620.0,
  progressionMois: 4.0,
  nbCourses: 12,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late StoreRefuseur store;

  setUp(() async {
    store = installerStoreRefuseur();
    SurveillanceEloService.instance.viderListeNonPersistee();
  });

  test('TG86-b1 — entrée en surveillance refusée : le cheval RESTE visible '
      '(l\'indicateur ne disparaît pas)', () async {
    store.refuser(<String>[SurveillanceEloService.kCleLogique]);
    final SurveillanceEloService svc = SurveillanceEloService.instance;

    final BilanSurveillance bilan = await svc.reevaluer(<EtatEloCheval>[_eligible]);
    final Map<String, ChevalSurveille> relu = await svc.charger();

    // ignore: avoid_print
    print('[TG86-b1] ajoutes=${bilan.ajoutes} | ecritureNecessaire='
        '${bilan.ecritureNecessaire} | relu=${relu.length} | '
        'nonPersistee=${svc.listeNonPersistee} | '
        'nbRefusees=${svc.nbRefuseesStockage}');

    expect(bilan.ajoutes, 1,
        reason: 'TÉMOIN : le cheval est éligible, il entre en surveillance');
    expect(bilan.ecritureNecessaire, isTrue,
        reason: 'TÉMOIN : c\'est bien le chemin d\'écriture qui est atteint');
    expect(svc.nbRefuseesStockage, 1);
    expect(relu.length, 1,
        reason: '★ LE DÉFAUT CORRIGÉ : l\'état DEMANDÉ reste lisible ; le '
            'chevaux n\'est pas perdu parce que le disque a refusé');
    expect(svc.listeNonPersistee, isTrue);
    expect(store.contient(SurveillanceEloService.kCleLogique), isFalse);
  });

  test('TG86-b2 — sortie de surveillance refusée : le cheval ne reste PAS '
      'affiché indéfiniment', () async {
    final SurveillanceEloService svc = SurveillanceEloService.instance;

    // 1. État de départ : le cheval est en surveillance, écrit sans refus.
    await svc.reevaluer(<EtatEloCheval>[_eligible]);
    expect(store.contient(SurveillanceEloService.kCleLogique), isTrue);
    expect((await svc.charger()).length, 1);

    // 2. Le magasin refuse maintenant toute écriture.
    store.refuser(<String>[SurveillanceEloService.kCleLogique]);

    // 3. Le cheval n'est plus éligible ⇒ il doit être RETIRÉ.
    final BilanSurveillance bilan = await svc.reevaluer(<EtatEloCheval>[_nonEligible]);
    final Map<String, ChevalSurveille> relu = await svc.charger();

    // ignore: avoid_print
    print('[TG86-b2] retires=${bilan.retires} | relu=${relu.length} | '
        'nonPersistee=${svc.listeNonPersistee} | '
        'surDisque=${store.contient(SurveillanceEloService.kCleLogique)}');

    expect(bilan.retires, 1,
        reason: 'TÉMOIN : la réévaluation produit bien un retrait');
    expect(relu, isEmpty,
        reason: '★ LE DÉFAUT CORRIGÉ : le retrait est respecté en RAM — le '
            'chevaux ne reste pas affiché indéfiniment');
    expect(svc.listeNonPersistee, isTrue);
  });

  test('TG86-b3 — refus puis acceptation : l\'overlay se vide et le disque '
      'porte l\'état demandé', () async {
    store.refuser(<String>[SurveillanceEloService.kCleLogique]);
    final SurveillanceEloService svc = SurveillanceEloService.instance;
    await svc.reevaluer(<EtatEloCheval>[_eligible]);
    expect(svc.listeNonPersistee, isTrue);

    store.accepter(<String>[SurveillanceEloService.kCleLogique]);
    // Une nouvelle réévaluation réécrit (l'état diffère : actualisation).
    await svc.reevaluer(<EtatEloCheval>[
      const EtatEloCheval(
        nom: 'CHEVAL TG86',
        discipline: 'TROT_ATTELE',
        rating: 1640.0,
        progressionMois: 80.0,
        nbCourses: 12,
      ),
    ]);

    // ignore: avoid_print
    print('[TG86-b3] nonPersisteeApres=${svc.listeNonPersistee} | '
        'surDisque=${store.contient(SurveillanceEloService.kCleLogique)} | '
        'relu=${(await svc.charger()).length}');

    expect(svc.listeNonPersistee, isFalse,
        reason: 'l\'écriture a été confirmée : la RAM redevient identique au '
            'disque');
    expect(store.contient(SurveillanceEloService.kCleLogique), isTrue);
    expect((await svc.charger()).length, 1);
  });
}
