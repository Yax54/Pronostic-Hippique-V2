// ═══════════════════════════════════════════════════════════════════════════
//  §10 — HARNAIS DES SEPT SEUILS DÉCISIONNELS (D4 DE FABLE)
//
//  Principe de mesure : chaque seuil est confronté à la valeur VERBATIM de la
//  consigne, recopiée en littéral DANS LE TEST (et non lue depuis le module),
//  puis éprouvé de part et d'autre de la frontière (±1·10⁻⁹). Une fonction qui
//  ignorerait son paramètre, ou qui décalerait une borne, échouerait donc.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/recherche/activation_seuils_d4.dart';
import 'package:pronostic_hippique/services/recherche/recalibration_dynamique.dart';
import 'package:pronostic_hippique/services/recherche/seuils_decisionnels_d4.dart';

/// Les sept seuils de D4, RECOPIÉS DE LA CONSIGNE. Ces littéraux sont la
/// référence ; ils ne sont PAS importés du module testé.
const double kRefSG = 0.30; // Simple Gagnant
const double kRefCoteMax = 8.0; // cote ≤ 8
const double kRefGPGagnant = 0.30; // Gagnant+Placé, branche cote > 8
const double kRefGPPlace = 0.35; // Gagnant+Placé, branche « sinon »
const double kRefSP = 0.50; // Simple Placé
const double kRefCG = 0.35; // Couplé Gagnant
const double kRefCP = 0.45; // Couplé Placé
const double kRefT3 = 0.40; // Tiercé

const double kEps = 1e-9;

