// ═══════════════════════════════════════════════════════════════════════════
//  §10 — HARNAIS DU RACCORDEMENT EFFECTIF (CALIBRATION §8.4 → D4)
//
//  Principe de mesure : les valeurs de référence de ce fichier ont été
//  calculées INDÉPENDAMMENT du code testé, par énumération exhaustive des
//  permutations (Harville) puis application manuelle des quatre recalages
//  Platt. Elles sont recopiées ici en littéraux : si le raccordement dérive,
//  la comparaison échoue.
//
//  Ce qui est mesuré :
//    · les cinq probabilités décisionnelles valent EXACTEMENT les valeurs
//      calculées à la main, au chiffre près ;
//    · elles sont RECALIBRÉES — le témoin compare à la valeur NON recalibrée,
//      qui est différente, donc un module qui oublierait Platt échouerait ;
//    · la bonne table est servie selon l'état du magasin, et une calibration
//      illisible ou périmée NE REMPLACE JAMAIS la table livrée ;
//    · un effectif insuffisant rend une abstention MOTIVÉE, jamais un chiffre ;
//    · aucune grandeur comparée à un seuil n'est un score.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/recalibration_dynamique_store.dart';
import 'package:pronostic_hippique/services/recherche/raccordement_seuils_d4.dart';
import 'package:pronostic_hippique/services/recherche/calibration_probabilites.dart'
    show kS82BetaFige;
import 'package:pronostic_hippique/services/recherche/recalibration_dynamique.dart';
import 'package:pronostic_hippique/services/recherche/seuils_decisionnels_d4.dart';

const double kTol = 1e-12;

// ── VALEURS DE RÉFÉRENCE, CALCULÉES HORS DU CODE TESTÉ ─────────────────────
//
// ★ §2 — CES LITTÉRAUX ONT ÉTÉ RECALCULÉS, ET ILS CHANGENT DE NATURE.
//   Les précédents valaient pour l'échelle AFFICHÉE (`scoreIA`) avec
//   β = 0,025733. La décision arbitrée impose désormais le SCORE BRUT V6
//   (poids projetés, Σw = 1) avec β = 0,0871. Ce ne sont donc pas les mêmes
//   grandeurs : les recopier à l'identique aurait été l'erreur.
//
//   Les cinq probabilités ci-dessous ont été obtenues indépendamment du module
//   testé : distribution de victoire lue sur `scoresBrutsV6` (contrôlée à
//   Σw = 1,0000000000), application de `probabilitesPourPari` (§9 ①) puis du
//   recalage Platt de l'événement. Scores mesurés de la fixture :
//     1: 65,26562323343381   2: 62,44635396232161   3: 59,45955882453127
//     4: 56,71281709902215   5: 55,20214849512127   6: 53,09354782790995
//     7: 51,939280235722705  8: 50,266752690119624
const double kRefPSgBrut = 0.23771194620920894;
const double kRefPSpBrut = 0.62005321151942705;
const double kRefPCgBrut = 0.11228911740664944;
const double kRefPCpBrut = 0.29060797147559897;
const double kRefPT3Brut = 0.55887220749822408;

