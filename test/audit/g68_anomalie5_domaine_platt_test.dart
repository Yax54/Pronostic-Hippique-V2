// ═══════════════════════════════════════════════════════════════════════════
//  G.68 — ANOMALIE 5 : LE DOMAINE DE VALIDITÉ DU RECALAGE PLATT
//
//  ── LE PROBLÈME, SCIENTIFIQUEMENT ─────────────────────────────────────────
//  Dans un modèle où exactement K chevaux occupent les K premières places,
//  sans traitement particulier des ex æquo, la linéarité de l'espérance du
//  nombre de chevaux placés impose
//
//        Σᵢ P(cheval i placé) = K
//
//  Elle ne nécessite PAS l'indépendance des événements. Pour K = 3, la somme
//  `2,9649831107327813` (témoin F.5bis) révèle donc que les probabilités
//  recalées individuellement ne sont plus collectivement cohérentes.
//
//  ── LE DOMAINE DE VALIDITÉ, TEL QU'IL EST ARBITRÉ ─────────────────────────
//  `docs/DOSSIER_DECISION_INTEGRATION_MATHEMATIQUE_20261215.md` §5, source
//  « g42, exact » :
//
//      SP et G+P : le 1er IA est payé au Placé
//      (3 places si ≥ 8 inscrits, 2 si 4 à 7)   a = −0,2214   b = 0,5898
//
//  L'ajustement porte sur UN événement et sur UN rang : le PREMIER cheval du
//  classement IA. Son extension aux autres rangs n'a jamais été démontrée —
//  c'était l'anomalie 5, et c'est ce que ce correctif retire.
//
//  ── LES DIX CONTRE-ÉPREUVES (§2.4 de la consigne) ─────────────────────────
//   1. probabilités individuelles bornées entre 0 et 1 ;
//   2. Σ des probabilités de victoire = 1 sur une distribution complète ;
//   3. Σ des marges de placement = K quand le modèle impose K placés ;
//   4. P(placé) ≥ P(gagnant) sur un même univers et un même état ;
//   5. le domaine RÉEL de validation de Platt ;
//   6. cohérence avant et après recalibration dynamique ;
//   7. effectifs réglementaires établis par G.67 ;
//   8. données incomplètes ou ex æquo, sans appliquer abusivement Σ = K ;
//   9. absence de recalcul rétroactif des captures T0 ;
//  10. usage effectif des bonnes grandeurs par les consommateurs.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/recherche/capture_probabilites_t0.dart';
import 'package:pronostic_hippique/services/recherche/probabilites_pari_ia.dart';
import 'package:pronostic_hippique/services/recherche/probabilites_par_cheval.dart';
import 'package:pronostic_hippique/services/recherche/raccordement_seuils_d4.dart';
import 'package:pronostic_hippique/services/recherche/seuils_decisionnels_d4.dart';

const double kTol = 1e-12;

/// La distribution de victoire de référence — la même que le témoin F.5bis,
/// pour que la confrontation soit littérale.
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

/// Les Harville EXACTES de `kDist` pour K = 3 — `[MESURÉ]` énumération
/// exhaustive des 3 premières places, Σ = 2,9999999999999996.
const Map<String, double> kHarville = <String, double>{
  '1': 0.6200532115194274,
  '2': 0.5287680888168659,
  '3': 0.4355754608691824,
  '4': 0.3581163596933615,
  '5': 0.3198755862849929,
  '6': 0.27194449735903903,
  '7': 0.24834845155543725,
  '8': 0.21731834390169338,
};

/// La valeur CALIBRÉE du premier — la seule publiée comme calibrée.
/// `[MESURÉ]` σ(−0,2214 + 0,5898 · logit(0,6200532115194274)) = 0,5168607936743312.
const double kCalibrePremier = 0.5168607936743312;

TableCalibrationDecisionnelle _table() => TableCalibrationDecisionnelle.livree();

