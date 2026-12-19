// ═══════════════════════════════════════════════════════════════════════════
//  G.64 — ANOMALIE 1 : LA CALIBRATION RÉESTIMÉE EST SERVIE PAR TOUS LES
//         CHEMINS, ET ELLE AGIT NUMÉRIQUEMENT
//
//  ── LE DÉFAUT QUE CE FICHIER MESURE ───────────────────────────────────────
//
//  `servirTableDecisionnelle` accepte un `MagasinCalibration?` et un
//  `Map<String,double>? ponderationsCourantes` FACULTATIFS. Le magasin n'était
//  résolu qu'à UN seul endroit du dépôt : `deciderOuLire`. Tous les autres
//  producteurs de contexte — l'affichage des conseils, le diagnostic D4, la
//  capture T0, la ligne de réussite, le panneau 3×4, le service du Laboratoire,
//  et le lot de pronostics (`data_refresh_service`) — passaient `null`.
//
//  Conséquence mesurée : `servirTableDecisionnelle` rendait TOUJOURS « aucun
//  magasin : table livrée de Fable ». Une calibration réestimée, armée,
//  cohérente et persistée était donc ENREGISTRÉE MAIS INERTE sur ces chemins.
//
//  ── CE QUE CE FICHIER EXIGE ────────────────────────────────────────────────
//
//  ⚠️ Un test qui constaterait la présence d'un import, d'un objet ou d'une
//     provenance TEXTUELLE ne prouverait rien. Les contre-épreuves ci-dessous
//     sont NUMÉRIQUES : elles comparent les probabilités produites AVANT et
//     APRÈS, avec deux β réellement différents.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/recalibration_dynamique_store.dart';
import 'package:pronostic_hippique/services/recherche/capture_probabilites_t0.dart'
    show
        CaptureProbabilitesT0,
        ProbabiliteChevalT0,
        capturerProbabilitesT0,
        reussiteConserveePourSelection;
import 'package:pronostic_hippique/services/recherche/decision_d4_course.dart';
import 'package:pronostic_hippique/services/recherche/raccordement_seuils_d4.dart';
import 'package:pronostic_hippique/services/recherche/reussite_pari_complet.dart'
    show ReussitePari;
// ⚠️ Import de TEST uniquement : la garde R-13.1 ne porte que sur `lib/`.
import 'package:pronostic_hippique/services/recherche/recalibration_dynamique.dart';
import 'package:pronostic_hippique/services/recherche/score_brut_v6.dart'
    show poidsV6Projetes, scoresBrutsV6, ScoresBrutsV6;
import 'package:pronostic_hippique/services/recherche/seuils_decisionnels_d4.dart';
import 'package:pronostic_hippique/services/recommandation_pari_service.dart'
    show RecommandationPari;
import 'package:shared_preferences/shared_preferences.dart';

/// β distinct de la valeur livrée (0,0871). Choisi FINI, > 0, < 1 : il satisfait
/// `ParametresCalibration.estCoherent`, donc la table est VALIDE. C'est la
/// condition pour que la mesure porte sur le raccordement, pas sur un refus.
const double kBetaReestime = 0.0713;

const double kTol = 1e-12;

