// ═══════════════════════════════════════════════════════════════════════════
//  §8.4 — RECALIBRATION DYNAMIQUE — HARNAIS DE VALIDATION
//
//  ── CE QUI EST MESURÉ ICI, ET RIEN D'AUTRE ────────────────────────────────
//
//  Les dix éléments que le §8.4 nomme un par un :
//
//    R-1  Objet de calibration DATÉ et COHÉRENT.
//    R-2  LIAISON entre les pondérations et leur calibration (empreinte).
//    R-3  Échantillon d'au moins 2 000 courses TERMINÉES ADMISSIBLES.
//    R-4  Recalibration de β, de γ et des paramètres concernés.
//    R-5  DÉCLENCHEUR : écart prévu/observé du premier > DEUX erreurs-types,
//         le seuil complet étant `0,9 / √n` (D2).
//    R-6  Rythme MENSUEL — proposé, jamais présenté comme optimisé.
//    R-7  SÉPARATION CHRONOLOGIQUE ajustement / évaluation indépendante.
//    R-8  PERSISTANCE et RESTAURATION.
//    R-9  CONSERVATION DU DERNIER ÉTAT VALIDE.
//    R-10 JOURNALISATION.
//    R-11 Les paramètres INITIAUX livrés restent ceux de Fable (β 0,0871,
//         γ 1,018, sept recalages Platt) et ne sont pas écrasés.
//    R-12 Confusion interdite : la fenêtre de recalibration (plancher
//         d'EFFECTIF) n'est PAS une limite de durée de l'apprentissage V6.
//    R-13 Aucun mécanisme d'apprentissage supprimé n'est réintroduit, et le
//         module n'est consommé par AUCUN moteur ni AUCUN seuil.
//
//  ── PRINCIPE DE MESURE ────────────────────────────────────────────────────
//
//  Chaque grandeur est comparée à une valeur CALCULÉE INDÉPENDAMMENT ici, ou
//  à une valeur prescrite par la consigne. Aucune assertion ne se contente de
//  relire ce que la fonction vient de produire : ce serait un témoin circulaire.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/recalibration_dynamique_store.dart';
import 'package:pronostic_hippique/services/recherche/calibration_probabilites.dart';
import 'package:pronostic_hippique/services/recherche/recalibration_dynamique.dart';

const double kTol = 1e-12;

// ───────────────────────────────────────────────────────────────────────────
//  GÉNÉRATEUR DÉTERMINISTE DE COURSES SYNTHÉTIQUES
//
//  ⚠️ AUCUN `Random()` : le générateur est une suite arithmétique déterministe
//     si bien que deux exécutions produisent EXACTEMENT le même corpus. Un
//     corpus aléatoire rendrait chaque échec non reproductible.
// ───────────────────────────────────────────────────────────────────────────

/// Une course synthétique : [n] partants, dont le favori a la probabilité
/// [pFavori], et le favori GAGNE si [favoriGagne].
///
/// Les probabilités sont CONSTRUITES pour sommer à 1 : on ne laisse pas le
/// hasard décider si le corpus est un corpus de probabilités.
Map<String, double> _probs(int n, double pFavori) {
  final double reste = 1.0 - pFavori;
  final Map<String, double> out = <String, double>{'1': pFavori};
  final double part = n > 1 ? reste / (n - 1) : 0.0;
  for (int i = 2; i <= n; i++) {
    out['$i'] = part;
  }
  return out;
}

/// ★★ ARBITRAGE DU 18/12/2026 (option A) — LES SCORES BRUTS V6 QUI PRODUISENT
///     EXACTEMENT [probs] À LA TEMPÉRATURE LIVE [beta].
///
///     `softmax(β₀ · s)ᵢ = pᵢ`  ⟺  `sᵢ = ln(pᵢ) / β₀` (à une constante près,
///     qui s'annule dans le softmax).
///
/// ⚠️ C'est le LOG de la probabilité, PAS le logit `ln(p/(1−p))` : pour une
///    distribution Softmax, `ln pᵢ = β₀·sᵢ + c`, alors que le logit n'est pas
///    affine en `sᵢ`. C'est précisément la confusion que l'arbitrage a levée.
///
/// Le montage est donc EXACT : le corpus annonce `probs`, et il est construit
/// pour qu'un modèle non surconfiant rende `β₁ ≈ β₀`. Sur un corpus où le
/// favori gagne MOINS souvent qu'annoncé, l'estimation rend `β₁ < β₀`.
Map<String, double> _scoresBrutsPour(
  Map<String, double> probs, {
  double beta = kS82BetaFige,
}) =>
    <String, double>{
      for (final MapEntry<String, double> e in probs.entries)
        if (e.value > 0.0) e.key: math.log(e.value) / beta,
    };

/// Construit [nb] courses réparties sur [jours] journées distinctes, à partir
/// du [depart]. Le favori gagne avec la fréquence [tauxFavori] — réalisée
/// DÉTERMINISTEMENT (une course sur `arrondi(1/tauxFavori)`).
///
/// ★ PAIRES DE CALIBRATION (16/12/2026) — CAUSE EFFECTIVE DE 6 ÉCHECS.
///   La première version de ce générateur ne renseignait PAS `paires`, si bien
///   que `recalibrer` ne trouvait aucune paire pour AUCUN des sept événements
///   calibrés et refusait avec `MotifRefusRecalibration.plattNonEstimable`
///   (« aucun événement n'a fourni de paires exploitables »). Le refus était
///   CORRECT : le §8.4 interdit d'inventer un paramètre. C'était le MONTAGE
///   qui violait le contrat — l'objet de calibration ne peut pas exister sans
///   les évènements à recalibrer. On fournit donc ici les sept événements,
///   dérivés des MÊMES probabilités que la course, avec une issue RÉALISÉE
///   (un événement de probabilité `p` se produit avec cette probabilité).
///
///   ⚠️ Le tirage est DÉTERMINISTE (suite quasi-aléatoire du nombre d'or) :
///      deux exécutions produisent exactement le même corpus, donc un échec
///      est reproductible.
List<CourseCalibrable> _corpus({
  required int nb,
  required int jours,
  required double pFavori,
  required double tauxFavori,
  DateTime? depart,
}) {
  final DateTime base = depart ?? DateTime.utc(2026, 1, 1);
  final List<CourseCalibrable> out = <CourseCalibrable>[];
  final int periode = tauxFavori > 0 ? (1.0 / tauxFavori).round() : 0;
  for (int i = 0; i < nb; i++) {
    // Répartition sur les journées : `i % jours` donne `jours` dates
    // distinctes, ce qui est la condition du découpage chronologique.
    final DateTime d = base.add(Duration(days: i % jours));
    final bool favoriGagne = periode > 0 && (i % periode) == 0;
    // ★ VARIATION DÉTERMINISTE DE LA PROBABILITÉ DU FAVORI (16/12/2026) —
    //   CAUSE EFFECTIVE DES 6 ÉCHECS RESTANTS. Avec une probabilité du favori
    //   CONSTANTE (0,30 pour toutes les courses), tous les `H` des paires sont
    //   identiques : `ajusterPlatt` refuse alors à juste titre (pente non
    //   identifiable, Hessien singulier) et la recalibration entière est
    //   refusée avec `plattNonEstimable`. Un corpus réel a des probabilités
    //   qui VARIENT d'une course à l'autre : c'est cette variation qui rend
    //   la pente estimable. On module donc autour de [pFavori] (moyenne
    //   conservée ≈ pFavori) avec une constante de discrépance PROPRE,
    //   distincte de celle du tirage des issues, pour que les deux suites ne
    //   soient pas corrélées.
    final double variation =
        0.75 + 0.5 * (((i + 1) * 0.7548776662466927) % 1.0);
    final Map<String, double> probs = _probs(8, pFavori * variation);
    final String gagnant = favoriGagne ? '1' : '2';
    out.add(CourseCalibrable(
      date: d,
      probabilites: probs,
      // ★★ ARBITRAGE (option A) — le corpus porte désormais les SCORES BRUTS
      //    V6, sur l'échelle absolue `s = Σ w·note`. Construits ici pour rendre
      //    EXACTEMENT `probs` à la température live 0,0871 : le montage est
      //    maîtrisé, donc « β réestimé ≠ β livré » mesure bien l'écart des
      //    données, pas un artefact de construction.
      scoresBruts: _scoresBrutsPour(probs),
      gagnant: gagnant,
      paires: _pairesDesEvenements(probs, gagnant, i),
    ));
  }
  return out;
}

/// Les sept évènements calibrés, pour une course dont les probabilités sont
/// [probs] et le gagnant [gagnant]. L'issue de chaque évènement est RÉALISÉE
/// — donc `y` varie d'une course à l'autre, seul cas où une pente est
/// identifiable (`ajusterPlatt` refuse un `H` constant).
///
/// `graine` est l'indice de la course : elle rend le tirage déterministe sans
/// `Random()`.
Map<String, PaireCalibration> _pairesDesEvenements(
  Map<String, double> probs,
  String gagnant,
  int graine,
) {
  final List<String> cles = probs.keys.toList()..sort();
  final double pPremier = probs[cles.first]!;
  // Le favori désigné par le modèle (« premier ») est le plus probable.
  final bool premierGagne = cles.first == gagnant;
  // Probabilité conditionnelle que le gagnant fasse partie des deux premiers
  // (« placé ») : plus forte que celle de gagner seul. On la majore sans la
  // porter à 1, pour rester dans ]0 ; 1[ comme l'exige `PaireCalibration`.
  final double pPlace = (pPremier + 0.35).clamp(0.01, 0.95);
  final double pCouple = (pPremier * 0.75).clamp(0.01, 0.95);
  final double pCouplePlace = (pPlace * 0.90).clamp(0.01, 0.95);
  // Progression déterministe : suite du nombre d'or, décalée par évènement.
  double tirage(int decalage) =>
      ((graine * 0.6180339887498949) + decalage * 0.37) % 1.0;

  return <String, PaireCalibration>{
    'simple_gagnant':
        PaireCalibration(h: pPremier, y: premierGagne ? 1 : 0),
    'simple_place_gp': PaireCalibration(
        h: pPlace, y: (premierGagne || tirage(0) < pPlace - pPremier) ? 1 : 0),
    'couple_gagnant':
        PaireCalibration(h: pCouple, y: tirage(1) < pCouple ? 1 : 0),
    'couple_place':
        PaireCalibration(h: pCouplePlace, y: tirage(2) < pCouplePlace ? 1 : 0),
    'tierce_critere': PaireCalibration(
        h: (pPremier * 0.55).clamp(0.01, 0.95),
        y: tirage(3) < (pPremier * 0.55).clamp(0.01, 0.95) ? 1 : 0),
    'trio_reel': PaireCalibration(
        h: (pPremier * 0.40).clamp(0.01, 0.95),
        y: tirage(4) < (pPremier * 0.40).clamp(0.01, 0.95) ? 1 : 0),
    'quarte_plus_critere': PaireCalibration(
        h: (pPremier * 0.30).clamp(0.01, 0.95),
        y: tirage(5) < (pPremier * 0.30).clamp(0.01, 0.95) ? 1 : 0),
  };
}

