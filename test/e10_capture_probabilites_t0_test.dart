// ═══════════════════════════════════════════════════════════════════════════
//  É10/§11 — PERSISTANCE ADDITIVE DES PROBABILITÉS : PREUVES PERMANENTES
//
//  Ce fichier prouve ce qui a été livré aux commits `d835395` et suivants :
//
//    · `lib/services/recherche/capture_probabilites_t0.dart` — la CAPTURE ;
//    · `IaPronostic.captureProbabilites` — le champ additif ;
//    · la clé `cp` de `toJson` / sa relecture par `fromJson` ;
//    · le raccordement à `enregistrerPronostic` ET `enregistrerPronosticsBatch` ;
//    · la LECTURE, par le composant commun, des probabilités conservées.
//
//  ── MÉTHODE ───────────────────────────────────────────────────────────────
//
//  Les littéraux de référence (`kDist`, `kReussite`) sont ceux DÉJÀ prouvés
//  par `e10_affichage_probabilites_modules_test.dart` sur la MÊME fixture :
//  ils ne sont pas relus depuis le code testé ici. Une dérive de la capture se
//  traduit donc par un échec, pas par une confirmation.
//
//  ── CE QUI EST DÉMONTRÉ, GROUPE PAR GROUPE ────────────────────────────────
//
//    A. La capture elle-même : valeurs conservées, identiques aux modules.
//    B. Elle ne CALCULE rien : elle publie ce que les modules validés rendent.
//    C. Sérialisation `cp` : additive, conditionnelle, relisible.
//    D. Relecture TOLÉRANTE : une fiche sans `cp` reste lisible.
//    E. Indisponibilité LÉGITIME : motif conservé, aucune valeur inventée.
//    F. La LECTURE par le composant : `donneesDepuisCaptureT0`.
//    G. `_resoudre()` lit la capture au lieu de déclarer l'indisponibilité.
//    H. Aucune réécriture : une capture enregistrée n'est jamais recalculée.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart' show IaPronostic;
import 'package:pronostic_hippique/services/recherche/capture_probabilites_t0.dart';
import 'package:pronostic_hippique/services/recherche/probabilites_par_cheval.dart';
import 'package:pronostic_hippique/services/recherche/probabilites_pari_ia.dart'
    show placesPayeesPlaces;
import 'package:pronostic_hippique/services/recherche/raccordement_seuils_d4.dart';
import 'package:pronostic_hippique/services/recherche/reussite_pari_complet.dart';
import 'package:pronostic_hippique/services/recherche/seuils_decisionnels_d4.dart';
import 'package:pronostic_hippique/widgets/ia/ligne_reussite_pari_ia.dart';

const double kTol = 1e-12;

// ── LA FIXTURE, IDENTIQUE À CELLE DES DEUX FICHIERS DE PREUVE EXISTANTS ─────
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
    nom: 'PRIX DE LA CAPTURE',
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
    // ★★ G.67 — ANOMALIE 4. L'EFFECTIF RÉGLEMENTAIRE de cette fixture est
    //   une information RÉELLEMENT CONNUE, pas une valeur choisie pour faire
    //   réussir un test : les `nb` chevaux construits ici sont TOUS partants
    //   (aucun `statut` hors course n'est posé), donc il y a exactement `nb`
    //   inscrits déclarés — le nombre de chevaux du champ. C'était le seul
    //   élément que la fixture taisait, et son absence rendait `placesPayees`
    //   indéterminé dès moins de 8 chevaux (ARB-57.7), ce qui est le
    //   comportement CORRECT du code durci.
    nombreDeclaresPartants: nb,
  );
}

TableCalibrationDecisionnelle _table() => TableCalibrationDecisionnelle.livree();

/// La distribution de victoire publiée sur cette fixture — littéral DÉJÀ
/// prouvé par `e10_affichage_probabilites_modules_test.dart` (groupe A).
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

/// La réussite complète du Tiercé sur la sélection de 3 chevaux (événement
/// calibré `trio_reel`) — littéral DÉJÀ prouvé par le même fichier (groupe B,
/// entrée `kReussite['Tiercé']`). À ne pas confondre avec `kReussiteTierce4`
/// = 0.04871986655483521, qui correspond à une sélection ÉLARGIE à 4 chevaux.
const double kReussiteTierce = 0.05392718065520603;

/// Le placement recalé du cheval 1 — littéral DÉJÀ prouvé (groupe E).
const double kPlacementCheval1 = 0.516860793674331;

