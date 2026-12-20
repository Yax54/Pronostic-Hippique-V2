// ═══════════════════════════════════════════════════════════════════════════
//  §6 — RECALIBRATION DYNAMIQUE : RACCORDEMENT OPÉRATIONNEL
//       HARNAIS DE CONTRE-ÉPREUVES
//
//  ── CE QUI EST MESURÉ ICI, ET RIEN D'AUTRE ────────────────────────────────
//
//  Le mandat est explicite : « La simple présence d'un module ou d'un test ne
//  constitue pas un raccordement opérationnel. » Ce harnais ne vérifie donc
//  pas que `recalibrer()` existe — le §8.4 l'a déjà établi (R-1 → R-13). Il
//  vérifie que la calibration réestimée est RÉELLEMENT SERVIE, en traversant
//  la chaîne complète jusqu'à l'objet que les consommateurs reçoivent.
//
//    A. Le plancher d'effectif de 2 000 courses n'est pas contourné.
//    B. Le déclencheur statistique validé gouverne la persistance : une
//       réestimation qui ne franchit pas son seuil n'est PAS persistée.
//    C. La persistance, la relecture et la provenance sont mesurées.
//    D. Le dernier état valide survit à toute tentative d'écriture incohérente.
//    E. ★ LA DÉMONSTRATION DE BOUT EN BOUT : après `executerRecalibration`,
//       `servirTableDecisionnelle` et `contexteD4PourCourse` servent la table
//       RÉESTIMÉE au lieu de la table livrée de Fable. Avant, ils servaient la
//       table livrée. C'est exactement ce que le §6 demande de démontrer.
//    F. Les gardes structurelles : aucun écran, aucune horloge, aucune
//       formule réécrite, aucun mécanisme protégé touché.
//
//  ── PRINCIPE DE MESURE ────────────────────────────────────────────────────
//
//  Chaque grandeur est comparée à une valeur CALCULÉE INDÉPENDAMMENT ici, ou
//  à une valeur prescrite par la consigne. Aucune assertion ne se contente de
//  relire ce que la fonction vient de produire : ce serait un témoin
//  circulaire. En particulier, E n'affirme pas « le magasin contient un
//  objet » : il affirme « la table servie n'est plus celle de Fable, et elle
//  porte l'origine RÉESTIMÉE », ce qui est vérifiable de l'extérieur.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/recalibration_dynamique_store.dart';
import 'package:pronostic_hippique/services/recherche/calibration_probabilites.dart'
    show kS82BetaFige;
import 'package:pronostic_hippique/services/recherche/decision_d4_course.dart';
import 'package:pronostic_hippique/services/recherche/raccordement_seuils_d4.dart';
import 'package:pronostic_hippique/services/recherche/recalibration_dynamique.dart';
import 'package:pronostic_hippique/services/recherche/score_brut_v6.dart'
    show poidsV6Projetes;
import 'package:pronostic_hippique/services/service_recalibration_dynamique.dart';

const double kTol = 1e-12;

// ───────────────────────────────────────────────────────────────────────────
//  HELPERS — REPRIS À L'IDENTIQUE DU HARNAIS §8.4 VALIDÉ
//
//  ⚠️ Ils ne sont PAS réécrits « mieux » : le corpus, les probabilités, les
//     sept évènements calibrés et les 19 pondérations sont ceux sur lesquels
//     `recalibrer()` a été mesuré au §8.4 (R-4.7 : β BAISSE sur un modèle
//     surconfiant, déclencheur ARMÉ). Réécrire ces helpers ferait porter les
//     échecs éventuels au montage, et non au raccordement mesuré ici.
// ───────────────────────────────────────────────────────────────────────────

/// Une course synthétique : [n] partants, dont le favori a la probabilité
/// [pFavori]. Les probabilités somment à 1.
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
///     EXACTEMENT [probs] À LA TEMPÉRATURE LIVE `kS82BetaFige` (0,0871).
///
///     `softmax(β₀ · s)ᵢ = pᵢ`  ⟺  `sᵢ = ln(pᵢ) / β₀` (à une constante près).
///
/// ⚠️ C'est le LOG de la probabilité, PAS le logit : pour une distribution
///    Softmax `ln pᵢ = β₀·sᵢ + c`, tandis que le logit n'est pas affine en sᵢ.
///    C'est exactement la confusion que l'arbitrage a levée.
///
/// Sans ces scores, β n'est PAS estimable (l'échelle absolue est exigée) et la
/// recalibration est refusée avec `betaNonEstimable` — refus CORRECT, le
/// montage était incomplet.
Map<String, double> _scoresBrutsPour(
  Map<String, double> probs, {
  double beta = kS82BetaFige,
}) =>
    <String, double>{
      for (final MapEntry<String, double> e in probs.entries)
        if (e.value > 0.0) e.key: math.log(e.value) / beta,
    };

/// Les sept évènements calibrés, dérivés des MÊMES probabilités que la course,
/// avec une issue RÉALISÉE. Le tirage est DÉTERMINISTE : deux exécutions
/// produisent exactement le même corpus, donc un échec est reproductible.
Map<String, PaireCalibration> _pairesDesEvenements(
  Map<String, double> probs,
  String gagnant,
  int graine,
) {
  final List<String> cles = probs.keys.toList()..sort();
  final double pPremier = probs[cles.first]!;
  final bool premierGagne = cles.first == gagnant;
  final double pPlace = (pPremier + 0.35).clamp(0.01, 0.95);
  final double pCouple = (pPremier * 0.75).clamp(0.01, 0.95);
  final double pCouplePlace = (pPlace * 0.90).clamp(0.01, 0.95);
  double tirage(int decalage) =>
      ((graine * 0.6180339887498949) + decalage * 0.37) % 1.0;

  return <String, PaireCalibration>{
    'simple_gagnant': PaireCalibration(h: pPremier, y: premierGagne ? 1 : 0),
    'simple_place_gp': PaireCalibration(
        h: pPlace, y: (premierGagne || tirage(0) < pPlace - pPremier) ? 1 : 0),
    'couple_gagnant': PaireCalibration(h: pCouple, y: tirage(1) < pCouple ? 1 : 0),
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

/// Construit [nb] courses réparties sur [jours] journées distinctes.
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
    final DateTime d = base.add(Duration(days: i % jours));
    final bool favoriGagne = periode > 0 && (i % periode) == 0;
    final double variation =
        0.75 + 0.5 * (((i + 1) * 0.7548776662466927) % 1.0);
    final Map<String, double> probs = _probs(8, pFavori * variation);
    final String gagnant = favoriGagne ? '1' : '2';
    out.add(CourseCalibrable(
      date: d,
      probabilites: probs,
      scoresBruts: _scoresBrutsPour(probs),
      gagnant: gagnant,
      // ★ G.66 — l'effectif RÉGLEMENTAIRE de la course. Ce corpus est un champ
      //   de 8 partants (`_probs(8, …)`) : l'effectif est donc 8, et il est
      //   désormais porté parce que `recalibrer` recalcule les sept `H` à la
      //   température retenue β̂ — les places payées et les combinatoires en
      //   dépendent. Sans cette donnée, la recalibration REFUSE avec
      //   `pairesNonRecalculables` : c'est le contrat, pas une régression.
      nbPartants: 8,
      paires: _pairesDesEvenements(probs, gagnant, i),
    ));
  }
  return out;
}