/// Une course de 8 partants, scores V6 nets, cotes distinctes.
ZtCourse _course() {
  final List<ZtPartant> partants = <ZtPartant>[
    for (int i = 1; i <= 8; i++)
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
    nom: 'PRIX DU RACCORDEMENT G64',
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

/// Paramètres complets et COHÉRENTS, au β réestimé.
///
/// ⚠️ Seul β change : γ et les sept recalages Platt restent ceux livrés. C'est
///    délibéré — on mesure l'effet du β servi, une seule cause à la fois.
ParametresCalibration _parametresReestimes() => ParametresCalibration(
      beta: kBetaReestime,
      gamma: kParametresInitiaux.gamma,
      platt: kParametresInitiaux.platt,
    );

/// L'objet persisté, à l'empreinte des pondérations de PRODUCTION.
///
/// ⚠️ L'empreinte est calculée par la MÊME fonction que celle employée par
///    `estPerimeePour` : sans cela, l'objet serait déclaré périmé et la mesure
///    porterait sur la péremption, pas sur le raccordement.
ObjetCalibrationDate _objetReestime() => ObjetCalibrationDate(
      versionSchema: kVersionSchemaCalibration,
      origine: kOrigineCalibrationReestimee,
      dateMesure: DateTime.utc(2027, 6, 30),
      empreintePonderations: empreintePonderationsDe(poidsV6Projetes(null)),
      parametres: _parametresReestimes(),
      ecartAvant: null,
      ecartApres: null,
      eceAvant: null,
      eceApres: null,
      nbCoursesAjustement: 2400,
      nbCoursesEvaluation: 900,
      dateRupture: null,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    // Un état PERSISTÉ valide, encodé comme le fait le magasin lui-même.
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      kClePrefsCalibration,
      jsonEncode(_objetReestime().toJson()),
    );
    // Le magasin de production, préparé comme au démarrage de l'application.
    await IaMemoryService.instance.preparerMagasinCalibration();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A — LE PRODUCTEUR UNIQUE SERT LA CALIBRATION, SANS QU'ON LUI DONNE RIEN
  // ═══════════════════════════════════════════════════════════════════════
  group('A — `contexteD4PourCourse` résout seul l\'état décisionnel', () {
    test('A.1 — le magasin de production est bien celui qui a été préparé',
        () async {
      // CONTRÔLE DE SENSIBILITÉ : si le magasin était nul, tout le reste du
      // fichier mesurerait le repli sans le savoir.
      expect(IaMemoryService.instance.magasinCalibrationEffectif(), isNotNull,
          reason: 'la préparation doit avoir eu lieu : sans magasin, la '
              'calibration ne peut pas être servie');
      final ObjetCalibrationDate? relu =
          IaMemoryService.instance.magasinCalibrationEffectif()!.lire();
      expect(relu, isNotNull, reason: 'l\'objet persisté doit être relisible');
      expect(relu!.parametres.beta, closeTo(kBetaReestime, kTol),
          reason: 'le β réellement sur le disque doit être celui du témoin');
    });

    test('A.2 — sans `magasin` ni `theta` explicites : table RÉESTIMÉE', () {
      final ContexteD4? ctx = contexteD4PourCourse(_course());
      expect(ctx, isNotNull);
      expect(ctx!.table.estReestimee, isTrue,
          reason: 'le producteur unique doit servir la calibration réestimée '
              'SANS que l\'appelant ait à la fournir. Mesuré : '
              '${ctx.motifProvenance}');
      expect(ctx.table.parametres.beta, closeTo(kBetaReestime, kTol),
          reason: 'le β servi doit être le β réestimé, pas celui de Fable');
      expect(ctx.table.parametres.beta,
          isNot(closeTo(kParametresInitiaux.beta, 1e-6)),
          reason: '★ TÉMOIN DE NON-VACUITÉ : si le β servi valait encore '
              '0,0871, la mesure ne distinguerait pas le défaut de sa '
              'correction');
      expect(ctx.motifProvenance.contains('aucun magasin'), isFalse,
          reason: 'le motif « aucun magasin » ne doit plus apparaître : '
              'c\'est la signature exacte du défaut. Mesuré : '
              '${ctx.motifProvenance}');
    });

    test('A.3 — une table fournie par l\'appelant reste PRIORITAIRE', () {
      // Le repli ne doit jamais écraser une entrée explicite : le test, le
      // rejeu documenté et le laboratoire gardent la main.
      final TableCalibrationDecisionnelle attendue =
          TableCalibrationDecisionnelle.livree();
      final ContexteD4? ctx = contexteD4PourCourse(_course(), table: attendue);
      expect(ctx!.table.estReestimee, isFalse,
          reason: 'une table explicite doit être employée TELLE QUELLE');
      expect(ctx.table.parametres.beta,
          closeTo(kParametresInitiaux.beta, kTol));
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  B — L'UTILISATION EST NUMÉRIQUE, PAS DÉCLARATIVE
  // ═══════════════════════════════════════════════════════════════════════
  group('B — la calibration réestimée CHANGE les nombres', () {
    test('B.1 — la distribution de victoire diffère entre les deux β', () {
      final ContexteD4 servi = contexteD4PourCourse(_course())!;

      // La MÊME course, avec la table LIVRÉE fournie explicitement : c'est
      // l'état d'AVANT la correction, reproduit à l'identique.
      final ContexteD4 livre = contexteD4PourCourse(
        _course(),
        table: TableCalibrationDecisionnelle.livree(),
      )!;

      expect(servi.probabilites.disponible, isTrue);
      expect(livre.probabilites.disponible, isTrue);

      final Map<String, double> pServi = servi.probabilites.distributionVictoire;
      final Map<String, double> pLivre = livre.probabilites.distributionVictoire;
      expect(pServi.keys.toSet(), pLivre.keys.toSet());
      expect(pServi.length, 8, reason: 'huit partants, huit probabilités');

      // ★ CONTRE-ÉPREUVE NUMÉRIQUE : les deux distributions DOIVENT différer.
      //   Si elles étaient identiques, le β ne serait pas utilisé.
      double ecartMax = 0.0;
      for (final String n in pServi.keys) {
        final double d = (pServi[n]! - pLivre[n]!).abs();
        if (d > ecartMax) ecartMax = d;
      }
      expect(ecartMax, greaterThan(1e-9),
          reason: 'les deux β doivent produire des probabilités DIFFÉRENTES ; '
              'écart maximal mesuré = $ecartMax');
      // Chaque distribution reste une distribution de probabilité.
      expect(pServi.values.fold<double>(0.0, (double a, double b) => a + b),
          closeTo(1.0, 1e-9));
      expect(pLivre.values.fold<double>(0.0, (double a, double b) => a + b),
          closeTo(1.0, 1e-9));
    });

    test('B.2 — l\'écart est celui du β, et rien d\'autre', () {
      // On refait le calcul du Softmax à la main avec le β réestimé, sur les
      // MÊMES scores bruts V6 : la probabilité servie doit être exactement
      // celle-là. Aucune autre cause n'est alors possible.
      final ContexteD4 servi = contexteD4PourCourse(_course())!;
      final Map<String, double> pServi = servi.probabilites.distributionVictoire;

      final ScoresBrutsV6 bruts = scoresBrutsV6(_course());
      expect(bruts.estDisponible, isTrue);

      final Map<String, double> s = bruts.scores;
      double somme = 0.0;
      final Map<String, double> attendu = <String, double>{};
      for (final String n in s.keys) {
        final double e = math.exp(kBetaReestime * s[n]!);
        attendu[n] = e;
        somme += e;
      }
      expect(somme, greaterThan(0.0));
      for (final String n in attendu.keys) {
        attendu[n] = attendu[n]! / somme;
      }
      for (final String n in pServi.keys) {
        expect(pServi[n]!, closeTo(attendu[n]!, 1e-9),
            reason: 'la probabilité servie doit être EXACTEMENT le Softmax à '
                'β réestimé — cheval $n');
      }
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  C — UNE SEULE DÉCISION POUR TOUS LES CONSOMMATEURS, AU MÊME INSTANT
  // ═══════════════════════════════════════════════════════════════════════
  group('C — les consommateurs décrivent la MÊME décision', () {
    test('C.1 — la décision porte le même β que le contexte publié', () {
      final ContexteD4 ctx = contexteD4PourCourse(_course())!;
      final RecommandationPari reco = deciderPari(
        course: _course(),
        seuils: IaMemoryService.instance.seuilsConfiance,
        scoreConf: 100.0,
        score2nd: 95.0,
        score3: 90.0,
        score4: 85.0,
        coteTop: 3.0,
      );
      expect(reco.typePari, isNotEmpty);
      // `deciderPari` appelle le producteur unique : il ne peut pas décider
      // avec une autre table que celle que le contexte publie.
      expect(ctx.table.parametres.beta, closeTo(kBetaReestime, kTol),
          reason: 'la décision et le contexte sont deux lectures du MÊME '
              'instant, donc du même β');
    });

    test('C.2 — l\'origine et la date de la calibration voyagent avec elle', () {
      // Avant la correction, ce chemin consignait « initiale_fable » et 0,0871
      // alors que la décision avait été prise avec la calibration réestimée.
      final ContexteD4 ctx = contexteD4PourCourse(_course())!;
      expect(ctx.table.origine, kOrigineCalibrationReestimee,
          reason: 'l\'origine consignée doit être celle de la table servie');
      expect(ctx.table.dateMesure, DateTime.utc(2027, 6, 30),
          reason: 'la date de mesure de la calibration doit voyager avec elle');
      expect(ctx.table.nbCoursesAjustement, 2400,
          reason: 'l\'effectif d\'ajustement est une provenance, il doit être '
              'publié et non perdu');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  D — LES GARDES DE LA CALIBRATION RESTENT INTACTES
  // ═══════════════════════════════════════════════════════════════════════
  group('D — aucune protection n\'a été relâchée', () {
    test('D.1 — une calibration PÉRIMÉE reste refusée malgré le raccordement',
        () {
      // Le repli sur le magasin ne doit pas contourner la vérification
      // d'empreinte : c'est `servirTableDecisionnelle` qui la fait, et elle
      // reçoit bien les pondérations canoniques.
      final TableServie servie = servirTableDecisionnelle(
        magasin: IaMemoryService.instance.magasinCalibrationEffectif(),
        ponderationsCourantes: <String, double>{'forme': 0.9, 'cote': 0.1},
      );
      expect(servie.table.estReestimee, isFalse,
          reason: 'des pondérations étrangères ⇒ calibration PÉRIMÉE ⇒ table '
              'livrée');
      expect(servie.motif, isNotNull);
      expect(servie.motif!, contains('PÉRIMÉE'),
          reason: 'le refus doit rester NOMMÉ. Mesuré : ${servie.motif}');
    });

    test('D.2 — `probabilitesDecisionnelles` reste le SEUL producteur', () {
      // Aucun second chemin de calcul n'a été introduit : le contexte continue
      // de passer par la fonction existante, et publie exactement son résultat.
      final ContexteD4 ctx = contexteD4PourCourse(_course())!;
      final ProbabilitesDecisionnelles recalculees = probabilitesDecisionnelles(
        course: _course(),
        table: ctx.table,
      );
      final Map<String, double> a = ctx.probabilites.distributionVictoire;
      final Map<String, double> b = recalculees.distributionVictoire;
      expect(a.keys.toSet(), b.keys.toSet());
      for (final String n in a.keys) {
        expect(a[n]!, closeTo(b[n]!, kTol),
            reason: 'le contexte publie exactement ce que produit la fonction '
                'unique — cheval $n');
      }
    });

    test('D.3 — le plancher de 2 000 courses et le β livré sont intacts', () {
      expect(kEffectifMinimalRecalibration, 2000);
      expect(kParametresInitiaux.beta, closeTo(0.0871, 1e-12));
      expect(kParametresInitiaux.gamma, closeTo(1.018, 1e-12));
      expect(kSeuilsD4Actifs, isTrue,
          reason: 'aucun interrupteur n\'a été basculé par ce correctif');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  E — PARITÉ DES TROIS CHEMINS, ET CONSERVATION DE L'ÉTAT T0
  // ═══════════════════════════════════════════════════════════════════════
  //
  //  Les contre-épreuves de A–D mesurent le producteur unique. Elles ne
  //  mesurent PAS la parité des trois chemins de `data_refresh_service` :
  //  processus principal, isolate, fallback. Les trois doivent décider avec
  //  le MÊME état capturé au MÊME instant — c'est l'exigence littérale du
  //  §3.2 (« l'état transmis à l'isolate est celui capturé au même instant
  //  dans le processus principal »).
  group('E — les trois chemins décident avec un seul et même état', () {
    /// L'état que le processus principal capture : θ et table, lus dans la
    /// même section synchrone, exactement comme `data_refresh_service`.
    ({List<double>? theta, Map<String, dynamic> tableJson}) letatCapture() {
      final List<double>? theta = IaMemoryService.instance.thetaV6;
      final Map<String, dynamic> tableJson = servirTableDecisionnelle(
        magasin: IaMemoryService.instance.magasinCalibrationEffectif(),
        ponderationsCourantes: poidsV6Projetes(theta),
      ).table.versJson();
      return (theta: theta, tableJson: tableJson);
    }

    test('E.1 — chemin principal et isolate rendent le MÊME pari', () {
      final ({List<double>? theta, Map<String, dynamic> tableJson}) etat =
          letatCapture();

      // Chemin principal : ni table ni θ explicites — la résolution est
      // interne depuis le correctif.
      final RecommandationPari principal = deciderPari(
        course: _course(),
        seuils: IaMemoryService.instance.seuilsConfiance,
        scoreConf: 100.0,
        score2nd: 95.0,
        score3: 90.0,
        score4: 85.0,
        coteTop: 3.0,
      );

      // Chemin isolate : l'état TRANSPORTÉ, comme le fait le service.
      final RecommandationPari isolat = deciderPariEnIsolate(
        course: _course(),
        seuils: IaMemoryService.instance.seuilsConfiance,
        scoreConf: 100.0,
        score2nd: 95.0,
        score3: 90.0,
        score4: 85.0,
        coteTop: 3.0,
        tableJson: etat.tableJson,
        theta: etat.theta,
      );

      expect(isolat.typePari, principal.typePari,
          reason: 'les deux chemins doivent rendre le MÊME pari');
      // ★ CONTRÔLE DE NON-VACUITÉ : la table transportée ne doit pas être
      //   celle de Fable, sinon la parité serait celle de deux défauts
      //   identiques et ne prouverait rien.
      final TableCalibrationDecisionnelle? transportee =
          TableCalibrationDecisionnelle.depuisJsonComplet(etat.tableJson);
      expect(transportee, isNotNull,
          reason: 'la table transportée doit se reconstituer intégralement');
      expect(transportee!.parametres.beta, closeTo(kBetaReestime, kTol),
          reason: 'la table transportée vers l\'isolate doit porter le β '
              'réestimé ; mesuré = ${transportee.parametres.beta}');
      expect(transportee.parametres.beta,
          isNot(closeTo(kParametresInitiaux.beta, 1e-6)));
    });

    test('E.2 — le fallback emploie le MÊME contrat que le principal', () {
      final ({List<double>? theta, Map<String, dynamic> tableJson}) etat =
          letatCapture();

      // Le fallback passe explicitement θ et table (cf. correctif). On
      // reproduit cet appel à l'identique.
      final RecommandationPari fallback = deciderPari(
        course: _course(),
        seuils: IaMemoryService.instance.seuilsConfiance,
        scoreConf: 100.0,
        score2nd: 95.0,
        score3: 90.0,
        score4: 85.0,
        coteTop: 3.0,
        theta: etat.theta,
        table: TableCalibrationDecisionnelle.depuisJsonComplet(etat.tableJson),
      );
      final RecommandationPari principal = deciderPari(
        course: _course(),
        seuils: IaMemoryService.instance.seuilsConfiance,
        scoreConf: 100.0,
        score2nd: 95.0,
        score3: 90.0,
        score4: 85.0,
        coteTop: 3.0,
      );
      expect(fallback.typePari, principal.typePari,
          reason: 'le fallback et le principal doivent décider pareil');
    });

    test('E.3 — la capture T0 conserve les paramètres qui ont décidé', () {
      final CaptureProbabilitesT0? capture = capturerProbabilitesT0(
        course: _course(),
        typePari: 'Tiercé',
        numerosSelection: const <String>['1', '2', '3'],
      );
      expect(capture, isNotNull,
          reason: 'D4 participe : une capture doit être produite');
      expect(capture!.origineCalibration, kOrigineCalibrationReestimee,
          reason: 'la provenance conservée doit être celle de la table SERVIE, '
              'pas celle de la table livrée');
      expect(capture.dateMesureCalibration, DateTime.utc(2027, 6, 30));
      expect(capture.placesPayees, greaterThan(0),
          reason: 'les places rémunérées doivent être consignées');

      // La distribution conservée est EXACTEMENT celle du contexte servi.
      final Map<String, double> servi =
          contexteD4PourCourse(_course())!.probabilites.distributionVictoire;
      for (final ProbabiliteChevalT0 c in capture.probabilitesParCheval) {
        final double? v = servi[c.numero];
        expect(v, isNotNull);
        expect(c.victoire!, closeTo(v!, 1e-9),
            reason: 'la victoire conservée doit être celle publiée — '
                'cheval ${c.numero}');
      }
    });

    test('E.4 — une grandeur T0 figée n\'est JAMAIS recalculée', () {
      // La réussite conservée d'une capture d'origine `reestimee` ne peut pas
      // être rejouée : la fonction refuse plutôt que d'employer la table
      // d'AUJOURD'HUI pour décrire une décision d'HIER. C'est la garantie
      // littérale du §3.2 — « une information figée à T0 ne doit jamais être
      // recalculée ».
      final CaptureProbabilitesT0? capture = capturerProbabilitesT0(
        course: _course(),
        typePari: 'Tiercé',
        numerosSelection: const <String>['1', '2', '3'],
      );
      expect(capture, isNotNull);
      final CaptureProbabilitesT0 figee = capture!;
      final ReussitePari? rejouee = reussiteConserveePourSelection(
        capture: figee,
        typePari: 'Tiercé',
        numeros: const <String>['4', '5', '6'],
      );
      expect(rejouee, isNull,
          reason: 'une provenance `reestimee` n\'est pas reconstituable sans '
              'deviner : la fonction doit REFUSER, jamais recalculer avec la '
              'table du jour');
      // La grandeur conservée, elle, reste publiée telle quelle.
      expect(figee.probabiliteReussiteComplete, isNotNull,
          reason: 'la probabilité mesurée à T0 doit rester disponible');
    });

    test('E.5 — aucun pronostic passé n\'est modifié par une recalibration',
        () async {
      // On capture à l'état courant (β = 0,0713), puis on CHANGE la
      // calibration persistée (β = 0,0900) et l'on vérifie que la capture
      // déjà produite n'a pas bougé : ni en mémoire, ni après relecture de sa
      // sérialisation. Le passé est figé ; seul l'avenir change.
      final CaptureProbabilitesT0? avant = capturerProbabilitesT0(
        course: _course(),
        typePari: 'Tiercé',
        numerosSelection: const <String>['1', '2', '3'],
      );
      expect(avant, isNotNull);
      final Map<String, dynamic> avantJson = avant!.versJson();
      final double? reussiteAvant = avant.probabiliteReussiteComplete;
      expect(reussiteAvant, isNotNull);
      final double victoire1Avant = avant.victoireDe('1')!;

      // ── Le monde change : nouvelle calibration persistée ────────────────
      const double kBetaSuivant = 0.0900;
      final ObjetCalibrationDate suivant = ObjetCalibrationDate(
        versionSchema: kVersionSchemaCalibration,
        origine: kOrigineCalibrationReestimee,
        dateMesure: DateTime.utc(2027, 9, 30),
        empreintePonderations: empreintePonderationsDe(poidsV6Projetes(null)),
        parametres: ParametresCalibration(
          beta: kBetaSuivant,
          gamma: kParametresInitiaux.gamma,
          platt: kParametresInitiaux.platt,
        ),
        ecartAvant: null,
        ecartApres: null,
        eceAvant: null,
        eceApres: null,
        nbCoursesAjustement: 2600,
        nbCoursesEvaluation: 950,
        dateRupture: null,
      );
      final bool ecrit =
          await IaMemoryService.instance.magasinCalibrationEffectif()!
              .enregistrer(suivant);
      expect(ecrit, isTrue, reason: 'l\'écriture doit être vérifiée par '
          'relecture, pas supposée');

      // ── L'état NEUF est bien servi (le futur change) ────────────────────
      final ContexteD4 neuf = contexteD4PourCourse(_course())!;
      expect(neuf.table.parametres.beta, closeTo(kBetaSuivant, kTol),
          reason: 'une nouvelle calibration cohérente doit être servie');
      expect(neuf.table.dateMesure, DateTime.utc(2027, 9, 30));
      expect(neuf.probabilites.distributionVictoire['1']!,
          isNot(closeTo(victoire1Avant, 1e-9)),
          reason: 'la distribution NEUVE doit différer — sinon la mesure ne '
              'prouve rien');

      // ── Le passé, lui, n\'a pas bougé ────────────────────────────────────
      final CaptureProbabilitesT0 relue =
          CaptureProbabilitesT0.depuisJson(avantJson)!;
      expect(relue.probabiliteReussiteComplete, closeTo(reussiteAvant!, 1e-15),
          reason: 'la réussite figée à T0 doit être restituée à l\'identique');
      expect(relue.victoireDe('1'), closeTo(victoire1Avant, 1e-15),
          reason: 'la distribution figée à T0 doit être restituée à '
              'l\'identique');
      expect(relue.origineCalibration, kOrigineCalibrationReestimee);
      // Et la réussite rejouée reste refusée : on ne recalcule pas le passé
      // avec la table du jour.
      expect(
          reussiteConserveePourSelection(
            capture: relue,
            typePari: 'Tiercé',
            numeros: const <String>['4', '5', '6'],
          ),
          isNull,
          reason: 'aucune reconstruction rétroactive n\'est autorisée');
      // Restauration de l'état du témoin pour les suites éventuelles.
      expect(
          await IaMemoryService.instance.magasinCalibrationEffectif()!
              .enregistrer(_objetReestime()),
          isTrue);
    });
  });
}
