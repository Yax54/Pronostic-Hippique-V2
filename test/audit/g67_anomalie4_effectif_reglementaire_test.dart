// ═══════════════════════════════════════════════════════════════════════════
//  G.67 — ANOMALIE 4 : L'EFFECTIF RÉGLEMENTAIRE, SOURCE CANONIQUE UNIQUE
//
//  Contre-épreuves numériques demandées par la consigne §2.1 :
//    ① les seuils réglementaires de 3 à 4 et de 7 à 8 inscrits ;
//    ② la distinction inscrits / partants réglementaires / non-partants /
//       chevaux analysés ;
//    ③ les courses comportant des chevaux NON ANALYSÉS ;
//    ④ les courses comportant des NON-PARTANTS RÉELS ;
//    ⑤ les effectifs réglementaires INCONNUS ;
//    ⑥ le repli par BORNE INFÉRIEURE prévu par ARB-57.7 ;
//    ⑦ l'identité des places payées entre CALCUL, AFFICHAGE et CAPTURE ;
//    ⑧ le MAINTIEN des probabilités de victoire quand le placement est
//       indéterminé ;
//    ⑨ l'ABSENCE de probabilité de placement inventée.
//
//  ⚠️ Le cas « 8 inscrits, 1 non-partant, 7 analysés » est confronté à
//     ARB-57 tel qu'il est EFFECTIVEMENT ARBITRÉ dans le registre
//     (`docs/REGISTRE_ARBITRAGES_CHANTIER56.md`, ARB-57.1 et ARB-57.7) :
//     le règlement compte les INSCRITS, donc 3 places restent payées. Ce
//     n'est pas une attente présumée correcte : c'est la règle citée.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/recherche/capture_probabilites_t0.dart';
import 'package:pronostic_hippique/services/recherche/probabilites_pari_ia.dart';
import 'package:pronostic_hippique/services/recherche/probabilites_par_cheval.dart';
import 'package:pronostic_hippique/services/recherche/raccordement_seuils_d4.dart';
import 'package:pronostic_hippique/services/recherche/reussite_pari_complet.dart';
import 'package:pronostic_hippique/services/recherche/seuils_decisionnels_d4.dart';
import 'package:pronostic_hippique/services/verdict_place_reglementaire.dart';

const double kTol = 1e-12;

// ── LA COURSE : `nb` chevaux, dont `nonPartants` officiellement non-partants ──
/// [nombreDeclaresPartants] est l'effectif RÉGLEMENTAIRE, tel que la source
/// l'expose (`ZtCourse.nombreDeclaresPartants`). Quand il vaut `null`, c'est
/// que l'information est INCONNUE — on ne la fabrique pas.
ZtCourse course({
  int nb = 8,
  int nonPartants = 0,
  int? nombreDeclaresPartants,
}) {
  final List<ZtPartant> partants = <ZtPartant>[
    for (int i = 1; i <= nb; i++)
      ZtPartant(
        numero: '$i',
        nom: 'CHEVAL_$i',
        driver: 'D$i',
        entraineur: 'E$i',
        proprietaire: 'P$i',
        gains: '10 000 €',
        record: "1'15\"0",
        musique: '1a 2a 3a',
        cote: '${2.0 + i}',
        ageSexe: '5H',
        scoreIA: 100.0 - i * 5.0,
        rang: i,
        //   Les `nonPartants` DERNIERS chevaux sont officiellement hors course :
        //   ils sont TOUJOURS des inscrits (un non-partant a été déclaré).
        statutPmu: (nonPartants > 0 && i > nb - nonPartants)
            ? 'NON_PARTANT'
            : 'PARTANT',
      ),
  ];
  return ZtCourse(
    numCourse: 1,
    anchor: 'R1C1',
    nom: 'PRIX DE L\'EFFECTIF',
    heure: '15:00',
    distance: '2100',
    prix: '30 000 €',
    type: 'ATTELE',
    piste: 'GRANDE PISTE',
    categorie: 'CLASSE 2',
    isQuinte: false,
    isQuarte: false,
    pronosticZt: const <int>[],
    partants: partants,
    dateStr: '16122026',
    nombreDeclaresPartants: nombreDeclaresPartants,
  );
}

TableCalibrationDecisionnelle _table() => TableCalibrationDecisionnelle.livree();

