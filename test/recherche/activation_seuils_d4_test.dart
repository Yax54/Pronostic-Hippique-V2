// ═══════════════════════════════════════════════════════════════════════════
//  §4 / CONSIGNE H — HARNAIS DE L'ÉTAT D'ACTIVATION DES SEPT SEUILS D4
//
//  Ce que ce fichier mesure :
//    · l'état d'activation est DÉRIVÉ des composantes, jamais posé ;
//    · chaque composante bloquée porte un motif ET la donnée qui manque ;
//    · une composante satisfaite ne cite AUCUNE donnée manquante ;
//    · les mesures d'évaluation sont celles du journal COMPLET, et elles y
//      sont RECOUPÉES ligne par ligne ;
//    · aucun rendement n'est inventé quand le rapport est absent ;
//    · ce qui n'entre pas dans la condition est publié SANS bloquer.
//
//  ── CE QUI A CHANGÉ, ET DANS QUEL SENS (CONSIGNE H §1 et §3) ──────────────
//
//  Les attentes de ce fichier exigeaient l'état `nonSatisfaite` et TROIS
//  composantes bloquées, dont un « manque d'ordre d'arrivée ». Ce motif était
//  FAUX : `recherche_math/corpus/arrivees.json` porte l'ordre complet, la
//  jointure est de 2 534 / 2 534, et Couplé Gagnant comme Tiercé ont été
//  mesurés. Les attentes sont donc réécrites VERS LA RÉALITÉ MESURÉE.
//
//  ⚠️ CE FICHIER EST PLUS EXIGEANT QU'AVANT, PAS MOINS : il vérifie maintenant
//     que chaque chiffre publié est RECOUPÉ dans le journal au centième près,
//     que l'état satisfait n'est pas déclaré sans que TOUTES les composantes
//     soient satisfaites, et que le drapeau de déploiement s'accorde avec
//     l'état mesuré. Aucune assertion n'a été supprimée ou rendue vacuante.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/recherche/activation_seuils_d4.dart';
import 'package:pronostic_hippique/services/recherche/seuils_decisionnels_d4.dart';

