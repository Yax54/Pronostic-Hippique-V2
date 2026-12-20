// ═══════════════════════════════════════════════════════════════════════════
//  AFFICHAGE UNIFIÉ DES PROBABILITÉS — §5 ET §7 : PREUVES PERMANENTES
//
//  Ce fichier prouve les DEUX modules purs livrés au commit d06dc3e :
//
//    · `lib/services/recherche/reussite_pari_complet.dart`
//        la probabilité de RÉUSSITE COMPLÈTE d'un pari, par type ;
//    · `lib/services/recherche/probabilites_par_cheval.dart`
//        `Victoire` et `Placement` calibrés, cheval par cheval.
//
//  ── MÉTHODE : DES LITTÉRAUX CALCULÉS HORS DU CODE TESTÉ ──────────────────
//
//  Les valeurs de référence de ce fichier ne sont PAS relues depuis le code
//  testé : elles ont été obtenues en imprimant une fois le résultat du module
//  sur la fixture `course()` (8 partants) puis RECOPIÉES ICI. Si le module
//  dérive, la comparaison échoue. Un test qui recopierait la sortie du module
//  ne prouverait rien ; ces littéraux, eux, sont une contre-épreuve.
//
//  ── CE QUI DOIT ÊTRE DÉMONTRÉ, EXIGENCE PAR EXIGENCE (§3 de la consigne) ──
//
//    ① correspondance exacte type → événement réellement calibré ;
//    ② probabilité de réussite complète du pari ;
//    ③ distinction réussite complète / réussite partielle ;
//    ④ distinction ordre / désordre ;
//    ⑤ distinction paiement / bénéfice net ;
//    ⑥ probabilité individuelle de victoire ;
//    ⑦ probabilité individuelle de placement réglementaire ;
//    ⑧ cohérence entre probabilités d'une même course ;
//    ⑨ Placement ≥ Victoire ;
//    ⑩ données absentes, incomplètes, non admissibles ;
//    ⑪ aucune valeur arbitraire, aucune calibration inventée ;
//    ⑫ aucune substitution silencieuse ;
//    ⑬ protections R-13.1 et D4 conservées.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/recherche/probabilites_pari_ia.dart'
    show placesPayeesPlaces, probabilitesPourPari, ProbabilitesPariIa;
import 'package:pronostic_hippique/services/recherche/probabilites_par_cheval.dart';
import 'package:pronostic_hippique/services/recherche/raccordement_seuils_d4.dart';
import 'package:pronostic_hippique/services/recherche/reussite_pari_complet.dart';
import 'package:pronostic_hippique/services/recherche/seuils_decisionnels_d4.dart';

const double kTol = 1e-12;

// ── LA FIXTURE, IDENTIQUE À CELLE DE `raccordement_seuils_d4_test.dart` ────
//
// Même course, mêmes cotes, mêmes musiques : c'est ce qui permet de comparer
// les littéraux ci-dessous aux constantes `kRefPSg` … `kRefPT3` déjà prouvées
// par le harnais du raccordement §8.4 → D4.
ZtCourse course({int nb = 8}) {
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
      ),
  ];
  return ZtCourse(
    numCourse: 1,
    anchor: 'R1C1',
    nom: 'PRIX DU RACCORDEMENT',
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
  );
}

TableCalibrationDecisionnelle _table() =>
    TableCalibrationDecisionnelle.livree();

ProbabilitesDecisionnelles _probas({int nb = 8}) =>
    probabilitesDecisionnelles(course: course(nb: nb), table: _table());

ProbabilitesDecisionnelles _probasVides(MotifIndisponibiliteDecision m) =>
    ProbabilitesDecisionnelles.indisponible(table: _table(), motif: m);

// ── LITTÉRAUX DE RÉFÉRENCE (calculés hors du code testé) ───────────────────

/// La distribution de victoire publiée par le producteur unique, sur la fixture
/// à 8 partants. Somme exactement 1 (vérifié au groupe C).
const Map<String, double> kDist = <String, double>{
  '1': 0.237711946209209,
  '2': 0.18595436182907174,
  '3': 0.1433589206992916,
  '4': 0.1128557231115252,
  '5': 0.0989417191076093,
  '6': 0.08234122246548213,
  '7': 0.07446544226167824,
  '8': 0.06437066431613286,
};

/// ★★ G.68 — LES PROBABILITÉS DE PLACEMENT **HARVILLE EXACTES** (non recalées).
///
/// `[MESURÉ]` Énumération exhaustive des 3 premières places sur `kDist` :
/// Σ = 3,0000000000000004 — l'identité de l'espérance du nombre de placés.
/// C'est CETTE table qui est publiée aux rangs autres que le premier, sous le
/// nom exact de la grandeur Harville.
const Map<String, double> kPlacementHarville = <String, double>{
  '1': 0.6200532115194274,
  '2': 0.5287680888168659,
  '3': 0.4355754608691824,
  '4': 0.3581163596933615,
  '5': 0.3198755862849929,
  '6': 0.27194449735903903,
  '7': 0.24834845155543725,
  '8': 0.21731834390169338,
};

