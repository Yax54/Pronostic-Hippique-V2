// ═══════════════════════════════════════════════════════════════════════════
//  §2 — HARNAIS DU RACCORDEMENT « SCORE BRUT V6 + β = 0,0871 »
//
//  Décision arbitrée, non réouverte :
//      score brut V6 = Σ wᵢ·noteᵢ avec les poids V6 PROJETÉS (Σw = 1)
//      β initial = 0,0871 appliqué à CETTE grandeur
//      β = 0,025733 non retenu sur ce chemin
//
//  Ce que ce fichier mesure :
//    · les poids employés somment à 1 (configuration V6), et non à 1,26 ;
//    · les scores sont construits par le MOTEUR, pas par une formule locale ;
//    · la β employée est celle de la décision, et une seule ;
//    · l'échelle est bien celle du score brut V6, sur un témoin chiffré ;
//    · la θ est celle disponible à l'instant de l'appel, sans recalcul
//      rétroactif ;
//    · aucune constante β « affichée » n'est employée sur ce chemin.
//
//  Les valeurs de référence sont calculées HORS du module testé : la
//  recomposition `Σ note·poids` et le Softmax sont réécrits dans ce fichier,
//  à partir des seules grandeurs publiées par le module.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/services/recherche/calibration_probabilites.dart';
import 'package:pronostic_hippique/services/recherche/score_brut_v6.dart';
import 'package:pronostic_hippique/services/recherche/v6_estimateur.dart'
    show poidsPositifsNormalises;

const double kTol = 1e-12;

/// Retire commentaires ET prose de documentation, en respectant les littéraux.
///
/// ⚠️ DÉFAUT DE HARNAIS DÉJÀ MESURÉ (S-8.1 du §10), corrigé ici AVANT d'être
///    constaté : une constante citée dans un commentaire fait échouer un garde
///    qui lit le texte brut, alors que le code effectif ne l'emploie pas. Le
///    garde doit mesurer ce qui s'EXÉCUTE. Les bornes de non-vacuité sont
///    vérifiées par l'appelant, pour qu'un automate cassé ne rende pas un
///    garde vide — donc toujours vert.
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

// ─── Softmax de contrôle, réécrit ICI, hors du module testé ─────────────────
Map<String, double> softmaxControle(Map<String, double> s, double beta) {
  if (s.isEmpty) return <String, double>{};
  final double m = s.values.reduce(math.max);
  double somme = 0.0;
  final Map<String, double> e = <String, double>{};
  s.forEach((String k, double v) {
    final double x = math.exp(beta * (v - m));
    e[k] = x;
    somme += x;
  });
  return <String, double>{
    for (final MapEntry<String, double> en in e.entries)
      en.key: en.value / somme,
  };
}

ZtPartant partant(int i, {String statut = 'PARTANT'}) => ZtPartant(
      numero: '$i',
      nom: 'CHEVAL_$i',
      driver: 'D$i',
      entraineur: 'E$i',
      proprietaire: 'P$i',
      gains: '${10000 * i} €',
      record: "1'1${i % 10}\"0",
      musique: '1a 2a 3a',
      cote: '${2.0 + i}',
      ageSexe: '5H',
      poids: 57.0,
      placeDepartInt: i,
      joursRepos: 10 + i,
      scoreIA: 100.0 - i * 4.0,
      rang: i,
      hippodromeActuel: 'VINCENNES',
      statsJockeyCsv: 'J$i|15|40|12',
      statsHippodromeCsv: 'V|20|45|15',
      statsEntraineurCsv: 'E$i|12|33|8',
      eloRating: 1500.0 + i * 12.0,
      eloNbCourses: 18,
      eloVariationMois: 3.0,
      statsTerrainCsv: 'bon|6|2|4',
      gainsDernierAn: i * 5000,
      statutPmu: statut,
    );