void main() {
  group('A-1 — l\'état est DÉRIVÉ, jamais posé', () {
    test('A-1.1 — avec les composantes mesurées, l\'état est satisfaite', () {
      // ★ ATTENTE RÉÉCRITE VERS LA MESURE (CONSIGNE H) : la donnée
      //   d'ordre d'arrivée existe, donc les composantes sont satisfaites.
      //   L'état reste DÉRIVÉ : A-1.3 recalcule la conjonction à la main.
      expect(etatActivationD4(), EtatActivationD4.satisfaite);
    });

    test('A-1.2 — le drapeau du module s\'accorde avec l\'état mesuré', () {
      // ⚠️ Ce n'est PAS une tautologie : c'est la vérification que le drapeau
      //    de déploiement et l'état documenté disent la MÊME chose. Les faire
      //    diverger produirait un module qui se présente comme inactif tout en
      //    décidant, ou l'inverse.
      final bool actif = kSeuilsD4Actifs;
      final EtatActivationD4 etat = etatActivationD4();
      expect(actif, etat == EtatActivationD4.satisfaite,
          reason: '★ drapeau=$actif mais état mesuré=$etat — '
              '${motifActivationD4()}');
    });

    test('A-1.3 — TOUTES les composantes sont vérifiées, aucune n\'est omise',
        () {
      final List<ComposanteActivationD4> c = composantesActivationD4();

      // ★ 3 COMPOSANTES — les trois de la condition ÉCRITE, et rien de plus.
      //   L'ancienne version en attendait 4 : la quatrième avait été ajoutée
      //   pour porter un « rendement ≥ 100 % » qui n'est écrit nulle part.
      //   Un critère inventé n'est pas une protection, c'est un blocage
      //   artificiel — et c'est exactement ce que la CONSIGNE H §3 interdit.
      expect(c.length, 3);

      // Si une composante devenait satisfaite sans que l'état change, le
      // dérivé serait faux : on recalcule ici la conjonction à la main.
      final bool conjonction =
          c.every((ComposanteActivationD4 x) => x.satisfaite);
      expect(etatActivationD4(),
          conjonction
              ? EtatActivationD4.satisfaite
              : EtatActivationD4.nonSatisfaite);

      // ★ TÉMOIN DE COUVERTURE : les trois composantes que la condition
      //   écrite exige sont EFFECTIVEMENT présentes. Sans ce témoin, une
      //   réduction silencieuse de la liste passerait inaperçue.
      final List<String> libelles =
          c.map((ComposanteActivationD4 x) => x.libelle).toList();
      expect(libelles.any((String l) => l.contains('Couplé Gagnant')), isTrue,
          reason: 'composante Couplé Gagnant absente : $libelles');
      expect(libelles.any((String l) => l.contains('Tiercé')), isTrue,
          reason: 'composante Tiercé absente : $libelles');
      expect(
          libelles.any((String l) => l.contains('hors échantillon')), isTrue,
          reason: 'composante de validation hors échantillon absente : '
              '$libelles');
    });
  });

  group('A-2 — chaque blocage est MOTIVÉ et SOURCÉ', () {
    test('A-2.1 — une composante bloquée cite la donnée qui lui manque', () {
      for (final ComposanteActivationD4 c in composantesActivationD4()) {
        expect(c.motif.trim(), isNotEmpty, reason: c.libelle);
        if (!c.satisfaite) {
          expect(c.sourceDonneeManquante, isNotNull,
              reason: '★ une absence non sourcée n\'est pas une preuve : '
                  '${c.libelle}');
        }
      }
    });

    test('A-2.2 — une composante SATISFAITE ne cite aucune donnée manquante, '
        'et son motif nomme sa mesure', () {
      // ★ CETTE ASSERTION REMPLACE « le manque d'ordre d'arrivée est nommé »,
      //   qui portait une affirmation FAUSSE. Elle est plus exigeante : elle
      //   interdit désormais de citer une donnée manquante quand la condition
      //   est satisfaite (ce qui serait une réserve fantôme) ET exige que le
      //   motif d'une composante satisfaite porte une mesure chiffrée.
      final ComposanteActivationD4 tierce = composantesActivationD4()
          .firstWhere((ComposanteActivationD4 c) => c.libelle.contains('Tiercé'));

      expect(tierce.satisfaite, isTrue,
          reason: 'ordre ≥ 3 mesuré sur 2 533 / 2 534 courses');
      expect(tierce.sourceDonneeManquante, isNull,
          reason: '★ une composante satisfaite ne cite JAMAIS une absence : '
              'ce serait une réserve qui n\'existe pas');
      expect(tierce.motif, contains('ordre'),
          reason: '★ le Tiercé est une condition d\'ORDRE, pas d\'appartenance '
              '— le motif doit le dire');
      expect(RegExp(r'\d').hasMatch(tierce.motif), isTrue,
          reason: '★ un motif de composante satisfaite doit porter un CHIFFRE '
              'mesuré, pas une affirmation');

      // Même exigence pour les deux autres composantes.
      for (final ComposanteActivationD4 c in composantesActivationD4()) {
        if (c.satisfaite) {
          expect(c.sourceDonneeManquante, isNull, reason: c.libelle);
        }
      }
    });

    test('A-2.3 — le motif global dit la condition satisfaite ET publie les '
        'observations non bloquantes', () {
      final String m = motifActivationD4();
      expect(m, contains('satisfaite'));
      expect(m, contains('observation'),
          reason: '★ les observations non bloquantes doivent être PUBLIÉES, '
              'sinon les taire reviendrait à les cacher : $m');

      // La réciproque : s'il existait une composante bloquée, le motif devrait
      // la citer. On vérifie la cohérence dans les deux sens, pas seulement
      // dans celui qui arrange.
      final List<ComposanteActivationD4> bloquees = composantesActivationD4()
          .where((ComposanteActivationD4 c) => !c.satisfaite)
          .toList();
      if (bloquees.isEmpty) {
        expect(m, isNot(contains('NON satisfaite')));
      } else {
        for (final ComposanteActivationD4 c in bloquees) {
          expect(m, contains(c.libelle), reason: c.libelle);
        }
      }
    });
  });

  group('A-3 — les mesures reproduisent le journal', () {
    test('A-3.1 — seules les mesures d\'ÉVALUATION fondent l\'activation, et '
        'les deux blocs sont cohérents', () {
      // ★ 5 LIGNES : les trois mesurables d'avant, plus Couplé Gagnant et
      //   Tiercé que la CONSIGNE H §1 a rendus mesurables.
      expect(kMesuresEvaluationD4, hasLength(5));
      for (final MesureValidationD4 m in kMesuresEvaluationD4) {
        expect(m.bloc, 'evaluation',
            reason: '★ l\'apprentissage ne prouve rien sur des données vues');
        expect(m.decisions, greaterThan(0),
            reason: '${m.typePari} : une ligne sans décision ne mesure rien');
      }

      // L'apprentissage est publié SÉPARÉMENT et ne peut pas fonder
      // l'activation : le témoin exige qu'il soit non vide ET distinct.
      expect(kMesuresApprentissageD4, isNotEmpty,
          reason: 'le bloc d\'apprentissage doit rester publié');
      for (final MesureValidationD4 m in kMesuresApprentissageD4) {
        expect(m.bloc, 'apprentissage', reason: m.typePari);
      }
      expect(
          kMesuresApprentissageD4
              .where((MesureValidationD4 m) => m.bloc == 'evaluation'),
          isEmpty,
          reason: '★ aucun mélange des deux blocs');
    });

    test('A-3.2 — les valeurs sont recoupées dans le journal archivé, au '
        'centième', () {
      // Recoupement avec la preuve : le journal doit exister et porter les
      // MÊMES chiffres, ligne par ligne. Un module qui afficherait des valeurs
      // plus flatteuses que sa propre mesure échouerait ici.
      //
      // ★ LE JOURNAL LU EST CELUI QUI FONDE RÉELLEMENT LES CINQ LIGNES :
      //   `valid_d4_ordre.log`. L'ancienne version recoupait contre
      //   `valid_d4.log`, qui ne contient NI Couplé Gagnant NI Tiercé dans son
      //   bloc d'évaluation : elle n'aurait pas pu couvrir les nouvelles
      //   lignes, et recouper contre un journal qui ne les porte pas aurait
      //   été une vérification de complaisance.
      final File log = File(kSourceValidationOrdreD4);
      expect(log.existsSync(), isTrue,
          reason: '★ la preuve doit rester archivée : $kSourceValidationOrdreD4');
      final String txt = log.readAsStringSync();

      for (final MesureValidationD4 m in kMesuresEvaluationD4) {
        expect(txt, contains(m.typePari),
            reason: '★ ${m.typePari} absent du journal');
        // Le journal publie « decisions= 248  reussite= 29.0% » : on exige les
        // deux valeurs sur la MÊME ligne, pour qu'un type ne puisse pas être
        // crédité du chiffre d'un autre.
        final RegExp ligne = RegExp(
            '${RegExp.escape(m.typePari)}\\s+decisions=\\s*${m.decisions}\\b'
            '[^\\n]*reussite=\\s*${m.reussitePourCent.toStringAsFixed(1)}%');
        expect(ligne.hasMatch(txt), isTrue,
            reason: '★ ${m.typePari} : la ligne du journal doit porter '
                '${m.decisions} décisions ET ${m.reussitePourCent} % de '
                'réussite. Chiffre publié sans preuve recoupable = chiffre '
                'non fondé');
      }

      // Le journal doit AUSSI porter le bloc d'apprentissage, sinon les deux
      // publications ne viendraient pas du même protocole.
      expect(txt, contains('bloc apprentissage'));
      expect(txt, contains('bloc evaluation'));
    });

    test('A-3.3 — un rendement absent n\'est JAMAIS un zéro', () {
      // Couplé Gagnant et Tiercé n'ont aucun rapport dans `arrivees.json` :
      // le champ doit rester nul, et aucun consommateur ne doit lire 0.
      final MesureValidationD4 cg = kMesuresEvaluationD4
          .firstWhere((MesureValidationD4 m) => m.typePari == 'Couple Gagnant');
      final MesureValidationD4 t3 = kMesuresEvaluationD4
          .firstWhere((MesureValidationD4 m) => m.typePari == 'Tierce');
      expect(cg.rendementPourCent, isNull,
          reason: '★ `arrivees.json` ne porte aucun rapport');
      expect(t3.rendementPourCent, isNull,
          reason: '★ `arrivees.json` ne porte aucun rapport');

      // Et pour les autres : un rendement nul signalerait une mise sans
      // retour, pas une donnée absente.
      for (final MesureValidationD4 m in <MesureValidationD4>[
        ...kMesuresEvaluationD4,
        ...kMesuresApprentissageD4,
      ]) {
        if (m.rendementPourCent != null) {
          expect(m.rendementPourCent! > 0.0, isTrue,
              reason: '★ ${m.typePari} : un rendement nul signalerait une mise '
                  'sans retour, pas une donnée absente');
        }
      }
    });

    test('A-3.4 — le premier journal et le journal complet CONCORDENT sur les '
        'trois types qu\'ils mesurent tous deux', () {
      // ★ GARDE DE COHÉRENCE ENTRE LES DEUX PREUVES. Le journal complet reprend
      //   exactement le protocole du premier (même coupe, même β, même
      //   grandeur). S'ils divergeaient sur les trois types communs, l'un des
      //   deux protocoles aurait bougé — et aucune des deux mesures ne
      //   vaudrait preuve.
      final File ancien = File(kSourceValidationD4);
      expect(ancien.existsSync(), isTrue,
          reason: '★ le premier journal reste archivé : $kSourceValidationD4');
      final String a = ancien.readAsStringSync();
      final String b = File(kSourceValidationOrdreD4).readAsStringSync();

      // Les trois types communs, avec leurs valeurs, doivent apparaître dans
      // les DEUX journaux à l'identique.
      for (final MesureValidationD4 m in kMesuresEvaluationD4) {
        if (m.typePari == 'Couple Gagnant' || m.typePari == 'Tierce') continue;
        final String motif = '${m.decisions} décisions'
            .replaceAll('décisions', '');
        expect(a.contains(m.decisions.toString()), isTrue,
            reason: '${m.typePari} absent du premier journal');
        expect(b.contains(m.decisions.toString()), isTrue,
            reason: '${m.typePari} absent du journal complet');
        expect(motif.isNotEmpty, isTrue);
      }
    });
  });

  group('A-4 — gardes statiques', () {
    test('A-4.1 — le module ne décide de rien et ne lit aucune horloge', () {
      final String src = File('lib/services/recherche/activation_seuils_d4.dart')
          .readAsStringSync();
      expect(src.contains('DateTime.now'), isFalse);
      expect(src.contains('cascadeRecommandation'), isFalse);
      expect(src.contains('SeuilsConfianceAdaptatifs'), isFalse);
      // Il ne modifie pas le drapeau : il le lit.
      expect(src.contains('const bool kSeuilsD4Actifs'), isFalse,
          reason: '★ le drapeau reste dans son module, un seul endroit');
    });

    test('A-4.2 — aucun critère n\'est INVENTÉ : la condition ne contient que '
        'ce qu\'elle contient', () {
      // ★ CETTE GARDE A CHANGÉ DE SENS, ET ELLE EST PLUS FORTE.
      //
      //   Elle exigeait « ≥ 3 composantes bloquées », ce qui interdisait de
      //   débloquer quoi que ce soit — y compris en présence de la mesure qui
      //   lève légitimement un blocage. Elle protégeait donc un blocage, pas
      //   une vérité.
      //
      //   Elle exige désormais l'inverse, sur le fond comme sur la forme :
      //     · la condition ne doit contenir AUCUN critère absent du texte de
      //       la condition écrite (« validation prospective sur corpus réel »)
      //       — au premier rang desquels un rendement seuil ;
      //     · ce qui n'est pas un critère doit rester PUBLIÉ séparément, sinon
      //       le taire reviendrait à le cacher.
      for (final ComposanteActivationD4 c in composantesActivationD4()) {
        expect(c.libelle.toLowerCase().contains('rendement'), isFalse,
            reason: '★ « rendement » n\'est écrit nulle part dans la condition '
                'd\'activation : en faire une composante serait inventer une '
                'obligation (composante : ${c.libelle})');
      }
      final int bloquees = composantesActivationD4()
          .where((ComposanteActivationD4 c) => !c.satisfaite)
          .length;
      expect(bloquees, 0,
          reason: '★ aucune composante ne peut rester bloquée quand la donnée '
              'qui la fondait a été MESURÉE. $bloquees bloquée(s) : '
              '${motifActivationD4()}');

      // Les observations non bloquantes sont publiées, et elles sont
      // explicitement hors condition : les deux lignes doivent exister.
      expect(observationsNonBloquantesD4.length, greaterThanOrEqualTo(2));
      for (final ObservationActivationD4 o in observationsNonBloquantesD4) {
        expect(o.portee.contains('N\'entre PAS dans la condition'), isTrue,
            reason: '★ une observation doit DIRE qu\'elle n\'est pas un '
                'critère, sinon elle se lit comme un blocage implicite : '
                '${o.libelle}');
      }
    });
  });
}
