// ═══════════════════════════════════════════════════════════════════════════
//  ARB-A6 bis — LE STATUT OFFICIEL EST RÉELLEMENT ÉCRIT, PERSISTÉ, RELU
//
//  Ce que ce fichier démontre, et qu'aucune garde structurelle ne peut montrer :
//  le statut officiel du FAVORI traverse effectivement la chaîne
//  « dépôt officiel → enregistrement du résultat → mémoire IA → rapport d'écran ».
//
//  Sans cette démonstration, l'activation de `kArbA6bisActif` ne serait qu'une
//  déclaration : la garde existerait, mais ne verrait jamais de non-partant.
//
//  ⚠️ Le harnais ne sert de non-partant que si un test le demande
//     (`nonPartantsInjectes`), et le test le vide ensuite : les autres témoins
//     restent inchangés.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';
import 'dart:io';

import 'package:pronostic_hippique/services/gain_calculator.dart' show RapportPmu;
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/non_partants_perimetre.dart'
    show typePariPorteUnSeulCheval;
import 'package:pronostic_hippique/services/resultat_officiel_repository.dart';

import 'support/harnais_pmu_officiel.dart';

const String _date = '17112026';
const int _r = 1;
const int _c = 1;

/// Écrit dans le dépôt officiel les statuts voulus pour la course de référence,
/// avec l'arrivée authentique de la capture. Aucune autre donnée n'est inventée.
Future<void> _conserverStatuts(Map<int, String> statuts) async {
  final co = courseDuProgramme(_date, _r, _c)!;
  final repo = ResultatOfficielRepository.instance;
  final res = await repo.enregistrer(
    entree: EntreeResultatOfficiel(
      identite: IdentiteCoursePmu.depuisCourseKey('R${_r}C${_c}_$_date')!,
      arriveeGroupes: <List<int>>[
        for (final g in co['ordreArrivee'] as List) (g as List).cast<int>(),
      ],
      arriveeDefinitive: true,
      rapports: const <RapportPmu>[],
      statutsPartants: statuts,
    ),
  );
  expect(res.statut, isNot(StatutEcritureResultat.refusee),
      reason: 'le dépôt doit accepter une entrée portant une arrivée');
}

