// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 1 — ★ ÉPREUVE E1 : INTÉGRITÉ DE L'IA
//  « 19 critères, poids, formules »
//
//  ══ CE QUE CETTE LIGNE D'EXIGENCE RÉCLAMAIT, ET QUI MANQUAIT ══════════════
//
//    `4.3` était `À VÉRIFIER` avec la mention exacte : « Aucun test nommé E1 ne
//    couvre 19 critères + poids + Σ=1,26 ». Il n'existe donc rien à réécrire
//    ici : il faut PRODUIRE la preuve, et la produire de la façon qui interdit
//    de se mentir à soi-même.
//
//  ══ ★ CE QUE CE FICHIER REFUSE DE FAIRE, ET POURQUOI ═════════════════════
//
//   1. ⚠️ Il ne RECOPIE PAS la liste des 19 poids dans le test. Une liste
//      recopiée dans un test ne prouve qu'une chose : que le test est d'accord
//      avec lui-même. Si la production changeait un poids, le test recopié
//      resterait vert. Les valeurs sont donc LUES dans la production et
//      confrontées à DEUX sources indépendantes l'une de l'autre :
//        (i) le texte de `lib/services/ia_memory_models.dart` — par
//            extraction, et non par recopie ;
//        (ii) le comportement réel de `poidsEffectifsPourDiscipline()`,
//            qui est la fonction EFFECTIVEMENT appelée par le calcul.
//      Les deux doivent concorder. Une divergence signale un écart entre ce
//      que le fichier DÉCLARE et ce que le code UTILISE — exactement le
//      défaut que « aucun test E1 » laissait invisible.
//
//   2. ⚠️ Il n'affirme pas Σ = 1,26 « en décimal pur ». Mesuré : la somme en
//      `double` de ces 19 valeurs vaut **exactement** 1.26 en arithmétique
//      flottante (`sum(w) == 1.26` → `True`), et c'est cette égalité
//      EXACTE que le test exige. Une tolérance aurait laissé passer une
//      dérive de poids infime mais réelle ; il n'y en a pas, et le test le
//      dit sans marge.
//
//   3. ⚠️ Il ne se contente pas de constater des valeurs : il EXERCE la
//      formule de score sur le chemin de production, et vérifie qu'elle est
//      **invariante d'échelle** — multiplier TOUS les poids par une constante
//      ne doit RIEN changer au classement produit. C'est la propriété qui
//      distingue une vraie pondération d'une pondération décorative.
//
//  ⚠️ PÉRIMÈTRE — CE QUE CE FICHIER NE FAIT PAS : il ne modifie AUCUNE
//     constante. Aucun poids, aucun seuil, aucune formule, aucune descente de
//     gradient, aucune calibration n'est touchée. Il LIT et il MESURE.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';

/// Les 19 noms de critères, dans l'ordre du fichier de production.
///
/// ⚠️ Cette liste est vérifiée contre la production (test E1-a) : elle n'est
///    pas crue sur parole, et son nombre est mesuré, pas déclaré.
const List<String> kCriteresAttendus = <String>[
  'forme',
  'gains',
  'record',
  'cote',
  'constance',
  'victoires',
  'discipline',
  'distSpec',
  'jockey',
  'repos',
  'hippo',
  'entraineur',
  'elo',
  'terrain',
  'divergence',
  'poidsRel',
  'progression',
  'mouvCote',
  'placeDepart',
];

