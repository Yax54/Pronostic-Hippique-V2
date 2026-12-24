// ═══════════════════════════════════════════════════════════════════════════
//  MANDAT 24/12 — CONSTAT A02 : REFUS DE COMPENSATION NON CONTRÔLÉ
//                        (occurrence résiduelle : préservation des témoins)
// ═══════════════════════════════════════════════════════════════════════════
//
//  ── CE QUI ÉTAIT DÉJÀ COUVERT (preuves existantes, non rejouées ici) ─────
//    · refus de persistance / compensation réussie ........ G6, P6, IZ3
//    · compensation ÉCHOUÉE → divergence signalée ......... P3 (G6-D/E)
//    · booléen `prefs.setXxx` jeté ........................ TG69→TG86 (store)
//    · resynchronisation du cache prefs après refus ....... G6-E
//    · FIFO explicite interzones .......................... IZ1 (G6)
//
//  ── L'OCCURRENCE RÉSIDUELLE, MESURÉE ICI ────────────────────────────────
//  Deux écritures de PRÉSERVATION de témoins (`ia_poids_fautif_v1`,
//  `ia_seuils_fautif_v1`) ne contrôlaient PAS le booléen de retour :
//
//      await prefs.setString(_poidsFautifKey, encoderPreservation(...));
//      ... puis, sans condition :
//      _blobPoidsFautif = null;      ← le témoin est EFFACÉ de la RAM
//
//  Le magasin rend `false` SANS lever (c'est son comportement réel). L'écriture
//  était donc tenue pour réussie alors que rien n'était sur le disque, ET le
//  seul exemplaire restant du blob fautif disparaissait de la mémoire : le
//  témoin était DÉFINITIVEMENT perdu. C'est exactement « une compensation
//  refusée laisse un état incohérent ».
//
//  ── CE QUE LE CORRECTIF CHANGE ───────────────────────────────────────────
//  Les deux sites passent par `_ecrireOuLeve`, qui LÈVE sur refus. Le `catch`
//  préexistant conserve alors le témoin en mémoire pour le cycle suivant —
//  le contrat que la branche `catch` énonçait déjà (« il sera réessayé au
//  prochain cycle. Rien n'est perdu ») et que le code ne tenait pas.
//
//  ⚠️ AUCUNE FORMULE, AUCUN POIDS, AUCUN SEUIL, AUCUNE PURGE : seul le
//     compte-rendu d'une écriture refusée change. Le contenu écrit et son
//     format sont identiques (`encoderPreservation`), la clé est la même.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/preservation_donnees.dart';

import 'support/store_refuseur.dart';

const String _clePoids = 'ia_poids_v3';
const String _cleSeuils = 'ia_seuils_v1';
const String _clePoidsFautif = 'ia_poids_fautif_v1';
const String _cleSeuilsFautif = 'ia_seuils_fautif_v1';

/// Blob de poids illisible (JSON tronqué) → déclenche la préservation.
const String _blobPoidsTronque = '{"forme":0.5,"gains":0.1,"record":0.9';