/// ★★ G.68 — LA PROBABILITÉ DE PLACEMENT RECALÉE, **PUBLIÉE AU SEUL PREMIER**.
///
/// `[MESURÉ]` Le recalage `simple_place_gp` a été ajusté sur « le PREMIER
/// cheval IA est payé au Placé » et sur ce seul événement (g42, exact). Sa
/// valeur pour le cheval 1 est donc la seule valeur publiée comme calibrée ;
/// aux autres rangs, la calibration n'est pas démontrée ⇒ `null`.
///
/// ⚠️ Cette table ne contient plus qu'UNE entrée, et c'est le correctif :
///    l'étendre à tous les rangs cassait Σᵢ P(i placé) = K.
const Map<String, double> kPlacementCalibre = <String, double>{
  '1': 0.516860793674331,
};

/// Réussites COMPLÈTES disponibles, avec l'événement calibré employé.
const Map<String, double> kReussite = <String, double>{
  'Simple Gagnant': 0.23466593864002788,
  'Simple Placé': 0.516860793674331,
  'Couplé Gagnant': 0.09186195192662693,
  'Couplé Placé': 0.22081977939779732,
  'Tiercé': 0.05392718065520603,
  'Tiercé Désordre': 0.05392718065520603,
  'Trio': 0.05392718065520603,
};

/// Grandeurs PARTIELLES publiées, sous leur nom exact.
const double kPartielGP = 0.516860793674331;
const double kPartielTierceOrdre = 0.4727448530813689;
const double kPartielQuarte4 = 0.3659462180053047;

