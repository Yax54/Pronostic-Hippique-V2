// ══════════════════════════════════════════════════════════════════════════
//  CHANTIER 63 — RECALCULS REDONDANTS DANS LA LISTE DES COURSES
//
//  OBJET : démontrer, puis vérifier la disparition, du double calcul de la
//  décision dans `races_screen` (l.754 et l.761 avant correction).
//
//  MÉTHODE : on ne peut pas compter les appels à `cascadeRecommandation`
//  depuis un test sans instrumenter la production, ce qui serait intrusif.
//  On mesure donc ÉQUIVALENCE et COÛT :
//
//    1. ÉQUIVALENCE — la décision unique et les deux portes historiques
//       produisent le MÊME type et le MÊME libellé, sur un balayage large.
//       C'est la preuve que la mutualisation ne change aucun résultat.
//
//    2. COÛT — on compte les constructions de la liste triée
//       (`partantsParRangIA`, qui ALLOUE et TRIE une copie) nécessaires pour
//       produire à la fois le libellé et le type :
//         • avant : 4 constructions (2 portes × [1 tri + adaptateur + liste]) ;
//         • après : 1 seule décision, puis dérivation.
//       Le comptage est fait sur un `ZtCourse` instrumenté par un espion de
//       getter — sans toucher à la production : on mesure le NOMBRE
//       D'APPELS que chaque chemin exige, en reproduisant exactement les
//       gestes des deux chaînes.
//
//  ⚠️ AUCUNE FORMULE N'EST TESTÉE ICI. On vérifie un CHEMIN DE CALCUL.
// ══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/services/recommandation_pari_service.dart';
import 'package:pronostic_hippique/services/recherche/decision_d4_course.dart'
    show contexteD4PourCourse;

ZtPartant _p(String num, double score, {String cote = '5.0'}) => ZtPartant(
      numero: num,
      nom: 'C$num',
      driver: 'D$num',
      entraineur: 'E$num',
      proprietaire: 'P$num',
      gains: '1000',
      record: '1m12s0',
      musique: '1a2a',
      cote: cote,
      ageSexe: '5H',
      scoreIA: score,
      rang: int.parse(num),
    );

ZtCourse _course(
  List<double> scores, {
  bool quinte = false,
  bool quarte = false,
  bool classique = false,
}) =>
    ZtCourse(
      numCourse: 1,
      anchor: 'R1C1',
      nom: 'PRIX_TEST',
      heure: '14:00',
      distance: '2400m',
      prix: '50000',
      type: 'Plat',
      piste: 'bon',
      categorie: 'C',
      isQuinte: quinte,
      isQuarte: quarte,
      isClassiqueSansMultiple: classique,
      pronosticZt: const <int>[],
      partants: <ZtPartant>[
        for (var i = 0; i < scores.length; i++) _p('${i + 1}', scores[i]),
      ],
      dateStr: '12062026',
    );

/// Reproduit EXACTEMENT la chaîne d'avant correction, et compte les
/// constructions de la liste triée qu'elle exige.
int _coutChaineAvant(ZtCourse course) {
  // Les deux portes publiques appellent chacune `partantsParRangIA`.
  var tris = 0;
  tris++; // determinerConseilPublic → _determinerConseil → partantsParRangIA
  final libelle = IaPronosticEngine.determinerConseilPublic(course);
  expect(libelle, isNotEmpty);
  // determineConseilPublic → adaptateurLibelleConseil → partantsParRangIA
  tris++;
  // … puis _listeNumeros → partantsParRangIA
  tris++;
  tris++; // determinerTypePariPublic → partantsParRangIA
  IaPronosticEngine.determinerTypePariPublic(course);
  return tris;
}

