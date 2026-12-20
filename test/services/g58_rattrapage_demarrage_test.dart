// ═══════════════════════════════════════════════════════════════════════════
//  G.58 — LE RATTRAPAGE AU DÉMARRAGE DES RÉSULTATS OFFICIELS PERSISTÉS
//
//  ── LE DÉFAUT MESURÉ QUE CE FICHIER PROUVE FERMÉ ──────────────────────────
//
//  L'amorçage prépare les services dans cet ordre :
//      `ArriveeOfficielleService.charger()`  ⇒ rejoue la file L0
//      `_effetsDeDemarrage()`              ⇒ installe l'écouteur (G.53)
//
//  Or `publierResultatOfficielPersiste` sort immédiatement quand l'écouteur
//  vaut `null`. Un résultat confirmé PENDANT le rejeu — donc DURABLE — était
//  publié dans le vide. Le rattrapage relit ce qui est persisté et le rejoue
//  au gestionnaire EXISTANT.
//
//  ── LES CINQ CONTRE-ÉPREUVES EXIGÉES ─────────────────────────────────────
//
//   1. Résultat persisté AVANT l'installation de l'écouteur : pris en compte.
//   2. Redémarrage après INTERRUPTION : reprise correcte.
//   3. Corpus INCHANGÉ : aucune recalibration supplémentaire.
//   4. Publication SIMULTANÉE et rattrapage : aucun traitement concurrent
//      ni dupliqué.
//   5. RESTAURATION ou RÉINITIALISATION : aucun déclenchement prématuré.
//
//  ── CE QUI N'EST PAS REFABRIQUÉ ──────────────────────────────────────────
//
//  Le gestionnaire, sa déduplication (`clesVues`), son empreinte de corpus et
//  sa barrière sont ACQUIS (G.52/G.54) : ce fichier ne les réécrit pas, il
//  mesure que le rattrapage les emploie sans en créer de concurrents.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/arrivee_officielle_service.dart';
import 'package:pronostic_hippique/services/declenchement_recalibration_production.dart';
import 'package:pronostic_hippique/services/gain_calculator.dart'
    show RapportPmu;
import 'package:pronostic_hippique/services/rattrapage_declenchement_recalibration.dart';
import 'package:pronostic_hippique/services/resultat_officiel_publie.dart';
import 'package:pronostic_hippique/services/resultat_officiel_repository.dart';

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

