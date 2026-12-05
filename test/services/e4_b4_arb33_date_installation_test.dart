// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 1 — ARB-33 (remplace et complète les tests H d'ARB-32)
//  LA DATE D'INSTALLATION : CINQ SITUATIONS, VÉRIFIÉES PAR LEUR COMPORTEMENT
//
//  ⚠️ CE QUE CE FICHIER VÉRIFIE, ET QUE LE PRÉCÉDENT NE VÉRIFIAIT PAS.
//
//    Les tests H d'ARB-32 se contentaient de constater qu'un AVERTISSEMENT
//    était émis. Ils laissaient donc le défaut en place : la date était
//    inventée ET persistée, et il suffisait de la signaler. ARB-33 exige de
//    vérifier le COMPORTEMENT FINAL :
//      · la clé est-elle écrite, ou pas ?
//      · la date authentique est-elle CONSERVÉE à l'identique ?
//      · l'absence authentique est-elle restituée TELLE QUELLE ?
//      · l'ancienneté inconnue est-elle distinguée d'un zéro jour ?
//
//  DÉFAUT MESURÉ AVANT CORRECTION (rappel) :
//    `init()` : `if (installStr == null) { prefs.setString(key, now); }`
//    → une sauvegarde ANCIENNE sans la clé produisait une date du jour,
//      ÉCRITE dans le stockage restauré, et `ageEnJours == 0`.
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

  // ─────────────────────────────────────────────────────────────────────────
  //  J1 — PREMIÈRE INSTALLATION RÉELLE : LE CONTRAT HISTORIQUE EST PRÉSERVÉ
  // ─────────────────────────────────────────────────────────────────────────
  test('J1 — première installation réelle : la date du jour EST écrite '
      '(comportement historique intact)', () async {
    expect(await dateDisque(), isNull);

    await IaPersonalityService.init(
      mode: ModeInitPersonnalite.premiereInstallation,
    );

    // ⚠️ Le comportement historique doit rester EXACTEMENT celui d'avant.
    expect(await dateDisque(), isNotNull,
        reason: 'une vraie première installation DOIT enregistrer la date');
    expect(svc.dateInstallConnue, isTrue);
    expect(svc.ageEnJours, 0);
    expect(svc.ageLabel, 'Née aujourd\'hui');
  });

  // ─────────────────────────────────────────────────────────────────────────
  //  J2 — RESTAURATION AVEC DATE AUTHENTIQUE : CONSERVÉE À L'IDENTIQUE
  // ─────────────────────────────────────────────────────────────────────────
  test('J2 — restauration avec date authentique : la date est CONSERVÉE '
      'au caractère près', () async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString('ia_date_installation', '2023-03-15T00:00:00.000');

    await IaPersonalityService.init(
      mode: ModeInitPersonnalite.apresRestauration,
    );

    expect(svc.dateInstall.toIso8601String(), '2023-03-15T00:00:00.000');
    expect(await dateDisque(), '2023-03-15T00:00:00.000',
        reason: 'le stockage restauré ne doit pas être réécrit');
    expect(svc.ageEnJours, greaterThan(1000),
        reason: 'l\'âge doit refléter la date RESTAURÉE');
    expect(svc.ageLabel, isNot('Née aujourd\'hui'));
  });

  // ─────────────────────────────────────────────────────────────────────────
  //  J3 — LE CŒUR D'ARB-33 : SAUVEGARDE ANCIENNE SANS LA CLÉ
  // ─────────────────────────────────────────────────────────────────────────
  test('J3 — sauvegarde ancienne SANS la clé : AUCUNE date n\'est inventée '
      'et RIEN n\'est écrit dans le stockage restauré', () async {
    final sp = await SharedPreferences.getInstance();
    // État antérieur : l'utilisateur avait une date.
    await sp.setString('ia_date_installation', '2023-03-15T00:00:00.000');
    await IaPersonalityService.init(mode: ModeInitPersonnalite.rechargement);
    expect(svc.ageEnJours, greaterThan(1000));

    // La restauration installe une sauvegarde ANCIENNE, sans la clé.
    await sp.remove('ia_date_installation');

    await IaPersonalityService.init(
      mode: ModeInitPersonnalite.apresRestauration,
    );

    // ⚠️ EXIGENCE CENTRALE D'ARB-33 — LES TROIS ASSERTIONS COMPTENT.
    expect(await dateDisque(), isNull,
        reason: 'AUCUNE date ne doit être écrite : le stockage restauré doit '
            'rester tel que la sauvegarde l\'a laissé');
    expect(svc.dateInstallConnue, isFalse,
        reason: 'la date est INDÉTERMINÉE, pas inventée');
    expect(svc.ageEnJoursOuNull, isNull,
        reason: 'une ancienneté inconnue ne doit PAS valoir zéro');
    expect(svc.ageLabel, 'ancienneté inconnue',
        reason: 'l\'absence doit être DITE, pas maquillée en « née aujourd\'hui »');
  });

  // ─────────────────────────────────────────────────────────────────────────
  //  J4 — ROLLBACK : L'ABSENCE AUTHENTIQUE EST RESTITUÉE
  // ─────────────────────────────────────────────────────────────────────────
  test('J4 — rollback technique : la date authentique est RESTITUÉE, et une '
      'absence authentique le reste', () async {
    final sp = await SharedPreferences.getInstance();

    // 1. État A : date authentique.
    await sp.setString('ia_date_installation', '2023-03-15T00:00:00.000');
    await IaPersonalityService.init(mode: ModeInitPersonnalite.rechargement);
    expect(svc.ageEnJours, greaterThan(1000));

    // 2. État B : sauvegarde sans la clé (le rollback passe par cet état).
    await sp.remove('ia_date_installation');
    await IaPersonalityService.init(mode: ModeInitPersonnalite.apresRestauration);
    expect(svc.dateInstallConnue, isFalse);
    expect(await dateDisque(), isNull, reason: 'état B n\'a rien inventé');

    // 3. RETOUR À A.
    await sp.setString('ia_date_installation', '2023-03-15T00:00:00.000');
    await IaPersonalityService.init(mode: ModeInitPersonnalite.apresRollback);
    expect(svc.dateInstall.toIso8601String(), '2023-03-15T00:00:00.000');
    expect(svc.ageEnJours, greaterThan(1000));

    // 4. ROLLBACK VERS UN ÉTAT SANS DATE : l'absence doit être restituée.
    await sp.remove('ia_date_installation');
    await IaPersonalityService.init(mode: ModeInitPersonnalite.apresRollback);
    expect(await dateDisque(), isNull,
        reason: 'un rollback ne doit pas laisser une date inventée');
    expect(svc.dateInstallConnue, isFalse);
  });

  // ─────────────────────────────────────────────────────────────────────────
  //  J5 — LE COORDINATEUR N'ÉCRIT AUCUNE DONNÉE NOUVELLE INJUSTIFIÉE
  // ─────────────────────────────────────────────────────────────────────────
  test('J5 — la resynchronisation RAM n\'écrit AUCUNE date et le bilan reste '
      'un succès (donnée légitimement absente)', () async {
    final sp = await SharedPreferences.getInstance();
    await sp.remove('ia_date_installation');

    final bilan = await coord.resynchroniser(motif: 'J5');

    // ⚠️ LA VÉRIFICATION PORTE SUR LE STOCKAGE, PAS SUR UN MESSAGE.
    expect(await dateDisque(), isNull,
        reason: 'la resynchronisation ne doit RIEN écrire dans le stockage '
            'restauré — c\'est l\'exigence explicite d\'ARB-33 §2');

    // Et l'absence reste VISIBLE sans invalider un bilan par ailleurs sain.
    expect(bilan.avertissements.any((a) => a.contains('ia_date_installation')),
        isTrue, reason: 'avertissements: ${bilan.avertissements}');
    expect(bilan.reussi, isTrue,
        reason: 'une donnée légitimement absente n\'est pas un échec : $bilan');
  });

  // ─────────────────────────────────────────────────────────────────────────
  //  J6 — LA RESYNCHRONISATION NE REMPLACE PAS UNE DATE AUTHENTIQUE
  // ─────────────────────────────────────────────────────────────────────────
  test('J6 — la resynchronisation CONSERVE une date authentique et n\'émet '
      'aucun avertissement de date', () async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString('ia_date_installation', '2023-03-15T00:00:00.000');

    final bilan = await coord.resynchroniser(motif: 'J6');

    expect(await dateDisque(), '2023-03-15T00:00:00.000',
        reason: 'une date authentique ne doit pas être réécrite');
    expect(svc.dateInstall.toIso8601String(), '2023-03-15T00:00:00.000');
    expect(bilan.avertissements.any((a) => a.contains('ia_date_installation')),
        isFalse, reason: 'avertissements: ${bilan.avertissements}');
    expect(bilan.reussi, isTrue, reason: '$bilan');
  });

  // ─────────────────────────────────────────────────────────────────────────
  //  J7/J8 — LE VERDICT LISIBLE PAR L'APPELANT (ARB-32 §4, conservé)
  // ─────────────────────────────────────────────────────────────────────────
  test('J7 — un ÉCHEC de resynchronisation répond « NON resynchronisée »', () {
    final resultat = ImportResult(
      succes: true,
      avertissementMemoire: 'IaBadgesService: ÉCHEC (exception)',
      memoireEnEchec: true,
    );
    expect(resultat.memoireResynchronisee, isFalse);
    expect(resultat.succes, isTrue,
        reason: 'les données persistantes restent restaurées');
  });

  test('J8 — un simple AVERTISSEMENT ne fait pas d\'une restauration saine un '
      'échec', () {
    final resultat = ImportResult(
      succes: true,
      avertissementMemoire: 'personnalité: ia_date_installation absente',
      avertissementsMemoire: const <String>[
        'personnalité: ia_date_installation absente',
      ],
      memoireEnEchec: false,
    );
    expect(resultat.memoireResynchronisee, isTrue);
    expect(resultat.avertissementsMemoire, hasLength(1));
  });

  // ─────────────────────────────────────────────────────────────────────────
  //  J9 — DATE CORROMPUE : ON N'INVENTE PAS UN REPLI SILENCIEUX
  // ─────────────────────────────────────────────────────────────────────────
  test('J9 — une date CORROMPUE n\'est pas remplacée par la date du jour',
      () async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString('ia_date_installation', 'pas-une-date');

    await IaPersonalityService.init(mode: ModeInitPersonnalite.rechargement);

    // `DateTime.tryParse` échoue : la date reste INDÉTERMINÉE.
    // ⚠️ Avant ARB-33, `?? DateTime.now()` substituait la date du jour.
    expect(svc.dateInstallConnue, isFalse,
        reason: 'une date corrompue ne doit pas être remplacée par celle du '
            'jour : ce serait inventer une date');
    // La valeur fautive est LAISSÉE sur le disque, pour examen — on ne
    // l'écrase pas silencieusement.
    expect(await dateDisque(), 'pas-une-date');
  });
}