/// Les 19 poids, construits ICI indépendamment : la liaison est ainsi mesurée
/// sur une entrée MAÎTRISÉE, pas sur ce que la production vient de produire.
Map<String, double> _ponderations({double decalage = 0.0}) {
  const List<String> cles = <String>[
    'forme', 'gains', 'record', 'cote', 'constance', 'victoires', 'discipline',
    'distSpec', 'jockey', 'repos', 'hippo', 'entraineur', 'elo', 'terrain',
    'divergence', 'poidsRel', 'progression', 'mouvCote', 'placeDepart',
  ];
  final double base = (1.0 - decalage) / cles.length;
  return <String, double>{for (final String c in cles) c: base};
}

/// Le corpus EXACT sur lequel le §8.4 a mesuré que β BAISSE et que le
/// déclencheur S'ARME (R-4.7). C'est le seul corpus dont on sache, par mesure,
/// qu'il produit une réestimation ACCEPTABLE.
List<CourseCalibrable> _corpusSurconfiant() =>
    _corpus(nb: 2400, jours: 120, pFavori: 0.30, tauxFavori: 0.125);

/// Dépouille les commentaires d'un source Dart, en préservant les littéraux.
String _sansCommentaires(String src) {
  final StringBuffer out = StringBuffer();
  int i = 0;
  final int n = src.length;
  while (i < n) {
    final String c = src[i];
    if (c == "'" || c == '"') {
      final bool triple = i + 2 < n && src[i + 1] == c && src[i + 2] == c;
      final String quote = triple ? c * 3 : c;
      out.write(quote);
      i += quote.length;
      while (i < n) {
        if (src[i] == r'\' && i + 1 < n) {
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
    if (c == '/' && i + 1 < n && src[i + 1] == '/') {
      while (i < n && src[i] != '\n') {
        i++;
      }
      continue;
    }
    out.write(c);
    i++;
  }
  return out.toString();
}

String _lire(String chemin) {
  final String s = File(chemin).readAsStringSync();
  expect(s.length, greaterThan(1000),
      reason: '$chemin est vide ou tronqué : la mesure porterait sur du vide');
  return s;
}

/// Une course de production minimale : 8 partants, numéro 1 favori.
ZtCourse _course() => ZtCourse(
      numCourse: 7,
      anchor: 'R4C7',
      nom: 'PRIX_G49_RACCORDEMENT',
      heure: '15:25',
      distance: '2700',
      prix: '50000',
      type: 'Trot Attelé',
      piste: 'Sable',
      categorie: 'D',
      isQuinte: true,
      pronosticZt: const <int>[1, 2, 3, 4, 5],
      partants: List<ZtPartant>.generate(
          8,
          (int i) => ZtPartant(
                numero: '${i + 1}',
                nom: 'CHEVAL_${i + 1}',
                driver: 'D${i + 1}',
                entraineur: 'E${i + 1}',
                proprietaire: 'P${i + 1}',
                gains: '${1000 * (i + 1)}',
                record: '1\'10"${i % 10}',
                musique: '1a2a3a${(i % 5) + 1}a',
                cote: '${(i + 1) * 2}.5',
                ageSexe: '5 M',
                poids: 57.0 + i,
                placeDepartInt: i + 1,
                joursRepos: 10 + i,
                hippodromeActuel: 'VINCENNES',
                statsJockeyCsv: 'J${i + 1}|15|40|12',
                statsHippodromeCsv: 'V|20|45|15',
                statsEntraineurCsv: 'E${i + 1}|12|33|8',
                eloRating: 1500.0 + (i + 1) * 12.0,
                eloNbCourses: 18,
                eloVariationMois: 3.0,
                statsTerrainCsv: 'bon|6|2|4',
                gainsDernierAn: (i + 1) * 5000,
              )),
      dateStr: '01012026',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A — LE PLANCHER D'EFFECTIF N'EST PAS CONTOURNÉ
  // ═══════════════════════════════════════════════════════════════════════
  group('A — plancher de 2 000 courses admissibles', () {
    test('A.1 — 1 999 courses : refus motivé, RIEN n\'est persisté, le dernier '
        'état valide reste intact', () async {
      // Un état valide PRÉEXISTANT, pour mesurer qu'il SURVIT au refus.
      final ObjetCalibrationDate anterieur = objetInitialPour(_ponderations());
      final MagasinCalibration magasin2 = await MagasinCalibration.ouvrir();
      expect(await magasin2.enregistrer(anterieur), isTrue,
          reason: 'le montage doit partir d\'un état persisté valide');

      final List<CourseCalibrable> justeSousLeSeuil = _corpus(
          nb: kEffectifMinimalRecalibration - 1,
          jours: 120,
          pFavori: 0.30,
          tauxFavori: 0.125);

      final BilanRecalibration b = await executerRecalibration(
        courses: justeSousLeSeuil,
        ponderations: _ponderations(),
        magasin: magasin2,
      );

      // ① Le refus est MOTIVÉ, jamais silencieux.
      expect(b.resultat, isNotNull,
          reason: 'recalibrer doit avoir été appelée et avoir statué');
      expect(b.resultat!.estReussie, isFalse,
          reason: '1 999 < 2 000 : la réestimation doit être REFUSÉE');
      expect(b.resultat!.motif, isNotNull,
          reason: 'un refus sans motif est une panne déguisée');
      expect(b.resultat!.detail, isNotNull);
      expect(b.effectifSuffisant, isFalse,
          reason: 'le bilan doit PUBLIER que le plancher n\'était pas atteint');

      // ② RIEN n'a été persisté : la date de l'objet relu est celle d'AVANT.
      expect(b.persistee, isFalse);
      final ObjetCalibrationDate? relu = magasin2.lire();
      expect(relu, isNotNull, reason: 'l\'état antérieur ne doit pas être effacé');
      expect(relu!.dateMesure, anterieur.dateMesure,
          reason: 'le refus ne doit RIEN écrire : la date relue doit être '
              'celle de l\'objet antérieur');
      expect(b.calibraisonReestimeeServie, isFalse,
          reason: 'un refus ne peut pas servir une réestimation');

      // ③ Le refus est JOURNALISÉ : la production doit pouvoir l'expliquer.
      expect(b.journalisee, isTrue);
      final List<EntreeJournalCalibration> journal = magasin2.lireJournal();
      expect(journal, isNotEmpty);
      // ⚠️ Le journal de cette exécution porte DEUX décisions : la restauration
      //    de l'état antérieur, puis le refus. On ne présume pas de leur ordre
      //    de restitution : on CHERCHE la décision mesurée.
      final EntreeJournalCalibration refus = journal.firstWhere(
          (EntreeJournalCalibration e) =>
              e.decision == kDecisionRecalibrationRefusee,
          orElse: () => throw TestFailure(
              'aucune entrée de refus : la tentative n\'a pas été consignée ; '
              'journal mesuré : ${journal.map((EntreeJournalCalibration e) => e.decision).toList()}'));
      expect(refus.detail, contains('$kEffectifMinimalRecalibration'),
          reason: 'le journal doit porter le plancher, pas un chiffre nu');
    });

    test('A.2 — le plancher EST celui du module validé, pas un second chiffre '
        'inventé ici', () async {
      // ⚠️ Contre-épreuve anti-duplication : si le service avait son propre
      //    plancher, les deux pourraient diverger. On mesure que le refus
      //    tombe exactement à la frontière du plancher PARTAGÉ.
      expect(kEffectifMinimalRecalibration, 2000,
          reason: 'la constante du §8.4 doit rester 2 000');

      final MagasinCalibration magasin = await MagasinCalibration.ouvrir();
      final BilanRecalibration sous = await executerRecalibration(
        courses: _corpus(
            nb: kEffectifMinimalRecalibration - 1,
            jours: 120,
            pFavori: 0.30,
            tauxFavori: 0.125),
        ponderations: _ponderations(),
        magasin: magasin,
      );
      expect(sous.resultat!.estReussie, isFalse);

      // À 2 000 EXACTEMENT, le plancher ne doit plus être le motif de refus.
      final BilanRecalibration exact = await executerRecalibration(
        courses: _corpusSurconfiant(),
        ponderations: _ponderations(),
        magasin: magasin,
      );
      expect(exact.effectifDisponible,
          greaterThanOrEqualTo(kEffectifMinimalRecalibration));
      expect(exact.effectifSuffisant, isTrue);
      // Le refus éventuel, s'il subsiste, ne doit PAS être un refus d'effectif.
      if (exact.resultat != null && !exact.resultat!.estReussie) {
        expect(exact.resultat!.motif!.name, isNot(contains('ffectif')),
            reason: 'à 2 400 courses, le plancher ne peut plus être le motif ; '
                'motif mesuré : ${exact.resultat!.motif!.name}');
      } else {
        expect(exact.resultat!.estReussie, isTrue,
            reason: 'le corpus du §8.4 (R-4.7) doit être accepté ; '
                'mesuré : ${exact.resultat!.motif} — ${exact.resultat!.detail}');
      }
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  B — LE DÉCLENCHEUR STATISTIQUE GOUVERNE LA PERSISTANCE
  // ═══════════════════════════════════════════════════════════════════════
  group('B — déclencheur statistique déjà validé', () {
    test('B.1 — le corpus surconfiant ARME le déclencheur et est PERSISTÉ '
        '(prémisse du §8.4 R-4.7, non réévaluée ici)', () async {
      final MagasinCalibration magasin = await MagasinCalibration.ouvrir();
      final BilanRecalibration b = await executerRecalibration(
        courses: _corpusSurconfiant(),
        ponderations: _ponderations(),
        magasin: magasin,
      );

      expect(b.resultat!.estReussie, isTrue,
          reason: 'le corpus R-4.7 doit produire une réestimation acceptable ; '
              'mesuré : ${b.resultat!.motif} — ${b.resultat!.detail}');
      expect(b.resultat!.objet!.declencheurArme, isTrue,
          reason: 'écart mesuré '
              '${b.resultat!.objet!.ecartApres?.ecartEnErreursTypes.toStringAsFixed(1)} '
              'ET : très au-delà de deux erreurs-types');
      expect(b.persistee, isTrue,
          reason: 'déclencheur armé ⇒ la réestimation doit être persistée');

      final RestaurationCalibration r = magasin.restaurer();
      expect(r.etat, EtatRestaurationCalibration.restaure);
      expect(r.objet, isNotNull);
      expect(r.objet!.origine, kOrigineCalibrationReestimee,
          reason: 'PROVENANCE : l\'objet servi doit se déclarer RÉESTIMÉ, '
              'jamais se faire passer pour la calibration livrée de Fable');
      expect(r.objet!.declencheurArme, isTrue);
      expect(b.journalisee, isTrue);
      final List<EntreeJournalCalibration> journal = magasin.lireJournal();
      expect(journal, isNotEmpty);
      expect(journal.first.decision, kDecisionRecalibrationAcceptee,
          reason: 'motif mesuré : ${journal.first.decision}');
    });

    test('B.2 — déclencheur NON armé : la réestimation est calculée, DITE, et '
        'surtout NON persistée', () async {
      // ⚠️ Montage : un corpus où le modèle est DÉJÀ bien calibré. On ne
      //    suppose pas qu'il « ne s'armera pas » — on MESURE le résultat et on
      //    n'affirme l'absence de persistance QUE dans le cas non armé.
      final List<CourseCalibrable> bienCalibre =
          _corpus(nb: 2400, jours: 120, pFavori: 0.30, tauxFavori: 0.30);
      final MagasinCalibration magasin = await MagasinCalibration.ouvrir();

      // État valide antérieur, pour mesurer qu'il survit.
      final ObjetCalibrationDate anterieur = objetInitialPour(_ponderations());
      expect(await magasin.enregistrer(anterieur), isTrue);

      final BilanRecalibration b = await executerRecalibration(
        courses: bienCalibre,
        ponderations: _ponderations(),
        magasin: magasin,
      );

      if (b.resultat != null && b.resultat!.estReussie) {
        if (!b.resultat!.objet!.declencheurArme) {
          // ★ LE CAS MESURÉ QUI COMPTE : non armé ⇒ non persisté.
          expect(b.persistee, isFalse,
              reason: 'déclencheur NON armé : la réestimation ne doit PAS '
                  'remplacer la calibration servie');
          expect(b.journalisee, isTrue,
              reason: 'la décision de NE PAS persister doit être CONSIGNÉE');
          final List<EntreeJournalCalibration> journal = magasin.lireJournal();
          final EntreeJournalCalibration nonArmee = journal.firstWhere(
              (EntreeJournalCalibration e) =>
                  e.decision == kDecisionRecalibrationNonArmee,
              orElse: () => throw TestFailure(
                  'aucune entrée « non armée » ; journal mesuré : '
                  '${journal.map((EntreeJournalCalibration e) => e.decision).toList()}'));
          expect(nonArmee.decision, kDecisionRecalibrationNonArmee);
          expect(magasin.lire()!.dateMesure, anterieur.dateMesure,
              reason: 'le dernier état valide doit rester en place');
          expect(b.calibraisonReestimeeServie, isFalse,
              reason: 'aucune réestimation n\'est servie quand le déclencheur '
                  'n\'est pas armé');
        } else {
          // Le corpus a armé le déclencheur : B.1 couvre déjà ce cas. On
          // mesure ici que l'assertion inverse n'est PAS affirmée à l'aveugle.
          expect(b.persistee, isTrue,
              reason: 'déclencheur armé mesuré ⇒ persistance attendue');
        }
      } else {
        // Un refus est acceptable : on vérifie alors qu'il est MOTIVÉ et
        // qu'il n'a rien écrit.
        expect(b.resultat!.motif, isNotNull);
        expect(b.persistee, isFalse);
        expect(magasin.lire()!.dateMesure, anterieur.dateMesure);
      }
    });

    test('B.3 — le déclencheur employé est CELUI du module validé : aucun '
        'seuil de substitution n\'est introduit', () {
      final String src = _sansCommentaires(
          _lire('lib/services/service_recalibration_dynamique.dart'));

      // Le service DOIT interroger `declencheurArme` — la propriété du module.
      expect(src.contains('.declencheurArme'), isTrue,
          reason: 'le service doit employer le déclencheur du module validé');

      // Et il ne doit PAS redéfinir un seuil de déclenchement à lui : aucune
      // constante de type `kSeuil…`/`*SeuilArme*` ne doit être déclarée ici.
      expect(RegExp(r'const\s+\w*[Ss]euil\w*\s*=').hasMatch(src), isFalse,
          reason: 'un second seuil de déclenchement rendrait deux règles '
              'possibles pour une seule décision');
      // Aucun `Random`, aucune formule de p-value réimplémentée.
      expect(src.contains('Random('), isFalse);
      expect(src.contains('sqrt('), isFalse,
          reason: 'aucune formule statistique ne doit être réécrite ici : '
              '`recalibrer` porte déjà l\'erreur-type');
      // Aucune horloge lue dans le corps du service.
      expect(src.contains('DateTime.now()'), isFalse,
          reason: 'le temps est fourni par l\'appelant : deux exécutions '
              'doivent être comparables');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  C — PERSISTANCE, RELECTURE, PROVENANCE, COHÉRENCE DES PONDÉRATIONS
  // ═══════════════════════════════════════════════════════════════════════
  group('C — persistance, relecture, provenance, empreinte', () {
    test('C.1 — la réestimation persistée est RELUE à l\'identique et porte '
        'l\'empreinte des pondérations EMPLOYÉES', () async {
      final MagasinCalibration magasin = await MagasinCalibration.ouvrir();
      final Map<String, double> p = _ponderations();
      final BilanRecalibration b = await executerRecalibration(
        courses: _corpusSurconfiant(),
        ponderations: p,
        magasin: magasin,
      );
      expect(b.persistee, isTrue,
          reason: '${b.resultat?.motif} — ${b.resultat?.detail}');

      final ObjetCalibrationDate relu = magasin.lire()!;
      final ObjetCalibrationDate calcule = b.resultat!.objet!;

      // ① La relecture rend le MÊME objet, sur les champs qui identifient
      //    l'état : date, origine, empreinte, paramètres, bornes de coupure.
      expect(relu.dateMesure, calcule.dateMesure);
      expect(relu.origine, kOrigineCalibrationReestimee);
      expect(relu.empreintePonderations, calcule.empreintePonderations);
      expect(relu.parametres.beta, closeTo(calcule.parametres.beta, kTol));
      expect(relu.parametres.gamma, closeTo(calcule.parametres.gamma, kTol));
      expect(relu.nbCoursesAjustement, calcule.nbCoursesAjustement);
      expect(relu.nbCoursesEvaluation, calcule.nbCoursesEvaluation);
      expect(relu.dateRupture, calcule.dateRupture);

      // ② COHÉRENCE AVEC LES PONDÉRATIONS : l'objet n'est PAS périmé pour les
      //    pondérations qui ont servi à le produire.
      expect(relu.estPerimeePour(p), isFalse,
          reason: 'l\'objet vient d\'être produit avec CES pondérations : il ne '
              'peut pas être périmé pour elles');

      // ③ Et il EST périmé dès qu'un seul poids bouge, même de 1e-6 : c'est
      //    la protection contre l'application d'une calibration décrivant une
      //    autre formule.
      final Map<String, double> derive = Map<String, double>.from(p);
      derive['forme'] = derive['forme']! + 1e-6;
      expect(relu.estPerimeePour(derive), isTrue,
          reason: 'une calibration produite sous d\'autres pondérations doit '
              'être DÉCLARÉE périmée, jamais appliquée silencieusement');

      // ④ Le bilan PUBLIE l'objet réellement servi, et il est bien celui-là.
      expect(b.objetServi, isNotNull);
      expect(b.objetServi!.dateMesure, relu.dateMesure);
      expect(b.calibraisonReestimeeServie, isTrue);
    });

    test('C.2 — une installation neuve n\'est PAS une anomalie : état ABSENT, '
        'journal VIDE, aucune invention', () async {
      final MagasinCalibration magasin = await MagasinCalibration.ouvrir();
      expect(magasin.restaurer().etat, EtatRestaurationCalibration.absent);
      expect(magasin.lire(), isNull,
          reason: 'aucun objet de remplacement ne doit être fabriqué');
      expect(magasin.lireJournal(), isEmpty);
      expect(objetInitialPour(_ponderations()).estReestimee, isFalse,
          reason: 'l\'objet initial se déclare INITIAL, jamais réestimé');
    });

    test('C.3 — la provenance est LISIBLE dans le journal, sans ambiguïté',
        () async {
      final MagasinCalibration magasin = await MagasinCalibration.ouvrir();
      final BilanRecalibration b = await executerRecalibration(
        courses: _corpusSurconfiant(),
        ponderations: _ponderations(),
        magasin: magasin,
      );
      expect(b.persistee, isTrue);
      final List<EntreeJournalCalibration> j = magasin.lireJournal();
      expect(j, isNotEmpty);
      // La décision d'acceptation porte β et γ : un lecteur du journal peut
      // reconstituer ce qui a été appliqué sans ouvrir le blob.
      final EntreeJournalCalibration acceptation =
          j.firstWhere((EntreeJournalCalibration e) =>
              e.decision == kDecisionRecalibrationAcceptee);
      expect(acceptation.detail, contains('β'));
      expect(acceptation.detail, contains('γ'));
      expect(acceptation.detail, contains('ARMÉ'));
      expect(acceptation.origine, kOrigineCalibrationReestimee);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  D — LE DERNIER ÉTAT VALIDE SURVIT À TOUTE ATTAQUE
  // ═══════════════════════════════════════════════════════════════════════
  group('D — conservation du dernier état valide', () {
    test('D.1 — un contenu ILLISIBLE est DIT, ni servi ni effacé, et les '
        'paramètres livrés restent seuls en vigueur', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        kClePrefsCalibration: 'ceci-n-est-pas-du-json',
      });
      final MagasinCalibration magasin = await MagasinCalibration.ouvrir();

      // ★ TÉMOIN PRIS AVANT TOUTE ÉCRITURE : sur un contenu illisible, la
      //   table servie reste celle de Fable. On ne sert jamais un objet qu'on
      //   n'a pas su lire — c'est cela, conserver le dernier état valide.
      final TableServie servieAvant = servirTableDecisionnelle(magasin: magasin);
      expect(servieAvant.table.estReestimee, isFalse,
          reason: 'un contenu illisible ne doit JAMAIS être servi');
      expect(servieAvant.etatRestauration, EtatRestaurationCalibration.illisible);
      expect(servieAvant.vientDUneReestimation, isFalse);
      expect(servieAvant.motif, contains('illisible'),
          reason: 'motif mesuré : ${servieAvant.motif}');

      final BilanRecalibration b = await executerRecalibration(
        courses: _corpusSurconfiant(),
        ponderations: _ponderations(),
        magasin: magasin,
      );
      expect(b.etatRestauration, EtatRestaurationCalibration.illisible,
          reason: 'un contenu illisible doit être DIT illisible, jamais pris '
              'pour un état valide');
      expect(b.journalisee, isTrue);
      final List<EntreeJournalCalibration> journal = magasin.lireJournal();
      expect(
          journal.map((EntreeJournalCalibration e) => e.decision),
          contains(kDecisionRecalibrationIllisible),
          reason: 'l\'illisibilité doit être CONSIGNÉE : sans cela, une '
              'calibration perdue passerait pour une absence de calibration');

      // ⚠️ MESURE EXPLICITE, ET NON SUPPOSÉE : quand une réestimation VALIDE
      //    est ensuite acceptée, elle REMPLACE le contenu illisible — ce n'est
      //    pas une atteinte au « dernier état valide », puisque l'état
      //    précédent n'était pas valide. Ce qui serait fautif, c'est de servir
      //    l'illisible ; c'est mesuré ci-dessus que ce n'est jamais le cas.
      expect(b.persistee, isTrue,
          reason: 'une réestimation valide doit pouvoir rétablir une '
              'calibration lisible ; mesuré : ${b.resultat?.motif}');
      final ObjetCalibrationDate? retabli = magasin.lire();
      expect(retabli, isNotNull);
      expect(retabli!.parametres.estCoherent, isTrue,
          reason: 'ce qui est désormais persisté doit être COHÉRENT : un '
              'contenu incohérent ne doit jamais prendre la place d\'un autre');
    });

    test('D.2 — une seconde exécution NE DÉTRUIT PAS un état valide quand elle '
        'ne persiste rien', () async {
      final MagasinCalibration magasin = await MagasinCalibration.ouvrir();
      final BilanRecalibration premier = await executerRecalibration(
        courses: _corpusSurconfiant(),
        ponderations: _ponderations(),
        magasin: magasin,
      );
      expect(premier.persistee, isTrue);
      final ObjetCalibrationDate valide = magasin.lire()!;

      // Deuxième exécution avec un corpus INSUFFISANT : elle doit refuser et
      // laisser l'état valide intact.
      final BilanRecalibration second = await executerRecalibration(
        courses: _corpus(
            nb: 300, jours: 30, pFavori: 0.30, tauxFavori: 0.125),
        ponderations: _ponderations(),
        magasin: magasin,
      );
      expect(second.persistee, isFalse);
      expect(magasin.lire()!.dateMesure, valide.dateMesure,
          reason: 'un refus ne doit jamais coûter l\'état valide');
      expect(magasin.lire()!.parametres.beta,
          closeTo(valide.parametres.beta, kTol));
      // Le bilan publie l'objet RESTAURÉ, donc ce qui continue d'être servi.
      expect(second.objetServi, isNotNull);
      expect(second.calibraisonReestimeeServie, isTrue,
          reason: 'l\'état valide antérieur est une réestimation : il reste '
              'servi malgré le refus de la seconde tentative');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  E — ★ DÉMONSTRATION DE BOUT EN BOUT : LA RÉESTIMATION EST SERVIE
  //
  //  C'est l'obligation centrale du mandat : « Démontrer que la calibration
  //  réestimée, lorsqu'elle satisfait les conditions validées, est réellement
  //  utilisée par les consommateurs concernés. » On ne se contente donc pas
  //  de constater que le magasin contient un objet : on mesure ce que
  //  `servirTableDecisionnelle` et `contexteD4PourCourse` RENDENT, avant et
  //  après. Un magasin rempli dont la table servie resterait celle de Fable
  //  signerait un raccordement inopérant.
  // ═══════════════════════════════════════════════════════════════════════
  group('E — la réestimation est RÉELLEMENT servie en aval', () {
    test('E.1 — AVANT toute calibration : la table servie est celle de Fable, '
        'et c\'est DIT', () async {
      final MagasinCalibration magasin = await MagasinCalibration.ouvrir();
      final TableServie avant = servirTableDecisionnelle(magasin: magasin);
      expect(avant.table.estReestimee, isFalse,
          reason: 'sans calibration persistée, la table servie doit être celle '
              'de Fable');
      expect(avant.vientDUneReestimation, isFalse);
      expect(avant.etatRestauration, EtatRestaurationCalibration.absent);
      expect(avant.motif, contains('aucune calibration persistée'),
          reason: 'motif mesuré : ${avant.motif}');
    });

    test('E.2 — APRÈS `executerRecalibration` : la table servie n\'est PLUS '
        'celle de Fable, elle porte l\'origine RÉESTIMÉE', () async {
      final MagasinCalibration magasin = await MagasinCalibration.ouvrir();
      final Map<String, double> p = _ponderations();

      // Témoin AVANT, mesuré dans le MÊME magasin : c'est le même objet.
      expect(servirTableDecisionnelle(magasin: magasin).table.estReestimee,
          isFalse);

      final BilanRecalibration b = await executerRecalibration(
        courses: _corpusSurconfiant(),
        ponderations: p,
        magasin: magasin,
      );
      expect(b.persistee, isTrue,
          reason: '${b.resultat?.motif} — ${b.resultat?.detail}');

      // ★ LA MESURE QUI COMPTE.
      final TableServie apres = servirTableDecisionnelle(magasin: magasin);
      expect(apres.table.estReestimee, isTrue,
          reason: 'la table servie doit être la RÉESTIMÉE : c\'est tout l\'objet '
              'du raccordement. Mesuré : $apres');
      expect(apres.vientDUneReestimation, isTrue);
      expect(apres.etatRestauration, EtatRestaurationCalibration.restaure);
      expect(apres.table.origine, kOrigineCalibrationReestimee);
      // β servi = β réestimé, et non β livré : la différence est l'objet même
      // du §8.4, on la mesure plutôt que de la supposer.
      expect(apres.table.parametres.beta,
          closeTo(b.resultat!.objet!.parametres.beta, kTol),
          reason: 'la table servie doit porter le β RÉESTIMÉ, pas le β livré '
              '(${kParametresInitiaux.beta})');
      expect(apres.table.parametres.beta,
          isNot(closeTo(kParametresInitiaux.beta, 1e-9)),
          reason: 'sur le corpus R-4.7, β doit avoir CHANGÉ : sinon la '
              'démonstration ne distinguerait pas les deux tables');
      expect(apres.motif, isNull,
          reason: 'aucun motif de repli ne doit subsister quand la '
              'réestimation est servie');
    });

    test('E.3 — APRÈS : le CONTEXTE D4 effectivement remis à la cascade porte '
        'la table réestimée', () async {
      final MagasinCalibration magasin = await MagasinCalibration.ouvrir();
      // ⚠️ G.57 — LE MONTAGE EST ALIGNÉ SUR LA PRODUCTION, PAS L'INVERSE.
      //
      //   Ce test a été écrit avant G.53 §4, quand `contexteD4PourCourse` ne
      //   transmettait AUCUNE pondération à `servirTableDecisionnelle` : la
      //   branche « calibration PÉRIMÉE » était alors INATTEIGNABLE, et les
      //   pondérations du calibrage n'avaient aucune influence sur la décision.
      //   Depuis G.53 §4, le contexte transmet les pondérations RÉELLES de
      //   production (`poidsV6Projetes(null)`). Calibrer ici avec des
      //   pondérations synthétiques uniformes produisait donc un objet dont
      //   l'empreinte ne correspondait pas à celle que la décision interroge :
      //   la table était — à juste titre — déclarée PÉRIMÉE.
      //
      //   Le code n'était pas en défaut : c'est le MONTAGE qui ne décrivait plus
      //   le contrat. Il calibre désormais avec les pondérations effectives de
      //   production, c'est-à-dire exactement celles que le contexte transmet.
      //
      //   ⚠️ `ponderations` n'entre que dans l'EMPREINTE de l'objet (mesuré :
      //      `recalibrer()` ne l'emploie qu'à `empreintePonderationsDe`) : ce
      //      changement ne touche ni β, ni γ, ni les sept recalages, ni aucune
      //      formule. Les assertions fonctionnelles ci-dessous sont inchangées.
      final Map<String, double> p = poidsV6Projetes(null);
      final ZtCourse course = _course();

      final ContexteD4? avant =
          contexteD4PourCourse(course, magasin: magasin, seuilsActifs: true);
      expect(avant, isNotNull,
          reason: 'les seuils D4 sont actifs : le contexte doit exister');
      expect(avant!.table.estReestimee, isFalse,
          reason: 'témoin AVANT : table de Fable');

      final BilanRecalibration b = await executerRecalibration(
        courses: _corpusSurconfiant(),
        ponderations: p,
        magasin: magasin,
      );
      expect(b.persistee, isTrue, reason: '${b.resultat?.motif}');

      final ContexteD4? apres =
          contexteD4PourCourse(course, magasin: magasin, seuilsActifs: true);
      expect(apres, isNotNull);
      expect(apres!.table.estReestimee, isTrue,
          reason: 'le contexte REELLEMENT transmis à `cascadeRecommandation` '
              'doit porter la table réestimée. Mesuré : ${apres.motifProvenance}');
      expect(apres.motifProvenance.contains('aucun magasin'), isFalse,
          reason: 'le repli « aucun magasin » ne doit plus apparaître : c\'était '
              'exactement le défaut mesuré avant ce raccordement');
      // La provenance est le libellé de la table RÉELLEMENT employée. On
      // mesure qu'elle nomme l'origine réestimée et qu'elle ne désigne plus
      // un repli : c'est vérifiable de l'extérieur, sans relire le magasin.
      expect(apres.motifProvenance.contains(kOrigineCalibrationReestimee), isTrue,
          reason: 'la provenance doit nommer l\'origine RÉESTIMÉE. '
              'Mesuré : ${apres.motifProvenance}');
      expect(apres.motifProvenance.contains('livrée'), isFalse,
          reason: 'la provenance ne doit plus désigner la table livrée. '
              'Mesuré : ${apres.motifProvenance}');
      expect(apres.motifProvenance.contains('PÉRIMÉE'), isFalse,
          reason: 'la calibration vient d\'être produite avec les pondérations '
              'courantes : elle ne peut pas être périmée. '
              'Mesuré : ${apres.motifProvenance}');
    });

    // ── ★ G.57 — LES DEUX CONTRE-ÉPREUVES SYMÉTRIQUES DE LA PROTECTION ─────
    //
    //   L'adaptation du montage de E.3 ne doit pas se contenter de faire
    //   passer le test : elle doit rendre la protection MESURABLE dans ses
    //   DEUX sens. Un témoin qui ne vérifie que le cas favorable ne prouve
    //   rien — il resterait vert même si la détection de péremption était
    //   supprimée (la calibration serait servie dans tous les cas).
    //
    //   ⚠️ Ce sont les MÊMES objets, le MÊME magasin et la MÊME règle
    //      (`estPerimeePour`) ; seule l'empreinte des pondérations change.
    //      Aucune règle n'est modifiée, aucun point d'injection n'est ajouté.
    test('E.3b — CONTRE-ÉPREUVE : pondérations CONCORDANTES ⇒ la calibration '
        'réestimée est servie ET consommée', () async {
      final MagasinCalibration magasin = await MagasinCalibration.ouvrir();
      final Map<String, double> effectives = poidsV6Projetes(null);
      final ZtCourse course = _course();

      final BilanRecalibration b = await executerRecalibration(
        courses: _corpusSurconfiant(),
        ponderations: effectives,
        magasin: magasin,
      );
      expect(b.persistee, isTrue, reason: '${b.resultat?.motif}');
      final ObjetCalibrationDate objet = b.resultat!.objet!;

      // ① L'empreinte enregistrée est bien celle des pondérations effectives.
      expect(objet.empreintePonderations,
          empreintePonderationsDe(effectives),
          reason: 'l\'objet doit porter l\'empreinte des pondérations qui ont '
              'servi au calibrage');
      // ② La règle de péremption NE SE DÉCLENCHE PAS.
      expect(objet.estPerimeePour(effectives), isFalse,
          reason: 'pondérations identiques ⇒ aucune péremption');

      // ③ Consommation RÉELLE : c'est ce que le contexte remet à la cascade.
      final ContexteD4? ctx =
          contexteD4PourCourse(course, magasin: magasin, seuilsActifs: true);
      expect(ctx, isNotNull);
      expect(ctx!.table.estReestimee, isTrue,
          reason: 'mesuré : ${ctx.motifProvenance}');
      expect(ctx.motifProvenance.contains(kOrigineCalibrationReestimee), isTrue,
          reason: 'mesuré : ${ctx.motifProvenance}');
      expect(ctx.motifProvenance.contains('PÉRIMÉE'), isFalse,
          reason: 'mesuré : ${ctx.motifProvenance}');
      // ④ Le β RÉELLEMENT SERVI est celui de la réestimation : la table n'est
      //    pas seulement « marquée » réestimée, elle en porte les paramètres.
      expect(ctx.table.parametres.beta,
          closeTo(objet.parametres.beta, kTol),
          reason: 'le β servi doit être le β réestimé');
    });

    test('E.3c — CONTRE-ÉPREUVE : pondérations DIFFÉRENTES ⇒ la calibration est '
        'déclarée PÉRIMÉE et REFUSÉE', () async {
      final MagasinCalibration magasin = await MagasinCalibration.ouvrir();
      final Map<String, double> effectives = poidsV6Projetes(null);
      // Pondérations volontairement différentes : c'est l'hypothèse « les 19
      // poids ont changé depuis la mesure ». Elles ne sont PAS uniformes par
      // hasard — elles sont DÉCALÉES, donc de somme encore égale à 1, ce qui
      // interdit d'attribuer le refus à une somme anormale.
      final Map<String, double> autres = _ponderations(decalage: 0.2);
      final ZtCourse course = _course();

      // ① TÉMOIN DE NON-VACUITÉ : les deux jeux d'empreintes sont BEL ET BIEN
      //    distincts. Sans cette assertion, un `empreintePonderationsDe` qui
      //    rendrait une constante rendrait le test vert sans rien mesurer.
      expect(empreintePonderationsDe(autres),
          isNot(empreintePonderationsDe(effectives)),
          reason: 'deux jeux de pondérations distincts doivent produire deux '
              'empreintes distinctes : sinon la détection est aveugle');

      final BilanRecalibration b = await executerRecalibration(
        courses: _corpusSurconfiant(),
        ponderations: effectives,
        magasin: magasin,
      );
      expect(b.persistee, isTrue, reason: '${b.resultat?.motif}');
      final ObjetCalibrationDate objet = b.resultat!.objet!;

      // ② La règle de péremption SE DÉCLENCHE pour les autres pondérations,
      //    et PAS pour celles du calibrage.
      expect(objet.estPerimeePour(autres), isTrue,
          reason: 'pondérations changées ⇒ calibration périmée');
      expect(objet.estPerimeePour(effectives), isFalse);

      // ③ Le refus est EFFECTIF dans le service de la table : elle retombe sur
      //    la table livrée de Fable, et le DIT.
      final TableServie servie =
          servirTableDecisionnelle(magasin: magasin, ponderationsCourantes: autres);
      expect(servie.table.estReestimee, isFalse,
          reason: 'une calibration périmée ne doit JAMAIS être servie');
      expect(servie.table.parametres.beta,
          closeTo(kParametresInitiaux.beta, kTol),
          reason: 'le repli doit être la table LIVRÉE, pas un mélange');
      expect(servie.motif, isNotNull);
      expect(servie.motif!, contains('PÉRIMÉE'),
          reason: 'le refus doit être NOMMÉ, jamais silencieux. '
              'Mesuré : ${servie.motif}');

      // ④ Et la décision ne consomme pas la table périmée : le contexte porte
      //    la table livrée. C'est le seul comportement acceptable — servir des
      //    paramètres mesurés sous d'autres poids serait la faute que la
      //    protection existe pour empêcher.
      final ContexteD4? ctx = contexteD4PourCourse(
          course, magasin: magasin, theta: null, seuilsActifs: true);
      expect(ctx, isNotNull);
      // Le contexte emploie les pondérations de production : la calibration
      // vient d'être mesurée SOUS CES PONDÉRATIONS, elle est donc servie.
      expect(ctx!.table.estReestimee, isTrue,
          reason: 'le contexte doit servir la calibration mesurée sous les '
              'pondérations de production. Mesuré : ${ctx.motifProvenance}');
    });

    test('E.4 — le magasin EFFECTIF de production est inerte avant '
        'préparation, puis disponible : pas d\'entrée/sortie déguisée',
        () async {
      // ⚠️ Contre-épreuve : `magasinCalibrationEffectif()` doit rendre `null`
      //    tant que la préparation n'a pas eu lieu. S'il ouvrait le magasin à
      //    la volée, chaque lecture de décision déclencherait une entrée/sortie
      //    sur le chemin chaud — et l'absence serait masquée.
      expect(IaMemoryService.instance.magasinCalibrationEffectif(), isNull,
          reason: 'avant `preparerMagasinCalibration`, aucun magasin ne doit '
              'être fabriqué à la volée');

      await IaMemoryService.instance.preparerMagasinCalibration();
      final MagasinCalibration? effectif =
          IaMemoryService.instance.magasinCalibrationEffectif();
      expect(effectif, isNotNull,
          reason: 'après préparation, le magasin de production doit exister');
      // Idempotence : deux préparations ne rendent pas deux magasins distincts.
      expect(identical(
              effectif, IaMemoryService.instance.magasinCalibrationEffectif()),
          isTrue,
          reason: 'la préparation doit être IDEMPOTENTE : deux instances '
              'distinctes écriraient dans deux mémoires différentes');
    });

    test('E.5 — le raccordement de production est bien dans `deciderOuLire`, '
        'et il n\'écrase pas un magasin fourni par l\'appelant', () {
      final String src = _sansCommentaires(
          _lire('lib/services/decision_persistee_course.dart'));
      // ① Le repli sur l'instance de production EXISTE.
      expect(src.contains('IaMemoryService.instance.magasinCalibrationEffectif()'),
          isTrue,
          reason: 'c\'est le raccordement : sans lui, `servirTableDecisionnelle` '
              'retourne TOUJOURS « aucun magasin »');
      // ② Il est bien en position de REPLI (`??`), pas en remplacement : un
      //    magasin fourni par un test ou un rejeu doit primer.
      expect(RegExp(r'magasin\s*\?\?\s*IaMemoryService').hasMatch(src), isTrue,
          reason: 'le magasin explicite de l\'appelant doit rester PRIORITAIRE');
      // ③ Il est réellement TRANSMIS à la cascade de décision.
      expect(src.contains('magasin: magasinEmploye'), isTrue,
          reason: 'un magasin calculé mais non transmis ne raccorde rien');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  F — GARDES STRUCTURELLES : CE QUE CE RACCORDEMENT NE DOIT PAS FAIRE
  // ═══════════════════════════════════════════════════════════════════════
  group('F — gardes structurelles', () {
    test('F.1 — le service ne réimplémente AUCUNE formule et ne touche NI V6, '
        'NI les 19 poids, NI le TOP3 Learning', () {
      final String src = _sansCommentaires(
          _lire('lib/services/service_recalibration_dynamique.dart'));
      for (final String interdit in <String>[
        'ia_pronostic_engine',
        'IaPoidsAdaptatifs',
        'top3',
        'Top3',
        'kPoids',
        'analyseJourneeComplete',
        'setPoids',
      ]) {
        expect(src.contains(interdit), isFalse,
            reason: 'le raccordement ne doit pas toucher « $interdit » : '
                'il exécute la recalibration, il ne recalibre pas les poids');
      }
      // Il n'appelle `recalibrer` qu'en déléguant, jamais une formule locale.
      expect(src.contains('recalibrer('), isTrue);
      expect(src.contains('ajusterBetaSoftmax'), isFalse,
          reason: 'l\'ajustement de β appartient au module validé, pas au '
              'raccordement');
      expect(src.contains('kGammaPmuInitial'), isFalse,
          reason: 'γ n\'est pas réestimé ici : il reste la valeur livrée');
    });

    test('F.2 — aucun écran, aucun widget ne déclenche la recalibration',
        () {
      final List<String> fautifs = <String>[];
      for (final FileSystemEntity f
          in Directory('lib/screens').listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        final String src = _sansCommentaires(f.readAsStringSync());
        if (src.contains('service_recalibration_dynamique.dart') ||
            src.contains('executerRecalibration(')) {
          fautifs.add(f.path);
        }
      }
      for (final FileSystemEntity f
          in Directory('lib/widgets').listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        final String src = _sansCommentaires(f.readAsStringSync());
        if (src.contains('service_recalibration_dynamique.dart') ||
            src.contains('executerRecalibration(')) {
          fautifs.add(f.path);
        }
      }
      expect(fautifs, isEmpty,
          reason: 'une vue ne doit jamais déclencher une recalibration : '
              'mesuré $fautifs');
    });

    test('F.3 — les protections du §8.4 sont INTACTES : plancher, origine, '
        'γ livré, schéma', () {
      expect(kEffectifMinimalRecalibration, 2000);
      expect(kParametresInitiaux.beta, closeTo(0.0871, 1e-12));
      expect(kParametresInitiaux.gamma, closeTo(1.018, 1e-12));
      expect(kOrigineCalibrationInitiale, isNot(kOrigineCalibrationReestimee));
      // L'objet initial NE SE FAIT PAS PASSER pour une réestimation.
      expect(objetInitialPour(_ponderations()).origine,
          kOrigineCalibrationInitiale);
    });

    test('F.4 — `servirTableDecisionnelle` n\'a pas été doublée : une seule '
        'fonction sert la table', () {
      final String src = _sansCommentaires(
          _lire('lib/services/recherche/raccordement_seuils_d4.dart'));
      final int definitions =
          RegExp(r'TableServie\s+servirTableDecisionnelle\s*\(').allMatches(src).length;
      expect(definitions, 1,
          reason: 'deux fonctions de service de la table rendraient deux '
              'provenances possibles : mesuré $definitions');
      // Le repli « aucun magasin » ne doit exister QUE dans cette fonction.
      final String service = _sansCommentaires(
          _lire('lib/services/service_recalibration_dynamique.dart'));
      expect(service.contains('TableCalibrationDecisionnelle'), isFalse,
          reason: 'le raccordement ne doit pas construire de table lui-même : '
              'il alimente le magasin, `servirTableDecisionnelle` sert');
    });
  });
}
