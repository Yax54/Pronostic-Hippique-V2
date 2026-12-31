// ═══════════════════════════════════════════════════════════════════════════
//  ★ BLOC 3 / LOT 6 — A38 : LE DÉMARRAGE RÉEL (`main()`) EXÉCUTE ET ATTEND
//    LES QUATRE MIGRATIONS — SCÉNARIO R.1 / R.2
//
//  ── POURQUOI CE FICHIER EXISTE ────────────────────────────────────────────
//  `bloc3_lot6_a38_migrations_demarrage_test.dart` mesure les quatre migrations
//  PRISES ISOLÉMENT. Ce fichier mesure le CHEMIN RÉEL : `main()` de production,
//  sans raccourci.
//
//  Il démontre, sur ce chemin :
//    R.1  les QUATRE drapeaux de migration sont réellement posés sur le disque ;
//    R.2  le contenu migré est réellement sur le disque (pas seulement en RAM).
//
//  ⚠️ POURQUOI CE SEUL SCÉNARIO ICI (et les autres dans des fichiers séparés)
//  ──────────────────────────────────────────────────────────────────────────
//  `_effetsDemarrageEffectues` est une variable de NIVEAU MODULE dans
//  `lib/main.dart`, armée après le succès de la séquence. Un second `app.main()`
//  dans le MÊME isolat sort immédiatement de `_effetsDeDemarrage()` : les
//  migrations ne s'exécutent plus. Mesuré : le journal du scénario suivant ne
//  contenait AUCUN `[GROS_PARIS_MIGRATION] START`.
//
//  Arbitrage retenu : chaque scénario INDÉPENDANT vit dans son propre fichier,
//  donc dans un ISOLAT NEUF — sans ajouter aucun crochet de réinitialisation
//  dans `lib/main.dart`, et sans neutraliser aucun drapeau de production.
//  Les ÉTAPES d'un même comportement (reprise, concurrence) restent, elles,
//  dans le même fichier et le même scénario.
//
//  Scénarios voisins :
//    · `bloc3_lot6_a38_depart_reel_r3_test.dart`     — aucun consommateur prématuré
//    · `bloc3_lot6_a38_depart_reel_r45_test.dart`    — refus, reprise, concurrence
//    · `bloc3_lot6_a38_depart_reel_r6_test.dart`     — déjà migré : aucune écriture
//
//  ⚠️ AUCUNE règle métier n'est touchée. Ce fichier ne mesure que des ISSUES
//     D'ÉCRITURE et la disponibilité réelle de l'interface.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/services/pronostic_resultats_repository.dart';
import 'package:pronostic_hippique/services/quasi_gros_paris_service.dart';

import 'support/harnais_demarrage_reel_a38.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory racine;

  setUpAll(sqfliteFfiInit);

  tearDown(() async {
    remettreAZeroA38();
    await PontElo.instance.fermer();
    if (racine.existsSync()) racine.deleteSync(recursive: true);
  });

  testWidgets('R.1/R.2 — le démarrage réel pose les QUATRE drapeaux et écrit '
      'réellement les données migrées', (WidgetTester tester) async {
    final String dateStr = dateDuJourDdmmyyyy();
    racine = await preparerScenarioA38(prefs: prefsInitialesA38(dateStr));

    // TÉMOINS DE PRÉPARATION : aucun drapeau ne préexiste.
    for (final String d in kDrapeaux) {
      expect(storeA38.contient(d), isFalse,
          reason: 'aucun drapeau ne doit préexister ($d)');
    }

    await demarrerMainReelA38(tester,
        quoi: 'le démarrage réel (4 migrations attendues)');

    // R.1 — les quatre drapeaux sont sur le disque, posés par le vrai main().
    //      AVANT A38, les quatre appels étaient en `.ignore()` : la séquence ne
    //      les attendait pas et le drapeau de succès était armé sans attendre.
    for (final String d in kDrapeaux) {
      expect(storeA38.contient(d), isTrue,
          reason: 'le démarrage réel doit avoir posé le drapeau $d');
      expect(storeA38.ecrituresDe(d), greaterThanOrEqualTo(1),
          reason: 'le drapeau $d doit avoir été ÉCRIT (pas seulement relu)');
    }

    // R.2 — les données migrées sont sur le disque, pas seulement en RAM.
    final String? gagnantsDisque =
        storeA38.lire(QuasiGrosParisService.storageKeyGagnants) as String?;
    expect(gagnantsDisque, isNotNull,
        reason: 'la clé des gagnants QGP doit être sur disque');
    expect(gagnantsDisque!, contains(kCourseGagnante));
    expect(gagnantsDisque, isNot(contains(kCoursePerdante)),
        reason: 'la course PERDANTE ne produit pas de gagnant');

    final String? repoDisque =
        storeA38.lire(PronosticResultatsRepository.storageKey) as String?;
    expect(repoDisque, isNotNull,
        reason: 'le dépôt de résultats doit être sur disque après migration');
    expect(repoDisque!, contains('suiteIAClassique'),
        reason: 'la migration 4 doit avoir alimenté le dépôt');
    expect(repoDisque, isNot(contains(kCourseSansResultat)),
        reason: 'une course SANS résultat n\'entre jamais dans le dépôt');
  }, timeout: const Timeout(Duration(minutes: 5)));
}