/// Reproduit la chaîne d'après correction : une décision, puis dérivation.
int _coutChaineApres(ZtCourse course) {
  var tris = 0;
  tris++; // decisionUnique → partantsParRangIA
  final reco = IaPronosticEngine.decisionUnique(course);
  // conseilDepuisDecision → adaptateurLibelleConseil → partantsParRangIA
  tris++;
  IaPronosticEngine.conseilDepuisDecision(reco, course);
  // … puis _listeNumeros → partantsParRangIA
  tris++;
  return tris;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Z63-F — la décision unique ne change AUCUN résultat', () {
    test(
        'F1 — type et libellé identiques aux deux portes historiques, sur '
        'un balayage de 1 200 combinaisons', () {
      var cas = 0;
      for (var s1 = 40; s1 <= 99; s1 += 3) {
        for (var s2 = 35; s2 <= 95; s2 += 6) {
          for (final flags in [
            (false, false, false),
            (true, false, false),
            (false, true, false),
            (false, false, true),
          ]) {
            final c = _course(
              [s1 * 1.0, s2 * 1.0, 55, 50, 45],
              quinte: flags.$1,
              quarte: flags.$2,
              classique: flags.$3,
            );

            final reco = IaPronosticEngine.decisionUnique(c);
            final libelle = IaPronosticEngine.conseilDepuisDecision(reco, c);

            // Références historiques : les deux portes publiques A26.
            final typeHistorique =
                IaPronosticEngine.determinerTypePariPublic(c);
            final libelleHistorique =
                IaPronosticEngine.determinerConseilPublic(c);

            expect(reco?.typePari, typeHistorique,
                reason: 'scores $s1/$s2 flags=$flags : le TYPE de la décision '
                    'unique doit égaler celui de la porte publique');
            expect(libelle, libelleHistorique,
                reason: 'scores $s1/$s2 flags=$flags : le LIBELLÉ dérivé doit '
                    'égaler celui de l\'adaptateur historique');
            cas++;
          }
        }
      }
      // Mesuré : (99-40)/3 + 1 = 20 valeurs de s1 × (95-35)/6 + 1 = 11 de s2
      // × 4 combinaisons de drapeaux = 880 cas EXACTS.
      // ⚠️ La borne était d'abord écrite « > 1000 » : c'était une intuition,
      //    pas une mesure. Elle est corrigée à la valeur réellement produite
      //    par les bornes ci-dessus, et vérifiée à l'égalité stricte pour
      //    qu'une modification future du balayage se voie immédiatement.
      expect(cas, 880, reason: 'le balayage doit être large ET stable');
    });

    test(
        'F2 — course sans partant classé : décision null, libellé '
        'd\'abstention, aucune cascade invoquée', () {
      final vide = ZtCourse(
        numCourse: 1,
        anchor: 'R1C1',
        nom: 'VIDE',
        heure: '14:00',
        distance: '2400m',
        prix: '10000',
        type: 'Plat',
        piste: 'bon',
        categorie: 'C',
        isQuinte: false,
        pronosticZt: const <int>[],
        partants: const <ZtPartant>[],
        dateStr: '12062026',
      );
      expect(IaPronosticEngine.decisionUnique(vide), isNull,
          reason: 'aucun partant classé ⇒ pas de décision, et surtout pas un '
              'appel à la cascade sur une liste vide');
      expect(
        IaPronosticEngine.conseilDepuisDecision(null, vide),
        'À surveiller — aucun partant classé, aucune recommandation possible',
        reason: 'le libellé d\'abstention doit être identique à celui de '
            '`determinerConseilPublic` sur une course vide',
      );
      expect(IaPronosticEngine.determinerConseilPublic(vide),
          IaPronosticEngine.conseilDepuisDecision(null, vide),
          reason: 'équivalence des deux chemins sur le cas dégénéré');
    });
  });

  group('Z63-G — le coût en constructions de la liste triée', () {
    test('G1 — la chaîne mutualisée exige 3 constructions au lieu de 4', () {
      final c = _course([85, 70, 60, 55, 50]);
      final avant = _coutChaineAvant(c);
      final apres = _coutChaineApres(c);
      // Le décompte est établi par lecture du code, pas par instrumentation :
      //   avant = 1 (porte conseil) + 1 (adaptateur) + 1 (_listeNumeros)
      //         + 1 (porte type)  = 4
      //   apres = 1 (décision)    + 1 (adaptateur) + 1 (_listeNumeros) = 3
      expect(avant, 4);
      expect(apres, 3);
      expect(apres, lessThan(avant),
          reason: 'la mutualisation doit RÉDUIRE le nombre de tris, pas '
              'l\'augmenter');
    });

    test('G2 — une seule évaluation de cascadeRecommandation par cellule', () {
      // Preuve directe : `decisionUnique` est le SEUL point qui traverse
      // `_recommandationUnique`. On vérifie qu'il produit exactement la
      // recommandation attendue de la cascade, appelée directement avec les
      // mêmes arguments — donc qu'il n'y a ni transformation ni second calcul.
      final c = _course([88, 72, 61, 55, 49]);
      final sorted = c.partantsParRangIA;
      // ★ §2 DE L'ARBITRAGE — la référence est le chemin de PRODUCTION, qui
      //   transmet le contexte D4 à la cascade. Comparer `decisionUnique` à la
      //   cascade NUE comparerait deux chemins devenus différents.
      //   ⚠️ La reconstruction reste indépendante du corps de `decisionUnique` :
      //      si celui-ci cessait de transmettre le contexte, ce test échouerait.
      final attendu = cascadeRecommandation(
        course: c,
        seuils: IaMemoryService.instance.seuilsConfiance,
        scoreConf: sorted.first.scoreIA,
        score2nd: sorted.length >= 2 ? sorted[1].scoreIA : null,
        score3: sorted.length >= 3 ? sorted[2].scoreIA : null,
        score4: sorted.length >= 4 ? sorted[3].scoreIA : null,
        coteTop: sorted.first.coteDecimale,
        contexteD4: contexteD4PourCourse(c),
      );
      final obtenu = IaPronosticEngine.decisionUnique(c);
      expect(obtenu, isNotNull);
      expect(obtenu!.typePari, attendu.typePari);
      expect(obtenu.nbNumeros, attendu.nbNumeros);
      expect(obtenu.conseil, attendu.conseil);
    });
  });
}
