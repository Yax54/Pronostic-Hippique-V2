// ═══════════════════════════════════════════════════════════════════════════
//  ★ BLOC 3 / LOT 6 — A38 : AUCUN CONSOMMATEUR PRÉMATURÉ (SCÉNARIO R.3)
//
//  ── CE QUE CE SCÉNARIO DÉMONTRE ───────────────────────────────────────────
//  Tant qu'une migration de démarrage est SUSPENDUE sur son écriture réelle :
//    • l'interface normale N'EST PAS montée (`runApp()` n'a pas eu lieu) ;
//    • les migrations sont SÉQUENTIELLES : la 4e n'a pas encore eu lieu ;
//    • le drapeau en cours d'écriture n'est pas encore posé.
//  Puis, la porte libérée, la séquence ACHÈVE et les quatre drapeaux sont posés.
//
//  ── POURQUOI UN FICHIER SÉPARÉ ───────────────────────────────────────────
//  `_effetsDemarrageEffectues` est un global de module dans `lib/main.dart`.
//  Chaque scénario indépendant vit donc dans son propre fichier = son propre
//  ISOLAT = un module neuf. Aucun crochet de réinitialisation n'est ajouté en
//  production, aucun drapeau de production n'est neutralisé.
//
//  ── SUSPENSION : DEUX PIÈGES MESURÉS PUIS ÉCARTÉS ────────────────────────
//  1. La porte n'a été atteinte par AUCUN `main()` dans la première version :
//     `_effetsDemarrageEffectues` (global de module) sortait de
//     `_effetsDeDemarrage()` avant les migrations. Résolu par l'ISOLATION.
//  2. Une `Completer` créée HORS de la zone `tester.runAsync()` ne réveille
//     PAS un `await` enregistré DANS cette zone (sondes exécutées :
//     `test/~sonde_a38_zone_test.dart`, supprimée après mesure). La porte est
//     donc OUVERTE DANS la zone `runAsync`, avant le lancement de `main()`.
//
//  Attente BORNÉE, libération GARANTIE en fin de test. AUCUNE durée arbitraire
//  n'est utilisée comme preuve : la durée n'est qu'un garde-fou anti-blocage.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/main.dart' as app;
import 'package:pronostic_hippique/providers/pmu_provider.dart';

import 'support/harnais_demarrage_reel_a38.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory racine;
  PorteA38? porte;

  setUpAll(sqfliteFfiInit);

  tearDown(() async {
    // LIBÉRATION GARANTIE : une porte non libérée laisserait un `main()` en vol.
    if (porte != null && !porte!.sortie.isCompleted) porte!.sortie.complete();
    porte = null;
    remettreAZeroA38();
    await PontElo.instance.fermer();
    if (racine.existsSync()) racine.deleteSync(recursive: true);
  });

  testWidgets('R.3 — tant qu\'une migration est suspendue, l\'interface '
      'normale N\'EST PAS montée (aucun consommateur prématuré)',
      (WidgetTester tester) async {
    final String dateStr = dateDuJourDdmmyyyy();
    racine = await preparerScenarioA38(prefs: prefsInitialesA38(dateStr));

    installerDoubleAdmissionA36();

    await tester.runAsync(() async {
      // ⚠️ PIÈGE MESURÉ n°2 : la porte est OUVERTE DANS la zone `runAsync`.
      //    Créée hors de cette zone, sa `Completer` ne réveillerait aucun
      //    `await` enregistré ici : la libération serait sans effet.
      porte = storeA38.ouvrirPorte(kDrapeauDesordre);

      // Le vrai `main()` est lancé SANS être attendu : on doit pouvoir observer
      // pendant sa suspension.
      app.main();

      await attendreJusqua(
        () => porte!.entree.isCompleted,
        delaiMax: const Duration(seconds: 40),
        quoi: 'l\'écriture du premier drapeau atteinte par main()',
      );

      // ── PENDANT LA SUSPENSION ──────────────────────────────────────────
      // C'est la mesure de « aucun consommateur dépendant ne s'exécute
      // prématurément » : l'application normale n'est pas montée.
      expect(arbreContient<app.PronosticHippiqueApp>(), isFalse,
          reason: 'R.3 : `runApp` ne doit pas avoir eu lieu avant la fin '
              'réelle de la séquence de migrations');
      expect(storeA38.contient(kDrapeauDesordre), isFalse,
          reason: 'R.3 : le drapeau est en cours d\'écriture, pas posé');
      expect(storeA38.contient(kDrapeauStats), isFalse,
          reason: 'R.3 : la 2e migration n\'a pas été atteinte');
      expect(storeA38.contient(kDrapeauTypes), isFalse,
          reason: 'R.3 : la 3e migration n\'a pas été atteinte');
      expect(storeA38.contient(kDrapeauSuiteIA), isFalse,
          reason: 'R.3 : les migrations sont SÉQUENTIELLES — la 4e n\'a pas '
              'encore eu lieu pendant que la 1re est suspendue');

      // ── LIBÉRATION ────────────────────────────────────────────────────
      porte!.sortie.complete();

      await attendreJusqua(
        () =>
            arbreContient<app.PronosticHippiqueApp>() &&
            PmuProvider.surConservationConfirmee != null,
        delaiMax: const Duration(seconds: 40),
        quoi: 'la fin de la séquence après libération de la porte',
      );
    });
    await tester.pump();

    // ── APRÈS LIBÉRATION : la séquence ACHÈVE ───────────────────────────
    for (final String d in kDrapeaux) {
      expect(storeA38.contient(d), isTrue,
          reason: 'R.3 : drapeau $d posé après libération de la porte');
      expect(storeA38.ecrituresDe(d), greaterThanOrEqualTo(1),
          reason: 'R.3 : le drapeau $d a été ÉCRIT, pas seulement relu');
    }
  }, timeout: const Timeout(Duration(minutes: 5)));
}