/// Un gestionnaire de test dont on peut OBSERVER les exécutions.
DeclenchementRecalibrationProduction _gestionnaire({
  required List<int> compteur,
  required Future<EmpreinteCorpus?> Function() lireCorpus,
  required bool Function() resetEnCours,
  bool resultatExecution = true,
  Duration? dureeExecution,
}) {
  return DeclenchementRecalibrationProduction(
    lireCorpus: lireCorpus,
    persister: (EtatDeclenchementRecalibration etat) =>
        persisterEtatDeclenchement(etat),
    maintenant: () => DateTime(2026, 12, 19, 10, 30),
    resetEnCours: resetEnCours,
    executer: () async {
      compteur[0]++;
      if (dureeExecution != null) {
        await Future<void>.delayed(dureeExecution);
      }
      // ★★ G.69 — ANOMALIE 6 : contrat non booléen. `resultatExecution` garde
      //    son sens d'origine (« calculée ET persistée ») et se traduit en
      //    `executee`, avec l'empreinte des données réellement utilisées.
      return ResultatExecutionRecalibration(
        executee: resultatExecution,
        empreinteUtilisee: 'e1',
      );
    },
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    desinstallerDeclenchementRecalibration();
    // ⚠️ Les singletons de L0 et L1 gardent leur état entre les tests d'un même
    //    fichier. On les recharge sur un stockage VIDÉ pour que chaque test
    //    parte d'une mesure propre — sans jamais effacer de données réelles
    //    (le stockage est un mock).
    await ArriveeOfficielleService.instance.charger();
    await ResultatOfficielRepository.instance.charger();
  });

  tearDown(desinstallerDeclenchementRecalibration);

  // ═══════════════════════════════════════════════════════════════════════
  group('A — un résultat persisté AVANT l\'installation est pris en compte',
      () {
    test('A.1 — L1 : une entrée persistée AVANT l\'écouteur est RATTRAPÉE',
        () async {
      // ① Le résultat est écrit dans L1 alors que l'écouteur vaut `null` :
      //    exactement ce qui se passe pendant le rejeu de `charger()`.
      expect(ecouteurResultatOfficielPersiste, isNull,
          reason: 'témoin : aucun écouteur installé à ce stade');
      final IdentiteCoursePmu id = IdentiteCoursePmu(
        numReunion: 1,
        numCourse: 1,
        date: DateTime(2026, 12, 19),
      );
      final ResultatEcritureResultat r =
          await ResultatOfficielRepository.instance.enregistrer(
        entree: EntreeResultatOfficiel(
          identite: id,
          arriveeGroupes: const <List<int>>[
            <int>[3],
            <int>[7],
            <int>[1],
          ],
          arriveeDefinitive: true,
          rapports: const <RapportPmu>[],
          // (aucun rapport : l'entrée reste exploitable par son arrivée)
          statutsPartants: null,
        ),
      );
      expect(r.statut, StatutEcritureResultat.creee,
          reason: 'témoin : l\'entrée est réellement créée (motif ${r.motif})');
      // ② La notification émise à ce moment-là est PERDUE (écouteur nul).
      expect(ecouteurResultatOfficielPersiste, isNull);

      // ③ Le gestionnaire est construit et installé MAINTENANT.
      final List<int> compteur = <int>[0];
      final DeclenchementRecalibrationProduction g = _gestionnaire(
        compteur: compteur,
        lireCorpus: () async =>
            const EmpreinteCorpus(empreinte: 'e1', nbCourses: 2000),
        resetEnCours: () => false,
      );
      await g.chargerEtat();
      installerDeclenchementRecalibration(g);

      // ④ LE RATTRAPAGE : le fait persisté est retrouvé et rejoué.
      final BilanRattrapageDeclenchement bilan =
          await rattraperDeclenchementsAuDemarrage(
        gestionnaire: g,
        resetEnCours: () => false,
      );
      expect(bilan.refuseBarriere, isFalse);
      expect(bilan.total, greaterThan(0),
          reason: 'témoin de non-vacuité : au moins un fait persisté existe');
      expect(bilan.rejoues, greaterThan(0),
          reason: 'le fait persisté avant l\'installation doit être REJOUÉ');
      expect(bilan.motif, isNull);

      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(compteur[0], greaterThanOrEqualTo(1),
          reason: 'sans rattrapage, ce résultat n\'aurait JAMAIS déclenché '
              'de recalibration : c\'est le défaut mesuré');
      expect(g.clesVues, contains('2026-12/R1C1_19122026'),
          reason: 'la clé du fait rattrapé doit être retenue, au format exact '
              'de la notification : mois/courseKey');
    });

    test('A.2 — L0 : les clés d\'un mois CHARGÉ sont énumérées en lecture seule',
        () async {
      final ArriveeOfficielleService l0 = ArriveeOfficielleService.instance;
      // Témoin de non-vacuité : l'accesseur rend une liste (vide ou non),
      // jamais `null`, et ne déclenche aucun chargement.
      final List<String> cles = l0.clesDuMois('2026-12');
      expect(cles, isA<List<String>>());
      // Un mois inconnu rend une liste VIDE — jamais une lecture implicite.
      expect(l0.clesDuMois('1999-01'), isEmpty);
      // La file d'attente n'est PAS énumérée : ce n'est pas un résultat
      // confirmé, la faire déclencher serait un déclenchement prématuré.
      final String src = sansCommentaires(
          File('lib/services/rattrapage_declenchement_recalibration.dart')
              .readAsStringSync());
      expect(src.contains('clesEnAttente'), isFalse,
          reason: 'la file d\'attente ne doit JAMAIS être une source de '
              'déclenchement : elle n\'est pas confirmée');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('B — REDÉMARRAGE après interruption : la reprise est correcte', () {
    test('B.1 — une interruption entre l\'écriture et la notification est '
        'rattrapée au démarrage suivant', () async {
      // 1ʳᵉ vie : le fait est persisté, le gestionnaire le traite.
      final List<int> compteur1 = <int>[0];
      final DeclenchementRecalibrationProduction g1 = _gestionnaire(
        compteur: compteur1,
        lireCorpus: () async =>
            const EmpreinteCorpus(empreinte: 'e1', nbCourses: 2000),
        resetEnCours: () => false,
      );
      await g1.chargerEtat();
      g1.surPublication(const ResultatOfficielPersiste(
          mois: '2026-12', courseKey: 'R1C1_19122026', source: 'L0'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(compteur1[0], 1);

      // L'état a été écrit : c'est ce qui rend la reprise réelle.
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(kCleEtatDeclenchementRecalibration), isNotNull,
          reason: 'sans persistance, la reprise serait une vue de l\'esprit');

      // 2ᵉ vie : le MÊME fait est rejoué par le rattrapage.
      final List<int> compteur2 = <int>[0];
      final DeclenchementRecalibrationProduction g2 = _gestionnaire(
        compteur: compteur2,
        lireCorpus: () async =>
            const EmpreinteCorpus(empreinte: 'e1', nbCourses: 2000),
        resetEnCours: () => false,
      );
      await g2.chargerEtat();
      expect(g2.clesVues, contains('2026-12/R1C1_19122026'),
          reason: 'l\'état doit être RÉELLEMENT relu');

      g2.surPublication(const ResultatOfficielPersiste(
          mois: '2026-12', courseKey: 'R1C1_19122026', source: 'L0'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(compteur2[0], 0,
          reason: 'une course déjà traitée ne doit RIEN relancer, même '
              'rejouée par le rattrapage');
    });

    test('B.2 — le rattrapage compte les faits DÉJÀ CONNUS séparément', () async {
      final List<int> compteur = <int>[0];
      final DeclenchementRecalibrationProduction g = _gestionnaire(
        compteur: compteur,
        lireCorpus: () async =>
            const EmpreinteCorpus(empreinte: 'e1', nbCourses: 2000),
        resetEnCours: () => false,
      );
      await g.chargerEtat();
      // Premier rattrapage : tout est nouveau.
      final BilanRattrapageDeclenchement b1 =
          await rattraperDeclenchementsAuDemarrage(
        gestionnaire: g,
        resetEnCours: () => false,
      );
      // Second rattrapage (redémarrage immédiat) : tout est déjà connu.
      await Future<void>.delayed(const Duration(milliseconds: 150));
      final BilanRattrapageDeclenchement b2 =
          await rattraperDeclenchementsAuDemarrage(
        gestionnaire: g,
        resetEnCours: () => false,
      );
      expect(b2.total, b1.total,
          reason: 'le corpus persisté n\'a pas changé entre les deux');
      if (b1.total > 0) {
        expect(b2.rejoues, 0,
            reason: 'témoin : plus rien de nouveau à rejouer');
        expect(b2.dejaConnus, b2.total,
            reason: 'tous les faits sont désormais connus du gestionnaire');
      }
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('C — CORPUS INCHANGÉ : aucune recalibration supplémentaire', () {
    test('C.1 — même empreinte ⇒ une seule exécution, même après rattrapage',
        () async {
      final List<int> compteur = <int>[0];
      final DeclenchementRecalibrationProduction g = _gestionnaire(
        compteur: compteur,
        lireCorpus: () async =>
            const EmpreinteCorpus(empreinte: 'e1', nbCourses: 2000),
        resetEnCours: () => false,
      );
      await g.chargerEtat();

      // Première publication : une exécution.
      g.surPublication(const ResultatOfficielPersiste(
          mois: '2026-12', courseKey: 'R1C1_19122026', source: 'L0'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(compteur[0], 1);

      // Rattrapage : l'empreinte du corpus est la MÊME ⇒ rien de plus.
      await rattraperDeclenchementsAuDemarrage(
        gestionnaire: g,
        resetEnCours: () => false,
      );
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(compteur[0], 1,
          reason: 'le rattrapage ne doit JAMAIS provoquer une réestimation '
              'sur un corpus inchangé : mesuré $compteur exécution(s)');
    });

    test('C.2 — le rattrapage n\'appelle AUCUNE fonction de recalibration', () {
      final String src = sansCommentaires(
          File('lib/services/rattrapage_declenchement_recalibration.dart')
              .readAsStringSync());
      // Il ne connaît ni le moteur, ni le service qui l'exécute.
      for (final String interdit in <String>[
        'recalibration_dynamique.dart',
        'service_recalibration_dynamique',
        'recalibrer(',
        'executerRecalibration',
        'ajusterBetaSoftmax',
        'kEffectifMinimalRecalibration',
        'declencheurArme',
        'kS82BetaFige',
      ]) {
        expect(src.contains(interdit), isFalse,
            reason: 'le rattrapage SIGNALE un fait, il ne recalibre pas : '
                '$interdit');
      }
      // Témoins positifs : il signale, et il lit les deux couches.
      expect(src.contains('surPublication('), isTrue,
          reason: 'le MÊME point d\'entrée que la notification');
      expect(src.contains('ArriveeOfficielleService'), isTrue);
      expect(src.contains('ResultatOfficielRepository'), isTrue);
    });

    test('C.3 — aucune cadence, aucun minuteur, aucune horloge', () {
      final String src = sansCommentaires(
          File('lib/services/rattrapage_declenchement_recalibration.dart')
              .readAsStringSync());
      for (final String interdit in <String>[
        'Timer',
        'Periodic',
        'DateTime.now',
        'Duration(',
      ]) {
        expect(src.contains(interdit), isFalse,
            reason: 'le rattrapage a lieu UNE fois à l\'amorçage : '
                'aucune périodicité, aucune horloge — $interdit');
      }
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('D — PUBLICATION SIMULTANÉE et rattrapage : ni concurrence ni doublon',
      () {
    test('D.1 — le MÊME fait publié ET rattrapé ne produit qu\'UNE exécution',
        () async {
      final List<int> compteur = <int>[0];
      final DeclenchementRecalibrationProduction g = _gestionnaire(
        compteur: compteur,
        lireCorpus: () async =>
            const EmpreinteCorpus(empreinte: 'e1', nbCourses: 2000),
        resetEnCours: () => false,
      );
      await g.chargerEtat();

      // La notification et le rattrapage portent la MÊME clé de fait :
      // c'est ce qui rend le doublon impossible par construction.
      final ResultatOfficielPersiste fait = const ResultatOfficielPersiste(
          mois: '2026-12', courseKey: 'R1C1_19122026', source: 'L0');
      g.surPublication(fait);
      final BilanRattrapageDeclenchement bilan =
          await rattraperDeclenchementsAuDemarrage(
        gestionnaire: g,
        resetEnCours: () => false,
      );
      await Future<void>.delayed(const Duration(milliseconds: 250));

      expect(compteur[0], 1,
          reason: 'un seul travail, jamais deux : mesuré $compteur');
      // Le fait est connu, et le bilan ne prétend pas avoir tout rejoué.
      expect(g.clesVues, contains('2026-12/R1C1_19122026'));
      expect(bilan.total, greaterThanOrEqualTo(0));
      // ⚠️ Le rattrapage a pu compter ce fait comme « rejoué » (il a été
      //    signalé) — ce qui compte est qu'AUCUNE exécution supplémentaire
      //    n'en soit née. C'est la déduplication du gestionnaire qui l'assure.
    });

    test('D.2 — aucun traitement CONCURRENT : une seule exécution en vol',
        () async {
      int enVol = 0;
      int maxEnVol = 0;
      final DeclenchementRecalibrationProduction g =
          DeclenchementRecalibrationProduction(
        lireCorpus: () async =>
            const EmpreinteCorpus(empreinte: 'e1', nbCourses: 2000),
        persister: (EtatDeclenchementRecalibration etat) =>
            persisterEtatDeclenchement(etat),
        maintenant: () => DateTime(2026, 12, 19, 10, 30),
        resetEnCours: () => false,
        executer: () async {
          enVol++;
          if (enVol > maxEnVol) maxEnVol = enVol;
          await Future<void>.delayed(const Duration(milliseconds: 30));
          enVol--;
          return const ResultatExecutionRecalibration(
            executee: true,
            empreinteUtilisee: 'e1',
          );
        },
      );
      await g.chargerEtat();

      // Publications ET rattrapage, DANS LA MÊME FENÊTRE TEMPORELLE.
      for (int i = 0; i < 6; i++) {
        g.surPublication(ResultatOfficielPersiste(
            mois: '2026-12', courseKey: 'C$i', source: 'L0'));
      }
      await rattraperDeclenchementsAuDemarrage(
        gestionnaire: g,
        resetEnCours: () => false,
      );
      for (int i = 6; i < 12; i++) {
        g.surPublication(ResultatOfficielPersiste(
            mois: '2026-12', courseKey: 'C$i', source: 'L1'));
      }
      await Future<void>.delayed(const Duration(milliseconds: 400));

      expect(maxEnVol, 1,
          reason: 'deux exécutions simultanées seraient une recalibration '
              'concurrente : mesuré $maxEnVol en vol');
    });

    test('D.3 — main.dart : le rattrapage est DANS l\'amorçage, après '
        'l\'installation, et sans attendre', () {
      final String src =
          sansCommentaires(File('lib/main.dart').readAsStringSync());
      final int posInstall = src.indexOf('installerDeclenchementRecalibration(');
      final int posRattrapage = src.indexOf('_rattraperDeclenchementsAuDemarrage(');
      final int posEffets = src.indexOf('Future<void> _effetsDeDemarrage()');
      expect(posInstall, greaterThan(0));
      expect(posRattrapage, greaterThan(0),
          reason: 'sans cet appel, les faits persistés avant l\'installation '
              'ne déclencheraient jamais rien');
      expect(posRattrapage, greaterThan(posInstall),
          reason: 'le rattrapage doit suivre l\'installation, pour que le '
              'gestionnaire existe quand il reçoit les faits');
      expect(posInstall, greaterThan(posEffets),
          reason: 'les deux vivent dans la séquence d\'amorçage');
      expect(src.contains('unawaited(_rattraperDeclenchementsAuDemarrage('),
          isTrue,
          reason: 'il ne doit JAMAIS bloquer le démarrage');
      // Et aucun écran ne l\'appelle.
      for (final FileSystemEntity f in Directory('lib/screens')
          .listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        expect(sansCommentaires(f.readAsStringSync())
                .contains('rattraperDeclenchementsAuDemarrage('),
            isFalse,
            reason: 'un écran ne rattrape pas un déclenchement : ${f.path}');
      }
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('E — RESTAURATION ou RÉINITIALISATION : aucun déclenchement prématuré',
      () {
    test('E.1 — barrière levée AVANT : rien n\'est rejoué', () async {
      final List<int> compteur = <int>[0];
      final DeclenchementRecalibrationProduction g = _gestionnaire(
        compteur: compteur,
        lireCorpus: () async =>
            const EmpreinteCorpus(empreinte: 'e1', nbCourses: 2000),
        resetEnCours: () => true, // ← réinitialisation en cours
      );
      await g.chargerEtat();

      final BilanRattrapageDeclenchement bilan =
          await rattraperDeclenchementsAuDemarrage(
        gestionnaire: g,
        resetEnCours: () => true,
      );
      await Future<void>.delayed(const Duration(milliseconds: 150));

      expect(bilan.refuseBarriere, isTrue,
          reason: 'la barrière doit être respectée');
      expect(bilan.rejoues, 0);
      expect(bilan.motif, isNotNull,
          reason: 'un refus doit être NOMMÉ, jamais silencieux');
      expect(compteur[0], 0,
          reason: 'aucun déclenchement pendant une réinitialisation');
    });

    test('E.2 — barrière levée PENDANT l\'énumération : le rattrapage '
        's\'arrête, aucune clé n\'est signalée', () async {
      final List<int> compteur = <int>[0];
      int appels = 0;
      // La barrière se lève au DEUXIÈME appel : entre les deux lectures du
      // rattrapage (avant et après l'énumération).
      bool barriere() {
        appels++;
        return appels >= 2;
      }

      final DeclenchementRecalibrationProduction g = _gestionnaire(
        compteur: compteur,
        lireCorpus: () async =>
            const EmpreinteCorpus(empreinte: 'e1', nbCourses: 2000),
        resetEnCours: barriere,
      );
      await g.chargerEtat();

      final BilanRattrapageDeclenchement bilan =
          await rattraperDeclenchementsAuDemarrage(
        gestionnaire: g,
        resetEnCours: barriere,
      );
      await Future<void>.delayed(const Duration(milliseconds: 150));

      expect(bilan.refuseBarriere, isTrue,
          reason: 'la barrière levée pendant l\'énumération doit interrompre '
              'le rattrapage');
      expect(bilan.rejoues, 0);
      expect(compteur[0], 0);
    });

    test('E.3 — le gestionnaire refuse AUSSI la notification pendant une '
        'réinitialisation : la protection est redondante', () async {
      final List<int> compteur = <int>[0];
      final DeclenchementRecalibrationProduction g = _gestionnaire(
        compteur: compteur,
        lireCorpus: () async =>
            const EmpreinteCorpus(empreinte: 'e1', nbCourses: 2000),
        resetEnCours: () => true,
      );
      await g.chargerEtat();
      final IssueDeclenchementRecalibration issue = await g.traiter();
      expect(issue, IssueDeclenchementRecalibration.refuseeResetEnCours,
          reason: 'le gestionnaire a SA propre barrière : le rattrapage ne '
              'l\'a pas affaiblie');
      expect(compteur[0], 0);
    });
  });
}
