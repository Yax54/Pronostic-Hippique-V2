// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 2 — « DIAGNOSTIC IA » : PROBABILITÉS, CALIBRATION, DIAGNOSTICS,
//  ABSTENTIONS
//
//  Ce fichier prouve que le diagnostic décisionnel D4 :
//    · RAPporte ce que le moteur a réellement vu (probabilité, seuil) ;
//    · N'INVENTE aucun seuil (les sept valeurs lues sont celles du moteur) ;
//    · DISTINGUE une abstention d'une indisponibilité ;
//    · NOMME le motif quand la distribution manque ;
//    · ne décide rien et n'écrit rien.
//
//  Les valeurs commentées « MESURÉ » sont des sorties du moteur relevées en
//  exécutant ce fichier. Ce sont des FIXTURES de non-régression, jamais une
//  performance réelle en course.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/diagnostic_decisionnel_d4.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart'
    show SeuilsConfianceAdaptatifs;
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/recherche/raccordement_seuils_d4.dart'
    show kEffectifMinimalDecisionnel, MotifIndisponibiliteDecision;
import 'package:pronostic_hippique/services/recherche/seuils_decisionnels_d4.dart'
    show
        kSeuilsD4Actifs,
        kD4SimpleGagnantProba,
        kD4CoteSimpleGagnantMax,
        kD4GagnantPlaceProbaGagnant,
        kD4GagnantPlaceProbaPlace,
        kD4SimplePlaceProba,
        kD4CoupleGagnantProba,
        kD4CouplePlaceProba,
        kD4TierceProba,
        kD4QuarteProba;

ZtPartant _p(int num, double score, String cote) => ZtPartant(
      numero: '$num',
      nom: 'CHEVAL $num',
      driver: 'DRIVER $num',
      entraineur: 'ENTRAINEUR $num',
      proprietaire: 'PROPRIETAIRE $num',
      gains: '10000',
      record: "1'15\"0",
      musique: '1a2a3a1a5a',
      cote: cote,
      ageSexe: 'H5',
      scoreIA: score,
      rang: num,
    );

ZtCourse _course({
  required List<double> scores,
  required List<String> cotes,
  required int numCourse,
}) =>
    ZtCourse(
      numCourse: numCourse,
      anchor: 'R1C$numCourse',
      nom: 'PRIX DE PREUVE',
      heure: '15:15',
      distance: '2400m',
      prix: '30000',
      type: 'Plat',
      piste: 'bon',
      categorie: '',
      isQuinte: false,
      isQuarte: false,
      isClassiqueSansMultiple: false,
      pronosticZt: const <int>[],
      partants: <ZtPartant>[
        for (int i = 0; i < scores.length; i++) _p(i + 1, scores[i], cotes[i])
      ],
      dateStr: '17022027',
    );