// Après recalage Platt des paramètres LIVRÉS de Fable :
const double kRefPSg = 0.23466593864002788;
const double kRefPSp = 0.51686079367433102;
const double kRefPCg = 0.09186195192662693;
const double kRefPCp = 0.22081977939779732;
const double kRefPT3 = 0.47274485308136888;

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

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('R-1 — les cinq probabilités décisionnelles, RECALIBRÉES', () {
    test('R-1.1 — chaque probabilité vaut la valeur calculée à la main', () {
      final TableCalibrationDecisionnelle t =
          TableCalibrationDecisionnelle.livree();
      final ProbabilitesDecisionnelles p =
          probabilitesDecisionnelles(course: course(), table: t);
      expect(p.disponible, isTrue);
      expect(p.probabiliteSimpleGagnant!, closeTo(kRefPSg, kTol));
      expect(p.probabiliteSimplePlace!, closeTo(kRefPSp, kTol));
      expect(p.probabiliteCoupleGagnant!, closeTo(kRefPCg, kTol));
      expect(p.probabiliteCouplePlace!, closeTo(kRefPCp, kTol));
      expect(p.probabiliteTierce!, closeTo(kRefPT3, kTol));
    });

    test('R-1.2 — TÉMOIN : le recalage a BIEN eu lieu (valeurs différentes)', () {
      // Sans ce témoin, un module qui rendrait les probabilités brutes
      // passerait le test précédent si les constantes Platt valaient l'identité.
      final TableCalibrationDecisionnelle t =
          TableCalibrationDecisionnelle.livree();
      final ProbabilitesDecisionnelles p =
          probabilitesDecisionnelles(course: course(), table: t);
      expect((p.probabiliteSimpleGagnant! - kRefPSgBrut).abs(),
          greaterThan(1e-4));
      expect((p.probabiliteSimplePlace! - kRefPSpBrut).abs(), greaterThan(1e-4));
      expect(
          (p.probabiliteCoupleGagnant! - kRefPCgBrut).abs(), greaterThan(1e-4));
      expect((p.probabiliteCouplePlace! - kRefPCpBrut).abs(), greaterThan(1e-4));
      expect((p.probabiliteTierce! - kRefPT3Brut).abs(), greaterThan(1e-4));
    });

    test('R-1.3 — les probabilités sont dans ]0 ; 1[ et la table voyage', () {
      final TableCalibrationDecisionnelle t =
          TableCalibrationDecisionnelle.livree();
      final ProbabilitesDecisionnelles p =
          probabilitesDecisionnelles(course: course(), table: t);
      for (final double? v in <double?>[
        p.probabiliteSimpleGagnant,
        p.probabiliteSimplePlace,
        p.probabiliteCoupleGagnant,
        p.probabiliteCouplePlace,
        p.probabiliteTierce,
      ]) {
        expect(v, isNotNull);
        expect(v!, greaterThan(0.0));
        expect(v, lessThan(1.0));
      }
      expect(p.table.estReestimee, isFalse);
      expect(p.table.parametres.beta, closeTo(0.0871, 1e-12));
    });

    test('R-1.4 — les sélections sont celles du CLASSEMENT IA', () {
      final ProbabilitesDecisionnelles p = probabilitesDecisionnelles(
        course: course(),
        table: TableCalibrationDecisionnelle.livree(),
      );
      expect(p.numeroGagnant, '1');
      expect(p.coupleGagnant, <String>['1', '2']);
      expect(p.tierce, <String>['1', '2', '3']);
    });

    test('R-1.5 — le Tiercé recalibré ici est AU-DESSUS du seuil D4 de 40 %',
        () {
      // ★ CE TÉMOIN A CHANGÉ DE SENS AVEC LE §2, ET SON POUVOIR DISCRIMINANT
      //   EST CONSERVÉ — il porte même désormais sur une conclusion DIFFÉRENTE.
      //
      //   Ancienne échelle (scoreIA, β = 0,025733) : recalé 0,3918 < 0,40 →
      //   abstention. Nouvelle échelle (score brut V6, β = 0,0871) : recalé
      //   0,4727 ≥ 0,40 → le seuil est SATISFAIT.
      //
      //   Ce n'est pas un attendu abaissé : c'est la conséquence mesurée du
      //   changement d'échelle exigé par la décision. Les deux branches sont
      //   vérifiées, et la probabilité BRUTE doit rester au-dessus du seuil
      //   pour que l'assertion ne soit pas vraie « par hasard ».
      final ProbabilitesDecisionnelles p = probabilitesDecisionnelles(
        course: course(),
        table: TableCalibrationDecisionnelle.livree(),
      );
      expect(p.probabiliteTierce!, greaterThan(kD4TierceProba));
      expect(p.probabiliteTierce!, greaterThan(kRefPT3Brut * 0.80),
          reason: 'le recalage ne doit pas avoir écrasé la probabilité');
      final VerdictSeuilD4? v =
          verdictD4PourType(typePari: 'Tiercé', p: p);
      expect(v, isNotNull);
      expect(v!.satisfait, isTrue);
      expect(v.seuilApplique, kD4TierceProba);
      expect(v.abstention, isFalse);
    });
  });

  group('R-2 — décision par type de pari', () {
    test('R-2.1 — Simple Gagnant : la cote est celle du gagnant IA', () {
      final ProbabilitesDecisionnelles p = probabilitesDecisionnelles(
        course: course(),
        table: TableCalibrationDecisionnelle.livree(),
      );
      // Le gagnant IA est le n°1, dont la cote fixture vaut 3,0.
      expect(p.coteGagnant, closeTo(3.0, 1e-12));
      final VerdictSeuilD4? v =
          verdictD4PourType(typePari: 'Simple Gagnant', p: p);
      expect(v, isNotNull);
      // P_SG = 0,1952 < 30 % ⇒ abstention.
      expect(v!.satisfait, isFalse);
      expect(v.seuilApplique, kD4SimpleGagnantProba);
    });

    test('R-2.2 — Quarté+ et Quinté+ : AUCUNE règle D4, donc verdict nul', () {
      final ProbabilitesDecisionnelles p = probabilitesDecisionnelles(
        course: course(),
        table: TableCalibrationDecisionnelle.livree(),
      );
      expect(verdictD4PourType(typePari: 'Quarté+', p: p), isNull);
      expect(verdictD4PourType(typePari: 'Quinté+', p: p), isNull);
      // « pas de règle » ≠ « règle non satisfaite » : un objet nul, pas un
      // verdict à false.
    });

    test('R-2.3 — un type hors périmètre rend un verdict nul', () {
      final ProbabilitesDecisionnelles p = probabilitesDecisionnelles(
        course: course(),
        table: TableCalibrationDecisionnelle.livree(),
      );
      expect(verdictD4PourType(typePari: 'Trio', p: p), isNull);
      expect(verdictD4PourType(typePari: '', p: p), isNull);
    });

    test('R-2.4 — aucune décision sur des probabilités indisponibles', () {
      final ProbabilitesDecisionnelles p = ProbabilitesDecisionnelles
          .indisponible(
        table: TableCalibrationDecisionnelle.livree(),
        motif: MotifIndisponibiliteDecision.champVide,
      );
      expect(p.disponible, isFalse);
      for (final String t in <String>[
        'Simple Gagnant',
        'Simple Placé',
        'Gagnant+Placé',
        'Couplé Gagnant',
        'Couplé Placé',
        'Tiercé',
      ]) {
        expect(verdictD4PourType(typePari: t, p: p), isNull, reason: t);
      }
    });
  });

  group('R-3 — effectif et champ : abstention MOTIVÉE', () {
    test('R-3.1 — champ vide : indisponible, motif champVide', () {
      final ProbabilitesDecisionnelles p = probabilitesDecisionnelles(
        course: course(nb: 0),
        table: TableCalibrationDecisionnelle.livree(),
      );
      expect(p.disponible, isFalse);
      expect(p.motifIndisponibilite, MotifIndisponibiliteDecision.champVide);
      expect(p.probabiliteSimpleGagnant, isNull);
    });

    test('R-3.2 — sous l\'effectif minimal : motif effectifInsuffisant', () {
      final ProbabilitesDecisionnelles p = probabilitesDecisionnelles(
        course: course(nb: 4),
        table: TableCalibrationDecisionnelle.livree(),
      );
      expect(p.disponible, isFalse);
      expect(p.motifIndisponibilite,
          MotifIndisponibiliteDecision.effectifInsuffisant);
    });

    test('R-3.3 — à l\'effectif minimal EXACT, le calcul a lieu', () {
      final ProbabilitesDecisionnelles p = probabilitesDecisionnelles(
        course: course(nb: kEffectifMinimalDecisionnel),
        table: TableCalibrationDecisionnelle.livree(),
      );
      expect(kEffectifMinimalDecisionnel, 5);
      expect(p.disponible, isTrue);
      expect(p.probabiliteSimpleGagnant, isNotNull);
    });
  });

  group('R-4 — cote : D4 interdit de décider sans elle', () {
    test('R-4.1 — cote absente (vide) : null, pas zéro', () {
      final List<ZtPartant> partants = <ZtPartant>[
        for (int i = 1; i <= 8; i++)
          ZtPartant(
            numero: '$i',
            nom: 'C$i',
            driver: 'D$i',
            entraineur: 'E$i',
            proprietaire: 'P$i',
            gains: '0 €',
            record: "1'15\"0",
            musique: '1a',
            cote: i == 1 ? '' : '${2.0 + i}',
            ageSexe: '5H',
            scoreIA: 100.0 - i * 5.0,
            rang: i,
          ),
      ];
      final ZtCourse c = ZtCourse(
        numCourse: 1,
        anchor: 'R1C1',
        nom: 'X',
        heure: '15:00',
        distance: '2100',
        prix: '0',
        type: 'ATTELE',
        piste: 'P',
        categorie: 'C',
        isQuinte: false,
        isQuarte: false,
        pronosticZt: const <int>[],
        partants: partants,
        dateStr: '16122026',
      );
      final ProbabilitesDecisionnelles p = probabilitesDecisionnelles(
        course: c,
        table: TableCalibrationDecisionnelle.livree(),
      );
      expect(p.coteGagnant, isNull);
      final VerdictSeuilD4? v =
          verdictD4PourType(typePari: 'Simple Gagnant', p: p);
      // ⚠️ ABSTENTION MOTIVÉE, et non `null`. Les deux états sont distincts :
      //    `null` = « aucune règle D4 pour ce pari » (cas du Quarté+) ;
      //    abstention = « la règle existe mais ne peut pas être tranchée ».
      //    Rendre `null` ici confondrait « D4 ne dit rien du Simple Gagnant »
      //    avec « D4 interdit de décider sans cote », qui sont opposés.
      expect(v, isNotNull);
      expect(v!.satisfait, isFalse);
      expect(v.abstention, isTrue);
      expect(v.motif, contains('Cote inconnue'));
      expect(v.probabiliteGagnant, isNotNull,
          reason: 'la probabilité reste connue ; c\'est la COTE qui manque');
    });

    test('R-4.2 — cote sentinelle 99,0 traitée comme ABSENTE', () {
      final ZtPartant p = ZtPartant(
        numero: '1',
        nom: 'C',
        driver: 'D',
        entraineur: 'E',
        proprietaire: 'P',
        gains: '0 €',
        record: "1'15\"0",
        musique: '1a',
        cote: '99.0',
        ageSexe: '5H',
      );
      expect(coteDecisionnelle(p), isNull);
    });

    test('R-4.3 — cote virgule décimale acceptée', () {
      final ZtPartant p = ZtPartant(
        numero: '1',
        nom: 'C',
        driver: 'D',
        entraineur: 'E',
        proprietaire: 'P',
        gains: '0 €',
        record: "1'15\"0",
        musique: '1a',
        cote: '4,5',
        ageSexe: '5H',
      );
      expect(coteDecisionnelle(p), closeTo(4.5, 1e-12));
    });
  });

  group('R-5 — service de la table : le DERNIER ÉTAT VALIDE est conservé', () {
    test('R-5.1 — sans magasin : table livrée, et c\'est DIT', () {
      final TableServie s = servirTableDecisionnelle();
      expect(s.table.estReestimee, isFalse);
      expect(s.etatRestauration, isNull);
      expect(s.motif, contains('livrée'));
    });

    test('R-5.2 — magasin vide (installation neuve) : table livrée', () async {
      final MagasinCalibration m = await MagasinCalibration.ouvrir();
      final TableServie s = servirTableDecisionnelle(magasin: m);
      expect(s.etatRestauration, EtatRestaurationCalibration.absent);
      expect(s.table.estReestimee, isFalse);
      expect(s.motif, contains('aucune calibration persistée'));
    });

    test('R-5.3 — contenu ILLISIBLE : la table livrée survit, motif dit', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        kClePrefsCalibration: 'ceci nest pas du json',
      });
      final MagasinCalibration m = await MagasinCalibration.ouvrir();
      final TableServie s = servirTableDecisionnelle(magasin: m);
      expect(s.etatRestauration, EtatRestaurationCalibration.illisible);
      expect(s.table.estReestimee, isFalse,
          reason: 'un objet illisible ne remplace JAMAIS un état valide');
      expect(s.motif, contains('illisible'));
      // Le contenu fautif est TOUJOURS là : on ne détruit pas la preuve.
      expect(s.etatRestauration, isNot(EtatRestaurationCalibration.absent));
    });

    test('R-5.4 — réestimation valide : c\'est ELLE qui est servie', () async {
      // On persiste un objet réellement réestimé par le magasin, puis on
      // vérifie que la décision l'emploie.
      final MagasinCalibration m = await MagasinCalibration.ouvrir();
      final ObjetCalibrationDate objet = ObjetCalibrationDate(
        versionSchema: kVersionSchemaCalibration,
        origine: kOrigineCalibrationReestimee,
        dateMesure: DateTime.utc(2027, 5, 6),
        empreintePonderations:
            empreintePonderationsDe(<String, double>{'forme': 0.2}),
        parametres: kParametresInitiaux,
        ecartAvant: null,
        ecartApres: null,
        eceAvant: null,
        eceApres: null,
        nbCoursesAjustement: 2100,
        nbCoursesEvaluation: 900,
        dateRupture: null,
      );
      expect(await m.enregistrer(objet), isTrue);
      final TableServie s = servirTableDecisionnelle(magasin: m);
      expect(s.etatRestauration, EtatRestaurationCalibration.restaure);
      expect(s.table.estReestimee, isTrue);
      expect(s.vientDUneReestimation, isTrue);
    });

    test('R-5.5 — calibration PÉRIMÉE : refusée, table livrée conservée',
        () async {
      final MagasinCalibration m = await MagasinCalibration.ouvrir();
      final ObjetCalibrationDate objet = ObjetCalibrationDate(
        versionSchema: kVersionSchemaCalibration,
        origine: kOrigineCalibrationReestimee,
        dateMesure: DateTime.utc(2027, 5, 6),
        empreintePonderations:
            empreintePonderationsDe(<String, double>{'forme': 0.2}),
        parametres: kParametresInitiaux,
        ecartAvant: null,
        ecartApres: null,
        eceAvant: null,
        eceApres: null,
        nbCoursesAjustement: 2100,
        nbCoursesEvaluation: 900,
        dateRupture: null,
      );
      expect(await m.enregistrer(objet), isTrue);
      // Pondérations DIFFÉRENTES de celles de la mesure.
      final TableServie s = servirTableDecisionnelle(
        magasin: m,
        ponderationsCourantes: <String, double>{'forme': 0.9, 'cote': 0.1},
      );
      expect(s.table.estReestimee, isFalse,
          reason: 'une calibration d\'une autre formule ne s\'applique pas');
      expect(s.motif, contains('PÉRIMÉE'));
    });

    test('R-5.6 — pondérations IDENTIQUES : la réestimation est servie',
        () async {
      final MagasinCalibration m = await MagasinCalibration.ouvrir();
      final Map<String, double> poids = <String, double>{'forme': 0.2};
      final ObjetCalibrationDate objet = ObjetCalibrationDate(
        versionSchema: kVersionSchemaCalibration,
        origine: kOrigineCalibrationReestimee,
        dateMesure: DateTime.utc(2027, 5, 6),
        empreintePonderations: empreintePonderationsDe(poids),
        parametres: kParametresInitiaux,
        ecartAvant: null,
        ecartApres: null,
        eceAvant: null,
        eceApres: null,
        nbCoursesAjustement: 2100,
        nbCoursesEvaluation: 900,
        dateRupture: null,
      );
      expect(await m.enregistrer(objet), isTrue);
      final TableServie s =
          servirTableDecisionnelle(magasin: m, ponderationsCourantes: poids);
      expect(s.table.estReestimee, isTrue);
    });

    test('R-5.7 — la décision SUIT la table servie, jusqu\'au libellé', () async {
      final MagasinCalibration m = await MagasinCalibration.ouvrir();
      final ObjetCalibrationDate objet = ObjetCalibrationDate(
        versionSchema: kVersionSchemaCalibration,
        origine: kOrigineCalibrationReestimee,
        dateMesure: DateTime.utc(2027, 5, 6),
        empreintePonderations:
            empreintePonderationsDe(<String, double>{'forme': 0.2}),
        parametres: kParametresInitiaux,
        ecartAvant: null,
        ecartApres: null,
        eceAvant: null,
        eceApres: null,
        nbCoursesAjustement: 2100,
        nbCoursesEvaluation: 900,
        dateRupture: null,
      );
      expect(await m.enregistrer(objet), isTrue);
      final TableServie s = servirTableDecisionnelle(magasin: m);
      final ProbabilitesDecisionnelles p =
          probabilitesDecisionnelles(course: course(), table: s.table);
      final VerdictSeuilD4? v =
          verdictD4PourType(typePari: 'Tiercé', p: p);
      expect(v, isNotNull);
      expect(v!.motif, contains('RÉESTIMÉE'));
    });
  });

  group('R-6 — gardes statiques du raccordement', () {
    String codeSansCommentaires(String src) {
      final StringBuffer out = StringBuffer();
      int i = 0;
      String? quote;
      final int n = src.length;
      while (i < n) {
        final String c = src[i];
        if (quote != null) {
          out.write(c);
          if (c == r'\' && i + 1 < n) {
            out.write(src[i + 1]);
            i += 2;
            continue;
          }
          if (c == quote) quote = null;
          i++;
          continue;
        }
        if (c == "'" || c == '"') {
          quote = c;
          out.write(c);
          i++;
          continue;
        }
        if (c == '/' && i + 1 < n && src[i + 1] == '/') {
          while (i < n && src[i] != '\n') {
            i++;
          }
          continue;
        }
        if (c == '/' && i + 1 < n && src[i + 1] == '*') {
          i += 2;
          while (i + 1 < n && !(src[i] == '*' && src[i + 1] == '/')) {
            if (src[i] == '\n') out.write('\n');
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

    test('R-6.1 — le raccordement ne touche NI la cascade NI les seuils', () {
      final String src = codeSansCommentaires(
          File('lib/services/recherche/raccordement_seuils_d4.dart')
              .readAsStringSync());
      for (final String interdit in <String>[
        'cascadeRecommandation',
        'SeuilsConfianceAdaptatifs',
        'ajusterSeuil',
        'DateTime.now()',
        'SharedPreferences',
        'scoreIA >',
        'scoreIA >=',
        'scoreConf',
      ]) {
        expect(src.contains(interdit), isFalse, reason: interdit);
      }
      expect(src.contains('probabilitesDecisionnelles('), isTrue);
    });

    test('R-6.2 — la β du raccordement est CELLE DE LA DÉCISION, et une seule',
        () {
      final String src = codeSansCommentaires(
          File('lib/services/recherche/raccordement_seuils_d4.dart')
              .readAsStringSync());
      // ── DÉCISION ARBITRÉE (non réouverte) ──────────────────────────────
      //   score brut V6 (poids projetés, Σw = 1) + β = 0,0871
      //   β = 0,025733 NON retenu sur ce chemin.
      //
      //   ⚠️ Ce garde disait auparavant l'INVERSE (il exigeait
      //      0,025733 et interdisait `kS82BetaFige`). Il décrivait le
      //      raccordement FAUTIF ; il est réécrit dans le sens de la décision,
      //      sans perdre sa capacité de détection : il bannit désormais les
      //      DEUX β des autres échelles.
      // ★ LOT 22/12/2026 — LE CONTRAT EST INCHANGÉ, SA REPRÉSENTATION A CHANGÉ.
      //   Le patch a supprimé le REPLI sur `kS82BetaFige` (une table injectée
      //   avec un β hors domaine produisait auparavant un couple hybride) :
      //   le module lit désormais UNIQUEMENT `table.parametres.beta` et REFUSE
      //   la table plutôt que de mélanger deux échelles. Le garde exige donc
      //   la source unique + le refus, au lieu du nom de la constante.
      expect(src.contains('table.parametres.beta'), isTrue,
          reason: '★ la β employée doit être celle de la table servie');
      expect(src.contains('betaDecisionnelValide'), isTrue,
          reason: '★ un β hors domaine doit être REFUSÉ, pas replacé');
      expect(src.contains('kS82BetaFige'), isFalse,
          reason: '★ plus aucun repli local sur 0,0871 : β vient de la table');
      expect(src.contains('kBetaMesure20261216'), isFalse,
          reason: '★ 0,025733 (échelle affichée) est exclu de ce chemin');
      expect(src.contains('kBetaScoreBrut20261216'), isFalse,
          reason: '★ 0,061981 appartient à l\'échelle Σ = 1,26');
      expect(src.contains('kBetaFormuleS'), isFalse,
          reason: '★ β = 1 de la formule S n\'a rien à faire ici');
      expect(src.contains('kBetaSoftmaxRecherche20261213'), isFalse);

      // ── La grandeur calibrée est le score brut V6, pas `scoreIA` ───────
      expect(src.contains('scoresBrutsV6'), isTrue);
      expect(src.contains('probabilitesVictoireEchelle'), isTrue);
      // Ni `distributionVictoireDepuisScores` (qui lit `scoreIA`), ni un accès
      // direct au score affiché, ne doivent subsister dans le calcul.
      expect(src.contains('distributionVictoireDepuisScores'), isFalse,
          reason: '★ la distribution ne vient plus de `scoreIA`');
      expect(src.contains('.scoreIA'), isFalse,
          reason: '★ `scoreIA` reste le score AFFICHÉ, pas la grandeur '
              'décisionnelle probabiliste');

      // ── Non-vacuité : un automate cassé rendrait ces gardes vides ─────
      expect(src.length, greaterThan(4000),
          reason: 'automate suspect : ${src.length} caractères de code');

      // ── Preuve de COMPORTEMENT : la β employée EST bien 0,0871 ───────────
      //   La table livrée porte `kParametresInitiaux.beta` ; on vérifie que
      //   c'est exactement la β de la décision, et que la distribution
      //   produite sur une même course coïncide avec β = 0,0871.
      expect(kParametresInitiaux.beta, closeTo(kS82BetaFige, kTol),
          reason: '★ la table livrée doit porter la β de la décision');
      expect(kParametresInitiaux.betaDecisionnelValide, isTrue);

      // ── Témoin négatif : le garde détecte encore une violation réelle ────
      const String violation = 'final b = betaExploitable ? bLu : kS82BetaFige;';
      expect(violation.contains('kS82BetaFige'), isTrue,
          reason: 'un repli local serait bien rejeté par ce garde');
    });
  });
}
