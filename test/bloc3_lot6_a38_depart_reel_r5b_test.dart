// ═══════════════════════════════════════════════════════════════════════════
//  ★ BLOC 3 / LOT 6 — A38 : ATTENTE PARTAGÉE DES ENTRÉES CONCURRENTES (R.5b)
//
//  ── CE QUE CE SCÉNARIO DÉMONTRE, SUR LE VRAI `main()` ─────────────────────
//  Deux entrées CONCURRENTES de `_effetsDeDemarrage()` :
//    • la seconde n'entre pas en concurrence de travail : elle PARTAGE
//      l'attente réelle de la séquence en cours ;
//    • les migrations ne sont PAS exécutées deux fois ;
//    • le recalcul historique n'est PAS appliqué deux fois.
//
//  ── POURQUOI UN FICHIER SÉPARÉ ───────────────────────────────────────────
//  Un isolat neuf = un module neuf = `_effetsDemarrageEffectues` à `false`.
//  Sans cela, la seconde entrée sortirait par la garde de succès et le témoin
//  ne mesurerait RIEN de la concurrence.
//  ⚠️ Les DEUX entrées, elles, restent dans LE MÊME scénario et le MÊME
//     isolat — c'est la consigne d'arbitrage.
//
//  ── MESURE ────────────────────────────────────────────────────────────────
//  Le compteur utilisé n'est PAS `_effetsDemarrageEffectues` (production) mais
//  le NOMBRE D'ÉCRITURES RÉELLEMENT REÇUES par le magasin, clé par clé.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/main.dart' as app;
import 'package:pronostic_hippique/providers/pmu_provider.dart';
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

  testWidgets('R.5b — une seconde entrée concurrente PARTAGE l\'attente et '
      'ne relance PAS les migrations',
      (WidgetTester tester) async {
    final String dateStr = dateDuJourDdmmyyyy();
    racine = await preparerScenarioA38(prefs: prefsInitialesA38(dateStr));

    installerDoubleAdmissionA36();

    await tester.runAsync(() async {
      // ⚠️ Porte ouverte DANS la zone `runAsync` (piège mesuré n°2).
      final PorteA38 porte = storeA38.ouvrirPorte(kDrapeauDesordre);

      // PREMIÈRE entrée : le vrai `main()`, non attendu.
      app.main();
      await attendreJusqua(
        () => porte.entree.isCompleted,
        delaiMax: const Duration(seconds: 40),
        quoi: 'la 1re entrée atteint réellement l\'écriture du 1er drapeau',
      );

      // ── DEUXIÈME ENTRÉE, PENDANT QUE LA SÉQUENCE EST SUSPENDUE ──────────
      // C'est LA mesure : pendant que la 1re séquence est en cours, une
      // seconde entrée du démarrage ne doit NI relancer les migrations, NI
      // rendre la main avant la fin réelle.
      final int tentativesAvant = storeA38.tentativesDe(kDrapeauDesordre);
      expect(tentativesAvant, 1,
          reason: 'R.5b : la 1re entrée a écrit le drapeau une fois');

      app.main();
      // Laisse la seconde entrée avancer : si elle relançait la séquence, elle
      // atteindrait l'écriture du 1er drapeau et ferait monter le compteur.
      await Future<void>.delayed(const Duration(milliseconds: 200));

      expect(storeA38.tentativesDe(kDrapeauDesordre), 1,
          reason: 'R.5b : la seconde entrée NE RELANCE PAS la séquence — '
              'le 1er drapeau ne doit pas être réécrit');
      expect(storeA38.contient(kDrapeauStats), isFalse,
          reason: 'R.5b : et la 2e migration n\'est pas atteinte par la '
              'seconde entrée pendant que la 1re séquence est suspendue');

      // ── LIBÉRATION ──────────────────────────────────────────────────────
      porte.sortie.complete();

      await attendreJusqua(
        () =>
            arbreContient<app.PronosticHippiqueApp>() &&
            PmuProvider.surConservationConfirmee != null,
        delaiMax: const Duration(seconds: 40),
        quoi: 'l\'achèvement de la séquence après libération de la porte',
      );
    });
    await tester.pump();

    // Les quatre drapeaux sont posés…
    for (final String d in kDrapeaux) {
      expect(storeA38.contient(d), isTrue, reason: 'R.5b : drapeau $d posé');
    }

    // … et chaque drapeau n'a été ÉCRIT qu'UNE FOIS : la seconde entrée a
    // PARTAGÉ l'attente, elle n'a pas relancé la séquence.
    for (final String d in kDrapeaux) {
      expect(storeA38.ecrituresDe(d), 1,
          reason: 'R.5b : le drapeau $d doit être écrit EXACTEMENT une fois');
    }

    // Drainage des minuteurs de démarrage (diagnostic différé, etc.)
    for (int i = 0; i < 12; i++) {
      await tester.pump(const Duration(seconds: 10));
    }

    // Le recalcul historique n'est PAS appliqué deux fois : un seul gagnant.
    expect(_nbGagnants(), 1,
        reason: 'R.5b : aucune double application du recalcul historique');
  }, timeout: const Timeout(Duration(minutes: 5)));
}
