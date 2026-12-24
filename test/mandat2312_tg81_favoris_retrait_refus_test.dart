// ═══════════════════════════════════════════════════════════════════════════
//  ★ AUDIT 24/12 — TG81 : retrait d'un favori — refus d'écriture
//
//  SITES COUVERTS (classification du 24/12)
//    n°74  lib/widgets/favori_button.dart :: _retirerFavori L111
//    n°67  lib/screens/mes_paris_screen.dart :: _supprimer    L543
//
//  RECLASSIFICATION EXIGÉE PAR LA CONSIGNE
//  ───────────────────────────────────────
//  n°67 avait été classé « conforme » au seul motif que le fichier était sous
//  interdiction de modification. Une interdiction n'est PAS une preuve de
//  conformité : la consigne demande de vérifier la suppression effective du
//  pari et le traitement d'un refus. La lecture du code a montré un défaut
//  réel : la ligne était retirée de la RAM AVANT l'écriture, dont le booléen
//  était jeté dans un `catch (_) {}` — le favori restait sur le disque pendant
//  que l'écran l'avait effacé (réapparition au rechargement, sans message).
//  n°74 : même clé, même famille — la SnackBar « Retiré des favoris »
//  s'affichait sur une écriture refusée.
//
//  CLASSIFICATION FINALE : DÉFAUT CONFIRMÉ pour les deux (n°67 et n°74).
//
//  CORRECTIF : réutilisation du point d'enregistrement UNIQUE du service
//  (`AlertService.retirerFavori`, barrière B5c + helper TG74 `_ecrireOuRefuser`)
//  qui rend un `bool` fiable. Aucun mécanisme nouveau.
//
//  ⚠️ AUCUNE formule, aucun montant, aucun ticket, aucune règle financière
//     n'est touché : seule la liste de l'onglet « Mes favoris » est concernée.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/alert_service.dart';

import 'support/store_refuseur.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const String kFavorites = 'hippique_favorites_v1';

  late StoreRefuseur store;

  setUp(() {
    store = installerStoreRefuseur();
  });

  test('TG81-a — retirerFavori() quand le magasin REFUSE : rend false, '
      'le favori reste sur le disque, le refus est mémorisé', () async {
    // Un favori présent sur le disque.
    store.valeurs['flutter.$kFavorites'] =
        '[{"numR":3,"numC":5,"nomCourse":"TG81","hippodrome":"VINCENNES"}]';
    store.refuser(<String>[kFavorites]);

    final svc = AlertService.instance;
    final bool ok = await svc.retirerFavori(numR: 3, numC: 5);

    final bool encoreLa = store.contient(kFavorites);

    // ignore: avoid_print
    print('[TG81-a] ok=$ok | encoreSurDisque=$encoreLa | '
        'erreur=${svc.derniereErreurEcriture}');

    // 1. Le magasin a refusé → le service le DIT (booléen false).
    expect(ok, isFalse,
        reason: '★ TG81 : un retrait refusé ne peut pas être annoncé réussi');

    // 2. La donnée est TOUJOURS sur le disque (aucune suppression effective).
    expect(encoreLa, isTrue,
        reason: '★ TG81 : un retrait refusé laisse le favori sur le disque');

    // 3. Le refus est mémorisé (observable au diagnostic) — chemin TG74.
    expect(svc.derniereErreurEcriture, isNotNull,
        reason: '★ TG81 : le refus doit rester diagnosticable');
  });

  test('TG81-b — retirerFavori() quand le magasin ACCEPTE : rend true et le '
      'favori est bien retiré du disque', () async {
    store.valeurs['flutter.$kFavorites'] =
        '[{"numR":3,"numC":5},{"numR":4,"numC":1}]';

    final bool ok =
        await AlertService.instance.retirerFavori(numR: 3, numC: 5);

    final String? restant =
        store.valeurs['flutter.$kFavorites'] as String?;

    // ignore: avoid_print
    print('[TG81-b] ok=$ok | restant=$restant');

    expect(ok, isTrue, reason: 'écriture confirmée par le magasin');
    expect(restant, isNotNull);
    expect(restant, isNot(contains('"numR":3')),
        reason: 'le favori visé est retiré');
    expect(restant, contains('"numR":4'),
        reason: '★ les AUTRES favoris sont préservés (aucune perte)');
  });
}