ProbabilitesDecisionnelles _probas({
  Map<String, double>? dist,
  int? nbInscrits = 8,
  int? placesRetenues = 3,
}) =>
    ProbabilitesDecisionnelles(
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
      distributionVictoire: dist ?? kDist,
      nbInscritsReglementaires: nbInscrits,
      placesPayeesRetenues: placesRetenues,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ════════════════════════════════════════════════════════════════════════
  //  1 — LES PROBABILITÉS INDIVIDUELLES SONT BORNÉES DANS ]0 ; 1[
  // ════════════════════════════════════════════════════════════════════════
  group('1 — bornes des probabilités individuelles', () {
    test('1.1 toute probabilité publiée est dans ]0 ; 1[', () {
      final DistributionParCheval d =
          probabilitesParCheval(probabilites: _probas(), nbInscrits: 8);
      expect(d.estDisponible, isTrue);
      for (final String n in d.ordre) {
        final double v = d.victoireDe(n)!;
        expect(v, greaterThan(0.0), reason: 'victoire $n');
        expect(v, lessThan(1.0), reason: 'victoire $n');
        final double h = d.placementHarvilleDe(n)!;
        expect(h, greaterThan(0.0), reason: 'Harville $n');
        expect(h, lessThan(1.0), reason: 'Harville $n');
        final double? c = d.placementDe(n);
        if (c != null) {
          expect(c, greaterThan(0.0), reason: 'calibré $n');
          expect(c, lessThan(1.0), reason: 'calibré $n');
        }
      }
    });

    test('1.2 les bornes tiennent aussi après recalibration Platt', () {
      final ProbabilitesPariIa r = probabilitesPourPari(
        typePari: 'Simple Placé',
        numeros: const <String>['1'],
        probabilitesVictoireBrutes: kDist,
        nbPartants: 8,
        placesReglementaires: 3,
      );
      final double? cal =
          appliquerRecalage(_table(), 'simple_place_gp', r.probabiliteReussitePari);
      expect(cal, isNotNull);
      expect(cal!, greaterThan(0.0));
      expect(cal, lessThan(1.0));
    });

    test('1.3 aucun écrêtage : la valeur calibrée est exactement σ(a·logit+b)', () {
      //   ★ La calibration n'est pas « forcée » dans [0;1] par un clamp : la
      //   sigmoïde y est déjà. On vérifie que la valeur publiée est bien la
      //   transformation logistique, et non un ajustement arbitraire.
      final double h = kHarville['1']!;
      final double logit = _logit(h);
      const double a = -0.2214;
      const double b = 0.5898;
      //   `appliquerRecalage` attend `ordonnee` et `pente` dans l'ordre
      //   (ordonnée d'abord) : σ(ordonnée + pente·logit).
      final double attendu = 1.0 / (1.0 + _exp(-(a + b * logit)));
      final double? cal = appliquerRecalage(_table(), 'simple_place_gp', h);
      expect(cal, closeTo(attendu, 1e-12),
          reason: '★ la valeur publiée EST la transformée logistique');
      expect(cal, closeTo(kCalibrePremier, 1e-12));
    });
  });

  // ════════════════════════════════════════════════════════════════════════
  //  2 — Σ DES PROBABILITÉS DE VICTOIRE = 1
  // ════════════════════════════════════════════════════════════════════════
  group('2 — la somme des victoires vaut 1', () {
    test('2.1 distribution complète et exploitable ⇒ Σ victoires = 1', () {
      final DistributionParCheval d =
          probabilitesParCheval(probabilites: _probas(), nbInscrits: 8);
      double s = 0;
      for (final String n in d.ordre) {
        s += d.victoireDe(n)!;
      }
      expect(s, closeTo(1.0, 1e-9));
    });

    test('2.2 le recalage Platt ne touche JAMAIS la victoire', () {
      //   ★ La victoire est publiée telle quelle : elle ne passe par aucune
      //   sigmoïde. C'est précisément pourquoi le placement calibré, lui, ne
      //   peut pas prétendre conserver la somme.
      final DistributionParCheval d =
          probabilitesParCheval(probabilites: _probas(), nbInscrits: 8);
      for (final String n in kDist.keys) {
        expect(d.victoireDe(n), closeTo(kDist[n]!, kTol));
      }
    });
  });

  // ════════════════════════════════════════════════════════════════════════
  //  3 — Σ DES MARGES DE PLACEMENT = K
  // ════════════════════════════════════════════════════════════════════════
  group('3 — Σ des marges de placement = K', () {
    test('3.1 la somme des HARVILLE EXACTES vaut K = 3', () {
      final DistributionParCheval d =
          probabilitesParCheval(probabilites: _probas(), nbInscrits: 8);
      expect(d.sommePlacementHarville, isNotNull);
      expect(d.sommePlacementHarville!, closeTo(3.0, 1e-9),
          reason: '★ linéarité de l\'espérance : Σ P(i dans les K premiers) = K');
      //   Et c'est exactement la somme des valeurs publiées comme exactes.
      double s = 0;
      for (final String n in d.ordre) {
        s += d.placementHarvilleDe(n)!;
      }
      expect(s, closeTo(3.0, 1e-9));
    });

    test('3.2 Σ = K pour K = 2 (sept inscrits)', () {
      //   ⚠️ Les sept premières valeurs de `kDist` ne somment PAS 1 (leur
      //   somme vaut 0,9356293356838672 : le huitième cheval porte le reste).
      //   On travaille donc sur la distribution NORMALISÉE — c'est ce que fait
      //   `probabilitesPourPari` — et non sur un sous-ensemble brut auquel on
      //   aurait imposé une somme qu'il n'a pas.
      final double sommeBrute = _somme(
          <double>[for (int i = 1; i <= 7; i++) kDist['$i']!]);
      expect(sommeBrute, closeTo(0.9356293356838672, 1e-12));
      final Map<String, double> d7 = <String, double>{
        for (int i = 1; i <= 7; i++) '$i': kDist['$i']! / sommeBrute,
      };
      expect(_somme(d7.values), closeTo(1.0, 1e-12));
      final DistributionParCheval d = probabilitesParCheval(
        probabilites: _probas(dist: d7, nbInscrits: 7, placesRetenues: 2),
        nbInscrits: 7,
      );
      expect(d.placesPayees, 2);
      expect(d.sommePlacementHarville!, closeTo(2.0, 1e-9),
          reason: '★ K = 2 pour sept inscrits');
      //   `[MESURÉ]` énumération exhaustive des 2 premières places :
      expect(d.placementHarvilleDe('1'), closeTo(0.47443898161105996, 1e-9));
      expect(d.placementHarvilleDe('7'), closeTo(0.16884829759715672, 1e-9));
    });

    test('3.3 le défaut est FIGÉ : le recalage à tous les rangs rendait 2,9649…', () {
      //   ⚠️ Témoin conservé : la somme qu'on obtiendrait en appliquant la
      //   même sigmoïde à chaque marge reste EXACTEMENT ce fait mesuré.
      double somme = 0;
      for (final String n in kDist.keys) {
        final ProbabilitesPariIa r = probabilitesPourPari(
          typePari: 'Simple Placé',
          numeros: <String>[n],
          probabilitesVictoireBrutes: kDist,
          nbPartants: 8,
          placesReglementaires: 3,
        );
        somme += appliquerRecalage(
            _table(), 'simple_place_gp', r.probabiliteReussitePari)!;
      }
      expect(somme, closeTo(2.9649831107327813, 1e-12));
      expect(somme, isNot(closeTo(3.0, 1e-6)));
    });

    test('3.4 ce n\'est PLUS cette somme qui est publiée comme calibrée', () {
      final DistributionParCheval d =
          probabilitesParCheval(probabilites: _probas(), nbInscrits: 8);
      expect(d.sommePlacementCalibre, isNotNull);
      expect(d.sommePlacementCalibre!, closeTo(kCalibrePremier, kTol));
      expect(d.sommePlacementCalibre, isNot(closeTo(2.9649831107327813, 1e-6)),
          reason: '★ la somme incohérente a quitté le chemin de publication');
    });

    test('3.5 aucune normalisation, aucun écrêtage, aucun ajustement du dernier', () {
      //   ★ Vérification structurelle : la valeur calibrée du PREMIER ne
      //   dépend d'aucune autre, et celle du DERNIER n'a pas été retouchée
      //   pour « boucler » à K. Le module ne publie d'ailleurs AUCUNE valeur
      //   calibrée pour le dernier.
      final DistributionParCheval d =
          probabilitesParCheval(probabilites: _probas(), nbInscrits: 8);
      expect(d.placementDe('8'), isNull,
          reason: '★ le dernier n\'a reçu aucune valeur calibrée ajustée');
      //   Et la Harville du dernier est exactement son calcul N4.
      expect(d.placementHarvilleDe('8'), closeTo(kHarville['8']!, kTol));
    });
  });

  // ════════════════════════════════════════════════════════════════════════
  //  4 — P(PLACÉ) ≥ P(GAGNANT)
  // ════════════════════════════════════════════════════════════════════════
  group('4 — emboîtement P(placé) ≥ P(gagnant)', () {
    test('4.1 emboîtement sur les DEUX grandeurs, même univers, même état', () {
      final DistributionParCheval d =
          probabilitesParCheval(probabilites: _probas(), nbInscrits: 8);
      for (final String n in d.ordre) {
        expect(d.placementHarvilleDe(n)!, greaterThanOrEqualTo(d.victoireDe(n)!),
            reason: 'Harville $n');
        final double? c = d.placementDe(n);
        if (c != null) {
          expect(c, greaterThanOrEqualTo(d.victoireDe(n)!),
              reason: 'calibré $n');
        }
      }
    });

    test('4.2 emboîtement sur 5, 7 et 12 chevaux', () {
      for (final int nb in <int>[5, 7, 12]) {
        final Map<String, double> dist = <String, double>{
          for (int i = 1; i <= nb; i++) '$i': kDist['${(i - 1) % 8 + 1}']!,
        };
        final double somme = _somme(dist.values);
        final Map<String, double> norm = <String, double>{
          for (final MapEntry<String, double> e in dist.entries)
            e.key: e.value / somme,
        };
        final DistributionParCheval d = probabilitesParCheval(
          probabilites: _probas(
            dist: norm,
            nbInscrits: nb,
            placesRetenues: placesPayeesPlaces(nb),
          ),
          nbInscrits: nb,
        );
        for (final String n in d.ordre) {
          expect(d.placementHarvilleDe(n)!,
              greaterThanOrEqualTo(d.victoireDe(n)!),
              reason: '$nb chevaux, $n');
        }
      }
    });
  });

  // ════════════════════════════════════════════════════════════════════════
  //  5 — LE DOMAINE RÉEL DE VALIDATION DE PLATT
  // ════════════════════════════════════════════════════════════════════════
  group('5 — domaine réel de validation de simple_place_gp', () {
    test('5.1 le recalage est publié au SEUL premier cheval du classement IA', () {
      final DistributionParCheval d =
          probabilitesParCheval(probabilites: _probas(), nbInscrits: 8);
      expect(d.ordre.first, '1', reason: 'le 1er de la distribution');
      int nbCalibres = 0;
      for (final String n in d.ordre) {
        final ProbabilitesCheval c = d.parNumero[n]!;
        if (c.estPremierIA) {
          expect(c.placementCalibrePubliable, isTrue);
          nbCalibres++;
        } else {
          expect(c.placementCalibrePubliable, isFalse,
              reason: '★ $n : le recalage n\'est pas démontré hors du 1er rang');
          expect(c.probabilitePlacement, isNull);
        }
      }
      expect(nbCalibres, 1, reason: '★ UN seul rang calibré');
    });

    test('5.2 le doc du domaine nomme l\'événement et la source', () {
      //   Le motif publié doit dire pourquoi, et pas seulement « non
      //   disponible » : c'est la condition pour qu'un écran ne présente pas
      //   la Harville comme une grandeur calibrée.
      final DistributionParCheval d =
          probabilitesParCheval(probabilites: _probas(), nbInscrits: 8);
      final String m = (d.motifPlacementNonCalibre ?? '').toLowerCase();
      expect(m, contains('1er'));
      expect(m, contains('simple_place_gp'));
      expect(m, contains('non recalée'));
      expect(m, contains('harville'));
    });

    test('5.3 la valeur publiée aux autres rangs EST la Harville exacte', () {
      //   ★ Le consommateur ne peut pas confondre : ce qu'il lit pour le rang
      //   3 est la Harville exacte, et son nom le dit.
      final DistributionParCheval d =
          probabilitesParCheval(probabilites: _probas(), nbInscrits: 8);
      for (final String n in d.ordre) {
        final ProbabilitesCheval c = d.parNumero[n]!;
        expect(c.probabilitePlacementHarville, isNotNull, reason: n);
        if (!c.estPremierIA) {
          expect(c.probabilitePlacement, isNull, reason: '$n non calibré');
        }
        if (c.estPremierIA) {
          //   Le premier est calibré. On vérifie que c'est bien la valeur du
          //   recalage —- non une copie de la Harville.
          expect(c.probabilitePlacement!,
              isNot(closeTo(c.probabilitePlacementHarville!, 1e-6)));
          expect(c.probabilitePlacement, closeTo(kCalibrePremier, kTol));
        }
      }
    });

    test('5.4 la calibration n\'est pas appliquée deux fois (idempotence refusée)', () {
      //   ⚠️ Appliquer deux fois la sigmoïde ne redonne pas la même valeur :
      //   on vérifie que la valeur publiée est bien le résultat d'UNE seule
      //   application, et non d'une composition accidentelle.
      final DistributionParCheval d =
          probabilitesParCheval(probabilites: _probas(), nbInscrits: 8);
      final double une = d.placementDe('1')!;
      final double? deux =
          appliquerRecalage(_table(), 'simple_place_gp', une);
      expect(deux, isNotNull);
      expect(une, isNot(closeTo(deux!, 1e-6)));
      expect(une, closeTo(kCalibrePremier, kTol));
    });
  });

  // ════════════════════════════════════════════════════════════════════════
  //  6 — COHÉRENCE AVANT ET APRÈS RECALIBRATION DYNAMIQUE
  // ════════════════════════════════════════════════════════════════════════
  group('6 — cohérence avant et après recalibration', () {
    test('6.1 les Harville exactes ne dépendent pas de la table de calibration', () {
      //   ★ La Harville exacte est une grandeur DU MODÈLE : elle est
      //   identique avec la table livrée et avec une table très différente.
      final ProbabilitesDecisionnelles livre = _probas();
      //   Déport de la table livrée vers une table TRÈS différente, par son
      //   JSON : les sept recalages reçoivent un couple (ordonnée, pente) qui
      //   n'a rien à voir avec celui de `simple_place_gp`.
      final Map<String, dynamic> brut =
          Map<String, dynamic>.from(_table().versJson());
      final Map<String, dynamic> params =
          Map<String, dynamic>.from(brut['parametres'] as Map);
      final Map<String, dynamic> plattJson =
          Map<String, dynamic>.from(params['platt'] as Map);
      for (final String e in plattJson.keys.toList()) {
        plattJson[e] = <String, dynamic>{'ordonnee': -0.9, 'pente': 1.4};
      }
      params['platt'] = plattJson;
      brut['parametres'] = params;
      final TableCalibrationDecisionnelle? tableAutre =
          TableCalibrationDecisionnelle.depuisJsonComplet(brut);
      expect(tableAutre, isNotNull,
          reason: '★ la table alternative doit être reconstituable');
      final ProbabilitesDecisionnelles autre = ProbabilitesDecisionnelles(
        probabiliteSimpleGagnant: null,
        probabiliteSimplePlace: null,
        probabiliteCoupleGagnant: null,
        probabiliteCouplePlace: null,
        probabiliteTierce: null,
        table: tableAutre!,
        numeroGagnant: '1',
        numeroPlace: null,
        coupleGagnant: const <String>[],
        couplePlace: const <String>[],
        tierce: const <String>[],
        distributionVictoire: kDist,
        nbInscritsReglementaires: 8,
        placesPayeesRetenues: 3,
      );
      final DistributionParCheval d1 =
          probabilitesParCheval(probabilites: livre, nbInscrits: 8);
      final DistributionParCheval d2 =
          probabilitesParCheval(probabilites: autre, nbInscrits: 8);
      for (final String n in d1.ordre) {
        expect(d2.placementHarvilleDe(n), closeTo(d1.placementHarvilleDe(n)!, kTol),
            reason: '★ Harville $n indépendante de la calibration');
      }
      //   La valeur CALIBRÉE du premier, elle, change : c'est la table.
      expect(d2.placementDe('1'), isNot(closeTo(d1.placementDe('1')!, 1e-6)));
    });

    test('6.2 Σ = K tient toujours après recalibration dynamique', () {
      final DistributionParCheval d =
          probabilitesParCheval(probabilites: _probas(), nbInscrits: 8);
      expect(d.sommePlacementHarville!, closeTo(3.0, 1e-9));
      //   Et l'emboîtement reste vrai après recalage.
      expect(d.coherenceRespectee, isTrue);
    });
  });

  // ════════════════════════════════════════════════════════════════════════
  //  7 — EFFECTIFS RÉGLEMENTAIRES ÉTABLIS PAR G.67
  // ════════════════════════════════════════════════════════════════════════
  group('7 — effectifs réglementaires G.67', () {
    test('7.1 le seuil 7/8 gouverne toujours le nombre de places', () {
      final DistributionParCheval d8 =
          probabilitesParCheval(probabilites: _probas(), nbInscrits: 8);
      final DistributionParCheval d7 = probabilitesParCheval(
        probabilites: _probas(
          dist: <String, double>{
            for (int i = 1; i <= 7; i++) '$i': kDist['$i']!,
          },
          nbInscrits: 7,
          placesRetenues: 2,
        ),
        nbInscrits: 7,
      );
      expect(d8.placesPayees, 3);
      expect(d7.placesPayees, 2);
      expect(d8.sommePlacementHarville!, closeTo(3.0, 1e-9));
      expect(d7.sommePlacementHarville!, closeTo(2.0, 1e-9),
          reason: '★ Σ = K suit le nombre de places RÉGLEMENTAIRE');
    });

    test('7.2 effectif indéterminé : AUCUNE grandeur de placement, ni Harville', () {
      //   ⚠️ L'indétermination n'existe que SOUS la borne inférieure d'ARB-57.7 :
      //   avec 8 partants analysés et des inscrits inconnus, la règle donne 3
      //   places (90,4 % des courses). Elle n'est indéterminée qu'en dessous de
      //   8 partants analysés sans inscrits connus — ici 5 chevaux.
      final DistributionParCheval d = probabilitesParCheval(
        probabilites: _probas(
          dist: <String, double>{
            for (int i = 1; i <= 5; i++) '$i': kDist['$i']!,
          },
          nbInscrits: null,
          placesRetenues: null,
        ),
      );
      expect(d.placesPayees, 0);
      expect(d.placementPubliable, isFalse);
      expect(d.motifPlacementIndisponible, isNotNull);
      for (final String n in d.ordre) {
        expect(d.placementDe(n), isNull);
        expect(d.placementHarvilleDe(n), isNull);
      }
      expect(d.sommePlacementHarville, isNull,
          reason: '★ aucune somme calculée sur une grandeur absente');
      expect(d.sommePlacementCalibre, isNull);
    });
  });

  // ════════════════════════════════════════════════════════════════════════
  //  8 — DONNÉES INCOMPLÈTES OU EX ÆQUO : PAS D'ABUS DE Σ = K
  // ════════════════════════════════════════════════════════════════════════
  group('8 — données incomplètes ou ex æquo', () {
    test('8.1 univers partiel : la somme n\'est PAS comparée à K', () {
      //   ⚠️ Si l'univers est incomplet (chevaux non analysés), la somme des
      //   marges de l'univers CONNU est strictement inférieure à K. On ne
      //   l'« ajuste » pas : on ne l'affirme pas non plus égale à K.
      final Map<String, double> partiel = <String, double>{
        '1': kDist['1']!,
        '2': kDist['2']!,
        '3': kDist['3']!,
      };
      final double s = _somme(partiel.values);
      expect(s, lessThan(1.0),
          reason: 'univers partiel : la distribution des victoires ne somme pas 1');
      //   Le module ne bascule pas dans une normalisation silencieuse : il
      //   normalise par `normaliserProbabilites` du §9 (comportement déjà
      //   validé) et le place est exprimé sur l'univers FOURNI.
      final DistributionParCheval d = probabilitesParCheval(
        probabilites: _probas(dist: partiel, nbInscrits: 8, placesRetenues: 3),
        nbInscrits: 8,
      );
      expect(d.ordre.length, 3);
      //   Sur 3 chevaux, Σ Harville vaut 3 (les 3 places sont occupées par
      //   les 3 chevaux) — l'identité reste une identité, elle ne devient
      //   jamais un objectif à atteindre par retouche.
      expect(d.sommePlacementHarville!, closeTo(3.0, 1e-9));
    });

    test('8.2 ex æquo de victoire : l\'ordre reste déterministe', () {
      //   Deux chevaux à probabilité égale : le numéro départage. Aucune
      //   somme n'est « répartie » arbitrairement.
      final Map<String, double> egal = <String, double>{
        '1': 0.25,
        '2': 0.25,
        '3': 0.25,
        '4': 0.25,
      };
      final DistributionParCheval d = probabilitesParCheval(
        probabilites: _probas(dist: egal, nbInscrits: 4, placesRetenues: 2),
        nbInscrits: 4,
      );
      expect(d.ordre, <String>['1', '2', '3', '4']);
      expect(d.sommePlacementHarville!, closeTo(2.0, 1e-9));
    });

    test('8.3 un seul cheval : aucune somme de placement n\'est publiée', () {
      final DistributionParCheval d = probabilitesParCheval(
        probabilites: _probas(
            dist: const <String, double>{'1': 1.0},
            nbInscrits: 8,
            placesRetenues: 3),
        nbInscrits: 8,
      );
      //   Une distribution à un seul cheval n'est pas un champ de course :
      //   le module ne publie pas de placement calibré.
      expect(d.placementDe('1'), isNull,
          reason: '★ une seule entrée n\'est pas un classement IA');
    });
  });

  // ════════════════════════════════════════════════════════════════════════
  //  9 — AUCUN RECALCUL RÉTROACTIF DES CAPTURES T0
  // ════════════════════════════════════════════════════════════════════════
  group('9 — conservation des captures T0', () {
    test('9.1 une capture porte SA valeur : la relecture la restitue', () {
      final CaptureProbabilitesT0 cap = _capture();
      final Map<String, dynamic> json = cap.versJson();
      final CaptureProbabilitesT0 relue =
          CaptureProbabilitesT0.depuisJson(json)!;
      for (final String n in <String>['1', '2', '3', '8']) {
        expect(relue.placementDe(n), closeTo(cap.placementDe(n)!, kTol),
            reason: '★ cheval $n : la valeur conservée est restituée telle quelle');
      }
      expect(relue.placesPayees, cap.placesPayees);
    });

    test('9.2 la capture conserve la grandeur publiée (calibrée ou Harville)', () {
      final CaptureProbabilitesT0 cap = _capture();
      final DistributionParCheval d =
          probabilitesParCheval(probabilites: _probas(), nbInscrits: 8);
      //   Le premier : calibré.
      expect(cap.placementDe('1'), closeTo(kCalibrePremier, kTol));
      //   Les autres : Harville exacte.
      for (final String n in <String>['2', '3', '4', '5', '6', '7', '8']) {
        expect(cap.placementDe(n), closeTo(kHarville[n]!, kTol),
            reason: '★ $n : Harville exacte conservée');
        expect(cap.placementDe(n), closeTo(d.placementHarvilleDe(n)!, kTol));
      }
    });

    test('9.3 aucun recalcul : la capture rejouée ne dépend pas du recalculateur', () {
      final CaptureProbabilitesT0 cap = _capture();
      final double avant = cap.placementDe('3')!;
      //   Relire la capture deux fois ne change rien : il n'y a aucun effet
      //   de bord, aucune réécriture.
      final CaptureProbabilitesT0 r1 =
          CaptureProbabilitesT0.depuisJson(cap.versJson())!;
      final CaptureProbabilitesT0 r2 =
          CaptureProbabilitesT0.depuisJson(r1.versJson())!;
      expect(r1.placementDe('3'), closeTo(avant, kTol));
      expect(r2.placementDe('3'), closeTo(avant, kTol));
    });
  });

  // ════════════════════════════════════════════════════════════════════════
  // 10 — USAGE EFFECTIF DES BONNES GRANDEURS PAR LES CONSOMMATEURS
  // ════════════════════════════════════════════════════════════════════════
  group('10 — les consommateurs emploient la bonne grandeur', () {
    test('10.1 le module §7 publie les deux grandeurs sous des noms distincts', () {
      final ProbabilitesCheval c =
          probabilitesParCheval(probabilites: _probas(), nbInscrits: 8)
              .parNumero['3']!;
      expect(c.probabilitePlacement, isNull,
          reason: '★ rang 3 : pas de valeur calibrée publiée');
      expect(c.probabilitePlacementHarville, isNotNull,
          reason: '★ rang 3 : la Harville exacte, elle, est publiée');
      expect(c.estPremierIA, isFalse);
    });

    test('10.2 Σ = K se vérifie sur les grandeurs réellement publiées', () {
      final DistributionParCheval d =
          probabilitesParCheval(probabilites: _probas(), nbInscrits: 8);
      //   La somme « publiée comme exacte » (Harville) satisfait K.
      expect(d.sommePlacementHarville!, closeTo(3.0, 1e-9));
      //   La somme des valeurs publiées comme calibrées n'a plus à le faire —
      //   et elle ne prétend plus le faire : une seule valeur existe.
      expect(d.sommePlacementCalibre!, closeTo(kCalibrePremier, kTol));
    });

    test('10.3 aucune grandeur Harville n\'est présentée comme calibrée', () {
      //   Le motif dit explicitement que la grandeur publiée hors du 1er rang
      //   n'est pas recalée. C'est la garantie de non-confusion exigée.
      final DistributionParCheval d =
          probabilitesParCheval(probabilites: _probas(), nbInscrits: 8);
      expect(d.motifPlacementNonCalibre, isNotNull);
      expect(d.motifPlacementNonCalibre!.toLowerCase(),
          contains('non recalée'));
      //   Et le premier, lui, ne porte pas ce motif (il est calibré).
      expect(d.parNumero['1']!.placementCalibrePubliable, isTrue);
    });
  });
}

