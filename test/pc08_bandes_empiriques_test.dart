// ═══════════════════════════════════════════════════════════════════════════
//  PC-08 / NA-19 — TÉMOINS DES BANDES EMPIRIQUES DE DIVIDENDES
//
//  Ce que ces témoins prouvent, et rien de plus :
//    ① les bandes portent les quantiles RÉELLEMENT MESURÉS sur le corpus
//       officiel (72 courses, 01/10 → 31/10/2026), pas des valeurs inventées ;
//    ② le « facteur cote » arbitraire (`coteMoy/10`, borné 0,5–5) a DISPARU :
//       deux jeux de cotes très différents donnent EXACTEMENT les mêmes
//       montants — c'est la preuve d'une suppression, pas d'un ajustement ;
//    ③ la mise met la bande à l'échelle LINÉAIREMENT (dividendes « pour 1 € ») ;
//    ④ une catégorie sans données rend une estimation INDISPONIBLE — jamais 0 ;
//    ⑤ les libellés portent la médiane et n'annoncent pas une garantie ;
//    ⑥ ordre et désordre ne sont jamais confondus (effectifs et montants
//       distincts) ;
//    ⑦ AUCUN moteur officiel de gains n'importe ce fichier.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/services/gain_calculator.dart';

/// Deux jeux de cotes volontairement TRÈS éloignés : favori contre outsiders.
const List<double> _cotesFavoris = <double>[1.8, 2.1, 2.4];
const List<double> _cotesOutsiders = <double>[38.0, 52.0, 71.0];

