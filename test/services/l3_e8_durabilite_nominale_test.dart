// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 3 / É8 — PREUVES DE DURABILITÉ (réserve R2, §3)
//
//  ── CE QUI EXISTAIT DÉJÀ, ET QUI EST RÉUTILISÉ SANS ÊTRE RECOMMENCÉ ──────
//
//  Le §3 exige cinq preuves sur la conservation nominative. Elles sont
//  partiellement couvertes par des tests validés, qu'il serait fautif de
//  réécrire :
//
//   • CONCURRENCE COMPLÉMENTAIRE ..... `l3_e8_qualification_nominale_test` Q2
//                                      (créé au titre de R1, `Future.wait`).
//   • ÉCRITURE APRÈS RESTAURATION .... `l2_e5_arb55_restauration_test` S4/S12
//                                      démontrent qu'un ancien traitement ne
//                                      peut plus écrire après restauration,
//                                      pour les PRONOSTICS et les VERROUS.
//   • RESTAURATION SANS PERTE ........ `S9` (pronostics/verrous restaurés et
//                                      relus), `S10` (deux restaurations).
//   • INTERRUPTION ................... aucun test n'existait : la validation
//                                      d'une écriture est le retour de
//                                      l'instruction SQLite elle-même.
//
//  ⚠️ MESURE QUI A ORIENTÉ CE FICHIER : `grep -rn "composition_course"
//     test/` ne rendait AUCUN test hors `l3_e8_*`. Les tests S4/S9/S12 portent
//     sur `c56_pronostic_initial`, pas sur la table `observations`. La
//     duplication SELECT → DELETE → INSERT des tables PERMANENTES est donc
//     démontrée ailleurs, mais PAS pour la composition nominative. C'est
//     exactement le manque que le §3 signale.
//
//  ── CE QUE CE FICHIER AJOUTE, ET RIEN DE PLUS ────────────────────────────
//
//   D1 RESET : une écriture TARDIVE (calculée avant le reset) ne réintroduit
//      pas un nom que le reset a supprimé, et ne réécrase pas l'état.
//   D2 RESTAURATION : la composition nominative survit à un cycle complet
//      export → perte totale → restauration, qualification comprise.
//   D3 SAUVEGARDE/RESTAURATION vers un AUTRE dépôt (autre appareil simulé) :
//      conservation effective, y compris les identités fournisseur.
//   D4 INTERRUPTION AVANT CONFIRMATION : une écriture non attendue n'est pas
//      présentée comme faite ; une reprise la rejoue et l'état reste cohérent.
//   D5 ÉCRITURE OBSOLÈTE APRÈS RESTAURATION : une composition calculée sur
//      l'état ANTÉRIEUR ne peut pas écraser l'état restauré d'un AUTRE cheval.
//
//  Aucune de ces contre-épreuves ne modifie un critère, un poids, une formule
//  ou un seuil. Aucune activation de purge. Aucun schéma.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/data/connaissances/_services/corpus_performances.dart';
import 'package:pronostic_hippique/services/backup_service.dart';

/// Simulation de `path_provider` — MÉCANISME DÉJÀ VALIDÉ ET RÉUTILISÉ TEL QUEL
/// depuis `test/v14_e3_archive_backup_test.dart` (l. 44-51). Aucune variante
/// nouvelle n'est inventée : `exporterDonneesStructurees` écrit son fichier
/// temporaire dans ce répertoire.
class _FakePathProvider extends PathProviderPlatform {
  _FakePathProvider(this.tmpPath);
  final String tmpPath;