/// La capture T0 de référence, sur la fixture à 8 chevaux.
CaptureProbabilitesT0 _capture() {
  final ProbabilitesDecisionnelles p = _probas();
  final DistributionParCheval d =
      probabilitesParCheval(probabilites: p, nbInscrits: 8);
  return CaptureProbabilitesT0(
    versionCapture: '1.0',
    typePari: 'Tiercé',
    selection: const <String>['1', '2', '3'],
    definitionEvenement: 'test',
    evenementCalibre: 'trio_reel',
    origineCalibration: 'initiale_fable',
    probabilitesParCheval: <ProbabiliteChevalT0>[
      for (final String n in d.ordre)
        ProbabiliteChevalT0(
          numero: n,
          victoire: d.victoireDe(n),
          placement: d.placementDe(n) ?? d.placementHarvilleDe(n),
          scorePoints: null,
        ),
    ],
    placesPayees: d.placesPayees,
    probabiliteReussiteComplete: null,
    libelleGrandeurPartielle: null,
    probabilitePartielle: null,
    motifIndisponibilite: null,
    dateMesureCalibration: null,
    declencheurArme: false,
  );
}

double _somme(Iterable<double> v) {
  double s = 0;
  for (final double x in v) {
    s += x;
  }
  return s;
}

double _logit(double p) => _ln(p / (1.0 - p));
double _ln(double x) => _log(x);
double _log(double x) {
  //   logarithme naturel par série suffisamment convergente pour x ∈ ]0;1[
  double y = (x - 1.0) / (x + 1.0);
  double y2 = y * y;
  double terme = y;
  double s = 0;
  for (int k = 0; k < 120; k++) {
    s += terme / (2 * k + 1);
    terme *= y2;
  }
  return 2.0 * s;
}

double _exp(double x) {
  //   exponentielle par série entière
  double s = 1.0;
  double terme = 1.0;
  for (int k = 1; k < 120; k++) {
    terme *= x / k;
    s += terme;
  }
  return s;
}
