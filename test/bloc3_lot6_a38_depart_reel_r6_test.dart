// ═══════════════════════════════════════════════════════════════════════════
//  ★ BLOC 3 / LOT 6 — A38 : ÉTAT DÉJÀ MIGRÉ — AUCUNE ÉCRITURE (SCÉNARIO R.6)
//
//  ── CE QUE CE SCÉNARIO DÉMONTRE, SUR LE VRAI `main()` ─────────────────────
//  Sur un état DÉJÀ migré (les quatre drapeaux sont posés) :
//    • les quatre drapeaux restent posés ;
//    • AUCUNE des quatre clés de validation n'est réécrite ;
//    • les clés de données migrées ne sont pas réécrites non plus : le
//      traitement n'est pas rejoué derrière un drapeau inchangé.
//
//  ── POURQUOI UN FICHIER SÉPARÉ ───────────────────────────────────────────
//  L'état initial est DISTINCT des autres scénarios (quatre drapeaux déjà
//  posés). Un isolat neuf donne un module neuf : aucun report d'état.
//
//  ── POURQUOI LA MESURE N'EST PLUS LE COMPTEUR GLOBAL ──────────────────────
//  La première version comparait `ecrituresAcceptees` à 0. C'était FAUX :
//  le démarrage écrit légitimement d'AUTRES clés (cache de rafraîchissement,
//  narrative, marqueurs de services, file de notifications…). Mesuré : 6
//  écritures légitimes. Un compteur global ne peut donc pas prouver l'absence
//  de répétition des migrations.
//  Ici, la mesure est INDIVIDUELLE : par clé de drapeau et par clé de données
//  migrées. Les autres écritures restent VISIBLES (journal), pas supprimées.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:convert';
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

  testWidgets('R.6 — sur un état DÉJÀ migré, aucune clé de migration n\'est '
      'réécrite et le traitement n\'est pas rejoué',
      (WidgetTester tester) async {
    final String dateStr = dateDuJourDdmmyyyy();
    final Map<String, Object> base = prefsInitialesA38(dateStr);
    // Tous les drapeaux déjà posés (état d'une application déjà migrée).
    base.addAll(<String, Object>{for (final String d in kDrapeaux) d: true});

    racine = await preparerScenarioA38(prefs: base);

    // TÉMOIN DE PRÉPARATION : les quatre drapeaux sont là AVANT le démarrage.
    for (final String d in kDrapeaux) {
      expect(storeA38.contient(d), isTrue,
          reason: 'témoin de préparation : $d doit préexister');
    }
    // Journal remis à zéro : ne comptent que les écritures DU démarrage.
    storeA38.resetJournal();

    await demarrerMainReelA38(tester,
        quoi: 'démarrage réel sur état déjà migré');

    // Les quatre drapeaux sont toujours là…
    for (final String d in kDrapeaux) {
      expect(storeA38.contient(d), isTrue,
          reason: 'R.6 : le drapeau $d reste posé');
      // … et AUCUNE des quatre clés de validation n'a été RÉÉCRITE.
      expect(storeA38.ecrituresDe(d), 0,
          reason: 'R.6 : la clé de migration $d ne doit PAS être réécrite — '
              'la migration est déjà marquée terminée');
      expect(storeA38.tentativesDe(d), 0,
          reason: 'R.6 : aucune TENTATIVE d\'écriture sur $d : la migration '
              'sort avant tout traitement');
    }

    // ── LE TRAITEMENT N'A PAS ÉTÉ REJOUÉ ──────────────────────────────────
    // ⚠️ MESURE MESURÉE, ET NON SUPPOSÉE : les clés de données QGP SONT
    //    réécrites au démarrage — par le SERVICE lui-même, qui sauvegarde son
    //    propre état (« [QUASI_GROS_PARIS_SAVE] 3 signaux sauvegardés »).
    //    Ce n'est PAS un rejeu de migration. La preuve en est le CONTENU :
    //    la clé des gagnants est écrite VIDE (`{"grosParisGagnants":[]}`),
    //    alors que la migration, elle, y écrirait le gagnant de la course
    //    gagnante (kCourseGagnante) — mesuré en R.1/R.2.
    //    Une assertion « aucune écriture de ces clés » serait donc FAUSSE.
    final String? gagnantsApres =
        storeA38.lire(QuasiGrosParisService.storageKeyGagnants) as String?;
    expect(gagnantsApres, isNotNull,
        reason: 'témoin de lecture : le service sauvegarde son état au démarrage');
    final Map<String, dynamic> gagnantsMap =
        json.decode(gagnantsApres!) as Map<String, dynamic>;
    expect((gagnantsMap['grosParisGagnants'] as List<dynamic>).length, 0,
        reason: 'R.6 : AUCUN gagnant n\'a été recalculé — la migration, '
            'elle, en aurait ajouté un (cf. R.1/R.2)');
    expect(gagnantsApres, isNot(contains(kCourseGagnante)),
        reason: 'R.6 : la course gagnante ne doit PAS être recalculée — '
            'le traitement n\'est pas rejoué derrière un drapeau inchangé');

    // Les AUTRES écritures légitimes du démarrage restent VISIBLES : elles ne
    // sont ni niées ni supprimées, seulement distinguées des migrations.
    final List<String> horsMigration = storeA38.journal
        .where((String l) => !kDrapeaux.any((String d) => l.startsWith('flutter.$d (')))
        .toList();
    expect(storeA38.journal, isNotEmpty,
        reason: 'R.6 : le journal des écritures du démarrage ne doit pas être '
            'vide — le démarrage écrit légitimement d\'autres clés');
    // Aucune ligne du journal ne concerne une clé de drapeau de migration.
    for (final String d in kDrapeaux) {
      expect(
          storeA38.journal.where((String l) => l.startsWith('flutter.$d (')),
          isEmpty,
          reason: 'R.6 : aucune écriture de la clé de migration $d');
    }
    // Témoin de lecture : les écritures hors migration sont bien distinctes.
    expect(horsMigration.length, storeA38.journal.length,
        reason: 'R.6 : toutes les écritures observées sont HORS migration');

    // Le dépôt de résultats n'a pas été réécrit par la migration 4.
    expect(storeA38.ecrituresDe(PronosticResultatsRepository.storageKey), 0,
        reason: 'R.6 : le dépôt de résultats ne doit pas être réécrit');
  }, timeout: const Timeout(Duration(minutes: 5)));
}