DiagnosticDecisionnelD4 _diag(ZtCourse c, {bool actifs = kSeuilsD4Actifs}) =>
    diagnostiquerDecisionD4(
      course: c,
      seuils: SeuilsConfianceAdaptatifs(),
      scoresClasses: c.partantsParRangIA,
      actifs: actifs,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await IaMemoryService.instance.recharger();
  });

  group('G — le diagnostic RAPporte le moteur sans rien recalculer', () {
    test('G.1 — les sept seuils publiés sont EXACTEMENT ceux du moteur', () {
      final SeuilsD4Publies s = SeuilsD4Publies.actuels();

      // ignore: avoid_print
      print('[G.1] SG=${s.simpleGagnant} cote≤${s.coteSimpleGagnantMax} '
          'GP(g)=${s.gagnantPlaceGagnant} GP(p)=${s.gagnantPlacePlace} '
          'SP=${s.simplePlace} CG=${s.coupleGagnant} CP=${s.couplePlace} '
          'T3=${s.tierce} Q4=${s.quarte} effMin=${s.effectifMinimal}');

      expect(s.simpleGagnant, kD4SimpleGagnantProba);
      expect(s.coteSimpleGagnantMax, kD4CoteSimpleGagnantMax);
      expect(s.gagnantPlaceGagnant, kD4GagnantPlaceProbaGagnant);
      expect(s.gagnantPlacePlace, kD4GagnantPlaceProbaPlace);
      expect(s.simplePlace, kD4SimplePlaceProba);
      expect(s.coupleGagnant, kD4CoupleGagnantProba);
      expect(s.couplePlace, kD4CouplePlaceProba);
      expect(s.tierce, kD4TierceProba);
      expect(s.quarte, kD4QuarteProba,
          reason: 'le Quarté est inerte : sa valeur publiée doit être null');
      expect(s.effectifMinimal, kEffectifMinimalDecisionnel);
    });

    test('G.2 — une abstention D4 est DISTINGUÉE d\'une indisponibilité', () {
      // Champ serré → Couplé Gagnant brut, P_CG sous le seuil.
      final ZtCourse c = _course(
        scores: const <double>[90, 89, 87, 80, 70, 60],
        cotes: const <String>['2.5', '3.0', '4.0', '9', '12', '15'],
        numCourse: 50,
      );
      final DiagnosticDecisionnelD4 d = _diag(c);

      // ignore: avoid_print
      print('[G.2] etat=${d.etat.name} hist=${d.typeHistorique} → '
          'retenu=${d.typeRetenu} aBascule=${d.aBascule} '
          'estAbstentionD4=${d.estAbstentionD4} d4AStatue=${d.d4AStatue} '
          'P=${d.probabiliteComparee?.toStringAsFixed(4)} '
          'seuil=${d.seuilApplique?.toStringAsFixed(4)}');

      expect(d.etat, EtatDistributionD4.disponible);
      expect(d.typeHistorique, 'Couplé Gagnant');
      expect(d.typeRetenu, 'À surveiller');
      expect(d.aBascule, isTrue);
      expect(d.d4AStatue, isTrue,
          reason: 'D4 a bien statué : il a comparé une probabilité à un seuil');
      expect(d.estAbstentionD4, isTrue,
          reason: 'une abstention motivée n\'est pas une indisponibilité : les '
              'deux états doivent rester distincts');
      // MESURÉ : P_CG = 18,61 % < 35,00 %
      expect(d.seuilApplique, kD4CoupleGagnantProba);
      expect(d.probabiliteComparee, lessThan(kD4CoupleGagnantProba));
    });

    test('G.3 — une CONFIRMATION n\'est pas une bascule', () {
      final ZtCourse c = _course(
        scores: const <double>[88, 70, 62, 55, 48, 42],
        cotes: const <String>['2.5', '9', '12', '15', '20', '25'],
        numCourse: 30,
      );
      final DiagnosticDecisionnelD4 d = _diag(c);

      // ignore: avoid_print
      print('[G.3] hist=${d.typeHistorique} → retenu=${d.typeRetenu} '
          'aBascule=${d.aBascule} d4AStatue=${d.d4AStatue} '
          'P=${d.probabiliteComparee?.toStringAsFixed(4)} '
          'seuil=${d.seuilApplique?.toStringAsFixed(4)}');

      expect(d.typeHistorique, 'Simple Gagnant');
      expect(d.typeRetenu, 'Simple Gagnant');
      expect(d.aBascule, isFalse,
          reason: 'confirmer n\'est pas changer : aBascule doit rester faux');
      expect(d.d4AStatue, isTrue);
      expect(d.estAbstentionD4, isFalse);
      expect(d.seuilApplique, kD4SimpleGagnantProba);
      expect(d.probabiliteComparee,
          greaterThanOrEqualTo(kD4SimpleGagnantProba));
    });

    test('G.4 — une distribution INDISPONIBLE est nommée par son motif, et la '
        'décision historique est CONSERVÉE', () {
      // Quatre partants : sous l'effectif minimal.
      final ZtCourse c = _course(
        scores: const <double>[90, 78, 66, 55],
        cotes: const <String>['2.0', '9', '12', '15'],
        numCourse: 42,
      );
      final DiagnosticDecisionnelD4 d = _diag(c);

      // ignore: avoid_print
      print('[G.4] etat=${d.etat.name} motif=${d.motifIndisponibilite?.name} '
          'hist=${d.typeHistorique} retenu=${d.typeRetenu} '
          'aBascule=${d.aBascule} d4AStatue=${d.d4AStatue}');

      expect(d.etat, EtatDistributionD4.effectifInsuffisant);
      expect(d.motifIndisponibilite,
          MotifIndisponibiliteDecision.effectifInsuffisant);
      expect(d.d4AStatue, isFalse,
          reason: 'sans distribution, D4 ne statue pas — il ne « refuse » pas '
              'non plus : il est INDISPONIBLE, ce qui est un autre état');
      expect(d.estAbstentionD4, isFalse,
          reason: 'une indisponibilité ne doit JAMAIS être présentée comme une '
              'abstention : l\'une supprime un pari, l\'autre ne conclut rien');
      expect(d.aBascule, isFalse);
      expect(d.typeRetenu, d.typeHistorique,
          reason: 'la décision historique est conservée, jamais remplacée');
    });

    test('G.5 — D4 DÉSACTIVÉ : le diagnostic le DIT, sans conclure', () {
      final ZtCourse c = _course(
        scores: const <double>[88, 70, 62, 55, 48, 42],
        cotes: const <String>['2.5', '9', '12', '15', '20', '25'],
        numCourse: 31,
      );
      final DiagnosticDecisionnelD4 d = _diag(c, actifs: false);

      // ignore: avoid_print
      print('[G.5] etat=${d.etat.name} actifs=${d.seuilsActifs} '
          'hist=${d.typeHistorique} retenu=${d.typeRetenu}');

      expect(d.etat, EtatDistributionD4.desactive);
      expect(d.seuilsActifs, isFalse);
      expect(d.contexte, isNull,
          reason: 'sans activation, aucun contexte n\'est produit');
      expect(d.arbitrage, isNull);
      expect(d.typeRetenu, d.typeHistorique);
    });

    test('G.6 — les probabilités par type sont rendues SANS en inventer '
        'aucune', () {
      final ZtCourse c = _course(
        scores: const <double>[88, 70, 62, 55, 48, 42],
        cotes: const <String>['2.5', '9', '12', '15', '20', '25'],
        numCourse: 30,
      );
      final DiagnosticDecisionnelD4 d = _diag(c);
      final Map<String, double?> p =
          probabilitesParTypePari(d.contexte!.probabilites);

      // ignore: avoid_print
      print('[G.6] ${p.entries.map((e) => '${e.key}='
          '${e.value == null ? "null" : "${(e.value! * 100).toStringAsFixed(2)} %"}').join(" · ")}');

      expect(p.keys.toList(), <String>[
        'Simple Gagnant',
        'Simple Placé',
        'Couplé Gagnant',
        'Couplé Placé',
        'Tiercé',
      ]);
      expect(p['Simple Gagnant'], isNotNull);
      expect(p['Simple Gagnant'], d.contexte!.probabilites.probabiliteSimpleGagnant,
          reason: 'la carte doit rendre la valeur du moteur, pas une copie '
              'recalculée');
      // Toutes les valeurs rendues sont de vraies probabilités.
      for (final double? v in p.values) {
        if (v != null) {
          expect(v, inInclusiveRange(0.0, 1.0),
              reason: 'une « probabilité » hors de [0,1] signalerait une '
                  'grandeur d\'une autre nature');
        }
      }
    });

    test('G.7 — le diagnostic est PUR : deux appels au même état rendent le '
        'même verdict, et rien n\'est écrit', () async {
      final ZtCourse c = _course(
        scores: const <double>[90, 89, 87, 80, 70, 60],
        cotes: const <String>['2.5', '3.0', '4.0', '9', '12', '15'],
        numCourse: 50,
      );
      final int avant = IaMemoryService.instance.pronostics.length;
      final DiagnosticDecisionnelD4 a = _diag(c);
      final DiagnosticDecisionnelD4 b = _diag(c);
      final int apres = IaMemoryService.instance.pronostics.length;

      // ignore: avoid_print
      print('[G.7] A=${a.typeRetenu}/${a.probabiliteComparee} '
          'B=${b.typeRetenu}/${b.probabiliteComparee} '
          'pronostics $avant→$apres');

      expect(b.typeRetenu, a.typeRetenu);
      expect(b.probabiliteComparee, a.probabiliteComparee);
      expect(b.seuilApplique, a.seuilApplique);
      expect(apres, avant,
          reason: 'un diagnostic ne PERSISTE rien : il rapporte');
    });
  });
}