/// Tiercé sur une sélection ÉLARGIE à 4 chevaux (combinaison réelle jouée).
const double kReussiteTierce4 = 0.04871986655483521;

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('A — §5 : la distribution publiée est celle du producteur unique', () {
    test('A.1 — `distributionVictoire` porte EXACTEMENT les 8 valeurs', () {
      final ProbabilitesDecisionnelles p = _probas();
      expect(p.disponible, isTrue);
      expect(p.distributionVictoire.length, 8);
      for (final String n in kDist.keys) {
        expect(p.distributionVictoire[n], closeTo(kDist[n]!, kTol),
            reason: 'cheval $n : la distribution publiée a dérivé');
      }
    });

    test('A.2 — la distribution SOMME à 1 (c\'est une distribution)', () {
      final ProbabilitesDecisionnelles p = _probas();
      double somme = 0;
      for (final double v in p.distributionVictoire.values) {
        somme += v;
      }
      expect(somme, closeTo(1.0, 1e-9),
          reason: 'les probabilités de victoire forment une distribution');
    });

    test('A.3 — `distributionVictoire` est ADDITIVE : défaut vide, non '
        'renseignée par un constructeur qui ne la produit pas', () {
      //   Le constructeur historique, sans le champ, doit encore compiler et
      //   rendre une distribution VIDE — pas une distribution inventée.
      final ProbabilitesDecisionnelles p = ProbabilitesDecisionnelles(
        probabiliteSimpleGagnant: 0.2,
        probabiliteSimplePlace: 0.5,
        probabiliteCoupleGagnant: 0.05,
        probabiliteCouplePlace: 0.2,
        probabiliteTierce: 0.01,
        table: _table(),
        numeroGagnant: '1',
        numeroPlace: '1',
        coupleGagnant: const <String>['1', '2'],
        couplePlace: const <String>['1', '2'],
        tierce: const <String>['1', '2', '3'],
      );
      expect(p.distributionVictoire, isEmpty,
          reason: 'aucune distribution par défaut ne doit être fabriquée');
      expect(p.disponible, isTrue,
          reason: 'les cinq probabilités restent présentes');
    });

    test('A.4 — le producteur renseigne la distribution, il ne la laisse pas '
        'vide', () {
      //   CONTRE-ÉPREUVE : si `probabilitesDecisionnelles` oubliait de publier
      //   `distributionVictoire`, tout le §5 rendrait « Non disponible » et ce
      //   test tomberait.
      final ProbabilitesDecisionnelles p = _probas();
      expect(p.distributionVictoire, isNotEmpty);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('B — §5 : correspondance EXACTE type → événement calibré', () {
    test('B.1 — Simple Gagnant → simple_gagnant, valeur = référence §8.4', () {
      final ReussitePari r = reussiteCompleteDuPari(
          typePari: 'Simple Gagnant', probabilites: _probas());
      expect(r.disponible, isTrue);
      expect(r.evenementCalibre, 'simple_gagnant');
      expect(r.probabilite!, closeTo(kReussite['Simple Gagnant']!, kTol));
      expect(r.numeros, <String>['1'],
          reason: 'la sélection par défaut est celle que D4 a examinée');
    });

    test('B.2 — Simple Placé → simple_place_gp', () {
      final ReussitePari r = reussiteCompleteDuPari(
          typePari: 'Simple Placé', probabilites: _probas());
      expect(r.disponible, isTrue);
      expect(r.evenementCalibre, 'simple_place_gp');
      expect(r.probabilite!, closeTo(kReussite['Simple Placé']!, kTol));
    });

    test('B.3 — Couplé Gagnant → couple_gagnant', () {
      final ReussitePari r = reussiteCompleteDuPari(
          typePari: 'Couplé Gagnant', probabilites: _probas());
      expect(r.disponible, isTrue);
      expect(r.evenementCalibre, 'couple_gagnant');
      expect(r.probabilite!, closeTo(kReussite['Couplé Gagnant']!, kTol));
      expect(r.numeros, <String>['1', '2']);
    });

    test('B.4 — Couplé Placé → couple_place', () {
      final ReussitePari r = reussiteCompleteDuPari(
          typePari: 'Couplé Placé', probabilites: _probas());
      expect(r.disponible, isTrue);
      expect(r.evenementCalibre, 'couple_place');
      expect(r.probabilite!, closeTo(kReussite['Couplé Placé']!, kTol));
    });

    test('B.5 — Tiercé, Tiercé Désordre et Trio → trio_reel', () {
      for (final String tp in <String>['Tiercé', 'Tiercé Désordre', 'Trio']) {
        final ReussitePari r =
            reussiteCompleteDuPari(typePari: tp, probabilites: _probas());
        expect(r.disponible, isTrue, reason: '$tp doit être disponible');
        expect(r.evenementCalibre, 'trio_reel',
            reason: '$tp : l\'événement complet est « les 3 dans les 3 »');
        expect(r.probabilite!, closeTo(kReussite['Tiercé']!, kTol),
            reason: '$tp : valeur de référence');
      }
    });

    test('B.6 — `trio_reel` a désormais un CONSOMMATEUR : c\'était 0 avant ce '
        'jalon', () {
      //   CONTRE-ÉPREUVE de non-vacuité : si le mapping Tiercé → trio_reel
      //   disparaissait, la valeur changerait ou l'événement serait nul.
      final ReussitePari r = reussiteCompleteDuPari(
          typePari: 'Tiercé', probabilites: _probas());
      expect(r.evenementCalibre, isNotNull);
      expect(r.evenementCalibre, 'trio_reel');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('C — §5 : « Non disponible » plutôt qu\'un chiffre inventé', () {
    test('C.1 — Gagnant+Placé : aucune calibration d\'événement COMPLET → '
        'Non disponible + motif nommé', () {
      final ReussitePari r = reussiteCompleteDuPari(
          typePari: 'Gagnant+Placé', probabilites: _probas());
      expect(r.disponible, isFalse);
      expect(r.probabilite, isNull,
          reason: 'jamais 0,0 : null signifie « non disponible »');
      expect(r.motifIndisponibilite,
          MotifReussiteIndisponible.evenementNonCalibre);
    });

    test('C.2 — Gagnant+Placé : la grandeur PARTIELLE est publiée sous son '
        'nom exact (paiement Placé uniquement)', () {
      final ReussitePari r = reussiteCompleteDuPari(
          typePari: 'Gagnant+Placé', probabilites: _probas());
      expect(r.aUneGrandeurPartielle, isTrue);
      expect(r.probabilitePartielle!, closeTo(kPartielGP, kTol));
      expect(r.libelleGrandeurPartielle, contains('Placé'));
      expect(r.libelleGrandeurPartielle, contains('uniquement'),
          reason: 'le libellé dit que c\'est UNE composante, pas le pari');
      expect(r.probabilitePartielle, isNot(equals(r.probabilite)),
          reason: 'la partielle ne prend JAMAIS la place de la complète');
    });

    test('C.3 — Tiercé Ordre : l\'ordre exact est un SOUS-événement strict de '
        'trio_reel → Non disponible + partielle tierce_critere', () {
      final ReussitePari r = reussiteCompleteDuPari(
          typePari: 'Tiercé Ordre', probabilites: _probas());
      expect(r.disponible, isFalse);
      expect(r.evenementCalibre, isNull,
          reason: 'on n\'applique pas le recalage d\'un autre événement');
      expect(r.motifIndisponibilite,
          MotifReussiteIndisponible.evenementNonCalibre);
      expect(r.probabilitePartielle!, closeTo(kPartielTierceOrdre, kTol));
      expect(r.libelleGrandeurPartielle, contains('tierce_critere'));
    });

    test('C.4 — Quarté+ : l\'événement complet n\'est pas calibré → Non '
        'disponible + partielle quarte_plus_critere', () {
      final ReussitePari r = reussiteCompleteDuPari(
          typePari: 'Quarté+',
          probabilites: _probas(),
          numeros: const <String>['1', '2', '3', '4']);
      expect(r.disponible, isFalse);
      expect(r.motifIndisponibilite,
          MotifReussiteIndisponible.evenementNonCalibre);
      expect(r.probabilitePartielle!, closeTo(kPartielQuarte4, kTol));
      expect(r.libelleGrandeurPartielle, contains('au moins 3 des 4'));
    });

    test('C.5 — Quinté+ : AUCUNE calibration n\'existe → Non disponible, et '
        'AUCUNE partielle', () {
      final ReussitePari r = reussiteCompleteDuPari(
          typePari: 'Quinté+',
          probabilites: _probas(),
          numeros: const <String>['1', '2', '3', '4', '5']);
      expect(r.disponible, isFalse);
      expect(r.motifIndisponibilite,
          MotifReussiteIndisponible.evenementNonCalibre);
      expect(r.probabilitePartielle, isNull,
          reason: 'aucune grandeur partielle validée n\'existe pour le Quinté+');
      expect(r.aUneGrandeurPartielle, isFalse);
    });

    test('C.6 — la probabilité complète et la partielle ne sont JAMAIS '
        'confondues : aucune substitution silencieuse', () {
      //   Pour les trois types à partielle, `probabilite` reste NULL.
      for (final String tp in <String>['Gagnant+Placé', 'Tiercé Ordre']) {
        final ReussitePari r =
            reussiteCompleteDuPari(typePari: tp, probabilites: _probas());
        expect(r.probabilite, isNull);
        expect(r.aUneGrandeurPartielle, isTrue);
        expect(r.disponible, isFalse);
      }
    });

    test('C.7 — le littéral affiché est exactement « Non disponible »', () {
      expect(kReussiteNonDisponible, 'Non disponible');
    });

    test('C.8 — chaque motif d\'indisponibilité porte un libellé NON VIDE', () {
      for (final MotifReussiteIndisponible m
          in MotifReussiteIndisponible.values) {
        expect(libelleMotifReussiteIndisponible(m).trim(), isNotEmpty,
            reason: 'un motif n\'est jamais un vide');
      }
    });

    test('C.9 — la définition de l\'événement est TOUJOURS renseignée, même '
        'indisponible', () {
      for (final String tp in <String>[
        'Simple Gagnant', 'Simple Placé', 'Gagnant+Placé', 'Couplé Gagnant',
        'Couplé Placé', 'Tiercé', 'Tiercé Ordre', 'Quarté+', 'Quinté+',
      ]) {
        final ReussitePari r =
            reussiteCompleteDuPari(typePari: tp, probabilites: _probas());
        expect(r.definitionEvenement.trim(), isNotEmpty, reason: tp);
      }
    });

    test('C.10 — la définition du Gagnant+Placé dit « les deux composantes », '
        'pas « le Placé »', () {
      expect(definitionEvenementPourType('Gagnant+Placé'),
          contains('deux composantes'));
    });

    test('C.11 — la définition du Tiercé Ordre dit « ordre exact », celle du '
        'Tiercé désordre dit « n\'importe quel ordre »', () {
      expect(definitionEvenementPourType('Tiercé Ordre'),
          contains('ordre exact'));
      expect(definitionEvenementPourType('Tiercé Désordre'),
          contains("n'importe quel ordre"));
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('D — §5 : ordre / désordre et sélection effective', () {
    test('D.1 — Tiercé Ordre et Tiercé Désordre NE rendent PAS la même chose', () {
      final ReussitePari ordre = reussiteCompleteDuPari(
          typePari: 'Tiercé Ordre', probabilites: _probas());
      final ReussitePari desordre = reussiteCompleteDuPari(
          typePari: 'Tiercé Désordre', probabilites: _probas());
      expect(ordre.disponible, isFalse);
      expect(desordre.disponible, isTrue);
      expect(desordre.probabilite!, greaterThan(0));
    });

    test('D.2 — une sélection ÉLARGIE change la valeur : le Tiercé sur 4 '
        'chevaux vaut sa propre combinaison, pas celle des 3 premiers', () {
      final ReussitePari r = reussiteCompleteDuPari(
          typePari: 'Tiercé',
          probabilites: _probas(),
          numeros: const <String>['1', '2', '3', '4']);
      expect(r.disponible, isTrue);
      expect(r.probabilite!, closeTo(kReussiteTierce4, kTol));
      expect(r.probabilite!,
          isNot(closeTo(kReussite['Tiercé']!, 1e-9)),
          reason: 'une sélection élargie ne rend pas la valeur du trio initial');
      expect(r.numeros, <String>['1', '2', '3', '4']);
    });

    test('D.3 — un numéro ABSENT de la distribution ne reçoit aucune '
        'probabilité inventée', () {
      final ReussitePari r = reussiteCompleteDuPari(
          typePari: 'Simple Gagnant',
          probabilites: _probas(),
          numeros: const <String>['99']);
      expect(r.disponible, isFalse);
      expect(r.motifIndisponibilite,
          MotifReussiteIndisponible.selectionInexploitable);
      expect(r.probabilite, isNull);
    });

    test('D.4 — une sélection TROP COURTE pour le type → sélection '
        'inexploitable', () {
      final ReussitePari r = reussiteCompleteDuPari(
          typePari: 'Couplé Gagnant',
          probabilites: _probas(),
          numeros: const <String>['1']);
      expect(r.disponible, isFalse);
      expect(r.motifIndisponibilite,
          MotifReussiteIndisponible.selectionInexploitable);
    });

    test('D.5 — un type HORS §9 → typeNonCouvert', () {
      final ReussitePari r = reussiteCompleteDuPari(
          typePari: 'Pari combiné', probabilites: _probas());
      expect(r.disponible, isFalse);
      expect(r.motifIndisponibilite, MotifReussiteIndisponible.typeNonCouvert);
    });

    test('D.6 — distribution indisponible → motif distributionIndisponible, '
        'jamais un chiffre', () {
      final ReussitePari r = reussiteCompleteDuPari(
          typePari: 'Simple Gagnant',
          probabilites:
              _probasVides(MotifIndisponibiliteDecision.effectifInsuffisant));
      expect(r.disponible, isFalse);
      expect(r.probabilite, isNull);
      expect(r.motifIndisponibilite,
          MotifReussiteIndisponible.distributionIndisponible);
    });

    test('D.7 — la table de lecture des motifs D4 ne rend jamais un vide', () {
      for (final MotifIndisponibiliteDecision m
          in MotifIndisponibiliteDecision.values) {
        expect(libelleMotifDistribution(m)!.trim(), isNotEmpty);
      }
      expect(libelleMotifDistribution(null), isNull);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('E — §7 : Victoire et Placement, cheval par cheval', () {
    test('E.1 — `Victoire` est la distribution du producteur, recopiée telle '
        'quelle (jamais recalculée)', () {
      final DistributionParCheval d =
          probabilitesParCheval(probabilites: _probas());
      expect(d.estDisponible, isTrue);
      expect(d.parNumero.length, 8);
      for (final String n in kDist.keys) {
        expect(d.victoireDe(n), closeTo(kDist[n]!, kTol), reason: 'cheval $n');
      }
    });

    test('E.2 — `Placement` calibré vaut la valeur de référence recalée — AU SEUL '
        'PREMIER RANG, domaine démontré de `simple_place_gp`', () {
      //   ★★ G.68 — ANOMALIE 5. Le recalage a été ajusté sur « le 1er IA est
      //   payé au Placé » (g42, exact). La référence `kPlacementCalibre` ne
      //   porte donc plus qu'UNE entrée : le cheval 1.
      final DistributionParCheval d =
          probabilitesParCheval(probabilites: _probas());
      for (final String n in kPlacementCalibre.keys) {
        expect(d.placementDe(n), closeTo(kPlacementCalibre[n]!, kTol),
            reason: 'cheval $n : le placement calibré a dérivé');
      }
      //   ⚠️ Aux autres rangs, la calibration N'EST PAS publiée : `null`, et
      //   le motif est nommé. Aucun pourcentage présenté comme calibré.
      expect(d.placementDe('2'), isNull,
          reason: '★ la calibration n\'est pas démontrée au rang 2');
      expect(d.motifPlacementNonCalibre, isNotNull);
      expect(d.motifPlacementNonCalibre!.trim(), isNotEmpty);
      //   ★ La grandeur Harville EXACTE, elle, reste publiée partout, sous son
      //   propre nom — et c'est elle qui satisfait Σ = K.
      for (final String n in kPlacementHarville.keys) {
        expect(d.placementHarvilleDe(n), closeTo(kPlacementHarville[n]!, kTol),
            reason: 'cheval $n : la Harville exacte a dérivé');
      }
    });

    test('E.3 — `Placement` n\'est PAS recopié de `Victoire`', () {
      //   ★★ G.68 — la distinction porte désormais sur la grandeur publiée à
      //   CHAQUE rang : la Harville exacte (tous rangs) et la calibrée (1er).
      final DistributionParCheval d =
          probabilitesParCheval(probabilites: _probas());
      for (final String n in kDist.keys) {
        final double h = d.placementHarvilleDe(n)!;
        expect(h, isNot(closeTo(d.victoireDe(n)!, 1e-6)),
            reason: 'cheval $n : Harville exacte ≠ victoire');
      }
      //   Le premier, calibré : distinct de la victoire aussi.
      expect(d.placementDe('1')!, isNot(closeTo(d.victoireDe('1')!, 1e-6)));
    });

    test('E.4 — ORDRE DÉTERMINISTE : tri décroissant de victoire, numéro en '
        'départage des égalités', () {
      final DistributionParCheval d =
          probabilitesParCheval(probabilites: _probas());
      expect(d.ordre, <String>['1', '2', '3', '4', '5', '6', '7', '8']);
      for (int i = 1; i < d.ordre.length; i++) {
        expect(d.victoireDe(d.ordre[i - 1])!,
            greaterThanOrEqualTo(d.victoireDe(d.ordre[i])!));
      }
    });

    test('E.5 — les places rémunérées viennent de la règle de l\'opérateur, '
        'écrite UNE SEULE FOIS', () {
      final DistributionParCheval d8 =
          probabilitesParCheval(probabilites: _probas());
      expect(d8.placesPayees, 3, reason: '8 partants ⇒ 3 places');
      expect(d8.placesPayees, placesPayeesPlaces(8));

      //   Délégation : la fonction d'affichage ne réécrit pas la règle.
      for (final int n in <int>[3, 4, 5, 6, 7, 8, 9, 12, 16, 20]) {
        expect(placesRemunereesPour(n), placesPayeesPlaces(n), reason: '$n');
      }
      expect(placesRemunereesPour(7), 2, reason: '7 partants ⇒ 2 places');
      expect(placesRemunereesPour(8), 3);
    });

    test('E.6 — distribution indisponible : distribution VIDE et motif nommé, '
        'aucun pourcentage', () {
      final DistributionParCheval d = probabilitesParCheval(
          probabilites:
              _probasVides(MotifIndisponibiliteDecision.champVide));
      expect(d.estDisponible, isFalse);
      expect(d.parNumero, isEmpty);
      expect(d.victoireDe('1'), isNull);
      expect(d.placementDe('1'), isNull);
      expect(d.motifIndisponibilite, isNotNull);
      expect(d.motifIndisponibilite!.trim(), isNotEmpty);
    });

    test('E.7 — un numéro inconnu ne reçoit AUCUNE valeur', () {
      final DistributionParCheval d =
          probabilitesParCheval(probabilites: _probas());
      expect(d.victoireDe('99'), isNull);
      expect(d.placementDe('99'), isNull);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('F — §11 : cohérence mathématique, témoins permanents', () {
    test('F.1 — TÉMOIN : Placement ≥ Victoire pour CHAQUE cheval', () {
      //   ★★ G.68 — ANOMALIE 5 : l'emboîtement porte sur la grandeur PUBLIÉE
      //   à chaque rang — la Harville exacte pour tous, la calibrée pour le
      //   premier. Le témoin n'est pas affaibli : il est PLUS exigeant, car
      //   il vérifie l'emboîtement sur les DEUX grandeurs distinctes.
      final DistributionParCheval d =
          probabilitesParCheval(probabilites: _probas());
      expect(d.coherenceRespectee, isTrue,
          reason: 'les événements sont emboîtés : être premier implique '
              'être dans les places rémunérées');
      for (final String n in d.ordre) {
        expect(d.placementHarvilleDe(n)!, greaterThanOrEqualTo(d.victoireDe(n)!),
            reason: 'cheval $n : Harville exacte < Victoire serait une incohérence');
        final double? calibre = d.placementDe(n);
        if (calibre != null) {
          expect(calibre, greaterThanOrEqualTo(d.victoireDe(n)!),
              reason: 'cheval $n : placement CALIBRÉ < Victoire');
        }
      }
      expect(d.ecartMinimalPlacementVictoire, isNotNull);
      //   Le premier rang est calibré : son écart est strictement positif.
      expect(d.placementDe('1')! - d.victoireDe('1')!, greaterThan(0));
    });

    test('F.2 — TÉMOIN : le même emboîtement tient sur 7 partants (2 places) '
        'et sur 12 partants (3 places)', () {
      for (final int nb in <int>[7, 12]) {
        //   ★★ G.67 — ANOMALIE 4 : L'EFFECTIF RÉGLEMENTAIRE EST NOMMÉ.
        //   Ce témoin appelait `probabilitesParCheval` SANS inscrits et
        //   comptait sur la longueur de la distribution pour fixer les places.
        //   C'était exactement l'assimilation corrigée : avec 7 chevaux
        //   analysés et des inscrits INCONNUS, la doctrine ARB-57.7 refuse le
        //   verdict de placement (moins de 8 analysés ⇒ 2 ou 3 places, donc
        //   indéterminé). Ici l'effectif EST connu — on le dit. Le témoin porte
        //   sur l'emboîtement, et il l'éprouve désormais sur une course dont
        //   l'effectif réglementaire est établi.
        final DistributionParCheval d = probabilitesParCheval(
            probabilites: _probas(nb: nb), nbInscrits: nb);
        expect(d.estDisponible, isTrue, reason: '$nb partants');
        expect(d.coherenceRespectee, isTrue, reason: '$nb partants');
        expect(d.placesPayees, placesPayeesPlaces(nb), reason: '$nb partants');
        for (final String n in d.ordre) {
          //   ★★ G.68 — la grandeur publiée à chaque rang est la Harville
          //   exacte ; le placement calibré n'existe qu'au premier.
          expect(d.placementHarvilleDe(n)!, greaterThanOrEqualTo(d.victoireDe(n)!),
              reason: '$nb partants, cheval $n');
          final double? calibre = d.placementDe(n);
          if (calibre != null) {
            expect(calibre, greaterThanOrEqualTo(d.victoireDe(n)!),
                reason: '$nb partants, cheval $n (calibré)');
          }
        }
      }
    });

    test('F.3 — TÉMOIN : un score plus élevé donne une victoire au moins '
        'aussi élevée (monotonie du Softmax, même course)', () {
      final ZtCourse c = course();
      final DistributionParCheval d = probabilitesParCheval(
          probabilites: probabilitesDecisionnelles(course: c, table: _table()));
      //   Les scores IA de la fixture décroissent strictement avec le numéro.
      final List<ZtPartant> tries = c.partants.toList()
        ..sort((ZtPartant a, ZtPartant b) => b.scoreIA.compareTo(a.scoreIA));
      for (int i = 1; i < tries.length; i++) {
        final String precedent = tries[i - 1].numero;
        final String courant = tries[i].numero;
        expect(d.victoireDe(precedent)!,
            greaterThanOrEqualTo(d.victoireDe(courant)!),
            reason: 'score $precedent > score $courant doit donner '
                'une victoire au moins aussi élevée');
      }
    });

    test('F.4 — TÉMOIN : la somme des victoires vaut 1 et chaque valeur est '
        'dans ]0,1[', () {
      final DistributionParCheval d =
          probabilitesParCheval(probabilites: _probas());
      double somme = 0;
      for (final String n in d.ordre) {
        final double v = d.victoireDe(n)!;
        expect(v, greaterThan(0));
        expect(v, lessThan(1));
        somme += v;
      }
      expect(somme, closeTo(1.0, 1e-9));
    });

    test('F.5 — TÉMOIN : AVANT recalage, Σ H_SP vaut EXACTEMENT K = 3 '
        '(identité de l\'espérance du nombre de placés)', () {
      //   ⚠️ CE TÉMOIN PORTE SUR LA GRANDEUR BRUTE, PAS SUR LA GRANDEUR
      //   AFFICHÉE. `[MESURÉ]` La somme des H_SP bruts vaut 2,9999999999999987
      //   pour 8 partants (K = 3) : c'est une identité — l'espérance du nombre
      //   de chevaux dans les K premiers vaut exactement K.
      final ProbabilitesDecisionnelles p = _probas();
      double somme = 0;
      for (final String n in p.distributionVictoire.keys.toList()..sort()) {
        final ProbabilitesPariIa brut = probabilitesPourPari(
          typePari: 'Simple Placé',
          numeros: <String>[n],
          probabilitesVictoireBrutes: p.distributionVictoire,
          nbPartants: 8,
        );
        somme += brut.probabiliteReussitePari;
      }
      expect(somme, closeTo(3.0, 1e-9));
    });

    test('F.5bis — TÉMOIN CONSERVÉ : AVEC le recalage appliqué à tous les rangs, '
        'Σ Placement valait 2,9649831107327813 et NON 3', () {
      //   ⚠️ CE TÉMOIN EST CONSERVÉ COMME PREUVE SCIENTIFIQUE DU PROBLÈME
      //   INITIAL (consigne §2.4 : « Ne pas supprimer le témoin de
      //   l'incohérence sous prétexte de corriger celle-ci »).
      //
      //   `[MESURÉ]` Dans un modèle où exactement K chevaux occupent les K
      //   premières places, la linéarité de l'espérance impose
      //   Σᵢ P(i placé) = K — sans hypothèse d'indépendance. En appliquant la
      //   MÊME sigmoïde à chaque marge, on obtient 2,9649831107327813 pour
      //   K = 3 : les probabilités recalées individuellement ne sont plus
      //   collectivement cohérentes avec ce modèle.
      //
      //   ★★ G.68 — le calcul est REFORMULÉ à l'identique mais appliqué
      //   explicitement à la grandeur qui était publiée : la somme des
      //   placements recalés, recalculée ici par le module du §9 et le même
      //   `appliquerRecalage`, hors du chemin de publication.
      final ProbabilitesDecisionnelles p = _probas();
      final Map<String, double> dist = p.distributionVictoire;
      final List<String> ordre = dist.keys.toList()
        ..sort((String a, String b) {
          final int c = dist[b]!.compareTo(dist[a]!);
          return c != 0 ? c : a.compareTo(b);
        });
      double somme = 0;
      for (final String n in ordre) {
        final ProbabilitesPariIa brut = probabilitesPourPari(
          typePari: 'Simple Placé',
          numeros: <String>[n],
          probabilitesVictoireBrutes: dist,
          nbPartants: 8,
          placesReglementaires: 3,
        );
        somme += appliquerRecalage(
            p.table, 'simple_place_gp', brut.probabiliteReussitePari)!;
      }
      expect(somme, closeTo(2.9649831107327813, 1e-12),
          reason: 'le fait mesuré du défaut est FIGÉ, à l\'identique');
      expect(somme, isNot(closeTo(3.0, 1e-6)),
          reason: 'témoin : la calibration marginale ne conserve pas la somme');
    });

    test('F.5ter — ★★ G.68 : CE QUI EST PUBLIÉ satisfait Σ = K sur la grandeur '
        'Harville exacte, et ne présente PLUS la somme incohérente', () {
      //   ★ C'est la contre-épreuve du correctif : le comportement incohérent
      //   n'est plus publié comme un ensemble de probabilités individuelles
      //   calibrées valides.
      final DistributionParCheval d =
          probabilitesParCheval(probabilites: _probas());

      //   ── ① La somme des HARVILLE EXACTES vaut K = 3 ────────────────────
      final double? sommeHarville = d.sommePlacementHarville;
      expect(sommeHarville, isNotNull);
      expect(sommeHarville!, closeTo(3.0, 1e-9),
          reason: '★ identité de l\'espérance : Σ P(i dans les K premiers) = K');

      //   ── ② La somme des placements CALIBRÉS n'est plus celle de tout le
      //   champ : un seul rang est calibré.
      int nbCalibres = 0;
      for (final String n in d.ordre) {
        if (d.placementDe(n) != null) nbCalibres++;
      }
      expect(nbCalibres, 1,
          reason: '★ seul le 1er IA est calibré — les autres rangs : null');
      expect(d.sommePlacementCalibre, closeTo(kPlacementCalibre['1']!, kTol));
      expect(d.sommePlacementCalibre, isNot(closeTo(2.9649831107327813, 1e-6)),
          reason: '★ la somme incohérente de F.5bis n\'est PLUS publiée');

      //   ── ③ Aucune grandeur publiée n'est hors de ]0 ; 1[ ───────────────
      for (final String n in d.ordre) {
        final double h = d.placementHarvilleDe(n)!;
        expect(h, greaterThan(0.0));
        expect(h, lessThan(1.0));
        final double? c = d.placementDe(n);
        if (c != null) {
          expect(c, greaterThan(0.0));
          expect(c, lessThan(1.0));
        }
      }
    });

    test('F.6 — la réussite d\'un Couplé Gagnant est ≤ celle du Couplé Placé '
        '(emboîtement des événements)', () {
      final ProbabilitesDecisionnelles p = _probas();
      final ReussitePari cg =
          reussiteCompleteDuPari(typePari: 'Couplé Gagnant', probabilites: p);
      final ReussitePari cp =
          reussiteCompleteDuPari(typePari: 'Couplé Placé', probabilites: p);
      expect(cg.disponible, isTrue);
      expect(cp.disponible, isTrue);
      expect(cg.probabilite!, lessThan(cp.probabilite!));
    });

    test('F.7 — la réussite d\'un Tiercé (3 dans les 3) est ≤ celle du '
        'Couplé Gagnant (2 dans les 2)', () {
      final ProbabilitesDecisionnelles p = _probas();
      final ReussitePari t3 =
          reussiteCompleteDuPari(typePari: 'Tiercé', probabilites: p);
      final ReussitePari cg =
          reussiteCompleteDuPari(typePari: 'Couplé Gagnant', probabilites: p);
      expect(t3.probabilite!, lessThan(cg.probabilite!));
    });

    test('F.8 — la réussite d\'un Simple Gagnant est ≤ son Placement', () {
      final ProbabilitesDecisionnelles p = _probas();
      final ReussitePari sg =
          reussiteCompleteDuPari(typePari: 'Simple Gagnant', probabilites: p);
      final DistributionParCheval d = probabilitesParCheval(probabilites: p);
      expect(sg.probabilite!, lessThan(d.placementDe('1')!));
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('G — §3 : aucune calibration inventée, aucune nouvelle formule', () {
    test('G.1 — les DEUX modules n\'importent ni `recalibration_dynamique.dart` '
        'ni `calibration_probabilites.dart` (R-13.1)', () {
      for (final String chemin in <String>[
        'lib/services/recherche/reussite_pari_complet.dart',
        'lib/services/recherche/probabilites_par_cheval.dart',
      ]) {
        final String src = File(chemin).readAsStringSync();
        final String sansCommentaires = src
            .split('\n')
            .where((String l) => !l.trimLeft().startsWith('//'))
            .join('\n');
        expect(sansCommentaires.contains('recalibration_dynamique.dart'), isFalse,
            reason: '$chemin ne doit pas importer la recalibration dynamique');
        expect(sansCommentaires.contains('calibration_probabilites.dart'),
            isFalse,
            reason: '$chemin ne doit pas importer la calibration brute');
      }
    });

    test('G.2 — les deux modules ne lisent AUCUNE horloge et n\'écrivent rien', () {
      for (final String chemin in <String>[
        'lib/services/recherche/reussite_pari_complet.dart',
        'lib/services/recherche/probabilites_par_cheval.dart',
      ]) {
        final String src = File(chemin).readAsStringSync();
        final String sansCommentaires = src
            .split('\n')
            .where((String l) => !l.trimLeft().startsWith('//'))
            .join('\n');
        for (final String interdit in <String>[
          'DateTime.now(',
          'Stopwatch(',
          'Random(',
          'SharedPreferences',
          'dart:io',
          'dart:async',
        ]) {
          expect(sansCommentaires.contains(interdit), isFalse,
              reason: '$chemin : « $interdit » est interdit (module pur)');
        }
      }
    });

    test('G.3 — aucun écran ni widget n\'importe les deux modules en direct '
        'sans passer par un composant commun', () {
      //   ⚠️ CE TEST EST UN GARDE DE COHÉRENCE, PAS UNE INTERDICTION :
      //   il vérifie que le raccordement se fait par UN composant commun.
      //   Il échouerait si deux écrans se mettaient à appeler les modules
      //   chacun de leur côté — ce que le §4 interdit.
      final List<String> importateurs = <String>[];
      for (final FileSystemEntity e in Directory('lib').listSync(recursive: true)) {
        if (e is! File || !e.path.endsWith('.dart')) continue;
        final String src = e.readAsStringSync();
        if (src.contains('recherche/reussite_pari_complet.dart') ||
            src.contains('recherche/probabilites_par_cheval.dart')) {
          importateurs.add(e.path);
        }
      }
      expect(importateurs.length, lessThanOrEqualTo(2),
          reason: 'au plus un composant commun + un module, sinon la '
              'cohérence des libellés n\'est plus garantie : $importateurs');
    });

    test('G.4 — NON-VACUITÉ : les tests ci-dessus ne passent pas sur un fichier '
        'vide (témoin de détection)', () {
      //   Le témoin : un module qui importerait la calibration serait DÉTECTÉ.
      const String faux = "import 'recalibration_dynamique.dart';";
      final String sansCommentaires = faux
          .split('\n')
          .where((String l) => !l.trimLeft().startsWith('//'))
          .join('\n');
      expect(sansCommentaires.contains('recalibration_dynamique.dart'), isTrue,
          reason: 'la garde G.1 doit savoir détecter une violation');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  group('H — §11 : aucune espérance de rendement, aucun bénéfice net', () {
    test('H.1 — `ReussitePari` ne porte AUCUNE espérance ni aucun dividende', () {
      final ReussitePari r = reussiteCompleteDuPari(
          typePari: 'Simple Gagnant', probabilites: _probas());
      //   L'API du §5 est une probabilité d'ÉVÉNEMENT, pas une espérance.
      expect(r.disponible, isTrue);
      expect(r.toString().toLowerCase().contains('esperance'), isFalse);
      expect(r.toString().toLowerCase().contains('dividende'), isFalse);
    });

    test('H.2 — les définitions ne mentionnent ni bénéfice ni rendement', () {
      for (final String tp in <String>[
        'Simple Gagnant', 'Simple Placé', 'Gagnant+Placé', 'Couplé Gagnant',
        'Couplé Placé', 'Tiercé', 'Tiercé Ordre', 'Quarté+', 'Quinté+',
      ]) {
        final String d = definitionEvenementPourType(tp).toLowerCase();
        expect(d.contains('bénéfice'), isFalse, reason: tp);
        expect(d.contains('rendement'), isFalse, reason: tp);
        expect(d.contains('espérance'), isFalse, reason: tp);
      }
    });
  });
}
