// ═══════════════════════════════════════════════════════════════════════════
//  G.54 — LE DÉCLENCHEMENT DE LA RECALIBRATION, DE BOUT EN BOUT
//
//  ── CE QUI EST MESURÉ ICI ─────────────────────────────────────────────────
//
//  La chaîne complète exigée par le §2 de la consigne :
//
//      résultat officiel persisté
//        → notification L0/L1
//        → gestionnaire
//        → corpus admissible
//        → recalibration CONDITIONNELLE
//        → persistance
//        → consommation effective des paramètres
//
//  ── CE QUI N'EST PAS REFABRIQUÉ ICI ───────────────────────────────────────
//
//  Le constructeur du corpus, les conventions D3, les ex æquo, les sept paires
//  et la notification L0/L1 sont ACQUIS (G.51, G.52) et prouvés ailleurs. Ce
//  fichier ne les refait pas : il prouve le RACCORDEMENT et ses protections.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/declenchement_recalibration_production.dart';
import 'package:pronostic_hippique/services/resultat_officiel_publie.dart';

/// Dépouille les commentaires d'un source Dart (littéraux préservés).
String sansCommentaires(String src) {
  final StringBuffer out = StringBuffer();
  int i = 0;
  final int n = src.length;
  while (i < n) {
    final String c = src[i];
    if (c == "'" || c == '"') {
      final bool triple = i + 2 < n && src[i + 1] == c && src[i + 2] == c;
      final String quote = triple ? c * 3 : c;
      out.write(quote);
      i += quote.length;
      while (i < n) {
        if (src[i] == '\\' && i + 1 < n) {
          out.write(src.substring(i, i + 2));
          i += 2;
          continue;
        }
        if (src.startsWith(quote, i)) {
          out.write(quote);
          i += quote.length;
          break;
        }
        out.write(src[i]);
        i++;
      }
      continue;
    }
    if (c == '/' && i + 1 < n && src[i + 1] == '/') {
      while (i < n && src[i] != '\n') {
        i++;
      }
      continue;
    }
    out.write(c);
    i++;
  }
  return out.toString();
}

/// Un gestionnaire de test dont on peut OBSERVER les appels.
class _Espion {
  int nbExecutions = 0;
  final List<String> journal = <String>[];
}