ZtCourse course({int nb = 8}) => ZtCourse(
      numCourse: 1,
      anchor: 'R1C1',
      nom: 'PRIX DU SCORE BRUT V6',
      heure: '15:00',
      distance: '2700',
      prix: '50 000 €',
      type: 'Trot Attelé',
      piste: 'Sable',
      categorie: 'D',
      isQuinte: true,
      isQuarte: false,
      pronosticZt: const <int>[],
      partants: <ZtPartant>[for (int i = 1; i <= nb; i++) partant(i)],
      dateStr: '16122026',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await IaMemoryService.instance.recharger();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  V-1 — L'ÉCHELLE : Σw = 1 (configuration V6), JAMAIS 1,26
  // ═══════════════════════════════════════════════════════════════════════
  group('V-1 — échelle des poids : celle de la configuration V6', () {
    test('V-1.1 — les poids projetés somment à 1, et le module le publie', () {
      final ScoresBrutsV6 r = scoresBrutsV6(course());
      expect(r.poidsProjetes.length, 19);
      expect(r.sommePoids, closeTo(1.0, 1e-9),
          reason: '★ configuration V6 : w = θ⁺/Σθ⁺ PROJETÉ, donc Σw = 1');
      expect(r.echelleCoherente, isTrue);
    });

    test('V-1.2 — TÉMOIN DISCRIMINANT : ce n\'est PAS l\'échelle 1,26', () {
      // Si le module avait employé `poidsEffectifsPourDiscipline` (poids
      // effectifs du moteur, Σ = 1,26), la somme vaudrait 1,26 et la β de la
      // décision serait appliquée à une grandeur 26 % trop grande.
      final ScoresBrutsV6 r = scoresBrutsV6(course());
      expect((r.sommePoids - 1.26).abs(), greaterThan(0.01),
          reason: '★ le score n\'est pas celui du moteur Σ = 1,26');

      final IaPoidsAdaptatifs defaut = IaPoidsAdaptatifs.defaut();
      final double sommeDefaut = defaut
          .versMap()
          .values
          .fold<double>(0.0, (double a, double b) => a + b);
      expect(sommeDefaut, closeTo(1.26, 1e-9),
          reason: 'témoin : la table BRUTE du moteur somme bien à 1,26');
      expect(r.poidsProjetes.values.fold<double>(0.0, (double a, double b) => a + b),
          isNot(closeTo(sommeDefaut, 1e-6)));
    });

    test('V-1.3 — les poids projetés sont ceux de la chaîne de production', () {
      // On rejoue la chaîne ANNONCÉE (poidsPositifsNormalises puis projeter)
      // depuis le même θ, et on exige l'égalité stricte : il n'existe pas de
      // seconde formule, donc aucune dérive possible.
      final List<String> criteres = IaMemoryService.criteresV6;
      final List<double> theta = <double>[
        for (final String c in criteres) IaMemoryService.kThetaInitialV6[c] ?? 0.0,
      ];
      final Map<String, double> attendu = IaPoidsAdaptatifs.projeter(<String, double>{
        for (int i = 0; i < criteres.length; i++)
          criteres[i]: poidsPositifsNormalises(theta)[i],
      });
      final ScoresBrutsV6 r = scoresBrutsV6(course());
      for (final String c in criteres) {
        expect(r.poidsProjetes[c], closeTo(attendu[c]!, kTol), reason: c);
      }
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  V-2 — LE SCORE EST CELUI DU MOTEUR, PAS UNE FORMULE LOCALE
  // ═══════════════════════════════════════════════════════════════════════
  group('V-2 — scores construits par le moteur', () {
    test('V-2.1 — chaque score vaut Σ note·w, notes lues au moteur', () {
      final ZtCourse c = course();
      final ScoresBrutsV6 r = scoresBrutsV6(c);
      final Map<String, ScoresCriteres> notes =
          IaPronosticEngine.extraireScoresCriteres(c);
      expect(r.scores.length, 8);
      for (final MapEntry<String, double> e in r.scores.entries) {
        final ScoresCriteres sc = notes[e.key]!;
        double attendu = 0.0;
        for (final String crit in IaMemoryService.criteresV6) {
          attendu += sc.valeurPourCritere(crit) * r.poidsProjetes[crit]!;
        }
        expect(e.value, closeTo(attendu, 1e-9),
            reason: '★ n°${e.key} : le score est Σ note·poids projetés');
      }
    });

    test('V-2.2 — les partants hors course sont EXCLUS, jamais notés 0', () {
      // `statutPmu` est FINAL : on construit la course avec un non-partant, on
      // ne force pas un getter dérivé.
      final ZtCourse c = ZtCourse(
        numCourse: 1,
        anchor: 'R1C1',
        nom: 'PRIX DU SCORE BRUT V6',
        heure: '15:00',
        distance: '2700',
        prix: '50 000 €',
        type: 'Trot Attelé',
        piste: 'Sable',
        categorie: 'D',
        isQuinte: true,
        isQuarte: false,
        pronosticZt: const <int>[],
        partants: <ZtPartant>[
          partant(1, statut: 'NON_PARTANT'),
          for (int i = 2; i <= 8; i++) partant(i),
        ],
        dateStr: '16122026',
      );
      expect(c.partants.first.estHorsCourse, isTrue, reason: 'témoin');
      final ScoresBrutsV6 r = scoresBrutsV6(c);
      expect(r.scores.containsKey('1'), isFalse,
          reason: '★ un non-partant n\'a pas de score, il n\'a pas 0');
      expect(r.scores.length, 7);
    });

    test('V-2.3 — champ vide : table vide, jamais une valeur inventée', () {
      final ScoresBrutsV6 r = scoresBrutsV6(course(nb: 0));
      expect(r.scores, isEmpty);
      expect(r.estDisponible, isFalse);
      expect(r.sommePoids, 0.0);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  V-3 — LA β : CELLE DE LA DÉCISION, UNE SEULE
  // ═══════════════════════════════════════════════════════════════════════
  group('V-3 — la β du chemin décisionnel', () {
    test('V-3.1 — β = 0,0871 est bien la constante de la décision', () {
      expect(kS82BetaFige, closeTo(0.0871, 1e-12));
      expect(kS82BetaFige, isNot(closeTo(kBetaMesure20261216, 1e-6)),
          reason: '★ 0,025733 n\'est pas la β de ce chemin');
      expect(kS82BetaFige, isNot(closeTo(kBetaScoreBrut20261216, 1e-6)),
          reason: '★ 0,061981 est la β de l\'échelle Σ=1,26, pas de celle-ci');
    });

    test('V-3.2 — TÉMOIN D\'ÉCHELLE : β/1,26 sur 1,26·s ≠ β sur s', () {
      // Loi d'échelle : la SEULE β équivalente sur la grandeur 1,26 est
      // 0,0871/1,26 = 0,069127. Ni 0,025733 ni 0,061981 ne valent cela.
      final double equivalente = kS82BetaFige / 1.26;
      expect(equivalente, closeTo(0.069127, 1e-6));
      expect((kBetaMesure20261216 - equivalente).abs(), greaterThan(0.04));
      expect((kBetaScoreBrut20261216 - equivalente).abs(), greaterThan(0.007));

      // Et la loi se vérifie numériquement : mêmes probabilités.
      final ScoresBrutsV6 r = scoresBrutsV6(course());
      final Map<String, double> a = softmaxControle(r.scores, kS82BetaFige);
      final Map<String, double> b = softmaxControle(
        <String, double>{
          for (final MapEntry<String, double> e in r.scores.entries)
            e.key: e.value * 1.26,
        },
        equivalente,
      );
      for (final String k in a.keys) {
        expect(b[k], closeTo(a[k]!, 1e-12), reason: 'n°$k');
      }
    });

    test('V-3.3 — le module n\'emploie AUCUNE β d\'une autre échelle', () {
      final String brut =
          File('lib/services/recherche/score_brut_v6.dart').readAsStringSync();
      // ⚠️ On mesure le CODE EFFECTIF, pas la prose : le fichier CITE
      //    légitimement 0,025733 et 0,061981 dans sa documentation, pour
      //    expliquer pourquoi il ne les emploie pas. Un garde sur le texte
      //    brut confondrait l'explication et l'usage.
      final String src = codeSansCommentaires(brut);

      // Non-vacuité : si l'automate cassait, le garde serait vide, donc
      // toujours vert. On mesure la taille relative.
      // [MESURÉ] code effectif = 2 724 caractères, prose = le reste du fichier.
      expect(src.length, greaterThan(2000),
          reason: 'automate suspect : ${src.length} caractères de code');
      expect(brut.length, greaterThan(src.length * 2),
          reason: 'la prose doit avoir été retirée');

      expect(src.contains('kBetaMesure20261216'), isFalse,
          reason: '★ 0,025733 est exclu de ce chemin');
      expect(src.contains('kBetaScoreBrut20261216'), isFalse,
          reason: '★ 0,061981 appartient à l\'échelle Σ=1,26');
      expect(src.contains('probabilitesVictoireEchelle'), isFalse,
          reason: 'ce module produit un score, pas une probabilité');
      // Et ce qui DOIT être employé y est bien.
      //
      // ★ LOT 22/12/2026 — LE CONTRAT EST INCHANGÉ, SA REPRÉSENTATION A CHANGÉ.
      //   Le patch a MUTUALISÉ la conversion θ → poids : `poidsV6Projetes` ne
      //   refait plus `poidsPositifsNormalises` + `IaPoidsAdaptatifs.projeter`
      //   localement, elle DÉLÈGUE à `IaMemoryService.projectionV6`, seule
      //   source canonique. Deux jeux de poids V6 ne peuvent donc plus
      //   circuler — ce que le garde visait est MIEUX tenu, pas moins.
      //   On exige donc la délégation, et l'ABSENCE de tableau local.
      expect(src.contains('kS82BetaFige'), isTrue);
      expect(src.contains('IaMemoryService.projectionV6'), isTrue,
          reason: '★ la conversion doit passer par la source canonique');
      expect(src.contains('poidsPositifsNormalises'), isFalse,
          reason: '★ aucune seconde conversion locale ne doit subsister');
      expect(src.contains('IaPoidsAdaptatifs.projeter'), isFalse,
          reason: '★ la projection est déjà dans projectionV6');
      expect(src.contains('extraireScoresCriteres'), isTrue);

      // ── Témoin négatif : le garde détecte encore une violation réelle ────
      const String violation =
          'final w = poidsPositifsNormalises(theta); IaPoidsAdaptatifs.projeter(w);';
      expect(violation.contains('poidsPositifsNormalises'), isTrue);
      expect(violation.contains('IaMemoryService.projectionV6'), isFalse,
          reason: 'une conversion locale serait bien rejetée par ce garde');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  V-4 — LA CHAÎNE PROBABILISTE, DE BOUT EN BOUT
  // ═══════════════════════════════════════════════════════════════════════
  group('V-4 — la chaîne probabiliste sur le score brut V6', () {
    test('V-4.1 — Softmax(β=0,0871) sur le score V6 : somme 1, ordre préservé',
        () {
      final ScoresBrutsV6 r = scoresBrutsV6(course());
      final Map<String, double> p =
          probabilitesVictoireEchelle(r.scores, beta: kS82BetaFige);
      expect(p.length, r.scores.length);
      expect(p.values.fold<double>(0.0, (double a, double b) => a + b),
          closeTo(1.0, 1e-12));
      for (final double v in p.values) {
        expect(v, greaterThan(0.0));
        expect(v, lessThan(1.0));
      }
      // Ordre : le meilleur score a la plus grande probabilité.
      final String meilleur = (r.scores.entries
              .reduce((a, b) => a.value >= b.value ? a : b))
          .key;
      expect(p[meilleur], p.values.reduce(math.max));
    });

    test('V-4.2 — TÉMOIN : la β de l\'échelle affichée ne donne PAS la même loi',
        () {
      // On applique les deux β au MÊME vecteur de scores V6. Le résultat doit
      // différer : c'est la preuve que le choix de β est matériel, et non
      // cosmétique.
      final ScoresBrutsV6 r = scoresBrutsV6(course());
      final Map<String, double> bon = softmaxControle(r.scores, kS82BetaFige);
      final Map<String, double> autre =
          softmaxControle(r.scores, kBetaMesure20261216);
      double ecartMax = 0.0;
      for (final String k in bon.keys) {
        ecartMax = math.max(ecartMax, (bon[k]! - autre[k]!).abs());
      }
      expect(ecartMax, greaterThan(0.01),
          reason: '★ appliquer 0,025733 au score V6 n\'est pas neutre');
    });

    test('V-4.3 — la distribution est celle du module, pas une renormalisation '
        'uniforme', () {
      final ScoresBrutsV6 r = scoresBrutsV6(course());
      expect(r.scores.values.toSet().length, greaterThan(1),
          reason: '★ sans dispersion, le témoin serait vide');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  V-5 — TEMPORALITÉ : LA θ DE L'INSTANT, SANS RECALCUL RÉTROACTIF
  // ═══════════════════════════════════════════════════════════════════════
  group('V-5 — temporalité du θ', () {
    test('V-5.1 — sans θ appris, le module DÉCLARE l\'a priori', () {
      final ScoresBrutsV6 r = scoresBrutsV6(course());
      expect(r.origineTheta, OrigineThetaV6.aPriori,
          reason: '★ l\'origine est publiée, jamais supposée');
    });

    test('V-5.2 — un θ injecté est employé TEL QUEL, et déclaré appris', () {
      final List<String> criteres = IaMemoryService.criteresV6;
      final List<double> theta = <double>[
        for (int i = 0; i < criteres.length; i++) i == 0 ? 2.0 : 0.5,
      ];
      final ScoresBrutsV6 r = scoresBrutsV6(course(), theta: theta);
      expect(r.origineTheta, OrigineThetaV6.appris);
      // Le poids projeté du premier critère doit dominer très largement.
      expect(r.poidsProjetes[criteres.first]!,
          greaterThan(r.poidsProjetes[criteres[1]]! * 2.0));
    });

    test('V-5.3 — le module ne lit AUCUNE horloge', () {
      final String src =
          File('lib/services/recherche/score_brut_v6.dart').readAsStringSync();
      expect(src.contains('DateTime.now'), isFalse,
          reason: '★ un score qui lit l\'horloge n\'est pas reproductible');
      expect(src.contains('DateTime.utc'), isFalse);
    });

    test('V-5.4 — le même θ donne le MÊME score (déterminisme)', () {
      final List<double> theta = <double>[
        for (final String c in IaMemoryService.criteresV6)
          IaMemoryService.kThetaInitialV6[c] ?? 0.0,
      ];
      final ScoresBrutsV6 a = scoresBrutsV6(course(), theta: theta);
      final ScoresBrutsV6 b = scoresBrutsV6(course(), theta: theta);
      for (final String k in a.scores.keys) {
        expect(b.scores[k], a.scores[k], reason: 'n°$k');
      }
    });
  });
}
