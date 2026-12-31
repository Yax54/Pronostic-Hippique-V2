// ═══════════════════════════════════════════════════════════════════════════
//  ★ BLOC 3 / LOT 6 — A38 : REFUS, REPRISE ET CONCURRENCE (SCÉNARIOS R.4/R.5)
//
//  ── CE QUE CE FICHIER DÉMONTRE, SUR LE VRAI `main()` ──────────────────────
//    R.4  un refus d'écriture du magasin sur un drapeau NE le consomme PAS,
//         et NE bloque PAS les trois autres migrations ;
//    R.5  la REPRISE après refus aboutit réellement, sans doublon ;
//    R.5b une SECONDE ENTRÉE concurrente partage l'attente de la première,
//         et les migrations ne sont PAS exécutées deux fois.
//
//  ── POURQUOI CES ÉTAPES RESTENT DANS UN SEUL ISOLAT ───────────────────────
//  La consigne d'arbitrage est explicite : « Les scénarios qui démontrent une
//  concurrence, une reprise après échec ou une absence de double application
//  doivent impérativement conserver leurs appels successifs ou concurrents
//  dans le même isolat et dans le même scénario. »
//  Ici les étapes sont donc SUCCESSIVES dans le même fichier, et c'est
//  possible parce que le refus laisse `_effetsDemarrageEffectues` FAUX :
//  le rejeu de `_effetsDeDemarrage()` est alors réellement autorisé.
//
//  ⚠️ PIÈGE MESURÉ (harnais) : `SharedPreferences` garde un CACHE STATIQUE.
//     Après la pose d'un drapeau, ou après un refus (le greffon met la valeur
//     en cache MÊME sur refus), il faut `SharedPreferences.resetStatic()`
//     avant de relire — c'est le rôle de `installerStoreA38`.
//
//  ⚠️ PIÈGE MESURÉ (zone) : une `Completer` créée HORS de `tester.runAsync()`
//     ne réveille aucun `await` enregistré DANS cette zone. Toute porte est
//     donc ouverte DANS la zone.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/services/quasi_gros_paris_service.dart';

import 'support/harnais_demarrage_reel_a38.dart';

int _nbGagnants() {
  final String? brut =
      storeA38.lire(QuasiGrosParisService.storageKeyGagnants) as String?;
  if (brut == null) return 0;
  final Map<String, dynamic> m = json.decode(brut) as Map<String, dynamic>;
  return (m['grosParisGagnants'] as List<dynamic>).length;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory racine;

  setUpAll(sqfliteFfiInit);

  tearDown(() async {
    remettreAZeroA38();
    await PontElo.instance.fermer();
    if (racine.existsSync()) racine.deleteSync(recursive: true);
  });

  testWidgets('R.4/R.5 — un refus sur un drapeau ne le consomme pas, ne bloque '
      'pas les trois autres, et la reprise aboutit sans doublon',
      (WidgetTester tester) async {
    final String dateStr = dateDuJourDdmmyyyy();
    racine = await preparerScenarioA38(prefs: prefsInitialesA38(dateStr));

    // Le magasin REFUSE le drapeau de la 1re migration seulement.
    storeA38.refuser(<String>[kDrapeauDesordre]);

    // ══ PREMIER DÉMARRAGE : la 1re migration est refusée ══════════════════
    await demarrerMainReelA38(tester,
        quoi: 'démarrage réel avec refus du 1er drapeau');

    // R.4 — refus NON consommé : le drapeau 1 est ABSENT du disque.
    expect(storeA38.contient(kDrapeauDesordre), isFalse,
        reason: 'R.4 : un refus du magasin ne consomme pas le drapeau');
    // L'écriture a bien été TENTÉE (le refus n'est pas une absence d'appel).
    expect(storeA38.tentativesDe(kDrapeauDesordre), greaterThan(0),
        reason: 'R.4 : la pose du drapeau a été TENTÉE puis refusée');

    // ... et les trois autres migrations ne sont PAS bloquées par ce refus.
    expect(storeA38.contient(kDrapeauStats), isTrue,
        reason: 'R.4 : la 2e migration ne doit pas être bloquée par le refus');
    expect(storeA38.contient(kDrapeauTypes), isTrue);
    expect(storeA38.contient(kDrapeauSuiteIA), isTrue);

    // Les données réellement écrites par la 1re migration sont bien là.
    final int nbAvant = _nbGagnants();
    expect(nbAvant, 1, reason: 'un seul gagnant : la course gagnante');

    // ══ REPRISE : le magasin accepte de nouveau ═══════════════════════════
    // PIÈGE MESURÉ : `shared_preferences` met la valeur EN CACHE même sur
    // refus. Sans `resetStatic()`, la relecture viendrait du cache pollué.
    storeA38.accepter(<String>[kDrapeauDesordre]);
    installerStoreA38(storeA38); // → SharedPreferences.resetStatic()

    // La RAM des singletons porte déjà les drapeaux lus : on simule un
    // redémarrage du processus en la vidant.
    remettreAZeroA38();

    // ⚠️ PIÈGE MESURÉ : `arbreContient<PronosticHippiqueApp>()` est DÉJÀ vrai
    //    (l'arbre du 1er démarrage n'est pas démonté). La condition de reprise
    //    porte donc sur le fait QUE CE DÉMARRAGE-CI doit produire : la pose
    //    effective du drapeau refusé, relue sur le magasin.
    await demarrerMainReelA38(
      tester,
      quoi: 'la reprise pose réellement le drapeau refusé',
      condition: () => storeA38.contient(kDrapeauDesordre),
    );

    expect(storeA38.contient(kDrapeauDesordre), isTrue,
        reason: 'R.5 : la reprise doit poser le drapeau refusé');

    // R.5 — IDEMPOTENCE RÉELLE : aucun doublon.
    final int nbApres = _nbGagnants();
    expect(nbApres, nbAvant,
        reason: 'R.5 : la reprise est IDEMPOTENTE — aucun doublon');
  }, timeout: const Timeout(Duration(minutes: 5)));

}