/// Blob de seuils illisible.
const String _blobSeuilsTronque = '{"confiance":[80,60';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final ia = IaMemoryService.instance;

  /// Déclencheur PUBLIC RÉEL de `_save()`, sans effet métier :
  /// `mettreAJourStatsTypes([])` recalcule des stats vides puis `await _save()`.
  Future<void> declencherSave() =>
      ia.mettreAJourStatsTypes(<Map<String, dynamic>>[]);

  late StoreRefuseur store;

  setUp(() {
    store = installerStoreRefuseur();
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  T1 — REFUS de la clé de préservation des POIDS
  //
  //  AVANT correctif : l'écriture était crue réussie, `_blobPoidsFautif` était
  //  mis à null, et le témoin n'existait plus NI sur le disque, NI en mémoire.
  // ═════════════════════════════════════════════════════════════════════════

  test('T1 — poids : la préservation REFUSÉE n\'efface pas le témoin', () async {
    store
      ..valeurs['flutter.$_clePoids'] = _blobPoidsTronque
      ..refuser(<String>[_clePoidsFautif]);

    await ia.recharger();

    // Le blob fautif est bien détecté et mémorisé (état attendu avant le save).
    expect(ia.anomaliesRestaurationPoids, isNotEmpty);

    await declencherSave();

    // ★ LA GARANTIE : le refus n'a pas fait disparaître le témoin.
    expect(ia.poidsFautifPreserve, isTrue,
        reason: 'après un refus du magasin, le témoin doit RESTER en mémoire '
            'pour être réessayé — AVANT correctif il était effacé');
    expect(store.contient(_clePoidsFautif), isFalse,
        reason: 'le magasin a refusé : rien ne doit être sur le disque');

    // Et le refus a été COMPTÉ, pas absorbé en silence.
    expect(ia.nbRefuseesStockage, greaterThan(0),
        reason: 'un refus doit être compté et observable');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  T2 — LE TÉMOIN SURVIT AU REFUS PUIS EST ÉCRIT QUAND LE MAGASIN ACCEPTE
  // ═════════════════════════════════════════════════════════════════════════

  test('T2 — poids : après un refus, un second cycle réussi écrit le témoin',
      () async {
    store
      ..valeurs['flutter.$_clePoids'] = _blobPoidsTronque
      ..refuser(<String>[_clePoidsFautif]);

    await ia.recharger();
    await declencherSave();

    expect(ia.poidsFautifPreserve, isTrue,
        reason: 'le témoin doit avoir survécu au refus');

    // Le magasin redevient coopératif : le cycle suivant écrit le journal.
    store.accepter(<String>[_clePoidsFautif]);
    await declencherSave();

    expect(store.contient(_clePoidsFautif), isTrue,
        reason: 'le témoin conservé doit enfin être persisté');
    final List<EntreePreservation>? entrees = decoderPreservation(
        store.valeurs['flutter.$_clePoidsFautif'] as String?, _clePoids);
    expect(entrees, isNotNull,
        reason: 'le journal doit être décodable par la production');
    expect(entrees!.single.texte, _blobPoidsTronque,
        reason: 'le texte fautif doit être restitué OCTET POUR OCTET');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  T3 — REFUS de la clé de préservation des SEUILS
  // ═════════════════════════════════════════════════════════════════════════

  test('T3 — seuils : la préservation REFUSÉE n\'efface pas le témoin',
      () async {
    store
      ..valeurs['flutter.$_cleSeuils'] = _blobSeuilsTronque
      ..refuser(<String>[_cleSeuilsFautif]);

    await ia.recharger();

    await declencherSave();

    expect(ia.seuilsFautifPreserve, isTrue,
        reason: 'après un refus du magasin, le témoin des seuils doit RESTER '
            'en mémoire — AVANT correctif il était effacé');
    expect(store.contient(_cleSeuilsFautif), isFalse,
        reason: 'le magasin a refusé : rien ne doit être sur le disque');
    expect(ia.nbRefuseesStockage, greaterThan(0));
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  T4 — NOMINAL : quand le magasin accepte, la préservation écrit toujours
  //       (aucune régression du comportement existant)
  // ═════════════════════════════════════════════════════════════════════════

  test('T4 — nominal : magasin coopératif ⇒ le témoin est écrit et libéré',
      () async {
    store.valeurs['flutter.$_clePoids'] = _blobPoidsTronque;

    await ia.recharger();
    await declencherSave();

    expect(store.contient(_clePoidsFautif), isTrue,
        reason: 'le comportement historique doit être intact');
    expect(ia.poidsFautifPreserve, isFalse,
        reason: 'une fois écrit, le témoin est libéré de la mémoire');
    final List<EntreePreservation>? entrees = decoderPreservation(
        store.valeurs['flutter.$_clePoidsFautif'] as String?, _clePoids);
    expect(entrees!.single.texte, _blobPoidsTronque);
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  T5 — GARDES STRUCTURELLES : plus aucune écriture de préservation
  //       n'ignore son booléen
  // ═════════════════════════════════════════════════════════════════════════

  test('T5 — aucun `prefs.setString` de préservation sans contrôle', () async {
    final String src =
        await _source('lib/services/ia_memory_service.dart');
    expect(src.contains('_poidsFautifKey, encoderPreservation'), isTrue);
    expect(src.contains('_seuilsFautifKey, encoderPreservation'), isTrue);
    // Les deux sites passent par le helper qui LÈVE sur refus.
    expect(src.contains('await _ecrireOuLeve(\n                  prefs, _poidsFautifKey'),
        isTrue,
        reason: 'la préservation des poids doit contrôler le booléen');
    expect(
        src.contains('await _ecrireOuLeve(\n                  prefs, _seuilsFautifKey'),
        isTrue,
        reason: 'la préservation des seuils doit contrôler le booléen');
    // Aucune écriture directe résiduelle sur ces deux clés.
    expect(src.contains('prefs.setString(\n                  _poidsFautifKey'), isFalse);
    expect(src.contains('prefs.setString(\n                  _seuilsFautifKey'), isFalse);
  });
}

/// Lit un fichier source du dépôt (garde structurelle).
Future<String> _source(String chemin) async {
  final File f = File(chemin);
  expect(f.existsSync(), isTrue, reason: 'source introuvable : $chemin');
  return f.readAsString();
}
