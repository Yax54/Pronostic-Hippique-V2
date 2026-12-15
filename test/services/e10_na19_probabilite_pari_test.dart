// É10 renforcée — NA-19 (PC-08) : probabilité implicite d'un pari sur une
// course réelle (`ZtCourse`), et garde contre le retour des anciens calculs.
//
//   PP-01  Simple Gagnant : renormalisé, strictement sous 1/cote ;
//   PP-02  Simple Placé : 3 places à 8 inscrits et plus, 2 places de 4 à 7 ;
//   PP-03  Couplé Gagnant / Couplé Placé / Tiercé / Quarté+ / Quinté+ :
//          condition de paiement du règlement, valeurs recoupées ;
//   PP-04  une seule cote absente dans le champ → probabilité inconnue
//          (aucune cote de repli) ;
//   PP-05  cheval hors course retiré du champ, mais compté parmi les inscrits ;
//   PP-06  mauvais nombre de chevaux, numéro inconnu, type non couvert ;
//   PP-07  la sentinelle 99 de `coteDecimale` n'est jamais lue comme une cote ;
//   PP-08  garde de source : plus de `probabiliteEstimee`, plus de
//          « % de réussite », plus de facteurs sans source ;
//   PP-09  les MONTANTS du calculateur sont inchangés (valeurs à la main).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/gain_calculator.dart';
import 'package:pronostic_hippique/services/probabilite_pari_marche.dart';
import 'package:pronostic_hippique/utils/probabilites_marche.dart';

ZtPartant partant(String numero, String cote,
        {String statut = 'PARTANT', int rang = 0}) =>
    ZtPartant(
      numero: numero,
      nom: 'CHEVAL $numero',
      driver: '',
      entraineur: '',
      proprietaire: '',
      gains: '',
      record: '',
      musique: '',
      cote: cote,
      ageSexe: '',
      statutPmu: statut,
      rang: rang,
    );

ZtCourse course(List<ZtPartant> partants) => ZtCourse(
      numCourse: 1,
      anchor: '',
      nom: 'PRIX TEST',
      heure: '13h50',
      distance: '2100',
      prix: '',
      type: 'Attelé',
      piste: '',
      categorie: '',
      isQuinte: false,
      pronosticZt: const [],
      partants: partants,
    );

