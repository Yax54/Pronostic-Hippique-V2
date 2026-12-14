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

import 'package:pronostic_hippique/services/gain_calculator.dart' show RapportPmu;
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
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
      // Et il n'entre pas au dénominateur de l'apprentissage.
      expect(svc.estAbstentionReglementaire(p, 'Simple Gagnant'), isTrue,
          reason: 'l\'exigence ne se limite pas au pari placé');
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
  });
}