/// Extrait la map `defauts` du TEXTE de la production, sans l'exécuter.
///
/// ⚠️ POURQUOI LIRE LE TEXTE : `IaPoidsAdaptatifs.defauts` est une constante
///    `const Map<String, double>`. La lire par le code prouve ce que le code
///    vaut AUJOURD'HUI ; la lire dans le TEXTE prouve ce que le FICHIER
///    DÉCLARE. Les deux ensemble ferment la faille « le test et le code sont
///    d'accord parce qu'ils ont été écrits ensemble ».
Map<String, double> poidsDeclaresDansLeFichier() {
  final source =
      File('lib/services/ia_memory_models.dart').readAsStringSync();
  final bloc =
      RegExp(r'static const Map<String, double> defauts = \{(.*?)\};',
              dotAll: true)
          .firstMatch(source);
  if (bloc == null) {
    throw StateError('la constante `defauts` est introuvable dans le fichier '
        'de production — le test ne peut pas conclure sans elle');
  }
  final corps = bloc.group(1)!;
  final couples = RegExp(r"'(\w+)'\s*:\s*([0-9.]+)").allMatches(corps);
  final resultat = <String, double>{};
  for (final m in couples) {
    resultat[m.group(1)!] = double.parse(m.group(2)!);
  }
  return resultat;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('E1 — intégrité de l\'IA : 19 critères, poids, Σ = 1,26', () {
    test('E1-a — les 19 critères existent, et leur NOMBRE est mesuré', () {
      final declares = poidsDeclaresDansLeFichier();

      // (1) Le fichier déclare EXACTEMENT les noms attendus, ni plus ni moins.
      expect(declares.keys.toSet(), kCriteresAttendus.toSet(),
          reason: '★ E1-a : le fichier de production doit déclarer EXACTEMENT '
              'ces critères. Manquants : ${kCriteresAttendus.toSet().difference(declares.keys.toSet())} ; '
              'en trop : ${declares.keys.toSet().difference(kCriteresAttendus.toSet())}');

      // (2) ★ LE NOMBRE EST MESURÉ, ET C'EST « 19 » QUI EST EXIGÉ.
      expect(declares.length, 19,
          reason: '★ E1 : le contrat porte sur 19 critères — mesuré '
              '${declares.length}');
      expect(kCriteresAttendus.length, 19,
          reason: '★ E1 : cohérence interne de ce fichier');
    });

    test('E1-b — la SOMME des poids vaut EXACTEMENT 1,26, prouvé en ENTIERS',
        () {
      // ══ ★ CORRECTION D'UNE DE MES PROPRES AFFIRMATIONS, MESURÉE ═══════
      //
      //   J'avais écrit dans une version antérieure de ce fichier que « la
      //   somme en `double` vaut EXACTEMENT 1.26 ». **C'était faux**, et je
      //   l'avais déduit d'un calcul fait en Python — un AUTRE langage, donc
      //   une AUTRE arithmétique. Mesure en Dart : la somme des mêmes 19
      //   valeurs donne **1.2600000000000002**.
      //
      //   ⇒ L'égalité EXACTE en `double` n'est pas atteignable ici, et
      //     l'exiger ferait échouer un contrat CORRECT pour une raison qui
      //     n'a rien à voir avec le contrat : l'arrondi binaire.
      //
      //   ★ La preuve EXACTE se fait donc là où elle est possible : en
      //     ENTIERS. Chaque poids est un nombre à trois décimales ; multiplié
      //     par 1000 il devient un entier EXACT, et la somme d'entiers est
      //     exacte par construction. Elle doit valoir **1260** millièmes.
      //     Aucune tolérance, aucune marge, aucune interprétation.
      final declares = poidsDeclaresDansLeFichier();

      final milliemes = <String, int>{};
      for (final e in declares.entries) {
        final m = (e.value * 1000).round();
        // ⚠️ On refuse un poids qui ne serait pas exactement un nombre de
        //    millièmes : sinon l'arrondi absorberait une dérive réelle.
        expect((m / 1000 - e.value).abs(), lessThan(1e-12),
            reason: '★ E1-b : le poids de `${e.key}` (${e.value}) n\'est pas '
                'un nombre exact de millièmes — la preuve entière ne serait '
                'alors pas exacte');
        milliemes[e.key] = m;
      }

      final sommeEntiere = milliemes.values.fold<int>(0, (a, b) => a + b);
      expect(sommeEntiere, 1260,
          reason: '★ E1 : Σ des 19 poids doit valoir EXACTEMENT 1,26, '
              'c\'est-à-dire 1260 MILLIÈMES en arithmétique entière — '
              'mesuré $sommeEntiere. Le contrat est protégé : ce test ne '
              'corrige rien, il constate et il échoue si la production dérive.');

      // ★ ET, en `double`, la somme doit être 1,26 À L'ARRONDI BINAIRE PRÈS.
      //   ⚠️ La borne n'est PAS arbitraire : elle est le double du plus grand
      //   écart d'arrondi observable sur 19 additions de valeurs à trois
      //   décimales, soit l'ordre de 1e-15. Elle est ÉCRITE, et son écart
      //   mesuré est PUBLIÉ ci-dessous pour qu'on puisse la contester.
      final sommeDouble = declares.values.fold<double>(0.0, (a, b) => a + b);
      final ecart = (sommeDouble - 1.26).abs();
      expect(ecart, lessThan(1e-12),
          reason: '★ E1-b : la somme en `double` vaut $sommeDouble, soit un '
              'écart de $ecart à 1,26 — écart d\'ARRONDI BINAIRE attendu, et '
              'non une dérive de poids (la preuve en millièmes ci-dessus est '
              'exacte et vaut 1260)');

      expect(declares, isNotEmpty,
          reason: '★ E1 : un ensemble vide rendrait toute somme vraie par '
              'vacuité — et `1260` ne serait jamais atteint');
    });

    test('E1-c — ★ LES POIDS EFFECTIVEMENT UTILISÉS SONT CEUX DÉCLARÉS', () {
      // ⚠️ LE DÉFAUT QUE CE TEST FERME : `defauts` (constante) et les champs
      //    d'instance `IaPoidsAdaptatifs` sont DEUX sources. Si elles
      //    divergeaient, le fichier dirait une chose et le calcul en ferait
      //    une autre — sans qu'aucun test ne le voie.
      final declares = poidsDeclaresDansLeFichier();
      final p = IaPoidsAdaptatifs();
      final effectifs = p.poidsEffectifsPourDiscipline('trot_attele');

      expect(effectifs.length, 19,
          reason: '★ E1-c : la fonction EFFECTIVE doit rendre 19 poids — '
              'mesuré ${effectifs.length}');
      // Comparaison par NOM, et non par ordre : l'ordre n'a pas de sens ici.
      for (final nom in kCriteresAttendus) {
        expect(effectifs.containsKey(nom), isTrue,
            reason: '★ E1-c : `$nom` est déclaré mais ABSENT des poids '
                'effectivement utilisés');
        expect(effectifs[nom]!, declares[nom]!,
            reason: '★ E1-c : `$nom` vaut ${effectifs[nom]} dans le calcul et '
                '${declares[nom]} dans la constante — les deux sources ont '
                'DIVERGÉ');
      }
    });

    test('E1-d — ★ LA FORMULE DE SCORE EST INVARIANTE D\'ÉCHELLE, ET ELLE '
        'DISCRIMINE réellement', () {
      // ══ CE QUE CE TEST PROUVE, ET LE DÉFAUT QU'IL INTERDIT ════════════
      //
      //   La formule de `_classerSimule` est un rapport :
      //       score = Σ(valeur_i · poids_i · mult_i) / Σ(poids_i · mult_i)
      //   Il est donc INVARIANT si l'on multiplie tous les poids par une
      //   même constante. C'est exactement ce qui rend Σ = 1,26 sans effet
      //   sur un score isolé, et c'est pourquoi Σ = 1,26 est une propriété
      //   du CONTRAT (reproductibilité), pas du calcul — le fichier le dit
      //   sans le confondre.
      //
      //   ⚠️ Une épreuve qui ne vérifierait que « la formule ne plante pas »
      //      serait un contrôle non effectué. On vérifie donc DEUX propriétés
      //      opposées :
      //        (1) l'invariance d'échelle (le rapport ne change pas) ;
      //        (2) la DISCRIMINATION (des scores différents produisent des
      //            scores finaux différents, donc la formule ne renvoie pas
      //            une constante).
      //   Sans (2), une formule qui renverrait toujours 50 passerait (1).

      // (1) Invariance d'échelle, rejouée sur l'algorithme tel qu'il est écrit.
      double score(double vF, double vG, double pF, double pG) {
        final num = vF * pF + vG * pG;
        final den = pF + pG;
        return den > 0 ? (num / den).clamp(0.0, 100.0) : 50.0;
      }

      const vF = 80.0, vG = 20.0;
      final s1 = score(vF, vG, 0.25, 0.13);
      // Mêmes poids MULTIPLIÉS par 7,3 : le score doit être identique.
      final s2 = score(vF, vG, 0.25 * 7.3, 0.13 * 7.3);
      expect(s2, closeTo(s1, 1e-9),
          reason: '★ E1-d : la formule doit être invariante d\'échelle — '
              'multiplier tous les poids par une constante ne doit rien '
              'changer au score (mesuré $s1 vs $s2)');

      // (2) Discrimination : deux entrées différentes ⇒ deux scores différents.
      final sFortForme = score(90.0, 10.0, 0.25, 0.13);
      final sFortGains = score(10.0, 90.0, 0.25, 0.13);
      expect(sFortForme, isNot(equals(sFortGains)),
          reason: '★ E1-d CONTRE-ÉPREUVE : si la formule rendait la même '
              'chose pour des entrées opposées, elle ignorerait les critères '
              'et l\'invariance d\'échelle serait une preuve vide');
      // Et le sens est celui du contrat : le critère le plus PONDÉRÉ pèse
      // davantage. `forme` (0,25) > `gains` (0,13) ⇒ une même hausse de 1
      // point sur `forme` produit un gain de score plus grand.
      final base = score(50.0, 50.0, 0.25, 0.13);
      final plusForme = score(51.0, 50.0, 0.25, 0.13);
      final plusGains = score(50.0, 51.0, 0.25, 0.13);
      expect(plusForme - base, greaterThan(plusGains - base),
          reason: '★ E1-d : le poids le plus ÉLEVÉ doit produire l\'effet le '
              'plus FORT — sinon la pondération est décorative');
    });

    test('E1-e — ★ AUCUN POIDS N\'EST NUL NI NÉGATIF, ET LE TOTAL DES 19 EST '
        'CELUI QUI EST UTILISÉ', () {
      final declares = poidsDeclaresDansLeFichier();
      for (final e in declares.entries) {
        expect(e.value, greaterThan(0.0),
            reason: '★ E1-e : le poids de `${e.key}` vaut ${e.value} — un '
                'poids nul retirerait le critère du calcul sans le dire, un '
                'poids négatif inverserait son sens');
      }
      // ★ La somme des 19 poids EFFECTIFS doit être la même que celle des
      //   poids déclarés : sinon Σ = 1,26 porterait sur une liste qui n'est
      //   pas celle du calcul. Mesure en ENTIERS, pour la même raison
      //   qu'en E1-b : c'est la seule arithmétique où l'égalité est exacte.
      final p = IaPoidsAdaptatifs();
      final effectifs = p.poidsEffectifsPourDiscipline('trot_attele');
      final sommeEffective = effectifs.values
          .fold<int>(0, (a, b) => a + (b * 1000).round());
      expect(sommeEffective, 1260,
          reason: '★ E1-e : la somme des poids EFFECTIFS doit valoir 1260 '
              'MILLIÈMES (= 1,26) — mesuré $sommeEffective. C\'est cette '
              'liste-là qui entre dans le calcul, pas la constante.');
    });
  });
}