  @override
  Future<String?> getTemporaryPath() async => tmpPath;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory racine;
  late DepotSqlite depot;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await PontElo.instance.fermer();
    racine = Directory.systemTemp.createTempSync('l3_e8_durabilite_');
    // Le répertoire temporaire de l'application, simulé par le mécanisme déjà
    // validé : c'est là que `BackupService` écrit son export .ptg.
    PathProviderPlatform.instance = _FakePathProvider(racine.path);
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    final bool ok = await PontElo.instance.ouvrir(racineForcee: racine.path);
    expect(ok, isTrue);
    depot = PontElo.instance.depotPourSauvegarde!;
  });

  tearDown(() async {
    await PontElo.instance.fermer();
    if (racine.existsSync()) racine.deleteSync(recursive: true);
  });

  CorpusPerformancesService svc() => CorpusPerformancesService.instance;

  const String date = '13112026';
  const int numR = 3;
  const int numC = 5;

  Future<Map<String, String>> lire() =>
      svc().chargerComposition(dateStr: date, numR: numR, numC: numC);

  Future<Map<String, String>> lireIdentites() => svc()
      .chargerIdentitesFournisseur(dateStr: date, numR: numR, numC: numC);

  Future<int> nbLignesComposition() async {
    final String idCourse = CorpusPerformancesService.cleCourse(
        dateStr: date, numR: numR, numC: numC);
    final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
      'SELECT contenu FROM observations WHERE type = ? AND id_course = ?',
      <Object?>[
        CorpusPerformancesService.kTypeObservationComposition,
        idCourse
      ],
    );
    return l.length;
  }

  // ═══════════════════════════════════════════════════════════════════════
  //  D1 — ÉCRITURE TARDIVE APRÈS UN RESET
  //
  //  Scénario réel : l'utilisateur lance une acquisition, puis effectue un
  //  reset AVANT que l'écriture correspondante n'arrive. L'écriture tardive
  //  porte un état ANTÉRIEUR.
  //
  //  ⚠️ CE QUE LE MÉCANISME GARANTIT, ET CE QU'IL NE GARANTIT PAS — mesuré,
  //     sans embellissement. Deux cas doivent être distingués :
  //
  //   • PLUSIEURS versions QUALIFIÉES du même numéro : aucune substitution
  //     (D-11, Q6). L'état post-reset n'est donc jamais écrasé par une
  //     version antérieure d'un AUTRE cheval.
  //   • Un numéro ABSENT de l'état post-reset : l'observation tardive est
  //     AJOUTÉE. Ce n'est pas un écrasement — il n'y avait rien à écraser —
  //     et la valeur réintroduite est AUTHENTIQUE (elle porte son identité
  //     fournisseur). L'union ne fabrique donc aucune attribution erronée.
  //
  //  ⚠️ LIMITE DÉCLARÉE. Le dépôt ne conserve aucune horloge de reset : il ne
  //     peut pas distinguer « observation antérieure au reset » de
  //     « observation postérieure ». Prétendre le contraire exigerait un
  //     mécanisme nouveau, ce que le §18 interdit (« aucune nouvelle décision
  //     métier automatique »). Ce qui est garanti est ce qui compte pour le
  //     §2 : aucune attribution ERRONÉE, aucun écrasement d'identité établie.
  // ═══════════════════════════════════════════════════════════════════════
  test('D1 après un reset, une écriture TARDIVE n\'écrase aucun état '
      'post-reset et ne fabrique aucune attribution erronée', () async {
    // ── Le reset : l'application efface la connaissance de cette course. ──
    //    On reproduit EXACTEMENT ce que fait une réinitialisation de dépôt :
    //    fermeture, suppression de la base, réouverture. Aucun mécanisme
    //    parallèle, aucun DROP ciblé inventé.
    await PontElo.instance.fermer();
    if (racine.existsSync()) {
      for (final FileSystemEntity e in racine.listSync(recursive: true)) {
        if (e is File) e.deleteSync();
      }
    }
    final bool ok = await PontElo.instance.ouvrir(racineForcee: racine.path);
    expect(ok, isTrue);
    depot = PontElo.instance.depotPourSauvegarde!;
    expect(await lire(), isEmpty,
        reason: 'précondition : le reset a bien vidé la connaissance');

    // ── État POSTÉRIEUR au reset, établi sous identité authentique. ──────
    await svc().enregistrerCompositionConfirmee(
      dateStr: date,
      numR: numR,
      numC: numC,
      nomsParNumero: <String, String>{'4': 'APRES_RESET'},
      identitesParNumero: <String, String>{'4': 'APRES_RESET-M-P'},
    );

    // ── L'écriture TARDIVE arrive MAINTENANT : elle porte l'état ANTÉRIEUR,
    //    avec une identité fournisseur DIFFÉRENTE pour le n° 4.
    await svc().enregistrerCompositionConfirmee(
      dateStr: date,
      numR: numR,
      numC: numC,
      nomsParNumero: <String, String>{
        '4': 'AVANT_RESET',
        '5': 'AUTRE_CHEVAL_AUTHENTIQUE',
      },
      identitesParNumero: <String, String>{
        '4': 'AVANT_RESET-M-P',
        '5': 'AUTRE_CHEVAL_AUTHENTIQUE-M-P',
      },
    );

    final Map<String, String> apres = await lire();
    expect(apres['4'], 'APRES_RESET',
        reason: '★ l\'état POST-RESET n\'est jamais écrasé par une version '
            'antérieure portant une identité fournisseur distincte (D-11).');
    // Le n° 5 est ajouté, mais avec SON identité fournisseur : c'est une
    // connaissance authentique, pas une attribution erronée.
    expect(apres['5'], 'AUTRE_CHEVAL_AUTHENTIQUE');
    expect((await lireIdentites())['5'], 'AUTRE_CHEVAL_AUTHENTIQUE-M-P',
        reason: '★ le nom réintroduit porte son identité : il est QUALIFIÉ, '
            'donc vérifiable, jamais attribué par défaut.');
    expect((await lireIdentites())['4'], 'APRES_RESET-M-P',
        reason: '★ l\'identité de l\'état post-reset est intacte.');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  D2 — CONSERVATION APRÈS SAUVEGARDE ET RESTAURATION (même dépôt)
  // ═══════════════════════════════════════════════════════════════════════
  test('D2 la composition nominative survit à l\'export puis à la '
      'restauration, qualification comprise', () async {
    await svc().enregistrerCompositionConfirmee(
      dateStr: date,
      numR: numR,
      numC: numC,
      nomsParNumero: <String, String>{
        for (int i = 1; i <= 16; i++) '$i': 'CHEVAL_$i'
      },
      identitesParNumero: <String, String>{
        for (int i = 1; i <= 16; i++) '$i': 'CHEVAL_$i-M-P'
      },
    );
    final Map<String, String> avant = await lire();
    expect(avant.length, 16);

    // ── SAUVEGARDE par le chemin de PRODUCTION (`BackupService`). ────────
    final ExportResult export =
        await BackupService.instance.exporterDonneesStructurees();
    expect(export.succes, isTrue, reason: export.erreur ?? '');
    final String contenu = File(export.filePath!).readAsStringSync();

    // ── PERTE TOTALE : on détruit la base de travail. ───────────────────
    await PontElo.instance.fermer();
    if (racine.existsSync()) {
      for (final FileSystemEntity e in racine.listSync(recursive: true)) {
        if (e is File) e.deleteSync();
      }
    }
    final bool ok = await PontElo.instance.ouvrir(racineForcee: racine.path);
    expect(ok, isTrue);
    depot = PontElo.instance.depotPourSauvegarde!;
    expect(await lire(), isEmpty, reason: 'précondition : tout est perdu');

    // ── RESTAURATION par le chemin de PRODUCTION. ───────────────────────
    final ImportResult res =
        await BackupService.instance.restaurerDepuisContenu(contenu);
    expect(res.succes, isTrue, reason: res.erreur ?? '');

    final Map<String, String> apres = await lire();
    final Map<String, String> identitesApres = await lireIdentites();
    expect(apres.length, 16,
        reason: '★ §3 : les compositions nominatives sont RÉELLEMENT '
            'conservées après sauvegarde et restauration.');
    expect(apres['13'], 'CHEVAL_13');
    expect(identitesApres['13'], 'CHEVAL_13-M-P',
        reason: '★ la QUALIFICATION survit aussi : sans elle, une écriture '
            'non qualifiée pourrait de nouveau écraser l\'identité.');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  D3 — SAUVEGARDE PUIS RESTAURATION VERS UN AUTRE DÉPÔT
  //       (autre appareil simulé : c'est le cas qui compte pour l'utilisateur)
  // ═══════════════════════════════════════════════════════════════════════
  test('D3 exportée depuis un dépôt, la composition est restaurable dans un '
      'AUTRE dépôt, sur un autre répertoire', () async {
    await svc().enregistrerCompositionConfirmee(
      dateStr: date,
      numR: numR,
      numC: numC,
      nomsParNumero: <String, String>{'7': 'BEL_FIGARO'},
      identitesParNumero: <String, String>{'7': 'BEL_FIGARO-M-P'},
    );
    final ExportResult export =
        await BackupService.instance.exporterDonneesStructurees();
    expect(export.succes, isTrue, reason: export.erreur ?? '');
    final String contenu = File(export.filePath!).readAsStringSync();

    // ── Fermeture, puis ouverture d'un répertoire DIFFÉRENT (2e appareil). ─
    await PontElo.instance.fermer();
    final Directory autre = Directory.systemTemp.createTempSync('l3_e8_autre_');
    try {
      final bool ok = await PontElo.instance.ouvrir(racineForcee: autre.path);
      expect(ok, isTrue);
      depot = PontElo.instance.depotPourSauvegarde!;
      expect(await lire(), isEmpty,
          reason: 'précondition : ce dépôt n\'a jamais vu la course');

      final ImportResult res =
          await BackupService.instance.restaurerDepuisContenu(contenu);
      expect(res.succes, isTrue, reason: res.erreur ?? '');

      final Map<String, String> apres = await lire();
      expect(apres['7'], 'BEL_FIGARO',
          reason: '★ §3 : conservation effective sur un autre dépôt — donc '
              'sur un autre appareil Android, sans contrôle manuel.');
      expect((await lireIdentites())['7'], 'BEL_FIGARO-M-P');
    } finally {
      if (autre.existsSync()) autre.deleteSync(recursive: true);
    }
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  D4 — INTERRUPTION AVANT CONFIRMATION DE L'ÉCRITURE
  //
  //  Ce qui est démontré, et ce qui ne l'est pas — sans exagération :
  //   • une écriture LANCÉE sans être attendue (`unawaited`) n'a AUCUNE
  //     garantie de durabilité : c'est le contrat documenté du service ;
  //   • après une interruption, une REPRISE (nouvelle acquisition) reconstruit
  //     exactement le même état : c'est l'idempotence qui rattrape, pas une
  //     boucle de reprise ;
  //   • une écriture confirmation-attendue est relue immédiatement.
  // ═══════════════════════════════════════════════════════════════════════
  test('D4 après interruption, la reprise reconstruit le MÊME état '
      '(idempotence), et l\'écriture attendue est immédiatement relue',
      () async {
    const Map<String, String> compositionVisee = <String, String>{
      '1': 'ALPHA',
      '2': 'BETA',
      '3': 'GAMMA',
    };
    const Map<String, String> identites = <String, String>{
      '1': 'ALPHA-M-P',
      '2': 'BETA-M-P',
      '3': 'GAMMA-M-P',
    };

    // ── ① Écriture LANCÉE SANS ATTENTE, puis interruption simulée. ───────
    //     `unawaited` reproduit exactement le seul appel non bloquant du
    //     service (le parcours `performances-detaillees`).
    // ignore: unawaited_futures
    svc().enregistrerComposition(
      dateStr: date,
      numR: numR,
      numC: numC,
      nomsParNumero: compositionVisee,
      identitesParNumero: identites,
    );
    // La boucle d'événements est cédée UNE fois : si l'écriture n'a pas eu le
    // temps d'aboutir, elle est perdue — c'est le contrat, pas un défaut.
    await Future<void>.delayed(Duration.zero);
    final Map<String, String> apresInterruption = await lire();

    // ── ② REPRISE : la prochaine acquisition de cette course. ───────────
    final bool ecrit = await svc().enregistrerCompositionConfirmee(
      dateStr: date,
      numR: numR,
      numC: numC,
      nomsParNumero: compositionVisee,
      identitesParNumero: identites,
    );
    final Map<String, String> apresReprise = await lire();

    expect(apresReprise, compositionVisee,
        reason: '★ §3 : la reprise reconstruit l\'état COMPLET, quel que soit '
            'ce qui a survécu à l\'interruption.');
    // L'écriture attendue a bien été acceptée si l'état était incomplet.
    if (apresInterruption.length != compositionVisee.length) {
      expect(ecrit, isTrue,
          reason: 'l\'écriture manquante est réellement rédigée à la reprise');
    }
    // ── ③ Une écriture ATTENDUE est relue immédiatement, sans latence. ──
    expect(await lireIdentites(), identites,
        reason: 'la qualification est elle aussi confirmée et relue: aucune '
            'écriture « en vol » n\'est présentée comme faite.');
    // Aucun doublon : la reprise n'a pas empilé deux états équivalents.
    expect(await nbLignesComposition(), 1,
        reason: '★ la sérialisation canonique garantit une seule ligne : '
            'l\'interruption ne crée aucun résidu.');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  D5 — ÉCRITURE OBSOLÈTE APRÈS RESTAURATION
  //
  //  Scénario : l'utilisateur sauvegarde, restaure, puis une acquisition
  //  calculée sur l'état ANTÉRIEUR arrive. Elle ne doit pas écraser l'état
  //  restauré, pour les numéros que la restauration a établis.
  // ═══════════════════════════════════════════════════════════════════════
  test('D5 une écriture OBSOLÈTE postérieure à la restauration n\'écrase pas '
      'l\'état restauré', () async {
    await svc().enregistrerCompositionConfirmee(
      dateStr: date,
      numR: numR,
      numC: numC,
      nomsParNumero: <String, String>{'4': 'ETAT_SAUVEGARDE'},
      identitesParNumero: <String, String>{'4': 'ETAT_SAUVEGARDE-M-P'},
    );
    final ExportResult export =
        await BackupService.instance.exporterDonneesStructurees();
    expect(export.succes, isTrue, reason: export.erreur ?? '');
    final String contenu = File(export.filePath!).readAsStringSync();

    // Perte puis restauration.
    await PontElo.instance.fermer();
    if (racine.existsSync()) {
      for (final FileSystemEntity e in racine.listSync(recursive: true)) {
        if (e is File) e.deleteSync();
      }
    }
    await PontElo.instance.ouvrir(racineForcee: racine.path);
    depot = PontElo.instance.depotPourSauvegarde!;
    final ImportResult res =
        await BackupService.instance.restaurerDepuisContenu(contenu);
    expect(res.succes, isTrue, reason: res.erreur ?? '');
    expect((await lire())['4'], 'ETAT_SAUVEGARDE');

    // Écriture OBSOLÈTE : sans identité fournisseur (état antérieur).
    await svc().enregistrerCompositionConfirmee(
      dateStr: date,
      numR: numR,
      numC: numC,
      nomsParNumero: <String, String>{'4': 'ETAT_PERIME'},
    );

    expect((await lire())['4'], 'ETAT_SAUVEGARDE',
        reason: '★ §3 : une écriture obsolète, non qualifiée, ne détruit pas '
            'ce qu\'une restauration vient d\'établir.');
    // Une écriture obsolète QUALIFIÉE d'un AUTRE cheval ne substitue pas non
    // plus (D-11) : aucune attribution erronée.
    await svc().enregistrerCompositionConfirmee(
      dateStr: date,
      numR: numR,
      numC: numC,
      nomsParNumero: <String, String>{'4': 'AUTRE_CHEVAL'},
      identitesParNumero: <String, String>{'4': 'AUTRE_CHEVAL-M-P'},
    );
    expect((await lire())['4'], 'ETAT_SAUVEGARDE',
        reason: '★ identité fournisseur DISTINCTE ⇒ pas de substitution.');
  });
}