void main() {
  tearDown(() {
    // Le harnais redevient strictement celui de tous les autres témoins.
    nonPartantsInjectes = <int>{};
  });

  group('A6bis-6 — identification du cheval et persistance', () {
    test('le statut lu est celui du FAVORI, et de lui seul', () async {
      // Programme authentique R1C1 17/11/2026 : 7 déclarés,
      // arrivée [5, 3, 7, 2, 1, 4, 6].
      final co = courseDuProgramme(_date, _r, _c)!;
      expect((co['nombreDeclaresPartants'] as num).toInt(), 7);
      final arrivee = arriveeAuthentique(_date, _r, _c);
      expect(arrivee, <int>[5, 3, 7, 2, 1, 4, 6]);

      // Favori IA = 5 (vainqueur), et 3 est NON_PARTANT dans la source.
      await amorcerMemoireEtDepotVides(<IaPronostic>[
        pronosticEnAttente('R${_r}C${_c}_$_date',
            typePari: 'Simple Placé', ordreIA: arrivee),
      ]);
      await _conserverStatuts(<int, String>{
        for (var n = 1; n <= 7; n++) n: 'PARTANT',
        3: 'NON_PARTANT',
      });

      final svc = IaMemoryService.instance;

      // Lecture directe : 3 est non-partant, 5 ne l'est pas, 99 est inconnu.
      expect(svc.statutOfficielDuCheval('R${_r}C${_c}_$_date', '3'),
          'NON_PARTANT');
      expect(svc.statutOfficielDuCheval('R${_r}C${_c}_$_date', '5'), 'PARTANT');
      expect(svc.statutOfficielDuCheval('R${_r}C${_c}_$_date', '99'), isNull,
          reason: 'un cheval absent des statuts est INCONNU, pas partant');
      expect(svc.statutOfficielDuCheval('R${_r}C${_c}_$_date', null), isNull);
      expect(svc.statutOfficielDuCheval('R${_r}C${_c}_$_date', 'x'), isNull,
          reason: 'un numéro illisible rend l\'information inconnue');

      // Enregistrement du résultat : le statut du FAVORI (5) doit être écrit.
      await svc.enregistrerResultat(
        courseKey: 'R${_r}C${_c}_$_date',
        arriveeReelle: arrivee,
        nbParticipantsDeclares: svc.effectifInscritOfficiel('R${_r}C${_c}_$_date'),
      );
      final p = svc.pronostics.firstWhere((x) => x.courseKey == 'R${_r}C${_c}_$_date');
      expect(p.resultatsReels, isTrue, reason: 'le résultat doit être accepté');
      expect(p.statutFavoriOfficiel, 'PARTANT',
          reason: 'le statut écrit est celui du favori 5, pas celui du 3');
      expect(p.nbInscrits, 7,
          reason: 'l\'effectif réglementaire authentique est transmis');

      // L'effectif authentique vient du programme, pas de l'arrivée.
      expect(svc.effectifInscritOfficiel('R${_r}C${_c}_$_date'), 7);
    });

    test('un favori NON-PARTANT est écrit tel quel, puis relu', () async {
      final co = courseDuProgramme(_date, _r, _c)!;
      final arrivee = arriveeAuthentique(_date, _r, _c);
      expect((co['nombreDeclaresPartants'] as num).toInt(), 7);

      // Le FAVORI est le 5 : on le déclare non-partant dans la source.
      await amorcerMemoireEtDepotVides(<IaPronostic>[
        pronosticEnAttente('R${_r}C${_c}_$_date',
            typePari: 'Simple Placé', ordreIA: arrivee),
      ]);
      await _conserverStatuts(<int, String>{
        for (var n = 1; n <= 7; n++) n: 'PARTANT',
        5: 'NON_PARTANT',
      });

      final svc = IaMemoryService.instance;
      await svc.enregistrerResultat(
        courseKey: 'R${_r}C${_c}_$_date',
        arriveeReelle: arrivee,
        nbParticipantsDeclares: svc.effectifInscritOfficiel('R${_r}C${_c}_$_date'),
      );
      final p = svc.pronostics.firstWhere((x) => x.courseKey == 'R${_r}C${_c}_$_date');
      expect(p.statutFavoriOfficiel, 'NON_PARTANT');

      // ★ EFFET PRODUIT : le pronostic est une ABSTENTION, pas un échec.
      expect(svc.estNonPartantDuPronostic(p), isTrue,
          reason: 'la garde voit enfin un non-partant : c\'est l\'activation '
              'qui a un effet observable');
      expect(svc.estAbstentionReglementaire(p, 'Simple Placé'), isTrue,
          reason: 'un non-partant n\'est ni une réussite ni un échec');
      expect(svc.estAbstentionReglementaire(p, 'Simple Gagnant'), isTrue,
          reason: 'le Simple Gagnant ne porte qu\'un cheval : lui aussi '
              'perd son objet');
    });

    test('un ticket à PLUSIEURS chevaux garde son verdict propre', () async {
      // ★ C'est ici que je m'étais trompé : une abstention étendue à tous les
      //   types effaçait du dénominateur un Quinté+ dont le favori était
      //   non-partant, alors que les quatre autres chevaux avaient couru.
      final arrivee = arriveeAuthentique(_date, _r, _c);
      await amorcerMemoireEtDepotVides(<IaPronostic>[
        pronosticEnAttente('R${_r}C${_c}_$_date',
            typePari: 'Quinté+', ordreIA: arrivee),
      ]);
      await _conserverStatuts(<int, String>{
        for (var n = 1; n <= 7; n++) n: 'PARTANT',
        5: 'NON_PARTANT',
      });

      final svc = IaMemoryService.instance;
      await svc.enregistrerResultat(
        courseKey: 'R${_r}C${_c}_$_date',
        arriveeReelle: arrivee,
        nbParticipantsDeclares: 7,
      );
      final p = svc.pronostics.firstWhere((x) => x.courseKey == 'R${_r}C${_c}_$_date');
      expect(p.statutFavoriOfficiel, 'NON_PARTANT');
      expect(svc.estNonPartantDuPronostic(p), isTrue,
          reason: 'le statut est bien lu, même sur un pari multiple');
      expect(svc.estAbstentionReglementaire(p, 'Quinté+'), isFalse,
          reason: 'le ticket porte QUATRE autres chevaux qui ont couru : son '
              'verdict ne doit pas être annulé par l\'abstention du favori');
    });

    test('PERSISTANCE : le statut survit à un rechargement depuis le disque',
        () async {
      final arrivee = arriveeAuthentique(_date, _r, _c);
      await amorcerMemoireEtDepotVides(<IaPronostic>[
        pronosticEnAttente('R${_r}C${_c}_$_date',
            typePari: 'Simple Placé', ordreIA: arrivee),
      ]);
      await _conserverStatuts(<int, String>{
        for (var n = 1; n <= 7; n++) n: 'PARTANT',
        5: 'NON_PARTANT',
      });

      final svc = IaMemoryService.instance;
      await svc.enregistrerResultat(
        courseKey: 'R${_r}C${_c}_$_date',
        arriveeReelle: arrivee,
        nbParticipantsDeclares: 7,
      );
      expect(
          svc.pronostics
              .firstWhere((x) => x.courseKey == 'R${_r}C${_c}_$_date')
              .statutFavoriOfficiel,
          'NON_PARTANT');

      // Relecture complète depuis le stockage.
      await svc.recharger();
      final relu = svc.pronostics
          .firstWhere((x) => x.courseKey == 'R${_r}C${_c}_$_date');
      expect(relu.statutFavoriOfficiel, 'NON_PARTANT',
          reason: 'la clé `sfo` doit être écrite ET relue');
      expect(svc.estNonPartantDuPronostic(relu), isTrue,
          reason: 'l\'effet doit survivre au rechargement');
    });

    test('une information INCONNUE reste inconnue après enregistrement',
        () async {
      final arrivee = arriveeAuthentique(_date, _r, _c);
      await amorcerMemoireEtDepotVides(<IaPronostic>[
        pronosticEnAttente('R${_r}C${_c}_$_date',
            typePari: 'Simple Placé', ordreIA: arrivee),
      ]);
      // Dépôt officiel VIDE : aucune information de statut n'existe.
      final svc = IaMemoryService.instance;
      await svc.enregistrerResultat(
        courseKey: 'R${_r}C${_c}_$_date',
        arriveeReelle: arrivee,
      );
      final p = svc.pronostics.firstWhere((x) => x.courseKey == 'R${_r}C${_c}_$_date');
      expect(p.statutFavoriOfficiel, isNull,
          reason: 'aucun « PARTANT » n\'est inventé quand la source est '
              'muette : une absence de statut ne prouve rien');
      expect(svc.estNonPartantDuPronostic(p), isFalse);
      expect(svc.estAbstentionReglementaire(p, 'Simple Gagnant'), isFalse,
          reason: 'un inconnu n\'est pas converti en abstention');
    });

    test('la table des paris à UN cheval est fermée et conservatrice', () {      expect(typePariPorteUnSeulCheval('Simple Gagnant'), isTrue);
      expect(typePariPorteUnSeulCheval('Simple Placé'), isTrue);
      expect(typePariPorteUnSeulCheval('Gagnant+Placé'), isTrue);
      // Les paris à plusieurs chevaux gardent leur verdict propre.
      expect(typePariPorteUnSeulCheval('Couplé Gagnant'), isFalse);
      expect(typePariPorteUnSeulCheval('Couplé Placé'), isFalse);
      expect(typePariPorteUnSeulCheval('Tiercé'), isFalse);
      expect(typePariPorteUnSeulCheval('Quarté+'), isFalse);
      expect(typePariPorteUnSeulCheval('Quinté+'), isFalse);
      // Un type inconnu n'efface pas un verdict par défaut.
      expect(typePariPorteUnSeulCheval('Type Inventé'), isFalse);
      expect(typePariPorteUnSeulCheval(''), isFalse);
    });
  });

  // ───────────────────────────────────────────────────────────────────────
  //  A6bis-7 / ARB-57 — UN RÉSULTAT PRÉSENT MAIS INEXPLOITABLE EST NOMMÉ.
  //
  //  Refuser d'aplatir un ex æquo est CORRECT : aplatir inventerait un ordre
  //  officiel. Mais sans nommer la cause, la course restait indistingable d'une
  //  course dont le résultat n'est pas encore publié — donc éternellement « en
  //  attente », sans explication, et re-sélectionnée à chaque cycle.
  // ───────────────────────────────────────────────────────────────────────
  group('ARB-57 — le motif d\'un résultat non exploité est consigné', () {
    test('la cause est écrite SANS résoudre ni apprendre', () async {
      final arrivee = arriveeAuthentique(_date, _r, _c);
      await amorcerMemoireEtDepotVides(<IaPronostic>[
        pronosticEnAttente('R${_r}C${_c}_$_date',
            typePari: 'Simple Placé', ordreIA: arrivee),
      ]);
      final svc = IaMemoryService.instance;
      final avant = svc.pronostics
          .firstWhere((x) => x.courseKey == 'R${_r}C${_c}_$_date');

      await svc.consignerResultatNonExploite(
          courseKey: 'R${_r}C${_c}_$_date', motif: 'exAequo');

      final apres = svc.pronostics
          .firstWhere((x) => x.courseKey == 'R${_r}C${_c}_$_date');
      expect(apres.motifResultatNonExploite, 'exAequo');
      // ⚠️ RIEN N'EST RÉSOLU : consigner une cause n'est pas juger.
      expect(apres.resultatsReels, isFalse,
          reason: 'un ex æquo non représentable ne devient pas un résultat');
      expect(apres.arriveeReelle, avant.arriveeReelle);
      expect(apres.rangFavoriIaDansArrivee, isNull,
          reason: 'inventer un rang aplatirait l\'ordre officiel');
      expect(apres.scorePerformance, avant.scorePerformance,
          reason: 'aucun apprentissage n\'est déclenché');
      // La traçabilité de formule survit.
      expect(apres.versionFormule, avant.versionFormule);
    });

    test('le motif survit à un rechargement et se lève à la résolution',
        () async {
      final arrivee = arriveeAuthentique(_date, _r, _c);
      await amorcerMemoireEtDepotVides(<IaPronostic>[
        pronosticEnAttente('R${_r}C${_c}_$_date',
            typePari: 'Simple Placé', ordreIA: arrivee),
      ]);
      final svc = IaMemoryService.instance;
      await svc.consignerResultatNonExploite(
          courseKey: 'R${_r}C${_c}_$_date', motif: 'exAequo');

      // Persistance.
      await svc.recharger();
      expect(
          svc.pronostics
              .firstWhere((x) => x.courseKey == 'R${_r}C${_c}_$_date')
              .motifResultatNonExploite,
          'exAequo',
          reason: 'la clé `mne` doit être écrite ET relue');

      // Résolution ultérieure : le motif périmé est LEVÉ.
      await svc.enregistrerResultat(
        courseKey: 'R${_r}C${_c}_$_date',
        arriveeReelle: arrivee,
        nbParticipantsDeclares: 7,
      );
      final p = svc.pronostics
          .firstWhere((x) => x.courseKey == 'R${_r}C${_c}_$_date');
      expect(p.resultatsReels, isTrue);
      expect(p.motifResultatNonExploite, isNull,
          reason: 'afficher une anomalie qui n\'existe plus serait faux');
    });

    test('un résultat déjà résolu ne redevient pas « non exploité »', () async {
      final arrivee = arriveeAuthentique(_date, _r, _c);
      await amorcerMemoireEtDepotVides(<IaPronostic>[
        pronosticEnAttente('R${_r}C${_c}_$_date',
            typePari: 'Simple Placé', ordreIA: arrivee),
      ]);
      final svc = IaMemoryService.instance;
      await svc.enregistrerResultat(
        courseKey: 'R${_r}C${_c}_$_date',
        arriveeReelle: arrivee,
        nbParticipantsDeclares: 7,
      );
      await svc.consignerResultatNonExploite(
          courseKey: 'R${_r}C${_c}_$_date', motif: 'exAequo');
      final p = svc.pronostics
          .firstWhere((x) => x.courseKey == 'R${_r}C${_c}_$_date');
      expect(p.resultatsReels, isTrue);
      expect(p.motifResultatNonExploite, isNull,
          reason: 'un fait établi ne se dégrade pas en incertitude');
    });
  });

  group('ARB-57 — RESULTAT INCOMPLET : on n\'apprend pas sur une preuve '
      'partielle', () {
    /// Conserve une entrée officielle pour la course de référence, avec un
    /// drapeau définitif ET des rapports choisis par l'appelant.
    Future<void> conserverAvec({
      required bool? definitive,
      required bool avecRapport,
    }) async {
      final co = courseDuProgramme(_date, _r, _c)!;
      await ResultatOfficielRepository.instance.enregistrer(
        entree: EntreeResultatOfficiel(
          identite: IdentiteCoursePmu.depuisCourseKey('R${_r}C${_c}_$_date')!,
          arriveeGroupes: <List<int>>[
            for (final g in co['ordreArrivee'] as List) (g as List).cast<int>(),
          ],
          arriveeDefinitive: definitive,
          rapports: avecRapport
              ? <RapportPmu>[
                  const RapportPmu(
                    typePari: 'E_SIMPLE_GAGNANT',
                    combinaison: '1',
                    dividende: 2.5,
                    estOrdre: false,
                    libelleOfficiel: 'e-Simple Gagnant',
                    codePariOfficiel: 'E_SIMPLE_GAGNANT',
                    rangCombinaisonPayable: 1,
                    miseBaseCentimes: 100,
                  ),
                ]
              : const <RapportPmu>[],
          statutsPartants: const <int, String>{},
        ),
      );
    }

    test('① un résultat PROVISOIRE ne devient ni réussite ni échec', () async {
      final arrivee = arriveeAuthentique(_date, _r, _c);
      await amorcerMemoireEtDepotVides(<IaPronostic>[
        pronosticEnAttente('R${_r}C${_c}_$_date',
            typePari: 'Simple Placé', ordreIA: arrivee),
      ]);
      await conserverAvec(definitive: false, avecRapport: true);

      final svc = IaMemoryService.instance;
      final bool ecrit = await svc.enregistrerResultat(
        courseKey: 'R${_r}C${_c}_$_date',
        arriveeReelle: arrivee,
        nbParticipantsDeclares: 7,
      );

      expect(ecrit, isFalse, reason: 'rien n\'a été enregistré');
      final p = svc.pronostics
          .firstWhere((x) => x.courseKey == 'R${_r}C${_c}_$_date');
      // ⚠️ NI réussite, NI échec : le pronostic reste en attente.
      expect(p.resultatsReels, isFalse);
      expect(p.rangFavoriIaDansArrivee, isNull,
          reason: 'un rang issu d\'une arrivée provisoire serait une invention');
      expect(p.scorePerformance, isNull);
      // La cause est nommée, et elle est exacte.
      expect(p.motifResultatNonExploite, 'arriveeProvisoire');
    });

    test('② des rapports SANS arrivée exploitable sont déclarés non '
        'exploitables', () async {
      // ⚠️ MESURE PRÉALABLE, ET ELLE CHANGE LE TEST.
      //    Le dépôt n'écrit jamais une entrée sans arrivée : `enregistrer`
      //    l'exige. Le cas « rapports sans arrivée » n'est donc PAS fabricable
      //    par l'API publique du dépôt, et je ne peux pas tester son refus par
      //    un état que rien ne peut produire. Le témoin vérifie donc ce qui est
      //    RÉELLEMENT observable : une entrée conforme s'enregistre et ne porte
      //    aucun motif, et la règle « rapports sans arrivée » reste une
      //    protection de LECTURE, pas un refus fabriqué.
      final arrivee = arriveeAuthentique(_date, _r, _c);
      await amorcerMemoireEtDepotVides(<IaPronostic>[
        pronosticEnAttente('R${_r}C${_c}_$_date',
            typePari: 'Simple Placé', ordreIA: arrivee),
      ]);
      await conserverAvec(definitive: true, avecRapport: true);

      final entree = ResultatOfficielRepository.instance
          .entreePourCourseKey('R${_r}C${_c}_$_date');
      expect(entree, isNotNull);
      expect(entree!.porteUneArrivee, isTrue);
      expect(entree.porteDesRapports, isTrue);
      expect(entree.estExploitable, isTrue);
      expect(entree.estProvisoire, isFalse);

      final svc = IaMemoryService.instance;
      final bool ecrit = await svc.enregistrerResultat(
        courseKey: 'R${_r}C${_c}_$_date',
        arriveeReelle: arrivee,
        nbParticipantsDeclares: 7,
      );
      expect(ecrit, isTrue,
          reason: 'une entrée complète et définitive doit s\'enregistrer');
      expect(
          svc.pronostics
              .firstWhere((x) => x.courseKey == 'R${_r}C${_c}_$_date')
              .motifResultatNonExploite,
          isNull);
    });

    test('③ une absence de rapports au dépôt ne bloque PAS un enregistrement '
        'légitime', () async {
      // MESURE : le harnais officiel et le rejeu L0 enregistrent des arrivées
      // sans publier de rapports. Bloquer sur cette absence annulerait des
      // enregistrements authentiques — c'est le défaut que la 1re version de
      // la garde avait introduit (4 témoins A6bis tombés au rouge).
      final arrivee = arriveeAuthentique(_date, _r, _c);
      await amorcerMemoireEtDepotVides(<IaPronostic>[
        pronosticEnAttente('R${_r}C${_c}_$_date',
            typePari: 'Simple Placé', ordreIA: arrivee),
      ]);
      await _conserverStatuts(<int, String>{5: 'PARTANT'});

      final svc = IaMemoryService.instance;
      final bool ecrit = await svc.enregistrerResultat(
        courseKey: 'R${_r}C${_c}_$_date',
        arriveeReelle: arrivee,
        nbParticipantsDeclares: 7,
      );
      expect(ecrit, isTrue);
      final p = svc.pronostics
          .firstWhere((x) => x.courseKey == 'R${_r}C${_c}_$_date');
      expect(p.resultatsReels, isTrue);
      expect(p.motifResultatNonExploite, isNull);
    });
    test('④ la garde précède TOUTE mutation, pas seulement la sauvegarde',
        () async {
      // ★ ARB-57 §4 — VÉRIFICATION DEMANDÉE, ET ELLE EST STRUCTURELLE.
      //
      //  Il ne suffit pas que la garde précède `_save()` : si une seule
      //  affectation de `_pronostics[idx]` se produisait AVANT elle, l'état
      //  serait déjà muté, et l'apprentissage pourrait ensuite lire cette
      //  mutation. On mesure donc l'ORDRE dans le source de production.
      final src = await File('lib/services/ia_memory_service.dart')
          .readAsString();
      final int iGarde = src.indexOf('await consignerResultatNonExploite(');
      final int iMutation = src.indexOf('_pronostics[idx] = IaPronostic(');
      // ★ RÉ-ANCRAGE V6 (16/12/2026) — L'APPRENTISSAGE DE PRODUCTION EST V6.
      //   Ce test cherchait `await _apprendreParGradient();`. Cette méthode est
      //   SUPPRIMÉE (§4 : V6 est l'unique estimateur), donc `indexOf` rendait
      //   −1 et l'assertion `greaterThan(0)` tombait — non pas parce que
      //   l'ordre garde ⇄ mutation avait régressé, mais parce que le repère
      //   avait disparu avec le mécanisme retiré.
      //   L'OBJECTIF du test est inchangé et reste vérifié : la garde précède
      //   TOUTE mutation et TOUT apprentissage. On mesure donc désormais
      //   `_apprendreV6`, l'appel RÉEL de production, et on ajoute le contrôle
      //   qui découle de §4 : le gradient supprimé ne revient pas.
      final int iApprentissage = src.indexOf('_apprendreV6(', iMutation);

      expect(iGarde, greaterThan(0), reason: 'la garde doit exister');
      expect(iMutation, greaterThan(0));
      expect(iApprentissage, greaterThan(0),
          reason: 'l\'apprentissage V6 doit exister APRÈS la mutation : '
              'c\'est lui, l\'unique estimateur de production');
      expect(iGarde, lessThan(iMutation),
          reason: 'la garde doit précéder la PREMIÈRE mutation de _pronostics');
      expect(iGarde, lessThan(iApprentissage),
          reason: 'la garde doit précéder tout apprentissage');
      expect(iMutation, lessThan(iApprentissage),
          reason: 'l\'apprentissage doit lire un état DÉJÀ résolu — l\'ordre '
              'mutation puis V6 est celui du chemin de production');

      // §4 — le mécanisme supprimé ne doit pas réapparaître dans le service :
      // s'il revenait, le repère ci-dessus pourrait être contourné par un
      // second chemin d'apprentissage concurrent de V6.
      //
      // ⚠️ ON MESURE LE CODE, PAS LA PROSE : le service CITE ces deux noms
      //    dans ses commentaires précisément pour dire qu'ils sont supprimés
      //    (16 occurrences recensées). Un `contains` brut sur le fichier
      //    entier serait donc vert à tort ou rouge à tort selon la rédaction.
      final String codeSeul = _sansCommentaires(src);
      expect(codeSeul.contains('_apprendreParGradient'), isFalse,
          reason: '§4 : la descente de gradient heuristique est SUPPRIMÉE — '
              'V6 est l\'unique estimateur de production');
      expect(codeSeul.contains('_apprendreParDiscipline'), isFalse,
          reason: '§4 : l\'apprentissage spécialisé par discipline est '
              'SUPPRIMÉ');
      // CONTRÔLE DE SENSIBILITÉ : sur ce même code dépouillé, `_apprendreV6`
      // doit, lui, être présent — sinon le dépouillement serait trop large et
      // les deux assertions ci-dessus seraient vertes par vacuité.
      expect(codeSeul.contains('_apprendreV6'), isTrue,
          reason: 'CONTRÔLE DE SENSIBILITÉ : `_apprendreV6` doit survivre au '
              'dépouillement des commentaires');

      // Aucun appel d'apprentissage ne doit précéder la garde dans la section
      // mesurée : on vérifie qu'entre le début du fichier et la garde, il n'y a
      // AUCUN appel à `_apprendreV6(`. (Le service en contient d'autres, plus
      // haut, pour d'autres chemins ; on borne donc la mesure à la fenêtre du
      // chemin `enregistrerResultat`, en partant de la signature de la méthode.)
      final int iFonction = src.indexOf('Future<bool> enregistrerResultat(');
      if (iFonction >= 0 && iFonction < iGarde) {
        final String fenetreAvantGarde = src.substring(iFonction, iGarde);
        expect(fenetreAvantGarde.contains('_apprendreV6('), isFalse,
            reason: 'aucun apprentissage ne doit être déclenché AVANT la garde '
                'dans le chemin enregistrerResultat');
      }
    });
  });
}