void main() {
  // 8 inscrits. Σ (1/c) = 0,4 + 0,25 + 0,2 + 0,125 + 0,1 + 0,08 + 0,05 + 0,04
  //                     = 1,245.
  const cotes8 = ['2.5', '4.0', '5.0', '8.0', '10.0', '12.5', '20.0', '25.0'];
  ZtCourse c8() => course([
        for (var i = 0; i < cotes8.length; i++) partant('${i + 1}', cotes8[i]),
      ]);

  test('PP-01 — Simple Gagnant : renormalisé, sous 1/cote', () {
    final p = probabilitePariMarche(
        course: c8(), typePari: 'Simple Gagnant', numeros: ['1']);
    expect(p.connue, isTrue);
    expect(p.fraction, closeTo(0.4 / 1.245, 1e-12)); // 0,32128…
    expect(p.fraction!, lessThan(1 / 2.5),
        reason: 'l\'ancien affichage donnait 40 %');
    expect(p.libelle, 'marché ≈ 32 %');
  });

  test('PP-02 — Simple Placé : 3 places à 8 inscrits, 2 places à 7', () {
    final c = c8();
    final champ = lireChampDeLaCourse(c).champ!;
    final p8 = probabilitePariMarche(
        course: c, typePari: 'Simple Placé', numeros: ['4']);
    expect(p8.fraction, closeTo(champ.tousDansLesPremiers(['4'], 3)!, 1e-12));
    expect(p8.precision, '3 premières places');

    // 7 inscrits : Σ (1/c) = 1,245 − 0,04 = 1,205.
    final c7 = course([
      for (var i = 0; i < 7; i++) partant('${i + 1}', cotes8[i]),
    ]);
    final champ7 = lireChampDeLaCourse(c7).champ!;
    final p7 = probabilitePariMarche(
        course: c7, typePari: 'Simple Placé', numeros: ['4']);
    expect(p7.fraction, closeTo(champ7.tousDansLesPremiers(['4'], 2)!, 1e-12));
    expect(p7.precision, '2 premières places');
    expect(p7.libelle, contains('(2 premières places)'));

    // Gagnant+Placé : au moins le Placé.
    final gp = probabilitePariMarche(
        course: c, typePari: 'Gagnant+Placé', numeros: ['4']);
    expect(gp.fraction, closeTo(p8.fraction!, 1e-12));
    expect(gp.precision, 'au moins le Placé');
  });

  test('PP-03 — paris à plusieurs chevaux : conditions du règlement', () {
    final c = c8();
    final champ = lireChampDeLaCourse(c).champ!;

    final cg = probabilitePariMarche(
        course: c, typePari: 'Couplé Gagnant', numeros: ['1', '2']);
    // À la main : P(1 puis 2) + P(2 puis 1).
    final p1 = 0.4 / 1.245, p2 = 0.25 / 1.245;
    expect(cg.fraction,
        closeTo(p1 * p2 / (1 - p1) + p2 * p1 / (1 - p2), 1e-12));

    final cp = probabilitePariMarche(
        course: c, typePari: 'Couplé Placé', numeros: ['1', '2']);
    expect(cp.fraction, closeTo(champ.tousDansLesPremiers(['1', '2'], 3)!, 1e-12));
    expect(cp.fraction!, greaterThan(cg.fraction!),
        reason: 'deux des trois premiers est plus large que les deux premiers');

    final t = probabilitePariMarche(
        course: c, typePari: 'Tiercé', numeros: ['1', '2', '3']);
    final q = probabilitePariMarche(
        course: c, typePari: 'Quarté+', numeros: ['1', '2', '3', '4']);
    final q5 = probabilitePariMarche(
        course: c, typePari: 'Quinté+', numeros: ['1', '2', '3', '4', '5']);
    expect(t.precision, 'désordre inclus');
    expect(t.fraction,
        closeTo(champ.tousDansLesPremiers(['1', '2', '3'], 3)!, 1e-12));
    expect(t.fraction!, greaterThan(champ.ordreExact(['1', '2', '3'])!));
    // Valeurs recoupées par une énumération brute INDÉPENDANTE, en Python, de
    // toutes les arrivées (scripts_intervention/na19_verif_harville.py,
    // journal E10_NA19_VERIF_INDEPENDANTE_HARVILLE_PYTHON.log).
    expect(champ.ordreExact(['1', '2', '3']), closeTo(0.031951184979588175, 1e-12));
    expect(t.fraction, closeTo(0.1520379073360485, 1e-12));
    expect(q.fraction, closeTo(0.1371430853994823, 1e-12));
    expect(q5.fraction, closeTo(0.16094630867764953, 1e-12));
    // ⚠️ AUCUNE monotonie entre ces trois paris : ils ne portent ni sur les
    //    mêmes chevaux ni sur le même nombre de places. Ici (8 chevaux) les 5
    //    favoris parmi les 5 premiers sont PLUS probables que les 4 favoris
    //    parmi les 4 premiers. Une première version de ce test affirmait le
    //    contraire : c'était une hypothèse fausse, écartée par la mesure.
    expect(q5.fraction!, greaterThan(q.fraction!));
  });

  test('PP-04 — une cote absente dans le champ : probabilité inconnue', () {
    final c = course([
      partant('1', '2.5'),
      partant('2', '4.0'),
      partant('3', ''), // cote absente : AUCUN repli (ni 5,0 ni 6,0)
      partant('4', '8.0'),
    ]);
    for (final type in ['Simple Gagnant', 'Simple Placé', 'Couplé Gagnant']) {
      final n = type == 'Couplé Gagnant' ? ['1', '2'] : ['1'];
      final p = probabilitePariMarche(course: c, typePari: type, numeros: n);
      expect(p.connue, isFalse, reason: type);
      expect(p.motifChamp, MotifChampMarche.champIncomplet);
      expect(p.libelle, 'probabilité inconnue');
    }
  });

  test('PP-05 — hors course retiré du champ, compté parmi les inscrits', () {
    // 8 inscrits dont un non-partant SANS cote : le champ reste exploitable
    // (7 chevaux), et le Simple Placé reste à 3 places (8 inscrits).
    final c = course([
      for (var i = 0; i < 7; i++) partant('${i + 1}', cotes8[i]),
      partant('8', '', statut: 'NON_PARTANT'),
    ]);
    final champ = lireChampDeLaCourse(c).champ!;
    expect(champ.effectif, 7);
    expect(champ.gagnant('8'), isNull);
    final p = probabilitePariMarche(
        course: c, typePari: 'Simple Placé', numeros: ['1']);
    expect(p.precision, '3 premières places');
    expect(p.fraction, closeTo(champ.tousDansLesPremiers(['1'], 3)!, 1e-12));
    // Parier sur le non-partant : inconnue, jamais un chiffre.
    final np = probabilitePariMarche(
        course: c, typePari: 'Simple Gagnant', numeros: ['8']);
    expect(np.connue, isFalse);
  });

  test('PP-06 — entrées invalides', () {
    final c = c8();
    expect(
        probabilitePariMarche(course: c, typePari: 'Tiercé', numeros: ['1', '2'])
            .connue,
        isFalse,
        reason: 'un tiercé demande trois chevaux');
    expect(
        probabilitePariMarche(
                course: c, typePari: 'Simple Gagnant', numeros: ['99'])
            .connue,
        isFalse);
    expect(
        probabilitePariMarche(
                course: c, typePari: 'Couplé Gagnant', numeros: ['1', '1'])
            .connue,
        isFalse);
    final x = probabilitePariMarche(
        course: c, typePari: 'À surveiller', numeros: const []);
    expect(x.typeNonCouvert, isTrue);
    expect(x.libelle, 'probabilité inconnue');
    expect(nbChevauxPourProbabilite('Multi'), isNull);
  });

  test('PP-07 — la sentinelle 99 n\'est jamais une cote', () {
    final sans = partant('1', '');
    expect(sans.coteDecimale, 99.0, reason: 'sentinelle historique, inchangée');
    expect(coteExploitable(sans), isNull);
    expect(coteExploitable(partant('1', '3,5')), 3.5);
    expect(coteExploitable(partant('1', 'abc')), isNull);
    expect(coteExploitable(partant('1', '1.0')), isNull);
    expect(coteExploitable(partant('1', '0')), isNull);
  });

  test('PP-08 — garde de source : les anciens calculs ne reviennent pas', () {
    final calc = File('lib/services/gain_calculator.dart').readAsStringSync();
    final sheetBrut =
        File('lib/widgets/bet_bottom_sheet.dart').readAsStringSync();
    // Les anciens noms et libellés ne subsistent que dans les COMMENTAIRES qui
    // expliquent leur suppression : la garde porte sur le code, dans les deux
    // fichiers de la même façon.
    String code(String source) => source
        .split('\n')
        .where((l) => !l.trimLeft().startsWith('//'))
        .join('\n');
    final sansCommentaires = code(calc);
    final sheet = code(sheetBrut);
    // Contre-épreuve de la garde : une vraie ligne de code qui afficherait
    // l'ancien libellé EST détectée ; la même phrase en commentaire ne l'est
    // pas.
    const sonde = "  /// affiché « ~x % de réussite ».\n"
        "    child: Text('~12% de réussite'),\n";
    expect(code(sonde).contains('% de réussite'), isTrue);
    expect(code("  // « ~x % de réussite »\n").contains('% de réussite'), isFalse);
    expect(sansCommentaires.contains('probabiliteEstimee'), isFalse);
    expect(sansCommentaires.contains('_coteToProbabilite'), isFalse);
    expect(sansCommentaires.contains('_probaTierce'), isFalse);
    expect(sheet.contains('% de réussite'), isFalse);
    expect(sheet.contains('% réussite'), isFalse);
    expect(sheet.contains('_coteToProbaPct'), isFalse);
    expect(sheet.contains('probabilitePariMarche('), isTrue);
    expect(sheet.contains('kMentionProbabilitesMarche'), isTrue);
  });

  test('PP-09 — les montants du calculateur sont inchangés', () {
    // Simple Gagnant : 10 € à 4,0 → retour 40, net 30.
    final sg = GainCalculator.simpleGagnant(10, 4.0);
    expect(sg.retourTotal, 40.0);
    expect(sg.gainNet, 30.0);
    // Placé, 8 partants : (4 − 1)/4 + 1 = 1,75 → retour 17,5, net 7,5.
    final pl = GainCalculator.place(10, 4.0, 8);
    expect(pl.coteUtilisee, closeTo(1.75, 1e-12));
    expect(pl.gainNet, closeTo(7.5, 1e-12));
    expect(GainCalculator.cotePlaceDepuisGagnant(4.0, 8), closeTo(1.75, 1e-12));
    // Gagnant+Placé : mise réelle 20 ; 1er → 40 + 17,5 − 20 = 37,5 ;
    // placé seul → 17,5 − 20 = −2,5.
    final gp = GainCalculator.gagnantEtPlace(10, 4.0, 8);
    expect(gp.mise, 20.0);
    expect(gp.gainNet, closeTo(37.5, 1e-12));
    expect(gp.gainSiPlace, closeTo(-2.5, 1e-12));
    // Couplé : 10 × 3 × 4 × 0,75 = 90.
    expect(GainCalculator.couple(10, 4.0, 5.0).gainNet, closeTo(90.0, 1e-12));
    // ★ PC-08 (autorisé explicitement) : les fourchettes ARBITRAIRES d'origine
    //   (30 / 500 / 150 / 5 000 pour 2 €) et le « facteur cote » `coteMoy/10`
    //   ont été SUPPRIMÉS : ils n'avaient aucune source et le facteur cote était
    //   mal spécifié (élasticité mesurée ≈ 3,1 contre un coefficient linéaire
    //   1/10). Ce témoin vérifie donc désormais les bandes EMPIRIQUES mesurées
    //   sur 72 courses (01/10→31/10/2026), mises à l'échelle linéaire.
    //   Tiercé Désordre p10 11,60 / méd. 62,15 / p90 352,28
    //   Tiercé Ordre    p10 73,80 / méd. 395,30 / p90 2 044,75
    final t = GainCalculator.tierce(2, [10, 10, 10], 12);
    expect(t.fourchetteMinDesordre, closeTo(23.20, 1e-9)); // 11,60 × 2
    expect(t.fourchetteMedianeDesordre, closeTo(124.30, 1e-9)); // 62,15 × 2
    expect(t.fourchetteMaxDesordre, closeTo(704.56, 1e-9)); // 352,28 × 2
    expect(t.fourchetteMinOrdre, closeTo(147.60, 1e-9)); // 73,80 × 2
    expect(t.fourchetteMaxOrdre, closeTo(4089.50, 1e-9)); // 2 044,75 × 2
    expect(t.gainNet, closeTo(788.60, 1e-9)); // 395,30 × 2 − 2
    expect(t.gainSiDesordre, closeTo(122.30, 1e-9)); // 62,15 × 2 − 2
    // ★ PC-08 : les cotes ne sont PLUS un paramètre du calcul (facteur supprimé).
    //   Le résultat doit être identique quelles que soient les cotes fournies.
    final tSansCotes = GainCalculator.tierce(2, const <double>[], 12);
    expect(tSansCotes.gainNet, t.gainNet);
    expect(tSansCotes.fourchetteMaxOrdre, t.fourchetteMaxOrdre);
    // La mise reste linéaire (mise de référence respectée).
    expect(GainCalculator.tierce(4, [10, 10, 10], 12).fourchetteMinDesordre,
        closeTo(46.40, 1e-9)); // 11,60 × 4
    // Entrées invalides : résultat nul, comme avant.
    expect(GainCalculator.simpleGagnant(0, 4.0).gainNet, 0.0);
    expect(GainCalculator.tierce(0, [10, 10], 12).gainNet, 0.0);
  });
}
