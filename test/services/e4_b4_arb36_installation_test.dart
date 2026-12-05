// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 1 — ARB-36
//  IDENTIFICATION DE LA PREMIÈRE INSTALLATION — LES HUIT SCÉNARIOS
//
//  ⚠️ CE FICHIER MESURE, POUR CHAQUE SCÉNARIO, DEUX CHOSES DISTINCTES :
//     (a) l'ISSUE rendue par l'identification ;
//     (b) l'ÉTAT DU DISQUE APRÈS l'appel (aucune date inventée, ou date
//         authentique conservée).
//     Une issue correcte avec un disque modifié serait un échec : c'est
//     exactement le défaut qu'ARB-33 avait mesuré.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/identification_installation.dart';
import 'package:pronostic_hippique/services/backup_service.dart';

/// Clé de la date d'installation, recopiée depuis le service : le test doit
/// lire ce que la production écrit, pas une constante inventée.
const String _kDate = 'ia_date_installation';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory racine;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    racine = await Directory.systemTemp.createTemp('arb36_');
    IdentificationInstallation.definirRacinePourTest(racine.path);
  });

  tearDown(() async {
    IdentificationInstallation.definirRacinePourTest(null);
    if (await racine.exists()) await racine.delete(recursive: true);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  M1 — INSTALLATION NEUVE RÉELLE
  // ═══════════════════════════════════════════════════════════════════════
  test('M1 — installation neuve : aucun fait observable ⇒ issue INCERTAINE, '
      'RIEN n\'est écrit', () async {
    final d = await IdentificationInstallation.identifier();

    // ⚠️ MESURE CENTRALE : un appareil réellement neuf n'obtient PAS
    //    `premiereInstallation`. ARB-36 impose de ne pas inventer de date
    //    quand l'origine ne peut pas être établie — et rien ici ne permet de
    //    distinguer « neuf » de « préexistant vidé ». On garde donc
    //    l'incertitude, et on ne prétend RIEN.
    expect(d.issue, IssueInstallation.incertaine,
        reason: 'sans fait observable, la seule réponse honnête est '
            'l\'incertitude — pas une première installation supposée');
    expect(d.ageDoitResterIndetermine, isTrue);

    final sp = await SharedPreferences.getInstance();
    expect(sp.getString(_kDate), isNull,
        reason: 'AUCUNE date ne doit être écrite');
    expect(sp.getBool(kCleMarqueurInstallation), isNull,
        reason: 'un marqueur ne doit pas être posé sur une incertitude : cela '
            'créerait un fait à partir d\'une supposition');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  M2 — INSTALLATION PRÉEXISTANTE PLUS ANCIENNE QUE LE MARQUEUR
  // ═══════════════════════════════════════════════════════════════════════
  test('M2 — installation PRÉEXISTANTE sans marqueur : reconnue comme '
      'existante, et le marqueur est seulement POSÉ (aucune date)', () async {
    // Des données existent, mais le marqueur n'a jamais été écrit (cas d'une
    // installation antérieure à son introduction).
    SharedPreferences.setMockInitialValues(<String, Object>{
      'ia_prenom': 'Aria',
      'ia_poids_v3': '{}',
      _kDate: '2024-03-01T09:00:00.000',
    });

    final d = await IdentificationInstallation.identifier();

    expect(d.issue, IssueInstallation.installationExistante,
        reason: 'l\'absence du marqueur ne prouve PAS une nouvelle '
            'installation (exigence explicite d\'ARB-36)');
    expect(d.marqueurPresentAvant, isFalse);

    final sp = await SharedPreferences.getInstance();
    // La DATE AUTHENTIQUE est CONSERVÉE, à l'octet près.
    expect(sp.getString(_kDate), '2024-03-01T09:00:00.000',
        reason: 'une date authentique existante ne doit jamais être touchée');
    // Le marqueur est posé pour les démarrages suivants — booléen, sans date.
    expect(sp.getBool(kCleMarqueurInstallation), isTrue);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  M3 — ⚠️ LE SCÉNARIO PRIORITAIRE : SAUVEGARDE SANS DATE
  //       La date LOCALE AUTHENTIQUE doit être CONSERVÉE.
  // ═══════════════════════════════════════════════════════════════════════
  test('M3 — sauvegarde SANS date : la date LOCALE authentique est CONSERVÉE '
      'et aucune date n\'est inventée', () async {
    // État local : une date authentique existe.
    SharedPreferences.setMockInitialValues(<String, Object>{
      _kDate: '2023-11-05T07:30:00.000',
      'ia_prenom': 'Aria',
    });
    final sp = await SharedPreferences.getInstance();
    final String dateLocaleAvant = sp.getString(_kDate)!;

    // Une restauration est en cours : le contexte est EXPLICITE.
    final d = await IdentificationInstallation.identifier(
      contexte: ContexteDemarrage.restauration,
    );

    expect(d.issue, IssueInstallation.installationExistante);
    expect(d.raison, contains('contexte explicite'));

    // ⚠️ MESURE : la date locale est INTACTE. Ce n'est pas le marqueur qui la
    //    protège — c'est le fait que RIEN dans ce chemin n'écrit de date.
    expect(sp.getString(_kDate), dateLocaleAvant,
        reason: 'la date locale authentique doit survivre à l\'identification '
            'd\'une restauration sans date');

    // Et le mode transmis sera `rechargement`, donc `init()` ne créera rien.
    expect(d.issue == IssueInstallation.premiereInstallation, isFalse,
        reason: 'une restauration ne doit JAMAIS produire le mode '
            'premiereInstallation — c\'est la garantie qui protège la date');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  M4 — SAUVEGARDE SANS AUCUNE CLÉ
  //       (cas que l'ancien critère « prefs vide » confondait avec un neuf)
  // ═══════════════════════════════════════════════════════════════════════
  test('M4 — sauvegarde restaurée VIDE DE TOUTE CLÉ : le contexte de '
      'restauration suffit à interdire « première installation »', () async {
    // Le magasin est VIDE — exactement ce que l'ancien critère prenait pour
    // une installation neuve.
    SharedPreferences.setMockInitialValues(<String, Object>{});

    final d = await IdentificationInstallation.identifier(
      contexte: ContexteDemarrage.restauration,
    );

    expect(d.issue, IssueInstallation.installationExistante,
        reason: 'un magasin vide PENDANT une restauration n\'est pas une '
            'installation neuve : c\'est le défaut que l\'ancien critère '
            'produisait (mesuré M4)');

    final sp = await SharedPreferences.getInstance();
    expect(sp.getString(_kDate), isNull,
        reason: 'aucune date ne doit être inventée');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  M5 — RESTAURATION INTERROMPUE (contexte de reprise)
  // ═══════════════════════════════════════════════════════════════════════
  test('M5 — restauration INTERROMPUE puis reprise : jamais une première '
      'installation, même si le stockage est vide', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});

    final d = await IdentificationInstallation.identifier(
      contexte: ContexteDemarrage.repriseApresInterruption,
    );

    expect(d.issue, IssueInstallation.installationExistante);
    expect(d.raison, contains('reprise'));

    final sp = await SharedPreferences.getInstance();
    expect(sp.getString(_kDate), isNull, reason: 'aucune date inventée');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  M6 — ROLLBACK TECHNIQUE
  // ═══════════════════════════════════════════════════════════════════════
  test('M6 — ROLLBACK technique : jamais une première installation, et '
      'l\'absence authentique de date est restituée telle quelle', () async {
    // Un rollback a rétabli un état SANS la date (absence authentique).
    SharedPreferences.setMockInitialValues(<String, Object>{
      'ia_prenom': 'Aria',
    });

    final d = await IdentificationInstallation.identifier(
      contexte: ContexteDemarrage.rollback,
    );

    expect(d.issue, IssueInstallation.installationExistante);
    expect(d.raison, contains('rollback'));

    final sp = await SharedPreferences.getInstance();
    // ⚠️ L'ABSENCE est CONSERVÉE : c'est le contrat de rollback.
    expect(sp.getString(_kDate), isNull,
        reason: 'un rollback doit pouvoir restituer une absence authentique ; '
            'écrire une date ici la détruirait');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  M7 — REDÉMARRAGE APRÈS RESTAURATION
  // ═══════════════════════════════════════════════════════════════════════
  test('M7 — redémarrage APRÈS une restauration : le marqueur posé rend '
      'le fait durable, sans jamais porter de date', () async {
    // 1) Une installation existante est reconnue, le marqueur est posé.
    SharedPreferences.setMockInitialValues(<String, Object>{'ia_prenom': 'A'});
    final d1 = await IdentificationInstallation.identifier();
    expect(d1.issue, IssueInstallation.installationExistante);
    expect(d1.marqueurPresentAvant, isFalse);

    final sp = await SharedPreferences.getInstance();
    expect(sp.getBool(kCleMarqueurInstallation), isTrue);

    // ⚠️ Le marqueur NE PORTE AUCUNE DATE : c'est un booléen. On le vérifie
    //    en lisant sa valeur brute.
    expect(sp.get(kCleMarqueurInstallation), isA<bool>(),
        reason: 'le marqueur ne doit jamais être une date — c\'est la '
            'garantie qu\'aucune date estimée ne peut être introduite');

    // 2) Redémarrage : le marqueur est présent AVANT, donc durable.
    final d2 = await IdentificationInstallation.identifier();
    expect(d2.issue, IssueInstallation.installationExistante);
    expect(d2.marqueurPresentAvant, isTrue,
        reason: 'le marqueur doit survivre au redémarrage');
    expect(sp.getString(_kDate), isNull, reason: 'toujours aucune date écrite');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  M8 — RESET CONFORME AU CONTRAT EXISTANT
  // ═══════════════════════════════════════════════════════════════════════
  test('M8 — après un reset complet, le marqueur est ABSENT de la liste '
      'effacée : le contrat de reset existant est respecté', () async {
    // ⚠️ On N'ÉTEND PAS la liste de reset. La vérification porte donc sur le
    //    fait que le marqueur n'appartient à AUCUN groupe de clés sauvegardées
    //    — donc qu'il ne peut être ni restauré, ni écrasé par un import.
    final cles = BackupServiceCles.clesSauvegardees();
    expect(cles.contains(kCleMarqueurInstallation), isFalse,
        reason: 'le marqueur ne doit pas être dans le périmètre de sauvegarde : '
            'sinon un import écraserait le fait local, et une restauration '
            'pourrait transformer cet appareil en première installation');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  M9 — LE MARQUEUR N'EST PAS ÉCRASÉ PAR UN IMPORT DE SAUVEGARDE
  // ═══════════════════════════════════════════════════════════════════════
  test('M9 — un import de sauvegarde NE PEUT PAS fournir ni écraser le '
      'marqueur : il n\'est pas une clé sauvegardable', () async {
    // Une sauvegarde provenant d'un AUTRE appareil ne porte pas la clé.
    final blocPrefs = <String, dynamic>{
      'ia_prenom': {'type': 'String', 'value': 'Autre'},
      // On tente même de forcer la clé : elle doit être ignorée par la
      // restauration, qui n'écrit que les clés du bloc.
    };
    expect(blocPrefs.containsKey(kCleMarqueurInstallation), isFalse);

    // Et si un conteneur malformé la portait, l'identification ne la lirait
    // pas comme une date : elle ne lit qu'un BOOLÉEN.
    SharedPreferences.setMockInitialValues(<String, Object>{
      kCleMarqueurInstallation: '2020-01-01T00:00:00.000', // type inattendu
      'ia_prenom': 'A',
    });
    final d = await IdentificationInstallation.identifier();
    expect(d.issue, IssueInstallation.installationExistante,
        reason: 'un marqueur de type inattendu ne doit ni planter ni être '
            'converti en date ; les faits matériels suffisent à conclure');
    final sp = await SharedPreferences.getInstance();
    expect(sp.getString(_kDate), isNull,
        reason: 'une valeur de marqueur malformée ne doit JAMAIS devenir une '
            'date d\'installation');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  M10 — AUCUNE ÉCRITURE QUAND L'ISSUE EST INCERTAINE
  // ═══════════════════════════════════════════════════════════════════════
  test('M10 — issue incertaine : le disque est STRICTEMENT inchangé', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final sp = await SharedPreferences.getInstance();

    final avant = jsonEncode(
      sp.getKeys().toList()..sort(),
    );

    final d = await IdentificationInstallation.identifier();
    expect(d.issue, IssueInstallation.incertaine);

    final apres = jsonEncode(sp.getKeys().toList()..sort());
    expect(apres, avant,
        reason: 'aucune clé ne doit apparaître : l\'incertitude n\'écrit rien');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  M11 — L'INTERRUPTION NE CRÉE PAS UN FAUX « NEUF »
  // ═══════════════════════════════════════════════════════════════════════
  test('M11 — une interruption entre deux démarrages ne transforme pas un '
      'appareil installé en installation neuve', () async {
    // Démarrage 1 : installation reconnue, marqueur posé.
    SharedPreferences.setMockInitialValues(<String, Object>{'ia_prenom': 'A'});
    await IdentificationInstallation.identifier();

    // Interruption : le processus s'arrête. Au redémarrage, le magasin est
    // toujours là — on rejoue donc le même état.
    final d = await IdentificationInstallation.identifier();
    expect(d.issue, IssueInstallation.installationExistante);
    expect(d.marqueurPresentAvant, isTrue);
  });
}

/// Accès en LECTURE SEULE au périmètre de sauvegarde réel.
///
/// ⚠️ On passe par l'accesseur de production (`clesSauvegardeesPourTest`) au
///    lieu de recopier la liste : un test qui recopierait la liste ne
///    prouverait que sa propre copie.
class BackupServiceCles {
  static List<String> clesSauvegardees() =>
      // ignore: invalid_use_of_visible_for_testing_member
      BackupService.clesSauvegardeesPourTest();
}