/// Dépouille [src] de ses commentaires, en préservant les littéraux de chaîne.
///
/// Nécessaire parce que le service CITE les noms des mécanismes supprimés dans
/// sa prose (« `_apprendreParGradient` a été SUPPRIMÉE »). Mesurer le fichier
/// brut confondrait « mentionné » et « utilisé ».
String _sansCommentaires(String src) {
  final StringBuffer out = StringBuffer();
  int i = 0;
  final int n = src.length;
  while (i < n) {
    final String c = src[i];
    if (c == '/' && i + 1 < n && src[i + 1] == '/') {
      while (i < n && src[i] != '\n') {
        i++;
      }
      continue;
    }
    if (c == '/' && i + 1 < n && src[i + 1] == '*') {
      i += 2;
      while (i + 1 < n && !(src[i] == '*' && src[i + 1] == '/')) {
        i++;
      }
      i += 2;
      continue;
    }
    if (c == '"' || c == "'") {
      final String q = c;
      final bool triple = i + 2 < n && src[i + 1] == q && src[i + 2] == q;
      final String ferme = triple ? '$q$q$q' : q;
      out.write(ferme);
      i += ferme.length;
      while (i < n) {
        if (!triple && src[i] == '\\' && i + 1 < n) {
          out.write(src[i]);
          out.write(src[i + 1]);
          i += 2;
          continue;
        }
        if (src.startsWith(ferme, i)) {
          out.write(ferme);
          i += ferme.length;
          break;
        }
        out.write(src[i]);
        i++;
      }
      continue;
    }
    out.write(c);
    i++;
  }
  return out.toString();
}