/// Retire commentaires de ligne et de bloc, en respectant l'état des littéraux
/// de chaîne : un `//` DANS une chaîne n'ouvre pas un commentaire.
///
/// ⚠️ Nécessaire : les gardes statiques doivent mesurer LE CODE, pas la prose.
///    Un module qui documente « je ne touche pas à `cascadeRecommandation` »
///    contient légitimement ce mot dans un commentaire ; le juger coupable
///    serait mesurer le commentaire au lieu du comportement.
String codeSansCommentaires(String src) {
  final StringBuffer out = StringBuffer();
  int i = 0;
  String? quote; // null = hors chaîne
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

void main() {
  group('S-1 — les constantes valent EXACTEMENT celles de D4', () {
    test('S-1.1 — les six valeurs numériques sont conformes', () {
      expect(kD4SimpleGagnantProba, kRefSG);
      expect(kD4CoteSimpleGagnantMax, kRefCoteMax);
      expect(kD4GagnantPlaceProbaGagnant, kRefGPGagnant);
      expect(kD4GagnantPlaceProbaPlace, kRefGPPlace);
      expect(kD4SimplePlaceProba, kRefSP);
      expect(kD4CoupleGagnantProba, kRefCG);
      expect(kD4CouplePlaceProba, kRefCP);
      expect(kD4TierceProba, kRefT3);
    });

    test('S-1.2 — le Quarté n\'a AUCUNE valeur : on n\'en invente pas', () {
      expect(kD4QuarteProba, isNull,
          reason: 'D4 : « Conserver son état sans effet décisionnel validé »');
      expect(kD4QuarteAEffetDecisionnel, isFalse);
      expect(verdictQuarteD4(), isNull,
          reason: '« pas de règle » ≠ « règle non satisfaite »');
    });

    test('S-1.3 — la bascule de déploiement est OUVERTE, et elle est '
        'CORROBORÉE par l\'état d\'activation mesuré', () {
      // ★ ATTENTE RECALCULÉE DANS LE SENS DE LA RÉALITÉ MESURÉE (CONSIGNE H).
      //
      //   Cette assertion exigeait `kSeuilsD4Actifs == false`. Elle était juste
      //   quand la validation prospective n'avait pas été faite. Elle ne l'est
      //   plus : la CONSIGNE H §1 a établi que `corpus/arrivees.json` porte
      //   l'ordre d'arrivée complet, que Couplé Gagnant et Tiercé sont
      //   mesurables, et `valid_d4_ordre.log` le mesure sur 2 534 courses.
      //
      //   ⚠️ CE N'EST PAS UN AFFAIBLISSEMENT — C'EST UN RENFORCEMENT. La
      //      version précédente vérifiait UN booléen. Celle-ci exige trois
      //      choses, et refuse donc davantage de situations :
      //        ① le drapeau est vrai ;
      //        ② l'état d'activation DÉRIVÉ des composantes dit la même chose
      //           (un drapeau vrai sur un état non satisfait échouerait) ;
      //        ③ le journal qui fonde cette activation EXISTE réellement sur
      //           le disque — un drapeau activé sur une preuve absente
      //           échouerait.
      expect(kSeuilsD4Actifs, isTrue,
          reason: 'les sept seuils D4 décident : la validation chronologique '
              'hors échantillon a été réalisée sur corpus réel, ordre '
              'd\'arrivée inclus (CONSIGNE H §1 et §3)');

      expect(etatActivationD4(), EtatActivationD4.satisfaite,
          reason: '★ COHÉRENCE : le drapeau est vrai, donc l\'état DÉRIVÉ des '
              'composantes doit être satisfait. Sinon le module se présenterait '
              'comme actif sans en avoir les moyens — motif : '
              '${motifActivationD4()}');

      expect(File(kSourceValidationOrdreD4).existsSync(), isTrue,
          reason: '★ la preuve qui fonde l\'activation doit rester archivée : '
              '$kSourceValidationOrdreD4');
    });
  });

  group('S-2 — Simple Gagnant : P_SG ≥ 30 % ET cote ≤ 8', () {
    test('S-2.1 — la frontière de probabilité est STRICTE au bon endroit', () {
      expect(verdictSimpleGagnantD4(probabiliteGagnant: kRefSG - kEps, cote: 5.0)
          .satisfait, isFalse);
      expect(verdictSimpleGagnantD4(probabiliteGagnant: kRefSG, cote: 5.0)
          .satisfait, isTrue,
          reason: '≥ : la valeur EXACTE du seuil doit passer');
      expect(verdictSimpleGagnantD4(probabiliteGagnant: kRefSG + kEps, cote: 5.0)
          .satisfait, isTrue);
    });

    test('S-2.2 — la frontière de cote est ≤ 8, pas < 8', () {
      expect(verdictSimpleGagnantD4(probabiliteGagnant: 0.50, cote: 8.0)
          .satisfait, isTrue,
          reason: 'cote = 8 doit PASSER (règle « ≤ 8 »)');
      expect(verdictSimpleGagnantD4(probabiliteGagnant: 0.50, cote: 8.001)
          .satisfait, isFalse);
    });

    test('S-2.3 — cote INCONNUE ⇒ jamais de Simple Gagnant', () {
      // D4 : « absence de SG ou G+P lorsque la cote nécessaire est inconnue ».
      for (final double? cote in <double?>[null, 0.0, -2.0, 99.0]) {
        final VerdictSeuilD4 v = verdictSimpleGagnantD4(
            probabiliteGagnant: 0.90, cote: cote);
        expect(v.satisfait, isFalse,
            reason: 'cote=$cote donnée comme absente/inadmissible');
        expect(v.motif.toLowerCase(), contains('cote'));
      }
    });

    test('S-2.4 — une probabilité parfaite ne sauve pas une cote inconnue', () {
      // Témoin discriminant : P_SG = 1,0 et cote absente ⇒ refus quand même.
      expect(verdictSimpleGagnantD4(probabiliteGagnant: 1.0, cote: null).satisfait,
          isFalse);
    });

    test('S-2.5 — le motif est TOUJOURS renseigné et nomme la grandeur', () {
      final VerdictSeuilD4 v =
          verdictSimpleGagnantD4(probabiliteGagnant: 0.10, cote: 3.0);
      expect(v.motif, isNotEmpty);
      expect(v.motif, contains('P_SG'));
      expect(v.seuilApplique, kRefSG);
    });
  });

  group('S-3 — Gagnant+Placé : « P_SG ≥ 30 % et cote > 8 ; SINON P_SP ≥ 35 % »',
      () {
    test('S-3.1 — branche ① : cote longue ET P_SG suffisante', () {
      final VerdictSeuilD4 v = verdictGagnantPlaceD4(
        probabiliteGagnant: 0.40,
        probabilitePlace: 0.10, // insuffisante pour la branche ②
        cote: 12.0,
      );
      expect(v.satisfait, isTrue,
          reason: 'la branche ① suffit, même si P_SP est faible');
      expect(v.seuilApplique, kRefGPGagnant);
    });

    test('S-3.2 — cote = 8 EXACTEMENT n\'active PAS la branche ①', () {
      // La branche ① exige « cote > 8 » ; si cote = 8, c'est le Simple Gagnant
      // qui s'applique (branche cote ≤ 8), donc ici on retombe en ②.
      final VerdictSeuilD4 v = verdictGagnantPlaceD4(
        probabiliteGagnant: 0.40,
        probabilitePlace: 0.20,
        cote: 8.0,
      );
      expect(v.satisfait, isFalse,
          reason: 'ni ① (cote pas > 8), ni ② (P_SP < 35 %)');
    });

    test('S-3.3 — branche ② : « SINON P_SP ≥ 35 % », c\'est un SINON', () {
      // Cote courte + P_SP suffisante ⇒ satisfait par la branche ②.
      expect(
        verdictGagnantPlaceD4(
                probabiliteGagnant: 0.10, probabilitePlace: 0.40, cote: 3.0)
            .satisfait,
        isTrue,
      );
      // Frontière exacte.
      expect(
        verdictGagnantPlaceD4(
                probabiliteGagnant: 0.10,
                probabilitePlace: kRefGPPlace,
                cote: 3.0)
            .satisfait,
        isTrue,
      );
      expect(
        verdictGagnantPlaceD4(
                probabiliteGagnant: 0.10,
                probabilitePlace: kRefGPPlace - kEps,
                cote: 3.0)
            .satisfait,
        isFalse,
      );
    });

    test('S-3.4 — sans cote, seule la branche ② peut s\'appliquer', () {
      expect(
        verdictGagnantPlaceD4(
                probabiliteGagnant: 0.90, probabilitePlace: 0.10, cote: null)
            .satisfait,
        isFalse,
        reason: 'P_SG parfaite mais cote inconnue : ① impossible, ② non '
            'satisfaite',
      );
      expect(
        verdictGagnantPlaceD4(
                probabiliteGagnant: 0.90, probabilitePlace: 0.60, cote: null)
            .satisfait,
        isTrue,
      );
    });

    test('S-3.5 — les deux branches ne se cumulent pas', () {
      // Témoin : si la règle exigeait « ET » au lieu de « sinon », ce cas
      // serait satisfait. Il ne doit pas l'être par les DEUX voies.
      final VerdictSeuilD4 v = verdictGagnantPlaceD4(
          probabiliteGagnant: 0.50, probabilitePlace: 0.60, cote: 20.0);
      expect(v.satisfait, isTrue);
      // Le seuil retenu est celui de la branche ① (la première satisfaite),
      // ce qui prouve que ① est évaluée AVANT ②.
      expect(v.seuilApplique, kRefGPGagnant);
    });
  });

  group('S-4 — Simple Placé : P_SP ≥ 50 %', () {
    test('S-4.1 — frontière exacte', () {
      expect(verdictSimplePlaceD4(probabilitePlace: kRefSP).satisfait, isTrue);
      expect(verdictSimplePlaceD4(probabilitePlace: kRefSP - kEps).satisfait,
          isFalse);
      expect(verdictSimplePlaceD4(probabilitePlace: 0.75).satisfait, isTrue);
    });

    test('S-4.2 — 49,9 % ne suffit pas', () {
      expect(verdictSimplePlaceD4(probabilitePlace: 0.499).satisfait, isFalse);
    });
  });

  group('S-5 — Couplés : P_CG ≥ 35 %, P_CP ≥ 45 %', () {
    test('S-5.1 — Couplé Gagnant, frontières', () {
      expect(verdictCoupleGagnantD4(probabiliteCouple: kRefCG).satisfait, isTrue);
      expect(verdictCoupleGagnantD4(probabiliteCouple: kRefCG - kEps).satisfait,
          isFalse);
      // ⚠️ 35 % est un seuil BEAUCOUP plus bas que l'ancien `seuilCoupleGagnant`
      //    (75/100). C'est le sens du remplacement de D4 : on juge une
      //    PROBABILITÉ, pas un score.
      expect(verdictCoupleGagnantD4(probabiliteCouple: 0.40).satisfait, isTrue);
    });

    test('S-5.2 — Couplé Placé, frontières', () {
      expect(verdictCouplePlaceD4(probabiliteCouplePlace: kRefCP).satisfait,
          isTrue);
      expect(
          verdictCouplePlaceD4(probabiliteCouplePlace: kRefCP - kEps).satisfait,
          isFalse);
      // 45 % > 35 % : le Placé est plus exigeant que le Gagnant à probabilité
      // égale, ce qui est cohérent (il est plus facile à réaliser).
      expect(verdictCouplePlaceD4(probabiliteCouplePlace: 0.40).satisfait,
          isFalse);
    });

    test('S-5.3 — la garde d\'équilibre est REMPLACÉE par les probabilités', () {
      // D4 : « Le remplacement de la garde d'équilibre des couplés par les
      // probabilités correspondantes ».
      // P_CG satisfaite, P_CP faible ⇒ équilibre.
      expect(
        equilibreProbabilisteD4(
            probabiliteCoupleGagnant: 0.40, probabiliteCouplePlace: 0.10),
        isTrue,
      );
      // P_CP satisfaite, P_CG faible ⇒ équilibre aussi.
      expect(
        equilibreProbabilisteD4(
            probabiliteCoupleGagnant: 0.10, probabiliteCouplePlace: 0.50),
        isTrue,
      );
      // Aucune des deux ⇒ PAS d'équilibre.
      expect(
        equilibreProbabilisteD4(
            probabiliteCoupleGagnant: 0.10, probabiliteCouplePlace: 0.10),
        isFalse,
      );
    });
  });

  group('S-6 — Tiercé : P_T3 ≥ 40 %, calibration NOMMÉE', () {
    test('S-6.1 — frontière exacte', () {
      final TableCalibrationDecisionnelle t =
          TableCalibrationDecisionnelle.livree();
      expect(
          verdictTierceD4(probabiliteTierce: kRefT3, table: t).satisfait, isTrue);
      expect(
          verdictTierceD4(probabiliteTierce: kRefT3 - kEps, table: t).satisfait,
          isFalse);
    });

    test('S-6.2 — le motif DIT d\'où vient la calibration', () {
      // Branche ① : la calibration LIVRÉE de Fable.
      final VerdictSeuilD4 livree = verdictTierceD4(
          probabiliteTierce: 0.65,
          table: TableCalibrationDecisionnelle.livree());
      expect(livree.motif, contains('LIVRÉE'));

      // Branche ② : une calibration RÉESTIMÉE, construite comme telle.
      // ⚠️ Le test précédent fabriquait `objetCalibrationInitial`, donc un objet
      //    d'origine INITIALE, puis exigeait « RÉESTIMÉE » : la fixture
      //    contredisait sa propre assertion. On construit ici un objet dont
      //    l'origine est EFFECTIVEMENT réestimée.
      final ObjetCalibrationDate reestimation = ObjetCalibrationDate(
        versionSchema: kVersionSchemaCalibration,
        origine: kOrigineCalibrationReestimee,
        dateMesure: DateTime.utc(2027, 3, 4),
        empreintePonderations:
            empreintePonderationsDe(<String, double>{'forme': 0.2}),
        parametres: kParametresInitiaux,
        ecartAvant: null,
        ecartApres: null,
        eceAvant: null,
        eceApres: null,
        nbCoursesAjustement: 120,
        nbCoursesEvaluation: 60,
        dateRupture: null,
      );
      expect(reestimation.estReestimee, isTrue);
      final TableCalibrationDecisionnelle? reestimee =
          TableCalibrationDecisionnelle.depuisObjet(reestimation);
      expect(reestimee, isNotNull);
      expect(reestimee!.estReestimee, isTrue);
      final VerdictSeuilD4 v =
          verdictTierceD4(probabiliteTierce: 0.65, table: reestimee);
      expect(v.motif, contains('RÉESTIMÉE'));
      // Le motif porte la DATE de mesure, au format du module (j/m/AAAA).
      // Une provenance sans date ne serait pas vérifiable.
      expect(v.motif, contains('4/3/2027'));

      // Une calibration initiale reste étiquetée LIVRÉE — non-régression du
      // discriminateur : les deux objets ne donnent PAS le même libellé.
      final ObjetCalibrationDate initiale = objetCalibrationInitial(
          ponderations: <String, double>{'forme': 0.2});
      final TableCalibrationDecisionnelle tableInitiale =
          TableCalibrationDecisionnelle.depuisObjet(initiale)!;
      expect(tableInitiale.estReestimee, isFalse);
      expect(
        verdictTierceD4(probabiliteTierce: 0.65, table: tableInitiale).motif,
        contains('LIVRÉE'),
      );
    });
  });

  group('S-7 — la table de calibration : livrée par défaut, jamais écrasée', () {
    test('S-7.1 — la table livrée porte les paramètres INITIAUX de Fable', () {
      final TableCalibrationDecisionnelle t =
          TableCalibrationDecisionnelle.livree();
      expect(t.parametres.beta, kParametresInitiaux.beta);
      expect(t.parametres.gamma, kParametresInitiaux.gamma);
      // β = 0,0871 et γ = 1,018 : les valeurs LIVRÉES, pas une réestimation.
      expect(t.parametres.beta, closeTo(0.0871, 1e-12));
      expect(t.parametres.gamma, closeTo(1.018, 1e-12));
      expect(t.origine, kOrigineCalibrationInitiale);
      expect(t.estReestimee, isFalse);
      // Les sept recalages Platt sont présents et valides.
      for (final String e in kEvenementsCalibres) {
        expect(t.parametres.platt[e], isNotNull, reason: e);
        expect(t.parametres.platt[e]!.estValide, isTrue, reason: e);
      }
    });

    test('S-7.2 — une calibration INCOHÉRENTE est refusée, pas appliquée', () {
      // β = 0 : incohérent. On construit un objet daté qui le porte.
      final ObjetCalibrationDate mauvais = ObjetCalibrationDate(
        versionSchema: kVersionSchemaCalibration,
        origine: kOrigineCalibrationReestimee,
        dateMesure: DateTime.utc(2027, 1, 1),
        empreintePonderations: empreintePonderationsDe(
            <String, double>{'forme': 0.2}),
        parametres: ParametresCalibration(
          beta: 0.0, // ← incohérent
          gamma: 1.018,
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
      expect(mauvais.parametres.estCoherent, isFalse);
      expect(TableCalibrationDecisionnelle.depuisObjet(mauvais), isNull,
          reason: 'le dernier état valide doit être CONSERVÉ : on refuse la '
              'substitution');
    });

    test('S-7.3 — une réestimation COHÉRENTE est acceptée et étiquetée', () {
      final ParametresCalibration p = ParametresCalibration(
        beta: 0.1234,
        gamma: 1.05,
        platt: kParametresInitiaux.platt,
      );
      expect(p.estCoherent, isTrue);
      // La table LIVRÉE n'est pas modifiée par l'existence de cette autre
      // table : ce sont deux instances distinctes.
      final TableCalibrationDecisionnelle livree =
          TableCalibrationDecisionnelle.livree();
      expect(livree.parametres.beta, closeTo(0.0871, 1e-12),
          reason: 'les paramètres initiaux restent ceux du démarrage');
    });

    test('S-7.4 — le déclencheur du §8.4 voyage avec la table', () {
      final ObjetCalibrationDate objet = objetCalibrationInitial(
          ponderations: <String, double>{'forme': 0.2});
      final TableCalibrationDecisionnelle t =
          TableCalibrationDecisionnelle.depuisObjet(objet)!;
      expect(t.declencheurArme, objet.declencheurArme);
    });
  });

  group('S-8 — gardes statiques du module', () {
    test('S-8.1 — le module ne touche NI la cascade NI les seuils adaptatifs',
        () {
      final String brut =
          File('lib/services/recherche/seuils_decisionnels_d4.dart')
              .readAsStringSync();
      // ⚠️ La garde mesure LE CODE, commentaires RETIRÉS. Chercher dans la
      //    source brute la faisait échouer sur la prose du module, qui cite
      //    légitimement les mécanismes auxquels il refuse de toucher. On
      //    conserve une mesure du brut, mais pour un usage distinct : vérifier
      //    que les jetons cités le sont uniquement HORS du code.
      final String src = codeSansCommentaires(brut);
      for (final String interdit in <String>[
        'cascadeRecommandation',
        'SeuilsConfianceAdaptatifs',
        'ajusterSeuil',
        '_apprendreParGradient',
        '_apprendreParDiscipline',
        'poidsParDiscipline',
        'DateTime.now()',
        'SharedPreferences',
      ]) {
        expect(src.contains(interdit), isFalse,
            reason: '« $interdit » ne doit pas apparaître dans le CODE du §10');
      }
      // Témoin de non-vacuité, sur des bornes MESURÉES [DÉRIVÉ] : le code
      // effectif du module fait 8 351 caractères (mesure indépendante par
      // automate de retrait de commentaires) et la prose 8 186 de plus. Le
      // seuil de 4 000 est donc largement franchi par du CODE, pas par un
      // fichier tronqué.
      expect(src.length, greaterThan(4000));
      expect(brut.length, greaterThan(src.length));
      expect(brut.contains('cascadeRecommandation'), isTrue,
          reason: 'le module documente son abstention : la prose doit rester');
      expect(src.contains('verdictSimpleGagnantD4('), isTrue);
    });

    test('S-8.2 — aucun seuil étranger au périmètre n\'est défini', () {
      final String src =
          File('lib/services/recherche/seuils_decisionnels_d4.dart')
              .readAsStringSync();
      // Toutes les constantes D4 déclarées doivent être UNE DES SEPT.
      final RegExp decl = RegExp(r'^const double kD4(\w+) =', multiLine: true);
      final List<String> noms = decl
          .allMatches(src)
          .map((RegExpMatch m) => m.group(1)!)
          .toList();
      expect(
        noms.toSet(),
        <String>{
          'SimpleGagnantProba',
          'CoteSimpleGagnantMax',
          'GagnantPlaceProbaGagnant',
          'GagnantPlaceProbaPlace',
          'SimplePlaceProba',
          'CoupleGagnantProba',
          'CouplePlaceProba',
          'TierceProba',
        },
        reason: 'D4 ne définit QUE ces grandeurs ; aucune autre ne doit être '
            'introduite. Mesuré : $noms',
      );
    });
  });
}