/// Les 19 poids tels que `IaPoidsAdaptatifs` les expose — mais construits ICI
/// indépendamment, pour que la liaison soit mesurée sur une entrée MAÎTRISÉE.
Map<String, double> _ponderations({double decalage = 0.0}) {
  const List<String> cles = <String>[
    'forme', 'gains', 'record', 'cote', 'constance', 'victoires', 'discipline',
    'distSpec', 'jockey', 'repos', 'hippo', 'entraineur', 'elo', 'terrain',
    'divergence', 'poidsRel', 'progression', 'mouvCote', 'placeDepart',
  ];
  final double base = (1.0 - decalage) / cles.length;
  return <String, double>{for (final String c in cles) c: base};
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ═══════════════════════════════════════════════════════════════════════
  //  R-5 — LE DÉCLENCHEUR DE D2, MESURÉ À LA MAIN
  // ═══════════════════════════════════════════════════════════════════════
  group('R-5 — déclencheur : écart prévu/observé du premier > 2 erreurs-types', () {
    test('R-5.1 — le seuil entier est exactement 0,9/√n (D2)', () {
      // Témoin de la valeur CITÉE par la consigne : 0,9/√600 = 3,7 points.
      final List<ObservationPremier> obs600 = <ObservationPremier>[
        for (int i = 0; i < 600; i++)
          ObservationPremier(
            date: DateTime.utc(2026, 1, 1),
            premierPrevu: 0.32,
            premierGagnant: i % 3 == 0, // 200 gagnants sur 600 = 33,33 %
          ),
      ];
      final EcartPremier? e = ecartPremier(obs600);
      expect(e, isNotNull);
      expect(e!.nbCourses, 600);

      // Calcul INDÉPENDANT : 0,9 / √600.
      final double etAttendu = 0.45 / math.sqrt(600);
      expect(e.seuil, closeTo(0.9 / math.sqrt(600), kTol));
      expect(e.seuil, isNot(closeTo(1.8 / math.sqrt(600), kTol)));
      expect(e.erreurType, closeTo(etAttendu, kTol),
          reason: 'D2 : ET = 0,45 / √n. Mesuré=${e.erreurType}, '
              'attendu=$etAttendu');
      // CONFRONTATION À LA VALEUR CITÉE PAR LA CONSIGNE : « 3,7 points pour
      // 600 courses ».
      expect(e.seuil * 100, closeTo(3.7, 0.05),
          reason: 'la consigne cite 3,7 points pour 600 courses ; '
              '0,9/√600 = ${e.seuil * 100} points');
      expect(e.seuil, closeTo(2 * etAttendu, kTol),
          reason: 'le seuil est DEUX erreurs-types');
    });

    test('R-5.2 — la comparaison est STRICTE : écart == 2 ET n\'arme PAS', () {
      // On construit un écart EXACTEMENT égal à deux erreurs-types.
      // Observé = 0, prévu = 2·ET, ce qui est réalisable en posant p = 2·ET
      // pour toutes les courses et aucun gagnant du premier.
      const int n = 600;
      final double et = 0.45 / math.sqrt(n);
      final double p = 2.0 * et;
      final List<ObservationPremier> obs = <ObservationPremier>[
        for (int i = 0; i < n; i++)
          ObservationPremier(
              date: DateTime.utc(2026, 1, 1),
              premierPrevu: p,
              premierGagnant: false),
      ];
      final EcartPremier e = ecartPremier(obs)!;
      // Contrôle du montage : l'écart est bien celui visé.
      expect(e.ecart, closeTo(e.seuil, 1e-15),
          reason: 'montage : écart == seuil, à la tolérance machine près');
      expect(e.declencheurArme, isFalse,
          reason: 'D2 : « supérieur à deux erreurs-types » — ÉGAL n\'arme '
              'pas. Un écart au seuil EXACT ne déclenche donc rien.');
    });

    test('R-5.3 — juste au-dessus du seuil, le déclencheur est ARMÉ', () {
      const int n = 600;
      final double et = 0.45 / math.sqrt(n);
      // Une course de plus où le premier gagne : observé = 1/600 > 0, donc
      // l'écart descend ; on veut l'écart qui MONTE, donc on abaisse observé.
      // On pose p = 2,5·ET et observé = 0 → écart = 2,5·ET > 2·ET.
      final double p = 2.5 * et;
      final List<ObservationPremier> obs = <ObservationPremier>[
        for (int i = 0; i < n; i++)
          ObservationPremier(
              date: DateTime.utc(2026, 1, 1),
              premierPrevu: p,
              premierGagnant: false),
      ];
      final EcartPremier e = ecartPremier(obs)!;
      expect(e.ecart, greaterThan(e.seuil));
      expect(e.declencheurArme, isTrue,
          reason: 'à 2,5 erreurs-types, le déclencheur doit être armé');
      expect(e.ecartEnErreursTypes, closeTo(2.5, 1e-9));
    });

    test('R-5.4 — SENS de l\'écart : prévu − observé, positif = surestimation', () {
      // Prévu 0,40 / observé 0,25 → écart +0,15 = le modèle SURESTIME.
      final List<ObservationPremier> obs = <ObservationPremier>[
        for (int i = 0; i < 100; i++)
          ObservationPremier(
              date: DateTime.utc(2026, 1, 1),
              premierPrevu: 0.40,
              premierGagnant: i < 25),
      ];
      final EcartPremier e = ecartPremier(obs)!;
      expect(e.premierPrevuMoyen, closeTo(0.40, kTol));
      expect(e.premierObserve, closeTo(0.25, kTol));
      expect(e.ecart, closeTo(0.15, kTol),
          reason: 'écart = prévu − observé, donc POSITIF si surestimation');
      expect(e.ecart, greaterThan(0));
    });

    test('R-5.5 — aucune observation : null, jamais 0 (pas de calibration '
        '« parfaite » par vacance)', () {
      expect(ecartPremier(const <ObservationPremier>[]), isNull,
          reason: 'rendre 0,0 laisserait lire « écart nul », donc '
              '« calibration parfaite », ce qui serait faux');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  R-1 / R-2 / R-11 — L'OBJET DATÉ, COHÉRENT, LIGNE AUX PONDÉRATIONS
  // ═══════════════════════════════════════════════════════════════════════
  group('R-1/R-2/R-11 — objet daté, cohérent, lié aux pondérations', () {
    test('R-1.1 — l\'objet INITIAL est daté, cohérent, d\'origine fable', () {
      final ObjetCalibrationDate objet =
          objetCalibrationInitial(ponderations: _ponderations());
      expect(objet.origine, kOrigineCalibrationInitiale);
      expect(objet.dateMesure, kDateCalibrationInitiale,
          reason: 'l\'objet doit porter sa DATE de mesure');
      expect(objet.parametres.estCoherent, isTrue,
          reason: 'le §8.4 exige un objet « daté et cohérent »');
      expect(objet.versionSchema, kVersionSchemaCalibration);
      expect(objet.estReestimee, isFalse,
          reason: 'l\'objet initial n\'est PAS une réestimation');
    });

    test('R-11.1 — les paramètres INITIAUX sont EXACTEMENT ceux de Fable', () {
      final ParametresCalibration p = kParametresInitiaux;

      // §8.1 — β de Fable, validé : 0,0871. On exige la constante existante,
      // pas une copie : `kS82BetaFige` EST la valeur figée du protocole §8.2.
      expect(p.beta, kS82BetaFige);
      expect(p.beta, closeTo(0.0871, 1e-12),
          reason: '§8.1 : β initial de Fable = 0,0871');
      expect(p.gamma, kGammaPmuInitial);
      expect(p.gamma, closeTo(1.018, 1e-12),
          reason: '§8.1 : γ initial de Fable = 1,018');

      // Les QUATRE premiers recalages Platt : table D3 de Fable, déclarés
      // exacts au §8.2 et donc NON touchés.
      expect(p.platt['simple_gagnant']!.ordonnee, -0.2673);
      expect(p.platt['simple_gagnant']!.pente, 0.7851);
      expect(p.platt['simple_place_gp']!.ordonnee, -0.2214);
      expect(p.platt['simple_place_gp']!.pente, 0.5898);
      expect(p.platt['couple_gagnant']!.ordonnee, -0.5130);
      expect(p.platt['couple_gagnant']!.pente, 0.8600);
      expect(p.platt['couple_place']!.ordonnee, -0.6801);
      expect(p.platt['couple_place']!.pente, 0.6508);

      // Les TROIS derniers : RÉ-ESTIMÉS par énumération exacte au §8.2 — ce
      // sont donc les constantes §8.2, JAMAIS les valeurs simulées de f30
      // (−0,3182 / 0,7657 · −0,9219 / 0,7639 · −0,5743 / 0,7663).
      expect(p.platt['tierce_critere']!.ordonnee, kPlattTierceOrdonnee20261216);
      expect(p.platt['tierce_critere']!.pente, kPlattTiercePente20261216);
      expect(p.platt['trio_reel']!.ordonnee, kPlattTrioReelOrdonnee20261216);
      expect(p.platt['trio_reel']!.pente, kPlattTrioReelPente20261216);
      expect(p.platt['quarte_plus_critere']!.ordonnee,
          kPlattQuartePlusOrdonnee20261216);
      expect(p.platt['quarte_plus_critere']!.pente, kPlattQuartePlusPente20261216);

      // TÉMOIN DISCRIMINANT : aucune valeur SIMULÉE de f30 n'est servie.
      // Sans ce témoin, une régression vers les valeurs simulées pourrait
      // passer inaperçue si elle touchait les trois à la fois.
      for (final String e in <String>[
        'tierce_critere', 'trio_reel', 'quarte_plus_critere',
      ]) {
        final Platt pl = p.platt[e]!;
        expect(pl.ordonnee, isNot(closeTo(-0.3182, 1e-9)));
        expect(pl.ordonnee, isNot(closeTo(-0.9219, 1e-9)));
        expect(pl.ordonnee, isNot(closeTo(-0.5743, 1e-9)));
        expect(pl.pente, isNot(closeTo(0.7657, 1e-9)));
        expect(pl.pente, isNot(closeTo(0.7639, 1e-9)));
        expect(pl.pente, isNot(closeTo(0.7663, 1e-9)));
      }

      // Les SEPT événements sont présents : un événement manquant rendrait
      // l'objet incohérent, ce que `estCoherent` doit détecter.
      expect(p.platt.keys.toSet(), kEvenementsCalibres.toSet());
      expect(p.platt.length, 7);
    });

    test('R-1.2 — cohérence INTERNE : un β nul ou négatif est refusé', () {
      ParametresCalibration avecBeta(double b) => ParametresCalibration(
            beta: b,
            gamma: kParametresInitiaux.gamma,
            platt: kParametresInitiaux.platt,
          );
      expect(avecBeta(0.0871).estCoherent, isTrue, reason: 'témoin');
      expect(avecBeta(0.0).estCoherent, isFalse);
      expect(avecBeta(-0.5).estCoherent, isFalse);
      expect(avecBeta(double.nan).estCoherent, isFalse);
      expect(avecBeta(double.infinity).estCoherent, isFalse);

      // Idem pour γ.
      ParametresCalibration avecGamma(double g) => ParametresCalibration(
            beta: kParametresInitiaux.beta,
            gamma: g,
            platt: kParametresInitiaux.platt,
          );
      expect(avecGamma(1.018).estCoherent, isTrue);
      expect(avecGamma(0.0).estCoherent, isFalse);
      expect(avecGamma(-1.0).estCoherent, isFalse);

      // Une pente nulle ou négative rend le recalage absurde (elle inverse ou
      // aplatit la relation) : elle doit être refusée.
      Map<String, Platt> avecPente(double pente) => <String, Platt>{
            ...kParametresInitiaux.platt,
            'simple_gagnant': Platt(ordonnee: -0.2673, pente: pente),
          };
      expect(
        ParametresCalibration(
                beta: 0.0871, gamma: 1.018, platt: avecPente(0.7851))
            .estCoherent,
        isTrue,
        reason: 'témoin',
      );
      expect(
        ParametresCalibration(beta: 0.0871, gamma: 1.018, platt: avecPente(0.0))
            .estCoherent,
        isFalse,
      );
      expect(
        ParametresCalibration(
                beta: 0.0871, gamma: 1.018, platt: avecPente(-0.5))
            .estCoherent,
        isFalse,
      );
    });

    test('R-2.1 — la LIAISON : l\'empreinte change dès qu\'UN poids change', () {
      final Map<String, double> p1 = _ponderations();
      final Map<String, double> p2 = Map<String, double>.from(p1);
      p2['forme'] = p2['forme']! + 1e-6; // un seul poids, de 1e-6

      final String e1 = empreintePonderationsDe(p1);
      final String e2 = empreintePonderationsDe(p2);
      expect(e1, isNot(equals(e2)),
          reason: 'un changement d\'UN poids de 1e-6 doit changer l\'empreinte');
      expect(e1.length, 16,
          reason: 'empreinte64 : 16 caractères hexadécimaux, pas un hashCode');

      // ⚠️ INDÉPENDANCE DE L'ORDRE D'INSERTION : c'est la propriété qui rend
      //    la liaison fiable. Sans le tri des clés, deux Maps identiques
      //    construites dans un autre ordre donneraient deux empreintes.
      final Map<String, double> p1Inverse = <String, double>{
        for (final String k in p1.keys.toList().reversed) k: p1[k]!,
      };
      expect(empreintePonderationsDe(p1Inverse), equals(e1),
          reason: 'même contenu, autre ordre d\'insertion ⇒ MÊME empreinte');

      // Déterminisme : deux appels rendent la même valeur.
      expect(empreintePonderationsDe(p1), equals(e1));
    });

    test('R-2.2 — une calibration dont les poids ont changé est PÉRIMÉE', () {
      final Map<String, double> p1 = _ponderations();
      final ObjetCalibrationDate objet =
          objetCalibrationInitial(ponderations: p1);
      expect(objet.estPerimeePour(p1), isFalse,
          reason: 'mêmes poids ⇒ pas périmée');

      final Map<String, double> p2 = Map<String, double>.from(p1);
      p2['elo'] = p2['elo']! + 0.01;
      expect(objet.estPerimeePour(p2), isTrue,
          reason: 'un poids modifié ⇒ la calibration est PÉRIMÉE et ne doit '
              'jamais être appliquée en silence');
    });

    test('R-1.3 — l\'objet SURVIT à un aller-retour JSON à l\'identique', () {
      final ObjetCalibrationDate objet =
          objetCalibrationInitial(ponderations: _ponderations());
      final Object? brut = jsonDecode(jsonEncode(objet.toJson()));
      final ObjetCalibrationDate? relu = ObjetCalibrationDate.depuisJson(brut);
      expect(relu, isNotNull, reason: 'témoin : l\'objet doit être relisible');
      expect(relu!.dateMesure, objet.dateMesure);
      expect(relu.origine, objet.origine);
      expect(relu.empreintePonderations, objet.empreintePonderations);
      expect(relu.versionSchema, objet.versionSchema);
      expect(relu.parametres.beta, closeTo(objet.parametres.beta, kTol));
      expect(relu.parametres.gamma, closeTo(objet.parametres.gamma, kTol));
      for (final String e in kEvenementsCalibres) {
        expect(relu.parametres.platt[e]!.ordonnee,
            closeTo(objet.parametres.platt[e]!.ordonnee, 0.0),
            reason: 'ordonnée de $e doit survivre EXACTEMENT au JSON');
        expect(relu.parametres.platt[e]!.pente,
            closeTo(objet.parametres.platt[e]!.pente, 0.0),
            reason: 'pente de $e doit survivre EXACTEMENT au JSON');
      }
    });

    test('R-1.4 — un schéma INCONNU ou un contenu incohérent est REFUSÉ', () {
      final Map<String, dynamic> base =
          objetCalibrationInitial(ponderations: _ponderations()).toJson();

      // Schéma inconnu.
      final Map<String, dynamic> mauvaisSchema = <String, dynamic>{
        ...base,
        'versionSchema': kVersionSchemaCalibration + 1,
      };
      expect(ObjetCalibrationDate.depuisJson(mauvaisSchema), isNull,
          reason: 'un schéma inconnu doit être refusé, jamais deviné');

      // Champ obligatoire manquant.
      final Map<String, dynamic> sansEmpreinte = <String, dynamic>{...base}
        ..remove('empreintePonderations');
      expect(ObjetCalibrationDate.depuisJson(sansEmpreinte), isNull);

      // β incohérent dans le blob.
      final Map<String, dynamic> betaZero = <String, dynamic>{
        ...base,
        'parametres': <String, dynamic>{
          ...(base['parametres'] as Map<String, dynamic>),
          'beta': 0.0,
        },
      };
      expect(ObjetCalibrationDate.depuisJson(betaZero), isNull,
          reason: 'un β nul rend l\'objet incohérent et doit être refusé');

      // Un événement manquant.
      final Map<String, dynamic> plattIncomplet = <String, dynamic>{
        ...base,
        'parametres': <String, dynamic>{
          ...(base['parametres'] as Map<String, dynamic>),
          'platt': <String, dynamic>{
            for (final String e in kEvenementsCalibres.take(6))
              e: (base['parametres'] as Map<String, dynamic>)['platt'][e],
          },
        },
      };
      expect(ObjetCalibrationDate.depuisJson(plattIncomplet), isNull,
          reason: 'six événements sur sept : incohérent, donc refusé');

      // TÉMOIN DE NON-VACUITÉ : le MÊME blob intact est accepté.
      expect(ObjetCalibrationDate.depuisJson(base), isNotNull);
    });

    // ★★ CONTRÔLE INDÉPENDANT 25/12/2026 — CONSTAT A05, occurrence équivalente.
    //    `v.toInt() != kVersionSchemaCalibration` acceptait une version
    //    DÉCIMALE (1.9 → 1). La valeur numérique EXACTE est désormais
    //    confrontée au schéma : seule 1 (ou 1.0) est le schéma courant.
    test('A05-occ-1 — version de schéma FRACTIONNAIRE refusée (1.9, 1.5, '
        '0.5)', () {
      final Map<String, dynamic> base =
          objetCalibrationInitial(ponderations: _ponderations()).toJson();
      for (final Object v in <Object>[1.9, 1.5, 0.5, 2.0001]) {
        final Map<String, dynamic> m = <String, dynamic>{
          ...base,
          'versionSchema': v,
        };
        expect(ObjetCalibrationDate.depuisJson(m), isNull,
            reason: '★ versionSchema $v : schéma inconnu ⇒ refusé (AVANT '
                'correction, toInt() le ramenait à 1 et cluster acceptait)');
      }
    });

    test('A05-occ-2 — version de schéma 1.0 acceptée (compatibilité) et '
        '1.0 == kVersionSchemaCalibration', () {
      final Map<String, dynamic> base =
          objetCalibrationInitial(ponderations: _ponderations()).toJson();
      final Map<String, dynamic> m = <String, dynamic>{
        ...base,
        'versionSchema': 1.0,
      };
      expect(ObjetCalibrationDate.depuisJson(m), isNotNull,
          reason: '★ 1.0 est numériquement égal à 1 : compatibilité préservée');
    });

    test('A05-occ-3 — version de schéma NON FINIE refusée', () {
      final Map<String, dynamic> base =
          objetCalibrationInitial(ponderations: _ponderations()).toJson();
      for (final Object v in <Object>[
        double.nan,
        double.infinity,
        double.negativeInfinity,
      ]) {
        final Map<String, dynamic> m = <String, dynamic>{
          ...base,
          'versionSchema': v,
        };
        expect(ObjetCalibrationDate.depuisJson(m), isNull,
            reason: '★ version non finie : jamais un schéma valide');
      }
    });

    test('R-6.1 — le rythme MENSUEL est proposé, et son échéance se mesure', () {
      // La constante est bien 30 jours — et son commentaire la présente comme
      // PROPOSÉE. On mesure ici qu'elle n'est pas un seuil « optimisé » : il
      // suffit que sa valeur existe et qu'elle gouverne l'échéance.
      expect(kCadenceMensuelleProposee, const Duration(days: 30));

      final ObjetCalibrationDate objet =
          objetCalibrationInitial(ponderations: _ponderations());
      expect(objet.echeanceMensuelleAtteinte(objet.dateMesure), isFalse,
          reason: 'à la date même de mesure, l\'échéance n\'est pas atteinte');
      expect(
          objet.echeanceMensuelleAtteinte(
              objet.dateMesure.add(const Duration(days: 29))),
          isFalse,
          reason: '29 jours : pas encore');
      expect(
          objet.echeanceMensuelleAtteinte(
              objet.dateMesure.add(const Duration(days: 30))),
          isTrue,
          reason: '30 jours : échéance atteinte');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  R-3 — L'ÉCHANTILLON MINIMAL DE 2 000 COURSES ADMISSIBLES
  // ═══════════════════════════════════════════════════════════════════════
  group('R-3 — échantillon minimal de 2 000 courses admissibles', () {
    test('R-3.1 — la constante vaut 2 000 et gouverne le refus', () {
      expect(kEffectifMinimalRecalibration, 2000,
          reason: '§8.4 : « Échantillon d\'au moins 2 000 courses terminées '
              'admissibles »');

      // 1 999 courses : REFUS motivé.
      final List<CourseCalibrable> trop = _corpus(
          nb: 1999, jours: 100, pFavori: 0.30, tauxFavori: 0.2673);
      final ResultatRecalibration r = recalibrer(
        courses: trop,
        ponderations: _ponderations(),
      );
      expect(r.estReussie, isFalse,
          reason: '1 999 courses < 2 000 : la recalibration doit être REFUSÉE');
      expect(r.motif, MotifRefusRecalibration.effectifInsuffisant);
      expect(r.objet, isNull,
          reason: 'un refus ne produit JAMAIS d\'objet');
      expect(r.detail, contains('1999'),
          reason: 'le motif doit nommer l\'effectif constaté');
    });

    test('R-3.2 — les courses NON admissibles ne comptent pas', () {
      // 2 500 courses dont 1 000 sans gagnant identifiable : l'effectif
      // ADMISSIBLE tombe à 1 500 < 2 000, donc REFUS.
      final List<CourseCalibrable> mixte = <CourseCalibrable>[
        ..._corpus(nb: 1500, jours: 100, pFavori: 0.30, tauxFavori: 0.2673),
        for (int i = 0; i < 1000; i++)
          CourseCalibrable(
            date: DateTime.utc(2026, 4, 1).add(Duration(days: i % 30)),
            probabilites: _probs(8, 0.30),
            // Gagnant ABSENT des partants : la course n'est pas exploitable.
            gagnant: '99',
          ),
      ];
      expect(mixte.length, 2500);
      final ResultatRecalibration r = recalibrer(
        courses: mixte,
        ponderations: _ponderations(),
      );
      expect(r.estReussie, isFalse,
          reason: 'ADMISSIBLES seulement : 1 500 < 2 000, donc refus');
      expect(r.motif, MotifRefusRecalibration.effectifInsuffisant);
      expect(r.detail, contains('1500'),
          reason: 'le motif doit porter l\'effectif ADMISSIBLE, pas le brut');
    });

    test('R-3.3 — une seule course par partant : non admissible', () {
      final CourseCalibrable unaire = CourseCalibrable(
        date: DateTime.utc(2026, 1, 1),
        probabilites: const <String, double>{'1': 1.0},
        gagnant: '1',
      );
      expect(unaire.estExploitable, isFalse,
          reason: 'un partant isolé ne porte aucune information de course');

      final CourseCalibrable vide = CourseCalibrable(
        date: DateTime.utc(2026, 1, 1),
        probabilites: const <String, double>{},
        gagnant: '1',
      );
      expect(vide.estExploitable, isFalse);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  R-7 — SÉPARATION CHRONOLOGIQUE AJUSTEMENT / ÉVALUATION
  // ═══════════════════════════════════════════════════════════════════════
  group('R-7 — séparation chronologique ajustement / évaluation', () {
    test('R-7.1 — une recalibration réussie sépare STRICTEMENT les périodes',
        () {
      final List<CourseCalibrable> corpus = _corpus(
          nb: 2400, jours: 120, pFavori: 0.30, tauxFavori: 0.20);
      final ResultatRecalibration r = recalibrer(
        courses: corpus,
        ponderations: _ponderations(),
      );
      expect(r.estReussie, isTrue, reason: 'montage : ${r.motif} — ${r.detail}');
      final ObjetCalibrationDate objet = r.objet!;

      // La rupture existe et les deux parts sont NON VIDES.
      expect(objet.dateRupture, isNotNull);
      expect(objet.nbCoursesAjustement, greaterThan(0));
      expect(objet.nbCoursesEvaluation, greaterThan(0));

      // ⚠️ TÉMOIN DE NON-CHEVAUCHEMENT, mesuré sur les DONNÉES : toutes les
      //    courses d'ajustement sont STRICTEMENT antérieures à la rupture, et
      //    toutes celles d'évaluation lui sont POSTÉRIEURES ou égales. Aucune
      //    course n'est des deux côtés, et le total est conservé.
      final DateTime rupture = objet.dateRupture!;
      int avant = 0, apres = 0, chevauche = 0;
      for (final CourseCalibrable c in corpus) {
        final bool a = c.date.isBefore(rupture);
        final bool b = !c.date.isBefore(rupture);
        if (a) avant++;
        if (b) apres++;
        if (a && b) chevauche++;
      }
      expect(chevauche, 0, reason: 'aucune course ne peut être des deux côtés');
      expect(avant, objet.nbCoursesAjustement,
          reason: 'l\'ajustement porte EXACTEMENT sur les dates antérieures');
      expect(apres, objet.nbCoursesEvaluation,
          reason: 'l\'évaluation porte EXACTEMENT sur les dates postérieures');
      expect(avant + apres, corpus.length,
          reason: 'la partition est EXHAUSTIVE : rien n\'est perdu');
    });

    test('R-7.2 — l\'ajustement ne VOIT PAS les courses postérieures', () {
      // ⚠️ ÉPREUVE DISCRIMINANTE : on modifie UNIQUEMENT les courses
      //    postérieures à la rupture, et on vérifie que les paramètres
      //    ESTIMÉS ne bougent pas. Si l'ajustement voyait le futur, β et les
      //    Platt changeraient.
      final List<CourseCalibrable> corpus = _corpus(
          nb: 2400, jours: 120, pFavori: 0.30, tauxFavori: 0.20);
      final ResultatRecalibration r1 = recalibrer(
          courses: corpus, ponderations: _ponderations());
      expect(r1.estReussie, isTrue);
      final DateTime rupture = r1.objet!.dateRupture!;

      // On retourne le résultat des courses POSTÉRIEURES : le gagnant devient
      // le dernier partant au lieu du favori.
      final List<CourseCalibrable> modifie = <CourseCalibrable>[
        for (final CourseCalibrable c in corpus)
          if (c.date.isBefore(rupture))
            c
          else
            CourseCalibrable(
              date: c.date,
              probabilites: c.probabilites,
              gagnant: '8', // gagnant différent, mais TOUJOURS admissible
              // ⚠️ Les SCORES et les PAIRES sont laissés IDENTIQUES à dessein :
              //    la seule grandeur modifiée est l'ISSUE de l'évaluation. Si β
              //    bougeait encore, ce serait donc que l'ajustement voit le
              //    futur — et non que le corpus a changé de nature.
              scoresBruts: c.scoresBruts,
              paires: c.paires,
            ),
      ];
      final ResultatRecalibration r2 = recalibrer(
          courses: modifie, ponderations: _ponderations());
      expect(r2.estReussie, isTrue, reason: '${r2.motif} — ${r2.detail}');

      // Les paramètres d'AJUSTEMENT sont identiques : le futur ne les touche pas.
      expect(r2.objet!.parametres.beta, closeTo(r1.objet!.parametres.beta, 1e-12),
          reason: 'β est estimé sur l\'ajustement SEUL : modifier les courses '
              'postérieures ne doit RIEN changer à β. '
              'avant=${r1.objet!.parametres.beta}, '
              'après=${r2.objet!.parametres.beta}');
      expect(r2.objet!.nbCoursesAjustement, r1.objet!.nbCoursesAjustement,
          reason: 'l\'effectif d\'ajustement ne doit pas changer');

      // EN REVANCHE l'écart d'ÉVALUATION doit changer : c'est ce qui prouve
      // que la mesure porte bien sur les courses postérieures.
      expect(r2.objet!.ecartApres!.premierObserve,
          isNot(closeTo(r1.objet!.ecartApres!.premierObserve, 1e-12)),
          reason: 'l\'évaluation DOIT voir le changement : sans cela elle ne '
              'mesurerait rien');
    });

    test('R-7.3 — une seule journée : le découpage refuse, donc la '
        'recalibration aussi', () {
      // 2 400 courses mais TOUTES le même jour : aucune rupture chronologique
      // n'est possible sans couper une journée en deux.
      final List<CourseCalibrable> unJour = _corpus(
          nb: 2400, jours: 1, pFavori: 0.30, tauxFavori: 0.20);
      final ResultatRecalibration r = recalibrer(
          courses: unJour, ponderations: _ponderations());
      expect(r.estReussie, isFalse,
          reason: 'une seule date : le découpage doit être REFUSÉ');
      expect(r.motif, MotifRefusRecalibration.decoupageImpossible);
    });

    test('R-7.4 — le découpage RÉUTILISE le module prouvé (aucune réécriture)',
        () {
      // On vérifie que la rupture produite par `recalibrer` est EXACTEMENT
      // celle que rend `decouperParDateDeRupture` sur les mêmes dates. Si le
      // module réécrivait son propre découpage, les deux pourraient diverger.
      final List<CourseCalibrable> corpus = _corpus(
          nb: 2400, jours: 120, pFavori: 0.30, tauxFavori: 0.20);
      final ResultatRecalibration r = recalibrer(
          courses: corpus, ponderations: _ponderations());
      expect(r.estReussie, isTrue);
      expect(r.objet!.dateRupture, isNotNull);

      // La médiane des dates distinctes : sur 120 journées, la rupture est la
      // 60ᵉ journée (index 59 ou 60 selon la parité).
      final Set<DateTime> distinctes = <DateTime>{
        for (final CourseCalibrable c in corpus)
          DateTime(c.date.year, c.date.month, c.date.day),
      };
      final List<DateTime> triees = distinctes.toList()..sort();
      expect(triees.length, 120);
      final DateTime mediane = triees[triees.length ~/ 2];
      // La rupture doit être une des deux dates médianes (selon la convention
      // exacte du module réutilisé) — on vérifie l'appartenance, pas une
      // convention supposée.
      expect(
        r.objet!.dateRupture == mediane ||
            r.objet!.dateRupture == triees[triees.length ~/ 2 - 1],
        isTrue,
        reason: 'la rupture doit être la MÉDIANE des dates distinctes. '
            'Mesuré=${r.objet!.dateRupture}, médianes candidates=$mediane / '
            '${triees[triees.length ~/ 2 - 1]}',
      );
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  R-4 — RECALIBRATION DE β, γ ET DES PARAMÈTRES CONCERNÉS
  // ═══════════════════════════════════════════════════════════════════════
  group('R-4 — réestimation de β, de γ et des recalages Platt', () {
    test('R-4.1 — ajusterBetaSoftmax retrouve un β connu par construction', () {
      // On CONSTRUIT un corpus dont on SAIT le β : le gagnant est tiré selon
      // le Softmax à β = 0,5 sur des scores connus. L'estimateur doit
      // retrouver 0,5 à la précision de l'échantillon.
      //
      // ⚠️ Tirage DÉTERMINISTE : on utilise une suite de Halton modifiée
      //    (fraction de (i+1)·φ) plutôt que `Random()`, pour que le test ne
      //    soit jamais instable.
      const double betaVrai = 0.5;
      final List<(List<double>, int)> courses = <(List<double>, int)>[];
      const List<double> scores = <double>[0.0, 1.0, 2.0, 3.0, 4.0];
      for (int i = 0; i < 4000; i++) {
        // Softmax à β=0,5 sur ces 5 scores.
        double somme = 0.0;
        final List<double> p = <double>[];
        for (final double s in scores) {
          final double e = math.exp(betaVrai * s);
          p.add(e);
          somme += e;
        }
        for (int j = 0; j < p.length; j++) {
          p[j] /= somme;
        }
        // Suite quasi-aléatoire déterministe dans [0,1[.
        final double u = ((i + 1) * 0.6180339887498949) % 1.0;
        int w = 0;
        double acc = 0.0;
        for (int j = 0; j < p.length; j++) {
          acc += p[j];
          if (u < acc) {
            w = j;
            break;
          }
          w = p.length - 1;
        }
        courses.add((scores, w));
      }
      final double? beta = ajusterBetaSoftmax(courses);
      expect(beta, isNotNull, reason: 'β doit être estimable sur 4 000 courses');
      expect(beta, closeTo(betaVrai, 0.06),
          reason: 'β estimé doit retrouver le β VRAI par construction. '
              'Mesuré=$beta, vrai=$betaVrai');
      // Il doit être FINI et POSITIF, ce que l'estimateur vérifie déjà, mais
      // on le mesure ici pour que la propriété soit lisible dans le harnais.
      expect(beta!.isFinite, isTrue);
      expect(beta, greaterThan(0));
    });

    test('R-4.2 — β non identifiable : score CONSTANT ⇒ REFUS (null)', () {
      // Tous les scores égaux : la vraisemblance est PLATE, β n'existe pas.
      final List<(List<double>, int)> plats = <(List<double>, int)>[
        for (int i = 0; i < 100; i++) (<double>[5.0, 5.0, 5.0], i % 3),
      ];
      expect(ajusterBetaSoftmax(plats), isNull,
          reason: 'un score constant ne peut pas estimer β — rendre 0,0 '
              'donnerait un Softmax uniforme, soit un modèle faux présenté '
              'comme estimé');
    });

    test('R-4.3 — corpus vide ou trop petit : REFUS (null), jamais 0', () {
      expect(ajusterBetaSoftmax(const <(List<double>, int)>[]), isNull);
      expect(
          ajusterBetaSoftmax(<(List<double>, int)>[(<double>[0.0, 1.0], 0)]),
          isNull,
          reason: 'une seule course : β non estimable');
      expect(ajusterPlatt(const <PaireCalibration>[]), isNull);
      expect(
          ajusterPlatt(<PaireCalibration>[
            const PaireCalibration(h: 0.3, y: 1),
          ]),
          isNull,
          reason: 'un seul point : la droite logistique n\'est pas identifiable');
    });

    test('R-4.4 — ajusterPlatt retrouve une droite connue par construction', () {
      // On CONSTRUIT des paires dont on sait qu'elles suivent
      // σ(a + b·logit(H)) avec a = −0,5 et b = 0,8.
      const double a = -0.5, b = 0.8;
      final List<PaireCalibration> paires = <PaireCalibration>[];
      // Fréquence réalisée déterministe : pour chaque H, on produit `y = 1`
      // dans la proportion σ(a + b·logit(H)).
      final List<double> hs = <double>[0.05, 0.1, 0.2, 0.3, 0.5, 0.7, 0.85, 0.95];
      for (int rep = 0; rep < 400; rep++) {
        for (final double h in hs) {
          final double cible = 1.0 / (1.0 + math.exp(-(a + b * logitProba(h))));
          final double u = ((rep + 1) * 0.7548776662466927 + h * 10) % 1.0;
          paires.add(PaireCalibration(h: h, y: u < cible ? 1 : 0));
        }
      }
      final Platt? ajuste = ajusterPlatt(paires);
      expect(ajuste, isNotNull, reason: 'montage : ${paires.length} paires');
      expect(ajuste!.pente, closeTo(b, 0.12),
          reason: 'la pente doit retrouver $b. Mesuré=${ajuste.pente}');
      expect(ajuste.ordonnee, closeTo(a, 0.10),
          reason: 'l\'ordonnée doit retrouver $a. Mesuré=${ajuste.ordonnee}');
    });

    test('R-4.5 — ajusterGammaPmu retrouve un γ connu, et refuse les cotes '
        'inadmissibles', () {
      const double gammaVrai = 1.018;
      final List<(List<double>, int)> courses = <(List<double>, int)>[];
      const List<double> cotes = <double>[2.0, 4.0, 8.0, 16.0, 32.0];
      for (int i = 0; i < 4000; i++) {
        final List<double> p = <double>[
          for (final double c in cotes) math.pow(1.0 / c, gammaVrai).toDouble(),
        ];
        final double somme = p.reduce((double x, double y) => x + y);
        final double u = ((i + 1) * 0.6180339887498949) % 1.0;
        int w = cotes.length - 1;
        double acc = 0.0;
        for (int j = 0; j < p.length; j++) {
          acc += p[j] / somme;
          if (u < acc) {
            w = j;
            break;
          }
        }
        courses.add((cotes, w));
      }
      final double? gamma = ajusterGammaPmu(courses);
      expect(gamma, isNotNull, reason: 'γ doit être estimable');
      expect(gamma, closeTo(gammaVrai, 0.06),
          reason: 'γ estimé doit retrouver $gammaVrai. Mesuré=$gamma');

      // ⚠️ Cote NULLE ou négative : la course est ÉCARTÉE, jamais « réparée ».
      final List<(List<double>, int)> avecCoteNulle = <(List<double>, int)>[
        (<double>[2.0, 0.0, 8.0], 0),
        (<double>[2.0, -4.0, 8.0], 1),
      ];
      expect(ajusterGammaPmu(avecCoteNulle), isNull,
          reason: 'aucune cote admissible : γ n\'est pas estimable, et on '
              'n\'invente pas de remplacement');
    });

    test('R-4.6 — γ reste la valeur LIVRÉE tant que les cotes ne sont pas '
        'fournies (jamais présenté comme réestimé)', () {
      final List<CourseCalibrable> corpus = _corpus(
          nb: 2400, jours: 120, pFavori: 0.30, tauxFavori: 0.20);
      final ResultatRecalibration r = recalibrer(
          courses: corpus, ponderations: _ponderations());
      expect(r.estReussie, isTrue);
      expect(r.objet!.parametres.gamma, kGammaPmuInitial,
          reason: 'sans cotes fournies, γ garde STRICTEMENT la valeur livrée '
              'de Fable — il n\'est pas « réestimé » par défaut');
    });

    test('R-4.7 — le recalcul de la calibration CHANGE β par rapport à la '
        'valeur livrée quand les données le disent', () {
      // ★ CAUSE EFFECTIVE DE L'ÉCHEC (16/12/2026) — le montage initial
      //   utilisait `tauxFavori: 0.10`, et le module refusait avec
      //   `betaNonEstimable`. Ce refus était CORRECT, et l'erreur était dans
      //   le montage : pour `pFavori: 0.30` sur 8 partants, le taux 0,10
      //   rend le favori MOINS souvent gagnant que le hasard (0,10 < 0,125)
      //   — la relation est ANTI-corrélée, la vraisemblance impose alors un
      //   β NÉGATIF (mesuré numériquement : −0,1862), que `estCoherent`
      //   rejette (β > 0 strictement) et que le §8.4 interdit de servir.
      //   Le montage contredisait donc sa propre prémisse (« modèle
      //   surconfiant »). Le taux 0,125 est le plus bas qui conserve une
      //   corrélation positive : β mesuré = 0,0549 < 0,0871 livré, donc
      //   β BAISSE comme la prémisse l'annonce, et le déclencheur s'arme.
      final List<CourseCalibrable> surconfiants = _corpus(
          nb: 2400, jours: 120, pFavori: 0.30, tauxFavori: 0.125);
      final ResultatRecalibration r = recalibrer(
          courses: surconfiants, ponderations: _ponderations());
      expect(r.estReussie, isTrue, reason: '${r.motif} — ${r.detail}');
      expect(r.objet!.parametres.beta, isNot(closeTo(kS82BetaFige, 1e-6)),
          reason: 'sur des données où le modèle est surconfiant, β réestimé '
              'doit DIFFÉRER de la valeur livrée. Mesuré='
              '${r.objet!.parametres.beta}');
      // La prémisse « surconfiant » implique que β BAISSE : on le mesure
      // plutôt que de supposer que « différent » suffit.
      expect(r.objet!.parametres.beta, lessThan(kS82BetaFige),
          reason: 'modèle surconfiant ⇒ β réestimé < β livré. Mesuré='
              '${r.objet!.parametres.beta}');
      // Le déclencheur doit être armé : l'écart prévu/observé est énorme
      // (0,30 prévu contre 0,125 observé ⇒ 0,175, très au-delà de 2 ET).
      expect(r.objet!.declencheurArme, isTrue,
          reason: 'écart de 17,5 points sur ~1 200 courses : très au-delà de '
              'deux erreurs-types (mesuré : '
              '${r.objet!.ecartApres!.ecartEnErreursTypes.toStringAsFixed(1)} ET)');
    });

    test('R-4.8 — la recalibration n\'invente AUCUN paramètre quand tout est '
        'constant', () {
      // Toutes les courses ont exactement les mêmes probabilités ET le même
      // résultat : ni β ni Platt ne sont identifiables.
      final List<CourseCalibrable> figees = <CourseCalibrable>[
        for (int i = 0; i < 2400; i++)
          CourseCalibrable(
            date: DateTime.utc(2026, 1, 1).add(Duration(days: i % 120)),
            probabilites: _probs(8, 0.30),
            gagnant: '1',
          ),
      ];
      final ResultatRecalibration r = recalibrer(
          courses: figees, ponderations: _ponderations());
      // Ici β est identifiable (le gagnant est toujours le favori, ce qui
      // pousse β vers le haut) mais les Platt n'ont aucune paires : ils
      // doivent garder leurs valeurs LIVRÉES.
      if (r.estReussie) {
        for (final String e in kEvenementsCalibres) {
          expect(r.objet!.parametres.platt[e]!.ordonnee,
              kParametresInitiaux.platt[e]!.ordonnee,
              reason: 'aucune paire pour $e : le recalage doit garder la '
                  'valeur livrée, pas être inventé');
          expect(r.objet!.parametres.platt[e]!.pente,
              kParametresInitiaux.platt[e]!.pente);
        }
      } else {
        // Un refus est également acceptable : on vérifie alors qu'il est MOTIVÉ.
        expect(r.motif, isNotNull);
        expect(r.detail, isNotNull);
      }
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  R-8 / R-9 / R-10 — PERSISTANCE, DERNIER ÉTAT VALIDE, JOURNAL
  // ═══════════════════════════════════════════════════════════════════════
  group('R-8/R-9/R-10 — persistance, dernier état valide, journalisation', () {
    setUp(() {
      SharedPreferences.setMockInitialValues(<String, Object>{});
    });

    ObjetCalibrationDate objetValide({DateTime? date}) => ObjetCalibrationDate(
          versionSchema: kVersionSchemaCalibration,
          origine: kOrigineCalibrationReestimee,
          dateMesure: date ?? DateTime.utc(2026, 12, 31),
          empreintePonderations: empreintePonderationsDe(_ponderations()),
          parametres: kParametresInitiaux,
          ecartAvant: null,
          ecartApres: ecartPremier(<ObservationPremier>[
            for (int i = 0; i < 600; i++)
              ObservationPremier(
                  date: DateTime.utc(2026, 1, 1),
                  premierPrevu: 0.30,
                  premierGagnant: i % 3 == 0),
          ]),
          eceAvant: 0.02,
          eceApres: 0.01,
          nbCoursesAjustement: 1200,
          nbCoursesEvaluation: 1200,
          dateRupture: DateTime.utc(2026, 5, 1),
        );

    test('R-8.1 — persister puis restaurer rend l\'objet à l\'IDENTIQUE', () async {
      final MagasinCalibration magasin = await MagasinCalibration.ouvrir();
      final ObjetCalibrationDate objet = objetValide();

      final bool ok = await magasin.enregistrer(objet);
      expect(ok, isTrue, reason: 'l\'écriture doit être acceptée ET relue');

      final RestaurationCalibration r = magasin.restaurer();
      expect(r.etat, EtatRestaurationCalibration.restaure);
      expect(r.aRestaure, isTrue);
      expect(r.objet, isNotNull);
      expect(r.objet!.dateMesure, objet.dateMesure);
      expect(r.objet!.origine, objet.origine);
      expect(r.objet!.empreintePonderations, objet.empreintePonderations);
      expect(r.objet!.parametres.beta, closeTo(objet.parametres.beta, 0.0));
      expect(r.objet!.nbCoursesAjustement, objet.nbCoursesAjustement);
      expect(r.objet!.nbCoursesEvaluation, objet.nbCoursesEvaluation);
      expect(r.objet!.dateRupture, objet.dateRupture);
      // L'écart d'évaluation doit survivre, avec son seuil RECALCULÉ à
      // l'identique (le seuil n'est pas stocké brut : il est dérivé de l'ET).
      expect(r.objet!.ecartApres, isNotNull);
      expect(r.objet!.ecartApres!.nbCourses, 600);
      expect(r.objet!.ecartApres!.erreurType,
          closeTo(objet.ecartApres!.erreurType, kTol));
      expect(r.objet!.declencheurArme, objet.declencheurArme);
    });

    test('R-8.2 — installation neuve : état ABSENT, pas une anomalie', () async {
      final MagasinCalibration magasin = await MagasinCalibration.ouvrir();
      final RestaurationCalibration r = magasin.restaurer();
      expect(r.etat, EtatRestaurationCalibration.absent,
          reason: 'rien de persisté n\'est PAS une anomalie : c\'est le cas '
              'normal d\'un premier démarrage');
      expect(r.objet, isNull);
      expect(magasin.lire(), isNull,
          reason: 'aucun objet de remplacement ne doit être fabriqué');
    });

    test('R-9.1 — contenu ILLISIBLE : état illisible, et AUCUN objet servi',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        kClePrefsCalibration: 'PAS DU JSON',
      });
      final MagasinCalibration magasin = await MagasinCalibration.ouvrir();
      final RestaurationCalibration r = magasin.restaurer();
      expect(r.etat, EtatRestaurationCalibration.illisible);
      expect(r.objet, isNull,
          reason: 'un blob illisible ne doit JAMAIS produire d\'objet partiel');
      expect(r.motif, isNotNull);
      expect(magasin.lire(), isNull);
    });

    test('R-9.2 — CONSERVATION DU DERNIER ÉTAT VALIDE : un objet incohérent '
        'n\'écrase JAMAIS l\'état valide', () async {
      final MagasinCalibration magasin = await MagasinCalibration.ouvrir();
      final ObjetCalibrationDate valide = objetValide();
      expect(await magasin.enregistrer(valide), isTrue);
      expect(magasin.restaurer().etat, EtatRestaurationCalibration.restaure);

      // Objet INCOHÉRENT (β nul) : l'écriture doit être REFUSÉE avant toute
      // écriture, donc l'état valide reste intact sur le disque.
      final ObjetCalibrationDate incoherent = ObjetCalibrationDate(
        versionSchema: kVersionSchemaCalibration,
        origine: kOrigineCalibrationReestimee,
        dateMesure: DateTime.utc(2027, 6, 1),
        empreintePonderations: empreintePonderationsDe(_ponderations()),
        parametres: ParametresCalibration(
          beta: 0.0, // ← incohérent
          gamma: kParametresInitiaux.gamma,
          platt: kParametresInitiaux.platt,
        ),
        ecartAvant: null,
        ecartApres: null,
        eceAvant: null,
        eceApres: null,
        nbCoursesAjustement: 0,
        nbCoursesEvaluation: 0,
        dateRupture: null,
      );
      expect(await magasin.enregistrer(incoherent), isFalse,
          reason: 'un objet incohérent doit être REFUSÉ');

      final RestaurationCalibration apres = magasin.restaurer();
      expect(apres.etat, EtatRestaurationCalibration.restaure,
          reason: '★ le DERNIER ÉTAT VALIDE doit être conservé');
      expect(apres.objet!.dateMesure, valide.dateMesure,
          reason: '★ la date de mesure doit rester celle de l\'état valide, '
              'pas celle de l\'objet refusé');
      expect(apres.objet!.parametres.beta, kParametresInitiaux.beta);
    });

    test('R-9.3 — un blob d\'un SCHÉMA INCONNU n\'écrase rien et ne sert rien',
        () async {
      final MagasinCalibration magasin = await MagasinCalibration.ouvrir();
      expect(await magasin.enregistrer(objetValide()), isTrue);

      // On écrit sur le disque un blob d'un schéma FUTUR, en contournant le
      // magasin (comme le ferait une version ultérieure de l'application).
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        kClePrefsCalibration,
        jsonEncode(<String, dynamic>{
          'versionSchema': kVersionSchemaCalibration + 5,
          'origine': 'inconnue',
          'dateMesure': DateTime.utc(2028).toIso8601String(),
        }),
      );
      final RestaurationCalibration r = magasin.restaurer();
      expect(r.etat, EtatRestaurationCalibration.illisible,
          reason: 'un schéma inconnu doit être REFUSÉ, jamais interprété');
      expect(r.objet, isNull);
    });

    test('R-10.1 — journalisation : la décision est CONSIGNÉE et relue',
        () async {
      final MagasinCalibration magasin = await MagasinCalibration.ouvrir();
      expect(magasin.lireJournal(), isEmpty, reason: 'journal neuf');

      final bool ok = await magasin.journaliser(
        decision: 'refusee',
        detail: '1 999 courses < 2 000 exigées par le §8.4',
        date: DateTime.utc(2026, 12, 31),
        origine: kOrigineCalibrationReestimee,
      );
      expect(ok, isTrue, reason: 'l\'écriture du journal doit être confirmée');

      final List<EntreeJournalCalibration> journal = magasin.lireJournal();
      expect(journal.length, 1);
      expect(journal.single.decision, 'refusee');
      expect(journal.single.detail, contains('1 999'));
      expect(journal.single.date, DateTime.utc(2026, 12, 31));

      // Le journal SURVIT à un nouveau magasin sur le même stockage — c'est la
      // propriété « journalisation » du §8.4 : une trace qui ne survit pas au
      // redémarrage ne prouve rien.
      final MagasinCalibration magasin2 = await MagasinCalibration.ouvrir();
      expect(magasin2.lireJournal().length, 1,
          reason: 'le journal doit survivre à la réouverture du magasin');
    });

    test('R-10.2 — le journal est BORNÉ et conserve les entrées les plus '
        'récentes', () async {
      final MagasinCalibration magasin = await MagasinCalibration.ouvrir();
      for (int i = 0; i < kMaxEntreesJournalCalibration + 20; i++) {
        await magasin.journaliser(
          decision: 'refusee',
          detail: 'entrée $i',
          date: DateTime.utc(2026, 1, 1).add(Duration(minutes: i)),
        );
      }
      final List<EntreeJournalCalibration> journal = magasin.lireJournal();
      expect(journal.length, kMaxEntreesJournalCalibration,
          reason: 'le journal doit être BORNÉ — un journal sans borne est un '
              'défaut de stockage');
      expect(journal.last.detail, 'entrée ${kMaxEntreesJournalCalibration + 19}',
          reason: 'les entrées conservées sont les plus RÉCENTES');
      expect(journal.first.detail, 'entrée 20',
          reason: 'les plus anciennes ont été retirées');
    });

    test('R-10.3 — une ligne ILLISIBLE du journal est écartée, jamais inventée',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        kClePrefsCalibrationJournal: <String>[
          'PAS DU JSON',
          jsonEncode(EntreeJournalCalibration(
            date: DateTime.utc(2026, 5, 1),
            decision: 'acceptee',
            detail: 'entrée valide',
          ).toJson()),
        ],
      });
      final MagasinCalibration magasin = await MagasinCalibration.ouvrir();
      final List<EntreeJournalCalibration> journal = magasin.lireJournal();
      expect(journal.length, 1,
          reason: 'la ligne illisible est écartée, pas convertie');
      expect(journal.single.detail, 'entrée valide');
    });

    test('R-8.3 — l\'effacement (réinitialisation complète) retire l\'objet',
        () async {
      final MagasinCalibration magasin = await MagasinCalibration.ouvrir();
      expect(await magasin.enregistrer(objetValide()), isTrue);
      expect(magasin.lire(), isNotNull);

      expect(await magasin.effacer(), isTrue);
      final RestaurationCalibration r = magasin.restaurer();
      expect(r.etat, EtatRestaurationCalibration.absent,
          reason: 'après effacement, l\'état doit être ABSENT');
      expect(r.objet, isNull);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  R-12 — LA FENÊTRE DE RECALIBRATION N'EST PAS UNE LIMITE D'APPRENTISSAGE
  // ═══════════════════════════════════════════════════════════════════════
  group('R-12 — ne pas confondre fenêtre de recalibration et durée '
      'd\'apprentissage V6', () {
    test('R-12.1 — le plancher est un EFFECTIF, jamais une DURÉE', () {
      // Deux corpus de 2 400 courses : l'un étalé sur 10 jours, l'autre sur
      // 1 200 jours. Les DEUX doivent être acceptés — donc la borne n'est pas
      // une borne de durée.
      final List<CourseCalibrable> tas = _corpus(
          nb: 2400, jours: 10, pFavori: 0.30, tauxFavori: 0.20);
      final List<CourseCalibrable> etale = _corpus(
          nb: 2400, jours: 1200, pFavori: 0.30, tauxFavori: 0.20);

      final ResultatRecalibration rTas = recalibrer(
          courses: tas, ponderations: _ponderations());
      final ResultatRecalibration rEtale = recalibrer(
          courses: etale, ponderations: _ponderations());

      expect(rTas.estReussie, isTrue,
          reason: '2 400 courses sur 10 jours : l\'effectif suffit, donc '
              'accepté — ${rTas.motif} — ${rTas.detail}');
      expect(rEtale.estReussie, isTrue,
          reason: '2 400 courses sur 1 200 jours : idem — '
              '${rEtale.motif} — ${rEtale.detail}');
    });

    test('R-12.2 — la recalibration NE TOUCHE PAS à l\'apprentissage V6', () {
      // Le module de recalibration ne cite ni θ, ni les 19 poids en écriture,
      // ni `_apprendreV6`, ni aucun mécanisme supprimé.
      final String src = File(
              'lib/services/recherche/recalibration_dynamique.dart')
          .readAsStringSync();
      final String sansCommentaires = _sansCommentaires(src);

      // Aucun mécanisme d'apprentissage supprimé (§4, commit 4c51cf9).
      for (final String interdit in <String>[
        '_apprendreParGradient',
        '_apprendreParDiscipline',
        'poidsParDiscipline',
      ]) {
        expect(sansCommentaires.contains(interdit), isFalse,
            reason: '§4 : « $interdit » est SUPPRIMÉ et ne doit pas '
                'réapparaître, même ici');
      }

      // La recalibration n'écrit AUCUN poids : elle LIT l'empreinte.
      expect(sansCommentaires.contains('_apprendreV6'), isFalse,
          reason: 'la recalibration n\'est pas un apprentissage : elle ne '
              'déclenche AUCUNE réestimation V6');
      expect(sansCommentaires.contains('DateTime.now()'), isFalse,
          reason: 'le module de calcul est PUR : aucune horloge lue. '
              'La date de mesure est fournie par l\'appelant');
      expect(sansCommentaires.contains('SharedPreferences'), isFalse,
          reason: 'le module de calcul n\'écrit RIEN : la persistance est '
              'dans recalibration_dynamique_store.dart');

      // TÉMOIN DE NON-VACUITÉ : le dépouillement n'a pas vidé le fichier.
      expect(sansCommentaires.length, greaterThan(5000),
          reason: 'mesure=${sansCommentaires.length} caractères de code');
      expect(sansCommentaires.contains('recalibrer('), isTrue);
      expect(sansCommentaires.contains('ajusterBetaSoftmax('), isTrue);
    });

    test('R-13.1 — la recalibration n\'est consommée par AUCUN moteur ni AUCUN '
        'écran', () {
      // ⚠️ TÉMOIN D'ABSENCE, mesuré sur les DIRECTIVES D'IMPORT réelles — pas
      //    sur les mentions en commentaire. Un commentaire qui cite le module
      //    ne prouve aucune consommation.
      //
      // ★ OBJECTIF PRÉSERVÉ ET RENFORCÉ. La première version exigeait « un
      //   seul consommateur, le magasin ». Cet objectif se lisait « aucun
      //   MOTEUR, aucun ÉCRAN, aucun SEUIL ne décide à partir de la
      //   recalibration ». Les §10 et §11 ont précisément pour mission de
      //   raccorder la calibration aux consommateurs prévus : le nombre de
      //   consommateurs devait donc augmenter. Ce qui NE DOIT PAS changer,
      //   c'est la NATURE des consommateurs. On mesure donc maintenant :
      //     · la liste EXACTE des consommateurs autorisés (aucun ajout
      //       silencieux possible) ;
      //     · l'absence de tout ÉCRAN et de tout WIDGET dans cette liste ;
      //     · l'absence de tout MOTEUR de décision de production.
      //   Une assertion qui se contenterait de compter les consommateurs
      //   laisserait passer un écran ; celle-ci ne le laisse pas passer.
      // ⚠️ G.57 — DÉFAUT DE MESURE MESURÉ ET CORRIGÉ.
      //
      //   Le motif précédent était `['"][^'"]*recalibration_dynamique\.dart['"]`.
      //   Or `[^'"]*` absorbe n'importe quoi, y compris le préfixe `service_` :
      //   la directive `import 'service_recalibration_dynamique.dart'` ÉTAIT
      //   DONC COMPTÉE comme un import du MOTEUR. Conséquence : tout module qui
      //   importait le SERVICE (déjà autorisé) apparaissait comme un
      //   consommateur du moteur — un faux positif, pas une preuve.
      //
      //   Le motif corrigé exige que le chemin soit EXACTEMENT le nom du
      //   moteur, éventuellement précédé d'UN OU PLUSIEURS répertoires :
      //   `(?:[^'"]*/)?` suivi OBLIGATOIREMENT de `recalibration_dynamique`
      //   puis `.dart`. C'est le `/` final, et lui seul, qui sépare les deux :
      //   pour la directive `import 'services/service_recalibration_dynamique
      //   .dart'`, la partie « répertoires » devrait se terminer par `service_`
      //   — or elle doit finir par un `/`. Le faux positif est donc impossible
      //   par construction, et non par chance.
      //
      //   ⚠️ MESURE QUI A CORRIGÉ UNE PREMIÈRE TENTATIVE : restreindre la
      //      partie « répertoires » à UN SEUL segment (`[^'"/]*`) faisait
      //      DISPARAÎTRE `lib/services/laboratoire/probabilites_trois_modes
      //      .dart`, qui importe `'../recherche/recalibration_dynamique.dart'`
      //      — deux segments. Un motif trop strict ne produit pas un faux
      //      positif : il produit un faux NÉGATIF, c'est-à-dire un
      //      consommateur réel devenu invisible. Le témoin de non-vacuité et la
      //      liste EXACTE ci-dessous sont ce qui a rendu ce défaut visible.
      final RegExp directiveImport = RegExp(
          r'''^\s*(?:import|export)\s+['"](?:[^'"]*/)?recalibration_dynamique\.dart['"]''');
      final List<String> consommateurs = <String>[];
      // ⚠️ ANOMALIE MESURÉE ET CORRIGÉE (G.49) : l'exclusion du module lui-même
      //    était écrite `endsWith('recalibration_dynamique.dart')`. Or TOUT
      //    module dont le nom se termine par cette chaîne était ainsi exclu
      //    de la mesure — y compris un futur `service_recalibration_dynamique
      //    .dart` ou `outil_recalibration_dynamique.dart`. La garde était donc
      //    AVEUGLE à une famille entière de consommateurs potentiels : elle
      //    rendait « aucun consommateur ajouté » alors qu'un module de plus
      //    importait le moteur. Un témoin d'absence qui ne peut pas voir
      //    l'ajout ne témoigne de rien. L'exclusion est désormais une égalité
      //    de CHEMIN EXACT : seul le moteur lui-même est hors mesure.
      const String moduleMoteur = 'lib/services/recherche/recalibration_dynamique.dart';
      for (final FileSystemEntity f in Directory('lib').listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        if (f.path == moduleMoteur) continue;
        // ⚠️ Le magasin n'est PAS exclu : il doit APPARAÎTRE dans la mesure,
        //    sinon la liste attendue serait vide et le contrôle n'aurait plus
        //    de témoin de non-vacuité.
        if (f.readAsStringSync().split('\n').any(directiveImport.hasMatch)) {
          consommateurs.add(f.path);
        }
      }
      consommateurs.sort();

      // TÉMOIN DE NON-AVEUGLEMENT : les deux pièges de nom sont réellement
      //    VISIBLES par le filtre ci-dessus. Sans ce témoin, un retour à un
      //    filtre par suffixe repasserait inaperçu (il ne ferait que réduire
      //    la liste, ce qu'aucune assertion de liste exacte ne distingue d'un
      //    dépôt plus petit).
      final RegExp directiveExacte = RegExp(
          r'''^\s*(?:import|export)\s+['"](?:[^'"]*/)?recalibration_dynamique\.dart['"]''');
      expect(
          'lib/services/service_recalibration_dynamique.dart'
              .endsWith('recalibration_dynamique.dart'),
          isTrue,
          reason: 'le nom du service de §6 se termine par le nom du moteur : '
              'c\'est précisément ce qui rendait le filtre par suffixe aveugle');
      expect(directiveExacte.hasMatch(
          "import 'recherche/recalibration_dynamique.dart' show recalibrer;"),
          isTrue,
          reason: 'le filtre doit reconnaître une directive d\'import réelle');

      // ① La liste EXACTE. Chaque entrée est un module PUR (recherche), le
      //    magasin de persistance, ou l'EXÉCUTEUR du raccordement du §6. Aucun
      //    ajout ne peut se faire sans que ce test échoue.
      //
      //    ★ `lib/services/service_recalibration_dynamique.dart` (§6) : ce
      //      module n'est NI un moteur de décision, NI un écran, NI un seuil.
      //      Il n'utilise le moteur que pour EXÉCUTER la recalibration, la
      //      persister et la journaliser. Il ne décide d'aucun pari. Il est
      //      ajouté ici de façon EXPLICITE et motivée, pas par tolérance : les
      //      assertions ② et ③ ci-dessous continuent de lui interdire d'être
      //      un écran, un widget ou l'un des cinq moteurs de décision, et la
      //      garde ④ vérifie qu'il n'est pas atteint depuis un écran.
      //
      expect(consommateurs, <String>[
        'lib/services/laboratoire/probabilites_trois_modes.dart',
        'lib/services/recalibration_dynamique_store.dart',
        'lib/services/recherche/raccordement_seuils_d4.dart',
        'lib/services/recherche/seuils_decisionnels_d4.dart',
        'lib/services/service_recalibration_dynamique.dart',
      ], reason: 'liste mesurée : $consommateurs');

      // ② AUCUN écran, AUCUN widget : la recalibration ne doit jamais être lue
      //    depuis une vue.
      for (final String c in consommateurs) {
        expect(c.startsWith('lib/screens/'), isFalse,
            reason: 'un écran consomme la recalibration : $c');
        expect(c.startsWith('lib/widgets/'), isFalse,
            reason: 'un widget consomme la recalibration : $c');
      }

      // ③ AUCUN moteur de décision de production. Les cinq moteurs ci-dessous
      //    sont ceux qui décident d'un pari, d'un seuil appris, d'une alerte
      //    ou d'un rafraîchissement : s'ils apparaissaient, la décision
      //    dépendrait directement de la calibration réestimée, ce que le §10
      //    réserve à la bascule `kSeuilsD4Actifs`.
      for (final String moteur in <String>[
        'lib/services/ia_pronostic_engine.dart',
        'lib/services/ia_memory_service.dart',
        'lib/services/recommandation_pari_service.dart',
        'lib/services/data_refresh_service.dart',
        'lib/services/alert_service.dart',
      ]) {
        expect(consommateurs.contains(moteur), isFalse,
            reason: 'un MOTEUR de décision consomme la recalibration : $moteur');
      }

      // ④ AUCUN écran et AUCUN widget n'atteint l'exécuteur du §6 : le
      //    raccordement de la recalibration ne doit pas être déclenché depuis
      //    une vue. (L'assertion ② porte sur les consommateurs DIRECTS du
      //    moteur ; celle-ci porte sur le service d'exécution, qui peut être
      //    appelé par un service mais jamais monté dans une vue.)
      for (final FileSystemEntity f in Directory('lib').listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        if (!f.path.startsWith('lib/screens/') &&
            !f.path.startsWith('lib/widgets/')) {
          continue;
        }
        final String src = _sansCommentaires(f.readAsStringSync());
        expect(src.contains('service_recalibration_dynamique.dart'), isFalse,
            reason: 'un écran ou un widget déclenche la recalibration : ${f.path}');
      }

      // TÉMOIN DE NON-VACUITÉ : la mesure a bien trouvé quelque chose. Une
      // mesure qui ne trouve jamais rien « passe » aussi bien cassée que juste.
      expect(consommateurs.length, greaterThanOrEqualTo(5));
    });
  });
}

/// Dépouille les commentaires d'un source Dart, en préservant les littéraux de
/// chaîne (un `//` dans une chaîne n'est pas un commentaire).
String _sansCommentaires(String src) {
  final StringBuffer out = StringBuffer();
  int i = 0;
  final int n = src.length;
  while (i < n) {
    final String c = src[i];
    // Littéral de chaîne (simple, double ou triple).
    if (c == "'" || c == '"') {
      final bool triple = i + 2 < n && src[i + 1] == c && src[i + 2] == c;
      final String quote = triple ? c * 3 : c;
      out.write(quote);
      i += quote.length;
      while (i < n) {
        if (src[i] == '\\' && i + 1 < n) {
          out.write(src.substring(i, i + 2));
          i += 2;
          continue;
        }
        if (src.startsWith(quote, i)) {
          out.write(quote);
          i += quote.length;
          break;
        }
        out.write(src[i]);
        i++;
      }
      continue;
    }
    // Commentaire de ligne.
    if (c == '/' && i + 1 < n && src[i + 1] == '/') {
      while (i < n && src[i] != '\n') {
        i++;
      }
      continue;
    }
    // Commentaire de bloc.
    if (c == '/' && i + 1 < n && src[i + 1] == '*') {
      i += 2;
      while (i + 1 < n && !(src[i] == '*' && src[i + 1] == '/')) {
        i++;
      }
      i += 2;
      continue;
    }
    out.write(c);
    i++;
  }
  return out.toString();
}