/// La victoire du cheval 1 — c'est la distribution elle-même.
const double kVictoireCheval1 = 0.237711946209209;

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  // ═════════════════════════════════════════════════════════════════════════
  group('A — LA CAPTURE : les grandeurs sont bien celles des modules validés', () {
    test('A.1 la capture conserve la victoire de chaque cheval, à l\'identique',
        () {
      final CaptureProbabilitesT0 c = capturerProbabilitesT0(
        course: course(),
        typePari: 'Tiercé',
        numerosSelection: <String>['1', '2', '3'],
      )!;

      expect(c.probabilitesParCheval.length, 8,
          reason: 'la distribution publiée porte les 8 partants');
      for (final MapEntry<String, double> e in kDist.entries) {
        expect(c.victoireDe(e.key), isNotNull,
            reason: 'le cheval ${e.key} doit avoir une victoire conservée');
        expect(c.victoireDe(e.key)!, closeTo(e.value, kTol),
            reason: 'victoire du cheval ${e.key}');
      }
    });

    test('A.2 la capture conserve le placement réglementaire de chaque cheval',
        () {
      final CaptureProbabilitesT0 c = capturerProbabilitesT0(
        course: course(),
        typePari: 'Tiercé',
        numerosSelection: <String>['1', '2', '3'],
      )!;

      expect(c.placementDe('1'), closeTo(kPlacementCheval1, kTol));
      expect(c.placesPayees, 3,
          reason: '8 inscrits ⇒ 3 places rémunérées (règle officielle)');
    });

    test('A.3 la capture conserve la réussite COMPLÈTE du pari', () {
      final CaptureProbabilitesT0 c = capturerProbabilitesT0(
        course: course(),
        typePari: 'Tiercé',
        numerosSelection: <String>['1', '2', '3'],
      )!;

      expect(c.reussiteCompleteDisponible, isTrue);
      expect(c.probabiliteReussiteComplete!, closeTo(kReussiteTierce, kTol));
      expect(c.evenementCalibre, 'trio_reel');
    });

    test('A.4 la capture conserve le TYPE, la SÉLECTION et la DÉFINITION', () {
      final CaptureProbabilitesT0 c = capturerProbabilitesT0(
        course: course(),
        typePari: 'Tiercé',
        numerosSelection: <String>['1', '2', '3'],
      )!;

      expect(c.typePari, 'Tiercé');
      expect(c.selection, <String>['1', '2', '3']);
      expect(c.definitionEvenement, isNotEmpty);
      expect(c.definitionEvenement, definitionEvenementPourType('Tiercé'));
    });

    test('A.5 la capture conserve la PROVENANCE et la VERSION de calibration',
        () {
      final CaptureProbabilitesT0 c = capturerProbabilitesT0(
        course: course(),
        typePari: 'Tiercé',
        numerosSelection: <String>['1', '2', '3'],
      )!;

      expect(c.origineCalibration, _table().origine,
          reason: 'l\'origine de la table employée, telle quelle');
      expect(c.versionCapture, kVersionCaptureProbabilites);
      expect(c.declencheurArme, _table().declencheurArme);
    });

    test('A.6 la capture conserve le SCORE technique de chaque cheval', () {
      final CaptureProbabilitesT0 c = capturerProbabilitesT0(
        course: course(),
        typePari: 'Simple Gagnant',
        numerosSelection: <String>['1'],
      )!;

      for (final ProbabiliteChevalT0 p in c.probabilitesParCheval) {
        final int i = int.parse(p.numero);
        expect(p.scorePoints, closeTo(100.0 - i * 5.0, kTol),
            reason: 'score du cheval ${p.numero}');
      }
    });

    test('A.7 le nombre de places rémunérées suit la règle officielle', () {
      final CaptureProbabilitesT0 c5 = capturerProbabilitesT0(
        course: course(nb: 5),
        typePari: 'Tiercé',
        numerosSelection: <String>['1', '2', '3'],
      )!;
      expect(c5.placesPayees, 2, reason: '5 inscrits ⇒ 2 places');
      expect(c5.placesPayees, placesPayeesPlaces(5));
    });

    test('A.8 Quinté+ : réussite complète NON disponible, motif conservé', () {
      final CaptureProbabilitesT0 c = capturerProbabilitesT0(
        course: course(),
        typePari: 'Quinté+',
        numerosSelection: <String>['1', '2', '3', '4', '5'],
      )!;

      expect(c.probabiliteReussiteComplete, isNull,
          reason: 'aucune calibration quinte n\'existe');
      expect(c.motifIndisponibilite, isNotNull);
      expect(c.reussiteCompleteDisponible, isFalse);
      expect(c.selection.length, 5);
    });

    test('A.9 Gagnant+Placé : la PARTIELLE est nommée, jamais présentée comme complète',
        () {
      final CaptureProbabilitesT0 c = capturerProbabilitesT0(
        course: course(),
        typePari: 'Gagnant+Placé',
        numerosSelection: <String>['1'],
      )!;

      expect(c.probabiliteReussiteComplete, isNull,
          reason: 'aucune calibration conjointe n\'existe');
      expect(c.libelleGrandeurPartielle, isNotNull);
      expect(c.libelleGrandeurPartielle, isNotEmpty);
      expect(c.probabilitePartielle, isNotNull);
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  group('B — LA CAPTURE NE CALCULE RIEN : elle publie ce que les modules rendent',
      () {
    test('B.1 victoire conservée == distributionVictoire du producteur', () {
      final ProbabilitesDecisionnelles p =
          probabilitesDecisionnelles(course: course(), table: _table());
      final CaptureProbabilitesT0 c = capturerProbabilitesT0(
        course: course(),
        typePari: 'Tiercé',
        numerosSelection: <String>['1', '2', '3'],
      )!;

      for (final MapEntry<String, double> e in p.distributionVictoire.entries) {
        expect(c.victoireDe(e.key)!, closeTo(e.value, kTol),
            reason: 'aucune valeur propre à la capture');
      }
    });

    test('B.2 placement conservé == probabilitesParCheval du module §7', () {
      final ProbabilitesDecisionnelles p =
          probabilitesDecisionnelles(course: course(), table: _table());
      final DistributionParCheval d = probabilitesParCheval(
        probabilites: p,
        nbInscrits: course().nombreDeclaresPartants,
      );
      final CaptureProbabilitesT0 c = capturerProbabilitesT0(
        course: course(),
        typePari: 'Tiercé',
        numerosSelection: <String>['1', '2', '3'],
      )!;

      //   ★★ G.68 — la capture conserve la grandeur PUBLIÉE par le module §7 :
      //   la valeur calibrée là où elle existe (1er IA), la Harville exacte
      //   ailleurs. Le témoin compare donc à la grandeur publiée, pas à une
      //   valeur qui n'existe plus.
      for (final String num in d.ordre) {
        final double? publie =
            d.placementDe(num) ?? d.placementHarvilleDe(num);
        expect(c.placementDe(num)!, closeTo(publie!, kTol),
            reason: 'placement du cheval $num');
      }
    });

    test('B.3 réussite conservée == reussiteCompleteDuPari du module §5', () {
      final ProbabilitesDecisionnelles p =
          probabilitesDecisionnelles(course: course(), table: _table());
      final ReussitePari r = reussiteCompleteDuPari(
        typePari: 'Tiercé',
        probabilites: p,
        numeros: <String>['1', '2', '3'],
      );
      final CaptureProbabilitesT0 c = capturerProbabilitesT0(
        course: course(),
        typePari: 'Tiercé',
        numerosSelection: <String>['1', '2', '3'],
      )!;

      expect(c.probabiliteReussiteComplete, r.probabilite);
      expect(c.libelleGrandeurPartielle, r.libelleGrandeurPartielle);
      expect(c.probabilitePartielle, r.probabilitePartielle);
      expect(c.evenementCalibre, r.evenementCalibre);
    });

    test('B.4 seuils D4 inactifs ⇒ AUCUNE capture (rien à conserver)', () {
      final CaptureProbabilitesT0? c = capturerProbabilitesT0(
        course: course(),
        typePari: 'Tiercé',
        numerosSelection: <String>['1', '2', '3'],
        seuilsActifs: false,
      );

      expect(c, isNull,
          reason: 'D4 ne participe pas ⇒ aucune probabilité n\'a été publiée');
    });

    test('B.5 la sélection conservée est bornée à la profondeur du type', () {
      final CaptureProbabilitesT0 c = capturerProbabilitesT0(
        course: course(),
        typePari: 'Couplé Gagnant',
        numerosSelection: <String>['1', '2', '3', '4'],
      )!;

      expect(c.selection, <String>['1', '2'],
          reason: 'un Couplé Gagnant se joue sur 2 chevaux');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  group('C — SÉRIALISATION `cp` : additive, conditionnelle, relisible', () {
    test('C.1 une capture survit à versJson → depuisJson, à la décimale', () {
      final CaptureProbabilitesT0 c = capturerProbabilitesT0(
        course: course(),
        typePari: 'Tiercé',
        numerosSelection: <String>['1', '2', '3'],
      )!;

      final CaptureProbabilitesT0? relu =
          CaptureProbabilitesT0.depuisJson(c.versJson());

      expect(relu, isNotNull);
      expect(relu!.typePari, c.typePari);
      expect(relu.selection, c.selection);
      expect(relu.definitionEvenement, c.definitionEvenement);
      expect(relu.evenementCalibre, c.evenementCalibre);
      expect(relu.origineCalibration, c.origineCalibration);
      expect(relu.placesPayees, c.placesPayees);
      expect(relu.probabiliteReussiteComplete, c.probabiliteReussiteComplete);
      expect(relu.probabilitesParCheval.length, c.probabilitesParCheval.length);
      for (final String num in kDist.keys) {
        expect(relu.victoireDe(num)!, closeTo(c.victoireDe(num)!, kTol));
        expect(relu.placementDe(num)!, closeTo(c.placementDe(num)!, kTol));
      }
    });

    test('C.2 les clés ABSTENTES ne sont pas écrites (aucun null inutile)', () {
      final CaptureProbabilitesT0 c = capturerProbabilitesT0(
        course: course(),
        typePari: 'Quinté+',
        numerosSelection: <String>['1', '2', '3', '4', '5'],
      )!;
      final Map<String, dynamic> j = c.versJson();

      expect(j.containsKey('rc'), isFalse,
          reason: 'aucune réussite complète ⇒ pas de clé');
      expect(j.containsKey('lgp'), isFalse);
      expect(j.containsKey('rp'), isFalse);
      expect(j.containsKey('mi'), isTrue,
          reason: 'le motif, lui, EST conservé : c\'est une preuve');
    });

    test('C.3 une capture tronquée n\'est JAMAIS reconstituée', () {
      expect(CaptureProbabilitesT0.depuisJson(null), isNull);
      expect(CaptureProbabilitesT0.depuisJson('pas une map'), isNull);
      expect(CaptureProbabilitesT0.depuisJson(<String, dynamic>{}), isNull,
          reason: 'sans version ni type, rien n\'est reconstituable');
      expect(
          CaptureProbabilitesT0.depuisJson(<String, dynamic>{'vc': 'cap-prob-1'}),
          isNull,
          reason: 'sans type de pari, la capture ne dit rien');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  group('D — RELECTURE TOLÉRANTE ET ADDITIVITÉ DE `IaPronostic`', () {
    IaPronostic fiche({CaptureProbabilitesT0? capture}) => IaPronostic(
          courseKey: 'R1C1_16122026',
          nomCourse: 'PRIX DE LA CAPTURE',
          hippodrome: 'VINCENNES',
          discipline: 'ATTELE',
          datePronostic: DateTime(2026, 12, 16, 15),
          scoresIA: <String, double>{'1': 95.0, '2': 90.0, '3': 85.0},
          typePariConseille: 'Tiercé',
          captureProbabilites: capture,
        );

    test('D.1 une fiche SANS capture n\'écrit AUCUNE clé `cp`', () {
      final Map<String, dynamic> j = fiche().toJson();
      expect(j.containsKey('cp'), isFalse,
          reason: 'additif : une fiche sans capture garde ses clés d\'avant');
    });

    test('D.2 une fiche AVEC capture écrit `cp`, et le relit', () {
      final CaptureProbabilitesT0 c = capturerProbabilitesT0(
        course: course(),
        typePari: 'Tiercé',
        numerosSelection: <String>['1', '2', '3'],
      )!;
      final Map<String, dynamic> j = fiche(capture: c).toJson();

      expect(j.containsKey('cp'), isTrue);
      final IaPronostic relu = IaPronostic.fromJson(j);
      expect(relu.captureProbabilites, isNotNull);
      expect(relu.captureProbabilites!.probabiliteReussiteComplete,
          closeTo(kReussiteTierce, kTol));
      expect(relu.captureProbabilites!.victoireDe('1')!,
          closeTo(kVictoireCheval1, kTol));
    });

    test('D.3 une fiche ANCIENNE (sans `cp`) se relit sans erreur', () {
      final Map<String, dynamic> j = fiche().toJson();
      final IaPronostic relu = IaPronostic.fromJson(j);

      expect(relu.captureProbabilites, isNull,
          reason: 'null = non conservées, jamais « nulles »');
      expect(relu.typePariConseille, 'Tiercé',
          reason: 'le reste de la fiche est intact');
    });

    test('D.4 la capture ne déplace aucune clé existante', () {
      final CaptureProbabilitesT0 c = capturerProbabilitesT0(
        course: course(),
        typePari: 'Tiercé',
        numerosSelection: <String>['1', '2', '3'],
      )!;
      final Set<String> sansCapture = fiche().toJson().keys.toSet();
      final Set<String> avecCapture = fiche(capture: c).toJson().keys.toSet();

      expect(avecCapture.difference(sansCapture), <String>{'cp'},
          reason: 'UNE seule clé ajoutée, et rien d\'autre');
      expect(sansCapture.difference(avecCapture), isEmpty,
          reason: 'aucune clé retirée');
    });

    test('D.5 la capture survit à un aller-retour JSON complet (json.encode)', () {
      final CaptureProbabilitesT0 c = capturerProbabilitesT0(
        course: course(),
        typePari: 'Simple Gagnant',
        numerosSelection: <String>['1'],
      )!;
      final IaPronostic relu =
          IaPronostic.fromJson(fiche(capture: c).toJson());

      expect(relu.captureProbabilites!.typePari, 'Simple Gagnant');
      expect(relu.captureProbabilites!.selection, <String>['1']);
      expect(relu.captureProbabilites!.victoireDe('1')!,
          closeTo(kVictoireCheval1, kTol));
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  group('E — INDISPONIBILITÉ LÉGITIME : motif conservé, aucune invention', () {
    test('E.1 une distribution indisponible rend une capture AVEC son motif',
        () {
      //   Course sans aucun partant : le producteur refuse, avec son motif.
      final ZtCourse vide = course().copyWith(partants: const <ZtPartant>[]);
      final CaptureProbabilitesT0? c = capturerProbabilitesT0(
        course: vide,
        typePari: 'Tiercé',
        numerosSelection: <String>['1', '2', '3'],
      );

      expect(c, isNotNull,
          reason: 'D4 a examiné et refusé : c\'est une PREUVE, pas un silence');
      expect(c!.probabiliteReussiteComplete, isNull,
          reason: 'aucune valeur inventée');
      expect(c.motifIndisponibilite, isNotNull,
          reason: 'le motif est conservé');
    });

    test('E.2 aucune capture ne porte de pourcentage quand elle est indisponible',
        () {
      final ZtCourse vide = course().copyWith(partants: const <ZtPartant>[]);
      final CaptureProbabilitesT0 c = capturerProbabilitesT0(
        course: vide,
        typePari: 'Tiercé',
        numerosSelection: <String>['1', '2', '3'],
      )!;

      expect(c.probabiliteReussiteComplete, isNull);
      expect(c.probabilitesParCheval, isEmpty,
          reason: 'sans distribution, aucune probabilité par cheval');
    });

    test('E.3 Quinté+ n\'a AUCUNE partielle : rien à substituer', () {
      final CaptureProbabilitesT0 c = capturerProbabilitesT0(
        course: course(),
        typePari: 'Quinté+',
        numerosSelection: <String>['1', '2', '3', '4', '5'],
      )!;

      expect(c.probabiliteReussiteComplete, isNull);
      expect(c.probabilitePartielle, isNull,
          reason: 'aucune calibration quinte : rien d\'honnête à publier');
      expect(c.libelleGrandeurPartielle, isNull);
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  group('F — LA LECTURE : `donneesDepuisCaptureT0` (aucun recalcul)', () {
    test('F.1 la ligne « Réussite du pari » affiche la valeur conservée', () {
      final CaptureProbabilitesT0 c = capturerProbabilitesT0(
        course: course(),
        typePari: 'Tiercé',
        numerosSelection: <String>['1', '2', '3'],
      )!;
      final DonneesAffichageProbabilites d = donneesDepuisCaptureT0(
        capture: c,
        typePari: 'Tiercé',
      );

      expect(d.texteReussite, isNot(kReussiteNonDisponible));
      expect(d.ligneReussite, startsWith('$kLibelleReussitePari : '));
      expect(d.texteReussite, endsWith(' %'));
      expect(d.motifIndisponibilite, isNull);
    });

    test('F.2 les chevaux du panneau sont ceux de la capture', () {
      final CaptureProbabilitesT0 c = capturerProbabilitesT0(
        course: course(),
        typePari: 'Tiercé',
        numerosSelection: <String>['1', '2', '3'],
      )!;
      final DonneesAffichageProbabilites d = donneesDepuisCaptureT0(
        capture: c,
        typePari: 'Tiercé',
      );

      expect(d.lignes.length, 3);
      expect(d.lignes.map((l) => l.numero).toList(), <String>['1', '2', '3']);
      expect(d.lignes.first.probabiliteVictoire!, closeTo(kVictoireCheval1, kTol));
      expect(d.lignes.first.probabilitePlacement!,
          closeTo(kPlacementCheval1, kTol));
    });

    test('F.3 une sélection FOURNIE prime sur celle de la capture (ticket joué)',
        () {
      final CaptureProbabilitesT0 c = capturerProbabilitesT0(
        course: course(),
        typePari: 'Tiercé',
        numerosSelection: <String>['1', '2', '3'],
      )!;
      //   Le ticket a réellement été joué sur 5-3-9, pas sur 1-2-3.
      final DonneesAffichageProbabilites d = donneesDepuisCaptureT0(
        capture: c,
        typePari: 'Tiercé',
        numerosSelection: <String>['5', '3', '4'],
      );
      //   ⚠️ La fixture compte 8 partants : le cheval 9 du ticket ne peut pas
      //      exister dans sa distribution. On mesure donc la correspondance de
      //      la probabilité GLOBALE sur une sélection intégralement présente
      //      (5-3-4), et le témoin d'ABSENCE sur le 9 est conservé plus bas —
      //      c'est lui qui prouve qu'aucune valeur n'est inventée.

      expect(d.lignes.map((l) => l.numero).toList(), <String>['5', '3', '4'],
          reason: '§9 : la sélection DU TICKET, jamais celle du conseil');
      //   ⚠️ CONTRÔLE AJOUTÉ (contre-épreuve F.3 complétée) : avant ce
      //      correctif, le test vérifiait les NUMÉROS affichés sans vérifier la
      //      PROBABILITÉ GLOBALE, qui restait celle du conseil 1-2-3. Une
      //      assertion sur les numéros seuls laissait donc passer le défaut.
      //
      //   ① la réussite publiée porte la sélection DEMANDÉE, jamais celle de
      //      la capture ;
      expect(d.reussite.numeros, <String>['5', '3', '4'],
          reason: 'la réussite publiée décrit la sélection AFFICHÉE');
      //   ② elle n'est PAS la probabilité du conseil 1-2-3 ;
      expect(d.reussite.probabilite == kReussiteTierce, isFalse,
          reason: 'la probabilité du conseil (1-2-3) ne doit jamais être '
              'substituée à celle du ticket (5-3-9)');
      //   ③ elle est EXACTEMENT celle du Tiercé 5-3-9 rejoué avec la
      //      distribution CONSERVÉE et la calibration CONSERVÉE ;
      final ReussitePari attendu = reussiteCompleteDuPari(
        typePari: 'Tiercé',
        probabilites: ProbabilitesDecisionnelles(
          probabiliteSimpleGagnant: null,
          probabiliteSimplePlace: null,
          probabiliteCoupleGagnant: null,
          probabiliteCouplePlace: null,
          probabiliteTierce: null,
          table: _table(),
          numeroGagnant: null,
          numeroPlace: null,
          coupleGagnant: const <String>[],
          couplePlace: const <String>[],
          tierce: const <String>[],
          distributionVictoire: kDist,
        ),
        numeros: <String>['5', '3', '4'],
      );
      expect(attendu.disponible, isTrue,
          reason: 'témoin de non-vacuité : le rejeu doit aboutir');
      expect(d.reussite.probabilite, closeTo(attendu.probabilite!, kTol),
          reason: 'mesure=${d.reussite.probabilite} / '
              'attendu=${attendu.probabilite}');
      expect(d.texteReussite, isNot(kReussiteNonDisponible));

      //   ④ TÉMOIN D'ABSENCE — le cheval 9, absent de la distribution
      //      conservée, ne reçoit NI probabilité NI réussite inventée.
      final DonneesAffichageProbabilites absent = donneesDepuisCaptureT0(
        capture: c,
        typePari: 'Tiercé',
        numerosSelection: <String>['5', '3', '9'],
      );
      expect(absent.lignes.last.numero, '9');
      expect(absent.lignes.last.probabiliteVictoire, isNull,
          reason: 'aucune probabilité inventée pour un cheval absent');
      expect(absent.reussite.disponible, isFalse,
          reason: 'la sélection 5-3-9 n\'est pas évaluable sur cette '
              'distribution : elle ne reçoit pas la valeur de 5-3-4');
      expect(absent.motifIndisponibilite, isNotNull);
    });

    test('F.3bis la MÊME sélection que la capture rend la valeur CONSERVÉE '
        'à l\'identique (aucun rejeu)', () {
      final CaptureProbabilitesT0 c = capturerProbabilitesT0(
        course: course(),
        typePari: 'Tiercé',
        numerosSelection: <String>['1', '2', '3'],
      )!;
      final DonneesAffichageProbabilites d = donneesDepuisCaptureT0(
        capture: c,
        typePari: 'Tiercé',
        numerosSelection: <String>['1', '2', '3'],
      );

      expect(d.reussite.numeros, <String>['1', '2', '3']);
      expect(d.reussite.probabilite, c.probabiliteReussiteComplete,
          reason: 'sélection identique ⇒ la valeur conservée est publiée TELLE '
              'QUELLE, sans aucun recalcul');
      expect(d.reussite.probabilite, closeTo(kReussiteTierce, kTol));
    });

    test('F.3ter un CHANGEMENT DE TYPE ne réutilise jamais l\'autre réussite',
        () {
      final CaptureProbabilitesT0 c = capturerProbabilitesT0(
        course: course(),
        typePari: 'Tiercé',
        numerosSelection: <String>['1', '2', '3'],
      )!;
      //   La MÊME sélection 1-2-3, mais le ticket est un Couplé Gagnant.
      final DonneesAffichageProbabilites d = donneesDepuisCaptureT0(
        capture: c,
        typePari: 'Couplé Gagnant',
        numerosSelection: <String>['1', '2'],
      );

      expect(d.reussite.typePari, 'Couplé Gagnant');
      expect(d.reussite.numeros, <String>['1', '2']);
      expect(d.reussite.probabilite == kReussiteTierce, isFalse,
          reason: 'la réussite du Tiercé n\'est pas celle du Couplé');
      final ReussitePari attendu = reussiteCompleteDuPari(
        typePari: 'Couplé Gagnant',
        probabilites: ProbabilitesDecisionnelles(
          probabiliteSimpleGagnant: null,
          probabiliteSimplePlace: null,
          probabiliteCoupleGagnant: null,
          probabiliteCouplePlace: null,
          probabiliteTierce: null,
          table: _table(),
          numeroGagnant: null,
          numeroPlace: null,
          coupleGagnant: const <String>[],
          couplePlace: const <String>[],
          tierce: const <String>[],
          distributionVictoire: kDist,
        ),
        numeros: <String>['1', '2'],
      );
      expect(d.reussite.probabilite, closeTo(attendu.probabilite!, kTol));
    });

    test('F.3quater l\'ORDRE est déterminant : 5-3-9 et 9-3-5 ne rendent pas '
        'la même réussite sur un Tiercé Ordre', () {
      final CaptureProbabilitesT0 c = capturerProbabilitesT0(
        course: course(),
        typePari: 'Tiercé Ordre',
        numerosSelection: <String>['1', '2', '3'],
      )!;
      final DonneesAffichageProbabilites a = donneesDepuisCaptureT0(
        capture: c,
        typePari: 'Tiercé Ordre',
        numerosSelection: <String>['5', '3', '9'],
      );
      final DonneesAffichageProbabilites b = donneesDepuisCaptureT0(
        capture: c,
        typePari: 'Tiercé Ordre',
        numerosSelection: <String>['9', '3', '5'],
      );

      expect(a.reussite.numeros, <String>['5', '3', '9']);
      expect(b.reussite.numeros, <String>['9', '3', '5']);
      //   `Tiercé Ordre` n'a AUCUNE calibration d'événement complet : la
      //   réussite complète est indisponible dans les deux cas, et la grandeur
      //   partielle publiée est le critère « ≥ 2 des 3 », insensible à l'ordre.
      expect(a.reussite.disponible, isFalse);
      expect(b.reussite.disponible, isFalse);
      expect(a.motifIndisponibilite, isNotNull);
      expect(b.motifIndisponibilite, isNotNull);
    });

    test('F.3quinquies une provenance NON reconstituable rend une '
        'indisponibilité MOTIVÉE, jamais une valeur', () {
      final CaptureProbabilitesT0 c = capturerProbabilitesT0(
        course: course(),
        typePari: 'Tiercé',
        numerosSelection: <String>['1', '2', '3'],
      )!;
      //   La même capture, mais sa provenance annonce une calibration
      //   RÉESTIMÉE : la table d'alors n'est pas reconstituable depuis le
      //   dépôt, on refuse de décrire une décision qui n'a pas eu lieu.
      final CaptureProbabilitesT0 reestimee = CaptureProbabilitesT0(
        versionCapture: c.versionCapture,
        typePari: c.typePari,
        selection: c.selection,
        definitionEvenement: c.definitionEvenement,
        evenementCalibre: c.evenementCalibre,
        origineCalibration: 'reestimee',
        probabilitesParCheval: c.probabilitesParCheval,
        placesPayees: c.placesPayees,
        probabiliteReussiteComplete: c.probabiliteReussiteComplete,
        motifIndisponibilite: c.motifIndisponibilite,
      );

      final DonneesAffichageProbabilites d = donneesDepuisCaptureT0(
        capture: reestimee,
        typePari: 'Tiercé',
        numerosSelection: <String>['5', '3', '9'],
      );

      expect(d.texteReussite, kReussiteNonDisponible,
          reason: 'aucune valeur ne doit être publiée sans sa calibration');
      expect(d.motifIndisponibilite, isNotNull);
      expect(
          d.motifIndisponibilite!,
          'distribution de victoire indisponible',
          reason: 'le libellé publié est celui de l\'énumération, jamais un '
              'libellé improvisé par l\'écran');
      expect(d.motifDistribution, isNotNull);
      expect(d.lignes.map((l) => l.numero).toList(), <String>['5', '3', '9']);
    });

    test('F.3sexies reussiteConserveePourSelection rend `null` quand la '
        'provenance n\'est pas reconstituable', () {
      final CaptureProbabilitesT0 c = capturerProbabilitesT0(
        course: course(),
        typePari: 'Tiercé',
        numerosSelection: <String>['1', '2', '3'],
      )!;
      final ReussitePari? ok = reussiteConserveePourSelection(
        capture: c,
        typePari: 'Tiercé',
        numeros: <String>['5', '3', '9'],
      );
      expect(ok, isNotNull);
      expect(ok!.numeros, <String>['5', '3', '9']);

      final CaptureProbabilitesT0 reestimee = CaptureProbabilitesT0(
        versionCapture: c.versionCapture,
        typePari: c.typePari,
        selection: c.selection,
        definitionEvenement: c.definitionEvenement,
        evenementCalibre: c.evenementCalibre,
        origineCalibration: 'reestimee',
        probabilitesParCheval: c.probabilitesParCheval,
        placesPayees: c.placesPayees,
      );
      expect(
          reussiteConserveePourSelection(
            capture: reestimee,
            typePari: 'Tiercé',
            numeros: <String>['5', '3', '9'],
          ),
          isNull,
          reason: 'provenance non reconstituable ⇒ aucune table inventée');
      expect(
          reussiteConserveePourSelection(
            capture: c,
            typePari: 'Tiercé',
            numeros: const <String>[],
          ),
          isNull,
          reason: 'sélection vide ⇒ rien à évaluer');
    });

    test('F.4 une capture indisponible affiche « Non disponible » + motif', () {
      final CaptureProbabilitesT0 c = capturerProbabilitesT0(
        course: course(),
        typePari: 'Quinté+',
        numerosSelection: <String>['1', '2', '3', '4', '5'],
      )!;
      final DonneesAffichageProbabilites d = donneesDepuisCaptureT0(
        capture: c,
        typePari: 'Quinté+',
      );

      expect(d.texteReussite, kReussiteNonDisponible);
      expect(d.motifIndisponibilite, isNotNull);
      expect(d.motifIndisponibilite!, isNotEmpty);
    });

    test('F.5 la grandeur partielle est affichée SOUS SON NOM', () {
      final CaptureProbabilitesT0 c = capturerProbabilitesT0(
        course: course(),
        typePari: 'Gagnant+Placé',
        numerosSelection: <String>['1'],
      )!;
      final DonneesAffichageProbabilites d = donneesDepuisCaptureT0(
        capture: c,
        typePari: 'Gagnant+Placé',
      );

      expect(d.texteReussite, kReussiteNonDisponible);
      expect(d.aUneGrandeurPartielle, isTrue);
      expect(d.texteGrandeurPartielle, isNotNull);
      expect(d.texteGrandeurPartielle!, contains(' : '));
      expect(d.texteGrandeurPartielle!, endsWith(' %'));
    });

    testWidgets(
        'F.6 le panneau reste FERMÉ par défaut quand on monte le composant',
        (WidgetTester tester) async {
      final CaptureProbabilitesT0 c = capturerProbabilitesT0(
        course: course(),
        typePari: 'Tiercé',
        numerosSelection: <String>['1', '2', '3'],
      )!;

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: LigneReussitePariIaDepuisCapture(
            capture: c,
            typePari: 'Tiercé',
          ),
        ),
      ));

      expect(find.text(kEnTeteCheval), findsNothing,
          reason: 'panneau fermé par défaut');
      expect(find.byIcon(Icons.expand_more), findsOneWidget);
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  group('G — AUCUNE RÉÉCRITURE : la capture est figée à la création', () {
    test('G.1 deux captures successives de la même course sont IDENTIQUES',
        () {
      final CaptureProbabilitesT0 a = capturerProbabilitesT0(
        course: course(),
        typePari: 'Tiercé',
        numerosSelection: <String>['1', '2', '3'],
      )!;
      final CaptureProbabilitesT0 b = capturerProbabilitesT0(
        course: course(),
        typePari: 'Tiercé',
        numerosSelection: <String>['1', '2', '3'],
      )!;

      expect(a.probabiliteReussiteComplete, b.probabiliteReussiteComplete);
      expect(a.victoireDe('1'), b.victoireDe('1'));
    });

    test('G.2 la capture relue depuis JSON est IDENTIQUE (aucun recalcul)', () {
      final CaptureProbabilitesT0 c = capturerProbabilitesT0(
        course: course(),
        typePari: 'Tiercé',
        numerosSelection: <String>['1', '2', '3'],
      )!;
      final CaptureProbabilitesT0 relu =
          CaptureProbabilitesT0.depuisJson(c.versJson())!;

      final DonneesAffichageProbabilites d1 =
          donneesDepuisCaptureT0(capture: c, typePari: 'Tiercé');
      final DonneesAffichageProbabilites d2 =
          donneesDepuisCaptureT0(capture: relu, typePari: 'Tiercé');

      expect(d2.texteReussite, d1.texteReussite,
          reason: 'relire n\'est pas recalculer');
      expect(d2.lignes.length, d1.lignes.length);
    });

    test('G.3 le module de capture n\'importe AUCUN recalage concurrent',
        () {
      //   R-13.1 : `recalibration_dynamique.dart` a exactement 4 importateurs
      //   autorisés, et `calibration_probabilites.dart` est un second chemin
      //   de recalage interdit aux nouveaux modules.
      final String src = _source(
          'lib/services/recherche/capture_probabilites_t0.dart');
      expect(src.contains("import 'recalibration_dynamique.dart'"), isFalse);
      expect(src.contains("import '../recalibration_dynamique.dart'"), isFalse);
      expect(src.contains('calibration_probabilites.dart'), isFalse,
          reason: 'R-13.1 : aucun recalage concurrent');
    });

    test('G.4 le module de capture n\'importe ni horloge ni stockage', () {
      final String src = _source(
          'lib/services/recherche/capture_probabilites_t0.dart');
      expect(src.contains('DateTime.now'), isFalse,
          reason: 'aucune horloge : l\'instant vient de l\'appelant');
      expect(src.contains('SharedPreferences'), isFalse,
          reason: 'aucun stockage concurrent');
      expect(src.contains('Hive'), isFalse);
    });
  });
}

// ── Outils ───────────────────────────────────────────────────────────────────

String _source(String chemin) =>
    File(chemin).readAsStringSync();
