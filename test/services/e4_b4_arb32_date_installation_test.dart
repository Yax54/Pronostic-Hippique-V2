// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 1 — ARB-32
//  LA DATE D'INSTALLATION : DISTINGUER LES CINQ SITUATIONS
//
//  MESURES QUI FONDENT CE FICHIER (relevées avant d'écrire une ligne de test) :
//    T1 première installation réelle → init() écrit la date du jour. LÉGITIME.
//    T2 restauration AVEC date        → '2023-03-15' CONSERVÉE, ageJours=1361.
//    T3 sauvegarde SANS la clé        → date INVENTÉE (ageJours=0) et ÉCRITE
//                                        dans le stockage restauré.
//    T4 rollback                      → date authentique RESTAURÉE.
//
//  ⚠️ LE DÉFAUT T3 EST RÉEL ET N'EST PAS CORRIGÉ ICI.
//     ARB-32 §3 n'autorise pas la modification du comportement de `init()`,
//     et le contrat historique ne dit pas ce qu'il faut faire d'une sauvegarde
//     sans date. Le coordinateur DÉTECTE le cas et le REMONTE, sans changer
//     le service. C'est cet arbitrage qui reste à rendre.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/backup_service.dart';
import 'package:pronostic_hippique/services/coordinateur_resynchronisation_ram.dart';
import 'package:pronostic_hippique/services/ia_personality_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final svc = IaPersonalityService.instance;
  final coord = CoordinateurResynchronisationRam.instance;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  Future<String?> dateDisque() async {
    final sp = await SharedPreferences.getInstance();
    return sp.getString('ia_date_installation');
  }

  test('H1 — PREMIÈRE INSTALLATION RÉELLE : la date est écrite, c\'est le '
      'contrat historique', () async {
    expect(await dateDisque(), isNull);

    // ★ ARB-33 — le mode doit être EXPLICITE pour obtenir le comportement de
    // première installation : le défaut est désormais prudent (ne rien écrire).
    await IaPersonalityService.init(
      mode: ModeInitPersonnalite.premiereInstallation,
    );

    // Ce cas est LÉGITIME et ne doit pas être confondu avec une restauration.
    expect(await dateDisque(), isNotNull);
    expect(svc.ageEnJours, 0);
  });

  test('H2 — RESTAURATION AVEC DATE AUTHENTIQUE : la date est CONSERVÉE, '
      'jamais remplacée', () async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString('ia_date_installation', '2023-03-15T00:00:00.000');

    await IaPersonalityService.init(
      mode: ModeInitPersonnalite.apresRestauration,
    );

    // ⚠️ Exigence centrale d'ARB-32 : une date authentique présente dans les
    // données restaurées doit être conservée TELLE QUELLE.
    expect(svc.dateInstall.toIso8601String(), '2023-03-15T00:00:00.000');
    expect(await dateDisque(), '2023-03-15T00:00:00.000');
    expect(svc.ageEnJours, greaterThan(1000),
        reason: 'l\'âge doit refléter la date restaurée, pas la date du jour');
  });

  test('H3 — [TRANSFORMÉ PAR ARB-33] SAUVEGARDE ANCIENNE SANS LA CLÉ : la date '
      'n\'est PLUS inventée et RIEN n\'est écrit', () async {
    // ⚠️ CE TEST VALIDAIT LE DÉFAUT. ARB-33 a refusé de le reporter :
    //    « Ne plus considérer H3 comme un défaut acceptable simplement parce
    //    qu'il est signalé. » Les assertions qui décrivaient l'ancien
    //    comportement (âge = 0, clé réécrite) sont donc INVERSÉES, et le
    //    scénario complet est rejoué dans e4_b4_arb33_..._test.dart (J3).
    final sp = await SharedPreferences.getInstance();
    await sp.setString('ia_date_installation', '2023-03-15T00:00:00.000');
    await IaPersonalityService.init(mode: ModeInitPersonnalite.rechargement);
    expect(svc.ageEnJours, greaterThan(1000));

    // La restauration installe une sauvegarde SANS la clé.
    await sp.remove('ia_date_installation');

    await IaPersonalityService.init(
      mode: ModeInitPersonnalite.apresRestauration,
    );

    // ARB-33 : aucune date inventée…
    expect(svc.dateInstallConnue, isFalse,
        reason: 'une restauration ne doit pas être assimilée à une première '
            'installation');
    expect(svc.ageEnJoursOuNull, isNull,
        reason: 'une ancienneté inconnue ne vaut PAS zéro jour');
    // …et AUCUNE écriture dans le stockage restauré.
    expect(await dateDisque(), isNull,
        reason: 'le stockage restauré ne doit pas être MODIFIÉ');
  });

  test('H4 — ROLLBACK TECHNIQUE : la date authentique est RESTAURÉE', () async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString('ia_date_installation', '2023-03-15T00:00:00.000');
    await IaPersonalityService.init(mode: ModeInitPersonnalite.rechargement);

    // Passage par l'état dégradé (comme un rollback en deux temps).
    await sp.remove('ia_date_installation');
    await IaPersonalityService.init(mode: ModeInitPersonnalite.apresRollback);
    // ★ ARB-33 : l'absence est CONSERVÉE, pas remplacée par un zéro jour.
    expect(svc.dateInstallConnue, isFalse);

    // Retour à l'état authentique.
    await sp.setString('ia_date_installation', '2023-03-15T00:00:00.000');
    await IaPersonalityService.init(mode: ModeInitPersonnalite.apresRollback);

    expect(svc.dateInstall.toIso8601String(), '2023-03-15T00:00:00.000');
    expect(svc.ageEnJours, greaterThan(1000),
        reason: 'un rollback ne doit pas laisser la date inventée');
  });

  test('H5 — le COORDINATEUR détecte le cas et le REMONTE, sans invalider un '
      'bilan par ailleurs sain', () async {
    final sp = await SharedPreferences.getInstance();
    await sp.remove('ia_date_installation');

    final bilan = await coord.resynchroniser(motif: 'H5');

    // ⚠️ DISTINCTION ARB-32 §4 : « donnée légitimement absente » n'est PAS
    // « donnée corrompue ». Le cas est REMONTÉ sans faire échouer le bilan —
    // une première version le comptait comme un échec, ce qui présentait
    // toute restauration de sauvegarde ancienne comme un échec (mesuré).
    expect(bilan.avertissements, isNotEmpty,
        reason: 'l\'absence de date doit rester VISIBLE');
    expect(
      bilan.avertissements.any((a) => a.contains('ia_date_installation')),
      isTrue,
      reason: 'avertissements: ${bilan.avertissements}',
    );
    expect(bilan.reussi, isTrue,
        reason: 'une donnée légitimement absente ne doit pas transformer un '
            'succès en échec — bilan: $bilan');
  });

  test('H6 — quand la date EST restaurée, aucun avertissement n\'est émis',
      () async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString('ia_date_installation', '2023-03-15T00:00:00.000');

    final bilan = await coord.resynchroniser(motif: 'H6');

    expect(
      bilan.avertissements.any((a) => a.contains('ia_date_installation')),
      isFalse,
      reason: 'une date authentique ne doit rien déclencher : '
          '${bilan.avertissements}',
    );
  });

  // ─────────────────────────────────────────────────────────────────────────
  //  H7/H8 — LE VERDICT LISIBLE PAR L'APPELANT (ARB-32 §4)
  //
  //  ⚠️ CES DEUX TESTS MESURENT UNE ERREUR RÉELLE QUE J'AI INTRODUITE.
  //     En propageant les avertissements dans `avertissementMemoire`,
  //     j'avais laissé le getter `memoireResynchronisee` dériver de
  //     `avertissementMemoire == null`. Conséquence : une restauration
  //     PARFAITEMENT SAINE mais porteuse d'un simple avertissement aurait
  //     répondu « mémoire NON resynchronisée » — un faux négatif.
  //     Inversement, et c'est plus grave, les deux sites d'appel
  //     n'alimentaient pas `_memoireEnEchec` : un ÉCHEC RÉEL répondait
  //     « resynchronisée ». Les deux notions sont désormais séparées.
  // ─────────────────────────────────────────────────────────────────────────

  test('H7 — un ÉCHEC de resynchronisation répond « NON resynchronisée »',
      () {
    final resultat = ImportResult(
      succes: true,
      avertissementMemoire: 'IaBadgesService: ÉCHEC (exception)',
      avertissementsMemoire: const <String>[],
      memoireEnEchec: true,
    );

    expect(resultat.memoireResynchronisee, isFalse,
        reason: 'un échec ne doit jamais être présenté comme un accord');
    // `succes` reste inchangé : les données persistantes SONT restaurées.
    expect(resultat.succes, isTrue);
  });

  test('H8 — un simple AVERTISSEMENT ne fait pas d\'une restauration saine un '
      'échec', () {
    final resultat = ImportResult(
      succes: true,
      avertissementMemoire: 'personnalité: ia_date_installation absente',
      avertissementsMemoire: const <String>[
        'personnalité: ia_date_installation absente',
      ],
      memoireEnEchec: false,
    );

    expect(resultat.memoireResynchronisee, isTrue,
        reason: 'une donnée légitimement absente n\'est pas un échec');
    expect(resultat.avertissementsMemoire, hasLength(1),
        reason: 'l\'avertissement doit rester LISIBLE par l\'appelant');
    expect(resultat.avertissementMemoire, isNotNull);
  });
}