void main() {
  group('PC-08 — bandes empiriques de dividendes', () {
    test('① les bandes portent les valeurs MESURÉES sur le corpus officiel',
        () {
      // Valeurs issues de `recherche_math/corpus/rapports/` (2 614 fichiers),
      // 72 courses du 01/10/2026 au 31/10/2026, dividendes pour 1 € de mise.
      expect(GainCalculator.kTierceDesordre.p10, 11.60);
      expect(GainCalculator.kTierceDesordre.mediane, 62.15);
      expect(GainCalculator.kTierceDesordre.p90, 352.28);
      expect(GainCalculator.kTierceDesordre.effectif, 72);
      expect(GainCalculator.kTierceDesordre.nbCourses, 72);

      expect(GainCalculator.kTierceOrdre.mediane, 395.30);
      expect(GainCalculator.kQuarteDesordre.mediane, 172.50);
      expect(GainCalculator.kQuarteOrdre.mediane, 1885.65);
      expect(GainCalculator.kQuinteDesordre.mediane, 237.60);
      expect(GainCalculator.kQuinteOrdre.mediane, 15940.60);
      expect(GainCalculator.kQuinteBonus4sur5.mediane, 7.40);

      // Toutes les catégories sont disponibles et cohérentes.
      for (final b in <BandeEmpiriqueDividende>[
        GainCalculator.kTierceDesordre,
        GainCalculator.kTierceOrdre,
        GainCalculator.kQuarteDesordre,
        GainCalculator.kQuarteOrdre,
        GainCalculator.kQuinteDesordre,
        GainCalculator.kQuinteOrdre,
        GainCalculator.kQuinteBonus4sur5,
      ]) {
        expect(b.estDisponible, isTrue);
        expect(b.p10! <= b.mediane! && b.mediane! <= b.p90!, isTrue,
            reason: 'quantiles ordonnés');
      }
    });

    test('② le FACTEUR COTE a disparu : les cotes n\'influencent plus rien', () {
      final a = GainCalculator.tierce(10.0, _cotesFavoris, 14);
      final b = GainCalculator.tierce(10.0, _cotesOutsiders, 14);
      expect(a.fourchetteMinDesordre, b.fourchetteMinDesordre);
      expect(a.fourchetteMaxDesordre, b.fourchetteMaxDesordre);
      expect(a.fourchetteMedianeDesordre, b.fourchetteMedianeDesordre);
      expect(a.fourchetteMinOrdre, b.fourchetteMinOrdre);
      expect(a.fourchetteMaxOrdre, b.fourchetteMaxOrdre);

      final q4a = GainCalculator.quarte(10.0, <double>[1.8, 2.1, 2.4, 2.9], 14);
      final q4b =
          GainCalculator.quarte(10.0, <double>[38.0, 52.0, 71.0, 90.0], 14);
      expect(q4a.fourchetteMedianeOrdre, q4b.fourchetteMedianeOrdre);

      final q5a = GainCalculator.quinte(
          10.0, <double>[1.8, 2.1, 2.4, 2.9, 3.4], 16);
      final q5b = GainCalculator.quinte(
          10.0, <double>[38.0, 52.0, 71.0, 90.0, 120.0], 16);
      expect(q5a.fourchetteMedianeOrdre, q5b.fourchetteMedianeOrdre);
      expect(q5a.fourchetteMediane4sur5, q5b.fourchetteMediane4sur5);
    });

    test('③ la mise met la bande à l\'échelle linéairement', () {
      // Dividendes « pour 1 € » : 10 € de mise = 10 × le dividende unitaire.
      final r = GainCalculator.tierce(10.0, _cotesFavoris, 14);
      expect(r.fourchetteMedianeDesordre, closeTo(62.15 * 10, 0.01));
      expect(r.fourchetteMinDesordre, closeTo(11.60 * 10, 0.01));
      expect(r.fourchetteMaxOrdre, closeTo(2044.75 * 10, 0.01));

      final demi = GainCalculator.tierce(5.0, _cotesFavoris, 14);
      expect(demi.fourchetteMedianeDesordre,
          closeTo(r.fourchetteMedianeDesordre! / 2, 0.01));
    });

    test('④ catégorie sans données ⇒ INDISPONIBLE, jamais zéro', () {
      expect(BandeEmpiriqueDividende.indisponible.estDisponible, isFalse);
      expect(BandeEmpiriqueDividende.indisponible.pourMise(10.0), isNull);
      // Une mise nulle ou négative ne produit aucune bande : c'est une
      // impossibilité de calcul, pas un montant de 0 €.
      expect(GainCalculator.tierce(0.0, _cotesFavoris, 14).estFourchette,
          isFalse);
      expect(GainCalculator.tierce(-5.0, _cotesFavoris, 14).estFourchette,
          isFalse);
    });

    test('⑤ les libellés portent la médiane et ne promettent rien', () {
      final r = GainCalculator.quinte(
          10.0, <double>[1.8, 2.1, 2.4, 2.9, 3.4], 16);
      expect(r.labelFourchetteOrdre, contains('méd.'));
      expect(r.labelFourchetteDesordre, contains('méd.'));
      expect(r.labelFourchette4sur5, contains('méd.'));
      // La mention affichable dit explicitement ce que la bande n'est PAS.
      expect(GainCalculator.kMentionBandeEmpirique, contains('Observation'));
      expect(GainCalculator.kMentionBandeEmpirique,
          contains('ni une prévision'));
      expect(GainCalculator.kMentionBandeEmpirique,
          contains('ni un intervalle de confiance'));
      expect(GainCalculator.kMentionEstimationIndisponible,
          contains('données insuffisantes'));
    });

    test('⑥ ordre et désordre ne sont JAMAIS confondus', () {
      // L'ordre rapporte structurellement plus que le désordre : si les deux
      // étaient alimentés par la même source, ce témoin tomberait.
      expect(GainCalculator.kTierceOrdre.mediane! >
          GainCalculator.kTierceDesordre.mediane!, isTrue);
      expect(GainCalculator.kQuarteOrdre.mediane! >
          GainCalculator.kQuarteDesordre.mediane!, isTrue);
      expect(GainCalculator.kQuinteOrdre.mediane! >
          GainCalculator.kQuinteDesordre.mediane!, isTrue);
      // Et l'ordre a un effectif PLUS FAIBLE : un ordre sans gagnant ne
      // publie pas de rapport. C'est un biais structurel, il doit rester visible.
      expect(GainCalculator.kQuarteOrdre.effectif <
          GainCalculator.kQuarteDesordre.effectif, isTrue);
      expect(GainCalculator.kQuinteOrdre.effectif <
          GainCalculator.kQuinteDesordre.effectif, isTrue);
      // Le bonus 4/5 est d'un ordre de grandeur totalement différent.
      expect(GainCalculator.kQuinteBonus4sur5.mediane! <
          GainCalculator.kQuinteDesordre.mediane!, isTrue);
    });

    test('⑦ aucun moteur officiel n\'APPELLE les estimations de combinés', () {
      // ⚠️ CE TÉMOIN A D'ABORD ÉTÉ FAUX, ET LA CORRECTION EST DOCUMENTÉE.
      //    Première version : « aucun fichier officiel ne doit contenir la
      //    chaîne `gain_calculator` ». Elle ÉCHOUAIT — et elle avait tort.
      //    MESURÉ : `resolution_gain_ticket_pmu.dart:52` et
      //    `chaine_financiere_officielle.dart:50` importent bien ce fichier,
      //    mais en `show RapportPmu` : ils consomment le MODÈLE de dividende
      //    officiel (déjà présent avant PC-08), pas les estimations.
      //    Interdire cet import aurait obligé à déplacer `RapportPmu`, donc à
      //    toucher la chaîne officielle — exactement ce que PC-08 interdit.
      //
      //    L'INVARIANT RÉEL est donc : aucun moteur officiel n'APPELLE
      //    `tierce` / `quarte` / `quinte` / `miseConseilleeKelly`. C'est ce
      //    qui est vérifié, sur le code SANS commentaires.
      final List<String> officiels = <String>[
        'lib/services/moteur_gain_pmu.dart',
        'lib/services/enregistreur_verdict_gain_pmu.dart',
        'lib/services/resolution_gain_ticket_pmu.dart',
        'lib/services/chaine_financiere_officielle.dart',
        'lib/services/adaptateur_rapport_officiel.dart',
        'lib/services/branchement_verdict_course.dart',
      ];
      final RegExp commentaires = RegExp(r'//[^\n]*|/\*[\s\S]*?\*/');
      bool auMoinsUn = false;
      for (final String chemin in officiels) {
        final File f = File(chemin);
        if (!f.existsSync()) continue;
        auMoinsUn = true;
        final String sansCommentaires =
            f.readAsStringSync().replaceAll(commentaires, '');
        for (final String interdit in <String>[
          'GainCalculator.tierce',
          'GainCalculator.quarte',
          'GainCalculator.quinte',
          'GainCalculator.miseConseilleeKelly',
          'kTierceOrdre',
          'kTierceDesordre',
          'kQuarteOrdre',
          'kQuinteOrdre',
          'kQuinteBonus4sur5',
        ]) {
          expect(sansCommentaires.contains(interdit), isFalse,
              reason: '$chemin ne doit pas employer $interdit : les bandes '
                  'empiriques ne doivent jamais alimenter un gain officiel');
        }
      }
      expect(auMoinsUn, isTrue,
          reason: 'au moins un moteur officiel doit avoir été examiné : sinon '
              'le témoin ne prouve rien');
    });
  });
}