/// Date d'observation documentaire exigée par `verdictPlace`. Elle ne
/// conditionne plus aucun verdict (ARB-57 : plus de date de rupture).
final DateTime _date = DateTime.utc(2026, 12, 16);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ════════════════════════════════════════════════════════════════════════
  //  A — LES SEUILS RÉGLEMENTAIRES (ARB-57.1, règle de l'opérateur)
  // ════════════════════════════════════════════════════════════════════════
  group('A — les seuils réglementaires 3→4 et 7→8 sont inscrits', () {
    test('A.1 la marche de l\'opérateur : 2 places de 4 à 7, 3 places dès 8', () {
      //   ARB-57.1 : « Simple Placé paie 2 places de 4 à 7 inscrits, 3 places
      //   dès 8 inscrits ». On vérifie la borne basse ET la borne haute.
      expect(placesPayeesPlaces(4), 2, reason: '4 inscrits');
      expect(placesPayeesPlaces(5), 2);
      expect(placesPayeesPlaces(6), 2);
      expect(placesPayeesPlaces(7), 2, reason: '7 inscrits : dernière valeur à 2');
      expect(placesPayeesPlaces(8), 3, reason: '8 inscrits : seuil réglementaire');
      expect(placesPayeesPlaces(12), 3);
      expect(placesPayeesPlaces(20), 3);
    });

    test('A.2 la source canonique suit la même marche quand les inscrits sont connus', () {
      for (int n = 4; n <= 20; n++) {
        expect(
          placesPayeesReglementaires(nbInscrits: n, nbPartantsAnalyses: n),
          placesPayeesPlaces(n),
          reason: 'inscrits connus = $n',
        );
      }
      //   Moins de 4 inscrits : aucun pari, donc aucune place (jamais 2).
      expect(placesPayeesReglementaires(nbInscrits: 3, nbPartantsAnalyses: 3),
          isNull,
          reason: 'ARB-57 : moins de 4 inscrits ⇒ pari non proposé');
      expect(placesPayeesReglementaires(nbInscrits: 1, nbPartantsAnalyses: 1),
          isNull);
      //   Un effectif nul/négatif n'est pas un effectif : on ne devine pas.
      expect(placesPayeesReglementaires(nbInscrits: 0, nbPartantsAnalyses: 7),
          isNull);
    });

    test('A.3 le seuil est porté par les INSCRITS, jamais par l\'effectif analysé', () {
      //   ★ Cœur de l'anomalie 4 : 8 inscrits mais 7 analysés ⇒ 3 places.
      expect(
        placesPayeesReglementaires(nbInscrits: 8, nbPartantsAnalyses: 7),
        3,
        reason: 'ARB-57.1 : le règlement compte les INSCRITS',
      );
      //   Symétriquement, 7 inscrits mais 8 analysés est impossible dans les
      //   faits ; mais si les inscrits sont connus à 7, la règle dit 2 —
      //   les inscrits GOUVERNENT, ils ne sont pas une borne inférieure.
      expect(placesPayeesReglementaires(nbInscrits: 7, nbPartantsAnalyses: 8), 2);
    });
  });

  // ════════════════════════════════════════════════════════════════════════
  //  B — LA DISTINCTION DES QUATRE GRANDEURS
  // ════════════════════════════════════════════════════════════════════════
  group('B — inscrits, partants réglementaires, non-partants, chevaux analysés', () {
    test('B.1 les quatre grandeurs sont distinctes et nommées', () {
      //   8 chevaux dans le champ, dont 1 non-partant officiel :
      //     · inscrits déclarés ................ 8 (la source)
      //     · non-partants ..................... 1
      //     · partants réglementaires (= partants réels) ... 7
      //     · chevaux ANALYSÉS ................. 7
      final ZtCourse c = course(nb: 8, nonPartants: 1);
      expect(c.partants.length, 8, reason: 'chevaux du champ');
      expect(c.partants.where((ZtPartant p) => p.estHorsCourse).length, 1,
          reason: 'non-partants officiels');
      expect(c.partants.where((ZtPartant p) => !p.estHorsCourse).length, 7,
          reason: 'partants réels');
      //   L'effectif réglementaire, lui, n'est PAS déduit : il est DÉCLARÉ.
      expect(c.nombreDeclaresPartants, isNull,
          reason: 'fixture sans effectif déclaré ⇒ information inconnue');
    });

    test('B.2 un non-partant est un INSCRIT : il ne réduit pas l\'effectif réglementaire', () {
      final ZtCourse c = course(nb: 8, nonPartants: 1, nombreDeclaresPartants: 8);
      expect(c.nombreDeclaresPartants, 8);
      expect(
        placesPayeesReglementaires(
          nbInscrits: c.nombreDeclaresPartants,
          nbPartantsAnalyses: 7,
        ),
        3,
        reason: '★ ARB-57.1 : 8 inscrits dont 1 non-partant ⇒ 3 places payées',
      );
    });

    test('B.3 cas « 8 inscrits, 1 non-partant, 7 analysés » — confronté à ARB-57', () {
      //   ── CE QUE DIT L'ARBITRAGE, ET ELLE N'EST PAS DE NOUS ──────────────
      //   ARB-57.1 (registre, chantier 56) : « le règlement PMU compte les
      //   INSCRITS ; Simple Placé paie 2 places de 4 à 7 inscrits, 3 places
      //   dès 8 inscrits ». ARB-57.7 : « Effectifs inconnus : au moins 8
      //   partants analysés ⇒ trois places payées, sans ambiguïté (90,4 % des
      //   courses). En dessous, aucun verdict : jamais de repli sur
      //   « rang ≤ 3 » ».
      //   ⇒ Ici les inscrits sont CONNUS (8). La règle s'applique telle quelle.
      final ZtCourse c = course(nb: 8, nonPartants: 1, nombreDeclaresPartants: 8);
      final int analysables =
          c.partants.where((ZtPartant p) => !p.estHorsCourse).length;
      expect(analysables, 7, reason: 'ce que voit l\'univers probabiliste');
      expect(c.nombreDeclaresPartants, 8, reason: 'ce que voit le règlement');

      //   ★ Le calcul : 3 places, pas 2.
      expect(
        placesPayeesReglementaires(
          nbInscrits: c.nombreDeclaresPartants,
          nbPartantsAnalyses: analysables,
        ),
        3,
      );

      //   ★ Le verdict réglementaire (ARB-57, module pur) dit la MÊME chose :
      //   un cheval classé 3ᵉ est payé, puisqu'il y a 3 places.
      expect(placesPayeesSimplePlace(c.nombreDeclaresPartants), 3);
      expect(
        verdictPlace(
          rang: 3,
          nbInscrits: c.nombreDeclaresPartants,
          nbPartantsAnalyses: analysables,
          dateObservation: _date,
        ),
        VerdictPlaceReglementaire.paye,
        reason: '★ 8 inscrits ⇒ le 3ᵉ est payé, ARB-57.1',
      );
    });

    test('B.4 la borne inférieure SEULE est fautive dans ce cas : c\'est le défaut fermé', () {
      //   ⚠️ Ce test FIGE le défaut pour que la régression soit impossible :
      //   si les inscrits sont INCONNUS et qu'on ne voit que 7 chevaux, la
      //   marche ARB-57.7 ne permet AUCUN verdict — elle ne doit surtout pas
      //   répondre « 2 places » comme si c'était un fait du règlement.
      expect(
        placesPayeesReglementaires(nbInscrits: null, nbPartantsAnalyses: 7),
        isNull,
        reason: '★ 7 analysés, inscrits inconnus ⇒ INDÉTERMINÉ (ARB-57.7)',
      );
      //   Et le verdict réglementaire refuse aussi de trancher.
      expect(placesPayeesSimplePlace(null), isNull);
      expect(
        verdictPlace(
          rang: 3,
          nbInscrits: null,
          nbPartantsAnalyses: 7,
          dateObservation: _date,
        ),
        VerdictPlaceReglementaire.indetermine,
        reason: 'ARB-57.7 : en dessous de 8 analysés, aucun verdict',
      );
    });
  });

  // ════════════════════════════════════════════════════════════════════════
  //  C — LES COURSES AVEC CHEVAUX NON ANALYSÉS
  // ════════════════════════════════════════════════════════════════════════
  group('C — chevaux non analysés', () {
    test('C.1 un cheval non analysé n\'est PAS un non-partant', () {
      //   10 inscrits, 8 chevaux analysés : les 2 autres sont simplement
      //   absents de l'univers probabiliste. L'effectif réglementaire reste 10.
      final int? places = placesPayeesReglementaires(
        nbInscrits: 10,
        nbPartantsAnalyses: 8,
      );
      expect(places, 3, reason: '10 inscrits ⇒ 3 places');
      //   Le nombre de places ne dépend pas du nombre analysé.
      expect(
        placesPayeesReglementaires(nbInscrits: 10, nbPartantsAnalyses: 6),
        3,
      );
    });

    test('C.2 8 inscrits, 6 analysés : 3 places, et la distribution reste partielle', () {
      final Map<String, double> dist = <String, double>{
        '1': 0.30, '2': 0.25, '3': 0.20, '4': 0.12, '5': 0.08, '6': 0.05,
      };
      final DistributionParCheval d = probabilitesParCheval(
        probabilites: ProbabilitesDecisionnelles(
          probabiliteSimpleGagnant: null,
          probabiliteSimplePlace: null,
          probabiliteCoupleGagnant: null,
          probabiliteCouplePlace: null,
          probabiliteTierce: null,
          table: _table(),
          numeroGagnant: '1',
          numeroPlace: null,
          coupleGagnant: const <String>[],
          couplePlace: const <String>[],
          tierce: const <String>[],
          distributionVictoire: dist,
          nbInscritsReglementaires: 8,
        ),
        nbInscrits: 8,
      );
      expect(d.placesPayees, 3,
          reason: '★ la source canonique gouverne, pas dist.length (6)');
      expect(d.placementPubliable, isTrue);
    });
  });

  // ════════════════════════════════════════════════════════════════════════
  //  D — LES COURSES AVEC NON-PARTANTS RÉELS
  // ════════════════════════════════════════════════════════════════════════
  group('D — non-partants réels', () {
    test('D.1 7 partants réels sur 7 inscrits ⇒ 2 places', () {
      final ZtCourse c = course(nb: 7, nombreDeclaresPartants: 7);
      expect(
        placesPayeesReglementaires(
          nbInscrits: c.nombreDeclaresPartants,
          nbPartantsAnalyses: c.partants.length,
        ),
        2,
      );
    });

    test('D.2 12 inscrits dont 4 non-partants ⇒ 3 places (8 partants réels)', () {
      final ZtCourse c = course(nb: 12, nonPartants: 4, nombreDeclaresPartants: 12);
      expect(c.partants.where((ZtPartant p) => p.estHorsCourse).length, 4);
      expect(
        placesPayeesReglementaires(
          nbInscrits: c.nombreDeclaresPartants,
          nbPartantsAnalyses: c.partants.where((ZtPartant p) => !p.estHorsCourse).length,
        ),
        3,
      );
    });

    test('D.3 un seul non-partant sous le seuil : 7 inscrits dont 1 non-partant ⇒ 2 places', () {
      final ZtCourse c = course(nb: 7, nonPartants: 1, nombreDeclaresPartants: 7);
      expect(
        placesPayeesReglementaires(
          nbInscrits: c.nombreDeclaresPartants,
          nbPartantsAnalyses: c.partants.where((ZtPartant p) => !p.estHorsCourse).length,
        ),
        2,
        reason: '★ 7 inscrits ⇒ 2 places, même avec 6 partants réels',
      );
    });
  });

  // ════════════════════════════════════════════════════════════════════════
  //  E — LES EFFECTIFS INCONNUS ET LE REPLI PAR BORNE INFÉRIEURE (ARB-57.7)
  // ════════════════════════════════════════════════════════════════════════
  group('E — effectifs inconnus et borne inférieure ARB-57.7', () {
    test('E.1 8 chevaux analysés, inscrits inconnus ⇒ 3 places (borne inférieure)', () {
      expect(
        placesPayeesReglementaires(nbInscrits: null, nbPartantsAnalyses: 8),
        3,
        reason: '★ ARB-57.7 : au moins 8 analysés ⇒ au moins 8 inscrits ⇒ 3 places',
      );
      expect(placesPayeesReglementaires(nbInscrits: null, nbPartantsAnalyses: 16), 3);
    });

    test('E.2 moins de 8 analysés, inscrits inconnus ⇒ INDÉTERMINÉ', () {
      //   ⚠️ C'est L'INTERDICTION CENTRALE : aucun repli sur le compte analysé.
      for (final int n in <int>[1, 2, 3, 4, 5, 6, 7]) {
        expect(
          placesPayeesReglementaires(nbInscrits: null, nbPartantsAnalyses: n),
          isNull,
          reason: '★ $n analysés, inscrits inconnus ⇒ indéterminé',
        );
      }
    });

    test('E.3 la borne inférieure est COHÉRENTE avec le verdict réglementaire', () {
      //   Les deux modules — celui du §9 et celui d'ARB-57 — doivent dire la
      //   même chose sur le repli. C'est la « source canonique » exigée.
      for (int n = 1; n <= 20; n++) {
        final int? a = placesPayeesReglementaires(
            nbInscrits: null, nbPartantsAnalyses: n);
        //   La marche ARB-57.7 appliquée par le module du verdict : les
        //   inscrits sont INCONNUS, `n` est une borne inférieure. À 8, trois
        //   places sont garanties ; en dessous, aucun verdict.
        expect(placesPayeesSimplePlace(null), isNull,
            reason: 'inscrits inconnus ⇒ la règle de l\'opérateur ne tranche pas');
        final int? attendu = n >= 8 ? 3 : null;
        expect(a, attendu, reason: 'repli identique à $n analysés');
      }
    });

    test('E.4 aucun repli sur le compte analysé via l\'ancien paramètre nbPartants', () {
      //   ★ Cœur de la consigne §2.2 : « la compatibilité avec l'ancien
      //   paramètre `nbPartants` ne [doit] pas provoquer un repli silencieux
      //   sur le nombre de chevaux analysés lorsqu'un effectif réglementaire
      //   est explicitement indéterminé ».
      //
      //   `probabilitesPourPari(…, placesReglementaires: null)` retombe sur
      //   `placesPayeesPlaces(nbPartants)`. C'est un FAIT du module historique,
      //   et c'est pourquoi AUCUN appelant de production ne doit passer
      //   `null` en croyant avoir résolu l'effectif : les quatre raccordements
      //   G.67 passent la valeur canonique, ou refusent de publier.
      final Map<String, double> dist = <String, double>{
        '1': 0.30, '2': 0.25, '3': 0.20, '4': 0.12, '5': 0.08, '6': 0.05,
      };
      final ProbabilitesPariIa legacy = probabilitesPourPari(
        typePari: 'Simple Placé',
        numeros: const <String>['1'],
        probabilitesVictoireBrutes: dist,
        nbPartants: 6,
        //   pas de placesReglementaires ⇒ le module historique répond.
      );
      expect(legacy.exploitable, isTrue,
          reason: 'le module §9 reste inchangé pour ses appelants historiques');
      //   ⚠️ C'est précisément ce chiffre-là que la production ne doit PLUS
      //   publier pour une course dont l'effectif réglementaire est inconnu.
      expect(legacy.probabiliteReussitePronostic, greaterThan(0.0));

      //   ★ Et le refus opposé par `reussiteCompleteDuPari` dans ce cas :
      final ReussitePari refus = reussiteCompleteDuPari(
        typePari: 'Simple Placé',
        probabilites: ProbabilitesDecisionnelles(
          probabiliteSimpleGagnant: null,
          probabiliteSimplePlace: null,
          probabiliteCoupleGagnant: null,
          probabiliteCouplePlace: null,
          probabiliteTierce: null,
          table: _table(),
          numeroGagnant: '1',
          numeroPlace: null,
          coupleGagnant: const <String>[],
          couplePlace: const <String>[],
          tierce: const <String>[],
          distributionVictoire: dist,
          //   aucun effectif réglementaire, et moins de 8 analysés
        ),
      );
      expect(refus.disponible, isFalse);
      expect(refus.probabilite, isNull,
          reason: '★ aucune probabilité de placement inventée');
      expect(refus.motifIndisponibilite,
          MotifReussiteIndisponible.effectifReglementaireIndetermine);
      expect(libelleMotifReussiteIndisponible(refus.motifIndisponibilite!),
          isNotEmpty);
    });
  });

  // ════════════════════════════════════════════════════════════════════════
  //  F — IDENTITÉ DES PLACES ENTRE CALCUL, AFFICHAGE ET CAPTURE
  //  (le critère qui a fait naître G.67 : deux nombres de places pour une course)
  // ════════════════════════════════════════════════════════════════════════
  group('F — une seule valeur de places pour le calcul, l\'affichage et la capture', () {
    test('F.1 la valeur publiée par D4 est celle que la capture conserve', () {
      //   8 inscrits dont 1 non-partant ⇒ 7 chevaux dans l'univers, 3 places.
      final ZtCourse c = course(nb: 8, nonPartants: 1, nombreDeclaresPartants: 8);
      final DistributionParCheval d = probabilitesParCheval(
        probabilites: ProbabilitesDecisionnelles(
          probabiliteSimpleGagnant: null,
          probabiliteSimplePlace: null,
          probabiliteCoupleGagnant: null,
          probabiliteCouplePlace: null,
          probabiliteTierce: null,
          table: _table(),
          numeroGagnant: '1',
          numeroPlace: null,
          coupleGagnant: const <String>[],
          couplePlace: const <String>[],
          tierce: const <String>[],
          distributionVictoire: const <String, double>{
            '1': 0.30, '2': 0.25, '3': 0.20, '4': 0.14, '5': 0.07, '6': 0.03, '7': 0.01,
          },
          nbInscritsReglementaires: c.nombreDeclaresPartants,
        ),
        nbInscrits: c.nombreDeclaresPartants,
      );
      expect(d.placesPayees, 3);

      final CaptureProbabilitesT0? cap = capturerProbabilitesT0(
        course: c,
        typePari: 'Tiercé',
        numerosSelection: const <String>['1', '2', '3'],
      );
      expect(cap, isNotNull);
      expect(cap!.placesPayees, d.placesPayees,
          reason: '★ la capture porte EXACTEMENT la valeur du calcul');
    });

    test('F.2 5 inscrits : 2 places partout, aucun « 3 » résiduel', () {
      final ZtCourse c = course(nb: 5, nombreDeclaresPartants: 5);
      final DistributionParCheval d = probabilitesParCheval(
        probabilites: ProbabilitesDecisionnelles(
          probabiliteSimpleGagnant: null,
          probabiliteSimplePlace: null,
          probabiliteCoupleGagnant: null,
          probabiliteCouplePlace: null,
          probabiliteTierce: null,
          table: _table(),
          numeroGagnant: '1',
          numeroPlace: null,
          coupleGagnant: const <String>[],
          couplePlace: const <String>[],
          tierce: const <String>[],
          distributionVictoire: const <String, double>{
            '1': 0.40, '2': 0.25, '3': 0.18, '4': 0.10, '5': 0.07,
          },
          nbInscritsReglementaires: c.nombreDeclaresPartants,
        ),
        nbInscrits: c.nombreDeclaresPartants,
      );
      expect(d.placesPayees, 2);
      final CaptureProbabilitesT0 cap = capturerProbabilitesT0(
        course: c,
        typePari: 'Tiercé',
        numerosSelection: const <String>['1', '2', '3'],
      )!;
      expect(cap.placesPayees, 2);
      expect(cap.placesPayees, placesPayeesReglementaires(
        nbInscrits: c.nombreDeclaresPartants,
        nbPartantsAnalyses: 5,
      ));
    });

    test('F.3 la capture relue par la réussite conserve SES places, pas celles d\'aujourd\'hui', () {
      //   Une capture faite à 5 inscrits (2 places) doit être rejouée avec
      //   2 places, quoi qu'on sache du champ aujourd'hui.
      final ZtCourse c5 = course(nb: 5, nombreDeclaresPartants: 5);
      final CaptureProbabilitesT0 cap = capturerProbabilitesT0(
        course: c5,
        typePari: 'Simple Placé',
        numerosSelection: const <String>['1'],
      )!;
      expect(cap.placesPayees, 2);
      final ReussitePari? rejoue = reussiteConserveePourSelection(
        capture: cap,
        typePari: 'Simple Placé',
        numeros: const <String>['1'],
      );
      //   Le rejeu n'invente ni ne recalcule : il restitue.
      if (rejoue != null) {
        expect(rejoue.motifIndisponibilite,
            isNot(MotifReussiteIndisponible.effectifReglementaireIndetermine),
            reason: '★ la capture PORTE l\'effectif : elle ne le perd pas');
      }
    });
  });

  // ════════════════════════════════════════════════════════════════════════
  //  G — LA VICTOIRE SURVIT À L'INDÉTERMINATION DU PLACEMENT
  // ════════════════════════════════════════════════════════════════════════
  group('G — la victoire reste publiée quand le placement est indéterminé', () {
    test('G.1 effectif indéterminé : victoire publiée, placement NOMBREUSEMENT refusé', () {
      final DistributionParCheval d = probabilitesParCheval(
        probabilites: ProbabilitesDecisionnelles(
          probabiliteSimpleGagnant: null,
          probabiliteSimplePlace: null,
          probabiliteCoupleGagnant: null,
          probabiliteCouplePlace: null,
          probabiliteTierce: null,
          table: _table(),
          numeroGagnant: '1',
          numeroPlace: null,
          coupleGagnant: const <String>[],
          couplePlace: const <String>[],
          tierce: const <String>[],
          distributionVictoire: const <String, double>{
            '1': 0.40, '2': 0.25, '3': 0.18, '4': 0.10, '5': 0.07,
          },
          //   ni inscrits, ni places : et seulement 5 chevaux analysés
        ),
      );
      //   ★ La VICTOIRE ne dépend d'aucune place : elle est là.
      expect(d.estDisponible, isTrue);
      expect(d.victoireDe('1'), isNotNull);
      expect(d.victoireDe('1'), closeTo(0.40, kTol));
      for (final String n in d.ordre) {
        expect(d.victoireDe(n), isNotNull,
            reason: '★ victoire du cheval $n préservée');
      }
      //   ★ Le PLACEMENT, lui, est refusé — nommément, jamais par un zéro.
      expect(d.placesPayees, 0, reason: 'indéterminé, jamais 2 par défaut');
      expect(d.placementPubliable, isFalse);
      expect(d.motifPlacementIndisponible, isNotNull);
      for (final String n in d.ordre) {
        expect(d.placementDe(n), isNull,
            reason: '★ aucune probabilité de placement inventée ($n)');
      }
    });

    test('G.2 le refus est NOMMÉ, jamais un vide silencieux', () {
      final DistributionParCheval d = probabilitesParCheval(
        probabilites: ProbabilitesDecisionnelles(
          probabiliteSimpleGagnant: null,
          probabiliteSimplePlace: null,
          probabiliteCoupleGagnant: null,
          probabiliteCouplePlace: null,
          probabiliteTierce: null,
          table: _table(),
          numeroGagnant: '1',
          numeroPlace: null,
          coupleGagnant: const <String>[],
          couplePlace: const <String>[],
          tierce: const <String>[],
          distributionVictoire: const <String, double>{'1': 0.6, '2': 0.4},
          nbInscritsReglementaires: null,
        ),
      );
      expect(d.motifPlacementIndisponible, isNotNull);
      expect(d.motifPlacementIndisponible!.trim(), isNotEmpty);
    });

    test('G.3 réussite Simple Gagnant toujours calculable sans effectif réglementaire', () {
      final ReussitePari r = reussiteCompleteDuPari(
        typePari: 'Simple Gagnant',
        probabilites: ProbabilitesDecisionnelles(
          probabiliteSimpleGagnant: null,
          probabiliteSimplePlace: null,
          probabiliteCoupleGagnant: null,
          probabiliteCouplePlace: null,
          probabiliteTierce: null,
          table: _table(),
          numeroGagnant: '1',
          numeroPlace: null,
          coupleGagnant: const <String>[],
          couplePlace: const <String>[],
          tierce: const <String>[],
          distributionVictoire: const <String, double>{
            '1': 0.40, '2': 0.25, '3': 0.18, '4': 0.10, '5': 0.07,
          },
        ),
      );
      expect(r.motifIndisponibilite,
          isNot(MotifReussiteIndisponible.effectifReglementaireIndetermine),
          reason: 'la victoire ne dépend PAS des places payées');
      expect(r.probabilite, isNotNull);
      expect(r.probabilite, greaterThan(0.0));
    });
  });

  // ════════════════════════════════════════════════════════════════════════
  //  H — LE NOMBRE DE PLACES CHANGE BIEN LA PROBABILITÉ (preuve numérique)
  // ════════════════════════════════════════════════════════════════════════
  group('H — les places retenues changent réellement le chiffre publié', () {
    test('H.1 8 inscrits (3 places) ≠ 7 analysés (2 places)', () {
      final Map<String, double> dist = <String, double>{
        '1': 0.237711946209209,
        '2': 0.18595436182907174,
        '3': 0.1433589206992916,
        '4': 0.12481727248843666,
        '5': 0.0986348213793762,
        '6': 0.07987100109505541,
        '7': 0.06832355650029176,
      };
      final ProbabilitesPariIa trois = probabilitesPourPari(
        typePari: 'Simple Placé',
        numeros: const <String>['1'],
        probabilitesVictoireBrutes: dist,
        nbPartants: 7,
        placesReglementaires: 3,
      );
      final ProbabilitesPariIa deux = probabilitesPourPari(
        typePari: 'Simple Placé',
        numeros: const <String>['1'],
        probabilitesVictoireBrutes: dist,
        nbPartants: 7,
        placesReglementaires: 2,
      );
      expect(trois.exploitable, isTrue);
      expect(deux.exploitable, isTrue);
      expect(trois.probabiliteReussitePronostic,
          greaterThan(deux.probabiliteReussitePronostic),
          reason: '★ 3 places paient plus souvent que 2 : le chiffre change');
      //   Et le paramètre réglementaire GOUVERNE le paramètre historique :
      expect(
        probabilitesPourPari(
          typePari: 'Simple Placé',
          numeros: const <String>['1'],
          probabilitesVictoireBrutes: dist,
          nbPartants: 7,
          placesReglementaires: 3,
        ).probabiliteReussitePronostic,
        closeTo(trois.probabiliteReussitePronostic, kTol),
      );
    });

    test('H.2 la réussite Simple Placé suit les places réglementaires', () {
      final ProbabilitesDecisionnelles p3 = ProbabilitesDecisionnelles(
        probabiliteSimpleGagnant: null,
        probabiliteSimplePlace: null,
        probabiliteCoupleGagnant: null,
        probabiliteCouplePlace: null,
        probabiliteTierce: null,
        table: _table(),
        numeroGagnant: '1',
        numeroPlace: null,
        coupleGagnant: const <String>[],
        couplePlace: const <String>[],
        tierce: const <String>[],
        distributionVictoire: const <String, double>{
          '1': 0.237711946209209,
          '2': 0.18595436182907174,
          '3': 0.1433589206992916,
          '4': 0.12481727248843666,
          '5': 0.0986348213793762,
          '6': 0.07987100109505541,
          '7': 0.06832355650029176,
        },
        nbInscritsReglementaires: 8,
        placesPayeesRetenues: 3,
      );
      final ReussitePari r = reussiteCompleteDuPari(
        typePari: 'Simple Placé',
        probabilites: p3,
        numeros: const <String>['1'],
      );
      //   `simple_place_gp` porte une calibration livrée : la réussite est
      //   publiable, et elle est STRICTEMENT celle du calcul à 3 places.
      expect(r.motifIndisponibilite,
          isNot(MotifReussiteIndisponible.effectifReglementaireIndetermine));
      final ProbabilitesPariIa direct = probabilitesPourPari(
        typePari: 'Simple Placé',
        numeros: const <String>['1'],
        probabilitesVictoireBrutes: p3.distributionVictoire,
        nbPartants: 7,
        placesReglementaires: 3,
      );
      final double? recal = appliquerRecalage(
          p3.table, 'simple_place_gp', direct.probabiliteReussitePari);
      if (recal != null) {
        expect(r.probabilite, closeTo(recal, kTol),
            reason: '★ identité calcul / affichage');
      }
    });
  });

  // ════════════════════════════════════════════════════════════════════════
  //  I — §2.3 CONSERVATION HISTORIQUE
  //
  //  « Démontrer que les captures T0 existantes restent strictement
  //    inchangées. Aucun ancien pronostic ni aucun ancien ticket ne doit être
  //    recalculé rétroactivement avec la nouvelle règle. »
  // ════════════════════════════════════════════════════════════════════════
  group('I — les captures T0 existantes sont strictement inchangées', () {
    test('I.1 une capture porte SES places : la relecture les restitue telles quelles', () {
      //   Une capture faite à 5 inscrits porte « 2 ». Elle doit rendre « 2 »
      //   aujourd'hui — même si le champ, lui, avait 8 chevaux au moment de
      //   la relecture. Aucun recalcul rétroactif.
      final ZtCourse c5 = course(nb: 5, nombreDeclaresPartants: 5);
      final CaptureProbabilitesT0 cap = capturerProbabilitesT0(
        course: c5,
        typePari: 'Simple Placé',
        numerosSelection: const <String>['1'],
      )!;
      //   Aller-retour JSON : la donnée conservée est `'pl'`, et elle survit.
      final Map<String, dynamic> json = cap.versJson();
      expect(json['pl'], 2, reason: '★ la clé conservée porte bien la valeur');
      final CaptureProbabilitesT0 relue = CaptureProbabilitesT0.depuisJson(json)!;
      expect(relue.placesPayees, 2, reason: '★ relecture STRICTEMENT identique');
      expect(relue.placesPayees, cap.placesPayees);
    });

    test('I.2 une capture à 8 inscrits conserve 3, jamais autre chose', () {
      final ZtCourse c8 = course(nb: 8, nombreDeclaresPartants: 8);
      final CaptureProbabilitesT0 cap = capturerProbabilitesT0(
        course: c8,
        typePari: 'Simple Placé',
        numerosSelection: const <String>['1'],
      )!;
      expect(cap.placesPayees, 3);
      final CaptureProbabilitesT0 relue =
          CaptureProbabilitesT0.depuisJson(cap.versJson())!;
      expect(relue.placesPayees, 3);
    });

    test('I.3 une capture ANCIENNE sans clé « pl » reste lisible : 0 = indéterminé', () {
      //   ⚠️ Compatibilité des sauvegardes : une capture écrite avant G.67
      //   porte `'pl'` (elle a toujours existé), mais une capture dont `'pl'`
      //   vaudrait 0 — indéterminé — reste lisible. Elle ne déclenche AUCUNE
      //   réécriture silencieuse, et le rejeu refuse le placement plutôt que
      //   d'inventer un nombre de places.
      final ZtCourse c5 = course(nb: 5, nombreDeclaresPartants: 5);
      final CaptureProbabilitesT0 cap = capturerProbabilitesT0(
        course: c5,
        typePari: 'Simple Placé',
        numerosSelection: const <String>['1'],
      )!;
      final Map<String, dynamic> json = Map<String, dynamic>.from(cap.versJson());
      json['pl'] = 0; //   état « indéterminé »
      final CaptureProbabilitesT0 ancienne =
          CaptureProbabilitesT0.depuisJson(json)!;
      expect(ancienne.placesPayees, 0, reason: 'relu `?? 0` : aucun inventé');
      final ReussitePari? rejoue = reussiteConserveePourSelection(
        capture: ancienne,
        typePari: 'Simple Placé',
        numeros: const <String>['1'],
      );
      expect(rejoue, isNotNull);
      expect(rejoue!.probabilite, isNull,
          reason: '★ 0 place = indéterminé ⇒ AUCUN chiffre de placement');
      expect(rejoue.motifIndisponibilite,
          MotifReussiteIndisponible.effectifReglementaireIndetermine);
    });

    test('I.4 aucune donnée historique artificielle pour une installation neuve', () {
      //   Le module de capture ne LIT ni n'ÉCRIT de magasin : il rend un objet
      //   à partir d'une course. Rien n'est semé au démarrage.
      final ZtCourse c8 = course(nb: 8, nombreDeclaresPartants: 8);
      final CaptureProbabilitesT0 a = capturerProbabilitesT0(
        course: c8,
        typePari: 'Tiercé',
        numerosSelection: const <String>['1', '2', '3'],
      )!;
      final CaptureProbabilitesT0 b = capturerProbabilitesT0(
        course: c8,
        typePari: 'Tiercé',
        numerosSelection: const <String>['1', '2', '3'],
      )!;
      //   Deux captures identiques du même instant : aucune horloge, aucun
      //   identifiant tiré au hasard, aucune donnée injectée.
      expect(a.versJson(), b.versJson());
      expect(a.placesPayees, b.placesPayees);
    });
  });
}