DeclenchementRecalibrationProduction _gestionnaire({
  required _Espion espion,
  required Future<EmpreinteCorpus?> Function() lireCorpus,
  required bool Function() resetEnCours,
  bool resultatExecution = true,
  List<Map<String, Object?>>? persistance,
}) {
  return DeclenchementRecalibrationProduction(
    lireCorpus: lireCorpus,
    persister: (EtatDeclenchementRecalibration etat) async {
      persistance?.add(etat.toJson());
      // ⚠️ Le harnais doit écrire RÉELLEMENT dans `SharedPreferences`, sinon
      //    le test de reprise après redémarrage ne prouverait rien : il
      //    relirait un état qu'il n'a jamais persisté.
      await persisterEtatDeclenchement(etat);
    },
    maintenant: () => DateTime(2026, 12, 19, 10, 30),
    resetEnCours: resetEnCours,
    executer: () async {
      espion.nbExecutions++;
      espion.journal.add('executer');
      // ★★ G.69 — ANOMALIE 6 : le contrat de `executer` n'est plus un booléen.
      //    `resultatExecution` conserve son sens d'origine — « la recalibration
      //    a-t-elle été calculée ET persistée » — et se traduit désormais en
      //    `executee`, avec l'empreinte des données utilisées.
      return ResultatExecutionRecalibration(
        executee: resultatExecution,
        empreinteUtilisee: 'e1',
      );
    },
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    desinstallerDeclenchementRecalibration();
  });

  tearDown(desinstallerDeclenchementRecalibration);

  // ═══════════════════════════════════════════════════════════════════════
  group('A — la chaîne complète est réellement branchée', () {
    test('A.1 — publier un résultat officiel PERSISTÉ déclenche le gestionnaire',
        () async {
      final _Espion espion = _Espion();
      final DeclenchementRecalibrationProduction g = _gestionnaire(
        espion: espion,
        lireCorpus: () async =>
            const EmpreinteCorpus(empreinte: 'e1', nbCourses: 2000),
        resetEnCours: () => false,
      );
      installerDeclenchementRecalibration(g);

      // ── Le fait : une écriture officielle confirmée. ────────────────────
      publierResultatOfficielPersiste(
          mois: '202612', courseKey: 'R1C1', source: 'L0');

      // La publication est SYNCHRONE : l'écouteur a été appelé tout de suite.
      expect(g.nbPublicationsRecues, 1,
          reason: 'la publication doit atteindre le gestionnaire sans attente');

      // Le travail lourd est asynchrone : on laisse la microtâche se dérouler.
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(espion.nbExecutions, 1,
          reason: 'le corpus a changé ⇒ la recalibration DOIT être exécutée');
      expect(g.nbExecutions, 1);
      expect(g.empreinteCorpus, 'e1');
      expect(g.dateDernierRun, isNotNull);
    });

    test('A.2 — ce que le gestionnaire persiste est RELISIBLE', () async {
      final _Espion espion = _Espion();
      final List<Map<String, Object?>> persiste = <Map<String, Object?>>[];
      final DeclenchementRecalibrationProduction g = _gestionnaire(
        espion: espion,
        lireCorpus: () async =>
            const EmpreinteCorpus(empreinte: 'e1', nbCourses: 2000),
        resetEnCours: () => false,
        persistance: persiste,
      );

      await g.chargerEtat();
      g.surPublication(const ResultatOfficielPersiste(
          mois: '202612', courseKey: 'R1C1', source: 'L0'));
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(persiste, isNotEmpty);
      final EtatDeclenchementRecalibration relu =
          EtatDeclenchementRecalibration.depuisJson(persiste.last);
      expect(relu.clesVues, contains('202612/R1C1'),
          reason: 'la clé traitée doit survivre au redémarrage');
      expect(relu.empreinteCorpus, 'e1');
      expect(relu.nbExecutions, 1);
      expect(relu.dateDernierRun, isNotNull);
    });

    test('A.3 — APRÈS REDÉMARRAGE, la même course ne relance rien', () async {
      // 1ʳᵉ vie du processus : une course est traitée.
      final _Espion espion1 = _Espion();
      final DeclenchementRecalibrationProduction g1 = _gestionnaire(
        espion: espion1,
        lireCorpus: () async =>
            const EmpreinteCorpus(empreinte: 'e1', nbCourses: 2000),
        resetEnCours: () => false,
      );
      installerDeclenchementRecalibration(g1);
      await g1.chargerEtat();
      g1.surPublication(const ResultatOfficielPersiste(
          mois: '202612', courseKey: 'R1C1', source: 'L0'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(espion1.nbExecutions, 1);

      // L'état a été écrit dans `SharedPreferences` par le gestionnaire.
      final String? brut = (await SharedPreferences.getInstance())
          .getString(kCleEtatDeclenchementRecalibration);
      expect(brut, isNotNull,
          reason: 'sans persistance, la reprise après redémarrage serait '
              'une simple vue de l\'esprit');

      // 2ᵉ vie du processus : le même fait est rejoué.
      final _Espion espion2 = _Espion();
      final DeclenchementRecalibrationProduction g2 = _gestionnaire(
        espion: espion2,
        lireCorpus: () async =>
            const EmpreinteCorpus(empreinte: 'e1', nbCourses: 2000),
        resetEnCours: () => false,
      );
      await g2.chargerEtat();
      expect(g2.clesVues, contains('202612/R1C1'),
          reason: 'l\'état doit être RÉELLEMENT relu, pas supposé');
      g2.surPublication(const ResultatOfficielPersiste(
          mois: '202612', courseKey: 'R1C1', source: 'L1'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(espion2.nbExecutions, 0,
          reason: 'une course déjà traitée ne doit RIEN relancer');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('B — les protections du raccordement', () {
    test('B.1 — double publication L0/L1 : UNE seule exécution', () async {
      final _Espion espion = _Espion();
      final DeclenchementRecalibrationProduction g = _gestionnaire(
        espion: espion,
        lireCorpus: () async =>
            const EmpreinteCorpus(empreinte: 'e1', nbCourses: 2000),
        resetEnCours: () => false,
      );
      installerDeclenchementRecalibration(g);
      await g.chargerEtat();

      // Le MÊME résultat publié par les DEUX couches.
      publierResultatOfficielPersiste(
          mois: '202612', courseKey: 'R1C1', source: 'L0');
      publierResultatOfficielPersiste(
          mois: '202612', courseKey: 'R1C1', source: 'L1');
      await Future<void>.delayed(const Duration(milliseconds: 80));

      expect(g.nbPublicationsRecues, 2,
          reason: 'les deux faits sont reçus (aucun n\'est ignoré en silence)');
      expect(espion.nbExecutions, 1,
          reason: 'la MÊME course ne doit pas produire deux recalibrations '
              'concurrentes ni un double comptage');
    });

    test('B.2 — corpus INCHANGÉ : aucune réestimation', () async {
      final _Espion espion = _Espion();
      final DeclenchementRecalibrationProduction g = _gestionnaire(
        espion: espion,
        lireCorpus: () async =>
            const EmpreinteCorpus(empreinte: 'e1', nbCourses: 2000),
        resetEnCours: () => false,
      );
      await g.chargerEtat();

      g.surPublication(const ResultatOfficielPersiste(
          mois: '202612', courseKey: 'R1C1', source: 'L0'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(espion.nbExecutions, 1);

      // Un AUTRE résultat arrive, mais le corpus admissible est identique.
      g.surPublication(const ResultatOfficielPersiste(
          mois: '202612', courseKey: 'R1C2', source: 'L0'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(espion.nbExecutions, 1,
          reason: 'la même empreinte ne doit pas provoquer une seconde '
              'reconstruction ni une seconde recalibration');
    });

    test('B.3 — réinitialisation en cours : la notification est REFUSÉE',
        () async {
      final _Espion espion = _Espion();
      bool reset = true;
      final DeclenchementRecalibrationProduction g = _gestionnaire(
        espion: espion,
        lireCorpus: () async =>
            const EmpreinteCorpus(empreinte: 'e1', nbCourses: 2000),
        resetEnCours: () => reset,
      );
      await g.chargerEtat();

      g.surPublication(const ResultatOfficielPersiste(
          mois: '202612', courseKey: 'R1C1', source: 'L0'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(espion.nbExecutions, 0,
          reason: 'aucune exécution pendant une réinitialisation inachevée');

      // La barrière retombe : la demande en attente peut alors être servie.
      reset = false;
      final IssueDeclenchementRecalibration issue =
          await g.traiter(attendre: true);
      expect(issue, anyOf(IssueDeclenchementRecalibration.executee,
          IssueDeclenchementRecalibration.corpusInchange));
      expect(espion.nbExecutions, 1,
          reason: 'la demande n\'est pas PERDUE, elle est différée');
    });

    test('B.4 — un échec de la recalibration n\'altère PAS la publication',
        () async {
      final _Espion espion = _Espion();
      final DeclenchementRecalibrationProduction g =
          DeclenchementRecalibrationProduction(
        lireCorpus: () async => throw StateError('lecture impossible'),
        persister: (_) async => throw StateError('écriture impossible'),
        maintenant: () => DateTime(2026, 12, 19),
        resetEnCours: () => false,
        executer: () async => throw StateError('recalibration impossible'),
      );
      installerDeclenchementRecalibration(g);
      await g.chargerEtat();

      // Aucune exception ne doit remonter de la publication.
      expect(
        () => publierResultatOfficielPersiste(
            mois: '202612', courseKey: 'R1C1', source: 'L0'),
        returnsNormally,
        reason: 'l\'écriture officielle est déjà confirmée : la publication '
            'ne doit jamais lever, même si tout échoue en aval',
      );
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(espion.nbExecutions, 0);
    });

    test('B.5 — UN SEUL traitement à la fois (pas de concurrence)', () async {
      int enVol = 0;
      int maxEnVol = 0;
      int nbFois = 0;
      final DeclenchementRecalibrationProduction g =
          DeclenchementRecalibrationProduction(
        lireCorpus: () async {
          enVol++;
          if (enVol > maxEnVol) maxEnVol = enVol;
          await Future<void>.delayed(const Duration(milliseconds: 30));
          enVol--;
          return EmpreinteCorpus(empreinte: 'e$nbFois', nbCourses: 2000);
        },
        persister: (_) async {},
        maintenant: () => DateTime(2026, 12, 19),
        resetEnCours: () => false,
        executer: () async {
          nbFois++;
          return ResultatExecutionRecalibration(
            executee: true,
            empreinteUtilisee: 'e$nbFois',
          );
        },
      );
      await g.chargerEtat();

      // Trois publications RAPPROCHÉES, de courses différentes.
      g.surPublication(const ResultatOfficielPersiste(
          mois: '202612', courseKey: 'A', source: 'L0'));
      g.surPublication(const ResultatOfficielPersiste(
          mois: '202612', courseKey: 'B', source: 'L0'));
      g.surPublication(const ResultatOfficielPersiste(
          mois: '202612', courseKey: 'C', source: 'L0'));
      await Future<void>.delayed(const Duration(milliseconds: 250));

      expect(maxEnVol, 1,
          reason: 'deux lectures concurrentes du corpus seraient une '
              'reconstruction inutile et une recalibration concurrente');
      expect(g.nbPublicationsRecues, 3);
    });

    test('B.6 — la borne des clés empêche une croissance non bornée',
        () async {
      final _Espion espion = _Espion();
      final DeclenchementRecalibrationProduction g = _gestionnaire(
        espion: espion,
        lireCorpus: () async =>
            const EmpreinteCorpus(empreinte: 'e1', nbCourses: 2000),
        resetEnCours: () => false,
      );
      await g.chargerEtat();

      for (int i = 0; i < kMaxClesDeclenchementConservees + 60; i++) {
        g.surPublication(ResultatOfficielPersiste(
            mois: '202612', courseKey: 'C$i', source: 'L0'));
      }
      await Future<void>.delayed(const Duration(milliseconds: 400));

      expect(g.clesVues.length,
          lessThanOrEqualTo(kMaxClesDeclenchementConservees),
          reason: 'le stockage doit rester BORNÉ');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('C — le raccordement de production existe et est le seul', () {
    test('C.1 — main.dart INSTALLE le gestionnaire à l\'amorçage', () {
      final String src = sansCommentaires(
          File('lib/main.dart').readAsStringSync());
      expect(src.contains('installerDeclenchementRecalibration('), isTrue,
          reason: 'sans cet appel, l\'écouteur reste `null` et la '
              'recalibration ne tourne JAMAIS en production');
      expect(src.contains('_installerDeclenchementRecalibration('), isTrue,
          reason: 'l\'installation doit passer par la fonction dédiée');
      expect(src.contains('_effetsDeDemarrage'), isTrue);
      // Elle est appelée DEPUIS les effets de démarrage, pas d'un écran.
      final int posEffets = src.indexOf('Future<void> _effetsDeDemarrage()');
      final int posAppel = src.indexOf('_installerDeclenchementRecalibration()');
      expect(posAppel, greaterThan(posEffets),
          reason: 'l\'installation doit être DANS la séquence d\'amorçage');
    });

    test('C.2 — main.dart n\'importe PAS le moteur pur (R-13.1)', () {
      final String src = sansCommentaires(
          File('lib/main.dart').readAsStringSync());
      expect(src.contains("recherche/recalibration_dynamique.dart"), isFalse,
          reason: 'importer le moteur pur depuis main.dart ajouterait un '
              'consommateur et ferait échouer R-13.1');
      expect(src.contains('CourseCalibrable'), isFalse,
          reason: 'le type est seulement INFÉRÉ ; le nommer exigerait un '
              'import interdit');
    });

    test('C.3 — le gestionnaire n\'importe AUCUN module de recherche', () {
      final String src = sansCommentaires(File(
              'lib/services/declenchement_recalibration_production.dart')
          .readAsStringSync());
      for (final String interdit in <String>[
        'recalibration_dynamique.dart',
        'raccordement_seuils_d4.dart',
        'calibration_probabilites.dart',
        'seuils_decisionnels_d4.dart',
        'probabilites_pari_ia.dart',
        'recalibrer(',
      ]) {
        expect(src.contains(interdit), isFalse,
            reason: 'le gestionnaire décide QUAND, il ne sait pas COMMENT : '
                '$interdit');
      }
      // Témoin positif : il sait lire et persister.
      expect(src.contains('persisterEtatDeclenchement'), isTrue);
      expect(src.contains('lireObservationsConservees('), isTrue);
    });

    test('C.4 — aucun écran ni widget n\'installe le déclenchement', () {
      final List<String> fautifs = <String>[];
      for (final FileSystemEntity f in Directory('lib/screens')
          .listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        final String src = sansCommentaires(f.readAsStringSync());
        if (src.contains('declenchement_recalibration_production') ||
            src.contains('installerDeclenchementRecalibration')) {
          fautifs.add(f.path);
        }
      }
      for (final FileSystemEntity f in Directory('lib/widgets')
          .listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        final String src = sansCommentaires(f.readAsStringSync());
        if (src.contains('declenchement_recalibration_production') ||
            src.contains('installerDeclenchementRecalibration')) {
          fautifs.add(f.path);
        }
      }
      expect(fautifs, isEmpty, reason: 'mesuré : $fautifs');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('D — la notification L0/L1 ne publie que du PERSISTÉ', () {
    test('D.1 — L0 publie APRÈS la confirmation du shard', () {
      final String src = sansCommentaires(
          File('lib/services/arrivee_officielle_service.dart')
              .readAsStringSync());
      final int posPublication = src.indexOf('publierResultatOfficielPersiste(');
      final int posConfirmation =
          src.indexOf('dernierEcritureConfirmee = moisEchoues.isEmpty;');
      expect(posPublication, greaterThan(0));
      expect(posConfirmation, greaterThan(0));
      expect(posPublication, greaterThan(posConfirmation),
          reason: 'publier AVANT la confirmation ferait passer une entrée en '
              'mémoire pour une écriture confirmée');
      expect(src.contains("source: 'L0'"), isTrue);
    });

    test('D.2 — L1 publie seulement si `_persisterShard` a rendu `true`', () {
      final String src = sansCommentaires(
          File('lib/services/resultat_officiel_repository.dart')
              .readAsStringSync());
      expect(src.contains('final bool persiste = await _persisterShard(mois);'),
          isTrue);
      expect(src.contains('if (persiste) {'), isTrue,
          reason: 'une entrée posée dans `_shards` est en MÉMOIRE : sans ce '
              'contrôle, L1 publierait un état non durable');
      expect(src.contains("source: 'L1'"), isTrue);
    });

    test('D.3 — la publication ne lève jamais et ne rend rien', () {
      final String src = sansCommentaires(
          File('lib/services/resultat_officiel_publie.dart')
              .readAsStringSync());
      expect(src.contains('void publierResultatOfficielPersiste('), isTrue,
          reason: 'aucune Future : l\'écriture officielle ne doit rien attendre');
      expect(src.contains('catch (_)'), isTrue,
          reason: 'un abonné défaillant ne doit pas transformer une écriture '
              'réussie en échec');
      for (final String interdit in <String>[
        'recalibration_dynamique',
        'service_recalibration_dynamique',
        'calibration_probabilites',
      ]) {
        expect(src.contains(interdit), isFalse,
            reason: 'la notification est un FAIT, pas un calcul : $interdit');
      }
    });

    test('D.4 — un seul écouteur : la double inscription est impossible', () {
      final String src = sansCommentaires(
          File('lib/services/resultat_officiel_publie.dart')
              .readAsStringSync());
      expect(src.contains('addListener'), isFalse,
          reason: 'une liste de rappels permettrait deux abonnés pour un fait');
      expect(src.contains('_ecouteurResultatOfficielPersiste = ecouteur'),
          isTrue);
    });
  });
}
